extends RefCounted
## По словам Сергея 01.01: отряд и его быт. Буквы: e - еду и нужное берут из своей шлюпки, c - лагерь растёт, когда людей нанимают по
## одному, t - на общем столе всегда по порции на каждого, а повар готовит столько, сколько съели, w - жалованье раз в неделю, долг
## гасит дух, но не поднимает бунта, h - наём за деньги, какое бы ни было имя, b - первый удар своему прощают, f - форма одна на всех, p - припасы
## по числу ртов: осенью на всю зиму, а зимой, когда собирать нечего, идут на охоту, k - повар: кормить своих важнее
## приказа, еды мало - зовёт добытчика на охоту, нет его - идёт сам и не жалуется.
const A := preload("res://tests/run_asked.gd")

var T: Node
var s: Squad


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.player.spared = true
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.till(func() -> bool: return G.player._landing == 0.0, 20.0)
	s = G.folk.squad
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ewhbfctpk"
	for k: String in only:
		await call("_" + k)
	Engine.time_scale = 1.0


func _e() -> void:
	var by := A.new()
	var c: Array = by._coast(T, G.player)
	if c.is_empty():
		T.ok(false, "берега рядом нет")
		return
	var dry: Vector3 = c[0]
	var out: Vector3 = c[2]
	await T.put(dry + Vector3(0, 0.4, 0) - out * 2.0)
	await T.sec(6.0)
	s = await by._crew(T, dry - out * 4.0, 3)
	s.depot = dry - out * 7.0
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	var v: Vehicle = by._spawn_boat(c[1], out)
	await T.sec(2.0)
	Hold.heap(v, "bread", 20)
	Hold.heap(v, "rope", 9)
	await T.sec(1.5)
	_bare()
	T.ok(s.note().contains("шлюпках"), "на экране видно, что погружено: %s" % s.note())
	for m: Dictionary in s.mates:
		m.fed = G.sky.time - Squad.MEAL * 2.0
		m.job = "own"
	s.camp = {}
	var was := Hold.count(v, "bread")
	await T.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return G.sky.time - float(m.fed) < Squad.MEAL), 30.0)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return G.sky.time - float(m.fed) < Squad.MEAL) and was - Hold.count(v, "bread") == 3, "на берегу поели из шлюпки: хлеба было %d, стало %d" % [was, Hold.count(v, "bread")])
	# И сидя в ней.
	s.rowers.v = v
	print("    ", s.rowers.embark(s.mates.duplicate()))
	await T.till(func() -> bool: return s.rowers.men.size() == 3 and s.rowers._in.all(func(b: bool) -> bool: return b), 50.0)
	for m: Dictionary in s.mates:
		m.fed = G.sky.time - Squad.MEAL * 2.0
	was = Hold.count(v, "bread")
	await T.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return G.sky.time - float(m.fed) < Squad.MEAL), 30.0)
	T.ok(was - Hold.count(v, "bread") == 3, "и сидя в шлюпке: хлеба было %d, стало %d" % [was, Hold.count(v, "bread")])
	s.rowers.quit(true)
	await T.till(func() -> bool: return s.rowers.men.is_empty(), 30.0)
	await T.sec(4.0)
	# Верёвка для дела лежит в шлюпке: сходят и принесут, а не пойдут драть траву.
	s.store = {"log": 12}
	s.hulls_at = 0
	var bad := RaftOrder.lay(s, false)
	T.ok(bad == "", "взялись вязать плот %s" % bad)
	for m: Dictionary in s.mates:
		m.job = "raft"
	var had := Hold.count(v, "rope")
	Engine.time_scale = 4.0
	await T.till(func() -> bool: return s.plot.is_empty(), 240.0)
	Engine.time_scale = 1.0
	T.ok(s.plot.is_empty() and Hold.count(v, "rope") < had, "плот связали верёвкой из шлюпки: было %d, стало %d, на складе %s" % [had, Hold.count(v, "rope"), s.store])
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and ((n as Vehicle) == v or (n as Vehicle).is_raft()):
			(n as Vehicle).lost = true
			n.queue_free()
	await T.sec(1.0)


