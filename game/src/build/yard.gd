class_name Yard
## Верфь: киль, на нём шпангоуты, по ним пояса обшивки и палубы. Обводы судна задаёт первый шпангоут, остальные сами
## сужаются к носу и корме, поэтому доски ложатся плавной дугой. Мачта стоит на киле и проходит сквозь палубы.
## Всё считается в осях киля: x - к носу, y - вверх, z - к борту.

const BELT := 0.28  # ширина пояса обшивки
const RAKE := 0.38  # наклон форштевня: метров вперёд на метр вверх
const BIG := 9.0  # с такой длины корма срезана и зашивается транцем
const GAP := 0.6  # ближе шпангоуты не ставят


class Ship:
	var keel: Build.Piece
	var host: Vehicle = null
	var xf: Transform3D  # киль в мире
	var rid := 0
	var ribs: Array[Build.Piece] = []
	var skins: Array[Build.Piece] = []
	var decks: Array[Build.Piece] = []
	var masts: Array[Build.Piece] = []
	var stations: Array[Dictionary] = []

	func len() -> float:
		return keel.size.x

	func rows() -> int:
		return int(keel.data.get("n", 6))


static var _seen := {"rid": -1, "t": 0, "ship": null}
static var _cache := {"key": "", "mesh": null}


static func touch() -> void:
	_seen.rid = -1


## Сколько метров и какого размера выйдет из n брёвен.
static func keel_len(n: float) -> float:
	return snappedf(4.0 + 3.0 * (n - 1.0), 0.5)


static func rib_half(k: float) -> float:
	return 0.5 + 0.30 * k


static func rib_tall(k: float) -> float:
	return 0.5 + 0.36 * k


static func mast_len(n: float) -> float:
	return minf(snappedf(4.0 + 2.4 * (n - 1.0), 0.5), 20.0)


static func mast_thick(l: float) -> float:
	return clampf(0.17 + l * 0.016, 0.2, 0.46)


static func default_data(st: Dictionary) -> Dictionary:
	if st.id == "keel":
		return {"form": "keel", "rise": clampf(float(st.get("l", 7.0)) * 0.15, 0.6, 2.6)}
	var k := float(st.get("k", 2))
	return {"form": "rib", "w": rib_half(k), "h": rib_tall(k), "m": 2.5, "top": [rib_tall(k), rib_tall(k)], "k": int(k)}


static func size_of(st: Dictionary) -> Vector3:
	if st.id == "keel":
		return Vector3(float(st.get("l", 7.0)), Shaped.KEEL.x, Shaped.KEEL.y)
	if st.id == "mast":
		var l := float(st.get("l", 6.4))
		return Vector3(l, mast_thick(l), mast_thick(l))
	var k := float(st.get("k", 2))
	return Vector3(Shaped.RIB.x, rib_tall(k), rib_half(k) * 2.0)


# --- что за судно перед нами


static func ship_of(t: Build.Piece) -> Ship:
	if t == null:
		return null
	var rid := int(t.data.get("rid", 0)) if t.data.get("form", "") == "keel" else int(t.data.get("keel", 0))
	if rid == 0:
		return null
	var now := Time.get_ticks_msec()
	if _seen.rid == rid and now < int(_seen.t):
		var old: Ship = _seen.ship
		if old.host == null or is_instance_valid(old.host):
			if old.host:
				old.xf = old.host.global_transform * old.keel.xf
			return old
	var s := Ship.new()
	s.rid = rid
	s.host = t.v
	var all: Array[Build.Piece] = []
	if t.v:
		all = t.v.parts
	else:
		for id in G.build.structure.near(t.xf.origin, 34.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and (int(p.data.get("keel", 0)) == rid or int(p.data.get("rid", 0)) == rid):
				all.append(p)
	for p in all:
		if int(p.data.get("rid", 0)) == rid and p.data.get("form", "") == "keel":
			s.keel = p
		elif int(p.data.get("keel", 0)) == rid:
			match str(p.data.get("form", "mast")):
				"rib":
					s.ribs.append(p)
				"skin":
					s.skins.append(p)
				"deck":
					s.decks.append(p)
				_:
					s.masts.append(p)
	if s.keel == null:
		return null
	s.xf = s.keel.xf if s.host == null else s.host.global_transform * s.keel.xf
	_stations(s)
	_seen = {"rid": rid, "t": now + 400, "ship": s}
	return s


static func _stations(s: Ship) -> void:
	var L := s.len()
	for p in s.ribs:
		s.stations.append({"x": float(p.data.x), "w": p.data.w, "h": p.data.h, "m": p.data.m, "top": p.data.top, "p": p})
	s.stations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.x < b.x)
	if s.stations.is_empty():
		return
	var rise := float(s.keel.data.get("rise", 1.0))
	var far := [1e6, 1e6]
	s.stations.append({"x": L * 0.5, "w": 0.06, "h": rise, "m": 1.0, "rake": RAKE, "top": far})
	if L < BIG:
		s.stations.push_front({"x": -L * 0.5, "w": 0.06, "h": rise, "m": 1.0, "rake": -0.10, "top": far})


