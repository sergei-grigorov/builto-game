extends RefCounted
## Провинности, стража и дух людей. t - кража у запаса и нож к горлу совести: свидетель, арест, губа, выход; l - связать на суше, суд у
## старшего, прогнать, без вины; j - сдать в острог; s - судно: трюм, караул, миска, губа, высадка на шлюпке; c - капитан без игрока;
## a - лагерь на берегу; g - по сходням; n - по сходням в лагерь; r - побег и поимка; e - выгребает запас; b - бунт на суше; m - бунт на судне. С кадрами в живой игре.

var Y: RefCounted
var vil: Dictionary


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	G.sky.time = 3.35
	vil = load("res://tests/run_towns.gd").alive(8)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "tlrsc"
	_rules(t)
	for k: String in only:
		G.sky.time = floorf(G.sky.time) + 1.35
		Engine.time_scale = 1.0
		match k:
			"t":
				await _theft(t)
			"l":
				await _land(t)
			"r":
				await _run(t)
			"j":
				await _gaol(t)
			"s":
				await _ship(t)
			"c":
				await _captain(t)
			"a":
				await _anchor(t)
			"d":
				_doors(t)
			"g":
				await _pier(t)
			"n":
				await _plank(t)
			"b":
				await _riot(t)
			"m":
				await _riot_sea(t)
			"e":
				await _greed(t)
			"h":
				await _temper(t)
			"w":
				await _wreck(t)
			"v":
				await _vigil(t)
			"k":
				await _barge(t)


func hire(s: Squad, n: int, at: Vector3, sea := false) -> void:
	for i in n:
		s.mates.append({"village": vil.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон", "Яким"][i % 8], "trade": ["build", "guard", "wood", "hunt", "mine", "cook"][i % 6], "role": "", "job": "stay", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(at + Vector3(2 + i % 4, 0.5, 2 + i / 4)), "since": G.sky.time})
		s.mates[-1].post = s.mates[-1].at


## Начать с чистого листа: отряд на ровном месте с запасом.
func fresh(t: Node, n := 6) -> Squad:
	hale(t)
	var s := G.folk.squad
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.court.runs_clear()
	var c: Vector3 = await Y._flat(t)
	if G.world.water_level(c.x, c.z) > -900.0 and c.y < G.world.water_level(c.x, c.z):
		t.ok(false, "ровного сухого места рядом нет, лагерь вышел бы в воде: %s" % c.snappedf(0.1))
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(6, 0, 2)
	s.store = {"bread": 30, "rope": 8, "coin": 12, "log": 10, "stew": 6}
	hire(s, n, c)
	await t.sec(2.0)
	return s


## Запись о страже, шаг, и не снята ли она. Пусто - уже не под стражей: проверка скажет об этом провалом, а не встанет на ошибке.
static func held(m: Dictionary) -> Dictionary:
	return m.get("held", {})


static func of(m: Dictionary, what := "step") -> String:
	return str(held(m).get(what, ""))


static func loose(m: Dictionary) -> bool:
	return not m.has("held")


static func word(m: Dictionary) -> String:
	return Court.word(m) if m.has("held") else "стража снята, %s" % heard()


## Что говорили последним и жив ли игрок: по этому видно, кто и за что отпустил.
static func heard() -> String:
	var p := G.player
	return "%s; игрок %s: здоровье %.0f, еда %.0f, вода %.0f, тепло %.0f" % [" | ".join(G.told.slice(maxi(0, G.told.size() - 6))), ("ПОГИБ, " + p.died_of) if p.dead else "жив", p.health, p.food, p.thirst, p.warmth]


## Буквы идут часами игрового времени в одном мире, а игрока в них не кормят. Погиб в прошлой - это провал той буквы, а новую он начинает
## живым и сытым: иначе к мёртвому не подходят ни выборный, ни стража, и всё следом краснеет не по делу.
func hale(t: Node) -> void:
	var p := G.player
	if p.dead:
		t.ok(false, "игрок дожил до следующей буквы: %s" % heard())
		p.respawn()
		G.hud.close()
	p.health = 100.0
	p.food = 100.0
	p.thirst = 100.0
	p.warmth = 100.0


func wait(t: Node, fn: Callable, sec: float, fast := 4.0) -> bool:
	Engine.time_scale = fast
	var ok: bool = await t.till(fn, sec)
	Engine.time_scale = 1.0
	return ok


## Частота: сытых трогает редко, голодных чаще, двух случаев подряд не бывает.
func _rules(t: Node) -> void:
	var s := Squad.new()
	hire(s, 6, Vector3.ZERO)
	var sum := 0.0
	for m: Dictionary in s.mates:
		sum += float(s.court.urge(m)[0])
	var hungry := 0.0
	for m: Dictionary in s.mates:
		m.fed = G.sky.time - 2.0
		hungry += float(s.court.urge(m)[0])
	t.ok(sum < 0.16 and hungry > sum * 1.6 and minf(hungry, 0.25) <= 0.25, "случаев в сутки: у сытых %.3f, у голодных %.3f" % [sum, minf(hungry, 0.25)])
	var sly := 0
	for i in 600:
		sly += int(Court.sly({"village": "v%d" % (i % 9), "index": i}))
	t.ok(sly > 60 and sly < 140, "вороватых %d из 600" % sly)


func _theft(t: Node) -> void:
	var s: Squad = await fresh(t)
	var c := s.court
	var m: Dictionary = s.mates[3]
	var had := s.count("bread") + s.count("coin") + s.count("rope") + s.count("stew")
	# Игрок отошёл: вор идёт к запасу и берёт.
	var here := G.player.global_position
	await t.put(t.ground(s.depot.x - 26.0, s.depot.z) + Vector3(0, 0.5, 0))
	G.sky.time = floorf(G.sky.time) + 0.95
	c.begin(m, "steal")
	c.deed.step = "go"
	await wait(t, func() -> bool: return c.deed.is_empty(), 60.0)
	var left := s.count("bread") + s.count("coin") + s.count("rope") + s.count("stew")
	t.ok(left < had and c.cases.size() == 1 and not c.cases[0].told, "украл сам, из запаса ушло %d, игрок ещё не знает" % (had - left))
	await t.put(here)
	c.cases[0].by = s.mates[1].name
	c.cases[0].tell = 0.0
	await t.sec(1.6)
	t.ok(c.cases[0].told and not c.case_of(m, true).is_empty() and c.book.size() > 0, "свидетель рассказал: %s" % (c.book[0].text if not c.book.is_empty() else ""))
	G.sky.time = floorf(G.sky.time) + 1.4
	for o: Dictionary in s.mates:
		o.fed = G.sky.time
	for o: Dictionary in s.mates:
		o.stale = 0.4  # до потолка духу есть куда расти
	var was := Regard.spirit(s)
	var took := 0
	for id: String in c.cases[0].got:
		took += int(c.cases[0].got[id])
	left = s.count("bread") + s.count("coin") + s.count("rope") + s.count("stew")
	t.ok(c.arrest(m) == "", "приказ связать")
	t.ok(s.count("bread") + s.count("coin") + s.count("stew") + s.count("rope") == left + took - 1, "краденое вернулось, верёвка ушла: %d, было %d" % [s.count("bread") + s.count("coin") + s.count("stew") + s.count("rope"), left])
	var led: bool = await wait(t, func() -> bool: return loose(m) or of(m) == "lead", 60.0)
	await shoot(t, s, m, "or_lead")
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 60.0)
	await t.sec(1.5)
	var q := s.person(m)
	t.ok(led and of(m) == "in" and (q.tied and q.state == "sit" or held(m).get("toil", false)), "двое связали и увели к огню: %s" % word(m))
	c.sentence(m, "sit", 1)
	t.ok(Regard.spirit(s) > was, "дух людей: был %.2f, стал %.2f" % [was, Regard.spirit(s)])
	await wait(t, func() -> bool: return not c.convoy.of(m).warden.is_empty(), 20.0)
	t.ok(not c.convoy.of(m).warden.is_empty(), "караульный: %s" % c.convoy.of(m).warden.get("name", "нет"))
	await t.sec(3.0)
	await shoot(t, s, m, "or_fire")
	# Кормят: повар идёт с миской и кружкой.
	t.ok(held(m).get("toil", false) and not q.tied, "днём на работах под присмотром: %s" % word(m))
	await wait(t, func() -> bool: return not q._steps.is_empty(), 20.0)
	t.ok(not q._steps.is_empty(), "дело: %s" % (str(q._steps[0].do) if not q._steps.is_empty() else "нет"))
	await t.sec(2.0)
	await shoot(t, s, m, "or_toil")
	G.sky.time = floorf(G.sky.time) + 20.05 / 24.0
	if loose(m):
		return  # уже сказано провалом выше
	m.held.until = G.sky.time + 1.0
	await t.sec(1.5)
	var fed := float(m.fed)
	var tray := [false]
	await wait(t, func() -> bool:
		tray[0] = tray[0] or s.mates.any(func(o: Dictionary) -> bool: return s.person(o) != null and s.person(o).tray)
		return float(m.fed) > fed, 60.0, 2.0)
	t.ok(tray[0] and float(m.fed) > fed, "принесли миску и воду")
	await shoot(t, s, m, "or_dish")
	# Сохранение посередине.
	var d := s.save()
	var back := Squad.new()
	back.restore(JSON.parse_string(JSON.stringify(d)))
	var bm: Dictionary = back.mates.filter(func(o: Dictionary) -> bool: return o.name == m.name)[0]
	t.ok(bm.has("held") and of(bm, "what") == "sit" and absf(float(held(bm).get("until", 0.0)) - float(held(m).get("until", 0.0))) < 0.01 and back.court.cases.size() == c.cases.size() and absf(back.court.air() - c.air()) < 0.05, "запись помнит: %s" % word(bm))
	G.sky.time += 1.05
	await wait(t, func() -> bool: return not m.has("held"), 60.0)
	t.ok(not m.has("held") and m in s.mates and not s.person(m).tied, "отсидел и вышел: %s" % c.book[0].text)


func _land(t: Node) -> void:
	var s: Squad = await fresh(t)
	var c := s.court
	# Без вины: остальным обидно.
	var a: Dictionary = s.mates[2]
	var was := Regard.spirit(s)
	c.arrest(a)
	t.ok(Regard.spirit(s) < was - 0.2 and Exodus.is_sore(s.mates[0]), "взяли без вины: дух %.2f, стал %.2f" % [was, Regard.spirit(s)])
	await wait(t, func() -> bool: return loose(a) or of(a) == "in", 60.0)
	c.sentence(a, "free")
	await wait(t, func() -> bool: return not a.has("held"), 40.0)
	t.ok(not a.has("held"), "разобрались и отпустили")
	for o: Dictionary in s.mates:
		o.erase("sore")
	c.moods.clear()
	# Старший: связывает сам и ведёт на суд.
	var boss: Dictionary = s.mates[0]
	print("    ", c.raise_up(boss))
	var m: Dictionary = s.mates[4]
	c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	c.cases[0].by = s.mates[1].name
	c.cases[0].tell = 0.0
	var p := G.player.global_position
	await t.put(t.ground(p.x + 14.0, p.z + 4.0) + Vector3(0, 0.4, 0))
	var tried: bool = await wait(t, func() -> bool: return m.has("held") and of(m) == "trial", 90.0)
	if not tried:
		print("    ", m.get("held", {}), " до меня %.1f м, конвой %s" % [c.at(m).distance_to(G.player.global_position), c.convoy.of(m).men.map(func(o: Dictionary) -> String: return "%s %.1f" % [o.name, c.at(o).distance_to(c.at(m))]) if c.convoy.of(m) else []])
	t.ok(tried and of(m, "by") == boss.name, "старший привёл на суд")
	await wait(t, func() -> bool: return G.hud.name_open == "court", 40.0, 1.0)
	t.ok(G.hud.name_open == "court", "рассказал, что было, и спрашивает")
	await t.shot("or_ui_trial")
	G.hud.close()
	await shoot(t, s, m, "or_trial")
	for o: Dictionary in s.mates:
		o.stale = 0.4
	was = Regard.spirit(s)
	var n := s.mates.size()
	c.sentence(m, "cast")
	await wait(t, func() -> bool: return not m in s.mates, 60.0)
	t.ok(s.mates.size() == n - 1 and Regard.spirit(s) > was and not Exodus.is_sore(s.mates[0]), "развязали и прогнали: людей %d, дух %.2f, стал %.2f" % [s.mates.size(), was, Regard.spirit(s)])


func _run(t: Node) -> void:
	var s: Squad = await fresh(t)
	var c := s.court
	var m: Dictionary = s.mates[3]
	c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	c.cases[0].by = "Лука"
	c.cases[0].told = true
	c.arrest(m)
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 60.0)
	c.sentence(m, "sit", 2)
	var till := float(held(m).get("until", 0.0))
	c.convoy.alarm(m)
	t.ok(of(m) == "run" and c.convoy.of(m).hunters.size() == 3, "сбежал, ловят трое")
	await wait(t, func() -> bool: return not m.has("held") or of(m) != "run", 80.0, 2.0)
	if m.has("held"):
		t.ok(float(held(m).get("until", 0.0)) > till and float(held(m).get("ration", 0.0)) < 1.0, "поймали: срок больше, пайка меньше, %s" % word(m))
	else:
		t.ok(not m in s.mates, "ушёл насовсем: в отряде %d" % s.mates.size())


