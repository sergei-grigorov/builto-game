extends RefCounted
## Кадр для заставки: деревня на закате. all - посмотреть её с восьми сторон.


func run(t: Node, seed_v: int) -> void:
	G.opt.quality = 2
	G.opt.grass = 3
	G.opt.scale = 1.0
	await t.begin(seed_v)
	G.hud.pad.visible = false
	var P := G.player
	P.hands.scale = Vector3.ONE * 0.0001
	var v := {}
	for q in G.folk.around(P.global_position, 14):
		if G.folk._shore(q) and q.style == "wood":
			v = q
			break
	print(v.name, " ", v.p, " ", v.shore)
	G.sky.weather = "clear"
	G.sky._next_weather = 99.0
	await t.put(t.ground(v.p.x - 90, v.p.z) + Vector3(0, 1, 0))
	await t.sec(8.0)
	for i in 6:
		G.folk._start_next(v)
		G.folk._finish(v)
	G.sky.time = 10.0 + 18.7 / 24.0
	for i: int in ([6] if not OS.get_cmdline_user_args().has("all") else range(8)):
		var a := i * TAU / 8.0
		var p := t.ground(v.p.x + cos(a) * 34.0, v.p.z + sin(a) * 34.0) as Vector3
		await t.put(p + Vector3(0, 0.5, 0))
		await t.sec(4.0)
		P.active = false
		P.global_position = p + Vector3(0, 2.6, 0)
		P.reset_physics_interpolation()
		await t.aim(v.fire + Vector3(0, 3.0, 0))
		await t.sec(1.0)
		await t.shot("k_%d" % i)
		if i == 6:
			await RenderingServer.frame_post_draw
			t.get_viewport().get_texture().get_image().save_jpg("res://assets/title.jpg", 0.9)
		P.active = true
