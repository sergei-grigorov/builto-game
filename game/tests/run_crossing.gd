extends RefCounted
## Переправа за добычей: прикидка ходок (e), артель деревни за лесом (c), отряд за камнем (s), запись (p), связка в одиночку (o),
## застрявший с бревном доли не держит (l).

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ecspol"
	if only.contains("e"):
		_reckon()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	if only.contains("c"):
		await _crew()
	if only.contains("s"):
		await _squad()
	if only.contains("p"):
		await _saved()
	if only.contains("o"):
		await _solo()
	if only.contains("l"):
		_stuck()


class Home extends RefCounted:
	var gave := 0
	var at := Vector3.ZERO

	func raft_way(what: String, _id: String, n: int) -> Variant:
		if what == "give":
			gave += n
		return {"home": at, "take": true, "word": ""}.get(what, 0)


## Не хватает одного бревна, а кто за него взялся - застрял: ждут его недолго, и бревно несёт другой.
func _stuck() -> void:
	var p := G.player.global_position
	var h := Home.new()
	h.at = p
	var c := Crossing.new()
	c.host = h
	var r := {"id": 1, "a": G.arr(p), "b": G.arr(p + Vector3(20, 0, 0)), "la": G.arr(p), "lb": G.arr(p + Vector3(20, 0, 0)), "side": 0, "k": 0.0, "yaw": 0.0, "n": LogRaft.LOGS - 1, "tie": 0, "load": {}}
	c.rafts = [r]
	c.trip = {"what": "log", "at": G.arr(p), "stage": "build", "t": 0.0, "men": 2, "use": [1], "turn": 0, "got": 0}
	var q := Brain.spawn(G.folk.around(p, 3)[0], 72, "hunter", p + Vector3(1, 0.2, 0), Brain.new(), true)
	var one := c._lay(q)
	T.ok(one[0].do == "lift", "первый взял бревно: %s" % one[0].do)
	(one[0].fn as Callable).call()
	T.ok(c._lay(q)[0].do == "wait", "пока он идёт, второй ждёт")
	for i in 200:
		c._now += 1.0
	var two := c._lay(q)
	T.ok(two[0].do == "lift", "застрял - бревно несёт второй: %s" % two[0].do)
	(two[0].fn as Callable).call()
	(two[1].fn as Callable).call()
	T.ok(int(r.n) == LogRaft.LOGS and c._lay(q)[0].do == "tie", "брёвен довольно, вяжут")
	(one[1].fn as Callable).call()
	(one[1].undo as Callable).call()
	T.ok(int(r.n) == LogRaft.LOGS and h.gave == 1, "первый дошёл - лишнее бревно в запас: %d" % h.gave)
	G.folk.people.erase(q)
	q.queue_free()


## Один на связке: доплыл или отозвали посреди реки - сходит через борт, а не висит там, где была связка.
func _solo() -> void:
	var r: Array = await _river(G.player.global_position, 16.0)
	T.ok(not r.is_empty(), "река для связки нашлась")
	if r.is_empty():
		return
	var a := G.vec(r[2].a)
	var b := G.vec(r[2].b)
	G.player.set_physics_process(false)
	G.player.global_position = G.vec(r[2].la) + Vector3(0, 9, 0)
	await T.sec(6.0)
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	for how: String in ["доплыл", "отозвали посреди реки"]:
		var cut := how != "доплыл"
		var q := Brain.spawn(v, 71, "hunter", G.vec(r[2].la) + Vector3(0, 0.2, 0), Brain.new(), true)
		q.global_position = G.vec(r[2].la) + Vector3(0, 0.2, 0)
		await T.sec(0.5)
		q._drop_steps()
		q.brain = null
		q._steps = [Rafting.ride(a, b).merged({"here": true})]  # деревня далеко и артели в ней нет: без этого шаги тут же сняли бы
		q._on = false
		var fell := 0
		var rode := false
		var last := 0.0
		var far := 0.0
		for i in 3600:
			await T.get_tree().physics_frame
			if not is_instance_valid(q) or q.dead:
				break
			fell += int(q._drop_v > 0.0)
			var at_sea: bool = not q._steps.is_empty() and q._steps[0].has("ride") and q.boarding == null and q._placed
			rode = rode or at_sea
			far = maxf(far, G.flat(q.global_position - a).length() if at_sea else 0.0)
			if cut and at_sea and G.flat(q.global_position - a).length() > a.distance_to(b) * 0.4:
				q._drop_steps()
				cut = false
			if rode and q._steps.is_empty():
				last += 1.0 / 60.0
				if last > 6.0 and q.boarding == null:  # до берега бывает далеко вброд
					break
		if not is_instance_valid(q):
			T.ok(false, "%s: человек пропал" % how)
			continue
		var bed := Boarding.sole(q.global_position)
		T.ok(rode, "%s: стоял на связке, проплыл %.0f м из %.0f" % [how, far, a.distance_to(b)])
		T.ok(last > 6.0 and q.boarding == null, "%s: дело кончено %.1f с назад, ещё лезет: %s, шагов %d" % [how, last, q.boarding != null, q._steps.size()])
		T.ok(fell == 0, "%s: падал шагов %d" % [how, fell])
		T.ok(absf(q.global_position.y - bed) < 0.6, "%s: над опорой %.2f м, до берега %.0f м" % [how, q.global_position.y - bed, minf(G.flat(q.global_position - G.vec(r[2].la)).length(), G.flat(q.global_position - G.vec(r[2].lb)).length())])
		G.folk.people.erase(q)
		q.queue_free()


