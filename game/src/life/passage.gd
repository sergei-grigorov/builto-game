class_name Passage
extends RefCounted
## Перевоз большой команды: рядовых возят теми же шлюпками, что и старших, ходка за ходкой, а у причала пускают сходнями. Кто на
## берегу, помечен m.ashore; кто в шлюпке - m.afloat. Здесь же спасение с погибшего судна: шлюпки и пловцы идут к берегу своим ходом.

const SIT := 2.5  # с на посадку и ещё немного с человека
const EACH := 0.35
const PACE := 0.8  # с на человека по сходням
const SWIM := 0.9  # м/с
const COLD := 300.0  # с: дольше в воде люди гибнут
const STORM := 0.85

var s: Squad
var mode := ""  # out - на берег, in - на судно
var quota := 0  # скольких ещё везти
var plank := false  # у причала: сходнями
var drift: Array = []  # спасаются: {boat, at, to, t, men}
var _then := false  # следом старшие
var _me := false
var _step := 0.0
var _told := false
var _lost := 0
var _was := -1.0
var call_: Vehicle = null  # отряд идёт к этому судну
var _wait := 0.0
var cargo := true  # запас лагеря берут с собой
var _views: Array = []


func _init(squad: Squad) -> void:
	s = squad


# --- кто где


func aboard() -> Array:
	return s.rest.filter(func(m: Dictionary) -> bool: return not m.get("ashore", false) and not m.has("adrift"))


func ashore() -> Array:
	return s.rest.filter(func(m: Dictionary) -> bool: return m.get("ashore", false))


func busy() -> bool:
	return mode != ""


static func storm() -> bool:
	return G.sky.wind > STORM


## «В шлюпках 24, на берегу 40, на борту 56».
func note() -> String:
	if not drift.is_empty():
		var a := 0
		var b := 0
		for g: Dictionary in drift:
			if g.boat:
				a += g.men.size()
			else:
				b += g.men.size()
		return Lang.t("Спасаются: в шлюпках %d, вплавь %d") % [a, b]
	if mode == "" and s.boats.all(func(l: Lighter) -> bool: return l._step == "land"):
		return ""
	var sea := 0
	var land := 0
	for m: Dictionary in s.rest:
		sea += int(m.get("afloat", false))
		land += int(m.get("ashore", false) and not m.get("afloat", false))
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if s.boats.any(func(l: Lighter) -> bool: return not l.seat(m).is_empty()):
			sea += 1
		elif q and not s._aboard(q):
			land += 1
	return Lang.t("В шлюпках %d, на берегу %d, на борту %d") % [sea, land, s.heads() - sea - land]


func _waiting() -> Array:
	return s.rest.filter(func(m: Dictionary) -> bool: return m.get("ashore", false) == (mode == "in") and not m.get("afloat", false) and not m.has("adrift"))


func _take(n: int) -> Array:
	var out := _waiting().slice(0, mini(n, quota))
	for m: Dictionary in out:
		m.afloat = true
	quota -= out.size()
	return out


# --- приказ


## Рядовые на берег: n человек. Старших везёт _go_ashore, шлюпки общие.
func send(n: int, quay: bool) -> void:
	mode = "out"
	quota = mini(n, aboard().size())
	plank = quay
	_then = false
	_told = false


## Рядовые на судно, потом старшие. Пусто - везти некого.
func bring(with_me: bool) -> String:
	var n := ashore().filter(func(m: Dictionary) -> bool: return not m.get("afloat", false)).size()  # гребцы сядут со старшими
	if n == 0 or mode == "in":
		return "" if n == 0 else note()
	mode = "in"
	quota = n
	_then = true
	_me = with_me
	_told = false
	plank = not s.offshore()
	if plank:
		return Lang.t("Все на борт, по сходням! На берегу %d") % n
	if s.boats.is_empty():
		var at := s.depot
		for k in clampi(ceili(n / float(Lighter.SEATS * 2)), 1, 8):
			var l := Lighter.launch(s, [], at, k, null if s.hoists() or k < s.count("boat") or not s._stowed().is_empty() else Rafting.bundle())
			l._put(l._shore() + Vector3(0, -0.1, 0), 0.0)
			l._step = "land"
			s.boats.append(l)
	return Lang.t("Все к шлюпкам! На берегу %d, повезём за несколько ходок") % (n + s.mates.size())


