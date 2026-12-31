class_name Settlers
extends Tender
## Новосёлы с судна на рейде: шлюпка за несколько ходок свозит их на берег. Люди выходят из трюма, садятся на банки, сходят на песок и
## дальше идут жить в деревню. Кого ещё не свезли, тот числится за рейсом (t.settlers), и судно без него не уходит.

const ABOARD := 4  # столько пассажиров за ходку: ещё трое своих на вёслах и у руля

var riders: Array = []  # [человек, запись о нём]
var _called := 0
var _landed := 0


func what() -> String:
	return Lang.t("Идём на берег") if _step in ["take", "row", "camp"] else Lang.t("Возвращаемся на судно")


func seat(i: int) -> Array:
	if i < 3:
		return super.seat(i)
	# Двое на второй банке, лицом к корме, как гребцы; один на решётке в носу, один на дне за тем, кто правит.
	var k := i - 3
	var y := float((_seats[0][0] as Vector3).y) - 0.10
	if k < 2:
		var p: Vector3 = _seats[2 + k][0] if _seats.size() > 3 else Vector3(-0.38 if k == 0 else 0.38, y + 0.10, float((_seats[0][0] as Vector3).z) + 0.95)
		return [global_transform * (p - Vector3(0, 0.10, 0)), global_rotation.y + PI, false]
	if k == 2:
		return [global_transform * Vector3(0, y, float((_seats[0][0] as Vector3).z) - 1.05), global_rotation.y + PI, false]
	return [global_transform * Vector3(0, y - 0.30, float((Rowing.helm(_seats)[0] as Vector3).z) + 1.05), global_rotation.y, false]


func _left() -> Array:
	return t.get("settlers", [])


## Следующий сходит в шлюпку: поднялся из трюма, перешёл палубу и спустился вдоль борта.
func _call(m: Dictionary, k: int) -> void:
	host._hire.append([self, func() -> void:
		if done:
			return
		var o := Passenger.new()
		o.boat = self
		o.i = 3 + k
		var q := person(m, ship, seat(3 + k)[0], o, self)
		riders.append([q, m])])


## Новосёл на глазах: встал со своего места на палубе, а плыл в трюме - вышел через люк. to - куда ему идти, on - на чём это место.
static func person(m: Dictionary, s: Vehicle, to: Vector3, b: Brain, on: Node3D) -> Person:
	var sat := _rider(m)
	if sat:
		sat._get_up()
		sat.brain = b
		Boarding.walk(sat, Boarding.road(sat.global_position, to, s), on)
		return sat
	var out := Boarding.hold_out(s)
	if out.is_empty():
		out = [s.global_transform * Mate.on_deck(s, Vector3(0, 0, s._len * 0.1))]
	var q := Brain.spawn(_home(m, s), int(m.get("index", 0)), "farmer", out[0], b, true)
	q.global_position = out[0]
	q.reset_physics_interpolation()
	Boarding.walk(q, out.slice(1) + Boarding.road(out[-1], to, s), on)
	return q


func work(dt: float) -> void:
	match _step:
		"lower":
			if _late < 25.0 and (_ask.has("way") and men.size() < 3 or _climbing(men)):
				_late += dt
				_t = 0.0  # ждут, пока сядут гребцы
			if hang(dt, false):
				_step = "take"
				_t = 0.0
		"take":
			_put(_side(0.0), ship.global_rotation.y)
			if _called == 0:
				for m: Dictionary in _left().slice(0, ABOARD):
					_call(m, _called)
					_called += 1
				_t = 0.0
			if _ask.way != null and (riders.size() >= _called and not _climbing(riders.map(func(r: Array) -> Variant: return r[0])) or _t > 45.0):
				_go("row", _quay())
		"row":
			if _way.is_empty():
				_t = 0.0
				_landed = 0
				_land()
				_step = "camp"
			else:
				_move(_way[0], dt)
		"camp":
			_rest(dt)
			# Сходят по одному, через нос на песок.
			if _landed < riders.size() and _t > 1.2 * (_landed + 1):
				var q: Variant = riders[_landed][0]
				if is_instance_valid(q) and not (q as Person).dead:
					((q as Person).brain as Passenger).ashore = true
					Boarding.send(q, Boarding.beside(Dockside.step_out(b, global_position), _landed) + Vector3(0, 0.1, 0), null, null, Callable(), self)
				_landed += 1
			elif _landed >= riders.size() and _t > 1.2 * _landed + 1.0 and (not _climbing(riders.map(func(r: Array) -> Variant: return r[0])) or _t > 40.0):
				settle(b, t, riders)
				riders = []
				_called = 0
				_go("home", _side(0.0))
		"home":
			if come(dt):
				_t = 0.0
				_climb()
				_step = "raise" if _left().is_empty() else "take"
		"raise":
			if hang(dt, true):
				done = true


func drop() -> void:
	for r: Array in riders:
		if is_instance_valid(r[0]) and not (r[0] as Person).dead:
			Boarding.quit_boat(r[0])
	riders = []
	super.drop()


# --- в пути


static var aboard := {}  # рейс -> [человек, запись]: кто плывёт на палубе, на виду. Пусто - они в трюме


## Трюма нет - весь путь сидят на палубе. Ближе, чем рисуют людей, они живые, дальше - фигурки на тех же местах и в той же одежде.
static func ride(t: Dictionary, s: Vehicle, near: bool) -> void:
	if not t.has("settlers"):
		_clear(t)
		_far_off(t, s, false)
		return
	if not near:
		_clear(t)
	elif not aboard.has(t.id):
		var list := []
		aboard[t.id] = list
		if _open(s):
			for m: Dictionary in _seated(t):
				var b := Rider.new()
				b.ship = s
				b.at = _place(s, m)
				b.face = _face(m)
				var q := Brain.spawn(_home(m, s), int(m.get("index", 0)), "farmer", s.global_transform * b.at, b, true)
				q.global_position = s.global_transform * b.at
				q.reset_physics_interpolation()
				list.append([q, m])
	_far_off(t, s, not near)


