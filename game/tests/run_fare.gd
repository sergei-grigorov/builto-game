extends RefCounted
## Еда деревне и отряду: брошенное поднимают (h голодные, s сытые), тушу разделывают (c), бочонок уносят (k), гниль не берут (r),
## своё у лагеря и дома не трогают (m), угощают из рук (o), просьба закрывается (e), отряд забирает в запас (q).


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "hsckrmoeq"
	var P := G.player
	var v: Dictionary = load("res://tests/run_towns.gd").alive(8, func(q: Dictionary) -> bool: return q.style != "tent")
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.stand(t.ground(v.p.x + 9, v.p.z + 12) + Vector3(0, 0.6, 0))
	t.ok(await t.till(func() -> bool: return is_instance_valid(v.get("crew")) and _men(v).size() > 2, 40.0), "жители на месте")
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	G.player.home = Vector3.INF
	for c: String in only:
		_calm(v)
		await t.sec(0.5)
		await call("_" + c, t, v)


func _men(v: Dictionary) -> Array:
	return G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and q.brain == null)


## Ровно: прежние вещи убраны, стол пуст, день.
func _calm(v: Dictionary) -> void:
	G.sky.time = floorf(G.sky.time) + 0.42
	G.sky.set_weather("clear", 9.0)
	for n: Node in G.loose.get_children():
		n.queue_free()
	for c in G.fauna.list.duplicate():
		if c.dead:
			G.fauna.list.erase(c)
			c.queue_free()
	v.feast = []
	v.rep = 0
	v.thank = 0.0
	v.kind = 0.0
	v.quest = {}
	v.asked = G.sky.time
	Envoy._near = 0.0


func _spot(t: Node, v: Dictionary, a: float, r := 11.0) -> Vector3:
	for i in 40:
		var p: Vector3 = v.fire + Vector3(cos(a + i * 0.5), 0, sin(a + i * 0.5)) * (r + i * 0.1)
		if G.build.structure.near(p + Vector3(0, 0.6, 0), 2.6).is_empty() and G.world.water_level(p.x, p.z) < -900.0 and Route.yards(v, p).all(func(q: Array) -> bool: return Route.gap(q, p) > 0.6):
			return t.ground(p.x, p.z)
	return t.ground(v.fire.x + r, v.fire.z)


func _drop(id: String, n: int, p: Vector3) -> void:
	for i in n:
		G.loose.drop({"id": id, "n": 1}, p + Vector3(0.18 * i, 0.4, 0))


