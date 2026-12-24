extends RefCounted
## Огонь: палка от костра, поджог дерева, стены, вещи, судна; тушение.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.80
	var P := G.player
	var c: Vector3 = await Y._flat(t)
	var f := G.fires.make(c, "campfire")
	f.add_fuel("firewood")
	f.ignite()
	await t.put(c + Vector3(0, 0.3, 1.8))
	t.hold("stick", 5)
	await t.aim(c + Vector3(0, 0.15, 0))
	print("    ", t.names())
	await t.do("Поджечь палку")
	await t.sec(0.6)
	t.ok(P.bag.hand().get("id", "") == "brand" and P.hands.lit(), "палка горит: %s, палок осталось %d" % [P.bag.hand(), P.bag.count("stick")])
	await t.shot("q_brand")
	# Бревно на земле, стена.
	var b := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, c + Vector3(4, 0.4, 0)), Vector3.ZERO)
	b.angular_damp = 30.0
	for i in 4:
		G.build.add("log", Transform3D(Basis.IDENTITY, c + Vector3(-5, 0.16 + i * 0.3, 0)), Vector3(4, 0.32, 0.32), {"nail": true}, true)
	await t.sec(1.0)
	b.freeze = true
	await t.put(b.global_position + Vector3(0, 0.2, 1.7))
	await t.aim(b.global_position + Vector3(0, 0.1, 0))
	print("    луч ", P.acts.hit.get("collider"), " ", P.acts.hit.get("position"), " глаз ", P.eye(), " слой ", b.collision_layer, " видно ", b.visible, " st ", b.st)
	await t.shot("q_log")
	print("    бревно ", b.global_position, " игрок ", P.global_position, " земля ", G.world.top(b.global_position.x, b.global_position.z))
	print("    ", t.names())
	await t.do("Поджечь")
	t.ok(G.fires.wild.has(b), "бревно горит")
	await t.put(c + Vector3(-5, 0.3, 1.9))
	await t.aim(c + Vector3(-5, 0.7, 0))
	await t.do("Поджечь")
	t.ok(not G.fires.burning.is_empty(), "стена горит")
	# Дерево.
	var tree := {}
	var bd := 1e9
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].t == "tree" and (it.p as Vector3).distance_to(c) < bd and (it.p as Vector3).y > 1.0:
				bd = (it.p as Vector3).distance_to(c)
				tree = it
	await t.put((tree.p as Vector3) + Vector3(0, 0.3, 1.6))
	await t.aim((tree.p as Vector3) + Vector3(0, 1.0, 0))
	print("    ", t.names())
	await t.do("Поджечь")
	t.ok(G.fires.wild.has(tree.id), "дерево горит")
	await t.sec(2.0)
	await t.put((tree.p as Vector3) + Vector3(2, 0.3, 7))
	await t.aim((tree.p as Vector3) + Vector3(0, 2.5, 0))
	await t.sec(0.4)
	await t.shot("q_tree")
	Engine.time_scale = 3.0
	await t.sec(34.0)
	Engine.time_scale = 1.0
	t.ok(G.flora.gone.has(tree.id), "дерево сгорело, огней ещё %d" % (G.fires.wild.size() + G.fires.burning.size()))
	await t.aim((tree.p as Vector3) + Vector3(0, 0.5, 0))
	await t.shot("q_after")
	G.fires.douse(c + Vector3(-5, 0.7, 0), 6.0)
	for k: Variant in G.fires.wild.keys():
		G.fires._wild_out(k)
	# Судно.
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 20)
	await t.sec(5.0)
	var v := Shipwright.spawn("ketch", Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -0.6, 0)))
	v.moored = true
	await t.sec(3.0)
	var n0 := v.parts.size()
	for p in v.parts:
		if p.data.get("form", "") == "deck" and absf(p.xf.origin.z) < 1.5:
			G.fires.ignite_vehicle(p, v)
			break
	t.ok(G.fires.wild.size() == 1, "палуба подожжена")
	Engine.time_scale = 3.0
	await t.sec(30.0)
	Engine.time_scale = 1.0
	await Y._look(t, v.global_position + Vector3(0, 2.0, 0), v.global_basis * Vector3(8, 4, -7), "q_ship")
	print("    огней ", G.fires.wild.size(), " деталей ", n0, " -> ", v.parts.size(), " парусов ", v.rig.spars.filter(func(s: Build.Piece) -> bool: return s.data.has("sail")).size())
	t.ok(G.fires.wild.size() > 2 or v.parts.size() < n0, "пожар на судне расходится")
	var was := G.fires.wild.size()
	G.fires.douse(v.global_transform * v.parts[0].xf.origin, 14.0)
	t.ok(G.fires.wild.size() < maxi(1, was), "залито: %d -> %d" % [was, G.fires.wild.size()])
