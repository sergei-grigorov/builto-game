extends RefCounted
## Обстрел приморского города: с палубы, с воды и на улице после обстрела.
var P: Player
var S: RefCounted


var cam: Camera3D


## Снимает своя камера: рук игрока в кадре нет, а стоит он там же, и подробность считают от него.
func eye(t: Node, at: Vector3, to: Vector3, n: String, fov := 66.0, wait := 1.5) -> void:
	if cam == null:
		cam = Camera3D.new()
		var c := P.camera
		cam.near = c.near
		cam.far = maxf(c.far, 1200.0)
		cam.cull_mask = c.cull_mask
		cam.environment = c.environment
		cam.attributes = c.attributes
		G.game.add_child(cam)
	cam.fov = fov
	cam.look_at_from_position(at, to)
	cam.make_current()
	P.set_physics_process(false)
	P.global_position = at - (to - at).normalized() * 0.9 - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	P.yaw = cam.global_rotation.y
	P.pitch = cam.global_rotation.x
	if wait > 0.0:
		await t.sec(wait)
	cam.make_current()
	cam.reset_physics_interpolation()
	await t.get_tree().process_frame
	await t.shot(n)


var pf_at := Vector3.ZERO


func volley(n: int) -> void:
	# Дома, до которых с воды ближе: туда и бьёт эскадра.
	var o: Vector3 = S.ship.global_position
	var near := (S.v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1 and Ruins.stage(l[4]) < 3)
	if near.size() > 3 and G.rng.randf() < 0.35:
		near = [[pf_at.x + G.rng.randf_range(-40, 40), 0.0, pf_at.z + G.rng.randf_range(-10, 10), 0.0, near[0][4], 0.0, 1]]
	near.sort_custom(func(a: Array, b: Array) -> bool: return Vector2(a[0] - o.x, a[2] - o.z).length() < Vector2(b[0] - o.x, b[2] - o.z).length())
	for k in n:
		var side: Vector3 = S.ship.global_basis.x * signf((S.ship.global_basis.x as Vector3).dot(pf_at - o))
		var from: Vector3 = o + S.ship.global_basis.z * G.rng.randf_range(-60, 60) + side * 12.0 + Vector3(0, 5, 0)  # от борта, а не из-за спины: сквозь своё судно не бьют
		var l: Array = near[G.rng.randi() % mini(near.size(), 14)]
		var at := Quarter.xf(l).origin + Vector3(G.rng.randf_range(-3, 3), G.rng.randf_range(1.0, 3.5), G.rng.randf_range(-3, 3))
		var a := Gunlaying.solve(Transform3D(Basis.IDENTITY, from), at)
		var m := Gunlaying.mouth(Transform3D(Basis.IDENTITY, from), Vector2(a.x, a.y))
		Shot.fire(m[0], m[1] * Gunlaying.SPEED, "ball", 260.0, null).mine = true


func furl() -> void:
	for p: Build.Piece in S.ship.rig.spars + S.ship.rig.lines:
		if p.data.has("sail"):
			p.data.up = 0.0
	S.ship.rig.dirty = true


