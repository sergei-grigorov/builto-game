extends RefCounted
## Прорубил борт. m - матрос на глазах, f - то же, а вода уже в трюме, n - матрос без свидетелей, c - капитан: первый и второй раз, u - капитан, никто не видел,
## l - законное: дыра над водой, доска на замену, свой мешок, старая рана, стапель, «Пустить ко дну», e - староста и своё судно деревни,
## x - чужая деревня, w - вражеское судно и награда дома, p - судно соседей: судят и дома, k - общее правило: кража, кровь, пожар, g - ядро, o - своё без людей, s - запись,
## h - чужая команда слышит, кричит, гонит вора багром, затыкает дыру мешком и откачивает воду; обшивку голыми руками не снять.

var T: Node
var O: RefCounted
var M: RefCounted
var K: Culprit
var P: Player
var H: Hole
var vil: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	O = load("res://tests/run_order.gd").new()
	M = load("res://tests/run_mate_me.gd").new()
	O.Y = Y
	M.Y = Y
	M.O = O
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	P = G.player
	K = G.folk.culprit
	H = G.folk.hole
	vil = G.folk.around(P.global_position, 3)[0]
	O.vil = vil
	M.vil = vil
	M.K = K
	G.fauna._t = 1e9
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "mfnculexwpkgosh"
	for k: String in only:
		print("--- ", k)
		G.sky.time = floorf(G.sky.time) + 1.40
		Engine.time_scale = 1.0
		P.health = 100.0
		P.food = 100.0
		P.thirst = 100.0
		t.give("axe_iron", 1)
		await call("_" + k)
		await _clean()


func _clean() -> void:
	Engine.time_scale = 1.0
	K.clear()
	K.cases.clear()
	K.book.clear()
	H.list.clear()
	H._later.clear()
	# У всех рейсов проверки один номер: без этого следующему достались бы люди прежнего, которых уже нет.
	for id: Variant in G.folk.harbor._men.keys():
		for q: Variant in G.folk.harbor._men[id]:
			if is_instance_valid(q):
				G.folk.people.erase(q)
				(q as Person).queue_free()
	G.folk.harbor._men.clear()
	G.folk.harbor.trips.clear()
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates.duplicate():
			var q := s.person(m)
			if q:
				G.folk.people.erase(q)
				q.queue_free()
		s.mates.clear()
		s.court.slips.clear()
		s.court.moods.clear()
		s.court.mutiny.snap = {}
		s.breaker = Breaker.new(s)
		s.vessel = null
	for q: Variant in G.folk.people.duplicate():
		if is_instance_valid(q) and (q as Person).has_meta("hand"):
			G.folk.people.erase(q)
			(q as Person).queue_free()
	for n: Node in G.game.vehicles.get_children():
		(n as Vehicle).lost = true
		n.queue_free()
	await T.sec(0.6)


## Доска борта у середины судна: deep - ниже воды, иначе над ней.
func _plank(v: Vehicle, deep: bool) -> Vector3:
	var best := Vector3.INF
	var bd := 1e9
	for p in v.parts:
		if p.data.get("form", "") != "skin" or int(p.data.side) == 0:
			continue
		var at: Vector3 = v.global_transform * p.xf.origin
		var d := G.water.level(at) - at.y
		if deep and (d < 0.25 or d > 1.3) or not deep and (d > -0.95 or d < -2.1):
			continue
		var x := absf(p.xf.origin.z)
		if x < bd:
			bd = x
			best = at
	return best


## Рубит по-настоящему: удар по доске и дыра насквозь.
func _hack(v: Vehicle, deep := true, at := Vector3.INF) -> Vector3:
	at = at if at != Vector3.INF else _plank(v, deep)
	var best: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") in ["skin", "inner"] and (best == null or (v.global_transform * p.xf.origin).distance_to(at) < (v.global_transform * best.xf.origin).distance_to(at)):
			best = p
	P.acts.hit = {"position": at}
	P.acts._wrong(best)
	Breaker.hole(v, v.global_transform.affine_inverse() * at, 0.3)
	return at


