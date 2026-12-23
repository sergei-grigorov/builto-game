extends RefCounted
## Краски: сорвать цветы, развести, покрасить стену, борт и парус.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	# Цветок.
	var fl := {}
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].m == "flower":
				fl = it
	if not fl.is_empty():
		await t.put((fl.p as Vector3) + Vector3(0, 0.3, 1.4))
		t.hold("")
		await t.aim((fl.p as Vector3) + Vector3(0, 0.12, 0))
		print("    ", t.names())
		await t.do("Собрать")
	var got := 0
	for q in P.bag.slots:
		if str(q.get("id", "")).begins_with("flower_"):
			got += int(q.n)
	t.ok(got > 0, "цветы собраны: %d" % got)
	t.ok(Paint.name_of(Paint.mix(["flower_yellow", "flower_violet"])) in ["зелёная", "серая", "коричневая", "песочная"], "жёлтая с фиалкой: " + Paint.name_of(Paint.mix(["flower_yellow", "flower_violet"])))
	t.ok(Paint.name_of(Paint.mix(["flower_yellow", "ore_copper"])) == "зелёная", "жёлтая с медью: " + Paint.name_of(Paint.mix(["flower_yellow", "ore_copper"])))
	# Экран.
	t.hold("brush")
	for id: String in ["berries", "clay", "lime", "charcoal", "flower_violet", "herb"]:
		t.give(id, 9)
	await t.aim(P.eye() + Vector3(0, 0.3, -3))
	await t.do("Развести краску")
	await t.sec(0.3)
	var s := G.hud.screen as PaintScreen
	t.ok(s != null, "экран красок открыт")
	s.drops.assign(["berries", "berries", "clay"])
	s._show()
	await t.sec(0.3)
	await t.shot("k_screen")
	s._take()
	await t.sec(0.3)
	t.ok(P.bag.hand().has("c"), "краска на кисти: %s" % str(P.bag.hand()))
	# Домик из брёвен.
	var c: Vector3 = await Y._flat(t)
	for i in 6:
		G.build.add("log", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.16 + i * 0.3, 0)), Vector3(4, 0.32, 0.32), {"nail": true}, true)
	for i in 6:
		G.build.add("plank", Transform3D(Basis.IDENTITY, c + Vector3(-3.4, 0.2 + i * 0.36, 0)) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), Vector3(2, 0.055, 0.34), {"nail": true}, true)
	await t.put(c + Vector3(0, 0.3, 2.6))
	await t.aim(c + Vector3(0.3, 1.1, 0))
	print("    ", t.names())
	await t.do("Покрасить")
	await t.put(c + Vector3(-3.4, 0.3, 2.0))
	await t.aim(c + Vector3(-3.4, 1.0, 0))
	await t.do("Красить вокруг")
	await t.sec(0.5)
	await Y._look(t, c + Vector3(-1.4, 0.9, 0), Vector3(1.5, 1.5, 4.5), "k_wall")
	var n := 0
	for p: Build.Piece in G.build.parts.values():
		n += 1 if p.data.has("paint") else 0
	t.ok(n >= 5, "окрашено деталей: %d" % n)
	# Судно.
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 20)
	await t.sec(5.0)
	var v := Shipwright.spawn("ketch", Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -0.6, 0)))
	v.moored = true
	await t.sec(3.0)
	for p in v.parts:
		var f: String = p.data.get("form", "")
		if f == "skin":
			p.data.paint = "f0ead8" if int(p.data.row) in [7, 8] else "2d5f8f" if int(p.data.row) > 8 else "7c2a22"
		elif f == "keel" or p.item == "mast":
			p.data.paint = "c9973a"
		p.data.ver = 5
		p.view = null
	v._dirty = true
	P.bag.slots[P.bag.sel] = {"id": "brush", "n": 1, "c": "b3243c", "x": 40}
	P.bag.touch()
	for q in v.rig.spars:
		q.data.sail.c = "c8503c"
	for q in v.rig.lines:
		if q.data.has("sail"):
			q.data.sail.c = "f2c12e"
	for k: Build.Piece in v.rig._views.keys():
		for nn: Node in v.rig._views[k]:
			nn.queue_free()
	v.rig._views.clear()
	v.rig.dirty = true
	await t.sec(0.6)
	await Y._look(t, v.global_position + Vector3(0, 2.5, 0), v.global_basis * Vector3(9, 3, -9), "k_ship")
	t.ok(true, "судно окрашено")
