class_name Props
## Простые вещи, у которых сетка собирается из брусьев прямо в игре: палета, тюк, блок, гак, сетка люка.

const IRON := Color(0.36, 0.37, 0.41)

static var _all: Dictionary = {}


static func has(id: String) -> bool:
	return id in Fittings.FIGURES or id in ["brush", "brand", "slipway", "nest", "pallet", "bale", "oars", "hammock", "crate", "pulley", "hook", "hatchnet", "galley_stone", "galley_clay", "galley_iron", "chart", "bottle"] or Machine.is_kind(id) and id != "anchor"


static func size(id: String) -> Vector3:
	if id in Fittings.FIGURES:
		return Vector3(0.8, 1.3, 0.5)
	if Machine.is_kind(id):
		return {"mech_lift": Vector3(2.9, 5.6, 2.9), "mech_gate": Vector3(3.9, 6.3, 0.6), "mech_bridge": Vector3(3.3, 3.8, 1.8), "mech_rope": Vector3(3.0, 5.2, 1.8), "mech_winch": Vector3(1.3, 1.3, 0.8), "davit": Vector3(3.0, 1.0, 0.5), "anchor_stone": Vector3(2.0, 1.8, 1.8), "anchor_wood": Vector3(2.0, 2.2, 2.0)}[id] * 0.25
	return {"brand": Vector3(0.05, 0.62, 0.05), "brush": Vector3(0.09, 0.62, 0.09), "slipway": Fittings.SLIP, "nest": Vector3(2.1, 1.0, 2.1), "galley_stone": Galley.SIZE, "galley_clay": Galley.SIZE, "galley_iron": Galley.SIZE, "pallet": Vector3(1.5, 0.20, 1.1), "bale": Vector3(0.9, 0.62, 0.62), "crate": Vector3(0.82, 0.62, 0.62), "hammock": Vector3(0.7, 0.7, 2.6), "oars": Vector3(0.34, 0.08, 2.3), "pulley": Vector3(0.16, 0.30, 0.20), "hook": Vector3(0.16, 0.34, 0.06), "hatchnet": Vector3(1.4, 0.16, 1.2), "chart": Vector3(0.52, 0.07, 0.36), "bottle": Vector3(0.17, 0.40, 0.17)}[id]


## Кисть с краской: щетина нужного цвета.
static func brush(c: String) -> ArrayMesh:
	var key := "brush" + c
	var had: Variant = G.peek(_all, key)
	if had == null:
		var s := Shaped.Soup.new()
		var col := Color(c) if c != "" else Color(0.86, 0.78, 0.60)
		# Черенок-сосиска, обойма и пухлый хвостик ворса.
		_stub(s, [[-0.25, 0.014, 0.014], [-0.18, 0.017, 0.016], [-0.02, 0.012, 0.012], [0.09, 0.015, 0.014]], Shaped.SAPWOOD, 25.0)
		_stub(s, [[0.080, 0.022, 0.018], [0.088, 0.026, 0.021], [0.126, 0.026, 0.021], [0.134, 0.022, 0.018]], IRON * 1.1, 16.0)
		_stub(s, [[0.120, 0.022, 0.018], [0.155, 0.031, 0.026], [0.195, 0.032, 0.026], [0.232, 0.021, 0.017], [0.262, 0.008, 0.006]], col, 0.0)
		had = G.keep(_all, key, Shaped.to_mesh(s))
	return had


## Стоячая колбаска: [высота, полуширина, полутолщина] снизу вверх.
static func _stub(s: Shaped.Soup, rows: Array, col: Color, kind: float) -> void:
	col.a = 1.0
	var p := PackedVector3Array()
	var x := []
	var z := []
	for q: Array in rows:
		p.append(Vector3(0, q[0], 0))
		x.append(Vector3(q[1], 0, 0))
		z.append(Vector3(0, 0, q[2]))
	Shaped.tube(s, p, x, z, col, kind, 12, 1.0, 0.5)


