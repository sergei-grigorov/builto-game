class_name Balcony
## Балкон вдоль борта и вокруг кормы, перила на фальшборте и поперёк палубы. Пол лежит на уровне палубных балок, край
## скруглён, соседние пролёты срастаются в одну галерею. Всё считается по контуру судна на этой высоте: путь идёт от носа
## правым бортом к корме, по транцу и левым бортом обратно к носу.

static var STYLES: Array[String] = Lang.list(["прямые", "точёные", "крест-накрест", "арки", "верёвочные", "резной щит"])
static var SHAPES: Array[String] = Lang.list(["по борту", "дугой"])
const DEPS: Array[float] = [0.8, 1.1, 1.5, 0.55]
const HIGH := 0.96  # высота перил
const ROOM := 2.05  # высота закрытой галереи без яруса над ней
static var WALL: Dictionary = Lang.deep({"": "перила", "win": "окно", "wall": "глухая стена"})
const DOOR := Vector2(0.80, 1.84)

static var style := 1
static var shape := 0
static var dep := 0


# --- контур судна


## Точка борта на высоте y у станции.
static func _edge(st: Dictionary, y: float) -> Vector3:
	return Vector3(float(st.x) + Shaped.fore(st, y), 0, Shaped.breadth(st, y))


## Контур на высоте y: точки, пройденный путь, границы пролётов. Транец поделен на равные доли.
static func path(s: Yard.Ship, y: float) -> Dictionary:
	var p := PackedVector3Array()
	var marks := PackedFloat32Array()
	var u := PackedFloat32Array()
	var put := func(q: Vector3, mark: bool) -> void:
		if p.is_empty():
			u.append(0.0)
		elif q.distance_to(p[-1]) < 0.01:
			if mark:
				marks.append(u[-1])
			return
		else:
			u.append(u[-1] + q.distance_to(p[-1]))
		p.append(q)
		if mark:
			marks.append(u[-1])
	var out := Shaped.THICK + 0.01
	var half: Array = []
	for i in range(s.stations.size() - 2, -1, -1):
		for c in 7:
			if c == 0 and i < s.stations.size() - 2:
				continue
			var t := 1.0 - c / 6.0
			var q := Yard._bend(s, i, t, func(st: Dictionary) -> Vector3: return _edge(st, y))
			half.append([Vector3(q.x, 0, maxf(q.z, 0.0) + out), c == 6 and s.stations[i].has("p") or c == 0 and s.stations[i + 1].has("p")])
	for q: Array in half:
		put.call(q[0], q[1])
	if Yard.transom(s):
		var x := float(s.stations[0].x) + Shaped.fore(s.stations[0], y) - Shaped.RIB.x * 0.5 - out
		var w: float = (half[-1][0] as Vector3).z
		var n := maxi(1, roundi(w * 2.0 / 1.5))
		for c in n * 4 + 1:
			put.call(Vector3(x, 0, lerpf(w, -w, c / (n * 4.0))), c % 4 == 0)
	half.reverse()
	for q: Array in half:
		put.call(Vector3(q[0].x, 0, -q[0].z), q[1])
	return {"p": p, "u": u, "marks": marks}


static func at(c: Dictionary, x: float) -> Vector3:
	var u: PackedFloat32Array = c.u
	var p: PackedVector3Array = c.p
	x = clampf(x, 0.0, u[-1])
	var i := clampi(u.bsearch(x) - 1, 0, p.size() - 2)
	return p[i].lerp(p[i + 1], clampf((x - u[i]) / maxf(u[i + 1] - u[i], 1e-5), 0.0, 1.0))


## Куда смотрит борт. Берём направление по широкому окну: на углу кормы выходит плавная дуга.
static func out_of(c: Dictionary, x: float, win: float) -> Vector3:
	var t := at(c, x + win) - at(c, x - win)
	return Vector3(t.z, 0, -t.x).normalized()


static func near(c: Dictionary, q: Vector3) -> float:
	var best := 0.0
	var bd := 1e9
	var p: PackedVector3Array = c.p
	var f := Vector3(q.x, 0, q.z)
	for i in p.size() - 1:
		var k := Geometry3D.get_closest_point_to_segment(f, p[i], p[i + 1])
		var d := k.distance_squared_to(f)
		if d < bd:
			bd = d
			best = float(c.u[i]) + k.distance_to(p[i])
	return best


# --- сборка


## Галерея на участке контура. o: {y, a, b, dep, shape, style, only, h, doors, tall}.
static func build(s: Yard.Ship, c: Dictionary, o: Dictionary) -> Dictionary:
	var a := float(o.a)
	var b := float(o.b)
	var d := float(o.dep)
	var only: bool = o.get("only", false)
	var us := PackedFloat32Array()
	var posts: Array[int] = []
	var stops := PackedFloat32Array([a])
	for m: float in c.marks:
		if m > a + 0.12 and m < b - 0.12:
			stops.append(m)
	stops.append(b)
	for i in stops.size() - 1:
		var n := maxi(2, ceili((stops[i + 1] - stops[i]) / 0.24))
		for k in n:
			if k == 0:
				posts.append(us.size())
			us.append(lerpf(stops[i], stops[i + 1], float(k) / n))
	posts.append(us.size())
	us.append(b)
	var r := minf(d * 0.95, (b - a) * 0.5)
	if not only:
		# Свободный край закругляем: у концов точки чаще.
		var more := PackedFloat32Array()
		for x in us:
			more.append(x)
		for k: float in [0.02, 0.08, 0.2, 0.36]:
			more.append(a + r * k)
			more.append(b - r * k)
		more.sort()
		var old := us
		us = PackedFloat32Array()
		for x in more:
			if us.is_empty() or x - us[-1] > 0.012:
				us.append(x)
		var np: Array[int] = []
		for i in posts:
			var bi := 0
			for j in us.size():
				if absf(us[j] - old[i]) < absf(us[bi] - old[i]):
					bi = j
			np.append(bi)
		posts = np
	var ins := PackedVector3Array()
	var outs := PackedVector3Array()
	var mid := Vector3.ZERO
	for x in us:
		var p := at(c, x)
		var k := clampf(minf(x - a, b - x) / maxf(r, 0.01), 0.0, 1.0)
		var e := sqrt(maxf(0.0, 1.0 - (1.0 - k) * (1.0 - k)))
		if int(o.shape) == 1:
			e *= 0.45 + 0.55 * sin(PI * clampf((x - a) / (b - a), 0.0, 1.0))
		var nn := out_of(c, x, d * 0.55 + 0.25)
		ins.append(p)
		outs.append(p - nn * 0.10 if only else p + nn * maxf(0.03, d * e))
		mid += (ins[-1] + outs[-1]) * 0.5 / us.size()
	var y := float(o.y)
	var org := Vector3(mid.x, Shaped.KEEL.x * 0.5 + y, mid.z)
	var pack := func(v: PackedVector3Array) -> Array:
		var l := []
		for p in v:
			l.append_array([snappedf(p.x - mid.x, 0.001), snappedf(p.z - mid.z, 0.001)])
		return l
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for p in outs + ins:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	var data := {"form": "balcony", "keel": s.rid, "y": snappedf(y, 0.01), "a": snappedf(a, 0.01), "b": snappedf(b, 0.01), "dep": d, "shape": int(o.shape), "style": int(o.style), "i": pack.call(ins), "o": pack.call(outs), "posts": posts, "h": float(o.get("h", HIGH)), "doors": o.get("doors", [])}
	if only:
		data.only = true
	if float(o.get("tall", 0.0)) > 0.0:
		data.tall = snappedf(float(o.tall), 0.01)
	if not only:
		# Стены и столбы повторяют наклон борта: куда уходит верх каждой точки края.
		var H := float(data.get("tall", ROOM))
		var top := path(s, y + H)
		var lean := PackedVector3Array()
		for k in us.size():
			var q := at(top, near(top, ins[k])) - ins[k]
			lean.append(mid + (q if q.length() < 1.6 else Vector3.ZERO))
		data.t = pack.call(lean)
	if o.has("walls"):
		# Пролётов могло стать больше: сверяем по месту на контуре.
		var w := []
		for k in stops.size() - 1:
			var c0 := (stops[k] + stops[k + 1]) * 0.5
			var got := ""
			for q: Array in o.walls:
				if c0 > float(q[0]) and c0 < float(q[1]):
					got = q[2]
			w.append([snappedf(stops[k], 0.01), snappedf(stops[k + 1], 0.01), got])
		data.walls = w
	for k: String in ["paint", "paints", "pegs", "nail"]:
		if o.has(k):
			data[k] = o[k]
	for q: Dictionary in data.doors:
		_hang_door(s, c, data, q, org)
	var len := b - a
	var cost := ceili(len * 1.2) if only else ceili(len * (1.4 + d * 1.6))
	data.n = cost
	return {"yard": true, "xf": s.xf * Transform3D(Basis.IDENTITY, org), "size": Vector3(maxf(0.1, hi.x - lo.x), 1.0, maxf(0.1, hi.y - lo.y)), "data": data, "bad": "", "cost": cost, "len": len}


