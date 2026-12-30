class_name Gifts
extends Node3D
## Что игрок принёс деревне. Каждая вещь остаётся собой: житель берёт её в руки, несёт к стройке и кладёт в штабель такого
## же рода, а оттуда она идёт в дом. Бревно не становится саманом, и ничего не пропадает: сколько положил, столько и ушло.
##
## Лежит в v.given: [{id, n - штук (бывают доли), xf - где штабель, way - сколько к нему сейчас несут}]. То, что в руках,
## записано в v.hands, чтобы не пропало, если игра закрыта посреди ходки.

## Сколько стоит одна штука: бревно - единица.
const WORTH: Dictionary = {"log": 1.0, "log_clean": 1.0, "log_birch": 1.0, "beam": 0.6, "plank": 0.18, "plank_dark": 0.18, "bamboo": 0.4, "stick": 0.05,
	"ashlar": 0.5, "block": 0.25, "stone": 0.1, "limestone": 0.1, "basalt": 0.1,
	"plaster": 0.3, "adobe": 0.2, "brick": 0.1, "brick_raw": 0.06, "clay": 0.05,
	"thatch": 0.2, "shingle": 0.1, "tiles": 0.1, "tile": 0.03, "tile_raw": 0.03}
## Чем топят: это несут не на стройку, а к общему огню. Число - сколько стоит в доброе имя, бревно - единица.
const FUEL: Dictionary = {"firewood": 0.12, "charcoal": 0.12, "coal": 0.2, "bark": 0.03, "resin": 0.06, "fat": 0.05}
const SLOW: Array[String] = ["stick", "stone", "clay", "limestone", "basalt", "bark"]  # это часто лежит под рукой для поделок
const FAME := 2.5  # столько очков доброго имени за бревно
const REACH := 30.0  # от огня: здесь деревня подбирает всё нужное
const YARD := 15.0  # а в городе - ещё и у любого дома: от площади до окраины там сотня метров
const NEAR := 14.0  # штабель ближе этого - у стройки
const PORTERS := 4  # больше сразу не носят
const STOKERS := 2  # а дрова к огню - вдвоём: остальные нужны на стройке
const WEIGHT := 46.0  # кг за одну ходку

var crew: Crew
var v: Dictionary
var _heaps: Array = []  # [запись, SitePile]
var _seen := {}  # когда вещь заметили лежащей
var _shun := {}  # вещь -> {кто до неё не дошёл: до какого часа ему её не поручать}
var _tick := 1.0
var _thanked := -100000
var _ticket := 0


func _init(of: Crew) -> void:
	crew = of
	v = of.v
	# Игра закрылась, пока несли: ноша уже у штабеля.
	for g: Dictionary in v.get("given", []):
		g.way = 0
	var hands: Array = v.get("hands", [])
	v.erase("hands")
	for h: Dictionary in hands:
		store.call_deferred(h.id, float(h.n))


## Сколько запаса артели стоит одна штука.
static func unit(id: String) -> float:
	return float(WORTH.get(id, 0.4)) * Crew.STEP


## Сколько это в целых штуках: короткое бревно - часть бревна.
static func pieces(st: Dictionary) -> float:
	var k := 1.0
	if st.has("l"):
		k = clampf(float(st.l) / SitePile.size_of(st.id).x, 0.05, 4.0)
	return k * int(st.get("n", 1))


## На что годится: дерево - на балки, двери, крыльцо и забор, камень, кирпич и саман - на кладку, остальное - на крышу.
static func kin(id: String) -> String:
	var p: Dictionary = Items.get_def(id).get("part", {})
	if p.get("roof", false):
		return "roof"
	match str(p.get("stuff", "")):
		"wood":
			return "wood"
		"stone", "brick", "adobe":
			return "wall"
		"thatch":
			return "roof"
	return {"clay": "wall", "brick_raw": "wall", "tile": "roof", "tile_raw": "roof", "hide": "roof"}.get(id, "")


static func sound(id: String) -> String:
	return "place_wood" if kin(id) == "wood" else "place_wood2" if id in ["thatch", "shingle"] else "place_stone"


