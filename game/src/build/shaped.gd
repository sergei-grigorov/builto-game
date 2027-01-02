class_name Shaped
## Детали судна, у которых форма своя: киль со штевнями, шпангоут, гнутая доска. Их сетка и столкновения считаются
## по размерам. Оси общие: x - вдоль киля к носу, y - вверх, z - к борту.
## data.form: keel, rib, skin (доска обшивки), deck (доска палубы), inner (обшивка изнутри), trim (накладная доска),
## port (пушечный люк), bulk (переборка), net (ванты с выбленками), hang (верёвка или трап за борт), rudder (руль),
## ballast (камни у киля), bag (мешок с песком в пробоине).

const THICK := 0.055
const RIB := Vector2(0.17, 0.20)  # вдоль киля и вглубь борта
const LOW := 1.7  # борт ниже - лодка: слань у неё вровень с флорами
const KEEL := Vector2(0.30, 0.24)  # высота и ширина
const CUTS := 24
const STONE := 0.09  # половина высоты камня балласта
const SAPWOOD := Color("d9a062")
const BOARD := Color("dfa562")
const INSIDE := Color("99643c")  # борт изнутри: дерево как у брёвен, краска ложится только снаружи
const CEIL := Color("6b4429")  # палуба снизу, она же потолок: темнее борта
const DARK := Color(0.541, 0.380, 0.248)
const BARK := Color(0.557, 0.364, 0.214)
# Цвета корабля-образца (soft/ship_kit.gd).
const OAK := Color("a9693a")
const HONEY := Color("c98a4b")
const CREAM := Color("f1e3c6")
const GOLD := Color("d99a35")
const TEAL := Color("4f8f8a")
const RED := Color("c94f3a")
const IRON := Color("4a4f58")
const RAIL := Color("9a6038")
const PLANK := Color("dfb274")  # палубная доска
const FRAME := Color("8f5932")  # шпангоуты

static var _curves: Dictionary = {}
static var _rings: Dictionary = {}
static var _lock := Mutex.new()  # чертежи судов считают и рабочие потоки


static func of(data: Dictionary) -> bool:
	return data.has("form")


# --- обводы


## Обвод шпангоута: CUTS + 1 точка (к борту, вверх) через равные куски дуги, доли поясов общие для всех станций.
## m - число у судов старых миров (1 - клин, 3 - почти короб) или список [подъём днища, крутизна скулы, завал борта внутрь,
## поджатость у киля, высота самого широкого места долей борта, завал надстройки]. Середина - подкова: почти плоское днище,
## крутая скула, борт чуть внутрь. Нос - круглый и полный. Корма внизу поджата к старнпосту, а выше раскрыта в транец.
static func curve(w: float, h: float, m: Variant) -> PackedVector2Array:
	var key: Variant = Vector3(w, h, m) if not m is Array else [w, h, m]
	_lock.lock()
	var had: Variant = _curves.get(key)
	_lock.unlock()
	if had != null:
		return had
	var fine := PackedVector2Array()
	var len := PackedFloat32Array([0.0])
	if m is Array:
		var hb := h * float(m[4])
		for i in 81:
			var a := i / 80.0 * PI * 0.5
			var u := pow(sin(a), 2.0 / float(m[1]))
			var t := 1.0 - pow(maxf(cos(a), 0.0), 2.0 / float(m[1]))
			# У самого киля обвод скруглён: правая и левая ветви переходят одна в другую без угла.
			var y := t + float(m[0]) * 1.22 * u * u / (u + 0.22) * (1.0 - t)
			fine.append(Vector2(w * u * (1.0 - float(m[3]) * pow(1.0 - smoothstep(-0.12, 1.0, y), 1.25)), hb * y))
		for i in range(1, 25):
			var q := i / 24.0
			fine.append(Vector2(w * (1.0 - float(m[2]) * pow(q, 1.7)), lerpf(hb, h, q)))
	else:
		for i in 97:
			var a := i / 96.0 * PI * 0.5
			fine.append(Vector2(w * pow(sin(a), 2.0 / m), h * (1.0 - pow(maxf(cos(a), 0.0), 2.0 / m))))
	for i in range(1, fine.size()):
		len.append(len[-1] + fine[i].distance_to(fine[i - 1]))
	var out := PackedVector2Array()
	var j := 0
	for i in CUTS + 1:
		var want := len[-1] * i / CUTS
		while j < fine.size() - 2 and len[j + 1] < want:
			j += 1
		out.append(fine[j].lerp(fine[j + 1], clampf((want - len[j]) / maxf(len[j + 1] - len[j], 1e-6), 0.0, 1.0)))
	_lock.lock()
	if _curves.size() > 400:
		_curves.clear()
	_curves[key] = out
	_lock.unlock()
	return out


## Насколько нос уходит вперёд на этой высоте. Форштевень гнутый: у киля круто идёт вперёд, выше встаёт почти отвесно.
## Корма у нового киля откинута назад: старнпост чуть-чуть, а выше него - подзор и ярусы, нависающие над рулём.
static func fore(st: Dictionary, y: float) -> float:
	if st.has("lean"):
		var l: Array = st.lean
		var d := maxf(0.0, y - float(l[1]))
		return -(float(l[0]) * maxf(y, 0.0) + float(l[2]) * d + float(l[3]) * (1.0 - exp(-d * 1.5)))
	var k := float(st.get("rake", 0.0))
	if not st.has("curl"):
		return k * y
	var h := float(st.curl)
	return k * (h * 0.80 * (1.0 - pow(1.0 - clampf(y / h, 0.0, 1.0), 2.6)) + 0.10 * y)


## Полуширина выше обвода: надстройка многоярусного судна сужается кверху, сильнее всего на корме.
static func above(st: Dictionary, y: float) -> float:
	var w := float(st.w)
	if not st.m is Array:
		return w
	var top := w * (1.0 - float(st.m[2]))
	return maxf(top * 0.45, top * (1.0 - float(st.m[5]) * maxf(0.0, y - float(st.h)) / maxf(float(st.h), 0.4)))


## На сколько киль выступает вниз из-под обшивки. У старых судов не выступал.
static func deep(data: Dictionary, len: float) -> float:
	return snappedf(0.12 + len * 0.013, 0.01) if int(data.get("v", 1)) >= 2 else 0.0


static func arc(w: float, h: float, m: Variant) -> float:
	var c := curve(w, h, m)
	var s := 0.0
	for i in CUTS:
		s += c[i].distance_to(c[i + 1])
	return s


## Точка обвода на поясе v (0 - у киля, n - верх обвода, выше - прямой борт). st - станция: {x, w, h, m, rake}.
static func spot(st: Dictionary, v: float, n: int) -> Vector3:
	if not st.has("memo"):
		return _spot(st, v, n)
	# На большом корабле одну и ту же точку пояса спрашивают сотни раз: помним её вместе со станцией.
	var had: Variant = st.memo.get(v)
	if had == null:
		had = _spot(st, v, n)
		st.memo[v] = had
	return had


static func _spot(st: Dictionary, v: float, n: int) -> Vector3:
	var p: Vector2
	if v <= n:
		var c := curve(st.w, st.h, st.m)
		var u := clampf(v / n, 0.0, 1.0)
		if st.has("run"):
			# Пояса большого корабля от ватерлинии вверх идут ровно вдоль палуб, а ниже сужаются к корме и носу.
			var r: Array = st.run
			if u >= float(r[0]):
				var o: PackedVector2Array = r[2]
				var g := u * CUTS
				var k := mini(int(g), CUTS - 1)
				p.y = lerpf(o[k].y, o[k + 1].y, g - k)
				p.x = breadth(st, p.y)
				return Vector3(float(st.x) + fore(st, p.y), p.y + KEEL.x * 0.5, p.x)
			u *= float(r[1]) / float(r[0])
		var f := u * CUTS
		var i := mini(int(f), CUTS - 1)
		p = c[i].lerp(c[i + 1], f - i)
	else:
		p.y = float(st.h) + (v - n) * Yard.BELT
		p.x = above(st, p.y)
	return Vector3(float(st.x) + fore(st, p.y), p.y + KEEL.x * 0.5, p.x)


## Какая доля обвода лежит ниже высоты y.
static func share(c: PackedVector2Array, y: float) -> float:
	for i in CUTS:
		if c[i + 1].y >= y:
			return (i + clampf((y - c[i].y) / maxf(c[i + 1].y - c[i].y, 1e-5), 0.0, 1.0)) / CUTS
	return 1.0


## Полуширина на высоте y над килем.
static func breadth(st: Dictionary, y: float) -> float:
	var c := curve(st.w, st.h, st.m)
	for i in CUTS:
		if c[i + 1].y >= y:
			return lerpf(c[i].x, c[i + 1].x, clampf((y - c[i].y) / maxf(c[i + 1].y - c[i].y, 1e-5), 0.0, 1.0))
	return above(st, y)


## До какой высоты над этим местом (z от киля) борт ещё снаружи: выше он уже завалился внутрь.
static func lid(st: Dictionary, z: float, top: float) -> float:
	var y := top
	while y > 0.3 and breadth(st, y) < z:
		y -= 0.1
	return y


# --- сетка


## Каким рисунком дерева волокна лягут вдоль этого направления.
static func along(d: Vector3) -> float:
	var a := d.abs()
	return 12.0 if a.x >= a.y and a.x >= a.z else 18.0 if a.y >= a.z else 19.0


class Soup:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var safe := []  # [от, до]: эти вершины краска детали не трогает
	var far := false  # простая сетка для взгляда издали
	var mid := false  # средняя: те же доски и балясины, но без боковин, и граней вдвое меньше
	var ink: bool = G.opt.get("ink", false)  # нормали для контура нужны, только когда он включён
	var marks := []  # [название части, с какой вершины]: каждую доску можно красить отдельно

	func clear() -> void:
		v.clear()
		n.clear()
		c.clear()
		uv.clear()
		uv2.clear()
		marks.clear()

	func mark(k: String) -> void:
		marks.append([k, v.size()])

	## Части детали: {k, a, b, box}. Одинаковые названия идут как одна часть.
	func parts() -> Array:
		var out := {}
		for i in marks.size():
			var a: int = marks[i][1]
			var b: int = marks[i + 1][1] if i + 1 < marks.size() else v.size()
			if b <= a:
				continue
			var box := AABB(v[a], Vector3.ZERO)
			for j in range(a, b):
				box = box.expand(v[j])
			var q: Dictionary = out.get_or_add(marks[i][0], {"k": marks[i][0], "boxes": []})
			q.boxes.append(box)
		return out.values()

	## Нормали отогнуты к краям грани, и плоская доска на свету выглядит пухлой - без единой лишней грани.
	## puff - насколько: 0 плоско, 0.5 подушка, 3 почти трубка; x - вдоль чего тянется брус (туда не гнём).
	func tri(a: Vector3, b: Vector3, d: Vector3, nn: Vector3, col: Color, kind: float, mid: Vector3, puff := 0.0, x := Vector3.ZERO) -> void:
		if (b - a).cross(d - a).dot(nn) > 0.0:
			var t := b
			b = d
			d = t
		for p: Vector3 in [a, b, d]:
			v.append(p)
			if puff > 0.0:
				var r := p - mid
				n.append((nn + (r - x * r.dot(x)).normalized() * puff).normalized())
			else:
				n.append(nn)
			c.append(col)
			uv.append(Vector2(kind, 0.0))
			if ink:
				uv2.append(Flora.octa(((p - mid).normalized() + nn * 0.35).normalized()))

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3, col: Color, kind: float, mid: Vector3, puff := 0.55) -> void:
		var nn := (d - a).cross(e - b)
		if nn.length_squared() < 1e-12:
			return
		nn = nn.normalized()
		if nn.dot(out) < 0.0:
			nn = -nn
		if kind == 12.0 or kind == 18.0 or kind == 19.0:
			kind = Shaped.along(b - a)  # волокна идут вдоль доски, куда бы она ни гнулась
		var x := (b - a).normalized()
		tri(a, b, d, nn, col, kind, mid, puff, x)
		tri(a, d, e, nn, col, kind, mid, puff, x)

	## Торец доски: p - по её профилю от кромки до кромки, face - куда смотрит её лицо, x - к первой кромке, out - куда торец.
	func cap(p: Array, face: Vector3, x: Vector3, out: Vector3, col: Color) -> void:
		var turn: bool = ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).dot(out) > 0.0
		var mid: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25
		var kind := Shaped.along(out)
		for i: int in [0, 2, 1, 0, 3, 2] if turn else [0, 1, 2, 0, 2, 3]:
			var k: int = [0, 1, 3, 4][i]
			var nn := (face + x * LEAN[k]).normalized()
			v.append(p[i])
			n.append(nn)
			c.append(Color(col.r, col.g, col.b, SHADE[k] * 0.86))
			uv.append(Vector2(kind, 0.0))
			if ink:
				uv2.append(Flora.octa((((p[i] as Vector3) - mid).normalized() + out.normalized() * 0.35).normalized()))

	## Полоса со своими нормалями и тенью у каждого края: a-b один край, e-d другой. na, nd - нормали краёв в начале и в конце.
	func band(p: Array, nn: Array, dark: Array, col: Color, kind: float, mid: Vector3) -> void:
		if kind == 12.0 or kind == 18.0 or kind == 19.0:
			kind = Shaped.along((p[1] as Vector3) - (p[0] as Vector3))
		var o: Vector3 = p[0]
		var face: Vector3 = ((p[1] as Vector3) - o).cross((p[2] as Vector3) - o)
		var order := [0, 1, 2, 0, 2, 3] if face.dot(nn[0]) <= 0.0 else [0, 2, 1, 0, 3, 2]
		for i: int in order:
			v.append(p[i])
			n.append(nn[i])
			c.append(Color(col.r, col.g, col.b, dark[i]))
			uv.append(Vector2(kind, 0.0))
			if ink:
				uv2.append(Flora.octa((((p[i] as Vector3) - mid).normalized() + (nn[i] as Vector3) * 0.35).normalized()))


## Сечение колбаски: точки и нормали по кругу. box 1 - круг, 0.45 - брусок с мягкими рёбрами.
static func _ring(n: int, box: float) -> Array:
	var key := Vector2(n, box)
	_lock.lock()
	var had: Variant = _rings.get(key)
	_lock.unlock()
	if had != null:
		return had
	var at := PackedVector2Array()
	var nn := PackedVector2Array()
	for i in n + 1:
		var a := TAU * ((i % n) + 0.5) / n
		var c := cos(a)
		var d := sin(a)
		at.append(Vector2(signf(c) * pow(absf(c), box), signf(d) * pow(absf(d), box)))
		nn.append(Vector2(signf(c) * pow(absf(c), 2.0 - box), signf(d) * pow(absf(d), 2.0 - box)).normalized())
	_lock.lock()
	_rings[key] = [at, nn]
	_lock.unlock()
	return [at, nn]


const BEND_MID := 0.012  # насколько упрощённый изгиб может отойти от настоящего, м: с девяти метров не разглядеть
const BEND_FAR := 0.035


## Номера точек, по которым изгиб и толщина ещё верны с точностью eps.
static func _bends(path: PackedVector3Array, side: Array, up: Array, eps: float) -> PackedInt32Array:
	var on := PackedByteArray()
	on.resize(path.size())
	on[0] = 1
	on[-1] = 1
	var todo := [Vector2i(0, path.size() - 1)]
	while not todo.is_empty():
		var q: Vector2i = todo.pop_back()
		var worst := eps
		var at := -1
		for i in range(q.x + 1, q.y):
			var near := Geometry3D.get_closest_point_to_segment(path[i], path[q.x], path[q.y])
			var k := path[q.x].distance_to(near) / maxf(path[q.x].distance_to(path[q.y]), 1e-5)
			var off := path[i].distance_to(near) + absf((side[i] as Vector3).length() - lerpf((side[q.x] as Vector3).length(), (side[q.y] as Vector3).length(), k)) + absf((up[i] as Vector3).length() - lerpf((up[q.x] as Vector3).length(), (up[q.y] as Vector3).length(), k))
			if off > worst:
				worst = off
				at = i
		if at >= 0:
			on[at] = 1
			todo.append(Vector2i(q.x, at))
			todo.append(Vector2i(at, q.y))
	var out := PackedInt32Array()
	for i in on.size():
		if on[i]:
			out.append(i)
	return out


