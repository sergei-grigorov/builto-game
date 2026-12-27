class_name Boarding
extends RefCounted
## Шаг через борт. С палубы на причал сходят по сходням, в шлюпку спускаются вдоль борта, в лодку у берега ступают через планширь,
## и всё это ногами, а не прыжком на место. Пока человек перебирается, своими делами он не занят, см. Person._physics_process.
## Путь считается в осях того, на чём стоят: судно качается и идёт, а человек остаётся при нём.

const PACE := 1.7
const CLIMB := 0.85  # м/с вверх и вниз по борту
const FAR := 40.0  # дальше через борт не шагают: человек только что взят из дальней записи и здесь ещё не стоял
const STEPS := 8.0  # ближе этого, м, не переставляют и вне взгляда
const STEEP := 1.3  # выше этого не перешагнуть: лезут

var base: Node3D = null
var pts: Array[Vector3] = []
var sp := 0.0
var _at := Vector3.ZERO
var _on := false
var _t := 0.0
var _after := Callable()
var _task := ""


## Отправить человека на новое место. to - в мире, on - на чём оно: палуба, лодка, нет - земля. hull - борт, вдоль которого лезть.
static func send(q: Person, to: Vector3, on: Node3D = null, hull: Vehicle = null, after := Callable()) -> void:
	if not is_instance_valid(q) or not q.is_inside_tree():
		return
	var way := road(q.global_position, to, hull)
	walk(q, way, on, after)


## То же по готовому пути в мире.
static func walk(q: Person, way: Array, on: Node3D = null, after := Callable()) -> void:
	if way.is_empty():
		return
	# Несколько шагов проходят всегда: обернуться игрок успеет раньше, чем они сойдут.
	if hidden(q.global_position) and hidden(way[-1]) and q.global_position.distance_to(way[-1]) > STEPS or q.global_position.distance_to(way[-1]) > FAR:
		q.global_position = way[-1]
		q.reset_physics_interpolation()
		q.boarding = null
		if after.is_valid():
			after.call()
		return
	var b := Boarding.new()
	b.base = on
	var inv := on.global_transform.affine_inverse() if on else Transform3D.IDENTITY
	b._at = inv * q.global_position
	for p: Vector3 in way:
		b.pts.append(inv * p)
	b._on = on != null
	b._after = after
	q._get_up()
	q.boarding = b


## Игрок этого не увидит: можно и числами.
static func hidden(p: Vector3) -> bool:
	return p.distance_to(G.player.global_position) > 60.0 and Rim.unseen(p)


## Путь от места к месту: невысоко - перешагивают, высоко - к борту, по нему и через планширь.
static func road(from: Vector3, to: Vector3, hull: Vehicle = null) -> Array:
	var rise := to.y - from.y
	if absf(rise) < STEEP or hull == null:
		var mid := from.lerp(to, 0.5)
		mid.y = maxf(from.y, to.y) + (0.35 if G.flat(to - from).length() < 5.0 else 0.1)
		return [mid, to]
	var low := from if rise > 0.0 else to
	var high := to if rise > 0.0 else from
	var inv := hull.global_transform.affine_inverse()
	var a := inv * low
	var side := 1.0 if a.x >= 0.0 else -1.0
	var z := clampf(a.z, -hull._len * 0.36, hull._len * 0.36)
	var x := hull._wide * 0.5 + 0.30
	if hull.side_ladder:
		for p: Build.Piece in hull.side_ladder.pieces:
			if signf(p.xf.origin.x) == side:
				z = p.xf.origin.z
				x = absf(p.xf.origin.x) + 0.25
	var top := maxf((inv * high).y, Freight.brim(hull, z)) + 0.15
	var t := hull.global_transform
	var out := [t * Vector3(side * x, a.y, z), t * Vector3(side * x, top, z), t * Vector3(side * (hull._wide * 0.5 - 0.7), top, z), high]
	if rise > 0.0:
		return out
	out.reverse()
	return out.slice(1) + [low]


## Через борт в воду: к борту, через планширь и вниз. e - с какого борта, after - когда уже плывёт.
static func dive(q: Person, s: Vehicle, e: float, after := Callable()) -> void:
	var a := s.global_transform.affine_inverse() * q.global_position
	var p := s.global_transform * Vector3(e * (s._wide * 0.5 + 1.4), a.y, a.z)
	var l := G.water.level(p)
	if l > -900.0:
		p.y = l - 0.6
	walk(q, [s.global_transform * Vector3(e * s._wide * 0.5, a.y + 0.4, a.z), p], null, func() -> void:
		if not is_instance_valid(q):
			return
		if not hidden(q.global_position):
			Fx.splash(q.global_position + Vector3(0, 0.6, 0), 1.2)
			G.snd.any("splash", 3, q.global_position, -2.0)
		if after.is_valid():
			after.call())


