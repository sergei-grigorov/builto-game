extends RefCounted
## Конец судна. k - к игроку в каюту: стучат, входят, запертую дверь выбивают; s - пустили ко дну с припасом; n - у берега, ходками;
## f - судно гибнет, команда уходит сама, молчащего капитана вяжут, уводят и винятся; c - то же, а он заперся в каюте;
## y - окрикнул и остался: подобрали, имя выросло; h - «держаться»; b - матрос из неоткрытой деревни после загрузки и правда про мешки; r - запись посередине; d - разобрали на стапеле, w - на воде.

var T: Node
var Y: RefCounted
var O: RefCounted
var crew: Squad
var B: Breaker
var _from := Vector3.ZERO


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	O = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.40
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ksnfcyhrdwb"
	_from = G.player.global_position
	for c: String in only:
		print("--- ", c)
		await call("_" + c)
		await _clean()


func _clean() -> void:
	if crew == null:
		return
	Engine.time_scale = 1.0
	if G.hud.screen:
		G.hud.close()
	for l: Variant in crew.boats.duplicate():
		if is_instance_valid(l):
			(l as Lighter)._drop()
	for m: Dictionary in crew.mates.duplicate():
		var q := crew.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	crew.mates.clear()
	crew.mend = Repair.new(crew)
	crew.breaker = Breaker.new(crew)
	crew.strip = Strip.new(crew)
	crew.court = Court.new(crew)
	crew.store = {}
	crew.ashore = false
	crew.depot = Vector3.INF
	for n: Node in G.game.vehicles.get_children():
		(n as Vehicle).lost = true
		n.queue_free()
	crew.vessel = null
	crew._vessel_at = Vector3.INF
	G.player.health = 100.0
	G.player.set_physics_process(true)
	await T.sec(0.6)


## Судно с командой на воде: model - образец, at - где, boats - сколько шлюпок на рострах.
func _ship(model: String, at: Vector3, men: int, boats: int, goods := [["bread", 40], ["waterskin", 20], ["axe_stone", 4], ["plank", 60], ["log", 6]]) -> Vehicle:
	var P := G.player
	crew = G.folk.crew
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 12, 14)
	await T.sec(6.0)
	var v := Shipwright.spawn(model, Transform3D(Basis(Vector3.UP, 0.5), Vector3(at.x, 0.2, at.z)))
	v.moored = true
	await T.sec(4.0)
	for i in 4:
		Hold.more(v)
	for q: Array in goods:
		Hold.put(v, q[0], q[1])
	O._hire(crew, G.folk.around(P.global_position, 3)[0], men)
	crew.vessel = v
	crew.store["boat"] = boats
	B = crew.breaker
	P.global_position = v.global_transform * (Mate.on_deck(v, Vector3(0.4, 0, v._len * 0.1)) + Vector3(0, 0.4, 0))
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	P.set_physics_process(true)
	await T.sec(3.0)
	T.ok(B.people(v).size() == men and Breaker.rides(v), "команда на борту: %d, игрок на палубе" % B.people(v).size())
	return v


## Ждать в игре, пока не сбудется; печатает ход дела.
func _wait(f: Callable, limit: float, k := 4.0) -> bool:
	Engine.time_scale = k
	var was := ""
	var t := 0.0
	while t < limit and not f.call():
		await T.sec(0.5)
		t += 0.5
		var v := B.ship()
		var now := "%s/%s %s" % [B.job.get("step", "-"), B.cap, B.boats.map(func(l: Lifeboat) -> String: return "%s%d" % [l._step, l.men.size()])]
		if now != was:
			was = now
			print("      %4.0f с: %s | вода %s | %s" % [t, now, "%.1f/%.1f" % [v.water, v._room] if v else "-", crew.mates.map(func(m: Dictionary) -> String:
				var q := crew.person(m)
				return "-" if q == null else str((q.brain as Mate).chore.get("k", q.state)))])
	Engine.time_scale = 1.0
	return f.call()