static func mesh(id: String) -> ArrayMesh:
	if id == "brush":
		return brush("")
	var had: Variant = G.peek(_all, id)
	if had == null:
		var s := Shaped.Soup.new()
		match id:
			"pallet":
				_pallet(s)
			"slipway":
				Fittings.slipway(s, Fittings.SLIP)
			"nest":
				Fittings.nest(s, {})
			"figure_dragon", "figure_horse", "figure_eagle":
				Fittings.figure(s, id, 0.8)
			"brand":
				_stub(s, [[-0.31, 0.024, 0.024], [-0.16, 0.020, 0.022], [0.0, 0.023, 0.021], [0.13, 0.022, 0.022]], Shaped.BARK, 12.0)
				_stub(s, [[0.10, 0.024, 0.024], [0.20, 0.026, 0.025], [0.30, 0.017, 0.017]], Color(0.17, 0.14, 0.14), 0.0)
			"galley_stone", "galley_clay", "galley_iron":
				Galley.soup(s, {"kind": id, "meals": {}})
			"mech_lift", "mech_gate", "mech_bridge", "mech_rope", "mech_winch", "davit", "anchor_stone", "anchor_wood":
				Machine.small(s, id)
			"bale":
				_bale(s)
			"oars":
				for e: float in [-1.0, 1.0]:
					bar(s, Vector3(0.09 * e, 0, -1.15), Vector3(0.07 * e, 0, 0.5), 0.026, 0.026, Shaped.SAPWOOD, 12.0)
					var c := Shaped.SAPWOOD * 1.05
					c.a = 1.0
					var at := PackedVector3Array()
					var wide := []
					var thick := []
					for q: Vector2 in [Vector2(0.42, 0.024), Vector2(0.54, 0.055), Vector2(0.72, 0.078), Vector2(0.96, 0.080), Vector2(1.09, 0.062), Vector2(1.15, 0.030)]:
						at.append(Vector3(lerpf(0.07, 0.09, (q.x - 0.5) / 0.65) * e, 0, q.x))
						wide.append(Vector3(q.y, 0, 0))
						thick.append(Vector3(0, 0.022 if q.x < 0.6 else 0.018, 0))
					Shaped.tube(s, at, wide, thick, c, 12.0, 10, 0.9, 0.5)
			"hammock":
				Berth.soup(s, [0.0, 0.42, 1.25])
			"crate":
				_crate(s)
			"pulley":
				_pulley(s)
			"block":
				# Тот же блок для снастей: их на судне сотня, и вблизи хватает полутора сотен граней.
				s.mid = true
				Shaped.tube(s, PackedVector3Array([Vector3(0, -0.15, 0), Vector3(0, -0.09, 0), Vector3(0, 0.04, 0), Vector3(0, 0.11, 0)]), [Vector3(0.045, 0, 0), Vector3(0.100, 0, 0), Vector3(0.095, 0, 0), Vector3(0.040, 0, 0)], [Vector3(0, 0, 0.035), Vector3(0, 0, 0.070), Vector3(0, 0, 0.066), Vector3(0, 0, 0.032)], Shaped.HONEY, 0.0, 6, 1.0, 0.0)
				Shaped.tube(s, PackedVector3Array([Vector3(0, -0.11, 0), Vector3(0, 0.07, 0)]), [Vector3(0.108, 0, 0), Vector3(0.104, 0, 0)], [Vector3(0, 0, 0.018), Vector3(0, 0, 0.018)], Color("6a4630"), 0.0, 4, 0.8, 0.0)
				Shaped.tube(s, PackedVector3Array([Vector3(-0.03, 0.09, 0), Vector3(-0.045, 0.16, 0), Vector3(0, 0.20, 0), Vector3(0.045, 0.16, 0), Vector3(0.03, 0.09, 0)]), [Vector3(0, 0, 0.018), Vector3(0, 0, 0.018), Vector3(0, 0, 0.018), Vector3(0, 0, 0.018), Vector3(0, 0, 0.018)], [Vector3(0.018, 0, 0), Vector3(0.018, 0.012, 0), Vector3(0, 0.018, 0), Vector3(-0.018, 0.012, 0), Vector3(-0.018, 0, 0)], Shaped.ROPE, 0.0, 4, 1.0, -1.0)
			"hook":
				_hook(s)
			"hatchnet":
				_hatchnet(s)
			"chart":
				_sheet(s)
			"bottle":
				_bottle(s)
		had = G.keep(_all, id, Shaped.stepped(s))
	return had


