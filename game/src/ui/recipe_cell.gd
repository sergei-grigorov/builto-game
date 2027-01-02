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
	var a := 1.0 if ready_now else 0.55
	draw_style_box(Kit.wood("cell_on" if picked else "cell" if ready_now else "cell_dim", 0), r)
	var t := G.icon(recipe.out)
	if t:
		draw_texture_rect(t, Rect2(size.x * 0.5 - 22, 10, 44, 44), false, Color(1, 1, 1, a))
	var s: String = Items.title(recipe.out)
	if int(recipe.n) > 1:
		s += " ×%d" % int(recipe.n)
	draw_multiline_string(Kit.font(), Vector2(5, 71), s, HORIZONTAL_ALIGNMENT_CENTER, size.x - 10, 12, 2, Kit.BROWN if ready_now or picked else Color(Kit.IV, 0.8), TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and not Roll.busy and Rect2(Vector2.ZERO, size).has_point(e.position):
		G.snd.ui("ui", -12.0)
		tapped.emit(recipe)
