class_name Oven
## Печи из камней: от обложенного очага до русской печи и плавильни. Больше камней - больше жара, места и тепла.

## stones - сколько камней, hot - прибавка жара, slots - сколько готовит разом, keep - во сколько раз дольше держит угли,
## warm - насколько греет дом, body - размеры топки, pipe - где выходит труба (x, z) или нет её.
static var LIST: Array[Dictionary] = Lang.rows([
	{"id": "hearth", "n": "Очаг", "stones": 6, "about": "кольцо камней вокруг костра", "slots": 3, "hot": 0.0, "keep": 1.0, "warm": 1.0},
	{"id": "oven_small", "n": "Печурка", "stones": 12, "about": "низкая, с короткой трубой. Печёт и греет угол", "slots": 2, "hot": 0.0, "keep": 1.4, "warm": 1.2, "body": Vector3(0.80, 0.70, 0.80), "pipe": Vector2(0.14, 0.18), "fire": Vector3(0, 0.12, -0.30)},
	{"id": "oven_range", "n": "Печь с плитой", "stones": 20, "about": "четыре места на плите, труба через крышу", "slots": 4, "hot": 60.0, "keep": 1.8, "warm": 1.6, "body": Vector3(1.10, 0.92, 0.95), "pipe": Vector2(0.30, 0.22), "fire": Vector3(-0.12, 0.14, -0.38)},
	{"id": "oven_big", "n": "Большая печь", "stones": 34, "about": "с лежанкой: сверху тепло спать, жар держит до утра", "slots": 6, "hot": 60.0, "keep": 4.0, "warm": 2.4, "body": Vector3(1.70, 1.25, 1.50), "pipe": Vector2(0.52, 0.42), "fire": Vector3(-0.28, 0.34, -0.62)},
	{"id": "oven_smelt", "n": "Плавильня", "stones": 28, "about": "самый сильный жар: руда и сталь", "slots": 4, "hot": 260.0, "keep": 1.2, "warm": 1.2, "body": Vector3(1.15, 1.45, 1.15), "pipe": Vector2(0.0, 0.10), "fire": Vector3(0, 0.16, -0.46)},
	{"id": "stove", "n": "Печь", "stones": 0, "about": "", "slots": 4, "hot": 0.0, "keep": 1.0, "warm": 1.0},
])


const SINK := 0.10  # насколько спина выступает наружу сверх толщины стены


static func of(id: String) -> Dictionary:
	for q in LIST:
		if q.id == id:
			return q
	return {}


static func built(kind: String) -> bool:
	return kind.begins_with("oven_")


## Куда встанет печь: смотрит топкой на тебя. У стены - только в прорубленный проём, спиной наружу.
static func plan(kind: String, at: Vector3, yaw: float) -> Dictionary:
	var d := of(kind)
	var b := Basis(Vector3.UP, yaw)
	var body: Vector3 = d.body
	var back := -b.z  # печь повёрнута топкой (-z) к игроку, спиной от него
	var facing := Basis(Vector3.UP, yaw + PI)
	var out := {"xf": Transform3D(facing, at), "bad": "", "why": d.n, "hole": {}}
	var h := G.ray(at + Vector3(0, body.y * 0.5, 0) - back * 0.4, at + Vector3(0, body.y * 0.5, 0) + back * (body.z * 0.5 + 0.9), G.LAYER_BUILD)
	# Смотрят часто сквозь проём, на землю за стеной: ищем стену и ближе к себе, на уровне пола под ногами.
	var hole := opening(at, back, body)
	for near: float in [0.8, 1.6, 2.4]:
		if hole.is_empty():
			var o := at - back * near
			o.y = G.player.global_position.y
			if (o - G.player.global_position).dot(back) > 0.4:
				hole = opening(o, back, body)
				if not hole.is_empty():
					at.y = o.y
	if not hole.is_empty():
		if hole.has("bad"):
			out.bad = hole.bad
			return out
		# Проём есть: печь входит в стену, снаружи остаётся спина, щели заложены камнем.
		var n: Vector3 = hole.out
		facing = Basis.looking_at(-n, Vector3.UP)
		var mid: Vector3 = hole.mid
		var o := mid + n * (body.z * 0.5 - float(hole.thick) * 0.5 - SINK)
		o.y = at.y
		out.xf = Transform3D(facing, o)
		out.hole = hole
		out.why = Lang.t("%s в проёме: края заложит сама") % d.n
		return out
	if not h.is_empty() and (h.normal as Vector3).dot(back) < -0.5:
		# Глухая стена: отступаем, чтобы не занялась.
		var gap := (h.position as Vector3 - at).dot(back)
		var need := body.z * 0.5 + 0.28
		if gap < need:
			out.xf = Transform3D(facing, at - back * (need - gap))
			out.why = Lang.t("%s. Вплотную к стене - только если прорубить проём %s × %s м") % [d.n, G.fmt(body.x), G.fmt(body.y)]
	return out