static func transom(s: Ship) -> bool:
	return s.len() >= BIG and not s.ribs.is_empty() and float(s.stations[0].x) < -s.len() * 0.5 + 0.5


## Обвод в этом месте киля: шире всего у середины, к носу острее, к корме полнее.
static func design(s: Ship, x: float, w: float, h: float) -> Dictionary:
	var L := s.len()
	var k := clampf(x / (L * 0.5), -1.0, 1.0)
	var big := L >= BIG
	var a := absf(k)
	var f := pow(1.0 - pow(a, 2.4), 0.8) if k > 0.0 else 1.0 - 0.34 * a * a if big else pow(1.0 - pow(a, 2.8), 0.75)
	return {
		"w": snappedf(maxf(w * f, 0.12), 0.01),
		"h": snappedf(h * (1.0 + 0.10 * a * a + (0.10 * a * a * a if k > 0.0 else 0.06 * a * a)), 0.01),
		"m": snappedf(lerpf(2.7, 1.25 if k > 0.0 or not big else 1.8, pow(a, 1.6)), 0.05),
	}


# --- примерка


static func helps(id: String, t: Build.Piece) -> bool:
	if id == "keel":
		return true
	if t == null or not (t.data.has("keel") or t.data.get("form", "") == "keel"):
		return id in ["rib", "mast"]
	return id in ["rib", "mast", "plank", "plank_dark"]


static func plan(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float, turn: float) -> Dictionary:
	if st.id == "keel":
		return _plan_keel(st, hit, t, yaw + deg_to_rad(turn))
	var s := ship_of(t)
	if st.id == "rib":
		if s == null:
			return _lone(st, hit, yaw, "Шпангоут ставят на киль")
		return _plan_rib(st, hit, s)
	if st.id == "mast":
		return _plan_mast(st, hit, t, s, turn)
	if s == null:
		return {}
	if s.ribs.is_empty():
		return {}
	var q := s.xf.affine_inverse() * (hit.position as Vector3)
	var me := s.xf.affine_inverse() * G.player.eye()
	var n := s.xf.basis.inverse() * (hit.normal as Vector3)
	if t.data.get("form", "") == "mast":
		return {}
	var inside := _inside(s, me)
	if turn != 0.0:
		inside = not inside
	var out := _plan_deck(s, q, me) if inside else _plan_skin(s, q, n, me)
	if out.has("data"):
		out.target = t
		out.cost = maxi(1, roundi(float(out.len) * float(out.wide) / 0.5 + 0.2))
		out.data.n = out.cost
		if int(st.n) < int(out.cost) and out.get("bad", "") == "" and G.player.bag.count(st.id) < int(out.cost):
			out.bad = "Нужно досок: %d" % int(out.cost)
		_dress(out, st.id)
	return out


## Сетка примерки не пересчитывается, пока место то же.
static func _dress(q: Dictionary, item: String) -> void:
	var key := "%s%s" % [item, hash([q.data.get("e", []), q.size, q.data.get("w", 0), q.data.get("top", 0), q.data.get("legs", 0), q.data.get("h", 0)])]
	if _cache.key != key:
		_cache = {"key": key, "mesh": Shaped.mesh(item, q.size, q.data)}
	q.mesh = _cache.mesh


static func _lone(st: Dictionary, hit: Dictionary, yaw: float, bad: String) -> Dictionary:
	var size := size_of(st)
	var q := {"yard": true, "xf": Transform3D(Basis(Vector3.UP, yaw + PI * 0.5), (hit.position as Vector3) + Vector3(0, size.y * 0.5, 0)), "size": size, "target": null, "data": default_data(st), "bad": bad}
	_dress(q, st.id)
	return q


static func _plan_keel(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float) -> Dictionary:
	var size := size_of(st)
	var b := Basis(Vector3.UP, deg_to_rad(snappedf(rad_to_deg(yaw), 5.0)) + PI * 0.5)
	var at: Vector3 = hit.position
	var low := 1e9
	var top := -1e9
	for i in 9:
		var p := at + b.x * size.x * (i / 8.0 - 0.5)
		var g := G.world.surface(p.x, p.z, at.y + 2.5)
		low = minf(low, g)
		top = maxf(top, g)
	var y := top + 0.30
	if t and t.v == null:
		# На поперечные брёвна или полозья стапеля: киль ложится сверху.
		y = maxf(y, t.xf.origin.y + Mason.extent(t.xf.basis.orthonormalized(), t.size, Vector3.UP) + 0.01)
	var data := default_data(st)
	data.legs = snappedf(y - low, 0.05)
	var q := {"yard": true, "xf": Transform3D(b, Vector3(at.x, y + size.y * 0.5, at.z)), "size": size, "target": null, "data": data, "bad": "", "why": "Нос смотрит вправо. Киль %s м" % G.fmt(size.x)}
	if top - low > 1.6:
		q.bad = "Слишком неровно: выровняй место под киль"
	elif t and t.v:
		q.bad = "Киль кладут на берегу"
	_dress(q, st.id)
	return q


