class_name Convoy
extends RefCounted
## Стража из своих: двое берут провинившегося, ведут по трапам в трюм или на верёвке к костру, у входа стоит караульный и сменяется,
## кок носит миску. Выпускают, высаживают и сдают в острог тоже под конвоем: выводят на палубу, спускают шлюпку, гребут, ведут до ворот,
## а остальные смотрят вслед с борта. Кок носит миску и кружку воды. Сбежал - поднимают тревогу и ловят: поймали - обратно, пайка меньше,
## срок больше; ушёл далеко - ушёл насовсем. Вдали от игрока всё это идёт по часам. Кого и за что - решает Court.
## Кого ведут и чья команда, ему всё равно: Squad бывает и чужим (Gang.Band.squad), а вместо человека из отряда годится сам игрок -
## запись {"name", "me": true, "held": {...}}. Игрока не тащат, он идёт сам: куда - goal(), не идёт - balks().

const WATCH := 0.25  # суток в карауле, потом смена
const PACE := 1.15  # с какой скоростью ведут, м/с
const GAP := 0.85  # от человека до человека в строю
const SHORE := 210.0  # берег ближе этого - можно спускать шлюпку
const GATE := 90.0  # острог ближе этого - ведут пешком
const GAOL := 280.0  # а игрок идёт сам: его приговаривают к острогу, пока до ворот столько
const GAZE := 30.0  # сколько ещё смотрят вслед шлюпке
const FREE := 95.0  # дальше этого от лагеря или судна беглеца уже не догоняют

var c: Court
var runs: Dictionary = {}  # кого ведут -> Run
var _dt := 0.016


## Один арестант и его люди. В запись не идёт: после загрузки конвой собирается заново.
class Run:
	var m: Dictionary
	var men: Array = []  # конвойные: первый впереди, второй сзади
	var warden: Dictionary = {}
	var cook: Dictionary = {}  # несёт миску и воду
	var pour := 0.0  # сколько уже набирает у котла и бочки
	var fed := 0.0  # сколько уже подаёт
	var sip := 0.0  # когда сидельцу пора пить и когда допил
	var hunters: Array = []  # ловят беглеца
	var from := Vector3.INF  # откуда сбежал
	var t := 0.0  # сколько длится шаг
	var ready := 0.0  # сколько уже вяжут или развязывают
	var trail := PackedVector3Array()  # след арестанта
	var lead := PackedVector3Array()  # след переднего
	var boat: Lighter = null
	var gang: Array = []  # сходни на причал: [место у борта в осях судна, место на причале]
	var gaze := 0.0  # до какого времени смотрят с борта
	var said := 0  # сколько сказано на суде
	var stage := Transform3D()  # где стоит суд
	var bonds: Bonds = null
	var skip := 0.0
	var pail := 0.0  # сколько уже черпает это ведро
	var home := false  # конвой возвращается к шлюпке
	var idle := 0.0  # сколько не идёт, куда ведут (игрок)
	var left := 1e9  # сколько ему оставалось пройти
	var pace := {}  # караульный и кок: [кто, ближе ещё не подходил, сколько топчется рядом]


	## Дошёл ли: вплотную, а если место занято (лежанка, шалаш, человек) - две секунды рядом без толку тоже считаются.
	func there(who: String, q: Person, d: float, close: float, dt: float) -> bool:
		var e: Array = pace.get(who, [])
		if d > 2.8 or e.is_empty() or e[0] != q.get_instance_id():
			pace[who] = [q.get_instance_id(), d, 0.0]
			return d <= close
		if e[2] < 2.0:
			e[2] = 0.0 if d < e[1] - 0.15 else e[2] + dt
			e[1] = minf(e[1], d)
		return d <= close or e[2] >= 2.0


func _init(of: Court) -> void:
	c = of


## Арестант: человек или сам игрок.
func body(m: Dictionary) -> Node3D:
	return G.player if m.has("me") else c.s.person(m)


static func yaw_of(q: Node3D) -> float:
	return G.player.yaw if q == G.player else (q as Person)._yaw


## Где арестант на этом судне, в его осях.
func _post_of(r: Run, v: Vehicle) -> Vector3:
	if r.m.has("me"):
		return v.global_transform.affine_inverse() * G.player.global_position
	var q := c.s.person(r.m)
	var b := q.brain as Mate if q else null
	return b.post.at if b and not b.post.is_empty() else Vector3.INF


func _path_of(r: Run) -> Array:
	var q: Person = null if r.m.has("me") else c.s.person(r.m)
	return (q.brain as Mate)._path if q else []


## Конвой для этого человека, пока он под стражей. null - нет такого.
func of(m: Dictionary) -> Run:
	return runs.get(Court.key(m))


## Куда сейчас должен идти арестант, в мире. INF - стоять на месте.
func goal(m: Dictionary) -> Vector3:
	if not m.has("held"):
		return Vector3.INF
	var h: Dictionary = m.held
	var v: Vehicle = c.s.vessel if c.how(m) != "rope" else null
	match str(h.step):
		"lead":
			return v.global_transform * (cell(v).at as Vector3) if v else G.vec(h.get("spot", G.arr(c.at(m))))
		"out":
			return v.global_transform * (_open_deck(v).at as Vector3) if v else Vector3.INF
		"part":
			return of(m).gang[1] if of(m) != null and not of(m).gang.is_empty() else Vector3.INF
		"march":
			return gate(G.folk.villages[h.to]) if G.folk.villages.has(h.get("to", "")) else Vector3.INF
		"toil":
			return G.folk.culprit.penance.spot() if m.has("me") else Vector3.INF
		"aboard":
			var r := of(m)
			return r.boat.global_position if r and is_instance_valid(r.boat) else Vector3.INF
	return Vector3.INF


## Игрок под конвоем не идёт, куда велено: стоит на месте или уходит в сторону уже far секунд.
func balks(m: Dictionary, far := 10.0) -> bool:
	var r := of(m)
	return r != null and r.idle > far


func start(m: Dictionary) -> void:
	stop(m)
	var r := Run.new()
	r.m = m
	runs[Court.key(m)] = r
	_man(r)


func stop(m: Dictionary) -> void:
	var r: Run = runs.get(Court.key(m))
	if r == null:
		return
	_let_go(r)
	if is_instance_valid(r.bonds):
		r.bonds.queue_free()
	var q := c.s.person(m)
	if q:
		q.tied = false
		_back_to_post(q)
	runs.erase(Court.key(m))


## Решение есть или срок вышел: что делать дальше.
func judged(m: Dictionary) -> void:
	var h: Dictionary = m.held
	var r: Run = runs.get(Court.key(m))
	if r == null:
		start(m)
		r = runs[Court.key(m)]
	if h.step in ["boat", "march", "part"]:
		return
	if h.what == "free" or h.what == "sit" and G.sky.time >= float(h.until) or h.what == "cast" and h.how == "rope":
		_step(r, "out")
	elif h.step == "trial":
		_step(r, "lead")


func _step(r: Run, to: String) -> void:
	r.m.held.step = to
	r.idle = 0.0
	r.left = 1e9
	r.t = 0.0
	r.ready = 0.0
	r.skip = 0.0
	r.home = false
	if to != "march" and to != "part":
		r.trail.clear()
		r.lead.clear()
	if to == "lead" and r.m.has("me") and r.m.held.how == "rope" and not r.m.held.has("spot"):
		# Место выбирают сразу, как повели. Без него цель - там, где игрок стоит, и дело решал случай: успел конвойный выбрать место
		# раньше счёта - вели, не успел - сажали где стоял, а сказано было идти.
		r.m.held.spot = G.arr(_spot(r))
	if to in ["seize", "lead", "out", "bring", "boat", "toil"]:
		_man(r)


# --- кто этим занят


## Есть ли у человека сейчас такая служба: [Run, front | back | warden | cook | gaze | judge | crowd]. Пусто - свободен.
func duty(m: Dictionary) -> Array:
	for k: String in runs:
		var r: Run = runs[k]
		if is_same(r.m, m):
			return []
		var i := r.men.find(m)
		if i >= 0 and (r.home or r.m.has("held") and r.m.held.step != "in"):
			return [r, "front" if i == 0 else "back"]
		if m in r.hunters:
			return [r, "hunt"]
		if is_same(r.warden, m):
			return [r, "warden"]
		if is_same(r.cook, m):
			return [r, "cook"]
	return []


func _spare(r: Run) -> Array:
	return c.around(r.m).filter(func(o: Dictionary) -> bool:
		return duty(o).is_empty() and (c.mutiny.riot.is_empty() or c.mutiny.rebel(o)) and not o.get("cap", false) and not (o.role == "helm" and c.s.go) and not (c.s.boats.any(func(l: Lighter) -> bool: return o in l.men)))


## Двое в конвой, а людей мало - один. Старший, если это он приказал, ведёт сам.
func _man(r: Run) -> void:
	r.men = r.men.filter(func(o: Dictionary) -> bool: return o in c.s.mates and not o.has("held"))
	var most := 2 if c.around(r.m).size() + 1 > Court.FEW else 1
	var list := _spare(r)
	var p := c.at(r.m)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _fit(a, r, p) < _fit(b, r, p))
	for o: Dictionary in list:
		if r.men.size() >= most:
			break
		r.men.append(o)
		var q := c.s.person(o)
		if q:
			c.s._free(q)
			q._get_up()


func _fit(o: Dictionary, r: Run, p: Vector3) -> float:
	var strong: bool = o.get("role", "") in ["guard", "gun"] if c.s.sea else str(o.get("trade", "")) == "guard"
	return c.at(o).distance_to(p) - (12.0 if strong else 0.0) - (50.0 if o.name == r.m.held.by and o.get("chief", false) else 0.0)


func _let_go(r: Run) -> void:
	for o: Dictionary in r.men + r.hunters + ([r.warden] if not r.warden.is_empty() else []) + ([r.cook] if not r.cook.is_empty() else []):
		var q := c.s.person(o)
		if q:
			_tray(q, false)
			_back_to_post(q)
	r.men = []
	r.hunters = []
	r.warden = {}
	r.cook = {}


## С палубы на своё место возвращаются пешком.
func _back_to_post(q: Person) -> void:
	var b := q.brain as Mate
	if b == null:
		return
	b.task = ""
	b._post = {}
	if not b.post.is_empty():
		b._goal = {"at": Vector3.INF, "yaw": 0.0}


# --- раз в секунду


func tick(dt: float) -> void:
	for m: Dictionary in c.s.mates:
		if m.has("held") and not runs.has(Court.key(m)):
			start(m)
	for k: String in runs.keys():
		var r: Run = runs[k]
		if r.home and not r.men.any(func(o: Dictionary) -> bool: return o in c.s.mates):
			_nobody(r)
		if not r.m in c.s.mates and not r.m.has("me") and not r.home or not r.m.has("held") and not r.home and G.sky.time > r.gaze:
			stop(r.m)
			continue
		if r.m.has("held"):
			_mind(r, dt)
		_look(r)


