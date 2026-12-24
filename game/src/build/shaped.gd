class_name Shaped
## Детали судна, у которых форма своя: киль со штевнями, шпангоут, гнутая доска. Их сетка и столкновения считаются
## по размерам. Оси общие: x - вдоль киля к носу, y - вверх, z - к борту.
## data.form: keel, rib, skin (доска обшивки), deck (доска палубы), inner (обшивка изнутри), trim (накладная доска),
## port (пушечный люк), bulk (переборка), net (ванты с выбленками), hang (верёвка или трап за борт), rudder (руль),
## ballast (камни у киля), bag (мешок с песком в пробоине).

const THICK := 0.055
const RIB := Vector2(0.17, 0.20)  # вдоль киля и вглубь борта
const KEEL := Vector2(0.30, 0.24)  # высота и ширина
const CUTS := 24
const SAPWOOD := Color(0.850, 0.660, 0.410)
const BOARD := Color(0.930, 0.725, 0.450)
const DARK := Color(0.541, 0.380, 0.248)
const BARK := Color(0.557, 0.364, 0.214)

static var _curves: Dictionary = {}


static func of(data: Dictionary) -> bool:
	return data.has("form")


# --- обводы


## Обвод шпангоута: CUTS + 1 точка (к борту, вверх) через равные куски дуги, доли поясов общие для всех станций.
## m - число у судов старых миров (1 - клин, 3 - почти короб) или список [подъём днища, крутизна скулы, завал борта внутрь,
## поджатость у киля, высота самого широкого места долей борта, завал надстройки]. Середина - подкова: почти плоское днище,
## крутая скула, борт чуть внутрь. Нос - круглый и полный. Корма внизу поджата к старнпосту, а выше раскрыта в транец.
static func curve(w: float, h: float, m: Variant) -> PackedVector2Array:
	var key: Variant = Vector3(w, h, m) if not m is Array else [w, h, m]
	if _curves.has(key):
		return _curves[key]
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
	if _curves.size() > 400:
		_curves.clear()
	_curves[key] = out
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
	if not st.m is Array or y <= float(st.h):
		return w
	var top := w * (1.0 - float(st.m[2]))
	return maxf(top * 0.45, top * (1.0 - float(st.m[5]) * (y - float(st.h)) / maxf(float(st.h), 0.4)))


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
	var p: Vector2
	if v <= n:
		var c := curve(st.w, st.h, st.m)
		var f := clampf(v / n, 0.0, 1.0) * CUTS
		var i := mini(int(f), CUTS - 1)
		p = c[i].lerp(c[i + 1], f - i)
	else:
		p.y = float(st.h) + (v - n) * Yard.BELT
		p.x = above(st, p.y)
	return Vector3(float(st.x) + fore(st, p.y), p.y + KEEL.x * 0.5, p.x)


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

	func tri(a: Vector3, b: Vector3, d: Vector3, nn: Vector3, col: Color, kind: float, mid: Vector3) -> void:
		if (b - a).cross(d - a).dot(nn) > 0.0:
			var t := b
			b = d
			d = t
		for p: Vector3 in [a, b, d]:
			v.append(p)
			n.append(nn)
			c.append(col)
			uv.append(Vector2(kind, 0.0))
			uv2.append(Flora.octa(((p - mid).normalized() + nn * 0.35).normalized()))

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3, col: Color, kind: float, mid: Vector3) -> void:
		var nn := (d - a).cross(e - b)
		if nn.length_squared() < 1e-12:
			return
		nn = nn.normalized()
		if nn.dot(out) < 0.0:
			nn = -nn
		if kind == 12.0 or kind == 18.0 or kind == 19.0:
			kind = Shaped.along(b - a)  # волокна идут вдоль доски, куда бы она ни гнулась
		tri(a, b, d, nn, col, kind, mid)
		tri(a, d, e, nn, col, kind, mid)


