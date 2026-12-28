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
	var hit: Vector3 = P.acts.hit.get("position", Vector3.ZERO)
	await t.do("Копать")
	t.ok(G.world.material(t.ground(hit.x, hit.z) - Vector3(0, 0.06, 0)) == 2, "с первого удара видно землю: %d" % G.world.material(t.ground(hit.x, hit.z) - Vector3(0, 0.06, 0)))
	await t.do("Копать", 2)
	t.ok(P.bag.count("dirt") > 0, "руками набрал земли: %d" % P.bag.count("dirt"))
	await t.shot("d_hand")
	await _edges(t)
	await _well(t)
	await t.put(c + Vector3(0, 0.3, 0))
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
	# Песок не стоит столбом, а под мотыгой ложится пашня.
	await t.stand(t.ground(c.x - 9.0, c.z) + Vector3(0, 0.2, 0))
	t.hold("sand", 20)
	var s0: Vector3 = t.ground(P.global_position.x - 2.0, P.global_position.z + 0.3)
	await t.aim(s0)
	await t.do("Насыпать", 12)
	var peak := G.world.top(s0.x, s0.z)
	var steep := 0.0
	for i in 16:
		var v := Vector2.from_angle(i * TAU / 16.0) * 0.5
		steep = maxf(steep, (peak - G.world.top(s0.x + v.x, s0.z + v.y)) / 0.5)
	t.ok(peak > s0.y + 0.15 and steep < 1.1, "песок лёг горкой: выше на %.2f, склон %.2f" % [peak - s0.y, steep])
	t.hold("hoe_iron")
	var f0: Vector3 = t.ground(P.global_position.x + 0.4, P.global_position.z + 2.2)
	await t.aim(f0)
	print("    ", t.names())
	hit = P.acts.hit.get("position", f0)
	await t.do("Вспахать")
	t.ok(G.world.material(t.ground(hit.x, hit.z) - Vector3(0, 0.05, 0)) == 18, "вспахано: %d" % G.world.material(t.ground(hit.x, hit.z) - Vector3(0, 0.05, 0)))
	await t.shot("d_till")
	# Шахта: ходом в сторону глубоко в породе.
	var base: Vector3 = t.ground(c.x + 14, c.z)
	var deep := base - Vector3(0, 13.0, 0)
	for i in 12:
		G.terrain.dig(deep + Vector3(i * 0.7, 0.9, 0), 1.25, 0.98)
	await t.sec(1.5)
	t.ok(await t.stand(deep + Vector3(4, 0.4, 0)), "пол шахты твёрдый")
	await t.sec(1.0)
	print("    глубина ", P.deep, " порода ", G.world.material(P.eye() + Vector3(0, 2, 0)))
	t.ok(P.deep > 8.0, "мы глубоко под землёй")
	P.bag.left = {"id": "torch", "n": 1, "lit": true}
	P.bag.touch()
	t.hold("pick_iron")
	await t.aim(P.eye() + Vector3(0.0, -0.9, 1.2))
	# Стена рядом после переноса становится твёрдой не сразу.
	for i in 12:
		if t.has_act("Долбить") >= 0:
			break
		await t.sec(1.0)
		await t.aim(P.eye() + Vector3(0.0, -0.9, 1.2))
	print("    ", t.names(), " место ", (P.global_position - deep).snapped(Vector3.ONE * 0.01))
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


