class_name Detour
## Что ещё нельзя пройти насквозь, кроме домов: заложенное судно, шалаши и палатки, козлы, изгороди и постройки игрока, лодки и
## плоты на берегу, штабеля у воды, огонь. Людям это даёт следы для Route - обходят заранее и с ближней стороны.
##
## След: [обратное место, полуширина, полуглубина, место, дверь (нет), род, высота земли]. Род: ship, hut или пусто.
## Следы построек считаются по участкам 16 м и живут, пока участок не тронут: на ходу здесь только выборка.

const FAR := 40.0  # дальше об этом не думают
const LOW := 0.42  # ниже перешагивают
const TALL := 1.6  # выше проходят под
const MOST := 36  # следов в один расчёт
const MANY := 70  # деталей больше - следы берём по клеткам
const CELL := 0.5
const SHIP: Array[String] = ["keel", "rib", "deck", "skin", "bulk", "inner", "trim", "thwart", "transom", "gun", "stem"]

static var _of := {}  # участок -> [какой он был, следы]
static var _hull := {}  # киль -> [когда считали, сколько деталей рядом, след]


## Следы вокруг человека, которые могут мешать на пути к to, ближние первыми.
static func near(at: Vector3, to: Vector3) -> Array:
	var out := []
	var mid := Vector2(at.x, at.z)
	var end := G.flat(to)
	if mid.distance_to(end) > FAR:
		end = mid + (end - mid).normalized() * FAR
	var c := Build.region_of(at)
	var budget := 2  # больше двух участков за раз не пересчитываем
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			for dy in range(-1, 2):
				var k := c + Vector3i(dx, dy, dz)
				var r: Variant = G.build._regions.get(k)
				if r == null or (r.free as Array).is_empty():
					continue
				var m: Array = _of.get(k, [])
				if m.is_empty() or m[0] != r.rev:
					if budget > 0 and Time.get_ticks_msec() > int(r.get("tread", 0)):
						budget -= 1
						r.tread = Time.get_ticks_msec() + 1200  # стройка рядом идёт без остановки: чаще не нужно
						m = [r.rev, _region(r.free)]
						_of[k] = m
				if not m.is_empty():
					_sift(out, m[1], mid, end, at.y)
	_sift(out, _ships(at), mid, end, at.y)
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and not v.lost and G.flat(v.global_position).distance_to(mid) < FAR + v._len * 0.5 and v.linear_velocity.length_squared() < 0.09:
			var y := G.world.top(v.global_position.x, v.global_position.z)
			if G.world.water_level(v.global_position.x, v.global_position.z) - y < 1.0 and v.global_position.y - y < 3.5:
				var f := (v.global_basis.z * Vector3(1, 0, 1)).normalized()
				_sift(out, [_slab(Transform3D(Basis(Vector3.UP.cross(f), Vector3.UP, f), Vector3(v.global_position.x, y, v.global_position.z)), v._wide * 0.5, v._len * 0.5, "")], mid, end, at.y)
	for n: Node in G.tree.get_nodes_in_group("hurdle"):
		_sift(out, [n.call("hurdle")], mid, end, at.y)
	for f in G.fires.list:
		if f.host == null and not f.boxed() and G.flat(f.global_position).distance_squared_to(mid) < FAR * FAR:
			_sift(out, [_slab(Transform3D(Basis.IDENTITY, f.global_position), 0.42, 0.42, "")], mid, end, at.y)
	_sift(out, heaps(), mid, end, at.y)
	if out.size() > MOST:
		out.sort_custom(func(a: Array, b: Array) -> bool: return Route.gap(a, at) < Route.gap(b, at))
		out.resize(MOST)
	return out


static var short := false  # не все участки у дороги посчитаны
static var _own := {}  # участок -> [какой он был, следы, когда можно пересчитать]


