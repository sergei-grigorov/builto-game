extends RefCounted
## Казна отряда. Буквы: a - цены и излишки; t - приказ торговать туда и обратно; s - запись посреди похода; h - позвали назад;
## l - лавка: платит казна, себе не забрать, доставка в общий запас; g - пушка к судну у причала; d - пушка в лагерь; e - сделка с борта.

var T: Node
var O: RefCounted
var R: RefCounted
var Q: RefCounted
var P: Player


func run(t: Node, seed_v: int) -> void:
	T = t
	O = load("res://tests/run_orders.gd").new()
	R = load("res://tests/run_freight.gd").new()
	Q = load("res://tests/run_parcel.gd").new()
	await t.begin(seed_v)
	R.T = t
	R.Y = load("res://tests/run_yard.gd").new()
	R.F = G.folk.freight
	P = G.player
	Q.T = t
	Q.R = R
	Q.O = O
	Q.P = P
	Q.K = G.folk.parcel
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "atshldge"
	if only.contains("a") or only.contains("t") or only.contains("s") or only.contains("h") or only.contains("l") or only.contains("d"):
		await _land(only)
	if only.contains("g") or only.contains("e"):
		await _sea(only)


func _land(only: String) -> void:
	var v: Dictionary = {}
	v = load("res://tests/run_towns.gd").alive(9, func(q: Dictionary) -> bool: return q.born and not q.get("town", false))
	await T.put(v.p + Vector3(6, 1.0, 6))
	G.sky.time = floorf(G.sky.time) + 1.36
	await T.sec(6.0)
	(v.queue as Array).clear()
	v.seen = true
	v.rep = 30
	v.coins = 900
	var at := Vector3.INF
	for i in 48:
		var q: Vector3 = v.fire + Vector3(cos(i * 0.6), 0, sin(i * 0.6)) * (90.0 + i)
		q.y = G.world.top(q.x, q.z)
		if at == Vector3.INF and G.world.water_level(q.x, q.z) < -900.0 and Parcel.road(v.fire, q).size() == 2 and absf(q.y - (v.fire as Vector3).y) < 6.0:
			at = q
	var s := G.folk.squad
	s.mates.clear()
	O._hire(s, v, 4)
	s.store.clear()
	T.ok(s.make_camp(at) == "", "лагерь в %.0f м от деревни" % G.flat(at).distance_to(G.flat(v.fire)))
	if s.depot == Vector3.INF:
		s.depot = Parcel.camp_at(s)
	# Дойти и разбить лагерь: до того заняты.
	Engine.time_scale = 4.0
	for i in 200:
		await T.sec(1.0)
		if s.trade._hands().size() >= 3 and s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null and G.flat(s.person(m).global_position).distance_to(G.flat(s.depot)) < 20.0):
			break
	Engine.time_scale = 1.0
	print("    свободны: ", s.trade._hands().size(), " дела: ", s.mates.map(func(m: Dictionary) -> Array: return [m.job, m.get("out", false), m.get("away", false), m.has("held"), m.get("watch", false), m.get("weak", false), s.person(m) != null]))
	if only.contains("a"):
		_sums(v, s)
	if only.contains("t"):
		await _trip(v, s)
	if only.contains("s"):
		await _saved(v, s)
	if only.contains("h"):
		await _called(v, s)
	if only.contains("l"):
		await _shop(v, s)
	if only.contains("d"):
		await _gun_home(v, s)


