extends RefCounted
## Единый отряд и те, кого бросили: экран (u), брошенный лагерь уходит (a), своя деревня вдали (f), изгнанные с судна (c),
## дом в деревне (h), бревно в кучу стройки (p).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pafhcu"
	var P := G.player
	var v: Dictionary = G.folk.around(P.global_position, 2)[0]
	var s := G.folk.squad
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(6.0)
	var rep := [Squad.chance({"pop": 6, "rep": 10}), Squad.chance({"pop": 6, "rep": 40}), Squad.chance({"pop": 6, "rep": 90})]
	t.ok(rep[0] < 0.25 and rep[1] > rep[0] + 0.15 and rep[2] > 0.7, "репутация решает, пойдут ли: %.2f, %.2f, %.2f" % rep)
	if only.contains("p"):
		await _pile(t, v)
	if only.contains("h"):
		await _house(t, v)
	if only.contains("a"):
		await _left(t, Y, O, v)
	if only.contains("i"):
		await _idle(t, v)
	if only.contains("f"):
		await _far(t, Y, O, v)
	if only.contains("u") or only.contains("c"):
		await _sea(t, Y, O, v, only)


func _pile(t: Node, v: Dictionary) -> void:
	var c: Crew = v.crew
	c.pile = 5.0
	await t.sec(1.0)
	var P := G.player
	var at: Vector3 = c.heap.global_position
	await t.put(at + Vector3(1.9, 0.6, 1.9))
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.slots[0] = {"id": c.raw(), "n": 2}
	P.bag.sel = 0
	P.bag.touch()
	var all := func() -> float: return c.pile + c.gifts.stock()  # подаренное лежит отдельным штабелем
	var was: float = all.call()
	await t.aim(at + Vector3(0, 0.2, 0))
	print("    ", P.acts.label, " ", t.names())
	await t.shot("ex_pile0")
	c.set_process(true)
	await t.sec(0.5)
	for i in 8:  # с одной стороны может стоять дом: подходим с той, откуда кучу видно
		var o := Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * 2.6
		var h: Vector3 = c.heap.global_position
		await t.put(Vector3(h.x + o.x, G.world.top(h.x + o.x, h.z + o.z) + 0.3, h.z + o.z))
		await t.aim(c.heap.to_global(SitePile.spot(c.raw(), 0)))
		if P.acts.target == c.heap:
			break
	print("    ", P.acts.label, " | ", P.acts.target == c.heap, " ", c.pile)
	was = all.call()
	await t.do("Положить")
	t.ok(P.acts.target is SitePile or all.call() > was, "смотрим на кучу деревни")
	t.ok(all.call() > was + 0.2, "легло в кучу: %.1f -> %.1f" % [was, all.call()])
	await t.sec(0.5)
	await t.shot("ex_pile1")
	P.bag.slots[0] = {}
	P.bag.touch()
	P.set_physics_process(false)
	await t.sec(0.5)
	await (load("res://tests/run_yard.gd").new() as RefCounted)._look(t, at + Vector3(0, 0.3, 0), Vector3(3.2, 2.2, 3.2), "ex_pile2")
	P.set_physics_process(true)


