class_name Rowers
extends RefCounted
## Отряд в настоящей шлюпке: садится с игроком на свободные места, гребёт вместе с ним или без него, куда велено, и сходит на берег.
## На вёсла садятся столько, сколько пар, остальные - на банки. Кому и грузу не хватило места, те едут на плоту: он привязан к шлюпке
## и идёт следом. Вторую шлюпку ради одного человека не строят, а ради большого груза - строят: на её вёслах свои люди (second), и идёт
## она за первой сама. Таких может быть сколько угодно, каждая держится за предыдущей, см. Squad.convoy.
## Кому грести, игрок решает и поимённо: «На вёсла», «Сидеть без вёсел», «Сойти» - см. tell. Велено - так и сидит, сам не пересядет.

const SWIM := 9.0  # м до суши: столько проплывёт, кому велено сойти
const NEAR := 45.0  # дальше своей шлюпки не ищут, м
const ROPE := 3.4  # длина буксира, м
const DEEP := 0.55  # где пройдёт шлюпка, м
const RAFT := 4  # сколько человек держит плот
const SEATS: Dictionary = {"": [0, 1, 2, 3], "row": [0, 1, 2, 3], "sit": [1, 2, 0, 3]}  # велено -> какие места ищет сперва, см. _rank

var s: Squad
var v: Vehicle = null
var raft: Vehicle = null  # плот на буксире
var men: Array = []  # кто едет
var to := Vector3.INF  # куда гребут по приказу
var landing := false  # дойдя, сойти на берег
var second := false  # это не первая шлюпка, а вторая, третья...: держится за той, что впереди
var cruise: Cruise  # идут сами: по реке, по стороне света, вдоль берега. Ведёт первая, остальные за ней
var lent := 0  # до какого мига эту запись держат за тем, кто её попросил, см. more

var _place: Array = []  # места: {on, at, yaw, row}
var _key := -1  # от какого вида лодки они посчитаны
var _sit: Array = []  # какое место у каждого
var _at: Array = []  # где он сидит сейчас, в осях лодки: пересаживается, а не прыгает
var _in: Array = []  # уже на месте
var _late: Array = []  # сколько идёт к лодке, с
var _more: Array = []  # ждут, пока свяжут плот
var _way: Array = []
var _ask := {}
var _led := false  # лодку сейчас ведёт отряд, а не игрок
var _step_at := -1
var _slow := 0.0
var _told := 0
var _stuck := 0.0
var _line: MeshInstance3D = null


var _trail := 0.0
var _sailed := false  # уже отходили от берега вслед за первой
var _aside := false  # идёт не следом, а в сторону: уступает дорогу первой


func _init(squad: Squad, behind := false) -> void:
	s = squad
	second = behind
	cruise = Cruise.new(squad, self)


# --- выбор лодки и мест


## Годится ли лодка: своя, открытая, на плаву, с банками.
static func fits(o: Vehicle, q: Squad) -> bool:
	return is_instance_valid(o) and o.folk == "" and not o.lost and not o.sunk and o.stowed == null and not o.hauling and not o.held and o != q.vessel and o._wheels.is_empty() and o._len < 10.6 and not o.is_raft() and not Rowing.seats(o.parts, Transform3D.IDENTITY).is_empty()


## Своя шлюпка: та, где игрок, а нет - ближняя к нему.
static func craft(q: Squad, far := NEAR) -> Vehicle:
	var p := G.player
	for o: Vehicle in [p.vehicle, p.deck]:
		if fits(o, q) and not _taken(q, o, q.rowers):
			return o
	var best: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o.global_position.distance_to(p.global_position) < (far if best == null else best.global_position.distance_to(p.global_position)) and not _taken(q, o, q.rowers) and fits(o, q):
			best = o
	return best


## Занята ли эта лодка или плот другой шлюпкой отряда.
static func _taken(q: Squad, o: Vehicle, but: Rowers = null) -> bool:
	return q.teams().any(func(r: Rowers) -> bool: return r != but and (is_instance_valid(r.v) and r.v == o or is_instance_valid(r.raft) and r.raft == o))


## Свой плот на воде рядом со шлюпкой: пустой или с грузом, но не тот, что уже ведёт другая.
func _raft_near() -> Vehicle:
	var best: Vehicle = null
	var bd := NEAR
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o == null or not o.is_raft() or o.folk != "" or o.lost or o.sunk or o.driven or o == G.player.deck or _taken(s, o, self):
			continue
		var d := o.global_position.distance_to(v.global_position)
		if d < bd and Pilot.depth(o.global_position) > 0.25:
			bd = d
			best = o
	return best


## Лежит ли в лодке груз отряда.
static func _laden(o: Vehicle) -> bool:
	return Hold.boxes(o).any(func(st: Dictionary) -> bool: return not (st.get("load", []) as Array).is_empty())