static func _plan_rib(st: Dictionary, hit: Dictionary, s: Ship) -> Dictionary:
	var L := s.len()
	var q := s.xf.affine_inverse() * (hit.position as Vector3)
	var x := clampf(snappedf(q.x, 0.25), -L * 0.5 + 0.35, L * 0.5 - 0.35)
	if L >= BIG and x < -L * 0.5 + 0.8:
		x = -L * 0.5 + 0.25
	var bad := ""
	var even := _even(s, q.x, L)
	if not even.is_empty():
		x = even.x
	for p in s.ribs:
		if even.is_empty() and absf(float(p.data.x) - x) < GAP - 0.01:
			# Рядом уже стоит: сдвигаемся туда, куда смотрят.
			var d := 1.0 if q.x >= float(p.data.x) else -1.0
			x = snappedf(float(p.data.x) + d * GAP, 0.05)
	for p in s.ribs:
		if absf(float(p.data.x) - x) < GAP - 0.02:
			bad = "Тесно: между шпангоутами нужно полметра"
	if absf(x) > L * 0.5 - 0.2:
		bad = "Здесь киль кончается"
	var k := float(st.get("k", 2))
	var w := float(s.keel.data.get("w", rib_half(k)))
	var h := float(s.keel.data.get("h", rib_tall(k)))
	if s.ribs.is_empty():
		w = minf(rib_half(k), L * 0.24)
		h = rib_tall(k)
	var d := design(s, x, w, h)
	var top := maxf(0.4, float(d.h) + rib_tall(k) - h)
	var data := {"form": "rib", "keel": s.rid, "x": x, "w": d.w, "h": d.h, "m": d.m, "top": [top, top], "k": int(k)}
	if s.ribs.is_empty():
		data.base = [w, h]
	var tall := maxf(top, 0.3)
	var why := "Первый шпангоут задаёт обводы: ширина %s, борт %s м" % [G.fmt(w * 2.0), G.fmt(h)] if s.ribs.is_empty() else "Выше соседей: будет надстройка" if top > float(d.h) + 0.3 else "По обводам судна" + str(even.get("why", ""))
	var out := {"yard": true, "xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + tall * 0.5, 0)), "size": Vector3(Shaped.RIB.x, tall, float(d.w) * 2.0), "target": s.keel if s.host == null else _copy(s, s.keel), "data": data, "bad": bad, "why": why}
	_dress(out, st.id)
	return out


## Ровный шаг: между двумя шпангоутами - посередине или на трети, за крайним - тем же шагом, что у соседей.
static func _even(s: Ship, x: float, L: float) -> Dictionary:
	var xs: Array[float] = []
	for p in s.ribs:
		xs.append(float(p.data.x))
	xs.sort()
	if xs.size() < 2:
		return {}
	var best := {}
	var bd := 1e9
	var put := func(at: float, why: String) -> void:
		if absf(at - x) < bd and absf(at) < L * 0.5 - 0.2:
			bd = absf(at - x)
			best = {"x": snappedf(at, 0.01), "why": why}
	for i in xs.size() - 1:
		if x < xs[i] or x > xs[i + 1]:
			continue
		var g := xs[i + 1] - xs[i]
		if g >= GAP * 2.0:
			put.call(xs[i] + g * 0.5, ". Ровно посередине, шаг %s м" % G.fmt(g * 0.5))
		if g >= GAP * 3.0:
			for k in 2:
				put.call(xs[i] + g * (k + 1) / 3.0, ". Треть промежутка, шаг %s м" % G.fmt(g / 3.0))
	if x > xs[-1] or x < xs[0]:
		var g := xs[-1] - xs[-2] if x > xs[-1] else xs[1] - xs[0]
		var from := xs[-1] if x > xs[-1] else xs[0]
		var d := 1.0 if x > xs[-1] else -1.0
		if absf(from + d * g - x) < g * 0.6:
			put.call(from + d * g, ". Тот же шаг, %s м" % G.fmt(g))
	return best


static func _copy(s: Ship, p: Build.Piece) -> Build.Piece:
	var q := Build.Piece.new()
	q.id = -1
	q.item = p.item
	q.xf = s.host.global_transform * p.xf
	q.size = p.size
	q.stuff = p.stuff
	q.data = p.data
	q.v = s.host
	q.owner_id = p.owner_id
	return q


static func _plan_mast(st: Dictionary, hit: Dictionary, t: Build.Piece, s: Ship, turn: float) -> Dictionary:
	var size := size_of(st)
	var up := Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK)
	if s == null:
		var ok := t != null and (hit.normal as Vector3).y > 0.7
		return {"yard": true, "xf": Transform3D(up, (hit.position as Vector3) + Vector3(0, size.x * 0.5 - (0.5 if t == null else 0.0), 0)), "size": size, "target": t, "data": {}, "bad": "" if ok or t == null and (hit.normal as Vector3).y > 0.7 else "Мачту ставят торчком", "why": "Столб" if t == null else "Мачта на палубу: в сильный ветер может упасть"}
	var q := s.xf.affine_inverse() * (hit.position as Vector3)
	var L := s.len()
	var x := clampf(q.x, -L * 0.42, L * 0.42)
	for p in s.ribs:
		if absf(float(p.data.x) - x) < 0.32:
			x = float(p.data.x) + (0.32 if q.x >= float(p.data.x) else -0.32)
	var bad := ""
	for p in s.masts:
		if absf(float(p.data.get("x", 99.0)) - x) < 0.9:
			bad = "Рядом уже стоит мачта"
	var on_deck := turn != 0.0 and q.y > 0.4
	var y := Shaped.KEEL.x * 0.5
	var why := "На киль" + (", сквозь палубы" if not s.decks.is_empty() else "")
	if on_deck:
		y = q.y
		why = "На палубу: держится слабо, в шторм может упасть. Поворот - поставить на киль"
	elif size.x < q.y + 1.5:
		bad = "Мачта коротка: не выйдет над палубой"
	return {"yard": true, "xf": s.xf * Transform3D(up, Vector3(x, y + size.x * 0.5, 0)), "size": size, "target": _copy(s, s.keel) if s.host else s.keel, "data": {"keel": s.rid, "x": snappedf(x, 0.01), "step": "deck" if on_deck else "keel"}, "bad": bad, "why": why}


