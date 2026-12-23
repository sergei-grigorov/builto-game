class_name Blueprint
## Чертежи домов и лодок из тех же деталей, что и у игрока. Каждый - список [предмет, место, размер, данные].
## Начало - середина пола, фасад смотрит в -z.

const S: Dictionary = {
	"log": [0.30, 0.32, 0.0], "adobe": [0.40, 0.36, 1.1], "block": [0.36, 0.34, 0.9], "brick": [0.24, 0.24, 0.62], "bamboo": [0.13, 0.145, 0.0], "log_birch": [0.26, 0.28, 0.0]}


static func _p(item: String, pos: Vector3, size: Vector3, yaw := 0.0, tilt := 0.0, data: Dictionary = {}) -> Array:
	return [item, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), tilt), pos), size, data]


## Стена вдоль x длиной w: ряды с проёмами [x0, x1, y0, y1]. Возвращает детали в плоскости z = 0.
static func _wall(mat: String, w: float, h: float, holes: Array, y0: float) -> Array:
	var out := []
	var q: Array = S[mat]
	var rh: float = q[0]
	var th: float = q[1]
	var unit: float = q[2]
	var n := int(round((h - y0) / rh))
	for r in n:
		var y := y0 + (r + 0.5) * rh
		var spans := [[-w * 0.5, w * 0.5]]
		var lintel := []
		if unit > 0.0:
			# Над проёмом в кладке - деревянная перемычка: камень на изгиб не держит.
			for o: Array in holes:
				if y - rh < o[3] and y >= o[3] and o[1] < w * 0.5:
					lintel.append(o)
		for o: Array in lintel:
			var nx := []
			for s: Array in spans:
				if o[0] - 0.3 - s[0] > 0.12:
					nx.append([s[0], o[0] - 0.3])
				if s[1] - o[1] - 0.3 > 0.12:
					nx.append([o[1] + 0.3, s[1]])
			spans = nx
			out.append(_p("beam", Vector3((o[0] + o[1]) * 0.5, y, 0), Vector3(o[1] - o[0] + 0.59, rh - 0.005, th)))
		for o: Array in holes:
			if y > o[2] and y < o[3]:
				var nx := []
				for s: Array in spans:
					if o[1] <= s[0] or o[0] >= s[1]:
						nx.append(s)
						continue
					if o[0] - s[0] > 0.12:
						nx.append([s[0], o[0]])
					if s[1] - o[1] > 0.12:
						nx.append([o[1], s[1]])
				spans = nx
		for s: Array in spans:
			var L: float = s[1] - s[0]
			if unit <= 0.0:
				out.append(_p(mat, Vector3((s[0] + s[1]) * 0.5, y, 0), Vector3(L, th, th)))
				continue
			# Кладка вперевязку.
			var x: float = s[0]
			var first := unit * (0.5 if r % 2 else 1.0)
			while x < s[1] - 0.02:
				var l := minf(first, s[1] - x)
				if s[1] - x - l < 0.16:
					l = s[1] - x
				out.append(_p(mat, Vector3(x + l * 0.5, y, 0), Vector3(l - 0.01, rh - 0.005, th)))
				x += l
				first = unit
	return out


static func _move(list: Array, t: Transform3D) -> Array:
	for q: Array in list:
		q[1] = t * (q[1] as Transform3D)
	return list


static func _fit(item: String, x: float, y: float, z: float, w: float, h: float, yaw: float) -> Array:
	var a := w * 0.5
	var b := h * 0.5
	return [item, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z)), Vector3(w, h, 0.09), {"poly": [[-a, -b], [a, -b], [a, b], [-a, b]], "open": false}]


