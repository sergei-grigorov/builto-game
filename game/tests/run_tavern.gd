extends RefCounted
## Таверна, вытрезвитель, помост: стоят ли сами, люди вечером, кружки и хмель, приговор и выкуп.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var F := G.folk
	var P := G.player
	var T := F.tavern
	var v: Dictionary = {}
	v = load("res://tests/run_towns.gd").roomy(3)
	await t.put(v.p + Vector3(30, 1, 0))
	await t.sec(7.0)
	v.pop = 14
	(v.queue as Array).clear()
	F.era = {"brick": true, "iron": true, "tiles": true}
	for k: String in ["pub", "sober", "block"]:
		F.force = k
		F._start_next(v)
		F.force = ""
		var made: Array = (v.queue as Array).map(func(q: Array) -> Vector3: return (q[1] as Transform3D).origin)
		F._finish(v)
		var at := G.vec(v.plots[-1])
		await t.put(at + Vector3(14, 1.0, 0))
		await t.sec(8.0)
		var up := 0
		for p: Vector3 in made:
			for id in G.build.structure.near(p, 0.3):
				if G.build.parts.has(id):
					up += 1
					break
		t.ok(made.size() > 30 and up > made.size() * 0.93, "%s: деталей %d, стоит %d" % [k, made.size(), up])
	var pub := Tavern._frame(v.pubs[0])
	await Y._look(t, pub * Vector3(0, 1.8, -2.0), pub.basis * Vector3(1.6, 0.6, -5.0), "tv_front")
	F._people(v)
	# Вечер.
	G.sky.time = floorf(G.sky.time) + 0.78
	await t.put(pub * Vector3(0.0, 0.4, -4.4))
	for i in 150:
		await t.sec(1.0)
		var on := Tavern.guests(pub).filter(func(q: Person) -> bool: return not (q.brain as Tavern.Guest).inn).size()
		if Tavern.guests(pub).size() - on >= 5 or i >= 60 and on == 0:  # кто ещё в дороге, того ждут
			break
	var sit := Tavern.guests(pub).filter(func(q: Person) -> bool: return (q.brain as Tavern.Guest).inn)
	var halls := Tavern.halls(v)
	var every := 0
	var works := 0
	for a: Array in halls:
		var n := Tavern.guests(Tavern._frame(a)).size()
		every += n
		works += int(Tavern._stands(v, a))
		print("    заведение %s, стоит %s, гостей и идущих %d" % [a[0], Tavern._stands(v, a), n])
	if sit.size() < 5:
		for q: Variant in F.people:
			if is_instance_valid(q) and is_same((q as Person).village, v):
				var b: Brain = q.brain
				print("    житель %s, %s, %s, разум %s, дело %s, ребёнок %s, пришлый %s, до двери %.1f м%s" % [q.pname, q.role, q.state, (b.get_script() as Script).get_global_name() if b and (b.get_script() as Script).get_global_name() != &"" else "-" if b == null else b.label(q).get_slice("\n", 0), q._steps[0].do if not q._steps.is_empty() else "-", q.kid, q.guest, G.flat(q.global_position - pub * Vector3(-0.05, 0, -4.5)).length(), ", место %d, внутри %s, уходит %s" % [b.seat, b.inn, b.leaving] if b is Tavern.Guest else ""])
	# В городе с двумя тавернами вечер делят на две: тогда считают обе.
	t.ok(sit.size() >= 4 or works > 1 and sit.size() >= 2 and every >= 4, "гости за столами: %d, во всех %d тавернах %d" % [sit.size(), works, every])
	var host: Person = T._men[v.id].get("host0")
	t.ok(is_instance_valid(host), "хозяин за стойкой")
	await t.sec(8.0)
	await Y._look(t, pub * Vector3(0.6, 1.0, 0.6), pub.basis * Vector3(-0.9, 0.9, -3.0), "tv_pub")
	await Y._look(t, pub * Vector3(-2.3, 0.95, -0.6), pub.basis * Vector3(2.6, 0.7, 0.9), "tv_table")
	G.sky.time = floorf(G.sky.time) + 0.89
	await t.sec(1.5)
	await Y._look(t, pub * Vector3(-0.4, 1.35, 0.4), pub.basis * Vector3(2.9, 0.35, -2.7), "tv_lamp")
	P.set_physics_process(true)
	P.global_position = pub * Vector3(1.0, 0.3, 0.2)
	P.reset_physics_interpolation()
	await t.sec(1.0)
	P.bag.gain({"id": "coin", "n": 90})
	var acts := func() -> Array:
		P.acts.list.clear()
		host.brain.options(P.acts, host)
		return P.acts.list
	print("    ", (acts.call() as Array).map(func(q: Dictionary) -> String: return q.n))
	t.ok(P.acts.list.size() == 5, "у хозяина пять дел: %d" % P.acts.list.size())
	P.food = 30.0
	var c0: int = P.bag.count("coin")
	(P.acts.list[1].fn as Callable).call()
	await t.till(func() -> bool: return P.food > 70.0, 12.0)
	acts.call()
	t.ok(P.food > 70.0 and P.bag.count("coin") == c0 - 4, "поел: сытость %.0f" % P.food)
	(P.acts.list[2].fn as Callable).call()
	var r0 := int(v.rep)
	(P.acts.list[3].fn as Callable).call()
	t.ok(int(v.rep) == r0 + 3, "угостил всех")
	t.ok(await t.till(func() -> bool: return (host.brain as Tavern.Host).round.is_empty() and (host.brain as Tavern.Host)._by == Vector3.INF, 90.0), "обнёс всех и вернулся за стойку")
	t.ok((acts.call() as Array).size() == 4, "второй раз сегодня нельзя")
	for k in 2:
		acts.call()
		var was_ := P.drunk
		(P.acts.list[0].fn as Callable).call()
		await t.till(func() -> bool: return P.drunk > was_ + 0.2, 12.0)
	var d0 := P.drunk
	await t.sec(6.0)
	t.ok(d0 > 0.5 and P.drunk < d0, "хмель: %.2f -> %.2f" % [d0, P.drunk])
	P.drunk = 0.05
	await t.sec(10.0)
	t.ok(P.drunk < 0.05, "выветрился: %.2f" % P.drunk)
	var day: int = G.sky.day()
	for i in 4:
		T.drink(v)
	await t.sec(6.0)
	var sob := Tavern._frame(v.sober)
	t.ok(G.sky.day() == day + 1 and P.global_position.distance_to(sob.origin) < 3.0, "проснулся в вытрезвителе, %.1f ч" % G.sky.hour())
	await t.sec(3.0)
	var nurse: Variant = T._men[v.id].get("nurse")
	t.ok(is_instance_valid(nurse), "смотритель на месте")
	# Ночь с местными.
	for i in 6:
		G.sky.time = floorf(G.sky.time) + 1.93
		T._t = 0.0
		await t.sec(1.0)
		if is_instance_valid(T._men[v.id].get("bed1")):
			break
	t.ok(is_instance_valid(T._men[v.id].get("bed0")), "местные отсыпаются")
	await t.sec(2.0)
	G.sky.time = floorf(G.sky.time) + 1.33
	await t.sec(1.0)
	await Y._look(t, sob * Vector3(0.2, 0.7, 0.7), sob.basis * Vector3(-0.6, 1.3, -2.2), "tv_sober")
	await Y._look(t, sob * Vector3(0, 1.4, -2.0), sob.basis * Vector3(1.2, 0.6, -4.0), "tv_sober2")
	# Площадь.
	G.sky.time = floorf(G.sky.time) + 0.48
	var blk := Tavern._frame(v.block)
	await t.put(blk * Vector3(2.0, 0.8, -8.0))
	await t.sec(3.0)
	T.gather(v)
	t.ok(not T.show.is_empty() and is_instance_valid(T.show.men[0]) and is_instance_valid(T.show.men[1]), "палач и осуждённый на помосте")
	await t.till(func() -> bool: return T.show.men.all(func(q: Person) -> bool: return (q.brain as Tavern.Inmate).inn), 120.0)
	await t.sec(8.0)
	var crowd := F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.brain is Tavern.Onlooker)
	t.ok(crowd.size() >= 3, "толпа: %d" % crowd.size())
	await Y._look(t, blk * Vector3(0, 1.3, 0), blk.basis * Vector3(3.6, 2.0, -7.5), "tv_block")
	await Y._look(t, blk * Vector3(0, 1.7, 0), blk.basis * Vector3(-0.6, 0.7, -3.4), "tv_axe")
	P.bag.gain({"id": "log", "n": 8})
	var head: Person = T.show.men[0]
	print("    инструмент: ", head._want_tool(), " ", head._tool.mesh, " ", head.brain.tool, " ", Items.get_def(head._want_tool()).get("m", "?"), " ", v.get("tier"))
	t.ok(head._tool.mesh != null, "палач с топором")
	P.acts.list.clear()
	head.brain.options(P.acts, head)
	t.ok(P.acts.list.size() == 1, "палач готов отдать за материал")
	(P.acts.list[0].fn as Callable).call()
	await t.sec(1.0)
	t.ok(F.squad.mates.size() == 1 and F.squad.mates[-1].has("thief") and T.show.is_empty(), "осуждённый ушёл с игроком")
	T.gather(v)
	await t.till(func() -> bool: return T.show.men.all(func(q: Person) -> bool: return (q.brain as Tavern.Inmate).inn), 120.0)
	T.show.t = 0.5
	await t.sec(12.0)
	print("    площадь: ", T.show, " ", F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.brain is Tavern.Doomed))
	t.ok(T.show.is_empty() and not F.people.any(func(q: Person) -> bool: return is_instance_valid(q) and q.brain is Tavern.Doomed), "второй раз не успели: площадь пуста")
	# Приговор игроку: выкуп.
	var J := F.jail
	v.kills = 3
	v.wanted = G.sky.time
	F.squad.mates.clear()
	P.bag.gain({"id": "plank", "n": 100})
	J.lock(v)
	await _enter(t, J)
	t.ok(J.on.has("doom") and float(J.on.left) < 0.8, "приговорён, до казни %.2f" % float(J.on.left))
	var gate: Build.Piece = null
	for id: int in J.on.ids:
		if G.build.parts.has(id) and G.build.parts[id].data.has("gate"):
			gate = G.build.parts[id]
	P.acts.list.clear()
	J.wall_acts(P.acts, gate, gate.xf.origin)
	print("    ", P.acts.list.map(func(q: Dictionary) -> String: return q.n))
	t.ok(P.acts.list.any(func(q: Dictionary) -> bool: return Lang.like(q.n, "Выкупиться")), "можно выкупиться")
	J.bail()
	# Решётка открыта, вещи отдают у поста, туда идут самому.
	await t.sec(1.0)
	await t.stand(G.vec(J.on.post) + Vector3(0, 0.5, 0))
	await t.till(func() -> bool: return J.on.is_empty(), 25.0)
	await t.sec(1.0)
	print("    выкуп: ", {"дело": J.on.get("go", "-"), "открыто": J.on.get("open"), "ищут": v.has("wanted"), "убитых": v.kills, "до поста": G.flat(P.global_position - G.vec(J.on.post)).length() if J.on.has("post") else -1.0, "мёртв": P.dead})
	t.ok(J.on.is_empty() and not v.has("wanted") and int(v.kills) == 0 and P.bag.count("plank") < 100, "выкупился, досок осталось %d" % P.bag.count("plank"))
	# Приговор исполнен.
	v.kills = 1
	v.ran = true
	v.wanted = G.sky.time
	P.home = v.p + Vector3(20, 1, 0)
	J.lock(v)
	await _enter(t, J)
	J.on.left = 0.0
	await t.sec(4.0)
	print("    приговор: ", {"дело": J.on.get("go", "-"), "over": J.on.get("over"), "ищут": v.has("wanted"), "мёртв": P.dead})
	t.ok(P.dead and J.on.is_empty() and not v.has("wanted"), "приговор исполнен")
	P.respawn()
	G.hud.close()
	await t.sec(1.0)
	t.ok(not P.dead, "очнулся дома")


## В камеру узник идёт сам, а здесь дорога ни к чему (её проходит run_jail): к порогу изнутри и ждём, пока запрут.
func _enter(t: Node, J: Jail) -> void:
	G.player.set_physics_process(true)
	await t.stand(J._bay())
	t.ok(await t.till(func() -> bool: return not J.on.has("go") and J.gate.is_empty(), 50.0), "вошёл, решётку заперли")
	await t.sec(1.0)
