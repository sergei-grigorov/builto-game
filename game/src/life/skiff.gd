class_name Skiff
extends Node3D
## Лодка жителей у берега: двое выходят на ней с утра, гребут или ставят парус, ловят сетью рыбу и везут её на склад. Груз на рейд
## возят другие лодки, см. Freight. К ночи возвращаются и идут домой. Вблизи в лодке настоящие жители, издали - фигурки.

const PACE := 1.9
const SAIL := 2.5
const NEAR := 105.0  # ближе - живые люди
const AWAY := 125.0
const CATCH := 2.5  # порций рыбы за выход

var host: Dockside
var v: Dictionary
var spot: Array = []  # [место у берега, поворот]
var _aside := Vector3.ZERO  # на сколько отошла от него: место занял корпус судна
var _lie := false  # ночует не у себя, а там, где вышли люди
var _vain := 0.0  # с: гребут, а ближе не становится
var _near := 0.0
var _legs := 0
var _look := 0  # когда снова искать, где выйти, мс
var no := 0
var done := false
var crewed := 0  # 0 - пустая, 1 - люди идут к ней, 2 - на борту
var men: Array[Person] = []
var step := "wait"
var sail := false
var _t := 0.0
var _way: Array = []
var _back: Array = []
var _ask := {}
var _oars: Array[Rowing] = []
var _seats: Array[Vector3] = []
var _doll: MeshInstance3D
var _canvas: MeshInstance3D
var _net: MeshInstance3D
var _pile: Node3D = null
var _load := ""
var _goal := Vector3.INF
var _wake := 0.0
var _v := 0.0


## Слепить всё, из чего состоят лодки жителей, загодя в рабочем потоке: в главном это рывок на треть секунды.
static func warm() -> void:
	Dockside.trim_boat()
	Squad.boat_mesh()
	Squad.boat_far()
	_figures(_benches())
	_floats()
	_mast()


static func _benches() -> Array[Vector3]:
	var s: Array = Rowing.seats(Rowing.base(), Dockside.trim_boat())
	var a: Vector3 = ((s[0][0] as Vector3) + (s[1][0] as Vector3)) * 0.5
	return [a - Vector3(0, 0.10, 0), (Rowing.helm(s)[0] as Vector3) - Vector3(0, 0.10, 0)]  # второй - на кормовой банке, боком к борту


func start() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var parts: Array = Rowing.base()
	var turn := Dockside.trim_boat()
	var m := Squad.boat_node()
	m.position = turn.origin
	add_child(m)
	_oars = Rowing.hull(self, parts, turn)
	for i in _oars.size():
		_oars[i].visible = i == 0 and not sail
	_seats = _benches()
	_doll = _show(_figures(_seats))
	_net = _show(_floats())
	if sail:
		_canvas = _show(_mast())
	_put(place(), float(spot[1]))


func _show(m: ArrayMesh) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = m
	o.material_override = G.mat("solid")
	o.visible = false
	Shade.cast(o, true)
	add_child(o)
	return o