## Свои шлюпки с вёслами рядом, которые ещё никто не взял: сперва гружёные, потом ближние.
static func _idle(q: Squad, at: Vector3) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o.visible and not o.rows.is_empty() and not o.driven and not o in [G.player.vehicle, G.player.deck] and o.global_position.distance_to(at) < NEAR and not _taken(q, o) and fits(o, q) and Pilot.depth(o.global_position) > 0.2:
			out.append(o)
	out.sort_custom(func(a: Vehicle, b: Vehicle) -> bool:
		var k := int(_laden(a)) - int(_laden(b))
		return k > 0 if k != 0 else a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	return out


## Ещё одна шлюпка отряда, см. Squad.another. Чья лодка пропала и люди сошли, та запись свободна, и новой не заводят. Кому её дали, тот
## ещё не назвал лодку: полминуты второму просящему её не отдают.
static func more(q: Squad) -> Rowers:
	var now := Time.get_ticks_msec()
	for r in q.convoy:
		if r.men.is_empty() and (not is_instance_valid(r.v) or r.v.lost) and now > r.lent:
			r.v = null
			r.raft = null
			r.lent = now + 30000
			return r
	var r := Rowers.new(q, true)
	r.lent = now + 30000
	q.convoy.append(r)
	return r


## В какой шлюпке сидит этот человек или к какой идёт. null - ни в какой.
static func of(q: Squad, m: Dictionary) -> Rowers:
	for r in q.teams():
		if r.index(m) >= 0:
			return r
	return null


## Все места: сперва за вёслами, потом на банках, потом на плоту. Занятое грузом не считается.
func places() -> Array:
	var key := hash([v.get_instance_id(), v.rev, raft.get_instance_id() if is_instance_valid(raft) else 0, raft.rev if is_instance_valid(raft) else 0])
	if key == _key:
		return _place
	_key = key
	_place = []
	for a: Array in Rowing.seats(v.parts, Transform3D.IDENTITY):
		var at: Vector3 = a[0]
		var yaw := Rowing.face(a)
		var knees := at + Vector3(-sin(yaw), 0, -cos(yaw)) * 0.30
		if _heaped(v, knees, 0.30):
			continue
		var row := -1
		if a[1]:
			for i in v.rows.size():
				if is_instance_valid(v.rows[i]) and absf(v.rows[i].position.z - at.z) < 0.6 and (row < 0 or absf(v.rows[i].position.z - at.z) < absf(v.rows[row].position.z - at.z)):
					row = i
		_place.append({"on": v, "at": at - Vector3(0, 0.10, 0), "yaw": yaw, "row": row})
	if is_instance_valid(raft):
		var r := Rafting._whole(raft)
		var y := RaftOrder.top(raft)
		var n := 0
		for i in 8:
			var at := Vector3(r.get_center().x + (0.40 if i % 2 else -0.40), y + 0.02, r.position.y + r.size.y * 0.5 + (float(i / 2) - 0.5) * 1.1)
			if n < RAFT and r.grow(-0.2).has_point(Vector2(at.x, at.z)) and not _heaped(raft, at, 0.35):
				n += 1
				_place.append({"on": raft, "at": at, "yaw": 0.0, "row": -1})
	return _place


## Лежит ли здесь привязанный груз.
static func _heaped(o: Vehicle, p: Vector3, r: float) -> bool:
	return o.parts.any(func(q: Build.Piece) -> bool:
		if q.fix != "lashed" or q.data.has("floor") and not o.is_raft():  # доски на дне под банками сидеть не мешают
			return false
		var hx := (absf(q.xf.basis.x.x) * q.size.x + absf(q.xf.basis.z.x) * q.size.z) * 0.5
		var hz := (absf(q.xf.basis.x.z) * q.size.x + absf(q.xf.basis.z.z) * q.size.z) * 0.5
		return absf(q.xf.origin.x - p.x) < hx + r * 0.6 and absf(q.xf.origin.z - p.z) < hz + r)


## Где в шлюпке игрок, в её осях. INF - не в ней.
func _me() -> Vector3:
	var p := G.player
	if p.vehicle == v:
		return p._seat.origin
	if p.deck == v:
		return v.global_transform.affine_inverse() * p.global_position
	return Vector3.INF


## Свободно ли место: не сел ли туда кто и не игрок ли там.
func _free(i: int, me: Vector3) -> bool:
	if i in _sit:
		return false
	var a: Dictionary = _place[i]
	return me == Vector3.INF or a.on != v or G.flat((a.at as Vector3) - me).length() > 0.62


## Насколько место хорошо: за свободными вёслами, на банке, у пары, которой гребёт игрок, на плоту.
func _rank(i: int) -> int:
	if i >= _place.size():
		return 9  # на это место успели положить груз
	var a: Dictionary = _place[i]
	if a.on != v:
		return 3
	if int(a.row) < 0:
		return 1
	return 2 if G.player.vehicle == v and v._mine == int(a.row) else 0


## Лучшее из свободных мест для того, кому велено w. -1 - нет ни одного.
func _pick(me: Vector3, w := "") -> int:
	var best := -1
	var by: Array = SEATS[w]
	# Последнее место в самой шлюпке - игроку, пока он на берегу: остальные уже на плот.
	var keep: bool = me == Vector3.INF and not second and room(true) == 0 and range(_place.size()).any(func(i: int) -> bool: return _place[i].on != v and _free(i, me))
	for i in _place.size():
		if keep and _place[i].on == v:
			continue
		if _free(i, me) and (best < 0 or by.find(_rank(i)) < by.find(_rank(best)) or _rank(i) == _rank(best) and _crowd(i) < _crowd(best)):
			best = i
	return best


## Тесно ли здесь: сперва - сидит ли кто за той же парой вёсел, потом - сколько сидит с этого борта. Двое гребут двумя парами, а не одной, и
## лодку не кренит.
func _crowd(i: int) -> int:
	var a: Dictionary = _place[i]
	var n := 0
	for k: int in _sit:
		if k < _place.size() and _place[k].on == a.on:
			n += 10 if int(a.row) >= 0 and int(_place[k].row) == int(a.row) else 0
			n += 1 if signf(_place[k].at.x) == signf(a.at.x) else 0
	return n


## Сколько человек ещё войдёт. Одно место всегда за игроком. hull - считать только шлюпку, без плота.
func room(hull := false) -> int:
	places()
	var me := _me()
	var n := range(_place.size()).filter(func(i: int) -> bool: return _free(i, me) and not (hull and _place[i].on != v)).size()
	return maxi(0, n - (1 if me == Vector3.INF and not second else 0))


func index(m: Dictionary) -> int:
	for i in men.size():
		if is_same(men[i], m):
			return i
	return -1


# --- приказы


## Можно ли его звать в шлюпку: не под стражей, не в карауле и не ушёл по делу.
static func able(m: Dictionary) -> bool:
	return not m.has("held") and not m.get("watch", false) and not m.has("foray") and not m.has("haul_away")


## Своя ли шлюпка под рукой и на плаву ли. Пусто - можно садиться, иначе почему нельзя.
func _refuse() -> String:
	if not second and s.stowing.is_empty() and s.teams().all(func(r: Rowers) -> bool: return r.men.is_empty()):
		_lead()
	if not is_instance_valid(v) or not fits(v, s):
		v = craft(s) if not second else _idle(s, G.player.global_position).pop_front()
	if v == null:
		return Lang.t("Своей шлюпки рядом нет: подойди к ней или прикажи построить")
	if Pilot.depth(v.global_position) < 0.2:
		if men.is_empty():
			v = null
		return Lang.t("Шлюпка на берегу: сперва спустите её на воду")
	if not is_instance_valid(raft):
		raft = null
	return ""


## Пока никто не сел, первой становится та шлюпка, где игрок, а оставленные далеко больше не помнят.
func _lead() -> void:
	var p := G.player
	var far := func(o: Variant) -> bool: return not is_instance_valid(o) or (o as Vehicle).global_position.distance_to(p.global_position) > NEAR
	for r in s.convoy:
		if is_instance_valid(r.v) and far.call(r.v):
			r.release()
	var o := craft(s)
	for r in s.convoy:
		if is_instance_valid(r.v) and (r.v in [p.vehicle, p.deck] or o == null and far.call(v)):
			var was := [null, null] if far.call(v) else [v, raft]
			v = r.v
			raft = r.raft
			r.v = was[0]
			r.raft = was[1] if is_instance_valid(was[1]) else null
			return
	if not is_instance_valid(v) or o == null or o == v or not o in [p.vehicle, p.deck] and not far.call(v):
		return
	if v.global_position.distance_to(o.global_position) < NEAR and _needed():
		var r := s.another()  # гружёную не бросают: она пойдёт следом
		r.v = v
		r.raft = raft if is_instance_valid(raft) else null
	v = o
	raft = null


## Забыть свою лодку: на ней никого, и дела отряду до неё нет.
func release() -> void:
	v = null
	raft = null
	lent = 0
	cruise.drop()


## Есть ли что везти на этой шлюпке: груз в ней самой или плот на верёвке.
func _needed() -> bool:
	return is_instance_valid(raft) or is_instance_valid(v) and _laden(v)


## Посадить этих людей в шлюпку. Ответ отряда.
func embark(list: Array) -> String:
	var bad := _refuse()
	if bad != "":
		return bad
	var go: Array = list.filter(func(m: Dictionary) -> bool: return able(m) and of(s, m) == null)
	if go.is_empty():
		return Lang.t("Все уже в шлюпке")
	if not second and s.stowing.is_empty():
		var all := go.size()
		go = _spread(go)
		if go.is_empty():
			return Lang.t("Садимся в шлюпку: %d") % all
	if go.size() > room() and raft == null:
		raft = _raft_near()  # второй шлюпки ради пары человек не надо
	var n := mini(go.size(), room())
	for m: Dictionary in go.slice(0, n):
		_seat_one(m)
	_more = go.slice(n)
	if _more.is_empty():
		var over := range(men.size()).any(func(i: int) -> bool: return int(_sit[i]) < _place.size() and _place[_sit[i]].on != v)
		return Lang.t("Садимся: кому не хватило места, едет на плоту за шлюпкой") if over else Lang.t("Садимся в шлюпку: %d") % n
	if raft != null or not s.plot.is_empty():
		return Lang.t("Садимся: %d. Остальным места нет даже на плоту, ждут на берегу: %d") % [n, _more.size()]
	bad = RaftOrder.lay(s, false)
	if bad != "":
		return Lang.t("Садимся: %d. Остальным нужен плот, но связать его здесь нельзя. %s") % [n, bad]
	for m: Dictionary in _more:
		m.job = "raft"
	return Lang.t("Садимся: %d. На остальных свяжем плот и поведём его за шлюпкой") % n


## Кому в какую шлюпку. В каждой своей рядом нужен хоть один гребец, кроме той, где игрок: её поведёт он. Остальных делят по вёслам
## поровну, потом по банкам. Мест всё равно мало - берут ещё одну свою, пустую. Возвращает тех, кто садится в эту: лишним из них - плот.
## Кому лично велено грести здесь, того в другую не уводят.
func _spread(go: Array) -> Array:
	var free := go.filter(func(m: Dictionary) -> bool: return will(m) != "row")
	var t: Array[Rowers] = [self]
	for r in s.convoy:
		if is_instance_valid(r.v) and fits(r.v, s) and not r.v.rows.is_empty() and Pilot.depth(r.v.global_position) > 0.2 and r.v.global_position.distance_to(v.global_position) < NEAR:
			t.append(r)
	var was := t.size()
	var idle := _idle(s, v.global_position)
	while not idle.is_empty() and _laden(idle[0]):
		t.append(s.another())
		t[-1].v = idle.pop_front()
	var have := t.map(func(r: Rowers) -> int: return r.men.size())
	var room_of := t.map(func(r: Rowers) -> int: return r.room(true))
	var give := t.map(func(_r: Rowers) -> int: return 0)
	have[0] += go.size() - free.size()
	room_of[0] -= go.size() - free.size()
	var left := free.size()
	if left > 0 and have[0] == 0 and _me() == Vector3.INF:
		give[0] = 1
		left -= 1
	for i in range(1, t.size()):
		# Единственного спутника ради пустой шлюпки от игрока не отсаживают.
		if left > 0 and have[i] == 0 and room_of[i] > 0 and (left > 1 or have[0] + give[0] > 0 or t[i]._needed()):
			give[i] = 1
			left -= 1
	while left > 0:
		var best := -1
		for i in t.size():
			if give[i] < room_of[i] and have[i] + give[i] < t[i].v.rows.size() and (best < 0 or have[i] + give[i] < have[best] + give[best]):
				best = i
		for i in t.size():
			if best < 0 and give[i] < room_of[i]:
				best = i
		if best < 0:
			if idle.is_empty():
				break
			t.append(s.another())
			t[-1].v = idle.pop_front()
			have.append(0)
			give.append(0)
			room_of.append(t[-1].room(true))
			continue
		give[best] += 1
		left -= 1
	for i in range(1, t.size()):
		if give[i] == 0:
			if i >= was:
				t[i].release()  # людей на неё не хватило: пусть стоит
			continue
		var team := free.slice(free.size() - give[i])
		free.resize(free.size() - give[i])
		t[i].embark(team)
		var k := s.convoy.find(t[i]) + 2
		G.say(Lang.t("%s: на вёслах второй шлюпки %d, идёт за нами") % [s.word(), t[i].men.size()] if k == 2 else Lang.t("%s: в шлюпку %d село %d, идёт следом") % [s.word(), k, t[i].men.size()], "ok")
	return go.filter(func(m: Dictionary) -> bool: return of(s, m) == null)


## Дать человеку место. was - где он сидел, когда записывали: туда же и сядет.
func _seat_one(m: Dictionary, was := Vector3.INF) -> void:
	places()
	var me := _me()
	var i := _pick(me, will(m))
	var bd := 1.2
	for j in _place.size() if was != Vector3.INF else 0:
		var d := ((_place[j].on as Vehicle).global_transform * (_place[j].at as Vector3)).distance_to(was)
		if d < bd and _free(j, me):
			bd = d
			i = j
	if i < 0:
		return
	var q := s.person(m)
	if q:
		s._free(q)
	m.job = "cutter"
	var k := s.convoy.find(self)
	if k >= 0:
		m.hull = k + 1  # в какой по счёту шлюпке: после загрузки садятся туда же
	men.append(m)
	_sit.append(i)
	_at.append(_place[i].at)
	_in.append(false)
	_late.append(0.0)
	_settle(men.size() - 1, me)


# --- приказ одному


## Что велено этому человеку: row - грести, sit - сидеть без вёсел, пусто - сам решает. Лежит в нём самом, поэтому переживает запись.
static func will(m: Dictionary) -> String:
	return str(m.get("oar", ""))


static func _forget(m: Dictionary) -> void:
	m.erase("oar")
	m.erase("hull")


## Гребёт ли этот из сидящих: он у вёсел, и ему не велено сидеть без дела.
func _rowing(i: int) -> bool:
	return int(_sit[i]) < _place.size() and int(_place[_sit[i]].row) >= 0 and will(men[i]) != "sit"


## Есть ли кому грести, кроме игрока.
func rowed() -> bool:
	places()
	return range(men.size()).any(_rowing)


## Приказ людям поимённо: in - в шлюпку, row - на вёсла, sit - сидеть без вёсел, off - сойти на берег. Кто уже в какой-то шлюпке
## отряда, тот в ней и пересаживается, остальные идут в ту, где игрок, или в первую, где есть место. Ответ отряда.
static func tell(q: Squad, list: Array, what: String) -> String:
	if what == "in":
		return q.rowers.embark(list)
	var done: Array[String] = []
	var no := {}  # почему нельзя -> кому
	for m: Dictionary in list:
		var r := of(q, m)
		if r == null and what == "off":
			continue
		var bad := (r._off(m) if what == "off" else r._put(m, what)) if r else _let_in(q, m, what)
		if bad == "":
			done.append(m.name)
		else:
			(no.get_or_add(bad, []) as Array).append(m.name)
	if done.is_empty():
		return Lang.t("В шлюпке никого нет") if no.is_empty() else str(no.keys()[0])
	var out := ""
	match what:
		"row": out = Lang.t("Есть! Сажусь на вёсла") if list.size() == 1 else Lang.t("Есть! На вёсла: %s") % ", ".join(done)
		"sit": out = Lang.t("Есть! Сижу без вёсел") if list.size() == 1 else Lang.t("Есть! Сидят без вёсел: %s") % ", ".join(done)
		"off": out = Lang.t("Есть! Схожу на берег") if list.size() == 1 else Lang.t("Есть! Сходят на берег: %s") % ", ".join(done)
	for bad: String in no:
		out += ". %s: %s" % [", ".join(no[bad]), bad]
	if what == "sit" and q.rowers.to != Vector3.INF and not q.rowers.rowed():
		out += ". " + Lang.t("За вёслами никого: посади туда людей")
	return out


## Удачный ли это ответ: им зелёная строка, отказам красная.
static func good(said: String) -> bool:
	return ["Есть", "Садимся", "Сходим"].any(func(w: String) -> bool: return Lang.like(said, w))


## Позвать в шлюпку того, кто на берегу: в ту, где игрок, а занято там - в следующую.
static func _let_in(q: Squad, m: Dictionary, what: String) -> String:
	if not able(m):
		return Lang.t("Кто под стражей, в карауле или ушёл по делу, в шлюпку не сядет")
	var bad := q.rowers._refuse()
	if bad != "" and q.convoy.all(func(r: Rowers) -> bool: return r.men.is_empty()):
		return bad
	var p := G.player
	var t := q.teams().filter(func(r: Rowers) -> bool: return is_instance_valid(r.v) and fits(r.v, q) and r.v.global_position.distance_to(p.global_position) < NEAR and Pilot.depth(r.v.global_position) > 0.2)
	t.sort_custom(func(a: Rowers, b: Rowers) -> bool: return a.v in [p.vehicle, p.deck] and not b.v in [p.vehicle, p.deck])
	for r: Rowers in t:
		var no := r._put(m, what)
		if no == "":
			return ""
		bad = no if bad == "" else bad
	return bad


## Одному: грести или сидеть без вёсел. Пусто - сел или идёт садиться, иначе почему нельзя.
func _put(m: Dictionary, what: String) -> String:
	if not is_instance_valid(v):
		drop()
		return Lang.t("Своей шлюпки рядом нет: подойди к ней или прикажи построить")
	places()
	var me := _me()
	var i := index(m)
	if what == "row" and (i < 0 or _rank(_sit[i]) != 0):
		var bad := _no_oar(me)
		if bad != "":
			return bad
	if i < 0 and room() < 1:
		var had := raft
		if not is_instance_valid(raft):
			raft = _raft_near()
		if room() < 1:
			raft = had if is_instance_valid(had) else null
			return Lang.t("Места в шлюпке больше нет")
	m.oar = what
	if i < 0:
		_seat_one(m)
	else:
		_settle(i, me)
	return ""


## Какие места у вёсел искать: у пары, которой гребёт игрок, - только когда других пар на шлюпке нет.
func _oar_rank() -> int:
	return 0 if range(_place.size()).any(func(j: int) -> bool: return _rank(j) == 0) else 2


## Почему к вёслам не сесть. Пусто - есть свободные или за ними сидит тот, кому грести не велено.
func _no_oar(me: Vector3) -> String:
	if v.rows.is_empty():
		return Lang.t("Вёсел на шлюпке нет: грести нечем")
	var want := _oar_rank()
	var at := range(_place.size()).filter(func(j: int) -> bool: return _rank(j) == want)
	if at.is_empty():
		return Lang.t("К вёслам не сесть: там лежит груз")
	if at.any(func(j: int) -> bool: return _free(j, me)):
		return ""
	var by := range(men.size()).filter(func(k: int) -> bool: return int(_sit[k]) in at)
	if by.any(func(k: int) -> bool: return will(men[k]) != "row"):
		return ""
	if by.is_empty():
		return Lang.t("За вёслами ты сам, других на шлюпке нет")
	return Lang.t("Все вёсла заняты, там велено грести: %s") % ", ".join(by.map(func(k: int) -> String: return men[k].name))


## Пересадить по приказу: кому грести - за вёсла, кому сидеть - на банку. Свободного такого места нет - меняется с тем, кому там быть не
## велено. Меняться не с кем - остаётся, где сидит: велено без вёсел, так у вёсел и сидит, не трогая их.
func _settle(i: int, me: Vector3) -> void:
	var w := will(men[i])
	var want := _oar_rank() if w == "row" else 1
	if w == "" or (_rank(_sit[i]) == want if w == "row" else _rank(_sit[i]) != 0):
		return
	var open := -1
	for j in _place.size():
		if _rank(j) == want and _free(j, me) and (open < 0 or _crowd(j) < _crowd(open)):
			open = j
	if open >= 0:
		_move(i, open)
		return
	var k := -1
	for e in men.size():
		if e != i and _rank(_sit[e]) == want and will(men[e]) != w and (k < 0 or will(men[k]) == ""):
			k = e
	if k < 0:
		return
	var mine := int(_sit[i])
	_move(i, _sit[k])
	_move(k, mine)
	var j := _pick(me, will(men[k]))
	var by: Array = SEATS[will(men[k])]
	if j >= 0 and by.find(_rank(j)) < by.find(_rank(mine)):
		_move(k, j)


## Другое место. С плота в шлюпку и обратно перебираются через борт, а в самой шлюпке просто пересаживаются.
func _move(i: int, j: int) -> void:
	var was: Vehicle = _place[_sit[i]].on if int(_sit[i]) < _place.size() else v
	_sit[i] = j
	if _in[i] and _place[j].on != was:
		_in[i] = false
		_late[i] = 0.0


## Одному сойти на берег, остальные сидят. Пусто - пошёл, иначе почему нельзя.
func _off(m: Dictionary) -> String:
	var i := index(m)
	var q := s.person(m)
	var alone := not is_instance_valid(v) or _me() == Vector3.INF
	m.job = "follow" if alone else "stay"  # игрок остался в шлюпке - ждут на берегу, а не лезут за ним в воду
	var on := _deck_of(q.global_position) if q else null
	if on or _in[i] and is_instance_valid(v):
		var p := Boarding.landing(v.global_position, 14.0, 0.6)
		if p == Vector3.INF:
			p = _shore()  # у крутого берега вброд не выйти: последние метры вплавь
		if p == Vector3.INF or G.flat(p - v.global_position).length() > SWIM:
			m.job = "cutter"
			return Lang.t("До берега далеко: сперва подойдём к нему")
		m.post = G.arr(p)
		if q:
			Boarding.send(q, p + Vector3(0, 0.05, 0), null, null, Callable(), on if on else v)
	elif q:
		q.boarding = null  # ещё не сел
		m.post = G.arr(q.global_position)
	if q:
		q.collision_layer = G.LAYER_BODY
	_leave(i)
	return ""


## На чём из двух он сейчас стоит: в шлюпке, на плоту или нигде.
func _deck_of(p: Vector3) -> Vehicle:
	for o: Variant in [v, raft]:
		if is_instance_valid(o) and Boarding.holds(o, p):
			return o
	return null


## Где он сидит, одним словом: для списка отряда и подписи над ним.
static func word(q: Squad, m: Dictionary) -> String:
	var r := of(q, m)
	if r == null or not is_instance_valid(r.v):
		return Squad.JOBS.cutter
	r.places()
	var i := r.index(m)
	if int(r._sit[i]) >= r._place.size():
		return Squad.JOBS.cutter
	var out := Lang.t("на вёслах") if r._rowing(i) else Lang.t("на плоту") if r._place[r._sit[i]].on != r.v else Lang.t("в шлюпке без вёсел")
	var k := q.convoy.find(r)
	return out if k < 0 else Lang.t("%s, шлюпка %d") % [out, k + 2]


## Кто где в этой шлюпке, одной строкой для экрана отряда.
func note() -> String:
	places()
	var at := {"row": [], "sit": [], "raft": [], "late": []}
	for i in men.size():
		var out: bool = int(_sit[i]) < _place.size() and _place[_sit[i]].on != v
		(at["row" if _rowing(i) else "raft" if out else "sit"] as Array).append(men[i].name)
		if not _in[i]:
			at.late.append(men[i].name)
	var k := s.convoy.find(self)
	var out := Lang.t("Шлюпка. На борту %d, на вёслах: %s") % [men.size(), _who(at.row)] if k < 0 else Lang.t("Шлюпка %d. На борту %d, на вёслах: %s") % [k + 2, men.size(), _who(at.row)]
	for e: Array in [["sit", Lang.t(". Без вёсел: %s")], ["raft", Lang.t(". На плоту: %s")], ["late", Lang.t(". Ещё садятся: %s")]]:
		if not (at[e[0]] as Array).is_empty():
			out += str(e[1]) % _who(at[e[0]])
	return out


static func _who(names: Array) -> String:
	return ", ".join(names) if not names.is_empty() else Lang.t("никого")


## Кнопки на самом человеке: он у своей шлюпки или уже в ней. Только то, что сейчас меняет дело.
static func offer(a: Acts, q: Squad, m: Dictionary) -> void:
	var r := of(q, m)
	var o := r.v if r else null
	if r == null:
		if not able(m) or q.sea and not q.ashore:
			return
		o = craft(q, 14.0)
		for e in q.convoy:
			if o == null and is_instance_valid(e.v) and e.v.global_position.distance_to(G.player.global_position) < 14.0:
				o = e.v
	if not is_instance_valid(o) or r == null and Pilot.depth(o.global_position) < 0.2:
		return
	var go := func(what: String) -> void:
		var said := tell(q, [m], what)
		G.say("%s: %s" % [m.name, said], "ok" if good(said) else "bad")
		a.dirty = true
	if r:
		r.places()
	var oars: bool = r != null and r._rowing(r.index(m))
	if not oars and not o.rows.is_empty():
		a.list.append(Acts.act(Lang.t("На вёсла"), "@oar", "", 0.0, go.bind("row")))
	if oars:
		a.list.append(Acts.act(Lang.t("Сидеть без вёсел"), "@stop", "", 0.0, go.bind("sit")))
	if r:
		a.list.append(Acts.act(Lang.t("Сойти на берег"), "@away", "", 0.0, go.bind("off")))
	else:
		a.list.append(Rank.small(Acts.act(Lang.t("В шлюпку без вёсел"), "@enter", "", 0.0, go.bind("sit"))))


## На кого из сидящих в шлюпке смотрит игрок. Столбика столкновений у сидящего нет, чтобы не толкал лодку, и луч идёт сквозь него.
static func seen(from: Vector3, dir: Vector3, far: float) -> Person:
	var best: Person = null
	for e: Variant in G.folk.people:
		if not is_instance_valid(e):
			continue
		var q := e as Person
		if q == null or q.collision_layer != 0 or q.state != "sit" or not q.brain is Mate or (q.brain as Mate).m.job != "cutter":
			continue
		var c := q.global_position + Vector3(0, 0.5, 0) - from
		var k := c.dot(dir)
		if k > 0.2 and k < far and (c - dir * k).length() < 0.9 and q.shows(from, from + dir * (far + 0.5)):
			far = k
			best = q
	return best


## Грести к этой точке. Ответ отряда.
func row_to(p: Vector3, ashore := false) -> String:
	if v == null or men.is_empty():
		return Lang.t("Сначала посади людей в шлюпку")
	if p == Vector3.INF:
		return Lang.t("Не вижу, куда: посмотри на воду или на берег")
	if v.rows.is_empty():
		return Lang.t("Вёсел на шлюпке нет: грести нечем")
	if not rowed():
		return Lang.t("За вёслами никого: посади туда людей")
	# До самого берега шлюпке не дойти: встанет там, где ещё не сядет на дно. Гружёная сидит глубже пустой.
	var need := maxf(DEEP, v.draft() + 0.15)
	var d := (v.global_position - p) * Vector3(1, 0, 1)
	var far := d.length()
	var k := 0.0
	while k < far and Pilot.depth(p + d.normalized() * k) < need:
		k += 0.7
	if k >= far:
		return Lang.t("Мы уже на месте")
	var end := p + d.normalized() * k
	end.y = G.world.water_level(end.x, end.z)
	var from := v.global_position
	cruise.drop()
	to = end
	landing = ashore
	_way = []
	var ask := {"way": null}
	_ask = ask
	G.ask(ask, "way", func() -> Array: return Harbor.fairway(from, end, DEEP))
	return Lang.t("Есть! Гребём к берегу") if ashore else Lang.t("Есть! Гребём туда")


## Куда смотрит игрок: точка на воде или берег за водой.
static func aimed() -> Vector3:
	var o := G.player.global_position + Vector3(0, G.player._eye, 0)
	var d := G.player.look()
	var f := (d * Vector3(1, 0, 1)).normalized()
	var wet := false
	for i in range(2, 95):
		var q := o + f * i * 2.0
		var l := G.world.water_level(q.x, q.z)
		if l > -900.0 and l - G.world.top(q.x, q.z) > 0.3:
			wet = true
			q.y = l
			if o.y + d.y / maxf(0.05, G.flat(d).length()) * i * 2.0 <= l:
				return q
		elif wet:
			return Vector3(q.x, G.world.top(q.x, q.z), q.z)
	if not wet:
		return Vector3.INF
	var far := o + f * 180.0
	while Pilot.depth(far) < DEEP and G.flat(far - o).length() > 6.0:
		far -= f * 2.0
	return far


## Ближний берег, где можно сойти.
func bank() -> Vector3:
	var c := v.global_position
	for k in range(1, 60):
		for i in 24:
			var a := i * TAU / 24.0
			var p := c + Vector3(cos(a), 0, sin(a)) * k * 2.0
			if Boarding.landing(p, 1.4) != Vector3.INF and Pilot.depth(c.lerp(p, 0.92)) > -0.5:
				return p
	return Vector3.INF


## Перестать грести.
func rest() -> String:
	to = Vector3.INF
	landing = false
	cruise.drop()
	return Lang.t("Есть сушить вёсла")


## Грести по этим точкам, пока их не кончат: список общий с Cruise, он дописывает его на ходу.
func follow(points: Array) -> void:
	_way = points
	_ask = {}
	to = points[-1]
	landing = false
	_stuck = 0.0


## Якорь. Люди остаются сидеть и ждут приказа.
func anchor() -> void:
	to = Vector3.INF
	landing = false
	_way = []
	_let_go()
	if is_instance_valid(v):
		v.moored = true
		_roads = true


var _roads := false  # на якорь встали сами, в конце хода: взялся игрок за вёсла - сами и снимаются


## Куда нос сейчас: к ближней точке, если дорога длинная и с поворотами, иначе к самой цели.
func heading() -> Vector3:
	return _way[0] if cruise.on() and not _way.is_empty() else to


## Сойти на берег.
func quit(here := false) -> String:
	if v == null or men.is_empty():
		return Lang.t("В шлюпке никого нет")
	var dry := Boarding.landing(v.global_position, 14.0, 0.6)
	if dry == Vector3.INF and here:
		dry = _shore()  # ближе шлюпке не подойти: последние метры вплавь
	if dry == Vector3.INF:
		return Lang.t("Берега, где можно сойти, рядом нет") if here else row_to(bank(), true)
	var d := ((dry - v.global_position) * Vector3(1, 0, 1)).normalized()
	var alone := _me() == Vector3.INF
	for i in men.size():
		var m: Dictionary = men[i]
		var p := dry + d.cross(Vector3.UP) * ((i % 3 - 1) * 1.2) + d * (0.6 + float(i / 3) * 1.2)
		p.y = G.world.top(p.x, p.z) + 0.05
		# Игрок остался в шлюпке - ждут на берегу, а не стоят по грудь в воде у борта.
		m.job = "follow" if alone else "stay"
		m.post = G.arr(p)
		var q := s.person(m)
		if q == null:
			continue
		q.collision_layer = G.LAYER_BODY
		if _in[i]:
			var on: Node3D = _place[_sit[i]].on if int(_sit[i]) < _place.size() else v
			Boarding.send(q, p, null, null, Callable(), on)
	_clear()
	return Lang.t("Сходим на берег")


## Ближняя суша, хоть до неё и глубоко.
func _shore() -> Vector3:
	for k in range(2, 32):
		for i in 24:
			var p := v.global_position + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * k * 0.6
			if Pilot.depth(p) < 0.05:
				p.y = G.world.top(p.x, p.z)
				if p.y < v.global_position.y + 1.6:
					return p
	return Vector3.INF


func _clear() -> void:
	men.map(_forget)
	for l: Array in [men, _sit, _at, _in, _late]:
		l.clear()
	to = Vector3.INF
	landing = false
	cruise.drop()
	_sailed = false
	_let_go()


## Лодки больше нет или отряд занят другим: люди снова сами по себе.
func drop() -> void:
	for m: Dictionary in men:
		if m.job == "cutter":
			m.job = "follow"
		var q := s.person(m)
		if q:
			q.collision_layer = G.LAYER_BODY
			if q.state == "sit":
				q.state = "idle"
	_clear()
	_more = []
	v = null
	raft = null
	if is_instance_valid(_line):
		_line.queue_free()


func _let_go() -> void:
	if _led and is_instance_valid(v) and G.player.vehicle != v:
		v.driven = false
		v.throttle = 0.0
		v._steer = 0.0
	_led = false


# --- в пути


## Что делает этот человек. Пусто - он не в шлюпке, решает сам.
func drive(b: Mate, q: Person, dt: float) -> Array:
	var i := index(b.m)
	if i < 0:
		return []
	if not is_instance_valid(v) or v.lost or v.sunk:
		drop()
		return []
	if b.m.job != "cutter":
		# Велели другое: сперва сойти. Берега рядом нет - остаётся в шлюпке, в воду за делом не прыгает.
		var dry := Boarding.landing(v.global_position, 14.0, 0.6) if _in[i] else Vector3.ZERO
		if dry == Vector3.INF:
			b.m.job = "cutter"
			if Time.get_ticks_msec() > _told:
				_told = Time.get_ticks_msec() + 6000
				G.say(Lang.t("%s: до берега далеко, сперва подойдём к нему") % s.word(), "bad")
		else:
			var on: Node3D = _place[_sit[i]].on if _in[i] and int(_sit[i]) < _place.size() else null
			q.collision_layer = G.LAYER_BODY
			_leave(i)
			if on:
				Boarding.send(q, dry + Vector3(0, 0.05, 0), null, null, Callable(), on)
			return []
	if Engine.get_physics_frames() != _step_at:
		_step_at = Engine.get_physics_frames()
		_step(dt)
		i = index(b.m)
		if i < 0:
			return []  # сошли все, а то и место его отдали
	places()
	if int(_sit[i]) >= _place.size() or not is_instance_valid(_place[_sit[i]].on):
		_leave(i)
		return []
	var a: Dictionary = _place[_sit[i]]
	var on: Vehicle = a.on
	if not _in[i]:
		var at := on.global_transform * (a.at as Vector3)
		var d := G.flat(q.global_position - at).length()
		if q.boarding != null:
			return [Vector3.INF, 0.0]
		_late[i] = float(_late[i]) + dt
		var off := _deck_of(q.global_position)
		if off != null and off != on and float(_late[i]) < 40.0:
			_cross(q, off, on, at)
			return [Vector3.INF, 0.0]
		if d < on._len * 0.5 + 2.2 and float(_late[i]) < 40.0:
			if Boarding.join(q, at, on):
				return [Vector3.INF, 0.0]
		elif float(_late[i]) < 40.0:
			q.collision_layer = G.LAYER_BODY
			var w := Brain.to(q, on.global_position)
			q.state = "walk"
			return [w.normalized(), 3.4]
		_in[i] = true
		_at[i] = on.global_transform.affine_inverse() * q.global_position
	_at[i] = (_at[i] as Vector3).move_toward(a.at, dt * 1.4)
	q.global_position = on.global_transform * (_at[i] as Vector3)
	q._yaw = on.global_rotation.y + float(a.yaw)
	q.velocity = Vector3.ZERO
	q.collision_layer = 0
	q.state = "sit"
	b.task = ""
	if _rowing(i) and (to != Vector3.INF or v.oar_call().has(int(a.row))):
		v.man(int(a.row))
		if absf(v.row_power) > 0.05:
			b.task = "row"
	b.snack(q, b.task == "row", dt)
	return [Vector3.INF, 0.0]


## Пересесть с плота в шлюпку или обратно. Рядом - шаг через борт, а между ними вода - до неё по своему настилу, вплавь и через борт.
func _cross(q: Person, off: Vehicle, on: Vehicle, at: Vector3) -> void:
	var a := Boarding.over(off, q.global_position, at)
	var b := Boarding.over(on, at, q.global_position)
	if G.flat((a[0] as Vector3) - (b[0] as Vector3)).length() < Boarding.HOP:
		Boarding.trek(q, [[off, [a[0]], false], [on, [b[0], at], false]])
	else:
		Boarding.trek(q, [[off, [a[0]], false], [null, [a[1], b[1]], true], [on, [b[0], at], false]])


func _leave(i: int) -> void:
	_forget(men[i])
	for l: Array in [men, _sit, _at, _in, _late]:
		l.remove_at(i)
	if men.is_empty():
		_clear()  # последний сошёл: лодку больше никто не ведёт


## Общее на всех, раз в шаг: путь, руль, буксир.
func _step(dt: float) -> void:
	var p := G.player
	_slow -= dt
	if _slow < 0.0:
		_slow = 0.5
		_mind()
		if men.is_empty():
			return
	if p.vehicle == v:
		if p.stick.length() > 0.3 and _roads:
			_roads = false
			v.moored = false
		if p.stick.length() > 0.3 and (to != Vector3.INF or cruise.on()):
			to = Vector3.INF  # взялся сам
			landing = false
			_led = false
			if cruise.on():
				cruise.seized()
		# Гребёт вместе с отрядом - садится на кормовую пару: впереди сидят остальные, и вёсла у каждого свои.
		var aft := v.rows.size() - 1
		for i in v.rows.size():
			if v.rows[i].position.z > v.rows[aft].position.z:
				aft = i
		if v._mine >= 0 and v._mine != aft and v.rows.size() > 1 and p._seat.origin.z < v.rows[aft].position.z + 0.2:
			p._seat.origin.z += v.rows[aft].position.z - v.rows[v._mine].position.z
			v._mine = aft
		# Игрок у румпеля, а на первой паре уже сидят: грести им, а не ему.
		if v._mine == 0 and p._seat.origin.z > v.rows[0].position.z + 0.75 and range(men.size()).any(func(i: int) -> bool: return _in[i] and _rowing(i) and int(_place[_sit[i]].row) == 0):
			v._mine = -1
	if second:
		if s.rowers.men.is_empty() and s.rowers._step_at != _step_at and is_instance_valid(s.rowers.v):
			s.rowers._step_at = _step_at
			s.rowers._tow(dt)  # в первой один игрок: её плот тянуть больше некому напомнить
		_escort(dt)
		if men.is_empty():
			return
	if cruise.on():
		cruise.think(dt)
	if to != Vector3.INF:
		_row(dt)
	elif _led:
		_let_go()
	_tow(dt)


## За кем идти этой: за ближайшей впереди, где кто-то есть, а нет таких - за первой.
func _ahead() -> Rowers:
	for k in range(s.convoy.find(self) - 1, -1, -1):
		var r := s.convoy[k]
		if not r.men.is_empty() and is_instance_valid(r.v) and not r.v.lost and not r.v.sunk:
			return r
	return s.rowers


## Вторая шлюпка держится за кормой первой, третья - за кормой второй. Сошли с первой на берег - остальные подходят к нему и выгружают
## своих гребцов.
func _escort(dt: float) -> void:
	_trail -= dt
	if _trail > 0.0:
		return
	_trail = 0.7
	var lead := _ahead()
	var a := lead.v
	if not is_instance_valid(a) or a.lost or a.sunk or landing:
		return
	var p := G.player
	var first := s.rowers.v
	var left: bool = s.rowers.men.is_empty() and (not is_instance_valid(first) or p.vehicle != first and p.deck != first)
	var gap := G.flat(a.global_position - v.global_position).length()
	if left and _sailed and gap < 18.0:
		if Boarding.landing(v.global_position, 14.0, 0.6) != Vector3.INF:
			G.say("%s: %s" % [s.word(), quit(true)], "ok")
		else:
			row_to(bank(), true)
		return
	if not rowed():
		if to != Vector3.INF:
			rest()
		return  # всем велено сидеть без вёсел: идти некому
	var end := a.global_position + (a.global_basis.z * Vector3(1, 0, 1)).normalized() * (a._len * 0.5 + v._len * 0.5 + (9.0 if is_instance_valid(lead.raft) else 4.0))
	if not left and (_give_way(s.rowers) or lead != s.rowers and _give_way(lead)):
		return
	# Передняя отходит, эта ждёт, а не лезет ей под нос.
	if gap < a._len * 0.5 + v._len * 0.5 + 3.0 or gap < 16.0 and (left or G.flat(end - v.global_position).length() < 7.0):
		if to != Vector3.INF:
			rest()
		return
	_aside = false
	if Pilot.depth(end) < DEEP:
		end = a.global_position
	end.y = G.world.water_level(end.x, end.z)
	_sailed = true
	var from := v.global_position
	if range(1, 11).all(func(k: int) -> bool: return Pilot.depth(from.lerp(end, k / 10.0)) > DEEP - 0.1):
		to = end
		_way = [end]
		_ask = {}
	elif to == Vector3.INF or G.flat(to - end).length() > 12.0:
		row_to(end)


## Та, что должна идти впереди, пошла, а эта стоит вплотную к ней или у неё на пути: сперва отходит вбок, одна в одну сторону, следующая
## в другую, и ждёт, пока та пройдёт. false - не мешает, можно идти следом.
func _give_way(r: Rowers) -> bool:
	if r.to == Vector3.INF or not is_instance_valid(r.v):
		return false
	var a := r.v
	var on := ((r.heading() - a.global_position) * Vector3(1, 0, 1)).normalized()
	var off := (v.global_position - a.global_position) * Vector3(1, 0, 1)
	var fore := off.dot(on)
	if fore < -1.0 or off.length() > 22.0:
		return false
	var wide := (off - on * fore).length()
	var tight := off.length() < _room_for(a)
	if (tight or wide < 6.0) and (to == Vector3.INF or not _aside):
		var side := Vector3.UP.cross(on)
		if wide > 1.5 and side.dot(off) < 0.0 or wide <= 1.5 and s.convoy.find(self) % 2 == 1:
			side = -side
		for q: Vector3 in [on * 7.0 + side * 8.0, on * 10.0 - side * 8.0, on * 13.0] if tight else [on * 2.0 + side * (9.0 - wide), on * 4.0 - side * (9.0 + wide), on * 13.0]:
			var p1 := v.global_position + q
			if range(2, 11).all(func(k: int) -> bool: return Pilot.depth(v.global_position.lerp(p1, k / 10.0)) > DEEP):
				p1.y = G.world.water_level(p1.x, p1.z)
				to = p1
				_way = [p1]
				_ask = {}
				_aside = true
				_sailed = true
				return true
	if to != Vector3.INF and not _aside:
		rest()
	return true


## Раз в полсекунды: место, куда сел игрок, ему уступают; готов плот - садятся остальные.
func _mind() -> void:
	for i in range(men.size() - 1, -1, -1):
		if not s.mates.any(func(m: Dictionary) -> bool: return is_same(m, men[i])):
			_leave(i)  # погиб или ушёл в другой отряд: место свободно
	if men.is_empty():
		return
	places()
	var me := _me()
	for i in men.size():
		var k := int(_sit[i])
		if me != Vector3.INF and k < _place.size() and _place[k].on == v and G.flat((_place[k].at as Vector3) - me).length() < 0.62:
			var j := _pick(me, will(men[i]))
			if j >= 0:
				_move(i, j)  # пересесть некуда - остаётся
	# Кому велено грести, а его место занял игрок, или велено сидеть, а банок не было: вдруг теперь есть куда.
	for i in men.size():
		_settle(i, me)
	# За вёслами не пустуют места, пока кто-то сидит просто так. Кому велено сидеть без вёсел, того не трогают.
	for j in _place.size():
		if _rank(j) == 0 and _free(j, me):
			for i in range(men.size() - 1, -1, -1):
				if _rank(_sit[i]) in [1, 2] and _in[i] and will(men[i]) == "":
					_sit[i] = j
					break
	if not _more.is_empty() and raft == null and s.plot.is_empty():
		raft = _raft_near()
		if raft:
			var go := _more.filter(func(m: Dictionary) -> bool: return m in s.mates)
			_more = []
			G.say("%s: %s" % [s.word(), embark(go)], "ok")


## Гребут по пути к цели. Игрок при этом сидит, ходит по лодке или остался на берегу.
## Сколько места нужно двум шлюпкам, чтобы разойтись вёслами, м.
func _room_for(o: Vehicle) -> float:
	return (o._len + v._len) * 0.5 + 2.0


var _polite := 0.0


## Остальные стояли вплотную или на пути и отходят первыми: переждать, но не дольше сорока секунд. Гружёная трогается небыстро.
func _yields(dt: float) -> bool:
	var on := ((heading() - v.global_position) * Vector3(1, 0, 1)).normalized()
	if second or not s.convoy.any(func(c: Rowers) -> bool:
			if c.men.is_empty() or not is_instance_valid(c.v) or c.to == Vector3.INF:
				return false
			var off := (c.v.global_position - v.global_position) * Vector3(1, 0, 1)
			var fore := off.dot(on)
			return off.length() < _room_for(c.v) or fore > 0.0 and fore < 14.0 and (off - on * fore).length() < 4.0):
		_polite = 0.0
		return false
	_polite += dt
	return _polite < 40.0


func _row(dt: float) -> void:
	if _way.is_empty():
		if cruise.on():
			v.coxed = Time.get_ticks_msec() + 400  # следующий кусок ещё считают: идут накатом
			v.throttle = move_toward(v.throttle, 0.0, dt)
			return
		if _ask.is_empty() or _ask.get("way") == null:
			return
		_way = (_ask.way as Array).duplicate()
		_ask = {}
		if _way.is_empty():
			var a := v.global_position
			for k in 12:
				if Pilot.depth(a.lerp(to, (k + 1) / 12.0)) < DEEP - 0.1:
					G.say(Lang.t("%s: туда на шлюпке не пройти") % s.word(), "bad")
					rest()
					return
			_way = [to]
		_way[-1] = to
	if range(men.size()).any(func(i: int) -> bool: return not _in[i]):
		v.coxed = 0
		return  # ждут, пока сядут все
	if not rowed():
		G.say("%s: %s" % [s.word(), Lang.t("За вёслами никого: посади туда людей")], "bad")
		rest()
		return
	if _yields(dt):
		v.coxed = 0
		return
	_led = true
	_roads = false
	v.moored = false
	v.sleeping = false
	v.driven = true
	v.coxed = Time.get_ticks_msec() + 400
	var d := ((_way[0] as Vector3) - v.global_position) * Vector3(1, 0, 1)
	while d.length() < (2.2 if _way.size() < 2 else 4.5):
		_way.pop_front()
		if _way.is_empty():
			_arrive()
			return
		d = ((_way[0] as Vector3) - v.global_position) * Vector3(1, 0, 1)
	_stuck = _stuck + dt if v.linear_velocity.length() < 0.25 else maxf(0.0, _stuck - dt * 2.0)
	if _stuck > 1.6 and landing and v._touch() and Boarding.landing(v.global_position, 14.0, 0.6) != Vector3.INF:
		_arrive()  # уткнулась в отмель у самого берега: дальше пешком, а не взад-вперёд по дну
		return
	if _stuck > 1.6 and v._touch():
		# Сидит носом или кормой на песке: отталкиваются вёслами туда, где глубже.
		_stuck = 0.0
		var best := Vector3.ZERO
		var most := -1.0
		for i in 12:
			var e := Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0))
			var deep := minf(Pilot.depth(v.global_position + e * v._len * 0.7), 3.0) + minf(Pilot.depth(v.global_position + e * v._len * 1.3), 3.0) + e.dot(d.normalized()) * 0.4
			if deep > most:
				most = deep
				best = e
		v.heave(best)
	elif _stuck > 14.0:
		_stuck = 0.0
		if cruise.balk():
			return
		G.say(Lang.t("%s: не пройти, что-то держит шлюпку") % s.word(), "bad")
		rest()
		return
	var off := angle_difference(v.global_rotation.y, atan2(-d.x, -d.z)) - v.angular_velocity.y * 1.1
	v._steer = move_toward(v._steer, clampf(-off * 1.7, -1.0, 1.0), dt * 2.5)
	var near := G.flat(to - v.global_position).length()
	v.throttle = move_toward(v.throttle, 0.25 if absf(off) > 1.0 else 0.45 if near < 7.0 else 1.0, dt * 0.9)