static func _inside(s: Ship, me: Vector3) -> bool:
	if s.stations.size() < 2 or me.x < float(s.stations[0].x) or me.x > float(s.stations[-1].x) + 1.0 or me.y < 0.2:
		return false
	var i := _segment(s, me.x)
	var st: Dictionary = s.stations[i]
	var b := s.stations[mini(i + 1, s.stations.size() - 1)]
	return absf(me.z) < maxf(Shaped.breadth(st, me.y - 1.0), Shaped.breadth(b, me.y - 1.0)) - 0.05


static func _segment(s: Ship, x: float) -> int:
	for i in s.stations.size() - 1:
		if x < float(s.stations[i + 1].x):
			return i
	return maxi(0, s.stations.size() - 2)


## Плавная дуга через соседние станции: f - точка на станции.
static func _bend(s: Ship, i: int, t: float, f: Callable) -> Vector3:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var pa: Vector3 = f.call(a)
	var pb: Vector3 = f.call(b)
	var dx := maxf(float(b.x) - float(a.x), 0.05)
	var ma := pb - pa
	var mb := ma
	if i > 0:
		var z := s.stations[i - 1]
		ma = (pb - (f.call(z) as Vector3)) * dx / maxf(float(b.x) - float(z.x), 0.1)
	if i + 2 < s.stations.size():
		var z := s.stations[i + 2]
		mb = ((f.call(z) as Vector3) - pa) * dx / maxf(float(z.x) - float(a.x), 0.1)
	var t2 := t * t
	var t3 := t2 * t
	return pa * (2 * t3 - 3 * t2 + 1) + ma * (t3 - 2 * t2 + t) + pb * (-2 * t3 + 3 * t2) + mb * (t3 - t2)


## Собрать доску из точек краёв. push - куда сдвинуть на полтолщины.
static func _ribbon(s: Ship, lo: PackedVector3Array, hi: PackedVector3Array, push: Vector3) -> Dictionary:
	var n := lo.size()
	var c := Vector3.ZERO
	var wide := Vector3.ZERO
	var len := 0.0
	for i in n:
		c += (lo[i] + hi[i]) * 0.5 / n
		wide += (hi[i] - lo[i]) / n
		if i > 0:
			len += (lo[i] + hi[i]).distance_to(lo[i - 1] + hi[i - 1]) * 0.5
	var x := ((lo[-1] + hi[-1]) - (lo[0] + hi[0])).normalized()
	var z := (wide - x * wide.dot(x))
	z = z.normalized() if z.length() > 0.001 else x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	if y.dot(push) < 0.0:
		# Лицевая сторона всегда наружу.
		z = -z
		y = -y
		var w := lo
		lo = hi
		hi = w
	c += y * Shaped.THICK * 0.5
	var t := Transform3D(Basis(x, y, z), c)
	var inv := t.affine_inverse()
	var e := []
	var a := Vector3.INF
	var b := -Vector3.INF
	for i in n:
		for p: Vector3 in [inv * (lo[i] + y * Shaped.THICK * 0.5), inv * (hi[i] + y * Shaped.THICK * 0.5)]:
			a = a.min(p)
			b = b.max(p)
			e.append_array([snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)])
	var size := b - a
	size.y = maxf(size.y, 0.0) + Shaped.THICK
	return {"yard": true, "xf": s.xf * t, "size": size, "data": {"keel": s.rid, "e": e}, "len": len, "wide": wide.length(), "bad": ""}


