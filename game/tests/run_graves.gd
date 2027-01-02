extends RefCounted
## Кладбища. Буквы: p - место и первые могилы, d - смерть каждой причины и уход, r - набег вдали, c - надпись на кресте, k - копка до
## скелета и кости, m - не больше шестидесяти, s - запись и загрузка, o - запись без кладбища, g - город, j - потревожил мёртвых: суд и острог, v - кадры.

var T: Node
var P: Player
var v: Dictionary
var g: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	await T.begin(seed_v)
	P = G.player
	_calm()
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pdrckmsojg"
	for q in G.folk.around(P.global_position, 2):
		if v.is_empty() and not q.get("wild", false) and Fate.doom(q) > 100.0 and G.folk.homes(q) > 2:
			v = q
	v.doom = 1e9
	Kin.found(v, 12)
	T.ok(await _near(), "у деревни %s есть кладбище" % v.name)
	if G.folk.graves.yards.is_empty():
		return
	for c in only:
		match c:
			"p": await _place()
			"d": _deaths()
			"r": _far_raid()
			"c": await _read()
			"k": await _dig()
			"m": await _many()
			"s": await _reload()
			"o": await _old()
			"g": await _city()
			"j": await _law()
			"v": await _views()


func _calm() -> void:
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = float(int(G.sky.time)) + 0.42
	G.folk.war._tick = 1e9


func _at() -> Vector3:
	return T.ground(g.p[0], g.p[1])


## Подойти к кладбищу и дождаться, пока оно появится: спиной к нему.
func _near() -> bool:
	await T.stand(T.ground(v.p.x + 7.0, v.p.z + 9.0) + Vector3(0, 0.4, 0))
	g = Graves.book(v)
	return await _wait(func() -> bool: return g.has("p") and G.folk.graves.yards.has(v.id) and _waiting() == 0, 40.0)


func _wait(f: Callable, limit: float) -> bool:
	return await T.till(func() -> bool:
		if g.has("p"):
			P.yaw = atan2(g.p[0] - P.global_position.x, g.p[1] - P.global_position.z)
		return f.call(), limit)


func _waiting() -> int:
	return (g.list as Array).filter(func(e: Dictionary) -> bool: return int(e.k) < 0).size()


func _place() -> void:
	print("  место")
	var n := 0
	var bad := []
	for q in G.folk.around(P.global_position, 2):
		if not q.has("done") or q.has("folks") or n >= 6:
			continue
		Ages.hurry(q)
		var F := G.folk.graves
		if not Graves.book(q).has("p"):
			F._start(q)
			while not F._hunt.is_empty():
				F._seek()
		var b := Graves.book(q)
		if not b.has("p"):
			print("    нет места: ", q.name)
			continue
		n += 1
		var c := Vector2(b.p[0], b.p[1])
		var far := c.distance_to(G.flat(q.p))
		var gap := 1e9
		for o: Array in (q.plots as Array) + (q.get("lots", []) as Array):
			gap = minf(gap, Vector2(o[0], o[2]).distance_to(c))
		var lo := 1e9
		var hi := -1e9
		var wet := false
		for k: Variant in b.s:
			var f := Graves.frame(b) * Vector3(Graves.seat(int(k)).x, 0, Graves.seat(int(k)).y)
			wet = wet or G.world.water_level(f.x, f.z) > -900.0
			lo = minf(lo, G.world.height(f.x, f.z))
			hi = maxf(hi, G.world.height(f.x, f.z))
		var olds := (b.list as Array).filter(func(e: Dictionary) -> bool: return e.get("old", false)).size()
		print("    %s: %.0f м, до построек %.0f, перепад %.1f, мест %d, старых могил %d, город %s" % [q.name, far, gap, hi - lo, (b.s as Array).size(), olds, q.get("city", false) or q.get("town", false)])
		if wet or gap < 18.0 or far > 130.0 or hi - lo > 6.5 or (b.s as Array).size() < 20 or olds < (10 if q.get("town", false) or q.get("city", false) else 2):
			bad.append(q.name)
	T.ok(n > 1 and bad.is_empty(), "кладбища сухие, ровные и за околицей: %d, плохих %s" % [n, bad])
	var F := G.folk
	var hit := 0
	for i in 12:
		var s: Vector3 = F._find_place(v, 3.4, i % 2 == 0)
		if s != Vector3.INF:
			hit += int(G.flat(s).distance_to(Vector2(g.p[0], g.p[1])) < 16.0)
			(v.plots as Array).append(G.arr(s))
			v.done.append("house")
	(v.plots as Array).resize((v.plots as Array).size() - 12 if (v.plots as Array).size() > 24 else (v.plots as Array).size())
	T.ok(hit == 0, "новые дома кладбище обходят")
	await T.sec(0.2)


