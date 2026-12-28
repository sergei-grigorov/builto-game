extends RefCounted
## Как жители ходят и спят: перешагивают бревно, обходят штабель и стройку, не висят в воздухе, ночью лежат дома лицом вверх.
## run_walk.gd <сид> [буквы частей: r обход на бумаге, l бревно, p куча, h стройка, i внутри стен, s ночь, g ночь без дома, m ночь отряда]


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "rlphisgm"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 5.0)
	var v := {}
	for q in G.folk.around(G.player.global_position, 14):
		if q.style == "wood" and not q.has("empty") and not Fate.holds(q):
			Ages.hurry(q)
			if (q.done as Array).size() > 4 and int(q.pop) > 3 and Ages.room(q) and load("res://tests/run_towns.gd").places(q, 2, false):
				v = q
				break
	if v.is_empty():
		t.ok(false, "нет деревни из брёвен")
		return
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.stand(t.ground(v.p.x - 9, v.p.z - 5) + Vector3(0, 0.6, 0))
	t.ok(await t.till(func() -> bool: return v.get("crew") != null and _men(v).size() > 3, 40.0), "жители на месте: %d" % _men(v).size())
	if int(v.pop) < 8:
		v.pop = 8  # на хуторе строят втроём: дом за две минуты не поднять
		G.folk._people(v)
	v.queue.clear()
	v.erase("site")
	v.stage = ""
	v.work = -500.0
	if "r" in only:
		_routes(t, v)
	if "l" in only:
		await _log(t, v)
	if "p" in only:
		await _heap(t, v)
	if "h" in only:
		await _site(t, v)
	if "i" in only and not "h" in only:
		await _inside(t, v)
	if "s" in only:
		await _night(t, v, false)
	if "g" in only:
		await _night(t, v, true)
	if "m" in only:
		await _camp(t, v)


func _men(v: Dictionary) -> Array:
	return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and not q.guest)


func _one(v: Dictionary, no: Array = []) -> Person:
	for q: Person in _men(v):
		if not q.kid and q.brain == null and not q in no:
			return q
	return null


## Обход на бумаге: с любого места вокруг деревни к каждой двери. Путь прикидывают заново каждые несколько шагов, как живой житель, и он должен
## сойтись, а не кружить между двумя домами.
func _routes(t: Node, v: Dictionary) -> void:
	if (v.queue as Array).is_empty():
		G.folk.force = "house"
		for i in 4:
			if (v.queue as Array).is_empty():
				G.folk._start_next(v)
		(v.crew as Crew).begin(v.done[-1], true)
	var all := []
	for k in 12:
		all = Route.yards(v, v.fire)
	var doors := []
	for d: Vector3 in G.folk.dwellings(v):
		var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
		if not g.is_empty():
			doors.append(g.way[-1])
	var n := 0
	var bad := []
	var most := 0.0
	for k in 60:
		var a := k * 2.4
		var from: Vector3 = v.fire + Vector3(cos(a), 0, sin(a)) * (3.0 + k * 0.4)
		if all.any(func(r: Array) -> bool: return Route.gap(r, from) < 0.3):
			continue
		for to: Vector3 in doors:
			n += 1
			var p := from
			var way := 0.0
			var path := Route.around(p, to, all)
			var part := 0.0
			var turn := 1 + (k % 5)
			var trace := []
			while way < 160.0 and G.flat(p - to).length() > 0.8:
				if part > 1.0 + turn * 0.7:
					part = 0.0
					path = Route.around(p, to, all)
				while path.size() > 1 and G.flat(path[0] - p).length() < 0.55:
					path.remove_at(0)
				var step := ((path[0] - p) * Vector3(1, 0, 1)).limit_length(0.2)
				p += step
				way += maxf(step.length(), 0.01)
				part += maxf(step.length(), 0.01)
				if way > 150.0:
					trace.append([p, path.size()])
			most = maxf(most, way / maxf(4.0, G.flat(from - to).length()))
			if way >= 160.0:
				bad.append([from, to, trace.slice(0, 40).map(func(e: Array) -> Array: return [snapped((e[0] as Vector3).x - v.fire.x, 0.1), snapped((e[0] as Vector3).z - v.fire.z, 0.1), e[1]])])
	# Вплотную к стройке и к домам: ни одна прямая не режет стен.
	var cut := 0
	for r: Array in all.slice(0, 6):
		for k in 400:
			var pts := []
			for e in 2:
				var a := float(hash([k, e])  % 6283) / 1000.0
				var d := Vector3(cos(a), 0, sin(a)) * 9.0
				var p: Vector3 = (r[3] as Transform3D) * d
				var o := Route.outside(r, (r[3] as Transform3D).origin.lerp(p, float(hash([e, k]) % 100) / 100.0), 0.05 + float(hash([k, e, 1]) % 100) / 80.0)
				pts.append(o)
			var p: Vector3 = pts[0]
			for q in Route.around(pts[0], pts[1], all):
				if Route.crosses(r, p, q, -0.2):
					cut += 1
					if cut < 5:
						print("    режет: ", r[0] * pts[0], " -> ", r[0] * pts[1], " запас ", Route.gap(r, pts[0]), " ", Route.gap(r, pts[1]), " путь ", Array(Route.around(pts[0], pts[1], all)).map(func(e: Vector3) -> Vector3: return r[0] * e), " соседи ", all.map(func(o: Array) -> float: return snappedf(minf(Route.gap(o, pts[0]), Route.gap(o, pts[1])), 0.01)), " след ", r[1], " ", r[2])
					break
				p = q
	t.ok(cut == 0, "от самой стены путь не режет дом: %d раз" % cut)
	var t0 := Time.get_ticks_usec()
	for k in 200:
		Route.around(v.fire + Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * (6.0 + k * 0.1), doors[k % doors.size()], all)
	print("    один путь %.2f мс" % ((Time.get_ticks_usec() - t0) / 200000.0))
	t.ok(n > 30 and bad.is_empty(), "обход домов сходится: путей %d, не дошли %d, крюк не больше %.1f" % [n, bad.size(), most])
	for b: Array in bad.slice(0, 3):
		print("    из ", b[0] - v.fire, " к ", b[1] - v.fire, " кружит ", b[2])
	if not bad.is_empty():
		for r: Array in all:
			print("    след ", (r[3] as Transform3D).origin - v.fire, " ", r[1], " ", r[2], " поворот ", (r[3] as Transform3D).basis.get_euler().y)