func _seen(men: Array, on: bool) -> void:
	for q: Person in men:
		if on:
			q.remove_meta("nods")
		else:
			q.set_meta("nods", true)
	for n in men.size() * 8 if on else 0:
		var q: Person = men[n / 8]
		for i in [n % 8]:
			var d := Vector3(cos(i * 0.8), 0, sin(i * 0.8)) * 1.4
			P.global_position = q.global_position + d + Vector3(0, 0.3, 0)
			P.reset_physics_interpolation()
			P.camera.global_position = P.global_position + Vector3(0, 1.6, 0)  # глаза обычно догоняют тело только к следующему кадру
			q._yaw = atan2(-d.x, -d.z)
			if K.witness(men, Culprit.EYES * 1.6) != null:
				return


func _hands(tr: Dictionary) -> Array:
	return K._men(K.crew())


# --- матрос


func _m() -> void:
	var tr: Dictionary = await M.ship(T)
	var v: Vehicle = tr.ship
	T.ok(Hole.judge(v) == "trip", "матрос отвечает перед капитаном")
	# Над водой - прежняя мелочь, не тяжкое.
	for i in 12:
		await T.sec(1.0)
		_seen(_hands(tr), true)
		if K.witness(_hands(tr), Culprit.EYES * 1.6) != null:
			break
	print("    видит: ", K.witness(_hands(tr), Culprit.EYES * 1.6))
	_hack(v, false)
	print("    сразу: дел ", K.cases, " folk ", v.folk, " видит ", K.witness(_hands(tr), Culprit.EYES * 1.6), " записано ", H.list.size(), " доска ", _plank(v, false))
	for i in 4:
		await T.sec(1.0)
		print("    ", i, " дел ", K.cases.size(), " разговор ", K.talk.get("stage", "-"), " имя ", K.book, " держат ", K.me.get("held", {}).get("what", "-"), " дыры ", H.list.map(func(r: Dictionary) -> Array: return r.open.map(func(l: Dictionary) -> String: return "%d.%d.%d y %.2f вода %.2f" % [l.i, l.side, l.j, (v.global_transform * v.bilge.keel_piece.xf * (l.at as Vector3)).y, G.water.level(v.global_transform * v.bilge.keel_piece.xf * (l.at as Vector3))])))
	var o: Dictionary = K._open("4242", "break") if K.talk.is_empty() else K.talk.case
	T.ok(not o.is_empty() and not o.get("hole", false) and K.me.is_empty(), "дыра над водой - обычная порча: %s" % [o])
	K.clear()
	K.cases.clear()
	H.list.clear()
	_seen(_hands(tr), true)
	_hack(v)
	var got: bool = await T.till(func() -> bool: return not K.me.is_empty(), 25.0)
	T.ok(got and K.me.held.k == "break", "на глазах прорубил до воды - схватили сразу: %s" % [K.me.get("held", {}).get("what", "-")])
	T.ok(int(K.me.get("held", {}).get("days", 0)) >= 2, "тяжкое: дней %d" % int(K.me.get("held", {}).get("days", 0)))


func _f() -> void:
	var tr: Dictionary = await M.ship(T)
	var v: Vehicle = tr.ship
	_seen(_hands(tr), true)
	_hack(v)
	v.flood(0.25)
	var got: bool = await T.till(func() -> bool: return not K.me.is_empty(), 25.0)
	T.ok(got and K.me.held.what in ["cast", "jail"], "вода в трюме - высадка или острог: %s" % [K.me.get("held", {}).get("what", "-")])


