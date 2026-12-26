extends RefCounted
## Команда по размеру судна. Буквы: t - счёт по видам, n - нехватка рук и предел отряда, r - набор, еда и жалованье,
## g - пушки и помпы, s - запись, u - экран отряда на 180 человек и цена счёта.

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
	await _launch("brig")
	if only.contains("n"):
		_short()
	if only.contains("r"):
		await _enlist()
	if only.contains("g"):
		await _guns()
	if only.contains("s"):
		await _saved()
	if only.contains("u"):
		await _screen()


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
		if i < Complement.LIVE:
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
		T.ok(int(c.low) >= 1 and int(c.low) <= int(c.work) and int(c.work) <= int(c.full) and int(c.full) >= was - 6, "%s: счёт растёт с судном" % k)
		was = maxi(was, int(c.full))


func _short() -> void:
	print("  нехватка и предел")
	ship.set_meta("crew", [40, 75, 120])
	T.ok(Complement.limit() == 180, "с линейным кораблём предел %d" % Complement.limit())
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
	_fill(36)
	T.ok(Complement.short(s).contains("вдвое"), "37 из 75: «%s»" % Complement.short(s))
	_fill(180)
	T.ok(Complement.crowded(s) and s.heads() == 180 and s.mates.size() == Complement.LIVE, "180 человек - предел, живых %d" % s.mates.size())
	ship.remove_meta("crew")
	_fill(3)
	T.ok(Complement.limit() == Complement.FEW, "с бригом предел прежний: %d" % Complement.limit())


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
	var got := Complement.enlist(s, v, 40)
	T.ok(got == 16 and s.count("coin") == 2, "на 50 монет записались %d, осталось %d" % [got, s.count("coin")])
	T.ok(Complement.pool(v) == pool - got and int(v.pop) == pop, "в порту ждут %d из %d, жителей столько же" % [Complement.pool(v), pool])
	s.store.coin = 900
	got += Complement.enlist(s, v, 999)
	T.ok(got == pool and Complement.pool(v) == 0, "взяли всех: %d" % got)
	G.sky.time += Complement.FRESH + 0.1
	T.ok(Complement.pool(v) == pool, "через трое суток пришли новые: %d" % Complement.pool(v))
	var names := {}
	for m: Dictionary in s.rest:
		names["%s %d" % [m.village, m.index]] = true
		if Kin.woman(v, int(m.index)):
			names.clear()
			break
	T.ok(names.size() == s.rest.size(), "все разные: %d" % names.size())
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
	s.store = {"coin": 500}
	s.ranks._paid = G.sky.time - Ranks.WAGE - 0.1
	s.ranks._wages()
	T.ok(s.count("coin") == 500 - got, "жалованье: %d монет" % (500 - s.count("coin")))
	var n := s.rest.size()
	T.ok(s.ranks.pay_off(5) == 5 and s.rest.size() == n - 5 and int(v.pop) == pop, "рассчитали пятерых, деревня не выросла")
	var m: Dictionary = s.rest[3]
	s.ranks.wake(m)
	T.ok(s.mates.has(m) and s.rest.size() == n - 6 and not s.rest.any(func(o: Dictionary) -> bool: return is_same(o, m)), "рядовой стал живым, вдвое не посчитан")
	s.ranks.retire(m)
	T.ok(s.rest.size() == n - 5 and Ranks.plain(m) and not Ranks.plain({"role": "helm"}), "и обратно")
	for o: Dictionary in s.mates.duplicate():
		s.mates.erase(o)
	s.ranks.tick(1.0)
	T.ok(s.mates.size() == 6 and s.mates.any(func(o: Dictionary) -> bool: return o.role == "helm"), "старших не осталось - дело приняли рядовые: %d" % s.mates.size())
	G.folk.villages.erase(v.id)
	_reset()
	ship.remove_meta("crew")
	await T.sec(0.2)


func _guns() -> void:
	print("  пушки и помпы")
	var guns := ship.battery.guns
	T.ok(guns.size() > 0, "пушек на бриге %d" % guns.size())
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
