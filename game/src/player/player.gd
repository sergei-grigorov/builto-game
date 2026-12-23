class_name Player
extends Node3D
## Игрок. Тело движет ядро постоянными тиками, камера идёт между ними плавно: из глаз или, если
## попросили, из-за спины.

## Приземлился после прыжка.
signal landed(feet: Vector3)

const PITCH_LIMIT := deg_to_rad(88.0)
const BEHIND := 3.6  ## Метров от глаз до камеры за спиной.
const CAMERA_GAP := 0.25

var active := false
var yaw := 0.0
var pitch := 0.0
var bag := Bag.new()

var _terrain: BuiltoWorld
var _controls: TouchControls
var _body := BuiltoCharacter.new()
var _previous_feet := Vector3.ZERO
var _current_feet := Vector3.ZERO
var _previous_eyes := 0.0
var _current_eyes := 0.0
var _leaping := false
var _outside := false

@onready var digger: Digger = $Digger
@onready var model: CharacterModel = $Model
@onready var _camera: Camera3D = $Camera


func _physics_process(delta: float) -> void:
	if not active:
		return
	var move := _controls.move.rotated(-yaw)
	var stood := _body.is_grounded()
	_body.step(
		_terrain,
		move,
		_controls.running,
		_controls.jumping,
		_controls.crouching,
		bag.fullness(),
		delta
	)
	_previous_feet = _current_feet
	_previous_eyes = _current_eyes
	_current_feet = _body.get_feet()
	_current_eyes = _body.get_eye_height()
	var stands := _body.is_grounded()
	var way := _current_feet - _previous_feet
	model.move(
		delta, Vector2(way.x, way.z).length() / delta, _body.get_height(), stands, way.y > 0.0
	)
	if stood and not stands:
		_leaping = _controls.jumping
	elif stands and not stood and _leaping:
		_leaping = false
		landed.emit(_current_feet)


func _process(_delta: float) -> void:
	if not active:
		return
	var turn := _controls.take_look()
	yaw = wrapf(yaw - turn.x, -PI, PI)
	pitch = clampf(pitch - turn.y, -PITCH_LIMIT, PITCH_LIMIT)
	_apply_view()


func setup(terrain: BuiltoWorld, controls: TouchControls) -> void:
	_terrain = terrain
	_controls = controls
	digger.setup(terrain, controls, self, _camera)
	model.setup(self, _camera)


func place(feet: Vector3) -> void:
	_body.place(feet)
	bag.empty()
	_previous_feet = feet
	_current_feet = feet
	_previous_eyes = _body.get_eye_height()
	_current_eyes = _previous_eyes
	_apply_view()


func get_feet() -> Vector3:
	return _current_feet


func eye_height() -> float:
	return _current_eyes


## Посмотреть на персонажа со стороны или вернуться в его глаза.
func toggle_outside() -> void:
	_outside = not _outside
	model.show_from_outside(_outside)


func is_grounded() -> bool:
	return _body.is_grounded()


func _apply_view() -> void:
	var blend := Engine.get_physics_interpolation_fraction()
	position = _previous_feet.lerp(_current_feet, blend)
	rotation.y = yaw
	_camera.position = Vector3(0.0, lerpf(_previous_eyes, _current_eyes, blend), 0.0)
	_camera.rotation.x = pitch
	if _outside:
		var back := _camera.basis.z
		var eyes := position + _camera.position
		var wall := _terrain.aim(eyes, basis * back, BEHIND + CAMERA_GAP)
		var room := BEHIND
		if not wall.is_empty():
			room = maxf(eyes.distance_to(wall["position"]) - CAMERA_GAP, 0.3)
		_camera.position += back * room
