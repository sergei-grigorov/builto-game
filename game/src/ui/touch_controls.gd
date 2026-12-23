class_name TouchControls
extends Control
## Управление как в MCPE: слева джойстик, справа прыжок и присед. На остальном экране провести
## пальцем - повернуть камеру, задержать - работать руками, коротко коснуться - высыпать.
## Каждый палец ведёт своё дело, поэтому идти, смотреть и копать можно одновременно.

## Коротко коснулись экрана и отпустили.
signal tapped(point: Vector2)

enum Role { MOVE, JUMP, CROUCH, UNDECIDED, LOOK, USE }

const LOOK_SPEED := deg_to_rad(0.24)
const STICK_RADIUS := 99.7
const KNOB_RADIUS := 51.0
const JUMP_RADIUS := 88.0
const CROUCH_RADIUS := 70.4
## Насколько мимо круга можно попасть пальцем.
const GRAB_SLACK := 1.12
## Дальше этой доли радиуса игрок бежит.
const RUN_THRESHOLD := 1.25
const DEAD_ZONE := 0.12
## Места кнопок от нижних углов экрана, как на картинке-образце.
const STICK_PLACE := Vector2(160.0, 161.0)
const JUMP_PLACE := Vector2(112.0, 268.0)
const CROUCH_PLACE := Vector2(235.0, 96.0)
## Сдвинулся дальше - это поворот камеры, а не касание.
const TAP_SLACK := 16.0
## Держит дольше - это работа, а не касание.
const HOLD_SECONDS := 0.2

const KNOB := preload("res://assets/ui/knob.png")
const BOOT := preload("res://assets/ui/boot.png")
const CROUCH := preload("res://assets/ui/crouch.png")
const PLATE := Color(0.86, 0.95, 0.80, 0.42)
const PLATE_RIM := Color(0.97, 1.0, 0.93, 0.95)
const PLATE_LINE := Color(0.26, 0.40, 0.12, 0.95)
const PRESSED := Color(0.82, 0.82, 0.82)

## Направление ходьбы в осях экрана: x вправо, y назад. Длина до 1.
var move := Vector2.ZERO
var running := false
var jumping := false
## Присед включается касанием и держится до следующего.
var crouching := false
## Палец держат на мире: пора работать руками в точке hold_point.
var holding := false
var hold_point := Vector2.ZERO
## Кнопки поверх экрана: касания по ним управление не трогает.
var buttons: Array[Control] = []

var _roles: Dictionary[int, Role] = {}
var _look := Vector2.ZERO
var _knob := Vector2.ZERO
var _press_point := Vector2.ZERO
var _press_time := 0.0


func _ready() -> void:
	resized.connect(queue_redraw)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			_press(touch.index, touch.position)
		else:
			_release(touch.index, touch.canceled)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		match _roles.get(drag.index, -1):
			Role.MOVE:
				_steer(drag.position)
			Role.UNDECIDED:
				if drag.position.distance_to(_press_point) > TAP_SLACK:
					_roles[drag.index] = Role.LOOK
			Role.LOOK:
				_look += drag.relative * LOOK_SPEED
			Role.USE:
				hold_point = drag.position


func _process(delta: float) -> void:
	var waiting: Variant = _roles.find_key(Role.UNDECIDED)
	if waiting == null:
		return
	_press_time += delta
	if _press_time >= HOLD_SECONDS:
		_roles[waiting] = Role.USE
		holding = true
		hold_point = _press_point


func _notification(what: int) -> void:
	# Свернули игру: система не всегда присылает отпускание пальцев.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		release_all()


func _draw() -> void:
	var stick := _stick_centre()
	draw_circle(stick, STICK_RADIUS, PLATE, true, -1.0, true)
	draw_arc(stick, STICK_RADIUS - 1.0, 0.0, TAU, 96, PLATE_LINE, 2.6, true)
	draw_arc(stick, STICK_RADIUS - 5.0, 0.0, TAU, 96, PLATE_RIM, 5.0, true)
	for side in 4:
		var arrow := PackedVector2Array([Vector2(0, -80), Vector2(14, -62), Vector2(-14, -62)])
		for i in arrow.size():
			arrow[i] = stick + arrow[i].rotated(side * PI / 2.0)
		draw_colored_polygon(arrow, PLATE_RIM)
	_draw_button(KNOB, stick + _knob, KNOB_RADIUS, false)
	_draw_button(BOOT, _jump_centre(), JUMP_RADIUS, jumping)
	_draw_button(CROUCH, _crouch_centre(), CROUCH_RADIUS, crouching)


func _draw_button(art: Texture2D, centre: Vector2, radius: float, pressed: bool) -> void:
	var half := Vector2.ONE * radius * (0.94 if pressed else 1.0)
	draw_texture_rect(
		art, Rect2(centre - half, half * 2.0), false, PRESSED if pressed else Color.WHITE
	)


## Поворот камеры, накопленный с прошлого вызова, в радианах.
func take_look() -> Vector2:
	var turn := _look
	_look = Vector2.ZERO
	return turn


func release_all() -> void:
	for index: int in _roles.keys():
		_release(index, true)
	crouching = false
	_look = Vector2.ZERO


func _press(index: int, point: Vector2) -> void:
	for button in buttons:
		if button.is_visible_in_tree() and button.get_global_rect().has_point(point):
			return
	if point.distance_to(_jump_centre()) < JUMP_RADIUS * GRAB_SLACK:
		_roles[index] = Role.JUMP
		jumping = true
		crouching = false
	elif point.distance_to(_crouch_centre()) < CROUCH_RADIUS * GRAB_SLACK:
		_roles[index] = Role.CROUCH
		crouching = not crouching
	elif (
		point.distance_to(_stick_centre()) < STICK_RADIUS * GRAB_SLACK
		and not _roles.values().has(Role.MOVE)
	):
		_roles[index] = Role.MOVE
		_steer(point)
	elif _roles.values().has(Role.UNDECIDED) or _roles.values().has(Role.USE):
		_roles[index] = Role.LOOK  # Руки уже заняты, второй палец смотрит.
	else:
		_roles[index] = Role.UNDECIDED
		_press_point = point
		_press_time = 0.0
	queue_redraw()


func _release(index: int, cancelled := false) -> void:
	if not _roles.has(index):
		return
	var role := _roles[index]
	_roles.erase(index)
	match role:
		Role.MOVE:
			move = Vector2.ZERO
			running = false
			_knob = Vector2.ZERO
		Role.JUMP:
			jumping = _roles.values().has(Role.JUMP)
		Role.USE:
			holding = false
		Role.UNDECIDED:
			if not cancelled:
				tapped.emit(_press_point)
	queue_redraw()


func _steer(point: Vector2) -> void:
	var reach := (point - _stick_centre()) / STICK_RADIUS
	running = reach.length() > RUN_THRESHOLD
	reach = reach.limit_length(1.0)
	_knob = reach * STICK_RADIUS
	move = reach if reach.length() > DEAD_ZONE else Vector2.ZERO
	queue_redraw()


func _stick_centre() -> Vector2:
	return Vector2(STICK_PLACE.x, size.y - STICK_PLACE.y)


func _jump_centre() -> Vector2:
	return size - JUMP_PLACE


func _crouch_centre() -> Vector2:
	return size - CROUCH_PLACE
