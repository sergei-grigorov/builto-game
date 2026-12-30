class_name Climb
## По чему можно лезть: лестница, верёвка с узлами и трап за бортом, ванты с выбленками, рея. Возвращает ближайшее:
## at - точка опоры, n - наружу от неё, up - куда лезут, t - доля пути наверх, v - судно, если лезем по нему.

const REACH := 0.72
const STEP := 1.1  # до реи с вант дотягиваются дальше: сами тянутся к ней
const LEAN := 0.98  # с палубы до вант тянутся через планширь, а кто уже на них, того качка не стряхнёт
const DOWN := 2.6  # с верхних вант до нижних, вокруг марса
const WET := 1.9  # из воды хватаются за вант-путенсы под русленем и подтягиваются
const OVER := 0.2  # до этой доли пути поднимаются по наружной стороне вант, выше перелезают внутрь, к мачте


## held - уже держится за ванты.
static func find(c: Vector3, rigs := true, wet := false, nets := true, held := false) -> Dictionary:
	var best := {}
	var bd := WET if wet else REACH
	for id in G.build.structure.near(c, 1.2):
		var p: Build.Piece = G.build.parts.get(id)
		if p:
			var q := _try(p, p.xf, c)
			if not q.is_empty() and q.d < bd:
				bd = q.d
				best = q
	for node: Node in G.game.vehicles.get_children():
		var v := node as Vehicle
		if v == null or v.lost or v.global_position.distance_to(c) > v._len + 14.0:
			continue
		for p: Build.Piece in v.climbs:
			if not nets and p.data.get("form", "") == "net":
				continue
			var net: bool = p.data.get("form", "") == "net"
			var near := net and not wet and (held or G.player.deck == v)
			var q := _try(p, v.global_transform * p.xf, c, WET if wet and net else LEAN if near else REACH)
			if near and not q.is_empty():
				q.d = float(q.d) * REACH / LEAN  # лестница рядом по-прежнему ближе
			if not q.is_empty() and q.d < bd:
				bd = q.d
				best = q
				best.v = v
	if rigs:
		var y := yard(c)
		if not y.is_empty() and y.d < bd:
			best = y
	return best


## Ванты ниже этих: с марса спускаются на них, а не шагают с высоты вниз. Пусто - эти самые нижние.
static func lower(c: Vector3, g: Dictionary) -> Dictionary:
	var best := {}
	var v: Vehicle = g.get("v")
	for p: Build.Piece in v.climbs if v else []:
		if p.data.get("form", "") != "net":
			continue
		var q := _try(p, v.global_transform * p.xf, c, DOWN)
		if not q.is_empty() and float(q.foot) < float(g.foot) - 1.0 and (best.is_empty() or float(q.d) < float(best.d)):
			best = q
			best.v = v
			best.p = p
	return best


## Рея рядом: за неё держатся руками, ноги на пертах под ней.
static func yard(c: Vector3, bd := REACH) -> Dictionary:
	var best := {}
	for r in Rig.hosts:
		if r.spars.is_empty():
			continue
		var host := r.get_parent() as Node3D
		for p in r.spars:
			if p.fix != "yard":
				continue
			var t := host.global_transform * Rig.now(p)
			var a := t * Vector3(-p.size.x * 0.48, 0, 0)
			var b := t * Vector3(p.size.x * 0.48, 0, 0)
			var at := Geometry3D.get_closest_point_to_segment(c, a, b)
			# Ноги на верте под реей, грудь у самой реи.
			var foot := at - Vector3(0, 0.30, 0)
			var d := foot.distance_to(c)
			if d < bd:
				bd = d
				best = {"at": foot, "n": t.basis.z.normalized() * (1.0 if (c - at).dot(t.basis.z) >= 0.0 else -1.0), "up": Vector3.ZERO, "along": (b - a).normalized(), "t": 0.5, "d": d}
				if host is Vehicle:
					best.v = host
	return best


## С вант на рею и обратно: вверх и вниз лезут, не цепляясь за реи по пути, а вбок - переходят на рею, если она рядом.
## was - за что держались в прошлый раз, stick - куда тянут.
static func next(c: Vector3, was: Dictionary, stick: Vector2, rigs: bool, wet := false) -> Dictionary:
	var side := absf(stick.x) > absf(stick.y) * 1.2 and absf(stick.x) > 0.3
	if was.get("net", false):
		if side:
			var y := yard(c, STEP)
			if not y.is_empty():
				return y
		return find(c, false, wet or was.get("out", false), true, true)
	if was.has("along"):
		if absf(stick.y) > 0.5 and not side:
			var q := find(c, false)
			if q.get("net", false):
				return q
		var y := yard(c, STEP)
		if not y.is_empty():
			if stick.y > 0.5 and not side:
				return _off_yard(c, y)
			return y
	return find(c, rigs, wet, was.is_empty())  # с лестницы шагают на настил, а не на ванты рядом