func _n() -> void:
	var tr: Dictionary = await M.ship(T)
	var v: Vehicle = tr.ship
	var men := _hands(tr)
	# Топора нет - на него и не думают.
	for i in P.bag.slots.size():
		P.bag.slots[i] = {}
	P.bag.left = {}
	K.book["4242"] = [G.sky.time, G.sky.time, G.sky.time]
	_seen(men, false)
	_hack(v)
	await T.sec(20.0)
	T.ok(K.cases.is_empty() and K.talk.is_empty() and K.me.is_empty(), "без топора не обвиняют")
	H.list.clear()
	T.give("axe_iron", 1)
	_seen(men, false)
	var at := _hack(v)
	P.global_position = v.global_transform * (Mate.on_deck(v, v.global_transform.affine_inverse() * at * Vector3(0, 0, 1)) + Vector3(0, 0.4, 0))
	var asked: bool = await T.till(func() -> bool: return K.talk.get("stage", "") == "ask" or not K.me.is_empty(), 90.0)
	if not asked:
		print("    дыры ", H.list.map(func(r: Dictionary) -> Array: return [r.t, r.wets if r.has("wets") else 0, r.heard, r.done, r.saw, r.open.size(), r.water]), " вода ", v.water, " дел ", K.cases, " разговор ", K.talk.get("stage", "-"))
	T.ok(asked and K.talk.get("case", {}).get("hole", false) and K.talk.case.saw == "", "нашли по щепе и спрашивают: %s" % [K.talk.get("case", {})])


# --- капитан


func _captain() -> Array:
	G.folk.squad.mates.clear()
	var got: Array = await O.ship(T)
	return got


func _persons(s: Squad) -> Array:
	return s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Variant) -> bool: return q != null)


func _c() -> void:
	var got: Array = await _captain()
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	T.ok(Hole.judge(v) == "crew", "капитан отвечает перед командой: людей %d" % s.mates.size())
	var was := s.court.air()
	Hold.put(v, "cloth", 30)
	_seen(_persons(s), true)
	_hack(v)
	await T.sec(6.0)
	T.ok(s.court.slips.is_empty(), "сперва дают закрыть")
	v.flood(0.02)
	await T.till(func() -> bool: return not s.court.slips.is_empty(), 40.0)
	T.ok(s.court.slips.size() == 1 and s.court.air() < was - 0.2 and s.court.mutiny.snap.is_empty(), "первый раз спросили: дух %.2f, был %.2f, %s" % [s.court.air(), was, s.court.book[0].text if not s.court.book.is_empty() else "-"])
	var fixed: bool = await T.till(func() -> bool: return not s.mend.leaks.any(func(l: Dictionary) -> bool: return l.low and not l.bag), 90.0)
	T.ok(fixed, "команда заткнула течь сама")
	_seen(_persons(s), true)
	v.flood(0.02)
	_hack(v)
	await T.till(func() -> bool: return not s.court.mutiny.snap.is_empty() or Brig.holds(), 45.0)
	T.ok(s.court.mutiny.snap.get("now", false) or Brig.holds(), "второй раз - окружили: %s" % s.court.book[0].text)
	await M.wait(T, func() -> bool: return Brig.holds(), 40.0, 2.0)
	T.ok(Brig.holds() and K.me.held.k == "break", "под стражей, старший другой")


func _u() -> void:
	var got: Array = await _captain()
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	for i in P.bag.slots.size():
		P.bag.slots[i] = {}
	P.bag.left = {}
	_seen(_persons(s), false)
	_hack(v)
	await T.sec(26.0)
	T.ok(s.court.slips.is_empty() and s.court.mutiny.snap.is_empty() and not s.court.book.is_empty(), "никто не видел, топора нет - не обвиняют: %s" % (s.court.book[0].text if not s.court.book.is_empty() else "-"))