## Кто чем занят: печатают, когда команда не делает своего.
func _men(v: Vehicle) -> void:
	print("    судно: вода %.2f из %.2f, течей %d, поломок %d, море %s, у берега %s, вёдра %s" % [v.water, v._room, crew.mend.leaks.size(), crew.mend.wrecks.size(), crew.sea, crew.ashore, not crew.mend._means("bucket").is_empty()])
	print("    гибель: ", {"дело": B.job.get("k", "-"), "шаг": B.job.get("step", "-"), "запас м": Breaker.spare_height(v), "запас м3": Breaker.spare_of(v), "в минуту": B._rate * 60.0, "осталось с": B._left(), "палуба": Repair.rail(v, 0.0, 1.0).y, "борт": Breaker._gunwale(v), "море у палубы": G.water.level(v.global_transform * Vector3(0, Repair.rail(v, 0.0, 1.0).y, 0)), "судно y": v.global_position.y, "ярусы": Berth.levels(v).map(func(l: Dictionary) -> Array: return [snappedf(l.y, 0.01), l.wide.get(0, [])]), "размер": [v._len, v._wide], "вес": v.mass, "дыр": v.bilge.holes.size(), "шлюпок": B.boats.size()})
	for m: Dictionary in crew.mates:
		var q := crew.person(m)
		var b := q.brain as Mate if q else null
		print("    ", m.name, " ", "нет человека" if b == null else {"роль": m.role, "пост": b.post.get("at"), "судно": b.ship == v, "берег": b.shore, "дело": b.chore.get("k", ""), "ноша": b.duty, "лежит": b.down, "вид": q.state, "шагает": q.is_physics_processing(), "от борта": snappedf(q.global_position.distance_to(v.global_position), 0.1)})


## Каюта с настоящей дверью: у образцов переборки дощатые, без створки, поэтому в кормовой трети ставим свою, как ставит игрок.
func _cabin(v: Vehicle) -> Dictionary:
	var c := _room(v)
	if not c.is_empty():
		return c
	var y := Yard.ship_of(v.bilge.keel_piece)
	for rib in y.ribs:
		if absf(float(rib.data.x)) < y.len() * 0.16 or float(rib.data.x) > 0.0:
			continue
		for d in y.decks:
			var r := Yard._plan_bulk(y, Vector3(float(rib.data.x), float(d.data.y) + Shaped.KEEL.x * 0.5 + 0.1, 0), true)
			if not r.has("data"):
				continue
			v.attach("plank", r.xf, r.size, r.data)
			c = _room(v)
			if not c.is_empty():
				return c
			v._free_part(v.parts[-1], true)
	return {}


func _room(v: Vehicle) -> Dictionary:
	for p in v.parts:
		if p.data.get("form", "") == "bulk" and not Shaped.doors_of(p.data).is_empty():
			for l: Dictionary in Berth.levels(v):
				if absf(p.xf.origin.y - float(l.y) - 0.9) > p.size.y * 0.5:
					continue
				for e: float in [1.0, -1.0]:
					var at := Vector3(0, float(l.y) + 0.05, p.xf.origin.z + e * 1.7)
					var w: Array = l.wide.get(floori(at.z / 0.25), [])
					if not w.is_empty() and float(w[1]) - float(w[0]) > 1.6 and e * p.xf.origin.z > 0.0:
						return {"p": p, "at": at, "out": Vector3(0, at.y, p.xf.origin.z - e * 2.0)}
	return {}


