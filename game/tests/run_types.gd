extends RefCounted
## Каталог судов (Kinds): каждый вид закладывается целиком и сходится со своей строкой. Четвёртый параметр: k - по чертежу, все виды
## разом, без воды; m - таблица и разделы; виды через запятую - построить по заказу отряда и спустить на воду.

const OPEN := 12.0  # короче этого судно открытое, в рост под палубой не требуют
const RISE := 2.04  # выше человека с запасом

var T: Node
var Y: RefCounted
var S: RefCounted


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	S = load("res://tests/run_shipyard.gd").new()
	S.Y = Y
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "km"
	if only in ["k", "m", "km"]:
		if only.contains("m"):
			_table()
		if only.contains("k"):
			for i in 60:
				if ShipView._prime():
					break
				await t.get_tree().process_frame
			for k: String in Kinds.LIST:
				_plan(k)
				await t.get_tree().process_frame
		return
	for k: String in only.split(","):
		print("=== ", k)
		await _built(k)


func _table() -> void:
	var groups := Kinds.GROUPS.map(func(g: Array) -> String: return g[0])
	var bad := Kinds.LIST.keys().filter(func(k: String) -> bool: return not Kinds.NAME.has(k) or not Kinds.LIST[k].s in groups)
	T.ok(bad.is_empty() and Kinds.NAME.size() == Kinds.LIST.size(), "видов %d, у каждого имя и раздел: %s" % [Kinds.LIST.size(), bad])
	T.ok(Kinds.LIST.size() >= 40, "видов не меньше сорока")
	T.ok(groups.all(func(g: String) -> bool: return Kinds.of(g).size() >= 2), "разделы не пустые")


static func _masts(s: Yard.Ship) -> int:
	return s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow").size()


static func _wide(s: Yard.Ship) -> float:
	var w := 0.0
	for st in s.stations:
		for i in 40:
			w = maxf(w, Shaped.breadth(st, i * 0.2))
	return w * 2.0


## По чертежу: сошлось ли с таблицей и нет ли того, чему что-то мешает.
func _plan(k: String) -> void:
	var c: Dictionary = Kinds.LIST[k]
	var o := Kinds.order(k)
	var m := ShipView.build(o)
	var s := m.d.s
	var jam := {}
	for st: String in m.d.jam:
		if not (m.d.jam[st] as Array).is_empty():
			jam[st] = m.d.jam[st]
	var why := []
	if not jam.is_empty():
		why.append("мешает %s" % str(jam).left(260))
	if m.guns != Kinds.guns(o):
		why.append("пушек %d вместо %d, %s" % [m.guns, Kinds.guns(o), m.d.limits.keys().filter(func(q: String) -> bool: return q.begins_with("deck")).map(func(q: String) -> Dictionary: return m.d.limits[q])])
	if _masts(s) != (o.masts as Array).size():
		why.append("мачт %d вместо %d" % [_masts(s), (o.masts as Array).size()])
	if absf(s.len() - float(c.get("l", o.l))) > 0.6:
		why.append("длина %.1f вместо %.1f" % [s.len(), float(c.get("l", o.l))])
	if c.has("b") and absf(_wide(s) - float(c.b)) > maxf(0.4, float(c.b) * 0.06):
		why.append("ширина %.1f вместо %.1f" % [_wide(s), float(c.b)])
	var last := float(o.get("floor", 0.0)) if o.get("floor") is float else 0.0
	if float(o.l) >= OPEN:
		for y: float in o.decks:
			if y - last < RISE + 0.25:
				why.append("между настилами %.2f м" % (y - last))
			last = y
	var low := INF
	for p: Build.Piece in s.skins:
		if p.data.form == "port" and not p.data.has("pane"):
			low = minf(low, p.xf.origin.y)
	if low < m.deep + 0.3:
		why.append("порты в %.2f м над водой" % (low - m.deep))
	T.ok(why.is_empty(), "%s: %.1f x %.1f м, мачт %d, пушек %d, осадка %.2f%s" % [k, s.len(), _wide(s), _masts(s), m.guns, m.deep, "" if why.is_empty() else " | " + "; ".join(why)])