func tick(dt: float) -> void:
	var gone := (G.sky.time - _was) * Sky3D.DAY if _was >= 0.0 else dt
	_was = G.sky.time
	_save_souls(maxf(dt, gone))
	_come(dt)
	if mode == "":
		return
	if not is_instance_valid(s.vessel):
		mode = ""
		return
	if plank:
		_step += dt
		while _step > PACE and quota > 0:
			_step -= PACE
			for m: Dictionary in _take(1):
				_deliver([m], mode == "out", s.vessel.global_position if mode == "in" else s.depot)
	else:
		if storm():
			if not _told:
				_told = true
				G.say(Lang.t("Шторм: шлюпки ждут, пока стихнет"), "bad")
			return
		_told = false
		for l in s.boats:
			if l._step == "land" and quota > 0 and not l.trip and l.freight.is_empty():
				join(l)
	if quota <= 0 and not s.rest.any(func(m: Dictionary) -> bool: return m.get("afloat", false) and not s.boats.any(func(l: Lighter) -> bool: return l.oar.any(func(o: Dictionary) -> bool: return is_same(o, m)))) and s.boats.all(func(l: Lighter) -> bool: return not l._step in ["carry", "sit", "hands", "row", "lower"]):
		var was := mode
		mode = ""
		if was == "in" and _then:
			_then = false
			G.say(s._go_aboard(_me), "ok")
		elif was == "out":
			for l in s.boats:
				_deliver(l.oar, true, l.global_position)
				l.oar = []
				l.doll()
			_ashore_jobs()
			G.say(Lang.t("Высадка окончена: на берегу %d, на судне вахта %d") % [ashore().size() + s.mates.filter(func(m: Dictionary) -> bool: return not m.get("watch", false)).size(), aboard().size() + s.mates.filter(func(m: Dictionary) -> bool: return m.get("watch", false)).size()], "ok")


# --- весь отряд на судно


## «Всем на борт»: отряд, сколько бы ни было, идёт к берегу у судна, а оттуда его везут. Лишним сверх полутора команд места нет.
func embark(v: Vehicle) -> String:
	if s.heads() == 0:
		return Lang.t("Приказывать некому: набери команду в деревнях")
	if not s.court.mutiny.riot.is_empty():
		return Lang.t("Команда тебя не слушает")
	if room(v) <= 0:
		return Lang.t("На судне нет места")
	var at := _landing(v)
	if at == Vector3.INF:
		return Lang.t("Берег далеко: подойди ближе")
	call_ = v
	_wait = 0.0
	for m: Dictionary in s.mates:
		if m.has("held") or m.has("haul_away") or m.has("foray"):
			continue
		m.duty = [m.job, m.get("trade", "hunt")]
		m.job = "stay"
		m.post = G.arr(at)
		var q := s.person(m)
		if q:
			s._free(q)
	for m: Dictionary in s.rest:
		m.duty = [m.job, m.get("trade", "hunt")]
	if not s.camp.is_empty():
		s.strike_camp()
	var over := s.heads() - room(v)
	return Lang.t("Всем на борт! Идём к берегу") if over <= 0 else Lang.t("Идём к берегу. Мест на всех нет: в лагере останутся %d") % over


static func room(v: Vehicle) -> int:
	var c := G.folk.fleet.of(v)
	return mini(ceili(int(Complement.of(v).full) * 1.5), Complement.MOST) - (c.heads() if c else 0)


## Берег, с которого до этого судна ближе всего.
static func _landing(v: Vehicle) -> Vector3:
	var t := Squad.new(true)
	t.vessel = v
	return t.bank()


