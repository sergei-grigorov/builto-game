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
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	tag = "new" if ResourceLoader.exists("res://shaders/water_mid.gdshader") else "old"
	print("МЕТКА ", tag)
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options.smooth(1)
	G.sky.apply_quality()
	G.hud.visible = false
	G.rng.seed = 5
	var s := G.player.global_position
	# Берег: рядом суша, в шестидесяти метрах - глубина.
	var coast := Vector3.INF
	var out := Vector3.ZERO
	var r := 60.0
	while r < 4000.0 and coast == Vector3.INF:
		for i in 32:
			var d := Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0))
			var p := s + d * r
			if absf(deep(p)) > 0.35 or G.world.water_level(p.x, p.z) < -900.0:
				continue
			for k in 16:
				var e := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
				if deep(p + e * 40.0) > 2.5 and deep(p + e * 120.0) > 7.0 and deep(p + e * 300.0) > 9.0 and deep(p - e * 20.0) < -0.5:
					coast = Vector3(p.x, 0, p.z)
					out = e
					break
			if coast != Vector3.INF:
				break
		r += 30.0
	if coast == Vector3.INF:
		print("НЕТ БЕРЕГА")
		return
	print("БЕРЕГ ", coast, " в море ", out)
	var side := out.cross(Vector3.UP)
	var back := coast - out * 6.0
	back.y = maxf(G.world.top(back.x, back.z), 0.0) + 1.7
	look(back, coast + out * 40.0)
	await t.sec(30.0)
	await snap("beach", back, coast + out * 40.0)
	await snap("beach_down", back + Vector3(0, 1.0, 0), coast + out * 3.0)
	await snap("beach_side", coast + out * 1.0 + Vector3(0, 1.6, 0), coast + side * 40.0 + out * 6.0)
	await snap("beach_eve", back, coast + out * 40.0, {"time": 3.74})
	await snap("beach_sun", back, coast + Vector3(-60, 0, -10), {"time": 3.74})
	await snap("beach_night", back, coast + out * 40.0, {"time": 3.95})
	await snap("beach_grey", back, coast + out * 40.0, {"weather": "rain", "rain": 0.6, "fog": 0.2})
	await snap("beach_ice", back, coast + out * 40.0, {"ice": 1.0, "snow_cover": 1.0})
	await snap("shoal", coast + out * 14.0 + Vector3(0, 1.2, 0), coast + out * 24.0 - Vector3(0, 1.5, 0))
	await snap("back", coast + out * 90.0 + Vector3(0, 3.0, 0), coast - out * 30.0 + Vector3(0, 4.0, 0), {}, 14.0)
	await snap("hill", coast - out * 60.0 + Vector3(0, 60.0, 0), coast + out * 90.0, {}, 14.0)
	await snap("hill_eve", coast - out * 60.0 + Vector3(0, 60.0, 0), coast + out * 90.0, {"time": 3.74})
	await snap("high", coast - out * 60.0 + Vector3(0, 160.0, 0), coast + out * 260.0)
	under = 0.0
	await snap("dive", coast + out * 40.0 + Vector3(0, -1.2, 0), coast + out * 60.0 + Vector3(0, -2.0, 0), {}, 10.0)
	await snap("dive_up", coast + out * 40.0 + Vector3(0, -1.6, 0), coast + out * 52.0 + Vector3(0, 4.0, 0))
	await snap("dive_edge", coast + out * 40.0 + Vector3(0, -0.02, 0), coast + out * 60.0 + Vector3(0, 0.0, 0))
	await snap("dive_edge2", coast + out * 40.0 + Vector3(0, 0.10, 0), coast + out * 44.0 + Vector3(0, -1.2, 0))
	await snap("dive_sea", coast + out * 120.0 + Vector3(0, -3.0, 0), coast + out * 150.0 + Vector3(0, 4.0, 0), {}, 12.0)
	under = -1000.0
	# Открытое море и суда: бриг рядом, шлюпки поодаль - внутри них моря быть не должно.
	var c := coast + out * 300.0
	look(c + Vector3(0, 8, 0), c + out * 50.0)
	await t.sec(14.0)
	await snap("sea", c + Vector3(0, 3.0, 0), c + out * 50.0 + Vector3(0, 2.0, 0))
	await snap("sea_deck", c + Vector3(0, 8.0, 0), c + out * 40.0)
	await snap("sea_down", c + Vector3(0, 9.0, 0), c + out * 9.0)
	await snap("sea_eve", c + Vector3(0, 8.0, 0), c + Vector3(-60, 6, -10), {"time": 3.74})
	await snap("sea_night", c + Vector3(0, 8.0, 0), c + out * 40.0, {"time": 3.95})
	await snap("sea_grey", c + Vector3(0, 8.0, 0), c + out * 40.0, {"weather": "storm", "rain": 1.0, "fog": 0.35})
	var brig := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, c + Vector3(0, float(Dockside.LINE.get("brig", 0.5)), 0)), 3)
	pins[brig] = brig.global_transform
	var boats: Array = []
	for i in 5:
		var q := c + out * (30.0 + i * 16.0) + side * ((i % 3) * 7.0 - 7.0)
		var b := Shipwright.spawn("dinghy" if i != 2 else "sloop", Transform3D(Basis(Vector3.UP, i * 0.8), q + Vector3(0, float(Dockside.LINE.get("dinghy", -0.15)), 0)), 3)
		pins[b] = b.global_transform
		boats.append(b)
	look(c + Vector3(0, 14.0, 4.0), c)
	await t.sec(12.0)
	look(c + Vector3(0, 14.0, 4.0), c)
	var tops: Array = Shipwright.PLANS["brig"].decks
	var top := float(tops[tops.size() - 1])
	var x := brig.global_transform
	await snap("ship_deck", x * Vector3(0.9, top + 1.7, 3.0), x * Vector3(0, top + 1.0, -8.0))
	await snap("ship_boats", x * Vector3(0.0, top + 6.0, 0.0), c + out * 50.0)
	await snap("ship_side", c + out * 14.0 + side * 9.0 + Vector3(0, 2.0, 0), c + Vector3(0, 1.0, 0))
	await snap("ship_hold", x * Vector3(0.6, float(tops[0]) + 1.6, 3.0), x * Vector3(0, float(tops[0]) + 1.0, -6.0))
	await snap("ship_far", c - out * 70.0 + Vector3(0, 14.0, 0), c)
	brig.flood(0.35)
	await snap("ship_wet", x * Vector3(0.6, float(tops[0]) + 1.8, 3.0), x * Vector3(0, float(tops[0]) - 0.2, -4.0))
	brig.flood(0.0)
	var near: Vehicle = boats[0]
	await snap("boat_in", near.global_transform * Vector3(0, 1.0, 1.2), near.global_transform * Vector3(0, 0.3, -2.0))
	# Рывок на новое место: как встаёт даль, пока грузится.
	var far := coast - out * 20.0 + side * 1500.0
	look(far + Vector3(0, 50.0, 0), far + out * 120.0)
	for i in 6:
		await t.sec(0.5)
		await RenderingServer.frame_post_draw
		T.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/wat_%s_jump%d.jpg" % [tag, i], 0.85)
	print("ГОТОВО")
