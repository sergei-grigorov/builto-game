class_name Layout
extends RefCounted
## Планировка поселений 16-18 века. Хутор - несколько дворов у колодца. Деревня вытянута вдоль дороги, посередине луг.
## Село и городок стоят на перекрёстке: главная улица, от неё переулки. Город - те же улицы, только плотно и вниз к набережной.
## Дороги приходят от соседей и сами становятся улицами. Считается в рабочем потоке и только для мест, которых игрок ещё не видел:
## стоящие поселения (без v.hist) размечает прежний Quarter.plan.

const YARDS: Array = [[2, 4], [8, 26], [50, 110], [150, 190]]  # дворов: хутор, деревня, село или городок, город
const OWN: Array[int] = [4, 6, 9, 10]  # сколько из них стоит у луга отдельными постройками, см. Folk._find_place
const CORE: Array[float] = [21.0, 25.0, 30.0, 35.0]  # луг или площадь: здесь ставит дома Folk
const ROAD: Array[float] = [1.5, 1.9, 2.5, 2.8]  # половина ширины главной улицы
const GAP: Array = [[7.0, 12.0], [4.0, 8.0], [1.4, 3.6], [0.4, 0.9]]  # просвет между дворами
const BACK: Array[float] = [3.0, 2.4, 1.1, 0.5]  # палисадник перед домом
const MILE := 760.0  # до скольких метров к соседу ведёт дорога
const STEP := 10.0


static func fits(v: Dictionary) -> bool:
	return not v.get("wild", false) and G.rules >= 3


## Ступень места: какой её задумала судьба или какой оно уже доросло.
static func tier(v: Dictionary) -> int:
	return maxi(Fate.rank(v), 3 if v.get("city", false) else 2 if v.get("town", false) else 0)


## Сколько дворов это место наберёт со временем. Кочевья и свайные деревни больших не бывают.
static func most(v: Dictionary) -> int:
	var t := tier(v)
	var k := Ages.vigor(v)
	var n: int = int(YARDS[t][0]) + int((int(YARDS[t][1]) - int(YARDS[t][0])) * k)
	return mini(n, 24) if v.style == "tent" and not v.get("city", false) else n


## Сколько домов вдоль улиц нужно сейчас: почти все были с самого начала, остальные ставят, когда становится тесно.
static func want(v: Dictionary) -> int:
	var t := tier(v)
	if t == 0:
		return 0
	var n := most(v)
	var folk := ceili(int(v.pop) / 2.6)
	return maxi(0, clampi(folk, int(n * 0.85), n) - OWN[t])


# --- дороги


## Куда от этого места ведут дороги: ближайшие соседи по разным сторонам.
static func links(v: Dictionary) -> Array:
	var out := []
	var c := G.flat(v.p)
	for w in G.folk.around(v.p, 2, true, true):
		var d := G.flat(w.p) - c
		if w.id == v.id or w.get("wild", false) or d.length() > MILE or d.length() < 60.0 or w.has("folks"):
			continue
		if out.any(func(q: Array) -> bool: return absf((Vector2(q[1], q[2]) - c).angle_to(d)) < 0.9):
			continue
		out.append([w.id, w.p.x, w.p.z])
		if out.size() >= [1, 2, 4, 4][tier(v)]:
			break
	return out


## Дорога между двумя местами: обходит воду и крутые склоны. Из какого бы конца ни считали, выходит одна и та же.
static func road(a: Vector2, b: Vector2) -> PackedVector2Array:
	var turn := a.x > b.x or a.x == b.x and a.y > b.y
	if turn:
		var t := a
		a = b
		b = t
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * 90.0
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * 90.0
	var n := Vector2i(((hi - lo) / STEP).ceil())
	var g := AStarGrid2D.new()
	g.region = Rect2i(Vector2i.ZERO, n + Vector2i.ONE)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	var w := G.world
	var h := PackedFloat32Array()
	h.resize((n.x + 1) * (n.y + 1))
	for y in n.y + 1:
		for x in n.x + 1:
			var p := lo + Vector2(x, y) * STEP
			h[y * (n.x + 1) + x] = w.height(p.x, p.y)
			if wet(p.x, p.y, 0.25) or hole(p.x, p.y):
				g.set_point_solid(Vector2i(x, y))
	for y in n.y + 1:
		for x in n.x + 1:
			var o := h[y * (n.x + 1) + x]
			var s := 0.0
			for q: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var e := Vector2i(clampi(x + q.x, 0, n.x), clampi(y + q.y, 0, n.y))
				s = maxf(s, absf(h[e.y * (n.x + 1) + e.x] - o))
			if s > 7.0:
				g.set_point_solid(Vector2i(x, y))
			else:
				g.set_point_weight_scale(Vector2i(x, y), 1.0 + s * s * 0.6)
	var from := Vector2i(((a - lo) / STEP).round())
	var to := Vector2i(((b - lo) / STEP).round())
	g.set_point_solid(from, false)
	g.set_point_solid(to, false)
	var got := g.get_id_path(from, to)
	if got.size() < 3:
		return PackedVector2Array()
	var out := PackedVector2Array([a])
	for i in range(2, got.size() - 2, 2):
		out.append(lo + Vector2(got[i]) * STEP)
	out.append(b)
	out = soft(soft(out))
	for p in out:
		if wet(p.x, p.y, 0.05):
			return PackedVector2Array()
	if turn:
		out.reverse()
	return out


