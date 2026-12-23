extends RefCounted
## Куда уходит процессор: каждую часть игры по очереди выключаем и смотрим, насколько легче стал кадр.
## Мерить на виртуальном видеочипе (tests/shader_cost.gd): там отрисовка ничего не стоит.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var P := G.player
	var o := P.global_position
	await t.sec(4.0)
	await _m(t, "лес", {})
	var f := G.fires.make(t.ground(o.x + 2, o.z + 2), "pile")
	f.fuel = 900.0
	f.ignite()
	await t.sec(1.0)
	await _m(t, "у костра", {"Fires": G.fires})
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	await t.put(t.ground(v.p.x - 60, v.p.z) + Vector3(0, 1, 0))
	await t.sec(12.0)
	await t.put(t.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 1, 0))
	await t.sec(8.0)
	print("людей %d, зверей %d, деталей %d, рыб %d, вещей %d" % [G.folk.people.size(), G.fauna.list.size(), G.build.parts.size(), G.fauna.fishes.size(), G.loose.get_child_count()])
	_calls(t)
	await _m(t, "деревня", {"Folk": G.folk, "Fauna": G.fauna, "Build": G.build, "Hud": G.hud, "Sky": G.sky, "Flora": G.flora, "Terrain": G.terrain, "Water": G.water, "Snd": G.snd, "Fires": G.fires, "Player": P, "Loose": G.loose})


func _m(t: Node, what: String, off: Dictionary) -> void:
	var base := await _avg(t)
	print("%-10s кадр %.2f мс, физика за шаг %.2f мс, отрисовка на процессоре %.2f мс, вызовов %d" % [what, base[0], base[1], base[2], base[3]])
	print("    физика: тел в движении %d, пар %d, групп %d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	for n: String in off:
		var x: Node = off[n]
		x.process_mode = Node.PROCESS_MODE_DISABLED
		var a := await _avg(t)
		x.process_mode = Node.PROCESS_MODE_INHERIT
		print("    %-8s %6.2f мс кадра, %6.2f мс шага физики" % [n, base[0] - a[0], base[1] - a[1]])


func _avg(t: Node) -> Array:
	await t.sec(0.4)
	var rid: RID = t.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var n := 0
	var at := Time.get_ticks_usec()
	var ph := 0.0
	var dr := 0.0
	while Time.get_ticks_usec() - at < 1500000:
		await t.get_tree().process_frame
		ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		dr += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		n += 1
	return [(Time.get_ticks_usec() - at) / 1000.0 / n, ph / n * 1000.0, dr / n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]


## Цена одного вызова у каждого узла с обработкой, мкс; в сумме по скриптам.
func _calls(t: Node) -> void:
	var sum := {}
	for n: Node in t.get_tree().root.find_children("*", "", true, false):
		if n.get_script() == null or n == t:
			continue
		var s: String = (n.get_script() as Script).resource_path.get_file()
		for m: String in ["_process", "_physics_process"]:
			if m == "_physics_process" and n is RigidBody3D:
				continue
			if not n.has_method(m) or not n.is_inside_tree() or not n.can_process():
				continue
			var a := Time.get_ticks_usec()
			for i in 12:
				if is_instance_valid(n):
					n.call(m, 0.016)
			var k := "%s %s" % [s, m]
			var q: Array = sum.get(k, [0, 0.0])
			sum[k] = [q[0] + 1, q[1] + (Time.get_ticks_usec() - a) / 12.0]
	var keys := sum.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return sum[a][1] > sum[b][1])
	for k: String in keys:
		if sum[k][1] > 8.0:
			print("    %-34s узлов %3d, всего %6.0f мкс" % [k, sum[k][0], sum[k][1]])