## Пластилиновая колбаска по точкам: side и up - полуоси в каждой. Концы круглые (dome - насколько выпуклые), края темнее середины.
static func tube(s: Soup, path: PackedVector3Array, side: Array, up: Array, col: Color, kind: float, sides := 8, box := 0.45, dome := 0.5) -> void:
	var m := path.size()
	if m < 2:
		return
	var far := s.far
	if s.mid:
		sides = mini(sides, 6)
		dome = minf(dome, 0.0)
	if far:
		sides = 4
		dome = minf(dome, 0.0)
	if (far or s.mid) and m > 3:
		# Вдали оставляют ровно те точки, без которых изгиб пошёл бы углами: прямому бревну хватает двух, шпангоуту большого судна мало и пяти.
		var keep := _bends(path, side, up, BEND_FAR if far else BEND_MID)
		var pp := PackedVector3Array()
		var ps := []
		var pu := []
		for i in keep:
			pp.append(path[i])
			ps.append(side[i])
			pu.append(up[i])
		path = pp
		side = ps
		up = pu
		m = path.size()
	if kind == 12.0 or kind == 18.0 or kind == 19.0:
		kind = along(path[-1] - path[0])
	var ring := _ring(sides, box)
	var at: PackedVector2Array = ring[0]
	var nn: PackedVector2Array = ring[1]
	var w := sides + 1
	# Кольца: точка, полуоси, доля размера, наклон нормали к концу, тень.
	var rows := []
	var ta := (path[1] - path[0]).normalized()
	var tb := (path[m - 1] - path[m - 2]).normalized()
	if dome > 0.0:
		var ra := minf((side[0] as Vector3).length(), (up[0] as Vector3).length()) * dome
		var rb := minf((side[m - 1] as Vector3).length(), (up[m - 1] as Vector3).length()) * dome
		ra = minf(ra, path[0].distance_to(path[1]) * 0.45)
		rb = minf(rb, path[m - 1].distance_to(path[m - 2]) * 0.45)
		rows.append([path[0], side[0], up[0], 0.62, -ta * 1.2, 0.72])
		rows.append([path[0] + ta * ra, side[0], up[0], 1.0, -ta * 0.25, 0.92])
		for i in range(1, m - 1):
			rows.append([path[i], side[i], up[i], 1.0, Vector3.ZERO, 1.0])
		rows.append([path[m - 1] - tb * rb, side[m - 1], up[m - 1], 1.0, tb * 0.25, 0.92])
		rows.append([path[m - 1], side[m - 1], up[m - 1], 0.62, tb * 1.2, 0.72])
	else:
		for i in m:
			rows.append([path[i], side[i], up[i], 1.0, Vector3.ZERO, 0.86 if i == 0 or i == m - 1 else 1.0])
	var r := rows.size()
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var dark := PackedFloat32Array()
	pv.resize(r * w)
	pn.resize(r * w)
	dark.resize(r)
	for i in r:
		var q: Array = rows[i]
		var a: Vector3 = q[1]
		var b: Vector3 = q[2]
		var la := maxf(a.length(), 1e-5)
		var lb := maxf(b.length(), 1e-5)
		# У приплюснутого бруса нормаль круче к узкой стороне.
		var na := a / (la * la)
		var nb := b / (lb * lb)
		var k: float = q[3]
		var o: Vector3 = q[0]
		var add: Vector3 = q[4]
		dark[i] = q[5] * col.a
		for j in w:
			var c := at[j]
			var d := nn[j]
			pv[i * w + j] = o + (a * c.x + b * c.y) * k
			pn[i * w + j] = ((na * d.x + nb * d.y).normalized() + add).normalized()
	# В какую сторону обходить грани.
	var turn := (pv[w] - pv[0]).cross(pv[1] - pv[0]).dot(pn[0] + pn[1]) > 0.0
	var n0 := s.v.size()
	var caps := dome >= 0.0  # у верёвки торцов не видно
	var cnt := (r - 1) * sides * 6 + (sides * 6 if caps else 0)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	v.resize(cnt)
	n.resize(cnt)
	c.resize(cnt)
	var z := 0
	for i in r - 1:
		var ca := Color(col.r, col.g, col.b, dark[i])
		var cb := Color(col.r, col.g, col.b, dark[i + 1])
		for j in sides:
			var a := i * w + j
			var b := a + w
			var x := a + 1 if turn else b
			var y := b if turn else a + 1
			v[z] = pv[a]
			n[z] = pn[a]
			c[z] = ca
			v[z + 1] = pv[x]
			n[z + 1] = pn[x]
			c[z + 1] = ca if turn else cb
			v[z + 2] = pv[y]
			n[z + 2] = pn[y]
			c[z + 2] = cb if turn else ca
			v[z + 3] = pv[x]
			n[z + 3] = pn[x]
			c[z + 3] = ca if turn else cb
			v[z + 4] = pv[b + 1]
			n[z + 4] = pn[b + 1]
			c[z + 4] = cb
			v[z + 5] = pv[y]
			n[z + 5] = pn[y]
			c[z + 5] = cb if turn else ca
			z += 6
	for e in 2 if caps else 0:
		var base := 0 if e == 0 else (r - 1) * w
		var mid := path[0] if e == 0 else path[m - 1]
		var out := -ta if e == 0 else tb
		var cc := Color(col.r, col.g, col.b, dark[0 if e == 0 else r - 1])
		var flip := turn != (e == 0)
		for j in sides:
			v[z] = mid
			n[z] = out
			v[z + 1] = pv[base + (j if flip else j + 1)]
			v[z + 2] = pv[base + (j + 1 if flip else j)]
			for k in 2:
				n[z + 1 + k] = (pn[base + (j if (k == 0) == flip else j + 1)] + out * 1.5).normalized()
			c[z] = cc
			c[z + 1] = cc
			c[z + 2] = cc
			z += 3
	s.v.append_array(v)
	s.n.append_array(n)
	s.c.append_array(c)
	var u := PackedVector2Array()
	u.resize(cnt)
	u.fill(Vector2(kind, 0.0))
	s.uv.append_array(u)
	if s.ink:
		for i in cnt:
			u[i] = Flora.octa(n[i])
		s.uv2.append_array(u)


## Шар или яйцо: x, y, z - полуоси.
static func ball(s: Soup, at: Vector3, x: Vector3, y: Vector3, z: Vector3, col: Color, kind := 0.0, sides := 10) -> void:
	var path := PackedVector3Array()
	var a := []
	var b := []
	for q: float in [-1.0, -0.86, -0.5, 0.0, 0.5, 0.86, 1.0]:
		var r := sqrt(maxf(1.0 - q * q, 0.03))
		path.append(at + x * q)
		a.append(y * r)
		b.append(z * r)
	tube(s, path, a, b, col, kind, sides, 1.0, 0.0)


## Точёная вещь вокруг оси up: rows - [радиус, высота].
static func lathe(s: Soup, at: Vector3, up: Vector3, rows: Array, col: Color, kind := 0.0, sides := 12) -> void:
	var u := up.normalized()
	var x := u.cross(Vector3.RIGHT if absf(u.x) < 0.8 else Vector3.BACK).normalized()
	var z := x.cross(u)
	var path := PackedVector3Array()
	var a := []
	var b := []
	for q: Array in rows:
		path.append(at + up * float(q[1]))
		a.append(x * float(q[0]))
		b.append(z * float(q[0]))
	tube(s, path, a, b, col, kind, sides, 1.0, 0.0)


## Брус по ломаной: в каждой точке свои полуоси side и up. Сделан как из пластилина: рёбра и концы мягкие.
## puff 3 и больше - круглая верёвка.
static func _beam(s: Soup, path: PackedVector3Array, side: Array, up: Array, col: Color, kind: float, puff := 0.55) -> void:
	if puff >= 3.0:
		tube(s, path, side, up, col, kind, 4 if (side[0] as Vector3).length_squared() < 0.0005 else 6, 1.0, -1.0)
		return
	var r := 0.0
	for i in path.size():
		r = maxf(r, minf((side[i] as Vector3).length_squared(), (up[i] as Vector3).length_squared()))
	# Тонкому хватает шести граней, а его концы всё равно упираются в соседей.
	if r < 0.0016:
		tube(s, path, side, up, col, kind, 6, 0.7, 0.0)
	elif path.size() > 6:
		tube(s, path, side, up, col, kind, 6, 0.75, 0.6)  # длинному гнутому брусу
	else:
		tube(s, path, side, up, col, kind, 8, 0.55, 0.7)


## Ось киля: прямой брус, впереди наклонный форштевень, сзади ахтерштевень.
static func stem(data: Dictionary, len: float) -> PackedVector3Array:
	var h := float(data.get("rise", 1.0))
	var bow := maxf(h, float(data.get("prow", 0.0)))
	var p := PackedVector3Array([Vector3(-len * 0.5 - 0.10 * h, h + 0.12, 0), Vector3(-len * 0.5 - 0.05 * h, h * 0.5, 0), Vector3(-len * 0.5 - 0.02, 0.12, 0), Vector3(-len * 0.5 + 0.18, 0, 0)])
	p.append_array([Vector3(len * 0.5 - 0.42, 0, 0), Vector3(len * 0.5 - 0.06, 0.09, 0)])
	var v2 := int(data.get("v", 1)) >= 2
	var out := 0.05 if Yard.boat(data, len) else 0.10 + len * 0.007 if v2 else 0.0
	var st := {"rake": Yard.RAKE}
	if v2:
		st.curl = h
	var tip := 0.10 if Yard.boat(data, len) else 0.22
	for k: float in [0.12, 0.28, 0.5, 0.75, 1.0] if v2 else [0.25, 0.5, 0.75, 1.0]:
		p.append(Vector3(len * 0.5 + fore(st, bow * k) + 0.02 + out, bow * k + (tip if k == 1.0 else 0.0), 0))
	return p


static func _keel(s: Soup, size: Vector3, data: Dictionary, afloat: bool) -> void:
	var path := stem(data, size.x)
	var slim := 0.62 if Yard.boat(data, size.x) else 1.0
	var side := []
	var up := []
	for i in path.size():
		var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side.append(Vector3(0, 0, KEEL.y * 0.5 * slim))
		up.append(Vector3(-t.y, t.x, 0) * KEEL.x * 0.5 * slim * (1.0 + (0.10 + size.x * 0.007) * 2.6 * smoothstep(4.0, 6.0, float(i)) if int(data.get("v", 1)) >= 2 else 1.0))
	if s.far or s.mid:
		# Издали граней меньше, но точки пути все: без угла у старнпоста киль встаёт наискось и отходит от фальшкиля.
		var was := [s.far, s.mid]
		s.far = false
		s.mid = false
		tube(s, path, side, up, BARK.lerp(SAPWOOD, 0.45), 12.0, 4 if was[0] else 6, 0.75, 0.0)
		s.far = was[0]
		s.mid = was[1]
	else:
		_beam(s, path, side, up, BARK.lerp(SAPWOOD, 0.45), 12.0)
	if not Yard.boat(data, size.x) and int(data.get("v", 1)) >= 2:
		# Изнутри за форштевнем стоит второй брус: на нём сходятся концы досок обоих бортов.
		var back := 0.02 + 0.10 + size.x * 0.007 + KEEL.x * 0.4
		var inner := PackedVector3Array()
		var wide := []
		var deepk := []
		for i in range(6, path.size()):
			var t := (path[mini(i + 1, path.size() - 1)] - path[i - 1]).normalized()
			inner.append(path[i] - Vector3(back, 0, 0))
			wide.append(Vector3(0, 0, KEEL.y * 0.55))
			deepk.append(Vector3(-t.y, t.x, 0) * KEEL.x * 0.42)
		_beam(s, inner, wide, deepk, BARK.lerp(SAPWOOD, 0.45), 12.0)
	if not s.far and float(data.get("h", 9.0)) <= LOW and int(data.get("v", 1)) >= 3:
		_sternpost(s, size, data, path, slim)
	var low := deep(data, size.x)
	if low > 0.0:
		# Фальшкиль врезан в киль до его оси: у лодки киль тоньше, у кормы и носа он поднимается, а щели между ними быть не должно.
		var foot := -KEEL.x * 0.5 - low - 0.02
		var wide := Vector3(0, 0, KEEL.y * 0.42 * slim)
		var line := PackedVector3Array()
		var sides := []
		var ups := []
		for q: Array in [[-size.x * 0.5 - 0.06, foot, 0.14], [-size.x * 0.5 + 0.24, foot, 0.0], [size.x * 0.5 - 0.42, foot, 0.0], [size.x * 0.5 + 0.10, foot * 0.25, 0.16]]:
			line.append(Vector3(q[0], (float(q[1]) + float(q[2])) * 0.5, 0))
			sides.append(wide)
			ups.append(Vector3(0, (float(q[2]) - float(q[1])) * 0.5, 0))
		_beam(s, line, sides, ups, BARK.lerp(SAPWOOD, 0.25), 12.0)
	if afloat:
		return
	# Кильблоки: на берегу киль лежит на поперечных брусьях и никуда не заваливается.
	var legs: float = data.get("legs", 0.0)
	if legs <= 0.02:
		return
	var n := maxi(2, roundi(size.x / 2.6))
	var wide := maxf(0.5, float(data.get("w", 0.6)) * 0.8)
	if size.x >= 20.0:
		wide = minf(wide, 1.3)  # у крупного судна под килем клетки из брусьев, а скулы лежат на своих
		var w := float(data.get("w", 3.0))
		var body := {"w": w, "h": float(data.get("h", 3.0)), "m": Yard.lines(size.x, w, float(data.get("h", 3.0)), int(data.get("hull", 0))).mid}
		var m := maxi(2, roundi(size.x / 7.0))
		for e: float in [-0.46, 0.46]:
			var roof := KEEL.x * 0.5 + rise_at(body, w * e) - THICK
			var down := -KEEL.x * 0.5 - low - legs - 0.02
			for i in m:
				# Клетка: брусья ряд вдоль, ряд поперёк, пара - через один.
				var c := Vector3((float(i) / (m - 1) - 0.5) * size.x * 0.40, 0, w * e)
				var rows := maxi(1, roundi((roof - down) / 0.30))
				var t := (roof - down) / rows
				for r in rows:
					var y := down + t * (r + 0.5)
					var d := Vector3(0.62, 0, 0) if r % 2 else Vector3(0, 0, 0.62)
					var o := Vector3(0, 0, 0.42) if r % 2 else Vector3(0.42, 0, 0)
					for q: float in [-1.0, 1.0]:
						var a := c + o * q + Vector3(0, y, 0)
						_beam(s, PackedVector3Array([a - d, a + d]), [o.normalized() * 0.13, o.normalized() * 0.13], [Vector3(0, t * 0.5, 0), Vector3(0, t * 0.5, 0)], BARK.lerp(SAPWOOD, 0.15 * (r % 3)), 12.0)
	for i in n:
		var x := (float(i) / (n - 1) - 0.5) * size.x * 0.84
		var y := -KEEL.x * 0.5 - low - legs * 0.5 - 0.02
		_beam(s, PackedVector3Array([Vector3(x, y, -wide), Vector3(x, y, wide)]), [Vector3(0.13, 0, 0), Vector3(0.13, 0, 0)], [Vector3(0, legs * 0.5 + 0.06, 0), Vector3(0, legs * 0.5 + 0.06, 0)], BARK, 19.0)


