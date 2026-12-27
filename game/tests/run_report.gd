extends RefCounted
## Доклад капитану. Арг: w - мало воды: пришёл и сказал один раз; f - мало еды, урезать пайку; s - шторм, бегом; l - земля после
## открытого моря; c - игрок в каюте за переборкой; p - пираты; b - в лагере на суше.

var T: Node
var Y: RefCounted
var R: Report
var v: Vehicle
var s: Squad


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	R = G.folk.report
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.3
	G.sky.time = 5.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "wfslcpb"
	if only != "b":
		await _aboard()
	for k: String in only:
		R.now = {}
		R._told.clear()
		R._calm = 0.0
		G.sky.time = floorf(G.sky.time) + 1.42
		G.sky.set_weather("clear", 90.0)
		G.sky.rain = 0.0
		match k:
			"w":
				await _water()
			"f":
				await _food()
			"s":
				await _storm()
			"l":
				await _land()
			"c":
				await _cabin()
			"p":
				await _pirates()
			"b":
				await _camp()


func _aboard() -> void:
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 9, 20)
	await T.sec(4.0)
	v = Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -0.9, 0)), 3)
	v.moored = true
	await T.sec(4.0)
	s = G.folk.crew
	s.vessel = v
	s._vessel_at = v.global_position
	s.depot = v.global_position
	for i in 6:
		var m := {"village": G.folk.around(sea, 1)[0].id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим"][i], "trade": "", "role": "", "job": "follow", "work": "sailor", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(v.global_position), "since": G.sky.time, "near": G.sky.time}
		s.mates.append(m)
		s.set_role(m, ["helm", "sail", "look", "carp", "sail", "guard"][i], v)
	Hold.stow(v, "bread", 120)
	G.player.set_physics_process(true)
	await _stand(Vector3(0.6, 0, 2.0))
	await T.sec(4.0)
	var near := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null).size()
	print("    судно %s, у команды %s, тонет %s, игрок %s от борта %s, жив %s, деревня %s" % [v, s.vessel, [v.lost, v.sunk, v.water] if is_instance_valid(v) else "-", G.player.global_position, v.global_position if is_instance_valid(v) else "-", not G.player.dead, G.folk.villages.has(s.mates[0].village) if s.mates.size() else "-"])
	T.ok(Report.mine() == s and near == s.mates.size(), "команда на борту: %d из %d, под ногами %s, бунт %s" % [near, s.mates.size(), G.player.deck, s.court.mutiny.riot])


## Встать на палубе в этой точке судна.
func _stand(at: Vector3) -> void:
	var p := v.global_transform * (Mate.on_deck(v, at) + Vector3(0, 0.3, 0))
	await T.put(p)
	G.player.deck = v
	await T.sec(0.6)


## Встать подальше от людей: докладчику будет куда идти. Место - на верхней палубе.
func _away() -> void:
	var best := Vector3(0.6, 0, 2.0)
	var bd := 0.0
	for z: float in [-0.34, -0.2, 0.0, 0.2, 0.34]:
		var at := Vector3(0.6, 0, z * v._len)
		var d := 99.0
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q:
				d = minf(d, G.flat(q.global_position).distance_to(G.flat(v.global_transform * at)))
		if d > bd:
			bd = d
			best = at
	await _stand(best)


## Почему некому идти.
func _men() -> void:
	print("    слушают игрока %s, пауза %.1f, палуба %s, жив %s, бунт %s, море %s, берег %s" % [Report.mine() == s, R._calm, G.player.deck == v, not G.player.dead, s.court.mutiny.riot, s.sea, s.ashore])
	for m: Dictionary in s.mates:
		var q := s.person(m)
		var b := q.brain as Mate if q else null
		print("    ", m.name, " ", "нет человека" if b == null else {"роль": m.role, "пост": b.post.get("at"), "судно": b.ship == v, "дело": b.chore.get("k", ""), "тянет": b.haul != null, "грузит": b.stow != null, "ходка": b.trip != null, "шаги": q._steps.size(), "берег": b.shore, "вид": q.state, "далеко": snappedf(q.global_position.distance_to(G.player.global_position), 0.1), "занят": [m.get("away", false), m.get("out", false), m.has("held"), m.has("barred")]})


