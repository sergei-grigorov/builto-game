extends RefCounted
## Готовые суда портов ногами: палуба - дверь - каюта - балкон - ют - трап - трюм, и всё, что должно стоять: комингсы, перила, окна.
## Буквы: k - кеч, b - бриг, f - флейт, g - галеон, i - индиаман.

const KINDS: Dictionary = {"k": "ketch", "b": "brig", "f": "fluyt", "g": "galleon", "i": "indiaman"}
var v: Vehicle
var P: Player


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.42
	P = G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "kbfg"
	var sea: Vector3 = load("res://tests/run_yard.gd").new()._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 14, 24)
	await t.sec(4.0)
	for k in only:
		if KINDS.has(k):
			await one(t, KINDS[k], sea)


## Из осей киля в мир.
func kx(p: Vector3) -> Vector3:
	return v.global_transform * Vector3(p.z, p.y + Shaped.KEEL.x * 0.5, -p.x)


func at() -> Vector3:
	var q := v.global_transform.affine_inverse() * P.global_position
	return Vector3(-q.z, q.y - Shaped.KEEL.x * 0.5, q.x)


func one(t: Node, kind: String, sea: Vector3) -> void:
	var c: Dictionary = Shipwright.PLANS[kind]
	var u := Time.get_ticks_msec()
	Shipwright.parts(kind, 3)
	var u1 := Time.get_ticks_msec()
	v = Shipwright.spawn(kind, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
	print("   ", kind, ": чертёж ", u1 - u, " мс, второе такое же встаёт за ", Time.get_ticks_msec() - u1, " мс, деталей ", v.parts.size())
	v.moored = true
	await t.sec(10.0)
	t.ok(v.global_basis.y.y > 0.97 and v.water < v._room * 0.03, "%s стоит ровно и сухо: %.3f" % [kind, v.global_basis.y.y])
	v.freeze = true
	v.global_transform = Transform3D(Basis.IDENTITY, v.global_position)
	await t.sec(0.5)
	var o := Shipwright._order(c)
	var rooms := Draft.rooms(o, float(c.l), true)
	var main := float(o.decks[-1])
	var form := func(f: String) -> Array: return v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == f)
	# Каждый проём в палубе с комингсом, на людском лестница.
	var coam: Array = form.call("coam")
	var men := coam.filter(func(p: Build.Piece) -> bool: return p.data.crew)
	var ladders := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "ladder" and p.data.get("part", "") == "hatch")
	t.ok(men.size() >= (o.decks as Array).size() and ladders.size() == men.size(), "%s: людских люков с комингсом %d, лестниц %d, всего комингсов %d" % [kind, men.size(), ladders.size(), coam.size()])
	var lv := Berth.levels(v)
	var from := Berth.level_at(v, main + 0.25)
	t.ok(Berth.stairs(v, from, lv[0], Vector3(0.6, main, 0)).size() > 0, "%s: команде есть дорога по лестницам до трюма, настилов %d" % [kind, lv.size()])
	for q: Dictionary in rooms:
		var up := Berth.stairs(v, Berth.level_at(v, float(q.low) + 0.25), Berth.level_at(v, float(q.roof) + 0.25), Vector3(0, float(q.low), 0))
		t.ok(up.size() == 1, "%s: лестница на крышу %s%d" % [kind, q.st, int(q.k)])
		t.ok(form.call("bulk").any(func(p: Build.Piece) -> bool: return p.data.get("door", false) and absf(float(p.data.y0) - float(q.low)) < 0.3 and (float(p.data.x) > 0.0) == (q.st == "fore")), "%s: дверь в %s%d" % [kind, q.st, int(q.k)])
		t.ok(float(q.roof) - float(q.low) - Shaped.THICK > 2.1, "%s: в %s%d над головой %.2f м" % [kind, q.st, int(q.k), float(q.roof) - float(q.low) - Shaped.THICK])
	if not rooms.is_empty():
		t.ok(v.parts.filter(func(p: Build.Piece) -> bool: return p.data.has("pane")).size() >= 4, "%s: окна есть" % kind)
		if c.has("gallery"):
			t.ok(form.call("balcony").any(func(p: Build.Piece) -> bool: return not (p.data.get("doors", []) as Array).is_empty()), "%s: на балкон есть дверь" % kind)
	# Штурвал: рулевой стоит с кормы, перед ним колесо, стойка за колесом.
	for p: Build.Piece in v.parts:
		if p.item == "helm":
			var w := Vector2.ZERO  # колесо и подножие стойки вдоль судна, к корме больше
			var n := Vector2.ZERO
			var pts: PackedVector3Array = G.mesh(p.mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for q in pts:
				var z := (p.xf * Vector3(q.x, 0, q.z)).z
				if q.y > 1.12 or q.y > 0.6 and absf(q.x) > 0.2:
					w.x += z
					n.x += 1.0
				elif q.y < 0.3:
					w.y += z
					n.y += 1.0
			t.ok(w.x / n.x > w.y / n.y + 0.08, "%s: колесо штурвала к рулевому, стойка к носу: %.2f и %.2f" % [kind, w.x / n.x, w.y / n.y])
	# Настежь: дальше идём ногами.
	for p: Build.Piece in v.parts.duplicate():
		var d: Dictionary = p.data
		if d.get("form", "") == "bulk" and d.get("door", false) or d.get("form", "") == "leaf" or d.get("form", "") == "balcony" and not (d.get("doors", []) as Array).is_empty():
			d = d.duplicate(true)
			d.open = true
			d.erase("ajar")
			for g: Dictionary in d.get("doors", []) if d.form == "balcony" else []:
				g.open = true
			Yard.replace(p, v, d)
	Yard.touch()
	await t.sec(1.0)
	for q: Dictionary in rooms:
		var wall: Build.Piece = null
		for p: Build.Piece in v.parts:
			if p.data.get("form", "") == "bulk" and absf(float(p.data.y0) - float(q.low)) < 0.3 and (float(p.data.x) > 0.0) == (q.st == "fore") and p.data.get("door", false):
				wall = p
		if wall == null:
			continue
		var e := 1.0 if q.st == "aft" else -1.0
		var x := float(wall.data.x)
		var z := float(Shaped.doors_of(wall.data)[0])
		var low := float(q.low)
		var name := "%s %s%d" % [kind, q.st, int(q.k)]
		await stand(t, Vector3(x + 0.95 * e, low, z))
		t.ok(await walk(t, Vector3(x - 1.0 * e, low, z)), "%s: в дверь вошёл: %s" % [name, at()])
		for p: Build.Piece in v.parts:
			if p.data.get("form", "") != "balcony" or absf(float(p.data.y) - low) > 0.3 or (p.data.get("doors", []) as Array).is_empty() or q.st == "fore":
				continue
			for g: Dictionary in p.data.doors:
				var o_ := v.global_transform * p.xf
				var sill := o_ * Vector3(g.p[0], 0, g.p[1])
				var n := (o_.basis * Vector3(g.x[1], 0, -float(g.x[0]))).normalized()
				await stand_at(t, sill - n * 1.0 + Vector3(0, 0.1, 0))
				P.pitch = 0.0
				t.ok(await go(t, sill + n * 0.50), "%s: на балкон вышел: %s" % [name, at()])
				t.ok(await go(t, sill - n * 0.9), "%s: с балкона вернулся: %s" % [name, at()])
		await stand(t, Vector3(x - 1.0 * e, low, z))
		t.ok(await walk(t, Vector3(x + 0.95 * e, low, z)), "%s: из двери вышел: %s" % [name, at()])
		for p: Build.Piece in v.parts:
			if p.item == "ladder" and p.data.get("part", "") == q.st and absf(-p.xf.origin.z - x) < 1.2 and p.xf.origin.y > low and p.xf.origin.y < float(q.roof) + 0.3:
				await stand(t, Vector3(x + 1.55 * e, low, p.xf.origin.x))
				t.ok(await climb(t, Vector3(x - 0.9 * e, float(q.roof), p.xf.origin.x), 0.3), "%s: по лестнице на крышу: %s" % [name, at()])
				break
	# Вниз и обратно по каждому людскому люку.
	for p: Build.Piece in men:
		var x := float(p.data.x)
		var y := float(p.data.y)
		var z := float(p.data.z)
		var half := p.size.x * 0.5
		var e := float(p.data.e)
		await stand(t, Vector3(x + (half + 0.5) * e, y, z))
		var low := 0.0
		for l: Dictionary in lv:
			if float(l.y) - Shaped.KEEL.x * 0.5 < y - 0.6:
				low = maxf(low, float(l.y) - Shaped.KEEL.x * 0.5)
		t.ok(await climb(t, Vector3(x - (half + 0.15) * e, low, z), -0.9), "%s: люк %.1f/%.1f, вниз: %s" % [kind, x, y, at()])
		await stand(t, Vector3(x - (half + 0.2) * e, low, z))
		t.ok(await climb(t, Vector3(x + (half + 0.45) * e, y, z), 0.3), "%s: люк %.1f/%.1f, вверх: %s" % [kind, x, y, at()])
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 14, 24)
	v.lost = true
	v.queue_free()
	await t.sec(1.0)


