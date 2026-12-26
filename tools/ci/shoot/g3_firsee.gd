extends RefCounted
## Ель вблизи: снаружи она прежняя, внутри ярусы у лица тают. Каждое место - по-прежнему и по-новому на застывшем кадре.
var T: Node
func pic() -> Image:
	for i in 4:
		await RenderingServer.frame_post_draw
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options.smooth(1)
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.48
	var P := G.player
	P.set_physics_process(false)
	await t.sec(20.0)
	var fir := {}
	for r in 12:
		for k: Vector2i in G.flora._near:
			for it: Dictionary in G.flora._near[k].get("items", []):
				var d: Dictionary = FloraDefs.LIST[it.k]
				if d.m == "fir" and float(it.s) > 0.85 and G.world.water_level(it.p.x, it.p.z) < it.p.y - 0.5:
					fir = it
		if not fir.is_empty():
			break
		var q := P.global_position + Vector3(cos(r * 2.4), 0, sin(r * 2.4)) * (80.0 + r * 70.0)
		q.y = G.world.top(q.x, q.z) + 0.1
		P.global_position = q
		await t.sec(14.0)
	print("ЕЛЬ ", fir)
	if fir.is_empty():
		return
	G.hud.visible = false
	for a in 2:
		for far: float in [3.0, 1.9, 1.35, 1.0, 0.65]:
			var side := Vector3(cos(a * 2.2), 0, sin(a * 2.2))
			var p: Vector3 = fir.p + side * far * float(fir.s)
			p.y = G.world.top(p.x, p.z)
			P.global_position = p
			P.velocity = Vector3.ZERO
			P.reset_physics_interpolation()
			var way := side.cross(Vector3.UP) if far < 1.8 else -side
			P.yaw = atan2(-way.x, -way.z)
			P.pitch = 0.0
			await t.sec(2.5)
			var into := 0.0
			for v: MeshInstance3D in G.flora._veiled:
				if v.visible and G.flat(v.position).distance_to(G.flat(fir.p)) < 0.1:
					into = v.get_meta("into", 0.0)
			var new: Image = await pic()
			G.flora.set_process(false)
			for v: MeshInstance3D in G.flora._veiled:
				v.set_instance_shader_parameter("into", 0.0)
			var old: Image = await pic()
			G.flora.set_process(true)
			print("ЕЛЬ сторона %d, %.2f м от ствола: внутри %.2f" % [a, far * float(fir.s), into])
			new.save_jpg("/tmp/shots/g3_fir_%d_%d_new.jpg" % [a, int(far * 100)], 0.88)
			old.save_jpg("/tmp/shots/g3_fir_%d_%d_old.jpg" % [a, int(far * 100)], 0.88)
	print("ГОТОВО")
