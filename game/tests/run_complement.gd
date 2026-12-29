extends RefCounted
## Команда по размеру судна. Буквы: t - счёт по видам, n - нехватка рук и предел отряда, r - набор, еда и жалованье,
## g - пушки и помпы, 1, 2 - отряд в 12 и 24 человека садится и сходит шлюпками с рейда,
## f - набор до полной партиями, на виду, с записью посреди дороги, w - судно погибло, L - три линейных рядом: кадр, живые, запись флота, s - запись, u - экран отряда на 180 человек и цена счёта.

var T: Node
var P: Player
var ship: Vehicle
var s: Squad
var vil: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "tnrgsu"
	vil = G.folk.around(P.global_position, 3)[0]
	if only.contains("t"):
		_table()
	if only == "t":
		return
	if only.contains("n") or only.contains("r") or only.contains("s") or only.contains("u"):
		await _launch("brig")
	if only.contains("n"):
		_short()
	if only.contains("r"):
		await _enlist()
	if only.contains("s"):
		await _saved()
	if only.contains("u"):
		await _screen()
	if only.contains("g"):
		await _launch("galleon")
		await _guns()
	if only.contains("1"):
		await _voyage(12)
	if only.contains("2"):
		await _voyage(24)
	if only.contains("f"):
		await _fill_up()
	if only.contains("w"):
		await _wreck()
	if only.contains("L"):
		await _fleet()


func _launch(kind: String) -> void:
	var at: Vector3 = (load("res://tests/run_yard.gd").new() as RefCounted)._sea()
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 8, 24)
	await T.sec(2.0)
	ship = Shipwright.spawn(kind, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.4, 0)), 3)
	await T.sec(2.0)
	ship.moored = true
	s = G.folk.crew
	_reset()


func _reset() -> void:
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.rest.clear()
	s.vessel = ship
	s._vessel_at = ship.global_position
	s.ashore = false
	s.ranks.hungry = 0.0


## n человек на судно: сперва живые, прочие - рядовые.
func _fill(n: int) -> void:
	_reset()
	for i in n:
		var m := Complement.sailor(vil, s)
		if i < mini(n, Complement.LIVE):
			m.role = "helm" if i == 0 else s.wanted()
			s.mates.append(m)
		else:
			s.rest.append(m)
	s.ranks.share()


func _table() -> void:
	print("  счёт по видам")
	for q: Array in [["шлюп", 7.0, 0, 1, 4], ["торговый бриг", 17.0, 0, 4, 9], ["военный бриг", 18.0, 16, 6, 20], ["индиаман", 29.0, 0, 6, 28], ["военный индиаман", 30.0, 34, 12, 42], ["фрегат 38", 34.0, 38, 13, 47], ["74-пушечный", 42.0, 74, 28, 90], ["первый ранг", 46.0, 104, 38, 125]]:
		var c := Complement.reckon(q[1], q[2])
		T.ok(int(c.low) >= int(q[3]) and int(c.full) <= int(q[4]) and int(c.low) <= int(c.work) and int(c.work) <= int(c.full), "%s: меньше %d нельзя, ход %d, полная %d" % [q[0], c.low, c.work, c.full])
	for q: Array in [["угольщик", 15, 3, 7], ["торговый бриг", 20, 4, 8], ["индиаман", 100, 10, 25], ["фрегат 38", 280, 17, 53], ["74-пушечный", 600, 31, 92], ["первый ранг", 850, 40, 118]]:
		var c := Complement.by(q[1])
		T.ok(absi(int(c.low) - int(q[2])) <= 1 and absi(int(c.full) - int(q[3])) <= 1 and int(c.low) <= int(c.work) and int(c.work) <= int(c.full), "%s, было людей %d: здесь %d/%d/%d" % [q[0], q[1], c.low, c.work, c.full])
	var was := 0
	var plans := Shipwright.PLANS.keys()
	plans.sort_custom(func(a: String, b: String) -> bool: return float(Shipwright.PLANS[a].l) < float(Shipwright.PLANS[b].l))
	for k: String in plans:
		var guns := Shipwright.parts(k).filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size()
		var c := Complement.reckon(float(Shipwright.PLANS[k].l), guns)
		print("    %s: длина %.0f, пушек %d, люди %d/%d/%d" % [k, Shipwright.PLANS[k].l, guns, c.low, c.work, c.full])
		T.ok(int(c.low) >= 1 and int(c.low) <= int(c.work) and int(c.work) <= int(c.full), "%s: счёт сходится" % k)
		was = maxi(was, int(c.full))


