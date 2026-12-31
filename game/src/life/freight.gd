class_name Freight
extends RefCounted
## Перевозка между судном и поселением, одна и та же для сделки игрока, для капитанов и для деревенских рейсов. Заказ делят на ноши:
## каждую выносят со склада, кладут штабелем на берегу, несут по сходням или везут лодкой, поднимают на палубу и опускают в трюм, а
## проданное идёт той же дорогой обратно. Где ноша сейчас, записано в ней самой (at) и видно глазами, поэтому товар не теряется и не
## удваивается. Вдали от игрока те же ноши движутся по часам.

const HAND := 36.0  # столько один уносит за ходку, кг
const MANY := 44  # на большее число нош заказ не дробят: тогда каждая тяжелее
const REACH := 240.0  # на рейд дальше этого от берега лодки не ходят
const GANG := 6.5  # длиннее сходней не бывает
const NEAR := 190.0  # ближе перевозка идёт на глазах
const LOT := 0.012  # суток на ношу от склада до трюма, когда никто не видит
const LAND := 0.007  # то же для одного плеча на берегу
const HEAP := 14  # больше нош в очереди на берегу не копят
const HOIST := 3.2  # секунд на талях
const BULKY := 20.0  # ящик, бочонок, тюк или бревно от такого веса не несут по сходням, а поднимают на стропах, если есть чем
const DAWN := 6.0
const DUSK := 20.3
const LOGS := 5  # брёвен в плоту

# Оценка перевозки лодками.
const BOAT_KG := 220.0  # шесть нош: больше между банками не уложить
const RAFT_KG := 180.0
const ROW := 2.2  # м/с, на вёслах с грузом
const TURN := 24.0  # секунд на то, чтобы подойти, встать и отвалить с обоих концов
const TRIPS := 4  # столько ходок на лодку - обычная работа, больше - уже мука
const HOURS := 13.0  # игровых часов: начали утром - к вечеру управились
const BUILD := 55.0  # секунд на плот: снести пять брёвен и связать
const FLEET := 6  # больше лодок у одного борта только мешают друг другу

var orders: Array[Order] = []
var _jobs := {}  # человек -> {q, o, lot, kind}
var _t := 0.0
var _call := 0.0
var _lost: Array = []


## Заказ на перевозку.
class Order extends RefCounted:
	var id := 0
	var v: Dictionary
	var ship: Vehicle = null
	var mine := false  # сделка игрока
	var trip: Dictionary = {}  # рейс капитана
	var seller := ""  # чей товар снимают с судна: этой деревне и платят
	var lots: Array = []
	var purse := 0  # монеты, отложенные под сделку
	var pool: Squad = null  # чья казна платит и получает; пусто - игрок своими
	var paid := 0  # на сколько пришло от судна: монеты и доставленный товар
	var got := 0  # на сколько уже погружено
	var given := 0  # сколько уже выдано на руки
	var plan: Dictionary = {}
	var build := 0  # сколько плотов ещё связать
	var rafts := 0  # готовые плоты, что ждут гребцов
	var raft := {"n": 0, "way": 0, "lash": false}  # что вяжут сейчас
	var made := 0  # сколько связали: потом разберут на брёвна
	var over := false
	var gone := false  # судна больше нет или оно ушло
	# Где что.
	var road := false
	var foot := Vector3.INF
	var root: Array = []  # как от берега дойти до сходней
	var rail := Vector3.ZERO
	var step_in := Vector3.ZERO  # куда ступают с борта на палубу
	var pile := Transform3D.IDENTITY
	var hatch := {}  # {deck, hold, flat} в осях судна
	var docks: Array = []  # куда подходят лодки: [место, поворот]
	var spot := Vector3.INF  # где стояло судно, когда всё разметили
	var ferries: Array = []
	var shore: Wares = null
	var deck: Wares = null
	var gang: Node3D = null
	var frame: Node3D = null  # плот, который ещё вяжут
	# Ход.
	var last := 0.0
	var toil := 0.0
	var land_toil := 0.0
	var mark := 0  # где что лежало и сколько с это длится без перемен
	var stall := 0.0
	var still := 0.0
	var short := false  # лодка есть, а грести некому: новых дел на берегу пока не раздают
	var idle := 0  # сколько раз подряд не нашлось свободных рук
	var away := 0.0
	var fit := 0.0
	var hands := 0  # сколько своих на палубе
	var posts := {}  # грузчик -> его место у люка: точка в разметке одна, а людей трое
	var rung := 0  # кто сейчас на трапе в трюм: двоим на нём не разойтись
	var land := false  # на берегу есть живые люди
	var sea := false

	func left() -> Array:
		return lots.filter(func(l: Dictionary) -> bool: return not l.get("done", false))

	func count(at: String, into: Variant = null) -> int:
		var n := 0
		for l: Dictionary in lots:
			if l.at == at and not l.get("done", false) and (into == null or l["in"] == into):
				n += 1
		return n

	## Везут только заказы из лавки, сделки нет.
	func parcels() -> bool:
		return not lots.is_empty() and lots.all(func(l: Dictionary) -> bool: return l.has("parcel"))

	## Можно ли уже отдать ношу на судно: в обмен отпускают не больше, чем получили. До воды её выносят и так.
	func covered(l: Dictionary) -> bool:
		if not mine or l.has("parcel"):
			return true
		var sum := int(l.w)
		for q: Dictionary in lots:
			if q["in"] and not is_same(q, l) and (q.at in ["boat", "deck", "hold"] or q.at == "shore" and int(q.get("busy", 0)) != 0):
				sum += int(q.w)
		return sum <= paid

	func bill(into: bool) -> int:
		var n := 0
		for l: Dictionary in lots:
			if l["in"] == into:
				n += int(l.w)
		return n

	func title() -> String:
		if mine:
			var s := G.folk.fleet.of(ship) if is_instance_valid(ship) else null
			return "«%s»" % G.folk.fleet.title(s) if s else Lang.t("твоё судно")
		var a: Dictionary = G.folk.villages.get(trip.get("from", v.id), v)
		return Lang.t("судно из деревни %s") % a.name


# --- оценка: сколько ходок и хватит ли лодок


## Сколько ходок нужно, чтобы перевезти столько груза на судно (kin) и с судна (kout) такими лодками (fleet - кто сколько берёт, кг),
## если до судна way метров, а на берегу hands грузчиков. Укладывается в TRIPS ходок на лодку и HOURS часов - возят имеющимися.
## Не укладывается - вяжут ровно столько плотов, чтобы уложиться. {trips, each, hours, boats, build}. Мира не касается.
static func reckon(kin: float, kout: float, fleet: Array, way: float, hands: int) -> Dictionary:
	var best := {}
	for extra in maxi(0, FLEET - fleet.size()) + 1:
		if fleet.size() + extra == 0:
			continue
		var r := _rounds(kin, kout, fleet, extra, way, hands)
		if best.is_empty() or float(r.hours) < float(best.hours) - 0.5:
			best = r
		if int(r.each) <= TRIPS and float(r.hours) <= HOURS:
			return r
	return best


## Лодки ходят по кругу: кто раньше вернулся, тот и везёт следующую партию, туда и обратно с грузом. Плот вступает, когда готов.
static func _rounds(kin: float, kout: float, fleet: Array, extra: int, way: float, hands: int) -> Dictionary:
	var boats := []
	for kg: float in fleet:
		boats.append([0.0, maxf(kg, 40.0), 0])
	for i in extra:
		boats.append([BUILD * (i + 1) * 2.0 / maxf(2.0, hands), RAFT_KG, 0])
	var a := kin
	var b := kout
	var trips := 0
	var last := 0.0
	var each := 0
	while (a > 0.0 or b > 0.0) and trips < 2000:
		var k := 0
		for i in boats.size():
			if float(boats[i][0]) < float(boats[k][0]):
				k = i
		var kg: float = boats[k][1]
		var carry := (minf(a, kg) + minf(b, kg)) / HAND
		a = maxf(0.0, a - kg)
		b = maxf(0.0, b - kg)
		trips += 1
		boats[k][2] = int(boats[k][2]) + 1
		boats[k][0] = float(boats[k][0]) + 2.0 * way / ROW + TURN + carry * (HOIST + 12.0 * boats.size() / maxf(1.0, hands + boats.size() * 1.0))
		last = maxf(last, float(boats[k][0]))
		each = maxi(each, int(boats[k][2]))
	return {"trips": trips, "each": each, "hours": last / Sky3D.DAY * 24.0, "boats": fleet.size(), "build": extra}


static var BY: Array[String] = Lang.list(["", "одной лодкой", "двумя лодками", "тремя лодками", "четырьмя лодками", "пятью лодками", "шестью лодками"])
static var MORE: Array[String] = Lang.list(["", "плот", "два плота", "три плота", "четыре плота", "пять плотов", "шесть плотов"])


## Оценка словами, для игрока.
static func tell(p: Dictionary) -> String:
	if p.is_empty():
		return ""
	var n := int(p.trips)
	if n == 0:
		return ""
	if int(p.build) > 0:
		if int(p.boats) == 0:
			return Lang.t("Лодок в деревне нет: вяжем %s и возим на них") % MORE[mini(int(p.build), 6)]
		return Lang.t("Груза на %d %s, а лодок %d: возим и вяжем ещё %s") % [n, G.plural(n, Lang.t("ходку"), Lang.t("ходки"), Lang.t("ходок")), int(p.boats), MORE[mini(int(p.build), 6)]]
	return Lang.t("%d %s %s, %s") % [n, G.plural(n, Lang.t("ходка"), Lang.t("ходки"), Lang.t("ходок")), BY[clampi(mini(int(p.boats), n), 1, 6)], when(float(p.hours))]


static func when(hours: float) -> String:
	var h := G.sky.hour()
	var end := h + hours
	if h > DUSK or h < DAWN:
		return Lang.t("начнём с утра")
	if end < 12.5:
		return Lang.t("к полудню управимся")
	if end < DUSK + 0.5:
		return Lang.t("к вечеру управимся")
	return Lang.t("управимся завтра") if hours < 24.0 else Lang.t("управимся дня за %d") % ceili(hours / 14.0)


# --- судно у берега


## Где у поселения подходят лодки.
static func gate(v: Dictionary) -> Vector3:
	return G.vec(Dockside.beach(v)[0])


## Поселение, у которого судно может торговать: ближнее по воде. Пусто - берег чужой или пустой.
static func port_near(s: Vehicle) -> Dictionary:
	var best := {}
	var bd := REACH + s._len * 0.5 + 30.0
	for v: Dictionary in G.folk.around(s.global_position, 1, true, true):
		if not v.get("born", false) or v.get("shore") == null and not v.has("port"):
			continue
		var d := G.flat(gate(v)).distance_to(G.flat(s.global_position))
		if d < bd:
			bd = d
			best = v
	return best


## Судно игрока, которое стоит у этого поселения. null - нет такого.
static func ship_at(v: Dictionary) -> Vehicle:
	if v.get("shore") == null and not v.has("port"):
		return null
	var g := G.flat(gate(v))
	var best: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s == null or s.folk != "" or s.lost or s.sunk or s.stowed != null or s._len < 4.5 or not s._wheels.is_empty() or s.held or s.is_raft():
			continue
		var d := g.distance_to(G.flat(s.global_position))
		if d < REACH + s._len * 0.5 and Seaway.depth(s.global_position) > 0.4 and (best == null or s == G.player.deck or best != G.player.deck and d < g.distance_to(G.flat(best.global_position))):
			best = s
	return best


## Почему сделки не будет; пусто - можно торговать.
func refuse(v: Dictionary, s: Vehicle) -> String:
	if v.is_empty():
		return Lang.t("Рядом нет поселения: торговать не с кем")
	if Dockside.dead(v) or v.has("empty") or int(v.get("pop", 0)) < 1:
		return Lang.t("%s: здесь никто не живёт, торговать не с кем") % v.name
	if v.get("bitter", "") == "cast":
		return Lang.t("%s: ты вышвырнул наших за борт. Торговать с тобой не станут") % v.name
	if int(v.rep) < -20:
		return Lang.t("%s: о тебе здесь говорят дурное. Торговать не станут, пока не загладишь вину") % v.name
	if G.folk.grudge.shuns(v):
		return "%s: %s" % [v.name, G.folk.grudge.word(v)]
	if not is_instance_valid(s) or s.lost or s.sunk:
		return Lang.t("Судна рядом нет")
	var d := G.flat(gate(v)).distance_to(G.flat(s.global_position)) - s._len * 0.5
	if d > REACH:
		return Lang.t("До берега далеко: подойди ближе метров на %d") % (ceili((d - REACH) / 10.0 + 1.0) * 10)
	if s.linear_velocity.length() > 1.3 and s.driven:
		return Lang.t("Сначала останови судно")
	if G.sky.hour() < DAWN - 0.4 or G.sky.hour() > DUSK + 0.4:
		return Lang.t("%s: ночь, все спят. Сторгуемся утром") % v.name
	return ""


## Сходни: куда поставить их ногу, какой дорогой к ней идут с берега и где они лягут на борт. Пусто - судно не у причала.
static func berth(v: Dictionary, s: Vehicle) -> Dictionary:
	var hw := s._wide * 0.5
	var inv := s.global_transform.affine_inverse()
	var best := {}
	var bs := GANG
	var level := G.world.water_level(s.global_position.x, s.global_position.z)
	for c: Array in _stands(v, s, level):
		var p: Vector3 = c[0]
		var q := inv * p
		var side := 1.0 if q.x >= 0.0 else -1.0
		if absf(q.x) < hw * 0.8:
			continue
		var z := clampf(q.z, -s._len * 0.30, s._len * 0.30)
		var gap := Vector2(maxf(0.0, absf(q.x) - hw), q.z - z).length()
		var cost := gap + absf(z) * 0.08 + (0.0 if (c[1] as Array).is_empty() else 0.05)
		if gap < GANG and cost < bs and (c.size() < 3 or _our_bank(v, p)):
			bs = cost
			best = {"foot": p, "root": c[1], "side": side, "z": z, "gap": gap}
	if best.is_empty():
		return {}
	# Высокий борт: сходни кладут наискось вдоль судна, иначе по ним не взойти.
	var top := brim(s, best.z)
	var rise := (s.global_transform * Vector3(0, top, best.z)).y - (best.foot as Vector3).y
	var need := rise * 1.15 - float(best.gap)
	if need > 0.0:
		var a := clampf(float(best.z) + need, -s._len * 0.32, s._len * 0.32)
		var b := clampf(float(best.z) - need, -s._len * 0.32, s._len * 0.32)
		best.z = a if absf(a - float(best.z)) >= absf(b - float(best.z)) else b
		top = brim(s, best.z)
	best.z = open_z(s, best.side, best.z)
	top = brim(s, best.z)
	best.rail = Vector3(float(best.side) * side_x(s, best.z), top + 0.06, best.z)
	return best


## Полуширина судна у планширя. У больших судов борт завален внутрь, и по самой широкой части корпуса сходня ложилась бы мимо.
static func side_x(s: Vehicle, z: float) -> float:
	var y := s.bilge.ship
	var k := s.bilge.keel_piece
	if y == null or k == null or y.stations.size() < 2:
		return s._wide * 0.48
	var q := k.xf.affine_inverse() * Vector3(0, brim(s, z), z)
	return clampf(Rowing.reach(y, q.x, q.y - Shaped.KEEL.x * 0.5), s._wide * 0.2, s._wide * 0.5)


const WALK := 0.54  # полширины сходни вместе с тем, кто по ней идёт
static var _blocks := {}


## Что стоит у этого борта на пути со сходни на палубу: ванты, пушки, полозья шлюпки, сиденья. [[от, до, важность] вдоль судна].
## Оба борта считают за один обход: сетку вант ради её размеров лепят целиком, и дважды это незачем.
static func blocks(s: Vehicle, side: float) -> Array:
	var key := s.get_instance_id()
	if not _blocks.has(key) or int(_blocks[key][0]) != s.rev:
		if _blocks.size() > 16:
			_blocks.clear()
		var both := [[], []]
		for p in s.parts:
			if FLUSH.has(p.data.get("form", "")):
				continue
			for q: Array in _block(s, p):
				(both[q[0]] as Array).append(q[1])
		_blocks[key] = [s.rev, both]
	return _blocks[key][1][int(side > 0.0)]


