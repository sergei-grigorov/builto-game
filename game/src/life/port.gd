class_name Port
extends RefCounted
## Портовый город эпохи парусов: мощёная набережная, пирс на сваях с краном, склад над водой, форт с пушками, маяк на косе,
## дома под черепицей. Всё из крупных каменных деталей с нарисованной кладкой: город большой, а деталей в нём немного.
## Кадр набережной: начало - середина переднего края на уровне мостовой, x вдоль воды, -z в море.

const BAY := 3.5
const TOP := 1.5  # мостовая над водой
const DEEP := 7.0  # ширина мостовой
const FACADE: Array[String] = ["f1e3c6", "f0cf9a", "f3bb9b", "f0cdb4", "bcd3c4", "ecd27c"]


static func _p(item: String, pos: Vector3, size: Vector3, yaw := 0.0, data: Dictionary = {}) -> Array:
	return [item, Transform3D(Basis(Vector3.UP, yaw), pos), size, data]


static func _up(item: String, foot: Vector3, h: float, w: float, data: Dictionary = {}) -> Array:
	return [item, Transform3D(Basis(Vector3.BACK, PI * 0.5), foot + Vector3(0, h * 0.5, 0)), Vector3(h, w, w), data]


static func _tint(c: String) -> Dictionary:
	return {"paint": c} if c != "" else {}


static func _move(list: Array, t: Transform3D) -> Array:
	for q: Array in list:
		q[1] = t * (q[1] as Transform3D)
	return list


# --- стены и дома


## Стена вдоль x шириной w и высотой h с проёмами [x0, x1, y0, y1]: простенки цельные, над и под проёмом - вставки.
static func wall(mat: String, w: float, h: float, th: float, holes: Array, paint := "") -> Array:
	var out := []
	var cut := [-w * 0.5, w * 0.5]
	for o: Array in holes:
		for x: float in [o[0], o[1]]:
			if not x in cut:
				cut.append(x)
	cut.sort()
	for i in cut.size() - 1:
		var a: float = cut[i]
		var b: float = cut[i + 1]
		if b - a < 0.02:
			continue
		var spans := [[0.0, h]]
		for o: Array in holes:
			if o[0] < b - 0.01 and o[1] > a + 0.01:
				spans = [[0.0, o[2]], [o[3], h]]
		for s: Array in spans:
			if s[1] - s[0] > 0.03:
				out.append(_p(mat, Vector3((a + b) * 0.5, (s[0] + s[1]) * 0.5, 0), Vector3(b - a, s[1] - s[0], th), 0.0, _tint(paint)))
	return out


## Двускатная крыша: два ската цельной черепицей, конёк, прогоны и ступенчатые фронтоны.
static func gable(w: float, d: float, y: float, rise: float, mat: String, paint := "", eave := 0.5) -> Array:
	var out := []
	var rows := maxi(2, roundi(rise / 0.42))
	for z: float in [-d * 0.5 + 0.16, d * 0.5 - 0.16]:  # вровень со стеной: иначе по стыку изнутри идёт тёмный пунктир
		for i in rows:
			var l := w * (1.0 - (i + 0.35) / rows)
			if l > 0.3:
				out.append(_p(mat, Vector3(0, y + (i + 0.5) * rise / rows, z), Vector3(l, rise / rows, 0.32), 0.0, _tint(paint)))
	out.append(_p("beam", Vector3(0, y + rise - 0.10, 0), Vector3(d + 0.7, 0.2, 0.2), PI * 0.5))
	for s: float in [-1.0, 1.0]:
		out.append(_p("beam", Vector3(s * w * 0.26, y + rise * 0.48 - 0.10, 0), Vector3(d + 0.7, 0.16, 0.16), PI * 0.5))
	var ang := atan2(rise, w * 0.5)
	var len := sqrt(rise * rise + w * w * 0.25) + eave
	for s: float in [-1.0, 1.0]:
		var u := len * 0.5
		out.append(["tiles", Transform3D(Basis(Vector3(0, 0, 1), -s * ang), Vector3(s * u * cos(ang), y + rise + 0.08 - u * sin(ang), 0)), Vector3(len, 0.14, d + 0.8), {}])
	out.append(_p("tiles", Vector3(0, y + rise + 0.12, 0), Vector3(0.36, 0.12, d + 0.84)))
	return out


static func _fit(item: String, at: Vector3, w: float, h: float, yaw := 0.0) -> Array:
	return Blueprint._fit(item, at.x, at.y, at.z, w, h, yaw)


## Фахверк: тёмные брусья по светлой штукатурке - стойки у углов и между окнами, пояс под окнами и раскосы на боковых стенах.
## frame - с какой стороны бруса улица: издали рисуется одна эта грань, см. Quarter.shell.
static func timbers(w: float, d: float, y: float, h: float) -> Array:
	const BAR := Vector3(0.21, 0.21, 0.19)
	var out := []
	var side := func(xf: Transform3D, l: float, posts: Array, braces: bool) -> void:
		var bar := func(at: Vector3, long: float, tilt: float) -> void:
			out.append(["beam", xf * Transform3D(Basis(Vector3.BACK, tilt), at), Vector3(long, BAR.y, BAR.z), {"paint": DARK, "frame": -1}])
		for x: float in posts:
			bar.call(Vector3(x, h * 0.5 + 0.02, 0), h - 0.18, PI * 0.5)
		bar.call(Vector3(0, 0.80, 0), l - 0.1, 0.0)
		bar.call(Vector3(0, h - 0.04, 0), l + 0.1, 0.0)
		if braces:
			for s: float in [-1.0, 1.0]:
				bar.call(Vector3(s * (l * 0.5 - 0.72), 1.76, 0), 2.05, s * 1.10)
	var edge := w * 0.5 - 0.09
	var mid := w * 0.14
	side.call(Transform3D(Basis.IDENTITY, Vector3(0, y, -d * 0.5 - 0.03)), w, [-edge, -mid, mid, edge] if w > 5.6 else [-edge, edge], false)
	for s: float in [-1.0, 1.0]:
		side.call(Transform3D(Basis(Vector3.UP, -s * PI * 0.5), Vector3(s * (w * 0.5 + 0.03), y, 0)), d, [-d * 0.5 + 0.09, -1.25, 1.25, d * 0.5 - 0.09], true)
	return out


const DARK := "8f5a34"  # морёный брус фахверка


## Фронтон фахверка: бабка, затяжка и два подкоса, спереди и сзади.
static func truss(w: float, d: float, y: float, rise: float) -> Array:
	var out := []
	for e: float in [-1.0, 1.0]:
		var bar := func(x: float, h: float, long: float, tilt: float) -> void:
			out.append(["beam", Transform3D(Basis(Vector3.UP, 0.0 if e < 0.0 else PI) * Basis(Vector3.BACK, tilt), Vector3(x, y + h, e * (d * 0.5 + 0.02))), Vector3(long, 0.19, 0.17), {"paint": DARK, "frame": -1}])
		bar.call(0.0, rise * 0.44, rise * 0.80, PI * 0.5)
		bar.call(0.0, rise * 0.46, w * 0.40, 0.0)
		for s: float in [-1.0, 1.0]:
			bar.call(s * w * 0.155, rise * 0.24, sqrt(pow(w * 0.17, 2) + pow(rise * 0.40, 2)), s * -e * -atan2(rise * 0.40, w * 0.17))
	return out


## Пояс дома на высоте y со всех четырёх сторон: у каменного - из светлых камней, у фахверка - толстый брус на концах балок.
static func girdle(w: float, d: float, y: float, wood: bool) -> Array:
	var out := []
	for k in 4:
		var l := (w if k % 2 == 0 else d) + 0.24
		var t := Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, y, (d if k % 2 == 0 else w) * 0.5 + (0.03 if wood else 0.06)))
		if wood:
			out.append(["beam", t, Vector3(l, 0.25, 0.26), {"paint": DARK, "frame": 1}])
		else:
			out.append(["ashlar", t, Vector3(l, 0.22, 0.24), {"belt": 1, "nail": true}])
	if wood:
		var n := roundi(w / 1.1)
		for i in n:
			out.append(_p("beam", Vector3(((i + 0.5) / n - 0.5) * w, y - 0.20, -d * 0.5 - 0.04), Vector3(0.52, 0.17, 0.18), PI * 0.5, {"paint": DARK}))
	return out


