class_name Pad
extends Control
## Игровой экран: движение, взгляд, главная кнопка, пояс, часы, шкалы. Рисуется целиком здесь.

const R := 74.0
const SLOT := 62.0
const GAP := 8.0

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
	return Vector2(size.x - 52 - _safe.z, 50)


func _belt_x() -> float:
	return size.x * 0.5 - (7 * SLOT + 6 * GAP + 18) * 0.5


func _slot_rect(i: int) -> Rect2:
	# 0 - левая рука, дальше петли пояса.
	return Rect2(_belt_x() + i * (SLOT + GAP) + (18.0 if i > 0 else 0.0), size.y - 80, SLOT, SLOT)


func _pill_rect(i: int, w: float) -> Rect2:
	return Rect2(size.x - 26 - _safe.z - w, size.y - 356 - i * 54, w, 46)


func _pill_w(a: Dictionary) -> float:
	return Kit.font().get_string_size(a.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 64.0


func _what(p: Vector2) -> String:
	if p.distance_to(main_at()) < 78.0:
		return "main"
	if p.distance_to(_jump_at()) < 46.0:
		return "jump"
	if p.distance_to(_crouch_at()) < 46.0:
		return "crouch"
	if p.distance_to(_bag_at()) < 46.0:
		return "bag"
	if p.x < 220 + _safe.x and p.y < 90:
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


func _disc(p: Vector2, r: float, a := 0.46) -> void:
	draw_circle(p, r, Color(Kit.INK, a), true, -1.0, true)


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
	# Часы, дата и сезон.
	var x := 46.0 + _safe.x
	var c := Vector2(x, 50)
	_disc(c, 22)
	for k in 12:
		var d := Vector2.from_angle(k * PI / 6.0)
		draw_line(c + d * (16.0 if k % 3 else 14.5), c + d * 18.0, Color(Kit.IV, 0.75), 1.3 if k % 3 else 2.2, true)
	var hr := G.sky.hour()
	var ah := TAU * fmod(hr, 12.0) / 12.0 - PI * 0.5
	var am := TAU * fmod(hr, 1.0) - PI * 0.5
	draw_line(c, c + Vector2.from_angle(ah) * 8.5, Kit.IV, 3.0, true)
	draw_line(c, c + Vector2.from_angle(am) * 13.5, Kit.IV, 2.0, true)
	var ct := G.sky.clock_text()
	_text(ct, Vector2(x + 34, 49), 22)
	_text(G.sky.date_text(), Vector2(x + 34, 69), 13, 0.0, Color(Kit.IV, 0.92))
	var tw := Kit.font().get_string_size(ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var ic: String = ["bud", "sun", "leaf", "cold"][G.sky.season()]
	Kit.glyph(self, ic, Vector2(x + 34 + tw + 20, 41), 0.86, [Color("9fd36a"), Color("ffd45c"), Color("f58c33"), Color("dbf2ff")][G.sky.season()])
	if p.bag.count("compass") > 0:
		var a := p.yaw
		if p.vehicle:
			a += p.vehicle.global_basis.get_euler().y
		var cc := Vector2(x + 34 + tw + 66, 44)
		_disc(cc, 18)
		var nd := Vector2.from_angle(a - PI * 0.5)
		draw_colored_polygon(PackedVector2Array([cc + nd * 14.0, cc + nd.orthogonal() * 4.5, cc - nd.orthogonal() * 4.5]), Kit.RED)
		draw_colored_polygon(PackedVector2Array([cc - nd * 14.0, cc + nd.orthogonal() * 4.5, cc - nd.orthogonal() * 4.5]), Kit.IV)
	# Рюкзак с весом кольцом.
	var bp := _bag_at()
	var wk := p.bag.weight() / Bag.COMFORT
	_disc(bp, 27)
	_ring(bp, 27, wk, Kit.GREEN if wk < 0.85 else Kit.AC if wk <= 1.0 else Kit.RED)
	Kit.glyph(self, "bag", bp + Vector2(0, 2), 0.95)
	# Шкалы - только когда меняются.
	var gx := bp.x - 66.0
	for k: String in ["bolt", "heart", "food", "drop", "cold", "air"]:
		var g: Array = _gauge[k]
		if g[1] <= 0.0:
			continue
		var al := clampf(g[1] * 2.0, 0.0, 1.0)
		var col: Color = {"bolt": Color(1, 0.82, 0.32), "heart": Kit.RED, "food": Color("e8a35c"), "drop": Kit.BLUE, "cold": Color("cfe9ff"), "air": Color("bfe8f5")}[k]
		var low: bool = g[0] < 0.22 and fmod(Time.get_ticks_msec() * 0.001, 0.8) < 0.4
		col.a = al * (0.5 if low else 1.0)
		_disc(Vector2(gx, 50), 20, 0.46 * al)
		_ring(Vector2(gx, 50), 20, g[0], col, 3.6)
		Kit.glyph(self, k, Vector2(gx, 50), 0.70, col)
		gx -= 52.0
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
	draw_circle(j, 72, Color(1, 1, 1, 0.10 if _move_id >= 0 else 0.05), true, -1.0, true)
	draw_arc(j, 72, 0, TAU, 48, Color(Kit.AC if run else Kit.IV, 0.55 if _move_id >= 0 else 0.22), 2.0, true)
	draw_circle(j + (_stick.limit_length(1.25) * R if _move_id >= 0 else Vector2.ZERO), 29, Color(Kit.AC if run else Kit.IV, 0.62 if _move_id >= 0 else 0.25), true, -1.0, true)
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
	var ty := 44.0
	var tip: String = G.hud.tips.text()
	if tip != "":
		ty = _plate(tip, ty, 1.0, Kit.IV, 0.50, G.hud.tips.progress())
	for t in _toasts:
		var al := clampf(t.t * 2.0, 0.0, 1.0)
		ty = _plate(t.text, ty, al, {"bad": Color("ffb1a4"), "ok": Color("cdeca6")}.get(t.kind, Kit.IV), 0.40, -1.0)


func _plate(s: String, y: float, al: float, c: Color, dark: float, prog: float) -> float:
	var f := Kit.font()
	var maxw := size.x - 900.0
	var h := f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, maxw, 17).y
	var w := minf(maxw, f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, maxw, 17).x) + 40.0
	var r := Rect2(size.x * 0.5 - w * 0.5, y - 20, w, h + 16)
	draw_style_box(Kit.box(Color(Kit.INK, dark * al), 16, 0), r)
	draw_multiline_string(f, Vector2(size.x * 0.5 - maxw * 0.5, y + 5), s, HORIZONTAL_ALIGNMENT_CENTER, maxw, 17, -1, Color(c, al))
	if prog > 0.0:
		draw_style_box(Kit.box(Color(Kit.AC, 0.9), 2, 0), Rect2(r.position.x + 16, r.end.y - 5, (w - 32) * prog, 3))
	return r.end.y + 28.0


