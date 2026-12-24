class_name Climb
## По чему можно лезть: лестница, верёвка с узлами и трап за бортом, ванты с выбленками, рея. Возвращает ближайшее:
## at - точка опоры, n - наружу от неё, up - куда лезут, t - доля пути наверх, v - судно, если лезем по нему.

const REACH := 0.72
const STEP := 1.1  # до реи с вант дотягиваются дальше: сами тянутся к ней
const WET := 1.9  # из воды хватаются за вант-путенсы под русленем и подтягиваются
const OVER := 0.2  # до этой доли пути поднимаются по наружной стороне вант, выше перелезают внутрь, к мачте


static func find(c: Vector3, rigs := true, wet := false) -> Dictionary:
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
			var q := _try(p, v.global_transform * p.xf, c, WET if wet and p.data.get("form", "") == "net" else REACH)
			if not q.is_empty() and q.d < bd:
				bd = q.d
				best = q
				best.v = v
	if rigs:
		var y := yard(c)
		if not y.is_empty() and y.d < bd:
			best = y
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
		return find(c, false, wet or was.get("out", false))
	if was.has("along"):
		if absf(stick.y) > 0.5 and not side:
			var q := find(c, false)
			if q.get("net", false):
				return q
		var y := yard(c, STEP)
		if not y.is_empty():
			return y
	return find(c, rigs, wet)


static func _try(p: Build.Piece, xf: Transform3D, c: Vector3, reach := REACH) -> Dictionary:
	var a: Vector3
	var b: Vector3
	var n: Vector3
	if p.item == "ladder":
		a = xf * Vector3(0, -p.size.y * 0.5, 0)
		b = xf * Vector3(0, p.size.y * 0.5, 0)
		n = xf.basis.z.normalized()
	elif p.data.get("form", "") == "hang":
		a = xf * Vector3(0, -p.size.y * 0.5, 0)
		b = xf * Vector3(0, p.size.y * 0.5, 0)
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
		var out := t < OVER and (reach > REACH or (o.z - at.z) * float(p.data.side) > 0.0)
		return {"at": xf * at, "n": -n if out else n, "up": (xf.basis * (hi - lo)).normalized(), "t": t, "d": d, "net": true, "out": out}
	else:
		return {}
	var at := Geometry3D.get_closest_point_to_segment(c, a, b)
	var d := at.distance_to(c)
	if d > REACH:
		return {}
	if n.dot(c - at) < 0.0:
		n = -n
	return {"at": at, "n": n, "up": (b - a).normalized(), "t": (at - a).length() / maxf((b - a).length(), 0.01), "d": d}