func _gaol(t: Node) -> void:
	var s: Squad = await fresh(t)
	var c := s.court
	var v: Dictionary = {}
	for q: Dictionary in G.folk.around(G.player.global_position, 6):
		if v.is_empty() and q.get("fire") != null:
			v = q
	v.seen = true
	await t.put(t.ground(v.p.x + 10.0, v.p.z + 10.0) + Vector3(0, 1.0, 0))
	await t.sec(8.0)
	if not v.has("prison"):
		var at := Jail.place(v)
		var yaw := atan2(at.x - v.fire.x, at.z - v.fire.z)
		var x := Transform3D(Basis(Vector3.UP, yaw), at)
		for q: Array in Jail.hut():
			G.build.add(q[0], x * (q[1] as Transform3D), q[2], {"nail": true, "folk": 1}.merged(q[3]), true)
		v.prison = [G.arr(at), yaw]
	var g := Convoy.gate(v)
	var p: Vector3 = g + (Vector3(v.p) - g).normalized() * 22.0
	await t.put(t.ground(p.x, p.z) + Vector3(0, 0.5, 0))
	for i in s.mates.size():
		s.mates[i].at = G.arr(t.ground(p.x + i % 3, p.z + 1 + i / 3))
		s.mates[i].post = s.mates[i].at
		var q := s.person(s.mates[i])
		if q:
			q.global_position = G.vec(s.mates[i].at) + Vector3(0, 0.3, 0)
	s.depot = t.ground(p.x + 3, p.z)
	await t.sec(3.0)
	var m: Dictionary = s.mates[3]
	c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	c.cases[0].by = "Лука"
	c.cases[0].told = true
	c.arrest(m)
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 60.0)
	t.ok(c.sentence(m, "jail") == "", "приказ сдать в острог")
	await wait(t, func() -> bool: return m.has("held") and of(m) == "march", 30.0)
	await t.sec(4.0)
	await shoot(t, s, m, "or_march")
	await wait(t, func() -> bool: return not m in s.mates, 120.0)
	var had: Array = v.get("convicts", []).filter(func(r: Dictionary) -> bool: return r.get("name", "") == m.name)
	t.ok(not m in s.mates and had.size() == 1, "сдали страже: %s" % c.book[0].text)
	await t.sec(9.0)
	var sits := G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.brain is Jail.Convict and q.pname == m.name)
	t.ok(sits.size() == 1, "сидит в остроге: %d" % sits.size())
	if not sits.is_empty():
		await Y._look(t, g + Vector3(0, 1.0, 0), (g - G.vec(v.prison[0])).normalized() * 5.0 + Vector3(1.5, 2.0, 0), "or_gaol")


