class_name PauseScreen
extends Control
## Пауза: настройки, сохранение, выход.


func _ready() -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	c.add_child(h)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(340, 560)
	h.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(Kit.label(G.world_name, 26, Kit.IV, true))
	v.add_child(Kit.label(Lang.t("Сид: %d") % G.seed_value, 15, Color(Kit.IV, 0.65)))
	v.add_child(Kit.label(G.sky.date_text(), 15, Color(Kit.IV, 0.65)))
	v.add_child(Kit.spacer(6))
	v.add_child(Kit.button(Lang.t("Продолжить"), G.hud.close, true))
	v.add_child(Kit.button(Lang.t("Как это делать"), func() -> void: G.hud.open("guide")))
	v.add_child(Kit.button(Lang.t("Сохранить"), func() -> void:
		G.saver.save()
		G.hud.close()
		G.say(Lang.t("Мир сохранён"), "ok")))
	v.add_child(Kit.button(Lang.t("Замер скорости"), Bench.run))
	v.add_child(Kit.button(Lang.t("Сохранить и выйти"), func() -> void: G.game.leave()))
	v.add_child(Kit.spacer())
	v.add_child(Kit.label("Builto " + str(ProjectSettings.get_setting("application/config/version")), 18, Color(Kit.IV, 0.45)))
	var s := PanelContainer.new()
	s.custom_minimum_size = Vector2(620, 560)
	h.add_child(s)
	var box := SettingsBox.new()
	box.relang.connect(func() -> void: G.hud.open("pause"))
	s.add_child(box)