## Угловые камни вперевязку на высоту этажа. off - на сколько они дальше обычного: у каменной стены камни и сами выпирают.
static func quoins(w: float, d: float, y: float, h: float, off := 0.0) -> Array:
	var out := []
	var inn := 0.28 - off * 2.0
	for k in 4:
		var c := Vector3(w if k in [0, 1] else -w, 0, d if k in [0, 3] else -d) * 0.5
		var b := Basis(Vector3.UP, k * PI * 0.5)
		out.append(["ashlar", Transform3D(b, c * (Vector3.ONE - Vector3(inn / w, 0, inn / d)) + Vector3(0, y + h * 0.5, 0)), Vector3(0.34, h, 0.34), {"quoin": 1}])
	return out


## Проход шириной с человека по этим точкам: здесь ходят от двери к лестнице (см. Doorway.of), мебель не ставят.
static func lane(pts: Array) -> Array:
	var out := []
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var n := ceili(a.distance_to(b) / 0.3)
		for k in n + 1:
			out.append(Rect2(a.lerp(b, float(k) / n) - Vector2(0.32, 0.32), Vector2(0.64, 0.64)))
	return out


## Городской дом: каменный низ, штукатуреный верх, черепица. front смотрит в -z.
static func house(w: float, d: float, floors: int, paint: String, shop := false, no := 0) -> Array:
	const H := 2.8
	const T := 0.32
	var out := []
	for f in floors:
		var mat := "ashlar" if f == 0 else "plaster"
		var c := "" if f == 0 else paint
		var y := f * H
		var win := w * 0.30
		var holes := [[-win - 0.42, -win + 0.42, 0.95, 2.15], [win - 0.42, win + 0.42, 0.95, 2.15]]
		if f == 0:
			holes.append([-0.55, 0.55, 0.0, 2.2])
		elif w > 5.6:
			holes.append([-0.42, 0.42, 0.95, 2.15])
		out.append_array(_move(wall(mat, w, H, T, holes, c), Transform3D(Basis.IDENTITY, Vector3(0, y, -d * 0.5 + T * 0.5))))
		out.append_array(_move(wall(mat, w, H, T, holes.slice(0, 2), c), Transform3D(Basis.IDENTITY, Vector3(0, y, d * 0.5 - T * 0.5))))
		for s: float in [-1.0, 1.0]:
			out.append_array(_move(wall(mat, d - T * 2.0, H, T, [[-0.42, 0.42, 0.95, 2.15]], c), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * (w * 0.5 - T * 0.5), y, 0))))
			out.append(Blueprint._out(_fit("window", Vector3(s * (w * 0.5 - 0.08), y + 1.55, 0), 0.84, 1.2, PI * 0.5), int(s)))
		for o: Array in holes:
			var x := (float(o[0]) + float(o[1])) * 0.5
			if o[2] < 0.1:
				out.append(Blueprint._out(_fit("door", Vector3(x, 1.1, -d * 0.5 + 0.1), 1.1, 2.2), -1))
			else:
				out.append(Blueprint._out(_fit("window", Vector3(x, y + 1.55, -d * 0.5 + 0.08), 0.84, 1.2), -1))
				if o in holes.slice(0, 2):
					out.append(Blueprint._out(_fit("window", Vector3(x, y + 1.55, d * 0.5 - 0.08), 0.84, 1.2), 1))
		# Перекрытие с лазом для лестницы и каменный поясок по фасаду.
		if f > 0:
			out.append(_p("plank", Vector3(-0.55, y + 0.02, 0), Vector3(w - 1.1 - T * 2.0, 0.1, d - T * 2.0)))
			out.append(_p("plank", Vector3(w * 0.5 - T - 0.52, y + 0.02, -0.55), Vector3(1.04, 0.1, d - T * 2.0 - 1.1)))
			out.append_array(girdle(w, d, y - 0.06, paint == FACADE[0]))
			if paint == FACADE[0]:
				out.append_array(timbers(w, d, y, H))
			else:
				out.append_array(quoins(w, d, y + 0.05, H - 0.17 if f < floors - 1 else H - 0.05))
			for k in 3:
				out.append(_p("ladder", Vector3(w * 0.5 - T - 0.5, y - H + 0.5 + k * 0.98, d * 0.5 - T - 0.1), Vector3(0.56, 1.0, 0.08)))
			out.append_array(Blueprint.rail(Vector3(w * 0.5 - T - 1.04, y + 0.07, d * 0.5 - T - 1.17), Vector3(w * 0.5 - T - 0.08, y + 0.07, d * 0.5 - T - 1.17), 1))
	out.append_array(quoins(w, d, 0.0, H - 0.17, 0.04))
	var top := floors * H
	out.append_array(gable(w, d, top, w * 0.36, "plaster", paint, 0.24))  # дома стоят вплотную: широкий свес прошёл бы сквозь стену соседа
	if paint == FACADE[0]:
		out.append_array(truss(w, d, top, w * 0.36))
	else:
		# Карниз под фронтоном: по нему и глазу видно, где кончается стена.
		for e: float in [-1.0, 1.0]:
			out.append(_p("ashlar", Vector3(0, top - 0.02, e * (d * 0.5 + 0.06)), Vector3(w + 0.1, 0.22, 0.24), 0.0, {"belt": int(e), "nail": true}))
	if shop:
		out.append(Lamps.seat("lamp_anchor", "hook", Vector3(-0.85, 2.42, -d * 0.5), Vector3.FORWARD, 0.0, {"on": true, "watch": true}))
	else:
		out.append(_p("lantern_wall", Vector3(-0.85, 2.3, -d * 0.5 - 0.13), Vector3(0.14, 0.4, 0.26), 0.0, {"on": true, "watch": true}))
	if shop:
		# Навес над прилавком.
		out.append(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.34), Vector3(w * 0.3, 2.35, -d * 0.5 - 0.62)), Vector3(1.9, 0.05, 1.3), {"paint": "c94f3a", "awn": 0}])
		out.append(_p("table", Vector3(w * 0.3, 0.38, -d * 0.5 - 0.75), Vector3(1.3, 0.76, 0.7)))
	var win := w * 0.30
	var rooms := []
	for f in floors:
		# Внизу кухня с очагом или лавка, выше спальни. По лестнице у задней стены входят на каждый этаж.
		var holes := []
		for e: float in [-1.0, 1.0]:
			holes.append_array([[e * win, -d * 0.5, 0.84, 0.95, 2.15], [e * win, d * 0.5, 0.84, 0.95, 2.15], [e * w * 0.5, 0.0, 0.84, 0.95, 2.15]])
		if f > 0 and w > 5.6:
			holes.append([0.0, -d * 0.5, 0.84, 0.95, 2.15])
		var room := {"c": Vector3(0, f * H + 0.07 * float(f > 0), 0), "half": Vector2(w, d) * 0.5 - Vector2(T, T), "holes": holes, "high": H - 0.14, "use": "bed" if f > 0 else "shop" if shop else "live", "upstairs": floors > 1}
		if floors > 1:
			room.hatch = Vector2(w * 0.5 - T - 0.52, d * 0.5 - T - 0.55)
			if f == 0:
				room.free = lane([Vector2(w * 0.5 - T - 0.5, d * 0.5 - 0.8), Vector2(1.2, d * 0.5 - 2.3), Vector2(0, 1.0 - d * 0.5)])
		if f == 0:
			room.door = Vector3(0, 0, -d * 0.5)
		room.busy = []
		rooms.append(room)
	# Дымоход идёт от очага прямо вверх, через все этажи.
	var crest := top + w * 0.36 + 0.7
	for e: Dictionary in HouseBuild._hearths({"rooms": rooms, "q": {"rich": 1, "at": ["city"]}, "lift": 0.0, "skins": ["plaster"], "tone": no}):
		var h := crest - float(e.from)
		var yaw := atan2(float(e.n.x), float(e.n.y))
		out.append(_p("ashlar", Vector3(e.at.x, float(e.from) + h * 0.5, e.at.y), Vector3(0.6, h, 0.46), yaw, {"pipe": true}))
		out.append(_p("ashlar", Vector3(e.at.x, crest + 0.09, e.at.y), Vector3(0.80, 0.18, 0.66), yaw))
	for f in rooms.size():
		out.append_array(Rooms.fit(rooms[f], "town", 1, no + f * 7, T))
	return out