## Судно на плаву недалеко от берега, на нём шестеро.
func ship(t: Node, kind := "brig") -> Array:
	var P := G.player
	var sea: Vector3 = Y._sea()
	for i in 40:
		# Ближе к берегу: шлюпке надо дойти.
		if Exodus.shore_near(sea, 120.0) != Vector3.INF:
			break
		var to := Exodus.shore_near(sea, 500.0)
		if to == Vector3.INF:
			break
		var n := sea + ((to - sea) * Vector3(1, 0, 1)).normalized() * 12.0
		if G.world.height(n.x, n.z) > -4.0:
			break
		sea = n
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 14)
	await t.sec(6.0)
	var v := Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, 0.5), sea + Vector3(0, 0.2, 0)))
	v.moored = true
	await t.sec(5.0)
	for i in 3:
		Hold.more(v)
	for q: Array in [["bread", 40], ["plank", 60], ["rope", 10]]:
		Hold.put(v, q[0], q[1])
	var s := G.folk.squad
	hire(s, 7, v.global_position)
	G.folk.fleet.assign(s.mates.duplicate(), v)
	P.set_physics_process(true)
	P.global_position = v.global_transform * (Mate.on_deck(v, Vector3(0, 0, v._len * 0.18)) + Vector3(0, 0.4, 0))
	await t.sec(4.0)
	return [v, G.folk.fleet.of(v)]


func _ship(t: Node) -> void:
	await fresh(t, 0)
	var got: Array = await ship(t)
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var c := s.court
	var cell := Convoy.cell(v)
	t.ok(cell.how == "hold" and s.mates.size() == 7, "место в трюме: %s, команда %d" % [cell.at, s.mates.size()])
	var m: Dictionary = s.mates[3]
	c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	t.ok(not c.cases.is_empty() and Hold.count(v, "bread") + Hold.count(v, "rope") < 50, "украл из трюма: %s" % (Court.list_of(c.cases[0].got) if not c.cases.is_empty() else ""))
	c.cases[0].by = "Лука"
	c.cases[0].told = true
	t.ok(c.arrest(m) == "", "приказ запереть в трюме")
	await wait(t, func() -> bool: return loose(m) or of(m) == "lead", 60.0)
	await t.sec(1.5)
	await deck(t, v, s, m, "or_down")
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 90.0)
	var b := s.person(m).brain as Mate
	t.ok(of(m) == "in" and (b.post.at as Vector3).distance_to(cell.at) < 0.4, "сидит в трюме: %s" % word(m))
	c.sentence(m, "sit", 1)
	await wait(t, func() -> bool:
		var w: Dictionary = c.convoy.of(m).warden
		if w.is_empty():
			return false
		var wb := s.person(w).brain as Mate
		return (wb.post.at as Vector3).distance_to(cell.guard.at) < 0.4, 60.0)
	t.ok(not c.convoy.of(m).warden.is_empty(), "караульный у решётки: %s" % c.convoy.of(m).warden.get("name", "нет"))
	await t.sec(1.0)
	await inside(t, v, cell, "or_cell")
	G.sky.time = floorf(G.sky.time) + 10.0 / 24.0  # работы только днём
	v.bilge.rooms[0].water = 0.5
	v.bilge.total(v)
	await wait(t, func() -> bool:
		if v.water < 0.3:  # команда черпает споро: пока арестанта ведут, течь не кончается
			v.bilge.rooms[0].water = 0.5
			v.bilge.total(v)
		return held(m).get("toil", false) and s.person(m).state == "work", 40.0)
	t.ok(held(m).get("toil", false) and s.person(m).state == "work", "течь: выводят откачивать воду, %.2f" % v.water)
	v.bilge.rooms[0].water = 0.0
	v.bilge.total(v)
	G.sky.time = floorf(G.sky.time) + 20.05 / 24.0
	var fed := float(m.fed)
	await wait(t, func() -> bool: return float(m.fed) > fed, 90.0)
	t.ok(float(m.fed) > fed and not held(m).get("toil", false), "вечером кок принёс миску и воду")
	await inside(t, v, cell, "or_cell_dish")
	G.sky.time += 1.05
	await wait(t, func() -> bool: return m.has("held") and of(m) == "out", 20.0)
	await wait(t, func() -> bool: return not m.has("held"), 90.0)
	t.ok(not m.has("held") and m in s.mates, "вывели на палубу и развязали")
	# Высадка: шлюпка, конвой, провожающие у борта.
	m = s.mates[4]
	c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	c.cases[0].by = "Лука"
	c.cases[0].told = true
	c.arrest(m)
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 120.0)
	c.sentence(m, "cast")
	var afloat: bool = await wait(t, func() -> bool: return m.has("held") and of(m) == "boat", 120.0)
	t.ok(afloat, "спускают шлюпку")
	if afloat:
		var l := c.convoy.of(m).boat
		await wait(t, func() -> bool: return is_instance_valid(l) and l._step == "row" and l._t > 4.0, 60.0)
		var look := func() -> int: return s.mates.filter(func(o: Dictionary) -> bool:
			var q := s.person(o)
			if q == null or (q.brain as Mate).post.is_empty():
				return false
			return Convoy._rail(v, 1.0).any(func(p: Vector3) -> bool: return p.distance_to((q.brain as Mate).post.at) < 0.3) or Convoy._rail(v, -1.0).any(func(p: Vector3) -> bool: return p.distance_to((q.brain as Mate).post.at) < 0.3)).size()
		# Дело ночью: поднимаются из гамаков в трюме, и дойти до борта надо время.
		await wait(t, func() -> bool: return look.call() >= 2 or not is_instance_valid(l) or l._step != "row", 40.0)
		var gaze: int = look.call()
		t.ok(l.men.size() == 3 and gaze >= 2, "в шлюпке %d, у борта смотрят %d" % [l.men.size(), gaze])
		if is_instance_valid(l):
			await Y._look(t, l.global_position + Vector3(0, 0.6, 0), Vector3(5.0, 3.0, 6.0), "or_boat")
			await Y._look(t, v.global_position + Vector3(0, 3.0, 0), (l.global_position - v.global_position).normalized() * 13.0 + Vector3(0, 3.5, 0), "or_rail")
	G.player.set_physics_process(true)
	G.player.global_position = v.global_transform * (Mate.on_deck(v, Vector3(0, 0, v._len * 0.18)) + Vector3(0, 0.4, 0))
	await wait(t, func() -> bool: return not m in s.mates, 200.0)
	t.ok(not m in s.mates and not s.mates.any(func(o: Dictionary) -> bool: return Exodus.is_sore(o)), "высадили: в команде %d, никто не в обиде" % s.mates.size())
	await wait(t, func() -> bool: return s.boats.is_empty(), 240.0)
	t.ok(s.boats.is_empty() and s.mates.all(func(o: Dictionary) -> bool: return s.person(o) == null or not (s.person(o).brain as Mate).shore), "конвой вернулся на судно, шлюпка поднята")


## Команда встала лагерем: арестанта везут следом на шлюпке, а снимаются - обратно в трюм.
func _anchor(t: Node) -> void:
	await fresh(t, 0)
	var got: Array = await ship(t)
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var c := s.court
	var m: Dictionary = s.mates[3]
	c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	c.cases[0].by = "Лука"
	c.cases[0].told = true
	c.arrest(m)
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 120.0)
	c.sentence(m, "sit", 3)
	# Подогнать судно к берегу: на шлюпках сходят только рядом с ним.
	var shore := Exodus.shore_near(v.global_position, 260.0)
	var to := ((shore - v.global_position) * Vector3(1, 0, 1))
	v.global_position += to.normalized() * maxf(0.0, to.length() - 34.0)
	v.linear_velocity = Vector3.ZERO
	await t.sec(3.0)
	t.ok(G.player.deck == v and not G.player.dead, "судно переставили к берегу, игрок на палубе: до судна %.0f м, %s" % [G.player.global_position.distance_to(v.global_position), "в воде" if G.player.in_water else "сухой"])
	var said := s.command("shore")
	print("    ", said)
	t.ok(s.ashore and m.get("watch", false), "команда на берег, он пока на судне")
	# Борт у самого берега - ведут по сходням, дальше - везут на шлюпке. Под стражей он в обоих случаях.
	var rode: bool = await wait(t, func() -> bool: return loose(m) or of(m) == "boat" or of(m, "how") == "rope", 200.0) and not loose(m)
	t.ok(rode, "вывели на палубу, связали и %s%s" % ["посадили в шлюпку" if of(m) == "boat" else "свели по сходням", "" if rode else ": стража снята, %s" % heard() if loose(m) else ": шаг %s, %s" % [of(m), heard()]])
	await wait(t, func() -> bool: return loose(m) or of(m) == "in" and of(m, "how") == "rope", 200.0)
	if loose(m):
		t.ok(false, "сидит в лагере: стража снята, %s" % heard())
		return
	var q := s.person(m)
	if q == null:
		t.ok(false, "сидит в лагере: человека не видно, шаг %s" % of(m))
		return
	var run := c.convoy.of(m)
	print("    шаг ", m.held, " где ", q.global_position.snappedf(0.1), " вода ", G.world.water_level(q.global_position.x, q.global_position.z), " земля ", G.world.top(q.global_position.x, q.global_position.z), " лагерь ", s.camp.get("at"), " берег ", shore.snappedf(0.1), " шлюпка ", run.boat._step if run and is_instance_valid(run.boat) else "-", " сидит ", q.state, q.tied)
	t.ok(of(m) == "in" and of(m, "how") == "rope" and G.world.water_level(q.global_position.x, q.global_position.z) < -900.0, "сидит в лагере: %s" % word(m))
	await shoot(t, s, m, "or_camp")
	print("    ", s.command("aboard"))
	await wait(t, func() -> bool: return not s.ashore and s.boats.is_empty() and of(m, "how") == "hold" and of(m) == "in", 300.0)
	t.ok(of(m, "how") == "hold" and of(m) == "in" and s.person(m) != null and not s.person(m).tied, "снялись: снова в трюме, развязан: %s" % word(m))


