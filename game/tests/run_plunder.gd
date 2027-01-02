extends RefCounted
## Разбой по уговору, слова Сергея 02.01: «через подъём жалования отряда подбивать их на разбой вроде пиратства или набегов на деревни».
## w - ставки: прибавил - веселее, срезал - помнят, обещанное за неделю платят; c - согласие: за 5 не идут, за 20 идёт большинство,
## земляки никогда, отказ виден до приказа; r - набег за плату до конца, доля; n - доли не дали; f - погнали силой; s - запись; u - экран;
## g - пушкари по мирному судну без уговора не бьют; a - пиратство: догнали, взяли груз, отпустили; t - то же, но судно забрали себе;
## v - упрямые не сдались: дерутся, но никого не убивают; b - то же с бродячим судном, что идёт по счёту;
## q - выстрел под нос: в воду, а не в людей; h - судно деревни в рейсе: груз у нас, рейс идёт дальше, а деревня узнаёт.

var T: Node
var S: Squad
var R: RefCounted


func run(t: Node, seed_v: int) -> void:
	T = t
	R = load("res://tests/run_raid.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.player.spared = true
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	G.fauna._t = 1e9
	S = G.folk.squad
	R.T = t
	R.S = S
	R.W = G.folk.war
	G.sky.time = 6.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "wcrnfsugatvbqh"
	var land := ""
	for k: String in only:
		if not k in "gatvbqh":
			land += k
	if land != "":
		await _places()
		for k: String in land:
			print("--- ", k)
			await _fresh()
			await call("_" + k)
			Engine.time_scale = 1.0
	if land.length() < only.length():
		if land != "":
			R._clean()
		if only.replace("h", "").length() > land.length():
			await _at_sea(only)
		if only.contains("h"):
			print("--- h")
			await _h()
			Engine.time_scale = 1.0


## Две деревни с сухой дорогой между ними.
func _places() -> void:
	for a: Dictionary in G.folk.around(G.player.global_position, 6):
		for b: Dictionary in G.folk.around(a.p, 6):
			if R.home.is_empty() and a.id != b.id and a.style in ["wood", "stone"] and not a.get("wild", false) and not b.get("wild", false) and Fate.doom(a) > 90.0 and Fate.doom(b) > 90.0:
				for q: Dictionary in [a, b]:
					Ages.hurry(q)
				if Exodus._dry(a.p, b.p):
					R.home = a
					R.prey = b
	T.ok(not R.home.is_empty(), "деревни: %s и %s" % [R.home.get("name", "-"), R.prey.get("name", "-")])
	await T.put(R.home.p + Vector3(5, 1.0, 5))
	await T.sec(5.0)


func _fresh() -> void:
	R._clean()
	S.wages.restore({})
	S.plunder.restore({})
	G.sky.time = floorf(G.sky.time) + 1.36
	await T.put(R.home.p + Vector3(5, 1.0, 5))
	await T.sec(2.0)


## Отряд из людей третьей деревни, все сытые и на ногах. Сироты: своего дома, который с кем-то дружит, у них нет.
func _men(n: int) -> void:
	await R._band(n)
	for m: Dictionary in S.mates:
		m.fed = G.sky.time
	S.wages.tick()


func _w() -> void:
	await _men(5)
	var w := S.wages
	T.ok(w.pay == 5 and w.bill() == 25, "обычная ставка: %s" % w.note())
	S.store = {"coin": 130}
	T.ok(w.lasts().contains("5 нед"), "казны надолго ли: %s" % w.lasts())
	for m: Dictionary in S.mates:
		m.stale = 0.3  # не в лучшем духе: прибавке есть что поправить
	var k0 := Regard.spirit(S)
	print("    ", Wages.set_pay(12))
	var k1 := Regard.spirit(S)
	T.ok(w.pay == 12 and w.bill() == 60 and k1 > k0 + 0.05, "прибавил - веселее: дух %.2f -> %.2f, в неделю %d" % [k0, k1, w.bill()])
	T.ok(w.lasts().contains("2 нед"), "%s" % w.lasts())
	# Оговорился: сразу взял назад - обид нет.
	print("    ", Wages.set_pay(5))
	T.ok(w.pay == 5 and w.next() == 25 and absf(Regard.spirit(S) - k0) < 0.02, "сразу взял назад - без обид: дух %.2f" % Regard.spirit(S))
	for n: int in [20, 5, 20, 5, 20]:
		Wages.set_pay(n)
	T.ok(Regard.spirit(S) < k0 + 0.5, "гонять ставку туда и обратно без толку: дух %.2f" % Regard.spirit(S))
	G.sky.time += 0.5
	var k2 := Regard.spirit(S)
	print("    ", Wages.set_pay(8))
	T.ok(Regard.spirit(S) < k2 - 0.2, "срезал - дух упал: %.2f -> %.2f" % [k2, Regard.spirit(S)])
	T.ok(S.court.reasons().any(func(x: String) -> bool: return x.contains("срезал")), "и видно отчего: %s" % str(S.court.reasons()))
	T.ok(w.next() == 100 and w.bill() == 40, "за эту неделю платить обещанное: %s" % w.note())
	w.due = G.sky.time
	w.tick()
	T.ok(S.count("coin") == 30 and w.owe == 0 and w.next() == 40, "заплатили по обещанному, дальше по новой: осталось %d" % S.count("coin"))
	# Ставка одна на всех: судовая команда получает столько же.
	T.ok(G.folk.crew.wages.pay == 8, "команде судна - та же ставка")
	# Запись и прежняя запись без ставок.
	var d: Dictionary = bytes_to_var(var_to_bytes(S.save()))
	w.restore({})
	T.ok(w.pay == 5, "прежние записи: ставка %d" % w.pay)
	w.restore(d.wages)
	T.ok(w.pay == 8 and w.cut > 0.0, "ставка пережила запись: %d" % w.pay)


func _c() -> void:
	await _men(9)
	var v: Dictionary = R.prey
	var p := S.plunder
	var n := {}
	var was := -1
	var grows := true
	for k in Wages.STEPS:
		n[k] = p.poll(S.mates, v, "raid", k).go.size()
		grows = grows and n[k] >= was
		was = n[k]
	print("    цены: ", S.mates.map(func(m: Dictionary) -> String: return "%s %s %.1f %s" % [m.name, Temper.of(m), p.price(m, v, "raid")[0], p.price(m, v, "raid")[1]]))
	T.ok(n[5] == 0, "за пять монет не идёт никто")
	T.ok(n[20] >= 6, "за двадцать идёт большинство: %d из 9" % n[20])
	T.ok(grows and n[12] > 0 and n[12] < n[20] + 1, "чем больше платят, тем больше согласных: %s" % str(n))
	var air := S.court.air()
	var got := p.poll(S.foray.asked(S.mates), v, "raid")
	print("    ", "\n    ".join(p.lines(got)))
	T.ok(p.lines(got)[0] == "На дело согласны 0 из 9" and p.lines(got).size() > 1, "отказ виден до приказа")
	T.ok(p.lines(got).any(func(x: String) -> bool: return x.contains("за пять монет под виселицу не пойду")), "и словами самих людей")
	var r := S.foray.order("raid", v, S.mates)
	T.ok(not r[0] and not S.foray.on() and S.mates.size() == 9, "за пять монет приказ не исполнили: %s" % r[1])
	T.ok(S.court.mutiny.riot.is_empty() and S.court.mutiny.ask.is_empty() and S.court.air() > air - 0.05, "и не бунтуют: дух %.2f" % S.court.air())
	print("    ", p.forecast(S.mates, v, "raid"))
	T.ok(p.forecast(S.mates, v, "raid").to_lower().contains("за 20") and p.forecast(S.mates, v, "raid").ends_with(str(n[20])), "видно, сколько добавит прибавка")
	# На родную деревню - ни за какие деньги, и у друзей родни свой счёт.
	var one: Dictionary = S.mates[0].duplicate()
	one.village = v.id
	T.ok(p.why(one, v, "raid", 1000) == "home", "земляк: %s" % p.word(one, "home"))
	var m: Dictionary = S.mates[0]
	var x := float(p.price(m, v, "raid")[0])
	m.sore = G.sky.time + 3.0
	T.ok(float(p.price(m, v, "raid")[0]) > x + 2.0, "обиженный дороже: %.1f -> %.1f" % [x, p.price(m, v, "raid")[0]])
	m.erase("sore")
	S.wages.owe = 45
	T.ok(float(p.price(m, v, "raid")[0]) >= x + 2.9, "и тот, кому должны: %.1f" % p.price(m, v, "raid")[0])
	S.wages.owe = 0
	m.raids = 2
	T.ok(float(p.price(m, v, "raid")[0]) < x, "кто уже ходил - дешевле: %.1f" % p.price(m, v, "raid")[0])
	m.erase("raids")
	m.weak = true
	T.ok(p.why(m, v, "raid", 1000) == "weak", "голодного сперва накорми")
	m.erase("weak")
	# За двадцать: пошли ровно те, кто сказал «да».
	Wages.set_pay(20)
	got = p.poll(S.foray.asked(S.mates), v, "raid")
	print("    ", "\n    ".join(p.lines(got)))
	r = S.foray.order("raid", v, S.mates)
	T.ok(r[0] and S.foray.men().size() == got.go.size(), "пошли все, кто согласился: %d, %s" % [S.foray.men().size(), r[1]])
	T.ok(S.mates.size() == 9 and S.mates.filter(func(o: Dictionary) -> bool: return not o.has("foray")).size() == got.stay.size(), "остальные при лагере")
	T.ok(S.foray.now.is_empty() or Wages.set_pay(5).contains("запомнят"), "дело начато - прибавку просто так назад не взять")


func _r() -> void:
	await _men(9)
	Wages.set_pay(20)
	var v: Dictionary = R.prey
	v.pop = 5
	v.tier = 0
	var r := S.foray.order("raid", v, S.mates)
	T.ok(r[0], "пошли: %s" % r[1])
	if not r[0]:
		return
	var n := S.foray.men().size()
	T.ok(await R._far(), "сходили и вернулись")
	T.ok(S.count("coin") > 0, "добыча в запасе: %s" % S.store)
	var p := S.plunder
	T.ok(p.owed() > 0 and p.waiting().size() <= n, "ждут долю: %d чел. по %d, всего %d" % [p.waiting().size(), int(p.share.get("n", 0)), p.owed()])
	T.ok(int(v.rep) < 20 and not G.folk.gossip.sins(v).is_empty(), "а в деревне спросят: имя %d" % int(v.rep))
	var raids := S.mates.filter(func(m: Dictionary) -> bool: return int(m.get("raids", 0)) == 1).size()
	T.ok(raids == p.waiting().size(), "за плечами у каждого одно дело: %d" % raids)
	S.store.coin = 3
	_bare()
	T.ok(p.pay_share() != "" and p.owed() > 0, "монет нет - и доли нет: %s" % p.pay_share())
	S.store.coin = 3 + p.owed()
	var air := S.court.air()
	T.ok(p.pay_share() == "" and p.owed() == 0 and S.count("coin") == 3, "раздал: осталось %d" % S.count("coin"))
	T.ok(S.court.air() > air + 0.2, "люди довольны: %.2f -> %.2f" % [air, S.court.air()])
	T.ok(S.court.share_taken() <= Court.FAIR, "раздача не считается, будто выгреб запас себе: %.2f" % S.court.share_taken())
	# И едой.
	S.store = {"bread": 200}
	p.earned({"rope": 60}, S.mates.slice(0, 3))
	var need := p.owed()
	T.ok(need > 0 and p.pay_share(true) == "" and S.count("bread") < 200, "раздал хлебом на %d монет: осталось %d" % [need, S.count("bread")])


func _bare() -> void:
	G.player.bag.take("coin", G.player.bag.count("coin"))


func _n() -> void:
	await _men(6)
	Wages.set_pay(20)
	var p := S.plunder
	var v: Dictionary = R.prey
	var m: Dictionary = S.mates[0]
	var x := float(p.price(m, v, "raid")[0])
	p.earned({"coin": 90}, S.mates.slice(0, 4))
	T.ok(p.owed() == 44, "ждут половину: %d" % p.owed())
	var air := S.court.air()
	G.sky.time += Plunder.TERM * 0.6
	p.tick()
	T.ok(p.share.said and p.owed() > 0, "напомнили")
	G.sky.time += Plunder.TERM * 0.5
	p.tick()
	m.fed = G.sky.time
	m.erase("raids")
	T.ok(p.owed() == 0 and S.court.air() < air - 0.3, "доли не дал - дух упал: %.2f -> %.2f" % [air, S.court.air()])
	T.ok(float(p.price(m, v, "raid")[0]) >= x + 3.0, "и в другой раз запросит больше: %.1f -> %.1f" % [x, p.price(m, v, "raid")[0]])


func _f() -> void:
	await _men(7)
	var v: Dictionary = R.prey
	S.mates[0].village = v.id
	var air := S.court.air()
	var r := S.foray.order("raid", v, S.mates, true)
	T.ok(r[0] and S.foray.men().size() == 6, "погнал силой: идут %d из 7, земляк остался" % S.foray.men().size())
	T.ok(S.court.air() < air - 0.5, "дух упал: %.2f -> %.2f" % [air, S.court.air()])
	T.ok(S.mates.filter(func(m: Dictionary) -> bool: return m.has("forced")).size() == 6, "каждый это запомнил")
	var m: Dictionary = S.mates[1]
	m.erase("foray")
	m.quits = G.sky.time - 0.1
	S.plunder.tick()
	T.ok(not m in S.mates and G.folk.exodus.bands.any(func(b: Dictionary) -> bool: return m in b.men), "один ушёл совсем")


func _s() -> void:
	await _men(7)
	Wages.set_pay(12)
	var v: Dictionary = R.prey
	var p := S.plunder
	S.mates[2].raids = 2
	S.mates[3].forced = G.sky.time + 9.0
	p.earned({"coin": 60}, S.mates.slice(0, 3))
	var was: Array = p.poll(S.mates, v, "raid").go.map(func(m: Dictionary) -> String: return m.name)
	p.tells.append({"t": G.sky.time + 5.0, "v": v.id, "cost": 40, "at": G.arr(v.p)})
	var owed := p.owed()
	var keep: Dictionary = bytes_to_var(var_to_bytes(S.save()))  # так пишет сама игра, см. Saver
	R._clean()
	S.wages.restore({})
	p.restore({})
	S.restore(keep)
	T.ok(S.wages.pay == 12, "ставка: %d" % S.wages.pay)
	T.ok(p.owed() == owed and owed > 0, "доля: %d" % p.owed())
	T.ok(p.tells.size() == 1, "и ограбленные ещё в пути")
	# Память о прежних делах пишется вместе с человеком.
	var now: Array = p.poll(S.mates, v, "raid").go.map(func(m: Dictionary) -> String: return m.name)
	T.ok(now == was, "согласны те же: %s" % str(now))
	# Мир записали, пока носили груз: взятое у нас, и долю за него ждут.
	p.restore({"prize": {"got": {"coin": 80}, "who": S.mates.slice(0, 4).map(Plunder._key), "v": v.id, "at": G.arr(v.p)}})
	p.tick()
	T.ok(p.waiting().size() == 4 and p.owed() == 40 and p.tells.size() == 1, "абордаж посреди записи: ждут %d" % p.owed())
	keep.erase("foray")
	keep.erase("wages")
	S.restore(keep)
	T.ok(S.wages.pay == 5 and p.share.is_empty(), "запись прежних версий открылась")


func _find(part: String) -> Button:
	return R._find(G.hud.screen, part)


## Ничего не вылезло за край и не обрезано.
func _fits(what: String) -> void:
	var box: Rect2 = (G.hud.screen as SquadScreen)._box.get_global_rect()
	var bad := []
	for c: Node in (G.hud.screen as SquadScreen)._box.find_children("*", "Control", true, false):
		var q := c as Control
		if not q.is_visible_in_tree() or not (q is Button or q is Label):
			continue
		var r := q.get_global_rect()
		if r.position.x < box.position.x - 2.0 or r.end.x > box.end.x + 2.0 or q is Button and r.size.y < 40.0:
			bad.append("%s %s" % [q.get("text"), r])
	T.ok(bad.is_empty() and box.size.x < 780.0, "%s: всё на месте, %s" % [what, bad])


func _u() -> void:
	await _men(7)
	var v: Dictionary = R.prey
	v.seen = true
	S.store = {"coin": 90, "bread": 30}
	G.hud.open("squad")
	await T.sec(0.5)
	_find(Lang.t("Люди")).pressed.emit()
	await T.sec(0.4)
	var b := _find("12")
	T.ok(b != null and _find(Lang.t("5, обычное")) != null, "ступени жалованья есть")
	_fits("жалованье")
	await T.shot("plunder_pay")
	if b:
		b.pressed.emit()
		await T.sec(0.3)
	T.ok(S.wages.pay == 12, "ставка поднята кнопкой: %d" % S.wages.pay)
	G.sky.time += 0.2
	_find(Lang.t("5, обычное")).pressed.emit()
	await T.sec(0.3)
	b = _find(Lang.t("Срезать до %d?") % 5)
	T.ok(S.wages.pay == 12 and b != null, "срезать - переспросят")
	if b:
		b.pressed.emit()
		await T.sec(0.3)
	T.ok(S.wages.pay == 5, "срезал: %d" % S.wages.pay)
	S.plunder.earned({"coin": 60}, S.mates.slice(0, 3))
	(G.hud.screen as SquadScreen)._show()
	await T.sec(0.3)
	T.ok(_find(Lang.t("Раздать монетами")) != null and _find(Lang.t("Раздать едой")) != null, "долю раздают отсюда же")
	_fits("доля")
	await T.shot("plunder_share")
	_find(Lang.t("Раздать монетами")).pressed.emit()
	await T.sec(0.3)
	T.ok(S.plunder.owed() == 0, "доля роздана")
	# Чужая деревня: кто согласен, видно до приказа.
	(G.hud.screen as SquadScreen)._page = "foray"
	(G.hud.screen as SquadScreen)._show()
	await T.sec(0.3)
	b = _find("%s, " % v.name)
	if b:
		b.pressed.emit()
		await T.sec(0.3)
	var said := G.hud.screen.find_children("*", "Label", true, false).map(func(l: Node) -> String: return (l as Label).text)
	T.ok(said.any(func(x: String) -> bool: return x.begins_with("На дело согласны 0 из 7")), "счёт согласных на странице")
	T.ok(said.any(func(x: String) -> bool: return x.contains("не пойду")), "и отказы словами людей")
	T.ok(_find(Lang.t("Погнать всех силой")) != null and _find(Lang.t("Набег") + " (0)") != null, "можно и погнать")
	_fits("согласие")
	await T.shot("plunder_ask")
	G.hud.close()


# --- море


var ship: Vehicle
var C: Squad


## Бриг с командой в открытом море, игрок на палубе.
func _at_sea(only: String) -> void:
	var P := G.player
	G.sky.time = floorf(G.sky.time) + 1.42
	G.sky.wind = 0.4
	var c := Vector3.INF
	for r in range(400, 6000, 160):
		for i in 20:
			var p := P.global_position + Vector3(cos(i * TAU / 20.0) * r, 0, sin(i * TAU / 20.0) * r)
			if c == Vector3.INF and G.world.height(p.x, p.z) < -9.0 and Seas.shore(p, 300.0) > 300.0:
				c = Vector3(p.x, 0, p.z)
	T.ok(c != Vector3.INF, "открытое море в %d м" % int(c.distance_to(P.global_position)))
	P.set_physics_process(false)
	P.global_position = c + Vector3(0, 9, 12)
	await T.sec(5.0)
	ship = Shipwright.spawn("brig", Transform3D(Basis.looking_at(Vehicle.wind_dir(), Vector3.UP), c + Vector3(0, 0.2, 0)))
	await T.sec(4.0)
	P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
	P.set_physics_process(true)
	await T.till(func() -> bool: return Seas.mine() == ship and G.folk.seas.open, 12.0)
	C = G.folk.crew
	var v: Dictionary = G.folk.around(P.global_position, 12)[-1]
	for i in 7:
		C.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон"][i], "trade": "wood", "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(P.global_position), "since": G.sky.time, "near": G.sky.time, "land": G.sky.time})
		C.mates[-1].role = C.wanted()
	C.vessel = ship
	C.store = {"bread": 80, "firewood": 20, "rope": 6}  # сыты: за едой капитан не сворачивает
	G.folk.seas._next = 1e9
	await T.till(func() -> bool: return C.mates.all(func(m: Dictionary) -> bool: return C.person(m) != null), 12.0)
	await T.sec(1.0)
	for k: String in only:
		if k in "gatvbq":
			print("--- ", k)
			await _home_to(c)
			for m: Dictionary in C.mates:
				m.fed = G.sky.time
			C.court.moods.clear()
			Engine.time_scale = 2.0
			await call("_" + k)
			Engine.time_scale = 1.0