## Колокольня с залом: часовая башня видна издалека, по ней находят город.
static func belfry() -> Array:
	var out := []
	const W := 7.0
	const D := 10.0
	var holes := [[-0.7, 0.7, 0.0, 2.6]]
	out.append_array(_move(wall("ashlar", W, 4.6, 0.4, [], ""), Transform3D(Basis.IDENTITY, Vector3(0, 0, D * 0.5))))
	out.append_array(_move(wall("ashlar", W, 4.6, 0.4, holes, ""), Transform3D(Basis.IDENTITY, Vector3(0, 0, -D * 0.5))))
	for s: float in [-1.0, 1.0]:
		out.append_array(_move(wall("ashlar", D - 0.4, 4.6, 0.4, [[-3.0, -2.2, 1.3, 3.5], [-0.4, 0.4, 1.3, 3.5], [2.2, 3.0, 1.3, 3.5]], ""), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * (W * 0.5 - 0.2), 0, 0))))
		for z: float in [-2.6, 0.0, 2.6]:
			out.append(_fit("window", Vector3(s * (W * 0.5 - 0.1), 2.4, z), 0.8, 2.2, PI * 0.5))
	out.append_array(gable(W, D, 4.6, 2.9, "ashlar"))
	# Башня у входа.
	const B := 3.6
	var c := Vector3(0, 0, -D * 0.5 - B * 0.5 - 0.1)
	for k in 3:
		var y := k * 3.6
		var gate := [[-0.7, 0.7, 0.0, 2.6]] if k == 0 else [[-0.35, 0.35, 1.2, 2.6]]
		var open := gate if k < 2 else [[-0.9, 0.9, 0.7, 2.9]]
		for a in 4:
			var t := Transform3D(Basis(Vector3.UP, a * PI * 0.5), c + Vector3(0, y, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -B * 0.5 + 0.2))
			out.append_array(_move(wall("ashlar", B if a % 2 == 0 else B - 0.8, 3.6, 0.4, open if k > 0 or a == 0 else [], "" if k < 2 else "f6ecd8"), t))
		out.append(_p("ashlar", c + Vector3(0, y + 3.6, 0), Vector3(B + 0.5, 0.24, B + 0.5)))
	out.append_array(_spire(c + Vector3(0, 10.9, 0), B + 0.3, 3.4))
	out.append(_p("lantern", c + Vector3(0, 9.0, 0), Vector3(0.3, 0.45, 0.3), 0.0, {}) if false else _p("ashlar", c + Vector3(0, 7.55, 0), Vector3(1.2, 0.3, 1.2)))
	return out


## Шатёр: четыре ската черепицы сходятся к шпилю.
static func _spire(at: Vector3, w: float, h: float) -> Array:
	var out := []
	# Скаты треугольные: каждый из четырёх полос, чем выше, тем уже.
	var ang := atan2(h, w * 0.5)
	var len := sqrt(h * h + w * w * 0.25)
	for a in 4:
		var turn := Transform3D(Basis(Vector3.UP, a * PI * 0.5), at)
		for i in 5:
			var k := (i + 0.5) / 5.0
			var u := len * k
			var s := Transform3D(Basis(Vector3(0, 0, 1), -ang), Vector3(w * 0.5 - (w * 0.5) * (1.0 - k), 0, 0))
			s.origin = Vector3(w * 0.5 * k, h * (1.0 - k), 0)
			out.append(["tiles", turn * s, Vector3(len / 5.0 + 0.06, 0.12, w * k + 0.12), {}])
	out.append(_up("beam", at + Vector3(0, h * 0.4, 0), h * 0.6 + 1.3, 0.12))
	return out


## Вымпел на шесте.
static func flag(foot: Vector3, h: float, c: String) -> Array:
	return [_up("beam", foot, h, 0.12), ["sailcloth", Transform3D(Basis(Vector3.UP, 0.4), foot + Vector3(0.85, h - 0.55, 0.36)), Vector3(1.7, 0.9, 0.05), {"paint": c}]]


# --- у воды


## Зубцы вдоль отрезка: между ними бойницы.
static func _merlons(a: Vector3, b: Vector3, th: float) -> Array:
	var out := []
	var l := a.distance_to(b)
	var n := maxi(1 if l < 2.4 else 2, roundi(l / 2.0))  # на коротком - один: два камня в метр шириной въехали бы друг в друга
	var yaw := atan2(-(b - a).z, (b - a).x)
	for i in n:
		var at := a.lerp(b, (i + 0.5) / n)
		out.append(_p("ashlar", at + Vector3(0, 0.50, 0), Vector3(1.05, 1.0, th), yaw, {"pipe": true}))
		out.append(_p("ashlar", at + Vector3(0, 1.07, 0), Vector3(1.23, 0.18, th + 0.18), yaw))  # накрывной камень
	return out


## Форт: внешняя и внутренняя стены, между ними боевой ход, пушки в сторону моря, башня с флагом и ворота во двор.
## low - до какой глубины уходят стены, gate - высота земли у ворот. Середина двора в начале, море в -z и в сторону side.
static func fort(low: float, y: float, gate: float, side: float, paint: String) -> Array:
	const S := 14.0
	const W := 3.0
	var out := []
	var h := y - low
	for a in 4:
		var t := Transform3D(Basis(Vector3.UP, a * PI * 0.5), Vector3.ZERO)
		var back := a == 2
		# Внешняя стена двумя кусками, внизу контрфорс-скос.
		for k: float in [-1.0, 1.0]:
			if back:
				out.append([ "ashlar", t * Transform3D(Basis.IDENTITY, Vector3(k * (S * 0.25 + 0.65), low + h * 0.5, -S * 0.5 + 0.45)), Vector3(S * 0.5 - 1.3, h, 0.9), {"out": -1}])
			else:
				out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(k * S * 0.25, low + h * 0.5, -S * 0.5 + 0.45)), Vector3(S * 0.5, h, 0.9), {"out": -1}])
				out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(k * S * 0.25, low + h * 0.2, -S * 0.5 - 0.12)), Vector3(S * 0.5 + 0.1, h * 0.4, 0.5), {"out": -1}])
			out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(k * ((S * 0.5 - W) * 0.5 + (0.65 if back else 0.0)), low + (h - 0.3) * 0.5, -S * 0.5 + W - 0.2)), Vector3(S * 0.5 - W - (1.3 if back else 0.0), h - 0.3, 0.4), {"out": 1}])
			out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(k * ((S * 0.5 - W) * 0.5 + (0.65 if back else 0.0)), y - 0.10, -S * 0.5 + W + 0.06)), Vector3(S * 0.5 - W - (1.3 if back else 0.0), 0.22, 0.24), {"belt": 1, "nail": true}])
		if back:
			# Ворота: над проёмом перемычка до самого верха.
			for z: float in [-S * 0.5 + 0.45, -S * 0.5 + W - 0.2]:
				var g := gate + 3.0
				if y - g > 0.3:
					out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(0, (y + g) * 0.5, z)), Vector3(2.7, y - g, 0.9 if z < -S * 0.5 + 1.0 else 0.4), {}])
		out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(0, y - 0.14, -S * 0.5 + W * 0.5)), Vector3(S if a % 2 == 0 else S - W * 2.0, 0.28, W), {}])
		out.append_array(_move(_merlons(Vector3(-S * 0.5, y, -S * 0.5 + 0.32), Vector3(S * 0.5, y, -S * 0.5 + 0.32), 0.6), t))
	# Пушки в промежутках между зубцами.
	for x: float in [-4.0, 0.0, 4.0]:
		out.append(_p("cannon", Vector3(x, y + 0.46, -S * 0.5 + 1.55), Vector3(0.87, 0.9, 1.7)))
	for z: float in [-2.0, 2.0]:
		out.append(_p("cannon", Vector3(side * (S * 0.5 - 1.55), y + 0.46, z), Vector3(0.87, 0.9, 1.7), -side * PI * 0.5))
	# Башня в дальнем от моря углу.
	const B := 4.4
	var c := Vector3(-side * (S * 0.5 - B * 0.5 + 0.4), 0, S * 0.5 - B * 0.5 + 0.4)
	var ty := y + 4.2
	for a in 4:
		var t := Transform3D(Basis(Vector3.UP, a * PI * 0.5), c)
		out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(0, (low + ty) * 0.5, -B * 0.5 + 0.3)), Vector3(B if a % 2 == 0 else B - 1.2, ty - low, 0.6), {"out": -1}])
		out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(0, ty - 0.1, -B * 0.5 - 0.05)), Vector3(B + 0.5, 0.4, 0.5), {"out": -1}])
		out.append_array(_move(_merlons(Vector3(-B * 0.5, ty + 0.1, -B * 0.5 + 0.1), Vector3(B * 0.5, ty + 0.1, -B * 0.5 + 0.1), 0.5), t))
	out.append(_p("ashlar", c + Vector3(0, ty - 0.1, 0), Vector3(B - 0.6, 0.3, B - 0.6)))
	out.append_array(_move(flag(Vector3(0, 0, 0), 4.6, paint), Transform3D(Basis.IDENTITY, c + Vector3(0, ty, 0))))
	# Лестница со двора на боевой ход, вдоль внутренней стены.
	var n := maxi(2, ceili((y - gate) / 0.38))
	for i in n:
		var top := gate + (i + 1) * (y - gate) / n
		out.append(_p("ashlar", Vector3(side * (S * 0.5 - W - 0.95), (gate - 0.8 + top) * 0.5, 3.6 - (i + 0.5) * minf(0.5, 7.0 / n)), Vector3(1.4, top - gate + 0.8, minf(0.5, 7.0 / n))))
	return out


