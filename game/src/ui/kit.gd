class_name Kit
## Общий вид интерфейса: цвета, шрифт, панели, кнопки и нарисованные значки.

const IV := Color(0.98, 0.96, 0.90)
const INK := Color(0.13, 0.11, 0.09)
const BROWN := Color("4a2a12")  # надписи по светлому дереву
const DARK := Color("2e1a0c")
const BAD := Color("ffb9a6")  # красноватое по тёмному дереву
const AC := Color(0.96, 0.70, 0.28)
const RED := Color(0.95, 0.36, 0.32)
const GREEN := Color(0.62, 0.84, 0.40)
const BLUE := Color(0.46, 0.74, 0.92)

static var _font: Font
static var _bold: Font
static var _boxes: Dictionary = {}
static var _pics: Dictionary = {}


## Пиксельный шрифт в духе Minecraft: переделан из Monocraft (OFL), буквы разной ширины. Чего в нём нет, берётся из Montserrat.
static func font(bold := true) -> Font:
	if _font == null:
		var both: Array[FontFile] = []
		for n: String in ["Regular", "Bold"]:
			both.append(_face(load("res://assets/fonts/BuiltoPixel-%s.ttf" % n)))
		_font = both[0]
		_bold = both[1]
		if ThemeDB.fallback_font is FontFile:
			(ThemeDB.fallback_font as FontFile).generate_mipmaps = true  # см. _face
		refont()
	return _bold if bold else _font


## Чего нет в пиксельном шрифте: иероглифы своего языка из Fusion Pixel (OFL), остальное из Montserrat. Без своих
## иероглифов телефон искал бы их в системных шрифтах, а это пара секунд простоя.
static func refont() -> void:
	if _font == null:
		return
	var k := Lang.code if Lang.code in ["zh", "ja", "ko"] else "zh"
	var far := _face(load("res://assets/fonts/BuiltoCJK-%s.ttf" % k))
	var plain: FontFile = load("res://assets/fonts/Montserrat.ttf")
	plain.generate_mipmaps = true
	for f: Font in [_font, _bold]:
		f.fallbacks = [far, plain]


## Точки букв без сглаживания подгонкой. Уменьшенные ступени нам не нужны, но только с ними движок отдаёт отрисовке копию картинки с
## буквами. Без них он дописывал бы новые буквы в ту же, пока её читает отдельный поток отрисовки, и буквы на экране пропадали бы.
static func _face(f: FontFile) -> FontFile:
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.generate_mipmaps = true
	return f


## Размер, при котором точки буквы ложатся на точки экрана: в букве их девять по высоте.
static func fs(size: int) -> int:
	return maxi(12, roundi(size / 6.0) * 6)


