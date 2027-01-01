class_name Boarding
extends RefCounted
## Шаг через борт. С палубы на причал сходят по сходням, в шлюпку спускаются вдоль борта, в лодку у берега ступают через планширь,
## и всё это ногами, а не прыжком на место. Пока человек перебирается, своими делами он не занят, см. Person._physics_process.
## Путь считается в осях того, на чём стоят: судно качается и идёт, а человек остаётся при нём.

const PACE := 1.7
const CLIMB := 0.85  # м/с вверх и вниз по борту
const FAR := 40.0  # дальше через борт не шагают: человек только что взят из дальней записи и здесь ещё не стоял
const STEPS := 8.0  # ближе этого, м, не переставляют и вне взгляда
const HOP := 1.1  # м: через такую щель между бортом и настилом шагают
const STEEP := 1.3  # выше этого не перешагнуть: лезут

var wait := 0.0  # с: столько ещё стоит, пока перелезают другие
var base: Node3D = null
var pts: Array[Vector3] = []
var sp := 0.0
var _at := Vector3.ZERO
var _on := false
var _t := 0.0
var soil := false  # идёт ногами по тому, что под ним, а не через борт
var rising := false  # лезет на настил
var _legs: Array = []  # что ещё впереди, см. plan
var _after := Callable()
var _task := ""
var craft: Node3D = null  # лодка, из которой выходит: пока он не за бортом, опора - она
var _held := Vector3.INF  # где был прошлым шагом, когда шёл в лодку


## Отправить человека на новое место. to - в мире, on - на чём оно: палуба, лодка, нет - земля. hull - борт, вдоль которого лезть.
## of - лодка, из которой выходят; не сказана - та, что у его дела.
static func send(q: Person, to: Vector3, on: Node3D = null, hull: Vehicle = null, after := Callable(), of: Node3D = null) -> void:
	if not is_instance_valid(q) or not q.is_inside_tree():
		return
	if of == null and q.brain:
		var b: Variant = q.brain.get("boat")
		if is_instance_valid(b) and b is Node3D:
			of = b
	trek(q, plan(q.global_position, to, on, hull, of), after)
	if q.boarding:
		q.boarding.craft = of if of != null and holds(of, q.global_position) else null


## Дорога частями: [в чьих осях, точки в мире, по земле ли]. Через борт шагают, а дальше идут ногами по тому, что под ними:
## по настилу, песку, дну; глубоко - плывут. По воздуху над водой не ходят, как бы далеко ни было место.
static func plan(from: Vector3, to: Vector3, on: Node3D = null, hull: Vehicle = null, of: Node3D = null) -> Array:
	var rise := to.y - from.y
	if absf(rise) >= STEEP and hull != null:
		var way := road(from, to, hull)
		if rise > 0.0:
			if G.flat(way[0] - from).length() < 2.5:
				return [[on, way, false]]  # из шлюпки у самого борта
			var foot: Vector3 = way[0]
			foot.y = sole(foot)
			return [[null, [foot], true], [on, way.slice(1), false]]
		if on != null or G.flat(way[-1] - way[-2]).length() < 1.2:
			return [[on, way, false]]
		var low: Vector3 = way[-2]
		low.y = maxf(low.y, sole(low))
		return [[null, way.slice(0, -2) + [low], false], [null, [to], true]]
	if on != null:
		if holds(on, from) or of != null and of != on and holds(of, from):
			return [[on, road(from, to), false]]
		var e := over(on, to, from)
		if G.flat(e[1] - from).length() < 0.6:
			return [[on, [e[0], to], false]]
		return [[null, [e[1]], true], [on, [e[0], to], false]]
	if of == null and hull != null:
		of = hull
	if of != null and holds(of, from):
		var e := over(of, from, to)
		return [[null, [e[0], e[1]], false], [null, [to], true]]
	return [[null, [to], true]]


static var _shell: Array = []


## Корпус в своих осях: [полуширина, полудлина, верх борта].
static func box(b: Node3D, z := 0.0) -> Array:
	if b is Vehicle:
		var v := b as Vehicle
		return [v._wide * 0.5, v._len * 0.5, Freight.brim(v, z)]
	if b is LogRaft:
		return [LogRaft.HALF.x, LogRaft.HALF.y, LogRaft.DECK]
	if _shell.is_empty():
		Laps.asked(&"борт шлюпки")
		var m := Squad.boat_mesh()
		var a := m.get_aabb()
		var top := 0.0
		for p: Vector3 in m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if absf(p.z - a.get_center().z) < 0.7 and absf(p.x - a.get_center().x) > a.size.x * 0.36:
				top = maxf(top, p.y)
		_shell = [a.size.x * 0.5, a.size.z * 0.5, top + Dockside.trim_boat().origin.y]
	return _shell


