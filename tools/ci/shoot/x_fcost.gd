extends RefCounted
## Чего стоит пожар кадру: с одного места, до поджога и раз в две секунды, пока горит. Дома, поджог и место - как в x_fire.
## Сравнивают две игры парой «shoot x_fcost»: вызовы отрисовки и треугольники от машины не зависят, миллисекунды - время главного потока.
func now(t: Node, what: String, o: Variant) -> void:
	var calls := 0.0
	var tris := 0.0
	var ms := 0.0
	var step := 0.0
	const N := 12
	for i in N:
		await t.get_tree().process_frame
		calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		step += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	print("ЦЕНА %s: горит %d, вызовов %.0f, треугольников %.0f, кадр %.2f мс, шаг %.2f мс" % [what, G.fires.burning.size(), calls / N, tris / N, ms / N, step / N])


func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var R: RefCounted = load("res://tests/run_brigade.gd").new()
	if not await R.pick(t):
		print("НЕТ ДЕРЕВНИ")
		return
	var P := G.player
	G.hud.visible = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = floorf(G.sky.time) + 0.42
	var l: Dictionary = R.lean()
	P.set_physics_process(false)
	var x: Vector3 = l.x
	var side: Vector3 = l.side
	var at := x + side * 16.0 + Vector3(0, 6.0, 0)
	var to := x + Vector3(0, 3.0, 0)
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	await t.sec(10.0)
	for i in 3:
		await now(t, "до поджога", null)
		await t.sec(1.0)
	G.fires.ignite_part(l.edge)
	R._burn(l.a, 2)
	for i in 45:
		await t.sec(2.0)
		await now(t, "%d с" % (i * 2 + 2), null)
		if i in [5, 12]:
			await t.shot("x_fcost_%d" % (i * 2 + 2))
		if i > 8 and G.fires.burning.is_empty():
			break
	for i in 3:
		await t.sec(2.0)
		await now(t, "потухло", null)
	P.set_physics_process(true)
	print("ГОТОВО x_fcost")
