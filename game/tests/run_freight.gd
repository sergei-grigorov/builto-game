extends RefCounted
## Торговля с судна и живая перевозка. Арг: e - оценка ходок, p - цены, q - у причала города, r - на рейде у деревни без лодок,
## c - отмена посреди дела, s - запись посреди дела, g - судно ушло, h - тяжёлое на стропах сквозь люк брига.

var T: Node
var Y: RefCounted
var F: Freight


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	F = G.folk.freight
	G.folk.shops._slow = 1e9  # жители сами покупают у прилавка и носят туда со склада: здесь считаем только нашу торговлю
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "epqrcsgh"
	if only.contains("e"):
		_reckon()
	if only.contains("q") or only.contains("p") or only.contains("c") or only.contains("s") or only.contains("h"):
		var w := await _city()
		if not w.is_empty():
			if only.contains("h"):
				await _heavy(w)
			var s: Vehicle = await _berth(w, "ketch") if only.contains("q") or only.contains("p") or only.contains("c") or only.contains("s") else null
			if s:
				if only.contains("p"):
					_prices(w, s)
				if only.contains("q"):
					await _quay(w, s)
				if only.contains("c"):
					await _cancel(w, s)
				if only.contains("s"):
					await _saved(w, s)
				s.lost = true
				s.queue_free()
	if only.contains("r") or only.contains("g"):
		await _road(only)


## Мало груза - возят тем, что есть. Полный трюм на две лодки - вяжут плоты, ровно столько, чтобы уложиться.
func _reckon() -> void:
	var small := Freight.reckon(120.0, 60.0, [220.0, 220.0], 90.0, 4)
	print("    мало груза: ", small, " - ", Freight.tell(small))
	T.ok(int(small.build) == 0 and int(small.trips) == 1, "три ноши: одна ходка, ничего не строят")
	var mid := Freight.reckon(1200.0, 300.0, [220.0, 220.0], 60.0, 4)
	print("    середина: ", mid, " - ", Freight.tell(mid))
	T.ok(int(mid.build) == 0 and int(mid.trips) == 6 and int(mid.each) <= Freight.TRIPS, "шесть ходок двумя лодками: терпимо, не строят")
	var full := Freight.reckon(4200.0, 0.0, [220.0, 220.0], 90.0, 6)
	print("    полный трюм: ", full, " - ", Freight.tell(full))
	T.ok(int(full.build) > 0, "полный трюм и две лодки: вяжут ещё %d" % int(full.build))
	var less := Freight._rounds(4200.0, 0.0, [220.0, 220.0], int(full.build) - 1, 90.0, 6)
	T.ok(int(less.each) > Freight.TRIPS or float(less.hours) > Freight.HOURS, "на один плот меньше - уже не уложиться: ходок на лодку %d, часов %.1f" % [int(less.each), float(less.hours)])
	var none := Freight.reckon(100.0, 0.0, [], 80.0, 2)
	print("    лодок нет: ", none, " - ", Freight.tell(none))
	T.ok(int(none.build) == 1, "лодок нет вовсе: вяжут один плот")
	T.ok(absf(Freight.shift(3.0, 4.0) - (Freight.DUSK - Freight.DAWN) / 24.0) < 0.001 and Freight.shift(3.9, 4.1) == 0.0, "ночью не возят")


func _city() -> Dictionary:
	var K := G.folk
	K.era = {"brick": true, "iron": true, "tiles": true, "ship": true, "hull1": true, "hull2": true, "hull3": true, "hull4": true, "sail": true}
	var w := {}
	for q in K.around(G.player.global_position, 8):
		if w.is_empty() and q.style in ["wood", "stone"] and K._shore(q) and Harbor.water(q, 16.0) > 1.4 and not Port.scout(K._port_job(q)).is_empty():
			w = q
	T.ok(not w.is_empty(), "место: %s" % w.get("name", "-"))
	if w.is_empty():
		return w
	K.dockside._next[w.id] = 1e9  # чужие суда сейчас только мешают
	Ages.hurry(w)
	w.town = true
	w.city = true
	w.pop = 24
	w.rep = 20
	await T.put(w.p + Vector3(5, 1.0, 5))
	await T.sec(5.0)
	(w.queue as Array).clear()
	K.force = "port"
	K._start_next(w)
	K.force = ""
	K._finish(w)
	K.built(w)
	await T.sec(1.0)
	T.ok(w.has("port") and not (w.port as Dictionary).is_empty(), "порт построен")
	return w


