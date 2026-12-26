extends RefCounted
## Замечания с телефона: доска доходит до угла, клинья тратятся, морда не лезет сквозь стену, на полу не растёт трава, спят на виду.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.opt.grass = 2
	Options.apply()
	var P := G.player
	var o: Vector3 = P.global_position + Vector3(8, 0, 2)
	o.y = 0.0
	for x: float in [-3.0, 0.0, 3.0]:
		for z: float in [-3.0, 0.0, 3.0]:
			o.y = maxf(o.y, G.world.top(o.x + x, o.z + z))
	await t.sec(3.0)
	G.build.add("block", Transform3D(Basis.IDENTITY, o + Vector3(0, -0.6, 0)), Vector3(5.9, 1.2, 5.4), {}, true)
	for q: Array in Blueprint.house("log", "thatch", 4.6, 4.2, 2.4, 0):
		if (q[3] as Dictionary).has("room"):
			continue  # проверяем стены и пол, а не обстановку
		if not q[0] in ["thatch", "bedroll", "chest", "table"]:
			G.build.add(q[0], Transform3D(Basis.IDENTITY, o) * q[1], q[2], q[3], true)
	await t.sec(3.0)
	var inside := 0
	var fl := G.flora._floors(Flora.cell(o))
	for k: Vector2i in G.flora._grass:
		var b: PackedFloat32Array = G.flora._grass[k].multimesh.buffer
		for i in range(0, b.size(), 16):
			if absf(b[i + 3] - o.x) < 2.6 and absf(b[i + 11] - o.z) < 2.3:
				inside += 1
	t.ok(not fl.is_empty() and inside == 0, "в доме нет травы: пучков %d, полов рядом %d" % [inside, fl.size()])
	# Обшивка: доски по стене до самого угла.
	await t.put(o + Vector3(0.6, 0.3, 0.0))
	t.hold("plank", 12)
	await t.aim(o + Vector3(0.6, 1.2, 1.95))
	print("    ", t.names())
	var n0 := G.build.parts.size()
	await t.do("Строить")
	t.ok(G.build.parts.size() == n0, "без клиньев доска не держится")
	t.give("wedge", 20)
	await t.do("Строить")
	t.ok(G.build.parts.size() == n0 + 1 and P.bag.count("wedge") == 19, "клин ушёл, доска прибита")
	await t.aim(o + Vector3(1.9, 1.2, 1.95))
	print("    ", t.names())
	await t.do("Строить")
	await t.shot("x_corner")
	var last: Build.Piece = G.build.parts.values()[-1]
	var edge := -9.0
	for i in 8:
		edge = maxf(edge, (last.xf * (last.size * (Vector3(i & 1, (i >> 1) & 1, i >> 2) - Vector3.ONE * 0.5))).x - o.x)
	t.ok(edge > 2.10 and edge < 2.32, "край доски у угла: %.2f из 2.14, длина %.2f" % [edge, last.size.x])
	# Волк носом к стене.
	var c := Creature.new()
	c.setup("wolf")
	G.fauna.add_child(c)
	c.global_position = o + Vector3(-1.0, 0.4, 0.6)
	c.reset_physics_interpolation()
	c._yaw = PI
	G.fauna.list.append(c)
	await t.sec(0.2)
	var worst := -9.0
	for i in 40:
		c._goal = o + Vector3(-1.0, 0.0, 6.0)
		c.state = "walk"
		c._t = 3.0
		await t.sec(0.1)
		var f := Vector3(-sin(c._yaw), 0, -cos(c._yaw))
		worst = maxf(worst, (c.global_position + f * c.length() * 0.5).z - o.z)
	t.ok(worst < 2.25, "морда не прошла сквозь стену: %.2f, стена на 2.10" % worst)
	# Ночь в деревне: спят на виду.
	var v := {}
	for q in G.folk.around(P.global_position, 8):
		if q.style == "wood":
			v = q
			break
	await t.put(t.ground(v.p.x - 90, v.p.z) + Vector3(0, 1, 0))
	await t.sec(8.0)
	await t.put(t.ground(v.p.x - 5, v.p.z - 5) + Vector3(0, 1, 0))
	await t.sec(3.0)
	G.sky.time = floorf(G.sky.time) + 0.95
	for q in G.folk.people:
		q._t = 0.0
		q.global_position = q.home
	await t.sec(6.0)
	var lie := 0
	for q in G.folk.people:
		lie += 1 if q._lying and q.visible else 0
	t.ok(lie >= 3, "спят на виду: %d из %d" % [lie, G.folk.people.size()])
	var s: Person = null
	for q in G.folk.people:
		if q._lying:
			s = q
	if s:
		await t.put(s.global_position + s.global_basis.x * 1.3 + Vector3(0, 0.3, 0))
		await t.aim(s.global_position)
		G.sky.time = floorf(G.sky.time) + 0.5
		for q in G.folk.people:
			q._t = 5.0
		await t.sec(0.4)
		await t.shot("x_sleep")