const FLUSH: Dictionary = {"skin": true, "rib": true, "cap": true, "deck": true, "trim": true, "inner": true, "keel": true, "beam": true, "ballast": true, "flag": true, "nest": true, "rudder": true, "kit": true, "grate": true, "lock": true, "oars": true, "port": true}  # сам корпус и то, что людям не мешает


## Чем мешает эта деталь: [у какого борта: 0 - левый, 1 - правый, [от, до, насколько это важно]]. За ванты и трап идущий мимо хватается руками,
## поэтому к ним ближе не подходят.
static func _block(s: Vehicle, p: Build.Piece) -> Array:
	var f := str(p.data.get("form", ""))
	if FLUSH.has(f) or p.item in ["yard", "line"] or f == "" and p.fix == "" and not p.item in ["cannon", "barrel", "chest", "mast"]:
		return []
	var box := AABB(-p.size * 0.5, p.size)
	if f in ["net", "thwart", "mech", "skid"] and Shaped.of(p.data):
		var v := Shaped.soup(p.item, p.size, p.data, true, true).v
		if not v.is_empty():
			box = AABB(v[0], Vector3.ZERO)
			for q in v:
				box = box.expand(q)
	box = p.xf * box
	var out := 0.55 if f == "net" else 0.30 if f == "hang" else 0.0
	var found := []
	for k in 2:
		var far := box.end.x if k == 1 else -box.position.x
		if far < s._wide * 0.5 - 2.6 or far < 0.1:
			continue  # у другого борта или посередине: верх борта можно и не искать
		var top := brim(s, box.get_center().z)
		if box.end.y >= top - 0.9 and box.position.y <= top + 2.2:
			found.append([k, [box.position.z - out, box.end.z + out, 0.3 if f == "thwart" else 1.0]])
	return found


## Ближайшее к z место у борта, где сходню и человека на ней ничто не держит. Нет такого - наименее загороженное.
static func open_z(s: Vehicle, side: float, z: float) -> float:
	var bad := blocks(s, side)
	var best := z
	var bc := INF
	var here := brim(s, z)
	for i in 160:
		var at := z + ceilf(i * 0.5) * 0.2 * (1.0 if i % 2 == 0 else -1.0)
		if absf(at) > s._len * 0.36:
			continue
		var over := 0.0
		for q: Array in bad:
			over += maxf(0.0, minf(at + WALK, q[1]) - maxf(at - WALK, q[0])) * float(q[2])
		var cost := over * 30.0 + absf(at - z)
		if cost < bc - 0.001:
			cost += maxf(0.0, brim(s, at) - here) * 6.0  # на ют и бак не взбираются
		if cost < bc - 0.001:
			bc = cost
			best = at
		if over <= 0.0:
			break
	return best


## Верх борта у этого места вдоль судна.
static func brim(s: Vehicle, z: float) -> float:
	var y := -INF
	var gap := 0.9
	for i in s._cols.size() / 5:
		if absf(s._cols[i * 5 + 1] - z) < gap:
			gap = absf(s._cols[i * 5 + 1] - z)
			y = s._cols[i * 5 + 3]
	return y if y > -INF else 0.6


## Где можно стоять рядом с судном: [точка, дорога к ней с берега]. Порт и деревенский причал знаем по чертежу, остальное - чужой
## мостик, камень, крутой берег - щупаем лучами.
static func _stands(v: Dictionary, s: Vehicle, level: float) -> Array:
	var out := []
	var c := s.global_position
	var p := Dockside._port(v)
	if not p.is_empty():
		for q: Dictionary in Dockside._piers(p):
			var a := G.vec(q.root)
			var b := G.vec(q.tip)
			var d := (b - a).normalized()
			var side := d.cross(Vector3.UP)
			side *= 1.0 if side.dot(c - a) >= 0.0 else -1.0
			for i in ceili(a.distance_to(b)):
				out.append([a + d * i + side * (float(q.wide) * 0.5 - 0.5), [a - d * 1.0, a + d * i]])
			var half := Dockside._head(p, Dockside._piers(p).find(q))
			if half > 0.0:
				for k: float in [-1.5, 0.5, 1.5]:  # площадка на конце пирса, посреди досок: по самому стыку шли бы в щель
					out.append([b + d * k + side * (half - 0.6), [a - d * 1.0, b + d * k]])
		for q: Array in Dockside._quays(p):
			var f: Transform3D = q[0]
			for i in ceili(float(q[1]) / 1.5):
				out.append([f * Vector3(-float(q[1]) * 0.5 + i * 1.5, 0, 0.7), []])
		return out
	if v.get("shore") != null and "pier" in v.get("done", []):
		var f := G.folk._shore_xf(v)
		for i in Folk.PIER * 2 - 2:  # с самого края настила нога сходней соскальзывала, и шли рядом с ними по воде
			for e: float in [-0.55, 0.55]:
				out.append([f * Vector3(e, 0.60, -0.5 - i * 0.5), [f * Vector3(0, 0.60, 0.4), f * Vector3(0, 0.60, -0.5 - i * 0.5)]])
	if not G.terrain.loaded(c):
		return out
	var n := maxi(2, int(s._len * 0.3 / 1.1))
	for i in range(-n, n + 1):
		for e: float in [-1.0, 1.0]:
			for k in 7:
				var o := s.global_transform * Vector3(e * (s._wide * 0.5 + 0.5 + k * 0.85), 0, i * 1.1)
				var h := G.ray(Vector3(o.x, level + 3.4, o.z), Vector3(o.x, level + 0.12, o.z), G.LAYER_BUILD | G.LAYER_TERRAIN)
				if h.is_empty() or (h.normal as Vector3).y < 0.75:
					continue
				out.append([h.position, [], true])  # голый берег: ещё вопрос, чей он
				break
	return out


## Дойдут ли сюда из деревни посуху или вброд. На реке судно стоит и у чужого берега: сходни туда не кладут, груз повезли бы вплавь.
static func _our_bank(v: Dictionary, p: Vector3) -> bool:
	var a := bank_near(v, p)
	var n := ceili(G.flat(a).distance_to(G.flat(p)) / 1.5)
	var deep := 0
	for i in range(1, n):
		var o := a.lerp(p, float(i) / n)
		var l := G.world.water_level(o.x, o.z)
		deep = deep + 1 if l > -900.0 and l - G.world.height(o.x, o.z) > 1.3 else 0
		if deep > 1:
			return false
	return true


## Где на палубе складывают груз у люка и куда его опускают. flat - трюма нет, всё лежит прямо в лодке.
static func hatch_of(s: Vehicle) -> Dictionary:
	var was: Array = _hatches.get(s.get_instance_id(), [])
	if not was.is_empty() and int(was[0]) == s.rev:
		return was[1]
	var lv := Berth.levels(s)
	var out := {}
	if s._len < 6.5 or lv.is_empty():
		out = {"deck": Vector3(0, 0.12, 0.3), "hold": Vector3(0, 0.12, 0.3), "flat": true}
	else:
		var z0 := 0.0
		var far := 1e9
		var mouth := Vector3.INF
		var wide_at := 1e9
		var shun := []
		# Людские люки грузу не годятся: у судна с грузовым считаем только его.
		var cargo := s.parts.any(func(k: Build.Piece) -> bool: return k.data.get("form", "") == "grate" and not k.data.has("sump"))
		var half := 0.7
		for p in s.parts:
			var o := p.xf.origin
			var hole: bool = p.item == "ladder" and not cargo or p.data.get("form", "") == "grate" and not p.data.has("sump")
			if hole and absf(o.z) < far:
				far = absf(o.z)
				z0 = o.z
				half = maxf(0.7, p.size.x * 0.5) if p.item != "ladder" else 0.7
			if hole and p.item != "ladder" and absf(o.z) < wide_at:
				wide_at = absf(o.z)
				mouth = o
			if hole or p.item == "mast" or p.fix in ["helm", "cannon", "pump", "chest", "barrel", "bench", "table", "bed"] or p.data.get("form", "") in ["galley", "bitts", "capstan"]:
				shun.append([Vector2(o.x, o.z), maxf(0.35, minf(1.0, maxf(p.size.x, p.size.z) * 0.5))])
		var seats := []
		var pits := []
		for e: Dictionary in lv:
			pits.append_array(e.get("pits", []))
		for dz: float in [half + 0.9, -half - 0.9, half + 1.7, -half - 1.7, half + 2.7, -half - 2.7]:
			for x: float in [0.0, 0.22, -0.22]:
				var c := Vector2(x * s._wide, z0 + dz)
				if absf(c.y) > s._len * 0.30:
					continue
				var cost := absf(dz) * 0.5 + absf(c.y) * 0.1
				if pits.any(func(q: Array) -> bool: return c.x > float(q[0]) - 0.6 and c.x < float(q[1]) + 0.6 and c.y > float(q[2]) - 0.6 and c.y < float(q[3]) + 0.6):
					cost += 50.0
				for q: Array in shun:
					cost += maxf(0.0, 1.0 + float(q[1]) - c.distance_to(q[0])) * 4.0
				seats.append([cost, c])
		seats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var deck := Vector3.INF
		for q: Array in seats:
			# Верхний настил в этом месте: сквозь решётку люка луч ушёл бы в трюм.
			var top := -INF
			for e: Dictionary in lv:
				if e.wide.has(floori(float(q[1].y) / 0.25)):
					top = maxf(top, float(e.y))
			var p := Mate.on_deck(s, Vector3(q[1].x, 0, q[1].y))
			if deck == Vector3.INF or p.y > top - 0.5:
				deck = p
				if p.y > top - 0.5:
					break
		var hold := Vector3(0.42, float(lv[0].y), z0)
		var racks := Hold.racks(s) if lv.size() > 0 else []
		if not racks.is_empty():
			hold = Vector3(signf(racks[0].at.x) * 0.45, racks[0].at.y, racks[0].at.z)
		if deck == Vector3.INF:
			deck = Vector3(0, float(lv[-1].y), z0 + 1.8)
		out = {"deck": deck, "hold": hold, "flat": lv.size() < 2}
		if out.flat:
			out.hold = out.deck
		elif mouth != Vector3.INF:
			out.mouth = Vector3(mouth.x, float(lv[0].y) + 0.02, mouth.z)
	if _hatches.size() > 12:
		_hatches.clear()
	_hatches[s.get_instance_id()] = [s.rev, out]
	return out


static var _hatches := {}


# --- ноши


## Разложить партию на ноши по рукам. worth - сколько монет стоит вся партия.
static func split(id: String, n: int, into: bool, worth: int, at: String, cap := HAND) -> Array:
	var one := maxf(0.05, Items.weight({"id": id, "n": 1}))
	var per := clampi(int(cap / one), 1, 1 if id.begins_with("log") else 12 if id == "plank" else 40)
	var out := []
	var left := n
	var paid := 0
	while left > 0:
		var k := mini(per, left)
		left -= k
		var w := roundi(worth * float(n - left) / n) - paid
		paid += w
		out.append({"id": id, "n": k, "in": into, "at": at, "w": w, "kg": snappedf(one * k, 0.01), "i": out.size() * 7 + absi(hash(id)) % 5})
	return out


## Что судно может продать: груз в трюме и запас команды. {вещь: сколько}. Ношеное и початое не в счёт.
static func goods(s: Vehicle) -> Dictionary:
	var out := {}
	for st: Dictionary in Hold.boxes(s):
		for q: Dictionary in st.get("load", []):
			if q.size() == 2:
				out[q.id] = int(out.get(q.id, 0)) + int(q.n)
	for p in s.parts:
		if p.fix == "lashed" and p.data.has("st") and p.data.st.id == "cannon":
			out["cannon"] = int(out.get("cannon", 0)) + 1  # лишняя пушка: закреплена и ждёт люка
	var c := G.folk.fleet.of(s)
	if c:
		for id: String in c.store:
			if c.count(id) > 0 and Items.has(id):
				out[id] = int(out.get(id, 0)) + c.count(id)
	return out


## Взять с судна: сперва из трюма, потом из запаса команды. Возвращает, сколько вышло.
static func draw(s: Vehicle, id: String, n: int) -> int:
	var need := n
	for st: Dictionary in Hold.boxes(s):
		var load: Array = st.get("load", [])
		for q: Dictionary in load.duplicate():
			if q.id == id and q.size() == 2 and need > 0:
				var k := mini(need, int(q.n))
				q.n = int(q.n) - k
				need -= k
				if int(q.n) <= 0:
					load.erase(q)
	for p in s.parts.duplicate() if id == "cannon" else []:
		if need > 0 and p.fix == "lashed" and p.data.has("st") and p.data.st.id == "cannon":
			s._free_part(p)
			need -= 1
	var c := G.folk.fleet.of(s)
	if c and need > 0:
		var k := mini(need, c.count(id))
		c.store[id] = c.count(id) - k
		need -= k
	return n - need


## Цена сделки: {sell, buy - монеты; kin, kout - килограммы}.
static func price(v: Dictionary, sell: Dictionary, buy: Dictionary) -> Dictionary:
	var out := {"sell": 0, "buy": 0, "kin": 0.0, "kout": 0.0}
	for id: String in sell:
		out.sell += Market.bid(v, id, int(sell[id]))
		out.kout += Items.weight({"id": id, "n": 1}) * int(sell[id])
	for id: String in buy:
		out.buy += Market.ask(v, id, int(buy[id]))
		out.kin += Items.weight({"id": id, "n": 1}) * int(buy[id])
	return out


## По рукам: монеты откладывают под сделку, товар деревни придерживают, перевозка начинается. Пусто - сговорились.
func deal(v: Dictionary, s: Vehicle, sell: Dictionary, buy: Dictionary, pool: Squad = null) -> String:
	var bad := refuse(v, s)
	if bad != "":
		return bad
	if dealing(s) != null:
		return Lang.t("На судно ещё возят прошлый заказ: дождись или отмени остаток")
	var have := goods(s)
	for id: String in sell:
		if int(sell[id]) > int(have.get(id, 0)):
			return Lang.t("Столько на судне нет: %s") % Lang.low(Items.title(id))
		if int(sell[id]) > Market.need(v, id):
			return Lang.t("Столько им не нужно: %s, возьмут %d") % [Lang.low(Items.title(id)), Market.need(v, id)]
	for id: String in buy:
		if int(buy[id]) > Market.have(v, id):
			return Lang.t("Столько здесь нет: %s") % Lang.low(Items.title(id))
	var sum := price(v, sell, buy)
	if sum.sell + sum.buy <= 0:
		return Lang.t("Выбери, что продать или купить")
	if float(sum.kin) - float(sum.kout) > Hold.room(s) + 0.5:
		return Lang.t("Столько в трюм не войдёт: свободно %d кг") % int(Hold.room(s) + float(sum.kout))
	var net := int(sum.buy) - int(sum.sell)
	if net > 0 and Errand.coins(pool) < net:
		return Lang.t("Не хватает монет: %d. Добавь товара на обмен") % (net - Errand.coins(pool))
	if net < 0 and int(v.coins) < -net:
		return Lang.t("У них столько монет нет, только %d. Возьми разницу товаром") % int(v.coins)
	if berth(v, s).is_empty() and not _reachable(v, s):
		return Lang.t("Лодкам к судну не пройти: кругом мель. Встань в другом месте")
	var lots := []
	var c := G.folk.fleet.of(s)
	var cap := HAND
	while true:
		lots.clear()
		for id: String in sell:
			# Судовой запас лежит в лагере на берегу: оттуда и понесут.
			var camp := c != null and c.ashore and c.depot != Vector3.INF and c.count(id) >= int(sell[id])
			lots.append_array(split(id, int(sell[id]), false, Market.bid(v, id, int(sell[id])), "camp" if camp else "hold", cap))
		for id: String in buy:
			lots.append_array(split(id, int(buy[id]), true, Market.ask(v, id, int(buy[id])), "store", cap))
		if lots.size() <= MANY or cap > 200.0:
			break
		cap *= 1.35
	# Заказы из лавки едут вместе со сделкой: тем же штабелем и теми же лодками.
	var old := of_ship(s)
	if old:
		_rest(old)
		_unview(old)
		orders.erase(old)
		lots.append_array(old.lots)
	var o := _open(v, s, lots)
	o.mine = true
	o.pool = pool
	if net > 0:
		Errand.pay(pool, net)
		o.paid = net
		o.purse = net
	elif net < 0:
		v.coins = int(v.coins) + net
		o.purse = -net
	for id: String in buy:
		v.stock[id] = Market.have(v, id) - int(buy[id])
	_survey(o)
	_estimate(o, true)
	return ""


