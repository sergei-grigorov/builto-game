class_name Fx
## Щепа, пыль, брызги, дым - короткие всплески из простых частиц.

static var _pool: Dictionary = {}
static var _mats: Dictionary = {}


static func _flat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var k := c.to_html() + str(glow)
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		if glow > 0.0:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = c * glow
		_mats[k] = m
	return _mats[k]


static func burst(p: Vector3, c: Color, n := 10, power := 2.0, size := 0.05, glow := 0.0, dir := Vector3.UP) -> void:
	if G.game == null or G.player == null or G.player.global_position.distance_to(p) > 45.0:
		return
	var q := CPUParticles3D.new()
	q.one_shot = true
	q.explosiveness = 0.95
	q.amount = n
	q.lifetime = 0.9
	q.direction = dir
	q.spread = 55.0
	q.initial_velocity_min = power * 0.5
	q.initial_velocity_max = power * 1.3
	q.gravity = Vector3(0, -9.0, 0)
	q.angular_velocity_min = -400.0
	q.angular_velocity_max = 400.0
	q.scale_amount_min = 0.5
	q.scale_amount_max = 1.4
	var m := BoxMesh.new()
	m.size = Vector3(size * 1.6, size * 0.6, size)
	m.material = _flat(c, glow)
	q.mesh = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	G.game.add_child(q)
	q.global_position = p
	q.emitting = true
	G.tree.create_timer(1.6).timeout.connect(q.queue_free)


## Полупрозрачное облачко: пыль не должна закрывать дело.
static func _puff(c: Color) -> StandardMaterial3D:
	var k := "p" + c.to_html()
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(c, 0.38)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 1.0
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		_mats[k] = m
	return _mats[k]


static func dust(p: Vector3, size := 1.0, c := Color("b9a68a")) -> void:
	if G.game == null or G.player == null or G.player.global_position.distance_to(p) > 60.0:
		return
	var q := CPUParticles3D.new()
	q.one_shot = true
	q.explosiveness = 0.8
	q.amount = 9
	q.lifetime = 1.5
	q.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	q.emission_sphere_radius = 0.4 * size
	q.direction = Vector3.UP
	q.spread = 80.0
	q.initial_velocity_min = 0.3 * size
	q.initial_velocity_max = 1.1 * size
	q.gravity = Vector3(0, 0.15, 0)
	q.damping_min = 1.0
	q.damping_max = 1.5
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.35))
	cv.add_point(Vector2(0.4, 1.0))
	cv.add_point(Vector2(1, 0.0))
	q.scale_amount_curve = cv
	q.scale_amount_min = 0.7 * size
	q.scale_amount_max = 1.3 * size
	var m := SphereMesh.new()
	m.radius = 0.26
	m.height = 0.46
	m.radial_segments = 8
	m.rings = 4
	m.material = _puff(c)
	q.mesh = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	G.game.add_child(q)
	q.global_position = p
	q.emitting = true
	G.tree.create_timer(2.4).timeout.connect(q.queue_free)


static func splash(p: Vector3, size := 1.0) -> void:
	burst(p, Color("d6ecee"), int(8 + 10 * size), 2.2 + size, 0.05, 0.0)
	G.snd.at("splash%d" % (1 + G.rng.randi() % 3), p, -4.0 + size * 3.0)


## Постоянный дым над огнём.
static func smoke(parent: Node3D, at: Vector3) -> CPUParticles3D:
	var q := CPUParticles3D.new()
	q.amount = 12
	q.lifetime = 3.2
	q.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	q.emission_sphere_radius = 0.10
	q.direction = Vector3.UP
	q.spread = 12.0
	q.initial_velocity_min = 0.7
	q.initial_velocity_max = 1.1
	q.gravity = Vector3(0.12, 0.10, 0.05)
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.25))
	cv.add_point(Vector2(0.55, 1.0))
	cv.add_point(Vector2(1, 0.0))
	q.scale_amount_curve = cv
	var m := SphereMesh.new()
	m.radius = 0.20
	m.height = 0.36
	m.radial_segments = 7
	m.rings = 4
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.62, 0.61, 0.60, 0.20)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = sm
	q.mesh = m
	q.position = at
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)
	return q
