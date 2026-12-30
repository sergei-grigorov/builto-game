extends SceneTree
## Две первые картинки игры, их показывает src/launch.gd: «сделано на Godot» (её же движок держит на экране, пока просыпается) и части
## знака студии, из которых src/ui/studio.gd складывает его под музыку.
## Знак Godot - tools/brand/godot.svg, (c) Andrea Calabró, CC BY 4.0, см. LOGO_LICENSE.txt рядом. Знак студии - tools/brand/maxchill.svg,
## свой рисунок; буквы обведены по шрифту Fredoka (OFL).

const SIZE := Vector2i(2400, 1080)  # как экран телефона: у движка картинка тянется до краёв, узор не режется
const PAPER := Color("eef4f7")
const Studio := preload("res://src/ui/studio.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _page("res://tools/brand/godot.svg", 980.0, 500.0, [["Made with Godot Engine", 46, Color("414042"), 790.0, 600], ["godotengine.org   ·   Godot logo © Andrea Calabró, CC BY 4.0", 24, Color("8b98a1"), 1010.0, 500]], "res://assets/first.png")
	_parts("res://tools/brand/maxchill.svg", "res://assets/studio.png")
	quit()


## Каждая часть знака - своя группа рисунка с именем. Кладём их рядом на прозрачную картинку.
func _parts(mark: String, path: String) -> void:
	var svg := FileAccess.get_file_as_string(mark)
	var head := svg.substr(0, svg.find(">") + 1)
	var cell: Dictionary = Studio.cells()
	var high := 0
	for c: Rect2i in cell.values():
		high = maxi(high, c.end.y)
	var sheet := Image.create_empty(Studio.ROW, high, false, Image.FORMAT_RGBA8)
	for n: String in Studio.PARTS:
		# Море - то же солнце другого цвета: показ открывает его снизу вверх.
		var from := "<g id=\"%s\">" % ("sun" if n == "sea" else n)
		var a := svg.find(from)
		if a < 0:
			push_error("в знаке студии нет части " + n)
			continue
		var body := svg.substr(a, svg.find("</g>", a) + 4 - a)
		if n == "sea":
			body = body.replace("#ffb648", "#2aa9bd")
		var im := Image.new()
		im.load_svg_from_string(head + body + "</svg>", Studio.FINE)
		im.convert(Image.FORMAT_RGBA8)
		var r := Rect2i(Vector2i(((Studio.PARTS[n] as Rect2).position * Studio.FINE).round()), (cell[n] as Rect2i).size)
		if not r.encloses(im.get_used_rect()):
			push_error("часть %s не влезла: %s в %s" % [n, im.get_used_rect(), r])
		sheet.blit_rect(im, r, (cell[n] as Rect2i).position)
	sheet.fix_alpha_edges()
	sheet.save_png(path)


## Лист: знак шириной wide по центру, серединой на высоте y, и подписи - [слова, кегль, цвет, высота, насколько жирно].
func _page(mark: String, wide: float, y: float, words: Array, path: String) -> void:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var on := Control.new()
	on.size = SIZE
	vp.add_child(on)
	var bg := ColorRect.new()
	bg.color = PAPER
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	on.add_child(bg)
	var svg := FileAccess.get_file_as_string(mark)
	var im := Image.new()
	im.load_svg_from_string(svg, 1.0)
	im.load_svg_from_string(svg, wide / im.get_width())
	var pic := TextureRect.new()
	pic.texture = ImageTexture.create_from_image(im)
	pic.position = (Vector2(SIZE.x * 0.5, y) - Vector2(im.get_size()) * 0.5).round()
	on.add_child(pic)
	for q: Array in words:
		var f := FontVariation.new()
		f.base_font = load("res://assets/fonts/Montserrat.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): q[4]}
		var l := Label.new()
		l.add_theme_font_override("font", f)
		l.add_theme_font_size_override("font_size", q[1])
		l.add_theme_color_override("font_color", q[2])
		l.text = q[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = float(q[3]) - int(q[1])
		l.offset_bottom = float(q[3]) + int(q[1])
		on.add_child(l)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := vp.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	shot.save_png(path)
	vp.queue_free()
