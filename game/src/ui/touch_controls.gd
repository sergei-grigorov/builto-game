class_name TouchControls
extends Control
## Управление как в MCPE: слева джойстик, справа прыжок, остальной экран крутит камеру.
## Каждый палец ведёт своё дело, поэтому идти, смотреть и прыгать можно одновременно.

enum Role { MOVE, LOOK, JUMP }

const LOOK_SPEED := deg_to_rad(0.24)
const STICK_RADIUS := 105.0
const KNOB_RADIUS := 46.0
const JUMP_RADIUS := 62.0
## Насколько мимо круга можно попасть пальцем.
const GRAB_SLACK := 1.35
## Дальше этой доли радиуса игрок бежит.
const RUN_THRESHOLD := 1.25
const DEAD_ZONE := 0.12
const EDGE_GAP := 70.0

const FILL := Color(1.0, 0.98, 0.92, 0.22)
const FILL_PRESSED := Color(1.0, 0.98, 0.92, 0.45)
const OUTLINE := Color(0.29, 0.165, 0.102, 0.55)

## Направление ходьбы в осях экрана: x вправо, y назад. Длина до 1.
var move := Vector2.ZERO
var running := false
var jumping := false

var _roles: Dictionary[int, Role] = {}
var _look := Vector2.ZERO
var _knob := Vector2.ZERO


func _ready() -> void:
	resized.connect(queue_redraw)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			_press(touch.index, touch.position)
		else:
			_release(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		match _roles.get(drag.index, -1):
			Role.MOVE:
				_steer(drag.position)
			Role.LOOK:
				_look += drag.relative * LOOK_SPEED


func _notification(what: int) -> void:
	# Свернули игру: система не всегда присылает отпускание пальцев.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		release_all()


func _draw() -> void:
	var stick := _stick_centre()
	draw_circle(stick, STICK_RADIUS, FILL)
	draw_arc(stick, STICK_RADIUS, 0.0, TAU, 64, OUTLINE, 4.0, true)
	draw_circle(stick + _knob, KNOB_RADIUS, FILL_PRESSED)
	draw_arc(stick + _knob, KNOB_RADIUS, 0.0, TAU, 48, OUTLINE, 4.0, true)

	var jump := _jump_centre()
	draw_circle(jump, JUMP_RADIUS, FILL_PRESSED if jumping else FILL)
	draw_arc(jump, JUMP_RADIUS, 0.0, TAU, 48, OUTLINE, 4.0, true)
	var arrow := PackedVector2Array([Vector2(-24, 10), Vector2(0, -16), Vector2(24, 10)])
	for i in arrow.size():
		arrow[i] += jump
	draw_polyline(arrow, OUTLINE, 9.0, true)


## Поворот камеры, накопленный с прошлого вызова, в радианах.
func take_look() -> Vector2:
	var turn := _look
	_look = Vector2.ZERO
	return turn


func release_all() -> void:
	for index: int in _roles.keys():
		_release(index)
	_look = Vector2.ZERO


func _press(index: int, point: Vector2) -> void:
	if point.distance_to(_jump_centre()) < JUMP_RADIUS * GRAB_SLACK:
		_roles[index] = Role.JUMP
		jumping = true
	elif (
		point.distance_to(_stick_centre()) < STICK_RADIUS * GRAB_SLACK
		and not _roles.values().has(Role.MOVE)
	):
		_roles[index] = Role.MOVE
		_steer(point)
	else:
		_roles[index] = Role.LOOK
	queue_redraw()


func _release(index: int) -> void:
	if not _roles.has(index):
		return
	var role := _roles[index]
	_roles.erase(index)
	if role == Role.MOVE:
		move = Vector2.ZERO
		running = false
		_knob = Vector2.ZERO
	elif role == Role.JUMP:
		jumping = _roles.values().has(Role.JUMP)
	queue_redraw()


func _steer(point: Vector2) -> void:
	var reach := (point - _stick_centre()) / STICK_RADIUS
	running = reach.length() > RUN_THRESHOLD
	reach = reach.limit_length(1.0)
	_knob = reach * STICK_RADIUS
	move = reach if reach.length() > DEAD_ZONE else Vector2.ZERO
	queue_redraw()


func _stick_centre() -> Vector2:
	return Vector2(EDGE_GAP + STICK_RADIUS, size.y - EDGE_GAP - STICK_RADIUS)


func _jump_centre() -> Vector2:
	return Vector2(size.x - EDGE_GAP - JUMP_RADIUS, size.y - EDGE_GAP - STICK_RADIUS)