## Дом: материал стен, кровля, размеры.
static func house(mat: String, roof: String, w: float, d: float, h: float, rich: int) -> Array:
	var out := []
	var q: Array = S[mat]
	var rh: float = q[0]
	var half: float = rh * 0.5 if float(q[2]) <= 0.0 else 0.0  # венцы сруба смещены на полбревна
	var door := [-0.55, 0.45, 0.0, 2.05]
	var win := [0.95, 1.75, 1.0, 1.75] if w > 4.2 else [9.0, 9.1, 0.0, 0.1]
	var ov := 0.22 if float(q[2]) <= 0.0 else float(q[1]) * 0.5
	var boards := roundi((d - 0.2) / 0.5)
	for i in boards:
		var bw := (d - 0.2) / boards
		out.append(_p("plank", Vector3(0, 0.03, -d * 0.5 + 0.1 + (i + 0.5) * bw), Vector3(w - 0.2, 0.06, bw - 0.006)))
	out.append_array(_move(_wall(mat, w + ov * 2.0, h, [door, win], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, 0, -d * 0.5))))
	out.append_array(_move(_wall(mat, w + ov * 2.0, h, [], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, 0, d * 0.5))))
	var side := d + ov * 2.0 if float(q[2]) <= 0.0 else d - float(q[1])
	for s: float in [-1.0, 1.0]:
		out.append_array(_move(_wall(mat, side, h, [[-0.45, 0.45, 1.0, 1.75]] if s > 0.0 or rich > 0 else [], half), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * w * 0.5, 0, 0))))
	if half > 0.0:
		for s: float in [-1.0, 1.0]:
			out.append(_p(mat, Vector3(s * w * 0.5, half * 0.5, 0), Vector3(side, half, float(q[1])), PI * 0.5))
	# Стекло в окнах у тех, кто живёт у леса и в горах; на юге хватает ставен.
	var g := "window" if rich > 0 or mat in ["log", "block", "brick"] else "shutter"
	out.append(_fit("door", -0.05, 1.02, -d * 0.5, 0.98, 2.02, 0.0))
	if w > 4.2:
		out.append(_fit(g, 1.35, 1.375, -d * 0.5, 0.80, 0.75, 0.0))
	out.append(_fit(g, w * 0.5, 1.375, 0, 0.88, 0.75, PI * 0.5))
	if rich > 0:
		out.append(_fit(g, -w * 0.5, 1.375, 0, 0.88, 0.75, PI * 0.5))
	var top := h + (0.12 if half > 0.0 else 0.0)
	if roof == "flat":
		for i in 7:
			out.append(_p("log", Vector3(0, top + 0.12, -d * 0.5 + d * (i + 0.5) / 7.0), Vector3(w + 0.9, 0.24, 0.24)))
		for i in 3:
			out.append(_p("adobe", Vector3(0, top + 0.28, -d / 3.0 + d / 3.0 * i), Vector3(w + 0.3, 0.08, d / 3.0 + 0.05)))
	else:
		var rise := w * 0.42
		# Фронтоны.
		for z: float in [-d * 0.5, d * 0.5]:
			var y := h
			while y < top + rise - 0.25:
				var l := (w + 0.1) * (1.0 - maxf(0.0, y - top + 0.15) / rise)
				if l > 0.35:
					out.append(_p(mat if mat != "bamboo" else "log_birch", Vector3(0, y + 0.15, z), Vector3(l, 0.30, 0.26)))
				y += 0.30
		out.append(_p("beam", Vector3(0, top + rise - 0.06, 0), Vector3(d + 0.9, 0.18, 0.18), PI * 0.5))
		for s: float in [-1.0, 1.0]:
			out.append(_p("beam", Vector3(s * w * 0.27, top + rise * 0.46 - 0.06, 0), Vector3(d + 0.9, 0.16, 0.16), PI * 0.5))
		var ang := atan2(rise, w * 0.5)
		var len := sqrt(rise * rise + w * w * 0.25) + 0.55
		var n := 3
		for s: float in [-1.0, 1.0]:
			for i in 2:
				for j in n:
					var u := (i + 0.5) / 2.0 * len
					var px := s * u * cos(ang)
					var py := top + rise + 0.13 - u * sin(ang)
					out.append(_p(roof, Vector3(px, py, -(d + 0.9) * 0.5 + (d + 0.9) * (j + 0.5) / n), Vector3(len / 2.0 + 0.06, 0.13, (d + 0.9) / n + 0.02), 0.0, -s * ang))
	out.append_array(interior(w, d, rich, float(q[1])))
	if rich > 0:
		out.append(_p("lantern_wall", Vector3(-0.95, 1.95, -d * 0.5 - float(q[1]) * 0.5 - 0.12), Vector3(0.14, 0.4, 0.26), 0.0, 0.0, {"on": true}))
	return out


