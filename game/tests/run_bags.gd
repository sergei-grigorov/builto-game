extends RefCounted
## Мешки с песком и двойное сжатие: b - видимая сетка каждой детали заполняет свою коробку, а вылепленное в настоящую величину второй
## раз не сжимают, даже когда его несут; p - мешок в пробоине виден там же, где его тело, и плавучести не даёт. Букве s нужна картинка
## (xvfb): мешок на полу, стопка и мешок россыпью.

const SIZE := Vector3(0.75, 0.34, 0.40)

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.time = 3.45
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bp"
	for c: String in only:
		await call("_" + c)


func _piece(id: String, size: Vector3, data := {}) -> Build.Piece:
	var p := Build.Piece.new()
	p.item = id
	p.xf = Transform3D.IDENTITY
	p.size = size
	p.stuff = Items.get_def(id).part.stuff
	p.mesh = str(Items.get_def(id).part.mesh) + ("0" if Items.get_def(id).part.has("vary") else "")
	p.data = data
	return p


func _b() -> void:
	var seen := 0
	var odd := []  # сетка в метрах, а растянут её ещё раз
	var small := []
	var carried := []
	for id: String in Items.all:
		var d: Dictionary = Items.all[id]
		if not d.has("part"):
			continue
		var p := _piece(id, d.part.size)
		if not G.has_mesh(p.mesh):
			continue
		seen += 1
		var unit := p.mesh.begins_with("p_")
		var look := SitePile.look(id)
		if not unit and not ((look[1] as Transform3D).basis.get_scale() - Vector3.ONE).is_zero_approx():
			carried.append(id)
		if d.part.get("real", false) or id == "rudder":  # руль на судне лепится по корпусу, см. Shaped._rudder
			continue
		if not unit:
			odd.append(id)
		var box := G.build.visual_xf(p) * G.mesh(p.mesh).get_aabb()
		for i in 3:
			var k := box.size[i] / p.size[i]
			if k < 0.5 or k > 1.3:
				small.append("%s: %s вместо %s" % [id, box.size.snapped(Vector3.ONE * 0.01), p.size])
				break
	T.ok(seen > 60, "деталей просмотрено %d" % seen)
	T.ok(odd.is_empty(), "вылепленное в метрах не растягивают: %s" % [odd])
	T.ok(small.is_empty(), "сетки заполняют свои коробки: %s" % [small])
	T.ok(carried.is_empty(), "и в штабеле, и в руках не сжаты: %s" % [carried])
	var bag := _piece("sandbag", SIZE)
	var box := G.build.visual_xf(bag) * G.mesh(bag.mesh).get_aabb()
	T.ok((box.size - SIZE).length() < 0.02 and box.get_center().length() < 0.01, "мешок ровно в своей коробке: %s, середина %s" % [box.size, box.get_center()])
	var loose := G.mesh("sandbag").get_aabb().size
	T.ok((loose - SIZE).length() < 0.02, "и в руках он такой же: %s" % loose)


func _p() -> void:
	var p := _piece("sandbag", SIZE, {"form": "bag", "x": 0.0, "y": 0.0, "z": 0.0})
	var s := Shaped.soup("sandbag", SIZE, p.data)
	var box := AABB(s.v[0], Vector3.ZERO)
	for v in s.v:
		box = box.expand(v)
	T.ok((box.size - SIZE).length() < 0.05, "мешок в пробоине по размеру: %s" % box.size)
	T.ok(s.v.size() / 3 < 700, "граней %d" % (s.v.size() / 3))
	var pts: PackedVector3Array = (Shaped.shapes(p)[0] as ConvexPolygonShape3D).points
	var body := AABB(pts[0], Vector3.ZERO)
	for v in pts:
		body = body.expand(v)
	T.ok(body.get_center().distance_to(box.get_center()) < 0.03 and (body.size - box.size).length() < 0.05, "тело там же, где вид: %s и %s" % [body, box])
	var ship := Vehicle.new()
	ship._soak_in(p, 12.0)
	var lift := 0.0
	for k: Vector3i in ship._cells:
		lift += (ship._cells[k] as Vector4).w
	T.ok(absf(lift) < 1e-6, "плавучести мешок не даёт: %.3f м3" % lift)
	ship.free()


func _s() -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(T)
	G.hud.visible = false
	o.y = G.world.top(o.x, o.z)
	for i in 3:
		G.build.add("sandbag", Transform3D(Basis(Vector3.UP, 0.05 * i), o + Vector3(0, 0.17, i * 0.40 - 0.4)), SIZE, {"nail": true}, true)
	for i in 2:
		G.build.add("sandbag", Transform3D(Basis(Vector3.UP, PI - 0.04 * i), o + Vector3(0.03, 0.51, i * 0.40 - 0.2)), SIZE, {"nail": true}, true)
	G.build.add("sandbag", Transform3D(Basis(Vector3.UP, 0.4), o + Vector3(1.2, 0.17, 0.3)), SIZE, {"nail": true}, true)
	G.loose.spawn({"id": "sandbag", "n": 1}, Transform3D(Basis(Vector3.UP, -0.5), o + Vector3(-1.2, 0.4, 0.5)), Vector3.ZERO)
	await T.sec(3.0)
	await Y._look(T, o + Vector3(0, 0.3, 0), Vector3(0.8, 1.4, 2.4), "bg_heap")
	await Y._look(T, o + Vector3(0, 0.3, 0), Vector3(1.7, 0.9, -1.2), "bg_neck")
	await Y._look(T, o + Vector3(1.2, 0.17, 0.3), Vector3(0.5, 0.9, 1.2), "bg_one")