func _mind(r: Run, dt: float) -> void:
	var h: Dictionary = r.m.held
	var q := c.s.person(r.m)
	if h.step == "run":
		_pursue(r, dt)
		return
	if r.sip > 0.0 and q:
		# Сперва ест, потом пьёт из кружки.
		r.sip -= dt
		if r.sip <= 7.0 and not q.cup:
			q._bowl(false)
			q.cup = true
			q.dine(6.0)
		elif r.sip <= 0.0:
			q._bowl(false)
			q.cup = false
			q.tied = r.m.held.how != "hold"
	var sea := _at_sea(r.m)
	# Судно и берег поменялись местами: держат там, где он сейчас.
	if h.step in ["in", "seize", "walk", "lead"] and not r.m.has("me") and not h.get("loose", false):
		var w := c.how(r.m)
		if w != h.how and (w == "rope") != (h.how == "rope"):
			h.how = w
			h.erase("spot")
			_step(r, "lead")
	if q == null and not r.m.has("me"):
		_by_clock(r, dt)
		return
	r.t += dt
	if r.m.has("me"):
		_mind_me(r, dt)
		return
	match str(h.step):
		"seize", "lead", "out":
			if r.t > (90.0 if h.step == "lead" else 45.0):
				_arrived(r)  # что-то не пустило: дальше без хождения
		"walk", "bring":
			if h.step == "bring" and (r.t > 200.0 or G.player.dead or G.player.vehicle != null):
				_step(r, "lead")
		"in":
			_sit(r, q, sea)
		"march":
			if r.t > 160.0:
				_handover(r)
		"boat":
			if not is_instance_valid(r.boat) and r.t > 3.0:
				_step(r, "in")  # шлюпки не стало


## Игрока не несут: смотрим, дошёл ли он сам. Сроки, ослушание и слова - дело того, кто его судит.
func _mind_me(r: Run, dt: float) -> void:
	var h: Dictionary = r.m.held
	if h.step == "run":
		_pursue(r, dt)
		return
	var p := G.player.global_position
	var to := goal(r.m)
	if to != Vector3.INF:
		var d := _far(r, p, to)
		r.idle = 0.0 if d < r.left - 0.4 else r.idle + dt
		r.left = minf(r.left, d) if d < r.left - 0.4 else r.left
	match str(h.step):
		"seize":
			if _close(r, G.player, 1.8) or r.t > 25.0:
				_arrived(r)
		"lead":
			if h.how == "rope" and not h.has("spot"):  # такая запись осталась от прежней сборки
				h.spot = G.arr(_spot(r))
				to = G.vec(h.spot)
			# У костра точное место не важно: сел рядом - и ладно.
			if p.distance_to(to) < (2.4 if h.how == "rope" else 1.5):
				_arrived(r)
		"out":
			if to == Vector3.INF or p.distance_to(to) < 1.6:
				_arrived(r)
		"in":
			_guards(r)
			if h.what == "cast" and _at_sea(r.m) or h.what == "jail":
				_depart(r, _at_sea(r.m))
		"boat":
			if is_instance_valid(r.boat) and r.boat._step == "land":
				if h.has("camp"):
					# В береговой лагерь: двое конвойных остаются при нём, шлюпка ждёт на песке.
					c.s.boats.erase(r.boat)
					h.how = "rope"
					h.spot = h.camp
					_step(r, "lead")
				else:
					_step(r, "march" if h.what == "jail" else "part")
		"aboard":
			if is_instance_valid(r.boat) and r.boat._step == "land" and p.distance_to(r.boat.global_position) < 4.2:
				r.boat.me = true
				r.boat.recall()
		"march":
			if p.distance_to(to) < 2.4:
				_handover(r)
		"part":
			if r.gang.is_empty() or G.player.deck != c.s.vessel and p.distance_to(r.gang[1]) < 3.0:
				_part(r)


## Сколько ему ещё идти. По судну - дорогой через люки и трапы: к трапу порой идут прочь от цели, и это не ослушание.
func _far(r: Run, p: Vector3, to: Vector3) -> float:
	var v := c.s.vessel
	if not _at_sea(r.m) or not is_instance_valid(v):
		return p.distance_to(to)
	var inv := v.global_transform.affine_inverse()
	var at := inv * p
	var sum := 0.0
	for q: Vector3 in Berth.way(v, at, inv * to):
		sum += at.distance_to(q)
		at = q
	return sum + at.distance_to(inv * to)


func _at_sea(m: Dictionary) -> bool:
	return c.how(m) != "rope"


## Сидит: смена караула, миска, и не пора ли на берег или к воротам острога.
func _sit(r: Run, q: Person, sea: bool) -> void:
	var h: Dictionary = r.m.held
	_guards(r)
	if r.cook.is_empty() and due(r.m) and c.around(r.m).is_empty():
		(q.brain as Mate)._eat(q)  # один на один: дают со своего стола
		h.ate = G.sky.time
	_shift(r, q, sea)
	if h.what == "cast" and sea or h.what == "jail":
		_depart(r, sea)
	if sea and c.s.ashore and h.step == "in" and not c.s.boats.is_empty() and r.t > 6.0 and c.s.boats.all(func(l: Lighter) -> bool: return l._step == "land"):
		# Команда встала лагерем: везут и его, той же дорогой, что и в порту.
		h.tent = true
		h.land = G.arr(c.s.boats[0].land)
		_step(r, "out")
	# Старший ждал игрока: подводит к нему и рассказывает.
	if not sea and h.what == "" and h.by != "" and not h.has("seen"):
		var d := q.global_position.distance_to(G.player.global_position)
		if d < 34.0 and G.player.vehicle == null and G.player.deck == null and G.player.rest == "" and not G.player.dead:
			h.seen = true
			_step(r, "bring")


## Пора ли нести миску: утром и вечером, а на урезанной пайке - только утром. Пропустили - ждёт следующего раза.
static func due(m: Dictionary) -> bool:
	var h: Dictionary = m.held
	var ate := float(h.get("ate", h.since))
	for i in Jail.MEALS.size() if float(h.get("ration", 1.0)) >= 1.0 else 1:
		var t := floorf(G.sky.time) + Jail.MEALS[i] / 24.0
		if G.sky.time >= t and G.sky.time - t < 0.16 and ate < t:
			return true
	return false


## Работы: на суше - дрова, камень, волокно для запаса, на судне - откачка и пробоины. Нечего делать или некому стеречь - сидит.
func _shift(r: Run, q: Person, sea: bool) -> void:
	var h: Dictionary = r.m.held
	var hour := G.sky.hour()
	var on: bool = hour > Jail.TOIL.x and hour < Jail.TOIL.y and not r.warden.is_empty() and r.cook.is_empty() and h.what != "cast" and not _moving(r) and not Folk.storm()
	if on and sea:
		var v := c.s.vessel
		on = v.water > 0.03 or not v.bilge.holes.is_empty()
	if on == h.get("toil", false):
		return
	h.toil = on
	c.s._free(q)
	if on:
		q.tied = false
		if q.global_position.distance_to(G.player.global_position) < 40.0 and not h.has("told_toil"):
			h.told_toil = true
			G.say(Lang.t("%s: вставай, на работу. Поешь вечером") % r.warden.name)
	else:
		q.tied = h.how != "hold"


## Караул у входа и миска: одинаково для своего человека и для игрока.
func _guards(r: Run) -> void:
	var h: Dictionary = r.m.held
	if not r.men.is_empty():
		for o: Dictionary in r.men:
			var p := c.s.person(o)
			if p:
				_back_to_post(p)
		r.men = []
	var many := c.around(r.m).size() + 1 > Court.FEW
	var shift := int(G.sky.time / WATCH)
	if many and (r.warden.is_empty() or int(h.get("shift", -1)) != shift or not r.warden in c.s.mates or r.warden.has("held")):
		var list := _spare(r).filter(func(o: Dictionary) -> bool: return not is_same(o, r.warden))
		if not list.is_empty():
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return c.s.mates.find(a) < c.s.mates.find(b))
			var old := r.warden
			r.warden = list[shift % list.size()]
			h.shift = shift
			for o: Dictionary in [old, r.warden]:
				var p: Person = c.s.person(o) if not o.is_empty() else null
				if p:
					c.s._free(p)
					_back_to_post(p)
	elif not many and not r.warden.is_empty():
		r.warden = {}
	# Миску несёт кок, а нет его - кто свободен.
	var bed := c.s.person(r.m) if not r.m.has("me") else null
	var late: bool = G.folk.culprit.penance.due() if r.m.has("me") else due(r.m)
	if r.cook.is_empty() and late:
		if bed and bed.state == "sleep":
			bed._get_up()  # разбудят на еду
			bed.state = "sit"
		var list := _spare(r)
		var cooks := list.filter(func(o: Dictionary) -> bool: return o.get("role", "") == "cook" or str(o.get("trade", "")) == "cook")
		if not list.is_empty():
			r.cook = cooks[0] if not cooks.is_empty() else list[0]
			r.pour = 0.0
			var p := c.s.person(r.cook)
			if p:
				c.s._free(p)


## Пора в дорогу: на судне - когда берег близко и шлюпки свободны, на суше - когда острог рядом.
func _depart(r: Run, sea: bool) -> void:
	var h: Dictionary = r.m.held
	if not sea:
		var v := Court.gaol(c.at(r.m), GAOL if r.m.has("me") else GATE)
		if not v.is_empty():
			h.to = v.id
			_step(r, "march")
			_man(r)
		return
	var v := c.s.vessel
	if not c.s.boats.is_empty() or c.s.ashore or v.linear_velocity.length() > 1.4 or r.t < 4.0:
		return
	var land := Vector3.INF
	if h.what == "jail":
		var to := Court.gaol(v.global_position, SHORE + 60.0)
		if to.is_empty():
			return
		h.to = to.id
		land = _beach(v.global_position, G.vec(to.prison[0]))
	else:
		land = Exodus.shore_near(v.global_position, SHORE)
	if land == Vector3.INF:
		return
	h.land = G.arr(land)
	_step(r, "out")


## Где причалить, чтобы до ворот было ближе.
static func _beach(from: Vector3, gate: Vector3) -> Vector3:
	var best := Vector3.INF
	var bd := 1e9
	for i in 32:
		for d: float in [6.0, 14.0, 24.0, 36.0, 50.0, 66.0, 84.0, 104.0, 126.0]:
			var p := gate + Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0)) * d
			if not Exodus.land(p.x, p.z):
				continue
			var w := Squad.bank_of(p, 9.0)
			if w == Vector3.INF:
				continue
			var e := d + p.distance_to(from) * 0.45
			if e < bd:
				bd = e
				best = Vector3(p.x, G.world.top(p.x, p.z), p.z)
	return best