func _sums(v: Dictionary, s: Squad) -> void:
	s.store = {"bread": 60, "hide": 12, "axe_iron": 6, "coin": 50}
	var x := s.trade.spare(3)
	var eat := ceili((s.mates.size() + 1) * 3 / Squad.MEAL)
	T.ok(int(x.get("bread", 0)) == maxi(0, 60 - eat), "еду на три дня оставляют: из 60 хлебов лишних %d, съедят %d" % [int(x.get("bread", 0)), eat])
	T.ok(int(s.trade.spare(6).get("bread", 0)) < int(x.get("bread", 0)), "больше дней - меньше на продажу")
	T.ok(int(x.get("axe_iron", 0)) == 6 - s.mates.size(), "топор каждому оставляют")
	T.ok(not x.has("coin"), "монеты не товар")
	s.store["plank"] = 40
	T.ok(int(s.trade.spare().get("plank", 0)) == 24, "доски сверх рабочего запаса - лишние: %d" % int(s.trade.spare().get("plank", 0)))
	s.goal = {"id": "plank", "n": 100}
	T.ok(not s.trade.spare().has("plank"), "идёт стройка - материал не продают")
	s.goal = {}
	# Одна и та же вещь: в городе дешевле, в деревне дороже, а на одном месте не наживёшься.
	var town := v.duplicate(true)
	town.town = true
	town.city = true
	var village := v.duplicate(true)
	village.town = false
	for id: String in ["ingot_iron", "cannon", "gunpowder", "cloth"]:
		for q: Dictionary in [town, village]:
			q.stock = {id: 6}
		var ask := Market.ask(town, id, 1)
		var bid := Market.bid(village, id, 1)
		T.ok(Market.ask(town, id, 1) <= Market.ask(village, id, 1) and Market.bid(town, id, 1) <= Market.bid(village, id, 1), "%s: город просит %d и даёт %d, деревня просит %d и даёт %d" % [id, ask, Market.bid(town, id, 1), Market.ask(village, id, 1), bid])
		T.ok(Market.bid(town, id, 1) <= ask and bid <= Market.ask(village, id, 1), "%s: купить и тут же продать - не выгода" % id)
	s.store.clear()


## Смотреть за походом. Возвращает, что видели: состояния, самый длинный скачок старшего.
func _follow(s: Squad, limit: int, stop := Callable()) -> Dictionary:
	var seen := {"jump": 0.0, "sum": {}}
	var was := Vector3.INF
	Engine.time_scale = 3.0
	var clock := G.sky.time
	var v: Dictionary = G.folk.villages.get(s.trade.now.get("v", ""), {})
	var st := ""
	var book := _book(v, s)
	var still := 0.0
	for i in limit:
		# Деревня носит товар и без нас, поэтому счёт берём кадр за кадром: до торга и сразу после.
		var till := G.sky.time + 0.5 / Sky3D.DAY
		while G.sky.time < till and str(s.trade.now.get("st", "")) == st:
			book = _book(v, s)
			await T.get_tree().physics_frame
		if st == "":
			await T.sec(0.5)
		var gone := maxf(1.5, (G.sky.time - clock) * Sky3D.DAY)
		clock = G.sky.time
		if s.trade.now.is_empty():
			break
		var n := s.trade.now
		seen[n.st] = int(seen.get(n.st, 0)) + 1
		# Лагерь охотится, деревня торгует и без нас: сверяем только шаг, на котором сменилось дело.
		var next := _book(v, s)
		if n.st != st:
			seen.sum[n.st] = [book, next, n.duplicate(true)]
			st = n.st
		book = next
		# Меряем самого человека: запись о походе может отстать от него.
		var men: Array = s.trade.men()
		var lead: Person = s.person(men[0]) if not men.is_empty() else null
		var p := lead.global_position if lead else G.vec(n.at)
		if lead and n.st in ["out", "home"]:
			still = 0.0 if was == Vector3.INF or G.flat(p).distance_to(G.flat(was)) > 0.4 else still + gone
			if still > 9.0:
				still = -60.0
				print("      стоит: %s, тревога %s, путь %d, дорожка %d, шагов %d, обход воды %d, запись в %.1f м от него" % [lead.state, lead.alarm.get("do", "-"), lead._path.size(), lead._way.size(), lead._steps.size(), lead._bank.size(), G.flat(p).distance_to(G.flat(G.vec(n.at)))])
		if was != Vector3.INF:
			var d := G.flat(p).distance_to(G.flat(was))
			if d > 5.0:
				print("      шаг %.1f м за %.1f с, человек %s, тревога %s, запись в %.1f м от него" % [d, gone, lead.state if lead else "нет", lead.alarm.get("do", "-") if lead else "-", G.flat(p).distance_to(G.flat(G.vec(n.at)))])
			seen.jump = maxf(seen.jump, d / gone * 1.5)
		was = p
		var who: Array = s.trade.men()
		if not who.is_empty() and s.person(who[0]):
			if s.person(who[0])._load.visible:
				seen.load = true
			seen.near = minf(float(seen.get("near", 1e9)), G.flat(s.person(who[-1]).global_position).distance_to(G.flat(s.person(who[0]).global_position)))
		if G.flat(p).distance_to(G.flat(P.global_position)) > 26.0:
			var c := p + Vector3(5, 0, 5)
			P.global_position = Vector3(c.x, G.world.top(c.x, c.z) + 1.0, c.z)
		if i % 24 == 0:
			print("      ", n.st, " ", snappedf(G.flat(p).distance_to(G.flat(s.depot)), 0.1), " м от запаса, ноша ", n.load, " купили ", n.got, " монет ", n.coin)
		if stop.is_valid() and stop.call():
			break
	Engine.time_scale = 1.0
	print("      видели: ", seen.keys().filter(func(k: Variant) -> bool: return str(k) != "sum").map(func(k: Variant) -> String: return "%s %s" % [k, seen[k]]))
	return seen


