extends RefCounted
## Пожар в деревне: к дому встаёт цепочка, вёдра идут из рук в руки, вода в колодце убывает, огонь гаснет или дом сгорает, а соседние целы (a);
## ночью горит дом со спящими - выходят все (b); вёдер нет - выносят добро (c); не отстоять - баграми снимают кровлю у соседа (d).

var T: Node
var P: Player
var F: Folk
var v: Dictionary
var _hot := {}  # кто сколько подряд в огне
var _worst := 0.0
var _who := ""


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	if not await pick(t):
		return
	var a := OS.get_cmdline_user_args()
	for k: String in a[3] if a.size() > 3 else "abcd":
		print("--- ", k)
		await _calm()
		await call("_" + k)
		Engine.time_scale = 1.0


## Деревня из брёвен с колодцем, все на местах. Зовёт и съёмка.
func pick(t: Node) -> bool:
	T = t
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	P = G.player
	F = G.folk
	for q in F.around(P.global_position, 14):
		if q.style == "wood" and not q.has("empty") and not Fate.holds(q) and not q.get("city", false):
			Ages.hurry(q)
			if (q.done as Array).has("well") and F.dwellings(q).size() > 3 and int(q.pop) > 4:
				v = q
				break
	T.ok(not v.is_empty(), "деревня из брёвен с колодцем есть")
	if v.is_empty():
		return false
	G.sky.time = floorf(G.sky.time) + 0.40
	await T.stand(T.ground(v.p.x - 9, v.p.z - 5) + Vector3(0, 0.6, 0))
	v.pop = maxi(int(v.pop), 12)
	F._people(v)
	await T.till(func() -> bool: return is_instance_valid(v.get("crew")) and _folks().size() > 6, 40.0)
	G.fauna._t = 1e9
	F.war._tick = 1e9
	v.queue.clear()
	v.erase("site")
	v.stage = ""
	v.work = -500.0
	print("    деревня %s, людей %d (взрослых %d), домов %d, постройки %s" % [v.name, _folks().size(), _folks().filter(func(q: Person) -> bool: return Brigade._grown(q)).size(), F.dwellings(v).size(), v.done])
	return true


func _folks() -> Array:
	return F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, v) and not (q as Person).guest and not (q as Person).dead)


func _calm() -> void:
	for id: int in G.fires.burning.keys():
		G.fires.part_gone(id)
	for key: Variant in G.fires.wild.keys():
		G.fires._wild_out(key)
	G.fires._wet.clear()
	await T.sec(7.0)
	F.brigade.ops.clear()
	F.brigade._heap.clear()
	F.brigade._jobs.clear()
	F.brigade._of.clear()
	Plume.clear()
	v.erase("wells")
	v.erase("pails")
	G.told.clear()
	_hot.clear()
	_worst = 0.0
	_who = ""


## Дома, от которых ближе всего до воды, первыми.
func _homes() -> Array:
	var w := G.vec(v.plots[(v.done as Array).find("well")])
	var out := []
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if Folk.UNITS.has(v.done[i]) and v.done[i] != "hall" and F.stands(v, i):
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool: return G.vec(v.plots[a]).distance_to(w) < G.vec(v.plots[b]).distance_to(w))
	return out


func _burn(i: int, n: int) -> void:
	var at := G.vec(v.plots[i])
	for id in G.build.structure.near(at + Vector3(0, 0.9, 0), 4.0):
		var p: Build.Piece = G.build.parts.get(id)
		if n > 0 and p and p.folk > 0 and Items.STUFF[p.stuff].burn and p.fix == "" and p.size.x > 1.5 and not G.fires.burning.has(id):
			G.fires.ignite_part(p)
			n -= 1


## Сколько деталей в каждой постройке.
func _count() -> Dictionary:
	var out := {}
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		out[i] = Brigade.parts(v, i).size()
	return out


## Кто стоит в огне и сколько подряд.
func _watch(dt: float) -> void:
	var o: Brigade.Op = F.brigade.ops.get(v.id)
	for q: Person in _folks():
		var bad := o != null and (o.near(q.global_position) < 1.2 or not o.room(q.global_position).is_empty() and o.fires.size() > 10)
		_hot[q] = float(_hot.get(q, 0.0)) + dt if bad else 0.0
		if float(_hot[q]) > _worst:
			_worst = _hot[q]
			_who = "%s %s, дело %s, до огня %.1f, в доме %s" % [q.pname, q.state, _does(q), o.near(q.global_position) if o else -1.0, o != null and not o.room(q.global_position).is_empty()]


