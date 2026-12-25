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


## Цоколь по осям нижних венцов: камни стоят прямо под стенами. was - запасной размер, если стен в чертеже нет.
static func foot(list: Array, was: Vector2) -> Vector2:
	var half := Vector2.ZERO
	for q: Array in list:
		var t: Transform3D = q[1]
		var l: Vector3 = q[2]
		if not S.has(q[0]) or t.origin.y > 0.6 or l.x < 0.4 or absf(t.basis.x.y) > 0.1:
			continue
		if absf(t.basis.x.x) > 0.7:
			half.y = maxf(half.y, absf(t.origin.z))
		else:
			half.x = maxf(half.x, absf(t.origin.x))
	return half * 2.0 + Vector2(0.48, 0.48) if half.x > 0.8 and half.y > 0.8 else was


static func _move(list: Array, t: Transform3D) -> Array:
	for q: Array in list:
		q[1] = t * (q[1] as Transform3D)
	return list


static func _fit(item: String, x: float, y: float, z: float, w: float, h: float, yaw: float) -> Array:
	var a := w * 0.5
	var b := h * 0.5
	return [item, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z)), Vector3(w, h, 0.09), {"poly": [[-a, -b], [a, -b], [a, b], [-a, b]], "open": false}]


## С какой стороны проёма улица (по местной z) - туда смотрят подоконник и ставни.
static func _out(q: Array, side: int) -> Array:
	q[3].out = side
	return q


## Раскрасить ставни дома: у каждого двора свой цвет.
static func shutters(list: Array, no: int) -> Array:
	for q: Array in list:
		if q[0] == "window" and (q[3] as Dictionary).has("out"):
			q[3].shut = no
	# Каменным стенам - где улица: вблизи камни кладки лепятся только с этой стороны.
	var mid := Vector3.ZERO
	var n := 0
	for q: Array in list:
		if q[0] == "ashlar" and (q[2] as Vector3).z < 0.75:
			mid += (q[1] as Transform3D).origin
			n += 1
	for q: Array in list:
		if n > 7 and q[0] == "ashlar" and (q[2] as Vector3).z < 0.75 and (q[2] as Vector3).y > 0.24 and not (q[3] as Dictionary).has("pipe"):
			var t: Transform3D = q[1]
			q[3].out = 1 if t.basis.z.dot(t.origin - mid / n) > 0.0 else -1
	return list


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
	out.append(_out(_fit("door", -0.05, 1.02, -d * 0.5, 0.98, 2.02, 0.0), -1))
	if w > 4.2:
		out.append(_out(_fit(g, 1.35, 1.375, -d * 0.5, 0.80, 0.75, 0.0), -1))
	out.append(_out(_fit(g, w * 0.5, 1.375, 0, 0.88, 0.75, PI * 0.5), 1))
	if rich > 0:
		out.append(_out(_fit(g, -w * 0.5, 1.375, 0, 0.88, 0.75, PI * 0.5), -1))
	if half > 0.0:
		for e: Array in out:
			if (e[3] as Dictionary).has("poly"):
				e[3].thick = 0.5
	var top := h + (0.12 if half > 0.0 else 0.0)
	var ridge := []
	if roof == "none":
		pass  # сверху встанет следующий этаж
	elif roof == "flat":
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
		if roof != "tiles":
			ridge = _p("log", Vector3(0, top + rise + 0.27, 0), Vector3(d + 1.14, 0.25, 0.25), PI * 0.5)  # конёк - толстое бревно поверх дранки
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
		if not ridge.is_empty():
			out.append(ridge)
	out.append_array(interior(w, d, rich, float(q[1])))
	if rich > 0:
		# У сруба над крыльцом жестяной фонарь на крюке, у каменного дома - кованый на стене.
		if float(q[2]) <= 0.0:
			out.append(Lamps.seat("lamp_tin", "hook", Vector3(-0.95, 2.12, -d * 0.5 - float(q[1]) * 0.5), Vector3.FORWARD, 0.0, {"on": true}))
		else:
			out.append(_p("lantern_wall", Vector3(-0.95, 1.95, -d * 0.5 - float(q[1]) * 0.5 - 0.12), Vector3(0.14, 0.4, 0.26), 0.0, 0.0, {"on": true}))
	return out


