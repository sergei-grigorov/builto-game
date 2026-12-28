extends RefCounted
## По-честному: люди не возникают, не тают и не прыгают на глазах. Арг: g - дело кончено рядом с игроком, s - позвали туда, куда
## игрок смотрит, v - дорога в деревню и обратно, d - день в деревне, c - уходящие не копятся, m - проводы
## погибшего от носилок до креста, o - старик умер во сне, t - старый дом разбирают руками,
## e - семья собрала вещи и ушла, а пришедшие остались жить теми же людьми,
## l - вечером огни зажигают люди, z - цена проверок взгляда, w - колодец копают лопатами,
## k - сутки в самом большом городе округи: сколько людей на ногах и не копятся ли к вечеру.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = floorf(G.sky.time) + 0.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gscvd"
	var v := G.folk.around(G.player.global_position, 1, true)[0]
	if only.contains("m") or only.contains("o"):
		# На проводы нужны руки: на хуторе троим не разорваться.
		for q in G.folk.around(G.player.global_position, 6):
			if q.style in ["wood", "stone"] and not q.has("empty") and not Fate.holds(q):
				Ages.hurry(q)
				if int(q.pop) >= 7:
					v = q
					break
	if only.contains("k"):
		await _city()
	if only.contains("v"):
		await _road(v)
	if only.replace("k", "") == "":
		return
	await _stand(v)
	if only.contains("g"):
		await _gone(v)
	if only.contains("s"):
		await _called(v)
	if only.contains("c"):
		await _many(v)
	if only.contains("m"):
		await _mourn(v, false)
	if only.contains("o"):
		await _mourn(v, true)
	if only.contains("z"):
		_cost(v)
	if only.contains("w"):
		await _dug(v)
	if only.contains("l"):
		await _dusk(v)
	if only.contains("t"):
		await _razed(v)
	if only.contains("e"):
		await _moved(v)
	if only.contains("d"):
		await _day(v)


func _clean(what: String) -> void:
	var g: Node = T.guard
	T.ok(g.bad.is_empty(), "%s: никто не возник, не пропал и не прыгнул %s %s" % [what, g.kinds, g.bad.slice(0, 6)])
	g.bad.clear()
	g.kinds.clear()


func _face(p: Vector3) -> void:
	var d := p - G.player.global_position
	if d.length() > 0.5:
		G.player.yaw = atan2(-d.x, -d.z)
		G.player.pitch = -0.08


## На площади, лицом к костру.
func _stand(v: Dictionary) -> void:
	T.guard.on = false
	await T.stand(T.open((v.fire as Vector3) + Vector3(7, 0, 4)))
	_face(v.fire)
	await T.sec(7.0)
	T.guard.on = true
	await T.sec(1.0)
	_clean("пришёл")


func _watch(sec: float, until := Callable()) -> bool:
	var t := 0.0
	while t < sec:
		await T.get_tree().physics_frame
		t += 1.0 / 60.0
		G.player.health = 100.0
		G.player.food = 90.0
		G.player.thirst = 90.0
		if until.is_valid() and until.call():
			return true
	return false


## Пришлый стоит перед игроком, и дело его кончено: уходит ногами в дом.
func _gone(v: Dictionary) -> void:
	Engine.time_scale = 3.0
	var p: Vector3 = T.open(v.fire + Vector3(2, 0, -3))
	T.guard.on = false
	var b := Brain.new()
	var q := Brain.spawn(v, 960, "farmer", p, b, true)
	await T.sec(1.0)
	T.guard.on = true
	b.done = true
	var from := q.global_position
	await T.sec(1.0)
	T.ok(is_instance_valid(q) and q.brain is Leaver, "дело кончено, а человек ещё здесь и уходит")
	var far := [0.0, q.global_position]
	print("    идёт в дом: %s, до порога %.0f м" % [q.brain.get("door"), G.flat(q.brain.get("goal") - from).length()])
	var ref: WeakRef = weakref(q)
	var ok := await _watch(240.0, func() -> bool:
		if ref.get_ref() == null or not is_instance_valid(q) or q.is_queued_for_deletion():
			return true
		_face(q.global_position)
		far[0] = G.flat(q.global_position - from).length()
		far[1] = q.global_position
		return false)
	T.ok(ok and float(far[0]) > 4.0, "ушёл с глаз, прошёл %.0f м, пропал в %.0f м от игрока%s" % [far[0], (far[1] as Vector3).distance_to(G.player.global_position), "" if ok else ", не ушёл: %s %s" % [far[1], q.brain.get("_in")]])
	Engine.time_scale = 1.0
	_clean("уход")


