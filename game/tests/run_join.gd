extends RefCounted
## Чужие люди: подобрали - пассажир (p), в команду - только через вопрос (h), своё судно рядом - чужие не подходят (n), запись, где
## игрок уже числится в чужой команде (o), чужой отряд на суше (b).

var T: Node
var Y: RefCounted
var Hb: RefCounted
var home := Vector3.ZERO
var camp := Vector3.ZERO
var v: Dictionary
var w: Dictionary
var s: Squad


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	Hb = load("res://tests/run_harbor.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	G.sky.time = 3.36
	var P := G.player
	home = await Y._flat(t)
	s = G.folk.squad
	for q in G.folk.around(P.global_position, 14):
		if q.get("shore") == null and not G.folk._shore(q):
			continue
		if v.is_empty():
			v = q
		elif w.is_empty():
			w = q
	t.ok(not w.is_empty(), "две деревни у воды")
	if w.is_empty():
		return
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "phnob"
	for k: String in only:
		_clean()
		G.sky.time = floorf(G.sky.time) + 1.36
		await t.sec(0.5)
		await call("_" + k)


func _clean() -> void:
	G.hud.close()
	G.folk.harbor.trips.clear()
	for b in G.folk.gang.list.duplicate():
		b.close()
	G.folk.gang.list.clear()
	for q: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in q.mates.duplicate():
			var o := q.person(m)
			if o:
				G.folk.people.erase(o)
				o.queue_free()
		q.mates.clear()
	G.folk.crew.vessel = null
	G.folk.culprit.cases.clear()


func _men(at: Vector3, job := "follow", n := 4) -> void:
	for i in n:
		var o := at + Vector3(cos(i * 1.5), 0, sin(i * 1.5)) * 2.5
		o.y = G.world.top(o.x, o.z)
		s.mates.append({"village": v.id, "index": 40 + i, "name": ["Егор", "Лука", "Марк", "Фома"][i], "trade": "wood", "role": "", "job": job, "work": "hunter", "fed": G.sky.time + 3.0, "use": G.sky.time + 3.0, "tired": 0.0, "at": G.arr(o), "post": G.arr(o), "since": G.sky.time, "near": G.sky.time})


## Судно в рейсе, игрок в воде рядом. Отдаёт рейс.
func _overboard() -> Dictionary:
	var P := G.player
	var H := G.folk.harbor
	v.rep = 5
	var ship: Vehicle = Hb._moor(v, "sloop", 3)
	await T.sec(3.0)
	var ok := H.set_out(v, w, ship)
	T.ok(ok, "судно вышло в рейс")
	if not ok:
		return {}
	var tr: Dictionary = H.trips[-1]
	G.folk.freight._clock(G.folk.freight.of_trip(tr), 9.0)
	tr.t = 0.0
	await T.sec(3.0)
	await Hb._near(T, ship)
	P.set_physics_process(true)
	var c := ship.global_position + ship.global_basis.x * 14.0
	for i in 24:
		var o := ship.global_position + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * 15.0
		if Seaway.depth(o) > Seaway.depth(c) and Seaway.depth(ship.global_position.lerp(o, 0.5)) > 1.6:
			c = o
	P.deck = null
	P.global_position = Vector3(c.x, G.world.water_level(c.x, c.z) - 1.2, c.z)
	await T.sec(1.0)
	tr.hail = 90.0
	tr.told = false
	return tr


## Экран отряда: какие на нём надписи и кнопки.
func _screen() -> PackedStringArray:
	G.hud.open("squad")
	await T.sec(0.4)
	var out := PackedStringArray()
	_read(G.hud.screen, out)
	await T.shot("jn_squad%d" % Time.get_ticks_msec())
	return out


func _read(n: Node, out: PackedStringArray) -> void:
	if n is Label and (n as Label).text != "" and (n as Label).is_visible_in_tree():
		out.append((n as Label).text)
	elif n is Button and (n as Button).text != "" and (n as Button).is_visible_in_tree():
		out.append((n as Button).text)
	for c in n.get_children():
		if not c.is_queued_for_deletion():
			_read(c, out)


static func _has(list: PackedStringArray, what: String) -> bool:
	for q in list:
		if q.contains(what):
			return true
	return false


func _press(what: String) -> bool:
	return _hit(G.hud.screen, what)


func _hit(n: Node, what: String) -> bool:
	if n is Button and not n.is_queued_for_deletion():
		var all := PackedStringArray([(n as Button).text])
		_read(n, all)
		if _has(all, what):
			(n as Button).pressed.emit()
			return true
	for c in n.get_children():
		if _hit(c, what):
			return true
	return false


## Подобрали плывущего, а у него свой отряд на берегу. Он пассажир, отряд ждёт, вышел на берег - всё как было.
func _p() -> void:
	print("  подобрали в море")
	var P := G.player
	await T.put(home + Vector3(0, 0.6, 0))
	_men(home)
	await T.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), 12.0)
	var tr: Dictionary = await _overboard()
	if tr.is_empty():
		return
	await T.till(func() -> bool: return tr.told, 40.0)
	T.ok(tr.told, "подошли и окликнули")
	P.acts._scan()
	T.ok(T.has_act("Наняться") < 0 and T.has_act("На борт, пассажиром") >= 0, "из воды в команду не зовут: %s" % T.names())
	var ship: Vehicle = tr.ship
	var jump := 0.0
	var last := P.global_position
	await T.do("На борт, пассажиром")
	for i in 1400:
		await T.get_tree().physics_frame
		jump = maxf(jump, P.global_position.distance_to(last))
		last = P.global_position
		if P.deck == ship and P.is_on_floor():
			break
	T.ok(P.deck == ship, "подняли на палубу")
	T.ok(jump < 1.0, "подняли, а не перенесли: самый большой шаг %.2f м" % jump)
	T.ok(tr.get("lift", false) and not tr.get("hired", false), "пассажир, не матрос")
	T.ok(s.mates.size() == 4 and s.mates.all(func(m: Dictionary) -> bool: return m.job != "follow" and m.get("back", false)), "свои ждут: %s" % [s.mates.map(func(m: Dictionary) -> String: return m.job)])
	await T.sec(3.0)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return Seaway.depth(G.vec(m.post)) < 0.4 and (s.person(m) == null or not _over(ship, s.person(m)))), "и остались на берегу, а не прыгнули за ним на судно")
	var seen: PackedStringArray = await _screen()
	T.ok(_has(seen, "Ты пассажир на судне деревни"), "на экране отряда видно, кто он: %s" % " | ".join(seen).left(260))
	T.ok(_has(seen, "Егор") and _has(seen, "ждёт тебя"), "свой отряд отдельным списком")
	T.ok(not _has(seen, "Уйти из команды"), "пассажиру уходить неоткуда")
	G.hud.close()
	# Сошёл на берег.
	await T.stand(T.ground(home.x + 30.0, home.z) + Vector3(0, 0.6, 0))
	await T.till(func() -> bool: return not tr.get("lift", false), 16.0)
	if tr.get("lift", false):
		print("    всё ещё пассажир: на суше %.1f с, в воде %s, лезет %s, судно в %.0f м, под стражей %s" % [G.folk.enlist._dry, P.in_water, P.climbing, ship.global_position.distance_to(P.global_position), not G.folk.culprit.me.is_empty()])
	T.ok(not tr.get("lift", false), "сошёл на берег - больше не пассажир: палуба %s, земля под ногами %s" % [P.deck, P.is_on_floor()])
	await T.put(G.vec(s.mates[0].at) + Vector3(5, 0.6, 0))
	await T.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return m.job == "follow"), 12.0)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job == "follow"), "вернулся - свои снова с ним: %s" % [s.mates.map(func(m: Dictionary) -> String: return m.job)])
	T.ok(G.folk.culprit.cases.is_empty() and G.folk.culprit.stain().is_empty(), "вины за ним нет")