func _house(t: Node, v: Dictionary) -> void:
	# Дом игрока: берём чертёж деревенского и ставим от своего имени.
	var at := Vector3.INF
	for i in 48:
		var p: Vector3 = v.p + Vector3(cos(i * 0.4), 0, sin(i * 0.4)) * (22.0 + i * 0.4)
		var q: Vector2 = G.folk._slope(p, 3.4)
		if Exodus.land(p.x, p.z) and q.y - q.x < 0.9 and G.build.structure.near(p, 6.0).is_empty():
			at = Vector3(p.x, q.y, p.z)
			break
	if at == Vector3.INF:
		t.ok(false, "нет места под дом")
		return
	var none: Dictionary = G.folk.deeds.find(v)
	t.ok(none.is_empty(), "пока своего дома нет")
	for q: Array in Blueprint.house("log", "thatch", 4.6, 4.2, 2.4, 0):
		if (q[3] as Dictionary).has("room"):
			continue  # проверяем стены и пол, а не обстановку
		var d: Dictionary = q[3].duplicate()
		d.erase("folk")
		G.build.add(q[0], Transform3D(Basis.IDENTITY, at) * (q[1] as Transform3D), q[2], d, true)
	await t.sec(0.6)
	var h: Dictionary = G.folk.deeds.find(v)
	t.ok(not h.is_empty(), "дом найден: %s" % str(h.get("price", 0)))
	if h.is_empty():
		return
	var homes: int = G.folk.homes(v)
	var G0 := G.player.bag.count("coin")
	v.coins = 400
	(v.queue as Array).clear()
	var pay: int = G.folk.deeds.sell(v, h)
	t.ok(pay > 60 and G.player.bag.count("coin") == G0 + pay and G.folk.homes(v) == homes + 1, "продан за %d, домов в деревне %d" % [pay, G.folk.homes(v)])
	t.ok(G.folk.deeds.find(v).is_empty(), "второй раз не продать")
	# Второй дом бросаем надолго.
	at += Vector3(9, 0, 0)
	at.y = G.folk._slope(at, 3.4).y
	for q: Array in Blueprint.house("log", "thatch", 4.6, 4.2, 2.4, 0):
		if (q[3] as Dictionary).has("room"):
			continue  # проверяем стены и пол, а не обстановку
		var d: Dictionary = q[3].duplicate()
		d.erase("folk")
		G.build.add(q[0], Transform3D(Basis.IDENTITY, at) * (q[1] as Transform3D), q[2], d, true)
	G.folk.deeds._t = 0.0
	await t.till(func() -> bool: return G.folk.deeds.mine.has(v.id), 10.0)  # в городе тысячи деталей, смотрят их порциями по кадрам
	t.ok(G.folk.deeds.mine.has(v.id), "хозяина помнят")
	G.folk.deeds.mine[v.id].t = G.sky.time - 12.0
	G.folk.deeds.claim(v)
	t.ok(G.folk.deeds.find(v).is_empty() and not G.folk.deeds.mine.has(v.id), "брошенный дом заселили")


func _hire(s: Squad, v: Dictionary, n: int) -> void:
	for i in n:
		s.mates.append({"village": v.id, "index": 40 + i, "name": "Мирон%d" % i, "trade": ["cook", "wood", "build", "hunt", "guard", "mine"][i % 6], "role": "", "job": "own", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(G.player.global_position), "since": G.sky.time, "near": G.sky.time})


