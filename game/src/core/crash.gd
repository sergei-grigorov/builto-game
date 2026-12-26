extends Node
## Лог падения. Игра упала или зависла - при следующем запуске то, что от неё осталось, само ложится в буфер обмена, и его можно
## вставить в чат. Никуда не отправляется. Живёт с первой сцены (launch.gd), поэтому не называет ни одного класса игры.

const MARK := "user://alive.txt"  # есть, пока игра на экране: осталась от прошлого запуска - значит, вышли не сами
const KEPT := "user://crash.txt"
const MOST := 60000  # больше буфер обмена Андроида может не взять

signal told

var text := ""  # лог прошлого падения; меню скажет о нём, см. boot.gd
var _was := {}
var _reader: Thread
var _now := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "Crash"
	if OS.get_cmdline_user_args().has("--auto"):
		return
	if FileAccess.file_exists(MARK):
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(MARK))
		_was = old if old is Dictionary else {}
	_now = {"pid": OS.get_process_id(), "version": str(ProjectSettings.get_setting("application/config/version")), "from": Time.get_datetime_string_from_system(false, true), "began": Time.get_unix_time_from_system(), "shown": true, "where": "заставка"}
	_mark()
	if _was.is_empty():
		return
	var why := _reasons()
	if _fell(why):
		# Журнал телефона читается долго: заставку он держать не должен.
		_reader = Thread.new()  # не общий поток движка: его мог бы взять поток отрисовки, см. Mill
		_reader.start(func() -> void: _told.call_deferred(_gather(why)))


## Где игрок и что вокруг: в лог попадёт последнее.
func at(where: String) -> void:
	if _now.is_empty():
		return
	_now.where = where
	_now.last = Time.get_datetime_string_from_system(false, true)
	_mark()


## Вышли сами: рассказывать нечего.
func bye() -> void:
	_now = {}
	if FileAccess.file_exists(MARK):
		DirAccess.remove_absolute(MARK)


func _exit_tree() -> void:
	if _reader:
		_reader.wait_to_finish()
	if not _now.is_empty():
		bye()


func _notification(what: int) -> void:
	# Свёрнутую игру телефон закрывает сам, и это не падение.
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED] and not _now.is_empty():
		_now.shown = what == NOTIFICATION_APPLICATION_RESUMED
		_mark()


func _mark() -> void:
	var f := FileAccess.open(MARK, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_now))


## Что о конце прошлого запуска знает сам Андроид (с 11-го): падение, зависание, нехватка памяти.
func _reasons() -> String:
	if not Engine.has_singleton("AndroidRuntime"):
		return ""
	var app: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if app == null:
		return ""
	var keeper: Variant = app.getSystemService("activity")
	if keeper == null or not (keeper as JavaObject).has_java_method("getHistoricalProcessExitReasons"):
		return ""
	var list: Variant = keeper.getHistoricalProcessExitReasons(str(app.getPackageName()), int(_was.get("pid", 0)), 1)
	return str(list.toString()) if list != null else ""


func _fell(why: String) -> bool:
	var r := RegEx.create_from_string("reason=(\\d+)").search(why)
	var code := int(r.get_string(1)) if r else 0
	if code in [4, 5, 6, 7]:
		return true  # упала, упала в движке, зависла, не запустилась
	return bool(_was.get("shown", false)) and not code in [1, 10, 11]  # вышла сама, закрыта или остановлена рукой


func _gather(why: String) -> String:
	var gone := int(_was.get("pid", 0))
	var out: Array[String] = ["Builto %s: лог падения" % _was.get("version", "?")]
	out.append("%s, Андроид %s, %s, отрисовка: %s" % [OS.get_model_name(), OS.get_version(), RenderingServer.get_video_adapter_name(), ["в общем потоке", "в общем потоке", "в своём потоке"][clampi(int(ProjectSettings.get_setting_with_override("rendering/driver/threads/thread_model")), 0, 2)]])
	out.append("запуск %s, последняя отметка %s, на экране: %s" % [_was.get("from", "?"), _was.get("last", "?"), "да" if _was.get("shown", false) else "нет"])
	out.append("где: %s" % _was.get("where", "?"))
	if why != "":
		out.append("конец по словам Андроида: " + why)
	var phone := _phone(gone)
	if not phone.is_empty():
		out.append("\n--- журнал телефона")
		out.append_array(phone)
	var own := _own()
	if not own.is_empty():
		out.append("\n--- журнал игры, конец")
		out.append_array(own)
	return "\n".join(out).left(MOST)


## Свой кусок журнала телефона: чужого приложению не показывают. Сам след падения пишет отдельный процесс, у него другой номер.
func _phone(gone: int) -> Array[String]:
	var out: Array[String] = []
	if OS.get_name() != "Android":
		return out
	var got := []
	OS.execute("logcat", ["-d", "-v", "threadtime", "-t", "6000"], got)
	var trace: Array[String] = []
	var tail: Array[String] = []
	var met := false
	for l: String in str(got[0] if not got.is_empty() else "").split("\n"):
		var w := l.split(" ", false)
		if w.size() < 6 or not w[2].is_valid_int():
			continue
		var mine := int(w[2]) == gone
		met = met or mine
		if not met:
			continue
		if w[5].trim_suffix(":") in ["DEBUG", "libc", "AndroidRuntime"] and int(w[2]) != OS.get_process_id():
			trace.append(l)
		elif mine:
			tail.append(l)
	out.append_array(trace.slice(0, 160))
	out.append_array(tail.slice(-120))
	return out


## Журнал движка за прошлый запуск: новый запуск откладывает его под именем с датой.
func _own() -> Array[String]:
	var out: Array[String] = []
	var list := Array(DirAccess.get_files_at("user://logs")).filter(func(f: String) -> bool: return f.ends_with(".log") and f != "godot.log")
	list.sort()
	if list.is_empty():
		return out
	for l in FileAccess.get_file_as_string("user://logs/" + str(list.back())).strip_edges().split("\n").slice(-160):
		out.append(l.left(400))
	return out


func _told(t: String) -> void:
	_reader.wait_to_finish()
	_reader = null
	text = t
	var f := FileAccess.open(KEPT, FileAccess.WRITE)
	if f:
		f.store_string(t)
	copy()
	told.emit()


func copy() -> void:
	DisplayServer.clipboard_set(text)
