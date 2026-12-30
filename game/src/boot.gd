extends Node
## Вход в игру: список миров, новый мир с сидом, настройки.

var _ui: CanvasLayer
var _root: Control
var _game: Game
var _world := ""
var _ready_art := false
var art := 0.0  # сколько моделей готово, 0..1
var kept: Array[Resource] = []  # прочитано заранее, см. launch.gd
var _leaving: Game  # мир, из которого вышли: ещё разбирается
var _touched := -1000  # когда последний раз касались экрана, мс


func _ready() -> void:
	G.tree = get_tree()
	get_tree().quit_on_go_back = false
	Options.load_all()
	var watch := Timer.new()
	watch.wait_time = 5.0
	watch.autostart = true
	watch.process_mode = Node.PROCESS_MODE_ALWAYS
	watch.timeout.connect(_mark)
	add_child(watch)
	var a := OS.get_cmdline_user_args()
	var steps: Array[Callable] = [Items.setup, Recipes.setup]
	if a.has("--auto"):
		steps.append_array(G.art_steps())
		for f in steps:
			f.call()
	else:
		# Меню уже на экране и живое, а модели лепятся под ним понемногу. Нажали «Играть» раньше - дощечка дождётся.
		_menu()
		await get_tree().process_frame
		steps.append_array(G.art_steps())
		steps.append_array(Warm.paints())
		steps.append(func() -> void: Kit.loading(" ").free())  # буквы и дощечки готовы заранее
		for q: Array in Lang.all():
			steps.append(_ink.bind(str(q[1])))
		var until := Time.get_ticks_usec() + 14000
		for i in steps.size():
			# Палец на экране или только что был: ответить ему важнее, модели подождут.
			while _ui and Time.get_ticks_msec() - _touched < 400:
				await get_tree().process_frame
				until = Time.get_ticks_usec() + 8000
			steps[i].call()
			art = float(i + 1) / steps.size()
			if Time.get_ticks_usec() > until:
				await get_tree().process_frame
				until = Time.get_ticks_usec() + (8000 if _ui else 30000)  # меню отвечает пальцу, а под дощечкой спешим
	Options.apply()
	G.job(Dinghy.warm, true, Vector3.INF, true)
	kept.clear()
	if _well:
		_well.queue_free()
		_well = null
	_ready_art = true
	if a.has("--auto"):
		add_child((load("res://tests/auto.gd") as GDScript).new())
		return
	if a.has("--menu"):
		add_child((load("res://tests/menu.gd") as GDScript).new())


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventMouseButton:
		_touched = Time.get_ticks_msec()


var _well: CanvasLayer


## Написать слово за краем экрана: буквы чужого языка движок рисует при первом показе, и список языков открывался бы с заминкой.
func _ink(word: String) -> void:
	if _well == null:
		_well = G.sheet(1)
		add_child(_well)
	var b := Kit.button(word, func() -> void: pass)
	b.theme = _root.theme if is_instance_valid(_root) else Kit.theme()
	b.add_theme_font_size_override("font_size", 18)
	b.position = Vector2(-4000, 0)
	_well.add_child(b)


func _menu() -> void:
	get_viewport().disable_3d = _game != null or _leaving != null  # за картинкой меню мира не видно, и рисовать его незачем
	_ui = G.sheet(1)
	add_child(_ui)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = Kit.theme()
	_ui.add_child(_root)
	var bg := TextureRect.new()
	if ResourceLoader.exists("res://assets/title.jpg"):
		bg.texture = load("res://assets/title.jpg")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_root.add_child(bg)
	_home()


func _page() -> Control:
	while _root.get_child_count() > 1:
		var c := _root.get_child(1)
		_root.remove_child(c)
		c.queue_free()
	var m := Control.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(m)
	return m


func _panel(m: Control, w: float, right := 0.0) -> VBoxContainer:
	var p := PanelContainer.new()
	p.anchor_bottom = 1.0
	p.offset_left = 70 + right
	p.offset_right = 70 + right + w
	p.offset_top = 40
	p.offset_bottom = -40
	m.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	return v


