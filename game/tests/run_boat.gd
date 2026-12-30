extends RefCounted
## Шлюпки: обводы, набор, гребля (r), море внутри лодок (w), сборка руками (b), канаты (t), лагерь с гамаками (c), дом заново (v),
## лодка без рук не едет (n), запись посреди спуска (m), шлюпка по приказу строится по детали (o),
## сел за вёсла на мели и посреди толкания (g).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "rbtcv"
	var vil: Dictionary = G.folk.around(P.global_position, 3)[0]
	if only.contains("s"):
		_solid(t)
		var c: Vector3 = await Y._flat(t)
		var v := Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.9, 0)))
		v.freeze = true
		await t.sec(1.0)
		var o := v.global_position + Vector3(0, 0.35, 0)
		await Y._look(t, o + Vector3(0, 0, 2.4), Vector3(1.5, 1.5, 2.4), "bs_stern")
		await Y._look(t, o, Vector3(5.2, 2.2, 0.6), "bs_side")
		await Y._look(t, o + Vector3(0, 0, -2.0), Vector3(2.2, 1.5, -2.6), "bs_bow")
		await Y._look(t, o + Vector3(0, -0.1, -2.4), Vector3(2.6, 0.5, -0.2), "bs_nose")
		await Y._look(t, o + Vector3(0, 0, -2.2), Vector3(0.3, 1.0, -3.0), "bs_front")
		await Y._look(t, o, Vector3(-3.4, 3.4, 3.4), "bs_photo")
		v.global_transform = Transform3D(Basis(Vector3(0, 0, 1), PI), v.global_position + Vector3(0, 0.6, 0))
		await t.sec(0.3)
		o = v.global_position
		await Y._look(t, o, Vector3(3.4, 1.0, 1.6), "bs_over")
		await Y._look(t, o + Vector3(0, 0, 2.0), Vector3(2.0, 0.7, 1.6), "bs_heel")
		v.lost = true
		v.queue_free()
	if only.contains("r"):
		var s: Vector3 = Y._sea()
		P.set_physics_process(false)
		P.global_position = s + Vector3(0, 8, 14)
		await t.sec(3.0)
		var v := Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, s + Vector3(0, 0.3, 0)))
		await t.sec(4.0)
		v.moored = false
		var top := -1e9
		for p in v.parts:
			if p.data.get("form", "") == "rib" and absf(p.xf.origin.z) < 0.5:
				top = maxf(top, (v.global_transform * p.xf * Vector3(0, p.size.y * 0.5, 0)).y)
		var free := top - G.water.level(v.global_position)
		t.ok(v._afloat and free > 0.15 and free < 0.7, "шлюпка на плаву, борт над водой %.2f м, масса %d, вёсел %d" % [free, int(v.mass), v.rows.size()])
		await Y._look(t, v.global_position + Vector3(0, 0.3, 0), Vector3(3.6, 2.6, 3.4), "bo_side")
		await Y._look(t, v.global_position + Vector3(0, 0.2, 0), Vector3(-1.6, 4.2, 3.4), "bo_top")
		var oar: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "thwart")[1]
		v.board(v.piece_at(v.shape_owner_get_shape_index(oar.owner_id, 0)))
		var from := v.global_position
		var most := 0.0
		for i in 80:
			P.stick = Vector2(0, -1)
			await t.sec(0.1)
			most = maxf(most, G.flat(v.linear_velocity).length())
			if i == 60:
				await t.shot("bo_row")
		t.ok(G.flat(v.global_position - from).length() > 6.0, "прогрёб %.1f м за 8 с, до %.1f м/с, крен %.2f" % [G.flat(v.global_position - from).length(), most, v.global_basis.y.y])
		var yaw := v.global_rotation.y
		for i in 50:
			P.stick = Vector2(1, -0.6)
			await t.sec(0.1)
		t.ok(absf(angle_difference(yaw, v.global_rotation.y)) > 0.4, "поворот за 5 с: %.0f°" % rad_to_deg(angle_difference(yaw, v.global_rotation.y)))
		P.stick = Vector2.ZERO
		P.leave_vehicle()
		v.lost = true
		v.queue_free()
	if only.contains("w"):
		await _dry_inside(t, Y)
	if only.contains("t"):
		var c: Vector3 = await Y._flat(t)
		var s: Vector3 = _bay()
		P.set_physics_process(false)
		P.global_position = s + Vector3(0, 6, 0)
		await t.sec(6.0)
		var q := G.folk.squad
		q.mates.clear()
		O._hire(q, vil, 8)
		var dry := s
		var v := Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, s + Vector3(0, 0.3, 0)))
		await t.sec(4.0)
		for o: Dictionary in q.mates:
			var h: Person = q.person(o)
			if h:
				var w := _dry(s)
				h.global_position = w + Vector3(randf() * 3, 0.5, randf() * 3)
		P.global_position = v.global_position + Vector3(0, 5, 0)
		await t.sec(1.0)
		print("    ", Tug.start(q, true))
		for i in 100:
			await t.sec(1.0)
			P.global_position = v.global_position + Vector3(0, 5, 0)
			if i == 12:
				await Y._look(t, v.global_position + Vector3(0, 0.6, 0), Vector3(6, 3.5, 6), "bo_tug")
				P.set_physics_process(false)
			if q.tug == null:
				break
		await t.sec(1.0)
		var wl := G.world.water_level(v.global_position.x, v.global_position.z)
		t.ok(q.tug == null and wl < -900.0 and v.global_basis.y.y > 0.85, "лодка на берегу, наклон %.2f" % v.global_basis.y.y)
		await Y._look(t, v.global_position + Vector3(0, 0.4, 0), Vector3(5, 3.0, 4), "bo_dry")
		P.set_physics_process(false)
		P.global_position = v.global_position + Vector3(0, 5, 0)
		print("    ", Tug.start(q, false))
		for i in 100:
			await t.sec(1.0)
			P.global_position = v.global_position + Vector3(0, 5, 0)
			if q.tug == null:
				break
		await t.sec(3.0)
		t.ok(q.tug == null and v._afloat, "лодка снова на воде")
		v.lost = true
		v.queue_free()
		q.mates.clear()
	if only.contains("n"):
		await _nobody(t)
	if only.contains("m"):
		await _midway(t)
	if only.contains("g"):
		await _shallow(t)
	if only.contains("o"):
		await _ordered(t, O, vil)
	if only.contains("c"):
		var c: Vector3 = await Y._flat(t)
		await t.put(c + Vector3(0, 0.4, 0))
		await t.sec(2.0)
		var s := G.folk.squad
		O._hire(s, vil, 7)
		await t.sec(3.0)
		var bad := s.make_camp(s.spot(6.0))
		print("    пар деревьев рядом: ", Berth.pairs(s.camp.at, 13.0).size())
		Engine.time_scale = 4.0
		for i in 60:
			await t.sec(3.0)
			G.sky.time = 3.45
			if s._camp_next().is_empty():
				break
		Engine.time_scale = 1.0
		t.ok(s.beds().size() >= 6, "лагерь: шалашей %d, спальных мест %d, гамаков %d" % [int(s.camp.huts), s.beds().size(), s.beds().filter(func(p: Build.Piece) -> bool: return p.fix == "sling").size()])
		for m: Dictionary in s.mates:
			m.fed = 4.0
		G.sky.time = 3.985
		Engine.time_scale = 4.0
		await t.sec(60.0)
		Engine.time_scale = 1.0
		var n := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) and s.person(m).state == "sleep" and s.person(m).lodging != null).size()
		# Двое караулят лагерь по очереди, остальные пятеро должны спать.
		for i in s.mates.size():
			var m: Dictionary = s.mates[i]
			var q := s.person(m)
			if q == null:
				print("      ", m.name, ": не на виду, ночует дома ", m.has("abed"))
				continue
			var b := s.bed_of(m)
			var w := q.brain as Mate
			print("      %s, %s: %s, караул %s, своё место %s, до лежанки %s, топчется %.0f с, пробовал %d, дорога %d, дома %s, шаги %d, тревога %s" % [m.name, m.job, q.state, G.folk.defend.on_watch(s, m), q.lodging != null, "%.1f м" % q.global_position.distance_to(b.xf.origin) if b else "нет", w._toss, w._tries, q._path.size(), m.has("abed"), q._steps.size(), q.alarm.get("do", "")])
		t.ok(n >= 5, "спят на своих местах %d из 7" % n)
		G.sky.time = 4.3
		await Y._look(t, s.camp.at + Vector3(0, 0.5, 0), Vector3(6, 5, 7), "bo_camp")
		var sl := s.beds().filter(func(p: Build.Piece) -> bool: return p.fix == "sling")
		if not sl.is_empty():
			await Y._look(t, sl[0].xf.origin, Vector3(2.2, 1.4, 2.4), "bo_sling")
	if only.contains("v"):
		await _again(t, Y)


