class_name Tender
extends Node3D
## Судовая шлюпка: двое на вёслах, третий правит. К развалинам везёт людей, назад то, что они сняли с брошенных домов.
## Грузовая лодка заказа (Ferry) ходит так же, но со своим делом у борта и у берега.

const ROW := 2.7
const HANG := 4.0

var host: Dockside
var t: Dictionary
var ship: Vehicle
var b: Dictionary
var slot := 0
var lot := 0  # место у лестницы
var done := false
var me := false  # игрок в шлюпке
var _ask := {}
var men: Array[Person] = []
var freight: Array = []
var left := 0  # сколько тюков в шлюпке
var _pile: Node3D = null
var _step := "lower"
var _t := 0.0
var _way: Array = []
var _lane: Array = []
var _oars: Array[Rowing] = []
var _seats: Array = []
var _wake := 0.0
var _hop := 0.0
var _legs := 0  # на каком отрезке пути, как близко подошли к его концу и сколько уже топчутся
var _near := 0.0
var _vain := 0.0
var _late := 0.0
var _launched := false  # уже стояла на своём первом месте
var _unseen := false  # спрятана вместе с судном, см. Vehicle.bare


func start() -> void:
	dress()
	_put(_side(1.0), ship.global_rotation.y, 1.0)
	for i in 3:
		man_up(G.folk.villages[t.from], i)
	chart(_side(0.0), _quay())


func dress() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var parts: Array = Rowing.base()
	var turn := Dockside.trim_boat()
	var m := Squad.boat_node()
	m.transform = Transform3D(Basis.IDENTITY, turn.origin)
	add_child(m)
	_oars = Rowing.hull(self, parts, turn)
	_seats = Rowing.seats(parts, turn)


## Гребцы с самого судна: выходят из его трюма.
func _from_ship() -> bool:
	return true


## Гребец сразу в лодке: выходят по одному за кадр.
func man_up(v: Dictionary, i: int) -> void:
	host._hire.append([self, func() -> void:
		if done:
			return
		var o := Oarsman.new()
		o.boat = self
		o.i = i
		var out := Boarding.hold_out(ship) if _from_ship() and is_instance_valid(ship) and not Boarding.hidden(global_position) else []
		# Шлюпка, что ещё висит у борта, - тоже шлюпка: под ней вода, а не настил, на котором ждут. Иначе гребца ставило рядом с банкой,
		# шлюпку спускали без него, и он оставался в воздухе.
		var sit := out.is_empty() and (Comings.aboard(global_position) or Seaway.depth(global_position) > 0.25)
		var q := Brain.spawn(v, 100 + (int(t.get("id", 0)) + slot * 3 + i) % 50, "fisher", global_position, o, sit or not out.is_empty())
		men.append(q)
		if sit or not out.is_empty():
			q.hover = 0.0  # опора у него есть: банка или палуба
		if sit:
			q.inbound = Vector3.INF
			q.global_position = seat(i)[0]  # сразу на банке, а не на дне под шлюпкой
			q.reset_physics_interpolation()
		if not out.is_empty():
			# Гребцы были внизу: поднялись через люк, перешли палубу и сели в шлюпку у борта.
			q.global_position = out[0]
			q.reset_physics_interpolation()
			Boarding.aboard_boat(q, ship, self, out.slice(1), seat(i)[0])
			if q.boarding:
				q.boarding.wait = i * 2.2])


func chart(from: Vector3, to: Vector3) -> void:
	var q := {"way": null}
	_ask = q
	_lane = []
	G.ask(q, "way", func() -> Array: return Harbor.fairway(from, to, 0.5))


## Есть ли ещё, кому и зачем ходить.
func alive() -> bool:
	return is_instance_valid(ship) and not ship.lost and not ship.sunk and t.leg in ["stay", "wait", "spoil"]


func what() -> String:
	return Lang.t("Идём на берег") if _step in ["take", "row"] else Lang.t("Везём на судно воду и еду")


## Место у борта, обращённого к берегу: k от 0 (вода) до 1 (палуба).
func _side(k: float) -> Vector3:
	return _beside(k, 1.0, slot * 7.0 - 3.0)


func _beside(k: float, face: float, along: float) -> Vector3:
	var to := (_quay() - ship.global_position) * Vector3(1, 0, 1)
	var right := (ship.global_basis.x * Vector3(1, 0, 1)).normalized()
	right *= (1.0 if right.dot(to) >= 0.0 else -1.0) * face
	var fw := (-ship.global_basis.z * Vector3(1, 0, 1)).normalized()
	var p := ship.global_position + right * (ship._wide * 0.5 + 1.5) + fw * along
	var l := G.world.water_level(p.x, p.z)
	p.y = (l if l > -900.0 else ship.global_position.y) - 0.12 + k * clampf(ship._len * 0.14, 1.0, 4.5)
	return p


