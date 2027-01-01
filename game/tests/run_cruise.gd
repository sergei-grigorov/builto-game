extends RefCounted
## «Не задавать каждый раз "грести куда смотрю", а сказать "вниз по течению"» (Сергей 01.01). Здесь исполнение и экран, а куда идти,
## подсказывает свой простой расчёт: точки по открытой глубокой воде. Буквы: b - шлюпка с тремя гребцами проходит три куска подряд и в
## конце стоит на якоре, e - то же с плотом на буксире и второй шлюпкой следом, s - судно с рулевым, c - отмена каждым из способов,
## k - перегородили путь: обходят, а негде - встают, u - кнопки на экране, w - запись и загрузка, r - шлюпка по настоящей
## реке и морю, расчёт Course.leg, t - то же судно, g - бриг.
const A := preload("res://tests/run_asked.gd")

var T: Node
var P: Player
var by: RefCounted
var coast: Array
var calls: Array = []  # о чём спрашивали расчёт: [память хода, откуда]


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	_calm()
	await t.till(func() -> bool: return P._landing == 0.0, 20.0)
	by = A.new()
	coast = by._coast(t, P)
	if coast.is_empty():
		t.ok(false, "берега с глубиной рядом нет: проверять негде")
		return
	var a := OS.get_cmdline_user_args()
	for c: String in a[3] if a.size() > 3 else "besckuwrtg":
		print("--- ", c)
		await call("_" + c)
	Cruise.maker = Course.leg


func _calm() -> void:
	G.opt.tips = false
	P.spared = true
	G.sky.set_weather("clear", 60.0)
	G.sky.wind = 0.4
	G.sky.time = floorf(G.sky.time) + 0.40


# --- свой расчёт


## Дорога по глубокой воде: n кусков по две точки, от from в сторону out, чуть змейкой. Пусто - столько воды здесь нет.
func _legs(from: Vector3, out: Vector3, n: int, step: float, need: float) -> Array:
	var legs := []
	var p := from
	for k in n:
		var leg := []
		for j in 2:
			var best := Vector3.INF
			for a: float in [0.35, -0.35, 0.0, 0.7, -0.7, 1.1, -1.1]:
				var d := out.rotated(Vector3.UP, a * (1.0 if (k * 2 + j) % 2 == 0 else -1.0))
				var q := p + d * step
				if best == Vector3.INF and range(1, 9).all(func(i: int) -> bool:
						var o := p.lerp(q, i / 8.0)
						return Seaway.depth(o) > need and Seaway.depth(o + d.cross(Vector3.UP) * 4.0) > need and Seaway.depth(o - d.cross(Vector3.UP) * 4.0) > need):
					best = q
			if best == Vector3.INF:
				return []
			best.y = G.world.water_level(best.x, best.z)
			leg.append(best)
			p = best
		legs.append(leg)
	return legs


## Направление, где такая дорога есть: сперва это, потом остальные.
func _open(from: Vector3, out: Vector3, n: int, step: float, need: float) -> Array:
	for i in 16:
		var l := _legs(from, out.rotated(Vector3.UP, (i + 1) / 2 * TAU / 16.0 * (1.0 if i % 2 else -1.0)), n, step, need)
		if not l.is_empty():
			return l
	return []


## Отдавать эти куски по порядку, какой по счёту - в памяти хода. Последний кончается словом end.
func _serve(legs: Array, end: String, id := "") -> void:
	calls = []
	var log := calls
	Cruise.maker = func(from: Vector3, what: Dictionary, _need: float, _wide: float) -> Dictionary:
		var n := int((what.keep as Dictionary).get("n", 0))
		log.append([n, from])
		if n >= legs.size():
			return {"way": [], "end": "", "id": "", "keep": what.keep}
		var last := n == legs.size() - 1
		return {"way": (legs[n] as Array).duplicate(), "end": end if last else "", "id": id if last else "", "keep": {"n": n + 1}}


# --- шлюпка


func _crew(n: int) -> Squad:
	var s: Squad = await by._crew(T, (coast[0] as Vector3) - (coast[2] as Vector3) * 3.0, n)
	s.rowers = Rowers.new(s)
	s.convoy.clear()
	return s


func _away(list: Array) -> void:
	P.leave_vehicle()
	for o: Variant in list:
		if is_instance_valid(o):
			o.lost = true
			o.queue_free()
	await T.sec(0.6)


## Шлюпка на воде и трое в ней.
func _manned(n := 3) -> Array:
	P.set_physics_process(true)
	await T.put((coast[0] as Vector3) + Vector3(0, 0.4, 0) - (coast[2] as Vector3) * 2.0)
	await T.sec(5.0)
	var v: Vehicle = by._spawn_boat(coast[1], coast[2])
	await T.sec(2.0)
	var s: Squad = await _crew(n)
	s.rowers.v = v
	print("    ", s.rowers.embark(s.mates.duplicate()))
	await _seated(s.rowers, n)
	return [s, s.rowers, v]


func _seated(r: Rowers, n: int) -> bool:
	return await T.till(func() -> bool: return r.men.size() >= n and r._in.all(func(b: bool) -> bool: return b), 70.0)


## Игрок держится рядом и не мешает.
func _beside(v: Vehicle) -> void:
	P.set_physics_process(false)
	P.global_position = v.global_position + Vector3(0, 9, 12)
	P._seen_at = Vector3.INF


