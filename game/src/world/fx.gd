class_name Fx
## Щепа, пыль, брызги, дым - короткие всплески из простых частиц.

static var _pool: Dictionary = {}
static var _mats: Dictionary = {}


static func _flat(c: Color, glow := 0.0) -> Material:
	var k := c.to_html() + str(glow)
	if not _mats.has(k):
		if glow > 0.0:
			var b := StandardMaterial3D.new()
			b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			b.albedo_color = c * glow
			_mats[k] = b
		else:
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/plain.gdshader")
			m.set_shader_parameter("paint", c)
			_mats[k] = m
	return _mats[k]


static var _bits: Dictionary = {}  # крошка и клуб одного цвета лепятся один раз


static func _bit(c: Color, size: float, glow: float) -> Mesh:
	var k := "%s %.3f %.2f" % [c.to_html(), size, glow]
	if not _bits.has(k):
		var m := SphereMesh.new()
		m.radius = size * 0.72
		m.height = size * 0.95
		m.radial_segments = 7
		m.rings = 3
		m.material = _flat(c, glow)
		_bits[k] = m
	return _bits[k]


## Запас излучателей: род -> свободные. Завести новый (узел, его множество, дорожки) дороже, чем пустить готовый, а при обвале их просят по
## пять за кадр. Свободный остаётся в мире, но спрятан и стоит.
static var _idle: Dictionary = {}
static var _started := 0  # сколько пущено в этом кадре
static var _started_at := -1
static var _line: Array[Callable] = []  # кому в этом кадре не хватило места
const STARTS := 2


static func _take(kind: String, amount: int) -> CPUParticles3D:
	var free: Array = _idle.get_or_add(kind, [])
	free = free.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Node).get_parent() == G.game)  # прочие - от прошлой игры
	_idle[kind] = free
	if not free.is_empty():
		var pick := free.size() - 1
		for i in free.size():
			if (free[i] as CPUParticles3D).amount == amount:
				pick = i
		var had: CPUParticles3D = free.pop_at(pick)
		if had.amount != amount:
			had.amount = amount
		return had
	var q := CPUParticles3D.new()
	q.emitting = false
	q.one_shot = true
	q.amount = amount
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return q


## Вернуть в запас, когда отлетало.
static func _rest(q: CPUParticles3D, kind: String, sec: float) -> void:
	var id := q.get_instance_id()
	G.tree.create_timer(sec).timeout.connect(func() -> void:
		var o := instance_from_id(id) as CPUParticles3D
		if o == null or o.is_queued_for_deletion():
			return
		var free: Array = _idle.get_or_add(kind, [])
		if free.size() >= 48:
			o.queue_free()
			return
		o.emitting = false
		o.visible = false
		free.append(o))


## Можно ли пустить ещё один сейчас. Нельзя - пойдёт в следующих кадрах.
static func _turn(fn: Callable) -> bool:
	if _started_at != Engine.get_process_frames():
		_started_at = Engine.get_process_frames()
		_started = 0
	if _started < STARTS:
		_started += 1
		return true
	_line.append(fn)
	if not G.tree.process_frame.is_connected(_next):
		G.tree.process_frame.connect(_next)
	return false


static func _next() -> void:
	var since := Laps.open()
	_queued()
	Laps.shut(&"частицы из очереди", since)


static func _queued() -> void:
	for i in mini(STARTS, _line.size()):
		(_line.pop_front() as Callable).call()
	if _line.is_empty():
		G.tree.process_frame.disconnect(_next)


static func burst(p: Vector3, c: Color, n := 10, power := 2.0, size := 0.05, glow := 0.0, dir := Vector3.UP) -> void:
	if G.game == null or G.player == null or G.player.global_position.distance_to(p) > 45.0:
		return
	if not _turn(func() -> void: burst(p, c, n, power, size, glow, dir)):
		return
	var q := _take("burst", n)
	if q.get_parent() == null:
		_ready_burst(q)
	q.direction = dir
	q.initial_velocity_min = power * 0.5
	q.initial_velocity_max = power * 1.3
	# Крошка - окатанные комочки, а не кубики.
	q.mesh = _bit(c, size, glow)
	_here(q, p)
	_rest(q, "burst", 1.0)  # вылетают разом и живут 0,9 с: дольше держать нечего