## Заберут ли вещь, если положить её здесь.
static func wants(id: String, at: Vector3) -> bool:
	if not WORTH.has(id):
		return false
	for k: String in G.folk._live:
		var v: Dictionary = G.folk.villages.get(k, {})
		if v.get("crew") != null and v.has("fire") and not v.has("empty") and home(v, at):
			return not _his(at)
	return false


## Здесь ли живёт эта деревня: у огня, у стройки или у чьего-нибудь дома.
static func home(v: Dictionary, p: Vector3) -> bool:
	if p.distance_to(v.fire) < REACH or v.has("site") and G.flat(p - (v.site as Vector3)).length() < YARD:
		return true
	if G.flat(p - (v.p as Vector3)).length() > 160.0:
		return false
	for q: Array in v.plots:
		if Vector2(float(q[0]) - p.x, float(q[2]) - p.z).length() < YARD:
			return true
	for l: Array in v.get("lots", []):
		if Vector2(float(l[0]) - p.x, float(l[2]) - p.z).length() < YARD:
			return true
	return false


var _zone := {}  # вещь -> [где лежала, деревенская ли это земля]: домов в городе сотня, а лежит она на месте


func _here(b: LooseItem) -> bool:
	var i := b.get_instance_id()
	var had: Array = _zone.get(i, [])
	if had.is_empty() or (had[0] as Vector3).distance_squared_to(b.global_position) > 1.0:
		had = [b.global_position, home(v, b.global_position)]
		_zone[i] = had
	return had[1]


# --- где чему лежать


func site() -> Vector3:
	return v.get("site", v.fire)


## Лежит ли это место у нынешней стройки, но не на ней самой.
func close(at: Vector3) -> bool:
	if not v.has("site"):
		return true
	var d := G.flat(at - site()).length()
	return d < NEAR and d > _core() + 0.4


func _close(g: Dictionary) -> bool:
	return close(G.arr_xf(g.xf).origin)


var _core_of := [Vector3.INF, 0.0]


## Как далеко от середины стройки кончаются её стены.
func _core() -> float:
	if not v.has("site"):
		return 5.4
	if _core_of[0] != v.site:
		var r := 2.2
		var plan: Array = v.get("plan", [])
		for q: Array in (plan if not plan.is_empty() else v.queue):
			r = maxf(r, G.flat((q[1] as Transform3D).origin - site()).length() + 0.3)
		_core_of = [v.site, minf(r, 6.4)]
	return _core_of[1]


## Место под штабель: рядом со стройкой, на ровном, не на дороге, не у дверей и не под чужой стеной.
func find(id: String) -> Transform3D:
	var f := SitePile.foot(id)
	var c := site()
	var home: Vector3 = v.p
	var front := (home - c) * Vector3(1, 0, 1)
	front = front.normalized() if v.has("site") and front.length() > 1.0 else Vector3.ZERO
	for strict: bool in [true, false]:
		var best := Transform3D()
		var bs := INF
		for ring in 9:
			var r := _core() + 0.7 + f.y * 0.5 + ring * 0.9
			for k in 18:
				var a := float(v.a0) + (k + ring * 0.5) * TAU / 18.0
				var d := Vector3(cos(a), 0, sin(a))
				var xf := _seat(c + d * r, d, f)
				var s := _score(xf, f, strict)
				if s < 0.0:
					continue
				s += r * 0.5 + maxf(0.0, d.dot(front) - 0.35) * 6.0
				if s < bs:
					bs = s
					best = xf
			if bs < INF and ring > 0:
				return best
		if bs < INF:
			return best
	var p := c + Vector3(cos(float(v.a0) + 0.35), 0, sin(float(v.a0) + 0.35)) * 7.5
	return _seat(p, (p - c).normalized(), f)


## Штабель вдоль стены, по уклону.
func _seat(p: Vector3, out: Vector3, f: Vector2) -> Transform3D:
	var x := out.cross(Vector3.UP).normalized()
	var a := p - x * f.x * 0.46
	var b := p + x * f.x * 0.46
	a.y = G.world.top(a.x, a.z)
	b.y = G.world.top(b.x, b.z)
	x = (b - a).normalized()
	var z := x.cross(Vector3.UP).normalized()
	return Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5)


