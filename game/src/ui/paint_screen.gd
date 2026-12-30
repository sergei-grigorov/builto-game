class_name PaintScreen
extends Control
## Развести краску: слева цвета по тому, из чего их делают, справа образец. Берём вещества из рюкзака и из куч рядом.

var pick: String = ""
var _group := -1
var _mix: ColorRect
var _name: Label
var _list: VBoxContainer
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
	top.add_child(Kit.label(Lang.t("Развести краску"), 22, Kit.IV, true))
	top.add_child(Kit.spacer())
	var x := Kit.button(Lang.t("Закрыть"), G.hud.close, true)
	x.custom_minimum_size = Vector2(120, 42)
	top.add_child(x)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.custom_minimum_size = Vector2(620, 300)
	h.add_child(_list)
	var r := VBoxContainer.new()
	r.custom_minimum_size = Vector2(230, 0)
	r.add_theme_constant_override("separation", 10)
	h.add_child(r)
	_mix = ColorRect.new()
	_mix.custom_minimum_size = Vector2(230, 120)
	r.add_child(_mix)
	_name = Kit.wrap("", 16)
	r.add_child(_name)
	r.add_child(Kit.spacer())
	_ok = Kit.button(Lang.t("Набрать на кисть"), _take, true)
	r.add_child(_ok)
	_show()


## Сколько мер краски выйдет из этой группы веществ.
static func stock(group: int) -> int:
	var n := 0
	for id: String in Paint.GROUPS[group][1]:
		if Items.has(id):
			n += G.player.bag.have(id)
	return n


## Готовая краска этого цвета в горшочках: своя или из запаса лагеря рядом.
static func pots(c: String) -> int:
	return G.player.bag.have("paint_" + c)


func _show() -> void:
	Kit.clear(_list)
	for i in Paint.GROUPS.size():
		var g: Array = Paint.GROUPS[i]
		var n := stock(i)
		_list.add_child(Kit.label("%s: %d" % [g[0], n] if n > 0 else Lang.t("%s: нет") % g[0], 16, Kit.IV if n > 0 else Kit.IV.darkened(0.35)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_list.add_child(row)
		for q: Array in g[2]:
			var b := Button.new()
			b.custom_minimum_size = Vector2(62, 50)
			var ready := pots(str(q[0]))
			b.disabled = n <= 0 and ready <= 0
			if ready > 0:
				b.text = str(ready)
				b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b.pressed.connect(func() -> void:
				Kit.click()
				pick = q[0]
				_group = i
				_show())
			var s := ColorRect.new()
			s.color = Color(str(q[0]))
			if n <= 0 and ready <= 0:
				s.color.a = 0.35
			var m := 4 if pick == q[0] else 9
			s.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, m)
			s.mouse_filter = MOUSE_FILTER_IGNORE
			b.add_child(s)
			if ready > 0:
				var t := Kit.label(str(ready), 15, Kit.IV if s.color.get_luminance() < 0.5 else Kit.INK)
				t.position = Vector2(14, 12)
				b.add_child(t)
			row.add_child(b)
	_mix.color = Color(pick) if pick != "" else Color(0.35, 0.27, 0.2)
	_name.text = Lang.t("Выбери цвет. Трава даёт жёлтые, оливковые и рыжие, зола и уголь - серые и чёрные") if pick == "" else Lang.t("Краска %s, хватит на %d частей") % [Paint.name_of(_mix.color), measures() * Paint.DROP]
	_ok.disabled = pick == ""


## Берём сразу до трёх мер, чтобы не бегать к куче за каждой доской.
func measures() -> int:
	return mini(3, maxi(pots(pick), stock(_group))) if _group >= 0 else 0


func _take() -> void:
	var bag := G.player.bag
	var h := bag.hand()
	if h.get("id", "") != "brush" or pick == "":
		G.hud.close()
		return
	var left := measures()
	h.x = left * Paint.DROP
	if pots(pick) > 0:
		left = mini(left, pots(pick))
		h.x = left * Paint.DROP
		bag.spend("paint_" + pick, left)
		left = 0
	for id: String in Paint.GROUPS[_group][1]:
		var n := mini(left, bag.have(id)) if Items.has(id) else 0
		if n > 0:
			bag.spend(id, n)
			left -= n
	if int(h.n) > 1:
		bag.gain({"id": "brush", "n": int(h.n) - 1})
		h.n = 1
	h.c = pick
	bag.touch()
	G.snd.ui("take")
	G.hud.close()