## Дверь стоит на внутреннем крае и повторяет наклон борта.
static func _hang_door(s: Yard.Ship, c: Dictionary, data: Dictionary, q: Dictionary, org: Vector3) -> void:
	var p := at(c, float(q.u))
	var x := (at(c, float(q.u) + 0.2) - at(c, float(q.u) - 0.2)).normalized()
	var top := path(s, float(data.y) + DOOR.y)
	var r := at(top, near(top, p))
	var nn := Vector3(x.z, 0, -x.x)
	q.p = [snappedf(p.x - org.x, 0.001), snappedf(p.z - org.z, 0.001)]
	q.x = [snappedf(x.x, 0.001), snappedf(x.z, 0.001)]
	q.lean = snappedf((r - p).dot(nn), 0.01)


# --- куда ставить


## Уровень палубы или её балок рядом с взглядом.
static func _level(s: Yard.Ship, y: float) -> float:
	var best := -1.0
	var bd := 0.95
	for p in s.decks:
		var d := absf(float(p.data.y) - y)
		if d < bd:
			bd = d
			best = float(p.data.y)
	for p in s.masts:
		if p.data.get("beam", "") in ["cross", "along"]:
			var v := float(p.data.y) + p.size.y * 0.5 + Shaped.THICK
			var d := absf(v - y) + 0.05
			if d < bd:
				bd = d
				best = v
	return best


static func _all(s: Yard.Ship) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for p in s.other:
		if p.data.form == "balcony":
			out.append(p)
	return out


static func plan(s: Yard.Ship, q: Vector3) -> Dictionary:
	var y := _level(s, q.y - Shaped.KEEL.x * 0.5)
	if y < 0.4:
		return Yard._no(s, Lang.t("Балкон крепят к балкам: наведись на борт у палубы или поперечной балки"))
	var c := path(s, y)
	var u := near(c, q)
	var m: PackedFloat32Array = c.marks
	var i := -1
	var bd := 0.4  # на самом углу кормы взгляд попадает между пролётами
	for k in m.size() - 1:
		var d := maxf(0.0, maxf(m[k] - u, u - m[k + 1]))
		if m[k + 1] - m[k] > 0.2 and d < bd:
			bd = d
			i = k
	if i < 0:
		return Yard._no(s, Lang.t("Здесь борта держит штевень: балкон крепят между шпангоутами"))
	# Смотришь на готовый балкон - продолжаем его в ближнюю сторону.
	for p in _all(s):
		if p.data.get("only", false) or absf(float(p.data.y) - y) > 0.3 or m[i] < float(p.data.a) - 0.05 or m[i + 1] > float(p.data.b) + 0.05:
			continue
		var to := 1 if float(p.data.b) - u < u - float(p.data.a) else -1
		for e: int in [to, -to]:
			var k := i
			while k >= 0 and k < m.size() - 1 and m[k] > float(p.data.a) - 0.05 and m[k + 1] < float(p.data.b) + 0.05:
				k += e
			if k >= 0 and k < m.size() - 1:
				i = k
				break
		break
	var a := m[i]
	var b := m[i + 1]
	var o := {"y": y, "a": a, "b": b, "dep": DEPS[dep], "shape": shape, "style": style}
	var swap: Array[Build.Piece] = []
	for p in _all(s):
		if p.data.get("only", false) or absf(float(p.data.y) - y) > 0.3:
			continue
		if a > float(p.data.a) - 0.05 and b < float(p.data.b) + 0.05:
			return Yard._no(s, Lang.t("Балкон здесь уже есть"))
		if absf(float(p.data.b) - a) < 0.3 or absf(float(p.data.a) - b) < 0.3:
			swap.append(p)
	var had := 0
	var ab := Vector2(a, b)
	for p in swap:
		ab = Vector2(minf(ab.x, p.data.a), maxf(ab.y, p.data.b))
		had += int(p.data.n)
		for k: String in ["dep", "shape", "style", "paint", "paints", "doors", "walls", "pegs", "nail"]:
			if p.data.has(k):
				o[k] = p.data[k] if not k in ["doors", "walls"] else (o.get(k, []) as Array) + (p.data[k] as Array).duplicate(true)
	o.a = ab.x
	o.b = ab.y
	o.tall = _above(s, y, ab)
	var r := build(s, c, o)
	r.cost = maxi(1, int(r.cost) - had)
	r.swap = swap
	r.why = Lang.t("Балкон на уровне палубы, перила %s") % STYLES[int(o.style)] if swap.is_empty() else Lang.t("Продолжение галереи: пролёт %s м") % G.fmt(b - a)
	return r


