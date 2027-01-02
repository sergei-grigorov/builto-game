extends RefCounted
## Верфь отряда: a - сперва лежащие брёвна, b - запас леса под судно, c - обшивка на выбор, d - чертежи по этапам, f - этажи на
## готовом судне, g - люки по палубам и окна, h - входы, галереи, балкон и башня, s - запись посреди стройки и работа вдали,
## t - верх кормовой надстройки: лестницы, дверь между ними, штурвал, перила, фонари, w - рост под палубами, пол трюма, балласт,
## l - люки в палубах: грузовой насквозь, людские с лестницами, k9 k13 k17 - судно от киля до спуска.

var Y: RefCounted
var _land := Vector3.INF


func _hire(s: Squad, n: int, at: Vector3) -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	for i in n:
		s.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон", "Яким", "Прохор", "Савва", "Игнат", "Ефим"][i % 12], "trade": ["build", "wood", "build", "hunt", "mine", "cook"][i % 6], "role": "", "job": "stay", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(at + Vector3(2 + i % 4, 0.5, 2 + i / 4))})
		s.mates[-1].post = s.mates[-1].at


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.35
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "a"
	if only.contains("a"):
		await _lying(t)
	if only.contains("m"):
		await _by_hand(t)
	if only.contains("l"):
		await _ways(t)
	if only.contains("w"):
		for q: Array in [["ketch", 13.0], ["brig", 17.0], ["galleon", 24.0], ["fluyt", 0.0], ["indiaman", 0.0]]:
			await _height(t, q[0], q[1])
	if only.contains("t"):
		await _top(t, "brig", 17.0)
		await _top(t, "galleon", 24.0)
	if only.contains("o"):
		await _former(t)
	if only.contains("e"):
		await _tail(t)
	if only.contains("b"):
		await _timber(t)
	if only.contains("z"):
		await _trek(t)
	if only.contains("y"):
		await _yardless(t)
	if only.contains("u"):
		await _afloat(t, 13.0, "ketch")
		await _afloat(t, 17.0, "brig")
	if only.contains("s"):
		await _saved(t)
	if only.contains("d"):
		for l: float in [7.0, 9.0, 13.0, 17.0, 24.0] if only == "d" else [float(only.trim_prefix("d"))]:
			await _draft(t, l)
	if only.contains("c"):
		await _clad(t)


	if only.contains("f"):
		await _floors(t)
	if only.contains("g"):
		await _holes(t)
	if only.contains("h"):
		await _rooms(t)
	if only.contains("x"):
		await _blaze(t)
	if only.begins_with("k"):
		await _build(t, float(only.trim_prefix("k")))


## Судно настоящими приказами от стапеля до спуска. Время ускорено, но всё делают люди.
func _build(t: Node, l: float) -> void:
	var s := G.folk.squad
	var P := G.player
	var land: Vector3 = load("res://tests/run_slipway.gd").new()._shore(t)
	t.ok(land != Vector3.INF, "берег нашёлся")
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(5.0)
	P.set_physics_process(true)
	await t.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.4, land.z))
	_hire(s, 4 if l < 10.0 else 6 if l < 15.0 else 9, P.global_position)
	s.store = {"log": 60, "plank": 60, "rope": 30, "fiber": 60, "stone": 40, "clay": 20, "cloth": 20, "sailcloth": 60, "bone": 12, "fat": 8, "stick": 60, "bread": 200, "charcoal": 10, "lime": 10}
	await t.sec(2.0)
	var y := s.yard
	y.order(l)
	if l > 9.0:
		var bad := y.place_slip()
		t.ok(bad == "", "место под стапель: " + bad)
		y.want("slip")
	else:
		var bad := y.place_keel()
		t.ok(bad == "", "место под киль: " + bad)
	y.want("keel")
	Engine.time_scale = 6.0
	var t0 := G.sky.time
	await _until(t, y, 900.0)
	t.ok(y.ship() != null, "киль лежит, %.0f с" % ((G.sky.time - t0) * 1200.0))
	if y.ship() == null:
		return
	# Приказан только киль: через игровой час шпангоутов нет.
	await t.sec(50.0)
	t.ok(y.ship().ribs.is_empty() and s.mates.all(func(m: Dictionary) -> bool: return m.job == "stay"), "без приказа шпангоуты не ставят: %s" % s.mates[0].job)
	# Три места - ровно три шпангоута.
	var xs: Array = (y.todo.ribs as Array).map(func(e: Dictionary) -> float: return float(e.x))
	xs.sort()
	var pick := [xs[0], xs[xs.size() / 2], xs[-1]]
	y.some("ribs", pick)
	y.want("ribs")
	await _until(t, y, 700.0)
	await t.sec(30.0)
	var got: Array = y.ship().ribs.map(func(p: Build.Piece) -> float: return float(p.data.x))
	got.sort()
	t.ok(got.size() == 3 and range(3).all(func(i: int) -> bool: return absf(float(got[i]) - float(pick[i])) < 0.06), "велено три места - стоят три: %s из %s" % [got, pick])
	# Остальное - целиком, одной очередью.
	y.o.paint.belt = "7a8045"
	y.whole()
	y.line.erase("launch")
	print("   очередь ", y.line, " лес ", y.timber())
	await _until(t, y, 12000.0 if l < 15.0 else 20000.0)  # на бриг парусины из запаса не хватает: последний парус ткут из травы
	_sum()
	var sh := y.ship()
	if not y.line.is_empty():
		_idle(y)
	t.ok(sh != null and y.line.is_empty(), "построено, осталось: %s, не достать: %s" % [y.line, y.lack])
	Engine.time_scale = 1.0
	t.ok(sh.masts.any(func(p: Build.Piece) -> bool: return p.item == "mast"), "мачты стоят: %d" % sh.masts.size())
	print("   всего %.0f мин игры, запас %s" % [(G.sky.time - t0) * 20.0, s.note()])
	await Y._look(t, sh.xf.origin + Vector3(0, l * 0.2, 0), sh.xf.basis.z * l * 0.9 + sh.xf.basis.x * l * 0.4 + Vector3(0, l * 0.3, 0), "b_built%d" % int(l))
	var n := sh.skins.size() + sh.ribs.size() + sh.decks.size() + sh.other.size() + sh.masts.size() + 1
	# Спуск.
	P.set_physics_process(false)
	var had: Array = G.game.vehicles.get_children()  # считать мало: чужие суда вдали тем временем уходят из мира
	var why := y.want("launch")
	var made := func() -> Array: return G.game.vehicles.get_children().filter(func(q: Node) -> bool: return not q in had and (q as Vehicle).folk == "")
	Engine.time_scale = 3.0
	# Сперва убирают леса на пути: видно, кто чем занят и кого ждут.
	var since := G.sky.time
	for i in 90:
		if not (made.call() as Array).is_empty():
			break
		if i % 3 == 0:
			print("      спуск %d с: мешает %d, занято %d, час %.1f, %s" % [int((G.sky.time - since) * 1200.0), Scaffold.blocking(y.ship()).size(), (s.scaf.get("busy", {}) as Dictionary).size(), G.sky.hour(), s.mates.map(func(m: Dictionary) -> String:
				var q := s.person(m)
				if q == null:
					return "нет"
				var st: Dictionary = q._steps[0] if not q._steps.is_empty() else {}
				return "%s %s%s%s %s" % [m.job, st.get("do", "-"), " с ношей" if str(st.get("carry", "")) != "" else "", " отдых" if (q.brain as Mate)._rest > 0.0 else "", (q.brain as Mate).high.get("lv", "") if not (q.brain as Mate).high.is_empty() else "внизу"])])
		await t.till(func() -> bool: return not (made.call() as Array).is_empty(), 5.0)
	print("   от приказа до спуска %d с игры" % int((G.sky.time - since) * 1200.0))
	if (made.call() as Array).is_empty():
		print("      не спускают: %s | %s, час %.1f, очередь %s, лесов осталось %d, в руках %s, люди %s, говорят %s" % [why, y._why_launch(), G.sky.hour(), y.line, Scaffold.standing(sh.rid, sh.xf.origin, sh.len()).size(), y._flight.keys(), s.mates.map(func(m: Dictionary) -> String: return "%s %s %s" % [m.job, s.person(m).state if s.person(m) else "нет", s.person(m)._steps[0].do if s.person(m) and not s.person(m)._steps.is_empty() else "-"]), G.told.slice(-4)])
	t.ok(not (made.call() as Array).is_empty(), "спущено")
	if (made.call() as Array).is_empty():
		return
	# Вместе с большим судном на воду ставят и шлюпку: смотрим то, что строили.
	var v: Vehicle = made.call()[0]
	for o: Vehicle in made.call():
		print("   спущено на воду: длина %.1f, деталей %d, мачт %d" % [o._len, o.parts.size(), o.parts.filter(func(p: Build.Piece) -> bool: return p.item == "mast").size()])
		if o.parts.size() > v.parts.size():
			v = o
	for i in 60:
		P.global_position = v.global_position + Vector3(0, 9, 0)
		await t.sec(1.0)
		if not v.hauling:
			break
	await t.sec(20.0)
	Engine.time_scale = 1.0
	t.ok(v.parts.size() >= n, "на воде всё, что строили: %d из %d" % [v.parts.size(), n])
	print("   на плаву: y ", snappedf(v.global_position.y, 0.01), " прямо ", snappedf(v.global_basis.y.y, 0.001), " вода ", snappedf(v.water, 0.01), " из ", snappedf(v._room, 0.1), " мель ", v.stuck)
	t.ok(not v.stuck, "после спуска не сидит на мели")
	t.ok(v._afloat and v.global_basis.y.y > 0.94 and v.water < v._room * 0.03, "держится на воде ровно и сухо")
	await Y._look(t, v.global_position + Vector3(0, l * 0.2, 0), v.global_basis * Vector3(l * 0.9, l * 0.3, -l * 0.5), "b_sea%d" % int(l))
	t.ok(y.o.get("rid", 1) == 0 and y.line.is_empty(), "заказ закрыт")


## Конец стройки на готовом корпусе, когда запас пуст: брёвна и траву добывают сами, хоть издалека, и артель не встаёт.
func _tail(t: Node) -> void:
	var y := await _hull(t, 13.0, ["ribs", "beams", "skin", "ballast", "hold", "deck", "hatch", "fore", "aft", "bulk", "rail", "masts", "sprit", "yards"], "ketch")
	y.now = false
	_hire(y.s, 6, y.at + Vector3(0, 0, 9))
	y.s.store = {"plank": 20, "stone": 40, "clay": 20, "cloth": 20, "sailcloth": 60, "bone": 12, "fat": 8, "bread": 200, "charcoal": 10, "lime": 10}
	# Ближний лес и трава вырублены.
	var c := y.at
	for i in range(-6, 7):
		for j in range(-6, 7):
			for it: Dictionary in G.flora.items_of(Flora.cell(c + Vector3(i * Flora.CELL, 0, j * Flora.CELL))):
				G.flora.remove(it, 30)
	y.whole()
	y.line.erase("launch")
	Engine.time_scale = 6.0
	# Ночью спят, но от судна никого не отпускают.
	await t.sec(3.0)
	G.sky.time = floorf(G.sky.time) + 23.0 / 24.0
	await t.sec(45.0)
	t.ok(y.s.mates.all(func(m: Dictionary) -> bool: return m.job == "ship") and not y.halt, "проспали и помнят о деле: %s, час %.1f" % [y.s.mates[0].job, G.sky.hour()])
	# Встали без дела - через время пробуют снова сами.
	y.halt = true
	y._again_at = G.sky.time + 0.02
	for m: Dictionary in y.s.mates:
		m.job = y.s._after()
		m.lull = true
	y.s.mates[0].job = "guard"
	await t.sec(45.0)
	t.ok(y.men() == y.s.mates.size() - 1 and y.s.mates[0].job == "guard", "отпущенные вернулись к судну сами, а кому дали другое - нет: %d" % y.men())
	y.s.mates[0].job = "ship"
	await _until(t, y, 7500.0)
	Engine.time_scale = 1.0
	if not y.line.is_empty():
		_idle(y)
	t.ok(y.line.is_empty(), "после вырубки достроено, осталось: %s, не достать: %s" % [y.line, y.lack])
	await _done_with(t, y)


