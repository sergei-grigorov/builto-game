extends RefCounted
## Берег у деревни: a - разметка и вид, w - работа жителей и лодка на козлах, t - взять и положить, p - без людей и запись.
## s - морской берег с высоты и вблизи: нет ли швов между ближней и дальней землёй.


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "a"
	if only.contains("s"):
		await _seams(t, seed_v)
		return
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var F := G.folk
	var B := F.beach
	var v: Dictionary = {}
	for q in F.around(G.player.global_position, 12):
		if v.is_empty() and F._shore(q) and Beach.find(Vector2(q.shore[0], q.shore[1]), Beach.PLAN[0], Beach._used(q)).size() >= 6:
			v = q
	t.ok(not v.is_empty(), "место: %s" % v.get("name", "-"))
	Ages.hurry(v)
	var sea := Vector3(v.shore[0], 0, v.shore[1])
	await t.put(v.p + Vector3(4, 1.0, 4))
	for i in 40:
		await t.sec(0.5)
		if Beach.has(v) and B._views.has(v.id) and v.get("crew"):
			break
	t.ok(Beach.has(v), "берег размечен: %s" % ", ".join((v.beach.spots as Array).map(func(s: Dictionary) -> String: return s.k)))
	if not Beach.has(v):
		return
	print("    коробок %d из %d, брёвен %d, досок %d, лодок %d, хотят коробок %d, до воды от огня %.0f м" % [Beach.count(v, "box"), Beach.cap(v, "box"), Beach.count(v, "log"), Beach.count(v, "plank"), Beach.count(v, "hull"), Beach.want(v), G.flat(sea).distance_to(G.flat(v.fire))])
	if only.contains("a"):
		await _view(t, Y, v)
	if only.contains("w"):
		await _work(t, Y, v)
	if only.contains("t"):
		await _take(t, v)
	if only.contains("p"):
		await _far(t, v)


func _at(s: Dictionary) -> Vector3:
	return Vector3(s.xf[9], s.xf[10], s.xf[11])


func _view(t: Node, Y: RefCounted, v: Dictionary) -> void:
	var B := G.folk.beach
	var all: Array = v.beach.spots
	var bad := 0
	for i in all.size():
		var p := _at(all[i])
		var l := G.world.water_level(p.x, p.z)
		if l > -900.0 and p.y < l + 0.1 or G.world.road(p.x, p.z) > 0.2 or absf(G.world.top(p.x, p.z) - p.y) > 0.3:
			bad += 1
		for j in i:
			if _at(all[j]).distance_to(p) < 3.6:
				bad += 1
		for k in (v.plots as Array).size():
			if v.done[k] not in ["wall", "pier", "port", "wharf"] and not Folk.FLEET.has(v.done[k]) and G.flat(G.vec(v.plots[k])).distance_to(G.flat(p)) < 5.5:
				bad += 1
	t.ok(bad == 0, "штабели на суше, не на дорогах, не в домах и не друг на друге")
	await t.sec(3.0)
	var S: Beach.Strand = B._views[v.id]
	var tris := 0
	for k: String in S.mm:
		tris += (S.mm[k] as MultiMeshInstance3D).multimesh.instance_count * (S.mm[k] as MultiMeshInstance3D).multimesh.mesh.get_faces().size() / 3
	print("    сеток %d, треугольников %d" % [S.mm.size(), tris])
	t.ok(S.mm.size() <= 11 and tris < 60000, "берег рисуется немногими сетками")
	var c := Vector3.ZERO
	for s: Dictionary in all:
		c += _at(s) / all.size()
	var f := G.arr_xf(all[0].xf).basis
	await Y._look(t, c + Vector3(0, 0.5, 0), f * Vector3(4, 7, -13), "strand_sea")
	await Y._look(t, c + Vector3(0, 0.5, 0), f * Vector3(-7, 4.0, 11), "strand_land")
	for s: Dictionary in all:
		if s.k in ["box", "skiff", "net"]:
			await Y._look(t, _at(s) + Vector3(0, 0.6, 0), f * Vector3(2.6, 1.6, 3.4) * (1.5 if s.k == "skiff" else 1.0), "strand_" + str(s.k))


