extends RefCounted
## Заготовки приказом: краски, глина, известь; тара под запас; окна приказов; добыча железа.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var vil: Dictionary = G.folk.around(P.global_position, 3)[0]
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	await t.sec(2.0)
	var s := G.folk.squad
	O._hire(s, vil, 6)
	await t.sec(3.0)
	s.depot = c + Vector3(3, 0, -4)
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	s.store = {"log": 60, "plank": 80, "stone": 90, "fiber": 120, "bread": 70, "charcoal": 20, "clay": 20, "saltpeter": 8, "sulfur": 4}
	var all := {}
	for q: Array in SquadScreen.GOODS:
		for e: Array in q[1]:
			if not e[0] in ["food", "log", "stone", "fiber"] and s.recipe(e[0]).is_empty() and not Squad.DIRT.has(e[0]):
				all[e[0]] = true
	for g: Array in Paint.GROUPS:
		for q: Array in g[2]:
			if s.recipe("paint_" + str(q[0])).is_empty():
				all["paint_" + str(q[0])] = true
	t.ok(all.is_empty(), "всё из списка заготовок можно сделать, нельзя: %s" % str(all.keys()))
	var ids := ["paint_" + str(Paint.GROUPS[0][2][0][0]), "paint_" + str(Paint.GROUPS[-1][2][0][0]), "lime", "clay"]
	Engine.time_scale = 4.0
	for id: String in ids:
		var had := s.count(id)
		s.prepare({"id": id, "n": had + 3}, s.depot)
		for i in 45:
			await t.sec(3.0)
			G.sky.time = 3.42
			for m: Dictionary in s.mates:
				m.fed = G.sky.time
			if s.count(id) >= had + 3:
				break
		t.ok(s.count(id) > had, "%s: было %d, стало %d" % [Items.title(id), had, s.count(id)])
	Engine.time_scale = 1.0
	var boxes := s._tare("crate") + s._tare("keg") + s._tare("bale")
	t.ok(boxes.size() >= 3, "тары у запаса %d: %s" % [boxes.size(), str(boxes.map(func(p: Build.Piece) -> String: return p.data.st.id))])
	await Y._look(t, s.depot + Vector3(-2, 0.5, 0), Vector3(-3.5, 3.0, 4.5), "st_boxes")
	if not boxes.is_empty():
		await t.put(boxes[0].xf.origin + Vector3(-1.6, 0.4, 0))
		await t.aim(boxes[0].xf.origin)
		print("    ", P.acts.label.replace("\n", " / "), " | ", t.names())
	G.hud.open("squad")
	await t.sec(0.4)
	await t.shot("st_land")
	var u := G.hud.screen as SquadScreen
	u._page = "make"
	for i: int in [0, 4]:
		u._goods = i
		u._show()
		await t.sec(0.3)
		await t.shot("st_make%d" % i)
	G.hud.close()
