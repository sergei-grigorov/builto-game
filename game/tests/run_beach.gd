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
	for i in 120:
		await t.sec(0.5)
		if Beach.has(v) and B._views.has(v.id) and v.get("crew"):
			break
	t.ok(Beach.has(v), "берег размечен: %s" % [", ".join((v.beach.spots as Array).map(func(s: Dictionary) -> String: return s.k)) if Beach.has(v) else "нет, до деревни %.0f м, живёт %s, час %.1f" % [v.p.distance_to(G.player.global_position), F._live.has(v.id), G.sky.hour()]])
	if not Beach.has(v):
		return
	print("    коробок %d из %d, брёвен %d, досок %d, лодок %d, хотят коробок %d, до воды от огня %.0f м" % [Beach.count(v, "box"), Beach.cap(v, "box"), Beach.count(v, "log"), Beach.count(v, "plank"), Beach.count(v, "hull"), Beach.want(v), G.flat(sea).distance_to(G.flat(v.fire))])
	if only.contains("a"):
		await _view(t, Y, v)
	if only.contains("w"):
		await _work(t, Y, v)
	if only.contains("l"):
		await _launch(t, Y, v)
	if only.contains("t"):
		await _take(t, v)
	if only.contains("c"):
		# Деревня стала городком: берег размечают заново, а добро остаётся.
		var had := [Beach.count(v, "box"), Beach.count(v, "log"), Beach.count(v, "plank"), Beach.count(v, "hull")]
		v.town = true
		for i in 40:
			await t.sec(0.5)
			if int(v.beach.rank) == 1:
				break
		t.ok((v.beach.spots as Array).size() > 8, "у городка берег больше: мест %d" % (v.beach.spots as Array).size())
		t.ok(absi(Beach.count(v, "box") - int(had[0])) < 3 and Beach.count(v, "hull") == int(had[3]), "добро осталось: было %s, стало %s" % [had, [Beach.count(v, "box"), Beach.count(v, "log"), Beach.count(v, "plank"), Beach.count(v, "hull")]])
		await _view(t, Y, v)
	if only.contains("o"):
		await _old(t, v)
	if only.contains("p"):
		await _far(t, v)


func _at(s: Dictionary) -> Vector3:
	return Vector3(s.xf[9], s.xf[10], s.xf[11])


func _view(t: Node, Y: RefCounted, v: Dictionary) -> void:
	var B := G.folk.beach
	var all: Array = v.beach.spots
	var bad := 0
	# Каждая вещь в груде стоит на земле или на другой вещи, а не в воздухе: по всем деревням у воды поблизости.
	var hang: Array[String] = []
	var seen := 0
	for w: Dictionary in G.folk.around(v.p, 4):
		if not G.folk._shore(w):
			continue
		var spots: Array = w.beach.spots if Beach.has(w) else Beach.find(Vector2(w.shore[0], w.shore[1]), Beach.PLAN[0], Beach._used(w))
		for s: Dictionary in spots:
			if not s.k in ["box", "log", "plank"]:
				continue
			var q := {"k": s.k, "n": 6, "got": range(8).map(func(i: int) -> Array: return [["fish_salted", "bread", "cloth", "salt"][(i * 3 + seen) % 4], i + seen])}
			var f := G.arr_xf(s.xf)
			var list := Beach.laid(q, f)
			for i in list.size():
				var h := _gap(list, f, i)
				seen += 1
				if h > 0.05 and s.k == "box" or h > 0.12:
					hang.append("%s: %s %.2f" % [w.name, list[i][0], h])
	t.ok(seen > 40 and hang.is_empty(), "вещи в грудах лежат, а не висят: из %d висит %s" % [seen, hang.slice(0, 6)])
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


