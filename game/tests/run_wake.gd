extends RefCounted
## Утро отряда: к семи часам все на ногах и при деле, где бы ни был игрок. Буквы: n - рядом, m - в 40 м, f - в 120 м, s - игрок проспал
## ночь сам, i - идут за игроком, r - присели передохнуть днём, b - на борту, z - не убирать зверей.

var T: Node
var Y: RefCounted
var home := Vector3.ZERO
var s: Squad


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "nmfsirb"
	home = await Y._flat(t)
	s = G.folk.squad
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	if not only.contains("z"):
		G.fauna._t = 1e9  # здесь смотрим на сон, а ночная тревога поднимает весь лагерь; с буквой z звери ходят
	if only.contains("n"):
		await _camp_night("рядом", 5.0)
	if only.contains("m"):
		await _camp_night("в сорока метрах", 40.0)
	if only.contains("f"):
		await _camp_night("в ста двадцати", 120.0)
	if only.contains("s"):
		await _camp_night("игрок проспал ночь", 5.0, true)
	if only.contains("i"):
		await _walkers(false)
		await _walkers(true)
	if only.contains("r"):
		await _breather()
	if only.contains("b"):
		await _aboard()


func _men(jobs: Array, at: Vector3) -> void:
	for m: Dictionary in s.mates.duplicate():
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	var v: Dictionary = G.folk.around(at, 3)[0]
	for i in jobs.size():
		var o := at + Vector3(cos(i * 1.2), 0, sin(i * 1.2)) * 3.0
		o.y = G.world.top(o.x, o.z)
		s.mates.append({"village": v.id, "index": 40 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим"][i], "trade": jobs[i][0], "role": "", "job": jobs[i][1], "work": "hunter", "fed": G.sky.time + 3.0, "use": G.sky.time + 3.0, "tired": 0.0, "at": G.arr(o), "post": G.arr(o), "since": G.sky.time, "near": G.sky.time})


func _clock(h: float) -> void:
	G.sky.time = floorf(G.sky.time) + h / 24.0


func _where() -> String:
	var out := PackedStringArray()
	for m: Dictionary in s.mates:
		var q := s.person(m)
		out.append("%s/%s: %s" % [m.name, m.job, "нет" if q == null else "%s %s %.0f м" % [q.state, q._steps[0].do if not q._steps.is_empty() else "-", q.global_position.distance_to(G.player.global_position)]])
	return "; ".join(out)


func _down() -> int:
	return s.mates.filter(func(m: Dictionary) -> bool:
		var q := s.person(m)
		return q != null and q.state in ["sit", "sleep"]).size()


func _lying() -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).state in ["sit", "sleep"]).map(func(m: Dictionary) -> String: return m.name)


## Лагерь спит, игрок поодаль. С пяти утра время идёт само; к семи никто не лежит и не сидит.
func _camp_night(name: String, far: float, sleeps := false) -> void:
	print("  ночь: ", name)
	var P := G.player
	await T.put(home + Vector3(0, 0.4, 0))
	_clock(17.0)
	s.store = {"log": 40, "plank": 60, "bread": 60, "stone": 60, "fiber": 60}  # запас полон: дела искать самим
	s.depot = home + Vector3(3, 0, -2)
	_men([["wood", "own"], ["hunt", "own"], ["mine", "own"], ["build", "own"], ["guard", "guard"], ["wood", "stay"]], home)
	if s.camp.is_empty():
		s.make_camp(home)
	await T.sec(3.0)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), "отряд в лагере: " + _where())
	_clock(22.8)
	Engine.time_scale = 4.0
	await T.sec(60.0)
	print("    ночью: ", _where(), " | тревог из-за зверей ", G.folk.defend.raids)
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q and q.state == "walk" and m.job != "guard":
			var b := s.bed_of(m)
			print("    идёт: %s стоит %s, лежанка %s, топчется %.0f с, путь %s, пришёл %s" % [m.name, q.global_position - home, b.xf.origin - home if b else "нет", (q.brain as Mate)._toss, q._path, q._way])
	T.ok(_down() >= 4, "%s: ночью спят, лежат %d" % [name, _down()])
	var spot := home
	if far > 10.0:
		for i in 16:
			var o := home + Vector3(cos(i * 0.4), 0, sin(i * 0.4)) * far
			if G.world.water_level(o.x, o.z) < -900.0:
				spot = o
				break
	spot.y = G.world.top(spot.x, spot.z)
	await T.put(spot + Vector3(minf(far, 5.0), 0.6, 0))
	if sleeps:
		Engine.time_scale = 1.0
		P.fresh = 10.0
		G.game.sleep(null)
		await T.till(func() -> bool: return not P.asleep and G.sky.hour() > 6.0 and G.sky.hour() < 12.0, 12.0)
		Engine.time_scale = 4.0
		await T.sec(12.0)
	else:
		_clock(5.0)
		await T.sec((7.0 - 5.0) / 24.0 * G.sky.DAY)
	print("    ", G.sky.clock_text(), " ", _where(), " | тревог ", G.folk.defend.raids, ", от зверей погибли ", G.folk.defend.lost, ", игрок ", int(P.health))
	# Работник может присесть на минуту, это не сон: смотрим дважды.
	var low := _lying()
	await T.sec(18.0)
	low = low.filter(func(n: String) -> bool: return n in _lying())
	T.ok(low.is_empty(), "%s: в %s все на ногах, сидят и лежат %s" % [name, G.sky.clock_text(), low])
	# При деле: каждый, кому есть чем заняться, за утро хоть раз взялся за работу.
	s.store = {"bread": 60}
	var did := {}
	for i in 30:
		await T.sec(2.0)
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and (not q._steps.is_empty() or m.job in ["guard", "stay"]):
				did[m.name] = true
		if did.size() == s.mates.size():
			break
	T.ok(did.size() >= s.mates.size() - (1 if far > 100.0 else 0), "%s: все при деле, %d из %d: %s" % [name, did.size(), s.mates.size(), _where()])
	Engine.time_scale = 1.0