## То, за что спрашивать нельзя.
func _l() -> void:
	var got: Array = await _captain()
	var v: Vehicle = got[0]
	var s: Squad = got[1]
	var clean := func() -> bool: return s.court.slips.is_empty() and s.court.mutiny.snap.is_empty() and s.court.air() > -0.05 and K.me.is_empty()
	_seen(_persons(s), true)
	_hack(v, false)
	await T.sec(26.0)
	T.ok(clean.call(), "дыра над водой, как под порт или окно, - не проступок")
	H.list.clear()
	# Старую доску долой, новую на место.
	_seen(_persons(s), true)
	_hack(v)
	await T.sec(3.0)
	var y := Yard.ship_of(v.bilge.keel_piece)
	var n := 0
	for i in 12:
		var l := Repair.survey(y)
		if l.is_empty() or not Repair.patch(y, l[0]):
			break
		n += 1
		Yard.touch()
		y = Yard.ship_of(v.bilge.keel_piece)
	T.ok(n > 0 and Repair.survey(y).is_empty(), "зашил сам, досок %d" % n)
	await T.sec(26.0)
	T.ok(clean.call() and H.list.is_empty(), "заменил доску - не проступок")
	# Подрубает рваный край старой пробоины, которую сделал не он.
	var at := _plank(v, true)
	Breaker.hole(v, v.global_transform.affine_inverse() * at, 0.3)
	await T.sec(1.0)
	_seen(_persons(s), true)
	_hack(v, true, at)
	await T.sec(26.0)
	T.ok(clean.call(), "ремонт старой пробоины - не проступок")
	H.list.clear()
	# Двери, палуба и люк борта не касаются.
	for form: String in ["deck", "door", "bulk", "rail"]:
		for p in v.parts:
			if p.data.get("form", "") == form:
				H.touch(p, v.global_transform * p.xf.origin)
				break
	T.ok(H.list.is_empty(), "люк, дверь и переборку за пробоину не считают")
	var no := s.breaker.sink(true)
	T.ok(s.breaker.on() and Hole.judge(v) == "", "приказал пустить ко дну - рубить можно %s" % no)
	s.breaker = Breaker.new(s)
	v.docked = true
	T.ok(Hole.judge(v) == "", "на стапеле - можно")
	v.docked = false


# --- деревня


func _folk_ship() -> Vehicle:
	var got: Array = await _captain()
	var v: Vehicle = got[0]
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates.duplicate():
			var q := s.person(m)
			if q:
				G.folk.people.erase(q)
				q.queue_free()
		s.mates.clear()
		s.vessel = null
	v.folk = str(vil.id)
	return v


## Житель этой деревни на палубе.
func _hand(v: Vehicle) -> Person:
	var q := Brain.spawn(vil, Kin.ids(vil)[0], "fisher", v.global_position + Vector3(0, 3, 0), Brain.new(), true)
	q.set_meta("hand", true)
	q.global_position = v.global_transform * (Mate.on_deck(v, Vector3(0, 0, v._len * 0.18)) + Vector3(0, 0.2, 0))
	return q


func _x() -> void:
	vil.rep = 20
	var v := await _folk_ship()
	T.ok(Hole.judge(v) == "village", "судно деревни %s" % vil.name)
	var q := _hand(v)
	await T.sec(1.0)
	_seen([q], true)
	_hack(v)
	await T.till(func() -> bool: return int(vil.rep) < 20, 40.0)
	var a := G.folk.gossip.acts.filter(func(o: Dictionary) -> bool: return o.v == vil.id and o.what == "fleet")
	T.ok(int(vil.rep) < 5 and not a.is_empty() and a[0].open, "чужая деревня: имя 20 -> %d, молва %s" % [int(vil.rep), a.size()])
	# Без свидетелей и без топора.
	vil.rep = 20
	G.folk.gossip.acts.clear()
	H.list.clear()
	for i in P.bag.slots.size():
		P.bag.slots[i] = {}
	P.bag.left = {}
	_seen([q], false)
	_hack(v)
	await T.sec(26.0)
	T.ok(int(vil.rep) == 20 and G.folk.gossip.acts.is_empty(), "не видели и топора нет - имя цело")