func _home() -> void:
	var m := _page()
	var v := _panel(m, 430)
	v.add_child(Kit.label("Builto", 64, Kit.IV, true))
	v.add_child(Kit.wrap(Lang.t("Мир, в котором всё сделано руками"), 17, Color(Kit.IV, 0.75)))
	var fell := _crash()
	if fell and fell.text == "" and _root:
		var page := m.get_instance_id()  # журнал телефона дочитан уже при открытом меню
		fell.told.connect(func() -> void:
			if is_instance_id_valid(page) and _ui:
				_home(), CONNECT_ONE_SHOT)
	elif fell:
		v.add_child(Kit.wrap(Lang.t("В прошлый раз игра упала. Лог падения уже в буфере обмена: вставь его в чат."), 17, Color("ffd68a")))
		v.add_child(Kit.button(Lang.t("Скопировать ещё раз"), fell.copy))
	v.add_child(Kit.spacer())
	var ws := Saver.worlds()
	if not ws.is_empty():
		v.add_child(Kit.button(Lang.t("Продолжить: ") + str(ws[0].name), func() -> void: _play(ws[0]), true))
		v.add_child(Kit.button(Lang.t("Мои миры"), _worlds))
	v.add_child(Kit.button(Lang.t("Новый мир"), _new, ws.is_empty()))
	v.add_child(Kit.button(Lang.t("Настройки"), _settings))
	v.add_child(Kit.button(Lang.t("Выйти"), func() -> void:
		_page()
		_ui.queue_free()
		G.bye()))
	v.add_child(Kit.label(str(ProjectSettings.get_setting("application/config/version")), 18, Color(Kit.IV, 0.45)))


func _crash() -> Node:
	return get_node_or_null("/root/Crash")