## Брус по ломаной: в каждой точке свои полуоси side и up. Концы закрыты.
static func _beam(s: Soup, path: PackedVector3Array, side: Array, up: Array, col: Color, kind: float) -> void:
	var ring := func(i: int) -> Array:
		return [path[i] + side[i] + up[i], path[i] - side[i] + up[i], path[i] - side[i] - up[i], path[i] + side[i] - up[i]]
	for i in path.size() - 1:
		var a: Array = ring.call(i)
		var b: Array = ring.call(i + 1)
		var mid := (path[i] + path[i + 1]) * 0.5
		for k in 4:
			var q := (k + 1) % 4
			s.quad(a[k], b[k], b[q], a[q], (a[k] + a[q] + b[k] + b[q]) * 0.25 - mid, col, kind, mid)
	for i: int in [0, path.size() - 1]:
		var a: Array = ring.call(i)
		var out := path[0] - path[1] if i == 0 else path[-1] - path[-2]
		s.quad(a[0], a[1], a[2], a[3], out, Color(0.859, 0.676, 0.424), kind, path[i] - out * 0.5)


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
	_beam(s, path, side, up, BARK.lerp(SAPWOOD, 0.45), 12.0)
	var low := deep(data, size.x)
	if low > 0.0:
		var y := -KEEL.x * 0.5 - low * 0.5
		var a := Vector3(-size.x * 0.5 - 0.06, y, 0)
		var b := Vector3(size.x * 0.5 - 0.30, y, 0)
		var c := Vector3(size.x * 0.5 + 0.16, y + low * 0.75 + 0.10, 0)
		_beam(s, PackedVector3Array([a, b, c]), [Vector3(0, 0, KEEL.y * 0.42), Vector3(0, 0, KEEL.y * 0.42), Vector3(0, 0, KEEL.y * 0.42)], [Vector3(0, low * 0.5 + 0.02, 0), Vector3(0, low * 0.5 + 0.02, 0), Vector3(0, low * 0.35, 0)], BARK.lerp(SAPWOOD, 0.25), 12.0)
	if afloat:
		return
	# Кильблоки: на берегу киль лежит на поперечных брусьях и никуда не заваливается.
	var legs: float = data.get("legs", 0.0)
	if legs <= 0.02:
		return
	var n := maxi(2, roundi(size.x / 2.6))
	var wide := maxf(0.5, float(data.get("w", 0.6)) * 0.8)
	for i in n:
		var x := (float(i) / (n - 1) - 0.5) * size.x * 0.84
		var y := -KEEL.x * 0.5 - low - legs * 0.5 - 0.02
		_beam(s, PackedVector3Array([Vector3(x, y, -wide), Vector3(x, y, wide)]), [Vector3(0.13, 0, 0), Vector3(0.13, 0, 0)], [Vector3(0, legs * 0.5 + 0.06, 0), Vector3(0, legs * 0.5 + 0.06, 0)], BARK, 19.0)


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


static func _rib(s: Soup, size: Vector3, data: Dictionary) -> void:
	# На шлюпке шпангоуты тоньше, на корабле - в полный брус.
	var g := lerpf(0.52, 1.0, smoothstep(0.8, 2.4, float(data.w))) if data.m is Array else 1.0
	for k in 2:
		var pts := arm(data, k == 1, float(data.top[k]))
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
		_beam(s, path, side, up, SAPWOOD.darkened(0.04 * k), 18.0)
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
			path.append(Vector3(0, rise_at(data, z) + RIB.y * g * 0.5 + 0.05 * e - size.y * 0.5, z))
			side.append(Vector3(RIB.x * g * (0.50 + 0.07 * e), 0, 0))
			up.append(Vector3(0, RIB.y * g * (0.46 + 0.22 * e), 0))
		_beam(s, path, side, up, SAPWOOD.darkened(0.10), 19.0)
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
		up.append(t.cross(w).normalized() * THICK * 0.5)
	var rows := int(data.get("k", 1))
	var tips: Array = data.get("tips", [0.0, 0.0])
	var tone := fmod(absf(lo[0].x * 13.7 + lo[0].z * 7.3 + hi[0].y * 5.1), 1.0)
	for r in rows:
		var a0 := float(r) / rows + (0.012 if r > 0 else 0.004)
		var a1 := float(r + 1) / rows - (0.012 if r < rows - 1 else 0.004)
		if rows > 1:
			s.mark("row:%d" % r)
		var col := (DARK if dark else BOARD) * (0.88 + 0.18 * fmod(tone + r * 0.37, 1.0))
		col.a = 1.0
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
			# Кромка темнее: между поясами видна линия, как у настоящей обшивки.
			var e0: Vector3 = (p[0] as Vector3).lerp(p[3], 0.055)
			var e1: Vector3 = (p[1] as Vector3).lerp(p[2], 0.055)
			s.quad(p[0] + u0, p[1] + u1, e1 + u1, e0 + u0, u0, col.darkened(0.42), 12.0, mid)
			s.quad(e0 + u0, e1 + u1, p[2] + u1, p[3] + u0, u0, col, 12.0, mid)
			s.quad(p[0] - u0, p[1] - u1, p[2] - u1, p[3] - u0, -u0, col, 12.0, mid)
			var out: Vector3 = p[0] - p[3]
			s.quad(p[0] + u0, p[1] + u1, p[1] - u1, p[0] - u0, out, col.darkened(0.12), 12.0, mid)
			s.quad(p[3] + u0, p[2] + u1, p[2] - u1, p[3] - u0, -out, col.darkened(0.12), 12.0, mid)
			if i == 0:
				s.quad(p[0] + u0, p[3] + u0, p[3] - u0, p[0] - u0, lo[0] - lo[1], col.darkened(0.06), 12.0, mid)
			if i == n - 2:
				s.quad(p[1] + u1, p[2] + u1, p[2] - u1, p[1] - u1, lo[-1] - lo[-2], col.darkened(0.06), 12.0, mid)


