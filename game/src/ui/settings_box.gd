class_name SettingsBox
extends VBoxContainer
## Настройки: картинка, управление, звук. Работают сразу.


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	add_child(Kit.label("Настройки", 22, Kit.IV, true))
	_pick("Качество", "quality", [["Легко", 0], ["Средне", 1], ["Красиво", 2]])
	_pick("Чёткость", "scale", [["Сама", 0.0], ["50%", 0.5], ["75%", 0.75], ["100%", 1.0]])
	_pick("Трава", "grass", [["Нет", 0], ["Мало", 1], ["Средне", 2], ["Густо", 3]])
	_pick("Кадры", "fps", [["30", 30], ["60", 60]])
	_pick("Тени", "shadows", [["Нет", false], ["Есть", true]])
	_pick("Подсказки", "tips", [["Нет", false], ["Есть", true]])
	_pick("Касание мира", "tap", [["Ничего", false], ["Действие", true]])
	_slide("Чувствительность", "sens", 0.4, 2.2)
	_slide("Звуки", "sound", 0.0, 1.0)
	_slide("Музыка", "music", 0.0, 1.0)


func _row(name: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	add_child(h)
	var l := Kit.label(name, 17)
	l.custom_minimum_size = Vector2(170, 0)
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
	b.add_theme_stylebox_override("normal", Kit.box(Kit.AC if on else Color(1, 1, 1, 0.10), 13, 8))
	b.add_theme_color_override("font_color", Kit.INK if on else Kit.IV)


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