## Проём в стене за печью. Пусто - стены нет или она глухая. bad - проём есть, но тесный или завален.
static func opening(at: Vector3, back: Vector3, body: Vector3) -> Dictionary:
	var side := back.cross(Vector3.UP).normalized()
	var free := 0
	var wall_n := Vector3.ZERO
	var depth := 0.0
	var hits := 0
	# Стена видна по бокам от проёма и над ним.
	for k: Vector2 in [Vector2(-1, 0.5), Vector2(1, 0.5), Vector2(-1, 0.25), Vector2(1, 0.25), Vector2(0, 1.5)]:
		for grow: float in [0.55, 0.8, 1.05]:
			var o := at + side * k.x * body.x * grow + Vector3(0, body.y * (k.y if k.x != 0.0 else grow + 0.45), 0) - back * 0.5
			var r := G.ray(o, o + back * 2.2, G.LAYER_BUILD)
			if not r.is_empty() and absf((r.normal as Vector3).y) < 0.5:
				wall_n += r.normal
				depth += (r.position as Vector3 - at).dot(back)
				hits += 1
				break
	if hits < 3:
		return {}
	depth /= hits
	wall_n = Vector3(wall_n.x, 0, wall_n.z).normalized()
	var out := -wall_n
	side = out.cross(Vector3.UP).normalized()
	var mid := at + back * depth
	# Ощупываем проём: сколько свободно влево, вправо и вверх в толще стены.
	var thick := 0.32
	var c := mid + out * thick * 0.5
	for i in 5:
		var y := body.y * (0.12 + 0.17 * i)
		if G.ray(c + Vector3(0, y, 0) - out * 0.5, c + Vector3(0, y, 0) + out * 0.5, G.LAYER_BUILD).is_empty():
			free += 1
	if free < 3:
		return {}
	var l := 0.0
	var r2 := 0.0
	var prof := []
	for i in 5:
		var y := body.y * (0.10 + 0.20 * i)
		var a := _reach(c + Vector3(0, y, 0), -side)
		var b := _reach(c + Vector3(0, y, 0), side)
		prof.append([snappedf(a, 0.01), snappedf(b, 0.01)])
		l += a / 5.0
		r2 += b / 5.0
	var up := _reach(c + Vector3(0, body.y * 0.5, 0), Vector3.UP) + body.y * 0.5
	var shift := (r2 - l) * 0.5
	mid += side * shift
	if l + r2 < body.x * 0.72:
		return {"bad": Lang.t("Проём узкий: нужно хотя бы %s м") % G.fmt(body.x * 0.75)}
	if up < body.y * 0.72:
		return {"bad": Lang.t("Проём низкий: прорубь до %s м") % G.fmt(body.y * 0.8)}
	for q: Node in G.loose.get_children():
		var e := q as LooseItem
		if e and absf((e.global_position - mid).dot(out)) < 0.7 and absf((e.global_position - mid).dot(side)) < body.x * 0.5 and e.size().x > 0.5 and absf(e.global_position.y - mid.y) < body.y:
			return {"bad": Lang.t("Сначала вытащи вырубленное из проёма")}
	# Луч мог уйти в щель между брёвнами: край проёма не дальше, чем у соседних рядов.
	for k in 2:
		var all := prof.map(func(q: Array) -> float: return q[k])
		all.sort()
		for i in prof.size():
			prof[i][k] = minf(prof[i][k], float(all[1]) + 0.22)
	for i in prof.size():
		prof[i] = [prof[i][0] + shift, prof[i][1] - shift]
	return {"mid": mid, "out": out, "thick": thick, "prof": prof, "up": up}


static func _reach(o: Vector3, d: Vector3) -> float:
	var r := G.ray(o, o + d * 1.8, G.LAYER_BUILD)
	return 1.8 if r.is_empty() else (r.position as Vector3).distance_to(o)


