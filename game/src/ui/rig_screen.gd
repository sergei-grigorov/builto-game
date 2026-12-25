class_name RigScreen
extends Control
## Оснастка мачты: что можно сделать, сколько уйдёт и сколько лежит рядом.

var mast: Build.Piece
var _box: VBoxContainer
var _note: Label


func _ready() -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1000, 580)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	top.add_child(Kit.label(Lang.t("Оснастка мачты"), 24, Kit.IV, true))
	top.add_child(Kit.spacer())
	var go := Kit.button(Lang.t("Всё, на что хватит"), _everything)
	go.custom_minimum_size = Vector2(230, 42)
	top.add_child(go)
	var x := Kit.button(Lang.t("Закрыть"), G.hud.close, true)
	x.custom_minimum_size = Vector2(120, 42)
	top.add_child(x)
	_note = Kit.wrap("", 15, Color(Kit.IV, 0.8))
	v.add_child(_note)
	var sc := Kit.scroll()
	v.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 6)
	sc.add_child(_box)
	_show()


func _show() -> void:
	var b := G.player.bag
	_note.text = Lang.t("Рядом и в рюкзаке: брёвен %d, парусины %d, верёвок %d, досок %d. Свали материал у мачты, если не хватает") % [b.have("log"), b.have("sailcloth"), b.have("rope"), b.have("plank")]
	Kit.clear(_box)
	var all := Rigging.all(mast)
	var ready := 0
	for sort: String in [Lang.t("Стоячий такелаж"), Lang.t("Реи и паруса"), Lang.t("Паруса"), Lang.t("Бегучий такелаж"), Lang.t("Прочее")]:
		var list := all.filter(func(e: Dictionary) -> bool: return e.sort == sort and not e.done)
		ready += all.filter(func(e: Dictionary) -> bool: return e.sort == sort and e.done).size()
		if list.is_empty():
			continue
		_box.add_child(Kit.label(sort, 15, Color(Kit.IV, 0.75), true))
		for e: Dictionary in list:
			_box.add_child(_row(e))
	if ready > 0:
		_box.add_child(Kit.label(Lang.t("Готово: %d") % ready, 15, Color(Kit.IV, 0.6)))


func _row(e: Dictionary) -> Control:
	var b := G.player.bag
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var ok := str(e.get("no", "")) == ""
	var n := Kit.label(e.name, 16, Kit.IV if ok else Color(Kit.IV, 0.5))
	n.custom_minimum_size = Vector2(330, 40)
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(n)
	var parts := PackedStringArray()
	for id: String in e.need:
		var have := b.have(id)
		ok = ok and have >= int(e.need[id])
		parts.append(Lang.t("%s %d из %d") % [Lang.low(Items.title(id)), mini(have, int(e.need[id])), int(e.need[id])])
	var t := Kit.label(", ".join(parts) if str(e.get("no", "")) == "" else str(e.no), 14, Color(Kit.IV, 0.8 if ok else 0.55))
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(t)
	var go := Kit.button(Lang.t("Сделать"), func() -> void:
		var bad := Rigging.make(e)
		if bad != "":
			G.say(bad, "bad")
		else:
			G.snd.at("creak", G.player.global_position, -4.0)
			G.snd.at("sail", G.player.global_position + Vector3(0, 4, 0), 0.0, 0.0, 0.5)
			G.hud.tips.did("rig")
		_again())
	go.disabled = not ok
	go.custom_minimum_size = Vector2(150, 40)
	h.add_child(go)
	return h


func _again() -> void:
	# Новые детали встают на место в этом же кадре, канаты пересчитываются следом.
	await get_tree().process_frame
	if is_inside_tree():
		_show()


func _everything() -> void:
	var n := 0
	for i in 40:
		var did := false
		for e: Dictionary in Rigging.all(mast):
			if not e.done and Rigging.make(e) == "":
				did = true
				n += 1
				break
		if not did:
			break
		var rig: Rig = mast.v.rig if mast.v else G.build.rig
		rig.refresh()
	G.say(Lang.t("Поставлено: %d") % n if n > 0 else Lang.t("Не хватает материала"), "ok" if n > 0 else "bad")
	if n > 0:
		G.hud.tips.did("rig")
	_again()
