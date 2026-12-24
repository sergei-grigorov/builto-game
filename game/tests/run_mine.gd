extends RefCounted
## Шахта: ищут жилу, копают ход, ставят крепи, выносят землю и руду.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.32
	var P := G.player
	var c: Vector3 = await Y._flat(t)
	var s := G.folk.squad
	var v: Dictionary = G.folk.around(P.global_position, 6)[0]
	for i in 6:
		s.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим"][i], "trade": ["mine", "mine", "wood", "build", "mine", "mine"][i], "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(c + Vector3(2 + i % 3, 0.5, 2 + i / 3))})
	await t.sec(3.0)
	s.store = {"log": 40, "bread": 30}
	var a := OS.get_cmdline_user_args()
	var id: String = a[3] if a.size() > 3 else "coal"
	var t0 := Time.get_ticks_msec()
	print("    ", Mine.start(s, id, 12))
	for i in 40:
		await t.sec(0.5)
		if not s.mine.has("seek"):
			break
	print("    поиск ", Time.get_ticks_msec() - t0, " мс ", s.mine)
	if s.mine.is_empty():
		t.ok(false, "жила не найдена")
		return
	P.set_physics_process(false)
	var m := s.mine
	Engine.time_scale = 4.0
	for i in 150:
		P.global_position = Mine.spot(m, float(m.k))[0] + Vector3(0, 9.0, 0)
		await t.sec(3.0)
		G.sky.time = 3.40
		for o: Dictionary in s.mates:
			o.fed = G.sky.time
		if i % 10 == 0:
			print("      ", Mine.note(s.mine), " крепей ", m.get("frames", 0), " запас ", s.note(), " | ", s.mates.map(func(o: Dictionary) -> String: return "%s" % (s.person(o)._steps[0].do if s.person(o) and not s.person(o)._steps.is_empty() else "-")))
		if s.mine.is_empty():
			break
		if s.mine != m:
			m = s.mine
	Engine.time_scale = 1.0
	t.ok(int(m.got) >= 12, "добыли %d из 12, ход %.0f м, крепей %d, запас: %s" % [int(m.got), float(m.k), int(m.frames), s.note()])
	var mouth := G.vec(m.pts[0])
	var din: Vector3 = Mine.spot(m, 0.0)[1]
	var side := din.cross(Vector3.UP).normalized()
	await Y._look(t, mouth + Vector3(0, 0.8, 0), -(din * Vector3(1, 0, 1)).normalized() * 8.0 + side * 3.0 + Vector3(0, 3.0, 0), "mi_mouth")
	P.set_physics_process(false)
	var k := minf(6.0, float(m.k) * 0.5)
	var at: Vector3 = Mine.spot(m, k)[0] + Vector3(0, 1.5, 0)
	P.global_position = at - Vector3(0, P._eye, 0)
	P.yaw = atan2(-din.x, -din.z)
	P.pitch = asin(din.y)
	await t.sec(1.0)
	await t.shot("mi_in")
	await Y._look(t, G.vec(m.dump), Vector3(5, 3, 5), "mi_dump")
	var h := G.world.top(G.vec(m.dump).x, G.vec(m.dump).z) - G.world.height(G.vec(m.dump).x, G.vec(m.dump).z)
	t.ok(h > 0.3, "отвал вырос на %.1f м" % h)