## Обстановка избы: кровать у дальней стены, стол под окном со свечой, полка с посудой, бочка с припасами, половик.
## Печь ставится отдельно (Folk): это огонь, а не деталь постройки. Пол - на высоте 0,06.
## th - толщина стены: полки висят на ней, а не в воздухе.
static func interior(w: float, d: float, rich: int, th := 0.32) -> Array:
	var out := []
	var f := 0.06
	var x := w * 0.5
	var z := d * 0.5
	out.append(_p("bed", Vector3(-x + 0.74, f + 0.26, z - 1.24), Vector3(0.98, 0.52, 2.0)))
	out.append(_p("chest", Vector3(-x + 0.52, f + 0.33, z - 2.80), Vector3(0.92, 0.66, 0.54), -PI * 0.5))
	out.append(_p("barrel", Vector3(-x + 0.58, f + 0.45, -z + 0.56), Vector3(0.66, 0.9, 0.66), 0.4))
	out.append(_p("shelf", Vector3(0.12, 1.45, z - th * 0.5 - 0.15), Vector3(1.2, 0.8, 0.28), PI))
	out.append(_p("table", Vector3(x - 0.72, f + 0.38, -0.62), Vector3(1.3, 0.76, 0.8), PI * 0.5))
	out.append(_p("candle", Vector3(x - 0.78, f + 0.76 + 0.065, -0.50), Vector3(0.08, 0.13, 0.08), 0.0, 0.0, {"on": true}))
	out.append(_p("chair", Vector3(x - 1.42, f + 0.45, -0.62), Vector3(0.44, 0.9, 0.46), PI * 0.5))
	out.append(_p("rug", Vector3(-0.15, f + 0.015, 0.15), Vector3(1.62, 0.03, 1.0)))
	if rich > 0:
		out.append(_p("barrel", Vector3(-x + 0.58, f + 0.45, -z + 1.30), Vector3(0.66, 0.9, 0.66), 1.1))
		out.append(_p("bedroll", Vector3(-x + 1.82, f + 0.07, z - 1.15), Vector3(0.8, 0.14, 1.8)))
		out.append(_p("shelf", Vector3(x - th * 0.5 - 0.15, 1.45, 0.72), Vector3(1.2, 0.8, 0.28), PI * 1.5))
	return out


## Место печи в избе: дальний правый угол, топкой в комнату.
static func stove_at(w: float, d: float) -> Vector3:
	return Vector3(w * 0.5 - 0.72, 0.06, d * 0.5 - 0.72)


## Пристройка сзади дома: сарай с односкатной крышей. w - ширина дома, d - глубина.
static func annex(mat: String, w: float, d: float) -> Array:
	var out := []
	var q: Array = S[mat]
	var ww := w - 0.7
	var deep := 2.1
	var h := 1.8 if float(q[2]) <= 0.0 else 1.84
	var z0 := d * 0.5 + 0.18
	out.append_array(_move(_wall(mat, ww, h, [[-0.5, 0.45, 0.0, 1.7]], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, 0, z0 + deep))))
	for s: float in [-1.0, 1.0]:
		out.append_array(_move(_wall(mat, deep - 0.1, h, [], 0.0), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * (ww * 0.5 - 0.2), 0, z0 + deep * 0.5))))
	out.append(_p("beam", Vector3(0, h + 0.08, z0 + deep), Vector3(ww + 0.3, 0.16, 0.16)))
	out.append(_p("beam", Vector3(0, h + 0.52, z0 + 0.12), Vector3(ww + 0.3, 0.16, 0.16)))
	var ang := atan2(0.44, deep - 0.12)
	var n := 3
	for i in n:
		out.append(["plank", Transform3D(Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3(0, 0, 1), -ang), Vector3((i - 1) * (ww + 0.2) / n, h + 0.41, z0 + deep * 0.5 + 0.06)), Vector3(deep + 0.6, 0.07, (ww + 0.2) / n), {}])
	out.append(_p("barrel", Vector3(-ww * 0.5 + 0.7, 0.45, z0 + 0.6), Vector3(0.66, 0.9, 0.66), 0.7))
	out.append(_p("chest", Vector3(ww * 0.5 - 0.8, 0.33, z0 + 0.6), Vector3(0.92, 0.66, 0.54)))
	return out


