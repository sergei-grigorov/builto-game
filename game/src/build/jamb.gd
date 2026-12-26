class_name Jamb
## Дверь, прорубленная в борту судна. Борт завален, выпукл и поворачивает к корме, поэтому стену сначала промеряют у обоих
## косяков на семи высотах, а раму, наличники и само полотно лепят по этим промерам: ни один угол не тонет в досках и не отстаёт.
## Отворяется дверь внутрь судна: каждый её срез поворачивается вокруг своего места на косяке.
## Описание двери: {p - середина порога [x, z], x - вдоль борта [x, z], v - высота пола, w, h - проход, l, r - вынос лица борта у
## косяков на высотах SPAN * k / STEPS, top - есть ли притолока (в низком фальшборте её нет), deep - толщина стены}.

const WIDE := 0.80
const PAIR := 1.24  # двойная дверь посередине кормы
const TALL := 1.95
const SPAN := 2.10
const STEPS := 6
const FREE := 0.65  # от косяка до угла судна и до конца балкона
const BODY := 0.62  # столько места нужно человеку перед дверью
const TRIM := 0.065  # полуширина наличника


# --- промер


## Линии борта на высотах промера: точки (x, z) в осях киля.
static func lines(s: Yard.Ship, y: float) -> Array:
	var out := []
	for k in STEPS + 1:
		var l := PackedVector2Array()
		for p: Vector3 in Balcony.path(s, y + SPAN * k / STEPS).p:
			l.append(Vector2(p.x, p.z))
		out.append(l)
	return out


## Насколько борт у этого места на каждой высоте дальше или ближе, чем на полу. o - лицо борта на полу, x - вдоль борта.
static func probe(rows: Array, o: Vector2, x: Vector2, w: float) -> Dictionary:
	var n := Vector2(x.y, -x.x)
	var l := []
	var r := []
	for e: float in [-0.5, 0.5]:
		var from := o + x * (w + 0.06) * e
		for row: PackedVector2Array in rows:
			var best := 9.0
			for i in row.size() - 1:
				var d := row[i + 1] - row[i]
				var hit: Variant = Geometry2D.line_intersects_line(from, n, row[i], d)
				if hit == null or d.length_squared() < 1e-8:
					continue
				var k := ((hit as Vector2) - row[i]).dot(d) / d.length_squared()
				if k < -0.02 or k > 1.02:
					continue
				var far := ((hit as Vector2) - from).dot(n)
				if absf(far) < absf(best):
					best = far
			(l if e < 0.0 else r).append(snappedf(best if absf(best) < 1.4 else 0.0, 0.001))
	# Отклонение от ровной плоскости: наклон и поворот сняты, остаётся выпуклость и скрутка.
	var tilt := 0.0
	var sum := 0.0
	var mid := 0.0
	var turn := 0.0
	for k in STEPS + 1:
		var v := float(k) / STEPS - 0.5
		tilt += v * (l[k] + r[k]) * 0.5
		sum += v * v
		mid += (l[k] + r[k]) * 0.5 / (STEPS + 1)
		turn += (r[k] - l[k]) * 0.5 / (STEPS + 1)
	tilt /= sum
	var bow := 0.0
	var twist := 0.0
	var over := 0.0
	for k in STEPS + 1:
		var v := float(k) / STEPS - 0.5
		bow = maxf(bow, maxf(absf(l[k] - mid - tilt * v + turn), absf(r[k] - mid - tilt * v - turn)))
		twist = maxf(twist, absf(l[k] - r[k]))
		if SPAN * k / STEPS < 1.80:
			over = maxf(over, maxf(l[k], r[k]))
	return {"l": l, "r": r, "bow": bow, "twist": twist, "over": over}


## Готовое описание: проход у этой точки. brim - верх борта над полом (если он ниже роста, дверь без притолоки).
static func make(rows: Array, o: Vector2, x: Vector2, w: float, brim: float, deep := Shaped.THICK + 0.01) -> Dictionary:
	var q := probe(rows, o, x, w)
	var top := brim > TALL + 0.12
	q.merge({"p": [snappedf(o.x, 0.001), snappedf(o.y, 0.001)], "x": [snappedf(x.x, 0.0001), snappedf(x.y, 0.0001)], "w": snappedf(w, 0.001), "h": TALL if top else snappedf(clampf(brim - 0.03, 0.8, TALL), 0.01), "top": top, "deep": snappedf(deep, 0.001)})
	return q