# --- переходы


## Шаг кончился: что следом.
func _arrived(r: Run) -> void:
	var h: Dictionary = r.m.held
	var q := c.s.person(r.m)
	match str(h.step):
		"seize":
			if q:
				q.tied = true
			_step(r, "lead")
			if h.by != "" and h.how == "rope" and c.s.host == null and not r.m.has("me") and _reachable(r):
				h.seen = true
				_step(r, "bring")
		"lead":
			if q:
				q.tied = h.how != "hold"
				G.snd.at("door_close" if h.how == "hold" else "creak1", q.global_position, -4.0)
			_step(r, "in")
			if h.what == "sit" and float(h.until) <= 0.0:
				h.until = G.sky.time + int(h.days)
		"out":
			if q:
				q.tied = false
			if h.has("camp") and _at_sea(r.m):
				h.land = h.camp
				_launch(r)
			elif h.get("tent", false) and h.what in ["sit", ""] and not c.on_ship(r.m):
				_to_camp(r)  # свели по сходням: он ещё не отсидел, на берегу его ждёт то же место у костра
			elif (_at_sea(r.m) and h.what in ["cast", "jail"] or h.get("tent", false) and h.what in ["sit", ""]) and h.has("land"):
				if q:
					q.tied = true  # руки вяжут уже на палубе
				_launch(r)
			elif h.what == "cast":
				_part(r)
			elif not _me_over(r, "free"):
				var men := r.men.duplicate()
				c.freed(r.m)
				stop(r.m)
				for o: Dictionary in men:
					var p := c.s.person(o)
					if p:
						_back_to_post(p)


## Сошёл на берег вслед за командой, на шлюпке или по сходням: к костру, и сидит там связанный, пока не снимутся.
func _to_camp(r: Run) -> void:
	var h: Dictionary = r.m.held
	for o: Dictionary in [r.m] + r.men:
		o.erase("watch")
	h.erase("tent")
	h.erase("land")
	h.erase("spot")
	h.how = "rope"
	r.boat = null
	r.gang = []
	r.m.job = "own"
	var q := c.s.person(r.m)
	if q:
		q.tied = true
	_step(r, "lead" if h.what != "free" else "out")  # простили, пока везли, - развяжут на берегу


## Снимаются с лагеря: арестанта к шлюпке ведут двое. Возвращает его и конвойных - им садиться вместе.
func to_boats(m: Dictionary) -> Array:
	var r := of(m)
	if r == null or c.on_ship(m):
		return []
	_let_go(r)
	m.held.erase("toil")
	_step(r, "walk")
	_man(r)
	var q := c.s.person(m)
	if q:
		c.s._free(q)
		q._get_up()
		q.tied = true
	return [m] + r.men


## Старший поведёт к игроку, если тот на той же земле и недалеко.
func _reachable(r: Run) -> bool:
	var p := G.player
	return p.vehicle == null and p.deck == null and not p.dead and c.at(r.m).distance_to(p.global_position) < 260.0 and Exodus._dry(c.at(r.m), p.global_position)


## Спускают шлюпку: в ней он и конвой, остальные у борта.
func _launch(r: Run) -> void:
	var h: Dictionary = r.m.held
	var land := G.vec(h.land)
	var v := c.s.vessel
	var who := r.men.duplicate() if r.m.has("me") else [r.m] + r.men
	r.gang = gangway(v, land)
	if not r.gang.is_empty():
		_step_off(r, who)
		return
	var craft := c.s.boat_for(1 + r.men.size())
	if craft.is_empty() and c.s.host:
		craft = [null]  # у чужого судна своя шлюпка всегда на палубе
	if craft.is_empty() and land.distance_to(v.global_position) > v._wide + 30.0:
		if not h.get("told", false):
			h.told = true
			G.say(Lang.t("%s: шлюпки нет, и связать плот не из чего. Подойди к берегу ближе") % r.m.name, "bad")
		_step(r, "lead")
		return
	for o: Dictionary in who:
		var q := c.s.person(o)
		if q == null:
			continue
		c.s._free(q)
		var b := q.brain as Mate
		b.shore = true
		b.ship = null
		b.post = {}
		b._goal = {}
	r.boat = Lighter.launch(c.s, who, land, 1, craft[0] if not craft.is_empty() else null)
	r.boat._step = "wait"
	r.boat._put(r.boat._side(1.0), v.global_rotation.y)
	c.s.boats.append(r.boat)
	if r.m.has("me"):
		r.boat._take_me()
	r.gaze = G.sky.time + 0.12
	h.step = "boat"
	r.t = 0.0
	if not r.m.has("me"):
		G.say(Lang.t("Спускаем шлюпку: %s, с ним конвой") % r.m.name)


## Обратно на судно: конвойные идут к своей шлюпке, а уплыла - к берегу подгоняют другую.
func embark(r: Run) -> void:
	var near := c.around(r.m)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return c.at(a).distance_to(c.at(r.m)) < c.at(b).distance_to(c.at(r.m)))
	var men: Array = near.filter(func(o: Dictionary) -> bool:
		var q := c.s.person(o)
		return q != null and (q.brain as Mate).shore).slice(0, 2)
	if men.is_empty():
		men = near.slice(0, 2)
	if not is_instance_valid(r.boat):
		r.boat = Lighter.launch(c.s, men, c.at(r.m), 1, null)
		r.boat._step = "land"
		r.boat._put(r.boat._shore(), 0.0)
	r.boat.men = men
	for o: Dictionary in men:
		var q := c.s.person(o)
		if q:
			var b := q.brain as Mate
			b.shore = true
			b.ship = null
			b.post = {}
	r.warden = {}
	r.cook = {}
	if not r.boat in c.s.boats:
		c.s.boats.append(r.boat)
	r.men = men.duplicate()
	r.m.held.step = "aboard"
	r.idle = 0.0
	r.left = 1e9
	r.t = 0.0


## Причал или берег у самого борта: [место у борта в осях судна, место на суше]. Пусто - без шлюпки не сойти.
static func gangway(v: Vehicle, to: Vector3) -> Array:
	var x := (v.global_transform.affine_inverse() * to).x
	var best := []
	var bd := 1e9
	for e: float in [signf(x) if absf(x) > 0.1 else 1.0, -signf(x) if absf(x) > 0.1 else -1.0]:
		for p: Vector3 in _rail(v, e):
			var a := v.global_transform * p
			var out := (v.global_basis.x * Vector3(1, 0, 1)).normalized() * e
			for i in range(3, 14):
				var q := a + out * i * 0.5
				var hit := G.ray(q + Vector3(0, 1.6, 0), q - Vector3(0, 3.2, 0), G.LAYER_BUILD | G.LAYER_TERRAIN)
				if hit.is_empty() or _aboard(v, hit.collider, q) or (hit.position as Vector3).y < G.water.level(q) + 0.15:
					continue
				var d := i * 0.5 + (hit.position as Vector3).distance_to(to) * 0.05
				if d < bd:
					bd = d
					best = [p, hit.position]
				break
		if not best.is_empty():
			return best
	return best


## Своё же судно за сушу не считают: ни борт с галереей, ни шлюпку на балках.
static func _aboard(v: Vehicle, n: Node, at: Vector3) -> bool:
	var p := v.global_transform.affine_inverse() * at
	if absf(p.x) < v._wide * 0.5 + 0.2 and absf(p.z) < v._len * 0.5:
		return true
	while n:
		if n is Vehicle or n is LooseItem:
			return true
		n = n.get_parent()
	return false


## По сходням: сперва передний, за ним арестант, последним второй конвойный.
func _step_off(r: Run, who: Array) -> void:
	var h: Dictionary = r.m.held
	var v := c.s.vessel
	var a := v.global_transform * (r.gang[0] as Vector3)
	for o: Dictionary in who:
		var q := c.s.person(o)
		if q == null:
			continue
		c.s._free(q)
		var b := q.brain as Mate
		b.shore = true
		b.ship = null
		b.post = {}
		b._goal = {}
		b.trip = Trip.walk(PackedVector3Array([a, r.gang[1]]))
		b.trip.after = func() -> void: q.collision_layer = G.LAYER_BODY
	h.how = "rope"
	G.snd.at("place_wood2", a, -2.0)
	G.say(Lang.t("%s: ведут на берег по сходням") % r.m.name)
	_step(r, "march" if h.what == "jail" else "part" if r.m.has("me") else "out")


## Высадили: развязали, и ступай. Зла не держит - знает, за что.
func _part(r: Run) -> void:
	if _me_over(r, "part"):
		return
	var m := r.m
	var q := c.s.person(m)
	var h: Dictionary = m.held
	var p := c.at(m)
	if q:
		q.tied = false
		q._get_up()
	m.erase("held")
	m.at = G.arr(p)
	G.folk.exodus.depart([m], p, "free" if h.just else "cast", c.s.known.keys()).t = 0.0
	c.s.mates.erase(m)
	c.note((Lang.t("%s: что ж, заслужил. Прощайте") if h.just else Lang.t("%s: ни за что гонишь. Запомню")) % m.name, "", "" if h.just else "bad")
	_homeward(r)


## Игрока довели до конца: held.over говорит, чем кончилось (free - выпустили, part - высадили, jail - стоит у ворот острога). Что с ним
## будет дальше, решает тот, кто его судил; запись held он и снимет.
func _me_over(r: Run, how: String) -> bool:
	if not r.m.has("me"):
		return false
	r.m.held.over = how
	r.m.held.step = "over"
	_homeward(r)
	return true


## Конвой свободен: на судно - к шлюпке, на суше - по своим делам.
func _homeward(r: Run) -> void:
	if is_instance_valid(r.boat) or not r.gang.is_empty():
		r.home = true
		r.t = 0.0
		if is_instance_valid(r.boat):
			r.boat.men = r.men.duplicate()
	else:
		_let_go(r)
		if is_instance_valid(r.bonds):
			r.bonds.queue_free()
		runs.erase(Court.key(r.m))


## Конвойные погибли на берегу: вернуться некому. Команда их больше не ждёт, а шлюпка лежит, пока на неё смотрят.
func _nobody(r: Run) -> void:
	r.home = false
	r.men = []
	if is_instance_valid(r.boat):
		r.boat.forsake()