## Каждая причина - по одной могиле, уход - ни одной.
func _deaths() -> void:
	print("  смерть и уход")
	Kin.found(v, 14)
	G.folk._people(v)
	for q: Array in [["raid", "набег"], ["march", "поход"], ["beast:bear", "зверь"], ["tree", "дерево"], ["player", "игрок"]]:
		var was := [int(v.pop), Graves.count(v)]
		var here := Kin.ids(v).filter(func(x: int) -> bool: return Kin.body(v, x) != null)
		var i: int = here[-1] if not here.is_empty() else -1
		var who := Kin.name_of(v, i)
		var p := Kin.body(v, i)
		if p == null:
			T.ok(false, "%s: человека нет рядом" % q[1])
			continue
		var by: Node3D = P if q[0] == "player" else null
		if q[0] == "tree":
			p.set_meta("fate", "tree")
			p.hurt(999.0, p.global_position, null)
		else:
			# Причину называет сам погибший, а удар и суд за него проверяют другие прогоны.
			if q[0] == "beast:bear":
				by = Creature.new()
				(by as Creature).kind = "bear"
			elif by == null:
				var w := War.Warrior.new()
				w.own = v
				w.foe = v
				w.attack = q[0] == "march"
				p.brain = w
				by = p
			Kin.die(v, i, p._killer(by))
			G.folk.people.erase(p)
			p.queue_free()
			if by is Creature:
				by.free()
		var e: Dictionary = g.list[-1]
		T.ok(int(v.pop) == was[0] - 1 and Graves.count(v) == was[1] + 1 and e.n == who and e.y == q[0], "%s: могила %s" % [q[1], Graves.text(e).replace("\n", ", ")])
	var was := Graves.count(v)
	var r: Dictionary = Kin.of(v)[-1]
	r.b = Ages.now() - 200.0
	Kin._wither(v, 0.01, false)
	T.ok(Graves.count(v) == was + 1 and g.list[-1].y == "age", "старость: %s" % Graves.text(g.list[-1]).replace("\n", ", "))
	was = Graves.count(v)
	Kin.leave(v, int(Kin.of(v)[-1].i))
	var m := Kin.take(v, int(Kin.of(v)[-1].i))
	Kin.enter(v, m)
	Kin.crowd(v, 2)
	T.ok(Graves.count(v) == was, "уход, переезд и ватага могил не дают")


func _far_raid() -> void:
	print("  набег вдали")
	var all := G.folk.around(P.global_position, 3).filter(func(q: Dictionary) -> bool: return q.id != v.id and not G.folk._live.has(q.id) and q.has("done"))
	var a: Dictionary = all[0]
	var b: Dictionary = all[1]
	for q: Dictionary in [a, b]:
		Kin.found(q, 14)
	var was := [int(a.pop), int(b.pop), Graves.count(a), Graves.count(b)]
	G.folk.war._end(a, b, false, 1, 1)
	T.ok(was[0] - int(a.pop) == 1 and was[1] - int(b.pop) == 1 and Graves.count(a) == was[2] + 1 and Graves.count(b) == was[3] + 1, "погибло по одному, могил по одной: %s и %s" % [Graves.text(a.graves.list[-1]).replace("\n", ", "), Graves.text(b.graves.list[-1]).replace("\n", ", ")])


func _spot(e: Dictionary) -> Transform3D:
	var y: Graves.Rows = G.folk.graves.yards[v.id]
	var f := y._spot(int(e.k))
	f.origin.y = G.world.top(f.origin.x, f.origin.z)
	return f