## Насколько далеко от своих мест те, кто сидит.
func _apart(s: Squad, r: Rowers) -> float:
	var far := 0.0
	for i in r.men.size():
		var q := s.person(r.men[i])
		far = maxf(far, (q.global_position - (r._place[r._sit[i]].on as Vehicle).global_transform * (r._place[r._sit[i]].at as Vector3)).length() if q else 99.0)
	return far


## Идти, пока не встанут: {t, low - самый малый ход посреди пути, moors - сколько раз вставали на якорь, joins - рядом с какими
## стыками кусков прошли и с каким ходом}.
func _watch(c: Cruise, legs: Array, limit: float) -> Dictionary:
	var v := c.hull()
	var out := {"t": 0.0, "low": INF, "moors": 0, "most": 0.0}
	var joins := legs.slice(0, -1).map(func(l: Array) -> Vector3: return l[-1])
	var at := joins.map(func(_p: Vector3) -> Array: return [INF, 0.0])
	var end: Vector3 = legs[-1][-1]
	var from := Time.get_ticks_msec()
	var run_ := 0.0
	while c.on() and Time.get_ticks_msec() - from < limit * 1000.0:
		await T.sec(0.2)
		_beside(v)
		G.sky.time = floorf(G.sky.time) + 0.40
		var k := G.flat(v.linear_velocity).length()
		out.most = maxf(out.most, k)
		if k > 0.9:
			run_ += 0.2
		if run_ > 1.0 and c.on() and G.flat(end - v.global_position).length() > maxf(14.0, v._len * 1.5):
			out.low = minf(out.low, k)
			out.moors += int(v.moored)
		for i in joins.size():
			var d := G.flat((joins[i] as Vector3) - v.global_position).length()
			if d < float(at[i][0]):
				at[i] = [d, k]
	out.t = (Time.get_ticks_msec() - from) * 0.001
	out.joins = at
	return out


func _b() -> void:
	var a: Array = await _manned()
	var s: Squad = a[0]
	var r: Rowers = a[1]
	var v: Vehicle = a[2]
	var legs := _open(v.global_position, coast[2], 3, 16.0, 1.3)
	T.ok(legs.size() == 3, "дорога в три куска: %s" % str(legs.map(func(l: Array) -> Vector3: return (l[-1] as Vector3).snappedf(1.0))))
	_serve(legs, "sea")
	_beside(v)
	var said := r.cruise.order("down")
	T.ok(said == "Есть! Идём вниз по течению" and r.cruise.on(), "ответ: %s" % said)
	var from := v.global_position
	var w: Dictionary = await _watch(r.cruise, legs, 200.0)
	var end: Vector3 = legs[-1][-1]
	print("    дошли за %.0f с, прошли %.0f м, ход до %.1f, у стыков %s, спрашивали %s" % [w.t, G.flat(v.global_position - from).length(), w.most, w.joins, calls.map(func(q: Array) -> int: return q[0])])
	T.ok(calls.size() == 3 and range(3).all(func(i: int) -> bool: return int(calls[i][0]) == i), "расчёт спросили трижды, каждый раз со своей памятью")
	T.ok((w.joins as Array).all(func(q: Array) -> bool: return float(q[0]) < 6.0 and float(q[1]) > 0.6), "оба стыка прошли, не сбавляя: до них %.1f и %.1f м, ход %.1f и %.1f м/с" % [w.joins[0][0], w.joins[1][0], w.joins[0][1], w.joins[1][1]])
	T.ok(float(w.low) > 0.4 and int(w.moors) == 0, "по дороге не вставали: самый малый ход %.1f м/с" % w.low)
	T.ok(not r.cruise.on() and v.moored and G.flat(v.global_position - end).length() < 6.0, "в конце на якоре, до места рейда %.1f м" % G.flat(v.global_position - end).length())
	T.ok(str(G.told.slice(-3)).contains("вышли в море"), "сказали, чем кончилось: %s" % str(G.told.slice(-1)))
	await T.sec(2.0)
	_beside(v)
	await T.sec(3.0)
	T.ok(r.men.size() == 3 and _apart(s, r) < 0.4 and s.mates.all(func(m: Dictionary) -> bool: return m.job == "cutter"), "трое сидят на местах и ждут: %d, до мест %.2f м" % [r.men.size(), _apart(s, r)])
	T.ok(G.flat(v.global_position - end).length() < 7.0 and G.flat(v.linear_velocity).length() < 0.3, "и стоят: ход %.2f м/с" % G.flat(v.linear_velocity).length())
	# Новый приказ снимает с якоря.
	r.row_to(from)
	await T.till(func() -> bool: return not v.moored and G.flat(v.linear_velocity).length() > 0.5, 20.0)
	T.ok(not v.moored and G.flat(v.linear_velocity).length() > 0.5, "велено грести дальше - снялись: ход %.1f" % G.flat(v.linear_velocity).length())
	r.drop()
	await _away([v])


