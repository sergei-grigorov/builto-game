extends RefCounted
## Стапель и киль: длина под судно целиком, киль вдоль полозьев, короткий стапель наращивают вверх по берегу.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var vil: Dictionary = G.folk.around(P.global_position, 3)[0]
	var land := _shore(t)
	t.ok(land != Vector3.INF, "берег нашёлся")
	if land == Vector3.INF:
		return
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(5.0)
	P.set_physics_process(true)
	await t.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.4, land.z))
	var s := G.folk.squad
	O._hire(s, vil, 4)
	s.store = {"log": 400, "plank": 80}
	s.order({}, "stay", true)
	# --- стапель под 13 м от места в шести метрах от воды: начнут выше по берегу
	var bad := s.lay_slip(13.0)
	t.ok(bad == "", "стапель под 13 м: %s" % bad)
	if bad != "":
		return
	s.order({}, "slip", true)
	Engine.time_scale = 5.0
	for i in 90:
		await t.sec(3.0)
		if not s.site.has("slip"):
			break
	Engine.time_scale = 1.0
	var one: Build.Piece = null
	for p: Build.Piece in G.build.parts.values():
		if p.folk == 0 and p.data.get("form", "") == "slipway":
			one = p
	t.ok(one != null, "полозья лежат")
	var d := Slip.line(one)
	print("    ", {"len": d.len, "dry": d.dry, "sections": (d.ids as Array).size(), "deep": -(d.low as Vector3).y})
	t.ok(float(d.dry) >= 13.0, "на берегу %.1f м полозьев - судно 13 м встанет целиком" % d.dry)
	t.ok(-(d.low as Vector3).y > Fittings.deep_for(13.0) - 0.3, "конец на глубине %.1f м - судно всплывёт" % -(d.low as Vector3).y)
	# --- киль: стоим боком к стапелю, приказываем - ложится вдоль
	await t.put((d.top as Vector3) + (d.dir as Vector3).cross(Vector3.UP) * 6.0 + (d.dir as Vector3) * 4.0 + Vector3(0, 0.6, 0))
	P.yaw = atan2((d.dir as Vector3).x, (d.dir as Vector3).z) + 1.1
	await t.sec(0.3)
	bad = s.lay_keel(13.0)
	t.ok(bad == "" and s.site.has("keel"), "киль 13 м: %s" % bad)
	s.order({}, "keel", true)
	Engine.time_scale = 4.0
	for i in 30:
		await t.sec(2.0)
		if s.ship():
			break
	await t.sec(6.0)
	Engine.time_scale = 1.0
	var sh := s.ship()
	t.ok(sh != null, "киль лежит")
	if sh == null:
		return
	var cross := absf(sh.xf.basis.x.dot(d.dir))
	t.ok(cross > 0.995, "вдоль полозьев: косинус %.3f" % cross)
	t.ok(sh.xf.basis.x.dot(d.dir) < 0.0, "носом от воды")
	var ends := []
	for x: float in [-0.5, 0.5]:
		var e := sh.xf * Vector3(sh.len() * x, 0, 0)
		ends.append((e - (d.top as Vector3)).dot(d.dir))
	t.ok(minf(ends[0], ends[1]) > -0.3 and maxf(ends[0], ends[1]) < float(d.dry) + 0.6, "оба конца над полозьями и на суше: от %.1f до %.1f из %.1f м" % [minf(ends[0], ends[1]), maxf(ends[0], ends[1]), d.dry])
	t.ok(sh.ribs.is_empty() and s.mates.all(func(m: Dictionary) -> bool: return not m.job in ["ribs", "keel"]), "дальше киля сами не строят: %s" % s.mates[0].job)
	await Y._look(t, sh.xf.origin, (d.dir as Vector3).cross(Vector3.UP) * 11.0 + (d.dir as Vector3) * -7.0 + Vector3(0, 6, 0), "be_keel")
	# --- снять киль, заказать длиннее: стапель нарастят вверх и лягут 17 м
	G.build.remove(sh.keel.id)
	await t.sec(0.5)
	await t.put((d.top as Vector3) + (d.dir as Vector3).cross(Vector3.UP) * 6.0 + Vector3(0, 0.6, 0))
	bad = s.lay_keel(17.0)
	print("    17 м: ", bad, " ", s.site.keys())
	if bad == "":
		t.ok(s.site.has("slip"), "короткий стапель сперва наращивают")
		s.order({}, "keel", true)
		Engine.time_scale = 4.0
		for i in 60:
			await t.sec(2.0)
			if s.ship():
				break
		Engine.time_scale = 1.0
		sh = s.ship()
		t.ok(sh != null and absf(sh.len() - 17.0) < 0.3, "и кладут киль 17 м")
		if sh:
			var n := Slip.line(one)
			t.ok(absf(sh.xf.basis.x.dot(n.dir)) > 0.995 and float(n.dry) >= 17.0, "вдоль, полозьев на берегу %.1f м" % n.dry)
			await Y._look(t, sh.xf.origin, (n.dir as Vector3).cross(Vector3.UP) * 13.0 + (n.dir as Vector3) * -9.0 + Vector3(0, 7, 0), "be_long")
	# --- руками: взгляд мимо полозьев, но рядом
	var c: Vector3 = (d.top as Vector3) + (d.dir as Vector3) * 6.0 + (d.dir as Vector3).cross(Vector3.UP) * 1.9
	c.y = G.world.top(c.x, c.z)
	var q := Yard._plan_keel({"id": "keel", "n": 1, "l": 10.0}, {"position": c, "normal": Vector3.UP}, null, 0.3)
	t.ok(absf((q.xf as Transform3D).basis.x.dot(d.dir)) > 0.995, "и у игрока киль ложится вдоль: %s" % q.why)


## Пологий берег: суша, а в 4-12 м от неё глубина.
func _shore(_t: Node) -> Vector3:
	var c := G.player.global_position
	for r in range(10, 420, 7):
		for i in 28:
			var a := i * TAU / 28.0
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			var h := G.world.height(p.x, p.z)
			if h < 0.35 or h > 1.6:
				continue
			for j in 12:
				var d := Vector3(cos(j * TAU / 12.0), 0, sin(j * TAU / 12.0))
				if G.world.height(p.x + d.x * 7.0, p.z + d.z * 7.0) < -0.7 and G.world.height(p.x + d.x * 26.0, p.z + d.z * 26.0) < -2.4:
					var ok := true
					for k in range(3, 24, 3):
						var b := p - d * k
						var was := G.world.height(b.x + d.x * 3.0, b.z + d.z * 3.0)
						if absf(G.world.height(b.x, b.z) - was) > 0.7 or G.world.height(b.x, b.z) < 0.3 or not G.build.structure.near(Vector3(b.x, was, b.z), 5.0).is_empty():
							ok = false
							break
					if ok:
						return Vector3(p.x, h, p.z)
	return Vector3.INF