## Перила: у борта - по его верху, посреди палубы - поперёк от борта до борта.
static func plan_rail(s: Yard.Ship, q: Vector3, inside: bool) -> Dictionary:
	var y := q.y - Shaped.KEEL.x * 0.5
	var i := Yard._segment(s, clampf(q.x, float(s.stations[0].x) + 0.01, float(s.stations[-1].x) - 0.01))
	var a := s.stations[i]
	var w := Shaped.breadth(a, y)
	if inside and absf(q.z) < w - 0.5:
		var lv := -1.0
		for p in s.decks:
			if absf(float(p.data.y) - y) < 0.3:
				lv = float(p.data.y)
		if lv < 0.0:
			return Yard._no(s, Lang.t("Перила ставят на палубу или на борт"))
		var st := a
		for z in s.stations:
			if z.has("p") and absf(float(z.x) - q.x) < absf(float(st.x) - q.x):
				st = z
		return cross(s, float(st.x), lv, q.z)
	var top := 1e9
	for z in s.ribs:
		if absf(float(z.data.x) - q.x) < 1.2:
			top = minf(top, minf(float(z.data.top[0]), float(z.data.top[1])))
	if top > 1e8:
		return Yard._no(s, Lang.t("Перила ставят на палубу или на борт"))
	var c := path(s, top)
	var u := near(c, q)
	var m: PackedFloat32Array = c.marks
	var k := -1
	for n in m.size() - 1:
		if u >= m[n] and u <= m[n + 1] and m[n + 1] - m[n] > 0.2:
			k = n
	if k < 0:
		return Yard._no(s, Lang.t("Здесь перилам не на чем стоять"))
	# Высота такая, чтобы вместе с бортом вышло по пояс.
	var deck := 0.0
	for p in s.decks:
		if float(p.data.y) < top + 0.05:
			deck = maxf(deck, float(p.data.y))
	var o := {"y": top, "a": m[k], "b": m[k + 1], "dep": 0.1, "shape": 0, "style": style, "only": true, "h": snappedf(clampf(HIGH - (top - deck), 0.34, HIGH), 0.02)}
	var swap: Array[Build.Piece] = []
	var had := 0
	for p in _all(s):
		if not p.data.get("only", false) or p.data.has("x") or absf(float(p.data.y) - top) > 0.12:
			continue
		if m[k] > float(p.data.a) - 0.05 and m[k + 1] < float(p.data.b) + 0.05:
			return Yard._no(s, Lang.t("Перила здесь уже есть"))
		if absf(float(p.data.b) - m[k]) < 0.3 or absf(float(p.data.a) - m[k + 1]) < 0.3:
			swap.append(p)
			o.a = minf(o.a, p.data.a)
			o.b = maxf(o.b, p.data.b)
			o.style = p.data.style
			had += int(p.data.n)
			for z: String in ["paint", "paints"]:
				if p.data.has(z):
					o[z] = p.data[z]
	var r := build(s, c, o)
	r.cost = maxi(1, int(r.cost) - had)
	r.swap = swap
	r.why = Lang.t("Перила по борту, %s") % STYLES[int(o.style)]
	return r


static func cross(s: Yard.Ship, x: float, y: float, z: float) -> Dictionary:
	var st: Dictionary = {}
	for q in s.stations:
		if absf(float(q.x) - x) < 0.05:
			st = q
	for p in _all(s):
		if p.data.has("x") and absf(float(p.data.x) - x) < 0.3 and absf(float(p.data.y) - y) < 0.3:
			return Yard._no(s, Lang.t("Перила здесь уже есть"))
	var w := Shaped.breadth(st, y) - 0.06
	var c := {"p": PackedVector3Array([Vector3(x, 0, w), Vector3(x, 0, -w)]), "u": PackedFloat32Array([0.0, w * 2.0]), "marks": PackedFloat32Array()}
	var n := maxi(1, roundi(w * 2.0 / 1.3))
	for i in n + 1:
		c.marks.append(w * 2.0 * i / n)
	var r := build(s, c, {"y": y, "a": 0.0, "b": w * 2.0, "dep": 0.1, "shape": 0, "style": style, "only": true})
	r.data.x = x
	r.data.gap = clampi(int((w - z) / (w * 2.0) * n), 0, n - 1) if n > 1 else -1
	r.swap = [] as Array[Build.Piece]
	r.why = Lang.t("Перила поперёк палубы. Проход - там, куда смотришь")
	return r


## Высота до балкона над этим: столбы дотянутся до него.
static func _above(s: Yard.Ship, y: float, ab: Vector2) -> float:
	var best := 0.0
	for p in _all(s):
		var d := float(p.data.y) - y
		if not p.data.get("only", false) and d > 1.4 and d < 3.2 and float(p.data.a) < ab.y and float(p.data.b) > ab.x and (best == 0.0 or d < best):
			best = d - 0.1
	return best


## Поставили новый: старые куски убраны, нижние ярусы дотянули столбы.
static func placed(s: Yard.Ship, data: Dictionary) -> void:
	if data.get("only", false):
		return
	for p in _all(s):
		if p.data.get("only", false) or p.data.has("tall") or float(p.data.y) > float(data.y) - 1.4:
			continue
		var t := _above(s, float(p.data.y), Vector2(p.data.a, p.data.b))
		if t > 0.0:
			var d: Dictionary = p.data.duplicate(true)
			d.tall = snappedf(t, 0.01)
			Yard.replace(p, s.host, d)
	Yard.touch()


## Тот же балкон с другими настройками.
static func remake(s: Yard.Ship, p: Build.Piece, with: Dictionary) -> void:
	var o: Dictionary = p.data.duplicate(true)
	o.merge(with, true)
	if with.size() == 1 and (with.has("style") or with.has("gap")):
		Yard.replace(p, s.host, o)
		Yard.touch()
		return
	var r := build(s, path(s, float(o.y)), o)
	var xf: Transform3D = r.xf
	if s.host:
		xf = s.host.global_transform.affine_inverse() * xf
	Yard.replace(p, s.host, r.data, r.size, xf)
	Yard.touch()


## Прорубить в борту дверь на балкон. at - точка взгляда в осях киля.
static func door(s: Yard.Ship, p: Build.Piece, q: Vector3) -> void:
	var c := path(s, float(p.data.y))
	var u := near(c, q)
	var best := -1.0
	var m: PackedFloat32Array = c.marks
	for i in m.size() - 1:
		if m[i] < float(p.data.a) - 0.05 or m[i + 1] > float(p.data.b) + 0.05 or m[i + 1] - m[i] < 0.72:
			continue
		var x := (m[i] + m[i + 1]) * 0.5
		var w := at(c, x)
		if absf(w.z) < 0.55 and w.x < 0.0 and float(p.data.y) < float(s.keel.data.get("rise", 1.0)):
			x += 0.62 if u > x else -0.62  # посередине транца стоит старнпост
		if best < 0.0 or absf(x - u) < absf(best - u):
			best = x
	if best < 0.0:
		G.say(Lang.t("Между шпангоутами тесно для двери"), "bad")
		return
	var all: Array = (p.data.doors as Array).duplicate(true)
	for d: Dictionary in all:
		if absf(float(d.u) - best) < 0.3:
			G.say(Lang.t("Дверь здесь уже есть"), "bad")
			return
	var o := at(c, best)
	var x := (at(c, best + 0.2) - at(c, best - 0.2)).normalized()
	cut(s, Vector3(o.x, float(p.data.y) + Shaped.KEEL.x * 0.5, o.z), x)
	all.append({"u": snappedf(best, 0.01), "open": false})
	remake(s, p, {"doors": all})
	G.snd.at("crack", s.xf * Vector3(o.x, float(p.data.y), o.z))


