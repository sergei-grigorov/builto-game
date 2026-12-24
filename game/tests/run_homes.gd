extends RefCounted
## Жильё растёт с деревней: барак, этажи, особняк, сарай, погреб. Всё должно стоять само.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var F := G.folk
	var v: Dictionary = {}
	for q in F.around(G.player.global_position, 3):
		if q.style in ["wood", "stone"] and v.is_empty():
			v = q
	await t.put(v.p + Vector3(40, 1, 0))
	await t.sec(7.0)
	v.pop = 14
	(v.queue as Array).clear()
	F.era = {"brick": true, "iron": true, "tiles": true}
	for k: String in ["jail", "stone2", "stone3", "store", "barrack", "tall", "tower3", "manor", "barn", "cellar", "loft"]:
		v.erase("next")
		var was: int = F.homes(v)
		var n0: int = G.build.parts.size()
		_start(F, v, k)
		var made: int = (v.queue as Array).size()
		F._finish(v)
		var at := G.vec(v.plots[-1])
		await t.put(at + Vector3(14, 1.0, 0))
		await t.sec(9.0)
		var stands := 0
		for id in G.build.structure.near(at + Vector3(0, 2, 0), 9.0):
			if G.build.parts.has(id) and (G.build.parts[id] as Build.Piece).folk > 0:
				stands += 1
		t.ok(made > 5 and stands > made * 0.93, "%s: деталей %d, стоит %d, семей %d -> %d" % [k, made, stands, was, F.homes(v)])
		var yaw := atan2(at.x - v.p.x, at.z - v.p.z)
		var out := Basis(Vector3.UP, yaw) * Vector3(4.5, 5.0, -11.0)
		await Y._look(t, at + Vector3(0, 2.6, 0), out, "ho_" + k)
	# Порт у прибрежной деревни.
	var w: Dictionary = {}
	for q in F.around(v.p, 4):
		if w.is_empty() and F._shore(q) and Harbor.water(q, 14.0) > 1.2:
			w = q
	Ages.hurry(w)
	await t.put(w.p + Vector3(5, 1.0, 5))
	await t.sec(7.0)
	(w.queue as Array).clear()
	w.city = true
	_start(F, w, "port")
	var made: Array = (w.queue as Array).map(func(q: Array) -> Vector3: return (q[1] as Transform3D).origin)
	F._finish(w)
	await t.put(G.vec(w.plots[-1]) + Vector3(0, 1.5, 0))
	await t.sec(8.0)
	var up := 0
	for p: Vector3 in made:
		for id in G.build.structure.near(p, 0.35):
			if G.build.parts.has(id):
				up += 1
				break
	t.ok(made.size() > 60 and up > made.size() * 0.93, "порт: деталей %d, стоит %d" % [made.size(), up])
	var s: Array = w.shore
	var c := G.vec(w.site)
	await Y._look(t, c + Vector3(cos(s[2]), 0, sin(s[2])) * 5.0, Vector3(cos(s[2]), 0.45, sin(s[2])) * 20.0, "ho_port")
	print("    жильё: ", F.dwellings(v).size(), " мест")


func _start(F: Node, v: Dictionary, k: String) -> void:
	# Заставляем строить именно это.
	var was: Array = v.done.duplicate()
	var p: Array = v.plots.duplicate()
	F.force = k
	F._start_next(v)
	F.force = ""
	if v.done.size() == was.size():
		print("не начали ", k, " ", p.size())
