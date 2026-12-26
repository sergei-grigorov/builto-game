extends RefCounted
## Угон по шагам: окрик, подошли, оттащили; команда выбирает якорь; трап поднимают.
func eye(t: Node, at: Vector3, to: Vector3, n: String, wait := 0.25) -> void:
	var c := G.player.camera
	var d := to - at
	G.player.yaw = atan2(-d.x, -d.z)
	G.player.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	await t.sec(wait)
	await t.shot(n)
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var T: RefCounted = load("res://tests/run_harbor.gd").new()
	var P := G.player
	var F := G.folk
	var H := F.harbor
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	var v := {}
	var w := {}
	for q in F.around(P.global_position, 5):
		if q.style != "tent" and F._shore(q) and Harbor.water(q, 14.0) > 1.9 and not F._yard(q).is_empty():
			for o in F.around(q.p, 3) if v.is_empty() else []:
				if o.id != q.id and F._shore(o) and v.is_empty() and not Harbor.fairway(Harbor.dock(q, 5.0), Harbor.dock(o, 5.0), 0.7).is_empty():
					v = q
					w = o
	print("СОСЕДИ ", v.get("name", "-"), " ", w.get("name", "-"))
	if v.is_empty():
		return
	Ages.hurry(v)
	Ages.hurry(w)
	G.sky.time = floorf(G.sky.time) + 1.42
	await t.put(v.p + Vector3(8, 1.0, 8))
	await t.sec(5.0)
	v.rep = 5
	var ship: Vehicle = T._moor(v, "cutter", 3)
	await t.sec(3.0)
	H.trips.clear()
	print("РЕЙС ", H.set_out(v, w, ship))
	var tr: Dictionary = H.trips[-1]
	F.freight._clock(F.freight.of_trip(tr), 9.0)
	await T._near(t, ship)
	await t.sec(4.0)
	P.set_physics_process(true)
	P.global_position = ship.global_transform * Mate.on_deck(ship, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0)
	await t.sec(1.0)
	await eye(t, P.eye(), ship.global_position - ship.global_basis.z * 5.0 + Vector3(0, 1.4, 0), "m_seize_0deck")
	var helm: Build.Piece = ship.parts.filter(func(p: Build.Piece) -> bool: return p.item == "helm" or p.data.get("form", "") == "rudder")[0]
	ship.board(ship.piece_at(ship.shape_owner_get_shape_index(helm.owner_id, 0)))
	for i in 8:
		await t.sec(1.0)
		if not F.seize.men.is_empty() and P.vehicle != null:
			P.yaw = 0.0
		await t.shot("m_seize_1h%d" % i)
	print("ОТТАЩИЛИ ", P.vehicle == null)
	F.seize.book.clear()
	tr.foe = false
	P.global_position = ship.global_transform * Mate.on_deck(ship, Vector3(0, 0, 0.6)) + Vector3(0, 0.3, 0)
	tr.t = 0.0
	for i in 10:
		await t.sec(1.2)
		var look := ship.global_transform * ((ship.weigh.at if not ship.weigh.is_empty() else Vector3(0, 1.5, -4.0)) as Vector3)
		await eye(t, P.eye(), look, "m_seize_2a%d" % i, 0.1)
	for i in 10:
		await t.sec(1.5)
		var l := ship.side_ladder
		var look := ship.global_transform * (l._stand + Vector3(0, 1.0, 0) if l and l._stand != Vector3.INF else Vector3(0, 1.5, -4.0))
		await eye(t, P.eye(), look, "m_seize_3l%d" % i, 0.1)
