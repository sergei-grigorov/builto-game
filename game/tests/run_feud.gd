extends RefCounted
## Обиды, набег и путники. Буквы: f - обиды, w - война, t - путники.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only := a[-1] if a[-1].length() <= 3 and not a[-1].is_valid_int() else "fwt"
	var v: Dictionary = {}
	v = load("res://tests/run_towns.gd").alive(9)
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(8.0)
	t.ok(not G.folk.people.is_empty(), "деревня %s, людей %d, стиль %s" % [v.name, G.folk.people.size(), v.style])
	if only.contains("f"):
		await _feud(t, v)
	if only.contains("w"):
		await _war(t, v)
	if only.contains("t"):
		await _trek(t, v)


func _feud(t: Node, v: Dictionary) -> void:
	var P := G.player
	# Свой сруб в стороне от деревни.
	var c: Vector3 = v.p + Vector3(44, 0, 0)
	for i in 24:
		var p: Vector3 = v.p + Vector3(cos(i * 0.6), 0, sin(i * 0.6)) * (40.0 + i * 0.5)
		if G.world.water_level(p.x, p.z) < -900.0 and G.folk._slope(p, 4.0).y - G.folk._slope(p, 4.0).x < 0.8:
			c = p
			break
	c.y = G.world.top(c.x, c.z)
	await t.put(c + Vector3(0, 0.4, 6))
	for w in 2:
		for i in 6:
			G.build.add("log", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.16 + i * 0.3, w * 3.0)), Vector3(4, 0.32, 0.32), {"nail": true}, true)
	for i in 10:
		G.build.add("brick", Transform3D(Basis.IDENTITY, c + Vector3(4.0 + (i % 5) * 0.41, 0.1 + (i / 5) * 0.2, 0)), Vector3(0.4, 0.2, 0.2), {}, true)
	await t.sec(1.0)
	var q: Person = null
	for o in G.folk.people:
		if not o.kid and not o.woman and is_same(o.village, v) and not o.guest:
			q = o
	q.hurt(4.0, P.global_position, P)
	t.ok((v.feuds as Array).size() == 1, "обида записана: %s" % str(v.feuds))
	q._angry = 0.0
	for o in G.folk.people:
		o._angry = 0.0
	var n0 := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.folk == 0 and not p.data.has("sev") and p.hp > 0.0).size()
	# Отвернулись и ушли на 14 метров.
	var out: Vector3 = (c - (v.p as Vector3)) * Vector3(1, 0, 1)
	await t.put(c + out.normalized() * 15.0 + Vector3(0, 0.5, 0))
	P.yaw = atan2(-out.x, -out.z)
	P.pitch = 0.0
	v.feuds[0].next = 0.0
	G.folk.feud._tick = 0.0
	await t.sec(1.0)
	var bad: Person = G.folk.feud._busy
	t.ok(is_instance_valid(bad), "вредитель вышел: %s, %.0f м" % [bad.pname if bad else "-", bad.global_position.distance_to(c) if bad else 0.0])
	Engine.time_scale = 2.0
	for i in 60:
		t.calm(P.global_position)
		await t.sec(1.0)
		if i % 6 == 0 and is_instance_valid(bad) and bad.brain:
			print("      ", i, " до цели ", snappedf(Brain.to(bad, bad.brain.spot).length(), 0.1), " ударов ", bad.brain.hits, " осталось ", bad.brain.quota, " скор ", snappedf(bad.velocity.length(), 0.1), " бежит ", bad.brain.run, " замечен ", snappedf(bad.brain.noticed, 0.1), " задача ", bad.brain.task, " ", bad.state)
		if not is_instance_valid(bad) or bad.brain == null or bad.brain.quota <= 1:
			break
	Engine.time_scale = 1.0
	var n1 := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.folk == 0 and not p.data.has("sev") and p.hp > 0.0).size()
	t.ok(n1 < n0, "постройка пострадала: %d -> %d" % [n0, n1])
	if is_instance_valid(bad) and bad.brain:
		t.calm(bad.global_position)
		await t.put(bad.global_position + (bad.global_position - c).normalized() * 3.5 + Vector3(0, 0.4, 0))
		await t.aim(bad.global_position + Vector3(0, 1.0, 0))
		await t.sec(0.3)
		await t.shot("v_caught")
		await t.sec(1.4)
		t.ok(bad.brain == null or bad.brain.run, "заметил и убегает")
		if bad.brain:
			bad.brain.set("run", false)
			bad.brain.set("quota", 0)
			bad.set_physics_process(false)
			t.calm(bad.global_position)
			await t.put(bad.global_position + Vector3(1.2, 0.3, 0))
			P.bag.slots[0] = {"id": "bread", "n": 2}
			P.bag.sel = 0
			P.bag.touch()
			await t.aim(bad.global_position + Vector3(0, 1.1, 0))
			print("    ", t.names())
			await t.do("Помириться")
			bad.set_physics_process(true)
			await t.sec(0.5)
			t.ok((v.feuds as Array).is_empty(), "помирились хлебом: %s" % [v.feuds])