## Брус между двумя точками: полширины вбок и полвысоты вверх.
static func bar(s: Shaped.Soup, a: Vector3, b: Vector3, w: float, h: float, col: Color, kind := 0.0) -> void:
	col.a = 1.0
	var x := (b - a).normalized()
	var side := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(x)
	Shaped._beam(s, PackedVector3Array([a, b]), [side * w, side * w], [up * h, up * h], col, kind)


## Плита со скруглёнными углами и заваленной кромкой: e - половины размеров, y - толщина.
static func plate(s: Shaped.Soup, c: Vector3, e: Vector3, col: Color, kind := 0.0) -> void:
	col.a = 1.0
	var r := minf(e.y * 0.7, 0.03)
	var path := PackedVector3Array()
	var a := []
	var b := []
	for q: Vector2 in [Vector2(-e.y, r), Vector2(-e.y + r * 0.8, 0.0), Vector2(e.y - r * 0.8, 0.0), Vector2(e.y, r)]:
		path.append(c + Vector3(0, q.x, 0))
		a.append(Vector3(e.x - q.y, 0, 0))
		b.append(Vector3(0, 0, e.z - q.y))
	Shaped.tube(s, path, a, b, col, kind, 16, 0.26, 0.0)


## Обод вокруг оси: два полукруга, чтобы издали он оставался круглым.
static func hoop(s: Shaped.Soup, c: Vector3, axis: Vector3, r: float, th: float, col: Color, kind := 0.0, n := 20) -> void:
	col.a = 1.0
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := u.cross(axis).normalized()
	for h in 2:
		var path := PackedVector3Array()
		var a := []
		var b := []
		for i in n / 2 + 1:
			var d := (h + i * 2.0 / n) * PI
			var o := u * cos(d) + v * sin(d)
			path.append(c + o * r)
			a.append(o * th)
			b.append(axis.normalized() * th)
		Shaped.tube(s, path, a, b, col, kind, 7, 1.0, -1.0)


## Карта клада: старый лист, края завернулись валиками, на нём берег, тропка и красный крест.
static func _sheet(s: Shaped.Soup) -> void:
	var paper := Color("e2c48c")
	bar(s, Vector3(-0.21, -0.015, 0), Vector3(0.21, -0.015, 0), 0.165, 0.008, paper)
	for e: float in [-1.0, 1.0]:
		cord(s, PackedVector3Array([Vector3(0.225 * e, 0.005, -0.175), Vector3(0.230 * e, 0.005, 0.0), Vector3(0.225 * e, 0.005, 0.175)]), 0.028, paper.darkened(0.08))
	Shaped.ball(s, Vector3(0.0, -0.006, 0.01), Vector3(0.145, 0, 0), Vector3(0, 0.006, 0), Vector3(0, 0, 0.100), Color("a8964e"), 0.0, 12)
	for k in 3:
		Shaped.ball(s, Vector3(-0.100 + k * 0.045, 0.002, 0.050 - k * 0.014), Vector3(0.014, 0, 0), Vector3(0, 0.005, 0), Vector3(0, 0, 0.007), Color("5a3a20"), 0.0, 6)
	for e: float in [-1.0, 1.0]:
		cord(s, PackedVector3Array([Vector3(0.035, 0.005, -0.040 * e), Vector3(0.070, 0.006, 0.0), Vector3(0.105, 0.005, 0.040 * e)]), 0.011, Color("c0301f"))