## Каждый раз с одного места: за прошлую погоню судно могло уйти к отмели.
func _home_to(c: Vector3) -> void:
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and n != ship and (n as Vehicle).global_position.distance_to(c) < 500.0:
			(n as Vehicle).lost = true
			n.queue_free()
	var P := G.player
	C.command("stop")
	P.set_physics_process(false)
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO
	ship.global_transform = Transform3D(Basis.looking_at(Vehicle.wind_dir(), Vector3.UP), Vector3(c.x, ship.global_position.y, c.z))
	ship.reset_physics_interpolation()
	# После перестановки корпуса игрок с первого раза оказывается на палубе не всегда: ставим, пока не встанет.
	await T.get_tree().physics_frame
	await T.get_tree().physics_frame
	for i in 3:
		P.velocity = Vector3.ZERO
		P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
		P.set_physics_process(true)
		await T.sec(3.0)
		if P.deck == ship:
			return
		print("      игрок не на палубе: %s, в осях судна %s" % [P.deck, (ship.global_transform.affine_inverse() * P.global_position).snappedf(0.1)])


## Торговец рядом: far метров сбоку и впереди.
func _trader(far: float) -> Skipper:
	var S_: Seas = G.folk.seas
	for o in S_.ships:
		if is_instance_valid(o):
			o.gone = true
			if is_instance_valid(o.v) and o.v.folk == "sea":
				o.v.lost = true
				o.v.queue_free()
	S_.ships.clear()
	S_.meet(ship, "trader")
	await T.till(func() -> bool: return not S_.ships.is_empty(), 60.0)
	var k: Skipper = S_.ships[0]
	k.v.global_transform = Transform3D(ship.global_basis, ship.global_position - ship.global_basis.z * far + ship.global_basis.x * 25.0)
	k.v.reset_physics_interpolation()
	k._way = (-ship.global_basis.z * Vector3(1, 0, 1)).normalized()
	await T.sec(1.5)
	return k