func _bare() -> void:
	for i in G.player.bag.slots.size():
		G.player.bag.slots[i] = {}


func _flat_home() -> Vector3:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	return await Y._flat(T)


func _man(i: int, at: Vector3, trade := "wood") -> Dictionary:
	var from: Dictionary = G.folk.around(G.player.global_position, 14)[0]
	return {"village": from.id, "index": 470 + i, "name": "Друг%d" % i, "trade": trade, "role": "", "job": "own", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "since": G.sky.time, "near": G.sky.time, "at": G.arr(at), "post": G.arr(at)}


func _empty() -> void:
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	if not s.camp.is_empty():
		s.strike_camp()
	s.store = {}
	s.agenda.list.clear()  # каждый раздел начинает без прежних приказов


## Нанимают по одному: мест в лагере всякий раз хватает всем.
func _c() -> void:
	var home := await _flat_home()
	_empty()
	await T.put(home + Vector3(6, 0.4, 6))
	s.store = {"bread": 200, "log": 20, "plank": 4}
	s.mates.append(_man(0, home + Vector3(2, 0.3, 2)))
	await T.sec(2.0)
	print("    ", s.make_camp(home), " камп ", s.camp.get("at", "-"))
	for m: Dictionary in s.mates:
		m.job = "own"
	var steps := []
	Engine.time_scale = 6.0
	for n in [1, 2, 3, 5, 6, 8]:
		while s.mates.size() < n:
			s.mates.append(_man(s.mates.size(), home + Vector3(2, 0.3, -2)))
		await T.till(func() -> bool:
			G.sky.time = floorf(G.sky.time) + 0.40
			for m: Dictionary in s.mates:
				m.fed = G.sky.time
			return s.beds().size() >= s.mates.size() + 1 and s._hut.is_empty(), 200.0)
		steps.append("%d: мест %d, шалашей %d" % [n, s.beds().size(), int(s.camp.huts)])
		T.ok(s.beds().size() >= n + 1, "людей %d - спальных мест хватает и игроку: %d" % [n, s.beds().size()])
	Engine.time_scale = 1.0
	print("    ", steps)
	T.ok(int(s.camp.huts) <= 5, "лишних шалашей не ставят: %d" % int(s.camp.huts))


## Стол полон, а сырого убывает ровно столько, сколько съели.
func _t() -> void:
	var home := await _flat_home()
	_empty()
	await T.put(home + Vector3(6, 0.4, 6))
	s.store = {"log": 40, "plank": 60, "firewood": 40, "meat": 40}
	for i in 5:
		s.mates.append(_man(i, home + Vector3(2.0 - i, 0.3, 2), "cook" if i == 0 else "build"))
	await T.sec(2.0)
	s.make_camp(home)
	for m: Dictionary in s.mates:
		m.job = "own"
	Engine.time_scale = 6.0
	var day := floorf(G.sky.time)
	var keep := func() -> void:
		if G.sky.hour() > 17.0 or G.sky.hour() < 8.5:
			G.sky.time = day + 0.375
	await T.till(func() -> bool:
		keep.call()
		return not s.feast.tables().is_empty() and s.feast.left() >= s.feast.want(), 400.0)
	var f := s.feast
	T.ok(f.left() == f.want() and f.want() == 6, "на столе по порции на каждого: %d из %d, %s" % [f.left(), f.want(), str(f.dish)])
	await T.sec(60.0)
	var ready := f.left() + f._food()
	T.ok(ready <= f.want() + 1, "про запас не варят: готового %d, сырого %d" % [ready, s.raw_food()])
	var raw := s.raw_food()
	# Двое поели - повар готовит двоим.
	for i in 2:
		f.take()
	T.ok(f.left() == f.want() - 2, "двое съели: на столе %d" % f.left())
	await T.till(func() -> bool:
		keep.call()
		for m: Dictionary in s.mates:
			m.fed = G.sky.time
		return f.left() >= f.want(), 200.0)
	T.ok(f.left() == f.want() and raw - s.raw_food() >= 1 and raw - s.raw_food() <= 3, "стол снова полон, сырого ушло %d" % (raw - s.raw_food()))
	# Проголодался не в час еды - идёт к столу сам.
	var m0: Dictionary = s.mates[2]
	m0.fed = G.sky.time - Squad.MEAL * 1.2
	G.sky.time = floorf(G.sky.time) + 0.42
	var seen := [false]
	await T.till(func() -> bool:
		var q := s.person(m0)
		seen[0] = seen[0] or q != null and not (q.brain as Mate).board.is_empty()
		return G.sky.time - float(m0.fed) < 0.1, 60.0)
	T.ok(seen[0] and G.sky.time - float(m0.fed) < 0.1, "голодный сел за стол и поел")
	# Запас грузят - со стола забирают тоже.
	for m: Dictionary in s.mates:
		m.job = "load"
	await T.sec(6.0)
	T.ok(f.left() == 0, "запас грузят - стол убран: %s" % str(s.store))
	Engine.time_scale = 1.0


