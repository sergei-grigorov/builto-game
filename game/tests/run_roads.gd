extends RefCounted
## Дороги и берега. Арг: v - деревня, c - город, t - тропа от шагов, s - берега.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "vt"
	var F := G.folk
	if only.contains("s"):
		var got := 0
		var steep := 0
		var all := 0
		for q in F.around(G.player.global_position, 8):
			if not F._shore(q):
				continue
			var s := F._shore_xf(q)
			all += 1
			var h0: float = G.world.height(s.origin.x, s.origin.z)
			var b: Vector3 = s * Vector3(0, 0, 14.0)
			var h1: float = G.world.height(b.x, b.z)
			var c: Vector3 = s * Vector3(0, 0, -10.0)
			var h2: float = G.world.height(c.x, c.z)
			print("    %s: у воды %.1f, +14 м %.1f, -10 м %.1f, глубина за 16 м %.1f" % [q.name, h0, h1, h2, Harbor.water(q, 16.0)])
			if absf(h1 - h0) > 5.0 or absf(h2 - h0) > 5.0:
				steep += 1
			if got < 3:
				got += 1
				await t.put(s.origin + Vector3(0, 2.0, 0))
				await t.sec(5.0)
				await Y._look(t, s.origin, s.basis * Vector3(26, 10, -22), "ro_shore%d" % got)
		t.ok(steep * 4 <= all, "крутых берегов у деревень %d из %d" % [steep, all])
	if only.contains("v") or only.contains("t"):
		var w: Dictionary = {}
		for q in F.around(G.player.global_position, 6):
			if w.is_empty() and not q.get("wild", false):
				w = q
		Ages.hurry(w)
		await t.put(w.p + Vector3(6, 1.0, 6))
		await t.sec(9.0)
		var f: Vector3 = w.fire
		t.ok(G.world.road(f.x + 1.0, f.z) > 0.8, "у огня утоптано %.2f" % G.world.road(f.x + 1.0, f.z))
		# В стороне от улиц и дорог к соседям: их проложили нарочно.
		var lanes := []
		for q in F.around(w.p, 3):
			lanes.append_array(q.get("streets", []))
		var free := 0
		var worn := 0
		for i in 24:
			var p := G.flat(f) + Vector2.from_angle(i * TAU / 24.0) * 85.0
			if lanes.any(func(q: Array) -> bool: return Layout.near_line(q[0], p.x, p.y) < 9.0) or not F.at(Vector3(p.x, f.y, p.y), 60.0).get("id", w.id) == w.id:
				continue
			free += 1
			worn += int(G.world.road(p.x, p.y) >= 0.5)
		t.ok(free >= 6 and worn == 0, "в поле трава: мест %d, протоптано %d" % [free, worn])
		if only.contains("v"):
			await Y._look(t, f + Vector3(0, 0.5, 0), Vector3(16, 7.0, 18), "ro_village")
			await Y._look(t, f + Vector3(0, 0.5, 0), Vector3(7, 1.7, 9), "ro_low")
	if only.contains("t"):
		var o: Vector3 = G.player.global_position + Vector3(0, 0, 60)
		o.y = G.world.top(o.x, o.z)
		await t.put(o + Vector3(0, 0.5, 0))
		await t.sec(4.0)
		var n := 0
		for i in 14:
			for k in 16:
				var p := o + Vector3(k * 1.0 - 8.0, 0, sin(k * 0.4) * 2.0)
				p.y = G.world.height(p.x, p.z)
				G.trails.step(p, 3.0)
				n += 1
		G.trails._t = 0.0
		await t.sec(3.0)
		var m := o + Vector3(0, 0, sin(3.2) * 2.0)
		t.ok(G.world.road(m.x, m.z) > 0.4, "протоптал за %d шагов: %.2f" % [n, G.world.road(m.x, m.z)])
		await Y._look(t, o, Vector3(7, 4.0, 8), "ro_trail")
		var sv: Array = G.trails.save()
		G.trails.restore(sv)
		t.ok(not sv.is_empty() and G.world.road(m.x, m.z) > 0.4, "в сохранении клеток %d" % sv.size())
		G.sky.time += 12.0
		for i in 12:
			G.trails._t = 0.0
			G.trails.tick(0.1)
			G.sky.time += 1.0
		t.ok(G.world.road(m.x, m.z) < 0.3, "без ходьбы заросло: %.2f" % G.world.road(m.x, m.z))