## Собрались у воды - принимают морские должности и ждут шлюпок.
func _come(dt: float) -> void:
	if call_ == null:
		return
	if not is_instance_valid(call_) or call_.lost or call_.sunk:
		call_ = null
		return
	var at := _landing(call_)
	if at == Vector3.INF:
		return
	_wait += dt
	var go := s.mates.filter(func(m: Dictionary) -> bool: return m.has("duty"))
	var here := go.filter(func(m: Dictionary) -> bool: return s.person(m) == null or s.person(m).global_position.distance_to(at) < 16.0)
	if here.size() < go.size() and _wait < (60.0 if here.size() * 10 >= go.size() * 9 else 150.0):
		return
	var v := call_
	call_ = null
	var F := G.folk.fleet
	var c := F.of(v)
	if c == null:
		c = G.folk.crew if G.folk.crew.heads() == 0 else Squad.new(true)
		if c != G.folk.crew:
			F.others.append(c)
		c.vessel = v
		c.store = {}
	c._vessel_at = v.global_position
	c.ashore = true
	c.depot = at
	var left := room(v)
	for m: Dictionary in here:
		if left <= 0:
			break
		left -= 1
		var q := s.person(m)
		s.mates.erase(m)
		m.job = "follow"
		m.role = c.wanted()
		c.mates.append(m)
		if q:
			s._free(q)
			var b := q.brain as Mate
			b.s = c
			b.ship = null
			b.post = {}
			b.shore = true
	for m: Dictionary in s.rest.duplicate():
		if left <= 0:
			break
		left -= 1
		s.ranks._drop(m)
		m.ashore = true
		c.rest.append(m)
	for m: Dictionary in s.mates + s.rest:
		if m.has("duty"):
			m.job = str(m.duty[0])
			m.erase("duty")
	c.ranks.share()
	var late := go.filter(func(m: Dictionary) -> bool: return not m in here)
	if not late.is_empty():
		G.say(Lang.t("Не дождались, остались в лагере: %s") % Foray.names(late), "bad")
	if cargo and s.heads() == 0 and s.depot != Vector3.INF and G.flat(s.depot - at).length() < 36.0 and _stores(c):
		G.say(Lang.t("Сначала везём запас, потом все на борт"), "ok")
		return
	G.say(c._go_aboard(G.player.global_position.distance_to(at) < 30.0), "ok")


## Запас лагеря переходит команде и едет в трюм теми же шлюпками или сходнями. false - везти нечего.
func _stores(c: Squad) -> bool:
	var w := 0.0
	for id: String in s.store:
		if Items.has(id):
			w += Items.weight({"id": id, "n": 1}) * s.count(id)
	for id: String in s.store:
		c.add(id, s.count(id))
	s.store = {}
	c.depot = s.depot
	if w < 25.0:
		return false
	if c.offshore() and c.boats.is_empty():
		for k in clampi(ceili(w / Lighter.LOAD), 2, 4):
			var l := Lighter.launch(c, [], c.depot, k, null)
			l._put(l._shore() + Vector3(0, -0.1, 0), 0.0)
			l._step = "land"
			c.boats.append(l)
	for k in c.boats.size():
		c.boats[k].men = []
	for i in c.mates.size():
		c.mates[i].job = "load"
		if not c.boats.is_empty():
			c.boats[i % c.boats.size()].men.append(c.mates[i])
	c.hold_full = false
	c._leave = true
	return true


## Сошли на берег: каждый снова за прежним сухопутным делом.
func _ashore_jobs() -> void:
	for m: Dictionary in s.mates + ashore():
		if m.has("duty") and not m.get("watch", false) and not m.has("held"):
			m.job = str(m.duty[0])
			m.trade = str(m.duty[1])


# --- шлюпка ходит туда и обратно


## Шлюпка на песке берётся возить. Гребут двое из старших, а нет их в ней - двое рядовых.
func join(l: Lighter) -> void:
	l.at_ship = false
	if l.hands.is_empty() and l.oar.is_empty():
		for m: Dictionary in l.men:
			if l.hands.size() < 2 and s.person(m) != null and not m.has("held"):
				l.hands.append(m)
		if l.hands.size() < 2 and l.men.is_empty():
			var here := ashore().filter(func(m: Dictionary) -> bool: return not m.get("afloat", false))
			for m: Dictionary in here.slice(0, 2):
				m.afloat = true
				l.oar.append(m)
				if mode == "in":
					quota -= 1
		for m: Dictionary in l.hands:
			s._free(s.person(m))
	if l.hands.is_empty() and l.oar.is_empty():
		return
	l._step = "hands"
	l._t = 0.0


func drive(l: Lighter, dt: float) -> void:
	match l._step:
		"hands":
			for m: Dictionary in l.hands:
				var q := s.person(m)
				if q and l._t < 20.0 and q.global_position.distance_to(l.global_position) > 3.6:
					return
			_leave(l)
		"sit":
			if l.at_ship:
				l._put(l._side(0.0), s.vessel.global_rotation.y)
			if l._t > SIT + EACH * l.crowd.size():
				_leave(l)
		"carry":
			var to := l._shore() if l.at_ship else l._side(0.0)
			if l._way.is_empty() or l.global_position.distance_to(to) < 1.7:
				l.at_ship = not l.at_ship
				if (mode == "out") != l.at_ship:
					_deliver(l.crowd, not l.at_ship, l.global_position)
					l.crowd = []
				l._step = "sit"
				l._t = 0.0
				l.doll()
				G.snd.at("thud", l.global_position, -10.0)
				return
			l._way[-1] = to
			l._move(l._way[0], dt)