static func soup(item: String, size: Vector3, data: Dictionary, afloat := false) -> Soup:
	var s := Soup.new()
	match str(data.form):
		"keel":
			_keel(s, size, data, afloat)
		"rib":
			_rib(s, size, data)
		"skin", "deck", "inner", "trim":
			_board(s, data, item == "plank_dark")
		"port":
			_port(s, data)
			if data.has("gun"):
				_muzzle(s, data)
		"bulk":
			_bulk(s, size, data)
		"net":
			_net(s, data)
		"hang":
			_hang(s, size, data)
		"rudder":
			_rudder(s, size, data.get("tiller", false))
		"ballast":
			_ballast(s, data)
		"bag":
			_bag(s, data)
		"grate":
			Props.lattice(s, size.x, size.z, 0.05)
		"slipway":
			Fittings.slipway(s, size)
		"nest":
			Fittings.nest(s, data)
		"figure":
			Fittings.figure(s, data.kind, float(data.get("k", 1.0)))
		"balcony":
			Balcony.soup(s, data)
		"galley":
			Galley.soup(s, data)
		"mech":
			Machine.soup(s, data)
		"flag":
			_flag(s, size, data)
		"thwart", "lock":
			Rowing.soup(s, data)
		"oars":
			pass  # вёсла живут своим узлом
		"cap":
			var p := PackedVector3Array()
			for i in data.e.size() / 3:
				p.append(Vector3(data.e[i * 3], data.e[i * 3 + 1], data.e[i * 3 + 2]))
			if data.has("row"):
				Balcony.strip(s, p, Vector3.ZERO, 0.045, 0.075, DARK, 12.0)
			elif data.has("slim"):
				Balcony.strip(s, p, Vector3(0, 0.014, 0), 0.088, 0.022, DARK, 12.0)
				Balcony.strip(s, p, Vector3(0, -0.055, 0), 0.082, 0.026, DARK.darkened(0.12), 12.0)
			else:
				Balcony.strip(s, p, Vector3(0, 0.02, 0), 0.115, 0.035, DARK, 12.0)
				Balcony.strip(s, p, Vector3(0, -0.05, 0), 0.075, 0.035, DARK.darkened(0.12), 12.0)
		"leaf":
			Balcony._door(s, data)
	var bare := PackedColorArray()
	if data.has("paint"):
		# Краска ложится поверх рисунка дерева.
		bare = s.c.duplicate()
		var c := Color(str(data.paint))
		for i in s.c.size():
			_coat(s, i, c)
		for i in s.marks.size():
			# Стекло и петли остаются как есть, их красят только отдельно.
			if str(s.marks[i][0]).get_slice(":", 0) in ["glass", "bar", "gun"]:
				for j in range(int(s.marks[i][1]), int(s.marks[i + 1][1]) if i + 1 < s.marks.size() else s.v.size()):
					s.c[j] = bare[j]
	if data.has("paints"):
		var set: Dictionary = data.paints
		for i in s.marks.size():
			var c := str(set.get(s.marks[i][0], ""))
			if c != "":
				for j in range(int(s.marks[i][1]), int(s.marks[i + 1][1]) if i + 1 < s.marks.size() else s.v.size()):
					if data.has("paint"):
						s.c[j] = bare[j]
					_coat(s, j, Color(c))
	return s