## Кто чем занят и далеко ли от места: в журнал, когда не дождались.
func _who(v: Dictionary, p: Vector3) -> void:
	for q in _men(v):
		print("      %s, %s, %s, до места %.1f м, шаги %s, разговор %.1f, отскок %.1f, испуг %.1f, тревога %s" % [q.pname, q.role, q.state, q.global_position.distance_to(p), q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", ""))), q._talk, q._leap, q._scare, q.alarm.get("do", "-")])


func _left(ids: Array) -> int:
	return G.loose.get_children().filter(func(n: Node) -> bool: return n is LooseItem and not n.is_queued_for_deletion() and (n as LooseItem).st.id in ids).size()


## Голодная деревня: бегут сразу, едят тут же, имя растёт заметно.
func _h(t: Node, v: Dictionary) -> void:
	v.food = 0.0
	var p := _spot(t, v, 0.3)
	await t.stand(p + Vector3(3, 0.5, 0))
	await t.aim(p + Vector3(0, 0.8, 0))  # у кого за спиной, тому руки не двигают: еды в них было бы не видно
	_drop("meat_cooked", 3, p)
	_drop("berries", 2, p + Vector3(0, 0, 0.5))
	var t0 := Time.get_ticks_msec()
	var went := [0.0]
	var ate := {}
	var held := {}
	var ok_: bool = await t.till(func() -> bool:
		for q: Person in _men(v):
			if not q._steps.is_empty() and q._steps[0].has("fare"):
				if went[0] == 0.0:
					went[0] = (Time.get_ticks_msec() - t0) / 1000.0
				if q._on and q._steps[0].do == "eat":
					ate[q] = true
					held[q._tool.mesh] = true
		return _left(["meat_cooked", "berries"]) == 0, 40.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	t.ok(ok_ and went[0] < 3.0, "голодные: пошли через %.1f с, подняли всё за %.1f с" % [went[0], took])
	t.ok(int(v.rep) >= 6 and float(v.food) > 2.0, "имя %d, порций %.1f" % [int(v.rep), float(v.food)])
	await t.till(func() -> bool:
		for q: Person in _men(v):
			if q._on and not q._steps.is_empty() and q._steps[0].do == "eat":
				ate[q] = true
				held[q._tool.mesh] = true
		return ate.size() > 2 and v.crew.fare.board != null and held.has(G.mesh("meat_cooked")), 40.0)
	t.ok(ate.size() > 1, "едят тут же и у стола: %d" % ate.size())
	t.ok(held.has(G.mesh("meat_cooked")), "ест то, что принесли")
	t.ok(v.crew.fare.board != null, "на общем столе видно угощение: %s" % [v.feast])


## Сытая деревня тоже берёт, но не так ценит.
func _s(t: Node, v: Dictionary) -> void:
	v.food = Larder.eaters(v) * 3.0
	var p := _spot(t, v, 2.0)
	await t.stand(p + Vector3(3, 0.5, 0))
	var was := float(v.food)
	for id: String in ["bread", "meat", "fish_cod", "carrot", "mushroom", "grain"]:
		_drop(id, 1, p + Vector3(G.rng.randf_range(-0.6, 0.6), 0, G.rng.randf_range(-0.6, 0.6)))
	var ids := ["bread", "meat", "fish_cod", "carrot", "mushroom", "grain"]
	var t0 := Time.get_ticks_msec()
	var all: bool = await t.till(func() -> bool: return _left(ids) == 0, 40.0)
	if not all:
		for n: Node in G.loose.get_children():
			if n is LooseItem and (n as LooseItem).st.id in ids:
				print("    лежит ", n.st.id, ", от костра %.1f м, занято %s" % [n.global_position.distance_to(v.fire), v.crew.taken(n.get_instance_id())])
		_who(v, p)
	t.ok(all, "сытые: забрали хлеб, мясо, рыбу, овощи, грибы и зерно за %.1f с" % ((Time.get_ticks_msec() - t0) / 1000.0))
	t.ok(float(v.food) > was + 1.6 and int(v.rep) > 0 and int(v.rep) < 8, "припасы %.1f -> %.1f, имя %d" % [was, float(v.food), int(v.rep)])
	await t.till(func() -> bool: return (v.feast as Array).size() > 3, 30.0)
	t.ok((v.feast as Array).size() > 3, "донесли до стола: %d блюд" % (v.feast as Array).size())


func _c(t: Node, v: Dictionary) -> void:
	v.food = Larder.eaters(v) * 1.0
	var p := _spot(t, v, 3.4)
	t.calm(v.fire)  # набег медведя срывает повара с места, а его туша прячет в припасах нашу
	await t.stand(p + Vector3(4, 0.5, 0))
	var full := Remains.full("deer")
	G.fauna.lay({"id": "carcass", "n": 1, "kind": "deer", "bare": false, "meat": full, "kg": 30.0, "grown": 1.0, "age": 2.0}, p + Vector3(0, 0.1, 0))
	var c: Creature = G.fauna.list[-1]
	var i := c.get_instance_id()
	var least := [full]
	var hide := int(v.stock.get("hide", 0))
	var was := float(v.food)
	var gone: bool = await t.till(func() -> bool:
		if is_instance_id_valid(i):
			least[0] = mini(least[0], (instance_from_id(i) as Creature).meat_left)
		return not is_instance_id_valid(i), 90.0)
	t.ok(gone, "за тушей пришли и унесли")
	# Небольшую жарят целиком: на вертеле видна вся туша, потом её нарезают.
	var whole := [false]
	Engine.time_scale = 3.0
	await t.till(func() -> bool:
		for f in G.fires.list:
			whole[0] = whole[0] or not f.slots.is_empty() and f.slots[0].st.has("kind")
		return float(v.food) > was + 0.6 * full and int(v.rep) >= 4, 90.0)
	Engine.time_scale = 1.0
	t.ok(whole[0], "туша целиком на общем вертеле")
	t.ok(float(v.food) > was + 0.6 * full and int(v.stock.get("hide", 0)) > hide, "мясо в припасах: %.1f -> %.1f, шкура в лавке" % [was, float(v.food)])
	if int(v.rep) < 4:
		print("    набралось спасибо %.2f, краденое %s, тушу держат: огни %s, туши %s" % [float(v.thank), v.get("robbed", {}), G.fires.list.filter(func(f: Fire) -> bool: return not f.slots.is_empty()).map(func(f: Fire) -> Dictionary: return f.slots[0].st), G.fauna.list.filter(func(o: Creature) -> bool: return o.dead).map(func(o: Creature) -> String: return "%s мяса %d %s" % [o.kind, o.meat_left, o.get_meta_list()])])
		for q in _men(v):
			print("      ", q.pname, " ", q.role, " ", q.state, " ", q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", ""))), " тревога ", q.alarm.get("do", "-"))
	t.ok(int(v.rep) >= 4, "имя %d" % int(v.rep))


func _k(t: Node, v: Dictionary) -> void:
	v.food = Larder.eaters(v)
	var p := _spot(t, v, 4.6)
	await t.stand(p + Vector3(3, 0.5, 0))
	var b := G.loose.spawn({"id": "keg", "n": 1, "load": [{"id": "meat_salted", "n": 6}, {"id": "bread", "n": 4}]}, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.5, 0)), Vector3.ZERO)
	var i := b.get_instance_id()
	var was := float(v.food)
	t.ok(await t.till(func() -> bool: return not is_instance_id_valid(i), 40.0), "бочонок с едой подняли")
	t.ok(float(v.food) > was + 4.0, "еда из него в припасах: %.1f -> %.1f" % [was, float(v.food)])
	t.ok(await t.till(func() -> bool: return _left(["keg"]) == 1, 30.0), "пустой бочонок стоит у стола")
	await t.sec(8.0)
	t.ok(_left(["keg"]) == 1, "и больше его не таскают")


func _r(t: Node, v: Dictionary) -> void:
	v.food = 0.0
	var p := _spot(t, v, 5.4, 7.0)
	await t.stand(p + Vector3(3, 0.5, 0))
	_drop("rot", 2, p)
	await t.sec(12.0)
	var told: int = G.loose.get_children().filter(func(n: Node) -> bool: return n.has_meta("told")).size()
	t.ok(_left(["rot"]) == 2 and int(v.rep) == 0, "гниль не взяли")
	t.ok(told > 0, "и сказали об этом")


func _m(t: Node, v: Dictionary) -> void:
	v.food = 0.0
	var p := _spot(t, v, 0.9, 13.0)
	await t.stand(p + Vector3(2, 0.5, 0))
	var f := G.fires.make(p, "campfire")
	t.ok(not Fare.wants({"id": "bread", "n": 1}, p + Vector3(1.2, 0, 0)), "у своего костра еда своя")
	_drop("bread", 2, p + Vector3(1.4, 0, 0))
	await t.sec(8.0)
	t.ok(_left(["bread"]) == 2, "восемь секунд лежит на месте")
	G.fires.drop(f)
	G.player.home = p
	await t.sec(6.0)
	t.ok(_left(["bread"]) == 2, "у своей постели - тоже")
	G.player.home = Vector3.INF
	t.ok(await t.till(func() -> bool: return _left(["bread"]) == 0, 30.0), "костёр и постель убрал - забрали")


func _o(t: Node, v: Dictionary) -> void:
	v.food = 0.0
	t.calm(v.fire)  # при набеге кабана собеседник бежит защищать деревню, и отдавать тушу некому
	await t.stand(_spot(t, v, 1.5, 6.0) + Vector3(0, 0.4, 0))
	var q: Person = _men(v).filter(func(o: Person) -> bool: return not o.kid)[0]
	for kind: String in ["one", "all", "beast"]:
		q._drop_steps()
		q._talk = 60.0
		q.global_position = t.ground(G.player.global_position.x + 1.7, G.player.global_position.z) + Vector3(0, 0.2, 0)
		if kind == "beast":
			G.player.bag.slots[0] = {"id": "carcass", "n": 1, "kind": "deer", "bare": false, "meat": 3, "kg": 20.0, "grown": 1.0, "age": 2.0}
			G.player.bag.sel = 0
			G.player.bag.touch()
		else:
			t.hold("bread", 3 if kind == "one" else 1)
		await t.aim(q.global_position + Vector3(0, 1.2, 0))
		await t.sec(0.3)
		print("    ", t.names())
		var r := int(v.rep)
		var food := float(v.food)
		var n := G.player.bag.count("bread")
		q._talk = 0.4
		match kind:
			"one":
				t.ok(t.has_act("Угостить") >= 0, "есть «Угостить»")
				await t.do("Угостить")
				t.ok(G.player.bag.count("bread") == n - 1 and int(v.rep) > r, "дал кусок: имя %d -> %d" % [r, int(v.rep)])
				t.ok(await t.till(func() -> bool: return q._on and not q._steps.is_empty() and q._steps[0].do == "eat", 5.0), "ест при тебе")
			"all":
				G.player.bag.gain({"id": "bread", "n": 2})
				await t.sec(0.3)
				t.ok(t.has_act("Отдать деревне") >= 0, "есть «Отдать деревне»")
				n = G.player.bag.hand().n
				await t.do("Отдать деревне")
				t.ok(float(v.food) > food + 0.5 * n, "отдал всё: порций %.1f -> %.1f" % [food, float(v.food)])
				t.ok(await t.till(func() -> bool: return q._load.visible, 14.0), "понёс к столу")
			"beast":
				await t.do("Отдать тушу")
				var gave: bool = G.player.bag.hand().is_empty()
				t.ok(gave, "туша с плеча")
				if not gave:
					_who(v, G.player.global_position)
					continue  # туша не отдана: прибавка в припасах была бы от хлеба
				Engine.time_scale = 3.0
				var ate: bool = await t.till(func() -> bool: return float(v.food) > food + 1.5, 70.0)
				Engine.time_scale = 1.0
				t.ok(ate, "разделал и унёс: %.1f -> %.1f" % [food, float(v.food)])


func _e(t: Node, v: Dictionary) -> void:
	v.food = 0.0
	v.pop = maxi(5, int(v.pop))
	var q := Envoy.send(v, "food")
	t.ok(q != null and q.brain is Envoy, "гонец вышел")
	v.quest = {"id": "bread", "n": 4, "pay": 30}
	var p := _spot(t, v, 3.0, 8.0)
	_drop("bread", ceili(10.0 + 1.0 * int(v.pop)), p)  # просят по числу ртов
	var b := q.brain as Envoy
	var r := int(v.rep)
	t.ok(await t.till(func() -> bool: return b.gone, 100.0), "просьба о еде закрыта: осталось %.1f" % b.need)
	t.ok(int(v.rep) > r + 14, "имя %d -> %d" % [r, int(v.rep)])
	t.ok((v.quest as Dictionary).is_empty() and G.player.bag.count("coin") >= 30, "и заказ на хлеб оплачен: %d" % G.player.bag.count("coin"))


func _q(t: Node, v: Dictionary) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var s := G.folk.squad
	s.mates.clear()
	var c: Vector3 = await Y._flat(t)
	await t.stand(c + Vector3(0, 0.4, 0))
	for i in 3:
		s.mates.append({"village": v.id, "index": 40 + i, "name": "Мирон%d" % i, "trade": ["hunt", "wood", "mine"][i], "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(c), "post": G.arr(c), "since": G.sky.time, "near": G.sky.time})
	await t.sec(1.5)
	t.ok(s.make_camp(c + Vector3(5, 0, 0)) == "", "лагерь")
	s.camp.at = t.ground(c.x + 5, c.z)
	s.store = {"log": 30, "stone": 40, "fiber": 60, "bread": 40}
	var p: Vector3 = t.ground(c.x + 2, c.z + 3)
	_drop("potato", 4, p)
	G.fauna.lay({"id": "carcass", "n": 1, "kind": "deer", "bare": false, "meat": 4, "kg": 30.0, "grown": 1.0, "age": 2.0}, p + Vector3(-3, 0.1, 2))
	t.ok(await t.till(func() -> bool: return s.count("potato") == 4, 60.0), "картошку у лагеря убрали в запас: %d" % s.count("potato"))
	var cut: bool = await t.till(func() -> bool: return s.count("meat") + s.count("meat_cooked") > 2, 90.0)
	print("    туша: ", {"запас": s.store, "лежат": G.fauna.list.filter(func(q: Creature) -> bool: return q.dead).map(func(q: Creature) -> Array: return [q.kind, q.meat_left, q.global_position.distance_to(s.depot)]), "люди": s.mates.map(func(m: Dictionary) -> String: return "%s %s" % [s.person(m).state, s.person(m)._steps.map(func(e: Dictionary) -> String: return e.do)] if s.person(m) else "нет")})
	t.ok(cut, "тушу разделали в запас: мяса %d, шкур %d" % [s.count("meat"), s.count("hide")])
	s.mates.clear()
	s.camp = {}
