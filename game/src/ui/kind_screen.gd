class_name KindScreen
extends Control
## Каталог судов: слева виды по разделам или краски, справа само судно - его крутят пальцем, рядом человек для размера, под ним
## числа. Открывается и из заказа отряду, и когда киль тешут самому из кучи брёвен.

const LEFT := 476.0
const RIGHT := 1010.0
const PALE := Color(0.98, 0.96, 0.90, 0.78)

static var last := "brig"  # какой вид смотрели
static var looks: Dictionary = {}  # вид -> краски, что ему подобрали

var s: Squad  # чей заказ; пусто - киль тешет сам игрок
var heap: Dictionary = {}  # что даст куча: {n - брёвен, opt - строка кучи}
var kind := ""
var o: Dictionary = {}
var _tab := "kinds"
var _view: ShipView
var _box: VBoxContainer
var _nums: GridContainer
var _name: Label
var _foot: HBoxContainer
var _roll: ScrollContainer
var _tabs: Array[Button] = []
var _m: ShipView.Model = null


func setup(arg: Variant) -> void:
	if arg is Dictionary:
		heap = arg
	else:
		s = arg


func _ready() -> void:
	if heap.is_empty() and s == null:
		s = G.folk.squad
	kind = str(s.yard.o.get("kind", last)) if s else last
	if not Kinds.LIST.has(kind):
		kind = last
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(LEFT + RIGHT + 60.0, 676)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	for q: Array in [["kinds", Lang.t("Виды судов")], ["paint", Lang.t("Цвета")]]:
		var b := HouseScreen.chip(q[1], func() -> void:
			_tab = q[0]
			_roll.scroll_vertical = 0
			_left(), 180.0, _tab == q[0])
		b.set_meta("tab", q[0])
		_tabs.append(b)
		top.add_child(b)
	_name = Kit.label("", 26, Kit.IV, true)
	_name.size_flags_horizontal = SIZE_EXPAND_FILL
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(_name)
	top.add_child(HouseScreen.chip(Lang.t("Назад") if s else Lang.t("Закрыть"), _back, 150.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	_roll = Kit.scroll()
	_roll.size_flags_horizontal = SIZE_FILL
	_roll.custom_minimum_size = Vector2(LEFT, 0)
	h.add_child(_roll)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(LEFT - 14.0, 0)
	_box.add_theme_constant_override("separation", 6)
	_roll.add_child(_box)
	var r := VBoxContainer.new()
	r.custom_minimum_size = Vector2(RIGHT, 0)
	r.add_theme_constant_override("separation", 8)
	h.add_child(r)
	var hold := HBoxContainer.new()
	hold.add_theme_constant_override("separation", 6)
	hold.size_flags_vertical = SIZE_EXPAND_FILL
	r.add_child(hold)
	hold.add_child(_arrow("‹", -1))
	_view = ShipView.new()
	_view.size_flags_horizontal = SIZE_EXPAND_FILL
	_view.size_flags_vertical = SIZE_EXPAND_FILL
	_view.made.connect(func(m: ShipView.Model) -> void:
		_m = m
		_numbers())
	var back := PanelContainer.new()  # тень под картинкой: светлое судно не теряется на досках
	back.add_theme_stylebox_override("panel", Kit.box(Color(0.10, 0.06, 0.03, 0.30), 22, 4))
	back.size_flags_horizontal = SIZE_EXPAND_FILL
	back.add_child(_view)
	hold.add_child(back)
	hold.add_child(_arrow("›", 1))
	_nums = GridContainer.new()
	_nums.columns = 4
	_nums.add_theme_constant_override("h_separation", 10)
	_nums.add_theme_constant_override("v_separation", 4)
	r.add_child(_nums)
	_foot = HBoxContainer.new()
	_foot.add_theme_constant_override("separation", 10)
	r.add_child(_foot)
	var keep: Dictionary = s.yard.o if s and s.yard.o.get("kind", "") == kind else {}
	take(kind, float(keep.get("l", 0.0)), keep.get("paint", {}))


## Круглая кнопка с птичкой: листает виды подряд.
func _arrow(text: String, d: int) -> Button:
	var b := Kit.button(text, func() -> void:
		var all := Kinds.LIST.keys()
		take(all[posmod(all.find(kind) + d, all.size())]))
	b.custom_minimum_size = Vector2(64, 64)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 34)
	for k: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(k, Kit.box(Color(Kit.IV, 0.16 if k != "pressed" else 0.34), 32, 0, 2, Color(Kit.IV, 0.45)))
	b.add_theme_color_override("font_color", Kit.IV)
	return b


## Показать этот вид. l - своя длина, paint - уже выбранные краски.
func take(k: String, l := 0.0, paint := {}) -> void:
	kind = k
	last = k
	_m = null
	o = Kinds.order(k, l)
	var look: Dictionary = paint if not paint.is_empty() else looks.get(k, {})
	if not look.is_empty():
		o.paint = look.duplicate()
	_view.show_ship(o)
	_name.text = Kinds.NAME[k]
	_left()
	_numbers()
	_buttons()


func _back() -> void:
	if s:
		G.hud.open("ship", s)
	else:
		G.hud.close()


func _left() -> void:
	for b in _tabs:
		Kit.mark(b, str(b.get_meta("tab")) == _tab)
	Kit.clear(_box)
	if _tab == "paint":
		var c := Coats.new()
		c.paint = o.paint
		c.changed.connect(func(n: Dictionary) -> void:
			o.paint = n
			looks[kind] = n.duplicate()
			_view.set_paint(n))
		_box.add_child(c)
		return
	var mine: Button = null
	for g: Array in Kinds.GROUPS:
		_box.add_child(Kit.label(g[1], 18, PALE, true))
		var f := GridContainer.new()
		f.columns = 2
		f.add_theme_constant_override("h_separation", 6)
		f.add_theme_constant_override("v_separation", 6)
		_box.add_child(f)
		for k: String in Kinds.of(g[0]):
			var b := HouseScreen.chip(Kinds.NAME[k], take.bind(k), (LEFT - 20.0) * 0.5, k == kind)
			b.mouse_filter = MOUSE_FILTER_PASS
			f.add_child(b)
			if k == kind:
				mine = b
	if mine:
		(func() -> void:
			if is_instance_valid(mine) and is_instance_valid(_roll):
				_roll.ensure_control_visible(mine)).call_deferred()


## Числа под картинкой. Осадка, пушки и лес - из того же расчёта, что и сама картинка: пока его нет, стоит многоточие.
func _numbers() -> void:
	Kit.clear(_nums)
	var men := Complement.by(int(o.get("souls", 6)))
	var wait := "..."
	for q: Array in [
			[Lang.t("Длина и ширина"), Lang.t("%s на %s м") % [G.fmt(float(o.l)), G.fmt(snappedf(float(o.w) * 2.0, 0.1))]],
			[Lang.t("Команда"), Lang.t("от %d до %d") % [int(men.low), int(men.full)]],
			[Lang.t("Осадка"), Lang.t("%s м") % G.fmt(snappedf(_m.deep, 0.1)) if _m else wait],
			[Lang.t("Груз"), Lang.t("%d т") % Kinds.cargo(o)],
			[Lang.t("Пушки"), (str(_m.guns) if _m.guns > 0 else Lang.t("нет")) if _m else wait],
			[Lang.t("Мачты"), str(o.masts.size()) if not "masts" in o.none else Lang.t("нет")],
			[Lang.t("Брёвен"), str(int(_m.need.get("log", 0)) + int(_m.need.get("beam", 0))) if _m else wait],
			[Lang.t("Досок"), str(int(_m.need.get("plank", 0)) + int(_m.need.get("plank_dark", 0))) if _m else wait]]:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -2)
		v.custom_minimum_size = Vector2((RIGHT - 30.0) / 4.0, 0)
		for i in 2:
			var l := Kit.label(q[i], 14 if i == 0 else 20, PALE if i == 0 else Kit.IV, i == 1)
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			v.add_child(l)
		_nums.add_child(v)


