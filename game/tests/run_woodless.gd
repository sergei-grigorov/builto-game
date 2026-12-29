extends RefCounted
## Деревня с вырубленной округой: лесорубы уходят дальше, возвращаются ногами с брёвнами, стройка идёт, никто не пропадает.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 99.0)
	G.sky.time = 3.36
	var F := G.folk
	var P := G.player
	var v: Dictionary = {}
	v = load("res://tests/run_towns.gd").alive(8, func(q: Dictionary) -> bool: return q.style == "wood" and Fate.birth(q) == 1)  # хутору расти некуда
	t.ok(not v.is_empty(), "деревянная деревня нашлась")
	if v.is_empty():
		return
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(5.0)
	v.pop = maxi(int(v.pop), 8)
	F._people(v)
	for i in range(-6, 7):
		for j in range(-6, 7):
			for it: Dictionary in G.flora.items_of(Flora.cell(v.p + Vector3(i * Flora.CELL, 0, j * Flora.CELL))):
				if FloraDefs.LIST[it.k].t == "tree":
					G.flora.remove(it, 0)
	await t.sec(2.0)
	var crew: Crew = v.crew
	crew.pile = 0.0
	v.work = 9.0
	var pop := int(v.pop)
	var done := (v.done as Array).size()
	var from := G.sky.time
	var ids := {}
	var back := 0
	var brought := 0.0
	var cut := {}
	var close := 1e9
	var seen := {}
	var folk := {}  # номер -> возраст: кого и когда не стало
	var gone := []
	Engine.time_scale = 8.0
	for i in 6000:
		await t.sec(1.0)
		F.war.wars.clear()  # набег соседей - другое дело: здесь смотрят, прокормит ли себя деревня лесом
		P.food = 100.0
		P.thirst = 100.0
		var h := G.sky.hour()
		if h > 20.8 or h < 5.0:
			G.sky.time = floorf(G.sky.time) + (1.0 if h > 20.8 else 0.0) + 0.235
		for c: Dictionary in F.lumber.list:
			if c.v == v.id:
				ids[c.id] = c
				for q: Variant in F.lumber._men.get(c.id, []):
					if is_instance_valid(q) and not seen.has((q as Object).get_instance_id()):
						seen[(q as Object).get_instance_id()] = true
						if c.stage == "haul":
							close = minf(close, (q as Person).global_position.distance_to(P.global_position))
		for id: int in ids:
			if not ids[id] in F.lumber.list and not cut.has(id):
				cut[id] = true
				back += 1
				brought += float(ids[id].logs)
				print("   вернулись, брёвен %d, день %.2f, вблизи %s, куча %.0f, построек %d, осталось деталей %d" % [int(ids[id].logs), G.sky.time - from, ids[id].has("near"), crew.pile, (v.done as Array).size(), (v.queue as Array).size()])
		var now := {}
		for r: Dictionary in v.kin:
			now[int(r.i)] = Kin.age(r)
		for k: int in folk:
			if not now.has(k):
				var trip := F.lumber.list.any(func(c: Dictionary) -> bool: return c.v == v.id and k in (c.who as Array).map(func(x: Variant) -> int: return int(x)))
				gone.append([k, folk[k], trip])
				print("   не стало %d, возраст %.1f (старость с %.1f, срок с %.1f), в лесу %s, голод %s" % [k, float(folk[k]), Kin.OLD, Kin.LAST, trip, Larder.hungry(v)])
		folk = now
		if i % 200 == 0:
			print("   день %.2f жителей %d построек %d деталей %d куча %.0f ушли %s" % [G.sky.time - from, int(v.pop), (v.done as Array).size(), (v.queue as Array).size(), crew.pile, v.has("cut")])
		if G.sky.time - from > 9.0 or back >= 3 and (v.done as Array).size() >= done + 2:
			break
	Engine.time_scale = 1.0
	print("   от зверей погибли: ", F.defend.lost, ", тревог ", F.defend.raids)
	t.ok(back >= 1, "ходили за лесом и вернулись: %d" % back)
	t.ok(brought >= Lumber.EACH, "принесли брёвен: %.0f" % brought)
	t.ok((v.done as Array).size() > done, "деревня растёт: построек было %d, стало %d" % [done, (v.done as Array).size()])
	gone = gone.slice(mini(gone.size(), F.defend.lost.filter(func(e: Dictionary) -> bool: return e.v == v.id).size()))  # кого задрал зверь, того лес не губил: этим занят defend
	t.ok(gone.all(func(g: Array) -> bool: return float(g[1]) >= Kin.LAST and not g[2]) and int(v.pop) >= 4, "никто не сгинул в лесу и до срока: было %d, стало %d, не стало %d" % [pop, int(v.pop), gone.size()])
	t.ok(close > 40.0, "возвращаются издали: ближе %.0f м не появлялись" % close)
	var twice := {}
	for q in F.people:
		if is_instance_valid(q) and not q.is_queued_for_deletion() and is_same(q.village, v):
			twice[q.index] = int(twice.get(q.index, 0)) + 1
	for q in F.people:
		if is_instance_valid(q) and not q.is_queued_for_deletion() and is_same(q.village, v) and int(twice[q.index]) > 1:
			print("    двое под №%d: %s, %s, %s, разум %s, дело %s, пришлый %s, ребёнок %s, в семьях %s, до огня %.0f, до игрока %.0f" % [q.index, q.pname, q.role, q.state, q.brain.label(q).replace("\n", " ") if q.brain else "-", q._steps[0].do if not q._steps.is_empty() else "-", q.guest, q.kid, not Kin.rec(v, q.index).is_empty(), G.flat(q.global_position - v.fire).length(), q.global_position.distance_to(P.global_position)])
	t.ok(twice.values().all(func(n: int) -> bool: return n == 1), "никто не раздвоился: %s" % [twice.keys().filter(func(k: int) -> bool: return int(twice[k]) > 1)])
