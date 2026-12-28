extends RefCounted
## Артель: рубят, носят, кладут; ошиблись с балками - крыша рушится, разбирают и строят заново.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 5.0)
	var v := {}
	v = load("res://tests/run_towns.gd").roomy(2, false, 8, ["wood"])
	var c: Vector3 = v.p
	await t.put(t.ground(c.x - 90, c.z) + Vector3(0, 1, 0))
	await t.sec(9.0)
	await t.put(t.ground(c.x - 14, c.z - 10) + Vector3(0, 1, 0))
	await t.sec(5.0)
	G.sky.time = floorf(G.sky.time) + 0.36
	print("    ", v.name, " ", v.style, " людей ", G.folk.people.size(), " домов ", G.folk.homes(v), " сделано ", v.done)
	# Дом без балок: проверяем, что расчёт нагрузок сам роняет крышу.
	v.work = 0.0
	G.folk.force = "house"  # какой дом на очереди, решает деревня, а здесь нужен жилой
	G.folk._start_next(v)
	G.folk.force = ""
	t.ok(v.done[-1] in ["house", "rich"] and not (v.queue as Array).is_empty(), "начат дом: %s, деталей %d" % [v.done[-1], v.queue.size()])
	var cr: Crew = v.crew
	for i in 60:
		cr.begin(v.done[-1])
		if v.flaw:
			break
		v.queue = v.plan.duplicate()
	t.ok(v.flaw and v.queue.size() < v.plan.size(), "артель пожалела балок: %d из %d" % [v.plan.size() - v.queue.size(), v.plan.size()])
	var s: Vector3 = v.site
	await t.put(t.ground(s.x + 10, s.z + 7) + Vector3(0, 0.5, 0))
	await t.aim(s + Vector3(0, 1.2, 0))
	var n0: int = v.queue.size()
	var saw := {}
	var shot := {}
	for i in 240:
		await t.sec(1.0)
		if i > 60 and saw.has("build") and v.queue.size() < n0:
			break
		for q in G.folk.people:
			if not q._steps.is_empty():
				saw[q._steps[0].do] = true
				if q._on and not shot.has(q._steps[0].do) or q._load.visible and not shot.has("carry"):
					var k: String = "carry" if q._load.visible else q._steps[0].do
					if not shot.has(k):
						shot[k] = true
						await t.put(t.ground(q.global_position.x + 3.2, q.global_position.z + 2.2) + Vector3(0, 0.4, 0))
						await t.aim(q.global_position + Vector3(0, 1.0, 0))
						await t.shot("c_" + k)
		if i % 20 == 19:
			print("    ", i + 1, " с: осталось ", v.queue.size(), " из ", n0, " запас ", snappedf(cr.pile, 0.1), " делали ", saw.keys())
	t.ok(saw.has("chop") and saw.has("drop") and saw.has("build"), "рубят, носят, кладут: %s" % [saw.keys()])
	t.ok(v.queue.size() < n0, "дом растёт: положено %d" % (n0 - v.queue.size()))
	# Досмотрим конец: запас даём сразу, чтобы не ждать десять минут.
	await t.put(t.ground(s.x + 10, s.z + 7) + Vector3(0, 0.5, 0))
	await t.aim(s + Vector3(0, 1.8, 0))
	while v.queue.size() > 3:
		G.folk._put(v, v.queue.pop_front())
	cr.pile = 30.0
	var parts := G.build.parts.size()
	for i in 480:
		await t.sec(0.5)
		if v.stage == "crash":
			break
	t.ok(v.stage == "crash", "последняя доска положена, крыша без балок")
	await t.sec(2.2)
	await t.shot("c_fall")
	for i in 20:
		await t.sec(0.5)
		if v.stage == "clear":
			break
	t.ok(v.stage == "clear" and v.queue.size() > 4, "крыша рухнула: заново класть %d деталей" % v.queue.size())
	await t.sec(1.0)
	await t.shot("c_rubble")
	for i in 130:
		await t.sec(1.0)
		cr.pile = maxf(cr.pile, 12.0)
		if v.stage != "clear":
			break
		if i % 20 == 0:
			print("    расчистка, %d с: обломков %d, заказов на груз %d, люди %s" % [i, cr._rubble(v.site, 9.0).size(), G.folk.freight.orders.filter(func(o: Variant) -> bool: return is_same(o.v, v)).size(), G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.kid).map(func(q: Person) -> String: return "%s %s%s" % [q.role, "груз " if G.folk.freight._jobs.has(q.get_instance_id()) else "", q._steps[0].do if not q._steps.is_empty() else q.state])])
	print("    стадия ", v.stage, " осталось ", v.queue.size(), " обломков ", cr._rubble(v.site, 9.0).size())
	if v.stage == "clear":
		print("    час %.1f, гроза %s, яма %s, прежний дом %s" % [G.sky.hour(), Folk.storm(), v.has("pit"), v.has("tear")])
		for b: LooseItem in cr._rubble(v.site, 9.0):
			print("      лежит %s x%d в %.1f м от середины, над землёй %.1f, занято %s" % [b.st.id, int(b.st.get("n", 1)), G.flat(b.global_position - v.site).length(), b.global_position.y - G.world.top(b.global_position.x, b.global_position.z), cr._taken.has(b.get_instance_id())])
		for q in G.folk.people:
			if is_instance_valid(q) and is_same(q.village, v):
				print("      %s %s, до стройки %.0f м, ждёт %.1f, тревога %s, путь %d, выход %d, шаги %s" % [q.role, q.state, G.flat(q.global_position - v.site).length(), q._t, not q.alarm.is_empty(), q._path.size(), q._way.size(), q._steps.map(func(e: Dictionary) -> String: return "%s %s" % [e.do, (e.go as Vector3).snappedf(0.1)])])
	t.ok(v.stage == "build" or v.stage == "", "обломки разобраны, дом чинят")
	if not (v.queue as Array).is_empty():
		G.folk._finish(v)
		v.stage = ""
		G.folk.built(v)
	await t.sec(1.0)
	var ids := PackedInt32Array(G.build.structure.near(s + Vector3(0, 1.5, 0), 8.0))
	var r: Dictionary = G.build.structure.solve(ids)
	t.ok(r.fall.size() + r.crack.size() < 3, "после переделки дом стоит: %d, %d" % [r.fall.size(), r.crack.size()])
	await t.aim(s + Vector3(0, 1.8, 0))
	await t.shot("c_house")
	# Семья.
	v.cradle = 0.95
	G.folk._kin(v, 0.1)
	t.ok((v.kids as Array).size() >= 1, "родился ребёнок: детей %d" % v.kids.size())
	var kid: Person = null
	for q in G.folk.people:
		if q.kid:
			kid = q
	t.ok(kid != null, "ребёнок бегает по деревне")
	if kid:
		await t.sec(1.0)
		await t.put(kid.global_position + Vector3(1.6, 0.3, 1.6))
		await t.aim(kid.global_position + Vector3(0, 0.6, 0))
		await t.shot("c_kid")
	var d: Dictionary = JSON.parse_string(JSON.stringify(G.folk.save()))
	t.ok(d.has("_era") and d.has(v.id), "деревня сохраняется")
