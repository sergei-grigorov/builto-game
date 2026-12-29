extends RefCounted
## Мореходство деревень: чему учатся (l), рейс к соседям (t), пробоина и стапель (s), мачты на плаву (r), подобрали в море
## и влез сам по трапу (v), осадка и рейсы к мелким причалам (p), новосёлы
## шлюпкой с рейда (n), свой матрос отстал - плывёт за судном или не пришёл с берега (w).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.34
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ltsrdkhbv"
	var P := G.player
	var F := G.folk
	var H := F.harbor
	if only.contains("p"):
		await _ports(t, Y)
		if only == "p":
			return
	var v: Dictionary = {}
	var w: Dictionary = {}
	for q in F.around(P.global_position, 5):
		if q.style != "tent" and F._shore(q) and Harbor.water(q, 14.0) > 1.9 and not F._yard(q).is_empty():
			for o in F.around(q.p, 3) if v.is_empty() else []:
				if o.id != q.id and F._shore(o) and v.is_empty():
					var way := Harbor.fairway(Harbor.dock(q, 5.0), Harbor.dock(o, 5.0), 0.7)
					if not way.is_empty():
						v = q
						w = o
	if v.is_empty():
		for q in F.around(P.global_position, 5):
			print("    ", q.name, " ", q.style, " берег ", F._shore(q), " стапель ", F._yard(q).size(), " глубина ", Harbor.water(q, 12.0) if q.get("shore") != null and q.shore else 0.0)
	t.ok(not v.is_empty(), "соседи по воде: %s и %s" % [v.get("name", "-"), w.get("name", "-")])
	if v.is_empty():
		return
	Ages.hurry(v)
	Ages.hurry(w)
	await t.put(v.p + Vector3(8, 1.0, 8))
	await t.sec(7.0)
	if only.contains("l"):
		var s: Array = v.shore
		H.hulls = [{"l": 11.5, "m": 1, "t": 0.0, "x": v.p.x, "z": v.p.z, "river": false, "bad": false, "guns": false}]
		var name := H.tuned(v, "cutter")
		t.ok(name != "cutter" and absf(float(Shipwright.drafts[name].l) - 11.5) < 0.1, "тендер по длине судна игрока: %s" % name)
		t.ok(H.tuned(v, "brig") == "brig", "бриг не подгоняют под тендер")
		t.ok(Shipwright.parts(name, 3).size() > 60, "по такому чертежу строится: %d деталей" % Shipwright.parts(name, 3).size())
		print("    глубина у причала: ", Harbor.water(v, 13.0), " шлюп ", H.fits(v, "sloop"), " бриг ", H.fits(v, "brig"), " галеон ", H.fits(v, "galleon"))
		var river := Exodus._river(s[0] + cos(float(s[2])) * 10.0, s[1] + sin(float(s[2])) * 10.0)
		H.hulls = [{"l": 17.0, "m": 2, "t": 0.0, "x": v.p.x, "z": v.p.z, "river": true, "bad": true, "guns": false}]
		t.ok(not river or not H.fits(v, "brig") and not H.fits(v, "ketch"), "игрок сел на мель в реке - крупное не строят (река: %s)" % river)
		H.hulls = []
	var ship := _moor(v, "dinghy", 3)
	await t.sec(4.0)
	if only.contains("t"):
		v.stock = {"plank": 20, "bread": 12, "rope": 6}
		var coins := int(v.coins)
		var ok := H.set_out(v, w, ship)
		t.ok(ok, "рейс снаряжён")
		if ok:
			var tr: Dictionary = H.trips[0]
			var load := F.freight.of_trip(tr)
			t.ok(load != null and load.lots.size() > 2 and int(v.stock.plank) < 20, "товар выносят к судну: нош %d" % (load.lots.size() if load else 0))
			tr.t = 0.0
			Engine.time_scale = 4.0
			var ashore := 0
			for i in 300:
				await t.sec(2.0)
				ashore += load.count("shore")
				if tr.leg == "out":
					break
			Engine.time_scale = 1.0
			t.ok(load.over and ashore > 0 and int((tr.load as Dictionary).get("plank", 0)) > 0, "погрузили с берега: %s, на берегу лежало %d замеров" % [tr.load, ashore])
			await t.sec(12.0)
			t.ok(tr.leg == "out" and G.flat(ship.global_position).distance_to(G.flat(G.vec(tr.home))) > 5.0, "в пути, прошли %.0f м, людей %d" % [G.flat(ship.global_position).distance_to(G.flat(G.vec(tr.home))), (H._men.get(tr.id, []) as Array).size()])
			await Y._look(t, ship.global_position + Vector3(0, 0.8, 0), Vector3(5, 3, 5), "ha_trip")
			P.global_position = v.p + Vector3(-160, 40, -160)
			P.set_physics_process(false)
			for i in 260:
				G.sky.time += 0.02
				await t.sec(0.05)
				if tr.leg == "stay" or not tr in H.trips:
					break
			if tr.leg != "stay":
				print("    fresh ", tr.get("fresh"), " way ", tr.way)
				print("    рейс: ", tr.leg, " точек ", (tr.way as Array).size(), " мель ", tr.stuck, " час ", G.sky.hour(), " t ", tr.t)
			var was := int((w.get("stock", {}) as Dictionary).get("plank", 0))
			w.stock_day = G.sky.day()
			var out := F.freight.of_trip(tr)
			t.ok(tr.leg == "stay" and out != null, "дошли, разгружаются")
			for i in 100:
				G.sky.time += 0.01
				w.stock_day = G.sky.day()
				await t.sec(0.6)
				if out == null or out.over:
					break
				if i % 10 == 9:
					# Груз не сошёл - видно, на чём встало: где ноши, кто при деле, идут ли часы.
					print("      разгрузка: час %.1f нога %s ноши %s рук на борту %d, берег %s, стоит %.0f, лодок %d, досок у соседей %d, монет у них %d" % [G.sky.hour(), tr.leg, out.lots.map(func(l: Dictionary) -> String: return "%s:%s%s" % [l.id, l.at, "!" if int(l.get("busy", 0)) != 0 else ""]), out.hands, out.land, out.stall, out.ferries.size(), int((w.get("stock", {}) as Dictionary).get("plank", 0)), int(w.coins)])
			t.ok(out.over and int((w.get("stock", {}) as Dictionary).get("plank", 0)) > was, "товар на прилавке соседей: досок %d -> %d" % [was, int((w.get("stock", {}) as Dictionary).get("plank", 0))])
			for i in 260:
				G.sky.time += 0.02
				await t.sec(0.05)
				if not tr in H.trips:
					break
			t.ok(not tr in H.trips and int(v.coins) >= coins, "вернулись домой, монет %d -> %d" % [coins, int(v.coins)])
	P.set_physics_process(true)
	G.sky.time = floorf(G.sky.time) + 1.36
	await t.put(v.p + Vector3(8, 1.0, 8))
	await t.sec(6.0)
	if only.contains("s"):
		ship = _moor(v, "sloop", 3)
		await t.sec(5.0)
		ship.bilge.keel_piece.data.foul = 0.8
		ship.foul = 0.8
		H.haul(v, ship, "scrape", "sloop")
		var j: Dictionary = H.jobs[-1]
		Engine.time_scale = 4.0
		for i in 100:
			await t.sec(3.0)
			if i % 10 == 0:
				var tug: Haulers = (j.ship as Vehicle).hands_on
				print("      тянут: пройдено %.2f, людей %d из %d, на местах %d, ход %.2f, до игрока %.0f м, час %.1f" % [float(j.k), tug.who.size() if is_instance_valid(tug) else 0, tug._need if is_instance_valid(tug) else 0, tug.here() if is_instance_valid(tug) else 0, tug.pace() if is_instance_valid(tug) else 0.0, (j.ship as Vehicle).global_position.distance_to(P.global_position), G.sky.hour()])
			if j.stage == "work":
				break
		Engine.time_scale = 1.0
		t.ok(j.stage == "work", "вытянули на стапель")
		await t.sec(1.0)
		await Y._look(t, (j.ship as Vehicle).global_position + Vector3(0, 1.0, 0), Vector3(7, 4, 7), "ha_slip")
		Engine.time_scale = 4.0
		for i in 100:
			await t.sec(3.0)
			if j.stage != "work":
				break
		Engine.time_scale = 3.0
		t.ok((j.ship as Vehicle).foul < 0.05, "днище чистое: %.2f" % (j.ship as Vehicle).foul)
		Engine.time_scale = 3.0
		for i in 100:
			await t.sec(3.0)
			if not j in H.jobs:
				break
		Engine.time_scale = 1.0
		await t.sec(3.0)
		t.ok(not j in H.jobs and (j.ship as Vehicle)._afloat, "снова на воде")
	if only.contains("r"):
		ship = _moor(v, "sloop", 2)
		await t.sec(4.0)
		var bare: int = ship.rig.spars.size()
		H.jobs.append({"v": v.id, "ship": ship, "why": "rig", "stage": "work", "t": 0.0, "last": G.sky.time, "name": "sloop", "home": G.arr(ship.global_position), "yaw": ship.global_rotation.y})
		var jr: Dictionary = H.jobs[-1]
		await t.put((ship.global_position + Vector3(0, 3.0, 0)).move_toward(v.p, 14.0))
		for i in 150:
			await t.sec(1.0)
			if i % 15 == 0:
				print("      %d с: смотрят %s, у борта %s, сходни %s, рей %d, осталось %s" % [i, Harbor._watched(jr.ship), Harbor._tended(v, jr.ship), not Boarding.gate(v, jr.ship).is_empty(), (jr.ship as Vehicle).rig.spars.size(), (jr.fit as Fitout)._todo.size() if jr.has("fit") else "-"])
			if i == 110 and jr in H.jobs:
				G.player.yaw += PI  # с берега до судна не достать: ставят, пока никто не смотрит
			if not jr in H.jobs and (jr.ship as Vehicle).rig.spars.size() > 0:
				break
		print("    дело закрыто ", not jr in H.jobs, ", рей ", (jr.ship as Vehicle).rig.spars.size(), ", деталей ", (jr.ship as Vehicle).parts.size())
		t.ok(bare == 0 and (jr.ship as Vehicle).rig.spars.size() > 0, "мачты поставили на плаву")
		var js: Vehicle = jr.ship
		for i in 20:
			await t.sec(1.0)
			if js._afloat:
				break
		print("    над водой %.2f глубина %.1f вертикаль %.2f затонуло %s этап %s держат %s заморожено %s" % [js.global_position.y - G.world.water_level(js.global_position.x, js.global_position.z), G.world.water_level(js.global_position.x, js.global_position.z) - G.world.height(js.global_position.x, js.global_position.z), js.global_basis.y.y, js.sunk, jr.stage, js.held, js.freeze])
		t.ok((jr.ship as Vehicle)._afloat and not (jr.ship as Vehicle).sunk, "держится на воде")
		await Y._look(t, (jr.ship as Vehicle).global_position + Vector3(0, 2.0, 0), Vector3(9, 5, 9), "ha_rig")
	if only.contains("d"):
		G.sky.time = floorf(G.sky.time) + 1.36
		await t.sec(1.0)
		# Посадили на мель: откапывают, потом разбирают прямо в воде.
		ship = _moor(v, "sloop", 3)
		await t.sec(4.0)
		v.pile = 0.0
		if v.get("crew"):
			(v.crew as Crew).pile = 0.0
		ship.set_meta("dug", true)
		H.jobs.clear()
		H.jobs.append({"v": v.id, "ship": ship, "why": "strip", "stage": "strip", "t": 0.0, "last": G.sky.time, "wet": true, "all": ship.parts.size(), "got": 0.0, "camp": H._camp(ship)})
		var bits: int = G.loose.get_child_count()
		await t.sec(1.0)
		await Y._look(t, ship.global_position + Vector3(0, 1.0, 0), Vector3(8, 5, 8), "ha_strip")
		# Разбирают люди: сперва дойти, потом снять по охапке.
		Engine.time_scale = 4.0
		for i in 120:
			await t.sec(3.0)
			if i % 12 == 0:
				print("    разбор: деталей ", ship.parts.size() if is_instance_valid(ship) else -1, " получено ", H.jobs[0].got if not H.jobs.is_empty() else -1.0, " живая ", F._live.has(v.id), " час %.1f" % G.sky.hour(), " у судна ", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person)._steps.is_empty() and (q as Person)._steps[0].has("hull")).size(), " люди ", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, v) and not (q as Person)._steps.is_empty() and is_instance_valid(ship)).map(func(q: Person) -> String: return "%.0f м %s %s" % [q.global_position.distance_to(ship.global_position), q._steps[0].do, q._on]))
			if H.jobs.is_empty():
				break
		Engine.time_scale = 1.0
		t.ok(H.jobs.is_empty() and not is_instance_valid(ship) or ship.lost, "судно разобрали")
		t.ok((v.crew as Crew).pile > 3.0 and G.loose.get_child_count() > bits, "лом в куче: %.0f, уплыло досок %d" % [(v.crew as Crew).pile, G.loose.get_child_count() - bits])
		ship = _moor(v, "sloop", 3)
		await t.sec(3.0)
		H.strand(v, ship)
		t.ok(H.jobs[-1].stage == "dig" and str(H.jobs[-1].camp) != "", "сперва откапывают, рядом лагерь")
		H.jobs[-1].t = 0.0
		await t.sec(1.5)
		t.ok(H.jobs.is_empty() or H.jobs[-1].stage != "dig", "решили: %s" % ("на плаву" if H.jobs.is_empty() else H.jobs[-1].why))
		H.jobs.clear()
	if only.contains("h"):
		G.sky.time = floorf(G.sky.time) + 1.36
		await t.sec(1.0)
		# Человек за бортом: подошли, предложили, взяли, довезли.
		ship = _moor(v, "sloop", 3)
		await t.sec(3.0)
		H.trips.clear()
		if H.set_out(v, w, ship):
			var tr: Dictionary = H.trips[-1]
			F.freight._clock(F.freight.of_trip(tr), 9.0)  # погрузка здесь ни при чём
			tr.t = 0.0
			await t.sec(3.0)
			await _near(t, ship)
			P.set_physics_process(true)
			t.ok(tr.leg == "out", "нога %s" % tr.leg)
			tr.hail = 90.0
			tr.told = false
			var c := ship.global_position + ship.global_basis.x * 14.0
			for i in 24:
				var o := ship.global_position + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * 15.0
				if Seaway.depth(o) > Seaway.depth(c) and Seaway.depth(ship.global_position.lerp(o, 0.5)) > 1.6:
					c = o
			print("    судно ", ship.global_position, " игрок был ", P.global_position, " грунт ", G.terrain.loaded(c))
			P.global_position = Vector3(c.x, G.world.water_level(c.x, c.z) - 1.2, c.z)
			await t.sec(1.0)
			t.ok(H._adrift(), "игрок в воде")
			tr.hail = 90.0
			tr.told = false
			for i in 60:
				await t.sec(0.5)
				if i % 6 == 0:
					print("      вода ", P.in_water, " палуба ", P.deck, " судно ", P.vehicle, " мёртв ", P.dead, " y ", P.global_position.y, " рейс ", {"foe": tr.get("foe"), "hired": tr.get("hired"), "stuck": tr.stuck, "leg": tr.leg, "dry": tr.get("dry"), "told": tr.told}, " в списке ", tr in H.trips)
					print("      %.1f м, скорость %.2f, крен носа %.2f, глубина %.1f, на плаву %s, ждёт %.0f" % [G.flat(ship.global_position).distance_to(G.flat(P.global_position)), ship.linear_velocity.length(), ((-ship.global_basis.z) as Vector3).dot((P.global_position - ship.global_position).normalized()), Seaway.depth(ship.global_position), ship._afloat, float(tr.get("hail", 0.0))])
				if tr.told:
					break
			t.ok(tr.told, "подошли и окликнули: %.0f м" % ship.global_position.distance_to(P.global_position))
			P.acts._scan()
			t.ok(P.acts.list.size() >= 2 and t.has_act("Наняться") < 0 and t.has_act("На борт, пассажиром") >= 0, "из воды берут только пассажиром: %s" % ", ".join(P.acts.list.map(func(q: Dictionary) -> String: return q.n)))
			v.rep = -20
			var b0: int = P.bag.count("bread")
			H._aboard(tr, true)
			# Хлеб подаёт матрос: ему ещё дойти по палубе.
			await t.till(func() -> bool: return P.deck == ship and P.is_on_floor() and P.bag.count("bread") > b0, 30.0)
			t.ok(P.deck == ship and P.bag.count("bread") == b0 + 1, "на палубе, хлеба мало из-за славы: на палубе %s, хлеба прибыло %d" % [P.deck == ship, P.bag.count("bread") - b0])
			await Y._look(t, ship.global_position + Vector3(0, 1.0, 0), Vector3(8, 5, 8), "ha_hail")
			P.global_position = ship.global_position + Vector3(0, 2, 0)
			var c1: int = P.bag.count("coin")
			H._wage(tr, ship, v)
			t.ok(P.bag.count("coin") == c1 + 6, "плата меньше: %d" % (P.bag.count("coin") - c1))
			v.rep = 0
			H.trips.clear()
	if only.contains("n"):
		await _settle(t, v, w)
	if only.contains("w"):
		await _astray(t, v, w)
	if only.contains("v"):
		await _climb_up(t, v, w)
	if only.contains("b"):
		G.sky.time = floorf(G.sky.time) + 1.36
		await t.sec(1.0)
		# Доверие команды: накормил - идут, позвал раньше - сдали капитану.
		ship = _moor(v, "sloop", 3)
		await t.sec(3.0)
		H.trips.clear()
		if H.set_out(v, w, ship):
			var tr: Dictionary = H.trips[-1]
			F.freight._clock(F.freight.of_trip(tr), 9.0)
			tr.t = 9.0
			P.set_physics_process(true)
			P.bag.gain({"id": "bread", "n": 12})
			H._aboard(tr, true)
			await t.till(func() -> bool: return P.deck == ship and P.is_on_floor(), 16.0)
			await t.sec(1.0)
			var men: Array = H._men.get(tr.id, [])
			P.acts.list.clear()
			men[0].brain.options(P.acts, men[0])
			print("    ", P.acts.list.map(func(q: Dictionary) -> String: return q.n))
			for i in 2:
				tr.sated = 0.0
				for q: Dictionary in P.acts.list:
					if q.n == Lang.t("Угостить команду: %s %d") % [Lang.low(Items.title("bread")), int(Harbor.treat(men.size())[1])]:
						(q.fn as Callable).call()
						break
			t.ok(float(v.get("bond", 0.0)) >= 2.0, "накормил дважды: доверие %.0f" % float(v.get("bond", 0.0)))
			tr.hired = true
			t.ok(H._adrift_off(ship, v), "высадили в шлюпку")
			# Шлюпку травят на талях, потом в неё спускаются по борту: сам он в воду не попадает.
			var wet := false
			for i in 60:
				await t.sec(0.5)
				wet = wet or P.in_water
				if P.deck != null and P.deck != ship:
					break
			await t.sec(1.0)
			t.ok(not wet, "спустился по борту, а не через воду")
			print("    в воде ", P.in_water, " палуба ", P.deck, " до судна %.1f" % P.global_position.distance_to(ship.global_position))
			t.ok(P.deck != null and P.deck != ship and P.deck._len < 6.0, "стою в шлюпке: %s" % P.deck)
			await Y._look(t, P.global_position + Vector3(0, 0.6, 0), Vector3(6, 4, 6), "ha_dinghy")
			H._aboard(tr, true)
			await t.sec(1.0)
			tr.leg = "out"
			H._hold(tr, ship)
			for i in 20:
				await t.sec(1.0)
				if G.flat(P.global_position).distance_to(G.flat(w.p)) < 90.0:
					break
			print("    игрок ", P.global_position, " порт ", w.p, " берег ", w.shore, " судно ", ship.global_position, " нога ", tr.leg)
			t.ok(G.flat(P.global_position).distance_to(G.flat(w.p)) < 90.0, "довезли до порта: %.0f м, %s" % [G.flat(P.global_position).distance_to(G.flat(w.p)), "острог" if not F.jail.on.is_empty() else "выгнали"])
			if not F.jail.on.is_empty():
				F.jail._free()
			await t.put(v.p + Vector3(8, 1.0, 8))
			await t.sec(6.0)
			H.trips.clear()
	if only.contains("k"):
		G.sky.time = floorf(G.sky.time) + 1.36
		await t.sec(1.0)
		# Команда чужого судна: наняться, напасть, забрать судно.
		ship = _moor(v, "sloop", 3)
		await t.sec(3.0)
		if H.set_out(v, w, ship):
			var tr: Dictionary = H.trips[-1]
			F.freight._clock(F.freight.of_trip(tr), 9.0)
			tr.t = 9.0
			P.set_physics_process(false)
			P.global_position = ship.global_position + Vector3(0, 7, 0)
			await t.sec(2.0)
			var men: Array = H._men.get(tr.id, [])
			t.ok(men.size() == 2, "команда на борту: %d" % men.size())
			tr.hired = true
			var c0: int = P.bag.count("coin")
			H._wage(tr, ship, v)
			t.ok(P.bag.count("coin") == c0 + 14, "нанялся и получил плату")
			var r0 := int(v.rep)
			F.gossip._calm.clear()
			for q: Person in men.duplicate():
				q.hurt(500.0, P.global_position, P)
			await t.sec(1.0)
			t.ok(ship.folk == "" and not tr in H.trips, "судно досталось игроку")
			t.ok(int(v.rep) < r0, "у берега всё видели: %d -> %d" % [r0, int(v.rep)])