func _arrive() -> void:
	if cruise.on():
		if cruise.done != "":
			cruise.finish()
		return
	var out := landing
	to = Vector3.INF
	landing = false
	_let_go()
	if out:
		G.say("%s: %s" % [s.word(), quit(true)], "ok")
	elif not second:
		G.say(Lang.t("%s: прибыли") % s.word(), "ok")


## Плот на верёвке: пока она провисает, он сам по себе, натянулась - идёт за кормой.
func _tow(dt: float) -> void:
	if not is_instance_valid(raft) or raft.lost or raft.sunk:
		raft = null
		if is_instance_valid(_line):
			_line.queue_free()
		return
	var r := Rafting._whole(raft)
	var a := v.global_transform * Vector3(0, 0.45, v._len * 0.40)
	var b := raft.global_transform * Vector3(r.get_center().x, RaftOrder.top(raft), r.position.y + 0.25)
	var x := b - a
	var l := x.length()
	if l > 30.0:
		raft = null  # верёвка лопнула
		return
	if l > ROPE:
		raft.sleeping = false
		raft.moored = false
		if _led:
			raft.coxed = v.coxed  # и плот вдали от игрока не замирает
		var n := x / l
		var pull := minf((l - ROPE) * 3.0, 4.0) + maxf(0.0, (raft.linear_velocity - v.linear_velocity).dot(n)) * 1.6
		raft.apply_force(-n * raft.mass * pull, b - raft.global_position)
		v.apply_central_force(n * minf(raft.mass * pull, v.mass * 1.2) * 0.35)
	if not is_instance_valid(_line):
		_line = MeshInstance3D.new()
		_line.mesh = LogRaft._part("tow")
		_line.material_override = G.mat("solid")
		_line.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		Shade.cast(_line, false)
		G.folk.add_child(_line)
	var z := x.cross(Vector3.UP).normalized()
	var u := x / maxf(l, 0.01)
	_line.global_transform = Transform3D(Basis(x, z.cross(u), z), a)


