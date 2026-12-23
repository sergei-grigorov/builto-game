class_name RecipeCell
extends Control
## Плитка рецепта.

signal tapped(r: Dictionary)

var recipe: Dictionary
var ready_now := false
var picked := false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_PASS


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var a := 1.0 if ready_now else 0.45
	draw_style_box(Kit.box(Color(1, 1, 1, 0.12 if ready_now else 0.05), 14, 0, 3 if picked else 0, Kit.AC), r)
	var t := G.icon(recipe.out)
	if t:
		draw_texture_rect(t, Rect2(size.x * 0.5 - 27, 5, 54, 54), false, Color(1, 1, 1, a))
	var s: String = Items.title(recipe.out)
	if int(recipe.n) > 1:
		s += " ×%d" % int(recipe.n)
	draw_multiline_string(Kit.font(), Vector2(5, 71), s, HORIZONTAL_ALIGNMENT_CENTER, size.x - 10, 12, 2, Color(Kit.IV, a), TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and Rect2(Vector2.ZERO, size).has_point(e.position):
		G.snd.ui("ui", -12.0)
		tapped.emit(recipe)
