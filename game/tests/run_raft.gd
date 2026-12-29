extends RefCounted
## Плот из связки брёвен: на нём ставят шалаш, лежанку, очаг с вертелом, мачту с парусом и складывают доски, и всё это плывёт.

var T: Node
var V: Vehicle


func give(id: String, n := 1, more := {}) -> void:
	var b := G.player.bag
	b.slots[0] = {"id": id, "n": n}
	b.slots[0].merge(more)
	b.sel = 0
	b.touch()


func at(x: float, z: float, y := 0.16) -> Vector3:
	return V.global_transform * Vector3(x, y, z)


func stand(x: float, z: float) -> void:
	await T.put(at(x, z, 0.35))
	await T.sec(0.5)


func has(item: String) -> int:
	return V.parts.filter(func(p: Build.Piece) -> bool: return p.item == item).size()


func run(t: Node, seed_v: int) -> void:
	T = t
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	var P := G.player
	var o := Vector3.INF
	for i in 6000:
		var p := P.global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 9.0
		var ok := true
		for k in 8:
			var q := p + Vector3(cos(k * TAU / 8), 0, sin(k * TAU / 8)) * 9.0
			var l := G.world.water_level(q.x, q.z)
			if l < -900.0 or l - G.world.height(q.x, q.z) < 1.0:
				ok = false
				break
		if ok:
			o = Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
			break
	print("    вода ", o)
	P.set_physics_process(false)
	P.global_position = o + Vector3(0, 6, 8)
	await t.sec(8.0)
	var logs := []
	for i in 9:
		logs.append({"id": "log", "n": 1})
	var r := G.loose.spawn({"id": "lograft", "n": 1, "logs": logs, "mass": 9 * Items.weight(logs[0])}, Transform3D(Basis.IDENTITY, o + Vector3(0, 0.3, 0)), Vector3.ZERO)
	r.wake()
	await t.sec(2.0)
	V = Rafting.board(r)
	P.set_physics_process(true)
	await t.sec(1.5)
	t.ok(P.deck == V, "стоим на плоту")
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.slots[8] = {"id": "stick", "n": 40}
	P.bag.slots[9] = {"id": "wedge", "n": 60}
	# Очаг и вертел.
	await stand(0.0, 1.0)
	give("hearth")
	await t.aim(at(0.7, -0.6))
	print("    ", t.names())
	await t.do("Поставить")
	await t.sec(0.4)
	var fires := G.fires.aboard(V)
	t.ok(fires.size() == 1, "очаг стоит на плоту")
	if fires.size() == 1:
		give("spit")
		await t.aim(fires[0].global_position + Vector3(0, 0.2, 0))
		print("    ", t.names())
		await t.do("Поставить")
		give("firewood", 4)
		await t.sec(0.3)
		fires[0].add_fuel("firewood")
		fires[0].ignite()
		t.ok(fires[0].on == "spit" and fires[0].lit, "вертел над огнём, горит")
	# Доски складываем.
	give("plank", 4)
	await stand(-0.2, 0.6)
	for i in 4:
		await t.aim(at(-1.2, -0.3 if i == 0 else -0.2, 0.2))
		if i == 0:
			print("    ", t.names())
		await t.do("Положить")
		await t.sec(0.2)
	t.ok(has("lashed") == 4, "доски сложены: %d" % has("lashed"))
	await t.shot("r_camp")
	# Что угодно: руда, глина, молоток.
	await stand(0.9, 1.0)
	var k0 := has("lashed")
	for q: Array in [["ore_iron", 8, Vector3(0.9, 0.16, 1.75)], ["clay", 12, Vector3(0.2, 0.16, 1.7)], ["hammer_stone", 1, Vector3(1.2, 0.16, 0.3)]]:
		if not Items.has(q[0]):
			print("    нет вещи ", q[0])
			continue
		give(q[0], q[1])
		await t.aim(V.global_transform * (q[2] as Vector3))
		print("    ", t.names())
		await t.do("Положить")
		await t.sec(0.3)
	t.ok(has("lashed") == k0 + 3, "погрузили: %d, груз %s" % [has("lashed") - k0, str(Rafting.burden(V))])
	await t.shot("r_load")
	P.bag.slots[0] = {}
	P.bag.touch()
	await t.aim(at(0.9, 1.75, 0.2))
	print("    ", t.names())
	await t.do("Взять")
	await t.sec(0.2)
	t.ok(P.bag.count("ore_iron") == 8 and has("lashed") == k0 + 2, "руду забрали: %d" % P.bag.count("ore_iron"))
	# Мачта и парус.
	give("log")
	P.acts.pose = 0
	for i in 5:
		await t.aim(at(0.0, -1.5))
		var p: Dictionary = P.acts._plan
		if not p.is_empty() and absf((p.xf as Transform3D).basis.x.y) > 0.8:
			break
		await t.do("Положение: %s" % "само") if t.has_act("Положение: само") >= 0 else await t.do("Положение")
	print("    ", t.names())
	await stand(0.0, 0.4)
	await t.aim(at(0.0, -1.5))
	await t.do("Строить")
	await t.sec(0.4)
	print("    брёвен в плоту и мачте ", has("log"))
	var mast: Build.Piece = null
	for p in V.parts:
		if p.item == "log" and not p.data.has("raft"):
			mast = p
	t.ok(mast != null and absf(mast.xf.basis.x.y) > 0.8, "мачта стоит")
	if mast:
		give("yard")
		await t.aim(V.global_transform * (mast.xf.origin + Vector3(0, 0.9, 0.1)))
		print("    ", t.names())
		await t.do("Строить") if t.has_act("Строить") >= 0 else await t.do("Поставить")
		await t.sec(0.3)
		t.ok(V.rig.spars.size() == 1, "рея на мачте")
		give("sailcloth", 6)
		await t.aim(V.global_transform * (mast.xf.origin + Vector3(0, 0.9, 0.1)))
		print("    ", t.names())
	# Шалаш на корме.
	await stand(1.0, 0.2)
	for z: float in [1.6]:
		give("trestle", 1, {"k": 2})
		await t.aim(at(-0.9, z - 0.1))
		if t.names() == " | ":
			print("    пусто под прицелом: ", P.acts.hit, " на ", P.deck, " глаза ", V.global_transform.affine_inverse() * P.eye(), " мёртв ", P.dead)
			await t.aim(at(-0.9, z - 0.1))
		print("    ", t.names(), P.acts._plan.get("bad", ""))
		await t.do("Поставить") if t.has_act("Поставить") >= 0 else await t.do("Строить")
		await t.sec(0.3)
	t.ok(has("trestle") >= 1, "козелки стоят: %d" % has("trestle"))
	await t.shot("r_all")
	var f0 := V.global_position
	print("    масса %.0f, центр y %.2f, вода %.2f, наклон %.2f" % [V.mass, V.global_position.y, G.water.level(V.global_position), V.global_basis.y.y])
	t.ok(V.global_basis.y.y > 0.98 and V.global_position.y > G.water.level(V.global_position) - 0.16, "плот держит груз и не кренится")
	# Плывёт вместе со всем.
	var rel: Vector3 = V.global_transform.affine_inverse() * fires[0].global_position if fires.size() > 0 else Vector3.ZERO
	give("paddle")
	for i in 10:
		V.paddle(-V.global_basis.z)
		await t.sec(0.6)
	t.ok(V.global_position.distance_to(f0) > 1.0, "прошли %.1f м" % V.global_position.distance_to(f0))
	if fires.size() > 0:
		t.ok((V.global_transform.affine_inverse() * fires[0].global_position).distance_to(rel) < 0.08, "очаг едет с плотом")
	Rafting.loosen(V)
	await t.sec(0.2)
	t.ok(is_instance_valid(V) and not V.lost, "нагруженный плот не развязать")
	# Сохранение.
	var sv := V.save()
	var fs := G.fires.save()
	t.ok(not (fs.back().on_v as Array).is_empty(), "огонь помнит, где стоит: %s" % str(fs.back().on_v[0] if not fs.back().on_v.is_empty() else ""))
	t.ok((sv.parts as Array).size() == V.parts.size(), "сохраняются все детали: %d" % V.parts.size())
	P.set_physics_process(false)
	P.global_position = at(5.0, -5.0, 4.0)
	await t.aim(at(0, 0, 0.5))
	await t.sec(0.5)
	await t.shot("r_view")
	await _hut(t)
	await _joined(t, o)
	await _squad(t, Y)


