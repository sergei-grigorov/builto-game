extends RefCounted
## Обход заложенного судна и прочего у берега: житель (v) и человек отряда (m) заранее идут кругом с ближней стороны, работу у
## борта делают снаружи (g), изнутри выбираются (i), шалаш, шлюпку и плот на берегу обходят (h), у воды - посуху (w), цена расчёта (c).

var P: Player
var o: Vector3
var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.42
	P = G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "vmgihwc"
	o = await Y._flat(t)
	# Место под тридцатиметровый киль: без деревьев и камней.
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if (it.p as Vector3).distance_to(o) < 34.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.stand(o + Vector3(0, 0.5, 0))
	for c: String in only:
		_wipe()
		G.sky.time = floorf(G.sky.time) + 0.42
		await t.stand(o + Vector3(0, 0.5, 0))
		await t.sec(0.3)
		await call("_" + c, t)


func _wipe() -> void:
	G.build.lifting = true
	for id in G.build.structure.near(o, 60.0):
		if G.build.parts.has(id):
			G.build.remove(id)
	G.build.lifting = false
	for n: Node in G.game.vehicles.get_children():
		if (n as Node3D).global_position.distance_to(o) < 60.0:
			(n as Vehicle).lost = true
			n.queue_free()
	for q in G.folk.people.duplicate():
		if is_instance_valid(q) and q.guest and q.brain == null:
			G.folk.people.erase(q)
			q.queue_free()


## Остов длиной l под углом yaw: киль и шпангоуты, как их ставит отряд.
func _ship(l: float, yaw: float, ribs := 99, c := o) -> Build.Piece:
	var q := Yard._plan_keel({"id": "keel", "n": 1, "l": l}, {"position": c, "normal": Vector3.UP}, null, yaw)
	G.build.add("keel", q.xf, q.size, q.data, true)
	var s := Squad.new()
	s.depot = c
	for i in ribs:
		var p := s.next_part(s.ship(), "ribs")
		if p.is_empty():
			break
		G.build.add(p.item, p.xf, p.size, p.data, true)
		Yard.placed(p.item, p.data, s.ship().keel)
	return s.ship().keel


func _man(at: Vector3) -> Person:
	var v: Dictionary = G.folk.around(o, 3)[0]
	var b := Brain.new()
	var q := Brain.spawn(v, 900 + G.rng.randi() % 90, "farmer", at, b, true)
	q.brain = null
	q.global_position = at + Vector3(0, 0.2, 0)
	return q


## Идёт из a в b. Отдаёт [секунд, прошёл метров, сколько кадров стоял внутри следа, выше всего над землёй, дошёл ли].
func _go(t: Node, q: Person, a: Vector3, b: Vector3, keel: Build.Piece, limit := 45.0, near := 1.6) -> Array:
	q.global_position = a + Vector3(0, 0.15, 0)
	q.velocity = Vector3.ZERO
	q._path.clear()
	q._path_v = 0
	q._block.clear()
	q._yaw = atan2(a.x - b.x, a.z - b.z)
	var out := [0.0, 0.0, 0, 0.0, false]
	var was := q.global_position
	var fr := Engine.get_physics_frames()
	var per := 1.0 / Engine.physics_ticks_per_second
	while out[0] < limit:
		if q.brain == null:
			q._goal = b
			q.state = "walk"
			q._t = 200.0
			q._meet = 1000.0
		# Меряем дорогу, а не оборону: от зверя житель отбивается и бежит, куда глаза глядят.
		for b_: Creature in G.fauna.list.filter(func(e: Creature) -> bool: return Defend.wild(e)):
			G.fauna.list.erase(b_)
			b_.queue_free()
		await t.get_tree().physics_frame
		if OS.has_environment("TRACE") and (Engine.get_physics_frames() - fr) % 90 == 0:
			print("      > %.1f с %s шаг %s дел %d, цель %.1f м, говорит %.1f, поход %s, скорость %.1f" % [(Engine.get_physics_frames() - fr) * per, q.global_position.snappedf(0.1), q.state, q._steps.size(), G.flat(q.global_position - b).length(), q._talk, (q.brain as Mate).trip != null if q.brain is Mate else false, q.velocity.length()])
		out[0] = (Engine.get_physics_frames() - fr) * per
		out[1] += G.flat(q.global_position - was).length()
		was = q.global_position
		if keel and Route.gap(Detour.ship(keel), was) < -0.35:
			out[2] += 1
		out[3] = maxf(out[3], was.y - G.world.top(was.x, was.z))
		if G.flat(was - b).length() < near:
			out[4] = true
			break
	return out