## Простые фигурки людей для дальнего плана: туловище, голова, руки. l - как одет этот самый человек, см. Dress.look; пусто - кто-нибудь.
static func figure(s: Shaped.Soup, at: Vector3, yaw: float, stand: bool, i: int, l := {}) -> void:
	var shirt: Color = l.get("shirt", Color(["8e4a35", "4f6f86", "7c7446", "b08a55", "5f7a52", "80566e"][i % 6]))
	var legs: Color = l.get("pants", Color("4a3b33"))
	var b := Basis(Vector3.UP, yaw)
	var h := 0.82 if stand else 0.10
	if stand:
		for x: float in [-0.10, 0.10]:
			Props.bar(s, at + b * Vector3(x, 0, 0), at + b * Vector3(x, h, 0), 0.075, 0.085, legs, 15.0)
	else:
		Props.bar(s, at + b * Vector3(0, 0.12, 0.05), at + b * Vector3(0, 0.12, -0.42), 0.18, 0.085, legs, 15.0)
	Props.bar(s, at + b * Vector3(0, h, 0), at + b * Vector3(0, h + 0.56, 0), 0.20, 0.12, shirt, 15.0)
	Props.bar(s, at + b * Vector3(-0.27, h + 0.50, 0), at + b * Vector3(-0.27, h + 0.12, -0.22), 0.06, 0.065, shirt, 15.0)
	Props.bar(s, at + b * Vector3(0.27, h + 0.50, 0), at + b * Vector3(0.27, h + 0.12, -0.22), 0.06, 0.065, shirt, 15.0)
	Props.bar(s, at + b * Vector3(0, h + 0.60, 0), at + b * Vector3(0, h + 0.92, 0), 0.15, 0.15, l.get("skin", Color("e8b48c")), 15.0)
	Props.bar(s, at + b * Vector3(0, h + 0.86, 0.02), at + b * Vector3(0, h + 1.0, 0.02), 0.17, 0.17, l.get("hair", Color(["5a3d2a", "2f2622", "a8743c"][i % 3])), 15.0)
	if str(l.get("hn", "")) != "":
		Props.bar(s, at + b * Vector3(0, h + 0.96, 0.02), at + b * Vector3(0, h + (1.0 if l.hn in ["straw", "tar"] else 1.08), 0.02), 0.26 if l.hn in ["straw", "tar"] else 0.18, 0.26 if l.hn in ["straw", "tar"] else 0.18, l.hat, 15.0)


static func _figures(seats: Array[Vector3]) -> ArrayMesh:
	return G.once("boat/dolls", Baked.mesh.bind("boat/dolls", _mold_figures.bind(seats)))


static func _mold_figures(seats: Array[Vector3]) -> ArrayMesh:
	var s := Shaped.Soup.new()
	figure(s, seats[0], PI, false, 1)
	figure(s, seats[1], -PI * 0.5, false, 3)
	return Shaped.to_mesh(s)


static func _mast() -> ArrayMesh:
	return G.once("boat/mast", Baked.mesh.bind("boat/mast", _mold_mast))


static func _mold_mast() -> ArrayMesh:
	var s := Shaped.Soup.new()
	Props.bar(s, Vector3(0, 0.05, -0.75), Vector3(0, 3.5, -0.75), 0.05, 0.05, Shaped.SAPWOOD, 12.0)
	Props.bar(s, Vector3(0.05, 0.95, -1.25), Vector3(0.05, 3.7, 1.15), 0.03, 0.03, Shaped.SAPWOOD, 12.0)
	var a := Vector3(0.07, 0.98, -1.22)
	var b := Vector3(0.07, 3.62, 1.08)
	var c := Vector3(0.42, 0.72, 1.30)
	var m := Vector3(0.50, 1.55, 0.45)  # ткань надута ветром
	for k: float in [1.0, -1.0]:
		for q: Array in [[a, b, m], [b, c, m], [c, a, m]]:
			var n: Vector3 = ((q[1] - q[0]) as Vector3).cross(q[2] - q[0]).normalized()
			s.tri(q[0], q[1], q[2], n * (k if n.x > 0.0 else -k), Color("efe2c4"), 15.0, Vector3(-k * 3.0, 1.6, 0))
	Props.bar(s, c, Vector3(0.1, 0.45, 2.3), 0.012, 0.012, Color("a98a5c"), 15.0)
	return Shaped.to_mesh(s)


## Поплавки сети полукругом от борта.
static func _floats() -> ArrayMesh:
	return G.once("boat/floats", Baked.mesh.bind("boat/floats", _mold_floats))


static func _mold_floats() -> ArrayMesh:
	var s := Shaped.Soup.new()
	var last := Vector3(0.7, 0.35, 0.6)
	for i in 11:
		var a := PI * (i / 10.0)
		var p := Vector3(1.0 + sin(a) * 4.6, 0.10, 0.6 - cos(a) * 3.2) + Vector3(0, 0.08, 0)
		Props.bar(s, last, p, 0.012, 0.012, Color("8d7a55"), 15.0)
		Props.bar(s, p - Vector3(0.11, 0, 0), p + Vector3(0.11, 0, 0), 0.08, 0.08, Color("d9573a") if i % 2 else Color("f0e4c8"), 15.0)
		last = p
	return Shaped.to_mesh(s)