func _h() -> void:
	var tr: Dictionary = await M.ship(T)
	var v: Vehicle = tr.ship
	tr.hired = false
	tr.lift = false
	K.clear()
	if v.folk == "":
		v.folk = str(tr.from)
	T.ok(Hole.judge(v) == "village", "чужое судно со своей командой: %s" % Hole.judge(v))
	var men: Array = G.folk.harbor._men.get(tr.id, []).filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Harbor.Hand)
	T.ok(men.size() >= 2, "моряков на палубе %d" % men.size())
	var home := {}
	for q: Person in men:
		home[q] = (q.brain as Harbor.Hand).at
	# Доску голыми руками не снять, молотком - не с одного удара.
	var at := _plank(v, true)
	var best: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") == "skin" and (best == null or (v.global_transform * p.xf.origin).distance_to(at) < (v.global_transform * best.xf.origin).distance_to(at)):
			best = p
	for i in P.bag.slots.size():
		P.bag.slots[i] = {}
	P.bag.left = {}
	var A := P.acts
	A.hit = {"position": at}
	A.list.clear()
	A._late.clear()
	A.label = ""
	A._o_piece(best)
	T.ok(not (A.list + A._late).any(func(q: Dictionary) -> bool: return Lang.like(q.n, "Снять")), "голой рукой обшивку не снять: %s" % A.label.replace("\n", " / "))
	var hits := 1
	while not A._prised(best, 1.0) and hits < 50:
		hits += 1
	best.remove_meta("pry")
	T.ok(hits >= 8, "молотком - за %d ударов" % hits)
	A.hit = {}
	# Вор в воде у борта, дыра ниже воды.
	var out := (at - v.global_position) * Vector3(1, 0, 1)
	out = (v.global_basis.x * (1.0 if out.dot(v.global_basis.x) > 0.0 else -1.0) * Vector3(1, 0, 1)).normalized()
	P.set_physics_process(false)
	P.global_position = Vector3(at.x, G.water.level(at) - 1.2, at.z) + out * 1.3
	P.reset_physics_interpolation()
	P.health = 100.0
	vil = G.folk.villages[v.folk]
	vil.rep = 20
	G.told.clear()
	(men[0] as Person).brain.at = Mate.on_deck(v, v.global_transform.affine_inverse() * at)  # один как раз над этим местом
	await T.sec(0.5)
	_hack(v, true, at)
	await T.sec(1.5)
	T.ok(H.saves.size() == 1 and Array(G.told).any(func(s: String) -> bool: return s.contains("К помпам")), "услышали и подняли крик: %s" % [Array(G.told).slice(-3)])
	var got: bool = await T.till(func() -> bool: return P.health < 99.0, 40.0)
	T.ok(got and Array(G.told).any(func(s: String) -> bool: return s.contains("Прочь от борта")), "гонят: крик и багор, здоровье %.0f, вор в осях судна %s, ближний матрос %s" % [P.health, (v.global_transform.affine_inverse() * P.global_position).snapped(Vector3.ONE * 0.1), men.filter(func(q: Variant) -> bool: return is_instance_valid(q)).map(func(q: Person) -> Array: return [((q.brain as Harbor.Hand).at).snapped(Vector3.ONE * 0.1), snappedf(q.global_position.distance_to(P.global_position), 0.1)])])
	await T.shot("ho_poke")
	T.ok(await T.till(func() -> bool: return int(vil.rep) < 20, 40.0), "вора запомнили: имя %d" % int(vil.rep))
	P.global_position += out * 25.0
	var c: Stanch = H.saves[0] if not H.saves.is_empty() else null
	got = c != null and await T.till(func() -> bool: return not c.works.leaks.is_empty() and not c.works.leaks.any(func(l: Dictionary) -> bool: return l.low and Repair._gushes(l)), 150.0)
	T.ok(got, "дыру заткнули мешком: %s, мешков осталось %d" % [c.works.leaks.map(func(l: Dictionary) -> Array: return [l.low, l.bag, snappedf(l.open, 0.001)]) if c else [], c.works.bags if c else -1])
	var most := v.water
	got = await T.till(func() -> bool: return v.water < most - 0.25, 240.0)
	T.ok(got, "воду откачивают: %.3f -> %.3f" % [most, v.water])
	P.set_physics_process(true)


func _e() -> void:
	var E := G.folk.elder
	vil.rep = 95
	for k: String in ["banned", "wanted", "ebb"]:
		vil.erase(k)  # следы прежних частей
	if not E.me.is_empty() and not E.lives(vil):
		E.leave_quiet()
	if not E.lives(vil):
		E.join(vil)
	E.me.since = G.sky.time - 9.0
	E.me.work = 60.0
	E.me.erase("lost")
	E._win(vil)
	T.ok(E.heads(vil), "игрок - староста %s" % ("" if E.lives(vil) else E.why_not_join(vil)))
	E.me.trust = 80.0
	var v := await _folk_ship()
	var q := _hand(v)
	await T.sec(1.0)
	_seen([q], true)
	_hack(v)
	await T.till(func() -> bool: return vil.has("abuse"), 40.0)
	T.ok(E.heads(vil) and float(E.me.trust) <= 26.0, "первый раз - требуют схода, доверие %.0f" % float(E.me.get("trust", 0.0)))
	G.folk.gossip._calm.clear()
	H.list.clear()
	_seen([q], true)
	_hack(v)
	await T.till(func() -> bool: return not E.heads(vil), 40.0)
	T.ok(not E.heads(vil), "второй раз - сняли")
	vil.erase("case")
	vil.erase("abuse")