func _read() -> void:
	print("  крест")
	for r in G.folk.farewell.list:
		r.queue_free()  # проводы смотрит run_honest
	await T.sec(1.0)
	if Graves.count(v) == 0:
		Kin.die(v, int(Kin.of(v)[-1].i), "beast:bear")
	# Могила не встаёт на глазах: сперва смотрим на кладбище с двадцати шагов.
	var seen: Vector3 = T.ground(lerpf(g.p[0], v.p.x, 0.4), lerpf(g.p[1], v.p.z, 0.4))
	await T.stand(seen + Vector3(0, 0.3, 0))
	await T.aim(_at())
	await T.sec(7.0)
	await T.aim(_at())
	var was := _waiting()
	Kin.die(v, int(Kin.of(v)[-1].i), "tree")
	await T.sec(2.5)
	T.ok(_waiting() == was + 1, "пока смотришь, могила не появляется: ждут %d, до того %d" % [_waiting(), was])
	T.ok(await _near(), "отвернулся - могила на месте")
	for old: bool in [false, true]:
		var e: Dictionary = {}
		for q: Dictionary in g.list:
			if bool(q.get("old", false)) == old and not q.has("h"):
				e = q
		if e.is_empty():
			T.ok(false, "нет могилы, чтобы прочесть")
			continue
		var f := _spot(e)
		await T.stand(f * Vector3(0.3, 0.3, 1.2))
		await T.sec(0.8)
		await T.aim(f * Vector3(0, 0.72, -1.12))
		T.ok(P.acts.label == Graves.text(e), "на кресте: %s" % P.acts.label.replace("\n", ", "))


func _dig() -> void:
	print("  копка")
	var e: Dictionary = {}
	for q: Dictionary in g.list:
		if int(q.k) >= 0 and not q.has("h"):
			var o := _spot(q).origin
			if range(2, 18).any(func(d: int) -> bool: return G.world.density(o - Vector3(0, d * 0.4, 0)) < 0.0):
				continue  # под могилой пещера: яма провалилась бы в неё
			e = q
			break
	T.ok(not e.is_empty(), "есть могила на сплошной земле")
	var y: Graves.Rows = G.folk.graves.yards[v.id]
	var f := _spot(e)
	await T.stand(f * Vector3(1.25, 0.3, -0.3))
	await T.sec(0.8)
	T.hold("shovel_iron")
	var n := 0
	while not e.get("s", false) and n < 40:
		T.calm(f.origin)
		await T.aim(T.ground((f * Vector3(0, 0, -0.35)).x, (f * Vector3(0, 0, -0.35)).z) if n % 3 else T.ground((f * Vector3(0, 0, 0.25)).x, (f * Vector3(0, 0, 0.25)).z))
		if not await T.do("Копать"):
			break
		n += 1
		if n == 1:
			T.ok(e.has("h") and not e.get("s", false), "холмик срыт, скелета ещё не видно")
	T.ok(e.get("s", false) and n >= 3, "скелет показался с %d-го раза, на глубине %.2f" % [n, float(e.get("h", 0.0)) - G.world.top((f * Vector3(0, 0, -0.35)).x, (f * Vector3(0, 0, -0.35)).z)])
	T.ok(y._bones.has(int(e.k)), "он лежит в яме")
	var was := P.bag.count("bone")
	await T.aim(T.ground((f * Vector3(0, 0, -0.3)).x, (f * Vector3(0, 0, -0.3)).z))
	T.ok(await T.do("Взять кости") and P.bag.count("bone") == was + 4 and not y._bones.has(int(e.k)), "кости взяты: %d" % P.bag.count("bone"))
	T.ok(T.has_act("Взять кости") < 0, "второй раз не взять")


func _many() -> void:
	print("  не больше шестидесяти")
	var dug := (g.list as Array).filter(func(e: Dictionary) -> bool: return e.has("h")).size()
	var r: Dictionary = Kin.of(v)[0]
	for i in 70:
		G.folk.graves.bury(v, r, "age")
	T.ok((g.list as Array).size() == mini(60, (g.s as Array).size()), "могил %d, мест %d" % [(g.list as Array).size(), (g.s as Array).size()])
	T.ok((g.list as Array).filter(func(e: Dictionary) -> bool: return e.has("h")).size() == dug, "раскопанные остались")
	await _near()
	var used := {}
	for e: Dictionary in g.list:
		used[int(e.k)] = true
	T.ok(used.size() == (g.list as Array).size() and not used.has(-1), "у каждой своё место")


