extends RefCounted
## «Не могу приказать кому-то из отряда сесть на вёсла отдельно» (Сергей 01.01). Приказы в шлюпке поимённо. Буквы: o - одному на вёсла,
## другому сидеть без них, пересадка с обменом, один сошёл, а остальные сидят; кнопками на самом человеке и на экране отряда,
## g - на сидящего в шлюпке можно посмотреть и приказать ему, стоя в ней и сидя, r - запись и загрузка с двумя шлюпками: каждый снова
## на своём месте и при своём приказе, c - три шлюпки идут друг за другом, l - и когда стояли гуськом, одна другой поперёк пути, p - плот
## только у одной, и садятся на него, когда в лодках мест нет, s - кадры экрана отряда (нужен экран).
const A := preload("res://tests/run_asked.gd")

var T: Node
var P: Player
var by: RefCounted
var coast: Array


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	P = G.player
	P.spared = true
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.till(func() -> bool: return P._landing == 0.0, 20.0)
	by = A.new()
	coast = by._coast(t, P)
	if coast.is_empty():
		print("    берега с глубиной рядом нет")
		return
	await t.put((coast[0] as Vector3) + Vector3(0, 0.4, 0) - (coast[2] as Vector3) * 2.0)
	await t.sec(6.0)
	var a := OS.get_cmdline_user_args()
	for c: String in a[3] if a.size() > 3 else "ogrpcl":
		print("--- ", c)
		await call("_" + c)


func _crew(n: int) -> Squad:
	var s: Squad = await by._crew(T, (coast[0] as Vector3) - (coast[2] as Vector3) * 3.0, n)
	var names := ["Иван", "Пётр", "Олег", "Фома", "Яков", "Савва", "Гурий", "Лука", "Тихон", "Прохор", "Ефим", "Кузьма", "Назар", "Демьян", "Остап", "Игнат"]
	for i in s.mates.size():
		s.mates[i].name = names[i]
	return s


## Лодки рядом у берега, как их ставит отряд: вдоль него, борт о борт с просветом. line - гуськом в сторону моря, одна другой поперёк пути.
func _boats(n: int, line := false) -> Array:
	var out: Vector3 = coast[2]
	var step := out * 4.2 if line else out.cross(Vector3.UP) * 6.4
	var list := []
	for i in n:
		var p: Vector3 = (coast[1] as Vector3) + step * i
		# Берег неровный: каждую - туда, где ей хватает воды.
		for k in 12:
			if Pilot.depth(p) < 0.8:
				p += out * 0.7
		list.append(by._spawn_boat(Vector3(p.x, coast[1].y, p.z), out))
	await T.sec(2.0)
	return list


func _away(list: Array) -> void:
	for o: Variant in list:
		if is_instance_valid(o):
			o.lost = true
			o.queue_free()
	await T.sec(0.6)


## Какие кнопки сейчас на этом человеке.
func _acts(s: Squad, m: Dictionary) -> Array:
	var q := s.person(m)
	if q == null:
		return []
	var a := P.acts
	a.list.clear()
	(q.brain as Mate).options(a, q)
	return a.list.duplicate()


func _names(l: Array) -> Array:
	return l.map(func(e: Dictionary) -> String: return e.n)


## Нажать кнопку на человеке.
func _press(s: Squad, m: Dictionary, n: String) -> bool:
	for e: Dictionary in _acts(s, m):
		if e.n == n:
			e.fn.call()
			return true
	return false


## Нажать кнопку на экране отряда для этих людей.
func _tap(pick: Array, n: String) -> bool:
	SquadScreen._topic.land = "water"
	if G.hud.screen == null or not G.hud.screen is SquadScreen:
		G.hud.open("squad")
		await T.sec(0.2)
	var x := G.hud.screen as SquadScreen
	x._choose(pick.duplicate())
	var hit := false
	for b: Node in x._box.find_children("*", "Button", true, false):
		if not hit and not b.is_queued_for_deletion() and not b.get_parent().is_queued_for_deletion() and (b as Button).text == n:
			hit = true
			(b as Button).pressed.emit()
	G.hud.close()
	return hit


func _all_in(r: Rowers, n: int, secs := 70.0) -> bool:
	return await T.till(func() -> bool: return r.men.size() >= n and r._in.all(func(b: bool) -> bool: return b), secs)


func _seat(r: Rowers, m: Dictionary) -> Dictionary:
	var i := r.index(m)
	return r._place[r._sit[i]] if i >= 0 else {"row": -9, "on": null}


## Кто за это время грёб.
func _pull(s: Squad, secs: float) -> Array:
	var got := {}
	var till := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < till:
		await T.sec(0.1)
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and (q.brain as Mate).task == "row":
				got[m.name] = true
	return got.keys()