func stand(t: Node, p: Vector3) -> void:
	await stand_at(t, kx(p) + Vector3(0, 0.08, 0))


func stand_at(t: Node, w: Vector3) -> void:
	P.set_physics_process(false)
	P.stick = Vector2.ZERO
	P.velocity = Vector3.ZERO
	P.global_position = w
	P.reset_physics_interpolation()
	P.set_physics_process(true)
	await t.sec(0.4)


func walk(t: Node, p: Vector3) -> bool:
	return await go(t, kx(p))


## Идти к точке мира ногами: true - дошёл и стоит на той же высоте. Судно на воде ходит, и место на нём - вместе с ним. Время
## считают шагами игры: на занятой машине за те же секунды их проходит меньше.
func go(t: Node, there: Vector3, limit := 6.0, tilt := 0.0) -> bool:
	var spot := v.global_transform.affine_inverse() * there
	var to := there
	var from := Engine.get_physics_frames()
	while Engine.get_physics_frames() - from < limit * Engine.physics_ticks_per_second:
		to = v.global_transform * spot
		var d := to - P.global_position
		if Vector2(d.x, d.z).length() < 0.22 and absf(d.y) < 0.5:
			break
		if Vector2(d.x, d.z).length() > 0.15:
			P.yaw = atan2(-d.x, -d.z)
		P.pitch = tilt
		P.stick = Vector2(0, -0.7)
		P.energy = 100.0
		P.health = 100.0
		await t.get_tree().physics_frame
		stop = _touches()
	P.stick = Vector2.ZERO
	await t.sec(0.25)
	var e := v.global_transform * spot - P.global_position
	return Vector2(e.x, e.z).length() < 0.5 and absf(e.y) < 0.45