func _again(edit := Callable()) -> void:
	var dir := Saver.create("Кладбище", 7)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	if edit.is_valid():
		edit.call()
	G.saver.save()
	var rules := G.rules
	var id: String = v.id
	P = null
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(7, dir, rules)
	P = G.player
	v = G.folk.villages[id]
	_calm()
	G.saver.path = ""
	Saver.erase(dir)


func _reload() -> void:
	print("  запись и загрузка")
	var shape := func() -> Array: return [int(g.n), (g.list as Array).map(func(e: Dictionary) -> Array: return [int(e.k), e.n, e.get("y", ""), e.has("h"), e.get("s", false), e.get("b", false), e.get("m", 0.0), e.get("u", 0.0)]), g.p]
	var was: Array = shape.call()
	await _again()
	T.ok(await _near(), "кладбище на месте")
	T.ok(str(shape.call()) == str(was), "могилы те же: %d, раскопанных %d" % [(g.list as Array).size(), (g.list as Array).filter(func(e: Dictionary) -> bool: return e.has("h")).size()])


func _old() -> void:
	print("  запись прежней версии")
	await _again(func() -> void:
		for k: String in G.folk.villages:
			G.folk.villages[k].erase("graves"))
	T.ok(await _near() and not (g.list as Array).is_empty() and Graves.count(v) == 0, "кладбище появилось и в старой записи: могил %d" % (g.list as Array).size())


## У города кладбище больше и стоит за последним рядом домов.
func _city() -> void:
	print("  город")
	var w: Dictionary = {}
	for q in G.folk.around(P.global_position, 5):
		if w.is_empty() and not G.folk.quarter.towns.has(q.id) and not Graves.book(q).has("p") and not q.get("wild", false) and Fate.doom(q) > 100.0:
			w = q
	Ages.hurry(w)
	w.town = true
	w.city = true
	Kin.found(w, 40)
	v = w
	await T.stand(T.ground(w.p.x + 7.0, w.p.z + 9.0) + Vector3(0, 0.4, 0))
	g = Graves.book(w)
	T.ok(await _wait(func() -> bool: return g.has("p") and G.folk.graves.yards.has(w.id), 90.0), "у города %s есть кладбище" % w.name)
	if not g.has("p"):
		return
	var c := Vector2(g.p[0], g.p[1])
	var gap := 1e9
	for o: Array in (w.plots as Array) + (w.get("lots", []) as Array):
		gap = minf(gap, Vector2(o[0], o[2]).distance_to(c))
	T.ok((g.list as Array).size() >= 18 and gap >= 19.0, "могил %d, домов %d, от центра %.0f м, до ближнего дома %.0f" % [(g.list as Array).size(), (w.get("lots", []) as Array).size(), c.distance_to(G.flat(w.p)), gap])


## Вскрыть могилу до скелета, как это делает лопата игрока. side - насколько в стороне.
func _open(e: Dictionary, side := 0.0) -> void:
	var F := G.folk.graves
	var s := _spot(e)
	F.mine = true
	for i in 6:
		for z: float in [-0.7, -0.3, 0.1]:
			var c := s * Vector3(side, 0, z)
			G.terrain.dig(Vector3(c.x, G.world.top(c.x, c.z) - 0.05, c.z), 0.42 if side == 0.0 else 0.2, 0.9)
	F.mine = false


func _whole() -> Dictionary:
	for e: Dictionary in g.list:
		if int(e.k) >= 0 and not e.has("h"):
			return e
	return {}


func _acts() -> int:
	return G.folk.gossip.acts.filter(func(a: Dictionary) -> bool: return a.what == "grave" and a.v == v.id).size()


func _quiet() -> void:
	var K := G.folk.trial
	K._over()
	v.erase("case")
	v.erase("wanted")
	v.erase("feuds")
	v.erase("banned")
	G.folk.gossip.acts.clear()
	G.folk.gossip._calm.clear()
	v.rep = 0


