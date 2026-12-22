extends SceneTree
## Проверка сборки: открывает мир, ходит по нему настоящими касаниями и сохраняет снимки.
## Запуск: godot --path game --script res://tools/check_world.gd -- <папка для снимков>

const WORLD_SCENE := "res://src/world/world.tscn"
const BOOT := "res://src/boot/boot.gd"
const FIRST_FINGERPRINT := "35E1AF6E"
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
	var checks: Array[Callable] = [
		_check_core, _check_opening, _check_walking, _check_digging, _check_tunnel, _check_new_world
	]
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


## Держим палец на земле под ногами: копаем яму. Потом собираем вынутое и высыпаем.
func _check_digging() -> String:
	var player := _world.player
	var middle := root.get_visible_rect().size * Vector2(0.5, 0.5)
	player.pitch = deg_to_rad(-42.0)
	await _pause(0.3)
	var target := player.position + player.basis * Vector3(0.0, 0.0, -1.9)
	var before := _surface_below(target)
	_touch(0, middle, true)
	await _pause(4.0)
	await _shoot("dig_pit")
	_touch(0, middle, false)
	await _pause(1.0)
	var depth := before - _surface_below(target)
	print("Яма глубиной %.2f м" % depth)
	if depth < 0.4:
		return "За 4 секунды вырыто всего %.2f м" % depth

	var heap := _find_loose(player.position)
	if heap.is_empty():
		return "Вынутая земля пропала: рядом нет ни одной кучи"
	_look_at(heap["position"])
	await _pause(0.3)
	await _shoot("dig_heap")
	_touch(0, middle, true)
	await _pause(1.5)
	_touch(0, middle, false)
	var collected := player.bag.amount
	print("Собрано %.2f м3" % player.bag.cubic_metres())
	if collected <= 0:
		return "Мешок пуст после сбора"
	await _pause(0.3)
	_touch(0, middle, true)
	await _pause(0.05)
	_touch(0, middle, false)
	await _pause(1.0)
	if player.bag.amount >= collected:
		return "Касание не высыпало землю из мешка"
	return ""


## Пробиваем командами ход в холме и заходим в него: игрок должен пригнуться.
func _check_tunnel() -> String:
	var player := _world.player
	var terrain := _world.terrain
	player.active = false
	var start := Vector3(60.0, 0.0, 60.0)
	start.y = terrain.get_surface_height(start.x, start.z)
	player.place(start)
	_world.terrain.set_viewer(start)
	await _pause(2.0)
	# Яма с отвесной стенкой и ход высотой около метра на её дне.
	for x in range(-3, 4):
		for z in range(-3, 4):
			for y in range(0, 6):
				terrain.dig(start + Vector3(x * 0.4, -y * 0.35, z * 0.4), Vector3.ZERO, 0.42, start)
		await process_frame
	var floor_level := start.y - 2.0
	for i in 16:
		var spot := Vector3(start.x + 1.4 + i * 0.3, floor_level + 0.35, start.z)
		terrain.dig(spot, Vector3.ZERO, 0.62, start)
	await _pause(1.5)
	for i in 60:
		var angle := i * 0.7
		var spot := start + Vector3(cos(angle), 0.0, sin(angle)) * (i % 6) * 0.5
		terrain.collect(Vector3(spot.x, floor_level + 0.4, spot.z), 1.5, 1 << 40)
		terrain.collect(Vector3(start.x + i * 0.1, floor_level + 0.4, start.z), 1.2, 1 << 40)
	await _pause(1.0)
	player.place(Vector3(start.x, _surface_below(start), start.z))
	player.yaw = deg_to_rad(-90.0)
	player.pitch = deg_to_rad(-6.0)
	player.active = true
	await _pause(1.0)
	await _shoot("tunnel_entry")
	var stick := Vector2(175.0, root.get_visible_rect().size.y - 175.0)
	_touch(0, stick, true)
	_drag(0, stick + Vector2(0.0, -100.0), Vector2(0.0, -100.0))
	await _pause(5.0)
	await _shoot("tunnel_inside")
	_touch(0, stick, false)
	var inside := player.position.x - start.x
	print("В тоннеле на %.1f м, рост глаз %.2f м" % [inside, player.eye_height()])
	if inside < 2.5:
		return "В тоннель не вошёл: пройдено %.1f м" % inside
	if player.eye_height() > 1.4:
		return "В низком тоннеле не пригнулся"
	return ""


func _check_new_world() -> String:
	_world.open(777)
	if not await _wait_open():
		return "Второй мир не построился"
	await _pause(0.6)
	await _shoot("world_second")
	return ""


## Высота земли под точкой с учётом всего, что вырыто и насыпано.
func _surface_below(place: Vector3) -> float:
	var above := Vector3(place.x, place.y + 3.0, place.z)
	var hit := _world.terrain.aim(above, Vector3.DOWN, 12.0)
	return hit["position"].y if not hit.is_empty() else -INF


## Рыхлая земля поближе к игроку.
func _find_loose(centre: Vector3) -> Dictionary:
	for ring in range(3, 12):
		for turn in 16:
			var arm := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / 16.0) * ring * 0.25
			var hit := _world.terrain.aim(centre + arm + Vector3.UP * 3.0, Vector3.DOWN, 6.0)
			if not hit.is_empty() and hit["loose"]:
				return hit
	return {}


func _look_at(place: Vector3) -> void:
	var player := _world.player
	var towards := place - (player.position + Vector3.UP * player.eye_height())
	player.yaw = atan2(-towards.x, -towards.z)
	player.pitch = atan2(towards.y, Vector2(towards.x, towards.z).length())


func _wait_open() -> bool:
	var waited := 0.0
	while not _world.is_open():
		await process_frame
		waited += root.get_process_delta_time()
		if waited > OPEN_TIMEOUT:
			return false
	return true


## Время считаем шагами игры, а не часами: на медленной машине сборки результат тот же.
func _pause(seconds: float) -> void:
	for step in maxi(1, roundi(seconds * Engine.physics_ticks_per_second)):
		await physics_frame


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