## Капитан или деревня возят тем же порядком: out - что снять с судна, into - что погрузить. pay - сколько монет переходит за снятое.
func carry(v: Dictionary, s: Vehicle, out: Array, into: Array, trip: Dictionary, pay := 0, seller := "") -> Order:
	var lots := []
	var all := 0
	for q: Array in out:
		all += int(q[1])
	var paid := 0
	var n := 0
	for q: Array in out:
		n += int(q[1])
		var w := roundi(pay * float(n) / maxi(1, all)) - paid
		paid += w
		lots.append_array(_mark(split(q[0], int(q[1]), false, w, "hold"), q[2]))
	for q: Array in into:
		if q[2] == "s":
			v.stock[q[0]] = Market.have(v, q[0]) - int(q[1])  # придержали под погрузку
		elif q[2] == "f":
			v.food = Larder.food(v) - Beach._fill(q[0]) * int(q[1])
		lots.append_array(_mark(split(q[0], int(q[1]), true, 0, "store"), q[2]))
	var o := _open(v, s, lots)
	o.trip = trip
	o.seller = seller if seller != "" else str(trip.get("from", ""))
	_survey(o)
	_estimate(o, false)
	return o


## Откуда товар: "s" - с прилавка, "f" - из общих припасов, "x" - вода и сухари в дорогу, их не считают.
static func _mark(part: Array, sort: String) -> Array:
	for l: Dictionary in part:
		if sort != "s":
			l["food" if sort == "f" else "free"] = true
	return part


func _open(v: Dictionary, s: Vehicle, lots: Array) -> Order:
	var o := Order.new()
	o.id = randi() & 0xffffff
	o.v = v
	o.ship = s
	o.lots = lots
	o.last = G.sky.time
	orders.append(o)
	return o


func of_ship(s: Vehicle) -> Order:
	for o in orders:
		if is_instance_valid(o.ship) and o.ship == s:
			return o
	return null


## Сделка с этого судна, которую ещё не закончили. Заказы из лавки ей не помеха.
func dealing(s: Vehicle) -> Order:
	for o in orders:
		if is_instance_valid(o.ship) and o.ship == s and not o.parcels():
			return o
	return null


# --- заказы из лавки (Parcel)


## Увязанный заказ - ещё одна ноша среди прочих: со своим местом у лавки (from) и на палубе (spot).
func parcel(v: Dictionary, s: Vehicle, l: Dictionary) -> void:
	var o: Order = null
	for q in orders:
		if not q.gone and is_instance_valid(q.ship) and q.ship == s and is_same(q.v, v):
			o = q
	if o == null:
		o = _open(v, s, [])
		o.mine = s.folk == "" or G.folk.fleet.of(s) != null
		if not o.mine:
			for t: Dictionary in G.folk.harbor.trips:
				if t.get("ship") is Vehicle and is_instance_valid(t.ship) and t.ship == s:
					o.trip = t
		_survey(o)
	o.lots.append(l)
	_estimate(o, false)


## Есть ли на судне свои, чтобы принять груз. Посыльные лавки на борт не ступают: у причала кладут у сходен, на рейде держат лодку под бортом.
func crewed(o: Order) -> bool:
	if not is_instance_valid(o.ship):
		return false
	var c := G.folk.fleet.of(o.ship)
	if c != null:
		if o.sea and (not _rowers(c).is_empty() or not o.road and not _nearby(o).is_empty()):
			return true
		if o.sea and o.ship.global_position.distance_to(G.player.global_position) < Squad.ABOARD:
			return false
		# Погрузка видна дальше, чем люди на палубе: между этими границами команда на месте, только телами её нет.
		return not c.ashore and c.mates.any(func(m: Dictionary) -> bool: return not m.get("out", false) and not m.get("away", false))
	return o.hands > 0 or not o.mine


const REACH_OWN := 40.0  # с такого расстояния свои возвращаются к судну за тюком


## Свои с этого судна, что сошли на берег и стоят неподалёку: идут за игроком, ждут или отдыхают.
func _nearby(o: Order) -> Array:
	var c := G.folk.fleet.of(o.ship)
	if c == null or not o.mine:
		return []
	return c.mates.map(func(m: Dictionary) -> Person:
		if ["out", "away", "wait", "weak", "watch"].any(func(k: String) -> bool: return m.get(k, false)) or ["held", "halt", "foray", "haul_away", "catch"].any(func(k: String) -> bool: return m.has(k)):
			return null
		var q := c.person(m)
		if q == null or c._aboard(q) or q.global_position.distance_to(o.ship.global_position) > REACH_OWN or q.state == "sleep" or not q.alarm.is_empty():
			return null
		return q if (q.brain as Mate).gang.is_empty() and (q.brain as Mate).ferry == null else null).filter(func(q: Variant) -> bool: return q != null)


## Тюк у борта, а на палубе никого: его заносит ближний из своих, даже если велено идти следом. Занёс - и снова к игроку.
func _by_own(o: Order) -> void:
	var c := G.folk.fleet.of(o.ship)
	if c == null or not o.mine or o.road or o.gone or o.over or not working() or not _rowers(c).is_empty():
		return
	for l: Dictionary in o.lots:
		if not l.has("parcel") or not l["in"] or l.get("done", false) or l.at != "side" or int(l.get("busy", 0)) != 0 or l.has("sling") or l.id == "cannon":
			continue
		var best: Person = null
		for q: Person in _nearby(o):
			if _jobs.has(q.get_instance_id()) or q._load.visible or not q._steps.is_empty() and (q._on or q._steps[0].has("ride")):
				continue
			if best == null or q.global_position.distance_to(G.vec(l.pos)) < best.global_position.distance_to(G.vec(l.pos)):
				best = q
		if best == null:
			return
		c._free(best)
		best._get_up()
		best._steps.assign(_steps(o, l, "own", best))
		best._on = false
		best._left = 0.0
		l.busy = best.get_instance_id()
		_jobs[best.get_instance_id()] = {"q": best, "o": o, "lot": l, "kind": "own"}


## Заказу некуда дальше: принять некому. На рейд его и не везут, пока на судне никого.
func waits(o: Order, l: Dictionary) -> bool:
	if not l.has("parcel") or not l["in"]:
		return false
	if float(l.get("late", 0.0)) > G.sky.time:
		return true
	return o.road and l.at in ["shore", "store"] and G.player.deck != o.ship and not crewed(o)


## Место у сходен: вдоль судна, на том же настиле, где ещё ничего не стоит.
func _side_spot(o: Order, me: Dictionary) -> Vector3:
	var along := (o.ship.global_basis.z * Vector3(1, 0, 1)).normalized()
	var used := []
	for l: Dictionary in o.lots:
		if not is_same(l, me) and l.has("pos") and not l.get("done", false):
			used.append(G.vec(l.pos))
	for k: float in [1.2, -1.2, 2.2, -2.2, 3.2, -3.2, 4.2, -4.2]:
		var p := o.foot + along * k
		if used.any(func(q: Vector3) -> bool: return G.flat(q).distance_to(G.flat(p)) < 0.9):
			continue
		if not G.terrain.loaded(p):
			return p
		var flat := true
		for e: Vector2 in [Vector2.ZERO, Vector2(0.4, 0.4), Vector2(-0.4, 0.4), Vector2(0.4, -0.4), Vector2(-0.4, -0.4)]:  # и середина: тумба уже тюка
			var h := G.ray(p + Vector3(e.x, 1.0, e.y), p + Vector3(e.x, -0.5, e.y), G.LAYER_BUILD | G.LAYER_TERRAIN)
			flat = flat and not h.is_empty() and absf((h.position as Vector3).y - o.foot.y) < 0.3
		if flat:
			return p
	return o.foot


func _parcel_at(id: int) -> Array:
	for o in orders:
		for l: Dictionary in o.lots:
			if l.has("parcel") and int(l.parcel) == id and not l.get("done", false):
				return [o, l]
	return []


func lot_of(id: int) -> Dictionary:
	var q := _parcel_at(id)
	return q[1] if not q.is_empty() else {}


## Заказ пропал: ношу несут обратно в лавку. false - она уже на борту, её ставят на место.
func recall(id: int) -> bool:
	var q := _parcel_at(id)
	if q.is_empty():
		return true
	var o: Order = q[0]
	var l: Dictionary = q[1]
	if l.at in ["deck", "hold"] or l.at == "boat" and l.has("sling"):
		if not o.gone and is_instance_valid(o.ship) and not o.ship.lost:
			_unjob(o, l)
			_lay(o, l, "hold")
			return false
	if l.at == "store":
		_unjob(o, l)
		o.lots.erase(l)
		_back(o, l)
		return true
	if l.at != "boat":
		_unjob(o, l)
	l["in"] = false
	l.back = true
	return true


## Игрок унёс сам.
func forget(id: int) -> void:
	var q := _parcel_at(id)
	if q.is_empty():
		return
	_unjob(q[0], q[1])
	(q[0] as Order).lots.erase(q[1])
	_show(q[0])


func of_trip(t: Dictionary) -> Order:
	for o in orders:
		if not o.mine and is_same(o.trip, t):
			return o
	return null


## Сколько ещё снять с судна и сколько погрузить.
func left(t: Dictionary) -> Vector2i:
	var o := of_trip(t)
	var n := Vector2i.ZERO
	for l: Dictionary in o.left() if o else []:
		n += Vector2i(0, 1) if l["in"] else Vector2i(1, 0)
	return n


# --- разметка: где сходни, штабель, лодки


## Дойдут ли до судна лодки.
static func _reachable(v: Dictionary, s: Vehicle) -> bool:
	var a := gate(v)
	return G.flat(a).distance_to(G.flat(s.global_position)) < 26.0 or not Harbor.fairway(s.global_position, a, 0.5).is_empty()


## Берег напротив судна: сюда сходят с него или выходят к нему.
static func bank_near(v: Dictionary, at: Vector3) -> Vector3:
	if not Dockside._port(v).is_empty():
		return Dockside.bank(v, at)
	var d := -Vector3(cos(float(v.shore[2])), 0, sin(float(v.shore[2])))
	var p := Vector3(v.shore[0], 0, v.shore[1]) + d * 4.0
	return Vector3(p.x, G.world.top(p.x, p.z), p.z)


func _survey(o: Order) -> void:
	var s := o.ship
	o.spot = s.global_position
	o.hatch = hatch_of(s)
	var b := berth(o.v, s)
	var was := o.road
	o.road = b.is_empty()
	if not o.road:
		o.foot = b.foot
		o.root = b.root
		o.rail = b.rail
		var x := float(b.side) * s._wide * 0.26
		o.step_in = Mate.on_deck(s, Vector3(x, 0, float(b.rail.z))) if not o.hatch.flat or s._len > 6.5 else Vector3(x, 0.3, b.rail.z)
	if o.docks.is_empty() or was != o.road:
		o.docks = _docks(o.v)
	if o.pile == Transform3D.IDENTITY or was != o.road:
		o.pile = _site(o)
		_unview(o)
	for l: Dictionary in o.lots:
		if l.at == "side" and o.road:
			l.at = "shore"  # судно отошло от причала: дальше лодкой
			l.erase("pos")


## Места, куда подходят лодки без своей стоянки: лестница набережной, свободная стенка, песок по сторонам от причала.
static func _docks(v: Dictionary) -> Array:
	var out := []
	var used := Dockside.hulls_near(gate(v))
	if G.folk.dockside.craft.has(v.id):
		var c: Dockside.Craft = G.folk.dockside.craft[v.id]
		for q: Array in c._idle:
			used.append([q[0], 1.6])
		for k in c.boats:
			used.append([k.spot[0], 1.6])
	var free := func(p: Vector3) -> bool: return used.all(func(q: Array) -> bool: return G.flat(q[0]).distance_to(G.flat(p)) > float(q[1]) + 1.5) and Dockside.same_bank(v, p)
	var p := Dockside._port(v)
	if not p.is_empty():
		var b := Dockside.beach(v)
		var yaw := float(b[1])
		for i in 2:
			out.append([G.vec(b[0]) + Vector3(-sin(yaw), 0, -cos(yaw)) * i * 6.4, yaw])
		for q: Array in Dockside._quays(p):
			var f: Transform3D = q[0]
			var x := -float(q[1]) * 0.5 + 3.0
			while x < float(q[1]) * 0.5 - 3.0 and out.size() < FLEET + 2:
				var c := f * Vector3(x, 0, -1.3)
				if Dockside._deep(c) > 0.5 and free.call(c) and Dockside._pier_of(p, c) < 0 and G.flat(c).distance_to(G.flat(G.vec(b[0]))) > 9.0:
					out.append([c, f.basis.get_euler().y + PI * 0.5])
					x += 3.0
				x += 2.5
		return out
	var a := float(v.shore[2])
	var d := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-d.z, 0, d.x)
	var o := Vector3(v.shore[0], 0, v.shore[1])
	for k: float in [4.6, -4.6, 8.2, -8.2, 11.8, -11.8, 15.4, -15.4]:
		for r in range(-6, 26):
			var c := o + side * k + d * r
			if Dockside._deep(c) > 0.35 and Dockside._deep(c + d * 2.8) > 0.5:
				if free.call(c + d * 1.4):
					out.append([c + d * 1.4, atan2(d.x, d.z)])
				break
	if out.is_empty():
		out.append(Dockside.beach(v).duplicate())
		out[0][0] = G.vec(out[0][0])
	return out


## Ровное сухое место под штабель: на набережной или у самой воды.
func _site(o: Order) -> Transform3D:
	var v := o.v
	var near: Vector3 = o.docks[0][0] if o.road else o.root[0] if not o.root.is_empty() else o.foot
	var p := Dockside._port(v)
	if not p.is_empty():
		var best := Transform3D.IDENTITY
		var bs := 1e9
		for q: Array in Dockside._quays(p):
			var f: Transform3D = q[0]
			var k := f.affine_inverse() * near
			for i in 13:
				var x := clampf(k.x + (i + 1) / 2 * 3.1 * (1.0 if i % 2 else -1.0), -float(q[1]) * 0.5 + 1.8, float(q[1]) * 0.5 - 1.8)
				for z: float in [2.3, 4.0]:
					var t := Transform3D(f.basis.orthonormalized(), f * Vector3(x, 0.02, z))
					var cost := G.flat(t.origin).distance_to(G.flat(near)) + z * 0.4
					if Dockside._piers(p).any(func(e: Dictionary) -> bool:
						var r := f.affine_inverse() * G.vec(e.root)
						return absf(r.z) < 2.0 and absf(r.x - x) < float(e.wide) * 0.5 + 2.0):
						continue  # посреди входа на пирс не складывают: там ходят
					if cost < bs and _vacant(t, o):
						bs = cost
						best = t
		return best if bs < 1e8 else Transform3D(Basis.IDENTITY, Dockside.bank(v, near))
	var sea := Vector3(cos(float(v.shore[2])), 0, sin(float(v.shore[2])))
	var home := Vector3(v.p.x, near.y, v.p.z)
	var best := Transform3D.IDENTITY
	var bs := 1e9
	for r in range(1, 9):
		for i in 16:
			var a := i * TAU / 16.0
			var c := near + Vector3(cos(a), 0, sin(a)) * r * 1.9
			if G.world.water_level(c.x, c.z) > -900.0:
				continue
			var x := sea.cross(Vector3.UP).normalized()
			var y0 := G.world.top(c.x, c.z)
			var low := y0
			var high := y0
			for e: Vector2 in [Vector2(1.5, 0.8), Vector2(-1.5, 0.8), Vector2(1.5, -0.8), Vector2(-1.5, -0.8)]:
				var q := c + x * e.x + sea * e.y
				var h := G.world.top(q.x, q.z)
				low = minf(low, h)
				high = maxf(high, h)
				if G.world.water_level(q.x, q.z) > -900.0:
					high = 1e9
			if high - low > 0.55:
				continue
			var cost := r * 1.9 + (high - low) * 6.0 + G.flat(c).distance_to(G.flat(home)) * 0.12
			var t := Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3(c.x, (low + high) * 0.5, c.z))
			if cost < bs and _vacant(t, o):
				bs = cost
				best = t
	if bs > 1e8:
		var w := Exodus.shore_near(near, 40.0)
		best = Transform3D(Basis.IDENTITY, w if w != Vector3.INF else v.p)
	return best