## Чем занят: по подписи над головой.
func _does(q: Person) -> String:
	return q.brain.label(q).replace("\n", " ") if q.brain else "без дела, шагов %d" % q._steps.size()


## Ход пожара до конца. Отдаёт: {t, men, passed, thrown, hits, torn, saved, over}.
func _run(limit: float, enough := Callable()) -> Dictionary:
	var r := {"t": 0.0, "men": 0, "passed": 0, "thrown": 0, "hits": 0, "torn": 0, "saved": 0, "most": 0, "over": false, "seen": -1.0, "smoke": 0, "at8": 0}
	var o: Brigade.Op = null
	var steps := PackedStringArray()
	Engine.time_scale = 2.0
	while float(r.t) < limit:
		await T.sec(0.5)
		r.t = float(r.t) + 0.5
		_watch(0.5)
		if F.brigade.ops.has(v.id):
			o = F.brigade.ops[v.id]
		if o == null:
			continue
		if o.seen and float(r.seen) < 0.0:
			r.seen = r.t
		r.men = maxi(r.men, o.men.size() + o.going.size())
		r.most = maxi(r.most, o.fires.size())
		r.smoke = maxi(r.smoke, Plume.all.size())
		if float(r.t) <= 8.0:
			r.at8 = o.fires.size()
		if int(float(r.t) * 2.0) % 16 == 0:
			steps.append("%3.0f с: горит %d, в цепочке %d %s, бегут за вёдрами %d, передали %d, вылили %d, погасло %d, багром %d, вынесли %d, в колодце %d, последний до огня %.1f" % [r.t, o.fires.size(), o.men.size(), o.men.map(func(q: Variant) -> String: return "-" if not is_instance_valid(q) or not (q as Person).brain is Brigade.Hand else "%s%s" % [{"full": "П", "empty": "п"}.get(((q as Person).brain as Brigade.Hand).hands, "."), "!" if ((q as Person).brain as Brigade.Hand).alone else ""]), o.going.size(), o.passed, o.thrown, o.hits, o.torn, o.saved.size(), Brigade.left(v, o.water.well) if o.water.has("well") else -1, o.near((o.men[-1] as Person).global_position) if not o.men.is_empty() and is_instance_valid(o.men[-1]) and not o.fires.is_empty() else -1.0])
		if o.over:
			r.over = true
			break
		if enough.is_valid() and enough.call(o):
			break
	Engine.time_scale = 1.0
	if o:
		for k: String in ["passed", "thrown", "hits", "torn"]:
			r[k] = o.get(k)
		r.saved = o.saved.size()
	print("      ", "\n      ".join(steps))
	print("    итог: ", r, " говорили: ", Array(G.told).filter(func(s: String) -> bool: return s.contains("ожар") or s.contains("гонь") or s.contains("огня") or s.contains("тстоим") or s.contains("отстояли")))
	return r