func _k() -> void:
	var v: Vehicle = await _ship("galleon", Y._sea(), 3, 1)
	var c := _cabin(v)
	T.ok(not c.is_empty(), "каюта с дверью есть")
	if c.is_empty():
		return
	var P := G.player
	P.set_physics_process(false)
	var stay := func() -> void:
		P.global_position = v.global_transform * (c.at as Vector3)
	stay.call()
	var q := crew.person(crew.mates[0])
	var mind := q.brain as Mate
	# Место на палубе матрос берёт на своём первом шаге, а на медленной машине его надо дождаться.
	var up: bool = await T.till(func() -> bool: return mind.post.has("at"), 5.0)
	T.ok(up and q.hover <= 0.0, "матрос сразу на посту, а не ждёт набережной")
	if not up:
		_men(v)
		return
	var g := {}
	for n: Dictionary in Knock.way(v, mind.post.at, c.at):
		if n.has("gate"):
			g = n.gate
	T.ok(not g.is_empty(), "дорога к игроку идёт через дверь, точек %d" % Knock.way(v, mind.post.at, c.at).size())
	if g.is_empty():
		return
	Knock.swing(Knock.leaf(v, g), v, g.i, false)
	T.ok(Knock.shut(v, g) and not Knock.door_to(v, mind.post.at).is_empty(), "дверь закрыта")
	# Доклад: стучит, входит, выходит, закрывает.
	var seen := {}
	var box := {"o": Knock.call_on(q, v), "jump": 0.0}  # лямбда видит только содержимое словаря, а не новые значения переменных
	T.ok(box.o.at_door, "на пути дверь")
	var tick := func(limit: float, done: Callable) -> void:
		var t := 0.0
		while t < limit and not done.call():
			var was: Vector3 = mind.post.at
			stay.call()
			if not box.o.step(0.05):
				seen.over = true
				break
			box.jump = maxf(box.jump, was.distance_to(mind.post.at))
			seen[box.o.state] = true
			t += 0.05
			if int(t * 20.0) % 40 == 0:
				await T.sec(0.02)
	await tick.call(90.0, func() -> bool: return box.o.state == "in")
	T.ok(seen.has("walk") and seen.has("knock") and seen.has("in"), "шёл, постучал, вошёл: %s" % str(seen.keys()))
	T.ok(not Knock.shut(v, g) and (mind.post.at as Vector3).distance_to(c.at) < 1.6, "дверь открыл, стоит рядом: %.1f м" % (mind.post.at as Vector3).distance_to(c.at))
	T.ok(box.jump > 0.01 and box.jump < 0.2, "без скачков: шаг %.2f м" % box.jump)
	box.o.leave()
	await tick.call(90.0, func() -> bool: return seen.has("over"))
	T.ok(seen.has("over") and Knock.shut(v, g), "вышел и закрыл за собой")
	# Заперто: докладчик стоит снаружи.
	var side := 1 if ((Knock.leaf(v, g).xf.affine_inverse()) * (c.at as Vector3)).x > 0.0 else -1
	Knock.lock(Knock.leaf(v, g), v, g.i, side)
	seen.clear()
	box.o = Knock.call_on(q, v)
	await tick.call(60.0, func() -> bool: return box.o.state == "shut")
	T.ok(box.o.state == "shut" and Knock.shut(v, g), "заперто - стоит снаружи и не ломает")
	box.o.drop()
	# Бунт: без стука, дверь с петель.
	mind.visit = {}
	var t := 0.0
	var there := false
	while t < 90.0 and not there:
		stay.call()
		there = Knock.enter(mind, q, 0.05)
		t += 0.05
		if int(t * 20.0) % 40 == 0:
			await T.sec(0.02)
	T.ok(there and Knock.broke(Knock.leaf(v, g).data, g.i), "вломился: дверь выбита, за %.0f с" % t)
	mind.visit = {}
	Knock.fix(Knock.leaf(v, g), v, g.i)
	T.ok(Knock.shut(v, g) and not Knock.broke(Knock.leaf(v, g).data, g.i), "навесили заново")


func _s() -> void:
	var v: Vehicle = await _ship("cutter", Y._sea(), 5, 2)
	var P := G.player
	var p := B.plan(v)
	print("    ", B.brief(v))
	T.ok(int(p.seats) >= 6 and int(p.men) == 6 and int(p.wet) == 0, "мест %d, людей %d" % [p.seats, p.men])
	T.ok(not (p.take as Array).is_empty() and p.take[0][0] == "waterskin", "первой берут воду")
	var spirit := Regard.spirit(crew)
	T.ok(B.sink(true) != "" and B.on() and B.boats.size() == 2, "приказ принят: шлюпок %d" % B.boats.size())
	var said := crew.command("go")
	T.ok(not crew.go, "другие приказы не слушают: %s" % said)
	var best := {"w": 0.0, "load": 0.0, "low": 0.0}
	var ok: bool = await _wait(func() -> bool:
		best.w = maxf(best.w, v.water if is_instance_valid(v) else 0.0)
		for l in B.boats:
			best.load = maxf(best.load, l.weight())
		if B.cap == "ask":
			B.answer("sit")
		if B.cap == "go" and B.boats[0]._step == "hang":
			P.global_position = v.global_transform * (B.boats[0].rim + Vector3(-B.boats[0].side * 0.5, 0.1, 0))
		return B.job.get("step", "") in ["watch", ""], 420.0)
	T.ok(ok, "все в шлюпках")
	T.ok(float(best.load) > 10.0, "припас в шлюпках: %.0f кг" % best.load)
	T.ok(int(B.job.get("hewn", 0)) >= 2, "днище прорублено в %d местах" % int(B.job.get("hewn", 0)))
	T.ok(B.cap == "in" and B.boats[0].me, "игрок в шлюпке")
	ok = await _wait(func() -> bool: return B.job.get("down", false), 420.0, 6.0)
	var apart := crew.mates.map(func(m: Dictionary) -> float:
		var q := crew.person(m)
		return 99.0 if q == null else B.boats.map(func(l: Lifeboat) -> float: return snappedf(l.global_position.distance_to(q.global_position), 0.1)).min() if not B.boats.is_empty() else 99.0)
	T.ok(crew.mates.all(func(m: Dictionary) -> bool: return crew.person(m) != null and crew.person(m).state != "walk") and apart.max() < 4.5, "все сидят в шлюпках, а не плывут за ними: до шлюпки %s, %s" % [apart, crew.mates.map(func(m: Dictionary) -> String: return crew.person(m).state if crew.person(m) else "нет")])
	T.ok(ok and v.sunk, "судно легло на дно: воды %.1f из %.1f" % [v.water, v._room])
	T.ok(Regard.spirit(crew) < spirit - 0.3, "дух упал: %.2f -> %.2f" % [spirit, Regard.spirit(crew)])
	ok = await _wait(func() -> bool: return not B.on(), 600.0, 6.0)
	T.ok(ok, "дошли до берега")
	await T.sec(1.0)
	# От шлюпки к берегу последние шаги идут вброд: ждём, пока выйдут.
	await T.till(func() -> bool: return crew.mates.all(func(m: Dictionary) -> bool: return crew.person(m) != null and Seaway.depth(crew.person(m).global_position) < 0.9), 20.0)
	var men := crew.mates.map(func(m: Dictionary) -> Person: return crew.person(m)).filter(func(q: Person) -> bool: return q != null)
	T.ok(men.size() == 5 and men.all(func(q: Person) -> bool: return Seaway.depth(q.global_position) < 0.9), "люди живы и на берегу: %d, глубина %s" % [men.size(), men.map(func(q: Person) -> float: return snappedf(Seaway.depth(q.global_position), 0.1))])
	T.ok(crew.count("waterskin") + crew.count("bread") > 10, "припас на берегу: воды %d, хлеба %d" % [crew.count("waterskin"), crew.count("bread")])
	T.ok(P.is_physics_processing() and Seaway.depth(P.global_position) < 0.9, "игрок сошёл сам: глубина %.1f, %s" % [Seaway.depth(P.global_position), P.is_physics_processing()])
	T.ok(G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and (n as Vehicle)._len < 9.6 and (n as Vehicle)._len > 3.0).size() >= 2, "шлюпки остались на песке")


