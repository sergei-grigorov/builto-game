class_name Pad
extends Control
## Игровой экран: движение, взгляд, главная кнопка, пояс, часы, шкалы. Рисуется целиком здесь.
## Слева дощечка с рюкзаком и сердцем, рядом часы, справа дощечка с едой, водой, силами и теплом.

const R := 74.0
const SLOT := 62.0
const GAP := 8.0
const LK := 0.36  # во сколько раз дощечки меньше своих картинок
const RK := 0.315
## Шкалы правой дощечки в точках картинки: значок, верх, левый и правый край полоски.
const TUBES: Dictionary = {
	"food": [Vector2(82, 95), 60.0, 170.0, 464.0, "food"], "drop": [Vector2(570, 94), 60.0, 652.0, 946.0, "drop"],
	"bolt": [Vector2(82, 240), 206.0, 170.0, 464.0, "bolt"], "cold": [Vector2(570, 238), 206.0, 652.0, 946.0, "heat"],
}

var _move_id := -1
var _move_at := Vector2.ZERO
var _stick := Vector2.ZERO
var _look_id := -1
var _btn: Dictionary = {}  # палец -> имя кнопки
var _tap: Dictionary = {}  # палец -> [место, время, сдвиг]
var _gauge: Dictionary = {}  # имя -> [значение, видимость]
var _toasts: Array[Dictionary] = []
var _got: Array[Dictionary] = []
var _hurt := 0.0
var _sel_t := 0.0
var _safe := Vector4()
var _press := 0.0
var _hold := {}
var _main_scale := 1.0
var _toss_t := 0.0
var _toss_id := ""
const DRIFT := 16.0  # сдвинулся дальше - это уже не нажатие
var _faces: Dictionary = {}
var small := Scatter.new(self)
var _shown: Dictionary = {}  # место -> подпись
var _new: Dictionary = {}  # место -> до какой миллисекунды подпись считается новой
var _c: CanvasItem  # куда рисуем сейчас


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for k: String in ["heart", "food", "drop", "bolt", "cold", "air"]:
		_gauge[k] = [1.0, 0.0]
	for n: String in _layers():
		var f := Face.new()
		f.pad = self
		f.fn = _layers()[n]
		add_child(f)
		_faces[n] = f
	_safe_area()
	get_viewport().size_changed.connect(_safe_area)


func _safe_area() -> void:
	var win := Vector2(DisplayServer.window_get_size())
	var a := DisplayServer.get_display_safe_area()
	if a.size.x <= 0 or win.x <= 0 or not OS.has_feature("mobile"):
		_safe = Vector4()
		return
	var k := get_viewport_rect().size.x / win.x
	_safe = Vector4(maxf(0, a.position.x) * k, maxf(0, a.position.y) * k, maxf(0, win.x - a.end.x) * k, maxf(0, win.y - a.end.y) * k)


func main_at() -> Vector2:
	return Vector2(size.x - 158 - _safe.z, size.y - 146)


## Вторая большая кнопка: следующее по важности действие, над главной.
func second_at() -> Vector2:
	return main_at() - Vector2(0, 160)


## Третья - ещё выше, под рюкзаком.
func third_at() -> Vector2:
	return main_at() - Vector2(0, 314)


func _jump_at() -> Vector2:
	return main_at() + Vector2(-126, -92)


func _crouch_at() -> Vector2:
	return main_at() + Vector2(-126, 18)


## Выбросить то, что в руках: большая кнопка левее прыжка и приседа, над поясом.
func _toss_at() -> Vector2:
	return main_at() + Vector2(-248, -34)


func _can_toss() -> bool:
	return not G.player.bag.hand().is_empty()


func _bag_at() -> Vector2:
	return Vector2(size.x - 54 - _safe.z, 160)


## Кнопка приказов: видна, когда есть кому приказывать.
func _order_at() -> Vector2:
	return _bag_at() - Vector2(86, 0)


func _has_men() -> bool:
	return G.folk != null and (Enlist.on or not G.folk.squad.mates.is_empty() or G.folk.fleet.crews().any(func(s: Squad) -> bool: return not s.mates.is_empty()))


func _left_rect() -> Rect2:
	return Rect2(Vector2(10 + _safe.x, 8), Kit.pic("hud_left").get_size() * LK)


func _right_rect() -> Rect2:
	var s := Kit.pic("hud_right").get_size() * RK
	return Rect2(Vector2(size.x - 10 - _safe.z - s.x, 8), s)


func _belt_x() -> float:
	return size.x * 0.5 - (7 * SLOT + 6 * GAP + 18) * 0.5


func _slot_rect(i: int) -> Rect2:
	# 0 - левая рука, дальше петли пояса.
	return Rect2(_belt_x() + i * (SLOT + GAP) + (18.0 if i > 0 else 0.0), size.y - 80, SLOT, SLOT)


