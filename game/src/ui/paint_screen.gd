class_name PaintScreen
extends Control
## Развести краску: слева вещества из рюкзака, справа смесь на дощечке. Каждое нажатие - одна мера.

var drops: Array[String] = []
var _mix: ColorRect
var _name: Label
var _list: GridContainer
var _ok: Button


func _ready() -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(Kit.label("Развести краску", 22, Kit.IV, true))
	top.add_child(Kit.spacer())
	var x := Kit.button("Закрыть", G.hud.close, true)
	x.custom_minimum_size = Vector2(120, 42)
	top.add_child(x)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_list = GridContainer.new()
	_list.columns = 4
	_list.custom_minimum_size = Vector2(500, 300)
	h.add_child(_list)
	var r := VBoxContainer.new()
	r.custom_minimum_size = Vector2(240, 0)
	r.add_theme_constant_override("separation", 10)
	h.add_child(r)
	_mix = ColorRect.new()
	_mix.custom_minimum_size = Vector2(240, 130)
	r.add_child(_mix)
	_name = Kit.wrap("", 16)
	r.add_child(_name)
	r.add_child(Kit.spacer())
	_ok = Kit.button("Набрать на кисть", _take, true)
	r.add_child(_ok)
	r.add_child(Kit.button("Убрать последнее", func() -> void:
		drops.pop_back()
		_show()))
	_show()


func _show() -> void:
	Kit.clear(_list)
	var bag := G.player.bag
	var any := false
	for id: String in Paint.SOURCE:
		var n := bag.count(id) - drops.count(id)
		if bag.count(id) == 0:
			continue
		any = true
		var b := Button.new()
		b.custom_minimum_size = Vector2(120, 92)
		b.disabled = n <= 0
		b.pressed.connect(func() -> void:
			if drops.size() < 8:
				drops.append(id)
				_show())
		var t := TextureRect.new()
		t.texture = G.icon(id)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
		t.offset_bottom = -26
		t.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(t)
		var s := ColorRect.new()
		s.color = Color(str(Paint.SOURCE[id]))
		s.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE, PRESET_MODE_MINSIZE, 8)
		s.offset_top = -22
		s.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(s)
		var l := Kit.label("%d" % n, 14, Kit.BROWN, true)
		l.position = Vector2(10, 4)
		b.add_child(l)
		_list.add_child(b)
	if not any:
		_list.columns = 1
		_list.add_child(Kit.wrap("Нужны вещества для краски: цветы, глина, ягоды, лечебная трава, уголь, известь, руда. Собери их и вернись.", 17))
	_mix.color = Paint.mix(drops) if not drops.is_empty() else Color(0.35, 0.27, 0.2)
	_name.text = "Нажимай на вещества: они смешиваются" if drops.is_empty() else "Краска %s, хватит на %d деталей" % [Paint.name_of(_mix.color), drops.size() * Paint.DROP]
	_ok.disabled = drops.is_empty()


func _take() -> void:
	var bag := G.player.bag
	var h := bag.hand()
	if h.get("id", "") != "brush":
		G.hud.close()
		return
	for id in drops:
		bag.take(id, 1)
	if int(h.n) > 1:
		bag.gain({"id": "brush", "n": int(h.n) - 1})
		h.n = 1
	h.c = _mix.color.to_html(false)
	h.x = drops.size() * Paint.DROP
	bag.touch()
	G.snd.ui("take")
	G.hud.close()