## Вырезать в обшивке проём шириной с дверь.
static func cut(s: Yard.Ship, o: Vector3, x: Vector3) -> void:
	var half := DOOR.x * 0.5
	var nn := Vector3(x.z, 0, -x.x)
	for p in s.skins + s.inner:
		if p.data.form == "port":
			continue
		var xf := p.xf if s.host == null else s.host.global_transform * p.xf
		var t := s.xf.affine_inverse() * xf
		var e: Array = p.data.e
		var lo := PackedVector3Array()
		var hi := PackedVector3Array()
		var far := PackedFloat32Array([0.0])
		for i in e.size() / 6:
			lo.append(Vector3(e[i * 6], e[i * 6 + 1], e[i * 6 + 2]))
			hi.append(Vector3(e[i * 6 + 3], e[i * 6 + 4], e[i * 6 + 5]))
			if i > 0:
				far.append(far[-1] + (lo[i] + hi[i]).distance_to(lo[i - 1] + hi[i - 1]) * 0.5)
		var a := 1e9
		var b := -1e9
		for k in 41:
			var f := far[-1] * k / 40.0
			var q := t * ((Yard._along(lo, far, f) + Yard._along(hi, far, f)) * 0.5) - o
			if absf(q.dot(x)) < half and absf(q.dot(nn)) < 1.0 and q.y > 0.02 and q.y < DOOR.y + 0.06:
				a = minf(a, f)
				b = maxf(b, f)
		if b < a:
			continue
		var tips: Array = p.data.get("tips", [0.0, 0.0])
		var keep := []
		if a > 0.1:
			keep.append([0.0, a, [tips[0], 0.0]])
		if far[-1] - b > 0.1:
			keep.append([b, far[-1], [0.0, tips[1]]])
		Yard._rebuild(p, s.host, xf, lo, hi, far, keep)
	Yard.touch()


# --- вид