## Годится ли место: стена почти ровная, над порогом не нависает, перед дверью есть где стать.
static func fits(q: Dictionary, room: float, soft := false) -> bool:
	return float(q.bow) < (0.24 if soft else 0.10) and float(q.twist) < (0.16 if soft else 0.10) and float(q.over) < room - BODY and float(q.h) > 0.85


## Проём в досках под эту дверь (см. Turret._hits). y - пол над килем.
static func hole(q: Dictionary, y: float, side: float) -> Array:
	return ["slot", float(q.p[0]), float(q.p[1]) * side, float(q.w) * 0.5 + 0.045, snappedf(y + 0.01, 0.001), snappedf(y + float(q.h) + 0.05, 0.001) if q.top else 99.0, float(q.x[0]), float(q.x[1]) * side]


# --- места


static func _off(l: Array, v: float) -> float:
	var u := clampf(v / SPAN, 0.0, 1.0) * (l.size() - 1)
	var i := mini(int(u), l.size() - 2)
	return lerpf(l[i], l[i + 1], u - i)


static func _n(q: Dictionary) -> Vector3:
	return Vector3(q.x[1], 0, -float(q.x[0]))


## Лицо борта: u - поперёк прохода (0 - левый косяк, 1 - правый), v - высота над полом.
static func at(q: Dictionary, u: float, v: float) -> Vector3:
	return Vector3(q.p[0], float(q.get("v", 0.0)) + v, q.p[1]) + Vector3(q.x[0], 0, q.x[1]) * (u - 0.5) * float(q.w) + _n(q) * lerpf(_off(q.l, v), _off(q.r, v), u)


## Наружу от борта с учётом завала.
static func out_of(q: Dictionary, u: float, v: float) -> Vector3:
	var d := at(q, u, minf(v + 0.08, SPAN)) - at(q, u, maxf(v - 0.08, 0.0))
	return d.cross(Vector3(q.x[0], 0, q.x[1])).normalized() * signf(d.cross(Vector3(q.x[0], 0, q.x[1])).dot(_n(q)))


## Двери прежних версий знали только наклон.
static func full(q: Dictionary) -> Dictionary:
	if q.has("l"):
		return q
	var o := q.duplicate()
	var k := float(q.get("lean", 0.0)) / TALL * SPAN
	o.merge({"l": [0.0, k], "r": [0.0, k], "w": WIDE, "h": TALL, "top": true, "deep": Shaped.THICK + 0.01})
	return o


# --- вид


static func soup(s: Shaped.Soup, q: Dictionary, wings := 1, open := false) -> void:
	q = full(q)
	var w := float(q.w)
	var h := float(q.h)
	var x := Vector3(q.x[0], 0, q.x[1])
	var deep := float(q.deep)
	var col := Shaped.DARK.lightened(0.10)
	var top := h if q.top else h + 0.10
	var many := 3 if s.far else 7
	for e in 2:
		var sg := -1.0 if e == 0 else 1.0
		# Сам косяк во всю толщину стены и по наличнику снаружи и внутри, поверх досок.
		for g: Array in [["frame:%d" % e, 0.026, 0.034, (0.045 - deep - 0.05) * 0.5, (0.045 + deep + 0.05) * 0.5], ["frame:%d" % (2 + e), 0.012 + TRIM, TRIM, 0.048, 0.030], ["frame:%d" % (4 + e), 0.012 + TRIM, TRIM, -deep - 0.032, 0.030]]:
			if s.far and g[0] != "frame:%d" % (2 + e):
				continue
			s.mark(g[0])
			var u := e + sg * float(g[1]) / w
			var path := PackedVector3Array()
			var side := []
			var out := []
			for k in many:
				var v := lerpf(-0.03, top + (0.02 if q.top else 0.0), float(k) / (many - 1))
				var n := out_of(q, u, v)
				path.append(at(q, u, v) + n * float(g[3]))
				side.append(x * float(g[2]))
				out.append(n * float(g[4]))
			Shaped.tube(s, path, side, out, col, 18.0, 8, 0.45, 0.3)
	if q.top:
		for g: Array in [["frame:6", h + 0.030, 0.034, (0.045 - deep - 0.05) * 0.5, (0.045 + deep + 0.05) * 0.5, 0.05], ["frame:7", h + 0.012 + TRIM, TRIM, 0.052, 0.034, 0.012 + TRIM * 2.0 + 0.03], ["frame:8", h + 0.012 + TRIM, TRIM, -deep - 0.035, 0.034, 0.012 + TRIM * 2.0 + 0.03]]:
			if s.far and g[0] != "frame:7":
				continue
			s.mark(g[0])
			var path := PackedVector3Array()
			var side := []
			var out := []
			for k in 4:
				var u := lerpf(-float(g[5]) / w, 1.0 + float(g[5]) / w, k / 3.0)
				var n := out_of(q, u, g[1])
				path.append(at(q, u, g[1]) + n * float(g[3]))
				side.append(n.cross(x).normalized() * float(g[2]))
				out.append(n * float(g[4]))
			Shaped.tube(s, path, side, out, col, 12.0, 8, 0.45, 0.3)
	elif not s.far:
		# В фальшборте вместо притолоки шишки на косяках.
		s.mark("ball:4")
		for e in 2:
			var u := e + (-1.0 if e == 0 else 1.0) * (0.012 + TRIM) / w
			var p := at(q, u, top + 0.06) - out_of(q, u, top) * deep * 0.5
			Shaped.ball(s, p, x * 0.085, Vector3(0, 0.085, 0), _n(q) * 0.085, Shaped.GOLD, 16.0, 10)
	_sill(s, q)
	_leaf(s, q, wings, open)


