extends RefCounted
## Житель и староста. Арг: j - попроситься в жители, доля дел, запас; e - сход: не выбрали и выбрали; o - приказ на амбар при игроке;
## h - запасать лес; f - приказы вдали; a - доверие падает, снимают; l - сложить полномочия, уехать, бунт на судне; s - запись;
## t - торговля пешком; b - судном; p - помощь; w - война, поход, мир; z - суд; g - вынес весь запас; u - экран деревни.

var T: Node
var Y: RefCounted
var E: Elder
var v: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	E = G.folk.elder
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.2
	G.sky.time = 6.36
	for q in G.folk.around(G.player.global_position, 6):
		if v.is_empty() and q.style in ["wood", "stone"] and not q.get("wild", false) and Fate.doom(q) > 90.0:
			v = q
	t.ok(not v.is_empty(), "деревня: %s" % v.get("name", "-"))
	if v.is_empty():
		return
	Ages.hurry(v)
	v.pop = 9
	v.food = 40.0
	await t.put(v.p + Vector3(5, 1.0, 5))
	await t.sec(6.0)
	G.folk._people(v)
	await t.sec(1.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "jesaoltpwzghfbu"
	for k: String in only:
		G.sky.time = floorf(G.sky.time) + 1.38
		G.sky.set_weather("clear", 90.0)
		Engine.time_scale = 1.0
		await t.sec(1.0)
		match k:
			"j":
				await _join()
			"e":
				await _elect()
			"o":
				await _order()
			"h":
				await _hoard()
			"f":
				await _far()
			"a":
				await _angry()
			"l":
				await _leave()
			"s":
				_saved()
			"t":
				await _trade()
			"b":
				await _voyage()
			"p":
				await _aid()
			"w":
				await _war()
			"z":
				await _law()
			"g":
				await _greed()
			"u":
				await _screen()
	Engine.time_scale = 1.0


func _press(root: Node, part: String) -> bool:
	for b: Node in root.find_children("*", "Button", true, false):
		if (b as Button).text.contains(part):
			(b as Button).pressed.emit()
			return true
	return false


func _join() -> void:
	v.rep = 10
	var c := Elder.person(v, Elder.chief(v))
	T.ok(c != null and c.title().contains(Elder.post(v)), "старший на месте: %s" % (c.title() if c else "-"))
	T.ok(E.why_not_join(v) != "", "чужого не берут: %s" % E.why_not_join(v))
	v.rep = 30
	G.hud.open("talk", c)
	await T.sec(0.3)
	var s := G.hud.screen as TalkScreen
	T.ok(_press(s, Lang.t("Попроситься в жители")), "кнопка в разговоре со старшим")
	T.ok(E.lives(v), "ответ: %s" % s._text.text)
	G.hud.close()
	if not E.lives(v):
		return
	T.ok(not (E.me.home as Array).is_empty(), "дом дали: %s" % [E.me.home])
	if not (E.me.home as Array).is_empty():
		T.ok(Elder._tenants(v, G.vec(E.me.home)).is_empty(), "в доме больше никто не живёт")
	T.ok(str(Regard._look()[0]).contains(Lang.t("житель")), "подпись: %s" % Regard._look()[0])
	T.ok(E.ration(v).contains("2") and E.ration(v) == Lang.t("Сегодня ты своё уже получил. Завтра приходи"), "паёк раз в день")
	v.stock["rope"] = 20
	var n := 0
	while E.take(v, "rope") == "" and n < 20:
		n += 1
	T.ok(n >= 2 and n < 9, "из общего дают понемногу: верёвок %d" % n)
	E.me.due = G.sky.time - 0.01
	E._duty(v)
	T.ok(int(E.me.slack) == 1, "без дела напомнили")
	G.folk.thanks(v, 9.0, "stuff")
	E.me.due = G.sky.time - 0.01
	E._duty(v)
	T.ok(int(E.me.slack) == 0 and float(E.me.work) >= 8.0, "помог - зачли: всего %.1f" % float(E.me.work))


func _ready_to_run(rep: int) -> void:
	if not E.lives(v):
		v.rep = 40
		E.join(v)
	v.rep = rep
	E.me.since = G.sky.time - 9.0
	E.me.work = 60.0
	E.me.erase("lost")


func _elect() -> void:
	v.food = 45.0
	_ready_to_run(20)
	T.ok(E.why_not_run(v) != "", "с малым именем сход не соберут: %s" % E.why_not_run(v))
	_ready_to_run(60)
	v.feuds = range(int(v.pop) - 2).map(func(i: int) -> Dictionary: return {"i": i, "k": 1})
	T.ok(E.hope(v) < 0.5, "обиженные против, надежды %.2f" % E.hope(v))
	await _moot(false, "")
	v.erase("feuds")
	_ready_to_run(95)
	T.ok(E.hope(v) > 0.5, "доброму имени верят, надежды %.2f" % E.hope(v))
	await _moot(true, "el_moot")


func _moot(want: bool, shot: String) -> void:
	await T.put((v.fire as Vector3) + Vector3(4.5, 1.0, 0))
	var no := E.run(v)
	T.ok(no == "", "сход созвали %s" % no)
	if no != "":
		return
	var m := E.moot
	Engine.time_scale = 3.0
	for i in 200:
		await T.sec(1.0)
		if m.stage in ["end", "over"]:
			break
	Engine.time_scale = 1.0
	T.ok(m.stage == "end", "собрались и проголосовали: в кругу %d, %s" % [m.men.size(), m.tally()])
	if shot != "":
		await Y._look(T, (v.fire as Vector3) + Vector3(0, 1.2, 0), Vector3(7.5, 3.4, 5.0), shot)
	for i in 30:
		await T.sec(0.5)
		if E.moot == null:
			break
	T.ok(E.moot == null and E.heads(v) == want, "итог: %s" % ("выбрали" if E.heads(v) else "не выбрали"))
	await T.sec(0.5)
	T.ok(not G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and q.brain is Moot.Voter), "разошлись по делам")