func _war(t: Node, v: Dictionary) -> void:
	var P := G.player
	var b: Dictionary = {}
	for q in G.folk.around(v.p, 2):
		if q != v and b.is_empty():
			b = q
	b.born = true
	b.pop = 9
	b.tier = 1
	v.tier = 0
	for o in G.folk.people:
		o._angry = 0.0
	await t.put(v.fire + Vector3(6, 0.6, 6))
	G.folk.war.declare(b, v, "проба")
	t.ok(G.folk.war.at_war(b, v), "вражда объявлена")
	G.folk.war.wars[0].next = 1e9
	G.folk.war.strike(b, v)
	await t.sec(1.0)
	var r: Dictionary = G.folk.war.raid
	t.ok(not r.is_empty() and (r.men as Array).size() >= 3, "набег: %d против %d" % [(r.get("men", []) as Array).size(), (r.get("foes", []) as Array).size()])
	if r.is_empty():
		return
	var dir: Vector3 = ((b.p as Vector3) - (v.p as Vector3)) * Vector3(1, 0, 1)
	var shots := 0
	var men: Array = r.men
	for i in 90:
		await t.sec(1.0)
		var m: Person = null
		for q: Variant in men:
			if is_instance_valid(q) and not q.dead:
				m = q
		if m and m.global_position.distance_to(v.fire) < 26.0 and shots < 3 and i % 3 == 0:
			P.global_position = m.global_position + dir.normalized().rotated(Vector3.UP, 1.2) * 6.0 + Vector3(0, 0.8, 0)
			P.global_position.y = G.world.top(P.global_position.x, P.global_position.z) + 0.3
			await t.aim(m.global_position + Vector3(0, 1.0, 0))
			await t.shot("v_war%d" % shots)
			shots += 1
		if i % 5 == 0:
			print("      ", i, " ", G.folk.war._alive(r.men).size(), "/", G.folk.war._alive(r.foes).size(), " до огня ", snappedf(m.global_position.distance_to(v.fire), 1.0) if m else "-")
		if G.folk.war.raid.is_empty():
			break
	t.ok(G.folk.war.raid.is_empty(), "бой закончен: %s, людей %d и %d, вражда %s" % ["захвачена" if v.has("lord") else "отбились", v.pop, b.pop, G.folk.war.at_war(b, v)])


func _trek(t: Node, v: Dictionary) -> void:
	var P := G.player
	for q in G.folk.people.duplicate():
		if q.guest:
			q.brain.done = true
	var tr := {}
	for q in G.folk.around(v.p, 3):
		if q != v and tr.is_empty():
			q.born = true
			tr = G.folk.trek.start(v, q)
	t.ok(not tr.is_empty(), "путники вышли: %s" % str(tr))
	if tr.is_empty():
		return
	tr.n = 3
	tr.at = 70.0
	await t.put(G.folk.trek.place(tr) + Vector3(5, 0.5, 4))
	await t.sec(3.0)
	var men: Array = G.folk.trek._men.get(tr.id, [])
	var was := float(tr.at)
	t.ok(men.size() == 3, "идут трое")
	var way := []
	for i in 6:
		await t.sec(1.0)
		if not men.is_empty() and is_instance_valid(men[0]):
			var m: Person = men[0]
			way.append("%d с: прошли %.1f, стоит %s, %s, ход %.1f, до игрока %.1f, упирался %.1f, отвернул %.1f, разговор %.1f, тревога %s, шаги %d" % [i + 1, float(tr.at) - was, m.global_position.snappedf(0.1), m.state, G.flat(m.velocity).length(), m.global_position.distance_to(P.global_position), m._stuck, m._veer, m._talk, m.alarm.get("do", "-"), m._steps.size()])
	if float(tr.at) <= was + 4.0:
		for l: String in way:
			print("      ", l)
	t.ok(float(tr.at) > was + 4.0, "прошли %.1f м" % (float(tr.at) - was))
	await t.put(G.folk.trek.place(tr) + Vector3(4.5, 0.5, 4))
	await t.aim((men[0] as Person).global_position + Vector3(0, 1, 0))
	print("    ", t.names())
	await t.shot("v_trek")
	G.sky.time = floorf(G.sky.time) + 0.82
	await t.sec(12.0)
	t.ok(G.folk.trek._camps.has(tr.id), "лагерь на ночь")
	if G.folk.trek._camps.has(tr.id):
		var c: Dictionary = G.folk.trek._camps[tr.id]
		await t.put((c.at as Vector3) + Vector3(-2.0, 0.5, 4.6))
		await t.aim((c.at as Vector3).lerp(c.hut, 0.5) + Vector3(0, 0.7, 0))
		await t.sec(1.0)
		await t.shot("v_camp")
	G.sky.time = floorf(G.sky.time) + 1.28
	# Перед дорогой костёр заливают: на это путникам даётся до пятнадцати секунд, см. Trek._leave.
	await t.till(func() -> bool: return not G.folk.trek._camps.has(tr.id), 22.0)
	t.ok(not G.folk.trek._camps.has(tr.id), "утром снялись")