## Позвали прямо туда, куда смотрит игрок: приходит ногами.
func _called(v: Dictionary) -> void:
	Engine.time_scale = 3.0
	var doors := 0
	for d: Vector3 in G.folk.dwellings(v):
		var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
		print("    дом %s в %.0f м: дверь %s, комнаты не видно %s, внутри %s" % [d.snappedf(0.1), d.distance_to(v.fire), not g.is_empty(), Rim.hidden(d + Vector3(0, 0.4, 0)), not g.is_empty() and Doorway.inside(g, d + Vector3(0, 0.45, 0))])
		doors += int(not g.is_empty())
	T.ok(doors > 0, "в деревне есть дома с дверью: %d" % doors)
	for i in 3:
		var p: Vector3 = T.open(v.fire + Vector3(3.0 - i * 3.0, 0, 3.0))
		_face(p)
		await T.sec(0.4)
		var b := Brain.new()
		var q := Brain.spawn(v, 961 + i, "farmer", p, b)
		var from := q.global_position
		T.ok(G.flat(from).distance_to(G.flat(p)) > 2.0 and Rim.hidden(from), "%d: вышел за %.0f м, из дома %s" % [i, from.distance_to(p), q._exit])
		var ok := await _watch(150.0, func() -> bool: return G.flat(q.global_position).distance_to(G.flat(p)) < 1.4)
		T.ok(ok, "и дошёл: до места %.1f м" % G.flat(q.global_position).distance_to(G.flat(p)))
		b.done = true
		var again := Brain.new()
		await T.sec(1.0)
		if is_instance_valid(q) and q.brain is Leaver and (q.brain as Leaver).away():
			print("    уже на пороге: такого не окликают")
		elif is_instance_valid(q) and q.brain is Leaver:
			var o := Brain.spawn(v, 961 + i, "farmer", p, again)
			T.ok(o == q, "позвали снова - вернулся тот же")
			again.done = true
	Engine.time_scale = 1.0
	_clean("пришли по зову")


## Два десятка дел подряд: уходящие не копятся, и кадр не дорожает.
func _many(v: Dictionary) -> void:
	Engine.time_scale = 3.0
	await _watch(60.0)
	var was := G.folk.people.size()
	var most := 0
	for i in 24:
		var b := Brain.new()
		Brain.spawn(v, 970 + i, "farmer", v.fire + Vector3(cos(i) * 4.0, 0, sin(i) * 4.0), b)
		await _watch(3.0)
		b.done = true
		most = maxi(most, G.folk.people.size())
	var t := 0.0
	while t < 200.0 and G.folk.people.size() > was + 2:
		await _watch(5.0)
		t += 5.0
	T.ok(G.folk.people.size() <= was + 2, "разошлись: было %d, самое большее %d, стало %d через %.0f с" % [was, most, G.folk.people.size(), t])
	Engine.time_scale = 1.0
	_clean("толпа")


