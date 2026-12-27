class_name Abode
extends Node3D
## Нутро судна: обжитая палуба и трюм. Большое - постели, столы, лавки, печь, бочка с водой - настоящие детали, их даёт furnish()
## готовому судну и вешает команда (Berth). Мелочь вокруг них (AbodeKit) и товар рейса - здесь: одна сетка на ярус. Лепится она,
## когда заглянули внутрь, и видна только с этого яруса и в люк над ним. Стоящее на полу - твёрдое.

const NEAR := 4.0  # с такого расстояния от борта уже можно увидеть нутро
const HATCH := 5.0  # с такого - ярус под открытым проёмом
const LOT := 36.0  # кг товара на одну коробку, мешок или бочонок
const ROOM := 2.3  # длина кладовой в носу и крюйт-камеры в корме
const EARLY: Array[String] = ["galleon"]  # суда, на которых гамаки ещё не в обычае: спят на настиле
const HEAVY: Array[String] = ["cannon", "keg", "crate", "trunk", "sack", "bale"]  # тяжёлое грузят первым, мягкое последним

var ship: Vehicle
var _tiers: Array = []  # по ярусам: узел со всем, что на нём
var _body: StaticBody3D = null
var _sign := 0
var _busy := false
var _gone := 0.0
var _high := 0.0  # где верхний настил
var _drawn := {}  # гамаки, что уже есть в общей сетке яруса: свои узлы им не нужны
var _state := -1  # что сейчас видно: по биту на ярус


## Есть ли у судна трюм под отдельной палубой: тогда товар рейса лежит там.
static func holds(v: Vehicle) -> bool:
	return v._len > 11.0 and Berth.levels(v).size() > 1


# --- обстановка готового судна