## Не стоит ли здесь уже что-нибудь: стройка, дерево, береговой склад деревни, чужой груз.
func _vacant(t: Transform3D, o: Order) -> bool:
	for q in orders:
		if q != o and q.pile != Transform3D.IDENTITY and q.pile.origin.distance_to(t.origin) < 4.6:
			return false
	for s: Dictionary in (o.v.get("beach", {}) as Dictionary).get("spots", []):
		if Vector2(s.xf[9], s.xf[11]).distance_to(G.flat(t.origin)) < float(Beach.ROOM[s.k]) + 1.9:
			return false
	if not G.terrain.loaded(t.origin):
		return true
	var sh := BoxShape3D.new()
	sh.size = Vector3(Wares.ROOM.x, 1.3, Wares.ROOM.z)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE
	q.transform = t.translated_local(Vector3(0, 0.95, 0))
	return G.game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Куда выходят из лодки с ношей: ближняя сухая точка.
static func bank_at(o: Order, p: Vector3) -> Vector3:
	if not Dockside._port(o.v).is_empty():
		var b := Dockside.bank(o.v, p)
		if G.flat(b).distance_to(G.flat(p)) < 4.0:
			return b
		# Лодка носом на песке рядом с набережной: до суши ближе, чем до камня.
		for r in range(2, 14):
			for i in 16:
				var c := p + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r * 0.5
				if G.world.water_level(c.x, c.z) < -900.0 and r * 0.5 < G.flat(b).distance_to(G.flat(p)):
					return Vector3(c.x, G.world.top(c.x, c.z), c.z)
		return b
	var to := ((o.pile.origin - p) * Vector3(1, 0, 1)).normalized()
	var land := -Vector3(cos(float(o.v.shore[2])), 0, sin(float(o.v.shore[2])))
	# Подают в лодку вброд, у самого борта: с сухого до неё было четыре шага, и ноша перелетала к ней по воздуху.
	for d: Vector3 in [(to + land).normalized(), land, to]:
		for i in range(4, 26):
			var c := p + d * i * 0.5
			var l := G.world.water_level(c.x, c.z)
			if l < -900.0 or l - G.world.height(c.x, c.z) < 0.7:
				return Vector3(c.x, G.world.top(c.x, c.z), c.z)
	return o.pile.origin


# --- лодки: сколько есть, сколько нужно


## Чем деревня может возить: свободные лодки у причала, шлюпки судна, свои мелкие суда. Чужих и лодку игрока без спроса не берут.
func crafts(o: Order) -> Array:
	var out := []
	var D := G.folk.dockside
	if D.craft.has(o.v.id):
		var c: Dockside.Craft = D.craft[o.v.id]
		if c._mm:
			for i in c._idle.size():
				# К стоящей на якоре не подойти: и гребцы, и грузчики с ношей добирались бы вплавь. Лучше связать плот.
				if not c.lent.has(i) and not c._out.has(i) and not c._real.has(i) and Dockside.at_hand(o.v, c._idle[i][0]):
					out.append({"kind": "idle", "c": c, "i": i, "at": c._idle[i][0], "kg": BOAT_KG})
	elif not Dockside.dead(o.v) and o.v.get("shore") != null:
		for i in Dockside.boats_of(o.v).y:
			out.append({"kind": "far", "at": gate(o.v), "kg": BOAT_KG})
	for s: Vehicle in Harbor.ships_of(o.v):
		if s != o.ship and s._len < 6.6 and s._afloat and not s.has_meta("lent") and G.folk.harbor._idle(s) and s.global_position.distance_to(gate(o.v)) < 90.0 and Dockside.at_hand(o.v, s.global_position) and Dockside.same_bank(o.v, s.global_position):
			out.append({"kind": "own", "ship": s, "at": s.global_position, "kg": BOAT_KG})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return G.flat(a.at).distance_to(G.flat(o.pile.origin)) < G.flat(b.at).distance_to(G.flat(o.pile.origin)))
	var own := []
	var spare := o.ferries.filter(func(f: Variant) -> bool: return is_instance_valid(f) and (f as Ferry).craft.kind == "ship").size()
	if o.mine and not o.gone:
		var c := G.folk.fleet.of(o.ship)
		if c and not c.ashore and c.boats.is_empty() and _rowers(c).size() >= 2 and spare == 0:
			for s: Vehicle in c._stowed().filter(func(q: Vehicle) -> bool: return q.visible):
				own.append({"kind": "ship", "ship": s, "at": o.ship.global_position, "kg": BOAT_KG})
				break
			if own.is_empty() and c.count("boat") > 0:
				own.append({"kind": "ship", "ship": null, "at": o.ship.global_position, "kg": BOAT_KG})
	elif not o.trip.is_empty() and not o.gone:
		for i in maxi(0, (0 if o.ship._len < 8.0 else 1 if o.ship._len < 16.0 or Dockside._rank() == 0 else 2) - spare):
			own.append({"kind": "ship", "ship": null, "at": o.ship.global_position, "kg": BOAT_KG})
	if not own.is_empty():
		out.insert(mini(1, out.size()), own[0])
		out.append_array(own.slice(1))
	return out


## Кто из команды может сесть на вёсла.
static func _rowers(c: Squad) -> Array:
	return c.mates.filter(func(m: Dictionary) -> bool: return m.role != "helm" and not m.get("out", false) and not m.get("watch", false) and c._aboard(c.person(m)) and not is_instance_valid((c.person(m).brain as Mate).ferry))


## Сколько ещё везти по воде: [на судно, с судна], кг.
static func _by_water(o: Order) -> Vector2:
	var k := Vector2.ZERO
	for l: Dictionary in o.left():
		if l["in"] and l.at in ["store", "shore"] and not G.folk.freight.waits(o, l):
			k.x += float(l.kg)
		elif not l["in"] and l.at in ["hold", "deck"]:
			k.y += float(l.kg)
	return k


## Грузчики, на которых можно рассчитывать.
static func _hands(v: Dictionary) -> int:
	return clampi(int(v.get("pop", 0)) / 2 + (2 if v.has("port") else 0), 1, 8)


## Прикинуть, управятся ли имеющимися лодками, и решить, вязать ли плоты.
func _estimate(o: Order, say: bool) -> void:
	if not o.road:
		o.plan = {}
		o.build = 0
		if say:
			G.say(Lang.t("%s: по рукам. Груз понесут по сходням") % o.v.name, "ok")
		return
	var kg := _by_water(o)
	var fleet := crafts(o).map(func(c: Dictionary) -> float: return c.kg)
	for f: Variant in o.ferries:
		if is_instance_valid(f):
			fleet.append((f as Ferry).cap)
	for i in o.rafts:
		fleet.append(RAFT_KG)
	o.plan = reckon(kg.x, kg.y, fleet.slice(0, FLEET), G.flat(o.docks[0][0]).distance_to(G.flat(o.ship.global_position)), _hands(o.v))
	o.build = int(o.plan.get("build", 0))
	if o.build > 0:
		# На козлах сохнет готовая лодка: самое время спустить.
		for s: Dictionary in Beach.spots(o.v, "skiff"):
			if s.get("st", "") == "dry":
				s.t = G.sky.time
	if say:
		G.say(Lang.t("%s: по рукам. %s") % [o.v.name, tell(o.plan)], "ok")


## Та же прикидка до сделки: сколько ходок выйдет. Пусто - судно у причала, лодки ни к чему.
func forecast(v: Dictionary, s: Vehicle, kin: float, kout: float) -> Dictionary:
	if not berth(v, s).is_empty():
		return {}
	var o := Order.new()
	o.v = v
	o.ship = s
	o.mine = true
	o.pile.origin = gate(v)
	return reckon(kin, kout, crafts(o).map(func(c: Dictionary) -> float: return c.kg).slice(0, FLEET), G.flat(gate(v)).distance_to(G.flat(s.global_position)), _hands(v))


## Вывести лодки: столько, сколько есть нош, а не весь флот ради трёх мешков.
func _fit_out(o: Order) -> void:
	o.ferries = o.ferries.filter(func(f: Variant) -> bool: return is_instance_valid(f) and not (f as Ferry).done)
	o.short = false
	if not o.road or o.over or not working() or o.docks.is_empty():
		return
	var kg := _by_water(o)
	var want := mini(FLEET if Dockside._rank() > 0 else 3, ceili(maxf(kg.x, kg.y) / BOAT_KG - 0.02))
	if o.lots.any(func(l: Dictionary) -> bool: return l.id == "cannon" and l["in"] and l.at in ["store", "shore"] and not waits(o, l)) and not o.ferries.any(func(f: Ferry) -> bool: return f.craft.kind == "raft"):
		want += 1  # в лодку пушку не ставят: под неё вяжут плот
		if o.rafts == 0 and o.build == 0:
			o.build = 1
	if o.ferries.size() >= want:
		return
	var list := crafts(o).filter(func(c: Dictionary) -> bool: return c.kind != "far")
	if o.rafts > 0:
		list.push_front({"kind": "raft", "at": o.docks[0][0], "kg": RAFT_KG})
	if list.is_empty() and o.ferries.is_empty() and o.build == 0:
		_estimate(o, false)  # лодки, на которые рассчитывали, ушли
	for c: Dictionary in list:
		if o.ferries.size() >= want:
			return
		if o.short and c.kind in ["idle", "own"]:
			continue  # и эту вести тем же людям
		var f := Ferry.launch(self, o, c)
		if f == null:
			o.short = true  # грести некому: попробуем, когда кто-нибудь освободится, а пока пусть идёт шлюпка самого судна
			continue
		o.short = false
		if c.kind == "raft":
			o.rafts -= 1
		o.ferries.append(f)
		return  # по одной за раз


# --- ход дела


static func working() -> bool:
	return G.sky.hour() > DAWN and G.sky.hour() < DUSK and not Folk.storm() and G.sky.wind < 0.92


## Сколько рабочего времени прошло между двумя часами, в сутках: ночью не возят.
static func shift(a: float, b: float) -> float:
	var sum := 0.0
	var d := floorf(a)
	while d <= b:
		sum += maxf(0.0, minf(b, d + DUSK / 24.0) - maxf(a, d + DAWN / 24.0))
		d += 1.0
	return sum


func tick(dt: float) -> void:
	for id: int in _jobs:
		var j: Dictionary = _jobs[id]
		if is_instance_valid(j.q) and not (j.q as Person)._steps.is_empty() and (j.q as Person).brain == null and not G.terrain.loaded((j.q as Person).global_position):
			G.folk.beach._march(j.q, dt)
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	for id: int in _jobs.keys():
		var j: Dictionary = _jobs[id]
		if not is_instance_valid(j.q) or (j.q as Person)._steps.is_empty():
			_free(id)  # ушёл из виду или бросил: ноша лежит, где лежала
	for o: Order in orders.duplicate():
		for l: Dictionary in o.lots:
			# Кто за неё взялся, того больше нет: ушёл с судна или погиб. Ноша снова ждёт рук.
			if int(l.get("busy", 0)) != 0 and not is_instance_id_valid(int(l.busy)):
				for k: String in ["busy", "held", "f", "wait"]:
					l.erase(k)
		_turn(o)
	_call -= 0.5
	if _call <= 0.0 and working():
		_call = 1.0
		_muster()


func _turn(o: Order) -> void:
	var gone := maxf(0.0, G.sky.time - o.last)
	var work := shift(o.last, G.sky.time)
	o.last = G.sky.time
	var me := G.player.global_position
	if not o.gone and (not is_instance_valid(o.ship) or o.ship.lost or o.ship.sunk):
		_abandon(o, Lang.t("судна больше нет"))
	if not o.gone:
		if not _here(o):
			return
		o.sea = minf(o.ship.global_position.distance_to(me), o.pile.origin.distance_to(me)) < NEAR
		o.hands = _aboard_hands(o) if o.sea else 0
		if o.sea:
			_by_own(o)
	else:
		o.sea = false
	o.land = _staffed(o)
	if gone * Sky3D.DAY > 14.0:
		# Время прыгнуло (сон, дальний ход): всё, что было в руках и в лодках, ложится на место, дальше считаем по часам.
		_rest(o)
		_clock(o, work)
	elif not o.sea and not o.land:
		if not o.ferries.is_empty() or _jobs.values().any(func(j: Dictionary) -> bool: return j.o == o):
			_rest(o)
		_clock(o, work)
	else:
		# Рук нет: все заняты или спят на ходу. Дело тогда тоже движется, но по часам.
		var busy := _jobs.values().any(func(j: Dictionary) -> bool: return j.o == o)
		o.still = 0.0 if busy or work <= 0.0 else o.still + 0.5
		if o.still > 70.0 and o.ferries.is_empty():
			_clock(o, work)
		elif not o.land or o.still > 25.0:
			_ashore(o, work)
		# Кто-то держит ношу, а дело стоит: матрос ушёл в другое дело, лодка ждёт палубу, палуба лодку. Все бросают и берутся заново,
		# а одна ноша проходит по часам, чтобы не встать на том же месте.
		var mark := hash(o.lots.map(func(l: Dictionary) -> String: return str(l.at)))
		o.stall = o.stall + 0.5 if mark == o.mark and work > 0.0 and not o.left().is_empty() else 0.0
		o.mark = mark
		if o.stall > 180.0:
			o.stall = 0.0
			_rest(o)
			o.toil = 0.0
			_clock(o, LOT * 1.01)
		o.fit -= gone * Sky3D.DAY
		if o.fit <= 0.0:
			o.fit = 3.0
			_fit_out(o)
	_view(o)
	_pay(o)
	if o.left().is_empty():
		_close(o)


## Стоит ли судно там же. Отошло и держится рядом - разметим заново, ушло совсем - заказ закрываем по доставленному.
func _here(o: Order) -> bool:
	var far := G.flat(o.ship.global_position).distance_to(G.flat(o.spot))
	if far < (26.0 if o.road else 2.5):
		o.away = 0.0
		return true  # на рейде судно ходит вокруг якоря, лодки его найдут
	o.away += 0.5
	if G.flat(o.ship.global_position).distance_to(G.flat(gate(o.v))) > REACH + o.ship._len * 0.5 + 40.0:
		_abandon(o, Lang.t("судно ушло"))
		return true
	if o.away > 4.0 and o.ship.linear_velocity.length() < 0.8:
		_rest(o)
		o.away = 0.0
		_survey(o)
		_estimate(o, false)
	return false  # на ходу не грузят


## Есть ли на берегу, кому носить на глазах.
func _staffed(o: Order) -> bool:
	if o.pile.origin.distance_to(G.player.global_position) > NEAR:
		return false
	return G.folk._live.has(o.v.id) or not (G.folk.dockside._gangs.get(o.v.id, []) as Array).is_empty()


