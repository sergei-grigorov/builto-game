extends RefCounted
## Разбой по уговору, слова Сергея 02.01: «через подъём жалования отряда подбивать их на разбой вроде пиратства или набегов на деревни».
## w - ставки: прибавил - веселее, срезал - помнят, обещанное за неделю платят; c - согласие: за 5 не идут, за 20 идёт большинство,
## земляки никогда, отказ виден до приказа; r - набег за плату до конца, доля; n - доли не дали; f - погнали силой; s - запись; u - экран;
## g - пушкари по мирному судну без уговора не бьют; a - пиратство: догнали, взяли груз, отпустили; t - то же, но судно забрали себе.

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
	var only: String = a[3] if a.size() > 3 else "wcrnfsuga"
	var land := ""
	for k: String in only:
		if not k in "gat":
			land += k
	if land != "":
		await _places()
		for k: String in land:
			print("--- ", k)
			await _fresh()
			await call("_" + k)
			Engine.time_scale = 1.0
	if land.length() < only.length():
		R._clean()
		await _at_sea(only)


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
	T.ok(p.forecast(S.mates, v, "raid").contains("за 20 - %d" % n[20]), "видно, сколько добавит прибавка")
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


func _at_sea(_only: String) -> void:
	pass
