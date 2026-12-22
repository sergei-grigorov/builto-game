extends SceneTree
## Проверка сборки: открывает первый экран, сверяет ядро и сохраняет снимок.
## Запуск: godot --path game --script res://tools/check_boot.gd -- <путь к png>

const BOOT_SCENE := "res://src/boot/boot.tscn"
const SETTLE_FRAMES := 10


func _initialize() -> void:
	_run()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1:
		_finish("Нужен один аргумент: путь к снимку")
		return
	var scene: PackedScene = load(BOOT_SCENE)
	if scene == null:
		_finish("Первый экран не загрузился")
		return
	var boot := scene.instantiate()
	root.add_child(boot)
	for frame in SETTLE_FRAMES:
		await process_frame
	await RenderingServer.frame_post_draw

	var error := root.get_texture().get_image().save_png(arguments[0])
	if error != OK:
		_finish("Снимок не сохранился: %s" % error_string(error))
		return
	var core: String = boot.core_version()
	var game: String = boot.game_version()
	if core != game:
		_finish("Версия ядра «%s» не совпала с версией игры «%s»" % [core, game])
		return
	_finish("")


func _finish(problem: String) -> void:
	if problem.is_empty():
		print("Первый экран в порядке")
		quit(0)
	else:
		printerr(problem)
		quit(1)