func _be_head() -> void:
	if E.heads(v):
		return
	_ready_to_run(95)
	E._win(v)


## Чистая площадка: ни начатого, ни очереди.
func _idle() -> void:
	v.queue = []
	v.stage = ""
	v.erase("tear")
	v.erase("lot")
	v.erase("site")
	E.me.queue = []
	(v.crew as Crew).pile = 0.0


func _order() -> void:
	_be_head()
	_idle()
	v.stock["log"] = 80
	v.stock["block"] = 200
	var no := E.steward.order(v, "barn")
	T.ok(no == "" and E.steward.line(v) == 1, "приказ на амбар принят: %s" % no)
	var raw := Steward.raw_of(v)
	var had := int(v.stock[raw])
	var n := (v.done as Array).count("barn")
	Engine.time_scale = 4.0
	var began := false
	for i in 500:
		await T.sec(1.0)
		if G.sky.hour() > 18.0:
			G.sky.time = floorf(G.sky.time) + 1.3
		v.stock_day = G.sky.day()
		v.food = 45.0
		if not began and v.done[-1] == "barn" and not (v.queue as Array).is_empty():
			began = true
			print("    начали, деталей ", (v.queue as Array).size(), " нужно ", E.steward.cost(v, "barn"))
		if began and i % 40 == 0:
			print("      осталось ", (v.queue as Array).size(), " в куче ", snappedf((v.crew as Crew).pile, 0.1), " на складе ", v.stock.get(raw, 0))
		if began and (v.queue as Array).is_empty() and v.stage == "":
			break
	Engine.time_scale = 1.0
	T.ok(began and (v.done as Array).count("barn") > n and (v.queue as Array).is_empty(), "амбар построили при игроке")
	T.ok(int(v.stock.get(raw, 0)) < had, "материал брали со склада: %d -> %d" % [had, int(v.stock.get(raw, 0))])
	T.ok(Larder.keep(v) > Larder.KEEP, "еды теперь впрок на %.0f дн." % Larder.keep(v))


func _hoard() -> void:
	_be_head()
	_idle()
	E.me.focus = "wood"
	var id := Steward.wood_of(v)
	v.stock[id] = 0
	Engine.time_scale = 4.0
	for i in 400:
		await T.sec(1.0)
		if G.sky.hour() > 18.0:
			G.sky.time = floorf(G.sky.time) + 1.3
		v.work = 0.0
		v.food = 45.0
		if int(v.stock[id]) >= 8:
			break
	Engine.time_scale = 1.0
	T.ok(int(v.stock[id]) >= 8, "лес в запасе: %d" % int(v.stock[id]))
	E.me.focus = "even"


