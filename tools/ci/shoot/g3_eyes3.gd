extends RefCounted
## Где заслон прячет то, что видно: много случайных глаз у стен, с заслонами и без них, и какой заслон стоит на луче.
var T: Node
var tag := "x"
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
func up(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, G.world.top(p.x, p.z) + 1.65), p.z)
func snap(n: String, p: Vector3, to: Vector3, when: float, wait := 12.0) -> void:
	G.sky.time = when
	look(p, to)
	await T.sec(wait)
	G.sky.time = when
	look(p, to)
	await T.sec(0.6)
	await T.shot("g3_look_%s_%s" % [tag, n])
	print("КАДР %s: вызовов %d, треугольников %d тыс." % [n, RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000])
func data() -> PackedByteArray:
	for i in 5:
		await RenderingServer.frame_post_draw
	last = T.get_viewport().get_texture().get_image()
	last.convert(Image.FORMAT_RGB8)
	return last.get_data()
var last: Image
## Первый заслон на луче: чей он, какая деталь.
func hit(o: Vector3, d: Vector3) -> String:
	var best := 1e9
	var who := "никакого"
	for n: OccluderInstance3D in T.get_tree().root.find_children("*", "OccluderInstance3D", true, false):
		if not n.is_visible_in_tree() or n.occluder == null:
			continue
		var v := n.occluder.get_vertices()
		var ix := n.occluder.get_indices()
		var back := n.global_transform.affine_inverse()
		var a := back * o
		var b := back.basis * d
		for k in range(0, ix.size(), 3):
			var p: Variant = Geometry3D.ray_intersects_triangle(a, b, v[ix[k]], v[ix[k + 1]], v[ix[k + 2]])
			if p != null:
				var far: float = (n.global_transform * (p as Vector3)).distance_to(o)
				if far < best:
					best = far
					var mid := n.global_transform * ((v[ix[k]] + v[ix[k + 1]] + v[ix[k + 2]]) / 3.0)
					var kind := "земля" if n.get_parent() == G.terrain else "участок" if n.get_parent() == G.build else "модель дома"
					who = "%s, %.2f м, место %s" % [kind, far, mid]
					if kind == "участок":
						for r: Dictionary in G.build._regions.values():
							if r.get("cover") == n:
								who += ", видно %s, живой %s, деталей %d" % [r.get("seen"), r.live, r.ids.size()]
								for id: int in r.ids:
									var q: Build.Piece = G.build.parts[id]
									if q.xf.origin.distance_to(mid) < q.size.length() * 0.5 and Cover.fits(q.item, q.size, q.data):
										who += " | %s %s %s" % [q.item, q.size, str(q.data).left(120)]
	return who
func pair(what: String) -> float:
	var cam := T.get_viewport().get_camera_3d()
	Cover.watch(cam.global_position)
	var free := T.get_tree().root.use_occlusion_culling
	var a: PackedByteArray = await data()
	var ia := last
	T.get_tree().root.use_occlusion_culling = false
	var b: PackedByteArray = await data()
	var n := 0
	var at := Vector2.ZERO
	for i in range(0, a.size(), 3):
		if absi(a[i] - b[i]) + absi(a[i + 1] - b[i + 1]) + absi(a[i + 2] - b[i + 2]) > 24:
			var px := i / 3
			at += Vector2(px % ia.get_width(), px / ia.get_width())
			n += 1
	T.get_tree().root.use_occlusion_culling = true
	var bad := 300.0 * n / a.size()
	if bad > 0.002:
		at /= n
		var box := T.get_viewport().get_visible_rect().size / Vector2(ia.get_size())
		print("РАЗНИЦА %s: %.3f%% точек, середина %s, глаз %s, заслон на луче: %s" % [what + ("" if free else " (заслоны сняты: стена у глаз)"), bad, at, cam.global_position, hit(cam.global_position, cam.project_ray_normal(at * box))])
		if shots < 8:
			shots += 1
			ia.save_jpg("/tmp/shots/g3_eyes_%s_on.jpg" % what, 0.85)
			last.save_jpg("/tmp/shots/g3_eyes_%s_off.jpg" % what, 0.85)
	shut += int(not free)
	return bad
var shots := 0
var shut := 0
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.0
	G.sky.time = 3.42
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	var got: Dictionary = await R.make(3)
	var c: Vector3 = got.c
	c.y = G.world.top(c.x, c.z)
	look(up(c + Vector3(9, 0, 9)), up(c))
	await t.sec(28.0)
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	var lot: Array = []
	for l: Array in got.v.lots:
		if int(l[6]) == 1 and (lot.is_empty() or G.flat(c).distance_to(Vector2(l[0], l[2])) < G.flat(c).distance_to(Vector2(lot[0], lot[2]))):
			lot = l
	var h := Quarter.xf(lot)
	look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(0.6, 1.5, -5.0))
	await t.sec(10.0)
	# Вынимаем по детали из стены и из пола: в дыру видно то, что за ней.
	for turn in 5:
		var eye: Vector3 = h * Vector3(0.4, 1.8, 0.2)
		var to: Vector3 = h * [Vector3(-9, 1.4, 0.6), Vector3(9, 1.5, -0.8), Vector3(0.4, 1.4, 9), Vector3(-0.8, -6, -1.4), Vector3(1.2, 1.3, -9)][turn]
		var seen := G.ray(eye, eye + (to - eye).normalized() * 9.0, G.LAYER_BUILD)
		var gone := 0
		if not seen.is_empty():
			for id in G.build.structure.near(seen.position, 0.9):
				var p: Build.Piece = G.build.parts.get(id)
				if p and p.item in Cover.KINDS and gone < 6:
					G.build.remove(id)
					gone += 1
		await t.sec(1.2)
		look(eye, to)
		await t.sec(0.4)
		T.process_mode = Node.PROCESS_MODE_ALWAYS
		G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
		T.get_tree().paused = true
		Engine.time_scale = 0.0
		G.hud.visible = false
		shots = 0 if turn == 0 else shots
		print("ДЫРА %d: вынуто %d, разница %.4f%%" % [turn, gone, await pair("hole%d" % turn)])
		last.save_jpg("/tmp/shots/g3_hole%d.jpg" % turn, 0.85)
		G.hud.visible = true
		Engine.time_scale = 1.0
		T.get_tree().paused = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var all := 0
	for place in 5:
		var home: Vector3 = c + [Vector3(40, 0, 25), Vector3(24, 0, 3), Vector3(-30, 0, -20), Vector3(5, 0, 40), Vector3(-25, 0, 35)][place]
		G.sky.time = 3.60 if place == 0 else 3.42
		look(up(home), up(c + Vector3(55, 0, -20)) + Vector3(0, 0.6, 0))
		await t.sec(14.0)
		T.get_tree().paused = true
		Engine.time_scale = 0.0
		G.hud.visible = false
		var cam := t.get_viewport().get_camera_3d()
		var was := cam.global_transform
		for i in 81:
			if i > 0:
				var p := up(home + Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12))) + Vector3(0, rng.randf_range(-0.6, 2.6), 0)
				cam.global_transform = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.3), rng.randf() * TAU, 0)), p)
			all += int(await pair("%d_%d" % [place, i]) > 0.002)
		cam.global_transform = was
		G.hud.visible = true
		Engine.time_scale = 1.0
		T.get_tree().paused = false
	print("ИТОГ: кадров с разницей %d из 405, заслоны сняты у стены в %d" % [all, shut])
	print("ГОТОВО")
