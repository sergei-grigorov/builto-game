class_name Camp
## Шалаш: козелки из связанных палок, на них перекладина, по бокам палки остова, сверху ветки с листвой или лапник.
## Перекладина одним концом может лежать на земле. Ветка без остова под ней проваливается.

const POLES: Array[String] = ["stick", "bamboo", "log", "log_birch", "log_clean", "beam", "yard", "mast"]
const BOUGH := Vector3(0.95, 0.12, 1.0)
const LEAN := 0.62  # насколько отставлен низ ската от перекладины, долей высоты

static var aimed: Build.Piece = null  # перекладина, на скат которой смотрят
static var host: Vehicle = null  # шалаш на плоту или лодке: тогда всё считаем в осях судна


## Детали вокруг точки: в постройке или на судне.
static func _pool(p: Vector3, r: float) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	if host:
		for q in host.parts:
			if q.xf.origin.distance_to(p) < r + q.size.x * 0.5:
				out.append(q)
		return out
	for id in G.build.structure.near(p, r):
		var q: Build.Piece = G.build.parts.get(id)
		if q:
			out.append(q)
	return out


## Высота пола: земля или палуба.
static func _ground(x: float, z: float, y: float) -> float:
	return host.floor_at(Vector3(x, y, z)) if host else G.world.surface(x, z, y)


static func _me() -> Vector3:
	return host.global_transform.affine_inverse() * G.player.global_position if host else G.player.global_position


static func _here(t: Build.Piece) -> Build.Piece:
	host = t.v if t else null
	return host._real(t) if host else t


static func tall(k: float) -> float:
	return 0.75 + 0.17 * k


static func size_of(k: float) -> Vector3:
	var h := tall(k)
	return Vector3(h * 0.95, h, 0.14)


## Две ноги накрест: между ними можно пролезть.
static func legs(size: Vector3) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s * size.x * 0.48, -size.y * 0.5, 0)
		var b := Vector3(-s * size.x * 0.08, size.y * 0.5, 0)
		out.append(Shaped._hull_of(a, b, Vector3(0.045, 0, 0), Vector3(0, 0, 0.045)))
	return out


static func fork(p: Build.Piece) -> Vector3:
	return p.xf * Vector3(0, p.size.y * 0.36, 0)


static func helps(id: String, t: Build.Piece) -> bool:
	if id == "trestle":
		return true
	if t == null or t.v and t.v.parts.size() > 160:
		return false
	if t.item == "trestle":
		return id in POLES or id.begins_with("bough")
	return t.data.has("camp") and (id == "stick" or id == "bamboo" or id.begins_with("bough"))


## Сквозь редкий остов взгляд проходит насквозь, поэтому скат ищем сами: пересекаем луч с его плоскостью.
static func look(id: String, from: Vector3, dir: Vector3, reach: float, on: Vehicle = null) -> Vector3:
	aimed = null
	if not id.begins_with("bough"):
		return Vector3.INF
	host = on if on and on.parts.size() < 160 else null
	if host:
		var inv := host.global_transform.affine_inverse()
		from = inv * from
		dir = inv.basis * dir
	var best := reach
	var out := Vector3.INF
	for r in _camp(from + dir * 1.5, "ridge"):
		var side := _side(r, from)
		var s := _slope(r, 0.0, side)
		var hit: Variant = Plane(s[2], s[0]).intersects_ray(from, dir)
		if hit == null:
			continue
		var p: Vector3 = hit
		var d := p.distance_to(from)
		var u := (p - r.xf.origin).dot(s[3])
		if d < best and absf(u) < r.size.x * 0.5 + 0.2 and p.y < (s[0] as Vector3).y + 0.35 and p.y > (s[1] as Vector3).y - 0.3:
			best = d
			out = p
			aimed = r
	return host.global_transform * out if host and aimed else out


static func plan(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float, turn: float) -> Dictionary:
	t = _here(t)
	if host == null:
		return _plan(st, hit, t, yaw, turn)
	var g := host.global_transform
	var inv := g.affine_inverse()
	var q := _plan(st, {"position": inv * (hit.position as Vector3), "normal": inv.basis * (hit.normal as Vector3)}, t, yaw - g.basis.get_euler().y, turn)
	if q.bad == "" and not _fits(q):
		q.bad = Lang.t("На плоту не хватает места")
	q.xf = g * (q.xf as Transform3D)
	return q


## Концы перекладины и низ скатов не висят над водой.
static func _fits(q: Dictionary) -> bool:
	var xf: Transform3D = q.xf
	for s: float in [-0.5, 0.5]:
		var p := xf * Vector3(s * float(q.size.x), 0, 0)
		if not host.has_floor(p, 0.35):
			return false
	return true