func _e() -> void:
	var a: Array = await _manned()
	var s: Squad = a[0]
	var r: Rowers = a[1]
	var v: Vehicle = a[2]
	var out: Vector3 = coast[2]
	var legs := _open(v.global_position, out, 3, 16.0, 1.3)
	var logs := []
	for i in 6:
		logs.append({"id": "log", "n": 1, "l": 4.2})
	var raft := Rafting.launch(logs, Transform3D(Basis(Vector3.UP, v.global_rotation.y), v.global_position + out * 6.5 + Vector3(0, 0.1, 0)))
	r.raft = raft
	# Вторая шлюпка сзади, в ней один гребец из троих.
	var two: Vehicle = by._spawn_boat(v.global_position + out.cross(Vector3.UP) * 7.0 + out * 1.5, out)
	await T.sec(2.0)
	var m: Dictionary = r.men[2]
	r._leave(2)
	var e := s.another()
	e.v = two
	e.embark([m])
	await _seated(e, 1)
	T.ok(r.men.size() == 2 and e.men.size() == 1, "в первой %d, во второй %d, плот на верёвке" % [r.men.size(), e.men.size()])
	_serve(legs, "land")
	_beside(v)
	r.cruise.order("land")
	var was := [raft.global_position, two.global_position]
	var w: Dictionary = await _watch(r.cruise, legs, 280.0)
	T.ok(not r.cruise.on() and v.moored and w.moors == 0, "первая дошла за %.0f с и стоит" % w.t)
	await T.till(func() -> bool:
		_beside(v)
		return G.flat(two.global_position - v.global_position).length() < 22.0, 60.0)
	T.ok(G.flat(raft.global_position - v.global_position).length() < 12.0 and G.flat(raft.global_position - was[0]).length() > 30.0, "плот пришёл следом: до него %.1f м, прошёл %.0f" % [G.flat(raft.global_position - v.global_position).length(), G.flat(raft.global_position - was[0]).length()])
	T.ok(G.flat(two.global_position - v.global_position).length() < 22.0 and G.flat(two.global_position - was[1]).length() > 30.0, "вторая тоже: до неё %.1f м, прошла %.0f" % [G.flat(two.global_position - v.global_position).length(), G.flat(two.global_position - was[1]).length()])
	e.drop()
	r.drop()
	s.convoy.clear()
	await _away([v, two, raft])


# --- судно


func _ship(kind := "sloop", hands := 5) -> Array:
	var sea: Vector3 = load("res://tests/run_yard.gd").new()._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 12, 20)
	P._seen_at = Vector3.INF
	await T.sec(4.0)
	var d := Vehicle.wind_dir()
	var v := Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), sea + Vector3(0, -0.4, 0)))
	await load("res://tests/run_ships.gd").ready(T, v)
	v.moored = true
	await T.sec(3.0)
	var s := G.folk.crew
	s.cruise.drop()
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.vessel = v
	s._vessel_at = v.global_position
	s.ashore = false
	s.go = false
	load("res://tests/run_orders.gd").new()._hire(s, G.folk.around(P.global_position, 14)[0], hands)
	for i in s.mates.size():
		s.set_role(s.mates[i], ["helm", "sail", "sail", "cook", "carp", "look"][i], v)
	Hold.stow(v, "bread", 40)
	await T.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), 20.0)
	await T.sec(2.0)
	return [s, v]


func _s() -> void:
	var a: Array = await _ship()
	var s: Squad = a[0]
	var v: Vehicle = a[1]
	var c := s.cruise
	var legs := _open(v.global_position, Vehicle.wind_dir(), 3, 38.0, 3.5)
	T.ok(legs.size() == 3, "дорога судну в три куска, всего %.0f м" % Voyage._long(v.global_position, legs[0] + legs[1] + legs[2]))
	_serve(legs, "land")
	var said := c.order("way", -PI * 0.5)
	T.ok(said == "Есть! Идём на восток" and c.on(), "ответ: %s" % said)
	Engine.time_scale = 2.0
	var w: Dictionary = await _watch(c, legs, 260.0)
	Engine.time_scale = 1.0
	var end: Vector3 = legs[-1][-1]
	print("    шли %.0f с, ход до %.1f, у стыков %s, спрашивали %s" % [w.t, w.most, w.joins, calls.map(func(q: Array) -> int: return q[0])])
	T.ok(calls.size() == 3, "расчёт спросили трижды: %d" % calls.size())
	T.ok((w.joins as Array).all(func(q: Array) -> bool: return float(q[0]) < 14.0 and float(q[1]) > 0.8) and int(w.moors) == 0, "между кусками якоря не бросали: у стыков ход %.1f и %.1f м/с, самый малый %.1f" % [w.joins[0][1], w.joins[1][1], w.low])
	T.ok(not c.on() and v.moored and not s.go and G.flat(v.global_position - end).length() < maxf(12.0, v._len), "в конце на рейде: до места %.1f м, якорь %s" % [G.flat(v.global_position - end).length(), v.moored])
	T.ok(str(G.told.slice(-1)).contains("пришли к земле"), "сказали: %s" % str(G.told.slice(-1)))
	# Рулевого нет - внятный отказ, на берегу - тоже.
	var m: Dictionary = s.mates[0]
	m.role = "sail"
	said = c.order("land")
	T.ok(said.begins_with("Нужен рулевой") and not c.on(), "без рулевого: %s" % said)
	m.role = "helm"
	s.ashore = true
	said = c.order("land")
	s.ashore = false
	T.ok(said == "Сначала все на борт" and not c.on(), "команда на берегу: %s" % said)
	# Дороги нет - говорят об этом, а с якоря не снимаются.
	_serve([], "")
	c.order("port")
	await T.till(func() -> bool: return not c.on(), 10.0)
	T.ok(not c.on() and v.moored and not s.go and str(G.told.slice(-1)).contains("порта"), "порта не знают: %s, якорь на месте" % str(G.told.slice(-1)))
	await _pay(s, v)


