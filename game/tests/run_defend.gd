extends RefCounted
## Люди против зверя и привал в пути. Буквы: c - волк у лагеря ночью, b - медведь на рубщика, v - волк и ребёнок в деревне,
## h - привал в дороге и утро, w - мирный олень и женщина в отряде, s - запись посреди привала, z - запись посреди боя,
## t - дерево валится на людей: отбегают и живы, r - три набега соседей подряд: раненых много, погибших единицы, 1..4 - неделя в деревне с таким номером, игрок рядом и ничего не делает, 0 - тридцать дней четырёх деревень без игрока.

var T: Node
var P: Player
var s: Squad
var home := Vector3.ZERO
var men: Array[int] = []
var ladies: Array[int] = []
var vil: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "cbwhv"
	vil = G.folk.around(P.global_position, 3)[0]
	for i in range(400, 480):
		(ladies if Kin.woman(vil, i) else men).append(i)
	s = G.folk.squad
	home = await _field()
	if only.contains("c"):
		await _camp()
	if only.contains("b"):
		await _bear()
	if only.contains("w"):
		await _calm()
	if only.contains("h"):
		await _halt()
	if only.contains("v"):
		await _village()
	if only.contains("s"):
		await _saved_halt()
	if only.contains("z"):
		await _saved_fight()
	if only.contains("t"):
		await _timber()
	if only.contains("r"):
		await _raids()
	for k in 5:
		if only.contains(str(k)):
			if k == 0:
				await _alone()
			else:
				await _week(k - 1)
	Engine.time_scale = 1.0
	_clear()


## Ровное место подальше от деревень.
func _field() -> Vector3:
	var from := P.global_position
	var best := from
	var least := 1e9
	for i in 500:
		var p := from + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (80.0 + sqrt(i) * 14.0)
		if G.folk.inside(p, 110.0) or G.folk.around(p, 1).any(func(v: Dictionary) -> bool: return G.flat(v.p).distance_to(G.flat(p)) < 130.0):
			continue
		var h := G.world.top(p.x, p.z)
		var bad := 0.0
		for k in 8:
			for far: float in [5.0, 14.0, 26.0]:
				var q := p + Vector3(cos(k * PI / 4), 0, sin(k * PI / 4)) * far
				bad += absf(G.world.top(q.x, q.z) - h) / far + (4.0 if G.world.water_level(q.x, q.z) > -900.0 else 0.0)
		if h > 1.0 and bad < least:
			least = bad
			best = Vector3(p.x, h, p.z)
	await T.stand(best + Vector3(0, 0.3, 0))
	await T.sec(3.0)
	return best


func _clear() -> void:
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	G.fauna._t = 1e9  # чужие звери не вмешиваются


func _clock(h: float) -> void:
	G.sky.time = floorf(G.sky.time) + h / 24.0


## who: [пол, ремесло, дело].
func _crew(who: Array, at: Vector3) -> void:
	for m: Dictionary in s.mates.duplicate():
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	var n := [0, 0]
	for i in who.size():
		var w: bool = who[i][0] == "ж"
		var o := at + Vector3(cos(i * 1.2), 0, sin(i * 1.2)) * 3.0
		o.y = G.world.top(o.x, o.z)
		var pool := ladies if w else men
		s.mates.append({"village": vil.id, "index": pool[n[int(w)]], "name": (["Анна", "Вера"] if w else ["Егор", "Лука", "Марк", "Фома", "Глеб"])[n[int(w)]], "trade": who[i][1], "role": "", "job": who[i][2], "work": "farmer", "fed": G.sky.time, "use": G.sky.time + 3.0, "tired": 0.0, "at": G.arr(o), "post": G.arr(o), "near": G.sky.time})
		n[int(w)] += 1


func _who(m: Dictionary) -> String:
	var q := s.person(m)
	return "%s: %s" % [m.name, "нет" if q == null else "%s %s %s здоровье %d, %s" % [q.state, q.alarm.get("do", "-"), q._want_tool(), q.hp, (q.global_position - home).round()]]


func _all() -> String:
	return "; ".join(s.mates.map(_who))