## Маяк: ярусы в полоску, площадка, фонарная и шапка. foot - верх каменного основания.
static func beacon() -> Array:
	var out := []
	for y: float in [-0.3, 0.3]:
		for a in 2:
			out.append(_p("ashlar", Vector3(0, y, 0), Vector3(5.6 - y, 0.6, 5.6 - y), a * PI * 0.25, {"tier": true}))
	const N := 8
	var y := 0.6
	for k in 5:
		var r := 1.95 - k * 0.17
		for i in N:
			var a := i * TAU / N
			var hole := k == 0 and i == 0
			out.append(["plaster", Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(cos(a) * r, y + 1.1, sin(a) * r)), Vector3(2.0 * (r + 0.15) * tan(PI / N), 2.2, 0.3), {"paint": "c8452f" if k % 2 else "f4ecdc", "arc": r}] if not hole else ["ashlar", Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(cos(a) * r, y + 2.05, sin(a) * r)), Vector3(2.0 * (r + 0.15) * tan(PI / N), 0.3, 0.34), {}])
		y += 2.2
	for a in 2:
		out.append(_p("ashlar", Vector3(0, y + 0.12, 0), Vector3(3.4, 0.26, 3.4), a * PI * 0.25))
	for i in N:
		var a := (i + 0.5) * TAU / N
		out.append(_up("beam", Vector3(cos(a) * 1.0, y + 0.25, sin(a) * 1.0), 1.7, 0.1, {"paint": "3e3a44"}))
		out.append(_up("beam", Vector3(cos(a) * 1.75, y + 0.25, sin(a) * 1.75), 0.9, 0.07, {"paint": "3e3a44"}))
		var b := a + PI / N
		out.append(_p("beam", Vector3(cos(b) * 1.75 * cos(PI / N), y + 1.12, sin(b) * 1.75 * cos(PI / N)), Vector3(3.5 * sin(PI / N) + 0.06, 0.07, 0.07), PI * 0.5 - b, {"paint": "3e3a44"}))
	out.append(Lamps.seat("brazier", "stand", Vector3(0, y + 0.25, 0), Vector3.FORWARD, 0.0, {"on": true, "watch": true}))
	out.append(_p("ashlar", Vector3(0, y + 2.02, 0), Vector3(2.5, 0.16, 2.5), PI * 0.125))
	out.append_array(_spire(Vector3(0, y + 2.1, 0), 2.7, 1.4))
	return out


## Портовый кран: рубленая башня с крышей, стрела над водой, канат с грузом.
static func crane() -> Array:
	var out := []
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			out.append(_up("beam", Vector3(x, 0, z), 4.4, 0.24))
	for y: float in [1.9, 4.3]:
		for s: float in [-1.0, 1.0]:
			out.append(_p("beam", Vector3(0, y, s), Vector3(2.5, 0.2, 0.2)))
			out.append(_p("beam", Vector3(s, y, 0), Vector3(2.5, 0.2, 0.2), PI * 0.5))
	out.append(_p("plank", Vector3(0, 2.05, 0), Vector3(2.4, 0.1, 2.4)))
	for s: float in [-1.0, 1.0]:
		out.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 3.2, s * 1.0)), Vector3(2.3, 0.08, 2.1), {}])
	out.append_array(_move(gable(2.6, 2.6, 4.4, 1.1, "plank"), Transform3D(Basis(Vector3.UP, 0.0), Vector3.ZERO)))
	# Стрела смотрит в -z и вверх.
	var ang := 0.62
	var jib := Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, ang), Vector3(0, 3.0 + 4.0 * sin(ang), -0.4 - 4.0 * cos(ang)))
	out.append(["beam", jib, Vector3(8.0, 0.26, 0.26), {}])
	out.append(["beam", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, 1.05), Vector3(0, 3.1, -1.75)), Vector3(3.3, 0.18, 0.18), {}])
	var tip := Vector3(0, 3.0 + 7.8 * sin(ang), -0.4 - 7.8 * cos(ang))
	# Без дела канат выбран, груз на нём не висит: иначе мачты и борт судна у пирса цепляют его и не отойти.
	out.append(_up("beam", tip + Vector3(0, -0.9, 0), 0.8, 0.05, {"paint": "b99a63"}))
	return out


## Склад над водой: дощатый сарай на сваях под черепицей, со стороны моря открыт.
static func shed(low: float) -> Array:
	const W := 8.0
	const D := 7.0
	var out := []
	for x: float in [-3.7, -1.25, 1.25, 3.7]:
		for z: float in [-3.2, 0.0, 3.2]:
			out.append(_up("log", Vector3(x, low, z), -low - 0.12, 0.3))
	for z: float in [-3.2, 0.0, 3.2]:
		out.append(_p("beam", Vector3(0, -0.2, z), Vector3(W, 0.22, 0.22)))
	for i in 7:
		out.append(_p("plank", Vector3(0, -0.04, -D * 0.5 + 0.5 + i), Vector3(W, 0.09, 0.985)))
	for x: float in [-3.8, 3.8]:
		for z: float in [-3.3, 0.0, 3.3]:
			out.append(_up("beam", Vector3(x, 0, z), 3.2, 0.2))
	for s: float in [-1.0, 1.0]:
		for k in 3:
			out.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(s * 3.8, 0.52 + k * 1.02, 0)), Vector3(6.6, 0.07, 1.02), {}])
		out.append(_p("beam", Vector3(0, 3.1, s * 3.3), Vector3(W - 0.2, 0.2, 0.2)))
	for k in 3:
		for x: float in [-2.65, 2.65]:
			out.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 0.52 + k * 1.02, 3.3)), Vector3(2.4, 0.07, 1.02), {}])
	out.append_array(gable(W, D, 3.2, 2.3, "plank"))
	for i in 5:
		out.append(_p("barrel", Vector3(-3.2 + (i % 3) * 0.75, 0.47, 1.9 - (i / 3) * 0.75), Vector3(0.66, 0.9, 0.66), i * 0.7))
	out.append(_p("chest", Vector3(2.6, 0.35, 1.8), Vector3(0.92, 0.66, 0.54)))
	return out


## Главный пирс от набережной в море: сваи парами, раскосы, настил, на конце площадка. depth.call(x, z) - дно в этой точке.
static func jetty(l: float, w: float, head: float, bed: Callable) -> Array:
	var out := []
	var n := roundi(l)
	for i in n:
		out.append(_p("plank", Vector3(0, -0.05, -i - 0.5), Vector3(w, 0.1, 0.985)))
	var z := -1.2
	while z > -l:
		for s: float in [-1.0, 1.0]:
			var x := s * (w * 0.5 - 0.2)
			var b: float = bed.call(x, z)
			out.append(_up("log", Vector3(x, b - 0.6, z), 0.1 - b + 0.6 - 0.2 + (0.95 if roundi(-z) % 6 < 3 else 0.0), 0.28))
		out.append(_p("beam", Vector3(0, -0.22, z), Vector3(w + 0.3, 0.2, 0.2)))
		if z < -3.0:
			var b: float = maxf(bed.call(0.0, z), -4.5)
			var tall := -b - 0.4
			if tall > 1.0:
				var a := atan2(tall, w - 0.6)
				out.append(["beam", Transform3D(Basis(Vector3.BACK, a if roundi(-z) % 2 else -a), Vector3(0, -0.3 - tall * 0.5, z)), Vector3(sqrt(tall * tall + (w - 0.6) * (w - 0.6)), 0.13, 0.13), {}])
		z -= 3.0
	# Площадка на конце.
	for i in 5:
		out.append(_p("plank", Vector3(0, -0.05, -l - i - 0.5), Vector3(head, 0.1, 0.985)))
	for x: float in [-head * 0.5 + 0.3, -head * 0.17, head * 0.17, head * 0.5 - 0.3]:
		for q: float in [-l - 0.4, -l - 4.6]:
			var b: float = bed.call(x, q)
			out.append(_up("log", Vector3(x, b - 0.6, q), 0.6 - b + (0.8 if absf(x) > head * 0.3 else -0.2), 0.3))
	for q: float in [-l - 0.4, -l - 4.6]:
		out.append(_p("beam", Vector3(0, -0.22, q), Vector3(head, 0.22, 0.22)))
	return out


