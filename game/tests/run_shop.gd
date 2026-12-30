extends RefCounted
## Лавки: чертежи и очередь, лавочник приходит сам, сделка и обмен, сырьё в дело, товар носят со склада, покупатели, кража.
## Буквы: b - стройка, k - лавочник и сделки, w - работа и ноша, t - взял и не заплатил, s - запись, o - тяжёлое на заказ, p - кадры.

var v: Dictionary


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bkwtso"
	v = load("res://tests/run_towns.gd").alive(10)
	await t.put(v.p + Vector3(9, 1.0, 12))
	await t.sec(5.0)
	v.pop = 10
	v.tier = 2
	v.food = 40.0
	G.folk._people(v)
	G.folk.war._tick = 1e9
	await t.sec(1.0)
	await _build(t, only.contains("b"))
	for k in only:
		match k:
			"k": await _trade(t)
			"w": await _work(t)
			"t": await _theft(t)
			"s": _keep(t)
			"o": await _bespoke(t)
			"p": await _shots(t)


func _shop(k: String, size := 1) -> Dictionary:
	for s: Dictionary in v.get("shops", []):
		if s.k == k and int(s.size) == size:
			return s
	return {}


## Поставить лавку сейчас, как это сделала бы артель.
func _raise(k: String) -> void:
	var F := G.folk
	if not (v.queue as Array).is_empty():
		F._finish(v)
		F.built(v)
	F.force = k
	F._start_next(v)
	F.force = ""
	F._finish(v)
	F.built(v)


func _build(t: Node, tell: bool) -> void:
	if tell:
		var d := {"done": ["fire", "house", "house", "field", "well", "house", "pen"], "pop": 6}
		t.ok(Shops.next(d) == "stall_food", "хутору - прилавок: %s" % Shops.next(d))
		d.done.append("stall_food")
		t.ok(Shops.next(d) == "", "две лавки подряд не ставят")
		for i in 40:
			d.done.append("house")
			d.pop = 16
			var k := Shops.next(d)
			if k != "":
				d.done.append(k)
		t.ok(["stall_craft", "shop_food", "shop_craft", "shop_goods"].all(func(k: String) -> bool: return d.done.has(k)) and not d.done.has("store_big"), "деревня обрастает лавками")
		d.city = true
		d.style = "stone"
		for i in 30:
			d.done.append("house")
			var k := Shops.next(d)
			if k != "":
				d.done.append(k)
		t.ok(d.done.has("store_big") and d.done.has("store_craft"), "в большом городе - магазины")
	var had: int = (v.get("shops", []) as Array).size()
	for k: String in ["stall_food", "shop_food", "shop_craft", "shop_goods"]:
		_raise(k)
		await t.sec(0.3)
	var n: int = (v.get("shops", []) as Array).size()
	t.ok(n == had + 4, "лавок построено %d, была %d" % [n - had, had])
	for s: Dictionary in v.get("shops", []):
		t.ok(Shops.stands(v, s), "%s стоит" % Shops.title(v, s))
	if tell:
		await t.sec(3.0)
		var signs := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.data.has("shop") and G.flat(p.xf.origin).distance_to(G.flat(v.p)) < 70.0)
		t.ok(signs.size() >= 5, "вывески на местах и не упали: %d" % signs.size())
		# Большой магазин: стоит целиком и не осыпался.
		_raise("store_big")
		var big := _shop("goods", 2)
		t.ok(not big.is_empty(), "большой магазин заложен")
		if big.is_empty():
			return
		var count := func() -> int: return G.build.structure.near(G.vec(big.at) + Vector3(0, 1.0, 0), 9.0).size()
		var put: int = count.call()
		await t.sec(4.0)
		var kinds := {}
		for id in G.build.structure.near(G.vec(big.at) + Vector3(0, 1.0, 0), 9.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p:
				kinds[p.item] = int(kinds.get(p.item, 0)) + 1
		print("    магазин у ", big.at, " земля ", G.world.top(big.at[0], big.at[2]), " деталей ", kinds)
		t.ok(Shops.stands(v, big) and put > 60 and int(count.call()) >= put - 2, "большой магазин стоит: деталей %d, было %d" % [count.call(), put])


func _open(t: Node, shop: Dictionary) -> Person:
	G.sky.time = floorf(G.sky.time) + 0.42
	await t.till(func() -> bool: return G.folk.shops.keeper(v, shop) != null, 45.0)
	# Из дома вышел, а до прилавка ещё идти: деревня раскинулась шире прежнего.
	var trace := PackedStringArray()
	var t0 := Time.get_ticks_msec()
	var came: bool = await t.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + 0.42
		if Time.get_ticks_msec() - t0 > trace.size() * 6000:
			var m: Variant = (G.folk.shops._men.get(v.id, {}) as Dictionary).get((v.shops as Array).find(shop))
			trace.append("нет" if not is_instance_valid(m) else "№%d %s %s до лавки %.0f м, %s, путь %d" % [m.get_instance_id() % 1000, m.state, (m as Person).global_position.snappedf(0.1), G.flat(m.global_position - Shops.frame(shop).origin).length(), "уходит" if m.brain.closing or m.brain._out else "за прилавком" if m.brain.here else "занят" if m.brain._busy else "внутри" if m.brain._in else "идёт", m._path.size()])
		return G.folk.shops.refuse(v, shop) == "", 90.0)
	if not came:
		var q: Variant = (G.folk.shops._men.get(v.id, {}) as Dictionary).get((v.shops as Array).find(shop))
		print("    лавка закрыта: %s; лавочник %s" % [G.folk.shops.refuse(v, shop), "не вышел" if not is_instance_valid(q) else "%s, до лавки %.0f м, выше неё на %.1f, путь %d, ждёт %.0f с" % [q.state, G.flat(q.global_position - Shops.frame(shop).origin).length(), q.global_position.y - Shops.frame(shop).origin.y, q._path.size(), q.brain._late]])
		print("      ", " | ".join(trace))
		if is_instance_valid(q):
			var m: Person = q
			var gate: Vector3 = Shops.frame(shop) * (ShopPlan.spots(int(shop.size)).way[0] as Vector3)
			print("      до игрока %.2f м, слушает %.1f, своя дорожка %s, у лавки %s, из земли %s; в обход воды: %s" % [G.flat(m.global_position - G.player.global_position).length(), m._talk, m._way, m.brain._way, G.world.density(m.global_position + Vector3(0, 0.5, 0)),Array(m._bank).map(func(p: Vector3) -> Vector3: return p.snappedf(0.1))])
			print("      дорожка %s, цель %s, упирался %d, яма впереди %s" % [Array(m._path).map(func(p: Vector3) -> Vector3: return p.snappedf(0.1)), gate.snappedf(0.1), m._path_v, Pits.near(m.global_position, gate).size()])
			for e: Array in Detour.near(m.global_position, gate) + Route.stacks(v) + Route.yards(v, v.fire) + Pits.near(m.global_position, gate):
				if Route.gap(e, m.global_position) < 3.0:
					print("      рядом преграда %s: %s, %.1f x %.1f м, до неё %.2f" % [e[5] if e.size() > 5 else "дом", (e[3] as Transform3D).origin.snappedf(0.1), e[1] * 2.0, e[2] * 2.0, Route.gap(e, m.global_position)])
			for k in 8:
				var w := Vector3(sin(k * PI / 4.0), 0, cos(k * PI / 4.0))
				var h := G.ray(m.global_position + Vector3(0, 0.6, 0), m.global_position + Vector3(0, 0.6, 0) + w * 1.6, G.SOLID | G.LAYER_LOOSE, [m.get_rid()])
				if not h.is_empty():
					var pc := G.build.piece_at(h.collider, h.shape) if (h.collider as CollisionObject3D).collision_layer & G.LAYER_BUILD else null
					print("      упор в сторону (%.1f, %.1f): %s %s" % [w.x, w.z, h.collider, pc.item if pc else ""])
	return G.folk.shops.keeper(v, shop)


