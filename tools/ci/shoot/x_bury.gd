extends RefCounted
var R: RefCounted
func go(t: Node, _f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.15
	R = load("res://tests/run_order.gd").new()
	R.Y = Y
	R.vil = G.folk.around(G.player.global_position, 1)[0]
	var s: Squad = await R.fresh(t, 6)
	# Прочь от домов: ровное сухое поле.
	var from := G.player.global_position
	for r in range(180, 520, 40):
		var hit := Vector3.INF
		for i in 16:
			var p := from + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
			if hit == Vector3.INF and G.world.water_level(p.x, p.z) < -900.0 and G.folk.around(p, 2, true).all(func(v: Dictionary) -> bool: return G.flat(v.p).distance_to(G.flat(p)) > 150.0) and absf(G.world.height(p.x + 8, p.z) - G.world.height(p.x - 8, p.z)) < 1.0 and absf(G.world.height(p.x, p.z + 8) - G.world.height(p.x, p.z - 8)) < 1.0:
				hit = Vector3(p.x, G.world.height(p.x, p.z) + 0.5, p.z)
		if hit != Vector3.INF:
			await t.put(hit)
			break
	for m: Dictionary in s.mates:
		m.job = "follow"
		var q := s.person(m)
		if q:
			q.global_position = G.player.global_position + Vector3(randf_range(-3, 3), 0.3, randf_range(-3, 3))
	G.sky.time = floorf(G.sky.time) + 1.4
	await t.sec(4.0)
	var o: Person = null
	for m: Dictionary in s.mates:
		if s.person(m):
			o = s.person(m)
	o.hurt(999.0, o.global_position, null)
	var id: int = s.burial.list[-1].id
	var film: RefCounted = load("res://tests/film.gd").new(t)
	await film.rite(func() -> Farewell.Rite: return s.burial.of(id), "land", 600)
	print("ГОТОВО x_bury")
