extends RefCounted
## Пушка на плоту и не на лодке (b, g), приказ отряду связать плот (o), волна в открытые пушечные люки (w).

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gow"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	if only.contains("g"):
		await _gun()
	if only.contains("o"):
		await _order()
	if only.contains("w"):
		await _wave()


## Чистая вода поглубже: середина и радиус без берега.
func _water(deep: float, r: float, sea := false) -> Vector3:
	for i in 9000:
		var p := G.player.global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 10.0
		var ok := true
		for k in 9:
			var q := p + (Vector3(cos(k * TAU / 8), 0, sin(k * TAU / 8)) * r if k < 8 else Vector3.ZERO)
			var l := G.world.water_level(q.x, q.z)
			if l < -900.0 or l - G.world.height(q.x, q.z) < deep or sea and absf(l) > 0.01:
				ok = false
				break
		if ok:
			return Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	return Vector3.INF


func _logs(n: int) -> Array:
	var out := []
	for i in n:
		out.append({"id": "log", "n": 1})
	return out


func _gun() -> void:
	var o := _water(1.4, 12.0)
	var P := G.player
	P.set_physics_process(false)
	P.global_position = o + Vector3(0, 7, 9)
	await T.sec(7.0)
	var v := Rafting.launch(_logs(9), Transform3D(Basis.IDENTITY, o + Vector3(0, 0.2, 0)))
	var small := Rafting.launch(_logs(4), Transform3D(Basis.IDENTITY, o + Vector3(6, 0.2, 0)))
	var boat := Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, o + Vector3(-7, 0.3, 0)))
	await T.sec(5.0)
	var log := v.parts[0]
	T.ok(RaftGun.refuse(_seen(v, log)) == "", "на плот из девяти брёвен пушка встаёт")
	T.ok(RaftGun.refuse(_seen(small, small.parts[0])) != "", "на связку из четырёх - нет: %s" % RaftGun.refuse(_seen(small, small.parts[0])))
	var deck: Build.Piece = boat.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") in ["skin", "deck", "keel"])[0]
	T.ok(RaftGun.refuse(_seen(boat, deck)) != "", "на шлюпку - нет: %s" % RaftGun.refuse(_seen(boat, deck)))
	var plan := {"xf": Transform3D(Basis.IDENTITY, boat.global_position), "size": Vector3.ONE, "target": _seen(boat, deck)}
	T.ok(G.build.check({"id": "cannon", "n": 1}, plan) == RaftGun.refuse(_seen(boat, deck)), "и примерка говорит то же")
	var was := await _float(v)
	var kg := v.mass
	RaftGun.mount(v, Vector3(0, RaftOrder.top(v), 0), 0.0)
	var now := await _float(v)
	T.ok(v.mass > kg + 500.0 and now < was - 0.04 and not v.sunk, "плот просел: было %.2f, стало %.2f м, весит %d вместо %d кг" % [was, now, int(v.mass), int(kg)])
	T.ok(RaftGun.refuse(_seen(v, log)) != "", "вторая пушка на девять брёвен не встанет")
	var b := Rafting.burden(v)
	print("    груз %d из %d кг" % [b.x, b.y])
	var at := v.global_position
	var f := -v.global_basis.z
	RaftGun.recoil(v, v.global_transform * RaftGun.guns(v)[0].xf.origin, f)
	await T.sec(0.4)
	var back := v.linear_velocity.dot(-f)
	var tip := v.global_basis.y.angle_to(Vector3.UP)
	await T.sec(3.0)
	var gone := (v.global_position - at).dot(-f)
	T.ok(back > 0.25 and gone > 0.4, "отдача толкнула: %.2f м/с, отъехал на %.1f м, накренился на %d°" % [back, gone, int(rad_to_deg(tip))])
	T.ok(v.global_basis.y.y > 0.9 and RaftGun.guns(v).size() == 1, "не опрокинулся")
	# Перегруз: сидит ниже.
	var low := now
	for i in 4:
		v.attach("lashed", v.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.6 * (i % 2 * 2 - 1), 0.4, 0.8 * (i / 2 * 2 - 1))), Vector3(0.5, 0.5, 0.5), {"st": {"id": "stone", "n": 40}, "ropes": 0})
	now = await _float(v)
	T.ok(now < low - 0.03, "перегруженный сидит ещё ниже: %.2f против %.2f, груз %s" % [now, low, Rafting.burden(v)])
	var d: Dictionary = bytes_to_var(var_to_bytes(v.save()))
	T.ok(str(d).contains("cannon"), "пушка на плоту пишется в сохранение")
	for q: Vehicle in [v, small, boat]:
		q.lost = true
		q.queue_free()
	P.set_physics_process(true)


