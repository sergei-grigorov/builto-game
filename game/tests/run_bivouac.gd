extends RefCounted
## Лагерь у костра и шалаша игрока, места с проходами, и «ко мне»: донесли начатое и прибежали.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var vil: Dictionary = load("res://tests/run_towns.gd").alive(8)
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	await t.sec(2.0)
	# Шалаш игрока на троих и костёр перед ним.
	var hut := c + Vector3(6.0, 0, 0)
	hut.y = G.world.top(hut.x, hut.z)
	_hut(hut)
	var f := G.fires.make(c + Vector3(2.0, G.world.top(c.x + 2.0, c.z) - c.y + 0.02, 0), "campfire")
	f.fuel = 600.0
	f.rebuild()
	f.ignite()
	await t.sec(1.0)
	var free := Pitch.bunks(c, 14.0)
	t.ok(free.size() == 3, "в шалаше игрока мест: %d" % free.size())
	var s := G.folk.squad
	O._hire(s, vil, 5)
	s.store = {"log": 40, "fiber": 40, "meat_cooked": 20}
	var own := func() -> int: return G.fires.list.filter(func(x: Fire) -> bool: return not x.folk and x.global_position.distance_to(c) < 60.0).size()
	var fires: int = own.call()
	var bad := s.make_camp(c + Vector3(-3, 0, 1))
	t.ok(bad == "" and (s.camp.at as Vector3).distance_to(f.global_position) < 0.1, "лагерь вокруг костра игрока: %s" % bad)
	s.order({}, "own", true)
	Engine.time_scale = 4.0
	for i in 60:
		await t.sec(2.0)
		if s._camp_next().is_empty():
			break
	Engine.time_scale = 1.0
	t.ok(own.call() == fires, "второго костра не развели: %d" % own.call())
	var beds := s.beds()
	var mine := beds.filter(func(p: Build.Piece) -> bool: return G.flat(p.xf.origin).distance_to(G.flat(hut)) < 1.7)
	t.ok(mine.size() == 3, "в шалаше игрока постелено %d" % mine.size())
	if beds.size() < 6:
		print("    лагерь: дальше %s, тесно %s, шалаш в деле %s" % [s._camp_next(), s.camp.get("full", false), not s._hut.is_empty()])
		for m: Dictionary in s.mates:
			var q := s.person(m)
			print("      %s: %s, дело %s, %s" % [m.name, m.job, m.get("trade", ""), "нет тела" if q == null else "%s, до огня %.0f м, шаги %s" % [q.state, G.flat(q.global_position - f.global_position).length(), q._steps.map(func(e: Dictionary) -> String: return "%s %s" % [e.do, e.get("carry", "")])]])
	t.ok(beds.size() == 6 and int(s.camp.huts) == 1, "мест %d на шестерых с игроком, новых шалашей %d" % [beds.size(), int(s.camp.huts)])
	# Проходы: между шалашами, до огня.
	var mid := Vector3.ZERO
	var n := 0
	for p: Build.Piece in beds:
		if not p in mine:
			mid += p.xf.origin
			n += 1
	mid /= maxi(n, 1)
	var gap := 1e9
	for id in G.build.structure.near(mid, 9.0):
		var p: Build.Piece = G.build.parts[id]
		if not p.data.has("tent") and p.folk == 0:
			gap = minf(gap, G.flat(p.xf.origin).distance_to(G.flat(mid)))
	t.ok(gap > 3.0 and G.flat(mid).distance_to(G.flat(f.global_position)) > 3.3, "от нового шалаша до чужих деталей %.1f м, до огня %.1f м" % [gap, G.flat(mid).distance_to(G.flat(f.global_position))])
	await Y._look(t, f.global_position, Vector3(-6, 7, 8), "bv_camp")
	await Y._look(t, hut, Vector3(-4.5, 1.8, 1.0), "bv_hut")
	# Записали посреди стройки шалаша: чего не хватает, пишется тоже, и после загрузки его доделывают, а не бросают остовом.
	var plan := Tents.hut(Transform3D(Basis.IDENTITY, s.camp.at + Vector3(9, 0, 9)), 2, {"nail": true, "tent": 9})
	s._hut = {"ids": s.camp.ids, "rest": plan.slice(5), "at": plan[0][1].origin}
	var kept: Dictionary = JSON.parse_string(JSON.stringify(s.save().camp))
	s._hut = {}
	var rest: Array = kept.get("rest", [])
	t.ok(rest.size() == plan.size() - 5 and rest.size() > 0 and G.arr_xf(rest[0][1]).origin.distance_to((plan[5][1] as Transform3D).origin) < 0.01, "недостроенный шалаш в записи: деталей ждёт %d из %d" % [rest.size(), plan.size() - 5])
	s.camp.rest = rest
	t.ok(s._camp_next().get("what", "") == "rise", "после загрузки сперва его и доделывают: %s" % s._camp_next().get("what", "-"))
	s.camp.erase("rest")
	# Второй лагерь на пустом месте: большой отряд, шалаши врозь.
	s.strike_camp()
	t.ok(is_instance_valid(f) and f in G.fires.list, "костёр игрока при снятии лагеря не тронули")
	# --- «ко мне»
	var tree := {}
	s.order({}, "log", true)
	Engine.time_scale = 3.0
	var carry: Person = null
	for i in 160:
		await t.sec(0.5)
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and q._load.visible and q.global_position.distance_to(s.depot) > 4.0:
				carry = q
		if carry:
			break
	t.ok(carry != null, "кто-то несёт бревно")
	await t.put(c + Vector3(0, 0.4, 0))
	var had := s.count("log")
	var far := 0.0
	for m: Dictionary in s.mates:
		if s.person(m):
			far = maxf(far, s.person(m).global_position.distance_to(P.global_position))
	s.order({}, "follow", true)
	var took := 0.0
	while took < 60.0:
		await t.sec(0.5)
		took += 0.5
		if s.mates.all(func(m: Dictionary) -> bool: return s.person(m) and s.person(m).global_position.distance_to(P.global_position) < 6.0):
			break
		if int(took * 2) % 10 == 0:
			print("      ", took, " ", s.mates.map(func(m: Dictionary) -> String:
				var q := s.person(m)
				return "%s %.0f %s" % [m.name, q.global_position.distance_to(P.global_position), q._steps[0].do + ("*" if q._load.visible else "") if not q._steps.is_empty() else "-"]))
	# Подошли - ещё не донесли: склад тут же, но до него несколько шагов.
	for i in 60:
		if not s.mates.any(func(m: Dictionary) -> bool: return s.person(m) and s.person(m)._load.visible):
			break
		await t.sec(0.5)
	Engine.time_scale = 1.0
	t.ok(took < 45.0, "все рядом через %.0f с, дальний был в %.0f м" % [took, far])
	t.ok(s.count("log") > had, "бревно донесли: было %d, стало %d" % [had, s.count("log")])
	print("    ", tree)
	# Ночью спящих тоже поднимают.
	s.order({}, "stay", true)
	G.sky.time = 3.985
	await t.sec(6.0)
	await t.put(c + Vector3(-16, 0.6, 0))
	s.order({}, "follow", true)
	var up: bool = await t.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return s.person(m) and s.person(m).global_position.distance_to(P.global_position) < 7.0), 30.0)
	if not up:
		var near := G.fires.near_lit(P.global_position, 16.0)
		print("      огонь рядом: ", "нет" if near == null else "%.1f м, %s" % [near.global_position.distance_to(P.global_position), near.kind])
		for m: Dictionary in s.mates:
			var q := s.person(m)
			print("      ", m.name, " ", "нет тела" if q == null else "%s, до игрока %.1f, шаги %s, на судне %s, за столом %s" % [q.state, q.global_position.distance_to(P.global_position), q._steps.map(func(x: Dictionary) -> String: return str(x.get("do", "?"))), is_instance_valid((q.brain as Mate).ship), (q.brain as Mate).board])
	t.ok(up, "ночью встали и пришли")