func _g() -> void:
	Wages.set_pay(5)
	var k: Skipper = await _trader(60.0)
	var to := {"at": k.v.global_position, "foe": k.v, "far": 60.0, "sky": false}
	T.ok(C.plunder.hush(to).contains("стрелять не станем"), "пушкари: %s" % C.plunder.hush(to))
	var b: Mate = C.person(C.mates[0]).brain
	T.ok(b.fire_all(to) == 0 and b.last.has("no"), "приказ «Огонь!» по мирному не исполнили")
	T.ok(C.plunder.hush({"at": Vector3.ZERO, "foe": null}) == "", "а в воду и по врагу - пожалуйста")
	k.kind = "pirate"
	T.ok(C.plunder.hush(to) == "", "по пиратам бьют и за пять")
	k.kind = "trader"
	Wages.set_pay(20)
	T.ok(C.plunder.hush(to) == "", "за двадцать и по торговцу")
	G.hud.open("squad")
	await T.sec(0.4)
	var u := G.hud.screen as SquadScreen
	PlunderPage.open(k.v)
	await T.sec(0.4)
	u = G.hud.screen as SquadScreen
	var said := u.find_children("*", "Label", true, false).map(func(l: Node) -> String: return (l as Label).text)
	T.ok(said.any(func(x: String) -> bool: return x.begins_with("На дело согласны")) and _find(Lang.t("В погоню!")) != null, "страница пиратства: счёт согласных и приказ")
	_fits("пиратство")
	await T.shot("plunder_sea")
	G.hud.close()


