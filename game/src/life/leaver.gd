class_name Leaver
extends Brain
## Дело кончено, а игрок ещё смотрит: человек не тает в воздухе, а уходит своими ногами. В деревне - в ближайший дом и закрывает за
## собой дверь, в поле - прочь, откуда шёл. Пропадает, только когда его уже не видно: за дверью, за холмом, за краем. С борта не
## прыгает: стоит на палубе, пока судно на виду. См. Person.depart.

const LONG := 240.0  # с: дольше к одному месту не идут
const MOST := 14  # больше уходящих сразу не держим: лишние - самые дальние, на кого не смотрят

var goal := Vector3.INF
var out := false
var door := false  # цель - дом: войдёт и закроет за собой дверь
var deck: Vehicle = null  # с этой палубы сойти некуда
var _spot := Vector3.ZERO
var _turn := 0.0
var _sat := false  # сидел на банке: там и остаётся, а не встаёт сквозь неё
var _to := Vector3.INF  # свободное место на палубе, куда отходит, в осях судна
var _road: Array = []
var _t := 0.0
var _look := 0.0
var _gate := {}
var _foot := Vector3.INF  # откуда входят в дверь
var _low := INF  # опора под ногами
var _in := false  # уже у порога или за ним


## Кому уходить пешком: кто на виду. Сидящих в лодке уводит сама лодка.
static func wants(q: Person) -> bool:
	if q.dead or not q.is_inside_tree() or not G.player.active or Rim.hidden(q.global_position):
		return false
	return q._afloat or not Comings.aboard(q.global_position) or _deck(q) != null


static func _deck(q: Person) -> Vehicle:
	var h := G.ray(q.global_position + Vector3(0, 0.6, 0), q.global_position - Vector3(0, 1.2, 0), G.LAYER_VEHICLE)
	return h.collider as Vehicle if not h.is_empty() else null


## out - прочь из деревни, а не в дом.
static func send(q: Person, out := false) -> void:
	_thin()
	var b := Leaver.new()
	b.ghost = true
	b.polite = true
	b.out = out
	b.deck = _deck(q)
	if b.deck:
		b._spot = b.deck.global_transform.affine_inverse() * q.global_position
		b._turn = q._yaw - b.deck.global_rotation.y
		b._sat = q.state == "sit"
	else:
		b._aim(q)
	q._drop_steps()
	q._get_up()
	q.collision_layer = G.LAYER_BODY
	q.brain = b


## Уже у порога: такого не окликают, он дома.
func away() -> bool:
	return _in or deck != null


func _aim(q: Person) -> void:
	_t = 0.0
	door = false
	_gate = {}
	_foot = Vector3.INF
	var v := G.folk.at(q.global_position, 90.0)
	if not out and not v.is_empty() and (is_same(v, q.village) or not G.folk.war.at_war(v, q.village)):
		var list := G.folk.dwellings(v)
		list.sort_custom(func(a: Vector3, c: Vector3) -> bool: return a.distance_squared_to(q.global_position) < c.distance_squared_to(q.global_position))
		for d: Vector3 in list.slice(0, 5):
			if d.distance_to(G.player.global_position) < 4.0:
				continue  # игрок в этом доме
			_gate = Doorway.of(v, d + Vector3(0, 0.4, 0))
			if not _gate.is_empty():
				_foot = (_gate.way as PackedVector3Array)[-1]
				goal = _foot
				door = true
				return
	var d := ((q.village.get("p", q.global_position) as Vector3) - q.global_position) * Vector3(1, 0, 1)
	if out and goal == Vector3.INF and not v.is_empty():
		d = Vector3(cos(float(v.get("a0", 1.0))), 0, sin(float(v.get("a0", 1.0))))  # все одной дорогой
	elif d.length() < 60.0 or goal != Vector3.INF:
		d = ((q.global_position - G.player.global_position) * Vector3(1, 0, 1)).rotated(Vector3.UP, 0.0 if goal == Vector3.INF else G.rng.randf_range(-0.9, 0.9))
	d = d.normalized() if d.length() > 1.0 else Vector3.FORWARD
	for i in 9:
		# Не в воду: сворачивает туда, где впереди суша.
		var o := d.rotated(Vector3.UP, (i + 1) / 2 * 0.45 * (1 if i % 2 else -1))
		goal = q.global_position + o * 400.0
		if not Ford.crosses(q.global_position, q.global_position + o * 45.0):
			return
	goal = q.global_position + d * 400.0