## Шалаш целиком: вторые козелки, перекладина, остов, ветки; внутрь можно забраться. Потом парус тянет плот, и всё переживает загрузку.
func _hut(t: Node) -> void:
	var P := G.player
	for f in G.fires.aboard(V):
		f.put_out()  # стоим рядом долго, а огонь жжётся
		f.coals = 0.0
	P.health = 100.0
	P.set_physics_process(true)
	for p: Build.Piece in V.parts.duplicate():
		if p.item == "trestle":
			V._free_part(p)
	# Доски привязаны там, куда упали, - бывает, что и под вторыми козелками: на груз их не ставят. Освобождаем место, как сделал бы игрок.
	for p: Build.Piece in V.parts.duplicate():
		if p.item == "lashed" and Vector2(p.xf.origin.x + 0.55, p.xf.origin.z + 0.6).length() < p.size.length() * 0.5 + 0.7:
			V._free_part(p)
	await stand(0.9, 0.0)
	for z: float in [1.6, -0.6]:
		var n := has("trestle")
		for i in 4:  # плот качает, прицел может соскочить
			if has("trestle") > n:
				break
			give("trestle", 1, {"k": 3})
			await t.aim(at(-0.55, z))
			if t.has_act("Поставить") < 0 or P.acts._plan.get("bad", "") != "":
				print("    козелки у ", z, ", заход ", i, ": ", t.names(), " ", P.acts._plan.get("bad", ""), ", на плоту ", V.parts.map(func(p: Build.Piece) -> String: return "%s %s" % [p.item, p.xf.origin.snappedf(0.1)]))
			await t.do("Поставить")
			await t.sec(0.3)
	t.ok(has("trestle") == 2, "козелки: %d" % has("trestle"))
	give("hammock")
	await t.aim(at(-0.55, 0.5))
	print("    ", t.names())
	await t.do("Поставить")
	await t.sec(0.4)
	t.ok(has("hammock") == 1, "гамак между козелками")
	await t.shot("r_hammock")
	for p: Build.Piece in V.parts.duplicate():
		if p.item == "hammock":
			V._free_part(p)
	give("stick", 20)
	var tr: Build.Piece = V.parts.filter(func(p: Build.Piece) -> bool: return p.item == "trestle")[0]
	await t.aim(V.global_transform * Camp.fork(tr))
	print("    ", t.names(), " ", P.acts._plan.get("bad", ""))
	await t.do("Поставить")
	await t.sec(0.3)
	var ridge: Array = V.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("camp", "") == "ridge")
	t.ok(ridge.size() == 1, "перекладина легла")
	if ridge.is_empty():
		return
	for i in 4:
		give("stick", 20)
		await t.aim(V.global_transform * ((ridge[0] as Build.Piece).xf * Vector3(-0.8 + i * 0.5, 0, 0)))
		if i == 0:
			print("    ", t.names(), " ", P.acts._plan.get("bad", ""))
		await t.do("Поставить")
	var raf := V.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("camp", "") == "rafter").size()
	t.ok(raf >= 3, "остов: %d" % raf)
	for i in 4:
		give("bough_fir", 10)
		await t.aim(V.global_transform * ((ridge[0] as Build.Piece).xf * Vector3(-0.6 + (i % 2) * 0.9, -0.35, 0.3)))
		if i == 0:
			print("    ", t.names(), " ", P.acts._plan.get("bad", ""))
		await t.do("Поставить")
	var top := V.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("camp", "") == "bough").size()
	t.ok(top >= 3, "веток на скате: %d" % top)
	P.bag.slots[0] = {}
	P.bag.touch()
	await t.aim(V.global_transform * Camp.fork(tr))
	print("    ", t.names())
	await t.do("Забраться внутрь")
	await t.sec(1.0)
	t.ok(P.rest == "sit" and P.deck == V, "сидим в шалаше на плоту")
	P.stand_up()
	await t.shot("r_hut")
	# Парус.
	await stand(0.9, 0.6)
	give("sailcloth", 8)
	for q: Build.Piece in V.rig.spars:
		await t.aim(V.global_transform * q.xf.origin)
		print("    ", t.names())
		await t.do("Пришнуровать")
		await t.sec(0.5)
		await t.aim(V.global_transform * q.xf.origin)
		print("    ", t.names())
		q.data.up = 1.0
	G.sky.wind = 1.0
	var p0 := V.global_position
	await t.sec(8.0)
	print("    сила ", V.rig.force(), " ход ", V.linear_velocity.length(), " прошли ", V.global_position.distance_to(p0))
	t.ok(V.global_position.distance_to(p0) > 2.0, "под парусом прошли %.1f м" % V.global_position.distance_to(p0))
	for q: Build.Piece in V.rig.spars:
		q.data.up = 0.0
	G.sky.wind = 0.2
	V.linear_velocity = Vector3.ZERO
	# Загрузка.
	var sv := V.save()
	Vehicle.restore(JSON.parse_string(JSON.stringify(sv)))
	var w := G.game.vehicles.get_child(-1) as Vehicle
	await t.sec(0.3)
	t.ok(w.parts.size() == V.parts.size() and w.is_raft() and w.rig.spars.size() == V.rig.spars.size(), "после загрузки деталей %d из %d" % [w.parts.size(), V.parts.size()])
	w.lost = true
	w.queue_free()