## Ствол пушки, выглядывающий из открытого люка.
static func _muzzle(s: Soup, data: Dictionary) -> void:
	var e: Array = data.e
	var n := e.size() / 6
	var c := Vector3.ZERO
	for i: int in [0, n - 1]:
		c += (Vector3(e[i * 6], e[i * 6 + 1], e[i * 6 + 2]) + Vector3(e[i * 6 + 3], e[i * 6 + 4], e[i * 6 + 5])) * 0.25
	s.mark("gun")
	var col := Color(0.17, 0.17, 0.19)
	var form := [[-0.5, 0.115], [0.42, 0.095], [0.44, 0.13], [0.52, 0.13], [0.54, 0.10], [0.60, 0.115]]
	for i in 8:
		var a := i * TAU / 8.0
		var b := (i + 1) * TAU / 8.0
		for j in form.size() - 1:
			var p := c + Vector3(cos(a) * form[j][1], form[j][0], sin(a) * form[j][1])
			var q := c + Vector3(cos(b) * form[j][1], form[j][0], sin(b) * form[j][1])
			var u := c + Vector3(cos(b) * form[j + 1][1], form[j + 1][0], sin(b) * form[j + 1][1])
			var v := c + Vector3(cos(a) * form[j + 1][1], form[j + 1][0], sin(a) * form[j + 1][1])
			s.quad(p, q, u, v, Vector3(cos(a), 0.0, sin(a)), col, 0.0, c)
		s.tri(c + Vector3(0, 0.595, 0), c + Vector3(cos(a) * 0.115, 0.60, sin(a) * 0.115), c + Vector3(cos(b) * 0.115, 0.60, sin(b) * 0.115), Vector3.UP, Color(0.05, 0.05, 0.06), 0.0, c)


static func _coat(s: Soup, i: int, c: Color) -> void:
	var g := s.c[i].get_luminance() * 1.35
	s.c[i] = Color(c.r * g, c.g * g, c.b * g).lerp(s.c[i], 0.12)


## Пушечный люк: рама и крышка на петлях сверху.
static func _port(s: Soup, data: Dictionary) -> void:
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
	var out := Vector3(0, 1, 0)
	var x := (c - a).normalized()
	var up := (b - a).normalized()
	var fr := 0
	for q: Array in [[a, c, up], [b, d, -up], [a, b, x], [c, d, -x]]:
		var side: Vector3 = q[2]
		s.mark("frame:%d" % fr)
		fr += 1
		_beam(s, PackedVector3Array([(q[0] as Vector3) + side * 0.035, (q[1] as Vector3) + side * 0.035]), [side * 0.05, side * 0.05], [out * 0.065, out * 0.065], SAPWOOD.darkened(0.25), 12.0)
	s.mark("lid")
	var hinge := b
	var turn := Basis(x, (1.9 if data.get("open", false) else 0.0) * (1.0 if x.cross(up).dot(out) > 0.0 else -1.0))
	var p := [a, c, d, b]
	for i in 4:
		p[i] = hinge + turn * ((p[i] as Vector3) - hinge) + out * 0.045
	var nn := turn * out
	var mid: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25
	var col := DARK.lerp(BOARD, 0.35)
	s.quad(p[0] + nn * 0.02, p[1] + nn * 0.02, p[2] + nn * 0.02, p[3] + nn * 0.02, nn, col, 12.0, mid)
	s.quad(p[0] - nn * 0.02, p[1] - nn * 0.02, p[2] - nn * 0.02, p[3] - nn * 0.02, -nn, col.darkened(0.2), 12.0, mid)
	for i in 4:
		var q: Vector3 = p[i]
		var r: Vector3 = p[(i + 1) % 4]
		s.quad(q + nn * 0.02, r + nn * 0.02, r - nn * 0.02, q - nn * 0.02, (q + r) * 0.5 - mid, col.darkened(0.1), 12.0, mid)


## Высота дна корпуса у этой полуширины.
static func rise_at(data: Dictionary, z: float) -> float:
	var c := curve(data.w, data.h, data.m)
	for i in CUTS:
		if c[i + 1].x >= absf(z):
			return lerpf(c[i].y, c[i + 1].y, clampf((absf(z) - c[i].x) / maxf(c[i + 1].x - c[i].x, 1e-4), 0.0, 1.0))
	return float(data.h)


const DOOR := Vector2(0.84, 1.86)


