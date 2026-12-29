extends RefCounted
## Чужие отряды: путники (w), порядок и наказания (o), шахта (m), корабелы (s), беглецы (f), сохранение (r).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "wrmsf"
	var P := G.player
	var F := G.folk
	var N := F.gang
	N._next = 99.0
	var v: Dictionary = {}
	for q in F.around(P.global_position, 3):
		if q.style != "tent" and int(q.pop) >= 3 and v.is_empty():
			v = q
	v.pop = 9
	v.rep = 0
	await t.put(v.p + Vector3(6, 1.0, 6))
	await t.sec(5.0)
	var b: Gang.Band = null
	if only.contains("w") or only.contains("r") or only.contains("m") or only.contains("o"):
		var p := Gang.camp_for(P.global_position, 90.0, 150.0)
		t.ok(p != Vector3.INF, "место для стоянки: %.0f м" % (p.distance_to(P.global_position) if p != Vector3.INF else -1.0))
		if p == Vector3.INF:
			return
		t.ok(N.start(v, "wander", p), "путники собрались")
		b = N.list[-1]
		await t.put(p + Vector3(9, 1.0, 5))
		await t.sec(4.0)
		t.ok(b.squad.mates.size() >= 4 and b.squad.mates.all(func(m: Dictionary) -> bool: return b.squad.person(m) != null), "люди на месте: %d" % b.squad.mates.size())
		t.ok(b.seen, "заметили стоянку")
		Engine.time_scale = 3.0
		for i in 60:
			await t.sec(2.0)
			if b.squad._camp_next().is_empty():
				break
		Engine.time_scale = 1.0
		t.ok(b.squad.camp.get("fire", false) and int(b.squad.camp.huts) > 0, "лагерь встал: огонь %s, шалашей %d" % [b.squad.camp.get("fire", false), int(b.squad.camp.huts)])
		await Y._look(t, p + Vector3(0, 0.8, 0), Vector3(8, 4.5, 8), "gg_camp")
	if only.contains("w"):
		var m0 := b.lead()
		var q0: Person = b.squad.person(m0)
		print("    ", q0.title() if q0.brain == null else q0.brain.label(q0).replace("\n", " | "))
		_acts(P, q0)
		t.ok(P.acts.list.size() == 1, "вожак: %s" % _names(P))
		v.rep = -40
		(P.acts.list[0].fn as Callable).call()
		t.ok(G.hud.name_open == "join" and not b.me, "сперва спрашивают: идёшь ли к ним")
		(G.hud.screen as JoinScreen)._go(b.enlist.bind(q0))
		t.ok(not b.me, "с худой славой не берут")
		v.rep = 0
		(P.acts.list[0].fn as Callable).call()
		(G.hud.screen as JoinScreen)._go((G.hud.screen as JoinScreen).o.yes)
		t.ok(b.me and not b.job.is_empty(), "взяли, дело: %s" % (b.order() if not b.job.is_empty() else "-"))
		var pays := 0
		for what: String in ["wood", "stone", "fiber", "food"]:
			b.ask = ""
			b.job = {"what": what, "got": 0.0, "need": float(Gang.NEED[what])}
			P.bag.gain({"id": {"wood": "log", "stone": "stone", "fiber": "fiber", "food": "bread"}[what], "n": 20 if what != "wood" else 2})
			if what == "wood":
				P.bag.gain({"id": "plank", "n": 10})
			_acts(P, q0)
			var c0: int = P.bag.count("coin")
			var s0: int = b.squad.count("stone")
			var first: Dictionary = P.acts.list[0]
			(first.fn as Callable).call()
			if P.bag.count("coin") > c0:
				pays += 1
			else:
				print("    не заплатили за ", what, ": ", first.n, " ", b.job)
		t.ok(pays == 4 and b.trust == 4, "все поручения приняты и оплачены: %d, доверие %d" % [pays, b.trust])
		t.ok(b.squad.count("stone") > 0, "сданное легло в запас")
		b.ask = ""
		b.give_job(q0)
		b.ask = ""
		if b.job.is_empty():
			b.give_job(q0)
			b.ask = ""
			b.trust = 0
			b.give_job(q0)
		var was: String = b.job.what
		b.trust = 0
		b.give_job(q0)
		t.ok(b.job.what != was, "другая работа: %s -> %s" % [was, b.job.what])
		b.trust = 4
		P.food = 20.0
		var hour := G.sky.time
		G.sky.time = floorf(G.sky.time) + 7.0 / 24.0  # пайку раздают утром и вечером
		_acts(P, q0)
		for o: Dictionary in P.acts.list:
			if o.n == "Взять пайку":
				(o.fn as Callable).call()
		t.ok(P.food > 50.0, "накормили: %.0f" % P.food)
		_acts(P, q0)
		t.ok(not P.acts.list.any(func(o: Dictionary) -> bool: return o.n == "Взять пайку"), "второй раз подряд не кормят")
		G.sky.time = hour
		# Живут по-своему.
		var saw := {}
		Engine.time_scale = 3.0
		for i in 25:
			await t.sec(2.0)
			for m: Dictionary in b.squad.mates:
				var q: Person = b.squad.person(m)
				if q and not q._steps.is_empty():
					saw[q._steps[0].do] = true
		Engine.time_scale = 1.0
		t.ok(saw.size() >= 2, "заняты делом: %s" % ", ".join(saw.keys()))
		t.ok(F.squad.mates.is_empty(), "мой отряд пуст: чужие не считаются")
		# К себе.
		var one: Dictionary = b.squad.mates[-1]
		var q1: Person = b.squad.person(one)
		b.join_me(q1, one)
		await t.sec(2.0)
		t.ok(F.squad.mates.size() == 1 and F.squad.person(one) != null and not one in b.squad.mates, "%s теперь со мной" % one.name)
		F.squad.mates.clear()
		if is_instance_valid(q1):
			F.people.erase(q1)
			q1.queue_free()
		# Перешли на новое место.
		var from := b.at
		b.move = 0.0
		G.sky.time = floorf(G.sky.time) + 1.36
		await t.sec(4.0)
		t.ok(b.at.distance_to(from) > 60.0, "сменили стоянку: %.0f м" % b.at.distance_to(from))
		Engine.time_scale = 3.0
		var near := 0
		for i in 100:
			await t.sec(3.0)
			near = b.squad.mates.filter(func(m: Dictionary) -> bool: return G.vec(m.at).distance_to(b.at) < 45.0).size()
			if near >= b.squad.mates.size() - 1:
				print("    дошли за ", i * 3, " с")
				break
		Engine.time_scale = 1.0
		for m: Dictionary in b.squad.mates:
			var q := b.squad.person(m)
			if G.vec(m.at).distance_to(b.at) >= 45.0:
				print("      отстал ", m.name, " до места ", snappedf(G.vec(m.at).distance_to(b.at), 1), " м, приказ ", m.job, " ", "%s %s %s" % [q.brain.task, q.state, str(q._steps.slice(0, 2)).left(400)] if q else "вдали", " ", q.global_position if q else G.vec(m.at), " место ", b.at)
		t.ok(near >= b.squad.mates.size() - 1, "дошли: %d из %d" % [near, b.squad.mates.size()])
		_acts(P, q0)
		for o: Dictionary in P.acts.list:
			if o.n == "Уйти из отряда":
				(o.fn as Callable).call()
		t.ok(not b.me and b.job.is_empty(), "ушёл из отряда")
	if only.contains("o"):
		await _strict(t, b, v)
	if only.contains("r"):
		b.me = true
		b.job = {"what": "wood", "got": 1.0, "need": 4.0}
		var n := b.squad.mates.size()
		var keep: Array = JSON.parse_string(JSON.stringify(N.save()))
		b.close()
		N.list.clear()
		await t.sec(1.0)
		N.restore(keep)
		b = N.list.filter(func(q: Variant) -> bool: return q.me)[0]  # ватаг бывает две, наша - где игрок свой
		t.ok(b.me and b.squad.mates.size() == n and b.squad.host == b and b.job.what == "wood", "сохранение: людей %d из %d, игрок в ней %s, хозяин свой %s, дело %s, ватаг %d" % [b.squad.mates.size(), n, b.me, b.squad.host == b, b.job, N.list.size()])
		await t.put(b.at + Vector3(7, 1.0, 7))
		# Вожак мог отстать при переходе: доходит сам.
		Engine.time_scale = 3.0
		await t.till(func() -> bool: return b.squad.person(b.lead()) != null and b.squad.person(b.lead()).global_position.distance_to(b.at) < 45.0, 60.0)
		Engine.time_scale = 1.0
		t.ok(b.squad.person(b.lead()) != null, "после загрузки вожак на месте: %.0f м" % G.vec(b.lead().at).distance_to(b.at))
	if only.contains("m"):
		await t.put(b.at + Vector3(7, 1.0, 7))
		await t.sec(3.0)
		G.sky.time = floorf(G.sky.time) + 1.36
		b.me = true
		b.trust = 2
		b.ask = "mine"
		b.job = {}
		var q0: Person = b.squad.person(b.lead())
		_acts(P, q0)
		t.ok(P.acts.list.size() == 2, "шахта: %s" % _names(P))
		(P.acts.list[1].fn as Callable).call()
		t.ok(b.ask == "" and not b.job.is_empty() and not b.job.what in ["prop", "dirt", "ore"], "отказался: %s" % b.order())
		b.id = "1"
		while absi(hash(b.id)) % 4 != 1:
			b.id += "1"
		b.dig()
		for i in 60:
			await t.sec(0.5)
			if not b.squad.mine.has("seek"):
				break
		print("    жила: ", b.squad.mine.get("id", "нет"), " ход ", int(Mine.length(b.squad.mine)) if b.squad.mine.has("pts") else 0, " м")
		if b.squad.mine.is_empty():
			await t.sec(4.0)
			t.ok(not b.job.is_empty() and not b.job.what in ["prop", "dirt", "ore"], "жилы нет - дали другое дело: %s" % str(b.job))
		else:
			t.ok(b.job.what == "prop", "просят подпорки")
			P.bag.gain({"id": "log", "n": 3})
			b.deliver(q0)
			t.ok(b.job.what in ["dirt", "ore"], "дальше: %s" % b.order())
			Engine.time_scale = 4.0
			var best := [0.0, 0, 0]
			var stone := b.squad.count("stone")
			var doing := {}
			for i in 90:
				await t.sec(2.0)
				G.sky.time = floorf(G.sky.time) + 0.4
				if b.squad.mine.is_empty():
					break
				best = [maxf(best[0], float(b.squad.mine.k)), maxi(best[1], int(b.squad.mine.frames)), maxi(best[2], int(b.squad.mine.got))]
				for m: Dictionary in b.squad.mates:
					var q: Person = b.squad.person(m)
					if q and not q._steps.is_empty():
						doing[q._steps[0].do] = int(doing.get(q._steps[0].do, 0)) + 1
				if best[1] > 0 and best[0] > 5.0:
					break
			Engine.time_scale = 1.0
			t.ok(best[0] > 2.0, "копают: ход %.1f м, крепей %d, руды %d, камня в запасе +%d, дела %s, кончилась: %s" % [best[0], best[1], best[2], b.squad.count("stone") - stone, doing, b.squad.mine.is_empty()])
			if not b.squad.mine.is_empty():
				await (load("res://tests/run_yard.gd").new() as RefCounted)._look(t, G.vec(b.squad.mine.pts[0]) + Vector3(0, 1.0, 0), Vector3(6, 3.5, 6), "gg_mine")
			P.bag.gain({"id": "dirt", "n": 16})
			b.job = {"what": "dirt", "got": 0.0, "need": 5.0}
			var c0: int = P.bag.count("coin")
			b.deliver(q0)
			t.ok(P.bag.count("coin") > c0, "вынос земли засчитан")
	if b:
		b.close()
		N.list.clear()
	if only.contains("s"):
		await _ships(t, Y)
	if only.contains("f"):
		await _fled(t, Y, v)