## Место у лестницы набережной, а без порта - у берега.
func _quay() -> Vector3:
	var q := Dockside.beach(b)
	var yaw := float(q[1])
	var port := b.has("port") and not (b.port as Dictionary).is_empty()
	var p := G.vec(q[0]) + (Vector3(-sin(yaw), 0, -cos(yaw)) if port else Vector3(cos(yaw), 0, -sin(yaw))) * lot * (6.4 if port else 3.4)
	p.y = Dockside.mirror(p) - 0.12
	return p


static func glide(a: Vector3, b: Vector3, dt: float) -> Vector3:
	return a.move_toward(b, 6.0 * dt) if a.distance_to(b) > 1.5 and not Rim.leap(a, b) else b


func _quay_yaw() -> float:
	return float(Dockside.beach(b)[1])


## Дальше полутора метров за раз лодку не переставляют, когда это видно: догребает. С ней перескакивали и люди.
## lift - насколько поднята на талях: на воде 0, у палубы 1. На воде её качает вместе с волной: на ровном месте гребень накрывал лодку,
## и гребцы с тюками будто плыли сами.
func _put(p: Vector3, yaw: float, lift := 0.0) -> void:
	if _launched and is_inside_tree():
		p = Tender.glide(global_position, p, get_physics_process_delta_time())
	_launched = true
	var turn := Basis(Vector3.UP, yaw)
	var l := G.world.water_level(p.x, p.z)
	if l > -900.0 and lift < 0.35:
		var sea := absf(l) < 0.01
		p.y = lerpf(l - 0.12 + (G.water.wave(p.x, p.z) if sea else 0.0), p.y, smoothstep(0.0, 0.35, lift))
		p.y = maxf(p.y, G.world.top(p.x, p.z) + 0.02)  # между волнами на отмели садится на песок, а не уходит в него
		if sea and lift == 0.0:
			# Носом и бортом ложится на склон волны.
			var a := turn.x * 0.7
			var b_ := turn.z * 1.6
			var over := a * 2.0 + Vector3.UP * (G.water.wave(p.x + a.x, p.z + a.z) - G.water.wave(p.x - a.x, p.z - a.z))
			var aft := (b_ * 2.0 + Vector3.UP * (G.water.wave(p.x + b_.x, p.z + b_.z) - G.water.wave(p.x - b_.x, p.z - b_.z))).normalized()
			var up := aft.cross(over).normalized()
			turn = Basis(up.cross(aft), up, aft)
	global_transform = Transform3D(turn, p)


func seat(i: int) -> Array:
	if i == 2:
		var h := Rowing.helm(_seats)
		return [global_transform * ((h[0] as Vector3) - Vector3(0, 0.10, 0)), global_rotation.y + float(h[1]), false]
	var a: Array = _seats[i]
	return [global_transform * ((a[0] as Vector3) - Vector3(0, 0.10, 0)), global_rotation.y + PI, _step in ["row", "home"]]


## Что делает в лодке человек: [куда, скорость]. INF - место ему задано.
func hand(q: Person, i: int, _dt: float) -> Array:
	var s := seat(i)
	q.global_position = s[0]
	q._yaw = s[1]
	q.velocity = Vector3.ZERO
	q.collision_layer = G.LAYER_BODY if q.global_position.distance_to(G.player.global_position) < 10.0 and not me else 0
	q.state = "sit"
	q.brain.task = "row" if s[2] else ""
	return [Vector3.INF, 0.0]


## Груз виден между банками.
func stack(what_: Array, n: int) -> void:
	left = n
	freight = what_
	_show()


func _show() -> void:
	if _pile:
		_pile.queue_free()
		_pile = null
	if left <= 0 or freight.is_empty():
		return
	_pile = Node3D.new()
	add_child(_pile)
	Cargo.tied(_pile, freight, clampi(left, 1, 4), _lots())


func _lots() -> Array:
	return Cargo.MANNED


## Один тюк сняли или положили.
func shift(k: int) -> void:
	left = maxi(0, left + k)
	_show()
	G.snd.at("place_wood2", global_position, -6.0)


func _go(step: String, to: Vector3) -> void:
	_step = step
	_t = 0.0
	if _lane.is_empty() and _ask.get("way") != null:
		_lane = host.around(b, _ask.way)
	_way = _lane.duplicate()
	if step == "home":
		_way.reverse()
	if _way.size() > 1:
		_way.pop_front()
		_way[-1] = to
	else:
		_way = [to]


