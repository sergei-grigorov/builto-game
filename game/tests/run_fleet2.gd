extends RefCounted
## Эскадра: капитаны, колонна, клин, доставка груза шлюпкой, якоря, караул.


func _man(s: Squad, v: Dictionary, i: int, role: String) -> Dictionary:
	var m := {"village": v.id, "index": 500 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон", "Яким", "Прохор", "Савва", "Игнат", "Ефим"][i % 12], "trade": "wood", "role": role, "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(G.player.global_position)}
	s.mates.append(m)
	return m


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.5
	G.sky.time = 3.42
	var P := G.player
	var c := Vector3.INF
	for r in range(400, 6000, 160):
		for i in 20:
			var p := P.global_position + Vector3(cos(i * TAU / 20.0) * r, 0, sin(i * TAU / 20.0) * r)
			if G.world.height(p.x, p.z) < -9.0 and Seas.shore(p, 300.0) > 300.0:
				c = Vector3(p.x, 0, p.z)
				break
		if c != Vector3.INF:
			break
	P.set_physics_process(false)
	P.global_position = c + Vector3(0, 9, 12)
	await t.sec(6.0)
	G.folk.seas._next = 1e9
	var b := Basis.looking_at(Vehicle.wind_dir(), Vector3.UP)
	var ships: Array[Vehicle] = []
	for i in 3:
		ships.append(Shipwright.spawn(["brig", "cutter", "ketch"][i], Transform3D(b, c + b * Vector3([0, 24, -26][i], 0.2, [0, 6, 14][i]))))
	await t.sec(4.0)
	P.global_position = ships[0].global_transform * (Mate.on_deck(ships[0], Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
	P.set_physics_process(true)
	await t.sec(1.0)
	var F := G.folk.fleet
	var crew := G.folk.crew
	var v: Dictionary = G.folk.around(P.global_position, 12)[0]
	for i in 12:
		_man(crew, v, i, ["helm", "sail", "sail", "cook", "carp", "guard", "sail", "sail", "sail", "sail", "sail", "sail"][i])
	crew.vessel = ships[0]
	await t.sec(2.5)
	t.ok(F.free_ships().size() == 2, "свободных судов рядом: %d" % F.free_ships().size())
	print("    ", F.appoint(crew.mates[-1], crew, ships[1]))
	print("    ", F.appoint(crew.mates[-1], crew, ships[2]))
	for s in F.others:
		crew.move(crew.mates[-1], s)
	await t.sec(2.5)
	t.ok(F.others.size() == 2 and F.others.all(func(s: Squad) -> bool: return s.mates.all(func(m: Dictionary) -> bool: return s._aboard(s.person(m)))), "капитаны на судах: %s" % str(F.crews().map(func(s: Squad) -> String: return "%s %d" % [F.title(s), s.mates.size()])))
	G.hud.open("squad")
	await t.sec(0.3)
	var scr := G.hud.screen as SquadScreen
	scr._all = true
	scr._show()
	await t.sec(0.2)
	await t.shot("fl_orders")
	G.hud.close()
	for mode: String in ["line", "wedge"]:
		print("    ", F.command(mode))
		P.yaw = ships[0].global_rotation.y
		print("    ", F.command("go"))
		var close := 1e9
		var bumps := 0
		for i in 50:
			await t.sec(1.0)
			if i == 25 and mode == "wedge":
				crew.course += 1.2
			for x in 3:
				for y in range(x + 1, 3):
					close = minf(close, _gap(ships[x], ships[y]))
			if i % 10 == 9:
				print("      скорость ", ships.map(func(s: Vehicle) -> String: return "%.1f" % s.linear_velocity.length()), " до флагмана ", ships.map(func(s: Vehicle) -> int: return int(s.global_position.distance_to(ships[0].global_position))))
		t.ok(close > 3.0, "%s: ближе всего борт к борту %.1f м" % [mode, close])
		var cam := ships[0].global_basis * Vector3(26, 34, 62)
		await Y._look(t, ships[0].global_position + ships[0].global_basis * Vector3(0, 0, 24), cam, "fl_" + mode)
		P.global_position = ships[0].global_transform * (Mate.on_deck(ships[0], Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
		await t.sec(0.5)
	Hold.more(ships[0])
	Hold.put(ships[0], "plank", 60)
	Hold.put(ships[0], "rope", 6)
	Hold.more(ships[1])
	print("    ", F.deliver(crew, F.others[0], "plank", 20, false))
	for i in 90:
		await t.sec(1.0)
		if i == 14 or i == 26:
			var lb: Node3D = crew.boats[0] if not crew.boats.is_empty() else ships[0]
			await Y._look(t, lb.global_position + Vector3(0, 1, 0), ships[0].global_basis * Vector3(9, 6, 9), "fl_boat%d" % i)
			P.global_position = ships[0].global_transform * (Mate.on_deck(ships[0], Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
		if i % 12 == 0:
			print("      ", crew.boats.map(func(q: Lighter) -> String: return q._step), " ход ", ships.map(func(s: Vehicle) -> String: return "%.1f" % s.linear_velocity.length()), " стоим ", int(F.halted))
		if F.halted <= 0.0:
			break
	t.ok(Hold.count(ships[1], "plank") == 20 and F.halted <= 0.0 and crew.go, "груз доставлен: %d, снова идём: %s" % [Hold.count(ships[1], "plank"), str(crew.go)])
	print("    ", F.command("moor"))
	await t.sec(9.0)
	var an := ships[0].parts.filter(func(p: Build.Piece) -> bool: return p.item == "anchor" and p.node is Machine)
	t.ok(not an.is_empty() and (an[0].node as Machine)._low > 6.0, "якорей %d, канат %.1f м, держат %.2f" % [an.size(), (an[0].node as Machine)._low if not an.is_empty() else 0.0, ships[0]._grip])
	await Y._look(t, (an[0].node as Node3D).global_position - Vector3(0, 0.5, 0), (an[0].node as Node3D).global_basis * Vector3(3, 0.6, 5), "fl_anchor")
	ships[0].moored = false
	await t.sec(9.0)
	await Y._look(t, (an[0].node as Node3D).global_position - Vector3(0, 0.5, 0), (an[0].node as Node3D).global_basis * Vector3(3, 0.6, 5), "fl_anchor2")
	var d := G.folk.save()
	t.ok((d._fleet.crews as Array).size() == 2, "эскадра в сохранении")


func _gap(a: Vehicle, b: Vehicle) -> float:
	var ax := (a.global_basis.z * Vector3(1, 0, 1)).normalized() * a._len * 0.5
	var bx := (b.global_basis.z * Vector3(1, 0, 1)).normalized() * b._len * 0.5
	var f := Vector3(1, 0, 1)
	var c := Geometry3D.get_closest_points_between_segments(a.global_position * f - ax, a.global_position * f + ax, b.global_position * f - bx, b.global_position * f + bx)
	return c[0].distance_to(c[1]) - (a._wide + b._wide) * 0.5