func _short() -> void:
	print("  нехватка и предел")
	ship.set_meta("crew", [40, 75, 120])
	var pace := []
	for n: int in [1, 10, 38, 75, 120]:
		_fill(n)
		pace.append(s.pace(ship))
		print("    людей %d: споро %.2f, «%s», пушек в залпе %d" % [n, s.pace(ship), Complement.short(s), Complement.salvo(s, ship)])
	T.ok(pace[0] < 0.15 and pace[1] < pace[2] and pace[2] < 0.75 and pace[3] > 0.85 and pace[4] >= pace[3], "чем меньше людей, тем медленнее: %s" % [pace.map(func(k: float) -> String: return "%.2f" % k)])
	_fill(10)
	s.set_role(s.mates[0], "helm", ship)
	var said := s.command("go")
	T.ok(said.contains("40"), "десятеро на линейном: «%s»" % said)
	s.command("stop")
	ship.moored = true
	_fill(44)
	T.ok(Complement.short(s).contains("вдвое"), "45 из 75: «%s»" % Complement.short(s))
	_fill(180)
	T.ok(Complement.crowded(s) and s.heads() == 180 and s.mates.size() == Complement.LIVE, "180 человек - предел, живых %d" % s.mates.size())
	ship.remove_meta("crew")
	_reset()
	T.ok(not Complement.crowded(G.folk.squad), "без судна отряд растёт дальше двадцати четырёх")


func _enlist() -> void:
	print("  набор, еда, жалованье")
	ship.set_meta("crew", [40, 75, 120])
	_fill(2)
	var v := vil.duplicate(true)
	v.id = "port_test"
	v.city = true
	v.rep = 20
	v.done = ["port"]
	G.folk.villages[v.id] = v
	var pop := int(v.pop)
	s.store = {"coin": 50}
	P.bag.take("coin", P.bag.count("coin"))
	var pool := Complement.pool(v)
	var got := Complement.enlist(s, v, 40).size()
	T.ok(got == 25 and s.count("coin") == 0, "на 50 монет записались %d" % got)
	T.ok(s.passage.aboard().size() == s.rest.size() - got, "записался - ещё не на борту: в порту %d" % s.passage.ashore().size())
	T.ok(Complement.pool(v) == pool - got and int(v.pop) == pop, "в порту ждут %d из %d, жителей столько же" % [Complement.pool(v), pool])
	s.store.coin = 900
	got += Complement.enlist(s, v, 999).size()
	T.ok(got == pool and Complement.pool(v) == 0, "взяли всех: %d" % got)
	G.sky.time += Complement.FRESH + 0.1
	T.ok(Complement.pool(v) == pool, "через сутки пришли новые: %d" % Complement.pool(v))
	var names := {}
	for m: Dictionary in s.rest:
		names["%s %d" % [m.village, m.index]] = true
		if Kin.woman(v, int(m.index)):
			names.clear()
			break
	T.ok(names.size() == s.rest.size(), "все разные: %d" % names.size())
	for o: Dictionary in s.rest:
		o.erase("ashore")  # уже на борту
	# Сутки: каждый ест раз в треть суток.
	s.store = {"bread": 1000, "coin": 0}
	s.ranks._was = G.sky.time
	s.ranks.hungry = 0.0
	G.sky.time += 1.0
	s.ranks._eat()
	var ate := 1000 - s.count("bread")
	T.ok(absi(ate - int(s.rest.size() / Squad.MEAL)) <= 2, "за сутки %d рядовых съели %d" % [s.rest.size(), ate])
	T.ok(s.ranks.hungry < 0.01 and Voyage.days(s) > 1.0, "сыты, еды на %.1f суток" % Voyage.days(s))
	var full := s.ranks.arms()
	s.store = {}
	G.sky.time += 1.0
	s.ranks._eat()
	T.ok(s.ranks.starved() and s.ranks.arms() < full * 0.6, "без еды сутки - работают вполсилы: %.0f из %.0f" % [s.ranks.arms(), full])
	var n := s.rest.size()
	T.ok(s.ranks.pay_off(5) == 5 and s.rest.size() == n - 5 and int(v.pop) <= pop + 5, "рассчитали пятерых, деревня не переполнена")
	var m: Dictionary = s.rest[3]
	s.ranks.wake(m)
	T.ok(s.mates.has(m) and s.rest.size() == n - 6 and not s.rest.any(func(o: Dictionary) -> bool: return is_same(o, m)), "рядовой стал живым, вдвое не посчитан")
	s.ranks.retire(m)
	T.ok(s.rest.size() == n - 5 and Ranks.plain(m) and not Ranks.plain({"role": "helm"}), "и обратно")
	for o: Dictionary in s.rest:
		o.erase("ashore")
	s.mates.clear()
	s.ranks.tick(1.0)
	T.ok(s.mates.size() == Complement.CORE and s.mates.any(func(o: Dictionary) -> bool: return o.role == "helm"), "старших не осталось - дело приняли рядовые: %d" % s.mates.size())
	G.folk.villages.erase(v.id)
	_reset()
	ship.remove_meta("crew")
	await T.sec(0.2)