func _trade(t: Node) -> void:
	var P := G.player
	var S := G.folk.shops
	var shop := _shop("food")
	# Утро: лавочник выходит из дома и идёт к прилавку сам.
	G.sky.time = floorf(G.sky.time) + 7.4 / 24.0
	await t.stand(Shops.frame(shop) * Vector3(0.8, 0.6, -6.5))
	# Прежние проверки застали его днём за прилавком: пусть сперва дойдёт до дома.
	# Часы держим: за полминуты дороги до дома иначе наступает утро, и он с полпути поворачивает к лавке.
	await t.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + 7.0 / 24.0
		return not is_instance_valid((S._men.get(v.id, {}) as Dictionary).get((v.shops as Array).find(shop))), 90.0)
	G.sky.time = floorf(G.sky.time) + 7.4 / 24.0
	await t.sec(2.0)
	t.ok(S.refuse(v, shop) != "", "рано: %s" % S.refuse(v, shop))
	G.sky.time = floorf(G.sky.time) + 7.7 / 24.0
	await t.sec(1.6)
	var i := (v.shops as Array).find(shop)
	var q: Variant = (S._men.get(v.id, {}) as Dictionary).get(i)
	t.ok(is_instance_valid(q), "лавочник вышел из дома")
	if not is_instance_valid(q):
		return
	var far: float = (q as Person).global_position.distance_to(Shops.frame(shop).origin)
	# Дом бывает и глубокий: меряем от порога, а не от середины.
	var porch := INF
	for d: Vector3 in G.folk.dwellings(v):
		var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
		porch = minf(porch, G.flat((q as Person).brain.home).distance_to(G.flat((g.way as PackedVector3Array)[-1] if not g.is_empty() else d)))
	t.ok(far > 1.8 and G.flat((q as Person).global_position).distance_to(G.flat((q as Person).brain.home)) < 6.0 and G.flat(Shops._home(v, i)).distance_to(G.flat((q as Person).brain.home)) < 1.5 and porch < 3.0, "не у прилавка появился, а дома: до прилавка %.0f м, до его дома %.0f м, по списку теперь %.0f м, от ближнего порога %.1f м" % [far, G.flat((q as Person).global_position).distance_to(G.flat((q as Person).brain.home)), G.flat((q as Person).global_position).distance_to(G.flat(Shops._home(v, i))), porch])
	var jump := 0.0
	var was: Vector3 = (q as Person).global_position
	Engine.time_scale = 3.0
	for k in 2400:  # до лавки бывает и сорок метров
		await t.get_tree().physics_frame
		jump = maxf(jump, G.flat((q as Person).global_position - was).length())
		was = (q as Person).global_position
		if S.keeper(v, shop) != null:
			break
	Engine.time_scale = 1.0
	t.ok(S.keeper(v, shop) != null and jump < 1.2, "дошёл своими ногами, без скачков: %.2f м" % jump)
	G.sky.time = floorf(G.sky.time) + 0.42
	shop.shelf = {"bread": 6, "meat_cooked": 2}
	shop.raw = {}
	v.rep = 0
	v.coins = 100
	v.erase("shopped")
	Grudge.strip()
	t.give("coin", 50)
	t.give("meat", 4)
	t.give("stone", 5)
	t.ok(S.refuse(v, shop) == "", "открыто: %s" % S.refuse(v, shop))
	t.ok(Shops.takes("food", "meat") and not Shops.takes("food", "stone") and Shops.takes("craft", "stone") and Shops.takes("craft", "ore_iron") and Shops.takes("goods", "cloth"), "каждая берёт своё")
	t.ok(S.sell(v, shop, "stone", 2) != "", "камень в съестной не берут: %s" % S.sell(v, shop, "stone", 2))
	var c := P.bag.count("coin")
	t.ok(S.buy(v, shop, "bread", 2) == "" and P.bag.count("bread") == 2 and P.bag.count("coin") < c and int(v.coins) > 100 and Shops.on_shelf(shop, "bread") == 4, "купил хлеба: монет %d -> %d" % [c, P.bag.count("coin")])
	t.ok(S.buy(v, shop, "bread", 9) != "", "больше, чем на прилавке, не купить")
	c = P.bag.count("coin")
	t.ok(S.deal(v, shop, {"meat_cooked": 2}, {"meat": 4}) == "" and P.bag.count("meat_cooked") == 2 and P.bag.count("meat") == 0 and int(shop.raw.get("meat", 0)) == 4, "сдал сырое - взял жареное: монет %d -> %d" % [c, P.bag.count("coin")])
	v.erase("shopped")
	v.thank = 0.0
	for k in 12:
		S._praise(v, 60)
	t.ok(float(v.shopped[1]) <= 1.001 and int(v.rep) <= 1, "за сутки имя растёт не больше очка: %.2f" % float(v.shopped[1]))
	var few := Shops.ask(v, shop, "bread", 6)
	shop.shelf.bread = 60
	t.ok(Shops.ask(v, shop, "bread", 6) < few, "много - дешевле: шесть хлебов %d и %d" % [few, Shops.ask(v, shop, "bread", 6)])
	shop.shelf.bread = 6
	v.rep = -40
	t.ok(S.refuse(v, shop) != "", "дурному не продают")
	v.rep = 0
	G.sky.time = floorf(G.sky.time) + 12.9 / 24.0
	t.ok(S.refuse(v, shop).contains("Обед"), "обед: %s" % S.refuse(v, shop))
	G.sky.time = floorf(G.sky.time) + 0.42
	await t.stand(Shops.frame(shop) * Vector3(0.8, 0.6, -3.3))
	await t.sec(1.5)
	await t.aim((S.keeper(v, shop) as Person).global_position + Vector3(0, 1.3, 0) if S.keeper(v, shop) else was)
	t.ok(str(t.names()).contains("Торговать"), "у лавочника есть «Торговать»: %s" % t.names())
	var goods: Variant = S._views.get("%s:%d" % [v.id, i])
	if is_instance_valid(goods) and (goods as Node).get_child_count() > 0:
		await t.aim(((goods as Node).get_child(0) as Node3D).global_position + Vector3(0, 0.08, 0))
		t.ok(str(t.names()).contains("Купить"), "вещь на прилавке продают: %s" % t.names())
	else:
		t.ok(false, "товара на прилавке не видно")
	G.hud.open("shop", [v, i])
	await t.sec(0.5)
	t.ok(G.hud.screen is ShopScreen and (G.hud.screen as ShopScreen)._grids[0].get_child_count() == Shops.sells(shop).size(), "экран: плиток %d, товаров %d" % [(G.hud.screen as ShopScreen)._grids[0].get_child_count(), Shops.sells(shop).size()])
	G.hud.close()


