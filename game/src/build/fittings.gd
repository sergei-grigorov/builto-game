class_name Fittings
## Оснащение поверх корпуса: воронье гнездо, бушприт, носовая фигура и секции стапеля. Примерка и вид.

const FIGURES: Array[String] = ["figure_dragon", "figure_horse", "figure_eagle"]
const SLIP := Vector3(3.0, 0.42, 2.3)  # одна секция стапеля
## Стапели по судну: до какой длины киля, размер секции и сколько брёвен она стоит. Под шлюпом два полоза на жердях, под линейным -
## дорога из толстых брусьев с блоками под киль. Прежние секции - первые.
const SLIPS: Array = [{"l": 14.0, "size": SLIP, "logs": 3}, {"l": 30.0, "size": Vector3(3.6, 0.60, 3.8), "logs": 6}, {"l": 64.0, "size": Vector3(4.5, 0.80, 6.0), "logs": 12}]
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
	if s.keel.data.has("draw") and s.ribs.size() > 4 and Yard.beak(s) >= 0:
		# У большого корабля фигура сидит на конце водореза, ниже бушприта.
		k = 1.5 + clampf((s.len() - 36.0) / 30.0, -0.35, 0.7)
		var main := Yard.beak_low(s, Yard.beak(s))
		var at := Vector3(tip.x + Bowwork.jut(s.len()), Shaped.KEEL.x * 0.5 + main - 0.35, 0)
		return {"yard": true, "xf": s.xf * Transform3D(Basis.IDENTITY, at), "size": Vector3(0.9, 1.2, 0.4) * k, "data": {"form": "figure", "kind": id, "keel": s.rid, "k": snappedf(k, 0.01), "head": Bowwork.plan(s, at, main)}, "bad": "", "why": Lang.t("Гальюн с носовой фигурой")}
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


## Глубина у конца полозьев. Крупное судно спускают пустым: ни пушек, ни балласта, и сидит оно куда мельче, чем в море.
static func deep_for(l: float) -> float:
	return 0.45 + l * 0.085 if l <= 30.0 else 3.0 + (l - 30.0) * 0.033


## Глубина, где оно встанет уже гружёным.
static func full_for(l: float, draw := 0.0) -> float:
	return maxf(0.45 + l * 0.085, draw + 0.7 if draw > 0.0 else 0.0)


## Какой по счёту стапель нужен судну такой длины.
static func slip_for(l: float) -> int:
	for i in SLIPS.size():
		if l <= float(SLIPS[i].l) + 0.01:
			return i
	return SLIPS.size() - 1


## Какой это стапель по ширине секции.
static func slip_of(wide: float) -> int:
	for i in range(SLIPS.size() - 1, 0, -1):
		if wide > (SLIPS[i].size as Vector3).z - 0.3:
			return i
	return 0