## Раз в несколько секунд - где мы: если игра упадёт, это будет последним, что о ней известно.
func _mark() -> void:
	var c := _crash()
	if c == null:
		return
	if _game == null:
		c.at("меню")
	elif G.player == null or not G.player.active:
		c.at("загрузка мира %s" % _world)
	else:
		var p := G.player.global_position
		c.at("в мире, место %d %d %d, %s, %d к/с, вещей %d" % [p.x, p.y, p.z, "на судне" if G.player.deck else "на суше", Engine.get_frames_per_second(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


func _settings() -> void:
	var s := _panel(_page(), 660)
	var box := SettingsBox.new()
	box.relang.connect(_settings)
	s.add_child(box)
	s.add_child(Kit.button(Lang.t("Назад"), _home))


func _worlds() -> void:
	var v := _panel(_page(), 760)
	v.add_child(Kit.label(Lang.t("Мои миры"), 28, Kit.IV, true))
	var s := Kit.scroll()
	v.add_child(s)
	var l := VBoxContainer.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_constant_override("separation", 10)
	s.add_child(l)
	for w in Saver.worlds():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		l.add_child(h)
		var t := TextureRect.new()
		t.custom_minimum_size = Vector2(160, 74)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_shot(t, str(w.dir), int(w.get("at", 0)))
		h.add_child(t)
		var b := Kit.button(Lang.t("%s\nдень %d, сид %d") % [w.name, int(w.get("day", 1)), int(w.seed)], _play.bind(w))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 74)
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(b)
		var x := Kit.button(Lang.t("Удалить"), func() -> void: pass)
		x.pressed.connect(func() -> void:
			if x.text == Lang.t("Точно?"):
				Saver.erase(w.dir)
				h.queue_free()  # только своя строка: список на месте и не прыгает к началу
			else:
				x.text = Lang.t("Точно?"))
		x.custom_minimum_size = Vector2(120, 74)
		h.add_child(x)
	v.add_child(Kit.button(Lang.t("Назад"), _home))


var _shots: Dictionary = {}  # папка мира и время сохранения -> снимок


## Снимок мира в списке. Читает его рабочий поток: с десятком миров список открывался бы полсекунды.
func _shot(t: TextureRect, dir: String, at: int) -> void:
	var key := "%s:%d" % [dir, at]
	if _shots.has(key):
		t.texture = _shots[key]
		return
	var f := "%s/%s/shot.jpg" % [Saver.DIR, dir]
	var id := t.get_instance_id()
	G.job(func() -> void:
		var im := Image.load_from_file(f) if FileAccess.file_exists(f) else null
		if im == null:
			return
		im.resize(320, maxi(1, 320 * im.get_height() / im.get_width()), Image.INTERPOLATE_BILINEAR)
		(func() -> void:
			_shots[key] = ImageTexture.create_from_image(im)
			if is_instance_id_valid(id):
				(instance_from_id(id) as TextureRect).texture = _shots[key]).call_deferred(), false, Vector3.INF, false)


func _new() -> void:
	var v := _panel(_page(), 560)
	v.add_child(Kit.label(Lang.t("Новый мир"), 28, Kit.IV, true))
	v.add_child(Kit.label(Lang.t("Название"), 16, Color(Kit.IV, 0.7)))
	var n := LineEdit.new()
	n.text = [Lang.t("Тихая долина"), Lang.t("Новый берег"), Lang.t("Дальний край"), Lang.t("Зелёные холмы"), Lang.t("Старый лес"), Lang.t("Первый день")][randi() % 6]
	n.max_length = 24
	n.custom_minimum_size = Vector2(0, 56)
	v.add_child(n)
	v.add_child(Kit.label(Lang.t("Сид: число или любое слово. Пусто - случайный мир"), 16, Color(Kit.IV, 0.7)))
	var s := LineEdit.new()
	s.placeholder_text = Lang.t("случайный")
	s.max_length = 24
	s.custom_minimum_size = Vector2(0, 56)
	v.add_child(s)
	v.add_child(Kit.spacer())
	v.add_child(Kit.button(Lang.t("Начать"), func() -> void:
		var t := s.text.strip_edges()
		var seed_v := randi() % 1000000000 if t == "" else t.to_int() if t.is_valid_int() else absi(t.hash()) % 1000000000
		seed_v = absi(seed_v) % 2000000000
		var nm := n.text.strip_edges() if n.text.strip_edges() != "" else Lang.t("Мир")
		var d := Saver.create(nm, seed_v)
		_play({"dir": d, "name": nm, "seed": seed_v, "v": Saver.NEW_WORLD}), true))
	v.add_child(Kit.button(Lang.t("Назад"), _home))


func _play(w: Dictionary) -> void:
	_world = str(w.name)
	# Экран загрузки - сразу под палец: мир начинает строиться только со следующего кадра.
	var cover := G.sheet(25)
	var board := Kit.loading(w.name)
	cover.add_child(board)
	add_child(cover)
	_ui.queue_free()
	_ui = null
	while _leaving != null:
		_leaving.hurry = true
		await get_tree().process_frame
	get_viewport().disable_3d = false
	var plan: Array[String] = ["сборка", "земля", "сетки", "краски", "лес", "дома", "показ"]
	if Warm.shown:
		plan.erase("сетки")  # за этот запуск уже забраны и показаны
		plan.erase("краски")
	if not _ready_art:
		plan.push_front("модели")
	Pace.begin(str(w.dir) if str(w.dir) != "" else "new", plan)
	var had := art
	while not _ready_art:
		Pace.put("модели", minf(0.99, (art - had) / maxf(0.01, 1.0 - had)))
		(board.get_meta("bar") as Fence).value = Pace.value()
		await get_tree().process_frame
	Pace.put("модели", 1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_game = Game.new()
	_game.board = cover
	add_child(_game)
	_game.left.connect(_back)
	_game.start(w.dir, w.name, int(w.seed), int(w.get("v", 1)))


func _back() -> void:
	_leaving = _game
	_game = null
	_menu()
	await _leaving.dispose(true)
	_leaving = null


func _exit_tree() -> void:
	Mill.close()  # как бы ни закрыли игру, потоки уходят раньше того, чем пользуются


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _ui:
		_home()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_RESUMED:
		RenderingServer.force_sync()  # телефон вот-вот заберёт или вернёт экран: отдельный поток отрисовки должен к этому мигу дорисовать