## Место номера i рядом с этим: на пирсе в ряд вдоль него, а не за краем в воде.
static func beside(p: Vector3, i: int) -> Vector3:
	if i == 0:
		return p
	for k in 8:
		var a := k * PI * 0.25
		var q := p + Vector3(cos(a), 0, sin(a)) * 0.8 * i
		var h := Dockside.pave(q)
		if absf(h - p.y) < 0.8:
			return Vector3(q.x, h, q.z)
		var g := G.world.top(q.x, q.z)
		if h == -INF and Seaway.depth(q) < 0.3 and absf(g - p.y) < 1.2:
			return Vector3(q.x, g, q.z)
	return p


## С палубы на причал или на берег вплотную к судну: [точка борта, где ступают, дорога прочь]. Пусто - до берега не дотянуться.
static func gate(v: Dictionary, s: Vehicle) -> Dictionary:
	if v.is_empty():
		return {}
	var g := Freight.berth(v, s)
	if g.is_empty():
		return {}
	return {"rail": g.rail, "foot": g.foot, "root": g.root}


## Сойти на причал и дальше делать своё. true - есть куда.
static func off(q: Person, s: Vehicle, g: Dictionary, after := Callable()) -> bool:
	if g.is_empty():
		return false
	walk(q, [s.global_transform * (g.rail as Vector3), g.foot] + (g.root as Array).slice(1), null, after)
	return true


## Подняться с причала на палубу: сперва человек сам дошёл до места, где стоит нога сходней.
static func up(q: Person, s: Vehicle, g: Dictionary, deck: Vector3, after := Callable()) -> void:
	walk(q, [s.global_transform * (g.rail as Vector3), s.global_transform * deck], s, after)


## Шаг по пути. false - пришёл.
func step(q: Person, dt: float) -> bool:
	if _on and not is_instance_valid(base):
		return false  # то, на чём стоял, пропало
	_t += dt
	var t := base.global_transform if _on else Transform3D.IDENTITY
	var left := dt
	_task = ""
	sp = 0.0
	while left > 0.0 and not pts.is_empty():
		var d := pts[0] - _at
		var l := d.length()
		var steep := absf(d.y) > G.flat(d).length() * 1.6 and l > 0.25
		var pace := CLIMB if steep else PACE if _t < 12.0 else PACE * 2.0
		if steep:
			_task = "climb"
		else:
			sp = pace
		if l > 0.05:
			var w := t.basis * (d if not steep else (pts[1] - _at if pts.size() > 1 else d))
			if G.flat(w).length() > 0.05:
				q._yaw = lerp_angle(q._yaw, atan2(-w.x, -w.z), 1.0 - exp(-dt * 8.0))
		if l <= pace * left:
			_at = pts.pop_front()
			left -= l / pace
		else:
			_at += d / l * pace * left
			left = 0.0
	if _on and base is Vehicle:
		q.ride(base as Vehicle)
	q.global_position = t * _at
	q.velocity = Vector3.ZERO
	q.collision_layer = 0
	q.state = "work" if _task != "" else "walk"
	if q.brain:
		q.brain.task = _task
		q.brain.tool = ""
	if pts.is_empty():
		q.collision_layer = G.LAYER_BODY
		q.state = "idle"
		if q.brain:
			q.brain.task = ""
		return false
	return true


func finish() -> void:
	if _after.is_valid():
		_after.call()


# --- игрок


## Игрока провожают туда же: камера идёт по тому же пути, а не прыгает. until - что сделать в конце.
class Escort extends Node:
	var b := Boarding.new()

	func _physics_process(dt: float) -> void:
		var p := G.player
		if p.dead or p.vehicle or p.mount or b._on and not is_instance_valid(b.base):
			_over()
			return
		var t := b.base.global_transform if b._on else Transform3D.IDENTITY
		var d := b.pts[0] - b._at
		var pace := (Boarding.CLIMB if absf(d.y) > G.flat(d).length() * 1.6 else Boarding.PACE) * 1.3
		if d.length() <= pace * dt:
			b._at = b.pts.pop_front()
		else:
			b._at += d.normalized() * pace * dt
		p.global_position = t * b._at
		p.velocity = Vector3.ZERO
		if b.pts.is_empty():
			_over()

	func _over() -> void:
		G.player.set_physics_process(true)
		b.finish()
		queue_free()


static func me(to: Vector3, on: Node3D = null, hull: Vehicle = null, after := Callable()) -> void:
	var p := G.player
	p.velocity = Vector3.ZERO
	if p.dead or p.global_position.distance_to(to) > 30.0:
		p.global_position = to
		p.reset_physics_interpolation()
		p.set_physics_process(true)
		if after.is_valid():
			after.call()
		return
	p.carried()
	var e := Escort.new()
	var inv := on.global_transform.affine_inverse() if on else Transform3D.IDENTITY
	e.b.base = on
	e.b._on = on != null
	e.b._after = after
	e.b._at = inv * p.global_position
	for q: Vector3 in road(p.global_position, to, hull):
		e.b.pts.append(inv * q)
	G.folk.add_child(e)


