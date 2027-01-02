extends RefCounted
## Очередь дел отряда. Буквы: a - приказ поверх приказа: к прежнему возвращаются сами, b - порядок поменяли - люди перешли, c - «за мной» и
## «за работу», d - постройка судна разложена на части, часть передвинули и пропустили, e - повар при нехватке еды уходит кормить,
## f - отмена, g - разных людей на разные дела, дело кончилось - свободны, h - этих на один этап верфи, тех на другой, i - в помощь,
## p - дела идут разом, s - запись и старая запись без очереди, u - страница «Дела» строится и влезает.

var T: Node
var s: Squad
var home := Vector3.INF


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.player.spared = true
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.36
	await t.till(func() -> bool: return G.player._landing == 0.0, 20.0)
	s = G.folk.squad
	home = await load("res://tests/run_yard.gd").new()._flat(t)
	await t.put(home + Vector3(6, 0.4, 6))
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "abcefgpisudh"
	for k: String in only:
		_clean()
		G.sky.time = floorf(G.sky.time) + 0.36
		match k:
			"a":
				await _again()
			"b":
				await _order()
			"c":
				await _follow()
			"d":
				await _ship()
			"e":
				await _cook()
			"f":
				await _cancel()
			"g":
				await _send()
			"h":
				await _stages()
			"i":
				await _aide()
			"p":
				await _both()
			"s":
				await _saved()
			"u":
				await _screen()
			"w":
				await _asking()
	Engine.time_scale = 1.0


func _man(i: int, trade := "wood") -> Dictionary:
	var from: Dictionary = G.folk.around(G.player.global_position, 14)[0]
	var at := home + Vector3(2 + i % 3, 0.3, 2 + i / 3)
	return {"village": from.id, "index": 470 + i, "name": ["Егор", "Лука", "Марья", "Матвей", "Илья", "Глеб", "Савва"][i % 7], "trade": trade, "role": "", "job": "stay", "work": "farmer", "fed": G.sky.time, "use": G.sky.time + 9.0, "tired": 0.0, "since": G.sky.time, "near": G.sky.time, "at": G.arr(at), "post": G.arr(at)}


## Отряд заново: люди, сытые и при сырье. Стоят без дела, но не по приказу.
func _crew(n: int, store := {}) -> void:
	for i in n:
		s.mates.append(_man(i))
	s.depot = home
	s.store = {"bread": 300}
	s.store.merge(store)
	await T.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), 20.0)


func _clean() -> void:
	Engine.time_scale = 1.0
	G.hud.close()
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			s._free(q)
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.only = []
	s.goal = {}
	s.plot = {}
	s.scaf = {}
	s.site = {}
	s.deals = []
	s.yard.line.clear()
	s.camp = {}
	s.store = {}
	s.agenda = Agenda.new(s)
	G.told.clear()


func _jobs() -> Array:
	return s.mates.map(func(m: Dictionary) -> String: return str(m.job))


func _titles() -> Array:
	return s.agenda.list.map(func(e: Dictionary) -> String: return s.agenda.title(e))


## Сколько человек на этом деле.
func _at(e: Dictionary) -> int:
	return s.agenda.men(e).size()


func _busy(m: Dictionary) -> bool:
	return s.person(m) != null and not s.person(m)._steps.is_empty()


func _make(id: String, n: int) -> Dictionary:
	s.prepare({"id": id, "n": n}, s.depot)
	return s.agenda.list[s.agenda._top()]


func _heard(text: String) -> bool:
	return Array(G.told).any(func(x: String) -> bool: return x.contains(text))


# --- приказы