static func box(c: Color, r := 16.0, pad := 12.0, border := 0.0, bc := Color.WHITE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(int(r))
	s.corner_detail = 8
	s.set_content_margin_all(pad)
	if border > 0.0:
		s.set_border_width_all(int(border))
		s.border_color = bc
	return s


## Деревянные детали: panel - доски в рамке, plate, plate_on, plate_off - кнопки, field - выемка,
## cell, cell_on, cell_dim - ячейки.
static func wood(name: String, pad := 12.0, alpha := 1.0) -> Plank:
	var k := "%s,%s,%s" % [name, pad, snappedf(alpha, 0.05)]
	if not _boxes.has(k):
		var s := Plank.make("frame", 54, pad, true) if name == "panel" else Plank.make(name, 44 if name.begins_with("cell") else 36, pad)
		s.tint = Color(1, 1, 1, snappedf(alpha, 0.05))
		_boxes[k] = s
	return _boxes[k]


static func pic(name: String) -> Texture2D:
	if not _pics.has(name):
		_pics[name] = load("res://assets/ui/%s.png" % name)
	return _pics[name]


## Картинка центром в точку; k - во сколько раз меньше исходной.
static func put(c: CanvasItem, name: String, p: Vector2, k := 0.5, col := Color.WHITE) -> void:
	var t := pic(name)
	var s := t.get_size() * k
	c.draw_texture_rect(t, Rect2(p - s * 0.5, s), false, col)


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(false)
	t.default_font_size = 18
	t.set_color("font_color", "Label", IV)
	for c: String in ["Button", "OptionButton"]:
		t.set_font("font", c, font())
		t.set_font_size("font_size", c, 18)
		t.set_stylebox("normal", c, wood("plate", 13))
		t.set_stylebox("hover", c, wood("plate", 13))
		t.set_stylebox("pressed", c, wood("plate_on", 13))
		t.set_stylebox("disabled", c, wood("plate_off", 13))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
		t.set_color("font_color", c, BROWN)
		t.set_color("font_hover_color", c, BROWN)
		t.set_color("font_pressed_color", c, BROWN)
		t.set_color("font_hover_pressed_color", c, BROWN)
		t.set_color("font_disabled_color", c, Color(IV, 0.62))
	for c: String in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", c, wood("field", 14))
		t.set_stylebox("focus", c, wood("field", 14))
		t.set_color("font_color", c, IV)
		t.set_color("font_placeholder_color", c, Color(IV, 0.5))
		t.set_color("caret_color", c, AC)
		t.set_font_size("font_size", c, 18)
	t.set_stylebox("panel", "PanelContainer", wood("panel", 24))
	t.set_stylebox("grabber_area", "HSlider", box(AC, 5, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(AC, 5, 0))
	var sl := box(DARK, 5, 0)
	sl.content_margin_top = 6
	sl.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", sl)
	var im := pic("round").get_image()
	im.resize(40, 40, Image.INTERPOLATE_LANCZOS)
	var knob := ImageTexture.create_from_image(im)
	for n: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", knob)
	var sb := box(Color("d9b27a"), 4, 0)
	for n: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(n, "VScrollBar", sb)
	var se := StyleBoxEmpty.new()
	se.content_margin_left = 6
	t.set_stylebox("scroll", "VScrollBar", se)
	return t


static func label(text: String, size := 18, c := IV, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(bold))
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", c)
	return l


static func wrap(text: String, size := 18, c := IV) -> Label:
	var l := label(text, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func button(text: String, fn: Callable, main := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.focus_mode = Control.FOCUS_NONE
	if main:
		mark(b, true)
	b.pressed.connect(func() -> void:
		click()
		fn.call())
	return b


## Щелчок кнопки. В меню, пока мира нет, нет и звуков игры - там щёлкает свой голос.
static func click(db := -5.0) -> void:
	if is_instance_valid(G.snd):
		G.snd.ui("ui", db, 0.0, randf_range(0.95, 1.06))
		return
	var a := AudioStreamPlayer.new()
	a.stream = load("res://assets/audio/ui%d.ogg" % (1 + randi() % 3))
	a.bus = "World"
	a.volume_db = db
	a.pitch_scale = randf_range(0.95, 1.06)
	a.finished.connect(a.queue_free)
	G.tree.root.add_child(a)
	a.play()


## Выбранная кнопка - золотистая.
static func mark(b: Button, on: bool, pad := 13.0) -> void:
	for n: String in ["normal", "hover"]:
		b.add_theme_stylebox_override(n, wood("plate_on" if on else "plate", pad))


## Полоска: выемка и заливка.
static func gauge(c: CanvasItem, r: Rect2, v: float, col: Color) -> void:
	var h := r.size.y
	c.draw_style_box(box(DARK, h * 0.5, 0), r)
	var q := r.grow(-2.0)
	if v > 0.0:
		c.draw_style_box(box(col, q.size.y * 0.5, 0), Rect2(q.position, Vector2(maxf(q.size.y, q.size.x * clampf(v, 0.0, 1.0)), q.size.y)))
		c.draw_style_box(box(Color(1, 1, 1, 0.30), 2, 0), Rect2(q.position + Vector2(q.size.y * 0.4, 1.5), Vector2(maxf(1.0, q.size.x * clampf(v, 0.0, 1.0) - q.size.y * 0.8), 2)))


## Экран загрузки: название мира, забор из дощечек, который растёт по мере готовности, и совет.
static func loading(title: String) -> ColorRect:
	var back := ColorRect.new()
	back.color = Color("5a3a20")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.theme = theme()
	# Доски до самых краёв экрана, без рамки. Картинка двойного размера, как у всех дощечек.
	var p := TextureRect.new()
	p.texture = load("res://assets/ui/boards.png")
	p.stretch_mode = TextureRect.STRETCH_TILE
	p.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	p.modulate = Color(0.88, 0.86, 0.84)
	p.anchor_right = 2.0
	p.anchor_bottom = 2.0
	p.scale = Vector2(0.5, 0.5)
	back.add_child(p)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	c.add_child(v)
	var l := label(title, 36, IV, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var bar := Fence.new()
	bar.name = "bar"
	bar.custom_minimum_size = Vector2(620, 92)
	v.add_child(bar)
	back.set_meta("bar", bar)
	var t := Kit.wrap(Tips.wise(), 20, Color(IV, 0.9))
	t.custom_minimum_size = Vector2(760, 96)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var beat := Timer.new()
	beat.wait_time = 7.0
	beat.autostart = true
	beat.timeout.connect(func() -> void: t.text = Tips.wise(true))
	back.add_child(beat)
	return back


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


static func spacer(h := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(h, h)
	if h == 0.0:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


## Прокрутка пальцем без лишних рамок.
static func scroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.scroll_deadzone = 10
	return s


# --- нарисованные значки, центр в p, размер s (1 = 28 точек)


static func line(c: CanvasItem, p: Vector2, s: float, pts: Array, w: float, col: Color) -> void:
	var pen := Pen.new()
	pen.line(p, s, pts, w, col)
	pen.put(c)


## Несколько штрихов одной сеткой. Движок каждую черту и каждый кружок рисует отдельным вызовом, и значок бега стоил их восемнадцать.
## Край мягкий на FEATHER точек, как у самого движка.
class Pen:
	const FEATHER := 1.5
	const IN := 0.5  # подобрано наложением на то, как рисует черту сам движок
	const ROUND := 32
	var _p := PackedVector2Array()
	var _c := PackedColorArray()
	var _i := PackedInt32Array()

	func put(c: CanvasItem) -> void:
		if not _i.is_empty():
			RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), _i, _p, _c)

	func _dot(at: Vector2, col: Color) -> int:
		_p.append(at)
		_c.append(col)
		return _p.size() - 1

	func disc(o: Vector2, r: float, col: Color) -> void:
		r -= IN
		var clear := Color(col, 0.0)
		var at := _p.size()
		for k in ROUND:
			var d := Vector2.from_angle(k * TAU / ROUND)
			_dot(o + d * r, col)
			_dot(o + d * (r + FEATHER), clear)
		for k in ROUND:
			var a := at + k * 2
			var b := at + (k + 1) % ROUND * 2
			if k > 0 and k < ROUND - 1:
				_i.append_array([at, a, b])
			_i.append_array([a, a + 1, b + 1, a, b + 1, b])

	## Ломаная: на сгибе бока сходятся углом, концы и сгибы закрыты кружками.
	func line(p: Vector2, s: float, pts: Array, w: float, col: Color) -> void:
		var a := PackedVector2Array()
		for q: Array in pts:
			a.append(p + Vector2(q[0], q[1]) * s)
		var h := w * s * 0.5 - IN
		var clear := Color(col, 0.0)
		var n := a.size()
		var at := _p.size()
		for k in n:
			var x0 := (a[k] - a[maxi(k - 1, 0)]).normalized()
			var x1 := (a[mini(k + 1, n - 1)] - a[k]).normalized()
			if k == 0:
				x0 = x1
			elif k == n - 1:
				x1 = x0
			var y := (x0.orthogonal() + x1.orthogonal()).normalized()
			y /= maxf(0.35, y.dot(x0.orthogonal()))
			for e: float in [h + FEATHER, h, -h, -h - FEATHER]:
				_dot(a[k] + y * e, col if absf(e) <= h else clear)
		for k in n - 1:
			for j in 3:
				var q := at + k * 4 + j
				_i.append_array([q, q + 4, q + 5, q, q + 5, q + 1])
		for q in a:
			disc(q, w * s * 0.5, col)


static func shape(c: CanvasItem, p: Vector2, s: float, pts: Array, col: Color) -> void:
	var a := PackedVector2Array()
	for q: Array in pts:
		a.append(p + Vector2(q[0], q[1]) * s)
	c.draw_colored_polygon(a, col)
	a.append(a[0])
	c.draw_polyline(a, col, 1.2, true)


static func glyph(c: CanvasItem, n: String, p: Vector2, s: float, col := IV) -> void:
	match n:
		"hand":
			var pen := Pen.new()
			for q: Array in [[[-7, 2], [-8, -11]], [[-2, 0], [-2, -15]], [[3.3, 0], [4, -13]], [[8, 3], [9.5, -7]], [[-9, 8], [-15, 1]]]:
				pen.line(p, s, q, 4.6, col)
			pen.put(c)
			c.draw_style_box(box(col, 7 * s, 0), Rect2(p + Vector2(-10, -1) * s, Vector2(20.5, 16) * s))
		"bag":
			c.draw_arc(p + Vector2(0, -11) * s, 5.6 * s, PI, TAU, 12, col, 2.8 * s, true)
			c.draw_style_box(box(col, 7 * s, 0), Rect2(p + Vector2(-12, -12) * s, Vector2(24, 25) * s))
			line(c, p, s, [[-11, -3], [11, -3]], 1.8, Color(INK, 0.55))
			c.draw_style_box(box(Color(0, 0, 0, 0), 2.5 * s, 0, 2, Color(INK, 0.75)), Rect2(p + Vector2(-7.5, 1.5) * s, Vector2(15, 7.5) * s))
		"drop":
			shape(c, p, s, [[0, -14], [5, -6], [8.5, 1], [8.5, 6], [5, 11], [0, 13], [-5, 11], [-8.5, 6], [-8.5, 1], [-5, -6]], col)
		"heart":
			shape(c, p, s, [[0, 11], [-9, 3], [-12, -3], [-10.5, -9], [-6, -11], [-2, -9.5], [0, -6], [2, -9.5], [6, -11], [10.5, -9], [12, -3], [9, 3]], col)
		"bolt":
			shape(c, p, s, [[3, -13], [-8, 2], [-1, 2], [-3, 13], [8, -3], [1, -3]], col)
		"food":
			c.draw_circle(p + Vector2(-3, -3) * s, 8.5 * s, col, true, -1.0, true)
			line(c, p, s, [[3, 3], [11, 11]], 4.0, col)
			c.draw_circle(p + Vector2(12, 9) * s, 3 * s, col, true, -1.0, true)
			c.draw_circle(p + Vector2(9, 12) * s, 3 * s, col, true, -1.0, true)
		"cold":
			for k in 6:
				var a := k * PI / 3.0
				var d := Vector2(sin(a), -cos(a))
				var e := Vector2(d.y, -d.x)
				c.draw_line(p, p + d * 11.0 * s, col, 2.1 * s, true)
				c.draw_line(p + d * 6.4 * s, p + (d * 9.5 + e * 3.4) * s, col, 2.0 * s, true)
				c.draw_line(p + d * 6.4 * s, p + (d * 9.5 - e * 3.4) * s, col, 2.0 * s, true)
		"air":
			for q: Array in [[-4, 3, 7.0], [6, -4, 4.5], [5, 8, 3.0]]:
				c.draw_arc(p + Vector2(q[0], q[1]) * s, q[2] * s, 0, TAU, 20, col, 2.4 * s, true)
		"sun":
			c.draw_circle(p, 6 * s, col, true, -1.0, true)
			for k in 8:
				var d := Vector2.from_angle(k * PI / 4.0)
				c.draw_line(p + d * 9.0 * s, p + d * 12.0 * s, col, 2.3 * s, true)
		"leaf":
			shape(c, p, s, [[6, -12], [9, -3], [6, 5], [-2, 9], [-7, 5], [-8, -2], [-3, -9]], col)
			line(c, p, s, [[3, -6], [-8, 12]], 1.8, col.darkened(0.45))
		"bud":
			line(c, p, s, [[0, 13], [0, -2]], 2.4, col)
			shape(c, p, s, [[0, 0], [-10, -2], [-12, -10], [-4, -9]], col)
			shape(c, p, s, [[0, -3], [9, -5], [12, -13], [4, -12]], col)
		"gear":
			c.draw_arc(p, 7 * s, 0, TAU, 24, col, 3.4 * s, true)
			for k in 8:
				var d := Vector2.from_angle(k * PI / 4.0 + 0.2)
				c.draw_line(p + d * 8.0 * s, p + d * 12.0 * s, col, 4.0 * s, true)
		"up":
			line(c, p, s, [[0, 11], [0, -10]], 4.2, col)
			line(c, p, s, [[-8, -2], [0, -11], [8, -2]], 4.2, col)
		"down":
			line(c, p, s, [[0, -11], [0, 10]], 4.2, col)
			line(c, p, s, [[-8, 2], [0, 11], [8, 2]], 4.2, col)
		"toss":
			# Дуга броска и земля, куда вещь упадёт.
			c.draw_arc(p + Vector2(-1, 6) * s, 11.0 * s, -PI * 0.98, -PI * 0.12, 20, col, 4.0 * s, true)
			shape(c, p, s, [[3.5, 2], [15.5, -0.5], [11, 11]], col)
			line(c, p, s, [[-13, 14], [13, 14]], 3.0, col)
		"turn":
			c.draw_arc(p, 9.5 * s, -PI * 0.9, PI * 0.55, 24, col, 3.4 * s, true)
			var e := p + Vector2.from_angle(PI * 0.55) * 9.5 * s
			shape(c, e, s, [[-7, 0], [3, -6], [3, 6]], col)
		"free":
			for q: Array in [[-7, -7], [7, -7], [-7, 7], [7, 7]]:
				c.draw_style_box(box(Color(0, 0, 0, 0), 2 * s, 0, 2, col), Rect2(p + (Vector2(q[0], q[1]) - Vector2(5, 5)) * s, Vector2(10, 10) * s))
		"talk":
			c.draw_style_box(box(col, 7 * s, 0), Rect2(p + Vector2(-13, -11) * s, Vector2(26, 18) * s))
			shape(c, p, s, [[-6, 6], [2, 6], [-7, 14]], col)
			for x in 3:
				c.draw_circle(p + Vector2(-6 + x * 6, -2) * s, 1.9 * s, INK, true, -1.0, true)
		"jump", "crouch":
			var j := n == "jump"
			var pen := Pen.new()
			pen.disc(p + Vector2(2 if j else 5, -17) * s, 4.7 * s, col)
			var g: Array = [[[1, -9], [-1, 3]], [[-1, 3], [7, 8], [4, 16]], [[-1, 3], [-7, 9], [-13, 8]], [[1, -8], [10, -12], [12, -19]], [[1, -8], [-7, -5], [-11, -11]]] if j else [[[2, -9], [-6, 3]], [[-6, 3], [6, 4], [4, 15], [9, 15]], [[-6, 3], [-4, 14], [-12, 14]], [[2, -8], [10, 0], [14, -3]]]
			for q: Array in g:
				pen.line(p, s, q, 4.6, col)
			pen.put(c)
		"check":
			line(c, p, s, [[-9, 1], [-3, 8], [10, -7]], 4.0, col)
		"more":
			for x in 3:
				c.draw_circle(p + Vector2(-9 + x * 9, 0) * s, 3.2 * s, col, true, -1.0, true)
		_:
			Glyphs.draw(c, n, p, s, col)


## Значок действия или предмета.
static func icon(c: CanvasItem, id: String, p: Vector2, size: float, col := IV, faint := 1.0) -> void:
	if id.begins_with("@"):
		glyph(c, id.substr(1), p, size / 34.0, col)
		return
	var t := G.icon("flame" if id == "f_fire" else id)
	if t:
		c.draw_texture_rect(t, Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(1, 1, 1, faint))
	else:
		glyph(c, "hand", p, size / 34.0, col)
