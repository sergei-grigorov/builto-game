extends RefCounted
## Верхние этажи: жильцы утром сами сходят по лестнице на улицу, а вечером поднимаются к себе. Никто не прыгает через перила и не
## застревает на галерее.


func run(t: Node, seed_v: int) -> void:
	var H: RefCounted = load("res://tests/run_homes.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.time = 3.5
	var F := G.folk
	for q in F.around(G.player.global_position, 3):
		if q.style in ["wood", "stone"]:
			_near.append(q)
	_near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.has("hist")) < int(b.has("hist")))
	var v := await _roomy(t, false)
	F.era = {"brick": true, "iron": true, "tiles": true}
	var flats := []
	await _ways(t, H, v)
	v = await _roomy(t, true)
	for k: String in ["house", "tall", "tower3", "stone2"]:
		v.erase("next")
		H._start(F, v, k)
		F._finish(v)
		var at := G.vec(v.plots[-1])
		var n := F.dwellings(v).filter(func(p: Vector3) -> bool: return G.flat(p - at).length() < 0.1 and (p.y > at.y + 1.0 or k == "house"))
		for p: Vector3 in n:
			flats.append([k, p])
	print("    квартир: ", flats.size())
	t.ok(flats.size() >= 5, "домам хватило места: квартир %d" % flats.size())
	var c := G.vec(v.plots[-3]).lerp(G.vec(v.plots[-1]), 0.5)
	await t.put(c + Vector3(0, 14.0, 0))
	G.player.set_physics_process(false)
	var trace := OS.get_cmdline_user_args().size() > 3
	await t.sec(10.0)
	F._people(v)
	var who := []
	for q: Person in F.people:
		while who.size() < flats.size() and not G.terrain.loaded(flats[who.size()][1]):
			flats.remove_at(who.size())  # дом далеко: там жизнь не идёт
		if q.village == v and not q.guest and not q.kid and who.size() < flats.size():
			q.home = (flats[who.size()][1] as Vector3) + Vector3(0, 0.4, 0)
			q.global_position = q.home
			q.state = "sleep"
			who.append(q)
	var names := who.map(func(q: Person) -> Array: return [q.pname, q.index])
	var seen := {}  # кого за каким делом видели в последний раз
	G.sky.time = 4.0 + 5.3 / 24.0
	await t.sec(3.0)
	for i in who.size():
		print("    ", flats[i][0], " спит на ", snappedf(who[i].global_position.y - G.world.top(who[i].global_position.x, who[i].global_position.z), 0.1), " м")
	G.sky.time = 4.0 + 8.3 / 24.0
	for q: Person in who:
		q._t = 0.0
	var down := {}
	var fall := {}
	var last := {}
	for s in 300:
		await t.sec(0.1)
		G.sky.time = 4.0 + 8.3 / 24.0
		for i in who.size():
			if not is_instance_valid(who[i]):
				continue
			var q: Person = who[i]
			seen[q.index] = "%s, %s, шаги %s, гость %s" % [(q.brain.get_script() as Script).get_global_name() if q.brain else "житель", q.state, q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", ""))), q.guest]
			var p := q.global_position
			var h := p.y - G.world.top(p.x, p.z)
			if q.velocity.y < -5.5:
				fall[i] = minf(float(fall.get(i, 0.0)), q.velocity.y)
			if not down.has(i) and h < 0.9 and G.flat(p - q.home).length() > 4.2:
				down[i] = s * 0.1
				print("    ", flats[i][0], " вышел за ", s * 0.1, " с")
			last[i] = p
			if trace and s % 100 == 0 and not down.has(i):
				print("      ", s / 10, " ", i, " ", q.state, " ", (p - q.home).snappedf(0.1), " ", q._way.size(), " d ", snappedf(p.distance_to(G.player.global_position), 0.1))
		if down.size() == who.size():
			break
	for i in who.size():
		if not down.has(i) and is_instance_valid(who[i]):
			var q: Person = who[i]
			print("      ", q.brain, " ", G.terrain.loaded(q.global_position), " ", q.is_physics_processing(), " ", q._lying, " ", q.dead, " ", q._t, " ", q.is_inside_tree(), " ", q.guest)
			print("    не вышел ", flats[i][0], ": ", q.state, " ", q.global_position - q.home, " цель ", q._goal - q.global_position)
	t.ok(down.size() == who.size(), "утром спустились %d из %d" % [down.size(), who.size()])
	t.ok(fall.is_empty(), "никто не падал: %s" % fall)
	await t.sec(1.5)
	var held := F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q._held).size()
	t.ok(_open(c) <= held, "двери за собой закрывают: открыто %d, проходят сейчас %d" % [_open(c), held])
	# Вечер.
	var up := {}
	var lost := 0
	for s in 900:
		G.sky.time = 4.0 + 23.2 / 24.0
		await t.sec(0.1)
		for i in range(who.size() - 1, -1, -1):
			if not is_instance_valid(who[i]):
				# Ушёл с глаз за делом: ночь смотрим по остальным. А вот пропасть без причины никто не должен.
				var no: int = names[i][1]
				var why := ""
				if F.lumber.list.any(func(e: Dictionary) -> bool: return e.v == v.id and (e.who as Array).any(func(x: Variant) -> bool: return int(x) == no)):
					why = "ушёл за лесом"
				elif Kin.rec(v, no).is_empty():
					why = "в деревне больше не живёт, ватаг в пути %d" % F.exodus.bands.size()
				elif F.trek.list.any(func(e: Dictionary) -> bool: return str(e.get("from", "")) == str(v.id)):
					why = "путники из деревни в дороге"
				print("    пропал из виду: %s №%d из %s, видели: %s, причина: %s" % [names[i][0], no, flats[i][0], seen.get(no, "-"), why if why != "" else "не ясна"])
				lost += int(why == "")
				names.remove_at(i)
				who.remove_at(i)
				flats.remove_at(i)
				up.clear()
		for i in who.size():
			var q: Person = who[i]
			seen[q.index] = "%s, %s, шаги %s, %.0f м от игрока, гость %s" % [(q.brain.get_script() as Script).get_global_name() if q.brain else "житель", q.state, q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", ""))), q.global_position.distance_to(G.player.global_position), q.guest]
			if s == 0:
				q._t = 0.0
				q._steps.clear()
			if not up.has(i) and q.state == "sleep" and absf(q.global_position.y - q.home.y) < 1.2 and G.flat(q.global_position - q.home).length() < 4.0:
				up[i] = s * 0.1
				print("    ", flats[i][0], " лёг за ", s * 0.1, " с")
			elif not up.has(i) and s % 200 == 0:
				seen["way%d" % q.index] = (seen.get("way%d" % q.index, []) as Array) + [q.global_position.snappedf(0.1)]
			if trace and s % 100 == 0 and not up.has(i):
				print("      ", s / 10, " ", i, " ", q.state, " ", (q.global_position - q.home).snappedf(0.1), " ", q._way.size(), " d ", snappedf(q.global_position.distance_to(G.player.global_position), 0.1), " цель ", (q._goal - q.home).snappedf(0.1), " ", snappedf(q._stuck, 0.1), " ", q.brain)
		if up.size() == who.size():
			break
	for i in who.size():
		if not up.has(i):
			var q: Person = who[i]
			var near := {}
			print("    где был каждые 20 с: ", seen.get("way%d" % q.index, []))
			for id in G.build.structure.near(q.global_position, 3.0):
				var b: Build.Piece = G.build.parts.get(id)
				if b:
					near[b.item] = (b.xf.origin - q.global_position).snappedf(0.1)
			print("    не дошёл ", flats[i][0], ", ", q.pname, ", до игрока ", snappedf(q.global_position.distance_to(G.player.global_position), 0.1), ", земля ", G.terrain.loaded(q.global_position), ", дальний ", q._afar, ", где ", q.global_position.snappedf(0.1), ", отвернул ", q._veer, ", разум ", str((q.brain.get_script() as Script).resource_path.get_file(), " ", q.brain.label(q).get_slice("\n", 0)) if q.brain else "-", ", тревога ", q.alarm, ", шаги ", q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", "")) + (" фонарь" if e.has("lamp") else " огонь" if e.has("hearth") else "")), ", ждёт дорогу ", q._queued, ", путь ", q._path.size(), ", _t ", snappedf(q._t, 0.1), ", цель ", (q._goal - q.home).snappedf(0.1), ": ", q.state, " ", (q.global_position - q.home).snappedf(0.1), " рядом ", near, " ", q._dodge, " ", G.ray(q.global_position + Vector3(0, 0.6, 0), q.global_position + Vector3(0, 0.6, 0) + ((q._goal - q.global_position) * Vector3(1, 0, 1)).normalized() * 1.5, q.collision_mask, [q.get_rid()]))
	t.ok(lost == 0, "без причины никто не пропал: %d" % lost)
	t.ok(up.size() == who.size() and who.size() >= 3, "к ночи поднялись и легли %d из %d" % [up.size(), who.size()])


func _open(c: Vector3) -> int:
	var n := 0
	for id in G.build.structure.near(c, 40.0):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.item == "door" and q.data.get("open", false):
			n += 1
	return n


var _near: Array = []  # деревни вокруг: хутор мал, всем видам домов на одном тесно


## Деревня, где ещё есть место под большой дом. fresh - та, где проверка пока не строила.
func _roomy(t: Node, fresh: bool) -> Dictionary:
	if fresh:
		_near.pop_front()
	while _near.size() > 1 and G.folk._find_place(_near[0], 4.4, true) == Vector3.INF:
		_near.pop_front()
	var v: Dictionary = _near[0]
	await t.put(v.p + Vector3(40, 1, 0))
	await t.sec(5.0)
	v.pop = 14
	(v.queue as Array).clear()
	return v


## Дорожка у каждого вида домов: под ногами опора, а на пути ни столбов, ни стен.
func _ways(t: Node, H: RefCounted, v: Dictionary) -> void:
	var trace := OS.get_cmdline_user_args().size() > 3
	var F := G.folk
	var was: String = v.style
	var knows: Dictionary = v.knows
	for m: String in ["house", "rich", "barrack", "tall", "tower3", "manor", "loft", "tall/log", "tower3/log", "manor/log", "stone2", "stone3", "stilt"]:
		if trace and not m in ["house", "loft"]:
			continue
		var k := m.get_slice("/", 0)
		if k != "loft" and F._find_place(v, 4.4, true) == Vector3.INF:
			v = await _roomy(t, false)
			was = v.style
			knows = v.knows
		v.knows = knows.duplicate()
		if m.ends_with("log"):
			(v.knows as Dictionary).erase("brick")
		v.style = "stilt" if k == "stilt" else was
		H._start(F, v, "house" if k == "stilt" else k)
		var made: Array = (v.queue as Array).duplicate(true)
		F._finish(v)
		if k == "loft" and (v.get("loft", {}) as Dictionary).is_empty():
			print("    надстраивать нечего: дома каталога кладут заново целиком")
			continue
		var i: int = v.plots.size() - 1 if k != "loft" else int((v.loft as Dictionary).keys()[0])
		var at := G.vec(v.plots[i])
		if Folk.TALL.has(k):
			# Лестница выходит на улицу: до соседних построек от неё остаётся проход.
			var tight := []
			for e in v.plots.size() - 1:
				if not v.done[e] in ["fire", "wall", "mend"] and Folk._stair(v, at, Folk.TALL[k]).any(func(o: Vector2) -> bool: return o.distance_to(G.flat(G.vec(v.plots[e]))) < Folk.NEAR_STAIR):
					tight.append("%s в %.1f м" % [v.done[e], G.flat(G.vec(v.plots[e]) - at).length()])
			t.ok(tight.is_empty(), "%s: лестница не упирается в соседей: %s" % [m, tight])
		await t.put(at + Vector3(0, 16.0, 0))
		await t.sec(4.0)
		await t.till(func() -> bool: return G.terrain.loaded(at) and not G.ray(at + Vector3(0, 30, 0), at - Vector3(0, 5, 0), G.LAYER_TERRAIN).is_empty(), 20.0)
		var bad := PackedStringArray()
		var n := 0
		for q: Array in made:
			if q.size() > 3 and q[3] is Dictionary and q[3].has("fire"):
				continue  # очаг чертежа - огонь, а не деталь
			var o: Vector3 = (q[1] as Transform3D).origin
			if not Array(G.build.structure.near(o, 0.4)).any(func(id: int) -> bool: return G.build.parts.has(id) and G.build.parts[id].item == q[0] and G.build.parts[id].xf.origin.distance_to(o) < 0.05):
				bad.append("выпала %s %s %s" % [q[0], ((v.get("_f", Transform3D.IDENTITY) as Transform3D).affine_inverse() * o).snappedf(0.01), q[2]])
		for home: Vector3 in F.dwellings(v):
			if G.flat(home - at).length() > 3.0:
				continue
			var d := Doorway.of(v, home + Vector3(0, 0.4, 0))
			if d.is_empty():
				bad.append("нет дороги")
				continue
			n += 1
			var way: PackedVector3Array = d.way
			var ball := SphereShape3D.new()
			ball.radius = 0.17
			var sp := PhysicsShapeQueryParameters3D.new()
			sp.shape = ball
			sp.collision_mask = G.LAYER_BUILD
			for j in way.size() - 1:
				var legs := ceili(way[j].distance_to(way[j + 1]) / 0.2)
				var steep := absf(way[j + 1].y - way[j].y) > 2.0 and G.flat(way[j + 1] - way[j]).length() < 0.2
				for s in legs + 1:
					var p := way[j].lerp(way[j + 1], float(s) / legs)
					if not steep and G.ray(p + Vector3(0.12, 0.45, 0.12), p + Vector3(0.12, -0.75, 0.12), G.SOLID).is_empty() and not (j < way.size() - 2 and way[j + 1].y - way[j + 2].y > 2.0 and G.flat(way[j + 1] - way[j + 2]).length() < 0.2 and s > 0) and G.ray(p + Vector3(0, 0.45, 0), p - Vector3(0, 0.75, 0), G.SOLID).is_empty():
						bad.append("нет опоры %d/%d %s" % [j, way.size(), ((d.f as Transform3D).affine_inverse() * p).snappedf(0.01)])
					sp.transform.origin = p + Vector3(0, 1.0, 0)
					for h: Dictionary in G.game.get_world_3d().direct_space_state.intersect_shape(sp, 4):
						var q := G.build.piece_at(h.collider, h.shape)
						if q == null or q.item != "door" and not (steep and q.item in ["ladder", "plank"]):
							bad.append("%s на %d/%d %s" % [q.item if q else str(h.collider), j, way.size(), (d.f as Transform3D).affine_inverse() * p])
							var near := range(v.plots.size()).filter(func(e: int) -> bool: return e != i and G.flat(G.vec(v.plots[e]) - p).length() < 9.0)
							if bad.size() < 3 and q:
								print("      %s: %s размером %s место %s, дом %s, рядом %s" % [m, q.item, q.size, q.xf.origin.snappedf(0.01), at.snappedf(0.1), near.map(func(e: int) -> String: return "%s в %.1f м" % [v.done[e], G.flat(G.vec(v.plots[e]) - at).length()])])
		v.style = was
		v.knows = knows
		t.ok(bad.is_empty() and n > 0, "%s: дорог %d, помех %d %s" % [m, n, bad.size(), ", ".join(bad.slice(0, 5 if n else 60))])
