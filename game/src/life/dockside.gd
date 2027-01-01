class_name Dockside
extends RefCounted
## Жизнь порта. Суда-бродяги ходят от порта к порту: мелкие встают к причалу, крупные - на рейд, и тогда товар возят лодки (Freight).
## На каждом судне команда, в шлюпках гребцы, на пирсе грузчики. Само ничего не едет, а появляются суда только вне глаз.
## Рейс-бродяга - обычный рейс Harbor с пометкой tramp: общие команда, наём, торговля и встречи в море. Капитан ведёт судно по
## старым сведениям: думал, что там город, а нашёл развалины - значит, лагерь, разбор брошенных домов и курс дальше.

const REACH := 330.0  # ближе к порту игрока он живёт
const FILL := 490.0  # а суда на своих местах стоят уже отсюда, пока их ещё не видно
const FLEET := 12  # стольких ушедших за край помним
const BYE := 520.0  # дальше не рисуем и силуэта
const WORK := 125.0  # грузчики и шлюпки работают, пока игрок не дальше
const STAY := 0.9  # суток у причала
const HOUR := 0.0417
const LANE := 4.0  # столько чистой воды от борта до причала держит судно на ходу
const LONGEST := 33.0  # длиннее к стенке не встают: индиаманы, фрегаты и линейные грузятся на рейде
const SPOIL := 12  # столько снимают с развалин за один заход
## Сколько воды нужно судну и где начало координат стоящего на воде судна над водой: замерено прогоном. Только для чертежей прежних
## версий, у видов каталога это считает Traders.
const DEEP: Dictionary = {"sloop": 1.2, "cutter": 1.5, "ketch": 1.6, "brig": 2.0, "fluyt": 2.4, "galleon": 3.0, "indiaman": 3.6}
const LINE: Dictionary = {"sloop": -0.50, "cutter": -0.62, "ketch": -1.03, "brig": -1.15, "fluyt": -1.20, "galleon": -1.94, "indiaman": -2.13}
static var KIND: Dictionary = Lang.deep({"sloop": "шлюп", "cutter": "тендер", "ketch": "кеч", "brig": "бриг", "fluyt": "флейт", "galleon": "галеон", "indiaman": "ост-индский корабль"})

var tenders: Array[Tender] = []
var news := {}  # опустевшие порты, о которых моряки уже рассказали: {t, x, z}
var _t := 0.0
var _seek := {}  # фарватер считает рабочий поток: {t, b, spot, way} или {new, ...}
var _laying := {}  # судно собирается по частям, чтобы не было рывка: {v, parts, i, at, fn}
var _gangs := {}  # порт -> грузчики
var _seen_at := {}  # порт -> когда игрок был от него близко
var _next := {}  # порт -> когда ждать следующее судно
var _lost: Array = []
var far: Array = []  # суда за краем видимости: те же рейсы, но без корпуса, идут и торгуют по часам
var _count_t := 0.0
var _exits := {}  # порт -> [самая большая осадка, с которой из него можно выйти, куда]; -1 - ещё считаем
var craft := {}  # поселение -> Craft: лодки жителей у берега
var _hire := []  # [кто звал, дело]: люди выходят по одному за кадр
var _hired := 0


# --- порт: где стоят


static func _port(b: Dictionary) -> Dictionary:
	return b.get("port", {})


## Пирсы и мостки порта: {root, tip, wide}.
static func _piers(p: Dictionary) -> Array:
	return p.get("piers", [{"root": p.root, "tip": p.tip, "wide": p.wide}])


## Участки набережной: [кадр, длина].
static func _quays(p: Dictionary) -> Array:
	return [[G.arr_xf(p.xf), float(p.len)]] + (p.get("wings", []) as Array).map(func(q: Array) -> Array: return [G.arr_xf(q[0]), float(q[1])])


const UNDER := 3.0  # кто не глубже этого под мостовой, тот лезет на неё, а не плывёт под плитами

static var _paves: Array = []  # мостовые и пирсы вокруг: [обратный кадр, полудлина, от, до, высота, середина]
static var _paves_t := -1

## Высота мостовой или пирса над этой точкой, -INF - их тут нет. Дальние идут без столкновений, и без этого уходили под набережную.
static func pave(p: Vector3) -> float:
	var now := Time.get_ticks_msec()
	if _paves_t < 0 or now > _paves_t or now < _paves_t - 5000:
		_paves_t = now + 1000
		_paves.clear()
		# Порт стоит и тогда, когда до самого города далеко и жизнь в нём ещё не идёт: набережная под ногами та же.
		for id: String in G.folk.villages if G.folk else {}:
			var v: Dictionary = G.folk.villages[id]
			var port := _port(v)
			if v.get("shore") == null or G.player and G.flat(v.p).distance_to(G.flat(G.player.global_position)) > 420.0:
				continue
			if port.is_empty() and v.get("shore") != null and "pier" in v.get("done", []) and not (v.done[-1] == "pier" and not (v.get("queue", []) as Array).is_empty()):
				# Деревенские мостки: без них дальний брёл по дну сквозь настил и таким же оказывался вблизи.
				var w := G.folk._shore_xf(v)
				_paves.append([w.affine_inverse(), 0.85, -float(Folk.PIER), 0.0, w.origin.y + 0.60, w.origin])
			if not port.has("len") or dead(v):
				continue
			for q: Array in _quays(port):
				var f: Transform3D = q[0]
				_paves.append([f.affine_inverse(), float(q[1]) * 0.5, -0.2, Port.DEEP, f.origin.y + 0.055, f.origin])  # булыжник пухлый: ноги на нём, см. Boarding.skin
			var list := _quays(port)
			var turn := signf(((list[0][0] as Transform3D).affine_inverse() * (list[-1][0] as Transform3D).origin).x)
			for i in range(1, list.size()):
				# Угол между участками: спереди узкий, а в бухте к суше шире.
				var one: Transform3D = list[i - 1][0]
				var two: Transform3D = list[i][0]
				var a := one * Vector3(turn * float(list[i - 1][1]) * 0.5, 0, 0)
				var b := two * Vector3(-turn * float(list[i][1]) * 0.5, 0, 0)
				var back := (one.basis.z + two.basis.z).normalized()
				var x := Transform3D(Basis(Vector3.UP.cross(back), Vector3.UP, back), (a + b) * 0.5)
				var half := a.distance_to(b) * 0.5
				var deep := (a + one.basis.z * Port.DEEP * 0.5).distance_to(b + two.basis.z * Port.DEEP * 0.5) * 0.5
				_paves.append([x.affine_inverse(), half + 0.4, -0.2, Port.DEEP - 0.4, x.origin.y - 0.03, x.origin])
				_paves.append([x.affine_inverse(), deep + 0.2, Port.DEEP * 0.5, Port.DEEP - 0.4, x.origin.y - 0.03, x.origin])
			for i in _piers(port).size():
				var q: Dictionary = _piers(port)[i]
				var a := G.vec(q.root)
				var b := G.vec(q.tip)
				var x := Transform3D(Basis.looking_at((b - a) * Vector3(1, 0, 1)), a)
				var l := G.flat(a).distance_to(G.flat(b))
				_paves.append([x.affine_inverse(), float(q.wide) * 0.5, -l, 0.3, a.y, a])
				if _head(port, i) > 0.0:
					_paves.append([x.affine_inverse(), _head(port, i), -l - 3.0, -l + 2.0, a.y, a])  # площадка на конце, см. Port.jetty
	var best := -INF
	for q: Array in _paves:
		if absf((q[5] as Vector3).x - p.x) > 90.0 or absf((q[5] as Vector3).z - p.z) > 90.0:
			continue
		var o: Vector3 = q[0] * p
		if absf(o.x) < float(q[1]) and o.z > float(q[2]) and o.z < float(q[3]):
			best = maxf(best, float(q[4]))
	return best


## На каком пирсе стоит точка: номер или -1.
static func _pier_of(p: Dictionary, o: Vector3) -> int:
	var list := _piers(p)
	for i in list.size():
		var root := G.vec(list[i].root)
		var tip := G.vec(list[i].tip)
		var k := (o - root).dot(tip - root) / maxf(root.distance_squared_to(tip), 0.01)
		var half := maxf(float(list[i].wide) * 0.5, _head(p, i) if k * root.distance_to(tip) > root.distance_to(tip) - 2.4 else 0.0)
		if k > 0.05 and k < 1.3 and G.flat(root.lerp(tip, k)).distance_to(G.flat(o)) < half + 0.8:
			return i
	return -1


## Занято ли место другим судном: деревенские суда стоят у тех же причалов.
static func _taken(at: Vector3, l: float) -> bool:
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s and not s.lost and not s.sunk and s._len > 4.0 and G.flat(s.global_position).distance_to(G.flat(at)) < (s._len + l) * 0.40:
			return true
	return false


## Опустело ли поселение: дома стоят, а жить некому.
static func dead(b: Dictionary) -> bool:
	return b.get("dead", false) or int(b.get("pop", 9)) < 3 and (b.get("done", []) as Array).size() > 2 and (b.has("razed") or not b.has("folks"))


## Знает ли капитан, что там уже никого: сам видел или дошла молва от тех, кто видел.
func told(t: Dictionary, b: Dictionary) -> bool:
	if b.id in t.get("seen", []):
		return true
	if not news.has(b.id):
		return false
	var n: Dictionary = news[b.id]
	var p := (t.ship as Vehicle).global_position if is_instance_valid(t.get("ship")) else G.vec(t.at)
	return G.sky.time > float(n.t) + Vector2(p.x - float(n.x), p.z - float(n.z)).length() / Ages.NEWS


## Суда-бродяги, что стоят в этом порту или идут в него.
func ships_at(id: String) -> Array:
	return G.folk.harbor.trips.filter(func(t: Dictionary) -> bool: return t.get("tramp", false) and t.to == id and not t.spot.get("sea", false))


## Кто стоит здесь или идёт сюда за краем видимости.
func far_at(id: String) -> Array:
	return far.filter(func(t: Dictionary) -> bool: return t.to == id and not t.spot.get("sea", false))


static func _deep(p: Vector3) -> float:
	var w := G.world.water_level(p.x, p.z)
	return w - G.world.height(p.x, p.z) if w > -900.0 else -1.0


## Хватит ли воды под всем корпусом.
static func _floats(at: Vector3, yaw: float, l: float, need: float) -> bool:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	for k: float in [-0.45, 0.0, 0.45]:
		if _deep(at + f * l * k) < need:
			return false
	return true


## Высота воды у этой точки. На самой кромке клетка бывает сухой: тогда по ближней воде, а нет и её - по земле. Годится для потока.
static func mirror(p: Vector3) -> float:
	var l := G.world.water_level(p.x, p.z)
	if l > -900.0:
		return l
	for r: float in [1.0, 2.5, 5.0]:
		for i in 8:
			l = G.world.water_level(p.x + cos(i * TAU / 8.0) * r, p.z + sin(i * TAU / 8.0) * r)
			if l > -900.0:
				return l
	return G.world.top(p.x, p.z)


## Прямоугольник на воде: [середина, вперёд, вправо, полудлина, полуширина].
static func _box(at: Vector3, yaw: float, l: float, wide: float) -> Array:
	return [G.flat(at), Vector2(-sin(yaw), -cos(yaw)), Vector2(cos(yaw), -sin(yaw)), l * 0.5, wide * 0.5]


static func _cross(a: Array, b: Array) -> bool:
	var d: Vector2 = (b[0] as Vector2) - (a[0] as Vector2)
	for n: Vector2 in [a[1], a[2], b[1], b[2]]:
		var r := absf(n.dot(a[1])) * float(a[3]) + absf(n.dot(a[2])) * float(a[4]) + absf(n.dot(b[1])) * float(b[3]) + absf(n.dot(b[2])) * float(b[4])
		if absf(d.dot(n)) > r:
			return false
	return true


## Площадка на конце пирса: полширины. У рыбацких мостков её нет.
static func _head(p: Dictionary, i: int) -> float:
	var q: Dictionary = _piers(p)[i]
	return 0.0 if float(q.wide) < 2.5 else 6.0 if i == 0 else 5.0


## В какую сторону от пирса смотрит стрела его крана. Нет крана - ноль.
static func _jib(p: Dictionary, i: int) -> Vector3:
	var root := G.vec(_piers(p)[i].root)
	if i == 0:
		return ((G.vec(p.crane) - G.vec(p.tip)) * Vector3(1, 0, 1)).normalized() if p.has("crane") else Vector3.ZERO
	for w: Array in p.get("wings", []):
		var f := G.arr_xf(w[0])
		var at := f.affine_inverse() * root
		if absf(at.z) < 1.0 and absf(at.x) < float(w[1]) * 0.5:
			return f.basis.x.normalized() * -signf(at.x)
	return Vector3.ZERO


## Что уже занято у этого порта: чужие суда, места тех, кто сюда идёт, пирсы и склады на сваях.
func _full(b: Dictionary, near: Vector3, but := {}) -> Array:
	var out := []
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s and not s.lost and not s.sunk and s._len > 4.0 and not is_same(s, but.get("ship")) and s.global_position.distance_to(near) < 420.0:
			out.append_array(Warp.rects(Warp.by_hull(s, str(_trip_of(s).get("plan", ""))), s.global_position, s.global_rotation.y, 0.4))
	for t: Dictionary in ships_at(b.id) + far_at(b.id):
		if not is_same(t, but) and t.spot.has("at") and Traders.has(str(t.plan)):
			out.append_array(Warp.rects(Warp.by_plan(t.plan), G.vec(t.spot.at), float(t.spot.yaw), 0.4))
	out.append_array(_built(b))
	out.append_array(_mole(b))
	return out


const WHARF := 11.0  # м: мостки деревенской пристани


## Что построено над водой: пирсы с площадками, склады на сваях, деревенские мостки.
static func _built(b: Dictionary) -> Array:
	var out := []
	var p := _port(b)
	if not p.has("len"):
		if b.get("shore") != null and "pier" in b.get("done", []):
			var w := G.folk._shore_xf(b)
			out.append(_box(w * Vector3(0, 0, -float(Folk.PIER) * 0.5), w.basis.get_euler().y, float(Folk.PIER), 1.9))
			if "wharf" in b.done:
				# Пристань вдоль берега, и от каждого третьего пролёта - свои мостки в воду, см. Blueprint.port.
				var line := G.folk._quay_line(b)
				var yaw := w.basis.get_euler().y
				for i in (line[1] as Array).size():
					var x := float(line[0]) * (2.9 + i * 3.0)
					var z := float(line[1][i])
					out.append(_box(w * Vector3(x, 0, z - 0.85), yaw, 3.1, 3.0))
					if i % 3 == 1:
						out.append(_box(w * Vector3(x, 0, z - 2.75 - WHARF * 0.5), yaw, WHARF, 1.9))
		return out
	var piers := _piers(p)
	for i in piers.size():
		var a := G.vec(piers[i].root)
		var c := G.vec(piers[i].tip)
		var d := ((c - a) * Vector3(1, 0, 1)).normalized()
		var yaw := atan2(-d.x, -d.z)
		out.append(_box((a + c) * 0.5, yaw, G.flat(a).distance_to(G.flat(c)), float(piers[i].wide) + 0.6))
		if _head(p, i) > 0.0:
			out.append(_box(c + d * 0.5, yaw, 5.4, _head(p, i) * 2.0 + 0.6))
	for q: Variant in p.get("stores", [p.store] if p.has("store") else []):
		var at := G.vec(q)
		var x := G.arr_xf(p.xf).basis
		for o: Array in _quays(p):
			var k := (o[0] as Transform3D).affine_inverse() * at
			if absf(k.z) < 2.0 and absf(k.x) < float(o[1]) * 0.5:
				x = (o[0] as Transform3D).basis
		out.append(_box(at - x.z.normalized() * 4.2, x.get_euler().y, 7.4, 8.4))
	for q: Array in _quays(p):
		var f: Transform3D = q[0]
		out.append(_box(f * Vector3(0, 0, Port.DEEP * 0.5), f.basis.get_euler().y, Port.DEEP + 0.6, float(q[1])))
	# Углы, где участки набережной сходятся под наклоном, замощены так же, см. pave.
	var list := _quays(p)
	var bend := signf(((list[0][0] as Transform3D).affine_inverse() * (list[-1][0] as Transform3D).origin).x)
	for i in range(1, list.size()):
		var one: Transform3D = list[i - 1][0]
		var two: Transform3D = list[i][0]
		var a := one * Vector3(bend * float(list[i - 1][1]) * 0.5, 0, 0)
		var c := two * Vector3(-bend * float(list[i][1]) * 0.5, 0, 0)
		var back := (one.basis.z + two.basis.z).normalized()
		out.append(_box((a + c) * 0.5 + back * Port.DEEP * 0.5, atan2(back.x, back.z), Port.DEEP + 0.6, G.flat(a).distance_to(G.flat(c)) + 0.8))
	if p.has("boats"):
		# Лестница к воде выходит из-под набережной.
		var z := G.arr_xf(p.xf).basis.z.normalized()
		out.append(_box(G.vec(p.boats[0]) + z * 2.5, atan2(z.x, z.z), 2.3, 3.2))
	return out


## Коса из глыб и маяк за последним участком набережной: их записывает чертёж порта, а в старых мирах их находят по самим камням.
static func _mole(b: Dictionary) -> Array:
	var p := _port(b)
	if not p.has("len"):
		return []
	if not p.has("moles"):
		var end: Array = _quays(p)[-1]
		var f: Transform3D = end[0]
		if G.build == null or G.player == null or G.flat(f.origin).distance_to(G.flat(G.player.global_position)) > 160.0:
			return []
		var got := []
		for id in G.build.structure.near(f.origin, float(end[1]) * 0.5 + 60.0):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.item in ["block", "ashlar"] and q.v == null:
				got.append([q.item, q.xf, q.size])
		p.moles = Port.mole(got, float(p.y))
	return (p.moles as Array).map(func(q: Array) -> Array: return _box(Vector3(q[0], 0, q[1]), float(q[2]), float(q[3]), float(q[4])))


## Кого судну обходить вокруг этих мест: [причалы с набережными и суда на стоянке; то, чего касаются, только если иначе не пройти - стрелы
## кранов и лодки на привязи]. Кто сам на ходу, тех здесь нет: им уступают по месту, см. _blocked. Снимок для рабочего потока.
## Третьим и четвёртым - те же преграды без судов и без камней косы, см. _passage.
func _about(spots: Array, but: Vehicle = null) -> Array:
	var hard := []
	var moles := []
	var ships := []
	var soft := []
	var near := func(p: Vector3, r: float) -> bool: return spots.any(func(o: Vector3) -> bool: return G.flat(o).distance_to(G.flat(p)) < r)
	for id: String in G.folk.villages:
		var b: Dictionary = G.folk.villages[id]
		if b.get("shore") == null or not near.call(b.p, 460.0):
			continue
		hard.append_array(_built(b))
		moles.append_array(_mole(b))
		var p := _port(b)
		if p.has("len"):
			for i in _piers(p).size():
				var d := _jib(p, i)
				if d != Vector3.ZERO:
					soft.append(_box(G.vec(_piers(p)[i].tip) + d * 7.8, atan2(-d.x, -d.z), 7.8, 1.0))
		if craft.has(id):
			for q: Array in (craft[id] as Craft)._idle:
				soft.append(_box(q[0], float(q[1]), 4.6, 1.8))
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s == null or s == but or s.lost or s.sunk or s._len < 3.0 or not s._wheels.is_empty() or not near.call(s.global_position, 460.0):
			continue
		var t := _trip_of(s)
		if t.get("leg", "") in ["out", "cast", "dock", "home"] and not t.get("halt", false) or t.is_empty() and not s.moored and not s.has_meta("tramp"):
			continue
		(soft if s._len < 6.0 else ships).append_array(Warp.rects(Warp.by_hull(s, str(t.get("plan", ""))), s.global_position, s.global_rotation.y))
	return [hard + moles + ships, soft, hard + moles, hard + ships]


static func _trip_of(s: Vehicle) -> Dictionary:
	for t: Dictionary in G.folk.harbor.trips:
		if is_same(t.get("ship"), s):
			return t
	return {}


## Путь целиком, в рабочем потоке: от стенки на чистую воду, фарватером и к чистой воде у другой стенки. a и b - место: {at, yaw} или
## {gate}, если стоянки там нет. more получает [отход, подход]. Пусто - пути нет.
static func _passage(o: Array, a: Dictionary, b: Dictionary, need: float, about: Array, more: Array, tired := false) -> Array:
	var way := _route(o, a, b, need, about[0], about[1], more, tired)
	if way.is_empty() and tired and _route(o, a, b, need, about[2], about[1], []).is_empty():
		# Не судно встало поперёк, а сама коса заперла: в старых мирах такое бывает. Из двух зол уходят над камнями.
		way = _route(o, a, b, need, about[3], about[1], more)
	return way


static func _route(o: Array, a: Dictionary, b: Dictionary, need: float, hard: Array, soft: Array, more: Array, tired := false) -> Array:
	var ends := []
	for q: Dictionary in [a, b]:
		if not q.has("yaw") or q.get("sea", false):
			ends.append([G.vec(q.gate)])
			continue
		var way := Warp.lead(o, G.vec(q.at), float(q.yaw), need, hard, soft)
		if way.is_empty() and q.get("afloat", false):
			way = [G.vec(q.at)]  # уже на ходу, а развернуться негде: идут, как стоят, и доворачивают малым ходом
		if way.is_empty():
			return []
		ends.append(way)
	more.assign(ends)
	# В узком месте жмутся ближе, а кого не выпускают который раз - тот протягивается на канатах, чуть не задевая.
	for room: float in [LANE, LANE * 0.35, LANE * 0.13] if tired else [LANE, LANE * 0.35]:
		var way := Harbor.fairway(ends[0][-1], ends[1][-1], need, hard, float(o[0][2]) + room)
		if not way.is_empty():
			return way
	return []


