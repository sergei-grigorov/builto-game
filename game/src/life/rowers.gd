class_name Rowers
extends RefCounted
## Отряд в настоящей шлюпке: садится с игроком на свободные места, гребёт вместе с ним или без него, куда велено, и сходит на берег.
## На вёсла садятся столько, сколько пар, остальные - на банки. Кому и грузу не хватило места, те едут на плоту: он привязан к шлюпке
## и идёт следом. Вторую шлюпку ради одного человека не строят, а ради большого груза - строят: на её вёслах свои люди (second), и идёт
## она за первой сама.

const NEAR := 45.0  # дальше своей шлюпки не ищут, м
const ROPE := 3.4  # длина буксира, м
const DEEP := 0.55  # где пройдёт шлюпка, м
const RAFT := 4  # сколько человек держит плот

var s: Squad
var v: Vehicle = null
var raft: Vehicle = null  # плот на буксире
var men: Array = []  # кто едет
var to := Vector3.INF  # куда гребут по приказу
var landing := false  # дойдя, сойти на берег
var second := false  # это вторая шлюпка с грузом: держится за первой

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


func _init(squad: Squad, behind := false) -> void:
	s = squad
	second = behind


# --- выбор лодки и мест


## Годится ли лодка: своя, открытая, на плаву, с банками.
static func fits(o: Vehicle, q: Squad) -> bool:
	return is_instance_valid(o) and o.folk == "" and not o.lost and not o.sunk and o.stowed == null and not o.hauling and not o.held and o != q.vessel and o._wheels.is_empty() and o._len < 10.6 and not o.is_raft() and not Rowing.seats(o.parts, Transform3D.IDENTITY).is_empty()


## Своя шлюпка: та, где игрок, а нет - ближняя к нему.
static func craft(q: Squad, far := NEAR) -> Vehicle:
	var p := G.player
	for o: Vehicle in [p.vehicle, p.deck]:
		if fits(o, q) and o != q.consort.v:
			return o
	var best: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o != q.consort.v and o.global_position.distance_to(p.global_position) < (far if best == null else best.global_position.distance_to(p.global_position)) and fits(o, q):
			best = o
	return best


## Свой плот на воде рядом со шлюпкой: пустой или с грузом.
func _raft_near() -> Vehicle:
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o.is_raft() and o.folk == "" and not o.lost and not o.sunk and not o.driven and o != G.player.deck and o.global_position.distance_to(v.global_position) < NEAR and Pilot.depth(o.global_position) > 0.25:
			return o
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
	var a: Dictionary = _place[i]
	if a.on != v:
		return 3
	if int(a.row) < 0:
		return 1
	return 2 if G.player.vehicle == v and v._mine == int(a.row) else 0


## Лучшее из свободных мест. -1 - нет ни одного.
func _pick(me: Vector3) -> int:
	var best := -1
	for i in _place.size():
		if _free(i, me) and (best < 0 or _rank(i) < _rank(best)):
			best = i
	return best


## Сколько человек ещё войдёт. Одно место всегда за игроком.
func room() -> int:
	places()
	var me := _me()
	var n := range(_place.size()).filter(func(i: int) -> bool: return _free(i, me)).size()
	return maxi(0, n - (1 if me == Vector3.INF and not second else 0))


func index(m: Dictionary) -> int:
	for i in men.size():
		if is_same(men[i], m):
			return i
	return -1


# --- приказы


## Посадить этих людей в шлюпку. Ответ отряда.
func embark(list: Array) -> String:
	if not is_instance_valid(v) or not fits(v, s):
		v = craft(s)
	if v == null:
		return Lang.t("Своей шлюпки рядом нет: подойди к ней или прикажи построить")
	if Pilot.depth(v.global_position) < 0.2:
		v = null
		return Lang.t("Шлюпка на берегу: сперва спустите её на воду")
	if not is_instance_valid(raft):
		raft = null
	var go: Array = list.filter(func(m: Dictionary) -> bool: return index(m) < 0 and not m.has("held") and not m.get("watch", false))
	if go.is_empty():
		return Lang.t("Все уже в шлюпке")
	if not second and s.stowing.is_empty():
		go = _crew_second(go)
	if go.size() > room() and raft == null:
		raft = _raft_near()  # второй шлюпки ради пары человек не надо
	var n := mini(go.size(), room())
	for m: Dictionary in go.slice(0, n):
		_seat_one(m)
	_more = go.slice(n)
	if _more.is_empty():
		return Lang.t("Садимся в шлюпку: %d") % n if raft == null else Lang.t("Садимся: кому не хватило места, едет на плоту за шлюпкой")
	if raft != null or not s.plot.is_empty():
		return Lang.t("Садимся: %d. Остальным места нет даже на плоту, ждут на берегу: %d") % [n, _more.size()]
	var bad := RaftOrder.lay(s, false)
	if bad != "":
		return Lang.t("Садимся: %d. Остальным нужен плот, но связать его здесь нельзя. %s") % [n, bad]
	for m: Dictionary in _more:
		m.job = "raft"
	return Lang.t("Садимся: %d. На остальных свяжем плот и поведём его за шлюпкой") % n