## Как высоко сидит на гладкой воде: среднее за несколько секунд.
func _float(v: Vehicle) -> float:
	var s := 0.0
	for i in 24:
		G.water.amp = 0.0
		await T.sec(0.4)
		if i >= 12:
			s += (v.global_position.y - G.water.level(v.global_position)) / 12.0
	return s


func _seen(v: Vehicle, p: Build.Piece) -> Build.Piece:
	var q := Build.Piece.new()
	q.item = p.item
	q.xf = v.global_transform * p.xf
	q.size = p.size
	q.data = p.data
	q.v = v
	return q


func _order() -> void:
	var F := G.folk
	var P := G.player
	var s := F.squad
	var w := Vector3.INF
	for i in 3000:
		var p := P.global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 9.0
		if Exodus.land(p.x, p.z) and Squad.bank_of(p, 9.0) != Vector3.INF:
			w = Vector3(p.x, G.world.top(p.x, p.z), p.z)
			break
	P.set_physics_process(false)
	P.global_position = w + Vector3(0, 9, 0)
	await T.sec(6.0)
	s.mates.clear()
	s.depot = w
	s.store = {"log": 30, "rope": 4, "bread": 30}
	var cr: RefCounted = load("res://tests/run_crossing.gd").new()
	cr.T = T
	cr._hire(s, 3, w)
	await T.sec(1.0)
	T.ok(RaftOrder.lay(s, true) != "", "пушки нет - отказ: %s" % RaftOrder.lay(s, true))
	var before: Array = G.game.vehicles.get_children()
	T.ok(RaftOrder.lay(s, false) == "", "плот заказан")
	s.order({}, "raft", true)
	var drawn := false
	Engine.time_scale = 3.0
	for i in 200:
		await T.sec(1.0)
		G.sky.time = 3.36
		if i == 6:
			var d: Dictionary = bytes_to_var(var_to_bytes(RaftOrder.save(s)))
			T.ok(RaftOrder.load_(d).get("gun", true) == false, "начатый плот пишется в сохранение")
		drawn = drawn or is_instance_valid(s.plot.get("node"))
		if s.plot.is_empty():
			break
	var made: Array = G.game.vehicles.get_children().filter(func(n: Node) -> bool: return not n in before)
	T.ok(drawn and made.size() == 1 and (made[0] as Vehicle).is_raft() and (made[0] as Vehicle).parts.size() == RaftOrder.PLAIN, "связали бревно за бревном, стоит у берега: %d" % made.size())
	T.ok(s.count("log") == 30 - RaftOrder.PLAIN and s.count("rope") == 3, "ушло брёвен %d, верёвок %d" % [30 - s.count("log"), 4 - s.count("rope")])
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job != "raft"), "дело кончено")
	s.add("cannon", 1)
	T.ok(RaftOrder.lay(s, true) == "", "плот с пушкой заказан")
	s.order({}, "raft", true)
	for i in 260:
		await T.sec(1.0)
		G.sky.time = 3.36
		if s.plot.is_empty():
			break
	Engine.time_scale = 1.0
	made = G.game.vehicles.get_children().filter(func(n: Node) -> bool: return not n in before and n is Vehicle and not RaftGun.guns(n).is_empty())
	T.ok(made.size() == 1 and s.count("cannon") == 0, "плот с пушкой у берега")
	if made.size() == 1:
		await T.sec(4.0)
		var v: Vehicle = made[0]
		var low := -INF
		for p in v.parts:
			for e: float in [-0.5, 0.5]:
				var q := v.global_transform * (p.xf * Vector3(p.size.x * e, 0, 0))
				low = maxf(low, G.world.top(q.x, q.z) - q.y + 0.1)
		T.ok(low < 0.05, "весь на воде, не в песке (%.2f м)" % low)
		T.ok(v.global_basis.y.y > 0.93 and v._afloat, "держится на воде ровно: наклон %d°" % int(rad_to_deg(v.global_basis.y.angle_to(Vector3.UP))))
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			F.people.erase(q)
			q.queue_free()
	s.mates.clear()
	P.set_physics_process(true)


