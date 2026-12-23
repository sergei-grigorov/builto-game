extends RefCounted
## Суда: плот, лодка держит воду, пробоина топит, парус тянет, повозка едет, самолёт взлетает.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	var s := _sea()
	print("    море в ", s, " глубина ", -G.world.height(s.x, s.z))
	await t.put(s + Vector3(0, 3, 0))
	await t.sec(6.0)
	G.sky.set_weather("clear", 2.0)
	# Плот из брёвен.
	for i in 6:
		G.build.add("log", Transform3D(Basis(Vector3.UP, PI * 0.5), s + Vector3(i * 0.32 - 0.8, 2.0, 0)), Vector3(4.0, 0.32, 0.32), {"nail": true}, true)
	Vehicle.launch(G.build.parts.values()[-1])
	var raft: Vehicle = G.game.vehicles.get_child(0)
	await t.put(raft.global_position + Vector3(0, 0.6, 0))
	await t.sec(7.0)
	t.ok(raft.parts.size() == 6, "плот из 6 брёвен")
	t.ok(absf(raft.global_position.y) < 0.6, "плот держится на воде: y=%.2f наклон %.2f" % [raft.global_position.y, raft.global_basis.y.y])
	t.ok(P.deck == raft, "игрок стоит на плоту")
	t.hold("paddle")
	await t.aim(raft.global_position + Vector3(0.4, 0, -1.4))
	print("    ", t.names())
	var a := raft.global_position
	for i in 6:
		await t.aim(raft.global_position + Vector3(0.2, 0, -0.9))
		await t.do("Грести")
	t.ok(raft.global_position.distance_to(a) > 0.8, "грести можно: %.1f м" % raft.global_position.distance_to(a))
	await t.shot("v_raft")
	# Лодка с парусом.
	var p := s + Vector3(9, 0.3, 0)
	var wd := Vehicle.wind_dir()
	G.folk.spawn_boat(Transform3D(Basis(Vector3.UP, atan2(-wd.x, -wd.z) + 0.5), p), 5.4, 1.9, true)
	var boat: Vehicle = G.game.vehicles.get_child(1)
	await t.sec(5.0)
	print("    столбиков ", boat._cols.size() / 5, " объём ", snappedf(boat._room, 0.01), " масса ", int(boat.mass), " y ", snappedf(boat.global_position.y, 0.01), " вода ", snappedf(boat.water, 0.001), " наклон ", snappedf(boat.global_basis.y.y, 0.01))
	t.ok(boat._room > 1.0, "корпус вмещает воздух")
	t.ok(boat.water < 0.05 and boat.global_basis.y.y > 0.9, "лодка сухая и ровная")
	boat.moored = false
	await t.shot("v_rig0")
	t.ok(boat.rig.spars.size() == 1 and boat.rig.lines.size() == 5, "у лодки рея и пять канатов: %d, %d" % [boat.rig.spars.size(), boat.rig.lines.size()])
	var yard: Build.Piece = boat.rig.spars[0]
	var roles := {}
	for q in boat.rig.lines:
		roles[q.data.role] = int(roles.get(q.data.role, 0)) + 1
	t.ok(roles.get("halyard", 0) == 1 and roles.get("brace", 0) == 2 and roles.get("shroud", 0) == 2, "фал, два браса, две ванты: %s" % roles)
	for i in 6:
		boat.rig.hoist(yard, 0.17)
	t.ok(float(yard.data.up) > 0.99, "парус поднят")
	var helm: Build.Piece = null
	for q in boat.parts:
		if q.item == "helm":
			helm = q
	boat.board(boat._world(helm)) if false else null
	var hq := Build.Piece.new()
	hq.xf = boat.global_transform * helm.xf
	hq.size = helm.size
	hq.item = "helm"
	boat.board(hq)
	await t.sec(0.6)
	P.stick = Vector2(0, -1)
	a = boat.global_position
	await t.sec(8.0)
	await t.shot("v_sail")
	print("    ", t.names())
	t.ok(boat.global_position.distance_to(a) > 6.0, "под парусом прошла %.1f м за 8 с" % boat.global_position.distance_to(a))
	t.ok(boat.global_basis.y.y > 0.75, "не перевернулась: %.2f" % boat.global_basis.y.y)
	var turn := float(yard.data.turn)
	for q in boat.rig.lines:
		if q.data.role == "brace":
			for i in 4:
				boat.rig.pull(q, 0.14)
			break
	t.ok(absf(float(yard.data.turn) - turn) > 0.4, "брас развернул рею на %.2f рад" % absf(float(yard.data.turn) - turn))
	await t.sec(1.0)
	await t.shot("v_brace")
	yard.data.turn = 0.0
	var yaw := boat.global_basis.get_euler().y
	P.stick = Vector2(1, -1)
	await t.sec(5.0)
	t.ok(absf(angle_difference(yaw, boat.global_basis.get_euler().y)) > 0.25, "руль слушается: %.2f рад" % absf(angle_difference(yaw, boat.global_basis.get_euler().y)))
	P.stick = Vector2.ZERO
	# Шторм.
	G.sky.weather = "storm"
	G.sky.rain = 1.0
	G.sky.wind = 2.2
	G.water.amp = 1.5
	await t.sec(8.0)
	await t.shot("v_storm")
	print("    шторм: наклон ", snappedf(boat.global_basis.y.y, 0.01), " вода ", snappedf(boat.water, 0.01), " из ", snappedf(boat._room, 0.01))
	G.sky.weather = "clear"
	G.water.amp = 0.2
	G.sky.wind = 0.3
	await t.sec(3.0)
	boat.water = 0.0
	# Пробоина: вышибаем доску днища.
	for q in boat.parts.duplicate():
		if q.item == "plank" and absf(q.xf.origin.y - boat.parts[0].xf.origin.y) < 0.1 and q.size.x > 3.0:
			boat._burst(q)
			break
	var t0 := Time.get_ticks_msec()
	var w1 := 0.0
	for i in 70:
		await t.sec(1.0)
		if i == 2:
			w1 = boat.water
			await t.shot("v_leak")
		if boat.sunk:
			break
	print("    вода через 3 с ", snappedf(w1, 0.02), ", всего ", snappedf(boat.water, 0.02), " из ", snappedf(boat._room, 0.02), " y ", snappedf(boat.global_position.y, 0.1), " за ", (Time.get_ticks_msec() - t0) / 1000)
	t.ok(w1 > 0.0 or boat._room < 0.3, "через пробоину пошла вода")
	t.ok(boat.global_position.y < 0.2, "лодка осела")
	await t.sec(12.0)
	t.ok(is_instance_valid(boat) and not boat.parts.is_empty(), "остов не исчез, y=%.1f" % boat.global_position.y)
	await t.shot("v_sunk")
	P.leave_vehicle()
	await _land(t)