func _aboard_hands(o: Order) -> int:
	if o.hatch.get("flat", false):
		return 0
	if o.mine:
		var c := G.folk.fleet.of(o.ship)
		return _rowers(c).size() if c else 0
	return (G.folk.harbor._men.get(o.trip.get("id", -1), []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Dockside.Sailor and ((q as Person).brain as Dockside.Sailor).role == "sail").size()


## Без глаз: ноша за ношей проходит весь путь разом.
func _clock(o: Order, work: float) -> void:
	o.toil += work
	var step := LOT * (1.0 if not o.road else clampf(float(o.plan.get("hours", 6.0)) / 24.0 / maxf(1.0, o.lots.size()) / LOT, 1.0, 3.0))
	while o.toil > step:
		o.toil -= step
		var all := o.left()
		if all.is_empty():
			return
		var l: Dictionary = {}
		var own := crewed(o)
		for q: Dictionary in all:
			if q.has("parcel") and q["in"] and not own and (o.road or q.at == "side"):
				continue  # принять некому, ждёт
			# Проданное вперёд: им и расплачиваются.
			if l.is_empty() or not q["in"] and l["in"]:
				l = q
		if l.is_empty():
			return
		if l["in"] and l.at == "store" and not o.covered(l):
			return
		var id := int(l.get("busy", 0))
		if id != 0:
			_free(id)
		if l["in"]:
			if l.has("parcel") and not own and not o.gone:
				l.pos = G.arr(_side_spot(o, l))
				_lay(o, l, "side")
			elif not o.gone:
				_lay(o, l, "hold")
		else:
			_lay(o, l, "store")


## Судно на глазах, а деревня ещё далеко: на берегу дело идёт по часам, лодки ходят по-настоящему.
func _ashore(o: Order, work: float) -> void:
	o.land_toil += work
	while o.land_toil > LAND:
		o.land_toil -= LAND
		var did := {}
		for l: Dictionary in o.left():
			if int(l.get("busy", 0)) != 0 or l.has("sling"):
				continue
			if waits(o, l):
				continue
			if l.has("parcel") and l["in"] and not o.road:
				if l.at in ["store", "shore"] and not did.has("a"):
					l.pos = G.arr(_side_spot(o, l))
					did.a = [l, "side"]
				continue
			if l["in"] and l.at == "store" and not did.has("a") and o.count("shore", true) < HEAP:
				did.a = [l, "shore"]
			elif not l["in"] and l.at in ["shore", "camp"] and not did.has("b"):
				did.b = [l, "store"]
			elif l["in"] and l.at == "shore" and not did.has("c") and o.covered(l):
				var f := _loading(o, l) if o.road else null
				if f:
					did.c = [l, f]
				elif not o.road:
					did.c = [l, "hold"]
			elif not l["in"] and l.at == "boat" and not did.has("d") and _of_boat(o, l) and _of_boat(o, l)._step == "unload":
				did.d = [l, "shore"]
			elif not l["in"] and not o.road and l.at in ["hold", "deck"] and not did.has("d"):
				did.d = [l, "shore"]
		if did.is_empty():
			o.land_toil = 0.0
			break
		for k: String in did:
			if did[k][1] is Ferry:
				(did[k][1] as Ferry).take(did[k][0])
			else:
				_lay(o, did[k][0], did[k][1])
	if o.build > 0 and o.road:
		o.raft.t = float(o.raft.get("t", 0.0)) + work
		if float(o.raft.t) > BUILD / Sky3D.DAY:
			o.raft.t = 0.0
			_raft_done(o)


## Всё из рук и лодок положить на место.
func _rest(o: Order) -> void:
	for id: int in _jobs.keys():
		if _jobs[id].o == o:
			var q: Variant = _jobs[id].q
			if is_instance_valid(q):
				(q as Person)._drop_steps()
			_free(id)
	for f: Variant in o.ferries:
		if is_instance_valid(f):
			(f as Ferry).recall()
	o.ferries.clear()
	for l: Dictionary in o.lots:
		_ground(o, l)


## Ноша, которую некому держать: лежит там, где её последний раз клали.
static func _ground(o: Order, l: Dictionary) -> void:
	for k: String in ["busy", "held", "sling", "f", "wait"]:
		l.erase(k)
	if l.at == "boat":
		l.at = "shore" if l["in"] else "deck"


func _of_boat(o: Order, l: Dictionary) -> Ferry:
	for f: Variant in o.ferries:
		if is_instance_valid(f) and (f as Ferry).hold.any(func(q: Dictionary) -> bool: return is_same(q, l)):
			return f
	return null


## Лодка у берега, в которую ещё войдёт ноша.
func _loading(o: Order, l: Dictionary) -> Ferry:
	for f: Variant in o.ferries:
		if is_instance_valid(f) and (f as Ferry)._step == "load" and (f as Ferry).fits(float(l.kg)) and (l.id != "cannon" or (f as Ferry).craft.kind == "raft"):
			return f
	return null


## Сделка игрока - тоже помощь деревне: об этом узнают те, кто с ней воюет.
func _helped(o: Order, l: Dictionary) -> void:
	if o.mine:
		G.folk.grudge.traded(o.v, l.id, int(l.w))


# --- ноша легла на новое место


func _lay(o: Order, l: Dictionary, to: String) -> void:
	var from: String = l.at
	if from == "boat":
		# В лодке её больше нет, иначе лодка ждала бы разгрузки без конца.
		var f := _of_boat(o, l)
		if f:
			f.let_go(l)
	for k: String in ["busy", "held", "sling", "f", "wait"]:
		l.erase(k)
	if not l["in"] and from in ["hold", "camp"] and to != "hold" and not _unship(o, l, from):
		return
	l.at = to
	if l["in"] and to in ["deck", "hold"] and not l.get("on", false):
		l.on = true
		o.got += int(l.w)
		_helped(o, l)
	if to == "hold" and l["in"]:
		_stow(o, l)
	elif to == "store" and not l["in"]:
		_receive(o, l)
	if to == "side":
		G.folk.parcel.moored(int(l.parcel), crewed(o))
	if o.shore and is_instance_valid(o.shore):
		_show(o)


## Взять проданное из трюма. Кончилось раньше срока - ноша меньше, и цена меньше.
func _unship(o: Order, l: Dictionary, from: String) -> bool:
	var n := int(l.n)
	if o.mine:
		n = draw(o.ship, l.id, n) if from == "hold" else 0
		if from == "camp":
			var c := G.folk.fleet.of(o.ship)
			n = mini(int(l.n), c.count(l.id)) if c else 0
			if c:
				c.store[l.id] = c.count(l.id) - n
		_heavy(o.ship)
		_drew(o, l.id, n)
	else:
		_book(o, l, -1)
	if n < int(l.n):
		l.w = int(l.w) * n / int(l.n)
		l.kg = float(l.kg) * n / int(l.n)
		l.n = n
		if n <= 0:
			o.lots.erase(l)
		_short(o)
		return n > 0
	return true


## Обещанного товара не оказалось: на его цену меньше отпустят и своего, чтобы сделка осталась честной.
func _short(o: Order) -> void:
	if not o.mine:
		return
	var can := o.paid
	for l: Dictionary in o.lots:
		if not l["in"] and not l.get("done", false):
			can += int(l.w)
	for l: Dictionary in o.lots.duplicate():
		if o.bill(true) > can and l["in"] and l.at in ["store", "shore"] and not o.covered(l):
			_undeal(o, l)
	G.say(Lang.t("%s: обещанного товара на судне не хватило, считаем по тому, что привезли") % o.v.name, "bad")


func _stow(o: Order, l: Dictionary) -> void:
	l.done = true
	if l.has("parcel"):
		G.folk.parcel.landed(int(l.parcel), o.ship)
		_heavy(o.ship)
		return
	if not o.mine:
		if not l.get("free", false):
			_book(o, l, 1)
		return
	_drew(o, l.id, -int(l.n))
	var n := Hold.stow(o.ship, l.id, int(l.n))
	if n > 0:
		var c := G.folk.fleet.of(o.ship)
		if c:
			c.add(l.id, n)
		else:
			G.game.drop_sack(o.ship.global_transform * (o.hatch.deck as Vector3) + Vector3(0, 0.3, 0), [{"id": l.id, "n": n}])
		G.say(Lang.t("Трюм полон: %s некуда класть") % Lang.low(Items.title(l.id)), "bad")
	_heavy(o.ship)


## Торгует общим, а монеты себе: для людей это то же, что взять из общего. Купил на свои в общий трюм - вернул.
static func _drew(o: Order, id: String, n: int) -> void:
	var c := G.folk.fleet.of(o.ship) if o.pool == null and is_instance_valid(o.ship) else null
	if c and n != 0:
		c.court.drew(id, n)


## Судовая книга капитана: что сейчас на борту. Еда для соседей идёт отдельной строкой, порциями.
static func _book(o: Order, l: Dictionary, k: int) -> void:
	var load: Dictionary = o.trip.get_or_add("load", {})
	if l.get("food", false):
		o.trip.food = maxf(0.0, float(o.trip.get("food", 0.0)) + Beach._fill(l.id) * int(l.n) * k)
	else:
		load[l.id] = int(load.get(l.id, 0)) + int(l.n) * k
		if int(load[l.id]) <= 0:
			load.erase(l.id)
	if not o.gone:
		var all := load.duplicate()
		if float(o.trip.get("food", 0.0)) > 0.1:
			all["bread"] = 1
		G.folk.harbor._cargo(o.ship, all)


## Груз лёг или ушёл: осадку пересчитают. На судне в рейсе вес не считают, там линию держит команда.
static func _heavy(s: Vehicle) -> void:
	if s.is_physics_processing():
		s._load_dirty = true


## Дошло до склада.
func _receive(o: Order, l: Dictionary) -> void:
	l.done = true
	if l.has("parcel"):
		G.folk.parcel.returned(int(l.parcel))
		return
	var v := o.v
	o.paid += int(l.w)
	if not l.get("back", false):
		_helped(o, l)
	if l.get("free", false):
		return
	if l.get("food", false):
		Larder.add(v, Beach._fill(l.id) * int(l.n))
	else:
		(v.get_or_add("stock", {}) as Dictionary)[l.id] = Market.have(v, l.id) + int(l.n)
		if o.mine and not l.get("back", false):
			G.folk.feed(v, l.id, int(l.n), true)
	if not o.mine and int(l.w) > 0 and G.folk.villages.has(o.seller):
		var a: Dictionary = G.folk.villages[o.seller]
		var pay := mini(int(l.w), int(v.coins))
		v.coins = int(v.coins) - pay
		a.coins = int(a.coins) + pay


# --- деньги


## Излишек сверх всего заказанного товара отдают сразу, как он набрался.
func _pay(o: Order) -> void:
	if not o.mine:
		return
	var due := o.paid - o.bill(true) - o.given
	if due > 0:
		_give(o, due)


func _give(o: Order, n: int) -> void:
	o.given += n
	var from := mini(n, o.purse)
	o.purse -= from
	if from < n:
		# Отложенного не хватило: добавляет казна, а чего нет и в ней, поселение остаётся должно.
		var more := mini(n - from, int(o.v.coins))
		o.v.coins = int(o.v.coins) - more
		if from + more < n:
			o.v.owes = int(o.v.get("owes", 0)) + n - from - more
		from += more
	if from <= 0:
		return
	var me := G.player.global_position
	if o.pool:
		o.pool.add("coin", from)  # сделка на казну: монеты сразу в общий запас
		return
	if me.distance_to(o.pile.origin) < 130.0 or is_instance_valid(o.ship) and me.distance_to(o.ship.global_position) < 70.0 + o.ship._len:
		G.player.bag.gain({"id": "coin", "n": from})
		G.snd.ui("coin", -6.0)
	else:
		o.v.kept = int(o.v.get("kept", 0)) + from  # монеты отложены и ждут хозяина


## Забрать отложенное и старый долг, когда игрок снова здесь.
static func collect(v: Dictionary) -> int:
	var owes := mini(int(v.get("owes", 0)), int(v.get("coins", 0)))
	var n := int(v.get("kept", 0)) + owes
	if n <= 0:
		return 0
	v.coins = int(v.coins) - owes
	v.owes = int(v.get("owes", 0)) - owes
	v.erase("kept")
	if int(v.owes) <= 0:
		v.erase("owes")
	G.player.bag.gain({"id": "coin", "n": n})
	G.say(Lang.t("%s: рассчитались за прошлый товар, монет: %d") % [v.name, n], "ok")
	return n


## Дальше не возят: чего на судне нет - остаётся в деревне, что не снято - остаётся на судне, а начатое доводят до места.
func cancel(o: Order) -> void:
	for l: Dictionary in o.lots.duplicate():
		if l.get("done", false):
			continue
		if l.has("parcel"):
			if not o.mine and l["in"]:
				G.folk.parcel._lose(G.folk.parcel.of(int(l.parcel)), Lang.t("судно уходит"))
			continue
		if l["in"]:
			if l.at in ["store", "shore"]:
				_undeal(o, l)
		elif l.at in ["camp", "hold"]:
			_unjob(o, l)  # с судна ещё не сняли, списывать нечего
			o.lots.erase(l)
		elif l.at == "deck" and not l.has("sling"):
			_unjob(o, l)
			l["in"] = true  # снова вниз, в трюм
			l.w = 0
			l.on = true
	o.build = 0
	_pay(o)
	if o.mine:
		G.say(Lang.t("%s: остаток отменили. Что уже в пути, довезут") % o.v.name, "ok")


## Ношу не продадут. Со склада её ещё не вынесли - снова на полку, а с берега понесут обратно.
func _undeal(o: Order, l: Dictionary) -> void:
	_unjob(o, l)
	if l.at == "store":
		o.lots.erase(l)
		_back(o, l)
		return
	l["in"] = false
	l.w = 0
	l.back = true


func _unjob(o: Order, l: Dictionary) -> void:
	var id := int(l.get("busy", 0))
	if id != 0:
		var q := instance_from_id(id) as Person
		_free(id)
		if is_instance_valid(q) and not q._steps.is_empty():
			q._drop_steps()
	_ground(o, l)


## Товар, который не поехал, снова на полке.
static func _back(o: Order, l: Dictionary) -> void:
	if l.has("parcel"):
		G.folk.parcel.returned(int(l.parcel))
		return
	if l.get("free", false):
		return
	if l.get("food", false):
		Larder.add(o.v, Beach._fill(l.id) * int(l.n))
	else:
		(o.v.get_or_add("stock", {}) as Dictionary)[l.id] = Market.have(o.v, l.id) + int(l.n)


## Судно ушло или утонуло: погруженное - его, всё остальное остаётся на берегу, расчёт по доставленному.
func _abandon(o: Order, why: String) -> void:
	for l: Dictionary in o.lots:
		if not l["in"] and l.at == "boat":
			l.at = "shore"  # лодка догребёт и без судна
	_rest(o)
	o.gone = true
	o.build = 0
	for l: Dictionary in o.lots.duplicate():
		if l.get("done", false):
			continue
		if l.has("parcel"):
			if l.at in ["deck", "hold"]:
				l.done = true
				if is_instance_valid(o.ship) and not o.ship.lost:
					G.folk.parcel.landed(int(l.parcel), o.ship)
			elif l["in"]:
				var p := G.folk.parcel.of(int(l.parcel))
				if not p.is_empty():
					G.folk.parcel._lose(p, why)
				elif l in o.lots:
					o.lots.erase(l)
			continue
		if l["in"]:
			if l.at in ["deck", "hold"]:
				l.done = true
				if o.mine and is_instance_valid(o.ship) and not o.ship.lost:
					_stow(o, l)
			else:
				o.lots.erase(l)
				_back(o, l)
		elif l.at in ["camp", "hold", "deck"]:
			# Проданное ещё на судне. Что успели поднять на палубу, возвращается в трюм.
			if l.at == "deck" and o.mine and is_instance_valid(o.ship) and not o.ship.lost:
				Hold.stow(o.ship, l.id, int(l.n))
			o.lots.erase(l)
	_unview(o)
	if o.mine and not o.parcels():
		G.say(Lang.t("%s: %s. Считаемся по тому, что успели перевезти") % [o.v.name, why], "bad")


func _close(o: Order) -> void:
	o.over = true
	orders.erase(o)
	if o.mine and not o.parcels() and not o.lots.is_empty():
		var due := o.paid - o.got - o.given
		if due > 0:
			_give(o, due)
		var n := {}
		for l: Dictionary in o.lots:
			if l.get("done", false) and not l.get("back", false):
				n[l["in"]] = int(n.get(l["in"], 0)) + 1
		var crew := G.folk.fleet.of(o.ship) if is_instance_valid(o.ship) else null
		if o.gone or not G.folk.report.tell(crew, "cargo %d" % o.id, Lang.t("Груз на борту, капитан, всё по счёту. Сделка с %s закрыта") % o.v.name):
			G.say(Lang.t("%s: всё перевезли. Сделка закрыта") % o.v.name if not o.gone else Lang.t("%s: рассчитались за доставленное") % o.v.name, "ok")
	# Что осталось отложенным, идёт в казну поселения.
	o.v.coins = int(o.v.coins) + o.purse
	o.purse = 0
	_unview(o)
	_unraft(o)


## Плоты больше не нужны: брёвна снова в штабеле.
func _unraft(o: Order) -> void:
	var logs := o.made * LOGS + int(o.raft.n)
	o.made = 0
	o.raft.n = 0
	if logs > 0:
		var put := G.folk.beach.add(o.v, "log", logs) if Beach.has(o.v) else 0
		if put < logs:
			(o.v.get_or_add("stock", {}) as Dictionary)["log"] = Market.have(o.v, "log") + logs - put


# --- люди на берегу


## Позвать свободных жителей: сколько есть дела, но не всю деревню.
func _muster() -> void:
	for o in orders:
		if not o.land or not G.folk._live.has(o.v.id) or o.short and o.ferries.is_empty():
			continue
		var busy := 0
		for j: Dictionary in _jobs.values():
			busy += 1 if j.o == o else 0
		var most := clampi(int(o.v.pop) / 2, 1, [3, 5, 8][Dockside._rank()])
		var near: Person = null
		if busy >= most:
			continue
		var yard: Variant = o.v.get("crew")
		for q: Person in idlers(o.v):
			if o.idle <= 20 and is_instance_valid(yard) and (yard as Crew).lays(q):
				continue  # он строит: на груз зовут других, а его - только если долго никого больше нет
			if near == null or q.global_position.distance_to(o.pile.origin) < near.global_position.distance_to(o.pile.origin):
				near = q
		o.idle = o.idle + 1 if near == null and busy == 0 else 0
		if o.idle > 20 and o.lots.any(func(l: Dictionary) -> bool: return l.has("parcel") and l["in"] and l.at in ["store", "shore"] and not l.get("done", false)):
			near = _spare(o)  # покупку игрока оплатили: ради неё отрывают от обычных дел
		if near:
			var steps := next(o.v, near)
			if not steps.is_empty():
				near.assign(steps)


## Все при деле: ближний, кто ещё ничего не несёт и не держит в руках чужой работы.
func _spare(o: Order) -> Person:
	var best: Person = null
	for q: Variant in G.folk.people:
		if not is_instance_valid(q) or (q as Person).village != o.v or q.brain != null or q.guest or q.kid or q.dead or q.state == "sleep" or q._angry > 0.0 or q._scare > 0.0 or q._steps.is_empty() or q._on or q._load.visible or _jobs.has(q.get_instance_id()):
			continue
		if q._steps[0].has("ride") or q._steps[0].get("late", false) or q._steps.any(func(s: Dictionary) -> bool: return str(s.do) == "wrap"):
			continue
		if best == null or q.global_position.distance_to(o.pile.origin) < best.global_position.distance_to(o.pile.origin):
			best = q
	return best


## Кого можно позвать.
static func idlers(v: Dictionary) -> Array:
	return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).village == v and q.brain == null and not q.guest and not q.kid and not q.dead and q._steps.is_empty() and q.state != "sleep" and q._angry <= 0.0 and q._scare <= 0.0 and q._talk <= 0.0)