## Уходящих слишком много: дальние и те, на кого не смотрят, уходят раньше.
static func _thin() -> void:
	var all := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.brain is Leaver)
	if all.size() < MOST:
		return
	var best: Person = null
	var bd := 20.0
	for q: Person in all:
		var d := q.global_position.distance_to(G.player.global_position)
		if d > bd and not Brain.seen(q.global_position + Vector3(0, 1, 0), Rim.MAN):
			bd = d
			best = q
	if best:
		best.brain.done = true


## Свободные доски рядом: не в банке, не в люке и не там, где уже стоит другой уходящий.
func _clear_spot() -> void:
	_to = _spot
	for d: Vector2 in [Vector2.ZERO, Vector2(0, 0.8), Vector2(0, -0.8), Vector2(0.7, 0), Vector2(-0.7, 0), Vector2(0, 1.6), Vector2(0, -1.6)]:
		var at := Dockside._bare(deck, _spot.x + d.x, _spot.z + d.y)
		if absf(at.y - _spot.y) > 0.8 or G.folk.people.any(func(o: Variant) -> bool:
			var b: Leaver = (o as Person).brain as Leaver if is_instance_valid(o) else null
			return b != null and b != self and b.deck == deck and (b._to if b._to != Vector3.INF else b._spot).distance_to(at) < 0.6):
			continue
		_to = at
		if at.distance_to(_spot) > 0.15:
			_road = Berth.way(deck, _spot, at)
		return


func label(q: Person) -> String:
	return "%s, %s" % [q.pname, Lang.t("под стражей")] if q.tied else Lang.t("%s, возвращается домой") % q.pname


func drive(q: Person, dt: float) -> Array:
	_t += dt
	_look -= dt
	if _look < 0.0:
		_look = 0.5
		if Rim.hidden(q.global_position):
			done = true
			return [Vector3.ZERO, 0.0]
		_low = Boarding.sole(q.global_position) if deck == null and not _in and q._way.is_empty() else INF
	if _low < q.global_position.y - 0.9:
		# То, на чём стоял, ушло: падает в воду или на землю, а не ждёт в воздухе.
		q.global_position.y = maxf(_low, q.global_position.y - 6.0 * dt)
		q.velocity = Vector3.ZERO
		return [Vector3.INF, 0.0]
	if deck:
		if not is_instance_valid(deck):
			deck = null
			_aim(q)
			return [Vector3.ZERO, 0.0]
		if not _sat and _to == Vector3.INF:
			_clear_spot()
		if not _road.is_empty():
			# Застали на ходу или в чужом месте: доходит до свободных досок, банку перешагивает.
			var d := (_road[0] as Vector3) - _spot
			if d.length() <= dt * 1.1:
				_spot = _road.pop_front()
			else:
				_spot += d.normalized() * dt * 1.1
			if G.flat(d).length() > 0.05:
				_turn = lerp_angle(_turn, atan2(-d.x, -d.z), 1.0 - exp(-dt * 8.0))
		q.global_position = deck.global_transform * _spot
		q._yaw = deck.global_rotation.y + _turn
		q.velocity = Vector3.ZERO
		if _sat:
			q.state = "sit"
		elif _road.is_empty():
			q.state = "idle"
			q.step_down(dt)
		else:
			var steep: bool = absf((_road[0] as Vector3).y - _spot.y) > 0.3
			q.state = "work" if steep else "walk"
			task = "climb" if steep else ""
			if not steep:
				q.step_over(dt, deck)
			return [Vector3.INF, 0.0 if steep else 1.1]
		task = ""
		return [Vector3.INF, 0.0]
	if _in:
		# Вошёл. Игрок в этой же комнате - посидит с ним, а не исчезнет.
		bound = Vector3.INF
		q.state = "sit" if _t > 4.0 else "idle"
		return [Vector3.ZERO, 0.0]
	if goal == Vector3.INF:
		_aim(q)  # стоял на судне, а его больше нет: идти некуда, пока не выбрал дорогу
	var v := Brain.to(q, goal)
	if door and v.length() < 0.8:
		_in = true
		_t = 0.0
		q._gate = _gate
		q._way = Doorway.back(_gate)
		q._way.append((_gate.f as Transform3D) * Vector3(float(_gate.get("mid", 0.0)), float(_gate.y) + 0.02, float(_gate.deep) * 0.5))  # вглубь комнаты, а не на порог
		q._exit = true
		return [Vector3.ZERO, 0.0]
	if _t > LONG or not door and v.length() < 3.0:
		_aim(q)  # не дошёл или забрёл за край: дальше другой дорогой
	bound = goal
	return [v.normalized(), 1.5]