func _o() -> void:
	var v := await _folk_ship()
	v.folk = ""
	var rep := int(vil.rep)
	_hack(v)
	await T.sec(24.0)
	T.ok(H.list.is_empty() and int(vil.rep) == rep and K.cases.is_empty(), "своё судно без людей - дело хозяйское")


func _s() -> void:
	var got: Array = await _captain()
	var v: Vehicle = got[0]
	_seen(_persons(got[1]), true)
	_hack(v)
	await T.sec(1.0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(H.save()))
	T.ok(d.list.size() == 1, "дыра в записи")
	var saw: String = H.list[0].saw
	H.restore(d)
	H.tick(0.1)
	T.ok(H.list.size() == 1 and H._later.is_empty() and H.list[0].v == v and H.list[0].saw == saw, "после загрузки дело то же, видел %s" % saw)
	var s: Squad = got[1]
	await T.till(func() -> bool: return not s.court.slips.is_empty(), 40.0)
	T.ok(s.court.slips.size() == 1, "и доходит до разговора")


## Гражданин своей деревни: home - не та, чьё судно.
func _citizen() -> Dictionary:
	var home: Dictionary = G.folk.around(vil.p, 4).filter(func(o: Dictionary) -> bool: return o.id != vil.id and not o.get("wild", false))[0]
	Ages.hurry(home)
	Kin.found(home, 8)
	Kin.found(vil, 8)
	if not G.folk.elder.me.is_empty():
		G.folk.elder.leave_quiet()
	home.rep = 60
	G.folk.elder.join(home)
	T.ok(G.folk.elder.lives(home), "житель деревни %s" % home.name)
	G.folk.gossip.acts.clear()
	G.folk.gossip._calm.clear()
	G.folk.war._tick = 1e9
	G.folk.war.peace(home, vil, 20)
	vil.rep = 20
	home.rep = 60
	return home


func _w() -> void:
	var home := _citizen()
	var v := await _folk_ship()
	G.folk.war.declare(home, vil, "проба")
	G.folk.war.wars[-1].next = 1e9
	home.coins = 500
	T.ok(War.stance(home, vil) == "foe" and War.stance({}, vil) == "none" and War.stance(home, home) == "own", "враг, ничей, свой")
	var q := _hand(v)
	await T.sec(1.0)
	_seen([q], true)
	_hack(v)
	await T.till(func() -> bool: return not H.dues.is_empty(), 40.0)
	T.ok(H.dues.size() == 1 and Breaker.marked(v, "paid"), "дома наградят: %s" % [H.dues])
	T.ok(int(vil.rep) < 20 and int(home.rep) == 60, "враг помнит, дома имя цело: %d и %d" % [int(vil.rep), int(home.rep)])
	var a: Array = G.folk.gossip.acts.filter(func(o: Dictionary) -> bool: return o.what == "fleet")
	T.ok(a.size() == 1 and a[0].side == "foe", "в деле записано, что были врагами")
	G.folk.war.peace(home, vil, 30)
	(home.get_or_add("told", {}) as Dictionary)[a[0].id] = 1.0
	T.ok(G.folk.gossip.open_here(home).is_empty() and not G.folk.gossip.open_here(vil).is_empty(), "помирились - задним числом не судят")
	H.list.clear()
	G.folk.war.declare(home, vil, "проба")
	_seen([q], true)
	_hack(v)
	await T.sec(24.0)
	T.ok(H.dues.size() == 1, "второй раз за тот же корпус не платят")
	var c := P.bag.count("coin")
	await T.stand((home.fire as Vector3) + Vector3(4, 1.0, 0), 60.0)
	await T.till(func() -> bool: return H.dues.is_empty(), 60.0)
	T.ok(P.bag.count("coin") > c and int(home.coins) < 500, "награда: монет %d, в казне %d" % [P.bag.count("coin") - c, int(home.coins)])
	G.folk.war.peace(home, vil, 20)