## Возят имеющимися, пока ходок в меру; вяжут ровно столько, чтобы уложиться.
func _reckon() -> void:
	T.ok(Crossing.lacking(1.0, 0, 20.0, 3) == 1, "плотов нет - один вяжут всегда")
	T.ok(Crossing.lacking(0.6, 1, 20.0, 3) == 0 and Crossing.lacking(3.0, 1, 20.0, 3) == 0, "три ходки одним плотом - это нормально, второй не вяжут")
	var many := Crossing.lacking(9.0, 1, 20.0, 6)
	T.ok(many > 0 and many <= Crossing.MOST - 1, "груза на девять ходок: ещё %d" % many)
	T.ok(Crossing.lacking(5.0, 1, 20.0, 6) <= many, "меньше груза - плотов не больше")
	T.ok(Crossing.lacking(9.0, 3, 20.0, 6) == 0, "лишних сверх предела не вяжут")


## Берег реки с лесом на той стороне: [дом, место за рекой, переправа].
func _river(from: Vector3, near := 26.0) -> Array:
	var i := 0
	var r := []
	for k in 10:
		var q := _bank(from, near, i)
		if q.is_empty():
			break
		r = q
		if await _far_ok(r[0], r[1]):
			break  # берег, куда и посуху недалеко, для переправы не годится
		i = int(r[3]) + 1
	return r


func _bank(from: Vector3, near: float, first: int) -> Array:
	for i in range(first, 5000):
		var r := sqrt(float(i)) * 9.0
		var p := from + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * r
		if not Exodus.land(p.x, p.z):
			continue
		for k in 12:
			var d := Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0))
			var to := p + d * 70.0
			if not Exodus.land(to.x, to.z) or absf(G.world.height(to.x, to.z) - G.world.height(p.x, p.z)) > 6.0:
				continue
			var c := Crossing.banks(p, to)
			if c.is_empty() or G.vec(c.a).distance_to(G.vec(c.b)) > 45.0 or G.vec(c.a).distance_to(G.vec(c.b)) < 9.0:
				continue
			var la := G.vec(c.la)
			var lb := G.vec(c.lb)
			if la.y > G.vec(c.a).y + 1.6 or lb.y > G.vec(c.b).y + 1.6:
				continue
			var home := la - d * near * 0.5
			var at := lb + d * 14.0
			if not Exodus.land(home.x, home.z) or not Exodus.land(at.x, at.z):
				continue
			var trees := 0
			for cz in range(-1, 2):
				for cx in range(-1, 2):
					var s := G.world.scatter(floori(at.x / Flora.CELL) + cx, floori(at.z / Flora.CELL) + cz, Flora.CELL)
					for q in range(0, s.size(), 8):
						trees += 1 if FloraDefs.LIST[int(s[q + 6])].t == "tree" else 0
			if trees < 6:
				continue
			home.y = G.world.top(home.x, home.z)
			at.y = G.world.top(at.x, at.z)
			return [home, at, c, i]
	return []


func _far_ok(home: Vector3, at: Vector3) -> bool:
	for i in 200:
		var b: Variant = Crossing.beyond(home, at)
		if b != null:
			return b
		await T.get_tree().process_frame
	return false