## Стены, изгороди и прочее деревенское у дороги, кроме домов и стройки (их следы - в known): загон, ограда, острог, прилавок.
## Проходы и ворота остаются: каждая стенка - свой след. Участки у самых ног считает сразу, дальние - по одному за вызов, кто дольше ждёт;
## не успел - ставит short, и дорогу скоро прикинут снова.
static func folk(v: Dictionary, known: Array, at: Vector3, to: Vector3) -> Array:
	var out := []
	var mid := G.flat(at)
	var end := G.flat(to)
	if mid.distance_to(end) > FAR * 0.6:
		end = mid + (end - mid).normalized() * FAR * 0.6
	var now := Time.get_ticks_msec()
	var here := G.flat(at)
	var keys := {}
	var late := Vector3i.ZERO  # дальний участок, который дольше всех ждёт пересчёта
	var wait := INF
	var gaps := 0
	for i in ceili(mid.distance_to(end) / 8.0) + 1:
		var p := mid.move_toward(end, i * 8.0)
		var c := Build.region_of(Vector3(p.x, at.y, p.y))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					var k := c + Vector3i(dx, dy, dz)
					var r: Variant = G.build._regions.get(k)
					if keys.has(k) or r == null or (r.ids as Array).size() == (r.free as Array).size():
						continue
					keys[k] = true
					var m: Array = _own.get(k, [])
					if not m.is_empty() and (m[0] == r.rev or now < int(m[2])):
						continue
					# До участка ближе шести метров: в эти стены упрётся прямо сейчас.
					var lo := Vector2(k.x, k.z) * Build.REGION
					if here.distance_to(here.clamp(lo, lo + Vector2.ONE * Build.REGION)) < 6.0 and k.y == Build.region_of(at).y:
						_own[k] = [r.rev, _region(_apart(v, r.ids)), now + 2500]
						continue
					var due := 0.0 if m.is_empty() else float(m[2])
					gaps += int(m.is_empty())
					if due < wait:
						wait = due
						late = k
	if wait < INF:
		gaps -= int(not _own.has(late))
		var r: Dictionary = G.build._regions[late]
		_own[late] = [r.rev, _region(_apart(v, r.ids)), now + 5000]
	short = gaps > 0
	for k: Vector3i in keys:
		if _own.has(k):
			_sift(out, _own[k][1], mid, end, at.y)
	# Стройка целиком - один след. Но кто внутри неё или идёт внутрь, тому нужны сами стенки.
	known = known.filter(func(h: Array) -> bool: return Route.gap(h, at) >= -0.02 and Route.gap(h, to) >= -0.02)
	return out.filter(func(r: Array) -> bool: return not known.any(func(h: Array) -> bool: return Route.gap(h, (r[3] as Transform3D).origin) < 0.25))


## Деревенские детали участка, что стоят не в доме.
static func _apart(v: Dictionary, ids: Array) -> Array:
	var homes: Array[Vector3] = []
	var done: Array = v.get("done", [])
	var plots: Array = v.get("plots", [])
	for i in mini(done.size(), plots.size()):
		if not done[i] in Route.OPEN:
			homes.append(G.vec(plots[i]))
	return ids.filter(func(id: int) -> bool:
		var p: Build.Piece = G.build.parts.get(id)
		return p != null and p.folk > 0 and p.v == null and p.item != "door" and not p.data.has("gate") and not homes.any(func(o: Vector3) -> bool: return G.flat(o - p.xf.origin).length() < 5.0))


static var _heap := []
static var _heap_t := 0


## Высокое на земле, что не часть постройки: кучи брёвен, ящики. Что ниже Person.STEP, перешагивают. Положили или убрали - видно
## через секунду.
static func heaps() -> Array:
	var now := Time.get_ticks_msec()
	if now < _heap_t:
		return _heap
	_heap_t = now + 1000
	var all := []
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or b.linear_velocity.length_squared() > 0.1 or all.size() > 80:
			continue
		var xf := b.global_transform
		if xf.origin.distance_squared_to(G.player.global_position) > 3600.0:
			continue
		var s := b._size * 0.5
		var tall := absf(xf.basis.x.y) * s.x + absf(xf.basis.y.y) * s.y + absf(xf.basis.z.y) * s.z
		var g := G.world.top(xf.origin.x, xf.origin.z)
		if xf.origin.y + tall - g < Person.STEP or xf.origin.y - tall - g > 1.4:
			continue
		var x := ((xf.basis.x if absf(xf.basis.x.y) < 0.7 else xf.basis.z) * Vector3(1, 0, 1)).normalized()
		var z := x.cross(Vector3.UP)
		var hx := absf(xf.basis.x.dot(x)) * s.x + absf(xf.basis.y.dot(x)) * s.y + absf(xf.basis.z.dot(x)) * s.z
		var hz := absf(xf.basis.x.dot(z)) * s.x + absf(xf.basis.y.dot(z)) * s.y + absf(xf.basis.z.dot(z)) * s.z
		all.append(_slab(Transform3D(Basis(x, Vector3.UP, z), Vector3(xf.origin.x, g, xf.origin.z)), hx, hz, ""))
	_heap = _lump(all)
	return _heap