func place() -> Vector3:
	var p: Vector3 = (spot[0] as Vector3) + _aside
	var l := G.world.water_level(p.x, p.z)
	return Vector3(p.x, (l if l > -900.0 else p.y) - 0.12, p.z)


func _put(p: Vector3, yaw: float) -> void:
	var l := G.water.level(p)
	if l > -900.0:
		p.y = l - 0.12
	var tm := Time.get_ticks_msec() * 0.001 + no * 1.7
	global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, sin(tm * 0.9) * 0.025), p)


func seat(i: int) -> Array:
	var yaw := global_rotation.y
	if step == "work":
		return [global_transform * Vector3(0.12, 0.24, 0.6 if i == 0 else 1.7), yaw - PI * 0.5, "work", "haul"]
	if step == "unload" and i == 1:
		return [global_transform * Vector3(0, 0.24, 0.9), yaw, "work", "lift"]
	var rows := i == 0 and not sail and step in ["out", "back"]
	var at := _seats[i] - Vector3(0.34 if sail and i == 0 else 0.0, 0, 0)  # под парусом посередине стоит мачта
	return [global_transform * at, yaw + (PI if i == 0 else -PI * 0.5), "sit", "row" if rows else ""]


static func _day() -> bool:
	return G.sky.hour() > 5.6 and G.sky.hour() < 19.6


# --- ход дела


## Раз в секунду из Dockside: люди, дела, путь.
func think() -> void:
	var d := global_position.distance_to(G.player.global_position)
	if d < NEAR + 40.0:
		_give_way()
	if crewed == 2:
		if d < NEAR and men.size() < 2 and host.may_hire():
			_seat_man()
		elif d > AWAY and not men.is_empty():
			_men_off()
		_doll.visible = men.size() < 2
	match step:
		"wait":
			if crewed == 0 and _day() and G.sky.wind < 0.8:
				if d > NEAR:
					crewed = 2
				elif men.is_empty() and host.may_hire():
					_call_men()
			elif crewed == 1:
				men.assign(men.filter(func(q: Variant) -> bool: return is_instance_valid(q)))
				if men.size() < 2:
					if host.may_hire():
						_call_men()
				elif men.all(func(q: Person) -> bool: return q.brain is Boatman and (q.brain as Boatman).in_boat and q.boarding == null):  # сели, а не только ступили в воду
					crewed = 2
					_t = 3.0
			elif crewed == 2 and not _day():
				_go_home(d)
			elif crewed == 2 and _t <= 0.0:
				_plan()
		"ask":
			if _ask.get("way") != null:
				_set_off()


## На её место встало судно: лодка держится у его борта, а ушло - возвращается к себе.
func _give_way() -> void:
	if _lie:
		return  # вытащили у песка, там и заночует
	var p: Vector3 = spot[0]
	var s := Dockside.hull_at(p, 0.9)
	if s == null:
		_aside = Vector3.ZERO
		return
	if _aside != Vector3.ZERO and Dockside.hull_at(p + _aside, 0.6) == null:
		return
	var q := s.global_transform.affine_inverse() * p
	var bd := 1e9
	for e: float in [1.0, -1.0]:
		for z: float in [q.z, q.z + 3.0, q.z - 3.0, s._len * 0.5 + 2.0, -s._len * 0.5 - 2.0]:
			var o := s.global_transform * Vector3(e * (s._wide * 0.5 + 1.5), q.y, z)
			o.y = p.y
			if Dockside._deep(o) > 0.35 and o.distance_to(p) < bd and Dockside._clear(o, 0.9) and Dockside.hull_at(o, 0.6) == null:
				bd = o.distance_to(p)
				_aside = o - p


func _seat_man() -> void:
	var b := Boatman.new()
	b.boat = self
	b.i = men.size()
	b.in_boat = true
	# Сидел тут фигуркой, стал человеком: сразу на своей банке. Иначе первый миг он стоял на дне под лодкой и оттуда прыгал в неё.
	var q := Brain.spawn(v, 220 + no * 2 + b.i, "fisher", global_position, b, true)
	q.hover = 0.0
	q.global_position = seat(b.i)[0]
	q.reset_physics_interpolation()
	men.append(q)


