extends RefCounted
## Дело отряда у чужой деревни. f - набег на врага вдали: дух цел, дома не спросят; n - на соседей: дух падает, часть не идёт, деревни
## ссорятся; o - игрок ничей: отвечает сам; k - набег на глазах; b - суда ночью, рубят настоящими ударами; s - запись посреди дела;
## r - земляк: робкий откажет, согласный вернётся домой.

var T: Node
var S: Squad
var W: War
var home: Dictionary
var prey: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	G.fauna._t = 1e9
	S = G.folk.squad
	W = G.folk.war
	G.sky.time = 6.36
	# Две деревни с сухой дорогой между ними.
	for a: Dictionary in G.folk.around(G.player.global_position, 6):
		for b: Dictionary in G.folk.around(a.p, 6):
			if home.is_empty() and a.id != b.id and a.style in ["wood", "stone"] and not a.get("wild", false) and not b.get("wild", false) and Fate.doom(a) > 90.0 and Fate.doom(b) > 90.0:
				for q: Dictionary in [a, b]:
					Ages.hurry(q)
				if Exodus._dry(a.p, b.p):
					home = a
					prey = b
	t.ok(not home.is_empty(), "деревни: %s и %s" % [home.get("name", "-"), prey.get("name", "-")])
	if home.is_empty():
		return
	await t.put(home.p + Vector3(5, 1.0, 5))
	await t.sec(5.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "fnosrkb"
	for k: String in only:
		print("--- ", k)
		_clean()
		G.sky.time = floorf(G.sky.time) + 1.36
		await T.put(home.p + Vector3(5, 1.0, 5))
		await T.sec(3.0)
		await call("_" + k)
		Engine.time_scale = 1.0


func _clean() -> void:
	Engine.time_scale = 1.0
	for m: Dictionary in S.mates.duplicate():
		var q := S.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	S.mates.clear()
	S.store = {}
	S.depot = Vector3.INF
	S.foray = Foray.new(S)
	S.court.moods.clear()
	S.court.slips.clear()
	S.court.mutiny.stage = 0
	W.raid = {}
	W.peace(home, prey, 20)
	if not G.folk.elder.me.is_empty():
		G.folk.elder.leave_quiet()
	G.folk.trial.now = {}
	G.folk.gossip.acts.clear()
	G.folk.hole.dues.clear()
	for v: Dictionary in [home, prey]:
		v.pop = 9
		v.rep = 20
		v.coins = 80
		v.food = 40.0
		v.stock = {"rope": 30, "bread": 20, "cloth": 6, "plank": 40}
		for k: String in ["raided", "wanted", "banned", "told", "judged", "case", "empty", "tired", "scar"]:
			v.erase(k)


func _citizen() -> void:
	Kin.found(home, 9)
	Kin.found(prey, 9)
	home.rep = 60
	G.folk.elder.join(home)
	T.ok(G.folk.elder.lives(home), "житель деревни %s" % home.name)
	home.rep = 60
	G.folk.gossip.acts.clear()
	G.folk.gossip._calm.clear()
	W._tick = 1e9  # соседи тем временем сами не ссорятся


## Отряд из людей третьей деревни.
func _band(n: int) -> void:
	var from: Dictionary = {}
	for q: Dictionary in G.folk.around(home.p, 8):
		if from.is_empty() and not q.id in [home.id, prey.id]:
			from = q
	var at: Vector3 = G.player.global_position
	for i in n:
		S.mates.append({"village": from.id, "index": 440 + i, "name": "Мирон%d" % i, "trade": "hunt", "role": "", "job": "follow", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(at + Vector3(2 + i, 0.3, 2)), "since": G.sky.time, "near": G.sky.time})
	await T.till(func() -> bool: return S.mates.all(func(m: Dictionary) -> bool: return S.person(m) != null), 12.0)


## Проматывает дорогу и дело: люди скрылись из виду, дальше по часам.
func _far() -> bool:
	# Игрок в стороне от дороги: на виду они шли бы ногами.
	var d := ((prey.p as Vector3) - (home.p as Vector3)) * Vector3(1, 0, 1)
	var off := (home.p as Vector3) + d.normalized().cross(Vector3.UP) * 320.0
	off.y = maxf(G.world.top(off.x, off.z), G.world.water_level(off.x, off.z)) + 1.0
	await T.put(off)
	G.player.health = 100.0
	for m: Dictionary in S.mates:
		var q := S.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	for i in 300:
		if not S.foray.on():
			return true
		G.sky.time += 0.02
		await T.sec(0.1)
		S.foray.tick()
	print("    застряли: ", S.foray.now, " на виду ", S.mates.filter(func(m: Dictionary) -> bool: return S.person(m) != null).size())
	return not S.foray.on()


func _f() -> void:
	_citizen()
	await _band(5)
	W.declare(home, prey, "проверка")
	var air := S.court.air()
	var r := S.foray.order("raid", prey, S.mates)
	T.ok(r[0] and S.foray.men().size() == 5, "приказ: %s" % r[1])
	T.ok(not S.foray.order("raid", prey, S.mates)[0], "второй раз не пошлёшь")
	# Чтобы исход был один и тот же, врагов дома мало, но больше горстки.
	prey.pop = 5
	prey.tier = 0
	T.ok(await _far(), "сходили и вернулись")
	T.ok(int(S.store.get("rope", 0)) + int(S.store.get("cloth", 0)) > 0 and int(S.store.get("coin", 0)) > 0, "добыча в запасе: %s" % S.store)
	T.ok(S.court.air() >= air - 0.01, "дух не упал: %.2f -> %.2f" % [air, S.court.air()])
	T.ok(G.folk.gossip.sins(home).is_empty() and not home.has("wanted") and int(home.rep) == 60, "дома не спросят: имя %d" % int(home.rep))
	T.ok(int(prey.rep) < 20 and W.at_war(home, prey), "враг запомнил: имя %d" % int(prey.rep))
	T.ok(not S.foray.order("raid", prey, S.mates)[0], "второй раз подряд брать нечего")


func _n() -> void:
	_citizen()
	await _band(9)
	var air := S.court.air()
	var r := S.foray.order("raid", prey, S.mates)
	T.ok(r[0] and S.foray.men().size() < 9, "пошли не все, %d из 9: %s" % [S.foray.men().size(), r[1]])
	T.ok(S.court.air() < air - 0.2, "дух упал: %.2f -> %.2f" % [air, S.court.air()])
	if not r[0]:
		return
	T.ok(await _far(), "вернулись")
	T.ok(W.at_war(home, prey), "деревни теперь враждуют")
	T.ok(int(prey.rep) < 20 and not G.folk.gossip.sins(prey).is_empty(), "там спросят: имя %d" % int(prey.rep))
	# Человек из той деревни на своих не идёт никогда.
	T.ok(not S.foray._agree({"village": prey.id, "index": 3}, prey, true), "на родную деревню не идут")


func _o() -> void:
	await _band(9)
	T.ok(War.stance(G.folk.elder.village(), prey) == "none", "игрок ничей")
	var air := S.court.air()
	var r := S.foray.order("raid", prey, S.mates)
	T.ok(S.court.air() < air - 0.2, "дух упал: %s" % r[1])
	if not r[0]:
		return
	T.ok(await _far(), "вернулись")
	T.ok(int(prey.rep) < 20 and not W.at_war(home, prey), "отвечает сам: имя %d, деревни не ссорились" % int(prey.rep))


func _s() -> void:
	_citizen()
	await _band(4)
	W.declare(home, prey, "проверка")
	T.ok(S.foray.order("raid", prey, S.mates)[0], "ушли")
	await T.sec(2.0)
	S.foray.now.got = {"coin": 5}
	S.foray.now.stage = "back"
	S.foray.now.k = 0.0
	var keep: Dictionary = JSON.parse_string(JSON.stringify(S.save()))
	_clean()
	_citizen()
	S.restore(keep)
	T.ok(S.foray.on() and S.foray.men().size() == 4 and S.foray.now.stage == "back", "после загрузки идут назад: %d, %s" % [S.foray.men().size(), S.foray.note()])
	T.ok(await _far() and S.count("coin") == 5, "донесли монет: %d" % S.count("coin"))
	T.ok(S.mates.size() == 4 and not S.mates.any(func(m: Dictionary) -> bool: return m.has("foray")), "все снова при отряде")


func _r() -> void:
	_citizen()
	W.declare(home, prey, "проверка")
	home.pop = 14
	G.folk._people(home)
	await T.sec(2.0)
	# Робкого не уговорить и на врага.
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and q.village == home and not q.guest and not q.kid and not q.woman and not Kin.is_old(home, q.index) and not G.folk.elder.is_chief(q):
			var seed_: int = q.seed_v
			for i in 400:
				q.seed_v = i
				if float(hash([i, "brave"]) % 1000) / 1000.0 < 0.18:
					break
			var r := S.foray.ask(q, prey)
			T.ok(not r[0], "робкий: %s" % r[1])
			q.seed_v = seed_
			break
	var no := 0
	var yes: Person = null
	var said := {}
	for q: Variant in G.folk.people.duplicate():
		if not is_instance_valid(q) or q.village != home or q.guest:
			continue
		var r := S.foray.ask(q, prey)
		if not r[0]:
			no += 1
			said[r[1]] = true
		elif yes == null:
			yes = q
		else:
			S.mates[-1].deed.done = true
			S.foray.tick()  # хватит одного, остальные домой
	T.ok(no > 0, "отказали: %d, %s" % [no, said.keys()])
	T.ok(yes != null and S.mates.size() == 1 and S.mates[0].has("deed"), "один согласился")
	if yes == null:
		return
	var pop := int(home.pop)
	S.mates[0].deed.done = true
	S.foray.tick()
	T.ok(S.mates.is_empty() and int(home.pop) == pop + 1 and yes.brain == null, "после дела снова дома: жителей %d -> %d" % [pop, int(home.pop)])


func _k() -> void:
	_citizen()
	W.declare(home, prey, "проверка")
	await T.put(prey.p + Vector3(16, 1.0, 16))
	await T.sec(6.0)
	G.folk._people(prey)
	await T.sec(1.0)
	await _band(6)
	var r := S.foray.order("raid", prey, S.mates)
	T.ok(r[0], "приказ: %s" % r[1])
	var kids := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.kid and q.village == prey)
	Engine.time_scale = 2.0
	var hot: bool = await T.till(func() -> bool: return not W.raid.is_empty(), 60.0)
	T.ok(hot and W.raid.men.size() >= 5 and not W.raid.foes.is_empty(), "сошлись: наших %d, их %d" % [W.raid.get("men", []).size(), W.raid.get("foes", []).size()])
	var pop := int(prey.pop)
	var over: bool = await T.till(func() -> bool: return W.raid.is_empty() and S.foray._men.is_empty(), 240.0)
	Engine.time_scale = 1.0
	T.ok(over and (not S.foray.on() or S.foray.now.stage == "back"), "бой кончился: %s, добыча %s" % [S.foray.note(), S.foray.now.get("got", S.store)])
	T.ok(pop - int(prey.pop) <= 2, "без резни: было %d, стало %d" % [pop, int(prey.pop)])
	T.ok(kids.all(func(q: Variant) -> bool: return is_instance_valid(q) and q.hp >= 1.0), "детей не тронули: %d" % kids.size())
	T.ok(S.mates.all(func(m: Dictionary) -> bool: return S.person(m) == null or S.person(m).brain is Mate), "наши снова отряд: %d" % S.mates.size())