func _o() -> void:
	var v: Vehicle = (await _boats(1))[0]
	var s: Squad = await _crew(3)
	var r := s.rowers
	var a: Dictionary = s.mates[0]
	var b: Dictionary = s.mates[1]
	var c: Dictionary = s.mates[2]
	print("    на берегу у шлюпки кнопки: ", _names(_acts(s, a)))
	T.ok(_press(s, a, "На вёсла"), "на человеке у шлюпки есть «На вёсла»")
	T.ok(await _all_in(r, 1), "он пошёл и сел: в шлюпке %d" % r.men.size())
	T.ok(r.men.size() == 1 and int(_seat(r, a).row) >= 0, "один, и сразу к веслу: пара %d" % int(_seat(r, a).row))
	T.ok(await _tap([b, c], "Сидеть без вёсел"), "на экране отряда двоим велено сидеть без вёсел")
	await _all_in(r, 3)
	print("    места: ", r._place.map(func(e: Dictionary) -> int: return int(e.row)), " сидят на ", r._sit)
	var seats := [r.men.size()] + r._sit
	await T.sec(3.0)
	T.ok(r.men.size() == 3 and seats == [r.men.size()] + r._sit, "сидят, и сами за вёсла не пересели: %s" % str(r._sit))
	var from := v.global_position
	var out: Vector3 = coast[2]
	print("    ", r.row_to(from + out * 30.0))
	var who: Array = await _pull(s, 8.0)
	T.ok(who == ["Иван"] and G.flat(v.global_position - from).length() > 1.5, "гребёт один Иван: %s, прошли %.1f м" % [who, G.flat(v.global_position - from).length()])
	# Поменялись: теперь гребёт другой.
	T.ok(_press(s, b, "На вёсла") and _press(s, a, "Сидеть без вёсел"), "поменялись: Петру на вёсла, Ивану отдыхать")
	await T.sec(3.0)
	who = await _pull(s, 6.0)
	T.ok(who == ["Пётр"], "гребёт один Пётр: %s" % str(who))
	r.rest()
	# Далеко от берега не сойти, и никто в воду не прыгает.
	await T.till(func() -> bool: return Boarding.landing(v.global_position, 14.0, 0.6) == Vector3.INF or r.to == Vector3.INF, 1.0)
	if Boarding.landing(v.global_position, 14.0, 0.6) != Vector3.INF:
		r.row_to(v.global_position + out * 30.0)
		await T.till(func() -> bool: return Boarding.landing(v.global_position, 14.0, 0.6) == Vector3.INF, 60.0)
		r.rest()
	_press(s, c, "Сойти на берег")
	await T.sec(2.0)
	T.ok(r.men.size() == 3, "до берега далеко: Олег остался в шлюпке, всего %d" % r.men.size())
	# Назад к берегу и ссадить одного.
	r.row_to(coast[1])
	await T.till(func() -> bool: return r.to == Vector3.INF, 90.0)
	await T.sec(1.0)
	print("    у берега, глубина %.2f" % Pilot.depth(v.global_position))
	T.ok(_press(s, c, "Сойти на берег"), "велено сойти одному")
	await T.till(func() -> bool: return s.person(c) != null and s.person(c).boarding == null and r.index(c) < 0, 30.0)
	await T.sec(4.0)
	T.ok(r.men.size() == 2 and r.index(c) < 0 and Pilot.depth(s.person(c).global_position) < 0.6, "Олег на берегу (глубина под ним %.2f), остальные сидят: %d" % [Pilot.depth(s.person(c).global_position), r.men.size()])
	r.quit(true)
	await T.sec(3.0)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return not m.has("oar") and not m.has("hull")), "сошли - прежние приказы забыты")
	await _swap(v)
	await _away([v])