## Порог - доска вровень с палубой и балконом, закрывает щель между ними.
static func _sill(s: Shaped.Soup, q: Dictionary) -> void:
	s.mark("floor:90")
	var w := float(q.w)
	var n := _n(q)
	var a := -0.12 / w
	var b := 1.0 + 0.12 / w
	var o := n * 0.06
	var i := n * (-float(q.deep) - 0.07)
	var up := Vector3(0, 0.003, 0)
	var dn := Vector3(0, -0.11, 0)
	var p := [at(q, a, 0.0), at(q, b, 0.0)]
	var col := Color(Shaped.RAIL, 0.9)
	s.quad(p[0] + o + up, p[1] + o + up, p[1] + i + up, p[0] + i + up, Vector3.UP, col, 12.0, (p[0] + p[1]) * 0.5, 0.15)
	s.quad(p[0] + o + dn, p[1] + o + dn, p[1] + i + dn, p[0] + i + dn, Vector3.DOWN, col, 12.0, (p[0] + p[1]) * 0.5, 0.0)
	for e: Array in [[o, n], [i, -n]]:
		s.quad(p[0] + e[0] + up, p[1] + e[0] + up, p[1] + e[0] + dn, p[0] + e[0] + dn, e[1], col, 12.0, (p[0] + p[1]) * 0.5, 0.0)


## Точка полотна: d - от петли вдоль створки, v - высота, t - поперёк её толщины. hinge - 0 левая петля, 1 правая.
static func _swing(q: Dictionary, hinge: int, turn: float, d: float, v: float, t: float) -> Vector3:
	var inset := -0.006 / float(q.w)  # край полотна заходит за косяк: в щель не светит
	var a := at(q, inset if hinge == 0 else 1.0 - inset, v)
	var b := at(q, 1.0 - inset if hinge == 0 else inset, v)
	var dir := (b - a).normalized()
	d *= a.distance_to(b) / (float(q.w) + 0.012)  # где борт скручен, срез двери длиннее
	var face := _n(q)
	face = (face - dir * face.dot(dir)).normalized()
	# Петля на внутренней кромке стены: открытое полотно не цепляет наличник.
	var back := -float(q.deep) - 0.030
	var k := Basis(Vector3.UP, turn)
	return a + face * back + k * (dir * d + face * (0.030 + t)) if turn != 0.0 else a + dir * d + face * (back + 0.030 + t)


static func _turn(q: Dictionary, hinge: int, open: bool) -> float:
	if not open:
		return 0.0
	var dir := Vector3(q.x[0], 0, q.x[1]) * (1.0 if hinge == 0 else -1.0)
	return 1.66 * (1.0 if Vector3.UP.cross(dir).dot(-_n(q)) > 0.0 else -1.0)


