class_name Hud
extends Control
## Верх экрана: дощечки с весом рюкзака, здоровьем и запасами сил, между ними дата.
## Живой пока только вес: остальные шкалы ждут своих правил и нарисованы полными.

## Коснулись даты: показать или спрятать отладочные числа.
signal clock_tapped

## Картинки вырезаны под экран шириной 1909 точек, рисуем их в размере сцены.
const SCALE := 0.8382
const EDGE := 20.0 * SCALE
const GAUGE_LEFT := 80.0
const GAUGE_LENGTH := 276.0
const WEIGHT_TOP := 23.0
const HEALTH_TOP := 85.0
const MARKER_WIDTH := 22.0

var _bag: Bag

@onready var clock: TextureRect = $Clock
@onready var _left: TextureRect = $Left
@onready var _right: TextureRect = $Right
@onready var _weight: TextureRect = $Left/Weight
@onready var _health: TextureRect = $Left/Health


func _ready() -> void:
	resized.connect(_arrange)
	clock.gui_input.connect(_on_clock_input)
	_arrange()


func setup(bag: Bag) -> void:
	_bag = bag
	_bag.changed.connect(_show_weight)
	_show_weight()


func _arrange() -> void:
	for plank: TextureRect in [_left, clock, _right, _weight, _health]:
		plank.size = plank.texture.get_size() * 0.5 * SCALE
	_left.position = Vector2(EDGE, EDGE)
	_right.position = Vector2(size.x - EDGE - _right.size.x, EDGE)
	# Дата стоит посередине промежутка между дощечками и сжимается, если экран узкий.
	var from := _left.position.x + _left.size.x + EDGE
	var room := _right.position.x - EDGE - from
	clock.size.x = minf(clock.size.x, room)
	clock.position = Vector2(from + (room - clock.size.x) * 0.5, EDGE)
	_place_marker(_health, 0.94, HEALTH_TOP)
	_show_weight()


func _show_weight() -> void:
	_place_marker(_weight, _bag.fullness() if _bag != null else 0.0, WEIGHT_TOP)


func _place_marker(marker: TextureRect, share: float, top: float) -> void:
	var along := lerpf(0.06, 0.95, clampf(share, 0.0, 1.0)) * GAUGE_LENGTH
	marker.position = Vector2(GAUGE_LEFT + along - MARKER_WIDTH * 0.5, top) * SCALE


func _on_clock_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		clock_tapped.emit()
