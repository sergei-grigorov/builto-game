class_name Doorway
## Дорога жильца между своей комнатой и улицей: дверь, галерея, лестница. Этот отрезок он проходит по точкам, как по дорожке:
## косяки, перила и ступени в сетке движения жителей слишком тесные.

const DEEP: Dictionary = {"rich": 5.0, "hall": 6.2, "manor": 5.8, "tall": 4.6, "tower3": 4.6, "stone2": 6.0, "stone3": 6.0}
const HALF: Dictionary = {"house": 2.1, "rich": 2.8, "hall": 3.7, "manor": 3.5, "tall": 2.7, "tower3": 2.7, "barrack": 1.7, "stone2": 3.0, "stone3": 3.0}
const STONE := 2.8  # от пола до пола в каменном доме


## Дорога из комнаты, где живут у home. {f - дверь: начало на полу под ней, -z на улицу; door - её номер, way - точки от порога до земли,
## deep, half - комната за дверью, y - её пол}. Пусто - двери нет: шалаш, развалины.
static func of(v: Dictionary, home: Vector3) -> Dictionary:
	var i := _plot(v, home)
	if i < 0:
		return {}
	var k: String = v.done[i]
	if str(v.style) == "tent" and k == "house":
		return _flap(home)
	var raised: bool = (v.get("loft", {}) as Dictionary).has(str(i))
	var stone := k in ["stone2", "stone3"]
	var step := STONE if stone else Blueprint.storey(G.folk._mat(v, k), G.folk._tall(v, k))
	var floor_ := roundi((home.y - 0.4 - G.vec(v.plots[i]).y) / step)
	var door := _door(home - Vector3(0, step * floor_ if stone else 0.0, 0), k == "barrack")
	if door == null:
		return {}
	var z := door.xf.basis.z.normalized()
	if z.dot(home - door.xf.origin) < 0.0:
		z = -z
	var f := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), door.xf.origin - Vector3(0, door.size.y * 0.5 - 0.05, 0))
	var way: Array[Vector3] = []
	if stone:
		if floor_ > 0:
			# Внутри по приставной лестнице через лаз: он на всех этажах в одном углу.
			var x := (6.6 if i % 2 else 7.4) * 0.5 - 0.82
			way = [Vector3(x - 0.75, step * floor_, 5.1), Vector3(x, step * floor_, 5.1), Vector3(x, 0, 5.1), Vector3(1.2, 0, 3.6)]
		way.append_array([Vector3(0, 0, 0.9), Vector3(0, -0.1, -1.3)] as Array[Vector3])
	elif (v.get("yards", {}) as Dictionary).has(str(i)):
		var id := Houses.id_of(v.yards[str(i)])
		var fore := Houses.fore(id)
		if Houses.BOOK[id].has("lift"):
			var up := float(Houses.BOOK[id].lift)
			way = [Vector3(0, 0, 0.9), Vector3(0, 0, 0.1 - fore), Vector3(0, -up - 0.1, -fore - 2.0), Vector3(0, -up - 0.3, -fore - 2.7)]
		else:
			way = [Vector3(0, 0, 0.9), Vector3(0, 0, -maxf(0.4, fore - 0.2)), Vector3(0, -0.1, -fore - 1.4)]
	elif str(v.style) == "stilt" and k == "house":
		way = [Vector3(0, 0, 0.9), Vector3(0, 0, -0.25), Vector3(0, -1.76, -2.1), Vector3(0, -1.9, -2.8)]
	elif k in ["tall", "tower3", "manor"] or raised:
		var w := 7.6 if k == "manor" else 6.0 if not raised else 4.6 if i % 2 else 5.2
		var top := w * 0.5 - 0.90
		var foot := top - step * 0.98
		way = [Vector3(0, 0, 0.9), Vector3(0, 0, -0.85)]
		for n in range(floor_, 0, -1):
			var y := (n - floor_) * step
			way.append_array([Vector3(top + 0.3, y, -0.85), Vector3(top + 0.3, y, -2.11), Vector3(top, y, -2.11), Vector3(foot, y - step, -2.11)] as Array[Vector3])
			if n > 1:
				way.append_array([Vector3(foot - 0.55, y - step, -2.11), Vector3(foot - 0.55, y - step, -0.85)] as Array[Vector3])
			else:
				way.append(_landing(f, way[-1], foot, y - step - 0.2))
		if floor_ == 0:
			# Между столбом галереи и нижней ступенью.
			var gap := foot - (0.75 if w > 5.0 else 0.35)
			way.append_array([Vector3(gap, -0.05, -0.85), Vector3(gap, -0.1, -1.6)] as Array[Vector3])
			way.append(_landing(f, way[-1], foot, -0.2))
	else:
		way = [Vector3(0, 0, 0.9), Vector3(0, -0.1, -1.3)]
	var out := PackedVector3Array()
	for p in way:
		out.append(f * p)
	var last := out[-1]
	out[-1].y = clampf(G.world.surface(last.x, last.z, last.y + 1.5), last.y - 1.2, last.y + 0.5) + 0.05
	var yard: Dictionary = v.get("yards", {})
	if yard.has(str(i)):
		var s := Houses.size(Houses.id_of(yard[str(i)]))
		var mid := f.affine_inverse() * (home * Vector3(1, 0, 1) + Vector3(0, f.origin.y, 0))
		return {"f": f, "door": door.id, "way": out, "deep": s.y - 0.4, "half": s.x * 0.5 - 0.3, "y": 0.0, "mid": mid.x}
	return {"f": f, "door": door.id, "way": out, "deep": float(DEEP.get(k, 4.2)), "half": float(HALF.get(k, 2.1)), "y": step * floor_ if stone else 0.0}