func _wave() -> void:
	var o := _water(5.0, 45.0, true)
	T.ok(o != Vector3.INF, "море нашлось")
	var P := G.player
	P.set_physics_process(false)
	P.global_position = o + Vector3(0, 12, 20)
	await T.sec(7.0)
	var v := Shipwright.spawn("galleon", Transform3D(Basis.IDENTITY, o + Vector3(0, 1.0, 0)))
	await T.sec(14.0)
	var ports := Battery.ports(v)
	T.ok(ports.size() > 3, "пушечных люков: %d" % ports.size())
	v.moored = true
	var lift := 1e9
	for p in ports:
		var q := v.global_transform * (p.xf * _mid(p))
		lift = minf(lift, q.y - G.world.water_level(q.x, q.z))
	print("    середина нижнего люка над водой: %.2f м" % lift)
	var got := {}
	for open: bool in [false, true]:
		for p in ports:
			p.data.open = open
		v.flood(0.0)
		G.water.amp = 0.10
		await T.sec(1.0)
		v.flood(0.0)
		for i in 12:
			await T.sec(0.5)
			G.water.amp = 0.10
		got["calm%d" % int(open)] = v.water
		v.flood(0.0)
		var over := -INF  # на сколько волна у борта поднималась над кромкой люка; у самого борта она встаёт ещё в 1 + RISE раза выше
		var tilt := 0.0
		for i in 200:
			await T.sec(0.1)
			G.water.amp = 0.14 + 2.2 * 0.62  # как в настоящий шторм, см. Sky
			tilt = maxf(tilt, rad_to_deg(v.global_basis.y.angle_to(Vector3.UP)))
			for q: Array in v.surge._list:
				var lip: Vector3 = v.global_transform * (q[0] as Vector3)
				over = maxf(over, G.water.wave(lip.x, lip.z) * (1.0 + Surge.RISE) - (lip.y - G.world.water_level(lip.x, lip.z)))
		if open:
			print("    шторм: открытых люков в счёте %d, гребень у борта над кромкой %.2f м, крен до %.1f, отсеков %d, трюм %.0f м3" % [v.surge._list.size(), over, tilt, v.bilge.rooms.size(), v._room])
		got["storm%d" % int(open)] = v.water
		for i in 24:
			G.water.amp = 0.32
			await T.sec(0.5)
			if i == 8:
				v.flood(0.0)  # раскачка после шторма улеглась
		got["fresh%d" % int(open)] = v.water
	print("    вода ", got)
	T.ok(got.calm1 < 0.05, "в тихую воду открытые люки не текут: %.3f" % got.calm1)
	T.ok(got.fresh1 < 0.1, "в свежую погоду тоже: %.3f" % got.fresh1)
	T.ok(got.storm0 < 0.05, "в шторм задраенные не текут: %.3f" % got.storm0)
	T.ok(got.storm1 > got.storm0 + 0.3, "в шторм через открытые прибывает: %.2f м3" % got.storm1)
	P.set_physics_process(true)


func _mid(p: Build.Piece) -> Vector3:
	var e: Array = p.data.e
	var c := Vector3.ZERO
	for i in range(0, e.size(), 3):
		c += Vector3(e[i], e[i + 1], e[i + 2]) * 3.0 / e.size()
	return c