## Сдали страже: теперь он сиделец этой деревни, со своим сроком.
func _handover(r: Run) -> void:
	if _me_over(r, "jail"):
		return
	var m := r.m
	var h: Dictionary = m.held
	var v: Dictionary = G.folk.villages.get(h.get("to", ""), {})
	if v.is_empty() or not v.has("prison"):
		h.what = ""
		_step(r, "lead")
		return
	var q := c.s.person(m)
	var rec := {"index": int(m.index), "from": m.village, "name": m.name, "why": int(Court.KINDS[h.k].crime), "t": G.sky.time + (4.0 if Court.KINDS[h.k].heavy else 2.0)}
	if m.has("who"):
		rec.who = m.who
	(v.get_or_add("convicts", []) as Array).append(rec)
	m.erase("held")
	c.s.mates.erase(m)
	if h.just:
		v.rep = int(v.rep) + 1
	if q:
		q.tied = false
		G.folk.jail.admit(v, rec, q)
	c.note(Lang.t("%s: стража приняла, %s. Просидит дней: %d") % [v.name, m.name, roundi(float(rec.t) - G.sky.time)], "", "ok" if h.just else "bad")
	_homeward(r)


## Людей рядом не видно: каждый шаг занимает столько же, сколько занял бы на глазах.
func _by_clock(r: Run, dt: float) -> void:
	var h: Dictionary = r.m.held
	r.skip += dt
	match str(h.step):
		"seize", "lead", "out":
			if r.skip > 25.0:
				if h.step == "out" and h.get("tent", false):
					# Вдали от глаз довезли по часам.
					for o: Dictionary in [r.m] + r.men:
						o.erase("watch")
						o.at = h.land
					h.erase("tent")
					h.erase("land")
					h.how = "rope"
					_step(r, "in")
				elif h.step == "out" and h.has("land") and h.what in ["cast", "jail"]:
					if h.what == "jail":
						_handover(r)
					else:
						r.m.at = h.land
						_part(r)
				else:
					_arrived(r)
		"walk", "trial":
			_step(r, "in")
		"bring":
			# Идут к игроку по прямой, пока не покажутся.
			for o: Dictionary in [r.m] + r.men:
				if c.s.person(o) == null:
					var p := G.vec(o.at)
					var v := (G.player.global_position - p) * Vector3(1, 0, 1)
					p += v.limit_length(1.7 * dt)
					o.at = G.arr(Vector3(p.x, G.world.top(p.x, p.z), p.z))
			if r.skip > 400.0:
				_step(r, "in")
		"march":
			if r.skip > 60.0:
				_handover(r)
		"in":
			if due(r.m):
				_feed_far(r.m)
			if h.what == "cast" and _at_sea(r.m) or h.what == "jail":
				r.t += dt
				_depart(r, _at_sea(r.m))


func _feed_far(m: Dictionary) -> void:
	m.held.ate = G.sky.time
	for id in Squad.EAT:
		if c.s.count(id) > 0:
			c.s.add(id, -1)
			m.fed = G.sky.time
			return
		if c.s.sea and is_instance_valid(c.s.vessel) and Hold.take(c.s.vessel, id):
			m.fed = G.sky.time
			return


# --- на палубе


## Где держать на этом судне: {how, at, yaw, guard: {at, yaw}, side}. Самый нижний настил с крышей над головой, в стороне от люка, груза и
## гамаков. Нет такого - у мачты.
static func cell(v: Vehicle) -> Dictionary:
	var id := v.get_instance_id()
	var was: Array = _cells.get(id, [])
	if not was.is_empty() and int(was[0]) == v.rev:
		return was[1]
	if _cells.size() > 12:
		_cells.clear()
	# Судно побили или подлатали: место держим прежнее, если оно ещё годится, иначе сидельца перекинуло бы в другой угол трюма.
	var out := _cell(v, was[1].at if not was.is_empty() else Vector3.INF)
	_cells[id] = [v.rev, out]
	return out


static var _cells: Dictionary = {}


static func _cell(v: Vehicle, keep := Vector3.INF) -> Dictionary:
	var best := {}
	var bs := 1e9
	var all := Berth.levels(v)
	# Что может мешать: обшивку, набор и настил отбираем заранее, иначе на большом судне это миллион проверок разом.
	var stuff: Array[Build.Piece] = v.parts.filter(func(q: Build.Piece) -> bool:
		var f: String = q.data.get("form", "")
		return not f in ["deck", "skin", "inner", "keel", "rib", "beam", "cap", "trim"] and (q.fix != "" or f in ["grate", "bulk", "mast"] or q.item in ["ladder", "mast", "cannon"]))
	for i in all.size():
		var l: Dictionary = all[i]
		var tall := float(l.above) - float(l.y)
		if tall < 1.45 or tall > 5.0:
			continue
		for k: int in l.wide:
			var z := (k + 0.5) * 0.25
			var w := Berth.breadth(l, z - 0.65, z + 0.65)
			for e: float in [-1.0, 1.0]:
				var edge := float(w[1]) if e > 0.0 else -float(w[0])
				if edge < 1.05:
					continue
				var p := Vector3(e * (edge - 0.55), float(l.y) + 0.02, z)
				# Над головой должна быть палуба, а рядом - ни груза, ни пушки, ни люка, ни чужой койки.
				if not all.any(func(o: Dictionary) -> bool: return float(o.y) > float(l.y) + 1.2 and o.wide.has(k)) or Berth.private(v, p):
					continue
				var free := true
				for q in stuff:
					var d := q.xf.origin - p
					if d.y > -0.5 and d.y < 1.7 and Vector2(d.x, d.z).length() < 0.75 + minf(1.2, maxf(q.size.x, q.size.z) * 0.5):
						free = false
						break
				if not free:
					continue
				var s := i * 6.0 - absf(z) * 0.6 - (100.0 if keep != Vector3.INF and p.distance_to(keep) < 0.3 else 0.0)
				if s < bs:
					bs = s
					best = {"how": "hold", "at": p, "yaw": PI * 0.5 * e, "side": e, "guard": {"at": Vector3(p.x - e * 1.35, p.y, z + 0.35), "yaw": -PI * 0.5 * e}}
	if not best.is_empty():
		return best
	var mast := Vector3(0, 0, -v._len * 0.2)
	for p in v.parts:
		if p.item == "mast" and p.data.get("step", "") != "bow":
			mast = p.xf.origin
			break
	var at := Mate.on_deck(v, mast + Vector3(0, 0, 0.34)) if v.is_inside_tree() else mast
	return {"how": "mast", "at": Vector3(mast.x, at.y, mast.z + 0.34), "yaw": PI, "side": 0.0, "guard": {"at": Mate.on_deck(v, mast + Vector3(0.9, 0, 1.2)), "yaw": 0.6}}


## Человек на судне. true - занят стражей или сам под ней.
func ship(b: Mate, q: Person, dt: float) -> bool:
	if runs.is_empty():
		return false
	if b.m.has("held"):
		var r: Run = runs.get(Court.key(b.m))
		if r:
			_ship_held(r, b, q, dt)
			return true
	var d := duty(b.m)
	if d.is_empty():
		return _gaze(b, q, dt)
	var r: Run = d[0]
	if not r.m.has("held"):
		return false
	match str(d[1]):
		"front", "back":
			return _ship_guard(r, b, q, dt, d[1] == "front")
		"warden":
			var g: Dictionary = cell(b.ship).guard
			if b._walk(q, g, dt):
				q.state = "sit" if q.has_meta("nods") else "work"
				b.task = "" if q.has_meta("nods") else "wait"
				b.stride = 0.0
			return true
		"hunt":
			return _ship_hunt(r, b, q, dt)
		"cook":
			if r.pour < 1.6:
				# Сперва к камбузу: налить в миску и зачерпнуть воды.
				if b._walk(q, _kettle(b.ship, b.post.at), dt):
					r.pour += dt
					b.stride = 0.0
					q.state = "work"
					b.task = "cook"
				return true
			_tray(q, true)
			_dish(r, q, b._walk(q, {"at": (cell(b.ship).guard.at as Vector3) + Vector3(0, 0, -0.75), "yaw": cell(b.ship).guard.yaw}, dt), dt)
			return true
	return false


func _ship_held(r: Run, b: Mate, q: Person, dt: float) -> void:
	var h: Dictionary = r.m.held
	var place := cell(b.ship)
	b.stride = 0.0
	b.task = ""
	b._clear_dish()
	b._meal = 0.0
	match str(h.step):
		"seize":
			q.state = "idle"
			if _hands_on(r, q, dt):
				_arrived(r)
		"lead":
			_mark(r.trail, b.post.at)
			var there := b._walk(q, place, dt * PACE / 1.7)
			b.stride = 0.0 if there else PACE
			if there:
				_arrived(r)
		"run":
			_ship_run(r, b, q, dt)
		"in":
			if h.get("toil", false):
				# Выводят за решётку: черпает воду тут же, в трюме.
				if b._walk(q, {"at": (place.guard.at as Vector3) + Vector3(0, 0, -1.0), "yaw": 0.0}, dt * PACE / 1.7):
					b.stride = 0.0
					_bail(r, b, q, dt)
				return
			b.post.at = (b.post.at as Vector3).move_toward(place.at, 1.4 * dt)
			b.post.yaw = lerp_angle(float(b.post.yaw), float(place.yaw) + (PI if place.how == "hold" else 0.0), 1.0 - exp(-dt * 4.0))
			var hour := G.sky.hour()
			q.state = "idle" if place.how == "mast" and hour > 5.5 and hour < 22.5 else "sit"
		"out":
			var up := _open_deck(b.ship)
			_mark(r.trail, b.post.at)
			if r.ready < 0.0 or r.t < 2.0 or not _close(r, q, 2.4):
				if r.t < 14.0:
					q.state = "idle"
					return  # караул открывает, конвой подходит
			var there := b._walk(q, up, dt * PACE / 1.7)
			b.stride = 0.0 if there else PACE
			if there:
				q.state = "idle"
				r.ready += dt
				if r.ready > 1.8:
					_arrived(r)
		_:
			q.state = "idle"


## Арестант у воды: зачерпнул ведро, подал наверх - и так, пока в трюме не сухо.
func _bail(r: Run, b: Mate, q: Person, dt: float) -> void:
	if b.ship.water < Repair.DRY:
		q.state = "idle"
		return
	r.pail += dt
	q.state = "work"
	b.task = "lift"
	b.tool = "bucket" if r.pail < 1.3 else "bucket_water"
	if r.pail > 2.6:
		r.pail = 0.0
		b.s.mend._scoop(b.ship, Repair.PAIL)
		G.snd.any("splash", 3, q.global_position, -13.0)


## Светлое место на верхней палубе, куда выводят: у мачты или посередине.
static func _open_deck(v: Vehicle) -> Dictionary:
	var id := v.get_instance_id()
	if not _tops.has(id) or int(_tops[id][0]) != v.rev:
		if _tops.size() > 12:
			_tops.clear()
		_tops[id] = [v.rev, {"at": Mate.on_deck(v, Vector3(v._wide * 0.22, 0, v._len * 0.04)), "yaw": -PI * 0.5}]
	return _tops[id][1]


