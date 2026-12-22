class_name Player
extends Node3D
## Игрок от первого лица. Тело движет ядро постоянными тиками, камера идёт между ними плавно.

const PITCH_LIMIT := deg_to_rad(88.0)

var active := false
var yaw := 0.0
var pitch := 0.0

var _terrain: BuiltoWorld
var _controls: TouchControls
var _body := BuiltoCharacter.new()
var _previous_feet := Vector3.ZERO
var _current_feet := Vector3.ZERO

@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	_camera.position.y = BuiltoCharacter.get_eye_height()


func _physics_process(delta: float) -> void:
	if not active:
		return
	var move := _controls.move.rotated(-yaw)
	_body.step(_terrain, move, _controls.running, _controls.jumping, delta)
	_previous_feet = _current_feet
	_current_feet = _body.get_feet()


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


func place(feet: Vector3) -> void:
	_body.place(feet)
	_previous_feet = feet
	_current_feet = feet
	_apply_view()


func is_grounded() -> bool:
	return _body.is_grounded()


func _apply_view() -> void:
	var blend := Engine.get_physics_interpolation_fraction()
	position = _previous_feet.lerp(_current_feet, blend)
	rotation.y = yaw
	_camera.rotation.x = pitch