static func _slab(xf: Transform3D, hx: float, hz: float, kind: String) -> Array:
	return [xf.affine_inverse(), hx, hz, xf, Vector3.INF, kind, xf.origin.y]


## След коробки столкновений. Пусто - её сейчас нет.
static func box(n: Node3D, cs: CollisionShape3D) -> Array:
	if cs.disabled or not n.is_inside_tree():
		return []
	var s := (cs.shape as BoxShape3D).size
	var xf := n.global_transform * cs.transform
	var x := (xf.basis.x * Vector3(1, 0, 1)).normalized()
	return _slab(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), xf.origin - Vector3(0, s.y * 0.5, 0)), s.x * 0.5, s.z * 0.5, "")


## Отобрать те, что рядом с дорогой и на той же высоте.
static func _sift(out: Array, all: Array, a: Vector2, b: Vector2, y: float) -> void:
	for r: Array in all:
		if r.is_empty():
			continue
		var c := G.flat((r[3] as Transform3D).origin)
		var far := 7.0 + maxf(r[1], r[2])
		if c.distance_squared_to(Geometry2D.get_closest_point_to_segment(c, a, b)) < far * far and absf(float(r[6]) - y) < (3.0 if r[5] == "ship" else 1.7):
			out.append(r)


# --- постройки


## Следы одного участка.
static func _region(ids: Array) -> Array:
	var foot := []
	for id: int in ids:
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or Shaped.of(p.data) or p.item in ["rug", "rope", "hammock"]:
			continue
		var b := p.xf.basis
		var o := p.xf.origin
		var g := G.world.top(o.x, o.z)
		var hy := (absf(b.x.y) * p.size.x + absf(b.y.y) * p.size.y + absf(b.z.y) * p.size.z) * 0.5
		if o.y + hy - g < LOW or o.y - hy - g > TALL:
			continue
		if absf(b.y.y) > 0.9 and p.size.y < 0.3 and p.size.x * p.size.z > 0.4 and p.fix == "":
			continue  # настил: по нему ходят
		var x := (b.x if absf(b.x.y) < 0.8 else b.z) * Vector3(1, 0, 1)
		x = x.normalized()
		var z := x.cross(Vector3.UP)
		var hx := (absf(b.x.dot(x)) * p.size.x + absf(b.y.dot(x)) * p.size.y + absf(b.z.dot(x)) * p.size.z) * 0.5
		var hz := (absf(b.x.dot(z)) * p.size.x + absf(b.y.dot(z)) * p.size.y + absf(b.z.dot(z)) * p.size.z) * 0.5
		var tent: bool = p.data.has("tent") or p.data.has("halt") or p.data.has("trek") or p.item in ["bough", "bough_fir"]
		foot.append(_slab(Transform3D(Basis(x, Vector3.UP, z), Vector3(o.x, g, o.z)), hx, hz, "hut" if tent else ""))
	return _lump(foot) if foot.size() <= MANY else _raster(foot)


## Соседние детали - одно целое, если вместе они занимают немногим больше, чем порознь: шалаш - один след, а угол изгороди - два.
static func _lump(all: Array) -> Array:
	var out := []
	var own: Array[float] = []
	all.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) * float(a[2]) > float(b[1]) * float(b[2]))
	for r: Array in all:
		var into := -1
		var best := []
		var area := maxf(float(r[1]) * float(r[2]) * 4.0, 0.12)
		for i in out.size():
			var o: Array = out[i]
			if o[5] != r[5] or Route.gap(o, (r[3] as Transform3D).origin) > 0.9 + maxf(r[1], r[2]):
				continue
			var l := (o[0] as Transform3D) * (r[3] as Transform3D)
			var h := Vector2(absf(l.basis.x.x) * float(r[1]) + absf(l.basis.z.x) * float(r[2]), absf(l.basis.x.z) * float(r[1]) + absf(l.basis.z.z) * float(r[2]))
			var a := Vector2(minf(-float(o[1]), l.origin.x - h.x), minf(-float(o[2]), l.origin.z - h.y))
			var z := Vector2(maxf(float(o[1]), l.origin.x + h.x), maxf(float(o[2]), l.origin.z + h.y))
			var s := (z.x - a.x) * (z.y - a.y)
			if s > (own[i] + area) * 1.5 + (3.0 if r[5] == "hut" else 1.2):
				continue
			var c: Transform3D = (o[3] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3((a.x + z.x) * 0.5, 0, (a.y + z.y) * 0.5))
			best = _slab(c, (z.x - a.x) * 0.5, (z.y - a.y) * 0.5, r[5])
			into = i
			break
		if into < 0:
			out.append(r)
			own.append(area)
		else:
			out[into] = best
			own[into] += area
	return out