func _beast(k: String, p: Vector3) -> Creature:
	_clear()
	return G.fauna.add(k, Vector3(p.x, G.world.top(p.x, p.z) + 0.1, p.z))


## Следит за схваткой: кто дрался, кто прятался, чем кончилось.
func _watch(c: Creature, secs: float, seen: Dictionary) -> bool:
	var id := c.get_instance_id()
	var t := 0.0
	while t < secs:
		await T.sec(0.5)
		t += 0.5
		for q in G.folk.people:
			if not is_instance_valid(q) or q.alarm.is_empty():
				continue
			if q.woman or q.kid:
				seen["слабый " + str(q.alarm.do)] = true
			else:
				seen["мужчина " + str(q.alarm.do)] = true
		if not is_instance_valid(instance_from_id(id)) or c.dead or c._sulk > 20.0 and not c.state in ["hunt", "warn"] and G.folk.defend.now.is_empty():
			seen["итог"] = "убит" if not is_instance_valid(instance_from_id(id)) or c.dead else "прогнан"
			return true
	print("    зверь: ", c.state, " здоровье ", c.hp, " сердит до ", c._sulk, " до людей ", s.mates.map(func(m: Dictionary) -> int: return int(s.person(m).global_position.distance_to(c.global_position)) if s.person(m) else -1), " тревог ", G.folk.defend.now.size())
	return false


func _camp() -> void:
	print("  волк у лагеря")
	_clear()
	_clock(17.0)
	s.store = {"log": 40, "plank": 60, "bread": 60, "stone": 60, "fiber": 60, "firewood": 40}
	s.depot = home + Vector3(3, 0, -2)
	_crew([["м", "wood", "own"], ["м", "hunt", "own"], ["ж", "cook", "own"], ["м", "build", "own"], ["ж", "hunt", "own"]], home)
	s.make_camp(home)
	Engine.time_scale = 4.0
	for i in 50:
		await T.sec(2.0)
		if s._camp_next().is_empty():
			break
	_clock(22.5)
	await T.sec(50.0)
	print("    ночью: ", _all())
	var up := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m)._want_tool() == "torch" and G.folk.defend.on_watch(s, m))
	T.ok(up.size() == 1 and not s.person(up[0]).woman, "караулит один мужчина: %s" % [up.map(func(m: Dictionary) -> String: return m.name)])
	Engine.time_scale = 1.0
	var c := _beast("wolf", home + Vector3(20, 0, 4))
	var seen := {}
	var hunt: bool = await T.till(func() -> bool: return not G.folk.defend.now.is_empty(), 12.0)
	T.ok(hunt, "караульный заметил волка")
	var end := await _watch(c, 45.0, seen)
	print("    ", seen, " ", _all())
	T.ok(end, "волка прогнали или убили: %s" % seen.get("итог", "нет"))
	T.ok(seen.has("мужчина fight") and not seen.has("слабый fight"), "дрались только мужчины")
	T.ok(seen.has("слабый hide"), "женщины прятались")
	_clear()
	await T.sec(6.0)
	T.ok(s.mates.size() == 5 and s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).alarm.is_empty()), "все целы, тревога снята")
	Engine.time_scale = 4.0
	await T.sec(50.0)
	var down := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).state == "sleep").size()
	T.ok(down >= 3, "после тревоги снова спят: %d, %s" % [down, _all()])
	if down < 3:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and q.state == "walk":
				print("      %s стоит %s, игрок %s, дорога %s, к %s, упирался %d, топчется %.0f с" % [m.name, (q.global_position - home).snappedf(0.1), (P.global_position - home).snappedf(0.1), Array(q._path).map(func(p: Vector3) -> Vector3: return (p - home).snappedf(0.1)), (q._path_to - home).snappedf(0.1), q._path_v, (q.brain as Mate)._toss])
	Engine.time_scale = 1.0
	s.strike_camp()


