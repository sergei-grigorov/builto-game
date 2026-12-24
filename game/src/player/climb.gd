class_name Climb
## По чему можно лезть: лестница, верёвка с узлами и трап за бортом, ванты с выбленками, рея. Возвращает ближайшее:
## at - точка опоры, n - наружу от неё, up - куда лезут, t - доля пути наверх, v - судно, если лезем по нему.

const REACH := 0.72


static func find(c: Vector3, rigs := true) -> Dictionary:
	var best := {}
	var bd := REACH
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
			var q := _try(p, v.global_transform * p.xf, c)
			if not q.is_empty() and q.d < bd:
				bd = q.d
				best = q
				best.v = v
	if rigs:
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


static func _try(p: Build.Piece, xf: Transform3D, c: Vector3) -> Dictionary:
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
		if d > REACH:
			return {}
		n = (xf.basis * (hi - lo).cross(G.vec(q[1]) - G.vec(q[0]))).normalized()
		if n.dot(c - xf * at) < 0.0:
			n = -n
		return {"at": xf * at, "n": n, "up": (xf.basis * (hi - lo)).normalized(), "t": t, "d": d, "net": true}
	else:
		return {}
	var at := Geometry3D.get_closest_point_to_segment(c, a, b)
	var d := at.distance_to(c)
	if d > REACH:
		return {}
	if n.dot(c - at) < 0.0:
		n = -n
	return {"at": at, "n": n, "up": (b - a).normalized(), "t": (at - a).length() / maxf((b - a).length(), 0.01), "d": d}