## Старнпост изнутри лодки: стоит на киле и идёт по транцу до самого планширя, внизу его держит кница. Наружный брус у транца,
## что заваливается к корме, выходил внутрь клином, который висел, не доходя до дна.
static func _sternpost(s: Soup, size: Vector3, data: Dictionary, stem_: PackedVector3Array, slim: float) -> void:
	var ship := Yard.Ship.new()
	ship.keel = Build.Piece.new()
	ship.keel.size = size
	ship.keel.data = data
	var x0 := -size.x * 0.5 + 0.25
	var top := float(data.get("post", Yard.design(ship, x0, float(data.get("w", 1.0)), float(data.h)).h))
	var rise := float(data.get("rise", 1.0))
	var big := smoothstep(6.0, 18.0, size.x)
	var st := {"lean": [lerpf(0.15, 0.07, big), rise * 0.86, 0.26 * big, 0.42 * big]}  # как у транца, см. Yard._lean
	var p := PackedVector3Array()
	var side := []
	var up := []
	for i in 6:
		var y := lerpf(0.02, top + 0.01, i / 5.0)
		var face := x0 + fore(st, y) + THICK * 0.5 + 0.05  # чуть впереди досок транца
		for k in 3:
			var a := stem_[k]
			var b := stem_[k + 1]
			if y + KEEL.x * 0.5 <= a.y and y + KEEL.x * 0.5 >= b.y:
				face = maxf(face, lerpf(b.x, a.x, (y + KEEL.x * 0.5 - b.y) / maxf(a.y - b.y, 0.01)) + KEEL.x * 0.5 * slim + 0.012)
		p.append(Vector3(face - 0.05, y + KEEL.x * 0.5, 0))
		side.append(Vector3(0, 0, KEEL.y * 0.5 * slim * 0.9))
		up.append(Vector3(0.05, 0, 0))
	_beam(s, p, side, up, BARK.lerp(SAPWOOD, 0.35), 18.0)
	var foot := p[0].x + 0.04
	var y0 := KEEL.x * 0.5
	_beam(s, PackedVector3Array([Vector3(foot, y0 + top * 0.42, 0), Vector3(foot + 0.07, y0 + top * 0.22, 0), Vector3(foot + 0.24, y0 + 0.10, 0), Vector3(foot + 0.52, y0 + 0.06, 0)]), [side[0] * 0.7, side[0] * 0.7, side[0] * 0.7, side[0] * 0.7], [Vector3(0.02, 0.01, 0), Vector3(0.045, 0.03, 0), Vector3(0.03, 0.05, 0), Vector3(0.0, 0.03, 0)], FRAME, 18.0)


## Точки ветви шпангоута от киля до верха, в осях детали.
static func arm(data: Dictionary, right: bool, top: float) -> PackedVector2Array:
	var c := curve(data.w, data.h, data.m)
	var out := PackedVector2Array()
	for i in CUTS + 1:
		if i % (2 if data.m is Array else 3) != 0 and i != CUTS:
			continue
		if c[i].y >= top:
			var a := c[maxi(i - (2 if data.m is Array else 3), 0)]
			out.append(a.lerp(c[i], clampf((top - a.y) / maxf(c[i].y - a.y, 1e-4), 0.0, 1.0)))
			break
		out.append(c[i])
	if top > float(data.h) + 0.02:
		for q: float in [0.5, 1.0] if data.m is Array else [1.0]:
			var y := lerpf(float(data.h), top, q)
			out.append(Vector2(above(data, y), y))
	if not right:
		for i in out.size():
			out[i].x = -out[i].x
	return out


## Докуда ветвь шпангоута стоит на самом деле: под круглой башней её подрезают вровень с палубой, а верх борта остаётся прежним.
static func reach(data: Dictionary, k: int) -> float:
	var top := float(data.top[k])
	return minf(top, float(data.nip[k])) if data.has("nip") else top


static func _rib(s: Soup, size: Vector3, data: Dictionary) -> void:
	# На шлюпке шпангоуты тоньше, на корабле - в полный брус.
	var g := lerpf(0.52, 1.0, smoothstep(0.8, 2.4, float(data.w))) if data.m is Array else 1.0
	for k in 2:
		var pts := arm(data, k == 1, reach(data, k))
		var path := PackedVector3Array()
		var side := []
		var up := []
		for i in pts.size():
			var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			# Брус лежит внутри обвода: снаружи к нему прижмётся доска.
			var nin := Vector2(-t.y, t.x) * (1.0 if k == 1 else -1.0)
			var c := pts[i] + nin * RIB.y * g * 0.5
			path.append(Vector3(fore(data, c.y) if data.has("lean") else 0.0, c.y - size.y * 0.5, c.x))
			side.append(Vector3(RIB.x * g * 0.5, 0, 0))
			up.append(Vector3(0, nin.y, nin.x) * RIB.y * g * 0.5)
		_beam(s, path, side, up, FRAME.darkened(0.04 * k), 18.0)
	# Флор: толстое основание над килем.
	var f := minf(float(data.w) * 0.45, 0.55)
	if data.m is Array:
		# Флор гнут по обводу: утолщает низ шпангоута над килем и плавно сходит на нет.
		f = clampf(float(data.w) * 0.42 * (1.0 - float(data.m[3]) * 0.75), 0.10, 1.2)
		var path := PackedVector3Array()
		var side := []
		var up := []
		for i in 9:
			var z := lerpf(-f, f, i / 8.0)
			var e := 0.5 + 0.5 * cos(PI * z / f)
			# В лодке слань лежит прямо на флорах: горба над килем у них нет, иначе он торчал бы сквозь доски обрывком шпангоута.
			var hump := e if float(data.h) > LOW else 0.0
			path.append(Vector3(0, rise_at(data, z) + RIB.y * g * 0.5 + 0.05 * hump - size.y * 0.5, z))
			side.append(Vector3(RIB.x * g * (0.50 + 0.07 * e), 0, 0))
			up.append(Vector3(0, RIB.y * g * (0.46 + 0.22 * hump), 0))
		_beam(s, path, side, up, FRAME.darkened(0.10), 19.0)
		return
	_beam(s, PackedVector3Array([Vector3(0, 0.12 - size.y * 0.5, -f), Vector3(0, 0.12 - size.y * 0.5, f)]), [Vector3(RIB.x * g * 0.56, 0, 0), Vector3(RIB.x * g * 0.56, 0, 0)], [Vector3(0, 0.11, 0), Vector3(0, 0.11, 0)], SAPWOOD.darkened(0.10), 19.0)


## Гнутая доска: e - пары точек нижнего и верхнего края, k - сколько досок по ширине.
static func _board(s: Soup, data: Dictionary, dark: bool) -> void:
	var e: Array = data.e
	var n := e.size() / 6
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for i in n:
		lo.append(Vector3(e[i * 6], e[i * 6 + 1], e[i * 6 + 2]))
		hi.append(Vector3(e[i * 6 + 3], e[i * 6 + 4], e[i * 6 + 5]))
	var up := PackedVector3Array()
	for i in n:
		var t := (lo[mini(i + 1, n - 1)] + hi[mini(i + 1, n - 1)]) - (lo[maxi(i - 1, 0)] + hi[maxi(i - 1, 0)])
		var w := hi[i] - lo[i]
		if w.length() < 0.02:
			w = hi[n / 2] - lo[n / 2]
		var u := t.cross(w).normalized() * THICK * 0.5
		up.append(u if u.y >= 0.0 else -u)  # лицо доски - наружу борта или вверх палубы, как у самой детали
	var rows := int(data.get("k", 1))
	var tips: Array = data.get("tips", [0.0, 0.0])
	var tone := fmod(absf(lo[0].x * 13.7 + lo[0].z * 7.3 + hi[0].y * 5.1), 1.0)
	var flat: bool = data.form in ["deck", "inner"]
	var plump := 0.012 if flat else 0.034
	var whole := maxf(lo[n / 2].distance_to(hi[n / 2]), 0.05)
	if n > 3 and (s.far or s.mid or _straight(lo) and _straight(hi)):
		# Издали и у прямой доски хватает начала, середины и конца.
		var keep: Array[int] = [0, n / 2, n - 1]
		if data.has("cut") and not s.far:
			keep = [0, n / 4, n / 2, n * 3 / 4, n - 1]  # выемка у начала возвышения видна и отсюда
		var l2 := PackedVector3Array()
		var h2 := PackedVector3Array()
		var u2 := PackedVector3Array()
		for i in keep:
			l2.append(lo[i])
			h2.append(hi[i])
			u2.append(up[i])
		lo = l2
		hi = h2
		up = u2
		n = keep.size()
	for r in rows:
		# Щель между досками - миллиметры, какой бы широкой ни была деталь.
		var slit := 0.0 if s.far else 0.006 / whole
		var a0 := float(r) / rows + slit
		var a1 := float(r + 1) / rows - slit
		if rows > 1:
			s.mark("row:%d" % r)
		var col := (DARK if dark else PLANK if data.form == "deck" else BOARD) * (0.88 + 0.18 * fmod(tone + r * 0.37, 1.0))
		col.a = 1.0
		var back := col
		var lined: bool = data.form in ["skin", "deck"]
		if lined:
			# Своя краска изнутри записана с решёткой: прежние записи без неё красил сам чертёж, теперь там дерево.
			var own := str(data.get("lining", ""))
			back = (Color(own) if own.begins_with("#") else CEIL if data.form == "deck" else INSIDE) * (0.92 + 0.14 * fmod(tone + r * 0.37, 1.0))
			back.a = 1.0
		for i in n - 1:
			var p := [lo[i].lerp(hi[i], a0), lo[i + 1].lerp(hi[i + 1], a0), lo[i + 1].lerp(hi[i + 1], a1), lo[i].lerp(hi[i], a1)]
			# Рваный край после топора и удара о камни.
			for g in 2:
				if float(tips[g]) > 0.0 and i == (0 if g == 0 else n - 2):
					var dir := (lo[1] - lo[0]).normalized() if g == 0 else (lo[-2] - lo[-1]).normalized()
					var q := [0, 3] if g == 0 else [1, 2]
					p[q[(r + int(tone * 9.0)) % 2]] += dir * minf(0.16, lo[0].distance_to(lo[-1]) * 0.3)
			var u0 := up[i]
			var u1 := up[i + 1]
			var mid: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25
			var z0 := u0.normalized()
			var z1 := u1.normalized()
			if s.far:
				# Издали доска - одна грань наружу и одна внутрь. Свет по ней тот же, что по пухлой доске вблизи, см. AWAY_LIT.
				var y0: Vector3 = ((p[0] as Vector3) - p[3]).normalized() * AWAY_LIT.x
				var y1: Vector3 = ((p[1] as Vector3) - p[2]).normalized() * AWAY_LIT.x
				var dim := [AWAY_LIT.y, AWAY_LIT.y, AWAY_LIT.y, AWAY_LIT.y]
				s.band([p[0] + u0, p[1] + u1, p[2] + u1, p[3] + u0], [(z0 + y0).normalized(), (z1 + y1).normalized(), (z1 - y1).normalized(), (z0 - y0).normalized()], dim, col, 12.0, mid)
				if lined:
					s.safe.append([s.v.size(), s.v.size() + 6])
				s.band([p[0] - u0, p[1] - u1, p[2] - u1, p[3] - u0], [(y0 - z0).normalized(), (y1 - z1).normalized(), (-z1 - y1).normalized(), (-z0 - y0).normalized()], [0.60, 0.60, 0.60, 0.60], back, 12.0, mid)
				continue
			if s.mid:
				# За десяток шагов пухлость держится на одних нормалях.
				var w0 := (p[0] - p[3] as Vector3).normalized()
				var w1 := (p[1] - p[2] as Vector3).normalized()
				# Концы чуть ниже и чуть заходят на соседнюю доску: на стыке мягкая ложбинка, а не щель и не рябь двух граней.
				var l0 := (hi[0] - hi[1]).normalized() * 0.012 if i == 0 else Vector3.ZERO
				var l1 := (hi[n - 1] - hi[n - 2]).normalized() * 0.012 if i == n - 2 else Vector3.ZERO
				for g in 4:
					p[g] += l0 if g in [0, 3] else l1
				var c0: Vector3 = ((p[0] as Vector3) + p[3]) * 0.5 + u0 + z0 * plump * (0.6 if i > 0 else 0.36)
				var c1: Vector3 = ((p[1] as Vector3) + p[2]) * 0.5 + u1 + z1 * plump * (0.6 if i < n - 2 else 0.36)
				var k0 := (z0 + w0 * MID_LIT.x).normalized()
				var k1 := (z1 + w1 * MID_LIT.x).normalized()
				var j0 := (z0 - w0 * MID_LIT.x).normalized()
				var j1 := (z1 - w1 * MID_LIT.x).normalized()
				s.band([(p[0] as Vector3) + u0 * 0.4 + w0 * 0.01, (p[1] as Vector3) + u1 * 0.4 + w1 * 0.01, c1, c0], [k0, k1, z1, z0], [MID_LIT.y, MID_LIT.y, MID_LIT.z, MID_LIT.z], col, 12.0, mid)
				s.band([c0, c1, (p[2] as Vector3) + u1 * 0.4 - w1 * 0.01, (p[3] as Vector3) + u0 * 0.4 - w0 * 0.01], [z0, z1, j1, j0], [MID_LIT.z, MID_LIT.z, MID_LIT.y, MID_LIT.y], col, 12.0, mid)
				var m0 := s.v.size()
				s.quad(p[0] - u0 + w0 * 0.013, p[1] - u1 + w1 * 0.013, p[2] - u1 - w1 * 0.013, p[3] - u0 - w0 * 0.013, -u0, Color(back, 0.62), 12.0, mid, 0.40)
				if lined:
					s.safe.append([m0, s.v.size()])
				continue
			# Доска вылеплена: посередине пухлая, к краям круто уходит вниз, в стыке между поясами мягкая тень.
			# Всё считается по своему сечению: иначе соседние куски одной доски расходятся на волос, и в щель светит точками.
			var out: Vector3 = p[0] - p[3]
			var wide := out.length()
			var wid1 := (p[1] as Vector3).distance_to(p[2])
			var bev := clampf(0.040 / maxf(wide, 0.03), 0.08, 0.28)
			var bev1 := clampf(0.040 / maxf(wid1, 0.03), 0.08, 0.28)
			var x0 := out.normalized()
			var x1: Vector3 = ((p[1] as Vector3) - (p[2] as Vector3)).normalized()
			var s0 := 0.86 if i == 0 else 1.0
			var s1 := 0.86 if i == n - 2 else 1.0
			var e0 := clampf(wide * 0.10, 0.004, plump) * (0.6 if i == 0 else 1.0)  # насколько середина выше кромки
			var e1 := clampf(wid1 * 0.10, 0.004, plump) * (0.6 if i == n - 2 else 1.0)
			# Кромки чуть заходят на соседей: в стыках не просвечивает море.
			var along0 := (hi[0] - hi[1]).normalized() * 0.034 if i == 0 else Vector3.ZERO
			var along1 := (hi[n - 1] - hi[n - 2]).normalized() * 0.034 if i == n - 2 else Vector3.ZERO
			var g0 := [(p[0] as Vector3) + u0 * 0.10 + x0 * 0.015 + along0, (p[0] as Vector3).lerp(p[3], bev) + u0 + z0 * e0 * 0.55 + along0 * 0.6, ((p[0] as Vector3) + p[3]) * 0.5 + u0 + z0 * e0 + along0 * 0.6, (p[3] as Vector3).lerp(p[0], bev) + u0 + z0 * e0 * 0.55 + along0 * 0.6, (p[3] as Vector3) + u0 * 0.10 - x0 * 0.015 + along0]
			var g1 := [(p[1] as Vector3) + u1 * 0.10 + x1 * 0.015 + along1, (p[1] as Vector3).lerp(p[2], bev1) + u1 + z1 * e1 * 0.55 + along1 * 0.6, ((p[1] as Vector3) + p[2]) * 0.5 + u1 + z1 * e1 + along1 * 0.6, (p[2] as Vector3).lerp(p[1], bev1) + u1 + z1 * e1 * 0.55 + along1 * 0.6, (p[2] as Vector3) + u1 * 0.10 - x1 * 0.015 + along1]
			if flat:
				# Палубной доске хватает плоской середины с мягкими краями.
				for k in 3:
					var i0: int = [0, 1, 3][k]
					var i1: int = [1, 3, 4][k]
					var fa: float = [1.5, 0.22, -0.22][k]
					var fb: float = [0.22, -0.22, -1.5][k]
					s.band([g0[i0], g1[i0], g1[i1], g0[i1]], [(z0 + x0 * fa).normalized(), (z1 + x1 * fa).normalized(), (z1 + x1 * fb).normalized(), (z0 + x0 * fb).normalized()], [SHADE[i0] * s0, SHADE[i0] * s1, SHADE[i1] * s1, SHADE[i1] * s0], col, 12.0, mid)
			for k in 0 if flat else 4:
				var ka: float = LEAN[k]
				var kb: float = LEAN[k + 1]
				var ha: float = SHADE[k]
				var hb: float = SHADE[k + 1]
				s.band([g0[k], g1[k], g1[k + 1], g0[k + 1]], [(z0 + x0 * ka).normalized(), (z1 + x1 * ka).normalized(), (z1 + x1 * kb).normalized(), (z0 + x0 * kb).normalized()], [ha * s0, ha * s1, hb * s1, hb * s0], col, 12.0, mid)
			var from := s.v.size()
			var b0 := x0 * 0.013
			var b1 := x1 * 0.013
			s.quad(p[0] - u0 + b0 + along0, p[1] - u1 + b1 + along1, p[2] - u1 - b1 + along1, p[3] - u0 - b0 + along0, -u0, Color(back, 0.62), 12.0, mid, 0.40)
			if lined:
				s.safe.append([from, s.v.size()])
			# Боковины соседних досок одной детали не видны никогда.
			if r == 0:
				s.quad(p[0] + u0 * 0.10, p[1] + u1 * 0.10, p[1] - u1, p[0] - u0, out, Color(col, 0.30), 12.0, mid)
			if r == rows - 1:
				s.quad(p[3] + u0 * 0.10, p[2] + u1 * 0.10, p[2] - u1, p[3] - u0, -out, Color(col, 0.30), 12.0, mid)
			# Торец повторяет пухлый профиль: квадратный торчал бы чёрными уголками на каждом стыке.
			# Свет на нём тот же, что на лице доски у этой кромки: концы соседних досок заходят друг на друга на волос, и торчащий миллиметр
			# торца, повёрнутый к закатному солнцу, горел светлой чертой на каждом стыке тёмного борта.
			if i == 0:
				s.cap([g0[0], g0[1], g0[3], g0[4]], z0, x0, lo[0] - lo[1], col)
				s.quad(g0[0], g0[4], p[3] - u0 + along0, p[0] - u0 + along0, lo[0] - lo[1], Color(col, 0.60), 12.0, mid)
			if i == n - 2:
				s.cap([g1[0], g1[1], g1[3], g1[4]], z1, x1, lo[-1] - lo[-2], col)
				s.quad(g1[0], g1[4], p[2] - u1 + along1, p[1] - u1 + along1, lo[-1] - lo[-2], Color(col, 0.60), 12.0, mid)


