class_name Fauna
extends Node3D
## Всё живое вокруг игрока: кто появляется, кто уходит, кого приручили.

const NEAR := 34.0
const FAR := 92.0

var list: Array[Creature] = []
var fishes: Array[Fish] = []
var birds: Array[Bird] = []
var _pets: Array = []  # ручные, оставшиеся далеко
var _t := 3.0
var flock: Flock


func _ready() -> void:
	flock = Flock.new()
	add_child(flock)


func add(kind: String, p: Vector3) -> Creature:
	var c := Creature.new()
	c.setup(kind)
	add_child(c)
	c.global_position = p
	c.reset_physics_interpolation()
	list.append(c)
	return c


## Тушу сняли с плеча: снова лежит на земле.
func lay(st: Dictionary, p: Vector3, yaw := INF) -> void:
	var c := add(st.kind, p)
	if yaw != INF:
		c._yaw = yaw
		c.rotation.y = yaw
	c.dead = true
	c.hp = 0.0
	c.state = "dead"
	c.collision_mask = G.LAYER_TERRAIN | G.LAYER_BUILD
	c.set_meta("laid", Time.get_ticks_msec())
	c.skinned = st.get("bare", false)
	c.meat_left = int(st.get("meat", 1))
	c.grown = float(st.get("grown", 1.0))
	c._t = float(st.get("age", 2.0))
	c._rot = 1.0
	if c.skinned:
		c.flay()
		Remains.dress(c._sk, float(c.meat_left) / Remains.full(st.kind))


const STAINS := 64  # капель на земле разом
const STAIN_LIFE := 200.0  # секунд до того, как капля впитается

static var _dab: Mesh = null
var _stains: MultiMeshInstance3D = null
var _stain_at := 0
var _stain_t := PackedFloat32Array()


## Комок красного: и отметина на боку, и капля на земле.
func dab() -> Mesh:
	if _dab == null:
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = 9
		m.rings = 4
		m.material = Fx._flat(Creature.RED.darkened(0.25))
		_dab = m
	return _dab


## Капля крови на земле: след раненого.
func stain(p: Vector3, big := 1.0) -> void:
	if _stains == null:
		_stains = G.many()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = dab()
		mm.instance_count = STAINS
		mm.visible_instance_count = 0
		for i in STAINS:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_stains.multimesh = mm
		_stains.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_stain_t.resize(STAINS)
		Shade.cast(_stains, false)
		add_child(_stains)
	var y := G.world.surface(p.x, p.z, p.y + 1.0)
	if absf(y - p.y) > 1.2 or G.world.water_level(p.x, p.z) > y:
		return  # на мосту и в воде следа нет
	var r := 0.055 * big * G.rng.randf_range(0.7, 1.3)
	var n := Vector3(y - G.world.surface(p.x + 0.4, p.z, p.y + 1.0), 0.4, y - G.world.surface(p.x, p.z + 0.4, p.y + 1.0)).normalized()
	var x := n.cross(Vector3.FORWARD.rotated(Vector3.UP, G.rng.randf() * TAU)).normalized()
	var b := Basis(x, n, x.cross(n)) * Basis.from_scale(Vector3(r * 1.35, 0.02 + r * 0.25, r))
	_stains.multimesh.set_instance_transform(_stain_at, Transform3D(b, Vector3(p.x, y + 0.025, p.z)))
	_stain_t[_stain_at] = STAIN_LIFE
	_stains.multimesh.visible_instance_count = maxi(_stains.multimesh.visible_instance_count, _stain_at + 1)
	_stain_at = (_stain_at + 1) % STAINS


func _dry(dt: float) -> void:
	var last := 0  # впитавшиеся в хвосте не рисуем: все шесть десятков стоили шесть тысяч треугольников и без единой капли
	for i in _stain_t.size():
		if _stain_t[i] > 0.0:
			last = i + 1
			_stain_t[i] -= dt * (4.0 if G.sky.rain > 0.3 else 1.0)
			if _stain_t[i] <= 0.0:
				_stains.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_stains.multimesh.visible_instance_count = last
	if last == 0:
		_stain_at = 0


## На кого смотрит игрок: луч задевает тело, а не один только столбик под ним. Того, кто нападает или уже ранен,
## в схватке ловим и рядом с прицелом. Возвращает зверя или null, near - дальше этого не ищем.
func aimed(from: Vector3, dir: Vector3, near: float, brawl: bool) -> Creature:
	var out: Creature = null
	var best := near
	for c in list:
		if c.dead or c.rider or c.global_position.distance_squared_to(from) > 36.0:
			continue
		var s := c.struck(from, from + dir * near)
		if s >= 0.0 and s < best:
			best = s
			out = c
	if out != null or not brawl:
		return out
	var most := 0.80
	for c in list:
		if c.dead or c.tame or c.state != "hunt" and c.hp >= float(c.d.hp):
			continue
		var to := c.global_position + Vector3(0, c.height(), 0) - from
		if to.length() > near + c.length() * 0.5:
			continue
		var k := to.normalized().dot(dir)
		if k > most:
			most = k
			out = c
	return out