## Люди носят товар туда и обратно, пилят и собирают лодку.
func _work(t: Node, Y: RefCounted, v: Dictionary) -> void:
	var B := G.folk.beach
	(v.queue as Array).clear()
	v.stage = ""
	v.work = -50.0
	# Час, когда у воды держат больше всего товара; через полкруга его убирают.
	var hi := fposmod((0.25 - float(absi(hash(v.id)) % 100) / 100.0) * 0.5, 0.5)
	hi += 0.5 if hi < 0.27 else 0.0
	var lo := hi + (0.25 if hi < 0.52 else -0.25)
	var day := floorf(G.sky.time)
	G.sky.time = day + hi
	print("    хотят %d, потом " % Beach.want(v))
	var skiff: Dictionary = Beach.spots(v, "skiff")[0] if not Beach.spots(v, "skiff").is_empty() else {}
	if not skiff.is_empty():
		skiff.n = 0
		skiff.st = "build"
		for i: int in Beach.standing(skiff):
			G.build.remove((Beach.standing(skiff)[i] as Build.Piece).id)
		skiff.erase("on")
	v.food = 5.0 * int(v.pop)
	for s: Dictionary in Beach.spots(v, "box"):
		for b: Array in s.got:
			B._push(v, b)
		s.got = []
	B.touch(v)
	var c := Vector3(v.shore[0], 0, v.shore[1])
	c = _at(v.beach.spots[0])
	await t.put(c + Vector3(3, 1.5, 3))
	G.player.set_physics_process(false)
	Engine.time_scale = 3.0
	var sum := _goods(v)
	var most := 0
	var least := 99
	var seen := {}
	var down := 0
	var last := 0
	var laid := 0
	var low := false
	for i in 300:
		await t.sec(1.5)
		G.sky.rain = 0.0
		G.sky.time = day + (lo if low else hi)
		if most > 3 and i > 100 or i > 160:
			low = true
		for j: Dictionary in B._jobs.values():
			seen[j.q.get_instance_id()] = true
		var n := Beach.count(v, "box")
		most = maxi(most, n)
		if n < last:
			down += 1
		last = n
		if not skiff.is_empty():
			laid = maxi(laid, int(skiff.n))
		if i == 60:
			Engine.time_scale = 1.0
			await Y._look(t, c + Vector3(0, 0.6, 0), Vector3(5, 3.2, 6), "strand_work")
			G.player.set_physics_process(false)
			Engine.time_scale = 3.0
		if most > 3 and down > 2 and (skiff.is_empty() or skiff.st == "wait"):
			break
	Engine.time_scale = 1.0
	print("    носили %d человек, коробок до %d, уносили %d раз, деталей лодки %d, состояние %s, досок %d, брёвен %d" % [seen.size(), most, down, laid, skiff.get("st", "-"), Beach.count(v, "plank"), Beach.count(v, "log")])
	t.ok(seen.size() > 1, "на берегу работают жители")
	t.ok(most > 1, "товар вынесли к воде")
	t.ok(down > 0, "и унесли обратно")
	t.ok(laid >= 6, "лодку собирают по одной детали: %d" % laid)
	t.ok(skiff.get("st", "") == "wait" or laid < 15, "готовая лодка ушла с козел")
	print("    товар был ", sum, ", стал ", _goods(v))
	await Y._look(t, c + Vector3(0, 0.6, 0), Vector3(6, 4, 8), "strand_done")


## Весь товар вместе с тем, что у воды: от переноски его не прибывает.
func _goods(v: Dictionary) -> int:
	var n := 0
	for id: String in v.get("stock", {}):
		n += int(v.stock[id])
	for s: Dictionary in Beach.spots(v, "box"):
		for b: Array in s.got:
			n += int(b[1]) if b[2] == "s" else 0
	return n


func _take(t: Node, v: Dictionary) -> void:
	var B := G.folk.beach
	var s: Dictionary = Beach.spots(v, "box")[0]
	if (s.got as Array).is_empty():
		B.put_box(v, ["cheese", 4, "f"])
		B.put_box(v, ["rope", 3, "s"])
	await t.sec(1.0)
	t.hold("")
	var n0 := Beach.count(v, "box")
	var rep := int(v.rep)
	await t.put(_at(s) + G.arr_xf(s.xf).basis * Vector3(0, 0.6, 2.1))
	await t.aim(_at(s) + Vector3(0, 0.35, 0.3))
	print("    кнопки: ", t.names(), " | ", G.player.acts.label.replace("\n", " / "))
	var got: Array = (s.got as Array).duplicate(true)
	t.ok(await t.do("Забрать товар"), "забрал коробку")
	await t.sec(0.6)
	t.ok(Beach.count(v, "box") == n0 - 1, "на берегу стало меньше: %d -> %d" % [n0, Beach.count(v, "box")])
	var took: Array = got.filter(func(b: Array) -> bool: return G.player.bag.count(b[0]) >= int(b[1]))
	t.ok(not took.is_empty(), "товар в рюкзаке")
	print("    имя было ", rep, ", стало ", int(v.rep))
	if not took.is_empty():
		t.hold(took[0][0])
		await t.aim(_at(s) + Vector3(0, 0.35, 0.3))
		print("    кнопки: ", t.names())
		var th := float(v.get("thank", 0.0))
		t.ok(await t.do("Оставить деревне"), "положил обратно")
		await t.sec(0.6)
		t.ok(Beach.count(v, "box") == n0, "на берегу снова %d" % Beach.count(v, "box"))
		t.ok(float(v.get("thank", 0.0)) != th or int(v.rep) != rep, "деревня это заметила")
	# Доски.
	var pl: Dictionary = Beach.spots(v, "plank")[0]
	pl.n = 12
	B.touch(v)
	t.hold("")
	await t.sec(0.8)
	await t.put(_at(pl) + G.arr_xf(pl.xf).basis * Vector3(0, 0.6, 1.9))
	await t.aim(_at(pl) + Vector3(0, 0.25, 0))
	print("    кнопки: ", t.names(), " | ", G.player.acts.label.replace("\n", " / "))
	t.ok(await t.do("Взять доски"), "взял доски")
	await t.sec(0.5)
	t.ok(int(pl.n) == 8, "в штабеле осталось %d" % int(pl.n))
	# Лодка.
	var h: Array = Beach.spots(v, "hull")
	if not h.is_empty():
		h[0].n = 1
		B.touch(v)
		await t.sec(0.8)
		await t.put(_at(h[0]) + G.arr_xf(h[0].xf).basis * Vector3(1.9, 0.6, 0.6))
		await t.aim(_at(h[0]) + Vector3(0, 0.4, 0))
		print("    кнопки: ", t.names(), " | ", G.player.acts.label)
		await t.shot("strand_hull")
		var ships: int = G.game.vehicles.get_child_count()
		t.ok(await t.do("Перевернуть и столкнуть на воду"), "взялся за лодку")
		await t.sec(3.0)
		t.ok(G.game.vehicles.get_child_count() == ships + 1 and int(h[0].n) == 0, "лодка на воде")
		if G.game.vehicles.get_child_count() > ships:
			var b: Vehicle = G.game.vehicles.get_child(-1)
			t.ok(b._afloat or G.water.level(b.global_position) > -900.0, "держится на плаву")