func _bear() -> void:
	print("  медведь на рубщика")
	_clock(10.0)
	await T.stand(home + Vector3(0, 0.3, 0))
	_crew([["м", "wood", "log"], ["м", "wood", "log"], ["м", "guard", "follow"], ["ж", "cook", "follow"]], home)
	s.depot = home + Vector3(3, 0, -2)
	await T.sec(6.0)
	var q := s.person(s.mates[0])
	T.ok(q != null, "рубщик на месте")
	if q == null:
		return
	var seen := {}
	var end := false
	for i in 3:
		var c := _beast("bear", q.global_position + Vector3(9, 0, 0))
		c.chase(q)
		end = await _watch(c, 40.0, seen)
		if seen.has("мужчина fight"):
			break
		print("    медведя спугнуло или придавило упавшее дерево, здоровье ", c.hp if is_instance_valid(c) else 0.0, ": ещё раз")
		seen.clear()
	print("    ", seen, " ", _all())
	T.ok(end, "медведя прогнали или убили: %s" % seen.get("итог", "нет"))
	T.ok(seen.has("мужчина fight") and not seen.has("слабый fight"), "на медведя вышли мужчины, женщина не дралась")
	T.ok(s.mates.size() == 4, "никто не погиб: %d" % s.mates.size())
	if end and seen["итог"] == "прогнан":
		_clear()
	await T.sec(5.0)
	Engine.time_scale = 3.0
	var work: bool = await T.till(func() -> bool: return s.mates.slice(0, 2).all(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).alarm.is_empty() and not s.person(m)._steps.is_empty()), 40.0)
	T.ok(work, "рубщики снова при деле: " + _all())
	Engine.time_scale = 1.0


func _calm() -> void:
	print("  мирный зверь")
	_clock(11.0)
	_crew([["м", "guard", "follow"], ["м", "hunt", "follow"], ["ж", "cook", "follow"]], home)
	await T.stand(home + Vector3(0, 0.3, 0))
	await T.sec(4.0)
	var c := _beast("cow", home + Vector3(7, 0, 0))
	await T.sec(6.0)
	T.ok(is_instance_valid(c) and c.hp == float(c.d.hp) and G.folk.defend.now.is_empty(), "корову не тронули")
	# Волк бросился на игрока: свои встают между.
	c = _beast("wolf", home + Vector3(14, 0, 0))
	c.chase(P)
	P.health = 100.0
	var seen := {}
	var end := await _watch(c, 40.0, seen)
	print("    ", seen, " игрок ", P.health, " ", _all())
	T.ok(end and seen.has("мужчина fight") and seen.has("слабый hide"), "игрока защитили, женщина укрылась: %s" % seen.get("итог", "нет"))
	T.ok(P.health > 50.0, "игрок почти цел: %d" % P.health)
	_clear()
	await T.sec(4.0)