## Рядом вторая шлюпка с грузом: часть людей садится на её вёсла, остальные - сюда.
func _crew_second(go: Array) -> Array:
	var r := s.consort
	if not r.men.is_empty() or go.size() + men.size() < 2:
		return go
	r.v = Stowage.other(s, v)
	if r.v == null or Stowage.things(r.v).is_empty() or r.v.rows.is_empty():
		r.v = null
		return go
	var k := clampi((go.size() + men.size()) / 2, 1, mini(r.v.rows.size(), go.size() - (1 if men.is_empty() else 0)))
	var team := go.slice(go.size() - k)
	r.embark(team)
	G.say(Lang.t("%s: на вёслах второй шлюпки %d, идёт за нами") % [s.word(), r.men.size()], "ok")
	return go.slice(0, go.size() - k)


func _seat_one(m: Dictionary) -> void:
	places()
	var i := _pick(_me())
	if i < 0:
		return
	var q := s.person(m)
	if q:
		s._free(q)
	m.job = "cutter"
	men.append(m)
	_sit.append(i)
	_at.append(_place[i].at)
	_in.append(false)
	_late.append(0.0)


## Грести к этой точке. Ответ отряда.
func row_to(p: Vector3, ashore := false) -> String:
	if v == null or men.is_empty():
		return Lang.t("Сначала посади людей в шлюпку")
	if p == Vector3.INF:
		return Lang.t("Не вижу, куда: посмотри на воду или на берег")
	if v.rows.is_empty():
		return Lang.t("Вёсел на шлюпке нет: грести нечем")
	if not range(men.size()).any(func(i: int) -> bool: return int(_place[_sit[i]].row) >= 0):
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
	return Lang.t("Есть сушить вёсла")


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
	for l: Array in [men, _sit, _at, _in, _late]:
		l.clear()
	to = Vector3.INF
	landing = false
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
		if men.is_empty():
			return []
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
	if int(a.row) >= 0 and (to != Vector3.INF or v.oar_call().has(int(a.row))):
		v.man(int(a.row))
		if absf(v.row_power) > 0.05:
			b.task = "row"
	return [Vector3.INF, 0.0]


func _leave(i: int) -> void:
	for l: Array in [men, _sit, _at, _in, _late]:
		l.remove_at(i)


## Общее на всех, раз в шаг: путь, руль, буксир.
func _step(dt: float) -> void:
	var p := G.player
	_slow -= dt
	if _slow < 0.0:
		_slow = 0.5
		_mind()
	if p.vehicle == v:
		if p.stick.length() > 0.3 and to != Vector3.INF:
			to = Vector3.INF  # взялся сам
			landing = false
			_led = false
		# Гребёт вместе с отрядом - садится на кормовую пару: впереди сидят остальные, и вёсла у каждого свои.
		var aft := v.rows.size() - 1
		for i in v.rows.size():
			if v.rows[i].position.z > v.rows[aft].position.z:
				aft = i
		if v._mine >= 0 and v._mine != aft and v.rows.size() > 1 and p._seat.origin.z < v.rows[aft].position.z + 0.2:
			p._seat.origin.z += v.rows[aft].position.z - v.rows[v._mine].position.z
			v._mine = aft
		# Игрок у румпеля, а на первой паре уже сидят: грести им, а не ему.
		if v._mine == 0 and p._seat.origin.z > v.rows[0].position.z + 0.75 and range(men.size()).any(func(i: int) -> bool: return _in[i] and int(_place[_sit[i]].row) == 0):
			v._mine = -1
	if second:
		_escort(dt)
		if men.is_empty():
			return
	if to != Vector3.INF:
		_row(dt)
	elif _led:
		_let_go()
	_tow(dt)


