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
			var end := signf(o.z) if absf(o.z) > 0.3 else -1.0
			if i % 2 == 0:
				eye(ship.global_transform * Vector3(signf(o.x + 0.01) * 6.5, 4.5, end * 7.0), ship.global_transform * Vector3(0, 1.8, end * 2.5))
			else:
				eye(ship.global_transform * Vector3(0.4, 3.0, -end * 1.5), ship.global_transform * Vector3(o.x * 0.6, 1.4, end * 4.0))
			await t.sec(0.35)
			var turns: Array = ship.rig.lines.filter(func(q: Build.Piece) -> bool: return q.data.role == "stay" and q.data.has("sail")).map(func(q: Build.Piece) -> float: return snappedf(float(q.data.get("turn", 0.0)), 0.01))
			print("КАДР x_haul_%d%d: в рейсе %s, на борту %d, у снасти %d, выбрали %.1f м, угол стакселей %s, шкот гика %s, повернули на %.2f рад, крутит %.3f" % [int(side < 0.0), i, tr in H.trips and tr.get("spin", false), H._hands_on(tr), l.count() if l else 0, l._run if l else 0.0, turns, ship.rig.spars.filter(func(q: Build.Piece) -> bool: return q.fix == "boom").map(func(q: Build.Piece) -> float: return snappedf(float(q.data.get("sheet", -1.0)), 0.01)), angle_difference(from, ship.global_rotation.y), ship.angular_velocity.y])
			await t.shot("x_haul_%d%d" % [int(side < 0.0), i])
			await t.sec(1.2)
	H.trips.clear()
	P.set_physics_process(true)
	print("ГОТОВО x_haul")