## Отвалить: с людьми, если здесь есть кого брать, пустой - за остальными, а некого везти - лечь на песок.
func _leave(l: Lighter) -> void:
	var source := l.at_ship if mode == "out" else not l.at_ship
	if source and l.crowd.is_empty() and mode != "" and not storm():
		l.crowd = _take(maxi(1, l._seats.size() - l.hands.size() - l.oar.size()))
		if not l.crowd.is_empty():
			l.doll()
			l._step = "sit"
			l._t = 0.0
			if not l.at_ship:
				return
			return
	if l.crowd.is_empty() and not l.at_ship and (quota <= 0 or mode == ""):
		rest(l)
		return
	var to := l._shore() if l.at_ship else l._side(0.0)
	l._go("carry", to)


## Вытащили на песок.
func rest(l: Lighter) -> void:
	l._step = "land"
	l._t = 0.0
	for m: Dictionary in l.hands:
		var q := s.person(m)
		if q:
			q.global_position = l.global_position + Vector3(0, 0.3, 0)
			q.reset_physics_interpolation()
			q.collision_layer = G.LAYER_BODY
	l.hands = []


## Сошли: у каждого есть место, где он сейчас ступил на землю или на палубу.
func _deliver(men: Array, land: bool, at: Vector3) -> void:
	for m: Dictionary in men:
		m.erase("afloat")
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


# --- гибель судна


## Судно тонет: сколько мест в шлюпках, столько и садится, прочие плывут, держась за обломки. seats - места, не занятые старшими.
func wreck(p: Vector3, seats: int) -> void:
	mode = ""
	quota = 0
	var men := aboard()
	for m: Dictionary in s.rest:
		m.erase("afloat")
	if men.is_empty():
		return
	var to := Exodus.shore_near(p, 1400.0)
	if to == Vector3.INF:
		to = p + Vector3(1400, 0, 0)
	var k := 0
	while not men.is_empty():
		var boat := seats > 0
		var n := mini(men.size(), Lighter.SEATS + 2 if boat else 5)
		if boat:
			n = mini(n, seats)
			seats -= n
		var a := k * 2.4
		var off := Vector3(cos(a), 0, sin(a)) * (4.0 + k * 0.9)
		var g := {"boat": boat, "at": G.arr(p + off), "to": G.arr(to + off * 0.4), "t": 0.0, "men": men.slice(0, n)}
		for m: Dictionary in g.men:
			m.adrift = k
			m.erase("ashore")
		men = men.slice(n)
		drift.append(g)
		k += 1
	_lost = 0
	G.say(note(), "bad")


## Идут к берегу по часам: пока игрок спит или далеко, путь тот же.
func _save_souls(dt: float) -> void:
	if drift.is_empty():
		return
	for g: Dictionary in drift.duplicate():
		g.t = float(g.t) + dt
		var at := G.vec(g.at)
		var to := G.vec(g.to)
		var d := (to - at) * Vector3(1, 0, 1)
		var step := (Lighter.ROW if g.boat else SWIM) * dt
		if not g.boat and float(g.t) > COLD and G.rng.randf() < dt / 60.0 * 0.4 and not g.men.is_empty():
			var m: Dictionary = g.men.pop_back()
			m.erase("adrift")
			s.ranks.fell(m)
			_lost += 1
			var home: Dictionary = G.folk.villages.get(m.village, {})
			if not home.is_empty():
				Kin.die(home, int(m.index), "drown")
		if d.length() <= step or g.men.is_empty():
			for m: Dictionary in g.men:
				m.erase("adrift")
				m.at = G.arr(to)
			if not g.men.is_empty() and s.vessel == null:
				s.depot = to
			drift.erase(g)
			continue
		g.at = G.arr(at + d.normalized() * step)
	_draw()
	if drift.is_empty():
		# Выбрались - дальше это отряд на берегу.
		G.say(Lang.t("Выбрались на берег все, кто был на судне") if _lost == 0 else Lang.t("На берег выбрались не все: погибли %d") % _lost, "ok" if _lost == 0 else "bad")


