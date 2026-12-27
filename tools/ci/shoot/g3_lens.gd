extends RefCounted
## Краска земли прежняя и новая на одном застывшем кадре: время кадра и разница картинок. Прежние шейдеры - /tmp/g3_old/.
var T: Node
const FAR := 15
var was := {}
const MODES := ["fxaa", "none", "lens", "lens_plain", "msaa", "lens_msaa"]
func mode(m: String) -> void:
	Lens.on = m.begins_with("lens")
	Lens.share = 0.75
	Options.smooth({"fxaa": 1, "none": 0, "lens": 1, "lens_plain": 0, "msaa": 2, "lens_msaa": 2}[m])
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	P.deep = maxf(0.0, G.world.top(P.global_position.x, P.global_position.z) - (P.global_position.y + 1.6))
func up(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, G.world.top(p.x, p.z) + 1.65), p.z)
func ready_() -> void:
	var N := G.terrain
	await T.sec(3.0)
	for i in 320:
		if N._want.is_empty() and N._flying.is_empty() and N._running == 0 and N.bumps._flying.is_empty():
			break
		await T.sec(0.25)
	await T.sec(1.5)
func pic() -> Image:
	for i in 5:
		await RenderingServer.frame_post_draw
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im
func cost(n := 16) -> float:
	var a: Array[float] = []
	for i in n:
		var t := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		a.append((Time.get_ticks_usec() - t) / 1000.0)
	a.sort()
	return a[n / 2]
func differ(a: Image, b: Image) -> String:
	var x := a.get_data()
	var y := b.get_data()
	var n := 0
	var top := 0
	for i in x.size():
		var d := absi(x[i] - y[i])
		n += int(d > 2)
		top = maxi(top, d)
	return "%.4f%% (наибольшая %d)" % [100.0 * n / x.size(), top]