## Кромка почти прямая: по трём точкам её не отличить.
static func _straight(p: PackedVector3Array) -> bool:
	var m := p.size() / 2
	for i in p.size():
		var a := p[0] if i <= m else p[m]
		var b := p[m] if i <= m else p[-1]
		if p[i].distance_squared_to(Geometry3D.get_closest_point_to_segment(p[i], a, b)) > 0.00002:
			return false
	return true


# Борт большого судна рисуют частями по 7 м, и у соседних ступень подробности бывает разной. Доска в среднем должна быть одинаково
# светлой на любой ступени, иначе на стыке частей по всему борту стоит шов. Числа подобраны по формулам toon.gdshaderinc под LEAN и
# SHADE: расхождение было до 18%, осталось меньше процента. Меняешь одно - подбирай заново, сверяет test(boatfit) c.
const MID_LIT := Vector3(0.72, 0.535, 0.84)  # средняя ступень: наклон нормали у кромок, свет у кромок и посередине
const AWAY_LIT := Vector2(0.42, 0.685)  # простая: наклон нормали у кромок и свет
const LEAN: Array[float] = [1.5, 0.42, 0.0, -0.42, -1.5]
const SHADE: Array[float] = [0.34, 0.72, 0.84, 0.72, 0.34]


static func soup(item: String, size: Vector3, data: Dictionary, afloat := false, far := false, mid := false) -> Soup:
	var s := Soup.new()
	s.far = far
	s.mid = mid
	match str(data.form):
		"keel":
			_keel(s, size, data, afloat)
		"rib":
			_rib(s, size, data)
		"skin", "deck", "inner", "trim":
			_board(s, data, item == "plank_dark")
		"port":
			_port(s, data, afloat)
		"bulk":
			_bulk(s, size, data)
		"net":
			_net(s, data)
		"hang":
			_hang(s, size, data)
		"rudder":
			_rudder(s, size, data.get("tiller", false), float(data.get("arm", 0.95)), tiller_at(size, data))
		"ballast":
			_ballast(s, data)
		"bag":
			_bag(s, size)
		"grate":
			Props.lattice(s, size.x, size.z, 0.05)
		"coam":
			Hatch.soup(s, size, data)
		"steps":
			Hatch.steps(s, size, data, float(data.get("tilt", 0.0)))
		"slipway":
			Fittings.slipway(s, size)
		"joinery":
			Builtin.soup(s, size, data)
		"stern":
			Stern.soup(s, data)
		"nest":
			Fittings.nest(s, data)
		"figure":
			Fittings.figure(s, data.kind, float(data.get("k", 1.0)))
			if data.has("head"):
				Bowwork.soup(s, data.head)
		"balcony":
			Balcony.soup(s, data)
		"turret":
			Turret.soup(s, data)
		"galley":
			Galley.soup(s, data)
		"mech":
			Machine.soup(s, data)
		"flag":
			_flag(s, size, data)
		"thwart", "lock":
			Rowing.soup(s, data)
		"oars", "boat":
			pass  # вёсла и шлюпки живут своим узлом
		"kit":
			Wherry.soup(s, data)
		"skid":
			Boats.soup(s, data)
		"cap":
			var p := PackedVector3Array()
			for i in data.e.size() / 3:
				p.append(Vector3(data.e[i * 3], data.e[i * 3 + 1], data.e[i * 3 + 2]))
			if data.has("crest"):
				_crest(s, p)
			elif data.has("row"):
				# У носа, где борта уже нет, пояса тянутся к фигуре резными золочёными рейками.
				var from := p.size()
				if data.has("gild"):
					for i in p.size():
						if p[i].x > float(data.gild):
							from = maxi(i, 1)
							break
				Balcony.strip(s, p.slice(0, from), Vector3.ZERO, 0.070, 0.095, RAIL, 12.0, 0.95)
				if p.size() - from > 1:
					s.mark("gilt")
					Balcony.strip(s, p.slice(from - 1), Vector3.ZERO, 0.075, 0.090, GOLD, 16.0, 1.0)
			elif data.has("slim"):
				Balcony.strip(s, p, Vector3(0, 0.006, 0), 0.106, 0.062, RAIL, 12.0, 0.95)
			else:
				Balcony.strip(s, p, Vector3(0, 0.02, 0), 0.135, 0.078, RAIL, 12.0, 0.95)
			if data.has("post"):
				var at := PackedVector3Array()
				var wide := []
				var deep_ := []
				for i in data.post.size() / 3:
					at.append(Vector3(data.post[i * 3], data.post[i * 3 + 1], data.post[i * 3 + 2]))
					wide.append(Vector3(0, 0, 0.085))
					deep_.append(Vector3(0.085, 0, 0))
				tube(s, at, wide, deep_, RAIL, 19.0, 8, 0.7, 0.5)
		"leaf":
			Balcony._door(s, data)
		"scaf":
			Scaffold.soup(s, size, data)
		"chart":
			Props.chart(s)
	var bare := PackedColorArray()
	var was := s.c.duplicate() if not s.safe.is_empty() else bare
	if data.has("paint"):
		# Краска ложится поверх рисунка дерева.
		bare = s.c.duplicate()
		var c := Color(str(data.paint))
		for i in s.c.size():
			_coat(s, i, c)
		for i in s.marks.size():
			# Стекло и петли остаются как есть, их красят только отдельно.
			if str(s.marks[i][0]).get_slice(":", 0) in BARE:
				for j in range(int(s.marks[i][1]), int(s.marks[i + 1][1]) if i + 1 < s.marks.size() else s.v.size()):
					s.c[j] = bare[j]
	if data.has("paints"):
		var set: Dictionary = data.paints
		for i in s.marks.size():
			var c := str(set.get(s.marks[i][0], set.get(str(s.marks[i][0]).get_slice(":", 0), "")))
			if c != "":
				for j in range(int(s.marks[i][1]), int(s.marks[i + 1][1]) if i + 1 < s.marks.size() else s.v.size()):
					if data.has("paint"):
						s.c[j] = bare[j]
					_coat(s, j, Color(c))
	for q: Array in s.safe:
		for j in range(int(q[0]), int(q[1])):
			s.c[j] = was[j]
	return s


const BARE: Array[String] = ["glass", "bar", "sash", "gilt", "stripe"]  # это красят только отдельно


static func _coat(s: Soup, i: int, c: Color) -> void:
	# Краска ложится своим цветом, от дерева под ней остаётся лишь лёгкая неровность.
	var g := lerpf(1.0, clampf(s.c[i].get_luminance() * 1.35, 0.7, 1.2), 0.55)
	s.c[i] = Color(c.r * g, c.g * g, c.b * g, s.c[i].a).lerp(s.c[i], 0.06)


