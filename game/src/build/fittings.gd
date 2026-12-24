class_name Fittings
## Оснащение поверх корпуса: воронье гнездо, бушприт, носовая фигура и секции стапеля. Примерка и вид.

const FIGURES: Array[String] = ["figure_dragon", "figure_horse", "figure_eagle"]
const SLIP := Vector3(3.0, 0.42, 2.3)  # одна секция стапеля
const NEST := 1.04  # радиус площадки


## Гнездо на мачте: площадка с перилами, снизу к ней выходят по вантам.
static func plan_nest(hit: Dictionary, t: Build.Piece) -> Dictionary:
	if t == null or absf(t.xf.basis.x.normalized().y) < 0.9 or t.size.x < 4.0 or maxf(t.size.y, t.size.z) > 0.6:
		return {"yard": true, "bad": Lang.t("Воронье гнездо вешают на высокую мачту"), "xf": t.xf if t else Transform3D.IDENTITY, "size": Vector3.ONE * 0.05}
	var low := t.xf.origin.y - t.size.x * 0.5
	var top := t.xf.origin.y + t.size.x * 0.5
	var y := clampf((hit.position as Vector3).y + 0.6, low + 3.0, top - 0.6)
	var s := Yard.ship_of(t)
	var b := Basis.IDENTITY
	var why := Lang.t("Площадка вокруг мачты: далеко видно")
	if s:
		b = s.xf.basis.orthonormalized()
		for p in s.other:
			if p.data.form == "net" and int(p.data.get("mast", 0)) == int(t.data.get("rid", -1)):
				var h := s.xf * Vector3(float(p.data.x), 0, 0)
				var up := s.xf.affine_inverse() * (p.xf if s.host == null else s.host.global_transform * p.xf).origin
				y = (s.xf * Vector3(h.x, up.y + p.size.y * 0.5, 0)).y - 0.55
				why = Lang.t("Над вантами: к площадке ведут выбленки")
				break
	return {"yard": true, "xf": Transform3D(b, Vector3(t.xf.origin.x, y, t.xf.origin.z)), "size": Vector3(NEST * 2.0, 1.0, NEST * 2.0), "data": {"form": "nest", "keel": s.rid if s else 0, "r": maxf(t.size.y, t.size.z) * 0.5}, "bad": "", "why": why}


## Бушприт: брус от баковой палубы вперёд над штевнем.
static func plan_sprit(s: Yard.Ship, size: Vector3) -> Dictionary:
	var tip := Shaped.stem(s.keel.data, s.len())[-1]
	for p in s.masts:
		if p.data.get("step", "") == "bow":
			return {"yard": true, "bad": Lang.t("Бушприт уже стоит"), "xf": s.xf, "size": Vector3.ONE * 0.05}
	var len := size.x
	if len > s.len() * 0.55:
		return {"yard": true, "bad": Lang.t("Длинноват: бушприт короче половины киля"), "xf": s.xf, "size": Vector3.ONE * 0.05}
	var x := Vector3(cos(0.36), sin(0.36), 0)
	var c := tip + Vector3(0, size.y * 0.5 + 0.03, 0) + x * len * 0.2
	return {"yard": true, "xf": s.xf * Transform3D(Basis(x, Vector3(-x.y, x.x, 0), Vector3.BACK), c), "size": size, "target": Yard._copy(s, s.keel) if s.host else s.keel, "data": {"keel": s.rid, "x": snappedf(c.x, 0.01), "step": "bow"}, "bad": "", "why": Lang.t("Бушприт. От него к мачте тянут штаг, на штаг идёт кливер, под него - ещё одна рея")}


static func plan_figure(s: Yard.Ship, id: String) -> Dictionary:
	for p in s.other:
		if p.data.form == "figure":
			return {"yard": true, "bad": Lang.t("Носовая фигура уже есть"), "xf": s.xf, "size": Vector3.ONE * 0.05}
	var path := Shaped.stem(s.keel.data, s.len())
	var tip := path[-1]
	var k := clampf(s.len() / 14.0, 0.6, 1.5)
	return {"yard": true, "xf": s.xf * Transform3D(Basis.IDENTITY, tip + Vector3(0.10 * k, 0.05, 0)), "size": Vector3(0.9, 1.2, 0.4) * k, "data": {"form": "figure", "kind": id, "keel": s.rid, "k": snappedf(k, 0.01)}, "bad": "", "why": Lang.t("Носовая фигура на форштевень")}