func _guns() -> void:
	print("  пушки и помпы")
	var guns := ship.battery.guns
	T.ok(guns.size() > 0, "пушек на галеоне %d" % guns.size())
	var need := {}
	for men: int in [2, 20]:
		_reset()
		s.ranks._load = 0.0
		for i in men:
			var m := Complement.sailor(vil, s)
			s.rest.append(m)
			m.role = "gun"
		for p in guns:
			p.data.load = false
		Hold.stow(ship, "stone", 40)
		Hold.stow(ship, "gunpowder", 80)
		var t := 0
		while t < 400 and guns.any(func(p: Build.Piece) -> bool: return not p.data.get("load", false)):
			s.ranks._serve_guns(1.0)
			t += 1
		need[men] = t
	T.ok(int(need[20]) * 4 < int(need[2]) and int(need[2]) < 400, "зарядить все: вдвоём %d с, двадцать человек %d с" % [need[2], need[20]])
	ship.flood(0.2)
	var was := ship.water
	for i in 20:
		s.ranks._pump(1.0)
	T.ok(ship.water < was - 0.5, "двадцать человек за 20 с: воды было %.2f, стало %.2f м3" % [was, ship.water])
	ship.flood(0.0)
	_reset()


func _saved() -> void:
	print("  запись")
	ship.set_meta("crew", [40, 75, 120])
	_fill(100)
	s.ranks.lean = 2
	s.ranks.share()
	var guns := s.ranks.count("gun")
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var o := Squad.new(true)
	o.restore(d)
	T.ok(o.heads() == 100 and o.rest.size() == s.rest.size() and o.ranks.count("gun") == guns and o.ranks.lean == 2, "записали и прочли: людей %d, рядовых %d" % [o.heads(), o.rest.size()])
	T.ok(str(o.rest[7].name) == str(s.rest[7].name) and int(o.rest[7].index) == int(s.rest[7].index), "имя то же: %s" % o.rest[7].name)
	d.erase("ranks")
	var old := Squad.new(true)
	old.restore(d)
	T.ok(old.heads() == s.mates.size() and old.rest.is_empty(), "старая запись без рядовых открывается: %d" % old.heads())
	await T.sec(0.1)