## Срезать углы ломаной, концы на месте.
static func soft(a: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([a[0]])
	for i in a.size() - 1:
		out.append(a[i].lerp(a[i + 1], 0.25))
		out.append(a[i].lerp(a[i + 1], 0.75))
	out.append(a[-1])
	return out


static func wet(x: float, z: float, dry: float) -> bool:
	var l := G.world.water_level(x, z)
	return l > -900.0 and l > G.world.height(x, z) - dry


## Открыт ли здесь вход в пещеру или вырыта яма. Тонкая корка над пустотой - тот же вход: в полуметре земли сетка уже дырявая, и рядом
## со входом свод всегда такой.
static func hole(x: float, z: float) -> bool:
	return G.world.hollow(x, z, 2.5)


## То же под всей постройкой: пробы через метр, вход в пещеру бывает уже дома. spare - запас: ставят строже, чем потом
## проверяют, иначе между пробами остался бы тонкий край свода.
static func over_hole(o: Spot, spare := 0.8) -> bool:
	var f := Vector2(sin(o.yaw), cos(o.yaw))
	var n := ceili(o.h.x * 2.0 + 1.0)
	var m := ceili(o.h.y * 2.0 + 1.0)
	for i in n + 1:
		for k in m + 1:
			var p := o.c + o.x * (2.0 * i / n - 1.0) * (o.h.x + 0.5) + f * (2.0 * k / m - 1.0) * (o.h.y + 0.5)
			if G.world.hollow(p.x, p.y, 2.5 + spare):
				return true
	return false


## Нет ли провала ближе r: пробы через четыре метра, вход уже четырёх метров почти не бывает.
static func holed(c: Vector2, r: float) -> bool:
	if hole(c.x, c.y):
		return true
	var ring := 4.0
	while ring <= r:
		var n := ceili(TAU * ring / 4.0)
		for i in n:
			var a := TAU * i / n
			if hole(c.x + cos(a) * ring, c.y + sin(a) * ring):
				return true
		ring += 4.0
	return false


## Улица сама ищет, где ровнее: шаг за шагом, понемногу сворачивая. Упёрлась в воду или кручу - кончилась.
static func grow(from: Vector2, dir: Vector2, long: float, rnd: RandomNumberGenerator, used: Array) -> PackedVector2Array:
	var out := PackedVector2Array([from])
	var p := from
	var d := dir.normalized()
	var bend := rnd.randf_range(-0.03, 0.03)
	while long > 0.0:
		var best := Vector2.ZERO
		var bs := 1e9
		var h := G.world.height(p.x, p.y)
		for a: float in [0.0, -0.1, 0.1, -0.22, 0.22]:
			var e := d.rotated(a + bend)
			var q := p + e * 8.0
			var f := p + e * 15.0
			if wet(q.x, q.y, 0.4) or wet(f.x, f.y, 0.1) or hole(q.x, q.y) or absf(G.world.height(q.x, q.y) - h) > 2.4:
				continue
			var s := absf(G.world.height(q.x, q.y) - h) + absf(G.world.height(f.x, f.y) - h) * 0.4 + absf(a) * 2.5
			if s < bs:
				bs = s
				best = e
		if best == Vector2.ZERO or out.size() > 2 and used.any(func(u: Array) -> bool: return (p + best * 8.0).distance_to(Vector2(u[0], u[1])) < float(u[2]) * 0.7):
			break
		d = best
		p += d * 8.0
		out.append(p)
		long -= 8.0
	return out


# --- участки


class Street:
	var pts: PackedVector2Array
	var half := 1.5
	var len := 0.0
	var end := 0.0  # докуда дошли дома
	var main := false  # главная видна вся, переулок - докуда застроен

	func _init(p: PackedVector2Array, h: float, e := 0.0, m := false) -> void:
		pts = p
		half = h
		end = e
		main = m
		for i in p.size() - 1:
			len += p[i].distance_to(p[i + 1])

	## [точка, направление] на расстоянии s от начала.
	func at(s: float) -> Array:
		for i in pts.size() - 1:
			var l := pts[i].distance_to(pts[i + 1])
			if s <= l or i == pts.size() - 2:
				return [pts[i].lerp(pts[i + 1], s / maxf(l, 0.01)), (pts[i + 1] - pts[i]).normalized()]
			s -= l
		return [pts[0], Vector2.RIGHT]


## Место под постройкой: середина, полуоси и направление вдоль улицы.
class Spot:
	var c: Vector2
	var x: Vector2
	var h: Vector2
	var yaw := 0.0

	func near(p: Vector2, r: float) -> bool:
		var o := p - c
		var a := absf(o.dot(x)) - h.x
		var b := absf(o.dot(x.orthogonal())) - h.y
		return Vector2(maxf(a, 0.0), maxf(b, 0.0)).length() < r

	func cross(q: Spot, gap: float) -> bool:
		var o := q.c - c
		if o.length() > h.length() + q.h.length() + gap:
			return false
		for k: Array in [[x, h.x, h.y, q], [x.orthogonal(), h.y, h.x, q]]:
			var n: Vector2 = k[0]
			if absf(o.dot(n)) > float(k[1]) + gap + q.h.x * absf(q.x.dot(n)) + q.h.y * absf(q.x.orthogonal().dot(n)):
				return false
		for i in 2:
			var n := q.x if i == 0 else q.x.orthogonal()
			if absf(o.dot(n)) > (q.h.x if i == 0 else q.h.y) + gap + h.x * absf(x.dot(n)) + h.y * absf(x.orthogonal().dot(n)):
				return false
		return true


## Общественные постройки: [вид, место: 0 - у площади, 1 - вместе с домами, 2 - на краю, 3 - на отшибе на высоком месте].
static func civic(job: Dictionary) -> Array:
	var r := func(k: String) -> float: return float(absi(hash(str(job.id) + k)) % 1000) / 1000.0
	if job.style == "tent":
		return []
	match int(job.tier):
		0:
			return ([["granary", 2]] if r.call("gr") < 0.6 else []) + ([["chapel", 2]] if r.call("ch") < 0.2 else [])
		1:
			return [["church_wood", 0] if r.call("ch") < 0.35 else ["chapel", 0]] + ([["tavern", 1]] if r.call("tv") < 0.5 else []) + [["granary", 1], ["threshing", 2]] + ([["windmill", 3]] if r.call("ml") < 0.45 else [])
		2:
			return [["church" if job.style == "stone" else "church_wood", 0], ["market_hall", 0], ["tavern", 0], ["forge", 2], ["bakery", 1], ["granary", 1], ["stable", 1], ["brewery", 2], ["granary", 2], ["threshing", 2], ["windmill", 3]] + ([["inn", 1]] if r.call("in") < 0.5 else []) + ([["school", 1]] if r.call("sc") < 0.4 else [])
	return [["church", 0], ["townhall", 0], ["market_hall", 0], ["inn", 0], ["tavern", 1], ["bakery", 1], ["school", 1], ["guardhouse", 1], ["tavern", 1], ["bakery", 1], ["stable", 1], ["brewery", 2], ["barracks", 2], ["infirmary", 2], ["forge", 2], ["inn", 2], ["windmill", 3], ["windmill", 3]]


## Разметить место. job: id, style, fire, tier, links, sea - место под порт, used - занятое кругами [x, z, r], have - прежние участки,
## streets - прежние улицы. n - сколько домов добавить, build - какие общественные постройки. Отдаёт {lots, streets, ways}.
static func plan(job: Dictionary, n: int, build: Array, size: Callable, pick: Callable) -> Dictionary:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = hash([str(job.id), "streets", (job.have as Array).size()])
	var t := int(job.tier)
	var c := G.flat(job.fire)
	var used: Array = job.used
	var ways: Array = job.get("ways", [])
	var streets: Array[Street] = []
	if (job.streets as Array).is_empty():
		var net := frame(job, c, mini(3, t + 1) if t < 2 else t, rnd)  # с запасом: хутор ещё вырастет в деревню
		streets = net[0]
		ways = net[1]
	else:
		for q: Array in job.streets:
			streets.append(Street.new(unpack(q[0]), float(q[1]), float(q[2]), q[3] == true))
	var taken: Array[Spot] = []
	for l: Array in job.have:
		taken.append(spot(Vector2(l[0], l[2]), float(l[3]), size.call(l[4]), -Quarter.fore_of(l[4])))
	var out := []
	if t == 3:
		_quay(job, streets, taken, used, out)
	# С какой точки каждой стороны каждой улицы продолжать. Ставим всегда там, где ближе к середине.
	var front := []
	for s in streets:
		for e: float in [-1.0, 1.0]:
			front.append([s, e, 0.0, s.at(0.0)[0].distance_to(c) + _aside(s, t)])
	var early := build.filter(func(q: Array) -> bool: return int(q[1]) == 0)
	var mid := build.filter(func(q: Array) -> bool: return int(q[1]) == 1)
	var late := build.filter(func(q: Array) -> bool: return int(q[1]) == 2)
	var homes := 0
	var before: Array = (job.have as Array).map(func(l: Array) -> String: return l[4])
	var guard := 0
	while guard < 9000:
		guard += 1
		var key := ""
		var from: Array = []
		if not early.is_empty():
			key = early[0][0]
			from = early
		elif not mid.is_empty() and homes >= (build.size() - mid.size()) * maxi(1, n / maxi(4, build.size() * 2)):
			key = mid[0][0]
			from = mid
		elif homes < n:
			pass
		elif not late.is_empty():
			key = late[0][0]
			from = late
		else:
			break
		if key != "":
			key = Publics.key_of(key, job.style)
		else:
			key = pick.call(homes, before)
		var foot: Vector2 = size.call(key)
		var got: Array = seat(front, foot, streets, taken, used, c, t, rnd, key[0] == "p")
		if got.is_empty():
			if from.is_empty():
				break  # улицы кончились
			from.pop_front()  # большой постройке места нет
			for f: Array in front:
				f[2] = 0.0
				f[3] = 0.0
			continue
		if not from.is_empty():
			from.pop_front()
			# Место у площади занято большим - дома всё равно начинают от середины.
		else:
			homes += 1
			before.append(key)
		var q: Spot = got[0]
		taken.append(q)
		var at := q.c + Vector2(sin(q.yaw), cos(q.yaw)) * Quarter.fore_of(key)
		out.append([snappedf(at.x, 0.01), got[1], snappedf(at.y, 0.01), snappedf(q.yaw, 0.001), key, got[2], 0])
	for q: Array in build:
		if int(q[1]) == 3:
			var l := lonely(Publics.key_of(q[0], job.style), size, streets, taken, used, c, t)
			if not l.is_empty():
				out.append(l)
	if t == 3 and (job.streets as Array).is_empty():
		_wall(job, streets, ways, taken, used, c, out)
	job.fresh = out
	var acres := Acres.plan(job, streets, ways, taken, rnd) if (job.streets as Array).is_empty() or job.get("fields", false) else []
	return {"acres": acres, "lots": out, "homes": homes, "streets": streets.map(func(s: Street) -> Array: return [pack(s.pts), s.half, snappedf(s.end, 0.1), s.main]), "ways": ways}


## Первая линия у воды: склады, таможня и контора порта лицом к набережной.
static func _quay(job: Dictionary, streets: Array[Street], taken: Array[Spot], used: Array, out: Array) -> void:
	if job.style == "tent" or not (job.have as Array).is_empty():
		return
	var kinds := ["customs", "warehouse", "warehouse", "port_office", "warehouse", "warehouse", "warehouse", "warehouse"]
	for g: Array in job.get("quay", []):
		var f: Transform3D = g[0]
		var x := 0.0
		for i in 14:
			if kinds.is_empty():
				return
			var key := Publics.key_of(kinds[0], job.style)
			var foot := Publics.plot(key)
			x = (i / 2 + 0.5) * 14.5 * (1.0 if i % 2 == 0 else -1.0)
			if absf(x) + foot.x * 0.5 > float(g[1]) * 0.5 + 6.0:
				break
			var p := f * Vector3(x, 0, Port.DEEP + 6.5 + foot.y * 0.5)
			var o := spot(G.flat(p), f.basis.get_euler().y, foot, 0.0)
			var got := level(o, true) if clear(o, streets, taken, used, 3) else []
			if got.is_empty():
				continue
			kinds.pop_front()
			taken.append(o)
			out.append([snappedf(o.c.x, 0.01), got[0], snappedf(o.c.y, 0.01), snappedf(o.yaw, 0.001), key, got[1], 0])


## Стена или вал вокруг города: по околице, где дорога - ворота, на углах башни. Что вырастет потом снаружи - предместье.
static func _wall(job: Dictionary, streets: Array[Street], ways: Array, taken: Array[Spot], used: Array, c: Vector2, out: Array) -> void:
	if job.style == "tent":
		return
	var pts := PackedVector2Array()
	for q in taken:
		if q.c.distance_to(c) < 175.0 and not (q.h.x > 6.9 and q.h.x < 7.1 and q.h.y == q.h.x):  # мельница остаётся за валом
			for e: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				pts.append(q.c + q.x * q.h.x * e.x + Vector2(sin(q.yaw), cos(q.yaw)) * q.h.y * e.y)
	if pts.size() < 12:
		return
	var grown := Geometry2D.offset_polygon(Geometry2D.convex_hull(pts), 13.0, Geometry2D.JOIN_ROUND)
	if grown.is_empty():
		return
	var ring := Street.new(grown[0] + PackedVector2Array([grown[0][0]]), 0.0)
	var roads: Array[Street] = []
	for s in streets:
		if s.main:
			roads.append(s)
	for a: Array in ways:
		roads.append(Street.new(unpack(a), 1.4))
	# Сперва ворота, между ними - звенья впритык.
	var cuts: Array[float] = []
	var d := 0.0
	while d < ring.len:
		var a: Vector2 = ring.at(d)[0]
		var b: Vector2 = ring.at(d + 1.0)[0]
		for s in roads:
			for i in s.pts.size() - 1:
				var hit: Variant = Geometry2D.segment_intersects_segment(a, b, s.pts[i], s.pts[i + 1])
				if hit != null and not cuts.any(func(q: float) -> bool: return absf(q - d) < 22.0):
					cuts.append(d)
					_link(ring, d, "gate", job, taken, used, c, out)
		d += 1.0
	cuts.sort()
	var kind := "wall" if job.style in ["stone", "adobe"] else "rampart"
	var gate := 4.5 if not cuts.is_empty() else 0.0
	if cuts.is_empty():
		cuts.append(0.0)
	for i in cuts.size():
		# Крайние звенья - впритык к воротам, остальные между ними поровну: лучше внахлёст, чем дыра в стене.
		var from := cuts[i] + gate + Publics.SLOT * 0.5
		var to := (cuts[i + 1] if i + 1 < cuts.size() else cuts[0] + ring.len) - gate - Publics.SLOT * 0.5
		var n := maxi(1, ceili((to - from) / Publics.SLOT) + 1)
		for k in n:
			var at := fposmod(lerpf(from, to, float(k) / (n - 1) if n > 1 else 0.5), ring.len)
			_link(ring, at, "tower" if k % 9 == 4 else kind, job, taken, used, c, out)


static func _link(ring: Street, d: float, kind: String, job: Dictionary, taken: Array[Spot], used: Array, c: Vector2, out: Array) -> void:
	var a: Vector2 = ring.at(maxf(d - 3.0, 0.0))[0]
	var b: Vector2 = ring.at(minf(d + 3.0, ring.len))[0]
	var p: Vector2 = ring.at(d)[0]
	var n := (b - a).normalized().orthogonal()
	if n.dot(p - c) < 0.0:
		n = -n
	# Лицом наружу: фасад смотрит в -z.
	var key := Publics.key_of(kind, job.style)
	var o := spot(p, atan2(-n.x, -n.y), Publics.size_of(key), 0.0)
	for u: Array in used:
		if o.near(Vector2(u[0], u[1]), float(u[2]) - 3.0):
			return
	for q in taken:
		if (kind != "gate" and absf(q.h.x - o.h.x) > 0.1 or q.h.x > 6.0) and o.cross(q, -0.6):
			return
	var lo := 1e9
	var hi := -1e9
	for i in 3:
		for k in 3:
			var q := o.c + o.x * (i - 1) * o.h.x + Vector2(sin(o.yaw), cos(o.yaw)) * (k - 1) * o.h.y
			if wet(q.x, q.y, 0.3):
				return
			lo = minf(lo, G.world.height(q.x, q.y))
			hi = maxf(hi, G.world.height(q.x, q.y))
	if hi - lo > 3.4 or over_hole(o):
		return
	taken.append(o)
	# Звенья идут за склоном: каждое стоит на средней высоте, а не на верхней.
	var y := lo + 0.12 if kind == "gate" else lerpf(lo, hi, 0.5)
	out.append([snappedf(p.x, 0.01), snappedf(y, 0.01), snappedf(p.y, 0.01), snappedf(o.yaw, 0.001), key, snappedf(y - lo + 0.9, 0.1), 0])


## Сетка улиц: дороги к соседям внутри места - это главные улицы, недостающие стороны продлеваются сами, от них переулки.
static func frame(job: Dictionary, c: Vector2, t: int, rnd: RandomNumberGenerator) -> Array:
	var streets: Array[Street] = []
	var ways := []
	var reach: float = [40.0, 150.0, 170.0, 210.0][t]
	var dirs: Array[Vector2] = []
	for q: Array in job.links:
		var a := road(c, Vector2(q[1], q[2]))
		if a.is_empty():
			continue
		var s := Street.new(a, ROAD[t])
		var cut := minf(reach, s.len * 0.42)
		var near := PackedVector2Array()
		var far := PackedVector2Array()
		var d := 0.0
		while d < s.len:
			if d <= cut:
				near.append(s.at(d)[0])
			if d >= cut - 0.1:
				far.append(s.at(d)[0])
			d += 6.0
		far.append(a[-1])
		var e: Vector2 = (s.at(30.0)[0] as Vector2) - c
		if near.size() < 2 or dirs.any(func(o: Vector2) -> bool: return absf(o.angle_to(e)) < 0.6):
			continue
		dirs.append(e)
		streets.append(Street.new(near, ROAD[t], 0.0, true))
		ways.append(pack(far))
	if job.get("sea") is Vector2:
		# Город живёт портом: главная улица спускается к набережной.
		var e: Vector2 = job.sea - c
		if e.length() > 12.0 and not dirs.any(func(o: Vector2) -> bool: return absf(o.angle_to(e)) < 0.45):
			dirs.append(e)
			streets.append(Street.new(grow(c, e, e.length(), rnd, []), ROAD[t], 0.0, true))
	var need: int = [1, 2, 3, 4][t]
	var a0 := (dirs[0].angle() + PI) if dirs.size() == 1 else float(job.get("along", float(job.a0)))
	for i in 8:
		if dirs.size() >= need:
			break
		var e := Vector2.from_angle(a0 + [0.0, PI, PI * 0.5, -PI * 0.5, 0.7, -0.7, 2.4, -2.4][i] + rnd.randf_range(-0.12, 0.12))
		if dirs.any(func(o: Vector2) -> bool: return absf(o.angle_to(e)) < 0.75):
			continue
		var g := grow(c, e, reach, rnd, job.used)
		if g.size() < 4:
			continue
		dirs.append(e)
		streets.append(Street.new(g, ROAD[t], CORE[t], t > 0))
	if t < 1:
		return [streets, ways]
	# Переулки: в деревне один-два, в городе через каждые три-пять домов, и от длинных - ещё.
	var pitch: float = [0.0, 78.0, 34.0, 27.0][t]
	var line: Array[Street] = streets.duplicate()
	for depth in ([0, 1, 2, 2][t]):
		var next: Array[Street] = []
		for s in line:
			var d: float = (CORE[t] + 6.0 if depth == 0 else pitch * 0.9) + rnd.randf_range(0.0, 10.0)
			while d < s.len - 8.0:
				var q := s.at(d)
				for e: float in [-1.0, 1.0]:
					if t == 1 and rnd.randf() < 0.55:
						continue
					var dir := (q[1] as Vector2).orthogonal() * e
					if depth > 0 and (((q[0] as Vector2) + dir * 30.0).distance_to(c) < (q[0] as Vector2).distance_to(c) - 24.0):
						continue
					var g := grow(q[0], dir.rotated(rnd.randf_range(-0.12, 0.12)), [0.0, 60.0, 84.0, 96.0][t] * rnd.randf_range(0.7, 1.1), rnd, job.used)
					g = trim(g, streets + next, pitch * 0.62)
					if g.size() > 3:
						next.append(Street.new(g, ROAD[t] * 0.62))
				d += pitch * rnd.randf_range(0.85, 1.3)
		streets.append_array(next)
		line = next
	return [streets, ways]


## Переулок не идёт впритык к другой улице: дошёл до неё - выходит на неё и кончается.
static func trim(g: PackedVector2Array, all: Array, gap: float) -> PackedVector2Array:
	var out := PackedVector2Array([g[0]])
	for i in range(1, g.size()):
		for s: Street in all:
			for k in s.pts.size() - 1:
				var hit: Variant = Geometry2D.segment_intersects_segment(g[i - 1], g[i], s.pts[k], s.pts[k + 1])
				if hit != null and i > 1:
					out.append(hit)
					return out
				# Рядом и вдоль - лишняя улица. Поперёк пройдёт.
				if i > 2 and absf((g[i] - g[i - 1]).normalized().dot((s.pts[k + 1] - s.pts[k]).normalized())) > 0.7 and Geometry2D.get_closest_point_to_segment(g[i], s.pts[k], s.pts[k + 1]).distance_to(g[i]) < gap:
					return out
		out.append(g[i])
	return out


## Сперва застраивают главную улицу, переулки потом: деревня вытягивается вдоль дороги, город растёт во все стороны.
static func _aside(s: Street, t: int) -> float:
	return 0.0 if s.main else [90.0, 90.0, 14.0, 4.0][t]


static func spot(c: Vector2, yaw: float, foot: Vector2, front: float) -> Spot:
	var s := Spot.new()
	s.yaw = yaw
	s.x = Vector2(cos(yaw), -sin(yaw))
	s.h = foot * 0.5
	s.c = c + Vector2(sin(yaw), cos(yaw)) * front
	return s


## Ближайшее к середине свободное место вдоль улиц: [место, высота пола, глубина цоколя].
static func seat(front: Array, foot: Vector2, streets: Array[Street], taken: Array[Spot], used: Array, c: Vector2, t: int, rnd: RandomNumberGenerator, big: bool) -> Array:
	var tries := 0
	while tries < 900:
		tries += 1
		var f: Array = []
		for q: Array in front:
			if float(q[2]) < (q[0] as Street).len and (f.is_empty() or float(q[3]) < float(f[3])):
				f = q
		if f.is_empty():
			return []
		var s: Street = f[0]
		var mid := float(f[2]) + foot.x * 0.5
		var q := s.at(mid)
		var dir: Vector2 = (q[1] as Vector2).orthogonal() * float(f[1])  # от улицы к дому
		var at: Vector2 = (q[0] as Vector2) + dir * (s.half + BACK[t] * rnd.randf_range(0.8, 1.35) + foot.y * 0.5)
		var o := spot(at, atan2(dir.x, dir.y) + rnd.randf_range(-0.035, 0.035), foot, 0.0)
		var got := level(o, big) if at.distance_to(c) > CORE[t] + foot.y * 0.4 and mid + foot.x * 0.5 < s.len + 4.0 and clear(o, streets, taken, used, t) else []
		if got.is_empty():
			f[2] = float(f[2]) + 3.0
			f[3] = (s.at(float(f[2]))[0] as Vector2).distance_to(c) + _aside(s, t)
			continue
		f[2] = float(f[2]) + foot.x + rnd.randf_range(GAP[t][0], GAP[t][1])
		f[3] = (s.at(float(f[2]))[0] as Vector2).distance_to(c) + _aside(s, t)
		s.end = maxf(s.end, float(f[2]))
		return [o] + got
	return []


static func clear(o: Spot, streets: Array[Street], taken: Array[Spot], used: Array, t: int) -> bool:
	for u: Array in used:
		if o.near(Vector2(u[0], u[1]), float(u[2])):
			return false
	for q in taken:
		if o.cross(q, 0.3 if t == 3 else 0.8):
			return false
	for s in streets:
		for i in s.pts.size() - 1:
			var a := s.pts[i]
			var b := s.pts[i + 1]
			if Geometry2D.get_closest_point_to_segment(o.c, a, b).distance_to(o.c) > o.h.length() + 4.0:
				continue
			for k in 5:
				if o.near(a.lerp(b, k / 4.0), s.half + 0.1):
					return false
	return true


## Сухо ли и ровно ли под постройкой: [высота пола, глубина цоколя] или пусто.
static func level(o: Spot, big := false, spare := 0.8) -> Array:
	var lo := 1e9
	var hi := -1e9
	for i in 5:  # не только углы: лужа или горб бывают и посередине
		for k in 5:
			var p := o.c + o.x * (i * 0.5 - 1.0) * o.h.x + Vector2(sin(o.yaw), cos(o.yaw)) * (k * 0.5 - 1.0) * o.h.y
			var h := G.world.height(p.x, p.y)
			if wet(p.x, p.y, 0.5):
				return []
			lo = minf(lo, h)
			hi = maxf(hi, h)
	if hi - lo > (2.8 if big else 1.5) or over_hole(o, spare):
		return []
	return [snappedf(hi + 0.10, 0.01), snappedf(hi - lo + 0.7, 0.1)]


## Мельница: на самом высоком открытом месте за околицей.
static func lonely(key: String, size: Callable, streets: Array[Street], taken: Array[Spot], used: Array, c: Vector2, t: int) -> Array:
	var r := CORE[t]
	for q in taken:
		r = maxf(r, q.c.distance_to(c) * 0.8)
	var best := []
	var bs := -1e9
	for i in 20:
		for k in 3:
			var a := TAU * i / 20.0
			var p := c + Vector2.from_angle(a) * (r + 18.0 + k * 14.0)
			var h := G.world.height(p.x, p.y)
			if h - k * 1.5 <= bs:
				continue
			var o := spot(p, atan2(p.x - c.x, p.y - c.y), size.call(key), 0.0)
			if taken.any(func(q: Spot) -> bool: return o.cross(q, 14.0)) or not clear(o, streets, taken, used, t):
				continue
			var got := level(o)
			if not got.is_empty():
				bs = h - k * 1.5
				best = [o, got]
	if best.is_empty():
		return []
	var b: Spot = best[0]
	taken.append(b)
	return [snappedf(b.c.x, 0.01), best[1][0], snappedf(b.c.y, 0.01), snappedf(b.yaw, 0.001), key, best[1][1], 0]


## Место обжито и тесно - со временем поднимается на ступень: хутор становится деревней, деревня - селом. Не у всех.
static func thrive(v: Dictionary, dt: float) -> void:
	if not v.has("hist") or tier(v) > 1 or Fate.holds(v) or Ages.vigor(v) < 0.45:
		return
	v.cramped = maxf(0.0, float(v.get("cramped", 0.0)) + (dt if Kin.room(v) < 2 else -dt * 0.5))
	if float(v.cramped) > [10.0, 24.0][tier(v)]:
		v.cramped = 0.0
		v.climb = int(v.get("climb", 0)) + 1
		if v.get("seen", false) and Fate.near(v, 420.0):
			G.say((Lang.t("%s: хутор разросся в деревню") if tier(v) == 1 else Lang.t("%s: деревня разрослась в село")) % v.name, "ok")


## Сколько народу живёт в новом месте с самого начала: семья на двор, старшие и младшие вместе.
static func souls(v: Dictionary) -> int:
	return mini(int(G.folk.homes(v) * 2.2), int(Folk.crowd(v) * 0.9))


static func pack(a: PackedVector2Array) -> Array:
	var out := []
	for p in a:
		out.append(snappedf(p.x, 0.1))
		out.append(snappedf(p.y, 0.1))
	return out


static func unpack(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size() - 1, 2):
		out.append(Vector2(a[i], a[i + 1]))
	return out


## Близко ли это место к улице или дороге: постройки на них не ставят.
static func onto(v: Dictionary, x: float, z: float, r: float) -> bool:
	return v.get("streets", []).any(func(q: Array) -> bool: return near_line(q[0], x, z) < r + float(q[1])) or v.get("ways", []).any(func(a: Array) -> bool: return near_line(a, x, z) < r + 1.4)


static func near_line(a: Array, x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d := 1e9
	for i in range(0, a.size() - 3, 2):
		d = minf(d, Geometry2D.get_closest_point_to_segment(p, Vector2(a[i], a[i + 1]), Vector2(a[i + 2], a[i + 3])).distance_to(p))
	return d