static func _clear(t: Dictionary) -> void:
	for r: Array in aboard.get(t.id, []):
		if is_instance_valid(r[0]) and (r[0] as Person).brain is Rider:
			(r[0] as Person).brain.done = true
	aboard.erase(t.id)


## Судно без трюма: пассажиры на виду.
static func _open(s: Vehicle) -> bool:
	return Boarding.hold_out(s).is_empty()


## Кто ещё на судне. Место занимают на весь путь: сошли одни - остальные не пересаживаются.
static func _seated(t: Dictionary) -> Array:
	var men: Array = t.settlers
	for i in men.size():
		if not (men[i] as Dictionary).has("seat"):
			men[i].seat = [i, men.size()]
	return men


## По бортам, лицом друг к другу, между постами команды.
static func _place(s: Vehicle, m: Dictionary) -> Vector3:
	var i := int(m.seat[0])
	return Mate.beside(s, Mate.on_deck(s, Vector3((1.0 if i % 2 else -1.0) * s._wide * 0.26, 0, lerpf(-0.22, 0.26, (i / 2 + 0.5) / ceilf(float(m.seat[1]) / 2.0)) * s._len)))


static func _face(m: Dictionary) -> float:
	return PI * 0.5 if int(m.seat[0]) % 2 else -PI * 0.5


## Фигурки пассажиров на палубе. Лепят один раз и заново, только когда кто-то сошёл.
static func _far_off(t: Dictionary, s: Vehicle, shown_: bool) -> void:
	var n := s.get_node_or_null("riders") as MeshInstance3D
	var count: int = (t.get("settlers", []) as Array).size()
	if n and (count == 0 or int(n.get_meta("n")) != count):
		n.name = "gone"
		n.queue_free()
		n = null
	if n == null and shown_ and count > 0 and s.get_meta("open_deck", -1) != 0:
		if not _open(s):
			s.set_meta("open_deck", 0)
			return
		var u := Shaped.Soup.new()
		for m: Dictionary in _seated(t):
			Skiff.figure(u, _place(s, m), _face(m), false, int(m.seat[0]), Dress.look(_home(m, s), int(m.get("index", 0)), "farmer"))
		n = MeshInstance3D.new()
		n.name = "riders"
		n.mesh = Shaped.to_mesh(u)
		n.material_override = G.mat("solid")
		n.set_meta("n", count)
		Shade.cast(n, false)
		s.add_child(n)
	if n:
		n.visible = shown_


static func _home(m: Dictionary, s: Vehicle) -> Dictionary:
	return G.folk.villages.get(str(m.get("village", s.folk)), G.folk.villages.get(s.folk, {}))


## Тот, кто всю дорогу сидел на палубе.
static func _rider(m: Dictionary) -> Person:
	for list: Array in aboard.values():
		for r: Array in list:
			if is_same(r[1], m) and is_instance_valid(r[0]) and not (r[0] as Person).dead:
				list.erase(r)
				return r[0]
	return null


## Сидит на палубе, пока не позовут в шлюпку.
class Rider extends Brain:
	var ship: Vehicle
	var at := Vector3.ZERO
	var face := 0.0

	func label(q: Person) -> String:
		return q.pname

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func drive(q: Person, _dt: float) -> Array:
		if not is_instance_valid(ship) or ship.lost or ship.sunk:
			Boarding.quit_boat(q)
			return [Vector3.ZERO, 0.0]
		q.global_position = ship.global_transform * at
		q.velocity = Vector3.ZERO
		q._yaw = ship.global_rotation.y + face
		q.collision_layer = G.LAYER_BODY if q.global_position.distance_to(G.player.global_position) < 14.0 else 0
		q.state = "sit"
		return [Vector3.INF, 0.0]


static func _climbing(list: Array) -> bool:
	return list.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).boarding != null)


## Сошли: теперь они здешние, те же самые люди. seen - на глазах: кто погиб или пропал по дороге, того здесь не будет.
static func settle(v: Dictionary, t: Dictionary, who: Array, seen := true) -> void:
	var lost := who.filter(func(r: Array) -> bool: return seen and (not is_instance_valid(r[0]) or (r[0] as Person).dead)).map(func(r: Array) -> Dictionary: return r[1])
	who = who.filter(func(r: Array) -> bool: return not lost.any(func(o: Dictionary) -> bool: return is_same(o, r[1])))
	var gone := who.map(func(r: Array) -> Dictionary: return r[1])
	t.settlers = (t.get("settlers", []) as Array).filter(func(m: Dictionary) -> bool: return not (gone + lost).any(func(o: Dictionary) -> bool: return is_same(o, m)))
	if not gone.is_empty():
		Exodus.join(v, gone, "free", who.map(func(r: Array) -> Person: return r[0]) if seen else [])
	if (t.settlers as Array).is_empty():
		t.erase("settlers")


## Пассажир: в шлюпке сидит, на берегу стоит и ждёт остальных.
class Passenger extends Tender.Oarsman:
	var ashore := false

	func label(q: Person) -> String:
		return q.pname

	func drive(q: Person, dt: float) -> Array:
		if ashore:
			q.state = "idle"
			q.collision_layer = G.LAYER_BODY
			return [Vector3.ZERO, 0.0]
		return super.drive(q, dt)