func _halt() -> void:
	print("  привал в дороге")
	_clear()
	G.folk.defend.now.clear()
	P.home = Vector3.INF
	s.depot = Vector3.INF
	await T.stand(home + Vector3(0, 0.3, 0))
	_clock(19.6)
	s.store = {"bread": 12}
	_crew([["м", "wood", "follow"], ["м", "hunt", "log"], ["ж", "cook", "follow"], ["м", "build", "follow"]], home)
	await T.sec(4.0)
	T.ok(not s.halt.on(), "засветло привала нет")
	_clock(20.4)
	var on: bool = await T.till(func() -> bool: return s.halt.on(), 6.0)
	T.ok(on, "стемнело - встали на ночь")
	if not on:
		return
	Engine.time_scale = 4.0
	var ready: bool = await T.till(func() -> bool: return s.halt.fire() != null and s.halt.done >= 2, 30.0)
	T.ok(ready, "костёр горит, шалашей %d" % s.halt.done)
	var fed: bool = await T.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return m.has("supper")), 20.0)
	T.ok(fed and s.count("bread") <= 8, "поужинали из ноши, осталось хлеба %d, не ели %s" % [s.count("bread"), s.mates.filter(func(m: Dictionary) -> bool: return not m.has("supper")).map(_who)])
	_clock(23.0)
	await T.sec(60.0)
	print("    ночью: ", _all())
	var sleep := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).state == "sleep").size()
	T.ok(sleep == 3, "трое спят, один караулит: спят %d" % sleep)
	var data: Dictionary = JSON.parse_string(JSON.stringify(s.save().halt))
	T.ok(G.flat(G.vec(data.at) - s.halt.at).length() < 0.1, "привал попадает в запись")
	# Игрок отошёл: спящих к нему не переносит.
	var was: Vector3 = s.person(s.mates[2]).global_position
	var far := home + Vector3(-70, 0, 0)
	far.y = G.world.top(far.x, far.z)
	await T.stand(far + Vector3(0, 0.4, 0))
	await T.sec(20.0)
	var q := s.person(s.mates[2])
	T.ok(q != null and q.global_position.distance_to(was) < 12.0, "без игрока спят там же")
	_clock(5.5)
	var risen: bool = await T.till(func() -> bool: return not s.halt.on(), 20.0)
	T.ok(risen and G.fires.near_lit(home, 20.0) == null, "утром поднялись, костёр залит")
	var struck: bool = await T.till(func() -> bool: return not Array(G.build.structure.near(home, 24.0)).any(func(id: int) -> bool: return G.build.parts.has(id) and G.build.parts[id].data.has("halt")), 45.0)
	T.ok(struck, "шалаш разобран")
	var leap := 0.0
	var last := {}
	var came := false
	for i in 400:
		await T.get_tree().physics_frame
		await T.get_tree().physics_frame
		came = true
		for m: Dictionary in s.mates:
			var p := s.person(m)
			if p == null:
				continue
			if last.has(m.name):
				leap = maxf(leap, p.global_position.distance_to(last[m.name]))
			last[m.name] = p.global_position
			came = came and (m.job != "follow" or p.global_position.distance_to(P.global_position) < 12.0)
		if came:
			break
	T.ok(came, "спутники догнали: " + _all())
	T.ok(leap < 4.0, "дошли ногами, самый большой шаг %.1f м" % leap)
	T.ok(s.mates[1].job == "log", "рубщик продолжает рубить")
	Engine.time_scale = 1.0
	# Приказ идти дальше.
	for m: Dictionary in s.mates:
		m.job = "follow"
	_clock(20.5)
	await T.till(func() -> bool: return s.halt.on(), 6.0)
	T.ok(s.halt.on(), "следующей ночью снова привал")
	s.order({}, "follow", true)
	_clock(22.6)
	await T.sec(8.0)
	T.ok(not s.halt.on() and s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null or s.person(m).state != "sleep"), "велел идти - идут и ночью")


func _village() -> void:
	print("  волк в деревне")
	_crew([], home)
	_clear()
	_clock(10.0)
	var at: Vector3 = vil.fire
	at.y = G.world.top(at.x + 4.0, at.z)
	await T.stand(at + Vector3(4, 0.5, 0), 60.0)
	await T.sec(12.0)
	var kid: Person = null
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == vil and q.brain == null and q.state != "sleep":
			if q.kid or kid == null and q.woman:
				kid = q
	if kid and not kid.kid:
		kid.make_kid(0.5)
	T.ok(kid != null, "ребёнок в деревне есть")
	if kid == null:
		return
	var n := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == vil and q.brain == null and Defend.man(q)).size()
	print("    мужчин в деревне: ", n)
	var seen := {}
	var end := false
	for i in 3:
		var c := _beast("wolf", kid.global_position + Vector3(12, 0, 0))
		c.chase(kid)
		T.ok(c.state != "hunt" and c._foe != kid, "ребёнка волк добычей не считает")
		var men := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == vil and Defend.able(q) and Defend.man(q))
		men.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(kid.global_position) < b.global_position.distance_squared_to(kid.global_position))
		if not men.is_empty():
			c.chase(men[0])
		end = await _watch(c, 60.0, seen)
		if seen.has("мужчина fight") or not is_instance_valid(kid):
			break
		print("    волк до людей не добрался, здоровье ", c.hp if is_instance_valid(c) else 0.0, ": ещё раз")
		seen.clear()
	print("    ", seen)
	T.ok(is_instance_valid(kid) and not kid.dead, "ребёнок цел")
	T.ok(end, "волка прогнали или убили: %s" % seen.get("итог", "нет"))
	T.ok(seen.has("мужчина fight") and seen.has("слабый hide") and not seen.has("слабый fight"), "мужчины вышли, ребёнок прятался")
	if end and seen["итог"] == "прогнан":
		_clear()
	await T.sec(8.0)
	T.ok(G.folk.people.all(func(q: Variant) -> bool: return not is_instance_valid(q) or (q as Person).alarm.is_empty()), "все вернулись к делам")