## Матрос в воде, а судно уходит: своего ждут и берут на борт. Не пришёл с берега - уходят без него, а он идёт домой.
func _astray(t: Node, v: Dictionary, w: Dictionary) -> void:
	var P := G.player
	var H := G.folk.harbor
	G.sky.time = floorf(G.sky.time) + 1.36
	var ship := _moor(v, "cutter", 3)
	var at := Harbor.dock(v, ship._len)
	var to := Harbor.dock(w, ship._len)
	var spot := Vector3.INF
	for p: Vector3 in Harbor.fairway(at, to, ship.draft() + 0.15):
		for k in 10:
			var o := at.lerp(p, k / 10.0)
			if spot == Vector3.INF and G.flat(o - at).length() > 20.0 and Dockside._floats(o, 0.0, ship._len, ship.draft() + 0.4) and Dockside._floats(o, 1.57, ship._len, ship.draft() + 0.4):
				spot = Vector3(o.x, G.world.water_level(o.x, o.z) + 0.1, o.z)
	t.ok(spot != Vector3.INF, "место в дороге нашлось")
	if spot == Vector3.INF:
		return
	ship.global_position = spot
	ship.reset_physics_interpolation()
	await _near(t, ship)
	H.trips.clear()
	H._men.clear()
	H.trips.append({"id": 79, "from": v.id, "to": w.id, "ship": ship, "at": G.arr(spot), "home": G.arr(spot), "yaw": ship.global_rotation.y, "way": [G.arr(to)], "back": [G.arr(at)], "leg": "load", "t": 0.5, "last": G.sky.time, "need": ship.draft() + 0.15, "load": {}, "stuck": 0.0, "fresh": 0.9})
	var tr: Dictionary = H.trips[-1]
	P.set_physics_process(false)
	P.global_position = spot + Vector3(0, 9, 0)
	await t.sec(3.0)
	var men: Array = (H._men.get(79, []) as Array).duplicate()
	t.ok(men.size() == 4, "команда на борту: %d" % men.size())
	if men.size() < 4:
		return
	# Рулевой остался на берегу и с места не идёт.
	tr.leg = "load"
	tr.t = 0.0
	var helm: Person = H._men[79][0]
	var land := Exodus.shore_near(spot, 60.0)
	for i in 20:
		if land == Vector3.INF or G.flat(land - spot).length() > 18.0:
			break
		land += (at - spot).normalized() * 1.5  # от борта подальше: иначе перелезет сразу
		land.y = G.world.top(land.x, land.z) + 0.1
	print("    берег в %.0f м от судна" % G.flat(land - spot).length())
	(helm.brain as Harbor.Hand).landed = true
	helm.boarding = null
	helm.global_position = land
	helm.reset_physics_interpolation()
	Engine.time_scale = 3.0
	var gone := 0
	for i in 160:
		await t.sec(1.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		tr.last = G.sky.time
		P.global_position = ship.global_position + Vector3(0, 9, 0)
		if tr.leg != "load":
			break
		gone = i + 1
		if helm.brain is Harbor.Hand:
			helm.boarding = null
			helm.global_position = land
	Engine.time_scale = 1.0
	var left: Array = H._men.get(79, [])
	t.ok(gone > 60 and gone < 160 and left.size() == 3 and not helm in left and left.filter(func(o: Person) -> bool: return (o.brain as Harbor.Hand).helm).size() == 1, "рулевого с берега ждали %d с и ушли без него: на борту %d, у руля другой" % [gone, left.size()])
	t.ok(is_instance_valid(helm) and not helm.dead and not helm.brain is Harbor.Hand, "оставшийся пошёл домой")
	var q: Person = men[2]
	q.boarding = null
	(q.brain as Harbor.Hand).landed = true
	q.collision_layer = G.LAYER_BODY
	q.global_position = ship.global_transform * Vector3(16.0, 0, 0)
	q.reset_physics_interpolation()
	var from := ship.global_position
	var took := 0
	var drift := 0.0
	for i in 100:
		await t.sec(1.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		tr.last = G.sky.time
		P.global_position = ship.global_position + Vector3(0, 9, 0)
		if not (q.brain as Harbor.Hand).landed and q.boarding == null:
			break
		took = i + 1
		drift = maxf(drift, G.flat(ship.global_position - from).length())
	var in_ := ship.to_local(q.global_position)
	t.ok(took < 100 and absf(in_.x) < ship._wide * 0.5 and in_.y > 0.2 and drift < 6.0, "матроса за бортом дождались: взяли за %d с, судно за это время отошло на %.1f м, он на судне в (%.1f, %.1f, %.1f)" % [took, drift, in_.x, in_.y, in_.z])
	from = ship.global_position
	Engine.time_scale = 3.0
	for i in 60:
		await t.sec(1.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		tr.last = G.sky.time
		P.global_position = ship.global_position + Vector3(0, 9, 0)
	t.ok(G.flat(ship.global_position - from).length() > 10.0 and (H._men.get(79, []) as Array).size() == 3, "и пошли дальше втроём: %.0f м" % G.flat(ship.global_position - from).length())
	H.trips.clear()
	H._men.clear()
	P.set_physics_process(true)


## Игрок над судном, пока вода и дно вокруг не подгрузятся.
func _near(t: Node, ship: Vehicle) -> void:
	G.player.set_physics_process(false)
	for i in 60:
		G.player.global_position = ship.global_position + Vector3(0, 9, 0)
		await t.sec(0.5)
		if i > 3 and G.terrain.loaded(ship.global_position) and G.terrain._running == 0 and G.terrain._want.is_empty():
			break


## Судно подобрало из воды: остановилось, спустило трап, человек влез сам и едет попутчиком.
func _climb_up(t: Node, v: Dictionary, w: Dictionary) -> void:
	var P := G.player
	var H := G.folk.harbor
	G.sky.time = floorf(G.sky.time) + 1.36
	v.rep = 5
	await t.sec(1.0)
	var ship := _moor(v, "cutter", 3)
	await t.sec(3.0)
	H.trips.clear()
	var ok := H.set_out(v, w, ship)
	t.ok(ok, "тендер вышел в рейс")
	if not ok:
		return
	var tr: Dictionary = H.trips[-1]
	G.folk.freight._clock(G.folk.freight.of_trip(tr), 9.0)
	tr.t = 0.0
	await t.sec(3.0)
	await _near(t, ship)
	P.set_physics_process(true)
	var c := ship.global_position + ship.global_basis.x * 14.0
	for i in 24:
		var o := ship.global_position + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * 15.0
		if Seaway.depth(o) > Seaway.depth(c) and Seaway.depth(ship.global_position.lerp(o, 0.5)) > 1.6:
			c = o
	P.deck = null
	P.global_position = Vector3(c.x, G.world.water_level(c.x, c.z) - 1.2, c.z)
	await t.sec(1.0)
	print("    игрок ", P.global_position.snappedf(0.1), ", пускали с ", c.snappedf(0.1), ", вода над ним ", G.water.level(P.global_position), ", дно ", snappedf(G.world.top(P.global_position.x, P.global_position.z), 0.1), ", в воде ", P.in_water, ", верхом ", P.mount, ", палуба ", P.deck, ", до судна ", snappedf(G.flat(ship.global_position).distance_to(G.flat(P.global_position)), 0.1), ", земля ", G.terrain.loaded(P.global_position))
	t.ok(H._adrift(), "человек в воде")
	var plumb := Plumb.new(ship)
	tr.hail = 90.0
	tr.told = false
	await t.till(func() -> bool: return tr.told, 40.0)
	t.ok(tr.told, "подошли и окликнули")
	# Ждём по часам игры: на медленной машине полминуты настоящих - это считаные секунды у матросов.
	var calm := 0.0
	var fast := 0.0
	for i in 90:
		await t.sec(0.5)
		if ship.side_ladder:
			calm = maxf(calm, ship.side_ladder._calm)
			# Ещё висит прежний, причальный, и его как раз тянут наверх: это не в счёт.
			if not ship.side_ladder.pieces.is_empty() and ship.side_ladder._job != "up":
				break
		fast = maxf(fast, G.flat(ship.linear_velocity).length())
	print("    спокойно стояло до %.1f с, ход до %.2f м/с, дело у трапа «%s»" % [calm, fast, ship.side_ladder._job if ship.side_ladder else "-"])
	var got: Array = ship.side_ladder.pieces if ship.side_ladder else []
	await t.sec(2.0)
	t.ok(not got.is_empty(), "легли в дрейф и спустили трапов: %d, скорость %.2f" % [got.size(), ship.linear_velocity.length()])
	if got.is_empty():
		var l := ship.side_ladder
		plumb.stop()
		print("    трап ", l, " стоит с ", l._calm if l else -1.0, " можно ", l._fit() if l else false, " ищут ", l._side if l else 0.0, " до игрока %.0f" % ship.global_position.distance_to(P.global_position), " якорь ", ship.moored, " ждёт ", tr.hail, " окликнули ", tr.told, " в воде ", P.in_water, " | на плаву ", ship._afloat, " затонуло ", ship.sunk, " тянут ", ship.hauling, " на борту ", ship.stowed, " колёс ", ship._wheels.size(), " киль ", ship.bilge.keel_piece != null, " враг ", l._foe() if l else false, " флаг ", ship.folk, " слава ", v.rep, " ", w.rep, " держат ", ship.held, " стоп ", ship.freeze)
		return
	var p: Build.Piece = got[0]
	for q: Build.Piece in got:
		if (ship.global_transform * q.xf.origin).distance_to(P.global_position) < (ship.global_transform * p.xf.origin).distance_to(P.global_position):
			p = q
	# Судно подходит носом: трап у середины, к нему огибают скулу.
	var by := ship.global_transform * (p.xf.origin + Vector3(5.0 * float(p.data.side), 0, 0))
	# Трап бывает один и с другого борта: сквозь корпус не проплыть, огибают нос.
	var round_ := signf(ship.to_local(P.global_position).x) != signf(float(p.data.side))
	for i in 500:
		var d := ship.global_transform * p.xf.origin - P.global_position
		if round_:
			var o := ship.to_local(P.global_position)
			var bow := Vector3(signf(o.x) * (ship._wide * 0.5 + 3.0), 0, -ship._len * 0.5 - 3.0) if o.z > -ship._len * 0.5 - 2.0 else Vector3(float(p.data.side) * (ship._wide * 0.5 + 3.0), 0, -ship._len * 0.5 - 3.0)
			d = ship.global_transform * bow - P.global_position
			round_ = signf(o.x) != signf(float(p.data.side)) or absf(o.x) < ship._wide * 0.5 + 1.0
		elif by != Vector3.INF:
			d = by - P.global_position
			if G.flat(d).length() < 1.5:
				by = Vector3.INF
		var on := ship.to_local(P.global_position)
		if P.deck == ship and not P.climbing:
			d = ship.global_position - P.global_position  # с привального бруса и планширя - внутрь, а не стоять на краю
		if P.deck != ship or not P.climbing:
			P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.2 if on.y > -1.8 else 1.2  # затянуло под днище - сперва наверх
		P.stick = Vector2(0, -1)
		if on.y < -3.0 and i % 10 == 0:
			var g := P.global_position
			print("      под днищем: в осях судна %s, дно на %.1f, сам на %.1f, порода %.2f, палуба %s, в воде %s, умер %s, силы %.0f, ход %s, земля %s" % [on.snappedf(0.1), G.world.top(g.x, g.z), g.y, G.world.density(g + Vector3(0, 0.55, 0)), P.deck, P.in_water, P.dead, P.energy, P.velocity.snappedf(0.1), G.terrain.loaded(g)])
		await t.sec(0.1)
		if P.deck == ship and P.is_on_floor() and not P.climbing and absf(on.x) < ship._wide * 0.5 - 0.5 and on.y > Mate.on_deck(ship, Vector3(0, 0, on.z)).y - 0.6:
			break
	P.stick = Vector2.ZERO
	t.ok(P.deck == ship and P.is_on_floor(), "доплыл и влез по трапу сам, ждать ещё %.0f с" % float(tr.hail))
	if P.deck != ship:
		print("    застрял: в осях судна ", ship.to_local(P.global_position).snappedf(0.1), " трап ", p.xf.origin.snappedf(0.1), " борт ", p.data.side, " лезет ", P.climbing, " в воде ", P.in_water, " трапов ", ship.side_ladder.pieces.size() if ship.side_ladder else -1)
	t.ok(tr.told and float(tr.hail) > 0.0, "судно ждёт, что скажет человек")
	print("    рейс: в деле %s, нога %s, на мели %.3f, садилось %d, на сухом %.1f с, сколько уже на борту %.1f с, глубина %.1f при нужной %.1f, точек пути %d" % [tr in H.trips, tr.leg, float(tr.stuck), int(tr.get("hits", 0)), float(tr.get("dry", 0.0)), float(tr.get("board", 0.0)), Seaway.depth(ship.global_position), float(tr.need), (tr.way as Array).size()])
	# Судно дрейфует и качается, поэтому место человека смотрим в осях судна.
	var was := ship.to_local(P.global_position)
	await t.till(func() -> bool: return tr.get("lift", false), 16.0)
	t.ok(tr.get("lift", false) and ship.to_local(P.global_position).distance_to(was) < 1.5, "промолчал - взяли попутчиком и с места не сдёрнули: %.1f м" % ship.to_local(P.global_position).distance_to(was))
	var from := ship.global_position
	var tick := [0]
	var swing := [0.0, 0.0, 0]  # сколько рад повернулось на месте всего, сколько из них без рук и сколько людей видели у шестов
	var clock := [Time.get_ticks_msec()]
	await t.till(func() -> bool:
		var sec := (Time.get_ticks_msec() - int(clock[0])) * 0.001
		clock[0] = Time.get_ticks_msec()
		# Качка водит нос туда и обратно, поворот - только в одну сторону: складывают со знаком. На мели и в промере никто и не крутит.
		if tr.get("spin", false) and float(tr.stuck) <= 0.0 and not H._anew.has(tr.id):
			var crew := ship.deck_line.count() if ship.deck_line else 0
			swing[0] += ship.angular_velocity.y * sec
			swing[1] += ship.angular_velocity.y * sec if crew == 0 else 0.0
			swing[2] = maxi(swing[2], crew)
		if Time.get_ticks_msec() - int(tick[0]) > 2000:
			tick[0] = Time.get_ticks_msec()
			var c1: Vector3 = G.vec(tr.way[0]) if not (tr.way as Array).is_empty() else ship.global_position
			var near := []
			for n: Node in G.game.vehicles.get_children():
				if n is Vehicle and n != ship and (n as Vehicle).global_position.distance_to(ship.global_position) < 25.0:
					near.append("%.1f м длиной, до него %.1f, якорь %s" % [(n as Vehicle)._len, (n as Vehicle).global_position.distance_to(ship.global_position), (n as Vehicle).moored])
			var hits := {}
			var body := PhysicsServer3D.body_get_direct_state(ship.get_rid())
			for i in body.get_contact_count():
				var o := body.get_contact_collider_object(i)
				if not o is CharacterBody3D:
					hits["%s слой %d" % [o.get_class() if o else "?", (o as CollisionObject3D).collision_layer if o is CollisionObject3D else -1]] = ship.to_local(body.get_contact_collider_position(i)).snappedf(0.1)
			var ahead := ship.global_position - ship.global_basis.z * (ship._len * 0.5)
			print("        село %s, осадка %.2f, нужно %.2f, под носом %.1f, у шестов %d, отходят кормой %.0f, сталкивают %.0f с, мельче всего вокруг %.1f, ведут %s на %.1f, рядом %s, касается %s" % [ship.stuck, ship.draft(), float(tr.need), Seaway.depth(ahead), ship.deck_line.count() if ship.deck_line else 0, float(tr.get("astern", 0.0)), float(tr.get("pry", -1.0)), Harbor._ring(ship, ship.global_position), ship._to.snappedf(0.1), ship._to_k, near, hits])
			print("      отход: корпус над водой %.2f, вниз %.2f, прошли %.1f, ход %.2f, нога %s, точек %d, до конца %.0f м, до первой %.0f м, нос %.1f к ней, глубина %.1f, на мели %.3f, садилось %d, упёрлось %d, промер %s, якорь %s, шлюпка %s, касаний %d, трапов %d «%s» спокойно %.1f" % [ship.global_position.y - G.water.level(ship.global_position), -ship.linear_velocity.y, G.flat(ship.global_position).distance_to(G.flat(from)), G.flat(ship.linear_velocity).length(), tr.leg, (tr.way as Array).size(), G.flat(G.vec(tr.way[-1]) - ship.global_position).length() if not (tr.way as Array).is_empty() else 0.0, G.flat(c1 - ship.global_position).length(), (-ship.global_basis.z * Vector3(1, 0, 1)).signed_angle_to((c1 - ship.global_position) * Vector3(1, 0, 1), Vector3.UP), Seaway.depth(ship.global_position), float(tr.stuck), int(tr.get("hits", 0)), int(tr.get("balk", 0)), H._anew.has(tr.id), ship.moored, tr.get("stop", false), PhysicsServer3D.body_get_direct_state(ship.get_rid()).get_contact_count(), ship.side_ladder.pieces.size(), ship.side_ladder._job, ship.side_ladder._calm])
		return ship.side_ladder.pieces.is_empty() and G.flat(ship.global_position).distance_to(G.flat(from)) > 4.0, 80.0)  # к шестам ещё надо дойти, а разворачивают руками не быстро
	plumb.stop()
	t.ok(ship.side_ladder.pieces.is_empty() and G.flat(ship.global_position).distance_to(G.flat(from)) > 4.0, "пошли дальше и подняли трап: прошли %.0f м, ход %.1f м/с" % [G.flat(ship.global_position).distance_to(G.flat(from)), G.flat(ship.linear_velocity).length()])
	t.ok(absf(swing[0]) < 0.5 and absf(swing[1]) < 0.3 or absf(swing[1]) < 0.3 and int(swing[2]) > 0, "на месте разворачивают люди: повернули на %.1f рад, из них без рук %.1f, у шестов до %d" % swing)
	t.ok(plumb.worst < Plumb.DROP and plumb.high < Plumb.HIGH, "корпус держит вода: вниз не быстрее %.1f м/с, над водой не выше %.1f м" % [plumb.worst, plumb.high])
	t.ok(P.deck == ship and not P.in_water, "человек на палубе: %s" % (ship.global_transform.affine_inverse() * P.global_position).snappedf(0.1))
	P.deck = null
	H.trips.clear()
	# То же со своим судном: стоит с человеком на палубе, никем не ведомое.
	var mine := _moor(v, "cutter", 3)
	mine.folk = ""
	await t.sec(4.0)
	mine.moored = false
	P.set_physics_process(true)
	P.global_position = mine.global_transform * (Mate.on_deck(mine, Vector3.ZERO) + Vector3(0, 0.4, 0))
	P.velocity = Vector3.ZERO
	var own := Plumb.new(mine)
	await t.sec(15.0)
	own.stop()
	t.ok(own.worst < Plumb.DROP and own.high < Plumb.HIGH, "и своё судно тоже: вниз не быстрее %.1f м/с, над водой не выше %.1f м, на палубе %s" % [own.worst, own.high, P.deck == mine])
	P.deck = null


func _moor(v: Dictionary, kind: String, stage: int) -> Vehicle:
	# У причала должно быть пусто: суда прошлых проверок мешают друг другу.
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and G.flat((n as Vehicle).global_position).distance_to(Vector2(v.shore[0], v.shore[1])) < 60.0:
			(n as Vehicle).lost = true
			n.queue_free()
	var p := Harbor.dock(v, float(Shipwright.PLANS[kind].l))
	var a := float(v.shore[2])
	var s := Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, a), p), stage)
	s.folk = str(v.id)
	s.moored = true
	return s