## Вода из ведра: летит дугой от рук до огня. Отдаёт, через сколько секунд долетит.
static func toss(from: Vector3, to: Vector3, c := Color("c4e6f2")) -> float:
	var t := clampf(from.distance_to(to) / 7.0, 0.25, 0.7)
	if G.game == null or G.player == null or G.player.global_position.distance_to(from) > 45.0:
		return t
	var v := (to - from) / t + Vector3(0, 4.9 * t, 0)
	var q := _take("toss", 44)
	q.explosiveness = 0.72
	q.lifetime = t
	q.direction = v.normalized()
	q.spread = 5.0
	q.initial_velocity_min = v.length() * 0.90
	q.initial_velocity_max = v.length() * 1.06
	q.gravity = Vector3(0, -9.8, 0)
	q.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	q.emission_sphere_radius = 0.10
	q.scale_amount_min = 0.6
	q.scale_amount_max = 1.5
	var k := "toss" + c.to_html()
	if not _bits.has(k):
		var m := SphereMesh.new()
		m.radius = 0.10
		m.height = 0.17
		m.radial_segments = 7
		m.rings = 3
		m.material = _flat(c)
		_bits[k] = m
	q.mesh = _bits[k]
	_here(q, from)
	_rest(q, "toss", t * 2.0 + 0.4)
	return t


## Поставить всплеск на место и пустить. Место задают до входа в мир и без сглаживания между шагами физики: иначе движок первый кадр
## вёл бы его от начала координат, а капли и щепа вылетают как раз в первый кадр - и родились бы не там.
static func _here(q: CPUParticles3D, p: Vector3) -> void:
	q.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	q.position = p
	q.visible = true
	if q.get_parent() == null:
		G.game.add_child(q)
	else:
		q.restart()  # прежние крошки долой
	q.emitting = true


const SPARE := 24
const CLOUDS := 10  # столько же загодя и пыли: каждая расколовшаяся глыба поднимает клуб


## Запас всплесков заводим загодя, по одному раз в двадцать кадров: при обвале их заводили по два за кадр, прямо в самые тяжёлые кадры.
static func _stock() -> void:
	if G.game == null or not G.game.is_inside_tree() or Engine.get_process_frames() % 20 != 0 or _started_at > Engine.get_process_frames() - 60:
		return
	if (_idle.get("burst", []) as Array).size() >= SPARE:
		if (_idle.get("dust", []) as Array).size() < CLOUDS:
			var kept: Array = _idle.get("dust", [])
			_idle["dust"] = []
			var d := _take("dust", 9)
			_idle["dust"] = kept
			_ready_dust(d)
			d.visible = false
			d.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			G.game.add_child(d)
			kept.append(d)
		return
	var had: Array = _idle.get("burst", [])
	_idle["burst"] = []  # нужен новый, а не из запаса
	var q := _take("burst", 10)
	_idle["burst"] = had
	_ready_burst(q)
	q.visible = false
	q.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	G.game.add_child(q)
	had.append(q)


static func _ready_burst(q: CPUParticles3D) -> void:
	q.explosiveness = 0.95
	q.lifetime = 0.9
	q.spread = 55.0
	q.gravity = Vector3(0, -9.0, 0)
	q.angular_velocity_min = -400.0
	q.angular_velocity_max = 400.0
	q.scale_amount_min = 0.5
	q.scale_amount_max = 1.4


static func _ready_dust(q: CPUParticles3D) -> void:
	q.explosiveness = 0.8
	q.lifetime = 1.5
	q.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	q.direction = Vector3.UP
	q.spread = 80.0
	q.gravity = Vector3(0, 0.15, 0)
	q.damping_min = 1.0
	q.damping_max = 1.5
	if _swell == null:
		_swell = Curve.new()
		_swell.add_point(Vector2(0, 0.35))
		_swell.add_point(Vector2(0.4, 1.0))
		_swell.add_point(Vector2(1, 0.0))
		_melt = _fade(1.0)
	q.scale_amount_curve = _swell
	q.color_ramp = _melt