func _pay(s: Squad, v: Vehicle) -> void:
	s.cruise.drop()
	s.go = false
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.vessel = null
	s._vessel_at = Vector3.INF
	await _away([v])


# --- отмена


func _c() -> void:
	var a: Array = await _manned()
	var s: Squad = a[0]
	var r: Rowers = a[1]
	var v: Vehicle = a[2]
	var legs := _open(v.global_position, coast[2], 3, 30.0, 1.3)
	var far: Vector3 = legs[0][0]
	# Игрок сидит в самой шлюпке: берётся за румпель и он.
	P.set_physics_process(false)
	P.deck = v
	P.global_position = v.global_position + Vector3(0, 1.0, 0)
	P._seen_at = Vector3.INF
	P.set_physics_process(true)
	var bench: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") == "thwart" and (bench == null or p.xf.origin.z > bench.xf.origin.z):
			bench = p
	v.board(v.piece_at(v.shape_owner_get_shape_index(bench.owner_id, 0)))
	await T.sec(1.0)
	T.ok(P.vehicle == v, "игрок в шлюпке, гребцов %d" % r.men.size())
	for q: Array in [["сушить вёсла", func() -> void: r.rest()], ["грести к этой точке", func() -> void: r.row_to(far)], ["взялся за вёсла", func() -> void: P.stick = Vector2(0, -1)], ["отставить", func() -> void: r.cruise.halt()], ["к берегу и сойти", func() -> void: r.quit()]]:
		_serve(legs, "sea")
		P.stick = Vector2.ZERO
		await T.sec(0.3)
		r.cruise.order("down")
		var went: bool = await T.till(func() -> bool: return r.to != Vector3.INF and G.flat(v.linear_velocity).length() > 0.5, 25.0)
		(q[1] as Callable).call()
		await T.sec(1.2)
		var on := r.to != Vector3.INF
		T.ok(went and not r.cruise.on() and not v.moored and on == (q[0] in ["грести к этой точке", "к берегу и сойти"]), "%s: пошли %s, ход отменён, гребут по приказу %s" % [q[0], went, on])
	P.stick = Vector2.ZERO
	# Дошли и встали на якорь, а игрок взялся за вёсла: якорь выбирают сами.
	await T.sec(0.5)
	r.rest()
	var near := v.global_position + (coast[2] as Vector3) * 14.0
	_serve([[near.lerp(v.global_position, 0.5), near]], "wall")
	r.cruise.order("down")
	await T.till(func() -> bool: return v.moored, 40.0)
	var stood := v.moored and not r.cruise.on()
	P.stick = Vector2(0, -1)
	await T.sec(4.0)
	P.stick = Vector2.ZERO
	T.ok(stood and not v.moored and G.flat(v.linear_velocity).length() > 0.5, "встали на якорь, игрок налёг на вёсла - снялись: ход %.1f" % G.flat(v.linear_velocity).length())
	P.leave_vehicle()
	r.drop()
	await _away([v])
	# Судно.
	a = await _ship()
	s = a[0]
	v = a[1]
	var c := s.cruise
	legs = _open(v.global_position, Vehicle.wind_dir(), 2, 60.0, 3.5)
	for q: String in ["course", "hold", "left", "right", "stop", "moor", "go", "slow", "roads"]:
		_serve(legs, "land")
		var said := c.order("down")
		var went: bool = await T.till(func() -> bool:
			_beside(v)
			return s.go and not c.way.is_empty(), 20.0)
		if not went:
			print("    ", said, " ", G.told.slice(-2), " идёт ", s.go, " точек ", c.way.size())
		await T.sec(0.4)
		s.command(q)
		await T.sec(0.5)
		var y := G.folk.elder.voyage
		# «Встать на рейд»: либо уже встали, либо туда ведёт прежний капитанский путь.
		var right := v.moored or not y._path.is_empty() or not y.pilot.is_empty() if q == "roads" else s.go != (q in ["stop", "moor"])
		T.ok(went and not c.on() and right, "%s: ход отменён, судно %s" % [q, "идёт" if s.go else "стоит"])
		if q == "roads":
			G.folk.elder.voyage.ordered(s, "stop")
		s.go = false
		v.moored = true
		v.weigh = {}
		await T.sec(0.2)
	# Про паруса и дальний ход - не отмена.
	_serve(legs, "land")
	c.order("down")
	await T.till(func() -> bool: return s.go and not c.way.is_empty(), 20.0)
	s.command("half")
	s.command("long")
	for i in 5:
		_beside(v)
		await T.sec(0.3)
	T.ok(c.on() and s.canvas < 0.5 and s.canvas > 0.3, "половина парусов и «Дальний ход» его не отменяют: парусов %.2f" % s.canvas)
	G.folk.seas.long = false
	# Сам к штурвалу: пока не правит - ведёт рулевой, взялся - ход отменён.
	P.vehicle = v
	await T.sec(0.6)
	T.ok(c.on(), "сел у штурвала и не правит: ход прежний")
	P.stick = Vector2(0.8, 0)
	await T.sec(0.3)
	P.stick = Vector2.ZERO
	T.ok(not c.on() and s.go, "взялся за штурвал: ход отменён, паруса стоят")
	T.ok(str(G.told.slice(-4)).contains("правишь сам"), "и сказали об этом")
	P.vehicle = null
	await _pay(s, v)


