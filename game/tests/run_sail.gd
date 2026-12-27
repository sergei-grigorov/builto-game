extends RefCounted
## Суда: плот, лодка держит воду, пробоина топит, парус тянет, повозка едет.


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
	G.folk.spawn_boat(Transform3D(Basis(Vector3.UP, atan2(-wd.x, -wd.z) + 0.5), p), "sailboat")
	var boat: Vehicle = G.game.vehicles.get_child(1)
	await t.sec(5.0)
	print("    столбиков ", boat._cols.size() / 5, " объём ", snappedf(boat._room, 0.01), " масса ", int(boat.mass), " y ", snappedf(boat.global_position.y, 0.01), " вода ", snappedf(boat.water, 0.001), " наклон ", snappedf(boat.global_basis.y.y, 0.01))
	t.ok(boat._room > 1.0, "корпус вмещает воздух")
	t.ok(boat.water < 0.05 and boat.global_basis.y.y > 0.9, "лодка сухая и ровная")
	boat.moored = false
	await t.shot("v_rig0")
	t.ok(boat.rig.spars.size() == 1 and boat.rig.lines.size() == 4, "у лодки рейковый парус и четыре каната: %d, %d" % [boat.rig.spars.size(), boat.rig.lines.size()])
	var yard: Build.Piece = boat.rig.spars[0]
	var roles := {}
	for q in boat.rig.lines:
		roles[q.data.role] = int(roles.get(q.data.role, 0)) + 1
	t.ok(roles.get("halyard", 0) == 1 and roles.get("sheet", 0) == 1 and roles.get("shroud", 0) == 2, "фал, шкот и пара вант: %s" % roles)
	for i in 6:
		boat.rig.hoist(yard, 0.17)
	t.ok(float(yard.data.up) > 0.99, "парус поднят")
	t.ok(not boat.parts.any(func(q: Build.Piece) -> bool: return q.item == "helm"), "штурвала у лодки нет")
	var fin: Build.Piece = boat.parts.filter(func(q: Build.Piece) -> bool: return q.data.get("form", "") == "rudder")[0]
	boat.board(boat.piece_at(boat.shape_owner_get_shape_index(fin.owner_id, 0)))
	await t.sec(0.6)
	P.stick = Vector2(0, -1)
	a = boat.global_position
	await t.sec(8.0)
	await t.shot("v_sail")
	print("    ", t.names())
	t.ok(boat.global_position.distance_to(a) > 6.0, "под парусом прошла %.1f м за 8 с" % boat.global_position.distance_to(a))
	t.ok(boat.global_basis.y.y > 0.75, "не перевернулась: %.2f" % boat.global_basis.y.y)
	await t.sec(1.0)
	var turn := absf(float(yard.data.get("turn", 0.0)))
	for q in boat.rig.lines:
		if q.data.role == "sheet":
			for i in 4:
				boat.rig.pull(q, 0.14)
			break
	await t.sec(1.5)
	t.ok(turn - absf(float(yard.data.get("turn", 0.0))) > 0.25, "шкот подтянул парус: был отведён на %.2f рад, стал на %.2f" % [turn, absf(float(yard.data.get("turn", 0.0)))])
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
	boat.flood(0.0)
	# Пробоина: вышибаем пояс обшивки у киля.
	for q in boat.parts.duplicate():
		if q.data.get("form", "") == "skin" and int(q.data.side) > 0 and int(q.data.row) == 1:
			boat._burst(q)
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
	# Повозка: пол, четыре колеса, две лошади.
	var parts := [["plank", Vector3(0, 0, 0), Vector3(3.4, 0.10, 1.8), PI * 0.5], ["helm", Vector3(0, 0.75, -1.1), Vector3(0.5, 1.4, 0.3), 0.0]]
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.2, 1.2]:
			parts.append(["wheel", Vector3(x * 0.98, -0.1, z), Vector3(0.94, 0.94, 0.14), PI * 0.5])
	var car := _make(parts, f + Vector3(3, 1.4, 0))
	await t.sec(2.5)
	print("    повозка y ", snappedf(car.global_position.y - G.world.top(car.global_position.x, car.global_position.z), 0.01), " наклон ", snappedf(car.global_basis.y.y, 0.01))
	var pair: Array[Creature] = []
	for i in 2:
		var h := Creature.new()
		pair.append(h)
		h.setup("horse")
		h.tame = true
		G.fauna.add_child(h)
		h.global_position = car.global_position + Vector3(i * 2.0 - 1.0, 0.3, -5.0)
	t.hold("rope", 9)
	await t.put(car.global_position + Vector3(2.4, 0.3, 0))
	await t.aim(car.global_position)
	for i in 2:
		for h in pair:
			if not h in car.team:
				h.global_position = car.global_position + Vector3(pair.find(h) * 2.0 - 1.0, 0.3, -3.6)  # свободная лошадь за это время могла уйти щипать траву
		await t.aim(car.global_position)
		var nm: String = t.names()
		print("    ", nm)
		for n: String in nm.split(", "):
			if n.begins_with("Запрячь"):
				await t.do(n)
				break
	t.ok(car.team.size() == 2, "лошадей в упряжке: %d" % car.team.size())
	_board(car, "helm")
	_clear(car.global_position, Vector3(0, 0, -20))
	P.stick = Vector2(0, -1)
	var a := car.global_position
	for i in 10:
		await t.sec(0.5)
		print("      %.1f с: прошла %.1f м, ход %.1f, тяга %.1f, сила %.0f, масса %.0f, лошадей %d, стоит %s, на приколе %s, земля готова %s, y над землёй %.2f, наклон %.2f, упёрлась %s" % [(i + 1) * 0.5, car.global_position.distance_to(a), car.linear_velocity.length(), car.throttle, car._power(), car.mass, car.team.size(), car.freeze, car.moored, G.terrain.loaded(car.global_position), car.global_position.y - G.world.top(car.global_position.x, car.global_position.z), car.global_basis.y.y, car.get_colliding_bodies().map(func(o: Node) -> String: return "%s/%s" % [o.name, o.get_parent().name])])
	await t.shot("v_car")
	t.ok(car.global_position.distance_to(a) > 8.0, "повозка едет: %.1f м за 5 с, %d км/ч" % [car.global_position.distance_to(a), int(car.linear_velocity.length() * 3.6)])
	t.ok(car.global_basis.y.y > 0.7, "повозка не опрокинулась")
	P.stick = Vector2.ZERO
	P.leave_vehicle()


## Деревья на пути повозки убираем: проверяем езду, а не лес.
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


## Рядом нет деревни: по крышам не разъездишься.
func _empty(p: Vector3) -> bool:
	for v: Dictionary in G.folk.around(p, 1):
		if Vector2(v.p.x - p.x, v.p.z - p.z + 60.0).length() < 150.0:
			return false
	return true