## Запрёт ли судно протоку, встав здесь на якорь: с двух сторон вода, а сбоку от корпуса другому не пройти.
static func _plugs(at: Vector3, yaw: float, l: float, wide: float, walls: Array) -> bool:
	const N := 24
	const PASS := 2.6  # столько воды нужно тому, кто идёт мимо
	var ring := l * 0.6 + 14.0
	var near := walls.filter(func(w: Array) -> bool: return Warp.gap(G.flat(at), w) < ring * 1.5)
	var open := func(p: Vector3) -> bool: return _deep(p) >= PASS and not near.any(func(w: Array) -> bool: return Warp.gap(G.flat(p), w) < 1.5)
	var wet: Array[bool] = []
	for i in N:
		wet.append(open.call(at + Vector3(cos(i * TAU / N), 0, sin(i * TAU / N)) * ring))
	var arms: Array[float] = []  # середины отрезков воды на кольце
	for i in N:
		if wet[i] and not wet[posmod(i - 1, N)]:
			var n := 0
			while n < N and wet[(i + n) % N]:
				n += 1
			arms.append((i + (n - 1) * 0.5) * TAU / N)
	if arms.size() < 2:
		return false
	for i in arms.size():
		for k in range(i + 1, arms.size()):
			var a := Vector3(cos(arms[i]), 0, sin(arms[i])) * ring
			var b := Vector3(cos(arms[k]), 0, sin(arms[k])) * ring
			var d := (b - a).normalized()
			var n := Vector3(-d.z, 0, d.x)
			var half := absf(Vector3(-sin(yaw), 0, -cos(yaw)).dot(n)) * l * 0.64 + absf(Vector3(cos(yaw), 0, -sin(yaw)).dot(n)) * wide * 0.5
			var free := func(side: float) -> bool:
				for x: float in [-0.8, -0.4, 0.0, 0.4, 0.8]:
					for y: float in [4.0, 9.0, 14.0]:
						if not open.call(at + d * x * ring + n * side * (half + y)):
							return false
				return true
			if not free.call(1.0) and not free.call(-1.0):
				return true
	return false


## Место для судна: у причала, а кому там мелко - на рейде. Пусто - порт не подходит. gate - где оно начинает швартовку.
func place(b: Dictionary, l: float, wide: float, need: float, only := "") -> Dictionary:
	var used := {}
	for t: Dictionary in ships_at(b.id) + far_at(b.id):
		used[t.slot] = true
	var p := _port(b)
	if not p.is_empty():
		var x := G.arr_xf(p.xf)
		var full := _full(b, x.origin)
		# С выносом: бушприту над настилом не место, а корме - на набережной, иначе судно с причала не сдвинуть.
		var o := Warp.outline(l, wide, l * 0.3 if l > 6.5 else 0.0)
		var fits := func(at: Vector3, yaw: float) -> bool: return not Warp.hits(o, at, yaw, full)
		if only != "r" and l < LONGEST:
			var got := _at_pier(p, l, wide, need, used, fits, func(slot: String, o: Vector3, yaw: float) -> bool: return _locks(b, slot, o, yaw, l, wide))
			if not got.is_empty():
				return got
		if only == "b":
			return {}
		if (p.roads as Array).size() < 3 and not p.has("wider"):
			_wider(p, x, [5.2, 4.0, 3.2], 3, 44.0)
			p.wider = true
		if need > 3.9 and not p.has("outer"):
			# Большим судам нужна глубина, а место на рейде размечали под малые.
			p.outer = true
			if not (p.roads as Array).any(func(q: Array) -> bool: return _deep(G.vec(q)) > 6.2):
				_wider(p, x, [8.0, 6.4], (p.roads as Array).size() + 2, 62.0)
		var banks := _built(b) + _mole(b)
		for i in (p.roads as Array).size():
			var at := G.vec(p.roads[i])
			var yaw := atan2(-x.basis.x.x, -x.basis.x.z) + 0.35 * sin(i * 2.1)
			if used.has("r%d" % i) or not _floats(at, yaw, l, need + 0.3) or not fits.call(at, yaw) or _plugs(at, yaw, l, wide, banks):
				continue
			return {"slot": "r%d" % i, "at": G.arr(at), "yaw": yaw, "road": true, "gate": G.arr(at)}
		return {}
	if b.get("shore") == null or not used.is_empty():
		return {}
	# Простая деревня: у её причала, а если мелко - дальше от берега, где глубина.
	var a := float(b.shore[2])
	var d := Vector3(cos(a), 0, sin(a))
	var yaw := atan2(sin(a), -cos(a))
	var at := Harbor.dock(b, l)
	if only != "r" and l < Traders.BIG and _floats(at, yaw, l, need) and not _taken(at, l):
		return {"slot": "b0", "at": G.arr(at), "yaw": yaw, "road": false, "gate": G.arr(_gate(at, d, l, need))}
	for r in 13 if only != "b" else 0:
		var o := at + d * (14.0 + r * 15.0)
		if _floats(o, yaw, l, need + 0.3) and not _plugs(o, yaw, l, wide, _built(b)):
			return {"slot": "r0", "at": G.arr(o), "yaw": yaw, "road": true, "gate": G.arr(o)}
	return {}


## У пирса: сбоку, поперёк конца или у площадки на конце, где глубже всего и куда достаёт кран. Длинное судно отходит от стенки,
## пока под ним не станет воды от носа до кормы.
func _at_pier(p: Dictionary, l: float, wide: float, need: float, used: Dictionary, fits: Callable, locks: Callable) -> Dictionary:
	var x := G.arr_xf(p.xf)
	var piers := _piers(p)
	for i in (p.berths as Array).size():
		var q: Dictionary = p.berths[i]
		if used.has("b%d" % i) or float(q.deep) < need or float(q.l) < l:
			continue
		# Причал размечен под узкое судно: широкое встаёт дальше от настила.
		var at := G.vec(q.at)
		var g := bank({"port": p}, at)
		var off := (at - g) * Vector3(1, 0, 1)
		var half := float(piers[int(q.get("pier", 0))].wide) * 0.5 if int(q.get("pier", 0)) >= 0 else 0.8
		at = Vector3(g.x, at.y, g.z) + off.normalized() * maxf(off.length(), half + wide * 0.5 + 0.7)
		var sea := Vector3(-sin(float(q.yaw)), 0, -cos(float(q.yaw)))
		if sea.dot(-x.basis.z) < 0.35:
			sea = -x.basis.z
		for k in 4 if l > 6.5 else 1:
			var o := at + sea * 1.8 * k
			if l <= 6.5 or _floats(o, float(q.yaw), l, need):
				for yaw: float in [float(q.yaw), wrapf(float(q.yaw) + PI, -PI, PI)]:
					if fits.call(o, yaw) and not locks.call("b%d" % i, o, yaw):
						return {"slot": "b%d" % i, "at": G.arr(o), "yaw": yaw, "road": false, "gate": G.arr(_gate(o, sea, l, need))}
	for i in piers.size():
		var half := _head(p, i)
		if half == 0.0 or l < 6.5:  # у короткого пирса сбоку площадка не даёт встать и шлюпу: он встаёт к ней самой
			continue
		var tip := G.vec(piers[i].tip)
		var d := ((tip - G.vec(piers[i].root)) * Vector3(1, 0, 1)).normalized()
		var side := d.cross(Vector3.UP)
		var yaw := atan2(-d.x, -d.z)
		for e: float in [1.0, -1.0]:
			var slot := "bh%d%s" % [i, "a" if e > 0.0 else "b"]
			if used.has(slot):
				continue
			var under := _jib(p, i).dot(side) * e > 0.3
			for k in 5:
				# Стрела крана нависает над палубой: ей место между мачтами, иначе судно ими за неё и зацепится.
				if under and (k > 1 or l > 26.0):
					break
				var o := tip + d * (0.5 + l * 0.07 * k) + side * e * (half + wide * 0.5 + 0.7)
				o.y = float(p.y) + 0.1
				if _floats(o, yaw, l, need) and fits.call(o, yaw) and not locks.call(slot, o, yaw):
					return {"slot": slot, "at": G.arr(o), "yaw": yaw, "road": false, "gate": G.arr(_gate(o, d, l, need))}
	return {}


## Рейд дальше обычного: у пологих берегов глубина начинается метрах в двухстах.
static func _wider(p: Dictionary, x: Transform3D, deeps: Array, most: int, gap: float) -> void:
	var l := float(p.len)
	for deep: float in deeps:
		for z: float in [70.0, 95.0, 125.0, 160.0, 195.0, 220.0]:
			for k: float in [0.0, -1.0, 1.0, -2.2, 2.2]:
				var o := x * Vector3(k * l, 0, -z)
				if (p.roads as Array).size() >= most or _deep(o) < deep or not _floats(o, atan2(-x.basis.x.x, -x.basis.x.z), 24.0 if gap < 60.0 else 58.0, deep - 0.6):
					continue
				if (p.roads as Array).any(func(q: Array) -> bool: return G.flat(G.vec(q)).distance_to(G.flat(o)) < gap):
					continue
				(p.roads as Array).append([snappedf(o.x, 0.01), snappedf(float(p.y), 0.01), snappedf(o.z, 0.01)])


static func _gate(at: Vector3, sea: Vector3, l: float, need: float) -> Vector3:
	for k: float in [1.0, 0.7, 0.45]:
		var g := at + sea * (l + 10.0) * k
		if _deep(g) > need:
			return g
	return at


## Ближайшая точка мостовой или пирса к месту на воде: отсюда грузят и сходят на берег.
static func bank(b: Dictionary, at: Vector3) -> Vector3:
	var p := _port(b)
	if p.is_empty():
		var o := Exodus.shore_near(at, 60.0)
		return o if o != Vector3.INF else at
	var best := Vector3.INF
	for q: Array in _piers(p).map(func(o: Dictionary) -> Array: return [G.vec(o.root), G.vec(o.tip)]) + _quays(p).map(func(o: Array) -> Array: return [o[0] * Vector3(-float(o[1]) * 0.5, 0, 0.8), o[0] * Vector3(float(o[1]) * 0.5, 0, 0.8)]):
		var a: Vector3 = q[0]
		var way: Vector3 = (q[1] as Vector3) - a
		var k := clampf((at - a).dot(way) / maxf(way.length_squared(), 0.01), 0.02, 0.98)
		var o := a + way * k
		if best == Vector3.INF or G.flat(o).distance_to(G.flat(at)) < G.flat(best).distance_to(G.flat(at)):
			best = o
	return best


## Куда выходят из лодки у at: на стенку, если она у самого борта, иначе на ближний песок, а не за десять шагов по воде.
static func step_out(b: Dictionary, at: Vector3) -> Vector3:
	var wall := bank(b, at) if not _port(b).is_empty() else Vector3.INF
	var gap := G.flat(wall).distance_to(G.flat(at)) if wall != Vector3.INF else 14.0
	if gap < 3.5:
		return wall
	var o := Boarding.landing(at, minf(gap, 14.0))
	return o if o != Vector3.INF else wall if wall != Vector3.INF else bank(b, at)


## Где шлюпка подходит к берегу: у лестницы набережной, у простой деревни или развалин - на песке: [место, поворот].
static func beach(b: Dictionary) -> Array:
	var port := _port(b)
	if not port.is_empty():
		return port.boat if port.has("boat") else port.boats if not port.boats[0][0] is Array else port.boats[0]
	var a := float(b.shore[2])
	var d := Vector3(cos(a), 0, sin(a))
	var p := Vector3(b.shore[0], 0, b.shore[1])
	for r in 12:
		var o := p + d * (r - 2.0)
		if _deep(o) > 0.4:
			p = o
			break
	p.y = mirror(p)
	return [G.arr(p), atan2(d.x, d.z)]


static var _ramps := {}  # деревня и участок набережной -> [[x, насколько земля ниже набережной]...]

## Где с берега взойти на набережную: не там, где до неё ступень по грудь и под настил уходит вода. От торца и с отмели перед стенкой сперва обходят угол по берегу, а последняя точка - сам всход. Пусто - идти и так
## можно: уже наверху, идёт не туда или плывёт - из воды лезут по сваям.
static func ascents(b: Dictionary, from: Vector3, to: Vector3) -> Array:
	var p := _port(b)
	if not p.has("len") or Seaway.depth(from) > 0.9:
		return []
	var all := _quays(p)
	var i := _by_quay(all, from)
	var j := _by_quay(all, to)
	var f: Transform3D = all[i][0]
	var x: Transform3D = all[j][0]
	var a := f.affine_inverse() * from
	var c := x.affine_inverse() * to
	if c.z > Port.DEEP or c.y < -0.7 or a.y > -Person.STEP or pave(from + Vector3(0, 0.5, 0)) > from.y - 0.5 and pave(from + Vector3(0, 0.5, 0)) < from.y + 0.5:
		return []  # не на набережную или уже на ней
	var out := []
	if a.z < Port.DEEP - 0.3:
		var best := []
		var bs := 1e9
		for k in all.size():
			var q: Transform3D = all[k][0]
			var l := float(all[k][1]) * 0.5 + 1.5
			for e: float in [-1.0, 1.0]:
				if pave(q * Vector3(e * l, 0.5, 3.5)) > -INF:
					continue  # тут стык с соседним участком, а не торец
				var way := [q * Vector3(e * l, 0, Port.DEEP + 1.0)]
				if (q.affine_inverse() * from).z < 0.3:
					way.push_front(q * Vector3(e * l, 0, -0.6))
				if way.any(func(o: Vector3) -> bool: return Seaway.depth(o) > 0.9):
					continue
				var cost := G.flat(way[0]).distance_to(G.flat(from))
				if cost < bs:
					bs = cost
					best = way
		if best.is_empty():
			return []
		out = best.map(func(o: Vector3) -> Vector3: return Vector3(o.x, G.world.top(o.x, o.z), o.z))
	var near := x.affine_inverse() * (out[-1] as Vector3 if not out.is_empty() else from)
	var half := maxf(0.0, float(all[j][1]) * 0.5 - 2.5)  # не у самого торца: там всходом сочли бы место под стенкой
	var key := "%s:%d" % [b.id, j]
	var r: Array = _ramps.get(key, [])
	if r.is_empty():
		for k in int(half * 2.0) + 1:
			var q := x * Vector3(k - half, 0, Port.DEEP + 0.8)
			r.append([k - half, x.origin.y - G.world.top(q.x, q.z)])
		_ramps[key] = r
	var top := Vector3.INF
	var ts := 1e9
	for q: Array in r:
		var cost := maxf(0.0, float(q[1]) - 0.45) * 60.0 + absf(float(q[0]) - c.x) + absf(float(q[0]) - near.x) * 0.5
		if cost < ts:
			ts = cost
			top = x * Vector3(q[0], 0, Port.DEEP - 2.4)
	return out + [top]


## У какого участка набережной эта точка.
static func _by_quay(all: Array, p: Vector3) -> int:
	var best := 0
	var bd := 1e9
	for i in all.size():
		var o := (all[i][0] as Transform3D).affine_inverse() * p
		var d := Vector2(maxf(absf(o.x) - float(all[i][1]) * 0.5, 0.0), maxf(-o.z, maxf(o.z - Port.DEEP, 0.0))).length()
		if d < bd:
			bd = d
			best = i
	return best


## Дорога по порту: от склада к пирсу и по нему до места.
static func road(b: Dictionary, from: Vector3, to: Vector3) -> Array:
	var p := _port(b)
	if p.is_empty():
		return [to]
	var out := []
	var a := _pier_of(p, from)
	var c := _pier_of(p, to)
	if a != c:
		var root := func(i: int, at: Vector3) -> Vector3:
			if i < 0:
				return at
			var q: Dictionary = _piers(p)[i]
			return G.vec(q.root) + (G.vec(q.root) - G.vec(q.tip)).normalized() * 2.2  # поглубже на мостовую: с самого края срезали бы угол по воде
		var one: Vector3 = root.call(a, from)
		var two: Vector3 = root.call(c, to)
		if a >= 0:
			out.append(one)
		out.append_array(_along(p, one, two))
		if c >= 0:
			out.append(two)
	elif a < 0:
		out.append_array(_along(p, from, to))
	out.append(to)
	return out


## Набережная ломается вместе с берегом: прямая с участка на участок идёт по воде. Дорога - вдоль каждого, от стыка к стыку.
static func _along(p: Dictionary, from: Vector3, to: Vector3) -> Array:
	if not p.has("len"):
		return []
	var all := _quays(p)
	var near := func(at: Vector3) -> int:
		var best := -1
		var bd := 3.0
		for i in all.size():
			var o := (all[i][0] as Transform3D).affine_inverse() * at
			var d := Vector2(maxf(absf(o.x) - float(all[i][1]) * 0.5, 0.0), maxf(-o.z, maxf(o.z - Port.DEEP, 0.0))).length()
			if d < bd:
				bd = d
				best = i
		return best
	var a: int = near.call(from)
	var c: int = near.call(to)
	if a >= 0 and c < 0:
		var home := _along(p, to, from)  # с набережной в город - той же дорогой, что из города
		home.reverse()
		return home
	if c < 0 or a == c:
		return []
	var f: Transform3D = all[c][0]
	if a < 0 and all.size() > 1:
		# Берег изогнут, и прямая к дальнему участку идёт по воде: на мостовую выходят там, куда дойдут посуху.
		var order := range(all.size())
		order.sort_custom(func(i: int, j: int) -> bool: return absi(i - c) < absi(j - c))
		for i: int in order:
			var g: Transform3D = all[i][0]
			var half := float(all[i][1]) * 0.5 - 1.0
			var back := g.affine_inverse()
			var on := g * Vector3(clampf((back * (to if i == c else from)).x, -half, half), 0, 2.4)
			if (back * from).z > Port.DEEP and _dry(from, on):
				return [on] + (_along(p, on, to) if i != c else [])
	if a < 0:
		var o := f.affine_inverse() * to
		var side := f.affine_inverse() * from
		# С берега: сперва на мостовую с тыла. Кто сбоку или с воды, тому выбирать не из чего.
		return [f * Vector3(clampf(o.x, -float(all[c][1]) * 0.5 + 1.0, float(all[c][1]) * 0.5 - 1.0), 0, 2.4)] if side.z > Port.DEEP else []
	var out := []
	var step := signi(c - a)
	var i := a
	while i != c:
		for e: Array in [[i, i + step], [i + step, i]]:
			var g: Transform3D = all[e[0]][0]
			var way := signf((g.affine_inverse() * (all[e[1]][0] as Transform3D).origin).x)
			out.append(g * Vector3(way * (float(all[e[0]][1]) * 0.5 - 0.6), 0, 2.4))
		i += step
	return out


## Нет ли на прямой воды по пояс: мостовая и пирсы над водой - суша.
static func _dry(a: Vector3, b: Vector3) -> bool:
	var n := ceili(G.flat(b - a).length() / 1.5)
	for i in range(1, n):
		var o := a.lerp(b, float(i) / n)
		if _deep(o) > 0.6 and pave(Vector3(o.x, b.y + 1.0, o.z)) == -INF:
			return false
	return true


## Кто на пирсе, а идёт с него, тот сперва идёт к корню и на мостовую: напрямик он срезал бы угол через край настила. INF - идти и так.
static func off_pier(b: Dictionary, from: Vector3, to: Vector3) -> Vector3:
	var p := _port(b)
	if p.is_empty() or absf(pave(from + Vector3(0, 0.3, 0)) - from.y) > 0.4:
		return Vector3.INF
	var i := _pier_of(p, from)
	if i < 0 or _pier_of(p, to) == i:
		return Vector3.INF
	var root := G.vec(_piers(p)[i].root)
	var o := root + ((root - G.vec(_piers(p)[i].tip)) * Vector3(1, 0, 1)).normalized() * 2.2
	return o if G.flat(o - from).length() > 1.0 else Vector3.INF


## Направление к месту по дороге порта. memo помнит её между кадрами.
static func toward(b: Dictionary, q: Person, to: Vector3, memo: Dictionary) -> Vector3:
	if not memo.has("to") or (memo.to as Vector3).distance_to(to) > 1.0:
		memo.to = to
		memo.way = road(b, q.global_position, to)
	var way: Array = memo.way
	while way.size() > 1 and Brain.to(q, way[0]).length() < 0.9:
		way.pop_front()
	return Brain.to(q, way[0]).normalized()


# --- общий ход


func tick(dt: float) -> void:
	var mark := Laps.open()
	_build()
	mark = Laps.cut(&"люди: dockside: сборка судна", mark)
	_horizon(dt)
	Laps.shut(&"люди: dockside: паруса вдали", mark)
	_hired = maxi(0, _hired - 1)
	if not _hire.is_empty() and _hired == 0:
		_hired = 3
		var next: Array = _hire.pop_front()
		if is_instance_valid(next[0]):  # лодка, что звала гребца, могла уже уйти из мира
			(next[1] as Callable).call()
	for n: Variant in tenders:
		if is_instance_valid(n) and (n as Tender).done:
			(n as Tender).drop()
	if tenders.any(func(n: Variant) -> bool: return not is_instance_valid(n) or (n as Tender).done):
		tenders.assign(tenders.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Tender).done))
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	if not _seek.is_empty() and _seek.way != null:
		_found()
	_count_t -= 0.5
	if _count_t <= 0.0:
		_count_t = 3.0
		for t: Dictionary in far.duplicate():
			_reckon(t)
	var lap := Laps.open()
	_back()
	lap = Laps.cut(&"люди: dockside: вернулись", lap)
	_passing()
	lap = Laps.cut(&"люди: dockside: мимо", lap)
	var me := G.player.global_position
	for id: String in craft.keys():
		var c: Craft = craft[id]
		if dead(c.v) or c.d > REACH + 40.0:
			c.free_all()
			craft.erase(id)
	for id: String in G.folk.villages:
		var v: Dictionary = G.folk.villages[id]
		var port := not _port(v).is_empty()
		if not port and (v.get("shore") == null or not v.get("born", false)):
			continue
		var d := G.flat(me).distance_to(G.flat(G.arr_xf(v.port.xf).origin) if port else Vector2(v.shore[0], v.shore[1]))
		if craft.has(id):
			(craft[id] as Craft).d = d
		if dead(v):
			continue
		lap = Laps.open()
		if d < FILL and (port or v.get("town", false)):
			_populate(v)
			lap = Laps.cut(&"люди: dockside: заселить", lap)
		if d > REACH + 60.0:
			continue
		if d < REACH:
			if not craft.has(id) and not _raising(v):
				craft[id] = Craft.new(self, v, d)
				lap = Laps.cut(&"люди: dockside: лодки", lap)
		if port:
			_sweep(v)
			if _port(v).has("len") and not _raising(v):
				Mouth.look(v, _mouths)
			_porters(v, d)
			lap = Laps.cut(&"люди: dockside: порт", lap)
		if craft.has(id):
			(craft[id] as Craft).tick()
			Laps.shut(&"люди: dockside: причал", lap)