## Дождаться, пока подойдёт и скажет. Возвращает, сколько секунд шёл и с какой наибольшей скоростью.
func _wait(limit := 60.0) -> Dictionary:
	var out := {"t": 0.0, "sp": 0.0, "said": false, "gap": 99.0, "knock": false}
	while float(out.t) < limit:
		await T.get_tree().physics_frame
		out.t = float(out.t) + T.get_physics_process_delta_time()
		if R.now.is_empty():
			break
		var q: Person = R.now.s.person(R.now.m)
		if q and q.brain is Mate and R.now.step == "go":
			out.sp = maxf(float(out.sp), (q.brain as Mate).stride)
		out.knock = out.knock or R.now.has("knocked")
		if R.now.step == "say":
			out.said = true
			out.gap = q.global_position.distance_to(G.player.global_position)
			break
	return out


func _water() -> void:
	Hold.stow(v, "bucket_water", 2)
	R._drinks(s, v)
	T.ok(R._water(s, v), "воды мало: послали %s" % R.now.get("m", {}).get("name", "-"))
	var r := await _wait()
	T.ok(r.said and float(r.gap) < 3.2, "дошёл своими ногами за %.0f с и сказал: %s" % [float(r.t), R.now.get("text", "-")])
	T.ok(float(r.sp) < 2.0, "шёл шагом: %.1f м/с" % float(r.sp))
	T.ok(not R._water(s, v) and R.covers("water"), "о том же второй раз не идут")
	if R.now.is_empty():
		return
	R.now.t = 99.0
	await T.sec(0.5)
	T.ok(R.now.is_empty(), "сказал и ушёл")
	R._calm = 0.0
	T.ok(not R._water(s, v), "и позже молчат, пока не пройдёт полдня")


func _food() -> void:
	Hold.take(v, "bread", Hold.count(v, "bread") - 8)
	await T.sec(2.5)
	if R.now.is_empty():
		R._food(s, v)
	T.ok(R.now.get("key", "") == "food", "еды на %.1f суток: идут с докладом" % Voyage.days(s))
	var r := await _wait()
	var names := (R.now.get("acts", []) as Array).map(func(q: Array) -> String: return q[0])
	T.ok(r.said and Lang.t("Урезать пайку") in names, "ответы: %s" % [names])
	for q: Array in R.now.get("acts", []):
		if q[0] == Lang.t("Урезать пайку"):
			(q[1] as Callable).call()
	T.ok(s.scant and s.meal() > Squad.MEAL, "пайку урезали: едят раз в %.2f суток" % s.meal())
	Hold.stow(v, "bread", 120)
	R._food(s, v)
	T.ok(not s.scant, "еды вдоволь - паёк прежний")


func _storm() -> void:
	v.battery.order("open")
	await T.sec(3.0)
	await _away()
	G.sky.set_weather("storm", 0.5)
	await T.till(func() -> bool: return R.now.get("key", "") == "storm", 20.0)
	T.ok(R.now.get("key", "") == "storm" and R.now.fast, "шторм: бегут с докладом")
	var r := await _wait()
	T.ok(r.said and float(r.sp) > 3.0, "бегом: %.1f м/с, %s" % [float(r.sp), R.now.get("text", "-")])
	T.ok(R.covers("storm"), "вторая строчка о шторме молчит")


func _land() -> void:
	var at := Report.sight(v)
	print("    видно: ", at, " ", Report.scenery(at.p) if at.has("p") else {})
	v.moored = false
	R._coast = {"seen": true, "lost": 0.0}
	T.ok(not R._land(s, v), "вдоль берега не кричат")
	var home := v.global_transform
	var shore := {}
	for r: float in [150.0, 220.0, 300.0]:
		for i in 24:
			var a := i * TAU / 24.0
			var p := v.global_position + Vector3(cos(a), 0, sin(a)) * r
			if shore.is_empty() and G.world.water_level(p.x, p.z) < -900.0:
				shore = {"p": p}
	R._coast = {"seen": false, "lost": G.sky.time - 0.2}
	if at.is_empty() and not shore.is_empty():
		at = shore
	T.ok(R._land(s, v) and R.now.fast, "после открытого моря: %s" % R.now.get("text", "-"))
	var r := await _wait()
	var names := (R.now.get("acts", []) as Array).map(func(q: Array) -> String: return q[0])
	T.ok(r.said and names.size() >= 2 and Lang.t("Править к берегу") in names and Lang.t("Держать курс") in names, "ответы: %s" % [names])
	T.ok(not R._land(s, v), "на тот же берег второй раз не кричат")
	v.moored = true
	v.global_transform = home


