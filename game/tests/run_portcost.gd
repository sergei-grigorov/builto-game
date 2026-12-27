extends RefCounted
## Чего стоит подход к каменному городу с портом: мс процессора, вызовы, треугольники и худший кадр, когда у города встают суда.
## Буквы: s - стоим на одном удалении, w - идём от края видимости к набережной. Для счёта вызовов нужна картинка (xvfb).

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	await t.begin(seed_v)
	D.T = t
	G.opt.tips = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "sw"
	var w: Dictionary = await D._city()
	if w.is_empty():
		return
	var f := G.arr_xf(w.port.xf)
	G.player.set_physics_process(false)
	if only.contains("w"):
		await _walk(f, w)
	if only.contains("s"):
		for z: float in [470.0, 250.0, 4.0]:
			await _spot(f, z, w)


func _ships(near := 1e9) -> int:
	return G.folk.harbor.trips.filter(func(q: Dictionary) -> bool: return q.get("tramp", false) and is_instance_valid(q.get("ship")) and (q.ship as Node3D).global_position.distance_to(G.player.global_position) < near).size()


func _face(p: Vector3) -> void:
	var d := p - G.player.global_position
	G.player.yaw = atan2(-d.x, -d.z)
	G.player.pitch = -0.05


func _go(f: Transform3D, z: float) -> void:
	var p := f * Vector3(0, 0, z)
	p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + (1.2 if z < 10.0 else 14.0)
	G.player.global_position = p
	G.player.velocity = Vector3.ZERO
	G.player.reset_physics_interpolation()
	_face(f * Vector3(0, 0, -30.0))


static func _cpu() -> float:
	return (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0


func _spot(f: Transform3D, z: float, w: Dictionary) -> void:
	_go(f, z)
	await T.sec(45.0)
	G.sky.time = floorf(G.sky.time) + 0.45
	var ms: Array[float] = []
	var u := Time.get_ticks_usec()
	for i in 240:
		await T.get_tree().process_frame
		ms.append((Time.get_ticks_usec() - u) / 1000.0)
		u = Time.get_ticks_usec()
	ms.sort()
	# Счётчик движка держит худшее за секунду: берём по одному числу в секунду и середину из них.
	var cpu: Array[float] = []
	for i in 15:
		await T.get_tree().create_timer(1.05, true, false, true).timeout
		cpu.append(_cpu())
	cpu.sort()
	print("  процессор за 15 с: середина %.2f мс, худшая секунда %.2f" % [cpu[7], cpu[-1]])
	print("место %.0f м: кадр %.2f мс, p95 %.2f, худший %.2f, процессор %.2f мс, вызовов %d, треугольников %d тыс, судов %d (ближе 330 м %d), людей %d, узлов %d" % [z, ms[120], ms[228], ms[-1], _cpu(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, _ships(), _ships(330.0), G.folk.people.size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])


## Идём к городу шагом 9 м/с; каждый кадр, на котором в мире прибавилось судно, считаем отдельно.
func _walk(f: Transform3D, _w: Dictionary) -> void:
	var z := 560.0
	_go(f, z)
	await T.sec(20.0)
	var ms: Array[float] = []
	var born := []
	var n: int = G.game.vehicles.get_child_count()
	var u := Time.get_ticks_usec()
	var u2 := u
	while z > 30.0:
		await T.get_tree().process_frame
		var now := Time.get_ticks_usec()
		var d := (now - u) / 1000.0
		u = now
		ms.append(d)
		z -= 9.0 * minf(0.1, d / 1000.0)
		_go(f, z)
		var k: int = G.game.vehicles.get_child_count()
		if k > n:
			born.append("%.0f м: %.1f" % [z, d])
		n = k
	var all := ms.duplicate()
	all.sort()
	print("подход: кадров %d за %.0f с, середина %.2f мс, p99 %.2f, худшие %s" % [all.size(), (u - u2) / 1e6, all[all.size() / 2], all[int(all.size() * 0.99)], all.slice(-6).map(func(q: float) -> float: return snappedf(q, 0.1))])
	print("  встали суда (где игрок: мс кадра): ", born)