## Стоит ли человек над палубой этого судна.
static func _over(v: Vehicle, q: Person) -> bool:
	var o := v.global_transform.affine_inverse() * q.global_position
	return absf(o.x) < v._wide * 0.5 and absf(o.z) < v._len * 0.5 and o.y > -1.0


## В команду: кнопка только спрашивает. «Нет» - ничего не меняет, «Да» - матрос, и уйти можно без вины.
func _h() -> void:
	print("  наняться в команду")
	var P := G.player
	var tr: Dictionary = await _overboard()
	if tr.is_empty():
		return
	_men(home)
	var ship: Vehicle = tr.ship
	G.folk.harbor._aboard(tr, false)
	await T.till(func() -> bool: return P.deck == ship and P.is_on_floor(), 16.0)
	var out: bool = await T.till(func() -> bool: return (G.folk.harbor._men.get(tr.id, []) as Array).size() > 0, 12.0)
	T.ok(out, "команда на палубе: до судна %.0f м, игрок на палубе %s, рейс %s" % [ship.global_position.distance_to(P.global_position), P.deck == ship, tr.keys()])
	if not out:
		return
	var q: Person = G.folk.harbor._men[tr.id][0]
	P.acts.list.clear()
	q.brain.options(P.acts, q)
	var i: int = T.has_act("Наняться в команду...")
	T.ok(i >= 0, "в разговоре: %s" % T.names())
	if i < 0:
		return
	var ask: Callable = P.acts.list[i].fn
	ask.call()
	await T.sec(0.4)
	T.ok(G.hud.name_open == "join" and not tr.get("hired", false), "одного касания мало: сперва вопрос")
	var seen := PackedStringArray()
	_read(G.hud.screen, seen)
	print("      ", " | ".join(seen))
	await T.shot("jn_ask")
	T.ok(_has(seen, "Твой отряд, людей: 4") and _has(seen, "главным остаётся Егор"), "сказано, что будет с отрядом")
	_press("Останешься сам себе хозяин")
	await T.sec(0.3)
	T.ok(G.hud.screen == null and not tr.get("hired", false) and tr.get("lift", false), "отказался - так и пассажир")
	ask.call()
	await T.sec(0.3)
	_press("Да, иду к ним")
	await T.sec(0.3)
	T.ok(tr.get("hired", false) and not tr.get("lift", false), "согласился - матрос")
	seen = await _screen()
	T.ok(_has(seen, "Ты матрос на судне деревни") and _has(seen, "Уйти из команды") and _has(seen, "Егор"), "экран отряда: %s" % " | ".join(seen).left(260))
	_press("Уйти из команды")
	await T.sec(0.4)
	T.ok(not tr.get("hired", false) and tr.get("lift", false) and G.folk.culprit.me.is_empty() and G.folk.culprit.cases.is_empty() and G.folk.culprit.stain().is_empty(), "ушёл без наказания, едет пассажиром")
	G.hud.close()