## Вниз с реи, а ванты не под рукой: перебирается по рее к ближним, а поравнявшись - переступает на них (p - на какие).
## На рею с вант дотягиваются дальше, чем с неё до вант, да ещё отходят по ней вбок: без этого с неё было не слезть.
static func _off_yard(c: Vector3, y: Dictionary) -> Dictionary:
	var v: Vehicle = y.get("v")
	var best := {}
	for p: Build.Piece in v.climbs if v else []:
		if p.data.get("form", "") != "net":
			continue
		var q := _try(p, v.global_transform * p.xf, c, 14.0)
		if not q.is_empty() and (best.is_empty() or float(q.d) < float(best.d)):
			best = q
			best.v = v
			best.p = p
	if best.is_empty():
		return y
	var off := (y.along as Vector3).dot((best.at as Vector3) - c)
	if float(best.d) < STEP or absf(off) < 0.2 and float(best.d) < DOWN:
		return best
	y.to = signf(off) if absf(off) > 0.1 else 0.0
	return y


static func _try(p: Build.Piece, xf: Transform3D, c: Vector3, reach := REACH) -> Dictionary:
	var a: Vector3
	var b: Vector3
	var n: Vector3
	var lean := 0.0
	if p.item == "ladder":
		a = xf * Vector3(0, -p.size.y * 0.5, 0)
		b = xf * Vector3(0, p.size.y * 0.5, 0)
		n = xf.basis.z.normalized()
		if absf(p.xf.basis.z.normalized().y) > 0.2:
			# Наклонная лестница: по ней ходят сверху, по ступеням. Снизу, из-под неё, за неё не цепляются - иначе застрянешь под ней.
			lean = signf(p.xf.basis.z.y)
	elif p.data.get("form", "") == "hang":
		a = xf * Vector3(0, -p.size.y * 0.5, 0)
		b = xf * Vector3(0, p.size.y * 0.5, 0)
		n = xf.basis.x.normalized()
	elif p.data.get("form", "") == "turret" and p.data.has("climb"):
		# Трап внутри башни: из нескольких ярусов берём ближний.
		var near := INF
		for l: Array in p.data.climb:
			var lo := xf * Turret._at(p.data, l[0], float(l[2]), l[1])
			var hi := xf * Turret._at(p.data, l[0], float(l[3]) + 0.45, l[1])
			var k := Geometry3D.get_closest_point_to_segment(c, lo, hi).distance_to(c)
			if k < near:
				near = k
				a = lo
				b = hi
		n = xf.basis.x.normalized()
	elif p.data.get("form", "") == "net" and float(p.data.get("done", 1.0)) >= 1.0:
		var q: Array = p.data.q
		var lo := (G.vec(q[0]) + G.vec(q[1])) * 0.5
		var hi := (G.vec(q[2]) + G.vec(q[3])) * 0.5
		var o := xf.affine_inverse() * c
		var t := clampf((o - lo).dot(hi - lo) / (hi - lo).length_squared(), 0.0, 1.0)
		var at := Geometry3D.get_closest_point_to_segment(o, G.vec(q[0]).lerp(G.vec(q[2]), t), G.vec(q[1]).lerp(G.vec(q[3]), t))
		var d := at.distance_to(o)
		if d > reach:
			return {}
		n = (xf.basis * (hi - lo).cross(G.vec(q[1]) - G.vec(q[0]))).normalized()
		# Держатся всегда изнутри, со стороны мачты: спустившись, стоишь на палубе, а не за бортом.
		# А кто поднимается из воды, висит снаружи, пока не минует планширь.
		if n.dot(xf.basis.z * float(p.data.side)) > 0.0:
			n = -n
		var out := t < OVER and (reach >= WET or (o.z - at.z) * float(p.data.side) > 0.0)
		return {"at": xf * at, "n": -n if out else n, "up": (xf.basis * (hi - lo)).normalized(), "t": t, "d": d, "net": true, "out": out, "foot": (p.xf * lo).y}
	else:
		return {}
	var at := Geometry3D.get_closest_point_to_segment(c, a, b)
	var d := at.distance_to(c)
	if d > REACH:
		return {}
	if lean != 0.0:
		n *= lean
	elif n.dot(c - at) < 0.0:
		n = -n
	return {"at": at, "n": n, "up": (b - a).normalized(), "t": (at - a).length() / maxf((b - a).length(), 0.01), "d": d}


