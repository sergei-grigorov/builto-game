class_name Inboard
## Работа внутри корпуса на стапеле. Борт обшит - балласт, пол трюма, палубы и переборки кладут изнутри: с ношей поднимаются по лесам, через
## борт спускаются приставной лестницей (перелаз), стоят на том, что под ногами, и тем же путём выходят. Лесов нет - вторая лестница
## стоит снаружи, с земли. Обе - обычные лестницы с меткой лесов (data.scaf, k = "hop" и "lean"): перед спуском их убирают вместе с лесами.
## Оси расчёта - киля: x - к носу, y - вверх от его оси, z - к правому борту. Дорогу ищут по клеткам, щупая под ногами лучом.

const WAIST := 0.95  # борт ниже этого от земли - тянутся через него и снаружи
const CELL := Vector2(0.6, 0.5)  # клетка дороги вдоль и поперёк
const RISE := 0.45  # на столько шагают вверх и вниз
const REACH := 2.1  # докуда достают стоя
const OUT: Array[String] = ["skin", "port", "trim", "cap", "balcony", "turret", "rudder", "figure", "mech", "net", "flag", "hang", "stern", "rib", "keel"]
const MOST := 420  # клеток на один поиск: на линкоре дорога из трюма бывает длинной

static var _walls := {"rid": 0, "n": -1, "seg": {}}  # где борт уже обшит выше пояса
static var _maps := {"rid": 0, "t": 0}  # клетки, что уже прощупали
static var _doors := {"rid": 0, "t": 0, "list": []}


# --- что делают изнутри


## Место детали в осях киля.
static func local(s: Yard.Ship, p: Vector3) -> Vector3:
	return s.xf.affine_inverse() * p


static func _station(s: Yard.Ship, x: float) -> Dictionary:
	var best := s.stations[0]
	for st in s.stations:
		if absf(float(st.x) - x) < absf(float(best.x) - x) and (st.has("p") or not best.has("p")):
			best = st
	return best


## Полуширина корпуса на этой высоте над осью киля.
static func half(s: Yard.Ship, x: float, y: float) -> float:
	var st := _station(s, x)
	return Shaped.breadth(st, clampf(y - Shaped.KEEL.x * 0.5, 0.05, brim(st)))


static func brim(st: Dictionary) -> float:
	var y := minf(float(st.top[0]), float(st.top[1]))
	return y if y < 1e5 else float(st.h)


## Внутри ли корпуса эта деталь: между бортами, а над кромкой - над палубой.
static func within(s: Yard.Ship, c: Vector3, form := "") -> bool:
	if form in OUT or s.stations.is_empty() or c.x < float(s.stations[0].x) + 0.1 or c.x > s.len() * 0.5 - 0.3:
		return false
	return absf(c.z) < half(s, c.x, c.y) - 0.07


## Обшит ли борт у этого места выше пояса. Посреди судна хватает одного борта: с другого до места всё равно тянуться через него.
static func walled(s: Yard.Ship, c: Vector3) -> bool:
	if s.len() <= Vehicle.BOAT:
		return false  # в шлюпку работают через борт
	if int(_walls.rid) != s.rid or int(_walls.n) != s.skins.size():
		var seg := {}
		for p in s.skins:
			if int(p.data.side) == 0 or not p.data.has("at"):
				continue
			if p.xf.origin.y - G.world.top(p.xf.origin.x, p.xf.origin.z) < WAIST:
				continue
			for i in range(Yard._segment(s, float(p.data.at[0]) + 0.05), Yard._segment(s, float(p.data.at[1]) - 0.05) + 1):
				seg[Vector2i(i, signi(int(p.data.side)))] = true
		_walls = {"rid": s.rid, "n": s.skins.size(), "seg": seg}
	var i := Yard._segment(s, c.x)
	return absf(c.z) < 0.4 and (_walls.seg.has(Vector2i(i, 1)) or _walls.seg.has(Vector2i(i, -1))) or _walls.seg.has(Vector2i(i, 1 if c.z >= 0.0 else -1))


## Это дело за обшитым бортом: снаружи к нему только сквозь доски.
static func behind(s: Yard.Ship, e: Dictionary) -> bool:
	if s == null or s.host != null or s.len() <= Vehicle.BOAT or e.op in ["bring", "steer", "boat", "canvas", "guess"] or Joinery.heavy(e) or s.stations.size() < 4:
		return false
	var c := Vector3(float(e.x), float(e.y), float(e.z))
	var form := str(e.get("form", (e.data as Dictionary).get("form", "")))
	if e.op == "paint":
		var p: Build.Piece = G.build.parts.get(int(e.id))
		form = str(p.data.get("form", "")) if p and not (e.data as Dictionary).has("lining") else ""
	return within(s, c, form) and walled(s, c)


# --- перелаз: лестница внутрь


static func ladders(s: Yard.Ship) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for p in Scaffold.standing(s.rid, s.xf.origin, s.len()):
		if p.data.k in ["hop", "lean"]:
			out.append(p)
	return out