## Люди выходят из дома или из-за склада и идут к лодке.
func _call_men() -> void:
	var at := host.door(v)
	if at == Vector3.INF:
		return
	crewed = 1
	var b := Boatman.new()
	b.boat = self
	b.i = men.size()
	men.append(Brain.spawn(v, 220 + no * 2 + b.i, "fisher", at, b))


func _go_home(d: float) -> void:
	if d <= NEAR and Time.get_ticks_msec() < _look:
		return
	if d <= NEAR and not _at_land():
		_look = Time.get_ticks_msec() + 15000
		# Глубоко, до берега не достать: сперва подгребают туда, где можно выйти. Нет такого места - ночуют в лодке.
		var p := _nook()
		if p != Vector3.INF:
			_lie = true
			_aside = p - (spot[0] as Vector3)
			_way = [place()]
			step = "back"
		return
	crewed = 0
	for q in men:
		if is_instance_valid(q) and q.brain is Boatman:
			if d > NEAR:
				q.depart()
			else:
				(q.brain as Boatman).leave(q)
	men.clear()


func _at_land() -> bool:
	var o := Dockside.step_out(v, global_position)
	return G.flat(o).distance_to(G.flat(global_position)) < 3.5 or Boarding.landing(global_position) != Vector3.INF


## Ближнее место, где лодка ещё на плаву, а до суши два шага вброд. INF - нет.
func _nook() -> Vector3:
	var c := global_position
	for r in range(2, 32, 2):
		for i in 16:
			var o := c + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
			var w := Dockside._deep(o)
			if w > 0.35 and w < 0.9 and Boarding.landing(o, 4.0) != Vector3.INF and Dockside._clear(o, 0.9) and Dockside.hull_at(o, 0.6) == null:
				return o
	return Vector3.INF


func _men_off() -> void:
	for q in men:
		if is_instance_valid(q):
			G.folk.people.erase(q)
			q.queue_free()
	men.clear()


func drop() -> void:
	for q in men:
		if is_instance_valid(q) and q.brain is Boatman and (q.brain as Boatman).in_boat:
			Boarding.quit_boat(q)
		elif is_instance_valid(q) and q.brain is Boatman:
			(q.brain as Boatman).off = true
	var busy := not men.is_empty() and not Rim.hidden(global_position)
	men.clear()
	done = true
	if busy and is_inside_tree():
		get_tree().create_timer(2.5).timeout.connect(queue_free)  # сперва из неё выходят
	else:
		queue_free()


## За рыбой: туда, где поглубже и нет чужой сети.
func _plan() -> void:
	_goal = host.ground(v, self)
	if _goal == Vector3.INF:
		_t = 20.0
		return
	step = "ask"
	var a := _exit()
	var b := _goal
	var q := {"way": null}
	_ask = q
	G.ask(q, "way", func() -> Array: return Harbor.fairway(a, b, 0.7))


## Отошли от стенки: отсюда уже можно идти куда угодно.
func _exit() -> Vector3:
	var yaw := float(spot[1])
	return (spot[0] as Vector3) + _aside + Vector3(sin(yaw), 0, cos(yaw)) * 7.0


func _set_off() -> void:
	var way: Array = _ask.way
	_ask = {}
	if way.size() < 2:
		step = "wait"
		_t = 12.0
		return
	way = host.around(v, way)
	if _lie:
		_lie = false
		_aside = Vector3.ZERO
	_back = way.duplicate()
	_back.reverse()
	_back.append(place())
	_way = way
	step = "out"


func _pack(what: Array, n: int) -> void:
	if _pile:
		_pile.queue_free()
		_pile = null
	if n <= 0:
		return
	_pile = Node3D.new()
	add_child(_pile)
	Cargo.tied(_pile, what, n, Cargo.MANNED)


var _nap := 0.0  # сколько накопилось, пока стоит поодаль