## Лот у борта: каждый шаг физики смотрит, на воде ли корпус и не проваливается ли он. Волна при полном шторме опускает судно
## не быстрее 0,9 м/с, а потерявшее опору за четверть секунды уходит быстрее DROP.
class Plumb:
	const DROP := 2.0
	var s: Vehicle
	const HIGH := 1.5
	var worst := 0.0  # быстрее всего вниз, м/с
	var high := -INF  # выше всего над водой, м
	var _met := false
	var _log: Array[String] = []
	var _was := ""
	var _tail := 0
	var _shown := 0
	var _n := 0

	func _init(ship: Vehicle) -> void:
		s = ship
		s.get_tree().physics_frame.connect(_step)

	func stop() -> void:
		if s != null and is_instance_valid(s) and s.get_tree().physics_frame.is_connected(_step):
			s.get_tree().physics_frame.disconnect(_step)

	func _marks() -> String:
		var l := s.side_ladder
		return "на плаву %s, затонуло %s, держат %s, стоп %s, шаг %s, тянут %s, на борту %s, пропало %s, спит %s, дремлет %s, якорь %s, рулит игрок %s, киль %s, деталей %d, столбиков %d, отсеков %d, кучек %d, земля %s, трапов %d «%s», можно %s, на палубе игрок %s, рейс «%s»" % [
			s._afloat, s.sunk, s.held, s.freeze, s.is_physics_processing(), s.hauling, s.stowed != null, s.lost, s.sleeping, s._nap, s.moored, s.driven, s.bilge.keel_piece != null, s.parts.size(), s._cols.size() / 5, s.bilge.rooms.size(), s._solid.size(), G.terrain.loaded(s.global_position),
			l.pieces.size() if l else -1, l._job if l else "", l._sound() if l else false, G.player.deck == s, s.folk]

	func _step() -> void:
		if not is_instance_valid(s):
			return
		_n += 1
		var p := s.global_position
		var raw := G.world.water_level(p.x, p.z)
		var vy := s.linear_velocity.y
		worst = maxf(worst, -vy)
		var over := p.y - G.water.level(p)
		high = maxf(high, over)
		if over > 1.0 and not _met:
			_met = true
			print("      корпус вышел из воды на %.2f, вверх %.2f; касается:" % [over, vy])
			var b := PhysicsServer3D.body_get_direct_state(s.get_rid())
			for i in b.get_contact_count():
				var who := b.get_contact_collider_object(i)
				print("        %s, слой %s, точка в осях судна %s, нормаль %s" % [(who as Node).name if who is Node else str(who), (who as CollisionObject3D).collision_layer if who is CollisionObject3D else -1, s.to_local(b.get_contact_collider_position(i)).snappedf(0.1), b.get_contact_local_normal(i).snappedf(0.1)])
		var now := _marks()
		var fresh := now != _was
		if fresh and _shown < 40:
			_shown += 1
			print("      лот %d: %s" % [_n, now])
		_was = now
		var o := s.to_local(G.player.global_position)
		var line := "        шаг %d: корпус %.2f, вода %.2f с волной %.2f, дно %.2f, вниз %.2f, вбок %.2f, крен %.2f, масса %.0f, вода в трюме %.2f из %.2f, касаний %d, игрок %s" % [_n, p.y, raw, G.water.level(p), G.world.top(p.x, p.z), -vy, G.flat(s.linear_velocity).length(), s.global_basis.y.y, s.mass, s.water, s._room, PhysicsServer3D.body_get_direct_state(s.get_rid()).get_contact_count(), o.snappedf(0.1)]
		if _tail > 0:
			_tail -= 1
			if _tail % 5 == 0:
				print(line)
			return
		_log.append(line)
		if _log.size() > 24:
			_log.pop_front()
		if vy < -DROP and _tail == 0:
			_tail = 90
			print("      корпус проваливается: ", now)
			for q in _log:
				print(q)
			_log.clear()