func _n() -> void:
	# У берега: лишнее увозят ходками.
	var at := Vector3.INF
	var sea: Vector3 = Y._sea()
	var land := Breaker.shore_near(sea)
	for k in 40:
		var p := land.lerp(sea, k / 40.0)
		if Seaway.depth(p) > 2.6 and p.distance_to(land) > 22.0:
			at = p
			break
	T.ok(at != Vector3.INF, "место у берега: %.0f м" % at.distance_to(land))
	if at == Vector3.INF:
		return
	var v: Vehicle = await _ship("cutter", at, 5, 1, [["bread", 30], ["waterskin", 10], ["plank", 120], ["stone", 40]])
	var p := B.plan(v)
	var had := Hold.count(v, "plank")
	T.ok(p.shore != Vector3.INF and float(p.kg) > float(p.last), "берег рядом: возьмут %.0f кг, с людьми войдёт %.0f" % [p.kg, p.last])
	B.sink(true)
	var ok: bool = await _wait(func() -> bool:
		if B.cap == "ask":
			B.answer("sit")
		if B.cap == "go" and B.boats[0]._step == "hang":
			G.player.global_position = v.global_transform * (B.boats[0].rim + Vector3(-B.boats[0].side * 0.5, 0.1, 0))
		return B.job.get("step", "") in ["hew", "board", "watch", ""], 900.0, 6.0)
	T.ok(ok and B.boats.size() == 1 and B.boats[0].runs >= 1, "ходок до берега: %d" % (B.boats[0].runs if not B.boats.is_empty() else -1))
	T.ok(crew.count("plank") + crew.count("stone") > 0, "груз на берегу: досок %d, камня %d" % [crew.count("plank"), crew.count("stone")])
	var afloat: int = B.boats.reduce(func(n: int, l: Lifeboat) -> int: return n + l.freight.reduce(func(k: int, q: Array) -> int: return k + (int(q[1]) if q[0] == "plank" else 0), 0), 0)
	var hands: int = crew.mend.chores.reduce(func(n: int, j: Dictionary) -> int: return n + int(j.get("held", {}).get("plank", 0)), 0)
	T.ok(crew.count("plank") + Hold.count(v, "plank") + afloat + hands == had, "ничего не пропало: на берегу %d, в трюме %d, в шлюпке %d, в руках %d, было %d" % [crew.count("plank"), Hold.count(v, "plank"), afloat, hands, had])