## Судно игрока у причала, в трюме товар.
func _berth(w: Dictionary, plan: String, only := "b") -> Vehicle:
	var c: Dictionary = Shipwright.PLANS[plan]
	var spot := G.folk.dockside.place(w, float(c.l), float(c.k), Dockside.DEEP[plan], only)
	if spot.is_empty():
		var p := Dockside._port(w)
		print("    нужно длина ", c.l, " ширина ", c.k, " глубина ", Dockside.DEEP[plan], ", заняты ", G.folk.dockside.ships_at(w.id).size() + G.folk.dockside.far_at(w.id).size(), ", причалы ", (p.get("berths", []) as Array).map(func(q: Dictionary) -> String: return "глубина %.1f длина %.1f" % [float(q.deep), float(q.l)]))
	T.ok(not spot.is_empty(), "%s: место %s" % [plan, spot.get("slot", "-")])
	if spot.is_empty():
		return null
	var at := Dockside._pose(spot, plan)
	await T.put(Freight.bank_near(w, at.origin) + Vector3(0, 1.2, 0))
	await T.sec(4.0)
	# Лодки порта появляются, когда игрок рядом: место выбираем ещё раз, иначе корпус встал бы поверх чужой лодки.
	spot = G.folk.dockside.place(w, float(c.l), float(c.k), Dockside.DEEP[plan], only)
	T.ok(not spot.is_empty(), "%s: место на глазах %s" % [plan, spot.get("slot", "-")])
	if spot.is_empty():
		return null
	at = Dockside._pose(spot, plan)
	var s := Shipwright.spawn(plan, at, 3)
	s.moored = true
	await T.sec(4.0)
	for q in s.rig.spars:
		q.data.up = 0.0
	return s


## Всё добро и все монеты: игрок, судно, склад, заказ.
func _count(w: Dictionary, s: Vehicle) -> Dictionary:
	var out := {}
	var add := func(id: String, n: int) -> void: out[id] = int(out.get(id, 0)) + n
	for j: Dictionary in G.folk.beach._jobs.values():
		if j.v == w.id:
			(j.back as Callable).call()  # что рабочие берега несут в руках, кладут назад: иначе его не видно ни там, ни там
	for id: String in w.stock:
		add.call(id, int(w.stock[id]))
	for id: String in ["rope", "salt", "honey", "plank", "cloth", "ingot_iron"]:
		add.call(id, Shops.carried(w, id))
	for shop: Dictionary in w.get("shops", []):
		for id: String in shop.get("shelf", {}):
			add.call(id, int(shop.shelf[id]))
	for st: Dictionary in Hold.boxes(s) if is_instance_valid(s) else []:
		for q: Dictionary in st.get("load", []):
			add.call(q.id, int(q.get("n", 1)))
	for q in G.player.bag.slots:
		if not q.is_empty() and q.id != "coin":
			add.call(q.id, int(q.n))
	for k: Dictionary in (w.get("beach", {}) as Dictionary).get("spots", []):
		if k.k == "box":
			for b: Array in k.got:
				if b[2] == "s":
					add.call(b[0], int(b[1]))
	var coins := G.player.bag.count("coin") + int(w.coins) + int(w.get("kept", 0))
	for o in F.orders:
		if is_same(o.v, w):
			coins += o.purse
			for l: Dictionary in o.lots:
				# Товар, который ещё не отдали со склада или уже сняли с судна, числится за заказом.
				if not l.get("done", false) and (l["in"] or l.at in ["deck", "boat", "shore"]):
					add.call(l.id, int(l.n))
	for id: String in out.keys():
		if out[id] == 0:
			out.erase(id)
	out["монеты"] = coins
	return out