func turn_into(c: Creature, kind: String) -> void:
	var n := add(kind, c.global_position)
	n.tame = true
	n.trust = 9.0
	list.erase(c)
	c.queue_free()


func near(p: Vector3, r: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in list:
		if c.global_position.distance_to(p) < r and not c.dead:
			out.append(c)
	for q in G.folk.people:
		if is_instance_valid(q) and q.global_position.distance_to(p) < r:
			out.append(q)
	return out


func scare(p: Vector3, r: float) -> void:
	for c in list:
		if not c.dead and not c.tame and c.global_position.distance_to(p) < r and c.d.mood != "wild":
			c.scare(p)


func fish_hit(a: Vector3, b: Vector3) -> Fish:
	for f in fishes:
		if Geometry3D.get_closest_point_to_segment(f.global_position, a, b).distance_to(f.global_position) < (0.35 if not f.shark else 0.7):
			return f
	for q in birds:
		if not q.dead and Geometry3D.get_closest_point_to_segment(q.global_position, a, b).distance_to(q.global_position) < 0.5:
			q.hurt(1.0, a, null)
	return null


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"звери", since)


func _each_frame(dt: float) -> void:
	if G.player == null or not G.player.active:
		return
	if not _herd.is_empty() and G.turn(&"зверь"):
		var q: Array = _herd.pop_front()
		add(q[0], q[1])
	_t -= dt
	if _t > 0.0:
		# Рыбы и птицы - в своих кадрах.
		if _next == 2:
			_next = 1
			_fishes(G.player.global_position)
		elif _next == 1:
			_next = 0
			_birds(G.player.global_position)
		return
	_t = 0.8
	_next = 2
	if not _stain_t.is_empty():
		_dry(0.8)
	var p := G.player.global_position
	var wild := 0
	var close := 0  # только те, что рядом: убежавшие места не занимают
	for i in range(list.size() - 1, -1, -1):
		var c := list[i]
		if not is_instance_valid(c):
			list.remove_at(i)
			continue
		var d := c.global_position.distance_to(p)
		if d > FAR and (d > Rim.MAN + 20.0 or Rim.unseen(c.global_position)) or c.global_position.y < -70.0:
			if c.tame:
				_pets.append(c.save())
			list.remove_at(i)
			c.queue_free()
		elif not c.tame and not c.dead and not c.state in ["hunt", "warn"] and built(c.global_position, 0.7):  # кто гонится, не исчезает за спиной
			_evict(c)
		elif not c.tame and not c.dead:
			wild += 1
			close += 1 if d < 56.0 else 0
	for i in range(_pets.size() - 1, -1, -1):
		var q: Vector3 = G.vec(_pets[i].p)
		if q.distance_to(p) < FAR - 15.0 and G.terrain.loaded(q) and Rim.hidden(q):
			var c := add(_pets[i].k, q + Vector3(0, 0.4, 0))
			c.restore(_pets[i])
			_pets.remove_at(i)
	var q := clampi(G.opt.get("quality", 1), 0, 2)
	if close < [8, 12, 15][q] and wild < [16, 24, 30][q] and G.player.deep < 6.0:
		_spawn(p)


var _next := 0  # кто ещё не заглядывал в этот обход: 2 - рыбы, 1 - птицы


## Есть ли над этим местом или вплотную постройка. Спрашиваем расчёт прочности, а не тела столкновений:
## у домов поодаль тел нет, и зверь появлялся прямо в избе.
static func built(p: Vector3, r: float) -> bool:
	for up: float in [0.6, 2.2, 3.8]:
		for id in G.build.structure.near(p + Vector3(0, up, 0), r):
			var q: Build.Piece = G.build.parts.get(id)
			if q and (r > 1.0 or q.xf.origin.y > p.y + 1.3):
				return true
	return false


## Дикий зверь под крышей: не на глазах - его тут и не было, на глазах - выбегает прочь.
func _evict(c: Creature) -> void:
	if Rim.hidden(c.global_position):
		list.erase(c)
		c.queue_free()
		return
	var mid := Vector3.ZERO
	var n := 0
	for id in G.build.structure.near(c.global_position + Vector3(0, 1.5, 0), 4.0):
		var q: Build.Piece = G.build.parts.get(id)
		if q:
			mid += q.xf.origin
			n += 1
	c.scare(mid / maxi(1, n))