## Пробить так, чтобы откачать было нельзя, но минута-другая ещё есть.
func _holed(v: Vehicle, k := 0.13) -> void:
	for o: Dictionary in Breaker._spots(v).slice(0, 2):
		Breaker.hole(v, o.at, 0.30)
	v.flood(k)


## Держим на плаву, чтобы успеть посмотреть: лишнее убирают, пока палуба не ушла под воду.
func _keep(v: Vehicle) -> void:
	if not is_instance_valid(v) or Breaker.spare_of(v) > v._len * v._wide * 0.55 * 0.5:
		return
	for r in v.bilge.rooms:
		r.water = float(r.water) * 0.93
	v.bilge.total(v)


func _f() -> void:
	var v: Vehicle = await _ship("cutter", Y._sea(), 5, 2)
	var P := G.player
	_holed(v)
	var ok: bool = await _wait(func() -> bool: return B.on(), 60.0, 2.0)
	T.ok(ok and B.job.k == "flee", "команда сама бросила помпы: воды %.0f%%" % (v.water / v._room * 100.0))
	T.ok(not Breaker._awash(v), "палуба ещё над водой: запас %.1f м3, воды %.1f" % [Breaker.spare_of(v), v.water])
	v.moored = true
	var saw := {}
	var step := {"far": 0.0, "was": P.global_position}
	ok = await _wait(func() -> bool:
		saw[B.cap] = true
		_keep(v)
		if B.cap == "led":
			saw.bound = Breaker.bound() and G.folk.culprit.tied()
			step.far = maxf(step.far, (step.was as Vector3).distance_to(P.global_position))
		step.was = P.global_position
		return B.cap == "in", 240.0, 1.5)
	T.ok(ok and saw.has("ask") and saw.has("fetch") and saw.has("beg") and saw.has("led"), "звали, пришли, уговаривали, увели: %s" % str(saw.keys()))
	T.ok(saw.get("bound", false), "руки были связаны")
	T.ok(step.far > 0.05 and step.far < 2.5, "вели ногами: за полсекунды %.1f м" % step.far)
	T.ok(not Breaker.bound() and B.guilty() and B.boats[0].me, "в шлюпке развязали")
	ok = await _wait(func() -> bool: return B._line >= 4, 120.0, 4.0)
	T.ok(ok, "винятся: %d слов" % B._line)
	var k: float = crew.court.air()
	B.punished()
	T.ok(crew.court.air() < k - 0.2, "наказал за это - дух упал")
	k = crew.court.air()
	P.acts.list.clear()
	B.options(P.acts)
	T.ok(P.acts.list.size() == 1, "можно простить")
	B.forgive()
	T.ok(crew.court.air() > k and not B.guilty(), "простил - полегчало")
	ok = await _wait(func() -> bool: return not B.on(), 600.0, 6.0)
	T.ok(ok and crew.mates.size() == 5, "спаслись все: %d" % crew.mates.size())


func _c() -> void:
	var v: Vehicle = await _ship("galleon", Y._sea(), 5, 2)
	var c := _cabin(v)
	T.ok(not c.is_empty(), "каюта с дверью есть")
	if c.is_empty():
		return
	var P := G.player
	P.global_position = v.global_transform * ((c.at as Vector3) + Vector3(0, 0.3, 0))
	P.reset_physics_interpolation()
	var p: Build.Piece = c.p
	var side := 1 if (p.xf.affine_inverse() * (c.at as Vector3)).x > 0.0 else -1
	var g := {"x": float(p.data.x), "y0": float(p.data.y0), "i": 0}
	# В переборке бывает две двери: заперся - значит, на обе, иначе войдут через соседнюю и ломать им нечего.
	var doors := Shaped.doors_of(p.data).size()
	for i in doors:
		Knock.swing(Knock.leaf(v, g), v, i, false)
		Knock.lock(Knock.leaf(v, g), v, i, side)
	Knock.opened.clear()
	await T.sec(1.0)
	T.ok(Knock.shut(v, g) and Breaker.rides(v), "игрок заперся в каюте")
	_holed(v)
	var saw := {}
	var ok: bool = await _wait(func() -> bool:
		saw[B.cap] = true
		_keep(v)
		if B.cap in ["ask", "fetch"] and range(doors).any(func(i: int) -> bool: return Knock.broke(Knock.leaf(v, g).data, i)):
			saw.broke = true
		return B.cap == "in", 400.0, 2.0)
	T.ok(saw.has("knock"), "стучали")
	print("    дверей в переборке %d, открывали: %s" % [doors, Knock.opened])
	T.ok(saw.get("broke", false), "дверь выбита")
	T.ok(ok and saw.has("led"), "увели из каюты: %s" % str(saw.keys()))