func _screen() -> void:
	print("  экран на 180 человек")
	ship.set_meta("crew", [40, 75, 120])
	_fill(180)
	for i in 3:
		await T.sec(0.5)
	var t0 := Time.get_ticks_usec()
	G.hud.open("squad")
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	await T.sec(0.3)
	var scr: Variant = G.hud.screen
	T.ok(scr is SquadScreen, "экран открыт за %.1f мс" % ms)
	if scr is SquadScreen:
		var rows := (scr as SquadScreen)._men.get_child_count()
		T.ok(rows < 60, "строк в списке %d, а не 180" % rows)
		await T.shot("complement_squad")
		t0 = Time.get_ticks_usec()
		(scr as SquadScreen)._show()
		print("    перерисовка %.1f мс" % ((Time.get_ticks_usec() - t0) / 1000.0))
	G.hud.close()
	t0 = Time.get_ticks_usec()
	for i in 20:
		s.ranks.tick(1.0)
	T.ok((Time.get_ticks_usec() - t0) / 20000.0 < 4.0, "секундный счёт рядовых %.2f мс" % ((Time.get_ticks_usec() - t0) / 20000.0))
	T.ok(s.heads() == 180, "людей по-прежнему %d" % s.heads())


# --- посадка и высадка


## Судно на рейде у берега, отряд стоит на песке напротив.
func _roadstead(kind: String, n: int) -> Vector3:
	var best := Vector3.INF
	var from: Vector3 = (load("res://tests/run_yard.gd").new() as RefCounted)._sea()
	var deep := func(q: Vector3) -> bool:
		return range(8).all(func(k: int) -> bool: return Seaway.depth(q + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * 12.0) > 2.2)
	var shore := Exodus.shore_near(from, 900.0)
	T.ok(shore != Vector3.INF, "берег есть")
	for r in range(26, 90, 4):
		for i in 24:
			var q := shore + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if best == Vector3.INF and deep.call(q):
				best = q
	# У ближнего берега бывает одна отмель: тогда идут вдоль и ищут глубокое место, от которого до суши не дальше высадки.
	for r in range(12, 900, 12):
		if best != Vector3.INF:
			break
		for i in maxi(12, r / 6):
			var a := i * TAU / maxi(12, r / 6)
			var q := from + Vector3(cos(a), 0, sin(a)) * r
			if Seaway.depth(q) < 2.2 or not deep.call(q):
				continue
			var land := Exodus.shore_near(q, 62.0)
			if land != Vector3.INF and G.flat(land - q).length() > 22.0:
				best = q
				shore = land
				break
	T.ok(best != Vector3.INF, "рейд нашёлся")
	if best == Vector3.INF:
		return best
	P.set_physics_process(true)
	await T.stand(shore + Vector3(0, 0.5, 0), 60.0)
	best.y = G.world.water_level(best.x, best.z)
	ship = Shipwright.spawn(kind, Transform3D(Basis.IDENTITY, best + Vector3(0, 0.4, 0)), 3)
	await T.sec(3.0)
	ship.moored = true
	s = G.folk.squad
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.rest.clear()
	s.depot = shore
	s.store = {"bread": 400}
	for i in n:
		var m := Complement.sailor(vil, s)
		m.role = ""
		m.trade = ["wood", "hunt", "build", "mine"][i % 4]
		m.job = "log" if i % 2 else "stay"
		m.at = G.arr(shore + Vector3(i % 5, 0, i / 5 % 5))
		m.post = m.at
		(s.mates if i < Complement.LIVE else s.rest).append(m)
	await T.sec(4.0)
	return shore


func _where() -> Array:
	var c := G.folk.fleet.of(ship)
	if c == null:
		return [0, 0, 0]
	var on := c.passage.aboard().filter(func(m: Dictionary) -> bool: return not m.get("afloat", false)).size() + c.mates.filter(func(m: Dictionary) -> bool: return c.person(m) == null or c._aboard(c.person(m))).size()
	return [on, c.heads() - on, c.heads()]