func _again() -> void:
	await _crew(4, {"log": 120})
	var sticks := _make("stick", 1200)
	Engine.time_scale = 3.0
	await T.sec(6.0)
	T.ok(_at(sticks) == 4, "велено заготовить палок: все за делом, %s" % [_jobs()])
	var planks := _make("plank", 30)
	T.ok(s.agenda.list.size() == 2 and is_same(s.agenda.list[0], planks) and is_same(s.goal, planks.goal), "новый приказ первый, прежний цел: %s" % [_titles()])
	await T.sec(3.0)
	T.ok(_at(planks) >= 2 and s.mates.any(func(m: Dictionary) -> bool: return s.agenda.men(planks).has(m) and _busy(m)), "и за него взялись сразу: досками заняты %d" % _at(planks))
	var ok: bool = await T.till(func() -> bool: return not planks in s.agenda.list, 90.0)
	T.ok(ok and s.count("plank") >= 30, "доски готовы: %s" % s.note())
	var had := s.count("stick")
	ok = await T.till(func() -> bool: return _at(sticks) == 4 and s.count("stick") > had, 30.0)
	T.ok(ok and is_same(s.goal, sticks.goal), "к палкам вернулись сами: было %d, стало %d, %s" % [had, s.count("stick"), _jobs()])
	T.ok(_heard("возвращаемся к делу"), "и сказали об этом")
	# То же самое, но другое число - не второе дело, а поправка.
	var less := s.count("stick") + 60
	_make("stick", less)
	T.ok(s.agenda.list.size() == 1 and int(s.goal.n) == less, "велели палок поменьше: дело одно, %s" % [_titles()])
	ok = await T.till(func() -> bool: return s.agenda.list.is_empty(), 120.0)
	T.ok(ok and s.count("stick") >= less and s.mates.all(func(m: Dictionary) -> bool: return m.job == "stay"), "всё сделано: очередь пуста, люди ждут, %s" % [_jobs()])


func _order() -> void:
	await _crew(4, {"log": 80})
	var sticks := _make("stick", 600)
	var clubs := _make("firewood", 400)
	var a := s.agenda
	Engine.time_scale = 2.0
	await T.sec(6.0)
	T.ok(_at(clubs) == 4, "сперва дрова: %d из 4" % _at(clubs))
	a.first(sticks)
	var ok: bool = await T.till(func() -> bool: return _at(sticks) == 4 and s.mates.any(_busy), 12.0)
	T.ok(ok and is_same(a.list[0], sticks), "палки подняли первыми - все перешли: %s" % [_titles()])
	a.shift(sticks, 1)
	ok = await T.till(func() -> bool: return _at(clubs) == 4, 25.0)
	T.ok(ok and is_same(a.list[0], clubs), "опустили ниже - доделали начатое и снова за дрова: %d" % _at(clubs))
	a.shift(clubs, -1)
	T.ok(is_same(a.list[0], clubs) and a.list.size() == 2, "выше первого места не поднять")


func _follow() -> void:
	await _crew(3, {"log": 60})
	var sticks := _make("stick", 600)
	Engine.time_scale = 2.0
	await T.sec(5.0)
	s.order({}, "follow", true)
	await T.sec(8.0)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job == "follow") and sticks in s.agenda.list, "«за мной»: идут, а дело ждёт в очереди, %s" % [_jobs()])
	T.ok(s.agenda.why(sticks).contains("За работу"), "и видно чего ждёт: %s" % s.agenda.why(sticks))
	var n := s.agenda.resume(s.mates)
	var had := s.count("stick")
	var ok: bool = await T.till(func() -> bool: return s.count("stick") > had, 30.0)
	T.ok(n == 3 and ok and _at(sticks) == 3, "«за работу»: все трое снова при деле, %s" % [_jobs()])
	# Одного позвали - остальные работают.
	s.order(s.mates[0], "stay")
	await T.sec(6.0)
	T.ok(s.mates[0].job == "stay" and _at(sticks) == 2, "велено ждать одному: он стоит, двое работают, %s" % [_jobs()])


func _cook() -> void:
	await _crew(3, {"log": 60, "firewood": 30})
	var cook: Dictionary = s.mates[0]
	cook.trade = "cook"
	s.store.erase("bread")
	s.store.meat = 24
	for m: Dictionary in s.mates:
		m.fed = G.sky.time - 0.3
	_make("plank", 300)
	Engine.time_scale = 3.0
	var did := {}
	var ok: bool = await T.till(func() -> bool:
		for e: Dictionary in s.person(cook)._steps if s.person(cook) else []:
			did[e.do] = true
		return s._food() + s.feast.left() >= 3, 90.0)
	T.ok(ok, "велено пилить доски, а есть нечего: повар ушёл к котлу, %s" % [did.keys()])
	s.store.meat = 0
	s.store.bread = 200
	var had := s.count("plank")
	ok = await T.till(func() -> bool: return cook.job == "make" and _busy(cook) and s.count("plank") > had, 60.0)
	T.ok(ok, "накормил - снова при общем деле: %s" % cook.job)