func _land(t: Node) -> void:
	var P := G.player
	var f := _field()
	await t.put(f + Vector3(0, 1.5, 0))
	await t.sec(5.0)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].t in ["tree", "rock", "bush", "berry"]:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.sec(2.0)
	# Повозка: пол, четыре колеса, паровая машина, штурвал.
	var parts := [["plank", Vector3(0, 0, 0), Vector3(3.4, 0.10, 1.8), PI * 0.5], ["helm", Vector3(0, 0.75, -1.1), Vector3(0.5, 1.4, 0.3), 0.0], ["frame_steam", Vector3(0, 0.45, 0.8), Vector3(1.3, 0.8, 0.6), 0.0]]
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.2, 1.2]:
			parts.append(["wheel", Vector3(x * 0.98, -0.1, z), Vector3(0.94, 0.94, 0.14), PI * 0.5])
	var car := _make(parts, f + Vector3(3, 1.4, 0))
	_fuel(car, "frame_steam")
	await t.sec(2.5)
	print("    повозка y ", snappedf(car.global_position.y - G.world.top(car.global_position.x, car.global_position.z), 0.01), " наклон ", snappedf(car.global_basis.y.y, 0.01))
	_board(car, "helm")
	_clear(car.global_position, Vector3(0, 0, -20))
	P.stick = Vector2(0, -1)
	var a := car.global_position
	await t.sec(5.0)
	await t.shot("v_car")
	t.ok(car.global_position.distance_to(a) > 8.0, "повозка едет: %.1f м за 5 с, %d км/ч" % [car.global_position.distance_to(a), int(car.linear_velocity.length() * 3.6)])
	t.ok(car.global_basis.y.y > 0.7, "повозка не опрокинулась")
	P.stick = Vector2.ZERO
	P.leave_vehicle()
	# Самолёт.
	var g := f + Vector3(-6, 1.6, 0)
	await t.put(g + Vector3(0, 1, 3))
	await t.sec(1.5)
	parts = [["beam", Vector3(0, 0, 0.6), Vector3(5.6, 0.24, 0.24), PI * 0.5], ["seat", Vector3(0, 0.62, 0.0), Vector3(0.56, 1.0, 0.96), 0.0], ["frame_fuel", Vector3(0, 0.48, -1.5), Vector3(0.9, 0.72, 0.42), 0.0], ["propeller", Vector3(0, 0.45, -2.35), Vector3(1.8, 0.24, 0.2), 0.0],
		["plank", Vector3(0, 0.05, -2.2), Vector3(0.3, 0.9, 0.05), 0.0], ["wing", Vector3(0, 0.35, 3.0), Vector3(2.4, 0.12, 0.8), 0.0]]
	for s: float in [-1.0, 1.0]:
		parts.append(["wing", Vector3(s * 1.35, 0.12, -0.45), Vector3(2.0, 0.16, 1.5), 0.0])
		parts.append(["wing", Vector3(s * 3.2, 0.12, -0.45), Vector3(1.8, 0.16, 1.5), 0.0])
		parts.append(["wheel", Vector3(s * 0.75, -0.35, -0.9), Vector3(0.94, 0.94, 0.14), PI * 0.5])
	parts.append(["wheel", Vector3(0, -0.2, 2.6), Vector3(0.6, 0.6, 0.14), PI * 0.5])
	var air := _make(parts, g)
	_fuel(air, "frame_fuel")
	await t.sec(2.0)
	print("    самолёт масса ", int(air.mass), " крыло ", air._wing, " наклон ", snappedf(air.global_basis.y.y, 0.01))
	_board(air, "seat")
	_clear(air.global_position, Vector3(0, 0, -20))
	P.want_jump = true
	var top := 0.0
	var v := 0.0
	for i in 28:
		await t.sec(0.5)
		v = maxf(v, air.linear_velocity.length())
		P.stick = Vector2(0, 0.7) if air.linear_velocity.length() > 14.0 else Vector2.ZERO
		if air.lost:
			break
		_clear(air.global_position, air.linear_velocity)
		var h := air.global_position.y - maxf(0.0, G.world.top(air.global_position.x, air.global_position.z))
		if h > 14.0 and top <= 14.0:
			await t.shot("v_fly")
		top = maxf(top, h)
	print("    ", t.names())
	print("    скорость до ", snappedf(v, 0.1), " высота до ", snappedf(top, 0.1), " наклон ", snappedf(air.global_basis.y.y, 0.01))
	t.ok(top > 8.0, "самолёт взлетел")
	await t.shot("v_fly2")