## Насколько вещь выше того, на чём лежит: земли под серединой или верха другой вещи под ней.
func _gap(list: Array, f: Transform3D, i: int) -> float:
	var b: AABB = (list[i][1] as Transform3D) * Beach.mesh(list[i][0]).get_aabb()
	var c := b.get_center()
	var out := maxf(0.0, b.position.y - Beach.under(f, c.x, c.z))
	if list[i][0] == "log" and b.size.x > 2.0:
		# Бревно лежит на концах: под каждым должна быть земля, а посередине ложбина ему не помеха.
		var t: Transform3D = list[i][1]
		out = 0.0
		for e: float in [-0.46, 0.46]:
			var p := t * Vector3(e, 0, 0)
			var h := p.y - t.basis.y.length() * 0.5 - Beach.under(f, p.x, p.z)
			# Второй ряд лежит на первом: у того же конца меряют просвет между боками брёвен. По коробкам наклонных брёвен выходила разница высот их концов.
			for j in list.size():
				if j != i and list[j][0] == "log":
					var u: Transform3D = list[j][1]
					var o := u * Vector3(clampf((p.x - u.origin.x) / maxf(u.basis.x.x, 0.1), -0.5, 0.5), 0, 0)
					if o.y < p.y - 0.05:
						h = minf(h, maxf(0.0, o.distance_to(p) - (t.basis.y.length() + u.basis.y.length()) * 0.5))
			out = maxf(out, h)
		return out
	for j in list.size():
		var o: AABB = (list[j][1] as Transform3D) * Beach.mesh(list[j][0]).get_aabb()
		var over: bool = AABB(o.position * Vector3(1, 0, 1), Vector3(o.size.x, 1, o.size.z)).intersects(AABB(b.position * Vector3(1, 0, 1), Vector3(b.size.x, 1, b.size.z)))
		if j != i and over and o.position.y < b.position.y - 0.03:
			out = minf(out, absf(b.position.y - o.end.y))
	return out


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
			if skiff.st == "dry":
				skiff.t = minf(float(skiff.t), G.sky.time - 0.01)  # часы в проверке стоят, а лодке нужно просохнуть
		if OS.has_environment("BEACH_LOG") and i % 20 == 5:
			print("      ч ", snappedf(G.sky.hour(), 0.1), " дел ", B._jobs.size(), " хотят ", Beach.want(v), " есть ", n)
			for q: Person in G.folk.people:
				if q.village == v:
					var st: Dictionary = q._steps[0] if not q._steps.is_empty() else {}
					print("        ", q.role, " ", q.state, " гость ", q.guest, " шагов ", q._steps.size(), " ", st.get("do", ""), " до цели ", snappedf(q.global_position.distance_to(st.go), 0.1) if st.has("go") else -1.0, " ждёт ", snappedf(q._left, 0.1), " t ", snappedf(q._t, 0.1), " до воды ", snappedf(q.global_position.distance_to(c), 1.0))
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
	t.ok(skiff.get("st", "") == "wait" or laid < Beach.parts(v, skiff).size(), "готовая лодка ушла с козел")
	print("    товар был ", sum, ", стал ", _goods(v))
	await Y._look(t, c + Vector3(0, 0.6, 0), Vector3(6, 4, 8), "strand_done")