## Дом сгорел: развалины разобраны, семья в шалаше, новый дом на том же месте.
func _again(t: Node, Y: RefCounted) -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 8)[0]
	var c: Vector3 = v.p
	await t.put(t.ground(c.x - 90, c.z) + Vector3(0, 1, 0))
	await t.sec(9.0)
	await t.put(t.ground(c.x - 16, c.z - 10) + Vector3(0, 1, 0))
	await t.sec(6.0)
	G.sky.time = floorf(G.sky.time) + 0.40
	if not (v.queue as Array).is_empty():
		# Деревню застали посреди другого дома: его она сперва и доделает. Здесь смотрят погорельцев - пусть он уже стоит.
		print("    достраивали %s, осталось %d деталей: доделан" % [v.done[-1], (v.queue as Array).size()])
		v.flaw = false
		G.folk._finish(v)
		(v.crew as Crew).done()
		await t.sec(1.0)
	v.want = "field"  # и просьба об огороде не должна встать впереди погорельцев
	for i in 8:
		G.folk._ruins(v)
	print("    ", v.name, " ", v.style, " ", v.done, " расстояние ", v.p.distance_to(G.player.global_position), " люди ", G.folk.people.size(), " живые ", G.folk._live)
	var k := -1
	for i in v.done.size():
		if v.done[i] in ["house", "rich"] and k < 0:
			k = i
	var at := G.vec(v.plots[k])
	var ids: Array[int] = G.folk._walls(at)
	var was := ids.size()
	G.build.lifting = true
	for i in int(was * 0.75):
		G.build.remove(ids[i])
	G.build.lifting = false
	await t.sec(0.5)
	for i in 4:
		G.folk._ruins(v)
	t.ok(v.lost.has(str(k)), "дом %s: было деталей %d, развалина замечена, семья: %s" % [v.done[k], was, str(v.lost.get(str(k), {}).get("kind", "-"))])
	if not v.lost.has(str(k)):
		return
	var r := G.vec(v.lost[str(k)].at)
	await Y._look(t, r + Vector3(0, 0.6, 0), Vector3(5, 3.5, 5), "bo_refuge")
	Engine.time_scale = 4.0
	var cast := false
	for i in 160:
		await t.sec(4.0)
		G.sky.time = floorf(G.sky.time) + 0.42
		v.work += 0.2
		if i == 6:
			t.ok(G.folk._walls(at).size() < was * 0.2 or not (v.queue as Array).is_empty(), "развалины разобраны, осталось %d" % G.folk._walls(at).size())
		if i % 20 == 19:
			print("    ", (i + 1) * 4, " с: ", v.get("stage", ""), " уложено ", G.folk._walls(at).size(), " в очереди ", (v.queue as Array).size(), " брёвен ", snappedf((v.crew as Crew).pile, 0.1), " ", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v).map(func(q: Person) -> String: return "%s %s %.0f м" % [q.role, (str(q._steps[0].do) + ("!" if q._on else "")) if not q._steps.is_empty() else q.state, G.flat(q.global_position - at).length()]))
		# Брёвна сперва валят и носят из леса: первые венцы ложатся не сразу.
		if not cast and (i >= 40 and G.folk._walls(at).size() > 5 or i == 130) and v.lost.has(str(k)) and not (v.queue as Array).is_empty():
			cast = true
			print("    люди успели уложить: ", G.folk._walls(at).size(), " за ", i * 4, " с, дальше достроит деревня")
			t.ok(G.folk._walls(at).size() > 5, "дом строят на прежнем месте")
			G.folk._finish(v)
			v.crew._end() if v.crew.has_method("_end") else G.folk.built(v)
		if not v.lost.has(str(k)):
			break
	Engine.time_scale = 1.0
	t.ok(not v.lost.has(str(k)) and G.folk._walls(at).size() > was * 0.7, "новый дом стоит: деталей %d из %d, осталось уложить %d" % [G.folk._walls(at).size(), was, (v.queue as Array).size()])
	await Y._look(t, at + Vector3(0, 1.5, 0), (G.vec(v.plots[0]) - at).normalized() * 9.0 + Vector3(0, 4, 0), "bo_again")