## Двери корпуса для рабочих: {i - с какого настила лесов (-1 - с земли), pts - путь от него до места внутри, cost}. Перелазы и сходни.
static func doors(s: Yard.Ship) -> Array:
	var now := Time.get_ticks_msec()
	if int(_doors.rid) != s.rid or now > int(_doors.t):
		_doors = {"rid": s.rid, "t": now + 1500, "list": _find_doors(s)}
	return _doors.list


static func _find_doors(s: Yard.Ship) -> Array:
	var out := []
	var w := Scaffold.web(s.rid, s.xf.origin, s.len())
	var seen := Scaffold._reachable(w, -1)
	var back := s.xf.affine_inverse()
	var outer: Array[Build.Piece] = []
	for p in ladders(s):
		if p.data.k == "lean":
			outer.append(p)
	for p in Scaffold.standing(s.rid, s.xf.origin, s.len()):
		if p.data.k == "gang":
			for i: int in seen:
				if w.n[i].k == "deck" and int(w.n[i].lv) == int(p.data.lv) and int(w.n[i].g) == int(p.data.g):
					var e: Array = p.data.p
					var pts := PackedVector3Array()
					for k in e.size() / 2:
						pts.append(p.xf * Vector3(e[k * 2], float(e[k * 2 + 1]) + 0.02, 0))
					var far := p.xf * Vector3(float(e[-2]) + 0.45, float(e[-1]) - 0.05, 0)
					pts.append(far)
					out.append({"i": i, "pts": pts, "cost": float(seen[i][2])})
		elif p.data.k == "hop":
			var head := back * (p.xf * Vector3(0, p.size.y * 0.5, 0))
			var foot := back * (p.xf * Vector3(0, -p.size.y * 0.5, 0))
			var side := float(p.data.side)
			var over := s.xf * Vector3(head.x, float(p.data.brim) + 0.16, half(s, head.x, float(p.data.brim)) * side)
			var inn := PackedVector3Array([over])
			# С лестницы сходят на любой настил, который она проходит: на балки, на палубу, на дно.
			var stops: Array = [foot.y + 0.05]
			for y: float in Draft.levels(s) + _beams(s):
				if y + Shaped.KEEL.x * 0.5 > foot.y + 0.5 and y + Shaped.KEEL.x * 0.5 < float(p.data.brim) - 0.3:
					stops.append(y + Shaped.KEEL.x * 0.5)
			var from := -2
			var near := outer.filter(func(l: Build.Piece) -> bool: return absf((back * l.xf.origin).x - head.x) < 0.6)
			if not near.is_empty():
				var o: Build.Piece = near[0]
				from = -1
				inn = PackedVector3Array([o.xf * Vector3(0, -o.size.y * 0.5 + 0.1, 0.28), o.xf * Vector3(0, o.size.y * 0.5 - 0.55, 0.28), over])
			else:
				var bd := 2.3
				for i: int in seen:
					var q: Dictionary = w.n[i]
					if q.k != "deck" or absf(float(q.p.y) - over.y) > 0.8:
						continue
					var at := Geometry3D.get_closest_point_to_segment(over, q.a, q.b)
					if G.flat(at - over).length() < bd:
						bd = G.flat(at - over).length()
						from = i
						inn = PackedVector3Array([at, over])
			if from < -1:
				continue
			for y: float in stops:
				var k := clampf((y - foot.y) / maxf(head.y - foot.y, 0.1), 0.0, 1.0)
				var on := foot.lerp(head, k)
				var pts := inn.duplicate()
				pts.append(s.xf * Vector3(head.x, minf(head.y, float(p.data.brim) + 0.1), (absf(head.z) - 0.22) * side))
				pts.append(s.xf * Vector3(head.x, y + 0.05, (absf(on.z) - 0.24) * side))
				pts.append(s.xf * Vector3(head.x, y + 0.02, (absf(on.z) - 0.55) * side))
				out.append({"i": from, "pts": pts, "cost": float(seen[from][2]) if from >= 0 else 3.0})
	return out


## Высоты балок под будущие палубы: по ним уже ходят.
static func _beams(s: Yard.Ship) -> Array:
	var out := []
	for p in s.masts:
		if p.data.get("beam", "") == "cross":
			var y := snappedf(float(p.data.y) + p.size.y * 0.5, 0.05)
			if not out.any(func(h: float) -> bool: return absf(h - y) < 0.3):
				out.append(y)
	return out


static func entered(s: Yard.Ship) -> bool:
	return not doors(s).is_empty()


