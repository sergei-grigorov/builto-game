extends RefCounted
## Плавно ли сменяется подробность построек и идёт ли тень за человеком без рывков.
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
## Глаза переставлены за границу ступени, время замедлено в двадцать раз: каждый кадр - 10-20 мс игры. Насколько велик самый большой скачок между соседними кадрами?
func melt(what: String, from: Vector3, to: Vector3, at: Vector3) -> void:
	look(from, at)
	await T.sec(6.0)
	G.sky.time = 3.42
	look(to, at)
	G.game.process_mode = Node.PROCESS_MODE_INHERIT
	Engine.time_scale = 0.05
	var was: PackedByteArray
	var first: PackedByteArray
	var rows := []
	var pics := []
	for k in 46:
		await RenderingServer.frame_post_draw
		var im := T.get_viewport().get_texture().get_image()
		im.resize(800, 360, Image.INTERPOLATE_NEAREST)
		im.convert(Image.FORMAT_RGB8)
		var d := im.get_data()
		if k == 2:
			first = d
		if k > 2:
			rows.append(_apart(was, d))
			pics.append(im)
		was = d
	var top := 0
	for k in rows.size():
		if rows[k] > rows[top]:
			top = k
	rows.sort()
	print("СМЕНА %s: всего сменилось точек %.2f%%, самый большой скачок за кадр %.2f%% (кадр %d), обычный кадр %.2f%%; узлов тает %d" % [what, _apart(first, was), rows[-1], top, rows[rows.size() / 2], T.get_tree().root.find_children("*", "MultiMeshInstance3D", true, false).filter(func(m: MultiMeshInstance3D) -> bool: return m.material_override == G.mat("melt")).size()])
	pics[maxi(0, top - 1)].save_jpg("/tmp/shots/g3_melt_%s_a.jpg" % what, 0.9)
	pics[top].save_jpg("/tmp/shots/g3_melt_%s_b.jpg" % what, 0.9)
	Engine.time_scale = 1.0
func _apart(a: PackedByteArray, b: PackedByteArray) -> float:
	var n := 0
	for i in range(0, a.size(), 3):
		n += int(absi(a[i] - b[i]) + absi(a[i + 1] - b[i + 1]) + absi(a[i + 2] - b[i + 2]) > 36)
	return 100.0 * n / (a.size() / 3)
## Тень идущего человека на карте: насколько она гуляет относительно него от кадра к кадру. Точка карты - 8 см.
func shadows() -> void:
	var s: Shade = G.sky._shade
	Engine.time_scale = 0.05
	var way := {}
	for k in 60:
		await RenderingServer.frame_post_draw
		var im := s.get_texture().get_image()
		var base := s._still.get_texture().get_image()
		var t := s._eye.global_transform
		var w := im.get_width()
		for p: Node3D in G.folk.people:
			if not is_instance_valid(p) or p.global_position.distance_to(G.player.global_position) > 16.0:
				continue
			var d := p.global_position - t.origin
			var u := (d.dot(t.basis.x) / Shade.SPAN + 0.5) * w
			var v := (-d.dot(t.basis.y) / Shade.SPAN + 0.5) * w
			var sum := Vector2.ZERO
			var n := 0
			for x in range(int(u) - 24, int(u) + 25):
				for y in range(int(v) - 24, int(v) + 25):
					if x < 0 or y < 0 or x >= w or y >= w:
						continue
					if im.get_pixel(x, y).r > base.get_pixel(x, y).r + 0.1:
						sum += Vector2(x + 0.5, y + 0.5)
						n += 1
			if n > 8:
				(way.get_or_add(p, []) as Array).append([sum / n - Vector2(u, v), n, p.global_position])
	for p: Node3D in way:
		var l: Array = way[p]
		if l.size() < 40:
			continue
		var most := 0.0
		var jump := 0.0
		for i in range(1, l.size()):
			jump = maxf(jump, (l[i][0] as Vector2).distance_to(l[i - 1][0]))
			most = maxf(most, (l[i][0] as Vector2).distance_to(l[0][0]))
		print("ТЕНЬ: прошёл %.2f м за %d кадров, тень сдвинулась относительно него не больше %.2f точки карты, за один кадр не больше %.2f" % [(l[-1][2] as Vector3).distance_to(l[0][2]), l.size(), most, jump])
	Engine.time_scale = 1.0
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
	G.sky.time = 3.42
	look(up(c + Vector3(9, 0, 9)), up(c) - Vector3(0, 0.6, 0))
	await t.sec(12.0)
	await shadows()
	var best: Array = []
	for l: Array in got.v.lots:
		if int(l[6]) == 1 and (best.is_empty() or G.flat(c).distance_to(Vector2(l[0], l[2])) < G.flat(c).distance_to(Vector2(best[0], best[2]))):
			best = l
	var h := Quarter.xf(best).origin
	var a := ((c - h) * Vector3(1, 0, 1)).normalized()
	look(up(h + a * 20.0), h + Vector3(0, 2, 0))
	await t.sec(20.0)
	for q: Array in [["30", 38.0, 27.0], ["19", 25.0, 17.5], ["7", 11.5, 9.0], ["back", 9.0, 14.0]]:
		await melt(q[0], up(h + a * float(q[1])), up(h + a * float(q[2])), h + Vector3(0, 2, 0))
	print("ГОТОВО")