func _physics_process(dt: float) -> void:
	if done:
		return
	if not alive():
		done = true
		return
	if is_instance_valid(ship) and ship.bare() and G.flat(ship.global_position).distance_to(G.flat(global_position)) < ship._len * 0.5 + ship._wide + 4.0:
		visible = false  # судно ещё не показалось: и шлюпка у его борта с ним
		_unseen = true
		return
	if _unseen:
		_unseen = false
		visible = true
	_t += dt
	_hop -= dt
	for i in _oars.size():
		_oars[i].active = i == 0 and _step in ["row", "home"]
	work(dt)
	if me:
		var p := G.player
		var to := _berth()
		_me_at = _me_at.move_toward(to, dt * maxf(2.0, _me_at.distance_to(to)))
		p.global_position = global_transform * _me_at
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()


func work(dt: float) -> void:
	match _step:
		"lower":
			if _late < 40.0 and (_ask.has("way") and men.size() < 3 or men.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).boarding != null)):
				_late += dt
				_t = 0.0  # ждут, пока все сядут
			if hang(dt, false):
				_step = "take"
				_t = 0.0
		"take":
			_put(_side(0.0), ship.global_rotation.y)
			if _late < 40.0 and men.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).boarding != null):
				_late += dt
				_t = minf(_t, 8.0)  # кто-то ещё на борту: без него не отходят
			if _t > 9.0 and _ask.way != null:
				_go("row", _quay())
		"row":
			if _way.is_empty():
				_t = 0.0
				_land()
				_step = "camp"
				_disembark()
				return
			_move(_way[0], dt)
		"camp":
			_rest(dt)
			if t.over or left >= 5 and G.sky.hour() > 6.0 and G.sky.hour() < 19.5:
				if _muster():
					_go("home", _side(0.0))
		"home":
			if come(dt):
				_step = "give"
				_t = 0.0
				_climb()
		"give":
			_put(_side(0.0), lerp_angle(global_rotation.y, ship.global_rotation.y, 1.0 - exp(-dt * 2.0)))
			if _t > 5.0 and left > 0:
				stack([], 0)
				G.snd.at("place_wood2", global_position, -6.0)
			if _t > 8.0:
				_t = 0.0
				_step = "take" if t.leg == "spoil" and not t.over else "raise"
		"raise":
			if hang(dt, true):
				done = true


## Спустить с борта или поднять на борт. true - готово.
func hang(dt: float, up: bool) -> bool:
	if not is_instance_valid(ship):
		return true
	if up and _launched and _t < HANG * 0.5 and absf(angle_difference(global_rotation.y, ship.global_rotation.y)) > 0.05:
		# Подошла носом в другую сторону: сперва разворачивается на воде вдоль борта. Иначе с ней разом переносило и того, кто на корме.
		_t = 0.0
		_put(_side(0.0), rotate_toward(global_rotation.y, ship.global_rotation.y, dt * 0.9))
		return false
	var k := smoothstep(0.0, HANG, _t)
	_put(_side(k if up else 1.0 - k), ship.global_rotation.y, k if up else 1.0 - k)
	return _t > HANG


## Подойти к борту. true - уже там.
func come(dt: float) -> bool:
	if _way.is_empty() or global_position.distance_to(_side(0.0)) < 1.8:
		return true
	_way[-1] = _side(0.0)
	_move(_way[0], dt)
	return false


## Стоит у берега, покачивается.
func _rest(dt: float) -> void:
	var q := _quay()
	q.y += sin(Time.get_ticks_msec() * 0.0011 + slot) * 0.03
	_put(global_position + (q - global_position).limit_length(8.0) * (1.0 - exp(-dt * 0.5 if q.distance_to(global_position) > 4.0 else -dt * 1.5)), lerp_angle(global_rotation.y, _quay_yaw(), 1.0 - exp(-dt * 1.2)))


func _move(to: Vector3, dt: float) -> void:
	var d := (to - global_position) * Vector3(1, 0, 1)
	if d.length() < (0.8 if _way.size() < 2 else 2.4):
		_way.pop_front()
		return
	# У самой лестницы может стоять чужое судно: потолкались - и протискиваются вдоль его борта.
	if _way.size() != _legs or d.length() < _near - 0.3:
		_vain = maxf(0.0, _vain - dt * 0.3) if _way.size() == _legs else 0.0
		_legs = _way.size()
		_near = d.length()
	else:
		_vain += dt
	d = (_skirt(to) - global_position) * Vector3(1, 0, 1)
	var v := (d.normalized() + host.shun(global_position, ship) * clampf(2.0 - _vain * 0.25, 0.0, 1.0)).normalized() * ROW * (0.6 + 0.4 * absf(sin(_t * 1.25)))
	var p := global_position + v * dt
	var l := G.world.water_level(p.x, p.z)
	p.y = (l if l > -900.0 else p.y) - 0.12 + sin(_t * 1.7) * 0.02
	_put(p, lerp_angle(global_rotation.y, atan2(-v.x, -v.z), 1.0 - exp(-dt * 2.2)))
	_wake -= dt
	if _wake < 0.0:
		_wake = 1.45
		G.snd.any("splash", 3, p, -16.0)