# --- преграда


func _k() -> void:
	var a: Array = await _manned()
	var r: Rowers = a[1]
	var v: Vehicle = a[2]
	var legs := _open(v.global_position, coast[2], 2, 20.0, 1.3)
	# Поперёк второго куска на якоре стоит чужое судно.
	var mid: Vector3 = (legs[1][0] as Vector3).lerp(legs[1][1], 0.5)
	var d: Vector3 = ((legs[1][1] as Vector3) - (legs[1][0] as Vector3)).normalized().cross(Vector3.UP)
	var o := Shipwright.spawn("sloop", Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), mid + Vector3(0, -0.3, 0)))
	o.moored = true
	o.folk = "sea"
	await T.sec(4.0)
	_serve(legs, "wall")
	r.cruise.order("down")
	var near := INF
	var from := Time.get_ticks_msec()
	while r.cruise.on() and Time.get_ticks_msec() - from < 160000:
		await T.sec(0.2)
		_beside(v)
		near = minf(near, Warp.gap(G.flat(v.global_position), Dockside._box(o.global_position, o.global_rotation.y, o._len, o._wide)))
	var end: Vector3 = legs[1][1]
	T.ok(not r.cruise.on() and v.moored and G.flat(v.global_position - end).length() < 6.0 and near > v._wide * 0.5, "обошли чужое судно: ближе %.1f м к борту не подходили, до места %.1f м" % [near, G.flat(v.global_position - end).length()])
	# Посреди пути корпус упёрся: место впереди обходят, а не бросают ход.
	var back := [[legs[1][0], legs[0][1]], [legs[0][0], (legs[0][0] as Vector3).lerp(coast[1], 0.5)]]
	o.lost = true
	o.queue_free()
	_serve(back, "land")
	r.cruise.order("land")
	await T.till(func() -> bool:
		_beside(v)
		return r.cruise._under and G.flat(v.linear_velocity).length() > 1.0, 30.0)
	var was := r.cruise.way.duplicate()
	var shut := [r.cruise.balk()]
	var box: Array = r.cruise._shut[0]
	near = INF
	var bent := false
	from = Time.get_ticks_msec()
	while r.cruise.on() and Time.get_ticks_msec() - from < 120000:
		await T.sec(0.2)
		_beside(v)
		bent = bent or r.cruise.way.size() > was.size()
		near = minf(near, Warp.gap(G.flat(v.global_position), box))
	T.ok(shut[0] and bent and not r.cruise.on() and v.moored and G.flat(v.global_position - (back[1][1] as Vector3)).length() < 6.0, "упёрлись - нашли дорогу в обход (ближе %.1f м к тому месту) и дошли: %s" % [near, str(G.told.slice(-1))])
	r.drop()
	await _away([v, o])


# --- экран


func _texts(x: SquadScreen) -> Array:
	var out := []
	for b: Node in x._box.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and not b.get_parent().is_queued_for_deletion():
			out.append((b as Button).text)
	return out


func _labels(x: SquadScreen) -> Array:
	return x._box.find_children("*", "Label", true, false).filter(func(l: Node) -> bool: return not l.is_queued_for_deletion()).map(func(l: Label) -> String: return l.text)


func _lit(x: SquadScreen, n: String) -> bool:
	for b: Node in x._box.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and not b.get_parent().is_queued_for_deletion() and (b as Button).text == n:
			return (b as Button).has_theme_stylebox_override("normal")
	return false


func _look(s: Squad) -> SquadScreen:
	G.hud.close()
	G.hud.open("squad")
	var x := G.hud.screen as SquadScreen
	x._choose(s.mates.duplicate())
	await T.sec(0.2)
	return x


func _tap(x: SquadScreen, n: String) -> bool:
	for b: Node in x._box.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and not b.get_parent().is_queued_for_deletion() and (b as Button).text == n:
			(b as Button).pressed.emit()
			await T.sec(0.2)
			return true
	print("    нет кнопки ", n, " среди ", _texts(x))
	return false


const AT_RIVER := ["Вверх по течению", "Вниз по течению", "До ближайшего поселения"]
const AT_SEA := ["Идти на...", "До земли", "До порта", "Берег слева", "Берег справа"]
const SIDES := ["Север", "Северо-восток", "Восток", "Юго-восток", "Юг", "Юго-запад", "Запад", "Северо-запад"]


