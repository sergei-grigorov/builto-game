extends RefCounted
## Балконы, перила, дверь, покраска по частям. Буквы: b - суда с галереями, h - руками игрока, p - покраска.

var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bhp"
	var c: Vector3 = await Y._flat(t)
	if only.contains("b"):
		for name: String in ["galleon"]:
			var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.6), c + Vector3(0, 1.0, 0)), 3)
			v.freeze = true
			var L := float(Shipwright.PLANS[name].l)
			var back := v.global_basis * Vector3(0, 0, 1)
			var side := v.global_basis * Vector3(1, 0, 0)
			var stern := v.global_position + back * L * 0.5 + Vector3(0, L * 0.17 + 1.0, 0)
			t.ok(v.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "balcony"), name + ": балконы есть")
			await Y._look(t, stern, back * 7.0 + side * 6.0 + Vector3(0, 1.2, 0), "bl_%s_stern" % name)
			await Y._look(t, stern, back * 2.6 + side * 2.6 + Vector3(0, 1.4, 0), "bl_%s_near" % name)
			await Y._look(t, v.global_position + Vector3(0, L * 0.12, 0), side * L * 0.9 + Vector3(0, L * 0.15, 0), "bl_%s_side" % name)
			var bow := v.global_position - back * L * 0.40 + Vector3(0, L * 0.29, 0)
			await Y._look(t, bow, -back * 10.0 + side * 6.0 + Vector3(0, 3.5, 0), "bl_%s_bow" % name)
			await Y._look(t, bow + Vector3(0, -1.0, 0), -back * 5.0 + side * 2.2 + Vector3(0, 2.4, 0), "bl_%s_beak" % name)
			P.set_physics_process(false)
			v.lost = true
			v.queue_free()
			await t.sec(0.3)
	if not only.contains("h"):
		return
	var v := Shipwright.spawn("ketch", Transform3D(Basis(Vector3.UP, 0.6), c + Vector3(0, 0.8, 0)), 2)
	v.freeze = true
	await t.sec(0.3)
	var keel: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") == "keel":
			keel = p
	var q := v.piece_at(v.shape_owner_get_shape_index(keel.owner_id, 0))
	Yard.touch()
	var s := Yard.ship_of(q)
	t.hold("plank", 60)
	t.give("wedge", 200)
	Yard.place = "out"
	Yard.mode["out"] = (Yard.MODES.out as Array).find("balcony")
	var lv := float(Shipwright.PLANS.ketch.decks[-1])
	var n := 0
	for k in 5:
		Yard.touch()
		s = Yard.ship_of(q)
		var pth := Balcony.path(s, lv)
		var m: PackedFloat32Array = pth.marks
		var first := 0
		for i in m.size():
			if Balcony.at(pth, m[i]).x < float(s.stations[0].x) + 0.1:
				first = i
				break
		var u := (m[first - 3 + k] + m[first - 2 + k]) * 0.5  # от второго пролёта борта к корме
		var at := s.xf * (Balcony.at(pth, u) + Vector3(0, lv + 0.15, 0))
		var o := s.xf.basis * Balcony.out_of(pth, u, 0.1)
		P.set_physics_process(false)
		P.global_position = at + o * 2.2 - Vector3(0, P._eye, 0)
		P.reset_physics_interpolation()
		await t.aim(at)
		if k == 0:
			print("    ", t.names(), " | ", P.acts.label)
			await t.shot("bl_plan")
		if await t.do("Пристроить"):
			n += 1
		else:
			print("    k", k, ": ", t.names(), " | ", P.acts.label, " | ", P.acts._plan_bad)
	var bal: Array = v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "balcony")
	t.ok(n >= 4 and bal.size() == 1, "пристроено пролётов: %d, срослись в одну галерею: %d" % [n, bal.size()])
	if bal.is_empty():
		return
	var skins := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "skin").size()
	var bp: Build.Piece = bal[0]
	var mid := s.xf * Vector3(-7.5, lv + 0.75, 0.6)
	await Y._look(t, mid, s.xf.basis * Vector3(-4.0, 1.4, 4.0), "bl_hand")
	P.set_physics_process(false)
	Balcony.door(Yard.ship_of(q), bp, Vector3(-4.1, lv + 0.75, 1.9))
	await t.sec(0.4)
	var skins2 := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "skin").size()
	bal = v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "balcony")
	t.ok((bal[0].data.doors as Array).size() == 1, "дверь прорублена: досок было %d, стало %d" % [skins, skins2])
	var d0: Dictionary = bal[0].data.doors[0]
	t.ok(d0.has("l") and float(d0.u) - Jamb.WIDE * 0.5 - float(bal[0].data.a) > 0.6 and float(bal[0].data.b) - float(d0.u) - Jamb.WIDE * 0.5 > 0.6, "дверь стоит по борту и не у самых перил")
	await Y._look(t, s.xf * Vector3(-4.1, lv + 1.05, 2.0), s.xf.basis * Vector3(-1.2, 0.8, 3.0), "bl_door")
	P.set_physics_process(false)
	# Встать на балкон и открыть дверь.
	P.global_position = s.xf * Vector3(-7.0, lv + 0.4, 0.9)
	P.reset_physics_interpolation()
	P.set_physics_process(true)
	await t.sec(0.8)
	var y := (s.xf.affine_inverse() * P.global_position).y
	t.ok(absf(y - lv - 0.15) < 0.2, "игрок стоит на балконе: %.2f" % y)
	t.hold("")
	var dd: Dictionary = bal[0].data.doors[0]
	var dt: Transform3D = s.host.global_transform * (bal[0] as Build.Piece).xf
	P.set_physics_process(false)
	P.global_position = dt * (Vector3(dd.p[0], 0.05, dd.p[1]) - Vector3(float(dd.x[1]), 0, -float(dd.x[0])) * -0.55)
	P.reset_physics_interpolation()
	await t.aim(dt * Vector3(dd.p[0], 1.0, dd.p[1]))
	print("    ", t.names(), " | ", P.acts.label)
	t.ok(await t.do("Открыть"), "дверь открывается")
	await t.shot("bl_open")
	# Закрыть галерею окнами.
	t.give("glass", 12)
	t.give("plank", 40)
	Balcony.close_bay(Yard.ship_of(q), v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "balcony")[0], [0, 1, 2], "win")
	Balcony.close_bay(Yard.ship_of(q), v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "balcony")[0], [3], "wall")
	await t.sec(0.3)
	await Y._look(t, mid, s.xf.basis * Vector3(-5.0, 1.8, 3.0), "bl_win")
	P.set_physics_process(false)
	# Покраска одной балясины.
	t.hold("brush")
	var h := P.bag.hand()
	h.c = "b9462f"
	h.x = 40
	var pb: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "balcony")[0]
	var pt := Balcony._pts(pb.data.o)
	P.global_position = s.host.global_transform * pb.xf * (pt[4] * 1.0 + (pt[4] - pt[5]).cross(Vector3.UP).normalized() * -1.6) - Vector3(0, 0.6, 0)
	await t.aim(s.host.global_transform * pb.xf * (pt[4] + Vector3(0, 0.5, 0)))
	print("    ", t.names(), " | ", P.acts.label)
	await t.shot("bl_paint0")
	var nm: String = t.names()
	t.ok(nm.contains("Красить"), "части красятся отдельно")