static var _tops: Dictionary = {}


## Оба конвойных рядом и уже взяли за руки.
func _hands_on(r: Run, q: Person, dt: float) -> bool:
	if _close(r, q, 1.5) or r.t > 30.0:
		r.ready += dt
	return r.ready > 2.0


func _close(r: Run, q: Node3D, far: float) -> bool:
	return r.men.all(func(o: Dictionary) -> bool:
		var p := c.s.person(o)
		return p == null or p.global_position.distance_to(q.global_position) < far)


static func _mark(trail: PackedVector3Array, p: Vector3) -> void:
	if trail.is_empty() or trail[-1].distance_to(p) > 0.12:
		trail.append(p)
		if trail.size() > 90:
			trail.remove_at(0)


## Точка на следу, отстоящая от его конца на d.
static func _behind(trail: PackedVector3Array, d: float) -> Vector3:
	var i := trail.size() - 1
	while i > 0:
		var s := trail[i].distance_to(trail[i - 1])
		if s >= d:
			return trail[i].move_toward(trail[i - 1], d)
		d -= s
		i -= 1
	return trail[0] if not trail.is_empty() else Vector3.INF


## Точка впереди по дороге, которой он пойдёт.
static func _ahead(from: Vector3, way: Array, d: float) -> Vector3:
	var p := from
	for q: Vector3 in way:
		var s := p.distance_to(q)
		if s >= d:
			return p.move_toward(q, d)
		d -= s
		p = q
	return p


func _ship_guard(r: Run, b: Mate, q: Person, dt: float, front: bool) -> bool:
	var h: Dictionary = r.m.held
	var o := _post_of(r, b.ship)
	if o == Vector3.INF:
		return false
	var way := _path_of(r)
	if front and r.m.has("me"):
		_mark(r.trail, o)
	b.task = ""
	if h.step == "seize" or h.step == "out" and way.is_empty() and r.ready <= 0.0 and r.t < 14.0:
		# Подходят с двух сторон.
		var to := o + Vector3(0, 0, -0.72 if front else 0.72)
		if h.step == "out" and h.how == "hold":
			to = o + Vector3(-float(cell(b.ship).side) * 1.05, 0, -0.35 if front else 0.45)
		if b._walk(q, {"at": to, "yaw": atan2(to.x - o.x, to.z - o.z)}, dt * 1.25):
			b.stride = 0.0
			q.state = "work" if h.step == "seize" else "idle"
			b.task = "tie" if h.step == "seize" else ""
		else:
			b.stride = 2.1
		return true
	if r.m.has("me") and h.step == "toil":
		# На работах один стоит рядом и смотрит, второй поодаль.
		var away := 1.9 if front else 3.4
		if (b.post.at as Vector3).distance_to(o) > away:
			b._walk(q, {"at": o, "yaw": 0.0}, dt)
		else:
			b._goal = {}
			b._path = []
			b.stride = 0.0
			q.state = "idle"
			b.post.yaw = lerp_angle(float(b.post.yaw), atan2(b.post.at.x - o.x, b.post.at.z - o.z), 1.0 - exp(-dt * 5.0))
		return true
	if front and r.m.has("me") and h.step in ["lead", "out"]:
		# Впереди игрока конвойный идёт сам, поглядывая назад.
		if (b.post.at as Vector3).distance_to(o) < 3.4 and b._walk(q, {"at": cell(b.ship).guard.at if h.step == "lead" else _open_deck(b.ship).at, "yaw": 0.0}, dt * PACE / 1.7):
			b.stride = 0.0
		return true
	var to := _ahead(o, way, GAP) if front else _behind(r.trail, GAP)
	if to == Vector3.INF:
		to = o + Vector3(0, 0, GAP)
	if front and way.is_empty():
		to = b.post.at if (b.post.at as Vector3).distance_to(o) < 1.6 else o + Vector3(0.7, 0, 0.5)
	var was: Vector3 = b.post.at
	b.post.at = was.move_toward(to, 2.2 * dt)
	var v := (b.post.at as Vector3) - was
	b.stride = v.length() / maxf(dt, 0.001)
	b._goal = {}
	b._path = []
	if G.flat(v).length() > 0.002:
		b.post.yaw = lerp_angle(float(b.post.yaw), atan2(-v.x, -v.z), 1.0 - exp(-dt * 9.0))
	else:
		b.post.yaw = lerp_angle(float(b.post.yaw), atan2(b.post.at.x - o.x, b.post.at.z - o.z), 1.0 - exp(-dt * 5.0))
	q.state = "walk" if b.stride > 0.2 else "idle"
	return true


## Свободные стоят у борта и смотрят вслед шлюпке, пока она отходит, и ещё немного.
func _gaze(b: Mate, q: Person, dt: float) -> bool:
	for k: String in runs:
		var r: Run = runs[k]
		if not is_instance_valid(r.boat) or r.home or G.sky.time > r.gaze or r.boat._step == "row" and r.boat._t > GAZE or r.boat._step in ["land", "board", "home", "raise"]:
			continue
		if b.m.role == "helm" and c.s.go or c.s.alert != "" or b.ship != c.s.vessel:
			return false
		var i := c.s.mates.find(b.m)
		var l := b.ship.global_transform.affine_inverse() * r.boat.global_position
		var e := signf(l.x) if absf(l.x) > 0.2 else 1.0
		var spots := _rail(b.ship, e)
		if spots.is_empty():
			return false
		var at: Vector3 = spots[i % spots.size()]
		if b._walk(q, {"at": at, "yaw": atan2(at.x - l.x, at.z - l.z)}, dt):
			q.state = "idle"
			b.stride = 0.0
			if i % 4 == 0 and r.boat._step == "row" and r.boat._t < 6.0:
				q._wave = 0.4
		return true
	return false


static func _rail(v: Vehicle, e: float) -> Array:
	var id := "%d %d" % [v.get_instance_id(), int(e)]
	if not _rails.has(id) or int(_rails[id][0]) != v.rev:
		if _rails.size() > 12:
			_rails.clear()
		var out := []
		for i in 8:
			var z := (i - 3.5) * minf(0.9, v._len * 0.07)
			var top := Berth.levels(v)
			var x := 0.0
			if not top.is_empty():
				var w := Berth.breadth(top[-1], z - 0.2, z + 0.2)
				x = (float(w[1]) if e > 0.0 else float(w[0])) - e * 0.42
			var p := Mate.on_deck(v, Vector3(x if absf(x) > 0.3 else e * v._wide * 0.3, 0, z))
			out.append(p)
		_rails[id] = [v.rev, out]
	return _rails[id][1]


static var _rails: Dictionary = {}


## Миска в левой руке, кружка в правой.
static func _tray(q: Person, on: bool) -> void:
	q.tray = on
	var was := q._sk.get_node_or_null("tray")
	if on == (was != null):
		return
	if was:
		was.name = "gone"
		was.queue_free()
		return
	var a := BoneAttachment3D.new()
	a.name = "tray"
	q._sk.add_child(a)
	a.bone_name = "handL"
	var m := G.item_model({"id": "stew", "n": 1}, a)
	m.position = Vector3(0, -0.02, -0.10)
	m.rotation.x = deg_to_rad(-75.0)
	m.scale = Vector3.ONE * 1.25
	var b := BoneAttachment3D.new()
	a.add_child(b)
	b.set_use_external_skeleton(true)
	b.set_external_skeleton(NodePath("../.."))
	b.bone_name = "handR"
	var k := G.model("", b)
	k.mesh = Tavern.mug()
	k.position = Vector3(0, -0.04, -0.09)
	k.rotation.x = deg_to_rad(-75.0)


## Откуда кок берёт еду и воду: камбуз, а нет его - бочка или бочонок.
static func _kettle(v: Vehicle, from: Vector3) -> Dictionary:
	var g := Galley.of(v)
	if g:
		var f := g.xf.basis.z
		return {"at": g.xf.origin + f * 0.72 - Vector3(0, Galley.SIZE.y * 0.5 - 0.02, 0), "yaw": g.xf.basis.get_euler().y}
	for p in v.parts:
		if p.item == "barrel" or p.fix == "lashed" and p.data.has("st") and p.data.st.id == "keg":
			var l := Berth.level_at(v, p.xf.origin.y)
			return {"at": Vector3(p.xf.origin.x * 0.5, float(l.get("y", p.xf.origin.y)) + 0.02, p.xf.origin.z + 0.7), "yaw": 0.0}
	return {"at": from, "yaw": 0.0}


## Кок с миской: дошёл - поставил, арестант ест.
func _dish(r: Run, q: Person, there: bool, dt: float) -> void:
	var p := body(r.m)
	if not there or p == null:
		return
	q.state = "idle"
	r.fed += dt
	if r.fed < 1.2:
		return
	_tray(q, false)
	r.fed = 0.0
	r.m.held.ate = G.sky.time
	if r.m.has("me"):
		r.m.fed = G.sky.time
		G.folk.culprit.penance.served(q)
		r.cook = {}
		_back_to_post(q)
		return
	var b := (p as Person).brain as Mate
	var was := float(r.m.fed)
	b._eat(p)
	b._rest = 0.0
	if float(r.m.fed) == was:
		r.m.fed = G.sky.time - Squad.MEAL * 0.6  # каши не было, но сухарь нашёлся
	(p as Person).cup = false
	(p as Person).tied = false  # на еду развязывают
	(p as Person).dine(9.0)
	r.sip = 16.5
	r.cook = {}
	_back_to_post(q)


# --- на суше


## [куда, как быстро]; пусто - живёт своей жизнью.
func land(b: Mate, q: Person, dt: float) -> Array:
	if runs.is_empty():
		return []
	_dt = dt
	if b.m.has("held"):
		var r: Run = runs.get(Court.key(b.m))
		return _land_held(r, b, q, dt) if r else []
	var d := duty(b.m)
	if d.is_empty():
		return _crowd(b, q)
	var r: Run = d[0]
	if r.home:
		return _go_home(r, b, q)
	match str(d[1]):
		"front":
			return _front(r, b, q)
		"hunt":
			var p := body(r.m)
			if p == null:
				return []
			q.state = "walk"
			return [Brain.to(q, p.global_position).normalized(), 4.3]
		"back":
			return _follow(r.trail, q, r) if r.m.held.step != "seize" and r.m.held.step != "out" else _come(r, b, q, 0.9)
		"warden":
			var p := body(r.m)
			if p == null:
				return []
			var to := p.global_position + Vector3(1.3, 0, 1.0)
			var v := Brain.to(q, to)
			if not r.there("warden", q, v.length(), 0.7, dt):
				q.state = "walk"
				return [v.normalized(), 1.7]
			if q.has_meta("nods"):
				q.state = "sit"  # клюёт носом
				return [Vector3.ZERO, 0.0]
			_face(q, p.global_position + Vector3(6.0 * sin(G.sky.time * 700.0), 0, 0), dt)
			q.state = "work"
			b.task = "wait"
			return [Vector3.ZERO, 0.0]
		"cook":
			var p := body(r.m)
			if p == null:
				return []
			if r.pour < 1.6:
				var f := G.fires.near_lit(p.global_position, 30.0)
				var at: Vector3 = f.global_position if f else c.s.depot if c.s.depot != Vector3.INF else q.global_position
				if Brain.to(q, at).length() > 1.5 and r.pour <= 0.0 and at.distance_to(p.global_position) < 45.0:
					q.state = "walk"
					return [Brain.to(q, at).normalized(), 1.8]
				r.pour += dt
				q.state = "work"
				b.task = "cook"
				return [Vector3.ZERO, 0.0]
			_tray(q, true)
			var v := Brain.to(q, p.global_position)
			var there := r.there("cook", q, v.length(), 1.1, dt)
			_dish(r, q, there, dt)
			if there:
				return [Vector3.ZERO, 0.0]
			q.state = "walk"
			return [v.normalized(), 1.5]
	return []