## Пешком к деревне и мимо: люди выходят из домов, а не вырастают у костра.
func _road(v: Dictionary) -> void:
	var out: Vector3 = Vector3.INF
	for i in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24.0)
		var o: Vector3 = v.p + d * 130.0
		if G.world.water_level(o.x, o.z) < -900.0 and not Ford.crosses(o, v.p) and not Rim.hill(o + Vector3(0, G.world.top(o.x, o.z) - o.y + 1.6, 0), v.fire + Vector3(0, 1, 0)):
			out = o
			break
	if out == Vector3.INF:
		print("    открытой дороги к деревне нет")
		return
	T.guard.on = false
	await T.stand(T.ground(out.x, out.z) + Vector3(0, 0.3, 0))
	await T.sec(8.0)
	T.guard.on = true
	var P := G.player
	P.set_physics_process(false)
	var a := P.global_position
	var b: Vector3 = T.ground(v.fire.x + 7.0, v.fire.z + 4.0)
	for back: bool in [false, true]:
		var len := G.flat(b - a).length()
		var k := 0.0
		while k < len:
			await T.get_tree().physics_frame
			k += 5.0 / 60.0
			var o := (b if back else a).lerp(a if back else b, minf(1.0, k / len))
			P.global_position = Vector3(o.x, maxf(G.world.top(o.x, o.z), P.global_position.y - 0.2) + 0.05, o.z)
			_face(v.fire)
		await _watch(6.0)
		_clean("отошёл, глядя на деревню" if back else "подошёл")
	P.set_physics_process(true)


## Сутки у костра: утро, дела, таверна, сон.
func _day(v: Dictionary) -> void:
	Engine.time_scale = 4.0
	for h: float in [6.0, 10.0, 14.0, 19.0, 23.0]:
		G.sky.time = floorf(G.sky.time) + h / 24.0 + (1.0 if h == 6.0 else 0.0)
		for i in 8:
			_face(v.fire + Vector3(cos(i * 0.8), 0, sin(i * 0.8)) * 20.0)
			await _watch(6.0)
		_clean("в %.0f часов" % h)
	Engine.time_scale = 1.0


## Погибшего выносят и хоронят на глазах: каждый шаг видно, сам собой никто не пропадает.
func _mourn(v: Dictionary, asleep: bool) -> void:
	var F := G.folk
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	var g := Graves.book(v)
	T.ok(await T.till(func() -> bool: return g.has("p"), 30.0), "кладбище размечено")
	await _watch(5.0)
	var free := F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.guest and not q.kid and not q.dead and q.index != Elder.chief(v))
	free.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_to(G.player.global_position) < b.global_position.distance_to(G.player.global_position))
	T.ok(free.size() >= 4, "людей хватает: %d" % free.size())
	var q: Person = free[0]
	var name := q.pname
	var n := (g.list as Array).filter(func(e: Dictionary) -> bool: return int(e.k) >= 0).size()
	if asleep:
		T.guard.on = false
		q._drop_steps()
		q.global_position = q.home
		q.state = "sleep"
		await T.till(func() -> bool:
			q._t = 5.0
			if q._way.is_empty():
				q.state = "sleep"
			return q._lying, 12.0)
		T.guard.on = true
		T.ok(q._lying, "%s спит" % name)
		F.graves.fresh = {}
		Kin.die(v, q.index, "age")
		F.farewell.fall(q, F.graves.fresh, true)
		q.dead = true
		F.people.erase(q)
		q.queue_free()
	else:
		q.hurt(999.0, q.global_position, null)
	T.ok(not F.farewell.list.is_empty() and F.farewell.list[-1].who == name, "%s лежит" % name)
	if F.farewell.list.is_empty():
		return
	var r: Farewell.Rite = F.farewell.list[-1]
	Engine.time_scale = 4.0
	var saw := []
	var last := ["", 0.0, r._body.global_position]
	var jump := [0.0]
	var ref: WeakRef = weakref(r)
	var t := [0.0]
	var ok := await _watch(700.0, func() -> bool:
		t[0] += 1.0 / 60.0
		if ref.get_ref() == null or (ref.get_ref() as Node).is_queued_for_deletion():
			return true
		var o := ref.get_ref() as Farewell.Rite
		if o.stage != last[0]:
			print("    %s с %.0f, %.1f м от игрока, рук %d" % [o.stage, t[0], o.global_position.distance_to(G.player.global_position), o.hands.size()])
			saw.append(o.stage)
			last[0] = o.stage
		jump[0] = maxf(jump[0], o._body.global_position.distance_to(last[2]))
		last[2] = o._body.global_position
		var me := G.player.global_position
		var d := (o.global_position - me) * Vector3(1, 0, 1)
		if d.length() > 9.0:
			var p := me + d.normalized() * 0.03
			G.player.global_position = Vector3(p.x, maxf(G.world.top(p.x, p.z) + 0.05, me.y - 0.05), p.z)
		_face(o.global_position)
		return o.stage in ["left"])
	T.ok(ok, "проводы дошли до конца: %s" % str(saw))
	T.ok(["call", "lay", "carry", "lower", "fill", "cross", "stand"].all(func(s: String) -> bool: return s in saw), "всё по порядку, на глазах")
	T.ok(float(jump[0]) < 1.2, "носилки не прыгали: %.2f м" % jump[0])
	T.ok((g.list as Array).filter(func(e: Dictionary) -> bool: return int(e.k) >= 0).size() == n + 1, "крест на кладбище прибавился")
	await _watch(20.0)
	T.ok(not F.people.any(func(o: Person) -> bool: return is_instance_valid(o) and (o.brain is Farewell.Hand or o.poles != 0)), "все разошлись по своим делам")
	Engine.time_scale = 1.0
	_clean("проводы")


