extends RefCounted
## Стапель и киль: длина под судно целиком, киль вдоль полозьев, короткий стапель наращивают вверх по берегу.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var vil: Dictionary = G.folk.around(P.global_position, 3)[0]
	var land := _shore(t)
	t.ok(land != Vector3.INF, "берег нашёлся")
	if land == Vector3.INF:
		return
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(5.0)
	P.set_physics_process(true)
	await t.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.4, land.z))
	Slip.anywhere = false
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else ""
	if only.is_valid_float():
		await _sizes(t, float(only))
		return
	_only_shore(t, land)
	var s := G.folk.squad
	O._hire(s, vil, 4)
	s.store = {"log": 400, "plank": 80}
	s.order({}, "stay", true)
	# --- стапель под 13 м от места в шести метрах от воды: начнут выше по берегу
	var bad := s.lay_slip(13.0)
	t.ok(bad == "", "стапель под 13 м: %s" % bad)
	if bad != "":
		return
	s.order({}, "slip", true)
	Engine.time_scale = 5.0
	for i in 90:
		await t.sec(3.0)
		if not s.site.has("slip"):
			break
	Engine.time_scale = 1.0
	var one: Build.Piece = null
	for p: Build.Piece in G.build.parts.values():
		if p.folk == 0 and p.data.get("form", "") == "slipway":
			one = p
	t.ok(one != null, "полозья лежат")
	var d := Slip.line(one)
	print("    ", {"len": d.len, "dry": d.dry, "sections": (d.ids as Array).size(), "deep": -(d.low as Vector3).y})
	t.ok(float(d.dry) >= 13.0, "на берегу %.1f м полозьев - судно 13 м встанет целиком" % d.dry)
	t.ok(-(d.low as Vector3).y > Fittings.deep_for(13.0) - 0.3, "конец на глубине %.1f м - судно всплывёт" % -(d.low as Vector3).y)
	# --- киль: стоим боком к стапелю, приказываем - ложится вдоль
	await t.put((d.top as Vector3) + (d.dir as Vector3).cross(Vector3.UP) * 6.0 + (d.dir as Vector3) * 4.0 + Vector3(0, 0.6, 0))
	P.yaw = atan2((d.dir as Vector3).x, (d.dir as Vector3).z) + 1.1
	await t.sec(0.3)
	bad = s.lay_keel(13.0)
	t.ok(bad == "" and s.site.has("keel"), "киль 13 м: %s" % bad)
	s.order({}, "keel", true)
	Engine.time_scale = 4.0
	for i in 30:
		await t.sec(2.0)
		if s.ship():
			break
	await t.sec(6.0)
	Engine.time_scale = 1.0
	var sh := s.ship()
	t.ok(sh != null, "киль лежит")
	if sh == null:
		return
	var cross := absf(sh.xf.basis.x.dot(d.dir))
	t.ok(cross > 0.995, "вдоль полозьев: косинус %.3f" % cross)
	t.ok(sh.xf.basis.x.dot(d.dir) < 0.0, "носом от воды")
	var ends := []
	for x: float in [-0.5, 0.5]:
		var e := sh.xf * Vector3(sh.len() * x, 0, 0)
		ends.append((e - (d.top as Vector3)).dot(d.dir))
	t.ok(minf(ends[0], ends[1]) > -0.3 and maxf(ends[0], ends[1]) < float(d.dry) + 0.6, "оба конца над полозьями и на суше: от %.1f до %.1f из %.1f м" % [minf(ends[0], ends[1]), maxf(ends[0], ends[1]), d.dry])
	t.ok(sh.ribs.is_empty() and s.mates.all(func(m: Dictionary) -> bool: return not m.job in ["ribs", "keel"]), "дальше киля сами не строят: %s" % s.mates[0].job)
	await Y._look(t, sh.xf.origin, (d.dir as Vector3).cross(Vector3.UP) * 11.0 + (d.dir as Vector3) * -7.0 + Vector3(0, 6, 0), "be_keel")
	# --- снять киль, заказать длиннее: стапель нарастят вверх и лягут 17 м
	G.build.remove(sh.keel.id)
	await t.sec(0.5)
	await t.put((d.top as Vector3) + (d.dir as Vector3).cross(Vector3.UP) * 6.0 + Vector3(0, 0.6, 0))
	bad = s.lay_keel(17.0)
	print("    17 м: ", bad, " ", s.site.keys())
	if bad == "":
		t.ok(s.site.has("slip"), "короткий стапель сперва наращивают")
		s.order({}, "keel", true)
		Engine.time_scale = 4.0
		for i in 60:
			await t.sec(2.0)
			if s.ship():
				break
		Engine.time_scale = 1.0
		sh = s.ship()
		t.ok(sh != null and absf(sh.len() - 17.0) < 0.3, "и кладут киль 17 м")
		if sh:
			var n := Slip.line(one)
			t.ok(absf(sh.xf.basis.x.dot(n.dir)) > 0.995 and float(n.dry) >= 17.0, "вдоль, полозьев на берегу %.1f м" % n.dry)
			await Y._look(t, sh.xf.origin, (n.dir as Vector3).cross(Vector3.UP) * 13.0 + (n.dir as Vector3) * -9.0 + Vector3(0, 7, 0), "be_long")
	# --- руками: взгляд мимо полозьев, но рядом
	var c: Vector3 = (d.top as Vector3) + (d.dir as Vector3) * 6.0 + (d.dir as Vector3).cross(Vector3.UP) * 1.9
	c.y = G.world.top(c.x, c.z)
	var q := Yard._plan_keel({"id": "keel", "n": 1, "l": 10.0}, {"position": c, "normal": Vector3.UP}, null, 0.3)
	t.ok(absf((q.xf as Transform3D).basis.x.dot(d.dir)) > 0.995, "и у игрока киль ложится вдоль: %s" % q.why)


