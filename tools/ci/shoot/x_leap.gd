extends RefCounted
## Город сразу после переноса: кадры через несколько кадров игры, с одного места. Смотрим, не мигают ли прохожие и дальний лес.
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.global_position = p - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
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
	var c: Vector3 = best.p
	print("ГОРОД ", best.get("name"), " людей ", best.get("pop"))
	P.set_physics_process(false)
	for n in 2:
		var a := n * PI
		var p := Vector3(c.x + cos(a) * 14.0, 0, c.z + sin(a) * 14.0)
		p.y = G.world.top(p.x, p.z) + 1.7 + 6.0 * n
		if n == 1:  # второй перенос - издалека и повыше: виден лес за домами
			look(c + Vector3(900, 60, 0), c)
			await t.sec(12.0)
		look(p, p + Vector3(cos(a + 1.2), -0.05, sin(a + 1.2)) * 5.0)
		var began := Engine.get_frames_drawn()
		for i in 24:
			for k in (3 if i < 16 else 12):
				await t.get_tree().process_frame
			print("КАДР %d_%02d: игровой %d, мс %d" % [n, i, Engine.get_frames_drawn() - began, Time.get_ticks_msec()])
			await t.shot("x_leap%d_%02d" % [n, i])
	P.set_physics_process(true)
	print("ГОТОВО x_leap")
