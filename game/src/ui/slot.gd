class_name Slot
extends Control
## Ячейка с предметом. Перетаскивание и касание.

signal tapped(s: Slot)

var get_st := Callable()  # () -> Dictionary
var set_st := Callable()  # (Dictionary) -> void
var allow := Callable()  # (Dictionary) -> bool
var picked := false
var hint := ""
var mark := false
var ghost := ""


static func make(g: Callable, s: Callable, size := 74.0) -> Slot:
	var q := Slot.new()
	q.get_st = g
	q.set_st = s
	q.custom_minimum_size = Vector2(size, size)
	return q


func st() -> Dictionary:
	return get_st.call()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(Kit.wood("cell_on" if picked else "cell" if mark or not st().is_empty() else "cell_dim", 0), r)
	var q := st()
	if not q.is_empty():
		Pad.item(self, q, r)
	elif ghost != "":
		Kit.icon(self, ghost, r.get_center(), size.x * 0.55, Color(Kit.BROWN, 0.35))
	if hint != "" and q.is_empty():
		draw_string(Kit.font(), Vector2(0, size.y - 9), hint, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, Color(Kit.BROWN, 0.8) if mark else Color(Kit.IV, 0.75))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		if Rect2(Vector2.ZERO, size).has_point(e.position) and not Roll.busy:
			tapped.emit(self)


func _get_drag_data(_p: Vector2) -> Variant:
	var q := st()
	if q.is_empty() or Roll.takes(self):
		return null
	var c := Control.new()
	var t := TextureRect.new()
	t.texture = G.icon(q.id)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.size = Vector2(84, 84)
	t.position = Vector2(-42, -66)
	c.add_child(t)
	set_drag_preview(c)
	return self


func _can_drop_data(_p: Vector2, d: Variant) -> bool:
	return d is Slot and d != self and (not allow.is_valid() or allow.call((d as Slot).st())) and (not (d as Slot).allow.is_valid() or st().is_empty() or (d as Slot).allow.call(st()))


func _drop_data(_p: Vector2, d: Variant) -> void:
	swap(d, self)


static func swap(a: Slot, b: Slot) -> void:
	var x := a.st()
	var y := b.st()
	if x.is_empty():
		return
	if not y.is_empty() and Bag.same(x, y) and Bag.limit_of(x) > 1:
		x.n = Bag.merge(y, x)
		a.set_st.call({} if int(x.n) <= 0 else x)
	else:
		a.set_st.call(y)
		b.set_st.call(x)
	G.snd.ui("ui", -12.0)
	G.player.bag.touch()
