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
	var y := float((_seats[0][0] as Vector3).y) - 0.10
	var k := i - 3
	return [global_transform * Vector3(-0.36 if k % 2 == 0 else 0.36, y, -1.5 if k < 2 else 1.0), global_rotation.y + (PI if k < 2 else 0.0), false]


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


## Новосёл на глазах: из люка, если на судне есть трюм. to - куда ему идти, on - на чём это место.
static func person(m: Dictionary, s: Vehicle, to: Vector3, b: Brain, on: Node3D) -> Person:
	var home: Dictionary = G.folk.villages.get(str(m.get("village", s.folk)), G.folk.villages.get(s.folk, {}))
	var out := Boarding.hold_out(s)
	if out.is_empty():
		out = [s.global_transform * Mate.on_deck(s, Vector3(0, 0, s._len * 0.1))]  # трюма нет: плыл на палубе
	var q := Brain.spawn(home, int(m.get("index", 0)), "farmer", out[0], b, true)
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
					Boarding.send(q, Boarding.beside(Dockside.bank(b, global_position), _landed) + Vector3(0, 0.1, 0))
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


static func _climbing(list: Array) -> bool:
	return list.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).boarding != null)


## Сошли: теперь они здешние, те же самые люди.
static func settle(v: Dictionary, t: Dictionary, who: Array) -> void:
	who = who.filter(func(r: Array) -> bool: return is_instance_valid(r[0]) and not (r[0] as Person).dead)
	var gone := who.map(func(r: Array) -> Dictionary: return r[1])
	t.settlers = (t.get("settlers", []) as Array).filter(func(m: Dictionary) -> bool: return not gone.any(func(o: Dictionary) -> bool: return is_same(o, m)))
	if not gone.is_empty():
		Exodus.join(v, gone, "free", who.map(func(r: Array) -> Person: return r[0]))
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