## Записали, пока сидели в шлюпках: после загрузки каждый садится в ту же по счёту, и что ему было велено, помнит он сам.
func resume() -> void:
	var back := s.mates.filter(func(m: Dictionary) -> bool: return m.job == "cutter" and of(s, m) == null)
	if back.is_empty():
		if men.is_empty():
			cruise.drop()  # прежней шлюпки после загрузки нет: вести некого
		return
	var by := {}  # какая по счёту -> кто в ней сидел
	for m: Dictionary in back:
		(by.get_or_add(int(m.get("hull", 0)), []) as Array).append(m)
	var late := []
	for k: int in range(0, by.keys().max() + 1):
		if not by.has(k):
			continue
		var r: Rowers = self if k == 0 else s.convoy[k - 1] if k <= s.convoy.size() else s.another()
		if r.men.is_empty() or not is_instance_valid(r.v):
			r.v = _hull_of(by[k], r)
			if r.v == null and k == 0:
				r.v = craft(s, 14.0)
		if r.v:
			r._back(by[k])
		late.append_array((by[k] as Array).filter(func(m: Dictionary) -> bool: return of(s, m) == null))
	# В записях постарше не сказано, кто в которой сидел: кому не хватило места в первой, те из второй, гружёной, а она рядом.
	if not late.is_empty() and is_instance_valid(v):
		_back(late)
		late = late.filter(func(m: Dictionary) -> bool: return of(s, m) == null)
		for o in _idle(s, v.global_position):
			if _laden(o) and not late.is_empty():
				var r := s.another()
				r.v = o
				r._back(late)
				late = late.filter(func(m: Dictionary) -> bool: return of(s, m) == null)
	for m: Dictionary in late:
		m.job = "follow"
		_forget(m)


