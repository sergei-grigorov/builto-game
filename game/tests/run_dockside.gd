extends RefCounted
## Жизнь порта. Арг: m - осадка и посадка судов по чертежам, p - кто стоит в порту, w - разгрузка и отход, l - малые лодки,
## r - развалины вместо города, s - сохранение, o - за краем видимости: ушли, вернулись, груз тот же,
## h - трюмы: сколько груза входит в прежние чертежи и в торговые виды; k - виды каталога: как сидят в воде, все; v - порт: какие виды встают у причалов и на рейде, не пересекаются ли, хватает ли воды.
## c - отход и подход: корпус с бушпритом и рулём не заходит в пирс, набережную и чужие суда ни на одном шаге, все виды;

var T: Node
var Y: RefCounted
var _coming: Variant = null  # к какому городу подходим издали


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "p"
	if only.contains("m"):
		await _measure()
	if only.contains("k"):
		await _measure(Kinds.LIST.keys().filter(func(k: String) -> bool: return Kinds.size(k).x > 6.5).map(func(k: String) -> String: return Traders.MARK + k))
	if only.contains("h"):
		await _holds()
	if not only.lstrip("mkh").is_empty():
		var w := await _city(only.contains("g"))
		if w.is_empty():
			return
		if only.contains("v"):
			await _sorts(w)
		if only.contains("n"):
			await _routes(w)
		if only.contains("p"):
			await _who(w)
		if only.contains("c"):
			await _clear(w)
		if only.contains("w"):
			await _work(w)
		if only.contains("t"):
			await _roadstead(w)
		if only.contains("l"):
			await _small(w)
		if only.contains("o"):
			await _over(w)
		if only.contains("s"):
			await _saved(w)
		if only.contains("r"):
			await _ruins(w)


## Город с портом у берега.
func _city(deep := false) -> Dictionary:  # deep - самый глубокий порт округи: сюда ходят большие суда
	var F := G.folk
	F.era = {"brick": true, "iron": true, "tiles": true, "ship": true, "hull1": true, "hull2": true, "hull3": true, "hull4": true, "sail": true}
	var w := {}
	var best := -1.0
	for q in F.around(G.player.global_position, 30 if deep else 8):
		if deep:
			if not q.style in ["wood", "stone"] or not F._shore(q) or Harbor.water(q, 16.0) < 1.4:
				continue
			var s := Port.site(F._shore_xf(q), F._port_side(q))
			if s.is_empty():
				continue
			var o: Vector3 = (s.f as Transform3D) * Vector3(0, 0, -45.0)
			var out: Array = Dockside._way_out(o)
			var road := 0.0
			for z: float in [70.0, 95.0, 125.0, 160.0, 195.0, 220.0]:
				road = maxf(road, Dockside._deep((s.f as Transform3D) * Vector3(0, 0, -z)))
			print("    берег: ", q.name, " выход %.1f рейд %.1f" % [float(out[0]), road])
			if minf(float(out[0]), road) > best:
				best = minf(float(out[0]), road)
				w = q
		elif w.is_empty() and q.style in ["wood", "stone"] and F._shore(q) and Harbor.water(q, 16.0) > 1.4 and not Port.scout(F._port_job(q)).is_empty():
			w = q
	T.ok(not w.is_empty(), "место: %s" % w.get("name", "-"))
	if w.is_empty():
		return w
	Ages.hurry(w)
	w.town = true
	w.city = true
	w.pop = 24
	await T.put(w.p + Vector3(5, 1.0, 5))
	await T.sec(5.0)
	(w.queue as Array).clear()
	F.force = "port"
	F._start_next(w)
	F.force = ""
	F._finish(w)
	F.built(w)
	await T.sec(1.0)
	T.ok(w.has("port") and not (w.port as Dictionary).is_empty(), "порт построен: причалов %d, мест на рейде %d" % [w.port.berths.size(), w.port.roads.size()])
	for q: Dictionary in w.port.berths:
		print("    причал глубина %.1f длина %.0f" % [float(q.deep), float(q.l)])
	return w


## Машина под нагрузкой рисует мало кадров, а судно собирают понемногу за кадр: поможем.
func _rush() -> void:
	if _coming != null and G.folk.dockside.far.any(func(t: Dictionary) -> bool: return t.to == _coming.id and t.leg == "stay" and t.has("view")):
		# Силуэты у причалов уже видно: подходим ближе, и на их места встают настоящие.
		var f := G.arr_xf(_coming.port.xf) * Vector3(0, 0, 285.0)
		_coming = null
		G.player.global_position = Vector3(f.x, G.world.top(f.x, f.z) + 1.5, f.z)
		G.player.reset_physics_interpolation()
	for i in 12:
		G.folk.dockside._build()


func _measure(list: Array = Dockside.DEEP.keys()) -> void:
	var c := G.player.global_position
	var at := Vector3.INF
	for r: float in [300.0, 500.0, 800.0, 1200.0]:
		for i in 24:
			var p := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if at == Vector3.INF and Dockside._floats(p, 0.0, 60.0, 8.0) and Dockside._floats(p, PI * 0.5, 60.0, 8.0):
				at = Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	T.ok(at != Vector3.INF, "глубокая вода %s" % at)
	G.player.set_physics_process(false)
	G.player.global_position = at + Vector3(14, 22, 0)
	for i in 80:
		await T.sec(0.5)
		if G.terrain.loaded(at) and G.terrain._running == 0 and G.terrain._want.is_empty():
			break
	for k: String in list:
		var s := Traders.spawn(k, Transform3D(Basis.IDENTITY, at + Vector3(0, Traders.line(k) + 0.3, 0)))
		await T.sec(0.2)
		s.moored = false
		var got := 0.0
		var floor_: float = s.parts.reduce(func(m: float, p: Build.Piece) -> float: return minf(m, p.xf.origin.y), 0.0)
		var keel := s.parts.filter(func(p: Build.Piece) -> bool: return p.xf.origin.y < floor_ + 0.4)
		var low := 0.0  # самая низкая точка за всё время, а не за один миг: волна то поднимает киль, то топит
		for i in 14:
			for n in 5:
				await T.sec(0.2)
				if i > 7:
					for p: Build.Piece in keel:
						low = minf(low, (s.global_transform * p.xf).origin.y - at.y)
			if i > 7:
				got += (s.global_position.y - at.y) / 6.0  # среднее: волна качает
		print("    %s: длина %.1f ширина %.1f деталей %d линия %.2f осадка %.2f низ %.2f наклон %.2f" % [k, s._len, s._wide, s.parts.size(), got, s.draft(), low, s.global_basis.y.y])
		T.ok(absf(got - Traders.line(k)) < 0.25 and s.global_basis.y.y > 0.97, "%s у причала стоит по своей осадке: сам сел на %.2f, у причала %.2f" % [k, got, Traders.line(k)])
		T.ok(-low + Shaped.KEEL.x * 0.5 < float(Traders.of(k).deep), "%s: киль на %.2f под водой, глубины просит %.2f" % [k, -low, float(Traders.of(k).deep)])
		T.ok(s._len > float(Traders.of(k).l) - 1.0 and s._len < float(Traders.of(k).l) + float(Traders.of(k).sprit) + 3.0 and absf(s._wide - float(Traders.of(k).wide)) < 1.6 or not k.begins_with(Traders.MARK), "%s: корпус %.1f x %.1f, по таблице %.1f x %.1f" % [k, s._len, s._wide, float(Traders.of(k).l), float(Traders.of(k).wide)])
		s.lost = true
		s.queue_free()
		await T.sec(0.5)
	G.player.set_physics_process(true)


