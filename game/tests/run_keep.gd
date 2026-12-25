extends RefCounted
## Вместилища: бочонок и штабели отряда, тюк с грузом. Положить с пояса, взять по одной, взвалить целиком, не улечься сверху.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var b := P.bag
	var vil: Dictionary = G.folk.around(P.global_position, 3)[0]
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	await t.sec(2.0)
	for i in Bag.SIZE:
		b.slots[i] = {}
	var s := G.folk.squad
	O._hire(s, vil, 2)
	s.order({}, "stay", true)
	s.depot = c + Vector3(3, 0, -4)
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	s.store = {"log": 12, "plank": 40, "stone": 14, "bread": 20, "rope": 6}
	await t.sec(2.5)
	# --- штабели
	var piles: Array = s._heap._piles.values() if s._heap else []
	t.ok(piles.size() == 3, "штабелей у склада: %d" % piles.size())
	var logs: SitePile = s._heap._piles.get("log")
	var seen := logs._view.multimesh.mesh
	t.ok(seen == G.mesh("p_log"), "брёвна в штабеле - настоящие, а не дальняя заготовка")
	await t.put(logs.global_position + Vector3(0, 0.4, 2.3))
	await t.aim(logs.global_position + Vector3(0, 0.5, 0))
	print("    ", t.names())
	await t.shot("kp_pile")
	await t.do("Взвалить")
	t.ok(b.hand().get("id", "") == "log" and s.count("log") == 11, "бревно взяли из штабеля: на плече %s, в запасе %d" % [b.hand().get("id", "-"), s.count("log")])
	await t.sec(1.2)
	await t.aim(logs.global_position + Vector3(0, 0.5, 0))
	await t.do("Положить в запас")
	t.ok(b.hand().is_empty() and s.count("log") == 12, "и вернули: %d" % s.count("log"))
	# --- бочонок отряда
	var at := c + Vector3(-2.5, 0, 1.0)
	at.y = G.world.top(at.x, at.z)
	s.depot = Vector3(at.x + 2.2, 0, at.z)
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	var size := Cargo.size("keg")
	G.build.add("lashed", Transform3D(Basis.IDENTITY, at + Vector3(0, size.y * 0.5, 0)), size, {"st": {"id": "keg", "n": 1, "load": []}, "ropes": 0, "camp_box": 1, "crew": s.name}, true)
	await t.sec(1.0)
	t.hold("berries", 8)
	await t.put(at + Vector3(0, 0.4, 1.5))
	await t.aim(at + Vector3(0, 0.7, 0))
	print("    ", t.names())
	t.ok(P.acts.list[0].n.begins_with("Положить: "), "ягоды с пояса кладутся первой кнопкой: %s" % P.acts.list[0].n)
	await t.do("Положить: ")
	t.ok(b.hand().is_empty() and s.count("berries") == 8, "ягоды в запасе: %d" % s.count("berries"))
	await t.aim(at + Vector3(0, 0.84, 0))
	print("    ", t.names())
	t.ok(t.has_act("Лечь") < 0 and t.has_act("Открыть") == 0, "на бочонке не улечься, первым - открыть")
	await t.shot("kp_keg")
	await t.do("Открыть")
	await t.sec(0.3)
	var u := G.hud.screen as ChestScreen
	t.ok(u != null, "запас открылся")
	if u:
		await t.shot("kp_open")
		u._how(2)
		var k: int = u.keep.list().find_custom(func(q: Dictionary) -> bool: return q.id == "bread")
		u._move(u._slots[k], 0)
		u._move(u._slots[k], 0)
		var mine: int = b.slots.reduce(func(n: int, q: Dictionary) -> int: return n + (int(q.n) if q.get("id", "") == "bread" else 0), 0)
		t.ok(mine == 2 and s.count("bread") == 18, "по одной: хлеба у меня %d, в запасе %d" % [mine, s.count("bread")])
		u._how(1)
		k = u.keep.list().find_custom(func(q: Dictionary) -> bool: return q.id == "bread")
		u._move(u._slots[k], 0)
		t.ok(s.count("bread") == 9, "половину: в запасе осталось %d" % s.count("bread"))
		u._how(0)
		t.give("axe_stone", 1)
		var why := u.keep.refuse({"id": "axe_stone", "n": 1, "d": 0.5})
		t.ok(why != "", "ношеный топор в еду не кладут: %s" % why)
	G.hud.close()
	t.hold("")
	await t.aim(at + Vector3(0, 0.7, 0))
	await t.do("Взвалить")
	var h := b.hand()
	var food: int = (h.get("load", []) as Array).reduce(func(n: int, q: Dictionary) -> int: return n + int(q.n), 0)
	t.ok(h.get("id", "") == "keg" and food == 17 and s.count("bread") == 0, "бочонок на плече с едой: %d, вес %.1f кг" % [food, Items.weight(h)])
	await t.sec(0.6)
	await t.shot("kp_carry")
	await t.put(c + Vector3(6, 0.5, 6))
	await t.aim(t.ground(c.x + 6, c.z + 8.0))
	print("    ", t.names())
	await t.do("Поставить")
	await t.sec(1.0)
	var down: LooseItem = null
	for q: Node in G.loose.get_children():
		if q is LooseItem and (q as LooseItem).st.id == "keg":
			down = q
	t.ok(down != null and not (down.st.get("load", []) as Array).is_empty(), "поставили на землю вместе с едой")
	# --- тюк
	var bale := G.loose.spawn({"id": "bale", "n": 1, "load": [{"id": "bone", "n": 2}, {"id": "fiber", "n": 4}, {"id": "firewood", "n": 5}]}, Transform3D(Basis.IDENTITY, t.ground(c.x + 9, c.z + 3) + Vector3(0, 0.5, 0)), Vector3.ZERO)
	await t.sec(1.2)
	for i in Bag.SIZE:
		b.slots[i] = {}
	b.slots[2] = {"id": "stick", "n": 3}
	b.sel = 2
	await t.put(bale.global_position + Vector3(0, 0.3, 1.7))
	await t.aim(bale.global_position + Vector3(0, 0.1, 0))
	print("    ", t.names())
	await t.shot("kp_bale")
	await t.do("Положить: ")
	t.ok((bale.st.load as Array).any(func(q: Dictionary) -> bool: return q.id == "stick" and int(q.n) == 3), "палки из руки ушли в тюк")
	await t.aim(bale.global_position + Vector3(0, 0.1, 0))
	await t.do("Взвалить")
	t.ok(b.hand().get("id", "") == "bale" and (b.hand().get("load", []) as Array).size() == 4, "тюк с грузом на плече: %s" % str(b.hand()))
	await t.sec(0.6)
	await t.shot("kp_carry2")
	await t.aim(P.global_position + Vector3(0, 0, -2.0))
	await t.do("Поставить")
	await t.sec(0.6)
	t.ok(b.hand().is_empty(), "и поставили")