static func _face(q: Person, p: Vector3, dt: float) -> void:
	var f := p - q.global_position
	q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 6.0))


## Подойти к арестанту вплотную: вязать или развязывать.
func _come(r: Run, b: Mate, q: Person, side: float) -> Array:
	var p := body(r.m)
	if p == null:
		return [Vector3.ZERO, 0.0]
	var to := p.global_position + Basis(Vector3.UP, yaw_of(p)) * Vector3(side, 0, -0.1)
	var v := Brain.to(q, to)
	if v.length() > 0.55:
		q.state = "walk"
		return [v.normalized(), 3.2 if v.length() > 4.0 else 1.7]
	_face(q, p.global_position, 0.05)
	q.state = "work"
	b.task = "tie"
	return [Vector3.ZERO, 0.0]


## Идти по следу того, кто впереди.
func _follow(trail: PackedVector3Array, q: Person, _r: Run) -> Array:
	var to := _behind(trail, GAP * 1.6)
	if to == Vector3.INF:
		return [Vector3.ZERO, 0.0]
	var v := Brain.to(q, to)
	if v.length() < 0.35:
		q.state = "idle"
		return [Vector3.ZERO, 0.0]
	q.state = "walk"
	return [v.normalized(), clampf(v.length() * 2.0, 0.8, 5.0)]


## Кто ведёт: он знает дорогу, остальные - за ним.
func _front(r: Run, b: Mate, q: Person) -> Array:
	var h: Dictionary = r.m.held
	_mark(r.lead, q.global_position)
	var p := body(r.m)
	if r.m.has("me"):
		_mark(r.trail, G.player.global_position)
	var late := p != null and p.global_position.distance_to(q.global_position) > 4.5
	match str(h.step):
		"seize", "out":
			return _come(r, b, q, -0.9)
		"toil", "aboard":
			var v := Brain.to(q, G.player.global_position)
			q.state = "walk" if v.length() > 2.4 else "idle"
			if v.length() <= 2.4:
				_face(q, G.player.global_position, _dt)
				return [Vector3.ZERO, 0.0]
			return [v.normalized(), clampf(v.length(), 1.4, 4.4)]
		"lead":
			return _way(q, G.vec(h.get_or_add("spot", G.arr(_spot(r)))), 1.3, PACE if not late else 0.4)
		"walk":
			return b._follow(q)
		"bring":
			var v := Brain.to(q, G.player.global_position)
			if v.length() < 3.4 and p != null and p.global_position.distance_to(q.global_position) < 3.0:
				_trial(r)
				return [Vector3.ZERO, 0.0]
			q.state = "walk"
			return [v.normalized(), 0.5 if late else 1.8] if v.length() > 3.0 else [Vector3.ZERO, 0.0]
		"trial":
			return _stand(q, r.stage * Vector3(-1.5, 0, -2.3), G.player.global_position)
		"march":
			var g := gate(G.folk.villages[h.to])
			if Brain.to(q, g).length() < 1.8:
				r.ready += _dt
				q.state = "idle"
				if r.ready > 3.0:
					_handover(r)
				return [Vector3.ZERO, 0.0]
			return _way(q, g, 1.6, PACE * 1.3 if not late else 0.4)
	return [Vector3.ZERO, 0.0]


## Дорогу ищет сам шаг: в обход домов, оград и воды.
func _way(q: Person, to: Vector3, near: float, sp: float) -> Array:
	if Brain.to(q, to).length() < near:
		if not q._steps.is_empty():
			q._drop_steps()
		q.state = "idle"
		return [Vector3.ZERO, 0.0]
	if q._steps.is_empty() or (q._steps[0].go as Vector3).distance_to(to) > 1.0 and not q._steps[0].has("ok"):
		q._drop_steps()
		q._steps.assign([{"go": to, "r": near * 0.8, "do": "wait", "t": 0.1, "carry": "", "wait": 150.0}])
		q._on = false
		q._left = 0.0
	var f := q._follow(_dt)
	q.state = "walk" if f != Vector3.ZERO else "idle"
	return [f.normalized(), sp if f != Vector3.ZERO else 0.0]


func _land_held(r: Run, b: Mate, q: Person, dt: float) -> Array:
	var h: Dictionary = r.m.held
	b.task = ""
	b.tool = ""
	q._carry("")
	var front: Person = c.s.person(r.men[0]) if not r.men.is_empty() else null
	match str(h.step):
		"run":
			# От своих и подальше от огня.
			var away := Vector3.ZERO
			for o: Dictionary in r.hunters:
				var p := c.s.person(o)
				if p:
					away += (q.global_position - p.global_position) * Vector3(1, 0, 1) / maxf(1.0, p.global_position.distance_squared_to(q.global_position))
			if r.from != Vector3.INF:
				away += ((q.global_position - r.from) * Vector3(1, 0, 1)).limit_length(1.0) * 0.3
			if away.length() < 0.01:
				away = Vector3(sin(q.seed_v), 0, cos(q.seed_v))
			q.state = "walk"
			return [away.normalized(), 3.5 if r.m.get("weak", false) else 4.1]
		"seize":
			q.state = "idle"
			if front:
				_face(q, front.global_position, dt)
			if _hands_on(r, q, dt):
				_arrived(r)
			return [Vector3.ZERO, 0.0]
		"out":
			q.state = "idle" if not q._lying else q.state
			if q._lying:
				q._get_up()
			if _hands_on(r, q, dt):
				_arrived(r)
			return [Vector3.ZERO, 0.0]
		"boat":
			# Шлюпка легла на песок - дальше пешком.
			if is_instance_valid(r.boat) and r.boat._step == "land":
				if h.get("tent", false):
					_to_camp(r)
				elif h.what == "cast":
					h.how = "rope"
					_step(r, "out")
				else:
					_step(r, "march")
			return [Vector3.ZERO, 0.0]
		"lead", "walk", "bring", "march":
			_mark(r.trail, q.global_position)
			if h.step == "lead":
				var to := G.vec(h.get_or_add("spot", G.arr(_spot(r))))
				if Brain.to(q, to).length() < 1.6 or front == null and Brain.to(q, to).length() < 2.0:
					_arrived(r)
					return [Vector3.ZERO, 0.0]
			if h.step == "walk" and _settled(r, front):
				h.erase("spot")
				_step(r, "lead")
			if front == null:
				return _way(q, G.vec(h.spot), 1.2, PACE) if h.has("spot") else [Vector3.ZERO, 0.0]
			return _follow(r.lead, q, r)
		"trial":
			_talk(r, dt)
			return _stand(q, r.stage * Vector3(0, 0, -2.6), G.player.global_position)
		"in":
			if _moving(r):
				h.erase("spot")
				_step(r, "walk")
				_man(r)
				return [Vector3.ZERO, 0.0]
			var spot := G.vec(h.get_or_add("spot", G.arr(q.global_position)))
			var hour := G.sky.hour()
			if h.get("toil", false):
				if q._steps.is_empty():
					r.pour += dt
					if r.pour > 1.0:
						r.pour = 0.0
						q._steps.assign(c.s.work(q, ["log", "stone", "fiber"][int(G.sky.time * 6.0) % 3]))
						q._on = false
						q._left = 0.0
				if q._steps.is_empty():
					q.state = "idle"
					return [Vector3.ZERO, 0.0]
				var f := q._follow(dt)
				return [f, 1.5 if f != Vector3.ZERO and f != Vector3.INF else 0.0]
			if hour > 22.6 or hour < 5.2:
				if q.state != "sleep":
					q.lodging = Transform3D(Basis(Vector3.UP, q._yaw), Vector3(q.global_position.x, G.world.surface(q.global_position.x, q.global_position.z, q.global_position.y + 1.0), q.global_position.z))
					q.rolled = true
					q.home = q.global_position
					q.state = "sleep"
				return [Vector3.ZERO, 0.0]
			if Brain.to(q, spot).length() > 1.0:
				q.state = "walk"
				return [Brain.to(q, spot).normalized(), 1.3]
			q.state = "sit"
			return [Vector3.ZERO, 0.0]
	return [Vector3.ZERO, 0.0]


## Отряд идёт за игроком, а арестант сидит: пора поднимать его и вести следом.
func _moving(r: Run) -> bool:
	if r.m.job != "follow" or r.t < 3.0:
		return false
	return c.at(r.m).distance_to(G.player.global_position) > 15.0 and G.player.vehicle == null


## Игрок остановился надолго: сажают поблизости.
func _settled(r: Run, front: Person) -> bool:
	if front == null:
		return true
	if front.global_position.distance_to(G.player.global_position) < 6.0 and G.flat(G.player.velocity).length() < 0.4:
		r.ready += _dt
	else:
		r.ready = 0.0
	return r.ready > 5.0


## Есть ли куда вести игрока: горящий костёр или лагерь. Нет ни того, ни другого - сажают, где взяли.
func hearth(p: Vector3) -> bool:
	return not c.s.camp.is_empty() and (c.s.camp.at as Vector3).distance_to(p) < 60.0 or _blaze(p) != null


func _blaze(p: Vector3) -> Fire:
	var f: Fire = G.fires.near_lit(c.s.depot, 20.0) if c.s.depot != Vector3.INF and c.s.depot.distance_to(p) < 60.0 else null
	return f if f else G.fires.near_lit(p, 30.0)