## Кто-то из жителей рядом с игроком, лицом к нему и не спит.
func _neighbour(p: Vector3) -> Person:
	for q in G.folk.people:
		if is_instance_valid(q) and is_same(q.village, v) and not q.guest and not q.kid and q.brain == null and q.index != Elder.chief(v):
			q._drop_steps()
			q._get_up()
			q.state = "idle"
			q._t = 60.0
			q.global_position = p + Vector3(0, 0.2, 0)
			q._yaw = atan2(q.global_position.x - P.global_position.x, q.global_position.z - P.global_position.z)
			q.reset_physics_interpolation()
			return q
	return null


func _nobody() -> void:
	for q in G.folk.people:
		if is_instance_valid(q) and is_same(q.village, v) and q.global_position.distance_to(_at()) < 62.0:
			q._drop_steps()
			q.global_position = v.fire + Vector3(G.rng.randf_range(-4, 4), 0.4, G.rng.randf_range(-4, 4)) - (_at() - v.fire).normalized() * 14.0


func _law() -> void:
	print("  потревожил мёртвых")
	_calm()
	await _near()
	Kin.found(v, 12)
	G.folk._people(v)
	_quiet()
	var K := G.folk.trial
	await T.stand(_at() + Vector3(0, 0.3, 0) - (_at() - (v.fire as Vector3)).normalized() * 8.0)
	await T.sec(1.0)
	# Рядом с могилой - не проступок.
	_nobody()
	var e := _whole()
	_neighbour(_at() - (_at() - (v.fire as Vector3)).normalized() * 13.0)
	_open(e, 0.875)
	T.ok(not e.has("h") and _acts() == 0 and K.now.is_empty(), "копать рядом с могилой можно")
	# Вымершая деревня.
	v.empty = G.sky.time
	_open(e)
	v.erase("empty")
	T.ok(e.get("s", false) and not e.has("m") and _acts() == 0, "кладбище вымершей деревни ничьё")
	# Никто не видел.
	_nobody()
	e = _whole()
	_open(e)
	T.ok(e.get("s", false) and e.has("m") and _acts() == 0 and K.now.is_empty(), "никто не видел: пока тихо, скелет %s, проступков %d, суд %s, заметят в %.2f, сейчас %.2f" % [e.get("s", false), _acts(), K.now.get("stage", "-"), float(e.get("m", 0.0)), G.sky.time])
	await _again()
	await _near()
	K = G.folk.trial
	var left := (g.list as Array).filter(func(o: Dictionary) -> bool: return o.has("m"))
	T.ok(left.size() == 1, "тайна пережила запись")
	if left.is_empty():
		return
	e = left[0]
	_nobody()
	G.sky.time = float(e.m) + 0.02
	G.folk.graves._search(v, g)
	T.ok(e.has("u") and not e.has("m") and _acts() == 0 and K.now.is_empty(), "утром нашли, но наугад не винят")
	_neighbour(P.global_position + Vector3(2.5, 0, 0))
	G.folk.graves._search(v, g)
	T.ok(K.now.is_empty(), "без костей не подозревают")
	e.b = true
	P.bag.gain({"id": "bone", "n": 4})
	# Ждём, как в игре: кладбище само смотрит дважды в секунду, а поднятый с лежанки встаёт не сразу.
	for i in 12:
		var off := Vector3(cos(i * 0.8), 0, sin(i * 0.8)) * 2.5  # с одной стороны может заслонить крест
		var q := _neighbour(T.ground(P.global_position.x + off.x, P.global_position.z + off.z))
		await T.sec(0.7)
		if _acts() > 0:
			break
		if q:
			print("    не заметил: лежит %s, дремлет %s, до игрока %.1f, дело %s, видит %s, костей %d, помечена %s, суд занят %s, острог %s" % [q._lying, q.has_meta("nods"), q.global_position.distance_to(P.global_position), q.state, G.folk.culprit.witness([q], 9.0) != null, P.bag.count("bone"), e.has("u"), not G.folk.trial.now.is_empty(), not G.folk.jail.on.is_empty()])
	var told: Dictionary = K.now.get("c", v.get("case", {}))  # вести к старосте могут и чуть позже
	T.ok(_acts() == 1 and told.get("k", "") == "grave", "с костями попался: %s" % (Trial.tale(told) if not told.is_empty() else "-"))
	P.bag.take("bone", P.bag.count("bone"))
	_quiet()
	# Видели: одна могила - один проступок, родня помнит, старосту снимают.
	await T.stand(_at() + Vector3(0, 0.3, 0) - (_at() - (v.fire as Vector3)).normalized() * 8.0)
	v.rep = 0
	e = _whole()
	var kin: Person = _neighbour(P.global_position + Vector3(0, 0, 2.5))
	e.n = Kin.name_of(v, kin.index)
	e.w = kin.woman
	G.folk.elder.me = {}
	G.folk.elder.join(v)
	if G.folk.elder.me.is_empty():
		v.rep = 60
		G.folk.elder.join(v)
	G.folk.elder._win(v)
	T.ok(Trial.heads(v), "игрок здесь старший")
	var rep := int(v.rep)
	_neighbour(P.global_position + Vector3(0, 0, 2.5))
	_open(e)
	_open(e)
	T.ok(_acts() == 1 and int(G.folk.gossip.acts[-1].k) == Graves.HARM and not e.has("m"), "видели: проступок один, имя %d -> %d" % [rep, int(v.rep)])
	T.ok(not Trial.heads(v), "старосту сняли")
	T.ok((v.get("feuds", []) as Array).size() > 0, "родня помнит обиду")
	T.ok(K.now.get("c", {}).get("k", "") == "grave", "ведут на суд")
	var c: Dictionary = K.now.get("c", {})
	if c.is_empty():
		return
	for how: String in ["own", "back", "deny", "silent"]:
		var s := Trial.weigh(v, c, how, [])
		T.ok(s.guilty and s.what == "jail", "ответ %s: %s" % [how, s.text])
	K.now.stage = "ask"
	K.now.spot = G.arr(P.global_position)
	K.answer("own")
	K._carry(v)
	T.ok(not G.folk.jail.on.is_empty(), "сидит в остроге")
	G.folk.jail._end(true)
	T.ok(G.folk.gossip.open_here(v).filter(func(a: Dictionary) -> bool: return a.what == "grave").is_empty(), "отсидел - ответил")


