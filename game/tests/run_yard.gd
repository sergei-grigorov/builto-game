extends RefCounted
## Верфь: из кучи брёвен - киль и шпангоуты, обводы, обшивка поясами, палуба, мачта на киле, подрубка, пробоина, спуск.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	P.bag.slots[20] = {"id": "axe_iron", "n": 1}
	var home := await _flat(t)
	# Куча брёвен - киль.
	await t.put(home + Vector3(0, 0.3, 3.0))
	t.hold("")
	for i in 3:
		G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis(Vector3.UP, PI * 0.5), home + Vector3(i * 0.4 - 0.4, 0.5, 0)), Vector3.ZERO)
	await t.sec(1.5)
	var top: LooseItem = null
	for q: Node in G.loose.get_children():
		if q is LooseItem and (q as LooseItem).st.id == "log" and (top == null or (q as LooseItem).global_position.z > top.global_position.z):
			top = q
	await t.aim(top.global_position)
	print("    ", t.names())
	await t.shot("y_heap")
	P.acts.press(t.has_act("Сделать киль"))
	P.acts.release()
	await t.sec(0.75)
	await t.shot("y_cloud")
	await t.sec(2.5)
	var keel: LooseItem = null
	for q: Node in G.loose.get_children():
		if q is LooseItem and (q as LooseItem).st.id == "keel":
			keel = q
	t.ok(keel != null and absf(keel.size().x - 10.0) < 0.1, "из трёх брёвен вышел киль: %s м" % (G.fmt(keel.size().x) if keel else "нет"))
	await t.shot("y_keel_loose")
	if keel:
		keel.queue_free()
	# Киль на землю.
	P.bag.slots[0] = {"id": "keel", "n": 1, "l": 10.0}
	P.bag.sel = 0
	P.bag.touch()
	await t.put(home + Vector3(0, 0.3, 3.2))
	await t.aim(home + Vector3(0, 0.0, 0.6))
	print("    ", t.names())
	t.ok(await t.do("Поставить"), "киль встал")
	await t.sec(0.5)
	var kp: Build.Piece = _find("keel")[0]
	print("    киль опор ", kp.data.get("legs"), " y ", kp.xf.origin.y - home.y)
	# Шпангоуты: первый посередине.
	var xs: Array[float] = [0.0, 1.5, -1.5, 3.0, -3.0, 4.2, -4.75]
	for x in xs:
		P.bag.slots[0] = {"id": "rib", "n": 1, "k": 4 if absf(x) < 4.0 else 6}
		P.bag.touch()
		var at: Vector3 = kp.xf * Vector3(x, 0.1, 0)
		var by := at + kp.xf.basis.z * 2.3
		await t.put(t.ground(by.x, by.z) + Vector3(0, 0.05, 0))
		await t.sec(0.35)
		await t.aim(at)
		var n := _find("rib").size()
		await t.do("Поставить")
		if _find("rib").size() == n:
			print("    шпангоут ", x, ": ", t.names(), " луч ", P.acts.hit.get("collider"), P.acts.hit.get("position"), " цель ", at, " деталь ", G.build.piece_at(P.acts.hit.collider, P.acts.hit.shape) if P.acts.hit.has("collider") else null)
		if x == 0.0:
			kp = _find("keel")[0]
	await t.sec(1.0)
	kp = _find("keel")[0]
	var ribs := _find("rib")
	t.ok(ribs.size() == xs.size(), "шпангоутов встало %d из %d" % [ribs.size(), xs.size()])
	var w := {}
	for r: Build.Piece in ribs:
		w["%.1f" % float(r.data.x)] = [r.data.w, r.data.h, r.data.top[0]]
	print("    обводы ", w, " поясов ", kp.data.get("n"), " нос ", kp.data.get("rise"))
	t.ok(ribs.size() == xs.size() and float(w.values().map(func(q: Array) -> float: return q[0]).min()) < float(w["0.0"][0]) * 0.86, "к носу сужается: %s и %s" % [w.get("4.2"), w.get("0.0")])
	await _around(t, kp, "y_ribs")
	# Обшивка: одна доска, потом пояс, потом всё.
	P.bag.slots[0] = {"id": "plank", "n": 20}
	P.bag.slots[10] = {"id": "wedge", "n": 50}
	P.bag.touch()
	var ship := Yard.ship_of(kp)
	var p0 := ship.xf * Yard._bend(ship, 3, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, 2.5, ship.rows()))
	var by := p0 + kp.xf.basis.z * 1.7
	await t.put(t.ground(by.x, by.z) + Vector3(0, 0.05, 0))
	await t.sec(0.4)
	await t.aim((Yard.ship_of(kp).xf * Vector3(ship.stations[3].x, 0.7, float(ship.stations[3].w) * 0.95)))
	print("    ", t.names())
	await t.shot("y_skin_ghost")
	t.ok(await t.do("Обшить"), "доска легла")
	await t.sec(0.3)
	t.ok(_find("plank").size() == 1, "досок %d" % _find("plank").size())
	await t.aim((ship.xf * Vector3(ship.stations[3].x, 0.7, float(ship.stations[3].w) * 0.95)))
	t.ok(await t.do("Весь пояс"), "пояс")
	await t.sec(0.6)
	print("    после пояса ", _find("plank").size())
	await _around(t, kp, "y_belt")
	_fill(kp, false)
	await t.sec(2.0)
	var n0 := _find("plank").size()
	print("    обшивка целиком: ", n0)
	await _around(t, kp, "y_skin")
	# Палуба изнутри.
	_deck(kp, 0.95)
	await t.sec(1.5)
	await _around(t, kp, "y_deck")
	t.ok(_find("plank").size() > n0, "палуба легла: %d" % (_find("plank").size() - n0))
	# Мачта сквозь палубу на киль.
	P.bag.slots[0] = {"id": "mast", "n": 1, "l": 8.0}
	P.bag.touch()
	var on: Vector3 = kp.xf * Vector3(0.6, 1.2, 0.2)
	await t.put(kp.xf * Vector3(-1.0, 1.15, 0.0))
	await t.aim(on)
	print("    ", t.names())
	t.ok(await t.do("Поставить"), "мачта")
	await t.sec(0.6)
	var m := _find("mast")
	t.ok(m.size() == 1 and absf((kp.xf.affine_inverse() * (m[0] as Build.Piece).xf.origin).y - 4.15) < 0.1, "мачта стоит на киле: низ %s" % ((kp.xf.affine_inverse() * (m[0] as Build.Piece).xf.origin).y - 4.0 if not m.is_empty() else "нет"))
	await _around(t, kp, "y_mast")
	# Подрубка носового: он выше соседа.
	t.hold("axe_iron")
	var tall: Build.Piece = null
	for r: Build.Piece in _find("rib"):
		if absf(float(r.data.x) + 4.75) < 0.4:
			tall = r
	if tall:
		var lv := Yard.trim_level(tall, tall.xf * Vector3(0, -tall.size.y * 0.5 + 1.75, float(tall.data.w)))
		print("    подрубка ", lv)
	# Штурвал и спуск.
	G.build.add("helm", kp.xf * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-3.6, 1.1 + 0.7, 0)), Vector3(0.5, 1.4, 0.3), {}, true)
	await t.sec(1.0)
	var parts := 0
	for p: Build.Piece in G.build.parts.values():
		if p.folk == 0:
			parts += 1
	var v := lift(kp)
	print("    судов ", G.game.vehicles.get_children().map(func(n: Node) -> String: return "%s %d" % [n.folk, n.parts.size()]))
	await t.sec(1.0)
	t.ok(v != null and v.parts.size() >= parts - 1, "судно собрано: деталей %d из %d" % [v.parts.size() if v else 0, parts])
	if v == null:
		return
	print("    объём ", snappedf(v._room, 0.1), " масса ", int(v.mass), " длина ", snappedf(v._len, 0.1), " ширина ", snappedf(v._wide, 0.1))
	t.ok(v._room > 6.0, "корпус держит воздух: %s м3" % G.fmt(v._room))
	# На воду.
	var s := _sea()
	v.global_position = s + Vector3(0, 0.8, 0)
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	await t.put(s + Vector3(-8, 3, 10))
	P.set_physics_process(false)
	await t.sec(8.0)
	print("    на плаву: y ", snappedf(v.global_position.y, 0.01), " наклон ", snappedf(v.global_basis.y.y, 0.01), " вода ", snappedf(v.water, 0.01), " из ", snappedf(v._room, 0.1))
	t.ok(v.global_basis.y.y > 0.93 and v.water < 0.2, "судно на ровном киле и сухое")
	await _look(t, v.global_position + Vector3(0, 1.5, 0), Vector3(9, 3.5, 9), "y_float")
	await t.sec(12.0)
	t.ok(v.global_basis.y.y > 0.93, "и через двадцать секунд стоит прямо: %.2f" % v.global_basis.y.y)
	# Пробоина.
	var hitp: Build.Piece = null
	for q in v.parts:
		if q.data.get("form", "") == "skin" and int(q.data.row) == 2 and int(q.data.side) == 1 and (hitp == null or absf(q.xf.origin.z) < absf(hitp.xf.origin.z)):
			hitp = q
	var at := v.global_transform * hitp.xf.origin
	var was := v.parts.size()
	for q in v.parts.duplicate():
		if q.data.get("form", "") == "skin":
			Yard.breach(q, v, at, 0.55)
	await t.sec(1.0)
	print("    пробоина: деталей ", was, " -> ", v.parts.size(), " объём ", snappedf(v._room, 0.1))
	await _look(t, at, (v.global_basis * Vector3(0, 0, 1) if false else (at - v.global_position) * Vector3(1, 0, 1)).normalized() * 4.0 + Vector3(0, 0.8, 0), "y_hole")
	var t0 := Time.get_ticks_msec()
	for i in 60:
		await t.sec(1.0)
		if i in [6, 18, 34]:
			await _look(t, v.global_position + Vector3(0, 1.0, 0), Vector3(9, 3.5, 9), "y_sink%d" % i)
		if v.sunk:
			break
	print("    за ", (Time.get_ticks_msec() - t0) / 1000, " с: вода ", snappedf(v.water, 0.1), " y ", snappedf(v.global_position.y, 0.1), " утонуло ", v.sunk)
	t.ok(v.water > 0.5 or v.sunk, "в пробоину идёт вода")


