extends RefCounted
## Подарки деревне: положил материал - имя выросло, житель унёс его к стройке, дом заложен, ничего не пропало.
## run_gift.gd <сид> [wood|adobe|stone|stilt] [буквы частей: s брёвна, m всё подряд, u склады, w подпись]


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else ""
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 5.0)
	var styles := ["wood", "adobe"] if not only in ["wood", "adobe", "stone", "stilt"] else [only]
	for s: String in styles:
		var v := {}
		for q in G.folk.around(G.player.global_position, 14):
			if q.style == s and not q.has("empty") and not Fate.holds(q) and int(q.pop) < 90:
				Ages.hurry(q)
				if (q.done as Array).size() > 4 and int(q.pop) > 3 and Ages.room(q):
					v = q
					break
		if v.is_empty():
			t.ok(false, "нет деревни из %s" % s)
			continue
		v.pop = maxi(int(v.pop), 9)  # на хуторе втроём не успеть и строить, и носить
		await _logs(t, v)


## Свободное место для брёвен: на дороге у огня, как у игрока на снимке.
func _logs(t: Node, v: Dictionary) -> void:
	var P := G.player
	print("  == ", v.name, " ", v.style, ", построек ", v.done.size(), ", людей ", v.pop)
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.stand(t.ground(v.p.x - 12, v.p.z - 6) + Vector3(0, 0.6, 0))
	t.ok(await t.till(func() -> bool: return v.get("crew") != null and G.folk.people.filter(func(q: Person) -> bool: return q.village == v).size() > 3, 40.0), "жители на месте")
	var c: Crew = v.crew
	# Чистый лист: стройки нет, запаса нет, имя с нуля.
	v.queue.clear()
	v.erase("site")
	v.erase("next_lot")
	v.erase("lot")
	v.stage = ""
	v.work = -50.0
	v.given = []
	v.rep = 0
	v.thank = 0.0
	v.gift = 0.0
	c.pile = 0.0
	for n: Node in G.loose.get_children():
		if n is LooseItem and Gifts.WORTH.has((n as LooseItem).st.id):
			n.queue_free()
	await t.sec(1.0)
	var was: int = v.done.size() + int(v.get("lots", []).filter(func(l: Array) -> bool: return int(l[6]) == 1).size())
	var fame := Regard.fame(v)
	# Кладём шесть брёвен одно за другим, как игрок.
	var f: Vector3 = v.fire
	var out := (P.global_position - f) * Vector3(1, 0, 1)
	var at: Vector3 = t.open(f + out.normalized() * 6.5)
	var mine: Array[int] = []  # только эти шесть: рядом лежат и свежие брёвна самих лесорубов
	for i in 6:
		var p := at + out.normalized().cross(Vector3.UP) * (i * 0.5 - 1.2)
		p.y = G.world.top(p.x, p.z) + 0.2
		mine.append(G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis(Vector3.UP, atan2(out.x, out.z) + PI * 0.5), p), Vector3.ZERO).get_instance_id())
	var steps := {}
	var hands := {}
	var loose := func() -> int: return mine.filter(func(i: int) -> bool: return is_instance_id_valid(i) and not (instance_from_id(i) as Node).is_queued_for_deletion()).size()
	var first := -1.0
	var begun := -1.0
	var t0 := Time.get_ticks_msec()
	var most := 0.0
	while Time.get_ticks_msec() - t0 < 150000:
		await t.sec(0.25)
		for q: Person in G.folk.people:
			if q.village == v and not q._steps.is_empty() and q._load.visible:
				hands[q._load.mesh] = true
				if q._steps[0].do == "drop":
					steps[q.get_instance_id()] = true
		if first < 0.0 and int(v.rep) > 0:
			first = (Time.get_ticks_msec() - t0) / 1000.0
		if begun < 0.0 and not (v.queue as Array).is_empty():
			begun = (Time.get_ticks_msec() - t0) / 1000.0
		most = maxf(most, _lots(v, "log"))
		if loose.call() == 0 and (v.get("hands", []) as Array).is_empty():
			break
	var got: int = int(v.rep)
	print("    за %.0f с: имя %d, имя тронулось на %.1f с, стройка на %.1f с, несли %d человек, в штабеле брёвен до %.1f, запас %.1f, вид ноши %s" % [(Time.get_ticks_msec() - t0) / 1000.0, got, first, begun, steps.size(), most, c.pile, hands.keys().map(func(m: Mesh) -> String: return m.resource_name if m else "-")])
	if loose.call() > 0:
		_why(v, at)
	t.ok(loose.call() == 0, "все шесть брёвен унесли: осталось %d" % loose.call())
	t.ok(got >= 10 and Regard.fame(v) - fame > 0.09, "доброе имя заметно выросло: %d" % got)
	t.ok(first > 0.0 and first < 25.0, "и сразу: через %.1f с" % first)
	t.ok(steps.size() >= 2, "несут несколько жителей: %d" % steps.size())
	t.ok(hands.has(G.mesh("p_log")), "в руках именно бревно")
	t.ok(begun > 0.0 and v.has("site"), "место под дом выбрано, стройка начата: %s, деталей %d" % [v.done[-1], (v.queue as Array).size()])
	var where := c.heap.global_position
	if v.style != "wood":
		var g: Array = (v.get("given", []) as Array).filter(func(e: Dictionary) -> bool: return e.id == "log")
		t.ok(not g.is_empty(), "брёвна лежат штабелем брёвен: %s" % [g.map(func(e: Dictionary) -> String: return "%.1f" % float(e.n))])
		if g.is_empty():
			return
		where = G.arr_xf(g[0].xf).origin
		var h: Array = c.gifts._heaps.filter(func(e: Array) -> bool: return e[0].id == "log")
		if h.size() == 1:  # строитель мог только что взять бревно: штабель перекладывают не в тот же миг
			await t.till(func() -> bool: return (h[0][1] as SitePile).amount() == ceili(float(g[0].n) - 0.02), 5.0)
		t.ok(h.size() == 1 and (h[0][1] as SitePile).id == "log" and (h[0][1] as SitePile).amount() == ceili(float(g[0].n) - 0.02), "и видны как брёвна: %d" % (0 if h.is_empty() else (h[0][1] as SitePile).amount()))
	var far := G.flat(where - (v.site as Vector3)).length()
	t.ok(far < Gifts.NEAR and far > 2.5, "штабель у будущего дома: %.1f м от середины" % far)
	t.ok(G.world.road(where.x, where.z) < 0.15, "не на дороге: %.2f" % G.world.road(where.x, where.z))
	await _again(t, v, c)
	await _mine(t, v)
	await _used(t, v, c)


