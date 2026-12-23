class_name Plank
extends StyleBox
## Дощечка: картинка двойного размера режется на девять частей, под рамку можно подложить доски.

var tex: Texture2D
var cut := 36.0  # сколько точек картинки занимает угол
var under: Texture2D = null
var tint := Color.WHITE
var shade := Color(0.88, 0.86, 0.84)


static func make(name: String, corner: float, pad := 12.0, boards := false) -> Plank:
	var s := Plank.new()
	s.tex = load("res://assets/ui/%s.png" % name)
	s.cut = corner
	if boards:
		s.under = load("res://assets/ui/boards.png")
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s


func _draw(to: RID, rect: Rect2) -> void:
	var big := rect.size * 2.0
	RenderingServer.canvas_item_add_set_transform(to, Transform2D(0.0, Vector2(0.5, 0.5), 0.0, rect.position))
	if under:
		var r := Rect2(Vector2.ZERO, big).grow(-22.0)
		RenderingServer.canvas_item_add_nine_patch(to, r, Rect2(Vector2.ZERO, under.get_size()), under.get_rid(), Vector2.ZERO, Vector2.ZERO, RenderingServer.NINE_PATCH_TILE, RenderingServer.NINE_PATCH_TILE, true, shade * tint)
	var c := minf(cut, minf(big.x, big.y) * 0.5)
	RenderingServer.canvas_item_add_nine_patch(to, Rect2(Vector2.ZERO, big), Rect2(Vector2.ZERO, tex.get_size()), tex.get_rid(), Vector2(c, c), Vector2(c, c), RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH, under == null, tint)
	RenderingServer.canvas_item_add_set_transform(to, Transform2D.IDENTITY)
