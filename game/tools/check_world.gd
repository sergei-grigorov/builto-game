extends SceneTree
## Проверка сборки: открывает мир, ходит по нему настоящими касаниями и сохраняет снимки.
## Запуск: godot --path game --script res://tools/check_world.gd -- <папка для снимков>

const WORLD_SCENE := "res://src/world/world.tscn"
const BOOT := "res://src/boot/boot.gd"
const FIRST_FINGERPRINT := "5F14AAE6"
const OPEN_TIMEOUT := 60.0

var _folder := ""
var _world: GameWorld


func _initialize() -> void:
	_run()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1:
		_finish("Нужен один аргумент: папка для снимков")
		return
	_folder = arguments[0]
	await process_frame  # До первого кадра корень ещё не в дереве, и сцены не оживают.
	var checks: Array[Callable] = [_check_core, _check_opening, _check_walking, _check_new_world]
	for check in checks:
		var problem: String = await check.call()
		if not problem.is_empty():
			_finish(problem)
			return
	_finish("")


func _check_core() -> String:
	var boot: GDScript = load(BOOT)
	if boot.core_version() != boot.game_version():
		return "Ядро «%s», игра «%s»" % [boot.core_version(), boot.game_version()]
	return ""


func _check_opening() -> String:
	_world = (load(WORLD_SCENE) as PackedScene).instantiate()
	root.add_child(_world)
	if not await _wait_open():
		return "Мир не построился за %d секунд" % OPEN_TIMEOUT
	var fingerprint := _world.terrain.get_fingerprint()
	if fingerprint != FIRST_FINGERPRINT:
		return "Отпечаток мира %s вместо %s" % [fingerprint, FIRST_FINGERPRINT]
	await _pause(1.0)
	await _shoot("world_start")
	_world.player.yaw = deg_to_rad(120.0)
	_world.player.pitch = deg_to_rad(-12.0)
	await _pause(0.6)
	await _shoot("world_turned")
	return ""


## Бежим вперёд одним пальцем и поворачиваем камеру другим.
func _check_walking() -> String:
	var screen := root.get_visible_rect().size
	var stick := Vector2(175.0, screen.y - 175.0)
	_touch(0, stick, true)
	_drag(0, stick + Vector2(0.0, -150.0), Vector2(0.0, -150.0))
	_touch(1, screen * Vector2(0.6, 0.4), true)
	_drag(1, screen * Vector2(0.65, 0.4), Vector2(60.0, 0.0))
	_touch(1, screen * Vector2(0.65, 0.4), false)
	var start := _world.player.position
	await _pause(8.0)
	await _shoot("world_running")
	_touch(0, stick, false)
	await _pause(0.5)

	var place := _world.player.position
	var walked := Vector2(place.x - start.x, place.z - start.z).length()
	var ground := _world.terrain.get_surface_height(place.x, place.z)
	print("Пробежал %.1f м" % walked)
	if walked < 20.0:
		return "За 8 секунд бега пройдено всего %.1f м" % walked
	if not _world.player.is_grounded() or absf(place.y - ground) > 0.05:
		return "Игрок на высоте %.2f, а земля на %.2f" % [place.y, ground]
	return ""


func _check_new_world() -> String:
	_world.open(777)
	if not await _wait_open():
		return "Второй мир не построился"
	await _pause(0.6)
	await _shoot("world_second")
	return ""


func _wait_open() -> bool:
	var waited := 0.0
	while not _world.is_open():
		await process_frame
		waited += root.get_process_delta_time()
		if waited > OPEN_TIMEOUT:
			return false
	return true


func _pause(seconds: float) -> void:
	await create_timer(seconds).timeout


func _touch(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _drag(index: int, point: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = relative
	root.push_input(event, true)


func _shoot(title: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var error := image.save_png(_folder.path_join(title + ".png"))
	if error != OK:
		printerr("Снимок %s не сохранился: %s" % [title, error_string(error)])


func _finish(problem: String) -> void:
	if problem.is_empty():
		print("Мир в порядке")
		quit(0)
	else:
		printerr(problem)
		quit(1)