## Насколько место плохо; меньше нуля - нельзя.
func _score(xf: Transform3D, f: Vector2, strict: bool) -> float:
	var o := xf.origin
	if absf(xf.basis.x.y) > (0.22 if strict else 0.4) or o.distance_to(v.fire) < 5.0:
		return -1.0
	var rough := absf(xf.basis.x.y) * 3.0
	var dots: Array[Vector3] = []
	for i: float in [-0.5, 0.0, 0.5]:
		for j: float in [-0.5, 0.5]:
			dots.append(xf * Vector3(f.x * i, 0, f.y * j))
	for q in dots:
		if G.world.water_level(q.x, q.z) > -900.0 or strict and G.world.road(q.x, q.z) > 0.12:
			return -1.0
		var gap := absf(G.world.top(q.x, q.z) - q.y)
		if gap > (0.30 if strict else 0.6):
			return -1.0
		rough += gap
	# Чужие дворы, участки под дома, деревья, костры, другие штабеля.
	if strict:
		for i in (v.plots as Array).size():
			var p := G.vec(v.plots[i])
			if G.flat(p - site()).length() > 1.0 and G.flat(p - o).length() < 4.8:
				return -1.0
		for l: Array in G.folk.quarter.floors(o, 4.0):
			for q in dots:
				var e: Vector3 = (l[0] as Transform3D) * q
				if absf(e.x) < l[1] and absf(e.z) < l[2]:
					return -1.0
	for q: Fire in G.fires.list:
		if q.global_position.distance_to(o) < 2.6:
			return -1.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for it: Dictionary in G.flora._near.get(Flora.cell(o) + Vector2i(dx, dz), {}).get("items", []):
				if FloraDefs.LIST[it.k].t in ["tree", "rock"] and not G.flora.gone.has(it.id):
					var e := xf.affine_inverse() * (it.p as Vector3)
					if absf(e.x) < f.x * 0.5 + 0.6 and absf(e.z) < f.y * 0.5 + 0.6:
						return -1.0
	for g: Array in _rects():
		var back := (g[0] as Transform3D).affine_inverse()
		for q in dots:
			var e := back * q
			if absf(e.x) < (g[1] as Vector2).x * 0.5 + 0.4 and absf(e.z) < (g[1] as Vector2).y * 0.5 + 0.7:
				return -1.0
	for id in G.build.structure.near(o + Vector3(0, 0.7, 0), f.length() * 0.5 + 0.6):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null:
			continue
		var back := p.xf.orthonormalized().affine_inverse()
		for q in dots:
			var e := back * (q + Vector3(0, 0.7, 0))
			if absf(e.x) < p.size.x * 0.5 + 0.5 and absf(e.z) < p.size.z * 0.5 + 0.5 and absf(e.y) < p.size.y * 0.5 + 0.9:
				return -1.0
	return rough


## Что уже занято штабелями: [где, след].
func _rects() -> Array:
	var out := []
	if crew.placed():
		out.append([crew.place(), SitePile.foot(crew.raw())])
	for g: Dictionary in v.get("given", []):
		out.append([G.arr_xf(g.xf), SitePile.foot(g.id)])
	return out + (crew.staples.rects() if crew.staples else [])


## Встать у штабеля сбоку, а не на нём.
static func side(xf: Transform3D, id: String, from: Vector3) -> Vector3:
	var w := SitePile.foot(id).y * 0.5 + 0.55
	var z := xf.basis.z * Vector3(1, 0, 1)
	var a := xf.origin + z.normalized() * w
	var b := xf.origin - z.normalized() * w
	var p := a if a.distance_squared_to(from) < b.distance_squared_to(from) else b
	p.y = G.world.top(p.x, p.z)
	return p


# --- положить и взять


## Штабель, куда нести n штук: из таких же вещей у стройки, а нет - новый. Пусто - в общую кучу артели.
func slot(id: String, n: float) -> Dictionary:
	if id == crew.raw() and crew.pile + n * unit(id) <= Crew.ROOM:
		return {}
	var all: Array = v.get_or_add("given", [])
	for g: Dictionary in all:
		if g.id == id and _close(g) and float(g.n) + float(g.way) + n <= SitePile.most(id) + 0.01:
			return g
	var g := {"id": id, "n": 0.0, "xf": G.xf_arr(find(id)), "way": 0.0}
	all.append(g)
	return g