## Стоит ли точка в этой лодке или на этой палубе.
static func holds(b: Node3D, p: Vector3) -> bool:
	var a := b.global_transform.affine_inverse() * p
	var s := box(b, a.z)
	return absf(a.x) < float(s[0]) + 0.2 and absf(a.z) < float(s[1]) + 0.2 and a.y > -1.5


## Где переступают через борт между местом внутри и местом снаружи, в мире: [верх борта, куда ступает нога за ним].
static func over(b: Node3D, inside: Vector3, outside: Vector3) -> Array:
	var out := _over(b, inside, outside)
	if not _heap(out[1]):
		return out
	# Прямо там лежит штабель: выходят рядом с ним, а не на него.
	for a: float in [0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var got := _over(b, inside, inside + (outside - inside).rotated(Vector3.UP, a))
		if not _heap(got[1]):
			return got
	return out


static func _heap(p: Vector3) -> bool:
	return not is_nan(Person.lofty(G.ray(p + Vector3(0, 1.6, 0), p - Vector3(0, 1.0, 0), G.LAYER_BUILD)))


static func _over(b: Node3D, inside: Vector3, outside: Vector3) -> Array:
	var t := b.global_transform
	var a := t.affine_inverse() * inside
	var d := (t.affine_inverse() * outside - a) * Vector3(1, 0, 1)
	if d.length() < 0.05:
		d = Vector3(1, 0, 0)
	d = d.normalized()
	var s := box(b, a.z)
	var k := 1e9
	if absf(d.x) > 0.01:
		k = minf(k, (signf(d.x) * float(s[0]) - a.x) / d.x)
	if absf(d.z) > 0.01:
		k = minf(k, (signf(d.z) * float(s[1]) - a.z) / d.z)
	k = maxf(k, 0.0)
	var e := a + d * k
	e.y = float(s[2]) + 0.04
	var o := t * (a + d * (k + 0.4))
	o.y = sole(o)
	if outside.y - o.y > 0.7:
		# Рядом стенка или настил: с борта прямо на их край, а не через воду к середине пирса.
		var rim := t * e
		var way := (outside - rim) * Vector3(1, 0, 1)
		var r := 0.2
		while r <= minf(way.length(), HOP):  # дальше не дотянуться: сходят в воду и вылезают на настил, а не идут к нему по воздуху
			var q := rim + way.normalized() * r
			q.y = outside.y
			if sole(q, outside.y) > outside.y - 0.5:
				q = rim + way.normalized() * minf(r + 0.35, way.length())
				o = Vector3(q.x, sole(Vector3(q.x, outside.y, q.z), outside.y), q.z)
				break
			r += 0.2
	return [t * e, o]


## Высота подошв в этой точке: настил, камень, песок или дно, а над глубиной - насколько погружён пловец.
## aim - высота места, куда идёт: кому надо на настил, тот у его края лезет наверх, а не плывёт под досками.
static func sole(p: Vector3, aim := -INF) -> float:
	var y := G.world.top(p.x, p.z)
	var from := Vector3(p.x, maxf(p.y, minf(aim, p.y + 3.0)) + 0.9, p.z)
	var h := G.ray(from, p - Vector3(0, 1.6, 0), G.LAYER_BUILD | G.LAYER_TERRAIN)
	if G.water.level(p) > y and (h.is_empty() or (h.position as Vector3).y < p.y - 0.3):
		# Над водой луч проходит в щель между досками, а нога в неё нет.
		var o := Vector3(0.07, 0, 0.05)
		var side := G.ray(from + o, p + o - Vector3(0, 1.6, 0), G.LAYER_BUILD)
		if not side.is_empty() and (h.is_empty() or (side.position as Vector3).y > (h.position as Vector3).y):
			h = side
	if not h.is_empty() and (h.normal as Vector3).y > 0.5:
		y = (h.position as Vector3).y + skin(h)
		var top := Dockside.pave(p)
		if top > y and top - y < 0.4 and p.y > top - 0.5:
			y = top  # кромка набережной: плиты над ней нарисованы, а тела у них издали нет
	else:
		var pave := Dockside.pave(p)
		if pave > y and p.y > pave - (Dockside.UNDER if aim > pave - 1.0 else 2.0):
			y = pave
	var l := G.water.level(p)
	return l - Person.DRAFT if l > -900.0 and l - y > Person.SWIM else y


## Насколько пухлые доски и булыжник, которыми одет настил, выше самой детали: ноги стоят на них, а не в них.
static func skin(h: Dictionary) -> float:
	var p: Build.Piece = G.build.piece_at(h.collider, h.shape) if h.has("shape") else null
	if p == null or p.xf.basis.y.y < 0.95:
		return 0.0
	if p.item == "ashlar" and p.size.x > 1.4 and p.size.z > 1.4 and p.size.y < 0.36:
		return 0.06
	return 0.02 if p.item == "plank" and p.size.y < 0.2 else 0.0


## Ближнее место, куда из лодки у p выходят ногами: сухо, не обрыв, и вброд туда нигде не выше пояса. skip - сколько от p занято корпусом.
## INF - берега рядом нет, и выходить тут некуда. wade - глубже этого вброд не идут.
static func landing(p: Vector3, far := 12.0, skip := 0.0, wade := 0.95) -> Vector3:
	var w := Dockside.mirror(p)
	var r := skip + 0.6
	while r <= far:
		for i in 16:
			var d := Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0))
			var o := p + d * r
			if Dockside._deep(o) > 0.12:
				continue
			var y := G.world.top(o.x, o.z)
			if y > w + 1.3:
				continue
			var ok := true
			var k := skip
			while k < r and ok:
				ok = Dockside._deep(p + d * k) < wade
				k += 0.6
			if ok:
				return Vector3(o.x, y, o.z)
		r += 0.6
	return Vector3.INF


