class_name CharacterModel
extends Node
## Показ персонажа. Одна модель живёт дважды: всё тело стоит в мире, а отдельные руки висят перед
## камерой и видны от первого лица. Скелет и анимации у них общие, из одного файла.

enum Work { DIG, GRAB, THROW }

const SCENE := preload("res://assets/character/character.glb")
const PAINT := preload("res://src/character/character.gdshader")
const OUTLINE := preload("res://src/character/outline.gdshader")
## Где у модели глаза, когда она держит руки перед собой: сюда встаёт камера.
const VIEW_EYES := Vector3(0.0, 1.42, 0.1)
## Чуть дальше и ниже, чтобы руки не закрывали землю.
const VIEW_SHIFT := Vector3(0.0, -0.045, -0.075)
const LOOPS: Array[String] = [
	"idle", "walk", "run", "fall", "crouch_idle", "crouch_walk", "crawl", "view_idle", "view_walk"
]
const BLEND := 0.14
const CROUCH_BELOW := 1.7
const CRAWL_BELOW := 0.95
const RUN_ABOVE := 3.2
## С такой скоростью ноги в анимации не скользят по земле.
const WALK_PACE := 2.1
const RUN_PACE := 4.4
const CROUCH_PACE := 1.5
const CRAWL_PACE := 1.1

var _body: Node3D
var _arms: Node3D
var _body_motion: AnimationPlayer
var _arms_motion: AnimationPlayer
var _body_meshes: Array[MeshInstance3D] = []
var _work_left := 0.0


func setup(player: Node3D, camera: Camera3D) -> void:
	_body = SCENE.instantiate()
	player.add_child(_body)
	_body_motion = _prepare(_body, 0.0040, 0.0, 1.0)
	for mesh: MeshInstance3D in _body.find_children("*", "MeshInstance3D"):
		_body_meshes.append(mesh)
	_arms = SCENE.instantiate()
	camera.add_child(_arms)
	_arms.position = VIEW_SHIFT - VIEW_EYES
	_arms_motion = _prepare(_arms, 0.0062, 0.85, 0.0)
	for mesh: MeshInstance3D in _arms.find_children("*", "MeshInstance3D"):
		mesh.visible = mesh.name == &"Arms"
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	show_from_outside(false)
	_body_motion.play("idle")
	_arms_motion.play("view_idle")


## Снаружи видно всего персонажа, от первого лица - только руки, а от тела остаётся тень.
func show_from_outside(outside: bool) -> void:
	_arms.visible = not outside
	for mesh in _body_meshes:
		mesh.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if outside
			else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		)


## Начать удар, захват или бросок.
func work(kind: Work) -> void:
	var clip: String = ["dig", "grab", "throw"][kind]
	_arms_motion.stop()
	_arms_motion.play("view_" + clip)
	_arms_motion.queue("view_idle")
	_body_motion.stop(true)
	_body_motion.play(clip, 0.06)
	_work_left = _body_motion.get_animation(clip).length


## Выбрать движение по тому, что делает тело.
func move(delta: float, speed: float, height: float, grounded: bool, rising: bool) -> void:
	_work_left -= delta
	var walking := speed > 0.3 and grounded
	if not _is_working(_arms_motion):
		_play(_arms_motion, "view_walk" if walking else "view_idle", clampf(speed / 3.6, 0.6, 1.5))
	if _work_left > 0.0 and not walking and height > CROUCH_BELOW:
		return
	if height < CRAWL_BELOW:
		_play(_body_motion, "crawl", speed / CRAWL_PACE if walking else 0.0)
	elif not grounded:
		_play(_body_motion, "jump" if rising else "fall", 1.0)
	elif height < CROUCH_BELOW:
		_play(_body_motion, "crouch_walk" if walking else "crouch_idle", _pace(speed, CROUCH_PACE))
	elif speed > RUN_ABOVE:
		_play(_body_motion, "run", _pace(speed, RUN_PACE))
	else:
		_play(_body_motion, "walk" if walking else "idle", _pace(speed, WALK_PACE))


func _is_working(motion: AnimationPlayer) -> bool:
	return motion.current_animation in ["view_dig", "view_grab", "view_throw"]


static func _pace(speed: float, natural: float) -> float:
	return speed / natural if speed > 0.3 else 1.0


static func _play(motion: AnimationPlayer, clip: String, pace: float) -> void:
	motion.speed_scale = pace
	if (
		motion.current_animation != clip
		and not (clip == "jump" and motion.assigned_animation == clip)
	):
		motion.play(clip, BLEND)


## Раскрасить модель. front прижимает её к глазам: руки не проваливаются в близкую стенку.
static func _prepare(
	model: Node3D, line: float, front: float, shadow_share: float
) -> AnimationPlayer:
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE
	outline.set_shader_parameter("width", line)
	outline.set_shader_parameter("front", front)
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.set_shader_parameter("front", front)
	paint.set_shader_parameter("shadow_share", shadow_share)
	paint.next_pass = outline
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		mesh.material_override = paint
	var motion: AnimationPlayer = model.find_children("*", "AnimationPlayer")[0]
	for clip in LOOPS:
		motion.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	return motion