func _what(p: Vector2) -> String:
	if p.distance_to(main_at()) < 78.0:
		return "main"
	if not spot(1).is_empty() and p.distance_to(second_at()) < 66.0:
		return "act1"
	if not spot(2).is_empty() and p.distance_to(third_at()) < 64.0:
		return "act2"
	if p.distance_to(_jump_at()) < 46.0:
		return "jump"
	if p.distance_to(_crouch_at()) < 46.0:
		return "crouch"
	if _can_toss() and p.distance_to(_toss_at()) < 62.0:
		return "toss"
	if p.distance_to(_bag_at()) < 40.0 or _left_rect().has_point(p):
		return "bag"
	if _has_men() and p.distance_to(_order_at()) < 40.0:
		return "order"
	if p.x < _left_rect().end.x + 250.0 and p.y < 96.0:
		return "menu"
	for i in 7:
		if _slot_rect(i).grow_individual(4, 10, 4, 20).has_point(p):
			return "slot%d" % i
	return small.what(p)


## Подпись большой кнопки: без уточнений в скобках.
func big_name(i: int) -> String:
	var s := str(spot(i).n).get_slice(" (", 0)
	# Не влезает целиком - остаётся само дело, без подробностей после двоеточия.
	return s.get_slice(":", 0) if s.contains(":") and Kit.font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x > _tag_room(i) else s


func _tag_room(i: int) -> float:
	return 340.0 if i == 0 else size.x - _safe.z - 8.0 - (main_at().x - 80.0)


## Середина строки подписи. Длинная сдвигается: у главной влево от края экрана, у верхних вправо, чтобы не лечь на прыжок и малые.
func _tag_at(i: int) -> Vector2:
	var s: Vector2 = [main_at(), second_at(), third_at()][i]
	var half := Kit.font().get_string_size(big_name(i), HORIZONTAL_ALIGNMENT_LEFT, -1, _tag_size(i)).x * 0.5
	var y := s.y + (60.0 * _main_scale + 26.0 if i == 0 else 78.0)
	var far := size.x - _safe.z - 8.0 - half
	return Vector2(minf(s.x, far) if i == 0 else maxf(minf(s.x, far), s.x - 80.0 + half), y)


