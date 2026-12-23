class_name DebugPanel
extends VBoxContainer
## Числа для проверки на телефоне: плавность, объём земли, сид и отпечаток мира. Прячутся и
## показываются касанием даты.

signal new_world_requested
signal camera_requested

const REFRESH_SECONDS := 0.5

var _world: GameWorld
var _elapsed := 0.0
var _frames := 0
var _worst := 0.0

@onready var new_world_button: Button = $Buttons/NewWorld
@onready var camera_button: Button = $Buttons/Camera
@onready var _numbers: Label = $Numbers


func _ready() -> void:
	new_world_button.pressed.connect(new_world_requested.emit)
	camera_button.pressed.connect(camera_requested.emit)


func _process(delta: float) -> void:
	_elapsed += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if _elapsed < REFRESH_SECONDS or _world == null:
		return
	_numbers.text = _describe()
	_elapsed = 0.0
	_frames = 0
	_worst = 0.0


func setup(world: GameWorld) -> void:
	_world = world


func _describe() -> String:
	var stats := _world.terrain.get_stats()
	var place := _world.player.position
	return (
		(
			"Builto %s   %d к/с, худший кадр %d мс\n"
			+ "видеочип %.1f мс, чёткость %d%%\n"
			+ "земля: %d кусков, %d тыс. треугольников, строится %d, изменено %d\n"
			+ "сид %d, отпечаток %s\n"
			+ "x %.1f  y %.1f  z %.1f"
		)
		% [
			ProjectSettings.get_setting("application/config/version"),
			roundi(_frames / _elapsed),
			roundi(_worst * 1000.0),
			_world.sharpness.gpu_milliseconds(),
			roundi(_world.sharpness.share() * 100.0),
			stats["tiles"],
			roundi(stats["triangles"] / 1000.0),
			stats["jobs"],
			stats["edited"],
			_world.world_seed,
			_world.terrain.get_fingerprint(),
			place.x,
			place.y,
			place.z,
		]
	)