## То же по готовому пути в мире.
static func walk(q: Person, way: Array, on: Node3D = null, after := Callable()) -> void:
	if not way.is_empty():
		trek(q, [[on, way, false]], after)


## С палубы в лодку у борта: к фальшборту против неё, через планширь и на своё место. from - где стоит на судне, deck - дорога до палубы.
static func aboard_boat(q: Person, ship: Vehicle, boat: Node3D, deck: Array, seat: Vector3) -> void:
	var inv := ship.global_transform.affine_inverse()
	var a := inv * seat
	var from: Vector3 = inv * (deck[-1] as Vector3) if not deck.is_empty() else inv * q.global_position
	var z := clampf(a.z, -ship._len * 0.36, ship._len * 0.36)
	var side := 1.0 if a.x >= 0.0 else -1.0
	var edge := Mate.on_deck(ship, Vector3(side * maxf(0.3, ship._wide * 0.5 - 0.7), 0, z))
	var way := deck.duplicate()
	way.append_array(Berth.way(ship, from, edge).map(func(p: Vector3) -> Vector3: return ship.global_transform * p))
	way.append(ship.global_transform * Vector3(side * ship._wide * 0.5, maxf(edge.y, Freight.brim(ship, z)) + 0.05, z))
	trek(q, [[ship, way, false], [boat, [seat], false]])


## Пройти дорогу из частей, см. plan.
static func trek(q: Person, legs: Array, after := Callable()) -> void:
	var end: Vector3 = legs[-1][1][-1]
	# Переставляют только там, где игрок этого не увидит, и того, кто лишь миг назад появился и нигде ещё не стоял. Остальные идут, сколько бы ни было.
	var far := q.global_position.distance_to(end)
	if far > STEPS and Rim.leap(q.global_position, end) or far > FAR and q.newborn():
		q.global_position = end
		q.reset_physics_interpolation()
		q.boarding = null
		if after.is_valid():
			after.call()
		return
	var b := Boarding.new()
	for l: Array in legs:
		var inv := (l[0] as Node3D).global_transform.affine_inverse() if l[0] != null else Transform3D.IDENTITY
		b._legs.append([l[0], (l[1] as Array).map(func(p: Vector3) -> Vector3: return inv * p), l[2]])
	b._after = after
	b._next(q.global_position)
	q._get_up()
	q._raise(0.0)
	q.boarding = b