## Куда посадить: к огню, а нет его - рядом с запасом или там, где стоят.
func _spot(r: Run) -> Vector3:
	var p := c.at(r.m)
	if r.m.has("me"):
		r.m.held.erase("here")
		if not hearth(p) and Exodus.land(p.x, p.z):
			r.m.held.here = true  # скажут, что садиться тут
			return p
	var o: Vector3 = p
	if str(r.m.get("job", "")) != "follow" and c.s.depot != Vector3.INF and c.s.depot.distance_to(p) < 60.0:
		o = c.s.depot
	if not c.s.camp.is_empty() and (c.s.camp.at as Vector3).distance_to(p) < 60.0:
		o = c.s.camp.at
	var f := G.fires.near_lit(o, 20.0)
	if f == null and r.m.has("me") and c.s.camp.is_empty():
		f = _blaze(p)
	if f:
		o = f.global_position
	for i in 12:
		var a := 0.7 + i * TAU / 12.0
		var q := o + Vector3(cos(a), 0, sin(a)) * (2.3 if f else 3.4)
		q.y = G.world.top(q.x, q.z)
		if Exodus.land(q.x, q.z) and absf(q.y - o.y) < 1.2 and G.ray(q + Vector3(0, 2.2, 0), q + Vector3(0, 0.4, 0), G.LAYER_BUILD | G.LAYER_TREE).is_empty():
			return c.s.cabins.outside(q)
	# Шлюпка встала на мели, а лагеря ещё нет: ведут на ближайшее сухое место, а не сажают в прибой.
	if not Exodus.land(p.x, p.z):
		for d: float in [6.0, 9.0, 13.0, 18.0, 24.0, 32.0, 42.0]:
			for i in 16:
				var a := i * TAU / 16.0
				var q := p + Vector3(cos(a), 0, sin(a)) * d
				q.y = G.world.top(q.x, q.z)
				if Exodus.land(q.x, q.z) and absf(q.y - p.y) < 4.0 and Person.fits(q + Vector3(0, 0.05, 0)):
					return q
	return p


## Где в этой деревне сдают: у двери острога, рядом со стражником.
static func gate(v: Dictionary) -> Vector3:
	var t := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))
	var p := t * Vector3(0.4, 0, -Jail.HALF - 1.9)
	p.y = G.world.top(p.x, p.z)
	return p


## Конвой возвращается к шлюпке: дошли - гребут на судно.
func _go_home(r: Run, b: Mate, q: Person) -> Array:
	b.task = ""
	if not r.gang.is_empty():
		var v := c.s.vessel
		if not is_instance_valid(v) or Brain.to(q, r.gang[1]).length() > 1.4 and r.t < 200.0:
			r.t += _dt / maxi(1, r.men.size())
			return _way(q, r.gang[1], 1.2, 1.9)
		b.trip = Trip.walk(PackedVector3Array([r.gang[1], v.global_transform * (r.gang[0] as Vector3)]))
		b.trip.after = func() -> void:
			b.shore = false
			b.ship = v
			b.post = {"at": r.gang[0], "yaw": 0.0}
			b._goal = {"at": Vector3.INF, "yaw": 0.0}
		r.men.erase(b.m)
		if r.men.is_empty():
			r.home = false
		return [Vector3.INF, 0.0]
	if not is_instance_valid(r.boat) or r.boat._step != "land":
		if not is_instance_valid(r.boat):
			b.shore = c.s.ashore
			_homeward(r)
		return []
	r.t += _dt / maxi(1, r.men.size())
	var all := r.men.all(func(o: Dictionary) -> bool:
		var p := c.s.person(o)
		return p == null or p.global_position.distance_to(r.boat.global_position) < 4.5)
	if all or r.t > 150.0:
		r.boat.recall()
		r.home = false
		r.men = []
		return []
	return _way(q, r.boat.global_position, 3.2, 1.9)


# --- суд


## Старший привёл виновного: все встают, он рассказывает, тот отвечает, игрок решает.
func _trial(r: Run) -> void:
	var p := G.player.global_position
	var q := c.s.person(r.m)
	var f := (q.global_position - p) * Vector3(1, 0, 1)
	var yaw := atan2(-f.x, -f.z)
	r.stage = Transform3D(Basis(Vector3.UP, yaw), p)
	r.said = 0
	r.m.held.step = "trial"
	r.t = 0.0
	r.ready = 0.0


static func _stand(q: Person, to: Vector3, face: Vector3) -> Array:
	var v := Brain.to(q, to)
	if v.length() > 0.45:
		q.state = "walk"
		return [v.normalized(), clampf(v.length() * 1.6, 0.7, 2.2)]
	_face(q, face, 0.05)
	q.state = "idle"
	return [Vector3.ZERO, 0.0]


## Свободные встают полукругом за спиной виновного.
func _crowd(b: Mate, q: Person) -> Array:
	for k: String in runs:
		var r: Run = runs[k]
		if not r.m.has("held") or r.m.held.step != "trial" or not q._steps.is_empty() or q.state == "sleep":
			continue
		if q.global_position.distance_to(r.stage.origin) > 30.0:
			continue
		var i := c.s.mates.filter(func(o: Dictionary) -> bool: return not o.has("held") and not o in r.men).find(b.m)
		var a := PI + (float(i) - 2.5) * 0.36
		return _stand(q, r.stage * (Vector3(0, 0, -2.6) + Vector3(sin(a), 0, cos(a)) * (2.5 + 0.5 * (i % 2))), r.stage * Vector3(0, 0, -2.0))
	return []


func _talk(r: Run, dt: float) -> void:
	var h: Dictionary = r.m.held
	if r.t < 0.5:
		r.ready = 0.0
	r.ready += dt
	if G.player.global_position.distance_to(r.stage.origin) > 26.0:
		h.erase("seen")
		_step(r, "lead")  # ушёл не дослушав: подождут
		return
	if r.ready < [2.2, 3.4, 3.2, 2.6, 1e9][r.said]:
		return
	r.ready = 0.0
	r.said += 1
	var boss: String = h.by
	var name: String = r.m.name
	match r.said:
		1:
			G.say(Lang.t("%s: командир, рассуди. %s: %s, %s") % [boss, name, Court.KINDS[h.k].n, ago(float(h.when))])
			_voice(r.men[0] if not r.men.is_empty() else {}, "talk")
		2:
			G.say(Lang.t("%s: при нём нашли %s") % [boss, h.found] if h.found != "" else Lang.t("%s: видел это %s") % [boss, h.saw] if h.saw != "" else Lang.t("%s: сам не видел, но больше некому") % boss)
			_voice(r.men[0] if not r.men.is_empty() else {}, "talk")
		3:
			G.say("%s: %s" % [name, excuse(r.m)], "" if h.just else "bad")
			_voice(r.m, "no" if not h.just else "talk")
		4:
			if G.hud.screen == null:
				G.hud.open("court", {"s": c.s, "m": r.m})


func _voice(m: Dictionary, what: String) -> void:
	var q: Person = c.s.person(m) if not m.is_empty() else null
	if q:
		G.snd.say(q, what)


## Что он скажет в своё оправдание: виноватый признаётся или юлит, невиновный отпирается.
static func excuse(m: Dictionary) -> String:
	var h: Dictionary = m.held
	if not h.just:
		return Lang.t("не я это! Кого хочешь спроси")
	var no := absi(hash([m.name, h.when])) % 3
	if h.k == "steal":
		return [Lang.t("голодно было, вот и взял. Виноват"), Lang.t("думал, не заметят. Верну, что осталось"), Lang.t("все берут, а попался я")][no]
	if h.k == "fight":
		return [Lang.t("он первый начал"), Lang.t("вспылил. Больше не трону"), Lang.t("за дело получил")][no]
	return [Lang.t("устал я, командир. Виноват"), Lang.t("с кем не бывает"), Lang.t("больше не повторится")][no]


static func ago(t: float) -> String:
	var d := G.sky.time - t
	return Lang.t("только что") if d < 0.06 else Lang.t("сегодня") if floorf(t) == floorf(G.sky.time) else Lang.t("вчера") if d < 1.6 else Lang.t("дней назад: %d") % roundi(d)


# --- побег


## Вырвался: тревога, и ловят все, кто рядом и свободен. Для игрока - то же самое: бежать ему надо самому.
func alarm(m: Dictionary) -> void:
	var r := of(m)
	if r == null or not m.has("held"):
		return
	var from := c.at(m)
	var sea := c.how(m) != "rope"
	_let_go(r)
	_step(r, "run")
	r.pace.clear()
	r.from = c.s.vessel.global_position if sea else from
	var q := body(m)
	if q is Person:
		(q as Person).tied = false
		(q as Person)._get_up()
	var list := _spare(r)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return c.at(a).distance_to(from) < c.at(b).distance_to(from))
	r.hunters = list.slice(0, 3)
	for o: Dictionary in r.hunters:
		var p := c.s.person(o)
		if p:
			c.s._free(p)
			p._get_up()
	if not r.hunters.is_empty() and from.distance_to(G.player.global_position) < 90.0:
		G.say(Lang.t("%s: держи его! Сбежал!") % r.hunters[0].name, "bad")
		_voice(r.hunters[0], "no")


## Поймали: обратно под замок, пайка вдвое меньше, срок больше, а за второй побег строже: за простое - острог или высадка.
static func harsher(h: Dictionary) -> void:
	h.tries = int(h.get("tries", 0)) + 1
	h.ration = 0.5
	if h.what == "sit":
		h.days = mini(5, int(h.days) + 1)
		h.until = float(h.until) + 1.0


func _pursue(r: Run, dt: float) -> void:
	var m := r.m
	var h: Dictionary = m.held
	var p := body(m)
	if m.has("me") and Breakaway.on():
		return  # он уже в шлюпке, и за ним гонятся
	r.t += dt
	if p == null:
		if r.t > 20.0:
			if G.rng.randf() < 0.5:
				_retaken(r)
			else:
				_gone(r)
		return
	if p.global_position.distance_to(r.from) > FREE:
		_gone(r)
		return
	for o: Dictionary in r.hunters:
		var q := c.s.person(o)
		# Связанный сидит среди лежанок: вплотную не подойти, а рукой достать можно.
		if q and r.there("hunt%d" % r.hunters.find(o), q, q.global_position.distance_to(p.global_position), 1.5, dt) and (q.global_position.distance_to(p.global_position) < 1.5 or Vector3(p.get("velocity")).length() < 1.0 and Chase.open(q, p.global_position)):
			_retaken(r)
			return
	if r.t > 70.0:
		if r.hunters.is_empty() or m.has("me"):
			_gone(r)
		else:
			_retaken(r)


func _retaken(r: Run) -> void:
	var m := r.m
	var h: Dictionary = m.held
	harsher(h)
	var by := r.hunters[0].name as String if not r.hunters.is_empty() else ""
	r.men = r.hunters.slice(0, 2)
	r.hunters = []
	var q := body(m)
	if q is Person:
		(q as Person).tied = true
	h.erase("spot")
	_step(r, "lead")
	c.retaken(m, by)


