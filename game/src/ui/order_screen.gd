class_name OrderScreen
extends Control
## Поручить сделать вещь. Слева всё, что люди умеют, справа из чего, сколько рук нужно и кому поручаем.

static var _group := ""

var _s: Squad
var _who: Array = []
var _id := ""
var _n := 1
var _k := 6
var _list: GridContainer
var _info: VBoxContainer
var _groups: HFlowContainer


func setup(s: Squad, who: Array) -> void:
	_s = s
	_who = who


func _ready() -> void:
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for q: Array in [["left", 40], ["right", -40], ["top", 26], ["bottom", -26]]:
		h.set("offset_" + q[0], q[1])
	h.add_theme_constant_override("separation", 14)
	add_child(h)
	var left := PanelContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.55
	h.add_child(left)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	left.add_child(v)
	_groups = HFlowContainer.new()
	_groups.add_theme_constant_override("h_separation", 6)
	_groups.add_theme_constant_override("v_separation", 6)
	v.add_child(_groups)
	var sc := Kit.scroll()
	v.add_child(sc)
	_list = GridContainer.new()
	_list.columns = 5
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("h_separation", 8)
	_list.add_theme_constant_override("v_separation", 8)
	sc.add_child(_list)
	var right := PanelContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(right)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 8)
	right.add_child(_info)
	_fill()
	_tell()


func _fill() -> void:
	Kit.clear(_groups)
	for q: Array in [["", Lang.t("Всё")], ["tool", Lang.t("Инструмент")], ["build", Lang.t("Стройка")], ["ship", Lang.t("Для судна")], ["home", Lang.t("Дом")], ["food", Lang.t("Еда")], ["gear", Lang.t("Снаряжение")], ["raw", Lang.t("Сырьё")], ["machine", Lang.t("Техника")]]:
		var b := Kit.button(q[1], func() -> void:
			_group = q[0]
			_fill(), _group == q[0])
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", 15)
		_groups.add_child(b)
	Kit.clear(_list)
	var rows := []
	for q: Array in Workshop.catalog():
		if _group == "" or q[1] == _group:
			var big: bool = Squad.BIG.has(q[0]) or Oven.built(q[0])
			rows.append([q[0], big or not Workshop.way(_s, q[0]).is_empty(), rows.size()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2] if a[1] == b[1] else a[1])
	for q: Array in rows:
		var c := Cell.new()
		c.id = q[0]
		c.can = q[1]
		c.picked = q[0] == _id
		c.custom_minimum_size = Vector2(0, 100)
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		c.tapped.connect(func(id: String) -> void:
			_id = id
			_n = 1
			for o: Node in _list.get_children():
				(o as Cell).picked = (o as Cell).id == id
				(o as Cell).queue_redraw()
			_tell())
		_list.add_child(c)


## Кому: одному по имени, нескольким или всем.
func _to() -> String:
	if _who.size() == 1:
		return Lang.t("Поручить: %s") % _who[0].name
	return Lang.t("Поручить отряду") if _who.size() >= _s.mates.size() else Lang.t("Поручить выбранным: %d") % _who.size()