func _physics_process(dt: float) -> void:
	if step in ["wait", "ask", "work", "unload"] and _v <= 0.02 and global_position.distance_squared_to(G.player.global_position) > 30.0 * 30.0:
		# Стоит и покачивается: издали хватает двадцати раз в секунду. Реже едет она - реже переставляют и тех, кто в ней сидит.
		_nap += dt
		if (Engine.get_physics_frames() + no) % 3 != 0:
			return
		dt = _nap
	_nap = 0.0
	_t -= dt
	if _oars.size() > 0:
		_oars[0].active = step in ["out", "back"] and not sail
	if _canvas:
		_canvas.visible = crewed == 2
	match step:
		"wait", "ask":
			_ease(place(), float(spot[1]), dt)
		"out":
			if not _move(dt):
				step = "work"
				_t = G.rng.randf_range(45.0, 80.0)
				_net.visible = true
		"work":
			_ease(global_position, global_rotation.y, dt)
			if _t <= 0.0 or not _day():
				_load = "fish_cod"
				_pack([["fish_cod", 1]], 2)
				G.snd.any("splash", 3, global_position, -10.0)
				_net.visible = false
				_way = _back
				step = "back"
		"back":
			if not _way.is_empty():
				_way[-1] = place()  # место могло сдвинуться: встало судно
			if not _move(dt):
				step = "unload" if _load != "" else "wait"
				_t = 9.0
		"unload":
			_ease(place(), float(spot[1]), dt)
			if _t <= 0.0:
				Larder.add(v, CATCH)
				_load = ""
				_pack([], 0)
				G.snd.at("place_wood2", global_position, -8.0)
				step = "wait"
				_t = G.rng.randf_range(8.0, 40.0)


func _ease(p: Vector3, yaw: float, dt: float) -> void:
	_v = move_toward(_v, 0.0, dt)
	# Далеко от места - догребает, а не пролетает: людей в ней видно.
	var go := (p - global_position) * (1.0 - exp(-dt * 1.4))
	if go.length() > PACE * 1.5 * dt and not Rim.leap(global_position, p):  # видно ли её, спрашивают, только когда ей есть куда спешить
		go = go.limit_length(PACE * 1.5 * dt)
	_put(global_position + go, lerp_angle(global_rotation.y, yaw, 1.0 - exp(-dt * 1.1)))


var _by := Vector3.ZERO  # куда править в обход судов
var _shy := Vector3.ZERO  # и куда от них отводит
var _by_at := 0
var _by_way := -1


func _move(dt: float) -> bool:
	if _way.is_empty():
		return false
	var to := ((_way[0] as Vector3) - global_position) * Vector3(1, 0, 1)
	if to.length() < (0.9 if _way.size() == 1 else 3.0):
		_way.pop_front()
		return not _way.is_empty()
	# Чужой корпус на пути огибают с конца. Отталкиваться от него одного мало: у судна, что стоит перед самым местом, лодка вставала
	# там, где тяга к месту и прочь от борта равны, и гребла так до ночи.
	if _way.size() != _legs or to.length() < _near - 0.3:
		_vain = maxf(0.0, _vain - dt * 0.3) if _way.size() == _legs else 0.0
		_legs = _way.size()
		_near = to.length()
	else:
		_vain += dt
	if _vain > 25.0 and _way.size() > 1:
		_way.pop_front()  # к этому повороту не подойти: дальше
		return true
	var now := Engine.get_physics_frames()
	if now >= _by_at or now < _by_at - 6 or _by_way != _way.size():
		# Суда вокруг перебирают десять раз в секунду: за это время лодка проходит ладонь-другую.
		_by_at = now + 6
		_by_way = _way.size()
		_by = Tender.skirt(global_position, _way[0], null)
		_shy = host.shun(global_position, null)
	var by := ((_by - global_position) * Vector3(1, 0, 1)).normalized()
	var d := by + _shy * (clampf(to.length() / 9.0, 0.25, 1.0) if _way.size() == 1 else 1.0) * clampf(2.0 - _vain * 0.25, 0.0, 1.0)
	d = d.normalized()
	var want := atan2(-d.x, -d.z)
	var off := absf(angle_difference(global_rotation.y, want))
	_v = move_toward(_v, (SAIL if sail else PACE) * clampf(1.25 - off * 0.7, 0.3, 1.0) * clampf(to.length() / 5.0, 0.4, 1.0) if _way.size() == 1 else (SAIL if sail else PACE) * clampf(1.25 - off * 0.7, 0.3, 1.0), dt * 0.8)
	var yaw := lerp_angle(global_rotation.y, want, 1.0 - exp(-dt * 1.3))
	# Нос ведёт, но к точке лодка подходит без кругов.
	var fw := Vector3(-sin(yaw), 0, -cos(yaw)).lerp(d, 0.55).normalized()
	_put(global_position + fw * _v * dt, yaw)
	_wake -= dt
	if _wake < 0.0 and not sail and global_position.distance_to(G.player.global_position) < 40.0:
		_wake = 1.5
		G.snd.any("splash", 3, global_position, -18.0)
	return true