## Лодка на берегу: никого рядом - стоит, подошёл игрок - едет, отошёл - снова стоит.
func _nobody(t: Node) -> void:
	var P := G.player
	var s := _bay()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 6, 0)
	await t.sec(6.0)
	G.folk.squad.mates.clear()
	var land := _dry(s)
	var d := ((land - s) * Vector3(1, 0, 1)).normalized()
	var at := land + d * 5.0
	at.y = G.world.top(at.x, at.z) + 0.6
	var v := Shipwright.spawn("dinghy", Transform3D(Basis.looking_at(-d, Vector3.UP), at))
	await t.sec(2.0)
	var off := func(k: float) -> void: P.global_position = v.global_position + d.cross(Vector3.UP) * k + Vector3(0, 0.6, 0)
	off.call(20.0)
	v.go_water()
	await t.sec(1.0)
	var p0 := v.global_position
	await t.sec(6.0)
	t.ok(v.hauling and G.flat(v.global_position - p0).length() < 0.05, "без людей лодка стоит: сдвиг %.2f м" % G.flat(v.global_position - p0).length())
	for i in 20:
		off.call(1.6)
		await t.sec(0.2)
	var gone := G.flat(v.global_position - p0).length()
	t.ok(gone > 0.4, "игрок толкает - едет: %.1f м" % gone)
	off.call(20.0)
	await t.sec(1.5)
	p0 = v.global_position
	await t.sec(3.0)
	t.ok(v._afloat or G.flat(v.global_position - p0).length() < 0.05, "отошёл - стоит")
	for i in 200:
		off.call(1.6)
		await t.sec(0.2)
		if not v.hauling:
			break
	t.ok(not v.hauling and v._len > 0.0, "столкнул до воды")
	await t.sec(3.0)
	t.ok(v._afloat, "лодка на плаву")
	v.lost = true
	v.queue_free()