## Шалаш, как у игрока: двое козелков, перекладина 2,8 м, палки и ветки по скатам.
func _hut(o: Vector3) -> void:
	var tall := Camp.tall(5)
	var size := Camp.size_of(5)
	for e: float in [-1.3, 1.3]:
		var p := o + Vector3(0, 0, e)
		p.y = G.world.top(p.x, p.z) + size.y * 0.5 - 0.05
		G.build.add("trestle", Transform3D(Basis.IDENTITY, p), size, {"k": 5}, true)
	var rid := Rig.fresh()
	var b := Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)
	var y := G.world.top(o.x, o.z) + tall * 0.9
	var r: Build.Piece = G.build.parts[G.build.add("stick", Transform3D(b, Vector3(o.x, y, o.z)), Vector3(2.9, 0.08, 0.08), {"camp": "ridge", "rid": rid, "cost": 2}, true)]
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var u := (i - 1.5) * 0.75
			var s := Camp._slope(r, u, side)
			var x: Vector3 = ((s[1] as Vector3) - (s[0] as Vector3)).normalized()
			var up: Vector3 = s[2]
			G.build.add("stick", Transform3D(Basis(x, up, x.cross(up)), ((s[0] as Vector3) + (s[1] as Vector3)) * 0.5), Vector3((s[0] as Vector3).distance_to(s[1]), 0.08, 0.08), {"camp": "rafter", "ridge": rid, "side": side, "u": u, "cost": 1}, true)
			G.build.add("bough_fir", Transform3D(Basis(r.xf.basis.x, up, r.xf.basis.x.cross(up)).orthonormalized(), ((s[0] as Vector3) + (s[1] as Vector3)) * 0.5 + up * 0.1), Camp.BOUGH, {"camp": "bough", "ridge": rid, "side": side, "u": u, "col": i, "row": 0}, true)
