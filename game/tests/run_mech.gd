extends RefCounted
## Механизмы: платформа (l), ворота (g), мост (b), канатная дорога (r), ворот (w), шлюпбалки (d).


func _put(id: String, at: Transform3D, more := {}) -> Build.Piece:
	var d := {"form": "mech", "keel": 0, "kind": id, "h": Machine.KINDS[id].h, "k": 0.0}
	d.merge(more, true)
	return G.build.parts[G.build.add(id, at, Machine.KINDS[id].size, d)]


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "lgbrwd"
	var c: Vector3 = await Y._flat(t)
	var ground := func(x: float, z: float) -> Vector3: return Vector3(c.x + x, G.world.top(c.x + x, c.z + z) + 0.15, c.z + z)
	if only.contains("l"):
		var p := _put("mech_lift", Transform3D(Basis.IDENTITY, ground.call(6, 0)))
		await t.sec(0.5)
		var m := p.node as Machine
		await t.put(p.xf.origin + Vector3(0.2, 0.6, 0))
		var box := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, p.xf.origin + Vector3(-0.2, 0.7, 0.7)), Vector3.ZERO)
		await t.sec(1.0)
		m.want = 1.0
		await t.sec(5.5)
		t.ok(P.global_position.y > p.xf.origin.y + 3.5, "платформа подняла: %.1f м, бревно %.1f м" % [P.global_position.y - p.xf.origin.y, box.global_position.y - p.xf.origin.y])
		await Y._look(t, p.xf.origin + Vector3(0, 3.0, 0), Vector3(7, 2, 8), "me_lift")
	if only.contains("g"):
		var p := _put("mech_gate", Transform3D(Basis.IDENTITY, ground.call(-7, 0)))
		await t.sec(0.5)
		(p.node as Machine).want = 1.0
		await t.sec(2.0)
		await Y._look(t, p.xf.origin + Vector3(0, 3.0, 0), Vector3(2, 0.5, 8), "me_gate")
		await t.sec(3.0)
		t.ok(p.data.k == 1.0, "решётка поднята")
	if only.contains("b"):
		var p := _put("mech_bridge", Transform3D(Basis.IDENTITY, ground.call(0, -9)), {"k": 1.0, "h": 6.0})
		await t.sec(0.5)
		(p.node as Machine).want = 0.0
		await t.sec(1.6)
		await Y._look(t, p.xf.origin + Vector3(0, 1.6, -2), Vector3(8, 2, 3), "me_bridge")
		await t.sec(2.6)
		t.ok(p.data.k == 0.0, "мост опущен, угол %.2f" % (p.node as Machine)._rest())
		await Y._look(t, p.xf.origin + Vector3(0, 1.0, -2), Vector3(8, 2, 3), "me_bridge2")
	if only.contains("r"):
		var p := _put("mech_rope", Transform3D(Basis.IDENTITY, ground.call(4, 10)))
		var q := _put("mech_rope", Transform3D(Basis.IDENTITY, ground.call(14, 40)))
		await t.sec(0.3)
		p.data.to = q.id
		q.data.from = p.id
		var m := p.node as Machine
		m._place(true)
		await t.sec(0.3)
		await Y._look(t, m._body.global_position + Vector3(0, 1.0, 2), Vector3(7, 2.5, -4), "me_rope")
		await t.put(m._body.global_position + Vector3(0, 0.3, 0))
		await t.sec(0.6)
		m.want = 1.0
		await t.sec(4.0)
		await t.shot("me_ride")
		await t.sec(9.0)
		t.ok(P.global_position.distance_to(q.xf.origin) < 6.0, "по канату доехал: до второй опоры %.1f м, ход %.2f" % [P.global_position.distance_to(q.xf.origin), float(p.data.k)])
	if only.contains("w"):
		var p := _put("mech_winch", Transform3D(Basis.IDENTITY, ground.call(-3, 8)))
		await t.sec(0.3)
		var box := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, ground.call(-12, 14) + Vector3(0, 0.4, 0)), Vector3.ZERO)
		await t.sec(1.5)
		var m := p.node as Machine
		m._load = box
		var d0 := box.global_position.distance_to(p.xf.origin)
		for i in 10:
			m._reel()
			await t.sec(0.55)
			if i == 4:
				await Y._look(t, p.xf.origin + Vector3(-1.5, 0.6, 1.5), Vector3(4, 2, 4), "me_winch")
		t.ok(box.global_position.distance_to(p.xf.origin) < d0 - 4.0, "ворот подтащил: %.1f -> %.1f" % [d0, box.global_position.distance_to(p.xf.origin)])
	if only.contains("d"):
		var sea: Vector3 = Y._sea()
		P.set_physics_process(false)
		P.global_position = sea + Vector3(0, 9, 14)
		await t.sec(6.0)
		var ship := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, sea + Vector3(0, 0.2, 0)))
		ship.moored = true
		await t.sec(4.0)
		var s := Yard.ship_of(ship.bilge.keel_piece)
		var o := s.xf * Vector3(-1.0, 3.0, 4.0)
		var plan := Machine._plan_davit({"position": o, "normal": Vector3.UP}, ship.bilge.keel_piece)
		t.ok(plan.bad == "", "место на борту: " + str(plan.bad) + str(plan.xf.origin - o))
		ship.attach("davit", plan.xf, plan.size, plan.data)
		var boat := Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, (plan.xf as Transform3D) * Vector3(0, 0, 3.0) * Vector3(1, 0, 1) + Vector3(0, 0.2, 0)))
		await t.sec(3.0)
		var p: Build.Piece = ship.parts[-1]
		var m := p.node as Machine
		t.ok(m._near_boat() == boat, "шлюпка у борта, %.1f м" % boat.global_position.distance_to(m.global_position))
		m.hang_boat(boat)
		await t.sec(1.0)
		var off := ship.global_basis * Vector3(9 * signf(plan.xf.basis.z.dot(ship.global_basis.x)), 3.5, -7)
		var i := 0
		for goal: float in [0.75, 0.45, 0.22, 0.0]:
			m.want = goal
			while m.want >= 0.0:
				await t.sec(0.2)
			await t.sec(0.8)
			await Y._look(t, m.global_position + Vector3(0, 0.6, 0), off, "me_davit%d" % i)
			i += 1
		t.ok(boat.stowed == ship, "шлюпка на палубе, над настилом %.2f м" % ((ship.global_transform.affine_inverse() * boat.global_position).y - (m.piece.xf.origin.y - float(m.piece.data.foot))))
		m.want = 1.0
		while m.want >= 0.0:
			await t.sec(0.2)
		await t.sec(3.0)
		t.ok(boat.stowed == null and boat._afloat, "шлюпка спущена на воду")
