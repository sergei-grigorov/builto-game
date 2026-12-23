extends SceneTree
## Проверка сборки: открывает мир, ходит по нему настоящими касаниями и сохраняет снимки.
## Запуск: godot --path game --script res://tools/check_world.gd -- <папка для снимков>

const WORLD_SCENE := "res://src/world/world.tscn"
const BOOT := "res://src/boot/boot.gd"
const FIRST_FINGERPRINT := "95AEC241"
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
		_check_core,
		_check_opening,
		_check_walking,
		_check_character,
		_check_digging,
		_check_tunnel,
		_check_new_world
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
	var stick := Vector2(160.0, screen.y - 161.0)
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


## Приседаем кнопкой и смотрим на персонажа со стороны.
func _check_character() -> String:
	var player := _world.player
	var button := root.get_visible_rect().size - Vector2(235.0, 96.0)
	var tall := player.eye_height()
	_touch(0, button, true)
	_touch(0, button, false)
	player.toggle_outside()
	await _pause(0.8)
	await _shoot("character_crouch")
	if player.eye_height() > tall - 0.5:
		return "Кнопка не усадила: глаза на высоте %.2f м" % player.eye_height()
	_touch(0, button, true)
	_touch(0, button, false)
	await _pause(1.0)
	player.yaw += 0.6
	await _shoot("character")
	player.toggle_outside()
	if absf(player.eye_height() - tall) > 0.05:
		return "Персонаж не встал: глаза на высоте %.2f м" % player.eye_height()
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
	await _pause(3.5)
	for i in 30:
		if _world.clods.get_node("ClodView").multimesh.visible_instance_count > 0:
			break
		await physics_frame
	await _shoot("dig_pit")
	await _pause(0.5)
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

	# Насыпаем горку на ровном месте и трамбуем: остаётся голая земля, а не трава.
	player.yaw += deg_to_rad(150.0)
	player.pitch = deg_to_rad(-34.0)
	player.bag.add(2 * BuiltoWorld.FILL_PER_CUBIC_METRE)
	for i in 6:
		_touch(0, middle + Vector2(i * 70 - 180, 0), true)
		await _pause(0.05)
		_touch(0, middle + Vector2(i * 70 - 180, 0), false)
		await _pause(0.25)
	await _shoot("clods")
	await _pause(1.0)
	var hill := _find_loose(player.position)
	player.place(hill["position"])
	var jump := root.get_visible_rect().size - Vector2(112.0, 268.0)
	for i in 3:
		_touch(0, jump, true)
		await _pause(0.1)
		_touch(0, jump, false)
		await _pause(0.7)
		if i == 1:
			await _shoot("stomp")
	if _world.terrain.stomp(player.position) != -1:
		return "Три прыжка не утрамбовали кучу"
	await _shoot("tamped")
	return ""


## Пробиваем командами ход в холме и заходим в него: проход должен быть в рост.
func _check_tunnel() -> String:
	var player := _world.player
	var terrain := _world.terrain
	player.active = false
	var start := Vector3(60.0, 0.0, 60.0)
	start.y = terrain.get_surface_height(start.x, start.z)
	player.place(start)
	_world.terrain.set_viewer(start)
	await _pause(2.0)
	# Яма с ровным дном, от неё ход вбок.
	for layer in 11:
		for x: float in [-0.7, 0.0, 0.7]:
			for z: float in [-0.7, 0.0, 0.7]:
				var above := start + Vector3(x, 1.0, z)
				var hit := terrain.aim(above, Vector3.DOWN, 6.0)
				if hit["position"].y > start.y - 2.6:
					terrain.dig(hit["position"], hit["normal"], Vector3.DOWN, start)
		await _pause(0.5)
		_carry_away(start)
	var bottom := Vector3(start.x, _surface_below(start), start.z)
	for i in 26:
		var eyes := bottom + Vector3(i * 0.08, 1.2, 0.0)
		var hit := terrain.aim(eyes, Vector3(1.0, -0.1, 0.0).normalized(), 12.0)
		terrain.dig(hit["position"], hit["normal"], Vector3(1.0, -0.1, 0.0), bottom)
		await _pause(0.5)
		_carry_away(bottom + Vector3(i * 0.12, 0.5, 0.0))
	await _pause(1.0)
	_carry_away(bottom)
	_carry_away(bottom + Vector3(6.0, 0.5, 0.0))
	player.place(Vector3(start.x, _surface_below(start), start.z))
	player.yaw = deg_to_rad(-90.0)
	player.pitch = deg_to_rad(-6.0)
	player.active = true
	await _pause(1.0)
	await _shoot("tunnel_entry")
	var stick := Vector2(160.0, root.get_visible_rect().size.y - 161.0)
	_touch(0, stick, true)
	_drag(0, stick + Vector2(0.0, -100.0), Vector2(0.0, -100.0))
	await _pause(1.4)
	await _shoot("tunnel_inside")
	_touch(0, stick, false)
	var inside := player.position.x - start.x
	print("В тоннеле на %.1f м, рост глаз %.2f м" % [inside, player.eye_height()])
	if inside < 2.5:
		return "В тоннель не вошёл: пройдено %.1f м" % inside
	if player.eye_height() < 1.35:
		return "В проходе пришлось пригнуться до %.2f м" % player.eye_height()
	player.yaw = deg_to_rad(90.0)
	await _pause(0.3)
	await _shoot("tunnel_back")
	return ""


func _check_new_world() -> String:
	_world.open(777)
	if not await _wait_open():
		return "Второй мир не построился"
	await _pause(0.6)
	await _shoot("world_second")
	return ""


func _carry_away(place: Vector3) -> void:
	_world.terrain.collect(place, 5.0, 1 << 40)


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
