extends RefCounted
## Лесоповал: лагерь в лесу, куча растёт, ночлег, сплав домой; гости по реке.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	var F := G.folk
	var v: Dictionary = {}
	for q in F.around(G.player.global_position, 2):
		if q.style in ["wood", "stone"] and v.is_empty():
			v = q
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(5.0)
	v.pop = maxi(int(v.pop), 8)
	F._people(v)
	await t.sec(1.0)
	var f := Lumber.forest(v)
	t.ok(not f.is_empty(), "лес найден: %.0f м, водой: %s" % [G.flat(f.get("at", v.p)).distance_to(G.flat(v.p)), not (f.get("way", {}) as Dictionary).is_empty()])
	var c := F.lumber.start(v)
	t.ok(not c.is_empty() and (F.lumber._men.get(c.id, []) as Array).size() == int(c.n), "ушли из деревни: %d" % int(c.get("n", 0)))
	if c.is_empty():
		return
	var men: Array = F.lumber._men[c.id]
	var wood: Vector3 = f.get("at", v.p)
	var was: float = G.flat((men[0] as Node3D).global_position).distance_to(G.flat(wood))
	Engine.time_scale = 2.0
	await t.sec(6.0)
	# Не от огня: кто вышел с дальнего края деревни, тот сперва идёт мимо него.
	var d: float = was - G.flat((men[0] as Node3D).global_position).distance_to(G.flat(wood))
	Engine.time_scale = 1.0
	t.ok(d > 6.0, "идут в лес: ближе к нему на %.0f м" % d)
	var at := G.vec(c.at)
	await t.put(at + Vector3(7, 1, 7))
	await t.sec(6.0)
	men = F.lumber._men.get(c.id, [])
	for q: Person in men:
		if q.global_position.distance_to(at) > 20.0:
			q.global_position = at + Vector3(2, 0.5, 1)
	t.ok(F.exodus._seen.has(c.stop), "лагерь стоит")
	men = F.lumber._men.get(c.id, [])
	t.ok(men.filter(func(q: Variant) -> bool: return is_instance_valid(q)).size() == int(c.n), "все на месте: %d из %d" % [men.filter(func(q: Variant) -> bool: return is_instance_valid(q)).size(), int(c.n)])
	c.logs = 3.0
	Engine.time_scale = 3.0
	for i in 60:
		await t.sec(3.0)
		if float(c.logs) > 4.5:
			break
		if G.sky.hour() > 17.0:
			G.sky.time -= 0.3
	Engine.time_scale = 1.0
	t.ok(float(c.logs) > 4.5, "сами валят и носят: %.0f" % float(c.logs))
	await Y._look(t, at + Vector3(0, 0.8, 0), Vector3(7, 4.5, 7), "lu_camp")
	G.sky.time = floorf(G.sky.time) + 0.93
	for i in 40:
		await t.sec(1.0)
		if men.all(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).state == "sleep"):
			break
	for q: Variant in men:
		if is_instance_valid(q):
			print("    ", q.state, " шагов ", q._steps.size(), " ", q._steps[0].get("do", "") if not q._steps.is_empty() else "", " до огня %.1f" % q.global_position.distance_to(at), " час %.1f" % G.sky.hour(), " late %.1f" % (float(q.brain._late) if q.brain != null and "_late" in q.brain else -1.0), " лежанок ", (F.exodus._seen.get(c.stop, {}).get("ids", []) as Array).filter(func(k: int) -> bool: return G.build.parts.has(k) and G.build.parts[k].item == "bedroll").size(), " ", c.stage)
	print("    ночью: ", men.map(func(q: Variant) -> String: return (q as Person).state if is_instance_valid(q) else "-"))
	t.ok(men.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).state == "sleep"), "ночуют в лагере")
	G.sky.time = floorf(G.sky.time) + 1.4
	c.logs = 30.0
	await t.sec(3.0)
	t.ok(c.stage == "haul", "набрали, везут домой")
	if c.has("a"):
		for i in 30:
			await t.sec(1.0)
			var r: Array = men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person)._steps.is_empty() and (q as Person)._steps[0].has("ride"))
			if not r.is_empty():
				await t.sec(2.0)
				if is_instance_valid(r[0]):
					await Y._look(t, (r[0] as Node3D).global_position + Vector3(0, 0.8, 0), Vector3(5, 3, 5), "lu_raft")
				t.ok(true, "сплавляют на плотах")
				break
	await t.put(at + Vector3(-140, 1, 0))
	v.pile = 0.0
	for i in 40:
		G.sky.time += 0.01
		await t.sec(0.2)
		if not c in F.lumber.list:
			break
	# Игрок рядом с дорогой - последний отрезок идут ногами, это не по часам.
	Engine.time_scale = 4.0
	await t.till(func() -> bool: return not c in F.lumber.list, 300.0)
	Engine.time_scale = 1.0
	var got: float = (v.crew as Crew).pile if is_instance_valid(v.get("crew")) else float(v.pile)
	t.ok(not c in F.lumber.list and got > 20.0 and not v.has("cut"), "дома брёвен прибавилось: %.0f" % got)
	var e: Dictionary = F.save()
	t.ok(e.has("_lumber"), "пишется в сохранение")