## Полная шлюпка: за вёслами сидят те, кому всё равно, и уступают тому, кому велено.
func _swap(v: Vehicle) -> void:
	v.global_position = coast[1]
	v.linear_velocity = Vector3.ZERO
	await T.put((coast[0] as Vector3) + Vector3(0, 0.4, 0) - (coast[2] as Vector3) * 2.0)
	var s: Squad = await _crew(6)
	s.rowers = Rowers.new(s)
	var r := s.rowers
	r.v = v
	var n := r.places().size() - 1  # одно место за игроком
	var oars := r._place.filter(func(e: Dictionary) -> bool: return int(e.row) >= 0).size()
	print("    мест %d, у вёсел %d" % [n + 1, oars])
	s.mates.resize(mini(n, 6))
	print("    ", r.embark(s.mates.duplicate()))
	await _all_in(r, s.mates.size())
	var idle := s.mates.filter(func(m: Dictionary) -> bool: return int(_seat(r, m).row) < 0)
	if idle.is_empty():
		T.ok(false, "без вёсел никто не сидит: проверять обмен не на ком")
		return
	var a: Dictionary = idle[0]
	T.ok(_press(s, a, "На вёсла"), "%s сидит без вёсел, велено грести" % a.name)
	await T.sec(2.5)
	T.ok(int(_seat(r, a).row) >= 0 and r.men.size() == s.mates.size(), "сел за вёсла, а кто там был, тот на его месте: %s" % str(r._sit))
	T.ok(range(r._sit.size()).all(func(i: int) -> bool: return r._sit.count(r._sit[i]) == 1), "двоих на одном месте нет")
	# Велено всем, кого вместят вёсла; лишнему - честный отказ.
	for m: Dictionary in s.mates:
		if r.men.filter(func(e: Dictionary) -> bool: return e.get("oar", "") == "row").size() < oars:
			await _tap([m], "На вёсла")
	var rest := s.mates.filter(func(m: Dictionary) -> bool: return m.get("oar", "") != "row")
	T.ok(s.mates.size() - rest.size() == oars and s.mates.all(func(m: Dictionary) -> bool: return m.get("oar", "") != "row" or int(_seat(r, m).row) >= 0), "велено грести %d, все у вёсел" % (s.mates.size() - rest.size()))
	if not rest.is_empty():
		var was := r._sit.duplicate()
		await _tap([rest[0]], "На вёсла")
		await T.sec(1.5)
		T.ok(r._sit == was and rest[0].get("oar", "") != "row", "вёсла заняты теми, кому велено: %s остался, где был" % rest[0].name)
	r.quit(true)
	await T.sec(4.0)


func _g() -> void:
	var v: Vehicle = (await _boats(1))[0]
	var s: Squad = await _crew(2)
	var r := s.rowers
	r.embark(s.mates.duplicate())
	await _all_in(r, 2)
	var m: Dictionary = s.mates[0]
	var q := s.person(m)
	P.deck = v
	P.global_position = v.global_transform * Vector3(0, 0.9, 1.2)
	P._seen_at = Vector3.INF
	await T.sec(1.5)
	await T.aim(q.global_position + Vector3(0, 0.75, 0))
	await T.sec(0.4)
	print("    стоя: ", P.acts.label.replace("\n", " | "), " ", _names(P.acts.list))
	T.ok("Сидеть без вёсел" in _names(P.acts.list) and "Сойти на берег" in _names(P.acts.list), "смотрю на гребца, стоя в шлюпке: приказы на кнопках")
	await T.shot("oar_look")
	# Сидя за румпелем или на банке.
	var bench: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") == "thwart" and (bench == null or p.xf.origin.z > bench.xf.origin.z):
			bench = p
	v.board(v.piece_at(v.shape_owner_get_shape_index(bench.owner_id, 0)))
	await T.sec(1.5)
	# Сидя, голову поворачивают от носа лодки, а не от севера.
	for i in 4:
		var d := q.global_position + Vector3(0, 0.75, 0) - P.eye()
		P.yaw += angle_difference(atan2(-P.look().x, -P.look().z), atan2(-d.x, -d.z))
		P.pitch = asin(clampf(d.normalized().y, -1, 1))
		await T.sec(0.2)
	await T.sec(0.3)
	var l := _names(P.acts.list)
	var to := q.global_position + Vector3(0, 0.75, 0) - P.eye()
	print("    до него %.2f м, взгляд мимо на %.2f рад, сидит %s, место игрока %s" % [to.length(), to.angle_to(P.look()), q.state, r._me()], " места ", r._sit, r._place.map(func(e: Dictionary) -> Array: return [e.at, e.row]))
	print("    сидя: ", P.acts.label.replace("\n", " | "), " ", l, " места ", P.acts.face)
	T.ok("Сидеть без вёсел" in l and "Встать" in l, "и сидя в ней: приказ и «Встать» рядом")
	T.ok(P.acts.face.is_empty() or int(P.acts.face[0]) < 0 or not P.acts.list[P.acts.face[0]].n in ["Сидеть без вёсел", "На вёсла", "Сойти на берег"], "но не на главной кнопке")
	await T.shot("oar_look_sit")
	for e: Dictionary in P.acts.list.duplicate():
		if e.n == "Сидеть без вёсел":
			e.fn.call()
	await T.sec(1.2)
	T.ok(m.get("oar", "") == "sit", "нажал - приказ дошёл")
	P.leave_vehicle()
	await T.put((coast[0] as Vector3) + Vector3(0, 0.4, 0) - (coast[2] as Vector3) * 2.0)
	r.quit(true)
	await T.sec(2.0)
	await _away([v])