## Что стоит вплотную: по лучу в восемь сторон.
func _touch(m: Person) -> Array:
	var out := []
	for k in 8:
		var w := Vector3(sin(k * PI / 4.0), 0, cos(k * PI / 4.0))
		for y: float in [0.08, 0.3, 0.9, 1.4, 1.7]:
			var from := m.global_position + Vector3(0, y, 0)
			var h := G.ray(from, from + w * 0.9, G.SOLID | G.LAYER_LOOSE | G.LAYER_BODY, [m.get_rid()])
			if not h.is_empty():
				var pc := G.build.piece_at(h.collider, h.shape) if (h.collider as CollisionObject3D).collision_layer & G.LAYER_BUILD else null
				out.append("(%.1f, %.1f) на %.2f м %s" % [w.x, w.z, y, "%s у %s" % [pc.item, pc.xf.origin.snappedf(0.1)] if pc else str(h.collider)])
	return out


func _bearer(q: Variant) -> String:
	if not is_instance_valid(q):
		return "пропал"
	var m: Person = q
	var by := ""
	for e: Array in Route.yards(v, m.global_position):
		if Route.gap(e, m.global_position) < 1.0:
			by += ", дом %s в %.2f м" % [(e[3] as Transform3D).origin.snappedf(0.1), Route.gap(e, m.global_position)]
	return "%s %s, дело %s, несёт %s, упирался %d, в обход воды %s, дорога %s%s" % [m.state, m.global_position.snappedf(0.1), "-" if m._steps.is_empty() else m._steps[0].do, m._load.visible, m._path_v, Array(m._bank).map(func(p: Vector3) -> Vector3: return p.snappedf(0.1)), Array(m._path).map(func(p: Vector3) -> Vector3: return p.snappedf(0.1)), by]


