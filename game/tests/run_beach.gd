extends RefCounted
## Берег с высоты и вблизи: нет ли швов между ближней и дальней землёй.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.44
	var P := G.player
	P.set_physics_process(false)
	var w := Vector3(817.4, 0.6, 362.3)
	# Ближайший морской берег к старту и ширина пляжа в разных местах.
	var home := P.global_position
	var got := false
	var wide := []
	for r in range(100, 2600, 20):
		for i in 40:
			var d := Vector3(cos(i * TAU / 40.0), 0, sin(i * TAU / 40.0))
			var q := home + d * r
			if G.world.height(q.x, q.z) < -4.0 and Seas.shore(q, 120.0) > 60.0 and wide.size() < 14:
				# Назад к берегу.
				var e := q
				while G.world.height(e.x, e.z) < 0.0 and e.distance_to(home) > 30.0:
					e -= d * 1.0
				var u := e
				while G.world.height(u.x, u.z) < 1.3 and u.distance_to(e) < 90.0:
					u -= d * 1.0
				if wide.all(func(x: Array) -> bool: return (x[0] as Vector3).distance_to(e) > 60.0):
					wide.append([e, u.distance_to(e)])
					if not got and u.distance_to(e) > 12.0:
						got = true
						w = e
	print("    ширина пляжей ", wide.map(func(x: Array) -> int: return int(x[1])))
	w.y = 0.4
	P.global_position = w + Vector3(0, 6, 0)
	await t.sec(8.0)
	var list := [[Vector3(0, 7, 24), Vector3(0, 0, 0)], [Vector3(24, 7, 0), Vector3(0, 0, 0)], [Vector3(14, 30, -40), Vector3(0, 0, 0)], [Vector3(-20, 5, -14), Vector3(0, 0, 0)]]
	for i in list.size():
		var at: Vector3 = w + list[i][1]
		await Y._look(t, at, w + list[i][0] - at, "bh_%d" % i)
		P.set_physics_process(false)
		await t.sec(5.0)
		await t.shot("bh_%d" % i)
	print("    чанки ", G.terrain._chunks.size(), " радиус ", G.terrain.radius)