## Куда отсюда можно уйти и во что обходится каждая часть хода.
func _routes(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	await T.put(f * Vector3(0, 1.5, 4.0))
	await T.sec(5.0)
	for k: String in ["sloop", "ketch", "brig"]:
		var c: Dictionary = Shipwright.PLANS[k]
		var here := D.place(w, c.l, c.k, Dockside.DEEP[k])
		print("    ", k, " здесь ", here.get("slot", "-"))
		if here.is_empty():
			continue
		for b: Dictionary in Dockside._coast(f.origin, 6):
			var s := D.place(b, c.l, c.k, Dockside.DEEP[k])
			var u := Time.get_ticks_usec()
			var way := Harbor.fairway(G.vec(here.gate), G.vec(s.gate), Dockside.DEEP[k]) if not s.is_empty() else []
			print("      ", b.name, " %.0f м " % G.flat(b.p).distance_to(G.flat(f.origin)), s.get("slot", "нет места"), " путь ", way.size(), " %.1f мс" % ((Time.get_ticks_usec() - u) / 1000.0))
		for i in 3:
			var o := Dockside._open(f.origin, Dockside.DEEP[k])
			print("      море ", o, " путь ", Harbor.fairway(G.vec(here.gate), o, Dockside.DEEP[k]).size() if o != Vector3.INF else -1)
	for q: Array in [["populate", func() -> void: D._populate(w)], ["porters", func() -> void: D._porters(w, 10.0)], ["craft", func() -> void: (D.craft[w.id] as Dockside.Craft).tick()], ["pick", func() -> void: D._pick(w, true)], ["place", func() -> void: D.place(w, 17.0, 5.0, 2.0)], ["origin", func() -> void: D._origin(w, "brig")], ["coast", func() -> void: Dockside._coast(w.p, 4)], ["open", func() -> void: Dockside._open(f.origin, 2.0)], ["owner", func() -> void: D._owner(w)], ["moorings", func() -> void: Dockside.moorings(w, [])]]:
		var u := Time.get_ticks_usec()
		for i in 5:
			(q[1] as Callable).call()
		print("    ", q[0], " мкс ", (Time.get_ticks_usec() - u) / 5)


## Сколько груза принимает трюм.
func _holds() -> void:
	var at := G.player.global_position + Vector3(0, 60, 0)
	var list := ["ketch", "brig", "fluyt"] + Kinds.LIST.keys().filter(func(k: String) -> bool: return Kinds.LIST[k].sort == "trade" and Kinds.size(k).x > 11.0).map(func(k: String) -> String: return Traders.MARK + k)
	for k: String in list:
		var s := Traders.spawn(k, Transform3D(Basis.IDENTITY, at))
		Dockside.still(s)
		await T.sec(1.0)
		var home := {}
		for p in s.parts:
			if p.data.has("home"):
				home = p.data.home
		var lv := Berth.levels(s)
		var racks := Hold.racks(s).size()
		var full := Hold.boxes(s).size()
		var bad := [Hold.stow(s, "cloth", 18), Hold.stow(s, "ingot_iron", 12), Hold.stow(s, "log", 6)]
		print("    ", k, ": настилов ", lv.size(), " мест ", racks, " было тары ", full, " стало ", Hold.boxes(s).size(), " стены ", lv[0].walls, " home ", home, " ткань в счёте ", Hold.count(s, "cloth"), " goods ", Freight.goods(s))
		T.ok(bad == [0, 0, 0] and Hold.count(s, "cloth") == 18 and int(Freight.goods(s).get("cloth", 0)) == 18, "%s: груз вошёл, не вошло %s" % [k, bad])
		s.lost = true
		s.queue_free()
		await T.sec(0.3)


## Каждый вид каталога просит место в пустом порту, потом порт заполняется, как в игре.
func _sorts(w: Dictionary) -> void:
	var D := G.folk.dockside
	for t: Dictionary in D.ships_at(w.id):
		G.folk.harbor.trips.erase(t)
		(t.ship as Vehicle).lost = true
		(t.ship as Vehicle).queue_free()
	D.far.clear()
	await T.sec(0.5)
	var pier := []
	var road := []
	var none := []
	var dry := []
	for id: String in Kinds.LIST:
		var c := Traders.of(Traders.MARK + id)
		var l := float(c.l)
		if l < 6.5:
			continue
		var q := D.place(w, l, c.wide, c.deep)
		(none if q.is_empty() else road if q.road else pier).append(id)
		if not q.is_empty() and not Dockside._floats(G.vec(q.at), float(q.yaw), l, float(c.deep)):
			dry.append(id)
	print("      выход из порта %.1f, рейд " % float(Dockside._way_out(G.vec(w.port.boats[0][0] if w.port.has("boats") and w.port.boats[0][0] is Array else Dockside.beach(w)[0]))[0]), (w.port.roads as Array).map(func(q: Array) -> float: return snappedf(Dockside._deep(G.vec(q)), 0.1)))
	print("      у причала: ", pier, "\n      на рейде: ", road, "\n      места нет: ", none)
	T.ok(pier.size() > 5 and (road.size() > 3 or not OS.get_cmdline_user_args()[3].contains("g")) and dry.is_empty(), "у причала %d видов, на рейде %d, не вошло %d; на мели: %s" % [pier.size(), road.size(), none.size(), dry])
	T.ok(pier.all(func(id: String) -> bool: return not Kinds.LIST[id].s == "line"), "линейные к стенке не встают")
	# Сто дней порта: кого сюда приводит случай. Места не пересекаются.
	var seen := {}
	var bad := []
	for i in 60:
		var here: Array = []
		D.far.clear()
		for k in 5:
			var plan := D._pick(w, k % 3 == 2)
			if plan == "":
				continue
			var c := Traders.of(plan)
			var spot := D.place(w, c.l, c.wide, c.deep, "r" if k % 3 == 2 else "b")
			seen[plan] = int(seen.get(plan, 0)) + 1
			for o: Array in here:
				if Dockside._cross(o, Dockside._box(G.vec(spot.at), float(spot.yaw), c.l, c.wide)):
					bad.append(plan)
			here.append(Dockside._box(G.vec(spot.at), float(spot.yaw), c.l, c.wide))
			D.far.append({"id": k, "to": w.id, "from": w.id, "plan": plan, "slot": spot.slot, "spot": spot, "at": spot.at, "yaw": spot.yaw, "leg": "stay", "t": 9.0, "last": G.sky.time, "need": c.deep, "load": {}, "skip": [], "been": []})
	D.far.clear()
	var war := 0
	var all := 0
	for k: String in seen:
		all += int(seen[k])
		war += int(seen[k]) if Traders.war(k) else 0
	print("      берег ", Traders.land(w.p), ", век ", Traders.century(w), ": ", seen)
	T.ok(bad.is_empty(), "суда не стоят друг в друге: %s" % [bad])
	T.ok(seen.size() >= 10 and war * 3 < all, "видов заходило %d, военных %d из %d" % [seen.size(), war, all])
	# Запись прежней версии: рейс с чертежом без пометки остаётся прежним судном.
	T.ok(Traders.has("brig") and is_equal_approx(float(Traders.of("brig").l), float(Shipwright.PLANS.brig.l)) and not Traders.has("k/нет"), "старые рейсы помнят свои суда")
	var u := Time.get_ticks_usec()
	for i in 20:
		D._pick(w, i % 2 == 0)
	print("      выбор судна мкс ", (Time.get_ticks_usec() - u) / 20)


func _state(w: Dictionary) -> void:
	for t: Dictionary in G.folk.dockside.ships_at(w.id):
		var n := G.folk.freight.left(t)
		print("      ", t.plan, " место ", t.slot, " нога ", t.leg, " снять ", n.x, " взять ", n.y, " уйдёт через %.2f" % float(t.t))


## Подход издалека: в порту уже кто-то есть, у каждого судна команда.
func _who(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	await T.put(f * Vector3(0, 1.5, 445.0))
	_coming = w
	for i in 240:
		await T.sec(0.5)
		_rush()
		if D.ships_at(w.id).size() >= 2 and D._laying.is_empty():
			break
	_state(w)
	var here: Array = D.ships_at(w.id)
	T.ok(here.size() >= 2, "судов в порту и на подходе: %d" % here.size())
	await T.put(f * Vector3(0, 1.5, 4.0))
	for i in 20:
		await T.sec(2.0)
		if i > 4 and (D._gangs.get(w.id, []) as Array).size() >= 2:
			break
	_state(w)
	for t: Dictionary in D.ships_at(w.id):
		var men: Array = G.folk.harbor._men.get(t.id, [])
		if (t.ship as Vehicle).global_position.distance_to(G.player.global_position) < 125.0:
			T.ok(men.size() >= 2, "%s: на борту %d" % [t.plan, men.size()])
		var y := (t.ship as Vehicle).global_position.y
		print("      на воде ", t.plan, " линия %.2f" % (y - G.world.water_level((t.ship as Vehicle).global_position.x, (t.ship as Vehicle).global_position.z)))
	var gang: Array = D._gangs.get(w.id, [])
	T.ok(gang.size() >= 2, "грузчиков %d" % gang.size())
	await Y._look(T, f * Vector3(0, 2, -8), f.basis * Vector3(14, 9, 26), "do_port")
	await Y._look(T, f * Vector3(0, 2, -20), f.basis * Vector3(-30, 16, -60), "do_sea")
	var u := Time.get_ticks_usec()
	for i in 200:
		D.tick(0.016)
	print("    tick мкс ", (Time.get_ticks_usec() - u) / 200.0)
	u = Time.get_ticks_usec()
	for i in 200:
		D.drift(0.016)
	print("    drift мкс ", (Time.get_ticks_usec() - u) / 200.0)


## Разгрузка: грузчики и шлюпки, потом припасы и отход к следующему порту.
func _work(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	if D.ships_at(w.id).is_empty():
		await T.put(f * Vector3(0, 1.5, 445.0))
		_coming = w
		for i in 200:
			await T.sec(0.5)
			_rush()
			if D.ships_at(w.id).any(func(t: Dictionary) -> bool: return t.leg == "stay") and D._laying.is_empty():
				break
	await T.put(f * Vector3(0, 1.5, 4.0))
	await T.sec(6.0)
	var seen := {}
	for t: Dictionary in D.ships_at(w.id):
		if t.leg == "stay":
			if G.folk.freight.of_trip(t) == null:
				D._goods(t, t.ship)
			t.t = 0.03
			seen[t.id] = [t, G.folk.freight.of_trip(t)]
	T.ok(not seen.is_empty(), "стоят под разгрузкой: %d" % seen.size())
	# Подпись моряка - о том, что делают сейчас: ночью груз не возят и «разгружаемся» не говорят.
	for id: int in seen:
		var hand: Array = (G.folk.harbor._men.get(id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Dockside.Sailor)
		if hand.is_empty() or G.folk.freight.left(seen[id][0]).x == 0:
			continue
		var now := G.sky.time
		var says := []
		for h: float in [12.0, 20.6]:
			G.sky.time = floorf(now) + h / 24.0
			says.append([Freight.working(), (hand[0] as Person).brain.label(hand[0]).get_slice("\n", 1)])
		G.sky.time = now
		T.ok(says.all(func(q: Array) -> bool: return q[0] == (q[1] == Lang.t("Разгружаемся"))) and not says[1][0], "подпись моряка днём и ночью: %s" % [says])
	Engine.time_scale = 4.0
	var steps := {}
	var carried := 0
	var left_at := {}
	var ashore := 0
	var stood := 0  # сколько раз видели двоих стоящих на судне
	var tight := 0  # и сколько из них - друг в друге
	var who := {}
	for i in 340:  # четверо носят по тюку: на трёх судах работы на четверть часа
		await T.sec(2.0)
		for id: int in seen:
			var men: Array = (G.folk.harbor._men.get(id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).state != "walk" and not (q as Person).dead)
			for a in men.size():
				for b in a:
					stood += 1
					if (men[a] as Person).global_position.distance_to((men[b] as Person).global_position) < 0.45:
						tight += 1
						who["%s и %s, люк %s" % [men[a].pname, men[b].pname, seen[id][0].plan]] = true
		for id: int in seen:
			if seen[id][0].leg in ["cast", "out", "dock"] or seen[id][0].to != w.id or not seen[id][0] in G.folk.harbor.trips:
				left_at[id] = true
		for n in D.tenders:
			if is_instance_valid(n):
				steps[n._step] = true
		for q: Variant in D._gangs.get(w.id, []):
			if is_instance_valid(q) and (q as Person)._load.visible:
				carried += 1
		var left := 0
		for id: int in seen:
			left += (seen[id][1] as Freight.Order).left().size()
			ashore += (seen[id][1] as Freight.Order).count("shore")
		G.sky.time = floorf(G.sky.time) + clampf(fposmod(G.sky.time, 1.0), 0.30, 0.76)
		if i % 15 == 0:
			print("    осталось ", left, " ", seen.values().map(func(q: Array) -> String: return "%s: %s" % [q[0].leg, G.folk.freight.note(q[1]).get_slice("\n", 1)]), " грузчиков ", (D._gangs.get(w.id, []) as Array).size(), " шаги лодок ", steps.keys(), " с ношей ", carried)
			for n in D.tenders:
				if is_instance_valid(n):
					print("      лодка ", n._step, " нош ", n.left, " до причала %.0f" % n.global_position.distance_to(n._quay()), " точек ", n._way.size())
		if i == 20:
			Engine.time_scale = 1.0
			await Y._look(T, f * Vector3(0, 1, 0), f.basis * Vector3(12, 5, 14), "do_work")
			Engine.time_scale = 4.0
		if left == 0:
			break
	# Последний тюк уже на месте, а тот, кто его нёс, ещё идёт обратно: наряд закрывают следом.
	await T.till(func() -> bool: return seen.values().all(func(q: Array) -> bool: return (q[1] as Freight.Order).over), 60.0)
	Engine.time_scale = 1.0
	var all := true
	for id: int in seen:
		all = all and (seen[id][1] as Freight.Order).over
	for id: int in seen:
		var o: Freight.Order = seen[id][1]
		if not o.over:
			print("      застряло: ", seen[id][0].plan, " место ", seen[id][0].slot, " люк ", o.hatch, " люди ", (G.folk.harbor._men.get(id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q)).map(func(q: Person) -> String:
				var j: Variant = q.brain.get("_stow") if q.brain else null
				return "%s шаг %d путь %d у %s" % [q.brain.get("role"), j._step, j._way.size(), j.at] if j else "%s без дела" % q.brain.get("role")), " груз ", o.left().map(func(l: Dictionary) -> String: return "%s %s %s %s" % [l.id, l.at, "внутрь" if l["in"] else "наружу", l.get("busy", 0)]))
	T.ok(all, "разгрузили и снабдили всех")
	T.ok(stood > 0 and tight * 50 <= stood, "матросы не стоят друг в друге: %d раз из %d %s" % [tight, stood, who.keys().slice(0, 4)])
	T.ok(carried > 0 and ashore > 0, "грузчики носят: %d замеров, товар лежал на берегу: %d" % [carried, ashore])
	# Отход.
	G.sky.time = floorf(G.sky.time) + 1.4
	G.sky.wind = 0.3
	for id: int in seen:
		seen[id][0].t = 0.0
	var gone := 0
	Engine.time_scale = 4.0
	for i in 150:
		await T.sec(2.0)
		for id: int in seen:
			if seen[id][0].leg in ["cast", "out"] or not seen[id][0] in G.folk.harbor.trips:
				left_at[id] = true
		gone = left_at.size()
		if gone == seen.size():
			break
	Engine.time_scale = 1.0
	for id: int in seen:
		print("      ", seen[id][0].plan, " -> ", seen[id][0].leg, " в ", G.folk.villages[seen[id][0].to].name, " точек ", seen[id][0].way.size(), " пробовал ", seen[id][0].skip.size())
	T.ok(gone > 0, "ушли дальше: %d из %d" % [gone, seen.size()])
	await T.sec(14.0)
	await Y._look(T, f * Vector3(0, 2, -20), f.basis * Vector3(-20, 14, 24), "do_leave")


## Большое судно на рейде: спускают шлюпку, гребут к лестнице, грузчики несут товар, назад - припасы.
func _roadstead(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	await T.put(f * Vector3(0, 1.5, 4.0))
	# Весь рабочий день впереди. Часы ставят до того, как бриг возьмёт груз: иначе ночь прошла бы у него разом, и лодкам везти нечего.
	G.sky.time = floorf(G.sky.time) + (0.26 if fposmod(G.sky.time, 1.0) <= 0.26 else 1.26)
	await T.sec(4.0)
	# Места лодкам порта размечает рабочий поток: пока их нет, судно возит груз одними своими.
	var row: bool = await T.till(func() -> bool: return D.craft.has(w.id) and (D.craft[w.id] as Dockside.Craft)._mm != null, 60.0)
	print("      лодки порта размечены: ", row, ", свободных ", (D.craft[w.id] as Dockside.Craft)._idle.size() if D.craft.has(w.id) else 0)
	var c: Dictionary = Shipwright.PLANS.brig
	var spot := D.place(w, c.l, c.k, Dockside.DEEP.brig, "r")
	T.ok(not spot.is_empty(), "место на рейде: %s, до лестницы %.0f м" % [spot.get("slot", "-"), G.flat(G.vec(spot.at)).distance_to(G.flat(G.vec(Dockside.beach(w)[0]))) if not spot.is_empty() else -1.0])
	if spot.is_empty():
		return
	D._next[w.id] = 1e9  # новых судов пока не надо
	for i in 200:
		if D._laying.is_empty():
			break
		await T.sec(0.5)
		_rush()
	var got := [{}]
	D._lay("brig", str(w.id), Dockside._pose(spot, "brig"), func(s: Vehicle) -> void:
		var q := D._trip(D._owner(w), w, s, "brig", spot)
		q.load = {"plank": 14, "salt": 8, "cloth": 8}
		G.folk.harbor._cargo(s, q.load)
		D._goods(q, s)
		got[0] = q)
	for i in 300:
		await T.sec(0.5)
		_rush()
		if not (got[0] as Dictionary).is_empty():
			break
		if i % 100 == 99:
			print("      собирают: ", D._laying.get("i", -1), " из ", (D._laying.parts as Array).size() if D._laying.get("parts") != null else -1, ", кадров ", Engine.get_process_frames())
	T.ok(not (got[0] as Dictionary).is_empty(), "бриг встал на рейд")
	if (got[0] as Dictionary).is_empty():
		return
	var t: Dictionary = got[0]
	var s: Vehicle = t.ship
	t.t = 0.9
	var o := G.folk.freight.of_trip(t)
	w.stock_day = G.sky.day()
	var stock := int(w.stock.get("plank", 0))
	print("      ", Freight.tell(o.plan), " ", o.plan)
	await Y._look(T, s.global_position + Vector3(0, 2, 0), s.global_basis * Vector3(16, 8, 14), "do_brig")
	await T.put(f * Vector3(0, 1.5, 4.0))
	Engine.time_scale = 4.0
	var steps := {}
	var near := 99.0
	var ghost := 0  # ноша уже на берегу, а лодка всё считает её своей
	for i in 420:
		await T.sec(2.0)
		# Часы назад не крутим: под вечер сразу утро, иначе дело по часам никогда не наступит.
		# Прыжок убирает шлюпку с воды и считает груз по часам, поэтому ждут, пока рабочий день кончится и сам.
		if not Freight.working() and D.tenders.is_empty() or G.sky.hour() > 23.0:
			print("      вечер, час %.1f, перевели на утро; %s" % [G.sky.hour(), G.folk.freight.note(o).get_slice("\n", 1)])
			G.sky.time = floorf(G.sky.time) + (0.26 if G.sky.hour() < 6.0 else 1.26)
		for n in D.tenders:
			if is_instance_valid(n):
				steps[n._step] = int(steps.get(n._step, 0)) + 1
				near = minf(near, n.global_position.distance_to(n._quay()))
				if n is Ferry:
					ghost += (n as Ferry).hold.filter(func(l: Dictionary) -> bool: return l.at != "boat").size()
				if (n as Ferry).craft.kind != "ship" if n is Ferry else false:
					steps["лодка с берега"] = int(steps.get("лодка с берега", 0)) + 1
		if i % 20 == 0:
			print("      ", G.folk.freight.note(o).get_slice("\n", 1), " ", steps, " до места %.1f" % near)
			if i > 60:
				# Груз на палубе или в трюме, а матросы стоят: кто чем занят.
				print("      матросы: ", (G.folk.harbor._men.get(t.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q)).map(func(q: Person) -> String:
					var b: Variant = q.brain
					var j: Variant = b.get("_stow") if b else null
					return "%s %s" % [b.get("role") if b else "?", "шаг %d путь %d %s у %s" % [j._step, j._way.size(), j._lot.at if j._lot else "-", str(j.at)] if j else "без дела"]), " ноши ", o.lots.map(func(l: Dictionary) -> String: return "%s%s%s" % [l.at, " занята" if int(l.get("busy", 0)) != 0 else "", " в петле" if l.has("sling") else ""]), " нога ", t.leg)
		if i == 24 and not D.tenders.is_empty():
			Engine.time_scale = 1.0
			await Y._look(T, D.tenders[0].global_position + Vector3(0, 0.8, 0), Vector3(5, 3, 5), "do_tender")
			await T.put(f * Vector3(0, 1.5, 4.0))
			Engine.time_scale = 4.0
		w.stock_day = G.sky.day()
		if o.over and D.tenders.is_empty():
			break
	Engine.time_scale = 1.0
	D._next.erase(w.id)
	print("      ", steps)
	T.ok(steps.has("unload") and near < 2.0, "шлюпка дошла до берега и разгружается")
	T.ok(steps.has("home") and (steps.has("raise") or steps.has("park")), "вернулась и убрана: своя на борт, деревенская к причалу")
	# Везёт тот, у кого нашлись гребцы: своя шлюпка брига или лодка порта. Главное - люди в лодке, а не часы.
	T.ok(steps.has("row") and steps.has("load"), "груз везут лодкой: деревенской %s, судовой %s" % [steps.has("лодка с берега"), steps.has("lower")])
	T.ok(ghost == 0, "выложенное на берег в лодке не числится: %d" % ghost)
	if not o.over:
		print("      осталось: ", o.left().map(func(l: Dictionary) -> String: return "%s %s %s занят %s" % [l.id, l.at, "на судно" if l["in"] else "на берег", l.get("busy", 0)]), " работают ", Freight.working(), " на берегу людей ", o.land, " лодки ", o.ferries.map(func(f: Variant) -> String: return "%s ждёт %.0f, ноши %d" % [f._step, f._wait, f.hold.size()] if is_instance_valid(f) else "-"))
	D._stay(t, s, w, 0.0)
	T.ok(o.over and t.laden, "судно на рейде разгрузили и снабдили")
	T.ok(int(w.stock.get("plank", 0)) >= stock, "товар с судна на складе: досок %d -> %d" % [stock, int(w.stock.get("plank", 0))])
	await _shore_boat(w, t, s)


## Жители свободны - груз с рейда возят они, на своих лодках, а шлюпка судна остаётся на борту.
func _shore_boat(w: Dictionary, t: Dictionary, s: Vehicle) -> void:
	var D := G.folk.dockside
	var F := G.folk.freight
	for i in 60:
		if D.tenders.is_empty():
			break
		await T.sec(1.0)
	G.sky.time = floorf(G.sky.time) + 1.38
	await T.sec(1.0)
	var rest := func() -> void:
		for q: Person in G.folk.people:
			if is_instance_valid(q) and q.village == w and q.brain == null and not q.kid:
				q._drop_steps()
				if q.state == "sleep":
					q._get_up()
				q.state = "idle"
	rest.call()
	var free := Freight.idlers(w).size()
	t.to = w.id  # разгрузился и уже выбрал следующий порт: возвращаем в этот, иначе лодок ждали бы там
	t.leg = "stay"
	t.t = 0.9
	t.load = {"plank": 14}
	G.folk.harbor._cargo(s, t.load)
	var o := D._goods(t, s)
	var kinds := []
	# Пока лодку не вывели, люди и правда свободны: без присмотра они за полсекунды расходятся по своим делам.
	var till := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < till:
		await T.get_tree().process_frame
		rest.call()
		kinds = o.ferries.filter(func(f: Variant) -> bool: return is_instance_valid(f)).map(func(f: Ferry) -> String: return f.craft.kind)
		if not kinds.is_empty():
			break
	if kinds.is_empty() or not kinds[0] in ["idle", "own"]:
		var c: Variant = D.craft.get(w.id)
		print("      лодки: ", F.crafts(o).map(func(q: Dictionary) -> String: return "%s в %.0f м" % [q.kind, G.flat(q.at).distance_to(G.flat(o.pile.origin))]), ", всего ", c._idle.size() if c else -1, ", увели ", c._out.size() if c else -1, ", настоящие ", c._real.size() if c else -1, ", возят ", c.lent.size() if c else -1)
		print("      деревня на виду ", G.folk._live.has(w.id), ", гребцов не нашлось ", o.short, ", свободны сейчас ", Freight.idlers(w).size(), ", заказов ", F.orders.size(), ", люди: ", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).village == w and not (q as Person).kid).map(func(q: Person) -> String: return "%s %s %d %s" % [q.state, "дело" if q.brain else "-", q._steps.size(), "говорит" if q._talk > 0.0 else "злится" if q._angry > 0.0 else "боится" if q._scare > 0.0 else ""]))
	T.ok(free >= 3 and not kinds.is_empty() and kinds[0] in ["idle", "own"], "жители свободны (%d) - лодку выводят они: %s, свободных лодок порта %d" % [free, kinds, F.crafts(o).filter(func(c: Dictionary) -> bool: return c.kind != "ship").size()])
	F.cancel(o)


func _small(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	G.sky.time = floorf(G.sky.time) + 1.36
	await T.put(f * Vector3(0, 1.5, 250.0))
	await T.sec(4.0)
	await T.put(f * Vector3(2, 1.5, 3.0))
	await T.sec(10.0)
	T.ok(D.craft.has(w.id), "лодки есть")
	if not D.craft.has(w.id):
		return
	var c: Dockside.Craft = D.craft[w.id]
	await T.till(func() -> bool: return c.boats.size() >= 2, 60.0)  # места считает рабочий поток, без экрана он небыстр
	print("    мест для лодок ", Dockside.moorings(w, []).size(), " рабочих ", c.boats.size(), " пустых ", c._idle.size())
	T.ok(c.boats.size() >= 2 and c._idle.size() >= 3, "рабочих лодок %d, пустых %d" % [c.boats.size(), c._idle.size()])
	var food := Larder.food(w)
	w.food = 5.0
	food = 5.0
	Engine.time_scale = 4.0
	var seen := {}
	for i in 110:
		await T.sec(2.0)
		w.food = maxf(5.0, float(w.food))
		for o in c.boats:
			seen[o.step] = int(seen.get(o.step, 0)) + 1
		if i % 20 == 0:
			for o in c.boats:
				print("      лодка ", o.no, " ", o.step, " людей ", o.men.size(), " экипаж ", o.crewed, " t %.0f" % o._t, " точек ", o._way.size(), " от места %.0f" % o.global_position.distance_to(o.place()), " до игрока %.0f" % o.global_position.distance_to(G.player.global_position))
		if i in [14, 40]:
			Engine.time_scale = 1.0
			var o: Skiff = c.boats[0]
			for q in c.boats:
				if q.step == "work" or o.step != "work" and q.step == "out":
					o = q
			await Y._look(T, o.global_position + Vector3(0, 0.7, 0), Vector3(4.5, 2.2, 4.5), "do_boat%d" % i)
			await Y._look(T, f * Vector3(0, 1, -6), f.basis * Vector3(9, 5, 12), "do_boats%d" % i)
			await T.put(f * Vector3(2, 1.5, 3.0))
			Engine.time_scale = 4.0
	Engine.time_scale = 1.0
	print("    ", seen)
	T.ok(seen.has("work"), "ловят рыбу")
	T.ok(seen.has("unload"), "привезли улов, еда %.1f -> %.1f" % [food, Larder.food(w)])
	# Лодку могли увести, взять под груз, или на её место встало судно: берём ту, что стоит.
	var no := 0
	for i in c._idle.size():
		if not c._out.has(i) and not c.lent.has(i) and Dockside.hull_at(c._idle[i][0], 0.35) == null:
			no = i
			break
	var at: Vector3 = c._idle[no][0]
	# Настоящей лодка становится под боком: стоянка бывает дальше от стенки, туда подплывают.
	await T.put(at.move_toward(Dockside.bank(w, at), 6.0) * Vector3(1, 0, 1) + Vector3(0, maxf(at.y, Dockside.bank(w, at).y if at.distance_to(Dockside.bank(w, at)) < 6.0 else at.y) + 0.6, 0))
	for i in 60:
		await T.sec(0.5)
		_rush()
		if c._real.get(no) != null:
			break
	if c._real.get(no) == null:
		var by := Dockside.hull_at(at, 0.35)
		print("      лодка ", at, " игрок в ", G.flat(at).distance_to(G.flat(G.player.global_position)), " м, увели ", c._out, " ждут ", c._real, " на стапеле ", D._laying.size(), " на её месте ", by, " ", by.folk if by else "", " везут груз ", c.lent, " мест ", c._idle.size(), " та ли ватага ", D.craft.get(w.id) == c, " до места ", c.d, " черёд ", c._was == c._key(), " ", c._plan.size(), " сетка ", c._mm != null)
	T.ok(c._real.get(no) != null, "пустая лодка вблизи настоящая")
	if c._real.get(no) != null:
		var s: Vehicle = c._real[no]
		await T.sec(4.0)
		print("    лодка на воде ", s._afloat, " сдвиг %.2f" % s.global_position.distance_to(c._pose(no).origin), " наклон %.2f" % s.global_basis.y.y)
		T.ok(s._afloat and s.global_basis.y.y > 0.9 and s.global_position.distance_to(c._pose(no).origin) < 1.0, "стоит на воде ровно")
		await Y._look(T, at + Vector3(0, 0.4, 0), (Dockside.bank(w, at) - at) * Vector3(1, 0, 1) + Vector3(1.5, 3.0, 1.5), "do_real")
	await T.put(f * Vector3(0, 1.5, 60.0))
	await T.sec(4.0)
	T.ok(not c._real.has(no), "отошёл - снова дешёвая")
	var u := Time.get_ticks_usec()
	for i in 200:
		c.tick()
	print("    лодки: tick мкс ", (Time.get_ticks_usec() - u) / 200.0)


## Развалины: капитан пришёл в порт, а там никого.
func _ruins(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	if D.ships_at(w.id).is_empty():
		await T.put(f * Vector3(0, 1.5, 445.0))
		_coming = w
		for i in 200:
			await T.sec(0.5)
			_rush()
			if D.ships_at(w.id).any(func(q: Dictionary) -> bool: return q.leg == "stay") and D._laying.is_empty():
				break
	await T.put(f * Vector3(0, 1.5, 4.0))
	await T.sec(4.0)
	var t: Dictionary = {}
	for q: Dictionary in D.ships_at(w.id):
		if q.leg == "stay":
			t = q
	T.ok(not t.is_empty(), "есть судно: %s" % [D.ships_at(w.id).map(func(q: Dictionary) -> String: return str(q.leg))])
	if t.is_empty():
		return
	w.dead = true
	w.pop = 0
	w.razed = true
	var n0: int = G.build.parts.size()
	D._arrive(t, t.ship)
	T.ok(t.leg == "spoil" and D.news.has(w.id), "капитан увидел развалины, лагерь %s" % t.get("camp", "-"))
	Engine.time_scale = 3.0
	for i in 150:
		await T.sec(2.0)
		if int(t.got) >= 3:
			break
		if i % 15 == 0:
			print("      принесли ", t.got, ", шлюпки ", D.tenders.filter(func(q: Variant) -> bool: return is_instance_valid(q)).map(func(q: Tender) -> String: return "%s %.0f с %s" % [q._step, q._t, q.men.filter(func(h: Variant) -> bool: return is_instance_valid(h)).map(func(h: Person) -> String: return "%s%s %s" % [h.brain.get_script().get_global_name() if h.brain and not h.brain is Dockside.Wrecker else "разбирает", " лезет" if h.boarding else "", h.state])]))
	Engine.time_scale = 1.0
	for q: Variant in D._parties.get(t.id, []):
		if is_instance_valid(q):
			print("      ", q.pname, " ", q.brain.get_script().get_global_name() if q.brain and not q.brain is Dockside.Wrecker else "разбирает", " ", q.state, " ", q.global_position, " несёт ", q.brain.get("_have"), " деталь ", q.brain.get("_piece"), " час %.1f" % G.sky.hour())
	T.ok(int(t.got) >= 1, "разобрали: %d, деталей %d -> %d" % [int(t.got), n0, G.build.parts.size()])
	await Y._look(T, G.vec(t.fire), Vector3(8, 5, 8), "do_ruins")
	t.t = 0.0
	Engine.time_scale = 4.0
	for i in 130:
		await T.sec(2.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		if t.leg != "spoil":
			break
	Engine.time_scale = 1.0
	if t.leg == "spoil":
		print("      час %.1f, хватит %s, шлюпок %d" % [G.sky.hour(), t.over, D.tenders.size()])
		for q: Variant in D._parties.get(t.id, []):
			if is_instance_valid(q):
				print("        ", (q as Person).role, " ", (q as Person).state, " дела ", (q as Person).brain, " ", ((q as Person).brain as Object).get("off") if (q as Person).brain else null, " до судна %.0f, до игрока %.0f" % [(q as Person).global_position.distance_to((t.ship as Vehicle).global_position), (q as Person).global_position.distance_to(G.player.global_position)])
	T.ok(t.leg != "spoil" and (t.load as Dictionary).has("log"), "лагерь сняли, груз %s, нога %s" % [t.load, t.leg])


func _saved(w: Dictionary) -> void:
	var D := G.folk.dockside
	await T.put(G.arr_xf(w.port.xf) * Vector3(0, 1.5, 4.0))  # прошлая буква могла увести игрока за край видимости, а там суда живут записью
	var n: int = D.ships_at(w.id).size()
	var d := D.save()
	var raw := var_to_bytes(d)
	T.ok((d.trips as Array).size() >= mini(n, 1), "записано судов %d, байт %d" % [(d.trips as Array).size(), raw.size()])
	# Запись прежней версии: рейсы с голыми именами чертежей. Суда остаются прежними, рядом живут и новые.
	for t: Dictionary in G.folk.harbor.trips.filter(func(t: Dictionary) -> bool: return t.get("tramp", false)):
		G.folk.harbor.trips.erase(t)
		if is_instance_valid(t.ship):
			(t.ship as Vehicle).lost = true
			(t.ship as Vehicle).queue_free()
	D.far.clear()
	# Новых пока не ждём, а начатое пусть достроят: иначе своё судно порта встанет вперемешку с нашими.
	var hush := func() -> void:
		for id: String in G.folk.villages:
			D._next[id] = 1e9
		D._calm = G.sky.time
	for i in 120:
		hush.call()
		_rush()
		await T.sec(0.25)
		if i > 3 and D._laying.is_empty() and D._seek.is_empty() and D._pass.is_empty():
			break
	T.ok(D._laying.is_empty(), "на стапеле пусто")
	for t: Dictionary in G.folk.harbor.trips.filter(func(t: Dictionary) -> bool: return t.get("tramp", false) and is_instance_valid(t.ship)):
		D._away(t, t.ship)
	D.far.clear()
	await T.sec(1.0)
	await _once(w)
	hush.call()
	var list := []
	var made := []
	for plan: String in ["brig", "ketch", "k/galliot"]:
		var c := Traders.of(plan)
		var spot := D.place(w, c.l, c.wide, c.deep)
		if spot.is_empty():
			print("      нет места: ", plan)
			continue
		var s := Traders.spawn(plan, Dockside._pose(spot, plan))
		Dockside.still(s)
		var t := D._trip(D._owner(w), w, s, plan, spot)
		t.load = {"salt": 7}
		list.append([plan, s._len, 0, s.global_position, int(t.id)])
		made.append(s)
	# Сходни и концы на берег судно подаёт не в первый миг: считаем, когда всё подано, иначе после загрузки их было бы «больше».
	await T.sec(3.0)
	for i in list.size():
		list[i][2] = _kinds(made[i]).values().reduce(func(a: int, b: int) -> int: return a + b, 0)
		list[i].append(_kinds(made[i]))
	var away := D._trip(D._owner(w), w, null, "galleon", {"slot": "", "sea": true, "at": G.arr(w.p + Vector3(2000, 0, 0)), "yaw": 0.0}, w.p + Vector3(2000, 0, 0))
	G.folk.harbor.trips.erase(away)
	D.far.append(away)
	var old: Dictionary = bytes_to_var(var_to_bytes(D.save()))
	for t: Dictionary in G.folk.harbor.trips.filter(func(t: Dictionary) -> bool: return t.get("tramp", false)):
		G.folk.harbor.trips.erase(t)
		(t.ship as Vehicle).lost = true
		(t.ship as Vehicle).queue_free()
	await T.sec(1.0)
	D.restore(old)
	D.reunite()
	await T.sec(2.0)
	for q: Array in list:
		# Своё судно узнаём по рейсу: такое же другое в порт прийти вправе.
		var got: Array = G.folk.harbor.trips.filter(func(t: Dictionary) -> bool: return t.get("tramp", false) and int(t.id) == int(q[4]))
		var here := _at(q[3], 4.0)
		if got.size() != 1 or not is_instance_valid(got[0].ship) or here != 1:
			T.ok(false, "%s после загрузки: рейсов с этим номером %d, корпусов на его месте %d, рейсы %s" % [q[0], got.size(), here, G.folk.harbor.trips.map(func(t: Dictionary) -> Array: return [t.id, t.get("plan", ""), t.leg, (t.ship as Vehicle).global_position if is_instance_valid(t.ship) else null])])
			continue
		var now := _kinds(got[0].ship)
		for k: String in now.merged(q[5]):
			if int(now.get(k, 0)) != int((q[5] as Dictionary).get(k, 0)):
				print("      %s: «%s» было %d, стало %d" % [q[0], k, int((q[5] as Dictionary).get(k, 0)), int(now.get(k, 0))])
		print("      %s: длина %.2f было %.2f, деталей %d было %d, сдвиг %.2f м, соль %s" % [q[0], (got[0].ship as Vehicle)._len, float(q[1]), (got[0].ship as Vehicle).parts.size(), int(q[2]), (got[0].ship as Vehicle).global_position.distance_to(q[3]), got[0].load.get("salt", 0)])
		T.ok(got.size() == 1 and absf((got[0].ship as Vehicle)._len - float(q[1])) < 0.1 and now.values().reduce(func(a: int, b: int) -> int: return a + b, 0) == int(q[2]) and (got[0].ship as Vehicle).global_position.distance_to(q[3]) < 1.5 and int(got[0].load.get("salt", 0)) == 7, "%s после загрузки тот же: длина %.1f, деталей %d" % [q[0], q[1], q[2]])
	T.ok(D.far.any(func(t: Dictionary) -> bool: return t.plan == "galleon"), "галеон прежней записи за горизонтом остался галеоном")


## Сколько корпусов стоит на этом месте. Шлюпки у борта не в счёт.
func _at(p: Vector3, r: float) -> int:
	return G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and not (n as Vehicle).lost and (n as Vehicle)._len > 10.0 and G.flat((n as Vehicle).global_position).distance_to(G.flat(p)) < r).size()


## Сколько раз судно попадёт в запись, если записать сейчас: деталями, строкой рейса и записью за краем. Должно быть ровно один.
func _written(p: Vector3, id: int) -> Array:
	var d := G.folk.dockside.save()
	var near := func(a: Array) -> bool: return G.flat(G.arr_xf(a).origin).distance_to(G.flat(p)) < 4.0
	return [G.game.hulls().filter(func(s: Vehicle) -> bool: return near.call(G.xf_arr(s.global_transform))).size(), (d.trips as Array).filter(func(t: Dictionary) -> bool: return int(t.id) == id).size(), (d.far as Array).filter(func(t: Dictionary) -> bool: return int(t.id) == id).size()]


## Отход и подход: корпус с бушпритом, рулём и гиком не заходит в пирс, набережную и чужие суда ни на одном шаге. Все виды судов - счётом,
## по обводу из настоящих деталей, двое - вживую, как их ведёт игра.
func _clear(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	for t: Dictionary in D.ships_at(w.id):
		G.folk.harbor.trips.erase(t)
		(t.ship as Vehicle).lost = true
		(t.ship as Vehicle).queue_free()
	D.far.clear()
	D._next[w.id] = G.sky.time + 9.0
	await T.put(f * Vector3(0, 1.5, 4.0))
	await T.sec(3.0)
	# Гавань чистая: ни одной скалы там, где ходят суда. Убирают их, когда игрок не смотрит, - отворачивается и ждёт.
	var rocks := func() -> int:
		var n := 0
		var seen := {}
		for q: Dictionary in w.port.berths:
			for e: Dictionary in G.flora.standing(G.vec(q.at), Dockside.BASIN, seen):
				n += int(Dockside.in_way(w.port, e.it))
		return n
	G.player.yaw = f.basis.get_euler().y + PI
	print("      скал в гавани: ", rocks.call())
	await T.till(func() -> bool: return w.port.get("swept", false), 60.0)
	T.ok(rocks.call() == 0, "скал в гавани не осталось: %d" % rocks.call())
	# И вход открыт: коса порта не запирает дорогу ни к одному его причалу. Меряют тем же, чем ходят суда.
	await T.till(func() -> bool: return w.port.get("mouth", false), 180.0)
	T.ok(w.port.get("mouth", false), "вход в гавань проверен, разобрать осталось %d" % (w.port.get("pry", []) as Array).size())
	var ask := {"got": null}
	var banks: Array = Dockside._built(w) + Mouth.others(w)
	var spit := Dockside._mole(w)
	var plan: Dictionary = (w.port as Dictionary).duplicate(true)
	G.ask(ask, "got", func() -> Array:
		var got := Mouth.spots(plan, banks)
		return [(got[0] as Array).size(), Mouth.shut(got[0], got[1], banks, spit).map(func(q: Array) -> String: return "%s %s" % [q[1].slot, q[0]]) if not (got[0] as Array).is_empty() else []])
	await T.till(func() -> bool: return ask.got != null, 120.0)
	T.ok(ask.got != null and int(ask.got[0]) > 0 and (ask.got[1] as Array).is_empty(), "коса не запирает ни одного причала: %s, камней косы %d" % [ask.got, spit.size()])
	var walls := _walls(w)
	print("      деталей порта у воды: ", walls.size())
	T.ok(walls.size() > 60, "пирсы и набережная на месте")
	var ran := 0
	var bad := []
	var shut := []
	for k: String in ["sloop", "ketch", "brig"] + Kinds.LIST.keys().filter(func(id: String) -> bool: return Kinds.size(id).x > 6.5).map(func(id: String) -> String: return Traders.MARK + id):
		var c := Traders.of(k)
		var hull := _outline(k)
		for only: String in ["b", "r"]:
			var spot := D.place(w, c.l, c.wide, c.deep, only)
			if spot.is_empty():
				continue
			var s := _dummy(k, spot)
			# Рядом у стенки стоит ещё одно судно.
			var near := D.place(w, Traders.of("k/caravel").l, Traders.of("k/caravel").wide, Traders.of("k/caravel").deep, "b")
			var mate := _dummy("k/caravel", near) if not near.is_empty() else null
			var all := walls.duplicate()
			if mate:
				for q: Array in Warp.rects(_outline("k/caravel"), mate.global_position, mate.global_rotation.y):
					all.append(q)
			var out: Array = Dockside._way_out(G.vec(spot.gate), Dockside._built(w))
			var t := {"id": 1, "plan": k, "leg": "wait", "to": w.id, "from": w.id, "spot": spot, "need": c.deep, "line": Traders.line(k), "v": 0.0, "way": [], "skip": [], "tries": 0}
			var q := {"way": null, "t": t}
			var sea := {"at": G.arr(out[1]), "gate": G.arr(out[1]), "yaw": 0.0, "sea": true}
			D._survey(q, k, {"at": spot.at, "yaw": spot.yaw, "gate": spot.gate}, sea, s)
			while q.way == null:
				await T.sec(0.05)
			if (q.way as Array).is_empty() or float(out[0]) < float(c.deep):
				if float(out[0]) >= float(c.deep):
					shut.append("%s %s" % [k, spot.slot])
					if shut.size() < 3:
						_bars(k, s, {"at": spot.at, "yaw": spot.yaw, "gate": spot.gate}, sea, float(c.deep))
			else:
				var line: Array = (q.way as Array).map(func(p: Vector3) -> Array: return G.arr(p))
				t.way = line.duplicate(true)
				t.cast = G.arr(q.ends[0][-1])
				t.path = D._off_wall(t, s, q.ends[0])
				t.k = 0.0
				t.leg = "out" if (t.path as Array).is_empty() else "cast"
				var hit := await _sail(t, s, hull, all, G.vec(spot.at), false)
				line.reverse()
				var a := G.vec(line.pop_front())
				var b := G.vec(line[0])
				while a.distance_to(G.vec(spot.at)) > 170.0 and line.size() > 1:
					a = G.vec(line.pop_front())
					b = G.vec(line[0])
				s.global_transform = Transform3D(Basis(Vector3.UP, atan2(a.x - b.x, a.z - b.z)), a)
				t.way = line
				t.leg = "out"
				t.v = 2.0
				t.erase("path")
				var back := await _sail(t, s, hull, all, G.vec(spot.at), true)
				ran += 1
				if hit[0] + back[0] > 0 or not hit[1] or not back[1]:
					if not back[1]:
						_bars(k, s, {"at": G.arr(s.global_position), "yaw": s.global_rotation.y, "gate": G.arr(s.global_position)}, {"at": spot.at, "yaw": spot.yaw, "gate": spot.gate}, float(c.deep))
						print("      встало у ", s.global_position.round(), ", место ", spot.at, ", рейс ", t.leg, " отказов ", t.get("shut", 0), " руль ", t.get("helm", []))
					bad.append("%s %s: на отходе %d%s, на подходе %d%s" % [k, spot.slot, hit[0], "" if hit[1] else " не ушло", back[0], "" if back[1] else " не подошло"])
			s.free()
			if mate:
				mate.free()
	print("      проходов ", ran, ", пути нет: ", shut)
	# Кто стоит вокруг: запрёт протоку - не выйдет никто.
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o._len > 6.0 and o.global_position.distance_to(f.origin) < 460.0:
			print("      стоит длиной %.0f у %s, чьё «%s», якорь %s, рейс %s" % [o._len, o.global_position.round(), o.folk, o.moored, Dockside._trip_of(o).get("leg", "-")])
	T.ok(ran > 5 and bad.is_empty(), "отход и подход, заходов корпуса в причал и чужие суда: %d из %d %s" % [bad.size(), ran, bad.slice(0, 8)])
	# Вживую - малое и самое большое из тех, кому отсюда хватает воды.
	var live := ["ketch"]
	for k: String in ["k/felucca", "k/caravel", "k/carrack"]:
		var c := Traders.of(k)
		var spot := D.place(w, c.l, c.wide, c.deep, "b")
		if not spot.is_empty() and float(Dockside._way_out(G.vec(spot.gate), Dockside._built(w))[0]) >= float(c.deep):
			live = ["ketch", k]
	for k: String in live:
		await _live(w, k, walls)


## Кто запер дорогу: ищут её заново, убирая преграды по одному роду, и говорят, без чего она нашлась.
func _bars(k: String, s: Vehicle, a: Dictionary, b: Dictionary, need: float) -> void:
	var o := Warp.by_hull(s, k)
	var at: Array = [G.vec(a.at), G.vec(b.at)]
	var w := G.folk.dockside._about(at, s)
	var got := []
	for q: Array in [["всё", w[0], w[1]], ["без судов", w[2], w[1]], ["без мола", w[3], w[1]], ["без лодок и стрел", w[0], []], ["пустая вода", [], []]]:
		got.append("%s: %s" % [q[0], "есть" if not Dockside._route(o, a, b, need, q[1], q[2], []).is_empty() else "НЕТ"])
	got.append("вода %.1f на половине хода: %s" % [need * 0.7, "есть" if not Dockside._route(o, a, b, need * 0.7, w[0], w[1], []).is_empty() else "НЕТ"])
	print("      дорога ", k, " от ", at[0].round(), " к ", at[1].round(), ": ", ", ".join(got))
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and v != s and v._len > 3.0 and v.global_position.distance_to(at[0]) < 120.0:
			print("        рядом %s длиной %.0f, до него %.0f м" % [v.global_position.round(), v._len, v.global_position.distance_to(at[0])])


## Прямоугольники деталей порта, о которые может задеть корпус: от воды и на рост человека над настилом.
func _walls(w: Dictionary) -> Array:
	var out := []
	var y := float(w.port.y)
	for e: Array in Dockside._quays(w.port):
		var f: Transform3D = e[0]
		for id in G.build.structure.near(f.origin - f.basis.z * 20.0, 60.0 + float(e[1]) * 0.5):
			var p: Build.Piece = G.build.parts.get(id)
			if p == null or p.v != null or p.folk <= 0 or not p.item in ["plank", "log", "beam", "ashlar", "block", "barrel", "crate", "chest"]:
				continue
			var up := Vector3(absf(p.xf.basis.x.y) * p.size.x, absf(p.xf.basis.y.y) * p.size.y, absf(p.xf.basis.z.y) * p.size.z)
			var h := (up.x + up.y + up.z) * 0.5
			if p.xf.origin.y + h < y - 0.3 or p.xf.origin.y - h > y + 3.0:
				continue
			# Наклонная и стоячая деталь - малым квадратом: у неё нет курса.
			out.append(Dockside._box(p.xf.origin, p.xf.basis.get_euler().y, p.size.z, p.size.x) if p.xf.basis.y.normalized().y > 0.95 else Dockside._box(p.xf.origin, 0.0, 0.4, 0.4))
	return out


var _lines := {}

## Обвод судна по его деталям, метр за метром: [от, до, полуширина]. Реи, ванты и шлюпка на балках выше настила не в счёт.
func _outline(k: String) -> Array:
	if _lines.has(k):
		return _lines[k]
	var v := Vehicle.new()
	Traders._fit(v, k, 3)
	var got := {}
	for p in v.parts:
		if Rig.soft(p) or p.item in ["line", "yard", "lamp_deck"] or p.data.get("form", "") in ["flag", "cap"] or p.item == "mast" and absf(p.xf.basis.z.normalized().y) < 0.2 and absf(p.xf.basis.x.normalized().y) < 0.2:
			continue
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for i in 8:
			var q := p.xf * (p.size * 0.5 * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1))
			lo = lo.min(q)
			hi = hi.max(q)
		if lo.y + Traders.line(k) > 3.0:
			continue
		for i in range(floori(lo.z), floori(hi.z) + 1):
			got[i] = maxf(float(got.get(i, 0.0)), maxf(absf(lo.x), absf(hi.x)))
	v.free()
	var out := []
	for i: int in got:
		out.append([-float(i) - 1.0, -float(i), got[i]])
	_lines[k] = out
	return out


## Судно без деталей: ходит как настоящее, а стоит дёшево.
func _dummy(k: String, spot: Dictionary) -> Vehicle:
	var c := Traders.of(k)
	var v := Vehicle.new()
	v.freeze = true
	v._len = float(c.l) * 1.18
	v._wide = float(c.wide)
	v._lo = Vector3(-float(c.wide) * 0.5, 0, -float(c.l) * 0.62)
	v._hi = Vector3(float(c.wide) * 0.5, 4, float(c.l) * 0.55)
	v._load_dirty = false
	v.moored = true
	v.set_meta("stance", [0.0, 0.0, 0.0])
	v.set_meta("stance_kg", v.mass)
	v.process_mode = Node.PROCESS_MODE_DISABLED
	G.game.vehicles.add_child(v)
	v.global_transform = Dockside._pose(spot, k)
	return v


## Провести судно счётом. Отдаёт [сколько шагов корпус в чужом, дошло ли].
func _sail(t: Dictionary, s: Vehicle, hull: Array, walls: Array, home: Vector3, dock: bool) -> Array:
	var D := G.folk.dockside
	var hit := 0
	for i in 4000:
		if t.leg == "out":
			if D._leads.has(1):
				await T.sec(0.02)  # новый путь считает рабочий поток
			if not D.glide(t, s, 0.2):
				if not dock:
					return [hit, true]
				D._moor(t)
			if not dock and s.global_position.distance_to(home) > 200.0:
				return [hit, true]
		elif dock and t.leg == "dock" and t.has("path") and (t.path as Array).size() < 2:  # cast посреди пути - разворот на новую дорогу, а не конец
			return [hit, G.flat(s.global_position).distance_to(G.flat(home)) < 1.0]
		else:
			D._slide(t, s, 0.2)
			if t.leg == "dock" and not t.has("path"):
				t.erase("again")
				await T.sec(0.05)
		hit += 1 if Warp.hits(hull, s.global_position, s.global_rotation.y, walls) else 0
	return [hit, false]


## То же самое судно в игре: рейс ведёт она сама, а мы смотрим каждый шаг физики.
func _live(w: Dictionary, k: String, walls: Array) -> void:
	var D := G.folk.dockside
	var c := Traders.of(k)
	var spot := D.place(w, c.l, c.wide, c.deep, "b")
	if spot.is_empty():
		print("      ", k, ": у стенки места нет")
		return
	var s := Traders.spawn(k, Dockside._pose(spot, k))
	Dockside.still(s)
	var t := D._trip(D._owner(w), w, s, k, spot)
	t.load = {"salt": 4}
	var hull := _outline(k)
	var home := G.vec(spot.at)
	var where := {}  # где задело: метр за метром
	G.sky.time = floorf(G.sky.time) + 0.4
	D._off(t)
	Engine.time_scale = 3.0
	var hit := 0
	var shots := 0
	var way := []
	var slow := false
	for i in 60 * 400:
		await T.get_tree().physics_frame
		if not is_instance_valid(s) or not t in G.folk.harbor.trips:
			break
		if not slow and t.leg == "cast" and t.has("path"):
			# Кадр длиной в три секунды - не прыжок часов.
			slow = true
			D.sail(t, s, G.folk.villages[t.from], 3.0 / Sky3D.DAY, 3.0, not t.get("dolls", false))
			T.ok(not t.has("whisk"), "%s: от долгого кадра судно не перескакивает на чистую воду" % k)
		if Warp.hits(hull, s.global_position, s.global_rotation.y, walls):
			hit += 1
			where["%s %s" % [t.leg, s.global_position.round()]] = true
		if t.leg == "out" and way.is_empty():
			way = (t.way as Array).duplicate(true)
		var d := s.global_position.distance_to(home)
		if shots < 3 and d > [2.5, 14.0, 34.0][shots]:
			shots += 1
			Engine.time_scale = 1.0
			await Y._look(T, home + Vector3(0, 2, 0), f_side(w) * 34.0 + Vector3(0, 17, 0), "do_cast_%s_%d" % [k.replace("/", "_"), shots])
			Engine.time_scale = 3.0
		if d > 110.0:
			break
	var gone := is_instance_valid(s) and s.global_position.distance_to(home) > 100.0
	if hit > 0:
		print("      задело: ", where.keys().slice(0, 12), " попыток уйти ", t.tries)
	T.ok(gone and hit == 0, "%s: игра увела судно от стенки, шагов корпуса в причале %d%s" % [k, hit, "" if gone else ", не ушло: нога %s" % t.leg])
	if gone:
		# И обратно тем же фарватером.
		t.to = w.id
		t.spot = spot
		t.slot = spot.slot
		t.erase("path")
		way.reverse()
		var here := s.global_position
		while way.size() > 1 and G.vec(way[0]).distance_to(home) > here.distance_to(home):
			way.pop_front()
		t.way = way
		t.leg = "out"
		hit = 0
		for i in 60 * 400:
			await T.get_tree().physics_frame
			hit += 1 if Warp.hits(hull, s.global_position, s.global_rotation.y, walls) else 0
			if not t.leg in ["out", "dock", "cast"]:  # cast посреди пути - разворот на месте по новой дороге, а не конец рейса
				break
		if t.leg != "stay":
			_bars(k, s, {"at": G.arr(s.global_position), "yaw": s.global_rotation.y, "gate": G.arr(s.global_position)}, {"at": spot.at, "yaw": spot.yaw, "gate": spot.gate}, float(c.deep))
		T.ok(t.leg == "stay" and G.flat(s.global_position).distance_to(G.flat(home)) < 1.0 and hit == 0, "%s: игра подвела судно к стенке, шагов корпуса в причале %d, до места %.1f, нога %s" % [k, hit, G.flat(s.global_position).distance_to(G.flat(home)), t.leg])  # в плане: место записано по воде, а судно сидит в ней на свою осадку
	Engine.time_scale = 1.0
	G.folk.harbor.trips.erase(t)
	G.folk.harbor._crew_off(t)
	s.lost = true
	s.queue_free()
	await T.sec(1.0)


func f_side(w: Dictionary) -> Vector3:
	var b := G.arr_xf(w.port.xf).basis
	return (b.x * 0.8 - b.z).normalized()


## Запись ложится в самый неудобный миг: судно только что взяли в руки, рейс снят, судно строит рабочий поток, на стапеле меняют корпус.
func _once(w: Dictionary) -> void:
	var D := G.folk.dockside
	var H := G.folk.harbor
	var c := Traders.of("ketch")
	var spot := D.place(w, c.l, c.wide, c.deep)
	if spot.is_empty():
		T.ok(false, "нет места судну для проверки записи")
		return
	var s := Traders.spawn("ketch", Dockside._pose(spot, "ketch"))
	Dockside.still(s)
	var t := D._trip(D._owner(w), w, s, "ketch", spot)
	t.load = {"salt": 7}
	var id := int(t.id)
	var p := s.global_position
	T.ok(_written(p, id) == [0, 1, 0], "судно на стоянке: %s (деталями, рейсом, за краем)" % str(_written(p, id)))
	# Лодка игрока на палубе его судна, а в списке судов раньше стоит торговое.
	var sea := p + Vector3(0, 6.0, 0) + s.global_basis.x * 40.0
	var mine := Traders.spawn("ketch", Transform3D(Basis.IDENTITY, sea))
	mine.freeze = true
	var boat := Dinghy.launch(Dinghy.fresh("boat"), Transform3D(Basis.IDENTITY, sea + Vector3(0, 2.0, 0)))
	boat.stow(mine, true)
	var rows: Array = G.game.save().vehicles
	var on: Array = boat.save().on
	T.ok(int(on[0]) >= 0 and int(on[0]) < rows.size() and G.arr_xf(rows[int(on[0])].xf).origin.distance_to(mine.global_position) < 0.5 and int(on[0]) != mine.get_index(), "лодка записана за своим судном: номер %d, в мире %d, судов в записи %d" % [int(on[0]), mine.get_index(), rows.size()])
	# Номер из прежней записи указывает на чужое судно: своё находится по месту.
	T.ok(G.game.host_of(s.get_index(), G.arr_xf(on[1]).origin, boat.global_position, boat) == mine, "чужой номер в прежней записи: лодка всё равно на своём судне")
	for v: Vehicle in [boat, mine]:
		v.lost = true
		v.queue_free()
	# Судно взяли в руки, а рейс ещё не сняли.
	D.wake(s)
	s.freeze = true
	T.ok(_written(p, id) == [1, 0, 0], "взяли в руки, рейс ещё не снят: %s" % str(_written(p, id)))
	# Рейс снят, а метки на судне остались.
	Dockside.still(s)
	H.trips.erase(t)
	T.ok(_written(p, id) == [1, 0, 0], "рейса уже нет: %s" % str(_written(p, id)))
	# То же судно деревня отправила бродить сама: чертежа у рейса нет, судно пишется деталями, а рейс его находит.
	D.wake(s)
	s.folk = str(w.id)
	T.ok(D.roam(w, s), "судно деревни ушло бродить")
	var own: Array = H.save().trips.filter(func(q: Dictionary) -> bool: return G.flat(G.vec(q.at)).distance_to(G.flat(p)) < 4.0)
	T.ok(_written(p, id)[0] == 1 and own.size() == 1, "бродит само: деталями %d, рейсов при нём %d" % [_written(p, id)[0], own.size()])
	H.trips.assign(H.trips.filter(func(q: Dictionary) -> bool: return not is_same(q.get("ship"), s)))
	# Ушло за край и возвращается: корпус строит рабочий поток. Записываем каждый кадр.
	for i in 80:
		if D._laying.is_empty():
			break
		_rush()
		await T.sec(0.25)
	Dockside.still(s)
	H.trips.append(t)
	D._away(t, s)
	t.busy = true
	var bad := []
	var seen := {}
	D._lay("ketch", str(t.from), Transform3D(Basis(Vector3.UP, float(t.yaw)), Dockside._on_water(p, "ketch")), D._enter.bind(t))
	var till := Time.get_ticks_msec() + 60000
	var over := 0
	var stray := {}  # этап постройки -> сколько кадров проходящее судно было ничьим
	while over < 10 and Time.get_ticks_msec() < till:
		var n := _written(p, id)
		seen[n] = true
		if n[0] + n[1] + n[2] != 1:
			bad.append([Engine.get_process_frames(), D._laying.get("fit", "-"), n])
		for o: Node in G.game.vehicles.get_children():
			if o is Vehicle and o.has_meta("tramp") and not o.lost and o.folk == "":
				stray[D._laying.get("fit", "-")] = int(stray.get(D._laying.get("fit", "-"), 0)) + 1
		if t in H.trips:
			over += 1
		await T.get_tree().process_frame
	T.ok(over == 10 and bad.is_empty() and seen.has([0, 0, 1]) and seen.has([0, 1, 0]), "судно строил рабочий поток, писали каждый кадр: виды записи %s, не по одному %s" % [seen.keys(), bad.slice(0, 4)])
	T.ok(_at(p, 4.0) == 1, "корпусов на месте %d" % _at(p, 4.0))
	T.ok(stray.is_empty(), "проходящее судно ни кадра не ничейное: %s" % stray)
	if not is_instance_valid(t.get("ship")):
		return
	# Подмена корпуса после починки.
	s = t.ship
	H.trips.erase(t)
	H._crew_off(t)
	D.wake(s)
	s.freeze = true
	s.folk = str(w.id)
	var j := {"name": "ketch", "why": "rig", "ship": s, "to": G.xf_arr(s.global_transform)}
	var done := [false]
	bad.clear()
	Traders.raise("ketch", 3, func(n: Vehicle) -> void:
		H._swap(j, s, n, 3)
		done[0] = true
		var k := _written(p, id)
		if k != [1, 0, 0]:
			bad.append(["в миг подмены", k]))
	till = Time.get_ticks_msec() + 60000
	over = 0
	while over < 10 and Time.get_ticks_msec() < till:
		var n := _written(p, id)
		if n != [1, 0, 0]:
			bad.append([Engine.get_process_frames(), n])
		if done[0]:
			over += 1
		await T.get_tree().process_frame
	T.ok(over == 10 and bad.is_empty() and not is_same(j.ship, s), "на стапеле сменили корпус, писали каждый кадр: не по одному %s" % str(bad.slice(0, 4)))
	(j.ship as Vehicle).lost = true
	(j.ship as Vehicle).queue_free()
	await T.sec(1.0)


## Суда, что сейчас в мире: номер корпуса -> место.
func _hulls() -> Dictionary:
	var out := {}
	for t: Dictionary in G.folk.harbor.trips:
		if t.get("tramp", false) and is_instance_valid(t.ship) and not (t.ship as Vehicle).lost:
			out[(t.ship as Vehicle).get_instance_id()] = (t.ship as Vehicle).global_position
	return out


## Всё, чем владеют город и его суда: склад, трюмы и то, что в пути между ними.
func _wealth(w: Dictionary, t: Dictionary, id: String) -> int:
	var n := int(w.stock.get(id, 0))
	# Считаем все суда: соседнее за это время тоже могло разгрузиться.
	var all := {int(t.id): t}
	for q: Dictionary in G.folk.dockside.ships_at(w.id) + G.folk.dockside.far_at(w.id):
		all[int(q.id)] = q
	for q: Dictionary in all.values():
		n += int((q.load as Dictionary).get(id, 0))
	for o in G.folk.freight.orders:
		if o.v.id == w.id and not o.trip.is_empty():
			for l: Dictionary in o.left():
				if l.id == id and not l.get("free", false) and not l.get("food", false) and not (not l["in"] and l.at in ["hold", "camp"]):
					n += int(l.n)
	return n


func _parts(w: Dictionary, t: Dictionary) -> void:
	print("      склад ", w.stock, ", рейс ", t.load, ", прочие ", (G.folk.dockside.ships_at(w.id) + G.folk.dockside.far_at(w.id)).filter(func(q: Dictionary) -> bool: return int(q.id) != int(t.id)).map(func(q: Dictionary) -> Dictionary: return q.load))
	for o in G.folk.freight.orders:
		if o.v.id == w.id:
			print("      заказ ", o.trip.get("id"), " ", o.lots.map(func(l: Dictionary) -> String: return "%s %d %s%s%s" % [l.id, l.n, "на судно " if l["in"] else "с судна ", l.at, " готово" if l.get("done", false) else ""]))


## Ждать sec секунд и следить, чтобы суда не появлялись и не пропадали на глазах.
func _guard(sec: float, bad: Array, until := Callable()) -> void:
	var was := _hulls()
	var views := []
	var end := G.sky.time + sec / Sky3D.DAY
	while G.sky.time < end:
		await T.get_tree().process_frame
		_rush()
		var now := _hulls()
		for id: int in now:
			if not was.has(id) and not Dockside.hidden(now[id]) and not views.any(func(p: Vector3) -> bool: return p.distance_to(now[id]) < 20.0):
				bad.append("появилось %.0f м" % (now[id] as Vector3).distance_to(G.player.global_position))
		for id: int in was:
			if not now.has(id) and not Dockside.hidden(was[id]) and not G.folk.dockside._views.values().any(func(n: Node3D) -> bool: return n.global_position.distance_to(was[id]) < 20.0):
				bad.append("пропало %.0f м" % (was[id] as Vector3).distance_to(G.player.global_position))
		was = now
		views = G.folk.dockside._views.values().map(func(n: Node3D) -> Vector3: return n.global_position)  # силуэт сменяется настоящим
		if until.is_valid() and until.call():
			return


## Ушёл от города - суда живут по часам, вернулся - стоят те же и с тем же грузом.
func _over(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	var bad := []
	var home := f * Vector3(0, 1.5, 445.0)
	home.y = G.world.top(home.x, home.z) + 1.5
	await T.put(home)
	_coming = w
	await _guard(150.0, bad, func() -> bool: return D.ships_at(w.id).filter(func(t: Dictionary) -> bool: return t.leg == "stay").size() >= 2)
	var list: Array = D.ships_at(w.id).filter(func(t: Dictionary) -> bool: return t.leg == "stay")
	T.ok(not list.is_empty(), "подходим к городу, а у причалов уже стоят: %d" % list.size())
	T.ok(bad.is_empty(), "на глазах никто не появился: %s" % str(bad))
	print("      строят ", D._laying.get("plan", "-"), " ждать до ", float(D._next.get(w.id, 0.0)) - G.sky.time, " выход ", D._exits.get(w.id), " ищут ", D._seek.size(), " хотят ", D._want(w.port), " за краем ", D.far.size())
	if list.is_empty():
		return
	D._next[w.id] = 1e9
	var t: Dictionary = list[0]
	var id := int(t.id)
	t.t = 0.5
	var old := G.folk.freight.of_trip(t)
	if old:
		G.folk.freight.cancel(old)
		G.folk.freight.orders.erase(old)
	t.load = {"plank": 14, "cloth": 8}
	D._goods(t, t.ship)
	var goods: Array = (t.load as Dictionary).keys()
	w.stock_day = G.sky.day()  # иначе прилавок пополнят, и счёт собьётся
	var was := {}
	for g: String in goods:
		was[g] = _wealth(w, t, g)
	_parts(w, t)
	var away := f * Vector3(0, 1.5, 900.0)
	away.y = G.world.top(away.x, away.z) + 1.5
	await T.put(away)
	await T.sec(3.0)
	_parts(w, t)
	T.ok(D.far.any(func(q: Dictionary) -> bool: return int(q.id) == id) and not t in G.folk.harbor.trips, "отошли - судно осталось записью, рейс %d" % id)
	for g: String in goods:
		T.ok(_wealth(w, t, g) == int(was[g]), "%s: город и судно вместе %d -> %d" % [g, was[g], _wealth(w, t, g)])
	# Запись посреди пути.
	var q: Dictionary = JSON.parse_string(JSON.stringify(D.save()))
	var copy: Array = (q.far as Array).filter(func(e: Dictionary) -> bool: return int(e.id) == id)
	T.ok(copy.size() == 1 and (copy[0].load as Dictionary).size() == (t.load as Dictionary).size() and str(copy[0].to) == w.id, "сохраняется вместе с грузом")
	D.far.clear()
	for e: Dictionary in q.far:
		D.far.append(e)
	bad.clear()
	await T.put(home)
	_coming = w
	await _guard(90.0, bad, func() -> bool: return D.ships_at(w.id).any(func(e: Dictionary) -> bool: return int(e.id) == id))
	T.ok(D.ships_at(w.id).any(func(e: Dictionary) -> bool: return int(e.id) == id), "вернулись - стоит то же судно")
	T.ok(bad.is_empty(), "и встало не на глазах: %s" % str(bad))
	# В пути: ушло за край, а догнали - оно там, где и должно быть по часам.
	var way := Harbor.fairway(G.vec(t.spot.gate), D._exits[w.id][1], float(t.need)) if D._exits.has(w.id) else []  # этот выход промерен
	for i in 12:
		if way.size() < 2:  # не из каждой точки моря есть ход в эту реку
			way = Harbor.fairway(G.vec(t.spot.gate), Dockside._open(f.origin, float(t.need)), float(t.need))
	T.ok(way.size() > 1, "выход в море, точек %d" % way.size())
	if way.size() < 2:
		return
	var s := {"id": 77, "from": w.id, "to": w.id, "plan": t.plan, "leg": "out", "t": 0.5, "last": G.sky.time, "need": t.need, "load": {"rope": 5}, "way": way.map(func(p: Vector3) -> Array: return G.arr(p)), "at": G.arr(way[0]), "yaw": 0.0, "spot": {"sea": true, "at": G.arr(way[-1]), "yaw": 0.0, "gate": G.arr(way[-1]), "slot": ""}, "slot": "", "been": [], "seen": [], "skip": [], "hops": 0, "tries": 0, "stuck": 0.0, "tramp": true, "v": 0.0, "k": 0.0, "line": 0.0, "laden": true}
	s.last = G.sky.time - 40.0 / Sky3D.DAY
	D._reckon(s)
	var run := G.flat(G.vec(s.at)).distance_to(G.flat(way[0]))
	T.ok(run > 40.0 and run < 125.0, "за 40 с прошло по прямой %.0f м, груз при нём: %s" % [run, s.load])


## Чего и сколько в судне: деталь и её вид -> число.
static func _kinds(v: Vehicle) -> Dictionary:
	var out := {}
	for p in v.parts.filter(func(p: Build.Piece) -> bool: return p.item != "lashed"):  # груз кладёт рейс, его сверяют отдельно
		var k := "%s %s" % [p.item, p.data.get("form", p.fix)]
		out[k] = int(out.get(k, 0)) + 1
	return out