func _same(a: Dictionary, b: Dictionary, what: String) -> void:
	var bad := {}
	# Только то, чем торгуют: еду жители едят, шкуры приносят охотники, брёвна уходят на плоты и возвращаются.
	for id: String in ["rope", "salt", "honey", "plank", "cloth", "ingot_iron", "монеты"]:
		if int(a.get(id, 0)) != int(b.get(id, 0)):
			bad[id] = [int(a.get(id, 0)), int(b.get(id, 0))]
	T.ok(bad.is_empty(), "%s: сумма товара и монет сходится %s" % [what, bad if not bad.is_empty() else ""])
	if not bad.is_empty():
		for o: Freight.Order in F.orders:
			print("      заказ ", o.trip.get("st", "свой"), " ", o.lots.map(func(l: Dictionary) -> String: return "%s %d %s" % [l.id, int(l.n), l.at]))
		for v: Dictionary in G.folk.villages.values():
			if v.has("shops"):
				print("      лавки ", v.name, " ", (v.shops as Array).map(func(k: Dictionary) -> Array: return [k.k, k.get("shelf", {}), k.get("raw", {}), k.get("last", 0.0)]), " склад ", v.get("stock", {}))
			if v.has("beach"):
				print("      берег ", v.name, " ", (v.beach.spots as Array).filter(func(k: Dictionary) -> bool: return k.k == "box").map(func(k: Dictionary) -> Array: return k.got))


func _prices(w: Dictionary, s: Vehicle) -> void:
	w.stock = {"plank": 4, "salt": 40, "rope": 6}
	var dear := Market.ask(w, "plank", 1) * 1.0
	T.ok(Market._dear(w, "plank", 2.0) > 1.0 and Market._dear(w, "salt", 200.0) < 1.0, "нехватка дороже (%.2f), избыток дешевле (%.2f)" % [Market._dear(w, "plank", 2.0), Market._dear(w, "salt", 200.0)])
	w.rep = 100
	var good := Market.ask(w, "salt", 20)
	w.rep = -15
	var foul := Market.ask(w, "salt", 20)
	T.ok(good < foul, "доброе имя сбавляет цену: %d против %d" % [good, foul])
	w.rep = 100
	var gain := 0
	for id: String in ["rope", "salt", "plank", "honey", "ingot_iron", "glass"]:
		for n: int in [1, 5, 20]:
			w.stock[id] = 40
			var buy := Market.ask(w, id, n)
			w.stock[id] = 40 - n
			gain = maxi(gain, Market.bid(w, id, n) - buy)
	T.ok(gain <= 0, "купить и тут же продать без выгоды: %d" % gain)
	w.rep = 20
	w.stock = {"rope": 6}
	w.rep = -30
	T.ok(F.refuse(w, s) != "", "недруга гонят: %s" % F.refuse(w, s))
	w.rep = 20
	T.ok(F.refuse(w, s) == "", "своему рады: %s" % F.refuse(w, s))
	T.ok(Freight.ship_at(w) == s and is_same(Freight.port_near(s), w), "судно видят из порта, порт с судна")
	G.player.bag.take("coin", G.player.bag.count("coin"))
	T.ok(F.deal(w, s, {}, {"rope": 6}).contains(Lang.t("Не хватает монет: %d. Добавь товара на обмен").get_slice("%", 0)), "без монет не купить")
	T.ok(F.deal(w, s, {"cloth": 5}, {}) != "", "чего нет на судне, не продать: %s" % F.deal(w, s, {"cloth": 5}, {}))
	print("    ", dear)