## Записать, открыть заново и прожить несколько секунд. Файл за собой убирает.
func _reload() -> void:
	var dir := Saver.create("Привал", 7)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	Engine.time_scale = 1.0
	P = null
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(7, dir, rules)
	P = G.player
	s = G.folk.squad
	vil = G.folk.villages[vil.id]
	G.opt.tips = false
	_clear()
	G.saver.path = ""
	Saver.erase(dir)
	await T.sec(6.0)


func _tents(at: Vector3) -> int:
	return Array(G.build.structure.near(at, 24.0)).filter(func(id: int) -> bool: return G.build.parts.has(id) and G.build.parts[id].data.has("halt")).size()


func _saved_halt() -> void:
	print("  запись посреди привала")
	_clear()
	P.home = Vector3.INF
	s.depot = Vector3.INF
	await T.stand(home + Vector3(0, 0.3, 0))
	_clock(20.4)
	s.store = {"bread": 12}
	_crew([["м", "wood", "follow"], ["м", "hunt", "log"], ["ж", "cook", "follow"], ["м", "build", "follow"]], home)
	Engine.time_scale = 4.0
	var ready: bool = await T.till(func() -> bool: return s.halt.on() and s.halt.fire() != null and s.halt.done >= 2, 40.0)
	T.ok(ready, "привал стоит")
	_clock(23.4)
	await T.sec(60.0)
	var at := s.halt.at
	var where := {}
	for m: Dictionary in s.mates:
		where[m.name] = s.person(m).global_position
	var parts := _tents(at)
	await _reload()
	T.ok(s.halt.on() and G.flat(s.halt.at - at).length() < 0.2, "после загрузки привал на месте")
	T.ok(s.halt.fire() != null, "костёр горит")
	T.ok(_tents(at) == parts and parts > 0, "шалаши целы: деталей было %d, стало %d" % [parts, _tents(at)])
	T.ok(s.mates.size() == 4 and s.mates.all(func(m: Dictionary) -> bool: return m.has("halt") and s.person(m) != null and s.person(m).global_position.distance_to(where[m.name]) < 14.0), "люди там, где были: " + _all())
	Engine.time_scale = 4.0
	await T.sec(60.0)
	print("    ночью: ", _all())
	T.ok(s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).state == "sleep").size() == 3, "снова спят, один караулит")
	_clock(5.5)
	var risen: bool = await T.till(func() -> bool: return not s.halt.on(), 20.0)
	await T.sec(4.0)
	T.ok(risen and G.fires.near_lit(at, 4.0) == null, "утром снялись, костёр залит")
	T.ok(_tents(at) == 0, "от шалашей ничего не осталось")
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return not m.has("halt") and s.person(m) != null and s.person(m).state != "sleep"), "все на ногах: " + _all())
	Engine.time_scale = 1.0


func _saved_fight() -> void:
	print("  запись посреди боя")
	_clock(10.0)
	await T.stand(home + Vector3(0, 0.3, 0))
	s.depot = home + Vector3(3, 0, -2)
	s.store = {}
	_crew([["м", "guard", "follow"], ["м", "wood", "log"], ["м", "build", "follow"], ["ж", "cook", "follow"]], home)
	await T.sec(6.0)
	var c := _beast("bear", home + Vector3(12, 0, 0))
	c.chase(s.person(s.mates[0]))
	var on: bool = await T.till(func() -> bool: return s.mates.any(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).alarm.get("do", "") == "fight"), 10.0)
	T.ok(on, "бой идёт: " + _all())
	await _reload()
	T.ok(s.mates.size() == 4 and s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).alarm.is_empty()) and G.folk.defend.now.is_empty(), "после загрузки все целы, тревоги нет: " + _all())
	Engine.time_scale = 3.0
	var work: bool = await T.till(func() -> bool: return not s.person(s.mates[1])._steps.is_empty(), 30.0)
	T.ok(work, "рубщик снова рубит")
	Engine.time_scale = 1.0