## Переборка: доски стоймя по форме корпуса, с дверью или без.
static func _bulk(s: Soup, size: Vector3, data: Dictionary) -> void:
	var y0 := float(data.y0)
	var y1 := float(data.y1)
	var half := size.z * 0.5
	var n := maxi(2, ceili(half * 2.0 / 0.27))
	var w := half * 2.0 / n
	var mid := (y0 + y1) * 0.5
	var door: bool = data.get("door", false)
	for i in n:
		var z := -half + (i + 0.5) * w
		var low := maxf(y0, maxf(rise_at(data, absf(z) + w * 0.4), 0.0))
		s.mark("board:%d" % i)
		var spans := [[low, y1]]
		if door and absf(z) < DOOR.x * 0.5 + w * 0.3:
			spans = [[y0 + DOOR.y + 0.12, y1]]
			if y0 > 0.05:
				spans.append([y0, y0 + 0.12])
		for q: Array in spans:
			if q[1] - q[0] < 0.05:
				continue
			q[1] = minf(q[1], lid(data, absf(z), q[1]))
			if q[1] - q[0] < 0.05:
				continue
			var tone := 0.90 + 0.14 * fmod(i * 0.61 + float(data.x), 1.0)
			_beam(s, PackedVector3Array([Vector3(0, q[0] - mid, z), Vector3(0, q[1] - mid, z)]), [Vector3(0, 0, w * 0.5 - 0.006), Vector3(0, 0, w * 0.5 - 0.006)], [Vector3(0.028, 0, 0), Vector3(0.028, 0, 0)], BOARD * tone, 18.0)
	for y: float in [lerpf(y0, y1, 0.22), lerpf(y0, y1, 0.86)]:
		s.mark("rail")
		var b := breadth(data, y) - 0.10
		for e: float in [-1.0, 1.0]:
			var from := DOOR.x * 0.5 + 0.05 if door and y < y0 + DOOR.y + 0.12 else 0.0
			if b - from > 0.1:
				_beam(s, PackedVector3Array([Vector3(0.05, y - mid, from * e), Vector3(0.05, y - mid, b * e)]), [Vector3(0.025, 0, 0), Vector3(0.025, 0, 0)], [Vector3(0, 0.06, 0), Vector3(0, 0.06, 0)], DARK, 19.0)
	if door:
		var h := DOOR.y - 0.04
		var o := Vector3(0, y0 + 0.12 - mid, -DOOR.x * 0.5)
		var turn := Basis(Vector3.UP, 1.75 if data.get("open", false) else 0.0)
		for k in 4:
			s.mark("door:%d" % k)
			var z := (k + 0.5) * DOOR.x / 4.0
			var p := o + turn * Vector3(0, 0, z)
			_beam(s, PackedVector3Array([p, p + Vector3(0, h, 0)]), [turn * Vector3(0, 0, DOOR.x / 8.0 - 0.005), turn * Vector3(0, 0, DOOR.x / 8.0 - 0.005)], [turn * Vector3(0.025, 0, 0), turn * Vector3(0.025, 0, 0)], DARK * (1.0 + 0.10 * (k % 2)), 18.0)
		s.mark("bar")
		for y: float in [0.25, h - 0.25]:
			_beam(s, PackedVector3Array([o + turn * Vector3(0.035, y, 0.04), o + turn * Vector3(0.035, y, DOOR.x - 0.05)]), [turn * Vector3(0.015, 0, 0), turn * Vector3(0.015, 0, 0)], [Vector3(0, 0.05, 0), Vector3(0, 0.05, 0)], SAPWOOD, 19.0)


## Флаг на древке или узкий вымпел на верхушке мачты: волнится к корме.
static func _flag(s: Soup, size: Vector3, data: Dictionary) -> void:
	var long: bool = data.get("long", false)
	_beam(s, PackedVector3Array([Vector3(0, -size.y * 0.5 - (0.4 if long else 0.2), 0), Vector3(0, size.y * 0.5, 0)]), [Vector3(0.02, 0, 0), Vector3(0.02, 0, 0)], [Vector3(0, 0, 0.02), Vector3(0, 0, 0.02)], DARK, 0.0)
	s.mark("cloth")
	var n := 12
	var h := size.y * (0.42 if long else 0.52)
	for i in n:
		var a := float(i) / n
		var b := float(i + 1) / n
		var p := []
		for k: float in [a, b]:
			var tall := h * (1.0 - 0.72 * k) if long else h
			var z := sin(k * 9.0) * 0.13 * minf(1.0, k * 3.0) * size.x * 0.5
			var y := size.y * 0.5 - 0.03 - k * 0.12
			p.append(Vector3(-size.x * k, y, z))
			p.append(Vector3(-size.x * k, y - tall if not long else y - h * 0.5 - tall * 0.5, z))
			if long:
				p[-2].y = y - h * 0.5 + tall * 0.5
		var mid: Vector3 = (p[0] + p[3]) * 0.5
		var c := Color(0.86, 0.82, 0.74)
		for e: float in [-1.0, 1.0]:
			s.quad(p[0], p[2], p[3], p[1], Vector3(0, 0, e), c, 0.0, mid)


const ROPE := Color(0.80, 0.68, 0.45)