var _mouths := {}  # порт -> вопрос о входе в гавань, см. Mouth.look
const BASIN := 60.0  # на столько от причалов гавань чистят от скал, м
var _basins := {}  # порт -> {cells - клетки, что ещё не просмотрены, rocks - что убрать}


## Гавань строят - скалы в ней убирают: морская скала в три обхвата перед самым причалом запирала судно, стоящее у него. Смотрят
## понемногу, по нескольку клеток, а убирают, когда игрок этого не видит. В старых мирах - так же, при первом подходе к порту.
func _sweep(v: Dictionary) -> void:
	var p := _port(v)
	if not p.has("len") or p.get("swept", false) or v.done[-1] == "port" and not (v.get("queue", []) as Array).is_empty():
		return
	if not _basins.has(v.id):
		var cells := {}
		for q: Dictionary in p.berths:
			var at := G.vec(q.at)
			var a := Flora.cell(at - Vector3(BASIN, 0, BASIN))
			var b := Flora.cell(at + Vector3(BASIN, 0, BASIN))
			for x in range(a.x, b.x + 1):
				for z in range(a.y, b.y + 1):
					cells[Vector2i(x, z)] = true
		_basins[v.id] = {"cells": cells.keys(), "rocks": []}
	var w: Dictionary = _basins[v.id]
	for i in mini(12, (w.cells as Array).size()):
		w.rocks.append_array(G.flora.items_of(w.cells.pop_back()).filter(func(it: Dictionary) -> bool: return in_way(p, it)))
	for it: Dictionary in (w.rocks as Array).duplicate():
		if hidden(it.p):
			w.rocks.erase(it)
			G.flora.remove(it, 99999)
	if (w.cells as Array).is_empty() and (w.rocks as Array).is_empty():
		_basins.erase(v.id)
		p.swept = true


## Мешает ли этот камень судам порта: торчит со дна выше, чем ходит киль, и стоит у причала или велик и перед ним.
static func in_way(p: Dictionary, it: Dictionary) -> bool:
	var d: Dictionary = FloraDefs.LIST[it.k]
	if d.t != "rock" or not d.has("r"):
		return false
	var r := float(d.r) * float(it.s)
	var l := G.world.water_level(it.p.x, it.p.z)
	var floor_ := G.world.top(it.p.x, it.p.z)
	if l < -900.0 or l - floor_ < 0.8 or floor_ + (float(d.h) * float(it.s) if d.has("h") else r * 1.3) < l - 2.8:
		return false
	return (p.berths as Array).any(func(q: Dictionary) -> bool: return G.flat(G.vec(q.at) - it.p).length() < (BASIN if r > 0.9 else float(q.l) * 0.5 + 12.0))


## Не увидит ли игрок, как в этой точке появится или пропадёт судно.
static func hidden(p: Vector3) -> bool:
	return Rim.unseen(p, Rim.sight(), 6.0)


static func _rank() -> int:
	return clampi(G.opt.get("quality", 1), 0, 2)


## Сколько судов держит порт: у причалов и на рейде. На слабых телефонах меньше.
func _want(p: Dictionary) -> Vector2i:
	if p.is_empty():
		return Vector2i(1, 0)
	var road := [1, 1, 2][_rank()] as int
	return Vector2i(mini((p.berths as Array).size() + 2, Traders.MOST[_rank()].y - road), road)


static func _raising(v: Dictionary) -> bool:
	return not (v.get("queue", []) as Array).is_empty() and v.done[-1] == "port"


## Можно ли сейчас вывести ещё одного человека: по одному за несколько кадров.
func may_hire() -> bool:
	if _hired > 0 or not _hire.is_empty():
		return false
	_hired = 3
	return true


## Откуда выходят люди порта, чтобы не появиться на глазах: из-за склада, а то с площади. INF - везде видно.
func door(v: Dictionary) -> Vector3:
	var list := []
	var p := _port(v)
	for q: Array in p.get("stores", [p.store] if p.has("store") else []):
		list.append(G.vec(q))
	list.append(v.get("fire", v.p))
	if not p.is_empty():
		# С набережной видно и склад, и площадь: тогда идут из-за домов.
		var f := G.arr_xf(p.xf)
		for x: float in [0.0, -34.0, 34.0]:
			var o := f * Vector3(x, 0, 42.0)
			o.y = G.world.top(o.x, o.z)
			if G.world.water_level(o.x, o.z) < o.y - 0.3:
				list.append(o)
	for at: Vector3 in list:
		if Rim.unseen(at) or not Brain.seen(at + Vector3(0, 1, 0), 110.0):
			return at
	return Vector3.INF


func _populate(v: Dictionary) -> void:
	if not _laying.is_empty() or not _seek.is_empty() or _raising(v):
		return
	var now := Vector2i.ZERO
	for t: Dictionary in ships_at(v.id) + far_at(v.id):
		if str(t.slot).begins_with("b"):
			now.x += 1
		else:
			now.y += 1
	var want := _want(_port(v))
	var roads := now.x >= want.x
	if roads and now.y >= want.y:
		return
	if not _next.has(v.id):
		_next[v.id] = -1.0
	# Город давно скрылся из глаз: пока туда не смотрели, суда приходили и уходили. Вернулся игрок - кто-то у причалов уже стоит, а не
	# пустая гавань, где первого паруса ждать ещё часа два.
	var quay := G.arr_xf(v.port.xf).origin if _port(v).has("len") else Vector3(v.shore[0], 0, v.shore[1])
	if G.flat(quay).distance_to(G.flat(G.player.global_position)) < REACH or not _seen_at.has(v.id):
		_seen_at[v.id] = G.sky.time
	elif G.sky.time - float(_seen_at[v.id]) > 40.0 / Sky3D.DAY and float(_next[v.id]) > 0.0 and float(_next[v.id]) - G.sky.time < 1.0:
		_next[v.id] = -1.0
	if G.sky.time < absf(float(_next[v.id])) and float(_next[v.id]) != -1.0:
		return
	var plan := _pick(v, roads)
	if plan == "" and not roads and now.y < want.y:
		roads = true
		plan = _pick(v, true)
	if plan == "":
		_next[v.id] = G.sky.time + 0.03
		return
	var spot := place(v, float(Traders.of(plan).l), float(Traders.of(plan).wide), float(Traders.of(plan).deep), "r" if roads else "b")
	if not _exits.has(v.id):
		_sound(v, G.vec(spot.gate))
	if float(_exits[v.id][0]) < float(Traders.of(plan).deep):
		return  # промер ещё идёт
	if G.vec(spot.at).distance_to(G.player.global_position) > BYE - 15.0:
		return
	if hidden(G.vec(spot.at)) and float(_next[v.id]) == -1.0 and G.vec(spot.at).distance_to(G.player.global_position) > Skyline.NEAR:
		# Город ещё далеко: стоянка идёт записью, видно только силуэт.
		var t := _trip(_owner(v), v, null, plan, spot, G.vec(spot.at))
		G.folk.harbor.trips.erase(t)
		t.yaw = float(spot.yaw)
		t.t = G.rng.randf_range(0.15, STAY)
		t.fresh = true
		t.load = {["plank", "cloth", "salt", "rope"][G.rng.randi() % 4]: 10, "stone": 4}
		_remember(t)
		return
	if hidden(G.vec(spot.at)) and float(_next[v.id]) == -1.0:
		# Город издали: здесь уже кто-то стоит и грузится.
		_lay(plan, str(_owner(v).id), _pose(spot, plan), func(s: Vehicle) -> void:
			var t := _trip(_owner(v), v, s, plan, spot)
			t.t = G.rng.randf_range(0.15, STAY)
			_stock(t, s, false)  # уложат один раз, без снятого
			for id: String in (t.load as Dictionary).keys():
				if G.rng.randf() < 0.4:
					t.load.erase(id)  # это уже снято
			G.folk.harbor._cargo(s, t.load)
			t.deal = 0, true)
		return
	# Кто-то придёт: ищем фарватер от соседнего порта или из открытого моря.
	_next[v.id] = G.sky.time + G.rng.randf_range(0.05, 0.14)
	var from := _origin(v, plan)
	if from.is_empty():
		return
	_seek = {"new": true, "a": from.a, "b": v, "plan": plan, "spot": spot, "way": null}
	var q := _seek
	_survey(q, plan, from.get("spot", {"gate": G.arr(from.at)}), spot)


## Проложить путь в рабочем потоке: q.way - фарватер, q.ends - [отход, подход].
func _survey(q: Dictionary, plan: String, a: Dictionary, b: Dictionary, s: Vehicle = null) -> void:
	var o := Warp.by_hull(s, plan) if s else Warp.by_plan(plan)
	var need := float(Traders.of(plan).deep) if Traders.has(plan) else float(q.t.need)
	var about := _about([G.vec(a.get("at", a.gate)), G.vec(b.get("at", b.gate))], s)
	var tired: bool = q.has("t") and int(q.t.get("tries", 0)) > 2
	var ends := []
	q.ends = ends
	G.ask(q, "way", func() -> Array: return _passage(o, a, b, need, about, ends, tired))


## Промерить выход из порта: судно, которому из реки не выйти, туда и не заходило.
func _sound(v: Dictionary, gate: Vector3) -> void:
	_exits[v.id] = [-1.0, gate]
	var walls := _built(v) + _mole(v)
	var gates: Array = (_port(v).get("berths", []) as Array).map(func(q: Dictionary) -> Vector3: return G.vec(q.at))
	if gates.is_empty():
		gates = [gate]
	G.job(func() -> void:
		var got := _way_out(gate, walls)
		var pool := {}
		for aside: float in [3.6, 2.6, 1.8]:  # в тесной гавани жмутся: чем уже протока, тем мельче те, кто по ней ходит
			pool = _basin(gates, got[1], walls, aside)
			pool.all = _gates_met(pool, _reached(pool, []))
			if int(pool.all) * 2 >= gates.size():
				break
		(func() -> void:
			_exits[v.id] = got
			_pools[v.id] = pool).call_deferred(), true)


const CELL := 4.0
const PASSES := 1.7  # столько воды нужно тому, кто идёт мимо
var _pools := {}  # порт -> {at, free: клетка -> true, gates, out, memo}: где в гавани ходят суда


## Вода гавани клетками: где пройдёт судно средней руки. gates - откуда отходят, out - куда уходят. Считает рабочий поток.
static func _basin(gates: Array, out: Vector3, walls: Array, aside: float) -> Dictionary:
	var c := Vector3.ZERO
	for g: Vector3 in gates:
		c += g / gates.size()
	var free := {}
	var n := int(150.0 / CELL)
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			var p := c + Vector3(x, 0, z) * CELL
			if _deep(p) >= PASSES and not walls.any(func(w: Array) -> bool: return Warp.gap(G.flat(p), w) < aside):
				free[Vector2i(x, z)] = true
	return {"at": c, "free": free, "n": n, "gates": gates, "out": out, "aside": aside, "memo": {}}


## Клетки, докуда от чистой воды за гаванью дойдёт судно, если здесь стоит ещё и это. me - его обвод.
static func _reached(pool: Dictionary, me: Array) -> Dictionary:
	var free: Dictionary = pool.free
	var n: int = pool.n
	var c: Vector3 = pool.at
	var aside: float = pool.aside
	var shut := {}  # клетки, занятые этим судном
	for w: Array in me:
		var r := ceili((float(w[3]) + float(w[4]) + aside) / CELL)
		var o := Vector2i(roundi(((w[0] as Vector2).x - c.x) / CELL), roundi(((w[0] as Vector2).y - c.z) / CELL))
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				if Warp.gap(Vector2(c.x, c.z) + Vector2(o.x + x, o.y + z) * CELL, w) < aside:
					shut[o + Vector2i(x, z)] = true
	# С того края, куда уходят: ближняя к выходу клетка на границе.
	var from := Vector2i.MAX
	var best := INF
	for q: Vector2i in free:
		if maxi(absi(q.x), absi(q.y)) == n:
			var d := Vector2(c.x + q.x * CELL, c.z + q.y * CELL).distance_squared_to(G.flat(pool.out))
			if d < best:
				best = d
				from = q
	var seen := {}
	if from == Vector2i.MAX:
		return seen
	seen[from] = true
	var line: Array[Vector2i] = [from]
	var i := 0
	while i < line.size():
		var q := line[i]
		i += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if free.has(q + d) and not seen.has(q + d) and not shut.has(q + d):
				seen[q + d] = true
				line.append(q + d)
	return seen


## Скольким причалам закроет выход судно на этом месте.
func _locks(v: Dictionary, slot: String, at: Vector3, yaw: float, l: float, wide: float) -> bool:
	var pool: Dictionary = _pools.get(v.id, {})
	if pool.is_empty():
		return false
	var key := "%s %d %d %d %d" % [slot, ceili(l / 5.0), roundi(yaw * 4.0), roundi(at.x * 0.5), roundi(at.z * 0.5)]
	if not pool.memo.has(key):
		pool.memo[key] = _gates_met(pool, _reached(pool, Warp.rects(Warp.outline(l, wide, 0.0), at, yaw))) < int(pool.all) - 1
	return pool.memo[key]


static func _gates_met(pool: Dictionary, seen: Dictionary) -> int:
	var n := 0
	for g: Vector3 in pool.gates:
		var o := (g - (pool.at as Vector3)) / CELL
		var met := false
		for x in range(-2, 3):
			for z in range(-2, 3):
				met = met or seen.has(Vector2i(roundi(o.x) + x, roundi(o.z) + z))
		n += 1 if met else 0
	return n


## С какой осадкой отсюда уйдёшь дальше четырёхсот метров по воде: разливаемся от порта сперва по глубокой воде, потом по мелкой.
static func _way_out(gate: Vector3, walls := []) -> Array:
	const S := 12.0
	const FAR := 35
	var w := G.world
	var bars := Warp.grid(gate, S, walls, 4.0)
	var deep := {Vector2i.ZERO: 99.0}
	for need: float in [5.6, 5.0, 4.0, 3.6, 3.0, 2.6, 2.2, 1.8, 1.5, 1.2, 1.0]:
		var been := {Vector2i.ZERO: true}
		var line: Array[Vector2i] = [Vector2i.ZERO]
		var k := 0
		while k < line.size() and k < 5000:
			var c := line[k]
			k += 1
			if c.length_squared() > FAR * FAR:
				return [need, Vector3(gate.x + c.x * S, w.water_level(gate.x + c.x * S, gate.z + c.y * S), gate.z + c.y * S)]
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				var q := c + d
				if been.has(q):
					continue
				if bars.has(q) and Warp.barred(G.flat(gate) + Vector2(c) * S, G.flat(gate) + Vector2(q) * S, bars[q], 4.0):
					continue
				been[q] = true
				if not deep.has(q):
					var l := w.water_level(gate.x + q.x * S, gate.z + q.y * S)
					deep[q] = l - w.height(gate.x + q.x * S, gate.z + q.y * S) if l > -900.0 else -1.0
				if float(deep[q]) >= need or float(deep[q]) >= 0.0 and q.length_squared() < 4:
					line.append(q)
	return [0.0, gate]


## Какое судно ждать: какие суда ходят к этому берегу, решает Traders, а сюда войдёт то, которому хватит воды и места. На рейд
## встают те, кому у причала тесно. small - большое здесь уже стоит.
func _pick(v: Dictionary, roads: bool, small := false) -> String:
	var most := Traders.BIG if small else Traders.longest(ships_at(v.id) + far_at(v.id))
	var out := float(_exits[v.id][0]) if _exits.has(v.id) else -1.0
	var tries := 0
	for plan in Traders.draw(v, 14.0 if roads else 0.0, most):
		var c := Traders.of(plan)
		if out >= 0.0 and out < float(c.deep):
			continue
		if not place(v, float(c.l), float(c.wide), float(c.deep), "r" if roads else "b").is_empty():
			return plan
		tries += 1
		if tries > 9:
			break
	return ""


static func _coast(p: Vector3, n: int) -> Array:
	return G.folk.around(p, n, true).filter(func(b: Dictionary) -> bool: return b.get("shore") != null)


## Чьё судно: из какой-нибудь приморской деревни по соседству.
func _owner(v: Dictionary) -> Dictionary:
	var list := _coast(v.p, 4).filter(func(b: Dictionary) -> bool: return b.id != v.id and not dead(b))
	return list[G.rng.randi() % list.size()] if not list.is_empty() else v


## Откуда придёт судно: из соседнего порта, а нет такого - с моря.
func _origin(v: Dictionary, plan: String) -> Dictionary:
	var c: Vector3 = G.arr_xf(v.port.xf).origin if not _port(v).is_empty() else Vector3(v.shore[0], 0, v.shore[1])
	var need := float(Traders.of(plan).deep)
	var list := _coast(c, 4).filter(func(b: Dictionary) -> bool:
		var d := G.flat(b.p).distance_to(G.flat(c))
		return b.id != v.id and d > 260.0 and d < 1300.0 and not dead(b))
	list.shuffle()
	for b: Dictionary in list.slice(0, 3):
		var s := place(b, float(Traders.of(plan).l), float(Traders.of(plan).wide), need)
		if not s.is_empty():
			return {"a": b, "at": G.vec(s.gate), "spot": s}
	var o := _open(c, need)
	return {"a": _owner(v), "at": o} if o != Vector3.INF else {}


## Глубокое место в открытой воде за горизонтом.
static func _open(c: Vector3, need: float) -> Vector3:
	for r: float in [640.0, 860.0, 1100.0, 420.0]:
		for i in 12:
			var a := (i + G.rng.randf()) * TAU / 12.0
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			if _deep(p) > need + 1.5:
				return Vector3(p.x, mirror(p), p.z)
	return Vector3.INF


func _found() -> void:
	var q := _seek
	_seek = {}
	if not q.get("new", false):
		_sail_to(q)
		return
	var way: Array = q.way
	if not way.is_empty():
		q.spot.gate = G.arr(way[-1])
	# Начинает там, где его ещё не видно: ближе к порту, чем дальний конец пути, но за горизонтом.
	var line := []
	for i in way.size() - 1:
		var a: Vector3 = way[i]
		var b: Vector3 = way[i + 1]
		for k in ceili(a.distance_to(b) / 12.0):
			line.append([a.move_toward(b, k * 12.0), i + 1])
	var at := -1
	for i in line.size():
		if hidden(line[i][0]):
			at = i
	if at < 0 or line.size() < 3:
		return
	while at > 0 and hidden(line[at - 1][0]) and (line[at][0] as Vector3).distance_to(way[-1]) < 90.0:
		at -= 1
	var p: Vector3 = line[at][0]
	way = way.slice(int(line[at][1]))
	var d := ((way[0] as Vector3) - p).normalized()
	var spot: Dictionary = q.spot
	if p.distance_to(G.player.global_position) > Skyline.NEAR:
		# Ещё далеко: дальше идёт по часам, а у края видимости станет настоящим.
		var t := _trip(q.a, q.b, null, q.plan, spot, p)
		t.way = way.map(func(o: Vector3) -> Array: return G.arr(o))
		t.leg = "out"
		t.fresh = true
		G.folk.harbor.trips.erase(t)
		t.load = {["plank", "cloth", "salt", "rope"][G.rng.randi() % 4]: 10, "stone": 4}
		_remember(t)
		return
	_lay(q.plan, str(q.a.id), Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), _on_water(p, q.plan)), func(s: Vehicle) -> void:
		var t := _trip(q.a, q.b, s, q.plan, spot)
		t.way = way.map(func(o: Vector3) -> Array: return G.arr(o))
		t.leg = "out"
		t.v = 2.0
		G.folk.harbor._lade(t, q.a, s)
		_stock(t, s), true)


## Пустым в порт не ходят.
func _stock(t: Dictionary, s: Vehicle, show := true) -> void:
	if (t.load as Dictionary).is_empty():
		t.load = {["plank", "cloth", "salt", "rope"][G.rng.randi() % 4]: 10, "stone": 4}
		if show:
			G.folk.harbor._cargo(s, t.load)


# --- постройка вне глаз


static func _on_water(p: Vector3, plan: String) -> Vector3:
	var l := G.world.water_level(p.x, p.z)
	return Vector3(p.x, (l if l > -900.0 else p.y) + Traders.line(plan), p.z)


static func _pose(spot: Dictionary, plan: String) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(spot.yaw)), _on_water(G.vec(spot.at), plan))