## Чем больше отряд, тем строже: сроки, перекличка, удержания, беглецы в отряде.
func _strict(t: Node, b: Gang.Band, v: Dictionary) -> void:
	var P := G.player
	var F := G.folk
	while b.squad.mates.size() > 4:
		var m: Dictionary = b.squad.mates[-1]
		var q := b.squad.person(m)
		b.squad.mates.erase(m)
		if q:
			F.people.erase(q)
			q.queue_free()
	t.ok(b.strict() == 1.0, "вчетвером порядок простой: %.1f" % b.strict())
	# Беглецы прибиваются к путникам.
	F.exodus.bands.clear()
	v.pop = 7
	v.erase("razed")
	F.exodus.raze(v, false)
	var f: Dictionary = F.exodus.bands[0]
	var n := (f.men as Array).size()
	f.step = "walk"
	f.at = G.arr(b.at + Vector3(20, 0, 0))
	F.gang._gather()
	t.ok(b.squad.mates.size() == 7 and (f.men as Array).size() == n - 3, "беглецы прибились: в отряде %d, в ватаге %d" % [b.squad.mates.size(), (f.men as Array).size()])
	await t.sec(4.0)
	t.ok(b.squad.mates.all(func(m: Dictionary) -> bool: return b.squad.person(m) != null), "новые люди вышли к костру")
	F.exodus._hide(f)
	F.exodus.bands.clear()
	t.ok(b.strict() > 2.0, "всемером порядок строгий: %.1f" % b.strict())
	var q0: Person = b.squad.person(b.lead())
	v.rep = 0
	b.enlist(q0)
	t.ok(float(b.job.due) - G.sky.time < 1.0, "срок короче: %.2f сут." % (float(b.job.due) - G.sky.time))
	b.job.due = G.sky.time - 0.1
	b._wait = 0.0
	await t.sec(1.0)
	t.ok(b.late == 1 and b.fine > 0 and b.me, "опоздал - удержат %d" % b.fine)
	b.job = {"what": "stone", "got": 0.0, "need": 4.0, "due": G.sky.time + 1.0}
	P.bag.gain({"id": "stone", "n": 16})
	var c0: int = P.bag.count("coin")
	b.deliver(q0)
	t.ok(P.bag.count("coin") - c0 < 11 and P.bag.count("coin") > c0 and b.fine == 0, "доля с удержанием: %d" % (P.bag.count("coin") - c0))
	b.late = 0
	b.ask = ""
	G.sky.time = floorf(G.sky.time) + 0.92
	b.squad.mine = {}
	P.set_physics_process(false)
	P.global_position = b.at + Vector3(75, 25, 0)
	b._wait = 0.0
	await t.sec(1.5)
	t.ok(b.late == 1, "ночью не у костра - замечание")
	# В строгом отряде сперва наказывают, а гонят того, кого уже наказывали.
	var idle := func() -> bool: return F.culprit.cases.any(func(o: Dictionary) -> bool: return o.k == "idle") or F.culprit.talk.get("case", {}).get("k", "") == "idle"
	for i in 2:  # прежнее дело сдано, а новое ночью могут и не дать
		b.job = {"what": "stone", "got": 0.0, "need": 4.0, "due": G.sky.time - 0.1}
		b._wait = 0.0
		await t.sec(1.0)
	t.ok(b.me and idle.call(), "на третий раз - под стражу, ещё не гонят")
	F.culprit.clear()
	F.culprit.cases.clear()
	F.culprit.book[b.id] = [G.sky.time]
	b.job = {"what": "stone", "got": 0.0, "need": 4.0, "due": G.sky.time - 0.1}
	b._wait = 0.0
	await t.sec(1.0)
	t.ok(not b.me, "наказан, а всё бездельничает - прогнали")
	F.culprit.book.clear()
	P.set_physics_process(true)
	G.sky.time = ceilf(G.sky.time) + 0.36
	await t.put(b.at + Vector3(6, 1.0, 5))
	await t.sec(3.0)
	q0 = b.squad.person(b.lead())
	b.enlist(q0)
	for i in 2:
		b.ask = ""
		b.refuse(q0)
	t.ok(b.me, "два отказа терпят")
	b.ask = ""
	b.refuse(q0)
	t.ok(not b.me, "третий - нет")
	b.enlist(q0)
	P.bag.gain({"id": "coin", "n": 60})
	c0 = P.bag.count("coin")
	P.global_position = q0.global_position + Vector3(1.5, 0.3, 0)
	b.hurt(q0, b.lead())
	t.ok(b.me and P.bag.count("coin") == c0 and F.culprit.cases.any(func(o: Dictionary) -> bool: return o.k == "fight"), "ударил своего - разберутся по порядку")
	for i in 4:
		b.hurt(q0, b.lead())
	t.ok(not b.me and P.bag.count("coin") == c0 - 44, "бьёт дальше - отобрали заработанное, %d, и прогнали" % (c0 - P.bag.count("coin")))
	F.culprit.clear()
	F.culprit.cases.clear()