static func _pts(l: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in l.size() / 2:
		out.append(Vector3(l[i * 2], 0, l[i * 2 + 1]))
	return out


static func soup(s: Shaped.Soup, data: Dictionary) -> void:
	var ins := _pts(data.i)
	var outs := _pts(data.o)
	var only: bool = data.get("only", false)
	var n := outs.size()
	if not only:
		_floor(s, ins, outs)
		_knees(s, data, ins, outs)
	for q: Dictionary in data.get("doors", []):
		_door(s, q)
	_rail(s, data, outs if not only else _mid(ins, outs), n)
	if data.has("walls"):
		_walls(s, data, ins, outs)


static func _mid(a: PackedVector3Array, b: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in a.size():
		out.append((a[i] + b[i]) * 0.5)
	return out


## Настил досками вдоль борта и обвязка по краю, обе гнутые.
static func _floor(s: Shaped.Soup, ins: PackedVector3Array, outs: PackedVector3Array) -> void:
	var n := ins.size()
	var deep := 0.0
	for i in n:
		deep = maxf(deep, ins[i].distance_to(outs[i]))
	var rows := 1 if s.far else maxi(2, roundi(deep / 0.24))
	var t := Shaped.THICK
	for r in rows:
		s.mark("floor:%d" % r)
		var col := Shaped.BOARD * (0.90 + 0.14 * fmod(r * 0.37 + 0.2, 1.0))
		col.a = 1.0
		var a0 := float(r) / rows + 0.008
		var a1 := float(r + 1) / rows - 0.008
		for i in n - 1:
			var p := [ins[i].lerp(outs[i], a0), ins[i + 1].lerp(outs[i + 1], a0), ins[i + 1].lerp(outs[i + 1], a1), ins[i].lerp(outs[i], a1)]
			var mid: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25 - Vector3(0, t * 0.5, 0)
			s.quad(p[0], p[1], p[2], p[3], Vector3.UP, col, 12.0, mid)
			var dn := Vector3(0, -t, 0)
			s.quad(p[0] + dn, p[1] + dn, p[2] + dn, p[3] + dn, Vector3.DOWN, col.darkened(0.15), 12.0, mid)
	s.mark("rim")
	var y := Vector3(0, -t * 0.5 - 0.02, 0)
	strip(s, outs, y, 0.095, 0.105, Shaped.DARK.lightened(0.10), 12.0, 0.7)
	if not s.far:
		strip(s, outs, y + Vector3(0, -0.15, 0), 0.060, 0.055, Shaped.SAPWOOD, 12.0, 0.8)


## Гнутый брус по ломаной: w - полуширина поперёк, h - полувысота.
static func strip(s: Shaped.Soup, p: PackedVector3Array, up: Vector3, w: float, h: float, col: Color, kind: float, box := 0.0) -> void:
	var path := PackedVector3Array()
	var side := []
	var hh := []
	for i in p.size():
		var t := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		path.append(p[i] + up)
		side.append(Vector3(t.z, 0, -t.x) * w)
		hh.append(Vector3(0, h, 0))
	if box > 0.0:
		Shaped.tube(s, path, side, hh, col, kind, 6 if p.size() > 6 else 8, box, 0.8)
	else:
		Shaped._beam(s, path, side, hh, col, kind)


## Гнутые кронштейны под полом.
static func _knees(s: Shaped.Soup, data: Dictionary, ins: PackedVector3Array, outs: PackedVector3Array) -> void:
	var k := 0
	for i: int in data.posts:
		var d := outs[i] - ins[i]
		var L := d.length()
		if L < 0.25:
			continue
		s.mark("knee:%d" % k)
		k += 1
		var x := d / L
		var z := Vector3(-x.z, 0, x.x)
		var H := L * 0.85
		var path := PackedVector3Array()
		var side := []
		var up := []
		for c in 7:
			var a := c / 6.0 * PI * 0.5
			# Дуга от борта вверх и наружу, у борта толще.
			path.append(ins[i] + x * (-0.10 + (L * 0.94 + 0.10) * (1.0 - cos(a))) + Vector3(0, -0.16 - H * (1.0 - sin(a)), 0))
		for c in 7:
			var t := (path[mini(c + 1, 6)] - path[maxi(c - 1, 0)]).normalized()
			side.append(z * 0.05)
			up.append(t.cross(z).normalized() * lerpf(0.10, 0.05, c / 6.0))
		Shaped._beam(s, path, side, up, Shaped.DARK.lightened(0.06), 18.0)
		Shaped._beam(s, PackedVector3Array([ins[i] - x * 0.12 + Vector3(0, -0.13, 0), outs[i] - x * 0.04 + Vector3(0, -0.13, 0)]), [z * 0.05, z * 0.05], [Vector3(0, 0.06, 0), Vector3(0, 0.06, 0)], Shaped.SAPWOOD.darkened(0.12), 18.0)


## Точка ломаной на расстоянии u.
static func _go(p: PackedVector3Array, far: PackedFloat32Array, u: float) -> Array:
	var i := clampi(far.bsearch(u) - 1, 0, p.size() - 2)
	var d := p[i + 1] - p[i]
	return [p[i] + d * clampf((u - far[i]) / maxf(far[i + 1] - far[i], 1e-5), 0.0, 1.0), d.normalized()]


## Точёный столбик: r - радиусы снизу вверх, y - высоты долями.
static func turned(s: Shaped.Soup, at: Vector3, x: Vector3, y0: float, y1: float, form: Array, r: float, col: Color) -> void:
	var z := Vector3(-x.z, 0, x.x)
	var path := PackedVector3Array()
	var a := []
	var b := []
	for q: Vector2 in form:
		path.append(at + Vector3(0, lerpf(y0, y1, q.x), 0))
		a.append(x * q.y * r)
		b.append(z * q.y * r)
	Shaped.tube(s, path, a, b, col, 18.0, 6 if r < 0.052 else 9, 1.0 if form.size() > 2 else 0.6, 0.0)


const VASE: Array = [Vector2(0, 1.0), Vector2(0.10, 0.62), Vector2(0.32, 1.30), Vector2(0.72, 0.60), Vector2(1.0, 0.85)]
const PIN: Array = [Vector2(0, 0.62), Vector2(0.28, 1.0), Vector2(0.64, 0.58), Vector2(1.0, 0.55)]
const PLAIN: Array = [Vector2(0, 1.0), Vector2(1.0, 1.0)]


static func _rail(s: Shaped.Soup, data: Dictionary, p: PackedVector3Array, n: int) -> void:
	var h := float(data.h)
	var st := int(data.style)
	var tall := float(data.get("tall", 0.0))
	var far := PackedFloat32Array([0.0])
	for i in range(1, n):
		far.append(far[-1] + p[i].distance_to(p[i - 1]))
	var posts: Array = data.posts
	var gap := int(data.get("gap", -1))
	var ins := _pts(data.i)
	var k := 0
	for i in posts.size():
		var at := p[int(posts[i])]
		var x := (p[mini(int(posts[i]) + 1, n - 1)] - p[maxi(int(posts[i]) - 1, 0)]).normalized()
		s.mark("post:%d" % i)
		var free: bool = data.get("only", false) or at.distance_to(ins[int(posts[i])]) > 0.2
		var shut := _shut(data, i) or _shut(data, i - 1)
		if data.has("t") and free and (shut or tall > 0.0):
			# Столб галереи до потолка, с наклоном борта и капителью.
			var H := tall if tall > 0.0 else ROOM
			var to := at + Vector3(data.t[int(posts[i]) * 2], H, data.t[int(posts[i]) * 2 + 1])
			var z := Vector3(-x.z, 0, x.x)
			var k2 := (to - at).normalized()
			Shaped._beam(s, PackedVector3Array([at, to]), [x * 0.06, x * 0.06], [z * 0.06, z * 0.06], Shaped.SAPWOOD.darkened(0.06), 18.0)
			Shaped._beam(s, PackedVector3Array([at, at + k2 * 0.12]), [x * 0.085, x * 0.085], [z * 0.085, z * 0.085], Shaped.DARK.lightened(0.06), 18.0)
			Shaped._beam(s, PackedVector3Array([to - k2 * 0.20, to - k2 * 0.10, to]), [x * 0.06, x * 0.075, x * 0.12], [z * 0.06, z * 0.075, z * 0.12], Shaped.DARK.lightened(0.06), 18.0)
			continue
		var hh := tall if tall > 0.0 and free else h + 0.05
		turned(s, at, x, 0.0, hh, PLAIN, 0.055, Shaped.SAPWOOD.darkened(0.06))
		turned(s, at, x, 0.0, 0.10, PLAIN, 0.075, Shaped.DARK.lightened(0.06))
		if tall > 0.0 and free:
			# Столб галереи: сверху капитель под следующий ярус.
			turned(s, at, x, tall - 0.22, tall, [Vector2(0, 1.0), Vector2(0.5, 1.15), Vector2(1.0, 2.0)], 0.055, Shaped.DARK.lightened(0.06))
		else:
			turned(s, at, x, hh, hh + 0.15, [Vector2(0, 0.55), Vector2(0.14, 1.0), Vector2(0.36, 1.42), Vector2(0.60, 1.50), Vector2(0.82, 1.12), Vector2(1.0, 0.25)], 0.055, Shaped.DARK.lightened(0.12))
	for i in posts.size() - 1:
		if i == gap or _shut(data, i):
			continue
		var a := far[int(posts[i])]
		var b := far[int(posts[i + 1])]
		var L := b - a
		if L < 0.12:
			continue
		var seg := PackedVector3Array()
		for j in range(int(posts[i]), int(posts[i + 1]) + 1):
			seg.append(p[j])
		s.mark("hand")
		if st != 4:
			strip(s, seg, Vector3(0, h - 0.01, 0), 0.085, 0.055, Shaped.RAIL, 12.0, 0.8)
			strip(s, seg, Vector3(0, 0.08, 0), 0.055, 0.045, Shaped.RAIL, 12.0, 0.8)
		var y0 := 0.13
		var y1 := h - 0.06
		match st:
			0, 1, 3:
				var m := maxi(2, roundi(L / (0.24 if s.far else 0.27 if st == 0 else 0.25)))
				for j in range(1, m):
					var g := _go(p, far, a + L * j / m)
					s.mark("leg:%d" % k)
					k += 1
					if st == 1:
						turned(s, g[0], g[1], y0, y1, VASE, 0.050, Shaped.SAPWOOD.lightened(0.05))
					else:
						turned(s, g[0], g[1], y0, y1, PIN, 0.055 if st == 0 else 0.040, Shaped.SAPWOOD.lightened(0.05))
				if st == 3 and not s.far:
					# Арочки между балясинами.
					var r := minf(0.16, (y1 - y0) * 0.35)
					for j in m:
						s.mark("arch:%d" % (k + j))
						var arc := PackedVector3Array()
						var sd := []
						var uu := []
						for c in 7:
							var f := c / 6.0
							var g := _go(p, far, a + L * (j + f) / m)
							arc.append((g[0] as Vector3) + Vector3(0, y1 - r + (r - 0.01) * sin(PI * f), 0))
							sd.append(Vector3(-(g[1] as Vector3).z, 0, (g[1] as Vector3).x) * 0.02)
							uu.append(((g[1] as Vector3) * -cos(PI * f) + Vector3(0, sin(PI * f), 0)).normalized() * 0.02)
						Shaped._beam(s, arc, sd, uu, Shaped.SAPWOOD, 12.0)
			2:
				var m := maxi(1, roundi(L / 0.62))
				for j in m:
					for e in 2:
						s.mark("leg:%d" % k)
						k += 1
						var g := _go(p, far, a + L * (j + float(e)) / m)
						var q := _go(p, far, a + L * (j + 1.0 - e) / m)
						var from: Vector3 = g[0] + Vector3(0, y0, 0)
						var to: Vector3 = q[0] + Vector3(0, y1, 0)
						var x := (to - from).normalized()
						var z := Vector3(-(g[1] as Vector3).z, 0, (g[1] as Vector3).x)
						Shaped._beam(s, PackedVector3Array([from, to]), [z * 0.02, z * 0.02], [x.cross(z) * 0.028, x.cross(z) * 0.028], Shaped.SAPWOOD.lightened(0.03 * e), 18.0)
			4:
				for y: float in [h, h * 0.62, h * 0.28]:
					s.mark("rope")
					var last := Vector3.INF
					for c in 7:
						var f := c / 6.0
						var g: Vector3 = _go(p, far, a + L * f)[0] + Vector3(0, y - sin(PI * f) * minf(0.10, L * 0.07), 0)
						if last != Vector3.INF:
							Shaped._cord(s, last, g, 0.026 if y == h else 0.018)
						last = g
			5:
				var m := maxi(2, roundi(L / 0.27))
				for j in m:
					s.mark("leg:%d" % k)
					k += 1
					var g: Vector3 = _go(p, far, a + L * j / m + 0.006)[0]
					var q: Vector3 = _go(p, far, a + L * (j + 1) / m - 0.006)[0]
					var x := (q - g).normalized()
					var z := Vector3(-x.z, 0, x.x)
					Shaped._beam(s, PackedVector3Array([g + Vector3(0, (y0 + y1) * 0.5, 0), q + Vector3(0, (y0 + y1) * 0.5, 0)]), [z * 0.02, z * 0.02], [Vector3(0, (y1 - y0) * 0.5, 0), Vector3(0, (y1 - y0) * 0.5, 0)], Shaped.BOARD * (0.92 + 0.05 * (j % 3)), 18.0)
					# Резной ромб на каждой доске.
					s.mark("carve:%d" % j)
					var c := (g + q) * 0.5 + Vector3(0, (y0 + y1) * 0.5, 0)
					var w := g.distance_to(q) * 0.36
					var t := (y1 - y0) * 0.36
					for e: float in [-1.0, 1.0]:
						var o := z * 0.034 * e
						var v := [c + x * w + o * 0.7, c + Vector3(0, t, 0) + o * 0.7, c - x * w + o * 0.7, c - Vector3(0, t, 0) + o * 0.7]
						for i2 in 4:
							s.tri(c + o * 1.5, v[i2], v[(i2 + 1) % 4], (z * e + ((v[i2] + v[(i2 + 1) % 4]) * 0.5 - c).normalized() * 0.35).normalized(), Shaped.DARK.lightened(0.10), 0.0, c)


static func _shut(data: Dictionary, i: int) -> bool:
	return data.has("walls") and i >= 0 and i < (data.walls as Array).size() and str(data.walls[i][2]) != ""


## Полоса стены между высотами y0 и y1 по гнутому краю, со своей толщиной.
static func _band(s: Shaped.Soup, p: PackedVector3Array, t: PackedVector3Array, H: float, y0: float, y1: float, w: float, col: Color, kind: float) -> void:
	for i in p.size() - 1:
		var x := (p[i + 1] - p[i]).normalized()
		var z := Vector3(-x.z, 0, x.x) * w
		var a := p[i] + t[i] * (y0 / H) + Vector3(0, y0, 0)
		var b := p[i + 1] + t[i + 1] * (y0 / H) + Vector3(0, y0, 0)
		var c := p[i + 1] + t[i + 1] * (y1 / H) + Vector3(0, y1, 0)
		var d := p[i] + t[i] * (y1 / H) + Vector3(0, y1, 0)
		var mid := (a + c) * 0.5
		s.quad(a + z, b + z, c + z, d + z, z, col, kind, mid)
		s.quad(a - z, b - z, c - z, d - z, -z, col.darkened(0.06), kind, mid)
		s.quad(d + z, c + z, c - z, d - z, Vector3.UP, col.darkened(0.10), kind, mid)
		s.quad(a + z, b + z, b - z, a - z, Vector3.DOWN, col.darkened(0.16), kind, mid)


## Та же полоса, но круглым брусом: w - полутолщина.
static func _plump(s: Shaped.Soup, p: PackedVector3Array, t: PackedVector3Array, H: float, y0: float, y1: float, w: float, col: Color, kind: float) -> void:
	var path := PackedVector3Array()
	var side := []
	var up := []
	var m := (y0 + y1) * 0.5
	for i in p.size():
		var x := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		path.append(p[i] + t[i] * (m / H) + Vector3(0, m, 0))
		side.append(Vector3(-x.z, 0, x.x) * w)
		up.append(Vector3(0, (y1 - y0) * 0.5, 0) + t[i] * ((y1 - y0) * 0.5 / H))
	Shaped.tube(s, path, side, up, col, kind, 6 if p.size() > 4 else 8, 0.6, -1.0)


## Закрытая галерея: панель, окно в переплёте, фриз и скат крыши, если выше нет яруса.
static func _walls(s: Shaped.Soup, data: Dictionary, ins: PackedVector3Array, outs: PackedVector3Array) -> void:
	var lean := _pts(data.t)
	var H := float(data.get("tall", ROOM))
	var posts: Array = data.posts
	for i in posts.size() - 1:
		if not _shut(data, i):
			continue
		var p := PackedVector3Array()
		var t := PackedVector3Array()
		var q := PackedVector3Array()
		for j in range(int(posts[i]), int(posts[i + 1]) + 1):
			p.append(outs[j])
			q.append(ins[j])
			t.append(lean[j])
		var win: bool = data.walls[i][2] == "win"
		var lo := 0.72 if win else H
		var n := 1 if s.far else 3 if win else 8
		for r in n:
			s.mark("wall:%d" % (i * 20 + r))
			var col := Shaped.BOARD * (0.90 + 0.12 * fmod(r * 0.37 + i * 0.21, 1.0))
			col.a = 1.0
			_plump(s, p, t, H, 0.01 + (lo - 0.01) * r / n + 0.002, 0.01 + (lo - 0.01) * (r + 1) / n - 0.002, 0.045, col, 12.0)
		if win:
			var hi := H - 0.34
			s.mark("glass:%d" % i)
			if s.far:
				_band(s, p, t, H, lo, hi, 0.008, Color("86bccb"), 16.0)
			s.mark("sash:%d" % i)
			# Переплёт толстый и светлый: рама, перекладина и стойки.
			var c := Shaped.CREAM
			_plump(s, p, t, H, lo - 0.05, lo + 0.07, 0.085, c, 0.0)
			_plump(s, p, t, H, hi - 0.07, hi + 0.05, 0.085, c, 0.0)
			if not s.far:
				_plump(s, p, t, H, lerpf(lo, hi, 0.60) - 0.022, lerpf(lo, hi, 0.60) + 0.022, 0.040, c, 0.0)
			var far := PackedFloat32Array([0.0])
			for j in range(1, p.size()):
				far.append(far[-1] + p[j].distance_to(p[j - 1]))
			var m := 1 if s.far else maxi(2, roundi(far[-1] / 0.36))
			# Вблизи стекло прозрачное: видно и море из каюты, и каюту снаружи. Само стекло выдают косые блики.
			s.mark("glass:%d" % i)
			for j in 0 if s.far else m:
				for e: Array in [[0.24, 0.52, 0.10], [0.44, 0.66, 0.045]]:
					var v := []
					for g: Array in [[e[0], 0.12], [e[0] + e[2], 0.12], [e[1] + e[2], 0.50], [e[1], 0.50]]:
						var w := far[-1] * (j + float(g[0])) / m
						var y := lerpf(lo, hi, float(g[1]) if e[2] > 0.05 else float(g[1]) + 0.06)
						var k := clampi(roundi(w / far[-1] * (p.size() - 1)), 0, p.size() - 1)
						v.append((_go(p, far, w)[0] as Vector3) + t[k] * (y / H) + Vector3(0, y, 0))
					s.quad(v[0], v[1], v[2], v[3], p[0] - q[0], Color("d9eef0"), 0.0, (v[0] + v[2]) * 0.5, 0.0)
			s.mark("sash:%d" % i)
			for j in m + 1:
				var g := _go(p, far, far[-1] * j / m)
				var k := clampi(roundi(float(j) / m * (p.size() - 1)), 0, p.size() - 1)
				var x: Vector3 = g[1]
				var z := Vector3(-x.z, 0, x.x)
				var w := 0.065 if j in [0, m] else 0.026
				Shaped._beam(s, PackedVector3Array([(g[0] as Vector3) + t[k] * (lo / H) + Vector3(0, lo, 0), (g[0] as Vector3) + t[k] * (hi / H) + Vector3(0, hi, 0)]), [x * w, x * w], [z * (0.075 if j in [0, m] else 0.042), z * (0.075 if j in [0, m] else 0.042)], c, 0.0)
			s.mark("frieze:%d" % i)
			_plump(s, p, t, H, hi + 0.04, H - 0.06, 0.050, Shaped.SAPWOOD, 12.0)
		s.mark("cornice")
		_plump(s, p, t, H, H - 0.13, H + 0.03, 0.130, Shaped.DARK.lightened(0.08), 12.0)
		if data.has("tall"):
			continue
		# Крыша скатом от борта.
		for r in 4:
			s.mark("roof:%d" % r)
			for j in p.size() - 1:
				var v := []
				for k: int in [j, j + 1]:
					var o := p[k] + t[k] + (p[k] - q[k]).normalized() * 0.14 + Vector3(0, H - 0.02, 0)
					var u := q[k] + t[k] + Vector3(0, H + 0.42, 0)
					v.append(o.lerp(u, r / 4.0) + Vector3(0, 0.03 * r, 0))
					v.append(o.lerp(u, (r + 1.08) / 4.0) + Vector3(0, 0.03 * r, 0))
				var col := Shaped.DARK.lightened(0.05 + 0.05 * (r % 2))
				var mid: Vector3 = (v[0] + v[3]) * 0.5
				s.quad(v[0], v[2], v[3], v[1], Vector3.UP, col, 12.0, mid)
				var dn := Vector3(0, -0.045, 0)
				s.quad(v[0] + dn, v[2] + dn, v[3] + dn, v[1] + dn, Vector3.DOWN, col.darkened(0.2), 12.0, mid)
				s.quad(v[0], v[2], v[2] + dn, v[0] + dn, (p[j] - q[j]).normalized(), col.darkened(0.12), 12.0, mid)


static func _door(s: Shaped.Soup, q: Dictionary) -> void:
	var p := Vector3(q.p[0], 0, q.p[1])
	var x := Vector3(q.x[0], 0, q.x[1])
	var nn := Vector3(x.z, 0, -x.x)
	var up := (Vector3(0, DOOR.y, 0) + nn * float(q.lean)).normalized()
	var w := DOOR.x * 0.5
	s.mark("frame")
	for e: float in [-1.0, 1.0]:
		Shaped._beam(s, PackedVector3Array([p + x * w * e, p + x * w * e + up * (DOOR.y + 0.08)]), [x * 0.055, x * 0.055], [nn * 0.10, nn * 0.10], Shaped.DARK.lightened(0.08), 18.0)
	var t := p + up * (DOOR.y + 0.10)
	Shaped._beam(s, PackedVector3Array([t - x * (w + 0.12), t + x * (w + 0.12)]), [up * 0.10, up * 0.10], [nn * 0.13, nn * 0.13], Shaped.DARK.lightened(0.08), 12.0)
	var turn := Basis(up, -1.85 if q.get("open", false) else 0.0)
	var hx := turn * x
	var hn := turn * nn
	var o := p - x * (w - 0.05) + nn * 0.02
	for k in 3:
		s.mark("door:%d" % k)
		var c := o + hx * ((k + 0.5) * (DOOR.x - 0.11) / 3.0)
		Shaped._beam(s, PackedVector3Array([c + up * 0.02, c + up * (DOOR.y - 0.02)]), [hx * ((DOOR.x - 0.11) / 6.0 - 0.005), hx * ((DOOR.x - 0.11) / 6.0 - 0.005)], [hn * 0.025, hn * 0.025], Shaped.BOARD * (0.86 + 0.06 * k), 18.0)
	for y: float in [0.3, DOOR.y - 0.3]:
		s.mark("bar")
		Shaped._beam(s, PackedVector3Array([o + up * y + hx * 0.03 + hn * 0.03, o + up * y + hx * (DOOR.x - 0.16) + hn * 0.03]), [up * 0.05, up * 0.05], [hn * 0.015, hn * 0.015], Color(0.36, 0.37, 0.40), 0.0)


# --- столкновения


static func shapes(data: Dictionary) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	var ins := _pts(data.i)
	var outs := _pts(data.o)
	var only: bool = data.get("only", false)
	var h := float(data.h)
	var n := outs.size()
	var posts: Array = data.posts
	var gap := int(data.get("gap", -1))
	var i := 0
	while i < n - 1:
		var j := mini(i + 1, n - 1)
		while j < n - 1 and outs[i].distance_to(outs[j]) < 0.42 and not j in posts:
			j += 1
		if not only:
			var c := ConvexPolygonShape3D.new()
			c.points = PackedVector3Array([ins[i], ins[j], outs[i], outs[j], ins[i] - Vector3(0, 0.12, 0), ins[j] - Vector3(0, 0.12, 0), outs[i] - Vector3(0, 0.12, 0), outs[j] - Vector3(0, 0.12, 0)])
			out.append(c)
		var open := gap >= 0 and i >= int(posts[gap]) and j <= int(posts[gap + 1])
		if not open and (only or outs[i].distance_to(ins[i]) > 0.2 or outs[j].distance_to(ins[j]) > 0.2):
			var a := outs[i] if not only else (ins[i] + outs[i]) * 0.5
			var b := outs[j] if not only else (ins[j] + outs[j]) * 0.5
			var bay := 0
			for k in posts.size() - 1:
				if i >= int(posts[k]) and j <= int(posts[k + 1]):
					bay = k
			if _shut(data, bay):
				var H := float(data.get("tall", ROOM))
				var c := _wall(a, b, H)
				var pts := c.points
				var ta := Vector3(data.t[i * 2], 0, data.t[i * 2 + 1])
				var tb := Vector3(data.t[j * 2], 0, data.t[j * 2 + 1])
				for k in 4:
					pts[4 + k] += ta if k < 2 else tb
				c.points = pts
				out.append(c)
				if not data.has("tall"):
					var roof := ConvexPolygonShape3D.new()
					var u := Vector3(0, H + 0.42, 0)
					var v := Vector3(0, H, 0)
					roof.points = PackedVector3Array([ins[i] + ta + u, ins[j] + tb + u, a + ta + v, b + tb + v, ins[i] + ta + u - Vector3(0, 0.06, 0), ins[j] + tb + u - Vector3(0, 0.06, 0), a + ta + v - Vector3(0, 0.06, 0), b + tb + v - Vector3(0, 0.06, 0)])
					out.append(roof)
			else:
				out.append(_wall(a, b, h))
		i = j
	for q: Dictionary in data.get("doors", []):
		out.append(leaf(q))
	return out


static func leaf(q: Dictionary) -> ConvexPolygonShape3D:
	var p := Vector3(q.p[0], 0, q.p[1])
	var x := Vector3(q.x[0], 0, q.x[1])
	var nn := Vector3(x.z, 0, -x.x)
	var up := (Vector3(0, DOOR.y, 0) + nn * float(q.lean)).normalized()
	var turn := Basis(up, -1.85 if q.get("open", false) else 0.0)
	var o := p - x * DOOR.x * 0.5
	var c := o + turn * x * DOOR.x * 0.5
	return Shaped._hull_of(c, c + up * DOOR.y, turn * x * DOOR.x * 0.5, turn * nn * 0.03)


static func _wall(a: Vector3, b: Vector3, h: float) -> ConvexPolygonShape3D:
	var x := (b - a).normalized()
	var z := Vector3(-x.z, 0, x.x) * 0.035
	var c := ConvexPolygonShape3D.new()
	c.points = PackedVector3Array([a + z, a - z, b + z, b - z, a + z + Vector3(0, h, 0), a - z + Vector3(0, h, 0), b + z + Vector3(0, h, 0), b - z + Vector3(0, h, 0)])
	return c


# --- кнопки


static func bay_at(data: Dictionary, q: Vector3) -> int:
	var outs := _pts(data.o)
	var best := 0
	var bd := 1e9
	for i in outs.size():
		var d := Vector2(outs[i].x - q.x, outs[i].z - q.z).length()
		if d < bd:
			bd = d
			best = i
	for k in (data.posts as Array).size() - 1:
		if best <= int(data.posts[k + 1]):
			return k
	return 0


## Поставить в пролёты окна или стены, либо вернуть перила. Окно - две доски и стекло, стена - три доски.
static func close_bay(s: Yard.Ship, p: Build.Piece, bays: Array, what: String) -> void:
	var b := G.player.bag
	var w: Array = p.data.get("walls", []).duplicate(true)
	if w.is_empty():
		var n := (p.data.posts as Array).size() - 1
		var c := path(s, float(p.data.y))
		var stops := PackedFloat32Array([float(p.data.a)])
		for m: float in c.marks:
			if m > float(p.data.a) + 0.12 and m < float(p.data.b) - 0.12:
				stops.append(m)
		stops.append(float(p.data.b))
		for i in n:
			w.append([stops[mini(i, stops.size() - 2)], stops[mini(i + 1, stops.size() - 1)], ""])
	var done := 0
	for i: int in bays:
		if i >= w.size() or str(w[i][2]) == what:
			continue
		var need: Dictionary = {"win": {"plank": 2, "glass": 1}, "wall": {"plank": 3}}.get(what, {})
		var no := ""
		for id: String in need:
			if b.have(id) < int(need[id]):
				no = id
		if no != "":
			G.say(Lang.t("Не хватает: %s") % Lang.low(Items.title(no)), "bad")
			break
		for id: String in need:
			b.spend(id, int(need[id]))
		if what == "":
			b.gain({"id": "plank", "n": 2})
		w[i][2] = what
		done += 1
	if done == 0:
		return
	remake(s, p, {"walls": w})
	G.snd.at("nail", G.player.global_position)


## Настройки того, что держишь в руках: листаются до установки.
static func modes(a: Acts, rail: bool) -> void:
	a.list.append(Acts.act(Lang.t("Перила: %s") % STYLES[style], "@turn", "", 0.0, func() -> void: style = (style + 1) % STYLES.size()))
	if not rail:
		a.list.append(Acts.act(Lang.t("Вынос %s м") % G.fmt(DEPS[dep]), "@tilt", "", 0.0, func() -> void: dep = (dep + 1) % DEPS.size()))
		a.list.append(Acts.act(Lang.t("Форма: %s") % SHAPES[shape], "@tilt", "", 0.0, func() -> void: shape = (shape + 1) % SHAPES.size()))


## Готовый балкон: поменять перила и вынос, прорубить дверь, открыть её.
static func options(a: Acts, q: Build.Piece) -> void:
	var s := Yard.ship_of(q)
	if s == null:
		return
	var p: Build.Piece = q.v._real(q) if q.v else q
	var hit: Vector3 = s.xf.affine_inverse() * (a.hit.position as Vector3)
	var only: bool = p.data.get("only", false)
	a.label = "%s, %s" % [Lang.t("Перила") if only else Lang.t("Балкон"), STYLES[int(p.data.style)]]
	var me := q.xf.affine_inverse() * (a.hit.position as Vector3)
	for i in (p.data.get("doors", []) as Array).size():
		var d: Dictionary = p.data.doors[i]
		if Vector2(me.x - float(d.p[0]), me.z - float(d.p[1])).length() < 1.0 and me.y > 0.06:
			var open: bool = d.get("open", false)
			a.list.append(Acts.act(Lang.t("Закрыть") if open else Lang.t("Открыть"), "@hand", "take", 0.3, func() -> void:
				var o: Dictionary = p.data.duplicate(true)
				o.doors[i].open = not open
				Yard.replace(p, s.host, o)
				Yard.touch()
				G.snd.at("door_close" if open else "door_open", q.xf.origin), true))
	if not only:
		var bay := bay_at(p.data, me)
		var cur: String = str(p.data.walls[bay][2]) if _shut(p.data, bay) else ""
		var next: String = ["", "win", "wall"][(["", "win", "wall"].find(cur) + 1) % 3]
		a.label += Lang.t("\nЭтот пролёт: %s") % WALL[cur]
		a.list.append(Acts.act(Lang.t("Пролёт: %s") % WALL[next], "window" if next == "win" else "plank", "put", 0.6, func() -> void: close_bay(s, p, [bay], next)))
		if a.hand_id() in ["plank", "window", "glass"] and next == "win":
			a.list.append(Acts.act(Lang.t("Закрыть всю окнами"), "window", "put", 1.4, func() -> void: close_bay(s, p, range((p.data.posts as Array).size() - 1), "win")))
	if a.hand_kind() in ["axe", "saw", "hammer"]:
		a.list.append(Acts.act(Lang.t("Сменить перила"), "@turn", "", 0.4, func() -> void: remake(s, p, {"style": (int(p.data.style) + 1) % STYLES.size()})))
		if not only:
			a.list.append(Acts.act(Lang.t("Прорубить дверь"), a.hand_id(), "strike", 1.0, func() -> void: door(s, p, hit)))
	elif p.data.has("gap"):
		a.list.append(Acts.act(Lang.t("Проход дальше"), "@turn", "", 0.3, func() -> void: remake(s, p, {"gap": (int(p.data.gap) + 1) % ((p.data.posts as Array).size() - 1)})))