func _c() -> void:
	await _trip(false)


func _l() -> void:
	await _trip(true)


func _trip(line: bool) -> void:
	await T.put((coast[0] as Vector3) + Vector3(0, 0.4, 0) - (coast[2] as Vector3) * 2.0)
	var s: Squad = await _crew(4)
	if not s.has_method("teams"):
		T.ok(false, "у отряда только две шлюпки: списка их нет")
		return
	s.rowers = Rowers.new(s)
	var boats := await _boats(3, line)
	var r := s.rowers
	r.v = boats[0]
	for i in [1, 2]:
		var e: Rowers = s.call("another")
		e.v = boats[i]
	var all: Array = s.call("teams")
	T.ok(all.size() == 3 and s.consort == all[1], "шлюпок у отряда %d, вторая - прежняя consort" % all.size())
	print("    ", r.embark(s.mates.duplicate()))
	for e: Rowers in all:
		await _all_in(e, 1)
	print("    людей по шлюпкам: ", all.map(func(e: Rowers) -> int: return e.men.size()))
	T.ok(all.all(func(e: Rowers) -> bool: return e.men.size() >= 1 and e.rowed()), "в каждой есть гребец")
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return all.filter(func(e: Rowers) -> bool: return e.index(m) >= 0).size() == 1), "и каждый сидит в одной")
	await T.till(func() -> bool: return all.all(func(e: Rowers) -> bool: return e._in.all(func(b: bool) -> bool: return b)), 60.0)
	var out: Vector3 = coast[2]
	var was := boats.map(func(o: Vehicle) -> Vector3: return o.global_position)
	print("    ", r.row_to(boats[0].global_position + out * 60.0))
	for i in 20:
		await T.till(func() -> bool: return r.to == Vector3.INF, 8.0)
		print("      ", range(3).map(func(k: int) -> String: return "%s ход %.1f рук %d %s" % [boats[k].global_position.snappedf(0.1), boats[k].linear_velocity.length(), boats[k]._hands.size(), "стоит" if all[k].to == Vector3.INF else "до цели %.0f" % G.flat(all[k].to - boats[k].global_position).length()]))
		if r.to == Vector3.INF:
			break
	# По одному гребцу против двух у первой: отстают, но догоняют.
	await T.till(func() -> bool: return G.flat(boats[1].global_position - boats[0].global_position).length() < 20.0 and G.flat(boats[2].global_position - boats[1].global_position).length() < 20.0, 60.0)
	var gap := [G.flat(boats[1].global_position - boats[0].global_position).length(), G.flat(boats[2].global_position - boats[1].global_position).length()]
	var went := range(3).map(func(i: int) -> float: return snappedf(G.flat(boats[i].global_position - was[i]).length(), 0.1))
	T.ok(float(gap[0]) < 24.0 and float(gap[1]) < 24.0 and went.min() > 20.0, "идут друг за другом: между ними %.0f и %.0f м, прошли %s" % [gap[0], gap[1], went])
	print("    ", r.quit())
	await T.till(func() -> bool: return all.all(func(e: Rowers) -> bool: return e.men.is_empty()), 240.0)
	T.ok(all.all(func(e: Rowers) -> bool: return e.men.is_empty()), "все пристали и сошли: %s" % str(all.map(func(e: Rowers) -> int: return e.men.size())))
	await _away(boats)


## Кому велено на вёсла этой, того во вторую не уводят; на плот - только кому не хватило мест в лодках.
func _p() -> void:
	var out: Vector3 = coast[2]
	await T.put((coast[0] as Vector3) + Vector3(0, 0.4, 0) - out * 2.0)
	var boats := await _boats(2)
	var logs := []
	for i in 6:
		logs.append({"id": "log", "n": 1, "l": 4.2})
	var raft := Rafting.launch(logs, Transform3D(Basis(Vector3.UP, (boats[0] as Vehicle).global_rotation.y), (coast[1] as Vector3) + out * 13.0 + Vector3(0, 0.1, 0)))
	await T.sec(1.0)
	var s: Squad = await _crew(12)
	if not s.has_method("teams"):
		T.ok(false, "у отряда только две шлюпки: списка их нет")
		return
	s.rowers = Rowers.new(s)
	var r := s.rowers
	r.v = boats[0]
	s.consort.v = boats[1]
	s.mates[11].oar = "row"
	print("    ", r.embark(s.mates.duplicate()))
	var room := [r.room(true), s.consort.room(true)]
	var onto := [r, s.consort].map(func(e: Rowers) -> int: return range(e.men.size()).filter(func(i: int) -> bool: return e._place[e._sit[i]].on == raft).size())
	print("    в первой %d, во второй %d, из них на плоту %s, свободно %s, на берегу %d" % [r.men.size(), s.consort.men.size(), onto, room, r._more.size()])
	T.ok(r.index(s.mates[11]) >= 0 and int(_seat(r, s.mates[11]).row) >= 0, "кому велено на вёсла первой, тот в ней и у весла")
	T.ok(room == [0, 0] and int(onto[0]) > 0 and int(onto[1]) == 0, "сперва заняты обе лодки, лишние на плоту")
	T.ok(r.raft == raft and s.consort._raft_near() == null, "плот ведёт одна шлюпка, вторая его не берёт")
	r.quit(true)
	s.consort.quit(true)
	await T.sec(2.0)
	await _away(boats + [raft])