func _crew() -> void:
	var F := G.folk
	var v: Dictionary = {}
	for q in F.around(G.player.global_position, 4):
		if v.is_empty() and q.style == "wood" and F._shore(q):
			v = q
	T.ok(not v.is_empty(), "деревня: %s" % v.get("name", "-"))
	Ages.hurry(v)
	await T.put(v.p + Vector3(6, 1.5, 6))
	G.player.set_physics_process(false)
	for i in 40:
		await T.sec(0.5)
		if v.get("crew"):
			break
	v.pop = maxi(int(v.pop), 6)
	F._people(v)
	# Реку берём ближайшую, а кучу артели кладём на её берегу.
	var r: Array = await _river(v.p)
	T.ok(not r.is_empty(), "река рядом: до неё %.0f м" % (G.flat(r[0] - v.p).length() if not r.is_empty() else -1.0))
	if r.is_empty():
		return
	var home: Vector3 = r[0]
	var at: Vector3 = r[1]
	print("    переправа %.0f м" % G.vec(r[2].a).distance_to(G.vec(r[2].b)))
	G.player.global_position = home + Vector3(0, 14, 0)
	await T.sec(6.0)
	T.ok(await _far_ok(home, at), "посуху туда не дойти")
	var C: Crew = v.crew
	(v.queue as Array).clear()
	v.stage = ""
	v.work = -50.0
	C._spot = Transform3D(Basis.IDENTITY, home)
	v.erase("site")
	C._spot_at = C.gifts.site()
	C.pile = 24.0
	C.heap.lay(C.raw(), 24)
	var men: Array = F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and not q.kid and not q.guest)
	for i in men.size():
		var q: Person = men[i]
		q._drop_steps()
		q._get_up()
		q.global_position = home + Vector3(cos(i * 1.3), 0.5, sin(i * 1.3)) * 3.0
		q.home = home
	G.sky.time = floorf(G.sky.time) + 0.33
	var q0: Person = men[0]
	q0._steps = C.over.open("log", at, q0)
	T.ok(not q0._steps.is_empty() and C.over.rafts.size() == 1, "собрались за лесом, плот один: %d" % C.over.rafts.size())
	await _follow_trip(C.over, men, func(q: Person) -> Array: return C.next(q), "артель", func() -> float: return C.pile)
	# Второй раз плот уже есть: не вяжут, а сразу плывут.
	G.sky.time = floorf(G.sky.time) + 0.33
	var pile := C.pile
	for q: Variant in men:
		if is_instance_valid(q) and not (q as Person).dead:
			q0 = q  # пока плавали, первый мог уйти из мира: у отпущенного движок падает на первом же вызове
			break
	q0._drop_steps()
	q0._steps = C.over.open("log", at, q0)
	var tied := int(C.over.rafts[0].tie)
	await T.sec(1.0)
	T.ok(C.over.rafts.size() == 1 and tied >= 2 and C.over.trip.get("stage", "") == "out" and C.pile >= pile - 0.1, "во второй раз берут готовый плот: %s" % C.over.trip.get("stage", "-"))
	C.over.settle()
	T.ok(C.over.trip.is_empty() and int(C.over.rafts[0].side) == 0, "без игрока всё кончено, плот у своего берега")


## Проследить всю поездку: вяжут, плывут, грузят, возвращаются, разгружают.
func _follow_trip(O: Crossing, men: Array, next: Callable, who: String, have: Callable) -> void:
	var stages: Array[String] = []
	var laid := 0
	var on := 0
	var full := 0.0
	var before := 0.0
	var wet := 0
	var sunk := -INF
	var shots := {}
	Engine.time_scale = 4.0
	for i in 900:
		await T.sec(1.0)
		G.sky.rain = 0.0
		if int(O.trip.get("turn", 0)) > 0:
			O.close()  # одной ходки довольно: сплавали бы и ещё
		if O.trip.is_empty():
			break
		if G.sky.hour() > 14.0:
			G.sky.time -= 0.25  # на слабой машине часы бегут быстрее людей
		var s: String = O.trip.stage
		if stages.is_empty() or stages[-1] != s:
			stages.append(s)
			if s == "out" and before == 0.0:
				before = have.call()
		var r: Dictionary = O.used()[0] if not O.used().is_empty() else {}
		if r.is_empty():
			continue
		laid = maxi(laid, int(r.n))
		if LogRaft.worst() > maxf(sunk, 0.02):
			print("      в земле %.2f м: %s, %.0f с, плот %s" % [LogRaft.worst(), s, float(O.trip.t), O.place(r)])
		sunk = maxf(sunk, LogRaft.worst())
		on = maxi(on, O._men.values().filter(func(m: Dictionary) -> bool: return m.on).size())
		full = maxf(full, LogRaft.weight(r.load) / LogRaft.room(Crossing.MEN))
		G.player.global_position = (O.place(r) + Vector3(0, 13, 0))
		for m: Dictionary in O._men.values():
			if is_instance_valid(m.q) and (m.q as Person)._load.visible and (m.q as Person)._afloat:
				wet += 1
		for q: Variant in men:
			if is_instance_valid(q) and (q as Person)._steps.is_empty():
				(q as Person)._steps = next.call(q)
				(q as Person)._on = false
				(q as Person)._left = 0.0
		if i % 40 == 39:
			print("      ", s, " %.0f с, брёвен %d, вязок %d, груз %s, на борту %d, людей %d, час %.1f" % [float(O.trip.t), int(r.n), int(r.tie), r.load, O._men.values().filter(func(m: Dictionary) -> bool: return m.on).size(), O._men.size(), G.sky.hour()], " ", O._men.values().map(func(m: Dictionary) -> String: return str((m.q as Person)._steps[0].get("do", "?")) + "%.0f" % (m.q as Person).global_position.distance_to((m.q as Person)._steps[0].go if (m.q as Person)._steps[0].go != Vector3.INF else (m.q as Person).global_position) if is_instance_valid(m.q) and not (m.q as Person)._steps.is_empty() else "-"))
	Engine.time_scale = 1.0
	print("    ход: ", " > ".join(stages))
	T.ok(laid == LogRaft.LOGS, "%s: плот связали бревно за бревном: %d" % [who, laid])
	T.ok(on >= 2, "%s: плыли вместе, на борту %d" % [who, on])
	T.ok(full > 0.6, "%s: нагрузили под завязку: %d%%" % [who, int(full * 100.0)])
	T.ok(sunk < 0.08, "%s: ни один плот не в земле (%.2f м)" % [who, sunk])
	T.ok(wet == 0, "%s: с ношей никто не плыл (%d)" % [who, wet])
	T.ok(O.trip.is_empty() and stages.has("unload") and have.call() > before, "%s: вернулись и разгрузились: было %.0f, стало %.0f" % [who, before, have.call()])
	T.ok(not O.rafts.is_empty() and int(O.rafts[0].side) == 0 and LogRaft.weight(O.rafts[0].load) < 1.0, "%s: плот остался у своего берега" % who)