## Сразу в штабель.
func store(id: String, n: float) -> void:
	_put(slot(id, n), id, n)


## Прислать в деревню издали: ляжет в штабель сразу, а без игрока рядом - когда он туда придёт.
static func send(v: Dictionary, id: String, n: float) -> void:
	if is_instance_valid(v.get("crew")):
		(v.crew as Crew).gifts.store(id, n)
	else:
		(v.get_or_add("hands", []) as Array).append({"id": id, "n": n, "k": 0})


## Прежняя куча артели осталась у старой стройки: теперь это просто штабель, его перенесут.
func leave(id: String, n: float, xf: Transform3D) -> void:
	(v.get_or_add("given", []) as Array).append({"id": id, "n": n, "xf": G.xf_arr(xf), "way": 0.0})
	_show()


func _put(g: Dictionary, id: String, n: float) -> void:
	if g.is_empty():
		crew.pile += n * unit(id)
	else:
		g.n = float(g.n) + n
	_show()


## Сколько подаренного у стройки годится на такое.
func have(kind: String) -> float:
	var n := 0.0
	for g: Dictionary in v.get("given", []):
		if kin(g.id) == kind and _close(g):
			n += float(g.n) * unit(g.id)
	return n


## Всё подаренное, что лежит у деревни, в запасе артели.
func stock() -> float:
	var n := 0.0
	for g: Dictionary in v.get("given", []):
		n += float(g.n) * unit(g.id)
	return n


## Взять из подаренного на c запаса. Отдаёт, сколько взято; в src - из какого штабеля.
func pay(kind: String, c: float, src: Array = []) -> float:
	var got := 0.0
	for g: Dictionary in v.get("given", []):
		if got >= c - 0.0001:
			break
		if kin(g.id) != kind or not _close(g) or float(g.n) <= 0.0:
			continue
		var take := minf(c - got, float(g.n) * unit(g.id))
		g.n = float(g.n) - take / unit(g.id)
		got += take
		if src.is_empty():
			src.append(g)
	return got


## Без игрока дом сложили по часам: подаренное ушло в него.
static func spend(v: Dictionary, queue: Array) -> void:
	if (v.get("given", []) as Array).is_empty():
		return
	var need := {}
	for q: Array in queue:
		var k := kin(q[0])
		need[k] = float(need.get(k, 0.0)) + Crew.cost(q)
	for g: Dictionary in v.given:
		var k := kin(g.id)
		var take := minf(float(need.get(k, 0.0)), float(g.n) * unit(g.id))
		g.n = float(g.n) - take / unit(g.id)
		need[k] = float(need.get(k, 0.0)) - take
	v.given = (v.given as Array).filter(func(g: Dictionary) -> bool: return float(g.n) > 0.02)


## Штабеля на глазах: ровно то и столько, что записано.
func _show() -> void:
	var all: Array = v.get("given", [])
	for i in range(all.size() - 1, -1, -1):
		if float(all[i].n) < 0.02 and float(all[i].way) < 0.02:
			all.remove_at(i)
	for i in range(_heaps.size() - 1, -1, -1):
		if not all.any(func(g: Dictionary) -> bool: return is_same(g, _heaps[i][0])):
			(_heaps[i][1] as Node).queue_free()
			_heaps.remove_at(i)
	for g: Dictionary in all:
		var h: SitePile = null
		for e: Array in _heaps:
			if is_same(e[0], g):
				h = e[1]
		if h == null:
			if float(g.n) < 0.02:
				continue
			h = SitePile.new(crew)
			h.put_at(G.arr_xf(g.xf))
			add_child(h)
			_heaps.append([g, h])
		h.lay(g.id, ceili(float(g.n) - 0.02))


# --- доброе имя