## Счёт на этот миг: запас отряда и склад деревни.
func _book(v: Dictionary, s: Squad) -> Dictionary:
	return {"s": s.store.duplicate(), "v": (v.get("stock", {}) as Dictionary).duplicate(), "all": Errand.goods(v), "coins": int(v.get("coins", 0))}


func _trip(v: Dictionary, s: Squad) -> void:
	v.stock = {"rope": 12, "cloth": 6}
	v.coins = 900
	s.store = {"hide": 14, "meat_cooked": 30, "coin": 40}
	var give := s.trade.offer(v)
	T.ok(int(give.get("hide", 0)) > 0, "предлагают продать: %s" % give)
	var sell := {"hide": int(give.get("hide", 0))}
	G.sky.time = floorf(G.sky.time) + 0.96
	T.ok(not s.trade.start(v, sell, {"rope": 4})[0], "ночью не идут")
	G.sky.time = floorf(G.sky.time) + 0.36
	var money := int(v.coins) + s.count("coin")
	var r := s.trade.start(v, sell, {"rope": 4})
	T.ok(r[0], "приказ: %s" % r[1])
	T.ok(not s.trade.start(v, sell, {})[0], "второй поход, пока не вернулись, не начать")
	T.ok(s.trade.men().size() >= 2 and s.mates.size() > s.trade.men().size(), "идут %d из %d" % [s.trade.men().size(), s.mates.size()])
	var seen := await _follow(s, 1400)
	T.ok(seen.has("out") and seen.has("deal") and seen.has("home"), "сходили, поторговали, вернулись")
	T.ok(float(seen.jump) < 7.0, "без скачков: за полторы секунды не больше %.1f м" % seen.jump)
	T.ok(s.trade.now.is_empty() and s.mates.all(func(m: Dictionary) -> bool: return m.job != "trade"), "вернулись к своим делам")
	T.ok(seen.has("load"), "ношу видно в руках")
	if not seen.sum.has("out") or not seen.sum.has("home"):
		return
	var a: Array = seen.sum.out
	T.ok(int(a[0].s.hide) - int(a[1].s.get("hide", 0)) == int(sell.hide) and int(a[0].s.coin) - int(a[1].s.get("coin", 0)) == int(a[2].coin), "взяли из запаса: шкур %d, монет %d" % [int(a[2]["load"].hide), int(a[2].coin)])
	var b: Array = seen.sum.home
	var earn := int(b[2].sold) - int(b[2].spent)
	T.ok(earn != 0 and int(b[2].coin) == int(a[2].coin) + earn and int(b[0].coins) - int(b[1].coins) == earn, "монеты сошлись: продали на %d, купили на %d, у деревни убыло %d" % [int(b[2].sold), int(b[2].spent), int(b[0].coins) - int(b[1].coins)])
	# Деревне нужно двенадцать шкур, и свою охотник мог принести раньше: чего не взяли, несут обратно.
	var left := int((b[2]["load"] as Dictionary).get("hide", 0))
	var rope := int((b[2].got as Dictionary).get("rope", 0))
	T.ok(rope == mini(4, int(b[0].all.get("rope", 0))) and rope > 0, "верёвок купили, сколько просили и сколько было: %d из %d" % [rope, int(b[0].all.get("rope", 0))])
	T.ok(int(b[1].v.get("hide", 0)) - int(b[0].v.get("hide", 0)) == int(sell.hide) - left and left <= int(b[0].v.get("hide", 0)) and int(b[0].all.get("rope", 0)) - int(b[1].all.get("rope", 0)) == rope, "товар перешёл из рук в руки: %s -> %s" % [b[0].v, b[1].v])
	T.ok(s.count("rope") == rope and s.count("coin") == 40 + earn, "в запасе верёвок %d, монет %d" % [s.count("rope"), s.count("coin")])