## Чужие суда со своим товаром сюда не заходят: их торговля сбила бы счёт. Те, что в пути, поворачивают, начатое ими забывают.
func _alone(w: Dictionary, fresh := false) -> void:
	var D := G.folk.dockside
	var H := G.folk.harbor
	D._next[w.id] = 1e9
	for shop: Dictionary in w.get("shops", []):
		shop.raw = {}  # из сырья мастер свил бы новых верёвок, и счёт не сошёлся бы
		shop.erase("job")
	D.far.assign(D.far.filter(func(t: Dictionary) -> bool: return t.to != w.id))
	for t: Dictionary in H.trips.duplicate():
		if t.to != w.id and t.from != w.id:
			continue
		var o := F.of_trip(t)
		if o and not fresh:
			print("      чужой заказ посреди счёта: ", o.lots.map(func(l: Dictionary) -> String: return "%s %d %s" % [l.id, int(l.n), l.at]))
		if o:
			F._rest(o)
			F.orders.erase(o)
		H.trips.erase(t)
		H._crew_off(t)
		if is_instance_valid(t.ship) and t.get("tramp", false):
			(t.ship as Vehicle).lost = true
			(t.ship as Vehicle).queue_free()


## Пройти заказ до конца, запоминая, где видели груз.
func _watch(o: Freight.Order, w: Dictionary, limit: int, stop := Callable()) -> Dictionary:
	var seen := {}
	Engine.time_scale = 4.0
	var last := -1
	var idle := 0
	for i in limit:
		await T.sec(2.0)
		_alone(w)
		var now: int = o.lots.map(func(l: Dictionary) -> int: return hash([l.at, l.get("done", false)])).hash()
		idle = idle + 1 if now == last else 0
		last = now
		if idle > 0 and idle % 40 == 0:
			for j: Dictionary in F._jobs.values():
				if is_instance_valid(j.q):
					var q: Person = j.q
					var st: Dictionary = q._steps[0] if not q._steps.is_empty() else {}
					print("      СТОИТ ", "чужой заказ " if j.o != o else "", j.kind, " ", j.lot.get("id", "-"), " где ", q.global_position.snappedf(0.1), " state ", q.state, " шагов ", q._steps.size(), " цель ", st.get("go"), " r ", st.get("r"), " on ", q._on, " left ", snappedf(q._left, 0.1), " берегом ", q._bank, " ", st.has("ride"), " вес ", j.lot.get("kg"), " мозг ", q.brain != null)
			print("      сходни ", o.foot, o.root, " куча ", o.pile.origin, " игрок ", G.player.global_position)
			for q: Freight.Order in F.orders:
				print("      заказ ", "этот" if q == o else "другой", " ", q.trip.get("st", "-"), " ", F.note(q).get_slice("\n", 1), " занято ", q.lots.map(func(l: Dictionary) -> String: return "%s:%s%s%s" % [l.id, l.at, "+" if l.get("done", false) else "", "!" if int(l.get("busy", 0)) != 0 else ""]))
			if idle == 40:
				for j: Dictionary in F._jobs.values():
					if not is_instance_valid(j.q):
						continue
					var q: Person = j.q
					print("      СЛЕД ", j.kind, " склад ", Beach.store(w), " огонь ", w.fire)
					for k in 90:
						await T.get_tree().physics_frame
						if k % 6 == 0 and is_instance_valid(q):
							print("        ", q.global_position.snappedf(0.01), " шагов ", q._steps.size(), " on ", q._on, " left ", snappedf(q._left, 0.01), " way ", q._way.size(), " ", q.state, " даль ", snappedf(q.global_position.distance_to(G.player.global_position), 0.1), " земля ", G.terrain.loaded(q.global_position))
					break
		if G.sky.hour() > 18.5:
			G.sky.time = floorf(G.sky.time) + 1.27  # не ждём ночи
			o.last = G.sky.time
		w.stock_day = G.sky.day()  # прилавок не обновится посреди дела
		for l: Dictionary in o.lots:
			if not l.get("done", false):
				seen[l.at] = int(seen.get(l.at, 0)) + 1
				if l.get("held", false):
					seen.held = int(seen.get("held", 0)) + 1
				if l.has("sling"):
					seen.sling = int(seen.get("sling", 0)) + 1
		for j: Dictionary in F._jobs.values():
			if is_instance_valid(j.q) and (j.q as Person).global_position.y < Dockside.pave((j.q as Person).global_position) - 1.0:
				seen["под мостовой"] = "%s %s" % [(j.q as Person).pname, (j.q as Person).global_position.snappedf(0.1)]
		for f: Variant in o.ferries:
			if is_instance_valid(f):
				seen["лодка " + (f as Ferry)._step] = int(seen.get("лодка " + (f as Ferry)._step, 0)) + 1
		if i % 15 == 0:
			print("      ", F.note(o).get_slice("\n", 1), " | людей ", F._jobs.values().map(func(j: Dictionary) -> String: return j.kind), " лодок ", o.ferries.map(func(f: Variant) -> String: return (f as Ferry)._step if is_instance_valid(f) else "-"), " палуба ", o.hands, " вяжут ", o.build, " берег ", o.land, " море ", o.sea)
		if stop.is_valid() and stop.call() or o.over:
			break
	Engine.time_scale = 1.0
	print("      видели: ", seen)
	return seen


