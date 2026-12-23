extends RefCounted
## Печь из кирпича и плавка железа, котёл, сон, пожар и тушение, лестница, ружьё, пушка, верфь со стапелями, сборка мотора.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	var B := G.build
	var o := P.global_position
	# Печь: очаг, вокруг кирпич, сверху плита, щель спереди.
	var c: Vector3 = t.ground(o.x + 3, o.z)
	var f := G.fires.make(c, "hearth")
	f.fuel = 3000.0
	f.hot = 1250.0
	f.ignite()
	await t.sec(3.5)
	t.ok(f.closed < 0.3, "открытый огонь: закрыт на %d%%" % int(f.closed * 100))
	for r in 5:
		for i in 10:
			var a := i * TAU / 10.0
			if i == 0 and r < 1:
				continue
			B.add("brick", Transform3D(Basis(Vector3.UP, -a + PI * 0.5), c + Vector3(cos(a) * 0.72, 0.08 + r * 0.2, sin(a) * 0.72)), Vector3(0.48, 0.2, 0.2))
	B.add("block", Transform3D(Basis.IDENTITY, c + Vector3(0, 1.05, 0)), Vector3(1.7, 0.14, 1.7))
	await t.sec(4.0)
	t.ok(f.closed > 0.6 and f.lit, "печь закрыта на %d%%, горит" % int(f.closed * 100))
	f.put({"id": "ore_iron", "n": 2})
	f.put({"id": "sand", "n": 1})
	Engine.time_scale = 8.0
	await t.sec(150.0)
	var got := {}
	for q in f.slots:
		got[q.st.id] = q.st.n
	print("    в печи ", got, " жар ", int(f.temp))
	t.ok(got.has("ingot_iron"), "железо выплавлено")
	t.ok(got.has("glass"), "стекло сварено")
	Engine.time_scale = 1.0
	t.ok(B.parts.size() > 45, "печь стоит: %d" % B.parts.size())
	await t.put(c + Vector3(2.4, 0.3, 0.6))
	await t.aim(c + Vector3(0, 0.4, 0))
	await t.shot("m_kiln")
	# Котёл.
	var p: Vector3 = t.ground(o.x - 3, o.z)
	var g := G.fires.make(p, "hearth")
	g.fuel = 900.0
	g.on = "tripod"
	g.rebuild()
	g.ignite()
	await t.put(p + Vector3(1.6, 0.4, 0))
	g.pot = {"water": false, "ing": [], "p": 0.0}
	t.hold("bucket_water", 1)
	await t.aim(p + Vector3(0, 0.3, 0))
	await t.do("Налить в котёл")
	t.hold("meat", 2)
	await t.aim(p + Vector3(0, 0.3, 0))
	await t.do("В котёл")
	t.hold("potato", 3)
	await t.aim(p + Vector3(0, 0.3, 0))
	await t.do("В котёл", 2)
	Engine.time_scale = 8.0
	await t.sec(60.0)
	Engine.time_scale = 1.0
	t.give("bowl", 3)
	await t.aim(p + Vector3(0, 0.3, 0))
	print("    ", t.names())
	await t.shot("m_pot")
	await t.do("Налить в миску")
	t.ok(P.bag.count("stew") == 1, "рагу сварено")
	P.food = 30.0
	t.hold("stew")
	await t.do("Съесть")
	t.ok(P.food > 60.0 and P.bag.count("bowl") >= 3, "рагу съедено, миска вернулась")
	# Сон.
	var b := B.add("bed", Transform3D(Basis.IDENTITY, t.ground(o.x, o.z + 5) + Vector3(0, 0.26, 0)), Vector3(0.98, 0.52, 2.0))
	G.sky.time = floorf(G.sky.time) + 0.92
	var d0 := G.sky.day()
	G.game.sleep(B.parts[b])
	await t.sec(3.5)
	t.ok(G.sky.day() == d0 + 1 and absf(G.sky.hour() - 7.0) < 0.3 and not P.asleep, "выспался: %s" % G.sky.clock_text())
	# Пожар.
	var w: Vector3 = t.ground(o.x, o.z - 6)
	var ids: Array[int] = []
	for i in 5:
		ids.append(B.add("plank", Transform3D(Basis.IDENTITY, w + Vector3(0, 0.12 + i * 0.25, 0)), Vector3(2.0, 0.25, 0.06)))
	G.fires.ignite_part(B.parts[ids[0]])
	await t.put(w + Vector3(0, 0.3, 2.6))
	await t.aim(w + Vector3(0, 0.6, 0))
	await t.sec(1.0)
	await t.shot("m_burn")
	t.ok(G.fires.burning.size() > 0, "горит деталей: %d" % G.fires.burning.size())
	t.hold("bucket_water", 1)
	await t.aim(w + Vector3(0, 0.5, 0))
	print("    ", t.names())
	await t.do("Залить")
	t.ok(G.fires.burning.size() == 0, "потушено ведром")
	# Лестница.
	var l: Vector3 = t.ground(o.x + 8, o.z + 6)
	B.add("block", Transform3D(Basis.IDENTITY, l + Vector3(0, 1.4, 0.4)), Vector3(2.0, 3.2, 0.6))
	for i in 3:
		B.add("ladder", Transform3D(Basis.IDENTITY, l + Vector3(0, 0.5 + i, 0.06)), Vector3(0.56, 1.0, 0.08))
	await t.put(l + Vector3(0, 0.2, -0.6))
	P.yaw = PI
	P.pitch = 0.3
	P.stick = Vector2(0, -1)
	await t.sec(1.2)
	P.stick = Vector2.ZERO
	t.ok(P.global_position.y > l.y + 2.0, "залез по лестнице на %.1f м" % (P.global_position.y - l.y))
	# Ружьё и пушка.
	t.give("gunpowder", 10)
	t.give("bullet", 5)
	t.hold("musket")
	await t.put(t.ground(o.x - 8, o.z + 8) + Vector3(0, 0.3, 0))
	var boar := G.fauna.add("boar", t.ground(P.global_position.x, P.global_position.z - 9) + Vector3(0, 0.2, 0))
	boar.tame = true
	await t.sec(0.4)
	await t.aim(boar.global_position + Vector3(0, 0.45, 0))
	await t.do("Выстрелить")
	await t.sec(0.5)
	t.ok(boar.dead, "кабан убит из ружья")
	var tgt: Vector3 = t.ground(P.global_position.x + 4, P.global_position.z - 10)
	for r in 4:
		for i in 6:
			B.add("brick", Transform3D(Basis.IDENTITY, tgt + Vector3(i * 0.4 - 1.0, 0.08 + r * 0.2, 0)), Vector3(0.4, 0.2, 0.2))
	var n0 := B.parts.size()
	var cp: Vector3 = t.ground(P.global_position.x + 4, P.global_position.z - 2)
	Shot.fire(cp + Vector3(0.12, tgt.y - cp.y + 0.5, 0), Vector3(0, 0.5, -60), "ball", 260.0, null)
	await t.sec(1.5)
	t.ok(B.parts.size() < n0 - 2, "ядро пробило стену: минус %d" % (n0 - B.parts.size()))
	# Верфь: лодка на двух бревнах-стапелях.
	var y: Vector3 = t.ground(o.x + 14, o.z + 12)
	# На месте верфи деревьев быть не должно.
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(y) < 9.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	for z: float in [-1.4, 1.4]:
		B.add("log", Transform3D(Basis.IDENTITY, y + Vector3(0, 0.14, z)), Vector3(3.4, 0.32, 0.32))
	var helm := -1
	for q: Array in Blueprint.boat(5.0, 1.7, false):
		var id := B.add(q[0], Transform3D(Basis.IDENTITY, y + Vector3(0, 0.34, 0)) * (q[1] as Transform3D), q[2], {"nail": true}, true)
		if q[0] == "helm":
			helm = id
	await t.put(y + Vector3(2.4, 0.3, 0))
	await t.sec(1.0)
	await t.aim(y + Vector3(0, 0.5, 0))
	await t.shot("m_slip")
	Vehicle.launch(B.parts[helm])
	await t.sec(1.0)
	var v: Vehicle = G.game.vehicles.get_child(0)
	t.ok(v.parts.size() == Blueprint.boat(5.0, 1.7, false).size(), "судно без стапелей: %d деталей" % v.parts.size())
	t.ok(v._room > 0.8, "корпус цел: %.1f м3" % v._room)
	# Достройка на судне и паровая машина.
	t.hold("frame_steam")
	await t.put(v.global_position + Vector3(2.7, 0.6, 0.3))
	await t.aim(v.global_transform * Vector3(0, -0.4, 0.2))
	print("    ", t.names())
	print("    план ", P.acts._plan.get("target"), " ", P.acts._plan.get("xf"), " судно ", v.global_position)
	await t.do("Поставить")
	await t.sec(0.3)
	print("    есть на земле ", B.parts.values().filter(func(q: Build.Piece) -> bool: return q.item == "frame_steam").size(), " рука ", P.bag.hand())
	var e: Build.Piece = null
	for q in v.parts:
		if q.item == "frame_steam":
			e = q
	t.ok(e != null, "рама машины встала на судно")
	if e:
		for k: String in Items.get_def("frame_steam").needs:
			t.give(k, Items.get_def("frame_steam").needs[k])
		t.hold("")
		for i in 16:
			await t.aim(v.global_transform * e.xf.origin)
			if t.has_act("Установить") < 0:
				break
			await t.do("Установить")
		await t.aim(v.global_transform * e.xf.origin)
		print("    ", t.names())
		t.hold("coal", 3)
		await t.aim(v.global_transform * e.xf.origin)
		await t.do("Заправить", 2)
		t.ok(v._power() > 1000.0, "машина собрана и заправлен")
		await t.shot("m_engine")
