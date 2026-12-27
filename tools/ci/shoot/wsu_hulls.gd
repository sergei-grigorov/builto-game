extends RefCounted
## Моря внутри лодок не видно, сколько бы их ни стояло у брига: 1, 3, 5, 8 шлюпок, глаз внутри каждой, с палубы, с причала.
## Вода красится одним цветом, и каждая её видимая точка проверяется: не лежит ли она внутри обводов какой-нибудь лодки.
var T: Node
var P: Player
var _dye := {}
var _own := {}
var bad := 0
var seen := 0
var gaps := 0
var frames := 0
func look(p: Vector3, to: Vector3) -> void:
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
func ships() -> Array:
	return G.game.vehicles.get_children().filter(func(v: Node) -> bool: return v is Vehicle and not v.is_queued_for_deletion())
func dye(on: bool) -> void:
	if _dye.is_empty():
		var inc := FileAccess.get_file_as_string("res://shaders/water.gdshaderinc") if FileAccess.file_exists("res://shaders/water.gdshaderinc") else ""
		for n: String in Water.PAINTS:
			var sh := G.mat(n).shader
			_own[n] = sh
			var body := inc.replace("#include \"", "#include \"res://shaders/")
			var a := body.find("	ALBEDO = mix(c, mist")
			var z := body.find("\n", a)
			body = body.substr(0, a) + "	ALBEDO = vec3(1.0, 0.0, 1.0);" + body.substr(z)
			body = body.replace("ALPHA = mix(al, 1.0, ice) * step(-0.022, way.x);", "ALPHA = step(-0.022, way.x);")
			var s := Shader.new()
			s.code = sh.code.replace("#include \"water.gdshaderinc\"", body)
			_dye[n] = s
			if s.get_shader_uniform_list().is_empty():
				print("КРАСКА НЕ СОБРАЛАСЬ ", n)
	for n: String in Water.PAINTS:
		G.mat(n).shader = _dye[n] if on else _own[n]
func inside(v: Vehicle, at: Vector3) -> bool:
	var m := v.bilge._cap
	if m == null:
		return false
	var q := v.global_transform.affine_inverse() * at
	if q.y > v.bilge._brim:
		return false
	var p := Vector2(q.x, q.z) * 1.15  # с отступом от борта
	var t: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in range(0, t.size(), 3):
		if Geometry2D.point_is_inside_triangle(p, Vector2(t[i].x, t[i].z), Vector2(t[i + 1].x, t[i + 1].z), Vector2(t[i + 2].x, t[i + 2].z)):
			return true
	return false
func state(v: Vehicle, i: int) -> String:
	var b := v.bilge
	var eye := v.global_transform.affine_inverse() * P.camera.global_position
	var k := Vector3i(16, floori(v.global_position.x / 16.0), floori(v.global_position.z / 16.0))
	var tile: MeshInstance3D = G.water._tiles.get(Vector2i(k.y, k.z))
	var who := "-"
	for n: String in Water.PAINTS:
		if tile and tile.material_override == G.mat(n):
			who = n
	return "№%d длина %.1f y %.2f море %.2f глаза %s борт %.2f держит %s вырез %s крышка %s ПОЛНА %s тонет %s дыр %d вода %.4f из %.2f зазор %.2f нужен %d лист %s помечен %s вырезов %s до глаз %.1f" % [i, v._len, v.global_position.y, G.water.level(v.global_position), eye.snappedf(0.01), b._brim, b.held, b.slot, b._lid.visible if b._lid else "нет", b.full, v.sunk, b.holes.size(), v.water, v._room, b._gap, b._needs(v, P.camera.global_position), who, G.water._spared.get(k, 0), G.mat("water_hull").get_shader_parameter("hulls"), v.global_position.distance_to(P.camera.global_position)]
func check(what: String) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	var vp := T.get_viewport()
	var aa := vp.screen_space_aa
	var sc := vp.scaling_3d_scale
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var plain := vp.get_texture().get_image()
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_scale = 1.0
	dye(true)
	for i in 4:
		await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	dye(false)
	vp.screen_space_aa = aa
	vp.scaling_3d_scale = sc
	var cam := vp.get_camera_3d()
	var d := im.get_data()
	var w := im.get_width()
	var h := im.get_height()
	var size := vp.get_visible_rect().size
	var list := ships()
	var hit := {}
	for y in range(1, h, 4):
		for x in range(1, w, 4):
			var o := (y * w + x) * 3
			if d[o] < 250 or d[o + 1] > 5 or d[o + 2] < 250:
				continue
			var px := Vector2(x, y) / Vector2(w, h) * size
			var a := cam.project_ray_origin(px)
			var r := cam.project_ray_normal(px)
			if r.y > -0.02:
				continue
			var lv := 0.0
			var at := a
			for i in 4:
				at = a + r * ((lv - a.y) / r.y)
				lv = G.water.wave(at.x, at.z)
			for i in list.size():
				if at.distance_squared_to(list[i].global_position) < list[i]._len * list[i]._len and inside(list[i], at):
					hit[i] = int(hit.get(i, 0)) + 1
	seen += 1
	if hit.is_empty():
		print("СУХО %s" % what)
	else:
		bad += 1
		print("МОРЕ ВНУТРИ %s: %s" % [what, hit])
		for i: int in hit:
			print("    ", state(list[i], i))
		plain.save_jpg("/tmp/shots/whl_%s.jpg" % what, 0.9)
	if what in ["n8_deck", "n8_pier", "n5_b0_h10", "n8_b3_h6", "port_pier"]:
		plain.save_jpg("/tmp/shots/whl_ok_%s.jpg" % what, 0.9)
	Engine.time_scale = 1.0
	T.get_tree().paused = false