func _work(t: Node) -> void:
	var S := G.folk.shops
	var shop := _shop("food")
	await _open(t, shop)
	shop.shelf = {}
	shop.raw = {"meat": 3, "grain": 3}
	# Игрок в стороне: лавочник берётся за дело.
	await t.stand(Shops.frame(shop) * Vector3(4.0, 0.6, -13.0))
	G.sky.time = floorf(G.sky.time) + 0.44
	Engine.time_scale = 4.0
	var seen := {}  # лямбда меняет только словарь: простые переменные она берёт копией
	await t.till(func() -> bool:
		if shop.has("job"):
			seen[shop.job.out] = true
		return Shops.on_shelf(shop, "meat_cooked") >= 3 and Shops.on_shelf(shop, "bread") >= 1, 60.0)
	Engine.time_scale = 1.0
	t.ok(seen.has("meat_cooked") and seen.has("bread") and Shops.on_shelf(shop, "meat_cooked") >= 3 and Shops.on_shelf(shop, "bread") >= 1 and int((shop.raw as Dictionary).get("grain", 0)) == 0, "сырое стало жареным и хлебом: %s, сырья %s" % [shop.shelf, shop.raw])
	var craft := _shop("craft")
	craft.raw = {"stick": 6, "stone": 6, "fiber": 12, "feather": 4}
	craft.shelf = {}
	for k: String in ["arrow", "rope"]:
		v.stock.erase(k)
	var j := Shops.pick_job(v, craft)
	t.ok(not j.is_empty(), "мастеру есть что делать: %s" % [j])
	# Со склада товар приносит человек.
	shop.shelf = {}
	v.stock = {"cheese": 8}
	var F := G.folk
	for q in F.people:
		if is_instance_valid(q) and q.village == v and q.brain == null:
			q._drop_steps()
	S._slow = 1e9
	var men := 0
	for k in 60:
		S._errand(v, shop)
		men = F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and not q._steps.is_empty() and Market.have(v, "cheese") < 8).size()
		if men > 0:
			break
	t.ok(men > 0 and Shops.on_shelf(shop, "cheese") == 0, "человек пошёл на склад, на прилавке ещё пусто")
	Engine.time_scale = 3.0
	var bear: Array = F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and q._steps.size() == 2 and q._steps[1].do == "drop" and q._steps[1].has("undo"))
	var trace := PackedStringArray()
	var t0 := Time.get_ticks_msec()
	var beasts := {}
	await t.till(func() -> bool:
		# Меряем доставку, а не оборону: на зверя сбегаются все и ношу бросают. Хищников уводим, как в walk.
		for b: Creature in G.fauna.list.filter(func(q: Creature) -> bool: return Defend.wild(q)):
			beasts[b.kind] = int(beasts.get(b.kind, 0)) + 1
			G.fauna.list.erase(b)
			b.queue_free()
		var m: Person = bear[0] if not bear.is_empty() and is_instance_valid(bear[0]) else null
		var n := m._snags.size() if m else 0
		for e: Array in m._snags if m else []:
			n += int(e[1])
		if n > int(seen.get("snag", 0)) and m._load.visible:
			trace.append("УПЁРСЯ с ношей: %s, вплотную %s" % [_bearer(m), _touch(m)])
		seen.snag = n
		if m and m._steps.is_empty() and not seen.has("lost") and Shops.on_shelf(shop, "cheese") == 0:
			seen.lost = true
			trace.append("ДЕЛО БРОШЕНО: тревога %s, воля %s, состояние %s, цель %s, рядом звери %s, набег %s, последние слова %s" % [m.alarm, m.brain, m.state, m._goal.snappedf(0.1), G.fauna.get_children().filter(func(c: Node) -> bool: return c is Creature and (c as Creature).global_position.distance_to(m.global_position) < 25.0).map(func(c: Creature) -> String: return "%s %s" % [c.kind, c.state]), not F.war.raid.is_empty(), Array(G.told).slice(-5)])
		if Time.get_ticks_msec() - t0 > int(seen.get("said", 0)) * 4000:
			seen.said = int(seen.get("said", 0)) + 1
			trace.append(_bearer(bear[0]) if not bear.is_empty() else "никто не несёт")
		return Shops.on_shelf(shop, "cheese") > 0, 60.0)
	Engine.time_scale = 1.0
	print("    хищников увели: ", beasts)
	t.ok(Shops.on_shelf(shop, "cheese") > 0, "донёс: %s, на складе %d" % [shop.shelf, Market.have(v, "cheese")])
	if Shops.on_shelf(shop, "cheese") == 0:
		print("    со склада %s к лавке %s:\n      %s" % [Beach.store(v).snappedf(0.1), Shops.frame(shop).origin.snappedf(0.1), "\n      ".join(trace)])
		shop.shelf["cheese"] = 2  # покупателя проверяем отдельно от того, кто не донёс: с пустого прилавка купить нечего
	# Покупатель.
	var who: Person = null
	for q in F.people:
		if who == null and is_instance_valid(q) and q.village == v and not q.guest and not q.kid and q.brain == null:
			who = q
	var T := Shops.frame(shop)
	var front: Vector3 = T * (ShopPlan.spots(1).front as Vector3)
	front.y = G.world.top(front.x, front.z)
	var had := Shops.on_shelf(shop, "cheese")
	S.customer(v, shop, who, front, T.origin)
	Engine.time_scale = 3.0
	await t.till(func() -> bool: return Shops.on_shelf(shop, "cheese") < had, 60.0)
	Engine.time_scale = 1.0
	t.ok(had > 0 and Shops.on_shelf(shop, "cheese") < had, "житель купил и понёс домой")
	if Shops.on_shelf(shop, "cheese") >= had:
		print("    покупатель: ", _bearer(who))
	S._slow = 5.0
	# Без игрока - числом.
	shop.raw = {"meat": 6}
	shop.shelf = {}
	Shops.new().settle(v, shop, 1.0)
	t.ok(Shops.on_shelf(shop, "meat_cooked") > 0, "пока не видели, лавка жила: %s" % [shop.shelf])


