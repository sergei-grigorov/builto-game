extends RefCounted
## Город с портом: улицы, причал, суда у причала изнутри, дома внутри. Своими ногами, как игрок.
func eye(t: Node, at: Vector3, to: Vector3, n: String, wait := 2.0) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	await t.sec(wait)
	await t.shot(n)
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 1.42
	var best := {}
	for v: Dictionary in G.folk.around(P.global_position, 12):
		if best.is_empty() or int(v.pop) + (60 if v.get("port") else 0) > int(best.pop) + (60 if best.get("port") else 0):
			best = v
	print("ГОРОД ", best.get("name"), " людей ", best.get("pop"), " порт ", best.has("port"))
	var c: Vector3 = best.p
	P.set_physics_process(false)
	P.global_position = Vector3(c.x, G.world.top(c.x, c.z) + 12.0, c.z)
	await t.sec(25.0)
	for i in 4:
		var a := i * TAU / 4.0
		var p := Vector3(c.x + cos(a) * 14.0, 0, c.z + sin(a) * 14.0)
		p.y = G.world.top(p.x, p.z) + 1.7
		await eye(t, p, p + Vector3(cos(a + 1.2), -0.05, sin(a + 1.2)) * 5.0, "m_town_street%d" % i)
	var fires := G.fires.list.filter(func(f: Fire) -> bool: return f.folk and f.global_position.distance_to(c) < 90.0 and (f.flue > 0.0 or f.kind == "stove"))
	fires.sort_custom(func(a: Fire, b: Fire) -> bool: return a.global_position.distance_to(c) < b.global_position.distance_to(c))
	print("ОЧАГОВ ", fires.size())
	for i in mini(5, fires.size()):
		var f: Fire = fires[i]
		var fp := f.global_position
		var out := -f.global_basis.z
		await eye(t, fp + out * 2.4 + Vector3(0, 1.5, 0), fp + Vector3(0, 1.5, 0), "m_town_fire%d" % i, 3.0)
		await eye(t, fp + out * 1.8 + Vector3(0, 1.4, 0), fp + Vector3(0, 3.6, 0), "m_town_pipe%d" % i, 0.5)
	var n := 0
	for q: Node in G.game.vehicles.get_children():
		var s := q as Vehicle
		if s == null or s._len < 9.0 or not s._afloat or n > 3 or s.global_position.distance_to(c) > 220.0:
			continue
		print("СУДНО ", s._len, " флаг ", s.folk, " привод «", s.helm_link(), "»")
		P.global_position = s.global_position + Vector3(0, 9, 0)
		await t.sec(8.0)
		for z: float in [-0.25, 0.25]:
			var at := s.global_transform * Vector3(0, 0, z * s._len * 0.4)
			at.y = G.water.level(at) + 0.8
			await eye(t, at, at + s.global_basis * Vector3(0, -0.4, signf(z) * 4.0), "m_town_hold%d_%d" % [n, int(z > 0.0)])
		await eye(t, s.global_transform * Vector3(s._wide * 0.5 + 7.0, 5.0, 0), s.global_position + Vector3(0, 1, 0), "m_town_ship%d" % n)
		n += 1