## Неделя деревни на глазах: звери ходят как обычно, игрок стоит и не помогает.
func _week(k: int) -> void:
	_crew([], home)
	G.fauna._t = 1.0
	var near := G.folk.around(P.global_position, 4)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return G.flat(a.p).distance_to(G.flat(home)) < G.flat(b.p).distance_to(G.flat(home)))
	var v: Dictionary = near[k]
	Ages.hurry(v)
	v.doom = 1e9
	var o: Vector3 = v.p + Vector3(9, 0, 12)
	o.y = G.world.top(o.x, o.z)
	await T.stand(o + Vector3(0, 0.5, 0), 60.0)
	await T.sec(8.0)
	var from := G.sky.time
	var pop := int(v.pop)
	print("  неделя в деревне %s, жителей %d" % [v.name, pop])
	var book: Array = []  # [день, что, причина, номер, возраст]
	var sums := {}
	Kin.spy = func(what: String, w: Dictionary, r: Dictionary) -> void:
		if not is_same(w, v):
			return
		var why := what + (": " + _why(int(r.i), w) if what in ["выбыл", "убавили", "пришёл"] else ": " + str(r.get("why", "")) if what == "умер" else "")
		sums[why] = int(sums.get(why, 0)) + 1
		book.append("%.2f %s №%d %.0f лет" % [G.sky.time, why, int(r.i), Kin.age(r) if r.has("b") else -1.0])
	G.folk.defend.lost.clear()
	G.folk.defend.raids = 0
	var had := [_souls(v), Graves.count(v)]
	Engine.time_scale = 10.0
	var day := 0
	while G.sky.time - from < 7.5:
		await T.sec(5.0)
		P.health = 100.0
		P.food = 100.0
		P.thirst = 100.0
		P.fresh = 100.0
		if G.sky.time - from > day:
			day += 1
			print("      журнал: ", book)
			book.clear()
			print("      войны: ", G.folk.war.wars.map(func(w: Dictionary) -> String: return "%s-%s с %.1f" % [G.folk.villages[w.a].name, G.folk.villages[w.b].name, float(w.since)]))
			print("    день %d, жителей %d, тревог %d, погибли %s" % [day, int(v.pop), G.folk.defend.raids, G.folk.defend.lost])
	Engine.time_scale = 1.0
	Kin.spy = Callable()
	print("    по причинам: ", sums)
	_ledger(v, had, sums)
	# Разорили на войне - люди уходят по праву: здесь смотрим, не тает ли она сама по себе.
	var fled := 0
	for why: String in sums:
		fled += int(sums[why]) if why.contains("war.") or why.contains("fate.") and sums.keys().any(func(o: String) -> bool: return o.contains("war.")) else 0
	T.ok(int(v.pop) + fled >= pop - 1, "деревня не тает: было %d, стало %d, %s" % [pop, int(v.pop), sums])
	var n := G.folk.defend.lost.size()
	T.ok(n <= 2, "за неделю от зверей погибло: %d, тревог %d, жителей было %d, стало %d" % [n, G.folk.defend.raids, pop, int(v.pop)])


## Тридцать дней без игрока: деревни живут по часам, звери там никого не трогают.
func _alone() -> void:
	print("  тридцать дней без игрока")
	_crew([], home)
	G.fauna._t = 1.0
	G.folk.defend.lost.clear()
	var all := G.folk.around(P.global_position, 4).slice(0, 4)
	var pop := []
	for v: Dictionary in all:
		Ages.hurry(v)
		v.last = G.sky.time
		pop.append(int(v.pop))
	for d in 30:
		G.sky.time += 1.0
		P.food = 100.0
		P.thirst = 100.0
		await T.sec(0.4)
	for v: Dictionary in all:
		Ages.owe(v)
		Ages.hurry(v)
	var now := all.map(func(v: Dictionary) -> int: return int(v.pop))
	T.ok(G.folk.defend.lost.is_empty(), "от зверей не погиб никто: %s" % [G.folk.defend.lost])
	T.ok(range(all.size()).all(func(i: int) -> bool: return now[i] >= 3), "деревни живы: было %s, стало %s" % [pop, now])
	var sum := func(list: Array) -> int: return list.reduce(func(x: int, y: int) -> int: return x + y, 0)
	T.ok(sum.call(now) >= sum.call(pop), "в среднем не меньше начального: было %d, стало %d" % [sum.call(pop), sum.call(now)])