## Старый дом снимают по детали люди с кирками; без людей он не тает, запись посреди дела его не сносит.
func _razed(v: Dictionary) -> void:
	var F := G.folk
	F._finish(v)
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.5 / 24.0
	var i := -1
	for k in (v.done as Array).size():
		if v.done[k] == "house" and (i < 0 or G.vec(v.plots[k]).distance_to(G.player.global_position) < G.vec(v.plots[i]).distance_to(G.player.global_position)):
			i = k
	T.ok(i >= 0, "есть старый дом")
	if i < 0:
		return
	v.done.append("rebuild")
	v.erase("rebuild")
	F._renew(v, "rebuild")
	(v.crew as Crew).begin("rebuild")
	T.ok(v.has("tear"), "старый сруб под разбор")
	if not v.has("tear"):
		return
	var all: int = (v.tear as Array).size()
	_face(v.site)
	var saved: Dictionary = F.save()[v.id]
	T.ok((v.tear as Array).size() == all and (saved.get("tear", []) as Array).size() == all, "запись его не тронула: %d деталей" % all)
	Engine.time_scale = 4.0
	var seen := {}
	var alone := [0]
	var was := [all]
	var ok := await _watch(260.0, func() -> bool:
		_face(v.get("site", v.fire))
		var men := F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and not q._steps.is_empty() and q._steps.any(func(s: Dictionary) -> bool: return s.get("tool", "") == "pick" or s.do in ["lift", "drop"]))
		for q: Person in men:
			seen[q.pname] = true
		var n: int = (v.get("tear", []) as Array).size()
		if n < int(was[0]) and men.is_empty():
			alone[0] += int(was[0]) - n
		was[0] = n
		return n < all * 0.4)
	T.ok(ok, "сняли %d из %d" % [all - int(was[0]), all])
	T.ok(seen.size() > 1, "разбирали люди: %s" % str(seen.keys()))
	T.ok(int(alone[0]) == 0, "само не убавлялось: %d" % alone[0])
	Engine.time_scale = 1.0
	_clean("разборка")
	F._finish(v)