## Деталей много: отмечаем занятые клетки и собираем их в прямоугольники.
static func _raster(all: Array) -> Array:
	var on := {}
	for r: Array in all:
		var xf: Transform3D = r[3]
		var nx := maxi(1, ceili(float(r[1]) * 2.0 / CELL))
		var nz := maxi(1, ceili(float(r[2]) * 2.0 / CELL))
		for i in nx:
			for j in nz:
				var p := xf * Vector3(((i + 0.5) / nx * 2.0 - 1.0) * float(r[1]), 0, ((j + 0.5) / nz * 2.0 - 1.0) * float(r[2]))
				on[Vector2i(floori(p.x / CELL), floori(p.z / CELL))] = [p.y, r[5]]
	var out := []
	var keys := on.keys()
	keys.sort()
	for k: Vector2i in keys:
		if not on.has(k):
			continue
		var e: Array = on[k]
		var w := 1
		while on.has(k + Vector2i(0, w)):
			w += 1
		var d := 1
		while true:
			var full := true
			for j in w:
				full = full and on.has(k + Vector2i(d, j))
			if not full:
				break
			d += 1
		for i in d:
			for j in w:
				on.erase(k + Vector2i(i, j))
		out.append(_slab(Transform3D(Basis.IDENTITY, Vector3((k.x + d * 0.5) * CELL, e[0], (k.y + w * 0.5) * CELL)), d * CELL * 0.5, w * CELL * 0.5, e[1]))
	return out


# --- суда на стапеле


## Следы всех заложенных корпусов поблизости: киль по длине, шпангоуты с обшивкой и подпорки по ширине.
static func _ships(at: Vector3) -> Array:
	var out := []
	for id in G.build.keels:
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.xf.origin.distance_to(at) < FAR + p.size.x * 0.5:
			out.append(ship(p))
	return out


