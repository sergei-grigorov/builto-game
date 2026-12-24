extends RefCounted
## Замена бревна в стене и подрезка торчащих концов.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	var c: Vector3 = await Y._flat(t)
	var ids := []
	for i in 6:
		var l := 4.0 if i != 3 else 4.8
		ids.append(G.build.add("log", Transform3D(Basis.IDENTITY, c + Vector3(0.4 if i == 3 else 0.0, 0.16 + i * 0.3, 0)), Vector3(l, 0.32, 0.32), {"nail": true, "sev": 1} if i == 2 else {"nail": true}, true))
	await t.sec(0.6)
	P.bag.slots[0] = {"id": "axe_iron", "n": 1}
	P.bag.slots[1] = {"id": "log_birch", "n": 2}
	P.bag.sel = 0
	P.bag.touch()
	await t.put(c + Vector3(2.4, 0.3, 1.9))
	await t.sec(0.6)
	await t.aim(c + Vector3(2.5, 1.08, 0.1))
	print("    ", t.names())
	await t.shot("w_long")
	t.ok(await t.do("Подрезать"), "торчащее бревно подрезано")
	await t.sec(0.5)
	var len := 0.0
	for p: Build.Piece in G.build.parts.values():
		if p.item == "log" and absf(p.xf.origin.y - c.y - 1.06) < 0.1:
			len = p.size.x
	t.ok(absf(len - 4.0) < 0.05, "стало вровень: %.2f м" % len)
	P.bag.sel = 1
	P.bag.touch()
	await t.put(c + Vector3(0.5, 0.3, 2.0))
	await t.aim(c + Vector3(0.5, 0.76, 0.1))
	print("    ", t.names())
	t.ok(await t.do("Заменить"), "бревно заменено")
	await t.sec(1.0)
	# Свои брёвна - рядом: неподалёку может стоять целая деревня.
	var mine: Array = G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.item in ["log", "log_birch"] and p.xf.origin.distance_to(c) < 4.0)
	var n := mine.size()
	t.ok(n == 6 and mine.any(func(p: Build.Piece) -> bool: return p.item == "log_birch"), "стена цела, в ней берёза: %d" % n)
	await t.shot("w_birch")