## Свободные куски на этом месте: занятые промежутки по x вычитаем.
static func _free_span(taken: Array, a: float, b: float, x: float) -> Vector2:
	taken.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var best := Vector2.ZERO
	var bd := 1e9
	var from := a
	for q: Vector2 in taken + [Vector2(b, b)]:
		if q.x - from > 0.14:
			var mid := clampf(x, from, q.x)
			if absf(mid - x) < bd:
				bd = absf(mid - x)
				best = Vector2(from, q.x)
		from = maxf(from, q.y)
	return best


static func _taken(list: Array[Build.Piece], xa: float, xb: float, same: Callable) -> Array:
	var out := []
	for p in list:
		if same.call(p.data):
			var a := maxf(float(p.data.at[0]), xa)
			var b := minf(float(p.data.at[1]), xb)
			if b - a > 0.02:
				out.append(Vector2(a, b))
	return out


static func _plan_skin(s: Ship, q: Vector3, n: Vector3, me: Vector3) -> Dictionary:
	if s.stations.size() < 2:
		return {"yard": true, "bad": "Поставь ещё шпангоут", "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}
	if transom(s) and me.x < float(s.stations[0].x) and (n.x < -0.5 or q.x < float(s.stations[0].x) + 0.12):
		return _plan_transom(s, q)
	var i := _segment(s, q.x)
	var side := 1.0 if (q.z if absf(q.z) > 0.12 else me.z) >= 0.0 else -1.0
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var t := clampf((q.x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05), 0.0, 1.0)
	var rows := s.rows()
	var most := rows + 14
	var best := -1
	var bd := 1e9
	for j in most:
		var c := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 0.5, rows))
		var d := Vector2(c.y - q.y, c.z - absf(q.z)).length()
		if d < bd:
			bd = d
			best = j
	# Занято - берём ближайший свободный пояс, сначала сверху.
	for k in most * 2:
		var j := best + (k / 2 + 1 if k % 2 == 1 else -k / 2)
		if j < 0 or j >= most or absi(j - best) > 3 and k > 7:
			continue
		var r := skin_at(s, i, side, j, q.x)
		if not r.is_empty():
			return r
	return {"yard": true, "bad": "Здесь уже обшито. Выше - нужен шпангоут повыше", "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}


static func skin_at(s: Ship, i: int, side: float, j: int, x: float) -> Dictionary:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var rows := s.rows()
	var k := 1 if side > 0.0 else 0
	for st: Dictionary in [a, b]:
		if Shaped.spot(st, j + 1, rows).y - Shaped.KEEL.x * 0.5 > float(st.top[k]) + 0.14:
			return {}
	var span := _free_span(_taken(s.skins, a.x, b.x, func(d: Dictionary) -> bool: return int(d.row) == j and signf(float(d.side)) == side and d.side != 0), a.x, b.x, x)
	if span == Vector2.ZERO:
		return {}
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var dx := maxf(float(b.x) - float(a.x), 0.05)
	for c in 5:
		var t := (lerpf(span.x, span.y, c / 4.0) - float(a.x)) / dx
		var p := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j, rows))
		var r := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 1, rows))
		lo.append(Vector3(p.x, p.y, maxf(p.z, 0.03) * side))
		hi.append(Vector3(r.x, r.y, maxf(r.z, 0.03) * side))
	var out := _ribbon(s, lo, hi, Vector3(0, -0.35, side))
	out.data.merge({"form": "skin", "at": [snappedf(span.x, 0.01), snappedf(span.y, 0.01)], "side": int(side), "row": j})
	out.why = "Пояс %d из %d" % [j + 1, rows] if j < rows else "Фальшборт"
	return out