## Лагерь неподалёку: видно, как люди собираются, идут, ночуют и приходят.
func _left(t: Node, Y: RefCounted, _O: RefCounted, v: Dictionary) -> void:
	var s := G.folk.squad
	var P := G.player
	var ex := G.folk.exodus
	var c: Vector3 = Vector3.INF
	for i in 60:
		var q: Vector3 = v.p + Vector3(cos(i * 0.7), 0, sin(i * 0.7)) * (120.0 + i * 2.0)
		var sl: Vector2 = G.folk._slope(q, 6.0)
		if ex.stops.any(func(o: Dictionary) -> bool: return G.flat(G.vec(o.at)).distance_to(G.flat(q)) < 40.0):
			continue  # здесь уже стоят чужие: лесорубы ищут место так же
		if Exodus.land(q.x, q.z) and sl.y - sl.x < 1.6 and Exodus._dry(q, v.p):
			c = Vector3(q.x, G.world.top(q.x, q.z), q.z)
			break
	await t.put(c + Vector3(8, 1.0, 0))
	await t.sec(5.0)
	s.mates.clear()
	_hire(s, v, 4)
	v.rep = 60
	s.make_camp(c)
	Engine.time_scale = 4.0
	for i in 30:
		await t.sec(4.0)
		if not s.camp.is_empty() and int(s.camp.huts) >= 2:
			break
	Engine.time_scale = 1.0
	t.ok(int(s.camp.huts) >= 2 and s.camp_ids().size() > 10, "лагерь стоит: шалашей %d" % int(s.camp.huts))
	for m: Dictionary in s.mates:
		m.near = G.sky.time - 9.0
	var pop := int(v.pop)
	var spot: Vector3 = s.camp.at
	print("    лагерь от выбранного места: %.1f м" % spot.distance_to(c))
	var old := ex.stops.map(func(q: Dictionary) -> String: return q.id)
	s._wait_out()
	t.ok(s.mates.is_empty() and ex.bands.any(func(q: Dictionary) -> bool: return q.kind == "left"), "решили, что их бросили")
	if ex.bands.is_empty():
		return
	var b: Dictionary = ex.bands.filter(func(q: Dictionary) -> bool: return q.kind == "left")[-1]  # в округе ходят и чужие ватаги
	t.ok(b.to == v.id, "идут в знакомую деревню")
	await t.sec(1.5)
	t.ok((ex._men.get(b.id, []) as Array).size() == 4, "людей видно: %d" % (ex._men.get(b.id, []) as Array).size())
	# Стоянки бывают и чужие: лесорубы, моряки, кухня. Смотрим только на свою.
	var here := func() -> Array: return ex.stops.filter(func(q: Dictionary) -> bool: return G.flat(G.vec(q.at)).distance_to(G.flat(spot)) < 6.0 and int(q.huts) > 0 and not q.id in old)
	print("    стоянки: ", ex.stops.map(func(q: Dictionary) -> String: return "%.0f м, шалашей %d, живая %s" % [G.flat(G.vec(q.at)).distance_to(G.flat(spot)), int(q.huts), q.live]), " видно ", ex._seen.keys())
	t.ok((here.call() as Array).size() == 1 and ex._seen.has(here.call()[0].id), "на месте лагеря осталась стоянка")
	await Y._look(t, c + Vector3(0, 0.8, 0), Vector3(6, 3.2, 6), "ex_leave")
	b.t = 0.0
	G.sky.time = floorf(G.sky.time) + 0.4
	await t.sec(8.0)
	var far0: float = G.flat(G.vec(b.at)).distance_to(G.flat(c))
	t.ok(b.step == "walk" and far0 > 3.0, "в пути: %.1f м" % far0)
	var men: Array = ex._men.get(b.id, [])
	if not men.is_empty():
		await Y._look(t, (men[0] as Node3D).global_position + Vector3(0, 0.9, 0), Vector3(4, 2.2, 4), "ex_walk")
	# Ночь застала в дороге.
	G.sky.time = floorf(G.sky.time) + 0.87
	await t.put(G.vec(b.at) + Vector3(7, 1, 0))
	await t.sec(3.0)
	t.ok(b.nap != "" and ex.stops.any(func(q: Dictionary) -> bool: return q.id == b.nap and q.live), "встали на ночь")
	await Y._look(t, G.vec(b.at) + Vector3(0, 0.8, 0), Vector3(6, 3.0, 6), "ex_night")
	G.sky.time = floorf(G.sky.time) + 1.4
	await t.sec(1.0)
	# Дальше без нас.
	await t.put(c + Vector3(-160, 1, 0))
	Engine.time_scale = 8.0
	for i in 60:
		await t.sec(4.0)
		if not ex.bands.has(b):
			break
		if G.sky.hour() > 18.0:
			G.sky.time = floorf(G.sky.time) + 1.36
	Engine.time_scale = 1.0
	# Смотрим на свою ватагу: в округе ходят и чужие, у них своя дорога.
	t.ok(not ex.bands.has(b) and int(v.pop) == pop + 4, "дошли и осели: жителей %d -> %d, чужих ватаг в пути %s" % [pop, int(v.pop), ex.bands.map(func(q: Dictionary) -> String: return "%s %s" % [q.kind, q.step])])
	t.ok(int(v.rep) < 10 and int(v.rep) > -30, "кидалово помнят: репутация %d" % int(v.rep))
	# Стоянка стареет.
	for q: Dictionary in ex.stops:
		q.t = G.sky.time - 2.5
	await t.put(c + Vector3(8, 1, 0))
	await t.sec(3.0)
	await Y._look(t, c + Vector3(0, 0.6, 0), Vector3(6, 3.2, 6), "ex_old")
	t.ok(not (here.call() as Array).is_empty() and Exodus.ruin(here.call()[0]) == 2, "шалаши осели")
	for q: Dictionary in ex.stops:
		q.t = G.sky.time - 9.0
	for i in 20:
		await t.sec(0.5)
		if (here.call() as Array).is_empty():
			break
	t.ok((here.call() as Array).is_empty(), "стоянок не осталось: %s" % str(here.call()))