## Большое судно - сотни деталей: чертёж, корпус и обмер готовит рабочий поток, а в мир оно встаёт уже целым.
## owner - чьё оно: хозяин известен с первого кадра, иначе, пока считают палубы и трюм, оно ничейное, то есть игрока.
## veil - встаёт в мир, только когда игрок этого не видит. drop - что сделать, если так и не дождались.
func _lay(plan: String, owner_: String, at: Transform3D, fn: Callable, veil := false, drop := Callable()) -> void:
	var v := Vehicle.new()
	v.lost = true  # пока не готово, для мира его нет
	v.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	v.freeze = true
	v.transform = at
	v.folk = owner_
	var q := {"v": v, "later": null, "fn": fn, "plan": plan, "veil": veil, "drop": drop, "since": Time.get_ticks_msec()}
	_laying = q
	G.job(func() -> void:
		var later := v.assemble(Traders.parts(plan), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
		Traders.sit(plan, v)
		v.bilge.picture()  # обводы трюма: в кадре, где судно подходит близко, это рывок
		for p in later:
			if p.data.get("form", "") == "boat":
				Boats.mesh(p.data.kind, true)
				Boats.mesh(p.data.kind, false)
		var hulls := Shaped.hulls(v)
		(func() -> void:
			Shaped.knead_all(hulls.map(func(h: Array) -> Array: return h[1]), func(pics: Array) -> void:
				if not is_same(_laying, q):
					v.free()  # пока строили, мир уже другой
					return
				for i in hulls.size():
					Shaped._baked[hulls[i][0][0]] = [hulls[i][0][1], pics[i]]
				q.later = later, at.origin)).call_deferred(), true, at.origin, true)


var _outfit: Array[Dictionary] = []  # суда уже в мире, а припас им раскладывают следующими кадрами: {v, part, todo}


## Одно дело за кадр: найти места, поставить вещь, обмерить трюм и люк. Вместе это рывок.
func _fit_out() -> void:
	var o := _outfit[0]
	if not is_instance_valid(o.v):
		_outfit.pop_front()
		return
	if not (o.todo as Array).is_empty():
		var q: Array = (o.todo as Array).pop_front()
		Magazine.put(o.v, q[0], q[1], 1)
		return
	o.part = int(o.part) + 1
	match int(o.part):
		0:
			if Magazine.bare(o.v):
				o.todo = Magazine.outfit(o.v, 0)
			else:
				o.part = 1
		1:
			o.todo = Magazine.outfit(o.v, 1)
		2:
			Hold.racks(o.v)
		_:
			Freight.hatch_of(o.v)
			_outfit.pop_front()


func _build() -> void:
	if not _outfit.is_empty():
		_fit_out()
		return
	if _laying.is_empty():
		return
	var q := _laying
	if q.has("fit"):
		# Судно встало; палубы, люки и груз считаем по одному за кадр: вместе это рывок.
		if not is_instance_valid(q.v):
			_laying = {}
		elif int(q.fit) < 2:
			if int(q.fit) == 0:
				Berth.know(q.v, q.floors)
			else:
				Lading.boards(q.v)
			q.fit = int(q.fit) + 1
		else:
			_laying = {}
			(q.fn as Callable).call(q.v)
			_outfit.append({"v": q.v, "part": -1, "todo": []})
		return
	if q.later == null:
		return
	var v: Vehicle = q.v
	var u := Time.get_ticks_usec()
	var most := G.spare(1500, 400)
	while not (q.later as Array).is_empty():
		v._shape((q.later as Array).pop_back())
		if Time.get_ticks_usec() - u > most:
			return
	if not q.has("ripe"):
		q.ripe = false
		var hull := v.solids()
		var rev := v.deck_rev
		var own := v.parts.duplicate()  # до выхода в мир детали никто не трогает
		G.job(func() -> void:
			G.ripen(hull)
			var got := [rev, Berth._levels(own)]
			(func() -> void:
				q.floors = got
				q.ripe = true).call_deferred())  # q читает каждый кадр главный поток: пишет в него только он
	if not q.ripe:
		return
	if q.veil and not hidden(v.position):
		# Пока строили, игрок повернулся сюда: подождём, а нет - пусть плывёт дальше по часам.
		if Time.get_ticks_msec() - int(q.since) > 25000:
			_laying = {}
			v.free()
			if (q.drop as Callable).is_valid():
				(q.drop as Callable).call()
		return
	q.fit = 0
	v.lost = false
	v.position = _on_water(v.position, q.plan)  # чертёж собран, теперь известно, как он сидит в воде
	G.game.vehicles.add_child(v)
	v.set_meta("plan", q.plan)
	still(v)


## Стоит или идёт под управлением команды: положение считаем сами, вода и волны его только качают. Так и дешевле, и ровнее.
static func still(s: Vehicle) -> void:
	s.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	s.freeze = true
	s.set_physics_process(false)
	s._afloat = true
	s.moored = true
	s.set_meta("tramp", true)
	if not s.has_meta("stance"):
		s.set_meta("stance", s.poise())


## Судно взяли в руки, пробили или забрали: дальше оно живёт по общим законам.
func wake(s: Vehicle) -> void:
	if not s.has_meta("tramp"):
		return
	s.remove_meta("tramp")
	var m := s.get_node_or_null("dolls")
	if m:
		m.queue_free()
	s.freeze = false
	s.linear_velocity = Vector3.ZERO
	s.angular_velocity = Vector3.ZERO
	s.set_physics_process(true)
	for n in tenders:
		if is_instance_valid(n) and is_same(n.ship, s):
			n.done = true


# --- рейс


func _trip(a: Dictionary, b: Dictionary, s: Vehicle, plan: String, spot: Dictionary, p := Vector3.ZERO) -> Dictionary:
	if s:
		s.folk = str(a.id)
		p = s.global_position
	var t := {"id": randi() & 0xffffff, "from": a.id, "to": b.id, "ship": s, "at": G.arr(p), "home": G.arr(p), "yaw": s.global_rotation.y if s else 0.0, "way": [], "back": [], "leg": "stay", "t": STAY, "last": G.sky.time, "need": float(Traders.of(plan).deep) if Traders.has(plan) else s.draft() + 0.15, "load": {}, "stuck": 0.0,
		"tramp": true, "plan": plan, "slot": spot.get("slot", ""), "spot": spot, "been": [], "seen": [], "skip": [], "tries": 0, "laden": false, "line": Traders.line(plan), "v": 0.0, "k": 0.0, "hops": 0}
	G.folk.harbor.trips.append(t)
	return t


## Крупное судно деревни уходит бродить: три порта - и домой.
func roam(a: Dictionary, s: Vehicle) -> bool:
	if s.has_meta("tramp") or s._len < 12.0:
		return false
	a.sailed = G.sky.time
	var line := s.global_position.y - G.world.water_level(s.global_position.x, s.global_position.z)
	var t := _trip(a, a, s, "", {})
	var sit := s.poise()
	s.set_meta("stance", sit)
	t.line = float(sit[0]) if absf(float(sit[0]) - line) < 0.6 else clampf(line, -3.5, 2.0)
	t.need = s.draft() + 0.2
	t.leg = "wait"
	t.own = true
	G.folk.harbor._lade(t, a, s)
	still(s)
	return true


## Логика рейса, раз в кадр из Harbor._sail. Ход корпуса - в drift.
func sail(t: Dictionary, s: Vehicle, a: Dictionary, gone: float, dt: float, near: bool) -> void:
	if t.get("wreck", false):
		return
	if t.get("dolls") != not near:
		# Живых людей видно только рядом, издали на палубе фигурки.
		t.dolls = not near
		_dolls(t, s, hands_of(s))
	if s._hull_dirty and not s.is_physics_processing():
		# Пробили борт или отломали деталь: команде уже не до торговли.
		t.wreck = true
		_party_off(t)
		wake(s)
		return
	var b: Dictionary = G.folk.villages[t.to]
	var me := G.player
	if t.plan != "" and s.global_position.distance_to(me.global_position) > Skyline.FAR and not t.get("hired", false) and not t.get("lift", false) and me.deck != s:
		_away(t, s)
		return
	# Прыжок часов - это сон и тюремная скамья, под тёмным экраном. Долгий кадр - не прыжок: судно лишь отстало и дойдёт на глазах само.
	var skip := gone * Sky3D.DAY - dt * maxf(G.sky.speed, 1.0)
	match t.leg:
		"stay":
			_stay(t, s, b, gone)
		"spoil":
			_spoil(t, s, b, gone)
		"wait":
			_choose(t, s)
		"drift":
			t.t = float(t.t) - gone
			if float(t.t) <= 0.0:
				_off(t)
		"out":
			t.hold = near and not t.get("hired", false) and G.folk.harbor._meet(t, s, a, dt)
			if skip > 2.0 and not t.hold:
				_leap(t, s, skip)
		"cast", "dock":
			if skip > 2.0:
				t.whisk = true  # время прыгнуло: судно уже на месте


## Ушло за горизонт: корпуса больше нет, а рейс идёт дальше по часам, с тем же грузом и к той же цели.
func _away(t: Dictionary, s: Vehicle) -> void:
	_party_off(t)
	G.folk.harbor.trips.erase(t)
	G.folk.harbor._crew_off(t)
	for n in tenders:
		if is_instance_valid(n) and is_same(n.t, t):
			n.done = true
	t.at = G.arr(s.global_position)
	t.yaw = s.global_rotation.y
	if t.leg in ["stay", "spoil", "wait", "drift"]:
		t.leg = "stay"
		t.t = maxf(0.0, float(t.t))
	elif t.leg == "dock":
		t.leg = "stay"
		t.t = STAY
		t.at = t.spot.at
		t.yaw = t.spot.yaw
		t.fresh = true
	else:
		t.leg = "out"
		t.fresh = true
	var o := G.folk.freight.of_trip(t)
	if o and t.leg == "stay":
		_settle(t, o)
	s.lost = true
	s.queue_free()
	_remember(t)


## Груз ушедшего судна при нём, см. Freight._book. Поднятое на палубу, но не снятое, снова в трюме.
func _settle(t: Dictionary, o: Freight.Order) -> void:
	for l: Dictionary in o.lots:
		if l.at == "deck" and not l["in"] and not l.get("done", false) and not l.has("parcel") and not l.get("food", false) and Items.has(l.id):
			t.load[l.id] = int(t.load.get(l.id, 0)) + int(l.n)
	t.fresh = false


func _remember(t: Dictionary) -> void:
	for k: String in ["ship", "hold", "stop", "dolls", "s0", "s1", "path", "helm", "cast", "warned", "late", "hail", "camp", "fire", "boat"]:
		t.erase(k)
	t.last = G.sky.time
	t.stuck = 0.0
	far.append(t)
	while far.size() > FLEET:
		# Самое дальнее из памяти уходит, его товар остаётся там, куда оно шло.
		var c := G.player.global_position
		var old: Dictionary = far[0]
		for q: Dictionary in far:
			if not q.has("busy") and G.vec(q.at).distance_to(c) > G.vec(old.at).distance_to(c):
				old = q
		_unload(old, 1.0)
		far.erase(old)


## Где судно сейчас по часам: идёт своим путём, стоит, торгует и уходит к следующему порту.
func _reckon(t: Dictionary) -> void:
	var sec := maxf(0.0, G.sky.time - float(t.last)) * Sky3D.DAY
	t.last = G.sky.time
	if not G.folk.knows(t.to) or not G.folk.knows(t.from) or not Traders.has(t.plan):
		far.erase(t)
		return
	var q: Dictionary = _plots.get(int(t.id), {})
	if not q.is_empty():
		if q.way == null:
			t.owe = float(t.get("owe", 0.0)) + sec
			return
		_plots.erase(int(t.id))
		if (q.way as Array).is_empty():
			(t.skip as Array).append(q.b)
			t.at = t.spot.get("at", t.at)
		else:
			t.way = (q.way as Array).map(func(p: Vector3) -> Array: return G.arr(p))
			t.at = G.arr(q.ends[0][-1])
			q.spot.gate = G.arr(q.way[-1])
			t.to = q.b
			t.spot = q.spot
			t.slot = q.spot.slot
			t.leg = "out"
			t.fresh = true
			t.skip = []
			sec += float(t.get("owe", 0.0))
		t.owe = 0.0
	if t.leg == "stay":
		var wait := float(t.t) * Sky3D.DAY
		if sec < wait:
			t.t = float(t.t) - sec / Sky3D.DAY
			return
		t.t = 0.0
		if t.has("busy") or sec - wait < 60.0 and (G.sky.hour() < 5.5 or G.sky.hour() > 18.5 or G.sky.wind > 0.86):
			return
		t.owe = sec - wait
		_plot(t)
		return
	var p := G.vec(t.at)
	var got := Rim.walk(p, t.way, sec * (2.2 if float(Traders.of(t.plan).l) < 9.0 else 2.6 if float(Traders.of(t.plan).l) < 18.0 else 2.9))
	t.at = G.arr(got[0])
	if (got[1] as Vector3) != Vector3.ZERO:
		t.yaw = atan2(-(got[1] as Vector3).x, -(got[1] as Vector3).z)
	if not (t.way as Array).is_empty() or t.has("busy"):
		return
	t.leg = "stay"
	t.at = t.spot.at
	t.yaw = float(t.spot.yaw)
	t.t = 0.0 if t.spot.get("sea", false) else maxf(0.0, G.rng.randf_range(0.75, 1.1) * STAY - float(got[2]) / 2.6 / Sky3D.DAY)
	if t.spot.get("sea", false):
		return
	t.hops = int(t.hops) + 1
	G.folk.harbor._tell(t)
	(t.been as Array).append(t.to)
	if (t.been as Array).size() > 3:
		(t.been as Array).pop_front()
	var b: Dictionary = G.folk.villages[t.to]
	b.traffic = float(b.get("traffic", 0.0)) + 1.0


var _plots := {}  # номер рейса -> {b, spot, way}: курс прокладывает поток


## Судно за краем отходит: груз сдан, взят новый, курс - в другой порт поблизости.
func _plot(t: Dictionary) -> void:
	if not _plots.is_empty():
		return  # по одному: фарватер на километр стоит дорого
	var c := Traders.of(t.plan)
	var need := float(t.need)
	var here := G.vec(t.at)
	var skip: Array = t.skip
	var a: Dictionary = G.folk.villages[t.from]
	var best := {}
	var bs := 1e9
	for b: Dictionary in _coast(here, 4):
		if b.id == t.to or b.id in skip or dead(b) or G.folk.war.at_war(a, b):
			continue
		var d := G.flat(b.p).distance_to(G.flat(here))
		var k := d * (0.4 if not _port(b).is_empty() else 1.0) * (2.2 if b.id in t.been else 1.0)
		if d > 110.0 and d < 1500.0 and k < bs:
			bs = k
			best = b
	if best.is_empty() or skip.size() > 5:
		t.skip = []
		t.t = 0.2
		return
	var spot := place(best, float(c.l), float(c.wide), need)
	if spot.is_empty():
		skip.append(best.id)
		return
	if t.get("fresh", false):
		_unload(t, 1.0)
	if not t.spot.get("sea", false) and (t.load as Dictionary).is_empty():
		_reload(t)
	var q := {"b": best.id, "spot": spot, "way": null}
	_plots[int(t.id)] = q
	_survey(q, t.plan, t.spot if t.spot.has("gate") else {"gate": G.arr(here)}, spot)


## Товар с судна на склад порта, пока никто не видит: k - какую часть успели снять.
func _unload(t: Dictionary, k: float) -> void:
	var b: Dictionary = G.folk.villages.get(t.to, {})
	if k >= 1.0:
		t.fresh = false
	if b.is_empty() or t.spot.get("sea", false) or dead(b):
		return
	var stock: Dictionary = b.get_or_add("stock", {})
	for id: String in (t.load as Dictionary).keys():
		var n := roundi(int(t.load[id]) * k)
		if n < 1:
			continue
		stock[id] = int(stock.get(id, 0)) + n
		t.load[id] = int(t.load[id]) - n
		if int(t.load[id]) <= 0:
			t.load.erase(id)


## И обратный груз со склада: половина того, чего там в избытке.
func _reload(t: Dictionary) -> void:
	var stock: Dictionary = G.folk.villages[t.to].get("stock", {})
	var room := clampi(int(float(Traders.of(t.plan).l) * 1.6), 6, 40)
	for id: String in stock.keys():
		var n := mini(int(stock[id]) / 2, room / 3)
		if n > 0 and id != "coin" and (t.load as Dictionary).size() < 4:
			t.load[id] = n
			stock[id] = int(stock[id]) - n


## Судно из-за края снова у края: встаёт в мир на том месте, где оно по часам, с тем же грузом.
func _back() -> void:
	if not _laying.is_empty():
		return
	var me := G.player.global_position
	for t: Dictionary in far:
		var p := G.vec(t.at)
		if t.has("busy") or _plots.has(int(t.id)) or p.distance_to(me) > (Skyline.NEAR if t.has("view") else FILL) or not t.has("view") and not hidden(p) or _deep(p) < float(t.need) * 0.8:
			continue
		var l := float(Traders.of(t.plan).l)
		if _taken(p, l):
			if t.leg == "stay" and not t.spot.get("sea", false):
				# На его место уже кто-то встал: переходит к соседнему причалу.
				var b: Dictionary = G.folk.villages[t.to]
				var spot := place(b, l, float(Traders.of(t.plan).wide), float(t.need))
				if spot.is_empty():
					continue
				t.spot = spot
				t.slot = spot.slot
				t.at = spot.at
				t.yaw = float(spot.yaw)
			continue
		t.busy = true
		_lay(t.plan, str(t.from), Transform3D(Basis(Vector3.UP, float(t.yaw)), _on_water(p, t.plan)), _enter.bind(t), not t.has("view"), func() -> void: t.erase("busy"))
		return


const QUIET := 0.05  # суток пустого моря вокруг игрока - пора кому-нибудь показаться

var _calm := 0.0
var _pass := {}  # проходящее судно, которому прокладывают путь


## Игрок у моря, а вокруг ни паруса: между соседними портами кто-нибудь да ходит. Рейс начинается записью в пути, за краем видимости,
## а к игроку судно подойдёт само.
func _passing() -> void:
	if not _pass.is_empty():
		if _pass.way == null:
			return
		var q := _pass
		_pass = {}
		var line: Array = q.way
		if not line.is_empty():
			q.spot.gate = G.arr(line[-1])
		var me := G.player.global_position
		# Ставим на том месте пути, где судна ещё не видно, но откуда оно скоро пройдёт рядом.
		var at := -1
		var best := 1e9
		var pass_at := -1
		for i in line.size():
			var d := G.flat(line[i]).distance_to(G.flat(me))
			if d < best:
				best = d
				pass_at = i
		if best > 380.0:
			return
		for i in pass_at:
			if (line[i] as Vector3).distance_to(me) > Rim.sight() + 20.0:
				at = i
		if at < 0 or not G.folk.villages.has(q.a.id):
			return
		var t := _trip(q.a, q.b, null, q.plan, q.spot, line[at])
		G.folk.harbor.trips.erase(t)
		t.way = line.slice(at + 1).map(func(p: Vector3) -> Array: return G.arr(p))
		t.leg = "out"
		t.fresh = true
		t.load = {["plank", "cloth", "salt", "rope"][G.rng.randi() % 4]: 10, "stone": 4}
		_remember(t)
		return
	var me := G.player.global_position
	var busy := func(t: Dictionary) -> bool: return (G.vec(t.at) if not is_instance_valid(t.get("ship")) else (t.ship as Vehicle).global_position).distance_to(me) < 700.0
	if G.sky.time - _calm < QUIET:
		return
	_calm = G.sky.time
	if G.sky.hour() < 6.0 or G.sky.hour() > 18.0 or G.sky.wind > 0.86 or not _plots.is_empty() or far.size() > FLEET - 4 or far.any(busy) or G.folk.harbor.trips.any(busy):
		return
	var list := _coast(me, 2).filter(func(b: Dictionary) -> bool: return b.get("born", false) and not dead(b))
	if list.size() < 2:
		return
	list.shuffle()
	var a: Dictionary = list[0]
	var b: Dictionary = list[1]
	if G.folk.war.at_war(a, b) or G.flat(a.p).distance_to(G.flat(b.p)) > 1300.0:
		return
	for plan in Traders.draw(a, 0.0, [20.0, 40.0, 60.0][_rank()]).slice(0, 6):
		var c := Traders.of(plan)
		var from := place(a, float(c.l), float(c.wide), float(c.deep))
		var spot := place(b, float(c.l), float(c.wide), float(c.deep))
		if from.is_empty() or spot.is_empty():
			continue
		var q := {"a": a, "b": b, "plan": plan, "spot": spot, "way": null}
		_pass = q
		_survey(q, plan, from, spot)
		return


var _views := {}  # номер рейса -> Skyline


## Силуэты судов у края видимости. Появляются там, где их уже почти не разобрать, и уходят, когда на их место встало настоящее.
func _horizon(dt: float) -> void:
	var me := G.player.global_position
	var live := {}
	for t: Dictionary in far.duplicate():
		var id := int(t.id)
		var d := G.vec(t.at).distance_to(me)
		if not Traders.has(t.plan) or d > BYE or not t.has("view") and not hidden(G.vec(t.at)):
			t.erase("view")
			continue
		live[id] = true
		if t.leg == "out" and not _plots.has(id):
			_reckon(t)
		t.view = true
		var n: Skyline = Skyline.show_at(t, _views.get(id) if is_instance_valid(_views.get(id)) else null)
		n.follow(G.vec(t.at), float(t.yaw), dt)
		_views[id] = n
	for id: int in _views.keys():
		if not live.has(id):
			if is_instance_valid(_views[id]):
				(_views[id] as Node).queue_free()
			_views.erase(id)


func _enter(s: Vehicle, t: Dictionary) -> void:
	if not t in far:
		s.lost = true
		s.queue_free()
		return
	_reckon(t)  # пока строили, прошло время
	far.erase(t)
	t.erase("busy")
	t.erase("view")
	t.ship = s
	s.folk = str(t.from)
	var p := G.vec(t.at)
	s.global_transform = Transform3D(Basis(Vector3.UP, float(t.yaw)), _on_water(p, t.plan))
	s.reset_physics_interpolation()
	t.line = Traders.line(t.plan)
	t.v = 2.0 if t.leg == "out" else 0.0
	t.laden = true
	G.folk.harbor.trips.append(t)
	if t.leg == "stay" and dead(G.folk.villages[t.to]) and not t.spot.get("sea", false):
		t.leg = "dock"  # порта больше нет: капитан увидит это сам, см. _arrive
	if t.leg == "stay" and t.get("fresh", false) and not t.spot.get("sea", false):
		_unload(t, clampf(1.0 - float(t.t) / STAY, 0.0, 0.85))  # это уже снято
		t.fresh = false
		if not (t.load as Dictionary).is_empty():
			G.folk.harbor._cargo(s, t.load)
			t.deal = 0
			return
	G.folk.harbor._cargo(s, t.load)


## Ход судов по шагам физики: палуба под ногами не дёргается.
var _rocked := -1  # в каком кадре стоящие суда уже качнулись


func drift(dt: float) -> void:
	var first := _rocked != Engine.get_process_frames()
	_rocked = Engine.get_process_frames()
	for t: Dictionary in G.folk.harbor.trips.duplicate():
		if not t.get("tramp", false) or t.get("wreck", false) or not is_instance_valid(t.ship):
			continue
		var s: Vehicle = t.ship
		if not s.has_meta("tramp"):
			continue
		match t.leg:
			"out":
				if not t.get("hold", false) and not t.get("stop", false) and not glide(t, s, dt):
					_moor(t)
			"cast", "dock":
				_slide(t, s, dt)
			_:
				# Корпус тянет за собой сотню узлов, а качка медленная: вблизи хватает раза в кадр, хоть шагов физики в нём и три, а поодаль -
				# каждого четвёртого шага: за это время мачта не сдвинется и на четверть точки.
				var far := s.global_position.distance_to(G.player.global_position)
				if far < 170.0 and (first if far < 40.0 + s._len else (Engine.get_physics_frames() + int(t.id)) % 4 == 0):
					_seat(t, s, s.global_position, s.global_rotation.y, 0.0)


## Поставить корпус на воду с качкой. heel - крен от поворота.
func _seat(t: Dictionary, s: Vehicle, p: Vector3, yaw: float, heel: float) -> void:
	var l := G.world.water_level(p.x, p.z)
	var tm := Time.get_ticks_msec() * 0.001 + float(int(t.id) % 100)
	var k := clampf(G.water.amp, 0.15, 1.6) / (1.0 + s._len * 0.05)
	if s._load_dirty:
		s._weigh()
	if absf(s.mass / float(s.get_meta("stance_kg", s.mass)) - 1.0) > 0.02:
		# Погрузили или разгрузили: сидит по новому весу.
		s.set_meta("stance", s.poise())
		t.line = float(s.get_meta("stance")[0])
		s.remove_meta("stance_kg")
	if not s.has_meta("stance_kg"):
		s.set_meta("stance_kg", s.mass)
	var sea := s.swell(p, yaw)
	var sit: Array = s.get_meta("stance", [0.0, 0.0, 0.0])  # дифферент и крен, с какими оно стоит и само
	if l > -900.0:
		p.y = l + float(t.line) + sea.x
	s.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, sin(tm * 0.53) * 0.004 * k + float(sit[1]) + atan(sea.y)) * Basis(Vector3.BACK, sin(tm * 0.7) * 0.008 * k + heel + float(sit[2]) + atan(sea.z)), p)