## Готовое судно скатывают с берега: на воде у него есть запас под килем, а стоит оно недалеко от берега.
func _afloat(t: Node, l: float, model: String) -> void:
	var P := G.player
	P.set_physics_process(true)
	if _land == Vector3.INF:
		_land = load("res://tests/run_slipway.gd").new()._shore(t)
	await t.put(Vector3(_land.x, G.world.top(_land.x, _land.z) + 0.5, _land.z))
	await t.sec(4.0)
	var y := await _hull(t, l, ["ribs", "beams", "skin", "ballast", "hold", "deck", "hatch", "aft", "fore", "masts"], model)
	y.s.mates.clear()
	var v: Vehicle = Y.lift(y.keel())
	v.freeze = true
	v.global_position = Vector3(_land.x, G.world.top(_land.x, _land.z) + 2.5, _land.z)
	var from := v.global_position
	await t.sec(1.0)
	v.go_water(true)
	t.ok(v.hauling, "%s пошёл на воду" % model)
	Engine.time_scale = 3.0
	for i in 120:
		P.set_physics_process(false)
		P.global_position = v.global_position + Vector3(0, 9, 0)
		await t.sec(1.0)
		if not v.hauling:
			break
	await t.sec(20.0)
	Engine.time_scale = 1.0
	print("   ", model, ": ушёл на %.0f м, мель %s, прямо %.3f, вода %.2f" % [G.flat(v.global_position - from).length(), v.stuck, v.global_basis.y.y, v.water])
	t.ok(v._afloat and not v.stuck and v.global_basis.y.y > 0.94, "%s на глубине, а не на мели" % model)
	P.set_physics_process(true)
	v.lost = true
	v.queue_free()
	y.o = {}
	await t.sec(0.5)


## Приказаны паруса, а реи под ними нет, хотя этап с реями закрыт: её ставят, а не стоят с готовой парусиной.
func _yardless(t: Node) -> void:
	var y := await _hull(t, 13.0, ["ribs", "beams", "skin", "ballast", "hold", "deck", "hatch", "fore", "aft", "masts", "sprit", "yards", "stays"], "ketch")
	y.now = false
	var rig := G.build.rig
	var yards := rig.spars.filter(func(p: Build.Piece) -> bool: return p.fix == "yard" and p.data.has("tier"))
	t.ok(yards.size() > 1, "реи стоят: %d" % yards.size())
	if yards.size() < 2:
		return
	# Палубу подняли после реи: рея та же, вторую рядом не вешают.
	var p: Build.Piece = yards[0]
	var was := p.xf
	p.xf.origin.y -= 1.6
	y._rig_ops()
	t.ok(not (y.todo.yards as Array).any(func(e: Dictionary) -> bool: return e.op == "rig" and e.item == "yard"), "сдвинутую рею узнают, вторую не просят")
	p.xf = was
	G.build.remove((yards[1] as Build.Piece).id)
	rig.refresh()
	rig.dirty = true
	y._rig_ops()
	t.ok(y.left("yards") == 1, "одной реи нет: %d" % y.left("yards"))
	_hire(y.s, 6, y.at + Vector3(0, 0, 9))
	y.s.store = {"log": 20, "plank": 20, "rope": 40, "sailcloth": 160, "bread": 200, "stick": 20}
	y.want("sails")
	y.line = ["sails"]
	Engine.time_scale = 6.0
	await _until(t, y, 2500.0)
	Engine.time_scale = 1.0
	t.ok(y.line.is_empty() and y.left("sails") == 0 and y.left("yards") == 0, "рею поставили и паруса подняли, осталось: %s" % [y.line])
	if not y.line.is_empty():
		_idle(y)
	await _done_with(t, y)


## Рядом леса нет: часть отряда уходит в дальний, пропадает из виду, рубит по часам и приносит ровно столько, сколько срубила.
func _trek(t: Node) -> void:
	var s := G.folk.squad
	var P := G.player
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(3, 0, 0)
	_hire(s, 6, c)
	s.store = {"bread": 200}
	for i in range(-6, 7):
		for j in range(-6, 7):
			for it: Dictionary in G.flora.items_of(Flora.cell(c + Vector3(i * Flora.CELL, 0, j * Flora.CELL))):
				if FloraDefs.LIST[it.k].t == "tree":
					G.flora.remove(it, 0)
	for b in G.loose.get_children():
		b.queue_free()
	await t.sec(3.0)
	G.sky.time = floorf(G.sky.time) + 8.0 / 24.0
	var stumps := G.flora.stumps.size()
	s.order({}, "log", true)
	Engine.time_scale = 4.0
	await t.till(func() -> bool: return not s.trips.list.is_empty(), 200.0)
	t.ok(not s.trips.list.is_empty(), "собрались за лесом")
	if s.trips.list.is_empty():
		return
	var o: Dictionary = s.trips.list[0]
	var away: Array = s.trips._men(o)
	var way := s.trips._way(o)
	print("   ", s.trips.note(), " до леса %.0f м, водой %s, хотят %d" % [way, o.has("a"), int(o.want)])
	t.ok(away.size() > 0 and away.size() < 6, "ушла часть: %d из 6" % away.size())
	t.ok(s.trips.note() != "" and way > LogTrip.NEAR, "сказано, когда вернутся")
	var near := [1e9]  # ближе скольких шагов исчезали и появлялись
	var was := {}
	var peek := func() -> void:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			var k: String = m.name
			if was.has(k) and (q != null) != bool(was[k][0]):
				near[0] = minf(near[0], (G.vec(m.at)).distance_to(P.global_position))
			was[k] = [q != null]
	await t.till(func() -> bool:
		peek.call()
		return away.all(func(m: Dictionary) -> bool: return s.person(m) == null), 300.0)
	t.ok(away.all(func(m: Dictionary) -> bool: return s.person(m) == null), "скрылись из виду")
	# Запись посреди ходки.
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var s2 := Squad.new()
	s2.restore(d)
	t.ok(s2.mates.size() == 6 and s2.trips.list.size() == 1 and s2.trips._men(s2.trips.list[0]).size() == away.size(), "записано и прочитано: людей %d, в ходке %d" % [s2.mates.size(), s2.trips._men(s2.trips.list[0]).size()])
	Engine.time_scale = 6.0
	for i in 900:
		await t.sec(1.0)
		peek.call()
		var h := G.sky.hour()
		if h > 21.0 or h < 5.0:
			G.sky.time = floorf(G.sky.time) + (1.0 if h > 21.0 else 0.0) + 0.24
		if s.trips.list.is_empty() or int(s.trips.list[0].id) != int(o.id):
			break
		if i % 40 == 0:
			print("     ", o.stage, " прошли %.0f взяли %d на виду %d час %.1f" % [float(o.k), int(o.got), away.filter(func(m: Dictionary) -> bool: return s.person(m) != null).size(), h])
	Engine.time_scale = 1.0
	var cut := G.flora.stumps.size() - stumps
	t.ok(not o in s.trips.list and s.count("log") >= int(o.want), "вернулись с брёвнами: %d из %d" % [s.count("log"), int(o.want)])
	t.ok(cut * 3 == s.count("log") + s.trips.list.reduce(func(a: int, x: Dictionary) -> int: return a + int(x.got), 0), "брёвен столько, сколько пней: %d пней" % cut)
	t.ok(s.mates.size() == 6 and away.all(func(m: Dictionary) -> bool: return not m.has("haul_away") or not s.trips.trip(m).is_empty()), "люди целы")
	t.ok(near[0] > 40.0, "исчезали и появлялись не ближе %.0f м" % near[0])
	# След: стоянка и пни.
	var stop := G.folk.exodus.stops.filter(func(x: Dictionary) -> bool: return x.id == o.stop)
	t.ok(stop.size() == 1 and not stop[0].live, "в лесу осталась покинутая стоянка")
	s.trips.list.clear()
	s.order({}, "stay", true)
	await t.put(G.vec(o.at) + Vector3(9, 1, 9))
	await t.sec(8.0)
	t.ok(G.folk.exodus._seen.has(o.stop), "стоянка на месте, когда игрок пришёл")
	# Пришёл к ним сам: рубят живые люди.
	s.mates[0].haul_away = 77
	s.mates[0].job = "log"
	for q in [s.person(s.mates[0])]:
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	await t.put(G.vec(o.at) + Vector3(50, 1, 0))
	P.yaw = atan2(-50.0, 0.0)  # спиной к лесу
	s.trips.list.append({"id": 77, "at": o.at, "home": o.home, "stage": "cut", "k": 0.0, "want": 6, "got": 0, "cut": 0.0, "stop": "", "last": G.sky.time})
	G.sky.time = floorf(G.sky.time) + 9.0 / 24.0
	Engine.time_scale = 3.0
	await t.till(func() -> bool: return s.person(s.mates[0]) != null, 60.0)
	t.ok(s.person(s.mates[0]) != null, "рядом с ними - живые люди")
	await t.till(func() -> bool: return s.trips.list.is_empty() or int(s.trips.list[0].got) >= 3, 200.0)
	Engine.time_scale = 1.0
	t.ok(s.trips.list.is_empty() or int(s.trips.list[0].got) >= 3, "рубят по-настоящему")
	s.trips.list.clear()
	s.mates.clear()


## Почему артель стоит: у первых дел очереди - чего ждут и чего не хватает.
func _idle(y: Shipyard) -> void:
	for st: String in y.line.slice(0, 4):
		var list: Array = y.todo.get(st, [])
		print("      стоят: ", st, " мешает '", y._why(st), "' дел ", list.size(), " ", list.slice(0, 3).map(func(e: Dictionary) -> String: return "%s %s ф%d ждёт %s надо %s нет '%s'" % [e.op, e.get("name", e.item), int(e.ph), e.get("wait", false), y._price(e), y._short(y._price(e))]))
	print("      запас: ", ["rope", "fiber", "cloth", "sailcloth", "log", "plank"].map(func(id: String) -> String: return "%s %d" % [id, y.s.count(id)]), ", взято: ", y._flight.keys(), ", отдыхают ", y.halt)
	print("      люди: ", y.s.mates.map(func(m: Dictionary) -> String: return "%s/%s" % [m.job, m.get("get", "")]), " в руках ", y._flight.size(), " поиск ", y.s._seek.keys().map(func(k: String) -> String: return "%s:%s шире %s" % [k, "есть" if not (y.s._seek[k].best as Dictionary).is_empty() else "пусто", y.s._seek[k].get("wide", 0)]))


## Ждать, пока очередь не кончится: печатает, кто чем занят.
var _slept := 0.0  # сколько суток пропустили ночами
var _spent := {}  # этап/кто чем занят -> {дело: взглядов}


## На что уходит время артели, по этапам.
func _sum() -> void:
	var all := 0
	for on: String in _spent:
		for d: String in _spent[on]:
			all += int(_spent[on][d])
	var list := _spent.keys()
	var full := func(on: String) -> int: return (_spent[on] as Dictionary).values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	list.sort_custom(func(a: String, b: String) -> bool: return full.call(a) > full.call(b))
	for on: String in list.slice(0, 26):
		var ds: Array = (_spent[on] as Dictionary).keys()
		ds.sort_custom(func(a: String, b: String) -> bool: return _spent[on][a] > _spent[on][b])
		print("      ВРЕМЯ %4.1f%% %s: %s" % [100.0 * full.call(on) / maxi(1, all), on, ds.slice(0, 9).map(func(d: String) -> String: return "%s %d" % [d, _spent[on][d]])])
	_spent = {}


