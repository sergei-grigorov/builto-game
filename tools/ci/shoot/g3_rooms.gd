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
func bias(v: float) -> int:
	for r: Dictionary in G.build._regions.values():
		if r.get("room") != null:
			(r.room as MeshInstance3D).lod_bias = v
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
var sum := [0, 0, 0]
func pair(what: String) -> float:
	var bad := 0.0
	T.get_tree().root.mesh_lod_threshold = T.get_viewport().get_texture().get_size().x * 0.75 / 1800.0
	sum[0] += await bias(1.0)
	var b: PackedByteArray = await data()
	var ib := last
	for v: float in [0.5, 0.2]:
		sum[1 if v > 0.3 else 2] += await bias(v)
		var a: PackedByteArray = await data()
		var n := 0
		for i in range(0, a.size(), 3):
			n += int(absi(a[i] - b[i]) + absi(a[i + 1] - b[i + 1]) + absi(a[i + 2] - b[i + 2]) > 36)
		bad = 300.0 * n / a.size()
		if bad > 0.004:
			print("РАЗНИЦА %s утварь %.1f: %.3f%%" % [what, v, bad])
			if v < 0.3 and shots < 8:
				shots += 1
				last.save_jpg("/tmp/shots/g3_rooms_%s_on.jpg" % what, 0.92)
				ib.save_jpg("/tmp/shots/g3_rooms_%s_off.jpg" % what, 0.92)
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
		for i in 31:
			if i > 0:
				var p := up(home + Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12))) + Vector3(0, rng.randf_range(-0.6, 2.6), 0)
				cam.global_transform = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.3), rng.randf() * TAU, 0)), p)
			all += int(await pair("%d_%d" % [place, i]) > 0.002)
		cam.global_transform = was
		G.hud.visible = true
		Engine.time_scale = 1.0
		T.get_tree().paused = false
	print("УТВАРЬ среднее, тыс. треугольников при 1.0, 0.5, 0.2: ", sum.map(func(q: int) -> float: return q / 155000.0))
	print("ИТОГ: кадров с разницей %d из 405, заслоны сняты у стены в %d" % [all, shut])
	print("ГОТОВО")