## Прямая дорожка без домов и деревьев рядом с огнём: [откуда, куда].
func _lane(t: Node, v: Dictionary, long: float) -> Array:
	var all := Route.yards(v, v.fire)
	for k in 10:
		all = Route.yards(v, v.fire)
	for r: float in [6.5, 8.0, 10.0, 13.0, 16.0]:
		for k in 24:
			var a := k * TAU / 24.0
			var c: Vector3 = v.fire + Vector3(cos(a), 0, sin(a)) * r
			var d := Vector3(-sin(a), 0, cos(a)) * long * 0.5
			var p: Vector3 = t.ground(c.x - d.x, c.z - d.z)
			var q: Vector3 = t.ground(c.x + d.x, c.z + d.z)
			if absf(p.y - q.y) > 0.7 or all.any(func(e: Array) -> bool: return Route.crosses(e, p, q, 1.3)):
				continue
			var free := true
			for w: float in [-0.9, 0.0, 0.9]:
				var s := Vector3(cos(a), 0, sin(a)) * w + Vector3(0, 0.45, 0)
				free = free and G.ray(p + s, q + s, G.SOLID | G.LAYER_LOOSE).is_empty()
			if free:
				return [p, q]
	return []


## Послать жителя из a в b и смотреть за ним каждый шаг. see(житель) зовётся, пока он не дойдёт. Отдаёт дошедшего, null - никто.
## Деревня живёт своей жизнью: его могут позвать по делу (тогда идёт заново) или послать к игроку с разговором (тогда идёт другой).
func _send(t: Node, v: Dictionary, a: Vector3, b: Vector3, see: Callable, limit := 30.0) -> Person:
	var busy := []
	for turn in 6:
		var q := _one(v, busy)
		if q == null:
			print("    послать некого: занятых %d из %d" % [busy.size(), _men(v).size()])
			return null
		var got: String = await _walked(t, q, a, b, see, limit)
		if got == "дошёл":
			return q
		if got == "не дошёл":
			return null
		if got == "занят":
			busy.append(q)
	return null


func _walked(t: Node, q: Person, a: Vector3, b: Vector3, see: Callable, limit: float) -> String:
	q._drop_steps()
	q._way.clear()
	q._path.clear()
	q._get_up()
	q.global_position = a + Vector3(0, 0.1, 0)
	q.velocity = Vector3.ZERO
	q._yaw = atan2(a.x - b.x, a.z - b.z)
	q._meet = 1000.0
	q._go(b)
	q._t = 200.0
	var t0 := Time.get_ticks_msec()
	var trace := []
	while Time.get_ticks_msec() - t0 < limit * 1000.0:
		await t.get_tree().physics_frame
		if q.brain != null or not q._steps.is_empty():
			print("    %s позвали: разум %s %s, дело %s" % [q.pname, q.brain.label(q) if q.brain else "-", q.brain.task if q.brain else "", q._steps.map(func(s: Dictionary) -> String: return str(s.get("do", "")))])
			if q.brain != null:
				return "занят"
			return "позвали"
		see.call(q)
		if G.flat(q.global_position - b).length() < 1.0:
			return "дошёл"
		if Time.get_ticks_msec() - t0 > trace.size() * 2000:
			trace.append("%.1f м %s %s%s%s путь %s дорожка %d упирался %d говорит %.1f испуг %.1f" % [G.flat(q.global_position - b).length(), str(q.global_position.snappedf(0.1)), q.state, " стена" if q.is_on_wall() else "", "" if q.is_on_floor() else " в воздухе", str(Array(q._path).slice(0, 2).map(func(e: Vector3) -> Vector3: return e.snappedf(0.1))), q._way.size(), q._path_v, q._talk, q._scare])
		q._goal = b
		q.state = "walk"
		q._t = 200.0
	print("    не дошёл ", q.pname, ": ", " | ".join(trace))
	return "не дошёл"