func _w() -> void:
	_empty()
	for i in 4:
		s.mates.append(_man(i, G.player.global_position + Vector3(2.0 + i, 0.3, 2)))
	var w := s.wages
	w.due = -1.0
	w.owe = 0
	w.tick()
	T.ok(w.due > G.sky.time + 6.9 and w.bill() == 20, "первый раз платят через неделю: %s" % w.note())
	_bare()
	s.store = {"coin": 12}
	G.player.bag.gain({"id": "coin", "n": 30})
	w.due = G.sky.time
	w.tick()
	T.ok(s.count("coin") == 0 and G.player.bag.count("coin") == 22 and w.owe == 0, "казны не хватило - добавили из рюкзака: казна %d, рюкзак %d, долг %d" % [s.count("coin"), G.player.bag.count("coin"), w.owe])
	G.player.bag.take("coin", 22)
	var k0 := Regard.spirit(s)
	var z0 := Squad.zeal(s.mates[0])
	var low := []
	for i in 6:
		w.due = G.sky.time
		w.tick()
		low.append([snappedf(Regard.spirit(s), 0.01), snappedf(Squad.zeal(s.mates[0]), 0.01)])
	print("    дух и прыть по неделям: ", low)
	T.ok(float(low[0][0]) < k0 and float(low[1][0]) < float(low[0][0]) and float(low[0][1]) < z0 and float(low[5][1]) >= 0.6, "без жалованья дух и работа проседают понемногу: было %.2f и %.2f" % [k0, z0])
	T.ok(s.court.mutiny.spirit() >= k0 - 0.02, "но до бунта из-за денег не доходит: %.2f" % s.court.mutiny.spirit())
	T.ok(s.court.reasons().any(func(x: String) -> bool: return x.contains("жалованье")), "и видно отчего: %s" % str(s.court.reasons()))
	var d := s.save()
	w.owe = 0
	s.wages.restore(d.wages)
	T.ok(w.owe == 120, "долг переживает запись: %d" % w.owe)
	s.add("coin", 200)
	for i in 11:
		w.tick()
	T.ok(w.owe == 0 and s.count("coin") == 80 and absf(Regard.spirit(s) - k0) < 0.02, "появились монеты - долг отдан, всё как было: казна %d, дух %.2f" % [s.count("coin"), Regard.spirit(s)])
	# Раздать самому.
	s.court.feel("обида", -0.4, 6.0)
	for m: Dictionary in s.mates:
		m.sore = G.sky.time + 3.0
	var sad := Regard.spirit(s)
	T.ok(s.court.mutiny.treat() == "" and Regard.spirit(s) > sad + 0.5 and s.count("coin") == 68, "раздал по монете-другой - подобрели: %.2f -> %.2f" % [sad, Regard.spirit(s)])
	T.ok(s.court.mutiny.treat() != "", "второй раз за день не возьмут")