## Записали, пока лодку толкали: открыли - дело продолжается с того же места, а люди и канаты не двоятся.
func _midway(t: Node) -> void:
	var P := G.player
	var s := _bay()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 6, 0)
	await t.sec(6.0)
	G.folk.squad.mates.clear()
	var land := _dry(s)
	var d := ((land - s) * Vector3(1, 0, 1)).normalized()
	var at := land + d * 5.0
	at.y = G.world.top(at.x, at.z) + 0.6
	var v := Shipwright.spawn("dinghy", Transform3D(Basis.looking_at(-d, Vector3.UP), at))
	await t.sec(2.0)
	v.go_water()
	var side := d.cross(Vector3.UP) * 1.6 + Vector3(0, 0.6, 0)
	for i in 12:
		P.global_position = v.global_position + side
		await t.sec(0.2)
	var where := v.global_position
	var rec: Dictionary = JSON.parse_string(JSON.stringify(v.save()))
	t.ok(rec.has("down"), "в записи помнят, что спуск не кончен")
	v.lost = true
	v.queue_free()
	await t.sec(0.5)
	Vehicle.restore(rec)
	var w: Vehicle = G.game.vehicles.get_child(-1)
	await t.sec(3.0)
	t.ok(w != v and G.flat(w.global_position - where).length() < 1.0 and w.hauling, "открыли - лодка там же и ждёт рук, сдвиг %.2f" % G.flat(w.global_position - where).length())
	for i in 200:
		P.global_position = w.global_position + side
		await t.sec(0.2)
		if not w.hauling:
			break
	await t.sec(3.0)
	t.ok(w._afloat, "докончили: на плаву")
	t.ok(_leftover() == 0, "после дела никого и ничего лишнего: %d" % _leftover())
	w.lost = true
	w.queue_free()


