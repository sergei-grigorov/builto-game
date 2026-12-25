class_name RobScreen
extends Control
## «Или отдавай всё, или убьём»: чем ответить. Время идёт: полоска кончится - решат сами.

var row: Grudge.Row
var _say: Label
var _acts: VBoxContainer
var _bar: Control
var _tried := false


func _ready() -> void:
	var q := row.lead()
	_frame(Lang.t("%s и ещё %d") % [q.pname, row.ready().size() - 1] if q else "", Lang.t("деревня %s, все с оружием") % row.v.name, row.said, func() -> float: return row.left / Grudge.SILENCE)
	_menu()


## Панель: кто говорит, что, сколько времени на ответ (0..1), и место под кнопки.
func _frame(who: String, about: String, said: String, left: Callable) -> void:
	var p := PanelContainer.new()
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = 50
	p.offset_right = 850
	p.offset_top = -330
	p.offset_bottom = 330
	p.grow_vertical = GROW_DIRECTION_BOTH
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(Kit.label(who, 26, Kit.IV, true))
	v.add_child(Kit.label(about, 16, Color(Kit.IV, 0.7)))
	_say = Kit.wrap(said, 20, Kit.BAD)
	v.add_child(_say)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(0, 14)
	_bar.draw.connect(func() -> void: Kit.gauge(_bar, Rect2(Vector2.ZERO, _bar.size), left.call(), Kit.RED if left.call() < 0.3 else Kit.AC))
	v.add_child(_bar)
	var sc := Kit.scroll()
	v.add_child(sc)
	_acts = VBoxContainer.new()
	_acts.size_flags_horizontal = SIZE_EXPAND_FILL
	_acts.add_theme_constant_override("separation", 8)
	sc.add_child(_acts)


func _menu() -> void:
	Kit.clear(_acts)
	_tried = row.tried
	_choice(Lang.t("Отдать всё"), Lang.t("Рюкзак и пояс. Уйдут и несколько дней не тронут"), row.give_all)
	var pay := Grudge.portion(row.share())
	if not pay.is_empty():
		var names := pay.slice(0, 4).map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]])
		if pay.size() > 4:
			names.append(Lang.t("и ещё вещей: %d") % (pay.size() - 4))
		_choice(Lang.t("Откупиться"), ", ".join(names), row.pay, true)
	if not row.tried:
		_choice(Lang.t("Уболтать"), Lang.up(row.hope()), row.persuade)
	var pals := Grudge.power()
	_choice(Lang.t("Отказаться"), Lang.t("Будет драка, свои вступятся") if pals > 0.0 else Lang.t("Будет драка. Их %d, ты один") % row.ready().size(), row.refuse)
	_choice(Lang.t("Бежать"), Lang.t("Погонятся, но недалеко"), row.flee)


## Крупная кнопка в две строки: что сделать и чем кончится. Длинное переносится, кнопка растёт.
func _choice(what: String, about: String, fn: Callable, main := false) -> void:
	var b := Kit.button("", fn, main)
	b.mouse_filter = MOUSE_FILTER_PASS
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for s: String in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, 18)
	for s: String in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + s, 8)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	m.add_child(v)
	var t := Kit.wrap(what, 18, Kit.BROWN)
	t.add_theme_font_override("font", Kit.font(true))
	v.add_child(t)
	v.add_child(Kit.wrap(about, 15, Color(Kit.BROWN, 0.85)))
	for n: Node in [m, v] + v.get_children():
		(n as Control).mouse_filter = MOUSE_FILTER_IGNORE
	var fit := func() -> void: b.custom_minimum_size.y = maxf(64.0, m.get_combined_minimum_size().y)
	m.minimum_size_changed.connect(fit)
	fit.call()
	_acts.add_child(b)


func _process(_dt: float) -> void:
	if row.step != "demand":
		G.hud.close()
		return
	_bar.queue_redraw()
	if row.tried != _tried:
		_say.text = row.said
		_menu()