func sharp(im: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(1, im.get_height() - 1, 3):
		for x in range(1, im.get_width() - 1, 3):
			var c := im.get_pixel(x, y).g
			sum += absf(4.0 * c - im.get_pixel(x - 1, y).g - im.get_pixel(x + 1, y).g - im.get_pixel(x, y - 1).g - im.get_pixel(x, y + 1).g)
			n += 1
	return sum / n * 255.0
func pair(what: String) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	var im := {}
	var ms := {}
	for turn in 2:
		for m: String in MODES:
			mode(m)
			await cost(12 if turn else 40)
			var p: Image = await pic()
			ms[m] = (ms.get(m, []) as Array) + [snappedf(await cost(), 0.1)]
			if im.has(m) and differ(im[m], p) != "0.0000% (наибольшая 0)":
				print("ДРОЖИТ ", m, " ", differ(im[m], p))
			im[m] = p
	# Своё ли окно той же чёткости: без сглаживания обе растяжки обязаны почти совпасть.
	print("ОКНО %s: резкость без сглаживания главным окном %.2f, своим %.2f" % [what, sharp(im.none), sharp(im.lens_plain)])
	print("ОКНО %s: %s; сетки %s" % [what, ms, Lens.view().mesh_lod_threshold])
	print("ОКНО %s: без сглаживания - растяжка главным окном и своим %s; fxaa и своё %s" % [what, differ(im.none, im.lens_plain), differ(im.fxaa, im.lens)])
	for m: String in MODES:
		im[m].save_png("/tmp/shots/g3_lens_%s_%s.png" % [what, m])
	mode("fxaa")
	Engine.time_scale = 1.0
	T.get_tree().paused = false
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options._wait = 1e9
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.0
	G.sky.time = 3.42
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	if "T" in R:
		R.T = t
	var got: Dictionary = await R.make(3)
	var v: Vector3 = got.c
	v.y = G.world.top(v.x, v.z)
	G.sky.time = 3.42
	for q: Array in [["street", Vector3(24, 0, 3), Vector3(60, 0, 10), 0.0], ["far", Vector3(110, 0, 40), Vector3(0, 0, 0), 0.0]]:
		look(up(v + q[1]), up(v + q[2]) + Vector3(0, q[3], 0))
		await ready_()
		await T.sec(6.0)
		await pair(q[0])
	var best: Array = []
	for l: Array in got.v.lots:
		if int(l[6]) == 1 and (best.is_empty() or G.flat(v).distance_to(Vector2(l[0], l[2])) < G.flat(v).distance_to(Vector2(best[0], best[2]))):
			best = l
	var h := Quarter.xf(best)
	look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(-1.0, 1.0, 1.5))
	await T.sec(12.0)
	await pair("inside")
	mode("lens")
	await T.sec(1.0)
	G.hud.visible = true
	var cam := T.get_viewport().get_camera_3d()
	print("ЖИВО камера %s, размер %s при окне %s, показ главного выключен %s" % [cam != null, Lens.view().size, T.get_tree().root.size, T.get_tree().root.disable_3d])
	(await pic()).save_jpg("/tmp/shots/g3_lens_hud.jpg", 0.9)
	# Отставание: повернули камеру - тот же кадр обязан показать новое, иначе мир едет за надписями.
	for m: String in ["fxaa", "lens"]:
		mode(m)
		await T.sec(2.0)
		T.get_tree().paused = true
		Engine.time_scale = 0.0
		var home := cam.global_transform
		await cost(6)
		cam.global_transform = home.rotated_local(Vector3.UP, 0.2)
		await RenderingServer.frame_post_draw
		var one := T.get_viewport().get_texture().get_image()
		one.convert(Image.FORMAT_RGB8)
		var two: Image = await pic()
		cam.global_transform = home
		print("ЖИВО поворот, %s: первый кадр против устоявшегося %s" % [m, differ(one, two)])
		Engine.time_scale = 1.0
		T.get_tree().paused = false
	mode("lens")
	for s: float in [1.0, 0.5, 0.8]:
		Lens.share = s
		Lens.fit()
		await pic()
		print("ЖИВО чёткость %s: окно %s, порог сеток %s" % [s, Lens.view().size, Lens.view().mesh_lod_threshold])
	Options.smooth(2)
	print("ЖИВО качество 2: msaa ", Lens.view().msaa_3d, ", главное ", T.get_tree().root.msaa_3d, " ", T.get_tree().root.screen_space_aa)
	Options.smooth(1)
	# Снимок сохранения.
	var was_path: String = G.saver.path
	G.saver.path = "/tmp/shots"
	G.saver.shot()
	G.saver.path = was_path
	# Под водой и у воды.
	var P := G.player
	for i in 4000:
		var q := v + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (20.0 + i * 0.4)
		var l := G.world.water_level(q.x, q.z)
		if l > -900.0 and G.world.top(q.x, q.z) < l - 3.0:
			look(Vector3(q.x, l + 1.2, q.z), Vector3(q.x + 5, l, q.z + 3))
			await ready_()
			(await pic()).save_jpg("/tmp/shots/g3_lens_water.jpg", 0.9)
			P.global_position = Vector3(q.x, l - 1.6 - P._eye, q.z)
			await T.sec(3.0)
			(await pic()).save_jpg("/tmp/shots/g3_lens_under.jpg", 0.9)
			break
	mode("fxaa")
	await T.sec(0.5)
	print("ЖИВО вернулось: ", Lens.view() == T.get_tree().root, " ", not T.get_tree().root.disable_3d, " ", T.get_tree().root.scaling_3d_scale)
	mode("lens")
	await T.sec(0.3)
	print("ЖИВО снова своё: ", Lens.view() != T.get_tree().root)
	# Свернули и вернули.
	for what: int in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_RESUMED, Node.NOTIFICATION_APPLICATION_FOCUS_IN]:
		T.get_tree().root.propagate_notification(what)
		await T.sec(0.4)
	look(up(v + Vector3(24, 0, 3)), up(v + Vector3(60, 0, 10)))
	await ready_()
	await T.sec(3.0)
	(await pic()).save_jpg("/tmp/shots/g3_lens_back.jpg", 0.9)
	# Окно другого размера: поворот экрана, разделённый экран.
	var full: Vector2i = T.get_tree().root.size
	T.get_tree().root.size = Vector2i(1280, 800)
	await T.sec(1.0)
	print("ЖИВО окно %s: мир %s" % [T.get_tree().root.size, Lens.view().size])
	(await pic()).save_jpg("/tmp/shots/g3_lens_size.jpg", 0.9)
	T.get_tree().root.size = full
	await T.sec(1.0)
	# Экраны, где кукла, судно и дом рисуются в свои окна.
	for q: Array in [["pause", null], ["dress", {"v": got.v}], ["kinds", G.folk.squad], ["house", {"s": G.folk.squad}]]:
		G.hud.open(q[0], q[1])
		await T.sec(5.0)
		(await pic()).save_jpg("/tmp/shots/g3_lens_scr_%s.jpg" % q[0], 0.9)
		print("ЖИВО экран %s: открыт %s, мир под ним в своём окне %s" % [q[0], G.hud.screen != null, Lens.view() != T.get_tree().root])
		G.hud.close()
		await T.sec(0.5)
	print("ГОТОВО")