## Что мешает посадке: где шлюпка, какой у неё шаг, кого ждёт и далеко ли те, кто на берегу.
func _state(c: Squad) -> void:
	var p := c.passage
	print("      план «%s», «%s», опоздавшие %s, в пути %s, рядовых %d (на берегу %d), сошли %s, берег %s, судно %s ход %.1f" % [p._plan, p.mode, p.late, p.drift.map(func(g: Dictionary) -> String: return "%s %d" % [g.by, g.men.size()]), c.rest.size(), p.ashore().size(), c.ashore, c.depot.snappedf(0.1), ship.global_position.snappedf(0.1), ship.linear_velocity.length()])
	for l in c.boats:
		print("      шлюпка %s %.0f с у %s, глубина %.1f, до борта %.0f, отрезков %d, людей %d, гребцов %d, мест %d" % [l._step, l._t, l.global_position.snappedf(0.1), Seaway.depth(l.global_position), l.global_position.distance_to(ship.global_position), l._way.size(), l.men.size(), l.oar.size(), l._seats.size()])
	var row := []
	for m: Dictionary in c.mates:
		var q := c.person(m)
		if q == null:
			row.append("%s: тела нет" % m.name)
		elif not c._aboard(q):
			var near := INF
			for l in c.boats:
				near = minf(near, l.global_position.distance_to(q.global_position))
			row.append("%s %s до шлюпки %.0f, глубина %.1f, ход %.1f, лезет %s, шаги %s, дорога %d, несёт %s" % [m.name, q.state, near, Seaway.depth(q.global_position), q.velocity.length(), q.boarding != null, q._steps.map(func(e: Dictionary) -> String: return str(e.get("do", ""))), q._way.size(), (q.brain as Mate).haul != null or (q.brain as Mate).trip != null])
	print("        ", "; ".join(row.slice(0, 6)))


## Самый большой скачок любого человека отряда за секунду.
func _leap(was: Dictionary) -> float:
	var top := 0.0
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).brain is Mate:
			var id := (q as Person).get_instance_id()
			if was.has(id):
				var far := (was[id] as Vector3).distance_to((q as Person).global_position)
				if far > 12.0:
					var b := (q as Person).brain as Mate
					print("    скачок %.1f м: %s, на борту %s, берег %s, шлюпки %s, %s -> %s, перелезает %s, судно %s" % [far, (q as Person).pname, b.ship != null, b.shore, b.s.boats.map(func(l: Lighter) -> String: return "%s %.0f" % [l._step, l._t]), (was[id] as Vector3).snappedf(0.1), (q as Person).global_position.snappedf(0.1), (q as Person).boarding != null, ship.global_position.snappedf(0.1)])
				top = maxf(top, far)
			was[id] = (q as Person).global_position
	return top


func _voyage(n: int) -> void:
	print("  отряд на судно и обратно: ", n)
	var at := await _roadstead("brig", n)
	if at == Vector3.INF:
		return
	ship.set_meta("crew", [8, 18, 40])
	s.passage.cargo = false
	G.folk.crew.passage.cargo = false
	G.folk.crew.store = {}
	s.store = {}
	G.folk.crew.vessel = ship
	var own := G.folk.crew.passage._craft()
	G.folk.crew.vessel = null
	print("    своих шлюпок на судне: ", own)
	if own == 0:
		T.ok(Passage.embark(s, ship).contains("не на чем"), "шлюпок нет - из воздуха не берутся")
		T.ok(s.mates.size() == n, "и отряд на месте")
	G.folk.crew.store = {"boat": 3}
	print("    ", Passage.embark(s, ship))
	var c := G.folk.crew
	Engine.time_scale = 3.0
	var was := {}
	var leap := 0.0
	var t := 0
	var top := 0
	var few := 99  # сколько оставалось на борту, пока шлюпка ходила, если там уже было трое и больше
	while t < 900 and (_where()[0] < n or not c.boats.is_empty()):
		await T.sec(1.0)
		t += 1
		leap = maxf(leap, _leap(was))
		if top > 2:
			few = mini(few, _where()[0])
		top = maxi(top, _where()[0])
		if t % 60 == 0:
			print("    %d с: %s шлюпок %d" % [t, _where(), c.boats.size()])
		if t % 20 == 0 and t < 700:
			_state(c)
	T.ok(_where()[0] == n and s.mates.is_empty(), "на борту %d из %d за %d с" % [_where()[0], n, t])
	T.ok(few > 0, "вахта с борта вся не уходит: меньше всего оставалось %d" % few)
	print("    ", c.command("shore"))
	T.ok(c.ashore and not c.boats.is_empty(), "шлюпки пошли к берегу: %d" % c.boats.size())
	t = 0
	was.clear()
	while t < 400 and c.boats.any(func(l: Lighter) -> bool: return l._step != "land"):
		await T.sec(1.0)
		t += 1
		leap = maxf(leap, _leap(was))
	var w := _where()
	T.ok(w[1] > 0 and w[1] <= Complement.BAND and w[0] >= 1 and w[2] == n, "сошли %d, вахта %d за %d с" % [w[1], w[0], t])
	print("    ", c.command("aboard"))
	t = 0
	was.clear()
	while t < 900 and (_where()[0] < n or not c.boats.is_empty()):
		await T.sec(1.0)
		t += 1
		leap = maxf(leap, _leap(was))
	T.ok(_where()[0] == n and not c.ashore, "вернулись %d из %d за %d с" % [_where()[0], n, t])
	print("    самый большой скачок за секунду %.1f м" % leap)
	T.ok(leap < 20.0, "никто не переносился: %.1f м" % leap)  # за игровые три секунды шлюпка проходит восемь метров, и ещё шаги до банки
	Engine.time_scale = 1.0