## Проследить за делом до конца погони и абордажа. Печатает ход, возвращает, где остановилось.
func _watch(limit: float, until: Array) -> Dictionary:
	var p := C.plunder.prize
	var seen := {"steps": [], "over": 0, "jump": 0.0, "fight": false, "fast": 0.0}
	var was := {}
	var t0 := Time.get_ticks_msec()
	var said := -1
	G.told.clear()
	while p.on() and not p.step in until and Time.get_ticks_msec() - t0 < limit * 1000.0:
		await T.sec(0.1)
		if not p.on():
			break
		seen.fight = seen.fight or p.fight
		if seen.steps.is_empty() or seen.steps[-1] != p.step:
			seen.steps.append(p.step)
			if DisplayServer.get_name() != "headless":
				await T.sec(3.0)
				if not p.on():
					break
				var d := p.mark.v.global_position + Vector3(0, 1.0, 0) - G.player.eye()
				G.player.yaw = atan2(-d.x, -d.z)
				G.player.pitch = -0.18
				await T.sec(0.4)
				await T.shot("plunder_" + p.step if p.on() else "plunder_end")
		var over := 0
		for m: Dictionary in C.mates:
			var q := C.person(m)
			if q == null:
				continue
			if p.crew.has(Plunder._key(m)) and (p.crew[Plunder._key(m)].d as Skipper.Deckhand).ship == p.mark.v:
				over += 1
			if was.has(m.name):
				seen.jump = maxf(seen.jump, q.global_position.distance_to(was[m.name]))
			was[m.name] = q.global_position
		seen.over = maxi(seen.over, over)
		if not p.step in ["chase", "back"]:
			_ropes(p, seen)
		var sec := int((Time.get_ticks_msec() - t0) / 10000.0)
		if sec != said:
			said = sec
			while G.told.size() > seen.get("told", 0):
				if not G.told[seen.get("told", 0)].contains("галсами"):
					print("        > ", G.told[seen.get("told", 0)])
				seen.told = int(seen.get("told", 0)) + 1
			print("      %d с: %s, просвет %.0f м, наш ход %.1f, их %.1f, страх %.2f, у них %d, добыча %s, клад %s" % [sec * 10, p.step, p.gap(), ship.linear_velocity.length(), p.mark.v.linear_velocity.length(), p._fear, over, p.got, p.mark.wares()])
	seen.end = p.step
	return seen


