extends RefCounted
## Отряд ночует в деревне: у кого здесь дом, тот спит у себя, остальные - в шалашах. Буквы: n - ночь и утро, c - позвали среди ночи,
## s - запись и загрузка ночью, b - дом разрушен.

var T: Node
var v: Dictionary = {}
var own: Array = []  # имена здешних


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	G.fauna._t = 1e9
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ncsb"
	if not await _setup():
		return
	await _evening()
	if only.contains("n"):
		_check("вечером")
		await _watchman()
		await _morning()
		await _evening()
	if only.contains("c"):
		await _call()
		await _evening()
	if only.contains("b"):
		await _ruin()
	if only.contains("s"):
		await _reload(seed_v)


func _s() -> Squad:
	return G.folk.squad


func _setup() -> bool:
	for q in G.folk.around(G.player.global_position, 3):
		if v.is_empty() and q.style in ["wood", "stone"]:
			v = q
	await T.stand(v.p + Vector3(7, 0.8, 7))
	await T.sec(6.0)
	Ages.hurry(v)
	v.pop = maxi(int(v.pop), 9)
	G.folk._people(v)
	await T.sec(3.0)
	var local := G.folk.people.filter(func(q: Person) -> bool: return is_same(q.village, v) and not q.kid and not q.guest and q.brain == null and q.index != Elder.chief(v) and q._roofed(q.home))
	T.ok(local.size() >= 3, "жителей с домами %d, домов %d" % [local.size(), G.folk.dwellings(v).size()])
	if local.size() < 3:
		return false
	for i in 2:
		_s().hire(local[i])
		own.append((local[i] as Person).pname)
	# Двое пришлых: им здесь спать негде.
	var far: Dictionary = {}
	for q in G.folk.around(v.p, 4):
		if far.is_empty() and q.id != v.id:
			far = q
	var men := range(40, 200).filter(func(i: int) -> bool: return not Kin.woman(far, i))  # сторожат мужчины
	for i in 2:
		var o: Vector3 = T.ground(v.p.x + 10.0 + i, v.p.z + 9.0)
		var m := {"village": far.id, "index": int(men[i]), "name": ["Егор", "Лука"][i], "trade": "wood", "role": "", "job": "own", "work": "hunter", "fed": G.sky.time + 9.0, "use": G.sky.time, "tired": 0.0, "at": G.arr(o), "since": G.sky.time, "near": G.sky.time, "who": {"i": int(men[i]), "w": false, "a": i, "f": i, "b": -30.0}}
		_s().mates.append(m)
		_s()._body(m, o) if _s().has_method("_body") else null
	for m: Dictionary in _s().mates:
		m.job = "own"
		m.fed = G.sky.time + 9.0
	_s().store = {"log": 40, "plank": 60, "bread": 60, "stone": 60, "fiber": 60}
	var at := Vector3.INF
	for r: float in [34.0, 42.0, 50.0, 58.0]:
		for i in 16:
			var p: Vector3 = v.p + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
			var s := G.folk._slope(p, 5.0)
			if at == Vector3.INF and G.world.water_level(p.x, p.z) < -900.0 and s.y - s.x < 1.2 and G.build.structure.near(p + Vector3(0, 1, 0), 7.0).is_empty():
				at = T.ground(p.x, p.z)
	_s().depot = at
	_s().make_camp(at)
	await T.sec(5.0)
	T.ok(_s().mates.all(func(m: Dictionary) -> bool: return _s().person(m) != null), "отряд на месте: %d" % _s().mates.size())
	return true


func _hour(h: float) -> void:
	G.sky.time = floorf(G.sky.time) + h / 24.0


func _home() -> Array:
	return _s().mates.filter(func(m: Dictionary) -> bool: return m.name in own and _s().person(m) != null and _s().person(m).hearth != Vector3.INF)


func _evening() -> void:
	_hour(22.1)
	Engine.time_scale = 3.0
	for i in 120:
		_hour(22.1)
		await T.sec(1.0)
		if _home().size() >= own.size():
			break
	_hour(23.2)
	await T.sec(6.0)
	Engine.time_scale = 1.0


func _tell() -> void:
	for m: Dictionary in _s().mates:
		var q := _s().person(m)
		print("      ", m.name, " ", "-" if q == null else "%s, до лагеря %.0f м, дом %s, лежанка %s" % [q.state, q.global_position.distance_to(_s().camp.at if not _s().camp.is_empty() else v.p), q.hearth, q.lodging != null])


