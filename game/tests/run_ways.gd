extends RefCounted
## Стапель до глубины: каждая секция лежит на дне.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.44
	var P := G.player
	var sea: Vector3 = Y._sea()
	var land := Vector3.INF
	for r in range(6, 200, 3):
		for i in 24:
			var q := sea + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if land == Vector3.INF and G.world.height(q.x, q.z) > 0.8 and G.world.height(q.x, q.z) < 3.0:
				land = q
	var w := land
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(6.0)
	var s := G.folk.squad
	P.set_physics_process(true)
	await t.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.3, land.z))
	print("    ", s.lay_slip(17.0), s.site)
	var d: Dictionary = s.site.slip
	var last: Build.Piece = null
	for i in int(d.n):
		var dir: Vector3 = d.dir
		var hit: Vector3 = d.at if last == null else last.xf.origin + dir * Fittings.SLIP.x * 0.9
		hit.y = G.world.top(hit.x, hit.z)
		var r := Fittings.plan_slip({"position": hit, "normal": Vector3.UP}, last, atan2(dir.x, dir.z))
		if r.bad != "" or not r.has("data"):
			print("    стоп: ", r.bad)
			break
		last = G.build.parts[G.build.add("slipway", r.xf, r.size, r.data, true)]
		await t.sec(0.05)
		P.global_position = last.xf.origin + Vector3(0, 3, 0)
		await t.sec(0.5)
		var line := ""
		for x: float in [-0.5, 0.0, 0.5]:
			var q := last.xf * Vector3(last.size.x * x, 0, 0)
			var h := G.ray(q + Vector3(0, 3, 0), q - Vector3(0, 6, 0), G.LAYER_TERRAIN)
			line += " луч %.2f мир %.2f" % [q.y - 0.2 - (h.position.y if not h.is_empty() else -99.0), q.y - 0.2 - G.world.top(q.x, q.z)]
		print("      ", i, " y ", snappedf(last.xf.origin.y, 0.01), line)
	await Y._look(t, last.xf.origin, (d.dir as Vector3).cross(Vector3.UP) * 6.0 - (d.dir as Vector3) * 4.0 + Vector3(0, 1.0, 0), "wy_end")
	G.sky.time = 3.475
	await Y._look(t, last.xf.origin, (d.dir as Vector3).cross(Vector3.UP) * -7.0 + Vector3(0, 1.2, 0), "wy_end2")
	await t.sec(1.5)
	await Y._look(t, last.xf.origin - (d.dir as Vector3) * 5.0, (d.dir as Vector3).cross(Vector3.UP) * -7.0 + Vector3(0, 0.9, 0), "wy_end3")
	await Y._look(t, w, (d.dir as Vector3).cross(Vector3.UP) * 14.0 + Vector3(0, 6.0, 0), "wy_all")
