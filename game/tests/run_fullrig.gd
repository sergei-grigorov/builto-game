extends RefCounted
## Полная оснастка: суда целиком на воде и мачта, оснащённая из кучи через окно. Буквы: b, g, i - суда, m - мачта руками.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bgim"
	if only.contains("m"):
		var c: Vector3 = await Y._flat(t)
		var v := Shipwright.spawn("brig", Transform3D(Basis(Vector3.UP, 0.6), c + Vector3(0, 0.8, 0)), 2)
		v.freeze = true
		await t.sec(0.3)
		var keel: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "keel")[0]
		var kx := v.global_transform * keel.xf
		for q: Array in [[3.6, 13.0], [-3.0, 13.0]]:
			v.attach("mast", kx * Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(q[0], 0.15 + 6.5, 0)), Vector3(13.0, 0.38, 0.38), {"keel": keel.data.rid, "x": q[0], "step": "keel", "rid": Rig.fresh()})
		await t.sec(0.4)
		Yard.touch()
		var mast: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "mast")[1]
		var mq := v.piece_at(v.shape_owner_get_shape_index(mast.owner_id, 0))
		P.set_physics_process(false)
		P.global_position = kx * Vector3(-3.0, 3.0, 2.0)
		t.give("log", 30)
		t.give("rope", 400)
		t.give("sailcloth", 400)
		t.give("plank", 30)
		t.give("cloth", 20)
		t.give("stick", 20)
		t.hold("rope", 50)
		await t.aim(kx * Vector3(-3.0, 4.2, 0))
		print("    ", t.names(), " | ", P.acts.label)
		t.ok(t.names().contains("Оснастить мачту"), "у мачты предлагают оснастку")
		G.hud.open("rig", mq)
		await t.sec(0.3)
		await t.shot("fr_screen")
		await (G.hud.screen as RigScreen)._everything()
		await t.sec(0.6)
		G.hud.close()
		var left := Rigging.all(mq).filter(func(e: Dictionary) -> bool: return not e.done)
		# Сколько ярусов рей, решает высота мачты над палубой, а у задней ещё и гик. Пустых рей не остаётся.
		var k := Rigging.look(mq)
		var want := Rigging.tiers(float(k.top) - float(k.deck)).size() + 1
		var sails := v.rig.spars.filter(func(p: Build.Piece) -> bool: return p.data.has("sail")).size()
		t.ok(v.rig.spars.size() == want and sails == want, "рей и гиков на задней мачте: %d из %d, парусов %d" % [v.rig.spars.size(), want, sails])
		print("    осталось: ", left.map(func(e: Dictionary) -> String: return "%s (%s)" % [e.name, e.get("no", "")]))
		for p in v.rig.spars + v.rig.lines:
			if p.data.has("sail"):
				p.data.up = 1.0
		await t.sec(0.6)
		await Y._look(t, v.global_position + Vector3(0, 6.0, 0), kx.basis * Vector3(-3, 2.0, 17), "fr_hand")
		P.set_physics_process(false)
		v.lost = true
		v.queue_free()
		await t.sec(0.3)
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 24)
	await t.sec(8.0)
	for name: String in ["brig", "galleon", "indiaman"]:
		if not only.contains(name[0]):
			continue
		var t0 := Time.get_ticks_msec()
		var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.5), s + Vector3(0, 0.2, 0)))
		print(name, ": деталей ", v.parts.size(), " за ", Time.get_ticks_msec() - t0, " мс")
		await t.sec(8.0)
		t.hold("")
		var L := float(Shipwright.PLANS[name].l)
		t.ok(v.global_basis.y.y > 0.97 and v.water < 0.1, "%s стоит ровно и сухой: %.3f, воды %.2f, дыр %d, рей %d" % [name, v.global_basis.y.y, v.water, v.bilge.holes.size(), v.rig.spars.size()])
		await Y._look(t, v.global_position + Vector3(0, L * 0.30, 0), v.global_basis * Vector3(L * 1.15, L * 0.12, -L * 0.10), "fr_%s_side" % name)
		P.set_physics_process(false)
		await Y._look(t, v.global_position + Vector3(0, L * 0.26, 0), v.global_basis * Vector3(L * 0.75, L * 0.16, L * 0.75), "fr_%s_aft" % name)
		P.set_physics_process(false)
		await Y._look(t, v.global_position + Vector3(0, L * 0.26, 0), v.global_basis * Vector3(L * 0.55, L * 0.14, -L * 0.95), "fr_%s_bow" % name)
		P.set_physics_process(false)
		t.stats()
		v.lost = true
		v.queue_free()
		await t.sec(0.3)