func _adult() -> Person:
	var best: Person = null
	for o: Variant in G.folk.people:
		var q := o as Person if is_instance_valid(o) else null
		if q and not q.kid and not q.guest and q.brain == null and not G.folk.elder.is_chief(q) and not q.dead and (best == null or q.global_position.distance_to(G.player.global_position) < best.global_position.distance_to(G.player.global_position)):
			best = q
	return best


func _h() -> void:
	_empty()
	var v: Dictionary = G.folk.around(G.player.global_position, 14)[0]
	await T.put((v.p as Vector3) + Vector3(6, 1.0, 6))
	await T.sec(25.0)
	var q := _adult()
	if q == null:
		T.ok(false, "в деревне никого")
		return
	q.village.rep = 0
	T.ok(Squad.bribe(q.village) == 50, "при ровных отношениях 50: %d" % Squad.bribe(q.village))
	q.village.rep = -60
	T.ok(Squad.bribe(q.village) == 110, "дурная слава дороже: %d" % Squad.bribe(q.village))
	q.village.rep = -300
	T.ok(Squad.bribe(q.village) == 150, "и больше 150 не просят: %d" % Squad.bribe(q.village))
	q.village.rep = -25
	T.ok(s.can_hire(q) != "" and s.cant_buy(q) == "", "по-хорошему не идёт: %s" % s.can_hire(q))
	_bare()
	G.player.bag.gain({"id": "coin", "n": 80})
	var name: String = q.pname
	G.hud.open("talk", q)
	await T.sec(0.5)
	var hit := false
	print("    экран ", G.hud.screen, " ", G.hud.screen.find_children("*", "Button", true, false).map(func(b: Node) -> String: return (b as Button).text) if G.hud.screen else [])
	if G.hud.screen:
		for b: Node in G.hud.screen.find_children("*", "Button", true, false):
			if not hit and (b as Button).text.contains("Нанять за деньги: 75"):
				hit = true
				(b as Button).pressed.emit()
				print("    ответ: ", q.guest, q.kid, (q.brain.get_script() as Script).resource_path if q.brain else "-", " отряд ", s.mates.size(), " ", G.hud.screen._text.text if G.hud.screen and "_text" in G.hud.screen else "закрыт", " мест ", s.cant_buy(q), " есть ", G.player.bag.count("coin"))
	await T.sec(0.5)
	G.hud.close()
	T.ok(hit and s.mates.size() == 1 and s.mates[0].name == name and G.player.bag.count("coin") == 5, "нанят за деньги: %s, монет осталось %d" % [s.mates.map(func(m: Dictionary) -> String: return m.name), G.player.bag.count("coin")])


func _b() -> void:
	_empty()
	for i in 2:
		s.mates.append(_man(i, G.player.global_position + Vector3(2.0 + i, 0.3, 2)))
	await T.till(func() -> bool: return s.person(s.mates[0]) != null, 15.0)
	var m: Dictionary = s.mates[0]
	var q := s.person(m)
	q.hurt(6.0, G.player.global_position, G.player)
	T.ok(s.mates.size() == 2 and not (q.brain as Mate).leave, "первый удар простили: %s" % str(G.told.slice(-1)))
	T.ok(s.court.air() > -0.1, "и дух почти не просел: %.2f" % s.court.air())
	q.hurt(6.0, G.player.global_position, G.player)
	T.ok(s.mates.size() == 1 and (q.brain as Mate).leave, "ударил ещё раз - ушёл")
	# Под прицел влез другой: кнопка удара сразу не срабатывает.
	var p := s.person(s.mates[0])
	var acts := G.player.acts
	acts.target = p
	acts._who = 0
	T.ok(not acts._sure_of(), "только что появился под прицелом - не бьют")
	acts._who_at -= 1000
	T.ok(acts._sure_of(), "смотришь на него давно - бьют")