func _gone(r: Run, at := Vector3.INF) -> void:
	if _me_over(r, "gone"):
		return
	var m := r.m
	var p := c.at(m) if at == Vector3.INF else at
	stop(m)
	m.erase("held")
	m.at = G.arr(p)
	G.folk.exodus.depart([m], p, "bored", c.s.known.keys()).t = 0.0
	c.s.mates.erase(m)
	c.note(c.place(m) + Lang.t("%s сбежал, и след простыл. В отряд не вернётся") % m.name)


## Беглец на палубе: наверх, к борту и в воду, если берег рядом.
func _ship_run(r: Run, b: Mate, q: Person, dt: float) -> void:
	var spots := _rail(b.ship, 1.0 if c.s.mates.find(b.m) % 2 else -1.0)
	var to: Vector3 = spots[4]
	if not b._walk(q, {"at": to, "yaw": PI * 0.5 * -signf(to.x)}, dt * 1.7):
		b.stride = 3.0
		return
	b.stride = 0.0
	q.state = "idle"
	r.ready += dt
	if r.ready > 1.2:
		# Переваливается через борт и плывёт к берегу сам, на глазах.
		var s := b.ship
		var land_ := Exodus.shore_near(s.global_position, SHORE)
		b.ship = null
		b.post = {}
		b.shore = true
		_gone(r, land_)
		Boarding.dive(q, s, signf(to.x))


func _ship_hunt(r: Run, b: Mate, q: Person, dt: float) -> bool:
	var o := _post_of(r, b.ship)
	if o == Vector3.INF:
		return false
	if r.t < 1.0:
		return true  # не сразу сообразил
	if b._walk(q, {"at": o, "yaw": 0.0}, dt * 1.75):
		b.stride = 0.0
	else:
		b.stride = 3.0
	return true


# --- верёвка и решётка


func _look(r: Run) -> void:
	var near := c.at(r.m).distance_to(G.player.global_position) < 70.0 and (r.m.has("held") or r.home and not r.gang.is_empty())
	if near and not is_instance_valid(r.bonds):
		r.bonds = Bonds.new()
		r.bonds.r = r
		r.bonds.c = c
		G.folk.add_child(r.bonds)
	elif not near and is_instance_valid(r.bonds):
		r.bonds.queue_free()
		r.bonds = null


## Верёвка от связанных рук к тому, кто ведёт, петли вокруг мачты, решётка в углу трюма.
class Bonds extends Node3D:
	const ROPE := Color("c8a878")
	const IRON := Color("5a5f6b")

	var r: Run
	var c: Court
	var _line: MultiMeshInstance3D
	var _wrap: Node3D
	var _cage: Node3D
	var _gate: Node3D
	var _gang: MeshInstance3D  # сходни
	var _foot: AnimatableBody3D  # и опора в них

	func _ready() -> void:
		_line = G.many()
		_line.multimesh = MultiMesh.new()
		_line.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		var k := CylinderMesh.new()
		k.top_radius = 0.018
		k.bottom_radius = 0.018
		k.height = 1.0
		k.radial_segments = 6
		_line.multimesh.mesh = soft(k)
		_line.multimesh.instance_count = 8
		dye(_line, ROPE)
		add_child(_line)

	## Свет в мире считает общий материал, а стандартный остаётся чёрным. Ему нужны цвет вершин и вид поверхности в развёртке: 0 - простая.
	static func soft(m: PrimitiveMesh) -> Mesh:
		var a := m.get_mesh_arrays()
		if a.size() <= Mesh.ARRAY_VERTEX or a[Mesh.ARRAY_VERTEX] == null:
			return m  # рисовальщик ещё не отдал сетку: лучше простой вид, чем ошибка
		var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var uv := PackedVector2Array()
		uv.resize(n)
		var col := PackedColorArray()
		col.resize(n)
		col.fill(Color.WHITE)
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = col
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return out

	static func dye(n: GeometryInstance3D, col: Color) -> void:
		n.material_override = G.mat("solid")
		n.set_instance_shader_parameter("tint", col)

	func _exit_tree() -> void:
		if is_instance_valid(_cage):
			_cage.queue_free()
		if is_instance_valid(_wrap):
			_wrap.queue_free()

	## Игрок видит свои руки от первого лица, поэтому здесь только решётка, петли у мачты и верёвка к тому, кто ведёт.
	func _mine() -> void:
		var h: Dictionary = r.m.get("held", {})
		visible = not h.is_empty()
		var v: Vehicle = c.s.vessel if c.s.sea and is_instance_valid(c.s.vessel) and h.get("how", "rope") != "rope" else null
		_show_cage(v if v and h.how == "hold" else null)
		_show_wrap(v if v and h.how == "mast" and h.step == "in" and not h.get("loose", false) else null)
		var f: Person = c.s.person(r.men[0]) if not r.men.is_empty() else null
		_line.visible = f != null and G.folk.culprit.tied() and h.step in ["lead", "march"] and f.global_position.distance_to(G.player.global_position) < 7.0
		if _line.visible:
			_rope(f.global_transform * Vector3(0.30, 0.82, 0.05), G.player.eye() + Basis(Vector3.UP, G.player.yaw) * Vector3(0, -0.42, -0.42))

	func _rope(a: Vector3, to: Vector3) -> void:
		var sag := maxf(0.05, 0.45 - a.distance_to(to) * 0.12)
		var was := a
		for i in 8:
			var u := (i + 1) / 8.0
			var p := a.lerp(to, u) - Vector3(0, sin(u * PI) * sag, 0)
			_line.multimesh.set_instance_transform(i, _bar(was, p))
			was = p

	func _process(_dt: float) -> void:
		_show_gang()
		if r.m.has("me"):
			_mine()
			return
		var q := c.s.person(r.m)
		if q == null or not r.m.has("held"):
			_line.visible = false
			_show_cage(null)
			_show_wrap(null)
			return
		var h: Dictionary = r.m.held
		var b := q.brain as Mate
		var v: Vehicle = b.ship if is_instance_valid(b.ship) and not b.shore else null
		_show_cage(v if v and h.how == "hold" else null)
		_show_wrap(v if v and h.how == "mast" and h.step == "in" else null)
		var hand := q.wrists()
		# Верёвка в руке у того, кто ведёт.
		var f: Person = c.s.person(r.men[0]) if not r.men.is_empty() else null
		_line.visible = q.tied and f != null and h.step in ["lead", "walk", "bring", "march", "trial"] and f.global_position.distance_to(q.global_position) < 6.0
		if _line.visible:
			_rope(f.global_transform * Vector3(0.30, 0.82, 0.05), hand)

	func _show_gang() -> void:
		if r.gang.is_empty() or not is_instance_valid(c.s.vessel):
			return
		if _gang == null:
			_gang = MeshInstance3D.new()
			_gang.mesh = G.mesh("p_plank")
			_gang.material_override = G.mat("multi:built")
			_gang.top_level = true
			add_child(_gang)
			_foot = Wares.footing(self, Vector3((c.s.vessel.global_transform * (r.gang[0] as Vector3)).distance_to(r.gang[1]) + 0.5, 0.12, 0.62))
			_foot.top_level = true
		var a := c.s.vessel.global_transform * (r.gang[0] as Vector3)
		var d := (r.gang[1] as Vector3) - a
		var x := d.normalized()
		var z := x.cross(Vector3.UP).normalized()
		_gang.global_transform = Transform3D(Basis(x * (d.length() + 0.5), z.cross(x) * 0.07, z * 0.62), a + d * 0.5 - Vector3(0, 0.03, 0))
		_foot.global_transform = Transform3D(Basis(x, z.cross(x), z), a + d * 0.5 - Vector3(0, 0.055, 0))

	static func _bar(a: Vector3, b: Vector3) -> Transform3D:
		var y := b - a
		var l := maxf(0.001, y.length())
		y /= l
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		return Transform3D(Basis(x, y * l, x.cross(y)), (a + b) * 0.5)

	## Три витка вокруг мачты и человека.
	func _show_wrap(v: Vehicle) -> void:
		if v == null:
			if is_instance_valid(_wrap):
				_wrap.queue_free()
				_wrap = null
			return
		if is_instance_valid(_wrap):
			return
		_wrap = Node3D.new()
		v.add_child(_wrap)
		var at: Vector3 = Convoy.cell(v).at
		for i in 3:
			var n := MeshInstance3D.new()
			var t := TorusMesh.new()
			t.inner_radius = 0.33
			t.outer_radius = 0.38
			t.rings = 24
			t.ring_segments = 8
			n.mesh = soft(t)
			dye(n, ROPE)
			n.position = at + Vector3(0, 0.72 + i * 0.13, -0.17)
			n.scale = Vector3(1, 1, 1.15)
			_wrap.add_child(n)

	## Решётка отгораживает угол у борта: две стенки и дверца, которую открывает караул.
	func _show_cage(v: Vehicle) -> void:
		if v == null:
			if is_instance_valid(_cage):
				_cage.queue_free()
				_cage = null
			return
		if not is_instance_valid(_cage):
			var o := Convoy.cell(v)
			var e := float(o.side)
			_cage = Node3D.new()
			_cage.position = o.at
			v.add_child(_cage)
			var high := 1.75
			for z: float in [-0.72, 0.72]:
				_bars(_cage, Vector3(-e * 0.72, 0, z), Vector3(e * 0.62, 0, z), high)
			_gate = Node3D.new()
			_gate.position = Vector3(-e * 0.72, 0, -0.72)
			_cage.add_child(_gate)
			_bars(_gate, Vector3.ZERO, Vector3(0, 0, 1.44), high)
		var step: String = r.m.held.step
		var open: bool = step in ["seize", "lead", "out", "run"] or r.m.held.get("loose", false)
		var e := float(Convoy.cell(v).side)
		_gate.rotation.y = lerp_angle(_gate.rotation.y, -e * 1.7 if open else 0.0, 0.08)

	static func _bars(to: Node3D, a: Vector3, b: Vector3, high: float) -> void:
		var n := maxi(2, roundi(a.distance_to(b) / 0.2))
		var mm := G.many()
		mm.multimesh = MultiMesh.new()
		mm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		var k := CylinderMesh.new()
		k.top_radius = 0.028
		k.bottom_radius = 0.028
		k.height = 1.0
		k.radial_segments = 8
		mm.multimesh.mesh = soft(k)
		mm.multimesh.instance_count = n + 3
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			mm.multimesh.set_instance_transform(i, _bar(p, p + Vector3(0, high, 0)))
		mm.multimesh.set_instance_transform(n + 1, _bar(a + Vector3(0, high * 0.25, 0), b + Vector3(0, high * 0.25, 0)))
		mm.multimesh.set_instance_transform(n + 2, _bar(a + Vector3(0, high * 0.92, 0), b + Vector3(0, high * 0.92, 0)))
		dye(mm, IRON)
		to.add_child(mm)
