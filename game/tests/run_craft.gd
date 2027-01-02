extends RefCounted
## Поручения сделать вещь: одному, с подмогой, отказ, когда людей мало, цепочка с верстаком, принести в руки, сохранение.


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
	O._hire(s, vil, 3)
	s.mates[0].trade = "hunt"  # мастера здесь пробуют одного: повар при пустом запасе ушёл бы кормить своих
	s.order({}, "stay", true)
	s.depot = c + Vector3(3, 0, -4)
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	s.store = {}
	# Что вообще умеют.
	var can := 0
	var not_: Array[String] = []
	for q: Array in Workshop.catalog():
		if Squad.BIG.has(q[0]) or Oven.built(q[0]) or not Workshop.way(s, q[0]).is_empty():
			can += 1
		else:
			not_.append("%s(%s)" % [q[0], ",".join(Workshop.lacks(s, q[0]))])
	print("    умеют ", can, ", не из чего: ", not_)
	t.ok(can > 150, "с пустым запасом люди берутся за %d вещей" % can)
	print("    рук нужно: ", ["axe_stone", "chair", "mech_lift", "mech_bridge", "cannon", "anvil", "galley_stone", "anchor_wood"].map(func(id: String) -> String: return "%s %d" % [id, Workshop.hands(id)]), " киль из 8: ", Workshop.hands("keel", 8), " из 20: ", Workshop.hands("keel", 20))
	# --- один, с пустыми руками: топор из палки, камня и верёвки
	var a: Dictionary = s.mates[0]
	var r := Workshop.order(s, "axe_stone", 1, [a])
	print("    ", r)
	Engine.time_scale = 4.0
	await _wait(t, s, func() -> bool: return b.slots.any(func(q: Dictionary) -> bool: return q.get("id", "") == "axe_stone"), 420.0)
	t.ok(b.slots.any(func(q: Dictionary) -> bool: return q.get("id", "") == "axe_stone"), "топор сделал один и принёс в руки, запас: %s" % str(s.store))
	t.ok(a.job == "stay" and s.deals.is_empty(), "и вернулся к прежнему делу: %s" % a.job)
	# --- тяжёлое: зовёт других
	s.store = {"log": 9, "plank": 20, "rope": 12, "pulley": 2}
	r = Workshop.order(s, "mech_lift", 1, [a])
	print("    ", r, " нужно ", Workshop.hands("mech_lift"))
	var most := [0]
	await _wait(t, s, func() -> bool:
		if not s.deals.is_empty():
			most[0] = maxi(most[0], Workshop.team(s, s.deals[0]).size())
		return s.deals.is_empty(), 200.0)
	await t.sec(12.0)
	var lift: bool = b.slots.any(func(q: Dictionary) -> bool: return q.get("id", "") == "mech_lift")  # 36 кг ещё подают в руки
	for q: Node in G.loose.get_children():
		lift = lift or q is LooseItem and (q as LooseItem).st.id == "mech_lift"
	t.ok(int(most[0]) == Workshop.hands("mech_lift") and most[0] > 1, "позвал других: работали %d" % most[0])
	t.ok(lift, "подъёмник готов и отдан")
	# --- людей мало
	s.store = {"log": 40}
	r = Workshop.order(s, "keel", 1, [a], 20)
	print("    ", r, " нужно ", Workshop.hands("keel", 20))
	P.global_position = c + Vector3(-9, 0.4, 3)
	var near := [99.0]
	await _wait(t, s, func() -> bool:
		var q := s.person(a)
		if q:
			near[0] = minf(near[0], q.global_position.distance_to(P.global_position))
		return s.deals.is_empty(), 60.0)
	t.ok(s.deals.is_empty() and near[0] < 3.6 and s.count("log") == 40, "подошёл на %.1f м и сказал, что не вывезут" % near[0])
	# --- цепочка: стул через верстак не нужен, рубаха - станок, нитки, ткань
	s.store = {"fiber": 60, "beam": 3, "stick": 10, "rope": 5}
	r = Workshop.order(s, "hat", 1, s.mates.duplicate())
	print("    ", r, " ", Workshop._todo(s, s.deals[0]).map(func(w: Dictionary) -> String: return "%s:%s" % [w.how, w.id]))
	# Посреди дела - сохранение.
	await _wait(t, s, func() -> bool: return false, 12.0)
	var d := s.save()
	var copy: Dictionary = JSON.parse_string(JSON.stringify(d))
	t.ok((copy.deals as Array).size() == 1 and str(copy.deals[0].id) == "hat", "поручение в сохранении")
	await _wait(t, s, func() -> bool: return b.slots.any(func(q: Dictionary) -> bool: return q.get("id", "") == "hat"), 420.0)
	t.ok(b.slots.any(func(q: Dictionary) -> bool: return q.get("id", "") == "hat"), "шляпа готова, поставили станок: %s, запас %s" % [Workshop._bench(s, "loom") != null, str(s.store)])
	# --- чего не достать
	r = Workshop.order(s, "cheese", 1, [a])
	t.ok(r[1] == "bad" and s.deals.is_empty(), str(r[0]))
	Engine.time_scale = 1.0
	G.hud.open("order", {"s": s, "who": [a]})
	await t.sec(0.4)
	await t.shot("cr_list")
	var u := G.hud.screen as OrderScreen
	u._id = "mech_bridge"
	u._tell()
	await t.sec(0.3)
	await t.shot("cr_item")
	G.hud.close()


func _wait(t: Node, s: Squad, f: Callable, limit: float) -> void:
	var at := 0.0
	while at < limit and not f.call():
		await t.sec(1.0)
		at += 1.0
		G.sky.time = 3.42 + fmod(G.sky.time - 3.42, 0.2) if G.sky.time > 3.62 else G.sky.time
		for m: Dictionary in s.mates:
			m.fed = G.sky.time
		if int(at) % 60 == 0:
			print("      ", int(at), " ", s.mates.map(func(m: Dictionary) -> String:
				var q := s.person(m)
				return "%s %s %s" % [m.name, m.job, q._steps[0].do if q and not q._steps.is_empty() else "-"]), " ", s.store.keys().filter(func(k: String) -> bool: return s.count(k) > 0).map(func(k: String) -> String: return "%s %d" % [k, s.count(k)]), " ", Workshop._todo(s, s.deals[0]).map(func(w: Dictionary) -> String: return "%s:%s" % [w.how, w.id]) if not s.deals.is_empty() else "")
	print("    прошло %.0f с" % at)
