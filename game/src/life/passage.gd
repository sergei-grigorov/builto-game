class_name Passage
extends RefCounted
## Дорога людей к судну и с него, когда их больше, чем живут в полную силу. Набранные в порту идут от площади к берегу, а оттуда на
## борт: у причала по сходням, с рейда шлюпками судна, ходка за ходкой. Здесь же посадка отряда и спасение с
## погибшего судна. Никто не появляется на палубе сам. Кто на берегу, помечен m.ashore, кто в пути - m.adrift, кто в шлюпке - m.afloat.

const SIT := 2.5  # с на посадку и ещё немного с человека
const EACH := 0.35
const SPEED: Dictionary = {"boat": 2.7, "swim": 0.9, "walk": 1.5}  # м/с
const COLD := 300.0  # с: дольше в воде люди гибнут
const STORM := 0.85
const BATCH := 24  # столько набирают за раз

var s: Squad
var mode := ""  # in - везём с берега на судно
var drift: Array = []  # в пути: {by, at, to, t, men, end: shore/beach/ship}
var fill := ""  # деревня, где набирают до полной
var got := 0  # сколько набрали
var _pause := 0.0
var _told := ""
var _lost := 0
var _was := -1.0
var _views: Array = []


func _init(squad: Squad) -> void:
	s = squad


# --- кто где


## Рядовые при деле на борту.
func aboard() -> Array:
	return s.rest.filter(func(m: Dictionary) -> bool: return not m.get("ashore", false) and not m.has("adrift"))


## Рядовые на берегу: ждут шлюпку или, если судна больше нет, стоят лагерем.
func ashore() -> Array:
	return s.rest.filter(func(m: Dictionary) -> bool: return m.get("ashore", false) and not m.has("adrift") and not m.get("afloat", false))


func busy() -> bool:
	return mode != "" or not drift.is_empty()


static func storm() -> bool:
	return G.sky.wind > STORM


## Сколько ещё войдёт в команду. Малое судно, как и раньше, берёт до двадцати четырёх.
static func room(v: Vehicle) -> int:
	var c := G.folk.fleet.of(v)
	return Complement.berths(v) - (c.heads() if c else 0)


func note() -> String:
	var n := {"boat": 0, "swim": 0, "walk": 0}
	for g: Dictionary in drift:
		n[g.by] = int(n[g.by]) + g.men.size()
	if int(n.swim) > 0 or int(n.boat) > 0 and s.vessel == null:
		return Lang.t("Спасаются: в шлюпках %d, вплавь %d") % [n.boat, n.swim]
	var sea := int(n.boat)
	for m: Dictionary in s.rest:
		sea += int(m.get("afloat", false))
	var wait := ashore().size()
	if sea + wait + int(n.walk) == 0:
		return ""
	return Lang.t("Идут к судну: %d, ждут на берегу %d, в шлюпках %d") % [n.walk, wait, sea] if s.vessel else Lang.t("Лагерем на берегу ждут судна: %d") % wait


# --- набор


## «Набрать до полной»: партиями, пока есть люди, деньги и место. Повторный приказ отменяет.
func hire(v: Dictionary) -> String:
	if fill != "":
		fill = ""
		return Lang.t("Больше никого не берём")
	if not is_instance_valid(s.vessel) or s.go or s.vessel.linear_velocity.length() > 1.5:
		return Lang.t("Сначала останови судно")
	if room(s.vessel) <= 0:
		return Lang.t("Команда полная")
	var at := _foot(v)
	if at == Vector3.INF:
		return Lang.t("Берег далеко: подойди ближе")
	if _far(at) and _craft() == 0:
		return Lang.t("На судне нет шлюпок. Встань к причалу")
	if _far(at) and aboard().size() + s.mates.size() < 2:
		return Lang.t("Послать шлюпку некому: на судне нужны хотя бы двое")
	fill = str(v.id)
	got = 0
	_pause = 0.0
	return Lang.t("Боцман идёт набирать людей. Нужно %d") % room(s.vessel)


func _far(at: Vector3) -> bool:
	return G.flat(at - s.vessel.global_position).length() > s.vessel._wide * 0.5 + 6.0


func _craft() -> int:
	return s._stowed().size() + s.count("boat")