## Осадка по счёту и на деле, и что с рейсами: сколько дорог находилось по прежней, заниженной осадке и сколько находится по настоящей;
## к причалу, на рейд или никак.
func _ports(t: Node, Y: RefCounted) -> void:
	var F := G.folk
	var P := G.player
	var home := P.global_position
	var towns: Array = F.around(home, 6).filter(func(v: Dictionary) -> bool: return v.style != "tent" and F._shore(v))
	var pairs := []
	for a: Dictionary in towns:
		for b: Dictionary in F.around(a.p, 2):
			if b.id != a.id and b.style != "tent" and F._shore(b) and pairs.size() < 40:
				pairs.append([a, b])
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 9, 26)
	await t.sec(5.0)
	var sum := Vector4i.ZERO
	for kind: String in ["dinghy", "sloop", "cutter", "ketch", "brig"]:
		var s := Shipwright.spawn(kind, Transform3D(Basis.IDENTITY, sea + Vector3(0, 0.1, 0)))
		s.moored = true
		await t.sec(9.0)
		var k: Build.Piece = s.bilge.keel_piece
		# На волне судно ходит вверх и вниз: меряют от живой воды и в среднем.
		var real := 0.0
		for i in 60:
			real += (G.water.level(s.global_position) - (s.global_transform * k.xf * Vector3(0, -Shaped.KEEL.x * 0.5 - Shaped.deep(k.data, k.size.x), 0)).y) / 60.0
			await t.sec(0.12)
		var was := clampf(s.mass / 1000.0 / maxf(1.0, s._len * s._wide * 0.55), 0.25, 5.5) + 0.25
		was = maxf(was, float(k.data.draw) + 0.35) if k.data.has("draw") else was
		var now := s.draft()
		t.ok(now > real - 0.15 and (now < real + 0.15 or is_equal_approx(now, was)), "%s, длина %.1f: киль на %.2f, осадка по счёту %.2f, раньше считали %.2f" % [kind, s._len, real, now, was])
		var l := s._len
		s.lost = true
		s.queue_free()
		var n := {"раньше": 0, "теперь": 0, "к причалу": 0, "на рейд": 0, "нет рейда": 0, "нет дороги": 0, "раньше садились у причала": 0}
		for q: Array in pairs:
			var from := Harbor.dock(q[0], l)
			var pier := Harbor.dock(q[1], l)
			var old := not Harbor.fairway(from, pier, was + 0.15).is_empty()
			var to := Harbor.haven(q[1], l, now + 0.15, from)
			var way := Harbor.route(from, q[1], l, now + 0.15)
			n["раньше"] += int(old)
			n["раньше садились у причала"] += int(old and Dockside._deep(pier) < real)
			n["теперь"] += int(not way.is_empty())
			if not way.is_empty():
				n["к причалу" if to.is_equal_approx(pier) else "на рейд"] += 1
			elif old:
				n["нет рейда" if to == Vector3.INF else "нет дороги"] += 1
				print("      пропал: %s, %s - %s, у причала %.1f, %s" % [kind, q[0].name, q[1].name, Dockside._deep(pier), "рейда нет" if to == Vector3.INF else "рейд на %.1f, до причала %.0f м" % [Dockside._deep(to), G.flat(to).distance_to(G.flat(pier))]])
		sum += Vector4i(n["раньше"], n["теперь"], n["на рейд"], n["нет рейда"] + n["нет дороги"])
		print("    %s, пар %d: %s" % [kind, pairs.size(), n])
		await t.sec(0.3)
	t.ok(sum.x > 0 and sum.w == 0, "рейсов раньше %d, теперь %d, из них на рейд %d; прежних пропало %d" % [sum.x, sum.y, sum.z, sum.w])
	P.global_position = home
	P.set_physics_process(true)