func _log(t: Node, v: Dictionary) -> void:
	var way := _lane(t, v, 9.0)
	t.ok(not way.is_empty(), "дорожка для бревна есть")
	if way.is_empty():
		return
	var d := (way[1] as Vector3 - way[0] as Vector3).normalized()
	var c: Vector3 = t.ground((way[0].x + way[1].x) * 0.5, (way[0].z + way[1].z) * 0.5)
	var b := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), c + Vector3(0, 0.25, 0)), Vector3.ZERO)
	(v.crew as Crew).take(b.get_instance_id())  # занято: никто не унесёт
	await t.sec(1.5)
	b.freeze = true
	var off := G.flat(b.global_position - c).length()
	var box := {"on": 0, "in": 9.0, "up": 0.0, "shot": 0, "by": 99.0}
	await t.put(c + Vector3(0, 0.2, 0) + d.cross(Vector3.UP) * 4.5)
	await t.aim(c + Vector3(0, 0.5, 0))
	var road := []
	var q: Person = await _send(t, v, way[0], way[1], func(m: Person) -> void:
		if road.size() < 40 and G.flat(m.global_position - c).length() < 5.0 and (road.is_empty() or (road[-1] as Vector3).distance_to(m.global_position) > 1.0):
			road.append(m.global_position)
		var o := b.global_transform.affine_inverse() * m.global_position
		var feet := m.global_position.y + m._sk.position.y * m.scale.y
		box.up = maxf(box.up, feet - m.global_position.y)
		box.by = minf(box.by, G.flat(m.global_position - b.global_position).length())
		var top := b.global_position.y + b._size.y * 0.5  # бревно за это время оседает: верх меряют тот, что сейчас
		# Бревно могло перекатиться на другой бок: сбоку меряют по земле, а не по его осям.
		var along := (b.global_basis.x * Vector3(1, 0, 1)).normalized()
		var off_ := (m.global_position - b.global_position) * Vector3(1, 0, 1)
		if absf(off_.dot(along)) < b._size.x * 0.5 and absf(off_.dot(along.cross(Vector3.UP))) < minf(b._size.y, b._size.z) * 0.5:
			box.on = int(box.on) + 1
			if feet - top < minf(box["in"], -0.05):
				print("      в бревне на %.2f: %s, место в осях бревна %s, верх над землёй у ног %.2f, перешаг %.2f, ход %.2f, рост %.2f, низких рядом %d, решал назад %.3f с, на полу %s, дорога %d" % [top - feet, m.pname, o.snappedf(0.01), top - m.global_position.y, m._hop, G.flat(m._coast).length(), m.scale.y, m._low.size(), m._acc, m.is_on_floor(), m._path.size()])
			box["in"] = minf(box["in"], feet - top)
			if int(box.shot) == 0:
				box.shot = 1
				t.shot("w_log"))
	t.ok(q != null and int(box.on) > 0, "перешёл через бревно: %d шагов над ним" % int(box.on))
	print("    бревно откатилось на %.1f м от дорожки, прошёл от его середины в %.1f м, наклон его %.2f" % [off, box.by, b.global_basis.x.y])
	if int(box.on) < 1:
		var f := Transform3D(Basis(d.cross(Vector3.UP), Vector3.UP, -d), c).affine_inverse()
		print("      шёл (вбок, вдоль): ", road.map(func(p: Vector3) -> Vector2: return G.flat(f * p).snappedf(0.1)))
		for e: Array in Detour.near(way[0], way[1]) + Route.stacks(v) + Route.yards(v, v.fire):
			var o: Vector3 = f * (e[3] as Transform3D).origin
			if G.flat(o).length() < 6.0:
				print("      рядом преграда %s: (%.1f, %.1f), %.1f x %.1f м" % [e[5] if e.size() > 5 else "дом", o.x, o.z, e[1] * 2.0, e[2] * 2.0])
	if q == null:
		b.queue_free()
		return
	t.ok(float(box["in"]) > -0.05, "ступни над бревном, а не в нём: %.2f м" % float(box["in"]))
	await t.sec(0.6)
	t.ok(absf(q._sk.position.y) < 0.03, "а сойдя, снова на земле: %.2f, поднимался на %.2f" % [q._sk.position.y, float(box.up)])
	b.queue_free()