func _draw() -> void:
	for v: Variant in _views:
		if is_instance_valid(v) and not (v as Raft).g in drift:
			(v as Raft).queue_free()
	_views = _views.filter(func(v: Variant) -> bool: return is_instance_valid(v) and not (v as Raft).is_queued_for_deletion())
	for g: Dictionary in drift:
		if G.vec(g.at).distance_to(G.player.global_position) < 220.0 and not _views.any(func(v: Raft) -> bool: return is_same(v.g, g)):
			var v := Raft.new()
			v.g = g
			G.folk.add_child(v)
			_views.append(v)


## Шлюпка со спасёнными или пловцы у бревна.
class Raft extends Node3D:
	var g: Dictionary
	var _n := -1

	func _process(dt: float) -> void:
		var to := G.vec(g.at)
		var l := G.water.level(to)
		to.y = (l if l > -900.0 else G.world.top(to.x, to.z)) + (0.0 if g.boat else -0.95)
		if _n < 0:
			global_position = to
			var d := G.vec(g.to) - to
			rotation.y = atan2(-d.x, -d.z)
		global_position = global_position.lerp(to, 1.0 - exp(-dt * 1.5))
		if _n == g.men.size():
			return
		_n = g.men.size()
		for c in get_children():
			c.queue_free()
		if g.boat:
			add_child(Squad.boat_node())
		var u := Shaped.Soup.new()
		for i in _n:
			if g.boat:
				Skiff.figure(u, Vector3(0.36 * (1 if i % 2 else -1), 0.25, (i / 2 - 1.5) * 0.9), 0.0, false, i)
			else:
				Skiff.figure(u, Vector3(-1.2 + i * 0.6, 0, 0.35), 0.0, true, i)
		if not g.boat:
			Props.bar(u, Vector3(-1.6, 0.98, -0.05), Vector3(1.6, 0.98, -0.05), 0.22, 0.22, Color("8a6242"), 15.0)
		var m := MeshInstance3D.new()
		m.mesh = Shaped.to_mesh(u)
		m.material_override = G.mat("solid")
		add_child(m)


# --- запись


func save() -> Dictionary:
	if mode == "" and drift.is_empty():
		return {}
	var back := 0
	for m: Dictionary in s.rest:
		back += int(m.get("afloat", false))
	return {"mode": mode, "quota": quota + back, "plank": plank, "then": _then, "me": _me, "lost": _lost, "was": _was, "drift": drift.map(func(g: Dictionary) -> Dictionary: return {"boat": g.boat, "at": g.at, "to": g.to, "t": g.t, "men": g.men.map(func(m: Dictionary) -> int: return _no(m))})}


func _no(m: Dictionary) -> int:
	for i in s.rest.size():
		if is_same(s.rest[i], m):
			return i
	return -1


## Кто был в шлюпке, когда записывали, тот на том берегу, откуда отвалил: шлюпка пойдёт за ним снова.
func restore(d: Dictionary) -> void:
	for m: Dictionary in s.rest:
		m.erase("afloat")
	mode = d.get("mode", "")
	quota = int(d.get("quota", 0))
	plank = d.get("plank", false)
	_then = d.get("then", false)
	_me = d.get("me", false)
	_lost = int(d.get("lost", 0))
	_was = float(d.get("was", -1.0))
	drift = []
	for g: Dictionary in d.get("drift", []):
		var men := []
		for i: Variant in g.men:
			if int(i) >= 0 and int(i) < s.rest.size():
				men.append(s.rest[int(i)])
		drift.append({"boat": bool(g.boat), "at": g.at, "to": g.to, "t": float(g.t), "men": men})
	if mode != "" and not plank:
		_fit.call_deferred()


## После загрузки шлюпок на песке нет: лежат там же, где их оставили.
func _fit() -> void:
	if mode == "" or not s.boats.is_empty():
		return
	if s.vessel == null:
		s._find_vessel()
	if s.vessel == null or s.depot == Vector3.INF:
		mode = ""
		return
	for k in clampi(ceili(quota / 10.0), 1, 8):
		var l := Lighter.launch(s, [], s.depot, k, null)
		l._put(l._shore() + Vector3(0, -0.1, 0), 0.0)
		l._step = "land"
		if mode == "out" and ashore().size() < 2:
			l.crowd = _take(4)
			l.oar = _take(2)
			l.at_ship = true
			l._put(l._side(0.0), 0.0)
			l._step = "sit"
			l.doll()
		s.boats.append(l)