## Дело для человека на берегу, шагами для Person. Пусто - дела нет. Им живут и жители, и портовые, и отряд игрока.
func next(v: Dictionary, q: Person) -> Array:
	if not working():
		return []
	for o in orders:
		if is_same(o.v, v):
			var steps := _job(o, q)
			if not steps.is_empty():
				return steps
	return []


## Отряд игрока помогает со своим грузом, если он рядом.
func help(s: Squad, q: Person) -> Array:
	if not working():
		return []
	for o in orders:
		if o.mine and (not s.sea or is_instance_valid(o.ship) and s.vessel == o.ship) and q.global_position.distance_to(o.pile.origin) < 80.0:
			var steps := _job(o, q)
			if not steps.is_empty():
				return steps
	return []


## Судна уже нет, а заказ об этом ещё не узнал: он сверяется раз в полсекунды, а носильщик берёт следующую ношу сразу.
static func _bereft(o: Order) -> bool:
	return not o.gone and (not is_instance_valid(o.ship) or o.ship.lost)


## Что сейчас нужнее: где больше ждёт и меньше рук. near - только у воды (гребцы, пока лодка стоит).
func _job(o: Order, q: Person, near := false) -> Array:
	if _bereft(o):
		return []
	var wait := {}
	for l: Dictionary in o.lots:
		if l.get("done", false) or int(l.get("busy", 0)) != 0 or l.has("sling"):
			continue
		var k := ""
		match str(l.at):
			"store":
				if l["in"] and o.count("shore", true) < HEAP and not waits(o, l):
					k = "out"
			"side":
				k = "home" if not l["in"] else ""  # дальше - дело команды
			"camp":
				k = "camp"
			"shore":
				if not l["in"]:
					k = "home"
				elif o.gone or not o.covered(l):
					pass
				elif not o.road:
					k = "up" if not l.has("parcel") else "side"
				elif not waits(o, l) and _loading(o, l) != null:
					k = "load"
			"boat":
				var f := _of_boat(o, l)
				if not l["in"] and f and f._step == "unload":
					k = "unload"
			"deck":
				if not o.road and not o.gone and not l.has("parcel"):
					k = "down" if not l["in"] else "stow" if o.hands == 0 else ""
			"hold":
				if not o.road and not o.gone and not l["in"] and (o.hands == 0 or bulky(l) and through(o)):
					k = "down"
		if k != "" and not wait.has(k):
			wait[k] = [l, 1]
		elif k != "":
			wait[k][1] = int(wait[k][1]) + 1
	if o.build > 0 and not o.gone and not near:
		if int(o.raft.n) + int(o.raft.way) < LOGS or int(o.raft.n) >= LOGS and not o.raft.lash:
			wait["raft"] = [{}, 3]
	var best := ""
	var bs := 0.0
	for k: String in wait:
		if near and k in ["out", "home", "camp"]:
			continue
		var busy := 1
		for j: Dictionary in _jobs.values():
			busy += 1 if j.o == o and j.kind == k else 0
		var s := minf(6.0, wait[k][1]) / busy * float({"load": 2.0, "unload": 2.0, "raft": 1.2, "stow": 0.8}.get(k, 1.0))
		if s > bs:
			bs = s
			best = k
	if best == "":
		return []
	if best == "raft":
		return _raft_steps(o, q)
	var l: Dictionary = wait[best][0]
	var steps := _steps(o, l, best, q)
	if not steps.is_empty():
		_free(q.get_instance_id())  # прошлое дело бросил только что: та ноша снова ждёт рук, а не числится за ним вечно
		l.busy = q.get_instance_id()
		_jobs[q.get_instance_id()] = {"q": q, "o": o, "lot": l, "kind": best}
	return steps


## Человек больше не при деле: ноша лежит там же, где была.
func _free(id: int) -> void:
	if not _jobs.has(id):
		return
	var j: Dictionary = _jobs[id]
	_jobs.erase(id)
	var l: Dictionary = j.lot
	if int(l.get("busy", 0)) == id:
		for k: String in ["busy", "held", "f", "wait"]:
			l.erase(k)
		_show(j.o)
	if j.get("took", "") == "beach":
		G.folk.beach.add(j.o.v, "log", 1)
	elif j.get("took", "") == "stock":
		j.o.v.stock["log"] = Market.have(j.o.v, "log") + 1
	if j.kind == "raft" and j.has("log"):
		j.o.raft.way = maxi(0, int(j.o.raft.way) - 1)
	elif j.kind == "raft":
		j.o.raft.lash = false


static func _step(go: Vector3, do: String, t: float, carry: String, fn := Callable(), undo := Callable(), r := 1.7) -> Dictionary:
	var s := {"go": go, "r": r, "do": do, "t": t, "carry": carry, "fn": fn}
	if do != "":
		s.face = go
	if undo.is_valid():
		s.undo = undo
	return s


## Дорога по порту идёт через корень пирса, в деревне житель найдёт её сам.
static func _road(o: Order, from: Vector3, to: Vector3, carry: String) -> Array:
	return Dockside.road(o.v, from, to).slice(0, -1).map(func(p: Vector3) -> Dictionary: return _step(p, "", 0.0, carry, Callable(), Callable(), 0.9))


## С какой стороны подходят к штабелю: со стороны берега, и не все в одну точку.
static func _by_pile(o: Order, q: Person) -> Vector3:
	var z := (o.shore as Wares).edge() if is_instance_valid(o.shore) else Vector2(-1.3, 1.3)
	var x := (float(q.seed_v % 5) - 2.0) * 0.5
	var p := o.pile * Vector3(x, 0, z.y)
	if not Dockside._port(o.v).is_empty() and Dockside.pave(p + Vector3(0, 0.5, 0)) == -INF:
		p = o.pile * Vector3(x, 0, z.x)
	if Dockside._port(o.v).is_empty():
		p.y = G.world.top(p.x, p.z)
	return p


func _steps(o: Order, l: Dictionary, kind: String, q: Person) -> Array:
	var id := q.get_instance_id()
	var undo := func() -> void: _free(id)
	var look := Wares.look(l.id, int(l.i))
	var store := Beach.store(o.v) if not l.has("from") else G.vec(l.from)
	var pile := _by_pile(o, q)
	var grab := func() -> void:
		if int(l.get("busy", 0)) != id:
			q._drop_steps.call_deferred()
			return
		l.held = true
		_show(o)
		G.snd.at("place_wood2", q.global_position, -12.0)
	var put := func(to: String) -> void:
		if int(l.get("busy", 0)) != id:
			return
		_jobs.erase(id)
		_lay(o, l, to)
		G.snd.at("place_wood", q.global_position, -9.0)
	var more := func() -> void:
		# Дело не кончилось - идёт за следующей, а не гулять.
		if (q.brain == null or q.brain is Dockside.Porter) and q._steps.is_empty() and working() and not (o.short and o.ferries.is_empty()):
			q._steps.append_array(_job(o, q))
	var a := Vector3.INF
	var b := Vector3.INF
	var to := ""
	if l.has("parcel") and not o.road and kind in ["out", "side"]:
		return _to_side(o, l, store if kind == "out" else pile, q, look, grab, put, more, undo)
	match kind:
		"own":
			# От сходен на палубу, поставил, привязал и назад на причал.
			var s := o.ship
			var spot: Vector3 = o.hatch.deck if not l.has("spot") else G.vec(l.spot)
			var walk := func(x: Vector3, y: Vector3) -> Array: return Berth.way(s, x, y).map(func(p: Vector3) -> Dictionary: return {"on": s, "p": p}) if not o.hatch.flat else [{"on": s, "p": y}]
			var up: Array = [{"p": o.foot}, {"on": s, "p": o.rail}, {"on": s, "p": o.step_in}] + walk.call(o.step_in, spot) + [{"on": s, "p": spot, "do": "tie", "t": 3.4, "carry": "", "fn": put.bind("hold")}]
			var down: Array = walk.call(spot, o.step_in) + [{"on": s, "p": o.step_in}, {"on": s, "p": o.rail}, {"p": o.foot}]
			var at := G.vec(l.pos)
			return _road(o, q.global_position, at, "") + [_step(at, "lift", 1.0, "", grab, undo), ride(up + down, look, undo)]
		"out":
			a = store
			b = pile
			to = "shore"
		"home":
			a = pile if l.at != "side" else G.vec(l.pos)
			b = store
			to = "store"
		"camp":
			var c := G.folk.fleet.of(o.ship)
			a = c.depot if c and c.depot != Vector3.INF else pile
			b = pile
			to = "shore"
		"load":
			var f := _loading(o, l)
			l.f = f.get_instance_id()
			var bank := f.bank()
			return _road(o, q.global_position, pile, "") + [_step(pile, "lift", 0.9, "", grab, undo)] + _road(o, pile, bank, look) + [_step(bank, "drop", 0.8, look, func() -> void:
				if int(l.get("busy", 0)) == id:
					_jobs.erase(id)
					for k: String in ["busy", "held", "f"]:
						l.erase(k)
					if is_instance_valid(f) and f._step == "load":
						f.take(l)
					_show(o)
				more.call(), undo, 1.9)]
		"unload":
			var f := _of_boat(o, l)
			var bank := f.bank()
			return _road(o, q.global_position, bank, "") + [_step(bank, "lift", 0.9, "", func() -> void:
				if int(l.get("busy", 0)) != id or not is_instance_valid(f):
					q._drop_steps.call_deferred()
					return
				# Из лодки ноша уходит в руки, а если её уронят, останется на берегу.
				f.let_go(l)
				l.at = "shore"
				l.held = true
				_show(o), undo, 1.9)] + _road(o, bank, pile, look) + [_step(pile, "drop", 0.7, look, func() -> void:
				put.call("shore")
				more.call(), undo)]
		"up", "down", "stow":
			if kind != "stow" and bulky(l) and gear(o.v, o.ship, o.hatch.deck).is_valid():
				return _by_tackle(o, l, kind == "up", q, look, pile, grab, put, more, undo)
			return _by_gang(o, l, kind, q, look, pile, grab, put, more, undo)
	return _road(o, q.global_position, a, "") + [_step(a, "lift", 1.0, "", grab, undo)] + _road(o, a, b, look) + [_step(b, "drop", 0.7, look, func() -> void:
		put.call(to)
		more.call(), undo)]


## Заказ из лавки: от прилавка прямо к сходням. На борт посыльный не ступает.
func _to_side(o: Order, l: Dictionary, from: Vector3, q: Person, look: String, grab: Callable, put: Callable, more: Callable, undo: Callable) -> Array:
	var g: Vector3 = o.root[0] if not o.root.is_empty() else o.foot
	var at := _side_spot(o, l)
	l.pos = G.arr(at)
	var there: Array = o.root.map(func(p: Vector3) -> Dictionary: return {"p": p})  # с самого корня: сбоку на мостки лезли из воды
	var back := there.duplicate()
	back.reverse()
	return _road(o, q.global_position, from, "") + [_step(from, "lift", 1.0, "", grab, undo)] + _road(o, from, g, look) + [_step(g, "", 0.0, look, Callable(), Callable(), 0.9), ride(there + [{"p": at, "do": "drop", "t": 0.8, "carry": "", "fn": put.bind("side")}] + back + [{"p": g, "do": "", "t": 0.1, "carry": "", "fn": more}], look, undo)]


## Через борт по сходням. Есть на палубе свои - кладут у люка, нет - несут сами до места в трюме.
func _by_gang(o: Order, l: Dictionary, kind: String, q: Person, look: String, pile: Vector3, grab: Callable, put: Callable, more: Callable, undo: Callable) -> Array:
	var s := o.ship
	var g: Vector3 = o.root[0] if not o.root.is_empty() else o.foot
	var up := []
	for p: Vector3 in o.root:  # с самого корня: сбоку на мостки лезли из воды
		up.append({"p": p})
	up.append({"p": o.foot})
	up.append({"on": s, "p": o.rail})
	up.append({"on": s, "p": o.step_in})
	var down := up.duplicate()
	down.reverse()
	if o.root.is_empty():
		down.append({"p": g})
	var deck: Vector3 = o.hatch.deck
	var hold: Vector3 = o.hatch.hold if not l.has("spot") else G.vec(l.spot)
	var last_do := {"do": "drop", "t": 0.7} if not l.has("parcel") else {"do": "tie", "t": 3.4}  # заказ на палубе ещё и крепят
	var way := func(a: Vector3, b: Vector3) -> Array: return Berth.way(s, a, b).map(func(p: Vector3) -> Dictionary: return {"on": s, "p": p}) if not o.hatch.flat else [{"on": s, "p": b}]
	match kind:
		"up":
			var at := deck if o.hands > 0 else hold
			var pts: Array = up + way.call(o.step_in, at)
			pts[-1].merge(last_do if at == hold else {"do": "drop", "t": 0.7})
			pts[-1].merge({"carry": "", "fn": put.bind("deck" if o.hands > 0 and not o.hatch.flat else "hold")})
			return _road(o, q.global_position, pile, "") + [_step(pile, "lift", 1.0, "", grab, undo)] + _road(o, pile, g, look) + [_step(g, "", 0.0, look, Callable(), Callable(), 0.9), ride(pts + way.call(at, o.step_in) + down.slice(1), look, undo)]
		"down":
			var at := deck if l.at == "deck" else hold
			var pts: Array = up + way.call(o.step_in, at)
			pts[-1].merge({"do": "lift", "t": 0.9, "carry": look, "fn": grab})
			return _road(o, q.global_position, g, "") + [_step(g, "", 0.0, "", Callable(), Callable(), 0.9), ride(pts + way.call(at, o.step_in) + down.slice(1), "", undo)] + _road(o, g, pile, look) + [_step(pile, "drop", 0.7, look, func() -> void:
				put.call("shore")
				more.call(), undo)]
	var first: Array = up + way.call(o.step_in, deck)
	first[-1].merge({"do": "lift", "t": 0.9, "carry": look, "fn": grab})
	var last: Array = way.call(deck, hold)
	last[-1].merge(last_do)
	last[-1].merge({"carry": "", "fn": put.bind("hold")})
	return _road(o, q.global_position, g, "") + [_step(g, "", 0.0, "", Callable(), Callable(), 0.9), ride(first + last + way.call(hold, o.step_in) + down.slice(1), "", undo)]