## Брус стоймя, держится гвоздями.
static func _post(x: float, y0: float, y1: float, z: float, th := 0.16) -> Array:
	return ["beam", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, (y0 + y1) * 0.5, z)), Vector3(y1 - y0, th, th), {"nail": true}]


## Перила от a до b: точки - где стоят столбики, поручень идёт над ними, по лестнице - с её наклоном.
## at - места столбиков долями пути (пусто - расставить самим), ends: 1 - крайний столб в начале, 2 - в конце.
static func rail(a: Vector3, b: Vector3, ends := 3, at: Array = []) -> Array:
	var out := []
	var d := b - a
	var x := d.normalized()
	var side := x.cross(Vector3.UP).normalized()
	const HIGH := 0.95
	for e in 2:
		if ends & (e + 1):
			var p := a if e == 0 else b
			out.append(_post(p.x, p.y - (0.06 if d.y < 0.1 else 0.45), p.y + HIGH + 0.11, p.z, 0.13))  # у лестницы столб доходит до нижних ступеней
	var n := maxi(1, roundi(Vector2(d.x, d.z).length() / 0.46))
	for k: float in at if not at.is_empty() else range(1, n).map(func(i: int) -> float: return float(i) / n):
		out.append(["stick", Transform3D(Basis(Vector3.BACK, PI * 0.5), a + d * k + Vector3(0, HIGH * 0.5 - 0.03, 0)), Vector3(HIGH + 0.04, 0.075, 0.075), {"nail": true}])
	out.append(["stick", Transform3D(Basis(x, side.cross(x), side), (a + b) * 0.5 + Vector3(0, HIGH, 0)), Vector3(d.length() + 0.10, 0.10, 0.10), {"nail": true}])
	return out


## Лестница: косоуры, ступени со скруглённым краем и перила по обе стороны. foot - середина нижнего края, top - верхнего.
## stubs - где у перил нужны крайние столбы: по одному набору на каждую сторону, см. rail. deep - сколько ступеней уходит ниже foot:
## дом стоит на цоколе, и до земли от его пола бывает полметра.
static func stairs(foot: Vector3, top: Vector3, wide: float, stubs: Array = [3, 3], deep := 0) -> Array:
	var out := []
	var d := top - foot
	var flat := Vector3(d.x, 0, d.z)
	var x := flat.normalized()
	var z := x.cross(Vector3.UP).normalized()
	var turn := atan2(-z.z, z.x)
	var n := maxi(2, roundi(d.y / 0.27))
	var rise := d.y / n
	var run := flat.length() / n
	var along := d.normalized()
	var low := foot - d * (float(deep) / n)
	for s: float in [-1.0, 1.0]:
		out.append(["beam", Transform3D(Basis(along, z.cross(along), z), (low + top) * 0.5 + z * s * (wide * 0.5 - 0.13) - Vector3(0, 0.12, 0)), Vector3(low.distance_to(top), 0.20, 0.09), {"nail": true}])
	for i in range(-deep, n):
		out.append(_p("plank", foot + x * run * (i + 0.5) + Vector3(0, rise * (i + 1.0) - 0.025, 0), Vector3(wide, 0.07, run + 0.07), turn, 0.0, {"nail": true}))
	var at := range(1, n - 1, 2).map(func(i: int) -> float: return (i + 0.5) / n)
	var up := Vector3(0, rise * 0.5 + 0.01, 0)
	for e in 2:
		var o := z * (e * 2.0 - 1.0) * (wide * 0.5 - 0.06)
		out.append_array(rail(foot + o + up, top + o + up, stubs[e], at))
	return out