## Построить всё заказанное, как это делает отряд, и спустить на воду.
func _built(k: String) -> void:
	var P := G.player
	P.set_physics_process(true)
	var o := Kinds.order(k)
	var c: Vector3 = await Y._flat(T)
	var y := G.folk.squad.yard
	y.s.store = {}
	y.now = true
	y.o = {}
	y.order(float(o.l))
	y.o = o
	y.replan()
	y.at = c
	y.nose = Vector3.RIGHT
	y.s.depot = c + Vector3(0, 0, 9)
	var keel := y.keel_plan()
	y.exec({"op": "add", "st": "keel", "item": "keel", "xf": keel.xf, "size": keel.size, "data": keel.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	var list := Draft.STAGES.filter(func(st: String) -> bool: return not st in o.get("none", []) and not st in ["slip", "keel", "scaf", "inner"])
	for st: String in list:
		y.o.on[st] = true
	var t0 := Time.get_ticks_msec()
	S._instant(y, list)
	var left := {}
	for st: String in list:
		if y.left(st) > 0:
			left[st] = [y.left(st), str(y.jams.get(st, [])).left(160)]
	T.ok(left.is_empty(), "%s: заказ собран весь за %d с, осталось %s" % [k, (Time.get_ticks_msec() - t0) / 1000, left])
	y.now = false
	if y.keel() == null:
		return
	var v: Vehicle = Y.lift(y.keel())
	v.freeze = true
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 14, float(o.l) * 0.5 + 10.0)
	await T.sec(5.0)
	v.global_transform = Transform3D(Basis(Vector3.UP, v.global_rotation.y), sea)
	for p: Build.Piece in v.parts:
		if p.data.get("form", "") == "keel":
			v.global_position.y -= p.xf.origin.y + 1.6
	v.freeze = false
	await T.sec(16.0)
	_check(k, v, o)
	v.lost = true
	v.queue_free()
	y.o = {}
	y.s.mates.clear()
	await T.sec(0.5)


func _check(k: String, v: Vehicle, o: Dictionary) -> void:
	T.ok(v.global_basis.y.y > 0.97 and v._afloat and v.water < maxf(v._room * 0.03, 0.4), "%s: стоит ровно (%.3f) и сухо (%.1f из %.0f)" % [k, v.global_basis.y.y, v.water, v._room])
	var guns := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size()
	T.ok(guns == Kinds.guns(o), "%s: пушек %d из %d" % [k, guns, Kinds.guns(o)])
	var low := INF
	for p in Battery.ports(v):
		var at := v.global_transform * (p.xf * Battery.centre(p))
		low = minf(low, at.y - Yard.BELT - G.water.level(at))
	if low < INF:
		T.ok(low > 0.3, "%s: порты над водой на %.2f м" % [k, low])
	if float(o.l) < OPEN:
		return
	var all := Berth.levels(v)
	var room: Array = load("res://tests/run_indiaman.gd").new()._clear(v)
	T.ok(not room.is_empty() and room.min() > RISE, "%s: в рост под каждой палубой: %s" % [k, room])
	var wide := all.filter(func(l: Dictionary) -> bool: return (l.wide as Dictionary).size() > v._len * 1.6)
	if wide.is_empty():
		T.ok(false, "%s: сплошной палубы нет, настилов %d" % [k, all.size()])
		return
	var main: Dictionary = wide[-1]
	var lost := []
	for l: Dictionary in all:
		if not is_same(l, main) and Berth.stairs(v, main, l, Vector3.ZERO).is_empty():
			lost.append(snappedf(float(l.y), 0.1))
	T.ok(lost.is_empty(), "%s: с верхней палубы трапы ведут на все настилы (%d), без трапа %s" % [k, all.size(), lost])