## Закладка щелей между печью и краями проёма: камень по ступенькам, как край и срублен.
static func patch(body: Vector3, hole: Dictionary) -> ArrayMesh:
	var s := Shaped.Soup.new()
	var z := -body.z * 0.5 + float(hole.thick) + SINK
	var t := float(hole.thick) + 0.06
	var n: int = hole.prof.size()
	for i in n:
		var y := body.y * (0.10 + 0.20 * i)
		for k in 2:
			# Печь смотрит внутрь, поэтому её лево - это право проёма.
			var far := float(hole.prof[i][k]) + 0.05
			var near := body.x * 0.5 - 0.06
			if far - near < 0.03:
				continue
			var x := (near + far) * 0.5 * (1.0 if k == 0 else -1.0)
			_stone(s, Vector3(x, y, z), Vector3(far - near, body.y * 0.205, t), i * 2 + k)
	if float(hole.up) > body.y + 0.03:
		var w := minf(float(hole.prof[-1][0]), float(hole.prof[-1][1])) * 2.0
		var h := minf(float(hole.up) - body.y + 0.12, 0.8)
		for i in 3:
			_stone(s, Vector3((i - 1) * w / 3.0, body.y - 0.06 + h * 0.5, z), Vector3(w / 3.0 - 0.01, h, t), i + 11)
	return Shaped.to_mesh(s)


static func _stone(s: Shaped.Soup, c: Vector3, size: Vector3, seed_v: int) -> void:
	var tone := 0.92 + 0.12 * fmod(seed_v * 0.37, 1.0)
	var col := Color(0.60 * tone, 0.55 * tone, 0.55 * tone)
	Shaped._beam(s, PackedVector3Array([c - Vector3(size.x * 0.5, 0, 0), c + Vector3(size.x * 0.5, 0, 0)]), [Vector3(0, 0, size.z * 0.5), Vector3(0, 0, size.z * 0.5)], [Vector3(0, size.y * 0.5 - 0.006, 0), Vector3(0, size.y * 0.5 - 0.006, 0)], col, 13.0)


## Труба: каменный столб в шахматку, на высоте h - шапка, там, где проходит крышу, - воротник.
static func pipe(h: float, w: float, collar: float) -> ArrayMesh:
	var s := Shaped.Soup.new()
	var n := maxi(1, roundi(h / 0.26))
	var dy := h / n
	for i in n:
		var y := (i + 0.5) * dy
		var g := 1.0 if i % 2 == 0 else 0.955
		var a := w * (1.0 - 0.10 * y / maxf(h, 1.0)) * g
		var top := i == n - 1
		if top:
			a = w * 1.28
		_block(s, Vector3(0, y, 0), Vector3(a, dy * (0.98 if not top else 0.8), a), i)
	if collar > 0.0 and collar < h:
		_block(s, Vector3(0, collar + 0.06, 0), Vector3(w * 1.75, 0.16, w * 1.75), 5)
	return Shaped.to_mesh(s)


static func _block(s: Shaped.Soup, c: Vector3, size: Vector3, i: int) -> void:
	var tone := 0.90 + 0.14 * fmod(i * 0.61, 1.0)
	var col := Color(0.62 * tone, 0.56 * tone, 0.55 * tone)
	var h := size * 0.5
	Shaped._beam(s, PackedVector3Array([c - Vector3(0, h.y, 0), c + Vector3(0, h.y, 0)]), [Vector3(h.x, 0, 0), Vector3(h.x, 0, 0)], [Vector3(0, 0, h.z), Vector3(0, 0, h.z)], col, 13.0)


## Докуда тянуть трубу от точки p: сквозь крышу и ещё немного над ней. Возвращает [высота, где крыша].
static func reach_up(p: Vector3, skip: Array[RID]) -> Array:
	var top := 0.0
	var first := 0.0
	var from := p
	for i in 10:
		var r := G.ray(from, p + Vector3(0, 12.0, 0), G.LAYER_BUILD, skip)
		if r.is_empty():
			break
		var y := (r.position as Vector3).y - p.y
		if first == 0.0:
			first = y
		top = y
		from = (r.position as Vector3) + Vector3(0, 0.3, 0)
	if top == 0.0:
		return [1.5, 0.0]
	return [snappedf(top + 1.0, 0.05), top]
