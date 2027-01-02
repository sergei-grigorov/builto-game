class_name Hud
extends CanvasLayer
## Всё, что поверх мира: игровой экран и окна.

var pad: Pad
var tips := Tips.new()
var screen: Control = null
var name_open := ""
var _dim: ColorRect
var _root: Control


func _ready() -> void:
	layer = 5
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pad = Pad.new()
	add_child(pad)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = Kit.theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_dim = ColorRect.new()
	_dim.color = Color(0.10, 0.07, 0.04, 0.45)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_root.add_child(_dim)


func toast(text: String, kind := "") -> void:
	pad.toast(text, kind)


func got(id: String, n: int) -> void:
	pad.got(id, n)


func flash(k: float) -> void:
	pad.flash(k)


func is_open() -> bool:
	return screen != null


func open(what: String, arg: Variant = null) -> void:
	close(false)
	pad._clear_fingers()
	pad.visible = false
	_dim.visible = true
	name_open = what
	match what:
		"bag", "craft", "map", "guide":
			var m := BagMenu.new()
			m.station = arg if what == "craft" and arg != null else ""
			m.tab = what
			screen = m
		"chest":
			screen = ChestScreen.new()
			(screen as ChestScreen).keep = arg if arg is Keep else Keep.Chest.new(arg)
		"talk":
			screen = TalkScreen.new()
			(screen as TalkScreen).who = arg
		"rob":
			screen = RobScreen.new()
			(screen as RobScreen).row = arg
		"join":
			screen = JoinScreen.new()
			(screen as JoinScreen).o = arg
		"abandon":
			screen = CaptainScreen.new()
			(screen as CaptainScreen).b = arg
		"trial":
			screen = TrialScreen.new()
			(screen as TrialScreen).trial = arg
		"court":
			screen = CourtScreen.new()
			(screen as CourtScreen).setup(arg)
		"shop":
			screen = ShopScreen.new()
			(screen as ShopScreen).v = arg[0]
			(screen as ShopScreen).i = arg[1]
			(screen as ShopScreen).page = arg[2] if (arg as Array).size() > 2 else ""
		"deal":
			screen = DealScreen.new()
			(screen as DealScreen).v = arg[0]
			(screen as DealScreen).ship = arg[1]
		"village":
			screen = VillageScreen.new()
			(screen as VillageScreen).setup(arg)
		"dress":
			screen = DressScreen.new()
			(screen as DressScreen).setup(arg)
		"squad":
			screen = SquadScreen.new()
			(screen as SquadScreen).who = arg
		"ship":
			screen = ShipScreen.new()
			(screen as ShipScreen).s = arg
		"kinds":
			screen = KindScreen.new()
			(screen as KindScreen).setup(arg)
		"order":
			screen = OrderScreen.new()
			(screen as OrderScreen).setup(arg.s, arg.who)
		"house":
			screen = HouseScreen.new()
			(screen as HouseScreen).setup(arg)
		"paint":
			screen = PaintScreen.new()
		"rig":
			screen = RigScreen.new()
			(screen as RigScreen).mast = arg
		"heap":
			screen = HeapScreen.new()
			(screen as HeapScreen).options.assign(arg)
		"sign", "book":
			screen = TextScreen.new()
			(screen as TextScreen).setup(what, arg)
		"chart":
			screen = ChartScreen.new()
			(screen as ChartScreen).st = arg
		"pause":
			screen = PauseScreen.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(screen)
	G.snd.ui("bag" if what in ["bag", "craft"] else "page" if what in ["map", "book", "guide", "chart"] else "ui", -8.0)


func close(back := true) -> void:
	if screen:
		screen.queue_free()
		screen = null
		name_open = ""
	if back:
		_dim.visible = false
		pad.visible = true
		if G.player:
			G.player.acts.dirty = true


func death(why: String) -> void:
	close(false)
	pad._clear_fingers()
	pad.visible = false
	_dim.visible = true
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	c.add_child(v)
	var t := Kit.label(Lang.t("Ты погиб"), 46, Kit.IV, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s := Kit.label(Lang.up(why) + Lang.t(". Рюкзак остался на месте гибели, пояс при тебе."), 18, Color(Kit.IV, 0.8))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	v.add_child(Kit.spacer(8))
	var b := Kit.button(Lang.t("Очнуться"), func() -> void:
		var from := G.player.global_position
		G.player.respawn()
		close()
		G.game.cover(from), true)
	b.custom_minimum_size = Vector2(280, 60)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	screen = c
	name_open = "death"
	_root.add_child(c)


func fade(text: String, mid: Callable, t := 1.0) -> void:
	var r := ColorRect.new()
	r.color = Color(0.02, 0.03, 0.05, 0.0)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(r)
	var l := Kit.label(text, 26, Kit.IV, true)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r.add_child(l)
	var w := create_tween()
	w.tween_property(r, "color:a", 1.0, 0.8 * t)
	w.tween_callback(mid)
	w.tween_interval(0.7 * t)
	w.tween_property(r, "color:a", 0.0, 1.0 * t)
	w.parallel().tween_property(l, "modulate:a", 0.0, 0.6 * t)
	w.tween_callback(r.queue_free)


func _unhandled_input(e: InputEvent) -> void:
	if screen and name_open != "death" and e.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