func _acts(P: Node, q: Person) -> void:
	P.acts.list.clear()
	P.acts.label = ""
	q.brain.options(P.acts, q)


func _names(P: Node) -> String:
	return ", ".join(P.acts.list.map(func(o: Dictionary) -> String: return o.n))


func _ships(t: Node, Y: RefCounted) -> void:
	var P := G.player
	var F := G.folk
	var N := F.gang
	var b: Gang.Band = null
	var v: Dictionary = {}
	for q in F.around(P.global_position, 5):
		if v.is_empty() and q.style != "tent" and F._shore(q) and not F._yard(q).is_empty() and Harbor.water(q, 14.0) > 1.6:
			for o in F.around(q.p, 3):
				if v.is_empty() and o.id != q.id and F._shore(o) and not Harbor.fairway(Harbor.dock(q, 7.0), Harbor.dock(o, 7.0), 1.2).is_empty():
					v = q
	t.ok(not v.is_empty(), "берег для корабелов у деревни %s" % v.get("name", "-"))
	if v.is_empty():
		return
	v.pop = 9
	# Место у воды ищут там же, где у деревни стапель, но поодаль.
	for i in 40:
		var c := Gang.camp_for(v.p, 60.0, 190.0)
		if c != Vector3.INF and N.start(v, "ship", c):
			b = N.list[-1]
			break
	t.ok(b != null, "корабелы нашли берег")
	if b == null:
		return
	G.sky.time = floorf(G.sky.time) + 1.34
	b.hull.last = G.sky.time
	b.hull.got = 0.0
	await t.put(b.at + Vector3(6, 1.0, 6))
	await t.sec(7.0)
	t.ok(is_instance_valid(b.ship) and int(b.hull.stage) == 0, "заложили: %s" % b.hull.kind)
	b.me = true
	b.trust = 1
	var seen := {}
	var parts := 0
	var rose := true
	var lost_ := false
	for k: float in [0.35, 0.65, 0.9]:
		b.hull.got = float(b.hull.need) * k
		# На глазах корпус растёт по детали: ждём, пока стадию доставят.
		var want: int = {0.35: 1, 0.65: 2, 0.9: 3}[k]
		Engine.time_scale = 4.0
		for i in 60:
			await t.sec(4.0)
			G.sky.time = floorf(G.sky.time) + 1.34 - 1.0 if G.sky.hour() > 17.0 else G.sky.time
			b.hull.got = float(b.hull.need) * k
			if int(b.hull.stage) >= want:
				break
			if not lost_ and is_instance_valid(b.ship) and not (b.hull.props as Array).all(func(n: int) -> bool: return G.build.parts.has(n)):
				lost_ = true
				print("      подпорка пропала: осталось %s из %s, у борта %s" % [(b.hull.props as Array).filter(func(n: int) -> bool: return G.build.parts.has(n)), b.hull.props, b.squad.mates.map(func(m: Dictionary) -> String:
					var w: Person = b.squad.person(m)
					return "%.0f м %s" % [w.global_position.distance_to(b.ship.global_position), w._steps[0] if not w._steps.is_empty() else w.state] if w else "нет")])
			if i % 8 == 0:
				print("      стадия %d, нужна %d, деталей %d, осталось %s, у борта %s" % [int(b.hull.stage), want, b.ship.parts.size(), b._fit._todo.size() if b._fit else "-", b.squad.mates.map(func(m: Dictionary) -> String:
					var w: Person = b.squad.person(m)
					return "%.0f м %s" % [w.global_position.distance_to(b.ship.global_position), w._steps[0].do if not w._steps.is_empty() else w.state] if w else "нет")])
		Engine.time_scale = 1.0
		rose = rose and is_instance_valid(b.ship) and b.ship.parts.size() > parts
		parts = b.ship.parts.size() if is_instance_valid(b.ship) else 0
		if k == 0.65:
			Engine.time_scale = 2.0
			for i in 60:
				if seen.has("build"):
					break
				await t.sec(1.5)
				for m: Dictionary in b.squad.mates:
					var q: Person = b.squad.person(m)
					if q and not q._steps.is_empty():
						seen[q._steps[0].do] = true
			Engine.time_scale = 1.0
			b.hull.got = float(b.hull.need) * 0.65
			await Y._look(t, b.ship.global_position + Vector3(0, 1.0, 0), Vector3(8, 4.5, 8), "gg_ship")
	t.ok(rose, "корпус растёт по стадиям, деталей %d" % parts)
	var off := b.ship.global_position.distance_to(G.arr_xf(b.hull.to).origin) if is_instance_valid(b.ship) else INF
	t.ok(off < 1.0 and not b.ship in Harbor.ships_of(b.home()), "недостроенный корпус стоит, где заложили, и в рейс его не берут: сдвинут на %.1f м" % off)
	t.ok(seen.has("build"), "у корпуса стучат: %s" % ", ".join(seen.keys()))
	var props: Array = (b.hull.props as Array).duplicate()
	t.ok(props.size() == 4 and props.all(func(i: int) -> bool: return G.build.parts.has(i)), "стоит на подпорках: %s, целы %d" % [props, props.filter(func(i: int) -> bool: return G.build.parts.has(i)).size()])
	b.job = {"what": "wood", "got": 0.0, "need": 4.0}
	P.bag.gain({"id": "log", "n": 4})
	var g0 := float(b.hull.got)
	var q0: Person = b.squad.person(b.lead())
	b.deliver(q0)
	t.ok(float(b.hull.got) >= g0 + 3.9, "мои брёвна пошли в корпус")
	b.hull.got = float(b.hull.need) * 1.01
	# Подпорки выбивают и спускают люди.
	Engine.time_scale = 4.0
	for i in 60:
		await t.sec(4.0)
		if not b in N.list:
			break
	Engine.time_scale = 1.0
	t.ok(not b in N.list, "спустили")
	t.ok(props.all(func(i: int) -> bool: return not G.build.parts.has(i)), "подпорки убрали")
	var tr: Dictionary = F.harbor.trips[-1] if not F.harbor.trips.is_empty() else {}
	t.ok(not tr.is_empty() and tr.get("hired", false) and int(tr.get("share", 0)) > 0, "рейс в деревню %s, доля %d" % [F.villages.get(tr.get("to", ""), {}).get("name", "-"), int(tr.get("share", 0))])
	if tr.is_empty():
		return
	var s: Vehicle = tr.ship
	await t.sec(2.0)
	t.ok(s._afloat and not s.sunk, "судно на воде")
	P.global_position = s.global_transform * Mate.on_deck(s, Vector3(0, 0, 0.5)) + Vector3(0, 0.3, 0)
	await t.sec(1.0)
	await Y._look(t, s.global_position + Vector3(0, 1.5, 0), Vector3(9, 5, 9), "gg_sail")
	P.global_position = s.global_transform * Mate.on_deck(s, Vector3(0, 0, 0.5)) + Vector3(0, 0.3, 0)
	var c0: int = P.bag.count("coin")
	F.harbor._wage(tr, s, v)
	t.ok(P.bag.count("coin") >= c0 + 30, "доля получена: %d" % (P.bag.count("coin") - c0))
	F.harbor.trips.erase(tr)
	F.harbor._crew_off(tr)