func _b() -> void:
	_citizen()
	# Судно врага у берега: цель - любая деревня у воды с сухой дорогой.
	var sea: Dictionary = {}
	for q: Dictionary in G.folk.around(G.player.global_position, 12):
		if sea.is_empty() and q.id != home.id and G.folk._shore(q) and Harbor.water(q, 9.0) > 1.4:
			Ages.hurry(q)
			sea = q
	T.ok(not sea.is_empty(), "деревня у воды: %s" % sea.get("name", "-"))
	if sea.is_empty():
		return
	prey = sea
	W.declare(home, sea, "проверка")
	for n: Vehicle in Harbor.ships_of(sea):
		n.lost = true
		n.queue_free()
	var at := Harbor.dock(sea, 9.0)
	var land := Exodus.shore_near(at, 200.0)
	await T.put(land + Vector3(0, 1.2, 0))
	await T.sec(4.0)
	var ship := Shipwright.spawn("sloop", Transform3D(Basis(Vector3.UP, 0.3), Vector3(at.x, G.world.water_level(at.x, at.z) - 0.4, at.z)), 3)
	ship.folk = str(sea.id)
	ship.moored = true
	await T.sec(3.0)
	await _band(3)
	var r := S.foray.order("boats", sea, S.mates)
	T.ok(r[0], "приказ: %s" % r[1])
	if not r[0]:
		return
	G.sky.time = floorf(G.sky.time) + 0.30
	await T.sec(2.0)
	T.ok(S.foray.now.stage in ["out", "wait"], "днём ждут: %s" % S.foray.now.stage)
	G.sky.time = floorf(G.sky.time) + 0.97
	var wet := ship.water
	Engine.time_scale = 2.0
	var struck: bool = await T.till(func() -> bool: return S.mates.any(func(m: Dictionary) -> bool: return S.person(m) != null and (S.person(m).brain as Mate).task == "hew" and S.person(m).global_position.distance_to(ship.global_position) < ship._len), 90.0)
	T.ok(struck, "рубят борт сами, у судна")
	var hole: bool = await T.till(func() -> bool: return ship.has_meta("hacked") or not S.foray.on(), 120.0)
	T.ok(hole and ship.has_meta("hacked"), "пробили, дыр %d" % int(ship.get_meta("holed", 0)))
	await T.till(func() -> bool: return ship.water > wet + 0.05, 40.0)
	# Решают уходить раз в секунду, а бывает, у берега стоит и второе судно: тогда сперва берутся за него.
	var gone: bool = await T.till(func() -> bool: return not S.foray.on() or S.foray.now.stage == "back", 90.0)
	print("    судов осталось: ", Foray._ships(sea).size(), ", заметили ", S.foray.now.get("saw", "-"), ", потоплено ", S.foray.now.get("sunk", 0))
	Engine.time_scale = 1.0
	T.ok(ship.water > wet + 0.05, "вода пошла: %.2f -> %.2f" % [wet, ship.water])
	T.ok(not G.folk.hole.dues.is_empty(), "за вражеское судно дома наградят")
	T.ok(gone, "уходят: %s" % S.foray.note())