static func _leaf(s: Shaped.Soup, q: Dictionary, wings: int, open: bool) -> void:
	var h := float(q.h) - 0.008
	for hinge in wings:
		var w := (float(q.w) + 0.012) / wings
		var turn := _turn(q, hinge, open)
		if q.get("glass", false):
			_glazed(s, q, hinge, turn, w, h)
			continue
		var many := 1 if s.far else maxi(2, roundi(w / 0.25))
		var rows := 3 if s.far else 7
		for k in many:
			s.mark("door:%d" % k)
			var d := w * (k + 0.5) / many
			var path := PackedVector3Array()
			var side := []
			var out := []
			for i in rows:
				var v := lerpf(0.010, h, float(i) / (rows - 1))
				var p := _swing(q, hinge, turn, d, v, 0.0)
				path.append(p)
				side.append((_swing(q, hinge, turn, d + 0.1, v, 0.0) - p).normalized() * w / many * 0.60)
				out.append((_swing(q, hinge, turn, d, v, 0.1) - p).normalized() * 0.026)
			Shaped.tube(s, path, side, out, Shaped.BOARD * Color(0.88 + 0.05 * k, 0.88 + 0.05 * k, 0.88 + 0.05 * k), 18.0, 6, 0.7, 0.0)
		if s.far:
			continue
		s.mark("bar")
		for v: float in [h * 0.17, h * 0.80]:
			for e: float in [-1.0, 1.0]:
				var a := _swing(q, hinge, turn, 0.015, v, 0.028 * e)
				var b := _swing(q, hinge, turn, w * 0.80, v, 0.028 * e)
				var up := (_swing(q, hinge, turn, 0.1, v + 0.05, 0.0) - _swing(q, hinge, turn, 0.1, v - 0.05, 0.0)).normalized()
				var n := up.cross((b - a).normalized())
				Shaped._beam(s, PackedVector3Array([a, b]), [up * 0.034, up * 0.034], [n * 0.013, n * 0.013], Shaped.IRON, 0.0)
		s.mark("ball:3")
		for e: float in [-1.0, 1.0]:
			Shaped.ball(s, _swing(q, hinge, turn, w - 0.10, h * 0.53, 0.060 * e), Vector3(0.030, 0, 0), Vector3(0, 0.030, 0), Vector3(0, 0, 0.030), Shaped.GOLD, 16.0, 6)


## Застеклённая створка: рама, понизу филёнка, выше мелкий переплёт. Стекло прозрачное, его выдают косые блики.
static func _glazed(s: Shaped.Soup, q: Dictionary, hinge: int, turn: float, w: float, h: float) -> void:
	var at_ := func(d: float, v: float, t := 0.0) -> Vector3: return _swing(q, hinge, turn, d, v, t)
	var bar := func(mark: String, d0: float, v0: float, d1: float, v1: float, half: float, deep: float, col: Color) -> void:
		s.mark(mark)
		var a: Vector3 = at_.call(d0, v0)
		var b: Vector3 = at_.call(d1, v1)
		var n := ((at_.call(d0, v0, 0.1) as Vector3) - a).normalized()
		var across := n.cross((b - a).normalized())
		Shaped._beam(s, PackedVector3Array([a, b]), [across * half, across * half], [n * deep, n * deep], col, 0.0)
	var pane := 0.62  # выше - стекло
	bar.call("sash:0", w * 0.5, 0.02, w * 0.5, pane - 0.02, w * 0.5 - 0.03, 0.020, Shaped.BOARD)
	for d: float in [0.045, w - 0.045]:
		bar.call("sash:1", d, 0.01, d, h, 0.045, 0.030, Shaped.CREAM)
	for v: float in [0.05, pane, h - 0.05]:
		bar.call("sash:2", 0.02, v, w - 0.02, v, 0.045, 0.030, Shaped.CREAM)
	s.mark("glass")
	if s.far:
		s.quad(at_.call(0.05, pane), at_.call(w - 0.05, pane), at_.call(w - 0.05, h - 0.05), at_.call(0.05, h - 0.05), _n(q), Color("86bccb"), 0.0, at_.call(w * 0.5, 1.2), 0.0)
		return
	var m := maxi(2, roundi(w / 0.24))
	for i in range(1, m):
		bar.call("sash:3", w * i / m, pane, w * i / m, h - 0.05, 0.013, 0.020, Shaped.CREAM)
	for i in range(1, 4):
		bar.call("sash:4", 0.05, lerpf(pane, h - 0.05, i / 4.0), w - 0.05, lerpf(pane, h - 0.05, i / 4.0), 0.013, 0.020, Shaped.CREAM)
	s.mark("glass")
	for e: float in [0.02, -0.02]:
		s.quad(at_.call(w * 0.25, pane + 0.15, e), at_.call(w * 0.40, pane + 0.15, e), at_.call(w * 0.70, pane + 0.62, e), at_.call(w * 0.55, pane + 0.62, e), _n(q) * signf(e), Color("d9eef0"), 0.0, at_.call(w * 0.5, pane + 0.4), 0.0)
	s.mark("ball:3")
	for e: float in [-1.0, 1.0]:
		Shaped.ball(s, at_.call(w - 0.05, pane + 0.32, 0.055 * e), Vector3(0.028, 0, 0), Vector3(0, 0.028, 0), Vector3(0, 0, 0.028), Shaped.GOLD, 16.0, 6)


