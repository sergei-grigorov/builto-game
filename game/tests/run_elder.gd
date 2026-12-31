extends RefCounted
## Житель и староста. Арг: j - попроситься в жители, доля дел, запас; e - сход: не выбрали и выбрали; o - приказ на амбар при игроке;
## h - запасать лес; f - приказы вдали; a - доверие падает, снимают; l - сложить полномочия, уехать, бунт на судне; s - запись;
## t - торговля пешком; p - помощь; w - война, поход, мир; z - суд; g - вынес весь запас; u - экран деревни;
## n - судно в путь по портам; k - глава ведёт судно сам, доклад и заход в порт; m - глава в гостях.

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
		if v.is_empty() and q.style in ["wood", "stone"] and not q.get("wild", false) and Fate.doom(q) > 90.0 and Fate.birth(q) == 1:  # у села и спрос с имени другой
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
	var only: String = a[3] if a.size() > 3 else "jesaoltpwzghfumnk"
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
			"n":
				await _tour()
			"k":
				await _helm()
			"m":
				await _guest()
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
	T.ok(not (E.me.home as Array).is_empty() or v.get("want", "") == "house" or v.done[-1] == "house", "дом дали или закладывают: %s" % [E.me.home])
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
	v.feuds = range(int(v.pop) - 2).map(func(i: int) -> Dictionary: return {"i": i, "lvl": 1, "next": 1e9})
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
	if v.has("crew"):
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
	for i in 900:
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


## Пока идёт сделка, в лавках покупают и свои: такие монеты считают отдельно и печатают. Кадр, где расплатилась сама сделка, сюда не идёт:
## ошибку в её расчётах списать на лавку нельзя.
func _purses(w: Dictionary, odd: Dictionary) -> void:
	var a := int(v.coins)
	var b := int(w.coins)
	var deals := []
	var paid := {}
	while odd.run:
		await T.get_tree().physics_frame
		var own := false
		for t: Dictionary in G.folk.trek.list:
			if t.has("deal") and not deals.any(func(d: Dictionary) -> bool: return is_same(d, t.deal)):
				deals.append(t.deal)
		for i in deals.size():
			var c := int(deals[i].get("coins", 0))
			own = own or c != int(paid.get(i, 0))
			paid[i] = c
		var da := int(v.coins) - a
		var db := int(w.coins) - b
		if not own and (da == 0) != (db == 0):
			odd.n = int(odd.n) + da + db
			(odd.bad as Array).append("%s %+d" % [v.name if da != 0 else w.name, da + db])
		a = int(v.coins)
		b = int(w.coins)


func _sum(w: Dictionary, id: String) -> int:
	return _have(v, id) + _have(w, id)


## Сколько этого в деревне: на складе и в лавках, куда со склада носят товар и сырьё.
func _have(w: Dictionary, id: String) -> int:
	var n := int(w.stock.get(id, 0)) + Shops.carried(w, id)
	for shop: Dictionary in w.get("shops", []):
		n += int(shop.get("shelf", {}).get(id, 0)) + int(shop.get("raw", {}).get(id, 0))
	return n


