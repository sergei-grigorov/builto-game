class_name Coats
extends VBoxContainer
## Выбор цветов судна: готовые расцветки, пояс, краска. Один и тот же на верфи, при закладке киля и в приказе перекрасить.
## c.paint - словарь по Draft.COATS, цвет "" - дерево как есть. Каждое нажатие отдаёт новый словарь сигналом changed.

signal changed(paint: Dictionary)

const PALE := Color(0.98, 0.96, 0.90, 0.78)

var paint: Dictionary = {}:
	set(v):
		paint = v.duplicate()
		for k: String in Draft.COATS:
			if not paint.has(k):
				paint[k] = ""
		if is_inside_tree():
			_show()
var shut: Dictionary = {}  # пояс -> почему его сейчас не красят
var hint: Callable = Callable()  # цвет -> приписка к краске, скажем «есть 2»
var part := "side"  # что красят


func _ready() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_show()


func _show() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	if paint.is_empty():
		return
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	for k: String in Draft.DRESS:
		var all: Dictionary = Draft.DRESS[k][1]
		var fits := Draft.COATS.keys().all(func(e: String) -> bool: return shut.has(e) or str(paint[e]) == str(all.get(e, "")))
		var b := Kit.button(Draft.DRESS[k][0], func() -> void:
			var n := paint.duplicate()
			for e: String in Draft.COATS:
				if not shut.has(e):
					n[e] = all.get(e, "")
			_take(n), fits)
		b.custom_minimum_size = Vector2(128, 48)
		b.mouse_filter = MOUSE_FILTER_PASS
		f.add_child(b)
	add_child(f)
	add_child(Kit.label(Lang.t("Или по частям: выбери часть, потом цвет"), 16, PALE, true))
	var g := GridContainer.new()
	g.columns = 2  # в три названия частей не помещались
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 6)
	for k: String in Draft.COATS:
		var b := swatch(str(paint[k]), Draft.COATS[k], func() -> void:
			part = k
			_show(), k == part)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		if shut.has(k):
			b.modulate.a = 0.55
		g.add_child(b)
	add_child(g)
	if shut.has(part):
		add_child(Kit.label(str(shut[part]), 16, PALE, true))
		return
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 8)
	h.add_theme_constant_override("v_separation", 6)
	var all := [["", Lang.t("дерево")]]
	for q: Array in Paint.GROUPS:
		all.append_array(q[2])
	for q: Array in all:
		var more: String = hint.call(str(q[0])) if hint.is_valid() and str(q[0]) != "" else ""
		var b := swatch(q[0], str(q[1]) + (", " + more if more != "" else ""), func() -> void:
			var n := paint.duplicate()
			n[part] = q[0]
			_take(n), str(paint[part]) == str(q[0]))
		b.custom_minimum_size.x = 204
		h.add_child(b)
	add_child(h)


func _take(n: Dictionary) -> void:
	paint = n
	changed.emit(paint.duplicate())


## Кнопка с пятном краски слева.
static func swatch(c: String, title: String, fn: Callable, on: bool) -> Button:
	var b := Kit.button("", fn, on)
	b.custom_minimum_size = Vector2(120, 48)
	b.mouse_filter = MOUSE_FILTER_PASS
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	h.offset_left = 11
	h.offset_right = -10
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(h)
	var spot := Panel.new()
	spot.add_theme_stylebox_override("panel", Kit.box(Color(c) if c != "" else Color("b98a55"), 7, 0, 2, Kit.BROWN))
	spot.custom_minimum_size = Vector2(28, 28)
	spot.size_flags_vertical = SIZE_SHRINK_CENTER
	spot.mouse_filter = MOUSE_FILTER_IGNORE
	h.add_child(spot)
	var l := Kit.label(title, 16, Kit.BROWN)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = MOUSE_FILTER_IGNORE
	h.add_child(l)
	return b