## Рынок: три прилавка под полотняными навесами.
static func market() -> Array:
	var out := []
	for i in 3:
		var x := (i - 1) * 2.5
		for a: float in [-0.95, 0.95]:
			for z: float in [-0.75, 0.75]:
				var h := 2.3 if z > 0.0 else 1.95
				out.append(["stick", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x + a, h * 0.5 - 0.15, z)), Vector3(h + 0.3, 0.10, 0.10), {}])
		out.append(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.23), Vector3(x, 2.16, 0)), Vector3(2.2, 0.05, 1.9), {"paint": ["b5463a", "e8dcc0", "3f6f8f"][i]}])
		out.append(_p("table", Vector3(x, 0.38, -0.35), Vector3(1.3, 0.76, 0.8)))
		out.append(_p("barrel" if i != 1 else "chest", Vector3(x + 0.5, 0.45 if i != 1 else 0.33, 0.55), Vector3(0.66, 0.9, 0.66) if i != 1 else Vector3(0.92, 0.66, 0.54)))
	return out


## Хижина на сваях.
static func stilt(w: float, d: float) -> Array:
	var out := []
	var base := 1.3
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			out.append([ "log_birch", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x * w * 0.5, base * 0.5 - 0.6, z * d * 0.5)), Vector3(base + 1.2, 0.18, 0.18), {}])
	for z: float in [-1.0, 0.0, 1.0]:
		out.append(_p("log_birch", Vector3(0, base - 0.03, z * d * 0.5), Vector3(w + 0.4, 0.34, 0.30)))
	for x: float in [-1.0, 1.0]:
		out.append(_p("log_birch", Vector3(x * w * 0.5, base + 0.05, 0), Vector3(d + 0.4, 0.18, 0.18), PI * 0.5))
	var h := house("bamboo", "thatch", w, d, 2.21, 0)
	_move(h, Transform3D(Basis.IDENTITY, Vector3(0, base + 0.14, 0)))
	out.append_array(h)
	out.append(_p("plank", Vector3(-0.05, base * 0.5 + 0.05, -d * 0.5 - 0.95), Vector3(2.1, 0.08, 0.7), PI * 0.5, 0.72))
	return out


static func tent() -> Array:
	var out := []
	for i in 6:
		var a := i * TAU / 6.0
		var b := Basis(Vector3.UP, a) * Basis(Vector3(0, 0, 1), 1.02)
		out.append(["stick", Transform3D(b, Vector3(cos(a), 0, -sin(a)) * -0.86 + Vector3(0, 1.36, 0)), Vector3(3.4, 0.09, 0.09), {}])
	for i in 6:
		if i == 1:
			continue
		var a := (i + 0.5) * TAU / 6.0
		var b := Basis(Vector3.UP, a) * Basis(Vector3(0, 0, 1), 1.02)
		out.append(["sailcloth", Transform3D(b, Vector3(cos(a), 0, -sin(a)) * -0.90 + Vector3(0, 1.22, 0)), Vector3(2.7, 0.05, 1.32), {}])
	out.append(_p("bedroll", Vector3(0.5, 0.07, 0.2), Vector3(0.8, 0.14, 1.8)))
	return out


static func well() -> Array:
	var out := []
	for r in 3:
		for i in 8:
			var a := (i + (r % 2) * 0.5) * TAU / 8.0
			out.append(_p("block", Vector3(cos(a) * 0.95, 0.13 + r * 0.27, sin(a) * 0.95), Vector3(0.74, 0.27, 0.28), -a + PI * 0.5))
	for s: float in [-1.0, 1.0]:
		out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(s * 1.18, 1.0, 0)), Vector3(2.2, 0.14, 0.14), {}])
	out.append(_p("beam", Vector3(0, 2.05, 0), Vector3(2.7, 0.13, 0.13)))
	for s: float in [-1.0, 1.0]:
		out.append([ "shingle", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3(0, 0, 1), s * 0.55), Vector3(0, 1.96, s * 0.42)), Vector3(1.1, 0.08, 2.7), {}])
	out.append(_p("wellhead", Vector3(0, 1.42, 0), Vector3(2.2, 0.26, 0.26)))
	return out


