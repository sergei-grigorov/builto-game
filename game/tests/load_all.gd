extends SceneTree
## Загружает все скрипты: ловит ошибки разбора без запуска игры.


func _initialize() -> void:
	var bad := 0
	for f in _list("res://src"):
		var s := load(f) as GDScript
		if s == null or not s.can_instantiate():
			print("BAD ", f)
			bad += 1
	print("scripts bad=", bad)
	quit(1 if bad else 0)


func _list(d: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".gd"):
			out.append(d + "/" + f)
	for x in DirAccess.get_directories_at(d):
		out.append_array(_list(d + "/" + x))
	return out