func _saved(v: Dictionary, s: Squad) -> void:
	v.stock = {"rope": 12}
	s.store = {"hide": 10, "coin": 60}
	G.sky.time = floorf(G.sky.time) + (0.36 if G.sky.hour() < 8.0 else 1.36)
	await T.put(s.depot + Vector3(4, 1.0, 3))
	await T.sec(3.0)
	T.ok(s.trade.start(v, {"hide": 6}, {"rope": 3})[0], "пошли")
	await _follow(s, 500, func() -> bool: return s.trade.now.st == "out" and G.flat(G.vec(s.trade.now.at)).distance_to(G.flat(s.depot)) > 25.0)
	var pos := G.vec(s.trade.now.at)
	T.ok(s.count("hide") == 4, "ноша взята из запаса: осталось %d" % s.count("hide"))
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.trade.save()))
	s.trade.restore(d)
	await T.sec(1.0)
	T.ok(s.trade.now.st == "out" and G.flat(G.vec(s.trade.now.at)).distance_to(G.flat(pos)) < 5.0, "после загрузки они там же, на дороге")
	# Уходим: дальше идут по счёту.
	P.set_physics_process(false)
	P.global_position = pos + Vector3(0, 60, 0) + (s.depot - (v.fire as Vector3)).normalized() * 300.0
	Engine.time_scale = 6.0
	for i in 500:
		await T.sec(0.5)
		if s.trade.now.is_empty():
			break
	Engine.time_scale = 1.0
	T.ok(s.trade.now.is_empty() and s.count("rope") == 3, "без глаз тоже сходили: верёвок %d, монет %d" % [s.count("rope"), s.count("coin")])
	P.set_physics_process(true)
	await T.put(s.depot + Vector3(4, 1.0, 3))


func _called(v: Dictionary, s: Squad) -> void:
	v.stock = {"rope": 12}
	s.store = {"hide": 10, "coin": 60}
	G.sky.time = floorf(G.sky.time) + (0.36 if G.sky.hour() < 8.0 else 1.36)
	for m: Dictionary in s.mates:
		m.fed = G.sky.time  # часы перевели на сутки вперёд, а голодные никуда не пойдут
	await T.put(s.depot + Vector3(4, 1.0, 3))
	await T.sec(3.0)
	var r := s.trade.start(v, {"hide": 6}, {"rope": 3})
	T.ok(r[0], "пошли: %s" % r[1])
	await _follow(s, 500, func() -> bool: return s.trade.now.st == "out" and G.flat(G.vec(s.trade.now.at)).distance_to(G.flat(s.depot)) > 14.0)
	s.trade.turn_back()
	await _follow(s, 500)
	T.ok(s.trade.now.is_empty() and s.count("hide") == 10 and s.count("coin") == 60 and s.count("rope") == 0, "позвали - принесли всё назад")


func _shop(v: Dictionary, s: Squad) -> void:
	G.sky.time = floorf(G.sky.time) + (0.40 if G.sky.hour() < 9.0 else 1.40)
	v.coins = 300
	s.store = {"coin": 200, "hide": 8}
	P.bag.take("coin", P.bag.count("coin"))
	P.bag.gain({"id": "coin", "n": 5})
	var shop: Dictionary = Q._shop(v)
	shop.merge({"k": "goods", "shelf": {"rope": 10, "bread": 10}, "raw": {}}, true)
	v.shops = [shop]
	var S := G.folk.shops
	for i in 120:
		if S.refuse(v, shop) == "":
			break
		await T.sec(1.0)
	T.ok(s in Errand.purses(P.global_position), "казна отряда видна у прилавка")
	var no := S.deal(v, shop, {"rope": 4}, {}, true, 0, s)
	T.ok(no != "" and P.bag.count("rope") == 0 and s.count("coin") == 200, "себе купленное на казну не забрать: %s" % no)
	var items := [{"id": "rope", "n": 4}]
	var fee := Parcel.fee(v, items, {"camp": s})
	no = S.deal(v, shop, {"rope": 4}, {}, false, fee, s)
	T.ok(no == "" and s.count("coin") < 200 and P.bag.count("coin") == 5, "платит казна: осталось %d, свои целы %s" % [s.count("coin"), no])
	T.ok(S.deliver(v, items, {"p": P.global_position}, "bale", true) != "", "к себе домой общее не заказать")
	no = S.deliver(v, items, {"camp": s}, "bale", true)
	T.ok(no == "" and bool(Q.K.list[0].get("common", false)), "заказ общий: %s" % no)
	await T.put(G.vec(Q.K.list[0].shop) + Vector3(4.0, 1.0, 2.0))
	await Q._watch(900, func() -> bool:
		if not Q.K.list.is_empty() and Q.K.list[0].st == "road" and G.flat(G.vec(Q.K.list[0].pos)).distance_to(G.flat(P.global_position)) > 24.0:
			var c := G.vec(Q.K.list[0].pos) + Vector3(5, 0, 5)
			P.global_position = Vector3(c.x, G.world.top(c.x, c.z) + 1.0, c.z)
		return false)
	T.ok(Q.K.list.is_empty() and s.count("rope") == 4 and P.bag.count("rope") == 0, "верёвки легли в общий запас: %d" % s.count("rope"))
	# Пока несли верёвки, отряд жил: шкур могло и прибавиться с охоты, и убавиться. Счёт ведём от того, что есть сейчас.
	var was := s.count("coin")
	s.store["hide"] = maxi(s.count("hide"), 2)
	var hides := s.count("hide")
	no = S.deal(v, shop, {}, {"hide": 2}, true, 0, s)
	T.ok(no != "" or s.count("coin") > was and s.count("hide") == hides - 2, "из запаса продали - монеты в казну: %s монет %d -> %d, шкур %d -> %d" % [no, was, s.count("coin"), hides, s.count("hide")])