## Своя шлюпка там, где этих людей записали.
func _hull_of(list: Array, r: Rowers) -> Vehicle:
	var best: Vehicle = null
	var bd := 14.0
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o == null or not fits(o, s) or _taken(s, o, r):
			continue
		for m: Dictionary in list:
			var d := o.global_position.distance_to(G.vec(m.at))
			if d < bd:
				bd = d
				best = o
	return best


## Рассадить после загрузки: сперва тех, кому велено грести. Плот, что стоял сразу за кормой с грузом или с людьми, снова на верёвке.
func _back(list: Array) -> void:
	if not is_instance_valid(raft):
		raft = null
		var o := _raft_near()
		if o and (list.size() > room() or _laden(o) and o.global_position.distance_to(v.global_position) < 12.0):
			raft = o
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return will(a) == "row" and will(b) != "row")
	for m: Dictionary in list:
		if room() > 0:
			var at := G.vec(m.at)
			_seat_one(m, at)
			if at.distance_to(v.global_position) < v._len + ROPE * 2.0:
				_late[-1] = 99.0  # он уже на борту: садится на месте, а не лезет через борт


# --- груз


## Сколько кг ещё возьмёт шлюпка вместе с плотом.
func spare() -> float:
	return (Hold.room(v) if is_instance_valid(v) else 0.0) + (Hold.room(raft) if is_instance_valid(raft) else 0.0)