## Следующая часть дороги. from - где он сейчас, в мире.
func _next(from: Vector3) -> void:
	var l: Array = _legs.pop_front()
	_on = l[0] != null
	base = l[0] if _on and is_instance_valid(l[0]) else null
	pts.assign(l[1])
	soil = l[2]
	_at = base.global_transform.affine_inverse() * from if base else from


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
	if absf(a.x) < hull._wide * 0.5 - 0.25 and absf(a.z) < hull._len * 0.42:
		# Нижний конец не за бортом, а на палубе: туда спускаются внутри, а не по наружному борту сквозь обшивку.
		var h := inv * high
		var over := hull.global_transform * Vector3(clampf(h.x, -hull._wide * 0.5 + 0.6, hull._wide * 0.5 - 0.6), h.y, h.z)
		var under := Vector3(over.x, low.y, over.z)
		return [under, over, to] if rise > 0.0 else [over, under, to]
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
	_plank(s, g)
	walk(q, [s.global_transform * (g.rail as Vector3), g.foot] + (g.root as Array).slice(1), null, after)
	return true


## Сходни под ноги тому, кто сходит, когда груза уже нет и они убраны: по воздуху к причалу не идут. Лежат, пока по ним ходят.
static func _plank(s: Vehicle, g: Dictionary) -> void:
	for n: Node in G.tree.get_nodes_in_group("gangway"):
		if (n as Wares.Gangway).ship == s and not n.is_queued_for_deletion():
			if n.has_meta("till"):
				n.set_meta("till", Time.get_ticks_msec() + 12000)
			return
	var p := Wares.Gangway.new(s, (g.foot as Vector3) + Vector3(0, 0.05, 0), g.rail)
	p.set_meta("till", Time.get_ticks_msec() + 12000)
	G.game.add_child(p)


## Подняться с причала на палубу: сперва человек сам дошёл до места, где стоит нога сходней.
static func up(q: Person, s: Vehicle, g: Dictionary, deck: Vector3, after := Callable()) -> void:
	_plank(s, g)
	walk(q, [s.global_transform * (g.rail as Vector3), s.global_transform * deck], s, after)


## Шаг по пути. false - пришёл.
func step(q: Person, dt: float) -> bool:
	if _on and not is_instance_valid(base):
		return false  # то, на чём стоял, пропало
	if wait > 0.0:
		# Борт переходят по одному: ждёт очереди там, где стоял.
		wait -= dt
		sp = 0.0
		if _on:
			q.global_position = base.global_transform * _at
		q.velocity = Vector3.ZERO
		q.state = "idle"
		return true
	_t += dt
	if _on and not base is Vehicle and not pts.is_empty() and base.is_inside_tree():
		# Лодка отчалила, пока он тянулся к ней с борта: место в ней уехало, и сам он уехал бы за ней по воздуху.
		if _held != Vector3.INF and q.global_position.distance_to(base.global_transform * pts[-1]) > 5.0 and not holds(base, q.global_position):
			_after = Callable()
			return false
		_held = q.global_position
	var t := base.global_transform if _on else Transform3D.IDENTITY
	var left := dt
	_task = ""
	sp = 0.0
	if soil:
		_plod(q, dt)
		left = 0.0
	else:
		q._wade(0.0, dt)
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
	if pts.is_empty() and not _legs.is_empty():
		var l: Array = _legs[0]
		if l[0] != null and is_instance_valid(l[0]) and not l[2] and q.global_position.distance_to((l[0] as Node3D).global_transform * (l[1][0] as Vector3)) > 5.0:
			_after = Callable()  # лодка отошла: по воздуху за ней не идут, остаётся, где стоит
			return false
		_next(q.global_position)
		return true
	if pts.is_empty():
		q.collision_layer = G.LAYER_BODY
		q.state = "idle"
		if q.brain:
			q.brain.task = ""
		return false
	return true