## Куда встанет перелаз: посередине между шпангоутами, у самой широкой части, где леса вровень с кромкой, и обязательно на самый верхний
## из уложенных настилов - выше он никому не помешает. {xf, size, data, out - лестница снаружи, если лесов нет}. Пусто - ставить негде.
static func seat(s: Yard.Ship, side: float, woods: bool) -> Dictionary:
	var w := Scaffold.web(s.rid, s.xf.origin, s.len())
	var seen := Scaffold._reachable(w, -1)
	var back := s.xf.affine_inverse()
	var L := s.len()
	var best := {}
	for i in s.stations.size() - 1:
		var a := s.stations[i]
		var b := s.stations[i + 1]
		if not a.has("p") or not b.has("p") or float(b.x) - float(a.x) < 0.85:
			continue
		var x := (float(a.x) + 0.29 + float(b.x) - 0.09) * 0.5
		if absf(x) > L * 0.3:
			continue
		var top := maxf(brim(a), brim(b)) + Shaped.KEEL.x * 0.5
		if top > maxf(brim(_station(s, 0.0)), 0.5) + Shaped.KEEL.x * 0.5 + 0.5:
			continue  # не на бак и не на ют
		var wide := minf(Shaped.breadth(a, brim(a)), Shaped.breadth(b, brim(b)))
		var over := s.xf * Vector3(x, top + 0.16, wide * side)
		if woods:
			var near := false
			for k: int in seen:
				var q: Dictionary = w.n[k]
				near = near or q.k == "deck" and absf(float(q.p.y) - over.y) < 0.8 and G.flat(Geometry3D.get_closest_point_to_segment(over, q.a, q.b) - over).length() < 2.0
			if not near:
				continue
		if Scaffold.standing(s.rid, s.xf.origin, L).any(func(p: Build.Piece) -> bool: return p.data.k == "gang" and (back * p.xf.origin).z * side > 0.0 and absf((back * p.xf.origin).x - x) < 1.0):
			continue
		# Подножие: сперва прикидка наклона до дна, потом по тому, что там на самом деле лежит.
		var head := Vector3(x, top + 0.80, (wide - 0.14) * side)
		var foot := Vector3.INF
		var z := wide - 0.14 - (top - 0.4) * 0.30
		for n in 2:
			z = clampf(z, 0.25, wide - 0.35)
			var h := G.ray(s.xf * Vector3(x, top - 0.15, z * side), s.xf * Vector3(x, -0.6, z * side), G.LAYER_BUILD | G.LAYER_TERRAIN)
			if h.is_empty():
				break
			var y := (back * (h.position as Vector3)).y
			foot = Vector3(x, y - 0.02, z * side)
			z = wide - 0.14 - (head.y - y) * 0.30
		if foot == Vector3.INF or head.y - foot.y < 1.2 or absf(foot.z) > half(s, x, foot.y + 0.6) - 0.15:
			continue
		var cost := absf(x + L * 0.04) - foot.y * 6.0
		if not best.is_empty() and float(best.cost) <= cost:
			continue
		best = {"cost": cost, "x": x, "foot": foot, "head": head, "top": top, "wide": wide}
	if best.is_empty():
		return {}
	var out := _ladder(s, best.head, best.foot, side, "hop", best.top)
	if not woods:
		# Снаружи - от земли до кромки: стоит враспор с самым широким местом борта.
		var wide := 0.0
		for st in s.stations:
			if absf(float(st.x) - float(best.x)) < 1.5:
				for k in 12:
					wide = maxf(wide, Shaped.breadth(st, float(best.top) * k / 11.0))
		var o: Vector3 = s.xf * Vector3(best.x, 0, (wide + 0.2) * side)
		var down := (back * Vector3(o.x, G.world.top(o.x, o.z), o.z)).y
		var run := (float(best.top) - down) * 0.28
		out.out = _ladder(s, Vector3(best.x, float(best.top) + 0.75, (wide + 0.12) * side), Vector3(best.x, down - 0.05, (wide + 0.12 + run) * side), side, "lean", best.top)
	return out


static func _ladder(s: Yard.Ship, head: Vector3, foot: Vector3, side: float, k: String, top: float) -> Dictionary:
	var up := (head - foot).normalized()
	var x := Vector3.RIGHT if up.z > 0.0 else Vector3.LEFT  # ступенями к тому, кто лезет
	var len := snappedf(head.distance_to(foot), 0.01)
	var z := x.cross(up)
	var need := {"stick": maxi(4, ceili(len * 3.0)), "rope": 1}
	return {"xf": s.xf * Transform3D(Basis(x, up, z), (head + foot) * 0.5), "size": Vector3(0.56, len, 0.10), "need": need,
		"data": {"form": "steps", "nail": true, "scaf": s.rid, "k": k, "key": k + ("R" if side > 0.0 else "L"), "lv": 0, "g": 0, "n": 1, "side": int(side), "brim": snappedf(top, 0.01), "mat": need, "tilt": snappedf(atan(-(up.z * x.x) / up.y), 0.001)}}


## Ляжет ли доска палубы прямо на лестницу: такие оставляют напоследок, а лестницу потом переставляют на готовый настил.
static func blocks(s: Yard.Ship, e: Dictionary) -> bool:
	if e.op != "add" or str((e.data as Dictionary).get("form", "")) != "deck":
		return false
	for p in ladders(s):
		if p.data.k != "hop":
			continue
		var o := local(s, p.xf.origin)
		if float(e.data.at[1]) < o.x - 0.33 or float(e.data.at[0]) > o.x + 0.33:
			continue
		var head := local(s, p.xf * Vector3(0, p.size.y * 0.5, 0))
		var foot := local(s, p.xf * Vector3(0, -p.size.y * 0.5, 0))
		if float(e.y) < foot.y - 0.12 or float(e.y) > head.y:
			continue
		var on := foot.lerp(head, clampf((float(e.y) - foot.y) / (head.y - foot.y), 0.0, 1.0))
		if absf(float(e.z) - on.z) < (e.size as Vector3).z * 0.5 + 0.16:
			return true
	return false