## Печь, бочка с водой, постели, столы и лампы жилой палубы. Места запоминает киль: по ним команда ложится и садится.
static func furnish(out: Array, s: Yard.Ship, c: Dictionary, model := "") -> void:
	if not c.has("floor") or s.len() < 12.0:
		return
	var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	var back := turn.affine_inverse()
	var list := []
	for p: Build.Piece in out:
		var q := Shipwright._piece(p.item, turn * p.xf, p.size, p.data)
		q.fix = Items.get_def(p.item).part.get("fix", "")
		if not Rig.soft(q):
			list.append(q)
	var lv := Berth._levels(list)
	var l := Berth._quarters(lv)
	if l.is_empty():
		return
	var men := int(c.get("men", clampi(roundi((s.len() - 10.0) * 1.15), 4, 44)))
	var hull := Hull.new(s, turn * s.keel.xf)
	# Трюм и жильё на одном настиле (бриг, флейт, кеч): команда живёт в носу за переборкой, остальное - под груз.
	var low: Dictionary = lv[0]
	var shared := is_same(low, l)
	var fore := middle(l)
	var live := [fore.y, false]
	if shared and fore.y - fore.x > 8.0:
		live = _bulkhead(list, l, fore)
	var add := func(item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> void:
		var q := Shipwright._piece(item, xf, size, data)
		q.fix = Items.get_def(item).part.get("fix", "")
		list.append(q)
		out.append(Shipwright._piece(item, back * xf, size, data))
	var y := float(l.y)
	# Очаг у борта ближе к носу, лицом к проходу: на ранних судах кирпичный, на больших поздних - железный. Рядом бочка с водой.
	var busy := blocks(list, l)
	var g := by_side(hull, l, busy, Vector2(Galley.SIZE.z, Galley.SIZE.x), 1.4, maxf(-s.len() * 0.30, fore.x + 1.4), minf(s.len() * 0.12, float(live[0]) - 0.8))
	if not g.is_empty():
		var kind := "galley_iron" if c.has("tiers") else "galley_clay"
		add.call(kind, Transform3D(Basis(Vector3.UP, -PI * 0.5 * float(g.side)), Vector3(g.at.x, y + Galley.SIZE.y * 0.5, g.at.y)), Galley.SIZE, {"form": "galley", "keel": s.rid, "kind": kind, "fuel": 0, "meals": {}})
		busy = blocks(list, l)
		var size: Vector3 = Items.get_def("barrel").part.size
		var b := by_side(hull, l, busy, Vector2(size.x, size.z), size.y, float(g.at.y) + 0.9, minf(s.len() * 0.3, float(live[0]) - 0.5))
		if not b.is_empty():
			add.call("barrel", Transform3D(Basis.IDENTITY, Vector3(b.at.x, y + size.y * 0.5, b.at.y)), size, {"cabin": true})
	var plan := Berth._plan(null, list, lv, men, not model in EARLY, float(live[0]) if shared else 1e9)
	men = mini(men, plan.beds.size())
	var home := {"men": men, "b": [], "t": []}
	if men >= 32:
		home.bags = true  # на больших кораблях сундуков не держат: у каждого мешок
	for q: Dictionary in plan.beds:
		var o: Vector3 = q.xf.origin
		var at := [snappedf(o.x, 0.001), snappedf(o.y, 0.001), snappedf(o.z, 0.001)]
		var data := {"berth": "b%d" % (home.b as Array).size()}
		if q.has("ends"):
			data.ends = q.ends
			at.append_array(q.ends)
		add.call(q.kind, q.xf, Items.get_def(q.kind).part.size, data)
		home.b.append(at)
	var across := Basis(Vector3.UP, PI * 0.5)
	for i in plan.tables.size():
		var t: Dictionary = plan.tables[i]
		var ts: Vector3 = Items.get_def("table").part.size
		var bs: Vector3 = Items.get_def("bench").part.size
		add.call("table", Transform3D(across, t.at + Vector3(0, ts.y * 0.5, 0)), ts, {"berth": "t%d" % i})
		for e: float in [-1.0, 1.0] if t.both else [-float(t.side)]:
			add.call("bench", Transform3D(across, t.at + Vector3(e * 0.64, bs.y * 0.5, 0)), bs, {"berth": "c%d" % i})
		home.t.append([t.at.x, t.at.y, t.at.z, t.side, t.both])
		if i < 2:
			_lamp(add, Vector3(t.at.x, float(l.above) - 0.12, t.at.z))
	if home.b.is_empty():
		return
	if shared:
		if float(live[0]) < fore.y:
			home.live = snappedf(live[0], 0.01)
			home.wall = live[1]
			_lamp(add, Vector3(0.0, float(low.above) - 0.12, lerpf(live[0], fore.y, 0.55)), low)
			if fore.y - float(live[0]) > 7.0:
				home.ends = [-1e9, _rooms(list, low, fore)[1]]
	else:
		var z := middle(low)
		_lamp(add, Vector3(0.0, float(low.above) - 0.12, z.x + (z.y - z.x) * 0.36), low)
		if z.y - z.x > 11.0:
			home.ends = _rooms(list, low, z)
	s.keel.data.home = home


## Где встаёт переборка между жильём в носу и трюмом: [место, есть ли она]. Мимо трапов, люков и мачт.
static func _bulkhead(list: Array, l: Dictionary, z: Vector2) -> Array:
	var want := z.x + clampf((z.y - z.x) * 0.45, 5.2, 8.0)
	var busy := blocks(list.filter(func(p: Build.Piece) -> bool: return p.item in ["ladder", "mast"]), l)
	for k in 9:
		for e: float in [1.0, -1.0]:
			var at := want + k * 0.2 * e
			if free_(busy, Rect2(-1.0, at - 0.12, 2.0, 0.24)):
				return [at, true]
	return [want, false]


## Лампа под палубой. l - ярус: над его проёмами и у их края лампу не вешают, по трапу ходят головой вперёд.
static func _lamp(add: Callable, at: Vector3, l := {}) -> void:
	var from := at.z
	for i in 24:
		at.z = from + ceili(i * 0.5) * 0.25 * (1.0 if i % 2 else -1.0)
		if not (l.get("pits", []) as Array).any(func(e: Array) -> bool: return at.x > float(e[0]) - 0.3 and at.x < float(e[1]) + 0.3 and at.z > float(e[2]) - 1.2 and at.z < float(e[3]) + 1.2) and not (l.get("holes", []) as Array).any(func(e: Array) -> bool: return at.x > float(e[0]) - 0.3 and at.x < float(e[1]) + 0.3 and at.z > float(e[2]) - 1.2 and at.z < float(e[3]) + 1.2):
			break
	var q := Lamps.seat("lamp_cabin", "hang", at, Vector3.FORWARD, 0.10)
	(q[3] as Dictionary).merge({"on": false, "watch": true, "firm": true, "inner": true})
	add.call(q[0], q[1], q[2], q[3])


## Концы настила вдоль судна: [нос, корма].
static func middle(l: Dictionary) -> Vector2:
	var k: Array = l.wide.keys()
	return Vector2(float(k.min()) * 0.25, float(k.max()) * 0.25)


## Где кончается кладовая и начинается крюйт-камера. Трап в этом конце - стены там не ставят.
static func _rooms(list: Array, low: Dictionary, z: Vector2) -> Array:
	var ends := [z.x + ROOM, z.y - ROOM]
	for p: Build.Piece in list:
		var o := p.xf.origin
		if p.item == "ladder" and o.y - p.size.y * 0.5 < float(low.y) + 0.6:
			if o.z < z.x + ROOM + 1.5:
				ends[0] = -1e9
			if o.z > z.y - ROOM - 1.5:
				ends[1] = 1e9
	return [snappedf(ends[0], 0.01), snappedf(ends[1], 0.01)]


## Обвод корпуса в осях судна: сколько от середины до внутренней стороны борта на этой высоте.
class Hull extends RefCounted:
	var inv: Transform3D
	var ship: Yard.Ship

	func _init(s: Yard.Ship, keel: Transform3D) -> void:
		inv = keel.affine_inverse()
		ship = Yard.Ship.new()  # своя запись: считают в рабочем потоке
		ship.stations = s.stations.duplicate()

	func side(z: float, y: float) -> float:
		var q := inv * Vector3(0, y, z)
		var i := Yard._segment(ship, q.x)
		var h := q.y - Shaped.KEEL.x * 0.5
		var a := ship.stations[i]
		var b := ship.stations[i + 1]
		return lerpf(Shaped.breadth(a, h), Shaped.breadth(b, h), clampf((q.x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.01), 0.0, 1.0)) - 0.17

	## Самое узкое место борта у вещи: длина вдоль судна и высота от y до y + tall.
	func least(z: float, long: float, y: float, tall: float) -> float:
		var w := 1e9
		for e: float in [-0.5, 0.0, 0.5]:
			for k: float in [0.04, 0.5, 1.0]:
				w = minf(w, side(z + e * long, y + k * tall))
		return w


## Что на ярусе занято: прямоугольники [x, z] с проходами к трапам, дверям и люкам, пушками и их откатом.
static func blocks(list: Array, l: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var y := float(l.y)
	for p: Build.Piece in list:
		var o := p.xf.origin
		var form: String = p.data.get("form", "")
		if p.item == "mast":
			if p.data.get("step", "") != "bow" and absf(p.xf.basis.x.y) > 0.9:
				out.append(Rect2(o.x - 0.35, o.z - 0.35, 0.7, 0.7))
			continue
		var lo := o.y - p.size.y * 0.5
		if p.item == "ladder":
			if lo < y + 0.6 and o.y + p.size.y * 0.5 > y + 0.6:
				out.append(_flat(p.xf, p.size).grow(0.55))
			continue
		if absf(o.y - y - 0.5) > 1.1:
			continue
		if p.item == "cannon":
			var f := Battery.flat(p) if p.data.has("roll") else p.xf
			var a := f * Vector3(0, 0, -1.3)
			var b := f * Vector3(0, 0, 2.1)
			out.append(Rect2(a.x, a.z, 0, 0).expand(Vector2(b.x, b.z)).grow_individual(0.0, 0.62, 0.0, 0.62))
		elif form == "galley" or form == "ballast" and o.y > y or p.fix in ["helm", "table", "bed", "pump", "chest", "barrel", "bench", "chair", "sit", "workbench", "lashed"]:
			out.append(_flat(p.xf, p.size).grow(0.06))
	for q: Array in l.pits:
		out.append(Rect2(q[0], q[2], float(q[1]) - float(q[0]), float(q[3]) - float(q[2])).grow(0.5))
	for z: float in l.walls:
		out.append(Rect2(-20, z - 0.2, 40, 0.4))
		out.append(Rect2(-0.9, z - 1.2, 1.8, 2.4))
	return out


static func _flat(xf: Transform3D, size: Vector3) -> Rect2:
	var x := absf(xf.basis.x.x) * size.x * 0.5 + absf(xf.basis.y.x) * size.y * 0.5 + absf(xf.basis.z.x) * size.z * 0.5
	var z := absf(xf.basis.x.z) * size.x * 0.5 + absf(xf.basis.y.z) * size.y * 0.5 + absf(xf.basis.z.z) * size.z * 0.5
	return Rect2(xf.origin.x - x, xf.origin.z - z, x * 2.0, z * 2.0)


static func free_(busy: Array[Rect2], r: Rect2) -> bool:
	for q in busy:
		if q.intersects(r):
			return false
	return true


## Место вплотную к борту: size - поперёк и вдоль судна, tall - высота. Ищет от z0 к z1. {at, side} или пусто.
static func by_side(hull: Hull, l: Dictionary, busy: Array[Rect2], size: Vector2, tall: float, z0: float, z1: float, sides: Array = [1.0, -1.0], lane := 0.62) -> Dictionary:
	var n := ceili(absf(z1 - z0) / 0.2)
	for i in n + 1:
		var z := lerpf(z0, z1, float(i) / maxi(n, 1))
		if not l.wide.has(floori((z - size.y * 0.5) / 0.25)) or not l.wide.has(floori((z + size.y * 0.5) / 0.25)):
			continue
		var b := Berth.breadth(l, z - size.y * 0.5, z + size.y * 0.5)
		var w := minf(hull.least(z, size.y, float(l.y), tall), minf(-float(b[0]), float(b[1])))
		for e: float in sides:
			var x := w - 0.04 - size.x * 0.5
			if x - size.x * 0.5 >= lane and free_(busy, Rect2(x * e - size.x * 0.5, z - size.y * 0.5, size.x, size.y)):
				return {"at": Vector2(x * e, z), "side": e}
	return {}


# --- что видно


## Раз в четверть секунды: eye - глаза в осях судна.
static func look(v: Vehicle, eye: Vector3) -> void:
	var a := v.abode
	if a and a._idle(eye):
		return
	var lv := Berth.levels(v)
	if lv.size() < 2:
		return
	if a == null:
		a = Abode.new()
		a.ship = v
		a.name = "abode"
		v.abode = a
		v.add_child(a)
	a._look(eye, lv)


## Снаружи и ничего не менялось: дальние суда не стоят ничего.
func _idle(eye: Vector3) -> bool:
	return _tiers.is_empty() and _state == hash([0, ship.rev, ship.parts.size(), 0]) and not _inside(eye)


func _inside(eye: Vector3) -> bool:
	return absf(eye.x) < ship._wide * 0.5 + NEAR and absf(eye.z) < ship._len * 0.5 + NEAR and eye.y > -1.0 and eye.y < _high + 6.0


func _look(eye: Vector3, lv: Array) -> void:
	_high = float(lv[-1].y)
	var in_ := _inside(eye)
	var bits := 0
	if in_:
		var on := 0
		for i in lv.size():
			if float(lv[i].y) < eye.y - 0.1:
				on = i
		bits = 1 << on
		# Вниз и вверх видно только сквозь проёмы поблизости.
		for i in range(on, 0, -1):
			if not _open(lv[i], eye):
				break
			bits |= 1 << (i - 1)
		for i in range(on + 1, lv.size()):
			if not _open(lv[i], eye):
				break
			bits |= 1 << i
		_gone = 0.0
		_fresh(lv)
	else:
		_gone += 0.25
		if _gone > 45.0 and not _tiers.is_empty():
			_clear()
			_sign = 0
	var key := hash([bits, ship.rev, ship.parts.size(), _tiers.size()])
	if key == _state:
		return
	_state = key
	for i in _tiers.size():
		(_tiers[i] as Node3D).visible = bits >> i & 1 == 1
	if _body:
		_body.collision_layer = G.LAYER_BUILD if in_ else 0
	for m: String in ship._mm:
		if m.contains("#"):
			var n: MultiMeshInstance3D = ship._mm[m]
			var at := (ship.boxes[m] as AABB).get_center()
			n.visible = at.y > float(Berth.quarters(ship).get("above", 0.0)) or _seen(lv, bits, at)  # каюты видны и в окна
	for p in ship.parts:
		if p.node and (p.fix == "sling" or p.fix == "lashed"):
			p.node.visible = not _drawn.has(p) and _seen(lv, bits, p.xf.origin)


static func _open(l: Dictionary, eye: Vector3) -> bool:
	return l.pits.any(func(q: Array) -> bool: return Vector2(clampf(eye.x, q[0], q[1]) - eye.x, clampf(eye.z, q[2], q[3]) - eye.z).length() < HATCH)


## Видно ли эту вещь: стоящее под открытым небом видно всегда.
static func _seen(lv: Array, bits: int, at: Vector3) -> bool:
	var k := 0
	for i in lv.size():
		if float(lv[i].y) < at.y + 0.1:
			k = i
	var c := floori(at.z / 0.25)
	var roof := false
	for i in range(k + 1, lv.size()):
		var w: Array = lv[i].wide.get(c, [0.0, 0.0])
		roof = roof or at.x > float(w[0]) and at.x < float(w[1])
	return not roof or bits >> k & 1 == 1


func _clear() -> void:
	for n: Node in _tiers:
		n.queue_free()
	_tiers.clear()
	_drawn.clear()
	if _body:
		_body.queue_free()
		_body = null


## Слепить заново, если на судне что-то переставили, сменился товар или людей стало больше.
func _fresh(lv: Array) -> void:
	if _busy:
		return
	var load: Dictionary = ship.get_meta("load", {})
	var now := hash([ship.rev, ship.parts.size(), load])
	if now == _sign:
		return
	var keel: Build.Piece = null
	for p in ship.parts:
		if p.data.get("form", "") == "keel":
			keel = p
	var s := Yard.ship_of(keel)
	if s == null or s.stations.size() < 2:
		return
	_sign = now
	_busy = true
	# Обставляет рабочий поток: детали, чьи данные он читает, - своими копиями, на судне они живут дальше.
	var list := ship.parts.map(func(p: Build.Piece) -> Build.Piece: return Draft._copy(p, Transform3D.IDENTITY) if p.item == "table" or p.data.get("form", "") == "galley" else p)
	var hull := Hull.new(s, keel.xf)
	var home: Dictionary = (keel.data.get("home", {}) as Dictionary).duplicate(true)
	var q := Berth.quarters(ship)
	var live := list.any(func(p: Build.Piece) -> bool: return p.data.has("berth"))
	var tiers: Array = []
	for i in lv.size():
		var how := ""
		if live:
			how = "mess" if is_same(lv[i], q) else "hold" if i == 0 else "guns" if int(lv[i].guns) > 0 else "orlop" if i == 1 and lv.find(q) > 1 else ""
		tiers.append({"l": lv[i], "s": Shaped.Soup.new(), "box": [], "busy": blocks(list, lv[i]), "how": how, "roof": lv.slice(i + 1).map(func(l: Dictionary) -> Dictionary: return l.wide)})
	var goods := _goods(load, Hold.racks(ship) if not load.is_empty() else [], tiers[0].box)
	var me := get_instance_id()  # делу - номер, а не узел: см. G.rush
	G.job(func() -> void:
		for t: Dictionary in tiers:
			AbodeKit.fill(t, hull, list, home)
		var got := tiers.map(func(t: Dictionary) -> Array: return [Shaped.to_mesh(t.s), t.box, t.get("beds", [])])
		(func() -> void:
			var o := instance_from_id(me) as Abode
			if o != null:
				o._done(got, goods)).call_deferred(), false, ship.global_position)


func _done(got: Array, goods: Dictionary) -> void:
	_busy = false
	_clear()
	_body = StaticBody3D.new()
	_body.collision_layer = 0
	_body.collision_mask = 0
	add_child(_body)
	ship.add_collision_exception_with(_body)
	for i in got.size():
		var n := Node3D.new()
		add_child(n)
		_tiers.append(n)
		for p: Build.Piece in got[i][2]:
			_drawn[p] = true
		if (got[i][0] as ArrayMesh).get_surface_count() > 0:
			var m := MeshInstance3D.new()
			m.mesh = got[i][0]
			m.material_override = G.mat("solid")
			Shade.cast(m, false)
			n.add_child(m)
		for b: Array in got[i][1]:
			var c := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = b[1]
			c.shape = box
			c.position = b[0]
			_body.add_child(c)
	for k: String in goods:
		var m := G.many()
		m.multimesh = MultiMesh.new()
		m.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		m.multimesh.mesh = Beach.mesh(k)
		m.multimesh.instance_count = goods[k].size()
		for j in goods[k].size():
			m.multimesh.set_instance_transform(j, goods[k][j])
		m.material_override = G.mat("multi:built")
		Shade.cast(m, false)
		_tiers[0].add_child(m)
	_state = -1


# --- товар рейса


## Ноши по местам трюма: одинаковое рядом, в столбик, доски и брёвна вдоль борта. {вид: [место]}
static func _goods(load: Dictionary, racks: Array, box: Array) -> Dictionary:
	var out := {}
	var cols := []  # [место у пола, сколько ярусов]
	for q: Dictionary in racks:
		if int(q.row) == 0:
			cols.append([q.at, 1])
	for q: Dictionary in racks:
		for c: Array in cols:
			if int(q.row) > 0 and (c[0] as Vector3).is_equal_approx(q.at):
				c[1] = maxi(c[1], int(q.row) + 1)
	# Плотно, от середины к концам и от борта к проходу: так судно и сидит ровно.
	var mid := 0.0
	for c: Array in cols:
		mid += float(c[0].z) / cols.size()
	cols.sort_custom(func(a: Array, b: Array) -> bool: return absf(a[0].z - mid) - absf(a[0].x) * 0.2 < absf(b[0].z - mid) - absf(b[0].x) * 0.2)
	var lots := {}
	for id: String in load:
		if not Items.has(id) or int(load[id]) <= 0:
			continue
		var n := maxi(1, ceili(Items.weight({"id": id, "n": 1}) * int(load[id]) / LOT))
		for i in mini(n, 60):
			var k := Wares.look(id, i / 6)
			lots[k] = int(lots.get(k, 0)) + 1
	for k: String in ["log", "plank"]:
		var n := int(lots.get(k, 0))
		lots.erase(k)
		while n > 0:
			# Длинному нужны два места подряд вдоль одного борта.
			var a := []
			var b := []
			for p: Array in cols:
				for q: Array in cols:
					if a.is_empty() and absf(p[0].x - q[0].x) < 0.12 and absf(q[0].z - p[0].z - 0.98) < 0.05:
						a = p
						b = q
			if a.is_empty():
				break
			cols.erase(a)
			cols.erase(b)
			var at: Vector3 = (a[0] + b[0]) * 0.5
			var along := Basis(Vector3.UP, PI * 0.5)
			for r in 3:
				for i in 3 if k == "log" else 2:
					if n <= 0:
						break
					n -= 1
					if k == "log":
						_put(out, "log", Transform3D(along * Basis.from_scale(Vector3(1.85, 0.21, 0.21)), at + Vector3((i - 1) * 0.215, (r + 0.5) * 0.20, 0.02 * (r - i))))
						continue
					for j in 4:
						_put(out, "plank", Transform3D(along * Basis.from_scale(Vector3(1.85, 0.05, 0.30)), at + Vector3((i - 0.5) * 0.32, 0.03 + (r * 4 + j) * 0.052, 0.015 * (j % 3 - 1))))
			box.append([at + Vector3(0, 0.3, 0), Vector3(0.66, 0.6, 1.85)])
	for k: String in HEAVY + lots.keys().filter(func(o: String) -> bool: return not o in HEAVY):
		var n := int(lots.get(k, 0))
		if n == 0:
			continue
		var a := Beach.mesh(k).get_aabb()
		var f := minf(1.0, minf(0.94 / maxf(a.size.x, a.size.z), 0.68 / minf(a.size.x, a.size.z)))
		var turn := Basis(Vector3.UP, PI * 0.5) if a.size.x > a.size.z + 0.05 else Basis.IDENTITY
		while n > 0 and not cols.is_empty():
			var c: Array = cols.pop_front()
			if k == "sack":
				# Мешки лежат поперёк, внахлёст, по два в ряд.
				var tall := 0.0
				for r in (int(c[1]) * 2 + 1) * 2:
					if n <= 0:
						break
					n -= 1
					tall = (r / 2 + 1) * 0.30
					var lie := Basis(Vector3.UP, 0.08 * (r % 3 - 1)) * Basis(Vector3.BACK, PI * 0.5 * (1.0 if (r / 2) % 2 else -1.0)) * Basis.from_scale(Vector3(0.62, 0.98, 0.78))
					_put(out, k, Transform3D(lie, c[0] + Vector3(0, (r / 2) * 0.30 + 0.17, (r % 2 - 0.5) * 0.46) - lie * a.get_center()))
				box.append([c[0] + Vector3(0, tall * 0.5, 0), Vector3(0.66, tall, 0.92)])
				continue
			var rows := mini(n, 1 if k == "cannon" else int(c[1]))
			var step := a.size.y * f * 0.99
			n -= rows
			for r in rows:
				var sway := 0.15 * (((absi(roundi(c[0].z * 7.0)) + r * 3) % 5) - 2) if k == "keg" else 0.0
				var b := Basis(Vector3.UP, sway) * turn * Basis.from_scale(Vector3.ONE * f)
				_put(out, k, Transform3D(b, c[0] + Vector3(0, r * step, 0) - b * Vector3(a.get_center().x, a.position.y, a.get_center().z)))
			box.append([c[0] + Vector3(0, rows * step * 0.5, 0), Vector3(0.66, rows * step, 0.92)])
	return out


static func _put(out: Dictionary, k: String, t: Transform3D) -> void:
	(out.get_or_add(k, []) as Array).append(t)