static func _cord(s: Soup, a: Vector3, b: Vector3, r: float) -> void:
	var x := (b - a).normalized()
	var u := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized() * r
	_beam(s, PackedVector3Array([a, b]), [u, u], [x.cross(u), x.cross(u)], ROPE, 0.0)


## Ванты: пять тросов сходятся к мачте, поперёк - выбленки. q - четыре угла: низ слева, низ справа, верх слева, верх справа.
static func _net(s: Soup, data: Dictionary) -> void:
	var q: Array = data.q
	var a := G.vec(q[0])
	var b := G.vec(q[1])
	var c := G.vec(q[2])
	var d := G.vec(q[3])
	var done := float(data.get("done", 1.0))
	for i in 5:
		if i >= ceili(5.0 * minf(1.0, done * 2.0)):
			break
		var lo := a.lerp(b, i / 4.0)
		var hi := c.lerp(d, i / 4.0)
		var x := (hi - lo).normalized()
		# Юферсы: нижний на борту, верхний на тросе, между ними тонкий талреп в три нитки.
		_eye(s, lo + x * 0.10, x)
		_eye(s, lo + x * 0.52, x)
		var z := x.cross(Vector3.RIGHT if absf(x.x) < 0.8 else Vector3.BACK).normalized()
		for k: float in [-0.045, 0.0, 0.045]:
			_cord(s, lo + x * 0.12 + z * k, lo + x * 0.50 + z * k, 0.007)
		_cord(s, lo + x * 0.52, hi, 0.020)
	var n := maxi(3, int(a.distance_to(c) / 0.36))
	for i in range(2, n):
		var t := float(i) / n
		if t > clampf(done * 2.0 - 1.0, 0.0, 1.0):
			break
		_cord(s, a.lerp(c, t), b.lerp(d, t), 0.014)


## Юферс: круглая деревянная плашка, через которую набивают ванту.
static func _eye(s: Soup, at: Vector3, x: Vector3) -> void:
	var z := x.cross(Vector3.RIGHT if absf(x.x) < 0.8 else Vector3.BACK).normalized()
	var o := x.cross(z)
	var pts: Array[Vector3] = []
	for i in 6:
		var a := i * TAU / 6.0
		pts.append((x * cos(a) + z * sin(a)) * 0.085)
	for e: float in [-1.0, 1.0]:
		s.quad(at + pts[0] + o * 0.03 * e, at + pts[1] + o * 0.03 * e, at + pts[2] + o * 0.03 * e, at + pts[3] + o * 0.03 * e, o * e, DARK, 0.0, at)
		s.quad(at + pts[3] + o * 0.03 * e, at + pts[4] + o * 0.03 * e, at + pts[5] + o * 0.03 * e, at + pts[0] + o * 0.03 * e, o * e, DARK, 0.0, at)
	for i in 6:
		var p := pts[i]
		var q := pts[(i + 1) % 6]
		s.quad(at + p + o * 0.03, at + q + o * 0.03, at + q - o * 0.03, at + p - o * 0.03, p + q, DARK.lightened(0.12), 0.0, at)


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
static func _rudder(s: Soup, size: Vector3, tiller := false) -> void:
	var h := size.y
	if tiller:
		# Шлюпочный руль: одно перо на двух петлях и румпель внутрь лодки.
		_beam(s, PackedVector3Array([Vector3(-size.x * 0.45, -h * 0.5, 0), Vector3(-size.x * 0.34, h * 0.05, 0), Vector3(-0.09, h * 0.46, 0)]), [Vector3(size.x * 0.45, 0, 0), Vector3(size.x * 0.36, 0, 0), Vector3(0.075, 0, 0)], [Vector3(0, 0, 0.026), Vector3(0, 0, 0.026), Vector3(0, 0, 0.03)], BOARD, 18.0)
		for y: float in [-h * 0.28, h * 0.18]:
			_beam(s, PackedVector3Array([Vector3(0.10, y, 0), Vector3(-size.x * 0.6, y, 0)]), [Vector3(0, 0, 0.034), Vector3(0, 0, 0.034)], [Vector3(0, 0.022, 0), Vector3(0, 0.022, 0)], Color(0.62, 0.50, 0.28), 0.0)
		_beam(s, PackedVector3Array([Vector3(-0.12, h * 0.50, 0), Vector3(0.42, h * 0.56, 0), Vector3(0.95, h * 0.60, 0)]), [Vector3(0, 0, 0.036), Vector3(0, 0, 0.03), Vector3(0, 0, 0.022)], [Vector3(0, 0.036, 0), Vector3(0, 0.03, 0), Vector3(0, 0.022, 0)], DARK, 12.0)
		return
	for k in 3:
		var z := -size.x * (k + 0.5) / 3.0
		var hh := h * (0.5 - 0.05 * k)
		_beam(s, PackedVector3Array([Vector3(z, -hh + 0.04 * k, 0), Vector3(z, hh - 0.10 * k * h, 0)]), [Vector3(size.x / 6.0 - 0.006, 0, 0), Vector3(size.x / 6.0 - 0.006, 0, 0)], [Vector3(0, 0, 0.045), Vector3(0, 0, 0.045)], BOARD * (0.92 + 0.06 * k), 18.0)
	for y: float in [-h * 0.3, h * 0.24]:
		_beam(s, PackedVector3Array([Vector3(0.10, y, 0), Vector3(-size.x * 0.92, y, 0)]), [Vector3(0, 0, 0.06), Vector3(0, 0, 0.06)], [Vector3(0, 0.045, 0), Vector3(0, 0.045, 0)], Color(0.36, 0.37, 0.40), 0.0)
	_beam(s, PackedVector3Array([Vector3(-0.05, -h * 0.5, 0), Vector3(-0.05, h * 0.62, 0)]), [Vector3(0.06, 0, 0), Vector3(0.06, 0, 0)], [Vector3(0, 0, 0.06), Vector3(0, 0, 0.06)], DARK, 18.0)


