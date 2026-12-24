extends RefCounted
## Рывки: идём по миру и смотрим, какая часть игры и когда заняла процессор дольше всего. Мерить без отрисовки (--headless).


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	Engine.max_fps = 60
	var P := G.player
	P.set_physics_process(false)
	var parts: Array[Node] = []
	for n: Node in [G.game, G.terrain, G.water, G.flora, G.build, G.folk, G.fauna, G.fires, G.sky, G.hud, G.loose, G.snd]:
		for q: Node in [n] + n.get_children():
			if q.get_script() != null and q.has_method("_process") and q.is_processing() and not q in parts:
				parts.append(q)
	for q in parts:
		q.set_process(false)
	var v: Dictionary = G.folk.around(P.global_position, 2)[0]
	var from := P.global_position
	var to: Vector3 = v.p + ((v.p as Vector3) - from).normalized() * 160.0
	var way := from.distance_to(to)
	var sum := {}
	var worst := {}
	var slow := []
	var n := 0
	var at := 0.0
	while at < way:
		await t.get_tree().process_frame
		var dt := 1.0 / 60.0
		at += 7.0 * dt
		var p := from.lerp(to, at / way)
		p.y = maxf(G.world.surface(p.x, p.z, 200.0), 0.5) + 0.3
		P.global_position = p
		P.yaw = atan2(-(to.x - from.x), -(to.z - from.z)) + sin(at * 0.05) * 0.6
		var all := 0.0
		var top := ""
		var tm := 0.0
		for q in parts:
			if not is_instance_valid(q):
				continue
			var a := Time.get_ticks_usec()
			q.call("_process", dt)
			var us := Time.get_ticks_usec() - a
			var k: String = (q.get_script() as Script).resource_path.get_file()
			sum[k] = float(sum.get(k, 0.0)) + us
			worst[k] = maxf(float(worst.get(k, 0.0)), us)
			all += us
			if us > tm:
				tm = us
				top = k
		n += 1
		if n % 400 == 0:
			print("  ", n, " кадров, ", int(at), " из ", int(way), " м, ", Time.get_ticks_msec())
		if all > 4000.0:
			slow.append([all, top, tm, int(at)])
	print("кадров %d, дольше 4 мс: %d, дольше 8 мс: %d, дольше 16 мс: %d" % [n, slow.size(), slow.filter(func(q: Array) -> bool: return q[0] > 8000.0).size(), slow.filter(func(q: Array) -> bool: return q[0] > 16000.0).size()])
	var keys := sum.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return worst[a] > worst[b])
	for k: String in keys.slice(0, 14):
		print("    %-18s в среднем %6.0f мкс, худший %7.0f мкс" % [k, sum[k] / n, worst[k]])
	slow.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for q: Array in slow.slice(0, 25):
		print("    %6.0f мкс: %s %.0f, на %d м" % q)
	t.ok(true, "замер")
