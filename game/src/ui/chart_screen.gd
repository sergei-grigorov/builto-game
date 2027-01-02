class_name ChartScreen
extends Control
## Развёрнутая карта клада: старый лист, на нём тушью берег острова по настоящим высотам, крест и тропка от воды, рядом
## приметы словами. Всё, что начерчено, готовит рабочий поток, см. plan, а на экране это один набор треугольников.

const SIDE := 560.0  # сторона чертежа, точек
const N := 96  # клеток в нём
const TUSH := Color("4a2f18")  # тушь
const BLOOD := Color("b02a1c")

var st: Dictionary  # вещь из рюкзака
var _plan: Dictionary = {}
var _wash: ImageTexture
var _asked := false
var _words: VBoxContainer
var _shut: Button  # кнопки живут отдельно от текста: сколько бы его ни было, они на своих местах
var _far: Button
var _since := Time.get_ticks_msec()
var _sheet := Rect2()
var _edge := PackedVector2Array()


func _ready() -> void:
	_words = VBoxContainer.new()
	_words.add_theme_constant_override("separation", 12)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_words)
	_shut = Kit.button(Lang.t("Закрыть"), G.hud.close, true)
	add_child(_shut)
	_far = Kit.button(Lang.t("На карте мира"), _to_map)
	_far.visible = false
	add_child(_far)
	resized.connect(_place)
	_place.call_deferred()
	_tell()


func _place() -> void:
	var s := Vector2(minf(size.x - 50.0, 1090.0), minf(size.y - 34.0, 650.0))
	_sheet = Rect2((size - s) * 0.5, s)
	_edge = _torn(_sheet, 9.0, 5)
	var left := _map_at().end.x + 34.0
	var right := _sheet.end.x - 40.0
	_shut.size = Vector2(maxf(150.0, _shut.get_combined_minimum_size().x), 52)
	_shut.position = Vector2(right - _shut.size.x, _sheet.position.y + 34.0)
	_far.size = Vector2(right - left, 52)
	_far.position = Vector2(left, _sheet.end.y - 40.0 - _far.size.y)
	_words.position = Vector2(left, _sheet.position.y + 42.0)
	_words.size = Vector2(right - left, 0.0)
	queue_redraw()


## Где на листе сам чертёж.
func _map_at() -> Rect2:
	var k := _sheet.size.y - 76.0
	return Rect2(_sheet.position + Vector2(42, 38), Vector2(k, k))


func _process(_dt: float) -> void:
	if _asked or not st.has("klad"):
		return  # море ещё не выбрало, куда эта карта ведёт: см. Treasure._fill
	_asked = true
	var all := G.treasure
	var k: Dictionary = (st.klad as Dictionary).duplicate()
	var home: Vector3 = G.game.spawn
	var me: WeakRef = weakref(self)  # карту могут свернуть раньше
	G.job(func() -> void:
		var d := plan(all.land(), k, home)
		(func() -> void:
			var m: ChartScreen = me.get_ref()
			if m:
				m._got(d)).call_deferred(), true)


func _got(d: Dictionary) -> void:
	_plan = d
	_wash = ImageTexture.create_from_image(d.wash)
	_tell()
	queue_redraw()


func _tell() -> void:
	Kit.clear(_words)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := Kit.wrap(Lang.t("Карта клада"), 30, TUSH)
	head.add_theme_font_override("font", Kit.font(true))
	row.add_child(head)
	var room := Control.new()  # справа от названия - «Закрыть»
	room.custom_minimum_size.x = _shut.get_combined_minimum_size().x + 40.0
	row.add_child(room)
	_words.add_child(row)
	if _plan.is_empty():
		_words.add_child(Kit.wrap(Lang.t("Чернила выцвели, разбираешь линии..."), 18, TUSH))
	else:
		for q: String in _plan.words:
			_words.add_child(Kit.wrap(q + ".", 19, TUSH))
		if G.treasure.spent(st):
			_words.add_child(Kit.wrap(Lang.t("Этот клад уже вырыт."), 19, BLOOD))
	_far.visible = not _plan.is_empty()
	_place.call_deferred()


## Нажали мимо листа - свернуть.
func _gui_input(e: InputEvent) -> void:
	# То же касание, что развернуло карту, её не закрывает.
	if Time.get_ticks_msec() - _since > 350 and e is InputEventMouseButton and e.pressed and not _sheet.has_point(e.position):
		accept_event()
		G.hud.close()


func _to_map() -> void:
	G.hud.open("map")
	var m := (G.hud.screen as BagMenu)._map
	m._c = Treasure.ring(st)[0]
	m.queue_redraw()