func _theft(t: Node) -> void:
	var S := G.folk.shops
	var shop := _shop("food")
	var i := (v.shops as Array).find(shop)
	await _open(t, shop)
	shop.shelf = {"bread": 3, "cheese": 2}
	Grudge.strip()
	t.give("coin", 40)
	await t.stand(Shops.frame(shop) * Vector3(0.8, 0.6, -3.6))
	await t.sec(1.5)
	S.take(v, i, "bread")
	t.ok(G.player.bag.count("bread") == 1 and S.debt(v, i) > 0, "взял в руки, должен %d" % S.debt(v, i))
	S.pay(v, i)
	t.ok(S.debt(v, i) == 0 and G.player.bag.count("bread") == 1, "заплатил")
	S.take(v, i, "cheese")
	S.put_back(v, i)
	t.ok(S.debt(v, i) == 0 and Shops.on_shelf(shop, "cheese") == 2, "вернул на место")
	S.take(v, i, "cheese")
	v.rep = 20
	G.folk.gossip._calm.clear()
	var acts := G.folk.gossip.acts.size()
	# Кражу должен кто-то видеть. Лавочник мог и отойти, поэтому сосед стоит у прилавка.
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q.kid and not q.guest and q.brain == null:
			q._drop_steps()
			q._way.clear()
			q._get_up()
			q.state = "idle"
			q._t = 30.0
			q.global_position = t.open(Shops.frame(shop) * Vector3(2.6, 0.3, -5.0), 5.0)
			var d := G.player.global_position - q.global_position
			q._yaw = atan2(-d.x, -d.z)
			break
	await t.stand(Shops.frame(shop) * Vector3(0.8, 0.6, -18.0))
	await t.sec(1.0)
	if G.folk.trial.small.has(v.id):
		# Кража мелкая: сосед окрикнул и даёт срок вернуть или заплатить. Не вернул - тогда и спрос.
		print("    окрикнули, ждут ещё %.0f с, имя пока %d" % [float(G.folk.trial.small[v.id].left), int(v.rep)])
		G.folk.trial.small[v.id].left = 0.3
		await t.sec(1.5)
	t.ok(S.unpaid.is_empty() and (int(v.rep) < 20 or G.folk.gossip.acts.size() > acts), "ушёл, не заплатив, - кража: имя %d" % int(v.rep))