## Промотать дорогу: путников ведёт запись, а не ходьба. Прилавки за это время не обновляются, иначе монеты не сойдутся.
func _hasten(limit: int, done: Callable) -> void:
	for i in limit:
		for w: Dictionary in G.folk.villages.values():
			w.stock_day = G.sky.day()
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
	w.stock = {"beads": 30}  # не соль: её съестная лавка тем временем пускает на солонину, и счёт не сходился
	v.stock_day = G.sky.day()
	w.stock_day = G.sky.day()
	v.coins = 100
	w.coins = 200
	var rope := _sum(w, "rope")
	var beads := _sum(w, "beads")
	var sold := _have(w, "rope")
	var own := _have(v, "beads")
	T.ok(E.ties.trade(v, w, {"rope": 4000}, {}) != "", "сверх сил не нагрузишь: %s" % E.ties.trade(v, w, {"rope": 4000}, {}))
	var no := E.ties.trade(v, w, {"rope": 10}, {"beads": 6})
	T.ok(no == "", "рейс пешком: %s" % no)
	T.ok(E.ties.why_not(v, w) != "", "второй раз не посылают: %s" % E.ties.why_not(v, w))
	var odd := {"run": true, "n": 0, "bad": []}
	_purses(w, odd)
	await _hasten(120, func() -> bool: return E.ties.wait.is_empty() and not G.folk.trek.list.any(func(t: Dictionary) -> bool: return t.has("deal")))
	T.ok(_have(w, "rope") > sold and _have(v, "beads") == own + 6, "продали верёвок %d, привезли ожерелий %d" % [_have(w, "rope") - sold, _have(v, "beads") - own])
	odd.run = false
	print("    монеты со стороны: ", odd.bad)
	T.ok(_sum(w, "rope") == rope and _sum(w, "beads") == beads and int(v.coins) + int(w.coins) == 300 + int(odd.n), "товар и монеты сходятся: %d, %d, монет %d + %d" % [_sum(w, "rope"), _sum(w, "beads"), int(v.coins), int(w.coins)])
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
	G.folk.gossip.acts.clear()  # гонцы с едой рассказали бы и о прежних буквах прогона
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
	w.pop = 6
	w.tier = 0
	T.ok(E.ties.march(v, w) != "", "без объявления в поход не идут")
	T.ok(E.ties.declare(v, w) == "" and G.folk.war.at_war(v, w), "война объявлена")
	T.ok(E.ties.trade(v, w, {"rope": 1}, {}) != "", "с врагом не торгуют")
	T.ok(E.ties.peace(v, w, 0) == "" and G.folk.war.at_war(v, w), "мира просит гонец, до ответа ещё воюем")
	for t: Dictionary in G.folk.trek.list.duplicate():
		if t.has("deal") and t.deal.what == "peace":
			G.folk.trek._drop(t)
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
	print("    после боя: дань %s, пусто %s, жителей %d, войны %s, отношение %d, день %.2f, последний счёт %s" % [w.get("lord", "-"), w.has("empty"), int(w.pop), G.folk.war.wars, G.folk.war.value(v, w), G.sky.time, G.folk.war.when.get(War.key(v, w), "-")])
	T.ok(w.get("lord", "") == v.id and E.trust() > trust, "победили: %s, доверие %.0f -> %.0f" % [E.ties.regard(v, w), trust, E.trust()])
	# Горстка людей не бьётся, а откупается и дальше платит дань.
	w.erase("lord")
	w.pop = 3
	w.coins = 60
	v.coins = 100
	trust = E.trust()
	G.folk.war.declare(v, w, "проверка")
	G.folk.war.strike(v, w)
	await T.sec(0.3)
	print("    откуп: война %s, дань %s, доверие %.2f -> %.2f" % [G.folk.war.at_war(v, w), w.get("lord", "-"), trust, E.trust()])
	T.ok(not G.folk.war.at_war(v, w) and w.get("lord", "") == v.id and int(v.coins) == 120 and int(w.coins) == 40 and E.trust() > trust, "малая деревня откупилась: монет %d и %d, доверие %.0f -> %.0f" % [int(v.coins), int(w.coins), trust, E.trust()])
	w.erase("lord")
	G.folk.war.declare(v, w, "проверка")
	v.erase("peace_at")
	v.coins = 200
	no = E.ties.peace(v, w, 80)
	T.ok(no == "" and int(v.coins) == 120, "гонец понёс дары: %s" % no)
	await _hasten(60, func() -> bool: return not G.folk.trek.list.any(func(t: Dictionary) -> bool: return t.has("deal")))
	T.ok(not G.folk.war.at_war(v, w), "вернулся с миром")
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
	v.stock_day = G.sky.day()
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


var _port_v: Dictionary = {}
var _ship: Vehicle = null


## Деревня у воды, от которой есть ход к соседям, и своё судно у неё на рейде.
var _road: Dictionary = {}  # где судно поставили на рейд