static func _plan_transom(s: Ship, q: Vector3) -> Dictionary:
	var a := s.stations[0]
	var rows := s.rows()
	var best := -1
	var bd := 1e9
	for j in rows + 14:
		var lo := Shaped.spot(a, j, rows)
		var hi := Shaped.spot(a, j + 1, rows)
		if hi.y - Shaped.KEEL.x * 0.5 > minf(float(a.top[0]), float(a.top[1])) + 0.14:
			break
		if not _taken(s.skins, -1e6, 1e6, func(d: Dictionary) -> bool: return d.side == 0 and int(d.row) == j).is_empty() or hi.y - lo.y < 0.03:
			continue
		var d := absf((lo.y + hi.y) * 0.5 - q.y)
		if d < bd:
			bd = d
			best = j
	if best < 0:
		return {"yard": true, "bad": "Корма уже зашита", "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}
	var l := PackedVector3Array()
	var h := PackedVector3Array()
	var p := Shaped.spot(a, best, rows)
	var r := Shaped.spot(a, best + 1, rows)
	var x := float(a.x) - Shaped.RIB.x * 0.5
	for c in 5:
		var k := c / 2.0 - 1.0
		l.append(Vector3(x, p.y, (p.z + 0.05) * k))
		h.append(Vector3(x, r.y, (r.z + 0.05) * k))
	var out := _ribbon(s, l, h, Vector3(-1, 0, 0))
	out.data.merge({"form": "skin", "at": [-1e5, 1e5], "side": 0, "row": best})
	out.why = "Транец - срезанная корма"
	return out


static func _plan_deck(s: Ship, q: Vector3, me: Vector3) -> Dictionary:
	var y := snappedf(q.y - Shaped.KEEL.x * 0.5, 0.05)
	var near := 0.36
	for p in s.decks:
		if absf(float(p.data.y) - y) < near:
			near = absf(float(p.data.y) - y)
			y = float(p.data.y)
	if y < 0.3:
		return {"yard": true, "bad": "Палубу кладут по шпангоутам: наведись на борт повыше", "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}
	var look := s.xf.basis.inverse() * G.player.look()
	var i := _segment(s, clampf(q.x, float(s.stations[0].x) + 0.01, float(s.stations[-1].x) - 0.01))
	var m := strips(s)
	var r := _deck_free(s, i, y, m, q)
	if r.is_empty():
		# Этот пролёт готов: дальше по взгляду.
		var d := 1 if look.x > 0.0 else -1
		for k: int in [i + d, i - d]:
			if k >= 0 and k < s.stations.size() - 1:
				r = _deck_free(s, k, y, m, q)
				if not r.is_empty():
					break
	if r.is_empty():
		return {"yard": true, "bad": "Палуба здесь уже есть", "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}
	return r


static func strips(s: Ship) -> int:
	return maxi(2, ceili(float(s.keel.data.get("w", 1.0)) * 2.0 / 0.72))


static func _deck_free(s: Ship, i: int, y: float, m: int, q: Vector3) -> Dictionary:
	var order := range(m)
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var x := clampf(q.x, a.x, b.x)
	var t := (x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05)
	var w := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Vector3(0, 0, Shaped.breadth(st, y))).z
	order.sort_custom(func(p: int, r: int) -> bool: return absf(w * (2.0 * (p + 0.5) / m - 1.0) - q.z) < absf(w * (2.0 * (r + 0.5) / m - 1.0) - q.z))
	for j: int in order:
		var o := deck_at(s, i, y, j, m, q.x)
		if not o.is_empty():
			return o
	return {}


static func deck_at(s: Ship, i: int, y: float, j: int, m: int, x: float) -> Dictionary:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	for st: Dictionary in [a, b]:
		if y > minf(float(st.top[0]), float(st.top[1])) + 0.12:
			return {}
	var span := _free_span(_taken(s.decks, a.x, b.x, func(d: Dictionary) -> bool: return int(d.strip) == j and absf(float(d.y) - y) < 0.1), a.x, b.x, x)
	if span == Vector2.ZERO:
		return {}
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var dx := maxf(float(b.x) - float(a.x), 0.05)
	for c in 5:
		var px := lerpf(span.x, span.y, c / 4.0)
		var w := maxf(0.05, _bend(s, i, (px - float(a.x)) / dx, func(st: Dictionary) -> Vector3: return Vector3(0, 0, Shaped.breadth(st, y))).z - 0.02)
		var over := float(b.get("rake", 0.0)) * y * (px - float(a.x)) / dx
		lo.append(Vector3(px + over, y + Shaped.KEEL.x * 0.5 - Shaped.THICK, w * (2.0 * j / m - 1.0)))
		hi.append(Vector3(px + over, y + Shaped.KEEL.x * 0.5 - Shaped.THICK, w * (2.0 * (j + 1) / m - 1.0)))
	var out := _ribbon(s, lo, hi, Vector3.UP)
	out.data.merge({"form": "deck", "at": [snappedf(span.x, 0.01), snappedf(span.y, 0.01)], "y": y, "strip": j, "k": maxi(1, roundi(float(out.wide) / 0.26))})
	out.why = "Палуба на %s м над килем. Не клади одну полосу - выйдет люк" % G.fmt(y)
	return out


## Весь пояс или весь пролёт палубы разом: что ещё не положено рядом с этой доской.
static func run(q: Dictionary, t: Build.Piece) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s := ship_of(t)
	if s == null or not q.has("data"):
		return out
	var d: Dictionary = q.data
	if d.get("form", "") == "skin" and int(d.side) != 0:
		for i in s.stations.size() - 1:
			var r := skin_at(s, i, float(d.side), int(d.row), (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5)
			if not r.is_empty():
				out.append(r)
	elif d.get("form", "") == "deck":
		var i := _segment(s, (float(d.at[0]) + float(d.at[1])) * 0.5)
		var m := strips(s)
		for j in m:
			var r := deck_at(s, i, float(d.y), j, m, float(d.at[0]))
			if not r.is_empty():
				out.append(r)
	for r in out:
		r.cost = maxi(1, roundi(float(r.len) * float(r.wide) / 0.5 + 0.2))
		r.data.n = r.cost
	return out


## Где обшивки не хватает: [точка в осях киля, площадь]. Последним - доля закрытого борта.
static func gaps(s: Ship) -> Array:
	var out := []
	var miss := 0.0
	var whole := 0.0
	var rows := s.rows()
	for i in s.stations.size() - 1:
		var a := s.stations[i]
		var b := s.stations[i + 1]
		var xa := float(a.x)
		var xb := float(b.x)
		for side: float in [-1.0, 1.0]:
			var k := 1 if side > 0.0 else 0
			var top := minf(float(a.top[k]), float(b.top[k]))
			for j in rows + 16:
				var lo := _bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j, rows))
				var hi := _bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 1, rows))
				if hi.y - Shaped.KEEL.x * 0.5 > top + 0.2:
					break
				var wide := lo.distance_to(hi)
				var len := maxf(xb - xa, 0.05)
				whole += wide * len
				var taken := _taken(s.skins, xa, xb, func(d: Dictionary) -> bool: return int(d.row) == j and d.side != 0 and signf(float(d.side)) == side)
				taken.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
				var from := xa
				for q: Vector2 in taken + [Vector2(xb, xb)]:
					if q.x - from > 0.05:
						var c := (lo + hi) * 0.5
						out.append([Vector3((from + q.x) * 0.5, c.y, c.z * side), (q.x - from) * wide])
						miss += (q.x - from) * wide
					from = maxf(from, q.y)
	if s.len() >= BIG and not s.ribs.is_empty():
		var a := s.stations[0]
		for j in rows + 16:
			var lo := Shaped.spot(a, j, rows)
			var hi := Shaped.spot(a, j + 1, rows)
			if hi.y - Shaped.KEEL.x * 0.5 > minf(float(a.top[0]), float(a.top[1])) + 0.2:
				break
			if hi.y - lo.y < 0.03:
				continue
			var area := (lo.z + hi.z) * (hi.y - lo.y)
			whole += area
			if _taken(s.skins, -1e6, 1e6, func(d: Dictionary) -> bool: return d.side == 0 and int(d.row) == j).is_empty():
				out.append([Vector3(float(a.x), (lo.y + hi.y) * 0.5, 0), area])
				miss += area
	out.append(1.0 - miss / maxf(whole, 0.01))
	return out