func _tell() -> void:
	Kit.clear(_info)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	_info.add_child(top)
	if _id != "":
		var t := TextureRect.new()
		t.texture = Cell.pic(_id)
		t.custom_minimum_size = Vector2(72, 72)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top.add_child(t)
	var name := Kit.wrap(Workshop.title({"id": _id}) if _id != "" else Lang.t("Что сделать"), 21)
	name.add_theme_font_override("font", Kit.font(true))
	top.add_child(name)
	var x := Kit.button(Lang.t("Закрыть"), G.hud.close)
	x.custom_minimum_size = Vector2(110, 44)
	x.size_flags_vertical = SIZE_SHRINK_BEGIN
	top.add_child(x)
	if _id == "":
		_info.add_child(Kit.wrap(Lang.t("Выбери вещь. Чего не хватает, люди добудут и сделают сами. Тяжёлое делают вместе: один позовёт других, а если рук мало, скажет."), 16, Color(Kit.IV, 0.75)))
		_running()
		return
	var big: bool = Squad.BIG.has(_id)
	if big:
		_step(Lang.t("Из брёвен: %d") % _k, func(d: int) -> void: _k = clampi(_k + d, 1, 60))
	_step(Lang.t("Штук: %d") % _n, func(d: int) -> void: _n = clampi(_n + d, 1, 99))
	var men := Workshop.hands(_id, _k)
	_info.add_child(Kit.label(Lang.t("Нужно людей: %d, есть %d") % [men, _s.mates.size()], 17, Kit.GREEN if men <= _s.mates.size() else Kit.BAD))
	var need := Workshop.need_of(_s, _id, _k)
	var lacks: Array[String] = []
	if not big and not Oven.built(_id):
		lacks = Workshop.lacks(_s, _id)
		if need.is_empty() and not Workshop.ways(_id).is_empty():
			need = Workshop.ways(_id)[0].need
	var sc := Kit.scroll()
	_info.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	sc.add_child(box)
	for e: String in need:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var ic := TextureRect.new()
		ic.texture = G.icon(e)
		ic.custom_minimum_size = Vector2(36, 36)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(ic)
		var have := _s.count(e)
		var want := int(need[e]) * _n
		var l := Kit.label(Items.title(e), 16)
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(l)
		row.add_child(Kit.label("%d / %d" % [have, want] if have >= want else Lang.t("%d / %d, добудут") % [have, want] if Workshop.lacks(_s, e).is_empty() else Lang.t("%d / %d, принеси") % [have, want], 15, Kit.GREEN if have >= want else Color(Kit.IV, 0.8) if Workshop.lacks(_s, e).is_empty() else Kit.BAD))
	if not lacks.is_empty():
		var names: Array[String] = []
		for q in lacks:
			names.append(Lang.low(Items.title(q)))
		box.add_child(Kit.wrap(Lang.t("Сами не достанут: %s") % ", ".join(names), 15, Kit.BAD))
	var go := Kit.button(_to(), _order, true)
	go.custom_minimum_size = Vector2(0, 60)
	_info.add_child(go)
	if _who.size() < _s.mates.size():
		var all := Kit.button(Lang.t("Поручить отряду"), func() -> void:
			_who = _s.mates.duplicate()
			_order())
		all.custom_minimum_size = Vector2(0, 48)
		_info.add_child(all)


## Что уже делают: можно отменить.
func _running() -> void:
	var sc := Kit.scroll()
	_info.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	sc.add_child(box)
	for o: Dictionary in _s.deals:
		var row := HBoxContainer.new()
		box.add_child(row)
		var names: Array = Workshop.team(_s, o).map(func(m: Dictionary) -> String: return str(m.name))
		var l := Kit.wrap("%s: %d / %d. %s" % [Workshop.title(o), int(o.got), int(o.n), ", ".join(names)], 16)
		row.add_child(l)
		var b := Kit.button(Lang.t("Отменить"), func() -> void:
			Workshop.close(_s, o)
			_tell())
		b.custom_minimum_size = Vector2(110, 42)
		row.add_child(b)


func _step(text: String, fn: Callable) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_info.add_child(h)
	var l := Kit.label(text, 17)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(l)
	for d: int in [-1, 1]:
		var b := Kit.button("−" if d < 0 else "+", func() -> void:
			fn.call(d)
			_tell())
		b.custom_minimum_size = Vector2(64, 44)
		h.add_child(b)


func _order() -> void:
	var r := Workshop.order(_s, _id, _n, _who, _k)
	G.say(r[0], r[1])
	if r[1] == "ok":
		G.hud.close()


## Плитка вещи.
class Cell extends Control:
	signal tapped(id: String)

	var id := ""
	var can := true
	var picked := false

	static func pic(what: String) -> Texture2D:
		return G.icon("stove" if Oven.built(what) else what)

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_PASS

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(Kit.wood("cell_on" if picked else "cell" if can else "cell_dim", 0), r)
		var t := pic(id)
		if t:
			draw_texture_rect(t, Rect2(size.x * 0.5 - 22, 7, 44, 44), false, Color(1, 1, 1, 1.0 if can else 0.55))
		draw_multiline_string(Kit.font(), Vector2(4, 68), Workshop.title({"id": id}), HORIZONTAL_ALIGNMENT_CENTER, size.x - 8, 14, 2, Kit.BROWN if can or picked else Color(Kit.IV, 0.8), TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and not Roll.busy and Rect2(Vector2.ZERO, size).has_point(e.position):
			G.snd.ui("ui", -12.0)
			tapped.emit(id)