## Отчего выбыл или пришёл: по стеку вызовов.
func _why(i: int, v: Dictionary) -> String:
	var path := PackedStringArray()
	for f: Dictionary in get_stack():
		var src := str(f.source).get_file().get_basename()
		if not src in ["run_defend", "kin", "auto"]:
			path.append("%s.%s" % [src, f.function])
	var how := " < ".join(path.slice(0, 4))
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).index == i and is_same((q as Person).village, v) and (q as Person).brain is War.Warrior:
			return ("в своём походе" if ((q as Person).brain as War.Warrior).attack else "в набеге на деревню") + " (" + how + ")"
	return how if how != "" else "сам"


## Набеги при игроке: бьются до трети, тяжелораненые садятся и выживают, после набега обе деревни отдыхают.
func _raids() -> void:
	print("  набеги")
	_crew([], home)
	_clear()
	var F := G.folk
	F.war._tick = 1e9
	F.war.raid = {}
	var near := F.around(vil.p, 4).filter(func(w: Dictionary) -> bool: return w.id != vil.id and not w.get("wild", false))
	var foe: Dictionary = near[0]
	var o: Vector3 = vil.p + Vector3(9, 0, 12)
	o.y = G.world.top(o.x, o.z)
	_clock(10.0)
	await T.stand(o + Vector3(0, 0.5, 0), 60.0)
	for w: Dictionary in [vil, foe]:
		w.doom = 1e9
		Kin.found(w, 9)
	F._people(vil)
	await T.sec(6.0)
	for k in 3:
		_clock(10.0)
		vil.erase("raided")
		foe.erase("raided")
		vil.erase("lord")
		foe.erase("lord")
		var was := [int(vil.pop), int(foe.pop)]
		F.war.declare(foe, vil, "проба")
		F.war.strike(foe, vil)
		if F.war.raid.is_empty():
			T.ok(false, "набег не начался")
			return
		var n := [int(F.war.raid.n), int(F.war.raid.m)]
		var hurt := {}
		var t := 0.0
		var lost := []
		var dead := {}  # кто ушёл жить в другое место, тот не погиб
		Kin.spy = func(what: String, w: Dictionary, r: Dictionary) -> void:
			if what == "умер":
				dead[w.id] = int(dead.get(w.id, 0)) + 1
			if what in ["умер", "выбыл"]:
				lost.append("%s %s %s" % [what, w.get("name", "?"), r.get("i", "-")])
		Engine.time_scale = 2.0
		while not F.war.raid.is_empty() and t < 230.0:
			await T.sec(1.0)
			t += 1.0
			for q in F.people:
				if is_instance_valid(q) and q.brain is War.Warrior and (q.brain as War.Warrior).down:
					hurt[q.get_instance_id()] = true
		T.ok(F.war.raid.is_empty(), "набег %d кончился за %d с, шло %d против %d, тяжелораненых %d" % [k + 1, t, n[0], n[1], hurt.size()])
		Kin.spy = Callable()
		print("    убыли: %s, погибло в бою по счёту набега %s" % [lost, F.war.raid.get("dead", "набег кончен")])
		T.ok(dead.values().all(func(c: int) -> bool: return c <= 1), "погибло не больше одного с каждой стороны: %s, было %s, стало %s" % [dead, was, [int(vil.pop), int(foe.pop)]])
		T.ok(not War.rested(vil) and not War.rested(foe), "обе отдыхают")
		await T.sec(20.0)
		T.ok(F.people.all(func(q: Variant) -> bool: return not is_instance_valid(q) or (q as Person).guest or (q as Person).village != vil or not (q as Person).brain is War.Warrior), "защитники снова живут обычной жизнью")
	while Kin.size(vil) > 4 and not (vil.get("kin", []) as Array).is_empty():
		Kin.leave(vil, int(vil.kin[-1].i))
	if Kin.size(vil) > 4:
		vil.mob = {"m": maxi(0, 4 - (vil.kin as Array).size()), "w": 0}  # в городе не все поимённо
		vil.pop = Kin.size(vil)
	vil.erase("raided")
	F.war.declare(foe, vil, "проба")
	F.war.strike(foe, vil)
	T.ok(F.war.raid.is_empty() and not F.war.at_war(foe, vil) and int(vil.pop) == 4, "на четверых не нападают: дань и мир, людей %d, набег %s, война %s" % [int(vil.pop), not F.war.raid.is_empty(), F.war.at_war(foe, vil)])
	Engine.time_scale = 1.0