static var _puffs: Dictionary = {}  # клубы и их дневной цвет
static var _day := 1.0
static var _shut := 0.0  # насколько над игроком свод: под землёй клубу светить нечем


## Клубы рисуются без света движка: ночью и в пещере темнеют вместе с миром. k - 1 днём, 0 ночью, cave - 1 под сводом.
static func light(k: float, cave := 0.0) -> void:
	_stock()
	if absf(k - _day) < 0.02 and absf(cave - _shut) < 0.02:
		return
	_day = k
	_shut = cave
	for m: StandardMaterial3D in _puffs:
		m.albedo_color = _dim(_puffs[m])


static func _dim(c: Color) -> Color:
	return c * Color(lerpf(0.26, 1.0, _day), lerpf(0.30, 1.0, _day), lerpf(0.42, 1.0, _day)) * Color(1, 1, 1).lerp(Color(0.16, 0.17, 0.20), _shut)


static var _cloud: ImageTexture = null


## Картинка клуба: слипшийся ком. Одна на все цвета; рисуется на экране загрузки, в игре это был бы рывок.
static func cloud() -> ImageTexture:
	if _cloud:
		return _cloud
	# Ком из нескольких пластилиновых шаров: свет сверху слева, в складках тень.
	var im := Image.create_empty(96, 96, true, Image.FORMAT_RGBA8)
	var balls: Array[Vector4] = [Vector4(0.0, 0.02, 0.0, 0.62), Vector4(-0.36, 0.14, 0.10, 0.42), Vector4(0.36, 0.20, 0.06, 0.45), Vector4(0.10, -0.36, 0.12, 0.44), Vector4(-0.20, 0.42, 0.04, 0.36)]
	for y in 96:
		for x in 96:
			var p := Vector2(x - 47.5, y - 47.5) / 47.5
			var top := -9.0
			var n := Vector3(0, 0, 1)
			var out := 9.0
			var gap := 9.0
			for b in balls:
				var d := p - Vector2(b.x, b.y)
				var l := d.length()
				out = minf(out, l - b.w)
				if l < b.w:
					var z := b.z + sqrt(b.w * b.w - l * l)
					gap = minf(gap, absf(z - top)) if top > -9.0 else gap
					if z > top:
						top = z
						n = Vector3(d.x, -d.y, z - b.z) / b.w
			var lit := smoothstep(-0.35, 1.0, n.dot(Vector3(-0.42, 0.72, 0.55)))
			lit = lerpf(0.68, 1.0, lit) + 0.08 * pow(maxf(n.dot(Vector3(-0.30, 0.52, 0.80)), 0.0), 14.0)
			lit *= lerpf(0.86, 1.0, clampf(gap * 7.0, 0.0, 1.0))
			im.set_pixel(x, y, Color(minf(lit, 1.0), minf(lit, 1.0), minf(lit * 1.01, 1.0), clampf(-out * 42.0, 0.0, 1.0)))
	im.generate_mipmaps()
	_cloud = ImageTexture.create_from_image(im)
	return _cloud


## Мультяшный клуб: круглая картинка со светлым верхом, всегда лицом к игроку.
static func puff(c: Color) -> StandardMaterial3D:
	var k := "p" + c.to_html()
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = cloud()
		_puffs[m] = c
		m.albedo_color = _dim(c)
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		_mats[k] = m
	return _mats[k]


static func _fade(top: float) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.06, 0.9, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, top), Color(1, 1, 1, top), Color(1, 1, 1, top * 0.6)])
	return g


