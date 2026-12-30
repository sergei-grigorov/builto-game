extends RefCounted
## Яма руками у дороги и земля, насыпанная у края дёрна: кромка круглая, трава под насыпью не гнётся.
var cam: Camera3D

func eye(t: Node, at: Vector3, to: Vector3, n: String, fov := 60.0) -> void:
	var P := G.player
	if cam == null:
		cam = Camera3D.new()
		var c := P.camera
		cam.near = c.near
		cam.far = maxf(c.far, 1200.0)
		cam.cull_mask = c.cull_mask
		cam.environment = c.environment
		cam.attributes = c.attributes
		G.game.add_child(cam)
	cam.fov = fov
	cam.look_at_from_position(at, to)
	cam.make_current()
	cam.reset_physics_interpolation()
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	await t.shot(n)

func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	P.spared = true
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = floorf(G.sky.time) + 0.42
	G.hud.visible = false
	P.hands.visible = false
	# Край дороги: слева дорога, справа трава, вокруг ровно и пусто.
	var c := Vector3.INF
	var side := Vector3.ZERO
	for v: Dictionary in G.folk.around(P.global_position, 5):
		for i in 1500:
			var a := i * 2.4
			var p: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * (14.0 + i * 0.06)
			if G.world.road(p.x, p.z) < 0.9:
				continue
			for k in 8:
				var d := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
				var e := p
				for j in range(1, 14):
					e = p + d * j * 0.25
					if G.world.road(e.x, e.z) < 0.5:
						break
				if G.world.road(e.x, e.z) >= 0.5 or G.world.road(e.x + d.x * 2.0, e.z + d.z * 2.0) > 0.05 or G.world.material(Vector3(e.x + d.x * 1.5, G.world.top(e.x + d.x * 1.5, e.z + d.z * 1.5) - 0.1, e.z + d.z * 1.5)) != 1:
					continue
				var y := G.world.top(e.x, e.z)
				var flat := range(8).all(func(m: int) -> bool:
					var q := e + Vector3(cos(m * TAU / 8.0), 0, sin(m * TAU / 8.0)) * 3.0
					return absf(G.world.top(q.x, q.z) - y) < 0.3)
				if flat and G.build.structure.near(Vector3(e.x, y, e.z), 7.0).is_empty():
					c = Vector3(e.x, y, e.z)
					side = d
					break
			if c != Vector3.INF:
				break
		if c != Vector3.INF:
			break
	print("МЕСТО ", c, " трава туда ", side)
	if c == Vector3.INF:
		return
	await t.put(c - side * 4.0 + Vector3(0, 1.0, 0))
	await t.sec(8.0)
	var along := side.cross(Vector3.UP)
	await eye(t, c + side * 1.6 + along * 2.4 + Vector3(0, 1.6, 0), c - side * 0.4, "p_heap_0")
	seed(5)
	for i in 16:
		var p := c - side * randf_range(0.1, 0.8) + along * randf_range(-0.5, 0.5)
		G.terrain.pour(Vector3(p.x, G.world.top(p.x, p.z) + 0.1, p.z), 0.12, 2)
		await t.sec(0.05)
	await t.sec(1.5)
	await eye(t, c + side * 1.6 + along * 2.4 + Vector3(0, 1.6, 0), c - side * 0.4, "p_heap_1")
	await eye(t, c + side * 3.0 + Vector3(0, 1.3, 0), c, "p_heap_2")
	# Яма: стоит на дне и бьёт под ноги и в стены.
	var o := c + side * 3.2 + along * 3.4
	var H := G.world.top(o.x, o.z)
	for i in 80:
		var e := o + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
		e.y = G.world.surface(e.x, e.z, H + 1.0) + 1.5
		var yaw := randf() * TAU
		var pt := -1.2 if i < 16 else -0.25 - randf() * 1.0
		var d := Vector3(cos(yaw) * cos(pt), sin(pt), sin(yaw) * cos(pt))
		var k := 0.2
		while k < 3.0 and G.world.density(e + d * k) <= 0.0:
			k += 0.05
		if k >= 3.0:
			continue
		var q := e + d * k
		var h := 0.12
		var n := Vector3(G.world.density(q - Vector3(h, 0, 0)) - G.world.density(q + Vector3(h, 0, 0)), G.world.density(q - Vector3(0, h, 0)) - G.world.density(q + Vector3(0, h, 0)), G.world.density(q - Vector3(0, 0, h)) - G.world.density(q + Vector3(0, 0, h))).normalized()
		G.terrain.dig(q - n * 0.22, 0.52, 0.3, 1.0 if n.y < 0.6 else 1.15)
		await t.sec(0.05)
	await t.sec(2.0)
	var b := Vector3(o.x, G.world.surface(o.x, o.z, H + 1.0) + 1.3, o.z)
	await eye(t, b, b + Vector3(1.0, 0.1, 0.3), "p_pit_1", 70.0)
	await eye(t, b, b + Vector3(-0.6, 0.15, 0.8), "p_pit_2", 70.0)
	await eye(t, b, b + Vector3(-0.3, 0.25, -1.0), "p_pit_3", 70.0)
	await eye(t, Vector3(o.x, H, o.z) - side * 3.6 + Vector3(0, 2.4, 0), Vector3(o.x, H - 0.5, o.z), "p_pit_4", 60.0)
	print("ДНО ", snappedf(H - b.y + 1.3, 0.01))