## Принятое засчитано деревне игрока ради: имя растёт сразу, и дело для материала находится сразу. from - кто взял.
func accept(id: String, n: float, from: Person = null) -> void:
	n = G.folk.outcry.honest(v, id, n)  # своё же выломанное за подарок не сойдёт
	var burns := FUEL.has(id)
	var worth := float(FUEL[id] if burns else WORTH.get(id, 0.0)) * n
	if worth <= 0.0:
		return
	if burns:
		G.folk.thanks(v, worth * FAME * clampf(1.0 - int(v.rep) / 140.0, 0.3, 1.3), "stuff")
	else:
		crew.owe(worth)
	var begun := G.folk.use_gift(v) if not burns else false
	if from != null and Time.get_ticks_msec() - _thanked > 5000:
		G.snd.say(from, "hi")
		from.wave()
	if not begun and Time.get_ticks_msec() - _thanked > 20000:
		G.say(Lang.t("%s: спасибо! %s пойдёт в дело") % [v.name, Items.title(id)], "ok")
	if begun or Time.get_ticks_msec() - _thanked > 20000:
		_thanked = Time.get_ticks_msec()


# --- носильщики


func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.6
	_show()
	if not _work():
		return
	var busy := (v.get("hands", []) as Array).size()
	var warm := _stoking()
	for b in _due():
		if busy >= PORTERS:
			return
		var burns := FUEL.has(b.st.id)
		if burns and warm >= STOKERS:
			continue
		var q := _free(b.global_position, b.get_instance_id())
		if q == null:
			if _shun.has(b.get_instance_id()):
				continue  # свободны только те, кто до этой уже не дошёл: другую они принесут
			return
		q.assign(fetch(q, b))
		busy += 1
		warm += int(burns)
	var far := _astray()
	if busy == 0 and not far.is_empty():
		var q := _free(G.arr_xf(far.xf).origin)
		if q != null:
			q.assign(_shift(q, far))


## Носят днём и не в грозу, а пока валится или расчищается стройка - ждут.
func _work() -> bool:
	var h := G.sky.hour()
	return h > 5.9 and h < 19.7 and not Folk.storm() and not v.has("tear") and not v.get("stage", "") in ["crash", "launch", "clear"]


## Закончил своё дело - сперва поднимет положенное игроком, а уж потом возьмётся за следующее.
func job(q: Person) -> Array:
	if not _work() or (v.get("hands", []) as Array).size() >= PORTERS:
		return []
	var warm := _stoking()
	for b in _due():
		if not _shuns(q, b.get_instance_id()) and not (warm >= STOKERS and FUEL.has(b.st.id)):
			return fetch(q, b)
	return []


## Сколько людей уже носят дрова.
func _stoking() -> int:
	var n := 0
	for q: Person in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q._steps.is_empty() and q._steps[0].has("burn"):
			n += 1
	return n


## Он к ней уже шёл и не пробился: пусть зайдёт другой.
func _shuns(q: Person, i: int) -> bool:
	return int((_shun.get(i, {}) as Dictionary).get(q.get_instance_id(), 0)) > Time.get_ticks_msec()


## Не дошёл. Другим её дают сразу, а не пробились трое - минуту не ходит никто: до неё сейчас не добраться.
func _missed(who: int, i: int) -> void:
	var now := Time.get_ticks_msec()
	var all: Dictionary = _shun.get_or_add(i, {})
	all[who] = now + 60000
	_seen[i] = now
	if all.size() >= 3:
		_shun.erase(i)
		_seen[i] = now + 60000


## Вещи, за которыми пора идти. Лежащее меньше минуты назад у воды не трогаем: там вяжут плоты.
func _due() -> Array[LooseItem]:
	var now := Time.get_ticks_msec()
	var out: Array[LooseItem] = []
	if _seen.size() > 300:
		_seen.clear()
		_shun.clear()
		_zone.clear()
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or not (WORTH.has(b.st.id) or FUEL.has(b.st.id)):
			continue
		if b.has_meta("own") and not b.has_meta("left") and (FUEL.has(b.st.id) or b.global_position.distance_to(v.fire) > REACH) or not _here(b):
			continue  # щепа и сучья от своей же рубки: за ними по всему городу не бегают, иначе строить некому
		var i := b.get_instance_id()
		if b.linear_velocity.length() > 0.4 or b._wet or b.towed or not b.notch.is_empty() or not b._cut.is_empty() or G.player.acts.target == b and G.player.hands.busy:
			_seen.erase(i)  # падает, плывёт или её как раз рубят
			continue
		if not _seen.has(i):
			_seen[i] = now
		if crew.taken(i) or b in crew._logs or now - int(_seen[i]) < (20000 if b.st.id in SLOW else 2500):
			continue
		if now - int(_seen[i]) < 60000 and _shore(b.global_position) or _his(b.global_position):
			continue
		out.append(b)
	return out


