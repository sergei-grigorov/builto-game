class_name Dive
extends Node3D
## Переход через поверхность воды и то, что видно под ней: кромка на стекле, капли, пузыри, взвесь.

var level := -1000.0
var amount := 0.0  # 0 - глаза над водой, 1 - под водой целиком
var _glass: MeshInstance3D
var _mat: ShaderMaterial
var _motes: CPUParticles3D
var _bubbles: CPUParticles3D
var _wet := 0.0
var _was := false


func _ready() -> void:
	_mat = G.mat("dive")
	_mat.render_priority = Material.RENDER_PRIORITY_MAX
	_glass = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_glass.mesh = q
	_glass.material_override = _mat
	_glass.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	Shade.cast(_glass, false)
	_glass.visible = false
	add_child(_glass)
	_motes = _specks(70, 7.0, 0.018, Color(0.80, 0.95, 0.92, 0.55))
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(7, 4, 7)
	_motes.direction = Vector3(1, 0.2, 0.3)
	_motes.initial_velocity_min = 0.05
	_motes.initial_velocity_max = 0.22
	_bubbles = _specks(34, 1.3, 0.055, Color(0.90, 1.0, 1.0, 0.85))
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/bubble.gdshader")
	(_bubbles.mesh as QuadMesh).material = skin
	_bubbles.one_shot = true
	_bubbles.explosiveness = 0.75
	_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_bubbles.emission_sphere_radius = 0.75
	_bubbles.direction = Vector3.UP
	_bubbles.spread = 24.0
	_bubbles.initial_velocity_min = 0.6
	_bubbles.initial_velocity_max = 1.9
	_bubbles.scale_amount_min = 0.3
	_bubbles.scale_amount_max = 1.5


func _specks(n: int, life: float, size: float, c: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.gravity = Vector3.ZERO
	p.local_coords = false
	p.emitting = false
	var m := QuadMesh.new()
	m.size = Vector2(size, size)
	m.material = Fx.puff(c)
	p.mesh = m
	Shade.cast(p, false)
	add_child(p)
	return p


## Каждый кадр до света неба: eye - глаза, water - вода над ними или -1000, если сухо.
func follow(dt: float, eye: Vector3, water: float) -> void:
	level = water
	var d := level - eye.y
	var wet := level > -900.0
	amount = smoothstep(-0.03, 0.20, d) if wet else 0.0
	var under := wet and d > 0.0
	if under and not _was:
		_bubbles.global_position = eye + Vector3(0, -0.35, 0) - G.player.camera.global_basis.z * 1.1
		_bubbles.restart()
	elif _was and not under:
		_wet = 1.0
	if under != _was:
		for m: String in ["water:near", "water:mid", "water:far", "water:sea"]:
			G.mat(m).set_shader_parameter("under", 1.0 if under else 0.0)
	_was = under
	_bubbles.visible = under
	if not under:
		_wet = move_toward(_wet, 0.0, dt * 0.55)
	else:
		_wet = 0.0
	var close := wet and absf(d) < 0.55
	_glass.visible = close or _wet > 0.01
	if _glass.visible:
		_mat.set_shader_parameter("edge", Vector4(level if wet else -9999.0, 0.90 * (1.0 - smoothstep(0.12, 0.50, d)), _wet, G.water.clock))
	_motes.emitting = amount > 0.5
	_motes.visible = amount > 0.02
	if _motes.emitting:
		_motes.global_position = eye
