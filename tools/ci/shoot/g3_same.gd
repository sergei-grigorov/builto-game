extends RefCounted
## Прежняя и новая краска house на одном застывшем кадре: день, вечер, снег. Прежняя - /tmp/g3_old_house.txt.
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
func pair(what: String) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	var m := G.mat("house")
	var now := m.shader
	var a: Image = await pic()
	var s := Shader.new()
	s.code = FileAccess.get_file_as_string("/tmp/g3_old_house.txt")
	m.shader = s
	await T.get_tree().create_timer(1.0, true, false, true).timeout
	var b: Image = await pic()
	m.shader = now
	await T.get_tree().create_timer(1.0, true, false, true).timeout
	var c: Image = await pic()
	for q: Array in [["новая-прежняя", a, b], ["новая-новая", a, c]]:
		var x: PackedByteArray = q[1].get_data()
		var y: PackedByteArray = q[2].get_data()
		var n := 0
		var top := 0
		for i in x.size():
			var d := absi(x[i] - y[i])
			n += int(d > 3)
			top = maxi(top, d)
		print("РАЗНИЦА %s, %s: больше 3 из 255 - %.4f%%, наибольшая %d" % [what, q[0], 100.0 * n / x.size(), top])
	a.save_jpg("/tmp/shots/g3_same_%s_new.jpg" % what, 0.9)
	b.save_jpg("/tmp/shots/g3_same_%s_old.jpg" % what, 0.9)
	Engine.time_scale = 1.0
	T.get_tree().paused = false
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
	for q: Array in [["street", Vector3(24, 0, 3), Vector3(60, 0, 10), 3.42], ["square", Vector3(9, 0, 9), Vector3.ZERO, 3.50], ["low", Vector3(20, 0, -20), Vector3(-10, 0, 5), 3.70], ["eve", Vector3(24, 0, 3), Vector3(60, 0, 10), 3.82]]:
		look(up(c + q[1]), up(c + q[2]) + Vector3(0, 0.5, 0))
		G.sky.time = q[3]
		await t.sec(10.0)
		G.sky.time = q[3]
		await t.sec(0.5)
		await pair(q[0])
	var best: Array = []
	for l: Array in got.v.lots:
		if int(l[6]) == 1 and (best.is_empty() or G.flat(c).distance_to(Vector2(l[0], l[2])) < G.flat(c).distance_to(Vector2(best[0], best[2]))):
			best = l
	var h := Quarter.xf(best)
	for q: Array in [["inside", 3.42], ["night", 3.90]]:
		G.sky.time = q[1]
		look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(-1.0, 1.0, 1.5))
		await t.sec(12.0)
		await pair(q[0])
	print("ГОТОВО")