## Дом в несколько этажей: на каждом своя семья, вход с галереи вдоль фасада, туда ведёт лестница перед ней.
## Следующая лестница стоит ровно над предыдущей, поэтому головой в неё никто не упирается.
static func tall(mat: String, roof: String, w: float, d: float, h: float, floors: int, rich: int) -> Array:
	var out := []
	var step := storey(mat, h)
	var N := {"nail": true}
	const WIDE := 1.22
	var z0 := -d * 0.5 - 0.30  # от стены начинается галерея
	var z1 := z0 - 1.16  # её край
	var mid := z1 - 0.04 - WIDE * 0.5  # середина лестницы
	var far := z1 - 0.12 - WIDE  # столбы с улицы, вне ступеней
	var top := w * 0.5 - 0.95
	var foot := top - step * 0.98
	var right := top + 0.80  # перила за площадкой и по торцу галереи
	var left := -w * 0.5 - 0.02
	for f in floors:
		var last := f == floors - 1
		out.append_array(_move(house(mat, roof if last else "none", w, d, h, rich), Transform3D(Basis.IDENTITY, Vector3(0, f * step, 0))))
		if last:
			break
		var y := (f + 1) * step
		var base := f * step
		var low := base + 0.03 if f > 0 else -0.5
		for x: float in [-w * 0.5 + 0.30, 0.0 if w > 5.0 else w * 0.25, w * 0.5 - 0.02]:
			out.append(_post(x, low, y - 0.20, z1 + 0.10))
		var row: Array = S[mat]
		var girth := 0.20
		var joists := 5
		if float(row[2]) <= 0.0:
			# Между срубами места больше - балки толще, и средней, на которую всё ложится, нет.
			girth = 0.26
			joists = 6
			# У сруба верхняя стена стоит на нижней, а не на балках: между балками - коротыши, на боковых стенах - ещё полбревна.
			var rows := maxi(1, roundi((step - h) / float(row[0])))
			var high := (step - h) / rows
			for z: float in [-d * 0.5, d * 0.5]:
				for i in joists - 1:
					for r in rows:
						out.append(_p(mat, Vector3(-w * 0.5 + 0.30 + (w - 0.6) * (i + 0.5) / (joists - 1), base + h + high * (r + 0.5), z), Vector3((w - 0.6) / (joists - 1) - girth, high, row[1])))
			var half := float(row[0]) * 0.5
			var flank := half + roundi((h - half) / float(row[0])) * float(row[0])
			for e: float in [-1.0, 1.0]:
				out.append(_p(mat, Vector3(e * w * 0.5, base + (flank + step) * 0.5, 0), Vector3(d + 0.44, step - flank, row[1]), PI * 0.5))
		# Перекрытие: балки поперёк дома, концами держат галерею.
		for i in joists:
			out.append(_p("beam", Vector3(-w * 0.5 + 0.30 + (w - 0.6) * i / (joists - 1), y - girth * 0.5, -0.62), Vector3(d + 1.75, girth, girth), PI * 0.5, 0.0, N.duplicate()))
		out.append(_p("beam", Vector3(0, y - 0.10, z1 + 0.10), Vector3(w + 0.1, 0.20, 0.16), 0.0, 0.0, N.duplicate()))
		for i in 3:
			out.append(_p("plank", Vector3(0, y + 0.03, z0 - 0.19 - i * 0.39), Vector3(w + 0.2, 0.06, 0.38), 0.0, 0.0, N.duplicate()))
		out.append(_p("plank", Vector3(0, y + 0.03, z0 + 0.09), Vector3(w + 0.2, 0.06, 0.17), 0.0, 0.0, N.duplicate()))  # щель у порога
		# Лестница вдоль галереи приходит на свою площадку. Вторая начинается с такой же, на высоте этажа.
		var decks := [[top + 0.06, top + 0.74, y, base - 0.18 if f > 0 else -0.5]]
		if f > 0:
			decks.append([foot - 0.88, foot - 0.32, base, -0.5])  # ближе к ступеням нельзя: идущий по нижней лестнице заденет балку головой
			for i in 3:
				out.append(_p("plank", Vector3(foot - 0.49, base + 0.03, z1 - 0.24 - i * 0.405), Vector3(1.04, 0.06, 0.395), 0.0, 0.0, N.duplicate()))
			out.append_array(rail(Vector3(foot - 0.95, base + 0.06, z1 + 0.06), Vector3(foot - 0.95, base + 0.06, mid - WIDE * 0.5 + 0.06), 2))
			out.append_array(rail(Vector3(foot - 0.95, base + 0.06, mid - WIDE * 0.5 + 0.06), Vector3(foot, base + 0.06, mid - WIDE * 0.5 + 0.06), 0))
		for q: Array in decks:
			for i in 2:
				out.append(_post(q[i], q[3], float(q[2]) - 0.18, far))
				out.append(_p("beam", Vector3(q[i], float(q[2]) - 0.10, (z1 + 0.10 + far) * 0.5), Vector3(z1 + 0.26 - far, 0.18, 0.14), PI * 0.5, 0.0, N.duplicate()))
		for i in 3:
			out.append(_p("plank", Vector3(top + 0.145 + i * 0.29, y + 0.03, mid), Vector3(WIDE + 0.02, 0.06, 0.285), PI * 0.5, 0.0, N.duplicate()))
		out.append_array(stairs(Vector3(foot, base, mid), Vector3(top, y, mid), WIDE, [1, 1], 2 if f == 0 else 0))
		# Перила: проём оставлен там, где с площадки шагают на галерею, а этажом выше - ещё и там, где с неё сходят на лестницу.
		var edge := y + 0.06
		out.append_array(rail(Vector3(top, edge, mid - WIDE * 0.5 + 0.06), Vector3(right, edge, mid - WIDE * 0.5 + 0.06)))
		out.append_array(rail(Vector3(right, edge, mid - WIDE * 0.5 + 0.06), Vector3(right, edge, z0 + 0.06), 2))
		out.append_array(rail(Vector3(left, edge, z1 + 0.06), Vector3(left, edge, z0 + 0.06)))
		if f < floors - 2:
			out.append_array(rail(Vector3(left, edge, z1 + 0.06), Vector3(foot - 0.95, edge, z1 + 0.06), 2))
			out.append_array(rail(Vector3(foot - 0.04, edge, z1 + 0.06), Vector3(top - 0.05, edge, z1 + 0.06)))
		else:
			out.append_array(rail(Vector3(left, edge, z1 + 0.06), Vector3(top - 0.05, edge, z1 + 0.06), 2))
	return out


