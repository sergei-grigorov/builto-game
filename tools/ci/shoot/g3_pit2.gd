extends RefCounted
## Дыры в земле: яма с подкопом под дёрном, обвал, пещера, ход. Луч физики говорит, что стена есть, а на кадре видна подложка (дальняя земля и небо красим в чистый пурпур) - значит дыра.
var T: Node
var on := true
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1, 1))
	P.deep = maxf(0.0, G.world.top(P.global_position.x, P.global_position.z) - (P.global_position.y + 1.6))
	P.closed_in = P._enclosed() if P.deep > 2.0 else 0.0
func pic() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im
func dye(back := {}) -> Dictionary:
	if not back.is_empty():
		for n: String in back:
			G.mat(n).shader = back[n]
		return {}
	var was := {}
	for n: String in ["terrain_far:mid", "terrain_far:far", "sky"]:
		var m := G.mat(n)
		was[n] = m.shader
		var s := Shader.new()
		var code := m.shader.code.replace("#include \"", "#include \"res://shaders/")
		var i := code.rfind("}")
		s.code = code.substr(0, i) + "\tALBEDO = vec3(1.0, 0.0, 1.0);\n}\n"
		m.shader = s
	return was
var shots := {}
## Дождаться, пока вокруг встанет вся земля и лягут мелкие клетки.
func ready_(most := 60.0) -> void:
	var N := G.terrain
	await T.sec(1.0)
	for i in int(most * 4.0):
		if N._want.is_empty() and N._flying.is_empty() and N._running == 0 and N.bumps._flying.is_empty():
			break
		await T.sec(0.25)
	print("ЗЕМЛЯ ждёт %d, строится %d, кусков %d" % [N._want.size(), N._running, N._chunks.size()])
	await T.sec(1.0)
## Просто кадры: вниз-вперёд на четыре стороны.
func see(what: String, eye: Vector3) -> void:
	var cam := T.get_viewport().get_camera_3d()
	for i in 4:
		look(eye, eye + Vector3(cos(i * PI / 2), -0.25, sin(i * PI / 2)))
		await T.sec(0.7)
		(await pic()).save_jpg("/tmp/shots/g3_pit2_see_%s%d.jpg" % [what, i], 0.88)
