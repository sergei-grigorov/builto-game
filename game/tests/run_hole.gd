extends RefCounted
## Прорубил борт. m - матрос на глазах, f - то же, а вода уже в трюме, n - матрос без свидетелей, c - капитан: первый и второй раз, u - капитан, никто не видел,
## l - законное: дыра над водой, доска на замену, свой мешок, старая рана, стапель, «Пустить ко дну», e - староста и своё судно деревни,
## x - чужая деревня, o - своё без людей, s - запись.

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
	var only: String = a[3] if a.size() > 3 else "mfnculexos"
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
		if deep and (d < 0.25 or d > 1.3) or not deep and (d > -0.45 or d < -1.6):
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
	if on and not men.is_empty():
		var q: Person = men[0]
		for i in 8:
			var d := Vector3(cos(i * 0.8), 0, sin(i * 0.8)) * 1.4
			P.global_position = q.global_position + d + Vector3(0, 0.3, 0)
			P.reset_physics_interpolation()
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
	_seen(_hands(tr), true)
	_hack(v, false)
	await T.sec(4.0)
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
	_seen(_persons(s), true)
	_hack(v)
	await T.sec(6.0)
	T.ok(s.court.slips.is_empty(), "сперва дают закрыть")
	v.flood(0.02)
	await T.till(func() -> bool: return not s.court.slips.is_empty(), 40.0)
	T.ok(s.court.slips.size() == 1 and s.court.air() < was - 0.2 and s.court.mutiny.snap.is_empty(), "первый раз спросили: дух %.2f, был %.2f, %s" % [s.court.air(), was, s.court.book[0].text if not s.court.book.is_empty() else "-"])
	var fixed: bool = await T.till(func() -> bool: return not s.mend.leaks.any(func(l: Dictionary) -> bool: return l.low and not l.bag), 60.0)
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
	T.ok(no == "" and Hole.judge(v) == "", "приказал пустить ко дну - рубить можно %s" % no)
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
	var q := Brain.spawn(vil, Kin.ids(vil)[0], "fisher", v.global_position + Vector3(0, 3, 0), Brain.new())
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
	var a := G.folk.gossip.acts.filter(func(o: Dictionary) -> bool: return o.v == vil.id and o.what == "wreck")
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


func _e() -> void:
	var E := G.folk.elder
	vil.rep = 95
	if not E.lives(vil):
		E.join(vil)
	E.me.since = G.sky.time - 9.0
	E.me.work = 60.0
	E.me.erase("lost")
	E._win(vil)
	T.ok(E.heads(vil), "игрок - староста")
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
	var d: Array = JSON.parse_string(JSON.stringify(H.save()))
	T.ok(d.size() == 1, "дыра в записи")
	var saw: String = H.list[0].saw
	H.restore(d)
	H.tick(0.1)
	T.ok(H.list.size() == 1 and H._later.is_empty() and H.list[0].v == v and H.list[0].saw == saw, "после загрузки дело то же, видел %s" % saw)
	var s: Squad = got[1]
	await T.till(func() -> bool: return not s.court.slips.is_empty(), 40.0)
	T.ok(s.court.slips.size() == 1, "и доходит до разговора")