func _f() -> void:
	_empty()
	s.form = {}
	var c := G.folk.crew
	s.form.f = "marine"
	T.ok(c.form.get("f", "") == "marine" and is_same(c.form, s.form), "форма одна и у отряда, и у команды судна: %s" % str(c.form))
	var d := s.save()
	s.form = {}
	c.restore(c.save())
	s.restore(d)
	T.ok(c.form.get("f", "") == "marine" and s.form.get("f", "") == "marine", "и переживает запись: %s" % str(s.form))
	s.form = {}



## Всё зверьё прочь, а вокруг дома косули на таких расстояниях.
func _game(home: Vector3, far: Array) -> Array[Creature]:
	for c in G.fauna.list:
		if is_instance_valid(c):
			c.queue_free()
	G.fauna.list.clear()
	var out: Array[Creature] = []
	for i in far.size():
		var a := 0.7 + i * TAU / far.size()
		var at := home + Vector3(cos(a), 0, sin(a)) * float(far[i])
		at.y = G.world.top(at.x, at.z) + 0.4
		out.append(G.fauna.add("doe", at))
	return out


func _p() -> void:
	var home := await _flat_home()
	_empty()
	await T.put(home + Vector3(6, 0.4, 6))
	s.store = {"fiber": 60}
	for i in 24:
		s.mates.append(_man(i, home + Vector3(i % 6, 0.3, 2 + i / 6), "hunt"))
	s.depot = home
	await T.sec(2.0)
	var day := floorf(G.sky.time / 28.0) * 28.0
	var need := []
	for i in 4:
		G.sky.time = day + i * 7.0 + 1.4
		need.append(s.victual.goal())
	T.ok(need[2] > 24 * 3 * 7 and need[2] > need[1] and need[0] > 24 * 3 * 2, "держат впрок на 24 человека: весна, лето, осень, зима - %s порций" % [need])
	G.sky.time = day + 14.0 + 1.4
	s.store = {"fiber": 60, "bread": 71}
	T.ok(absf(s.victual.days() - 1.0) < 0.1 and s.note().contains("дн.") and s.note().contains("Зимой"), "на экране видно, на сколько хватит: %s" % s.note())
	# Осенью сто готовых порций на двадцать четыре рта - это полтора дня: собирают дальше.
	s.store = {"fiber": 60, "bread": 100}
	var q := s.person(s.mates[0])
	_game(home, [20.0])
	T.ok(not s._own(q).is_empty(), "сто порций в запасе - не хватит, идут ещё")
	q._steps = []
	s.store = {"fiber": 60, "bread": int(need[2]) + 5}
	T.ok(s._own(q).is_empty(), "запас полон - больше не ходят")
	# Зима: ни ягод, ни кореньев. Двое идут на охоту, и каждый за своим зверем.
	_empty()
	s.depot = home
	G.sky.time = day + 21.0 + 1.4
	G.flora.refresh_season()
	for i in 2:
		s.mates.append(_man(i, home + Vector3(i, 0.3, 2), "hunt"))
	s.store = {"fiber": 60}
	var deer := _game(home, [20.0, 22.0])
	for m: Dictionary in s.mates:
		m.job = "food"
	Engine.time_scale = 2.0
	var two := [false]
	var ok: bool = await T.till(func() -> bool:
		two[0] = two[0] or deer.all(func(c: Variant) -> bool: return is_instance_valid(c) and (c as Creature).has_meta("hunted"))
		return s.count("meat") > 0, 90.0)
	Engine.time_scale = 1.0
	T.ok(ok, "зимой добыли мяса: %s" % [s.store])
	T.ok(two[0], "двое охотников - два разных зверя")