func _fled(t: Node, Y: RefCounted, v: Dictionary) -> void:
	var P := G.player
	var F := G.folk
	var E := F.exodus
	G.sky.time = floorf(G.sky.time) + 1.36
	await t.put(v.p + Vector3(7, 1.0, 7))
	await t.sec(6.0)
	v.pop = 7
	E.bands.clear()
	E.raze(v, false)
	t.ok(E.bands.size() == 1 and E.bands[0].kind == "fled" and int(v.pop) == 1, "уцелевшие уходят: %d, осталось %d" % [(E.bands[0].men as Array).size() if not E.bands.is_empty() else 0, int(v.pop)])
	if E.bands.is_empty():
		return
	var b: Dictionary = E.bands[0]
	t.ok(b.to != "" and b.to != v.id, "идут в деревню %s" % (F.villages[b.to].name if b.to != "" else "-"))
	E.raze(v, false)
	t.ok(E.bands.size() == 1, "второй раз подряд не разоряют")
	await t.sec(5.0)
	var men: Array = E._men.get(b.id, [])
	t.ok(men.size() >= 3, "видно людей: %d" % men.size())
	if men.is_empty():
		return
	var q: Person = men[0]
	print("    ", q.brain.label(q).replace("\n", " | "))
	P.bag.gain({"id": "bread", "n": 12})
	_acts(P, q)
	t.ok(P.acts.list.size() == 2, "можно: %s" % _names(P))
	await Y._look(t, q.global_position + Vector3(0, 1.0, 0), Vector3(5, 3, 5), "gg_fled")
	_acts(P, q)
	var r0 := int(F.villages[b.to].rep) if b.to != "" else 0
	(P.acts.list[0].fn as Callable).call()
	t.ok(b.has("fed") and (b.to == "" or int(F.villages[b.to].rep) > r0), "дал еды: добрая весть дошла")
	_acts(P, q)
	var n: int = (b.men as Array).size()
	(P.acts.list[-1].fn as Callable).call()
	await t.sec(1.0)
	t.ok(F.squad.mates.size() == 1 and (b.men as Array).size() == n - 1, "%s теперь в отряде" % q.pname)
	F.squad.mates.clear()
	men = E._men.get(b.id, [])
	b.step = "walk"
	Engine.time_scale = 3.0
	# Сперва просятся к игроку: стоят перед ним, пока ждут ответа. Не ответил - идут своей дорогой.
	await t.sec(0.5)
	t.ok(await t.till(func() -> bool: return not b.has("ring"), 30.0), "подождали ответа и пошли")
	var from := G.vec(b.at)
	for i in 9:
		await t.sec(2.0)
		if OS.has_environment("TRACE") and is_instance_valid(men[0]):
			var o: Person = men[0]
			print("      > шаг %s говорит %.1f сторонится %s вид %s скорость %s кадр %d: " % [b.step, o._talk, o._aside, o.state, o.velocity.snappedf(0.1), Engine.get_physics_frames()], "%s дорога %s, в обход воды %s, помехи %s, внутри %s, стена %s, упор %.1f, раз %d, выход %d" % [o.global_position.snappedf(0.1), Array(o._path).map(func(q: Vector3) -> Vector3: return q.snappedf(0.1)), Array(o._bank).slice(0, 2), Detour.near(o.global_position, o.global_position + Vector3(6, 0, 6)).map(func(r: Array) -> String: return "%s %.1f %.1f x %.1f" % [r[5], Route.gap(r, o.global_position), r[1], r[2]]), G.folk.at(o.global_position, 80.0).get("name", "-"), o.is_on_wall(), o._mark_t, o._path_v, o._way.size()])
			for k in o.get_slide_collision_count():
				var h := o.get_slide_collision(k)
				print("          задел %s норм %s в %s" % [h.get_collider(), h.get_normal().snappedf(0.1), h.get_position().snappedf(0.1)])
	Engine.time_scale = 1.0
	if G.vec(b.at).distance_to(from) <= 8.0:
		for o: Variant in men:
			if is_instance_valid(o):
				var w: Brain = (o as Person).brain
				print("      стоят: %s №%s %s, шаг %s, ночлег «%s», круг %s, дорога %s, застрял %.1f, просьба %s, видит землю %s" % [o.pname, w.get("i") if w else "-", o.state, b.step, b.nap, b.has("ring"), (b.way as Array).slice(0, 2), o._stuck, o._steps.size(), G.terrain.loaded(o.global_position)], {"говорит": o._talk, "сторонится": o._aside, "до игрока": o.global_position.distance_to(P.global_position), "скорость": o.velocity, "обход": o._block.size(), "путь": o._path.size(), "кадры": o.is_physics_processing()})
	t.ok(G.vec(b.at).distance_to(from) > 8.0, "без первого идут дальше: %.0f м" % G.vec(b.at).distance_to(from))
	# Дошли до места: без вины имя не страдает.
	var to: Dictionary = F.villages[b.to]
	var pop := int(to.pop)
	var r1 := int(to.rep)
	E._arrive(b, to.p)
	t.ok(int(to.pop) == pop + n - 1 and int(to.rep) == r1, "осели: %d -> %d, имя прежнее" % [pop, int(to.pop)])
	v.pop = 7
	v.erase("razed")
	E.raze(v, true)
	b = E.bands[-1]
	to = F.villages.get(b.to, {})
	if not to.is_empty():
		to.rep = 10
		E._arrive(b, to.p)
		t.ok(int(to.rep) <= -18 and to.has("banned"), "разорил сам: в деревне %s теперь %d" % [to.name, int(to.rep)])
	# Сохранение ватаги.
	v.pop = 7
	v.erase("razed")
	E.raze(v, true)
	var keep: Dictionary = JSON.parse_string(JSON.stringify(E.save()))
	t.ok(keep.bands[-1].blame == true and keep.bands[-1].kind == "fled", "пишется в сохранение")
	await t.sec(3.0)
	men = E._men.get(E.bands[-1].id, [])
	if not men.is_empty():
		_acts(P, men[0])
		t.ok(P.acts.list.is_empty(), "с виновником не разговаривают: %s" % men[0].brain.label(men[0]).replace("\n", " | "))
	E.bands.clear()