## Два плота вяжут в один и снова развязывают.
func _joined(t: Node, o: Vector3) -> void:
	var P := G.player
	var n0 := V.parts.size()
	var logs := []
	for i in 6:
		logs.append({"id": "log", "n": 1})
	var r := G.loose.spawn({"id": "lograft", "n": 1, "logs": logs, "mass": 6 * Items.weight(logs[0])}, V.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.4), Vector3(4.0, 0.2, 0.6)), Vector3.ZERO)
	r.wake()
	await t.sec(1.0)
	var b := Rafting.board(r, false)
	b.parts[-1].data["mark"] = 1
	P.set_physics_process(true)
	await stand(1.0, 0.6)
	give("rope", 6)
	for q: Vector2 in [Vector2(0.7, 1.3), Vector2(0.2, 1.1), Vector2(-0.4, 0.9), Vector2(0.9, -0.6)]:
		# Бревно, оставшееся от прежних проверок, могло подплыть под самый взгляд.
		await t.aim(at(q.x, q.y))
		if t.has_act("Связать плоты") >= 0:
			break
	print("    ", t.names())
	print("    до второго ", b.global_position.distance_to(V.global_position), " сидят ", b.lost, b.sunk, " пара ", Rafting.mate(V), " y ", b.global_position.y - V.global_position.y)
	t.ok(t.has_act("Связать плоты") >= 0, "второй плот рядом: можно связать")
	await t.do("Связать плоты")
	await t.sec(1.5)
	t.ok(Rafting.rects(V).size() == 2 and V.parts.size() == n0 + 6, "один плот из двух связок, деталей %d" % V.parts.size())
	t.ok(V.global_basis.y.y > 0.98, "держится ровно")
	await t.put(at(2.6, 0.0, 0.4))
	await t.sec(1.0)
	t.ok(P.deck == V, "перешли на второй")
	P.set_physics_process(false)
	P.global_position = at(5.0, -4.0, 4.5)
	await t.aim(at(1.2, 0, 0.2))
	await t.sec(0.6)
	await t.shot("r_join")
	P.global_position = at(0.0, 0.0, 0.4)
	var n := Rafting.split(V)
	await t.sec(2.0)
	t.ok(n == 2 and Rafting.rects(V).size() == 1 and V.parts.size() == n0, "развязали: %d, на первом деталей %d из %d" % [n, V.parts.size(), n0])
	t.ok(G.fires.aboard(V).size() == 1, "очаг остался на своём")


