extends Node
## Самая первая сцена. В ней нет ни одного чужого имени: назови тут любой класс игры - и движок прочтёт их все до первого кадра, а
## игрок будет смотреть на неподвижную заставку. Сперва «сделано на Godot» (эту картинку движок держит на экране, пока просыпается) и
## живой знак студии, потом картинка игры и живая шкала. Всё это время остальное читают рабочие потоки, поэтому запуск дольше не стал.

const NEXT := "res://src/boot.tscn"
const ALSO: Array[String] = ["res://assets/title.jpg", "res://assets/models/models.res", "res://assets/models/people.res", "res://assets/fonts/BuiltoPixel-Regular.ttf", "res://assets/fonts/BuiltoPixel-Bold.ttf", "res://assets/fonts/Montserrat.ttf", "res://assets/ui/boards.png"]
## Что показать до загрузки, сколько секунд, с каким звуком и кто это рисует. Картинки делает tools/make_studio.gd.
const CARDS: Array = [["res://assets/first.png", 1.3, "", ""], ["res://assets/studio.png", 3.3, "res://assets/audio/studio.ogg", "res://src/ui/studio.gd"]]
const SAVED := "user://options.json"  # как в Options: звать его отсюда нельзя, см. выше
const MELT := 0.35  # одна тает в другую, с
const NOTE := "user://launch.txt"  # сколько чтение заняло в прошлый раз, мс: по нему идёт шкала, пока движок молчит о готовности

var _bar: Control
var _wait: Array[String] = []
var _kept: Array[Resource] = []  # прочитанное держим, пока его не возьмёт игра
var _readers: Array[Thread] = []
var _lock := Mutex.new()
var _next := 0  # что читать следующим
var _ready_n := 0  # сколько прочитано
var _from := 0
var _last := 6000.0
var _cards: Array = []  # [картинка, сколько ей осталось, с, звук]


func _ready() -> void:
	var over := CanvasLayer.new()
	over.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # см. G.sheet
	add_child(over)
	var pic := TextureRect.new()
	pic.texture = load("res://assets/splash.png")
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	over.add_child(pic)
	_bar = (load("res://src/ui/fence.gd") as GDScript).new()
	_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.offset_left = -310.0
	_bar.offset_right = 310.0
	_bar.offset_top = -140.0
	_bar.offset_bottom = -48.0
	over.add_child(_bar)
	# Верхняя картинка показывается первой. Прогоны и повторный вход из игры ждать их не должны.
	var auto := OS.get_cmdline_user_args().has("--auto") or OS.get_cmdline_user_args().has("--menu")
	for i in range(CARDS.size() - 1, -1, -1):
		if auto or not ResourceLoader.exists(CARDS[i][0]):
			continue
		var card: Control
		if CARDS[i][3] != "":
			card = (load(CARDS[i][3]) as GDScript).new()
		else:
			var still := TextureRect.new()
			still.texture = load(CARDS[i][0])
			still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			card = still
		over.add_child(card)
		_cards.push_front([card, float(CARDS[i][1]), CARDS[i][2]])
	if FileAccess.file_exists(NOTE):
		_last = clampf(FileAccess.get_file_as_string(NOTE).to_float(), 500.0, 60000.0)
	get_tree().root.add_child.call_deferred((load("res://src/core/crash.gd") as GDScript).new())
	if OS.get_cmdline_user_args().has("--clock"):
		add_sibling.call_deferred((load("res://tests/clock.gd") as GDScript).new())
	_from = Time.get_ticks_msec()
	# Чтение начинается со второго кадра: первый уже должен быть на экране.
	await get_tree().process_frame
	await get_tree().process_frame
	var list: Array[String] = [NEXT]
	list.append_array(ALSO)
	for d: String in ["res://assets/tex", "res://shaders"]:
		for f in ResourceLoader.list_directory(d):
			if f.get_extension() in ["png", "gdshader"]:
				list.append(d + "/" + f)
	for p in list:
		if ResourceLoader.exists(p):
			_wait.append(p)
	_kept.resize(_wait.size())
	# Свои потоки, а не load_threaded_request: у движка чтение мог бы взять поток отрисовки, и шкала замерла бы.
	# Без экрана читает один: запасной рисовальщик движка не терпит, когда сетки заводят сразу несколько потоков.
	for i in 1 if DisplayServer.get_name() == "headless" else clampi(OS.get_processor_count() - 1, 1, 4):
		var t := Thread.new()
		t.start(_read)
		_readers.append(t)
	set_process(true)


func _read() -> void:
	while true:
		_lock.lock()
		var i := _next
		_next += 1
		_lock.unlock()
		if i >= _wait.size():
			return
		var r := ResourceLoader.load(_wait[i])
		_lock.lock()
		_kept[i] = r
		_ready_n += 1
		_lock.unlock()


## Коснулись экрана - картинка сразу уступает следующей.
func _input(e: InputEvent) -> void:
	if not _cards.is_empty() and (e is InputEventScreenTouch and e.pressed or e is InputEventMouseButton and e.pressed or e is InputEventKey and e.pressed):
		_cards[0][1] = minf(float(_cards[0][1]), MELT)


func _turn(dt: float) -> void:
	if _cards.is_empty():
		return
	var q: Array = _cards[0]
	q[1] = float(q[1]) - minf(dt, 0.1)  # долгий первый кадр картинку не съедает
	if str(q[2]) != "":
		(q[0] as Node).call("begin", _play(str(q[2])))
		q[2] = ""
	(q[0] as CanvasItem).modulate.a = clampf(float(q[1]) / MELT, 0.0, 1.0)
	if float(q[1]) <= 0.0:
		(q[0] as Node).queue_free()
		_cards.pop_front()


## Звук знака доигрывает и тогда, когда картинку уже пролистнули. Громкость - та, что игрок выбрал в настройках.
func _play(path: String) -> AudioStreamPlayer:
	if not ResourceLoader.exists(path):
		return null
	var loud := 0.9
	if FileAccess.file_exists(SAVED):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVED))
		if d is Dictionary:
			loud = float((d as Dictionary).get("sound", loud))
	if loud < 0.01:
		return null
	var a := AudioStreamPlayer.new()
	a.stream = load(path)
	a.volume_db = linear_to_db(loud) - 3.0
	a.finished.connect(a.queue_free)
	get_tree().root.add_child(a)
	a.play()
	return a


func _process(dt: float) -> void:
	_turn(dt)
	if _readers.is_empty():
		return
	_lock.lock()
	var ready_ := _ready_n
	_lock.unlock()
	var t := float(Time.get_ticks_msec() - _from)
	# Половина шкалы - по прочитанному, половина - по времени прошлого запуска: ровно, а не быстро вначале и ползком в конце.
	_bar.set("value", 0.97 * (0.5 * ready_ / _wait.size() + 0.5 * minf(t / _last, 1.0)))
	if ready_ < _wait.size() or not _cards.is_empty():
		return
	for r in _readers:
		r.wait_to_finish()
	_readers.clear()
	_wait.clear()
	var f := FileAccess.open(NOTE, FileAccess.WRITE)
	if f:
		f.store_string(str(Time.get_ticks_msec() - _from))
	_bar.set("value", 1.0)
	_enter()


func _enter() -> void:
	var b := (_kept[0] as PackedScene).instantiate()
	b.set("kept", _kept)
	get_tree().root.add_child(b)
	await get_tree().process_frame
	await get_tree().process_frame
	queue_free()