## Вести глаз кадр за кадром; ни в одном лодка не остаётся и без крышки, и без выреза.
func ride(at: Callable, to: Callable, n: int) -> void:
	for i in n:
		look(at.call(), to.call())
		await T.get_tree().process_frame
		await RenderingServer.frame_pre_draw
		frames += 1
		for v: Vehicle in ships():
			var b := v.bilge
			if b.held and not v.sunk and b._cap != null and not b.slot and (b._lid == null or not b._lid.visible):
				gaps += 1
				if gaps < 12:
					print("НИ КРЫШКИ, НИ ВЫРЕЗА: ", state(v, 0))
func boat(at: Vector3, yaw: float, i: int) -> Vehicle:
	return Shipwright.spawn(["dinghy", "boat", "gig", "sailboat"][i % 4], Transform3D(Basis(Vector3.UP, yaw), at), 3)
func round_(tag: String, f: Transform3D, ring: Array, brig: Vehicle, pier: Vector3) -> void:
	for i in ring.size():
		var v: Vehicle = ring[i]
		for h: float in [0.6, 1.0, 1.7]:
			await ride(func() -> Vector3: return v.global_transform * Vector3(0, h, 1.1), func() -> Vector3: return v.global_transform * Vector3(0, 0.1, -1.6), 10)
			await check("%s_b%d_h%d" % [tag, i, int(h * 10)])
	var top := float(Shipwright.PLANS["brig"].decks[-1])
	var mid := f.origin
	await ride(func() -> Vector3: return brig.global_transform * Vector3(-2.6, top + 1.7, 0.0), func() -> Vector3: return mid, 10)
	await check(tag + "_deck")
	await ride(func() -> Vector3: return brig.global_transform * Vector3(-3.4, top + 3.4, 2.0), func() -> Vector3: return mid, 10)
	await check(tag + "_rail")
	await ride(func() -> Vector3: return pier, func() -> Vector3: return mid, 10)
	await check(tag + "_pier")
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	P = G.player
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options.smooth(1)
	G.sky.apply_quality()
	G.hud.visible = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.water.amp = 0.33
	var coast := Vector3(-1610.141, 0.0, -481.3624)
	var out := Vector3(-0.92388, 0.0, 0.382683)
	var c := coast + out * 300.0
	look(c + Vector3(0, 6, 0), c + out * 50.0)
	await t.sec(26.0)
	var brig := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, c + Vector3(0, float(Dockside.LINE.brig), 0)), 3)
	brig.moored = true
	var ring: Array = []
	var mid := Transform3D(Basis.IDENTITY, c + Vector3(-9.0, 0, 0))
	for n: int in [1, 3, 5, 8]:
		while ring.size() < n:
			var i := ring.size()
			var v := boat(c + Vector3(-7.0 - (i % 3) * 4.0, 0.2, (i / 3) * 8.5 - 8.5), [0.0, 0.5, -0.4][i % 3], i)
			v.moored = true
			ring.append(v)
		await ride(func() -> Vector3: return c + Vector3(-9.0, 9.0, 14.0), func() -> Vector3: return mid.origin, 40)
		await round_("n%d" % n, mid, ring, brig, c + Vector3(-21.0, 2.4, 0.0))
	# Лужа на дне - не потоп: море от неё внутри не появляется.
	for i in ring.size():
		(ring[i] as Vehicle).flood([0.03, 0.08, 0.15, 0.3][i % 4])
	await ride(func() -> Vector3: return c + Vector3(-9.0, 9.0, 14.0), func() -> Vector3: return mid.origin, 30)
	await round_("wet", mid, ring, brig, c + Vector3(-21.0, 2.4, 0.0))
	for i in ring.size():
		(ring[i] as Vehicle).flood(0.0)
		(ring[i] as Vehicle).moored = false
	# Высоко сидит и бежит: качка сильная, лодка идёт пять метров в секунду.
	G.water.amp = 0.7
	var run: Vehicle = ring[0]
	run.flood(0.05)
	for h: float in [0.6, 1.0, 1.7]:
		for i in 30:
			run.linear_velocity = Vector3(-run.global_basis.z.x, run.linear_velocity.y / 5.0, -run.global_basis.z.z) * 5.0
			await ride(func() -> Vector3: return run.global_transform * Vector3(0, h, 1.1), func() -> Vector3: return run.global_transform * Vector3(0, 0.1, -1.6), 1)
		await check("run_h%d" % int(h * 10))
	# Настоящий порт: шлюпки у причала вместе с тем, что там уже стоит.
	for v: Vehicle in ring + [brig]:
		v.queue_free()
	G.water.amp = 0.33
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = t
	var w: Dictionary = await D._city()
	if not w.is_empty():
		var f := G.arr_xf(w.port.xf)
		var p := f * Vector3(0, 0, 4.0)
		p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + 1.7
		look(p, f * Vector3(0, 0, -30.0))
		await t.sec(26.0)
		for i in 5:
			var q := f * Vector3(7.0 + (i % 2) * 3.5, 0, -16.0 - (i / 2) * 9.0)
			q.y = 0.2
			ring[i] = boat(q, f.basis.get_euler().y, i)
			ring[i].moored = true
		var end := f * Vector3(1.0, 0, -14.0)
		end.y = p.y
		await ride(func() -> Vector3: return p, func() -> Vector3: return f * Vector3(8.0, 0, -20.0), 40)
		await check("port_far")
		await ride(func() -> Vector3: return end, func() -> Vector3: return f * Vector3(8.0, 0, -20.0), 12)
		await check("port_pier")
	print("ВСЕГО видов %d, с морем внутри %d; кадров %d, без крышки и выреза %d" % [seen, bad, frames, gaps])
	print("ГОТОВО")
