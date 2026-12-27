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
	Engine.time_scale = 2.0
	var from: Array = men.map(func(q: Variant) -> Vector3: return (q as Person).global_position)
	print("    огонь ", (v.fire as Vector3).snappedf(0.1), " лес ", G.vec(c.at).snappedf(0.1), " игрок ", G.player.global_position.snappedf(0.1), " час %.2f" % G.sky.hour(), " жителей ", F.people.size(), " домов ", F.dwellings(v).size())
	# Восемь секунд, а не шесть: кому дом на прямой, тот сперва огибает его, и к лесу это почти не приближает.
	for i in 16:
		_tell(v, c, men, i * 0.5, from)
		await t.sec(0.5)
	_tell(v, c, men, 8.0, from)
	Engine.time_scale = 1.0
	# Сколько каждый прошёл к лесу, а не как далеко он от огня: кто вышел с другого края деревни, тот к этому мигу как раз идёт мимо костра.
	var way: Array = range(men.size()).map(func(i: int) -> float: return snappedf(G.flat((from[i] as Vector3) - G.vec(c.at)).length() - G.flat((men[i] as Node3D).global_position - G.vec(c.at)).length(), 0.1) if is_instance_valid(men[i]) else 0.0)
	t.ok(way.all(func(l: float) -> bool: return l > 6.0), "идут в лес: ближе к нему на %s м" % [way])
	t.ok(men.all(func(q: Variant) -> bool: return is_instance_valid(q) and q.brain is Lumber.Woodsman), "никого из артели по дороге не увели")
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


## Где каждый из артели и что его держит: до огня, до леса, сколько прошёл к лесу с начала.
func _tell(v: Dictionary, c: Dictionary, men: Array, sec: float, from: Array) -> void:
	var at := G.vec(c.at)
	for i in men.size():
		if not is_instance_valid(men[i]):
			print("    %4.1f с, %d: нет его" % [sec, i])
			continue
		var q: Person = men[i]
		var p := q.global_position
		var gone := G.flat((from[i] as Vector3) - at).length() - G.flat(p - at).length()
		print("    %4.1f с, %d: до огня %.1f, до игрока %.1f, к лесу прошёл %.1f; ход %.2f, «%s», разум %s, поручений %d%s; из дома %d%s, в дверях %s, заперт пол %s; дорога %s к %s, известна %s; у воды %d; застрял %d (%.1f), преграда %s; беседа %.1f, пауза %.1f, обход %.1f, поздоровался %.0f; коротко: ямы %s, стены %s; на полу %s, упёрся %s, над землёй %.2f" % [
			sec, i, G.flat(p - (v.fire as Vector3)).length(), p.distance_to(G.player.global_position), gone, G.flat(q.velocity).length(), q.state,
			(q.brain.get_script() as Script).get_global_name() if q.brain != null and (q.brain.get_script() as Script).get_global_name() != &"" else "есть" if q.brain != null else "нет",
			q._steps.size(), " (%s)" % q._steps[0].get("do", "") if not q._steps.is_empty() else "", q._way.size(), " %s" % q._way[0].snappedf(0.1) if not q._way.is_empty() else "", not q._gate.is_empty(), q._indoors,
			Array(q._path).map(func(o: Vector3) -> String: return "%.1f,%.1f" % [o.x - v.fire.x, o.z - v.fire.z]), "%.1f,%.1f" % [q._path_to.x - v.fire.x, q._path_to.z - v.fire.z] if q._path_to.is_finite() else "-", q._told == q._asked,
			q._bank.size(), q._path_v, q._stuck, not q._block.is_empty(), q._talk, q._pause, q._dodge, q._meet, Pits.short, Detour.short, q.is_on_floor(), q.is_on_wall(), p.y - G.world.top(p.x, p.z)])