func _p() -> void:
	var home := _citizen()
	var v := await _folk_ship()
	var q := _hand(v)
	await T.sec(1.0)
	_seen([q], true)
	_hack(v)
	await T.till(func() -> bool: return G.folk.war.at_war(home, vil), 40.0)
	T.ok(G.folk.war.at_war(home, vil) and H.dues.is_empty(), "соседское судно - деревни теперь враждуют, награды нет")
	var a: Array = G.folk.gossip.acts.filter(func(o: Dictionary) -> bool: return o.what == "fleet")
	T.ok(a.size() == 1 and a[0].side == "peace", "судят как за соседа, хоть вражда уже идёт")
	G.folk.gossip.hear(home, a[0], 1.0)
	T.ok(not G.folk.gossip.open_here(home).is_empty() and int(home.rep) < 60, "дома тоже спросят, имя %d" % int(home.rep))
	G.folk.war.peace(home, vil, 20)


func _k() -> void:
	var home := _citizen()
	var W := G.folk.war
	var J := G.folk.gossip
	G.folk.trial.off = true
	for foe: bool in [true, false]:
		for q: Array in [["steal", 5], ["steal", 14], ["hit", 15], ["fire", 40], ["kill", 40]]:
			J.acts.clear()
			J._calm.clear()
			home.erase("told")
			vil.erase("told")
			W.peace(home, vil, 20)
			if foe:
				W.declare(home, vil, "проба")
			home.rep = 60
			vil.rep = 20
			J.bad(vil, q[0], q[1])
			var a: Dictionary = J.acts[-1]
			J.hear(home, a, 1.0)
			if foe:
				T.ok(int(home.rep) == 60 and J.open_here(home).is_empty() and J.sins(home).is_empty() and int(vil.rep) < 20, "у врага %s %d: дома ни суда, ни худой славы, сам враг помнит" % q)
			else:
				var heavy: bool = q[0] in ["fire", "kill"] or int(q[1]) == 14
				T.ok(int(home.rep) < 60 and W.at_war(home, vil) == heavy and W.value(home, vil) < 20, "у соседей %s %d: дома имя %d, отношения %d, вражда %s" % (q + [int(home.rep), W.value(home, vil), W.at_war(home, vil)]))
	# Ничей: как раньше, деревни не ссорятся.
	G.folk.elder.leave_quiet()
	J.acts.clear()
	J._calm.clear()
	W.peace(home, vil, 20)
	J.bad(vil, "kill", 40)
	T.ok(J.acts[-1].side == "none" and not W.at_war(home, vil), "ничей отвечает только за себя")
	G.folk.trial.off = false
	for v: Dictionary in [home, vil]:
		v.erase("wanted")
		v.erase("told")


func _g() -> void:
	vil.rep = 20
	G.folk.gossip._calm.clear()
	G.folk.gossip.acts.clear()
	var v := await _folk_ship()
	_hand(v)
	await T.sec(1.0)
	var at := _plank(v, true)
	var side := signf((v.global_transform.affine_inverse() * at).x)
	for up: float in [0.6, 0.9, 1.2, 0.3]:
		var to := _plank(v, false) * Vector3(1, 0, 1) + Vector3(0, G.water.level(at) + up, 0)
		var out := v.global_basis.x * signf((v.global_transform.affine_inverse() * to).x)
		Shot.fire(to + out * 9.0, -out * 60.0, "ball", 260.0, null).mine = true
		await T.sec(1.0)
		if not H.list.is_empty():
			break
	print("    борт ", side, " дел ", H.list.size())
	T.ok(not H.list.is_empty() and H.list[0].gun, "ядро попало в судно деревни")
	H.struck(v, at)
	Breaker.hole(v, v.global_transform.affine_inverse() * at, 0.4)
	await T.till(func() -> bool: return int(vil.rep) < 20, 40.0)
	T.ok(int(vil.rep) < 20 and G.folk.gossip.acts.any(func(o: Dictionary) -> bool: return o.what == "fleet"), "за пробоину от ядра спросят: имя %d" % int(vil.rep))