func _y() -> void:
	var v: Vehicle = await _ship("cutter", Y._sea(), 5, 2)
	var P := G.player
	_holed(v)
	await _wait(func() -> bool: return B.on(), 60.0, 2.0)
	var home: Dictionary = G.folk.around(P.global_position, 1)[0]
	var rep := int(home.rep)
	var air := crew.court.air()
	var ok: bool = await _wait(func() -> bool:
		_keep(v)
		if B.cap == "ask":
			B.answer("stay")
		elif B.cap == "beg":
			B.answer("shout")
		return B.cap == "stay" and B.job.step == "watch", 240.0, 2.0)
	T.ok(ok and not B.boats.any(func(l: Lifeboat) -> bool: return l.me) and Breaker.rides(v), "окрикнул - ушли без него")
	T.ok(crew.court.air() < air - 0.2, "дух упал: %.2f" % crew.court.air())
	ok = await _wait(func() -> bool: return B.boats.any(func(l: Lifeboat) -> bool: return l.me), 600.0, 4.0)
	T.ok(ok and not P.dead, "вынырнул - подобрали")
	await _wait(func() -> bool: return B.job.get("step", "") in ["row", ""], 60.0, 2.0)
	T.ok(int(home.rep) > rep + 5, "имя выросло: %d -> %d" % [rep, int(home.rep)])
	T.ok(G.folk.gossip.good.any(func(a: Dictionary) -> bool: return a.what == "brave"), "весть пойдёт дальше")
	rep = int(home.rep)
	B.cap = "stay"
	B._praise(true)
	T.ok(int(home.rep) == rep, "второй раз за то же судно не хвалят")


func _h() -> void:
	var v: Vehicle = await _ship("cutter", Y._sea(), 5, 2, [["bread", 20], ["bucket", 4], ["sandbag", 6]])
	_men(v)
	v.flood(0.4)
	B.flee()
	await T.sec(1.0)
	if not B.hope():
		_men(v)
	T.ok(B.on() and B.hope(), "надежда есть")
	var a := B.hold_on()
	T.ok(not B.on() and crew.count("boat") == 2 and crew.boats.is_empty(), "остались: %s" % a)
	await T.sec(4.0)
	T.ok(not crew.mend.chores.is_empty(), "взялись за вёдра: %d" % crew.mend.chores.size())
	if crew.mend.chores.is_empty():
		_men(v)


func _r() -> void:
	var v: Vehicle = await _ship("cutter", Y._sea(), 5, 2)
	B.sink(false)
	await T.sec(2.0)
	var d := B.save()
	T.ok(d.k == "sink" and not d.wet and int(d.n) == 2, "запись у борта")
	await _wait(func() -> bool:
		if B.cap in ["ask"]:
			B.answer("sit")
		if B.cap == "go" and B.boats[0]._step == "hang":
			G.player.global_position = v.global_transform * (B.boats[0].rim + Vector3(-B.boats[0].side * 0.5, 0.1, 0))
		return B.job.get("step", "") == "watch", 300.0)
	d = JSON.parse_string(JSON.stringify(crew.save().breaker))
	T.ok(d.wet and (d.boats as Array).size() == 2, "запись на воде")
	for l: Lifeboat in B.boats.duplicate():
		l._drop()
	crew.breaker = Breaker.new(crew)
	B = crew.breaker
	B.restore(d)
	await T.sec(2.0)
	T.ok(B.on() and B.boats.size() == 2 and B.boats.any(func(l: Lifeboat) -> bool: return l.me) and B.boats.reduce(func(n: int, l: Lifeboat) -> int: return n + l.men.size(), 0) == 5, "после загрузки все в тех же шлюпках")
	var ok: bool = await _wait(func() -> bool: return not B.on(), 900.0, 6.0)
	T.ok(ok, "и доплыли")