## Артели у канатов и люди при них, которых дело уже не держит.
## Сел за вёсла, не столкнув до конца: лодка сидит на песке, и скорости ей взять неоткуда, а встать с неё безопасно.
func _shallow(t: Node) -> void:
	var P := G.player
	var s := _bay()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 6, 0)
	await t.sec(6.0)
	G.folk.squad.mates.clear()
	var land := _dry(s)
	var d := ((land - s) * Vector3(1, 0, 1)).normalized()
	var at := land + d * 5.0
	at.y = G.world.top(at.x, at.z) + 0.6
	var v := Shipwright.spawn("dinghy", Transform3D(Basis.looking_at(-d, Vector3.UP), at))
	await t.sec(2.0)
	v.go_water()
	var half := false
	for i in 300:
		P.global_position = v.global_position + d.cross(Vector3.UP) * 1.6 + Vector3(0, 0.6, 0)
		await t.sec(0.1)
		var bow := v.global_position - d * v._len * 0.3
		half = v.hauling and G.world.water_level(bow.x, bow.z) > -900.0 and v._touch()
		if half or not v.hauling:
			break
	t.ok(half, "толкнули наполовину: нос в воде, днище на песке")
	var where := v.global_transform
	if half:
		await _row_ashore(t, v, "сел посреди толкания")
		t.ok(not v.hauling, "толкать некому - лодка лежит сама, а не висит в чужих руках")
	v.lost = true
	v.queue_free()
	await t.sec(0.5)
	v = Shipwright.spawn("dinghy", where)
	await t.sec(3.0)
	v.moored = false
	t.ok(v._touch(), "лодка наполовину на мели")
	await _row_ashore(t, v, "сел на мели")
	v.lost = true
	v.queue_free()


## Грести 20 с и встать. Быстрее, чем на вёслах по чистой воде (до 3 м/с), не бывает; скорость тела - та, с которой лодка и правда идёт.
func _row_ashore(t: Node, v: Vehicle, how: String) -> void:
	var P := G.player
	P.health = 100.0
	P.food = 100.0
	P.thirst = 100.0
	P.set_physics_process(true)
	var oar: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "thwart")[1]
	v.board(v.piece_at(v.shape_owner_get_shape_index(oar.owner_id, 0)))
	var from := v.global_position
	var most := 0.0
	var told := 0.0
	var last := 0.0
	for i in 200:
		P.stick = Vector2(0, -1)
		await t.sec(0.1)
		last = v.linear_velocity.length()
		most = maxf(most, last)
		told = maxf(told, v.headway())
	P.stick = Vector2.ZERO
	var went := G.flat(v.global_position - from).length()
	t.ok(P.vehicle == v and most < 3.5, "%s, грёб 20 с: прошла %.1f м, скорость тела до %.1f м/с, под конец %.1f" % [how, went, most, last])
	t.ok(told < 3.5, "%s: на экране до %d км/ч" % [how, int(told * 3.6)])
	var was := P.health
	P.leave_vehicle()
	var quick := P.velocity.length()
	await t.sec(2.5)
	t.ok(not P.dead and P.health > was - 1.0 and quick < 0.5, "%s и встал: здоровье %.0f, было %.0f, скорость при вставании %.1f м/с" % [how, P.health, was, quick])
	P.set_physics_process(false)


func _leftover() -> int:
	return G.folk.get_children().filter(func(n: Node) -> bool: return n is Haulers).size() + G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and ((q as Person).brain is Haulers.Hand or (q as Person).boarding != null)).size()