## Бутылка с запиской: бледно-зелёное стекло, внутри свёрнутый лист, горлышко под пробкой и сургучом.
static func _bottle(s: Shaped.Soup) -> void:
	var glass := Color("6fa58a")
	Shaped.lathe(s, Vector3(0, -0.20, 0), Vector3.UP, [[0.050, 0.0], [0.078, 0.012], [0.084, 0.05], [0.084, 0.075]], glass, 16.0, 14)
	Shaped.lathe(s, Vector3(0, -0.20, 0), Vector3.UP, [[0.084, 0.070], [0.085, 0.09], [0.085, 0.19], [0.084, 0.21]], Color("d9d2a0"), 16.0, 14)  # сквозь стекло светится бумага
	Shaped.lathe(s, Vector3(0, -0.20, 0), Vector3.UP, [[0.084, 0.205], [0.080, 0.235], [0.050, 0.270], [0.032, 0.295], [0.030, 0.335], [0.038, 0.342], [0.038, 0.358], [0.030, 0.364]], glass.lightened(0.06), 16.0, 14)
	Shaped.lathe(s, Vector3(0, -0.20, 0), Vector3.UP, [[0.027, 0.355], [0.030, 0.375], [0.027, 0.398]], Color("b98a58"), 0.0, 10)
	hoop(s, Vector3(0, 0.085, 0), Vector3.UP, 0.040, 0.010, Color("a8392c"), 0.0, 12)
	for k in 2:
		hoop(s, Vector3(0, -0.085 + k * 0.045, 0), Vector3.UP, 0.083, 0.006, Color("a8392c"), 0.0, 14)  # тесьма на свитке


## Ящик: рамы из брусков, между ними доски со щелями.
static func _crate(s: Shaped.Soup) -> void:
	var h := Vector3(0.41, 0.31, 0.31)
	bar(s, Vector3(-h.x + 0.05, 0, 0), Vector3(h.x - 0.05, 0, 0), h.z - 0.035, h.y - 0.035, Shaped.DARK, 12.0)
	for x: float in [-h.x + 0.04, h.x - 0.04]:
		for z: float in [-h.z + 0.03, h.z - 0.03]:
			bar(s, Vector3(x, -h.y, z), Vector3(x, h.y, z), 0.04, 0.03, Shaped.SAPWOOD, 12.0)
		for y: float in [-h.y + 0.04, h.y - 0.04]:
			bar(s, Vector3(x, y, -h.z), Vector3(x, y, h.z), 0.03, 0.04, Shaped.SAPWOOD * 0.95, 12.0)
	for i in 4:
		var y := -h.y + 0.085 + i * 0.15
		for x: float in [-h.x + 0.030, h.x - 0.030]:
			bar(s, Vector3(x, y, -h.z + 0.05), Vector3(x, y, h.z - 0.05), 0.012, 0.062, Shaped.SAPWOOD * (0.90 + 0.05 * ((i + 1) % 3)), 12.0)
		for z: float in [-h.z + 0.012, h.z - 0.012]:
			bar(s, Vector3(-h.x + 0.05, y, z), Vector3(h.x - 0.05, y, z), 0.012, 0.062, Shaped.SAPWOOD * (0.88 + 0.06 * (i % 3)), 12.0)
		var z := -h.z + 0.085 + i * 0.15
		bar(s, Vector3(-h.x + 0.03, h.y - 0.012, z), Vector3(h.x - 0.03, h.y - 0.012, z), 0.062, 0.012, Shaped.SAPWOOD * (0.92 + 0.05 * (i % 3)), 12.0)


