extends RefCounted
## Нагруженные места: сколько процессора ест кадр, какой худший и какие функции дороже всех.
## Буквы: g - галеон с командой в море, b - бриг с командой у якоря, v - деревня на 32 человека, s - лагерь отряда из 12, c - город: набережная и рынок.
## Сравнивать две версии на одной машине подряд, с --fixed-fps 60. С ключом -d (отладчик) печатает ещё и функции с числом вызовов.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gbvsc"
	for c: String in only:
		await call("_" + c)
	t.ok(true, "замер")


func _g() -> void:
	await _sail("galleon", 10, "галеон в море", true)


func _b() -> void:
	await _sail("brig", 8, "бриг на якоре", false)


func _sail(kind: String, n: int, name: String, go: bool) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	var s := G.folk.squad
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 8, 20)
	await T.sec(10.0)
	var ship := Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -1.6, 0)))
	await T.sec(4.0)
	await _see(name + ", пустой")
	_crowd(v, n)
	s.sea = true
	var roles := ["helm", "sail", "sail", "cook", "guard", "gun", "carp", "look", "sail", "gun"]
	for i in n:
		s.set_role(s.mates[i], roles[i], ship)
	s.go = go
	s.course = ship.global_rotation.y
	G.player.global_position = ship.global_position + Vector3(0, 9, 14)
	await T.sec(8.0)
	await _see("%s, команда %d" % [name, n])
	for m: Dictionary in s.mates.duplicate():
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates = []
	s.sea = false
	s.go = false
	ship.queue_free()
	await T.sec(1.0)


func _crowd(v: Dictionary, n: int) -> void:
	var s := G.folk.squad
	s.mates = []
	for i in n:
		var m := {"village": v.id, "index": 400 + i, "name": "Матрос %d" % i, "trade": "wood", "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(G.player.global_position), "post": G.arr(G.player.global_position)}
		s.mates.append(m)
		s._bring(m)


func _v() -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	Ages.hurry(v)
	v.pop = 32
	G.player.set_physics_process(false)
	G.player.global_position = T.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 1, 0)
	await T.sec(35.0)
	await _see("деревня, жителей %d" % int(v.pop))


func _s() -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(T)
	await T.stand(o + Vector3(6, 0.4, 0))
	_crowd(v, 12)
	for m: Dictionary in G.folk.squad.mates:
		m.job = "own"
	await T.sec(30.0)
	await _see("лагерь отряда, 12 человек")
	G.folk.squad.mates = []


func _c() -> void:
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = T
	var w: Dictionary = await D._city()
	if w.is_empty():
		return
	var f := G.arr_xf(w.port.xf)
	G.player.set_physics_process(false)
	G.player.global_position = f * Vector3(0, 1.5, 4)
	await T.sec(60.0)
	await _see("город, набережная")
	G.player.global_position = (w.fire as Vector3) + Vector3(5, 1.0, 5)
	await T.sec(15.0)
	await _see("город, рынок")


func _see(name: String) -> void:
	var near := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.global_position.distance_to(G.player.global_position) < 40.0).size()
	print("== %s: людей %d (ближе 40 м %d), зверей %d, судов %d, вещей %d, деталей %d, узлов %d" % [name, G.folk.people.size(), near, G.fauna.list.size(), G.game.vehicles.get_child_count(), G.loose.get_child_count(), G.build.parts.size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	print("   физика: в движении %d, пар %d, групп %d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	var ms: Array[float] = []
	for i in 600:
		var u := BuiltoStructure.cpu_time()
		await T.get_tree().process_frame
		ms.append((BuiltoStructure.cpu_time() - u) / 1000.0)
	var worst := ms.duplicate()
	worst.sort()
	print("   кадр: среднее %.2f мс, середина %.2f, p95 %.2f, p99 %.2f, худшие %s, дольше 16 мс %d, дольше 30 мс %d" % [ms.reduce(func(k: float, e: float) -> float: return k + e, 0.0) / 600.0, worst[300], worst[570], worst[594], str(worst.slice(-4).map(func(e: float) -> float: return snappedf(e, 0.1))), worst.filter(func(e: float) -> bool: return e > 16.0).size(), worst.filter(func(e: float) -> bool: return e > 30.0).size()])
	if EngineDebugger.is_active():
		print("@@ ", name)
		EngineDebugger.profiler_enable("scripts", true)
		for i in 300:
			await T.get_tree().process_frame
		EngineDebugger.profiler_enable("scripts", false)
		print("@@ конец")
