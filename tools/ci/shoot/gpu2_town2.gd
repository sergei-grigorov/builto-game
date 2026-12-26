extends RefCounted
var T: Node
var A := ""
var melt := false
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
func up(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, G.world.top(p.x, p.z) + 1.65), p.z)
func still() -> Image:
	for i in 5:
		await RenderingServer.frame_post_draw
	return T.get_viewport().get_texture().get_image()
func diff(what: String, a: Image, b: Image) -> void:
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	var x := a.get_data()
	var y := b.get_data()
	var n := 0
	var most := 0
	for i in x.size():
		var d := absi(x[i] - y[i])
		n += int(d > 6)
		most = maxi(most, d)
	var spot := [1e9, 1e9, 0, 0]
	for i in x.size():
		if absi(x[i] - y[i]) > 10:
			var px := i / 3
			spot = [mini(spot[0], px % a.get_width()), mini(spot[1], px / a.get_width()), maxi(spot[2], px % a.get_width()), maxi(spot[3], px / a.get_width())]
	a.save_jpg("/tmp/shots/gpu2n_own_%s.jpg" % what, 0.9)
	b.save_jpg("/tmp/shots/gpu2n_thaw_%s.jpg" % what, 0.9)
	print("ГДЕ ", spot)
	print("РАЗНИЦА ", what, ": иных %.3f%%, наибольшая %d" % [100.0 * n / x.size(), most])
## Те же краски, но через melt, где видно всё: должно совпасть с обычным видом.
func same(what: String) -> void:
	if not melt:
		return
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	var a: Image = await still()
	var was := {}
	for k: String in ["house", "built"]:
		var m: ShaderMaterial = G.mat(k)
		was[k] = m.shader
		m.shader = load("res://shaders/melt.gdshader")
		m.set_shader_parameter("ground", load("res://assets/tex/ground.png"))
		m.set_shader_parameter("lumps", load("res://assets/tex/lumps.png"))
		m.set_shader_parameter("shade_map", G.sky._shade.get_texture())
	var b: Image = await still()
	diff(what, a, b)
	for k: String in was:
		G.mat(k).shader = was[k]
	Engine.time_scale = 1.0
	T.get_tree().paused = false
func thaw() -> int:
	var n := 0
	for m: Node in T.get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		n += int((m as MultiMeshInstance3D).material_override == G.mat("melt"))
	return n
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	T = t
	melt = ResourceLoader.exists("res://shaders/melt.gdshader")
	A = "gpu2n_" if melt else "gpu2o_"
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 2
	Options.smooth(2)
	G.sky.apply_quality()
	t.get_tree().root.scaling_3d_scale = 0.75
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	if "T" in R:
		R.T = t
	var got_town: Variant = await R.make(3)
	if not got_town is Dictionary or (got_town as Dictionary).is_empty():
		print("НЕТ ГОРОДА")
		return
	var w: Dictionary = got_town.v
	var c: Vector3 = got_town.c
	c.y = G.world.top(c.x, c.z)
	print("ГОРОД ", w.name, " домов ", (w.lots as Array).size())
	look(up(c + Vector3(9, 0, 9)), up(c))
	await t.sec(28.0)
	G.sky.time = 3.42
	look(up(c + Vector3(9, 0, 9)), up(c) - Vector3(0, 0.6, 0))
	await t.sec(12.0)
	await t.shot(A + "square")
	await same("square")
	G.sky.time = 3.42
	look(up(c + Vector3(24, 0, 3)), up(c + Vector3(60, 0, 10)))
	await t.sec(12.0)
	await t.shot(A + "street")
	await same("street")
	var best: Array = []
	for l: Array in w.lots:
		if int(l[6]) == 1 and (best.is_empty() or G.flat(c).distance_to(Vector2(l[0], l[2])) < G.flat(c).distance_to(Vector2(best[0], best[2]))):
			best = l
	var h := Quarter.xf(best)
	G.sky.time = 3.42
	look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(-1.0, 1.0, 1.5))
	await t.sec(12.0)
	await t.shot(A + "inside")
	await same("inside")
	# Подход к дому: кадры в середине смены подробности.
	if melt:
		var hp := h.origin
		var away := ((c - hp) * Vector3(1, 0, 1)).normalized()
		var got := 0
		for x: float in [70.0, 58.0, 40.0, 30.0, 24.0, 17.0, 10.0, 6.0, 20.0, 40.0, 66.0]:
			look(up(hp + away * (x + 5.0)), hp + Vector3(0, 2.0, 0))
			var until := Time.get_ticks_msec() + 5000
			var most := 0
			while Time.get_ticks_msec() < until:
				await t.get_tree().process_frame
				var n := thaw()
				if n > most and got < 6 and n > 3 and most == 0:
					got += 1
					await t.shot("gpu2n_melt%d" % got)
				most = maxi(most, n)
			if most > 0:
				await t.sec(3.0)
			print("ТАЕТ %.0f м: больше всего %d, осталось %d" % [x, most, thaw()])
	print("ГОТОВО town")
