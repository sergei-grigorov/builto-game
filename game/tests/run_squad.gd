extends RefCounted
## Отряд: нанять, добыть лес, построить дом и корпус, встать по местам на судне.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.4
	G.sky.time = 3.35
	var P := G.player
	var s := G.folk.squad
	var v: Dictionary = {}
	for q in G.folk.around(P.global_position, 2):
		if v.is_empty():
			v = q
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(8.0)
	v.rep = 40
	v.pop = 9
	G.folk._people(v)
	await t.sec(1.0)
	t.give("coin", 60)
	t.give("bread", 12)
	var men: Array[Person] = []
	for q in G.folk.people:
		if not q.kid and not q.guest and men.size() < 4:
			men.append(q)
	for q in men:
		t.ok(P.bag.take("coin", Squad.FEE), "нанят: " + q.pname)
		s.hire(q)
	t.ok(s.mates.size() == 4, "в отряде %d" % s.mates.size())
	s.store = {"bread": 90}  # сытые: иначе повар бросит стройку и пойдёт за едой
	# Идут следом.
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	await t.sec(14.0)
	men.assign(s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Person) -> bool: return q != null))
	var near := men.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.global_position.distance_to(P.global_position) < 20.0).size()
	t.ok(near == 4, "все рядом: %d" % near)
	await t.aim(men[0].global_position + Vector3(0, 1.1, 0))
	print("    ", t.names())
	G.hud.open("squad", men[0])
	await t.sec(0.4)
	await t.shot("z_screen")
	G.hud.close()
	await t.sec(0.3)  # экран закроется и отпустит выбранного
	# Лес.
	s.order(s.mates[0], "log", true)
	Engine.time_scale = 3.0
	for i in 40:
		await t.sec(3.0)
		if i % 6 == 0:
			var line := ""
			for m: Dictionary in s.mates:
				var q := s.person(m)
				if q == null:
					line += "%s нет, " % m.name
					continue
				line += "%s %s %s, " % [q.pname, q._steps[0].do if not q._steps.is_empty() else "-", q.state]
			print("      ", line, s.note())
		if s.count("log") >= 6:
			break
	t.ok(s.count("log") >= 3, "лес: " + s.note())
	Engine.time_scale = 1.0
	await t.aim(s.depot + Vector3(0, 0.4, 0))
	await t.shot("z_logs")
	# Корпус: материал дан, смотрим на стройку.
	s.store = {"log": 80, "plank": 600, "stone": 60, "fiber": 200}
	P.yaw = 0.0
	P.pitch = -0.2
	await t.sec(0.2)
	var bad := s.lay_keel(9.0)
	t.ok(bad == "", "место под киль: " + bad)
	s.order(s.mates[0], "keel", true)
	Engine.time_scale = 4.0
	for i in 40:
		await t.sec(3.0)
		if s.ship():
			break
	await t.sec(8.0)
	t.ok(s.ship() != null and s.ship().ribs.is_empty() and s.mates[0].job != "ribs", "киль лежит, а шпангоуты без приказа не ставят: %s" % s.mates[0].job)
	s.order(s.mates[0], "ribs", true)
	for i in 80:
		await t.sec(3.0)
		var sh := s.ship()
		if sh and sh.ribs.size() >= 5 and s.mates[0].job in ["stay", "own"]:
			s.order(s.mates[0], "skin", true)
		if i % 8 == 0:
			print("      ", s.mates[0].job, " рёбер ", sh.ribs.size() if sh else 0, " досок ", sh.skins.size() if sh else 0, " палуба ", sh.decks.size() if sh else 0)
		if sh and sh.skins.size() > 26:
			break
	Engine.time_scale = 1.0
	var sh := s.ship()
	t.ok(sh != null and sh.ribs.size() >= 5, "шпангоутов %d" % (sh.ribs.size() if sh else 0))
	t.ok(sh != null and sh.skins.size() > 8, "досок обшивки %d" % (sh.skins.size() if sh else 0))
	if sh:
		await Y._look(t, sh.xf.origin + Vector3(0, 0.8, 0), Vector3(5, 3, 6), "z_hull")
	# Дом.
	P.set_physics_process(true)
	await t.put(c + Vector3(-16, 0.4, 0))
	P.yaw = 1.2
	await t.sec(0.3)
	bad = s.lay_house()
	print("    дом: ", bad if bad != "" else "место есть, деталей %d" % (s.site.queue as Array).size())
	if bad == "":
		var n0 := (s.site.queue as Array).size()
		s.order(s.mates[0], "house", true)
		Engine.time_scale = 4.0
		await t.sec(140.0)
		Engine.time_scale = 1.0
		t.ok((s.site.queue as Array).size() < n0 - 6, "дом: осталось %d из %d" % [(s.site.queue as Array).size(), n0])
		await t.aim(s.site.at + Vector3(0, 1.2, 0))
		await t.shot("z_house")
	# На борт.
	var sea: Vector3 = Y._sea()
	s.order(s.mates[0], "follow", true)
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 20)
	await t.sec(5.0)
	var ship := Shipwright.spawn("ketch", Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -0.6, 0)))
	await t.sec(3.0)
	for q in ship.rig.spars:
		q.data.up = 0.0
	P.global_position = ship.global_position + Vector3(0, 6, 0)
	await t.sec(1.5)
	# Дом и корпус строят до ночи, а ночью команда встаёт на якорь и спит: паруса смотрят днём.
	var day := func() -> void:
		if G.sky.hour() < 7.0 or G.sky.hour() > 15.0:
			G.sky.time = floorf(G.sky.time) + (0.36 if G.sky.hour() < 7.0 else 1.36)
	day.call()
	var cw := G.folk.crew
	cw.vessel = ship
	cw._vessel_at = ship.global_position
	for r: String in ["helm", "sail", "cook", "guard"]:
		if not s.mates.is_empty():
			s.move(s.mates[0], cw, r)
	await t.sec(1.0)
	Hold.more(ship)
	Hold.put(ship, "bucket", 2)  # без ведра воду черпать нечем
	ship.flood(0.02)
	var w0 := ship.water
	cw.course = ship.global_rotation.y
	cw.go = true
	var p0 := ship.global_position
	await t.sec(3.0)
	await Y._look(t, ship.global_position + Vector3(0, 1.6, 0), ship.global_basis * Vector3(7, 3.2, 3), "z_crew")
	Engine.time_scale = 2.0
	for i in 20:
		await t.sec(2.0)
		day.call()
		P.global_position = ship.global_position + Vector3(4, 8, 0)
	Engine.time_scale = 1.0
	t.ok(ship.water < w0 or w0 < 0.05, "матрос откачал: %.2f -> %.2f" % [w0, ship.water])
	# Сперва всей командой черпают, паруса поднимают, когда отлегло.
	# Круто к ветру прямые паруса убраны и работают косые: смотрим на тот, что поднят выше всех.
	var up := func() -> float: return ship.rig.spars.map(func(q: Build.Piece) -> float: return float(q.data.get("up", 0.0))).max()
	Engine.time_scale = 4.0
	var dry := 0
	for i in 360:  # трюм глубже и вмещает больше: с ведром ходят по двум лестницам, черпают дольше
		# Пока воды больше этого, паруса не их забота. Отлегло - на паруса две минуты.
		dry += 1 if ship.water < 0.12 else 0
		if ship.rig.spars.is_empty() or up.call() > 0.8 or dry > 60:
			break
		await t.sec(2.0)
		day.call()
		P.global_position = ship.global_position + Vector3(4, 8, 0)
	Engine.time_scale = 1.0
	print("    команда: ", cw.mates.map(func(m: Dictionary) -> String: return "%s %s %s, забота %s, долг %s, поход %s, держат %s, лес %s" % [m.role, cw.person(m).state if cw.person(m) else "нет", (cw.person(m).brain as Mate).task if cw.person(m) else "", (cw.person(m).brain as Mate).chore.get("k", "-") if cw.person(m) else "", (cw.person(m).brain as Mate).duty.get("k", "-") if cw.person(m) else "", (cw.person(m).brain as Mate).trip != null if cw.person(m) else false, m.has("held"), m.has("haul_away")]), " час %.1f вода %.2f ход %s паруса %.1f задача %s тревога %s доклад %s" % [G.sky.hour(), ship.water, cw.go, cw.canvas, cw.task, cw.alert, G.folk.report.now.get("key", "-")])
	t.ok(ship.rig.spars.is_empty() or up.call() > 0.8, "паруса подняты: %.2f" % up.call())
	t.ok(G.flat(ship.global_position - p0).length() > 6.0, "судно прошло %.0f м, курс держит на %.0f°" % [G.flat(ship.global_position - p0).length(), rad_to_deg(absf(angle_difference(ship.global_rotation.y, cw.course)))])
	await Y._look(t, ship.global_position + Vector3(0, 2.0, 0), ship.global_basis * Vector3(9, 4, 9), "z_sail")