static func _pallet(s: Shaped.Soup) -> void:
	for z: float in [-0.46, 0.0, 0.46]:
		bar(s, Vector3(-0.75, -0.03, z), Vector3(0.75, -0.03, z), 0.06, 0.065, Shaped.DARK * 1.15, 12.0)
	for i in 6:
		var c := Shaped.BOARD * (0.90 + 0.035 * ((i * 3) % 5))
		c.a = 1.0
		var x := -0.63 + i * 0.252
		bar(s, Vector3(x, 0.065, -0.55), Vector3(x, 0.065, 0.55), 0.112, 0.03, c, 19.0)


static func _bale(s: Shaped.Soup) -> void:
	var c := Color(0.82, 0.71, 0.51)
	# Тугой тюк: под верёвками ткань втянута, между ними пухнет.
	var p := PackedVector3Array()
	var y := []
	var z := []
	for q: Array in [[-0.44, 0.60], [-0.40, 0.84], [-0.31, 0.97], [-0.21, 0.90], [-0.10, 1.01], [0.0, 1.04], [0.10, 1.01], [0.21, 0.90], [0.31, 0.97], [0.40, 0.84], [0.44, 0.60]]:
		p.append(Vector3(q[0], 0, 0))
		y.append(Vector3(0, 0.30 * q[1], 0))
		z.append(Vector3(0, 0, 0.30 * q[1]))
	Shaped.tube(s, p, z, y, c, 22.0, 12, 0.62, 0.5)
	for x: float in [-0.21, 0.21]:
		var r := PackedVector3Array()
		for i in 13:
			var a := TAU * i / 12.0 + PI * 0.25
			var k := 0.292 / pow(pow(absf(cos(a)), 3.4) + pow(absf(sin(a)), 3.4), 1.0 / 3.4)
			r.append(Vector3(x, sin(a) * k, cos(a) * k))
		cord(s, r, 0.024, Shaped.ROPE)
	cord(s, PackedVector3Array([Vector3(-0.44, 0.20, 0), Vector3(-0.38, 0.27, 0), Vector3(-0.21, 0.295, 0), Vector3(0, 0.325, 0), Vector3(0.21, 0.295, 0), Vector3(0.38, 0.27, 0), Vector3(0.44, 0.20, 0)]), 0.024, Shaped.ROPE)
	Shaped.ball(s, Vector3(0.21, 0.315, 0), Vector3(0.05, 0, 0), Vector3(0, 0.036, 0), Vector3(0, 0, 0.045), Shaped.ROPE, 0.0, 8)


## Круглая верёвка (или гнутый прут) по точкам.
static func cord(s: Shaped.Soup, p: PackedVector3Array, r: float, col: Color, kind := 0.0, thin := 1.0) -> void:
	var a := []
	var b := []
	var n := Vector3.ZERO  # поперечник переносится с точки на точку, иначе на изгибе пруток перекручивает
	for i in p.size():
		var t := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		if n == Vector3.ZERO:
			n = t.cross(Vector3.RIGHT if absf(t.x) < 0.8 else Vector3.BACK)
		n = (n - t * n.dot(t)).normalized()
		var k := r * lerpf(1.0, thin, maxf(0.0, float(i) / (p.size() - 1) * 2.0 - 1.0))
		a.append(n * k)
		b.append(t.cross(n) * k)
	Shaped.tube(s, p, a, b, col, kind, 9 if r > 0.012 else 7, 1.0, 0.6)


## Блок: две щёчки, между ними колесо. Подвешен за верх.
static func _pulley(s: Shaped.Soup) -> void:
	# Две пухлые щёчки, между ними тёмное колесо на железной оси, сверху верёвочная петля.
	for e: float in [-1.0, 1.0]:
		var c: Color = Shaped.HONEY * (1.0 if e > 0.0 else 0.93)
		_egg(s, Vector3(0, -0.02, e * 0.040), Vector3(0.100, 0.135, 0.032), c)
		_egg(s, Vector3(0, -0.02, e * 0.070), Vector3(0.026, 0.026, 0.012), IRON * 1.3, 16.0)
	_wheel(s, Vector3(0, -0.02, 0), 0.082, 0.026, Color("6a4630"))
	cord(s, PackedVector3Array([Vector3(-0.030, 0.085, 0), Vector3(-0.046, 0.120, 0), Vector3(-0.040, 0.158, 0), Vector3(-0.016, 0.180, 0), Vector3(0.016, 0.180, 0), Vector3(0.040, 0.158, 0), Vector3(0.046, 0.120, 0), Vector3(0.030, 0.085, 0)]), 0.016, Shaped.ROPE)