## Край старого листа: рваный, но мягкий.
static func _torn(r: Rect2, deep: float, seed_v: int) -> PackedVector2Array:
	var q := RandomNumberGenerator.new()
	q.seed = seed_v
	var out := PackedVector2Array()
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a: Vector2 = c[i]
		var b: Vector2 = c[(i + 1) % 4]
		var into := (b - a).normalized().orthogonal() * -1.0
		var n := int(a.distance_to(b) / 17.0)
		for k in n:
			var bite := q.randf() * deep * (2.4 if q.randf() < 0.08 else 1.0)
			out.append(a.lerp(b, (k + 0.5) / n) + into * bite)
	return out


func _draw() -> void:
	if _edge.is_empty():
		return
	var mid := _sheet.get_center()
	var inner := func(k: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for q in _edge:
			var d := mid - q
			out.append(q + Vector2(clampf(d.x, -k, k), clampf(d.y, -k, k)))
		return out
	draw_set_transform(Vector2(5, 9))
	draw_colored_polygon(_edge, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO)
	# От обгорелой кромки к светлой середине.
	var tone: Array[Color] = [Color("7d5a33"), Color("a98150"), Color("c8a46c"), Color("d9bb84"), Color("e4cb98")]
	for i in tone.size():
		draw_colored_polygon(inner.call([0.0, 3.0, 9.0, 20.0, 38.0][i]), tone[i])
	var pen := Kit.Pen.new()
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in 26:
		pen.disc(_sheet.position + Vector2(r.randf_range(0.06, 0.94), r.randf_range(0.08, 0.92)) * _sheet.size, r.randf_range(14, 60), Color(0.55, 0.36, 0.14, 0.035))
	# Сгибы: лист долго носили сложенным.
	for x: float in [0.333, 0.667]:
		var a := _sheet.position + Vector2(_sheet.size.x * x, 12)
		pen.line(a, 1.0, [[0, 0], [1.5, _sheet.size.y * 0.5], [0, _sheet.size.y - 24]], 2.0, Color(0.42, 0.27, 0.10, 0.22))
		pen.line(a + Vector2(2.5, 0), 1.0, [[0, 0], [1.5, _sheet.size.y * 0.5], [0, _sheet.size.y - 24]], 2.0, Color(1.0, 0.95, 0.80, 0.30))
	var b := _sheet.position + Vector2(12, _sheet.size.y * 0.5)
	pen.line(b, 1.0, [[0, 0], [_sheet.size.x * 0.5, 1.5], [_sheet.size.x - 24, 0]], 2.0, Color(0.42, 0.27, 0.10, 0.22))
	pen.line(b + Vector2(0, 2.5), 1.0, [[0, 0], [_sheet.size.x * 0.5, 1.5], [_sheet.size.x - 24, 0]], 2.0, Color(1.0, 0.95, 0.80, 0.30))
	pen.put(self)
	if _plan.is_empty():
		return
	var at := _map_at()
	texture_filter = TEXTURE_FILTER_LINEAR
	draw_texture_rect(_wash, at, false)
	var k := at.size.x / SIDE
	draw_set_transform(at.position, 0.0, Vector2(k, k))
	(_plan.pen as Kit.Pen).put(self)
	var f := Kit.font(true)
	draw_string(f, (_plan.rose as Vector2) + Vector2(-20, -42), Lang.t("С"), HORIZONTAL_ALIGNMENT_CENTER, 40, 20, TUSH)
	draw_string(f, Vector2(18, SIDE - 20), Lang.t("100 шагов"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TUSH)
	draw_set_transform(Vector2.ZERO)


# --- чертёж, в рабочем потоке


## Всё, что на листе: {words, wash - размывка суши и воды, pen - штрихи, rose - где роза ветров}.
static func plan(w: BuiltoWorld, k: Dictionary, home: Vector3) -> Dictionary:
	var span := float(k.span)
	var o := Vector2(k.mid[0], k.mid[1]) - Vector2.ONE * span * 0.5
	var n := N + 1
	var h := PackedFloat32Array()
	h.resize(n * n)
	for z in n:
		for x in n:
			h[z * n + x] = w.height(o.x + x * span / N, o.y + z * span / N)
	var r := RandomNumberGenerator.new()
	r.seed = hash(k.c)
	var px := SIDE / span
	var p := G.vec(k.p)
	var x_at := (G.flat(p) - o) * px
	var pen := Kit.Pen.new()
	# Вода у берега в несколько тонких линий, как на старых картах, сам берег - жирно, холмы - бледно.
	for q: Array in [[-4.5, 1.2, 0.20], [-2.6, 1.3, 0.32], [-1.1, 1.5, 0.48], [7.0, 1.3, 0.28], [13.0, 1.3, 0.28], [20.0, 1.3, 0.28], [30.0, 1.3, 0.28], [0.05, 3.6, 1.0]]:
		for l in iso(h, n, q[0]):
			if l.size() > 5:
				pen.line(Vector2.ZERO, SIDE / N, l.map(func(e: Vector2) -> Array: return [e.x, e.y]), float(q[1]) * N / SIDE, Color(TUSH, q[2]))
	_dress(pen, w, h, o, span, x_at, r)
	_path(pen, (G.flat(Treasure.shore(w, p)) - o) * px, x_at)
	for a: Array in [[[-15, -14], [-3, -1], [14, 15]], [[14, -16], [2, 0], [-14, 13]]]:
		pen.line(x_at, 1.0, a, 7.5, BLOOD)
	var rose := _rose(pen, h, n)
	pen.line(Vector2(18, SIDE - 12), 1.0, [[0, -4], [0, 0], [100.0 * Treasure.STEPS * px, 0], [100.0 * Treasure.STEPS * px, -4]], 2.4, TUSH)
	return {"words": Treasure.words(w, k, home), "wash": _washed(h, n), "pen": pen, "rose": rose}


## Размывка: суша охрой, у берега светлее, море сизое и к краю листа тает.
static func _washed(h: PackedFloat32Array, n: int) -> Image:
	var im := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	for z in n:
		for x in n:
			var v := h[z * n + x]
			var side := float(mini(mini(x, n - 1 - x), mini(z, n - 1 - z))) / n
			var c := Color("c0904a").lerp(Color("8f8a45"), smoothstep(1.5, 5.0, v)) if v > 0.0 else Color("5d8a8c")
			c.a = (lerpf(0.30, 0.50, smoothstep(0.0, 9.0, v)) if v > 0.0 else lerpf(0.46, 0.24, smoothstep(0.0, 7.0, -v))) * smoothstep(0.0, 0.07, side)
			im.set_pixel(x, z, c)
	return im


## Линии одной высоты, в клетках сетки: точки на рёбрах сшиты в ломаные, углы срезаны.
static func iso(h: PackedFloat32Array, n: int, level: float) -> Array:
	var at := {}  # ребро -> точка
	var to := {}  # ребро -> соседние
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			var v := [h[i] - level, h[i + 1] - level, h[i + n + 1] - level, h[i + n] - level]
			var up := int(v[0] > 0) + int(v[1] > 0) + int(v[2] > 0) + int(v[3] > 0)
			if up == 0 or up == 4:
				continue
			var got := []
			for e: Array in [[0, 1, i * 2, Vector2(x, z), Vector2(1, 0)], [1, 2, (i + 1) * 2 + 1, Vector2(x + 1, z), Vector2(0, 1)], [3, 2, (i + n) * 2, Vector2(x, z + 1), Vector2(1, 0)], [0, 3, i * 2 + 1, Vector2(x, z), Vector2(0, 1)]]:
				var a: float = v[e[0]]
				var b: float = v[e[1]]
				if (a > 0) != (b > 0):
					at[e[2]] = (e[3] as Vector2) + (e[4] as Vector2) * (a / (a - b))
					got.append(e[2])
			for k in range(0, got.size() - 1, 2):
				(to.get_or_add(got[k], []) as Array).append(got[k + 1])
				(to.get_or_add(got[k + 1], []) as Array).append(got[k])
	var out := []
	var seen := {}
	var keys := to.keys()
	keys.sort_custom(func(a: int, b: int) -> bool: return (to[a] as Array).size() < (to[b] as Array).size())  # сперва концы у края листа
	for from: int in keys:
		if seen.has(from):
			continue
		var line: Array = []
		var e := from
		while e >= 0:
			seen[e] = true
			line.append(at[e])
			var then := -1
			for q: int in to[e]:
				if not seen.has(q):
					then = q
			e = then
		if line.size() > 3 and (line[0] as Vector2).distance_to(line[-1]) < 1.5:
			line.append(line[0])
		var soft := [line[0]]
		for k in line.size() - 1:
			soft.append((line[k] as Vector2).lerp(line[k + 1], 0.25))
			soft.append((line[k] as Vector2).lerp(line[k + 1], 0.75))
		soft.append(line[-1])
		out.append(soft)
	return out


## Деревца, холмики и волны: где лес - деревья, у песка - пальмы, в море - рябь. Крест и роза остаются на чистом.
static func _dress(pen: Kit.Pen, w: BuiltoWorld, h: PackedFloat32Array, o: Vector2, span: float, x_at: Vector2, r: RandomNumberGenerator) -> void:
	var n := N + 1
	var put: Array[Vector2] = [x_at]
	for i in 260:
		var g := Vector2(r.randf_range(0.05, 0.95), r.randf_range(0.05, 0.93)) * SIDE
		var v := h[int(g.y / SIDE * N) * n + int(g.x / SIDE * N)]
		var gap := 74.0 if v < 0.0 else 33.0
		if v > -3.2 and v < 1.3 or put.any(func(q: Vector2) -> bool: return q.distance_to(g) < (46.0 if q == x_at else gap)):
			continue
		put.append(g)
		var ink := Color(TUSH, 0.55 if v < 0.0 else 0.85)
		if v < 0.0:
			pen.line(g, 1.0, [[-15, 1], [-10, -3], [-5, 1], [0, -3], [5, 1], [10, -3], [15, 1]], 1.6, Color(ink, 0.42))
			continue
		var at := o + g / SIDE * span
		match w.biome(at.x, at.y):
			4, 5:  # ель
				pen.line(g, 1.0, [[0, -14], [-6, -5], [-3, -5], [-8, 4], [8, 4], [3, -5], [6, -5], [0, -14]], 1.8, ink)
				pen.line(g, 1.0, [[0, 4], [0, 9]], 2.2, ink)
			6, 7, 8, 1:  # пальма
				pen.line(g, 1.0, [[-2, 9], [0, 0], [3, -7]], 2.2, ink)
				for q: Array in [[[3, -7], [-3, -12], [-9, -8]], [[3, -7], [10, -12], [14, -6]], [[3, -7], [-2, -4], [-5, 0]], [[3, -7], [9, -4], [10, 1]]]:
					pen.line(g, 1.0, q, 1.9, ink)
			9:  # гора
				pen.line(g, 1.0, [[-13, 8], [-3, -11], [2, -2], [5, -6], [13, 8]], 2.0, ink)
				pen.line(g, 1.0, [[-1, -6], [1, 2], [-1, 7]], 1.3, ink)
			_:  # лиственное
				if w.biome(at.x, at.y) == 2 and i % 3 > 0:
					pen.line(g, 1.0, [[-6, 2], [-4, -3]], 1.5, ink)  # луг: пучок травы
					pen.line(g, 1.0, [[0, 2], [0, -5]], 1.5, ink)
					pen.line(g, 1.0, [[6, 2], [4, -3]], 1.5, ink)
				else:
					pen.line(g, 1.0, [[0, 10], [0, 1]], 2.4, ink)
					pen.line(g, 1.0, [[0, 2], [-7, 0], [-8, -6], [-3, -12], [4, -12], [8, -6], [7, 0], [0, 2]], 1.9, ink)


## Тропка от ближней воды к кресту: чёрточки по чуть гнутой дуге.
static func _path(pen: Kit.Pen, a: Vector2, b: Vector2) -> void:
	var far := a.distance_to(b)
	if far < 46.0:
		return
	var bow := (b - a).orthogonal() * 0.14
	var spot := func(t: float) -> Vector2: return a.lerp(b, t) + bow * sin(t * PI)
	var n := maxi(2, int((far - 24.0) / 15.0))
	for i in n:
		var t0: float = i * (far - 24.0) / far / n
		var q: Vector2 = spot.call(t0)
		var e: Vector2 = spot.call(t0 + 8.0 / far)
		pen.line(Vector2.ZERO, 1.0, [[q.x, q.y], [e.x, e.y]], 3.4, Color(BLOOD, 0.85))


## Роза ветров - в том углу, где меньше суши. Север на карте всегда вверху.
static func _rose(pen: Kit.Pen, h: PackedFloat32Array, n: int) -> Vector2:
	var best := Vector2.ZERO
	var least := INF
	for c: Vector2 in [Vector2(0.88, 0.15), Vector2(0.12, 0.15), Vector2(0.88, 0.86)]:
		var land := 0.0
		for z in range(-9, 10, 3):
			for x in range(-9, 10, 3):
				land += 1.0 if h[clampi(int(c.y * n) + z, 0, n - 1) * n + clampi(int(c.x * n) + x, 0, n - 1)] > 0.0 else 0.0
		if land < least:
			least = land
			best = c * SIDE
	for a in 8:
		var d := Vector2.from_angle(a * TAU / 8.0 - PI * 0.5) * (36.0 if a == 0 else 29.0 if a % 2 == 0 else 15.0)
		var s := d.orthogonal().normalized() * (5.0 if a % 2 == 0 else 3.0)
		var q := d * 0.22
		pen.line(best, 1.0, [[0, 0], [(q + s).x, (q + s).y], [d.x, d.y], [(q - s).x, (q - s).y], [0, 0]], 1.5, BLOOD if a == 0 else TUSH)
	pen.disc(best, 3.5, TUSH)
	return best