## Секция стапеля ложится по склону; к готовой секции следующая встаёт торец в торец.
static func plan_slip(hit: Dictionary, t: Build.Piece, yaw: float, g := 0) -> Dictionary:
	var at: Vector3 = hit.position
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	var why := Lang.t("Секция стапеля. Клади следующую к торцу, вниз к воде")
	var best: Build.Piece = null
	var bd := 3.2 + g * 0.6
	for id in G.build.structure.near(at, 4.0 + g):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "slipway" and p.xf.origin.distance_to(at) < bd and slip_of(p.size.z) == g:
			bd = p.xf.origin.distance_to(at)
			best = p
	var size: Vector3 = SLIPS[g].size
	var x := Vector3.ZERO
	if best:
		x = best.xf.basis.x.normalized()
		var side := 1.0 if (at - best.xf.origin).dot(x) >= 0.0 else -1.0
		var edge := best.xf.origin + x * side * size.x * 0.5
		var flat := (x * side * Vector3(1, 0, 1)).normalized()
		var far := edge + flat * size.x
		far.y = bed(far, edge.y + 1.5) + size.y * 0.5 - 0.06
		# Дальний торец всегда на грунте, и на берегу, и под водой: секция ложится по дну, а не висит над ним.
		var now := (far.y - edge.y) / size.x
		if absf(now) > 0.62:
			return {"yard": true, "bad": Lang.t("Дальше дно обрывается: слишком круто") if now < 0.0 else Lang.t("Слишком круто для стапеля"), "xf": Transform3D(Basis.IDENTITY, edge), "size": Vector3.ONE * 0.05}
		var d := (flat + Vector3(0, now, 0)).normalized()
		at = edge + d * size.x * 0.5
		x = d
		why = Lang.t("Продолжает стапель, наклон %d°") % int(rad_to_deg(asin(absf(d.y))))
		var deep := G.water.level(far) - far.y if G.water.level(far) > -900.0 else 0.0
		if deep > 0.5:
			why += Lang.t(". Глубина %s м, всплывёт судно до %d м") % [G.fmt(deep), int(floats(deep))]
		for id in G.build.structure.near(at, 1.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.data.get("form", "") == "slipway" and p.xf.origin.distance_to(at) < size.x * 0.53:
				return {"yard": true, "bad": Lang.t("Здесь секция уже лежит"), "xf": best.xf, "size": Vector3.ONE * 0.05}
	else:
		# Первая секция: только у воды и сразу к ней лицом.
		# По приказу место и направление уже выбраны под всё судно: свой берег секция не ищет.
		var to: Dictionary = {"bad": "", "dir": hit.dir} if hit.has("dir") else Slip.site(at, float([9.0, 24.0, 50.0][g]))
		if to.bad != "":
			return {"yard": true, "bad": to.bad, "xf": Transform3D(Basis(Vector3.UP, yaw), at), "size": size, "target": null, "data": {"form": "slipway"}}
		if to.dir != Vector3.ZERO:
			dir = to.dir
		var a := at - dir * size.x * 0.5
		var b := at + dir * size.x * 0.5
		var ya := G.world.surface(a.x, a.z, at.y + 2.0)
		var yb := G.world.surface(b.x, b.z, at.y + 2.0)
		x = (dir * size.x + Vector3(0, yb - ya, 0)).normalized()
		at.y = (ya + yb) * 0.5 + size.y * 0.5 - 0.06
		if absf(yb - ya) > size.x * 0.6:
			return {"yard": true, "bad": Lang.t("Слишком круто для стапеля"), "xf": Transform3D(Basis.IDENTITY, at), "size": Vector3.ONE * 0.05}
	var z := x.cross(Vector3.UP).normalized()
	return {"yard": true, "xf": Transform3D(Basis(x, z.cross(x), z), at), "size": size, "target": null, "data": {"form": "slipway"}, "bad": "", "why": why}


# --- вид


static func slipway(s: Shaped.Soup, size: Vector3) -> void:
	var k := size.y / SLIP.y
	var xs: Array[float] = [-1.15, -0.4, 0.4, 1.15]
	if size.x > SLIP.x + 0.01:
		xs.clear()
		var n := roundi(size.x / 0.9)
		for i in n:
			xs.append(lerpf(-0.5, 0.5, (i + 0.4) / (n - 0.2)) * size.x)
	for x in xs:
		_round(s, Vector3(x, -0.08 * k, -size.z * 0.5), Vector3(x, -0.08 * k, size.z * 0.5), 0.12 * k, Shaped.BARK, 19.0)
	for z: float in [-0.27 * size.z, 0.27 * size.z]:
		Props.bar(s, Vector3(-size.x * 0.5, 0.10 * k, z), Vector3(size.x * 0.5, 0.10 * k, z), 0.12 * k, 0.11 * k, Shaped.SAPWOOD, 12.0)
		for x: float in [xs[0], xs[-1]]:
			Props.bar(s, Vector3(x, 0.10 * k, z - 0.15 * k), Vector3(x, 0.10 * k, z + 0.15 * k), 0.03 * k, 0.125 * k, Shaped.ROPE)
		if k > 1.6 and not s.far:
			# Бортик полоза: крупное судно не должно с него сойти.
			var out := z + signf(z) * 0.17 * k
			Props.bar(s, Vector3(-size.x * 0.5, 0.16 * k, out), Vector3(size.x * 0.5, 0.16 * k, out), 0.045 * k, 0.13 * k, Shaped.BOARD, 12.0)
	if k > 1.2:
		# Блоки под киль.
		for i in range(0, xs.size(), 2):
			for q in 2:
				Props.bar(s, Vector3(xs[i], (0.09 + q * 0.13) * k, -0.42 * k), Vector3(xs[i], (0.09 + q * 0.13) * k, 0.42 * k), 0.15 * k, 0.062 * k, Shaped.SAPWOOD.lerp(Shaped.BARK, 0.25 * q), 19.0)


## Поперечина стапеля: круглое бревно, у спилов окатанный край и светлый торец.
static func _round(s: Shaped.Soup, a: Vector3, b: Vector3, r: float, col: Color, kind: float) -> void:
	var x := (b - a).normalized()
	var u := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := u.cross(x)
	Shaped.tube(s, PackedVector3Array([a + x * 0.02, b - x * 0.02]), [u * r, u * r], [w * r, w * r], col, kind, 12, 1.0, 0.16)
	if not s.far:
		Shaped.tube(s, PackedVector3Array([a, b]), [u * r * 0.84, u * r * 0.84], [w * r * 0.84, w * r * 0.84], Shaped.SAPWOOD, 0.0, 12, 1.0, 0.10)


static func nest(s: Shaped.Soup, data: Dictionary) -> void:
	var r := float(data.get("r", 0.15)) + 0.03
	# Настил: доски поперёк судна, по бокам от мачты оставлены лазы.
	for e: float in [-1.0, 1.0]:
		for i in 4:
			var x := e * (0.40 + i * 0.18)
			var half := sqrt(maxf(0.01, NEST * NEST - x * x)) + 0.04
			Props.bar(s, Vector3(x, -0.46, -half), Vector3(x, -0.46, half), 0.084, 0.025, Shaped.BOARD * (0.92 + 0.05 * i), 19.0)
		if s.far:
			continue
		Props.bar(s, Vector3(-NEST, -0.52, e * (r + 0.05)), Vector3(NEST, -0.52, e * (r + 0.05)), 0.04, 0.04, Shaped.DARK, 12.0)
	# Стенка - пухлая чаша, сверху толстый поручень.
	var ring := 10 if s.far else 18
	var row := func(y: float, w: float) -> PackedVector3Array:
		var p := PackedVector3Array()
		for i in ring + 1:
			p.append(Vector3(cos(TAU * i / ring) * w, y, sin(TAU * i / ring) * w))
		return p
	var form := [[-0.60, NEST * 0.86, 0.35], [-0.50, NEST * 0.99, 0.55], [-0.05, NEST * 1.06, 0.72], [0.42, NEST * 1.03, 0.60]]
	for e: float in [1.0, -1.0]:
		for i in form.size() - 1:
			var a: PackedVector3Array = row.call(form[i][0], form[i][1] - (0.0 if e > 0.0 else 0.07))
			var b: PackedVector3Array = row.call(form[i + 1][0], form[i + 1][1] - (0.0 if e > 0.0 else 0.07))
			for j in ring:
				var o0 := (a[j] * Vector3(1, 0, 1)).normalized() * e
				var o1 := (a[j + 1] * Vector3(1, 0, 1)).normalized() * e
				s.band([a[j], a[j + 1], b[j + 1], b[j]], [o0, o1, o1, o0], [form[i][2], form[i][2], form[i + 1][2], form[i + 1][2]], Shaped.OAK, 18.0, a[j])
	for q: Array in [[0.46, 0.075, 0.060, NEST * 1.0], [-0.52, 0.05, 0.075, NEST * 0.96]]:
		var c: PackedVector3Array = row.call(q[0], q[3])
		var sd := []
		var up := []
		for i in c.size():
			sd.append((c[i] * Vector3(1, 0, 1)).normalized() * float(q[1]))
			up.append(Vector3(0, float(q[2]), 0))
		Shaped.tube(s, c, sd, up, Shaped.RAIL, 12.0, 6, 0.9, 0.0)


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


## Резная фигура, вылепленная из пластилина: круглая шея дугой, голова, у каждой свои приметы.
static func figure(s: Shaped.Soup, kind: String, k: float) -> void:
	var g := Shaped.GOLD
	var red := Shaped.RED
	# Колбаска по точкам: r - радиусы, flat - насколько приплюснута с боков.
	var neck := func(pts: Array, r: Array, col: Color, flat := 1.0, tint := 16.0, n := 10) -> void:
		var path := PackedVector3Array()
		var a := []
		var b := []
		for i in pts.size():
			path.append((pts[i] as Vector3) * k)
		for i in pts.size():
			var x := (path[mini(i + 1, pts.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var u := x.cross(Vector3.BACK).normalized() if absf(x.z) < 0.9 else Vector3.UP
			a.append(u * float(r[i]) * k)
			b.append(x.cross(u) * float(r[i]) * k * flat)
		Shaped.tube(s, path, a, b, col, tint, n, 1.0, 0.8)
	var egg := func(at: Vector3, x: Vector3, y: Vector3, z: Vector3, col: Color, tint := 16.0, n := 10) -> void:
		Shaped.ball(s, at * k, x * k, y * k, z * k, col, tint, n)
	match kind:
		"figure_dragon":
			neck.call([Vector3(-0.14, -0.36, 0), Vector3(0.06, -0.05, 0), Vector3(0.18, 0.28, 0), Vector3(0.10, 0.62, 0), Vector3(0.12, 0.90, 0)], [0.15, 0.20, 0.19, 0.15, 0.13], g)
			egg.call(Vector3(0.20, 1.00, 0), Vector3(0.24, 0.02, 0), Vector3(0, 0.17, 0), Vector3(0, 0, 0.16), g, 16.0, 12)
			neck.call([Vector3(0.24, 1.00, 0), Vector3(0.44, 0.96, 0), Vector3(0.60, 0.95, 0)], [0.13, 0.105, 0.09], g)
			neck.call([Vector3(0.24, 0.88, 0), Vector3(0.42, 0.80, 0), Vector3(0.53, 0.77, 0)], [0.07, 0.06, 0.05], g)
			neck.call([Vector3(0.40, 0.875, 0), Vector3(0.56, 0.86, 0)], [0.045, 0.03], red, 1.3, 0.0, 8)
			for e: float in [-1.0, 1.0]:
				neck.call([Vector3(0.12, 1.10, 0.08 * e), Vector3(-0.02, 1.24, 0.13 * e), Vector3(-0.16, 1.27, 0.15 * e)], [0.050, 0.040, 0.018], Shaped.CREAM, 1.0, 0.0, 8)
				egg.call(Vector3(0.30, 1.09, 0.125 * e), Vector3(0.050, 0, 0), Vector3(0, 0.058, 0), Vector3(0, 0, 0.030), Shaped.CREAM, 0.0, 8)
				egg.call(Vector3(0.325, 1.09, 0.150 * e), Vector3(0.026, 0, 0), Vector3(0, 0.034, 0), Vector3(0, 0, 0.018), Color("33231c"), 16.0, 8)
				egg.call(Vector3(0.60, 0.99, 0.045 * e), Vector3(0.022, 0, 0), Vector3(0, 0.022, 0), Vector3(0, 0, 0.022), Color("8a5a2a"), 0.0, 6)
			for i in 6:
				var t := i / 5.0
				var p := Vector3(-0.12, -0.06, 0).lerp(Vector3(0.0, 1.02, 0), t) + Vector3(0.10 * sin(t * PI), 0, 0)
				neck.call([p, p + Vector3(-0.10, 0.07, 0), p + Vector3(-0.17, 0.15, 0)], [0.075, 0.055, 0.015], Shaped.TEAL, 0.6, 0.0, 8)
		"figure_horse":
			neck.call([Vector3(-0.22, -0.38, 0), Vector3(0.06, -0.08, 0), Vector3(0.14, 0.30, 0), Vector3(0.18, 0.62, 0)], [0.17, 0.24, 0.20, 0.165], g, 0.9)
			egg.call(Vector3(0.24, 0.72, 0), Vector3(0.20, -0.10, 0), Vector3(0.07, 0.15, 0), Vector3(0, 0, 0.155), g, 16.0, 12)
			neck.call([Vector3(0.30, 0.70, 0), Vector3(0.46, 0.54, 0), Vector3(0.55, 0.42, 0)], [0.130, 0.105, 0.100], g)
			for e: float in [-1.0, 1.0]:
				egg.call(Vector3(0.36, 0.80, 0.130 * e), Vector3(0.038, 0, 0), Vector3(0, 0.046, 0), Vector3(0, 0, 0.026), Color("33231c"), 16.0, 8)
				egg.call(Vector3(0.60, 0.42, 0.055 * e), Vector3(0.02, 0, 0), Vector3(0, 0.02, 0), Vector3(0, 0, 0.022), Color("8a5a2a"), 0.0, 6)
				neck.call([Vector3(0.20, 0.86, 0.075 * e), Vector3(0.18, 0.98, 0.105 * e), Vector3(0.21, 1.06, 0.11 * e)], [0.050, 0.043, 0.012], g, 1.0, 16.0, 8)
			for i in 7:
				var t := i / 6.0
				var p := Vector3(-0.10, 0.02, 0).lerp(Vector3(0.20, 0.92, 0), t) + Vector3(-0.04 * sin(t * PI), 0, 0)
				neck.call([p + Vector3(0.10, 0.03, 0), p + Vector3(-0.06, 0.05, 0), p + Vector3(-0.17, -0.07, 0)], [0.066, 0.080, 0.022], red, 0.9, 0.0, 8)
		_:
			neck.call([Vector3(-0.14, -0.34, 0), Vector3(0.08, 0.02, 0), Vector3(0.16, 0.34, 0), Vector3(0.20, 0.62, 0)], [0.17, 0.23, 0.18, 0.135], g)
			egg.call(Vector3(0.24, 0.72, 0), Vector3(0.17, 0, 0), Vector3(0, 0.15, 0), Vector3(0, 0, 0.14), Shaped.CREAM, 0.0, 12)
			neck.call([Vector3(0.34, 0.72, 0), Vector3(0.48, 0.68, 0), Vector3(0.54, 0.58, 0)], [0.070, 0.055, 0.016], g)
			for e: float in [-1.0, 1.0]:
				for i in 4:
					neck.call([Vector3(0.04 - i * 0.02, 0.26 - i * 0.11, 0.17 * e), Vector3(-0.24 + i * 0.02, 0.34 - i * 0.15, 0.25 * e), Vector3(-0.54 + i * 0.05, 0.42 - i * 0.20, 0.28 * e)], [0.075, 0.070, 0.025], Shaped.TEAL if i % 2 else g, 0.6, 0.0, 8)
				egg.call(Vector3(0.32, 0.77, 0.115 * e), Vector3(0.030, 0, 0), Vector3(0, 0.036, 0), Vector3(0, 0, 0.022), Color("33231c"), 16.0, 8)