## Следующая партия выходит из порта, когда прежняя уже на борту.
func _muster(dt: float) -> void:
	if fill == "":
		return
	_pause -= dt
	if _pause > 0.0 or busy() or not ashore().is_empty():
		return
	var v: Dictionary = G.folk.villages.get(fill, {})
	var at := _foot(v) if is_instance_valid(s.vessel) and not s.go else Vector3.INF
	if v.is_empty() or at == Vector3.INF or G.flat(v.p).distance_to(G.flat(at)) > 400.0:
		_report()
		fill = ""
		return
	var need := room(s.vessel)
	var list := Complement.enlist(s, v, mini(BATCH, need)) if need > 0 else []
	if list.is_empty():
		var why := "full" if need <= 0 else "poor" if Complement.pool(v) > 0 else "none"
		if why == "none" and _told == why:
			_pause = 60.0  # ждём новых, пока стоим
			return
		_told = why
		_report(why)
		if why != "none":
			fill = ""
		_pause = 60.0
		return
	got += list.size()
	_told = ""
	_send("walk", v.get("fire", v.p), at, list, "beach", 0.0, str(v.id))


## Куда идти к судну: место на набережной или пирсе у его борта, а нет такого - ближний берег.
func _foot(v: Dictionary) -> Vector3:
	var p := Dockside.bank(v, s.vessel.global_position) if v.has("fire") else Vector3.INF
	return p if p != Vector3.INF and G.flat(p - s.vessel.global_position).length() > 1.0 and not _far(p) else s.bank()


func _report(why := "") -> void:
	var need := room(s.vessel) if is_instance_valid(s.vessel) else 0
	if need <= 0:
		G.say(Lang.t("Боцман: набрали %d, команда полная") % got, "ok")
		return
	G.say(Lang.t("Боцман: набрали %d, до полной не хватает %d") % [got, need] + ({"poor": Lang.t(". В казне нет монет"), "none": Lang.t(". Больше желающих нет, подождём новых")}.get(why, "") as String), "bad" if got == 0 else "ok")


## Лагерь на берегу берут на судно: с погибшего корабля и те, кому не нашлось места.
func take_camp(from: Squad) -> String:
	if not is_instance_valid(s.vessel):
		return Lang.t("Судна рядом нет")
	var at := s.bank()
	var n := mini(room(s.vessel), from.passage.ashore().size())
	if n <= 0:
		return Lang.t("Команда полная")
	if at == Vector3.INF or G.flat(at).distance_to(G.flat(from.depot)) > 500.0:
		return Lang.t("Берег далеко: подойди ближе")
	if _far(at) and _craft() == 0:
		return Lang.t("На судне нет шлюпок. Встань к причалу")
	var list := from.passage.ashore().slice(0, n)
	for m: Dictionary in list:
		from.ranks._drop(m)
		s.rest.append(m)
	s.ranks.share()
	_send("walk", from.depot, at, list, "beach")
	return Lang.t("Из лагеря идут к судну: %d") % n


# --- ход времени


func tick(dt: float) -> void:
	var gone := (G.sky.time - _was) * Sky3D.DAY if _was >= 0.0 else dt
	_was = G.sky.time
	_march(maxf(dt, gone))
	if not is_instance_valid(s.vessel):
		mode = ""
		fill = ""
		return
	_muster(dt)
	_embarking()
	_ferry()


## Шлюпки за теми, кто ждёт на берегу. Спускают их с судна, гребут двое из команды.
func _ferry() -> void:
	var wait := ashore()
	if mode == "":
		if wait.is_empty() or s.ashore or _plan != "" or not s.boats.is_empty():
			return
		if not _far(s.depot_at(wait[0])):
			for i in ceili(wait.size() / 2.0):
				_send("walk", s.depot_at(wait[0]), s.vessel.global_position, wait.slice(i * 2, i * 2 + 2), "ship", -1.6 * i)
			return
		if storm():
			if _told != "storm":
				_told = "storm"
				G.say(Lang.t("Шторм: шлюпки ждут, пока стихнет"), "bad")
			return
		_fetch(s.depot_at(wait[0]), ceili(wait.size() / 4.0), true)
		if not s.boats.is_empty():
			mode = "in"
		return
	if not s.boats.any(func(l: Lighter) -> bool: return l.shuttle):
		mode = ""


