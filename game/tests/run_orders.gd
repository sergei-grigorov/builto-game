extends RefCounted
## Приказы: наём с уговорами, лагерь, заготовки, стапель (буквы l), судно с командой (s), шлюпки (b).


func _hire(s: Squad, v: Dictionary, n: int) -> void:
	for i in n:
		s.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон", "Яким", "Прохор", "Савва", "Игнат", "Ефим"][i % 12], "trade": ["cook", "wood", "build", "hunt", "mine", "guard"][i % 6], "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(G.player.global_position + Vector3(2 + i % 4, 0.5, 2 + i / 4))})
		if s.sea:
			s.mates[-1].role = s.wanted()


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.4
	G.sky.time = 3.35
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "lscb"
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	if only.contains("l"):
		var s := G.folk.squad
		# Уговоры: в большом поселении соглашаются чаще, угощение помогает.
		var yes := [0, 0, 0]
		for k in 3:
			for i in 200:
				var q := Person.new()
				q.seed_v = i * 7919
				q.village = {"id": "x", "pop": [5, 24, 5][k], "rep": 10, "kind": [0.0, 0.0, 3.0][k]}
				yes[k] += 1 if Squad.willing(q) else 0
				q.free()
		t.ok(yes[1] > yes[0] * 2 and yes[2] > yes[0] * 2, "соглашаются из 200: малая %d, большая %d, задобренная малая %d" % yes)
		var c: Vector3 = await Y._flat(t)
		await t.put(c + Vector3(0, 0.4, 0))
		await t.sec(2.0)
		_hire(s, v, 6)
		await t.sec(3.0)
		t.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), "отряд рядом")
		P.yaw = 0.0
		P.pitch = -0.2
		await t.sec(0.3)
		await t.shot("or_pad")
		var bad := s.make_camp(s.spot(7.0))
		t.ok(bad == "", "лагерь: " + bad)
		Engine.time_scale = 4.0
		for i in 60:
			await t.sec(3.0)
			if s._camp_next().is_empty():
				break
		Engine.time_scale = 1.0
		t.ok(s._camp_next().is_empty(), "лагерь стоит: шалашей %d, деталей %d" % [int(s.camp.get("huts", 0)), (s.camp.get("ids", []) as Array).size()])
		await Y._look(t, s.camp.at + Vector3(0, 0.5, 0), Vector3(7, 4.5, 8), "or_camp")
		await t.put(c + Vector3(0, 0.4, 0))
		G.hud.open("squad")
		await t.sec(0.3)
		await t.shot("or_land")
		(G.hud.screen as SquadScreen)._page = "make"
		(G.hud.screen as SquadScreen)._show()
		await t.sec(0.2)
		await t.shot("or_make")
		(G.hud.screen as SquadScreen)._page = "big"
		(G.hud.screen as SquadScreen)._show()
		await t.sec(0.2)
		await t.shot("or_big")
		G.hud.close()
		s.prepare({"id": "plank", "n": 24}, s.depot)
		Engine.time_scale = 5.0
		for i in 80:
			await t.sec(3.0)
			if s.goal.is_empty():
				break
			if i % 10 == 0:
				print("      ", s.goal_note(), " | ", s.note(), " | ", s.mates.map(func(m: Dictionary) -> String: return "%s %s" % [m.job, s.person(m)._steps[0].do if s.person(m) and not s.person(m)._steps.is_empty() else "-"]))
		t.ok(s.count("plank") >= 24, "доски готовы: " + s.note())
		s.store.log = 40
		s.prepare({"id": "rib", "n": 2, "k": 6}, s.depot)
		for i in 40:
			await t.sec(3.0)
			if s.goal.is_empty():
				break
		Engine.time_scale = 1.0
		var ribs := G.loose.get_children().filter(func(n: Node) -> bool: return n is LooseItem and (n as LooseItem).st.id == "rib")
		t.ok(ribs.size() == 2 and int((ribs[0] as LooseItem).st.k) == 6, "шпангоутов из шести брёвен: %d" % ribs.size())
		t.ok(s.strike_camp() == "" and s.camp.is_empty(), "лагерь снят")
	if only.contains("s"):
		var crew := G.folk.crew
		var sea: Vector3 = Y._sea()
		P.set_physics_process(false)
		P.global_position = sea + Vector3(0, 8, 14)
		await t.sec(6.0)
		var ship := Shipwright.spawn("brig", Transform3D(Basis(Vector3.UP, 0.5), sea + Vector3(0, 0.2, 0)))
		ship.moored = true
		await t.sec(5.0)
		var g := ship.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.6, 2.0, 0.8))
		for i in 3:
			t.ok(Hold.more(ship), "тюк в трюме")
		Hold.put(ship, "meat", 6)
		Hold.put(ship, "potato", 6)
		Hold.put(ship, "log", 3)
		Hold.put(ship, "rope", 6)
		print("    ", Hold.note(ship))
		ship.attach("galley_stone", ship.global_transform * Transform3D(Basis.IDENTITY, Vector3(1.0, _low(ship) + 0.5, 0.5)), Galley.SIZE, {"form": "galley", "keel": 0, "kind": "galley_stone", "fuel": 0, "meals": {}})
		P.set_physics_process(true)
		P.global_position = ship.global_position + Vector3(0, 6.5, 0)
		await t.sec(1.5)
		_hire(crew, v, 7)
		crew.vessel = ship
		await t.sec(3.0)
		t.ok(crew.mates.all(func(m: Dictionary) -> bool: return crew.person(m) != null and is_instance_valid((crew.person(m).brain as Mate).ship)), "вся команда на борту: %s" % str(crew.mates.map(func(m: Dictionary) -> String: return m.role)))
		print("    рук %.1f из %d, споро %.2f" % [crew.pace(ship) * ship.hands(), int(ship.hands()), crew.pace(ship)])
		await Y._look(t, ship.global_position + Vector3(0, 3.0, 0), ship.global_basis * Vector3(9, 6, 7), "or_ship")
		G.hud.open("squad")
		await t.sec(0.3)
		await t.shot("or_sea")
		G.hud.close()
		await t.sec(20.0)
		var gal := Galley.of(ship)
		t.ok(Galley.count(gal) > 0, "кок приготовил: %s, топлива %d" % [str(gal.data.meals), int(gal.data.fuel)])
		P.set_physics_process(false)
		P.global_position = ship.global_position + Vector3(0, 12.0, 0)
		var p0 := ship.global_position
		P.yaw = ship.global_rotation.y
		print("    ", crew.command("go"), " ветер ", Vehicle.wind_dir())
		for p in ship.rig.spars:
			p.data.up = 0.0
		for i in 24:  # нос может смотреть прямо против ветра: сначала команда уваливает
			if ship.global_position.distance_to(p0) > 8.0:
				break
			await t.sec(3.0)
			var f: Array = ship.rig.force()
			print("      v ", ship.linear_velocity.snapped(Vector3.ONE * 0.1), " сила ", (f[0] as Vector3).snapped(Vector3.ONE), " мель ", ship.stuck, " ветер ", Vehicle.wind_dir().snapped(Vector3.ONE * 0.01), " нос ", (-ship.global_basis.z).snapped(Vector3.ONE * 0.01), " паруса ", ship.rig.spars.map(func(p: Build.Piece) -> String: return "%.1f/%.1f" % [float(p.data.up), float(p.data.get("turn", 0.0))]))
		t.ok(ship.global_position.distance_to(p0) > 8.0, "судно идёт само: %.1f м, паруса %.2f" % [ship.global_position.distance_to(p0), float(ship.rig.spars[0].data.up)])
		print("    ", crew.command("stop"))
	if only.contains("c"):
		await _dock(t, Y, v)
	if only.contains("b"):
		var s := G.folk.squad
		s.mates.clear()
		var w := Squad.bank_of(P.global_position, 60.0)
		var c: Vector3 = Y._sea()
		P.set_physics_process(true)
		var boat := Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.2, 0)))
		P.global_position = c + Vector3(0, 1.4, 0)
		await t.sec(3.0)
		_hire(s, v, 6)
		s.store.boat = 2
		await t.sec(2.0)
		print("    ", s.by_boat())
		await t.sec(4.0)
		t.ok(s.afloat and s._fleet.size() == 2, "группа на двух шлюпках: %d" % s._fleet.size())
		await Y._look(t, (s._fleet[0] as Node3D).global_position + Vector3(0, 0.5, 0), Vector3(5, 3, 5), "or_boats")
		var w2 := w