func _way(a: Vector3, b: Vector3) -> float:
	var way := 0.0
	var p := a
	for e in Route.around(a, b, Detour.near(a, b)):
		way += G.flat(e - p).length()
		p = e
	return way


## Житель: от борта к борту, вдоль и наискось, суда от 7 до 30 метров под разными углами.
func _v(t: Node) -> void:
	for e: Array in [[7.0, 0.0], [14.0, 0.7], [30.0, 0.35]]:
		_wipe()
		var k := _ship(e[0], e[1])
		await t.sec(0.5)
		var r := Detour.ship(k)
		var xf: Transform3D = r[3]
		var hx := float(r[1])
		var hz := float(r[2])
		print("    киль %.0f м: след %.1f на %.1f" % [e[0], hx * 2.0, hz * 2.0])
		t.ok(hx * 2.0 > float(e[0]) - 0.5 and hx * 2.0 < float(e[0]) + 3.0 and hz > 0.5 and hz < 6.0, "след по размеру судна")
		var q := _man(o + Vector3(0, 0, 9))
		for w: Array in [[Vector3(0.1, 0, hz + 3.0), Vector3(0.2, 0, -hz - 3.0), "борт в борт"], [Vector3(hx * 0.6, 0, -hz - 1.0), Vector3(hx * 0.5, 0, hz + 1.2), "от самого борта"], [Vector3(-hx - 3.0, 0, 0.3), Vector3(hx * 0.3, 0, hz + 0.9), "от кормы к борту"]]:
			var a: Vector3 = xf * (w[0] as Vector3)
			var b: Vector3 = xf * (w[1] as Vector3)
			a.y = G.world.top(a.x, a.z)
			b.y = G.world.top(b.x, b.z)
			var best := _way(a, b)
			var g := await _go(t, q, a, b, k)
			t.ok(g[4] and g[0] < best / 1.45 * 1.25 + 3.0, "%s: прямо %.1f м, кругом %.1f, прошёл %.1f за %.1f с" % [w[2], G.flat(a - b).length(), best, g[1], g[0]])
			t.ok(g[2] == 0 and g[3] < 0.45, "не лез на киль и внутрь: кадров внутри %d, выше земли %.2f м" % [g[2], g[3]])