func _r() -> void:
	await T.put((coast[0] as Vector3) + Vector3(0, 0.4, 0) - (coast[2] as Vector3) * 2.0)
	var boats := await _boats(2)
	var s: Squad = await _crew(5)
	s.rowers = Rowers.new(s)
	var r := s.rowers
	r.v = boats[0]
	var two: Array = s.mates.slice(3)
	s.consort.v = boats[1]
	s.consort.embark(two)
	r.embark(s.mates.slice(0, 3))
	await _all_in(r, 3)
	await _all_in(s.consort, 2)
	await _tap([s.mates[0]], "На вёсла")
	await _tap([s.mates[1], s.mates[4]], "Сидеть без вёсел")
	await T.sec(4.0)
	var look := func(q: Squad) -> Dictionary:
		var out := {}
		for e: Rowers in [q.rowers, q.consort]:
			for i in e.men.size():
				out[e.men[i].name] = [0 if e == q.rowers else 1, int(e._place[e._sit[i]].row) >= 0, str(e.men[i].get("oar", ""))]
		return out
	var was: Dictionary = look.call(s)
	print("    до записи: ", was)
	T.ok(was.size() == 5 and was["Иван"][2] == "row" and was["Пётр"][2] == "sit" and was["Яков"][2] == "sit", "приказы розданы")
	var dir := Saver.create("Вёсла", G.seed_value)
	var seed_v := G.seed_value
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(seed_v, dir, rules)
	P = G.player
	P.spared = true
	G.saver.path = ""
	Saver.erase(dir)
	s = G.folk.squad
	await T.till(func() -> bool: return s.rowers.men.size() + s.consort.men.size() >= 5 and (s.rowers._in + s.consort._in).all(func(b: bool) -> bool: return b), 40.0)
	await T.sec(3.0)
	var now: Dictionary = look.call(s)
	print("    после:     ", now)
	T.ok(was == now, "все в тех же шлюпках, у тех же вёсел и при своих приказах")
	T.ok(s.rowers.v != s.consort.v and is_instance_valid(s.consort.v), "шлюпки у них разные")
	s.rowers.row_to(s.rowers.v.global_position + (coast[2] as Vector3) * 30.0)
	var who: Array = await _pull(s, 12.0)
	T.ok("Иван" in who and not "Пётр" in who and not "Яков" in who, "гребут те, кому велено: %s" % str(who))
	s.rowers.quit(true)


func _s() -> void:
	var v: Vehicle = (await _boats(1))[0]
	var s: Squad = await _crew(5)
	s.mates[1].name = "Афанасий-Долгополый"
	s.mates[2].name = "Преображенский"
	SquadScreen._topic.land = "water"
	G.hud.open("squad")
	await T.sec(0.6)
	await T.shot("oars_none")
	G.hud.close()
	s.rowers.embark(s.mates.slice(0, 4))
	await _all_in(s.rowers, 4)
	await _tap([s.mates[1]], "Сидеть без вёсел")
	G.hud.open("squad")
	await T.sec(0.3)
	(G.hud.screen as SquadScreen)._choose(s.mates.slice(0, 3))
	await T.sec(0.5)
	await T.shot("oars_four")
	var x := G.hud.screen as SquadScreen
	print("    высота вкладки %d, окна %d, ширина %d из %d" % [int(x._box.size.y), int((x._box.get_parent() as Control).size.y), int(x._box.size.x), int((x._box.get_parent() as Control).size.x)])
	G.hud.close()
	await T.put(v.global_transform * Vector3(-3.0, 1.2, 0.5))
	s.rowers.quit(true)
	await T.sec(3.0)
	await _away([v])