# --- подход к двери


## Мебель у самого входа отодвигают на свободное место рядом, вместе со всем, что на ней стоит.
## doors: [порог, внутрь] в плане судна, y - пол. Стена и груз остаются на месте: не нашлось куда - не трогают.
static func make_way(s: Yard.Ship, doors: Array, y: float) -> void:
	var v := s.host
	if v == null or doors.is_empty():
		return
	var keep: Array[PackedVector2Array] = []
	for d: Array in doors:
		keep.append(_rect(d[0] + (d[1] as Vector2) * 0.95, d[1] * 1.10, (d[1] as Vector2).orthogonal() * 0.42))  # два метра прямого подхода
	var low := y + Shaped.KEEL.x * 0.5
	var goods: Array[Build.Piece] = []
	var apart: Array[Build.Piece] = []
	var stand := {}  # деталь -> след на полу
	var walls: Array[float] = []
	for p in v.parts:
		var o := Turret._local(s, p)
		if p.data.get("form", "") == "bulk":
			if absf(o.origin.y - low - 1.0) < 1.2:
				walls.append(o.origin.x)
			continue
		if p.data.get("form", "") == "joinery":
			# Рундук или шкаф прибит к борту: в новом проходе его разбирают на доски.
			var bx := Vector2(o.basis.x.x, o.basis.x.z) * p.size.x * 0.5
			var bz := Vector2(o.basis.z.x, o.basis.z.z) * p.size.z * 0.5
			var foot := _rect(Vector2(o.origin.x, o.origin.z), bx, bz)
			if absf(o.origin.y - p.size.y * 0.5 - low) < 0.3 and keep.any(func(k: PackedVector2Array) -> bool: return _meet(foot, k)):
				apart.append(p)
			continue
		if p.owner_id < 0 or p.fix == "lamp" or p.fix == "" and p.item != "mast" or Shaped.of(p.data) or Rig.soft(p):
			continue
		var bb := o * AABB(p.size * -0.5, p.size)
		if bb.end.y < low + 0.12 or bb.position.y > low + 1.7:
			continue
		var bx := Vector2(o.basis.x.x, o.basis.x.z) * p.size.x * 0.5
		var bz := Vector2(o.basis.z.x, o.basis.z.z) * p.size.z * 0.5
		stand[p] = _rect(Vector2(o.origin.x, o.origin.z), bx, bz) if p.item != "mast" else _rect(Vector2(o.origin.x, o.origin.z), Vector2(0.3, 0), Vector2(0, 0.3))
		if p.fix in ["chest", "barrel", "table", "bed", "bench", "sit", "chair", "shelf", "rack", "workbench"] and absf(bb.position.y - low) < 0.15:
			goods.append(p)
	for p in apart:
		G.loose.drop({"id": "plank", "n": 3}, v.global_transform * p.xf.origin + Vector3(0, 0.3, 0), Vector3.ZERO)
		Yard.drop(p, v)
	var turn := v.global_transform.affine_inverse().basis * s.xf.basis
	for p in goods:
		if not keep.any(func(k: PackedVector2Array) -> bool: return _meet(stand[p], k)):
			continue
		var group := [p]
		for q: Build.Piece in v.parts:
			if q != p and q.owner_id >= 0:
				var o := Turret._local(s, q).origin
				if o.y > Turret._local(s, p).origin.y + p.size.y * 0.4 and o.y < low + p.size.y + 0.5 and Geometry2D.is_point_in_polygon(Vector2(o.x, o.z), stand[p]):
					group.append(q)
		var at := Turret._local(s, p).origin
		var go := Vector2.INF
		for i in range(1, 27):
			for k: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0.8, 0.6), Vector2(-0.8, 0.6), Vector2(0, 1)]:
				var by := k * i * 0.1 * Vector2(1.0, -signf(at.z))
				if go == Vector2.INF and _free(s, p, group, _shift(stand[p], by), keep, stand, walls, by, low):
					go = by
			if go != Vector2.INF:
				break
		if go == Vector2.INF:
			continue
		for q: Build.Piece in group:
			q.xf.origin += turn * Vector3(go.x, 0, go.y)
			v.shape_owner_set_transform(q.owner_id, q.xf)
			if stand.has(q):
				stand[q] = _shift(stand[q], go)
		v._dirty = true
		v.rev += 1
		v.deck_rev += 1