func _fill(w: Dictionary, s: Vehicle) -> void:
	_alone(w, true)
	for j: Dictionary in G.folk.beach._jobs.values():
		if is_instance_valid(j.q):
			(j.q as Person)._drop_steps()
		(j.back as Callable).call()
	G.folk.beach._jobs.clear()
	w.stock_day = G.sky.day()
	w.stock = {"rope": 30, "salt": 24, "honey": 10, "plank": 40, "bread": 12}
	w.coins = 400
	w.food = 6.0
	w.sailed = 1e9  # своё судно деревня с этим же товаром пока не шлёт: он ушёл бы мимо счёта
	if w.has("beach"):
		w.beach.spots = []  # береговой склад деревни сам берёт с прилавка: здесь он мешал бы счёту
	Hold.stow(s, "cloth", 18)
	Hold.stow(s, "ingot_iron", 12)
	Hold.stow(s, "log", 6)
	G.player.bag.take("coin", G.player.bag.count("coin"))
	T.give("coin", 200)


func _quay(w: Dictionary, s: Vehicle) -> void:
	_fill(w, s)
	var was := _count(w, s)
	var b := Freight.berth(w, s)
	T.ok(not b.is_empty(), "судно у причала: сходни %.1f м" % float(b.get("gap", -1.0)))
	var bad := F.deal(w, s, {"cloth": 12, "ingot_iron": 8}, {"rope": 20, "salt": 16, "plank": 30})
	T.ok(bad == "", "по рукам: %s" % bad)
	if bad != "":
		return
	var o := F.of_ship(s)
	_same(was, _count(w, s), "сразу после сделки")
	T.ok(not o.road and o.lots.size() >= 5, "нош %d, у причала" % o.lots.size())
	var kg0 := s.mass
	var seen := await _watch(o, w, 60, func() -> bool: return o.count("shore") >= 3)
	await Y._look(T, o.pile.origin + Vector3(0, 0.6, 0), o.pile.basis * Vector3(3.5, 2.4, 5.0), "d_pile")
	_same(was, _count(w, s), "посреди дела")
	seen.merge(await _watch(o, w, 400))
	T.ok(o.over, "всё перевезли: %s" % F.note(o).get_slice("\n", 1))
	T.ok(seen.has("shore") and seen.has("held"), "груз лежал на берегу и шёл в руках")
	T.ok(Hold.count(s, "rope") == 20 and Hold.count(s, "salt") == 16 and Hold.count(s, "plank") == 30, "купленное в трюме: верёвок %d, соли %d, досок %d" % [Hold.count(s, "rope"), Hold.count(s, "salt"), Hold.count(s, "plank")])
	T.ok(Hold.count(s, "cloth") == 6 and int(w.stock.get("cloth", 0)) == 12, "проданное на складе: ткани %d" % int(w.stock.get("cloth", 0)))
	await T.sec(1.5)
	_same(was, _count(w, s), "в конце")
	print("    масса судна %.0f -> %.0f" % [kg0, s.mass])
	await Y._look(T, s.global_position + Vector3(0, 1.5, 0), s.global_basis * Vector3(9, 6, 9), "d_quay")