## Валят дерево, а на его пути стоят люди: свои валят в другую сторону, а от чужого отбегают.
func _timber() -> void:
	print("  дерево на людей")
	_clear()
	_clock(10.0)
	for folk: bool in [false, true]:
		await T.stand(home + Vector3(0, 0.3, 0))
		await T.sec(2.0)
		var it := {}
		for k: Vector2i in G.flora._near:
			for o: Dictionary in G.flora._near[k].items:
				var d: Dictionary = FloraDefs.LIST[o.k]
				if d.t == "tree" and float(d.len) > 4.0 and not G.flora.gone.has(o.id) and (it.is_empty() or G.flat(o.p).distance_to(G.flat(home)) < G.flat(it.p).distance_to(G.flat(home))):
					it = o
		T.ok(not it.is_empty(), "дерево нашлось")
		if it.is_empty():
			return
		var dir := Vector3.RIGHT
		_crew([["м", "wood", "stay"], ["м", "hunt", "stay"], ["ж", "cook", "stay"]], it.p)
		for i in 3:
			var p: Vector3 = it.p + dir * (2.0 + i * 1.6)
			p.y = G.world.top(p.x, p.z)
			s.mates[i].at = G.arr(p)
			s.mates[i].post = G.arr(p)
		await T.stand(it.p + Vector3(-9, 0.5, 6))
		await T.sec(3.0)
		if folk:
			var man := s.person(s.mates[0])
			var n := 0
			while not G.flora.gone.has(it.id) and n < 14:
				n += 1
				G.flora.chop(it, it.p - dir * 0.9 if n % 2 else man.global_position, 60.0, true)
				await T.sec(1.0)
			T.ok(G.flora.gone.has(it.id), "дерево свалили, ждали ударов: %d" % n)
		else:
			G.flora.fell(it, dir, false)
		await T.sec(9.0)
		T.ok(s.mates.size() == 3 and s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).hp > 50.0), "%s: никого не придавило, %s" % ["валят свои" if folk else "валит игрок", _all()])


func _souls(v: Dictionary) -> int:
	return int(v.pop) + (v.get("kids", []) as Array).size()


## Сверка с кладбищем: было + родились + пришли - ушли - могилы = стало. had - [жителей с детьми, похороненных] в начале.
func _ledger(v: Dictionary, had: Array, sums: Dictionary) -> void:
	var n := func(what: String) -> int:
		var out := 0
		for k: String in sums:
			out += int(sums[k]) if k.begins_with(what) else 0
		return out
	var dead := Graves.count(v) - int(had[1])
	var due: int = int(had[0]) + n.call("родился") + n.call("пришёл") - n.call("выбыл") - n.call("убавили") - dead
	T.ok(dead == n.call("умер") and due == _souls(v), "сходится с кладбищем: было %d, родились %d, пришли %d, ушли %d, могил %d, стало %d" % [had[0], n.call("родился"), n.call("пришёл"), n.call("выбыл") + n.call("убавили"), dead, _souls(v)])
	print("    на крестах: ", (Graves.book(v).list as Array).filter(func(e: Dictionary) -> bool: return not e.get("old", false)).map(func(e: Dictionary) -> String: return Graves.text(e).replace("\n", ", ")))