static func _plan(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float, turn: float) -> Dictionary:
	if st.id == "trestle":
		return _trestle(st, hit, t, yaw + deg_to_rad(turn))
	if t.item == "trestle" and not st.id.begins_with("bough"):
		return _ridge(st, t, turn)
	var ridge := _ridge_of(t)
	if ridge == null:
		return {"yard": true, "xf": Transform3D(Basis.IDENTITY, hit.position), "size": Vector3.ONE * 0.05, "target": t, "bad": Lang.t("Сначала положи на козелки перекладину")}
	if st.id.begins_with("bough"):
		return _bough(ridge, hit)
	return _rafter(st, ridge, hit)


static func _near(item: String, p: Vector3, r: float) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for q in _pool(p, r):
		if q.item == item:
			out.append(q)
	return out


static func _trestle(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float) -> Dictionary:
	var k := float(st.get("k", 2))
	var size := size_of(k)
	var at: Vector3 = hit.position
	var b := Basis(Vector3.UP, deg_to_rad(snappedf(rad_to_deg(yaw), 15.0)))
	var why := Lang.t("Козелки. Поставь вторые напротив и положи перекладину")
	for q in _near("trestle", at, 4.6):
		# Вторые козелки встают в створ с первыми.
		var d := at - q.xf.origin
		b = q.xf.basis.orthonormalized()
		at -= b.x * d.dot(b.x)
		why = Lang.t("В створ с первыми: %s м") % G.fmt(absf(d.dot(b.z)))
		break
	at.y = _ground(at.x, at.z, at.y + 1.0) if t == null else at.y
	var bad := "" if (hit.normal as Vector3).y > 0.6 else Lang.t("Козелки ставят на землю или на пол")
	return {"yard": true, "xf": Transform3D(b, at + Vector3(0, size.y * 0.5 - 0.05, 0)), "size": size, "target": t, "data": {"k": int(k)}, "bad": bad, "why": why}


static func _ridge(st: Dictionary, t: Build.Piece, turn: float) -> Dictionary:
	var d: Dictionary = Items.get_def(st.id)
	var size: Vector3 = d.part.size
	if st.has("l"):
		size.x = st.l
	var a := fork(t)
	var look := G.player.look() if host == null else host.global_basis.inverse() * G.player.look()
	var n := t.xf.basis.orthonormalized().z
	if n.dot(look) < 0.0:
		n = -n
	if turn != 0.0:
		n = -n
	var other: Build.Piece = null
	var bd := 6.0
	for q in _near("trestle", a, 6.0):
		var v := fork(q) - a
		if q != t and v.length() < bd and absf(v.normalized().dot(n)) > 0.8:
			bd = v.length()
			other = q
	var b: Vector3
	var why := Lang.t("Перекладина на двух козелках")
	if other:
		b = fork(other)
	else:
		# Одни козелки: дальний конец ложится на землю.
		var h := a.y - _ground(a.x, a.z, a.y)
		var far := maxf(size.x, 2.6) if st.id == "stick" else size.x
		var run := sqrt(maxf(far * far - h * h, 0.4))
		b = a + n * run
		b.y = _ground(b.x, b.z, a.y + 0.5) + 0.05
		why = Lang.t("Перекладина с козелков на землю")
	var len := a.distance_to(b) + (0.36 if other else 0.12)
	var cost := 1
	if st.id == "stick":
		cost = maxi(1, ceili(len / 1.55))
		size.x = len
	elif size.x < len - 0.3:
		return {"yard": true, "xf": Transform3D(Basis.IDENTITY, a), "size": size, "target": t, "bad": Lang.t("Не достаёт до вторых козелков: нужна длина %s м") % G.fmt(len)}
	var x := (b - a).normalized()
	var z := x.cross(Vector3.UP).normalized()
	var up := z.cross(x)
	var bad := ""
	for q in _camp(a, "ridge"):
		if q.xf.origin.distance_to((a + b) * 0.5) < 0.6:
			bad = Lang.t("Перекладина уже лежит")
	if cost > 1 and G.player.bag.count("stick") < cost:
		bad = Lang.t("Нужно палок: %d") % cost
	return {"yard": true, "xf": Transform3D(Basis(x, up, z), (a + b) * 0.5 + up * size.y * 0.5), "size": size, "target": t, "data": {"camp": "ridge", "rid": Rig.fresh(), "cost": cost}, "bad": bad, "why": why, "cost": cost}


static func _camp(p: Vector3, kind: String) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for q in _pool(p, 7.0):
		if q.data.get("camp", "") == kind:
			out.append(q)
	return out