func _low(v: Vehicle) -> float:
	var y := 1e9
	for p in v.parts:
		if p.data.get("form", "") == "deck":
			y = minf(y, p.xf.origin.y)
	return y


## Судно у берега: шлюпки на берег, стапель, обратно на борт, на стапель.
func _dock(t: Node, Y: RefCounted, v: Dictionary) -> void:
	var P := G.player
	var crew := G.folk.crew
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 14)
	await t.sec(6.0)
	# Ближе к берегу, но на глубине.
	var at := sea
	for i in 400:
		var p := sea + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 5.0
		if Seaway.depth(p) > 2.6 and Squad.bank_of(p, 1.0) != Vector3.INF:
			for k in 16:
				var q := p + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * 30.0
				if G.world.water_level(q.x, q.z) < -900.0 and at == sea:
					at = p
	print("    место ", at, " глубина ", Seaway.depth(at))
	P.global_position = at + Vector3(0, 8, 14)
	await t.sec(5.0)
	var ship := Shipwright.spawn("cutter", Transform3D(Basis(Vector3.UP, 0.5), Vector3(at.x, 0.2, at.z)))
	ship.moored = true
	await t.sec(4.0)
	for i in 4:
		Hold.more(ship)
	Hold.put(ship, "plank", 60)
	Hold.put(ship, "rope", 6)
	P.set_physics_process(true)
	P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0.4, 0, 0.6)) + Vector3(0, 0.3, 0))
	await t.sec(1.0)
	crew.mates.clear()
	_hire(crew, v, 8)
	crew.vessel = ship
	await t.sec(2.5)
	print("    ", crew.command("all"))
	await t.sec(1.0)
	print("    ", crew.command("all"))
	print("    ", crew.command("dock"))
	print("    ", crew.command("shore"))
	t.ok(crew.boats.size() == 1, "шлюпок спущено: %d" % crew.boats.size())
	await t.sec(1.4)
	P.pitch = -0.2
	await t.shot("or_lower")
	await t.sec(5.0)
	await t.shot("or_row")
	for i in 30:
		if crew.boats.all(func(b: Lighter) -> bool: return b._step == "land"):
			break
		await t.sec(2.0)
	t.ok(crew.boats.all(func(b: Lighter) -> bool: return b._step == "land"), "шлюпки на берегу, игрок в %.1f м от лагеря" % P.global_position.distance_to(crew.depot))
	await Y._look(t, crew.depot + Vector3(0, 0.5, 0), Vector3(7, 4, 8), "or_beach")
	P.global_position = crew.depot + Vector3(0, 1, 0)
	await t.sec(1.0)
	t.ok(not crew.can_dock(), "без стапеля приказа нет: %s" % crew.command("dock"))
	G.hud.open("squad")
	await t.sec(0.3)
	await t.shot("or_ashore")
	G.hud.close()
	var bad := crew.lay_slip(ship._len)
	t.ok(bad == "", "стапель: " + bad)
	crew.store.log = 160
	crew.order({}, "slip", true)
	Engine.time_scale = 4.0
	for i in 60:
		await t.sec(4.0)
		if i % 20 == 10:
			print("      стапель ", {"готово": crew.site.get("slip", {}).get("done", -1), "из": crew.site.get("slip", {}).get("n", -1), "занят": crew.site.get("slip", {}).get("busy", false)}, crew.mates.map(func(m: Dictionary) -> String: return "%s нет" % m.job if crew.person(m) == null else "%s %s %s у %s лезет %s берег %s дело %s" % [m.job, crew.person(m).state, crew.person(m)._steps.map(func(x: Dictionary) -> String: return str(x.do)), crew.person(m).global_position.snapped(Vector3.ONE * 0.1), crew.person(m).boarding.pts if crew.person(m).boarding else "-", (crew.person(m).brain as Mate).shore, crew.person(m).brain.task]))
		if not crew.site.has("slip"):
			break
	Engine.time_scale = 1.0
	t.ok(crew.can_dock(), "стапель готов")
	var hang := 0.0
	var deep := 0.0
	var tail := Vector3.ZERO
	for p: Build.Piece in G.build.parts.values():
		if p.data.get("form", "") == "slipway" and p.folk == 0:
			for x: float in [-0.5, 0.0, 0.5]:
				var q := p.xf * Vector3(p.size.x * x, -p.size.y * 0.5, 0)
				hang = maxf(hang, q.y - G.world.top(q.x, q.z))
				if -q.y > deep:
					deep = -q.y
					tail = q
	t.ok(hang < 0.45, "полозья на дне: наибольший просвет %.2f м, глубина у конца %.1f м" % [hang, deep])
	await Y._look(t, tail + Vector3(0, 0.6, 0), (tail - crew.depot).cross(Vector3.UP).normalized() * 7.0 + Vector3(0, 0.6, 0), "or_bed")
	for p: Build.Piece in G.build.parts.values():
		if p.data.get("form", "") == "slipway" and p.folk == 0:
			var h := G.ray(p.xf.origin + Vector3(0, 4, 0), p.xf.origin - Vector3(0, 6, 0), G.LAYER_TERRAIN)
			print("      секция y %.2f мир %.2f дно %.2f где %s" % [p.xf.origin.y, G.world.top(p.xf.origin.x, p.xf.origin.z), h.position.y if not h.is_empty() else -99.0, str(p.xf.origin.snapped(Vector3.ONE * 0.1))])
	P.global_position = crew.depot + Vector3(0, 1, 0)
	print("    ", crew.command("dock"))
	Engine.time_scale = 2.0
	for i in 150:
		await t.sec(2.0)
		if i == 8:
			await Y._look(t, ship.global_position + Vector3(0, 1, 0), Vector3(10, 7, 12), "or_back")
			P.global_position = crew.depot + Vector3(0, 1, 0)
		if not is_instance_valid(ship) or ship.docked:
			break
		if i % 8 == 0:
			print("      шлюпок %d %s  на борту %d  путь %d  до стапеля %.0f" % [crew.boats.size(), str(crew.boats.map(func(b: Lighter) -> String: return b._step)), crew.mates.filter(func(m: Dictionary) -> bool: return crew._aboard(crew.person(m))).size(), ship.tow.size(), ship.global_position.distance_to(crew.depot)])
			print("      v ", ship.linear_velocity, " заморожено ", ship.freeze, " цель ", ship.tow, " где ", ship.global_position, " тянет ", ship._drag, " физика ", ship.is_physics_processing(), " на плаву ", ship._afloat, " сон ", ship.sleeping, " утонуло ", ship.sunk, " земля ", G.terrain.loaded(ship.global_position), " игрок ", P.global_position)
	Engine.time_scale = 1.0
	t.ok(not is_instance_valid(ship) or ship.docked, "судно на стапеле")
	await t.sec(2.0)
	var keel: Build.Piece = null
	for p: Build.Piece in G.build.parts.values():
		if p.data.get("form", "") == "keel" and p.folk == 0 and p.xf.origin.distance_to(crew.depot) < 60.0:
			keel = p
	if keel:
		await Y._look(t, keel.xf.origin + Vector3(0, 1, 0), Vector3(9, 5, 9), "or_docked")