## Окно каюты: толстая светлая рама, переплёт и стекло. Стекло прозрачное, его выдают косые блики.
static func _pane(s: Soup, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var out := Vector3(0, 1, 0)
	var x := (c - a).normalized()
	var up := (b - a).normalized()
	var fr := 0
	for q: Array in [[a, c, up], [b, d, -up], [a, b, x], [c, d, -x]]:
		var side: Vector3 = q[2]
		s.mark("frame:%d" % fr)
		fr += 1
		tube(s, PackedVector3Array([(q[0] as Vector3) + side * 0.03 + out * 0.03, (q[1] as Vector3) + side * 0.03 + out * 0.03]), [side * 0.070, side * 0.070], [out * 0.095, out * 0.095], CREAM, 0.0, 6, 0.8, 0.6)
	# Подоконник чуть шире рамы.
	s.mark("frame:4")
	_beam(s, PackedVector3Array([a - x * 0.07 + out * 0.10 - up * 0.03, c + x * 0.07 + out * 0.10 - up * 0.03]), [out * 0.07, out * 0.07], [up * 0.035, up * 0.035], CREAM, 0.0)
	s.mark("glass")
	if s.far:
		s.quad(a, c, d, b, out, Color("86bccb"), 0.0, (a + d) * 0.5, 0.0)
		return
	s.mark("sash")
	var wide := a.distance_to(c)
	var m := maxi(2, roundi(wide / 0.32))
	for i in range(1, m):
		var p := a.lerp(c, float(i) / m)
		var q := b.lerp(d, float(i) / m)
		_beam(s, PackedVector3Array([p + up * 0.05, q - up * 0.05]), [x * 0.020, x * 0.020], [out * 0.032, out * 0.032], CREAM, 0.0)
	_beam(s, PackedVector3Array([a.lerp(b, 0.58) + x * 0.05, c.lerp(d, 0.58) - x * 0.05]), [up * 0.020, up * 0.020], [out * 0.032, out * 0.032], CREAM, 0.0)
	s.mark("glass")
	for i in m:
		for e: Array in [[0.24, 0.52, 0.12], [0.46, 0.70, 0.05]]:
			var v := []
			for g: Array in [[e[0], 0.14], [e[0] + e[2], 0.14], [e[1] + e[2], 0.50], [e[1], 0.50]]:
				v.append(a.lerp(c, (i + float(g[0])) / m).lerp(b.lerp(d, (i + float(g[0])) / m), g[1]))
			s.quad(v[0], v[1], v[2], v[3], out, Color("d9eef0"), 0.0, (v[0] + v[2]) * 0.5, 0.0)


## Пушечный люк: рама и крышка на петлях сверху. loose - судно на ходу: там крышки подвижные, и лепит их Battery.
static func _port(s: Soup, data: Dictionary, loose := false) -> void:
	var e: Array = data.e
	var a := Vector3(e[0], e[1], e[2])
	var b := Vector3(e[3], e[4], e[5])
	var n := e.size() / 6
	var c := Vector3(e[n * 6 - 6], e[n * 6 - 5], e[n * 6 - 4])
	var d := Vector3(e[n * 6 - 3], e[n * 6 - 2], e[n * 6 - 1])
	# a, b - нижний и верхний край слева, c, d - справа; какой из них выше, решает high.
	if data.get("flip", false):
		var t := a
		a = b
		b = t
		t = c
		c = d
		d = t
	if data.has("pane"):
		_pane(s, a, b, c, d)
		return
	var out := Vector3(0, 1, 0)
	var x := (c - a).normalized()
	var up := (b - a).normalized()
	var fr := 0
	for q: Array in [[a, c, up], [b, d, -up], [a, b, x], [c, d, -x]]:
		var side: Vector3 = q[2]
		s.mark("frame:%d" % fr)
		fr += 1
		tube(s, PackedVector3Array([(q[0] as Vector3) + side * 0.02, (q[1] as Vector3) + side * 0.02]), [side * 0.062, side * 0.062], [out * 0.090, out * 0.090], DARK, 12.0, 6, 0.8, 0.6)
	if loose and not data.has("pane"):
		return
	s.mark("lid")
	# Крышка - пухлая подушка на петлях сверху, открытая торчит козырьком наружу.
	var tall := a.distance_to(b)
	var ang := 2.15 if data.get("open", false) else 0.0
	var turn := Basis(x, ang)
	if ang > 0.0 and (turn * (a - b)).dot(out) < 0.0:
		turn = Basis(x, -ang)
	var nn := turn * out
	var hang := turn * -up
	var o := b + out * (0.085 if ang > 0.0 else 0.045)
	var wide := a.distance_to(c)
	var pad := func(at: Vector3, w: float, h: float, t: float, col: Color, kind: float) -> void:
		var ends := PackedVector3Array([at - x * w * 0.5, at - x * w * 0.34, at + x * w * 0.34, at + x * w * 0.5])
		tube(s, ends, [hang * h * 0.44, hang * h * 0.5, hang * h * 0.5, hang * h * 0.44], [nn * t * 0.8, nn * t, nn * t, nn * t * 0.8], col, kind, 8, 0.4, 0.6)
	var mid := o + hang * tall * 0.5 + x * wide * 0.5
	pad.call(mid, wide - 0.01, tall - 0.01, 0.045, BOARD, 12.0)
	if ang > 0.0 and not s.far:
		s.mark("bar")
		for side: float in [0.2, 0.8]:
			var h := o + x * wide * side
			tube(s, PackedVector3Array([h - hang * 0.04 + nn * 0.05, h + hang * tall * 0.7 + nn * 0.055]), [x * 0.022, x * 0.022], [nn * 0.014, nn * 0.014], IRON, 16.0, 6, 0.8, 0.0)


## Высота дна корпуса у этой полуширины.
static func rise_at(data: Dictionary, z: float) -> float:
	var c := curve(data.w, data.h, data.m)
	for i in CUTS:
		if c[i + 1].x >= absf(z):
			return lerpf(c[i].y, c[i + 1].y, clampf((absf(z) - c[i].x) / maxf(c[i + 1].x - c[i].x, 1e-4), 0.0, 1.0))
	return float(data.h)


const DOOR := Vector2(0.84, 1.86)


## Переборка: доски стоймя по форме корпуса, с дверью или без.
## Двери переборки поперёк судна, от левого борта к правому. В прежних записях дверь одна, посередине.
static func doors_of(data: Dictionary) -> Array:
	return data.get("doors", [0.0]) if data.get("door", false) else []


## Открыта ли дверь с этим номером: у стены с несколькими входами каждая ходит сама.
static func ajar(data: Dictionary, i: int) -> bool:
	return (data.ajar as Dictionary).get(str(i), false) if data.has("ajar") else data.get("open", false)


## Куски стены между дверями: [от, до] поперёк судна.
static func between(doors: Array, half: float) -> Array:
	var list := doors.duplicate()
	list.sort()
	var out := []
	var from := -half
	for d: float in list:
		if d - DOOR.x * 0.5 - from > 0.02:
			out.append([from, d - DOOR.x * 0.5])
		from = d + DOOR.x * 0.5
	if half - from > 0.02:
		out.append([from, half])
	return out


static func _bulk(s: Soup, size: Vector3, data: Dictionary) -> void:
	var y0 := float(data.y0)
	var y1 := float(data.y1)
	var half := size.z * 0.5
	var n := maxi(2, ceili(half * 2.0 / 0.27))
	var w := half * 2.0 / n
	var mid := (y0 + y1) * 0.5
	var base := y0 + float(data.get("sill", 0.0))  # на чём стоит дверь: в трюме - на полу, а стена идёт до киля
	var doors := doors_of(data)
	var walls := []  # доски ложатся ровно до косяков, у дверей узкие
	for q: Array in between(doors, half):
		var many := maxi(1, roundi((float(q[1]) - float(q[0])) / w))
		for k in many:
			walls.append([lerpf(q[0], q[1], (k + 0.5) / many), (float(q[1]) - float(q[0])) / many, false])
	for d: float in doors:
		for k in 3:
			walls.append([d + (k - 1.0) * DOOR.x / 3.0, DOOR.x / 3.0, true])
	for i in walls.size():
		var z := float(walls[i][0])
		w = float(walls[i][1])
		var low := maxf(y0, maxf(rise_at(data, absf(z) + w * 0.4), 0.0))
		s.mark("board:%d" % i)
		var spans := [[low, y1]]
		if walls[i][2]:
			spans = [[base + DOOR.y + 0.12, y1]]
			if base > 0.05:
				spans.append([low if base > y0 else y0, base + 0.12])
		for q: Array in spans:
			if q[1] - q[0] < 0.05:
				continue
			q[1] = minf(q[1], lid(data, absf(z), q[1])) + (0.03 if q[1] >= y1 else 0.0)  # под самую крышу
			if q[1] - q[0] < 0.05:
				continue
			var tone := 0.90 + 0.14 * fmod(i * 0.61 + float(data.x), 1.0)
			# Внахлёст, через одну чуть глубже: сквозь стену не светит.
			var in_ := 0.014 * (i % 2 * 2 - 1)
			var lap := w * 0.5 + (0.02 if walls[i][2] else 0.026)
			_beam(s, PackedVector3Array([Vector3(in_, q[0] - mid, z), Vector3(in_, q[1] - mid, z)]), [Vector3(0, 0, lap), Vector3(0, 0, lap)], [Vector3(0.028, 0, 0), Vector3(0.028, 0, 0)], BOARD * tone, 18.0)
	for y: float in [lerpf(y0, y1, 0.22), lerpf(y0, y1, 0.86)]:
		s.mark("rail")
		var b := breadth(data, y) - 0.10
		for q: Array in between(doors if y < base + DOOR.y + 0.12 else [], b):
			var from := float(q[0]) + (0.05 if float(q[0]) > -b + 0.01 else 0.0)
			var to := float(q[1]) - (0.05 if float(q[1]) < b - 0.01 else 0.0)
			if to - from > 0.1:
				_beam(s, PackedVector3Array([Vector3(0.05, y - mid, from), Vector3(0.05, y - mid, to)]), [Vector3(0.025, 0, 0), Vector3(0.025, 0, 0)], [Vector3(0, 0.06, 0), Vector3(0, 0.06, 0)], DARK, 19.0)
	for j in doors.size():
		var h := DOOR.y - 0.04
		var o := Vector3(0, base + 0.12 - mid, float(doors[j]) - DOOR.x * 0.5)
		var turn := Basis(Vector3.UP, 1.75 if ajar(data, j) else 0.0)
		var hang := o
		if data.has("twin") and j == 1:
			# Вторая створка двойной двери висит на своём косяке и открывается навстречу первой.
			hang = o + Vector3(0, 0, DOOR.x)
			turn = Basis(Vector3.UP, PI - (1.75 if ajar(data, j) else 0.0))
		var torn: bool = (data.get("broke", []) as Array).any(func(k: Variant) -> bool: return int(k) == j)
		if torn:
			# Выбита: висит на нижней петле, одной доски нет.
			turn = turn * Basis(Vector3.RIGHT, 0.13)
			hang += Vector3(0, -0.07, 0)
		# Косяки и притолока: дверь стоит в раме, а не в досках.
		s.mark("jamb:%d" % j)
		for e: float in ([-0.035, DOOR.x + 0.035] if not data.has("twin") else [-0.035] if j == 0 else [DOOR.x + 0.035]):
			_beam(s, PackedVector3Array([o + Vector3(0, -0.12, e), o + Vector3(0, h + 0.05, e)]), [Vector3(0, 0, 0.04), Vector3(0, 0, 0.04)], [Vector3(0.055, 0, 0), Vector3(0.055, 0, 0)], SAPWOOD, 19.0)
		_beam(s, PackedVector3Array([o + Vector3(0, h + 0.05, -0.09), o + Vector3(0, h + 0.05, DOOR.x + 0.09)]), [Vector3(0.06, 0, 0), Vector3(0.06, 0, 0)], [Vector3(0, 0.05, 0), Vector3(0, 0.05, 0)], SAPWOOD, 19.0)
		for k in 4:
			if torn and k == 2:
				continue
			s.mark("door:%d" % (j * 4 + k))
			var z := (k + 0.5) * DOOR.x / 4.0
			var p := hang + turn * Vector3(0, 0, z)
			_beam(s, PackedVector3Array([p, p + Vector3(0, h, 0)]), [turn * Vector3(0, 0, DOOR.x / 8.0 + 0.012), turn * Vector3(0, 0, DOOR.x / 8.0 + 0.012)], [turn * Vector3(0.025, 0, 0), turn * Vector3(0.025, 0, 0)], DARK * (1.0 + 0.10 * (k % 2)), 18.0)
		s.mark("bar")
		for y: float in [0.25, h - 0.25]:
			_beam(s, PackedVector3Array([hang + turn * Vector3(0.035, y, 0.04), hang + turn * Vector3(0.035, y, DOOR.x - 0.05)]), [turn * Vector3(0.015, 0, 0), turn * Vector3(0.015, 0, 0)], [Vector3(0, 0.05, 0), Vector3(0, 0.05, 0)], SAPWOOD, 19.0)
		var bolt := int((data.get("bolt", {}) as Dictionary).get(str(j), 0))
		if bolt != 0 and not ajar(data, j):
			# Засов поперёк двери с той стороны, где его задвинули.
			s.mark("bolt")
			var at := o + Vector3(0.09 * bolt, h * 0.55, 0)
			_beam(s, PackedVector3Array([at + Vector3(0, 0, -0.10), at + Vector3(0, 0, DOOR.x + 0.10)]), [Vector3(0.026, 0, 0), Vector3(0.026, 0, 0)], [Vector3(0, 0.045, 0), Vector3(0, 0.045, 0)], SAPWOOD, 18.0)


## Венец над кормой: золотая дуга, под ней щит с солнцем, по сторонам и сверху фонари. p - дуга от борта до борта.
static func _crest(s: Soup, p: PackedVector3Array) -> void:
	var m := p.size()
	var half := absf(p[0].z)
	var big := clampf(half / 2.4, 0.45, 1.2)
	var base := minf(p[0].y, p[m - 1].y)
	var up := Vector3(-0.2, 1.0, 0).normalized()  # корма откинута назад, венец вместе с ней
	for i in m - 1:
		if i % 2 == 0 and i + 2 < m:
			s.mark("board:%d" % i)
			var a := p[i]
			var b := p[i + 2]
			var top := minf(a.y, b.y) + 0.04
			# Низ щита - одной линией по транцу, верх уходит назад вместе с дугой.
			var c := Vector3(p[0].x + 0.08, base - 0.30, (a.z + b.z) * 0.5)
			tube(s, PackedVector3Array([c, c + up * (top - base + 0.30)]), [Vector3(0, 0, absf(b.z - a.z) * 0.5), Vector3(0, 0, absf(b.z - a.z) * 0.5)], [Vector3(0.06, 0, 0), Vector3(0.06, 0, 0)], TEAL, 18.0, 8, 0.5, 0.4)
	s.mark("gilt")
	var side := []
	var out := []
	for i in m:
		var t := (p[mini(i + 1, m - 1)] - p[maxi(i - 1, 0)]).normalized()
		side.append(t.cross(Vector3.RIGHT).normalized() * 0.15 * big)
		out.append(Vector3(0.15 * big, 0, 0))
	tube(s, p, side, out, GOLD, 16.0, 8, 1.0, 1.0)
	var mid := p[m / 2]
	var sun := Vector3(mid.x - 0.13, lerpf(base, mid.y, 0.48), 0)
	var r := maxf(0.12, (mid.y - base) * 0.30)
	ball(s, sun, Vector3(-0.07, 0, 0), up * r, Vector3(0, 0, r), GOLD, 16.0, 12)
	if not s.far:
		for i in 10:
			var d := up * sin(TAU * i / 10.0) + Vector3.BACK * cos(TAU * i / 10.0)
			ball(s, sun + d * r * 1.42, d * r * 0.34, Vector3(0.05, 0, 0), d.cross(Vector3.RIGHT) * r * 0.15, GOLD, 16.0, 6)
	for q: float in [-0.80, 0.0, 0.80]:
		var foot := p[clampi(roundi((q * 0.5 + 0.5) * (m - 1)), 0, m - 1)]
		var c := foot + Vector3(-0.42 * big, 0.62 * big, 0)
		s.mark("bar")
		tube(s, PackedVector3Array([foot, foot + Vector3(-0.38 * big, 0.10 * big, 0), c + Vector3(0, -0.30 * big, 0)]), [Vector3.BACK * 0.035, Vector3.BACK * 0.035, Vector3.BACK * 0.035], [Vector3(0.0, 0.035, 0), Vector3(0.03, 0.03, 0), Vector3(0.035, 0, 0)], IRON, 16.0, 6, 1.0, 0.0)
		s.mark("gilt")
		lathe(s, c, Vector3.UP * big, [[0.02, -0.34], [0.16, -0.30], [0.20, -0.24], [0.17, -0.20]], GOLD, 16.0, 10)
		lathe(s, c, Vector3.UP * big, [[0.24, 0.20], [0.27, 0.24], [0.22, 0.34], [0.10, 0.44], [0.06, 0.56], [0.01, 0.60]], GOLD, 16.0, 10)
		s.mark("glass")
		lathe(s, c, Vector3.UP * big, [[0.16, -0.21], [0.22, 0.0], [0.23, 0.08], [0.20, 0.22]], Color("ffe3a4"), 16.0, 10)


## Флаг на древке или узкий вымпел на верхушке мачты: волнится к корме. Светлая полоса по полю и золотое солнце у древка.
static func _flag(s: Soup, size: Vector3, data: Dictionary) -> void:
	var long: bool = data.get("long", false)
	tube(s, PackedVector3Array([Vector3(0, -size.y * 0.5 - (0.4 if long else 0.2), 0), Vector3(0, size.y * 0.5 + 0.05, 0)]), [Vector3(0.042, 0, 0), Vector3(0.034, 0, 0)], [Vector3(0, 0, 0.042), Vector3(0, 0, 0.034)], RAIL, 0.0, 6, 1.0, 0.0)
	s.mark("gilt")
	ball(s, Vector3(0, size.y * 0.5 + 0.10, 0), Vector3(0, 0.075, 0), Vector3(0.075, 0, 0), Vector3(0, 0, 0.075), GOLD, 16.0, 8)
	var n := 5 if s.far else 14
	var h := size.y * (0.42 if long else 0.52)
	var at := func(k: float, low: float) -> Vector3:
		var tall := h * (1.0 - 0.72 * k) if long else h
		var y := size.y * 0.5 - 0.03 - k * 0.12 - (h * 0.5 - tall * 0.5 if long else 0.0)
		return Vector3(-size.x * k, y - tall * low, sin(k * 9.0 + low * 0.7) * 0.13 * minf(1.0, k * 3.0) * size.x * 0.5)
	for row: Array in [["cloth", 0.0, 0.52], ["stripe", 0.52, 0.76], ["cloth", 0.76, 1.0]]:
		s.mark(row[0])
		var col := CREAM if row[0] == "stripe" else Color(0.90, 0.86, 0.78)
		var lo: float = row[1]
		var hi: float = row[2]
		for i in n:
			var a := float(i) / n
			var b := float(i + 1) / n
			# Нормали берутся из самой волны, и складки перетекают одна в другую.
			var na := Vector3(0, 1, 0).cross(at.call(a + 0.02, 0.5) - at.call(a - 0.02, 0.5)).normalized()
			var nb := Vector3(0, 1, 0).cross(at.call(b + 0.02, 0.5) - at.call(b - 0.02, 0.5)).normalized()
			var p := [at.call(a, lo), at.call(b, lo), at.call(b, hi), at.call(a, hi)]
			var sa := 0.45 + 0.35 * absf(sin(a * 9.0))
			var sb := 0.45 + 0.35 * absf(sin(b * 9.0))
			for e: float in [-1.0, 1.0]:
				s.band(p, [na * e, nb * e, nb * e, na * e], [sa, sb, sb, sa], col, 0.0, ((p[0] as Vector3) + p[2]) * 0.5)
	if not long:
		s.mark("gilt")
		var c: Vector3 = at.call(0.30, 0.27)
		var f: Vector3 = (at.call(0.34, 0.27) - at.call(0.26, 0.27)).normalized()
		ball(s, c, f.cross(Vector3.UP) * 0.045, f * h * 0.17, Vector3.UP * h * 0.17, GOLD, 16.0, 12)


const ROPE := Color("c9a876")


static func _cord(s: Soup, a: Vector3, b: Vector3, r: float) -> void:
	var x := (b - a).normalized()
	var u := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized() * r
	_beam(s, PackedVector3Array([a, b]), [u, u], [x.cross(u), x.cross(u)], ROPE, 0.0, 3.0)


## Ванты: пять тросов сходятся к мачте, поперёк - выбленки. q - четыре угла: низ слева, низ справа, верх слева, верх справа.
static func _net(s: Soup, data: Dictionary) -> void:
	var q: Array = data.q
	var a := G.vec(q[0])
	var b := G.vec(q[1])
	var c := G.vec(q[2])
	var d := G.vec(q[3])
	var done := float(data.get("done", 1.0))
	var m := int(data.get("n5", 5))
	if data.has("shelf"):
		_shelf(s, a, b, signf(a.z - c.z), m)
	for i in m:
		if i >= ceili(m * minf(1.0, done * 2.0)):
			break
		var lo := a.lerp(b, float(i) / (m - 1))
		var hi := c.lerp(d, float(i) / (m - 1))
		var x := (hi - lo).normalized()
		# Юферсы: нижний на борту, верхний на тросе, между ними тонкий талреп в три нитки.
		_eye(s, lo + x * 0.10, x)
		_eye(s, lo + x * 0.52, x)
		var z := x.cross(Vector3.RIGHT if absf(x.x) < 0.8 else Vector3.BACK).normalized()
		for k: float in [-0.045, 0.0, 0.045]:
			_cord(s, lo + x * 0.12 + z * k, lo + x * 0.50 + z * k, 0.010)
		_cord(s, lo + x * 0.52, hi, 0.030)
	var n := maxi(3, int(a.distance_to(c) / 0.36))
	for i in range(2, n):
		var t := float(i) / n
		if t > clampf(done * 2.0 - 1.0, 0.0, 1.0):
			break
		_cord(s, a.lerp(c, t), b.lerp(d, t), 0.019)


## Руслень: полка за бортом, на ней стоят нижние юферсы. Снизу кницы, а от юферсов вниз по борту - железные вант-путенсы.
static func _shelf(s: Soup, a: Vector3, b: Vector3, side: float, m := 5) -> void:
	var x := (b - a).normalized()
	var from := a - x * 0.20
	var to := b + x * 0.20
	var into := Vector3(0, 0, -side)
	var path := PackedVector3Array()
	var wide := []
	var thick := []
	for i in 5:
		path.append(from.lerp(to, i / 4.0) + into * 0.075 - Vector3(0, 0.02, 0))
		wide.append(Vector3(0, 0, 0.145))
		thick.append(Vector3(0, 0.032, 0))
	tube(s, path, wide, thick, RAIL, 12.0, 8, 0.5, 0.8)
	if s.far:
		return
	for i in m:
		var p := a.lerp(b, float(i) / (m - 1))
		var foot := p + into * (SHELF_IN - 0.015) - Vector3(0, 0.46, 0)
		_beam(s, PackedVector3Array([p + Vector3(0, 0.05, 0), p + into * 0.03 - Vector3(0, 0.09, 0), foot]), [x * 0.016, x * 0.016, x * 0.020], [into * 0.010, into * 0.010, into * 0.010], IRON, 0.0)
		if i % 2 == 0:
			_beam(s, PackedVector3Array([p + into * 0.02 - Vector3(0, 0.05, 0), p + into * (SHELF_IN - 0.02) - Vector3(0, 0.22, 0)]), [x * 0.035, x * 0.035], [Vector3(0, 0.030, 0), Vector3(0, 0.055, 0)], RAIL, 18.0)


const SHELF_IN := 0.20  # от юферса до досок борта


## Юферс: круглая деревянная плашка, через которую набивают ванту.
static func _eye(s: Soup, at: Vector3, x: Vector3) -> void:
	var z := x.cross(Vector3.RIGHT if absf(x.x) < 0.8 else Vector3.BACK).normalized()
	if not s.far:
		ball(s, at, x.cross(z) * 0.050, x * 0.095, z * 0.095, Color("6a4630"), 0.0, 8)


## Верёвка с узлами или трап со ступеньками, свисает вниз от верха детали.
static func _hang(s: Soup, size: Vector3, data: Dictionary) -> void:
	var h := size.y
	var steps: bool = data.get("steps", false)
	for z: float in [-0.2, 0.2] if steps else [0.0]:
		_cord(s, Vector3(0, h * 0.5, z), Vector3(0, -h * 0.5, z), 0.018)
	var n := int(h / 0.34)
	for i in n:
		var y := h * 0.5 - 0.17 - i * 0.34
		if steps:
			_beam(s, PackedVector3Array([Vector3(0, y, -0.25), Vector3(0, y, 0.25)]), [Vector3(0.03, 0, 0), Vector3(0.03, 0, 0)], [Vector3(0, 0.022, 0), Vector3(0, 0.022, 0)], SAPWOOD, 19.0)
		else:
			_beam(s, PackedVector3Array([Vector3(0, y - 0.035, 0), Vector3(0, y + 0.035, 0)]), [Vector3(0.035, 0, 0), Vector3(0.035, 0, 0)], [Vector3(0, 0, 0.035), Vector3(0, 0, 0.035)], ROPE.darkened(0.12), 0.0)


## Перо руля на петлях. Поворачивается за штурвалом отдельным узлом, см. Vehicle.
## Высота румпеля в осях руля: голова баллера поднята над планширем, и румпель идёт поверх транца, а не сквозь него.
static func tiller_at(size: Vector3, data: Dictionary) -> float:
	return float(data.get("top", size.y * 0.5 + 0.20))


static func _rudder(s: Soup, size: Vector3, tiller := false, arm := 0.95, head := 0.7) -> void:
	var h := size.y
	if tiller:
		# Шлюпочный руль: одно перо на двух петлях и румпель внутрь лодки.
		_beam(s, PackedVector3Array([Vector3(-size.x * 0.45, -h * 0.5, 0), Vector3(-size.x * 0.34, h * 0.05, 0), Vector3(-0.09, h * 0.46, 0)]), [Vector3(size.x * 0.45, 0, 0), Vector3(size.x * 0.36, 0, 0), Vector3(0.075, 0, 0)], [Vector3(0, 0, 0.026), Vector3(0, 0, 0.026), Vector3(0, 0, 0.03)], BOARD, 18.0)
		for y: float in [-h * 0.28, h * 0.18]:
			_beam(s, PackedVector3Array([Vector3(0.10, y, 0), Vector3(-size.x * 0.6, y, 0)]), [Vector3(0, 0, 0.034), Vector3(0, 0, 0.034)], [Vector3(0, 0.022, 0), Vector3(0, 0.022, 0)], Color(0.62, 0.50, 0.28), 0.0)
		# Голова баллера с гнездом, в неё вставлен румпель.
		_beam(s, PackedVector3Array([Vector3(-0.10, h * 0.36, 0), Vector3(-0.10, head - 0.02, 0), Vector3(-0.10, head + 0.055, 0)]), [Vector3(0.062, 0, 0), Vector3(0.062, 0, 0), Vector3(0.05, 0, 0)], [Vector3(0, 0, 0.040), Vector3(0, 0, 0.046), Vector3(0, 0, 0.040)], DARK, 18.0)
		_beam(s, PackedVector3Array([Vector3(-0.17, head, 0), Vector3(arm * 0.40, head + 0.03, 0), Vector3(arm, head + 0.02, 0)]), [Vector3(0, 0, 0.032), Vector3(0, 0, 0.027), Vector3(0, 0, 0.020)], [Vector3(0, 0.030, 0), Vector3(0, 0.026, 0), Vector3(0, 0.020, 0)], OAK, 12.0)
		return
	# Перо цельное и толстое: книзу шире, кверху сходится к баллеру.
	tube(s, PackedVector3Array([Vector3(-size.x * 0.50, -h * 0.5, 0), Vector3(-size.x * 0.48, -h * 0.1, 0), Vector3(-size.x * 0.36, h * 0.22, 0), Vector3(-size.x * 0.22, h * 0.46, 0)]), [Vector3(size.x * 0.50, 0, 0), Vector3(size.x * 0.48, 0, 0), Vector3(size.x * 0.36, 0, 0), Vector3(size.x * 0.22, 0, 0)], [Vector3(0, 0, 0.10), Vector3(0, 0, 0.10), Vector3(0, 0, 0.09), Vector3(0, 0, 0.08)], BOARD, 18.0, 8, 0.6, 0.6)
	for y: float in [-h * 0.3, h * 0.24]:
		_beam(s, PackedVector3Array([Vector3(0.10, y, 0), Vector3(-size.x * 0.92, y, 0)]), [Vector3(0, 0, 0.13), Vector3(0, 0, 0.13)], [Vector3(0, 0.055, 0), Vector3(0, 0.055, 0)], IRON, 16.0)
	_beam(s, PackedVector3Array([Vector3(-0.05, -h * 0.5, 0), Vector3(-0.05, h * 0.62, 0)]), [Vector3(0.10, 0, 0), Vector3(0.10, 0, 0)], [Vector3(0, 0, 0.11), Vector3(0, 0, 0.11)], DARK, 18.0)


## Куда лёг каждый камень груды: место середины и полуширина. Камень лежит на днище. Если над грудой пол трюма (lid - высота, выше
## которой камню нельзя), верхние опускаются под него, а те, что между днищем и полом не помещаются, в груду не кладут.
static func heap(data: Dictionary) -> Array:
	var out := []
	var lid := float(data.lid) - float(data.y) - STONE - 0.01 if data.has("lid") else INF
	for i in 5 if data.has("lid") else int(data.get("k", 5)):
		var a := i * 2.4
		var r := 0.17 * sqrt(i + 0.4)
		var z := 0.10 + 0.03 * (i % 3)
		var p := Vector3(cos(a) * r, 0.02 + (0.10 if i < 3 else 0.0), sin(a) * r)
		var rest := -INF
		if data.has("hull"):
			var o := Basis(Vector3.UP, fmod(float(data.x) * 3.7 + float(data.z), TAU)) * p
			rest = rise_at(data.hull, absf(o.z + float(data.z)) + maxf(z, 0.12)) + KEEL.x * 0.5 + STONE - float(data.y)
		if rest > lid:
			continue
		p.y = minf(maxf(p.y, rest), lid)
		out.append([p, z, i])
	return out


## Груды из прежних записей о поле не знают и торчат сквозь него: говорим им, под каким настилом они лежат. parts - детали как в записи.
static func tuck(parts: Array) -> void:
	var low := INF
	for q: Array in parts:
		if q[3].get("form", "") == "deck" and q[3].has("y"):
			low = minf(low, float(q[3].y))
	if low == INF:
		return
	for q: Array in parts:
		if q[3].get("form", "") == "ballast" and not q[3].has("lid") and q[3].has("y") and float(q[3].y) < KEEL.x * 0.5 + low:
			q[3].lid = snappedf(KEEL.x * 0.5 + low - THICK, 0.001)


static func _ballast(s: Soup, data: Dictionary) -> void:
	var all := heap(data)
	if all.is_empty():
		all = [[Vector3(0, float(data.lid) - float(data.y) - STONE - 0.01, 0), 0.10, 0]]  # груда из прежней записи: хоть один камень да есть, у самого киля
	for q: Array in all:
		var p: Vector3 = q[0]
		var z: float = q[1]
		var c := Color(0.58, 0.53, 0.54) * (0.88 + 0.2 * fmod(int(q[2]) * 0.37, 1.0))
		c.a = 1.0
		_beam(s, PackedVector3Array([p - Vector3(0.12, 0, 0.02), p + Vector3(0.12, 0.01, 0.02)]), [Vector3(0, 0, z), Vector3(0, 0, z * 0.8)], [Vector3(0, STONE, 0), Vector3(0, STONE - 0.01, 0)], c, 13.0)


## Мешок в пробоине: та же лепка, что у вещи, в свою коробку. Начало - у подошвы, как у готовых вещей.
static func _bag(s: Soup, size: Vector3) -> void:
	var a: Array = Quarter._lists(G.once("sandbag", func() -> Mesh: return lean(G.mesh("p_sandbag"), 1)))
	var kind: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	for i: int in a[Mesh.ARRAY_INDEX]:
		var p: Vector3 = a[Mesh.ARRAY_VERTEX][i]
		var n := ((a[Mesh.ARRAY_NORMAL][i] as Vector3) / size).normalized()
		s.v.append((p + Vector3(0, 0.5, 0)) * size)
		s.n.append(n)
		s.c.append(a[Mesh.ARRAY_COLOR][i])
		s.uv.append(kind[i])
		if s.ink:
			s.uv2.append(Flora.octa((p.normalized() + n * 0.35).normalized()))


static func to_mesh(s: Soup) -> ArrayMesh:
	var m := ArrayMesh.new()
	if not s.v.is_empty():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(s))
	return m