func _buttons() -> void:
	Kit.clear(_foot)
	var own := Kit.label(Lang.t("Длина"), 16, PALE, true)
	own.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if s:
		var step := func(d: float) -> Callable: return func() -> void: take(kind, clampf(snappedf(float(o.l) + d, 1.0), 5.0, 60.0), o.paint)
		_foot.add_child(own)
		for q: Array in [["−", step.call(-1.0)], ["+", step.call(1.0)]]:
			_foot.add_child(HouseScreen.chip(q[0], q[1], 64.0))
		_foot.add_child(Kit.spacer())
		_foot.add_child(HouseScreen.chip(Lang.t("Заказать такое"), _order, 420.0, true, 56.0))
		return
	# Киль из кучи: сколько брёвен уйдёт на этот вид и хватает ли их.
	var need := logs(float(o.l))
	var have := int(heap.n)
	var note := Kit.label(Lang.t("На киль брёвен: %d, в куче %d") % [need, have], 16, Kit.GREEN if have >= need else Kit.BAD, true)
	note.size_flags_horizontal = SIZE_EXPAND_FILL
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_foot.add_child(note)
	var opt: Dictionary = heap.opt
	_foot.add_child(HouseScreen.chip(Lang.t("Просто киль, %s м") % G.fmt(float(opt.st.l)), func() -> void: _hew(opt), 270.0, false, 56.0))
	var b := HouseScreen.chip(Lang.t("Тесать киль, %s м") % G.fmt(float(o.l)), _keel, 330.0, true, 56.0)
	b.disabled = have < need or str(opt.no) != ""
	_foot.add_child(b)


## Сколько брёвен уйдёт на киль такой длины, см. Yard.keel_len.
static func logs(l: float) -> int:
	return maxi(1, ceili((l - 4.0) / 3.0 - 0.01) + 1)


func _order() -> void:
	s.yard.choose(kind, float(o.l), o.paint)
	G.say(Lang.t("%s: заказано, %s") % [s.word(), Lang.low(Kinds.NAME[kind])], "ok")
	G.hud.open("ship", s)


func _keel() -> void:
	var opt: Dictionary = (heap.opt as Dictionary).duplicate()
	opt.st = {"id": "keel", "n": 1, "l": float(o.l), "kind": kind, "look": o.paint.duplicate(), "hull": int(o.hull)}
	for k: String in ["draw", "souls"]:
		if o.has(k):
			opt.st[k] = o[k]
	opt.count = logs(float(o.l))
	_hew(opt)


func _hew(opt: Dictionary) -> void:
	G.hud.close()
	G.player.acts._make(opt)
