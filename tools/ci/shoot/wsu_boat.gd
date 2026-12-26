extends RefCounted
## Вода до и после: одни и те же виды, волна и свет застыли на одном мгновении. Кадры wat_<old|new>_<вид>, и сколько стоит кадр на этой машине.
var T: Node
var tag := "old"
var pins := {}  # судно -> где оно должно стоять
var under := -1000.0
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.eye_water = under
	for b: Vehicle in pins:
		b.freeze = true
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		b.global_transform = pins[b]
		b.reset_physics_interpolation()
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
var sky := {"time": 3.45, "rain": 0.0, "fog": 0.0, "weather": "clear", "ice": 0.0, "snow_cover": 0.0}
func air(q := {}) -> void:
	var s := G.sky
	var d := sky.duplicate()
	d.merge(q, true)
	s.weather = d.weather
	s._next_weather = d.time + 9.0
	s.time = d.time
	s.rain = d.rain
	s.fog = d.fog
	s.wind = 0.3
	s.ice = d.ice
	s.snow_cover = d.snow_cover
	s._flash = 0.0
	s._drift = 3.0
	G.water.amp = 0.33
	G.water.clock = 100.0
func snap(n: String, p: Vector3, to: Vector3, q := {}, wait := 4.0) -> void:
	look(p, to)
	air(q)
	await T.sec(wait)
	look(p, to)
	air(q)
	await T.sec(0.4)
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	look(p, to)
	for i in 3:
		await T.get_tree().process_frame
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	air(q)
	G.sky._apply()
	RenderingServer.global_shader_parameter_set("sea", Vector4(G.water.amp, 100.0, G.sky.gloom, G.sky.ice))
	G.sky._mat.set_shader_parameter("drift", 0.1)
	for i in 4:
		await RenderingServer.frame_post_draw
	var im := T.get_viewport().get_texture().get_image()
	im.save_png("/tmp/shots/wat_%s_%s.png" % [tag, n])
	im.save_jpg("/tmp/shots/wat_%s_%s.jpg" % [tag, n], 0.92)
	var vp := T.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var a: Array[float] = []
	var g: Array[float] = []
	for i in 16:
		var t := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		a.append((Time.get_ticks_usec() - t) / 1000.0)
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	a.sort()
	g.sort()
	var ri := func(k: int) -> int: return RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, k)
	print("ВИД %s %s: кадр %.1f мс, видеочип %.1f мс, вызовов %d, треугольников %d тыс." % [tag, n, a[8], g[8], ri.call(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), ri.call(RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000])
	Engine.time_scale = 1.0
	T.get_tree().paused = false
func deep(p: Vector3) -> float:
	return -G.world.height(p.x, p.z)
func state(what: String, v: Vehicle) -> void:
	var b := v.bilge
	var eye := v.global_transform.affine_inverse() * G.player.camera.global_position
	print("ШЛЮПКА %s: y %.2f, глаза %s, борт %.2f, держит %s, вырез %s, крышка %s, полна %s, вода %.4f, дыр %d, тонет %s, заморожена %s, на плаву %s, отсеков %s, вырезов %s" % [what, v.global_position.y, eye, b._brim, b.held, b.slot, b._lid.visible if b._lid else "нет", b.full, v.water, b.holes.size(), v.sunk, v.freeze, v._afloat, b.rooms.map(func(r: Dictionary) -> String: return "%.2f/%.3f" % [float(r.level), float(r.water)]), G.mat("water_hull").get_shader_parameter("hulls")])
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	tag = "boat"
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options.smooth(1)
	G.sky.apply_quality()
	G.hud.visible = false
	var coast := Vector3(-1610.141, 0.0, -481.3624)
	var out := Vector3(-0.92388, 0.0, 0.382683)
	var side := out.cross(Vector3.UP)
	var c := coast + out * 300.0
	look(c + Vector3(0, 5, 0), c + out * 50.0)
	await t.sec(30.0)
	air()
	var v := Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.3, 0)), 3)
	var P := G.player
	for h: float in [1.6, 1.0, 0.7]:
		for i in 60:
			look(v.global_transform * Vector3(0, h, 1.2), v.global_transform * Vector3(0, 0.2, -2.0))
			await t.get_tree().process_frame
		state("сама, глаза %.1f" % h, v)
		await RenderingServer.frame_post_draw
		t.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/wbo_free_%d.jpg" % int(h * 10), 0.9)
	pins[v] = Transform3D(Basis.IDENTITY, c + Vector3(0, -0.15, 0))
	for h: float in [1.6, 1.0, 0.7]:
		for i in 60:
			look(pins[v] * Vector3(0, h, 1.2), pins[v] * Vector3(0, 0.2, -2.0))
			await t.get_tree().process_frame
		state("на месте, глаза %.1f" % h, v)
		await RenderingServer.frame_post_draw
		t.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/wbo_pin_%d.jpg" % int(h * 10), 0.9)
	pins.clear()
	# Рывок на новое место: как встаёт даль, пока грузится, и как она выглядит потом.
	for k in 2:
		var far := coast - out * 20.0 + side * (1500.0 if k == 0 else -1200.0)
		look(far + Vector3(0, 50.0, 0), far + out * 120.0)
		for i in 7:
			await t.sec(0.4 if i < 5 else 8.0)
			await RenderingServer.frame_post_draw
			t.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/wbo_jump%d_%d.jpg" % [k, i], 0.85)
	print("ГОТОВО")