static func _arrays(s: Soup) -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = s.v
	arr[Mesh.ARRAY_NORMAL] = s.n
	arr[Mesh.ARRAY_COLOR] = s.c
	arr[Mesh.ARRAY_TEX_UV] = s.uv
	if s.uv2.size() == s.v.size():
		arr[Mesh.ARRAY_TEX_UV2] = s.uv2
	return arr


static func mesh(item: String, size: Vector3, data: Dictionary) -> ArrayMesh:
	return to_mesh(soup(item, size, data))


const MANY := 90  # столько новых деталей разом лепит рабочий поток, а не кадр
const AWAY := 55.0  # с какого расстояния судно рисуется простой сеткой


## Свои части судна рисуются сетками покрупнее: сотня досок - один вызов. Рядом подробная, издали простая.
## Палубы большого судна лежат отдельно, см. focus, борт поделён вдоль киля. was: номер киля -> {sign, reach, n: {ярус: [ближний узел,
## дальний, метка, средний]}}.
## part - зовут по одному килю за раз: готово ли судно целиком, скажут отдельно, см. unveil.
static func show(parent: Node3D, was: Dictionary, groups: Dictionary, part := false) -> Dictionary:
	var out := {}
	var wait := false
	for k: int in groups:
		var list: Array = groups[k]
		if list.is_empty():
			continue
		var h := _head(list)
		var base: Transform3D = h[0]
		var sign_: int = h[1]
		var q: Dictionary = was.get(k, {})
		if q.is_empty() or q.sign != sign_:
			if _knead(parent, k, list, base, sign_, q.is_empty()):
				if q.is_empty():
					wait = true
				else:
					out[k] = q  # пока лепится новое, стоит прежнее
				continue
			var key := [parent.get_instance_id(), k]
			var made: Array = _baked.get(key, [])
			_baked.erase(key)
			if q.is_empty():
				q = {"n": {}, "base": base}
			# Лепим заново только те части, где что-то изменилось.
			var by := {} if (q.n as Dictionary).is_empty() else _tiers(list, base)
			var had := {}
			for g: float in q.n:
				if q.base == base:
					had[g] = q.n[g][2]
			var pics: Dictionary = made[1] if made.size() == 2 and made[0] == sign_ else _press(list, base, {}, had, false)
			q.sign = sign_
			q.base = base
			for g: float in q.n.keys():
				if not by.has(g):
					_drop(q.n[g])
					q.n.erase(g)
			for g: float in pics:
				if not q.n.has(g):
					q.n[g] = []
					for i in 2:
						var n := MeshInstance3D.new()
						n.material_override = G.mat("solid:ship" if parent is Vehicle else "solid")
						Shade.cast(n, i == 1)
						parent.add_child(n)
						q.n[g].append(n)
					q.n[g].append(0)
					q.n[g].append(null)
					q.n[g].append(-1)  # какая ступень видна, см. focus
				for i in 2:
					var n: MeshInstance3D = q.n[g][i]
					n.mesh = pics[g][i]
					n.transform = base
				q.n[g][2] = pics[g][2]
				if pics[g][3]:
					if q.n[g][3] == null:
						q.n[g][3] = MeshInstance3D.new()
						q.n[g][3].material_override = G.mat("solid:ship" if parent is Vehicle else "solid")
						Shade.cast(q.n[g][3], false)
						q.n[g][4] = -1
						parent.add_child(q.n[g][3])
					q.n[g][3].mesh = pics[g][3]
					q.n[g][3].transform = base
				if pics[g].size() > 4:
					_refine(q.n[g][0], pics[g][4])
					_refine(q.n[g][1], pics[g][6], true)
					if pics[g][5]:
						_refine(q.n[g][3], pics[g][5], true)
			# Маленькая лодка упрощается раньше большого судна.
			var box := AABB()
			for g: float in q.n:
				var one := (q.n[g][1] as MeshInstance3D).get_aabb()
				box = one if box.size == Vector3.ZERO else box.merge(one)
			q.reach = clampf(box.size.length() * 1.6, 18.0, AWAY)
		out[k] = q
	for k: int in was:
		if not out.has(k):
			for g: float in was[k].n:
				_drop(was[k].n[g])
	if parent.is_inside_tree():
		var cam := parent.get_viewport().get_camera_3d()
		if cam:
			focus(out, parent.global_transform.affine_inverse() * cam.global_position)
	if not wait and not part:
		unveil(parent)
	return out