## Подобрал своё обратно, положил снова: имя не растёт, пока никто не взял. И что житель выронил, второй раз не в счёт.
func _again(t: Node, v: Dictionary, c: Crew) -> void:
	G.sky.time = floorf(G.sky.time) + 0.40  # до обеда далеко: с полудня до часу чужого не носят
	var r0 := int(v.rep)
	var p: Vector3 = t.open(v.fire + Vector3(5, 0, 5))
	p.y = G.world.top(p.x, p.z) + 0.3
	for i in 5:
		var b := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, p), Vector3.ZERO)
		await t.sec(0.5)
		b.queue_free()
	t.ok(int(v.rep) == r0, "положил и забрал пять раз: имя прежнее %d" % int(v.rep))
	var b := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, p), Vector3.ZERO)
	var q: Array = []
	var i := b.get_instance_id()
	# Бревно могло скатиться по склону: ищем носильщика там, где оно лежало последним.
	var at := [p]
	await t.till(func() -> bool:
		if not is_instance_id_valid(i):
			return true
		at[0] = (instance_from_id(i) as Node3D).global_position
		return false, 120.0)  # все при деле: поднимет тот, кто первым кончит своё
	q.assign(G.folk.people.filter(func(o: Person) -> bool: return is_instance_valid(o) and o.village == v and not o._steps.is_empty() and o._steps[0].do == "drop" and o._steps[0].carry == "log" and o.global_position.distance_to(at[0]) < 5.0))
	if q.is_empty():
		_why(v, at[0])
	t.ok(not q.is_empty(), "житель взял бревно в руки")
	if q.is_empty():
		return
	var r1 := int(v.rep)
	t.ok(r1 > r0, "за него спасибо: %d -> %d" % [r0, r1])
	var all := _all(v, c)
	var fell_at := (q[0] as Person).global_position
	(q[0] as Person)._drop_steps()
	await t.sec(0.3)
	var left := G.loose.get_children().filter(func(n: Node) -> bool: return n is LooseItem and not n.is_queued_for_deletion() and (n as LooseItem).st.id == "log" and n.has_meta("own") and (n as LooseItem).global_position.distance_to(fell_at) < 4.0)
	t.ok(left.size() == 1, "отвлёкся - бревно лежит на земле, а не пропало: %d" % left.size())
	await t.till(func() -> bool: return G.loose.get_children().all(func(n: Node) -> bool: return not n is LooseItem or (n as LooseItem).st.id != "log") and (v.get("hands", []) as Array).is_empty(), 60.0)
	t.ok(int(v.rep) == r1, "подняли снова - второй раз не благодарят: %d" % int(v.rep))
	print("    всего материала было ", snappedf(all, 0.1), ", стало ", snappedf(_all(v, c), 0.1))