## Последняя доска легла: просохла и сошла на воду; когда своих хватает - легла к перевёрнутым.
func _launch(t: Node, Y: RefCounted, v: Dictionary) -> void:
	var B := G.folk.beach
	var s: Dictionary = Beach.spots(v, "skiff")[0]
	var c := _at(s)
	await t.put(c + G.arr_xf(s.xf).basis * Vector3(5, 1.5, 4))
	s.st = "build"
	s.erase("on")
	s.n = Beach.parts(v, s).size()
	for i in 60:
		await t.sec(1.0)
		if s.st == "dry":
			break
	t.ok(Beach.standing(s).size() == int(s.n) and s.st == "dry", "лодка собрана: %d деталей, %s" % [Beach.standing(s).size(), s.st])
	await t.sec(2.0)
	t.ok(Beach.standing(s).size() == Beach.parts(v, s).size(), "стоит на козлах и не разваливается")
	await Y._look(t, c + Vector3(0, 0.7, 0), G.arr_xf(s.xf).basis * Vector3(4.0, 1.8, 3.6), "strand_ready")
	t.ok(Beach.standing(s).values().all(func(p: Build.Piece) -> bool: return p.item != "helm"), "корабельного штурвала на лодке нет")
	# Одну доску игрок покрасил: с этой доской лодка и должна уйти.
	var red: Build.Piece = Beach.standing(s).values().filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "skin")[7]
	Paint.put(red, "8a3626")
	var plan := Dinghy.survey(Beach.standing(s).values())
	t.ok(plan.size() == Dinghy.sample("boat").size() and Dinghy.altered(plan), "на козлах вся лодка, %d деталей, одна доска крашеная" % plan.size())
	var had: int = G.game.vehicles.get_child_count()
	s.t = G.sky.time
	for i in 20:
		await t.sec(1.0)
		if s.st == "wait":
			break
	t.ok(G.game.vehicles.get_child_count() == had + 1, "сошла с козел")
	if G.game.vehicles.get_child_count() > had:
		var b: Vehicle = G.game.vehicles.get_child(-1)
		await t.sec(4.0)
		await Y._look(t, b.global_position, G.arr_xf(s.xf).basis * Vector3(4.0, 3.0, 9.0), "strand_launch")
		var most := 0
		for i in 150:
			await t.sec(1.0)
			if is_instance_valid(b.hands_on):
				most = maxi(most, b.hands_on.here())
			if i % 20 == 0:
				print("      спускают: ", b.hands_on.how if is_instance_valid(b.hands_on) else "-", " рук ", b.hands_on.here() if is_instance_valid(b.hands_on) else 0, " едет ", b.hauling, " на плаву ", b._afloat)
			if b._afloat and not b.hauling and b.moored:
				break
		t.ok(most > 0, "спускали люди: %d" % most)
		t.ok(b._afloat and not b.sunk, "на плаву, у берега %.0f м, на якоре %s" % [b.global_position.distance_to(c), b.moored])
		t.ok(b.folk == str(v.id), "числится за деревней")
		t.ok(Dinghy.same(Dinghy.survey(b.parts), plan), "на воде деталь в деталь то, что стояло на козлах")
		t.ok(b.helm_link() == "" and Dinghy.of(b), "правят вёслами и румпелем")
	t.ok(Beach.standing(s).is_empty(), "козлы пусты, следующая не сразу: %s" % s.st)
	# Своих на воде хватает.
	for i in 3:
		G.folk.spawn_boat(Transform3D(Basis.IDENTITY, Beach.mooring(c, G.arr_xf(s.xf).basis * Vector3.FORWARD, i + 1))).folk = str(v.id)
	for h: Dictionary in Beach.spots(v, "hull"):
		h.n = 0
	s.st = "build"
	s.erase("on")
	s.n = Beach.parts(v, s).size()
	for i in 60:
		await t.sec(1.0)
		if s.st == "dry":
			break
	Paint.put(Beach.standing(s).values().filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "skin")[3], "2b292b")
	plan = Dinghy.survey(Beach.standing(s).values())
	s.t = G.sky.time
	for i in 20:
		await t.sec(1.0)
		if s.st == "wait":
			break
	t.ok(Beach.count(v, "hull") == 1 and Beach.standing(s).is_empty(), "лишнюю перевернули: на берегу %d" % Beach.count(v, "hull"))
	var h: Dictionary = Beach.spots(v, "hull").filter(func(q: Dictionary) -> bool: return int(q.n) > 0)[0]
	t.ok(Dinghy.same(Beach.hull_of(h), plan), "вверх днищем лежит она же, с крашеной доской")
	await t.sec(1.0)
	await Y._look(t, _at(h) + Vector3(0, 0.3, 0), G.arr_xf(h.xf).basis * Vector3(3.0, 1.8, 2.6), "strand_own")
	t.hold("")
	await t.put(_at(h) + G.arr_xf(h.xf).basis * Vector3(1.9, 0.6, 0.6))
	await t.aim(_at(h) + Vector3(0, 0.4, 0))
	had = G.game.vehicles.get_child_count()
	t.ok(await t.do("Столкнуть на воду"), "игрок столкнул её")
	t.ok(await t.till(func() -> bool: return G.game.vehicles.get_child_count() > had, 6.0), "лодка пошла")
	if G.game.vehicles.get_child_count() > had:
		var b: Vehicle = G.game.vehicles.get_child(-1)
		t.ok(Dinghy.same(Dinghy.survey(b.parts), plan), "и на воде те же детали и та же краска")
		t.ok(await t.till(func() -> bool: return b._afloat and not b.hauling, 40.0), "сама съехала по песку и поплыла")
		await t.sec(2.0)
		for o: Vehicle in G.game.vehicles.get_children():
			if o != b:
				o.queue_free()  # соседние лодки стоят прямо по носу
		var sea := -b.global_basis.z * Vector3(1, 0, 1)
		for i in 30:
			if Beach._open(b.global_position + sea * i) and Beach._open(b.global_position + sea * (i + 5)):
				b.global_position += sea * i  # и подводные камни у берега тоже
				b.reset_physics_interpolation()
				break
		await t.sec(1.0)
		await _row(t, b)