## Идут за игроком, заночевали под открытым небом. Утром встают сами: и когда игрок стоит на месте, и когда уже ушёл.
func _walkers(gone: bool) -> void:
	print("  спутники, игрок ", "ушёл" if gone else "на месте")
	if not s.camp.is_empty():
		s.strike_camp()
	await T.put(home + Vector3(0, 0.4, 0))
	_clock(20.0)
	_men([["wood", "follow"], ["hunt", "follow"], ["guard", "follow"], ["build", "follow"]], home)
	await T.sec(2.0)
	_clock(22.8)
	Engine.time_scale = 4.0
	await T.sec(50.0)
	print("    ночью: ", _where())
	T.ok(_down() >= 3, "спутники уснули: %d" % _down())
	_clock(5.2)
	await T.sec(8.0)
	if gone:
		var o: Vector3 = T.ground(home.x + 34.0, home.z)
		await T.put(o + Vector3(0, 0.5, 0))
	await T.sec(60.0)
	var far := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) == null or s.person(m).global_position.distance_to(G.player.global_position) > 9.0).size()
	print("    ", G.sky.clock_text(), " ", _where())
	T.ok(_down() == 0, "спутники на ногах: %s" % _where())
	T.ok(far == 0, "и рядом с игроком, отстало %d" % far)
	Engine.time_scale = 1.0


## Днём присел передохнуть, а потом встаёт, даже если дела для него нет.
func _breather() -> void:
	print("  привал днём")
	await T.put(home + Vector3(0, 0.4, 0))
	_clock(12.0)
	s.store = {"log": 40, "plank": 60, "bread": 60, "stone": 60, "fiber": 60}
	_men([["mine", "own"], ["wood", "own"]], home)
	await T.sec(2.0)
	for m: Dictionary in s.mates:
		(s.person(m).brain as Mate)._rest = 6.0
	await T.sec(1.0)
	T.ok(_down() == 2, "присели передохнуть: %d" % _down())
	await T.sec(9.0)
	T.ok(_down() == 0, "отдохнули и встали: %s" % _where())


## Команда на борту: ночью в гамаках, утром на местах.
func _aboard() -> void:
	print("  ночь на борту")
	for m: Dictionary in s.mates.duplicate():
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	var sea: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 20)
	await T.sec(5.0)
	var ship := Shipwright.spawn("ketch", Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -0.4, 0)))
	await T.sec(2.0)
	var cw := G.folk.crew
	cw.mates.clear()
	cw.vessel = ship
	cw._vessel_at = ship.global_position
	ship.moored = true
	Hold.put(ship, "bread", 60)
	var v: Dictionary = G.folk.around(home, 3)[0]
	for i in 5:
		cw.mates.append({"village": v.id, "index": 60 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб"][i], "trade": "wood", "role": ["helm", "sail", "cook", "guard", "carp"][i], "job": "own", "work": "hunter", "fed": G.sky.time, "use": G.sky.time + 3.0, "tired": 0.0, "at": G.arr(ship.global_position), "post": G.arr(ship.global_position), "since": G.sky.time, "near": G.sky.time})
	s = cw
	_clock(22.8)
	Engine.time_scale = 4.0
	await T.sec(60.0)
	print("    ночью: ", _where())
	print("    на борту: ", {"час": G.sky.hour(), "вода": ship.water, "тревога": cw.alert, "судно то": cw.vessel == ship, "коек": range(5).map(func(i: int) -> bool: return not Berth.bunk(ship, i, 5, false).is_empty()), "дело": s.mates.map(func(m: Dictionary) -> Array: return [(s.person(m).brain as Mate).chore.get("k", "-"), (s.person(m).brain as Mate).duty.get("k", "-"), (s.person(m).brain as Mate).task] if s.person(m) else []), "доклад": G.folk.report.now.get("key", "-")})
	T.ok(_down() >= 2, "вахта сменилась, спят %d" % _down())
	_clock(5.2)
	await T.sec(80.0)
	var eats := cw.mates.filter(func(m: Dictionary) -> bool: return cw.person(m) and (cw.person(m).brain as Mate)._meal > 0.0).size()
	T.ok(_down() - eats <= 0, "утром на местах: %s" % _where())
	Engine.time_scale = 1.0
	P.set_physics_process(true)
	s = G.folk.squad