## Судно у причала: сводят по сходням, конвой возвращается сам.
## Дорожка в тысячи метров или с точкой без места не вешает игру: двери ищут кусками и не дальше разумного.
func _doors(t: Node) -> void:
	var a := G.player.global_position
	for way: Array in [[a + Vector3(9000, 0, 9000)], [Vector3.INF, a + Vector3(3, 0, 0)], [Vector3.ONE * NAN]]:
		var w := Trip.walk(PackedVector3Array(way))
		var was := Time.get_ticks_msec()
		w._sane()
		w._find(a)
		var ms := Time.get_ticks_msec() - was
		t.ok(ms < 100 and Array(w.pts).all(func(p: Vector3) -> bool: return p.is_finite()), "двери вдоль дороги найдены за %d мс" % ms)


## Причал - плита на сваях вровень с бортом. x - в какую сторону от борта.
func _slab(rail: Vector3, x: Vector3) -> StaticBody3D:
	var pier := StaticBody3D.new()
	pier.collision_layer = G.LAYER_BUILD
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(12.0, 0.4, 8.0)
	shape.shape = slab
	pier.add_child(shape)
	G.folk.add_child(pier)
	pier.global_transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3(rail.x, maxf(rail.y - 0.6, G.water.level(rail) + 0.35), rail.z) + x * 8.6)
	return pier


## Команда сошла лагерем, а борт стоит у причала: арестанта сводят по сходням. Он ещё не отсидел - и на берегу он под стражей.
func _plank(t: Node) -> void:
	await fresh(t, 0)
	var got: Array = await ship(t)
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var c := s.court
	var m: Dictionary = s.mates[3]
	c.arrest(m)
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 120.0)
	c.sentence(m, "sit", 3)
	var shore := Exodus.shore_near(v.global_position, 260.0)
	var to := ((shore - v.global_position) * Vector3(1, 0, 1))
	v.global_position += to.normalized() * maxf(0.0, to.length() - 34.0)
	v.linear_velocity = Vector3.ZERO
	await t.sec(3.0)
	print("    ", s.command("shore"))
	t.ok(s.ashore and m.get("watch", false) and not loose(m), "команда на берег, он под стражей на судне")
	# Причал ставим, когда шлюпка с командой уже на песке: ей он не мешает, а арестанта поведут по нему.
	await wait(t, func() -> bool: return loose(m) or not s.boats.is_empty() and s.boats.all(func(l: Lighter) -> bool: return l._step == "land"), 200.0, 2.0)
	var side := 1.0 if (v.global_transform.affine_inverse() * shore).x > 0.0 else -1.0
	var x := (v.global_basis.x * Vector3(1, 0, 1)).normalized() * side
	var pier := _slab(v.global_transform * (Convoy._rail(v, side)[4] as Vector3), x)
	await t.sec(0.3)
	t.ok(not Convoy.gangway(v, shore).is_empty(), "сходни есть")
	await wait(t, func() -> bool: return loose(m) or of(m, "how") == "rope", 200.0)
	t.ok(of(m, "how") == "rope", "свели по сходням: %s" % word(m))
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 120.0)
	t.ok(of(m) == "in" and of(m, "how") == "rope" and float(held(m).get("until", 0.0)) > G.sky.time, "и на берегу под стражей: %s" % word(m))
	pier.queue_free()


func _pier(t: Node) -> void:
	await fresh(t, 0)
	var got: Array = await ship(t, "ketch")
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var c := s.court
	var rail: Vector3 = v.global_transform * (Convoy._rail(v, 1.0)[4] as Vector3)
	var x := (v.global_basis.x * Vector3(1, 0, 1)).normalized()
	_slab(rail, x)
	await t.sec(2.0)
	var way := Convoy.gangway(v, rail + x * 9.0)
	t.ok(not way.is_empty() and (way[1] as Vector3).distance_to(rail) < 5.0, "сходни до причала: %s" % [way])
	if way.is_empty():
		print("    борт ", rail, " вода ", G.water.level(rail))
		return
	var m: Dictionary = s.mates[3]
	c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	c.cases[0].by = "Лука"
	c.cases[0].told = true
	c.arrest(m)
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 120.0)
	c.sentence(m, "cast")
	m.held.land = G.arr(rail + x * 9.0)
	await wait(t, func() -> bool: return m.has("held") and of(m) == "out" and of(m, "how") == "rope" or not m in s.mates, 90.0)
	await t.sec(1.2)
	await shoot(t, s, m, "or_gang")
	await wait(t, func() -> bool: return not m in s.mates, 90.0)
	t.ok(not m in s.mates and s.boats.is_empty(), "свели по сходням, шлюпку не трогали")
	await wait(t, func() -> bool: return s.mates.all(func(o: Dictionary) -> bool: return s.person(o) == null or not (s.person(o).brain as Mate).shore), 120.0)
	t.ok(s.mates.all(func(o: Dictionary) -> bool: return s.person(o) == null or not (s.person(o).brain as Mate).shore), "конвой вернулся на судно")


## Капитан без игрока: сам запирает, сам выпускает, присылает весть.
func _captain(t: Node) -> void:
	await fresh(t, 0)
	var got: Array = await ship(t, "ketch")
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var c := s.court
	s.mates[0].cap = true
	var p := v.global_position + Vector3(400, 0, 0)
	G.player.set_physics_process(false)
	G.player.global_position = Vector3(p.x, 12.0, p.z)
	await t.sec(4.0)
	var m: Dictionary = s.mates[3]
	t.ok(s.person(m) == null, "судно далеко, людей не видно")
	c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	c.cases[0].by = "Лука"
	c.cases[0].tell = 0.0
	await t.sec(2.5)
	t.ok(m.has("held") and of(m, "what") == "sit" and of(m, "by") == s.mates[0].name, "капитан запер сам: %s" % (c.book[0].text if not c.book.is_empty() else ""))
	await wait(t, func() -> bool: return loose(m) or of(m) == "in", 90.0)
	t.ok(of(m) == "in", "по часам довели: %s" % word(m))
	G.sky.time = float(held(m).get("until", 0.0)) + 0.01
	await wait(t, func() -> bool: return not m.has("held"), 90.0)
	t.ok(not m.has("held"), "и выпустил: %s" % c.book[0].text)