## Куда сходят у низа наружной лестницы. В старых деревнях сосед бывает поставлен вплотную, и бревно его угла торчит как раз там:
## тогда обходят его со стороны галереи.
static func _landing(f: Transform3D, from: Vector3, foot: float, y: float) -> Vector3:
	var first := Vector3(foot - 0.9, y, -2.3)
	for e: Vector2 in [Vector2(0.9, -2.3), Vector2(1.0, -1.7), Vector2(1.5, -1.9), Vector2(1.1, -1.2)]:
		var to := Vector3(foot - e.x, y, e.y)
		var on := (to - from) * Vector3(1, 0, 1)
		var side := on.normalized().cross(Vector3.UP) * 0.22
		if [0.6, 0.85, 1.1, 1.4].all(func(h: float) -> bool: return [Vector3.ZERO, side, -side].all(func(d: Vector3) -> bool: return G.ray(f * (Vector3(from.x, y + h, from.z) + d), f * (to + Vector3(0, h, 0) + on.normalized() * 0.25 + d), G.LAYER_BUILD).is_empty())):
			return to
	return first


## Чум: вместо двери просвет между полотнищами. Он там, где полотнища нет.
static func _flap(home: Vector3) -> Dictionary:
	var c := home - Vector3(0, 0.4, 0)
	var sum := Vector3.ZERO
	var n := 0
	for id in G.build.structure.near(c + Vector3(0, 1.2, 0), 2.6):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.item == "sailcloth" and G.flat(q.xf.origin - c).length() < 1.5:
			sum += (q.xf.origin - c) * Vector3(1, 0, 1)
			n += 1
	if n < 3 or sum.length() < 0.3:
		return {}
	var z := sum.normalized()  # от просвета внутрь
	var f := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), c - z * 1.45)
	var out := PackedVector3Array([f * Vector3(0, 0.02, 1.0), f * Vector3(0, 0, -1.0)])
	out[1].y = clampf(G.world.surface(out[1].x, out[1].z, out[1].y + 1.5), out[1].y - 1.2, out[1].y + 0.5) + 0.05
	return {"f": f, "door": -1, "way": out, "deep": 2.7, "half": 1.35, "y": 0.0}


static func _plot(v: Dictionary, home: Vector3) -> int:
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if Folk.UNITS.has(v.done[i]) and G.flat(G.vec(v.plots[i]) - home).length() < (2.6 if v.done[i] == "barrack" else 0.6):
			return i
	return -1


## two - у барака две двери рядом, на высоте одной: берут ту, что ближе к этой половине.
static func _door(at: Vector3, two := false) -> Build.Piece:
	var best: Build.Piece = null
	var least := 1.5
	for id in G.build.structure.near(at + Vector3(0, 0.9, 0), 4.2):
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or q.item != "door":
			continue
		var off := absf(q.xf.origin.y - at.y - 0.9)
		if off < 1.5 and two:
			off += G.flat(q.xf.origin - at).length() * 0.1
		if off < least:
			least = off
			best = q
	return best


## В своей ли комнате точка.
static func inside(d: Dictionary, p: Vector3) -> bool:
	var q := (d.f as Transform3D).affine_inverse() * p
	return q.z > 0.1 and q.z < float(d.deep) and absf(q.x - float(d.get("mid", 0.0))) < float(d.half) and q.y > float(d.y) - 0.8 and q.y < float(d.y) + 1.9


## Дорога наружу с того места, где стоит p: из комнаты - вся, с галереи или лестницы - остаток.
static func out(d: Dictionary, p: Vector3) -> PackedVector3Array:
	var way: PackedVector3Array = d.way
	if inside(d, p):
		return way.duplicate()  # свой список: идущий вычёркивает из него пройденное
	var best := 0.9
	var from := -1
	for i in way.size() - 1:
		var q := Geometry3D.get_closest_point_to_segment(p, way[i], way[i + 1])
		if q.distance_to(p) < best:
			best = q.distance_to(p)
			from = i + 1
	# У самой земли дорожка уже не нужна.
	return way.slice(from) if from > 0 and p.y > way[-1].y + 0.7 else PackedVector3Array()


static func back(d: Dictionary) -> PackedVector3Array:
	var way: PackedVector3Array = (d.way as PackedVector3Array).duplicate()
	way.reverse()
	return way


## Открыть или закрыть за собой. Возвращает, пришлось ли трогать дверь.
static func swing(id: int, open: bool) -> bool:
	if G.build == null:
		return false  # мир уже разбирают
	var q: Build.Piece = G.build.parts.get(id)
	if q != null and q.node == null and bool(q.data.get("open", false)) != open:
		G.build.open_eye(q)  # поодаль у двери своего узла нет
	if q != null and q.hid and q.data.has("lot") and bool(q.data.get("open", false)) != open:
		G.folk.quarter.show(q.data.lot)
	if q == null or not q.node is Fitted or bool(q.data.get("open", false)) == open:
		return false
	return (q.node as Fitted).toggle()
