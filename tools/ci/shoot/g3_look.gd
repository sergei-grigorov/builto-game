extends RefCounted
## Одни и те же места до и после: город, дом внутри, вечер, причал, палуба и кубрик. Имя кадра начинается с метки из /tmp/g3_tag.txt, если она есть.
var T: Node
var tag := "x"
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
func snap(n: String, p: Vector3, to: Vector3, when: float, wait := 12.0) -> void:
	G.sky.time = when
	look(p, to)
	await T.sec(wait)
	G.sky.time = when
	look(p, to)
	await T.sec(0.6)
	await T.shot("g3_look_%s_%s" % [tag, n])
	print("КАДР %s: вызовов %d, треугольников %d тыс." % [n, RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000])
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	tag = "new" if ResourceLoader.exists("res://src/world/cover.gd") else "old"
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.0
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	var got: Dictionary = await R.make(3)
	var c: Vector3 = got.c
	c.y = G.world.top(c.x, c.z)
	look(up(c + Vector3(9, 0, 9)), up(c))
	await t.sec(28.0)
	var up1 := Vector3(0, 0.6, 0)
	await snap("street", up(c + Vector3(24, 0, 3)), up(c + Vector3(60, 0, 10)), 3.42)
	await snap("street2", up(c + Vector3(24, 0, 3)), up(c + Vector3(-20, 0, 30)) + up1, 3.42)
	await snap("square", up(c + Vector3(9, 0, 9)), up(c), 3.50)
	await snap("eve", up(c + Vector3(9, 0, 9)), up(c + Vector3(-9, 0, -30)) + up1, 3.82)
	await snap("walls", up(c + Vector3(40, 0, 25)), up(c + Vector3(55, 0, -20)) + up1, 3.60)
	var best: Array = []
	for l: Array in got.v.lots:
		if int(l[6]) == 1 and (best.is_empty() or G.flat(c).distance_to(Vector2(l[0], l[2])) < G.flat(c).distance_to(Vector2(best[0], best[2]))):
			best = l
	var h := Quarter.xf(best)
	await snap("inside", h * Vector3(0.6, 1.9, -1.2), h * Vector3(-1.0, 1.0, 1.5), 3.42)
	await snap("window", h * Vector3(-1.4, 1.7, 0.6), h * Vector3(-6.0, 1.2, 1.6), 3.42)
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = t
	var w: Dictionary = await D._city()
	if not w.is_empty():
		var f := G.arr_xf(w.port.xf)
		var p := f * Vector3(0, 0, 4.0)
		p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + 1.7
		await snap("pier", p, f * Vector3(0, 0, -30.0), 3.45, 40.0)
		await snap("pier2", p, p + f.basis * Vector3(20, 0, 4), 3.45)
		var at := f * Vector3(0, 0, -150.0)
		at.y = G.world.water_level(at.x, at.z)
		var s := Shipwright.spawn("brig", Transform3D(f.basis, at + Vector3(0, float(Dockside.LINE.get("brig", 0.5)), 0)), 3)
		s.freeze = true
		look(at + Vector3(0, 8, 0), at + Vector3(0, 6, -10))
		await t.sec(20.0)
		var decks: Array = Shipwright.PLANS["brig"].decks
		var top := float(decks[decks.size() - 1])
		await snap("deck", s.global_transform * Vector3(0.9, top + 1.7, 3.0), s.global_transform * Vector3(0, top + 1.6, -6.0), 3.45)
		await snap("deck_shore", s.global_transform * Vector3(0.9, top + 1.7, 0.0), f * Vector3(0, 6.0, 0.0), 3.45)
		await snap("hold", s.global_transform * Vector3(0.6, float(decks[0]) + 1.6, 3.0), s.global_transform * Vector3(0, float(decks[0]) + 1.4, -6.0), 3.45)
	print("ГОТОВО")