static func _pace(s: Vehicle) -> float:
	return 2.2 if s._len < 9.0 else 2.6 if s._len < 18.0 else 2.9


## Идёт по фарватеру дугой, как ходят суда. true - ещё в пути.
func glide(t: Dictionary, s: Vehicle, dt: float) -> bool:
	var way: Array = t.way
	if way.is_empty():
		return false
	var p := s.global_position
	var to := (G.vec(way[0]) - p) * Vector3(1, 0, 1)
	var fw := (-s.global_basis.z * Vector3(1, 0, 1)).normalized()
	var last := way.size() == 1
	if to.length() < maxf(4.0, s._len * (0.35 if last else 0.6)) or to.length() < s._len * 1.1 + 6.0 and fw.dot(to) < 0.0:
		way.pop_front()
		return not way.is_empty()
	var turn := fw.signed_angle_to(to.normalized(), Vector3.UP)
	var slow := clampf(to.length() / (s._len + 14.0), 0.35, 1.0) if last else 1.0
	t.eyes = float(t.get("eyes", 0.0)) - dt
	if float(t.eyes) <= 0.0:
		t.eyes = 0.5
		t.shun = _give_way(t, s, fw)
	var shun: Array = t.get("shun", [0.0, 1.0])
	t.jam = float(t.get("jam", 0.0)) + dt if float(shun[1]) < 1.0 else maxf(0.0, float(t.get("jam", 0.0)) - dt)
	turn = clampf(float(shun[0]) if float(shun[0]) != 0.0 else turn, -1.0, 1.0)
	var rate := clampf(4.2 / s._len, 0.12, 0.4)
	var pace := _pace(s) * slow * float(shun[1])
	if float(t.eyes) == 0.5:
		t.helm = _steer(t, s, turn, rate, pace)
	# Уступая дорогу или срезая поворот, на причал не идут: впереди стена - кладут руль иначе или гасят ход.
	var helm: Array = t.get("helm", [INF, 1.0])
	if float(helm[0]) != INF:
		turn = float(helm[0])
	t.v = move_toward(float(t.v), pace * float(helm[1]) * (1.0 - 0.45 * minf(1.0, absf(turn))), dt * (0.22 if float(shun[1]) >= 1.0 and float(helm[1]) >= 1.0 else 0.8))
	t.r = lerpf(float(t.get("r", 0.0)), turn * rate, minf(1.0, dt * 0.8))
	if float(helm[1]) == 0.0 and _anew(t, s, dt):
		return true
	var yaw := s.global_rotation.y + float(t.r) * dt
	_seat(t, s, p + Vector3(-sin(yaw), 0, -cos(yaw)) * float(t.v) * dt, yaw, -float(t.r) * 0.12)
	# Вода у носа слышна рядом.
	t.wash = float(t.get("wash", 0.0)) - dt
	if float(t.wash) < 0.0 and s.global_position.distance_to(G.player.global_position) < 50.0:
		t.wash = 2.2
		G.snd.any("splash", 3, s.global_position - s.global_basis.z * s._len * 0.45, -15.0)
	return true


var _fences := {}  # номер рейса -> [до какого мига верно, преграды рядом]


## Куда положить руль, чтобы корпус с выносом ближайшие секунды не вошёл в причал и стоящее судно: [руль или INF - как хотели, доля хода].
func _steer(t: Dictionary, s: Vehicle, want: float, rate: float, pace: float) -> Array:
	var id := int(t.id)
	var had: Array = _fences.get(id, [0, []])
	if Time.get_ticks_msec() > int(had[0]) or Time.get_ticks_msec() < int(had[0]) - 20000:
		had = [Time.get_ticks_msec() + 5000, _about([s.global_position], s)[0]]
		_fences[id] = had
	var o := Warp.by_hull(s, str(t.plan))
	var p := s.global_position
	var yaw := s.global_rotation.y
	var far := Warp.reach(o) + 34.0
	var near := (had[1] as Array).filter(func(w: Array) -> bool: return Warp.gap(G.flat(p), w) < far)
	if near.is_empty():
		return [INF, 1.0]
	if Warp.hits(o, p, yaw, near):
		return [0.0, 0.0]  # уже коснулось: стоп, и путь прокладывают заново - сперва от стенки
	var best := [0.0, 0.0]
	var most := 0
	for k: float in [1.0, 0.45, 0.2]:  # на самом малом разворачиваются почти на месте
		for h: float in [want, want * 0.4, 0.0, 1.0, -1.0]:
			var n := _free_for(t, o, near, p, yaw, h, rate, pace * k)
			if n >= AHEAD:
				# Дорога сзади или сбоку, а повернуть туда не дают стенки: дальше от неё не уходят. Чуть проходят вперёд, а не вышло -
				# встают, и новый путь начинается с разворота на месте, см. _anew.
				t.astray = float(t.get("astray", 0.0)) + 0.5 if absf(want) > 0.6 and h * want < 0.5 * want * want else 0.0
				if float(t.astray) > 4.0:
					return [0.0, 0.0]
				return [INF if h == want and k == 1.0 else h, k]
			if n > most:
				most = n
				best = [h, k]
	return best if most >= 6 else [0.0, 0.0]  # с полного хода судно встаёт секунды за четыре


const AHEAD := 9  # на столько секунд вперёд смотрит рулевой


## Сколько секунд судно с таким рулём и ходом ни во что не войдёт.
func _free_for(t: Dictionary, o: Array, near: Array, p: Vector3, yaw: float, turn: float, rate: float, pace: float) -> int:
	var v := float(t.v)
	var w := float(t.get("r", 0.0))
	for i in AHEAD:
		v = move_toward(v, pace * (1.0 - 0.45 * absf(turn)), 0.22 if pace > v else 0.8)
		w = lerpf(w, turn * rate, 0.55)
		yaw += w
		p += Vector3(-sin(yaw), 0, -cos(yaw)) * v
		if Warp.hits(o, p, yaw, near, 0.4) or i % 2 == 1 and _deep(p + Vector3(-sin(yaw), 0, -cos(yaw)) * float(o[0][1])) < float(t.need) * 0.7:
			return i
	return AHEAD


## Упёрлись: путь прокладывают заново с этого места. true - новый путь есть, судно сперва отводят на чистую воду.
func _anew(t: Dictionary, s: Vehicle, dt: float) -> bool:
	var id := int(t.id)
	var q: Dictionary = _leads.get(id, {})
	if q.has("way"):
		if q.way == null:
			return false
		_leads.erase(id)
		if s.global_position.distance_to(q.here) > 0.7 or absf(angle_difference(s.global_rotation.y, float(q.yaw))) > 0.03:
			return false  # пока считали, нашёлся свободный руль, и судно ушло: дорога от прежнего места повела бы сквозь причал
		if (q.way as Array).is_empty():
			t.shut = int(t.get("shut", 0)) + 1
			if int(t.shut) > 4:
				t.erase("shut")
				t.erase("helm")
				_off(t)  # туда не пройти: ищут другой порт
				return true
			return false
		t.erase("shut")
		t.erase("helm")
		t.erase("astray")
		t.way = (q.way as Array).map(func(p: Vector3) -> Array: return G.arr(p))
		t.cast = G.arr(q.ends[0][-1])
		if (q.ends[0] as Array).size() < 2:
			var o := Warp.by_hull(s, str(t.plan))
			var near: Array = (_fences.get(id, [0, []]) as Array)[1]
			t.path = _off_wall(t, s, q.ends[0]) if Warp.open(o, s.global_position, minf(float(t.need), _deep(s.global_position)), near) else _swing(t, s, o, near)
		else:
			t.path = _off_wall(t, s, q.ends[0])
		t.k = 0.0
		t.v = 0.0
		t.r = 0.0
		if not (t.path as Array).is_empty():
			t.leg = "cast"
		return true
	t.idle = float(t.get("idle", 0.0)) + dt
	if float(t.idle) < 2.0 or absf(float(t.v)) > 0.1:
		return false
	t.idle = 0.0
	q = {"way": null, "t": t, "here": s.global_position, "yaw": s.global_rotation.y}
	_leads[id] = q
	_survey(q, str(t.plan), {"at": G.arr(s.global_position), "yaw": s.global_rotation.y, "gate": G.arr(s.global_position), "afloat": true}, t.spot, s)
	return false


## Круга чистой воды рядом нет: ищут место вдоль своего курса, где корпус повернётся на фарватер, никого не задев. Нет и такого -
## трогаются как есть и доворачивают на малом ходу.
func _swing(t: Dictionary, s: Vehicle, o: Array, walls: Array) -> Array:
	var p := s.global_position
	var yaw := s.global_rotation.y
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var side := Vector3(-f.z, 0, f.x)
	var l := float(o[0][1])
	var near := walls.filter(func(w: Array) -> bool: return Warp.gap(G.flat(p), w) < Warp.reach(o) + 40.0)
	# На развороте корма и нос проходят и над отмелью, лишь бы не легли на неё.
	var least := minf(float(t.need), _deep(p)) * 0.5
	var clear := func(at: Vector3, to: float) -> bool: return not Warp.hits(o, at, to, near, 0.3) and _deep(at + Vector3(-sin(to), 0, -cos(to)) * l * 0.8) >= least and _deep(at - Vector3(-sin(to), 0, -cos(to)) * l * 0.8) >= least
	var had: Array = t.cast
	for far: float in [0.0, 4.0, 8.0, 12.0, 18.0, 24.0, 32.0]:
		for d: Vector3 in [f, -f, side, -side, f + side, f - side, side - f, -f - side]:
			var at := p + d * far
			t.cast = G.arr(at)
			var end := _facing(t, s)
			var ok := true
			for i in range(1, ceili(far) + 1):
				ok = ok and clear.call(p + d * far * i / ceilf(far), yaw)
			for i in range(1, 13):
				ok = ok and clear.call(at, lerp_angle(yaw, end, i / 12.0))
			if ok:
				return _off_wall(t, s, [p, at] if far > 0.0 else [p])
			if far == 0.0:
				break
	t.cast = had
	return []


## Впереди чужое судно на ходу или в дрейфе - обходят, сперва вправо, а нет там воды - гасят ход и ждут. Стоящих на якоре и у причала
## минуют дороги порта, их здесь не смотрят. Отдаёт [куда довернуть, доля хода].
func _give_way(t: Dictionary, s: Vehicle, fw: Vector3) -> Array:
	var p := s.global_position
	var near := []
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o == null or o == s or o.lost or o.sunk or o.moored or o.held or o.stowed or not o._wheels.is_empty() or o._len < 3.0 or o.has_meta("tramp") and p.distance_to(o.global_position) > s._len + o._len:
			continue
		var d := (o.global_position - p) * Vector3(1, 0, 1)
		if d.length() < (s._len + o._len) * 0.5 + 26.0 and d.dot(fw) > 0.0:
			near.append([d, o._len * 0.5 + s._wide * 0.5 + 1.5])
	if near.is_empty() or float(t.get("jam", 0.0)) > 60.0:
		return [0.0, 1.0]  # минуту простояли: дальше протискиваются
	var free := func(way: Vector3) -> bool: return near.all(func(q: Array) -> bool:
		var along: float = (q[0] as Vector3).dot(way)
		return along < 0.0 or ((q[0] as Vector3) - way * along).length() > float(q[1]))
	if free.call(fw):
		return [0.0, 1.0]
	for a: float in [-0.35, 0.35, -0.7, 0.7, -1.1, 1.1]:
		var way := fw.rotated(Vector3.UP, a)
		if free.call(way) and [0.6, 1.0, 1.5].all(func(k: float) -> bool: return _deep(p + way * s._len * k) >= float(t.need)):
			return [a, 0.7]
	var gap := INF
	for q: Array in near:
		gap = minf(gap, (q[0] as Vector3).dot(fw) - float(q[1]) - s._len * 0.5)
	return [0.0, clampf((gap - 3.0) / 20.0, 0.0, 0.6)]


## Время прыгнуло (сон, дальний ход): судно проходит свой кусок пути разом.
func _leap(t: Dictionary, s: Vehicle, sec: float) -> void:
	var left := _pace(s) * sec
	var p := s.global_position
	var way: Array = t.way
	var yaw := s.global_rotation.y
	while not way.is_empty() and left > 0.0:
		var to := (G.vec(way[0]) - p) * Vector3(1, 0, 1)
		if to.length() > 0.1:
			yaw = atan2(-to.x, -to.z)
		if to.length() > left:
			p += to.normalized() * left
			break
		left -= to.length()
		p += to
		way.pop_front()
	_seat(t, s, p, yaw, 0.0)
	s.reset_physics_interpolation()
	if way.is_empty():
		_moor(t)


var _leads := {}  # номер рейса -> {path}: как подойти к стенке, считает рабочий поток


## Подтягиваются на канатах: от стенки, на чистую воду и там разворот, а к стенке - в обратном порядке. t.path - места по очереди
## [x, z, курс], t.k - секунды на пути к следующему.
func _slide(t: Dictionary, s: Vehicle, dt: float) -> void:
	if not t.has("path"):
		# Причал тем временем могли занять, а записанный мир помнит только, что судно швартуется: дорогу смотрят заново.
		_seat(t, s, s.global_position, s.global_rotation.y, 0.0)
		_chart(t, s)
		return
	var path: Array = t.path
	if path.size() > 1 and t.get("whisk", false):
		path = path.slice(-1)
		t.path = path
	t.erase("whisk")
	if path.size() > 1:
		var a: Array = path[0]
		var b: Array = path[1]
		var turn := absf(angle_difference(float(a[2]), float(b[2])))
		var long := Vector2(float(a[0]) - float(b[0]), float(a[1]) - float(b[1])).length()
		var dur := maxf(2.0, long / (1.1 if long < 16.0 else 1.6) + turn * 9.0)
		t.eyes = float(t.get("eyes", 0.0)) - dt
		if float(t.eyes) <= 0.0:
			t.eyes = 0.5
			t.halt = _blocked(t, s, a, b, minf(1.0, (float(t.k) + 4.0) / dur))
			t.jam = float(t.get("jam", 0.0)) + 0.5 if t.halt else 0.0
			if float(t.jam) > 40.0 + int(t.id) % 3 * 15.0:
				# Долго не пускают: ищут другую дорогу.
				t.jam = 0.0
				t.erase("path")
				return
		if not t.get("halt", false):
			t.k = minf(dur, float(t.k) + dt)
		var at := _on_path(a, b, float(t.k) / dur)
		_seat(t, s, Vector3(at.x, s.global_position.y, at.y), at.z, 0.0)
		if float(t.k) >= dur:
			path.pop_front()
			t.k = 0.0
		return
	if not path.is_empty():
		_seat(t, s, Vector3(float(path[0][0]), s.global_position.y, float(path[0][1])), float(path[0][2]), 0.0)
	t.erase("path")
	t.erase("halt")
	t.jam = 0.0
	if t.leg == "cast":
		t.leg = "out"
		t.v = 0.0
	else:
		_arrive(t, s)


## [x, z, курс] на доле k пути между двумя местами: трогаются и останавливаются плавно.
static func _on_path(a: Array, b: Array, k: float) -> Vector3:
	k = smoothstep(0.0, 1.0, k)
	return Vector3(lerpf(float(a[0]), float(b[0]), k), lerpf(float(a[1]), float(b[1]), k), lerp_angle(float(a[2]), float(b[2]), k))


## Не вышло ли к дороге чужое судно: ждут, пока пройдёт. С кем уже борт о борт, те не в счёт: от них как раз отходят.
func _blocked(t: Dictionary, s: Vehicle, a: Array, b: Array, k: float) -> bool:
	var o := Warp.by_hull(s, str(t.plan))
	var r := Warp.reach(o)
	var next := _on_path(a, b, k)
	var p := Vector3(next.x, 0, next.y)
	for n: Node in G.game.vehicles.get_children():
		var q := n as Vehicle
		if q == null or q == s or q.lost or q.sunk or q._len < 6.0 or not q._wheels.is_empty() or G.flat(q.global_position).distance_to(Vector2(p.x, p.z)) > r + q._len:
			continue
		var other := Warp.rects(Warp.by_hull(q, str(_trip_of(q).get("plan", ""))), q.global_position, q.global_rotation.y)
		if Warp.hits(o, p, next.z, other) and not Warp.hits(o, s.global_position, s.global_rotation.y, other):
			return true
	return false


static func _place(p: Vector3, yaw: float) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.z, 0.001), snappedf(yaw, 0.0001)]


## От стенки: курсом, каким стояло, до чистой воды и там разворот на фарватер. Пусто - судно уже на месте и смотрит куда надо.
func _off_wall(t: Dictionary, s: Vehicle, lead: Array) -> Array:
	if t.spot.get("sea", false) and lead.size() < 2 and G.flat(lead[0]).distance_to(G.flat(s.global_position)) < 1.0 and s.global_position.distance_to(G.vec(t.cast)) < 1.0 and _facing(t, s) == s.global_rotation.y:
		return []
	var yaw := s.global_rotation.y
	var out := [_place(s.global_position, yaw)]
	for p: Vector3 in lead.slice(1):
		out.append(_place(p, yaw))
	var end := _facing(t, s)
	if absf(angle_difference(yaw, end)) > 0.02:
		out.append(_place(lead[-1], end))
	return out if out.size() > 1 else []


## Курс, которым от чистой воды уходят на фарватер.
static func _facing(t: Dictionary, s: Vehicle) -> float:
	var g := G.vec(t.cast)
	for q: Array in t.way:
		var d := (G.vec(q) - g) * Vector3(1, 0, 1)
		if d.length() > 1.0:
			return atan2(-d.x, -d.z)
	return s.global_rotation.y


## Дорога к стенке или от неё для того, у кого её нет.
func _chart(t: Dictionary, s: Vehicle) -> void:
	var id := int(t.id)
	if not (_leads.get(id, {}) as Dictionary).has("path"):
		if G.sky.time < float(t.get("again", 0.0)):
			return
		t.again = G.sky.time + 6.0 / Sky3D.DAY
		var q := {"path": null, "leg": t.leg}
		_leads[id] = q
		var o := Warp.by_hull(s, str(t.plan))
		var here := s.global_position
		var yaw := s.global_rotation.y
		var need := float(t.need)
		var out: bool = t.leg == "cast"
		var at := here if out else G.vec(t.spot.at)
		var to := yaw if out else float(t.spot.yaw)
		var sea: bool = t.spot.get("sea", false)
		var about := _about([at], s)
		G.ask(q, "path", func() -> Array:
			if sea and not out:
				return [_place(here, yaw), _place(at, yaw)]
			var way := []
			if not out and Warp.open(o, here, need, about[0]):
				way = Warp.lead(o, at, to, need, about[0], about[1], here)
			if way.is_empty():
				way = Warp.lead(o, at, to, need, about[0], about[1])
			if way.is_empty():
				return []
			if out:
				return way.map(func(p: Vector3) -> Array: return _place(p, yaw))
			way.reverse()
			return [_place(here, yaw), _place(way[0], yaw)] + way.map(func(p: Vector3) -> Array: return _place(p, to)))
		return
	var q: Dictionary = _leads[id]
	if q.path == null:
		return
	_leads.erase(id)
	if q.leg != t.leg:
		return
	if (q.path as Array).is_empty():
		# Не подойти: место у стенки загородили. Ищут другое, а нет и его - ждут, а потом уходят в другой порт.
		t.shut = int(t.get("shut", 0)) + 1
		if int(t.shut) > 4:
			t.erase("shut")
			_off(t)
			return
		var b: Dictionary = G.folk.villages[t.to]
		var spot := place(b, float(Traders.of(t.plan).l), float(Traders.of(t.plan).wide), float(t.need)) if t.leg == "dock" and Traders.has(t.plan) and not dead(b) else {}
		if not spot.is_empty():
			t.spot = spot
			t.slot = spot.slot
		return
	t.erase("shut")
	t.path = q.path
	t.k = 0.0
	if t.leg == "cast":
		var end: Array = t.path[-1]
		t.cast = [end[0], s.global_position.y, end[1]]
		t.path.append([end[0], end[1], _facing(t, s)])


func _moor(t: Dictionary) -> void:
	t.leg = "dock"
	t.erase("path")


## Прежде чем нести, корпус осматривают: где в трюме место, где люк, что стоит у бортов. По одному делу за кадр: всё разом - полтора десятка
## миллисекунд, и мир у порта дёргался.
func _look_over(t: Dictionary, s: Vehicle) -> void:
	match int(t.deal):
		0:
			Hold.racks(s)
		1:
			Freight.hatch_of(s)
		2:
			Freight.blocks(s, 1.0)  # и другой борт заодно
		_:
			t.erase("deal")
			_goods(t, s)
			return
	t.deal = int(t.deal) + 1


## Сторговались: весь привезённый товар на берег, а на судно - то, что порт отдаёт, вода и сухари в дорогу.
func _goods(t: Dictionary, s: Vehicle) -> Freight.Order:
	var b: Dictionary = G.folk.villages[t.to]
	t.laden = false
	t.erase("warned")
	if (t.load as Dictionary).is_empty():
		_stock(t, s)
	var up := clampi(roundi(s._len * 0.15), 1, 4)
	var into := G.folk.harbor.pick(b, s, true)
	into.append_array([["bucket_water", up * 2, "x"], ["bread", up * 3, "x"]])
	return G.folk.freight.carry(b, s, G.folk.harbor.unload(t), into, t, mini(12, int(b.coins) / 4) if t.from != t.to else 0)