# --- после укладки


## Первый шпангоут задал обводы: киль их запоминает и получает штевни под стать борту.
static func placed(item: String, data: Dictionary, t: Build.Piece) -> void:
	touch()
	if item != "rib" or t == null:
		return
	var s := ship_of(t)
	if s == null:
		return
	if not data.has("base"):
		# Борт на носу подняли - за ним вытягивается и форштевень.
		var prow := 0.0
		for p in s.ribs:
			if float(p.data.x) > s.len() * 0.22:
				prow = maxf(prow, maxf(float(p.data.top[0]), float(p.data.top[1])))
		if prow > maxf(float(s.keel.data.get("rise", 1.0)), float(s.keel.data.get("prow", 0.0))) + 0.05:
			var k: Dictionary = s.keel.data.duplicate(true)
			k.prow = snappedf(prow + 0.1, 0.01)
			replace(s.keel, s.host, k)
			touch()
		return
	var w: float = data.base[0]
	var h: float = data.base[1]
	var d: Dictionary = s.keel.data.duplicate(true)
	d.w = w
	d.h = h
	d.n = clampi(roundi(Shaped.arc(w, h, 2.7) / BELT), 3, 26)
	d.rise = snappedf(float(design(s, s.len() * 0.5, w, h).h), 0.01)
	replace(s.keel, s.host, d)
	touch()


## Та же деталь с другими данными: форма и столкновения строятся заново.
static func replace(p: Build.Piece, host: Vehicle, data: Dictionary, size := Vector3.ZERO, xf := Transform3D.IDENTITY) -> void:
	var sz := p.size if size == Vector3.ZERO else size
	var at := p.xf if size == Vector3.ZERO else xf
	data.ver = int(data.get("ver", 0)) + 1
	if host:
		var hp := p.hp
		var world := host.global_transform * at
		host._free_part(p, true)
		host.attach(p.item, world, sz, data)
		host.parts[-1].hp = hp
	else:
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false
		G.build.add(p.item, at, sz, data)


# --- подрубка и пробоины


