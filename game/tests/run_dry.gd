extends RefCounted
## Сухой док: вытянуть судно с пробоиной на стапель, заделать, спустить обратно. И удочка с лодки.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.45
	var P := G.player
	var s: Vector3 = Y._sea()
	# Берег рядом с этой водой.
	var shore := Vector3.INF
	var dir := Vector3.ZERO
	var rise := 0.02  # пляжи широкие и пологие: берём место покруче
	for i in 72:
		var d := Vector3(cos(i * 0.0873), 0, sin(i * 0.0873))
		for r in range(6, 400, 2):
			var p := s + d * r
			if G.world.water_level(p.x, p.z) < -900.0:
				var up := G.world.top(p.x + d.x * 6.0, p.z + d.z * 6.0)
				if up > rise and up < 2.6:
					rise = up
					shore = p
					dir = -d
				break
	t.ok(shore != Vector3.INF, "берег найден")
	if shore == Vector3.INF:
		return
	P.set_physics_process(false)
	P.global_position = shore + Vector3(0, 6, 0) - dir * 4.0
	await t.sec(5.0)
	var c := shore - dir * 5.0
	c.y = G.world.top(c.x, c.z)
	var q := Fittings.plan_slip({"position": c, "normal": Vector3.UP}, null, atan2(dir.x, dir.z))
	G.build.add("slipway", q.xf, q.size, q.data, true)
	for k in 3:
		var last: Build.Piece = null
		for p: Build.Piece in G.build.parts.values():
			if p.data.get("form", "") == "slipway" and (last == null or (p.xf.origin - c).dot(dir) > (last.xf.origin - c).dot(dir)):
				last = p
		var n := Fittings.plan_slip({"position": last.xf.origin + dir * 1.3, "normal": Vector3.UP}, null, 0.0)
		if n.bad == "":
			G.build.add("slipway", n.xf, n.size, n.data, true)
	var slips := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "slipway").size()
	t.ok(slips >= 3, "секций у воды: %d" % slips)
	var at := shore + dir * 9.0
	var v := Shipwright.spawn("sloop", Transform3D(Basis(Vector3.UP, 0.4), Vector3(at.x, -0.3, at.z)))
	await t.sec(4.0)
	print("    судно до стапеля ", snappedf(v.global_position.distance_to(c), 0.1), " стапель ", v.near_slip() != null)
	t.hold("rope", 4)
	P.global_position = v.global_position + Vector3(2.2, 0.8, 0)
	await t.aim(v.global_position + Vector3(0, 0.2, 0))
	print("    ", t.names())
	if v.near_slip():
		G.folk.squad.mates.clear()
		P.set_physics_process(false)
		P.global_position = c + Vector3(0, 14, 0)
		var p0 := v.global_position
		v.haul_out()
		await t.sec(4.0)
		t.ok(is_instance_valid(v) and G.flat(v.global_position - p0).length() < 0.6, "у канатов никого - судно не ползёт на стапель")
		Engine.time_scale = 3.0
		for i in 200:
			if not is_instance_valid(v) or v.lost:
				break
			P.global_position = v.global_position + v.global_basis.x * (v._wide * 0.5 + 1.0)
			await t.sec(0.5)
		Engine.time_scale = 1.0
		t.ok(not is_instance_valid(v) or v.lost, "вытянул")
		P.set_physics_process(true)
	await t.sec(1.0)
	var keel: Build.Piece = Y._find("keel")[0] if not Y._find("keel").is_empty() else null
	t.ok(keel != null, "судно стало постройкой на берегу")
	if keel == null:
		return
	await Y._look(t, keel.xf.origin + Vector3(0, 1.0, 0), Vector3(5, 3, 5), "D_slip")
	await t.sec(2.0)
	t.ok(G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.data.has("keel")).size() > 40, "не развалилось")
	var helm: Build.Piece = null
	for p: Build.Piece in G.build.parts.values():
		if p.item == "helm" or p.data.get("form", "") == "rudder" and p.data.get("tiller", false):
			helm = p
	Vehicle.launch(helm)
	await t.sec(3.0)
	var w: Vehicle = G.game.vehicles.get_child(-1)
	t.ok(w != null and not w.lost and w.parts.size() > 40, "снова судно, деталей %d" % w.parts.size())
	t.ok(G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "slipway").size() == slips, "стапель остался на месте")
	# Удочка со штурвала.
	t.hold("rod")
	w.global_position = Vector3(s.x, 0.4, s.z)
	await t.sec(2.0)
	for p in w.parts:
		if p.item == "helm" or p.data.get("form", "") == "rudder" and p.data.get("tiller", false):
			w.board(w.piece_at(w.shape_owner_get_shape_index(p.owner_id, 0)))
	await t.sec(0.6)
	P.yaw = 0.0
	P.pitch = -0.25
	await t.sec(0.3)
	print("    ", t.names())
	t.ok(t.has_act("Забросить") >= 0, "удочка с судна")