## Одни и те же кнопки у шлюпки и у судна.
func _press_sea(s: Squad, c: Cruise, who: String, size: bool) -> void:
	var x: SquadScreen = await _look(s)
	var all := _texts(x)
	T.ok(AT_SEA.all(func(n: String) -> bool: return n in all) and not AT_RIVER.any(func(n: String) -> bool: return n in all) and not "Отставить" in all, "%s в море: кнопки моря есть, речных нет" % who)
	print("    высота вкладки %d из %d" % [int(x._box.size.y), int((x._box.get_parent() as Control).size.y)])
	# Куда смотрит игрок, та сторона и подсвечена.
	P.yaw = PI * 0.5 + 0.2
	await T.sec(0.4)  # камера поворачивается в следующем кадре
	await _tap(x, "Идти на...")
	all = _texts(x)
	var lit := SIDES.filter(func(n: String) -> bool: return _lit(x, n))
	T.ok(SIDES.all(func(n: String) -> bool: return n in all) and lit == ["Запад"], "%s: восемь сторон света, смотрю на запад - подсвечен %s" % [who, lit])
	if size:
		T.ok(x._box.size.x <= (x._box.get_parent() as Control).size.x + 1.0, "страница по ширине влезает: %d из %d" % [int(x._box.size.x), int((x._box.get_parent() as Control).size.x)])
	await _tap(x, "Восток")
	T.ok(c.what.get("k", "") == "way" and is_equal_approx(float(c.what.yaw), -PI * 0.5) and G.hud.screen == null, "%s: нажал «Восток» - приказ отдан: %s" % [who, c.what])
	x = await _look(s)
	T.ok("Отставить" in _texts(x) and "Идём на восток" in _labels(x) and _lit(x, "Идти на...") and not _lit(x, "До земли"), "%s: приказ подсвечен, над кнопками «Идём на восток»" % who)
	await _tap(x, "Отставить")
	T.ok(not c.on(), "%s: «Отставить» - ход отменён" % who)
	for q: Array in [["До земли", "land"], ["До порта", "port"], ["Берег слева", "along"], ["Берег справа", "along"]]:
		x = await _look(s)
		await _tap(x, q[0])
		var ok: bool = c.what.get("k", "") == q[1]
		if q[1] == "along" and ok:
			# Ближний берег и правда с этого борта.
			var at := c.hull().global_position
			var land := (Exodus.shore_near(at, Cruise.REACH) - at) * Vector3(1, 0, 1)
			var nose := Vector3(-sin(float(c.what.yaw)), 0, -cos(float(c.what.yaw)))
			var left := nose.cross(land).y > 0.0
			ok = left == (q[0] == "Берег слева") and absf(nose.dot(land.normalized())) < 0.1
		x = await _look(s)
		T.ok(ok and _lit(x, q[0]), "%s: «%s» - %s" % [who, q[0], c.what])
		c.drop()
	G.hud.close()


func _u() -> void:
	# Куски без конца: приказ не должен кончиться, пока смотрят на экран.
	Cruise.maker = func(from: Vector3, _what: Dictionary, _need: float, _wide: float) -> Dictionary: return {"way": [from + Vector3(0, 0, 60), from + Vector3(0, 0, 120)], "end": "", "id": "", "keep": {}}
	SquadScreen._topic = {"land": "water", "ship": "sail"}
	var a: Array = await _manned()
	var s: Squad = a[0]
	var r: Rowers = a[1]
	var v: Vehicle = a[2]
	print("    у берега: ", Cruise.waters(v.global_position))
	var was := v.global_position
	var sea: Vector3 = load("res://tests/run_yard.gd").new()._sea()
	v.global_position = sea
	_beside(v)
	await T.sec(1.0)
	await _press_sea(s, r.cruise, "шлюпка", true)
	# Река: ближняя глубокая.
	var at := Vector3.INF
	for k in range(4, 160):
		for i in 24:
			var p := was + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * k * 10.0
			if at == Vector3.INF and Cruise.river(p) and Pilot.depth(p) > 1.0:
				at = Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	if at == Vector3.INF:
		T.ok(false, "реки рядом нет")
	else:
		v.global_position = at
		_beside(v)
		await T.sec(1.0)
		for q: Array in [["Вверх по течению", "up"], ["Вниз по течению", "down"], ["До ближайшего поселения", "town"]]:
			var x: SquadScreen = await _look(s)
			var all := _texts(x)
			if q[1] == "up":
				print("    вода здесь: ", Cruise.waters(v.global_position))
				T.ok(AT_RIVER.all(func(n: String) -> bool: return n in all) and ("Идти на..." in all) == bool(Cruise.waters(v.global_position)[1]), "на реке: %s" % str(all.filter(func(n: String) -> bool: return n in AT_RIVER + AT_SEA)))
			await _tap(x, q[0])
			var k: String = r.cruise.what.get("k", "")
			x = await _look(s)
			T.ok(k == q[1] and _lit(x, q[0]) and "Отставить" in _texts(x), "на реке «%s»: %s" % [q[0], k])
			r.cruise.drop()
		G.hud.close()
	r.drop()
	await _away([v])
	a = await _ship()
	_beside(a[1])
	await _press_sea(a[0], (a[0] as Squad).cruise, "судно", false)
	await _pay(a[0], a[1])


# --- запись


func _reload() -> void:
	var dir := Saver.create("Ход", G.seed_value)
	var seed_v := G.seed_value
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(seed_v, dir, rules)
	P = G.player
	_calm()
	G.saver.path = ""
	Saver.erase(dir)