## Трижды отпустить вора, сутки на дне - и к игроку идёт выборный.
func spoil(t: Node, s: Squad) -> void:
	var c := s.court
	var seen := []
	for i in 3:
		var m: Dictionary = s.mates[2 + i]
		c.deed = {"who": Court.key(m), "k": "steal", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
		c.finish()
		c.cases[0].by = "Лука"
		c.cases[0].told = true
		c.pardon(m)
		m.erase("honest")
		await t.sec(1.2)
		seen.append("%.2f/%d" % [Regard.spirit(s), c.mutiny.stage])
	print("    дух и ступень после каждого раза: ", seen)
	t.ok(c.mutiny.stage == 2 and c.mutiny.balk("log") != "" and c.mutiny.balk("stay") == "", "после третьего раза отказываются от тяжёлой работы: %s" % c.mutiny.balk("log"))


func _riot(t: Node) -> void:
	# Выполнил - улеглось.
	var s: Squad = await fresh(t, 7)
	var c := s.court
	await spoil(t, s)
	G.sky.time += 0.25
	await t.sec(1.5)
	t.ok(c.mutiny.stage == 3 and c.mutiny.ask.what == "punish", "выборный требует: %s" % (c.mutiny.want() if not c.mutiny.ask.is_empty() else "ничего"))
	await wait(t, func() -> bool: return G.hud.name_open == "court", 60.0, 2.0)
	if G.hud.name_open != "court":
		var e := s.person(c.mate(c.mutiny.ask.get("who", "")))
		print("    выборный ", c.mutiny.ask, " ", [e.state, e.global_position.distance_to(G.player.global_position), e._steps.size(), G.hud.name_open, G.player.rest, G.player.deck, G.player.vehicle] if e else "не виден")
	t.ok(G.hud.name_open == "court", "подошёл и сказал сам")
	await t.shot("or_ui_demand")
	G.hud.close()
	var thief := c.mate(c.mutiny.ask.thief)
	for q: Dictionary in c.cases:
		q.shut = false
	c.arrest(thief)
	c.sentence(thief, "sit", 1)
	await t.sec(2.5)
	t.ok(c.mutiny.ask.is_empty() and c.mutiny.stage == 0 and Regard.spirit(s) > 0.35, "наказал - улеглось: дух %.2f" % Regard.spirit(s))
	# Не выполнил - бунт.
	s = await fresh(t, 7)
	c = s.court
	await spoil(t, s)
	G.sky.time += 0.25
	await t.sec(1.5)
	for o: Dictionary in s.mates.slice(1):
		o.stale = 1.6  # кто верен, решает нрав, а нам нужен бунт, где недовольных больше
	var had := s.mates.size()
	var food := s.count("bread")
	var d := s.save()
	var back := Squad.new()
	back.restore(JSON.parse_string(JSON.stringify(d)))
	t.ok(back.court.mutiny.stage == 3 and back.court.mutiny.ask.what == c.mutiny.ask.what, "запись помнит требование")
	G.sky.time = float(c.mutiny.ask.due) + 0.01
	# Костёр у запаса: под стражей ведут к нему.
	var fire := G.fires.make(t.ground(s.depot.x + 1.5, s.depot.z + 2.0), "campfire")
	fire.fuel = 600.0
	fire.rebuild()
	fire.ignite()
	for o: Dictionary in s.mates:
		o.fed = G.sky.time
	await t.sec(3.0)
	print("    ", c.book[0].text)
	if c.mutiny.ask.get("again", false):
		t.ok(s.mates.any(func(o: Dictionary) -> bool: return o.has("held") and o.held.by != ""), "сами связали вора и ждут ответа")
		var tied: Dictionary = s.mates.filter(func(o: Dictionary) -> bool: return o.has("held"))[0]
		c.sentence(tied, "free")
		await t.sec(1.2)
		G.sky.time = maxf(G.sky.time, float(c.mutiny.ask.get("due", G.sky.time))) + 0.01
		await t.sec(3.0)
		print("    ", c.book[0].text)
	var band: Gang.Band = null
	for q in G.folk.gang.list:
		if q.squad.court.outlaw > 0.0:
			band = q
	t.ok(s.mates.size() < had and s.count("bread") < food and band != null and c.mutiny.stage == 0, "бунт: со мной осталось %d из %d, хлеба %d из %d" % [s.mates.size(), had, s.count("bread"), food])
	if band == null:
		return
	var F := G.folk.culprit
	t.ok(Brig.holds(band.squad), "взяли под стражу: %s" % (of(F.me) if not F.me.is_empty() else "нет"))
	if F.me.is_empty():
		return
	await wait(t, func() -> bool: return loose(F.me) or of(F.me) == "lead", 60.0)
	if F.me.is_empty():
		t.ok(false, "велят идти к огню: отпустили раньше, чем увели, %s" % heard())
		return
	var go := band.squad.court.convoy.goal(F.me)
	t.ok(go != Vector3.INF, "велят идти к огню, %s" % ("%.1f м" % go.distance_to(G.player.global_position) if go != Vector3.INF else "а куда - не сказали: шаг %s, %s" % [of(F.me), heard()]))
	if go == Vector3.INF:
		return
	t.ok(fire.lit and go.distance_to(fire.global_position) < 4.0 and go.distance_to(G.player.global_position) > 2.4, "место у костра, %.1f м от огня, а не там, где стою" % go.distance_to(fire.global_position))
	await shoot_me(t, "or_me_led")
	await t.put(go + Vector3(0, 0.4, 0))
	await wait(t, func() -> bool: return loose(F.me) or of(F.me) == "in", 30.0, 1.0)
	t.ok(of(F.me) == "in" and of(F.me, "what") == "sit" and int(held(F.me).get("days", 0.0)) == 2, "сижу под стражей у своих бывших, дней %d" % int(held(F.me).get("days", 0.0)))
	await t.sec(3.0)
	if F.me.is_empty():
		return  # уже сказано провалом выше
	await shoot_me(t, "or_me_held")
	F.me.held.until = G.sky.time - 0.01
	await wait(t, func() -> bool: return F.me.is_empty(), 90.0)
	t.ok(F.me.is_empty() and band.me, "отсидел - отпустили, теперь я у них рядовой")
	band.me = false
	G.sky.time = band.squad.court.outlaw + 0.02
	await t.sec(3.0)
	t.ok(not band in G.folk.gang.list and G.folk.exodus.bands.any(func(q: Dictionary) -> bool: return q.kind == "riot"), "бывшие снялись и ушли жить сами")
	var v: Dictionary = vil
	var rep := int(v.rep)
	Exodus.bitter(v, "riot")
	t.ok(int(v.rep) < rep and G.folk.gossip.acts.any(func(q: Dictionary) -> bool: return q.what == "riot"), "молва: %s, репутация %d, была %d" % [Gossip.WHAT.riot, int(v.rep), rep])
	G.fires.drop(fire)


## Старший выгребает общий запас: дух падает, вернул - отпустило.
func _greed(t: Node) -> void:
	var s: Squad = await fresh(t, 6)
	var c := s.court
	var box := Keep.Pool.new(s, "", G.player.global_position)
	var was := Regard.spirit(s)
	box.take(0, 2)
	await t.sec(1.5)
	t.ok(absf(Regard.spirit(s) - was) < 0.02, "взял два хлеба - никто не в обиде, доля %.2f" % c.share_taken())
	var i := 0
	for q: Dictionary in box.list():
		if q.id == "bread":
			i = box.list().find(q)
	box.take(i, 20)
	await t.sec(1.5)
	var low := Regard.spirit(s)
	t.ok(low < was - 0.1 and c.reasons()[0].contains("запас"), "взял двадцать - дух %.2f, был %.2f: %s" % [low, was, ", ".join(c.reasons())])
	G.sky.time += 1.0
	for o: Dictionary in s.mates:
		o.fed = G.sky.time
	await t.sec(1.5)
	t.ok(Regard.spirit(s) < low - 0.05, "и на другой день не вернул - хуже: %.2f" % Regard.spirit(s))
	box.put({"id": "bread", "n": 22})
	await t.sec(1.5)
	t.ok(c.share_taken() < Court.FAIR and Regard.spirit(s) > low, "вернул - отпустило: %.2f" % Regard.spirit(s))
	# Обобрал дочиста: ступени не нужны, подходят сразу. Вернул - прощают, но один раз.
	s = await fresh(t, 6)
	c = s.court
	box = Keep.Pool.new(s, "", G.player.global_position)
	for id: String in ["bread", "stew"]:
		for q: Dictionary in box.list():
			if q.id == id:
				G.player.bag.gain(box.take(box.list().find(q), int(q.n)))
				break
	await t.sec(1.5)
	t.ok(c.stripped() and not c.mutiny.snap.is_empty(), "унёс всю еду: %s, на ответ %.0f с" % [Court.list_of(c.carried()), float(c.mutiny.snap.get("left", 0.0))])
	for id: String in ["bread", "stew"]:
		box.put({"id": id, "n": G.player.bag.count(id)})
		G.player.bag.take(id, G.player.bag.count(id))
	await t.sec(1.5)
	t.ok(c.mutiny.snap.is_empty() and s.mates.size() == 6 and not Brig.holds(), "вернул - простили: %s" % ", ".join(c.reasons()))
	for id: String in ["bread", "stew"]:
		for q: Dictionary in box.list():
			if q.id == id:
				G.player.bag.gain(box.take(box.list().find(q), int(q.n)))
				break
	await t.sec(1.5)
	t.ok(c.mutiny.snap.get("now", false), "второй раз - ответа не ждут: %s" % c.book[0].text)
	await wait(t, func() -> bool: return Brig.holds(), 60.0, 2.0)
	var F := G.folk.culprit
	t.ok(Brig.holds() and of(F.me, "k") == "steal" and s.mates.size() < 3 and G.player.bag.count("bread") == 0, "не вернул: не старший, под стражей за кражу, со мной %d, хлеба в мешке %d" % [s.mates.size(), G.player.bag.count("bread")])
	if Brig.holds():
		# Ни костра, ни лагеря рядом нет: сажают, где взяли, и говорят об этом.
		for f: Fire in G.fires.list.duplicate():
			if f.global_position.distance_to(G.player.global_position) < 80.0:
				G.fires.drop(f)
		var here := G.player.global_position
		await wait(t, func() -> bool: return loose(F.me) or of(F.me) == "in", 60.0, 2.0)
		t.ok(of(F.me) == "in" and G.vec(held(F.me).get("spot", [0, 0, 0])).distance_to(here) < 1.5 and Array(G.told).any(func(x: String) -> bool: return x.contains("Огня нет, садись тут")), "огня нет - сажают тут же и говорят: шаг %s, %s" % [of(F.me), heard()])
		F.clear()
	for b: Gang.Band in G.folk.gang.list.duplicate():
		if b.squad.court.outlaw > 0.0:
			b.close()
			G.folk.gang.list.erase(b)


func _riot_sea(t: Node) -> void:
	await fresh(t, 0)
	var got: Array = await ship(t)
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var c := s.court
	await spoil(t, s)
	G.sky.time += 0.25
	await t.sec(1.5)
	t.ok(c.mutiny.stage == 3, "требуют: %s" % (c.mutiny.want() if not c.mutiny.ask.is_empty() else "ничего"))
	await wait(t, func() -> bool: return G.hud.name_open == "court", 60.0, 2.0)
	G.hud.close()
	G.sky.time = float(c.mutiny.ask.due) + 0.01
	for o: Dictionary in s.mates:
		o.fed = G.sky.time
	await t.sec(3.0)
	print("    ", c.book[0].text)
	t.ok(not c.mutiny.riot.is_empty() and c.mutiny.riot.kind == "sea" and s.command("go") == c.mutiny.balk("go"), "бунт на судне, приказов не слушают: %s" % s.command("go"))
	if c.mutiny.riot.is_empty():
		return
	await wait(t, func() -> bool: return G.hud.name_open == "court", 40.0, 1.0)
	await t.shot("or_ui_riot")
	G.hud.close()
	if DisplayServer.get_name() != "headless":
		var p := G.player.global_position
		await Y._look(t, p + Vector3(0, 0.8, 0), Vector3(3.2, 3.0, 4.0), "or_riot")
		G.player.set_physics_process(true)
		G.player.global_position = p
	# Уступил: раздал монеты - договорились.
	s.add("coin", 60)
	t.ok(c.mutiny.settle("share") == "" and c.mutiny.riot.is_empty(), "раздал добро - бунт кончился: дух %.2f" % Regard.spirit(s))
	t.ok(s.command("stop") != "" and s.command("stop") != c.mutiny.balk("stop"), "приказы снова слушают")
	# Второй раз: сдался, увели в трюм, прыгнул за борт, а судно ушло к ним насовсем.
	c.moods.clear()
	await spoil(t, s)
	c.mutiny.ask = {"what": "share", "who": Court.key(s.mates[1]), "due": G.sky.time - 0.01, "thief": "", "said": true, "again": false}
	await t.sec(2.5)
	c.mutiny.give_up()
	t.ok(s.mates.any(func(o: Dictionary) -> bool: return o.get("cap", false) and c.mutiny.rebel(o)), "у них свой капитан")
	var F := G.folk.culprit
	t.ok(Brig.holds(s), "взяли под стражу на судне")
	if Brig.holds(s):
		await wait(t, func() -> bool: return loose(F.me) or of(F.me) == "lead", 40.0)
		t.ok(of(F.me) == "lead" and c.convoy.goal(F.me) != Vector3.INF, "меня ведут в трюм, идти самому: %.1f м" % c.convoy.goal(F.me).distance_to(G.player.global_position))
		if c.convoy.goal(F.me) == Vector3.INF:
			print("    ", heard())
			return
		G.player.global_position = c.convoy.goal(F.me) + Vector3(0, 0.2, 0)
		await wait(t, func() -> bool: return F.me.is_empty() or of(F.me) == "in", 20.0, 1.0)
		t.ok(not F.me.is_empty() and of(F.me) == "in" and of(F.me, "what") == "sit", "сижу в трюме, дней %d" % (int(held(F.me).get("days", 0.0)) if not F.me.is_empty() else -1))
		if F.me.is_empty():
			return
		F.me.held.loose = true  # отодвинул засов: см. Culprit.fiddle
		var out := v.global_position + v.global_basis.x * (v._wide * 0.5 + 140.0)
		G.player.global_position = Vector3(out.x, 1.0, out.z)
		await wait(t, func() -> bool: return F.me.is_empty(), 60.0, 1.0)
		t.ok(F.me.is_empty() and s.go, "сбежал, судно уводят")
	await wait(t, func() -> bool: return G.player.deck == null, 20.0, 1.0)
	G.player.set_physics_process(false)
	var men := G.folk.squad.mates.size()
	if not await wait(t, func() -> bool: return c.mutiny.riot.is_empty(), 60.0):
		print("    бунт: ", c.mutiny.riot, " до судна %.0f м, на палубе %s" % [v.global_position.distance_to(G.player.global_position), G.player.deck == v])
	t.ok(is_instance_valid(v) and v.folk != "" and s.mates.is_empty(), "судно у бунтовщиков: %s, верных на берегу %d" % [v.folk, G.folk.squad.mates.size() - men])


## Нрав старшего: поступки роняют дух, люди выбирают другого, а то и игрока.
func _temper(t: Node) -> void:
	var seen := {}
	for i in 400:
		for k in Temper.of({"village": "v%d" % (i % 7), "index": i}):
			seen[k] = int(seen.get(k, 0)) + 1
	t.ok(seen.size() == 6 and seen.values().min() > 25, "нравы: %s" % seen)
	await fresh(t, 0)
	var p := G.player.global_position
	t.ok(G.folk.gang.start(vil, "wander", t.ground(p.x + 12.0, p.z)), "чужой отряд рядом")
	var b: Gang.Band = G.folk.gang.list[-1]
	var s := b.squad
	await t.sec(3.0)
	s.store = {"bread": 20, "coin": 10, "log": 4}
	var old: Dictionary = s.mates[0]
	var c := s.court
	var was := Regard.spirit(s)
	Temper.act(c, old, "skim")
	t.ok(s.count("bread") < 20 and int(old.get("sack", {}).get("bread", 0)) > 0 and Regard.spirit(s) < was, "вожак отгрёб: хлеба %d, дух %.2f, был %.2f" % [s.count("bread"), Regard.spirit(s), was])
	Temper.act(c, old, "wrong")
	var tied := s.mates.filter(func(m: Dictionary) -> bool: return m.has("held"))
	t.ok(tied.size() == 1 and of(tied[0], "by") == old.name, "взял невиновного: %s" % (tied[0].name if not tied.is_empty() else "никого"))
	for i in 14:
		if tied.is_empty() or not tied[0].has("held") or of(tied[0]) == "in":
			break
		await wait(t, func() -> bool: return not tied[0].has("held") or of(tied[0]) == "in", 10.0)
		var run: Convoy.Run = c.convoy.of(tied[0])
		if tied[0].has("held") and of(tied[0]) != "in":
			print("    шаг %s, %.0f с, до места %.1f м, лагерь %s, конвой %s" % [of(tied[0]), run.t, c.at(tied[0]).distance_to(c.convoy.goal(tied[0])), s.camp.get("at", "нет"), run.men.map(func(m: Dictionary) -> String: return "%s %.1f м %s" % [m.name, c.at(m).distance_to(c.at(tied[0])), s.person(m).state if s.person(m) else "нет"])])
	t.ok(not tied.is_empty() and tied[0].has("held") and of(tied[0]) == "in", "свои же увели и стерегут")
	old = s.mates[0]  # пока вели, старшего могли и сменить
	for i in 4:
		Court.seen(s, "wrong", s.mates[2].name)
	c.voted = -9.0
	await t.sec(2.5)
	t.ok(not is_same(s.mates[0], old) and Regard.spirit(s) > Temper.LOW, "выбрали другого: %s вместо %s, дух %.2f" % [s.mates[0].name, old.name, Regard.spirit(s)])
	# Игроку верят больше всех.
	b.me = true
	b.trust = 9
	for i in 6:
		Court.seen(s, "skim", s.mates[2].name)
	var n := s.mates.size()
	var got := Court.vote(s)
	t.ok(got.has("me") and G.folk.squad.mates.size() == n and not b in G.folk.gang.list, "старшим выбрали игрока: людей %d" % G.folk.squad.mates.size())
	# В деревне те же правила.
	Court.seen(vil, "skim", "Марк")
	Court.seen(vil, "wrong", "Марк")
	var low := Temper.spirit(vil)
	var new := Court.vote(vil, {"index": 0})
	t.ok(low < -0.4 and new.has("index") and int(new.index) != 0 and Temper.spirit(vil) > low and Court.vote(vil, {"index": 0}, 5.0).has("me"), "деревня: дух %.2f, выбрали %s, после %.2f" % [low, new.get("name", ""), Temper.spirit(vil)])


## Игрок ломает шалаши своего лагеря: две палки - ворчат, шалаш - дух вниз, второй шалаш - под стражу.
func _wreck(t: Node) -> void:
	var s: Squad = await fresh(t, 6)
	var c := s.court
	for m: Dictionary in s.mates:
		m.job = "own"
	s.store.merge({"log": 40, "stick": 60, "leaf": 80, "fiber": 60}, true)
	print("    ", s.make_camp(s.spot(5.0)))
	await wait(t, func() -> bool: return int(s.camp.huts) >= 2 and s.camp_beds() >= 6, 300.0, 6.0)
	t.ok(int(s.camp.huts) >= 2, "лагерь стоит: шалашей %d, мест %d" % [int(s.camp.huts), s.camp_beds()])
	var of := func(no: int) -> Array: return s.camp_ids().filter(func(id: int) -> bool: return int((G.build.parts[id] as Build.Piece).data.get("tent", 0)) == no and (G.build.parts[id] as Build.Piece).fix == "")
	var rip := func(no: int, n: int) -> void:
		for id: int in of.call(no).slice(0, n):
			if G.build.parts.has(id):
				G.player.acts._wrong(G.build.parts[id])
				G.build.remove(id)
	for o: Dictionary in s.mates:
		o.fed = G.sky.time
	await t.sec(1.5)
	var was := Regard.spirit(s)
	rip.call(1, 1)
	await wait(t, func() -> bool: return Regard.spirit(s) < was, 30.0, 2.0)
	t.ok(Regard.spirit(s) < was and Regard.spirit(s) > was - 0.2 and c.slips.is_empty(), "палка - ворчат: дух %.2f, был %.2f" % [Regard.spirit(s), was])
	rip.call(1, 99)
	await wait(t, func() -> bool: return not c.slips.is_empty(), 60.0, 4.0)
	t.ok(c.slips.size() == 1 and Regard.spirit(s) < was - 0.4 and c.mutiny.snap.is_empty(), "развалил шалаш: дух %.2f, %s" % [Regard.spirit(s), c.book[0].text])
	rip.call(2, 99)
	await wait(t, func() -> bool: return not c.mutiny.snap.is_empty(), 60.0, 4.0)
	t.ok(c.mutiny.snap.get("now", false), "второй шалаш - окружили: %s" % c.book[0].text)
	await wait(t, func() -> bool: return Brig.holds(), 60.0, 2.0)
	t.ok(Brig.holds() and of(G.folk.culprit.me, "k") == "break", "под стражей у нового старшего")
	var d: Dictionary = G.folk.debts.list[-1] if not G.folk.debts.list.is_empty() else {}
	t.ok(d.get("jail", false) and int(d.get("goods", {}).get("log", 0)) == 6 and d.who.get("crew", "") == G.folk.culprit.at, "возместить: %s" % (Debt.sum(d) if not d.is_empty() else "ничего"))
	G.folk.debts.list.clear()
	if Brig.holds():
		G.folk.culprit.clear()
	for b: Gang.Band in G.folk.gang.list.duplicate():
		if b.squad.court.outlaw > 0.0:
			b.close()
			G.folk.gang.list.erase(b)
	# Приказ снять лагерь - не порча; человек, который ломает со зла, - порча.
	s = await fresh(t, 6)
	c = s.court
	for m: Dictionary in s.mates:
		m.job = "own"
	s.store.merge({"log": 40, "stick": 60, "leaf": 80, "fiber": 60}, true)
	s.make_camp(s.spot(5.0))
	await wait(t, func() -> bool: return int(s.camp.huts) >= 1 and s.camp_beds() >= 3, 200.0, 6.0)
	var n: int = of.call(1).size()
	c.deed = {"who": Court.key(s.mates[2]), "k": "break", "step": "go", "t": 0.0, "late": 0.0, "pal": ""}
	c.finish()
	t.ok(of.call(1).size() + of.call(2).size() < n and c.cases[0].k == "break" and c.cases[0].by != "", "%s разнёс угол шалаша: было %d, стало %d, видел %s" % [s.mates[2].name, n, of.call(1).size(), c.cases[0].by])
	# Возместить: выпускают сразу, чинит сам и отдаёт из своей доли.
	var bad: Dictionary = s.mates[2]
	c.cases[0].told = true
	c.arrest(bad)
	var coins := s.count("coin")
	t.ok(c.sentence(bad, "repay") == "" and int(bad.owes.n) > 0, "возместит: %s" % c.book[0].text)
	await wait(t, func() -> bool: return not bad.has("held"), 60.0, 3.0)
	var due := int(bad.owes.n)
	for i in 12:
		if bad.has("owes"):
			G.sky.time += 0.51
			for o: Dictionary in s.mates:
				o.fed = G.sky.time
			await t.sec(1.2)
	t.ok(not bad.has("held") and not bad.has("owes") and s.count("coin") == coins + due and of.call(1).size() + of.call(2).size() >= n, "отпустили, починил, отдал %d монет, палок снова %d" % [due, of.call(1).size()])
	was = Regard.spirit(s)
	s.strike_camp()
	await t.sec(3.0)
	t.ok(c.slips.is_empty() and absf(Regard.spirit(s) - was) < 0.05, "снять лагерь по приказу - никто не в обиде: дух %.2f" % Regard.spirit(s))


func c_(s: Squad) -> String:
	return str(s.court.mutiny.riot.get("step", "нет"))


## Ушёл с частью людей: судно ждёт, пока вдали стоит лагерь. Снял лагерь и не идёт - считают дни, повернул назад - счёт сначала.
func _vigil(t: Node) -> void:
	await fresh(t, 0)
	var far := G.player.global_position
	var got: Array = await ship(t)
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var land := G.folk.squad
	Hold.put(v, "bread", 160)
	for m: Dictionary in s.mates.slice(4):
		s.move(m, land)
	if G.flat(far).distance_to(G.flat(v.global_position)) < 260.0:
		var d := (far - v.global_position) * Vector3(1, 0, 1)
		far = v.global_position + d.normalized() * 420.0
	await t.put(t.ground(far.x, far.z) + Vector3(0, 1.0, 0))
	await t.sec(3.0)
	print("    до судна %.0f м, на нём %d, со мной %d" % [G.flat(v.global_position).distance_to(G.flat(G.player.global_position)), s.mates.size(), land.mates.size()])
	var pass_ := func(days: float) -> void:
		while days > 0.0:
			var k := minf(days, 0.25)
			days -= k
			G.sky.time += k
			for o: Dictionary in land.mates:
				o.fed = G.sky.time
				o.near = G.sky.time
			s.vigil.tick()
			s._envy()
	land.camp = {"at": G.player.global_position, "huts": 1, "ids": [], "fire": true, "lent": false}
	pass_.call(9.0)
	await t.sec(1.5)
	if s.vigil.out.is_empty():
		print("    не ждут: судно %s, ход %s, ведут %s, палуба %s, бунт %s, людей %d" % [is_instance_valid(s.vessel), s.go, v.driven, G.player.deck == v, c_(s), s.mates.size()])
	t.ok(not s.vigil.out.is_empty(), "команда на вахте ожидания")
	if s.vigil.out.is_empty():
		return
	t.ok(s.mates.size() == 4 and is_instance_valid(v) and v.folk == "" and s.vigil.out.camp, "лагерь стоит девять суток - ждут: %s" % s.vigil.note())
	t.ok(s.mates.all(func(m: Dictionary) -> bool: return G.sky.time - float(m.fed) < Squad.MEAL * 2.0 and float(m.get("stale", 0.0)) < 0.6), "едят из трюма: хлеба %d, засиделись на %.2f" % [Hold.count(v, "bread"), float(s.mates[0].get("stale", 0.0))])
	land.camp = {}
	pass_.call(2.25)
	t.ok(s.vigil.out.told and s.mates.size() == 4, "снял лагерь - через два дня весть: %s" % s.vigil.note())
	var p := G.player.global_position
	var back := p.move_toward(v.global_position, 90.0)
	G.player.set_physics_process(false)
	G.player.global_position = Vector3(back.x, p.y, back.z)
	pass_.call(0.25)
	t.ok(not s.vigil.out.told and G.sky.time - float(s.vigil.out.t) < 0.01, "повернул назад - счёт сначала")
	pass_.call(3.25)
	t.ok(s.mates.size() == 4, "три дня - ещё ждут")
	pass_.call(0.75)
	t.ok(s.mates.is_empty() and is_instance_valid(v) and v.folk != "", "не дождались - увели судно: теперь «%s»" % v.folk)
	t.ok(is_equal_approx(Vigil.new(s).term(), Vigil.GONE) and Vigil.GONE > Vigil.LEFT, "без лагеря ждут дольше: %.1f против %.1f" % [Vigil.GONE, Vigil.LEFT])
	G.player.set_physics_process(true)
	for m: Dictionary in land.mates.duplicate():
		land.mates.erase(m)


## Бунт, пока игрок сидит в своей каюте, а дверь на засове: приходят, выбивают дверь и берут.
func _barge(t: Node) -> void:
	await fresh(t, 0)
	var got: Array = await ship(t)
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var c := s.court
	var bed: Build.Piece = null
	for p: Build.Piece in Berth.beds(v):
		if bed == null or p.xf.origin.z > bed.xf.origin.z:
			bed = p
	t.ok(bed != null, "каюта есть: коек %d" % Berth.beds(v).size())
	if bed == null:
		return
	Berth.claim(bed)
	var l := Berth.level_at(v, bed.xf.origin.y)
	var r := Berth.room(l, bed.xf.origin.z)
	var z := clampf(bed.xf.origin.z, float(r[0]) + 0.8, float(r[1]) - 0.8)
	G.player.global_position = v.global_transform * Vector3(-signf(bed.xf.origin.x) * 0.5, float(l.y) + 0.15, z)
	await t.sec(1.0)
	# Все двери этой комнаты закрыты, на той, что нашлась первой, засов изнутри.
	var doors := 0
	for p: Build.Piece in v.parts.duplicate():
		if p.data.get("form", "") != "bulk" or not p.data.get("door", false):
			continue
		for i in Shaped.doors_of(p.data).size():
			var real := Knock.leaf(v, {"x": float(p.data.x), "y0": float(p.data.y0)})
			Knock.swing(real, v, i, false)
			real = Knock.leaf(v, {"x": float(p.data.x), "y0": float(p.data.y0)})
			Knock.lock(real, v, i, 1 if z > p.xf.origin.z else -1)
			doors += 1
	var me := Knock.spot(v)
	t.ok(Berth.private(v, me + Vector3(0, 0.1, 0)) and G.player.deck == v and doors > 0, "сижу в каюте: %s, стены %s, дверей на засове %d" % [me.snapped(Vector3.ONE * 0.1), r, doors])
	c.moods.append({"w": "проверка", "k": -1.4, "t": G.sky.time, "life": 9.0})
	c.mutiny.ask = {"what": "share", "who": Court.key(s.mates[1]), "due": G.sky.time - 0.01, "thief": "", "said": true, "again": false}
	await t.sec(1.5)
	t.ok(c.mutiny.riot.get("kind", "") == "sea", "бунт: %s" % c.book[0].text)
	var far := func() -> float:
		var best := 99.0
		for o: Dictionary in c.mutiny.rebels():
			var q := s.person(o)
			if q and absf(q.global_position.y - G.player.global_position.y) < 1.0:
				best = minf(best, q.global_position.distance_to(G.player.global_position))
		return best
	await wait(t, func() -> bool: return c.mutiny.reached or c.mutiny.riot.get("step", "") != "face", 60.0, 1.0)
	t.ok(c.mutiny.reached and far.call() < 2.2, "пришли в каюту: до ближнего %.1f м, шаг %s" % [far.call(), c.mutiny.riot.get("step", "")])
	var broke := v.parts.filter(func(p: Build.Piece) -> bool: return not (p.data.get("broke", []) as Array).is_empty()).size()
	t.ok(broke > 0, "дверь выбита: %d" % broke)
	await shoot_me(t, "or_barge")
	G.hud.close()
	c.mutiny.give_up()
	await wait(t, func() -> bool: return Brig.holds(s) and of(G.folk.culprit.me) == "lead", 40.0, 2.0)
	t.ok(Brig.holds(s) and of(G.folk.culprit.me) == "lead", "взяли прямо в каюте и ведут в трюм")
	if Brig.holds():
		G.folk.culprit.clear()


# --- кадры


func shoot(t: Node, s: Squad, m: Dictionary, n: String) -> void:
	var q := s.person(m)
	if q == null or DisplayServer.get_name() == "headless":
		return
	await film(t, q, n)


## Снять идущего: камера держится перед ним с той стороны, где его ничто не заслоняет.
func film(t: Node, q: Person, n: String, far := 3.7) -> void:
	var P := G.player
	var was := P.global_position
	P.set_physics_process(false)
	G.hud.visible = false
	var off := Vector3.ZERO
	for i in 10:
		await t.get_tree().physics_frame
		if not is_instance_valid(q):
			break
		var at := q.global_position + Vector3(0, 0.85, 0)
		if i % 5 == 0:
			for a: float in [0.5, -0.5, 1.0, -1.0, 1.7, -1.7, 2.6]:
				off = Basis(Vector3.UP, q._yaw + a) * Vector3(0, 0.75, -far)
				var e := at + off
				if G.ray(at, e, G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty() and not G.folk.people.any(func(o: Person) -> bool: return o != q and is_instance_valid(o) and Geometry3D.get_closest_point_to_segment(o.global_position + Vector3(0, 0.9, 0), at, e).distance_to(o.global_position + Vector3(0, 0.9, 0)) < 0.7 and o.global_position.distance_to(q.global_position) > 0.8):
					break
		var eye := at + off
		P.global_position = eye - Vector3(0, P._eye, 0)
		P.reset_physics_interpolation()
		P.yaw = atan2(off.x, off.z)
		P.pitch = asin(-off.normalized().y)
	await t.shot(n)
	G.hud.visible = true
	P.global_position = was
	P.set_physics_process(true)


## Сам игрок со стороны: его не видно, зато видно конвой.
func shoot_me(t: Node, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var p := G.player.global_position
	await Y._look(t, p + Vector3(0, 0.8, 0), Vector3(2.6, 1.6, 3.4), n)
	G.player.set_physics_process(true)
	G.player.global_position = p


func deck(t: Node, _v: Vehicle, s: Squad, m: Dictionary, n: String) -> void:
	await shoot(t, s, m, n)


func inside(t: Node, v: Vehicle, cell: Dictionary, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var o := v.global_transform * ((cell.at as Vector3) + Vector3(0, 0.75, 0))
	await Y._look(t, o, v.global_basis * Vector3(-float(cell.side) * 2.3, 0.55, 1.5), n)
	G.player.set_physics_process(true)
