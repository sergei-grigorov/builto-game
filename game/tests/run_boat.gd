extends RefCounted
## Шлюпки: обводы, набор, гребля (r), море внутри лодок (w), сборка руками (b), канаты (t), лагерь с гамаками (c), дом заново (v).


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