## Раз в секунду, пока тянут канаты: где чужое судно в наших осях, как стоит, ход обоих вдоль и поперёк нашего борта, паруса и газ.
func _ropes(p: Prize, seen: Dictionary) -> void:
	var o := p.mark.v
	var b := ship.global_basis
	var sec := int(p._t)
	var along := func(v: Vector3) -> String: return "%.2f/%.2f" % [v.dot(-b.z), v.dot(b.x)]
	var up := func(v: Vehicle) -> float: return v.rig.spars.reduce(func(k: float, q: Build.Piece) -> float: return maxf(k, float(q.data.get("up", 0.0)) if q.data.has("sail") else 0.0), 0.0)
	var mine := ship.linear_velocity
	var his := o.linear_velocity
	if p.step != "hook" or p._t > 4.0:  # в первые секунды ещё гасят ход погони
		seen.fast = maxf(seen.fast, maxf(G.flat(mine).length(), G.flat(his).length()))
	if sec == int(seen.get("sec", -1)) or p.step != "hook":
		return
	seen.sec = sec
	var at := ship.global_transform.affine_inverse() * o.global_position
	var touch := PackedStringArray()
	for q in o.get_colliding_bodies():
		touch.append("наше" if q == ship else str(q.name))
	print("        канат %2d с: просвет %.1f, у нас x %.1f z %.1f, наискось %.0f°, ход наш %s, их %s, тяга %s, паруса %.1f/%.1f, газ %.1f/%.1f, касается %s" % [sec, p.gap(), at.x, at.z, rad_to_deg(wrapf(o.global_rotation.y - ship.global_rotation.y, -PI, PI)), along.call(mine), along.call(his), along.call(o._to), up.call(ship), up.call(o), ship.throttle, o.throttle, touch])