func _check(when: String) -> void:
	_tell()
	var men := _home()
	T.ok(men.size() == own.size(), "%s здешние ушли спать к себе: %d из %d" % [when, men.size(), own.size()])
	for m: Dictionary in men:
		var q := _s().person(m)
		var g := Doorway.of(v, q.hearth)
		T.ok(q.state == "sleep" and not g.is_empty() and Doorway.inside(g, q.global_position + Vector3(0, 0.3, 0)), "%s спит в своей комнате" % m.name)
		var close := G.folk.people.filter(func(o: Person) -> bool: return o != q and o.state == "sleep" and o.global_position.distance_to(q.global_position) < 0.35)
		T.ok(close.is_empty(), "%s: на лежанке один" % m.name)
	for m: Dictionary in _s().mates:
		if not m.name in own:
			T.ok(_s().person(m) != null and _s().person(m).global_position.distance_to(_s().camp.at) < 30.0 and not m.has("abed"), "%s, пришлый, в лагере" % m.name)


func _watchman() -> void:
	var ok := false
	for i in 20:
		await T.sec(0.5)
		ok = ok or _s().mates.any(func(m: Dictionary) -> bool: return G.folk.defend.on_watch(_s(), m) and not m.has("abed"))
	T.ok(ok, "в лагере есть караульный")


func _morning() -> void:
	_hour(29.6)
	Engine.time_scale = 3.0
	for i in 90:
		await T.sec(1.0)
		if _s().mates.all(func(m: Dictionary) -> bool: return _s().person(m) != null and _s().person(m).hearth == Vector3.INF and _s().person(m).state != "sleep" and _s().person(m).brain.trip == null):
			break
	await T.sec(40.0)
	Engine.time_scale = 1.0
	_tell()
	for m: Dictionary in _s().mates:
		if m.name in own:
			var q := _s().person(m)
			var g := Doorway.of(v, q.home)
			T.ok(q.hearth == Vector3.INF and not m.has("abed") and q.state != "sleep" and (g.is_empty() or not Doorway.inside(g, q.global_position)), "%s утром встал и вышел из дома" % m.name)


func _call() -> void:
	T.ok(_home().size() == own.size(), "снова дома: %d" % _home().size())
	for m: Dictionary in _s().mates:
		_s().order(m, "follow") if _s().has_method("order") else null
		m.job = "follow"
		if _s().person(m):
			_s()._hail(_s().person(m))
	Engine.time_scale = 2.0
	await T.till(func() -> bool: return _s().mates.all(func(m: Dictionary) -> bool: return _s().person(m).global_position.distance_to(G.player.global_position) < 14.0), 90.0)
	Engine.time_scale = 1.0
	_tell()
	T.ok(_s().mates.all(func(m: Dictionary) -> bool: return _s().person(m).hearth == Vector3.INF and _s().person(m).global_position.distance_to(G.player.global_position) < 16.0), "позвали ночью - вышли и пришли")
	for m: Dictionary in _s().mates:
		m.job = "own"
		(_s().person(m).brain as Mate)._calm = 0.0
		(_s().person(m).brain as Mate)._haste = 0.0


func _ruin() -> void:
	var m: Dictionary = _home()[0] if not _home().is_empty() else {}
	T.ok(not m.is_empty(), "есть кто дома")
	if m.is_empty():
		return
	var q := _s().person(m)
	var was := q.hearth
	G.build.lifting = true
	for id in G.build.structure.near(was, 6.0):
		if G.build.parts.has(id) and (G.build.parts[id] as Build.Piece).folk != 0:
			G.build.remove(id)
	G.build.lifting = false
	Engine.time_scale = 3.0
	await T.sec(90.0)
	Engine.time_scale = 1.0
	T.ok(q.hearth != was, "дома больше нет - ушёл: %s" % ("к родне" if q.hearth != Vector3.INF else "в лагерь"))


func _reload(seed_v: int) -> void:
	var n := _home().size()
	var who := _home().map(func(m: Dictionary) -> String: return m.name)
	T.ok(n > 0, "перед записью дома спят: %d" % n)
	var id: String = v.id
	var R: RefCounted = load("res://tests/run_rim.gd").new()
	R.T = T
	await R._again(seed_v)
	v = G.folk.villages[id]
	for i in 60:  # кто дошёл до постели последним, ложится чуть позже
		await T.sec(1.0)
		if _home().size() >= n:
			break
	_tell()
	T.ok(_home().map(func(m: Dictionary) -> String: return m.name) == who, "после загрузки дома те же: %d" % _home().size())
	T.ok(_home().all(func(m: Dictionary) -> bool: return Doorway.inside(Doorway.of(v, _s().person(m).hearth), _s().person(m).global_position + Vector3(0, 0.3, 0))), "и лежат в своих комнатах")