func _aboard(t: Dictionary, s: Vehicle) -> bool:
	return G.player.deck == s or G.player.global_position.distance_to(s.global_position) < s._len * 0.5 + 9.0


## Встали: торгуют, платят команде, начинают разгрузку. Или видят, что торговать уже не с кем.
func _arrive(t: Dictionary, s: Vehicle) -> void:
	var h := G.folk.harbor
	var a: Dictionary = G.folk.villages[t.from]
	var b: Dictionary = G.folk.villages[t.to]
	var close := s.global_position.distance_to(G.player.global_position)
	G.snd.any("splash", 3, s.global_position, -4.0)
	if t.spot.get("sea", false):
		t.leg = "wait"
		return
	t.hops = int(t.hops) + 1
	(t.been as Array).append(b.id)
	if (t.been as Array).size() > 3:
		(t.been as Array).pop_front()
	var paid := _aboard(t, s)
	var was: bool = t.get("hired", false)
	var rides: bool = t.get("lift", false)
	h._wage(t, s, a)
	h._tell(t)
	if was and paid:
		t.hired = true
	elif rides and paid and G.player.deck == s:
		t.lift = true  # не сошёл: до второго порта терпят
	if paid:
		G.folk.culprit.low.port(t)
	if dead(b):
		_ruins(t, s, b, close < 160.0 or t.get("hired", false))
		return
	news.erase(b.id)
	b.traffic = float(b.get("traffic", 0.0)) + 1.0  # поток судов: см. Fate.press
	t.leg = "stay"
	t.erase("late")
	t.t = G.rng.randf_range(0.75, 1.1) * STAY
	if a.id != b.id:
		h._trade(t, b, a)
	# Молва: где моряки были, там и рассказывают.
	for id: String in t.seen:
		if news.has(id) and G.folk.villages.has(id) and (close < 120.0 or t.get("hired", false)):
			G.say(Lang.t("%s: моряки рассказывают, что %s опустела") % [b.name, G.folk.villages[id].name])
			break
	if t.get("own", false) and a.id == b.id:
		# Вернулись домой: товар на склад, и обычная жизнь у своего причала.
		if not (t.load as Dictionary).is_empty():
			G.folk.freight.carry(a, s, h.unload(t), [], t)
		h.trips.erase(t)
		h._crew_off(t)
		wake(s)
		s.moored = true
		if a.seen and G.folk._live.has(a.id):
			G.say(Lang.t("%s: судно вернулось домой") % a.name, "ok")
		return
	t.deal = 0
	if t.get("hired", false):
		G.say(Lang.t("Стоим здесь около суток. Останешься в команде - пойдём дальше"))
		if t.spot.road:
			G.say(Lang.t("На берег можно сойти шлюпкой"))
	elif b.seen and close < 160.0:
		if str(t.plan).begins_with(Traders.MARK):
			G.say((Lang.t("%s: на рейде %s из деревни %s, груз возят шлюпки") if t.spot.road else Lang.t("%s: у причала %s из деревни %s")) % [b.name, Traders.title(t.plan), a.name], "ok")
		elif KIND.has(t.plan):
			G.say((Lang.t("На рейд встал %s из деревни %s, товар возят шлюпки") if t.spot.road else Lang.t("К причалу пришёл %s из деревни %s")) % [KIND[t.plan], a.name], "ok")
		else:
			G.say(Lang.t("%s: пришло судно с товаром из деревни %s") % [b.name, a.name], "ok")


func _busy(t: Dictionary) -> bool:
	return tenders.any(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Tender).done and is_same((n as Tender).t, t))


## Стоянка: разгрузка, припасы, отход.
func _stay(t: Dictionary, s: Vehicle, _b: Dictionary, gone: float) -> void:
	t.t = float(t.t) - gone
	if t.has("deal"):
		_look_over(t, s)
		if t.has("deal"):
			t.laden = true
			return
	var busy := _busy(t)
	var o := G.folk.freight.of_trip(t)
	t.laden = o == null
	if o and float(t.t) < -0.4 and not t.get("late", false):
		t.late = true
		G.folk.freight.cancel(o)  # заждались: что успели, с тем и уходят
	var hired: bool = t.get("hired", false)
	if hired and float(t.t) < HOUR and not t.has("warned"):
		t.warned = G.sky.time
		G.say(Lang.t("Отходим через час, не опоздай"), "ok")
	if float(t.t) > 0.0 or not t.laden or busy or hired and G.sky.time < float(t.get("warned", 0.0)) + HOUR * 0.95:
		return
	if (G.sky.hour() < 5.5 or G.sky.hour() > 18.5) and not hired or G.sky.wind > 0.86:
		return
	_off(t)


func _off(t: Dictionary) -> void:
	t.leg = "wait"
	t.skip = []


## Куда дальше: ближайший порт по глубине, а нет большого - приморская деревня. Выбирают по тому, что знают.
func _choose(t: Dictionary, s: Vehicle) -> void:
	if not _seek.is_empty():
		return
	var a: Dictionary = G.folk.villages[t.from]
	var need := float(t.need)
	var c := s.global_position
	var skip: Array = t.skip
	if t.get("own", false) and int(t.hops) >= 3 and not a.id in skip:
		var back := place(a, s._len, s._wide, need)
		if not back.is_empty():
			_ask(t, s, a, back)
			return
		skip.append(a.id)
	var best := {}
	var bs := 1e9
	for b: Dictionary in _coast(c, 4):
		if b.id == t.to or b.id in skip or not (t.been as Array).is_empty() and b.id == t.been[-1] or G.folk.war.at_war(a, b):
			continue
		var d := G.flat(b.p).distance_to(G.flat(c))
		if d < 110.0 or d > 1500.0:
			continue
		# На известные развалины сворачивают редко, за лесом и камнем.
		var k := d * (0.4 if not _port(b).is_empty() else 1.0) * (2.2 if b.id in t.been else 1.0) * (3.0 if told(t, b) else 1.0)
		if k < bs:
			bs = k
			best = b
	if best.is_empty() or skip.size() > 7:
		t.skip = []
		t.tries = int(t.tries) + 1
		if int(t.tries) > 1 and t.plan != "" and not t.get("hired", false):
			# Рядом портов нет: уходит в открытое море.
			var o := _open(c, need)
			var way_out: Array = _exits.get(t.to, [0.0, c])
			if float(way_out[0]) >= need and not t.spot.get("sea", false):
				o = way_out[1]  # этот выход промерен
			if o != Vector3.INF:
				_ask(t, s, G.folk.villages[t.to], {"slot": "", "at": G.arr(o), "yaw": s.global_rotation.y, "road": true, "gate": G.arr(o), "sea": true})
				return
		if t.spot.get("sea", false):
			# В море не стоят: немного дрейфуют и ищут порт снова.
			t.leg = "drift"
			t.t = 0.04
			return
		t.leg = "stay"
		t.t = 0.12
		t.laden = true
		if t.get("own", false) and t.to == a.id:
			# Из дома идти некуда: остаётся у причала.
			G.folk.harbor.trips.erase(t)
			G.folk.harbor._crew_off(t)
			wake(s)
			s.moored = true
		return
	var spot := place(best, s._len, s._wide, need)
	if spot.is_empty():
		skip.append(best.id)
		return
	_ask(t, s, best, spot)


func _ask(t: Dictionary, s: Vehicle, b: Dictionary, spot: Dictionary) -> void:
	var q := {"t": t, "s": s, "b": b, "spot": spot, "way": null}
	_seek = q
	# Из моря идут с того места, где застали, а от стоянки сперва отводят корпус.
	var here := {"at": G.arr(s.global_position), "yaw": s.global_rotation.y, "gate": G.arr(s.global_position), "sea": t.spot.get("sea", false)}
	_survey(q, str(t.plan), here, spot, s)


## Путь найден: отдают концы.
func _sail_to(q: Dictionary) -> void:
	var t: Dictionary = q.t
	if not is_instance_valid(q.s) or not t in G.folk.harbor.trips or t.leg != "wait":
		return
	var s: Vehicle = q.s
	var way: Array = q.way
	if way.is_empty():
		(t.skip as Array).append(q.b.id)
		if q.spot.get("sea", false):
			t.leg = "drift" if t.spot.get("sea", false) else "stay"
			t.t = 0.08
		return
	var me := G.player.global_position
	if t.get("hired", false) and not _aboard(t, s):
		t.hired = false
		G.say(Lang.t("Судно ушло без тебя"), "bad")
	var port: Dictionary = G.folk.villages[t.to]
	t.to = q.b.id
	t.spot = q.spot
	t.slot = q.spot.slot
	t.way = way.map(func(p: Vector3) -> Array: return G.arr(p))
	t.spot.gate = G.arr(way[-1])
	t.cast = G.arr(q.ends[0][-1])
	t.path = _off_wall(t, s, q.ends[0])
	t.tries = 0
	t.leg = "cast" if not t.path.is_empty() else "out"
	t.v = 0.0
	t.k = 0.0
	t.erase("warned")
	if t.get("hired", false):
		G.say(Lang.t("Отдать концы! Идём в деревню %s") % q.b.name if not q.spot.get("sea", false) else Lang.t("Отдать концы! Уходим в море"), "ok")
	elif port.seen and me.distance_to(s.global_position) < 130.0 and not q.spot.get("sea", false):
		G.say(Lang.t("%s: судно уходит в деревню %s") % [port.name, q.b.name])
	G.snd.any("creak", 3, s.global_position, -2.0)


# --- развалины вместо города


## Капитан вёл судно в порт, а порта больше нет.
func _ruins(t: Dictionary, s: Vehicle, b: Dictionary, say: bool) -> void:
	var knew := told(t, b)
	if not b.id in t.seen:
		(t.seen as Array).append(b.id)
	if not news.has(b.id):
		news[b.id] = {"t": snappedf(G.sky.time, 0.01), "x": roundf(b.p.x), "z": roundf(b.p.z)}
	var deal := G.folk.freight.of_trip(t)
	if deal:
		G.folk.freight.cancel(deal)  # торговать не с кем: лодки не ждут груза, которого не принесут
	t.leg = "spoil"
	t.t = G.rng.randf_range(0.45, 0.8)
	t.got = 0
	t.over = false
	var at := _site(b)
	t.camp = G.folk.exodus._pitch(at, 1 if s._len < 14.0 else 2)
	t.fire = G.arr(at)
	if say:
		G.say(Lang.t("Капитан: здесь же был город... Одни развалины") if b.get("city", false) or b.get("town", false) else Lang.t("Капитан: здесь же жили люди... Одни развалины") if not knew else Lang.t("Капитан: разберём, что осталось. Дерево и камень пригодятся"), "bad" if not knew else "ok")
		G.say(Lang.t("Команда сходит на берег: лагерь, вода, дичь и разбор брошенных домов"))


## Сухое ровное место под лагерь между берегом и домами.
static func _site(b: Dictionary) -> Vector3:
	var p := Vector3(b.shore[0], 0, b.shore[1])
	for k: float in [0.35, 0.5, 0.22, 0.7]:
		var o := Exodus.shore_near(p.lerp(b.p, k), 24.0)
		if o != Vector3.INF and G.build.structure.near(o + Vector3(0, 1, 0), 5.0).is_empty():
			return o
	return Vector3(b.p.x, G.world.top(b.p.x, b.p.z), b.p.z)


func _spoil(t: Dictionary, s: Vehicle, b: Dictionary, gone: float) -> void:
	t.t = float(t.t) - gone
	var here := G.vec(t.fire).distance_to(G.player.global_position) < WORK + 20.0 or s.global_position.distance_to(G.player.global_position) < WORK
	var day := G.sky.hour() > 6.0 and G.sky.hour() < 19.5
	var busy := _busy(t) or (_parties.get(t.id, []) as Array).any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Wrecker)
	if float(t.t) <= 0.0 or int(t.got) >= SPOIL:
		t.over = true
	if not here or gone * Sky3D.DAY > 2.0:
		t.toil = float(t.get("toil", 0.0)) + gone
		while float(t.toil) > 0.03 and not t.over:
			t.toil = float(t.toil) - 0.03
			var p := _wreck(b, Vector3.INF)
			if p == null:
				t.over = true
				break
			take(p)
			t.got = int(t.got) + 1
	elif day and not busy and not t.over:
		if t.spot.get("road", false):
			if float(t.get("boat", 0.0)) < G.sky.time:
				t.boat = G.sky.time + 0.01
				_lower(t, s, b)
		else:
			_ashore(t, s, b)
	if not t.over or busy or not day and not t.get("hired", false):
		return
	# Свернули лагерь: материал в трюм, курс в следующий известный порт.
	G.folk.harbor._strike(t.camp)
	t.erase("camp")
	_parties.erase(t.id)
	t.load = {"log": 4 + int(t.got) / 2, "stone": 3 + int(t.got) / 2, "meat_smoked": 3}
	G.folk.harbor._cargo(s, t.load)
	t.laden = true
	if t.get("hired", false) or s.global_position.distance_to(G.player.global_position) < 90.0:
		G.say(Lang.t("Лагерь сняли, трюм полон дерева и камня. Идём в другой порт"), "ok")
	_off(t)


## Что снимать дальше: верхняя деталь ближайшего брошенного дома.
func _wreck(b: Dictionary, near: Vector3) -> Build.Piece:
	var best: Build.Piece = null
	var plots: Array = (b.get("plots", []) as Array).duplicate()
	if near != Vector3.INF:
		plots.sort_custom(func(p: Array, q: Array) -> bool: return G.flat(G.vec(p)).distance_to(G.flat(near)) < G.flat(G.vec(q)).distance_to(G.flat(near)))
	for p: Array in plots:
		for id in G.build.structure.near(G.vec(p) + Vector3(0, 1.6, 0), 5.0):
			var q: Build.Piece = G.build.parts.get(id)
			if q == null or q.folk == 0 or q.data.has("busy") or q.data.has("trek") or not q.stuff in ["wood", "stone", "brick", "thatch"] or q.fix != "":
				continue
			if best == null or q.xf.origin.y > best.xf.origin.y:
				best = q
		if best:
			return best
	return null


## Деталь снята: пыль, стук, и дома стало меньше.
static func take(q: Build.Piece) -> void:
	if not G.build.parts.has(q.id):
		return
	if q.xf.origin.distance_to(G.player.global_position) < 70.0:
		Fx.dust(q.xf.origin, 0.9)
		G.snd.at("place_wood2" if q.stuff in ["wood", "thatch"] else "place_stone", q.xf.origin, -5.0)
	G.build.lifting = true
	G.build.remove(q.id)
	G.build.lifting = false


var _parties := {}  # рейс -> люди на берегу


## С причала сходят прямо по трапу: матросы с палубы.
func _ashore(t: Dictionary, s: Vehicle, b: Dictionary) -> void:
	var men := []
	var g := bank(b, s.global_position)
	for q: Variant in G.folk.harbor._men.get(t.id, []):
		if is_instance_valid(q) and (q as Person).brain is Sailor and ((q as Person).brain as Sailor).role == "sail":
			land(q, t, b, null, g, men.size())
			men.append(q)
	_parties[t.id] = men


## Человек сошёл на берег и берётся за развалины.
func land(q: Person, t: Dictionary, b: Dictionary, boat: Tender, at: Vector3, i: int) -> void:
	var w := Wrecker.new()
	w.host = self
	w.t = t
	w.b = b
	w.boat = boat
	w.base = at
	w.i = i
	w.was = q.brain
	q.brain = w
	q.state = "idle"
	q.collision_layer = G.LAYER_BODY
	var s: Vehicle = w.was.get("ship") if boat == null and w.was else null
	if s == null or not Boarding.off(q, s, Boarding.gate(b, s)):
		Boarding.send(q, Boarding.beside(at, i) + Vector3(0, 0.1, 0), null, s, Callable(), boat)


## Все назад: сели в шлюпку или поднялись на борт.
func _party_off(t: Dictionary) -> void:
	for q: Variant in _parties.get(t.id, []):
		if is_instance_valid(q) and (q as Person).brain is Wrecker:
			((q as Person).brain as Wrecker).home(q)
	_parties.erase(t.id)
	if t.has("camp"):
		G.folk.harbor._strike(t.camp)
		t.erase("camp")


# --- торговцы из открытого моря


## Встречный торговец не бродит без цели: он идёт в ближайший порт, где ему хватит воды.
func guide(k: Skipper, plan: String) -> void:
	k.plan = plan
	var need := float(Traders.of(plan).deep) if Traders.has(plan) else 2.0
	var at := k.v.global_position
	var list := _coast(at, 5)
	var far := func(b: Dictionary) -> float: return G.flat(b.p).distance_to(G.flat(at)) * (0.4 if not _port(b).is_empty() else 1.0)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return far.call(a) < far.call(b))
	var tries := []
	for b: Dictionary in list.slice(0, 5):
		var s := place(b, float(Traders.of(plan).l), float(Traders.of(plan).wide), need)
		if not s.is_empty():
			tries.append([b.id, s, G.vec(s.gate)])
	if tries.is_empty():
		return
	var out := k.lane
	G.job(func() -> void:
		for q: Array in tries:
			var way := Harbor.fairway(at, q[2], need)
			if way.size() > 1:
				(func() -> void: out.merge({"to": q[0], "spot": q[1], "way": way})).call_deferred()
				return, true)


## Торговец скрылся из виду или дошёл: дальше это обычный рейс-бродяга.
func adopt(k: Skipper) -> bool:
	if not k.lane.has("way") or not is_instance_valid(k.v) or k.v.sunk or G.folk.harbor.trips.filter(func(t: Dictionary) -> bool: return t.get("tramp", false)).size() > 5:
		return false
	var b: Dictionary = G.folk.villages[k.lane.to]
	var s := k.v
	var p := s.global_position
	s.set_meta("plan", k.plan)
	var t := _trip(_owner(b), b, s, k.plan, k.lane.spot)
	still(s)
	t.line = clampf(p.y - G.world.water_level(p.x, p.z), -3.5, 2.0)
	t.leg = "out"
	t.way = (k.lane.way as Array).map(func(q: Vector3) -> Array: return G.arr(q))
	t.load = k.wares.duplicate()
	if k.robbed:
		t.robbed = true
	G.folk.harbor._cargo(s, t.load)
	return true


# --- команда


## Где у каждого пост и куда он ходит: доли длины судна, корма - плюс.
const POSTS: Array = [[0.36, 0.28, 0.40], [-0.38, -0.30, -0.36], [-0.12, 0.10, -0.24], [0.16, -0.05, 0.04], [0.02, 0.22, -0.18], [-0.20, 0.06, 0.18]]


## Кто на палубе: капитан, вахтенный и матросы.
func crew(t: Dictionary, s: Vehicle, v: Dictionary) -> Array:
	var out := []
	var n := hands_of(s)
	_dolls(t, s, n)
	var benches := _benches(s)
	for i in n:
		var b := Sailor.new()
		b.ship = s
		b.trip = t
		b.i = i
		b.helm = i == 0
		b.role = "cap" if i == 0 else "watch" if i == 1 and n > 2 else "sail"
		var z: Array = POSTS[i]
		for k in 3:
			var x: float = [0.0, 0.22, -0.22][(k + i) % 3] * s._wide * (0.7 if absf(z[k]) > 0.3 else 1.0)
			b.spots.append(_bare(s, x, float(z[k]) * s._len))
		if i == 0:
			for p in s.parts:
				if p.item == "helm":
					b.spots[0] = Mate.on_deck(s, p.xf.origin + Vector3(0, 0, 0.75))  # за штурвалом, а не в нём
		if i < benches.size():
			# В открытой лодке сидят по своим банкам, а встают и ходят только по делу.
			b.seat = benches[i]
			var o: Vector3 = b.seat[0]
			b.spots.assign([_bare(s, o.x * 0.5, o.z - 0.45)])
		b.at = b.spots[0]
		_hire.append([s, func() -> void:  # судно за это время могло уйти из мира: тогда и звать некуда
			if not s.lost and is_same(G.folk.harbor._men.get(t.id), out):
				out.append(Brain.spawn(v, 430 + (int(t.id) + i * 7) % 60, "trader" if i == 0 else "fisher", s.global_transform * b.at, b))
				_dolls(t, s, n)])
	return out


## Сиденья открытой лодки: [место, поворот], первое - у руля. Пусто - у судна палуба.
static func _benches(s: Vehicle) -> Array:
	if s._len > 13.0 or not s.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "thwart"):
		return []
	var all := Rowing.seats(s.parts, Transform3D.IDENTITY)
	if all.size() < 2:
		return []
	var low := Vector3(0, 0.10, 0)
	var h := Rowing.helm(all)
	var out := [[(h[0] as Vector3) - low, float(h[1])]]
	for a: Array in all:
		if out.all(func(q: Array) -> bool: return ((a[0] as Vector3) - low).distance_to(q[0]) > 0.6):
			out.append([(a[0] as Vector3) - low, float(a[2])])
	return out


## Место на палубе, где под ногами доски, а не банка, люк или бухта: иначе капитан малого судна стоял в кормовой скамье по колено.
## Смотрят по списку деталей: у судна, что только что вошло в мир, тела ещё нет, и лучом там пусто везде.
static func _bare(s: Vehicle, x: float, z: float) -> Vector3:
	for dx: float in [0.0, 0.45, -0.45]:
		for dz: float in [0.0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4]:
			var at := Mate.on_deck(s, Vector3(x + dx, 0, z + dz))
			if not s.parts.any(func(p: Build.Piece) -> bool: return _juts(p, at)):
				return at
	# Грузовой люк шире, чем тут отступают: встают у его края, с той стороны, что ближе.
	var mid := Mate.on_deck(s, Vector3(x, 0, z))
	var best := Vector3.INF
	for l: Dictionary in Berth.levels(s):
		for q: Array in l.get("pits", []):
			if x < float(q[0]) - 0.3 or x > float(q[1]) + 0.3 or z < float(q[2]) - 0.3 or z > float(q[3]) + 0.3:
				continue
			for c: Vector2 in [Vector2(float(q[0]) - 0.45, z), Vector2(float(q[1]) + 0.45, z), Vector2(x, float(q[2]) - 0.5), Vector2(x, float(q[3]) + 0.5)]:
				var w := Berth.breadth(l, c.y - 0.2, c.y + 0.2)
				if c.x < float(w[0]) + 0.3 or c.x > float(w[1]) - 0.3:
					continue
				var at := Mate.on_deck(s, Vector3(c.x, 0, c.y))
				if absf(at.y - float(l.y)) < 0.4 and not s.parts.any(func(p: Build.Piece) -> bool: return _juts(p, at)) and (best == Vector3.INF or at.distance_to(mid) < best.distance_to(mid)):
					best = at
	return best if best != Vector3.INF else mid