func _d() -> void:
	crew = G.folk.crew
	var F: RefCounted = load("res://tests/run_scaffold.gd").new()
	F.S = load("res://tests/run_slipway.gd").new()
	F.O = O
	F.Y = Y
	var P := G.player
	P.set_physics_process(false)
	P.global_position = _from + Vector3(0, 6, 0)
	await T.sec(5.0)
	var land: Vector3 = F.S._shore(T)
	T.ok(land != Vector3.INF, "берег нашёлся")
	if land == Vector3.INF:
		return
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await T.sec(6.0)
	P.set_physics_process(true)
	await T.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.4, land.z))
	var s := G.folk.squad
	O._hire(s, G.folk.around(P.global_position, 3)[0], 6)
	s.order({}, "stay", true)
	var sh: Yard.Ship = F.yard(s, 9.0)
	F.frame(s, "skin", 60)
	F.frame(s, "deck", 12)
	sh = s.ship()
	Scaffold.build(sh, {})
	Yard.touch()
	s.store = {}
	var X := s.strip
	var all := X.parts().size()
	var want := X.plan("slip")
	print("    ", X.brief("slip"))
	T.ok(all > 60 and X.parts().all(func(p: Build.Piece) -> bool: return not p.data.has("scaf") and p.data.get("form", "") != "slipway"), "разбирать деталей %d, леса и стапель не в счёт" % all)
	var said := X.order("slip")
	T.ok(X.on() and X.step == "take", "приказ принят: %s" % said)
	var high := {"n": 0, "tall": X.parts().filter(func(p: Build.Piece) -> bool: return not Scaffold.stand(sh, p.xf.origin).is_empty()).size()}
	Engine.time_scale = 5.0
	var look := func() -> void:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q:
				high.n += 1 if not (q.brain as Mate).high.is_empty() else 0
	for i in 400:
		await T.sec(1.0)
		look.call()
		if X.n > all * 0.3:
			break
	T.ok(X.n > all * 0.3, "треть снята: %d из %d" % [X.n, all])
	T.ok(int(high.n) > 0 or int(high.tall) < 4, "работают с лесов: замеров наверху %d, деталей выше роста %d" % [high.n, high.tall])
	var d: Dictionary = JSON.parse_string(JSON.stringify(X.save()))
	X.stop()
	d.erase("late")
	d.got = X.got.duplicate()  # что было в руках, по «отставить» легло в штабель
	var stay := X.parts().size()
	await T.sec(4.0)
	T.ok(not X.on() and s.ship() != null and X.parts().size() == stay and stay == all - X.n, "остановили: стоит недоразобранным, деталей %d" % stay)
	X.restore(d)
	X._go_work()
	T.ok(X.on() and X.n == int(d.n), "продолжили с того же места")
	for i in 1500:
		await T.sec(1.0)
		if i % 100 == 99:
			print("      %4d с: снято %d, осталось %d, %s | %s" % [i + 1, X.n, X.parts().size(), X.got, s.mates.map(func(m: Dictionary) -> String:
				var q := s.person(m)
				return "-" if q == null else str(q._steps[0].do) if not q._steps.is_empty() else q.state)])
		if not X.on():
			break
	Engine.time_scale = 1.0
	T.ok(not X.on() and s.ship() == null, "судна больше нет")
	var bad := []
	for id: String in want:
		if Strip.raw(id) and absi(int(X.got.get(id, 0)) - int(want[id])) > 1:
			bad.append("%s %d вместо %d" % [id, int(X.got.get(id, 0)), int(want[id])])
	T.ok(bad.is_empty(), "материал сошёлся: %s" % (str(X.got) if bad.is_empty() else ", ".join(bad)))
	T.ok(not s.mates.any(func(m: Dictionary) -> bool: return m.job == "unscaf") and (Scaffold.standing(0, land, 60.0).is_empty() or Scaffold.unlay(s) == ""), "леса сами не разбирают, но велеть можно")
	s.mates.clear()


