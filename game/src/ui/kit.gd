class_name Kit
## Общий вид интерфейса: цвета, шрифт, панели, кнопки и нарисованные значки.

const IV := Color(0.98, 0.96, 0.90)
const INK := Color(0.13, 0.11, 0.09)
const AC := Color(0.96, 0.70, 0.28)
const RED := Color(0.95, 0.36, 0.32)
const GREEN := Color(0.62, 0.84, 0.40)
const BLUE := Color(0.46, 0.74, 0.92)

static var _font: Font
static var _bold: Font
static var _boxes: Dictionary = {}


static func font(bold := true) -> Font:
	if _font == null:
		var f: Font = load("res://assets/fonts/Montserrat.ttf")
		var a := FontVariation.new()
		a.base_font = f
		a.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 520}
		_font = a
		var b := FontVariation.new()
		b.base_font = f
		b.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 720}
		_bold = b
	return _bold if bold else _font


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


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(false)
	t.default_font_size = 18
	t.set_color("font_color", "Label", IV)
	for c: String in ["Button", "OptionButton"]:
		t.set_font("font", c, font())
		t.set_font_size("font_size", c, 18)
		t.set_stylebox("normal", c, box(Color(1, 1, 1, 0.10), 14, 12))
		t.set_stylebox("hover", c, box(Color(1, 1, 1, 0.13), 14, 12))
		t.set_stylebox("pressed", c, box(Color(AC, 0.9), 14, 12))
		t.set_stylebox("disabled", c, box(Color(1, 1, 1, 0.04), 14, 12))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
		t.set_color("font_color", c, IV)
		t.set_color("font_hover_color", c, IV)
		t.set_color("font_pressed_color", c, INK)
		t.set_color("font_disabled_color", c, Color(IV, 0.35))
	for c: String in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", c, box(Color(0, 0, 0, 0.30), 12, 12))
		t.set_stylebox("focus", c, box(Color(0, 0, 0, 0.30), 12, 12, 2, AC))
		t.set_color("font_color", c, IV)
		t.set_color("font_placeholder_color", c, Color(IV, 0.4))
		t.set_font_size("font_size", c, 20)
	t.set_stylebox("panel", "PanelContainer", box(Color(INK, 0.86), 22, 18))
	t.set_stylebox("grabber_area", "HSlider", box(AC, 5, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(AC, 5, 0))
	var sl := box(Color(1, 1, 1, 0.16), 5, 0)
	sl.content_margin_top = 5
	sl.content_margin_bottom = 5
	t.set_stylebox("slider", "HSlider", sl)
	var gi := GradientTexture2D.new()
	gi.width = 34
	gi.height = 34
	gi.fill = GradientTexture2D.FILL_RADIAL
	gi.fill_from = Vector2(0.5, 0.5)
	gi.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.colors = PackedColorArray([IV, IV, Color(IV, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.86, 0.97])
	gi.gradient = g
	for n: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", gi)
	var sb := box(Color(1, 1, 1, 0.22), 4, 0)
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
	l.add_theme_font_size_override("font_size", size)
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
		b.add_theme_stylebox_override("normal", box(AC, 16, 12))
		b.add_theme_stylebox_override("hover", box(AC.lightened(0.08), 16, 12))
		b.add_theme_stylebox_override("pressed", box(AC.darkened(0.12), 16, 12))
		b.add_theme_color_override("font_color", INK)
		b.add_theme_color_override("font_hover_color", INK)
	b.pressed.connect(func() -> void:
		if G.snd:
			G.snd.ui("ui", -8.0)
		fn.call())
	return b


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
	var a := PackedVector2Array()
	for q: Array in pts:
		a.append(p + Vector2(q[0], q[1]) * s)
	if a.size() == 2:
		c.draw_line(a[0], a[1], col, w * s, true)
	else:
		c.draw_polyline(a, col, w * s, true)
	for q in a:
		c.draw_circle(q, w * s * 0.5, col, true, -1.0, true)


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
			for q: Array in [[[-7, 2], [-8, -11]], [[-2, 0], [-2, -15]], [[3.3, 0], [4, -13]], [[8, 3], [9.5, -7]], [[-9, 8], [-15, 1]]]:
				line(c, p, s, q, 4.6, col)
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
		"turn":
			c.draw_arc(p, 9.5 * s, -PI * 0.9, PI * 0.55, 24, col, 3.4 * s, true)
			var e := p + Vector2.from_angle(PI * 0.55) * 9.5 * s
			shape(c, e, s, [[-7, 0], [3, -6], [3, 6]], col)
		"tilt":
			c.draw_set_transform(p, -0.6)
			c.draw_style_box(box(col, 2 * s, 0), Rect2(Vector2(-13, -3.5) * s, Vector2(26, 7) * s))
			c.draw_set_transform(Vector2.ZERO)
			line(c, p, s, [[-12, 12], [12, 12]], 2.6, col)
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
			c.draw_circle(p + Vector2(2 if j else 5, -17) * s, 4.7 * s, col, true, -1.0, true)
			var g: Array = [[[1, -9], [-1, 3]], [[-1, 3], [7, 8], [4, 16]], [[-1, 3], [-7, 9], [-13, 8]], [[1, -8], [10, -12], [12, -19]], [[1, -8], [-7, -5], [-11, -11]]] if j else [[[2, -9], [-6, 3]], [[-6, 3], [6, 4], [4, 15], [9, 15]], [[-6, 3], [-4, 14], [-12, 14]], [[2, -8], [10, 0], [14, -3]]]
			for q: Array in g:
				line(c, p, s, q, 4.6, col)
		"check":
			line(c, p, s, [[-9, 1], [-3, 8], [10, -7]], 4.0, col)
		"more":
			for x in 3:
				c.draw_circle(p + Vector2(-9 + x * 9, 0) * s, 3.2 * s, col, true, -1.0, true)


## Значок действия или предмета.
static func icon(c: CanvasItem, id: String, p: Vector2, size: float, col := IV) -> void:
	if id.begins_with("@"):
		glyph(c, id.substr(1), p, size / 34.0, col)
		return
	var t := G.icon("flame" if id == "f_fire" else id)
	if t:
		c.draw_texture_rect(t, Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), false)
	else:
		glyph(c, "hand", p, size / 34.0, col)
