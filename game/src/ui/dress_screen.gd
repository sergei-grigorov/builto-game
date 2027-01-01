class_name DressScreen
extends Control
## Одежда своих людей: готовая форма на всех или свой выбор для каждой должности - покрой, шляпа и цвета. Справа - как это
## выглядит. Староста тем же экраном одевает свою деревню. Надевают сразу.

var s: Squad = null
var v: Dictionary = {}
var _duty := "all"
var _part := "top"
var _woman := false
var _form: Dictionary
var _box: VBoxContainer
var _view: SubViewport
var _doll: Limbs
var _pivot: Node3D
var _name: Label
var _sexes: HBoxContainer


func setup(arg: Dictionary) -> void:
	s = arg.get("s")
	v = arg.get("v", {})
	_form = s.form if s else v.get_or_add("garb", {})
	_duty = "all" if s else "farmer"


func _ready() -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1120, 610)
	c.add_child(p)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 8)
	p.add_child(all)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	all.add_child(top)
	top.add_child(Kit.label(Lang.t("Одежда своих людей") if s else Lang.t("Одежда жителей"), 22, Kit.IV, true))
	top.add_child(Kit.spacer())
	for q: Array in [[Lang.t("Назад"), func() -> void: G.hud.open("squad") if s else G.hud.open("village", v), false], [Lang.t("Закрыть"), G.hud.close, true]]:
		var b := Kit.button(q[0], q[1], q[2])
		b.custom_minimum_size = Vector2(120, 42)
		top.add_child(b)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	all.add_child(h)
	var sc := Kit.scroll()
	sc.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 7)
	sc.add_child(_box)
	h.add_child(_stage())
	_show()


## Человек крупно, поворачивается пальцем.
func _stage() -> Control:
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(300, 0)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.size = Vector2i(600, 900)
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_view)
	var cam := Camera3D.new()
	cam.fov = 26.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	cam.environment = env
	_view.add_child(cam)
	cam.position = Vector3(0, 901.05, -4.6)
	cam.rotation = Vector3(-0.03, PI, 0)
	cam.make_current()
	_pivot = Node3D.new()
	_pivot.position = Vector3(0, 900.0, 0)  # высоко над миром: ни теней, ни его костров
	_pivot.rotation.y = 0.35
	_view.add_child(_pivot)
	_doll = Limbs.new()
	_pivot.add_child(_doll)
	_doll.setup("man1", G.meta.rig, G.meta.parent, "person")
	_doll.pose("armL", Vector3(0, 0, -0.10), 1.0)
	_doll.pose("armR", Vector3(0, 0, 0.10), 1.0)
	var t := TextureRect.new()
	t.texture = _view.get_texture()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = SIZE_EXPAND_FILL
	t.custom_minimum_size = Vector2(300, 400)
	t.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenDrag or e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & 1:
			_pivot.rotation.y += float(e.relative.x) * 0.012)
	side.add_child(t)
	_name = Kit.wrap("", 16)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(_name)
	_sexes = HBoxContainer.new()
	_sexes.add_theme_constant_override("separation", 8)
	side.add_child(_sexes)
	return side


func _over() -> Dictionary:
	return (_form.get_or_add("over", {}) as Dictionary).get_or_add(_duty, {})


## Что сейчас надето на выбранной должности.
func now() -> Dictionary:
	var duty := ("sail" if s else "farmer") if _duty == "all" else _duty
	var base := Dress.suit_of("maid" if duty == "women" else "governor" if duty == "me" else "craft" if duty in ["craft", "cook"] else "hunter" if duty in ["hunt", "hunter"] else "coat" if duty in ["chief", "trader"] else "sailor" if duty in ["fisher", "gun", "helm"] else "peasant")
	return Dress.fit(Dress.order(_form, duty, base), _woman and duty != "me" or duty == "women")


func form(f: String) -> void:
	_form.clear()
	if f != "":
		_form.f = f
	_worn()


func put(k: String, x: String) -> void:
	var o := _over()
	if k == "set":
		o.clear()  # новый покрой - со своими цветами
	elif not o.has("set"):
		o.set = now().set
	o[k] = x
	_worn()