## Не помещается и со сдвигом - мельче.
func _tag_size(i: int) -> int:
	var wide := Kit.font().get_string_size(big_name(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	return 17 if wide <= _tag_room(i) else maxi(11, int(17.0 * _tag_room(i) / wide))


## Действие на этом месте: 0 - главная, 1 и 2 - большие над ней, дальше малые, см. Scatter. Пусто - кнопки нет.
func spot(i: int) -> Dictionary:
	var a := G.player.acts
	return a.list[a.face[i]] if i < a.face.size() and a.face[i] >= 0 and a.face[i] < a.list.size() else {}


func acts_shown() -> int:
	return maxi(0, G.player.acts.face.size() - Rank.BIG)


## Кнопка только что сменилась на такую, которую случайно нажимать жалко: палец летел к прежней.
func _sudden(i: int) -> bool:
	var a := spot(i)
	return (Time.get_ticks_msec() < int(_new.get(i, 0)) if i < Rank.BIG else small.sudden(i)) and (a.get("small", false) or a.get("low", false)) and not Rank.knob(a)


## Запомнить, где подпись сменилась.
func _watch() -> void:
	for i in Rank.BIG:
		var n: String = spot(i).get("n", "")
		if n != _shown.get(i, ""):
			if _shown.get(i, "") != "" and n != "":
				_new[i] = Time.get_ticks_msec() + 250
			_shown[i] = n


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or G.player == null:
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touch(t.index, t.position)
		else:
			_lift(t.index)
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index == _move_id:
			_stick = (d.position - _move_at) / R
		elif d.index == _look_id or _btn.get(d.index, "") in ["main", "act1", "act2", "jump", "crouch", "toss"]:
			G.player.aim_by(d.relative)
			if _tap.has(d.index):
				_tap[d.index][2] += d.relative.length()
	elif e is InputEventKey:
		_key(e)


func _touch(i: int, p: Vector2) -> void:
	var w := _what(p)
	if w != "":
		_btn[i] = w
		_hold[w] = true
		if not w in ["bag", "main"] and not w.begins_with("slot") and w != "more":
			Kit.click(-13.0)  # у рюкзака, ячеек и главного дела голос свой
		match w:
			"main":
				_press = 1.0
				G.player.acts.tap(0)
			"jump":
				G.player.want_jump = true
			"crouch":
				G.player.want_crouch = true
			"toss":
				# Бросает отдельное нажатие: повёл пальцем - значит, осматривается.
				_toss_t = 0.45
				_toss_id = G.player.bag.hand().id
				_tap[i] = [p, Time.get_ticks_msec(), 0.0]
			"bag":
				_clear_fingers()
				G.hud.open("bag")
			"order":
				_clear_fingers()
				G.hud.open("squad")
			"menu":
				_clear_fingers()
				G.hud.open("pause")
			_:
				if w.begins_with("act"):
					if not _sudden(int(w.substr(3))):
						G.player.acts.tap(int(w.substr(3)))
					small.open = 0.0
				elif w == "more":
					small.toggle()
					Kit.click(-11.0)
				elif w == "slot0":
					_swap_left()
				else:
					_tap[i] = [p, Time.get_ticks_msec(), 0.0]
					G.player.bag.sel = int(w.substr(4)) - 1
					_sel_t = 2.2
					G.player.acts.tilt = 0
					G.player.acts.pose = 0
					G.player.acts.turn = 0.0
					G.player.acts.held = false
					G.player.hands.cancel()
					G.player.bag.touch()
					Kit.click(-11.0)
		return
	if p.x < size.x * 0.42 and p.y > size.y * 0.30 and _move_id < 0:
		_move_id = i
		_move_at = p
		_stick = Vector2.ZERO
	elif _look_id < 0:
		_look_id = i
		_tap[i] = [p, Time.get_ticks_msec(), 0.0]


func _lift(i: int) -> void:
	if i == _move_id:
		_move_id = -1
		_stick = Vector2.ZERO
	if i == _look_id:
		_look_id = -1
		# Короткое касание мира - то же, что главная кнопка.
		var q: Array = _tap.get(i, [])
		if not q.is_empty() and q[2] < 14.0 and Time.get_ticks_msec() - q[1] < 260 and G.opt.get("tap", true):
			G.player.acts.tap(0)
			G.player.acts.release()
	if _btn.has(i):
		var w: String = _btn[i]
		_btn.erase(i)
		_hold.erase(w)
		if w == "main" or w.begins_with("act"):
			G.player.acts.release()
		match w:
			"jump":
				G.player.want_jump = false
			"crouch":
				G.player.want_crouch = false
			"toss":
				if _toss_t > 0.0 and _tap.has(i) and _tap[i][2] < DRIFT and Time.get_ticks_msec() - _tap[i][1] < 430 and _can_toss() and G.player.bag.hand().id == _toss_id:
					G.player.acts.toss_hand()
	_tap.erase(i)


func _clear_fingers() -> void:
	_toss_t = 0.0
	for i: int in _btn.keys():
		_lift(i)
	_move_id = -1
	_look_id = -1
	_stick = Vector2.ZERO
	if G.player:
		G.player.want_jump = false
		G.player.want_crouch = false
		G.player.want_run = false
		G.player.stick = Vector2.ZERO
		G.player.acts.release()


func _swap_left() -> void:
	var b := G.player.bag
	var t := b.left
	b.left = b.slots[b.sel]
	b.slots[b.sel] = t
	G.snd.ui("equip", -8.0)
	b.touch()


func _key(e: InputEventKey) -> void:
	if e.echo:
		return
	match e.physical_keycode:
		KEY_SPACE:
			G.player.want_jump = e.pressed
		KEY_C:
			G.player.want_crouch = e.pressed
		KEY_E:
			if e.pressed:
				G.player.acts.tap(0)
			else:
				G.player.acts.release()
		KEY_Q:
			if e.pressed:
				G.player.acts.toss_hand()
		KEY_TAB:
			if e.pressed:
				G.hud.open("bag")
		KEY_ESCAPE:
			if e.pressed:
				G.hud.open("pause")
	if e.pressed and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_6:
		G.player.bag.sel = e.physical_keycode - KEY_1
		G.player.bag.touch()


func toast(text: String, kind: String) -> void:
	for t in _toasts:
		if t.text == text:
			t.t = 3.2
			return
	_toasts.append({"text": text, "kind": kind, "t": 4.5 + text.length() * 0.04})
	if _toasts.size() > 5:
		_toasts.pop_front()


func got(id: String, n: int) -> void:
	for g in _got:
		if g.id == id:
			g.n += n
			g.t = 2.4
			return
	_got.append({"id": id, "n": n, "t": 2.4})
	if _got.size() > 5:
		_got.pop_front()


func flash(k: float) -> void:
	_hurt = clampf(_hurt + k / 40.0, 0.25, 0.9)


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"экран", since)


func _each_frame(dt: float) -> void:
	var p := G.player
	if p == null:
		return
	var kb := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if Input.is_physical_key_pressed(KEY_W): kb.y = -1
	if Input.is_physical_key_pressed(KEY_S): kb.y = 1
	if Input.is_physical_key_pressed(KEY_A): kb.x = -1
	if Input.is_physical_key_pressed(KEY_D): kb.x = 1
	if not G.game.auto:
		var s := _stick
		p.want_run = s.y < -1.12 or Input.is_physical_key_pressed(KEY_SHIFT)
		s = s.limit_length(1.0)
		if s.length() < 0.12:
			s = Vector2.ZERO
		p.stick = s if s != Vector2.ZERO else kb.limit_length(1.0)
	_press = move_toward(_press, 0.0, dt * 5.0)
	if _hold.has("toss"):
		# Держишь - вылетает одно за другим, пока такое же не кончится.
		_toss_t -= dt
		for i: int in _btn:
			if _btn[i] == "toss" and _tap.has(i) and _tap[i][2] >= DRIFT:
				_hold.erase("toss")  # палец ушёл: это взгляд
		if _hold.has("toss") and _toss_t <= 0.0 and _can_toss() and p.bag.hand().id == _toss_id:
			_toss_t = 0.16
			p.acts.toss_hand()
	_sel_t = maxf(0.0, _sel_t - dt)
	_hurt = move_toward(_hurt, 0.0, dt * 0.7)
	for t in _toasts.duplicate():
		t.t -= dt
		if t.t <= 0.0:
			_toasts.erase(t)
	for g in _got.duplicate():
		g.t -= dt
		if g.t <= 0.0:
			_got.erase(g)
	var v := {"heart": p.health / 100.0, "food": p.food / 100.0, "drop": p.thirst / 100.0, "bolt": p.energy / 100.0, "cold": p.warmth / 100.0, "air": p.air / 100.0}
	for k: String in v:
		var g: Array = _gauge[k]
		var low: float = {"heart": 0.98, "food": 0.45, "drop": 0.45, "bolt": 0.90, "cold": 0.80, "air": 0.99}[k]
		if absf(v[k] - g[0]) > 0.015 and (v[k] < 0.99):
			g[1] = maxf(g[1], 3.0)
		g[0] = lerpf(g[0], v[k], 1.0 - exp(-dt * 6.0))
		if v[k] < low:
			g[1] = maxf(g[1], 0.6)
		g[1] = maxf(0.0, g[1] - dt)
	_watch()
	small.step(dt)
	_refresh()


func _text(s: String, p: Vector2, sz: int, align := 0.0, c := Kit.IV, bold := true) -> void:
	var f := Kit.font(bold)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var q := p - Vector2(w * align, 0)
	_c.draw_string_outline(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 6, Color(0, 0, 0, 0.34 * c.a))
	_c.draw_string(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)


func _ring(p: Vector2, r: float, v: float, c: Color, w := 4.0) -> void:
	_c.draw_arc(p, r, 0, TAU, 40, Color(0, 0, 0, 0.28 * c.a), w, true)
	if v > 0.004:
		_c.draw_arc(p, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(v, 0.0, 1.0), 40, c, w, true)


## Слои экрана: каждый перерисовывается, только когда поменялось то, что он показывает.
func _layers() -> Dictionary:
	return {"veil": _veil, "panels": _panels, "aim": _aim, "stick": _stick_view, "belt": _belt, "main": _main, "small": func() -> void: small.draw(_c), "talk": _talk}


## От чего зависит вид слоя. Плавные величины огрублены до заметного глазу шага.
func _look_of(n: String) -> Array:
	var p := G.player
	var a := p.acts
	match n:
		"veil":
			return [snappedf(_hurt, 0.03), snappedf(minf(p.warmth, 30.0), 1.0), snappedf(p.doze, 0.03)]
		"panels":
			var q: Array = [snappedf(p.bag.weight(), 0.3), G.sky.clock_text(), G.sky.date_text(), snappedf(G.sky.hour(), 0.034)]
			var low := false
			for k: String in _gauge:
				q.append(snappedf(_gauge[k][0], 0.008))
				low = low or _gauge[k][0] < 0.22 and k != "air" and k != "heart"
			q.append(snappedf(clampf(_gauge.air[1] * 2.0, 0.0, 1.0), 0.1))
			q.append(snappedf(p.top_energy(), 1.0))
			q.append(fmod(Time.get_ticks_msec() * 0.001, 0.8) < 0.4 if low else false)
			q.append(_hold.has("bag"))
			q.append(Regard.here())
			q.append(_has_men())
			q.append(_hold.has("order"))
			if p.bag.count("compass") > 0:
				q.append(snappedf(p.yaw + (p.vehicle.global_basis.get_euler().y if p.vehicle else 0.0), 0.03))
			return q
		"aim":
			return [a.label, snappedf(a.bar, 0.01), snappedf(a._draw, 0.02)]
		"stick":
			return [_move_id >= 0, _move_at if _move_id >= 0 else Vector2.ZERO, _stick.snappedf(0.01), p.want_run]
		"belt":
			return [p.bag.left, p.bag.slots.slice(0, 6), p.bag.sel, snappedf(minf(_sel_t, 0.6), 0.05), _got.is_empty()]
		"main":
			var q: Array = [snappedf(_main_scale, 0.004), _hold.keys(), p.in_water, _can_toss()]
			for i in Rank.BIG:
				var x := spot(i)
				q.append([x.get("n", ""), x.get("ic", ""), x.has("off")])
			return q
		"small":
			return small.seen()
		"talk":
			var q: Array = [G.hud.tips.text(), snappedf(G.hud.tips.progress(), 0.02)]
			for t in _toasts:
				q.append([t.text, snappedf(minf(t.t, 0.5), 0.04)])
			for g in _got:
				q.append([g.id, g.n, snappedf(minf(g.t, 0.7), 0.05)])
			return q
	return []


const LAZY: Array[String] = ["veil", "panels"]  # часы, рюкзак и чаши меняются понемногу: смотреть, не пора ли перерисовать, хватает раза в три кадра
var _beat := 0
var _held_was := 0


func _refresh() -> void:
	var on := G.player.active
	_beat += 1
	var held := _hold.hash()
	var all := _beat % 3 == 0 or held != _held_was or G.player.bag.count("compass") > 0  # палец коснулся - отвечаем сразу; компас вертится плавно
	_held_was = held
	_main_scale = move_toward(lerpf(_main_scale, 0.93 if _hold.has("main") else 1.0, 0.35), 0.93 if _hold.has("main") else 1.0, 0.002)
	for n: String in _faces:
		var f: Face = _faces[n]
		f.visible = on
		if not on or not all and f.seen != 0 and n in LAZY:
			continue
		var h := [_look_of(n), size, _safe].hash()
		if h != f.seen:
			f.seen = h
			f.queue_redraw()


func _veil() -> void:
	var W := size.x
	var H := size.y
	if _hurt > 0.0:
		for i in 5:
			_c.draw_rect(Rect2(0, 0, W, H).grow(-i * 26.0), Color(0.75, 0.08, 0.05, _hurt * 0.13), false, 30.0)
	if G.player.warmth < 30.0:
		_c.draw_rect(Rect2(0, 0, W, H).grow(-10), Color(0.75, 0.88, 1.0, (30.0 - G.player.warmth) / 100.0), false, 44.0)
	if G.player.doze > 0.0:
		# Веки тяжелеют: темнота с мягким краем сходится сверху и снизу, середина остаётся видна.
		var k := smoothstep(0.0, 1.0, G.player.doze)
		var h := H * 0.42 * k
		var dark := Color(0.05, 0.03, 0.04, 0.92 * k)
		var clear := Color(dark, 0.0)
		for s: float in [0.0, 1.0]:
			var y0 := H * s
			var y1 := y0 + h * 0.45 * (1.0 - s * 2.0)
			var y2 := y0 + h * (1.0 - s * 2.0)
			_c.draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(W, y0), Vector2(W, y1), Vector2(0, y1)]), PackedColorArray([dark, dark, dark, dark]))
			_c.draw_polygon(PackedVector2Array([Vector2(0, y1), Vector2(W, y1), Vector2(W, y2), Vector2(0, y2)]), PackedColorArray([dark, dark, clear, clear]))