func _harbour() -> bool:
	if is_instance_valid(_ship) and not _port_v.is_empty():
		v = _port_v
		return true
	E.leave_quiet()
	for q: Dictionary in G.folk.around(G.player.global_position, 10):
		if q.get("wild", false) or not G.folk._shore(q) or Fate.doom(q) < 90.0:
			continue
		var c: Dictionary = Shipwright.PLANS.sloop
		var pals := G.folk.around(q.p, 5).filter(func(w: Dictionary) -> bool: return w.id != q.id and G.folk._shore(w) and Fate.doom(w) > 90.0 and G.flat(w.p).distance_to(G.flat(q.p)) < 1100.0 and not Harbor.fairway(Harbor.dock(q, float(c.l)), Harbor.dock(w, float(c.l)), 1.3).is_empty())
		if pals.is_empty():
			continue
		Ages.hurry(q)
		for w: Dictionary in pals.slice(0, 2):
			Ages.hurry(w)
			w.seen = true
			G.folk.war.peace(q, w, 20)
		var spot := G.folk.dockside.place(q, float(c.l), float(c.k), Dockside.DEEP.sloop, "r")
		if spot.is_empty():
			continue
		G.folk.dockside._next[q.id] = 1e9
		v = q
		v.pop = 12
		v.food = 60.0
		v.stay_home = true
		await T.put(Freight.bank_near(v, G.vec(spot.at)) + Vector3(0, 1.4, 0))
		await T.sec(5.0)
		for n: Vehicle in Harbor.ships_of(v):
			n.lost = true
			n.queue_free()
		_road = spot
		_ship = Shipwright.spawn("sloop", Dockside._pose(spot, "sloop"), 3)
		_ship.folk = str(v.id)
		_ship.moored = true
		await T.sec(3.0)
		_port_v = v
		_be_head()
		_idle()
		print("    деревня ", v.name, ", порты ", E.ties.ports(v).map(func(w: Dictionary) -> String: return w.name))
		return true
	T.ok(false, "деревня у воды с соседями у воды")
	return false


## Рейс без ожидания: погрузка по часам, дорога сразу до последней точки.
func _rush(t: Dictionary) -> void:
	var o := G.folk.freight.of_trip(t)
	if o:
		G.folk.freight._clock(o, 9.0)
	# Вдали судно проходит несколько отрезков за шаг: когда сюда заглянули, в дороге могла остаться одна дальняя точка.
	if t.leg in ["out", "home"] and not (t.way as Array).is_empty() and ((t.way as Array).size() > 1 or G.flat(G.vec(t.way[-1])).distance_to(G.flat(_ship.global_position)) > 14.0):
		# Ставим на фарватер перед причалом, а не сбоку: сбоку бывает мель, и дальше оттуда пути нет.
		var from := G.vec(t.way[-2]) if (t.way as Array).size() > 1 else _ship.global_position
		t.way = [t.way[-1]]
		var p := G.vec(t.way[0])
		p += ((from - p) * Vector3(1, 0, 1)).limit_length(9.0)
		_ship.global_position = Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
		t.stuck = 0.0  # сидело на мели там, откуда его переставили
	if t.leg in ["ashore", "stay", "load"]:
		t.t = minf(float(t.t), 0.0)