func _heap(t: Node, v: Dictionary) -> void:
	var way := _lane(t, v, 9.0)
	if way.is_empty():
		return
	var d := (way[1] as Vector3 - way[0] as Vector3).normalized()
	var x := d.cross(Vector3.UP)
	var c: Vector3 = t.ground((way[0].x + way[1].x) * 0.5, (way[0].z + way[1].z) * 0.5)
	var all: Array[LooseItem] = []
	for i in 3:
		var b := G.loose.spawn({"id": "barrel", "n": 1}, Transform3D(Basis.IDENTITY, c + Vector3(0, 0.5, 0) + x * (i - 1) * 0.75), Vector3.ZERO)
		(v.crew as Crew).take(b.get_instance_id())
		all.append(b)
	await t.sec(1.0)
	await t.put(c + Vector3(0, 0.2, 0) - d * 3.0 + x * 5.0)
	await t.aim(c + Vector3(0, 0.5, 0))
	var box := {"in": 0, "shot": 0}
	var q: Person = await _send(t, v, way[0], way[1], func(m: Person) -> void:
		for b in all:
			var o := b.global_transform.affine_inverse() * m.global_position
			if absf(o.x) < b._size.x * 0.5 and absf(o.z) < b._size.z * 0.5:
				box["in"] = int(box["in"]) + 1
		if int(box.shot) == 0 and G.flat(m.global_position - c).length() < 1.6:
			box.shot = 1
			t.shot("w_heap"))
	t.ok(q != null and int(box["in"]) == 0, "бочки на дороге обошёл: дошёл %s, внутри них %d шагов" % [q != null, int(box["in"])])
	for b in all:
		b.queue_free()


