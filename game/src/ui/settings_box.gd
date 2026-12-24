class_name SettingsBox
extends VBoxContainer
## Настройки: картинка, управление, звук. Работают сразу. Справа вверху - показатели для отчёта.

var _stats: Label
var _tick := 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	add_child(top)
	top.add_child(Kit.label(Lang.t("Настройки"), 22, Kit.IV, true))
	top.add_child(Kit.spacer())
	_stats = Kit.label("", 12, Color(Kit.IV, 0.75))
	_stats.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(_stats)
	_pick(Lang.t("Качество"), "quality", [[Lang.t("Легко"), 0], [Lang.t("Средне"), 1], [Lang.t("Красиво"), 2]])
	_pick(Lang.t("Чёткость"), "scale", [[Lang.t("Сама"), 0.0], ["75%", 0.75], ["90%", 0.9], ["100%", 1.0]])
	_pick(Lang.t("Трава"), "grass", [[Lang.t("Нет"), 0], [Lang.t("Мало"), 1], [Lang.t("Средне"), 2], [Lang.t("Густо"), 3]])
	_pick(Lang.t("Кадры"), "fps", [["30", 30], ["60", 60]])
	_pick(Lang.t("Тени"), "shadows", [[Lang.t("Нет"), false], [Lang.t("Есть"), true]])
	_pick(Lang.t("Контуры"), "ink", [[Lang.t("Нет"), false], [Lang.t("Есть"), true]])
	_pick(Lang.t("Показатели в игре"), "stats", [[Lang.t("Нет"), false], [Lang.t("Есть"), true]])
	_pick(Lang.t("Подсказки"), "tips", [[Lang.t("Нет"), false], [Lang.t("Есть"), true]])
	_pick(Lang.t("Касание мира"), "tap", [[Lang.t("Ничего"), false], [Lang.t("Действие"), true]])
	_slide(Lang.t("Чувствительность"), "sens", 0.4, 2.2)
	_slide(Lang.t("Звуки"), "sound", 0.0, 1.0)
	_slide(Lang.t("Музыка"), "music", 0.0, 1.0)
	_langs()


## Язык: стрелки листают список. Надписи читаются при запуске, поэтому новый включится в следующий раз.
func _langs() -> void:
	var h := _row(Lang.t("Язык") + ("" if Lang.code == "en" else " · Language"))
	var all := Lang.all()
	var now := str(G.opt.get("lang", ""))
	var at := [0]
	for i in all.size():
		if all[i][0] == (now if now != "" else Lang.code):
			at[0] = i
	var name := Kit.label(str(all[at[0]][1]), 18, Kit.AC, true)
	name.size_flags_horizontal = SIZE_EXPAND_FILL
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var note := Kit.wrap("", 15, Kit.AC)
	note.visible = false
	var turn := func(d: int) -> void:
		at[0] = posmod(at[0] + d, all.size())
		G.opt.lang = all[at[0]][0]
		Options.save()
		name.text = str(all[at[0]][1])
		note.visible = G.opt.lang != Lang.code
		note.text = Lang.t("Язык сменится, когда закроешь игру и откроешь снова")
	for d: int in [-1, 1]:
		var b := Kit.button("<" if d < 0 else ">", turn.bind(d))
		b.custom_minimum_size = Vector2(64, 40)
		h.add_child(b)
		if d < 0:
			h.add_child(name)
	add_child(note)


func _process(dt: float) -> void:
	_tick -= dt
	if _tick < 0.0:
		_tick = 0.5
		_stats.text = Options.stats()


func _row(name: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	add_child(h)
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