func _a() -> void:
	Wages.set_pay(5)
	var k: Skipper = await _trader(110.0)
	var p := C.plunder.prize
	var m: Prize.Mark = Prize.marks(ship.global_position, ship)[0]
	T.ok(m.v == k.v and not m.town.is_empty(), "видно, кого взять: %s, спросят в деревне %s" % [m.name(), m.town.get("name", "-")])
	var r := p.order(m)
	T.ok(not r[0] and not p.on() and r[1].contains("На дело согласны 0 из 7"), "за пять монет: %s" % r[1])
	Wages.set_pay(20)
	r = p.order(m)
	T.ok(r[0] and p.step == "chase", "за двадцать: %s" % r[1])
	if not r[0]:
		print("    ", C.plunder.lines(C.plunder.poll(p.asked(), m.town, "sea"), 9))
		return
	var coins := C.count("coin")
	var purse := int(k.village.coins)
	var wares := k.wares.duplicate()
	var hold := Hold.count(ship, "rope") + C.count("rope")
	var men := k.men.duplicate()
	var rep := int(m.town.rep)
	var see: Dictionary = await _watch(260.0, ["choose"])
	T.ok(see.end == "choose", "догнали, сцепились, вынесли груз: %s" % [see.steps])
	T.ok(see.fast < 2.0, "сцепленные друг друга не разгоняют: самый быстрый ход %.1f м/с" % see.fast)
	T.ok(see.over >= 2, "через борт перелезли: %d" % see.over)
	T.ok(see.jump < 2.5, "никто не прыгает: за десятую долю секунды %.2f м" % see.jump)
	T.ok(C.count("coin") == coins + purse and purse > 0, "касса у нас: %d" % purse)
	T.ok(Hold.count(ship, "rope") + C.count("rope") == hold + int(wares.rope) and k.wares.is_empty(), "груз в нашем трюме: %s" % p.got)
	T.ok(men.all(func(q: Variant) -> bool: return is_instance_valid(q) and not q.dead and q.hp > 25.0), "их люди целы")
	p.decide(false)
	await T.till(func() -> bool: return not p.on(), 60.0)
	T.ok(not p.on() and is_instance_valid(k) and not k.held and k.robbed, "судно отпустили")
	T.ok(men.all(func(q: Variant) -> bool: return is_instance_valid(q) and (q.brain is Skipper.Deckhand)), "их люди снова при деле")
	await T.sec(3.0)
	T.ok(C.mates.all(func(o: Dictionary) -> bool: return C.person(o) != null and (C.person(o).brain as Mate).ship == ship and C.person(o).global_position.distance_to(ship.global_position) < ship._len), "наши все на своём судне")
	var at := k.v.global_position
	await T.sec(12.0)
	T.ok(k.v.global_position.distance_to(at) > 8.0, "торговец пошёл дальше: %.0f м" % k.v.global_position.distance_to(at))
	T.ok(C.plunder.owed() > 0, "команда ждёт долю: %d" % C.plunder.owed())
	C.add("coin", 300)
	T.ok(C.plunder.pay_share() == "", "и получила")
	T.ok(C.plunder.tells.size() == 1 and int(m.town.rep) == rep, "пока ограбленные в пути, на берегу не знают")
	C.plunder.tells[0].t = G.sky.time - 0.01
	C.plunder.tick()
	T.ok(int(m.town.rep) < rep and not G.folk.gossip.sins(m.town).is_empty(), "дошли и рассказали: имя %d -> %d" % [rep, int(m.town.rep)])
	T.ok(Prize.marks(ship.global_position, ship).is_empty(), "второй раз одного и того же не грабят")


func _t() -> void:
	Wages.set_pay(20)
	var k: Skipper = await _trader(70.0)
	var p := C.plunder.prize
	var m: Prize.Mark = Prize.marks(ship.global_position, ship)[0]
	var r := p.order(m, true)
	T.ok(r[0], "в погоню: %s" % r[1])
	p._fear = 0.9
	var v := k.v
	var men := k.men.duplicate()
	var see: Dictionary = await _watch(260.0, ["choose"])
	T.ok(see.end == "choose", "взяли: %s" % [see.steps])
	p.decide(true)
	await T.till(func() -> bool: return not p.on(), 60.0)
	T.ok(is_instance_valid(v) and not v.lost and v.folk == "" and Breaker.marked(v, "prize"), "судно теперь наше")
	await T.sec(15.0)
	var boat: Array = G.folk.get_children().filter(func(n: Node) -> bool: return n is Prize.Jolly)
	T.ok(boat.size() == 1 and men.all(func(q: Variant) -> bool: return not is_instance_valid(q) or q.brain is Prize.Oar and q.global_position.distance_to(boat[0].global_position) < 3.0), "их люди в шлюпке: %d" % (boat[0].men.size() if not boat.is_empty() else -1))
	await T.sec(30.0)
	if not boat.is_empty() and is_instance_valid(boat[0]):
		print("      шлюпка: до судна %.1f м, ход %.1f, сели %s" % [boat[0].global_position.distance_to(v.global_position), boat[0]._sp, boat[0].men.map(func(q: Person) -> bool: return q.boarding == null)])
	T.ok(is_instance_valid(boat[0]) and boat[0].global_position.distance_to(v.global_position) > v._wide * 0.5 + 4.0 if not boat.is_empty() else false, "и отгребают прочь")
	T.ok(G.folk.fleet.free_ships().has(v), "на судно можно ставить людей")
	T.ok(float(C.plunder.tells[-1].cost) > Hole.worth(v) - 1.0, "спросят и за судно: %d" % int(C.plunder.tells[-1].cost))