const AIM_W := 480.0


## Подпись под прицелом. Длинная строка переносится: по бокам от неё место кнопок.
func aim_lines() -> PackedStringArray:
	var out := PackedStringArray()
	# Справа строка не доходит до второго кольца малых кнопок, даже когда вырез экрана сдвинул их к середине.
	var room := minf(AIM_W, 2.0 * (main_at().x - 398.0 - size.x * 0.5))
	for l in G.player.acts.label.split("\n"):
		out.append_array(_wrap(Kit.font(), l, 16, room))
	return out


## Прицел и подпись.
func _aim() -> void:
	var mid := size * 0.5
	var acts := G.player.acts
	_c.draw_circle(mid, 3.4, Color(0, 0, 0, 0.28), true, -1.0, true)
	_c.draw_circle(mid, 2.3, Color(Kit.IV, 0.92), true, -1.0, true)
	if acts._draw >= 0.0:
		_ring(mid, 20, acts._draw, Kit.AC, 3.0)
	if acts.label != "":
		var y := mid.y + 46.0
		for l in aim_lines():
			_text(l, Vector2(mid.x, y), 16, 0.5, Color(Kit.IV, 0.95))
			y += 22.0
	if acts.bar >= 0.0:
		var bw := 120.0
		_c.draw_style_box(Kit.box(Color(0, 0, 0, 0.4), 4, 0), Rect2(mid.x - bw * 0.5, mid.y + 22, bw, 7))
		_c.draw_style_box(Kit.box(Kit.AC if acts.bar < 0.85 else Kit.GREEN, 4, 0), Rect2(mid.x - bw * 0.5, mid.y + 22, maxf(7.0, bw * clampf(acts.bar, 0, 1)), 7))


