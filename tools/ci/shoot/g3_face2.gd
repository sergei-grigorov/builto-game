extends RefCounted
## Подробная модель дома в упор: новая (по частям, камни отдельно) против прежней (одной сеткой, краска house, все три ряда камней).
var T: Node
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
func pic() -> Image:
	for i in 4:
		await RenderingServer.frame_post_draw
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im
func side(t: Quarter.Town, i: int, when: String) -> void:
	var l: Array = t.v.lots[i]
	var key: String = l[4]
	var f := Quarter.xf(l)
	var cam := T.get_viewport().get_camera_3d()
	var deep := Quarter.size_of(key).y * 0.5
	var foot := Quarter._foot(key) if (key[0] != "s" or Houses.has(key)) and not Quarter.bare(key) and not Publics.is_key(key) else Vector2.ZERO
	# Прежняя модель: тот же чертёж, той же функцией, но одной сеткой.
	var whole := G.folk.quarter._still(t, Quarter.bake(Quarter.pieces(Ruins.plain(key)), false, foot, true), f * Quarter.SNUG)
	whole.material_override = G.mat("house")
	var stones: MultiMeshInstance3D = null
	if foot != Vector2.ZERO:
		var at: Array = Build.clad("block", Transform3D(Basis.IDENTITY, Vector3(0, -0.85, 0)), Vector3(foot.x, 1.7, foot.y), {})[1]
		stones = G.folk.quarter._still(t, Quarter._stones(), Transform3D.IDENTITY)
		stones.multimesh.instance_count = at.size()
		for k in at.size():
			stones.multimesh.set_instance_transform(k, f * Quarter.SNUG * at[k])
		stones.material_override = G.mat("house")
	var now: Array = [t.fine[i]] + ([t.curb[i]] if t.curb.has(i) else [])
	for far: float in [3.0, 8.0, 15.0]:
		for turn: float in [0.0, 0.7]:
			var eye := f * (Vector3(sin(turn), 0, -cos(turn)) * (deep + far))
			eye.y = maxf(eye.y, G.world.top(eye.x, eye.z)) + 1.65
			var to := f * Vector3(0, 1.4 + far * 0.12, -deep * cos(turn))
			cam.global_transform = Transform3D(Basis.looking_at(to - eye), eye)
			whole.visible = false
			if stones:
				stones.visible = false
			for n: Node3D in now:
				n.visible = true
			var a: Image = await pic()
			whole.visible = true
			if stones:
				stones.visible = true
			for n: Node3D in now:
				n.visible = false
			var b: Image = await pic()
			var x := a.get_data()
			var y := b.get_data()
			var bad := 0
			var top := 0
			for q in x.size():
				var d := absi(x[q] - y[q])
				bad += int(d > 6)
				top = maxi(top, d)
			var name := "%s_%s_%d_%d" % [when, key.replace(".", "_"), int(far), int(turn > 0.0)]
			print("РАЗНИЦА %s: %.4f%% точек, наибольшая %d" % [name, 100.0 * bad / x.size(), top])
			a.save_jpg("/tmp/shots/g3_face_%s_new.jpg" % name, 0.9)
			b.save_jpg("/tmp/shots/g3_face_%s_old.jpg" % name, 0.9)
	for n: Node3D in now:
		n.visible = true
	whole.queue_free()
	if stones:
		stones.queue_free()
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.0
	G.sky.time = 3.36
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	var got: Dictionary = await R.make(3)
	var c: Vector3 = got.c
	c.y = G.world.top(c.x, c.z)
	look(up(c + Vector3(9, 0, 9)), up(c))
	await t.sec(28.0)
	var seen := {}
	for q: Array in [["day", 3.42], ["eve", 3.84], ["day", 4.42], ["eve", 4.84], ["day", 5.42]]:
		var at: Vector3 = {3.42: Vector3(9, 0, 9), 3.84: Vector3(9, 0, 9), 4.42: Vector3(-55, 0, 30), 4.84: Vector3(-55, 0, 30), 5.42: Vector3(50, 0, -60)}[q[1]]
		look(up(c + at), up(c) + Vector3(0, 0.5, 0))
		G.sky.time = q[1]
		await t.sec(14.0)
		G.sky.time = q[1]
		await t.sec(1.0)
		T.process_mode = Node.PROCESS_MODE_ALWAYS
		G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
		T.get_tree().paused = true
		Engine.time_scale = 0.0
		G.hud.visible = false
		Cover.on = false
		Cover.apply()
		var cam := T.get_viewport().get_camera_3d()
		var home := cam.global_transform
		for town: Quarter.Town in G.folk.quarter.towns.values():
			for i: int in town.fine:
				var key: String = town.v.lots[i][4]
				if seen.has(q[0] + key) or seen.size() >= 14 or Ruins.stage(key) >= 0:
					continue
				seen[q[0] + key] = true
				await side(town, i, q[0])
		cam.global_transform = home
		Cover.on = true
		Cover.apply()
		G.hud.visible = true
		Engine.time_scale = 1.0
		T.get_tree().paused = false
	print("ГОТОВО")