## Пушки: ядро ложится в воду под носом, и до драки не доходит.
func _q() -> void:
	Wages.set_pay(20)
	var was := ship
	var at := ship.global_transform
	G.player.set_physics_process(false)
	ship.lost = true
	ship.queue_free()
	ship = Whole.spawn(Kinds.order("brig"), at)
	ship.folk = ""
	await T.sec(4.0)
	for m: Dictionary in C.mates:
		var o := C.person(m)
		if o:
			(o.brain as Mate).post = {}
	C.vessel = ship
	G.player.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
	G.player.set_physics_process(true)
	await T.till(func() -> bool: return G.player.deck == ship, 10.0)
	var guns := ship.battery.guns.size()
	for g: Build.Piece in ship.battery.guns:
		g.data.load = true
	if not C.mates.any(func(m: Dictionary) -> bool: return m.role == "gun"):
		C.mates[5].role = "gun"
	ship.battery.order("open")
	await T.sec(12.0)
	var k: Skipper = await _trader(5.0)
	k.v.global_transform = Transform3D(ship.global_basis, ship.global_position + ship.global_basis.x * 62.0)
	k.v.reset_physics_interpolation()
	var p := C.plunder.prize
	T.ok(guns > 0 and p.order(Prize.marks(ship.global_position, ship)[0], true)[0], "в погоню, пушек %d" % guns)
	p._gun = 0.5
	G.told.clear()
	var hull := Hole._survey(k.v).size()
	var fear := p._fear
	await T.till(func() -> bool: return not p.on() or G.told.has("Выстрел под нос: пусть ложатся в дрейф"), 30.0)
	T.ok(G.told.has("Выстрел под нос: пусть ложатся в дрейф") and p._fear > fear + 0.2, "выстрел дали, страха прибыло: %.2f -> %.2f" % [fear, p._fear])
	await T.sec(4.0)
	T.ok(is_instance_valid(k) and is_instance_valid(k.v) and Hole._survey(k.v).size() == hull and k.men.all(func(o: Variant) -> bool: return is_instance_valid(o) and not o.dead), "ядро легло в воду, а не в борт")
	p.recall()
	T.ok(not p.on() and not k.held, "погоню отставили")
	T.ok(was == null or not is_instance_valid(was) or was.lost, "прежний корпус убран")


## Бродячее судно: корпус ведут по счёту, без физики. На абордаже он живёт по общим законам, а отпустили - снова идёт сам.
func _b() -> void:
	Wages.set_pay(20)
	var k: Skipper = await _trader(60.0)
	var D := G.folk.dockside
	await T.till(func() -> bool: return k.lane.has("way"), 20.0)
	if not k.lane.has("way"):
		print("      порта поблизости нет, проверять не на чем")
		return
	var v := k.v
	for t: Dictionary in G.folk.harbor.trips.duplicate():
		if t.get("tramp", false):
			G.folk.harbor.trips.erase(t)
	T.ok(D.adopt(k), "торговец стал рейсом-бродягой")
	k._men_off()
	k.gone = true
	var tr: Dictionary = G.folk.harbor.trips[-1]
	await T.till(func() -> bool: return G.folk.harbor._men.has(tr.id) and G.folk.harbor._hands_on(tr) > 1, 20.0)
	var p := C.plunder.prize
	var list := Prize.marks(ship.global_position, ship).filter(func(o: Prize.Mark) -> bool: return o.v == v)
	T.ok(list.size() == 1 and v.has_meta("tramp"), "видно: %s, людей %d" % [list[0].name() if not list.is_empty() else "-", G.folk.harbor._hands_on(tr)])
	if list.is_empty():
		return
	T.ok(p.order(list[0], true)[0], "в погоню")
	p._fear = 0.9
	var see: Dictionary = await _watch(240.0, ["choose"])
	T.ok(see.end == "choose" and int(p.got.get("cloth", 0)) == 8, "взяли: %s, %s" % [see.steps, p.got])
	p.decide(false)
	await T.till(func() -> bool: return not p.on(), 40.0)
	T.ok(v.has_meta("tramp") and v.freeze and not v.has_meta("grab") and tr in G.folk.harbor.trips, "отпустили: снова бродяга")
	var at := v.global_position
	await T.sec(25.0)
	T.ok(v.global_position.distance_to(at) > 8.0 and G.folk.harbor._hands_on(tr) > 1, "и пошёл дальше: %.0f м" % v.global_position.distance_to(at))


## Упрямые: сдаваться не стали, дерутся, пока не побиты.
func _v() -> void:
	Wages.set_pay(20)
	var k: Skipper = await _trader(40.0)
	var p := C.plunder.prize
	var m: Prize.Mark = Prize.marks(ship.global_position, ship)[0]
	var r := p.order(m, true)
	T.ok(r[0], "в погоню: %s" % r[1])
	p._fear = -99.0
	var men := k.men.duplicate()
	var see: Dictionary = await _watch(240.0, ["choose", "back"])
	T.ok(see.fight, "дрались: %s" % [see.steps])
	T.ok(p.step == "choose" and not p.fight, "сдались: %s" % p.note())
	T.ok(men.all(func(q: Variant) -> bool: return is_instance_valid(q) and not q.dead), "убитых нет")
	p.recall()
	await T.till(func() -> bool: return not p.on(), 60.0)
	T.ok(not p.on(), "отозвали - вернулись")


