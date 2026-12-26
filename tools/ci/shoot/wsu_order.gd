extends RefCounted
## Порядок рисования: один застывший кадр по-прежнему, по-новому и ещё раз по-прежнему. Разница обязана быть нулём. Контуры, руки у стены,
## камни у ног, тающий дом, развалины, трюм с водой, берег.
var T: Node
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
func order(new: bool) -> void:
	for n: String in G._mats:
		var m: ShaderMaterial = G._mats[n]
		var base := n.get_slice(":", 0)
		var land := base in ["turf", "bare", "edge", "rock", "terrain"]
		if n.ends_with(":hand"):
			m.render_priority = -10 if new else 10
		elif land:
			m.render_priority = 20 if new else -20
		elif base == "terrain_far":
			m.render_priority = 40 if new else -30
func pic() -> Image:
	for i in 5:
		await RenderingServer.frame_post_draw
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im
func cost() -> float:
	var a: Array[float] = []
	for i in 14:
		var t := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		a.append((Time.get_ticks_usec() - t) / 1000.0)
	a.sort()
	return a[7]
func differ(a: Image, b: Image) -> String:
	var x := a.get_data()
	var y := b.get_data()
	var n := 0
	var top := 0
	for i in x.size():
		var d := absi(x[i] - y[i])
		n += int(d > 0)
		top = maxi(top, d)
	return "%.4f%% (наибольшая %d)" % [100.0 * n / x.size(), top]
func pair(what: String) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	for ink: bool in [false, true]:
		G.ink(ink)
		await T.sec(0.3)
		T.get_tree().paused = true
		Engine.time_scale = 0.0
		order(false)
		var a: Image = await pic()
		var ta: float = await cost()
		order(true)
		var b: Image = await pic()
		var tb: float = await cost()
		order(false)
		var c: Image = await pic()
		print("ПОРЯДОК %s%s: прежний-новый %s, прежний-прежний %s; кадр %.1f -> %.1f мс" % [what, " с контуром" if ink else "", differ(a, b), differ(a, c), ta, tb])
		b.save_jpg("/tmp/shots/ord_%s%s.jpg" % [what, "_ink" if ink else ""], 0.9)
		order(true)
		Engine.time_scale = 1.0
		T.get_tree().paused = false
	G.ink(false)
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options.smooth(1)
	G.sky.apply_quality()
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.0
	G.sky.time = 3.42
	for i in Bag.SIZE:
		G.player.bag.slots[i] = {}
	G.player.bag.sel = 0
	G.player.bag.slots[0] = {"id": "axe_stone", "n": 1}
	G.player.bag.touch()
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	if "T" in R:
		R.T = t
	var got: Dictionary = await R.make(3)
	var c: Vector3 = got.c
	c.y = G.world.top(c.x, c.z)
	look(up(c + Vector3(9, 0, 9)), up(c))
	await t.sec(28.0)
	await pair("square")
	look(up(c + Vector3(24, 0, 3)), up(c + Vector3(60, 0, 10)))
	await t.sec(8.0)
	await pair("street")
	look(up(c + Vector3(24, 0, 3)), up(c + Vector3(24, 0, 3)) + Vector3(0.6, -1.6, 0.8))
	await t.sec(3.0)
	await pair("feet")
	var best: Array = []
	for l: Array in got.v.lots:
		if int(l[6]) == 1 and (best.is_empty() or G.flat(c).distance_to(Vector2(l[0], l[2])) < G.flat(c).distance_to(Vector2(best[0], best[2]))):
			best = l
	var h := Quarter.xf(best)
	look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(-1.0, 1.0, 1.5))
	await t.sec(10.0)
	await pair("inside")
	look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(6.0, 1.7, -1.2))
	await t.sec(2.0)
	await pair("hand_wall")
	# Развалины и тающий дом: модели рядом, под ними земля.
	var free := c + Vector3(-70, 0, -40)
	var n := 0
	for l: Array in got.v.lots:
		if n >= 4:
			break
		for k: int in ([1, 2, 3] if n < 3 else [0]):
			var q: Array = Quarter.model(Ruins.with(l[4], k))
			if q.is_empty() or not q[0] is Mesh:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = q[0]
			mm.instance_count = 1
			var at := free + Vector3(n * 14.0, 0, k * 14.0)
			at.y = G.world.top(at.x, at.z)
			mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, at))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = G.mat("melt" if n % 2 == 1 else "house")
			G.game.add_child(mi)
			if n % 2 == 1:
				mi.set_instance_shader_parameter("melt", Vector2(0.5, 0.0))
		n += 1
	look(up(free + Vector3(20, 0, -10)) + Vector3(0, 2, 0), up(free + Vector3(20, 0, 30)))
	await t.sec(12.0)
	await pair("ruins")
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = t
	var w: Dictionary = await D._city()
	if not w.is_empty():
		var f := G.arr_xf(w.port.xf)
		var p := f * Vector3(0, 0, 4.0)
		p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + 1.7
		look(p, f * Vector3(0, 0, -30.0))
		await t.sec(30.0)
		await pair("pier")
		var at := f * Vector3(0, 0, -150.0)
		at.y = G.world.water_level(at.x, at.z)
		var s := Shipwright.spawn("brig", Transform3D(f.basis, at + Vector3(0, float(Dockside.LINE.get("brig", 0.5)), 0)), 3)
		s.freeze = true
		look(at + Vector3(0, 8, 0), at + Vector3(0, 6, -10))
		await t.sec(16.0)
		var decks: Array = Shipwright.PLANS["brig"].decks
		var x := s.global_transform
		look(x * Vector3(0.9, float(decks[-1]) + 1.7, 0.0), f * Vector3(0, 6.0, 0.0))
		await t.sec(4.0)
		await pair("deck")
		s.flood(0.35)
		look(x * Vector3(0.6, float(decks[0]) + 1.6, 3.0), x * Vector3(0, float(decks[0]) + 0.4, -6.0))
		await t.sec(4.0)
		await pair("hold")
	print("ГОТОВО")
