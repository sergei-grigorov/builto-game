extends RefCounted
## Судно любого размера: из кучи в тридцать брёвен выходит киль, его видно целиком с любого конца. Негодное разбивают.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	var o: Vector3 = await Y._flat(t)
	P.global_position = o + Vector3(0, 2, 6)
	await t.sec(5.0)
	# Куча из тридцати брёвен.
	for i in 30:
		G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, t.ground(o.x, o.z) + Vector3((i % 3) * 0.2, 0.3 + (i / 5) * 0.35, (i % 5) * 0.4)), Vector3.ZERO)
	await t.sec(2.0)
	t.give("axe_iron", 1)
	var list := Heap.options_at("log", t.ground(o.x, o.z))
	var keel := list.filter(func(q: Dictionary) -> bool: return q.st.id == "keel")
	var rib := list.filter(func(q: Dictionary) -> bool: return q.st.id == "rib")
	t.ok(not keel.is_empty() and float(keel[0].st.l) > 80.0 and int(rib[0].st.k) >= 29, "из тридцати брёвен: киль %s м, шпангоут из %s" % [keel[0].st.l if not keel.is_empty() else 0, rib[0].st.k if not rib.is_empty() else 0])
	t.ok(Items.weight({"id": "keel", "n": 1, "l": 91.0}) < 30.0 and Items.weight({"id": "rib", "n": 1, "k": 30}) < 30.0, "большое можно унести")
	for c: Node in G.loose.get_children():
		c.queue_free()
	# Киль в 70 метров и шпангоуты вчетверо шире прежнего предела.
	var L := 70.0
	var at := Transform3D(Basis.IDENTITY, t.ground(o.x, o.z) + Vector3(0, 6.0, 0))
	var s := Yard.Ship.new()
	var w := Yard.rib_half(26)
	var h := Yard.rib_tall(26)
	var rid := Rig.fresh()
	var kd := {"form": "keel", "v": 3, "rid": rid, "w": w, "h": h, "hull": 0, "rise": 2.6}
	var kid := G.build.add("keel", at, Vector3(L, Shaped.KEEL.x, Shaped.KEEL.y), kd, true)
	Yard.touch()
	s = Yard.ship_of(G.build.parts[kid])
	var ids: Array[int] = []
	for i in 9:
		var x := lerpf(-L * 0.5 + 0.25, Yard.nose(s), i / 8.0)
		var d := Yard.design(s, x, w, h)
		ids.append(G.build.add("rib", at * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + float(d.h) * 0.5, 0)), Vector3(Shaped.RIB.x, float(d.h), float(d.w) * 2.0), {"form": "rib", "keel": rid, "x": x, "w": d.w, "h": d.h, "m": d.m, "top": [d.h, d.h], "k": 26}, true))
	Yard.touch()
	var end := Yard.ship_of(G.build.parts[ids[0]])
	t.ok(end != null and end.ribs.size() == 9, "с кормы видно всё судно: шпангоутов %d из 9" % (end.ribs.size() if end else 0))
	Yard.touch()
	end = Yard.ship_of(G.build.parts[ids[8]])
	t.ok(end != null and end.ribs.size() == 9, "и с носа: %d" % (end.ribs.size() if end else 0))
	var skin := Yard.skin_at(end, 3, 1.0, 4, (float(end.stations[3].x) + float(end.stations[4].x)) * 0.5)
	t.ok(not skin.is_empty(), "обшивка ложится, рядов %d" % end.rows())
	await Y._look(t, at.origin + Vector3(0, 4, 0), Vector3(30, 14, 46), "l_big")
	for id in ids + [kid]:
		G.build.remove(id)
	# Разбить шпангоут топором, киль - молотком.
	P.global_position = o + Vector3(0, 2, 6)
	P.set_physics_process(true)
	for q: Array in [["axe_iron", "rib"], ["hammer_iron", "keel"]]:
		for c: Node in G.loose.get_children():
			c.queue_free()
		t.hold(q[0])
		await t.sec(0.3)
		var id: int = G.build.add("keel", Transform3D(Basis.IDENTITY, t.ground(o.x, o.z) + Vector3(0, 0.3, 0)), Vector3(L, Shaped.KEEL.x, Shaped.KEEL.y), {"form": "keel", "v": 3, "rid": Rig.fresh(), "rise": 2.6}, true) if q[1] == "keel" else G.build.add("rib", Transform3D(Basis.IDENTITY, t.ground(o.x, o.z) + Vector3(0, h * 0.5, 0)), Vector3(Shaped.RIB.x, h, w * 2.0), {"form": "rib", "keel": 1, "x": 0.0, "w": w, "h": h, "m": 2.7, "top": [h, h], "k": 26}, true)
		var p: Build.Piece = G.build.parts[id]
		P.acts.hit = {"position": p.xf.origin}
		for i in 12:
			if G.build.parts.has(id):
				P.acts._smash(p, 1.4)
		await t.sec(1.0)
		var n := {}
		for c: Node in G.loose.get_children():
			if c is LooseItem and not c.is_queued_for_deletion():
				n[c.st.id] = int(n.get(c.st.id, 0)) + int(c.st.get("n", 1))
		t.ok(not G.build.parts.has(id) and int(n.get("plank", 0)) >= 80 and int(n.get("stick", 0)) >= 60, "разбит %s: %s" % [q[1], n])
	# И то же с лежащим на земле: кнопка есть, доски получаются.
	for c: Node in G.loose.get_children():
		c.queue_free()
	await t.put(o + Vector3(-1.0, 0.3, 1.9))
	var b := G.loose.spawn({"id": "rib", "n": 1, "k": 3}, Transform3D(Basis(Vector3.BACK, PI * 0.5), t.ground(o.x, o.z) + Vector3(0, 0.3, 0)), Vector3.ZERO)
	t.hold("axe_iron")
	await t.sec(1.5)
	await t.aim(b.global_transform * Vector3(0, -b.size().y * 0.5 + 0.08, 0))
	print("    ", b.size(), " ", b.global_transform, " ", P.acts.hit.get("collider"), " ", t.names())
	await t.shot("l_rib")
	for i in 6:
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			await t.aim(b.global_transform * Vector3(0, -b.size().y * 0.5 + 0.08, 0))
			await t.do("Разбить на доски")
	await t.sec(1.0)
	var got := 0
	for c: Node in G.loose.get_children():
		if c is LooseItem and c.st.id == "plank":
			got += int(c.st.get("n", 1))
	await t.shot("l_scrap")
	t.ok(got == 12, "из лежащего шпангоута досок: %d" % got)
	# Судно вдвое длиннее ост-индского держится на воде и ходит под парусом.
	if not "big" in OS.get_cmdline_user_args():
		return
	Shipwright.drafts.giant = {"l": 64.0, "k": 24.0, "hull": 1, "bow": 2.0, "stern": 3.0, "decks": [2.4, 5.0, 7.6], "round": 1, "guns": 2, "sprit": 14.0, "masts": [[0.28, 34.0, 2], [0.02, 40.0, 2], [-0.28, 30.0, 2]]}
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 14, 40)
	await t.sec(6.0)
	var ms := Time.get_ticks_msec()
	var v := Shipwright.spawn("giant", Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -1.5, 0)))
	print("    собрано за %d мс, деталей %d, масса %d" % [Time.get_ticks_msec() - ms, v.parts.size(), int(v.mass)])
	v.moored = true
	await t.sec(10.0)
	t.ok(v._afloat and v.global_basis.y.y > 0.97 and v.water < 5.0, "судно в 64 м на плаву: крен %.3f, воды %.1f, длина %.0f" % [v.global_basis.y.y, v.water, v._len])
	await Y._look(t, v.global_position + Vector3(0, 8, 0), v.global_basis * Vector3(44, 12, -36), "l_giant")