## Судно деревни в рейсе к соседям.
func _h() -> void:
	var H: RefCounted = load("res://tests/run_harbor.gd").new()
	var F := G.folk
	var P := G.player
	var v: Dictionary = {}
	var w: Dictionary = {}
	var out := Vector3.INF
	for q in F.around(P.global_position, 14):
		if q.style != "tent" and F._shore(q) and Harbor.water(q, 14.0) > 1.9 and not F._yard(q).is_empty():
			for o in F.around(q.p, 4) if v.is_empty() else []:
				if o.id == q.id or not F._shore(o) or not v.is_empty():
					continue
				# На дороге между ними есть глубокое место в стороне от берегов: там и встретимся.
				for p: Vector3 in Harbor.fairway(Harbor.dock(q, 5.0), Harbor.dock(o, 5.0), 0.7):
					if out == Vector3.INF and Seas.shore(p, 60.0) > 60.0 and range(8).all(func(i: int) -> bool: return Seaway.depth(p + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * 50.0) > 3.6):
						out = p
						v = q
						w = o
	T.ok(not v.is_empty(), "соседи по воде: %s и %s" % [v.get("name", "-"), w.get("name", "-")])
	if v.is_empty():
		return
	Ages.hurry(v)
	Ages.hurry(w)
	P.set_physics_process(true)
	G.sky.time = floorf(G.sky.time) + 1.36
	await T.put(v.p + Vector3(8, 1.0, 8))
	await T.sec(5.0)
	v.rep = 20
	v.coins = 90
	var prey: Vehicle = H._moor(v, "cutter", 3)
	await T.sec(3.0)
	F.harbor.trips.clear()
	T.ok(F.harbor.set_out(v, w, prey), "тендер вышел в рейс")
	var tr: Dictionary = F.harbor.trips[-1]
	F.freight._clock(F.freight.of_trip(tr), 9.0)
	await H._near(T, prey)
	await T.sec(2.0)
	if (tr.get("load", {}) as Dictionary).is_empty():
		tr.load = {"rope": 6, "cloth": 4}
		F.harbor._cargo(prey, tr.load)
	var side := prey.global_basis.x
	if Seaway.depth(prey.global_position + side * 25.0) < Seaway.depth(prey.global_position - side * 25.0):
		side = -side
	P.set_physics_process(false)
	ship = Shipwright.spawn("cutter", Transform3D(prey.global_basis, prey.global_position + side * 30.0))
	ship.folk = ""
	await T.sec(4.0)
	P.global_position = ship.global_transform * Mate.on_deck(ship, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0)
	P.set_physics_process(true)
	C = F.crew
	C.mates.clear()
	C.plunder.restore({})
	var far: Dictionary = F.around(P.global_position, 12)[-1]
	for i in 7:
		C.mates.append({"village": far.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон"][i], "trade": "wood", "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(P.global_position), "since": G.sky.time, "near": G.sky.time, "land": G.sky.time})
		C.mates[-1].role = C.wanted()
	C.vessel = ship
	C.ashore = false
	C.store = {"bread": 80, "firewood": 20}
	await T.till(func() -> bool: return C.mates.all(func(m: Dictionary) -> bool: return C.person(m) != null), 12.0)
	Wages.set_pay(20)
	var list := Prize.marks(ship.global_position, ship).filter(func(o: Prize.Mark) -> bool: return o.v == prey)
	T.ok(list.size() == 1, "судно деревни %s видно: %s, рейс %s" % [v.name, list[0].name() if not list.is_empty() else "-", tr.leg])
	if list.is_empty():
		return
	var p := C.plunder.prize
	await T.till(func() -> bool: return P.deck == ship, 10.0)
	var r := p.order(list[0], true)
	T.ok(false if r[0] else r[1].contains("причала"), "у причала не берут: %s, рейс %s" % [r[1], tr.leg])
	tr.t = -1.0
	await T.till(func() -> bool: return tr.leg == "out", 40.0)
	# Посреди дороги, подальше от обеих деревень; мы - следом.
	while tr.way.size() > 1 and G.flat(G.vec(tr.way[0])).distance_to(G.flat(out)) > 30.0:
		tr.way.pop_front()
	T.ok(tr.leg == "out" and Seaway.depth(out) > 3.0, "вышло в море: глубина %.1f, до деревни %.0f м" % [Seaway.depth(out), G.flat(out).distance_to(G.flat(v.p))])
	P.set_physics_process(false)
	var ahead := ((G.vec(tr.way[1]) if tr.way.size() > 1 else out + Vector3(10, 0, 0)) - out) * Vector3(1, 0, 1)
	var b := Basis.looking_at(ahead.normalized(), Vector3.UP)
	prey.global_transform = Transform3D(b, Vector3(out.x, prey.global_position.y, out.z))
	ship.global_transform = Transform3D(b, prey.global_position - ahead.normalized() * 45.0 + b.x * 12.0)
	for o: Vehicle in [prey, ship]:
		o.linear_velocity = Vector3.ZERO
		o.reset_physics_interpolation()
	P.global_position = ship.global_transform * Vector3(0, 6, 0)
	await T.sec(4.0)  # земля и тела вокруг нового места ещё грузятся
	P.velocity = Vector3.ZERO
	P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0))
	P.set_physics_process(true)
	await T.till(func() -> bool: return P.deck == ship, 10.0)
	print("      на палубе %s, наши %d, их %d, до них %.0f м" % [P.deck == ship, C.mates.filter(func(m: Dictionary) -> bool: return C.person(m) != null).size(), list[0].men().size(), prey.global_position.distance_to(ship.global_position)])
	r = p.order(list[0], true)
	T.ok(r[0], "в море: %s" % r[1])
	if not r[0]:
		return
	p._fear = 0.8
	var had: Dictionary = tr.load.duplicate()
	var coins := int(v.coins)
	Engine.time_scale = 2.0
	var see: Dictionary = await _watch(240.0, ["choose"])
	T.ok(see.end == "choose", "взяли: %s" % [see.steps])
	T.ok((tr.load as Dictionary).is_empty() and had.keys().all(func(id: String) -> bool: return int(p.got.get(id, 0)) >= int(had[id])), "груз у нас: вёз %s, взяли %s" % [had, p.got])
	T.ok(int(v.coins) < coins, "касса судна - деревенские деньги: %d -> %d" % [coins, int(v.coins)])
	p.decide(false)
	await T.till(func() -> bool: return not p.on(), 40.0)
	T.ok(tr in F.harbor.trips and not prey.has_meta("grab") and Seize.crew(prey).size() > 0, "команда снова на местах: %d" % Seize.crew(prey).size())
	var at := prey.global_position
	await T.sec(25.0)
	T.ok(prey.global_position.distance_to(at) > 4.0, "рейс идёт дальше: %.0f м, %s" % [prey.global_position.distance_to(at), tr.leg])
	C.plunder.tells[0].t = G.sky.time - 0.01
	C.plunder.tick()
	T.ok(int(v.rep) < 20 and not F.gossip.sins(v).is_empty(), "деревня узнала: имя %d" % int(v.rep))
	T.ok(C.mates.size() == 7, "свои при этом не разбежались: %d" % C.mates.size())