func drive(l: Lighter, dt: float) -> void:
	match l._step:
		"sit":
			if l.at_ship:
				l._put(l._side(0.0), s.vessel.global_rotation.y)
			if l._t > SIT + EACH * l.crowd.size():
				_leave(l)
		"carry":
			var to := l._shore() if l.at_ship else l._side(0.0)
			if l._way.is_empty() or l.global_position.distance_to(to) < 1.7:
				l.at_ship = not l.at_ship
				if l.at_ship:
					_deliver(l.crowd, false, l.global_position)
					l.crowd = []
					l._step = "sit"
					l._t = 0.0
					l.doll()
				else:
					fetched(l)
				return
			l._way[-1] = to
			l._move(l._way[0], dt)


## Шлюпка ткнулась в берег: садятся те, кто ждёт.
func fetched(l: Lighter) -> void:
	l.at_ship = false
	l.crowd = ashore().slice(0, maxi(1, l._seats.size() - l.oar.size() - l.men.size()))
	for m: Dictionary in l.crowd:
		m.afloat = true
	l._step = "sit"
	l._t = 0.0
	l.doll()
	G.snd.at("thud", l.global_position, -10.0)


## Отвалить. У борта и везти больше некого - шлюпку поднимают.
func _leave(l: Lighter) -> void:
	if l.at_ship and (ashore().is_empty() or storm()):
		l._step = "raise"
		l._t = 0.0
		return
	l._go("carry", l._shore() if l.at_ship else l._side(0.0))


func _deliver(men: Array, land: bool, at: Vector3) -> void:
	for m: Dictionary in men:
		m.erase("afloat")
		m.erase("adrift")
		m.at = G.arr(at)
		if land:
			m.ashore = true
		else:
			m.erase("ashore")


## Шлюпку подняли или она пропала: кто в ней был, тот там, куда она пришла.
func empty(l: Lighter, land: bool) -> void:
	_deliver(l.crowd + l.oar, land, l.global_position)
	l.crowd = []
	l.oar = []


# --- посадка отряда


var cargo := true  # запас лагеря берут с собой
var _me := false
var late := false  # не все сели: за остальными ещё ходка
var _plan := ""  # swim - двое плывут к судну, fetch - шлюпки идут за нами


## «Всем на борт»: отряд переходит в команду судна и идёт к берегу у него.
static func embark(from: Squad, v: Vehicle) -> String:
	if from.mates.is_empty():
		return Lang.t("Приказывать некому: набери команду в деревнях")
	if not from.court.mutiny.riot.is_empty():
		return Lang.t("Команда тебя не слушает")
	if room(v) <= 0:
		return Lang.t("Команда полная")
	var c := G.folk.fleet.of(v)
	var fresh := c == null
	if fresh:
		c = G.folk.crew if G.folk.crew.heads() == 0 else Squad.new(true)
		c.vessel = v
	var at := c.bank()
	var go := []
	if at != Vector3.INF:
		go = from.mates.filter(func(m: Dictionary) -> bool: return not m.has("held") and not m.has("haul_away") and not m.has("foray") and from.person(m) != null and from.person(m).global_position.distance_to(at) < 60.0)
	var no := Lang.t("Берег далеко: подойди ближе") if at == Vector3.INF else Lang.t("Подведи отряд к берегу у судна") if go.is_empty() else c.passage._way(from, at)
	if no != "":
		if fresh:
			c.vessel = null
		return no
	if fresh and c != G.folk.crew:
		G.folk.fleet.others.append(c)
	c._vessel_at = v.global_position
	c.ashore = true
	for m: Dictionary in go.slice(0, room(v)):
		var q := from.person(m)
		from._free(q)
		from.mates.erase(m)
		m.job = "follow"
		m.role = c.wanted()
		c.mates.append(m)
		var b := q.brain as Mate
		b.s = c
		b.ship = null
		b.post = {}
		b.shore = true
	c.depot = at
	if from.mates.is_empty() and (c.passage.cargo and from.depot != Vector3.INF and G.flat(from.depot - at).length() < 36.0 or c.passage._craft() == 0):
		for id: String in from.store:
			c.add(id, from.count(id))
		from.store = {}
		if from.depot != Vector3.INF and G.flat(from.depot - at).length() < 36.0:
			c.depot = from.depot
	var left := from.mates.size()
	return c._go_aboard(G.player.global_position.distance_to(at) < 30.0) + (Lang.t(". На берегу остаются %d") % left if left > 0 else "")


