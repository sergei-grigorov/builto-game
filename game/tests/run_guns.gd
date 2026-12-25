extends RefCounted
## Пушки: у каждого открытого люка своя, на катках, целая со всех сторон. Залп бьёт из дул, старые суда довооружаются.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var F: RefCounted = load("res://tests/run_fit.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.45
	var P := G.player
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 20)
	await t.sec(5.0)
	for name: String in ["galleon", "indiaman"]:
		var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.4), s + Vector3(0, -1.0, 0)))
		v.moored = true
		await t.sec(5.0)
		var ship: Yard.Ship = F._ship(v)
		var guns := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon")
		var ports := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "port")
		var open := ports.filter(func(p: Build.Piece) -> bool: return p.data.open)
		var bad := 0
		for p: Build.Piece in guns:
			var o: Vector3 = ship.keel.xf.affine_inverse() * p.xf * Mate.MOUTH
			var hull := 0.0
			for q in ship.ribs:
				if absf(float(q.data.x) - o.x) < 1.2:
					hull = maxf(hull, Shaped.breadth(q.data, o.y - Shaped.KEEL.x * 0.5))
			if absf(o.z) < hull + 0.05 or absf(o.z) > hull + 0.9:
				bad += 1
				print("      дуло ", o, " борт ", hull)
		t.ok(guns.size() >= 8 and guns.size() == open.size(), "%s: пушек %d, открытых люков %d из %d, масса %d" % [name, guns.size(), open.size(), ports.size(), int(v.mass)])
		t.ok(bad == 0, "дула выглядывают из борта, мимо: %d" % bad)
		t.ok(v._afloat and absf(v.global_basis.y.y) > 0.97, "судно держится ровно: %.3f, воды %.2f" % [v.global_basis.y.y, v.water])
		var L := float(Shipwright.PLANS[name].l)
		await Y._look(t, v.global_position + Vector3(0, 3.0, 0), v.global_basis * Vector3(L * 0.62, 3.0, -L * 0.30), "g_%s" % name)
		var g: Build.Piece = guns[guns.size() / 2]
		var x := v.global_transform * g.xf
		await Y._look(t, x.origin, x.basis * Vector3(1.6, 0.75, 1.9), "g_%s_in" % name)
		await Y._look(t, x.origin + Vector3(0, 0.1, 0), x.basis * Vector3(1.4, 0.6, -2.6), "g_%s_out" % name)
		if name == "galleon":
			# Как выглядело судно до 1.3.1: люки с обрезками стволов, пушек нет.
			var d := v.save()
			d.parts = (d.parts as Array).filter(func(q: Array) -> bool: return q[0] != "cannon")
			for q: Array in d.parts:
				if q[3].has("armed"):
					q[3] = (q[3] as Dictionary).duplicate()
					q[3].erase("armed")
					q[3].gun = true
			v.queue_free()
			await t.sec(0.5)
			Vehicle.restore(d)
			await t.sec(1.0)
			var w := G.game.vehicles.get_child(-1) as Vehicle
			var n := w.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size()
			t.ok(n == guns.size() and not w.parts.any(func(p: Build.Piece) -> bool: return p.data.has("gun")), "старое судно довооружено: %d" % n)
			v = w
		v.queue_free()
		await t.sec(1.0)
	# На земле: пушка целиком со всех сторон.
	var o: Vector3 = await Y._flat(t)
	P.global_position = o + Vector3(0, 1, 4)
	await t.sec(4.0)
	var b := G.build.add("cannon", Transform3D(Basis.IDENTITY, t.ground(o.x, o.z) + Vector3(0, 0.45, 0)), Items.get_def("cannon").part.size)
	await t.sec(0.3)
	var at: Vector3 = G.build.parts[b].xf.origin
	for i in 4:
		await Y._look(t, at, Vector3(cos(i * 1.57 + 0.7) * 1.9, 0.9, sin(i * 1.57 + 0.7) * 1.9), "g_land%d" % i)