func _views() -> void:
	for i in 3:
		Kin.die(v, int(Kin.of(v)[-1].i), ["raid", "beast:bear", "age"][i])
	await _near()
	var y: Graves.Rows = G.folk.graves.yards[v.id]
	var f := Graves.frame(g)
	P.set_physics_process(false)
	await _eye(f * Vector3(5.5, 0, -13.5), 2.6, f * Vector3(0, 0, -3.0), 0.4, "gr_yard")
	var e: Dictionary = g.list[-1]
	var s := _spot(e)
	await _eye(s * Vector3(0.7, 0, 0.9), 1.5, s * Vector3(0, 0, -1.0), 0.6, "gr_cross")
	print("    надпись: ", P.acts.label)
	e = g.list[0]
	s = _spot(e)
	for i in 5:
		for z: float in [-0.75, -0.3, 0.15, 0.6]:
			for x: float in [-0.2, 0.2]:
				var c := s * Vector3(x, 0, z)
				G.terrain.dig(Vector3(c.x, float(s.origin.y) - 0.12 - i * 0.2, c.z), 0.42, 0.9)
	print("    скелет: ", e.get("s", false), " ", y._bones.keys())
	await _eye(s * Vector3(0.35, 0, 0.75), 2.3, s * Vector3(0, 0, -0.05), -0.9, "gr_dug")


func _eye(p: Vector3, up: float, to: Vector3, high: float, n: String) -> void:
	var e := Vector3(p.x, G.world.height(p.x, p.z) + up, p.z)
	var d := Vector3(to.x, G.world.height(to.x, to.z) + high, to.z) - e
	P.global_position = e - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await T.sec(3.0)
	await T.till(func() -> bool: return G.terrain._want.is_empty() and G.terrain._running == 0, 60.0)
	await T.sec(1.0)
	await T.shot(n)
