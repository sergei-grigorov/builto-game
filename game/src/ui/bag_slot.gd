class_name BagSlot
extends Control
## Мешок на экране: чем полнее, тем выше земля в окошке.

const FRAME := Color(0.29, 0.165, 0.102, 0.75)
const BACK := Color(1.0, 0.98, 0.92, 0.3)
const SOIL := Color(0.843, 0.604, 0.361, 0.95)
const TEXT := Color(1.0, 0.98, 0.92)
const FONT_SIZE := 22
const INSET := 5.0

var _bag: Bag


func setup(bag: Bag) -> void:
	_bag = bag
	_bag.changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	if _bag == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var inside := size - Vector2(INSET, INSET) * 2.0
	var level := inside.y * _bag.fullness()
	draw_rect(Rect2(INSET, INSET + inside.y - level, inside.x, level), SOIL)
	draw_rect(Rect2(Vector2.ZERO, size), FRAME, false, 5.0)
	var caption := ("%.1f" % _bag.cubic_metres()).replace(".", ",") + " м³"
	var font := get_theme_default_font()
	var place := Vector2(0.0, size.y * 0.5 + FONT_SIZE * 0.35)
	draw_string_outline(
		font, place, caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, 6, FRAME
	)
	draw_string(font, place, caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, FONT_SIZE, TEXT)
