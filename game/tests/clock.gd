extends Node
## Часы запуска: через сколько первая картинка, шкала, меню и мир, и самые долгие кадры на каждом отрезке.
## Запуск: ... -- --clock. Мир новый, дважды: второй раз всё уже читано. Со словом save второй раз открывают записанный мир.

var _last := 0
var _part := "до меню"
var _from := 0
var _long := {}
var _lines: Array[String] = []
var _laps: GDScript = null  # кто занял долгий кадр
var _slow: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100000
	_from = 0
	_last = Time.get_ticks_msec()
	print("ЧАСЫ первая сцена на %d мс" % _last)
	_go.call_deferred()


func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec()
	if _last > 0:
		(_long.get_or_add(_part, []) as Array).append(t - _last)
		if _laps:
			var q: Array = _laps.take()
			if t - _last > 50:
				_slow.append([float(t - _last), q])
	_last = t


func _end(next: String) -> void:
	var q: Array = _long.get(_part, [0])
	q.sort()
	var now := Time.get_ticks_msec()
	print("ЧАСЫ %s: %d мс, кадров %d, самые долгие %s, дольше 50 мс %d" % [_part, now - _from, q.size(), str(q.slice(-5)), q.filter(func(e: int) -> bool: return e > 50).size()])
	if _laps and not _slow.is_empty():
		_laps.told(_part, _slow, 6)
	_slow = []
	_part = next
	_from = now


func _boot() -> Node:
	for n in get_tree().root.get_children():
		if n.has_method("_play"):
			return n
	return null


func _go() -> void:
	while _boot() == null or _boot().get("_ui") == null:
		await get_tree().process_frame
	_end("меню")
	var g: GDScript = load("res://src/core/g.gd")  # имён игры тут нет, иначе часы сами задержали бы первый кадр
	_laps = load("res://src/core/laps.gd")
	_laps.set("on", true)
	var saver: GDScript = load("res://src/core/saver.gd")
	var kept := OS.get_cmdline_user_args().has("save")
	var dir: String = saver.create("Часы", 7) if kept else ""
	for i in 2:
		var b := _boot()
		b._play({"dir": dir, "name": "Часы", "seed": 7 if kept else 7 + i, "v": saver.get_script_constant_map().NEW_WORLD})
		_end("загрузка мира %d" % (i + 1))
		while b._game == null or not is_instance_valid(b._game) or g.get("player") == null or not g.get("player").active:
			await get_tree().process_frame
		_end("первые 5 с")
		await get_tree().create_timer(5.0).timeout
		_end("выход")
		(load("res://src/core/warm.gd") as GDScript).audit()
		if kept:
			(g.get("saver") as Object).call("save")
		b._back()
		while b._ui == null:
			await get_tree().process_frame
		await get_tree().create_timer(2.0).timeout
		_end("меню снова")
	get_tree().quit()