## Шаг по земле: вперёд к точке, а высота - по опоре. По пояс идёт медленнее, глубже плывёт, см. Person._wade.
func _plod(q: Person, dt: float) -> void:
	var d := (pts[0] - _at) * Vector3(1, 0, 1)
	sp = q._wade(PACE if _t < 12.0 else PACE * 2.0, dt)
	if d.length() > 0.05:
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 8.0))
	var aim := pts[0].y
	rising = false
	if sole(_at, aim) > _at.y + 0.3:
		sp = 0.0  # уступ: сперва забирается
		rising = true
	elif d.length() <= sp * dt:
		var p: Vector3 = pts.pop_front()
		_at = Vector3(p.x, _at.y, p.z)
	else:
		_at += d.normalized() * sp * dt
	var y := sole(_at, aim)
	_at.y = move_toward(_at.y, y, dt * (4.0 if y < _at.y + 0.3 else CLIMB * 2.0))
	if pts.is_empty() and _legs.is_empty() and absf(_at.y - y) > 0.05:
		pts.append(_at)  # дошёл, но ещё не встал на обе ноги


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
	b.sat = q.state == "sit"
	q.boarding = null
	if absf(a.x) > ship._wide * 0.45:
		b.sat = false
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
	var b: Variant = q.brain.get("boat") if q.brain else null
	var o := landing(q.global_position)
	if o != Vector3.INF:
		Leaver.send(q)
		send(q, o, null, null, Callable(), b if is_instance_valid(b) and b is Node3D else null)
	else:
		Raid.overboard(q, null)
		var p := q.global_position
		var l := G.water.level(p)
		if l > -900.0 and p.y > l - 0.5:
			# Через борт лодки в воду, а не стоя в воздухе там, где была банка.
			var side := (b as Node3D).global_basis.x if is_instance_valid(b) and b is Node3D else q.global_basis.x
			side = (side * Vector3(1, 0, 1)).normalized()
			var sea := p + side * 1.5
			walk(q, [p + side * 0.9 + Vector3(0, 0.2, 0), Vector3(sea.x, l - 0.6, sea.z)])


## Свободен, но ещё на палубе.
class Rest extends Brain:
	var ship: Vehicle
	var at := Vector3.ZERO
	var low := false  # уже в трюме
	var sat := false  # сидел на банке: там и ждёт, а не встаёт сквозь неё
	var _t := 1.0
	var _n := 0
	var _found := false  # место, где стоять, уже выбрал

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
		q.state = "sit" if sat else "idle"
		q.collision_layer = 0
		_t -= dt
		if _t > 0.0:
			return [Vector3.INF, 0.0]
		_t = 1.5
		_n += 1
		if Boarding.hidden(q.global_position) or low and not Brain.seen(q.global_position + Vector3(0, 1, 0)):
			done = true
			return [Vector3.INF, 0.0]
		if not sat and not _found and not ship.bare():
			_found = true
			var o := Boarding.roomy(ship, at)
			if o.distance_to(at) > 0.1:
				at = o  # застали у борта или у трюма, где шпангоуты: стоять отходит на свободное место
				Boarding.walk(q, [ship.global_transform * o], ship)
				return [Vector3.INF, 0.0]
		if low or ship.linear_velocity.length() > 0.5:
			return [Vector3.INF, 0.0]
		var g := Boarding.gate(G.folk.at(ship.global_position, 160.0), ship)
		if Boarding.off(q, ship, g, func() -> void:
			if is_instance_valid(q) and not q.dead:
				Leaver.send(q)):
			return [Vector3.INF, 0.0]
		if _n > 2 and not low:
			var way := Boarding.hold_way(ship, at)
			if not way.is_empty():
				low = true
				_found = false
				at = way[-1]
				Boarding.walk(q, way.map(func(p: Vector3) -> Vector3: return ship.global_transform * p), ship)
		return [Vector3.INF, 0.0]


## Ближнее к at место в осях судна, где ноги не в шпангоуте и не в обшивке, а под ними есть настил. Нет такого - само at.
static func roomy(s: Vehicle, at: Vector3) -> Vector3:
	var t := s.global_transform
	for dx: float in [0.0, 0.25, 0.5, 0.75, 1.0, 1.3, 1.6]:
		for dz: float in [0.0, 0.4, -0.4, 0.8, -0.8]:
			var p := Vector3(move_toward(at.x, 0.0, dx), at.y, at.z + dz)
			var clear := true
			for d: Vector3 in [Vector3.ZERO, Vector3(0.2, 0, 0), Vector3(-0.2, 0, 0), Vector3(0, 0, 0.2), Vector3(0, 0, -0.2)]:
				clear = clear and G.ray(t * (p + d + Vector3(0, 1.0, 0)), t * (p + d + Vector3(0, 0.12, 0)), G.LAYER_VEHICLE).is_empty()
			if not clear:
				continue
			var h := G.ray(t * (p + Vector3(0, 0.12, 0)), t * (p - Vector3(0, 0.35, 0)), G.LAYER_VEHICLE)
			if not h.is_empty():
				p.y = (t.affine_inverse() * (h.position as Vector3)).y + 0.01
				return p
	return at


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