## Тяжёлое у причала: до сходней несут, а там стропят и поднимают. Тянет тот же, кто принёс.
func _by_tackle(o: Order, l: Dictionary, up: bool, q: Person, look: String, pile: Vector3, grab: Callable, put: Callable, more: Callable, undo: Callable) -> Array:
	var id := q.get_instance_id()
	var g: Vector3 = o.root[0] if not o.root.is_empty() else o.foot
	var there: Array = o.root.map(func(p: Vector3) -> Dictionary: return {"p": p})  # с самого корня: сбоку на мостки лезли из воды
	var side := (o.foot - o.ship.global_position) * Vector3(1, 0, 1)
	var stand := o.foot + side.normalized().cross(Vector3.UP) * 0.9
	var hook := o.foot + Vector3(0, 0.05, 0)
	var back: Array = o.root.slice(1)
	back.reverse()
	back = back.map(func(p: Vector3) -> Dictionary: return {"p": p}) + [{"p": g}]
	if up:
		var pull := {"p": stand, "do": "haul", "t": HOIST + 1.4, "carry": "", "fn": Callable()}
		return _road(o, q.global_position, pile, "") + [_step(pile, "lift", 1.0, "", grab, undo)] + _road(o, pile, g, look) + [_step(g, "", 0.0, look, Callable(), Callable(), 0.9), ride(there + [{"p": hook, "do": "drop", "t": 0.7, "carry": "", "fn": func() -> void:
			if int(l.get("busy", 0)) != id:
				return
			_jobs.erase(id)
			for k: String in ["busy", "held", "f"]:
				l.erase(k)
			hoist(o, l, true, {"p": hook}, func(to: String) -> void: _lay(o, l, to))}, pull] + back, look, undo)]
	var wait := {"p": stand, "do": "haul", "t": HOIST + 1.5, "carry": "", "fn": Callable(), "begin": func() -> void:
		if int(l.get("busy", 0)) == id:
			hoist(o, l, false, {"p": hook}, func(_to: String) -> void: l.wait = true)}
	var pick := {"p": hook, "do": "lift", "t": 0.8, "carry": look, "fn": func() -> void:
		l.erase("wait")
		grab.call()}
	return _road(o, q.global_position, g, "") + [_step(g, "", 0.0, "", Callable(), Callable(), 0.9), ride(there + [wait, pick] + back, "", undo)] + _road(o, g, pile, look) + [_step(pile, "drop", 0.7, look, func() -> void:
		put.call("shore")
		more.call(), undo)]


const PACE := 1.35


## Путь по настилу, сходням и палубе: точки в осях земли или судна, на некоторых останавливаются и делают дело.
## Точка: {p - где, on - в чьих осях, do, t - чем и сколько занят, fn - что из этого вышло, carry - что после этого в руках}.
static func ride(pts: Array, carry: String, undo := Callable()) -> Dictionary:
	var box := {"i": 0, "k": 0.0, "wait": 0.0, "from": {}}
	var at := func(e: Dictionary) -> Vector3:
		if not e.has("on"):
			return e.p
		return (e.on as Node3D).global_transform * (e.p as Vector3) if is_instance_valid(e.on) else Vector3.INF
	var out := {"go": Vector3.INF, "r": 1.0, "do": "", "t": 999.0, "carry": carry, "pace": 0.0, "fn": Callable()}
	if undo.is_valid():
		out.undo = undo
	out.ride = func(q: Person, dt: float) -> bool:
		var me: Dictionary = q._steps[0]
		if (box.from as Dictionary).is_empty():
			box.from = {"p": q.global_position}
		q.velocity = Vector3.ZERO
		if float(box.wait) > 0.0:
			var here: Dictionary = box.from
			var p: Vector3 = at.call(here)
			if p == Vector3.INF:
				return _astray(q, undo)
			if not here.has("on"):
				var y := Boarding.sole(p)
				p.y = y if absf(y - p.y) < 0.5 else p.y
			q.global_position = p
			q.state = "work"
			me.pace = 0.0
			box.wait = float(box.wait) - dt
			if float(box.wait) <= 0.0:
				me.do = ""
				if (here.fn as Callable).is_valid():
					(here.fn as Callable).call()
				if q._steps.is_empty() or not is_same(q._steps[0], me):
					return false
				me.carry = here.get("carry", "")
			return false
		if int(box.i) >= pts.size():
			return true
		var e: Dictionary = pts[box.i]
		var a: Vector3 = at.call(box.from)
		var b: Vector3 = at.call(e)
		if a == Vector3.INF or b == Vector3.INF:
			return _astray(q, undo)
		var v := b - a
		# По земле и настилу - по тому, что под ногами: прямая от берега к середине мостков шла сквозь доски.
		var soil: bool = not e.has("on") and not (box.from as Dictionary).has("on") and G.flat(v).length() > 0.05
		var pace := q._wade(PACE, dt) if soil else PACE
		if soil and Boarding.sole(q.global_position, b.y) > q.global_position.y + 0.3:
			# Подплыл или подошёл к настилу сбоку: сперва лезет на него.
			q.global_position.y += dt * Boarding.CLIMB * 2.0
			me.pace = 0.0
			me.rising = true
			return false
		me.erase("rising")
		box.k = float(box.k) + dt * pace * (1.0 if me.carry == "" else 0.9) / maxf(0.05, G.flat(v).length() if soil else v.length())
		var foot := a.lerp(b, minf(1.0, box.k))
		if soil:
			foot.y = move_toward(q.global_position.y, Boarding.sole(Vector3(foot.x, q.global_position.y, foot.z), b.y), dt * 4.0)
		q.global_position = foot
		q.state = "walk"
		me.pace = PACE if v.length() > 0.1 else 0.0
		if G.flat(v).length() > 0.08:
			q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 9.0))
		if float(box.k) >= 1.0:
			box.from = e if not soil else e.merged({"p": q.global_position}, true)
			box.k = 0.0
			box.i = int(box.i) + 1
			if e.has("do"):
				box.wait = e.t
				me.do = e.do
				if e.has("begin"):
					(e.begin as Callable).call()
		return false
	return out


## Судна под ногами больше нет.
static func _astray(q: Person, undo: Callable) -> bool:
	if undo.is_valid():
		undo.call()
	q.state = "idle"
	return true


## Пока лодок мало, вяжут плоты: пять брёвен к воде - со штабеля, со склада, а нет - выловленных у берега, - и ремни поперёк.
func _raft_steps(o: Order, q: Person) -> Array:
	var id := q.get_instance_id()
	var undo := func() -> void: _free(id)
	var at := bank_at(o, _slip(o))
	if int(o.raft.n) >= LOGS:
		o.raft.lash = true
		_jobs[id] = {"q": q, "o": o, "lot": {}, "kind": "raft"}
		return _road(o, q.global_position, at, "") + [_step(at, "build", 8.0, "", func() -> void:
			if _jobs.has(id):
				_jobs.erase(id)
				_raft_done(o), undo, 2.2)]
	o.raft.way = int(o.raft.way) + 1
	_jobs[id] = {"q": q, "o": o, "lot": {}, "kind": "raft", "log": true}
	var from := Beach._spot(o.v, "log", true) if Beach.has(o.v) else Vector3.INF
	var src := "beach"
	if from == Vector3.INF:
		src = "stock" if Market.have(o.v, "log") > 0 else "drift"
		from = Beach.store(o.v) if src == "stock" else at + (o.pile.basis.x * 5.0 if Dockside._port(o.v).is_empty() else (o.pile.origin - at).normalized() * 3.0)
	var take := func() -> void:
		if not _jobs.has(id):
			q._drop_steps.call_deferred()
			return
		# Унёс кто-то раньше - возьмёт выловленное у берега, но вернуть на место тогда нечего.
		if src == "beach" and G.folk.beach.add(o.v, "log", -1) > 0:
			_jobs[id].took = "beach"
		elif src == "stock" and Market.have(o.v, "log") > 0:
			o.v.stock["log"] = Market.have(o.v, "log") - 1
			_jobs[id].took = "stock"
	return _road(o, q.global_position, from, "") + [_step(from, "lift", 1.0, "", take, undo)] + _road(o, from, at, "log") + [_step(at, "drop", 0.8, "log", func() -> void:
		if _jobs.has(id):
			_jobs[id].erase("took")
			_free(id)
			o.raft.n = int(o.raft.n) + 1
			_framed(o)
			G.snd.any("splash", 3, at, -8.0), undo, 2.2)]


## Где вяжут: у воды на первом свободном месте.
static func _slip(o: Order) -> Vector3:
	return o.docks[mini(o.docks.size() - 1, 2 if o.docks.size() > 3 else 0)][0]


func _raft_done(o: Order) -> void:
	o.raft = {"n": 0, "way": o.raft.way, "lash": false}
	o.build = maxi(0, o.build - 1)
	o.rafts += 1
	o.made += 1
	o.fit = 0.0
	_framed(o)
	G.snd.any("creak", 3, _slip(o), -4.0)
	if o.mine:
		G.say(Lang.t("%s: плот готов, возим и на нём") % o.v.name + (Lang.t(", вяжем следующий") if o.build > 0 else ""), "ok")


## Начатый плот на воде: столько брёвен, сколько уже принесли.
func _framed(o: Order) -> void:
	if is_instance_valid(o.frame):
		o.frame.queue_free()
	o.frame = null
	if int(o.raft.n) <= 0 or not o.sea and not o.land:
		return
	var st := {"id": "lograft", "n": 1, "logs": []}
	for i in mini(LOGS, int(o.raft.n)):
		st.logs.append({"id": "log", "n": 1})
	o.frame = Rafting.craft(st)
	G.folk.add_child(o.frame)
	var p := _slip(o)
	o.frame.global_transform = Transform3D(Basis(Vector3.UP, float(o.docks[mini(o.docks.size() - 1, 2 if o.docks.size() > 3 else 0)][1])), Vector3(p.x, Dockside.mirror(p) - 0.12, p.z))


# --- подъём через борт


## Тяжёлое и объёмное: на плечо не взять, по сходням не пронести.
static func bulky(l: Dictionary) -> bool:
	return float(l.kg) >= BULKY and Wares.look(l.id, int(l.i)) in ["crate", "trunk", "keg", "bale", "log", "cannon"]


## Есть ли люк, сквозь который груз опускают прямо в трюм.
static func through(o: Order) -> bool:
	return o.hatch.has("mouth") and not o.hatch.flat


## Чем поднять: портовый кран рядом или блок на ближней мачте. Возвращает, где висит блок, пусто - поднимать нечем.
static func gear(v: Dictionary, s: Vehicle, by: Vector3) -> Callable:
	var port := Dockside._port(v)
	if port.has("crane"):
		var c := G.vec(port.crane)
		var to := (s.global_position - c) * Vector3(1, 0, 1)
		if to.length() < 6.0 + s._len * 0.4:
			var tip := c + to.normalized() * minf(to.length(), 6.5) + Vector3(0, 7.4, 0)
			return func() -> Vector3: return tip
	var bd := 1e9
	var at := Vector3.INF
	for p in s.parts:
		if p.item == "mast" and p.data.get("step", "") != "bow" and absf(p.xf.origin.z - by.z) < bd:
			bd = absf(p.xf.origin.z - by.z)
			at = Vector3(p.xf.origin.x, by.y + minf(6.0, p.size.x * 0.55), p.xf.origin.z)
	if at == Vector3.INF:
		return Callable()
	return func() -> Vector3: return s.global_transform * at if is_instance_valid(s) else Vector3.INF


## Одна ноша через борт, вверх или вниз. place - где она за бортом: {p} на причале, {boat, p} в осях лодки. done получает, куда легла:
## "deck" или "hold". Единственное место, где груз поднимают: через него ходят и лодки, и причал. Возвращает, сколько это займёт, с.
func hoist(o: Order, l: Dictionary, up: bool, place: Dictionary, done: Callable) -> float:
	if not is_instance_valid(o.ship) or o.ship.lost:
		return 0.1  # поднимать некуда: ноша остаётся, где лежала
	var s := o.ship
	var outside := func() -> Vector3:
		if not place.has("boat"):
			return place.p
		return (place.boat as Node3D).global_transform * (place.p as Vector3) if is_instance_valid(place.boat) else Vector3.INF
	l.sling = true
	_show(o)
	var deep := bulky(l) and through(o) and not l.has("parcel")  # заказ игрока ставят на палубу
	var at: Vector3 = o.hatch.mouth if deep else o.hatch.deck
	var inside := func() -> Vector3: return s.global_transform * at if is_instance_valid(s) else Vector3.INF
	var rail := func() -> float: return (s.global_transform * Vector3(0, brim(s, at.z), at.z)).y if is_instance_valid(s) else 0.0
	var high: bool = rail.call() - (outside.call() as Vector3).y > 1.1
	var top := gear(o.v, s, at) if high else Callable()
	if high and not top.is_valid():
		top = func() -> Vector3: return s.global_transform * (at + Vector3(0, 4.2, 0)) if is_instance_valid(s) else Vector3.INF  # шлюпбалка
	var secs := (HOIST + (1.4 if deep else 0.0)) if high else 1.7
	var g := Lading.Sling.new(Wares.look(l.id, int(l.i)), outside if up else inside, inside if up else outside, top, func() -> void:
		l.erase("sling")
		done.call("hold" if deep or o.hatch.flat else "deck"), secs)
	g.over = rail
	g.stay = 1.6 if not up and not o.road else 0.0  # лежит у сходен, пока её не подхватят
	G.folk.add_child(g)
	return secs


# --- на палубе


## Ноша, за которую взяться между палубой и трюмом.
func deck_job(o: Order, guest := false) -> Dictionary:
	if o.gone or _bereft(o) or not working():
		return {}
	# Заказ игрока принимают только свои: гребец чужой лодки его не касается.
	if not guest:
		for l: Dictionary in o.lots:
			if l.has("parcel") and l["in"] and not l.get("done", false) and l.at in ["side", "deck"] and int(l.get("busy", 0)) == 0 and not l.has("sling"):
				return l
	if o.hatch.get("flat", true):
		return {}
	var up := 0
	var out := {}
	for l: Dictionary in o.lots:
		if l.get("done", false) or l.has("parcel"):
			continue
		if not l["in"] and l.at == "deck":
			up += 1
		if int(l.get("busy", 0)) != 0 or l.has("sling"):
			continue
		if l["in"] and l.at == "deck":
			return l
		if out.is_empty() and not l["in"] and l.at == "hold" and not (bulky(l) and through(o)):
			out = l  # тяжёлое поднимут талями прямо сквозь люк
	return out if up < 7 else {}