func _cancel(w: Dictionary, s: Vehicle) -> void:
	_fill(w, s)
	# Первые запасы на берегу раскладывают, когда игрок подошёл: сосчитай раньше - и они покажутся лишними.
	await T.till(func() -> bool: return not (w.get("beach", {}) as Dictionary).get("spots", []).is_empty(), 20.0)
	await T.sec(1.0)
	var was := _count(w, s)
	var bad := F.deal(w, s, {"cloth": 10}, {"rope": 24, "honey": 10})
	T.ok(bad == "", "сделка под отмену: %s" % bad)
	var o := F.of_ship(s)
	if o == null:
		return
	var dry := {"id": "суша", "name": "Сухая", "shore": null, "stock": {}, "seen": false, "p": w.p}
	var trips: int = G.folk.harbor.trips.size()
	T.ok(not G.folk.harbor.set_out(dry, w, s) and G.folk.harbor.trips.size() == trips, "деревня без берега судно не снаряжает")
	var under: Dictionary = await _watch(o, w, 40, func() -> bool: return F.tally(o).done >= 1 and o.count("shore") >= 1)
	F.cancel(o)
	_same(was, _count(w, s), "сразу после отмены")
	under.merge(await _watch(o, w, 200))
	T.ok(o.over, "остаток отменён, заказ закрыт")
	T.ok(not under.has("под мостовой"), "с ношей под набережной не ходят: %s" % under.get("под мостовой", ""))
	await T.sec(1.0)
	_same(was, _count(w, s), "после отмены")


func _saved(w: Dictionary, s: Vehicle) -> void:
	_fill(w, s)
	var was := _count(w, s)
	var bad := F.deal(w, s, {"cloth": 10}, {"rope": 24, "salt": 20})
	T.ok(bad == "", "сделка под запись: %s" % bad)
	var o := F.of_ship(s)
	if o == null:
		return
	await _watch(o, w, 40, func() -> bool: return F.tally(o).done >= 1)
	var n: Dictionary = F.tally(o)
	var d: Array = bytes_to_var(var_to_bytes(F.save()))
	T.ok(d.size() == 1, "записан заказ, нош %d" % (d[0].lots as Array).size())
	F._rest(o)
	F.restore(d)
	F.reunite()
	T.ok(F.orders.size() == 1 and F.orders[0].ship == s and F.tally(F.orders[0]).done == n.done, "после загрузки заказ нашёл судно и помнит, сколько перевезли: %d" % int(n.done))
	_same(was, _count(w, s), "после загрузки")
	var p: Freight.Order = F.orders[0]
	await _watch(p, w, 400)
	T.ok(p.over, "доделали после загрузки")
	await T.sec(1.0)
	_same(was, _count(w, s), "в конце, после загрузки")