## Деревья на пути самолёта убираем: проверяем полёт, а не лес.
func _clear(p: Vector3, v: Vector3) -> void:
	for i in 12:
		var q := p + v.normalized() * i * 14.0
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for it: Dictionary in G.flora.items_of(Flora.cell(q) + Vector2i(dx, dz)):
					if FloraDefs.LIST[it.k].t in ["tree", "rock"]:
						G.flora.gone[it.id] = 0
						G.flora.rebuild_at(it.p)


func _make(parts: Array, at: Vector3) -> Vehicle:
	var out := []
	for q: Array in parts:
		out.append([q[0], G.xf_arr(Transform3D(Basis(Vector3.UP, q[3]), q[1])), G.arr(q[2]), {"nail": true}, 200.0])
	Vehicle.restore({"xf": G.xf_arr(Transform3D(Basis.IDENTITY, at)), "water": 0.0, "moored": false, "sunk": false, "parts": out})
	return G.game.vehicles.get_child(-1)


func _fuel(v: Vehicle, item: String) -> void:
	for q in v.parts:
		if q.item == item:
			q.data.got = Items.get_def(item).needs.duplicate()
			q.data.fuel = 900.0


func _board(v: Vehicle, item: String) -> void:
	for q in v.parts:
		if q.item == item:
			var h := Build.Piece.new()
			h.item = item
			h.size = q.size
			h.xf = v.global_transform * q.xf
			v.board(h)


func _sea() -> Vector3:
	for r in range(4, 200):
		for i in 16:
			var a := i * TAU / 16.0
			var p := G.player.global_position + Vector3(cos(a), 0, sin(a)) * r * 16.0
			if G.world.height(p.x, p.z) < -5.0 and G.world.height(p.x + 30, p.z) < -4.0 and G.world.height(p.x, p.z - 40) < -4.0 and G.world.height(p.x, p.z - 90) < -4.0:
				return Vector3(p.x, 0, p.z)
	return Vector3.ZERO


func _field() -> Vector3:
	var best := Vector3.ZERO
	var bs := 1e9
	for i in 900:
		var a := i * 2.399
		var r := sqrt(float(i)) * 28.0
		var p := G.player.global_position + Vector3(cos(a), 0, sin(a)) * r
		var lo := 1e9
		var hi := -1e9
		for z in range(-22, 3):
			for x: float in [-6, 3]:
				var h := G.world.height(p.x + x, p.z + z * 7.0)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		if lo > 1.5 and hi - lo < bs and _empty(p):
			bs = hi - lo
			best = Vector3(p.x, G.world.height(p.x, p.z), p.z)
	print("    поле ", best, " перепад ", snappedf(bs, 0.1))
	return best


## Рядом нет деревни: на крыше самолёт не разбежится.
func _empty(p: Vector3) -> bool:
	for v: Dictionary in G.folk.around(p, 1):
		if Vector2(v.p.x - p.x, v.p.z - p.z + 60.0).length() < 150.0:
			return false
	return true