## Есть ли на чём плыть. Пусто - есть.
func _way(from: Squad, at: Vector3) -> String:
	if not _far(at) or _craft() > 0 or not s.boats.is_empty() or s.beached > 0:
		return ""
	return NO_BOATS if Rafting.recipe(func(id: String) -> int: return from.count(id) + s.count(id)).is_empty() else ""


static var NO_BOATS: String:
	get:
		return Lang.t("К судну не на чем плыть: на нём нет шлюпок. На плот нужны 5 брёвен или 12 досок и верёвка")


func _ashore_men() -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and not s._aboard(s.person(m)))


## Подать людям шлюпки. Пусто - они уже на песке, можно садиться; иначе ответ, а посадка начнётся сама.
func board(with_me: bool) -> String:
	_me = with_me
	var out := _ashore_men()
	if out.is_empty():
		return ""
	var home: Dictionary = G.folk.villages.get(s.loan, {})
	var at := _foot(home) if not home.is_empty() else s.bank()
	if at != Vector3.INF and not _far(at):
		if not s.camp.is_empty():
			s.strike_camp()
		s.ashore = false
		s.goal = {}
		for m: Dictionary in s.mates:
			m.erase("watch")
		for m: Dictionary in out:
			var q := s.person(m)
			s._free(q)
			(q.brain as Mate).gang = {"ship": s.vessel, "on": true, "p": at}
		return Lang.t("Все на борт, по сходням!")
	if storm():
		s._then = "aboard"
		return Lang.t("Шторм: к судну на шлюпках не дойти. Стихнет - вернёмся")
	if not s.boats.is_empty():
		return ""
	if _plan != "":
		return Lang.t("Ждём шлюпки с судна")
	if at == Vector3.INF:
		at = s.depot
	if s.beached > 0:
		for k in s.beached:
			_beach(k, at, null)
		s.beached = 0
		return ""
	if _craft() > 0:
		if _rowers().size() + aboard().size() < 2:
			_swim(out, at)
			return Lang.t("На судне никого: двое плывут туда за шлюпками")
		_plan = "fetch"
		_fetch(at, ceili(out.size() / float(Lighter.SEATS)))
		return Lang.t("С судна идут шлюпки, ждём на берегу")
	if not home.is_empty() and G.flat(home.p).distance_to(G.flat(at)) < 260.0:
		for i in ceili(out.size() / float(Lighter.SEATS)):
			_beach(i, at, null)  # судно деревенское, и лодки у берега её же
		return ""
	var k := 0
	while k * Lighter.SEATS < out.size():
		var need := Rafting.recipe(s.count)
		if need.is_empty():
			break
		s.spend(need)
		_beach(k, at, Rafting.bundle(need.keys()[0]))
		k += 1
	return "" if k > 0 else NO_BOATS


func _beach(k: int, at: Vector3, craft: Variant) -> void:
	var l := Lighter.launch(s, [], at, k, craft)
	l._put(l._shore() + Vector3(0, -0.1, 0), 0.0)
	l._step = "land"
	s.boats.append(l)


func _rowers() -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and s._aboard(s.person(m)) and not m.has("held"))


## Шлюпки с судна к берегу: на вёслах двое из тех, кто на борту.
func _fetch(at: Vector3, n: int, shuttle := false) -> void:
	var real := s._stowed()
	var men := _rowers()
	var more := aboard()
	# Вахта на борту не уходит вся: двое на вёсла с каждой шлюпкой, а кто-то остаётся, если есть кому.
	var most := maxi(1, (men.size() + more.size() - 1) / 2)
	for k in mini(mini(n, 8), mini(_craft(), most)):
		var who := men.slice(k * 2, k * 2 + 2)
		if who.size() < 2:
			who = []
		var oar := more.slice(0, 2) if who.is_empty() else []
		if who.is_empty() and oar.size() < 2:
			break
		more = more.slice(oar.size())
		for m: Dictionary in who:
			var q := s.person(m)
			s._free(q)
			var b := q.brain as Mate
			b.shore = true
			b.ship = null
			b.post = {}
		for m: Dictionary in oar:
			m.afloat = true
		var l := Lighter.launch(s, who, at, k, real[k] if k < real.size() else null)
		l.oar = oar
		l.shuttle = shuttle
		l.doll()
		s.boats.append(l)