static func ship(keel: Build.Piece) -> Array:
	var now := Time.get_ticks_msec()
	var m: Array = _hull.get(keel.id, [])
	if not m.is_empty() and int(m[0]) > now:
		return m[1]
	if _hull.size() > 60:
		_hull.clear()
	var f := (keel.xf.basis.x * Vector3(1, 0, 1)).normalized()
	var g := G.world.top(keel.xf.origin.x, keel.xf.origin.z)
	var xf := Transform3D(Basis(f, Vector3.UP, f.cross(Vector3.UP)), Vector3(keel.xf.origin.x, g, keel.xf.origin.z))
	var back := xf.affine_inverse()
	var half := keel.size.x * 0.5
	# Лежни под килем торчат в обе стороны: они без столкновений, но сквозь них тоже не ходят.
	var foot := maxf(0.5, float(keel.data.get("w", 0.6)) * 0.8) if float(keel.data.get("legs", 0.0)) > 0.02 else 0.3
	var ends := _ends(keel, xf.origin.y)
	var lo := Vector2(ends.x - 0.12, -foot)
	var hi := Vector2(ends.y + 0.12, foot)
	for id in G.build.structure.near(keel.xf.origin, half + 3.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.data.get("form", "") in ["slipway", "keel"] or Rig.soft(p):
			continue
		var o := back * p.xf.origin
		if absf(o.x) > half + 0.6 or absf(o.z) > maxf(4.5, half * 0.4):
			continue
		var b := (back * p.xf).basis
		var hy := (absf(b.x.y) * p.size.x + absf(b.y.y) * p.size.y + absf(b.z.y) * p.size.z) * 0.5
		if p.xf.origin.y - hy - g > 1.9 or p.xf.origin.y + hy - g < 0.25:
			continue
		var hz := (absf(b.x.z) * p.size.x + absf(b.y.z) * p.size.y + absf(b.z.z) * p.size.z) * 0.5
		if p.data.has("form"):
			hz = maxf(hz, float(p.data.get("w", 0.0))) if p.data.form == "rib" else minf(hz, 0.6)
		elif hz > 2.6 or absf(o.z) - hz > 1.8:
			continue  # не подпорка, а своя вещь по соседству
		lo.y = minf(lo.y, o.z - hz)
		hi.y = maxf(hi.y, o.z + hz)
	var mid := xf * Transform3D(Basis.IDENTITY, Vector3((lo.x + hi.x) * 0.5, 0, (lo.y + hi.y) * 0.5))
	var out := _slab(mid, (hi.x - lo.x) * 0.5, (hi.y - lo.y) * 0.5, "ship")
	_hull[keel.id] = [now + 3000, out]
	return out


static var _tips := {}


## Докуда киль со штевнями тянется вдоль судна на высоте человека: нос загибается вперёд и нависает.
static func _ends(keel: Build.Piece, ground: float) -> Vector2:
	if _tips.has(keel.id):
		return _tips[keel.id]
	if _tips.size() > 60:
		_tips.clear()
	var out := Vector2(-keel.size.x * 0.5, keel.size.x * 0.5)
	for s in G.build.solids(keel):
		if s is ConvexPolygonShape3D:
			for p in (s as ConvexPolygonShape3D).points:
				if keel.xf.origin.y + p.y - ground < 1.95:
					out = Vector2(minf(out.x, p.x), maxf(out.y, p.x))
	_tips[keel.id] = out
	return out


## Судно, в чьём следе (или ближе m к нему) эта точка. Пусто - ничьё.
static func ship_at(p: Vector3, m := 0.0) -> Array:
	for r: Array in _ships(p):
		if Route.gap(r, p) < m and absf(float(r[6]) - p.y) < 3.0:
			return r
	return []


## Где встать у судна, если место работы внутри его следа: снаружи, поближе к делу, посуху и по возможности со своей стороны.
static func stand(r: Array, p: Vector3, from: Vector3, m := 0.6) -> Vector3:
	var q: Vector3 = (r[0] as Transform3D) * p
	var hx := float(r[1]) + m
	var hz := float(r[2]) + m
	var best := p
	var bs := 1e9
	for e: Vector3 in [Vector3(q.x, 0, hz), Vector3(q.x, 0, -hz), Vector3(hx, 0, q.z), Vector3(-hx, 0, q.z)]:
		e.x = clampf(e.x, -hx, hx)
		e.z = clampf(e.z, -hz, hz)
		var o: Vector3 = (r[3] as Transform3D) * e
		o.y = G.world.top(o.x, o.z)
		var s := G.flat(Vector3(e.x - q.x, 0, e.z - q.z)).length() + 0.12 * G.flat(o - from).length()
		if G.world.water_level(o.x, o.z) - o.y > 0.7:
			s += 100.0
		if s < bs:
			bs = s
			best = o
	return best


## Выйти изнутри: в проём или через низкое, а нет такого - прямо через борт, лишь бы не остаться там.
static func leave(r: Array, p: Vector3) -> PackedVector3Array:
	var way := Route.leave(r, p)
	if way.is_empty():
		var o := stand(r, p, p, 0.5)
		way = PackedVector3Array([o + Vector3(0, 0.03, 0)])
	return way


# --- шалаш


## Вход в шалаш: открытый торец под коньком, ближний к p. Точка снаружи, у самого входа.
static func mouth(r: Array, p: Vector3) -> Vector3:
	var long := float(r[1]) >= float(r[2])
	var best := p
	var bs := 1e9
	for e: float in [-1.0, 1.0]:
		var o: Vector3 = (r[3] as Transform3D) * (Vector3(e * (float(r[1]) + 0.55), 0, 0) if long else Vector3(0, 0, e * (float(r[2]) + 0.55)))
		var d := G.flat(o - p).length()
		if d < bs:
			bs = d
			best = o
	best.y = G.world.top(best.x, best.z) + 0.03
	return best


## Под низкой ли крышей эта точка: в шалаше не выпрямиться.
static func hut_at(p: Vector3, m := -0.05) -> Array:
	var c := Build.region_of(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for dy in range(-1, 2):
				var k := c + Vector3i(dx, dy, dz)
				if not _of.has(k) or not G.build._regions.has(k) or (G.build._regions[k].free as Array).is_empty():
					continue
				for r: Array in _of[k][1]:
					if r[5] == "hut" and Route.gap(r, p) < m and absf(float(r[6]) - p.y) < 1.2:
						return r
	return []