func _until(t: Node, y: Shipyard, limit: float) -> void:
	var s := y.s
	var lazy := 0
	var told := 0
	var from := G.sky.time
	var last := 0.0
	_slept = 0.0
	while not y.line.is_empty() and (G.sky.time - from) * 1200.0 < limit:
		await t.sec(1.0)
		if y.line.is_empty():
			break
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null:
				continue
			var d: String = "стоит: " + str(m.job) + ("" if (q.brain as Mate)._rest <= 0.0 else " отдых") + (" " + str(q.alarm.get("do", "")) if not q.alarm.is_empty() else "")
			if not q._steps.is_empty():
				var n: Dictionary = q._steps[0]
				for k: Dictionary in q._steps:
					if k.do != "":
						n = k
						break
				d = "%s%s%s%s" % [n.do, " идёт" if q._steps[0].do == "" or not q._on else "", " наверху" if n.get("high", false) else "", " с ношей" if str(q._steps[0].get("carry", "")) != "" else ""]
			var on := "%s/%s" % [y.line[0], m.get("get", "") if str(m.get("get", "")) != "" else m.get("part", "-")]
			_spent[on] = _spent.get(on, {})
			_spent[on][d] = int(_spent[on].get(d, 0)) + 1
		var h := G.sky.hour()
		if h > 21.0 or h < 6.0:
			var was := G.sky.time
			G.sky.time = floorf(G.sky.time) + (1.0 if h > 21.0 else 0.0) + 0.27  # ночь пропускаем
			_slept += G.sky.time - was
		if (G.sky.time - last) * 1200.0 > 60.0:
			last = G.sky.time
			var who := s.mates.map(func(m: Dictionary) -> String:
				var q := s.person(m)
				return "%s%s" % [q._steps[0].do if q and not q._steps.is_empty() else "-", "" if q == null or q._steps.is_empty() or q._on else ">"])
			lazy = lazy + 1 if who.all(func(w: String) -> bool: return w == "-") else 0
			if lazy in [3, 12]:
				_idle(y)
			if int((G.sky.time - from) * 2.0) > told:
				told = int((G.sky.time - from) * 2.0)
				_idle(y)  # раз в десять минут
			print("     %4.0f с (днём %4.0f)  " % [(G.sky.time - from) * 1200.0, (G.sky.time - from - _slept) * 1200.0], y.line.slice(0, 3), " ", y.left(y.line[0]) if not y.line.is_empty() else 0, " ", who, " козлы ", y.shop.jobs.map(func(j: Dictionary) -> String: return "%s:%s" % [j.op.item, j.state]) if y.shop else [], " л%d д%d" % [s.count("log"), s.count("plank")], " ", y.lack if not y.lack.is_empty() else "")


## Лежащие брёвна идут в дело раньше живых деревьев, а деревенские остаются на месте.
func _lying(t: Node) -> void:
	var s := G.folk.squad
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(3, 0, 0)
	_hire(s, 2, c)
	await t.sec(3.0)
	var mine := []
	for i in 6:
		mine.append(G.loose.spawn({"id": ["log", "log_birch", "log_clean"][i % 3], "n": 1}, Transform3D(Basis(Vector3.UP, i), c + Vector3(cos(i) * (8 + i), 0.6, sin(i) * (8 + i))), Vector3.ZERO))
	var alien := []
	for i in 2:
		alien.append(G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, c + Vector3(-9 - i, 0.6, -6)), Vector3.ZERO))
		alien[-1].set_meta("own", true)
	for i in 8:
		G.loose.spawn({"id": "stone", "n": 1}, Transform3D(Basis.IDENTITY, c + Vector3(6 + i * 0.3, 0.6, -7)), Vector3.ZERO)
	await t.sec(2.0)
	var cut := G.flora.gone.size()
	s.order({}, "log", true)
	Engine.time_scale = 3.0
	await t.till(func() -> bool: return s.count("log") >= 5, 60.0)
	t.ok(s.count("log") >= 5 and G.flora.gone.size() == cut, "подобрали лежащие: %d, срублено %d" % [s.count("log"), G.flora.gone.size() - cut])
	t.ok(alien.all(func(b: Variant) -> bool: return is_instance_valid(b)), "деревенские брёвна не тронуты")
	s.order({}, "stone", true)
	await t.till(func() -> bool: return s.count("stone") >= 8, 40.0)
	t.ok(s.count("stone") >= 8, "камни с земли: %d" % s.count("stone"))
	# Лежащих больше нет - тогда за топор.
	s.order({}, "log", true)
	await t.till(func() -> bool: return G.flora.gone.size() > cut, 90.0)
	Engine.time_scale = 1.0
	t.ok(G.flora.gone.size() > cut, "нет лежащих - валят дерево")
	s.mates.clear()