## Вторая шлюпка держится за кормой первой. Сошли с первой на берег - подходит к нему и выгружает своих гребцов.
func _escort(dt: float) -> void:
	_trail -= dt
	if _trail > 0.0:
		return
	_trail = 0.7
	var a := s.rowers.v
	if not is_instance_valid(a) or a.lost or a.sunk or landing:
		return
	var p := G.player
	var left := s.rowers.men.is_empty() and p.vehicle != a and p.deck != a
	var gap := G.flat(a.global_position - v.global_position).length()
	if left and _sailed and gap < 18.0:
		if Boarding.landing(v.global_position, 14.0, 0.6) != Vector3.INF:
			G.say("%s: %s" % [s.word(), quit(true)], "ok")
		else:
			row_to(bank(), true)
		return
	var end := a.global_position + (a.global_basis.z * Vector3(1, 0, 1)).normalized() * (a._len * 0.5 + v._len * 0.5 + (9.0 if is_instance_valid(s.rowers.raft) else 4.0))
	# Стояли борт о борт у берега, и вторая первой мешает: пусть сперва отгребёт вперёд и в сторону, см. _yields.
	if s.rowers.to != Vector3.INF and not left and gap < _room_for(a):
		var on := ((s.rowers.to - a.global_position) * Vector3(1, 0, 1)).normalized()
		var off := (v.global_position - a.global_position) * Vector3(1, 0, 1)
		if to == Vector3.INF and off.dot(on) > -1.0:
			var side := Vector3.UP.cross(on)
			side *= 1.0 if side.dot(off) >= 0.0 else -1.0
			for q: Vector3 in [on * 7.0 + side * 8.0, on * 10.0 - side * 8.0, on * 13.0]:
				var p1 := v.global_position + q
				if range(2, 11).all(func(k: int) -> bool: return Pilot.depth(v.global_position.lerp(p1, k / 10.0)) > DEEP):
					p1.y = G.world.water_level(p1.x, p1.z)
					to = p1
					_way = [p1]
					_ask = {}
					_sailed = true
					break
		if to != Vector3.INF:
			return
	# Первая отходит, вторая ждёт, а не лезет ей под нос.
	if gap < a._len * 0.5 + v._len * 0.5 + 3.0 or gap < 16.0 and (left or G.flat(end - v.global_position).length() < 7.0):
		if to != Vector3.INF:
			rest()
		return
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


## Раз в полсекунды: место, куда сел игрок, ему уступают; готов плот - садятся остальные.
func _mind() -> void:
	places()
	var me := _me()
	for i in men.size():
		var k := int(_sit[i])
		if me != Vector3.INF and k < _place.size() and _place[k].on == v and G.flat((_place[k].at as Vector3) - me).length() < 0.62:
			var j := _pick(me)
			_sit[i] = j if j >= 0 else k  # пересесть некуда - остаётся
	# За вёслами не пустуют места, пока кто-то сидит просто так.
	for j in _place.size():
		if _rank(j) == 0 and _free(j, me):
			for i in range(men.size() - 1, -1, -1):
				if int(_sit[i]) < _place.size() and _rank(_sit[i]) in [1, 2] and _in[i]:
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


## Вторая стояла вплотную и отходит первой: переждать, но не дольше сорока секунд. Гружёная трогается небыстро.
func _yields(dt: float) -> bool:
	var c := s.consort
	if second or c.men.is_empty() or not is_instance_valid(c.v) or c.to == Vector3.INF or G.flat(c.v.global_position - v.global_position).length() > _room_for(c.v):
		_polite = 0.0
		return false
	_polite += dt
	return _polite < 40.0


func _row(dt: float) -> void:
	if _way.is_empty():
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
	if _yields(dt):
		v.coxed = 0
		return
	_led = true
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
		G.say(Lang.t("%s: не пройти, что-то держит шлюпку") % s.word(), "bad")
		rest()
		return
	var off := angle_difference(v.global_rotation.y, atan2(-d.x, -d.z)) - v.angular_velocity.y * 1.1
	v._steer = move_toward(v._steer, clampf(-off * 1.7, -1.0, 1.0), dt * 2.5)
	var near := G.flat(to - v.global_position).length()
	v.throttle = move_toward(v.throttle, 0.25 if absf(off) > 1.0 else 0.45 if near < 7.0 else 1.0, dt * 0.9)


func _arrive() -> void:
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


## Записали, пока сидели в шлюпке: после загрузки садятся снова.
func resume() -> void:
	var back := s.mates.filter(func(m: Dictionary) -> bool: return m.job == "cutter" and s.rowers.index(m) < 0 and s.consort.index(m) < 0)
	if back.is_empty():
		return
	v = craft(s, 14.0)
	if v == null:
		for m: Dictionary in back:
			m.job = "follow"
		return
	if back.size() > room():
		raft = _raft_near()
	for m: Dictionary in back.slice(0, room()):
		_seat_one(m)
	for i in _late.size():
		_late[i] = 99.0
	back = back.filter(func(m: Dictionary) -> bool: return index(m) < 0)
	# Остальные сидели на вёслах второй шлюпки: она стоит рядом с первой.
	var r := s.consort
	r.v = Stowage.other(s, v) if not back.is_empty() else null
	if r.v:
		for m: Dictionary in back.slice(0, r.room()):
			r._seat_one(m)
		for i in r._late.size():
			r._late[i] = 99.0
	for m: Dictionary in back:
		if r.index(m) < 0:
			m.job = "follow"


# --- груз


## Сколько кг ещё возьмёт шлюпка вместе с плотом.
func spare() -> float:
	return (Hold.room(v) if is_instance_valid(v) else 0.0) + (Hold.room(raft) if is_instance_valid(raft) else 0.0)