## Копаем руками на склоне в несколько приёмов рядом: дёрн у края без щелей, валик лежит на земле, на стенке земля. Числом это проверяет
## ядро («Валик дёрна лежит на земле»), здесь - вид сверху и из ямы.
func _edges(t: Node) -> void:
	var P := G.player
	var from := P.global_position
	var best := Vector3.INF
	for i in 600:
		var a := i * 2.4
		var r := 4.0 * sqrt(float(i))
		var p := Vector3(from.x + cos(a) * r, 0, from.z + sin(a) * r)
		var rise := Vector2(G.world.height(p.x + 2, p.z) - G.world.height(p.x - 2, p.z), G.world.height(p.x, p.z + 2) - G.world.height(p.x, p.z - 2)).length() / 4.0
		var g: Vector3 = t.ground(p.x, p.z)
		if rise > 0.15 and rise < 0.3 and G.world.material(g - Vector3(0, 0.1, 0)) == 1 and t._unwarded(g):
			best = g
			break
	t.ok(best != Vector3.INF, "склон под дёрном нашёлся")
	if best == Vector3.INF:
		return
	await t.stand(best + Vector3(-2.6, 0.4, 0))
	for q: Vector3 in [Vector3(0, 0, 0), Vector3(0.45, 0, 0), Vector3(0.9, 0, 0.1), Vector3(0, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.9, 0, 0.6), Vector3(2.3, 0, 0.4), Vector3(0.4, 0, 2.0), Vector3(-1.1, 0, 0.6)]:
		for k in 5 if q.x < 1.0 and q.z < 1.0 and q.x > -1.0 else 2:
			var at: Vector3 = t.ground(best.x + q.x, best.z + q.z)
			P.acts._dig(at, Vector3.UP, 0.3, 1.0)
			await t.sec(0.15)
	await t.sec(1.5)
	await t.till(func() -> bool: return G.terrain._running == 0 and not G.terrain.digging(Flora.cell(best)) and G.flora._held.is_empty(), 60.0)
	await t.sec(1.0)
	var torn := []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := Flora.cell(best) + Vector2i(dx, dz)
			var want: Array = G.world.rims(k.x, k.y)
			var shown: MeshInstance3D = G.flora._rims.get(k)
			var had := (shown.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() if shown != null and shown.mesh != null else 0
			if had != (0 if want.is_empty() else (want[0] as PackedVector3Array).size()):
				torn.append([k, had, 0 if want.is_empty() else (want[0] as PackedVector3Array).size()])
	t.ok(torn.is_empty(), "край ямы на месте у каждой плитки: %s, место %s" % [torn, best])
	await t.aim(t.ground(best.x + 0.5, best.z + 0.3))
	await t.shot("d_edge_out")
	await t.put(t.ground(best.x + 0.45, best.z + 0.3) + Vector3(0, 0.1, 0))
	for i in 3:
		var a := i * TAU / 3.0
		await t.aim(P.global_position + Vector3(cos(a) * 1.2, P._eye - 0.1, sin(a) * 1.2))
		await t.shot("d_edge_in%d" % i)


## Копают быстро и вглубь, 77 ударов за секунду с небольшим: земля на экране и под ногами не отстаёт от настоящей, и под ямой ни в одном
## кадре нет пустоты.
func _well(t: Node) -> void:
	var c: Vector3 = t.ground(G.player.global_position.x + 7, G.player.global_position.z + 3)
	await t.till(func() -> bool: return G.terrain._running == 0 and G.terrain._want.is_empty(), 60.0)
	var holes := 0
	var late := 0
	for f in 160:
		if f < 44 and f % 4 == 0:
			for i in 7:
				var a := i * TAU / 6.0
				G.terrain.dig(c + (Vector3(cos(a), 0, sin(a)) * 1.6 if i < 6 else Vector3.ZERO) - Vector3(0, 0.125 * f, 0), 1.1, 0.98)
		await t.get_tree().physics_frame
		await t.get_tree().process_frame
		var hit := G.ray(c + Vector3(0, 4, 0), c - Vector3(0, 40, 0), G.LAYER_TERRAIN)
		if hit.is_empty():
			holes += 1
		elif absf((hit.position as Vector3).y - G.world.surface(c.x, c.z, c.y + 4.0)) > 0.6:
			late = f
	t.ok(holes == 0, "быстрая копка: кадров с пустотой под ямой %d" % holes)
	t.ok(late < 100, "быстрая копка: земля догнала лопату на кадре %d, копали до 40" % late)
	await t.shot("d_fast")