static func cargo(at: Vector3, k: int) -> Array:
	var out := []
	match k % 4:
		0:
			for i in 3:
				out.append(_p("barrel", at + Vector3((i % 2) * 0.72, 0.45, (i / 2) * 0.72), Vector3(0.66, 0.9, 0.66), i * 1.1))
			out.append(_p("barrel", at + Vector3(0.36, 1.35, 0.2), Vector3(0.66, 0.9, 0.66), 0.4))
		1:
			for i in 3:
				out.append(_p("chest", at + Vector3(0, 0.33 + 0.66 * (i / 2), (i % 2) * 0.62), Vector3(0.92, 0.66, 0.54), 0.05 * i))
		2:
			for i in 2:
				out.append(_p("barrel", at + Vector3(0, 0.45, i * 0.75), Vector3(0.66, 0.9, 0.66), i * 1.1))
			out.append(_p("chest", at + Vector3(0.95, 0.33, 0.3), Vector3(0.92, 0.66, 0.54), PI * 0.5))
		3:
			for i in 6:
				var r := i if i < 3 else i - 3
				out.append(_p("log", at + Vector3((r - 1) * 0.31 + (0.15 if i > 2 else 0.0), 0.15 + (0.27 if i > 2 else 0.0), 0.5), Vector3(2.4, 0.3, 0.3), PI * 0.5) if i < 5 else _p("barrel", at + Vector3(1.0, 0.45, 0), Vector3(0.66, 0.9, 0.66)))
	return out


# --- место


## Где встанет порт: набережная идёт за берегом ломаной из прямых участков. Пусто - места нет. t - кадр у причала: x вдоль берега,
## -z к воде, высота - уровень воды. side - по какую сторону от причала строить. wings - участки дальше первого: [{f, len}].
static func site(t: Transform3D, side: float) -> Dictionary:
	var q := _section(t, side, 5.0, 6, 11)
	if q.is_empty():
		return {}
	q.side = side
	q.wings = []
	var at: Dictionary = q
	for i in 3:
		var f: Transform3D = at.f
		var end := f * Vector3(side * float(at.len) * 0.5, -TOP, 0)
		var next := _section(Transform3D(f.basis, end), side, 1.75, 5, 10)
		if next.is_empty():
			break
		var g: Transform3D = next.f
		var from := g * Vector3(-side * float(next.len) * 0.5, -TOP, 0)
		# Слишком резкий поворот берега или разрыв - дальше набережной нет.
		if from.distance_to(end) > 9.0 or f.basis.z.angle_to(g.basis.z) > 1.0 or (f.affine_inverse() * g.origin).x * side < float(at.len) * 0.5:
			break
		(q.wings as Array).append(next)
		at = next
	return q


## Прямой участок вдоль кромки воды: от first метров и дальше, точек от least до most.
static func _section(t: Transform3D, side: float, first: float, least: int, most: int) -> Dictionary:
	var pts: Array[Vector3] = []
	for i in most:
		var x := side * (first + i * 3.5)
		var z := 20.0
		var got := Vector3.INF
		while z > -26.0:
			var p := t * Vector3(x, 0, z)
			var l := G.world.water_level(p.x, p.z)
			if l > -900.0 and G.world.height(p.x, p.z) < l - 0.15:
				got = Vector3(x, 0, z)
				break
			z -= 0.5
		if got == Vector3.INF or not pts.is_empty() and absf(got.z - pts[-1].z) > 7.0:
			break
		pts.append(got)
	if pts.size() < least:
		return {}
	# Прямая через кромку: набережная ровная, а берег кривой.
	var mx := 0.0
	var mz := 0.0
	for p in pts:
		mx += p.x / pts.size()
		mz += p.z / pts.size()
	var a := 0.0
	var b := 0.0
	for p in pts:
		a += (p.x - mx) * (p.z - mz)
		b += (p.x - mx) * (p.x - mx)
	var yaw := -atan(a / b)
	var f := t * Transform3D(Basis(Vector3.UP, yaw), Vector3(mx, 0, mz))
	# Передний край - по самой глубокой бухте, но не дальше четырёх шагов от средней линии.
	var out := 0.0
	for p in pts:
		out = minf(out, (f.affine_inverse() * (t * p)).z)
	f = f * Transform3D(Basis.IDENTITY, Vector3(0, TOP, maxf(out, -4.0) - 1.2))
	return {"f": f, "len": pts.size() * BAY}


## Есть ли отсюда выход: порт на замкнутом озере судам ни к чему, в него не войти и из него не уйти. known - уже обойдённая вода:
## клетка -> выходит ли она на простор. Считать можно в потоке.
static func outlet(p: Vector3, known := {}) -> bool:
	var w := G.world
	var S := 6.0
	var o := Vector2i(roundi(p.x / S), roundi(p.z / S))
	var wet := func(c: Vector2i) -> bool:
		var l := w.water_level(c.x * S, c.y * S)
		return l > -900.0 and w.height(c.x * S, c.y * S) < l - 1.9
	if not wet.call(o):
		# У самой кромки мелко: ближайшая глубокая клетка.
		var near := Vector2i.MAX
		for r in range(1, 6):
			for x in range(-r, r + 1):
				for z in range(-r, r + 1):
					if maxi(absi(x), absi(z)) == r and near == Vector2i.MAX and wet.call(o + Vector2i(x, z)):
						near = o + Vector2i(x, z)
		if near == Vector2i.MAX:
			return false
		o = near
	if known.has(o):
		return known[o]
	var seen := {o: true}
	var turn: Array[Vector2i] = [o]
	var i := 0
	var out := false
	while i < turn.size() and not out and turn.size() < 9000:
		var c := turn[i]
		i += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			if seen.has(n) or not wet.call(n):
				continue
			seen[n] = true
			turn.append(n)
			out = out or (Vector2(n - o) * S).length() > 260.0
	for c in turn:
		known[c] = out
	return out


## Лучшее место порта в округе деревни: где набережная выйдет длиннее, вода шире, а до огня ближе. Причал и стапель не трогаем.
## Считать можно в потоке. job: p, fire, shore, yard.
static func scout(job: Dictionary) -> Dictionary:
	var w := G.world
	var best := {}
	var most := -1e9
	var known := {}
	var seen: Array[Vector3] = []
	var frames: Array[Transform3D] = []
	var old := Vector3(job.shore[0], 0, job.shore[1])
	var turn: float = job.shore[2]
	frames.append(_facing(old, Vector3(cos(turn), 0, sin(turn))))
	seen.append(old)
	for i in 24:
		var a := i * TAU / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		var r := 26.0
		while r < 125.0:
			var p: Vector3 = (job.p as Vector3) + d * r
			var q := p + d * 6.0
			var l := w.water_level(q.x, q.z)
			if l > -900.0 and w.height(q.x, q.z) < l - 1.0:
				p.y = 0.0
				if not seen.any(func(o: Vector3) -> bool: return o.distance_to(p) < 24.0):
					seen.append(p)
					frames.append(_facing(p, d))
				break
			r += 4.0
	for t in frames:
		for side: float in [1.0, -1.0]:
			var q := site(t, side)
			if q.is_empty():
				continue
			var parts: Array = [q] + (q.wings as Array)
			var long := 0.0
			var bad := false
			for o: Dictionary in parts:
				long += o.len
				bad = bad or _by(o, old) < 6.0 or not (job.yard as Array).is_empty() and _by(o, Vector3(job.yard[0], 0, job.yard[1])) < 11.0
			if bad:
				continue
			var wide := minf(reach(q.f, 0.0), reach(q.f, side * float(q.len) * 0.3))
			# Порту нужна глубина у конца пирса: где и шлюпу мелко, там строят мостки, а не порт.
			var bed := 0.0
			var tip := 14.0
			for z in range(8, 42, 3):
				var d := minf(_deep(q.f, 0.0, -float(z)), _deep(q.f, side * float(q.len) * 0.3, -float(z)))
				if d > bed and float(z) + 21.0 < wide:
					bed = d
					tip = z
			if bed < 2.0:
				continue
			var cost := minf(bed, 4.5) * 9.0 + minf(long, 130.0) + minf(wide, 80.0) * 1.1 - maxf(0.0, G.flat((q.f as Transform3D).origin).distance_to(G.flat(job.fire)) - 35.0) * 0.8
			if wide > 24.0 and cost > most and outlet((q.f as Transform3D) * Vector3(0, 0, -tip), known):
				most = cost
				best = q
	return best