## От пола до пола.
static func storey(mat: String, h: float) -> float:
	return h + (0.12 if float((S.get(mat, S.log) as Array)[2]) <= 0.0 else 0.0) + 0.20  # чум и юрта в один этаж


## Барак: комнаты в ряд, у каждой семьи своя дверь.
static func barrack(mat: String, roof: String, rooms: int) -> Array:
	var out := []
	var w := 3.9
	for i in rooms:
		out.append_array(_move(house(mat, roof, w, 4.2, 2.52 if mat == "block" else 2.4, 0), Transform3D(Basis.IDENTITY, Vector3((i - (rooms - 1) * 0.5) * (w + 0.78), 0, 0))))
	return out


## Сарай: сруб без окон, внутри бочки, ящики и дрова.
static func barn(mat: String, roof: String) -> Array:
	var out := house(mat, roof, 4.0, 3.6, 2.4, 0).filter(func(q: Array) -> bool: return not q[0] in ["bed", "table", "chair", "candle", "candlestick", "sconce", "rug", "shelf", "chest", "shutter", "window"])
	for i in 3:
		out.append(_p("barrel", Vector3(1.35 - i * 0.75, 0.51, 1.25), Vector3(0.66, 0.9, 0.66), i * 0.8))
	out.append(_p("chest", Vector3(1.3, 0.39, 0.1), Vector3(0.92, 0.66, 0.54), PI * 0.5))
	return out


const TALLER: Dictionary = {"log": 2.72, "block": 2.88, "adobe": 2.8, "brick": 2.88, "bamboo": 2.61}


## Стены и крыша без жилой обстановки.
static func _shell(mat: String, roof: String, w: float, d: float, h: float, rich: int) -> Array:
	return house(mat, roof, w, d, h, rich).filter(func(q: Array) -> bool: return not q[0] in ["bed", "bedroll", "table", "chair", "candle", "candlestick", "sconce", "rug", "shelf", "chest", "barrel"])


## Вывеска над дверью: доска, на ней рисунок из дощечек [x, y, ширина, высота, краска].
static func _sign(z: float, back: String, art: Array) -> Array:
	var t := Basis(Vector3.RIGHT, PI * 0.5)
	var out := [["plank", Transform3D(t, Vector3(-0.05, 2.42, z)), Vector3(1.6, 0.05, 0.48), {"paint": back}]]
	for q: Array in art:
		out.append(["plank", Transform3D(t, Vector3(-0.05 + float(q[0]), 2.42 + float(q[1]), z - 0.045)), Vector3(q[2], 0.04, q[3]), {"paint": q[4]}])
	return out


## Столы в таверне: середина стола, лавки по обе стороны вдоль x.
const TABLES: Array[Vector3] = [Vector3(-2.3, 0.06, -1.35), Vector3(2.3, 0.06, -1.35), Vector3(-2.3, 0.06, 1.45)]