## Дно или земля под точкой: берём нижнюю из соседних, чтобы бугорок не приподнимал полозья.
static func bed(p: Vector3, from: float) -> float:
	var y := G.world.surface(p.x, p.z, from)
	for o: Vector3 in [Vector3(0.6, 0, 0), Vector3(-0.6, 0, 0), Vector3(0, 0, 0.6), Vector3(0, 0, -0.6)]:
		y = minf(y, G.world.surface(p.x + o.x, p.z + o.z, from) + 0.12)
	return y


## Судно какой длины всплывёт на такой глубине.
static func floats(deep: float) -> float:
	return maxf(4.0, (deep - 0.45) / 0.085)


static func deep_for(l: float) -> float:
	return 0.45 + l * 0.085


## Секция стапеля ложится по склону; к готовой секции следующая встаёт торец в торец.
static func plan_slip(hit: Dictionary, t: Build.Piece, yaw: float) -> Dictionary:
	var at: Vector3 = hit.position
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	var why := Lang.t("Секция стапеля. Клади следующую к торцу, вниз к воде")
	var best: Build.Piece = null
	var bd := 3.2
	for id in G.build.structure.near(at, 4.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "slipway" and p.xf.origin.distance_to(at) < bd:
			bd = p.xf.origin.distance_to(at)
			best = p
	var size := SLIP
	var x := Vector3.ZERO
	if best:
		x = best.xf.basis.x.normalized()
		var side := 1.0 if (at - best.xf.origin).dot(x) >= 0.0 else -1.0
		var edge := best.xf.origin + x * side * SLIP.x * 0.5
		var flat := (x * side * Vector3(1, 0, 1)).normalized()
		var far := edge + flat * SLIP.x
		far.y = bed(far, edge.y + 1.5) + SLIP.y * 0.5 - 0.06
		# Дальний торец всегда на грунте, и на берегу, и под водой: секция ложится по дну, а не висит над ним.
		var now := (far.y - edge.y) / SLIP.x
		if absf(now) > 0.62:
			return {"yard": true, "bad": Lang.t("Дальше дно обрывается: слишком круто") if now < 0.0 else Lang.t("Слишком круто для стапеля"), "xf": Transform3D(Basis.IDENTITY, edge), "size": Vector3.ONE * 0.05}
		var d := (flat + Vector3(0, now, 0)).normalized()
		at = edge + d * SLIP.x * 0.5
		x = d
		why = Lang.t("Продолжает стапель, наклон %d°") % int(rad_to_deg(asin(absf(d.y))))
		var deep := G.water.level(far) - far.y if G.water.level(far) > -900.0 else 0.0
		if deep > 0.5:
			why += Lang.t(". Глубина %s м, всплывёт судно до %d м") % [G.fmt(deep), int(floats(deep))]
		for id in G.build.structure.near(at, 1.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.data.get("form", "") == "slipway" and p.xf.origin.distance_to(at) < 1.6:
				return {"yard": true, "bad": Lang.t("Здесь секция уже лежит"), "xf": best.xf, "size": Vector3.ONE * 0.05}
	else:
		var a := at - dir * SLIP.x * 0.5
		var b := at + dir * SLIP.x * 0.5
		var ya := G.world.surface(a.x, a.z, at.y + 2.0)
		var yb := G.world.surface(b.x, b.z, at.y + 2.0)
		x = (dir * SLIP.x + Vector3(0, yb - ya, 0)).normalized()
		at.y = (ya + yb) * 0.5 + SLIP.y * 0.5 - 0.06
		if absf(yb - ya) > SLIP.x * 0.6:
			return {"yard": true, "bad": Lang.t("Слишком круто для стапеля"), "xf": Transform3D(Basis.IDENTITY, at), "size": Vector3.ONE * 0.05}
	var z := x.cross(Vector3.UP).normalized()
	return {"yard": true, "xf": Transform3D(Basis(x, z.cross(x), z), at), "size": size, "target": null, "data": {"form": "slipway"}, "bad": "", "why": why}


# --- вид


static func slipway(s: Shaped.Soup, size: Vector3) -> void:
	for x: float in [-1.15, -0.4, 0.4, 1.15]:
		_round(s, Vector3(x, -0.08, -size.z * 0.5), Vector3(x, -0.08, size.z * 0.5), 0.12, Shaped.BARK, 19.0)
	for z: float in [-0.62, 0.62]:
		Props.bar(s, Vector3(-size.x * 0.5, 0.10, z), Vector3(size.x * 0.5, 0.10, z), 0.12, 0.11, Shaped.SAPWOOD, 12.0)
		for x: float in [-1.15, 1.15]:
			Props.bar(s, Vector3(x, 0.10, z - 0.15), Vector3(x, 0.10, z + 0.15), 0.03, 0.125, Shaped.ROPE)


## Бревно шестигранником.
static func _round(s: Shaped.Soup, a: Vector3, b: Vector3, r: float, col: Color, kind: float) -> void:
	var x := (b - a).normalized()
	var u := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := u.cross(x)
	var mid := (a + b) * 0.5
	for i in 7:
		var p := (u * cos(TAU * i / 7.0) + w * sin(TAU * i / 7.0)) * r
		var q := (u * cos(TAU * (i + 1) / 7.0) + w * sin(TAU * (i + 1) / 7.0)) * r
		s.quad(a + p, b + p, b + q, a + q, p + q, col, kind, mid)
		s.tri(a, a + p, a + q, -x, Shaped.SAPWOOD, 0.0, mid)
		s.tri(b, b + p, b + q, x, Shaped.SAPWOOD, 0.0, mid)


static func nest(s: Shaped.Soup, data: Dictionary) -> void:
	var r := float(data.get("r", 0.15)) + 0.03
	# Настил: доски поперёк судна, по бокам от мачты оставлены лазы.
	for e: float in [-1.0, 1.0]:
		for i in 4:
			var x := e * (0.40 + i * 0.18)
			var half := sqrt(maxf(0.01, NEST * NEST - x * x)) + 0.04
			Props.bar(s, Vector3(x, -0.46, -half), Vector3(x, -0.46, half), 0.084, 0.025, Shaped.BOARD * (0.92 + 0.05 * i), 19.0)
		Props.bar(s, Vector3(-NEST, -0.52, e * (r + 0.05)), Vector3(NEST, -0.52, e * (r + 0.05)), 0.04, 0.04, Shaped.DARK, 12.0)
	var n := 10
	for i in n:
		var a := TAU * (i + 0.5) / n
		var b := TAU * (i + 1.5) / n
		var p := Vector3(cos(a), 0, sin(a)) * NEST
		var q := Vector3(cos(b), 0, sin(b)) * NEST
		Props.bar(s, p + Vector3(0, -0.52, 0), p + Vector3(0, 0.46, 0), 0.03, 0.03, Shaped.SAPWOOD, 18.0)
		Props.bar(s, p + Vector3(0, 0.46, 0), q + Vector3(0, 0.46, 0), 0.035, 0.03, Shaped.BOARD, 12.0)
		Props.bar(s, p + Vector3(0, 0.05, 0), q + Vector3(0, 0.05, 0), 0.018, 0.018, Shaped.ROPE)


static func nest_shapes() -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	for e: float in [-1.0, 1.0]:
		out.append(_box(Vector3(e * 0.68, -0.46, 0), Vector3(0.72, 0.06, 1.8)))
		out.append(_box(Vector3(e * NEST, 0.0, 0), Vector3(0.06, 0.98, 1.1)))
		out.append(_box(Vector3(0, 0.0, e * NEST), Vector3(1.1, 0.98, 0.06)))
		for f: float in [-1.0, 1.0]:
			var c := Basis(Vector3.UP, PI * 0.25 * e * f)
			var s := _box(Vector3.ZERO, Vector3(0.62, 0.98, 0.06))
			for i in s.points.size():
				s.points[i] = c * s.points[i] + Vector3(e * 0.80, 0, f * 0.80)
			out.append(s)
	return out


static func _box(c: Vector3, size: Vector3) -> ConvexPolygonShape3D:
	var s := ConvexPolygonShape3D.new()
	var p := PackedVector3Array()
	for i in 8:
		p.append(c + Vector3(size.x * (0.5 if i & 1 else -0.5), size.y * (0.5 if i & 2 else -0.5), size.z * (0.5 if i & 4 else -0.5)))
	s.points = p
	return s


## Резная фигура: шея дугой, голова, у каждой свои приметы.
static func figure(s: Shaped.Soup, kind: String, k: float) -> void:
	var c := Shaped.SAPWOOD.darkened(0.12)
	var d := Shaped.DARK
	var seg := func(a: Vector3, b: Vector3, w: float, h: float, col: Color) -> void: Props.bar(s, a * k, b * k, w * k, h * k, col, 0.0)
	match kind:
		"figure_dragon":
			var p := [Vector3(-0.12, -0.35, 0), Vector3(0.10, 0.05, 0), Vector3(0.16, 0.42, 0), Vector3(0.06, 0.76, 0), Vector3(0.20, 0.98, 0)]
			for i in 4:
				seg.call(p[i], p[i + 1], 0.13 - i * 0.012, 0.15 - i * 0.015, c)
				seg.call((p[i] + p[i + 1]) * 0.5 + Vector3(-0.15, 0.04, 0), (p[i] + p[i + 1]) * 0.5 + Vector3(-0.26, 0.14, 0), 0.025, 0.05, d)
			seg.call(Vector3(0.12, 0.98, 0), Vector3(0.52, 0.94, 0), 0.11, 0.09, c)
			seg.call(Vector3(0.20, 0.84, 0), Vector3(0.48, 0.76, 0), 0.085, 0.035, c)
			for e: float in [-1.0, 1.0]:
				seg.call(Vector3(0.12, 1.05, 0.07 * e), Vector3(-0.14, 1.26, 0.12 * e), 0.03, 0.03, d)
				seg.call(Vector3(0.28, 1.05, 0.085 * e), Vector3(0.34, 1.05, 0.085 * e), 0.03, 0.03, Color(0.95, 0.80, 0.25))
				seg.call(Vector3(0.46, 0.86, 0.05 * e), Vector3(0.46, 0.79, 0.05 * e), 0.014, 0.014, Color(0.96, 0.94, 0.86))
		"figure_horse":
			var p := [Vector3(-0.14, -0.35, 0), Vector3(0.08, 0.10, 0), Vector3(0.12, 0.52, 0), Vector3(0.16, 0.80, 0)]
			for i in 3:
				seg.call(p[i], p[i + 1], 0.12 - i * 0.01, 0.19 - i * 0.035, c)
			seg.call(Vector3(0.08, 0.84, 0), Vector3(0.34, 0.70, 0), 0.095, 0.11, c)
			seg.call(Vector3(0.32, 0.71, 0), Vector3(0.52, 0.58, 0), 0.075, 0.075, c)
			for i in 6:
				var y := 0.0 + i * 0.16
				seg.call(Vector3(-0.10 + i * 0.03, y, 0), Vector3(-0.22 + i * 0.03, y + 0.10, 0), 0.03, 0.07, d)
			for e: float in [-1.0, 1.0]:
				seg.call(Vector3(0.08, 0.92, 0.06 * e), Vector3(0.05, 1.06, 0.075 * e), 0.025, 0.03, c)
				seg.call(Vector3(0.24, 0.80, 0.09 * e), Vector3(0.28, 0.79, 0.09 * e), 0.02, 0.022, Color(0.12, 0.10, 0.10))
		_:
			seg.call(Vector3(-0.10, -0.30, 0), Vector3(0.12, 0.30, 0), 0.15, 0.19, c)
			seg.call(Vector3(0.10, 0.28, 0), Vector3(0.20, 0.62, 0), 0.12, 0.14, c)
			seg.call(Vector3(0.12, 0.70, 0), Vector3(0.34, 0.70, 0), 0.10, 0.11, Color(0.94, 0.92, 0.86))
			seg.call(Vector3(0.33, 0.70, 0), Vector3(0.48, 0.63, 0), 0.045, 0.045, Color(0.95, 0.74, 0.24))
			for e: float in [-1.0, 1.0]:
				for i in 4:
					seg.call(Vector3(0.02 - i * 0.02, 0.30 - i * 0.10, 0.14 * e), Vector3(-0.52 + i * 0.05, 0.42 - i * 0.20, 0.27 * e), 0.02, 0.055, d if i % 2 else c)
				seg.call(Vector3(0.24, 0.75, 0.10 * e), Vector3(0.28, 0.75, 0.10 * e), 0.018, 0.02, Color(0.12, 0.10, 0.10))