func _stick_view() -> void:
	var p := G.player
	var H := size.y
	var j := _move_at if _move_id >= 0 else Vector2(168 + _safe.x, H - 154)
	var run := p.want_run and _move_id >= 0
	_c.draw_circle(j, 72, Color(0.24, 0.14, 0.06, 0.30 if _move_id >= 0 else 0.16), true, -1.0, true)
	_c.draw_arc(j, 72, 0, TAU, 48, Color(Kit.AC if run else Color("e9c48c"), 0.85 if _move_id >= 0 else 0.45), 4.0, true)
	Kit.put(_c, "round_on" if run else "round", j + (_stick.limit_length(1.25) * R if _move_id >= 0 else Vector2.ZERO), 0.33, Color(1, 1, 1, 0.95 if _move_id >= 0 else 0.55))


## Подобранное, сообщения и подсказка.
func _talk() -> void:
	var W := size.x
	var H := size.y
	var gy := H - 104.0
	for i in range(_got.size() - 1, -1, -1):
		var g := _got[i]
		var al := clampf(g.t * 1.6, 0.0, 1.0)
		var s := "+%d %s" % [g.n, Items.title(g.id)]
		_text(s, Vector2(W * 0.5 + 14, gy), 16, 0.5, Color(Kit.IV, al))
		var t := G.icon(g.id)
		if t:
			var w := Kit.font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			_c.draw_texture_rect(t, Rect2(W * 0.5 + 14 - w * 0.5 - 32, gy - 20, 28, 28), false, Color(1, 1, 1, al))
		gy -= 28.0
	# Подсказка и сообщения столбиком у левого края, как в чате: старые выше, новые ниже.
	var notes: Array = []
	var tip: String = G.hud.tips.text()
	if tip != "":
		notes.append([tip, 1.0, Kit.BROWN, G.hud.tips.progress()])
	for t in _toasts:
		notes.append([t.text, clampf(t.t * 2.0, 0.0, 1.0), {"bad": Color("a8261a"), "ok": Color("2f6a16")}.get(t.kind, Kit.BROWN), -1.0])
	var f := Kit.font()
	var tall := 0.0
	for n: Array in notes:
		var lines := _wrap(f, n[0])
		n.append(lines)
		tall += lines.size() * 18.0 + (20.0 if float(n[3]) >= 0.0 else 14.0) + 5.0
	var y := clampf(H * 0.45 - tall * 0.5, _left_rect().end.y + 12.0, maxf(_left_rect().end.y + 12.0, H - 236.0 - tall))
	for n: Array in notes:
		y = _note(n, y)


