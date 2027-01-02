extends RefCounted
## Песни отряда: n - ноты и голоса, w - за работой тянут одну на всех, а тревога её обрывает, s - один мурлычет своё, f - у костра вечером,
## r - в дороге за игроком.

var C: Choir


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	C = G.folk.choir
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "nwsfr"
	if only.contains("n"):
		_notes(t)
	var s := G.folk.squad
	var at: Vector3 = await load("res://tests/run_yard.gd").new()._flat(t)
	await t.put(at + Vector3(0, 0.4, 0))
	load("res://tests/run_shipyard.gd").new()._hire(s, 6, at)
	s.store = {"bread": 200}
	s.depot = at + Vector3(4, 0, 4)
	await t.sec(3.0)
	if only.contains("w"):
		await _work(t, s)
	if only.contains("s"):
		await _alone(t, s)
	if only.contains("f"):
		await _fire(t, s, at)
	if only.contains("r"):
		await _road(t, s)


func _notes(t: Node) -> void:
	var bad := []
	var top := 0
	var n := 0
	var spent := 0
	for kind: String in Choir.SONGS:
		for song: Dictionary in Choir.SONGS[kind]:
			var long := Choir._long(Choir.score(song, 0))
			for part in 4:
				var q := Choir.score(song, part)
				n += 1
				if absf(Choir._long(q) - long) > 0.01 or long < 12.0 or long > 45.0:
					bad.append([kind, part, Choir._long(q)])
				for i in range(0, q.size(), 4):
					if q[i] < 900.0:
						top = maxi(top, int(q[i]))
						if q[i] < -14.0 or q[i] > 14.0 or q[i + 1] < 0.1:
							bad.append([kind, part, q[i], q[i + 1]])
			var t0 := Time.get_ticks_msec()
			var wave := BuiltoVoice.sing(Choir.score(song, 0), PackedFloat32Array([110.0, 1.0, 0.3, 0.3]), 5, Choir.RATE)
			spent = maxi(spent, Time.get_ticks_msec() - t0)
			if absf(wave.size() / 2.0 / Choir.RATE - long) > 0.1:
				bad.append([kind, "длина", wave.size()])
	t.ok(bad.is_empty() and n == 28, "партий %d, у песни все одной длины, верхняя нота %d: %s" % [n, top, bad])
	t.ok(spent < 400, "голос на всю песню лепится за %d мс" % spent)
	var own := {}
	for i in 40:
		own[hash(Choir.tune(i))] = true
	t.ok(own.size() == 40 and Choir.tune(7) == Choir.tune(7), "напев у каждого свой и всегда тот же")


func _work(t: Node, s: Squad) -> void:
	s.order({}, "log", true)
	C._next = 0.0
	var ok: bool = await t.till(func() -> bool: return not C.chants.is_empty() and float(C.chants[0].t0) < INF, 60.0)
	t.ok(ok, "за работой запели: %s" % [s.mates.map(func(m: Dictionary) -> String: return Choir.deed(s, s.person(m), m) if s.person(m) else "нет")])
	if not ok:
		return
	var c := C.chants[0]
	t.ok(c.men.size() >= 2 and c.men.all(func(e: Dictionary) -> bool: return (e.a as AudioStreamPlayer3D).playing), "одна песня на всех, %s, голосов %d" % [c.kind, c.men.size()])
	var q: Person = c.men[0].q
	t.ok(q.brain.label(q).contains(Lang.t("поёт")), "под взглядом: %s" % q.brain.label(q))
	t.ok(not c.men.any(func(e: Dictionary) -> bool: return C.hums.has(e.q)), "кто в хоре, своего не мурлычет")
	for m: Dictionary in s.mates:
		if s.person(m):
			s.person(m)._scare = 6.0
	ok = await t.till(func() -> bool: return C.chants.is_empty(), 6.0)
	t.ok(ok, "испугались - замолчали")
	await t.sec(1.5)
	t.ok(C.get_child_count() == C.hums.size(), "лишних голосов не осталось: %d" % C.get_child_count())
	for m: Dictionary in s.mates:
		if s.person(m):
			s.person(m)._scare = 0.0


func _alone(t: Node, s: Squad) -> void:
	C._next = INF
	s.order({}, "stone", true)
	var all := s.mates.duplicate()
	s.mates.assign([all[0]])
	C._own.clear()
	var q := s.person(all[0])
	var ok: bool = await t.till(func() -> bool:
		G.player.global_position = q.global_position + Vector3(3, 0.3, 3)
		C._own[q] = 0.0
		return C.hums.has(q) and is_instance_valid(C.hums[q].a) and (C.hums[q].a as AudioStreamPlayer3D).playing, 60.0)
	t.ok(ok, "один мурлычет своё: %s" % q.brain.label(q))
	s.mates.assign(all)


func _fire(t: Node, s: Squad, at: Vector3) -> void:
	G.sky.time = floorf(G.sky.time) + 0.80
	s.order({}, "stay", true)
	var f := G.fires.make(at + Vector3(0, 0.02, 0), "campfire")
	f.fuel = 600.0
	f.ignite()
	C._next = 0.0
	C._last = ""
	var ok: bool = await t.till(func() -> bool:
		G.player.global_position = at + Vector3(0, 0.4, 4.5)
		for i in s.mates.size():
			var q := s.person(s.mates[i])
			q._steps.clear()
			q.state = "sit"
			q.global_position = at + Vector3(cos(i), 0.05, sin(i)) * 2.2
		return C.chants.any(func(c: Dictionary) -> bool: return c.kind == "fire" and float(c.t0) < INF), 20.0)
	t.ok(ok, "у костра запели, час %.1f, %s" % [G.sky.hour(), s.mates.map(func(m: Dictionary) -> String: return Choir.deed(s, s.person(m), m))])


func _road(t: Node, s: Squad) -> void:
	G.sky.time = floorf(G.sky.time) + 1.46
	s.order({}, "follow", true)
	for m: Dictionary in s.mates:
		if s.person(m):
			s.person(m)._steps.clear()
	# Игрок ушёл вперёд: догоняют все вместе, и так несколько раз.
	var far := [0.0]
	var ok: bool = await t.till(func() -> bool:
		C._next = 0.0
		if far[0] < C._clock:
			far[0] = C._clock + 14.0
			var to: Vector3 = s.person(s.mates[0]).global_position + Vector3(22.0 * (1.0 if fmod(far[0], 28.0) < 14.0 else -1.0), 0, 6)
			G.player.global_position = Vector3(to.x, G.world.top(to.x, to.z) + 0.4, to.z)
		return C.chants.any(func(c: Dictionary) -> bool: return c.kind == "road" and float(c.t0) < INF), 90.0)
	t.ok(ok, "в дороге запели: %s" % [s.mates.map(func(m: Dictionary) -> Array: return [Choir.deed(s, s.person(m), m), s.person(m).state, s.person(m)._steps.size()] if s.person(m) else [])])