## «Построить шлюпку»: доска за доской из рук, на глазах ничего готового не появляется.
func _ordered(t: Node, O: RefCounted, vil: Dictionary) -> void:
	var P := G.player
	var s := _bay()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 6, 0)
	await t.sec(6.0)
	var land := _dry(s)
	var d := ((land - s) * Vector3(1, 0, 1)).normalized()
	P.global_position = land + d * 7.0 + Vector3(0, 0.8, 0)
	P.global_position.y = G.world.top(P.global_position.x, P.global_position.z) + 0.4
	P.set_physics_process(true)
	var q := G.folk.squad
	q.mates.clear()
	O._hire(q, vil, 5)
	await t.sec(2.0)
	for m: Dictionary in q.mates:
		var h: Person = q.person(m)
		if h:
			h.global_position = P.global_position + Vector3(randf() * 4.0 - 2.0, 0.3, randf() * 4.0 - 2.0)
	q.store = {"plank": 24, "log": 2, "rope": 2}
	q.depot = Vector3.INF
	var n0: int = G.game.vehicles.get_child_count()
	var r := q.build_boat()
	t.ok(not q.skiff.is_empty(), "приказ: %s" % r)
	if q.skiff.is_empty():
		return
	t.ok(q.count("plank") == 24, "доски лежат на складе, пока их не унесли к килю")
	var o := q.skiff
	var all := BoatOrder.parts(o).size()
	var last := 0
	var jump := 0
	var alone := 0
	var v: Vehicle = null
	Engine.time_scale = 3.0
	var saved := false
	for i in 2400:
		await t.sec(0.4)
		if not q.skiff.is_empty():
			var n := BoatOrder._standing(o).size()
			if n > last:
				jump = maxi(jump, n - last)
				if not q.mates.any(func(m: Dictionary) -> bool: return q.person(m) != null and G.flat(q.person(m).global_position - (o.at as Transform3D).origin).length() < 6.0):
					alone += 1
			last = n
			if n > all / 2 and not saved:
				saved = true
				await t.shot("bo_order")
				var back := BoatOrder.load_(BoatOrder.save(q))
				t.ok(int(back.on) >= n - 3 and (back.at as Transform3D).origin.distance_to((o.at as Transform3D).origin) < 0.01, "в записи помнят: %d из %d" % [int(back.on), all])
			continue
		if v == null:
			for n: Node in G.game.vehicles.get_children():
				if n.has_meta("tie"):
					v = n
		if v and not v.hauling:
			break
	Engine.time_scale = 1.0
	t.ok(jump <= 9, "ставят по детали: за раз не больше %d из %d" % [jump, all])
	t.ok(alone == 0, "без людей рядом ничего не прибито")
	t.ok(v != null, "шлюпка собрана, судов было %d, стало %d" % [n0, G.game.vehicles.get_child_count()])
	if v == null:
		return
	await t.sec(3.0)
	t.ok(v._afloat and v.moored, "столкнули в воду и привязали")
	t.ok(_leftover() == 0 and q.tug == null, "люди отпущены: %d" % _leftover())
	v.lost = true
	v.queue_free()
	q.mates.clear()


func _bay() -> Vector3:
	var c := G.player.global_position
	var r := 8.0
	while r < 1500.0:
		for i in 32:
			var p := c + Vector3(cos(i * TAU / 32), 0, sin(i * TAU / 32)) * r
			var l := G.world.water_level(p.x, p.z)
			if l > -900.0 and l - G.world.height(p.x, p.z) > 1.0 and l - G.world.height(p.x, p.z) < 2.0 and not Tug.ramp_at(p, 5.6).is_empty():
				return Vector3(p.x, l, p.z)
		r += 4.0
	return c


func _dry(s: Vector3) -> Vector3:
	for r in range(2, 30):
		for i in 24:
			var p := s + Vector3(cos(i * TAU / 24), 0, sin(i * TAU / 24)) * r
			if G.world.water_level(p.x, p.z) < -900.0:
				p.y = G.world.top(p.x, p.z)
				return p
	return s


