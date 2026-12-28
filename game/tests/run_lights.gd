extends RefCounted
## Огни поселений: таверна с люстрой, изба, колодец и набережная порта вечером и днём. Всё ли горит и держится.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var F := G.folk
	F.era = {"brick": true, "iron": true, "tiles": true, "lamp": true, "ship": true, "hull1": true, "hull2": true, "hull3": true}
	var v: Dictionary = {}
	for q in F.around(G.player.global_position, 3):
		if q.style in ["wood", "stone"] and v.is_empty():
			v = q
	await t.put(v.p + Vector3(30, 1, 0))
	await t.sec(7.0)
	v.pop = 14
	(v.queue as Array).clear()
	for k: String in ["pub", "rich"]:
		F.force = k
		F._start_next(v)
		F.force = ""
		F._finish(v)
		await t.put(G.vec(v.plots[-1]) + Vector3(12, 1.0, 0))
		await t.sec(6.0)
	var pub := Tavern._frame(v.pubs[0])
	await t.put(pub * Vector3(0.0, 0.4, -4.4))
	await t.sec(2.0)
	var had := _lamps(pub.origin, 5.5)
	t.ok(had.has("chandelier_wheel") and had.get("sconce", 0) == 3 and had.has("candlestick") and had.has("lamp_dish"), "в таверне: %s" % had)
	await Y._look(t, pub * Vector3(0.0, 1.5, 0.4), pub.basis * Vector3(1.6, 0.9, -2.6), "li_pub_day")
	G.sky.time = floorf(G.sky.time) + 0.89
	F._hearths(v)
	await t.sec(3.0)
	await Y._look(t, pub * Vector3(-0.6, 1.7, 0.0), pub.basis * Vector3(2.9, 0.2, -2.3), "li_pub")
	await Y._look(t, pub * Vector3(-3.4, 1.6, 0.0), pub.basis * Vector3(3.6, 0.0, 0.3), "li_pub_wall")
	await Y._look(t, pub * Vector3(0, 1.6, -2.0), pub.basis * Vector3(2.6, 0.8, -7.0), "li_pub_front")
	var rich := G.vec(v.plots[-1])
	await Y._look(t, rich + Vector3(0, 1.6, 0), Vector3(-5.5, 1.0, -8.0), "li_rich")
	var wi: int = (v.done as Array).find("well")
	if wi >= 0:
		await Y._look(t, G.vec(v.plots[wi]) + Vector3(0, 1.3, 0), Vector3(2.4, 0.5, -4.2), "li_well")
	await t.sec(6.0)
	var now := _lamps(pub.origin, 5.5)
	t.ok(now == had, "за вечер ничего не упало: %s" % now)
	# Порт.
	var w: Dictionary = {}
	var most := 0.0
	var n := 0
	for q in F.around(G.player.global_position, 6):
		n += 1
		if n > 14 or not F._shore(q) or q.get("wild", false):
			continue
		var got := Port.scout(F._port_job(q))
		if not got.is_empty() and float(got.len) > most:
			most = got.len
			w = q
	if w.is_empty():
		t.ok(false, "порту нет места")
		return
	Ages.hurry(w)
	await t.put(w.p + Vector3(5, 1.0, 5))
	await t.sec(8.0)
	(w.queue as Array).clear()
	w.city = true
	w.pop = 20
	F.force = "port"
	F._start_next(w)
	F.force = ""
	var street: Array = (w.queue as Array).filter(func(q: Array) -> bool: return q[0] == "lamp_street").map(func(q: Array) -> Vector3: return (q[1] as Transform3D).origin)
	F._finish(w)
	t.ok(street.size() >= 3, "уличных фонарей на набережной: %d" % street.size())
	if street.is_empty():
		return
	var a: Vector3 = street[street.size() / 2]
	await t.put(a + Vector3(2, 0.5, 2))
	await t.sec(16.0)
	var up := street.filter(func(p: Vector3) -> bool: return Array(G.build.structure.near(p, 0.3)).any(func(id: int) -> bool: return G.build.parts.has(id))).size()
	t.ok(up == street.size(), "стоят все: %d из %d" % [up, street.size()])
	var b: Vector3 = street[street.size() / 2 - 1]
	var along := (b - a).normalized()
	G.sky.time = floorf(G.sky.time) + 0.45
	await t.sec(1.5)
	await Y._look(t, a.lerp(b, 0.4) + Vector3(0, 0.6, 0), -along * 9.0 + Vector3(0, 1.0, 0) + Vector3.UP.cross(along) * 3.0, "li_quay_day")
	G.sky.time = floorf(G.sky.time) + 0.93
	await t.sec(12.0)
	await Y._look(t, a.lerp(b, 0.4) + Vector3(0, 0.6, 0), -along * 9.0 + Vector3(0, 1.0, 0) + Vector3.UP.cross(along) * 3.0, "li_quay")
	var lit := 0
	var near := 0
	for p: Build.Piece in G.build.parts.values():
		if p.item == "lamp_street" and p.xf.origin.distance_to(G.player.global_position) < 38.0 and G.build._regions[p.rk].live:
			near += 1
			var f := p.node as Fixture
			if f and f.visible and f._light != null and not f._fire.is_empty():
				lit += 1
	t.ok(near > 0 and lit == near, "ночью на набережной горят %d из %d ближних" % [lit, near])
	# Вечер идёт своим ходом, на глазах: фонарщики выходят заранее, и к темноте горит всё.
	G.sky.time = floorf(G.sky.time) + 1.45
	await t.sec(2.0)
	while not G.sky.dusk():
		G.sky.time += 0.25 / 24.0
	await t.put(a + Vector3(2, 0.5, 2))
	await t.sec(1.0)
	var men := 0
	Engine.time_scale = 4.0
	while G.sky.night < 0.55:
		await t.sec(0.5)
		men = maxi(men, F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not Folk.lamps_of(q).is_empty()).size())
	Engine.time_scale = 1.0
	await t.sec(1.0)
	lit = 0
	near = 0
	for p: Build.Piece in G.build.parts.values():
		if p.item == "lamp_street" and p.xf.origin.distance_to(G.player.global_position) < 38.0 and G.build._regions[p.rk].live:
			near += 1
			lit += int(p.data.get("on", true))
			if not p.data.get("on", true):
				var f := p.node as Fixture
				var whose := F._whose(p.xf.origin)
				print("    тёмный: до игрока %.0f м, до середины города %.0f, чей «%s», город живёт %s, узел %s, живёт %s, просит через %.1f, ночь у него %.2f, смотрят %s, не виден %s, рядом люди %s" % [p.xf.origin.distance_to(G.player.global_position), G.flat(w.p).distance_to(G.flat(p.xf.origin)), whose.get("id", "ничей"), F._live.has(w.id), f != null, f != null and f.is_processing() and f.can_process(), f._ask if f else -1.0, f._night if f else -1.0, p.data.get("watch", false), Rim.hidden(p.xf.origin), F._someone(p.xf.origin, 4.2)])
	var who := {}
	for q: Variant in F.people:
		if is_instance_valid(q):
			var k := "%s %s%s" % ["прохожий" if (q as Person).brain is Throng.Stroll else "фонарщик" if (q as Person).brain is Folk.Lampman else "с волей" if (q as Person).brain else "ребёнок" if (q as Person).kid else "житель", (q as Person).state, " " + str((q as Person)._steps[0].do) if not (q as Person)._steps.is_empty() else ""]
			who[k] = int(who.get(k, 0)) + 1
	print("    кто рядом: ", who, "; просят зажечь ", F._dim.values().map(func(e: Dictionary) -> String: return "%s в %.0f м" % [e.v, (e.p as Vector3).distance_to(G.player.global_position)]), ", место ", w.id)
	print("    фонарщиков разом %d, людей %d, свободных %d, час %.1f" % [men, F.people.size(), Freight.idlers(w).size(), G.sky.hour()])
	t.ok(near > 0 and lit == near, "вечером на глазах к темноте зажгли %d из %d" % [lit, near])
	await Y._look(t, a, -along * 40.0 + Vector3(0, 7.0, 0) + Vector3.UP.cross(along) * 26.0, "li_quay_far")


## Какие светильники есть вокруг и сколько.
func _lamps(at: Vector3, r: float) -> Dictionary:
	var out := {}
	for p: Build.Piece in G.build.parts.values():
		if p.fix == "lamp" and p.xf.origin.distance_to(at) < r:
			out[p.item] = int(out.get(p.item, 0)) + 1
	return out