static func pen(w: float, d: float) -> Array:
	var out := []
	for i in 4:
		var L := w if i % 2 == 0 else d
		var o := Vector3(0, 0, -d * 0.5).rotated(Vector3.UP, i * PI * 0.5) if i % 2 == 0 else Vector3(0, 0, -w * 0.5).rotated(Vector3.UP, i * PI * 0.5)
		var n := 3
		for k in n + 1:
			var q := o + Vector3(L * (float(k) / n - 0.5), 0, 0).rotated(Vector3.UP, i * PI * 0.5)
			out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), q + Vector3(0, 0.45, 0)), Vector3(1.6, 0.13, 0.13), {}])
		for y: float in [0.5, 0.95]:
			out.append(_p("stick", o + Vector3(0, y, 0), Vector3(L, 0.09, 0.09), i * PI * 0.5))
	out.append(_p("trough", Vector3(0, 0.19, 0.6), Vector3(1.32, 0.38, 0.46), 0.0, 0.0, {"full": true}))
	return out


static func shed(kind: String) -> Array:
	var out := []
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.2, 1.2]:
			var h := 2.5 if z < 0.0 else 2.0
			out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x, h * 0.5 - 0.2, z)), Vector3(h + 0.4, 0.16, 0.16), {}])
	for z: float in [-1.2, 1.2]:
		out.append(_p("beam", Vector3(0, 2.57 if z < 0.0 else 2.07, z), Vector3(3.6, 0.14, 0.14)))
	for i in 3:
		out.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3(0, 0, 1), 0.205), Vector3(-1.2 + i * 1.2, 2.42, 0)), Vector3(3.2, 0.08, 1.22), {}])
	if kind == "smith":
		out.append(_p("anvil", Vector3(0.7, 0.38, -0.3), Vector3(0.6, 0.76, 0.42)))
		out.append(_p("workbench", Vector3(-0.7, 0.43, 0.75), Vector3(1.4, 0.86, 0.7), PI))
	else:
		out.append(_p("loom", Vector3(-0.7, 0.75, 0.6), Vector3(1.2, 1.5, 0.6), PI))
		out.append(_p("quern", Vector3(0.8, 0.3, 0.3), Vector3(0.84, 0.6, 0.84)))
	out.append(_p("barrel", Vector3(1.15, 0.45, 0.85), Vector3(0.66, 0.9, 0.66)))
	return out


static func tower() -> Array:
	var out := []
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x, 2.4, z)), Vector3(5.6, 0.26, 0.26), {}])
	for y: float in [1.6, 3.5]:
		for z: float in [-1.0, 1.0]:
			out.append(_p("beam", Vector3(0, y, z), Vector3(2.4, 0.15, 0.15)))
			out.append(_p("beam", Vector3(z, y + 0.15, 0), Vector3(2.4, 0.15, 0.15), PI * 0.5))
	out.append(_p("plank", Vector3(0, 3.76, 0), Vector3(2.5, 0.08, 2.5)))
	out.append_array(_move([_p("thatch", Vector3(0, 5.4, 0), Vector3(3.0, 0.14, 3.0))], Transform3D.IDENTITY))
	for i in 4:
		out.append(_p("ladder", Vector3(0, 0.5 + i, -1.22), Vector3(0.56, 1.0, 0.08)))
	out.append(_p("lantern_post", Vector3(0.7, 4.85, 0.7), Vector3(0.14, 2.1, 0.14), 0.0, 0.0, {"on": true}))
	return out


static func pier(n: int) -> Array:
	var out := []
	for i in n:
		out.append(_p("plank", Vector3(0, 0.55, -i * 1.0 - 0.5), Vector3(1.7, 0.07, 0.96)))
		if i % 2 == 0:
			for s: float in [-1.0, 1.0]:
				out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(s * 0.7, -1.4, -i * 1.0 - 0.5)), Vector3(3.8, 0.2, 0.2), {}])
	return out