## Двое пловцов входят в воду там, где стояли у берега.
func _swim(out: Array, at: Vector3) -> void:
	var two := out.filter(func(m: Dictionary) -> bool: return Ranks.plain(m) and not Squad.is_woman(m)).slice(0, 2)
	if two.size() < 2:
		two = out.slice(0, 2)
	for m: Dictionary in two:
		var q := s.person(m)
		s._free(q)
		G.folk.people.erase(q)
		q.queue_free()
		s.ranks.retire(m)
	var w := Squad.bank_of(at, 40.0)
	_send("swim", w if w != Vector3.INF else at, s.vessel.global_position, two, "ship")
	_plan = "swim"


## Дальше по плану: пловцы на борту - спускают шлюпки; шлюпки на песке - грузят запас и садятся; не все влезли - ещё ходка.
func _embarking() -> void:
	if _plan == "swim":
		if drift.is_empty():
			_plan = "fetch"
			_fetch(s.bank(), 8)
		return
	if _plan == "fetch":
		if s.boats.is_empty():
			_plan = ""
		elif s.boats.all(func(l: Lighter) -> bool: return l._step == "land"):
			_plan = ""
			if cargo and s.ashore and s.spare_weight() > 25.0:
				var men := _ashore_men()
				for i in men.size():
					men[i].job = "load"
					var l := s.boats[i % s.boats.size()]
					if not s.boats.any(func(o: Lighter) -> bool: return men[i] in o.men):
						l.men.append(men[i])
				s.hold_full = false
				s._leave = true
				G.say(Lang.t("Сначала везём запас, потом все на борт"), "ok")
				return
			G.say(s._go_aboard(_me), "ok")
		return
	if not late or s.ashore or not s.boats.is_empty() or mode != "" or s._then != "" or s.breaker.on():
		return
	late = false
	if s.mates.any(func(m: Dictionary) -> bool:
			var q := s.person(m)
			var b := q.brain as Mate if q else null
			return b != null and b.shore and b.gang.is_empty() and not b.leave):
		s.ashore = true
		s._go_aboard(false)


# --- в пути


## Отправить людей из a в b. wait меньше нуля - выйдут через столько секунд.
func _send(by: String, a: Vector3, b: Vector3, men: Array, end: String, wait := 0.0, v := "") -> void:
	for m: Dictionary in men:
		m.adrift = by
	drift.append({"by": by, "at": G.arr(a), "to": G.arr(b), "t": wait, "men": men, "end": end, "v": v})


## Судно тонет: сколько мест в шлюпках, столько и садится, прочие плывут, держась за обломки. seats - места, не занятые старшими.
func wreck(p: Vector3, seats: int) -> void:
	mode = ""
	fill = ""
	for g: Dictionary in drift.duplicate():
		if g.end == "ship":
			drift.erase(g)
	for m: Dictionary in s.rest:
		m.erase("afloat")
		if str(m.get("adrift", "")) == "boat":
			m.erase("adrift")
	var men := aboard()
	if men.is_empty():
		return
	var to := Exodus.shore_near(p, 1400.0)
	if to == Vector3.INF:
		to = p + Vector3(1400, 0, 0)
	var k := 0
	while not men.is_empty():
		var boat := seats > 0
		var n := mini(men.size(), mini(8, seats) if boat else 5)
		seats -= n if boat else 0
		var a := k * 2.4
		var off := Vector3(cos(a), 0, sin(a)) * (4.0 + k * 0.9)
		_send("boat" if boat else "swim", p + off, to + off * 0.4, men.slice(0, n), "shore")
		men = men.slice(n)
		k += 1
	_lost = 0
	G.say(Lang.t("Судно гибнет! ") + note(), "bad")