## Таверна: зал со столами, стойка у дальней стены, за ней бочки, у входа лавка и вывеска с кружкой.
static func pub(mat: String, roof: String) -> Array:
	var h: float = TALLER.get(mat, 2.72)
	var out := _shell(mat, roof, 7.6, 5.8, h, 1)
	out.append_array(_sign(-3.14, "6e3b2a", [[-0.03, -0.03, 0.24, 0.28, "e0a83c"], [-0.03, 0.13, 0.28, 0.08, "f6efdc"], [0.14, -0.03, 0.06, 0.16, "e0a83c"]]))
	for c in TABLES:
		out.append(_p("table", c + Vector3(0, 0.38, 0), Vector3(1.3, 0.76, 0.8)))
		out.append(Lamps.seat("candlestick" if c.x < 0.0 else "lamp_dish", "stand", c + Vector3(0.05, 0.76, 0.02), Vector3.FORWARD, 0.0, {"on": true}))
		for s: float in [-1.0, 1.0]:
			out.append(_p("bench", c + Vector3(0, 0.23, s * 0.74), Vector3(1.4, 0.46, 0.34)))
	# Стойка: каркас из бруса и досок, поверх него - пухлая облицовка и всё, что на ней стоит (Build.clad, "bar").
	for x: float in [0.75, 2.0, 3.25]:
		out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x, 0.56, 1.1)), Vector3(1.0, 0.12, 0.12), {}])
	for i in 2:
		out.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(2.0, 0.31 + i * 0.49, 1.01)), Vector3(2.7, 0.05, 0.5), {}])
	out.append(_p("plank", Vector3(2.0, 1.09, 1.08), Vector3(2.86, 0.07, 0.56), 0.0, 0.0, {"bar": 0}))
	out.append(_p("candle", Vector3(3.27, 1.165 + 0.065, 1.16), Vector3(0.08, 0.13, 0.08), 0.0, 0.0, {"on": true}))
	for i in 4:
		out.append(_p("barrel", Vector3(3.1 - i * 0.72, 0.51, 2.32), Vector3(0.66, 0.9, 0.66), i * 0.8))
	for x: float in [2.74, 2.02]:
		out.append(_p("barrel", Vector3(x, 1.41, 2.32), Vector3(0.66, 0.9, 0.66), x))
	# За стойкой на стене полка с бутылками и кружками.
	out.append(_p("plank", Vector3(2.35, 2.11, 2.58), Vector3(2.0, 0.05, 0.27), 0.0, 0.0, {"bar": 1, "nail": true}))
	out.append(_p("lantern_wall", Vector3(0.4, 1.95, 2.9 - 0.29), Vector3(0.14, 0.4, 0.26), 0.0, 0.0, {"on": true}))
	# По стенам между окнами - парные свечи.
	var face := 3.8 - float((S.get(mat, S.log) as Array)[1]) * 0.5
	for q: Array in [[-face, -1.35], [-face, 1.45], [face, -1.35]]:
		out.append(Lamps.seat("sconce", "wall", Vector3(q[0], 1.72, q[1]), Vector3(-signf(q[0]), 0, 0), 0.0, {"on": true}))
	# Люстра-колесо на цепи под матицей.
	out.append(_p("beam", Vector3(-0.35, h - 0.12, 0), Vector3(5.6, 0.2, 0.2), PI * 0.5))
	out.append(Lamps.seat("chandelier_wheel", "hang", Vector3(-0.35, h - 0.22, -0.3), Vector3.FORWARD, 0.06, {"on": true}))
	out.append(_p("bench", Vector3(-2.4, 0.23, -3.42), Vector3(1.4, 0.46, 0.34)))
	out.append(_p("barrel", Vector3(2.5, 0.45, -3.42), Vector3(0.66, 0.9, 0.66), 0.4))
	return out