static func dust(p: Vector3, size := 1.0, c := Color("b9a68a")) -> void:
	if G.game == null or G.player == null or G.player.global_position.distance_to(p) > 60.0:
		return
	if not _turn(func() -> void: dust(p, size, c)):
		return
	var q := _take("dust", 9)
	if q.get_parent() == null:
		_ready_dust(q)
	q.emission_sphere_radius = 0.4 * size
	q.initial_velocity_min = 0.3 * size
	q.initial_velocity_max = 1.1 * size
	q.scale_amount_min = 0.7 * size
	q.scale_amount_max = 1.3 * size
	var k := "dust" + c.to_html()
	if not _bits.has(k):
		var m := QuadMesh.new()
		m.size = Vector2(0.62, 0.62)
		m.material = puff(c)
		_bits[k] = m
	q.mesh = _bits[k]
	_here(q, p)
	_rest(q, "dust", 2.4)


static var _swell: Curve = null  # клуб сперва растёт, потом сходит на нет
static var _melt: Gradient = null


static func splash(p: Vector3, size := 1.0) -> void:
	_spray(p, int(8 + 10 * size), 2.2 + size)
	G.snd.at("splash%d" % (1 + G.rng.randi() % 3), p, -4.0 + size * 3.0)


## Бурлит у течи: те же брызги, но низко и без плеска - его подают отдельно, а то звучало бы семь раз в секунду.
static func gurgle(p: Vector3, size := 1.0) -> void:
	_spray(p, int(5 + 7 * size), 0.9 + size * 1.3, 0.024)


static var _drops: Array = []  # брызги, что ещё летят


## Брызги летят от того, кто плюхнулся, а не сквозь него: нырнул сам игрок - они поднимаются кольцом вокруг, иначе капля в ладони от глаз
## закрывала пол-экрана плоским многоугольником.
static func _spray(p: Vector3, n: int, power: float, drop := 0.05) -> void:
	if G.game == null or G.player == null or G.player.global_position.distance_to(p) > 45.0 or G.player.underwater:
		return
	if not _turn(func() -> void: _spray(p, n, power, drop)):
		return
	var q := _take("spray", n)
	if q.get_parent() == null:
		_ready_burst(q)
		q.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		q.emission_ring_axis = Vector3.UP
		q.emission_ring_height = 0.05
	var mine := G.flat(G.player.global_position).distance_to(G.flat(p)) < 0.6
	q.emission_ring_radius = 1.0 if mine else 0.15
	q.emission_ring_inner_radius = 0.75 if mine else 0.0
	q.spread = 25.0 if mine else 55.0
	q.direction = Vector3.UP
	q.initial_velocity_min = power * 0.5
	q.initial_velocity_max = power * 1.3
	q.mesh = _bit(Color("d6ecee"), drop, 0.0)
	_here(q, p)
	_drops = _drops.filter(func(o: Variant) -> bool: return is_instance_valid(o) and (o as Node3D).visible)
	_drops.append(q)
	_rest(q, "spray", 1.0)


## Глаза ушли под воду: капли остались над ней.
static func duck() -> void:
	for q: Variant in _drops:
		if is_instance_valid(q):
			(q as Node3D).visible = false
	_drops.clear()


## Постоянный дым над огнём.
static func smoke(parent: Node3D, at: Vector3) -> CPUParticles3D:
	var q := CPUParticles3D.new()
	q.amount = 22
	q.lifetime = 4.8
	q.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	q.emission_sphere_radius = 0.10
	q.direction = Vector3.UP
	q.spread = 12.0
	q.initial_velocity_min = 0.7
	q.initial_velocity_max = 1.1
	q.gravity = Vector3(0.12, 0.10, 0.05)
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.30))
	cv.add_point(Vector2(0.5, 1.0))
	cv.add_point(Vector2(0.9, 0.72))
	cv.add_point(Vector2(1, 0.0))
	q.scale_amount_curve = cv
	q.scale_amount_min = 0.75
	q.scale_amount_max = 1.25
	q.color_ramp = _fade(1.0)
	q.angle_min = -35.0
	q.angle_max = 35.0
	var m := QuadMesh.new()
	m.size = Vector2(0.78, 0.78)
	m.material = puff(Color("f1f0ee"))
	q.mesh = m
	q.position = at
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)
	return q
