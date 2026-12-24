extends RefCounted
## Копка: яма, насыпь, шахта в породе, осыпание и обвал, опора, колодец.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	var c: Vector3 = t.ground(P.global_position.x + 3, P.global_position.z + 8)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].t in ["bush", "berry", "pick", "rock"]:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.sec(1.0)
	await t.put(c + Vector3(0, 0.3, 0))
	t.hold("")
	await t.aim(P.global_position + Vector3(0, 0, -1.2))
	print("    ", t.names())
	await t.do("Копать", 3)
	t.ok(P.bag.count("dirt") > 0, "руками набрал земли: %d" % P.bag.count("dirt"))
	await t.shot("d_hand")
	t.hold("shovel_iron")
	for i in 14:
		await t.aim(P.global_position + Vector3(sin(i * 0.9) * 0.9, -0.4, -1.5 + cos(i * 0.9) * 0.5))
		await t.do("Копать")
	await t.aim(P.global_position + Vector3(0, 0, -1.6))
	await t.shot("d_pit")
	print("    земли ", P.bag.count("dirt"), " вес ", P.bag.weight())
	# Высыпать обратно кучей.
	t.hold("dirt")
	await t.aim(P.global_position + Vector3(2.0, 0, 0.3))
	var y0 := _high(P.global_position)
	await t.do("Насыпать", 9)
	var y1 := _high(P.global_position)
	t.ok(y1 > y0 + 0.25, "куча растёт: %.2f" % (y1 - y0))
	await t.shot("d_heap")
	# Шахта: ходом в сторону глубоко в породе.
	var base: Vector3 = t.ground(c.x + 14, c.z)
	var deep := base - Vector3(0, 13.0, 0)
	for i in 12:
		G.terrain.dig(deep + Vector3(i * 0.7, 0.9, 0), 1.25, 0.98)
	await t.sec(1.5)
	await t.put(deep + Vector3(4, 0.4, 0))
	await t.sec(1.0)
	print("    глубина ", P.deep, " порода ", G.world.material(P.eye() + Vector3(0, 2, 0)))
	t.ok(P.deep > 8.0, "мы глубоко под землёй")
	P.bag.left = {"id": "torch", "n": 1, "lit": true}
	P.bag.touch()
	t.hold("pick_iron")
	await t.aim(P.eye() + Vector3(0.0, -0.9, 1.2))
	# Земля под ногами после переноса становится твёрдой не сразу.
	for i in 40:
		if t.has_act("Долбить") >= 0:
			break
		await t.sec(0.5)
	print("    ", t.names())
	await t.do("Долбить", 5)
	t.ok(P.bag.count("stone") > 0, "камень добыт: %d" % P.bag.count("stone"))
	await t.sec(0.3)
	await t.shot("d_mine")
	# Широкий зал рушится, с опорой держится.
	var hall := deep + Vector3(0, 0, 14)
	for x in range(-5, 6):
		for z in range(-5, 6):
			G.terrain.dig(hall + Vector3(x * 0.9, 1.0, z * 0.9), 1.1, 0.98)
	await t.sec(1.0)
	var r: Dictionary = G.world.roof(hall + Vector3(0, 1.0, 0))
	print("    свод: пролёт ", r.span, " предел ", r.limit)
	var fl := G.world.surface(hall.x, hall.z, hall.y + 1.5)
	var h: float = r.pos.y - fl
	var post := G.build.add("log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(hall.x, fl + h * 0.5, hall.z)), Vector3(h + 0.3, 0.32, 0.32))
	await t.put(hall + Vector3(1.0, 0.3, 0))
	P.health = 100.0
	await t.sec(5.0)
	t.ok(P.health > 95.0 or r.span / r.limit > 1.7, "с подпоркой свод терпит")
	await t.aim(hall + Vector3(0, 1.2, 0))
	await t.shot("d_prop")
	G.build.remove(post)
	await t.sec(6.0)
	var r2: Dictionary = G.world.roof(hall + Vector3(1.0, 1.0, 0))
	t.ok(P.health < 99.0 or r2.span < float(r.span) or not r2.found, "без подпорки зал обвалился, здоровье %d" % int(P.health))
	await t.shot("d_collapse")
	P.health = 100.0
	# Колодец.
	var w: Dictionary = G.world.column(c.x - 6, c.z)
	print("    грунтовые воды на ", w.table, " верх ", w.height)
	var top: Vector3 = t.ground(c.x - 6, c.z)
	var y := top.y
	while y > float(w.table) - 2.0:
		G.terrain.dig(Vector3(top.x, y, top.z), 0.95, 0.98)
		y -= 0.7
	await t.sec(1.5)
	t.ok(G.world.water_level(top.x, top.z) > -900.0, "в колодце вода на %.1f" % G.world.water_level(top.x, top.z))
	await t.put(top + Vector3(1.6, 0.3, 0))
	await t.aim(Vector3(top.x, w.table, top.z))
	await t.shot("d_well")


func _high(p: Vector3) -> float:
	var h := -1e9
	for x in range(-3, 4):
		for z in range(-3, 4):
			h = maxf(h, G.world.top(p.x + 2.0 + x * 0.25, p.z + 0.3 + z * 0.25))
	return h