func _a() -> void:
	G.sky.time = floorf(G.sky.time) + 0.42
	var all := _homes()
	var i: int = all[0]
	var at := G.vec(v.plots[i])
	var well := G.vec(v.plots[(v.done as Array).find("well")])
	v.pails = 6
	await T.stand(T.open(at + (at - well).normalized() * Vector3(1, 0, 1) * 12.0) + Vector3(0, 0.3, 0))
	await T.sec(3.0)
	var was := _count()
	print("    дом %s в %.0f м от колодца" % [v.done[i], G.flat(at - well).length()])
	_burn(i, 3)
	var r := await _run(300.0)
	T.ok(float(r.seen) >= 0.0 and float(r.seen) < 20.0, "огонь увидели и закричали: через %.0f с" % float(r.seen))
	T.ok(int(r.men) >= 3 and int(r.passed) >= 3, "встали цепочкой: %d, из рук в руки ведро прошло %d раз" % [r.men, r.passed])
	T.ok(int(r.thrown) >= 3 and Brigade.left(v, well) < Brigade.WELL, "вода убывает: вылили %d, в колодце %d из %d" % [r.thrown, Brigade.left(v, well), Brigade.WELL])
	T.ok(r.over and G.fires.burning.is_empty(), "огонь кончился за %.0f с, горело самое большее %d" % [r.t, r.most])
	var now := _count()
	T.ok(all.slice(1).all(func(k: int) -> bool: return int(now[k]) >= int(was[k]) * 0.95), "соседние дома целы, а в этом деталей %d из %d; было и стало: %s" % [now[i], was[i], all.slice(1).map(func(k: int) -> Array: return [was[k], now[k]])])
	T.ok(int(r.hits) >= int(r.thrown) * 0.6, "вода льётся в огонь, а не мимо: вёдер %d, погасло %d" % [r.thrown, r.hits])
	T.ok(_worst < 3.0, "никто не остаётся в огне: дольше всех %.1f с %s" % [_worst, _who])
	var black := 0
	for id: int in Brigade.parts(v, i):
		black += int((G.build.parts[id] as Build.Piece).data.has("soot"))
	T.ok(black > 0 and int(r.smoke) in [1, 2], "горелое почернело: деталей %d; столбов дыма над пожаром %d" % [black, r.smoke])
	var busy := func() -> Array: return _folks().filter(func(q: Person) -> bool: return q.brain is Brigade.Fighter)
	await T.till(func() -> bool: return busy.call().is_empty(), 40.0)
	T.ok(busy.call().is_empty(), "вёдра отнесли и разошлись по своим делам %s" % [busy.call().map(func(q: Person) -> String: return "%s: %s, %s" % [q.pname, _does(q), q.state])])
	await T.till(func() -> bool: return F.brigade._heap.is_empty(), 90.0)
	T.ok(F.brigade._heap.is_empty(), "вынесенное из огня подобрали: осталось %d из %d" % [F.brigade._heap.size(), r.saved])


func _b() -> void:
	G.sky.time = floorf(G.sky.time) + 1.02
	var all := _homes()
	var i: int = all[mini(1, all.size() - 1)]
	var at := G.vec(v.plots[i])
	await T.stand(T.open(at + Vector3(11, 0, 4)) + Vector3(0, 0.3, 0))
	for q: Person in _folks():
		q._drop_steps()
		q._t = 0.0
		if G.flat(q.home - at).length() < 5.0:
			q.global_position = q.home
	var some := _folks().filter(func(q: Person) -> bool: return G.flat(q.home - at).length() < 5.0)
	if some.size() < 2:
		for q: Person in _folks().slice(0, 3):
			q.home = F.dwellings(v).filter(func(d: Vector3) -> bool: return G.flat(d - at).length() < 5.0)[0] + Vector3(0, 0.4, 0)
			q.global_position = q.home
			some.append(q)
	await T.till(func() -> bool: return some.all(func(q: Person) -> bool: return q.state == "sleep"), 25.0)
	T.ok(some.size() > 0 and some.all(func(q: Person) -> bool: return q.state == "sleep"), "в доме спят: %d" % some.size())
	var gate := Doorway.of(v, F.dwellings(v).filter(func(d: Vector3) -> bool: return G.flat(d - at).length() < 5.0)[0] + Vector3(0, 0.4, 0))
	var within := func() -> Array: return some.filter(func(q: Variant) -> bool: return is_instance_valid(q) and Doorway.inside(gate, (q as Person).global_position))
	T.ok(not gate.is_empty() and within.call().size() == some.size(), "все они внутри")
	_burn(i, 3)
	var t := 0.0
	while t < 40.0 and not within.call().is_empty():
		await T.sec(0.5)
		t += 0.5
		_watch(0.5)
	T.ok(t < 20.0, "из горящего дома вышли все: %.0f с, %s" % [t, some.map(func(q: Variant) -> String: return "%s %s, %.1f м" % [(q as Person).state, _does(q), G.flat((q as Person).global_position - at).length()] if is_instance_valid(q) else "пропал")])
	var r := await _run(300.0)
	T.ok(r.over and int(r.thrown) > 0, "тушили и ночью: вылили %d" % r.thrown)
	T.ok(_worst < 6.0, "никто не остаётся в огне: дольше всех %.1f с %s" % [_worst, _who])