func _worn() -> void:
	Dress._t = 0.0
	_show()


func _show() -> void:
	Kit.clear(_box)
	var over: Dictionary = _form.get("over", {})
	if s:
		_chips(Lang.t("Готовая форма"), Dress.FORMS.map(func(f: String) -> Array: return [Dress.FORM[f], form.bind(f), str(_form.get("f", "")) == f and over.is_empty()]), 4)
	else:
		_chips("", [[Lang.t("Как заведено у нас"), form.bind(""), over.is_empty()]], 3)
	var who := [["all", Lang.t("Все")]] + Dress.duties(s == null) + ([] if s else [["me", Lang.t("Я сам")]])
	_chips(Lang.t("Кому"), who.map(func(q: Array) -> Array: return [q[1], func() -> void:
		_duty = q[0]
		_show(), _duty == q[0]]), 4)
	var n := now()
	var sets: Array = Dress.SETS.keys().filter(func(k: String) -> bool: return Dress.LADIES.has(k) == (_duty == "women") or _duty == "women" and not Dress.MEN.has(k))
	_chips(Lang.t("Одежда"), sets.map(func(k: String) -> Array: return [Dress.NAMES[k], put.bind("set", k), n.set == k]), 4)
	_chips(Lang.t("Шляпа"), Dress.HATS.keys().map(func(k: String) -> Array: return [Dress.HATS[k], put.bind("hn", k), n.hn == k]), 4)
	_chips(Lang.t("Цвет"), [["top", Lang.t("Куртка")], ["legs", Lang.t("Штаны, юбка")], ["hat", Lang.t("Шляпа")]].map(func(q: Array) -> Array: return [q[1], func() -> void:
		_part = q[0]
		_show(), _part == q[0]]), 3)
	var g := GridContainer.new()
	g.columns = 9
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	_box.add_child(g)
	for c in Dress.DYES:
		var b := Button.new()
		b.custom_minimum_size = Vector2(76, 46)
		b.pressed.connect(func() -> void:
			Kit.click()
			put(_part, c))
		var r := ColorRect.new()
		r.color = Color(c)
		r.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 4 if str(n[_part]) == c else 9)
		r.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(r)
		g.add_child(b)
	if not over.is_empty() and str(_form.get("f", "")) != "":
		_chips("", [[Lang.t("Вернуть как в форме"), form.bind(str(_form.f)), false]], 3)
	_dress(n)


func _dress(n: Dictionary) -> void:
	if not Dress.ready() or not is_inside_tree():
		return
	var her := _woman and _duty != "me" or _duty == "women"
	var locks := "wig" if n.get("wig", false) and not her else "w" if her else "m"
	_doll.become(Dress.key(n.set, her, "woman0" if her else "man1", locks, n.hn, false, n.get("cane", false)))
	Dress.paint(_doll.mi, {"shirt": Color(str(n.top)), "pants": Color(str(n.legs)), "hat": Color(str(n.hat)), "hair": Color("5b3a25"), "skin": Color(1.0, 0.97, 0.94)})
	_name.text = Dress.NAMES[n.set]
	Kit.clear(_sexes)
	for q: Array in [[Lang.t("Мужчина"), false], [Lang.t("Женщина"), true]] if not _duty in ["women", "me"] else []:
		var b := Kit.button(q[0], func() -> void:
			_woman = q[1]
			_show(), _woman == q[1])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(60, 42)
		b.add_theme_font_size_override("font_size", 15)
		_sexes.add_child(b)


func _chips(title: String, list: Array, per: int) -> void:
	if title != "":
		_box.add_child(Kit.label(title, 17, Color(Kit.IV, 0.85), true))
	var g := GridContainer.new()
	g.columns = per
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 7)
	g.add_theme_constant_override("v_separation", 7)
	_box.add_child(g)
	for q: Array in list:
		var b := Kit.button(q[0], q[1], q[2])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(60, 42)
		b.add_theme_font_size_override("font_size", 14)
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		g.add_child(b)