## Смотрим кругом с одного места.
func round_(what: String, eye: Vector3, n := 10) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	look(eye, eye + Vector3(1, 0, 0))
	await T.sec(1.5)
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	G.hud.visible = false
	var hands: bool = G.player.hands.visible
	G.player.hands.visible = false
	for w: String in ["water:near", "water:mid", "water:far", "water:sea"]:
		pass
	var cam := T.get_viewport().get_camera_3d()
	var home := cam.global_transform
	var sum := {true: 0, false: 0}
	var rays := 0
	for i in n:
		cam.global_transform = Transform3D(Basis.from_euler(Vector3([-0.5, 0.0, 0.35][i % 3], i * TAU / n * 1.7, 0)), eye)
		Cover.watch(eye)
		var free := T.get_tree().root.use_occlusion_culling
		var got := {}
		var back := dye()
		await pic()
		for o: bool in [true, false]:
			T.get_tree().root.use_occlusion_culling = o and free
			var im: Image = await pic()
			got[o] = im
		dye(back)
		var box := T.get_viewport().get_visible_rect().size
		var bad := {true: 0, false: 0}
		var at := Vector2.ZERO
		for x in 80:
			for y in 36:
				var uv := Vector2((x + 0.5) / 80.0, (y + 0.5) / 36.0)
				var d := cam.project_ray_normal(uv * box)
				var h := G.ray(eye, eye + d * 14.0, G.LAYER_TERRAIN)
				if h.is_empty() or (h.position as Vector3).distance_to(eye) < 0.3:
					continue
				rays += 1
				for o: bool in [true, false]:
					var c: Color = (got[o] as Image).get_pixel(int(uv.x * got[o].get_width()), int(uv.y * got[o].get_height()))
					if c.r > 0.8 and c.b > 0.8 and c.g < 0.35:
						bad[o] += 1
						at = uv
		sum[true] += bad[true]
		sum[false] += bad[false]
		if bad[true] + bad[false] > 0:
			print("ДЫРА %s взгляд %d: лучей в пустоту с заслонами %d, без них %d, место %s, заслоны %s, глаз %s" % [what, i, bad[true], bad[false], at, free, eye])
			if int(shots.get(what, 0)) < 3:
				shots[what] = int(shots.get(what, 0)) + 1
				got[true].save_jpg("/tmp/shots/g3_pit2_%s%d_on.jpg" % [what, i], 0.85)
				got[false].save_jpg("/tmp/shots/g3_pit2_%s%d_off.jpg" % [what, i], 0.85)
				T.get_tree().root.use_occlusion_culling = free
				(await pic()).save_jpg("/tmp/shots/g3_pit2_%s%d_real.jpg" % [what, i], 0.85)
		T.get_tree().root.use_occlusion_culling = free
	print("ИТОГ %s: лучей в стену %d, из них в пустоту с заслонами %d, без них %d" % [what, rays, sum[true], sum[false]])
	cam.global_transform = home
	G.player.hands.visible = hands
	G.hud.visible = true
	Engine.time_scale = 1.0
	T.get_tree().paused = false
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	P.set_physics_process(false)
	# Ровное место с дёрном на склоне у леса.
	var c := P.global_position
	for i in 400:
		var q := P.global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (30.0 + i * 0.5)
		var y := G.world.top(q.x, q.z)
		if y > 4.0 and G.world.material(Vector3(q.x, y - 0.1, q.z)) == 1 and absf(G.world.top(q.x + 3, q.z) - y) > 0.5 and G.folk.around(q, 1)[0].p.distance_to(q) > 90.0:
			c = Vector3(q.x, y, q.z)
			break
	print("МЕСТО ", c)
	look(c + Vector3(0, 2, 0), c)
	await ready_(90.0)
	# Канава руками, потом подкопы под дёрн во все стороны.
	for i in 9:
		G.terrain.dig(c + Vector3((i - 4) * 0.55, -0.5, 0), 0.75, 0.6)
		await t.sec(0.15)
	for i in 9:
		G.terrain.dig(c + Vector3((i - 4) * 0.55, -1.2, 0), 0.75, 0.6)
		await t.sec(0.15)
	await ready_()
	await see("trench", c + Vector3(0, -0.5, 0))
	await round_("trench", c + Vector3(0, -0.5, 0))
	for k in 5:
		for s: float in [-1.0, 1.0]:
			for i in 5:
				G.terrain.dig(c + Vector3((k - 2) * 0.9, -1.0 - 0.05 * i, s * (0.7 + i * 0.35)), 0.45, 0.6)
				await t.sec(0.05)
	await see("before", c + Vector3(0.2, -0.75, 0))
	await ready_()
	await round_("under", c + Vector3(0.2, -0.75, 0), 14)
	P.set_physics_process(true)
	P.health = 100.0
	await t.put(c + Vector3(0, -1.3, 0))
	await t.sec(9.0)
	P.health = 100.0
	P.set_physics_process(false)
	await see("after", c + Vector3(0.2, -0.55, 0))
	await ready_()
	await round_("fallen", c + Vector3(0.2, -0.55, 0), 14)
	await round_("fallen2", c + Vector3(-1.6, -0.6, 0.1), 14)
	# Глубокая яма под открытым небом: стены в тени не чёрные.
	var well := c + Vector3(14, 0, 0)
	well.y = G.world.top(well.x, well.z)
	look(well + Vector3(0, 2, 0), well)
	await ready_()
	for y in 11:
		for i in 6:
			G.terrain.dig(well + Vector3(cos(i * TAU / 6) * 1.6, -0.5 * y, sin(i * TAU / 6) * 1.6), 1.1, 0.98)
		G.terrain.dig(well + Vector3(0, -0.5 * y, 0), 1.1, 0.98)
		await t.sec(0.1)
	await see("well", well + Vector3(0, -3.6, 0))
	await ready_()
	for h: float in [3.42, 3.50, 3.68]:
		G.sky.time = h
		await t.sec(2.0)
		await see("well%d" % int(h * 100), well + Vector3(0, -3.6, 0))
	G.sky.time = 3.45
	# Ход в породе и зал.
	var deep := c - Vector3(0, 9.0, 0)
	for i in 14:
		G.terrain.dig(deep + Vector3(i * 0.7, 0.9, 0), 1.2, 0.98)
		await t.sec(0.05)
	look(deep + Vector3(1, 1, 0), deep + Vector3(5, 1, 0))
	await ready_()
	await see("tunnel", deep + Vector3(3.4, 0.9, 0))
	for i in 4:
		await round_("tunnel%d" % i, deep + Vector3(1.0 + i * 2.4, 0.9, 0), 8)
	# Настоящая пещера: идём от места к месту.
	var seen := 0
	for i in 40000:
		var q := c + Vector3(G.rng.randf_range(-140, 140), 0, G.rng.randf_range(-140, 140))
		q.y = G.world.top(q.x, q.z) - G.rng.randf_range(3.5, 24.0)
		if G.world.density(q) < -0.8 and G.world.density(q + Vector3(0, 0.8, 0)) < -0.3 and G.world.water_level(q.x, q.z) < q.y - 1.0:
			look(q, q + Vector3(1, 0, 0))
			await ready_()
			await round_("cave%d" % seen, q, 10)
			# Один удар в пол: рядом с нетронутой землёй встаёт мелкая сетка.
			var fl := q
			for k in 60:
				if G.world.density(fl) > 0.0:
					break
				fl.y -= 0.1
			G.terrain.dig(fl, 0.7, 0.98)
			await ready_()
			await see("dug%d" % seen, q)
			await round_("dug%d" % seen, q, 14)
			seen += 1
			if seen >= 4:
				break
	print("ГОТОВО")
