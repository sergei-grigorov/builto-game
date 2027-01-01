extends RefCounted
## Общий стол лагеря: сбили, накрыли, все сели и поели, стол снова полон. Буквы: d - обед, n - без повара, r - запись посреди обеда.

var T: Node
var W: RefCounted
var s: Squad


func run(t: Node, seed_v: int) -> void:
	T = t
	W = load("res://tests/run_wake.gd").new()
	W.T = t
	W.Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "dnr"
	W.home = await W.Y._flat(t)
	s = G.folk.squad
	W.s = s
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	G.fauna._t = 1e9
	if only.contains("d"):
		await _dinner([["cook", "own"], ["wood", "own"], ["hunt", "own"], ["mine", "own"], ["build", "own"], ["guard", "guard"]], "с поваром")
	if only.contains("n"):
		await _dinner([["wood", "own"], ["hunt", "own"], ["mine", "own"], ["build", "own"]], "без повара")
	if only.contains("r"):
		_saved()
	Engine.time_scale = 1.0


func _dinner(men: Array, name: String) -> void:
	print("  ", name)
	var home: Vector3 = W.home
	await T.put(home + Vector3(5, 0.4, 5))
	if not s.camp.is_empty():
		s.strike_camp()
		await T.sec(3.0)
	W._clock(8.6)
	s.store = {"log": 30, "plank": 40, "bread": 14, "stew": 3, "stone": 40, "fiber": 60, "firewood": 20}
	s.depot = home + Vector3(3, 0, -2)
	W._men(men, home)
	s.make_camp(home)
	Engine.time_scale = 4.0
	await T.till(func() -> bool: return not s.feast.tables().is_empty(), 200.0)
	T.ok(not s.feast.tables().is_empty(), "стол сбили сами: %d, %s" % [s.feast.tables().size(), G.sky.clock_text()])
	if s.feast.tables().is_empty():
		print("    лагерю не хватает: ", s._camp_next(), " досок ", s.count("plank"))
		Engine.time_scale = 1.0
		return
	s.feast.no = -1  # часы в проверке переводят назад
	W._clock(12.3)
	for m: Dictionary in s.mates:
		m.fed = G.sky.time - 0.25
	var noon: float = G.sky.time
	var had := _bread()
	var sat := 0
	var who := ""
	var ate := 0
	var shown := false
	var most := 0
	for i in 160:
		await T.sec(1.0)
		var f := s.feast
		if f._busy() and who == "":
			who = str((f._hand as Person).pname)
		most = maxi(most, f.left())
		var n := 0
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not (q.brain as Mate).board.is_empty() and q.state == "sit":
				n += 1
				if q._dine > 0.0 and q._load.visible:
					T.ok(false, "ест с ношей")
		sat = maxi(sat, n)
		if n >= 3 and not shown:
			shown = true
			Engine.time_scale = 1.0
			await T.sec(1.5)
			var at: Vector3 = (f.tables()[0] as Build.Piece).xf.origin
			await W.Y._look(T, at + Vector3(0, 0.1, 0), Vector3(2.4, 1.7, 2.8), "feast_" + ("cook" if name == "с поваром" else "any"))
			await T.put(home + Vector3(5, 0.4, 5))
			Engine.time_scale = 4.0
		if i % 25 == 24:
			print("    %s на столе %s, сидят %d, %s" % [G.sky.clock_text(), f.dish, n, W._where()])
	ate = s.mates.filter(func(m: Dictionary) -> bool: return float(m.fed) >= noon).size()
	Engine.time_scale = 1.0
	T.ok(who == ("Егор" if name == "с поваром" else who) and who != "", "накрывает %s" % who)
	T.ok(most >= men.size() - 1, "на столе порций %d" % most)
	T.ok(sat >= mini(4, men.size() - 1), "за столом сидели разом: %d" % sat)
	T.ok(ate >= men.size() - 1, "поели %d из %d" % [ate, men.size()])
	T.ok(s.feast.left() >= s.feast.want() - 1, "стол снова полон: %s, на %d человек" % [s.feast.dish, s.feast.want()])
	var now := _bread()
	T.ok(had - now >= men.size() / 2 and had - now <= men.size() + 2, "еды ушло столько, сколько съели: %d" % (had - now))
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null and (s.person(m).brain as Mate).board.is_empty()), "встали из-за стола и пошли по делам: %s" % W._where())


## Хлеб и похлёбка на складе и на столе: ягоды тем временем приносят новые.
func _bread() -> int:
	return s.count("bread") + s.count("stew") + s.feast.dish.reduce(func(n: int, e: Array) -> int: return n + (int(e[1]) if e[0] in ["bread", "stew"] else 0), 0)


## Еда на столе в записи лежит на складе.
func _saved() -> void:
	s.store = {"bread": 5}
	s.feast.dish = [["bread", 3]]
	T.ok(int(s.save().store.bread) == 8, "еда со стола в записи не пропала")
	s.feast.back()
	T.ok(s.count("bread") == 8 and s.feast.left() == 0, "и со снятого стола тоже")
