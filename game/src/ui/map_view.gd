class_name MapView
extends Control
## Карта мира: открыто только то, где побывал, остальное - чистый пергамент. Деревни, дом, суда и метки. Тянуть пальцем,
## масштаб кнопками. Карта в рюкзаке показывает ещё и места окрестных деревень.

const PX := 256

static var _cache: Dictionary = {}

var _mpp := 3.0
var _c := Vector2.ZERO
var _wait := {}
var _paper := false
var _veil: ImageTexture
var _veil_at := Rect2i()
var _villages: Array[Dictionary] = []


func _ready() -> void:
	_c = G.flat(G.player.global_position)
	clip_contents = true
	_villages = G.folk.around(G.player.global_position, 3, true, true)
	_paper = G.player.bag.count("map") > 0
	var v := VBoxContainer.new()
	v.position = Vector2(14, 14)
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	for q: Array in [["+", 0.6], ["-", 1.7]]:
		var b := Kit.button(q[0], func() -> void:
			_mpp = clampf(_mpp * float(q[1]), 1.0, 48.0)
			queue_redraw())
		b.custom_minimum_size = Vector2(56, 56)
		v.add_child(b)
	var m := Kit.button(Lang.t("Метка"), func() -> void:
		G.game.marks.append([_c.x, _c.y])
		queue_redraw())
	v.add_child(m)
	var x := Kit.button(Lang.t("Убрать"), func() -> void:
		for q: Array in G.game.marks.duplicate():
			if Vector2(q[0], q[1]).distance_to(_c) < 14.0 * _mpp:
				G.game.marks.erase(q)
		queue_redraw())
	v.add_child(x)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & 1:
		_c -= e.relative * _mpp
		queue_redraw()


func _level() -> float:
	return 2.0 if _mpp < 2.6 else 4.0 if _mpp < 5.2 else 8.0 if _mpp < 12.0 else 16.0 if _mpp < 24.0 else 32.0


func _tile(l: float, k: Vector2i) -> Texture2D:
	var key := "%d,%d,%d,%d" % [G.seed_value, int(l), k.x, k.y]
	if _cache.has(key):
		return _cache[key]
	if not _wait.has(key) and _wait.size() < 6:
		_wait[key] = true
		var w := G.world
		var me: WeakRef = weakref(self)  # карту могут закрыть раньше, чем плитка готова
		G.job(func() -> void:
			var d := w.render_map((k.x + 0.5) * PX * l, (k.y + 0.5) * PX * l, l, PX)
			var give := func() -> void:
				var m: MapView = me.get_ref()
				if m:
					m._got_tile(key, d)
			give.call_deferred())
	return null


func _got_tile(key: String, d: PackedByteArray) -> void:
	_wait.erase(key)
	if _cache.size() > 90:
		_cache.clear()
	_cache[key] = ImageTexture.create_from_image(Image.create_from_data(PX, PX, false, Image.FORMAT_RGB8, d))
	queue_redraw()