func _fill_up() -> void:
	print("  набор до полной на рейде")
	var at := await _roadstead("brig", 0)
	if at == Vector3.INF:
		return
	s = G.folk.crew
	_reset()
	ship.set_meta("crew", [8, 18, 40])
	for i in 6:
		var m := Complement.sailor(vil, s)
		m.role = "helm" if i == 0 else "sail"
		s.rest.append(m)
	s.store = {"boat": 2, "coin": 500, "bread": 300}
	var port := vil.duplicate(true)
	port.merge({"id": "port_test", "p": at + Vector3(20, 0, 0), "fire": at + Vector3(20, 0, 0), "town": true, "rep": 20, "done": ["pub"]}, true)
	G.folk.villages[port.id] = port
	print("    ", s.passage.hire(port))
	s.passage._muster(1.0)
	T.ok(s.passage.aboard().size() + s.mates.size() == 6 and s.heads() == 6 + Complement.BAND, "первая партия %d вышла из порта, на борту прежние" % (s.heads() - 6))
	Engine.time_scale = 3.0
	var top := 0
	var had := 6
	var t := 0
	var again := false
	while t < 1200 and (s.heads() < 40 or s.passage.busy() or not s.boats.is_empty()):
		await T.sec(1.0)
		t += 1
		var now := s.passage.aboard().size() + s.mates.size()
		top = maxi(top, now - had)
		had = now
		if t % 60 == 0:
			print("    %d с: на борту %d, %s" % [t, now, s.passage.note()])
		if not again and now >= 10:
			again = true
			var d: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
			var o := Squad.new(true)
			o.restore(d)
			T.ok(o.heads() == s.heads() and o.passage.fill == port.id, "запись посреди набора: людей %d, набор продолжится" % o.heads())
			T.ok(o.passage.aboard().size() + o.mates.size() + o.passage.ashore().size() + o.rest.filter(func(m: Dictionary) -> bool: return m.has("adrift")).size() == o.heads(), "и каждый где-то есть")
	T.ok(s.heads() == 40 and s.passage.ashore().is_empty(), "команда полная: %d за %d с" % [s.heads(), t])
	T.ok(top <= 10, "поднимались шлюпками, за раз не больше %d" % top)
	Engine.time_scale = 1.0
	G.folk.villages.erase(port.id)