## Пешком через деревню: в обход домов, на набережную там, где на неё всходят, дальше по мостовой и пирсу. step - сколько пройдут.
static func _stroll(g: Dictionary, v: Dictionary, step: float) -> void:
	var p := G.vec(g.at)
	var to := G.vec(g.to)
	for i in 60:
		if step <= 0.0:
			break
		var goal := to
		if not g.has("up"):
			var up := Dockside.ascents(v, p, to)
			if up.size() > 1 and G.flat((up[0] as Vector3) - p).length() < 1.0:
				up.pop_front()  # угол набережной обошли
			if up.is_empty() or G.flat((up[0] as Vector3) - p).length() < 1.0:
				g.up = true
			else:
				goal = up[0]
		var way := Route.around(p, goal, Route.yards(v, p))
		var next: Vector3 = goal
		for q in way:
			if G.flat(q - p).length() > 0.3:
				next = q
				break
		var d := (next - p) * Vector3(1, 0, 1)
		var k := minf(step, minf(d.length(), 6.0))
		if d.length() < 0.05:
			break
		p += d.normalized() * k
		step -= k
		g.next = G.arr(next)
	g.at = G.arr(p)


## Идут по часам: пока игрок спит или далеко, путь тот же.
func _march(dt: float) -> void:
	if drift.is_empty():
		_draw()
		return
	var fled := drift.any(func(g: Dictionary) -> bool: return g.end == "shore")
	for g: Dictionary in drift.duplicate():
		var was := float(g.t)
		g.t = was + dt
		if float(g.t) <= 0.0:
			continue
		var at := G.vec(g.at)
		var to := G.vec(g.to)
		if g.end == "ship" and is_instance_valid(s.vessel):
			to = s.vessel.global_position + ((at - s.vessel.global_position) * Vector3(1, 0, 1)).normalized() * s.vessel._wide * (0.4 if g.by == "walk" else 0.7)
			g.to = G.arr(to)
		var d := (to - at) * Vector3(1, 0, 1)
		var step := float(SPEED[g.by]) * minf(dt, float(g.t))
		if g.by == "swim" and float(g.t) > COLD:
			for i in int(dt) if dt < 600.0 else 600:
				if not g.men.is_empty() and G.rng.randf() < 0.4 / 60.0:
					var m: Dictionary = g.men.pop_back()
					s.ranks.fell(m)
					_lost += 1
		if d.length() <= step + 0.5 or g.men.is_empty():
			_deliver(g.men, g.end != "ship", to)
			if g.end == "shore" and s.vessel == null and not g.men.is_empty():
				s.depot = to
			drift.erase(g)
			continue
		var home: Dictionary = G.folk.villages.get(g.get("v", ""), {})
		if g.by == "walk" and not home.is_empty():
			_stroll(g, home, step)
			continue
		g.at = G.arr(at + d.normalized() * step)
	_draw()
	if fled and not drift.any(func(g: Dictionary) -> bool: return g.end == "shore"):
		G.say(Lang.t("Выбрались на берег все, кто был на судне") if _lost == 0 else Lang.t("На берег выбрались не все: погибли %d") % _lost, "ok" if _lost == 0 else "bad")


func _draw() -> void:
	for v: Variant in _views:
		if is_instance_valid(v) and not drift.any(func(g: Dictionary) -> bool: return is_same(g, (v as Party).g)):
			(v as Party).queue_free()
	_views = _views.filter(func(v: Variant) -> bool: return is_instance_valid(v) and not (v as Party).is_queued_for_deletion())
	for g: Dictionary in drift:
		if float(g.t) > 0.0 and G.vec(g.at).distance_to(G.player.global_position) < 220.0 and not _views.any(func(v: Party) -> bool: return is_same(v.g, g)):
			var v := Party.new()
			v.g = g
			G.folk.add_child(v)
			_views.append(v)