## Всё слеплено и стоит: теперь судно можно показать.
static func unveil(parent: Node3D) -> void:
	if parent.has_meta("raw"):
		parent.remove_meta("raw")
		parent.visible = true


## От скольких до скольких метров видна сетка, 0 - без предела. Туда и обратно ступени сменяются на разных расстояниях: у самой границы,
## на качке, вид судна не мигает.
static func ranged(n: GeometryInstance3D, from: float, to: float) -> void:
	# Ступени чуть заходят одна на другую: у только что появившегося судна спрятано всё, и в зазоре между ступенями не показалась бы
	# ни одна - в борту зияла бы дыра.
	n.visibility_range_begin = from * (1.0 - HOLD)
	n.visibility_range_begin_margin = from * HOLD
	n.visibility_range_end = to * (1.0 + HOLD)
	n.visibility_range_end_margin = to * HOLD


const HOLD := 0.035  # насколько вид держится за своим порогом


static func _drop(q: Array) -> void:
	for i in [0, 1, 3]:
		if q[i]:
			(q[i] as Node).queue_free()


## Выбрать каждой части вид по расстоянию: подробный, средний или простой, всегда ровно один. Дальностью показа движка этого не сделать:
## у только что появившейся сетки он вблизи порога прячет обе ступени, и в борту зияет дыра, а внахлёст две ступени рябят.
## Подробно лежит только та палуба, на которой стоим, которая под ней видна в люк, и та, что над головой. eye - глаза в осях хозяина.
static func focus(was: Dictionary, eye: Vector3) -> void:
	for k: int in was:
		var q: Dictionary = was[k]
		var at := (q.base as Transform3D).affine_inverse() * eye
		for g: float in q.n:
			var n: Array = q.n[g]
			var box := (n[0] as MeshInstance3D).get_aabb()
			var d := at.distance_to(box.get_center())
			var had: int = n[4]
			# Туда и обратно виды сменяются на разных расстояниях: у самой границы, на качке, судно не мигает.
			var step := 0
			if d > float(q.reach) * (1.0 + HOLD if had != 1 else 1.0 - HOLD):
				step = 1
			elif n[3] and d > CLOSE * (1.0 + HOLD if had == 0 else 1.0 - HOLD):
				step = 3
			if g > SHELL and q.n.size() > 1 and not (at.y > box.position.y - 2.8 and at.y < box.end.y + 4.8):  # ось киля не всегда на высоте палубы, меряем по ней самой
				step = 1
			if step == had:
				continue
			n[4] = step
			for i: int in [0, 1, 3]:
				if n[i]:
					(n[i] as MeshInstance3D).layers = (1 if i == step else 0) | (Shade.LAYER if i == 1 else 0)


const SHELL := -99.0  # всё, кроме палуб: сам борт с перилами; у большого судна делится вдоль киля, ниже по числу
const BAY := 7.0  # длина такой части
const CLOSE := 9.0  # до середины части ближе - самая подробная сетка, дальше до AWAY - средняя


## Что в какой сетке: ярус -> детали.
static func _tiers(list: Array, base: Transform3D) -> Dictionary:
	var big := list.filter(func(p: Build.Piece) -> bool: return p.data.form == "deck").size() > 60
	var inv := base.affine_inverse()
	var by := {}
	for p: Build.Piece in list:
		if p.data.form == "boat":
			continue  # у висящей шлюпки свои сетки, см. Boats: в корпусе от неё остался бы пустой кусок
		var g := SHELL
		if big:
			g = snappedf(float(p.data.get("y", 0.0)), 0.5) if p.data.form == "deck" else SHELL - 10.0 - floorf((inv * p.xf.origin).x / BAY)
		(by.get_or_add(g, []) as Array).append(p)
	return by


## Сетки судна по ярусам: ярус -> [подробная, простая, метка, средняя у частей борта большого судна]. had - метки того, что уже слеплено
## и не изменилось. weld - сразу срастить общие вершины: в потоке это можно, а посреди кадра нет, тогда в конце лежат заготовки. Простая и средняя - со ступенями для дали.
static func _press(list: Array, base: Transform3D, ready := {}, had := {}, weld := true) -> Dictionary:
	var by := _tiers(list, base)
	var clad := _clad(list)
	var out := {}
	for g: float in by:
		var sign_ := _mark(by[g])
		if had.get(g, 0) != sign_:
			var near := _gather(by[g], base, 0, ready)
			var mid: Soup = _gather(by[g], base, 2, ready) if g < SHELL else null
			var away := _gather(by[g], base, 1, ready, clad)
			out[g] = [_welded(near), stepped(away), sign_, stepped(mid) if mid else null] if weld else [to_mesh(near), to_mesh(away), sign_, to_mesh(mid) if mid else null, near, mid, away]
	return out


## Соседние грани делят вершины: видеочипу их считать втрое меньше.
static func _welded(s: Soup) -> ArrayMesh:
	if s.v.is_empty():
		return ArrayMesh.new()
	var st := SurfaceTool.new()
	st.create_from_arrays(_arrays(s))
	st.index()
	return st.commit()


## Поправленная посреди игры часть срастается в потоке, чтобы удар молотка не ронял кадр. steps - с упрощёнными ступенями для дали.
static func _refine(n: MeshInstance3D, s: Soup, steps := false) -> void:
	if s.v.size() < 600:
		return
	var id := n.get_instance_id()
	var was := n.mesh
	G.job(func() -> void:
		var m := stepped(s) if steps else _welded(s)
		(func() -> void:
			var q: Variant = instance_from_id(id)
			if q != null and (q as MeshInstance3D).mesh == was:
				q.mesh = m).call_deferred())


## Та же сетка с упрощёнными ступенями: для отдельных вещей, у которых видеочип сам выберет, сколько граней нужно.
static func stepped(s: Soup) -> ArrayMesh:
	if s.v.is_empty():
		return ArrayMesh.new()
	var st := SurfaceTool.new()
	st.create_from_arrays(_arrays(s))
	st.index()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	return steps(im)


## Грубые ступени для взгляда поодаль. Упрощатель, стягивая тонкое и двустороннее, выворачивает грани: у блока на парусе и у поручня
## на них приходилась пятая часть поверхности, и сквозь вещь было видно. Такую грань переворачиваем лицом туда, куда смотрят её нормали.
## near - ближняя ступень по частям сетки, если она своя, а не та, с которой начинает упрощатель; size - с какой погрешности её сменять.
## Ступени мельче этой не нужны: в них ближней уже нет, и она пропадала бы раньше срока.
static func steps(im: ImporterMesh, near: Array[PackedInt32Array] = [], size := 0.0) -> ArrayMesh:
	im.generate_lods(60.0, -1.0, [])
	var out := ArrayMesh.new()
	for s in im.get_surface_count():
		var arr := im.get_surface_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var own: bool = s < near.size() and not near[s].is_empty()
		var lods := {size: arr[Mesh.ARRAY_INDEX]} if own else {}
		for l in im.get_surface_lod_count(s):
			var idx := im.get_surface_lod_indices(s, l)
			if not n.is_empty():
				for i in range(0, idx.size(), 3):
					var a := idx[i]
					var b := idx[i + 1]
					var c := idx[i + 2]
					if (v[c] - v[a]).cross(v[b] - v[a]).dot(n[a] + n[b] + n[c]) < 0.0:
						idx[i + 1] = c
						idx[i + 2] = b
			lods[maxf(im.get_surface_lod_size(s, l), size) if own else im.get_surface_lod_size(s, l)] = idx
		if own:
			arr[Mesh.ARRAY_INDEX] = near[s]
		out.add_surface_from_arrays(im.get_surface_primitive_type(s), arr, [], lods, im.get_surface_format(s))
		if im.get_surface_material(s) != null:
			out.surface_set_material(s, im.get_surface_material(s))
	return out