func _keep(t: Node) -> void:
	var S := G.folk.shops
	S.unpaid = [{"v": v.id, "i": 0, "id": "bread", "n": 1, "cost": 5}]
	var d: Array = bytes_to_var(var_to_bytes([S.save(), v.shops]))
	S.restore([])
	t.ok(S.unpaid.is_empty(), "прежний мир открывается")
	S.restore(d[0])
	t.ok(S.unpaid.size() == 1 and (d[1] as Array).size() == (v.shops as Array).size(), "лавки и долг в записи")
	S.unpaid.clear()


## Пушка на заказ: здесь куют сами, потом везут из города; задаток, предупреждение, пропажа.
func _bespoke(t: Node) -> void:
	var S := G.folk.shops
	var B := S.bespoke
	var F := G.folk
	var shop := _shop("craft")
	var bag := G.player.bag
	v.rep = 0
	v.city = false
	v.coins = 100
	v.stock.erase("cannon")
	v.knows.iron = true
	Grudge.strip()
	await _open(t, shop)
	t.ok(Shops.on_shelf(shop, "cannon") == 0 and Bespoke.offers(v, shop).has("cannon"), "на прилавке деревни пушки нет, но её делают")
	var town := Folk.price("cannon") * Market.MARGIN
	var q := Bespoke.terms(v, "cannon")
	t.ok(q.by == "forge" and q.cost >= town * 1.59 and q.cost <= town * 2.01 and q.days >= 2.0 and q.days <= 3.0 and absf(q.down - q.cost * 0.5) <= 1.0, "куют сами: %d против %d в городе, задаток %d, суток %.1f" % [q.cost, town, q.down, q.days])
	t.ok(B.place(v, shop, "cannon") != "" and not shop.has("order"), "без денег не берутся")
	t.give("coin", 500)
	var had := bag.count("coin")
	var rich := int(v.coins)
	var why := B.place(v, shop, "cannon")
	t.ok(why == "" and bag.count("coin") == had - int(q.down) and int(v.coins) == rich + int(q.down), "задаток взяли: %d %s" % [int(q.down), why])
	if not shop.has("order"):
		return
	t.ok(B.place(v, shop, "anvil") != "", "второй заказ сразу не берут")
	shop.order.tie = {"k": "none"}
	# Игрок в стороне: кузнец у наковальни.
	shop.raw = {}
	await t.stand(Shops.frame(shop) * Vector3(3.0, 0.6, -10.0))
	G.sky.time = floorf(G.sky.time) + 0.42
	await t.till(func() -> bool:
		var k: Variant = (S._men.get(v.id, {}) as Dictionary).get((v.shops as Array).find(shop))
		return is_instance_valid(k) and (k as Person).brain.task == "forge" and (k as Person).state == "work", 40.0)
	var smith: Person = (S._men[v.id] as Dictionary)[(v.shops as Array).find(shop)]
	t.ok(smith.brain.task == "forge", "видно, как куёт: %s" % smith.brain.task)
	t.ok(shop.order.st == "make" and B.collect(v, shop) != "", "раньше срока не отдают")
	# Срок подошёл: выкатывают люди.
	G.sky.time = ceilf(float(shop.order.due)) + 0.42
	var rolled := {}
	Engine.time_scale = 3.0
	await t.till(func() -> bool:
		if F.people.any(func(p: Variant) -> bool: return is_instance_valid(p) and (p as Person).village == v and not (p as Person)._steps.is_empty() and str((p as Person)._steps[0].get("carry", "")) == "cannon"):
			rolled.on = true
		return shop.order.st == "ready", 90.0)
	Engine.time_scale = 1.0
	t.ok(shop.order.st == "ready" and rolled.has("on"), "готова, к мастерской её выкатил человек: %s" % shop.order.st)
	await t.sec(2.5)
	t.ok(is_instance_valid(B._r(shop.order).get("node")), "стоит на виду: %s" % Bespoke.say(v, shop.order))
	await _open(t, shop)
	had = bag.count("coin")
	var rest: int = int(shop.order.cost) - int(shop.order.paid)
	var lay := _loose("cannon")
	var no := B.collect(v, shop)
	t.ok(no == "" and bag.count("coin") == had - rest and not shop.has("order") and _loose("cannon") == lay + 1, "доплатил %d и забрал: %s" % [rest, no])
	# Снял лагерь раньше срока.
	t.ok(B.place(v, shop, "cannon") == "", "новый заказ")
	var was: Dictionary = F.squad.camp
	F.squad.camp = {"at": v.p + Vector3(20, 0, 0)}
	shop.order.tie = {"k": "camp", "at": G.arr(Parcel.camp_at(F.squad))}
	var first := B.warn(null, F.squad)
	t.ok(first.contains("задат") and B.warn(null, F.squad) == "" and B._void(shop.order) == "", "предупреждают один раз: %s" % first)
	F.squad.camp = was
	var purse := int(v.coins)
	var mine := bag.count("coin")
	await t.till(func() -> bool: return not shop.has("order"), 8.0)
	# Задаток не вернули: у игрока монет не прибавилось. Казна деревни сама меняется, пока жители ходят за покупками.
	t.ok(not shop.has("order") and bag.count("coin") == mine, "ушёл раньше срока: заказ и задаток пропали: заказ %s, монет у игрока %d -> %d, в казне %d -> %d" % [shop.has("order"), mine, bag.count("coin"), purse, int(v.coins)])
	# Железа не умеют: везут из города.
	v.knows.erase("iron")
	v.tier = 2
	var w: Dictionary = {}
	for e: Dictionary in F.around(v.p, 4, true):
		if w.is_empty() and e.id != v.id and G.flat(e.p).distance_to(G.flat(v.p)) < 900.0:
			w = e
	if w.is_empty():
		t.ok(false, "соседей ближе 900 м нет, привоз не проверен")
		return
	w.born = true
	w.city = true
	w.pop = maxi(12, int(w.pop))
	q = Bespoke.terms(v, "cannon")
	t.ok(q.get("by", "") == "town" and q.cost >= town * 1.69 and q.cost <= town * 2.01, "везут из города: %s" % [q])
	if q.has("no"):
		return
	t.give("coin", 500)
	await _open(t, shop)
	no = B.place(v, shop, "cannon")
	t.ok(no == "" and shop.order.st == "wait", "заказано в городе: %s" % no)
	if no != "":
		return
	shop.order.tie = {"k": "none"}
	G.sky.time = ceilf(float(shop.order.due)) - 1.0 + 0.40
	await t.till(func() -> bool: return shop.order.st == "way", 10.0)
	t.ok(shop.order.st == "way" and Bespoke._carried(shop.order), "отправили: %s" % shop.order.st)
	await t.till(func() -> bool: return F.trek.list.any(func(e: Dictionary) -> bool: return e.has("deal") and e.deal.what == "order") or F.harbor.trips.any(func(e: Dictionary) -> bool: return e.has("deal") and e.deal.what == "order"), 70.0)
	if not B._carried(shop.order) or F.harbor._seek.has("deal") or not F.elder.ties.wait.is_empty():
		print("    заказ ещё ждёт дороги: фарватер ищут %s, очередь %d" % [F.harbor._seek.has("deal"), F.elder.ties.wait.size()])
	var on := F.trek.list.filter(func(e: Dictionary) -> bool: return e.has("deal") and e.deal.what == "order")
	t.ok(not on.is_empty() or F.harbor.trips.any(func(e: Dictionary) -> bool: return e.has("deal") and e.deal.what == "order"), "катят по дороге: %d, везут судном: %d" % [on.size(), F.harbor.trips.size()])
	if on.is_empty():
		return
	on[0].at = float(on[0].way) - 40.0
	Engine.time_scale = 3.0
	var seen := {}
	await t.till(func() -> bool:
		for m: Variant in F.trek._men.get(on[0].id, []):
			if is_instance_valid(m) and (m as Person).brain._pack == "cannon":
				seen.on = true
		return shop.order.st == "ready", 150.0)
	Engine.time_scale = 1.0
	t.ok(shop.order.st == "ready", "довезли и выкатили к мастерской: %s, на складе %d" % [shop.order.st, Market.have(v, "cannon")])
	t.ok(seen.has("on"), "пушку катит путник, его видно")
	# В городе пушка стоит готовая и дешевле.
	shop.erase("order")
	v.city = true
	t.ok(Bespoke.offers(v, shop).is_empty() and Shops.pick_job(v, shop).get("out", "") == "cannon", "в городе льют про запас")
	shop.shelf.cannon = 1
	t.ok(Shops.ask(v, shop, "cannon", 1) * 1.6 <= int(q.cost), "в городе дешевле: %d и %d" % [Shops.ask(v, shop, "cannon", 1), int(q.cost)])
	# Купленную тоже катит человек, а не ставит воздух.
	await _open(t, shop)
	t.give("coin", 500)
	lay = _loose("cannon")
	no = S.buy(v, shop, "cannon", 1)
	t.ok(no == "" and shop.has("out") and _loose("cannon") == lay, "купил: пушка ещё в мастерской %s" % no)
	var by := {}
	Engine.time_scale = 3.0
	await t.till(func() -> bool:
		if F.people.any(func(p: Variant) -> bool: return is_instance_valid(p) and (p as Person).village == v and not (p as Person)._steps.is_empty() and str((p as Person)._steps[0].get("carry", "")) == "cannon"):
			by.on = true
		return not shop.has("out"), 90.0)
	Engine.time_scale = 1.0
	t.ok(by.has("on") and _loose("cannon") == lay + 1, "и её выкатил человек: свободных %d" % Freight.idlers(v).size())
	v.city = false