func _belt() -> void:
	var b := G.player.bag
	for i in 7:
		var st: Dictionary = b.left if i == 0 else b.slots[i - 1]
		var r := _slot_rect(i)
		var on := i - 1 == b.sel
		draw_style_box(Kit.box(Color(Kit.INK, 0.50), 15, 0, 3 if on else 2 if i == 0 else 0, Kit.AC if on else Color(Kit.IV, 0.5)), r)
		if st.is_empty():
			if i == 0:
				Kit.glyph(self, "hand", r.get_center() + Vector2(1, 0), 0.8, Color(Kit.IV, 0.35))
			continue
		item(self, st, r)
	if _sel_t > 0.0 and not b.hand().is_empty() and _got.is_empty():
		_text(Items.title(b.hand().id), Vector2(size.x * 0.5, size.y - 96), 16, 0.5, Color(Kit.IV, clampf(_sel_t * 2.0, 0, 1)))


## Предмет в ячейке: картинка, число, износ, свежесть.
static func item(c: CanvasItem, st: Dictionary, r: Rect2) -> void:
	var t := G.icon(st.id)
	var d := Items.get_def(st.id)
	if t:
		c.draw_texture_rect(t, r.grow(-r.size.x * 0.07), false)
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
	draw_circle(a + Vector2(0, 3), r + 2, Color(0, 0, 0, 0.25), true, -1.0, true)
	if has:
		for i in 6:
			var k := i / 5.0
			draw_circle(a + Vector2(-14, -18) * k * 0.55, r * (1.0 - k * 0.55), Color(0.90, 0.56, 0.18).lerp(Color(1.0, 0.76, 0.36), k), true, -1.0, true)
		Kit.icon(self, acts.list[0].ic, a + Vector2(0, -2), 74.0 * _main_scale)
		_text(acts.list[0].n, a + Vector2(0, r + 26), 17, 0.5)
	else:
		_disc(a, r, 0.32)
		Kit.glyph(self, "hand", a, 1.5, Color(Kit.IV, 0.45))
	for q: Array in [[_jump_at(), "jump"], [_crouch_at(), "crouch"]]:
		var on := _hold.has(q[1])
		_disc(q[0], 33, 0.62 if on else 0.44)
		var g: String = q[1]
		if G.player.in_water or G.player.vehicle and G.player.vehicle._wing > 0.0:
			g = "up" if g == "jump" else "down"
		Kit.glyph(self, g, q[0] + Vector2(0, 1), 1.0, Kit.AC if on else Kit.IV)
	for i in range(1, mini(5, acts.list.size())):
		var q := acts.list[i]
		var w := _pill_w(q)
		var rc := _pill_rect(i - 1, w)
		var on := _hold.has("act%d" % i)
		draw_style_box(Kit.box(Color(Kit.AC if on else Kit.INK, 0.85 if on else 0.52), 23, 0), rc)
		Kit.icon(self, q.ic, rc.position + Vector2(26, 23), 32.0, Kit.INK if on else Kit.IV)
		draw_string(Kit.font(), rc.position + Vector2(48, 29), q.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Kit.INK if on else Kit.IV)