# --- дорога внутри


## Клетки, которые уже щупали: пока судно то же, второй раз не щупают.
static func _map(s: Yard.Ship) -> Dictionary:
	var now := Time.get_ticks_msec()
	if int(_maps.rid) != s.rid or now > int(_maps.t):
		_maps = {"rid": s.rid, "t": now + 5000, "on": {}, "links": _links(s), "gates": _gates(s), "beams": _beams(s)}
	return _maps


static func stale() -> void:
	_maps.t = 0
	_doors.t = 0


## Лестницы между палубами: [низ, верх], места, куда с них сходят.
static func _links(s: Yard.Ship) -> Array:
	var out := []
	var back := s.xf.affine_inverse()
	for id in G.build.structure.near(s.xf.origin + Vector3(0, 2, 0), s.len() * 0.5 + 3.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.item != "ladder" or int(p.data.get("of", 0)) != s.rid or p.data.has("scaf"):
			continue
		var head := back * (p.xf * Vector3(0, p.size.y * 0.5, 0))
		var foot := back * (p.xf * Vector3(0, -p.size.y * 0.5, 0))
		var d := (foot - head) * Vector3(1, 0, 1)
		d = d.normalized() if d.length() > 0.05 else Vector3.RIGHT
		out.append([foot + d * 0.42 + Vector3(0, 0.05, 0), foot + d * 0.16 + Vector3(0, 0.05, 0), head + d * 0.18, head - d * 0.48])
	return out


## Двери в переборках: место стены, высота порога, где поперёк.
static func _gates(s: Yard.Ship) -> Array:
	var out := []
	for p in s.bulks:
		for z: float in Shaped.doors_of(p.data):
			out.append(Vector3(local(s, p.xf.origin).x, float(p.data.y0) + float(p.data.get("sill", 0.0)) + Shaped.KEEL.x * 0.5, z))
	return out


## Что под ногами в этой клетке: высота или NAN. y - на какой высоте стоял в соседней.
static func _under(s: Yard.Ship, m: Dictionary, k: Vector2i, y: float) -> float:
	var key := Vector3i(k.x, k.y, roundi(y * 4.0))
	if (m.on as Dictionary).has(key):
		return m.on[key]
	var p := Vector3(k.x * CELL.x, y, k.y * CELL.y)
	var out := NAN
	if absf(p.z) < half(s, p.x, y + 0.9) - 0.26 and p.x > float(s.stations[0].x) + 0.35 and p.x < Yard.nose(s) + 0.2:
		out = _foot(s, p, RISE)
		if is_nan(out) and (m.beams as Array).any(func(h: float) -> bool: return absf(h + Shaped.KEEL.x * 0.5 - y) < 0.25) and s.masts.any(func(b: Build.Piece) -> bool: return b.data.get("beam", "") == "cross" and absf(float(b.data.y) + Shaped.KEEL.x * 0.5 + b.size.y * 0.5 - y) < 0.25 and absf(float(b.data.x) - p.x) < 1.3):
			out = y  # с балки на балку перешагивают
		if not is_nan(out) and not Person.fits(s.xf * Vector3(p.x, out + 0.06, p.z)) and not (m.gates as Array).any(func(g: Vector3) -> bool: return absf(g.x - p.x) < 0.55 and absf(g.z - p.z) < 0.40 and absf(g.y - out) < 0.5):
			out = NAN
	m.on[key] = out
	return out


## Твёрдое под этим местом, не дальше deep вниз и вверх. NAN - пусто.
static func _foot(s: Yard.Ship, p: Vector3, deep: float) -> float:
	var h := G.ray(s.xf * (p + Vector3(0, deep + 0.15, 0)), s.xf * (p - Vector3(0, deep, 0)), G.LAYER_BUILD | G.LAYER_TERRAIN)
	return local(s, h.position).y if not h.is_empty() else NAN


## Кратчайшая дорога от любого из начал до цели, в осях киля. from: [[место, сколько уже прошёл, номер]]. ends - дойти до любого из них.
## {pts, n - номер начала, e - номер конца}. Пусто - не пройти.
static func _seek(s: Yard.Ship, from: Array, ends: Array) -> Dictionary:
	var m := _map(s)
	var cell := func(p: Vector3) -> Vector2i: return Vector2i(roundi(p.x / CELL.x), roundi(p.z / CELL.y))
	var goals := []
	for p: Vector3 in ends:
		goals.append([cell.call(p), p])
	var guess := func(p: Vector3) -> float:
		var d := 1e9
		for g: Array in goals:
			d = minf(d, G.flat((g[1] as Vector3) - p).length() + absf((g[1] as Vector3).y - p.y) * 1.5)
		return d
	var open := []  # [оценка, пройдено, клетка, высота, откуда, точки]
	var seen := {}
	for f: Array in from:
		var p: Vector3 = f[0]
		open.append([float(f[1]) + float(guess.call(p)), float(f[1]), cell.call(p), p.y, null, [p], int(f[2])])
	var n := 0
	while not open.is_empty() and n < MOST:
		var b := 0
		for i in range(1, open.size()):
			if float(open[i][0]) < float(open[b][0]):
				b = i
		var q: Array = open.pop_at(b)
		var key := Vector3i(q[2].x, q[2].y, roundi(float(q[3]) * 2.0))
		if seen.has(key):
			continue
		seen[key] = q
		n += 1
		for i in goals.size():
			if goals[i][0] == q[2] and absf((goals[i][1] as Vector3).y - float(q[3])) < RISE + 0.1:
				var pts: Array = [goals[i][1]]
				var k: Variant = q
				while k != null:
					for j in range((k[5] as Array).size() - 1, -1, -1):
						pts.push_front(k[5][j])
					k = k[4]
				return {"pts": _smooth(s, m, pts), "n": q[6], "e": i}
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var c: Vector2i = q[2] + Vector2i(dx, dz)
				var y := _under(s, m, c, q[3])
				if is_nan(y) or absf(y - float(q[3])) > RISE:
					continue
				var p := Vector3(c.x * CELL.x, y, c.y * CELL.y)
				if seen.has(Vector3i(c.x, c.y, roundi(y * 2.0))):
					continue
				var far := float(q[1]) + Vector2(dx * CELL.x, dz * CELL.y).length() + absf(y - float(q[3]))
				open.append([far + float(guess.call(p)), far, c, y, q, [p], q[6]])
		for l: Array in m.links:
			for d in 2:
				var a: Vector3 = l[0] if d == 0 else l[3]
				var here := Vector3(q[2].x * CELL.x, q[3], q[2].y * CELL.y)
				if G.flat(a - here).length() > 0.75 or absf(a.y - here.y) > 0.5:
					continue
				var to: Vector3 = l[3] if d == 0 else l[0]
				var far := float(q[1]) + absf(to.y - a.y) * 1.8 + 0.8
				open.append([far + float(guess.call(to)), far, cell.call(to), to.y, q, l.duplicate() if d == 0 else [l[3], l[2], l[1], l[0]], q[6]])
	return {}


## Спрямить: где между двумя точками всё под ногами ровно и свободно, лишних поворотов не делают.
static func _smooth(s: Yard.Ship, m: Dictionary, pts: Array) -> Array:
	var out := [pts[0]]
	var i := 0
	while i < pts.size() - 1:
		var j := mini(i + 6, pts.size() - 1)
		while j > i + 1 and not _straight(s, m, pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	return out


static func _straight(s: Yard.Ship, m: Dictionary, a: Vector3, b: Vector3) -> bool:
	if absf(a.y - b.y) > 0.12:
		return false
	var n := ceili(G.flat(b - a).length() / 0.3)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var y := _under(s, m, Vector2i(roundi(p.x / CELL.x), roundi(p.z / CELL.y)), a.y)
		if is_nan(y) or absf(y - p.y) > 0.12:
			return false
	return true


# --- где встать


## Место внутри, откуда удобно работать в точке c (в мире), и дорога туда с земли: {at, in, lv, rid, door, pts}. Пусто - внутрь не попасть.
## far - в острой корме и у штевня рядом не встать: дотягиваются издали, со стороны середины.
static func stand(s: Yard.Ship, c: Vector3, from := Vector3.INF, far := false) -> Dictionary:
	var l := local(s, c)
	var sg := 1.0 if l.z >= 0.0 else -1.0
	var wide := half(s, l.x, l.y)
	var list := []
	var most := 2.4 if not far else 4.6
	for dx: float in [0.0, 0.7, -0.7, 1.3, -1.3] if not far else [1.9, 2.5, 3.2, 4.0].map(func(d: float) -> float: return -signf(l.x) * d):
		for z: float in [l.z - sg * 0.75, l.z, 0.0, l.z - sg * 1.4]:
			var x := l.x + dx
			if Vector2(dx, z - l.z).length() < 0.4 and l.y < 1.0 or Vector2(dx, z - l.z).length() > most or x < float(s.stations[0].x) + 0.4 or x > Yard.nose(s):
				continue
			for y0: float in [l.y + 0.30, l.y + 1.55]:
				var h := G.ray(s.xf * Vector3(x, y0, z), s.xf * Vector3(x, y0 - 2.5, z), G.LAYER_BUILD)
				if h.is_empty():
					continue
				var y := local(s, h.position).y
				if absf(z) > half(s, x, y + 1.0) - 0.30 or l.y - y > REACH or list.any(func(q: Array) -> bool: return (q[1] as Vector3).distance_to(Vector3(x, y, z)) < 0.2):
					continue
				var p := Vector3(x, y, z)
				var d := G.flat(p - l).length()
				# Под самой доской не стоят, и сверху вниз дотягиваются хуже, чем перед собой.
				list.append([absf(d - 0.75) + maxf(0.0, y - l.y) * 0.8 + maxf(0.0, l.y - y - 1.5) * 0.6 + (0.8 if d < 0.35 and l.y > y + 0.3 and l.y < y + 1.9 else 0.0) + (G.flat(p - local(s, from)).length() * 0.12 if from != Vector3.INF else 0.0), p])
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	list = list.filter(func(q: Array) -> bool: return Person.fits(s.xf * ((q[1] as Vector3) + Vector3(0, 0.06, 0)))).slice(0, 4)
	if list.is_empty() or wide < 0.3:
		return {}
	var goals := list.map(func(q: Array) -> Vector3: return q[1])
	if from != Vector3.INF:
		var r := _seek(s, [[local(s, from), 0.0, 0]], goals)
		if not r.is_empty():
			return {"in": true, "rid": s.rid, "lv": 0, "at": s.xf * (goals[r.e] as Vector3), "pts": _out(s, r.pts)}
	var gates := doors(s)
	var starts := []
	for i in gates.size():
		starts.append([local(s, gates[i].pts[-1]), float(gates[i].cost) * 0.3, i])
	var r := _seek(s, starts, goals) if not starts.is_empty() else {}
	return {} if r.is_empty() else {"in": true, "rid": s.rid, "lv": 0, "at": s.xf * (goals[r.e] as Vector3), "door": gates[r.n], "pts": _out(s, r.pts)}


static func _out(s: Yard.Ship, pts: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p: Vector3 in pts:
		out.append(s.xf * (p + Vector3(0, 0.03, 0)))
	return out


# --- шаги


## С земли до двери в корпус: лестницы лесов и настил до неё.
static func _approach(s: Yard.Ship, door: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	if int(door.i) >= 0:
		out = Scaffold.way(Scaffold.web(s.rid, s.xf.origin, s.len()), -1, door.i)
	out.append_array(door.pts)
	return out


## Шаги до места st: с земли, с лесов или уже внутри. down - перед этим у него дело на земле.
static func climb(s: Yard.Ship, q: Person, st: Dictionary, carry := "", down := false, tries := 0) -> Array:
	var mind := q.brain as Mate
	var out := []
	if (down or mind.high.is_empty() or int(mind.high.rid) != int(st.rid)) and st.has("door"):
		var way := _approach(s, st.door)
		var foot := way[0]
		var up := (way[1] - foot) * Vector3(1, 0, 1) if way.size() > 1 else Vector3.ZERO
		var by := foot - up.normalized() * (0.8 if int(st.door.i) >= 0 else 0.35)
		by.y = G.world.top(by.x, by.z)
		if int(st.door.i) >= 0:
			out.append_array(Scaffold.front(q, by, up, down, carry, tries))
		out.append({"go": by, "r": minf(0.9 + 0.6 * tries, 2.4), "foot": true, "do": "", "t": 0.1, "carry": carry, "fn": Callable()})
	var box := {}
	out.append({"go": Vector3.INF, "r": 1.0, "do": "", "t": 99.0, "carry": carry, "high": true, "fn": Callable(), "ride": func(who: Person, dt: float) -> bool:
		if box.is_empty():
			box.i = 0
			box.way = _between(who, st)
			if (box.way as PackedVector3Array).is_empty():
				who._drop_steps()  # лестницу убрали, пока шёл: дело возьмут заново
				return false
		if not Scaffold._tread(who, box, dt, Mate.LADEN if carry != "" else Mate.LIGHT):
			_mark(who, st)
			return false
		_mark(who, st, true)
		return true})
	return out


## Помнит, что он на судне: отвлекут на полпути - выйдет той же дорогой.
static func _mark(q: Person, st: Dictionary, arrived := false) -> void:
	var s := _ship(int(st.rid), q.global_position)
	if s == null:
		return
	var l := local(s, q.global_position)
	if arrived or aboard(s, l):
		(q.brain as Mate).high = {"rid": st.rid, "lv": st.lv, "y": q.global_position.y, "t": 0.0, "in": true}
	elif q.global_position.y > G.world.top(q.global_position.x, q.global_position.z) + 0.35:
		(q.brain as Mate).high = {"rid": st.rid, "lv": st.lv, "y": q.global_position.y, "t": 0.0}


## Между бортов ли эта точка (в осях киля).
static func aboard(s: Yard.Ship, l: Vector3) -> bool:
	return not s.stations.is_empty() and l.x > float(s.stations[0].x) - 0.1 and l.x < s.len() * 0.5 and absf(l.z) < half(s, l.x, l.y + 0.5) - 0.05


static func _ship(rid: int, at: Vector3) -> Yard.Ship:
	for id in G.build.keels:
		var k: Build.Piece = G.build.parts.get(id)
		if k and int(k.data.get("rid", 0)) == rid and k.xf.origin.distance_to(at) < k.size.x + 20.0:
			return Yard.ship_of(k)
	return null


static func _between(q: Person, st: Dictionary) -> PackedVector3Array:
	var s := _ship(int(st.rid), q.global_position)
	var mind := q.brain as Mate
	if s == null:
		return PackedVector3Array()
	if mind.high.has("in"):
		if not st.has("door"):
			if (st.pts as PackedVector3Array)[0].distance_to(q.global_position) < 0.8:
				return st.pts
		var r := _seek(s, [[local(s, q.global_position), 0.0, 0]], [local(s, st.at)])
		return _out(s, r.pts) if not r.is_empty() else PackedVector3Array()
	if not st.has("door"):
		return PackedVector3Array()
	var way := _approach(s, st.door)
	if not mind.high.is_empty() and int(st.door.i) >= 0:
		# Уже на лесах: по настилу прямо к двери.
		var w := Scaffold.web(s.rid, s.xf.origin, s.len())
		var i := Scaffold.under(w, q.global_position)
		if i >= 0:
			way = Scaffold.way(w, i, st.door.i)
			way.append_array(st.door.pts)
	way.append_array(st.pts)
	return way


## Дорога наружу из корпуса: до двери, через борт и по лесам до настила to (-1 - до земли). Двери нет - через борт на руках, но не сквозь.
static func leave(s: Yard.Ship, at: Vector3, to := -1) -> PackedVector3Array:
	var l := local(s, at)
	var gates := doors(s)
	if not gates.is_empty():
		var r := _seek(s, [[l, 0.0, 0]], gates.map(func(g: Dictionary) -> Vector3: return local(s, g.pts[-1])))
		if not r.is_empty():
			var door: Dictionary = gates[r.e]
			var out := _out(s, r.pts)
			var back: PackedVector3Array = door.pts.duplicate()
			back.reverse()
			out.append_array(back)
			if int(door.i) >= 0:
				out.append_array(Scaffold.way(Scaffold.web(s.rid, s.xf.origin, s.len()), door.i, to))
			return out
	# Лестницы нет: подтягивается на кромку у ближнего борта и спрыгивает с другой стороны.
	var x := clampf(l.x, -s.len() * 0.3, s.len() * 0.3)
	var st := _station(s, x)
	var sg := 1.0 if l.z >= 0.0 else -1.0
	var top := brim(st) + Shaped.KEEL.x * 0.5
	var wide := Shaped.breadth(st, brim(st))
	var far := 0.0
	for k in 12:
		far = maxf(far, Shaped.breadth(st, brim(st) * k / 11.0))
	var down := s.xf * Vector3(x, 0, (far + 0.55) * sg)
	down.y = G.world.top(down.x, down.z) + 0.03
	return PackedVector3Array([s.xf * Vector3(x, l.y, (wide - 0.35) * sg), s.xf * Vector3(x, top + 0.12, (wide - 0.25) * sg), s.xf * Vector3(x, top + 0.14, (wide + 0.1) * sg), s.xf * Vector3(x, top, (far + 0.45) * sg), down])


## Человек внутри, а дело его уже не здесь: выходит. Пусто - остаётся где был.
static func tend(mind: Mate, q: Person, dt: float) -> Array:
	var h := mind.high
	if not h.has("way"):
		var day := G.sky.hour() < 22.0 and G.sky.hour() > 5.4
		if not q._steps.is_empty():
			if q._steps[0].get("high", false) and day:
				h.t = 0.0
				return []
		elif mind.m.job == "ship" and day:
			h.t = float(h.t) + dt
			if float(h.t) < 5.0:
				return []
		var s := _ship(int(h.rid), q.global_position)
		if s == null:
			mind.high = {}  # судно спустили или разобрали
			return []
		h.way = leave(s, q.global_position)
		h.i = 0
	if Scaffold._tread(q, h, dt, 1.7):
		q.global_position.y = G.world.top(q.global_position.x, q.global_position.z) + 0.05
		mind.high = {}
		if not q._steps.is_empty() and q._steps[0].get("high", false):
			q._drop_steps()
	return [Vector3.INF, 0.0]


## Открыли запись, а он стоит внутри обшитого корпуса: вспоминает, что он там.
static func recall(mind: Mate, q: Person) -> void:
	for id in G.build.keels:
		var k: Build.Piece = G.build.parts.get(id)
		if k == null or k.folk != 0 or k.xf.origin.distance_to(q.global_position) > k.size.x * 0.5 + 2.0:
			continue
		var s := Yard.ship_of(k)
		if s and s.stations.size() > 3:
			var l := local(s, q.global_position)
			if aboard(s, l) and walled(s, l) and l.y > -0.1:
				mind.high = {"rid": s.rid, "lv": 0, "y": q.global_position.y, "t": 0.0, "in": true}
			return


# --- поставить лестницу


## Есть ли вокруг настоящие леса, а не одни лестницы.
static func _woods(s: Yard.Ship) -> bool:
	return Scaffold.standing(s.rid, s.xf.origin, s.len()).any(func(p: Build.Piece) -> bool: return not p.data.k in ["hop", "lean"])


## Лестница через борт - дело одного: поднести жерди, подняться и поставить. Пусто - пока некуда.
static func rig(y: Shipyard, q: Person) -> Array:
	var s := y.ship()
	var woods := _woods(s)
	var near := 1.0 if local(s, y.s.depot).z >= 0.0 else -1.0
	var plan := seat(s, near, woods)
	if plan.is_empty():
		plan = seat(s, -near, woods)
	if plan.is_empty():
		return []
	var list: Array = [plan]
	if plan.has("out") and not ladders(s).any(func(p: Build.Piece) -> bool: return p.data.k == "lean"):
		list.push_front(plan.out)
	var need := {}
	for e: Dictionary in list:
		for id: String in e.need:
			need[id] = int(need.get(id, 0)) + int(e.need[id])
	for id: String in need.keys():
		if y.s.count(id) < int(need[id]):
			var mk := Scaffold._chop(y.s, q, id) if id == "stick" and y.s.count("log") > 0 else y.s._craft(q, id)
			if not mk.is_empty() or id != "rope":
				return mk
			need.erase("rope")  # волокна вокруг нет: вяжут лыком
			for e: Dictionary in list:
				(e.need as Dictionary).erase("rope")
	y.s.spend(need)
	y.hop = {"q": q, "need": need}
	var undo := func() -> void:
		if not y.hop.is_empty() and is_same(y.hop.need, need):
			y.hop = {}
			for id: String in need:
				y.s.add(id, int(need[id]))
	var steps := [y.s.front.lift(q, need)]
	for k: Dictionary in list:
		var head: Vector3 = (k.xf as Transform3D) * Vector3(0, (k.size as Vector3).y * 0.5, 0)
		var one := {"go": Vector3.INF, "high": true, "r": 1.0, "do": "build", "sure": true, "t": 2.0, "face": head, "carry": "", "undo": undo, "fn": func() -> void:
			if k.data.k == "hop":
				y.hop = {}
			else:
				for id: String in k.need:
					need[id] = int(need.get(id, 0)) - int(k.need[id])  # эти жерди уже в деле
			G.build.aloft = true
			G.build.add("ladder", k.xf, k.size, (k.data as Dictionary).duplicate(true), true)
			G.build.aloft = false
			stale()
			Scaffold.touch(s.rid)
			G.snd.at("place_wood2", head, -4.0)}
		if k.data.k == "lean":
			# С земли: встаёт у подножия и приставляет.
			var foot: Vector3 = (k.xf as Transform3D) * Vector3(0, -(k.size as Vector3).y * 0.5, 0) + s.xf.basis.z * float(k.data.side) * 0.55
			foot.y = G.world.top(foot.x, foot.z)
			one.go = foot
			one.erase("high")
			one.carry = "beam"
		elif woods:
			var st := Scaffold.spot(s.rid, s.xf.origin, s.len(), head)
			if st.is_empty():
				undo.call()
				return []
			steps.append_array(Scaffold.climb(q, st, "beam", true))
		else:
			# По той, что снаружи, до кромки, и оттуда опускает вторую внутрь.
			var o: Dictionary = plan.out
			var box := {"i": 0, "t": 2.0, "way": PackedVector3Array([(o.xf as Transform3D) * Vector3(0, -(o.size as Vector3).y * 0.5 + 0.1, 0.28), (o.xf as Transform3D) * Vector3(0, (o.size as Vector3).y * 0.5 - 1.0, 0.28)])}
			one.erase("face")
			one.ride = func(who: Person, dt: float) -> bool:
				# Стоит на перекладинах: пока ставит вторую, его держит лестница, а не пол.
				var up := Scaffold._tread(who, box, dt, 1.2)
				if who.global_position.y > G.world.top(who.global_position.x, who.global_position.z) + 0.3:
					(who.brain as Mate).high = {"rid": s.rid, "lv": 0, "y": who.global_position.y, "t": 0.0}
				if up:
					box.t = float(box.t) - dt
				if not up or float(box.t) > 0.0:
					return false
				(one.fn as Callable).call()
				return true
			one.carry = "beam"
		steps.append(one)
	return steps


## Убрать лестницу: она стоит там, где осталось положить последние доски. Поставят её потом заново, уже на готовый настил.
static func unrig(y: Shipyard, q: Person, p: Build.Piece) -> Array:
	var s := y.ship()
	var head := p.xf * Vector3(0, p.size.y * 0.5, 0)
	var st := Scaffold.spot(s.rid, s.xf.origin, s.len(), head) if _woods(s) else {}
	var none := {}
	y.hop = {"q": q, "need": none}
	var undo := func() -> void:
		if not y.hop.is_empty() and is_same(y.hop.need, none):
			y.hop = {}
	var steps := Scaffold.climb(q, st) if not st.is_empty() else []
	var out := Scaffold._beside(p)
	steps.append({"go": Vector3.INF if not st.is_empty() else out, "high": not st.is_empty(), "r": 1.6, "do": "cut", "sure": true, "t": 1.6, "face": head, "carry": "", "undo": undo, "fn": func() -> void:
		y.hop = {}
		for l in ladders(s) if st.is_empty() else [p]:  # без лесов снимают обе: наружная без внутренней ни к чему
			if G.build.parts.get(l.id) != l:
				continue
			var got := Scaffold.back(l)
			G.build.remove(l.id)
			for id: String in got:
				y.s.add(id, int(got[id]))
		stale()
		Scaffold.touch(s.rid)})
	return steps