func _hire(s: Squad, n: int, at: Vector3) -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	for i in n:
		var b := Mate.new()
		b.s = s
		var q := Brain.spawn(v, 40 + i, ["builder", "hunter", "farmer"][i % 3], at + Vector3(cos(i * 1.7), 0, sin(i * 1.7)) * 2.5, b, true)
		var m := {"village": v.id, "index": q.index, "name": q.pname, "trade": "mine", "role": "", "job": "stone", "work": q.role, "fed": G.sky.time + 5.0, "use": G.sky.time, "tired": 0.0, "at": G.arr(q.global_position), "since": G.sky.time, "near": G.sky.time}
		b.m = m
		s.mates.append(m)


func _squad() -> void:
	var r: Array = await _river(G.player.global_position, 16.0)
	T.ok(not r.is_empty(), "река для отряда нашлась")
	if r.is_empty():
		return
	var home: Vector3 = r[0]
	var at: Vector3 = r[1]
	G.player.set_physics_process(false)
	G.player.global_position = home + Vector3(0, 14, 0)
	await T.sec(6.0)
	G.sky.time = floorf(G.sky.time) + 0.33
	var s := G.folk.squad
	s.mates.clear()
	s.depot = home
	s.store = {"log": 20, "bread": 30}
	_hire(s, 4, home)
	await T.sec(1.0)
	T.ok(await _far_ok(home, at), "посуху туда не дойти")
	var men: Array = s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Variant) -> bool: return q != null)
	T.ok(men.size() == 4, "отряд на берегу: %d" % men.size())
	var steps := s.over.open("stone", at, men[0])
	T.ok(not steps.is_empty(), "отряд собрался за камнем")
	(men[0] as Person)._steps = steps
	await _follow_trip(s.over, men, func(q: Person) -> Array: return s.work(q, "stone"), "отряд", func() -> float: return float(s.count("stone")))
	var d := s.save()
	T.ok((d.rafts as Array).size() == 1, "плот отряда пишется в сохранение")
	for q: Person in men:
		if is_instance_valid(q):
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.over.drop()
	s.over.rafts.clear()


## Записали посреди переправы: после загрузки груз дома, плот у берега.
func _saved() -> void:
	var s := Squad.new()
	s.depot = G.player.global_position
	var p := G.player.global_position
	s.over.rafts = [{"id": 5, "a": G.arr(p), "b": G.arr(p + Vector3(20, 0, 0)), "la": G.arr(p), "lb": G.arr(p + Vector3(22, 0, 0)), "side": 1, "k": 0.4, "yaw": 0.0, "n": 8, "tie": 2, "load": {"log": 5}}]
	var d: Dictionary = bytes_to_var(var_to_bytes(s.save()))
	var n := Squad.new()
	n.restore(d)
	T.ok(n.over.rafts.size() == 1 and int(n.over.rafts[0].side) == 0 and (n.over.rafts[0].load as Dictionary).is_empty() and n.count("log") == 5, "после загрузки: плот у берега, брёвен в запасе %d" % n.count("log"))