## Человек отряда: у него свой разум, но судно он тоже обходит, и когда идёт за игроком.
func _m(t: Node) -> void:
	var k := _ship(16.0, 0.4)
	await t.sec(0.5)
	var r := Detour.ship(k)
	var xf: Transform3D = r[3]
	var s := G.folk.squad
	s.mates.clear()
	var v: Dictionary = G.folk.around(o, 3)[0]
	var a: Vector3 = xf * Vector3(-2.0, 0, float(r[2]) + 3.0)
	var b: Vector3 = xf * Vector3(-1.0, 0, -float(r[2]) - 3.0)
	a.y = G.world.top(a.x, a.z)
	b.y = G.world.top(b.x, b.z)
	var m := {"village": v.id, "index": 40, "name": "Мирон", "trade": "hunt", "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(a), "post": G.arr(b), "since": G.sky.time, "near": G.sky.time}
	G.folk.report._drop()
	G.folk.report._calm = 1000.0  # запас пуст, и он сперва пошёл бы с этим к игроку: доклады проверяет run_report
	s.mates.append(m)
	await t.sec(1.5)
	var q := s.person(m)
	var best := _way(a, b)
	var g := await _go(t, q, a, b, k)
	print("    прошёл %.1f м, дошёл %s, дело %s, внутри %d" % [g[1], g[4], m.job, g[2]])
	t.ok(g[4] and g[0] < best / 1.8 * 1.25 + 3.0 and g[2] == 0, "«Жди там» через судно: прямо %.1f м, кругом %.1f, дошёл за %.1f с" % [G.flat(a - b).length(), best, g[0]])
	# Идёт за игроком.
	m.job = "follow"
	await t.put(a + Vector3(0, 0.5, 0))
	P.set_physics_process(false)
	g = await _go(t, q, b, a, k, 45.0, 4.2)
	P.set_physics_process(true)
	t.ok(g[4] and g[2] == 0, "за игроком - тоже кругом: %.1f с" % g[0])
	s.mates.clear()


## Работа посреди корпуса: человек встаёт у борта снаружи, а если дело у другого борта - обходит.
func _g(t: Node) -> void:
	var k := _ship(12.0, 0.2)
	await t.sec(0.5)
	var r := Detour.ship(k)
	var xf: Transform3D = r[3]
	var q := _man(xf * Vector3(0, 0, 6.0))
	q.global_position = xf * Vector3(1.0, 0.3, float(r[2]) + 3.0)
	var done := [false]
	q.brain = Doer.new()
	q._steps = [{"go": xf * Vector3(0.5, 0, -0.1), "r": 1.4, "do": "build", "t": 0.6, "face": xf * Vector3(0.5, 0.5, 0), "carry": "", "late": true, "fn": func() -> void: done[0] = true}]
	q._on = false
	q._left = 0.0
	var inside := [0]
	await t.till(func() -> bool:
		if Route.gap(r, q.global_position) < -0.1:
			inside[0] += 1
		return done[0], 25.0)
	t.ok(done[0] and inside[0] == 0, "киль тешут снаружи: %.2f м от борта" % Route.gap(r, q.global_position))


## Оказался между шпангоутами: выходит сам.
func _i(t: Node) -> void:
	for full: bool in [false, true]:
		_wipe()
		var k := _ship(12.0, 0.0)
		if full:
			Y._fill(k, true)
		await t.sec(0.6)
		var r := Detour.ship(k)
		var xf: Transform3D = r[3]
		var b: Vector3 = xf * Vector3(1.0, 0, float(r[2]) + 5.0)
		b.y = G.world.top(b.x, b.z)
		var q := _man(xf * Vector3(0, 0, 9.0))
		var g := await _go(t, q, xf * Vector3(0.6, 0.1, -float(r[2]) * 0.45), b, null, 25.0)
		t.ok(g[4], "%s: выбрался и дошёл за %.1f с" % ["из обшитого корпуса" if full else "из-под шпангоутов", g[0]])


## Шалаш, шлюпка и плот на берегу.
func _h(t: Node) -> void:
	Trek.shelter(Transform3D(Basis(Vector3.UP, 0.5), o), {"tent": 1, "nail": true})
	var q := _man(o + Vector3(0, 0, 9))
	await t.sec(1.0)
	var a := t.ground(o.x, o.z + 5.0) as Vector3
	var b := t.ground(o.x + 0.3, o.z - 5.0) as Vector3
	var best := _way(a, b)
	var g := await _go(t, q, a, b, null)
	t.ok(best > 10.3 and g[4] and g[0] < best / 1.45 * 1.25 + 3.0, "шалаш: прямо 10 м, кругом %.1f, за %.1f с" % [best, g[0]])
	_wipe()
	await t.sec(0.4)
	var d := Shipwright.spawn("dinghy", Transform3D(Basis(Vector3.UP, 1.4), o + Vector3(0, 0.6, 0)))
	d.moored = true
	await t.sec(2.5)
	best = _way(a, b)
	q = _man(a)
	g = await _go(t, q, a, b, null)
	t.ok(best > 10.3 and g[4] and g[0] < best / 1.45 * 1.25 + 3.0, "шлюпка на берегу: кругом %.1f, за %.1f с" % [best, g[0]])
	_wipe()
	await t.sec(0.4)
	# Изгородь игрока: восемь кольев с жердями в ряд.
	for i in 8:
		G.build.add("log", Transform3D(Basis(Vector3.BACK, PI * 0.5), o + Vector3(i - 3.5, 0.5, 0)), Vector3(1.4, 0.2, 0.2), {"nail": true}, true)
		if i < 7:
			G.build.add("stick", Transform3D(Basis.IDENTITY, o + Vector3(i - 3.0, 0.9, 0)), Vector3(1.1, 0.08, 0.08), {"nail": true}, true)
	await t.sec(1.5)
	best = _way(a, b)
	q = _man(a)
	g = await _go(t, q, a, b, null)
	t.ok(best > 11.0 and g[4] and g[0] < best / 1.45 * 1.25 + 3.0, "изгородь: кругом %.1f, за %.1f с" % [best, g[0]])


## Судно одним бортом у воды: обходят со стороны суши.
func _w(t: Node) -> void:
	var bank := Vector3.INF
	var sea := Vector3.ZERO
	for i in 900:
		var p := o + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 7.0
		if G.world.water_level(p.x, p.z) > -900.0:
			continue
		for k in 8:
			var d := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
			var side := d.cross(Vector3.UP)
			var ok := true
			for x: float in [-7.0, 0.0, 7.0]:
				var w := p + d * 6.0 + side * x
				var l := p - d * 5.0 + side * x
				var u := p + side * x
				ok = ok and G.world.water_level(w.x, w.z) - G.world.height(w.x, w.z) > 0.7 and G.world.water_level(l.x, l.z) < -900.0 and absf(G.world.height(u.x, u.z) - G.world.height(p.x, p.z)) < 0.6 and absf(G.world.height(l.x, l.z) - G.world.height(p.x, p.z)) < 1.4
			if ok:
				bank = p
				sea = d
				break
		if bank != Vector3.INF:
			break
	t.ok(bank != Vector3.INF, "берег нашёлся")
	if bank == Vector3.INF:
		return
	await t.stand(t.ground(bank.x, bank.z) + Vector3(0, 1.0, 0))
	await t.sec(2.0)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if (it.p as Vector3).distance_to(bank) < 16.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	var c: Vector3 = t.ground(bank.x, bank.z)
	var k := _ship(11.0, atan2(-sea.x, -sea.z), 99, c)
	await t.sec(0.6)
	var r := Detour.ship(k)
	var xf: Transform3D = r[3]
	# С борта на борт: кругом посуху, а не вброд у другого конца.
	var a: Vector3 = xf * Vector3(0, 0, -float(r[2]) - 2.0)
	var b: Vector3 = xf * Vector3(0, 0, float(r[2]) + 2.0)
	# Берег не прямой: концы дороги берём посуху.
	for i in 24:
		if G.world.water_level(a.x, a.z) > -900.0:
			a -= sea * 0.5
		if G.world.water_level(b.x, b.z) > -900.0:
			b -= sea * 0.5
	a.y = G.world.top(a.x, a.z)
	b.y = G.world.top(b.x, b.z)
	var q := _man(a)
	var wet := [0.0]
	var way := Route.around(a, b, Detour.near(a, b))
	for p in way:
		wet[0] = maxf(wet[0], G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z))
	var long := _way(a, b)
	var g := await _go(t, q, a, b, k, maxf(45.0, long / 1.1 + 12.0))
	if not g[4]:
		var at := q.global_position
		print("    стоит ", xf.affine_inverse() * at, " цель ", xf.affine_inverse() * b, " след ", r[1], " ", r[2], " до следа ", Route.gap(r, at), " цель до следа ", Route.gap(r, b), " вода ", G.world.water_level(at.x, at.z) - G.world.top(at.x, at.z), " игрок ", xf.affine_inverse() * G.player.global_position, " путь ", Array(q._path).map(func(p: Vector3) -> Vector3: return xf.affine_inverse() * p), " брод ", q._bank.size(), " ", q.state, " ", Detour.near(at, b).map(func(e: Array) -> Array: return [e[1], e[2], e[5], snappedf(Route.gap(e, b), 0.01)]))
	t.ok(g[4] and wet[0] < 0.6 and float(g[1]) < long * 1.5 + 4.0, "вдоль воды: за %.1f с, прошёл %.1f м из %.1f, глубже всего на пути %.2f м, осталось %.1f м" % [g[0], g[1], long, maxf(0.0, wet[0]), G.flat(q.global_position - b).length()])