## Игрок у себя за дверью: стучит, входит и говорит рядом, потом выходит и закрывает. На засове - просит отпереть и ждёт.
func _cabin() -> void:
	var c: Dictionary = load("res://tests/run_breaker.gd").new()._cabin(v)
	T.ok(not c.is_empty(), "каюта с дверью есть")
	if c.is_empty():
		return
	var p: Build.Piece = c.p
	for i in Shaped.doors_of(p.data).size():
		if Knock.bolt(p.data, i) != 0:
			Knock.lock(p, v, i, 0)  # засов остался с прошлого раза
			p = Knock.leaf(v, {"x": float(p.data.x), "y0": float(p.data.y0)})
		Knock.swing(p, v, i, false)
		p = Knock.leaf(v, {"x": float(p.data.x), "y0": float(p.data.y0)})
	await T.put(v.global_transform * ((c.at as Vector3) + Vector3(0, 0.2, 0)))
	G.player.deck = v
	await T.sec(1.0)
	# Все по ту сторону двери.
	for m: Dictionary in s.mates:
		var b := s.person(m).brain as Mate
		if not Knock.door_to(v, b.post.at).is_empty():
			continue
		b.post.at = c.out
	T.ok(Report.cry("foe") != Report.cry("leak"), "срочное кричат своей фразой: %s" % Report.cry("foe"))
	for bar: bool in [false, true]:
		R.now = {}
		R._out.clear()
		if bar:
			var g := Knock.door_to(v, c.out)
			if g.is_empty():
				return  # дверь осталась открытой: об этом уже сказано
			Knock.lock(Knock.leaf(v, g), v, g.i, 1 if (c.at as Vector3).z > Knock.leaf(v, g).xf.origin.z else -1)
		var sent := R.tell(s, "test%s" % bar, "проверка", false)
		T.ok(sent, "послали: %s" % R.now.get("m", {}).get("name", "-"))
		if not sent:
			_men()
		var shut := not Knock.door_to(v, c.out).is_empty()
		if bar and sent:
			Knock.opened.clear()
			var own := Knock.door_to(v, c.out)
			print("    заперли: засов %s, номер двери %s, посыльный %s, изнутри %s" % [Knock.leaf(v, own).data.get("bolt", {}) if not own.is_empty() else "нет двери", own.get("i", -1), (s.person(R.now.m).brain as Mate).post.at if not R.now.is_empty() else "-", c.at])
			await T.till(func() -> bool: return R.now.is_empty() or R.now.has("asked") or R.now.step == "say", 60.0)
			await T.sec(3.0)
			var d := Knock.door_to(v, c.out)
			var o: Person = s.person(R.now.m) if not R.now.is_empty() else null
			T.ok(R.now.get("step", "") == "go" and R.now.has("asked"), "на засове - просит отпереть, сквозь дверь не докладывает: шаг «%s», стоит %s, игрок %s, дверь %s, открывали %s" % [R.now.get("step", "-"), (o.brain as Mate).post.at if o else "-", Knock.spot(v), Knock.leaf(v, d).data.get("bolt", {}) if not d.is_empty() else "открыта", Knock.opened])
			if not d.is_empty():
				Knock.lock(Knock.leaf(v, d), v, d.i, 0)
		var r := await _wait(90.0)
		var q: Person = s.person(R.now.m) if not R.now.is_empty() else null
		T.ok(shut and r.said and r.knock and q != null, "постучал и доложил за %.0f с" % float(r.t))
		if q == null:
			return
		if bar:
			T.ok(Knock.door_to(v, (q.brain as Mate).post.at).is_empty() and float(r.gap) < 2.4, "отпер - вошёл и сказал рядом: %.1f м" % float(r.gap))
		else:
			T.ok(Knock.door_to(v, (q.brain as Mate).post.at).is_empty() and float(r.gap) < 2.4, "вошёл и стал рядом: %.1f м" % float(r.gap))
			var vis: Knock.Visit = R.now.visit
			print("    игрок в осях судна ", Knock.spot(v), ", хотел стоять ", c.at, ", дверь между ними ", Knock.door_to(v, (q.brain as Mate).post.at), ", на палубе ", G.player.deck == v)
			print("    у игрока: ", {"двери": vis._shuts.size(), "at_door": vis.at_door, "пройдено": (q.brain as Mate).visit.get("passed", []).size(), "дом": vis.home.at, "сам": (q.brain as Mate).post.at})
			R._drop()
			await T.till(func() -> bool: return R._out.is_empty(), 60.0)
			var own: Build.Piece = Knock.leaf(v, {"x": float(c.p.data.x), "y0": float(c.p.data.y0)}) if is_instance_valid(v) else null
			print("    ушёл: ", {"ждут ещё": R._out.size(), "состояние": vis.state, "сам": (q.brain as Mate).post.get("at"), "двери": vis._shuts.size(), "створка": Shaped.ajar(own.data, 0) if own else "нет", "судно": v.rev, "переборка": own.xf.origin if own else null})
			T.ok(not Knock.door_to(v, c.out).is_empty(), "вышел и закрыл за собой")


