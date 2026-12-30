class_name HeapScreen
extends Control
## Что сделать из кучи: каждая строка - готовая вещь, её размер и чего не хватает.

var options: Array[Dictionary] = []


func _ready() -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(Kit.label(Lang.t("Сделать из кучи"), 22, Kit.IV, true))
	top.add_child(Kit.spacer())
	var x := Kit.button(Lang.t("Закрыть"), G.hud.close, true)
	x.custom_minimum_size = Vector2(120, 42)
	top.add_child(x)
	for o in options:
		v.add_child(_row(o))


func _row(o: Dictionary) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(620, 74)
	b.disabled = o.no != ""
	b.pressed.connect(func() -> void:
		Kit.click()
		if o.st.id == "keel":
			# Киль выбирают вместе с судном: каким оно выйдет, видно сразу.
			G.hud.open("kinds", {"n": floorf(float(o.st.l - 4.0) / 3.0 + 1.01), "opt": o})
			return
		G.hud.close()
		G.player.acts._make(o))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 10)
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(h)
	var t := TextureRect.new()
	t.texture = G.icon(o.st.id)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(54, 54)
	t.modulate = Color(1, 1, 1, 0.5 if b.disabled else 1.0)
	h.add_child(t)
	var w := VBoxContainer.new()
	w.alignment = BoxContainer.ALIGNMENT_CENTER
	w.add_theme_constant_override("separation", 0)
	h.add_child(w)
	var name := str(o.n).trim_prefix(Lang.t("Сделать ")).trim_prefix(Lang.t("Связать "))
	w.add_child(Kit.label(name.left(1).to_upper() + name.substr(1), 19, Kit.BROWN, true))
	w.add_child(Kit.label(o.no if o.no != "" else str(o.about), 15, Color("a02a14") if o.no != "" else Color(Kit.BROWN, 0.85)))
	for n: Node in [w] + w.get_children():
		(n as Control).mouse_filter = MOUSE_FILTER_IGNORE
	return b
