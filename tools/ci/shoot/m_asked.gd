extends RefCounted
## Гряды, фундамент без пола, шлюпка на стапеле, корма судов.
var P: Player


func eye(t: Node, at: Vector3, to: Vector3, n: String, wait := 2.5) -> void:
	P.set_physics_process(false)
	P.deck = null
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	await t.sec(wait)
	await t.shot(n)


func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	P = G.player
	P.spared = true
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 9.0 + 0.50
	var v := {}
	for q: Dictionary in G.folk.around(P.global_position, 14):
		if v.is_empty() and not q.get("wild", false) and (q.done as Array).has("field"):
			v = q
	await t.put(t.ground(v.p.x + 6.0, v.p.z + 4.0) + Vector3(0, 0.4, 0))
	await t.sec(20.0)
	# Гряды: ближний клочок посева.
	var best := Vector3.INF
	for a: Array in _fields():
		var o := Vector3(a[0], 0, a[1])
		if best == Vector3.INF or G.flat(o - P.global_position).length() < G.flat(best - P.global_position).length():
			best = o
	if best != Vector3.INF:
		var g: Vector3 = t.ground(best.x, best.z)
		await t.put(t.ground(best.x + 2.0, best.z + 2.0) + Vector3(0, 0.4, 0))
		await t.sec(14.0)
		await eye(t, g + Vector3(1.6, 1.65, 1.6), g + Vector3(-1.5, 0.1, -2.5), "beds0")
		await eye(t, g + Vector3(0.4, 1.0, 0.8), g + Vector3(-0.6, 0.2, -1.2), "beds1")
		await eye(t, g + Vector3(5.0, 1.65, 5.0), g + Vector3(-6.0, 0.1, -6.0), "beds2")
	# Фундамент без пола.
	var c: Vector3 = t.ground(v.p.x + 30.0, v.p.z + 26.0)
	G.build.add("block", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.15, 0)), Vector3(5.9, 0.7, 4.8), {"nail": true}, true)
	await t.put(c + Vector3(0, 1.0, 5.5))
	await t.sec(6.0)
	await eye(t, c + Vector3(1.2, 2.2, 3.4), c + Vector3(-0.8, 0.4, -1.6), "base0")
	await eye(t, c + Vector3(-1.5, 2.1, 0.4), c + Vector3(2.6, 0.45, -1.2), "base1")


	P.set_physics_process(true)
	await _screens(t)
	await _afloat(t)


## Вкладки приказов на экране отряда.
func _screens(t: Node) -> void:
	var A: RefCounted = load("res://tests/run_asked.gd").new()
	var s: Squad = await A._crew(t, P.global_position, 4)
	for k: String in ["go", "build", "water", "men"]:
		SquadScreen._topic.land = k
		G.hud.open("squad")
		await t.sec(1.2)
		await t.shot("tabs_" + k)
		G.hud.close()
		await t.sec(0.3)
	s.only = []


## Шлюпка с отрядом, ящиком в носу и плотом на буксире; шлюпка на стапеле с кормы; перила на корме.
func _afloat(t: Node) -> void:
	var A: RefCounted = load("res://tests/run_asked.gd").new()
	var c: Array = A._coast(t, P)
	if c.is_empty():
		print("БЕРЕГА НЕТ")
		return
	var dry: Vector3 = c[0]
	var out: Vector3 = c[2]
	P.set_physics_process(true)
	await t.put(dry + Vector3(0, 0.4, 0) - out * 2.0)
	await t.sec(12.0)
	var v: Vehicle = A._spawn_boat(c[1], out)
	var logs := []
	for i in 6:
		logs.append({"id": "log", "n": 1, "l": 4.2})
	var raft := Rafting.launch(logs, Transform3D(Basis(Vector3.UP, v.global_rotation.y), (c[1] as Vector3) + out * 7.0 + Vector3(0, 0.1, 0)))
	await t.sec(2.0)
	Hold.stow(v, "plank", 12)
	var s: Squad = await A._crew(t, dry - out * 4.0, 7)
	var r := s.rowers
	r.embark(s.mates.duplicate())
	await t.sec(5.0)
	await eye(t, dry - out * 3.0 + Vector3(2.5, 2.2, 0), v.global_position, "boat_board", 1.0)
	P.set_physics_process(true)
	await t.till(func() -> bool: return r.men.size() >= 7 and r._in.all(func(b: bool) -> bool: return b), 60.0)
	r.row_to(v.global_position + out * 60.0)
	await t.sec(14.0)
	var d := out.cross(Vector3.UP)
	for q: Array in [["boat_row0", v.global_position + d * 6.0 + out * 3.0 + Vector3(0, 2.6, 0)], ["boat_row1", v.global_position - out * 8.0 + d * 2.0 + Vector3(0, 2.4, 0)], ["boat_row2", v.global_position + d * 9.0 - out * 2.0 + Vector3(0, 1.8, 0)]]:
		await eye(t, q[1], v.global_position + Vector3(0, 0.5, 0), q[0], 0.4)
	print("ШЛЮПКА люди ", r.men.size(), " плот ", r.raft != null, " до плота ", snappedf(raft.global_position.distance_to(v.global_position), 0.1))
	r.drop()
	for o: Vehicle in [v, raft]:
		o.lost = true
		o.queue_free()
	# Корма вблизи и перила над ней.
	for k: String in ["boat7", "caravel", "brigantine"]:
		var o := Whole.spawn(Kinds.order(k), Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), (c[1] as Vector3) + out * 26.0))
		o.freeze = true
		await t.sec(3.0)
		var b := o.global_transform
		var up := 3.0 if k == "boat7" else 9.0
		await eye(t, b * Vector3(2.6, up * 0.8, o._len * 0.5 + up * 0.8), b * Vector3(0, up * 0.35, o._len * 0.5 - 1.0), "stern_" + k, 1.5)
		if k != "boat7":
			await eye(t, b * Vector3(1.0, up * 0.9, o._len * 0.5 - 5.0), b * Vector3(-0.4, up * 0.62, o._len * 0.5), "rail_" + k, 1.5)
		o.lost = true
		o.queue_free()
		await t.sec(0.5)


func _fields() -> Array:
	var out := []
	for k: String in G.folk._live:
		for a: Array in G.folk.villages[k].get("acres", []):
			if int(a[5]) == 1:
				out.append(a)
	return out