## Почему за вещью не пришли: чем занят каждый и что о ней думает артель.
func _why(v: Dictionary, at: Vector3) -> void:
	var g: Gifts = (v.crew as Crew).gifts
	print("    час %.1f, носят %s, пора взять %d, в руках %d, стадия «%s», очередь %d, запас %.1f, у своей постройки %s, лежит %s" % [G.sky.hour(), g._work(), g._due().size(), (v.get("hands", []) as Array).size(), v.get("stage", ""), (v.queue as Array).size(), (v.crew as Crew).pile, Gifts._his(at), G.loose.get_children().filter(func(n: Node) -> bool: return n is LooseItem and (n as LooseItem).st.id == "log").map(func(n: Node) -> String: return "%.0f м, занято %s, ход %.1f" % [(n as LooseItem).global_position.distance_to(at), (v.crew as Crew).taken(n.get_instance_id()), (n as LooseItem).linear_velocity.length()])])
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and is_same((q as Person).village, v):
			var o := q as Person
			print("      %s %s, до вещи %.0f м, через %.0f с, кладёт %s, шаги %s" % [o.role, o.state, o.global_position.distance_to(at), o._t, (v.crew as Crew).lays(o), o._steps.map(func(e: Dictionary) -> String: return str(e.do))])


## Своё у своей постройки не трогают, а как разобрал её - забирают.
func _mine(t: Node, v: Dictionary) -> void:
	G.sky.time = floorf(G.sky.time) + 0.40
	var p: Vector3 = v.fire + Vector3(-6, 0, 6)
	p.y = G.world.top(p.x, p.z)
	var id: int = G.build.add("log", Transform3D(Basis.IDENTITY, p + Vector3(0, 0.16, 0)), Vector3(4, 0.32, 0.32), {}, true)
	var at := p + Vector3(0, 0.3, 1.2)
	t.ok(not Gifts.wants("log", at), "у своей постройки не заберут, и подпись это знает")
	var b := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, at), Vector3.ZERO)
	await t.sec(12.0)
	t.ok(is_instance_valid(b) and not b.is_queued_for_deletion(), "двенадцать секунд лежит на месте")
	G.build.remove(id)
	var i := b.get_instance_id()
	var gone: bool = await t.till(func() -> bool: return not is_instance_id_valid(i), 90.0)  # все при деле: берёт тот, кто первым закончит своё
	if not gone:
		_why(v, at)
	t.ok(gone, "постройку убрал - бревно унесли")