## В лодках у берега не видно моря, сколько бы их ни стояло и куда бы ни шёл игрок, а вода в пробитой лодке не мигает на волне.
func _dry_inside(t: Node, Y: RefCounted) -> void:
	var P := G.player
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 2.0, 7)
	await t.sec(3.0)
	for i in 6:
		G.folk.spawn_boat(Transform3D(Basis(Vector3.UP, i * 0.7), s + Vector3((i - 2.5) * 4.6, 0.3, (i % 2) * 4.0)), "sailboat" if i == 2 else "boat")
	# Дощатый ящик, какой сколачивает игрок: без киля, трюм меряется по клеткам.
	var parts := []
	for q: Array in [[Vector3(0, 0, 0), Vector3(3.6, 0.06, 1.6), 0.0], [Vector3(0, 0.33, 0.8), Vector3(3.6, 0.6, 0.06), 0.0], [Vector3(0, 0.33, -0.8), Vector3(3.6, 0.6, 0.06), 0.0], [Vector3(1.8, 0.33, 0), Vector3(1.6, 0.6, 0.06), PI * 0.5], [Vector3(-1.8, 0.33, 0), Vector3(1.6, 0.6, 0.06), PI * 0.5]]:
		parts.append(["plank", G.xf_arr(Transform3D(Basis(Vector3.UP, q[2]), q[0])), G.arr(q[1]), {"nail": true}, 120.0])
	Vehicle.restore({"xf": G.xf_arr(Transform3D(Basis.IDENTITY, s + Vector3(2.0, 0.3, -5.0))), "water": 0.0, "moored": true, "sunk": false, "folk": "", "parts": parts})
	var box: Vehicle = G.game.vehicles.get_child(-1)
	await t.sec(5.0)
	G.water.amp = 0.45
	var all: Array = G.game.vehicles.get_children()
	var bare := 0
	var cuts := 0
	var frames := 0
	for i in 400:
		await t.get_tree().process_frame
		await t.get_tree().physics_frame
		P.global_position = s + Vector3(sin(i * 0.03) * 9.0, 2.0, 7.0)
		if i < 5:
			continue
		frames += 1
		cuts = maxi(cuts, int(Bilge._sent.get("hulls", 0)))
		for v: Vehicle in all:
			var b := v.bilge
			if b.held and not b.slot and (b._lid == null or not b._lid.visible):
				bare += 1
	t.ok(box.bilge.held and all.size() == 7, "корпусов с воздухом внутри: %d" % all.filter(func(v: Vehicle) -> bool: return v.bilge.held).size())
	t.ok(bare == 0, "за %d кадров моря внутри лодок не было ни разу (%d)" % [frames, bare])
	t.ok(cuts == 0, "и шейдеру воды резать нечего: вырезов %d" % cuts)
	# Глаза ниже борта: крышка бы мешала, вода вырезается в шейдере.
	var low: Vehicle = all[3]
	P.global_position = low.global_transform * Vector3(0, 0.45, 0.4) - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	await t.sec(0.5)
	t.ok(low.bilge.slot and not low.bilge._lid.visible, "лёг на дно лодки - вырез вместо крышки")
	# Пробоина: вода прибывает, пока не сравняется с морем. Туда-сюда на волне она не прыгает.
	P.global_position = s + Vector3(0, 2.0, 7)
	box._burst(box.parts[1])
	box.flood(0.0)
	for k: float in [0.3, 0.6, 0.85, 0.95]:
		var was: bool = box.bilge.full
		var flips := 0
		for i in 240:
			box.flood(k)  # держим уровень, море качает вокруг
			await t.get_tree().physics_frame
			await t.get_tree().process_frame
			if box.bilge.full != was:
				flips += 1
				was = box.bilge.full
		t.ok(flips <= 1, "вода в разбитом корпусе на %d%%: переключений %d" % [int(k * 100.0), flips])
	G.water.amp = 0.18
	for v: Vehicle in all:
		v.lost = true
		v.queue_free()


## Киль и фальшкиль под ним - одно целое: отвесная черта снизу вверх не выходит между ними на воздух ни вблизи, ни издали.
func _solid(t: Node) -> void:
	for name: String in Dinghy.KINDS + Dinghy.SHIPS + (["sloop", "galleon"] as Array[String]):
		var k: Build.Piece = null
		for p: Build.Piece in Shipwright.parts(name):
			if p.data.get("form", "") == "keel":
				k = p
		for step in 3:
			var v := Shaped.soup("keel", k.size, k.data, true, step == 2, step == 1).v
			var worst := 0.0
			var where := 0.0
			var seen := 0
			for i in 41:
				var x := lerpf(-k.size.x * 0.5, k.size.x * 0.5, i / 40.0) + 0.003
				for z: float in [-0.031, 0.007, 0.043]:
					var hits := []
					for j in range(0, v.size() - 2, 3):
						var a := v[j]
						var b := v[j + 1]
						var c := v[j + 2]
						var d := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
						if absf(d) < 1e-9:
							continue
						var m := ((x - a.x) * (c.z - a.z) - (c.x - a.x) * (z - a.z)) / d
						var n := ((b.x - a.x) * (z - a.z) - (x - a.x) * (b.z - a.z)) / d
						if m >= 0.0 and n >= 0.0 and m + n < 1.0:
							hits.append([a.y + (b.y - a.y) * m + (c.y - a.y) * n, signf(d)])
					hits.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
					var depth := 0.0
					for j in hits.size() - 1:
						depth += float(hits[j][1]) * float(hits[0][1])
						if absf(depth) < 0.5 and float(hits[j][0]) < 0.0:
							var g := float(hits[j + 1][0]) - float(hits[j][0])
							if g > worst:
								worst = g
								where = x
					seen += int(hits.size() >= 2)
			t.ok(seen > 100 and worst < 0.003, "%s, %s: киль без щели снизу, самая большая %.0f мм у x %.2f из %.1f, лучей %d" % [name, ["вблизи", "подальше", "издали"][step], worst * 1000.0, where, k.size.x, seen])
