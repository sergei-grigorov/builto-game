class_name Roll
extends ScrollContainer
## Прокрутка пальцем. Вести можно с чего угодно: с кнопки, строки, ячейки, бегунка. Кнопки Godot забирают касание себе, и список под ними
## стоял; здесь в миг касания всё, что лежит в списке, начинает передавать палец дальше, а начатое нажатие отменяется, едва список поехал.
## Помещается всё без прокрутки - ничего не меняется: дрогнувший палец нажатия не сорвёт.

const GRIP := 14  # дальше этого, точек, палец уже ведёт, а не нажимает
const HOLD := 260  # подержал ячейку дольше, мс - поднимает вещь, а не листает
const OWN: Array[String] = ["ShipView", "HouseView", "MapView"]  # их самих вертят пальцем

static var busy := false  # палец листает: отпустили - не значит нажали
static var moved := Vector2.ZERO  # сколько палец прошёл от касания
static var _since := 0

var _from := Vector2.INF
var _bar: Range  # бегунок под пальцем
var _was := 0.0  # что на нём стояло
var _top := 0
var _mine := false  # бегунок отпущен, вместо него едет список


func _init() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	scroll_deadzone = GRIP
	scroll_started.connect(func() -> void: busy = true)


## Есть ли куда листать.
func over() -> bool:
	var b := get_v_scroll_bar()
	return b.max_value > b.page + 1.0


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press(make_input_local(e).position)
		else:
			_let_go()
	elif e is InputEventMouseMotion and _from != Vector2.INF:
		moved = make_input_local(e).position - _from
		if _bar != null:
			_steer()


func _press(p: Vector2) -> void:
	busy = false
	_from = Vector2.INF
	_bar = null
	_mine = false
	if not is_visible_in_tree() or not Rect2(Vector2.ZERO, size).has_point(p):
		return
	_from = p
	_top = scroll_vertical
	_since = Time.get_ticks_msec()
	moved = Vector2.ZERO
	scroll_deadzone = GRIP if over() else 100000
	if over():
		_relax(self, get_global_transform() * p)


## Всё, что лежит в списке, передаёт касание дальше. Бегунок и поле ввода держат его сами.
func _relax(n: Node, at: Vector2) -> void:
	for c in n.get_children():
		if c is Range:
			if (c as Range).is_visible_in_tree() and (c as Range).get_global_rect().has_point(at):
				_bar = c
				_was = (c as Range).value
		elif c is LineEdit or c is TextEdit or c.get_script() != null and (c.get_script() as Script).get_global_name() in OWN:
			continue
		else:
			if c is Control and (c as Control).mouse_filter == MOUSE_FILTER_STOP:
				(c as Control).mouse_filter = MOUSE_FILTER_PASS
			_relax(c, at)


## Палец начал с бегунка: вбок - двигает его, вверх и вниз - листает, а бегунок остаётся как был.
func _steer() -> void:
	if not _mine:
		if absf(moved.x) > GRIP and absf(moved.x) > absf(moved.y):
			_bar = null
			return
		if absf(moved.y) < GRIP or absf(moved.y) < absf(moved.x):
			return
		_mine = true
		busy = true
		if _bar is Slider:
			(_bar as Slider).editable = false
	_bar.value = _was
	scroll_vertical = _top - int(moved.y)


func _let_go() -> void:
	if _mine and is_instance_valid(_bar):
		if _bar is Slider:
			(_bar as Slider).editable = true
		_bar.value = _was
	_bar = null
	_mine = false
	_from = Vector2.INF


## Палец на ячейке c листает список, а не тащит из неё вещь: сразу повёл вверх или вниз. Подержал или повёл вбок - тащит.
static func takes(c: Node) -> bool:
	var p := c.get_parent()
	while p != null and not p is Roll:
		p = p.get_parent()
	return p != null and (p as Roll).over() and Time.get_ticks_msec() - _since < HOLD and absf(moved.y) > absf(moved.x)