## Гладкое яйцо по полуосям: рёбер на краю не видно и вблизи.
static func _egg(s: Shaped.Soup, at: Vector3, r: Vector3, col: Color, kind := 0.0) -> void:
	col.a = 1.0
	var p := PackedVector3Array()
	var x := []
	var z := []
	for i in 11:
		var a := lerpf(0.10, PI - 0.10, i / 10.0)
		p.append(at + Vector3(0, -cos(a) * r.y, 0))
		x.append(Vector3(sin(a) * r.x, 0, 0))
		z.append(Vector3(0, 0, sin(a) * r.z))
	Shaped.tube(s, p, x, z, col, kind, 14, 1.0, 0.1)


## Колесо плашмя к z.
static func _wheel(s: Shaped.Soup, at: Vector3, r: float, h: float, col: Color) -> void:
	var p := PackedVector3Array()
	var x := []
	var y := []
	for q: Array in [[-1.0, 0.90], [-0.6, 1.0], [0.6, 1.0], [1.0, 0.90]]:
		p.append(at + Vector3(0, 0, h * float(q[0])))
		x.append(Vector3(r * float(q[1]), 0, 0))
		y.append(Vector3(0, r * float(q[1]), 0))
	Shaped.tube(s, p, x, y, col, 0.0, 18, 1.0, 0.0)


static func _hook(s: Shaped.Soup) -> void:
	# Гак - одна толстая гнутая колбаска: сверху ушко, к острию тоньше.
	var ring := PackedVector3Array()
	for i in 13:
		var a := -PI * 0.5 + TAU * i / 12.0
		ring.append(Vector3(cos(a) * 0.038, 0.128 + sin(a) * 0.038, 0))
	cord(s, ring, 0.017, IRON * 1.1, 16.0)
	cord(s, PackedVector3Array([Vector3(0, 0.092, 0), Vector3(0, 0.055, 0), Vector3(0.006, 0.020, 0), Vector3(0.028, -0.010, 0), Vector3(0.054, -0.040, 0), Vector3(0.066, -0.078, 0), Vector3(0.055, -0.116, 0), Vector3(0.024, -0.142, 0), Vector3(-0.016, -0.144, 0), Vector3(-0.048, -0.122, 0), Vector3(-0.064, -0.088, 0), Vector3(-0.066, -0.052, 0)]), 0.025, IRON * 1.12, 16.0, 0.45)


## Свёрнутая сетка люка: моток каната на раме.
static func _hatchnet(s: Shaped.Soup) -> void:
	lattice(s, 1.4, 1.2, 0.06)


## Сетка люка: деревянная рама, внутри переплёт из каната.
static func lattice(s: Shaped.Soup, l: float, w: float, h: float) -> void:
	for e: float in [-1.0, 1.0]:
		bar(s, Vector3(-l * 0.5, 0, e * (w * 0.5 - 0.05)), Vector3(l * 0.5, 0, e * (w * 0.5 - 0.05)), 0.055, h, Shaped.DARK * 1.1, 12.0)
		bar(s, Vector3(e * (l * 0.5 - 0.05), 0, -w * 0.5 + 0.1), Vector3(e * (l * 0.5 - 0.05), 0, w * 0.5 - 0.1), 0.055, h, Shaped.DARK * 1.1, 19.0)
	var n := maxi(2, roundi(l / 0.26))
	for i in range(1, n):
		var x := -l * 0.5 + l * i / n
		bar(s, Vector3(x, 0.01, -w * 0.5 + 0.06), Vector3(x, 0.01, w * 0.5 - 0.06), 0.024, 0.024, Shaped.ROPE)
	var m := maxi(2, roundi(w / 0.26))
	for i in range(1, m):
		var z := -w * 0.5 + w * i / m
		bar(s, Vector3(-l * 0.5 + 0.06, 0.03, z), Vector3(l * 0.5 - 0.06, 0.03, z), 0.024, 0.024, Shaped.ROPE * 0.95)