func _gun_home(v: Dictionary, s: Squad) -> void:
	G.sky.time = floorf(G.sky.time) + (0.36 if G.sky.hour() < 9.0 else 1.36)
	s.store = {"coin": 10}
	var no := Parcel.send(v, Q._shop(v), [{"id": "cannon", "n": 1}, {"id": "rope", "n": 2}], {"camp": s}, "bale", true)
	T.ok(no == "" and Q.K.list.size() == 2 and Q.K.list.any(func(p: Dictionary) -> bool: return p.pack == "gun"), "пушка едет отдельно от тюка: %s" % no)
	await T.put(G.vec(Q.K.list[0].shop) + Vector3(4.0, 1.0, 2.0))
	await Q._watch(900, func() -> bool:
		if not Q.K.list.is_empty() and Q.K.list[0].st == "road" and G.flat(G.vec(Q.K.list[0].pos)).distance_to(G.flat(P.global_position)) > 24.0:
			var c := G.vec(Q.K.list[0].pos) + Vector3(5, 0, 5)
			P.global_position = Vector3(c.x, G.world.top(c.x, c.z) + 1.0, c.z)
		return false)
	T.ok(s.count("cannon") == 1 and s.count("rope") == 2, "в общем запасе пушка и верёвки")


func _sea(only: String) -> void:
	var w: Dictionary = await R._city()
	if w.is_empty():
		T.ok(false, "город с причалом не нашёлся")
		return
	var s: Vehicle = await R._berth(w, "ketch")
	if s == null:
		return
	Q._man(w, s, 5)
	await T.sec(1.0)
	if only.contains("g"):
		var guns := Lading.Guns.guns(s).size()
		var no := Parcel.send(w, Q._shop(w), [{"id": "cannon", "n": 1}], s, "bale", true)
		T.ok(no == "", "пушка на судно: %s" % no)
		await T.put(G.vec(Q.K.list[0].shop) + Vector3(3.5, 1.0, 1.5))
		var seen: Dictionary = await Q._watch(1500, Callable(), s)  # к судну в стороне от стенки пушку везут плотом, а его сперва вяжут
		T.ok(Q.K.list.is_empty(), "до борта докатили")
		T.ok(int(seen["чужих"]) == 0, "ни один чужой не ступил на борт")
		var here := func() -> int: return Lading.Guns.guns(s).size() - guns + s.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed" and p.data.has("st") and p.data.st.id == "cannon").size()
		Engine.time_scale = 3.0
		for i in 240:
			await T.sec(0.5)
			if here.call() > 0:
				break
		Engine.time_scale = 1.0
		T.ok(here.call() == 1, "пушка на судне, у люка или закреплена: %d" % here.call())
	if only.contains("e"):
		var c := G.folk.crew
		c.store = {"coin": 500}
		P.bag.take("coin", P.bag.count("coin"))
		w.stock = {"rope": 20}
		var no := G.folk.freight.deal(w, s, {}, {"rope": 6}, c)
		T.ok(no == "" and c.count("coin") < 500 and P.bag.count("coin") == 0, "с борта платит казна команды: осталось %d %s" % [c.count("coin"), no])
		if no == "":
			var left := c.count("coin")
			G.folk.freight.cancel(G.folk.freight.of_ship(s))
			await T.sec(1.0)
			T.ok(c.count("coin") > left, "отменили - монеты вернулись в казну: %d" % c.count("coin"))
	s.lost = true
	s.queue_free()