## Кто в пути: колонна по двое, шлюпка с людьми или пловцы у бревна.
class Party extends Node3D:
	var g: Dictionary
	var _n := -1
	var _host: Figures.Host = null
	var _figs: Array = []
	var _p := Vector3.INF

	func _process(dt: float) -> void:
		var to := G.vec(g.at)
		var l := G.water.level(to)
		var land := maxf(G.world.top(to.x, to.z), Dockside.pave(to))
		to.y = land if g.by == "walk" and l < land + 0.3 else (l if l > -900.0 else land) + (0.0 if g.by == "boat" else 1.4 if g.by == "walk" else -0.95)
		if _p == Vector3.INF:
			_p = to
		_p = _p.lerp(to, 1.0 - exp(-dt * 1.5))
		var d := (G.vec(g.get("next", g.to)) - to) * Vector3(1, 0, 1)
		global_position = _p
		if d.length() > 0.5:
			rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), 1.0 if _n < 0 else 1.0 - exp(-dt * 2.0))
		if _n != g.men.size():
			_n = g.men.size()
			_build()
		if _host:
			for i in _figs.size():
				var at := Vector3(-0.45 if i % 2 else 0.45, 0, (i / 2) * 1.15)
				var w := global_transform * at
				var low := maxf(G.world.top(w.x, w.z), Dockside.pave(w))
				at.y = clampf(low - _p.y, -1.5, 1.5) if G.water.level(w) < low else 0.0
				_figs[i].at = at
			_host.fill(_figs, global_transform.affine_inverse() * G.player.camera.global_position)

	func _build() -> void:
		for c in get_children():
			c.queue_free()
		_host = null
		_figs = []
		if g.by == "walk":
			_host = Figures.Host.new(self, AABB(Vector3(-4, -4, -4), Vector3(8, 10, 40)))
			for m: Dictionary in g.men:
				var v: Dictionary = G.folk.villages.get(m.village, {})
				var h := Figures.Fig.new()
				h.look = Figures.look(v if not v.is_empty() else G.folk.villages.values()[0], int(m.index), str(m.work), "sailor", null, m)
				h.phase = h.look.phase
				h.pose = "walk"
				_figs.append(h)
			return
		if g.by == "boat":
			add_child(Squad.boat_node())
		var u := Shaped.Soup.new()
		for i in _n:
			if g.by == "boat":
				Skiff.figure(u, Vector3(0.36 * (1 if i % 2 else -1), 0.25, (i / 2 - 1.5) * 0.9), 0.0, false, i)
			else:
				Skiff.figure(u, Vector3(-1.2 + i * 0.6, 0, 0.35), 0.0, true, i)
		if g.by == "swim":
			Props.bar(u, Vector3(-1.6, 0.98, -0.05), Vector3(1.6, 0.98, -0.05), 0.22, 0.22, Color("8a6242"), 15.0)
		var m := MeshInstance3D.new()
		m.mesh = Shaped.to_mesh(u)
		m.material_override = G.mat("solid")
		add_child(m)


# --- запись


func save() -> Dictionary:
	if not busy() and fill == "":
		return {}
	return {"fill": fill, "got": got, "lost": _lost, "was": _was, "drift": drift.map(func(g: Dictionary) -> Dictionary: return {"by": g.by, "at": g.at, "to": g.to, "t": g.t, "end": g.end, "v": g.get("v", ""), "men": g.men.map(func(m: Dictionary) -> int: return _no(m))})}


func _no(m: Dictionary) -> int:
	for i in s.rest.size():
		if is_same(s.rest[i], m):
			return i
	return -1


## Кто сидел в шлюпке, когда записывали, тот там, откуда отвалил: шлюпку спустят за ним снова.
func restore(d: Dictionary) -> void:
	mode = ""
	fill = str(d.get("fill", ""))
	got = int(d.get("got", 0))
	_lost = int(d.get("lost", 0))
	_was = float(d.get("was", -1.0))
	drift = []
	for m: Dictionary in s.rest:
		m.erase("afloat")
		m.erase("adrift")
	for g: Dictionary in d.get("drift", []):
		var men := []
		for i: Variant in g.men:
			if int(i) >= 0 and int(i) < s.rest.size():
				men.append(s.rest[int(i)])
				men[-1].adrift = g.by
		drift.append({"by": str(g.by), "at": g.at, "to": g.to, "t": float(g.t), "end": str(g.end), "v": str(g.get("v", "")), "men": men})