## Сесть в лодку и поплыть: вёслами с банки и румпелем с кормы.
func _row(t: Node, b: Vehicle) -> void:
	var P := G.player
	b.moored = false
	var start := b.global_transform
	for form: String in ["thwart", "rudder"]:
		P.deck = null  # лодку переставляем мы, а не волна: игрока за ней не тащим
		b.global_transform = start  # с чистой воды: первая проба могла уйти на камни
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		b.reset_physics_interpolation()
		P.set_physics_process(true)
		await t.put(b.global_transform * Vector3(0, 0.6, 0.55))
		await t.sec(1.0)
		var q: Build.Piece = b.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == form)[-1]
		await t.aim(b.global_transform * (q.xf * (Vector3.ZERO if form == "thwart" else Vector3(0.6, Shaped.tiller_at(q.size, q.data), 0))))
		print("    кнопки: ", t.names(), ", в осях лодки ", b.to_local(P.global_position), ", деталь ", q.xf.origin, " ", q.size, ", палуба ", P.deck == b, ", за вёслами ", P.vehicle != null, ", луч ", P.acts.hit.get("collider"))
		var act: String = "За вёсла" if form == "thwart" else "За румпель"
		if not await t.do(act):
			b.board(b.piece_at(b.shape_owner_get_shape_index(q.owner_id, 0)))
			t.ok(false, "нет действия " + act)
		await t.sec(0.5)
		t.ok(P.vehicle == b, act + ": сел")
		var last := b.global_position
		var yaw := b.global_rotation.y
		var way := 0.0
		P.energy = 100.0
		for i in 60:
			P.stick = Vector2(0.4 if form == "rudder" else 0.0, -1)
			await t.sec(0.1)
			way += G.flat(b.global_position - last).length()
			last = b.global_position
			if i % 15 == 14:
				print("      %.1f с: прошёл %.1f, ход %.2f, ход вёсел %.2f/%.2f, на плаву %s, на якоре %s, глубина у носа %.2f, посередине %.2f, осадка %.2f, задевает дно %s, касается %s, силы %.0f, за вёслами %s" % [(i + 1) * 0.1, way, b.linear_velocity.length(), b.throttle, b.row_power, b._afloat, b.moored, Seaway.depth(b.global_transform * Vector3(0, 0, -b._len * 0.45)), Seaway.depth(b.global_position), b.draft(), b._touch(), b.get_colliding_bodies(), P.energy, b.at_oars()])
		P.stick = Vector2.ZERO
		t.ok(way > 2.0, "проплыл %.1f м" % way)
		if form == "rudder":
			t.ok(absf(angle_difference(yaw, b.global_rotation.y)) > 0.3, "румпель поворачивает: %.0f°" % rad_to_deg(angle_difference(yaw, b.global_rotation.y)))
		P.leave_vehicle()