## Вытрезвитель: четыре лежанки на соломе, бочка с водой, стол сторожа.
static func sober(mat: String, roof: String) -> Array:
	var out := _shell(mat, roof, 5.2, 4.2, 2.52 if mat == "block" else 2.4, 0)
	out.append_array(_sign(-2.34, "3f6f8f", [[0.0, -0.05, 0.22, 0.20, "eaf2f4"], [0.0, 0.08, 0.12, 0.10, "eaf2f4"]]))
	for i in 4:
		var c := bunk(i)
		out.append(_p("thatch", c + Vector3(0, 0.05, 0), Vector3(0.86, 0.1, 1.9)))
		out.append(_p("bedroll", c + Vector3(0, 0.17, 0), Vector3(0.8, 0.14, 1.8)))
	out.append(_p("barrel", Vector3(-1.95, 0.51, -1.45), Vector3(0.66, 0.9, 0.66), 0.5))
	out.append(_p("table", Vector3(1.75, 0.44, -1.3), Vector3(1.0, 0.76, 0.7)))
	out.append(Lamps.seat("lamp_dish", "stand", Vector3(1.9, 0.82, -1.3), Vector3.FORWARD, 0.0, {"on": true}))
	return out


static func bunk(i: int) -> Vector3:
	return Vector3((i - 1.5) * 1.12, 0.06, 0.95)


const DECK := 0.81  # верх помоста


## Место казней: помост с плахой, ступени спереди, вокруг столбики с верёвкой.
static func block() -> Array:
	var out := []
	var post := func(x: float, z: float, top: float) -> void:
		out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x, (top - 0.5) * 0.5, z)), Vector3(top + 0.5, 0.14, 0.14), {}])
	for x: float in [-1.55, 0.0, 1.55]:
		for z: float in [-1.2, 1.2]:
			post.call(x, z, 0.61)
	for z: float in [-1.2, 0.0, 1.2]:
		out.append(_p("beam", Vector3(0, 0.68, z), Vector3(3.5, 0.14, 0.14)))
	for i in 7:
		out.append(_p("plank", Vector3(-1.5 + i * 0.5, 0.78, 0), Vector3(2.8, 0.06, 0.49), PI * 0.5))
	out.append(_p("block", Vector3(0, 0.0, -1.62), Vector3(1.2, 1.06, 0.36)))
	out.append(_p("block", Vector3(0, -0.12, -1.99), Vector3(1.2, 0.80, 0.36)))
	out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(0.35, DECK + 0.24, 0.0)), Vector3(0.48, 0.5, 0.5), {}])
	var ring: Array[Vector2] = [Vector2(-0.95, -2.9), Vector2(-2.7, -2.9), Vector2(-2.7, -0.4), Vector2(-2.7, 2.1), Vector2(0, 2.1), Vector2(2.7, 2.1), Vector2(2.7, -0.4), Vector2(2.7, -2.9), Vector2(0.95, -2.9)]
	for i in ring.size():
		post.call(ring[i].x, ring[i].y, 1.0)
		if i > 0:
			var a := Vector3(ring[i - 1].x, 0.84, ring[i - 1].y)
			var b := Vector3(ring[i].x, 0.84, ring[i].y)
			out.append(_p("beam", (a + b) * 0.5, Vector3(a.distance_to(b), 0.045, 0.045), atan2(-(b - a).z, (b - a).x), 0.0, {"paint": "c9ab74"}))
	return out


## Погреб: яма с бревенчатым накатом, скат к входу и бочки внизу. Копает его Folk.
static func cellar() -> Array:
	var out := []
	for i in 7:
		out.append(_p("log", Vector3(-1.2 + i * 0.40, 0.14, 0.35), Vector3(3.1, 0.26, 0.26), PI * 0.5))
	for i in 3:
		out.append(_p("thatch", Vector3(0, 0.33, -0.75 + i * 1.05), Vector3(3.0, 0.12, 1.1)))
	for x: float in [-0.9, 0.0, 0.9]:
		out.append(_p("barrel", Vector3(x, -1.32, 1.0), Vector3(0.66, 0.9, 0.66), x))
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
	out.append(Lamps.seat("candlestick" if rich > 0 else "candle", "stand", Vector3(x - 0.78, f + 0.76, -0.50), Vector3.FORWARD, 0.0, {"on": true}))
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
		out.append(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.23), Vector3(x, 2.16, 0)), Vector3(2.2, 0.05, 1.9), {"paint": ["c94f3a", "e0a93c", "4f8f8a"][i], "awn": [0, 2, 1][i]}])
		out.append(_p("plank", Vector3(x, 0.85, -0.45), Vector3(1.75, 0.08, 0.7), 0.0, 0.0, {"wares": 3 + i}))
		for a: float in [-0.7, 0.7]:
			out.append(_p("plank", Vector3(x + a, 0.36, -0.45), Vector3(0.6, 0.9, 0.08), PI * 0.5))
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
	# Лестница к двери: нижняя ступень уходит в землю - участок бывает и покатый.
	out.append_array(stairs(Vector3(-0.05, -0.32, -d * 0.5 - 2.10), Vector3(-0.05, base + 0.16, -d * 0.5 - 0.20), 1.06))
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
		out.append(["sailcloth", Transform3D(b, Vector3(cos(a), 0, -sin(a)) * -0.90 + Vector3(0, 1.22, 0)), Vector3(2.7, 0.05, 1.32), {"gore": true}])
	out.append(_p("bedroll", Vector3(0.78, 0.07, -0.02), Vector3(0.76, 0.14, 1.76)))  # ещё двое ложатся рядом, см. Person._bunk
	return out