## Одних берут в вылазки, другие сидят: недовольство копится и кончается уходом.
func _idle(t: Node, v: Dictionary) -> void:
	var s := G.folk.squad
	s.mates.clear()
	s.camp = {}
	_hire(s, v, 5)
	var home: Vector3 = v.p + Vector3(60, 0, 0)
	for m: Dictionary in s.mates:
		m.at = G.arr(home)
		m.job = "stay"  # без лагеря и приказа люди сами держатся игрока
	s.mates[0].job = "follow"
	s._stale_at = G.sky.time
	await t.put(v.p + Vector3(-120, 1, 0))
	await t.sec(1.0)
	var left := -1
	for i in 40:
		G.sky.time += 0.25
		s._envy()
		if i == 11:
			t.ok(float(s.mates[1].stale) > 0.45 and float(s.mates[0].get("stale", 0.0)) < 0.05 and s.mates.size() == 5, "через 3 дня ворчат: %.2f, а кто в вылазке - нет" % float(s.mates[1].stale))
		if i == 15:
			t.ok(Squad.zeal(s.mates[1]) < 0.75, "работает хуже: %.2f" % Squad.zeal(s.mates[1]))
		if s.mates.size() < 5:
			left = i
			break
	t.ok(left > 18, "ушли сами на %.1f день: осталось %d" % [left * 0.25, s.mates.size()])
	t.ok(G.folk.exodus.bands.any(func(q: Dictionary) -> bool: return q.kind == "bored"), "идут к людям: %s" % [G.folk.exodus.bands.map(func(q: Dictionary) -> String: return "%s %s" % [q.kind, q.to])])
	G.folk.exodus.bands.clear()


## Далеко от всех знакомых: своя деревня.
func _far(t: Node, Y: RefCounted, _O: RefCounted, v: Dictionary) -> void:
	var s := G.folk.squad
	var ex := G.folk.exodus
	var P := G.player
	s.mates.clear()
	s.camp = {}
	ex.bands.clear()
	var c := Vector3.INF
	for i in 400:
		var q: Vector3 = P.global_position + Vector3(cos(i * 0.37), 0, sin(i * 0.37)) * (1300.0 + i * 4.0)
		if Exodus.land(q.x, q.z) and G.flat(q).distance_to(G.flat(v.p)) > 1150.0 and G.flat(G.folk.around(q, 1)[0].p if not G.folk.around(q, 1).is_empty() else Vector3.INF).distance_to(G.flat(q)) > 190.0 and G.folk._slope(q, 8.0).y - G.folk._slope(q, 8.0).x < 2.0:
			c = q
			break
	_hire(s, v, 3)
	s.known.clear()
	for m: Dictionary in s.mates:
		m.at = G.arr(c)
		m.near = G.sky.time - 4.0
	var n: int = G.folk.born.size()
	s._wait_out()
	t.ok(ex.bands.size() == 1, "дальний лагерь ушёл раньше: %s" % str(ex.bands[0].step if not ex.bands.is_empty() else "-"))
	if ex.bands.is_empty():
		return
	print("    путь: ", (ex.bands[0].way as Array).size(), " точек, в деревню «", ex.bands[0].to, "»")
	ex.bands[0].to = ""
	ex.bands[0].way = (ex.bands[0].way as Array).slice(0, 3)
	for i in 40:
		G.sky.time += 0.05 if G.sky.hour() < 18.0 else 0.5
		await t.sec(0.2)
		if ex.bands.is_empty():
			break
	t.ok(G.folk.born.size() == n + 1, "основали свою деревню")
	if G.folk.born.size() == n:
		return
	var w: Dictionary = G.folk.villages[G.folk.born[-1]]
	print("    ", w.name, " ", w.p, " жителей ", w.pop, " репутация ", w.rep)
	t.ok(int(w.rep) == -8 and int(w.pop) == 3, "репутация не лучшая, но не враги")
	await t.put(w.p + Vector3(9, 1.0, 9))
	await t.sec(9.0)
	t.ok(G.folk._live.has(w.id) and (w.get("lost", {}) as Dictionary).has("camp"), "живут пока в %s" % str(w.get("lost", {}).get("camp", {}).get("kind", "-")))
	print("    на экране: ", G.folk.people.filter(func(q: Person) -> bool: return q.village == w).map(func(q: Person) -> String: return q.pname))
	await Y._look(t, (w.fire as Vector3) + Vector3(0, 1.0, 0), Vector3(8, 5, 8), "ex_new")
	await t.put(w.p + Vector3(150, 1.0, 0))
	await t.sec(2.0)
	G.sky.time += 12.0
	await t.put(w.p + Vector3(12, 1.0, 12))
	await t.sec(6.0)
	t.ok(G.folk.homes(w) > 0 and not (w.get("lost", {}) as Dictionary).has("camp"), "через 12 дней: домов %d, жителей %d, детей %d" % [G.folk.homes(w), int(w.pop), (w.get("kids", []) as Array).size()])
	await Y._look(t, (w.fire as Vector3) + Vector3(0, 1.0, 0), Vector3(13, 8, 13), "ex_grown")
	var d: Dictionary = G.folk.save()
	t.ok(d.has(w.id) and d.has("_exodus") and d.has("_deeds"), "пишется в сохранение")