## Торчит ли деталь над палубой там, где встали бы ноги. at - в осях судна.
static func _juts(p: Build.Piece, at: Vector3) -> bool:
	var form := str(p.data.get("form", ""))
	if p.item == "mast":
		return Berth.spar(p, at, 0.2)
	if not (form in ["thwart", "grate", "coam", "bitts", "capstan", "galley", "mech", "kit"] or p.fix != "" or p.item in ["barrel", "crate", "chest", "bench", "table"]):
		return false
	var o := at - p.xf.origin
	if o.length_squared() > 9.0 or p.xf.origin.y + p.size.y * 0.5 < at.y + 0.08 or p.xf.origin.y - p.size.y * 0.5 > at.y + 1.3:
		return false
	var q := p.xf.basis.inverse() * o
	if form == "thwart" and p.data.has("leg") and absf(q.z) < float(p.data.get("aisle", Rowing.AISLE)) - 0.12:
		return false  # проход между бортовыми банками
	return absf(q.x) < p.size.x * 0.5 + 0.2 and absf(q.z) < p.size.z * 0.5 + 0.2


## Издали команда - простые фигурки на тех же местах.
func _dolls(t: Dictionary, s: Vehicle, n: int) -> void:
	var m := s.get_node_or_null("dolls") as MeshInstance3D
	if m == null:
		var u := Shaped.Soup.new()
		for i in n:
			if s._len < 6.5:
				var seat := Dinghy.post(s, i)
				Skiff.figure(u, seat[0], PI if seat[1] else 0.0, false, i + int(t.id) % 5)
				continue
			var z: float = POSTS[i][0] * s._len
			Skiff.figure(u, Mate.on_deck(s, Vector3([0.0, 0.22, -0.22][i % 3] * s._wide * (0.7 if absf(z) > s._len * 0.3 else 1.0), 0, z)), [0.0, PI, 1.2, -1.4, 0.6, 2.4][i % 6], true, i + int(t.id) % 5)
		m = MeshInstance3D.new()
		m.name = "dolls"
		m.mesh = Shaped.to_mesh(u)
		m.material_override = G.mat("solid")
		Shade.cast(m, false)
		s.add_child(m)
	m.visible = (G.folk.harbor._men.get(t.id, []) as Array).is_empty()


static func hands_of(s: Vehicle) -> int:
	var most := (2 if s._len < 9.0 else 4 if s._len < 14.0 else 5 if s._len < 20.0 else 6) - (2 if _rank() == 0 else 0)
	return clampi(most, 2, [4, 5, 6][_rank()])


## Моряк бродячего судна. На ходу у каждого пост, на стоянке - вахта, работа на палубе и разговоры.
class Sailor extends Harbor.Hand:
	var role := "sail"
	var i := 0
	var spots: Array[Vector3] = []
	var seat: Array = []  # своя банка в открытой лодке: [место, поворот]
	var _sat := 0.0  # насколько уже сел
	var _go := 0
	var _t := 3.0
	var _what := ""
	var _look := 0.0  # куда глядит на стоянке: повернулся и стоит, а не крутится без остановки
	var _stow: Freight.Stower = null  # носит груз между люком и трюмом
	var _seek_t := 0.0  # когда снова посмотреть, нет ли груза на палубе

	func label(q: Person) -> String:
		if trip.get("foe", false):
			return super(q)
		var who: String = {"cap": Lang.t("капитан"), "watch": Lang.t("вахтенный")}.get(role, Lang.t("матрос"))
		var b: Dictionary = G.folk.villages.get(trip.to, {})
		var a: Dictionary = G.folk.villages.get(trip.from, {})
		var s := "%s, %s\n" % [q.pname, who]
		match str(trip.leg):
			"stay", "wait":
				var n := G.folk.freight.left(trip)
				if n != Vector2i.ZERO and not Freight.working():
					# Груз ещё на судне, но сейчас его никто не носит: так и говорим.
					s += Lang.t("Остальной груз повезём с утра") if G.sky.hour() >= Freight.DUSK or G.sky.hour() <= Freight.DAWN else Lang.t("Груз не возим: пережидаем ветер")
				else:
					s += Lang.t("Разгружаемся") if n.x > 0 else Lang.t("Берём воду и еду") if n.y > 0 else Lang.t("Скоро отходим")
			"spoil":
				s += Lang.t("Разбираем развалины, набираем воды и дичи")
			_:
				s += Lang.t("Уходим в море") if trip.spot.get("sea", false) else Lang.t("Идём в деревню %s") % b.get("name", "")
		return s + ("" if role != "cap" else "\n" + Lang.t("Судно из деревни %s") % a.get("name", ""))

	func drive(q: Person, dt: float) -> Array:
		if not is_instance_valid(ship) or ship.lost or trip.get("foe", false) or trip.get("wreck", false):
			return super(q, dt)
		var goal := _to  # когда дел нет, chore забывает дорогу
		if _stow == null and chore(q, dt):
			_go = 0
			return _held(q)
		_to = goal
		var close := q.global_position.distance_to(G.player.global_position) < 14.0
		q.collision_layer = G.LAYER_BODY if close else 0
		var quiet: bool = trip.leg in ["stay", "wait", "spoil"]
		# По времени, а не по номеру кадра: дальних людей считают через несколько кадров, и нужный номер мог не выпасть никогда.
		_seek_t -= dt
		if _stow == null and quiet and role == "sail" and _seek_t <= 0.0:
			_seek_t = 0.4 + 0.07 * i
			var o := G.folk.freight.of_trip(trip)
			if o and o.sea and not G.folk.freight.deck_job(o).is_empty():
				_stow = Freight.Stower.new(o, at)
		if _stow and _sat > 0.0:
			_settle(q, dt, -2.0)  # сперва встаёт
			return _held(q)
		if _stow:
			var on := _stow.step(q, dt)
			at = _stow.at
			task = _stow.task
			tool = ""
			if on:
				return [Vector3.INF, _stow.pace]
			_stow = null
		if not seat.is_empty():
			task = ""
			tool = ""
			if ((spots[0] - at) * Vector3(1, 0, 1)).length() > 0.15:
				_sat = 0.0
				if not go(q, {"at": spots[0], "yaw": 0.0}, dt, 1.1):
					return [Vector3.INF, 1.1 if q.state == "walk" else 0.0]
			at = spots[0]
			_settle(q, dt, 1.6)
			if role == "cap" and not quiet and q.state == "sit":
				task = "helm"
			return _held(q)
		var post := not quiet and role != "sail"
		_t -= dt
		if _t < 0.0 and (_way.is_empty() or _t < -40.0):  # на полдороге, а то и на трапе, не передумывают
			_t = G.rng.randf_range(7.0, 16.0)
			_go = 0 if post else _vacant()
			_look = [0.0, 0.6, -0.7, 1.2, -1.3][G.rng.randi() % 5]
			_what = ["haul", "bail", "saw", "", "lift"][G.rng.randi() % 5] if quiet else ["haul", "haul", ""][G.rng.randi() % 3]
		var to := spots[0] if post else spots[_go]
		var way := (to - at) * Vector3(1, 0, 1)
		tool = ""
		task = ""
		var yaw := ship.global_rotation.y
		if way.length() > 0.15:
			# Переходит по палубе.
			if not go(q, {"at": to, "yaw": 0.0}, dt, 1.1):
				return [Vector3.INF, 1.1 if q.state == "walk" else 0.0]
			_t = maxf(_t, 4.0)  # шёл дольше, чем собирался стоять: не уходит в тот же миг дальше
		at = to
		q.global_position = ship.global_transform * at
		q.velocity = Vector3.ZERO
		q.step_down(dt)
		match role:
			"cap":
				task = "helm" if not quiet else ""
				yaw += 0.0 if not quiet else _look
			"watch":
				yaw += _look
			_:
				task = _what
				yaw += [0.0, 1.57, -1.57][_go % 3]
				if task == "saw" and Items.has("saw_iron"):
					tool = "saw_iron"
		q._yaw = lerp_angle(q._yaw, yaw, 1.0 - exp(-dt * 4.0))
		q.state = "work" if task != "" else "idle"
		return _held(q)

	## Садится на свою банку или встаёт с неё, см. seat.
	func _settle(q: Person, dt: float, sp: float) -> void:
		_sat = clampf(_sat + dt * sp, 0.0, 1.0)
		q.global_position = ship.global_transform * at.lerp(seat[0], smoothstep(0.0, 1.0, _sat))
		q._yaw = lerp_angle(q._yaw, ship.global_rotation.y + float(seat[1]), 1.0 - exp(-dt * 5.0))
		q.velocity = Vector3.ZERO
		q.step_down(dt)
		q.state = "sit" if _sat > 0.45 else "idle"

	## Куда перейти: место, где не стоит и куда не идёт другой. Все заняты - остаётся на своём.
	func _vacant() -> int:
		var k := G.rng.randi() % spots.size()
		for n in spots.size():
			var c := (k + n) % spots.size()
			var free := not Berth._shut(ship, spots[c])  # с тех пор там могли поставить бочку
			for o: Variant in G.folk.harbor._men.get(trip.id, []):
				if is_instance_valid(o) and (o as Person).brain is Sailor and (o as Person).brain != self:
					var b := (o as Person).brain as Sailor
					free = free and spots[c].distance_to(b.spots[b._go]) > 0.8 and spots[c].distance_to(b.at) > 0.8
			if free:
				return c
		return _go


# --- шлюпки


func _lower(t: Dictionary, s: Vehicle, b: Dictionary) -> void:
	var n := 1 if s._len < 16.0 or _rank() == 0 else 2
	for i in n:
		# У лестницы помещаются две шлюпки: остальные ждут на судне.
		var lot := 0
		while tenders.any(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Tender).done and (q as Tender).b.id == b.id and (q as Tender).lot == lot):
			lot += 1
		if lot > 1:
			return
		var o := Tender.new()
		o.lot = lot
		o.host = self
		o.t = t
		o.ship = s
		o.b = b
		o.slot = i
		G.folk.add_child(o)
		o.start()
		tenders.append(o)


## Действия у шлюпки: сойти на берег или вернуться на судно.
func hail(a: Acts) -> void:
	var p := G.player
	for n in tenders:
		if not is_instance_valid(n) or n.done or n.me or p.vehicle:
			continue
		if n._step == "take" and p.deck == n.ship:
			a.list.append(Acts.act(Lang.t("На берег шлюпкой"), "oars", "", 0.0, n.board))
			return
		if n._step in ["unload", "load", "camp"] and p.global_position.distance_to(n.global_position) < 6.5:
			a.list.append(Acts.act(Lang.t("Шлюпкой на судно"), "oars", "", 0.0, n.board))
			return


## Моряк на развалинах: снимает деталь за деталью и носит к шлюпке или трапу, третий ходит за водой и дичью. Ночью у костра.
class Wrecker extends Brain:
	var host: Dockside
	var t: Dictionary
	var b: Dictionary
	var boat: Tender = null
	var base := Vector3.ZERO
	var i := 0
	var was: Brain = null
	var back := false  # зовут назад
	var ready := false  # стоит у шлюпки
	var _piece: Build.Piece = null
	var _have := ""
	var _to := Vector3.INF
	var _t := 1.0
	var _late := 0.0

	func label(q: Person) -> String:
		return "%s, %s\n%s" % [q.pname, Lang.t("матрос"), Lang.t("Набираем воды и дичи в дорогу") if i % 3 == 2 else Lang.t("Дерево и камень брошенных домов пойдут на починку")]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			home(q)
			if was:
				was.hurt(q, who)

	## Вернуться к своему делу на судне или в шлюпке.
	func home(q: Person) -> void:
		if _piece:
			_piece.data.erase("busy")
		q._load.visible = false
		q._get_up()
		q.state = "idle"
		if was:
			was.done = false
		q.brain = was
		if q.dead or was == null:
			return
		if is_instance_valid(boat):
			Boarding.send(q, boat.seat(boat.men.find(q) if q in boat.men else i)[0], boat)
		elif was is Harbor.Hand and is_instance_valid((was as Harbor.Hand).ship):
			var h := was as Harbor.Hand
			var g := Boarding.gate(b, h.ship)
			if g.is_empty():
				Boarding.send(q, h.ship.global_transform * h.at, h.ship, h.ship)
			else:
				Boarding.trek(q, [[null, (g.root as Array).slice(0, 1) + [g.foot], true], [h.ship, [h.ship.global_transform * (g.rail as Vector3), h.ship.global_transform * h.at], false]])

	func _walk(q: Person, to: Vector3, r: float, sp: float, dt: float) -> Array:
		var v := Brain.to(q, to)
		if v.length() < r:
			_late = 0.0
			return []
		_late += dt
		if _late > 30.0:
			_late = 0.0
			if Rim.leap(q.global_position, to):
				q.global_position = to + Vector3(0, 0.5, 0)
				q.reset_physics_interpolation()
		return [v.normalized(), sp]

	func drive(q: Person, dt: float) -> Array:
		task = ""
		tool = ""
		if done or was == null or t.leg != "spoil":
			done = false
			home(q)
			if q.brain:
				q.brain.done = not (is_instance_valid(boat) or t in G.folk.harbor.trips)
			return [Vector3.ZERO, 0.0]
		var h := G.sky.hour()
		if back or t.over:
			if _have != "" or _piece:
				_drop(q)
			var go := _walk(q, base, 2.2, 2.0, dt)
			ready = go.is_empty()
			if ready and boat == null:
				home(q)
			return go if not ready else [Vector3.ZERO, 0.0]
		if h > 20.0 or h < 5.8:
			# Лагерь: поужинали и спят у костра.
			_drop(q)
			var a := i * 2.1 + 0.6
			var seat := G.vec(t.fire) + Vector3(cos(a), 0, sin(a)) * 1.9
			var go := _walk(q, seat, 0.8, 1.5, dt)
			if not go.is_empty():
				return go
			if q.state != "sit":
				q.dine(16.0)
			q.state = "sit"
			var c := Brain.to(q, G.vec(t.fire))
			q._yaw = atan2(-c.x, -c.z)
			return [Vector3.ZERO, 0.0]
		if q.state == "sit":
			q._get_up()
			q.state = "idle"
		if _have != "":
			var go := _walk(q, base, 2.0, 1.4, dt)
			_show(q)
			if not go.is_empty():
				return go
			_t -= dt
			task = "drop"
			if _t < 0.0:
				_have = ""
				q._load.visible = false
				t.got = int(t.got) + 1
				if is_instance_valid(boat):
					boat.shift(1)
				else:
					G.snd.at("place_wood", base, -6.0)
			return [Vector3.ZERO, 0.0]
		if i % 3 == 2:
			return _forage(q, dt)
		if _piece == null or not G.build.parts.has(_piece.id):
			_t -= dt
			if _t < 0.0:
				_t = 2.0
				_piece = host._wreck(b, q.global_position)
				if _piece:
					_piece.data.busy = 1
					_t = 4.5
				elif i == 0:
					t.over = true
			return [Vector3.ZERO, 0.0]
		var at := _piece.xf.origin
		var go := _walk(q, at, 2.1 + _piece.size.x * 0.25, 1.8, dt)
		if not go.is_empty():
			return go
		# Отбивают и снимают.
		_t -= dt
		task = "build"
		tool = "axe_stone"
		var d := Brain.to(q, at)
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 6.0))
		if _t < 0.0:
			_have = "log" if _piece.stuff in ["wood", "thatch"] else "block"
			_piece.data.erase("busy")
			Dockside.take(_piece)
			_piece = null
			_t = 1.0
		return [Vector3.ZERO, 0.0]

	## Вода и дичь: уходит за околицу и возвращается с добычей.
	func _forage(q: Person, dt: float) -> Array:
		if _to == Vector3.INF:
			for k in 6:
				var a := G.rng.randf() * TAU
				var p := G.vec(t.fire) + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(20.0, 34.0)
				if Exodus.land(p.x, p.z):
					_to = p
					_t = 6.0
					break
			return [Vector3.ZERO, 0.0]
		var go := _walk(q, _to, 1.5, 1.7, dt)
		if not go.is_empty():
			return go
		_t -= dt
		task = "lift"
		if _t < 0.0:
			_have = "carcass" if G.rng.randf() < 0.5 else "keg"
			_to = Vector3.INF
			_t = 1.0
		return [Vector3.ZERO, 0.0]

	func _show(q: Person) -> void:
		if q._load.visible:
			return
		if _have == "keg":
			Dockside.bear(q, "keg")
		else:
			q._carry(_have)

	func _drop(q: Person) -> void:
		_have = ""
		_to = Vector3.INF
		if _piece:
			_piece.data.erase("busy")
			_piece = null
		q._load.visible = false


# --- грузчики


## Ноша в руках: бочонок, ящик или тюк.
static func bear(q: Person, box: String) -> void:
	q._load.mesh = Props.mesh(box) if Props.has(box) else G.mesh(box)
	var a: AABB = q._load.mesh.get_aabb() if q._load.mesh else AABB(Vector3.ZERO, Vector3.ONE)
	var k := 0.6
	var c := a.position + a.size * 0.5
	q._load.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3(0, 1.05, -0.26 - a.size.z * k * 0.5) - c * k)
	q._load.visible = true


func _porters(v: Dictionary, d: float) -> void:
	var men: Array = _gangs.get(v.id, [])
	for q: Variant in men.duplicate():
		if not is_instance_valid(q) or not (q as Person).brain is Porter:
			men.erase(q)
	var day := G.sky.hour() > 6.2 and G.sky.hour() < 20.5
	if d > WORK + 40.0 or not day:
		for q: Person in men:
			(q.brain as Porter).off = true
		return
	if d > WORK or men.size() >= [2, 4, 6][_rank()] or _raising(v) or not may_hire():
		return
	# Выходят из-за склада или приходят из города, по одному.
	var at := door(v)
	if at == Vector3.INF:
		return
	var b := Porter.new()
	b.host = self
	b.v = v
	b.i = men.size()
	men.append(Brain.spawn(v, 161 + men.size(), "builder", at, b))
	_gangs[v.id] = men


## Грузчик: портовый, что живёт перевозкой. Носит по заказам (Freight), а без дела ждёт у склада.
class Porter extends Brain:
	var host: Dockside
	var v: Dictionary
	var i := 0
	var off := false  # смена кончилась
	var _t := 0.0
	var _road := {}  # см. Dockside.toward

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("грузчик")] + ("" if q._steps.is_empty() else "\n" + (Lang.t("Ношу груз") if q._load.visible else Lang.t("Иду за грузом")))

	func options(a: Acts, _q: Person) -> bool:
		var s := Freight.ship_at(v)
		if s:
			a.list.append(Acts.act(Lang.t("Торговать с судна"), "@talk", "", 0.0, func() -> void: G.hud.open("deal", [v, s])))
		return false

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			q._drop_steps()
			G.folk.gossip.bad(v, "hit", 15)

	func drive(q: Person, dt: float) -> Array:
		task = ""
		if not q._steps.is_empty():
			var to := q._follow(dt)
			return [to, (1.35 if q._load.visible else 1.8) if to != Vector3.ZERO else 0.0]
		if off:
			# Домой: по улице, и исчезает уже за углом.
			var home: Vector3 = v.get("fire", v.p)
			ghost = true
			if not Brain.seen(q.global_position + Vector3(0, 1, 0)) or Brain.to(q, home).length() < 4.0:
				done = true
			return [Dockside.toward(v, q, home, _road), 1.5]
		_t -= dt
		if _t < 0.0:
			_t = 1.5
			var steps := G.folk.freight.next(v, q)
			if not steps.is_empty():
				q._get_up()
				q.assign(steps)
				return [Vector3.ZERO, 0.0]
		var x := G.arr_xf(v.port.xf).basis.x
		var seat := G.vec(v.port.store) + x * (1.4 + 1.1 * i) * (1.0 if i % 2 else -1.0)
		if Brain.to(q, seat).length() > 0.8:
			return [Dockside.toward(v, q, seat, _road), 1.3]
		q.state = "sit" if i % 2 == 0 else "idle"
		return [Vector3.ZERO, 0.0]


# --- лодки жителей


## Базовая лодка в осях узла, у которого начало на 12 см ниже воды.
static func trim_boat() -> Transform3D:
	return G.once("trim", _trimmed)


static func _trimmed() -> Transform3D:
	var parts: Array = Rowing.base()
	var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	var low := 0.0
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "keel":
			low = (turn * p.xf).origin.y - Shaped.KEEL.x * 0.5
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.12 - Rowing.draft(parts) - low, 0)) * turn