static func _ballast(s: Soup, data: Dictionary) -> void:
	var n := int(data.get("k", 5))
	for i in n:
		var a := i * 2.4
		var r := 0.17 * sqrt(i + 0.4)
		var z := 0.10 + 0.03 * (i % 3)
		var p := Vector3(cos(a) * r, 0.02 + (0.10 if i < 3 else 0.0), sin(a) * r)
		var c := Color(0.58, 0.53, 0.54) * (0.88 + 0.2 * fmod(i * 0.37, 1.0))
		c.a = 1.0
		_beam(s, PackedVector3Array([p - Vector3(0.12, 0, 0.02), p + Vector3(0.12, 0.01, 0.02)]), [Vector3(0, 0, z), Vector3(0, 0, z * 0.8)], [Vector3(0, 0.09, 0), Vector3(0, 0.08, 0)], c, 13.0)


static func _bag(s: Soup, data: Dictionary) -> void:
	for i in 3:
		var p := Vector3((i - 1) * 0.27 if i < 2 else -0.12, 0.10 if i < 2 else 0.24, 0.0)
		var c := Color(0.80, 0.69, 0.48) * (0.92 + 0.07 * i)
		c.a = 1.0
		_beam(s, PackedVector3Array([p - Vector3(0.25, 0, 0), p - Vector3(0.12, 0, 0), p + Vector3(0.12, 0, 0), p + Vector3(0.25, 0, 0)]), [Vector3(0, 0, 0.12), Vector3(0, 0, 0.19), Vector3(0, 0, 0.19), Vector3(0, 0, 0.12)], [Vector3(0, 0.05, 0), Vector3(0, 0.10, 0), Vector3(0, 0.10, 0), Vector3(0, 0.05, 0)], c, 0.0)


static func to_mesh(s: Soup) -> ArrayMesh:
	var m := ArrayMesh.new()
	if s.v.is_empty():
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = s.v
	arr[Mesh.ARRAY_NORMAL] = s.n
	arr[Mesh.ARRAY_COLOR] = s.c
	arr[Mesh.ARRAY_TEX_UV] = s.uv
	arr[Mesh.ARRAY_TEX_UV2] = s.uv2
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func mesh(item: String, size: Vector3, data: Dictionary) -> ArrayMesh:
	return to_mesh(soup(item, size, data))