## Уходят те же, кто жил, и приходят - те же, кто остаётся.
func _moved(v: Dictionary) -> void:
	var F := G.folk
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	await _watch(5.0)
	var list := F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.guest and not q.kid and not q.dead and q.brain == null)
	T.ok(list.size() > 4, "дома %d" % list.size())
	var ids := {}
	var men := []
	for q: Person in list.slice(0, 3):
		ids[q.get_instance_id()] = q.pname
		men.append(Kin.take(v, q.index))
	var b := F.exodus.depart(men, v.fire + Vector3(4, 0, 4), "free")
	b.t = 0.0
	b.to = v.id
	b.way = [G.arr((v.p as Vector3) + Vector3(30, 0, 12)), G.arr(v.p)]
	var row: Array = F.exodus._men.get(b.id, [])
	T.ok(row.size() == 3 and row.all(func(q: Person) -> bool: return ids.has(q.get_instance_id())), "в дорогу вышли те же трое: %d" % row.size())
	Engine.time_scale = 4.0
	var packs := [0]
	var ok := await _watch(160.0, func() -> bool:
		var one: Variant = row[0]
		if is_instance_valid(one):
			_face((one as Person).global_position)
		packs[0] = maxi(packs[0], row.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person)._load.visible).size())
		return not F.exodus.bands.has(b))
	T.ok(int(packs[0]) > 0, "с узлами: %d" % packs[0])
	T.ok(ok and row.all(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain == null and not (q as Person).guest and is_same((q as Person).village, v)), "пришли в деревню и остались жить теми же людьми")
	T.ok(row.all(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).pname == ids.get((q as Person).get_instance_id(), "")), "имена прежние")
	Engine.time_scale = 1.0
	_clean("переезд")


## Сколько стоит спросить, видно ли место: от него зависит, можно ли спрашивать чаще.
func _cost(v: Dictionary) -> void:
	var pts := []
	for i in 400:
		var p: Vector3 = v.fire + Vector3(cos(i * 0.7), 0, sin(i * 0.7)) * (3.0 + i * 0.2)
		pts.append(Vector3(p.x, G.world.top(p.x, p.z), p.z))
	var t0 := Time.get_ticks_usec()
	for p: Vector3 in pts:
		Rim.unseen(p)
	var t1 := Time.get_ticks_usec()
	for p: Vector3 in pts:
		Rim.hidden(p)
	var t2 := Time.get_ticks_usec()
	var worst := 0
	for i in 40:
		var a := Time.get_ticks_usec()
		Comings.source(v, v.fire + Vector3(cos(i), 0, sin(i)) * 4.0)
		worst = maxi(worst, Time.get_ticks_usec() - a)
	print("    взгляд: край %.1f мкс, со стенами %.1f мкс, найти выход %.2f мс в худшем случае" % [(t1 - t0) / 400.0, (t2 - t1) / 400.0, worst / 1000.0])
	T.ok((t2 - t1) / 400.0 < 200.0, "проверка за стеной дешёвая")


func _dug(v: Dictionary) -> void:
	var F := G.folk
	F._finish(v)
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	F.force = "well"
	F._start_next(v)
	F.force = ""
	T.ok(v.has("pit") or Rim.hidden(v.site), "колодец ещё не выкопан: %d" % (v.get("pit", []) as Array).size())
	if not v.has("pit"):
		return
	(v.crew as Crew).begin("well")
	var n: int = (v.pit as Array).size()
	Engine.time_scale = 4.0
	var men := {}
	var ok := await _watch(200.0, func() -> bool:
		_face(v.get("site", v.fire))
		for q: Person in F.people:
			if is_instance_valid(q) and not q._steps.is_empty() and q._steps[0].get("tool", "") == "shovel":
				men[q.pname] = true
		return not v.has("pit"))
	Engine.time_scale = 1.0
	T.ok(ok and not men.is_empty(), "выкопали %d выемок: %s" % [n, men.keys()])
	F._finish(v)
	_clean("колодец")


