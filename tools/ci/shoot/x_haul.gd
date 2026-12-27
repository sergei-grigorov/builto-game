extends RefCounted
## Разворот на глубине, где шестом до дна не достать: команда выбирает шкот, стаксель идёт на ветер, снасть бежит через руки.


func eye(at: Vector3, to: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.velocity = Vector3.ZERO
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))


func go(t: Node, _f: Vector3, Y: RefCounted) -> void:
	var P := G.player
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	G.hud.visible = false
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.4
	G.sky.time = floorf(G.sky.time) + 1.40
	var H := G.folk.harbor
	var towns: Array = G.folk.around(P.global_position, 6).filter(func(v: Dictionary) -> bool: return v.style != "tent" and G.folk._shore(v))
	if towns.size() < 2:
		print("НЕТ двух береговых деревень. ГОТОВО x_haul")
		return
	var sea: Vector3 = Y._sea()
	eye(sea + Vector3(14, 8, 14), sea)
	await t.sec(5.0)
	H.trips.clear()
	for side: float in [1.0, -1.0]:
		# На каждый разворот своё судно со своей командой.
		for q: Dictionary in H.trips:
			H._crew_off(q, true)
		# Судно убирают на глазах, и команду вместе с ним: иначе она осталась бы в воде.
		for q: Variant in G.folk.people.duplicate():
			if is_instance_valid(q) and (q as Person).global_position.distance_to(sea) < 100.0:
				G.folk.people.erase(q)
				(q as Person).queue_free()
		for n: Node in G.game.vehicles.get_children():
			if n is Vehicle and (n as Vehicle).global_position.distance_to(sea) < 90.0:
				(n as Vehicle).lost = true
				n.queue_free()
		H.trips.clear()
		await t.sec(2.0)
		var own: Dictionary = towns[0 if side > 0.0 else 1]
		var ship := Shipwright.spawn("cutter", Transform3D(Basis.IDENTITY, sea + Vector3(0, 0.1, 0)), 3)
		ship.folk = str(own.id)
		await t.sec(6.0)
		# Дорога сперва с подветренной стороны, потом с наветренной: стаксель и гик.
		var lee := Vehicle.wind_dir() * side
		ship.global_rotation = Vector3(0, atan2(-lee.cross(Vector3.UP).x, -lee.cross(Vector3.UP).z), 0)
		ship.angular_velocity = Vector3.ZERO
		var aim := ship.global_position + (lee * 40.0 + ship.global_basis.z * 30.0)
		H.trips.append({"id": 700 + int(side), "from": own.id, "to": towns[1 if side > 0.0 else 0].id, "ship": ship, "at": G.arr(ship.global_position), "home": G.arr(sea), "yaw": 0.0, "way": [G.arr(aim)], "back": [G.arr(sea)], "leg": "out", "t": 0.0, "last": G.sky.time, "need": ship.draft() + 0.15, "load": {}, "stuck": 0.0, "look": 900.0, "fresh": 0.9, "spin": true})
		var tr: Dictionary = H.trips[-1]
		var from := ship.global_rotation.y
		var ok: bool = await t.till(func() -> bool: return ship.deck_line != null and ship.deck_line.count() > 0, 40.0)
		print("РАЗВОРОТ ", "под ветер" if side > 0.0 else "к ветру", ", люди у снасти ", ok, ", глубина %.1f, на борту %d, чем есть %s" % [Seaway.depth(ship.global_position), H._hands_on(tr), ship.rig.can_back()])
		for i in 5:
			var l := ship.deck_line
			var o: Vector3 = l.rope[0] if l and not l.rope.is_empty() else Vector3(0, 1.2, -2.0)
			var men := []
			if l:
				for k: int in l._on:
					if Time.get_ticks_msec() - int(l._on[k]) < 700:
						men.append(l._spots[k].at)
			men.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(o) < b.distance_to(o))
			var one: Vector3 = men[0] if not men.is_empty() else o
			var end: Vector3 = men[-1] if not men.is_empty() else o
			var side_ := -1.0 if one.x > 0.0 else 1.0
			match i:
				0:  # общий: какой парус тянут
					eye(ship.global_transform * Vector3(side_ * 8.5, 5.0, one.z + 5.0), ship.global_transform * Vector3(0, 2.4, one.z))
				1:  # руки на снасти, 3 м
					eye(ship.global_transform * (one + Vector3(side_ * 2.4, 1.7, signf(one.z) * 1.3)), ship.global_transform * (one + Vector3(0, 0.95, 0)))
				2:  # с палубы, из-за спин к борту: руки и снасть между ними
					eye(ship.global_transform * (end + Vector3(side_ * 1.5, 1.7, -signf(one.z) * 1.5)), ship.global_transform * (one + Vector3(0, 0.95, 0)))
				3:  # бухта за последним
					eye(ship.global_transform * (end + Vector3(side_ * 1.8, 2.1, signf(end.z - o.z + 0.01) * 1.6)), ship.global_transform * (end + Vector3(0, 0.2, signf(end.z - o.z + 0.01) * 0.7)))
				4:  # тот же общий: куда ушёл парус
					eye(ship.global_transform * Vector3(side_ * 8.5, 5.0, one.z + 5.0), ship.global_transform * Vector3(0, 2.4, one.z))
			await t.sec(0.35)
			var turns: Array = ship.rig.lines.filter(func(q: Build.Piece) -> bool: return q.data.role == "stay" and q.data.has("sail")).map(func(q: Build.Piece) -> float: return snappedf(float(q.data.get("turn", 0.0)), 0.01))
			var boom: Array = ship.rig.spars.filter(func(q: Build.Piece) -> bool: return q.fix == "boom")
			if not boom.is_empty() and not men.is_empty():
				var g := Rig.now(boom[0])
				print("ГИК над палубой %.2f м, люди от него вбок %s, стоят %s" % [g.origin.y - men[0].y, men.map(func(m: Vector3) -> float: return snappedf((g.affine_inverse() * m).z, 0.01)), men.map(func(m: Vector3) -> Vector3: return m.snappedf(0.1))])
			print("КАДР x_haul_%d%d: в рейсе %s, на борту %d, у снасти %d, выбрали %.1f м, угол стакселей %s, шкот гика %s, повернули на %.2f рад, крутит %.3f" % [int(side < 0.0), i, tr in H.trips and tr.get("spin", false), H._hands_on(tr), l.count() if l else 0, l._run if l else 0.0, turns, ship.rig.spars.filter(func(q: Build.Piece) -> bool: return q.fix == "boom").map(func(q: Build.Piece) -> float: return snappedf(float(q.data.get("sheet", -1.0)), 0.01)), angle_difference(from, ship.global_rotation.y), ship.angular_velocity.y])
			await t.shot("x_haul_%d%d" % [int(side < 0.0), i])
			await t.sec(1.2)
	H.trips.clear()
	P.set_physics_process(true)
	print("ГОТОВО x_haul")