func _cancel() -> void:
	await _crew(3, {"log": 40})
	var a := s.agenda
	var sticks := _make("stick", 600)
	var planks := _make("plank", 600)
	Engine.time_scale = 2.0
	await T.sec(5.0)
	a.cancel(planks)
	T.ok(not planks in a.list and is_same(s.goal, sticks.goal), "доски отменили: %s" % [_titles()])
	var logs := func() -> int: return s.count("log") + s.count("stick") / 12 + s.count("plank") / 6 + int(s.in_hand().get("log", 0))
	T.ok(int(logs.call()) >= 39, "и материал цел: %d брёвен" % int(logs.call()))
	var ok: bool = await T.till(func() -> bool: return _at(sticks) == 3, 20.0)
	T.ok(ok, "все взялись за следующее: %s" % [_jobs()])
	a.hold(sticks, true)
	await T.sec(5.0)
	T.ok(_at(sticks) == 0 and sticks in a.list and a.why(sticks) == "отложено", "отложенное лежит в списке, и никто его не делает: %s" % [_jobs()])
	a.hold(sticks, false)
	ok = await T.till(func() -> bool: return _at(sticks) == 3, 20.0)
	T.ok(ok, "вернули - делают")
	# Плот: отмена возвращает и брёвна, что уже легли.
	a.cancel(sticks)
	s.plot = {"at": home + Vector3(9, 0, 0), "dry": home + Vector3(7, 0, 0), "gun": false, "logs": [{"id": "log", "n": 1}, {"id": "log", "n": 1}], "tie": 0, "armed": false, "yaw": 0.0}
	a.sync()
	var was := s.count("log")
	a.cancel(a.of("raft"))
	T.ok(s.plot.is_empty() and a.list.is_empty() and s.count("log") == was + 2, "плот отменили: брёвна в запасе, %d и %d" % [was, s.count("log")])


# --- кто на чём


func _send() -> void:
	await _crew(5, {"log": 90})
	var a := s.agenda
	var sticks := _make("stick", 700)
	var planks := _make("plank", 500)
	var wood := _make("firewood", 36)
	var M := s.mates
	a.pin(M[0], sticks)
	a.pin(M[1], sticks)
	a.pin(M[2], wood)
	Engine.time_scale = 2.0
	var ok: bool = await T.till(func() -> bool: return M[0] in a.men(sticks) and M[1] in a.men(sticks) and M[2] in a.men(wood) and M.all(_busy), 20.0)
	T.ok(ok, "двое на палках, один на дровах, прочих раздал отряд: %s" % [a.list.map(func(e: Dictionary) -> String: return "%s - %s" % [a.title(e), Agenda.names(a.men(e))])])
	a.first(planks)
	await T.sec(12.0)
	T.ok(M[0] in a.men(sticks) and M[1] in a.men(sticks) and (M[2] in a.men(wood) or not wood in a.list), "порядок поменяли, а закреплённых не тронули")
	a.first(wood)
	ok = await T.till(func() -> bool: return not wood in a.list, 90.0)
	T.ok(ok, "дрова готовы: %d" % s.count("firewood"))
	ok = await T.till(func() -> bool: return not M[2].has("pin") and M[2] in a.men(planks), 20.0)
	T.ok(ok, "и закреплённый за ними свободен, взялся за следующее: %s" % M[2].job)
	a.send(M[0], sticks)
	ok = await T.till(func() -> bool: return M[0] in a.men(planks), 20.0)
	T.ok(ok and not M[0].has("pin"), "открепили одним касанием - пошёл туда, где важнее")
	# Приказ выбранным: он их, остальные при своём.
	s.only = [M[3], M[4]]
	var beams := _make("beam", 8)
	s.only = []
	await T.sec(8.0)
	T.ok(a.men(beams).size() == 2 and M[3] in a.men(beams) and M[4] in a.men(beams), "приказ двоим: делают двое, %s" % Agenda.names(a.men(beams)))
	T.ok(M[1] in a.men(sticks) and a.men(planks).size() == 2, "остальные при прежнем: доски %s, палки %s" % [Agenda.names(a.men(planks)), Agenda.names(a.men(sticks))])
	var wedge := _make("wedge", 600)
	await T.sec(4.0)
	T.ok(M[1] in a.men(sticks) and M[3] in a.men(beams) and M[0] in a.men(wedge) and M[2] in a.men(wedge), "приказ всем: посланных поимённо он с дела не снимает, клинья - %s" % Agenda.names(a.men(wedge)))