## Без людей: прошло два дня, потом запись и чтение.
func _far(t: Node, v: Dictionary) -> void:
	var F := G.folk
	var B := F.beach
	var c0 := Beach.count(v, "box")
	await t.put(v.p + Vector3(260, 30, 0))
	G.player.set_physics_process(false)
	await t.sec(3.0)
	t.ok(not B._views.has(v.id), "издалека берега нет")
	var seen := {}
	for i in 6:
		G.sky.time += 0.21
		B._pass(v)
		seen[Beach.count(v, "box")] = true
	t.ok(seen.size() > 1, "без игрока запас меняется: было %d, потом %s" % [c0, str(seen.keys())])
	for s: Dictionary in Beach.spots(v, "skiff"):
		print("    лодка: деталей ", s.n, ", ", s.st)
	var raw := var_to_bytes(F.save())
	var back: Dictionary = bytes_to_var(raw)
	t.ok(str(back[v.id].beach.spots) == str(v.beach.spots), "берег пережил запись")
	var one := 0
	var t0 := Time.get_ticks_usec()
	for i in 20:
		B._t = 0.0
		B.tick(0.1)
	one = (Time.get_ticks_usec() - t0) / 20
	print("    ход берега, мкс: ", one)
	await t.put(v.p + Vector3(4, 1.0, 4))
	await t.sec(6.0)
	t.ok(B._views.has(v.id), "вернулся - берег на месте")
	for i in 5:
		t0 = Time.get_ticks_usec()
		B._t = 0.0
		B.tick(0.1)
		one = Time.get_ticks_usec() - t0
		await t.sec(0.2)
	print("    ход берега рядом, мкс: ", one)
	t.ok(one < 4000, "ход берега недорогой")


func _seams(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.44
	var P := G.player
	P.set_physics_process(false)
	var w := Vector3(817.4, 0.6, 362.3)
	# Ближайший морской берег к старту и ширина пляжа в разных местах.
	var home := P.global_position
	var got := false
	var wide := []
	for r in range(100, 2600, 20):
		for i in 40:
			var d := Vector3(cos(i * TAU / 40.0), 0, sin(i * TAU / 40.0))
			var q := home + d * r
			if G.world.height(q.x, q.z) < -4.0 and Seas.shore(q, 120.0) > 60.0 and wide.size() < 14:
				# Назад к берегу.
				var e := q
				while G.world.height(e.x, e.z) < 0.0 and e.distance_to(home) > 30.0:
					e -= d * 1.0
				var u := e
				while G.world.height(u.x, u.z) < 1.3 and u.distance_to(e) < 90.0:
					u -= d * 1.0
				if wide.all(func(x: Array) -> bool: return (x[0] as Vector3).distance_to(e) > 60.0):
					wide.append([e, u.distance_to(e)])
					if not got and u.distance_to(e) > 12.0:
						got = true
						w = e
	print("    ширина пляжей ", wide.map(func(x: Array) -> int: return int(x[1])))
	w.y = 0.4
	P.global_position = w + Vector3(0, 6, 0)
	await t.sec(8.0)
	var list := [[Vector3(0, 7, 24), Vector3(0, 0, 0)], [Vector3(24, 7, 0), Vector3(0, 0, 0)], [Vector3(14, 30, -40), Vector3(0, 0, 0)], [Vector3(-20, 5, -14), Vector3(0, 0, 0)]]
	for i in list.size():
		var at: Vector3 = w + list[i][1]
		await Y._look(t, at, w + list[i][0] - at, "bh_%d" % i)
		P.set_physics_process(false)
		await t.sec(5.0)
		await t.shot("bh_%d" % i)
	print("    чанки ", G.terrain._chunks.size(), " радиус ", G.terrain.radius)