# --- отпустить с судна


## Дойти до места, если оно дальше шага: в лодку с берега, с борта в шлюпку. true - пошёл, пока ничего больше не делать.
static func join(q: Person, to: Vector3, on: Node3D, hull: Vehicle = null) -> bool:
	if q.boarding:
		return true
	if q.global_position.distance_to(to) < 1.2:
		return false
	send(q, to, on, hull)
	return q.boarding != null


## Дело на судне кончено. Кого видно, тот не тает: сходит на причал и идёт домой, спускается в люк или остаётся на палубе.
static func retire(q: Person, s: Variant) -> void:
	if q.dead or q.brain == null or hidden(q.global_position) or not is_instance_valid(s) or (s as Vehicle).lost or (s as Vehicle).sunk:
		if q.brain:
			q.brain.done = true
		return
	var ship := s as Vehicle
	var a := ship.global_transform.affine_inverse() * q.global_position
	if (absf(a.x) > ship._wide * 0.5 + 1.0 or absf(a.z) > ship._len * 0.5 + 1.0) and Seaway.depth(q.global_position) < 0.4:
		q._get_up()
		Leaver.send(q)
		return
	var b := Rest.new()
	b.ghost = true
	b.ship = ship
	b.at = a
	q.boarding = null
	if absf(a.x) > ship._wide * 0.45:
		b.at = Mate.on_deck(ship, Vector3(signf(a.x) * ship._wide * 0.28, 0, a.z))
		send(q, ship.global_transform * b.at, ship, ship)
	q.brain = b


## Лодки больше нет, а человек в ней на виду: близко берег - выходит на него, далеко - плывёт к нему.
static func quit_boat(q: Person) -> void:
	if q.dead or hidden(q.global_position):
		if q.brain:
			q.brain.done = true
		return
	q._get_up()
	q.boarding = null
	var o := Exodus.shore_near(q.global_position, 30.0)
	if o != Vector3.INF and G.flat(o).distance_to(G.flat(q.global_position)) < 9.0:
		Leaver.send(q)
		send(q, o + Vector3(0, 0.1, 0))
	else:
		Raid.overboard(q, null)


## Свободен, но ещё на палубе.
class Rest extends Brain:
	var ship: Vehicle
	var at := Vector3.ZERO
	var low := false  # уже в трюме
	var _t := 1.0
	var _n := 0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("матрос")]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func drive(q: Person, dt: float) -> Array:
		if not is_instance_valid(ship) or ship.lost:
			done = true
			return [Vector3.ZERO, 0.0]
		q.global_position = ship.global_transform * at
		q.velocity = Vector3.ZERO
		q.state = "idle"
		q.collision_layer = 0
		_t -= dt
		if _t > 0.0:
			return [Vector3.ZERO, 0.0]
		_t = 1.5
		_n += 1
		if Boarding.hidden(q.global_position) or low and not Brain.seen(q.global_position + Vector3(0, 1, 0)):
			done = true
			return [Vector3.ZERO, 0.0]
		if low or ship.linear_velocity.length() > 0.5:
			return [Vector3.ZERO, 0.0]
		var g := Boarding.gate(G.folk.at(ship.global_position, 160.0), ship)
		if Boarding.off(q, ship, g, func() -> void:
			if is_instance_valid(q) and not q.dead:
				Leaver.send(q)):
			return [Vector3.ZERO, 0.0]
		if _n > 2 and not low:
			var way := Boarding.hold_way(ship, at)
			if not way.is_empty():
				low = true
				at = way[-1]
				Boarding.walk(q, way.map(func(p: Vector3) -> Vector3: return ship.global_transform * p), ship)
		return [Vector3.ZERO, 0.0]


## Дорога по палубе к люку и вниз, в осях судна. Пусто - трюма нет.
static func hold_way(s: Vehicle, from: Vector3) -> Array:
	var h := Freight.hatch_of(s)
	if h.get("flat", true) or not h.has("mouth"):
		return []
	var d: Vector3 = h.deck
	var m: Vector3 = h.mouth
	return Berth.way(s, from, d) + [Vector3(m.x, d.y + 0.1, m.z), m]


## Выйти из трюма на палубу: человек был внизу, наверх поднялся по трапу. Отдаёт, куда его поставить, и дорогу в мире.
static func hold_out(s: Vehicle) -> Array:
	var h := Freight.hatch_of(s)
	if h.get("flat", true) or not h.has("mouth"):
		return []
	var d: Vector3 = h.deck
	var m: Vector3 = h.mouth
	return [s.global_transform * m, s.global_transform * Vector3(m.x, d.y + 0.1, m.z), s.global_transform * d]