## По лестнице, глядя вверх или вниз, до настила.
func climb(t: Node, p: Vector3, tilt: float) -> bool:
	if await go(t, kx(p), 9.0, tilt):
		return true
	var at_ := v.global_transform.affine_inverse() * P.global_position
	var by := []
	for q in v.parts:
		var c := q.xf.affine_inverse() * (at_ + Vector3(0, 0.9, 0))
		var o := Vector3(maxf(0.0, absf(c.x) - q.size.x * 0.5), maxf(0.0, absf(c.y) - q.size.y * 0.5), maxf(0.0, absf(c.z) - q.size.z * 0.5))
		if o.length() < 1.2 and not q.data.get("form", "") in ["skin", "rib", "beam"]:
			by.append("%s %s %s %s в %.2f" % [q.item, q.data.get("form", ""), q.xf.origin.snappedf(0.01), q.size.snappedf(0.01), o.length()])
	print("      не дошёл до %s на %s, лезет %s, пока шёл, касался %s, рядом %s" % [p.snappedf(0.01), (kx(p) - P.global_position).snappedf(0.01), P.climbing, stop, by])
	return false


var stop := []  # чего касался на последнем шаге


## На чём стоит и во что упёрся.
func _touches() -> Array:
	var on := []
	for i in P.get_slide_collision_count():
		var c := P.get_slide_collision(i)
		var s: Variant = c.get_collider()
		var p_: Build.Piece = (s as Vehicle)._owner.get((s as Vehicle).shape_find_owner(c.get_collider_shape_index())) if s is Vehicle else null
		on.append("%s %s, нормаль %s" % [p_.item if p_ else str(s), p_.data.get("form", "") if p_ else "", c.get_normal().snappedf(0.1)])
	return on