## Отряд без шлюпок вяжет плоты, идёт за игроком по воде и бросает их у берега.
func _squad(t: Node, Y: RefCounted) -> void:
	var P := G.player
	var s: Squad = G.folk.squad
	var v: Dictionary = G.folk.around(P.global_position, 12)[0]
	s.mates.clear()
	for i in 6:
		s.mates.append({"village": v.id, "index": 500 + i, "name": "Л%d" % i, "trade": "wood", "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(P.global_position)})
	s.store = {"raft": 2}  # связаны на берегу заранее: на воде из брёвен сам собой плот не появится
	P.set_physics_process(true)
	await stand(0.0, 0.8)
	await t.sec(2.0)
	print("    ", s.by_boat())
	await t.sec(5.0)
	t.ok(s.afloat and s._fleet.size() == 2 and s.count("raft") == 2, "отряд на плотах: %d" % s._fleet.size())
	if s._fleet.size() > 0:
		await Y._look(t, (s._fleet[0] as Node3D).global_position + Vector3(0, 0.5, 0), Vector3(4, 2.5, 4), "r_squad")
	var was := _bundles()
	s.land_boats()
	await t.sec(1.0)
	t.ok(_bundles() == was + 2 and s.count("raft") == 0, "плоты брошены на воде: %d" % (_bundles() - was))


func _bundles() -> int:
	var n := 0
	for c: Node in G.loose.get_children():
		if c is LooseItem and (c as LooseItem).st.id == "lograft" and not c.is_queued_for_deletion():
			n += 1
	return n
