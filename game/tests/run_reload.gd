extends RefCounted
## Записать мир, закрыть, открыть: суда те же, на тех же местах, той же окраски, с тем же грузом и припасом, люди на них те же.
## Хозяева торговых судов нарочно из деревень, где игрок ещё не был: их в записи нет, и такие суда пропадали, а на их место вставали другие.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	_calm()
	var D := G.folk.dockside
	var at := _deep()
	t.ok(at != Vector3.INF, "вода найдена")
	if at == Vector3.INF:
		return
	G.player.set_physics_process(false)
	G.player.global_position = at + Vector3(20, 14, 0)
	await t.sec(5.0)
	var port: Dictionary = {}
	for v: Dictionary in Dockside._coast(at, 4):
		if port.is_empty():
			port = v
	var away: Array = Dockside._coast(at, 5).filter(func(v: Dictionary) -> bool: return not v.born and v.id != port.get("id", ""))
	if not port.is_empty() and away.size() < 2:
		print("      в этом мире у воды нет двух деревень, где игрок не был: проверять нечего")
		return
	t.ok(not port.is_empty() and away.size() > 1, "порт %s, чужих деревень, где не были: %d" % [port.get("name", "-"), away.size()])
	if port.is_empty() or away.is_empty():
		return
	port.born = true  # в этом порту игрок был, и в записи он есть
	var list := ["k/hoy", "k/ketch", "k/brigantine"]
	for i in list.size():
		var spot := {"slot": "x%d" % i, "at": G.arr(at + Vector3(0, 0, (i - 1) * 46.0)), "yaw": PI * 0.5, "road": true, "gate": G.arr(at)}
		var s := Traders.spawn(list[i], Dockside._pose(spot, list[i]))
		Dockside.still(s)
		var q := D._trip(away[i % away.size()], port, s, list[i], spot)
		q.t = 9.0
		q.load = {"salt": 7, "rope": 3 + i}
		G.folk.harbor._cargo(s, q.load)
		D._outfit.append({"v": s, "part": -1, "todo": []})
	# Своё судно со спущенным трапом: игрок на нём.
	var own := Traders.spawn("k/smack", Transform3D(Basis.IDENTITY, at + Vector3(34, Traders.line("k/smack") + 0.05, 0)))
	own.moored = true
	own.trap = true
	# И встречный торговец.
	var k := Skipper.new()
	k.kind = "trader"
	k.model = "k/ketch"
	k.home = G.folk.seas
	G.folk.seas.add_child(k)
	k.launch(at + Vector3(80, 0, 40), own)
	k._wait = 1e9
	G.folk.seas.ships.append(k)
	G.player.set_physics_process(true)
	G.player.come_aboard(own)
	await t.till(func() -> bool: return D._outfit.is_empty() and D._hire.is_empty() and _trips().all(func(q: Dictionary) -> bool: return _crew(q).size() >= Dockside.hands_of(q.ship)), 40.0)
	await t.sec(2.0)
	var was := {}
	for q in _trips():
		was[int(q.id)] = _look(q)
	var mine := [own.global_position, own.parts.size()]
	var men := k.men.map(func(q: Person) -> String: return q.pname)
	t.ok(was.size() == 3 and was.values().all(func(w: Dictionary) -> bool: return not (w.crew as Array).is_empty()), "до записи: судов в рейсах %d, люди %s" % [was.size(), was.values().map(func(w: Dictionary) -> int: return (w.crew as Array).size())])
	for id: int in was:
		print("      ", was[id])
	await _reload(seed_v)
	D = G.folk.dockside
	var now := {}
	for q in _trips():
		now[int(q.id)] = q
		q.was = q.load.duplicate()  # груз сверяем сразу: дальше судно живёт своей жизнью
	for id: int in was:
		var w: Dictionary = was[id]
		t.ok(now.has(id), "%s из деревни %s: рейс и судно на месте" % [w.plan, w.from])
	await t.till(func() -> bool: return D._outfit.is_empty() and D._hire.is_empty() and _trips().all(func(q: Dictionary) -> bool: return _crew(q).size() >= Dockside.hands_of(q.ship)), 40.0)
	await t.sec(2.0)
	for id: int in was:
		if not now.has(id):
			continue
		var w: Dictionary = was[id]
		var n := _look(now[id])
		t.ok(n.plan == w.plan and n.from == w.from and n.to == w.to and (n.at as Vector3).distance_to(w.at) < 1.5, "%s: вид, хозяин и место те же, сдвиг %.2f м" % [w.plan, (n.at as Vector3).distance_to(w.at)])
		t.ok(n.paint == w.paint and n.parts == w.parts and n.stock == w.stock, "%s: окраска та же, деталей %d было %d, припаса %d было %d" % [w.plan, n.parts, w.parts, n.stock, w.stock])
		t.ok(now[id].was == w.load, "%s: груз %s, был %s" % [w.plan, now[id].was, w.load])
		t.ok(n.crew == w.crew, "%s: команда %s, была %s" % [w.plan, n.crew, w.crew])
	var home: Vehicle = null
	var ghosts := 0
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s == null or s.lost or s._len < 6.5:
			continue
		if s.folk == "" and s.global_position.distance_to(mine[0]) < 4.0:
			home = s
		if s.folk == "sea" and not G.folk.seas.ships.any(func(o: Skipper) -> bool: return is_same(o.v, s)):
			ghosts += 1
	t.ok(home != null and home.parts.size() == int(mine[1]) and home.trap and G.player.deck == home, "своё судно то же, трап велено держать спущенным, игрок на палубе")
	var met := G.folk.seas.ships.filter(func(o: Skipper) -> bool: return is_instance_valid(o) and o.kind == "trader")
	t.ok(ghosts == 0 and met.size() == 1 and (met[0] as Skipper).men.map(func(q: Person) -> String: return q.pname) == men, "встречный торговец со своей командой, пустых судов в море %d" % ghosts)