## Новосёлы с рейда: пятеро за две ходки, на глазах, и судно их дожидается.
func _settle(t: Node, v: Dictionary, w: Dictionary) -> void:
	var P := G.player
	var H := G.folk.harbor
	G.sky.time = floorf(G.sky.time) + 1.36
	var ship := _moor(v, "cutter", 3)
	var out := Vector3(cos(float(v.shore[2])), 0, sin(float(v.shore[2])))
	var at := Harbor.dock(v, ship._len)
	var spot := Vector3.INF
	for r in range(26, 200, 4):
		for k in 16:
			var o := at + out.rotated(Vector3.UP, k * TAU / 16.0) * r
			if spot == Vector3.INF and [0.0, 0.8, 1.6, 2.4].any(func(a: float) -> bool: return Dockside._floats(o, a, ship._len, ship.draft() + 0.2)) and not Harbor.fairway(o, at, 0.5).is_empty():
				spot = Vector3(o.x, G.world.water_level(o.x, o.z) + 0.1, o.z)
	print("    до причала %.0f м, глубина %.1f" % [spot.distance_to(at), Seaway.depth(spot)] if spot != Vector3.INF else "    глубина у причала %.1f" % Seaway.depth(at))
	t.ok(spot != Vector3.INF, "место на рейде нашлось")
	if spot == Vector3.INF:
		return
	ship.global_position = spot
	ship.reset_physics_interpolation()
	await _near(t, ship)
	H.trips.clear()
	var men := []
	for i in 5:
		men.append({"village": w.id, "index": 40 + i, "name": "Новый%d" % i})
	H.trips.append({"id": 77, "from": w.id, "to": v.id, "ship": ship, "at": G.arr(spot), "home": G.arr(spot), "yaw": ship.global_rotation.y, "way": [G.arr(spot)], "back": [G.arr(spot)], "leg": "stay", "t": 0.0, "last": G.sky.time, "need": ship.draft() + 0.15, "load": {}, "stuck": 0.0, "settlers": men.duplicate()})
	var tr: Dictionary = H.trips[-1]
	P.set_physics_process(false)
	P.global_position = spot.move_toward(at, minf(30.0, spot.distance_to(at) * 0.5)) + Vector3(0, 9, 0)  # ближе 95 м к судну
	var was := Kin.size(v)
	var boats := 0
	var sat := 0
	var gone := false
	Engine.time_scale = 3.0
	for i in 400:
		await t.sec(1.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		tr.last = G.sky.time
		var list: Array = G.folk.dockside.tenders.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Settlers and not (n as Tender).done)
		boats = maxi(boats, list.size())
		if not list.is_empty():
			sat = maxi(sat, (list[0] as Settlers).riders.size())
		gone = gone or tr.leg != "stay" and tr.has("settlers")
		if i % 15 == 0:
			print("      %d с: шлюпка %s, в ней %d, ещё на судне %d, жителей %d, нога %s" % [i, (list[0] as Tender)._step if not list.is_empty() else "-", (list[0] as Settlers).riders.size() if not list.is_empty() else 0, (tr.get("settlers", []) as Array).size(), Kin.size(v), tr.leg])
		if not tr.has("settlers") and list.is_empty():
			break
	Engine.time_scale = 1.0
	t.ok(boats == 1 and sat == Settlers.ABOARD, "свозит шлюпка: лодок %d, за раз до %d" % [boats, sat])
	t.ok(not tr.has("settlers") and Kin.size(v) == was + 5 and not gone, "сошли все: было %d, стало %d, судно дождалось %s" % [was, Kin.size(v), not gone])
	H.trips.clear()
	# Судно без трюма: сидят на палубе ещё до высадки, и в шлюпку идут те же люди. А уплыл игрок и вернулся - застал оставшихся.
	ship.lost = true
	ship.queue_free()
	await t.sec(1.0)
	ship = Shipwright.spawn("sloop", Transform3D(Basis(Vector3.UP, float(v.shore[2])), spot), 3)
	ship.folk = str(w.id)
	ship.moored = true
	await t.sec(4.0)
	print("    трюм у шлюпа: ", not Boarding.hold_out(ship).is_empty())
	men = []
	for i in 7:
		men.append({"village": w.id, "index": 60 + i, "name": "Палубный%d" % i})
	H.trips.append({"id": 78, "from": w.id, "to": v.id, "ship": ship, "at": G.arr(spot), "home": G.arr(spot), "yaw": ship.global_rotation.y, "way": [G.arr(spot + out * 40.0)], "back": [G.arr(spot)], "leg": "out", "t": 0.0, "last": G.sky.time, "need": ship.draft() + 0.15, "load": {}, "stuck": 0.0, "fresh": 0.9, "settlers": men.duplicate()})
	tr = H.trips[-1]
	await t.sec(2.0)
	var deck: Array = (Settlers.aboard.get(78, []) as Array).map(func(r: Array) -> Person: return r[0])
	var ids := deck.map(func(q: Person) -> int: return q.get_instance_id())
	var off := 0.0
	for q: Person in deck:
		var o := ship.to_local(q.global_position)
		off = maxf(off, maxf(absf(o.x) / (ship._wide * 0.5), absf(o.z) / (ship._len * 0.5)))
	t.ok(deck.size() == 7 and off < 1.0 and deck.all(func(q: Person) -> bool: return q.state == "sit"), "в пути сидят на палубе: %d из 7, дальше всех от середины на %.2f" % [deck.size(), off])
	tr.leg = "stay"
	was = Kin.size(v)
	var same := 0
	Engine.time_scale = 3.0
	for i in 200:
		await t.sec(1.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		tr.last = G.sky.time
		var list: Array = G.folk.dockside.tenders.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Settlers and not (n as Tender).done)
		if not list.is_empty() and (list[0] as Settlers).riders.size() == Settlers.ABOARD:
			same = (list[0] as Settlers).riders.filter(func(r: Array) -> bool: return is_instance_valid(r[0]) and (r[0] as Person).get_instance_id() in ids).size()
			if (list[0] as Tender)._step == "row":
				break
	Engine.time_scale = 1.0
	t.ok(same == Settlers.ABOARD, "в шлюпку сели те же люди: %d" % same)
	var here := P.global_position
	P.global_position = here + out * 500.0
	await t.sec(5.0)
	var far := ship.get_node_or_null("riders") as MeshInstance3D
	t.ok(far != null and far.visible and int(far.get_meta("n")) == 3, "издали на палубе фигурки оставшихся: %s" % (far.get_meta("n") if far else "нет"))
	var left: int = (tr.get("settlers", []) as Array).size()
	t.ok(left == 3 and Kin.size(v) == was + 4, "игрок уплыл: кто был в шлюпке, на берегу, на судне осталось %d, жителей %d -> %d" % [left, was, Kin.size(v)])
	P.global_position = here
	await t.sec(6.0)
	far = ship.get_node_or_null("riders") as MeshInstance3D
	t.ok(far == null or not far.visible, "вблизи фигурок нет, на их местах люди")
	var on: int = (Settlers.aboard.get(78, []) as Array).size() + G.folk.dockside.tenders.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Settlers and not (n as Tender).done).map(func(n: Settlers) -> int: return n.riders.size()).reduce(func(a: int, b: int) -> int: return a + b, 0)
	t.ok((tr.get("settlers", []) as Array).size() == 3 and on == 3, "вернулся: на судне и в шлюпке видно %d из 3" % on)
	G.sky.time = floorf(G.sky.time) + 0.40
	P.global_position = here + out * 500.0
	await t.sec(5.0)
	G.sky.time += 0.25
	await t.sec(5.0)
	t.ok(not tr.has("settlers") and Kin.size(v) == was + 7, "без него довезли по часам: жителей %d -> %d" % [was, Kin.size(v)])
	P.global_position = here
	H.trips.clear()
	P.set_physics_process(true)