func _wreck() -> void:
	print("  судно погибло")
	var at := await _roadstead("brig", 0)
	if at == Vector3.INF:
		return
	s = G.folk.crew
	_fill(80)
	s.store = {"boat": 2}
	for m: Dictionary in s.mates.duplicate():
		s.mates.erase(m)
	s.passage.wreck(ship.global_position, 12)
	var boats := 0
	for g: Dictionary in s.passage.drift:
		boats += g.men.size() if g.by == "boat" else 0
	T.ok(boats == 12 and s.passage.ashore().is_empty(), "в шлюпках %d, на берегу сразу никого: %s" % [boats, s.passage.note()])
	var g: Dictionary = s.passage.drift[0]
	var p0 := G.vec(g.at)
	s.passage._march(1.0)
	T.ok(G.vec(g.at).distance_to(p0) < 3.0, "идут, а не прыгают")
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var o := Squad.new(true)
	o.restore(d)
	T.ok(o.passage.drift.size() == s.passage.drift.size() and o.rest.size() == s.rest.size(), "запись посреди спасения цела")
	for i in 260:
		s.passage._march(1.0)
	T.ok(s.passage.drift.is_empty() and s.rest.size() == 80 - Complement.LIVE, "у берега выбрались все: %d" % s.rest.size())
	for m: Dictionary in s.rest:
		m.erase("ashore")
	s.passage.wreck(ship.global_position, 0)
	for q: Dictionary in s.passage.drift:
		q.to = G.arr(G.vec(q.at) + Vector3(900, 0, 0))
	for i in 1200:
		s.passage._march(1.0)
	T.ok(s.passage._lost > 0 and s.rest.size() < 80 - Complement.LIVE and s.passage.drift.is_empty(), "без шлюпок и далеко от земли погибли %d" % s.passage._lost)


func _fleet() -> void:
	print("  три линейных рядом")
	var at: Vector3 = (load("res://tests/run_yard.gd").new() as RefCounted)._sea()
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 9, 34)
	await T.sec(2.0)
	var kind: String = "liner1" if Shipwright.PLANS.has("liner1") else "galleon"
	var crews: Array[Squad] = []
	for i in 3:
		var v := Shipwright.spawn(kind, Transform3D(Basis.IDENTITY, at + Vector3(i * 34.0, 0.4, 0)), 3)
		await T.sec(3.0)
		v.moored = true
		v.set_meta("crew", [40, 74, 118])
		var c := G.folk.crew if i == 0 else Squad.new(true)
		if i > 0:
			G.folk.fleet.others.append(c)
		ship = v
		s = c
		_fill(118)
		c.store = {"bread": 900}
		crews.append(c)
	T.ok(crews.all(func(c: Squad) -> bool: return c.heads() == 118 and Complement.crowded(c)), "%s, у каждого своя полная команда: %s" % [kind, crews.map(func(c: Squad) -> int: return c.heads())])
	T.ok(not Complement.crowded(G.folk.squad), "отряду на берегу команды судов не мешают")
	for i in 60:
		await T.sec(1.0)
		if crews[0].mates.size() + crews[1].mates.size() + crews[2].mates.size() <= Complement.LIVE + Complement.CORE * 2 + 2:
			break
	var live := crews.map(func(c: Squad) -> int: return c.mates.size())
	print("    живых по судам: ", live)
	T.ok(live[0] + live[1] + live[2] <= Complement.LIVE + Complement.CORE * 2 + 6, "живых на всех %d" % (live[0] + live[1] + live[2]))
	T.ok(crews.all(func(c: Squad) -> bool: return c.heads() == 118), "никто не потерялся")
	var ms: Array[float] = []
	for i in 120:
		await T.get_tree().process_frame
		ms.append(1000.0 * (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)))
	ms.sort()
	print("    процессор: середина %.1f мс, худшие %.1f мс" % [ms[60], ms[114]])
	await T.shot("complement_fleet")
	var dir := Saver.create("Флот", 7)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	P = null
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(7, dir, rules)
	P = G.player
	await T.sec(4.0)
	var heads := G.folk.fleet.crews().map(func(c: Squad) -> int: return c.heads())
	T.ok(heads.filter(func(n: int) -> bool: return n == 118).size() == 3, "после загрузки весь флот с людьми: %s" % str(heads))
	T.ok(G.folk.fleet.crews().filter(func(c: Squad) -> bool: return is_instance_valid(c.vessel)).size() == 3, "и каждая команда при своём судне")