## Стапель под судно длиной l, корпус на нём и настоящий спуск: стапель по размеру, судно цело и ушло на глубину.
func _sizes(t: Node, l: float) -> void:
	var P := G.player
	var s := G.folk.squad
	var y := s.yard
	var B: RefCounted = load("res://tests/run_shipyard.gd").new()
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	y.now = true
	y.o = {}
	y.order(l)
	var need := Fittings.slip_for(l)
	var big := l > Vehicle.BOAT
	print("    заказ %.0f м: стапель %d-го размера, брёвен на него %d" % [l, need + 1, int(y.state("slip").need.get("log", 0))])
	var bad: String = y.place_slip() if big else y.place_keel()
	t.ok(bad == "", "место под %.0f м: %s" % [l, bad])
	if bad != "":
		return
	var at: Vector3 = s.site.slip.at if big else s.site.at
	print("    место в %.0f м от игрока" % G.flat(at - P.global_position).length())
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 14, 0)
	await t.sec(8.0)
	if big:
		var logs := 0
		for i in 80:
			if not s.site.has("slip") or int(s.site.slip.done) >= int(s.site.slip.n):
				break
			s.add("log", int(Fittings.SLIPS[need].logs))
			logs += int(Fittings.SLIPS[need].logs)
			(s._slip(null)[0].fn as Callable).call()
		s.site.erase("slip")
		var sl := Slip.close(y.at, l)
		t.ok(not sl.is_empty() and Fittings.slip_of(float(sl.wide)) == need and Slip.fits(sl, l) == "", "стапель под судно: %.1f м на берегу, шириной %.1f, брёвен %d, %s" % [float(sl.get("dry", 0.0)), float(sl.get("wide", 0.0)), logs, Slip.fits(sl, l)])
		if need < 2:
			t.ok(Slip.fits(sl, [20.0, 45.0][need]) != "", "больший киль на него не ляжет: %s" % Slip.fits(sl, [20.0, 45.0][need]))
		t.ok(Slip.fits(sl, l - 3.0) == "", "меньший - ляжет")
	var k: Dictionary = y.keel_plan() if big else s.site.keel
	t.ok(str(k.get("bad", "")) == "", "киль: %s, под ним %.1f м клеток" % [k.get("bad", ""), float(k.data.get("legs", 0.0)) if k.has("data") else 0.0])
	if not k.has("data"):
		return
	y.exec({"op": "add", "st": "keel", "item": "keel", "xf": k.xf, "size": k.size, "data": k.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	var on := ["ribs", "beams", "skin", "ballast", "hold", "deck", "hatch", "aft", "fore", "masts"]
	for st: String in on:
		y.o.on[st] = true
	print("    ", B._instant(y, on))
	var sh := y.ship()
	t.ok(sh != null and sh.skins.size() > sh.stations.size() * 4, "корпус обшит: досок %d" % (sh.skins.size() if sh else 0))
	var from := sh.xf.origin
	# Место под корпусом отряд расчищает сам, а здесь собрано разом.
	for i in range(-3, 4):
		for j in range(-3, 4):
			for it: Dictionary in G.flora.items_of(Flora.cell(from + Vector3(i, 0, j) * Flora.CELL)):
				if FloraDefs.LIST[it.k].t in ["tree", "bush"] and G.flat((it.p as Vector3) - from).length() < l * 0.6 + 12.0:
					G.flora.remove(it, 0)
	P.global_position = from + sh.xf.basis.z * (float(y.o.w) + 10.0) + Vector3(0, 4, 0)
	await t.sec(12.0 if DisplayServer.get_name() != "headless" else 1.0)  # корпус дорисовывается по частям
	var side := sh.xf.basis.z * (float(y.o.w) + 14.0 + l * 0.35)
	await Y._look(t, from + Vector3(0, l * 0.06, 0), side + sh.xf.basis.x * l * 0.45 + Vector3(0, 3.0 + l * 0.10, 0), "sl_yard%d" % int(l))
	await Y._look(t, from + Vector3(0, -0.5, 0), sh.xf.basis.z * (float(y.o.w) + 7.0) + sh.xf.basis.x * l * 0.2 + Vector3(0, 1.0, 0), "sl_under%d" % int(l))
	s.mates.clear()
	y.now = false
	var n := sh.skins.size() + sh.ribs.size()
	var ships: int = G.game.vehicles.get_child_count()
	Vehicle.launch(y.keel())
	t.ok(G.game.vehicles.get_child_count() > ships, "пошло на воду")
	if G.game.vehicles.get_child_count() <= ships:
		return
	var v: Vehicle = G.game.vehicles.get_child(ships)
	Engine.time_scale = 3.0
	for i in 160:
		P.set_physics_process(false)
		P.global_position = v.global_position + Vector3(0, 12, 0)
		await t.sec(1.0)
		if not v.hauling:
			break
	await t.sec(25.0)
	Engine.time_scale = 1.0
	var left := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") in ["skin", "port", "rib"]).size()
	print("    ушло на %.0f м, осадка %.1f, мель %s, прямо %.3f, вода %.2f из %.0f" % [G.flat(v.global_position - from).length(), v.draft(), v.stuck, v.global_basis.y.y, v.water, v._room])
	t.ok(v._afloat and not v.stuck and v.global_basis.y.y > 0.94 and v.water < v._room * 0.03, "на глубине, прямо и сухо")
	t.ok(left >= n, "борт цел: %d из %d" % [left, n])
	await Y._look(t, v.global_position + Vector3(0, l * 0.08, 0), v.global_basis.x * (l * 0.7 + 8.0) + Vector3(0, 3.0 + l * 0.12, 0) - v.global_basis.z * l * 0.4, "sl_sea%d" % int(l))


## Киль и стапель - только у воды, где судно поплывёт: рукой, приказом, вдали, на мелком.
func _only_shore(t: Node, land: Vector3) -> void:
	var ghost := func(id: String, l: float, at: Vector3) -> Dictionary:
		at.y = G.world.top(at.x, at.z)
		Slip._spot = {}
		return Yard.plan({"id": id, "n": 1, "l": l}, {"position": at, "normal": Vector3.UP}, null, 0.7, 0.0)
	var near := ghost.call("keel", 9.0, land) as Dictionary
	t.ok(near.bad == "", "у берега киль ложится: %s" % near.bad)
	var sec := ghost.call("slipway", 0.0, land) as Dictionary
	var to: Vector3 = Slip.look(land, 9.0, 40.0).dir
	t.ok(sec.bad == "" and absf(((sec.xf as Transform3D).basis.x * Vector3(1, 0, 1)).normalized().dot(to)) > 0.99, "первая секция сама смотрит к воде: %s" % sec.bad)
	# Вдали от воды и на мелком месте.
	var far := Vector3.INF
	var thin := Vector3.INF
	for r in range(20, 700, 12):
		for i in 24:
			var p := land + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if G.world.water_level(p.x, p.z) > -900.0 or G.world.height(p.x, p.z) < 0.3:
				continue
			var q := Slip.look(p, 9.0, 24.0)
			if far == Vector3.INF and int(q.rank) == 0 and Slip.look(p, 9.0, 110.0).bad == "":
				far = p
			if thin == Vector3.INF and int(q.rank) in [1, 2]:
				thin = p
		if far != Vector3.INF and thin != Vector3.INF:
			break
	t.ok(far != Vector3.INF, "есть место вдали от воды")
	for id: String in ["keel", "slipway"]:
		var q := ghost.call(id, 9.0, far) as Dictionary
		t.ok(q.bad == Lang.t("Далеко от воды: киль закладывают у берега"), "вдали не ложится: %s" % q.bad)
	if thin != Vector3.INF:
		var q := ghost.call("keel", 9.0, thin) as Dictionary
		t.ok(q.bad != "", "у лужи не ложится: %s" % q.bad)
	else:
		print("    мелкой воды поблизости не нашлось")
	# Приказ издалека: место отряд выбирает у самого берега.
	var s := G.folk.squad
	var was := G.player.global_position
	G.player.global_position = far + Vector3(0, 0.5, 0)
	var bad := s.lay_slip(9.0)
	var at: Vector3 = s.site.slip.at if s.site.has("slip") else Vector3.INF
	t.ok(bad == "" and Slip.look(at, 9.0, 24.0).bad == "", "приказ издалека: стапель у берега, %.0f м отсюда %s" % [G.flat(at - far).length(), bad])
	s.site = {}
	bad = s.lay_keel(8.0)
	t.ok(bad == "" and s.site.has("keel") and Slip.look(s.site.at, 8.0, 24.0).bad == "", "приказ заложить малый киль: у берега %s" % bad)
	if s.site.has("keel"):
		# И оттуда готовое судно докатят до глубины: спуск ищет воду не дальше HAUL.
		var c: Vector3 = s.site.at
		var run_ := 1e9
		for i in 48:
			var d := Vector3(cos(i * TAU / 48.0), 0, sin(i * TAU / 48.0))
			for k in 60:
				var p := c + d * (k + 1) * 1.5
				if G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z) >= Fittings.deep_for(8.0) and G.world.water_level(p.x, p.z) > -900.0:
					run_ = minf(run_, (k + 1) * 1.5)
					break
		t.ok(run_ < Vehicle.HAUL + 4.0, "от киля до глубины %.0f м, скатить можно с %.0f" % [run_, Vehicle.HAUL])
	s.site = {}
	G.player.global_position = was
	# Прежний стапель вдали от воды остаётся годным.
	var c := far
	c.y = G.world.top(c.x, c.z)
	var old := G.build.add("slipway", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.1, 0)), Fittings.SLIP, {"form": "slipway"}, true)
	var k := ghost.call("keel", 9.0, far) as Dictionary
	t.ok(k.bad != Lang.t("Далеко от воды: киль закладывают у берега"), "на старый стапель вдали киль кладут: %s" % k.bad)
	G.build.remove(old)


## Пологий берег: суша, а в 4-12 м от неё глубина.
func _shore(_t: Node) -> Vector3:
	var c := G.player.global_position
	for r in range(10, 420, 7):
		for i in 28:
			var a := i * TAU / 28.0
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			var h := G.world.height(p.x, p.z)
			if h < 0.35 or h > 1.6:
				continue
			for j in 12:
				var d := Vector3(cos(j * TAU / 12.0), 0, sin(j * TAU / 12.0))
				if G.world.height(p.x + d.x * 7.0, p.z + d.z * 7.0) < -0.7 and G.world.height(p.x + d.x * 26.0, p.z + d.z * 26.0) < -2.4:
					var ok := true
					for k in range(3, 24, 3):
						var b := p - d * k
						var was := G.world.height(b.x + d.x * 3.0, b.z + d.z * 3.0)
						if absf(G.world.height(b.x, b.z) - was) > 0.7 or G.world.height(b.x, b.z) < 0.3 or not G.build.structure.near(Vector3(b.x, was, b.z), 5.0).is_empty():
							ok = false
							break
					if ok:
						return Vector3(p.x, h, p.z)
	return Vector3.INF