## Дом растёт, и подаренное уходит в него.
func _used(t: Node, v: Dictionary, c: Crew) -> void:
	var was := _lots(v, "log")
	var n: int = v.queue.size()
	var plan: Array = (v.queue as Array).duplicate()
	# Основное деревня добывает сама, для проверки даём сразу.
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000 and not (v.queue as Array).is_empty() and n - v.queue.size() < 60:
		c.pile = 20.0 if v.style != "wood" else c.pile
		await t.sec(0.5)
	print("    дом: было %d деталей, осталось %d; брёвен %.1f -> %.1f, запас %.1f" % [n, v.queue.size(), was, _lots(v, "log"), c.pile])
	if v.queue.size() >= n and not v.queue.is_empty():
		print("    стоит: деталь ", v.queue[0].slice(0, 3), ", цена ", Crew.cost(v.queue[0]), ", хватает ", c.able(), ", час ", G.sky.hour(), ", дыр ", v.get("holes", []).size(), ", сносят ", v.has("tear"), ", люди ", G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and not q.kid).map(func(q: Person) -> Array: return [q.role, q.state, q.brain != null, q._steps.map(func(o: Dictionary) -> String: return str(o.get("do", "ride")))]))
	t.ok(v.queue.size() < n, "дом кладут: %d деталей" % (n - v.queue.size()))
	if v.style != "wood":
		# Подаренное ушло только на дерево: не больше, чем его в уложенных деталях.
		var wood := 0.0
		for q: Array in plan.slice(0, n - v.queue.size()):
			wood += Crew.cost(q) if Gifts.kin(q[0]) == "wood" else 0.0
		var used := maxf(0.0, was - _lots(v, "log")) * Gifts.unit("log")
		var held := 0.0
		for h: Dictionary in v.get("hands", []):
			held += float(h.n) * Gifts.unit(h.id) if h.id == "log" else 0.0
		t.ok(used <= wood + held + 0.02, "брёвна ушли в деревянные детали: взяли %.2f, в деталях дерева %.2f, в руках %.2f" % [used, wood, held])
		if _lots(v, "log") < 1.0:
			c.gifts.store("log", 3.0)  # прежние уже в доме: на балки кладём ещё
		# Дерево нужно не с первой детали: досмотрим до балок, а промежуток сложим разом.
		while not (v.queue as Array).is_empty() and Gifts.kin(v.queue[0][0]) != "wood":
			G.folk._put(v, v.queue.pop_front())
		if not (v.queue as Array).is_empty():
			var l := _lots(v, "log")
			c.pile = 0.0
			await t.till(func() -> bool: return _lots(v, "log") < l - 0.01, 120.0)
			if _lots(v, "log") > l - 0.01:
				print("    не взяли: очередь %s, хватает %s, запас %.1f, час %.1f, люди %s" % [v.queue.slice(0, 1).map(func(q: Array) -> Array: return q.slice(0, 3)), c.able(), c.pile, G.sky.hour(), G.folk.people.filter(func(q: Person) -> bool: return is_same(q.village, v)).map(func(q: Person) -> String: return "%s %s %s" % [q.role, q.state, q._steps.map(func(e: Dictionary) -> String: return str(e.do))])])
			t.ok(_lots(v, "log") < l, "брёвна пошли на балки и двери: %.2f -> %.2f" % [l, _lots(v, "log")])
	# Сохранение: подаренное и то, что в руках, на месте.
	var d := G.folk.save()
	var e: Dictionary = d[v.id]
	t.ok(e.has("given") and not e.has("crew"), "подаренное сохраняется: %s" % [(e.given as Array).map(func(g: Dictionary) -> String: return "%s %.1f" % [g.id, float(g.n)])])


func _lots(v: Dictionary, id: String) -> float:
	var n := 0.0
	for g: Dictionary in v.get("given", []):
		n += float(g.n) if g.id == id else 0.0
	return n


func _all(v: Dictionary, c: Crew) -> float:
	var n := c.pile + c.gifts.stock()
	for h: Dictionary in v.get("hands", []):
		n += float(h.n) * Gifts.unit(h.id)
	return n