## Лодка прежних версий: дощатый ящик со штурвалом, у парусника ещё рея.
func _crate(sail: bool) -> Array:
	var out := []
	for q: Array in [["plank", Vector3(0, 0, 0), Vector3(3.7, 0.06, 1.6)], ["plank", Vector3(0.8, 0.17, 0), Vector3(3.8, 0.3, 0.06)], ["plank", Vector3(0.8, 0.47, 0), Vector3(3.8, 0.3, 0.06)], ["plank", Vector3(-0.8, 0.17, 0), Vector3(3.8, 0.3, 0.06)], ["plank", Vector3(-0.8, 0.47, 0), Vector3(3.8, 0.3, 0.06)], ["beam", Vector3(0, 0.07, 0), Vector3(3.6, 0.08, 0.12)], ["helm", Vector3(0, 0.73, 1.45), Vector3(0.5, 1.4, 0.3)]] + ([["yard", Vector3(0, 1.25, -0.6), Vector3(2.4, 0.11, 0.11)]] if sail else []):
		out.append([q[0], Transform3D(Basis(Vector3.UP, 0.0 if q[0] in ["helm", "yard"] else PI * 0.5), q[1]), q[2], {"nail": true}])
	return out


## Мир прежней версии: лодки деревни становятся настоящими, лодка игрока остаётся какой была, начатое достраивают по-новому.
func _old(t: Node, v: Dictionary) -> void:
	var s: Dictionary = Beach.spots(v, "skiff")[0]
	var c := _at(s)
	var sea := Beach.mooring(c, G.arr_xf(s.xf).basis * Vector3.FORWARD)
	for q: Array in [["boat", false, str(v.id)], ["sailboat", true, str(v.id)], ["", false, ""]]:
		Vehicle.restore({"xf": G.xf_arr(Transform3D(Basis(Vector3.UP, 0.4), sea)), "water": 0.0, "moored": true, "sunk": false, "folk": q[2], "parts": _crate(q[1]).map(func(e: Array) -> Array: return [e[0], G.xf_arr(e[1]), G.arr(e[2]), e[3], 120.0])})
		var b: Vehicle = G.game.vehicles.get_child(-1)
		var helm := b.parts.any(func(p: Build.Piece) -> bool: return p.item == "helm")
		if q[0] == "":
			t.ok(helm and b.parts.size() == 7, "лодку игрока не тронули: деталей %d" % b.parts.size())
		else:
			t.ok(Dinghy.stock(b) == q[0] and not helm and b.moored and b.folk == str(v.id) and b.global_position.distance_to(sea) < 0.1, "старая лодка деревни стала настоящей: %s" % Dinghy.stock(b))
		b.queue_free()
	# На козлах семь досок из пятнадцати, на стапеле - половина ящика.
	G.folk.beach._strip(Beach.standing(s))
	for i in 7:
		var e: Array = _crate(false)[i % 6]
		G.build.add(e[0], Transform3D(Basis.IDENTITY, c + Vector3(0, 0.6, 0)) * (e[1] as Transform3D), e[2], {"nail": true, "folk": 1, "skiff": i + 5}, true)
	s.n = 7
	s.on = 7
	s.st = "build"
	s.erase("rid")
	var y: Array = G.folk._yard(v)
	if not y.is_empty():
		var base := Transform3D(Basis.IDENTITY, Vector3(y[0], G.world.height(y[0], y[1]) + 0.42, y[1]))
		v.done.append("boat")
		v.plots.append(G.arr(base.origin))
		v.site = base.origin
		v.keel = G.xf_arr(base)
		v.queue = _crate(false).slice(3).map(func(e: Array) -> Array: return [e[0], base * (e[1] as Transform3D), e[2], {"nail": true, "hull": 1}])
		for e: Array in _crate(false).slice(0, 3):
			G.build.add(e[0], base * (e[1] as Transform3D), e[2], {"nail": true, "folk": 1, "hull": 1}, true)
	Dinghy.renew()
	t.ok(not G.build.parts.values().any(func(p: Build.Piece) -> bool: return p.item != "log" and p.folk > 0 and (p.data.has("skiff") or p.data.has("hull")) and not p.data.has("form")), "старых досок на козлах и стапеле не осталось")
	t.ok(int(s.n) > 20 and int(s.n) < Beach.parts(v, s).size(), "лодку на козлах продолжат с середины: %d из %d" % [int(s.n), Beach.parts(v, s).size()])
	if not y.is_empty():
		t.ok((v.queue as Array).size() == Dinghy.sample("boat").size() and v.queue[0][0] == "keel", "на стапеле заложили новую: деталей %d" % (v.queue as Array).size())
		v.queue = []
		v.done.pop_back()
		v.plots.pop_back()
	await t.sec(5.0)
	t.ok(Beach.standing(s).size() == int(s.n), "и она встала на козлы: %d" % Beach.standing(s).size())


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
	# Что именно вынесли, решает случай, а инструмент деревня назад не берёт: кладём известное.
	s.got = [["cheese", 4, "f"], ["rope", 3, "s"]]
	B.touch(v)
	await t.sec(1.0)
	t.hold("")
	var n0 := Beach.count(v, "box")
	var rep := int(v.rep)
	await t.put(_at(s) + G.arr_xf(s.xf).basis * Vector3(-0.92, 0.6, 1.7))
	await t.aim(G.arr_xf(s.xf) * Vector3(-0.92, 0.3, -0.38))
	print("    кнопки: ", t.names(), " | ", G.player.acts.label.replace("\n", " / "))
	var got: Array = (s.got as Array).duplicate(true)
	for q: Person in G.folk.people:
		if q.village == v and not q.guest:
			q._drop_steps()
			q.state = "idle"
			q.global_position = _at(s) + Vector3(5, 0.6, 5)
			break
	t.ok(await t.do("Забрать товар"), "забрал коробку")
	await t.sec(0.6)
	t.ok(Beach.count(v, "box") == n0 - 1, "на берегу стало меньше: %d -> %d" % [n0, Beach.count(v, "box")])
	var took: Array = got.filter(func(b: Array) -> bool: return G.player.bag.count(b[0]) >= int(b[1]))
	t.ok(not took.is_empty(), "товар в рюкзаке")
	t.ok(int(v.rep) < rep, "за воровство на глазах имя упало: %d -> %d" % [rep, int(v.rep)])
	rep = int(v.rep)
	if not took.is_empty():
		t.hold(took[0][0])
		await t.aim(G.arr_xf(s.xf) * Vector3(-0.92, 0.3, -0.38))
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
	t.ok(G.player.bag.count("plank") >= 4, "доски в рюкзаке: %d, в штабеле осталось %d" % [G.player.bag.count("plank"), int(pl.n)])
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
		t.ok(await t.do("Столкнуть на воду"), "взялся за лодку")
		await t.sec(3.0)
		t.ok(G.game.vehicles.get_child_count() == ships + 1 and int(h[0].n) == 0, "лодка на воде")
		if G.game.vehicles.get_child_count() > ships:
			var b: Vehicle = G.game.vehicles.get_child(-1)
			for i in 200:
				if not b.hauling:
					break
				G.player.global_position = b.global_position + b.global_basis.x * (b._wide * 0.5 + 0.9) + Vector3(0, 0.3, 0)
				await t.sec(0.3)
			await t.sec(2.0)
			t.ok(b._afloat or G.water.level(b.global_position) > -900.0, "дотолкал, держится на плаву")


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
	var all := []
	for i in 25:
		t0 = Time.get_ticks_usec()
		B._t = 0.0
		B.tick(0.1)
		all.append(Time.get_ticks_usec() - t0)
		await t.sec(0.1)
	all.sort()
	print("    ход берега рядом, мкс: обычно %d, худший %d" % [all[12], all[-1]])
	t.ok(int(all[-3]) < 2500, "ход берега недорогой")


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
