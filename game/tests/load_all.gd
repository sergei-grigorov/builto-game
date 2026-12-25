extends SceneTree
## Загружает все скрипты и шейдеры: ловит ошибки разбора без запуска игры.


func _initialize() -> void:
	var bad := 0
	for f in _list("res://src") + _list("res://tests"):
		var s := load(f) as GDScript
		if s == null or not s.can_instantiate():
			print("BAD ", f)
			bad += 1
	# Сломанный шейдер не роняет ничего, просто вещь рисуется чёрной: у такого не видно ни одной настройки.
	for f in DirAccess.get_files_at("res://shaders"):
		if f.ends_with(".gdshader"):
			var s := load("res://shaders/" + f) as Shader
			if s == null or s.code.contains("\nuniform ") and s.get_shader_uniform_list().is_empty():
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