## Лодка: дощатый корпус, нос в -z. Годится и для проверки плавучести.
static func boat(L: float, w: float, sail: bool) -> Array:
	var out := []
	var h := 0.62
	out.append(_p("plank", Vector3(0, 0, 0), Vector3(L - 0.9, 0.06, w), PI * 0.5))
	for s: float in [-1.0, 1.0]:
		for r in 2:
			out.append(_p("plank", Vector3(s * w * 0.5, 0.17 + r * 0.30, 0.0), Vector3(L - 0.8, 0.30, 0.06), PI * 0.5))
	out.append(_p("plank", Vector3(0, h * 0.5, L * 0.5 - 0.45), Vector3(w, h, 0.06)))
	# Нос клином.
	var a := atan2(w * 0.5, 0.75)
	for s: float in [-1.0, 1.0]:
		var len := sqrt(0.75 * 0.75 + w * w * 0.25) + 0.05
		out.append(_p("plank", Vector3(s * w * 0.25, h * 0.5, -L * 0.5 + 0.10), Vector3(len, h, 0.06), PI * 0.5 + s * a))
	out.append(_p("plank", Vector3(0, 0.0, -L * 0.5 + 0.25), Vector3(w * 0.5, 0.06, 0.5)))
	out.append(_p("plank", Vector3(0, 0.36, 0.35), Vector3(w, 0.05, 0.3)))
	out.append(_p("beam", Vector3(0, 0.07, 0), Vector3(L - 1.0, 0.08, 0.12), PI * 0.5))
	out.append(_p("helm", Vector3(0, 0.73, L * 0.5 - 0.85), Vector3(0.5, 1.4, 0.3)))
	if sail:
		_rigging(out, L, w, h)
	return out


## Судно для деревни: гребная лодка, парусник или пароход с винтом.
static func vessel(kind: String, L: float, w: float) -> Array:
	var out := boat(L, w, kind == "sailboat")
	if kind == "steamer":
		var need: Dictionary = Items.get_def("frame_steam").needs
		out.append(_p("frame_steam", Vector3(0, 0.50, 0.25), Vector3(1.3, 0.8, 0.6), 0.0, 0.0, {"got": need.duplicate(), "fuel": 300.0}))
		out.append(_p("propeller", Vector3(0, 0.02, L * 0.5 - 0.26), Vector3(0.8, 0.2, 0.2)))
	return out


## Мачта из бревна, рея с прямым парусом и канаты: фал к мачте, брасы к штурвалу, ванты к бортам.
static func _rigging(out: Array, L: float, w: float, h: float) -> void:
	var z := -L * 0.12
	var top := 4.7
	var mast := ["log_clean", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(0, 0.06 + top * 0.5, z)), Vector3(top, 0.17, 0.17), {}]
	var yard := ["yard", Transform3D(Basis.IDENTITY, Vector3(0, 1.25, z - 0.15)), Vector3(w * 1.55, 0.11, 0.11), {}]
	mast[3].rid = Rig.fresh()
	yard[3] = {"rid": Rig.fresh(), "mast": mast[3].rid, "up": 0.0, "turn": 0.0, "rise": 3.26, "sail": {"h": snappedf(minf(w * 1.6, 2.9), 0.01), "n": 5}}
	out.append(mast)
	out.append(yard)
	var side: Array = [out[2], out[4]]  # верхние доски бортов: левый, правый
	var line := func(p: Array, a: Vector3, q: Array, b: Vector3) -> void:
		for k: Array in [p, q]:
			if not k[3].has("rid"):
				k[3].rid = Rig.fresh()
		var ea: Vector3 = (p[1] as Transform3D).affine_inverse() * a
		var eb: Vector3 = (q[1] as Transform3D).affine_inverse() * b
		out.append(["line", Transform3D(Basis.IDENTITY, (a + b) * 0.5), Vector3(a.distance_to(b), 0.04, 0.04), {"a": [p[3].rid, ea.x, ea.y, ea.z], "b": [q[3].rid, eb.x, eb.y, eb.z], "ropes": 1}])
	line.call(yard, yard[1].origin, mast, Vector3(0, 0.75, z + 0.09))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		line.call(yard, yard[1] * Vector3(s * w * 0.75, 0, 0), side[i], Vector3(s * w * 0.5, h, L * 0.5 - 0.75))
		line.call(mast, Vector3(s * 0.05, top - 0.25, z), side[i], Vector3(s * w * 0.5, h, z + 0.55))