func _w() -> void:
	var a: Array = await _manned()
	var r: Rowers = a[1]
	var v: Vehicle = a[2]
	var legs := _open(v.global_position, coast[2], 3, 16.0, 1.3)
	_serve(legs, "town")
	_beside(v)
	r.cruise.order("along", 0.0, "left")
	# Пишут посреди второго куска.
	await T.till(func() -> bool:
		_beside(v)
		return r.cruise._legs.size() > 0 and int((r.cruise._legs[0].keep as Dictionary).get("n", 0)) == 1, 90.0)
	var was := r.cruise.save()
	print("    в записи: ", was, ", осталось точек ", r.cruise.way.size())
	T.ok(int((was.get("keep", {}) as Dictionary).get("n", 0)) == 1, "в записи память того куска, по которому идут")
	calls.clear()
	await _reload()
	var s := G.folk.squad
	r = s.rowers
	await T.till(func() -> bool: return r.men.size() == 3 and r.cruise._under, 60.0)
	T.ok(r.cruise.on() and r.cruise.what.k == "along" and r.cruise.what.side == "left" and is_equal_approx(float(r.cruise.what.yaw), float(was.yaw)), "приказ пережил загрузку: %s" % r.cruise.what)
	v = r.v
	var w: Dictionary = await _watch(r.cruise, legs, 150.0)
	var end: Vector3 = legs[-1][-1]
	var asked := calls.map(func(q: Array) -> int: return q[0]).slice(-2)  # до записи успели спросить и следующий
	T.ok(asked == [1, 2], "после загрузки куски просили с того, где были: %s" % str(asked))
	T.ok(v.moored and G.flat(v.global_position - end).length() < 6.0 and r.men.size() == 3, "дошли за %.0f с и стоят, до места %.1f м, людей %d" % [w.t, G.flat(v.global_position - end).length(), r.men.size()])
	r.drop()
	await _away([v])
	# Судно.
	a = await _ship()
	s = a[0]
	v = a[1]
	legs = _open(v.global_position, Vehicle.wind_dir(), 3, 38.0, 3.5)
	_serve(legs, "land")
	s.cruise.order("down")
	s.cruise.ordered("half")
	await T.till(func() -> bool:
		_beside(v)
		return G.flat(v.linear_velocity).length() > 1.0, 60.0)
	_beside(v)
	await _reload()
	s = G.folk.crew
	T.ok(s.cruise.on() and is_equal_approx(s.cruise._most, 0.45), "судно: приказ в записи есть, парусов половина")
	P.set_physics_process(false)
	var back: bool = await T.till(func() -> bool:
		if is_instance_valid(s.vessel):
			_beside(s.vessel)
		return s.cruise._under, 90.0)
	T.ok(back and s.go and s.vessel != null, "после загрузки команда сама пошла дальше: точек впереди %d" % s.cruise.way.size())
	if back:
		v = s.vessel
		Engine.time_scale = 2.0
		w = await _watch(s.cruise, legs, 260.0)
		Engine.time_scale = 1.0
		end = legs[-1][-1]
		T.ok(v.moored and G.flat(v.global_position - end).length() < maxf(12.0, v._len), "и дошла за %.0f с: до места %.1f м" % [w.t, G.flat(v.global_position - end).length()])
		await _pay(s, v)


# --- с настоящим расчётом


# --- настоящий расчёт


## Ближняя глубокая река и куда в ней нос.
func _river_at(from: Vector3, need: float) -> Vector3:
	for k in range(4, 200):
		for i in 24:
			var p := from + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * k * 10.0
			if Cruise.river(p) and G.world.column(p.x, p.z).river > 0.95 and Seaway.depth(p) > need:
				return Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	return Vector3.INF


## Идти по приказу и смотреть: сколько прошли, сколько стояли, не сел ли на мель. Отдаёт {m, still, low, end, t}.
func _sail(c: Cruise, v: Vehicle, k: String, most: float, far: float, yaw := 0.0, side := "") -> Dictionary:
	Cruise.maker = Course.leg
	G.told.clear()
	print("    ", c.order(k, yaw, side))
	var o := {"m": 0.0, "still": 0.0, "low": 99.0, "t": 0.0, "was": v.global_position, "idle": 0.0, "end": ""}
	var at := v.global_position
	while c.on() and float(o.t) < most and float(o.m) < far:
		await T.get_tree().physics_frame
		var dt := 1.0 / Engine.physics_ticks_per_second
		o.t = float(o.t) + dt
		_beside(v)
		o.low = minf(float(o.low), Seaway.depth(v.global_position) - v.draft())
		var d := G.flat(v.global_position - at).length()
		if d > 3.0:
			o.m = float(o.m) + d
			at = v.global_position
			o.idle = 0.0
		else:
			o.idle = float(o.idle) + dt
			o.still = maxf(float(o.still), float(o.idle))
			if float(o.idle) > 4.0 and float(o.get("said", 0.0)) < float(o.t) - 10.0:
				o.said = o.t
				print("      стоит у %s: глубина %.1f, касается %s, скорость %.2f, следующая точка в %.0f м" % [v.global_position.snappedf(0.1), Seaway.depth(v.global_position), Pilot.touched(v), v.linear_velocity.length(), G.flat((c.way[0] as Vector3) - v.global_position).length() if not c.way.is_empty() else -1.0])
	o.end = "идёт" if c.on() else str(Array(G.told).slice(-1))
	print("    %s: %.0f м за %.0f с, дольше всего стояли %.0f с, меньше всего под килем %.1f м, %s" % [k, o.m, o.t, o.still, o.low, o.end])
	return o


