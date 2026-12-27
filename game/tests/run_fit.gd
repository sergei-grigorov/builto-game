extends RefCounted
## Оснастка судна на воде: переборка с дверью и перелив, люк, балласт, руль и привод, ванты, трап, мешок, тряпка.

var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.44
	var P := G.player
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 20)
	await t.sec(6.0)
	var v := Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.4), s + Vector3(0, -1.6, 0)))
	v.moored = true
	await t.sec(5.0)
	var k := _part(v, "keel")
	t.ok(v.helm_link() == "" and v.climbs.size() >= 4, "руль связан, вант %d" % v.climbs.size())
	await Y._look(t, v.global_position + Vector3(0, 2.5, 0), v.global_basis * Vector3(20, 9, -14), "f_ship")
	await Y._look(t, v.global_position + Vector3(0, 1.0, 0), v.global_basis * Vector3(6, 3.0, 19), "f_stern")
	P.set_physics_process(true)
	# В трюм, к шпангоуту: переборка с дверью.
	var rib: Build.Piece = null
	for p in v.parts:
		if p.item == "rib" and (rib == null or absf(float(p.data.x) - 4.0) < absf(float(rib.data.x) - 4.0)):
			rib = p
	var kx := func(p: Vector3) -> Vector3: return v.global_transform * k.xf * p
	await _stand(t, v, kx.call(Vector3(float(rib.data.x) - 1.6, 1.6, maxf(0.8, float(rib.data.w) * 0.96 - 1.9))))  # у широкого судна - ближе к борту, рукой достать
	P.bag.slots[0] = {"id": "plank", "n": 20}
	P.bag.slots[8] = {"id": "plank", "n": 20}
	P.bag.slots[9] = {"id": "wedge", "n": 50}
	P.bag.sel = 0
	P.bag.touch()
	Yard.mode["in"] = 2
	await t.aim(kx.call(Vector3(rib.data.x, 2.6, float(rib.data.w) * 0.96)))
	print("    ", t.names(), " стоит ", (v.global_transform * k.xf).affine_inverse() * P.global_position, " шпангоут ", rib.data.x, " полуширина ", rib.data.w, " палуба ", P.deck == v, " в воде ", P.in_water, " луч ", P.acts.hit.get("collider"))
	await t.shot("f_bulk_ghost")
	var tall := Yard._plan_bulk(Yard.ship_of(v.piece_at(P.acts.hit.shape)) if not P.acts.hit.is_empty() and P.acts.hit.collider == v else Yard.Ship.new(), Vector3(rib.data.x, 1.9, 0), true) if false else {}
	await t.do("Поставить")
	await t.sec(0.5)
	var bulk := _part(v, "bulk")
	t.ok(bulk != null, "переборка на палубе: %s" % (bulk.data if bulk else "нет"))
	# Для отсеков ставим переборку от киля.
	var ship := _ship(v)
	for hold: Array in [[0.4, false]]:
		var r := Yard._plan_bulk(ship, Vector3(rib.data.x, 0.4 + Shaped.KEEL.x * 0.5, 0), hold[1])
		if r.has("data"):
			v.attach("plank", r.xf, r.size, r.data)
		else:
			print("    нижняя: ", r)
	await t.sec(0.6)
	t.ok(v.bilge.rooms.size() == 2, "отсеков %d" % v.bilge.rooms.size())
	await t.shot("f_bulk")
	# Вода только в носовом отсеке.
	var fore := v.bilge.rooms[-1]
	fore.water = float(fore.room) * 0.3
	v.bilge.total(v)
	await t.sec(4.0)
	print("    отсеки: ", v.bilge.rooms.map(func(r: Dictionary) -> Array: return [snappedf(r.water, 0.1), snappedf(r.room, 0.1)]), " дифферент ", snappedf(v.global_basis.z.y, 0.02), " y ", snappedf(v.global_position.y, 0.01))
	t.ok(float(v.bilge.rooms[-1].water) > float(v.bilge.rooms[-1].room) * 0.25, "вода держится в своём отсеке")
	t.ok(absf(v.global_basis.z.y) > 0.01, "нос осел: дифферент %.3f" % v.global_basis.z.y)
	await t.shot("f_flood")
	await Y._look(t, v.global_position + Vector3(0, 1.0, 0), v.global_basis * Vector3(24, 6, 0), "f_trim")
	P.set_physics_process(true)
	# Открываем дверь: перелив.
	if bulk:
		await _stand(t, v, kx.call(Vector3(float(rib.data.x) - 1.5, 1.6, 0.9)))
		var was := float(v.bilge.rooms[0].water)
		var top: float = v.bilge.walls[0].top
		print("    переборка до ", top, " двери ", v.bilge.walls[0].doors.size())
		for r in v.bilge.rooms:
			r.water = float(r.room) * 0.95 if r == v.bilge.rooms[-1] else 0.0
		await t.aim(kx.call(Vector3(rib.data.x, float(bulk.data.y0) + 1.0 + 0.15, 0.0)))
		print("    ", t.names())
		if t.has_act("Открыть") >= 0:
			await t.do("Открыть")
		await t.sec(3.0)
		print("    после двери: ", v.bilge.rooms.map(func(r: Dictionary) -> float: return snappedf(r.water, 0.1)), " открыта ", v.parts.filter(func(q: Build.Piece) -> bool: return q.data.get("form", "") == "bulk").map(func(q: Build.Piece) -> Array: return [q.data.y0, q.data.get("door"), q.data.get("open")]), v.bilge.walls, v.bilge.rooms.map(func(r: Dictionary) -> float: return r.level), (v.global_transform * k.xf).origin)
		t.ok(float(v.bilge.rooms[0].water) > was + 0.3, "через дверь хлынуло в соседний отсек")
	# Черпаем.
	# Судно ещё сидит низко после полного носа: пусть всплывёт, иначе вода шла бы через борт и люки быстрее ведра.
	v.flood(0.05)
	await t.till(func() -> bool: return absf(v.linear_velocity.y) < 0.05 and v.water < v._room * 0.06, 12.0)
	await t.sec(4.0)
	v.flood(0.05)
	t.hold("bucket")
	await t.aim(P.global_position + v.global_basis * Vector3(0.3, 0.05, -0.7))  # под ноги, на дно трюма
	print("    ", t.names())
	print("    щели: ", v.bilge.holes)
	v.bilge.holes.clear()
	# Полный трюм накренил, и волна хлещет в пушечные люки быстрее ведра: сперва их задраивают.
	for p in Battery.open_ports(v):
		p.data.open = false
	var tell := func(when: String) -> void:
		var tr := v.global_transform
		print("    ", when, ": вода ", snappedf(v.water, 0.01), " y ", snappedf(v.global_position.y, 0.01), " ход вверх ", snappedf(v.linear_velocity.y, 0.01), " крен ", snappedf(v.global_basis.x.y, 0.001), " дифферент ", snappedf(v.global_basis.z.y, 0.001), " щелей ", v.bilge.holes.size(), " течь ", v.bilge.leaking, " в люки ", snappedf(v.surge.rate, 0.001), " проёмы ", v.surge._list.map(func(q: Array) -> float: return snappedf((tr * (q[0] as Vector3)).y, 0.01)), " волна ", snappedf(G.water.amp, 0.01))
	tell.call("всплыло")
	await t.sec(3.0)
	tell.call("через 3 с")
	var w0 := v.water
	await t.do("Вычерпать", 4)
	t.ok(v.water < w0 - 0.1, "вычерпали %.2f м3" % (w0 - v.water))
	v.flood(0.0)
	# Балласт с борта - крен. Судно качает на волне: меряем в среднем за несколько секунд.
	await t.sec(8.0)
	var roll: float = await _roll(t, v)
	# Галеон тяжёлый: дюжину камней не отличить от качки, кладут три ряда вдоль борта.
	var laid := 0
	for z: float in [2.1, 2.8, 3.5]:
		for x in 18:
			var r := Yard._plan_ballast(_ship(v), Vector3(-6.0 + x * 0.7, 0.6, z))
			if r.has("data"):
				v.attach("stone", r.xf, r.size, r.data)
				laid += 1
	await t.sec(6.0)
	var lean: float = await _roll(t, v)
	print("    крен до ", snappedf(roll, 0.0001), " после ", snappedf(lean, 0.0001), " масса ", int(v.mass), " камней ", laid)
	t.ok(absf(lean - roll) > 0.008, "камни с борта кренят: %.4f" % absf(lean - roll))
	# Люк в борту.
	var pr := Yard._plan_port(_ship(v), Vector3(-0.9, 2.6, 3.0), Vector3(-0.9, 2.6, 6.0))
	if pr.has("data"):
		pr.xf = v.global_transform * k.xf * (_ship(v).xf.affine_inverse() * (pr.xf as Transform3D))
		v.attach("plank", pr.xf, pr.size, pr.data)
		Yard.clear(v.piece_at(_shape_of(v, v.parts[-1])), pr.data)
	else:
		print("    люк: ", pr)
	await t.sec(0.6)
	var port := _part(v, "port")
	t.ok(port != null and v.bilge.holes.size() < 6, "люк врезан, щелей %d" % v.bilge.holes.size())
	if port:
		await Y._look(t, v.global_transform * port.xf.origin, (v.global_transform * port.xf).basis.y * 2.6 + Vector3(0, 0.3, 0), "f_port")
		var d: Dictionary = port.data.duplicate(true)
		d.open = true
		Yard.replace(port, v, d)
		await t.sec(0.5)
		await t.shot("f_port_open")
	P.set_physics_process(true)
	# Ванты: лезем наверх.
	var net := v.climbs.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "net" and int(p.data.get("lvl", 0)) == 0)[0] as Build.Piece
	var lo := v.global_transform * net.xf * ((G.vec(net.data.q[0]) + G.vec(net.data.q[1])) * 0.5)
	var out := (lo - v.global_position) * Vector3(1, 0, 1)
	P.global_position = lo - out.normalized() * 1.0 - Vector3(0, 0.2, 0)  # руслень вынесен за борт: стоим на палубе
	P.deck = v
	P._was_deck = v.global_transform
	P.reset_physics_interpolation()
	await t.sec(0.3)
	var y0 := P.global_position.y
	P.yaw = atan2(-out.x, -out.z)
	P.pitch = 0.5
	P.stick = Vector2(0, -1)
	for i in 14:
		await t.sec(0.5)
		if i == 5:
			await t.shot("f_climb")
	P.stick = Vector2.ZERO
	print("    лезли от ", snappedf(y0, 0.1), " до ", snappedf(P.global_position.y, 0.1), " держится ", P.climbing)
	t.ok(P.global_position.y > y0 + 3.0, "по вантам поднялся на %.1f м" % (P.global_position.y - y0))
	await t.shot("f_top")
	# Пробоина у привода и мешок.
	var hit := Vector3.INF
	for q in v.parts:
		if q.data.get("form", "") == "skin" and int(q.data.side) == 1 and int(q.data.row) == 2 and float(q.data.at[0]) < 1.0 and float(q.data.at[1]) > -1.0:
			hit = v.global_transform * q.xf.origin
	v.breach(hit, 0.45)
	await t.sec(1.0)
	var area := 0.0
	for h in v.bilge.holes:
		area += h.w
	var bag := Yard._plan_bag(_ship(v), _ship(v).xf.affine_inverse() * hit)
	t.ok(bag.has("data"), "мешок находит пробоину: %s" % bag.get("why", bag.get("bad", "")))
	if bag.has("data"):
		v.attach("sandbag", bag.xf, bag.size, bag.data)
	await t.sec(0.6)
	var left := 0.0
	for h in v.bilge.holes:
		left += h.w
	print("    дыра ", snappedf(area, 0.01), " -> ", snappedf(left, 0.01), " м2")
	t.ok(left < area * 0.75, "мешок закрыл часть дыры")
	# Привод руля.
	for q in v.rig.lines.duplicate():
		if q.data.role == "steer":
			v.breach(v.global_transform * v.rig.end(q, "b"), 0.3)
	await t.sec(0.5)
	t.ok(v.helm_link() != "", "перебитый привод: " + v.helm_link())


func _part(v: Vehicle, form: String) -> Build.Piece:
	for p in v.parts:
		if p.data.get("form", "") == form:
			return p
	return null


func _shape_of(v: Vehicle, p: Build.Piece) -> int:
	return v.shape_owner_get_shape_index(p.owner_id, 0)


func _ship(v: Vehicle) -> Yard.Ship:
	Yard.touch()
	return Yard.ship_of(v.piece_at(_shape_of(v, _part(v, "keel"))))


func _stand(t: Node, v: Vehicle, p: Vector3) -> void:
	var P := G.player
	P.set_physics_process(true)
	P.global_position = p
	P.velocity = Vector3.ZERO
	P.deck = v
	P._was_deck = v.global_transform
	P.reset_physics_interpolation()
	await t.sec(1.0)


## Вытянуть судно на стапель и снова спустить.
func dry(t: Node) -> void:
	pass


## Крен в среднем за шесть секунд.
func _roll(t: Node, v: Vehicle) -> float:
	var s := 0.0
	for i in 60:
		s += v.global_basis.x.y
		await t.sec(0.1)
	return s / 60.0