## Судно, единый экран и изгнание.
func _sea(t: Node, Y: RefCounted, _O: RefCounted, v: Dictionary, only: String) -> void:
	var P := G.player
	var s := G.folk.squad
	var F := G.folk.fleet
	s.mates.clear()
	s.camp = {}
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 14)
	await t.sec(6.0)
	var ship := Shipwright.spawn("brig", Transform3D(Basis(Vector3.UP, 0.5), sea + Vector3(0, 0.2, 0)))
	ship.moored = true
	await t.sec(5.0)
	for i in 3:
		Hold.more(ship)
	for q: Array in [["bread", 40], ["plank", 80], ["rope", 10]]:
		Hold.put(ship, q[0], q[1])
	P.set_physics_process(true)
	P.global_position = ship.global_position + Vector3(0, 6.5, 0)
	await t.sec(1.5)
	_hire(s, v, 9)
	for m: Dictionary in s.mates:
		m.job = "follow"
	await t.sec(2.5)
	G.hud.open("squad")
	await t.sec(0.3)
	await t.shot("ex_ui_land")
	var sc := G.hud.screen as SquadScreen
	sc._choose(s.mates.slice(0, 6))
	await t.sec(0.2)
	await t.shot("ex_ui_pick")
	print("    ", F.assign(s.mates.slice(0, 6), ship))
	var crew := F.of(ship)
	t.ok(crew != null and crew.mates.size() == 6 and s.mates.size() == 3, "на судно назначены: %d, на земле %d" % [crew.mates.size() if crew else 0, s.mates.size()])
	t.ok(crew.mates.any(func(m: Dictionary) -> bool: return m.role == "helm"), "должности: %s" % str(crew.mates.map(func(m: Dictionary) -> String: return m.role)))
	sc._choose(crew.mates.duplicate())
	await t.sec(0.2)
	await t.shot("ex_ui_ship")
	sc._choose([crew.mates[1]])
	await t.sec(0.2)
	await t.shot("ex_ui_one")
	G.hud.close()
	if not only.contains("c"):
		return
	await t.sec(2.0)
	var ex := G.folk.exodus
	# В открытом море: не работает, но живёт на борту.
	var m: Dictionary = crew.mates[2]
	var keep := Exodus.shore_near(ship.global_position)
	print("    берег: ", keep.distance_to(ship.global_position) if keep != Vector3.INF else -1.0)
	print("    ", ex.cast(crew, m))
	t.ok(m.get("out", false), "выгнан и не работает")
	if keep == Vector3.INF:
		await t.sec(3.0)
		t.ok(m in crew.mates, "ждёт на борту, пока нет земли")
		# Подводим судно к берегу.
		var best := sea
		for i in 400:
			var q: Vector3 = sea + Vector3(cos(i * 0.33), 0, sin(i * 0.33)) * (i * 3.0)
			if G.world.height(q.x, q.z) < -5.0 and Exodus.shore_near(q, 120.0) != Vector3.INF and Exodus.shore_near(q, 40.0) == Vector3.INF:
				best = q
				break
		ship.moored = false
		ship.global_position = Vector3(best.x, 0.3, best.z)
		ship.reset_physics_interpolation()
		P.global_position = ship.global_position + Vector3(0, 6.5, 0)
		ship.moored = true
	for i in 30:
		await t.sec(0.5)
		if not ex.boats.is_empty():  # чужие ватаги в округе не в счёт
			break
	print("    ", ex.boats.size(), " ", ex.bands.size(), " берег ", Exodus.shore_near(ship.global_position), " сошли ", crew.ashore, " лодки ", crew.boats.size(), " на борту ", crew.mates.size(), " ", crew.mates.has(m), " ", G.folk.fleet.crews().size())
	t.ok(not ex.boats.is_empty(), "спускают шлюпку")
	if ex.boats.is_empty():
		return
	var gone: int = ex.boats[0].mates.size()
	print("    ушли: ", ex.boats[0].mates.map(func(o: Dictionary) -> String: return "%s %s" % [o.name, "ж" if Squad.is_woman(o) else "м"]))
	t.ok(gone >= 1 and crew.mates.size() == 6 - gone, "в шлюпке %d, в команде %d" % [gone, crew.mates.size()])
	t.ok(crew.mates.all(func(o: Dictionary) -> bool: return Exodus.is_sore(o)), "остальные обижены")
	P.set_physics_process(false)
	await t.sec(6.0)
	if not ex.boats.is_empty() and is_instance_valid(ex.boats[0].boats[0]):
		await Y._look(t, (ex.boats[0].boats[0] as Node3D).global_position + Vector3(0, 0.6, 0), Vector3(6, 3.5, 6), "ex_boat")
	Engine.time_scale = 4.0
	for i in 60:
		if ex.boats.is_empty():
			break
		if is_instance_valid(ex.boats[0].boats[0]):
			P.global_position = (ex.boats[0].boats[0] as Node3D).global_position + Vector3(3, 9, 3)
		await t.sec(3.0)
	Engine.time_scale = 1.0
	t.ok(ex.boats.is_empty() and ex.bands.size() + G.folk.born.size() > 0, "высадились")
	await t.sec(2.0)
	var ours := ex.bands.filter(func(q: Dictionary) -> bool: return (q.men as Array).size() == gone and G.flat(G.vec(q.at)).distance_to(G.flat(ship.global_position)) < 260.0)
	var b0: Dictionary = ours[-1] if not ours.is_empty() else {}  # в округе ходят и чужие ватаги
	if not b0.is_empty():
		b0.to = ""
		b0.way = []
		await Y._look(t, G.vec(b0.at) + Vector3(0, 0.8, 0), Vector3(6, 3.5, 6), "ex_shore")
	for i in 40:
		if not ex.bands.any(func(q: Dictionary) -> bool: return is_same(q, b0)):
			break
		G.sky.time += 0.02 if G.sky.hour() < 18.0 else 0.4
		await t.sec(0.3)
	t.ok(not ex.bands.any(func(q: Dictionary) -> bool: return is_same(q, b0)), "нашли место")
	if not G.folk.born.is_empty():
		var bad := G.folk.born.filter(func(id: String) -> bool: return int(G.folk.villages[id].rep) <= -60)
		var w: Dictionary = G.folk.villages[bad[-1] if not bad.is_empty() else G.folk.born[-1]]
		t.ok(int(w.rep) <= -60 and int(w.pop) == gone, "%s: репутация %d, жителей %d" % [w.name, int(w.rep), int(w.pop)])
		P.global_position = w.p + Vector3(0, 14, 12)
		await t.sec(5.0)
		await Y._look(t, (w.fire as Vector3) + Vector3(0, 1.0, 0), Vector3(9, 6, 9), "ex_exile")
