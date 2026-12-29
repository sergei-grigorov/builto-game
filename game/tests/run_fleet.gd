extends RefCounted
## Флот деревни: без игрока судов нет; он спустил судно - артель закладывает лодку на стапеле и спускает её сама.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 5.0)
	var F := G.folk
	var v := {}
	for q in F.around(G.player.global_position, 6):
		# Узкая мелкая речка лодку не пропустит, и деревня её не заложит: берём ту, где вода годится.
		if F._shore(q) and not F._yard(q).is_empty() and F.harbor.fits(q, "boat") and F.harbor.fits(q, "sailboat"):
			v = q
			break
	t.ok(not v.is_empty(), "есть деревня у воды: %s" % v.get("name", "нет"))
	if v.is_empty():
		return
	print("    стапель ", v.yard, " причал ", v.shore)
	v.done = ["fire", "house", "house", "field", "well", "house"]
	v.plots = []
	v.done.resize(0)
	var c: Vector3 = v.p
	await t.put(t.ground(c.x - 90, c.z) + Vector3(0, 1, 0))
	await t.sec(9.0)
	t.ok(not v.done.has("boat"), "пока игрок не строил судов, их нет и у деревни: %s" % [v.done])
	await t.put(t.ground(v.yard[0], v.yard[1]) + Vector3(0, 1, 0))
	await t.sec(6.0)
	G.sky.time = floorf(G.sky.time) + 0.36
	F.era["ship"] = true
	var kinds := ["boat", "sailboat"]
	for i in 2:
		if i == 1:
			F.era["sail"] = true
		for n in 14:  # сперва дома и причал, лодка - шестой-седьмой
			if not (v.queue as Array).is_empty():
				F._finish(v)
			v.stage = ""
			F._start_next(v)
			if v.get("crew"):
				(v.crew as Crew).begin(v.done[-1])
			if v.done[-1] == kinds[i]:
				break
		t.ok(v.done[-1] == kinds[i], "заложили: %s, деталей %d" % [v.done[-1], v.queue.size()])
		var s: Vector3 = v.site
		var side := Vector3(-float(v.yard[3]), 0, float(v.yard[2]))
		await t.put(t.ground(s.x + side.x * 6.5 - float(v.yard[2]) * 2.0, s.z + side.z * 6.5 - float(v.yard[3]) * 2.0) + Vector3(0, 0.4, 0))
		await t.aim(s + Vector3(0, 0.5, 0))
		await t.till(func() -> bool: return not (v.queue as Array).is_empty(), 60.0)  # чертёж судна считает рабочий поток
		var n0: int = v.queue.size()
		(v.crew as Crew).pile = 24.0
		if i == 0:
			for q in 30:
				await t.sec(8.0)
				var who := ""
				for w in F.people:
					who += "%s %s %.0f м | " % [w.role, w._steps[0].do if not w._steps.is_empty() else "-", w.global_position.distance_to(s)]
				if q % 4 == 0:
					print("    ", who, " осталось ", v.queue.size(), " запас ", (v.crew as Crew).pile)
				if v.queue.size() < n0:
					break
			t.ok(v.queue.size() < n0, "артель собирает судно: положено %d из %d" % [n0 - v.queue.size(), n0])
		while v.queue.size() > 2:
			F._put(v, v.queue.pop_front())
		await t.sec(1.0)
		await t.aim(s + Vector3(0, 0.7, 0))
		await t.shot("f_keel%d" % i)
		(v.crew as Crew).pile = 30.0
		var before: int = G.game.vehicles.get_child_count()
		for q in 120:
			await t.sec(0.5)
			if G.game.vehicles.get_child_count() > before:
				break
			if q == 80:
				while not (v.queue as Array).is_empty():
					F._put(v, v.queue.pop_front())
				(v.crew as Crew).done()
		t.ok(G.game.vehicles.get_child_count() > before, "подпорки выбиты, судно пошло")
		if G.game.vehicles.get_child_count() <= before:
			continue
		var ship: Vehicle = G.game.vehicles.get_child(-1)
		await t.sec(1.6)
		await t.shot("f_slide%d" % i)
		for q in 160:  # обойти причал и встать
			await t.sec(0.5)
			if q % 10 == 0:
				print("      ", q, " на плаву ", ship._afloat, " до места ", snappedf(G.flat(ship.berth - ship.global_position).length(), 0.1) if ship.berth != Vector3.INF else -1.0, " скор ", snappedf(ship.linear_velocity.length(), 0.1), " y ", snappedf(ship.global_position.y, 0.1), " скольз ", ship._slip, " заморожен ", ship.freeze, " в воде ", G.water.level(ship.global_position))
				var tug := ship.hands_on
				if is_instance_valid(tug):
					print("          катят ", ship.hauling, " ход ", snappedf(ship.hauled, 0.01), " дело ", tug.how, " людей ", tug.who.size(), " на местах ", tug.here(), " тяга ", snappedf(tug.pace(), 0.01), " где ", range(tug.who.size()).map(func(k: int) -> String: return "%s %.1f м, плывёт %s" % [tug.who[k].state, G.flat(tug.who[k].global_position - (tug._place(k).at as Vector3)).length(), tug.who[k]._afloat]))
				else:
					print("          катят ", ship.hauling, ", рук нет, вытащена ", ship.held, ", осадка ", snappedf(ship.draft(), 0.01), ", глубина ", snappedf(Seaway.depth(ship.global_position), 0.01), ", потоплено ", ship.sunk, ", на приколе ", ship.moored, ", живёт ", ship.is_physics_processing(), ", дремлет ", ship._dozing(), ", земля готова ", G.terrain.loaded(ship.global_position), ", до игрока ", snappedf(ship.global_position.distance_to(G.player.global_position), 0.1), ", закреплено ", ship.stowed != null, ", стапель ", G.folk.harbor.jobs.filter(func(j: Dictionary) -> bool: return is_same(j.ship, ship)).map(func(j: Dictionary) -> String: return "%s %s %.3f" % [j.why, j.stage, float(j.t)]))
			if ship.moored:
				break
		await t.aim(ship.global_position + Vector3(0, 0.5, 0))
		await t.sec(1.0)
		await t.shot("f_water%d" % i)
		t.ok(ship._afloat and ship.moored and ship.global_basis.y.y > 0.85, "%s на плаву и на якоре: наклон %.2f, вода %.2f, парусов %d" % [kinds[i], ship.global_basis.y.y, ship.water, ship.rig.spars.size()])