func _far() -> void:
	_be_head()
	_idle()
	E.me.focus = "wood"
	var id := Steward.wood_of(v)
	v.stock[id] = 40
	v.food = 45.0
	var k := "field"
	var no := E.steward.order(v, k)
	T.ok(no == "", "приказ перед уходом: %s %s" % [k, no])
	var n := (v.done as Array).count(k)
	# Приказ услышан, а начать не успели: игрок сразу ушёл.
	E.me.queue = []
	await T.put(v.p + Vector3(420, 30, 420))
	G.player.set_physics_process(false)
	await T.sec(4.0)
	T.ok(not G.folk._live.has(v.id), "игрок далеко")
	E.me.queue = [k]
	v.last = G.sky.time
	G.sky.time += 4.0
	E.me.day = G.sky.day()
	E.note("проверка вести", "ok")
	T.ok(int(E.me.get("unread", 0)) >= 1, "издали весть ждёт")
	G.player.set_physics_process(true)
	await T.put(v.p + Vector3(5, 2.0, 5))
	await T.sec(6.0)
	T.ok((v.done as Array).count(k) > n and (E.me.queue as Array).is_empty(), "без игрока построили: %s, было %d, стало %d" % [k, n, (v.done as Array).count(k)])
	T.ok(int(v.stock[id]) > 40, "и леса запасли: 40 -> %d" % int(v.stock[id]))
	E.me.focus = "even"


func _angry() -> void:
	_be_head()
	v.rep = 45
	v.moods = []
	v.food = 0.0
	v.stock = {}
	for i in 5:
		E._day(v)
	T.ok(E.trust() < Elder.LOW, "голод и пустой склад роняют доверие: %.0f, %s" % [E.trust(), E.reasons().map(func(f: Array) -> String: return f[0])])
	E._press(v)
	T.ok(E.me.has("ask"), "требуют перемен")
	E.me.ask = G.sky.time - 0.01
	await T.put((v.fire as Vector3) + Vector3(4.5, 1.0, 0))
	Engine.time_scale = 3.0
	for i in 160:
		await T.sec(1.0)
		v.food = 0.0
		if not E.me.get("head", false):
			break
	Engine.time_scale = 1.0
	T.ok(not E.me.get("head", false) and E.lives(v), "сход снял, остался жителем")
	v.food = 45.0


func _leave() -> void:
	_be_head()
	v.rep = 70
	E.step_down()
	T.ok(E.lives(v) and not E.heads(v) and int(v.rep) == 70, "сложил полномочия: житель, имя прежнее, старший %s" % Elder.name_at(v, Elder.chief(v)))
	E.leave()
	T.ok(E.me.is_empty() and int(v.rep) == 70, "уехал")
	_be_head()
	E.fallen(G.folk.around(v.p, 3)[-1], "mutiny")
	await T.sec(3.0)
	T.ok(not E.heads(v) and int(v.rep) < 95, "бунт на судне отнимает и деревню: имя %d" % int(v.rep))


func _saved() -> void:
	_be_head()
	E.me.queue = ["well"]
	E.feel("проверка", 2.0)
	var d: Dictionary = bytes_to_var(var_to_bytes(E.save()))
	E.restore({})
	T.ok(not E.lives(v), "чисто")
	E.restore(d)
	T.ok(E.heads(v) and E.me.queue == ["well"] and E.reasons().any(func(f: Array) -> bool: return f[0] == "проверка"), "после загрузки пост, приказы и доверие на месте")


## Сосед, до которого можно дойти.
func _pal(far := 900.0) -> Dictionary:
	for w: Dictionary in E.ties.known(v):
		if G.flat(w.p).distance_to(G.flat(v.p)) < far and not w.has("ebb"):
			if not w.get("ready", false):
				Ages.hurry(w)
			G.folk.war.peace(v, w, 20)
			return w
	return {}


func _sum(w: Dictionary, id: String) -> int:
	return int(v.stock.get(id, 0)) + int(w.stock.get(id, 0))


## Промотать дорогу: путников ведёт запись, а не ходьба.
func _hasten(limit: int, done: Callable) -> void:
	for i in limit:
		await T.sec(0.5)
		for t: Dictionary in G.folk.trek.list:
			if t.has("deal") and float(t.stay) <= 0.0:
				t.camp = false
				t.at = float(t.way) - 11.0
			elif t.has("deal"):
				t.stay = minf(float(t.stay), 0.0005)
		if G.sky.hour() > 17.0:
			G.sky.time = floorf(G.sky.time) + 1.4
		if done.call():
			return


