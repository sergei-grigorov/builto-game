extends RefCounted
## Открытое море: дальний ход, торговец (t), пираты (p), гады (b), ракушки на днище (f).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.4
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "tpbf"
	var S: Seas = G.folk.seas
	# Ищем открытое море: по спирали от старта.
	var c := Vector3.INF
	for r in range(400, 6000, 160):
		for i in 20:
			var p := P.global_position + Vector3(cos(i * TAU / 20.0) * r, 0, sin(i * TAU / 20.0) * r)
			if G.world.height(p.x, p.z) < -9.0 and Seas.shore(p, 300.0) > 300.0:
				c = Vector3(p.x, 0, p.z)
				break
		if c != Vector3.INF:
			break
	t.ok(c != Vector3.INF, "открытое море в %d м" % int(c.distance_to(P.global_position)))
	P.set_physics_process(false)
	P.global_position = c + Vector3(0, 9, 12)
	await t.sec(6.0)
	var ship := Shipwright.spawn("brig", Transform3D(Basis.looking_at(Vehicle.wind_dir(), Vector3.UP), c + Vector3(0, 0.2, 0)))
	await t.sec(4.0)
	P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
	P.set_physics_process(true)
	await t.till(func() -> bool: return Seas.mine() == ship and S.open, 12.0)
	t.ok(Seas.mine() == ship and S.open, "игрок на судне в открытом море: %s" % str(S.open))
	var crew := G.folk.crew
	var v: Dictionary = G.folk.around(P.global_position, 12)[0]
	for i in 7:
		crew.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон"][i], "trade": "wood", "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(ship.global_position)})
		crew.mates[-1].role = crew.wanted()
	crew.vessel = ship
	await t.sec(2.0)
	S._next = 1e9
	P.yaw = ship.global_rotation.y
	var p0 := ship.global_position
	print("    ", crew.command("go"))
	for i in 10:
		await t.sec(4.0)
		var f: Array = ship.rig.force()
		print("      v %.1f сила %.0f масса %.0f паруса %s" % [ship.linear_velocity.length(), (f[0] as Vector3).length(), ship.mass, str(ship.rig.spars.map(func(p: Build.Piece) -> float: return snappedf(float(p.data.up), 0.1)))])
	t.ok(ship.global_position.distance_to(p0) > 15.0, "по ветру прошли %.1f м, %.1f м/с" % [ship.global_position.distance_to(p0), ship.linear_velocity.length()])
	print("    ", S.start())
	var d0 := G.sky.time
	await t.sec(6.0)
	t.ok(S.long and G.sky.speed > 5.0, "дальний ход: за 6 с прошло %.3f суток" % (G.sky.time - d0))
	if only.contains("t"):
		S.meet(ship, "trader")
		for i in 60:  # чертёж встречного готовит рабочий поток
			if not S.ships.is_empty():
				break
			await t.sec(0.5)
		t.ok(S.ships.size() == 1, "торговец на горизонте")
		var far := S.ships[0].v.global_position.distance_to(P.global_position)
		t.ok(far > Rim.sight(), "и появился там, где его ещё не видно: %.0f м" % far)
		S.ships[0].v.global_position = ship.global_position - ship.global_basis.z * 140.0
		await t.sec(3.0)
		t.ok(not S.long, "дальний ход прервался")
		var q := S.ships[0]
		q.v.global_position = ship.global_position + ship.global_basis.x * 26.0
		await t.sec(4.0)
		_look(P, q.v.global_position + Vector3(0, 2, 0))
		await t.sec(1.0)
		print("      люди ", q.men.map(func(m: Person) -> float: return snappedf(m.global_position.distance_to(q.v.global_position), 0.1)), " идёт ", q.v.linear_velocity.length(), " крен ", q.v.global_basis.y.y, " вода ", q.v.water)
		t.ok(S.hail() == q, "торговца можно окликнуть: %s" % str(G.player.acts.list.map(func(x: Dictionary) -> String: return x.n)))
		await t.shot("se_trader")
		q.talk()
		await t.sec(0.5)
		await t.shot("se_talk")
		G.hud.close()
		q._leave()
		await t.sec(1.5)
	if only.contains("p"):
		S.meet(ship, "pirate")
		for i in 60:
			if not S.ships.is_empty():
				break
			await t.sec(0.5)
		var q := S.ships[0]
		q.v.global_position = ship.global_position + ship.global_basis.x * 42.0
		q._gun = 6.0
		var holes := ship.water
		for i in 10:
			await t.sec(2.5)
			_look(P, q.v.global_position + Vector3(0, 3, 0))
			if i == 2:
				await t.sec(0.3)
				await t.shot("se_pirate")
			print("      далеко %.0f  скорость %.1f  вода у нас %.2f  до залпа %.1f" % [q.v.global_position.distance_to(ship.global_position), q.v.linear_velocity.length(), ship.water, q._gun])
		for r: Dictionary in q.v.bilge.rooms:
			r.water = float(r.get("room", 60.0))
		q.v.water = q.v._room
		print("      отсеки ", q.v.bilge.rooms)
		await t.sec(2.0)
		t.ok(q == null or not is_instance_valid(q) or q.gone, "пираты потоплены, вода у нас была %.2f стала %.2f" % [holes, ship.water])
	if only.contains("b"):
		for k: String in ["whale", "dolphin", "orca", "shark", "turtle", "ray"]:
			for b in S.beasts:
				b.queue_free()
			S.beasts.clear()
			S.meet(ship, k)
			var b := S.beasts[0]
			b.global_position = ship.global_position + ship.global_basis.x * 14.0 + Vector3(0, -1, 0)
			if k == "whale":
				b._t = 4.0
			await t.sec(6.5)
			await Y._look(t, (b.global_position + ship.global_position) * 0.5 + Vector3(0, 1, 0), ship.global_basis * Vector3(17, 8, 9), "se_" + k)
			P.set_physics_process(false)
			var hp := b.hp
			var at: Vector3 = b._parts[0].global_position
			Shot.fire(at + Vector3(0, 6, 0), Vector3(0, -40, 0), "arrow", 30.0, P)
			await t.sec(0.6)
			t.ok(b.hp < hp, "%s: стрела попала, вода в трюме %.2f" % [k, ship.water])
			P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
			P.set_physics_process(true)
			await t.sec(1.0)
	if only.contains("f"):
		ship.bilge.keel_piece.data.foul = 0.7
		Fouling.grow(ship, 0.1)
		await Y._look(t, ship.global_transform * Vector3(0, -0.6, 0), ship.global_basis * Vector3(8, -1.6, 2), "se_foul")
		t.ok(ship.foul > 0.69, "обросло: %.2f" % ship.foul)


func _look(P: Player, at: Vector3) -> void:
	var d := at - P.eye()
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = atan2(d.y, Vector2(d.x, d.z).length())