func _pirates() -> void:
	await _away()
	G.folk.seas.meet(v, "pirate")
	for i in 300:  # чертёж встречного готовит рабочий поток
		if not G.folk.seas.ships.is_empty():
			break
		await T.sec(0.5)
	print("    парусов ", G.folk.seas.ships.size(), " занят ", R.now, " ждут ", R._out.size())
	T.ok(R.now.get("key", "") == "foe" and R.now.fast, "пираты: %s" % R.now.get("text", "-"))
	var r := await _wait()
	T.ok(r.said and (float(r.sp) > 3.0 or float(r.t) < 0.5), "добежал за %.1f с, %.1f м/с, ответы: %s" % [float(r.t), float(r.sp), (R.now.get("acts", []) as Array).map(func(q: Array) -> String: return q[0])])
	T.ok(R.alarm() != "", "спать не дадут: %s" % R.alarm())
	for k in G.folk.seas.ships:
		if is_instance_valid(k):
			k.gone = true


func _camp() -> void:
	var w: Dictionary = G.folk.around(G.player.global_position, 1)[0]
	G.player.deck = null
	var at := Vector3(w.p) + Vector3(70, 0, 30)
	for i in 40:
		if G.world.water_level(at.x, at.z) < -900.0:
			break
		at += Vector3(7, 0, 3)
	at.y = G.world.top(at.x, at.z) + 1.0
	await T.put(at)
	await T.sec(5.0)
	var q := G.folk.squad
	for i in 3:
		q.mates.append({"village": w.id, "index": 410 + i, "name": ["Савва", "Тихон", "Яким"][i], "trade": ["build", "wood", "cook"][i], "role": "", "job": "stay", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(at + Vector3(9 + i, 0.5, 4)), "since": G.sky.time})
		q.mates[-1].post = q.mates[-1].at
	await T.sec(2.0)
	T.ok(Report.mine() == q, "лагерь рядом")
	q.store = {"bread": 3}
	if R.now.is_empty():
		R._food(q, null)
	T.ok(R.now.get("key", "") == "food", "в лагере мало еды: идёт %s" % R.now.get("m", {}).get("name", "-"))
	var r := await _wait()
	if not r.said and not R.now.is_empty():
		var o: Person = q.person(R.now.m)
		print("    не дошёл: %s, до игрока %.1f м, %s, шаги %s, дело %s, сел %s, скорость %s" % [o.pname, o.global_position.distance_to(G.player.global_position), o.state, o._steps, R.now.m.job, (o.brain as Mate).trip != null, o.velocity])
	if r.said and float(r.gap) > 2.6:
		var o: Person = q.person(R.now.m)
		var hit := G.ray(o.global_position + Vector3(0, 0.4, 0), G.player.global_position + Vector3(0, 0.4, 0), G.SOLID | G.LAYER_LOOSE)
		print("    стал не вплотную: он %s, игрок %s, земля %.1f, между ними %s" % [o.global_position, G.player.global_position, G.world.top(o.global_position.x, o.global_position.z), hit.get("collider", "-")])
	T.ok(r.said and float(r.gap) < 3.5, "подошёл за %.0f с: %s" % [float(r.t), R.now.get("text", "-")])