func _tour() -> void:
	if not await _harbour():
		return
	# К врагам в порт не заходят, а куда мелко, тот порт пропускают: берём мирных с глубокой водой.
	var list := []
	for w: Dictionary in E.ties.ports(v):
		if list.size() < 2 and not G.folk.war.at_war(v, w) and not Harbor.fairway(_ship.global_position, Harbor.dock(w, _ship._len), 1.6).is_empty() and (list.is_empty() or not Harbor.fairway(Harbor.dock(list[0], _ship._len), Harbor.dock(w, _ship._len), 1.6).is_empty()):
			list.append(w)
	v.stock = {"rope": 60, "honey": 20, "log": 12}
	v.stock_day = G.sky.day()
	for w: Dictionary in list:
		w.coins = 200
		w.stock_day = G.sky.day()
	T.ok(E.ties.where(_ship) == Lang.t("у причала"), "судно %s" % E.ties.where(_ship))
	var no := E.ties.tour(v, _ship, list.slice(0, 2).map(func(w: Dictionary) -> String: return str(w.id)), {"rope": 40})
	T.ok(no == "" and int(v.stock.rope) == 20, "в путь: %s" % no)
	var seen := {}
	var coins := int(v.coins)
	G.sky.time = floorf(G.sky.time) + 1.34
	var plan := ""
	for i in 240:
		await T.sec(0.5)
		for q: Dictionary in E.ties.wait:
			var now_ := "%s, дальше %d" % [q.deal.to, (q.deal.get("ports", []) as Array).size()]
			if now_ != plan:
				plan = now_
				print("      ждёт пути в %s; судно свободно %s, на якоре %s, работы у него %d, ищут %s" % [now_, G.folk.harbor._idle(_ship), _ship.moored, G.folk.harbor.jobs.filter(func(j: Dictionary) -> bool: return is_same(j.ship, _ship)).size(), not G.folk.harbor._seek.is_empty()])
		var on := G.folk.harbor.trips.filter(func(t: Dictionary) -> bool: return is_same(t.get("ship"), _ship))
		if not on.is_empty():
			var key := "%s %s" % [on[0].leg, on[0].to if on[0].leg in ["out", "stay"] else ""]
			if not seen.has(key):
				seen[key] = true
				print("      ", E.ties.where(_ship))
			_rush(on[0])
		elif not seen.is_empty():
			break
		if G.sky.hour() > 17.0:
			G.sky.time = floorf(G.sky.time) + 1.34
	var ports := seen.keys().filter(func(k: String) -> bool: return k.begins_with("stay"))
	for t: Dictionary in G.folk.harbor.trips:
		if is_same(t.get("ship"), _ship):
			print("      ещё в рейсе: нога %s, точек %d, до цели %.0f м, ход %.1f, на мели %s, садилось %s, глубина %.1f при нужной %.1f, на якоре %s, окликают %s, остались порты %s" % [t.leg, (t.way as Array).size(), G.flat(G.vec(t.way[0])).distance_to(G.flat(_ship.global_position)) if not (t.way as Array).is_empty() else 0.0, _ship.linear_velocity.length(), t.stuck, t.get("hits", 0), Seaway.depth(_ship.global_position), float(t.need), _ship.moored, t.get("hail", 0.0), (t.get("deal", {}) as Dictionary).get("ports", [])])
	print("      порты по плану: ", list.map(func(w: Dictionary) -> String: return "%s в %.0f м, причал на глубине %.1f, война %s, пуста %s" % [w.name, G.flat(w.p).distance_to(G.flat(v.p)), Seaway.depth(Harbor.dock(w, _ship._len)), G.folk.war.at_war(v, w), w.has("empty")]), ", судну нужно %.1f" % (_ship.draft() + 0.15))
	T.ok(ports.size() == mini(2, list.size()) and not G.folk.harbor.trips.any(func(t: Dictionary) -> bool: return is_same(t.get("ship"), _ship)), "обошло портов %d и вернулось" % ports.size())
	T.ok(int(v.coins) > coins or (v.stock as Dictionary).size() > 3, "с выручкой: монет %d -> %d, на складе %s" % [coins, int(v.coins), v.stock])
	await _unload()
	_ship.moored = true


func _unload() -> void:
	for i in 20:
		var o := G.folk.freight.of_ship(_ship)
		if o == null:
			return
		G.folk.freight._clock(o, 9.0)
		await T.sec(0.3)