## Своё судно рядом: чужие мимо.
func _n() -> void:
	print("  своё судно рядом")
	var tr: Dictionary = await _overboard()
	if tr.is_empty():
		return
	tr.hail = 0.0
	tr.look = 0.0
	var ship: Vehicle = tr.ship
	var c := G.folk.crew
	var own := Shipwright.spawn("cutter", Transform3D(Basis.IDENTITY, G.player.global_position + (G.player.global_position - ship.global_position).normalized() * 45.0 + Vector3(0, 1.0, 0)))
	own.moored = true
	c.vessel = own
	c.mates.append({"village": v.id, "index": 70, "name": "Клим", "trade": "wood", "role": "helm", "job": "own", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(own.global_position), "post": G.arr(own.global_position), "since": G.sky.time, "near": G.sky.time, "cap": true})
	await T.sec(12.0)
	T.ok(Enlist.own_near() and float(tr.get("hail", 0.0)) <= 0.0 and not tr.get("lift", false) and not tr.get("hired", false), "чужое судно не подбирает того, кого ждут свои")
	c.mates.clear()
	c.vessel = null
	own.lost = true
	own.queue_free()


## Запись прежней сборки: игрок уже в чужой команде, а свой отряд ходит «за ним».
func _o() -> void:
	print("  старая запись")
	var P := G.player
	var tr: Dictionary = await _overboard()
	if tr.is_empty():
		return
	_men(home)
	var ship: Vehicle = tr.ship
	P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0, 0, 0.5)) + Vector3(0, 0.3, 0))
	tr.hail = 0.0
	tr.hired = true  # как записала прежняя сборка: без вопроса
	await T.sec(4.0)
	T.ok(P.deck == ship, "на чужой палубе")
	T.ok(s.mates.size() == 4 and s.mates.all(func(m: Dictionary) -> bool: return m.job != "follow"), "отряд ждёт на берегу")
	var seen: PackedStringArray = await _screen()
	T.ok(_has(seen, "Ты матрос на судне") and _has(seen, "Уйти из команды"), "видно, что он в чужой команде, и как уйти")
	_press("Уйти из команды")
	await T.sec(0.3)
	T.ok(not tr.get("hired", false) and G.folk.culprit.stain().is_empty(), "ушёл без наказания")
	G.hud.close()


## Чужой отряд на суше: тоже через вопрос.
func _b() -> void:
	print("  чужой отряд")
	var P := G.player
	await T.put(home + Vector3(0, 0.6, 0))
	G.folk.gang._next = G.sky.time + 99.0
	G.folk.gang.start(v, "wander", home + Vector3(12, 0, 0))
	var b: Gang.Band = G.folk.gang.list[-1]
	b.move = G.sky.time + 99.0
	_men(home)
	await T.till(func() -> bool: return b.squad.person(b.lead()) != null, 12.0)
	var q := b.squad.person(b.lead())
	P.acts.list.clear()
	b.options(P.acts, q, b.lead())
	var i: int = T.has_act("Попроситься в отряд...")
	T.ok(i >= 0, "кнопки: %s" % T.names())
	if i < 0:
		return
	(P.acts.list[i].fn as Callable).call()
	await T.sec(0.3)
	T.ok(G.hud.name_open == "join" and not b.me, "сперва вопрос")
	_press("Да, иду к ним")
	await T.sec(0.3)
	T.ok(b.me and s.mates.all(func(m: Dictionary) -> bool: return m.job != "follow"), "в чужом отряде, свои ждут")
	var seen: PackedStringArray = await _screen()
	T.ok(_has(seen, "Ты в чужом отряде") and _has(seen, "Уйти из отряда") and _has(seen, "Егор"), "экран отряда: %s" % " | ".join(seen).left(260))
	_press("Уйти из отряда")
	await T.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return m.job == "follow"), 10.0)
	T.ok(not b.me and s.mates.all(func(m: Dictionary) -> bool: return m.job == "follow"), "ушёл, свои снова с ним")
	G.hud.close()