func _loose(id: String) -> int:
	return G.loose.get_children().filter(func(c: Node) -> bool: return c is LooseItem and not c.is_queued_for_deletion() and (c as LooseItem).st.id == id).size()


func _look(t: Node, from: Vector3, to: Vector3, n: String) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = from - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - from
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(1.2)
	await t.shot(n)


func _shots(t: Node) -> void:
	var S := G.folk.shops
	_raise("store_big")
	G.sky.time = floorf(G.sky.time) + 0.42
	for s: Dictionary in v.shops:
		s.shelf = {"food": {"bread": 6, "meat_cooked": 4, "cheese": 3, "soup": 2, "fish_smoked": 3, "honey": 2, "apple": 8, "pie": 1}, "craft": {"axe_iron": 1, "bow": 1, "arrow": 16, "hammer_iron": 1, "rope": 6, "spear_iron": 1, "gunpowder": 10, "pick_iron": 1, "nails": 24}, "goods": {"cloth": 4, "lantern": 1, "candle": 6, "pot": 2, "map": 1, "crate": 1, "bucket": 1, "book": 1, "lamp_tin": 1, "compass": 1, "seed_wheat": 6, "bale": 1, "torch": 4, "rug": 1, "bowl": 3, "chandelier": 1}}[s.k]
	await t.sec(4.0)
	for s: Dictionary in v.shops:
		await _open(t, s)
		var T := Shops.frame(s)
		var n := "%s%d" % [s.k, int(s.size)]
		var out := 9.0 if int(s.size) == 2 else 6.0
		await _look(t, T * Vector3(-3.6, 1.9, -out - 1.5), T * Vector3(0.4, 1.4, -2.0), "sh_" + n)
	var s := _shop("food")
	var T := Shops.frame(s)
	await _look(t, T * Vector3(0.8, 1.65, -4.1), T * Vector3(0.8, 1.35, -2.0), "sh_counter")
	await _look(t, T * Vector3(-3.4, 2.1, -3.1), T * Vector3(-0.7, 2.55, -2.9), "sh_sign")
	var c := Shops.frame(_shop("craft"))
	await _look(t, c * Vector3(5.6, 2.0, -3.6), c * Vector3(2.6, 2.5, -2.9), "sh_sign2")
	var b := Shops.frame(_shop("goods", 2))
	await _look(t, b * Vector3(-0.6, 1.7, -2.6), b * Vector3(0.6, 1.2, 1.4), "sh_store_in")
	Grudge.strip()
	for q: Array in [["coin", 60], ["meat", 6], ["fish_perch", 3], ["grain", 12], ["firewood", 8], ["potato", 5], ["salt", 3], ["carrot", 4]]:
		t.give(q[0], q[1])
	await _look(t, T * Vector3(0.8, 1.65, -3.6), T * Vector3(0.8, 1.35, -2.0), "sh_front")
	G.hud.open("shop", [v, (v.shops as Array).find(s)])
	await t.sec(0.6)
	var w := G.hud.screen as ShopScreen
	w._give = {"meat": 4}
	w._get = {"meat_cooked": 2, "bread": 1}
	w._fill()
	await t.sec(0.4)
	await t.shot("sh_screen")
	G.folk.squad.depot = T.origin + Vector3(30, 0, 0)
	w._where()
	await t.sec(0.4)
	await t.shot("sh_send")
	G.hud.close()
	# Заказ пушки: экран, готовая у мастерской.
	var cs := _shop("craft")
	v.city = false
	v.knows.iron = true
	t.give("coin", 400)
	await _open(t, cs)
	G.hud.open("shop", [v, (v.shops as Array).find(cs), "order"])
	await t.sec(0.6)
	await t.shot("sh_order")
	G.hud.close()
	t.ok(S.bespoke.place(v, cs, "cannon") == "", "заказ принят")
	cs.order.tie = {"k": "none"}
	cs.order.st = "roll"
	cs.order.held = G.sky.time
	cs.order.at = G.arr(Bespoke._yard(cs, Items.get_def("cannon").part.size))
	cs.order.st = "ready"
	await t.sec(2.6)
	var at := G.vec(cs.order.at)
	var from := at + (Shops.frame(cs) * Vector3(0, 0, -7.0) - Shops.frame(cs).origin).normalized() * 4.2 + Vector3(0, 1.7, 0)
	await _look(t, from, at + Vector3(0, 0.5, 0), "sh_ready")
	G.hud.open("shop", [v, (v.shops as Array).find(cs), "order"])
	await t.sec(0.6)
	await t.shot("sh_order2")
	G.hud.close()
