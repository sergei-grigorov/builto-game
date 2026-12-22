extends Control
## Первый экран: проверяет, что ядро на C++ загрузилось и подходит к игре, и открывает мир.
## Если с ядром беда, остаётся на месте и показывает, какая.

const CORE_CLASS := &"BuiltoCoreInfo"
const WORLD_SCENE := "res://src/world/world.tscn"

@onready var _version_label: Label = %VersionLabel
@onready var _core_label: Label = %CoreLabel
@onready var _device_label: Label = %DeviceLabel


func _ready() -> void:
	_version_label.text = "Версия %s" % game_version()
	_core_label.text = _describe_core()
	_device_label.text = _describe_device()
	if core_version() == game_version():
		get_tree().change_scene_to_file.call_deferred(WORLD_SCENE)


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version"))


## Версия ядра или пустая строка, если библиотека не загрузилась.
static func core_version() -> String:
	if not ClassDB.class_exists(CORE_CLASS):
		return ""
	return str(ClassDB.class_call_static(CORE_CLASS, &"get_version"))


func _describe_core() -> String:
	var version := core_version()
	if version.is_empty():
		return "Ядро не загрузилось"
	if version != game_version():
		return "Ядро %s не подходит к игре" % version
	return "Ядро работает"


func _describe_device() -> String:
	return (
		"%s, %s"
		% [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method()]
	)