## Шлюпка: вверх по настоящей реке, потом вниз до самого моря.
func _r() -> void:
	var a: Array = await _manned()
	var r: Rowers = a[1]
	var v: Vehicle = a[2]
	var at := _river_at(v.global_position, 1.5)
	if at == Vector3.INF:
		T.ok(false, "реки рядом нет")
		return
	v.global_position = at
	_beside(v)
	await T.sec(4.0)
	Engine.time_scale = 3.0
	var o: Dictionary = await _sail(r.cruise, v, "up", 400.0, 260.0)
	T.ok(float(o.m) >= 250.0 and float(o.still) < 15.0, "шлюпка вверх по реке: %.0f м, дольше всего стояла %.0f с" % [o.m, o.still])
	o = await _sail(r.cruise, v, "down", 1500.0, 4000.0)
	T.ok(not r.cruise.on() and v.moored and G.water.is_sea(v.global_position) and str(o.end).contains("море"), "вниз до моря и на рейд: %.0f м, на якоре %s, глубина %.1f" % [o.m, v.moored, Seaway.depth(v.global_position)])
	T.ok(r.men.size() == 3, "все сидят: %d" % r.men.size())
	o = await _sail(r.cruise, v, "along", 400.0, 250.0, 0.0, "left")
	T.ok(float(o.m) >= 240.0 and float(o.still) < 15.0, "вдоль берега: %.0f м" % o.m)
	o = await _sail(r.cruise, v, "land", 600.0, 2000.0)
	T.ok(not r.cruise.on() and v.moored and Exodus.shore_near(v.global_position, 200.0) != Vector3.INF, "до земли: на якоре %s, глубина %.1f" % [v.moored, Seaway.depth(v.global_position)])
	Engine.time_scale = 1.0
	r.drop()
	await _away([v])


## В какую сторону отсюда ближе суша, которую не обойти: мыс и островок судно минует, а тут нужен берег шире полукилометра.
func _inland(p: Vector2) -> Vector2:
	var best := Vector2.RIGHT
	var least := INF
	for i in 48:
		var d := Vector2.from_angle(i * TAU / 48.0)
		var r := 60.0
		while r < 1800.0 and not [-500.0, -250.0, 0.0, 250.0, 500.0].all(func(o: float) -> bool: return _land(p + d * r + d.orthogonal() * o) and _land(p + d * (r + 150.0) + d.orthogonal() * o)):
			r += 40.0
		if r < least:
			least = r
			best = d
	print("    до большой суши %.0f м" % least)
	return best


func _land(p: Vector2) -> bool:
	return Seaway.depth(Vector3(p.x, 0, p.y)) < 0.3


## Судно: вниз по настоящей реке до моря, потом на сторону света, пока не упрётся в сушу.
func _t() -> void:
	var a: Array = await _ship()
	var s: Squad = a[0]
	var v: Vehicle = a[1]
	var at := _river_at(G.folk.around(v.global_position, 1)[0].p, v.draft() + 1.2)
	if at == Vector3.INF:
		T.ok(false, "реки рядом нет")
		return
	v.global_position = at + Vector3(0, v.global_position.y - G.world.water_level(v.global_position.x, v.global_position.z), 0)
	v.linear_velocity = Vector3.ZERO
	_beside(v)
	await T.sec(6.0)
	Engine.time_scale = 3.0
	var o: Dictionary = await _sail(s.cruise, v, "up", 900.0, 600.0)
	T.ok(float(o.m) >= 580.0 and float(o.still) < 40.0, "судно вверх по реке: %.0f м, дольше всего стояло %.0f с" % [o.m, o.still])
	o = await _sail(s.cruise, v, "down", 2400.0, 4000.0)
	T.ok(not s.cruise.on() and v.moored and G.water.is_sea(v.global_position) and str(o.end).contains("море"), "судно вниз до моря и на рейд: %.0f м, стояло не дольше %.0f с, на якоре %s, глубина %.1f" % [o.m, o.still, v.moored, Seaway.depth(v.global_position)])
	o = await _sail(s.cruise, v, "along", 600.0, 400.0, 0.0, "right")
	T.ok(float(o.m) >= 380.0, "судно вдоль берега: %.0f м" % o.m)
	var d := _inland(G.flat(v.global_position))
	o = await _sail(s.cruise, v, "way", 700.0, 3000.0, atan2(-d.x, -d.y))
	T.ok(not s.cruise.on() and v.moored or float(o.m) >= 2900.0 and float(o.still) < 15.0, "курсом на берег: встало на рейд, %s, глубина %.1f при осадке %.1f" % [o.end, Seaway.depth(v.global_position), v.draft()])
	Engine.time_scale = 1.0
	await _pay(s, v)


## Бриг: по реке вверх, докуда пускает осадка, и обратно к морю. Не пустила - честно встаёт на якорь, а не мечется.
func _g() -> void:
	var a: Array = await _ship("brig", 6)
	var s: Squad = a[0]
	var v: Vehicle = a[1]
	var at := _river_at(G.folk.around(v.global_position, 1)[0].p, v.draft() + 1.0)
	if at == Vector3.INF:
		T.ok(false, "реки по осадке %.1f рядом нет" % v.draft())
		return
	v.global_position = at + Vector3(0, v.global_position.y - G.world.water_level(v.global_position.x, v.global_position.z), 0)
	v.linear_velocity = Vector3.ZERO
	_beside(v)
	await T.sec(6.0)
	print("    осадка %.1f, длина %.0f" % [v.draft(), v._len])
	Engine.time_scale = 3.0
	var o: Dictionary = await _sail(s.cruise, v, "up", 700.0, 300.0)
	T.ok(float(o.m) >= 280.0 or not s.cruise.on() and v.moored, "бриг вверх по реке: %.0f м, дольше всего стоял %.0f с, %s" % [o.m, o.still, o.end])
	o = await _sail(s.cruise, v, "down", 1200.0, 4000.0)
	T.ok(not s.cruise.on() and v.moored, "и вниз: %.0f м, %s" % [o.m, o.end])
	Engine.time_scale = 1.0
	await _pay(s, v)