func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	P = G.player
	S = load("res://tests/run_shelling.gd").new()
	S.T = t
	S.P = P
	P.spared = true
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	if not await S.scene("frigate28", 95.0, true):
		return
	G.sky.time = floorf(G.sky.time) + 0.40
	G.hud.visible = false
	P.hands.visible = false
	P.deck = null
	furl()
	var ship: Vehicle = S.ship
	ship.freeze = true
	var pf := G.arr_xf(S.v.port.xf)
	var pick: Vector3 = pf * Vector3(0, 0, 6.0)
	pick.y = 4.0
	pf_at = pick
	var o := ship.global_position
	var to := ((pick - o) * Vector3(1, 0, 1)).normalized()
	var along := (-ship.global_basis.z * Vector3(1, 0, 1)).normalized()
	var top := 0.0
	var tail := 0.0
	for p in ship.parts:
		if p.data.get("form", "") == "deck":
			top = maxf(top, p.xf.origin.y)
	var half := ship._wide * 0.5
	var aft := o - along * ship._len * 0.36 + Vector3(0, top + 1.75, 0)
	var mid := o + Vector3(0, top + 1.2, 0)
	print("ОБСТРЕЛ судно ", o.snappedf(0.1), " палуба ", snappedf(top, 0.1), " до цели ", snappedf(pick.distance_to(o), 1.0))
	P.body.visible = false
	var aim := pick + Vector3(0, 3, 0)
	var spots := {"a": aft - to * (half * 0.5) + along * 1.6 + Vector3(0, 0.75, 0), "b": o - along * 10.0 - to * (half * 0.6) + Vector3(0, top + 2.6, 0), "c": aft - to * (half * 0.1) + along * 4.5 + Vector3(0, 0.5, 0)}
	# Второй корабль эскадры впереди по борту.
	var mate2 := Shipwright.spawn("frigate28", ship.global_transform.translated(along * 62.0 + to * 6.0), 5)
	mate2.freeze = true
	mate2.battery.order("open")
	await t.sec(28.0)
	for g in mate2.battery.guns:
		var j := mate2.battery.slot_of(g)
		if not j.is_empty():
			mate2.battery.lid(j.port, true, 0.2)
			mate2.battery.roll(g, true, 0.2)
	for k: String in spots:
		await eye(t, spots[k], aim, "d_before_" + k, 70.0, 3.0)
	# Орудийная палуба: люди у пушек.
	var guns := ship.battery.guns.filter(func(g: Build.Piece) -> bool: return (-(ship.global_transform * g.xf).basis.z).dot(to) > 0.5)
	guns.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.z > b.xf.origin.z)
	# Самый длинный кусок палубы без переборок, где пушек больше всего.
	var most := []
	for l: Dictionary in Berth.levels(ship):
		var walls: Array = [-99.0] + Array(l.walls) + [99.0]
		walls.sort()
		for k in walls.size() - 1:
			var here := guns.filter(func(g: Build.Piece) -> bool: return absf(g.xf.origin.y - g.size.y * 0.5 - float(l.y)) < 0.5 and g.xf.origin.z > walls[k] and g.xf.origin.z < walls[k + 1])
			if here.size() > most.size():
				most = here
	print("ОБСТРЕЛ пушек в ряду ", most.size())
	var last: Vector3 = Battery.flat(most[0]).origin
	var side := signf(last.x)
	var in0 := ship.global_transform * Vector3(last.x - side * 2.3, last.y + 1.0, last.z + 0.15)
	var in1 := ship.global_transform * Vector3(last.x - side * 0.3, last.y + 0.25, last.z - 6.5)
	await eye(t, in0, in1, "g_ready", 74.0, 14.0)
	S.load_all()
	S.mate.fire_all({"at": pick, "foe": null, "far": pick.distance_to(P.eye()), "sky": false})
	await t.till(func() -> bool: return G.folk.cannonade._clouds.size() > 3, 8.0)
	Engine.time_scale = 0.12
	for i in 6:
		await eye(t, in0, in1, "g_fire%d" % i, 74.0, 0.1)
	Engine.time_scale = 1.0
	for i in 4:
		await eye(t, in0, in1, "g_load%d" % i, 74.0, 1.5)
	S.load_all()
	ship.battery.order("open")
	await t.sec(5.0)
	S.load_all()
	S.mate.fire_all({"at": pick, "foe": null, "far": pick.distance_to(P.eye()), "sky": false})
	for g in mate2.battery.guns:
		g.data.load = true
	mate2.battery.salvo({"at": pick, "foe": null, "far": 100.0, "sky": false}, to, 99)
	# Раскат длится пару секунд, а здесь кадр рисуется долго: ждём первый дым и растягиваем время.
	P.global_position = spots.a - Vector3(0, P._eye, 0)
	await t.till(func() -> bool: return G.folk.cannonade._clouds.size() > 7, 8.0)
	Engine.time_scale = 0.12
	for i in 14:
		if i == 5:
			volley(8)
		await eye(t, spots[["a", "c", "b"][i % 3]], aim, "d_fire%d" % i, 66.0, 0.1)
	await eye(t, o + to * 9.0 - along * (ship._len * 0.5 + 9.0) + Vector3(0, 9.0, 0), o + to * 6.0 + along * 14.0 + Vector3(0, 4.0, 0), "d_board", 62.0, 0.1)
	Engine.time_scale = 1.0
	for k in 44:
		volley(9)
		await t.sec(0.6)
	for i in 4:
		S.load_all()
		ship.battery.order("open")
		await t.sec(4.0)
		S.load_all()
		S.mate.fire_all({"at": pick, "foe": null, "far": pick.distance_to(P.eye()), "sky": false})
		volley(6)
		await eye(t, spots[["a", "c", "b", "a"][i]], aim, "d_mid%d" % i, 66.0, 1.2)
	await eye(t, o - to * 34.0 - along * 26.0 + Vector3(0, 17, 0), aim, "d_side", 52.0, 2.0)
	await eye(t, o + to * 6.0 + along * 38.0 + Vector3(0, 12, 0), pick + Vector3(0, 4, 0), "d_front", 60.0, 1.0)
	print("ОБСТРЕЛ по стадиям ", (S.v.lots as Array).map(func(l: Array) -> int: return Ruins.stage(l[4])).reduce(func(d: Dictionary, n: int) -> Dictionary: d[n] = int(d.get(n, 0)) + 1; return d, {}))
	var lots: Array = S.v.lots
	var best := []
	for i in lots.size():
		var l: Array = lots[i]
		if int(l[6]) == 1 and Ruins.stage(l[4]) >= 2:
			var n := 0
			for q: Array in lots:
				n += int(Ruins.stage(q[4]) >= 1 and Vector2(q[0] - l[0], q[2] - l[2]).length() < 26.0)
			best.append([-n, i])
	best.sort()
	var used: Array[Vector3] = []
	for e: Array in best:
		var x := Quarter.xf(lots[e[1]])
		if used.size() >= 4 or used.any(func(q: Vector3) -> bool: return q.distance_to(x.origin) < 15.0):
			continue
		used.append(x.origin)
		var a: Vector3 = x * Vector3(5.5, 0, -9.0)
		await t.put(Vector3(a.x, G.world.top(a.x, a.z) + 0.4, a.z))
		await t.sec(9.0)
		volley(10)
		await t.sec(2.0)
		a.y = G.world.top(a.x, a.z) + 1.7
		await eye(t, a, x * Vector3(-3.0, 1.8, 1.0), "r%da" % used.size(), 72.0, 3.0)
		var b: Vector3 = x * Vector3(-9.0, 0, -8.0)
		b.y = G.world.top(b.x, b.z) + 1.7
		await eye(t, b, x * Vector3(16.0, 1.8, -5.0), "r%db" % used.size(), 72.0, 2.0)
		await eye(t, b, x * Vector3(-30.0, 1.8, -6.0), "r%dc" % used.size(), 72.0, 1.0)
	print("СНЯТО")