## Лодочник: идёт к лодке, гребёт, тянет сеть, вечером уходит домой.
class Boatman extends Brain:
	var boat: Skiff
	var i := 0
	var in_boat := false
	var off := false
	var _pts: Array = []
	var _late := 0.0

	func label(q: Person) -> String:
		var what := Lang.t("Иду домой, вечер") if off else Lang.t("Иду к лодке") if not in_boat else Lang.t("Тянем сеть") if is_instance_valid(boat) and boat.step == "work" else Lang.t("Везём улов на склад") if is_instance_valid(boat) and boat.step in ["back", "unload"] else Lang.t("Собираемся в море")
		return "%s, %s\n%s" % [q.pname, Lang.t("лодочник"), what]

	func options(_a: Acts, _q: Person) -> bool:
		return in_boat

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			G.folk.gossip.bad(q.village, "hit", 15)

	func leave(q: Person) -> void:
		off = true
		in_boat = false
		if is_instance_valid(boat):
			Boarding.send(q, Boarding.beside(Dockside.step_out(boat.v, boat.global_position), i) + Vector3(0, 0.1, 0), null, null, Callable(), boat)
		q.collision_layer = G.LAYER_BODY
		q._get_up()
		q.state = "idle"

	func drive(q: Person, dt: float) -> Array:
		task = ""
		if off:
			var home: Vector3 = q.village.get("fire", q.village.p)
			if not Brain.seen(q.global_position + Vector3(0, 1, 0)) or Brain.to(q, home).length() < 5.0:
				done = true
			return [Brain.to(q, home).normalized(), 1.4]
		if not is_instance_valid(boat) or boat.done:
			if in_boat:
				Boarding.quit_boat(q)
			else:
				off = true
			return [Vector3.ZERO, 0.0]
		if in_boat:
			var s := boat.seat(i)
			if not q.newborn() and q.global_position.distance_to(s[0]) > 5.0 and not Rim.leap(q.global_position, s[0]):
				# Пока шёл, лодка отошла к другому месту: идёт к ней снова, а не оказывается в ней.
				in_boat = false
				_pts = []
				_late = 0.0
				q.collision_layer = G.LAYER_BODY
				return [Vector3.ZERO, 0.0]
			q.collision_layer = G.LAYER_BODY if q.global_position.distance_to(G.player.global_position) < 10.0 else 0
			q.global_position = s[0]
			q._yaw = s[1]
			q.velocity = Vector3.ZERO
			q.state = s[2]
			task = s[3]
			return [Vector3.INF, 0.0]
		if _pts.is_empty():
			_pts = Dockside.road(boat.v, q.global_position, Dockside.step_out(boat.v, boat.place()))
		var to := Brain.to(q, _pts[0])
		if _pts.size() == 1 and to.length() < 1.3 and boat.global_position.distance_to(boat.place()) > 3.0:
			return [Vector3.ZERO, 0.0]  # лодка ушла: ждёт её на берегу, а не плывёт за ней
		_late += dt
		if to.length() < (1.3 if _pts.size() == 1 else 0.9) or _late > 40.0 and _pts.size() == 1:
			_pts.pop_front()
			_late = 0.0
			if _pts.is_empty():
				in_boat = true
				Boarding.send(q, boat.seat(i)[0], boat)
				G.snd.any("creak", 3, boat.global_position, -12.0)
			return [Vector3.ZERO, 0.0]
		if _late > 40.0:
			_late = 0.0
			_pts.pop_front()
		return [to.normalized(), 1.6]
