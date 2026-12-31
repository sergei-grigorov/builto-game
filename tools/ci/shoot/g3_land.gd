extends RefCounted
## Краска земли прежняя и новая на одном застывшем кадре: время кадра и разница картинок. Прежние шейдеры - /tmp/g3_old/.
var T: Node
const LAND := ["turf", "bare", "edge", "rock", "terrain"]
var was := {}
var old := {}
func whole(dir: String, f: String, seen: Dictionary) -> String:
	if seen.has(f):
		return ""
	seen[f] = true
	var out := ""
	for l: String in FileAccess.get_file_as_string(dir + f).split("\n"):
		if l.strip_edges().begins_with("#include"):
			out += whole(dir, l.get_slice("\"", 1), seen)
		else:
			out += l + "\n"
	return out
func paint(new: bool) -> void:
	for b: String in LAND:
		for n: String in [b, b + ":fine"]:
			var m := G.mat(n)
			if not was.has(n):
				was[n] = [m.shader, m.render_priority]
			if not old.has(b):
				old[b] = Shader.new()
				old[b].code = whole("/tmp/g3_old/", b + ".gdshader", {})
			m.shader = was[n][0] if new else old[b]
			m.render_priority = was[n][1] if new else 20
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
func pair(what: String) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	paint(false)
	await cost(30)
	var im: Array[Image] = []
	var ms: Array[float] = []
	for i in 6:
		paint(i % 2 == 1)
		await cost(4)
		im.append(await pic())
		ms.append(await cost())
	print("ЗЕМЛЯ %s: кадр прежний %.1f %.1f %.1f, новый %.1f %.1f %.1f мс; прежняя-новая больше 2 из 255 %s, прежняя-прежняя %s" % [what, ms[0], ms[2], ms[4], ms[1], ms[3], ms[5], differ(im[2], im[3]), differ(im[0], im[2])])
	im[2].save_jpg("/tmp/shots/g3_land_%s_old.jpg" % what, 0.9)
	im[3].save_jpg("/tmp/shots/g3_land_%s_new.jpg" % what, 0.9)
	paint(true)
	Engine.time_scale = 1.0
	T.get_tree().paused = false
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options.smooth(0)
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.0
	G.sky.time = 3.42
	print("МЕЛКАЯ раньше базовой: ", G.mat("rock:fine").render_priority, " < ", G.mat("rock").render_priority)
	# Пещера.
	var c := G.player.global_position
	var seen := 0
	for i in 60000:
		var q := c + Vector3(G.rng.randf_range(-260, 260), 0, G.rng.randf_range(-260, 260))
		q.y = G.world.top(q.x, q.z) - G.rng.randf_range(6.0, 26.0)
		if G.world.density(q) < -0.8 and G.world.density(q + Vector3(0, 0.8, 0)) < -0.3 and G.world.density(q - Vector3(0, 1.8, 0)) > 0.0 and G.world.water_level(q.x, q.z) < q.y - 1.0:
			var far := Vector3(1, 0, 0)
			var best := 0.0
			for a in 16:
				var d := Vector3(cos(a * TAU / 16), -0.12, sin(a * TAU / 16))
				var l := 0.0
				while l < 24.0 and G.world.density(q + d * l) < 0.0:
					l += 0.4
				if l > best:
					best = l
					far = d
			look(q, q + far)
			await ready_()
			await pair("cave%d" % seen)
			seen += 1
			if seen >= 2:
				break
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	if "T" in R:
		R.T = t
	var got: Dictionary = await R.make(3)
	var v: Vector3 = got.c
	v.y = G.world.top(v.x, v.z)
	G.sky.time = 3.42
	for q: Array in [["street", Vector3(24, 0, 3), Vector3(60, 0, 10), 0.0], ["feet", Vector3(24, 0, 3), Vector3(26, 0, 5), -1.4], ["lawn", Vector3(90, 0, 60), Vector3(120, 0, 90), -2.0], ["edge", Vector3(70, 0, 10), Vector3(40, 0, 0), -2.0]]:
		look(up(v + q[1]), up(v + q[2]) + Vector3(0, q[3], 0))
		await ready_()
		await pair(q[0])
	print("ГОТОВО")