## Все детали заказа разом, без людей: чертёж сходится, судно держит воду и стоит прямо.
func _draft(t: Node, l: float) -> void:
	print("--- ", l)
	var s := G.folk.squad
	var P := G.player
	P.set_physics_process(true)
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	var y := s.yard
	y.now = true
	y.o = {}
	y.order(l)
	y.at = c
	y.nose = Vector3.RIGHT
	s.depot = c + Vector3(0, 0, 8)
	for st in Draft.STAGES:
		if not st in y.o.none:
			y.o.on[st] = true
	var k := y.keel_plan()
	t.ok(k.bad == "", "киль: " + str(k.bad))
	y.exec({"op": "add", "st": "keel", "item": "keel", "xf": k.xf, "size": k.size, "data": k.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	var t0 := Time.get_ticks_msec()
	var bad := {}
	var made := {}
	for round in 60:
		y.replan()
		var did := 0
		for st in Draft.STAGES:
			if st in ["slip", "keel", "launch"] or st in y.o.none:
				continue
			var why := Draft.why(st, y.ship(), y.o)
			if why != "":
				continue
			var ph := 9
			for e: Dictionary in y.todo.get(st, []):
				if e.op != "guess" and int(e.get("id", 0)) >= 0:
					ph = mini(ph, int(e.ph))
			for e: Dictionary in (y.todo.get(st, []) as Array).duplicate():
				if e.op == "guess" or int(e.ph) != ph or int(e.get("id", 0)) < 0 or e.get("wait", false) or e.op == "boat":
					continue
				if y.exec(e):
					did += 1
					made[st] = int(made.get(st, 0)) + 1
					(y.todo[st] as Array).erase(e)
				else:
					bad["%s %s" % [st, e.item]] = int(bad.get("%s %s" % [st, e.item], 0)) + 1
			if did > 0 and st in ["ribs", "skin", "deck", "fore", "aft", "masts", "yards"]:
				break
		if did == 0:
			break
	print("   за ", Time.get_ticks_msec() - t0, " мс, поставлено ", made, " не встало ", bad)
	var left := {}
	for st in Draft.STAGES:
		if not st in y.o.none and y.left(st) > 0:
			left[st] = [y.left(st), y.todo[st][0]]
	t.ok(left.keys().all(func(q: String) -> bool: return q == "davit"), "осталось: %s" % str(left).left(500))
	await t.sec(2.0)
	await Y._look(t, c + Vector3(0, l * 0.2, 0), Vector3(l * 0.55, l * 0.35, l * 0.95), "b_draft%d" % int(l))
	var kp := y.keel()
	var v: Vehicle = Y.lift(kp)
	t.ok(v != null, "собралось в судно")
	if v == null:
		return
	await t.sec(1.0)
	print("   деталей ", v.parts.size(), " объём ", snappedf(v._room, 0.1), " масса ", int(v.mass), " дыр ", v.bilge.holes.size() if v.bilge.holes else 0)
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 10, 24)
	await t.sec(5.0)
	v.freeze = true
	v.global_position = sea + Vector3(0, 0.6, 0)
	v.freeze = false
	v.linear_velocity = Vector3.ZERO
	await t.sec(14.0)
	print("   на плаву: y ", snappedf(v.global_position.y, 0.01), " крен ", snappedf(v.global_basis.y.y, 0.001), " вода ", snappedf(v.water, 0.01), " из ", snappedf(v._room, 0.1))
	t.ok(v.global_basis.y.y > 0.95 and v.water < v._room * 0.03, "стоит ровно и сухо: крен %.3f, вода %.2f" % [v.global_basis.y.y, v.water])
	await Y._look(t, v.global_position + Vector3(0, l * 0.2, 0), v.global_basis * Vector3(l * 0.9, l * 0.3, -l * 0.5), "b_float%d" % int(l))
	v.lost = true
	v.queue_free()
	await t.sec(0.5)


## Собрать всё, что велено, сразу: без людей, но теми же деталями.
func _instant(y: Shipyard, only: Array) -> Dictionary:
	var made := {}
	y.brief = true
	var since := Time.get_ticks_msec()
	var spent := {"план": 0, "детали": 0}  # куда ушло время: у линкора деталей восемь тысяч
	var told := since
	for round in 80:
		var t0 := Time.get_ticks_msec()
		y.replan()
		spent["план"] += Time.get_ticks_msec() - t0
		t0 = Time.get_ticks_msec()
		var did := 0
		for st: String in only:
			if Draft.why(st, y.ship(), y.o) != "":
				continue
			var ph := 9
			for e: Dictionary in y.todo.get(st, []):
				if e.op != "guess" and int(e.get("id", 0)) >= 0:
					ph = mini(ph, int(e.ph))
			for e: Dictionary in (y.todo.get(st, []) as Array).duplicate():
				if e.op == "guess" or int(e.ph) != ph or int(e.get("id", 0)) < 0 or e.get("wait", false) or e.op == "boat":
					continue
				if y.exec(e):
					did += 1
					made[st] = int(made.get(st, 0)) + 1
			if did > 0:
				break
		spent["детали"] += Time.get_ticks_msec() - t0
		if Time.get_ticks_msec() - told > 20000:
			told = Time.get_ticks_msec()
			print("      собирают %d с, заход %d, поставлено %d, мс %s" % [(told - since) / 1000, round, made.values().reduce(func(a: int, b: int) -> int: return a + b, 0), spent])
		if did == 0:
			break
	y.brief = false
	y.replan()
	return made


func _keel_at(y: Shipyard, l: float, c: Vector3) -> void:
	y.now = true
	y.o = {}
	y.order(l)
	y.at = c
	y.nose = Vector3.RIGHT
	y.s.depot = c + Vector3(0, 0, 8)
	var k := y.keel_plan()
	y.exec({"op": "add", "st": "keel", "item": "keel", "xf": k.xf, "size": k.size, "data": k.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})


## Обшивка: своя доска под водой и у борта, изнутри отдельно, и готовое перешивают, а старые доски возвращаются.
func _clad(t: Node) -> void:
	var c: Vector3 = await Y._flat(t)
	var y := G.folk.squad.yard
	_keel_at(y, 10.0, c)
	y.o.clad.low = "plank_dark"
	y.o.inner = "hold"
	y.o.on = {"ribs": true, "skin": true, "deck": true, "inner": true}
	_instant(y, ["ribs", "skin", "deck", "inner"])
	var sh := y.ship()
	var low := sh.skins.filter(func(p: Build.Piece) -> bool: return int(p.data.row) < sh.rows() * 0.42)
	var top := sh.skins.filter(func(p: Build.Piece) -> bool: return int(p.data.row) >= sh.rows() * 0.42)
	t.ok(low.size() > 20 and low.all(func(p: Build.Piece) -> bool: return p.item == "plank_dark") and top.all(func(p: Build.Piece) -> bool: return p.item == "plank"), "подводная часть морёная: %d, борт светлый: %d" % [low.size(), top.size()])
	var roof := float(y.o.decks[-1])
	t.ok(sh.inner.size() > 20 and sh.inner.all(func(p: Build.Piece) -> bool: return (sh.xf.affine_inverse() * p.xf.origin).y < roof + 0.75), "изнутри обшит только трюм: %d" % sh.inner.size())
	var n := sh.skins.size()
	y.s.store = {}
	y.o.clad.side = "plank_dark"
	y.o.clad.aft = "plank_dark"
	y.replan()
	t.ok(y.left("skin") == 0, "выбор доски готовое сам не трогает")
	var q := y.recount("skin")
	t.ok(int(q[1]) == top.size() and int(q[0]) >= top.size(), "цена перешивки видна заранее: %s" % str(q))
	y.reclad("skin")
	_instant(y, ["skin"])
	sh = y.ship()
	t.ok(sh.skins.size() == n and sh.skins.all(func(p: Build.Piece) -> bool: return p.item == "plank_dark"), "борт перешит: %d из %d" % [sh.skins.size(), n])
	t.ok(y.s.count("plank") == int(q[0]), "старые доски в запасе: %d" % y.s.count("plank"))
	y.s.mates.clear()
	Y.lift(y.keel()).queue_free()
	await t.sec(0.5)


## Корпус с палубами, баком, ютом и мачтами - всё сразу, без людей.
func _hull(t: Node, l: float, on: Array, model := "") -> Shipyard:
	var c: Vector3 = await Y._flat(t)
	var y := G.folk.squad.yard
	y.s.store = {}
	y.now = true
	y.o = {}
	y.order(l, model)
	y.at = c
	y.nose = Vector3.RIGHT
	y.s.depot = c + Vector3(0, 0, 9)
	var k := y.keel_plan()
	y.exec({"op": "add", "st": "keel", "item": "keel", "xf": k.xf, "size": k.size, "data": k.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	for st: String in on:
		y.o.on[st] = true
	var made := _instant(y, on)
	print("   ", l, " м: ", made)
	return y


## Сделать заказанное и проверить, что в этапе ничего не осталось.
func _make(t: Node, y: Shipyard, st: String, what: String) -> void:
	y.o.on[st] = true
	y.replan()
	print("   ", what, ": ", y.rough.get(st, {}), " мешает ", y.jams.get(st, []))
	for list: Array in [y.todo.get(st, []), y._rough_draft.out[st]]:
		var ops := {}
		for e: Dictionary in list:
			var k := "%s %s %s" % [e.op, e.item, e.get("form", (e.data as Dictionary).get("form", ""))]
			ops[k] = int(ops.get(k, 0)) + 1
		print("      ", ops)
	_instant(y, [st])
	t.ok(y.left(st) == 0, "%s: сделано, осталось %d %s" % [what, y.left(st), str((y.todo.get(st, []) as Array).slice(0, 2)).left(300)])
	y._finished(st)
	y.replan()


func _shot(t: Node, y: Shipyard, name: String, stern := true) -> void:
	var sh := y.ship()
	var L := sh.len()
	await Y._look(t, sh.xf.origin + sh.xf.basis.x * L * (-0.28 if stern else 0.28) + Vector3(0, float(y.o.h) * 1.1, 0), sh.xf.basis.x * L * (-0.55 if stern else 0.55) + sh.xf.basis.z * L * 0.5 + Vector3(0, L * 0.22, 0), name)


func _done_with(t: Node, y: Shipyard) -> void:
	y.s.mates.clear()
	var v: Vehicle = Y.lift(y.keel())
	if v:
		v.lost = true
		v.queue_free()
	y.o = {}
	await t.sec(0.5)


## Щели в борту: сколько квадратных метров не зашито.
func _gap(sh: Yard.Ship) -> float:
	var g := Yard.gaps(sh)
	g.pop_back()
	var sum := 0.0
	for q: Array in g:
		sum += float(q[1])
	if sum > 0.7:
		g.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
		print("      щели: ", g.size(), " ", g.slice(0, 5).map(func(q: Array) -> String: return "%s %.2f" % [(q[0] as Vector3).snappedf(0.1), q[1]]), " рядов ", sh.rows(), " станции ", sh.stations.map(func(a: Dictionary) -> String: return "%.1f:%.1f" % [a.x, a.top[0]]))
	return sum


## Этажи на готовом судне: добавить на юте и на баке, потом убрать. Снятое ради них возвращается на новую высоту.
func _floors(t: Node) -> void:
	var y := await _hull(t, 20.0, ["ribs", "skin", "deck", "fore", "aft", "gallery", "rail", "masts", "yards", "shrouds", "stays", "sails", "ropes", "helm", "anchor", "carve", "lamps"], "brig")
	var sh := y.ship()
	var gap0 := _gap(sh)
	var rails := func() -> int: return y.ship().other.filter(func(p: Build.Piece) -> bool: return p.data.form == "balcony" and p.data.get("only", false)).size()
	var caps := func() -> int: return y.ship().other.filter(func(p: Build.Piece) -> bool: return p.data.form == "cap" and not p.data.has("crest") and not p.data.has("row")).size()
	var roof := func() -> float: return Draft.levels(y.ship())[-1]
	var spars := func() -> int: return G.build.rig.spars.filter(func(p: Build.Piece) -> bool: return p.xf.origin.distance_to(y.at) < 25.0).size()
	var was := [rails.call(), caps.call(), roof.call(), sh.decks.size(), spars.call()]
	print("   было: перил, планширей, верхняя палуба, досок палуб, рей ", was, " щели ", gap0)
	await _shot(t, y, "b_f0")
	var n := Draft.storeys(y.o, "aft").duplicate(true)
	var add := (n[-1] as Dictionary).duplicate(true)
	if not Draft.roofed(y.o, float(add.up)):
		n[-1].up = Draft.HEAD + Draft.LIP + float(y.o.decks[-1]) - float(y.o.h)
		add = (n[-1] as Dictionary).duplicate(true)
	add.up = float(add.up) + Draft.HEAD + 0.15
	add.len = float(add.len) * 0.6
	n.append(add)
	y.o.aft = n
	y.replan()
	t.ok(int(y.rough.aft.drop) > 0 and (y.rough.aft.drops as Dictionary).has("планширь"), "заранее видно, что разберут: %s" % y.rough.aft.drops)
	t.ok(y.jams.get("aft", []).is_empty(), "мачты не мешают: %s" % str(y.jams))
	await _make(t, y, "aft", "этажи юта")
	sh = y.ship()
	t.ok(roof.call() > float(was[2]) + 1.8, "верхняя палуба поднялась: %.2f -> %.2f" % [was[2], roof.call()])
	t.ok(rails.call() >= was[0] and caps.call() == was[1], "перила и планширь вернулись: %d и %d" % [rails.call(), caps.call()])
	t.ok(spars.call() >= was[4], "реи снова на мачтах: %d из %d" % [spars.call(), was[4]])
	t.ok(_gap(sh) < gap0 + 0.4, "борт без щелей: %.2f" % _gap(sh))
	var helm: Build.Piece = null
	for p: Build.Piece in y._loose(sh):
		if p.item == "helm":
			helm = p
	var hx := sh.xf.affine_inverse() * helm.xf.origin
	t.ok(absf(hx.y - float(helm.size.y) * 0.5 - Shaped.KEEL.x * 0.5 - float(roof.call())) < 0.2, "штурвал на новой палубе: %.2f" % hx.y)
	await _shot(t, y, "b_f1")
	# Бак - ещё на этаж.
	var f := Draft.storeys(y.o, "fore").duplicate(true)
	f[0].up = Draft.HEAD + Draft.LIP + float(y.o.decks[-1]) - float(y.o.h)
	f[0].len = 0.28
	y.o.fore = f
	await _make(t, y, "fore", "крытый бак")
	f = f.duplicate(true)
	f.append((f[0] as Dictionary).duplicate(true))
	f[1].up = float(f[0].up) + Draft.HEAD + 0.15
	f[1].len = 0.2
	y.o.fore = f
	await _make(t, y, "fore", "второй этаж бака")
	sh = y.ship()
	t.ok(Draft.rooms(y.o, sh.len()).filter(func(q: Dictionary) -> bool: return q.st == "fore").size() == 2 and _gap(sh) < gap0 + 0.6, "бак в два этажа, щели %.2f" % _gap(sh))
	await _shot(t, y, "b_f2", false)
	# И обратно: ют без верхнего этажа.
	n = Draft.storeys(y.o, "aft").duplicate(true)
	n.pop_back()
	y.o.aft = n
	await _make(t, y, "aft", "этаж юта убран")
	f = Draft.storeys(y.o, "fore").duplicate(true)
	f.pop_back()
	y.o.fore = f
	await _make(t, y, "fore", "этаж бака убран")
	sh = y.ship()
	var top := 0.0
	for q: Dictionary in Draft.rooms(y.o, sh.len()):
		top = maxf(top, float(q.roof))
	t.ok(absf(roof.call() - top) < 0.1, "лишних палуб не осталось: %.2f из %.2f" % [roof.call(), top])
	t.ok(not sh.bulks.any(func(p: Build.Piece) -> bool: return float(p.data.y1) > top + 0.1), "и стен над ними")
	t.ok(_gap(sh) < gap0 + 0.6, "борт без щелей: %.2f" % _gap(sh))
	await _shot(t, y, "b_f3")
	await _done_with(t, y)


## Люки: у каждой палубы и у бака своё число, выше воды, вразбежку. Окна в юте. Потом меняют на готовом.
func _holes(t: Node) -> void:
	var y := await _hull(t, 24.0, ["ribs", "skin", "deck", "aft", "fore"], "galleon")
	print("   пределы ", y.limits)
	var count := func(lv: float, side: int) -> int: return y.ship().skins.filter(func(p: Build.Piece) -> bool: return p.data.form == "port" and not p.data.has("pane") and int(p.data.side) == side and absf((y.ship().xf.affine_inverse() * p.xf.origin).y - Shaped.KEEL.x * 0.5 - lv - 0.65) < 0.5).size()
	var ds: Array = y.o.decks
	var most := range(ds.size()).map(func(i: int) -> int: return int(y.limits["deck%d" % i].max))
	t.ok(most.all(func(n: int) -> bool: return n > 0), "на пушечных палубах люкам есть место: %s" % str(most))
	y.o.decks.push_front(1.3)
	y.replan()
	t.ok(int(y.limits.deck0.max) == 0 and str(y.limits.deck0.why) != "", "у самой воды люков не предлагают: %s" % y.limits.deck0)
	y.o.decks.pop_front()
	y.replan()
	var set_ := range(ds.size()).map(func(i: int) -> int: return mini(int(most[i]), 2 + i))
	y.o.ports = set_
	await _make(t, y, "ports", "люки %s" % str(set_))
	var sea: float = y._last_draft.waterline()
	for i in ds.size():
		t.ok(count.call(float(ds[i]), 1) == set_[i] and count.call(float(ds[i]), -1) == set_[i], "палуба %d: люков на борт %d и %d, велено %d из %d" % [i, count.call(float(ds[i]), 1), count.call(float(ds[i]), -1), set_[i], most[i]])
	t.ok(y.ship().skins.filter(func(p: Build.Piece) -> bool: return p.data.form == "port").all(func(p: Build.Piece) -> bool: return p.data.has("pane") or (y.ship().xf.affine_inverse() * p.xf.origin).y - Shaped.KEEL.x * 0.5 - Yard.BELT > sea + 0.45), "все люки выше воды, она на %.2f" % sea)
	await _shot(t, y, "b_g1")
	var gap := _gap(y.ship())
	y.o.ports = set_.map(func(n: int) -> int: return maxi(0, n - 1))
	await _make(t, y, "ports", "люков меньше")
	t.ok(count.call(float(ds[-1]), 1) == maxi(0, int(set_[-1]) - 1) and _gap(y.ship()) < gap + 0.3, "лишние зашиты: осталось %d, щели %.2f" % [count.call(float(ds[-1]), 1), _gap(y.ship())])
	var f := Draft.storeys(y.o, "fore").duplicate(true)
	f[0].ports = mini(1, int(y.limits.get("fore0", {"max": 0}).max))
	y.o.fore = f
	await _make(t, y, "fore", "люки бака %d из %s" % [f[0].ports, y.limits.get("fore0", {})])
	var panes := func(back: bool) -> int: return y.ship().skins.filter(func(p: Build.Piece) -> bool: return p.data.has("pane") and (int(p.data.side) == 0) == back).size()
	print("   окон в корме ", panes.call(true), " в бортах ", panes.call(false), " ", y.limits.get("aft0", {}), y.limits.get("aft1", {}))
	var rooms := Draft.rooms(y.o, 24.0).filter(func(q: Dictionary) -> bool: return q.st == "aft")
	for want: Array in [[0, 0], [2, 1], [3, 1]]:
		var a := Draft.storeys(y.o, "aft").duplicate(true)
		var back := 0
		var side := 0
		for q: Dictionary in rooms:
			var lim: Dictionary = y.limits["aft%d" % int(q.k)]
			a[q.k].back = want[0]
			a[q.k].side = want[1]
			var b := int(want[0])
			while not b in lim.back:
				b -= 1
			back += b
			side += mini(want[1], int(lim.side)) * 2
		y.o.aft = a
		await _make(t, y, "aft", "окна %s" % str(want))
		t.ok(panes.call(true) == back and panes.call(false) == side, "окон в корме %d из %d, в бортах %d из %d" % [panes.call(true), back, panes.call(false), side])
	# Больше окон, чем просили сперва: от кормы к носу, борта зеркальны, и сами собой они потом не пропадают.
	var many := Draft.storeys(y.o, "aft").duplicate(true)
	for q: Dictionary in rooms:
		many[q.k].side = 9
	y.o.aft = many
	await _make(t, y, "aft", "окон сколько влезет")
	var at := func(e: int) -> Array:
		var l := y.ship().skins.filter(func(p: Build.Piece) -> bool: return p.data.has("pane") and int(p.data.side) == e).map(func(p: Build.Piece) -> Vector2: return Vector2((p.data.at[0] + p.data.at[1]) * 0.5, float(p.data.row)))
		l.sort()
		return l
	var left: Array = at.call(-1)
	t.ok(left.size() > rooms.size() and left == at.call(1), "окна на борту зеркальны: %s" % str(left))
	t.ok(Draft.even([2, 3, 5, 6], 3) == [2, 3] and Draft.even([1, 3, 4], 2) == [3, 4] and Draft.even([1, 3, 5], 9) == [1, 3, 5] and Draft.even([4, 6], 1) == [4], "окна идут ровным шагом, без пропусков посреди ряда")
	await _make(t, y, "aft", "ещё раз то же")
	t.ok(at.call(-1) == left, "второй расчёт окон не трогает: %d" % left.size())
	t.ok(_gap(y.ship()) < gap + 0.4, "вокруг окон зашито: %.2f" % _gap(y.ship()))
	await _shot(t, y, "b_g2")
	await _done_with(t, y)
	# На лодку люков не ставят.
	y = await _hull(t, 8.0, ["ribs"])
	t.ok(y.limits.values().all(func(q: Dictionary) -> bool: return int(q.get("max", 0)) == 0), "на лодке люков нет: %s" % str(y.limits).left(120))
	await _done_with(t, y)


## Входы в каюту, галереи по этажам, балкон на всю корму, башня.
func _rooms(t: Node) -> void:
	var y := await _hull(t, 24.0, ["ribs", "skin", "deck", "aft", "fore"], "galleon")
	var gap := _gap(y.ship())
	var front := func() -> Array:
		var q: Dictionary = Draft.rooms(y.o, 24.0).filter(func(e: Dictionary) -> bool: return e.st == "aft")[0]
		var best: Build.Piece = null
		for p in y.ship().bulks:
			if absf(float(p.data.y0) - float(q.low)) < 0.4 and float(p.data.x) < 0.0 and (best == null or float(p.data.x) > float(best.data.x)):
				best = p
		return Shaped.doors_of(best.data) if best else [99.0]
	for want: Array in [[1, "mid", 1], [2, "mid", 2], [1, "left", 1], [0, "mid", 0], [3, "mid", 3]]:
		var a := Draft.storeys(y.o, "aft").duplicate(true)
		a[0].doors = want[0]
		a[0].at = want[1]
		y.o.aft = a
		await _make(t, y, "aft", "входов %d %s" % [want[0], want[1]])
		var got: Array = front.call()
		t.ok(got.size() == want[2] and (want[1] != "left" or float(got[0]) < -0.5), "двери в стене юта: %s" % str(got))
	await _shot(t, y, "b_h_doors", false)
	var keys := Draft.stern_floors(y.o, 24.0)
	print("   этажи кормы ", keys)
	y.o.gal = {}
	for f: Array in keys:
		y.o.gal[f[0]] = Draft.gallery("open", 1)
	await _make(t, y, "gallery", "открытые балконы")
	var hung := func() -> Array: return y.ship().other.filter(func(p: Build.Piece) -> bool: return p.data.form == "balcony" and not p.data.get("only", false))
	t.ok((hung.call() as Array).size() == keys.size(), "балконов %d из %d" % [(hung.call() as Array).size(), keys.size()])
	t.ok((hung.call() as Array).all(func(p: Build.Piece) -> bool: return not (p.data.get("doors", []) as Array).is_empty()), "с каждого есть вход внутрь")
	await _shot(t, y, "b_h_open")
	y.o.gal["0"] = Draft.gallery("shut", 1)
	y.o.gal["0"].over = true
	y.o.gal["0"].n = 2
	await _make(t, y, "gallery", "закрытая галерея и балкон снаружи")
	t.ok((hung.call() as Array).any(func(p: Build.Piece) -> bool: return p.data.get("over", false)) and (hung.call() as Array).any(func(p: Build.Piece) -> bool: return p.data.has("walls")), "галерея закрыта, снаружи балкон: %d" % (hung.call() as Array).size())
	await _shot(t, y, "b_h_shut")
	for f: Array in keys:
		y.o.gal[f[0]] = Draft.gallery("none")
	await _make(t, y, "gallery", "всё снято")
	t.ok((hung.call() as Array).is_empty() and _gap(y.ship()) < gap + 0.6, "балконов нет, борт зашит: щели %.2f, было %.2f" % [_gap(y.ship()), gap])
	y.o.gal = {"f0": Draft.gallery("open")}
	await _make(t, y, "gallery", "балконы бака")
	t.ok((hung.call() as Array).size() == 2, "по балкону на каждом борту бака: %d" % (hung.call() as Array).size())
	var a := Draft.tower()
	a.walk = 1
	a.tiers = 2
	var b := Draft.tower("fore")
	b.side = -1
	y.o.gal = {"f0": Draft.gallery("none")}
	await _make(t, y, "gallery", "балконы бака сняты")
	t.ok(_gap(y.ship()) < gap + 0.6, "и борт бака зашит: щели %.2f" % _gap(y.ship()))
	y.o.towers = [a, b]
	await _make(t, y, "tower", "башни у кормы и у бака")
	var tw := y.ship().other.filter(func(p: Build.Piece) -> bool: return p.data.form == "turret")
	t.ok(tw.size() == 2, "башен %d, мешает %s" % [tw.size(), y.jams.get("tower", [])])
	t.ok(tw.all(func(p: Build.Piece) -> bool: return not (p.data.gates as Array).is_empty() or (p.data.st[0].k as Array).has("door")), "в каждую есть вход")
	await _shot(t, y, "b_h_tower")
	await _shot(t, y, "b_h_bow", false)
	y.o.towers[0].off = true
	y.o.towers[1].off = true
	await _make(t, y, "tower", "башни снесены")
	t.ok(not y.ship().other.any(func(p: Build.Piece) -> bool: return p.data.form == "turret") and _gap(y.ship()) < gap + 0.6, "борт на месте башен зашит: щели %.2f" % _gap(y.ship()))
	await _done_with(t, y)


## Запас леса под судно: видно, сколько нужно, складывают лес, доски и заготовки шпангоутов, и шпангоуты потом ставят из них.
func _timber(t: Node) -> void:
	var s := G.folk.squad
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	s.depot = c + Vector3(3, 0, 0)
	_hire(s, 5, c)
	await t.sec(2.0)
	var y := s.yard
	y.o = {}
	y.order(9.0)
	y._settle(c + Vector3(0, 0, 9), Vector3.RIGHT)
	await t.sec(1.0)
	var need := y.timber()
	t.ok(int(need.need) > 20 and int(need.have) == 0, "сколько леса уйдёт на судно, видно заранее: %s" % need)
	s.store = {"log": int(need.need) - 3, "bread": 100}
	y.stock_up(["log", "plank", "rib"])
	Engine.time_scale = 6.0
	var from := G.sky.time
	while not y.fund.is_empty() and (G.sky.time - from) * 1200.0 < 2400.0:
		await t.sec(1.0)
		if G.sky.hour() > 21.0:
			G.sky.time = floorf(G.sky.time) + 1.27
	Engine.time_scale = 1.0
	var ribs: int = y.ready.filter(func(q: Dictionary) -> bool: return q.item == "rib").size()
	var all: int = (y._last_draft.out.ribs as Array).size()
	t.ok(y.fund.is_empty() and ribs == all, "запас готов: шпангоутов %d из %d, леса %s, досок %d" % [ribs, all, y.timber(), s.count("plank")])
	t.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job == "stay"), "запасли и ждут: %s" % s.mates[0].job)
	# Заготовка идёт в дело, новых брёвен на неё не тратят.
	y.now = true
	y.exec({"op": "add", "st": "keel", "item": "keel", "xf": y.keel_plan().xf, "size": y.keel_plan().size, "data": y.keel_plan().data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	y.o.on.ribs = true
	y.replan()
	t.ok((y.todo.ribs as Array).all(func(e: Dictionary) -> bool: return y._price(e).is_empty()), "шпангоуты встанут из готовых заготовок")
	y.now = false
	await _done_with(t, y)


## Запись посреди стройки: очередь, настройки и сделанное целы, работа продолжается. Вдали от игрока строят по часам.
func _saved(t: Node) -> void:
	var y := await _hull(t, 10.0, ["ribs"])
	y.now = false
	var s := y.s
	_hire(s, 5, y.at + Vector3(0, 0, 8))
	s.store = {"log": 60, "plank": 400, "bread": 100}
	y.o.clad.low = "plank"
	y.want("skin")
	y.want("deck")
	Engine.time_scale = 4.0
	await t.till(func() -> bool: return y.ship().skins.size() > 25, 150.0)
	Engine.time_scale = 1.0
	var had := y.ship().skins.size()
	t.ok(had > 25 and y.left("skin") > 0, "обшивка в работе: досок %d, осталось %d" % [had, y.left("skin")])
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var planks := s.count("plank")
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			s._free(q)
	y.clear_up()
	var s2 := Squad.new()
	s2.restore(d)
	var y2 := s2.yard
	t.ok(y2.line.slice(0, 2) == ["scaf", "skin"] and y2.line == y.line and int(y2.o.rid) == int(y.o.rid) and y2.o.clad.low == "plank", "очередь и заказ в записи: %s" % str(y2.line))
	t.ok(s2.count("plank") >= planks, "доски из рук вернулись в запас: %d и %d" % [s2.count("plank"), planks])
	# Запись прежней сборки: о лесах в ней ни слова, а борт не дошит - они встают в очередь сами. Пропустил их игрок - не встают.
	for skip: bool in [false, true]:
		var old: Dictionary = d.duplicate(true)
		(old.yard as Dictionary).erase("woods")
		old.yard.line = ["skin", "deck"]
		if skip:
			old.yard.o.skip = {"scaf": true}
		var s3 := Squad.new()
		s3.restore(old)
		s3.yard.now = true
		s3.yard.replan()
		t.ok(s3.yard.line.filter(func(k: String) -> bool: return k != "deck") == (["skin"] if skip else ["scaf", "skin"]), "прежняя запись, леса %s: %s" % ["пропущены" if skip else "не упомянуты", s3.yard.line])
	# Дальше - без игрока: он ушёл, работа идёт по часам.
	G.folk.squad = s2
	s2.depot = y.at + Vector3(0, 0, 8)
	y2.now = true
	y2.replan()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = y.at + Vector3(420, 60, 0)
	await t.sec(4.0)
	for i in 60:
		G.sky.time += 0.02
		await t.sec(0.2)
		if y2.line.is_empty():
			break
		if i > 30:
			await t.sec(1.0)  # время накоплено, теперь его тратят
		if i % 20 == 0:
			print("      вдали: людей на виду ", s2.mates.filter(func(m: Dictionary) -> bool: return s2.person(m) != null).size(), " из ", s2.mates.size(), " дела ", s2.mates.map(func(m: Dictionary) -> String: return m.job), " труда ", snappedf(y2._toil, 1.0), " осталось ", y2.left("skin"), " в запас ", s2.count("plank"), " мешает '", y2._why("skin"), "' час ", snappedf(G.sky.hour(), 0.1), " считает ", y2._job, " в руках ", y2._flight.size())
	y2.replan()
	t.ok(not Scaffold.standing(int(y2.o.rid), y2.at, 10.0).is_empty(), "и леса вдали поставили: деталей %d" % Scaffold.standing(int(y2.o.rid), y2.at, 10.0).size())
	t.ok(y2.line.is_empty() and y2.done("skin") and y2.done("deck"), "вдали достроено по часам: очередь %s, досок %d, палуб %d" % [str(y2.line), y2.ship().skins.size() if y2.ship() else 0, y2.ship().decks.size() if y2.ship() else 0])
	P.set_physics_process(true)
	y2.now = false
	await _done_with(t, y2)
	G.folk.squad = s
	y.o = {}


## Верх кормы брига и галеона: две лестницы, между ними двойная дверь, наверху штурвал, перила и фонари. Потом всё это двигают.
func _top(t: Node, model: String, l: float) -> void:
	var y := await _hull(t, l, ["ribs", "skin", "deck", "aft", "fore", "gallery", "helm", "masts"], model)
	var room := func() -> Dictionary: return Draft.rooms(y.o, l).filter(func(q: Dictionary) -> bool: return q.st == "aft")[0]
	var roof := func() -> float: return float(Draft.rooms(y.o, l).filter(func(q: Dictionary) -> bool: return q.st == "aft")[-1].roof)
	var loose := func(id: String) -> Array: return y._loose(y.ship()).filter(func(p: Build.Piece) -> bool: return p.item == id)
	var at := func(p: Build.Piece) -> Vector3: return y.ship().xf.affine_inverse() * p.xf.origin - Vector3(0, Shaped.KEEL.x * 0.5, 0)
	t.ok(float(room.call().roof) - float(room.call().low) > 1.95, "%s: каюта в рост: %.2f" % [model, float(room.call().roof) - float(room.call().low)])
	var steps := func() -> Array: return (loose.call("ladder") as Array).filter(func(p: Build.Piece) -> bool: return p.data.get("part", "") == "aft" and absf((at.call(p) as Vector3).y - (float(room.call().roof) + float(room.call().low)) * 0.5) < 0.6)
	var wall: Build.Piece = null
	for p in y.ship().bulks:
		if absf(float(p.data.y0) - float(room.call().low)) < 0.3 and float(p.data.x) < 0.0 and (wall == null or float(p.data.x) > float(wall.data.x)):
			wall = p
	var doors := Shaped.doors_of(wall.data)
	var zs: Array = (steps.call() as Array).map(func(p: Build.Piece) -> float: return (at.call(p) as Vector3).z)
	t.ok(zs.size() == 2 and signf(zs[0]) != signf(zs[1]), "две лестницы по бокам: %s" % str(zs))
	t.ok(not doors.is_empty() and doors.all(func(d: float) -> bool: return zs.all(func(z: float) -> bool: return absf(z - d) > 0.70)), "двери %s между ними, двойная: %s" % [str(doors), wall.data.has("twin")])
	var helm: Build.Piece = (loose.call("helm") as Array)[0]
	t.ok(absf((at.call(helm) as Vector3).y - helm.size.y * 0.5 - float(roof.call())) < 0.15, "штурвал на крыше каюты: %.2f, крыша %.2f" % [(at.call(helm) as Vector3).y - helm.size.y * 0.5, roof.call()])
	var rails := y.ship().other.filter(func(p: Build.Piece) -> bool: return p.data.form == "balcony" and p.data.get("only", false) and (at.call(p) as Vector3).x < 0.0)
	t.ok(rails.size() >= 3 and rails.any(func(p: Build.Piece) -> bool: return p.data.has("x") and p.data.has("gap") and not (p.data.get("also", []) as Array).is_empty()), "перила вокруг и два прохода к лестницам: %d" % rails.size())
	var back := func() -> int: return y._loose(y.ship()).filter(func(p: Build.Piece) -> bool: return Lamps.has(p.item) and (at.call(p) as Vector3).x < -l * 0.45).size()
	t.ok(back.call() == int(y.o.poop.lamps), "кормовых фонарей %d из %d" % [back.call(), y.o.poop.lamps])
	await _shot(t, y, "b_t_%s" % model)
	# Другое место штурвалу и один фонарь.
	var was: Dictionary = (y.o.poop as Dictionary).duplicate()
	y.o.poop.helm = "deck"
	y.o.poop.lamps = 1
	await _make(t, y, "aft", "штурвал вниз, фонарь один")
	helm = (loose.call("helm") as Array)[0]
	t.ok(absf((at.call(helm) as Vector3).y - helm.size.y * 0.5 - float(y.o.decks[-1])) < 0.2 and back.call() == 1, "штурвал перед каютой: %.2f, фонарей %d" % [(at.call(helm) as Vector3).y - helm.size.y * 0.5, back.call()])
	y.o.poop = was
	await _make(t, y, "aft", "штурвал снова наверх")
	helm = (loose.call("helm") as Array)[0]
	t.ok((loose.call("helm") as Array).size() == 1 and absf((at.call(helm) as Vector3).y - helm.size.y * 0.5 - float(roof.call())) < 0.15 and back.call() == int(was.lamps), "штурвал наверху, фонарей %d" % back.call())
	# На плаву: рулевой наверху, и туда есть дорога по лестнице.
	y.s.mates.clear()
	var v: Vehicle = Y.lift(y.keel())
	await t.sec(1.0)
	var h: Build.Piece = v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "helm")[0]
	var post := Mate.on_deck(v, h.xf.origin + Vector3(0, 0, 0.75))
	t.ok(absf(post.y - (h.xf.origin.y - h.size.y * 0.5)) < 0.25, "рулевой стоит на крыше каюты: %.2f и %.2f" % [post.y, h.xf.origin.y - h.size.y * 0.5])
	var main := Vector3(0.6, float(Berth.levels(v)[-2].y), 1.0)  # палуба под крышей каюты: в трюм здесь трапа нет
	var hops := Berth.stairs(v, Berth.level_at(v, main.y), Berth.level_at(v, post.y), main)
	print("   трапов ", v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "ladder").map(func(p: Build.Piece) -> String: return "%s..%s" % [(p.xf * Vector3(0, -p.size.y * 0.5, 0)).snappedf(0.1), (p.xf * Vector3(0, p.size.y * 0.5, 0)).snappedf(0.1)]), " настилы ", Berth.levels(v).map(func(q: Dictionary) -> String: return "%.2f x%d" % [q.y, q.n]), " стоим ", main, " надо ", post)
	t.ok(not hops.is_empty(), "дорога наверх по лестницам: %s" % str(hops))
	var foot: Vector3 = v.global_transform * ((hops[0][0] if not hops.is_empty() else Vector3.ZERO) as Vector3) + Vector3(0, 0.9, 0)
	var grip := Climb.find(foot, false)
	t.ok(not grip.is_empty() and (grip.up as Vector3).y > 0.8, "и игроку есть за что взяться: %s" % str(grip.get("up", "")))
	v.lost = true
	v.queue_free()
	y.o = {}
	await t.sec(0.5)


## Рост под каждой палубой, ровный пол в трюме и балласт под ним. И по чертежам деревень, и по заказу отряда.
func _height(t: Node, model: String, l: float) -> void:
	var clear := func(v: Vehicle) -> Array:
		# От настила вверх лучом до того, во что упёрся бы головой: балка, доски, решётка.
		var out := []
		var all := Berth.levels(v)
		for i in all.size() - 1:
			var worst := 9.0
			for z: float in [-0.22, -0.1, 0.02, 0.13, 0.24]:
				for x: float in [0.0, 0.7, -0.7]:
					var from := v.global_transform * Vector3(x, float(all[i].y) + 0.35, v._len * z)  # выше решётки: она лежит на комингсе
					var h := G.ray(from, from + v.global_basis.y * 6.0, G.LAYER_VEHICLE)
					var q := v.piece_at(h.shape) if not h.is_empty() and h.collider == v else null
					if q and q.data.get("form", "") in ["deck", "grate"] or q and q.data.has("beam"):
						worst = minf(worst, (h.position as Vector3).distance_to(from) + 0.35)
			out.append(snappedf(worst, 0.01))
		return out
	var P := G.player
	if _land != Vector3.INF:
		await t.put(_land)
	var land: Vector3 = await Y._flat(t)  # корпус по заказу собирают здесь: из моря ровное место нашлось бы на дне
	_land = land + Vector3(0, 0.5, 0)
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 12, 24)
	await t.sec(4.0)
	# Судно деревни.
	var v := Shipwright.spawn(model, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
	await t.sec(12.0)
	var got: Array = clear.call(v)
	t.ok(got.size() > 0 and got.min() > 2.04, "%s деревни: в рост под каждой палубой: %s" % [model, str(got)])
	var tiers := Berth.levels(v)
	var steps := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "ladder" and p.data.get("part", "") == "hatch")
	if v._len > 9.0:
		var main: Dictionary = tiers.filter(func(l_: Dictionary) -> bool: return (l_.wide as Dictionary).size() > v._len * 2.4)[-1]
		var hops := Berth.stairs(v, main, tiers[0], Vector3.ZERO)
		t.ok(hops.size() == tiers.find(main) and steps.size() >= hops.size(), "%s: лестниц %d, дорога с главной палубы в трюм в %d пролёта, настилов %d" % [model, steps.size(), hops.size(), tiers.size()])
	print("   на воде: y ", snappedf(v.global_position.y, 0.01), " прямо ", snappedf(v.global_basis.y.y, 0.001), " масса ", int(v.mass), " камней ", int(v._stones), " объём ", snappedf(v._room, 0.1), " середина тяжести ", snappedf(v.center_of_mass.y, 0.01), " вода ", snappedf(v.water, 0.01))
	t.ok(v.global_basis.y.y > 0.97 and v.water < v._room * 0.02 and v._stones > 500.0, "стоит ровно, сухо, с балластом")
	v.lost = true
	v.queue_free()
	await t.sec(0.5)
	if l <= 0.0:
		return  # этот по заказу отряда не строят
	# То же, но заказ отряда: пол, камни, балки.
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(5.0)
	P.set_physics_process(true)
	var y := await _hull(t, l, ["ribs", "skin", "beams", "ballast", "hold", "deck", "hatch", "aft", "fore"], model)
	var sh := y.ship()
	var heaps := sh.other.filter(func(p: Build.Piece) -> bool: return p.data.form == "ballast")
	var low := float(y.o.floor)
	t.ok(heaps.size() >= int(l * 0.4) and heaps.all(func(p: Build.Piece) -> bool: return (sh.xf.affine_inverse() * p.xf.origin).y - Shaped.KEEL.x * 0.5 + 0.1 < low), "камни под полом: груд %d, пол на %.2f" % [heaps.size(), low])
	var boards := sh.decks.filter(func(p: Build.Piece) -> bool: return absf(float(p.data.y) - low) < 0.1).size()
	t.ok(boards > int(l) and y.done("hold") and y.done("ballast") and sh.other.any(func(p: Build.Piece) -> bool: return p.data.has("sump")), "пол от борта до борта, в нём лючок: досок %d" % boards)
	y.s.mates.clear()
	print("   щелей в борту ", snappedf(_gap(sh), 0.01))
	v = Y.lift(y.keel())
	v.freeze = true  # без стапеля оно легло бы на борт и треснуло
	t.ok(v.global_position.y > 0.0, "собрано на берегу, а не на дне: y %.1f" % v.global_position.y)
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 12, 24)
	await t.sec(5.0)
	v.global_transform = Transform3D(Basis(Vector3.UP, v.global_rotation.y), sea)
	# Сразу по осадке: с высоты тяжёлое судно ныряет и черпает бортом. Начало координат у снятого со стапеля посреди корпуса, меряем от киля.
	for p: Build.Piece in v.parts:
		if p.data.get("form", "") == "keel":
			v.global_position.y -= p.xf.origin.y + float(y.o.h) * 0.3
	v.freeze = false
	await t.sec(12.0)
	print("   вода ", snappedf(v.water, 0.01), " из ", snappedf(v._room, 0.1), ", масса ", int(v.mass), ", дыр в счёте ", v.bilge.holes.size())
	got = clear.call(v)
	t.ok(got.size() > 0 and got.min() > 2.04, "%s по заказу, с балками: %s" % [model, str(got)])
	t.ok(v.global_basis.y.y > 0.96 and v.water < v._room * 0.03, "на воде ровно и сухо: %.3f, осадка %.2f, середина тяжести %.2f" % [v.global_basis.y.y, -v.global_position.y, v.center_of_mass.y])
	v.lost = true
	v.queue_free()
	y.o = {}
	await t.sec(0.5)