## Кадр у кромки: x вдоль берега, -z к воде (d), высота - уровень воды.
static func _facing(p: Vector3, d: Vector3) -> Transform3D:
	var q := p + d * 6.0
	var o := p - d * 2.0
	o.y = G.world.water_level(q.x, q.z)
	return Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), o)


## Далеко ли точка от мостовой участка.
static func _by(o: Dictionary, p: Vector3) -> float:
	var q := (o.f as Transform3D).affine_inverse() * Vector3(p.x, (o.f as Transform3D).origin.y, p.z)
	return Vector2(maxf(0.0, absf(q.x) - float(o.len) * 0.5), maxf(0.0, absf(q.z - DEEP * 0.5) - DEEP * 0.5)).length()


## Сколько чистой воды прямо от набережной: до другого берега или мели. 0 - воды здесь нет вовсе.
static func reach(f: Transform3D, x: float) -> float:
	var wet := false
	var z := -4.0
	while z < 90.0:
		var d := _deep(f, x, -z)
		if d > 1.2:
			wet = true
		elif wet and d < 0.9:
			return z
		z += 2.0
	return 90.0 if wet else 0.0


## Длина пирса: до глубины need, но не упираясь в тот берег - за площадкой остаётся вода для прохода.
static func _span(f: Transform3D, x: float, least: float, most: float, need: float) -> float:
	var open := reach(f, x)
	var long := least
	while long < most and long + 23.0 <= open and _deep(f, x, -long - 3.0) < need and _deep(f, x, -long - 6.0) > _deep(f, x, -long - 3.0) - 0.3:
		long += 2.0
	return clampf(open - 21.0, 6.0, long)


static func _ground(f: Transform3D, x: float, z: float) -> float:
	var p := f * Vector3(x, 0, z)
	return G.world.height(p.x, p.z) - f.origin.y


## Глубина воды под точкой.
static func _deep(f: Transform3D, x: float, z: float) -> float:
	return -TOP - _ground(f, x, z)


## Выровнять землю под площадь: всё, что выше уровня y, срезают.
static func cut(f: Transform3D, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	var x := x0
	while x <= x1:
		var z := z0
		while z <= z1:
			var h := _ground(f, x, z)
			var k := 0
			while h > y + 0.05 and k < 8:
				var c := f * Vector3(x, maxf(y + 1.15, h - 0.9), z)
				G.terrain.dig(c, 1.35, 0.9)
				var was := h
				h = _ground(f, x, z)
				k += 1
				if h > was - 0.05:
					break
			z += 1.5
		x += 1.5


## Набережная: стена в воду, поверх - камень потемнее, мостовая до берега, сзади подпорная стена, если там холм.
## ends - с каких торцов она кончается и нужна боковая стенка.
static func _deck(f: Transform3D, l: float, ends: Array) -> Array:
	var out := []
	var n := roundi(l / BAY)
	for i in n:
		var x := -l * 0.5 + (i + 0.5) * BAY
		var low := minf(minf(_ground(f, x - 1.6, 0.2), _ground(f, x + 1.6, 0.2)), -TOP) - 0.8
		out.append(_p("ashlar", Vector3(x, (low - 0.3) * 0.5, 0.45), Vector3(BAY, -0.3 - low, 0.9), 0.0, {"out": -1, "deep": 1.8}))
		out.append(_p("block", Vector3(x, -0.15, 0.42), Vector3(BAY, 0.3, 1.1)))
		out.append(_p("ashlar", Vector3(x, -0.15, 1.0 + (DEEP - 1.0) * 0.5), Vector3(BAY, 0.3, DEEP - 1.0)))
		if i % 2 == 0:
			out.append(_up("log", Vector3(x + BAY * 0.5, 0.0, 0.55), 0.62, 0.26, {"nail": true}))
		if i % 3 == 1:
			out.append(Lamps.seat("lamp_street", "stand", Vector3(x, 0.0, 1.5), Vector3.FORWARD, 0.0, {"on": true, "watch": true}))
		var h := maxf(_ground(f, x, DEEP + 0.9), maxf(_ground(f, x - 1.5, DEEP + 0.9), _ground(f, x + 1.5, DEEP + 0.9)))
		if h > 0.6:
			h = minf(h + 0.35, 5.0)
			out.append(_p("ashlar", Vector3(x, h * 0.5 - 0.4, DEEP + 0.2), Vector3(BAY, h + 0.8, 0.6), 0.0, {"out": -1, "deep": h}))
	for s: float in ends:
		var low := minf(_ground(f, s * l * 0.5, 0.5), _ground(f, s * l * 0.5, 4.0)) - 0.8
		out.append(_p("ashlar", Vector3(s * (l * 0.5 - 0.3), (low - 0.3) * 0.5, DEEP * 0.5 + 0.4), Vector3(DEEP - 0.8, -0.3 - low, 0.6), PI * 0.5))
	return out


## Причальные тумбы стоят по краю набережной, но не посреди входа на пирс: в них упирались и шли сквозь них.
static func _unpost(list: Array, x: float, wide: float) -> void:
	for i in range(list.size() - 1, -1, -1):
		var q: Array = list[i]
		var o := (q[1] as Transform3D).origin
		if q[0] == "log" and (q[3] as Dictionary).has("nail") and absf(o.x - x) < wide * 0.5 + 0.15 and o.z < 1.0:
			list.remove_at(i)


## Угол между двумя участками набережной: стенка от края до края и мостовая, которая закрывает клин за ней.
## a и b - края участков, z1 и z2 - куда у них суша.
static func _joint(a: Vector3, b: Vector3, z1: Vector3, z2: Vector3, side: float) -> Array:
	var back := (z1 + z2).normalized()
	var x := Vector3.UP.cross(back)
	var g := Transform3D(Basis(x, Vector3.UP, back), (a + b) * 0.5)
	var d := b - a
	var along := maxf(0.0, d.dot(x) * side)
	var spread := maxf(0.0, ((z2 - z1) * DEEP).dot(x) * side)  # в бухте тылы участков расходятся
	var step := absf(d.dot(back)) * 0.5
	var out := []
	if spread < 0.5:
		var deep := DEEP * z1.dot(back) + step - 0.4
		out = _move([_p("ashlar", Vector3(0, -0.18, step + 0.3 + deep * 0.5), Vector3(along + 0.5, 0.3, deep))], g)
	else:
		# В бухте клин раскрывается к суше: спереди одна плита, сзади - веер из узких, иначе углы торчат над землёй.
		var half := DEEP * 0.5
		out.append(["ashlar", Transform3D(g.basis, g.origin + back * (half * 0.5 + 0.2) + Vector3(0, -0.18, 0)), Vector3((a + z1 * half).distance_to(b + z2 * half) + 0.2, 0.3, half + 0.1), {}])
		var wide := (a + z1 * DEEP).distance_to(b + z2 * DEEP)
		var n := clampi(roundi(wide / 2.0), 1, 4)
		for i in n:
			var k := (i + 0.5) / n
			var to := z1.lerp(z2, k).normalized()
			out.append(["ashlar", Transform3D(Basis(Vector3.UP.cross(to), Vector3.UP, to), a.lerp(b, k) + to * half * 1.5 + Vector3(0, -0.18 - 0.012 * (i % 2), 0)), Vector3(maxf(wide / n + 0.2, 1.45), 0.3, half), {}])
	# Под мостовой угла - опора, чтобы плита не висела над водой.
	for z: float in [1.6, DEEP - 1.0]:
		var c := g * Vector3(0, 0, step + z)
		var low := minf(_ground(Transform3D(g.basis, c), 0.0, 0.0), -TOP) - 0.8
		out.append(["ashlar", Transform3D(g.basis, c + Vector3(0, (low - 0.33) * 0.5, 0)), Vector3(1.4, -0.33 - low, 1.4), {}])
	if d.length() > 0.5:
		var u := d.normalized()
		var h := Transform3D(Basis(u, Vector3.UP, u.cross(Vector3.UP)), (a + b) * 0.5)
		var low := minf(minf(_ground(h, -d.length() * 0.4, 0.0), _ground(h, d.length() * 0.4, 0.0)), -TOP) - 0.8
		out.append_array(_move([
			_p("ashlar", Vector3(0, (low - 0.34) * 0.5, 0.0), Vector3(d.length() + 0.7, -0.34 - low, 0.8), 0.0, {"out": -side, "deep": 1.8}),
			_p("block", Vector3(0, -0.165, 0.0), Vector3(d.length() + 0.9, 0.3, 1.0)),
		], h))
	return out


## Мостки на сваях для лодок, без площадки.
static func finger(l: float, w: float, bed: Callable) -> Array:
	var out := []
	for i in roundi(l):
		out.append(_p("plank", Vector3(0, -0.05, -i - 0.5), Vector3(w, 0.1, 0.985)))
	var z := -1.2
	while z > -l:
		for s: float in [-1.0, 1.0]:
			var x := s * (w * 0.5 - 0.15)
			var b: float = bed.call(x, z)
			out.append(_up("log", Vector3(x, b - 0.6, z), 0.5 - b + (0.8 if s > 0.0 else 0.0), 0.22))
		out.append(_p("beam", Vector3(0, -0.2, z), Vector3(w + 0.2, 0.2, 0.18)))
		z -= 2.8
	return out


## Торговая палатка на набережной: четыре стойки, полосатый навес и прилавок с товаром.
static func stall(k: int) -> Array:
	var out := []
	for x: float in [-1.3, 1.3]:
		for z: float in [-0.9, 0.9]:
			out.append(_up("log", Vector3(x, 0, z), 2.2 if z < 0.0 else 2.45, 0.12))
	var c: String = ["c94f3a", "4f8f8a", "e0a93c"][k % 3]
	out.append(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.13), Vector3(0, 2.38, -0.06)), Vector3(3.1, 0.05, 2.5), {"paint": c, "awn": k % 3}])
	out.append(_p("plank", Vector3(0, 0.85, -0.7), Vector3(2.5, 0.08, 0.7), 0.0, {"wares": k % 3}))
	for x: float in [-1.0, 1.0]:
		out.append(_p("plank", Vector3(x, 0.4, -0.7), Vector3(0.6, 0.8, 0.08), PI * 0.5))
	return out