func _trade() -> void:
	_be_head()
	var w := _pal()
	T.ok(not w.is_empty(), "сосед: %s" % w.get("name", "-"))
	if w.is_empty():
		return
	for s: Vehicle in Harbor.ships_of(v):
		s.set_meta("kept", true)
	v.stock = {"rope": 40, "honey": 6}
	w.stock = {"salt": 30}
	v.stock_day = 9999
	w.stock_day = 9999
	v.coins = 100
	w.coins = 200
	var rope := _sum(w, "rope")
	var salt := _sum(w, "salt")
	T.ok(E.ties.trade(v, w, {"rope": 4000}, {}) != "", "сверх сил не нагрузишь: %s" % E.ties.trade(v, w, {"rope": 4000}, {}))
	var no := E.ties.trade(v, w, {"rope": 10}, {"salt": 6})
	T.ok(no == "", "рейс пешком: %s" % no)
	T.ok(E.ties.why_not(v, w) != "", "второй раз не посылают: %s" % E.ties.why_not(v, w))
	await _hasten(120, func() -> bool: return E.ties.wait.is_empty() and not G.folk.trek.list.any(func(t: Dictionary) -> bool: return t.has("deal")))
	T.ok(int(w.stock.get("rope", 0)) > 0 and int(v.stock.get("salt", 0)) == 6, "продали верёвок %d, привезли соли %d" % [int(w.stock.get("rope", 0)), int(v.stock.get("salt", 0))])
	T.ok(_sum(w, "rope") == rope and _sum(w, "salt") == salt and int(v.coins) + int(w.coins) == 300, "товар и монеты сходятся: %d, %d, монет %d + %d" % [_sum(w, "rope"), _sum(w, "salt"), int(v.coins), int(w.coins)])
	T.ok(E.reasons().any(func(f: Array) -> bool: return f[0] == Lang.t("торговля идёт")), "люди довольны торговлей")


func _aid() -> void:
	_be_head()
	var w := _pal()
	if w.is_empty():
		return
	for s: Vehicle in Harbor.ships_of(v):
		s.set_meta("kept", true)
	v.food = 45.0
	v.stock = {"bread": 20, "log": 10}
	w.food = 1.0
	w.rep = 0
	w.erase("wash")
	var was := G.folk.war.value(v, w)
	var no := E.ties.aid(v, w, {"bread": 12})
	T.ok(no == "", "помощь едой: %s" % no)
	await _hasten(120, func() -> bool: return E.ties.wait.is_empty() and not G.folk.trek.list.any(func(t: Dictionary) -> bool: return t.has("deal")))
	T.ok(Larder.food(w) > 5.0 and int(w.rep) > 0, "накормили: порций %.1f, имя там %d" % [Larder.food(w), int(w.rep)])
	T.ok(G.folk.war.value(v, w) > was, "соседи теплее: %d -> %d" % [was, G.folk.war.value(v, w)])
	T.ok(E.ties.aid(v, w, {}) == "", "послали людей на помощь")
	await _hasten(120, func() -> bool: return E.ties.wait.is_empty() and not G.folk.trek.list.any(func(t: Dictionary) -> bool: return t.has("deal")))


func _war() -> void:
	_be_head()
	var w := _pal()
	if w.is_empty():
		return
	v.pop = 12
	v.tier = 3
	w.pop = 4
	w.tier = 0
	T.ok(E.ties.march(v, w) != "", "без объявления в поход не идут")
	T.ok(E.ties.declare(v, w) == "" and G.folk.war.at_war(v, w), "война объявлена")
	T.ok(E.ties.trade(v, w, {"rope": 1}, {}) != "", "с врагом не торгуют")
	T.ok(E.ties.peace(v, w, 0) != "" or not G.folk.war.at_war(v, w), "мира просить рано или согласны")
	if not G.folk.war.at_war(v, w):
		G.folk.war.declare(v, w, "проверка")
	var no := E.ties.march(v, w)
	T.ok(no == "", "поход: %s" % no)
	var trust := E.trust()
	await _hasten(60, func() -> bool: return not G.folk.trek.list.any(func(t: Dictionary) -> bool: return t.has("deal")))
	for i in 60:
		await T.sec(0.5)
		if G.folk.war.raid.is_empty():
			break
	T.ok(w.get("lord", "") == v.id and E.trust() > trust, "победили: %s, доверие %.0f -> %.0f" % [E.ties.regard(v, w), trust, E.trust()])
	w.erase("lord")
	G.folk.war.declare(v, w, "проверка")
	v.erase("peace_at")
	v.coins = 200
	no = E.ties.peace(v, w, 80)
	T.ok(no == "" and not G.folk.war.at_war(v, w), "мир с дарами: %s" % no)
	v.pop = 9


