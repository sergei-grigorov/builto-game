extends RefCounted
## Обжитая деревня: печь, полки, свеча, стекло, колодец с водой; костёр: дрова, верёвочки, угли.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.opt.ink = true
	Options.apply()
	G.sky.set_weather("clear", 6.0)
	var P := G.player
	var F := G.folk
	var v := {}
	for q in F.around(P.global_position, 6):
		if q.style == "wood":
			v = q
			break
	var c: Vector3 = v.p
	await t.put(t.ground(c.x - 90, c.z) + Vector3(0, 1, 0))
	await t.sec(8.0)
	await t.put(t.ground(c.x - 12, c.z - 6) + Vector3(0, 1, 0))
	await t.sec(4.0)
	G.sky.time = floorf(G.sky.time) + 20.6 / 24.0
	F._hearths(v)
	var hi: int = (v.done as Array).find("house")
	var at := G.vec(v.plots[hi])
	var stoves := 0
	for f in G.fires.list:
		stoves += 1 if f.kind == "stove" else 0
	t.ok(stoves >= 2, "печи в домах: %d" % stoves)
	var have := {}
	for id in G.build.structure.near(at + Vector3(0, 1, 0), 3.6):
		have[(G.build.parts[id] as Build.Piece).item] = true
	t.ok(have.has("shelf") and have.has("bed") and (have.has("candle") or have.has("candlestick") or have.has("lamp_dish")) and have.has("barrel") and have.has("window"), "в доме: %s" % [have.keys()])
	var yaw := atan2(at.x - c.x, at.z - c.z)
	var b := Transform3D(Basis(Vector3.UP, yaw), at)
	for q in F.people:
		q._t = 0.0
	await t.sec(14.0)
	var home := 0
	for q in F.people:
		if q.global_position.distance_to(q.home) < 3.2:
			home += 1
	print("    дома ", home, " из ", F.people.size())
	await t.put(b * Vector3(0.0, 0.35, -1.2))
	P.yaw = yaw + PI
	P.pitch = -0.12
	await t.sec(1.0)
	await t.shot("i_room0")
	P.yaw = yaw + PI + 0.9
	await t.sec(0.4)
	await t.shot("i_room1")
	await t.put(b * Vector3(0.9, 0.35, 0.4))
	P.yaw = yaw + 0.5
	await t.sec(0.6)
	await t.shot("i_room2")
	t.ok(home >= 1, "жители дома вечером: %d" % home)
	await t.put(b * Vector3(1.5, 0.3, -5.0))
	P.yaw = yaw + PI
	P.pitch = 0.1
	await t.sec(0.6)
	await t.shot("i_out")
	# Колодец.
	G.sky.time = floorf(G.sky.time) + 1.4
	var wi: int = (v.done as Array).find("well")
	var w := G.vec(v.plots[wi])
	await t.put(t.ground(w.x + 1.2, w.z + 1.6) + Vector3(0, 0.3, 0))
	await t.aim(Vector3(w.x, t.ground(w.x + 1.2, w.z + 1.6).y + 0.5, w.z))
	await t.sec(0.5)
	print("    ", t.names())
	await t.shot("i_well")
	P.thirst = 30.0
	await t.do("Попить из ведра")
	t.ok(P.thirst > 45.0, "напился из колодца: %.0f" % P.thirst)
	t.hold("bucket")
	await t.sec(0.3)
	await t.do("Набрать ведро")
	t.ok(P.bag.count("bucket_water") == 1, "набрал ведро")
	# Костёр.
	t.hold("")
	var o: Vector3 = t.ground(c.x - 16, c.z - 9)
	var f := G.fires.make(o, "hearth")
	f.on = "spit"
	f.add_fuel("firewood")
	f.rebuild()
	f.ignite()
	for id: String in ["meat", "fish_cod", "mushroom"]:
		f.put({"id": id, "n": 1})
	await t.put(o + Vector3(0.2, 0.3, 2.3))
	await t.aim(o + Vector3(0, 0.7, 0))
	await t.sec(1.5)
	await t.shot("i_fire0")
	for i in 5:
		f.add_fuel("firewood")
	await t.sec(1.0)
	await t.shot("i_fire1")
	f.fuel = 1.0
	f.coals = 220.0
	await t.sec(2.5)
	t.ok(not f.lit and f.coals > 100.0 and f.temp > 150.0, "огонь прогорел, угли держат жар: %.0f°" % f.temp)
	await t.shot("i_coals")
	var p0 := f.progress(f.slots[0])
	await t.sec(4.0)
	t.ok(f.progress(f.slots[0]) > p0, "на углях тоже готовится: %.2f -> %.2f" % [p0, f.progress(f.slots[0])])