func _helm() -> void:
	if not await _harbour():
		return
	await _unload()
	var c0: Dictionary = Shipwright.PLANS.sloop
	var berth := G.folk.dockside.place(v, float(c0.l), float(c0.k), Dockside.DEEP.sloop, "r")
	if berth.is_empty():
		berth = _road  # рейд занимает само это судно, вернувшееся с обхода
	T.ok(not berth.is_empty(), "место для судна есть")
	if berth.is_empty():
		return
	var at := Dockside._pose(berth, "sloop")
	_ship.global_transform = at
	_ship.moored = true
	v.pop = 12
	var dead_ := [0]
	Kin.spy = func(what: String, w: Dictionary, r: Dictionary) -> void:
		if w == v:
			dead_[0] += int(what == "умер")
			print("      %s: %s, №%d, лет %.0f, стало %d" % [what, Kin.full(r) if not r.has("nobody") else "безымянный", int(r.i), Kin.age(r), int(v.pop)])
	await T.put(_ship.global_transform * Mate.on_deck(_ship, Vector3(0, 0, 0.5)) + Vector3(0, 0.4, 0))
	await T.sec(2.0)
	var no := E.voyage.take(v, _ship)
	T.ok(no == "", "принял судно: %s" % no)
	if no != "":
		return
	var c := E.voyage.lent()
	T.ok(c != null and c.vessel == _ship and _ship.folk == "" and int(v.pop) == 12 - c.mates.size() and c.mates[0].get("cap", false), "команда %d, капитан %s, в деревне осталось %d" % [c.mates.size(), c.mates[0].name, int(v.pop)])
	# Отплывают, когда вся команда на борту: люди идут из деревни сами.
	Engine.time_scale = 4.0
	T.ok(await T.till(func() -> bool: return not c.ashore and c.mates.all(func(m: Dictionary) -> bool: return c.person(m) == null or c._aboard(c.person(m))), 90.0), "команда поднялась на борт")
	Engine.time_scale = 1.0
	G.sky.time = floorf(G.sky.time) + 1.34
	T.ok(E.voyage.take(v, _ship) != "", "второй раз не взять")
	var d: Dictionary = bytes_to_var(var_to_bytes(c.save()))
	T.ok(d.loan == str(v.id), "запись помнит, чьё судно")
	# Доклад о порте: ставим судно на фарватер носом к причалу соседа.
	# Порт подальше: у самого дома судно сдают, а нам надо увидеть и отказ.
	var w: Dictionary = E.ties.ports(v)[0]
	for q: Dictionary in E.ties.ports(v):
		if Vector2(v.shore[0], v.shore[1]).distance_to(G.flat(Harbor.dock(q, _ship._len))) > Voyage.HOME + 160.0 and not Harbor.fairway(Harbor.dock(q, _ship._len), _ship.global_position, 1.3).is_empty():
			w = q
			break
	var dock := Harbor.dock(w, _ship._len)
	var from := _ship.global_position
	for q: Vector3 in Harbor.fairway(dock, _ship.global_position, 1.3):
		if q.distance_to(dock) > 60.0 and q.distance_to(dock) < 300.0:
			from = q
	_ship.global_transform = Transform3D(Basis(Vector3.UP, atan2(-(dock.x - from.x), -(dock.z - from.z))), Vector3(from.x, G.world.water_level(from.x, from.z), from.z))
	_ship.linear_velocity = Vector3.ZERO
	G.player.deck = null  # судно переставили сразу: игрока несёт не оно, его ставят сами
	G.player.global_position = _ship.global_transform * Vector3(0, 2.6, 0.5)
	G.player.deck = _ship
	await T.sec(1.5)
	G.player.deck = _ship
	T.ok(Hold.stow(_ship, "bread", 30) == 0 and Hold.count(_ship, "bread") >= 30, "хлеб в трюме: %d" % Hold.count(_ship, "bread"))
	print("    на борту: ", c.mates.map(func(m: Dictionary) -> bool: return c._aboard(c.person(m)) if c.person(m) else true), ", сходят на берег ", c.ashore)
	print("    ", c.command("go"))
	E.voyage._told.clear()
	E.voyage._look()
	# Свободный матрос идёт с этим к главе сам; послать некого - спрашивают с места.
	var told: String = str(G.folk.report.now.get("key", ""))
	T.ok(E.voyage.ask.get("v", "") != "" or told.begins_with("port"), "доклад: %s; порт %s, метров %s" % [told, G.folk.villages.get(E.voyage.ask.get("v", ""), {}).get("name", "-"), E.voyage.ask.get("far")])
	if E.voyage.ask.is_empty():
		G.folk.report._drop()
	else:
		E.voyage.answer(false)
	T.ok(E.voyage.pilot.is_empty() and E.voyage._path.is_empty(), "мимо - значит мимо")
	E.voyage.ask = {"v": w.id, "t": 1.0, "why": "food", "far": 100}
	G.player.deck = _ship
	E.voyage._decide()
	for i in 40:
		await T.sec(0.25)
		if not E.voyage.pilot.is_empty():
			break
	T.ok(not E.voyage.pilot.is_empty(), "глава молчит, а еды мало: капитан сам повёл в порт")
	print("    ", c.command("go"))
	T.ok(E.voyage.pilot.is_empty() and c.go, "старший приказал полный вперёд: капитан больше не правит к порту, судно идёт")
	# Порт под боком: туда не возвращаются и якорь не бросают, а говорят, что люди голодны.
	var far_ := _ship.global_position
	_ship.global_position = Vector3(dock.x, far_.y, dock.z)
	E.voyage.feed(c, w)
	_ship.global_position = far_
	T.ok(E.voyage._path.is_empty() and E.voyage.pilot.is_empty() and c.go and not _ship.moored, "порт рядом: приказ старшего в силе, сказали: %s" % [G.told.slice(-1)])
	E.voyage.put_in(c, w)
	for i in 40:
		await T.sec(0.25)
		if not E.voyage.pilot.is_empty():
			break
	# Протока петляет: путь меряют по дороге рейса, а не по прямой, и времени на него дают по его длине - шестами 0.7 м/с.
	var plan: Array = E.voyage.pilot.get("way", [])
	var far := Voyage._long(_ship.global_position, plan)
	var left := far
	var gone := 0.0  # пройдено по дороге; дорогу могли измерить заново - тогда счёт идёт дальше уже по новой
	var stood := 0.0  # с: сколько ни с места
	var worst := 0.0
	var spot := _ship.global_position
	var turn := _ship.global_rotation.y
	OS.set_environment("BUILTO_HELM", "1")
	if _ship.pilot:
		_ship.pilot._log = true
	Engine.time_scale = 4.0
	for i in int(far / 0.6) + 90:
		await T.sec(1.0)
		G.sky.wind = 0.45
		var now: Array = E.voyage.pilot.get("way", [])
		var rest := Voyage._long(_ship.global_position, now)
		if is_same(now, plan):
			gone += left - rest
		plan = now
		left = rest
		if spot.distance_to(_ship.global_position) > 1.0 or absf(angle_difference(turn, _ship.global_rotation.y)) > 0.25:
			spot = _ship.global_position
			turn = _ship.global_rotation.y
			stood = 0.0
		# Дорогу корпусу ищут по часам, а не по игровому времени: на ускорении эта секунда идёт за четверть.
		stood += 0.25 if E.voyage.holds(c) or _ship.pilot and _ship.pilot.stage in ["wide", "back", "path"] else 1.0  # и пока мир достраивает берег впереди
		worst = maxf(worst, stood)
		if stood > 40.0 or gone > far * 0.5:
			break
		if E.voyage.pilot.is_empty():
			print("      рейс кончился на %d с: велено идти %s, бунт %s, людей %d, на приколе %s, потоплено %s, сел %s, вода %.2f из %.1f, дыр %s, крен %.2f, через борт %s, касается %s, тревога «%s», задача «%s»" % [i, c.go, not c.court.mutiny.riot.is_empty(), c.mates.size(), _ship.moored, _ship.sunk, _ship.stuck, _ship.water, _ship._room, _ship.bilge.holes.slice(0, 3), _ship.global_basis.y.y, Time.get_ticks_msec() - _ship._over < 2000, Pilot.touched(_ship), c.alert, c.task])
			break
		if i % 10 == 0:
			var a: Vector3 = E.voyage.pilot.way[0]
			var act := c.mates.map(func(m: Dictionary) -> String: return "%s %s %s" % [m.role, c.person(m).state if c.person(m) else "нет", (c.person(m).brain as Mate).task if c.person(m) else ""])
			print("      до точки %.0f м из %d, курс %.2f нос %.2f, ход %.1f, паруса %.1f, поднято %s, вода %.2f, люди %s, мель у носа %s, глубина %.1f, осадка %.1f, лоцман %s, ведут %s, отрезков %d" % [G.flat(a - _ship.global_position).length(), E.voyage.pilot.way.size(), c.course, _ship.global_rotation.y, _ship.linear_velocity.length(), c.canvas, _ship.rig.spars.map(func(p: Build.Piece) -> float: return snappedf(p.data.get("up", -1.0), 0.1)), _ship.water, act, c.lee, Seaway.depth(_ship.global_position), _ship.draft(), _ship.pilot.stage if _ship.pilot else "-", _ship.pilot.shove.snappedf(0.1) if _ship.pilot else "-", _ship.pilot.lane.size() if _ship.pilot else 0])
	Engine.time_scale = 1.0
	OS.unset_environment("BUILTO_HELM")
	# Проход бывает занят: чужое судно встало у пристани посреди протоки. Тогда честный исход - якорь и доклад, а не давка; но только если оно там и правда есть.
	var foe := ""
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if E.voyage.barred != "" and o and o != _ship and o._len > 6.0 and o.global_position.distance_to(_ship.global_position) < 35.0:
			foe = "%.0f м, чьё «%s», на якоре %s, в %.0f м" % [o._len, o.folk, o.moored, o.global_position.distance_to(_ship.global_position)]
	if foe != "":
		print("      проход занят: судно ", foe, "; сказали: ", G.told.slice(-2))
	T.ok(foe != "" and _ship.moored or gone > far * 0.5 or _ship.moored and G.flat(_ship.global_position).distance_to(G.flat(dock)) < 30.0, "идёт по дороге рейса: было %.0f м, прошли %.0f, осталось %.0f, на якоре %s, место %s" % [far, gone, left, _ship.moored, _ship.global_position.snappedf(0.1)])
	T.ok(worst < 40.0, "нигде не застряло: дольше всего ни с места %.0f с" % worst)
	var off := Vector2(v.shore[0], v.shore[1]).distance_to(G.flat(_ship.global_position))
	T.ok(off <= Voyage.HOME or E.voyage.give_back() != "", "вдали от дома не вернёшь: до него %.0f м" % off)
	_ship.global_transform = at
	_ship.linear_velocity = Vector3.ZERO
	# Паруса ещё стоят: сперва велят остановиться, на ходу судно не сдать.
	print("    ", c.command("stop"))
	for i in 60:
		await T.sec(1.0)
		if _ship.linear_velocity.length() < 0.8:
			break
	T.ok(_ship.linear_velocity.length() < 1.5, "по приказу встали: ход %.1f, до дома %.0f м" % [_ship.linear_velocity.length(), Vector2(v.shore[0], v.shore[1]).distance_to(G.flat(_ship.global_position))])
	var bread := int(v.stock.get("bread", 0))
	G.sky.time = floorf(G.sky.time) + 1.34  # ночью не разгружают
	print("    перед сдачей в трюме хлеба %d, запас команды %s" % [Hold.count(_ship, "bread"), c.store])
	no = E.voyage.give_back()
	print("    несут: ", G.folk.freight.of_ship(_ship).lots.size() if G.folk.freight.of_ship(_ship) else -1)
	print("    судно в %.1f м от места, развёрнуто на %.2f, у причала %s; команда: %s" % [_ship.global_position.distance_to(at.origin), angle_difference(_ship.global_rotation.y, at.basis.get_euler().y), c.ashore, c.mates.map(func(m: Dictionary) -> String: return "%s №%d" % [m.name, int(m.index)])])
	T.ok(no == "", "сдал судно: %s" % no)
	Engine.time_scale = 4.0
	# Кто был на палубе на глазах, тот и сходит на глазах: по сходням, в шлюпку, вниз в трюм.
	var men_: Array = c.mates.map(func(m: Dictionary) -> Person: return c.person(m))
	var eyes := men_.map(func(_q: Variant) -> bool: return false)
	var last_ := men_.map(func(_q: Variant) -> String: return "")
	var melted := []
	for i in 200:
		await T.sec(0.5)
		for k_ in men_.size():
			var q: Variant = men_[k_]
			if is_instance_valid(q) and not (q as Person).is_queued_for_deletion():
				var at_ := (q as Person).global_position
				eyes[k_] = Brain.seen(at_ + Vector3(0, 1, 0)) and at_.distance_to(G.player.global_position) < 60.0
				last_[k_] = "%s в %.0f м, на судне %s" % [(q as Person).pname, at_.distance_to(G.player.global_position), (_ship.global_transform.affine_inverse() * at_).snapped(Vector3.ONE * 0.1)]
			elif eyes[k_]:
				eyes[k_] = false
				melted.append(last_[k_])
		await T.sec(0.5)
		if E.voyage._home.is_empty() and G.folk.freight.of_ship(_ship) == null and men_.all(func(q: Variant) -> bool: return not is_instance_valid(q) or not (q as Person).brain is Boarding.Rest):
			break
		if i % 20 == 19:
			var o_ := G.folk.freight.of_ship(_ship)
			print("      %d с: сходят %s; груз %s, носят %s, судно в %.1f м" % [i, E.voyage._home.get("crew", c).mates.map(func(m: Dictionary) -> String: return "%s %s в %.0f м" % [m.name, c.person(m).state, c.person(m).global_position.distance_to(_ship.global_position)] if c.person(m) else "%s не виден" % m.name), o_.lots.map(func(l: Dictionary) -> String: return "%s %d %s" % [l.id, int(l.n), l.at]) if o_ else "весь", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain != null and (q as Person).brain.get("stow") != null).map(func(q: Person) -> String: return "%s в %.0f м" % [q.state, q.global_position.distance_to(_ship.global_position)]), _ship.global_position.distance_to(at.origin)])
	Engine.time_scale = 1.0
	Kin.spy = Callable()
	var last := G.folk.freight.of_ship(_ship)
	print("    после сдачи: час %.1f, заказ %s, склад %s" % [G.sky.hour(), last.lots.map(func(l: Dictionary) -> Dictionary: return l.duplicate()) if last else "закрыт", v.stock])
	T.ok(melted.is_empty(), "никто не растаял на глазах: %s" % [melted])
	T.ok(_ship.folk == str(v.id) and int(v.pop) >= 12 - int(dead_[0]) and c.mates.is_empty(), "люди сошли на берег: в деревне снова %d, умерло за эти дни %d" % [int(v.pop), int(dead_[0])])  # кто-то мог и поселиться
	T.ok(int(v.stock.get("bread", 0)) > bread, "хлеб из трюма вынесли на склад: %d -> %d" % [bread, int(v.stock.get("bread", 0))])


func _guest() -> void:
	_be_head()
	var w := _pal()
	if w.is_empty():
		return
	w.pop = 8
	w.food = 40.0
	w.rep = 5
	w.erase("host_at")
	E.voyage.guest = {}
	await T.put(w.p + Vector3(5, 2.0, 5))
	for i in 20:
		await T.sec(1.0)
		if not E.voyage.guest.is_empty():
			break
	var g := E.voyage.guest
	T.ok(g.get("v", "") == w.id, "в деревне %s встретили" % w.name)
	T.ok(not (g.get("home", []) as Array).is_empty() and E.at_home(G.vec(g.home)), "дали дом")
	T.ok(int(w.rep) >= 5, "имя не пострадало: %d" % int(w.rep))
	await T.put(v.p + Vector3(5, 2.0, 5))
	await T.sec(4.0)