static func _shore(p: Vector3) -> bool:
	for d: Vector3 in [Vector3(3, 0, 0), Vector3(-3, 0, 0), Vector3(0, 0, 3), Vector3(0, 0, -3)]:
		if G.world.water_level(p.x + d.x, p.z + d.z) > -900.0:
			return true
	return false


## У самой постройки игрока и на его палубе, плоту или тележке лежит его собственный запас.
static func _his(p: Vector3) -> bool:
	for id in G.build.structure.near(p, 3.0):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.folk == 0 and q.v == null:
			return true
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o.folk == "" and o.global_position.distance_squared_to(p) < 1600.0 and o.has_floor(o.global_transform.affine_inverse() * p, 0.3):
			return true
	return false


## Свободный взрослый поближе. Рубку и копку ради такого бросают, если за инструмент ещё не взялись.
func _free(p: Vector3, i := 0) -> Person:
	var best: Person = null
	var bs := 60.0
	for q: Person in G.folk.people:
		if not is_instance_valid(q) or q.village != v or q.kid or q.guest or q.brain != null or q.state == "sleep" or q._talk > 0.0 or not q.is_inside_tree() or crew.lays(q) or _shuns(q, i):
			continue
		var d := q.global_position.distance_to(p)
		if not q._steps.is_empty():
			if q._on or q._load.visible or not q._steps[0].do in ["chop", "cut", "dig"]:
				continue
			d += 25.0
		d += 12.0 if q.role == "trader" else 0.0
		if d < bs:
			bs = d
			best = q
	return best


## Шаги: подойти, взять в руки, донести, положить в штабель такого же.
func fetch(q: Person, b: LooseItem) -> Array:
	var i := b.get_instance_id()
	# К длинному подходят с ближнего конца, а не к середине.
	var half := b.global_basis.x.normalized() * maxf(0.0, G.loose.size_of(b.st).x * 0.5 - 0.3)
	var p := Geometry3D.get_closest_point_to_segment(q.global_position, b.global_position - half, b.global_position + half)
	crew.take(i)
	var step := {"go": p, "r": 1.4, "wait": 5.0 + p.distance_to(q.global_position), "do": "lift", "t": 0.6, "face": p, "carry": "", "undo": crew.drop.bind(i), "vain": _missed.bind(q.get_instance_id(), i), "fn": func() -> void:
		crew.drop(i)
		var it := instance_from_id(i) as LooseItem  # шаг помнит номер, а не саму вещь: её могли уже забрать
		if it == null or it.is_queued_for_deletion():
			q._steps.clear()  # игрок передумал и забрал: своё - его дело
			return
		if q.global_position.distance_to(p) > 4.0 and G.player.global_position.distance_to(p) < 45.0:
			_seen[i] = Time.get_ticks_msec() + 4000  # не пробился: пусть зайдёт другой
			q._steps.clear()
			return
		var id: String = it.st.id
		var n := 0.0
		var owed := 0.0
		for o in G.loose.same_near(it, 1.8):
			if n > 0.0 and ((n + 1.0) * Items.weight({"id": id, "n": 1}) > WEIGHT or crew.taken(o.get_instance_id())):
				continue
			n += pieces(o.st)
			owed += 0.0 if o.has_meta("own") else pieces(o.st)
			o.queue_free()
		if owed > 0.0:
			accept(id, owed, q)
		q._steps.assign(_to_fire(q, id, n) if FUEL.has(id) else _bring(q, id, n))}
	if FUEL.has(b.st.id):
		step.burn = true
	return [step]