## Суда прежних сборок: ниже палубы, без пола и балласта. Они открываются из записи, стоят на воде, по ним ходят, верфь их не ломает.
func _former(t: Node) -> void:
	var plans := {
		"was_ketch": {"l": 13.0, "k": 4.6, "bow": 0.28, "stern": 0.56, "decks": [1.25], "masts": [[0.16, 11.2, 2], [-0.24, 8.6, 1]], "cabin": true, "sprit": 4.4},
		"was_brig": {"l": 17.0, "k": 5.6, "bow": 0.28, "stern": 0.56, "decks": [0.45, 2.15], "round": 1, "gallery": [1, 1], "sprit": 5.0, "masts": [[0.22, 13.0, 2], [-0.16, 13.0, 2]], "cabin": true},
		"was_galleon": {"name": "galleon", "zones": [[-0.36, 7.75, true], [-0.15, 5.72, true], [0.12, 0.0, false], [0.33, 5.72, true], [9.0, 4.35, false]], "beak": 0.33, "l": 24.0, "k": 10.0, "bow": 2.45, "stern": 3.4, "decks": [1.3, 3.4, 5.5, 7.6], "round": 1, "gallery": [3, 3], "guns": 2, "sprit": 7.0, "figure": "figure_dragon", "masts": [[0.235, 16.0, 2], [0.02, 19.5, 2], [-0.30, 14.5, 2]], "cabin": true}}
	Shipwright.drafts.merge(plans, true)
	var sea: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 12, 24)
	await t.sec(4.0)
	for name: String in plans:
		var v0 := Shipwright.spawn(name, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
		await t.sec(1.0)
		var n := v0.parts.size()
		var d: Dictionary = JSON.parse_string(JSON.stringify(v0.save()))
		v0.lost = true
		v0.queue_free()
		await t.sec(0.5)
		var had: Array = G.game.vehicles.get_children()
		Vehicle.restore(d)
		await t.sec(1.0)
		var fresh: Array = G.game.vehicles.get_children().filter(func(q: Node) -> bool: return q is Vehicle and not q in had)
		t.ok(fresh.size() == 1 and (fresh[0] as Vehicle).parts.size() == n, "%s из записи цело: деталей %d" % [name, n])
		if fresh.is_empty():
			continue
		var v: Vehicle = fresh[0]
		await t.sec(12.0)
		var lv := Berth.levels(v)
		t.ok(v.global_basis.y.y > 0.96 and v.water < v._room * 0.03, "%s на воде ровно и сухо: %.3f, воды %.1f из %.0f" % [name, v.global_basis.y.y, v.water, v._room])
		var from := Vector3(0.6, float(lv[-1].y), v._len * 0.1)
		t.ok(lv.size() >= (plans[name].decks as Array).size() and not Berth.way(v, from, from + Vector3(0, 0, -v._len * 0.2)).is_empty(), "%s: настилов %d, по палубе ходят" % [name, lv.size()])
		v.battery.order("shut")
		await t.sec(3.0)
		v.lost = true
		v.queue_free()
		await t.sec(0.5)
	# На берегу верфь берёт такое судно под свою руку: готовое не разбирает и потолок не поднимает.
	P.set_physics_process(true)
	var c: Vector3 = await Y._flat(t)
	var up := Transform3D(Basis.IDENTITY, c + Vector3(0, 0.6, 0))
	for p: Build.Piece in Shipwright.parts("was_brig", 2):
		G.build.add(p.item, up * p.xf, p.size, p.data)
	Yard.touch()
	var y := G.folk.squad.yard
	y.s.store = {}
	y.o = {}
	t.ok(y.adopt(c, 40.0) and absf(float(y.o.h) - float(y.keel().data.h)) < 0.05, "верфь взяла прежний бриг: борт %.2f, палубы %s" % [float(y.o.h), str(y.o.decks)])
	for st: String in ["skin", "deck", "hatch"]:
		y.o.on[st] = true
	y.replan()
	var off := 0
	for st: String in y.todo:
		off += (y.todo[st] as Array).filter(func(e: Dictionary) -> bool: return e.op == "drop").size()
	t.ok(off == 0, "и ничего из готового не снимает: %d" % off)
	# Заказ прежней сборки: без пола и люков по промежуткам.
	var was: Dictionary = JSON.parse_string(JSON.stringify(y.save()))
	(was.o as Dictionary).erase("floor")
	(was.o as Dictionary).erase("hatches")
	y.restore(was)
	y.replan()
	t.ok(float(y.o.floor) == 0.0 and y.o.hatches is String and "hold" in y.o.none, "заказ прежней сборки открылся и пола не требует")
	await _done_with(t, y)
	y.o = {}


## То же своими руками: пол в трюме на нужной высоте, люк в готовой палубе, лестница в него, грузовой с сеткой. На стапеле и на плаву.
func _by_hand(t: Node) -> void:
	var y := await _hull(t, 17.0, ["ribs", "skin", "beams"], "brig")
	y.s.mates.clear()
	var P: Player = t.P
	for i in 6:
		P.bag.slots[i] = {"id": ["plank", "ladder", "hatchnet", "plank", "plank", "wedge"][i], "n": 40}
	P.bag.touch()
	var host: Vehicle = null
	for pass_ in 2:
		if pass_ == 1:
			var v0: Vehicle = Y.lift(y.keel())
			await t.sec(1.0)
			v0.freeze = true
			host = v0
		var ship := func() -> Yard.Ship:
			Yard.touch()
			var k: Build.Piece = null
			for p: Build.Piece in host.parts if host else G.build.parts.values():
				if p.data.get("form", "") == "keel":
					k = p
			return Yard.ship_of(k)
		var set_ := func(item: String, r: Dictionary) -> bool:
			if r.get("bad", "") != "" or not r.has("data"):
				print("      нельзя: ", r.get("bad", r))
				return false
			var s_: Yard.Ship = ship.call()
			if host:
				host.attach(item, r.xf, r.size, (r.data as Dictionary).duplicate(true))
			else:
				G.build.add(item, r.xf, r.size, (r.data as Dictionary).duplicate(true))
			Yard.placed(item, r.data, s_.keel)
			return true
		var sh: Yard.Ship = ship.call()
		if pass_ == 0:
			var low: Dictionary = Yard._plan_deck(sh, Vector3(0.3, 0.42 + Shaped.KEEL.x * 0.5, 0.2), Vector3(0, 1.5, 0))
			t.ok(low.has("data") and absf(float(low.data.y) - 0.4) < 0.06, "пол в трюме кладётся доской: на %.2f м над килем %s" % [float((low.get("data", {}) as Dictionary).get("y", -1.0)), low.get("bad", "")])
			var h := float(y.o.decks[-1])
			for yy: float in [float(low.data.y), h]:
				for i in sh.stations.size() - 1:
					for j in Yard.strips(sh):
						var r := Yard.deck_at(sh, i, yy, j, Yard.strips(sh), (float(sh.stations[i].x) + float(sh.stations[i + 1].x)) * 0.5)
						if not r.is_empty():
							r.data.n = 1
							G.build.add("plank", r.xf, r.size, r.data)
			sh = ship.call()
		var top := float(y.o.decks[-1])
		var n0 := sh.decks.size()
		var x := 1.2 if pass_ == 0 else -3.6
		var eye := Vector3(x, top + 0.02 + Shaped.KEEL.x * 0.5, 0.1)
		t.ok(set_.call("plank", Hatch.hand(sh, eye, false)), "людской люк прорублен в готовой палубе (%s)" % ("на плаву" if host else "на стапеле"))
		sh = ship.call()
		var c: Build.Piece = null
		for p in sh.other:
			if p.data.form == "coam" and absf(float(p.data.x) - x) < 0.6:
				c = p
		var free := func(at: Vector2, level: float) -> bool: return not sh.decks.any(func(p: Build.Piece) -> bool:
			var o_ := sh.xf.affine_inverse() * (sh.host.global_transform * p.xf.origin if sh.host else p.xf.origin)
			return absf(float(p.data.y) - level) < 0.1 and absf(o_.x - at.x) < p.size.x * 0.5 - 0.02 and absf(o_.z - at.y) < p.size.z * 0.5 - 0.02)
		t.ok(c != null and free.call(Vector2(c.data.x, c.data.z), top) and not free.call(Vector2(float(c.data.x), float(c.data.z) + 0.75), top), "под люком пусто, рядом палуба: досок %d -> %d" % [n0, sh.decks.size()])
		var got := Hatch.hand_ladder(sh, eye + Vector3(0.2, 0, 0))
		t.ok(set_.call("ladder", got) and absf(got.size.y * cos(float(got.data.tilt)) - (top - 0.4)) < 0.25, "лестница встала до пола трюма: длина %.2f, между настилами %.2f" % [got.size.y if got.has("size") else 0.0, top - 0.4])
		sh = ship.call()
		t.ok(Hatch.hand_ladder(sh, eye).get("bad", "") != "", "вторую в тот же люк не ставят")
		t.ok(Hatch.hand(sh, eye, false).get("bad", "") != "" and Hatch.hand(sh, Vector3(x, 0.42 + Shaped.KEEL.x * 0.5, 0), false).get("bad", "") != "", "ни поверх другого, ни в полу трюма люк не рубят")
		if pass_ == 0:
			var big := Hatch.hand(sh, Vector3(-3.5, top + Shaped.KEEL.x * 0.5, 0.4), true)
			print("   грузовой: ", big.get("why", big.get("bad", "")), " ", big.get("size", 0))
		await t.sec(0.6)
		if host:
			t.ok(Berth.stairs(host, Berth.level_at(host, Berth.levels(host)[-1].y), Berth.level_at(host, Berth.levels(host)[0].y), Vector3.ZERO).size() == 1, "команда нашла по ней дорогу в трюм")
		else:
			t.ok(G.build.parts.values().any(func(p: Build.Piece) -> bool: return p.item == "ladder" and p.data.get("part", "") == "hatch"), "лестница держится")
	host.lost = true
	host.queue_free()
	y.o = {}
	await t.sec(0.5)


## Люки в палубах по правилам промежутков: умолчания, выбор, перемена на готовом судне, спуск по лестнице до трюма.
func _ways(t: Node) -> void:
	var y := await _hull(t, 24.0, ["ribs", "skin", "beams", "ballast", "hold", "deck", "hatch", "aft", "fore", "masts", "pump", "helm"], "galleon")
	for k: String in y.ways:
		for g: Dictionary in y.ways[k]:
			print("   палуба ", k, " ", g.name, ": ", snappedf(float(g.b) - float(g.a), 0.1), " м, грузовой ", g.cargo, " спереди ", g.front, " сзади ", g.back, " людских ", g.crew, " выбрано ", g.set)
	var holes := func(k: String, crew: bool) -> Array: return (y._last_draft.pits.get(k, []) as Array).filter(func(q: Dictionary) -> bool: return q.crew == crew)
	var cargo: Array = holes.call("0", false)
	t.ok(cargo.size() == 1, "по умолчанию один грузовой: %d" % cargo.size())
	var big: Dictionary = cargo[0]
	var side := float(big.z1) - float(big.z0)
	var long := float(big.x1) - float(big.x0)
	var wide := Shaped.breadth(y.ship().stations[Yard._segment(y.ship(), (float(big.x0) + float(big.x1)) * 0.5)], float(y.o.decks[-1])) * 2.0
	t.ok(side / wide > 0.59 and side / wide < 0.71 and long > Hatch.GUNWAY - 0.01 and long < side + 0.01, "он на две трети ширины, а в тесноте короче: %.2f на %.2f м, это %d%% ширины" % [side, long, int(side / wide * 100.0)])
	t.ok((holes.call("-1", false) as Array).size() == 1 and absf(float(holes.call("-1", false)[0].x0) - float(big.x0)) < 0.01, "и сквозь пушечную палубу на той же вертикали")
	t.ok((holes.call("0", true) as Array).size() == 2, "людских по одному спереди и сзади: %d" % (holes.call("0", true) as Array).size())
	var sh := y.ship()
	var clear := func(k: String) -> bool:
		var yy := float(y.o.decks[(y.o.decks as Array).size() - 1 + int(k)])
		return (y._last_draft.pits[k] as Array).all(func(q: Dictionary) -> bool:
			var c := Vector2((float(q.x0) + float(q.x1)) * 0.5, (float(q.z0) + float(q.z1)) * 0.5)
			return not y.ship().decks.any(func(p: Build.Piece) -> bool:
				var o_ := y.ship().xf.affine_inverse() * p.xf.origin
				return absf(float(p.data.y) - yy) < 0.1 and absf(o_.x - c.x) < p.size.x * 0.5 - 0.02 and absf(o_.z - c.y) < p.size.z * 0.5 - 0.02))
	t.ok(clear.call("0") and clear.call("-1"), "в проёмах нет досок")
	var bars := sh.masts.filter(func(p: Build.Piece) -> bool: return p.data.has("beam"))
	for p: Build.Piece in bars:
		var o_ := sh.xf.affine_inverse() * p.xf.origin
		if o_.y > float(y.o.decks[0]) - 0.4 and o_.x > float(big.x0) and o_.x < float(big.x1) and absf(o_.z) - p.size.x * 0.5 < side * 0.5 - 0.05:
			print("   балка в проёме ", o_, " длина ", p.size.x, " ", p.data, " люк ", big, " палубы ", y.o.decks)
	t.ok(not bars.any(func(p: Build.Piece) -> bool:
		var o_ := sh.xf.affine_inverse() * p.xf.origin
		return o_.y > float(y.o.decks[0]) - 0.4 and o_.x > float(big.x0) and o_.x < float(big.x1) and absf(o_.z) - p.size.x * 0.5 < side * 0.5 - 0.05), "балки проём не перегораживают: %d" % bars.size())
	# Другой выбор на готовой палубе: без грузового, четыре людских квадратом.
	var g0: Dictionary = (y.ways["0"] as Array).filter(func(g: Dictionary) -> bool: return g.set.cargo)[0]
	var n0 := sh.decks.size()
	for q: Array in [[4, "fore", "ladder", 4], [2, "aft", "ladder", 2], [1, "fore", "stairs", 1], [0, "fore", "ladder", 0]]:
		y.o.hatches = {"0": {g0.key: Hatch.none().merged({"crew": q[0], "at": q[1], "way": q[2]}, true)}}
		await _make(t, y, "hatch", "людских %d %s %s" % [q[0], q[1], q[2]])
		var got: Array = holes.call("0", true)
		t.ok(got.size() == q[3] and (holes.call("0", false) as Array).is_empty() and clear.call("0"), "проёмов %d из %d" % [got.size(), q[3]])
		if q[0] == 4:
			var xs := got.map(func(h: Dictionary) -> float: return (float(h.x0) + float(h.x1)) * 0.5)
			var zs := got.map(func(h: Dictionary) -> float: return (float(h.z0) + float(h.z1)) * 0.5)
			t.ok(absf((float(xs.max()) - float(xs.min())) - (float(zs.max()) - float(zs.min()))) < 1.2 and absf((float(xs.max()) + float(xs.min())) * 0.5 - (float(g0.a) + float(g0.b)) * 0.5) < 0.1, "четыре квадратом вокруг середины: %s %s" % [str(xs), str(zs)])
			await _shot(t, y, "b_l_four")
	print("   досок в палубах ", n0, " -> ", y.ship().decks.size())
	y.o.hatches = {}
	await _make(t, y, "hatch", "снова по умолчанию")
	await _shot(t, y, "b_l_cargo")
	y.s.mates.clear()
	var v: Vehicle = Y.lift(y.keel())
	await t.sec(1.0)
	var all := Berth.levels(v)
	var top := Vector3(0.6, float(all[-3].y if all.size() > 4 else all[-2].y), 0.0)
	for i in all.size():
		if absf(float(all[i].y) - (float(y.o.decks[-1]) + 0.0)) < 0.6:
			top.y = float(all[i].y)
	var hold := Vector3(0.6, float(all[0].y), 2.0)
	var hops := Berth.stairs(v, Berth.level_at(v, top.y), Berth.level_at(v, hold.y), top)
	t.ok(hops.size() >= 2, "с палубы в трюм дорога по лестницам, пролётов %d: %s" % [hops.size(), str(hops).left(200)])
	# Пушке и тюкам: через грузовой люк на пушечную палубу и в трюм одной вертикалью, груз складывают не над проёмом.
	var gun := Lading.size({"id": "cannon"})
	for q: Array in [["на пушечную палубу", float(y.o.decks[-2])], ["в трюм", float(all[0].y) - Shaped.KEEL.x * 0.5]]:
		var d := all.find(Berth.level_at(v, float(q[1]) + Shaped.KEEL.x * 0.5 + 0.1))
		var f := Lading.route(v, d, gun, Vector3(1.8, 0, 0))
		t.ok(f.has("stages") and (f.stages as Array).size() == 1 and int(f.stages[0].hi) == -1, "пушка идёт %s через люк: настил %d из %d, %s" % [q[0], d, all.size(), str(f).left(160)])
	var h := Freight.hatch_of(v)
	var over: Array = (Berth.level_at(v, (h.deck as Vector3).y + 0.1).get("pits", []) as Array).filter(func(q: Array) -> bool: return h.deck.x > float(q[0]) - 0.3 and h.deck.x < float(q[1]) + 0.3 and h.deck.z > float(q[2]) - 0.3 and h.deck.z < float(q[3]) + 0.3)
	t.ok(over.is_empty() and h.has("mouth"), "груз складывают рядом с люком: %s" % str(h).left(200))
	# Вдоль палубы от носа к корме: ни один шаг не над проёмом.
	var pit: Array = Berth.level_at(v, top.y).get("pits", [])
	var bow := Vector3(0.42, top.y, float(pit.map(func(q: Array) -> float: return q[2]).min()) - 0.6)
	var aft := Vector3(0.42, top.y, float(pit.map(func(q: Array) -> float: return q[3]).max()) + 0.6)
	var from := bow
	var wet := 0
	var road := Berth.way(v, bow, aft)
	for p: Vector3 in road:
		for i in 40:
			var c := from.lerp(p, i / 40.0)
			wet += int(pit.any(func(q: Array) -> bool: return c.x > float(q[0]) and c.x < float(q[1]) and c.z > float(q[2]) and c.z < float(q[3])))
		from = p
	t.ok(wet == 0 and pit.size() > 0, "по палубе обходят проёмы, проёмов %d, точек пути %d, над проёмом %d" % [pit.size(), road.size(), wet])
	var lids := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "coam" and p.data.crew).size()
	t.ok(lids > 0 and Hatch.batten(v, true) == lids and Hatch.batten(v, false) == lids, "крышки закрыли и открыли: %d" % lids)
	v.battery.order("shut")
	await t.sec(float(lids) + 2.5)
	t.ok(Hatch.lids(v, false).size() == lids, "задраили вместе с пушечными: %d" % Hatch.lids(v, false).size())
	v.lost = true
	v.queue_free()
	y.o = {}
	await t.sec(0.5)