func _c() -> void:
	G.sky.time = floorf(G.sky.time) + 1.42
	v.pails = 0
	var all := _homes()
	var i: int = all[mini(2, all.size() - 1)]
	var at := G.vec(v.plots[i])
	await T.stand(T.open(at + Vector3(12, 0, 0)) + Vector3(0, 0.3, 0))
	await T.sec(3.0)
	_burn(i, 1)
	var r := await _run(240.0, func(o: Brigade.Op) -> bool: return o.saved.size() >= 2)
	T.ok(int(r.men) == 0 and int(r.thrown) == 0, "без вёдер цепочкой не стоят")
	# Занялось разом - внутрь не лезут, и это правильно: добро не стоит людей.
	T.ok(int(r.saved) > 0 or int(r.at8) > Brigade.FLEE, "вынесли добро: %d, через 8 с горело %d (при %d уже не входят)" % [r.saved, r.at8, Brigade.ENTER])
	T.ok(_worst < 6.0, "никто не остаётся в огне: дольше всех %.1f с %s" % [_worst, _who])


## Два ближних друг к другу дома, между ними навес второго, вплотную к первому. Отдаёт {a, b - номера домов, x, side, edge - где поджечь}.
func lean() -> Dictionary:
	var all := _homes()
	var best := [all[0], all[1]]
	for a: int in all:
		for b: int in all:
			if a != b and G.vec(v.plots[a]).distance_to(G.vec(v.plots[b])) < G.vec(v.plots[best[0]]).distance_to(G.vec(v.plots[best[1]])):
				best = [a, b]
	var x := G.vec(v.plots[best[0]])
	var y := G.vec(v.plots[best[1]])
	var way := ((x - y) * Vector3(1, 0, 1)).normalized()
	var edge: Build.Piece = null
	for id in G.build.structure.near(x + Vector3(0, 0.9, 0), 5.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and Items.STUFF[p.stuff].burn and p.size.x > 1.5 and Trial._plot(v, p.xf.origin) == int(best[0]) and (edge == null or (p.xf.origin - x).dot(-way) > (edge.xf.origin - x).dot(-way)):
			edge = p
	var c := edge.xf.origin - way * 1.6
	if Trial._plot(v, c) != int(best[1]):
		c = y + way * (G.flat(x - y).length() * 0.49)
	c.y = G.world.top(c.x, c.z)
	var side := way.cross(Vector3.UP)
	for k: float in [-0.8, 0.8]:
		G.build.add("log", Transform3D(Basis(Vector3.BACK, PI * 0.5), c + side * k + Vector3(0, 1.1, 0)), Vector3(2.2, 0.24, 0.24), {"folk": 1}, true)
	for k in 3:
		G.build.add("thatch", Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), c + way * (k - 1) * 0.5 + Vector3(0, 2.32, 0)), Vector3(2.0, 0.14, 0.52), {"folk": 1}, true)
	print("    дома %s и %s, между ними %.1f м, навес чей: %d, до горящего %.1f м" % [v.done[best[0]], v.done[best[1]], G.flat(x - y).length(), Trial._plot(v, c), G.flat(edge.xf.origin - c).length()])
	return {"a": best[0], "b": best[1], "x": x, "side": side, "edge": edge, "roof": c}


func _d() -> void:
	G.sky.time = floorf(G.sky.time) + 0.42
	v.pails = 1
	var l := lean()
	var was := _count()
	var edge: Build.Piece = l.edge
	await T.stand(T.open((l.x as Vector3) + (l.side as Vector3) * 13.0) + Vector3(0, 0.3, 0))
	await T.sec(3.0)
	G.fires.ignite_part(edge)
	_burn(l.a, 4)
	var r := await _run(300.0)
	T.ok(int(r.torn) > 0, "баграми сняли кровлю у соседа: %d" % r.torn)
	var now := _count()
	T.ok(r.over and int(now[l.b]) >= int(was[l.b]) * 0.9, "сосед цел: деталей %d из %d, у горевшего %d из %d, огонь кончился за %.0f с" % [now[l.b], was[l.b], now[l.a], was[l.a], float(r.t)])
	T.ok(_worst < 3.0, "никто не остаётся в огне: дольше всех %.1f с %s" % [_worst, _who])