func _to(p: Vector2) -> Vector2:
	return size * 0.5 + (p - _c) / _mpp


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("cbb78f"))
	var l := _level()
	var s := PX * l
	var lo := (_c - size * 0.5 * _mpp) / s
	var hi := (_c + size * 0.5 * _mpp) / s
	for z in range(floori(lo.y), floori(hi.y) + 1):
		for x in range(floori(lo.x), floori(hi.x) + 1):
			var t := _tile(l, Vector2i(x, z))
			if t:
				draw_texture_rect(t, Rect2(_to(Vector2(x, z) * s), Vector2(s, s) / _mpp + Vector2(0.5, 0.5)), false, Color(1.0, 0.96, 0.88))
	_fog()
	var f := Kit.font()
	for v in _villages:
		if not v.seen and not G.game.been(G.flat(v.p)) and not _paper:
			continue
		if not v.seen and G.flat(v.p).distance_to(G.flat(G.player.global_position)) > 700.0:
			continue
		var p := _to(G.flat(v.p))
		for q: Array in [[-9, 4], [6, 6], [-1, -6]]:
			Kit.shape(self, p + Vector2(q[0], q[1]), 0.55, [[-9, 0], [0, -10], [9, 0], [9, 9], [-9, 9]], Color("8a3f2c") if v.seen else Color(0.54, 0.25, 0.17, 0.45))
		if v.seen:
			_tag(f, p + Vector2(0, 28), str(v.name) + (Lang.t(", брошено") if v.has("empty") else ""))
		else:
			_tag(f, p + Vector2(0, 28), "?")
	if G.player.home != Vector3.INF:
		var p := _to(G.flat(G.player.home))
		Kit.shape(self, p, 1.0, [[-10, 0], [0, -11], [10, 0], [7, 0], [7, 10], [-7, 10], [-7, 0]], Kit.AC)
		_tag(f, p + Vector2(0, 28), Lang.t("дом"))
	var k := G.folk.culprit.crew()
	for v: Node in G.game.vehicles.get_children():
		if v is Vehicle and (v as Vehicle).parts.size() > 0:
			var p := _to(G.flat((v as Vehicle).global_position))
			Kit.shape(self, p, 0.9, [[-11, 2], [11, 2], [7, 9], [-7, 9]], Color("4a2f1c"))
			Kit.shape(self, p, 0.9, [[0, 0], [0, -13], [8, -2]], Kit.IV)
			if (v as Vehicle).sunk:
				_tag(f, p + Vector2(0, 24), Lang.t("затонуло"))
			elif G.folk.fleet.of(v) != null and not G.folk.fleet.of(v).mates.is_empty():
				_tag(f, p + Vector2(0, 24), "«%s»" % G.folk.fleet.title(G.folk.fleet.of(v)))
			elif k.has("trip") and k.trip.ship == v:
				_tag(f, p + Vector2(0, 40), Lang.t("ты матрос") if k.trip.get("hired", false) else Lang.t("ты пассажир"))
	var own := G.folk.squad
	if not own.mates.is_empty() and own.mates.all(func(m: Dictionary) -> bool: return m.job != "follow"):
		var p := _to(G.flat(own.camp.at if not own.camp.is_empty() else G.vec(own.mates[0].at)))
		draw_line(p + Vector2(0, 9), p - Vector2(0, 14), Color("4a2f1c"), 2.5, true)
		Kit.shape(self, p, 0.9, [[0, -15], [13, -11], [0, -6]], Kit.AC)
		_tag(f, p + Vector2(0, 26), Lang.t("твой отряд: %d") % own.mates.size())
	if not own.mates.is_empty() and own.yard.at != Vector3.INF and (own.post.on() or own.mates.any(Outpost._builds)):
		var p := _to(G.flat(own.yard.at))
		Kit.shape(self, p, 0.8, [[-12, -2], [12, -2], [8, 7], [-8, 7]], Kit.AC)
		_tag(f, p + Vector2(0, 24), Lang.t("стройка"))
	if k.has("band"):
		var p := _to(G.flat((k.band as Gang.Band).at))
		draw_circle(p, 6, Color("8a3f2c"), true, -1.0, true)
		_tag(f, p + Vector2(0, 26), Lang.t("твоя артель"))
	for st: Dictionary in Treasure.charts():
		if st.has("klad") and not G.treasure.spent(st):
			_ring(f, Treasure.ring(st))
	for q in G.game.sacks:
		if is_instance_valid(q):
			var p := _to(G.flat(q.global_position))
			Kit.glyph(self, "bag", p, 0.6, Color("7a2a1a"))
			_tag(f, p + Vector2(0, 26), Lang.t("мешок"))
	for q: Array in G.game.marks:
		var p := _to(Vector2(q[0], q[1]))
		draw_circle(p, 8, Kit.RED, true, -1.0, true)
		draw_circle(p, 3, Kit.IV, true, -1.0, true)
	var me := _to(G.flat(G.player.global_position))
	var d := Vector2(-sin(G.player.yaw), -cos(G.player.yaw))
	draw_circle(me, 15, Color(Kit.INK, 0.35), true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([me + d * 14.0, me - d * 9.0 + d.orthogonal() * 8.0, me - d * 4.0, me - d * 9.0 - d.orthogonal() * 8.0]), Kit.IV)
	draw_line(size * 0.5 - Vector2(8, 0), size * 0.5 + Vector2(8, 0), Color(Kit.INK, 0.5), 1.5)
	draw_line(size * 0.5 - Vector2(0, 8), size * 0.5 + Vector2(0, 8), Color(Kit.INK, 0.5), 1.5)
	var bar := 100.0 if _mpp < 2.0 else 200.0 if _mpp < 5.0 else 500.0
	var q := Vector2(size.x - 24 - bar / _mpp, size.y - 24)
	draw_line(q, q + Vector2(bar / _mpp, 0), Kit.INK, 4.0)
	draw_string(f, q - Vector2(0, 8), Lang.t("%d м") % int(bar), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Kit.INK)


## Примерное место клада: красный круг чёрточками. Издали он не мельче значка.
func _ring(f: Font, q: Array) -> void:
	var p := _to(q[0])
	var r := maxf(float(q[1]) / _mpp, 16.0)
	draw_circle(p, r, Color(0.69, 0.16, 0.11, 0.13), true, -1.0, true)
	var n := clampi(int(r * TAU / 18.0), 8, 48)
	for i in n:
		draw_arc(p, r, i * TAU / n, (i + 0.6) * TAU / n, 6, Color("b02a1c"), 3.0, true)
	_tag(f, p + Vector2(0, r + 20), Lang.t("клад"))


## Неизведанное закрыто пергаментом с мягким краем.
func _fog() -> void:
	var cell: float = G.game.CELL
	var a := Vector2i(((_c - size * 0.5 * _mpp) / cell).floor()) - Vector2i(2, 2)
	var b := Vector2i(((_c + size * 0.5 * _mpp) / cell).ceil()) + Vector2i(2, 2)
	var r := Rect2i(a, b - a)
	if _veil == null or r != _veil_at:
		_veil_at = r
		var im := Image.create_empty(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
		var paper := Color("d3c096")
		for y in r.size.y:
			for x in r.size.x:
				var k := a + Vector2i(x, y)
				# Лёгкая неровность, как у старой бумаги.
				var g := 0.97 + 0.05 * float(hash([k.x >> 1, k.y >> 1]) % 100) / 100.0
				var c := paper * g
				c.a = 0.0 if G.game.seen.has(k) else 1.0
				im.set_pixel(x, y, c)
		_veil = ImageTexture.create_from_image(im)
	texture_filter = TEXTURE_FILTER_LINEAR
	draw_texture_rect(_veil, Rect2(_to(Vector2(a) * cell), Vector2(r.size) * cell / _mpp), false)


func _tag(f: Font, p: Vector2, s: String) -> void:
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string_outline(f, p - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 6, Color(0.95, 0.90, 0.78, 0.85))
	draw_string(f, p - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Kit.INK)