## Огонь и стройка: киль кладут в стороне от костра, лагерь - в стороне от киля, а сгорел киль - закладывают новый.
func _blaze(t: Node) -> void:
	var y := await _hull(t, 7.0, ["ribs"], "sloop")
	var s := y.s
	if s.mates.is_empty():
		_hire(s, 1, y.at + Vector3(0, 0, 9))  # без людей верфь стоит
	y.whole()
	await t.sec(1.0)
	t.ok(not "keel" in y.line and "skin" in y.line, "стройка идёт: %s" % str(y.line))
	var c := y.at
	var bad := s.make_camp(c + Vector3(1.0, 0, 2.0))
	t.ok(bad == "" and G.flat(s.camp.at).distance_to(G.flat(c)) > 3.5 + Squad.SPARK - 0.1, "лагерь встал в стороне от киля: %.1f м %s" % [G.flat(s.camp.at).distance_to(G.flat(c)) if bad == "" else -1.0, bad])
	s.camp = {}
	var f := G.fires.make(c + Vector3(0.5, 0.0, 0.0), "campfire")
	f.fuel = 900.0
	f.ignite()
	G.build.remove(y.keel().id, true)
	await t.sec(5.0)
	t.ok(y.line.size() > 5 and y.line[0] == "keel" and "ribs" in y.line, "киль сгорел - закладывают новый: %s" % str(y.line))
	t.ok(y.at != Vector3.INF and not Squad._hot(y.at, 3.5), "и подальше от огня: %.1f м" % G.flat(y.at).distance_to(G.flat(c)))
	var k := y.keel_plan()
	t.ok(str(k.bad) == "", "место годное: %s" % str(k.bad))
	y.exec({"op": "add", "st": "keel", "item": "keel", "xf": k.xf, "size": k.size, "data": k.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
	await t.sec(1.0)
	t.ok(y.keel() != null and not "keel" in y.line and "ribs" in y.line, "стройка пошла дальше: %s" % str(y.line))
	# Игрок велит заложить судно прямо у костра.
	await _done_with(t, y)
	y.at = Vector3.INF
	s.site = {}
	var p := G.player
	p.yaw = 0.0
	p.global_position = f.global_position + Vector3(0, 0.3, 4.0)
	bad = s.lay_keel(7.0)
	t.ok(bad == "" and s.site.has("keel") and not Squad._hot(s.site.at, 3.4), "у костра киль не кладут, отходят: %s" % (bad if bad != "" else "%.1f м" % G.flat(s.site.at).distance_to(G.flat(f.global_position))))
	f.put_out()
	s.site = {}
