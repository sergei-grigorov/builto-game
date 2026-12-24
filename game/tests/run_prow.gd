extends RefCounted
## Нос и снасти: стапель секциями, округлый нос, бушприт, кливер, фигура, воронье гнездо.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.6
	G.sky.time = 3.45
	var P := G.player
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 20)
	await t.sec(5.0)
	for n: String in ["galleon"]:
		var v := Shipwright.spawn(n, Transform3D(Basis(Vector3.UP, 0.4), s + Vector3(0, -0.6 if n == "ketch" else -1.6, 0)))
		v.moored = true
		await t.sec(4.0)
		var L := v._len
		await Y._look(t, v.global_position + v.global_basis * Vector3(0, L * 0.12, -L * 0.2), v.global_basis * Vector3(L * 0.55, L * 0.10, -L * 0.75), "p_%s_bow" % n)
		await Y._look(t, v.global_position + v.global_basis * Vector3(0, L * 0.16, -L * 0.5), v.global_basis * Vector3(L * 0.20, L * 0.12, -L * 0.20), "p_%s_fig" % n)
		await Y._look(t, v.global_position + v.global_basis * Vector3(0, L * 0.25, 0), v.global_basis * Vector3(L * 0.9, L * 0.12, -L * 0.1), "p_%s_side" % n)
		var stays := v.rig.lines.filter(func(q: Build.Piece) -> bool: return q.data.role == "stay")
		t.ok(stays.size() >= 1, "%s: кливеров %d, площадь %s" % [n, stays.size(), G.fmt(float(v.rig.jib(stays[0]).area)) if not stays.is_empty() else "-"])
		var f: Array = v.rig.force()
		t.ok(v.global_basis.y.y > 0.94 and v.bilge.holes.size() < 6, "%s на ровном киле, щелей %d, тяга %d Н" % [n, v.bilge.holes.size(), int((f[0] as Vector3).length())])
		for o: Variant in v.bilge.holes:
			print("      щель ", o)
		if n == "galleon":
			var nest: Build.Piece = load("res://tests/run_fit.gd").new()._part(v, "nest")
			t.ok(nest != null, "воронье гнездо на месте")
			await Y._look(t, v.global_transform * nest.xf.origin, v.global_basis * Vector3(3.0, 1.6, -2.2), "p_nest")
			P.set_physics_process(true)
			P.global_position = v.global_transform * (nest.xf.origin + nest.xf.basis * Vector3(-0.63, -0.40, 0))
			P.velocity = Vector3.ZERO
			P.deck = v
			P._was_deck = v.global_transform
			P.reset_physics_interpolation()
			await t.sec(2.0)
			t.ok(absf((v.global_transform.affine_inverse() * P.global_position).y - nest.xf.origin.y + 0.43) < 0.35, "в гнезде можно стоять: %.2f, лезет %s" % [(v.global_transform.affine_inverse() * P.global_position).y - nest.xf.origin.y, P.climbing])
			P.yaw = v.global_rotation.y + 0.5
			P.pitch = -0.25
			await t.sec(0.3)
			await t.shot("p_from_nest")
			P.set_physics_process(false)
		v.queue_free()
		await t.sec(0.5)
	# Стапель секциями на берегу и киль поверх.
	var c: Vector3 = await Y._flat(t)
	P.set_physics_process(true)
	P.bag.sel = 0
	for i in 3:
		P.bag.slots[0] = {"id": "slipway", "n": 1}
		P.bag.touch()
		await t.stand(c + Vector3(2.6, 0.3, 2.6 * i))
		P.yaw = 0.0
		await t.aim(c + Vector3(0, 0.0, 2.6 * i + 0.3))
		print("    ", t.names())
		await t.do("Поставить")
		await t.sec(0.4)
	var got := G.build.parts.values().filter(func(q: Build.Piece) -> bool: return q.data.get("form", "") == "slipway")
	t.ok(got.size() == 3, "секций стапеля %d" % got.size())
	P.bag.slots[0] = {"id": "keel", "n": 1, "l": 7.0}
	P.bag.touch()
	await t.put((got[mini(1, got.size() - 1)] as Build.Piece).xf * Vector3(0.3, 0.6, 2.4))
	await t.aim((got[mini(1, got.size() - 1)] as Build.Piece).xf * Vector3(0.3, 0.2, 0.62))
	print("    ", t.names())
	await t.do("Поставить")
	await t.sec(0.6)
	await Y._look(t, c + Vector3(0, 0.6, 2.6), Vector3(5, 3, -3), "p_slip")
	t.ok(not Y._find("keel").is_empty(), "киль на стапеле")