## Свои части судна рисуются одной сеткой на киль: сотня досок - один вызов. was: номер киля -> [узел, метка].
static func show(parent: Node3D, was: Dictionary, groups: Dictionary) -> Dictionary:
	var out := {}
	for k: int in groups:
		var list: Array = groups[k]
		if list.is_empty():
			continue
		var base: Transform3D = (list[0] as Build.Piece).xf
		var ids := []
		for p: Build.Piece in list:
			if p.data.form == "keel" or p.data.form == "rib" and base == (list[0] as Build.Piece).xf:
				base = p.xf
			ids.append([p.get_instance_id(), p.data.get("ver", 0)])
		var sign_ := hash(ids)
		var q: Array = was.get(k, [])
		if q.is_empty():
			var n := MeshInstance3D.new()
			n.material_override = G.mat("solid")
			Shade.cast(n, true)
			parent.add_child(n)
			q = [n, 0]
		if q[1] != sign_:
			q[1] = sign_
			var inv := base.affine_inverse()
			var all := Soup.new()
			for p: Build.Piece in list:
				var s: Soup = p.view
				if s == null or p.data.form == "keel":
					s = soup(p.item, p.size, p.data, p.v != null)
					p.view = s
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
				all.uv2.append_array(s.uv2 if turned else _turned(s.uv2, t.basis))
			q[0].mesh = to_mesh(all)
			q[0].transform = base
		out[k] = q
	for k: int in was:
		if not out.has(k):
			was[k][0].queue_free()
	return out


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
				var a := arm(p.data, k == 1, float(p.data.top[k]))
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
			var door: bool = p.data.get("door", false)
			for e: float in [-1.0, 1.0]:
				var from := DOOR.x * 0.5 if door else 0.0
				var pts := PackedVector3Array()
				for x: float in [-0.04, 0.04]:
					pts.append(Vector3(x, float(p.data.y1) - mid, from * e))
					pts.append(Vector3(x, float(p.data.y1) - mid, half * e))
					for k in 6:
						var z := lerpf(from, half, k / 5.0)
						pts.append(Vector3(x, maxf(float(p.data.y0), rise_at(p.data, z)) - mid, z * e))
				var c := ConvexPolygonShape3D.new()
				c.points = pts
				out.append(c)
			if door:
				var top := float(p.data.y1) - mid
				var sill := float(p.data.y0) + DOOR.y + 0.12 - mid
				if top - sill > 0.05:
					out.append(_hull_of(Vector3(0, sill, 0), Vector3(0, top, 0), Vector3(0.04, 0, 0), Vector3(0, 0, DOOR.x * 0.5)))
				var o := Vector3(0, float(p.data.y0) + 0.12 - mid, -DOOR.x * 0.5)
				var turn := Basis(Vector3.UP, 1.75 if p.data.get("open", false) else 0.0)
				var c := o + turn * Vector3(0, 0, DOOR.x * 0.5)
				out.append(_hull_of(c, c + Vector3(0, DOOR.y, 0), turn * Vector3(0.03, 0, 0), turn * Vector3(0, 0, DOOR.x * 0.5)))
		"nest":
			out = Fittings.nest_shapes()
		"balcony":
			out = Balcony.shapes(p.data)
		"leaf":
			out.append(Balcony.leaf(p.data))
		"mech":
			out = Machine.shapes(p.data)
		"net", "hang", "flag", "cap", "oars", "lock":
			pass  # по ним лезут, а не упираются
		"rudder", "ballast", "bag", "grate", "slipway", "figure", "galley", "thwart":
			var b := BoxShape3D.new()
			b.size = p.size
			if p.data.form == "rudder":
				var c := ConvexPolygonShape3D.new()
				c.points = PackedVector3Array([Vector3(0.05, -p.size.y * 0.5, 0.05), Vector3(0.05, p.size.y * 0.5, 0.05), Vector3(-p.size.x, -p.size.y * 0.4, 0.05), Vector3(-p.size.x, p.size.y * 0.3, 0.05), Vector3(0.05, -p.size.y * 0.5, -0.05), Vector3(0.05, p.size.y * 0.5, -0.05), Vector3(-p.size.x, -p.size.y * 0.4, -0.05), Vector3(-p.size.x, p.size.y * 0.3, -0.05)])
				out.append(c)
			else:
				out.append(b)
		"skin", "deck", "inner", "trim", "port":
			var e: Array = p.data.e
			if p.data.get("open", false):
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
static func volume(size: Vector3, data: Dictionary) -> float:
	match str(data.form):
		"keel":
			return (size.x + float(data.get("rise", 1.0)) * 2.2) * KEEL.x * KEEL.y
		"rib":
			return (float(data.w) * 2.0 + float(data.top[0]) + float(data.top[1])) * RIB.x * RIB.y
		"net", "hang", "flag", "cap", "oars", "lock":
			return 0.01
		"bulk":
			return size.y * size.z * 0.75 * THICK
		"rudder":
			return size.x * size.y * 0.09
		"ballast":
			return 0.04 * float(data.get("k", 5))  # 60 кг на камень
		"bag":
			return 0.8
		"grate", "figure", "nest":
			return 0.12
		"slipway":
			return 0.7
		"galley", "leaf", "mech":
			return 0.12
		"balcony":
			return 0.02 * float(data.get("n", 4))
	return size.x * size.z * THICK