## Готовая ступень модели отдельной сеткой: вещам, которых на судне десятки, полная подробность ни к чему, а сами ступени в общей
## сетке на полсотни мест включаются по самому ближнему.
static func lean(m: ArrayMesh, step: int) -> ArrayMesh:
	Laps.asked(&"ступень вещи")
	var d := RenderingServer.mesh_get_surface(m.get_rid(), 0)
	var l: Array = d.get("lods", [])
	if l.is_empty():
		return m
	var raw: PackedByteArray = l[mini(step, l.size()) - 1].index_data
	var arr := m.surface_get_arrays(0)
	var idx := PackedInt32Array()
	if (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() <= 65536:
		idx.resize(raw.size() / 2)
		for i in idx.size():
			idx[i] = raw.decode_u16(i * 2)
	else:
		idx = raw.to_int32_array()
	arr[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


static var _moulds: Dictionary = {}  # готовые сетки одинаковых деталей: суда одного чертежа не лепятся дважды


## Подробная и простая сетки детали. У судов одного чертежа они общие - и памяти, и времени уходит втрое меньше.
static func _cast(item: String, size: Vector3, data: Dictionary, afloat: bool) -> Array:
	var key := _stamp(item, size, data, afloat)
	var had := _mould(key)
	if not had.is_empty():
		return had
	var out := [soup(item, size, data, afloat, false), soup(item, size, data, afloat, true)]
	_lock.lock()
	if _moulds.size() > 6000:
		_moulds.clear()
	_moulds[key] = out
	_lock.unlock()
	return out


## Средняя сетка детали: нужна только большим судам, поэтому лепится отдельно.
static func _half(p: Build.Piece) -> Soup:
	var key := _stamp(p.item, p.size, p.data, p.v != null)
	key.append(true)
	var had := _mould(key)
	if had.is_empty():
		had = [soup(p.item, p.size, p.data, p.v != null, false, true)]
		_lock.lock()
		_moulds[key] = had
		_lock.unlock()
	return had[0]


## Ключ целиком, а не одно число от него: на тысячах деталей линейного корабля числа совпадали, и доска получала чужую сетку.
static func _stamp(item: String, size: Vector3, data: Dictionary, afloat: bool) -> Array:
	var d := data.duplicate()
	for k: String in ["keel", "rid", "ver", "hp", "rot", "sea", "scaf", "key", "lv", "n", "tie"] if data.form == "scaf" else ["keel", "rid", "ver", "hp", "rot", "sea"]:
		d.erase(k)
	if afloat and data.form == "port" and not data.has("pane"):
		d.erase("open")
	return [item, size, d.hash(), str(data.form), d.size(), afloat and data.form in ["keel", "port"]]


static func _mould(key: Array) -> Array:
	_lock.lock()
	var had: Variant = _moulds.get(key)
	_lock.unlock()
	return had if had != null else []


static var _baked: Dictionary = {}  # слепленное в потоке: [метка, сетки по ярусам]
static var _kneading: Dictionary = {}  # какие кили сейчас лепятся в потоке


## Большое судно с нуля - это тысяча досок. Их сетки готовит рабочий поток, и судно появляется, когда всё готово, без рывка.
static func _knead(parent: Node3D, k: int, list: Array, base: Transform3D, sign_: int, first: bool) -> bool:
	var key := [parent.get_instance_id(), k]
	if _kneading.has(key):
		return true
	var need: Array = []
	for p: Build.Piece in list:
		if p.view == null:
			var had := _mould(_stamp(p.item, p.size, p.data, p.v != null))
			if had.is_empty():
				need.append([p, p.item, p.size, p.data.duplicate(true), p.v != null])
			else:
				p.view = had[0]
				p.away = had[1]
	# На экране загрузки спешить некуда: там всё лепится сразу.
	if need.size() < MANY or G.player == null or not G.player.active:
		return false
	_kneading[key] = true
	if parent is Vehicle and first and parent.visible and (parent as Vehicle).guise == null:
		# Голые мачты без корпуса не показываем: судно появится целиком.
		parent.visible = false
		parent.set_meta("raw", true)
	var id := parent.get_instance_id()
	# Лепим по снимку: деталь, которую тем временем перекрасят или подрубят, рабочему потоку читать нельзя.
	var fresh := {}
	for q: Array in need:
		fresh[q[0]] = q[3]
	var all := []
	for p: Build.Piece in list:
		var s := Build.Piece.new()
		s.item = p.item
		s.xf = p.xf
		s.size = p.size
		s.fix = p.fix
		s.data = fresh[p] if fresh.has(p) else p.data.duplicate()
		s.v = p.v
		s.view = p.view
		s.away = p.away
		s.set_meta("of", p.get_instance_id())
		if fresh.has(p):
			fresh[p] = s
		all.append(s)
	var at := (parent as Node3D).to_global((all[0] as Build.Piece).xf.origin) if parent.is_inside_tree() else Vector3.INF
	knead_all([[all, base]], func(got: Array) -> void:
		_kneading.erase(key)
		var n: Variant = instance_from_id(id)
		if n == null:
			return  # судна уже нет
		_baked[key] = [sign_, got[0]]
		for i in need.size():
			var p: Build.Piece = need[i][0]
			# Пока лепили, деталь могли перекрасить или подрубить.
			if p.view == null and int(p.data.get("ver", 0)) == int(need[i][3].get("ver", 0)):
				p.view = fresh[p].view
				p.away = fresh[p].away
		if n is Vehicle:
			(n as Vehicle)._dirty = true
		elif n is Build:
			(n as Build).touch_region(need[0][0]), at)
	return true


const CHUNK := 40  # столько деталей - один кусок работы, на телефоне это сотая доля секунды


## Слепить сетки этих деталей по кускам, чтобы судно лепили все свободные потоки, а не один полминуты. groups: [[детали, оси киля]...], детали
## никто больше не трогает. done в главном потоке получает по каждой: ярус -> [подробная, простая, метка, средняя], как _press.
static func knead_all(groups: Array, done: Callable, at := Vector3.INF) -> void:
	var chunks: Array[Callable] = []
	for q: Array in groups:
		for i in range(0, (q[0] as Array).size(), CHUNK):
			var few: Array = q[0].slice(i, i + CHUNK)
			chunks.append(func() -> void:
				for p: Build.Piece in few:
					var two := _cast(p.item, p.size, p.data, p.v != null)
					p.view = two[0]
					p.away = two[1])
	G.batch(chunks, func(_got: Array) -> void:
		G.job(func() -> void:
			var tasks := []  # [какая группа, ярус, вид, дело]
			var out: Array[Dictionary] = []
			for i in groups.size():
				var by := _tiers(groups[i][0], groups[i][1])
				var clad := _clad(groups[i][0])
				out.append({})
				for g: float in by:
					out[i][g] = [null, null, _mark(by[g]), null]
					tasks.append([i, g, 0, func() -> ArrayMesh: return _welded(_gather(by[g], groups[i][1], 0, DONE))])
					tasks.append([i, g, 1, func() -> ArrayMesh: return stepped(_gather(by[g], groups[i][1], 1, DONE, clad))])
					if g < SHELL:
						tasks.append([i, g, 3, func() -> ArrayMesh: return stepped(_gather(by[g], groups[i][1], 2, DONE))])
			(func() -> void:
				G.batch(tasks.map(func(t: Array) -> Callable: return t[3]), func(got: Array) -> void:
					for j in tasks.size():
						out[tasks[j][0]][tasks[j][1]][tasks[j][2]] = got[j]
					done.call(out), at)).call_deferred(), false, at), at)


const DONE: Dictionary = {0: 0}  # у всех деталей сетки уже есть: см. ready в _gather


static func _mark(list: Array) -> int:
	return hash(list.map(func(p: Build.Piece) -> Array: return [p.get_meta("of", 0) if p.has_meta("of") else p.get_instance_id(), p.data.get("ver", 0)]))


## Обшито ли судно: под обшивкой и палубой шпангоутов издали не видно.
static func _clad(list: Array) -> bool:
	var skins := list.filter(func(p: Build.Piece) -> bool: return p.data.form == "skin").size()
	return skins > list.filter(func(p: Build.Piece) -> bool: return p.data.form == "rib").size() * 6


## Что лепить у судна, пока его нет в мире: [[ключ в _baked, метка], [детали, оси киля]] на каждый киль.
static func hulls(v: Vehicle) -> Array:
	var groups := {}
	for p in v.parts:
		if Rig.soft(p) or p.fix in ["lashed", "sling"] or not of(p.data) or p.data.form == "rudder":
			continue
		(groups.get_or_add(int(p.data.get("keel", p.data.get("rid", 0))), []) as Array).append(p)
	var out := []
	for k: int in groups:
		var h := _head(groups[k])
		out.append([[[v.get_instance_id(), k], h[1]], [groups[k], h[0]]])
	return out


## Слепить всё судно заранее, пока его нет в мире (в рабочем потоке): show возьмёт готовое. Возвращает, что положить в _baked.
static func prepare(v: Vehicle) -> Dictionary:
	var out := {}
	for q: Array in hulls(v):
		var list: Array = q[1][0]
		for p: Build.Piece in list:
			var two := _cast(p.item, p.size, p.data, true)
			p.view = two[0]
			p.away = two[1]
		out[q[0][0]] = [q[0][1], _press(list, q[1][1])]
	return out


## Оси киля этой кучи деталей и метка её состояния.
static func _head(list: Array) -> Array:
	var base: Transform3D = (list[0] as Build.Piece).xf
	var rank := 0  # киль главнее, без него ведёт первый шпангоут
	var ids := PackedInt64Array()
	for p: Build.Piece in list:
		var form: String = p.data.form
		var r := 2 if form == "keel" else 1 if form == "rib" else 0
		if r > rank:
			rank = r
			base = p.xf
		ids.append(p.get_instance_id())
		ids.append(int(p.data.get("ver", 0)))
	return [base, hash(ids)]


## how: 0 - подробно, 1 - просто, 2 - средне.
static func _gather(list: Array, base: Transform3D, how: int, ready := {}, clad := false) -> Soup:
	var far := how == 1
	var inv := base.affine_inverse()
	var all := Soup.new()
	for p: Build.Piece in list:
		if far and clad and p.data.form in ["rib", "ballast", "bag", "bulk", "inner"]:
			continue
		var s: Soup = ready[p][1 if far else 0] if ready.has(p) else p.away if far else p.view
		if s == null or p.data.form == "keel" and ready.is_empty():
			var two := _cast(p.item, p.size, p.data, p.v != null)
			p.view = two[0]
			p.away = two[1]
			s = two[1 if far else 0]
		if how == 2:
			s = _half(p)
		var t := inv * p.xf
		var turned := t.basis.is_equal_approx(Basis.IDENTITY)
		all.v.append_array(t * s.v)
		all.n.append_array(s.n if turned else Transform3D(t.basis, Vector3.ZERO) * s.n)
		all.c.append_array(s.c)
		if turned:
			all.uv.append_array(s.uv)
		else:
			# Деталь повёрнута относительно киля - вместе с ней поворачиваются и волокна.
			var u := s.uv.duplicate()
			var to := {12.0: along(t.basis.x), 18.0: along(t.basis.y), 19.0: along(t.basis.z)}
			for i in u.size():
				if to.has(u[i].x):
					u[i].x = to[u[i].x]
			all.uv.append_array(u)
		all.uv2.append_array(s.uv2 if turned or not all.ink else _turned(s.uv2, t.basis))
	return all


static func _turned(a: PackedVector2Array, b: Basis) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(a.size())
	for i in a.size():
		var q := a[i] * 2.0 - Vector2.ONE
		var y := 1.0 - absf(q.x) - absf(q.y)
		var r := Vector2(q.x, q.y)
		if y < 0.0:
			r = Vector2((1.0 - absf(q.y)) * (1.0 if q.x >= 0.0 else -1.0), (1.0 - absf(q.x)) * (1.0 if q.y >= 0.0 else -1.0))
		out[i] = Flora.octa(b * Vector3(r.x, y, r.y))
	return out


# --- столкновения


static func shapes(p: Build.Piece) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	match str(p.data.form):
		"keel":
			var path := stem(p.data, p.size.x)
			for i: Array in [[0, 2], [2, 3], [3, 4], [4, 6], [6, 8], [8, path.size() - 1]]:
				out.append(_hull_of(path[i[0]], path[i[1]], Vector3(0, 0, KEEL.y * 0.5), Vector3(KEEL.x * 0.5, 0, 0) if absf(path[i[1]].y - path[i[0]].y) > 0.2 else Vector3(0, KEEL.x * 0.5, 0)))
			var low := deep(p.data, p.size.x)
			if low > 0.0:
				var y := -KEEL.x * 0.5 - low * 0.5
				out.append(_hull_of(Vector3(-p.size.x * 0.5, y, 0), Vector3(p.size.x * 0.5 - 0.2, y, 0), Vector3(0, 0, KEEL.y * 0.42), Vector3(0, low * 0.5, 0)))
		"rib":
			for k in 2:
				var a := arm(p.data, k == 1, reach(p.data, k))
				for i in range(0, a.size() - 1, 2):
					var b := a[mini(i + 2, a.size() - 1)]
					var t := (b - a[i]).normalized()
					var nin := Vector2(-t.y, t.x) * (1.0 if k == 1 else -1.0)
					var o := Vector3(0, nin.y, nin.x) * RIB.y * 0.5
					var tilt: bool = p.data.has("lean")
					out.append(_hull_of(Vector3(fore(p.data, a[i].y) if tilt else 0.0, a[i].y - p.size.y * 0.5, a[i].x) + o, Vector3(fore(p.data, b.y) if tilt else 0.0, b.y - p.size.y * 0.5, b.x) + o, Vector3(RIB.x * 0.5, 0, 0), o))
		"bulk":
			var half := p.size.z * 0.5
			var mid := (float(p.data.y0) + float(p.data.y1)) * 0.5
			var doors := doors_of(p.data)
			for q: Array in between(doors if not doors.is_empty() else [], half):
				# Кусок через ось судна делят пополам: дно там вогнуто, одной выпуклой фигурой его не взять.
				for g: Array in ([[q[0], 0.0], [0.0, q[1]]] if float(q[0]) < -0.02 and float(q[1]) > 0.02 else [q]):
					var pts := PackedVector3Array()
					for x: float in [-0.04, 0.04]:
						for k in 6:
							var z := lerpf(g[0], g[1], k / 5.0)
							pts.append(Vector3(x, maxf(float(p.data.y0), rise_at(p.data, absf(z))) - mid, z))
						pts.append(Vector3(x, float(p.data.y1) - mid, g[0]))
						pts.append(Vector3(x, float(p.data.y1) - mid, g[1]))
					var c := ConvexPolygonShape3D.new()
					c.points = pts
					out.append(c)
			for j in doors.size():
				var top := float(p.data.y1) - mid
				var sill := float(p.data.y0) + float(p.data.get("sill", 0.0)) + DOOR.y + 0.12 - mid
				if top - sill > 0.05:
					out.append(_hull_of(Vector3(0, sill, float(doors[j])), Vector3(0, top, float(doors[j])), Vector3(0.04, 0, 0), Vector3(0, 0, DOOR.x * 0.5)))
				var o := Vector3(0, float(p.data.y0) + float(p.data.get("sill", 0.0)) + 0.12 - mid, float(doors[j]) - DOOR.x * 0.5)
				var turn := Basis(Vector3.UP, 1.75 if ajar(p.data, j) else 0.0)
				if p.data.has("twin") and j == 1:
					o.z += DOOR.x
					turn = Basis(Vector3.UP, PI - (1.75 if ajar(p.data, j) else 0.0))
				var c := o + turn * Vector3(0, 0, DOOR.x * 0.5)
				out.append(_hull_of(c, c + Vector3(0, DOOR.y, 0), turn * Vector3(0.03, 0, 0), turn * Vector3(0, 0, DOOR.x * 0.5)))
		"nest":
			out = Fittings.nest_shapes()
		"balcony":
			out = Balcony.shapes(p.data)
		"turret":
			out = Turret.shapes(p.data)
		"leaf":
			out.append(Balcony.leaf(p.data))
		"scaf":
			out = Scaffold.shapes(p.size, p.data)
		"mech":
			out = Machine.shapes(p.data)
		"joinery":
			out = Builtin.shapes(p.size, p.data)
		"coam":
			out = Hatch.shapes(p.size, p.data)
		"net", "hang", "flag", "cap", "oars", "lock", "chart", "steps", "stern":
			pass  # по ним лезут, а не упираются
		"skid", "boat":
			out = Boats.solids(p)
		"kit":
			for q: Array in Wherry.solid(p.data):
				out.append(_hull_of((q[0] as Vector3) - Vector3(0, 0, q[1].z), (q[0] as Vector3) + Vector3(0, 0, q[1].z), Vector3(q[1].x, 0, 0), Vector3(0, q[1].y, 0)))
		"thwart" when p.data.has("leg"):
			for e: float in [-1.0, 1.0]:
				var z := Vector2(Rowing.brink(p.data), float(p.data.half))
				out.append(_hull_of(Vector3(0, -float(p.data.leg) * 0.5, z.x * e), Vector3(0, -float(p.data.leg) * 0.5, z.y * e), Vector3(Rowing.SPAN, 0, 0), Vector3(0, float(p.data.leg) * 0.5, 0)))
		"bag":
			out.append(_hull_of(Vector3(-p.size.x * 0.5, p.size.y * 0.5, 0), Vector3(p.size.x * 0.5, p.size.y * 0.5, 0), Vector3(0, p.size.y * 0.5, 0), Vector3(0, 0, p.size.z * 0.5)))  # начало у подошвы, см. _bag
		"rudder", "ballast", "grate", "slipway", "figure", "galley", "thwart":
			if p.data.has("head"):
				out = Bowwork.shapes(p.data.head)
			var b := BoxShape3D.new()
			b.size = p.size
			if p.data.form == "rudder":
				var c := ConvexPolygonShape3D.new()
				c.points = PackedVector3Array([Vector3(0.05, -p.size.y * 0.5, 0.05), Vector3(0.05, p.size.y * 0.5, 0.05), Vector3(-p.size.x, -p.size.y * 0.4, 0.05), Vector3(-p.size.x, p.size.y * 0.3, 0.05), Vector3(0.05, -p.size.y * 0.5, -0.05), Vector3(0.05, p.size.y * 0.5, -0.05), Vector3(-p.size.x, -p.size.y * 0.4, -0.05), Vector3(-p.size.x, p.size.y * 0.3, -0.05)])
				out.append(c)
				if p.data.get("tiller", false):
					out.append(_hull_of(Vector3(-0.05, tiller_at(p.size, p.data), 0), Vector3(float(p.data.get("arm", 0.95)) - 0.05, tiller_at(p.size, p.data) + 0.02, 0), Vector3(0, 0.045, 0), Vector3(0, 0, 0.045)))  # румпель: за него берутся
			else:
				out.append(b)
		"skin", "deck", "inner", "trim", "port":
			var e: Array = p.data.e
			if p.data.get("open", false):
				if p.data.form == "port" and not p.data.has("pane"):
					# Проём свободен, но за раму и поднятую крышку можно взяться.
					var h := Battery.hinge(p.data)
					var x: Vector3 = h.x
					var up: Vector3 = h.up
					var lo: Vector3 = h.top - up * float(h.tall)
					var far := x * float(h.wide)
					var thick := Vector3(0, 0.06, 0)
					out.append(_hull_of(lo, lo + far, up * 0.05, thick))
					for a: Vector3 in [Vector3.ZERO, far]:
						out.append(_hull_of(lo + a, (h.top as Vector3) + a, x * 0.05, thick))
					var t := p.xf.affine_inverse() * Battery.hung(p, 1.0)
					out.append(_hull_of(t * Vector3(0, 0, -0.02), t * Vector3(0, 0, -Battery.LID.y), t.basis * Vector3(Battery.LID.x * 0.5, 0, 0), t.basis * Vector3(0, 0.04, 0)))
				return out
			if p.data.has("arc"):
				# Гнутая дугой: выпуклая оболочка целиком закрыла бы место за ней, поэтому кусками.
				var n := e.size() / 6
				for i in range(0, n - 1, 2):
					var k := mini(i + 2, n - 1)
					var v := PackedVector3Array()
					for j: int in [i, mini(i + 1, n - 1), k]:
						for h in 2:
							var q := Vector3(e[j * 6 + h * 3], e[j * 6 + h * 3 + 1], e[j * 6 + h * 3 + 2])
							v.append(q + Vector3(0, THICK * 0.5, 0))
							v.append(q - Vector3(0, THICK * 0.5, 0))
					var c := ConvexPolygonShape3D.new()
					c.points = v
					out.append(c)
				return out
			var pts := PackedVector3Array()
			for i in e.size() / 3:
				var q := Vector3(e[i * 3], e[i * 3 + 1], e[i * 3 + 2])
				pts.append(q + Vector3(0, THICK * 0.5, 0))
				pts.append(q - Vector3(0, THICK * 0.5, 0))
			var c := ConvexPolygonShape3D.new()
			c.points = pts
			out.append(c)
	return out


static func _hull_of(a: Vector3, b: Vector3, x: Vector3, y: Vector3) -> ConvexPolygonShape3D:
	var c := ConvexPolygonShape3D.new()
	c.points = PackedVector3Array([a + x + y, a - x + y, a + x - y, a - x - y, b + x + y, b - x + y, b + x - y, b - x - y])
	return c


## Сколько в детали дерева, м3.
const ODD := {"bag": 1, "balcony": 1, "ballast": 1, "bulk": 1, "cap": 1, "chart": 1, "coam": 1, "figure": 1, "flag": 1, "galley": 1, "grate": 1, "hang": 1, "keel": 1, "leaf": 1, "lock": 1, "mech": 1, "nest": 1, "net": 1, "oars": 1, "rib": 1, "rudder": 1, "scaf": 1, "slipway": 1, "steps": 1, "turret": 1}  # у кого объём свой, остальное - доски


static func volume(size: Vector3, data: Dictionary) -> float:
	if not ODD.has(str(data.form)):
		return size.x * size.z * THICK
	match str(data.form):
		"keel":
			return (size.x + float(data.get("rise", 1.0)) * 2.2) * KEEL.x * KEEL.y
		"rib":
			return (float(data.w) * 2.0 + float(data.top[0]) + float(data.top[1])) * RIB.x * RIB.y
		"net", "hang", "flag", "cap", "oars", "lock", "chart", "kit", "stern":
			return 0.01
		"coam", "steps":
			return 0.03
		"skid":
			return 0.15
		"boat":
			return size.x * size.y * size.z * 0.045
		"bulk":
			return size.y * size.z * 0.75 * THICK
		"rudder":
			return size.x * size.y * 0.09
		"ballast":
			return 0.04 * float(data.get("k", 5))  # 60 кг на камень
		"bag":
			return 0.8
		"grate":
			return 0.0714 * size.x * size.z  # 24 кг люка по площади
		"figure", "nest", "joinery":
			return 0.12
		"slipway":
			return 0.7
		"galley", "leaf", "mech":
			return 0.12
		"balcony", "turret":
			return 0.02 * float(data.get("n", 4))
		"scaf":
			return 0.012 * float(data.get("n", 1))
	return size.x * size.z * THICK
