class_name Lighter
extends Node3D
## Судовая шлюпка с командой: её спускают с борта на талях, гребут к берегу и оставляют на песке. Обратно - люди садятся,
## гребут к судну, шлюпку поднимают на борт.

const SEATS := 6
const ROW := 2.7  # м/с на вёслах
const HANG := 3.2  # сколько спускают или поднимают, с

var s: Squad
var men: Array = []  # записи людей из команды
var me := false  # игрок тоже в шлюпке
var back := false
var land := Vector3.ZERO  # куда сходят люди
var errand: Dictionary = {}  # груз на другое судно: {to, id, n, fetch}
var slot := 0  # которая по счёту: чтобы не стояли друг на друге
var _t := 0.0
var _step := "lower"
var _way: Array = []
var _own: Vehicle = null  # настоящая шлюпка с палубы, пока ею пользуются, на палубе её нет
var _wake := 0.0


static func launch(q: Squad, who: Array, at: Vector3, k: int, own: Vehicle) -> Lighter:
	var b := Lighter.new()
	b.s = q
	b.men = who
	b.land = at
	b.slot = k
	b._own = own
	var m := MeshInstance3D.new()
	m.mesh = Squad.boat_mesh()
	m.material_override = G.mat("solid")
	Shade.cast(m, true)
	b.add_child(m)
	G.folk.add_child(b)
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if own:
		own.visible = false
	return b


## У борта судна со стороны берега: k от 0 (у воды) до 1 (вровень с палубой).
func _side(k: float) -> Vector3:
	return _beside(s.vessel, land, k)


func _beside(v: Vehicle, from: Vector3, k: float) -> Vector3:
	var d := (from - v.global_position) * Vector3(1, 0, 1)
	var right := v.global_basis.x * Vector3(1, 0, 1)
	right = right.normalized() * (1.0 if right.dot(d) >= 0.0 else -1.0)
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var p := v.global_position + right * (v._wide * 0.5 + 1.5) + fw * ((slot - 0.5) * 6.0)
	var l := G.water.level(p)
	p.y = (l if l > -900.0 else v.global_position.y) - 0.12 + k * clampf(v._len * 0.14, 1.0, 4.5)
	return p


func _shore() -> Vector3:
	var w := Squad.bank_of(land, 40.0)
	if w == Vector3.INF:
		w = land
	var d := ((land - s.vessel.global_position) * Vector3(1, 0, 1)).normalized()
	return w + d.cross(Vector3.UP) * (slot * 3.2 - 1.6)


func recall() -> void:
	back = true
	_step = "board"
	_t = 0.0
	for m: Dictionary in men:
		var q := s.person(m)
		if q:
			s._free(q)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(s.vessel) or s.vessel.lost or s.vessel.sunk:
		_drop()
		return
	_t += dt
	var mate: Vehicle = null
	if not errand.is_empty():
		mate = (errand.to as Squad).vessel
		if mate == null or not is_instance_valid(mate):
			errand.to = s
			mate = s.vessel
		land = mate.global_position
	match _step:
		"wait":
			_put(_side(1.0), s.vessel.global_rotation.y)
			if s.vessel.linear_velocity.length() < 0.9 or _t > 25.0:
				_step = "lower"
				_t = 0.0
		"swap":
			_put(_beside(mate, s.vessel.global_position, 0.0), mate.global_rotation.y)
			if _t > 3.5:
				if errand.fetch:
					errand.n = int(errand.n) - Hold.take_many(mate, errand.id, int(errand.n))
				else:
					_unload(errand.to)
				_go("home", _side(0.0))
		"lower":
			var k := 1.0 - smoothstep(0.0, HANG, _t)
			_put(_side(k), s.vessel.global_rotation.y)
			if _t > HANG:
				_go("row", _shore() if mate == null else _beside(mate, s.vessel.global_position, 0.0))
				G.snd.any("splash", 3, global_position, -4.0)
		"row":
			if mate:
				if _way.is_empty() or global_position.distance_to(_beside(mate, s.vessel.global_position, 0.0)) < 1.8:
					_step = "swap"
					_t = 0.0
					G.snd.at("place_wood2", global_position, -6.0)
					return
				_way[-1] = _beside(mate, s.vessel.global_position, 0.0)
			if _way.is_empty():
				_step = "land"
				_t = 0.0
				_out()
				return
			_move(_way[0], dt)
		"land":
			pass  # лежит на песке и ждёт
		"board":
			# Ждём, пока все подойдут к шлюпке.
			var here := 0
			for m: Dictionary in men:
				var q := s.person(m)
				if q == null or _t > 14.0 or q.global_position.distance_to(global_position) < 3.6:
					here += 1
			if here == men.size():
				if me and G.player.global_position.distance_to(global_position) < 25.0:
					_take_me()
				else:
					me = false
				_go("home", _side(0.0))
		"home":
			if _way.is_empty() or global_position.distance_to(_side(0.0)) < 1.6:
				_step = "raise"
				_t = 0.0
				return
			_way[-1] = _side(0.0)
			_move(_way[0], dt)
		"raise":
			_put(_side(smoothstep(0.0, HANG, _t)), s.vessel.global_rotation.y)
			if _t > HANG:
				_aboard()
				return
	if me and _step != "land" and _step != "board":
		var p := G.player
		p.global_position = global_transform * Vector3(0, 0.35, 1.5)
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()