func _spawn(p: Vector3) -> void:
	var a := G.rng.randf() * TAU
	var r := G.rng.randf_range(24.0, NEAR + 4.0)
	var q := p + Vector3(cos(a) * r, 0, sin(a) * r)
	var c: Dictionary = G.world.column(q.x, q.z)
	if c.height < 0.6 and c.biome != 10:
		return
	if G.folk.inside(q, 34.0):
		return
	# Не на глазах у игрока.
	if not Comings.behind(q) and not Rim.hidden(Vector3(q.x, G.world.top(q.x, q.z), q.z)):
		return
	var k := Species.pick(c.biome, G.sky.is_night())
	if k == "" or not G.terrain.loaded(Vector3(q.x, c.height, q.z)):
		return
	if Species.ALL[k].mood == "wild" and G.sky.day() < 1 and not G.sky.is_night():
		return
	var h := int(Species.ALL[k].herd)
	var n := maxi(1, h / 2) + G.rng.randi() % (h / 2 + 1)
	for i in n:
		var w := q + Vector3(G.rng.randf_range(-3, 3), 0, G.rng.randf_range(-3, 3))
		w.y = G.world.top(w.x, w.z) + 0.3
		var l := G.world.water_level(w.x, w.z)
		if l > w.y + 0.3 or not G.terrain.loaded(w):
			continue
		if built(w, 3.0):
			continue
		_herd.append([k, w])


var _herd: Array[Array] = []  # стадо выходит по одному за кадр: зверь - это скелет, тело и сетка


func _fishes(p: Vector3) -> void:
	for i in range(fishes.size() - 1, -1, -1):
		if not is_instance_valid(fishes[i]):
			fishes.remove_at(i)
		elif fishes[i].global_position.distance_to(p) > 34.0:
			fishes[i].queue_free()
			fishes.remove_at(i)
	if fishes.size() > 24:
		return
	var a := G.rng.randf() * TAU
	var q := p + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(6.0 if fishes.size() > 8 else 4.0, 20.0)
	var l := G.world.water_level(q.x, q.z)
	if l < -900.0:
		return
	var ahead := (q - p).normalized().dot(G.player.look())
	if ahead > 0.35 and G.player.active:
		return  # косяк подплывает со стороны, а не возникает перед глазами
	var fl := G.world.surface(q.x, q.z, l + 1.0)
	if l - fl < 1.2:
		return
	var sea := G.water.is_sea(q)
	var k := "perch"
	if sea:
		k = "tropic" if G.sky.temperature(q) > 17.0 and G.rng.randf() < 0.7 else "cod"
		if l - fl > 9.0 and G.rng.randf() < 0.07:
			k = "shark"
	elif G.world.biome(q.x, q.z) in [4, 5, 9]:
		k = "salmon"
	var lead: Fish = null
	for i in (1 if k == "shark" else 4 + G.rng.randi() % 5):
		var f := Fish.new()
		f.setup(k, lead)
		if lead == null:
			lead = f
		add_child(f)
		f.global_position = Vector3(q.x + G.rng.randf_range(-1.5, 1.5), lerpf(fl + 0.4, l - 0.4, G.rng.randf()), q.z + G.rng.randf_range(-1.5, 1.5))
		fishes.append(f)


func _birds(p: Vector3) -> void:
	for i in range(birds.size() - 1, -1, -1):
		if not is_instance_valid(birds[i]):
			birds.remove_at(i)
		elif birds[i]._c.distance_to(p) > 80.0 or G.sky.is_night() or G.sky.rain > 0.4:
			birds[i].leave()  # улетает, см. Bird
	if birds.size() > 5 or G.sky.is_night() or G.sky.rain > 0.4 or G.player.deep > 2.0 or G.rng.randf() > 0.3:
		return
	var c := p + Vector3(G.rng.randf_range(-45, 45), 0, G.rng.randf_range(-45, 45))
	var b := G.world.biome(c.x, c.z)
	c.y = maxf(0.0, G.world.height(c.x, c.z))
	var k := "gull" if b < 2 else "parrot" if b == 8 else "eagle" if b in [9, 6, 5] else "crow"
	var q := Bird.new()
	q.setup(k, c)
	add_child(q)
	birds.append(q)


func save() -> Array:
	var out := _pets.duplicate()
	for c in list:
		if is_instance_valid(c) and c.tame and not c.dead:
			out.append(c.save())
	return out


func restore(a: Array) -> void:
	_pets = a
