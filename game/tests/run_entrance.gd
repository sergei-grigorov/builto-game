extends RefCounted
## Судно с товаром встаёт в мир у порта, пока игрок рядом: сколько стоит самый дорогой кадр. Дело это не срочное, и делится на части.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var D := G.folk.dockside
	var H := G.folk.harbor
	var Y: RefCounted = load("res://tests/run_dockside.gd").new()
	Y.T = t
	var w: Dictionary = await Y._city()
	if w.is_empty() or not w.has("port"):
		return
	await t.sec(8.0)
	for plan: String in ["ketch", "brig"]:
		var c := Traders.of(plan)
		var spot := D.place(w, float(c.l), float(c.wide), float(c.deep))
		if spot.is_empty():
			print("      для %s места нет" % plan)
			continue
		for i in 100:
			if D._laying.is_empty():
				break
			await t.sec(0.25)
		var trip := {"id": 990000 + G.rng.randi() % 9000, "to": w.id, "from": w.id, "plan": plan, "slot": spot.slot, "spot": spot, "at": spot.at, "yaw": spot.yaw, "leg": "stay", "t": Dockside.STAY, "last": G.sky.time, "need": float(c.deep), "load": {"plank": 40, "cloth": 20, "stone": 40, "salt": 12, "rope": 16}, "skip": [], "been": [], "seen": [], "hops": 1, "tramp": true, "fresh": true, "busy": true, "way": []}
		D.far.append(trip)
		var cost := [0.0, 0.0, 0, 0.0]
		D._lay(plan, str(w.id), Transform3D(Basis(Vector3.UP, float(trip.yaw)), Dockside._on_water(G.vec(trip.at), plan)), func(s: Vehicle) -> void:
			var us := Time.get_ticks_usec()
			D._enter(s, trip)
			cost[0] = (Time.get_ticks_usec() - us) / 1000.0)
		var there: bool = await t.till(func() -> bool: return trip in H.trips, 60.0)
		t.ok(there, "%s встал у порта" % plan)
		# Осмотр корпуса и наряд идут по одному делу за кадр: меряем каждый заход в рейс.
		for i in 200:
			if not trip.has("deal"):
				break
			var step := int(trip.deal)
			var us := Time.get_ticks_usec()
			D._look_over(trip, trip.ship)
			var ms := (Time.get_ticks_usec() - us) / 1000.0
			print("        дело %d: %.1f мс" % [step, ms])
			cost[1] = maxf(cost[1], ms)
			cost[2] += 1
			cost[3] += ms
		var o := G.folk.freight.of_trip(trip)
		print("      %s: вход %.1f мс, потом дел %d, самое долгое %.1f мс, наряд %s, мест груза %d" % [plan, cost[0], cost[2], cost[1], o != null, o.lots.size() if o else 0])
		t.ok(o != null and not o.lots.is_empty(), "%s: разгрузку заказали" % plan)
		t.ok(cost[2] >= 4 and cost[1] < 0.65 * (cost[0] + cost[3]), "%s: работа поделена на кадры, самый долгий %.1f мс из %.1f" % [plan, cost[1], cost[0] + cost[3]])