## Дом строят у игрока на глазах: носят вокруг, внутрь не лезут, по воздуху не ходят.
func _site(t: Node, v: Dictionary) -> void:
	var c: Crew = v.crew
	G.folk.force = "house"
	for i in 4:
		if (v.queue as Array).is_empty():
			G.folk._start_next(v)
	t.ok(not (v.queue as Array).is_empty() and v.has("site"), "стройка начата: %s, тесно %s, домов %d, участков %d" % [v.done[-1], v.has("tight"), v.done.size(), (v.get("lots", []) as Array).size()])
	if (v.queue as Array).is_empty():
		return
	c.begin(v.done[-1], true)
	var need := (v.queue as Array).size()
	var site: Array = Route.plot(v)
	t.ok(not site.is_empty(), "след стройки известен: %.1f x %.1f м" % ([0.0, 0.0] if site.is_empty() else [site[1] * 2.0, site[2] * 2.0]))
	if site.is_empty():
		return
	var o := (site[3] as Transform3D).origin
	var to := (v.fire as Vector3 - o).normalized()
	await t.stand(t.ground(o.x + to.x * 8.5, o.z + to.z * 8.5) + Vector3(0, 0.6, 0))
	await t.aim(o + Vector3(0, 0.8, 0))
	var f: Vector3 = v.fire
	for i in 8:
		var p: Vector3 = t.ground(f.x + cos(i * 0.8) * 4.0, f.z + sin(i * 0.8) * 4.0)
		G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis(Vector3.UP, i * 0.8), p + Vector3(0, 0.3, 0)), Vector3.ZERO)
	var inside := {}
	var trk := {}
	var was_in := {}
	var last := {}
	var air := {}
	var walk := {}
	var stuck := {}
	var lay := 0.0
	var t0 := Time.get_ticks_msec()
	var shots := 0
	var book := {}
	var piles := PackedStringArray()
	var was_ms := t0
	var beasts := {}
	while Time.get_ticks_msec() - t0 < 150000 and not (v.queue as Array).is_empty():
		await t.sec(0.2)
		# Меряем стройку, а не оборону: пришёл зверь - дерутся и прячутся все, и дом стоит. Хищников уводим.
		for b: Creature in G.fauna.list.filter(func(q: Creature) -> bool: return Defend.wild(q)):
			beasts[b.kind] = int(beasts.get(b.kind, 0)) + 1
			G.fauna.list.erase(b)
			b.queue_free()
		tally(book, v, (Time.get_ticks_msec() - was_ms) * 0.001)
		was_ms = Time.get_ticks_msec()
		if was_ms - t0 > piles.size() * 15000:
			piles.append("%.0f/%d" % [c.pile, need - (v.queue as Array).size()])
		if (v.queue as Array).size() < need and c.pile < 6.0:
			c.pile = 12.0  # чтобы стройка не ждала брёвен
		elif Time.get_ticks_msec() - t0 > 40000:
			c.pile = maxf(c.pile, 12.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		for q: Person in _men(v):
			var k := q.get_instance_id()
			if Route.gap(site, q.global_position) < -0.45 and G.flat(q.global_position - G.player.global_position).length() < 21.0:
				if not inside.has(k):
					print("    внутри: %s %s, шаг %s, цель от стены %.1f, стена %.2f, углов %d, дорожка %d, упирался %d, на полу %s, у стены %s, высота %.2f, был %s" % [q.pname, q.state, str(q._steps[0].do) if not q._steps.is_empty() else "-", Route.gap(site, q._goal), Route.gap(site, q.global_position), q._path.size(), q._way.size(), q._path_v, q.is_on_floor(), q.is_on_wall(), q.global_position.y - G.world.top(q.global_position.x, q.global_position.z), last.get(k, "")])
				inside[k] = float(inside.get(k, 0.0)) + 0.2
			var tr: Array = trk.get_or_add(k, [])
			var lp: Vector3 = (site[0] as Transform3D) * q.global_position
			tr.append("%.2f:%.1f/%.1f/%.1f%s%s д%.1f т%s п%d%s в%d %s" % [Route.gap(site, q.global_position), lp.x, lp.y, lp.z, "W" if q.is_on_wall() else "", "F" if q.is_on_floor() else "", q._dodge, "%.1f" % q._crowd.length() if q._crowd != Vector3.ZERO else "-", q._path.size(), "" if q._path.is_empty() else str(((site[0] as Transform3D) * q._path[0]).snapped(Vector3.ONE * 0.1)), q._way.size(), (str(q._steps[0].do) + ("!" if q._on else "")) if not q._steps.is_empty() else q.state])
			if tr.size() > 12:
				tr.pop_front()
			var ins := Route.gap(site, q.global_position) < -0.45
			if ins and not was_in.get(k, false):
				print("    ЗАШЁЛ ", q.pname, " цель ", (site[0] as Transform3D) * q._goal, " | ", " | ".join(tr))
			elif was_in.get(k, false) and not ins:
				print("    вышел ", q.pname, " ", " | ".join(tr.slice(-3)))
			was_in[k] = ins
			last[k] = "%.1f %s %d" % [Route.gap(site, q.global_position), str(q._steps[0].do) if not q._steps.is_empty() else q.state, q._path.size()]
			var y := G.world.top(q.global_position.x, q.global_position.z)
			if q.global_position.y - y > 0.75 and Route.gap(site, q.global_position) < 1.5:
				air[k] = float(air.get(k, 0.0)) + 0.2
				if float(air[k]) > 0.7 and float(air[k]) < 1.3:
					var on := G.ray(q.global_position + Vector3(0, 0.4, 0), q.global_position - Vector3(0, 2.0, 0), G.SOLID, [q.get_rid()])
					var under: Build.Piece = G.build.piece_at(on.collider, on.get("shape", 0)) if not on.is_empty() else null
					print("    высоко: %s на %.2f, от стены %.2f, под ногами %s на %.2f, шаг %s, %s, ход %s, до игрока %.0f, через борт %s" % [q.pname, q.global_position.y - y, Route.gap(site, q.global_position), under.item if under else "пусто" if on.is_empty() else str((on.collider.get_script() as Script).get_global_name(), " ", on.collider) if on.collider.get_script() else str(on.collider), q.global_position.y - (on.position as Vector3).y if not on.is_empty() else 99.0, str(q._steps[0].do) if not q._steps.is_empty() else "-", q.state, "дальний" if q._afar else "ближний", q.global_position.distance_to(G.player.global_position), q.boarding != null])
			if not q._steps.is_empty() and not q._on and q.alarm.is_empty() and q._steps[0].go != Vector3.INF:
				var w: Array = walk.get(k, [q.global_position, 0.0])
				w[1] = float(w[1]) + 0.2
				if G.flat(q.global_position - (w[0] as Vector3)).length() > 1.2:
					w = [q.global_position, 0.0]
				walk[k] = w
				if float(w[1]) > 5.0:
					stuck[k] = "%s %.0f с, от стены %.1f, до места %.1f, углов %d, у стены %s, на полу %s, вещи рядом %d, бредёт %.2f, цель от стены %.1f, упирался %d" % [q._steps[0].do, w[1], Route.gap(site, q.global_position), G.flat(q._steps[0].go - q.global_position).length(), q._path.size(), q.is_on_wall(), q.is_on_floor(), q._high.size(), q.velocity.length(), Route.gap(site, q._steps[0].go), q._path_v]
			else:
				walk.erase(k)
		var part := 1.0 - float((v.queue as Array).size()) / need
		if part > 0.35 + shots * 0.25 and shots < 2:
			shots += 1
			await t.shot("w_site%d" % shots)
	lay = need - (v.queue as Array).size()
	print("    за %.0f с положено %d деталей из %d; внутри %s, в воздухе %s, топтались %s" % [(Time.get_ticks_msec() - t0) / 1000.0, lay, need, inside.values(), air.values(), stuck.values()])
	t.ok(lay > 12, "дом растёт: %d деталей" % lay)
	print("    хищников увели: ", beasts)
	print("    деталей в минуту: %.1f" % (lay / maxf(0.1, (Time.get_ticks_msec() - t0) / 60000.0)))
	print("    материал/уложено раз в 15 с: ", " ".join(piles))
	told(book, v)
	if lay <= 12:
		print("    до костра %.0f м, материала %.0f, ступень %s, первая деталь %s, люди: %s" % [G.flat(o - f).length(), c.pile, v.get("stage", ""), str((v.queue as Array)[0][0]), _men(v).map(func(q: Person) -> String: return "%s %s %s" % [q.role, last.get(q.get_instance_id(), "?"), q.brain.label(q).split("\n")[0] if q.brain else ""])])
	t.ok(inside.values().all(func(s: float) -> bool: return s < 2.5), "внутрь стен с ношей не лезут")
	t.ok(air.values().all(func(s: float) -> bool: return s < 1.0), "по воздуху и по стенам не ходят")
	t.ok(stuck.size() < 2, "никто не топчется у стены: %d" % stuck.size())
	await _inside(t, v)


## Стены выросли вокруг: выбирается сам - через проём или через низкую стену.
func _inside(t: Node, v: Dictionary) -> void:
	if (v.queue as Array).is_empty():
		G.folk.force = "house"
		for i in 4:
			if (v.queue as Array).is_empty():
				G.folk._start_next(v)
		(v.crew as Crew).begin(v.done[-1], true)
	var site: Array = Route.plot(v)
	var o := (site[3] as Transform3D).origin
	await t.stand(t.ground(o.x + 6.0, o.z + 4.0) + Vector3(0, 0.6, 0))
	for part: float in [0.75, 0.35, 0.12]:
		if (v.queue as Array).size() < (v.plan as Array).size() * part:
			continue
		while (v.queue as Array).size() > (v.plan as Array).size() * part:
			G.folk._put(v, (v.queue as Array).pop_front())
		await t.sec(0.5)
		var q := _one(v)
		q._drop_steps()
		q.global_position = o + Vector3(0, 0.6, 0)
		q.velocity = Vector3.ZERO
		q.state = "walk"
		q._goal = v.fire
		q._t = 60.0
		# Четырнадцать секунд игры, а не по часам на стене: на занятой машине после кладки кадры стоят, и человек не успевает и шагнуть.
		var ms := Time.get_ticks_msec()
		var out := false
		for i in 140:
			await t.sec(0.1)
			out = Route.gap(site, q.global_position) > 0.1
			if out:
				break
		t.ok(out or (v.queue as Array).is_empty(), "стены вокруг, положено %d%%: вышел" % int(100.0 - part * 100.0))
		if not out:
			print("    по часам на стене прошло %.0f с, разум %s, говорит %.1f, тревога %s, лежит %s" % [(Time.get_ticks_msec() - ms) * 0.001, q.brain.label(q).split("\n")[0] if q.brain else "-", q._talk, not q.alarm.is_empty(), q._lying])
		if not out:
			print("    от стены ", Route.gap(site, q.global_position), " место ", site[0] * q.global_position, " путь ", Array(q._way).map(func(e: Vector3) -> Vector3: return site[0] * e), " состояние ", q.state, " шаги ", q._steps.size(), " выход ", Array(Route.leave(site, q.global_position)).map(func(e: Vector3) -> Vector3: return site[0] * e), " дверь ", site[4])


## Ночь. bare - у двоих дом ещё строят.
func _night(t: Node, v: Dictionary, bare: bool) -> void:
	var house := Vector3.INF
	if bare:
		G.folk.force = "house"
		if (v.queue as Array).is_empty():
			for i in 4:
				if (v.queue as Array).is_empty():
					G.folk._start_next(v)
			(v.crew as Crew).begin(v.done[-1], true)
		(v.crew as Crew).pile = 0.0
		if (v.queue as Array).is_empty() or not v.has("site"):
			t.ok(false, "для ночёвки у соседей начата стройка: %s" % v.done[-1])
			return
		house = v.site
		for i in 2:
			(_men(v)[i] as Person).home = house + Vector3(0, 0.4, 0)
	G.sky.time = floorf(G.sky.time) + 22.6 / 24.0
	for q: Person in _men(v):
		q._drop_steps()
		q._get_up()
		q.state = "idle"
		q._t = 0.0
	await t.stand(t.ground(v.fire.x + 4.0, v.fire.z + 4.0) + Vector3(0, 0.6, 0))
	await t.aim(v.fire + Vector3(0, 0.3, 0))
	var from := {}  # где был каждые 20 с: видно, стоял он, кружил или просто далеко шёл
	var t0 := Time.get_ticks_msec()
	var all: bool = await t.till(func() -> bool:
		if Time.get_ticks_msec() - t0 >= int(from.get("n", 0)) * 20000:
			from.n = int(from.get("n", 0)) + 1
			for q: Person in _men(v):
				(from.get_or_add(q.index, []) as Array).append(q.global_position.snappedf(0.1))
		return _men(v).all(func(q: Person) -> bool: return q._lying), 160.0)
	t.ok(all, "все легли: %d из %d" % [_men(v).filter(func(q: Person) -> bool: return q._lying).size(), _men(v).size()])
	await t.shot("w_night%d" % int(bare))
	for q: Person in _men(v):
		if not q._lying:
			print("    где был каждые 20 с: ", from.get(q.index, []), ", отвернул ", q._veer, ", дорога ", Array(q._path).map(func(p: Vector3) -> Vector3: return p.snappedf(0.1)))
			print("    не лёг ", q.pname, " ", q.state, " до дома ", q.global_position.distance_to(q.home), " до цели ", G.flat(q._goal - q.global_position).length(), " цель=дом ", q._goal == q.home, " _t ", q._t, " путь ", q._path.size(), " дверь ", q._way.size(), " след ", Route.yards(v, q.global_position).map(func(r: Array) -> float: return snappedf(Route.gap(r, q.global_position), 0.1)).filter(func(x: float) -> bool: return x < 2.0), " упирался ", q._path_v, " скорость ", q.velocity.length(), " шаги ", q._steps.size(), " игрок ", q.global_position.distance_to(G.player.global_position), " крыша ", q._roofed(q.home), " земля ", G.terrain.loaded(q.global_position), " разум ", str((q.brain.get_script() as Script).resource_path.get_file(), " ", q.brain.label(q).get_slice("\n", 0)) if q.brain else "-", " тревога ", q.alarm, " говорит ", q._talk, " сердит ", q._angry, " испуг ", q._scare, " ждёт дорогу ", q._queued, " ", q._halt, " вышел к ", q.inbound)
	var out := []
	var face := 1.0
	var spots := []
	var close := 9.0
	for q: Person in _men(v):
		if not q._lying:
			continue
		face = minf(face, (q._sk.global_basis * Vector3.FORWARD).normalized().dot(Vector3.UP))
		if not q._roofed(q.home) or G.flat(q.global_position - q.home).length() > 3.6:
			out.append("%s %s, подстилка %s" % [q.pname, q.home, q._pad != null and q._pad.visible])
		var chest := q._sk.global_transform * Vector3(0, 0.9, 0)
		for p: Array in spots:
			var gap := (p[0] as Vector3).distance_to(chest)
			close = minf(close, gap)
			if gap < 0.55:
				var o: Person = p[1]
				print("    вповалку %.2f м: %s дом %s место %d, крыша %s | %s дом %s место %d, крыша %s; чужой дом %s и %s" % [gap, o.pname, o.home, o._slot, o._roofed(o.home), q.pname, q.home, q._slot, q._roofed(q.home), o._own, q._own])
		spots.append([chest, q])
	t.ok(face > 0.9, "лежат лицом вверх: %.2f" % face)
	t.ok(out.is_empty(), "%s: %s" % ["чей дом строят - ночуют у соседей" if bare else "спят дома", out])
	t.ok(close > 0.55, "друг на друге не лежат: ближе всего %.2f м" % close)
	# Заглянуть в дома.
	var done := {}
	for q: Person in _men(v):
		if done.size() > 2 or done.has(q.home):
			continue
		done[q.home] = true
		await _peek(t, q.home, "w_bed%d_%d" % [int(bare), done.size()])


func _peek(t: Node, home: Vector3, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var P := G.player
	P.set_physics_process(false)
	var g := Doorway.of(G.folk.around(home, 2)[0], home)
	var z := (g.f as Transform3D).basis.z if not g.is_empty() else Vector3.FORWARD
	P.global_position = home - z * 1.3 + Vector3(0, 0.35, 0)
	P.reset_physics_interpolation()
	var d := z * 2.2 - Vector3(0, 1.9, 0)
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	var was := G.sky.time
	G.sky.time = floorf(G.sky.time) + 0.45
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	await t.shot(n)
	G.sky.time = was
	P.set_physics_process(true)


## Спутник ночует там, где идёт игрок, а не переносится к себе в деревню.
func _camp(t: Node, v: Dictionary) -> void:
	var q := _one(v)
	G.sky.time = floorf(G.sky.time) + 0.5
	q._get_up()
	q.state = "idle"
	var o: Vector3 = t.ground(v.fire.x + 5.0, v.fire.z - 6.0)
	q.global_position = o + Vector3(0, 0.2, 0)
	q.brain = Brain.new()
	q.state = "sleep"
	await t.stand(o + Vector3(-1.6, 0.4, 1.6))
	await t.sec(1.0)
	t.ok(q._lying and G.flat(q.global_position - o).length() < 0.6 and q._pad != null and q._pad.visible, "в пути ложится там, где стоял, на подстилку: %.2f м" % G.flat(q.global_position - o).length())
	await t.aim(o + Vector3(0, 0.2, 0))
	await t.shot("w_camp")
	q.brain = null
	q._get_up()
	q.state = "idle"
	t.ok(not q._pad.visible and q._sk.rotation == Vector3.ZERO, "встал: подстилка убрана")


# --- чем заняты люди


## Чем человек занят сейчас. Чьё это поручение, видно по тому, кто его выдал.
static func busy(q: Person, v: Dictionary) -> String:
	if q.brain != null:
		var sc: Script = q.brain.get_script()
		var n := str(sc.get_global_name())
		return "разум " + (n if n != "" else q.brain.label(q).replace("\n", " "))
	if not q.alarm.is_empty():
		return "тревога"
	if q._steps.is_empty():
		if q.state == "walk" and q._post != Vector3.INF:
			return "идёт к своей работе"
		return {"work": "своя работа", "walk": "гуляет", "idle": "стоит", "sit": "сидит", "sleep": "спит"}.get(q.state, q.state)
	var how := "" if q._on else ", в пути"
	var does := q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", "")))
	var who := ""
	for e: Dictionary in q._steps:
		var fn: Variant = e.get("fn")
		if who == "" and fn is Callable and (fn as Callable).is_valid() and (fn as Callable).get_object() != null:
			var sc: Variant = (fn as Callable).get_object().get_script()
			who = str((sc as Script).get_global_name()) if sc is Script else ""
	if q._steps.any(func(e: Dictionary) -> bool: return e.has("track")) or "aim" in does:
		return "охота" + how
	if "build" in does:
		return "кладёт" + how
	if who == "Crew" or who == "":
		var c: Variant = v.get("crew")
		var goal := Vector3.INF
		for e: Dictionary in q._steps:
			if e.get("do", "") == "drop" and e.get("go", Vector3.INF) != Vector3.INF:
				goal = e.go
		var home := is_instance_valid(c) and goal != Vector3.INF and (c as Crew).placed() and G.flat(goal).distance_to(G.flat((c as Crew).store())) < 4.0
		return ("несёт на стройку" if home and q._load.visible else "за материалом" if home else "Crew " + "+".join(does)) + how
	return "%s %s%s" % [who, "+".join(does), how]


static func tally(book: Dictionary, v: Dictionary, dt: float) -> void:
	var seen := 0
	for q: Variant in G.folk.people:
		if not is_instance_valid(q) or not is_same((q as Person).village, v) or (q as Person).kid:
			continue
		if (q as Person).guest and not (q as Person).brain is Lumber.Woodsman:
			continue
		seen += 1
		var k := busy(q, v)
		var row: Dictionary = book.get_or_add(k, {})
		row[(q as Person).role] = float(row.get((q as Person).role, 0.0)) + dt
	if int(v.pop) > seen:
		var row: Dictionary = book.get_or_add("не на виду (в лесу %d)" % (G.folk.lumber.away(v).size() if v.has("cut") else 0), {})
		row["все"] = float(row.get("все", 0.0)) + dt * (int(v.pop) - seen)


static func told(book: Dictionary, v: Dictionary) -> void:
	var sums := {}
	var all := 0.0
	for k: String in book:
		sums[k] = (book[k] as Dictionary).values().reduce(func(a: float, b: float) -> float: return a + b, 0.0)
		all += float(sums[k])
	var keys := sums.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(sums[a]) > float(sums[b]))
	print("    занятия взрослых, всего %.1f человеко-минут, жителей %d, еды на %.1f дня, лесоповал %s, рядом вырублено %s:" % [all / 60.0, int(v.pop), Larder.days(v), v.has("cut"), v.has("bare")])
	for k: String in keys:
		print("      %4.1f мин %3.0f%%  %s: %s" % [float(sums[k]) / 60.0, 100.0 * float(sums[k]) / maxf(0.001, all), k, ", ".join((book[k] as Dictionary).keys().map(func(r: String) -> String: return "%s %.1f" % [r, float(book[k][r]) / 60.0]))])