## Участок набережной дальше главного. no - какой по счёту: торговый пирс, рыбацкие мостки, снова пирс.
static func _wing(f: Transform3D, l: float, side: float, no: int, last: bool, tone: int, into: Dictionary) -> Array:
	var out := _deck(f, l, [side] if last else [])
	if no % 2 == 0:
		_unpost(out, side * -l * 0.12, 3.4)
	else:
		for i in 3:
			_unpost(out, (i - 1) * l * 0.31, 1.7)
	var yaw := f.basis.get_euler().y
	var sea := -TOP + 0.1
	var w3 := func(x: float, y: float, z: float) -> Array: return G.arr(f * Vector3(x, y, z))
	if no % 2 == 0:
		var px := side * -l * 0.12
		var long := _span(f, px, 16.0, 40.0, 4.2)
		var pier := Transform3D(Basis.IDENTITY, Vector3(px, -0.25, 0))
		out.append_array(_move(jetty(long, 3.4, 10.0, func(x: float, z: float) -> float: return _ground(f, px + x, z) + 0.25), pier))
		for i in 4:
			out.append_array(_move(cargo(Vector3(-1.0 if i % 2 else 1.4, 0, -4.0 - i * (long - 6.0) / 4.0), i + tone / 3 + no), pier))
		out.append_array(_move(crane(), pier * Transform3D(Basis(Vector3.UP, -side * 0.5 * PI), Vector3(side * 3.2, 0, -long - 2.5))))
		(into.piers as Array).append({"root": w3.call(px, -0.2, 0.0), "tip": w3.call(px, -0.2, -long - 2.0), "wide": 3.4})
		var pier_no := (into.piers as Array).size() - 1
		for s: float in [-1.0, 1.0]:
			var d := _deep(f, px + s * 5.0, -long * 0.55)
			if d > 0.9:
				(into.berths as Array).append({"at": w3.call(px + s * 4.3, sea, -long * 0.5), "yaw": yaw, "deep": d, "l": long - 3.0, "pier": pier_no})
		# Склад на сваях с другого края.
		var wx := side * l * 0.32
		var deep := 0.0
		for x: float in [-3.7, 3.7]:
			deep = minf(deep, _ground(f, wx + x, -7.0))
		if l > 27.0:
			out.append_array(_move(shed(deep - 0.8), Transform3D(Basis.IDENTITY, Vector3(wx, 0, -3.6))))
			(into.stores as Array).append(w3.call(wx, 0.05, 0.6))
	else:
		for i in 3:
			var px := (i - 1) * l * 0.31
			var long := minf(9.0 + (i * 2 + tone) % 3, maxf(5.0, reach(f, px) - 16.0))
			out.append_array(_move(finger(long, 1.7, func(x: float, z: float) -> float: return _ground(f, px + x, z) + 0.75), Transform3D(Basis.IDENTITY, Vector3(px, -0.75, 0))))
			for s: float in [-1.0, 1.0]:
				if _deep(f, px + s * 2.2, -long * 0.6) > 0.5:
					(into.slips as Array).append([w3.call(px + s * 2.2, sea, -long * 0.6), yaw])
			(into.piers as Array).append({"root": w3.call(px, -0.7, 0.0), "tip": w3.call(px, -0.7, -long + 0.8), "wide": 1.7})
			out.append(_p("ashlar", Vector3(px, -0.55, -0.1), Vector3(1.9, 0.5, 0.5)))
	for i in 3:
		var x := (i - 1) * l * 0.3 + l * 0.12
		if (i + no) % 2:
			out.append_array(_move(stall(i + tone + no), Transform3D(Basis.IDENTITY, Vector3(x, 0, DEEP - 1.6))))
		else:
			out.append_array(cargo(Vector3(x, 0, DEEP - 1.8), i + tone + no))
	return _move(out, f)