func _w() -> void:
	var at := Vector3.INF
	var sea: Vector3 = Y._sea()
	var land := Breaker.shore_near(sea)
	for k in 40:
		var p := land.lerp(sea, k / 40.0)
		if Seaway.depth(p) > 2.6 and p.distance_to(land) > 22.0:
			at = p
			break
	T.ok(at != Vector3.INF, "место у берега")
	if at == Vector3.INF:
		return
	var v: Vehicle = await _ship("cutter", at, 6, 1, [])
	var X := crew.strip
	print("    ", X.brief("sea"))
	var all := X.parts().size()
	var masts := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "mast").size()
	var said := X.order("sea")
	T.ok(X.on(), "приказ принят: %s, доля с детали %.2f" % [said, X.share])
	Engine.time_scale = 6.0
	var fell := false
	for i in 1600:
		await T.sec(1.0)
		G.player.health = 100.0
		fell = fell or not X._mast.is_empty() and X._mast.has("node")
		if i % 80 == 79:
			print("      %4d с: %s, снято %d из %d, вода %.2f, шлюпки %s | %s" % [i + 1, X.step, X.n, all, v.water if is_instance_valid(v) else -1.0, crew.breaker.boats.map(func(l: Lifeboat) -> String: return "%s %.0f" % [l._step, l.weight()]), crew.mates.map(func(m: Dictionary) -> String:
				var q := crew.person(m)
				return "-" if q == null else "%s:%s" % [(q.brain as Mate).chore.get("k", q.state), (q.brain as Mate).chore.get("do", "")])])
			var e: Dictionary = X._next(Vector3.INF)
			print("           мачта %s, заняты %d, дальше %s %s, шторм %s, волна %.2f, ветер %.2f, ремонт %s, снабжение %s" % [{"t": X._mast.get("t"), "men": X._mast.get("men"), "ready": X._mast.get("ready"), "need": X._mast.get("need")} if not X._mast.is_empty() else {}, X._busy.size(), e.get("f"), e.p.item if e.get("p") else "-", X._storm(), G.water.amp, G.sky.wind, crew.mend.chores.map(func(j: Dictionary) -> String: return str(j.k)), G.folk.refit.of(v) != null])
			for m: Dictionary in crew.mates:
				var q := crew.person(m)
				var b := q.brain as Mate if q else null
				if b:
					print("             ", m.name, " ", q.state, " дело ", b.task, " ждёт %.1f" % b.ask, " роль ", m.role, " занят ", [b.trip != null, b.haul != null, b.stow != null, is_instance_valid(b.ferry), b.shore, b.ship == crew.vessel, m.get("away", false), m.has("held"), b.visit.is_empty()], " шагов ", q._steps.size(), " от игрока %.0f" % q.global_position.distance_to(G.player.global_position), " место ", b.post.get("at", "-"))
			print("             игрок: ", G.player.deck, " мёртв ", G.player.dead, " в воде ", G.player.in_water, " экран ", G.hud.name_open, " отчёт ", G.folk.report.now.get("key", "-"))
		if not X.on():
			break
	Engine.time_scale = 1.0
	T.ok(not X.on(), "верх снят: %d" % X.n)
	T.ok(masts == 0 or fell and v.parts.all(func(p: Build.Piece) -> bool: return p.item != "mast"), "мачты спустили на канатах")
	T.ok(crew.count("plank") + crew.count("log") > 10, "штабели на берегу: досок %d, брёвен %d" % [crew.count("plank"), crew.count("log")])
	T.ok(crew.breaker.on(), "остов пускают ко дну")


## После загрузки в записи нет деревень, где игрок не бывал, а матрос может быть родом оттуда: он всё равно на борту и берётся за вёдра.
func _b() -> void:
	var v: Vehicle = await _ship("brig", Y._sea(), 4, 1, [["bread", 20], ["bucket", 3], ["sandbag", 6]])
	var far: Array = G.folk.around(G.player.global_position, 8).filter(func(q: Dictionary) -> bool: return not q.born and q.id != crew.mates[0].village)
	T.ok(not far.is_empty(), "есть неоткрытая деревня")
	if far.is_empty():
		return
	var w: Dictionary = far.back()
	for m: Dictionary in crew.mates:
		var q := crew.person(m)
		G.folk.people.erase(q)
		q.queue_free()
		m.village = w.id
	# То же, что даёт загрузка: деревни в памяти нет.
	G.folk.villages.erase(w.id)
	var c := G.folk._looked.keys()
	T.ok(not G.folk.villages.has(w.id) and c.size() > 0, "деревни %s в записи нет" % w.name)
	await T.sec(4.0)
	T.ok(B.people(v).size() == 4 and str(G.folk.villages.get(w.id, {}).get("name", "")) == w.name, "все четверо на борту, деревня та же: %d" % B.people(v).size())
	v.flood(0.05)
	var up: bool = await T.till(func() -> bool: return not crew.mend.chores.is_empty(), 12.0)
	T.ok(up, "взялись за вёдра: %d" % crew.mend.chores.size())
	if not up:
		_men(v)
	# Что говорят о мешках: держат, затыкают или нечем.
	var R := crew.mend
	R.leaks = [{"low": true, "bag": true}, {"low": true, "bag": false}]
	T.ok(R._bags().begins_with(Lang.t("Затыкаем мешками: готово %d из %d") % [1, 2]), "мешки есть: %s" % R._bags())
	Hold.take_many(v, "sandbag", 99)
	crew.store.clear()
	for j: Dictionary in R.chores.duplicate():
		R.drop(j)
	T.ok(R._bags().begins_with(Lang.t("Заткнуть нечем")), "мешков нет: %s" % R._bags())
	R.leaks = [{"low": true, "bag": true}]
	T.ok(R._bags().begins_with(Lang.t("Мешки держат")), "все заткнуты: %s" % R._bags())
	R.leaks = []