## Дрова и уголь - к общему огню. Не донёс - лежат там, где оставил.
func _to_fire(q: Person, id: String, n: float) -> Array:
	var f: Vector3 = v.fire
	var out := (q.global_position - f) * Vector3(1, 0, 1)
	var at := f + (out.normalized() if out.length() > 0.5 else Vector3.RIGHT) * 1.7
	at.y = G.world.top(at.x, at.z)
	return [{"go": at, "r": 1.1, "do": "drop", "t": 0.5, "face": f, "carry": id, "burn": true, "undo": func() -> void:
			if is_instance_valid(q) and q.is_inside_tree() and G.terrain.loaded(q.global_position):
				var b := G.loose.drop({"id": id, "n": maxi(1, roundi(n))}, q.global_position + Vector3(0, 0.7, 0))
				b.set_meta("own", true)  # спасибо за неё уже сказали
				b.set_meta("left", true), "fn": func() -> void:
			for o: Fire in G.fires.list:
				if G.flat(o.global_position - f).length() < 2.5:
					o.fuel = minf(o.fuel + n * float(Items.get_def(id).get("fuel", 60.0)), 3600.0)
					o.rebuild()
					break
			G.snd.at("place_wood", f, -5.0)}]


## Штабель остался у прежней стройки: перенести к новой.
func _astray() -> Dictionary:
	if not v.has("site") or (v.queue as Array).is_empty():
		return {}
	var want := {}
	for q: Array in v.queue:
		want[kin(q[0])] = true
	for g: Dictionary in v.get("given", []):
		if float(g.n) > 0.5 and float(g.way) < 0.02 and not _close(g) and want.has(kin(g.id)) and G.flat(G.arr_xf(g.xf).origin - site()).length() < 60.0:
			return g
	return {}


func _shift(q: Person, g: Dictionary) -> Array:
	var xf := G.arr_xf(g.xf)
	var id: String = g.id
	return [{"go": side(xf, id, site()), "r": 1.2, "do": "lift", "t": 0.6, "face": xf.origin, "carry": "", "fn": func() -> void:
		var n := minf(float(g.n), maxf(1.0, floorf(WEIGHT / Items.weight({"id": id, "n": 1}))))
		if n < 0.02:
			q._steps.clear()
			return
		g.n = float(g.n) - n
		q._steps.assign(_bring(q, id, n))
		_show()}]


## Ноша в руках: донести и положить. Не донёс - вещь лежит там, где он её оставил.
func _bring(q: Person, id: String, n: float) -> Array:
	var g := slot(id, n)
	if not g.is_empty():
		g.way = float(g.way) + n
	_ticket += 1
	var h := {"id": id, "n": n, "k": _ticket}
	(v.get_or_add("hands", []) as Array).append(h)
	var xf := G.arr_xf(g.xf) if not g.is_empty() else crew.place()
	var at := side(xf, id, q.global_position)
	return [{"go": at, "r": 1.1, "do": "drop", "t": 0.5, "face": xf.origin, "carry": id, "undo": func() -> void:
			if not _let(h, g):
				return
			if is_instance_valid(q) and q.is_inside_tree() and G.terrain.loaded(q.global_position) and q.global_position.distance_to(G.player.global_position) < Loose.FAR - 8.0:
				for i in maxi(1, roundi(n)) if n <= 8.0 else 1:
					var st := {"id": id, "n": 1 if n <= 8.0 else roundi(n)}
					if n < 0.95 and SitePile.size_of(id).x > 1.05:
						st.l = snappedf(SitePile.size_of(id).x * n, 0.05)
					var b := G.loose.drop(st, q.global_position + Vector3(0, 0.7 + i * 0.25, 0))
					b.set_meta("own", true)
					b.set_meta("left", true)
			else:
				store(id, n), "fn": func() -> void:
			if _let(h, g):
				_put(g, id, n)
				G.snd.at(sound(id), xf.origin, -4.0)
				if crew.able() and _due().is_empty():
					q._steps.assign(crew.lay())}]  # всё снесли - и сразу кладут


## Выпустить из рук. Второй раз ту же ношу не положить.
func _let(h: Dictionary, g: Dictionary) -> bool:
	var all: Array = v.get("hands", [])
	for i in all.size():
		if is_same(all[i], h):
			all.remove_at(i)
			if not g.is_empty():
				g.way = maxf(0.0, float(g.way) - float(h.n))
			return true
	return false