## Камни косы и маяка, о которые заденет судно: [x, z, поворот, длина вдоль -z, ширина]. list - [предмет, кадр, размер].
static func mole(list: Array, sea: float) -> Array:
	var out := []
	for q: Array in list:
		var x: Transform3D = q[1]
		var z: Vector3 = q[2]
		var wet := false  # и форт у самой кромки: нос судна свисает над берегом
		for e: Vector2 in [Vector2.ZERO, Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			wet = wet or Dockside._deep(x * Vector3((z.x * 0.5 + 3.0) * e.x, 0, (z.z * 0.5 + 3.0) * e.y)) > 0.3
		if wet and x.origin.y + z.y * 0.5 > sea - 3.0 and x.origin.y - z.y * 0.5 < sea + 2.0:
			out.append([snappedf(x.origin.x, 0.01), snappedf(x.origin.z, 0.01), snappedf(x.basis.get_euler().y, 0.001), snappedf(z.z, 0.01), snappedf(z.x, 0.01)])
	return out


## Весь порт списком деталей в мире и v.port - где что стоит.
static func plan(v: Dictionary, q: Dictionary) -> Array:
	var f: Transform3D = q.f
	var side: float = q.side
	var l: float = q.len
	var out := []
	var tone := absi(hash(str(v.id)))
	var wings: Array = q.get("wings", [])
	out.append_array(_deck(f, l, [-side] if not wings.is_empty() else [-1.0, 1.0]))
	_unpost(out, side * -l * 0.32, 3.4)
	# Лестница к воде и место для шлюпок.
	var bx := side * -l * 0.12
	for i in 5:
		out.append(_p("ashlar", Vector3(bx, -0.3 - i * 0.3 - 0.75, -0.25 - i * 0.42), Vector3(3.0, 1.5, 0.46)))
	# Пирс.
	var px := side * -l * 0.32
	var long := _span(f, px, 14.0, 42.0, 4.6)  # к концу пирса подходят суда с осадкой в четыре метра
	var pier := Transform3D(Basis.IDENTITY, Vector3(px, -0.25, 0))
	out.append_array(_move(jetty(long, 3.4, 12.0, func(x: float, z: float) -> float: return _ground(f, px + x, z) + 0.25), pier))
	out.append_array(_move(crane(), pier * Transform3D(Basis(Vector3.UP, side * 0.5 * PI), Vector3(-side * 3.9, 0, -long - 2.5))))
	for i in 4:
		out.append_array(_move(cargo(Vector3(1.0 if i % 2 else -1.6, 0, -3.5 - i * (long - 5.0) / 4.0), i + tone), pier))
	out.append_array(_move(cargo(Vector3(side * 2.4, 0, -long - 2.0), tone / 7), pier))
	out.append_array(_move(flag(Vector3(side * 5.6, 0, -long - 4.6), 4.0, "b9502f"), pier))
	# Склад на сваях.
	var wx := side * l * 0.20
	var deep := 0.0
	for x: float in [-3.7, 3.7]:
		deep = minf(deep, _ground(f, wx + x, -7.0))
	out.append_array(_move(shed(deep - 0.8), Transform3D(Basis.IDENTITY, Vector3(wx, 0, -3.6))))
	# Форт и маяк стоят там, где порт кончается.
	var g := f
	var gl := l
	if not wings.is_empty():
		g = wings[-1].f
		gl = wings[-1].len
	var far := []
	# Форт у набережной или на горе над ней, лицом к морю: где ровнее и ближе.
	var fx := side * (gl * 0.5 + 8.6)
	var fz := 5.4
	var spot := {}
	var spots := []
	for s: float in [side] if not wings.is_empty() else [side, -side]:
		for dx: float in [8.6, 13.0, 18.0, 26.0]:
			for dz: float in [5.4, 10.0, 16.0, 22.0, 30.0]:
				if s == side or dx > 12.0:  # с другой стороны причал и стапель
					spots.append([s, dx, dz])
		for dz: float in [24.0, 32.0, 40.0]:
			spots.append([s, -6.0, dz])
	for c: Array in spots:
		var x: float = c[0] * (gl * 0.5 + c[1])
		var lo := 1e9
		var hi := -1e9
		var wet := 0
		for a in 5:
			for b in 5:
				var y := _ground(g, x + (a - 2) * 3.5, c[2] + (b - 2) * 3.5)
				lo = minf(lo, y)
				hi = maxf(hi, y)
				wet += 1 if y < -TOP else 0
		if hi - lo > 11.0 or lo < -6.0 or hi > 26.0:
			continue
		# В воде форт стоит, только если примыкает к набережной и не запирает проход.
		if wet > 0 and (c[1] > 9.0 or c[2] > 6.0 or wet > 15 or reach(g, x) < 34.0):
			continue
		# У самой воды стены мешают разворачиваться большим судам у ближних причалов: лучше отступить от кромки.
		var brink := 0
		for a in 16:
			var o := Vector2(cos(a * TAU / 16.0), sin(a * TAU / 16.0)) * 11.0
			brink += int(_ground(g, x + o.x, c[2] + o.y) < -TOP - 0.3)
		var cost: float = (hi - lo) * 1.6 + absf(c[1] - 8.6) * 0.5 + (c[2] - 5.4) * 0.45 + (6.0 if c[0] != side else 0.0) + (9.0 if c[1] < 0.0 else 0.0) + brink * 1.8
		if spot.is_empty() or cost < float(spot.cost):
			spot = {"cost": cost, "x": x, "z": c[2], "lo": lo, "hi": hi, "s": c[0]}
	if not spot.is_empty():
		var at := Vector3(spot.x, 0, spot.z)
		var fy := maxf(float(spot.hi) + 1.5, 4.2)
		far.append_array(_move(fort(float(spot.lo) - 0.8, fy, _ground(g, at.x, at.z + 7.5), spot.s, ["b9502f", "2f5f8f", "3f7a4a"][tone % 3]), Transform3D(Basis.IDENTITY, at)))
		v.fort = G.arr(g * (at + Vector3(0, fy, 0)))
	# Коса из глыб и маяк на конце.
	var tip := Vector3.INF
	var room := reach(g, fx)
	for i in clampi(int((room - 26.0) / 2.1), 0, int(q.get("spit", 9))):  # длину косы уже примерили, см. Mouth.spit
		var c := Vector3(fx + side * (3.0 - i * 0.9 + sin(i * 0.5) * 2.0), 0, fz - 9.0 - i * 2.1)
		var y := _ground(g, c.x, c.z)
		if y < -9.0:
			break
		tip = c
		for j in 2:
			var o := c + Vector3((j * 2 - 1) * 1.1 + sin(i * 2.3 + j) * 0.4, 0, cos(i * 1.7 + j * 2.0) * 0.5)
			var b := minf(_ground(g, o.x, o.z), -TOP) - 0.7
			var top := -TOP + 0.55 + 0.35 * sin(i * 3.1 + j * 1.9)
			far.append(_p("block", Vector3(o.x, (b + top) * 0.5, o.z), Vector3(2.1 + 0.4 * sin(i + j), top - b, 2.0 + 0.3 * cos(i * 2.0 + j)), i * 0.9 + j * 0.5))
	if tip == Vector3.INF or absf(tip.z - (fz - 9.0)) < 4.0:
		# Косе негде вытянуться: маяк стоит прямо на берегу за фортом.
		var x := fx + side * 14.0
		var z := -20.0
		# Коса убрана ради прохода - тогда и маяк отступает от кромки: угол его основания запер бы тот же проход.
		var back := 6.5 if int(q.get("spit", 9)) == 0 else 0.0
		while z < 18.0 and (_deep(g, x, z) > 0.7 or back > 0.0 and _deep(g, x, z - back) > 0.3):
			z += 1.0
		tip = Vector3(x, 0, z + 2.0) if z < 18.0 else Vector3.INF
	if tip != Vector3.INF:
		var b := minf(_ground(g, tip.x, tip.z), -TOP) - 0.7
		far.append(_p("ashlar", Vector3(tip.x, (b - 0.9) * 0.5, tip.z), Vector3(6.6, -0.9 - b, 6.6), 0.4))
		far.append_array(_move(beacon(), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(tip.x, -0.3, tip.z))))
	_move(out, f)
	out.append_array(_move(far, g))
	var stones := far.filter(func(o: Array) -> bool: return o[0] in ["block", "ashlar"])
	# Где что: для судов, шлюпок и грузчиков.
	var w3 := func(x: float, y: float, z: float) -> Array: return G.arr(f * Vector3(x, y, z))
	var sea := -TOP + 0.1
	var berths := []
	for s: float in [-1.0, 1.0]:
		var d := _deep(f, px + s * 5.0, -long * 0.55)
		if d > 0.9:
			berths.append({"at": w3.call(px + s * (1.7 + 2.6), sea, -long * 0.5), "yaw": f.basis.get_euler().y, "deep": d, "l": long - 3.0, "pier": 0})
	var d2 := _deep(f, px, -long - 8.5)
	if d2 > 1.4 and reach(f, px) > long + 22.0:
		berths.append({"at": w3.call(px, sea, -long - 5.0 - 3.6), "yaw": f.basis.get_euler().y + PI * 0.5, "deep": d2, "l": 24.0, "pier": 0})
	# Остальные участки: причалы, рыбацкие мостки, склады и палатки.
	var into := {"piers": [{"root": w3.call(px, -0.2, 0.0), "tip": w3.call(px, -0.2, -long - 2.0), "wide": 3.4}], "berths": berths, "slips": [], "stores": [w3.call(wx, 0.05, 0.6)]}
	var was: Dictionary = {"f": f, "len": l}
	for i in wings.size():
		var w: Dictionary = wings[i]
		var a := (was.f as Transform3D) * Vector3(side * float(was.len) * 0.5, 0, 0)
		var b := (w.f as Transform3D) * Vector3(-side * float(w.len) * 0.5, 0, 0)
		out.append_array(_joint(a, b, (was.f as Transform3D).basis.z, (w.f as Transform3D).basis.z, side))
		out.append_array(_wing(w.f, w.len, side, i, i == wings.size() - 1, tone, into))
		was = w
	var roads := []
	for low: float in [6.4, 4.2]:  # сперва места для больших кораблей
		for z: float in [70.0, 85.0, 105.0, 130.0, 160.0, 190.0]:
			for x: float in [0.0, -0.7, 0.7, -1.6, 1.6]:
				if _deep(f, x * l, -z) > low and roads.size() < (2 if low > 5.0 else 3) and not roads.any(func(o: Array) -> bool: return G.vec(o).distance_to(f * Vector3(x * l, sea, -z)) < 60.0):
					roads.append(w3.call(x * l, sea, -z))
	v.port = {"xf": G.xf_arr(f), "len": l, "y": f.origin.y - TOP, "top": f.origin.y, "root": w3.call(px, -0.2, 0.0), "tip": w3.call(px, -0.2, -long - 2.0), "wide": 3.4, "berths": berths, "piers": into.piers, "slips": into.slips, "stores": into.stores, "wings": wings.map(func(o: Dictionary) -> Array: return [G.xf_arr(o.f), o.len]), "roads": roads, "boats": [w3.call(bx, sea, -3.6), f.basis.get_euler().y + PI * 0.5], "store": w3.call(wx, 0.05, 0.6), "crane": w3.call(px - side * 3.9, -0.2, -long - 2.5), "side": side, "moles": mole(stones, f.origin.y - TOP)}
	return out