func _find(item: String) -> Array:
	return G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.item == item and p.folk == 0)


## Обшить всё, что обшивается: как если бы игрок прошёл все пояса.
func _fill(kp: Build.Piece, _x: bool) -> void:
	for side: float in [-1.0, 1.0]:
		for j in 30:
			Yard.touch()
			var s := Yard.ship_of(kp)
			for i in s.stations.size() - 1:
				var r := Yard.skin_at(s, i, side, j, (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5)
				if not r.is_empty():
					r.data.pegs = 1
					G.build.add("plank", r.xf, r.size, r.data)
	for j in 30:
		Yard.touch()
		var s := Yard.ship_of(kp)
		if not Yard.transom(s):
			break
		var r := Yard._plan_transom(s, Vector3(0, j * 0.2, 0))
		if r.bad != "":
			break
		r.data.pegs = 1
		G.build.add("plank", r.xf, r.size, r.data)
	Yard.touch()


func _deck(kp: Build.Piece, y: float) -> void:
	Yard.touch()
	var s := Yard.ship_of(kp)
	var m := Yard.strips(s)
	for i in s.stations.size() - 1:
		for j in m:
			var r := Yard.deck_at(s, i, y, j, m, float(s.stations[i].x) + 0.2)
			if not r.is_empty():
				r.data.pegs = 1
				G.build.add("plank", r.xf, r.size, r.data)
	Yard.touch()


func _around(t: Node, kp: Build.Piece, name: String) -> void:
	await _look(t, kp.xf.origin + Vector3(0, 1.0, 0), kp.xf.basis.z * 6.5 + kp.xf.basis.x * 6.0 + Vector3(0, 2.6, 0), name)


func _look(t: Node, at: Vector3, off: Vector3, name: String) -> void:
	var P := G.player
	P.set_physics_process(false)
	var eye := at + off
	eye.y = maxf(eye.y, G.world.height(eye.x, eye.z) + 1.5)
	P.global_position = eye - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := at - eye
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(0.4)
	await t.shot(name)
	P.set_physics_process(true)


func _flat(t: Node) -> Vector3:
	var home := G.player.global_position
	for i in 600:
		var q := home + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 5.0
		var h := G.world.height(q.x, q.z)
		if h < 2.0:
			continue
		var bad := 0.0
		for k in 12:
			var e := q + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * 6.0
			bad = maxf(bad, absf(G.world.height(e.x, e.z) - h))
		if bad < 0.22:
			home = Vector3(q.x, h, q.z)
			break
	await t.put(home + Vector3(0, 1.0, 0))
	await t.sec(3.0)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(home) < 16.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.sec(1.0)
	return Vector3(home.x, G.world.top(home.x, home.z), home.z)


func _sea() -> Vector3:
	for r in range(6, 200):
		for i in 16:
			var a := i * TAU / 16.0
			var p := G.player.global_position + Vector3(cos(a), 0, sin(a)) * r * 16.0
			var ok := true
			for k in 9:
				var q := p + (Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * 12.0 if k < 8 else Vector3.ZERO)
				ok = ok and G.world.height(q.x, q.z) < -5.0
			if ok:
				return Vector3(p.x, 0, p.z)
	return Vector3.ZERO


## Готовый корпус сразу в судно, без стапеля.
func lift(q: Build.Piece) -> Vehicle:
	var ids: Array[int] = []
	for id in G.build.structure.cluster(q.id, Slip.LIMIT):  # как при настоящем спуске: у линкора за восемь тысяч деталей
		ids.append(id)
	return Vehicle.from_pieces(ids, null)