## Деревня без лодок, судно на рейде: вяжут плоты и возят на них. g - посреди дела судно уходит.
func _road(only: String) -> void:
	var K := G.folk
	var v := {}
	var spot := {}
	for q in K.around(G.player.global_position, 6):
		if not v.is_empty() or q.get("town", false) or q.style == "tent" or not K._shore(q):
			continue
		K.dockside._next[q.id] = 1e9
		var c: Dictionary = Shipwright.PLANS.sloop
		spot = K.dockside.place(q, float(c.l), float(c.k), Dockside.DEEP.sloop, "r")
		if not spot.is_empty() and G.flat(G.vec(spot.at)).distance_to(G.flat(Freight.gate(q))) < 120.0:
			v = q
	T.ok(not v.is_empty(), "деревня у воды: %s" % v.get("name", "-"))
	if v.is_empty():
		return
	Ages.hurry(v)
	v.pop = 9
	v.rep = 20
	(v.queue as Array).clear()
	(v.done as Array).erase("pier")
	await T.put(v.p + Vector3(5, 1.0, 5))
	G.sky.time = floorf(G.sky.time) + 1.34
	await T.sec(8.0)
	K._people(v)
	for n: Vehicle in Harbor.ships_of(v):
		n.lost = true
		n.queue_free()
	if K.dockside.craft.has(v.id):
		# Места для лодок считает рабочий поток: убирают то, что уже расставлено, иначе лодки появятся следом.
		await T.till(func() -> bool: return (K.dockside.craft[v.id] as Dockside.Craft)._plan.is_empty(), 60.0)
		(K.dockside.craft[v.id] as Dockside.Craft).free_all()
		(K.dockside.craft[v.id] as Dockside.Craft)._idle = []
	var at := Dockside._pose(spot, "sloop")
	var s := Shipwright.spawn("sloop", at, 3)
	s.moored = true
	await T.put(Freight.bank_near(v, at.origin) + Vector3(0, 1.2, 0))
	await T.sec(6.0)
	_fill(v, s)
	var was := _count(v, s)
	T.ok(Freight.berth(v, s).is_empty(), "судно на рейде, до берега %.0f м" % G.flat(s.global_position).distance_to(G.flat(Freight.gate(v))))
	print("    прикидка: ", Freight.tell(F.forecast(v, s, 200.0, 100.0)))
	var bad := F.deal(v, s, {"cloth": 10, "ingot_iron": 6}, {"rope": 24, "salt": 20, "honey": 6})
	T.ok(bad == "", "по рукам: %s" % bad)
	if bad != "":
		return
	var o := F.of_ship(s)
	T.ok(o.road and o.build >= 1, "лодок нет: вяжут плотов %d" % o.build)
	if only.contains("g"):
		await _watch(o, v, 200, func() -> bool: return F.tally(o).done >= 1 and o.count("shore") + o.count("boat") + o.count("deck") >= 1)
		var n := F.tally(o)
		print("      ушло, когда было: ", n)
		s.moored = false
		var far := s.global_position + (s.global_position - Freight.gate(v)).normalized() * 320.0
		s.global_position = Vector3(far.x, G.world.water_level(far.x, far.z), far.z)
		await _watch(o, v, 120)
		T.ok(o.over, "судно ушло: заказ закрыт по доставленному")
		await T.sec(1.0)
		_same(was, _count(v, s), "судно ушло")
		s.lost = true
		s.queue_free()
		return
	var seen := await _watch(o, v, 400, func() -> bool: return o.ferries.any(func(f: Variant) -> bool: return is_instance_valid(f) and (f as Ferry)._step in ["give", "take"]))
	await Y._look(T, s.global_position + Vector3(0, 1.2, 0), (Freight.gate(v) - s.global_position).normalized() * 9.0 + Vector3(0, 4, 0), "d_board")
	await T.put(Freight.bank_near(v, s.global_position) + Vector3(0, 1.2, 0))
	seen.merge(await _watch(o, v, 500))
	T.ok(o.over, "всё перевезли: %s" % F.note(o).get_slice("\n", 1))
	T.ok(seen.has("лодка home") and seen.has("boat"), "груз ходил по воде")
	T.ok(Hold.count(s, "rope") == 24 and Hold.count(s, "salt") == 20 and Hold.count(s, "honey") == 6, "купленное в трюме")
	await T.sec(1.0)
	_same(was, _count(v, s), "на рейде")
	s.lost = true
	s.queue_free()