func _law() -> void:
	_be_head()
	T.ok(Law.PLOTS.size() >= 6, "сюжетов %d" % Law.PLOTS.size())
	for k: String in Law.PLOTS:
		T.ok(float(Law.weigh(k, false, "pardon")[0]) > 0.0 and float(Law.weigh(k, false, "jail")[0]) < 0.0 and float(Law.weigh(k, true, "pardon")[0]) * (1.0 if "pardon" in Law.PLOTS[k].fair else -1.0) > 0.0, "%s: по вине хвалят, без вины ругают" % k)
	await T.put((v.fire as Vector3) + Vector3(4.5, 1.0, 0))
	T.ok(E.law.open(v, "axe"), "пришли с тяжбой")
	E.me.case.guilty = true
	await T.sec(8.0)
	T.ok(G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and q.brain is Law.Suitor and q.global_position.distance_to(G.player.global_position) < 8.0), "стоят рядом")
	await Y._look(T, G.player.global_position + Vector3(0, 1.0, 0), Vector3(4.5, 2.4, 3.5), "el_law")
	G.hud.open("village", [v, "law"])
	await T.sec(0.4)
	await T.shot("el_s_law")
	T.ok(_press(G.hud.screen, Lang.t("Расспросить соседей")), "соседей спросили: %s" % E.law.text("c"))
	G.hud.close()
	var trust := E.trust()
	print("    ", E.law.rule(v, "fine"))
	T.ok(E.trust() > trust and E.law.case().is_empty(), "штраф вору по вине: доверие %.0f -> %.0f" % [trust, E.trust()])
	await T.sec(1.0)
	E.law.open(v, "bread")
	E.me.case.guilty = false
	trust = E.trust()
	var n := int(v.pop)
	print("    ", E.law.rule(v, "exile"))
	T.ok(E.trust() < trust and int(v.pop) == n - 1, "изгнал невиновного: доверие %.0f -> %.0f, жителей %d" % [trust, E.trust(), int(v.pop)])
	T.ok(E.law.open(v, "store") and (v.has("prison") or E.law.why_not(v, "jail") != ""), "без острога не посадишь: %s" % E.law.why_not(v, "jail"))
	E.law.rule(v, "work")


func _greed() -> void:
	_be_head()
	E.me.erase("grab")
	v.moods = []
	v.stock = {"rope": 30, "cloth": 6, "bread": 12}
	v.stock_day = 9999
	await T.put((v.fire as Vector3) + Vector3(4.5, 1.0, 0))
	E.take(v, "rope", 5)
	T.ok(E.grabbed() < Elder.ALL and E.trust() <= 56.0, "немного - не беда: %.2f" % E.grabbed())
	E.take(v, "rope", 25)
	E.take(v, "cloth", 6)
	T.ok(E.grabbed() >= Elder.ALL, "вынес почти всё: %.2f" % E.grabbed())
	E._robbery(v)
	T.ok(E.me.has("theft"), "требуют вернуть")
	E.put(v, "cloth", 6)
	E.put(v, "rope", 20)
	E._robbery(v)
	T.ok(not E.me.has("theft") and E.heads(v), "вернул - простили, доверие %.0f" % E.trust())
	E.me.erase("grab")
	E.take(v, "rope", 25)
	E.take(v, "cloth", 6)
	E._robbery(v)
	E.me.theft = G.sky.time - 0.01
	Engine.time_scale = 3.0
	for i in 160:
		await T.sec(1.0)
		if not E.heads(v):
			break
	Engine.time_scale = 1.0
	T.ok(not E.heads(v) and not E.lives(v) and (v.has("banned") or v.has("wanted")), "не вернул - сняли и взяли: имя %d" % int(v.rep))
	v.erase("banned")
	v.erase("wanted")
	G.folk.gossip.acts.clear()


func _voyage() -> void:
	_be_head()
	var w := {}
	for q: Dictionary in E.ties.known(v):
		if w.is_empty() and G.folk._shore(q) and G.folk._shore(v):
			w = q
	if w.is_empty():
		print("    судном не к кому: у деревни %s нет воды или соседа у воды" % v.name)
		return
	print("    плывём в ", w.name, ", судов ", Harbor.ships_of(v).size())


func _screen() -> void:
	_be_head()
	E.me.queue = ["barn", "well"]
	E.note("достроили погреб", "ok")
	E.feel("люди голодают", -6.0)
	E.feel("построили, что задумали", 3.0)
	v.stock.merge({"log": 34, "block": 60, "rope": 12, "honey": 5, "hide": 9, "bread": 14, "cloth": 6}, true)
	await T.sec(1.0)
	for k: String in VillageScreen.PAGES:
		G.hud.open("village", [v, k])
		await T.sec(0.5)
		var s := G.hud.screen as VillageScreen
		T.ok(s != null and s.page == k and s._box.get_child_count() > 0, "раздел «%s»: строк %d" % [VillageScreen.PAGES[k], s._box.get_child_count() if s else 0])
		await T.shot("el_s_" + k)
		G.hud.close()