func _calm() -> void:
	G.opt.tips = false
	G.sky.set_weather("clear", 99.0)
	G.sky.wind = 0.1


func _deep() -> Vector3:
	var c := G.player.global_position
	for r: float in [200.0, 300.0, 500.0, 800.0, 1200.0]:
		for i in 24:
			var p := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if [Vector3.ZERO, Vector3(0, 0, 46), Vector3(0, 0, -46), Vector3(34, 0, 0), Vector3(80, 0, 40)].all(func(o: Vector3) -> bool: return Dockside._floats(p + o, 0.0, 30.0, 4.5) and Dockside._floats(p + o, PI * 0.5, 30.0, 4.5)):
				return Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	return Vector3.INF


func _trips() -> Array[Dictionary]:
	return G.folk.harbor.trips.filter(func(q: Dictionary) -> bool: return q.get("tramp", false) and str(q.get("slot", "")).begins_with("x") and is_instance_valid(q.ship))


func _crew(q: Dictionary) -> Array:
	return (G.folk.harbor._men.get(q.id, []) as Array).filter(func(o: Variant) -> bool: return is_instance_valid(o))


func _look(q: Dictionary) -> Dictionary:
	var s: Vehicle = q.ship
	var skin := s.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") in ["skin", "cap", "deck"]).map(func(p: Build.Piece) -> String: return str(p.data.get("paint", "")))
	skin.sort()
	var names := _crew(q).map(func(o: Person) -> String: return "%s %d" % [o.pname, o.index])
	names.sort()
	return {"plan": q.plan, "from": q.from, "to": q.to, "at": s.global_position, "paint": hash(skin), "parts": s.parts.size(), "stock": Stock.all(s).size(), "load": q.load.duplicate(), "crew": names}


func _reload(seed_v: int) -> void:
	var dir := Saver.create("Суда", seed_v)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(seed_v, dir, rules)
	_calm()
	G.saver.path = ""
	Saver.erase(dir)
