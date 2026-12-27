extends RefCounted
## Сколько граней и вызовов стоят кирпич и дранка раскрытых домов дальше 19 м: одно место, одна и та же минута, правило то есть, то нет.
func _num() -> Vector2i:
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

func _own() -> Vector2i:
	var out := Vector2i.ZERO
	for k: Vector3i in G.build._regions:
		var r: Dictionary = G.build._regions[k]
		if not r.live or not r.get("solo", false) or not r.get("seen", false):
			continue
		for m: String in r.mm:
			var n: MultiMeshInstance3D = r.mm[m]
			if is_instance_valid(n) and n.visible and n.multimesh.mesh:
				var tri := 0
				for s in n.multimesh.mesh.get_surface_count():
					var ar := n.multimesh.mesh.surface_get_arrays(s)
					tri += ((ar[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if ar[Mesh.ARRAY_INDEX] else (ar[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
				out += Vector2i(tri * n.multimesh.instance_count, 1)
	return out

func _brick(t: Node, on: bool) -> void:
	Build.skins = on
	for k: Vector3i in G.build._regions:
		var r: Dictionary = G.build._regions[k]
		if r.live and r.get("solo", false):
			G.build._soil(r)
			r.calm = true
	await t.sec(12.0)

func _at(t: Node, what: String, p: Vector3, yaw: float) -> void:
	var P := G.player
	P.global_position = Vector3(p.x, maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + 0.2, p.z)
	P.velocity = Vector3.ZERO
	P.yaw = yaw
	P.pitch = 0.0
	P.reset_physics_interpolation()
	await t.sec(25.0)
	G.folk.process_mode = Node.PROCESS_MODE_DISABLED
	G.fauna.process_mode = Node.PROCESS_MODE_DISABLED
	G.game.vehicles.process_mode = Node.PROCESS_MODE_DISABLED
	for turn in 2:
		for on: bool in [false, true]:
			await _brick(t, on)
			var sum := Vector2i.ZERO
			for i in 6:
				await t.get_tree().process_frame
				sum += _num()
			var far := 0
			for id: String in G.folk.quarter.towns:
				far += (G.folk.quarter.towns[id] as Quarter.Town).real.size()
			print("ЦЕНА %s, правило %s: кадр %d граней %d вызовов; участки домов %s; раскрыто домов %d" % [what, "есть" if on else "нет", sum.x / 6, sum.y / 6, _own(), far])
			if turn == 0:
				await t.shot("sc_cost_%s_%d" % [what, int(on)])
	Build.skins = true
	G.folk.process_mode = Node.PROCESS_MODE_INHERIT
	G.fauna.process_mode = Node.PROCESS_MODE_INHERIT
	G.game.vehicles.process_mode = Node.PROCESS_MODE_INHERIT

func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	G.opt.tips = false
	G.player.set_physics_process(false)
	G.sky.set_weather("clear", 99.0)
	G.sky.time = floorf(G.sky.time) + 0.42
	var w: Dictionary = G.folk.around(G.player.global_position, 1)[0]
	Ages.hurry(w)
	var f: Vector3 = w.fire
	await _at(t, "деревня", f + Vector3(7, 0, 9), atan2(7.0, 9.0))
	var got: Dictionary = load("res://tests/run_towns.gd").make(3)
	var v: Dictionary = got.v
	var c: Vector3 = v.fire if v.fire is Vector3 else v.p
	await _at(t, "город", c + Vector3(7, 0, 9), atan2(7.0, 9.0))
	if v.has("port"):
		var x := G.arr_xf(v.port.xf)
		var a := x * Vector3(0, 0, -14)
		var d := (v.p as Vector3) - a
		await _at(t, "пирс", a, atan2(-d.x, -d.z))
	print("ЦЕНА всё")
