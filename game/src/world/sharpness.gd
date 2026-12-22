class_name Sharpness
extends Node
## Держит плавность: когда видеочип не успевает, рисует мир чуть менее чётко, а когда у него есть
## запас - возвращает чёткость. Надписи и кнопки всегда в полном разрешении.

const CHECK_SECONDS := 1.0
## При 60 кадрах на кадр есть 16,7 мс. Оставляем запас на нагрев и остальной телефон.
const TOO_SLOW := 14.0
const PLENTY := 8.5
const LOWEST := 0.5
const HIGHEST := 0.85
const STEP_DOWN := 0.08
const STEP_UP := 0.05
## Вниз сразу, вверх с выдержкой: каждая смена стоит одного долгого кадра.
const CALM_SECONDS := 8.0

var _elapsed := 0.0
var _calm := 0.0
var _total := 0.0
var _frames := 0
var _average := 0.0

@onready var _screen := get_viewport().get_viewport_rid()


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(_screen, true)


func _process(delta: float) -> void:
	_elapsed += delta
	_calm += delta
	_total += RenderingServer.viewport_get_measured_render_time_gpu(_screen)
	_frames += 1
	if _elapsed < CHECK_SECONDS:
		return
	_average = _total / _frames
	_elapsed = 0.0
	_total = 0.0
	_frames = 0
	if _average <= 0.0 or OS.has_feature("pc"):
		return  # Видеочип не умеет себя мерить, или это проверка на компьютере.
	var viewport := get_viewport()
	if _average > TOO_SLOW and viewport.scaling_3d_scale > LOWEST:
		viewport.scaling_3d_scale = maxf(viewport.scaling_3d_scale - STEP_DOWN, LOWEST)
		_calm = 0.0
	elif _average < PLENTY and _calm > CALM_SECONDS and viewport.scaling_3d_scale < HIGHEST:
		viewport.scaling_3d_scale = minf(viewport.scaling_3d_scale + STEP_UP, HIGHEST)
		_calm = 0.0


## Сколько в среднем видеочип рисует кадр.
func gpu_milliseconds() -> float:
	return _average


## Доля полного разрешения, в которой сейчас рисуется мир.
func share() -> float:
	return get_viewport().scaling_3d_scale