static func well() -> Array:
	var out := []
	for r in 3:
		for i in 8:
			var a := (i + (r % 2) * 0.5) * TAU / 8.0
			out.append(_p("block", Vector3(cos(a) * 0.95, 0.13 + r * 0.27, sin(a) * 0.95), Vector3(0.74, 0.27, 0.28), -a + PI * 0.5, 0.0, {"ring": true}))
	for s: float in [-1.0, 1.0]:
		out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(s * 1.18, 1.0, 0)), Vector3(2.2, 0.14, 0.14), {}])
	out.append(_p("beam", Vector3(0, 2.05, 0), Vector3(2.7, 0.13, 0.13)))
	for s: float in [-1.0, 1.0]:
		out.append([ "shingle", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3(0, 0, 1), s * 0.55), Vector3(0, 1.96, s * 0.42)), Vector3(1.1, 0.08, 2.7), {}])
	out.append(_p("wellhead", Vector3(0, 1.42, 0), Vector3(2.2, 0.26, 0.26)))
	out.append(Lamps.seat("lamp_deck", "hook", Vector3(-1.18, 1.62, -0.07), Vector3.FORWARD, 0.0, {"on": true, "watch": true}))
	return out


static func pen(w: float, d: float) -> Array:
	var out := []
	for i in 4:
		var L := w if i % 2 == 0 else d
		var o := Vector3(0, 0, -d * 0.5).rotated(Vector3.UP, i * PI * 0.5) if i % 2 == 0 else Vector3(0, 0, -w * 0.5).rotated(Vector3.UP, i * PI * 0.5)
		var n := 3
		for k in n + 1:
			var q := o + Vector3(L * (float(k) / n - 0.5), 0, 0).rotated(Vector3.UP, i * PI * 0.5)
			out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), q + Vector3(0, 0.45, 0)), Vector3(1.6, 0.20, 0.20), {}])
		for y: float in [0.45, 0.95]:
			for k in n:  # от столба к столбу: у каждой жерди свой изгиб
				out.append(_p("stick", o + Vector3(0, y + 0.03 * ((k + i) % 2) - 0.015, 0) + Vector3(L * ((k + 0.5) / n - 0.5), 0, 0).rotated(Vector3.UP, i * PI * 0.5), Vector3(L / n + 0.24, 0.14, 0.14), i * PI * 0.5 + (PI if k % 2 else 0.0)))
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
	for i in 5:
		out.append(_p("plank", Vector3(0, 3.76, -1.0 + i * 0.5), Vector3(2.5, 0.08, 0.485)))
	# Перила между угловыми брёвнами, со стороны лестницы - лаз посередине.
	for s: float in [-1.0, 1.0]:
		out.append_array(rail(Vector3(s, 3.80, -1.0), Vector3(s, 3.80, 1.0), 0))
		out.append_array(rail(Vector3(s, 3.80, -1.0), Vector3(s * 0.36, 3.80, -1.0), 2))
	out.append_array(rail(Vector3(-1.0, 3.80, 1.0), Vector3(1.0, 3.80, 1.0), 0))
	out.append_array(_move([_p("thatch", Vector3(0, 5.4, 0), Vector3(3.0, 0.14, 3.0))], Transform3D.IDENTITY))
	for i in 4:
		out.append(_p("ladder", Vector3(0, 0.5 + i, -1.22), Vector3(0.56, 1.0, 0.08)))
	out.append(Lamps.seat("lamp_deck", "hang", Vector3(0, 5.33, 0), Vector3.FORWARD, 0.35, {"on": true, "watch": true}))
	return out


