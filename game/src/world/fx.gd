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


## Мультяшный клуб: круглая картинка со светлым верхом, всегда лицом к игроку.
static func _puff(c: Color) -> StandardMaterial3D:
	var k := "p" + c.to_html()
	if not _mats.has(k):
		var im := Image.create_empty(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var p := Vector2(x - 31.5, y - 31.5) / 31.5
				var bump := 0.86 + 0.07 * sin(atan2(p.y, p.x) * 5.0 + 0.6)
				var a := clampf((bump - p.length()) * 9.0, 0.0, 1.0)
				var lit := 1.0 if (p - Vector2(-0.16, -0.20)).length() < 0.60 else 0.84
				im.set_pixel(x, y, Color(lit, lit, lit, a))
		im.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = ImageTexture.create_from_image(im)
		m.albedo_color = c
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		_mats[k] = m
	return _mats[k]


static func _fade(top: float) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, top), Color(1, 1, 1, top * 0.8), Color(1, 1, 1, 0)])
	return g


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
	q.color_ramp = _fade(0.85)
	q.angle_min = 0.0
	q.angle_max = 360.0
	var m := QuadMesh.new()
	m.size = Vector2(0.62, 0.62)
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
	q.color_ramp = _fade(0.55)
	q.angle_min = 0.0
	q.angle_max = 360.0
	var m := QuadMesh.new()
	m.size = Vector2(0.50, 0.50)
	m.material = _puff(Color("d9d6d2"))
	q.mesh = m
	q.position = at
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)
	return q