const LOW := 1.25  # через такой борт перелезают из воды сами, выше - по трапу


## Насколько край борта у этого места выше того, на чём игрок держится: воды или земли под ногами.
static func rise(v: Vehicle, at: Vector3) -> float:
	var o := v.global_transform.affine_inverse() * at
	var y := INF
	var bd := 1e9
	for i in v._cols.size() / 5:
		var d := Vector2(v._cols[i * 5] - o.x, v._cols[i * 5 + 1] - o.z).length_squared()
		if d < bd:
			bd = d
			y = (v.global_transform * Vector3(v._cols[i * 5], v._cols[i * 5 + 3], v._cols[i * 5 + 1])).y
	if y == INF:
		y = (v.global_transform * Vector3(o.x, v.floor_at(Vector3(o.x, 9.0, o.z)), o.z)).y  # плот: борта нет, есть верх брёвен
	var p := G.player
	return y - (G.water.level(p.global_position) if p.in_water else p.global_position.y)


## Спущено ли с борта до воды то, по чему лезут.
static func let_down(v: Vehicle) -> bool:
	for p in v.climbs:
		if p.data.has("of"):
			continue  # прибита внутри судна: лестница из люка в трюм
		if p.item == "ladder" or p.data.get("form", "") == "hang":
			var b := v.global_transform * p.xf * Vector3(0, -p.size.y * 0.5, 0)
			if b.y < G.water.level(b) + 0.7 and outboard(v, p):
				return true
	return false


## Висит ли он за бортом весь, сверху донизу. Хоть частью внутри обводов - с воды по нему не поднимешься, сколько бы он ни свисал.
static func outboard(v: Vehicle, p: Build.Piece) -> bool:
	for i in 9:
		if v.inside(v.global_transform * p.xf * Vector3(0, p.size.y * (0.48 - 0.12 * i), 0)):
			return false
	return true


## Без дна трюма под открытым люком: на палубном судне оно ниже всего, и через борт попадали сразу туда. Такой пол виден из редких мест,
## а дно открытой лодки - почти отовсюду, его не трогают.
static func _off_hatch(spots: Array[Vector3]) -> Array[Vector3]:
	var on := {}  # полметра высоты -> сколько мест
	for o in spots:
		var k := roundi(o.y * 2.0)
		on[k] = int(on.get(k, 0)) + 1
	var main := 0
	for k: int in on:
		if int(on[k]) > int(on.get(main, 0)):
			main = k
	var few := func(o: Vector3) -> bool:
		var k := roundi(o.y * 2.0)
		return o.y < main * 0.5 - 0.9 and int(on[k]) + int(on.get(k - 1, 0)) + int(on.get(k + 1, 0)) < spots.size() * 0.15
	return spots.filter(func(o: Vector3) -> bool: return not few.call(o))


## Куда встать на борту: ближайшее к игроку свободное место на полу или палубе. INF - некуда.
static func berth(v: Vehicle) -> Vector3:
	var space := v.get_world_3d().direct_space_state
	var me := v.global_transform.affine_inverse() * G.player.global_position
	var spots: Array[Vector3] = []
	var top := -INF
	for i in v._cols.size() / 5:
		top = maxf(top, v._cols[i * 5 + 3])
	if top == -INF:
		top = 1.0
	var n := Vector2(ceilf(v._wide / 0.28), ceilf(v._len / 0.28)) * 0.5
	for i in range(-int(n.x), int(n.x) + 1):
		for j in range(-int(n.y), int(n.y) + 1):
			var o := Vector3(i * 0.28, top + 0.3, j * 0.28)
			var y := v._floor(o, -0.04)
			if y > -900.0 and absf(o.x) < maxf(0.15, v._wide * 0.5 - 0.35):
				spots.append(Vector3(o.x, y, o.z))
	spots = _off_hatch(spots)
	# Сперва низкие и ближние: на дно лодки, а не на банку и не на планширь.
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return G.flat(a - me).length() + a.y * 5.0 < G.flat(b - me).length() + b.y * 5.0)
	var sh := CapsuleShape3D.new()
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = G.SOLID | G.LAYER_BODY | G.LAYER_LOOSE
	q.exclude = [G.player.get_rid()]
	for r: float in [0.26, 0.17]:
		sh.radius = r
		sh.height = 1.5
		for o in spots:
			var at := v.global_transform * o
			q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.10 + sh.height * 0.5, 0))
			if space.intersect_shape(q, 1).is_empty():
				return at
	return Vector3.INF