## Своё судно на пути к дальнему борту огибают с носа или кормы, а не гребут сквозь него. Отдаёт, куда править сейчас.
func _skirt(to: Vector3) -> Vector3:
	return skirt(global_position, to, ship)


## То же и с чужими судами по дороге: первым огибают то, что ближе. Лодки не в счёт, с ними расходятся.
static func skirt(from: Vector3, to: Vector3, own: Variant) -> Vector3:
	var best := to
	var bd := INF
	for n: Node in G.game.vehicles.get_children():
		var s := n as Vehicle
		if s == null or s.lost or s.sunk or s._len < Vehicle.BOAT and not is_same(s, own):
			continue
		var d := s.global_position.distance_to(from)
		if d > s._len * 0.5 + 45.0 or d >= bd:
			continue
		var o := _past(s, from, to)
		if o != to:
			best = o
			bd = d
	return best


static func _past(ship: Vehicle, from: Vector3, to: Vector3) -> Vector3:
	var inv := ship.global_transform.affine_inverse()
	var a := inv * from
	var b_ := inv * to
	var hw := ship._wide * 0.5 + 1.0
	var hl := ship._len * 0.5 + 1.4
	var hit := false
	for i in 13:
		var o := a.lerp(b_, i / 12.0)
		hit = hit or absf(o.x) < hw - 0.5 and absf(o.z) < hl - 0.6
	if not hit or absf(a.x) < hw - 0.5 and absf(a.z) < hl - 0.6:
		return to  # свободно, или уже у самого борта: тогда прочь по прямой
	var end := signf(a.z + b_.z) if absf(a.z + b_.z) > 0.2 else 1.0
	var side := signf(b_.x) if absf(a.z) > hl - 0.7 else signf(a.x)
	var out := ship.global_transform * Vector3(side * (hw + 0.4), 0, end * (hl + 0.4))
	return Vector3(out.x, to.y, out.z)


## Вся шлюпка сходит к развалинам.
func _disembark() -> void:
	var o := Dockside.step_out(b, global_position)
	for i in men.size():
		if is_instance_valid(men[i]):
			host.land(men[i], t, b, self, o, i)
	freight = [["log", 1], ["stone", 1], ["water", 1]]


## Зовём своих к шлюпке. true - все сели.
func _muster() -> bool:
	if _hop < -40.0:
		_hop = 30.0
	var all := true
	for q in men:
		if is_instance_valid(q) and q.brain is Dockside.Wrecker:
			var w := q.brain as Dockside.Wrecker
			w.back = true
			if w.ready or _hop < 0.0:
				w.home(q)
			else:
				all = false
	return all


func board() -> void:
	var p := G.player
	if p.vehicle or p.mount or p.dead:
		return
	me = true
	_me_at = global_transform.affine_inverse() * p.global_position
	p.carried()


## Место игрока-пассажира: напротив того, кто правит, на той же банке.
func _berth() -> Vector3:
	var h: Vector3 = Rowing.helm(_seats)[0]
	return Vector3(0.36, h.y - 0.10, h.z)


var _me_at := Vector3.ZERO  # где в шлюпке игрок: садится, а не прыгает на место


func _free_me(at: Vector3, on: Vehicle = null) -> void:
	me = false
	Boarding.me(at, on, on)


func _land() -> void:
	if me:
		_free_me(Dockside.step_out(b, global_position) + Vector3(0, 0.4, 0))


func _climb() -> void:
	if me:
		_free_me(ship.global_transform * (Mate.on_deck(ship, Vector3(0.6, 0, ship._len * 0.1)) + Vector3(0, 0.25, 0)), ship)


func drop() -> void:
	if me:
		_free_me(global_position + Vector3(0, 0.8, 0))
	for q in men:
		if is_instance_valid(q):
			Boarding.retire(q, ship)
	Rafting.let_go(self)  # сперва из неё выходят


## Гребец или старший шлюпки.
class Oarsman extends Brain:
	var boat: Tender
	var i := 0

	func label(q: Person) -> String:
		return "%s, %s\n%s" % [q.pname, Lang.t("гребец") if i < 2 else Lang.t("старший шлюпки"), boat.what() if is_instance_valid(boat) else ""]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func drive(q: Person, dt: float) -> Array:
		if not is_instance_valid(boat):
			Boarding.quit_boat(q)
			return [Vector3.ZERO, 0.0]
		return boat.hand(q, i, dt)