func _go(step: String, to: Vector3) -> void:
	_step = step
	_t = 0.0
	# По воде в обход мыса, а если рядом - напрямик.
	_way = Seaway.path(global_position, to, 0.5) if global_position.distance_to(to) > 14.0 else []
	if _way.is_empty() or (_way[-1] as Vector3).distance_to(to) > 1.0:
		_way.append(to)


func _move(to: Vector3, dt: float) -> void:
	var d := (to - global_position) * Vector3(1, 0, 1)
	if d.length() < (1.0 if _way.size() < 2 else 2.4):
		_way.pop_front()
		return
	var v := d.normalized() * ROW * (0.6 + 0.4 * absf(sin(_t * 2.2)))
	var p := global_position + v * dt
	var l := G.water.level(p)
	p.y = (l if l > -900.0 else G.world.top(p.x, p.z) + 0.25) - 0.12
	_put(p, lerp_angle(global_rotation.y, atan2(-v.x, -v.z), 1.0 - exp(-dt * 2.2)))
	_wake -= dt
	if _wake < 0.0:
		_wake = 1.45
		G.snd.any("splash", 3, p, -16.0)


func _put(p: Vector3, yaw: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw), p)


## Место в шлюпке; пусто - человек ходит сам.
func seat(m: Dictionary) -> Array:
	if _step in ["land", "board"]:
		return []
	var i := men.find(m)
	if i < 0:
		return []
	var o: Vector3 = [Vector3(-0.30, 0.42, 0.35), Vector3(0.30, 0.42, 0.35), Vector3(-0.28, 0.42, -0.45), Vector3(0.28, 0.42, -0.45), Vector3(0, 0.46, -1.35), Vector3(0, 0.46, 1.0)][i % SEATS]
	return [global_transform * o, global_rotation.y + (PI if i < 4 and _step in ["row", "home"] else 0.0), i < 4 and _step in ["row", "home"]]


func _out() -> void:
	var d := ((land - global_position) * Vector3(1, 0, 1)).normalized()
	for i in men.size():
		var q := s.person(men[i])
		if q == null:
			continue
		var p := land + d.cross(Vector3.UP) * ((i % 3 - 1) * 1.3 + slot * 3.0) + d * (i / 3) * 1.3
		p.y = G.world.top(p.x, p.z) + 0.1
		q.global_position = p
		q.collision_layer = G.LAYER_BODY
		q.state = "idle"
	if me:
		var p := land + d.cross(Vector3.UP) * -2.4
		_free_me(Vector3(p.x, G.world.top(p.x, p.z) + 0.2, p.z))
	G.snd.at("thud", global_position, -8.0)


## Груз из шлюпки в трюм.
func _unload(to: Squad) -> void:
	var left := Hold.put(to.vessel, errand.id, int(errand.n))
	for i in 4:
		if left <= 0 or not Hold.more(to.vessel):
			break
		left = Hold.put(to.vessel, errand.id, left)
	if left > 0:
		to.add(errand.id, left)
	G.say("«%s»: приняли груз, %s, %d" % [G.folk.fleet.title(to), Items.title(errand.id).to_lower(), int(errand.n)], "ok")
	errand.n = 0


func _aboard() -> void:
	if not errand.is_empty() and int(errand.n) > 0:
		_unload(s)
	for m: Dictionary in men:
		var q := s.person(m)
		if q and q.brain is Mate:
			var b := q.brain as Mate
			b.shore = false
			b.post = {}
			b.ship = s.vessel
	if me:
		_free_me(s.vessel.global_transform * (Mate.on_deck(s.vessel, Vector3(0.6, 0, s.vessel._len * 0.1)) + Vector3(0, 0.25, 0)))
	_drop()


func _take_me() -> void:
	var p := G.player
	if p.vehicle or p.mount or p.dead:
		me = false
		return
	me = true
	p.set_physics_process(false)


func _free_me(at: Vector3) -> void:
	me = false
	G.player.global_position = at
	G.player.velocity = Vector3.ZERO
	G.player.reset_physics_interpolation()
	G.player.set_physics_process(true)


func _drop() -> void:
	if me:
		_free_me(global_position + Vector3(0, 0.8, 0))
	if is_instance_valid(_own):
		_own.visible = true
	s.boats.erase(self)
	queue_free()
