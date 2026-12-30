extends RefCounted
## Дорога игрока кадрами: деревня, поле, берег, город, порт, на борт, в трюм.
func eye(t: Node, at: Vector3, to: Vector3, n: String, wait := 2.0) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.deck = null
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	await t.sec(wait)
	await t.shot(n)


func ground(x: float, z: float, up := 1.65) -> Vector3:
	return Vector3(x, maxf(G.world.top(x, z), G.world.water_level(x, z)) + up, z)


func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	P.spared = true  # кабан не должен убить съёмщика
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 1.40
	var all: Array = G.folk.around(P.global_position, 14)
	var small := {}
	var port := {}
	for v: Dictionary in all:
		if small.is_empty() and not v.get("wild", false) and (v.done as Array).has("field"):
			small = v
		if port.is_empty() and v.has("port") and v.get("shore") != null:
			port = v
	if port.is_empty():
		var D: RefCounted = load("res://tests/run_dockside.gd").new()
		D.T = t
		D.Y = load("res://tests/run_yard.gd").new()
		port = await D._city()
		G.sky.time = floorf(G.sky.time) + 1.40
	for v: Dictionary in [small, port]:
		if v.is_empty():
			print("НЕТ МЕСТА")
			continue
		var tag := "port" if v == port else "vil"
		var c: Vector3 = v.get("fire", v.p)
		await t.put(ground(c.x + 5.0, c.z + 3.0, 0.4))
		# Дома вокруг собираются по кадрам, а не по секундам: на медленной машине за четверть минуты ближний стоял ещё моделью.
		var n0 := Engine.get_process_frames()
		for i in 240:
			await t.sec(1.0)
			if i > 24 and Engine.get_process_frames() - n0 > 900:
				break
		print("ждали кадров ", Engine.get_process_frames() - n0, ", участков в очереди ", G.build._todo.size())
		for k in 4:
			var a := k * TAU / 4.0
			await eye(t, ground(c.x + cos(a) * 4.0, c.z + sin(a) * 4.0), ground(c.x + cos(a) * 24.0, c.z + sin(a) * 24.0, 1.2), "%s_street%d" % [tag, k])
		var i: int = (v.done as Array).find("field")
		if i >= 0:
			var q := G.vec(v.plots[i])
			await eye(t, ground(q.x + 7.0, q.z + 2.0), ground(q.x, q.z, 0.3), tag + "_field", 6.0)
		if v.get("shore") != null:
			var s: Array = v.shore
			var o := Vector3(s[0], 0, s[1])
			var out := ((o - c) * Vector3(1, 0, 1)).normalized()
			await eye(t, ground(o.x - out.x * 9.0, o.z - out.z * 9.0), ground(o.x + out.x * 20.0, o.z + out.z * 20.0, 0.6), tag + "_shore", 12.0)
			await eye(t, ground(o.x + out.x * 14.0, o.z + out.z * 14.0, 1.2), ground(o.x - out.x * 20.0, o.z - out.z * 20.0, 3.0), tag + "_fromsea", 3.0)
	if not port.is_empty():
		await t.sec(10.0)
		var ship: Vehicle = null
		for n: Node in G.game.vehicles.get_children():
			var s := n as Vehicle
			if s and not s.lost and s._len > 14.0 and (ship == null or s.global_position.distance_to(P.global_position) < ship.global_position.distance_to(P.global_position)):
				ship = s
		print("СУДНО ", ship != null, " ", G.game.vehicles.get_child_count())
		if ship:
			var x := ship.global_transform
			var side := x.basis.x.normalized()
			await eye(t, x.origin + side * 22.0 + Vector3(0, 5, 0), x.origin + Vector3(0, 3, 0), "ship_side", 6.0)
			await eye(t, x.origin - x.basis.z.normalized() * 20.0 + Vector3(0, 4, 0), x.origin + Vector3(0, 3, 0), "ship_bow", 3.0)
			P.set_physics_process(true)
			P.come_aboard(ship)
			await t.sec(4.0)
			for k in 4:
				P.yaw = k * TAU / 4.0
				P.pitch = -0.15
				await t.sec(1.0)
				await t.shot("deck%d" % k)
			var low := INF
			for p in ship.parts:
				if p.data.get("form", "") == "deck":
					low = minf(low, float(p.data.y))
			P.set_physics_process(false)
			await eye(t, ship.global_transform * Vector3(0, low + 1.7, 1.0), ship.global_transform * Vector3(0, low + 1.2, 7.0), "hold0")
			await eye(t, ship.global_transform * Vector3(0, low + 1.7, -1.0), ship.global_transform * Vector3(0, low + 1.2, -7.0), "hold1")
	P.set_physics_process(true)