static func pier(n: int) -> Array:
	var out := []
	for i in n:
		out.append(_p("plank", Vector3(0, 0.55, -i * 1.0 - 0.5), Vector3(1.7, 0.07, 0.96)))
		if i % 2 == 0:
			for s: float in [-1.0, 1.0]:
				out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(s * 0.7, -1.4, -i * 1.0 - 0.5)), Vector3(3.8, 0.2, 0.2), {}])
	return out


## Набережная с причалами вдоль берега: x - вдоль воды, -z - к воде. edge - где по каждому пролёту начинается вода.
## На настиле бочки, тюки брёвен и кран: столб с укосиной.
static func port(edge: Array, side: float, mat := "plank") -> Array:
	var out := []
	var y := 0.55
	for i in edge.size():
		var x := side * (2.9 + i * 3.0)
		var z: float = edge[i]
		if mat == "block":
			# Каменный бык поперёк мостков под стыком плит: держит обе, даже если они легли уступом.
			for k in (2 if i == edge.size() - 1 else 1):
				var next: float = edge[i - 1] if k == 0 and i > 0 else z
				var hi := maxf(z, next) + 0.6
				var lo := minf(z, next) - 2.3
				out.append(_p("block", Vector3(x + side * (k * 2 - 1) * 1.42, -1.42, (hi + lo) * 0.5), Vector3(0.8, 3.5, hi - lo)))
		for k in (0 if mat == "block" else 2):
			var px := x + (k * 2 - 1) * 1.42
			for pz: float in [0.35, -2.55]:
				out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(px, -1.42, z + pz)), Vector3(3.8, 0.22, 0.22), {}])
		if mat == "log":
			for k in 14:
				out.append(["log", Transform3D(Basis.IDENTITY, Vector3(x, y - 0.07, z + 0.53 - k * 0.22)), Vector3(3.0, 0.215, 0.215), {}])
		elif mat == "block":
			for k in 3:
				out.append(_p("block", Vector3(x, y - 0.11, z + 0.15 - k * 1.0), Vector3(2.99, 0.3, 0.99)))
		else:
			for k in 3:
				out.append(_p("plank", Vector3(x, y, z + 0.15 - k * 1.0), Vector3(3.0, 0.08, 0.98)))
		if i % 3 == 1:
			for q: Array in pier(11):
				q[1] = Transform3D(Basis.IDENTITY, Vector3(x, 0, z - 2.75)) * (q[1] as Transform3D)
				out.append(q)
		elif i % 3 == 2:
			out.append(_p("barrel", Vector3(x - 0.8, y + 0.49, z), Vector3(0.66, 0.9, 0.66)))
			out.append(_p("barrel", Vector3(x, y + 0.49, z + 0.05), Vector3(0.66, 0.9, 0.66), 0.7))
		if i == edge.size() / 2:
			# Кран: столб, подкос и стрела над водой.
			var c := Vector3(x + side * 1.42, 0, z - 2.55)
			if mat == "block":  # под столбом своя свая: камень такого рычага не держит
				out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), c + Vector3(0, -1.42, 0)), Vector3(3.8, 0.24, 0.24), {}])
			out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), c + Vector3(0, 2.6, 0)), Vector3(4.2, 0.26, 0.26), {}])
			out.append(["beam", Transform3D(Basis(Vector3.UP, PI * 0.5), c + Vector3(0, 4.78, -1.5)), Vector3(4.6, 0.2, 0.2), {}])
			out.append(["beam", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3(0, 0, 1), 0.86), c + Vector3(0, 3.85, -0.95)), Vector3(2.5, 0.14, 0.14), {}])
	return out


## Каменный склад у порта.
static func store() -> Array:
	var out := house("block", "tiles", 6.0, 4.4, 2.52, 0).filter(func(q: Array) -> bool: return not q[0] in ["bed", "table", "chair", "candle", "candlestick", "sconce", "rug", "shelf", "chest"])
	for i in 6:
		out.append(_p("barrel", Vector3(2.3 - (i % 5) * 0.8, 0.51, 1.55 if i < 5 else 0.7), Vector3(0.66, 0.9, 0.66), i * 0.8))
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


## Судно для деревни: гребная лодка или парусник.
static func vessel(kind: String, L: float, w: float) -> Array:
	var out := boat(L, w, kind == "sailboat")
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