## Уровень, по которому подрубят ветвь: если рядом стоит уже подрубленная, берём её высоту.
static func trim_level(t: Build.Piece, at: Vector3) -> Dictionary:
	var s := ship_of(t)
	if s == null:
		return {}
	var q := s.xf.affine_inverse() * at
	var k := 1 if q.z >= 0.0 else 0
	var y := q.y - Shaped.KEEL.x * 0.5
	var why := ""
	var bd := 0.42
	for p in s.ribs:
		var mine := absf(float(p.data.x) - float(t.data.x)) < 0.05
		for e in 2:
			if mine and e == k:
				continue
			var d := absf(float(p.data.top[e]) - y) + absf(float(p.data.x) - float(t.data.x)) * 0.02
			if d < bd and float(p.data.top[e]) < float(t.data.top[k]) - 0.03:
				bd = d
				y = float(p.data.top[e])
				why = "вровень с соседним" if not mine else "вровень с другим бортом"
	if y > float(t.data.top[k]) - 0.04 or y < 0.3:
		return {}
	return {"y": snappedf(y, 0.01), "k": k, "why": why}


static func trim(t: Build.Piece, lv: Dictionary) -> void:
	var real: Build.Piece = t.v._real(t) if t.v else t
	if real == null:
		return
	var d: Dictionary = real.data.duplicate(true)
	d.top[int(lv.k)] = float(lv.y)
	var s := ship_of(t)
	var base := s.keel.xf
	var tall := maxf(maxf(float(d.top[0]), float(d.top[1])), 0.3)
	replace(real, t.v, d, Vector3(real.size.x, tall, real.size.z), base * Transform3D(Basis.IDENTITY, Vector3(float(d.x), Shaped.KEEL.x * 0.5 + tall * 0.5, 0)))
	touch()


## Проломить доску: в радиусе r дерева не остаётся, по краям щепа. Несколько досок рядом - пробоина любой формы.
static func breach(p: Build.Piece, host: Vehicle, at: Vector3, r: float) -> bool:
	var xf := p.xf if host == null else host.global_transform * p.xf
	var q := xf.affine_inverse() * at
	var e: Array = p.data.e
	var n := e.size() / 6
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var far := PackedFloat32Array([0.0])
	for i in n:
		lo.append(Vector3(e[i * 6], e[i * 6 + 1], e[i * 6 + 2]))
		hi.append(Vector3(e[i * 6 + 3], e[i * 6 + 4], e[i * 6 + 5]))
		if i > 0:
			far.append(far[-1] + (lo[i] + hi[i]).distance_to(lo[i - 1] + hi[i - 1]) * 0.5)
	var len := far[-1]
	var best := 0.0
	var bd := 1e9
	for c in 41:
		var u := len * c / 40.0
		var a := _along(lo, far, u)
		var b := _along(hi, far, u)
		var g := Geometry3D.get_closest_point_to_segment(q, a, b)
		if g.distance_to(q) < bd:
			bd = g.distance_to(q)
			best = u
	if bd > r:
		return false
	var half := maxf(0.13, sqrt(maxf(r * r - bd * bd, 0.0)))
	var tips: Array = p.data.get("tips", [0.0, 0.0])
	var keep := []
	for g: Array in [[0.0, best - half, [tips[0], 1.0]], [best + half, len, [1.0, tips[1]]]]:
		if g[1] - g[0] > 0.22:
			keep.append(g)
	if host:
		host._free_part(p, true)
	else:
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false
	var axis := xf.basis
	for g: Array in keep:
		var l2 := PackedVector3Array()
		var h2 := PackedVector3Array()
		for c in 5:
			var u := lerpf(g[0], g[1], c / 4.0)
			l2.append(_along(lo, far, u))
			h2.append(_along(hi, far, u))
		var s := Ship.new()
		s.xf = xf
		s.rid = int(p.data.keel)
		var o := _ribbon(s, l2, h2, Vector3.UP)
		var d: Dictionary = p.data.duplicate(true)
		d.erase("hack")
		d.e = o.data.e
		d.tips = g[2]
		var x0 := float(p.data.at[0])
		var x1 := float(p.data.at[1])
		var back := axis.x.dot((o.xf as Transform3D).basis.x) < 0.0
		if absf(x0) < 1e4:
			d.at = [snappedf(lerpf(x0, x1, g[0] / len), 0.01), snappedf(lerpf(x0, x1, g[1] / len), 0.01)]
		if back:
			d.tips = [d.tips[1], d.tips[0]]
		d.n = 1
		if host:
			host.attach(p.item, o.xf, o.size, d)
			host.parts[-1].hp = p.hp
		else:
			G.build.add(p.item, o.xf, o.size, d)
	touch()
	return true


static func _along(a: PackedVector3Array, far: PackedFloat32Array, u: float) -> Vector3:
	for i in a.size() - 1:
		if u <= far[i + 1] or i == a.size() - 2:
			return a[i].lerp(a[i + 1], clampf((u - far[i]) / maxf(far[i + 1] - far[i], 1e-4), 0.0, 1.0))
	return a[-1]