## Где лодкам стоять: у рыбацких мостков, носом к набережной, а в деревне - носом в песок по сторонам от мостков. [место, поворот].
## used - где уже стоят суда: [точка, радиус]. Годится для потока.
static func moorings(v: Dictionary, used: Array) -> Array:
	var out := []
	var free := func(p: Vector3, r: float) -> bool:
		for q: Array in used:
			if absf((q[0] as Vector3).x - p.x) < float(q[1]) + r and Vector2((q[0] as Vector3).x - p.x, (q[0] as Vector3).z - p.z).length() < float(q[1]) + r:
				return false
		return true
	var put := func(p: Vector3, yaw: float) -> void:
		p.y = mirror(p)
		out.append([p, yaw])
		used.append([p, 1.3])
	var p := _port(v)
	if p.is_empty():
		var a := float(v.shore[2])
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var o := Vector3(v.shore[0], 0, v.shore[1])
		var y: Array = v.get("yard", [])
		if not y.is_empty():
			used.append([Vector3(y[0], 0, y[1]), 6.5])
		for i in 5:
			var m := Beach.mooring(o, d, i)
			if m != Vector3.INF:
				used.append([m, 1.0])
		for k: float in [-9.0, -12.2, 17.0, -15.4, 20.5, -18.6, 24.0, -22.0]:
			for r in range(-6, 26):
				var c := o + side * k + d * r
				if _deep(c) > 0.35 and _deep(c + d * 2.8) > 0.5:
					if free.call(c + d * 1.4, 1.3) and same_bank(v, c + d * 1.4):
						put.call(c + d * 1.4, atan2(d.x, d.z))
					break
		return out
	for q: Dictionary in p.berths:
		var f := Vector3(sin(float(q.yaw)), 0, cos(float(q.yaw)))
		for k: float in [-0.4, -0.2, 0.0, 0.2, 0.4]:
			used.append([G.vec(q.at) + f * float(q.l) * k, 3.0])
	var b := beach(v)
	for i in 2:
		used.append([G.vec(b[0]) + Vector3(-sin(float(b[1])), 0, -cos(float(b[1]))) * i * 6.4, 2.4])
	for q: Variant in p.get("stores", [p.store]):
		# Склад стоит на сваях перед своим участком набережной.
		var at := G.vec(q)
		var z := G.arr_xf(p.xf).basis.z
		for o: Array in _quays(p):
			var k := (o[0] as Transform3D).affine_inverse() * at
			if absf(k.z) < 2.0 and absf(k.x) < float(o[1]) * 0.5:
				z = (o[0] as Transform3D).basis.z
		for k: float in [2.0, 5.0, 7.5]:
			used.append([at - z * k, 4.2])
	for q: Dictionary in _piers(p):
		for i in 9:
			used.append([G.vec(q.root).lerp(G.vec(q.tip), i / 8.0), float(q.wide) * 0.5 + 0.1])
	used.append([G.vec(p.crane), 3.0])
	for q: Array in p.get("slips", []):
		if free.call(G.vec(q[0]), 0.4) and _deep(G.vec(q[0])) > 0.4:
			put.call(G.vec(q[0]), float(q[1]) + PI)
	for q: Array in _quays(p):
		var f: Transform3D = q[0]
		var end := float(q[1]) * 0.5 - 1.5
		var x := -end
		while x < end:
			var c := f * Vector3(x, 0, -3.5)
			if _deep(c) > 0.5 and _deep(f * Vector3(x, 0, -6.4)) > 0.6 and free.call(c, 1.2) and free.call(f * Vector3(x, 0, -5.8), 0.8):
				put.call(c, f.basis.get_euler().y + PI)
				x += 1.8
			x += 0.7
		# Где носом не встать, швартуются вдоль стенки.
		x = -end + 1.5
		while x < end - 1.5:
			var c := f * Vector3(x, 0, -1.25)
			if _deep(c) > 0.5 and [-2.0, 0.0, 2.0].all(func(k: float) -> bool: return free.call(f * Vector3(x + k, 0, -1.25), 0.8)):
				put.call(c, f.basis.get_euler().y + PI * 0.5)
				x += 5.0
			x += 1.0
	# По сторонам от набережной лодки носом на берегу.
	var all := _quays(p)
	var tail := signf(((all[0][0] as Transform3D).affine_inverse() * (all[-1][0] as Transform3D).origin).x) if all.size() > 1 else 0.0
	for e: Array in [[all[0], -1.0 if tail == 0.0 else -tail], [all[-1], 1.0 if tail == 0.0 else tail]]:
		var f: Transform3D = e[0][0]
		var way := f.basis * Vector3(0, 0, -1)
		for i in 6:
			var o := f * Vector3(float(e[1]) * (float(e[0][1]) * 0.5 + 3.0 + i * 3.3), 0, 0)
			# Кромку ищут от суши. У изгиба берега вода начинается далеко за набережной: оттуда лодки оказывались в двадцати шагах от
			# берега, и гребцы плыли к ним.
			for r in range(-26, 18):
				var c := o + way * r
				if r == -26 and _deep(c) > 0.35:
					break
				if _deep(c) > 0.35 and _deep(c + way * 2.8) > 0.5:
					if free.call(c + way * 1.4, 1.2):
						put.call(c + way * 1.4, f.basis.get_euler().y + PI)
					break
	# А кому у стенки тесно, те на якоре поодаль.
	for q: Array in all:
		var f: Transform3D = q[0]
		for z: float in [-10.5, -14.0]:
			var x := -float(q[1]) * 0.5 + 3.0 - z * 0.15
			while x < float(q[1]) * 0.5 - 2.0:
				var c := f * Vector3(x, 0, z)
				if _deep(c) > 0.6 and free.call(c, 2.4):
					put.call(c, f.basis.get_euler().y + PI * 0.5 + 0.5 * sin(x * 1.7))
					x += 3.0
				x += 1.5
	# Выходят в море с первых мест: там, куда до лодки идти посуху, а не плыть.
	out = out.filter(func(q: Array) -> bool: return same_bank(v, q[0]))
	var near_ := out.filter(func(q: Array) -> bool: return at_hand(v, q[0]))
	return near_ + out.filter(func(q: Array) -> bool: return not at_hand(v, q[0]))


## Дотянется ли до этой лодки гребец с берега или настила.
static func at_hand(v: Dictionary, at: Vector3) -> bool:
	return G.flat(step_out(v, at)).distance_to(G.flat(at)) < 6.0


## Наш ли это берег: от набережной или деревенского схода сюда доходят посуху или вброд. Река петляет, и линия набережной, если её
## продлить, выходит на другую сторону: там вставали лодки, а груз от них к штабелю грузчики несли вплавь.
static func same_bank(v: Dictionary, at: Vector3) -> bool:
	var land := step_out(v, at)
	var from: Vector3
	if _port(v).is_empty():
		var a := float(v.shore[2])
		from = Vector3(v.shore[0], 0, v.shore[1]) - Vector3(cos(a), 0, sin(a)) * 4.0
	else:
		from = bank(v, land)
	var n := ceili(G.flat(land - from).length() / 1.5)
	var wet := 0
	for i in range(1, n):
		var o := from.lerp(land, float(i) / n)
		wet = wet + 1 if _deep(o) > 0.95 else 0
		if wet > 1:
			return false
	return true


## Суда вокруг порта для разметки: [точка, радиус].
static func hulls_near(c: Vector3) -> Array:
	var out := []
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s and not s.lost and s._len > 3.0 and s.global_position.distance_to(c) < 160.0:
			var n_ := maxi(3, ceili(s._len / maxf(3.0, s._wide)))
			for i in n_:
				out.append([s.global_position + s.global_basis.z * s._len * lerpf(-0.42, 0.42, i / float(n_ - 1)), s._wide * 0.5 + 0.6])
	return out


## Нет ли в воде у этой точки свай, лестниц и глыб.
static func _clear(p: Vector3, r: float) -> bool:
	for id in G.build.structure.near(p, r):
		var q: Build.Piece = G.build.parts.get(id)
		if q and G.flat(q.xf.origin).distance_to(G.flat(p)) < r + maxf(q.size.x, q.size.z) * 0.3:
			return false
	return true


## Сколько лодок выходит на воду и сколько стоит без дела.
static func boats_of(v: Dictionary) -> Vector2i:
	var n := Vector2i(5, 12) if v.get("city", false) and v.has("port") else Vector2i(3, 6) if v.has("port") else Vector2i(2, 3) if v.get("town", false) else Vector2i(1, 1) if "pier" in v.done and int(v.pop) > 4 else Vector2i.ZERO
	return Vector2i(ceili(n.x * [0.5, 0.75, 1.0][_rank()]), n.y)


## Рыбное место: поглубже, не под носом у судов и не рядом с чужой сетью.
func ground(v: Dictionary, me: Skiff) -> Vector3:
	var p := _port(v)
	var a := float(v.shore[2]) if p.is_empty() else 0.0
	var f := G.arr_xf(p.xf) if not p.is_empty() else Transform3D(Basis(Vector3.UP, atan2(-cos(a), -sin(a))), Vector3(v.shore[0], 0, v.shore[1]))
	for i in 14:
		var o := f * Vector3(G.rng.randf_range(-85.0, 85.0), 0, -G.rng.randf_range(24.0, 110.0))
		var deep := _deep(o)
		if deep < 1.7 or deep > 16.0 or _taken(o, 14.0):
			continue
		if (craft[v.id] as Craft).boats.any(func(q: Variant) -> bool: return is_instance_valid(q) and q != me and q._goal != Vector3.INF and G.flat(q._goal).distance_to(G.flat(o)) < 15.0):
			continue
		o.y = G.world.water_level(o.x, o.z)
		return o
	return Vector3.INF


## Путь лодки знает глубины, но не знает пирсов: их обходит вокруг площадки на конце.
func around(b: Dictionary, way: Array) -> Array:
	var p := _port(b)
	if p.is_empty() or way.size() < 2:
		return way
	var out := [way[0]]
	for i in range(1, way.size()):
		var c: Vector3 = way[i]
		for q: Dictionary in _piers(p):
			var root := G.vec(q.root)
			var tip := G.vec(q.tip)
			var d := (tip - root).normalized()
			var hit: Variant = Geometry2D.segment_intersects_segment(G.flat(out[-1]), G.flat(c), G.flat(root), G.flat(tip + d * 5.0))
			if hit != null:
				var o := tip + d * (17.0 if float(q.wide) > 2.5 else 6.0)
				if _deep(o) > 0.5:
					out.append(Vector3(o.x, c.y, o.z))
		out.append(c)
	return out


## Куда отвернуть, чтобы не задеть судно.
func shun(p: Vector3, but: Variant) -> Vector3:
	var out := Vector3.ZERO
	# Все суда, а не только торговые: судно игрока у причала - тоже преграда.
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s == null or is_same(s, but) or s.lost or s._len < 6.0 or absf(s.global_position.x - p.x) > maxf(32.0, s._len * 0.8) or absf(s.global_position.z - p.z) > maxf(32.0, s._len * 0.8):
			continue
		var q := s.global_transform.affine_inverse() * p
		var k := Vector2(q.x / (s._wide * 0.5 + 2.6), q.z / (s._len * 0.5 + 4.0)).length()
		if k < 1.35:
			out += s.global_basis.x * (1.0 if q.x >= 0.0 else -1.0) * (1.35 - k) * 3.0
			# Упёрлась в борт поперёк - обходит ближним концом, а не толчётся на месте.
			out += s.global_basis.z * (1.0 if q.z >= 0.0 else -1.0) * (1.35 - k) * 1.2
	return out * Vector3(1, 0, 1)


## Судно, чей корпус стоит над этой точкой.
static func hull_at(p: Vector3, gap := 0.0) -> Vehicle:
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s == null or s.lost or s._len < 6.0 or absf(s.global_position.x - p.x) > maxf(32.0, s._len * 0.8) or absf(s.global_position.z - p.z) > maxf(32.0, s._len * 0.8):
			continue
		var q := s.global_transform.affine_inverse() * p
		# К носу и корме корпус сходится: у самых углов прямоугольника вода свободна.
		var k := clampf(absf(q.z) / (s._len * 0.5), 0.0, 1.0)
		if absf(q.x) < s._wide * 0.5 * (1.0 - k * k * k) + gap and absf(q.z) < s._len * 0.5 + gap:
			return s
	return null


## Лодки одного поселения: рабочие с людьми и пустые у причала. Пустая вблизи - настоящая лодка: в неё можно сесть и отвязать.
class Craft:
	const REAL := 8.0
	const DROP := 26.0
	var host: Dockside
	var v: Dictionary
	var d := 0.0
	var boats: Array[Skiff] = []
	var _idle: Array = []
	var _out := {}  # какие места пустуют: номер -> когда лодку увели
	var _real := {}  # номер -> Vehicle
	var _mm: MultiMeshInstance3D = null
	var _mf: MultiMeshInstance3D = null  # они же простой сеткой
	var _ms: MultiMeshInstance3D = null  # их тени
	var _hid := {}  # чьё место пусто
	var lent := {}  # какие возят груз, см. Freight
	var _close := {}  # какие под боком
	var _was := ""
	var _plan := {}  # разметку считает рабочий поток

	func _init(h: Dockside, w: Dictionary, far: float) -> void:
		host = h
		v = w
		d = far
		_mark()

	func _mark() -> void:
		_was = _key()
		var q := {"spots": null}
		_plan = q
		# Рабочему потоку - копия: порт тем временем живёт и меняется.
		var w := {"shore": v.get("shore"), "yard": (v.get("yard", []) as Array).duplicate()}
		if v.has("port"):
			w.port = (v.port as Dictionary).duplicate(true)
		var used := Dockside.hulls_near(G.arr_xf(v.port.xf).origin if v.has("port") else Vector3(v.shore[0], 0, v.shore[1]))
		G.ask(q, "spots", func() -> Array:
			Skiff.warm()
			return Dockside.moorings(w, used), true, true)

	func _key() -> String:
		# Мостки поставили или село стало городом при игроке - лодки у него тоже появятся, а не после того, как он уйдёт и вернётся.
		return "%s%s%s%s%d" % [v.has("port"), v.get("city", false), v.get("town", false), "pier" in v.done, (v.get("port", {}).get("slips", []) as Array).size()]

	func _lay_out() -> void:
		var spots: Array = _plan.spots
		_plan = {}
		var slips: int = (v.get("port", {}).get("slips", []) as Array).size()
		for i in range(spots.size() - 1, -1, -1):
			if i >= slips and not Dockside._clear(spots[i][0], 1.4):
				spots.remove_at(i)
		var n := Dockside.boats_of(v)
		var rnd := RandomNumberGenerator.new()
		rnd.seed = hash(str(v.id) + "boats")
		# Рабочие стоят у мостков, пустые - вразброс по всей набережной.
		for i in mini(n.x, spots.size()):
			var o := Skiff.new()
			o.host = host
			o.v = v
			o.no = i
			o.spot = spots.pop_front()
			o.sail = i % 2 == 1
			G.folk.add_child(o)
			o.start()
			boats.append(o)
		_idle = []
		while _idle.size() < n.y and not spots.is_empty():
			_idle.append(spots.pop_at(rnd.randi() % spots.size()))
		if _idle.is_empty():
			return
		_mm = _row(Squad.boat_mesh(), false)
		_mf = _row(Squad.boat_far(), false)
		_ms = _row(Squad.boat_far(), true)
		_draw()

	func _row(m: ArrayMesh, shade: bool) -> MultiMeshInstance3D:
		var n := G.many()
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.mesh = m
		n.material_override = G.mat("multi")
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		Shade.cast(n, shade, shade)
		G.folk.add_child(n)
		return n

	## Подробной сеткой рисуются только лодки под боком, остальные - простой.
	func _draw() -> void:
		var sets := [[], []]
		for i in _idle.size():
			if not _hid.has(i):
				(sets[0 if _close.has(i) else 1] as Array).append(_pose(i))
		sets.append(sets[0] + sets[1])
		for k in 3:
			var mm: MultiMesh = [_mm, _mf, _ms][k].multimesh
			mm.instance_count = (sets[k] as Array).size()
			for i in mm.instance_count:
				mm.set_instance_transform(i, sets[k][i])

	func _pose(i: int) -> Transform3D:
		var q: Array = _idle[i]
		var p: Vector3 = q[0]
		return Transform3D(Basis(Vector3.UP, float(q[1])), p - Vector3(0, 0.12, 0)) * Transform3D(Basis.IDENTITY, Dockside.trim_boat().origin)

	func _show(i: int, on: bool) -> void:
		if on:
			_hid.erase(i)
		else:
			_hid[i] = true
		_draw()

	func tick() -> void:
		if _was != _key():
			free_all()
			_mark()
		if not _plan.is_empty():
			if _plan.spots != null:
				_lay_out()
			return
		for o in boats:
			o.think()
		if _mm == null or d > 120.0:
			return
		var me := G.player.global_position
		var close := {}
		for i in _idle.size():
			if G.flat(_idle[i][0]).distance_to(G.flat(me)) < (Squad.BOAT + 2.0 if _close.has(i) else Squad.BOAT):
				close[i] = true
		if close.keys() != _close.keys():
			_close = close
			_draw()
		for i in _idle.size():
			var at: Vector3 = _idle[i][0]
			var far := G.flat(at).distance_to(G.flat(me))
			if lent.has(i):
				continue
			if _out.has(i):
				# Увели: через сутки у причала стоит новая.
				if G.sky.time > float(_out[i]) + 1.0 and far > 60.0 and not Dockside._taken(at, 3.0):
					_out.erase(i)
					_show(i, true)
			elif _real.has(i):
				var s: Variant = _real[i]
				if s == null:
					if host._laying.is_empty():
						_real.erase(i)  # не достроили: попробуем ещё раз
					continue
				if not is_instance_valid(s) or (s as Vehicle).lost or G.flat((s as Vehicle).global_position).distance_to(G.flat(at)) > 3.0 or (s as Vehicle).driven:
					_real.erase(i)
					_out[i] = G.sky.time
				elif far > DROP and G.player.deck != s and G.player.vehicle != s:
					(s as Vehicle).lost = true
					(s as Vehicle).queue_free()
					_real.erase(i)
					_show(i, true)
			elif far < REAL + 20.0 and _met(i) != null:
				if _met(i).linear_velocity.length() < 0.4:
					_out[i] = G.sky.time  # на её место встало судно: лодку увели; проходящее мимо её не трогает
					_show(i, false)
			elif far < REAL and host._laying.is_empty():
				var n := i
				_real[i] = null
				host._lay("dinghy", str(v.id), _pose(i), func(s: Vehicle) -> void:
					host.wake(s)
					s.remove_meta("plan")
					s.set_meta("craft", true)
					s.folk = str(v.id)
					s.moored = true
					_real[n] = s
					if _mm:
						_show(n, false))
				return

	## Чей корпус задел бы пустую лодку: смотрим по всей её длине, а не одну середину.
	func _met(i: int) -> Vehicle:
		var f := _pose(i)
		for z: float in [0.0, -2.7, 2.7, -1.4, 1.4]:
			var v := Dockside.hull_at(f * Vector3(0, 0, z), 0.35 if z == 0.0 else 0.8)
			if v:
				return v
		return null


	func free_all() -> void:
		for o in boats:
			if is_instance_valid(o):
				o.done = true
				o.drop()
		boats.clear()
		if _mm:
			_mm.queue_free()
			_mf.queue_free()
			_ms.queue_free()
			_mm = null
		_hid.clear()
		_close.clear()
		for i: int in _real:
			var s: Variant = _real[i]
			if is_instance_valid(s) and G.player.deck != s and G.player.vehicle != s and G.flat((s as Vehicle).global_position).distance_to(G.flat(_idle[i][0])) < 3.0:
				(s as Vehicle).lost = true
				(s as Vehicle).queue_free()
		_real.clear()
		_out.clear()


# --- запись


## Рейс, чьё судно пишут строкой: по чертежу и месту. Чертёж помнит сам рейс, метка "plan" на судне ничего не решает.
static func _by_row(t: Dictionary) -> bool:
	if not t.get("tramp", false) or str(t.plan) == "" or t.get("wreck", false) or not is_instance_valid(t.ship):
		return false
	var s: Vehicle = t.ship
	return not s.lost and s.has_meta("tramp")


## Это судно после загрузки соберут по чертежу, деталями его писать не надо: иначе их станет два. Одних меток мало: рейса может уже
## не быть, и тогда судно не записал бы никто.
func by_plan(s: Vehicle) -> bool:
	if not s.has_meta("tramp"):
		return false
	return is_same(_laying.get("v"), s) or G.folk.harbor.trips.any(func(t: Dictionary) -> bool: return is_same(t.get("ship"), s) and _by_row(t))


func save() -> Dictionary:
	while not _outfit.is_empty():
		_fit_out()  # судно без половины припаса в запись не ложится
	# Суда по чертежам пишем строкой, а не деталями: после загрузки собираем заново на тех же местах.
	return {"news": news, "far": far.map(func(t: Dictionary) -> Dictionary:
		var q := t.duplicate(true)
		q.erase("busy")
		q.erase("view")
		return q), "trips": G.folk.harbor.trips.filter(_by_row).map(func(t: Dictionary) -> Dictionary:
		var q := t.duplicate()
		q.erase("ship")
		q.erase("hold")
		q.erase("dolls")
		q.xf = G.xf_arr((t.ship as Vehicle).global_transform)
		return q.duplicate(true))}


func restore(d: Dictionary) -> void:
	_lost = d.get("trips", [])
	news = d.get("news", {})
	far = d.get("far", [])
	for id: int in _views:
		if is_instance_valid(_views[id]):
			(_views[id] as Node).queue_free()
	_views.clear()
	_plots = {}
	_pass = {}
	tenders.clear()
	craft.clear()
	_hire.clear()
	_gangs.clear()
	_exits.clear()
	_pools.clear()
	_mouths.clear()
	_basins.clear()
	_next.clear()
	_seen_at.clear()
	_parties.clear()
	_seek = {}
	_leads.clear()
	_fences.clear()
	_laying = {}
	_outfit.clear()


## Мир загружен: суда-бродяги на местах. Кого застали за разгрузкой шлюпками, те спустят их снова.
func reunite() -> void:
	for t: Dictionary in _lost:
		if not Traders.has(t.plan):
			push_warning("судна такого вида больше нет: %s" % t.plan)
			continue
		# Рейс судна не бросают: хозяин или порт не нашлись - приписывают к тем, кто есть.
		var by := _coast(G.arr_xf(t.xf).origin, 2) if not G.folk.knows(t.to) and not G.folk.knows(t.from) else []
		if not G.folk.knows(t.to):
			t.to = t.from if G.folk.knows(t.from) else by[0].id if not by.is_empty() else ""
		if not G.folk.knows(t.from):
			t.from = t.to
		if t.to == "":
			push_warning("рейс без порта: %s" % t.plan)
			continue
		var s := Traders.spawn(t.plan, G.arr_xf(t.xf))
		t.erase("xf")
		s.folk = str(t.from)
		s.set_meta("plan", t.plan)
		still(s)
		t.ship = s
		t.line = Traders.line(t.plan)  # в прежних записях - старая осадка
		G.folk.harbor.trips.append(t)
		G.folk.harbor._cargo(s, t.load)
		_outfit.append({"v": s, "part": -1, "todo": []})  # ящики с ядрами и бочки с водой в чертёж не входят
	_lost = []
	for t: Dictionary in G.folk.harbor.trips:
		if t.get("tramp", false) and is_instance_valid(t.ship) and not t.get("wreck", false) and not (t.ship as Vehicle).has_meta("tramp"):
			still(t.ship)