## Человек на палубе носит между люком и трюмом. Им живут и команда игрока, и матросы капитанов, и старший деревенской лодки.
class Stower extends RefCounted:
	var o: Order
	var at := Vector3.ZERO  # где стоит, в осях судна
	var base := Vector3.ZERO
	var task := ""
	var pace := 0.0
	var guest := false  # старший чужой лодки
	var _lot: Variant = null
	var _way: Array = []
	var _rung := false  # на трапе
	var _step := 0
	var _t := 0.0
	var _slack := 0.0  # сколько ждёт следующую ношу
	var _firm := 0.0  # столько ещё идёт к себе, не оборачиваясь
	var _off := Vector3.INF  # где сошёл с трапа
	var _wait := 0.0  # сколько ждёт, пока трап освободится

	func _init(of: Order, from: Vector3) -> void:
		o = of
		at = from
		base = from

	## true - ещё занят.
	func step(q: Person, dt: float) -> bool:
		task = ""
		pace = 0.0
		if _way.is_empty() and o.rung == get_instance_id():
			o.rung = 0
		if not is_instance_valid(o.ship) or o.over and _step != 5 or o.gone:
			drop(q)
			return false
		if _step == 5:
			# Поставил заказ игрока - крепит его верёвкой.
			q.state = "work"
			task = "tie"
			q.global_position = o.ship.global_transform * at
			_t += dt
			if _t > 3.4:
				_t = 0.0
				_step = 0
				_way = Berth.way(o.ship, at, base)
			return true
		var F := G.folk.freight
		if _lot == null:
			# Палуба полна - работы нет, грузчик снял одну ношу - снова есть. Матрос метался между люком и своим местом на каждую: теперь сперва
			# ждёт там, где стоит, а уж пошёл к себе - идёт.
			_firm -= dt
			var l := F.deck_job(o, guest) if _firm <= 0.0 else {}
			if not l.is_empty():
				_slack = 0.0
				_lot = l
				l.busy = get_instance_id()
				_step = 0
				_way = Berth.way(o.ship, at, _post(_from(), q)) if l.at != "side" else _overboard(l)
			elif _step != 9 and at.distance_to(base) > 0.5 and _slack < 4.0 and not _rung:
				_slack += dt
				_way = []
				q.global_position = o.ship.global_transform * at
				q.velocity = Vector3.ZERO
				q.state = "idle"
				return true
			elif _step != 9 and at.distance_to(base) > 0.5:
				_step = 9
				_slack = 0.0
				_firm = 3.0
				_way = Berth.way(o.ship, at, base)
			elif _way.is_empty():
				_step = 0
				return false
		if _lot != null and int((_lot as Dictionary).get("busy", 0)) != get_instance_id():
			_lot = null  # заказ отменили или время прыгнуло
			q._carry("")
			return true
		if not _way.is_empty():
			_walk(q, dt)
			return true
		if _lot == null:
			return true
		if _step == 6:
			# Тянут на верёвке: груз поднимается сам собой, пока держат канат.
			q.state = "work"
			task = "haul"
			q.global_position = o.ship.global_transform * at
			if not (_lot as Dictionary).has("sling"):
				_lot = null
				_step = 0
			return true
		if _step == 0 and (_lot as Dictionary).at == "side" and _roped(_lot):
			_step = 6
			var up := _lot as Dictionary
			F.hoist(o, up, true, {"p": G.vec(up.pos)}, func(to: String) -> void: F._lay(o, up, to))
			return true
		q.state = "work"
		task = "lift" if _step == 0 else "drop"
		_t += dt
		q.global_position = o.ship.global_transform * at
		if _t < (0.9 if _step == 0 else 0.7):
			return true
		_t = 0.0
		var l := _lot as Dictionary
		if _step == 0:
			_step = 1
			l.held = true
			q._carry(Wares.look(l.id, int(l.i)))
			var to := _to() if l.has("spot") else _post(_to(), q)
			_way = Berth.way(o.ship, at, to) if l.at != "side" else _ashore_way() + Berth.way(o.ship, o.step_in, to)
		else:
			_lot = null
			_step = 5 if l.has("parcel") else 0
			q._carry("")
			F._lay(o, l, "hold" if l["in"] else "deck")
			G.snd.at("place_wood2", q.global_position, -9.0)
		F._show(o)
		return true

	## Тяжёлое с причала поднимают на верёвке, лёгкое приносят по сходням.
	func _roped(l: Dictionary) -> bool:
		return Freight.bulky(l) and Freight.gear(o.v, o.ship, o.hatch.deck).is_valid()

	## К заказу у борта: к месту у сходен, а если нести - по ним на причал.
	func _overboard(l: Dictionary) -> Array:
		var way := Berth.way(o.ship, at, o.step_in)
		if _roped(l):
			return way
		var inv := o.ship.global_transform.affine_inverse()
		return way + [o.rail, inv * o.foot, inv * G.vec(l.pos)]

	func _ashore_way() -> Array:
		return [o.ship.global_transform.affine_inverse() * o.foot, o.rail, o.step_in]

	func _from() -> Vector3:
		return o.hatch.deck if (_lot as Dictionary)["in"] else o.hatch.hold

	func _to() -> Vector3:
		if (_lot as Dictionary).has("spot"):
			return G.vec(_lot.spot)
		return o.hatch.hold if (_lot as Dictionary)["in"] else o.hatch.deck

	## Своё место у точки p: где не стоит и куда не идёт другой, и не у самого трапа. Кругом тесно - сама точка.
	func _post(p: Vector3, q: Person) -> Vector3:
		var me := get_instance_id()
		o.posts.erase(me)
		var ends := []
		for l: Build.Piece in Berth._fixed(o.ship).ladders:
			for e: float in [-0.5, 0.5]:
				ends.append(l.xf * Vector3(0, l.size.y * e, 0))
		var out := p
		for i in 17:
			var c := p if i == 0 else p + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * (0.7 if i < 9 else 1.25)
			var near := func(a: Vector3, r: float) -> bool: return absf(a.y - c.y) < 1.0 and Vector2(a.x - c.x, a.z - c.z).length() < r
			if ends.any(near.bind(0.6)) or _others().any(func(s: Stower) -> bool: return near.call(o.posts[s.get_instance_id()], 0.6) or s._way.is_empty() and near.call(s.at, 0.6)):
				continue
			var w := o.ship.global_transform * c
			if G.folk.people.any(func(b: Variant) -> bool: return is_instance_valid(b) and b != q and (b as Person).state != "walk" and (b as Person).global_position.distance_to(w) < 0.55):
				continue
			if i > 0 and not Berth._free(o.ship, p, c):
				continue
			out = c
			break
		o.posts[me] = out
		return out

	## Остальные грузчики этого заказа.
	func _others() -> Array:
		var out := []
		for id: int in o.posts.keys():
			if not is_instance_id_valid(id):
				o.posts.erase(id)
			elif id != get_instance_id():
				out.append(instance_from_id(id))
		return out

	static func _steep(v: Vector3) -> bool:
		return absf(v.y) > 0.3 and absf(v.y) > G.flat(v).length() * 0.6

	## Идёт к трапу, а на нём уже кто-то есть или перед ним стоит очередь: ждёт в шаге. Полминуты прошло - лезет, не вечно же стоять.
	func _held_up(dt: float) -> bool:
		var me := get_instance_id()
		if o.rung == me or _rung:
			return false
		var k := -1
		for i in _way.size():
			if _steep((_way[i] as Vector3) - (at if i == 0 else _way[i - 1])):
				k = i
				break
		if k < 0:
			return false
		var foot: Vector3 = at if k == 0 else _way[k - 1]
		var by: Object = instance_from_id(o.rung) if o.rung != 0 and is_instance_id_valid(o.rung) else null
		var stop := false
		if at.distance_to(foot) < 0.95:
			if by == null or _wait > 30.0:
				o.rung = me
				_wait = 0.0
				return false
			stop = true
		var on := (_way[0] as Vector3) - at
		for s: Stower in _others():
			stop = stop or s._wait > 0.0 and s.at.distance_to(at) < 0.65 and on.dot(s.at - at) > 0.0 and s._wait >= _wait
		_wait = _wait + dt if stop else 0.0
		return stop

	## Сошёл с трапа и отошёл от него: следующий.
	func _clear_rungs() -> void:
		if _rung:
			_off = at
		elif o.rung == get_instance_id() and _off != Vector3.INF and (at.distance_to(_off) > 0.7 or _way.is_empty()):
			o.rung = 0
			_off = Vector3.INF

	func _walk(q: Person, dt: float) -> void:
		if _held_up(dt):
			pace = 0.0
			q.global_position = o.ship.global_transform * at
			q.velocity = Vector3.ZERO
			q.state = "idle"
			return
		var v: Vector3 = (_way[0] as Vector3) - at
		pace = 1.5
		if v.length() <= pace * dt:
			at = _way.pop_front()
		else:
			at += v.normalized() * pace * dt
		var w := o.ship.global_basis * v
		if G.flat(w).length() > 0.05:
			q._yaw = lerp_angle(q._yaw, atan2(-w.x, -w.z), 1.0 - exp(-dt * 9.0))
		q.global_position = o.ship.global_transform * at
		q.velocity = Vector3.ZERO
		q.state = "walk"
		_clear_rungs()
		if absf(v.y) < 0.03 or _way.is_empty():
			_rung = false
		elif absf(v.y) > 0.3 and absf(v.y) > G.flat(v).length() * 0.6:
			_rung = true  # и последнюю ступень, и по наклонной лестнице
		if _rung:
			q.state = "work"  # по трапу лезут, а не шагают в воздухе
			task = "climb"
			pace = 0.0
		else:
			q.step_over(dt, o.ship)

	## Отходил по другому делу, на обед или по тревоге: продолжает оттуда, где стоит сейчас.
	func resume(from: Vector3) -> void:
		if at.distance_to(from) < 0.3:
			return
		var to: Vector3 = _way[-1] if not _way.is_empty() else at
		at = from
		_way = Berth.way(o.ship, at, to) if is_instance_valid(o.ship) else []

	func drop(q: Person) -> void:
		if _lot != null and int((_lot as Dictionary).get("busy", 0)) == get_instance_id():
			(_lot as Dictionary).erase("busy")
			(_lot as Dictionary).erase("held")
		_lot = null
		o.posts.erase(get_instance_id())
		if o.rung == get_instance_id():
			o.rung = 0
		if is_instance_valid(q):
			q._carry("")


## Команда игрока сама берётся за груз на палубе. true - занят.
func on_deck(b: Mate, q: Person, dt: float) -> bool:
	if b.stow == null:
		var o := of_ship(b.ship)
		if o == null or not o.sea or deck_job(o).is_empty():
			return false
		b.stow = Stower.new(o, b.post.at)
	b.stow.resume(b.post.at)
	if b.stow.step(q, dt):
		b.post.at = b.stow.at
		b.post.yaw = q._yaw - b.ship.global_rotation.y
		b.stride = b.stow.pace
		b.task = b.stow.task
		return true
	b.post.at = b.stow.at
	b.stow = null
	b._goal = {"at": b.post.at, "yaw": b.post.yaw}  # назад на свой пост
	return false


# --- вид


func _view(o: Order) -> void:
	var on := (o.sea or o.land) and not o.over
	if not on:
		_unview(o)
		return
	if not is_instance_valid(o.shore):
		o.shore = Wares.new(o, true)
		o.shore.transform = o.pile
		G.game.add_child(o.shore)
	if not o.gone and not o.hatch.flat and not is_instance_valid(o.deck):
		o.deck = Wares.new(o, false)
		o.ship.add_child(o.deck)
		o.deck.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), o.hatch.deck)
	if not o.gone and not o.road and not is_instance_valid(o.gang) and G.terrain.loaded(o.foot):
		o.gang = Wares.Gangway.new(o.ship, o.foot + Vector3(0, 0.05, 0), o.rail)
		G.game.add_child(o.gang)
	_show(o)


func _show(o: Order) -> void:
	for w: Array in [[o.shore, "shore"], [o.deck, "deck"]]:
		if not is_instance_valid(w[0]):
			continue
		var list := []
		var kg := 0.0
		for l: Dictionary in o.lots:
			if l.at == w[1] and not l.get("done", false) and not l.get("held", false) and not l.has("sling") and not l.has("wait"):
				list.append([l.id, l.n, l.i])
				kg += float(l.kg)
		(w[0] as Wares).lay(list)
		if w[1] == "deck" and o.mine and is_instance_valid(o.ship) and absf(o.ship.deck_kg - kg) > 1.0:
			o.ship.deck_kg = kg
			_heavy(o.ship)


func _unview(o: Order) -> void:
	for n: Variant in [o.shore, o.deck, o.gang, o.frame]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	o.shore = null
	o.deck = null
	o.gang = null
	o.frame = null
	if is_instance_valid(o.ship) and o.ship.deck_kg > 0.0:
		o.ship.deck_kg = 0.0
		_heavy(o.ship)


## Сколько где: для экрана и подписи у штабеля.
func tally(o: Order) -> Dictionary:
	var out := {"store": 0, "shore": 0, "side": 0, "boat": 0, "deck": 0, "hold": 0, "done": 0, "all": o.lots.size()}
	for l: Dictionary in o.lots:
		out["done" if l.get("done", false) else "hold" if l.at == "camp" else str(l.at)] += 1
	return out


func note(o: Order) -> String:
	var t := tally(o)
	var a: Array[String] = []
	for q: Array in [["store", Lang.t("на складе")], ["shore", Lang.t("на берегу")], ["side", Lang.t("у борта")], ["boat", Lang.t("в лодках")], ["deck", Lang.t("на палубе")], ["hold", Lang.t("ещё в трюме")]]:
		if int(t[q[0]]) > 0:
			a.append("%s %d" % [q[1], int(t[q[0]])])
	return Lang.t("Груз: %s") % o.title() + "\n" + Lang.t("Перевезли %d из %d") % [int(t.done), int(t.all)] + ("; " + ", ".join(a) if not a.is_empty() else "")


## Ноша, которую игрок может забрать со штабеля сам.
func spare(o: Order) -> Dictionary:
	for l: Dictionary in o.lots:
		if l["in"] and l.at == "shore" and not l.get("done", false) and int(l.get("busy", 0)) == 0 and not l.has("parcel") and o.covered(l):
			return l
	return {}


func by_hand(a: Acts, o: Order, l: Dictionary) -> void:
	if l.get("done", false) or l.at != "shore" or int(l.get("busy", 0)) != 0:
		return
	var id := str(l.id)
	if Hands.on_shoulder({"id": id, "n": 1}):
		if not a.shoulder({"id": id, "n": 1}):
			return
	else:
		var box := Cargo.box_for(id, int(l.i))
		if not a.shoulder({"id": box, "n": 1, "load": [{"id": id, "n": int(l.n)}]}):
			return
	l.at = "hold"
	l.on = true
	l.done = true
	o.got += int(l.w)
	_helped(o, l)
	_show(o)


# --- запись


func save() -> Array:
	var out := []
	for o in orders:
		var lots := []
		for l: Dictionary in o.lots:
			var q := l.duplicate()
			_ground(o, q)
			lots.append(q)
		out.append({"v": o.v.id, "mine": o.mine, "pool": o.pool != null, "trip": int(o.trip.get("id", 0)), "seller": o.seller, "lots": lots, "purse": o.purse, "paid": o.paid, "got": o.got, "given": o.given, "made": o.made, "logs": int(o.raft.n), "gone": o.gone, "ship": G.arr(o.ship.global_position) if is_instance_valid(o.ship) else []})
	return out


func restore(a: Array) -> void:
	_lost = a
	for o in orders:
		_unview(o)
	orders.clear()
	_jobs.clear()
	_hatches.clear()


## Мир загружен: заказы находят свои суда и продолжаются с того места, где их застали.
func reunite() -> void:
	for d: Dictionary in _lost:
		if not G.folk.villages.has(d.v):
			continue
		var o := _open(G.folk.villages[d.v], null, d.lots)
		o.mine = d.mine
		o.seller = d.get("seller", "")
		o.purse = int(d.purse)
		o.paid = int(d.paid)
		o.got = int(d.got)
		o.given = int(d.given)
		o.raft.n = int(d.get("logs", 0))
		for l: Dictionary in o.lots:
			l.n = int(l.n)
			l.w = int(l.w)
			l.i = int(l.i)
			if l.has("parcel"):
				l.parcel = int(l.parcel)
		if int(d.get("made", 0)) > 0:
			# Плоты лежат связанными у берега: снова в дело.
			o.made = int(d.made)
			o.rafts = o.made
		if not d.get("gone", false):
			if o.mine:
				var at := G.vec(d.ship) if not (d.ship as Array).is_empty() else Vector3.INF
				for n: Node in G.game.vehicles.get_children():
					var s := n as Vehicle
					if s and s.folk == "" and not s.lost and s.global_position.distance_to(at) < 25.0 and s._len > 4.0 and (o.ship == null or s.global_position.distance_to(at) < o.ship.global_position.distance_to(at)):
						o.ship = s
			else:
				for t: Dictionary in G.folk.harbor.trips:
					if int(t.id) == int(d.trip):
						o.trip = t
						o.ship = t.ship
				if o.ship == null and not (d.ship as Array).is_empty():
					for n: Node in G.game.vehicles.get_children():
						if n is Vehicle and (n as Vehicle).folk != "" and (n as Vehicle).global_position.distance_to(G.vec(d.ship)) < 6.0:
							o.ship = n
		if d.get("pool", false) and is_instance_valid(o.ship):
			o.pool = G.folk.fleet.of(o.ship)
		if is_instance_valid(o.ship):
			_survey(o)
			_estimate(o, false)
		else:
			o.pile.origin = Beach.store(o.v)
			_abandon(o, Lang.t("судна больше нет"))
	_lost = []