static func _free(s: Yard.Ship, p: Build.Piece, group: Array, to: PackedVector2Array, keep: Array[PackedVector2Array], stand: Dictionary, walls: Array[float], by: Vector2, low: float) -> bool:
	if keep.any(func(k: PackedVector2Array) -> bool: return _meet(to, k)):
		return false
	var x := Turret._local(s, p).origin.x
	for w in walls:
		if w > minf(x, x + by.x) - 0.55 and w < maxf(x, x + by.x) + 0.55:
			return false
	for q: Build.Piece in stand:
		if not q in group and _meet(to, stand[q]):
			return false
	var me := s.host.global_transform.affine_inverse() * s.xf
	var side := 1.0 if to[0].y + to[2].y > 0.0 else -1.0
	var b := Turret.Flank.new(s, side, x - 4.0, x + 4.0)
	for c in to:
		# Не в борт, не за корму и не над люком в палубе.
		for h: float in [0.1, p.size.y]:
			if c.y * side > b.edge(c.x, low - Shaped.KEEL.x * 0.5 + h) - 0.24 or c.x < b.aft(low - Shaped.KEEL.x * 0.5 + h) + 0.30:
				return false
		if absf(s.host._floor(me * Vector3(c.x, low + 0.05, c.y), 0.03) - (me * Vector3(c.x, low, c.y)).y) > 0.14:
			return false
	return true


static func _rect(c: Vector2, a: Vector2, b: Vector2) -> PackedVector2Array:
	return PackedVector2Array([c + a + b, c - a + b, c - a - b, c + a - b])


static func _shift(p: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	return Transform2D(0.0, by) * p


static func _meet(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	return not Geometry2D.intersect_polygons(a, b).is_empty()


# --- столкновения


## Полотно двумя частями по высоте: выпуклая оболочка изогнутой двери целиком перекрыла бы проход.
static func shapes(q: Dictionary, wings := 1, open := false) -> Array[Shape3D]:
	q = full(q)
	var out: Array[Shape3D] = []
	var h := float(q.h)
	# Косяки: между полотном и обрезанными досками щели нет.
	for u: float in [0.0, 1.0]:
		var side := -0.075 / float(q.w) if u == 0.0 else 0.075 / float(q.w)
		for half in 2:
			var c := ConvexPolygonShape3D.new()
			var p := PackedVector3Array()
			for v: float in [h * 0.5 * half, h * 0.5 * (half + 1)]:
				for k: float in [u, u + side]:
					for t: float in [-0.05, 0.02]:
						p.append(at(q, k, v) + _n(q) * t)
			c.points = p
			out.append(c)
	for hinge in wings:
		var w := (float(q.w) + 0.012) / wings
		var turn := _turn(q, hinge, open)
		for half in 2:
			var c := ConvexPolygonShape3D.new()
			var p := PackedVector3Array()
			for v: float in [0.03 + (h * 0.5 - 0.03) * half, h * 0.5 + h * 0.5 * half]:
				for d: float in [0.0, w]:
					for t: float in [-0.03, 0.03]:
						p.append(_swing(q, hinge, turn, d, v, t))
			c.points = p
			out.append(c)
	return out