static func _ridge_of(t: Build.Piece) -> Build.Piece:
	if t.data.get("camp", "") == "ridge":
		return t
	for q in _camp(t.xf.origin, "ridge"):
		if int(q.data.rid) == int(t.data.get("ridge", -1)) or t.item == "trestle":
			return q
	return null


## Скат: точка на перекладине u (метры от середины), сторона side. Возвращает верх, низ и нормаль наружу.
static func _slope(r: Build.Piece, u: float, side: float) -> Array:
	var x := r.xf.basis.orthonormalized().x
	var top := r.xf.origin + x * u + Vector3(0, r.size.y * 0.2, 0)
	var flat := Vector3(x.x, 0, x.z).normalized()
	var out := flat.cross(Vector3.UP) * side
	var g := _ground(top.x, top.z, top.y)
	var h := maxf(top.y - g, 0.25)
	var low := top + out * maxf(h * LEAN, 0.3)
	low.y = _ground(low.x, low.z, top.y) - 0.04
	var d := (low - top).normalized()
	var n := d.cross(x)
	if n.y < 0.0:
		n = -n
	return [top, low, n.normalized(), x]


static func _side(r: Build.Piece, p: Vector3) -> float:
	var x := r.xf.basis.x
	var out := Vector3(x.x, 0, x.z).cross(Vector3.UP)
	return 1.0 if (p - r.xf.origin).dot(out) >= 0.0 else -1.0


static func _rafter(st: Dictionary, r: Build.Piece, hit: Dictionary) -> Dictionary:
	var side := _side(r, _me())
	var half := r.size.x * 0.5 - 0.12
	var u := clampf(((hit.position as Vector3) - r.xf.origin).dot(r.xf.basis.orthonormalized().x), -half, half)
	u = snappedf(u, 0.05)
	var mine := _camp(r.xf.origin, "rafter").filter(func(q: Build.Piece) -> bool: return int(q.data.ridge) == int(r.data.rid) and float(q.data.side) == side)
	var step := 1.0
	for i in 40:
		var clash := false
		for q: Build.Piece in mine:
			if absf(float(q.data.u) - u) < 0.24:
				clash = true
				break
		if not clash:
			break
		u += 0.25 * step
		if u > half:
			step = -1.0
			u = half
	var s := _slope(r, u, side)
	var len: float = (s[0] as Vector3).distance_to(s[1]) + 0.16
	var size: Vector3 = Items.get_def(st.id).part.size
	var cost := maxi(1, ceili(len / (size.x + 0.15)))
	size.x = len
	var y: Vector3 = s[2]
	var x: Vector3 = ((s[1] as Vector3) - (s[0] as Vector3)).normalized()
	var bad := "" if G.player.bag.count(st.id) >= cost else Lang.t("Нужно палок: %d") % cost
	return {"yard": true, "xf": Transform3D(Basis(x, y, x.cross(y)), ((s[0] as Vector3) + (s[1] as Vector3)) * 0.5 + y * 0.05), "size": size, "target": r, "data": {"camp": "rafter", "ridge": int(r.data.rid), "side": side, "u": u, "cost": cost}, "bad": bad, "why": Lang.t("Остов: на него лягут ветки"), "cost": cost}


static func _bough(r: Build.Piece, hit: Dictionary) -> Dictionary:
	var side := _side(r, _me())
	var cols := maxi(1, ceili((r.size.x - 0.2) / 0.78))
	var aim := (hit.position as Vector3)
	var x := r.xf.basis.orthonormalized().x
	var mine := _camp(r.xf.origin, "bough").filter(func(q: Build.Piece) -> bool: return int(q.data.ridge) == int(r.data.rid) and float(q.data.side) == side)
	var best := {}
	var bd := 1e9
	for c in cols:
		var u := (float(c) + 0.5) / cols * r.size.x - r.size.x * 0.5
		var s := _slope(r, u, side)
		var len: float = (s[0] as Vector3).distance_to(s[1])
		var rows := maxi(1, ceili(len / 0.82))
		for row in rows:
			if mine.any(func(q: Build.Piece) -> bool: return int(q.data.col) == c and int(q.data.row) == row):
				continue
			# Снизу вверх, внахлёст: так вода стекает.
			var at := (s[1] as Vector3).lerp(s[0], minf((row + 0.5) * 0.82 / len, 1.0 - 0.3 / len))
			var d := at.distance_to(aim) + row * 0.35 + (4.0 if host and not _held(r, side, u) else 0.0)
			# На плоту край ветки не висит над водой: предлагаем место, куда она ляжет целиком.
			if host and not (host.has_floor(at + x * BOUGH.x * 0.5, 0.35) and host.has_floor(at - x * BOUGH.x * 0.5, 0.35)):
				d += 8.0
			if d < bd:
				bd = d
				var n: Vector3 = s[2]
				var down := ((s[1] as Vector3) - (s[0] as Vector3)).normalized()
				var tilt := (n + down * 0.10).normalized()
				best = {"yard": true, "xf": Transform3D(Basis(x, tilt, x.cross(tilt).normalized()).orthonormalized(), at + n * (0.12 + 0.02 * row)), "size": BOUGH, "target": r, "data": {"camp": "bough", "ridge": int(r.data.rid), "side": side, "u": u, "col": c, "row": row}, "bad": Lang.t("Под веткой нет палок: провалится") if host and not _held(r, side, u) else "", "why": Lang.t("Лёг на остов") if _held(r, side, u) else Lang.t("Под веткой нет палок: провалится")}
				var z: Vector3 = (best.xf as Transform3D).basis.z
				if z.dot(down) < 0.0:
					best.xf = Transform3D(Basis(-x, tilt, -z).orthonormalized(), (best.xf as Transform3D).origin)
	if best.is_empty():
		return {"yard": true, "xf": r.xf, "size": Vector3.ONE * 0.05, "target": r, "bad": Lang.t("Этот скат уже закрыт")}
	return best