func _k() -> void:
	var home := await _flat_home()
	_empty()
	await T.put(home + Vector3(6, 0.4, 6))
	s.depot = home
	var day := floorf(G.sky.time / 28.0) * 28.0
	G.sky.time = day + 21.0 + 1.38
	G.flora.refresh_season()
	_bare()
	for i in 4:
		s.mates.append(_man(i, home + Vector3(i, 0.3, 2), ["cook", "hunt", "wood", "build"][i]))
	var cook: Dictionary = s.mates[0]
	var hand: Dictionary = s.mates[1]
	# Приказано рубить лес, а в лагере одно сырое мясо: сперва готовит, потом возвращается к делу.
	_game(home, [])
	s.store = {"meat": 30, "log": 6, "firewood": 20}
	for m: Dictionary in s.mates:
		m.job = "log"
	var did := {}
	Engine.time_scale = 3.0
	var ok: bool = await T.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.5)
		for e: Dictionary in s.person(cook)._steps if s.person(cook) else []:
			did[e.do] = true
		return s._food() + s.feast.left() >= 4, 90.0)
	T.ok(ok and cook.job == "log", "велено рубить лес, а люди без горячего: повар сперва сготовил, %s, приказ цел" % [s.store])
	ok = await T.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.5)
		return s.person(cook) and s.person(cook)._steps.any(func(e: Dictionary) -> bool: return e.do == "chop"), 60.0)
	T.ok(ok, "накормил - вернулся рубить")
	# Еды меньше, чем на сутки, есть свободный добытчик: зовёт его, и оба идут за дичью.
	for m: Dictionary in s.mates:
		if s.person(m):
			s._free(s.person(m))
		m.fed = G.sky.time
		m.job = "own"
	cook.job = "log"
	s.store = {"log": 6, "firewood": 20, "fiber": 60, "bread": 3}
	s.feast.dish = []
	var deer := _game(home, [24.0, 26.0, 28.0])
	G.told.clear()
	var both := [false, false]
	ok = await T.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.5)
		both[0] = both[0] or hand.has("chore")
		both[1] = both[1] or [cook, hand].all(func(m: Dictionary) -> bool: return s.person(m) and s.person(m)._steps.any(func(e: Dictionary) -> bool: return e.do in ["aim", "cut"]))
		return both[1] and s.count("meat") + G.fauna.list.filter(func(c: Creature) -> bool: return c.has_meta("laid")).size() > 0, 90.0)
	print("    сказано: ", G.told, ", зверей ", deer.size(), ", запас ", s.store)
	T.ok(both[0] and Array(G.told).any(func(x: String) -> bool: return x.contains("Пойдём за дичью")), "повар позвал добытчика")
	T.ok(ok and both[1], "на охоте оба, и добыли")
	T.ok(not Array(G.told).any(func(x: String) -> bool: return x.contains("запасы кончаются")), "и никто не жалуется")
	# Добытчика нет, а повару велено стоять на месте: идёт сам, потом возвращается на пост.
	for m: Dictionary in s.mates:
		if s.person(m):
			s._free(s.person(m))
		m.erase("chore")
		m.fed = G.sky.time
	hand.trade = "mine"
	s.order(cook, "stay")
	cook.post = G.arr(home + Vector3(3, 0, 3))
	s.store = {"log": 6, "firewood": 20, "fiber": 60}
	s.feast.dish = []
	deer = _game(home, [24.0])
	var seen := []
	ok = await T.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.5)
		var does := "%s %s" % [s.person(cook).state, s.person(cook)._steps.map(func(e: Dictionary) -> String: return e.do)] if s.person(cook) else "нет тела"
		if seen.is_empty() or seen[-1] != does:
			seen.append(does)
		return s._food() + s.feast.left() > 1, 120.0)
	if not ok:
		print("    повар: ", seen.slice(-40), ", косуля ", "%s в %.0f м" % [deer[0].state, deer[0].global_position.distance_to(home)] if is_instance_valid(deer[0]) else "добыта", ", зверей ", G.fauna.list.size(), ", дней ", s.victual.days())
	T.ok(ok and cook.job == "stay", "добытчика нет: повар сам добыл и сготовил, %s, стол %d" % [s.store, s.feast.left()])
	s.store.bread = 60
	ok = await T.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.5)
		return s.person(cook) and G.flat(s.person(cook).global_position - G.vec(cook.post)).length() < 2.5, 60.0)
	T.ok(ok, "и вернулся на пост")
	Engine.time_scale = 1.0
