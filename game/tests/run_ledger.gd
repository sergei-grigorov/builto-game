extends RefCounted
## Учёт: взял из запаса и бросил дело на полдороге - вернулось ровно столько, сколько взял; сохранился с ношей в руках - она в запасе.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	_rule()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	await _orders()
	await _carcass()


## Об одной ноше помнят два шага: возврат один. Привязанное к разным вещам - разное, хотя движок так не считает.
func _rule() -> void:
	var n := [0, 0]
	var one := func() -> void: n[0] += 1
	var by := func(d: Dictionary) -> void: n[1] += int(d.k)
	var a := {"k": 1}
	var b := {"k": 10}
	Person.undo([{"undo": one}, {}, {"undo": one}, {"undo": by.bind(a)}, {"undo": by.bind(b)}])
	T.ok(n[0] == 1 and n[1] == 11, "возврат один на ношу и свой у каждой вещи: %d, %d" % [n[0], n[1]])
	var keep := [{"undo": by.bind(a)}]
	Person.undo(keep + [{"undo": by.bind(b)}], keep)
	T.ok(n[1] == 21, "оставленный шаг не тронут, остальные вернулись: %d" % n[1])


## Чего сколько: в запасе, в руках и в недоделанном плоту.
func _all(s: Squad, hands := true) -> Dictionary:
	var out := {}
	var held := s.in_hand() if hands else {}
	for id: String in ["log", "rope", "cannon", "plank", "fiber"]:
		out[id] = s.count(id) + int(held.get(id, 0))
	out.log += (s.plot.get("logs", []) as Array).size()
	return out


func _orders() -> void:
	var s := G.folk.squad
	var P := G.player
	var w := Vector3.INF
	for i in 3000:
		var p := P.global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 9.0
		if Exodus.land(p.x, p.z) and Squad.bank_of(p, 9.0) != Vector3.INF:
			w = Vector3(p.x, G.world.top(p.x, p.z), p.z)
			break
	P.set_physics_process(false)
	P.global_position = w + Vector3(0, 9, 0)
	await T.sec(6.0)
	s.mates.clear()
	var cr: RefCounted = load("res://tests/run_crossing.gd").new()
	cr.T = T
	cr._hire(s, 3, w)
	await T.sec(1.0)
	for q: Array in [["плот с пушкой", "raft", func() -> void: RaftOrder.lay(s, true)], ["заготовка киля", "make", func() -> void: s.prepare({"id": "keel", "n": 1, "k": 3}, w)], ["шлюпка", "boats", Callable()], ["ящики", "stock", Callable()]]:
		s.depot = w
		s.plot = {}
		s.goal = {}
		s.store = {"log": 30, "rope": 6, "cannon": 1, "bread": 40, "plank": 60, "fiber": 40}
		if q[1] == "raft":
			s.store.erase("plank")
		if (q[2] as Callable).is_valid():
			q[2].call()
		s.order({}, q[1], true)
		var was := _all(s)
		Engine.time_scale = 3.0
		if q[1] == "boats":
			# Материал уходит в саму стройку сразу: сверяем запас с тем, что лежит у шлюпки.
			was = _all(s, false)
			var no := BoatOrder.lay(s, w)
			var got: bool = no == "" and not s.skiff.is_empty()
			print("      приказ на шлюпку: ", no if no != "" else "взялись")
			var spent: Array = BoatOrder.NEED.keys().filter(func(id: String) -> bool: return s.count(id) != int(was.get(id, 0)) - int(BoatOrder.NEED[id]))
			T.ok(got and spent.is_empty(), "шлюпка: заложена, из запаса ушло ровно по чертежу %s" % [spent])
			var part := float(s.skiff.get("on", 0)) / maxf(1.0, BoatOrder.parts(s.skiff).size()) if got else 1.0
			s.order({}, "stay", true)
			BoatOrder.drop(s)
			await T.sec(0.3)
			var lost: Array = BoatOrder.NEED.keys().filter(func(id: String) -> bool: return s.count(id) < int(was.get(id, 0)) - ceili(int(BoatOrder.NEED[id]) * part) or s.count(id) > int(was.get(id, 0)))
			T.ok(lost.is_empty() and s.skiff.is_empty(), "шлюпка: бросили - вернулось всё, чего ещё не прибили %s" % [lost])
			continue
		var had: bool = await T.till(func() -> bool: return not s.in_hand().is_empty(), 25.0)
		if q[1] == "raft":
			# Дождаться самой пушки: два шага помнят о ней.
			had = await T.till(func() -> bool: return s.in_hand().has("cannon"), 90.0)
			was.log -= 0 if s.plot.has("v") else 0
		Engine.time_scale = 1.0
		var held := s.in_hand()
		var now := _all(s, true)
		var saved: Dictionary = s.save().store
		var after := {}
		for id: String in ["cannon", "plank", "rope", "fiber", "log"]:
			after[id] = s.count(id) + int(held.get(id, 0))
		s.order({}, "stay", true)
		await T.sec(0.3)
		var bad := held.keys().filter(func(id: String) -> bool: return s.count(id) != int(after.get(id, s.count(id))))
		T.ok(had and bad.is_empty(), "%s: в руках %s, бросили - вернулось столько же%s" % [q[0], held, "" if bad.is_empty() else ", лишнее или пропало: %s" % [bad.map(func(id: String) -> String: return "%s %d вместо %d" % [id, s.count(id), int(after[id])])]])
		T.ok(held.keys().all(func(id: String) -> bool: return int(saved.get(id, 0)) == int(after.get(id, 0)) if after.has(id) else true), "%s: в записи ноша лежит в запасе" % q[0])
		if q[1] != "raft":
			T.ok(["log", "plank", "rope"].all(func(id: String) -> bool: return int(now[id]) <= int(was[id]) + 12), "%s: из воздуха ничего не взялось: %s" % [q[0], now])
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.plot = {}
	P.set_physics_process(true)


## Нёс тушу к вертелу и испугался: туша на земле одна.
func _carcass() -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	await T.stand(T.ground(v.p.x + 12.0, v.p.z) + Vector3(0, 0.4, 0))
	await T.sec(3.0)
	var men := G.folk.people.filter(func(o: Person) -> bool: return is_instance_valid(o) and o.brain == null and not o.kid)
	if men.is_empty():
		T.ok(false, "в деревне никого")
		return
	var q: Person = men[0]
	var c := G.fauna.add("rabbit", q.global_position + Vector3(1, 0.5, 0))
	var st := c.as_load()
	G.fauna.list.erase(c)
	c.queue_free()
	var before := G.fauna.list.size()
	q.assign(Kitchen.roast(q, null, q.global_position + Vector3(2, 0, 0), st, null, func(_p: String) -> void: pass, func(_n: int) -> void: pass))
	q._drop_steps()
	var after := G.fauna.list.size()
	T.ok(after - before == 1, "туша легла на землю одна: %d" % (after - before))