## Бриг на рейде города: ящики и бочонки поднимают на стропах и опускают сквозь люк сразу в трюм, мимо палубы.
func _heavy(w: Dictionary) -> void:
	var s := await _berth(w, "brig", "br")
	if s == null:
		return
	T.ok(_open(s), "в палубе прорезан люк с решёткой")
	await T.sec(0.6)
	_fill(w, s)
	Hold.stow(s, "ingot_iron", 30)
	var was := _count(w, s)
	var bad := F.deal(w, s, {"ingot_iron": 40}, {"salt": 24, "rope": 20, "honey": 8})
	T.ok(bad == "", "по рукам: %s" % bad)
	if bad != "":
		return
	var o := F.of_ship(s)
	T.ok(Freight.through(o), "у брига есть люк в трюм: %s" % o.hatch)
	var heavy := o.lots.filter(func(l: Dictionary) -> bool: return Freight.bulky(l))
	T.ok(not heavy.is_empty(), "тяжёлых нош %d из %d: %s" % [heavy.size(), o.lots.size(), heavy.map(func(l: Dictionary) -> String: return "%s %d кг" % [l.id, int(l.kg)])])
	var deck := {}  # кто из тяжёлых побывал на палубе
	var slung := {}
	var shot := [false]
	var stop := func() -> bool:
		for i in heavy.size():
			if heavy[i].at == "deck" and not heavy[i].has("sling"):
				deck[i] = true
			if heavy[i].has("sling"):
				slung[i] = true
		return not shot[0] and not slung.is_empty()
	await _watch(o, w, 300, stop)
	shot[0] = true
	await Y._look(T, s.global_transform * (o.hatch.mouth as Vector3) + Vector3(0, 1.0, 0), s.global_basis * Vector3(4.5, 5.0, 4.5), "d_hatch")
	await _watch(o, w, 600, stop)
	T.ok(o.over, "всё перевезли: %s" % F.note(o).get_slice("\n", 1))
	T.ok(deck.is_empty() and not slung.is_empty(), "тяжёлое шло сквозь люк, на палубу не ложилось: на стропах видели %d, на палубе %d" % [slung.size(), deck.size()])
	T.ok(Hold.count(s, "salt") == 24 and Hold.count(s, "rope") == 20, "купленное в трюме")
	await T.sec(1.0)
	_same(was, _count(w, s), "бриг")
	s.lost = true
	s.queue_free()


## Готовый бриг идёт со сплошной палубой: снимаем доски посередине и кладём решётку, как это делает игрок.
func _open(s: Vehicle) -> bool:
	if Freight.hatch_of(s).has("mouth"):
		return true  # большой люк у брига теперь свой
	var fit: RefCounted = load("res://tests/run_fit.gd").new()
	var ship: Yard.Ship = fit._ship(s)
	var top := float(Berth.levels(s)[-1].y)
	var hole: Build.Piece = null
	for q in ship.decks:
		if absf(q.xf.origin.y - top) < 0.6 and int(q.data.strip) == Yard.strips(ship) / 2 and (hole == null or absf(q.xf.origin.z) < absf(hole.xf.origin.z)):
			hole = q
	if hole == null:
		return false
	var at := hole.xf.origin
	for q in ship.decks.duplicate():
		if absf(q.xf.origin.y - at.y) < 0.4 and q.xf.origin.distance_to(at) < 0.85:
			s._free_part(q)
	ship = fit._ship(s)
	var g := Yard.plan_grate(ship, ship.xf.affine_inverse() * (s.global_transform * at))
	if not g.has("data"):
		print("    решётка: ", g)
		return false
	s.attach("hatchnet", g.xf, g.size, g.data)
	print("    люк ", g.size, " на ", at)
	return Freight.hatch_of(s).has("mouth")
