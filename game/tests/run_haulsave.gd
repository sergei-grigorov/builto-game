extends RefCounted
## Запись и загрузка посреди дальней ходки, у отряда и у деревни: люди те же, брёвна не пропали и не удвоились, ходка доходит до конца.


## Записать мир, закрыть и открыть заново.
func _reload(t: Node, seed_v: int) -> void:
	var dir := Saver.create("Ходка", seed_v)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	Engine.time_scale = 1.0
	t.P = null
	await t.game.dispose()
	await t.sec(0.3)
	await t.begin(seed_v, dir, rules)
	G.opt.tips = false
	G.sky.set_weather("clear", 99.0)
	G.saver.path = ""
	Saver.erase(dir)


## Все брёвна отряда: в запасе, на плечах, в ходках и уже распиленные.
func _wood(s: Squad) -> int:
	return s.count("log") + roundi(s.count("plank") / 6.0) + int(s.in_hand().get("log", 0)) + s.trips.list.reduce(func(a: int, x: Dictionary) -> int: return a + int(x.got), 0)


func _night() -> void:
	var h := G.sky.hour()
	if h > 20.6 or h < 5.0:
		G.sky.time = floorf(G.sky.time) + (1.0 if h > 20.6 else 0.0) + 0.236


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 99.0)
	G.sky.time = 3.33
	var v: Dictionary = {}
	for q in G.folk.around(G.player.global_position, 2):
		if q.style == "wood" and v.is_empty():
			v = q
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(5.0)
	v.pop = maxi(int(v.pop), 8)
	G.folk._people(v)
	# Отряд у края деревни, рядом ни деревца.
	var c: Vector3 = v.p + Vector3(14, 0, 14)
	c.y = G.world.top(c.x, c.z)
	for i in range(-6, 7):
		for j in range(-6, 7):
			for it: Dictionary in G.flora.items_of(Flora.cell(c + Vector3(i * Flora.CELL, 0, j * Flora.CELL))):
				if FloraDefs.LIST[it.k].t == "tree":
					G.flora.remove(it, 0)
	for b in G.loose.get_children():
		b.queue_free()
	var s := G.folk.squad
	s.depot = c
	for i in 5:
		s.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб"][i], "trade": "wood", "role": "", "job": "stay", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "post": G.arr(c), "at": G.arr(c + Vector3(i, 0.5, 2))})
	s.store = {"bread": 200}
	await t.sec(3.0)
	s.order({}, "log", true)
	var cut := G.folk.lumber.start(v)
	t.ok(not cut.is_empty(), "лесорубы деревни ушли")
	Engine.time_scale = 5.0
	for i in 700:
		await t.sec(1.0)
		_night()
		if not s.trips.list.is_empty() and s.trips.list[0].stage == "cut" and int(s.trips.list[0].got) >= 3:
			break
	t.ok(not s.trips.list.is_empty() and int(s.trips.list[0].got) >= 3, "отряд в лесу, рубит")
	if s.trips.list.is_empty():
		return
	for stage: String in ["рубят", "несут"]:
		if stage == "несут":
			for i in 900:
				await t.sec(1.0)
				_night()
				if s.trips.list.is_empty() or s.trips.list[0].stage == "back" and s.trips._men(s.trips.list[0]).any(func(m: Dictionary) -> bool: return s.person(m) != null):
					break
			if s.trips.list.is_empty():
				t.ok(false, "несут домой на глазах")
				break
		var o: Dictionary = s.trips.list[0]
		var was := [s.mates.size(), s.trips._men(o).size(), _wood(s), int(o.want), G.folk.lumber.list.size(), float(cut.logs), int(v.pop)]
		var id: String = v.id
		var no: int = cut.id
		print("   до: запас %s, на плечах %s, в ходках %s" % [s.store, s.in_hand(), s.trips.list.map(func(x: Dictionary) -> int: return int(x.got))])
		await _reload(t, seed_v)
		s = G.folk.squad
		print("   после: запас %s, на плечах %s, в ходках %s" % [s.store, s.in_hand(), s.trips.list.map(func(x: Dictionary) -> int: return int(x.got))])
		v = G.folk.villages[id]
		var same := G.folk.lumber.list.filter(func(x: Dictionary) -> bool: return int(x.id) == no)
		Engine.time_scale = 5.0
		await t.sec(6.0)
		t.ok(s.mates.size() == was[0], "%s: людей в отряде %d из %d" % [stage, s.mates.size(), was[0]])
		t.ok(not s.trips.list.is_empty() and s.trips._men(s.trips.list[0]).size() == was[1] or stage == "несут", "%s: в ходке столько же" % stage)
		var now := _wood(s)
		print("   пожили: запас %s, на плечах %s, в ходках %s" % [s.store, s.in_hand(), s.trips.list.map(func(x: Dictionary) -> int: return int(x.got))])
		t.ok(now >= int(was[2]) and now <= int(was[2]) + 3 * int(was[1]), "%s: брёвна отряда целы: было %d, стало %d" % [stage, was[2], now])
		if int(was[4]) > 0 and not same.is_empty():
			cut = same[0]
			t.ok(float(cut.logs) >= float(was[5]) - 0.01, "%s: брёвна деревни целы: было %.1f, стало %.1f" % [stage, was[5], float(cut.logs)])
		else:
			t.ok(int(was[4]) == 0 or cut.is_empty(), "%s: ходка деревни не потерялась" % stage)
		var count := {}
		for q in G.folk.people:
			if is_instance_valid(q) and not q.is_queued_for_deletion() and is_same(q.village, v):
				count[q.index] = int(count.get(q.index, 0)) + 1
		t.ok(count.values().all(func(n: int) -> bool: return n == 1) and int(v.pop) == int(was[6]), "%s: в деревне никто не раздвоился и не пропал" % stage)
	# До конца: отряд дома, брёвна в запасе.
	s.order({}, "stay", true)
	for m: Dictionary in s.mates:
		if m.has("haul_away"):
			m.job = "log"
	for i in 2600:
		await t.sec(1.0)
		_night()
		for m: Dictionary in s.mates:
			if not m.has("haul_away"):
				m.job = "stay"  # вернулся - в новую ходку не идёт
				m.post = G.arr(s.depot)
		if s.trips.list.is_empty() and not cut in G.folk.lumber.list:
			break
	Engine.time_scale = 1.0
	t.ok(s.trips.list.is_empty() and s.count("log") >= 3, "отряд донёс: брёвен %d" % s.count("log"))
	t.ok(not s.mates.any(func(m: Dictionary) -> bool: return m.has("haul_away")), "все вернулись")
	t.ok(not cut in G.folk.lumber.list and (not v.has("cut") or int(v.cut) != int(cut.id)), "лесорубы деревни дома")
