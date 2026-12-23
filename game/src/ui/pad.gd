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
var _gap := Vector2()  # свободное место наверху: от дощечки с датой до шкал справа
var _press := 0.0
var _hold := {}
var _main_scale := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for k: String in ["heart", "food", "drop", "bolt", "cold", "air"]:
		_gauge[k] = [1.0, 0.0]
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
	return Vector2(size.x - 158 - _safe.z, size.y - 160)


func _jump_at() -> Vector2:
	return main_at() + Vector2.from_angle(deg_to_rad(-101)) * 122.0


func _crouch_at() -> Vector2:
	return main_at() + Vector2.from_angle(deg_to_rad(-163)) * 122.0


func _bag_at() -> Vector2:
	return Vector2(size.x - 54 - _safe.z, 160)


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


func _pill_rect(i: int, w: float) -> Rect2:
	# Выше прыжка и ниже рюкзака, чтобы ни на что не наезжать.
	return Rect2(size.x - 26 - _safe.z - w, size.y - 376 - i * 48, w, 42)


func _pill_w(a: Dictionary) -> float:
	return Kit.font().get_string_size(a.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 64.0


func _what(p: Vector2) -> String:
	if p.distance_to(main_at()) < 78.0:
		return "main"
	if p.distance_to(_jump_at()) < 46.0:
		return "jump"
	if p.distance_to(_crouch_at()) < 46.0:
		return "crouch"
	if p.distance_to(_bag_at()) < 40.0 or _left_rect().has_point(p):
		return "bag"
	if p.x < _left_rect().end.x + 250.0 and p.y < 96.0:
		return "menu"
	for i in 7:
		if _slot_rect(i).grow_individual(4, 10, 4, 20).has_point(p):
			return "slot%d" % i
	var l := G.player.acts.list
	for i in range(1, mini(5, l.size())):
		if _pill_rect(i - 1, _pill_w(l[i])).grow(4).has_point(p):
			return "act%d" % i
	return ""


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
		elif d.index == _look_id or _btn.get(d.index, "") in ["main", "jump", "crouch"]:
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
		match w:
			"main":
				_press = 1.0
				if G.player.acts.list.is_empty():
					pass
				else:
					G.player.acts.press(0)
			"jump":
				G.player.want_jump = true
			"crouch":
				G.player.want_crouch = true
			"bag":
				_clear_fingers()
				G.hud.open("bag")
			"menu":
				_clear_fingers()
				G.hud.open("pause")
			_:
				if w.begins_with("act"):
					G.player.acts.press(int(w.substr(3)))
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
					G.snd.ui("ui", -16.0)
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
			G.player.acts.press(0)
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
	_tap.erase(i)


func _clear_fingers() -> void:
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
				G.player.acts.press(0)
			else:
				G.player.acts.release()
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
	_toasts.append({"text": text, "kind": kind, "t": 3.2 + text.length() * 0.03})
	if _toasts.size() > 3:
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
	queue_redraw()


func _text(s: String, p: Vector2, sz: int, align := 0.0, c := Kit.IV, bold := true) -> void:
	var f := Kit.font(bold)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var q := p - Vector2(w * align, 0)
	draw_string_outline(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 6, Color(0, 0, 0, 0.34 * c.a))
	draw_string(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)


func _ring(p: Vector2, r: float, v: float, c: Color, w := 4.0) -> void:
	draw_arc(p, r, 0, TAU, 40, Color(0, 0, 0, 0.28 * c.a), w, true)
	if v > 0.004:
		draw_arc(p, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(v, 0.0, 1.0), 40, c, w, true)


func _draw() -> void:
	var p := G.player
	if p == null or not p.active:
		return
	var W := size.x
	var H := size.y
	if _hurt > 0.0:
		for i in 5:
			var m := i * 26.0
			draw_rect(Rect2(m * 0.0, 0, W, H).grow(-m), Color(0.75, 0.08, 0.05, _hurt * 0.13), false, 30.0)
	if p.warmth < 30.0:
		draw_rect(Rect2(0, 0, W, H).grow(-10), Color(0.75, 0.88, 1.0, (30.0 - p.warmth) / 100.0), false, 44.0)
	_panels(p)
	# Прицел и подпись.
	var mid := Vector2(W, H) * 0.5
	var acts := p.acts
	draw_circle(mid, 3.4, Color(0, 0, 0, 0.28), true, -1.0, true)
	draw_circle(mid, 2.3, Color(Kit.IV, 0.92), true, -1.0, true)
	if acts._draw >= 0.0:
		_ring(mid, 20, acts._draw, Kit.AC, 3.0)
	if acts.label != "":
		var y := mid.y + 46.0
		for l in acts.label.split("\n"):
			_text(l, Vector2(mid.x, y), 16, 0.5, Color(Kit.IV, 0.95))
			y += 22.0
	if acts.bar >= 0.0:
		var bw := 120.0
		draw_style_box(Kit.box(Color(0, 0, 0, 0.4), 4, 0), Rect2(mid.x - bw * 0.5, mid.y + 22, bw, 7))
		draw_style_box(Kit.box(Kit.AC if acts.bar < 0.85 else Kit.GREEN, 4, 0), Rect2(mid.x - bw * 0.5, mid.y + 22, maxf(7.0, bw * clampf(acts.bar, 0, 1)), 7))
	# Движение.
	var j := _move_at if _move_id >= 0 else Vector2(168 + _safe.x, H - 154)
	var run := p.want_run and _move_id >= 0
	draw_circle(j, 72, Color(0.24, 0.14, 0.06, 0.30 if _move_id >= 0 else 0.16), true, -1.0, true)
	draw_arc(j, 72, 0, TAU, 48, Color(Kit.AC if run else Color("e9c48c"), 0.85 if _move_id >= 0 else 0.45), 4.0, true)
	Kit.put(self, "round_on" if run else "round", j + (_stick.limit_length(1.25) * R if _move_id >= 0 else Vector2.ZERO), 0.33, Color(1, 1, 1, 0.95 if _move_id >= 0 else 0.55))
	_belt()
	_main(acts)
	# Подобранное.
	var gy := H - 104.0
	for i in range(_got.size() - 1, -1, -1):
		var g := _got[i]
		var al := clampf(g.t * 1.6, 0.0, 1.0)
		var s := "+%d %s" % [g.n, Items.title(g.id)]
		_text(s, Vector2(W * 0.5 + 14, gy), 16, 0.5, Color(Kit.IV, al))
		var t := G.icon(g.id)
		if t:
			var w := Kit.font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_texture_rect(t, Rect2(W * 0.5 + 14 - w * 0.5 - 32, gy - 20, 28, 28), false, Color(1, 1, 1, al))
		gy -= 28.0
	# Сообщения и подсказка.
	var free := _gap if _gap.y - _gap.x > 380.0 else Vector2(20.0 + _safe.x, W - 20.0 - _safe.z)
	var ty := 34.0 if free == _gap else 144.0
	var tip: String = G.hud.tips.text()
	if tip != "":
		ty = _plate(tip, ty, free, 1.0, Kit.BROWN, G.hud.tips.progress())
	for t in _toasts:
		var al := clampf(t.t * 2.0, 0.0, 1.0)
		ty = _plate(t.text, ty, free, al, {"bad": Color("a8261a"), "ok": Color("2f6a16")}.get(t.kind, Kit.BROWN), -1.0)


func _panels(p: Player) -> void:
	# Рюкзак и сердце: бегунок показывает, сколько несёшь и сколько здоровья.
	var l := _left_rect()
	draw_texture_rect(Kit.pic("hud_left"), l, false)
	var load_k := clampf(p.bag.weight() / Bag.LIMIT, 0.0, 1.0)
	for q: Array in [[90.0, load_k], [214.0, _gauge.heart[0]]]:
		Kit.put(self, "marker", l.position + Vector2(lerpf(226.0, 690.0, clampf(q[1], 0.0, 1.0)), q[0]) * LK, LK)
	# Часы: спил со стрелками, рядом дощечка с датой.
	var c := Vector2(l.end.x + 46.0, 52)
	Kit.put(self, "clock", c, 0.56)
	var hr := G.sky.hour()
	var ah := TAU * fmod(hr, 12.0) / 12.0 - PI * 0.5
	var am := TAU * fmod(hr, 1.0) - PI * 0.5
	draw_line(c - Vector2.from_angle(ah) * 4.0, c + Vector2.from_angle(ah) * 15.0, Kit.DARK, 5.0, true)
	draw_line(c - Vector2.from_angle(am) * 5.0, c + Vector2.from_angle(am) * 24.0, Kit.DARK, 3.2, true)
	draw_circle(c, 4.0, Color("c9502e"), true, -1.0, true)
	var ct := G.sky.clock_text()
	var date := G.sky.date_text()
	var f := Kit.font()
	var w := maxf(118.0, f.get_string_size(date, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 24.0)
	var r := Rect2(c.x + 44.0, 24, w, 56)
	_gap = Vector2(r.end.x + 14.0, _right_rect().position.x - (14.0 if _gauge.air[1] <= 0.0 else 78.0))
	draw_style_box(Kit.wood("plate", 0), r)
	draw_string(f, r.position + Vector2(12, 26), ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Kit.BROWN)
	draw_string(f, r.position + Vector2(12, 44), date, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Kit.BROWN, 0.9))
	var tw := f.get_string_size(ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	Kit.glyph(self, ["bud", "sun", "leaf", "cold"][G.sky.season()], r.position + Vector2(12 + tw + 18, 19), 0.72, [Color("5a9a2a"), Color("d98a14"), Color("c8581c"), Color("4a86b8")][G.sky.season()])
	if p.bag.count("compass") > 0:
		var a := p.yaw
		if p.vehicle:
			a += p.vehicle.global_basis.get_euler().y
		var cc := Vector2(c.x, 124)
		Kit.put(self, "round", cc, 0.24)
		var nd := Vector2.from_angle(a - PI * 0.5)
		draw_colored_polygon(PackedVector2Array([cc + nd * 15.0, cc + nd.orthogonal() * 5.0, cc - nd.orthogonal() * 5.0]), Color("d0402e"))
		draw_colored_polygon(PackedVector2Array([cc - nd * 15.0, cc + nd.orthogonal() * 5.0, cc - nd.orthogonal() * 5.0]), Kit.BROWN)
	# Еда, вода, силы, тепло.
	var rr := _right_rect()
	draw_texture_rect(Kit.pic("hud_right"), rr, false)
	var blink := fmod(Time.get_ticks_msec() * 0.001, 0.8) < 0.4
	for k: String in TUBES:
		var q: Array = TUBES[k]
		var v: float = clampf(_gauge[k][0], 0.0, 1.0)
		var t := Kit.pic("f_" + str(q[4]))
		var h := float(t.get_height())
		var wide: float = (float(q[3]) - float(q[2])) * v
		if v > 0.01:
			wide = maxf(wide, 76.0)
			var at: Vector2 = rr.position + Vector2(q[2], q[1]) * RK
			var cut := 37.0
			draw_texture_rect_region(t, Rect2(at, Vector2(cut, h) * RK), Rect2(0, 0, cut, h))
			draw_texture_rect_region(t, Rect2(at + Vector2(cut * RK, 0), Vector2(wide - cut * 2.0, h) * RK), Rect2(cut, 0, 38, h))
			draw_texture_rect_region(t, Rect2(at + Vector2((wide - cut) * RK, 0), Vector2(cut, h) * RK), Rect2(112.0 - cut, 0, cut, h))
		var g := Kit.pic("g_" + str(q[4]))
		Kit.put(self, "g_" + str(q[4]), rr.position + q[0] * RK, minf(104.0 / g.get_height(), 104.0 / g.get_width()) * RK, Color(1, 1, 1, 0.35) if v < 0.22 and blink else Color.WHITE)
	# Воздух под водой.
	var air: Array = _gauge.air
	if air[1] > 0.0:
		var ap := Vector2(rr.position.x - 40.0, 52)
		var al := clampf(air[1] * 2.0, 0.0, 1.0)
		Kit.put(self, "round", ap, 0.30, Color(1, 1, 1, al))
		_ring(ap, 22, air[0], Color(0.25, 0.62, 0.90, al), 5.0)
		Kit.glyph(self, "air", ap, 0.72, Color(Kit.BROWN, al))
	# Рюкзак.
	var bp := _bag_at()
	Kit.put(self, "round_on" if _hold.has("bag") else "round", bp, 0.37)
	Kit.put(self, "bag", bp, 0.36)


## Дощечка с текстом посередине экрана, но не дальше свободного места free.
func _plate(s: String, y: float, free: Vector2, al: float, c: Color, prog: float) -> float:
	var f := Kit.font()
	var maxw := minf(560.0, free.y - free.x - 44.0)
	var box := f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, maxw, 17)
	var w := minf(maxw, box.x) + 44.0
	var x := clampf(size.x * 0.5, free.x + w * 0.5, free.y - w * 0.5)
	var r := Rect2(x - w * 0.5, y - 22, w, box.y + 24)
	draw_style_box(Kit.wood("plate", 0, al), r)
	draw_multiline_string(f, Vector2(x - maxw * 0.5, y + 5), s, HORIZONTAL_ALIGNMENT_CENTER, maxw, 17, -1, Color(c, al))
	if prog > 0.0:
		draw_style_box(Kit.box(Color(Kit.AC, 0.9), 2, 0), Rect2(r.position.x + 18, r.end.y - 11, (w - 36) * prog, 3))
	return r.end.y + 28.0


func _belt() -> void:
	var b := G.player.bag
	for i in 7:
		var st: Dictionary = b.left if i == 0 else b.slots[i - 1]
		var r := _slot_rect(i)
		var on := i - 1 == b.sel
		draw_style_box(Kit.wood("cell_on" if on else "cell_dim" if i == 0 and st.is_empty() else "cell", 0), r)
		if st.is_empty():
			if i == 0:
				Kit.glyph(self, "hand", r.get_center() + Vector2(1, 0), 0.8, Color(Kit.IV, 0.55))
			continue
		item(self, st, r)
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
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var q := Vector2(r.end.x - 7 - w, r.end.y - 7)
		c.draw_string_outline(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 6, Color(0, 0, 0, 0.6))
		c.draw_string(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Kit.IV)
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


func _main(acts: Acts) -> void:
	var a := main_at()
	var has := not acts.list.is_empty()
	var down := _hold.has("main")
	_main_scale = lerpf(_main_scale, 0.93 if down else 1.0, 0.35)
	var r := 60.0 * _main_scale
	Kit.put(self, "round_on" if has else "round", a + Vector2(0, 2), r / 92.0, Color(1, 1, 1, 1.0 if has else 0.62))
	if has:
		Kit.icon(self, acts.list[0].ic, a + Vector2(0, -2), 74.0 * _main_scale)
		_text(acts.list[0].n, a + Vector2(0, r + 26), 17, 0.5)
	else:
		Kit.glyph(self, "hand", a, 1.5, Color(Kit.BROWN, 0.55))
	for q: Array in [[_jump_at(), "jump"], [_crouch_at(), "crouch"]]:
		var on := _hold.has(q[1])
		Kit.put(self, "round_on" if on else "round", q[0], 0.37, Color(1, 1, 1, 0.94))
		var g: String = q[1]
		if G.player.in_water or G.player.vehicle and G.player.vehicle._wing > 0.0:
			g = "up" if g == "jump" else "down"
		Kit.glyph(self, g, q[0] + Vector2(0, 1), 0.95, Kit.BROWN)
	for i in range(1, mini(5, acts.list.size())):
		var q := acts.list[i]
		var w := _pill_w(q)
		var rc := _pill_rect(i - 1, w)
		var on := _hold.has("act%d" % i)
		draw_style_box(Kit.wood("plate_on" if on else "plate", 0), rc)
		Kit.icon(self, q.ic, rc.position + Vector2(26, 20), 28.0, Kit.BROWN)
		draw_string(Kit.font(), rc.position + Vector2(48, 27), q.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Kit.BROWN)
