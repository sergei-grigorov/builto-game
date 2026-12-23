class_name Shaped
## Детали судна, у которых форма своя: киль со штевнями, шпангоут, гнутая доска. Их сетка и столкновения считаются
## по размерам. Оси общие: x - вдоль киля к носу, y - вверх, z - к борту.
## data.form: keel, rib, skin (доска обшивки), deck (доска палубы).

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


## Обвод шпангоута: CUTS + 1 точка (к борту, вверх) через равные куски дуги. m = 1 - клин, 3 - почти короб.
static func curve(w: float, h: float, m: float) -> PackedVector2Array:
	var key := Vector3(w, h, m)
	if _curves.has(key):
		return _curves[key]
	var fine := PackedVector2Array()
	var len := PackedFloat32Array([0.0])
	for i in 97:
		var a := i / 96.0 * PI * 0.5
		fine.append(Vector2(w * pow(sin(a), 2.0 / m), h * (1.0 - pow(maxf(cos(a), 0.0), 2.0 / m))))
		if i > 0:
			len.append(len[-1] + fine[i].distance_to(fine[i - 1]))
	var out := PackedVector2Array()
	var j := 0
	for i in CUTS + 1:
		var want := len[-1] * i / CUTS
		while j < 95 and len[j + 1] < want:
			j += 1
		out.append(fine[j].lerp(fine[j + 1], clampf((want - len[j]) / maxf(len[j + 1] - len[j], 1e-6), 0.0, 1.0)))
	if _curves.size() > 400:
		_curves.clear()
	_curves[key] = out
	return out


static func arc(w: float, h: float, m: float) -> float:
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
		p = Vector2(st.w, float(st.h) + (v - n) * Yard.BELT)
	return Vector3(float(st.x) + float(st.get("rake", 0.0)) * p.y, p.y + KEEL.x * 0.5, p.x)


## Полуширина на высоте y над килем.
static func breadth(st: Dictionary, y: float) -> float:
	var c := curve(st.w, st.h, st.m)
	for i in CUTS:
		if c[i + 1].y >= y:
			return lerpf(c[i].x, c[i + 1].x, clampf((y - c[i].y) / maxf(c[i + 1].y - c[i].y, 1e-5), 0.0, 1.0))
	return st.w


# --- сетка


class Soup:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()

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
	for k: float in [0.25, 0.5, 0.75, 1.0]:
		p.append(Vector3(len * 0.5 + Yard.RAKE * bow * k + 0.02, bow * k + (0.22 if k == 1.0 else 0.0), 0))
	return p


static func _keel(s: Soup, size: Vector3, data: Dictionary, afloat: bool) -> void:
	var path := stem(data, size.x)
	var side := []
	var up := []
	for i in path.size():
		var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side.append(Vector3(0, 0, KEEL.y * 0.5))
		up.append(Vector3(-t.y, t.x, 0) * KEEL.x * 0.5)
	_beam(s, path, side, up, BARK.lerp(SAPWOOD, 0.45), 12.0)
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
		var y := -KEEL.x * 0.5 - legs * 0.5 - 0.02
		_beam(s, PackedVector3Array([Vector3(x, y, -wide), Vector3(x, y, wide)]), [Vector3(0.13, 0, 0), Vector3(0.13, 0, 0)], [Vector3(0, legs * 0.5 + 0.06, 0), Vector3(0, legs * 0.5 + 0.06, 0)], BARK, 19.0)


## Точки ветви шпангоута от киля до верха, в осях детали.
static func arm(data: Dictionary, right: bool, top: float) -> PackedVector2Array:
	var c := curve(data.w, data.h, data.m)
	var out := PackedVector2Array()
	for i in CUTS + 1:
		if i % 3 != 0 and i != CUTS:
			continue
		if c[i].y >= top:
			var a := c[maxi(i - 3, 0)]
			out.append(a.lerp(c[i], clampf((top - a.y) / maxf(c[i].y - a.y, 1e-4), 0.0, 1.0)))
			break
		out.append(c[i])
	if top > float(data.h) + 0.02:
		out.append(Vector2(data.w, top))
	if not right:
		for i in out.size():
			out[i].x = -out[i].x
	return out


static func _rib(s: Soup, size: Vector3, data: Dictionary) -> void:
	for k in 2:
		var pts := arm(data, k == 1, float(data.top[k]))
		var path := PackedVector3Array()
		var side := []
		var up := []
		for i in pts.size():
			var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			# Брус лежит внутри обвода: снаружи к нему прижмётся доска.
			var nin := Vector2(-t.y, t.x) * (1.0 if k == 1 else -1.0)
			var c := pts[i] + nin * RIB.y * 0.5
			path.append(Vector3(0, c.y - size.y * 0.5, c.x))
			side.append(Vector3(RIB.x * 0.5, 0, 0))
			up.append(Vector3(0, nin.y, nin.x) * RIB.y * 0.5)
		_beam(s, path, side, up, SAPWOOD.darkened(0.04 * k), 18.0)
	# Флор: толстое основание над килем.
	var f := minf(float(data.w) * 0.45, 0.55)
	_beam(s, PackedVector3Array([Vector3(0, 0.12 - size.y * 0.5, -f), Vector3(0, 0.12 - size.y * 0.5, f)]), [Vector3(RIB.x * 0.56, 0, 0), Vector3(RIB.x * 0.56, 0, 0)], [Vector3(0, 0.11, 0), Vector3(0, 0.11, 0)], SAPWOOD.darkened(0.10), 19.0)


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
		"skin", "deck":
			_board(s, data, item == "plank_dark")
	return s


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
		var base: Transform3D = (list[0] as Build.Piece).xf
		var ids := []
		for p: Build.Piece in list:
			if p.data.form == "keel":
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
				all.uv.append_array(s.uv)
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
			for i: Array in [[0, 2], [2, 3], [3, 4], [4, 6], [6, 9]]:
				out.append(_hull_of(path[i[0]], path[i[1]], Vector3(0, 0, KEEL.y * 0.5), Vector3(KEEL.x * 0.5, 0, 0) if absf(path[i[1]].y - path[i[0]].y) > 0.2 else Vector3(0, KEEL.x * 0.5, 0)))
		"rib":
			for k in 2:
				var a := arm(p.data, k == 1, float(p.data.top[k]))
				for i in range(0, a.size() - 1, 2):
					var b := a[mini(i + 2, a.size() - 1)]
					var t := (b - a[i]).normalized()
					var nin := Vector2(-t.y, t.x) * (1.0 if k == 1 else -1.0)
					var o := Vector3(0, nin.y, nin.x) * RIB.y * 0.5
					out.append(_hull_of(Vector3(0, a[i].y - p.size.y * 0.5, a[i].x) + o, Vector3(0, b.y - p.size.y * 0.5, b.x) + o, Vector3(RIB.x * 0.5, 0, 0), o))
		"skin", "deck":
			var e: Array = p.data.e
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
	return size.x * size.z * THICK
