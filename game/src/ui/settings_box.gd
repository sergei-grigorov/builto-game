class_name SettingsBox
extends VBoxContainer
## Настройки по вкладкам: картинка, игра, звук, язык. Работают сразу. Внизу картинки - показатели для отчёта.

signal relang  # язык сменился: окно вокруг пора собрать заново

const ROW := 46

static var tab := "view"

var _tabs: HBoxContainer
var _box: VBoxContainer
var _stats: Label
var _tick := 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_vertical = SIZE_EXPAND_FILL
	add_child(Kit.label(Lang.t("Настройки"), 22, Kit.IV, true))
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	add_child(_tabs)
	var s := Kit.scroll()  # на низком экране или с крупным шрифтом окно листается
	s.size_flags_vertical = SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, ROW * 8)
	add_child(s)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 6)
	s.add_child(_box)
	_show()


func _show() -> void:
	Kit.clear(_tabs)
	Kit.clear(_box)
	_stats = null
	for q: Array in [["view", Lang.t("Картинка")], ["play", Lang.t("Игра")], ["sound", Lang.t("Звук")], ["lang", Lang.t("Язык") if Lang.code == "en" else Lang.t("Язык") + " · Language"]]:
		var b := Kit.button(q[1], func() -> void:
			tab = q[0]
			_show(), tab == q[0])
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		_tabs.add_child(b)
	match tab:
		"view":
			_pick(Lang.t("Качество"), "quality", [[Lang.t("Легко"), 0], [Lang.t("Средне"), 1], [Lang.t("Красиво"), 2]])
			_pick(Lang.t("Чёткость"), "scale", [[Lang.t("Сама"), 0.0], ["75%", 0.75], ["90%", 0.9], ["100%", 1.0]])
			_pick(Lang.t("Трава"), "grass", [[Lang.t("Нет"), 0], [Lang.t("Мало"), 1], [Lang.t("Средне"), 2], [Lang.t("Густо"), 3]])
			_pick(Lang.t("Кадры"), "fps", [["30", 30], ["60", 60]])
			_pick(Lang.t("Тени"), "shadows", [[Lang.t("Нет"), false], [Lang.t("Есть"), true]])
			_pick(Lang.t("Контуры"), "ink", [[Lang.t("Нет"), false], [Lang.t("Есть"), true]])
			_stats = Kit.wrap("", 12, Color(Kit.IV, 0.75))
			_box.add_child(_stats)
			_tick = 0.0
		"play":
			_slide(Lang.t("Чувствительность"), "sens", 0.4, 2.2)
			_pick(Lang.t("Касание мира"), "tap", [[Lang.t("Ничего"), false], [Lang.t("Действие"), true]])
			_pick(Lang.t("Подсказки"), "tips", [[Lang.t("Нет"), false], [Lang.t("Есть"), true]])
			_pick(Lang.t("Показатели в игре"), "stats", [[Lang.t("Нет"), false], [Lang.t("Есть"), true]])
		"sound":
			_slide(Lang.t("Звуки"), "sound", 0.0, 1.0)
			_slide(Lang.t("Музыка"), "music", 0.0, 1.0)
		"lang":
			_langs()


## Язык включается, как коснёшься, и запоминается.
func _langs() -> void:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	_box.add_child(g)
	var all: Array[Button] = []
	for q: Array in Lang.all():
		var b := Kit.button(q[1], func() -> void: pass, q[0] == Lang.code)
		all.append(b)
		b.pressed.connect(func() -> void:
			for x in all:
				Kit.mark(x, x == b)  # кнопка отзывается сразу, слова сменятся через миг
			var here := is_inside_tree()
			await Options.speak(q[0])
			if here and is_inside_tree() and G.opt.lang == q[0]:
				relang.emit())
		b.custom_minimum_size = Vector2(0, 50)
		b.add_theme_font_size_override("font_size", 18)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		g.add_child(b)


func _process(dt: float) -> void:
	_tick -= dt
	if _tick < 0.0 and _stats:
		_tick = 0.5
		_stats.text = Options.stats()


func _row(name: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_box.add_child(h)
	var l := Kit.label(name, 17)
	l.custom_minimum_size = Vector2(206, 0)
	h.add_child(l)
	return h


func _pick(name: String, key: String, opts: Array) -> void:
	var h := _row(name)
	var bs: Array[Button] = []
	for q: Array in opts:
		var b := Kit.button(q[0], func() -> void:
			G.opt[key] = q[1]
			Options.apply()
			Options.save()
			for i in bs.size():
				_mark(bs[i], opts[i][1] == q[1]))
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		_mark(b, G.opt.get(key) == q[1])
		bs.append(b)
		h.add_child(b)


func _mark(b: Button, on: bool) -> void:
	Kit.mark(b, on, 8)


func _slide(name: String, key: String, lo: float, hi: float) -> void:
	var h := _row(name)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.02
	s.value = G.opt.get(key, 1.0)
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(0, 40)
	s.value_changed.connect(func(v: float) -> void:
		G.opt[key] = v
		Options.apply())
	s.drag_ended.connect(func(_c: bool) -> void: Options.save())
	h.add_child(s)