## Карта на столе капитана: лист с зелёными островами, рядом глобус на ножке и книги. Начало координат - столешница.
static func chart(s: Shaped.Soup) -> void:
	var paper := Color("f0dfb4")
	bar(s, Vector3(-0.34, 0.008, 0), Vector3(0.26, 0.008, 0), 0.25, 0.006, paper)
	for x: float in [-0.35, 0.27]:
		cord(s, PackedVector3Array([Vector3(x, 0.020, -0.25), Vector3(x, 0.020, 0.0), Vector3(x, 0.020, 0.25)]), 0.020, paper * 0.96)
	for q: Array in [[-0.20, -0.08, 0.075, 0.055], [-0.12, 0.09, 0.055, 0.04], [0.06, 0.02, 0.10, 0.07], [0.14, -0.13, 0.045, 0.035], [0.17, 0.14, 0.035, 0.05]]:
		Shaped.ball(s, Vector3(q[0], 0.015, q[1]), Vector3(q[2], 0, 0), Vector3(0, 0.009, 0), Vector3(0, 0, q[3]), Color("8fae5a"), 0.0, 8)
	Shaped.ball(s, Vector3(0.0, 0.017, -0.16), Vector3(0.016, 0, 0), Vector3(0, 0.008, 0), Vector3(0, 0, 0.016), Color("c94f3a"), 0.0, 6)
	# Глобус.
	var c := Vector3(0.45, 0.225, 0.10)
	Shaped.lathe(s, Vector3(0.45, 0, 0.10), Vector3.UP, [[0.085, 0.0], [0.085, 0.018], [0.03, 0.035], [0.02, 0.08], [0.03, 0.10]], Shaped.OAK, 0.0, 10)
	Shaped.ball(s, c, Vector3(0.125, 0, 0), Vector3(0, 0.125, 0), Vector3(0, 0, 0.125), Color("4f9fa8"), 0.0, 14)
	for q: Vector3 in [Vector3(0.7, 0.5, 0.5), Vector3(-0.6, 0.3, 0.75), Vector3(-0.5, 0.45, -0.75), Vector3(0.6, -0.35, -0.7), Vector3(0.1, -0.5, 0.85), Vector3(-0.9, -0.3, 0.1)]:
		var u := q.normalized()
		var x := u.cross(Vector3.UP).normalized()
		Shaped.ball(s, c + u * 0.117, u * 0.014, x * 0.055, x.cross(u) * 0.042, Color("8fae5a"), 0.0, 7)
	var ring := PackedVector3Array()
	for i in 13:
		var a := -PI * 0.5 + PI * i / 12.0
		ring.append(c + Vector3(cos(a) * 0.145, sin(a) * 0.145, 0))
	cord(s, ring, 0.011, Shaped.GOLD, 16.0)
	# Стопка книг.
	for q: Array in [[0.0, 0.026, "c94f3a", 0.1], [0.052, 0.022, "35566e", -0.15], [0.096, 0.018, "4f8f8a", 0.25]]:
		var y: float = float(q[0]) + float(q[1])
		var d := Vector3(cos(q[3]), 0, sin(q[3])) * 0.105
		bar(s, Vector3(0.44, y, -0.20) - d, Vector3(0.44, y, -0.20) + d, 0.075, q[1], Color(q[2]))