func _both() -> void:
	await _crew(5, {"log": 80})
	var a := s.agenda
	var sticks := _make("stick", 600)
	var planks := _make("plank", 14)
	Engine.time_scale = 2.0
	var ok: bool = await T.till(func() -> bool: return _at(planks) >= 1 and _at(sticks) >= 2, 25.0)
	T.ok(ok, "на дюжину досок всех не нужно, прочие уже на следующем деле: %d и %d" % [_at(planks), _at(sticks)])
	# Приказ без конца всех не забирает.
	await T.till(func() -> bool: return not planks in a.list, 60.0)
	s.order({}, "stone", true)
	var stone := a.of("stone")
	ok = await T.till(func() -> bool: return _at(stone) in [2, 3] and _at(sticks) >= 2, 60.0)
	T.ok(ok, "«добывать камень» без срока: там %d, на палках %d" % [_at(stone), _at(sticks)])


## Стройка без лесов ждёт решения: людей она не держит, и следующий приказ делают, хоть он и ниже. Решили - возвращаются.
func _asking() -> void:
	await _crew(5, {"log": 90, "plank": 300, "stick": 60, "rope": 20})
	var a := s.agenda
	var Y := s.yard
	Y.now = true
	Y.order(13.0)
	Y.at = home
	Y.nose = Vector3.RIGHT
	var k := Y.keel_plan()
	Y.exec({"op": "add", "st": "keel", "item": "keel", "xf": k.xf, "size": k.size, "data": k.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	T.ok(Y.ship() != null, "киль лежит")
	load("res://tests/run_scaffold.gd").new().frame(s, "ribs")
	Y.take(s.ship().keel)
	Y.skip("scaf")
	Y.want("skin")
	var e := a.of("ship")
	var own: Dictionary = s.mates[0]
	a.pin(own, e)
	Engine.time_scale = 6.0
	var ok: bool = await T.till(func() -> bool: return Y.stands(), 200.0)
	T.ok(ok and Y.asks(), "дошли до высоты и ждут решения, пришито %d" % Y.ship().skins.size())
	T.ok(a.why(e) != "", "в «Делах» видно, чего ждут: %s" % a.why(e))
	Engine.time_scale = 1.0
	var W: RefCounted = load("res://tests/run_words.gd").new()
	for page: String in ["deeds", "build"]:
		SquadScreen._topic.land = page
		G.hud.open("squad")
		await T.sec(0.4)
		var bad: Array[String] = []
		W._walk(G.hud.screen, G.hud.screen.get_viewport_rect().grow(1.0), bad)
		T.ok(bad.is_empty(), "вопрос о лесах на странице «%s» влезает: %s" % [page, bad.slice(0, 4)])
		var n := G.hud.screen.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and b.text == "Продолжить с лесами").size()
		T.ok(n == 1, "и кнопка «Продолжить с лесами» одна: %d" % n)
		await T.shot("ag_ждёт_" + page)
		G.hud.close()
	Engine.time_scale = 6.0
	var sticks := _make("stick", 900)
	a.first(e)  # важнее всего судно, но оно ждёт
	ok = await T.till(func() -> bool: return _at(sticks) >= 4 and str(own.job) == "make", 60.0)
	T.ok(ok, "следующий приказ делают, пока первый ждёт: %d, посланный на судно тоже %s" % [_at(sticks), own.job])
	T.ok(int(own.get("pin", 0)) == int(e.id) and e in a.list, "он по-прежнему за судном")
	var n: int = Y.ship().skins.size()
	Y.with_woods()
	ok = await T.till(func() -> bool: return _at(e) >= 4 and str(own.job) == "ship", 60.0)
	T.ok(ok and Y.line[0] == "scaf" and Y.ship().skins.size() >= n, "решили с лесами - вернулись к судну: %s, очередь %s" % [_jobs(), Y.line])
	Y.quit()
	await T.sec(6.0)
	T.ok(a.of("ship").is_empty() and sticks in a.list and _at(sticks) >= 4, "отменили стройку - все на следующем: %s" % [_jobs()])
	# Недострой прочь: следующим проверкам здесь строить своё.
	var v: Vehicle = load("res://tests/run_yard.gd").new().lift(Y.keel())
	v.lost = true
	v.queue_free()
	Y.o = {}
	Y.at = Vector3.INF
	Y.now = false


func _aide() -> void:
	await _crew(4, {"log": 90})
	var a := s.agenda
	var M := s.mates
	T.ok(Aide.to_whom("Егор") == "Егору" and Aide.to_whom("Лука") == "Луке" and Aide.to_whom("Матвей") == "Матвею" and Aide.to_whom("Илья") == "Илье" and Aide.to_whom("Мария") == "Марии" and Aide.to_whom("Игорь") == "Игорю", "имена в дательном падеже")
	var sticks := _make("stick", 700)
	var planks := _make("plank", 600)
	a.pin(M[0], sticks)
	T.ok(Aide.put(a, M[1], M[0]) == "" and Aide.word(a, M[1]) == "помогает Егору", "назначен: %s" % Aide.word(a, M[1]))
	T.ok(Aide.put(a, M[0], M[1]) != "" and not M[0].has("aid"), "по кругу нельзя: %s" % Aide.put(a, M[0], M[1]))
	T.ok(Aide.put(a, M[2], M[1]) == "" and Aide.put(a, M[0], M[2]) != "", "и через третьего нельзя")
	Aide.release(a, M[2])
	Engine.time_scale = 2.0
	var ok: bool = await T.till(func() -> bool: return M[0] in a.men(sticks) and M[1] in a.men(sticks) and _busy(M[1]) and M[2] in a.men(planks), 25.0)
	T.ok(ok, "помощник на том же деле: палки - %s, доски - %s" % [Agenda.names(a.men(sticks)), Agenda.names(a.men(planks))])
	a.pin(M[0], planks)
	ok = await T.till(func() -> bool: return M[1] in a.men(planks), 25.0)
	T.ok(ok, "тот перешёл на другое - и помощник за ним")
	# Вдвоём одно дерево.
	s.goal = {}
	a.list.clear()
	a._goal = {}
	s.store.log = 0
	var logs := _make("log", 40)
	a.pin(M[0], logs)
	for i in [1, 2, 3]:
		s.order(M[i], "stay")
	await T.till(func() -> bool: return _busy(M[0]) and s.person(M[0])._steps[0].do == "chop" and s.person(M[0])._on, 90.0)
	Aide.put(a, M[1], M[0])
	var same := [false]
	ok = await T.till(func() -> bool:
		if _busy(M[0]) and _busy(M[1]):
			var x: Dictionary = s.person(M[0])._steps[0]
			var y: Dictionary = s.person(M[1])._steps[0]
			same[0] = same[0] or x.do == "chop" and y.do == "chop" and (x.face as Vector3).distance_to(y.face) < 0.4
		return same[0], 120.0)
	if not ok:
		print("    ", s.mates.slice(0, 2).map(func(m: Dictionary) -> String: return "%s %s %s" % [m.name, m.job, s.person(m)._steps.map(func(st: Dictionary) -> String: return "%s %s" % [st.do, (st.get("face", Vector3.ZERO) as Vector3).snappedf(0.1)]) if s.person(m) else "-"]), " брёвен ", s.count("log"), ", час ", G.sky.hour())
	T.ok(ok, "валят одно дерево вдвоём")
	# Позвали того - идёт и помощник; его не стало - помощник снова в общей раздаче.
	s.order(M[0], "follow")
	ok = await T.till(func() -> bool: return M[1].job == "follow", 10.0)
	T.ok(ok, "того позвали с собой - и помощник следом: %s" % M[1].job)
	a.resume([M[0]])
	ok = await T.till(func() -> bool: return M[1].job == "make" and not M[1].has("off"), 20.0)
	T.ok(ok, "и снова за дело оба: %s" % [_jobs()])
	s.dismiss(s.person(M[0]))
	await T.sec(4.0)
	var left: Dictionary = s.mates.filter(func(m: Dictionary) -> bool: return m.name == "Лука")[0]
	T.ok(not left.has("aid") and left in a.men(logs), "того отпустили домой: помощник работает дальше, %s" % left.job)


# --- судно


func _yard_up(l := 7.0) -> bool:
	var Y := s.yard
	Y.now = true
	Y.order(l)
	Y.at = home
	Y.nose = Vector3.RIGHT
	var bad := s.lay_keel(l)
	if bad != "":
		print("    киль: ", bad)
		return false
	G.build.add("keel", s.site.keel.xf, s.site.keel.size, s.site.keel.data, true)
	s.site.erase("keel")
	return Y.adopt(home, 60.0)


func _ship() -> void:
	await _crew(5, {"log": 40, "plank": 60})
	var a := s.agenda
	T.ok(_yard_up(), "киль лежит")
	var Y := s.yard
	Y.whole()
	await T.sec(3.0)
	var e := a.of("ship")
	T.ok(not e.is_empty() and a.list.size() == 1 and _at(e) == 5, "судно - одно дело на всех: %s" % [_titles()])
	var parts := a.parts(e)
	var keys: Array = parts.map(func(p: Dictionary) -> String: return p.key).filter(func(k: String) -> bool: return k != "")
	print("      части: ", parts.slice(0, 8).map(func(p: Dictionary) -> String: return "%s %s %s" % [p.name, p.text, p.wait]))
	T.ok(keys == Y.line and keys.size() > 5, "раскрыто на этапы верфи: %d" % keys.size())
	T.ok(parts.any(func(p: Dictionary) -> bool: return p.key == "" and str(p.name).contains("Заготовить")) and parts.any(func(p: Dictionary) -> bool: return p.key == "ribs" and int(p.all) > 3), "и на заготовки: %s" % [parts.filter(func(p: Dictionary) -> bool: return p.key == "").map(func(p: Dictionary) -> String: return "%s %s" % [p.name, p.text])])
	var i := Y.line.find("deck")
	Y.shift("deck", -1)
	T.ok(Y.line.find("deck") == i - 1 and a.parts(e).filter(func(p: Dictionary) -> bool: return p.key != "")[i - 1].key == "deck", "часть передвинули: палуба теперь %d-я" % i)
	Y.skip("paint" if "paint" in Y.line else Y.line[-2])
	T.ok(a.parts(e).filter(func(p: Dictionary) -> bool: return p.key != "").size() == keys.size() - 1, "часть пропустили")
	Engine.time_scale = 4.0
	var seen := {}
	var ok: bool = await T.till(func() -> bool:
		for p: Dictionary in a.parts(e):
			for m: Dictionary in p.men:
				seen["%s: %s" % [p.name, m.name]] = true
		return int(Y.have.get("ribs", 0)) >= 2, 200.0)
	T.ok(ok, "шпангоуты встают: %s" % a.progress(e).text)
	T.ok(seen.size() >= 3, "видно, кто на какой части: %s" % [seen.keys().slice(0, 8)])
	var q: Person = s.person(s.mates[0])
	var us := [0, 0]
	for _k in 20:
		for k in 2:
			var t0 := Time.get_ticks_usec()
			var r: Array = a.work(q, "ship") if k == 1 else s.work(q, "ship")
			us[k] += Time.get_ticks_usec() - t0
			Person.undo(r)
	print("      спросить дело, мкс: напрямую %d, через очередь %d" % [us[0] / 20, us[1] / 20])
	# Поверх судна - другой приказ, потом назад к судну.
	var sticks := _make("stick", s.count("stick") + 40)
	T.ok(is_same(a.list[0], sticks) and is_same(a.list[1], e), "палки поверх судна: %s" % [_titles()])
	ok = await T.till(func() -> bool: return not sticks in a.list, 120.0)
	var ribs := int(Y.have.get("ribs", 0))
	ok = ok and await T.till(func() -> bool: return _at(e) == 5 and (int(Y.have.get("ribs", 0)) > ribs or not "ribs" in Y.line), 200.0)
	T.ok(ok, "и снова за судно: %s, рёбер %d и %d" % [_jobs(), ribs, int(Y.have.get("ribs", 0))])
	a.cancel(e)
	await T.sec(3.0)
	T.ok(Y.line.is_empty() and a.list.is_empty() and s.mates.all(func(m: Dictionary) -> bool: return m.job == "stay"), "судно отменили: %s" % [_jobs()])


func _stages() -> void:
	await _crew(4, {"log": 60, "plank": 200, "stick": 200, "rope": 30})
	var a := s.agenda
	T.ok(_yard_up(), "киль лежит")
	var Y := s.yard
	Y.want("ribs")
	Engine.time_scale = 5.0
	var ok: bool = await T.till(func() -> bool: return Y.done("ribs"), 700.0)
	if not ok:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			print("      ", m.name, " ", m.job, " добывает ", m.get("get", ""), " ", q.global_position.snappedf(0.1) if q else "нет", " шаги ", q._steps.map(func(e: Dictionary) -> String: return "%s %s %s" % [e.do, e.get("go"), e.get("carry", "")]) if q else [])
		print("      час ", snappedf(G.sky.hour(), 0.1), " запас ", s.note(), " очередь ", Y.line, " на козлах ", Y.shop.jobs.map(func(j: Dictionary) -> String: return "%s %s %d" % [j.op.item, j.state, j.logs]) if Y.shop else [], " в работе ", Y._flight.size(), " осталось ", (Y.todo.get("ribs", []) as Array).size(), " отложено ", Y._kept, " ждут ", Y.halt, " ", Y._why("ribs"))
	T.ok(ok, "шпангоуты стоят: %d" % int(Y.have.get("ribs", 0)))
	# Обшивка ждёт палуб, поэтому порознь - палуба и балласт: они друг другу не мешают.
	Y.want("ballast")
	Y.want("deck")
	var e := a.of("ship")
	var M := s.mates
	for i in 2:
		a.pin(M[i], e, "deck")
		a.pin(M[i + 2], e, "ballast")
	T.ok(a.stage_of(M[0]) == "deck" and a.stage_of(M[2]) == "ballast", "двое на палубу, двое на балласт")
	var on := [{}, {}, {}, {}]
	ok = await T.till(func() -> bool:
		for i in 4:
			var st := a.stage_now(M[i])
			if st != "":
				on[i][st] = int(on[i].get(st, 0)) + 1
		return int(Y.have.get("ballast", 0)) >= 3 and int(Y.have.get("deck", 0)) >= 3, 240.0)
	print("      кто где был: ", on)
	T.ok(ok, "и то и другое растёт разом: балласта %d, палубы %d" % [int(Y.have.get("ballast", 0)), int(Y.have.get("deck", 0))])
	T.ok(range(2).all(func(i: int) -> bool: return int(on[i].get("deck", 0)) > int(on[i].get("ballast", 0))) and range(2, 4).all(func(i: int) -> bool: return int(on[i].get("ballast", 0)) > int(on[i].get("deck", 0))), "каждый на своём этапе")
	# Палубу могли уже достелить: тогда он свободен и без нас, и сперва его закрепляют за тем, что ещё делают.
	var on_st: String = "deck" if a.stage_of(M[0]) == "deck" else Y.line[0]
	if a.stage_of(M[0]) == "":
		a.send(M[0], e, on_st)
	a.send(M[0], e, on_st)
	T.ok(a.stage_of(M[0]) == "" and not M[0].has("pin"), "открепили одним касанием")
	Y.want("skin")
	a.pin(M[1], e, "deck")
	a.pin(M[2], e, "skin")
	Y.cancel("deck")
	a.sync()
	T.ok(not M[1].has("pin") and M[2].has("pin"), "этап закрыли - кто был за ним закреплён, свободен")
	# Помощник идёт на тот же этап.
	Aide.put(a, M[0], M[2])
	T.ok(a.stage_of(M[0]) == "skin", "помощник - на этапе того, кому помогает: %s" % a.stage_of(M[0]))


# --- запись и экран


func _saved() -> void:
	await _crew(3, {"log": 40})
	var a := s.agenda
	var sticks := _make("stick", 600)
	var planks := _make("plank", 600)
	s.order({}, "plant", true)
	a.pin(s.mates[0], sticks)
	Aide.put(a, s.mates[1], s.mates[0])
	a.hold(planks, true)
	await T.sec(3.0)
	var d: Dictionary = bytes_to_var(var_to_bytes(s.save()))
	var o := Squad.new()
	o.restore(bytes_to_var(var_to_bytes(d)))
	T.ok(o.agenda.list.map(func(e: Dictionary) -> String: return o.agenda.title(e)) == _titles() and _titles().size() == 3, "очередь после загрузки та же: %s" % [_titles()])
	var e := o.agenda.by_id(int(sticks.id))
	T.ok(int(o.mates[0].get("pin", 0)) == int(e.id) and Aide.boss(o.agenda, o.mates[1]).get("name", "") == s.mates[0].name and o.agenda.by_id(int(planks.id)).get("hold", false), "закреплённый, помощник и отложенное на месте")
	T.ok(is_same(o.goal, o.agenda.of("make").goal), "и заготовка у отряда та же, что в очереди")
	# Прежняя запись: очереди нет, есть только то, что люди делали.
	d.erase("agenda")
	for m: Dictionary in d.mates:
		for k: String in ["pin", "affair", "aid", "off"]:
			m.erase(k)
	d.mates[0].job = "make"
	d.mates[1].job = "plant"
	d.mates[2].job = "stay"
	o = Squad.new()
	o.restore(d)
	o.agenda.sync()
	var jobs := o.agenda.list.map(func(q: Dictionary) -> String: return q.job)
	T.ok("make" in jobs and "plant" in jobs and jobs.size() == 2, "старая запись открылась, очередь собрали из дел: %s" % [jobs])
	T.ok(o.mates[2].has("off"), "а кто стоял, так и стоит, пока не позовут")
	# Команде судна и чужим очередь не писана.
	var crew := Squad.new(true)
	crew.mates = [_man(5), _man(6)]
	crew.order({}, "plant", true)
	T.ok(crew.agenda.list.is_empty() and crew.mates.all(func(m: Dictionary) -> bool: return m.job == "plant" and not m.has("off")) and crew.save().agenda.is_empty(), "у команды судна всё по-прежнему")


func _screen() -> void:
	var W: RefCounted = load("res://tests/run_words.gd").new()
	var look := func(what: String) -> void:
		await T.sec(0.4)
		var bad: Array[String] = []
		W._walk(G.hud.screen, G.hud.screen.get_viewport_rect().grow(1.0), bad)
		for b: Button in G.hud.screen.find_children("*", "Button", true, false):
			if b.is_visible_in_tree() and b.get_minimum_size().y > b.size.y + 1.0:
				bad.append("«%s» выше кнопки" % b.text.left(30))
		T.ok(bad.is_empty(), "%s: %s" % [what, "влезает" if bad.is_empty() else ", ".join(bad.slice(0, 5))])
		await T.shot("ag_" + what.replace(" ", "_"))
		for r: ScrollContainer in G.hud.screen.find_children("*", "ScrollContainer", true, false):
			r.scroll_vertical = 460
		await T.sec(0.2)
		await T.shot("ag_" + what.replace(" ", "_") + "_ниже")
	await _crew(6, {"log": 60})
	SquadScreen._topic.land = "deeds"
	G.hud.open("squad")
	await look.call("пустая очередь")
	var all := func() -> String: return " ".join(G.hud.screen.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text) + G.hud.screen.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text))
	T.ok(str(all.call()).contains("Дел нет"), "и сказано, что дел нет")
	var tap := func(text: String) -> bool:
		for b: Button in G.hud.screen.find_children("*", "Button", true, false):
			if (b.text == text or b.has_meta("name") and b.get_meta("name") == text) and not b.disabled:
				b.pressed.emit()
				return true
		return false
	G.hud.close()
	T.ok(_yard_up(), "киль лежит")
	s.yard.whole()
	_make("plank", 600)
	s.order({}, "plant", true)
	await T.sec(3.0)
	G.hud.open("squad")
	await look.call("три дела")
	var a := s.agenda
	T.ok(tap.call(a.title(a.of("ship"))), "судно раскрыли касанием")
	await look.call("судно по частям")
	T.ok(str(all.call()).contains("Шпангоуты"), "видны этапы")
	T.ok(tap.call("Первым") and is_same(a.list[0], a.of("ship")), "«Первым» - и судно наверху: %s" % [_titles()])
	T.ok(tap.call("Кого послать"), "выбор людей открылся")
	await look.call("кого послать")
	T.ok(tap.call("Егор") and int(s.mates[0].get("pin", 0)) == int(a.of("ship").id), "касанием закрепили")
	T.ok(tap.call("Егор") and not s.mates[0].has("pin"), "и касанием отпустили")
	T.ok(tap.call("Шпангоуты"), "этап раскрыли касанием")
	await look.call("этап")
	var line := s.yard.line.duplicate()
	T.ok(tap.call("Этап ниже") and s.yard.line != line, "этап подвинули: %s" % [s.yard.line.slice(0, 3)])
	s.order({}, "follow", true)
	(G.hud.screen as SquadScreen)._show()
	T.ok(tap.call("За работу: 6") and s.mates.all(func(m: Dictionary) -> bool: return not m.has("off")), "«За работу» с экрана")
	SquadScreen._topic.land = "men"
	G.hud.close()
	G.hud.open("squad", s.person(s.mates[1]))
	await look.call("человек")
	T.ok(tap.call("Егору") and Aide.boss(a, s.mates[1]).get("name", "") == "Егор", "помощника назначили с экрана")
	await look.call("помощник")
	T.ok(str(all.call()).contains("помогает Егору"), "и это видно в списке")
	G.hud.close()
	SquadScreen._topic.land = "go"