func _city() -> void:
	var F := G.folk
	var v: Dictionary = {}
	for q in F.around(G.player.global_position, 5, true):
		Ages.hurry(q)
		if v.is_empty() or F.homes(q) > F.homes(v):
			v = q
	print("    %s: дворов %d, жителей %d, город %s" % [v.name, F.homes(v), int(v.pop), v.get("city", false)])
	await _stand(v)
	Engine.time_scale = 4.0
	var rows := []
	var first := -1
	var last := 0
	G.sky.time = floorf(G.sky.time) + 1.0 + 6.0 / 24.0
	while G.sky.hour() < 23.0 and G.sky.hour() >= 5.9:
		var t0 := G.sky.hour()
		Rim.asked = 0
		var f0 := Engine.get_physics_frames()
		var most := [0, 0, 0]
		while G.sky.hour() - t0 < 2.4 and G.sky.hour() >= t0:
			_face(v.fire + Vector3(cos(t0 * 5.0), 0, sin(t0 * 5.0)) * 20.0)
			await _watch(3.0)
			var now := [0, 0, 0]
			for q: Variant in F.people:
				if is_instance_valid(q):
					now[0] += 1
					now[1] += int((q as Person).state == "walk")
					now[2] += int((q as Person).brain is Leaver)
			for i in 3:
				most[i] = maxi(most[i], now[i])
			last = now[0]
		if first < 0:
			first = most[0]
		rows.append("%.0f ч: людей %d, на ногах %d, уходят %d, взглядов %.2f за шаг" % [t0, most[0], most[1], most[2], float(Rim.asked) / maxi(1, Engine.get_physics_frames() - f0)])
		print("    ", rows[-1])
	Engine.time_scale = 1.0
	T.ok(last <= first + 6, "к вечеру не накопились: утром %d, вечером %d" % [first, last])
	_clean("город")


## Свеча в доме, где кто-то есть: зажигает её хозяин, хоть бы она и стояла в другом углу или наверху. То же правило, что в Folk._hearths.
func _home(v: Dictionary, at: Vector3) -> bool:
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		var c := G.vec(v.plots[i])
		if G.flat(c).distance_to(G.flat(at)) < 5.2 and G.folk._someone(c, 4.6):
			return true
	return false


## До ближнего человека: по земле и по высоте.
func _nearest(at: Vector3) -> String:
	var best := ""
	var bd := INF
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and not (q as Person).dead:
			var o := (q as Person).global_position
			if o.distance_to(at) < bd:
				bd = o.distance_to(at)
				best = "ближний человек в %.1f м, по высоте %.1f" % [G.flat(o).distance_to(G.flat(at)), o.y - at.y]
	return best


## Сумерки: свечи и костёр загораются, только когда рядом есть человек.
func _dusk(v: Dictionary) -> void:
	var F := G.folk
	G.sky.time = floorf(G.sky.time) + 1.0 + 15.0 / 24.0
	for f in G.fires.list:
		if f.folk and f.global_position.distance_to(v.fire) < 60.0:
			f.quench()
	await _watch(4.0)
	var lamps := []
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		for id in G.build.structure.near(G.vec(v.plots[i]) + Vector3(0, 1.2, 0), 3.4):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.folk > 0 and p.fix == "lamp":
				p.data.on = false
				lamps.append(id)
	Engine.time_scale = 4.0
	var was := {}
	var alone := []
	var lit := [0]
	G.sky.time = floorf(G.sky.time) + 17.2 / 24.0
	await _watch(150.0, func() -> bool:
		for id: int in lamps:
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.data.get("on", false) and not was.has(id):
				was[id] = true
				lit[0] += 1
				if not F._someone(p.xf.origin, 6.5) and not F._someone(Vector3(p.xf.origin.x, G.world.height(p.xf.origin.x, p.xf.origin.z), p.xf.origin.z), 6.5) and not Rim.hidden(p.xf.origin) and not _home(v, p.xf.origin):
					alone.append("%s %s %s" % [p.item, p.xf.origin.snappedf(0.1), _nearest(p.xf.origin)])
		for f in G.fires.list:
			if f.folk and f.lit and not was.has(f.get_instance_id()) and f.global_position.distance_to(v.fire) < 60.0:
				was[f.get_instance_id()] = true
				lit[0] += 1
				if not F._someone(f.global_position, 6.5) and not Rim.hidden(f.global_position):
					alone.append("очаг %s %s, дома города %s, под кровлей %s, %s" % [f.kind, f.global_position.snappedf(0.1), f.lot, f.boxed(), _nearest(f.global_position)])
		return false)
	Engine.time_scale = 1.0
	T.ok(int(lit[0]) > 1, "к ночи зажгли огней: %d из %d" % [lit[0], lamps.size()])
	T.ok(alone.is_empty(), "сам собой ни один не загорелся: %s" % str(alone))
	_clean("сумерки")
