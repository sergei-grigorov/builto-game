extends RefCounted
func eye(t: Node, at: Vector3, to: Vector3, n: String, wait := 2.0) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(wait)
	print("ЗАМЕР ", n, " вызовов ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " треугольников ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	await t.shot(n)
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var T: GDScript = load("res://tests/run_towns.gd")
	for r: int in [0, 1, 2, 3]:
		var q: Dictionary = T.make(r)
		var v: Dictionary = q.v
		var c: Vector3 = q.c
		G.player.set_physics_process(false)
		G.player.global_position = c + Vector3(8, 3, 8)
		await t.sec(28.0)
		G.sky.time = 3.42
		var s: Array = v.streets[0][0]
		var a := Vector3(s[0], c.y, s[1])
		var b := Vector3(s[mini(16, s.size() - 2)], c.y, s[mini(17, s.size() - 1)])
		var d := (b - a).normalized()
		var side := d.cross(Vector3.UP)
		print("ЗАМЕР место ", v.name, " ступень ", r, " дворов ", G.folk.homes(v), " людей ", v.pop, " участков ", v.lots.size(), " радиус ", q.r)
		var h := maxf(24.0, float(q.r) * 0.75)
		await eye(t, c - d * float(q.r) * 0.9 + side * float(q.r) * 0.5 + Vector3(0, h, 0), c, "sv_top%d" % r, 6.0)
		var m := Vector3(s[mini(10, s.size() - 4)], 0, s[mini(11, s.size() - 3)])
		m.y = G.world.height(m.x, m.z) + 1.7
		await eye(t, m, m + d * 20.0 + Vector3(0, 0.3, 0), "sv_street%d" % r, 14.0)
		var p := c + side * 6.0
		p.y = G.world.height(p.x, p.z) + 1.7
		await eye(t, p, p - side * 20.0 + Vector3(0, 0.8, 0), "sv_square%d" % r, 6.0)