## Сколько стоит: сотня путей у судна, лагеря и большой постройки.
func _c(t: Node) -> void:
	_ship(20.0, 0.4)
	for i in 5:
		Trek.shelter(Transform3D(Basis(Vector3.UP, i), o + Vector3(cos(i * 1.2), 0, sin(i * 1.2)) * 14.0), {"tent": 1})
	for i in 240:
		G.build.add("log", Transform3D(Basis.IDENTITY, o + Vector3(18 + (i % 5) * 1.4, 0.5 + (i / 60) * 0.3, (i / 5 % 12) * 0.9 - 5.0)), Vector3(1.3, 0.3, 0.3), {"nail": true}, true)
	var t0 := Time.get_ticks_usec()
	for i in 6:
		Detour.near(o + Vector3(0, 0.5, 8), o - Vector3(0, 0, 8))
	var cold := (Time.get_ticks_usec() - t0) / 1000.0
	for i in 40:
		await t.sec(0.05)
		Detour.near(o + Vector3(0, 0.5, 8), o - Vector3(0, 0, 8))
	t0 = Time.get_ticks_usec()
	var n := 0
	for i in 100:
		var a := o + Vector3(cos(i * 0.7), 0, sin(i * 0.7)) * 9.0 + Vector3(0, 0.3, 0)
		var all := Detour.near(a, o * 2.0 - a)
		n = maxi(n, all.size())
		Route.around(a, o * 2.0 - a, all)
	var ms := (Time.get_ticks_usec() - t0) / 100000.0
	print("    первый счёт участков %.1f мс, путь %.2f мс, следов до %d" % [cold, ms, n])
	t.ok(ms < 4.0, "дорога считается быстро: %.2f мс раз в четыре секунды" % ms)


## Делает то, что записано в шагах, и ничего больше.
class Doer extends Brain:
	func drive(q: Person, dt: float) -> Array:
		if q._steps.is_empty():
			return [Vector3.ZERO, 0.0]
		var d := q._follow(dt)
		return [d, 1.6 if d != Vector3.ZERO else 0.0]