## Место внутри шалаша: под серединой перекладины, на лежанке или на земле. INF - слишком низко или это не шалаш.
static func hut(t: Build.Piece) -> Vector3:
	t = _here(t)
	var r := _ridge_of(t)
	if r == null or _camp(r.xf.origin, "rafter").size() + _camp(r.xf.origin, "bough").size() < 3:
		return Vector3.INF
	var top := r.xf.origin
	var g := _ground(top.x, top.z, top.y)
	var y := g
	for q in _pool(top - Vector3(0, 0.7, 0), 1.4):
		if (q.fix == "bed" or q.item == "rug") and G.flat(q.xf.origin - top).length() < maxf(q.size.x, q.size.z) * 0.5:
			y = maxf(y, q.xf.origin.y + q.size.y * 0.5)
	if top.y - y <= 0.75:
		return Vector3.INF
	var at := Vector3(top.x, y + 0.02, top.z)
	return host.global_transform * at if host else at


## Перекладины шалашей рядом: и тех, что игрок сложил сам, и тех, что поставил отряд, путники или жители.
static func _ridges(p: Vector3) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for q in _pool(p, 7.0):
		if q.data.get("camp", "") == "ridge" or q.item == "stick" and q.size.x > 2.4 and absf(q.xf.basis.x.normalized().y) < 0.3 and (q.data.has("tent") or q.data.has("trek") or q.data.has("halt")):
			out.append(q)
	return out


## Рядом шалаш: в нём ползают, а не ходят.
static func low_near(p: Vector3) -> bool:
	host = G.player.deck if is_instance_valid(G.player.deck) and G.player.deck.parts.size() < 160 else null
	if host:
		p = host.global_transform.affine_inverse() * p
	for r in _ridges(p):
		if G.flat(r.xf.origin - p).length() < r.size.x * 0.5 + 1.3:
			return true
	return false


## Идёт ли он прямо во вход: у торца перекладины и вдоль неё. Тогда пригибается сам, кнопку «присесть» искать не надо.
static func at_door(p: Vector3, way: Vector3) -> bool:
	host = G.player.deck if is_instance_valid(G.player.deck) and G.player.deck.parts.size() < 160 else null
	if host:
		p = host.global_transform.affine_inverse() * p
		way = host.global_basis.inverse() * way
	for r in _ridges(p):
		var x := (r.xf.basis.x * Vector3(1, 0, 1)).normalized()
		var d := (p - r.xf.origin) * Vector3(1, 0, 1)
		var along := d.dot(x)
		var gap := absf(along) - r.size.x * 0.5
		if r.xf.origin.y - p.y > 0.4 and r.xf.origin.y - p.y < 1.8 and gap > -0.5 and gap < 0.75 and (d - x * along).length() < 0.6 and way.dot(x) * signf(along) < -0.75:
			return true
	return false


static func _held(r: Build.Piece, side: float, u: float) -> bool:
	for q in _camp(r.xf.origin, "rafter"):
		if int(q.data.ridge) == int(r.data.rid) and float(q.data.side) == side and absf(float(q.data.u) - u) < 0.5:
			return true
	return false


## Ветка легла. Без палок под ней она подержится миг и провалится внутрь.
static func placed(id: int, data: Dictionary) -> void:
	if data.get("camp", "") != "bough" or not G.build.parts.has(id):
		return
	host = null
	var r := _ridge_of(G.build.parts[id])
	if r and _held(r, float(data.side), float(data.u)):
		return
	G.build.doom(id, 0.7, Vector3.DOWN * 0.5)
	G.say(Lang.t("Ветка провалилась: сначала положи на перекладину палки"), "bad")