const NOTE_W := 330.0


## Строки не длиннее столбика; длинное слово не режем.
func _wrap(f: Font, text: String, sz := 14, room := NOTE_W) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for w in text.split(" "):
		var next := w if line == "" else line + " " + w
		if line != "" and f.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > room:
			out.append(line)
			line = w
		else:
			line = next
	out.append(line)
	return out


## n: [текст, видимость, цвет, ход дела, строки]. Возвращает низ с отступом.
func _note(n: Array, y: float) -> float:
	var f := Kit.font()
	var lines: PackedStringArray = n[4]
	var al: float = n[1]
	var bar := float(n[3]) >= 0.0
	var w := 0.0
	for l in lines:
		w = maxf(w, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
	var r := Rect2(14.0 + _safe.x - (1.0 - al) * 30.0, y, w + 26.0, lines.size() * 18.0 + (20.0 if bar else 14.0))
	_c.draw_style_box(Kit.wood("plate", 0, al), r)
	for i in lines.size():
		_c.draw_string(f, r.position + Vector2(13, 20 + i * 18), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(n[2], al))
	if bar:
		var g := Rect2(r.position + Vector2(13, r.size.y - 11), Vector2(r.size.x - 26, 5))
		_c.draw_style_box(Kit.box(Color(Kit.BROWN, 0.25), 3, 0), g)
		_c.draw_style_box(Kit.box(Color("6aa02c"), 3, 0), Rect2(g.position, Vector2(maxf(5.0, g.size.x * clampf(n[3], 0.0, 1.0)), 5)))
	return r.end.y + 5.0


func _panels() -> void:
	var p := G.player
	# Рюкзак и сердце: бегунок показывает, сколько несёшь и сколько здоровья.
	var l := _left_rect()
	_c.draw_texture_rect(Kit.pic("hud_left"), l, false)
	var load_k := clampf(p.bag.weight() / Bag.LIMIT, 0.0, 1.0)
	for q: Array in [[90.0, load_k], [214.0, _gauge.heart[0]]]:
		Kit.put(_c, "marker", l.position + Vector2(lerpf(226.0, 690.0, clampf(q[1], 0.0, 1.0)), q[0]) * LK, LK)
	# Часы: спил со стрелками, рядом дощечка с датой.
	var c := Vector2(l.end.x + 46.0, 52)
	Kit.put(_c, "clock", c, 0.56)
	var hr := G.sky.hour()
	var ah := TAU * fmod(hr, 12.0) / 12.0 - PI * 0.5
	var am := TAU * fmod(hr, 1.0) - PI * 0.5
	_c.draw_line(c - Vector2.from_angle(ah) * 4.0, c + Vector2.from_angle(ah) * 15.0, Kit.DARK, 5.0, true)
	_c.draw_line(c - Vector2.from_angle(am) * 5.0, c + Vector2.from_angle(am) * 24.0, Kit.DARK, 3.2, true)
	_c.draw_circle(c, 4.0, Color("c9502e"), true, -1.0, true)
	var ct := G.sky.clock_text()
	var date := G.sky.date_text()
	var f := Kit.font()
	var w := maxf(118.0, f.get_string_size(date, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 24.0)
	var r := Rect2(c.x + 44.0, 24, w, 56)
	_c.draw_style_box(Kit.wood("plate", 0), r)
	_c.draw_string(f, r.position + Vector2(12, 26), ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Kit.BROWN)
	_c.draw_string(f, r.position + Vector2(12, 44), date, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Kit.BROWN, 0.9))
	var tw := f.get_string_size(ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	Kit.glyph(_c, ["bud", "sun", "leaf", "cold"][G.sky.season()], r.position + Vector2(12 + tw + 18, 19), 0.72, [Color("5a9a2a"), Color("d98a14"), Color("c8581c"), Color("4a86b8")][G.sky.season()])
	_regard(r.end.x, _right_rect().position.x - (0.0 if _gauge.air[1] <= 0.0 else 64.0))
	if p.bag.count("compass") > 0:
		var a := p.yaw
		if p.vehicle:
			a += p.vehicle.global_basis.get_euler().y
		var cc := Vector2(c.x, 124)
		Kit.put(_c, "round", cc, 0.24)
		var nd := Vector2.from_angle(a - PI * 0.5)
		_c.draw_colored_polygon(PackedVector2Array([cc + nd * 15.0, cc + nd.orthogonal() * 5.0, cc - nd.orthogonal() * 5.0]), Color("d0402e"))
		_c.draw_colored_polygon(PackedVector2Array([cc - nd * 15.0, cc + nd.orthogonal() * 5.0, cc - nd.orthogonal() * 5.0]), Kit.BROWN)
	# Еда, вода, силы, тепло.
	var rr := _right_rect()
	_c.draw_texture_rect(Kit.pic("hud_right"), rr, false)
	var blink := fmod(Time.get_ticks_msec() * 0.001, 0.8) < 0.4
	for k: String in TUBES:
		var q: Array = TUBES[k]
		var v: float = clampf(_gauge[k][0], 0.0, 1.0)
		var t := Kit.pic("f_" + str(q[4]))
		var h := float(t.get_height())
		var wide: float = (float(q[3]) - float(q[2])) * v
		if v > 0.01:
			wide = maxf(wide - 16.0, 76.0)
			var at: Vector2 = rr.position + Vector2(q[2] + 8.0, q[1]) * RK
			_c.draw_style_box(Kit.box(Kit.DARK, 16, 0), Rect2(at, Vector2(wide, h) * RK).grow(2.0))
			var cut := 37.0
			_c.draw_texture_rect_region(t, Rect2(at, Vector2(cut, h) * RK), Rect2(0, 0, cut, h))
			_c.draw_texture_rect_region(t, Rect2(at + Vector2(cut * RK, 0), Vector2(wide - cut * 2.0, h) * RK), Rect2(cut, 0, 38, h))
			_c.draw_texture_rect_region(t, Rect2(at + Vector2((wide - cut) * RK, 0), Vector2(cut, h) * RK), Rect2(112.0 - cut, 0, cut, h))
		if k == "bolt" and p.top_energy() < 98.5:
			_spent(rr.position + Vector2(q[2], q[1]) * RK, (float(q[3]) - float(q[2])) * RK, h * RK, p.top_energy() / 100.0)
		var g := Kit.pic("g_" + str(q[4]))
		Kit.put(_c, "g_" + str(q[4]), rr.position + q[0] * RK, minf(104.0 / g.get_height(), 104.0 / g.get_width()) * RK, Color(1, 1, 1, 0.35) if v < 0.22 and blink else Color.WHITE)
	# Воздух под водой.
	var air: Array = _gauge.air
	if air[1] > 0.0:
		var ap := Vector2(rr.position.x - 40.0, 52)
		var al := clampf(air[1] * 2.0, 0.0, 1.0)
		Kit.put(_c, "round", ap, 0.30, Color(1, 1, 1, al))
		_ring(ap, 22, air[0], Color(0.25, 0.62, 0.90, al), 5.0)
		Kit.glyph(_c, "air", ap, 0.72, Color(Kit.BROWN, al))
	# Рюкзак.
	var bp := _bag_at()
	Kit.put(_c, "round_on" if _hold.has("bag") else "round", bp, 0.37)
	Kit.put(_c, "bag", bp, 0.36)
	if _has_men():
		var op := _order_at()
		Kit.put(_c, "round_on" if _hold.has("order") else "round", op, 0.37)
		Kit.icon(_c, "@talk", op, 44.0, Kit.BROWN)


## Усталость отъела конец полоски сил: он серый и заштрихован, туда силы не дойдут, пока не поспишь.
func _spent(at: Vector2, wide: float, h: float, cap: float) -> void:
	var r := Rect2(at + Vector2(wide * cap + 2.0, 0), Vector2(maxf(6.0, wide * (1.0 - cap) - 4.0), h))
	_c.draw_style_box(Kit.box(Color("8d8074"), int(h * 0.5), 0), r)
	var x := r.position.x + h * 0.35
	while x < r.end.x - h * 0.30:
		_c.draw_line(Vector2(x, r.end.y - 3.0), Vector2(minf(x + h * 0.55, r.end.x - 2.0), r.position.y + 3.0), Color(Kit.DARK, 0.45), 2.0, true)
		x += 7.0


## Как относятся к игроку там, где он сейчас: шкала между дощечками, как у здоровья, и под ней имя деревни или отряда.
## Посередине шкалы - чужак. Один в глуши - ничего нет.
func _regard(from: float, to: float) -> void:
	var here := Regard.here()
	if here.is_empty() or to - from < 160.0:
		return
	var h := 68.0 * LK
	var bar := Rect2(from + 22.0, 24.0, to - from - 44.0, h)
	var name_y := bar.position.y + 14.0
	if here.size() > 1:
		var pic := Kit.pic("hud_bar")
		var cap := 39.0 * LK
		_c.draw_texture_rect_region(pic, Rect2(bar.position, Vector2(cap, h)), Rect2(0, 0, 39, 69))
		_c.draw_texture_rect_region(pic, Rect2(bar.position + Vector2(cap, 0), Vector2(bar.size.x - cap * 2.0, h)), Rect2(39, 0, 442, 69))
		_c.draw_texture_rect_region(pic, Rect2(Vector2(bar.end.x - cap, bar.position.y), Vector2(cap, h)), Rect2(481, 0, 39, 69))
		Kit.put(_c, "marker", bar.position + Vector2(lerpf(10.0, bar.size.x - 10.0, here[1] * 0.5 + 0.5), h * 0.5), LK)
		name_y = bar.end.y + 22.0
	_text(here[0], Vector2(bar.get_center().x, name_y), 18, 0.5)


func _belt() -> void:
	var b := G.player.bag
	for i in 7:
		var st: Dictionary = b.left if i == 0 else b.slots[i - 1]
		var r := _slot_rect(i)
		var on := i - 1 == b.sel
		_c.draw_style_box(Kit.wood("cell_on" if on else "cell_dim" if i == 0 and st.is_empty() else "cell", 0), r)
		if st.is_empty():
			if i == 0:
				Kit.glyph(_c, "hand", r.get_center() + Vector2(1, 0), 0.8, Color(Kit.IV, 0.55))
			continue
		item(_c, st, r)
	if _sel_t > 0.0 and not b.hand().is_empty() and _got.is_empty():
		_text(Items.title(b.hand().id), Vector2(size.x * 0.5, size.y - 96), 16, 0.5, Color(Kit.IV, clampf(_sel_t * 2.0, 0, 1)))


## Предмет в ячейке: картинка, число, износ, свежесть.
static func item(c: CanvasItem, st: Dictionary, r: Rect2) -> void:
	var t := G.icon(st.id)
	var d := Items.get_def(st.id)
	if t:
		c.draw_texture_rect(t, r.grow(-r.size.x * 0.17), false)
	else:
		c.draw_string(Kit.font(), r.position + Vector2(5, r.size.y * 0.6), str(d.get("n", st.id)).substr(0, 7), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 12, Kit.IV)
	if int(st.n) > 1:
		var f := Kit.font()
		var s := str(int(st.n))
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var q := Vector2(r.end.x - 7 - w, r.end.y - 7)
		c.draw_string_outline(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 6, Color(0, 0, 0, 0.6))
		c.draw_string(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Kit.IV)
	var k := -1.0
	var col := Kit.GREEN
	if d.has("dur") and st.has("d"):
		k = float(st.d) / float(d.dur)
	elif d.has("food") and st.has("f") and float(st.f) < 0.98:
		k = st.f
	elif d.has("burn") and st.has("x"):
		k = float(st.x) / float(d.burn)
	if k >= 0.0:
		col = Kit.GREEN if k > 0.5 else Kit.AC if k > 0.22 else Kit.RED
		c.draw_style_box(Kit.box(Color(0, 0, 0, 0.45), 2, 0), Rect2(r.position + Vector2(9, r.size.y - 6), Vector2(r.size.x - 18, 3)))
		c.draw_style_box(Kit.box(col, 2, 0), Rect2(r.position + Vector2(9, r.size.y - 6), Vector2(maxf(3, (r.size.x - 18) * k), 3)))


func _main() -> void:
	var a := main_at()
	var m := spot(0)
	var has := not m.is_empty()
	var off: bool = m.has("off")
	var r := 60.0 * _main_scale
	Kit.put(_c, "round_on" if has and not off else "round", a + Vector2(0, 2), r / 92.0, Color(1, 1, 1, 1.0 if has and not off else 0.62))
	if off:
		Kit.icon(_c, m.ic, a + Vector2(0, -2), 74.0 * _main_scale, Color(Kit.BROWN, 0.45), 0.45)
		_text(big_name(0), _tag_at(0), _tag_size(0), 0.5, Color(Kit.IV, 0.6))
	elif has:
		Kit.icon(_c, m.ic, a + Vector2(0, -2), 74.0 * _main_scale)
		_text(big_name(0), _tag_at(0), _tag_size(0), 0.5)
	else:
		Kit.glyph(_c, "hand", a, 1.5, Color(Kit.BROWN, 0.55))
	for q: Array in [[_jump_at(), "jump"], [_crouch_at(), "crouch"]]:
		var on := _hold.has(q[1])
		Kit.put(_c, "round_on" if on else "round", q[0], 0.37, Color(1, 1, 1, 0.94))
		var g: String = q[1]
		if G.player.in_water:
			g = "up" if g == "jump" else "down"
		Kit.glyph(_c, g, q[0] + Vector2(0, 1), 0.95, Kit.BROWN)
	if _can_toss():
		var s := _toss_at()
		var k := 0.93 if _hold.has("toss") else 1.0
		Kit.put(_c, "round_on" if _hold.has("toss") else "round", s, 50.0 * k / 92.0, Color(1, 1, 1, 0.97))
		Kit.glyph(_c, "toss", s + Vector2(0, -2), 1.45 * k, Kit.BROWN)
		_text(Lang.t("Выбросить"), s + Vector2(0, 50 + 23), 16, 0.5)
	for i in range(1, Rank.BIG):
		var s := second_at() if i == 1 else third_at()
		var q := spot(i)
		if q.is_empty():
			continue
		var on := _hold.has("act%d" % i)
		var k := 0.93 if on else 1.0
		var fade := 0.5 if q.has("off") else 1.0
		Kit.put(_c, "round_on" if on else "round", s, 54.0 * k / 92.0, Color(1, 1, 1, 0.97 if fade == 1.0 else 0.62))
		Kit.icon(_c, q.ic, s + Vector2(0, -2), 62.0 * k, Color(Kit.BROWN, fade), fade)
		_text(big_name(i), _tag_at(i), _tag_size(i), 0.5, Color(Kit.IV, fade))


## Один слой экрана.
class Face extends Control:
	var pad: Pad
	var fn: Callable
	var seen := 0

	func _ready() -> void:
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if G.player and G.player.active:
			pad._c = self
			fn.call()
