class_name Props
## Простые вещи, у которых сетка собирается из брусьев прямо в игре: палета, тюк, блок, гак, сетка люка.

const IRON := Color(0.36, 0.37, 0.41)

static var _all: Dictionary = {}


static func has(id: String) -> bool:
	return id in Fittings.FIGURES or id in ["brush", "brand", "slipway", "nest", "pallet", "bale", "oars", "hammock", "crate", "pulley", "hook", "hatchnet", "galley_stone", "galley_clay", "galley_iron"] or Machine.is_kind(id) and id != "anchor"


static func size(id: String) -> Vector3:
	if id in Fittings.FIGURES:
		return Vector3(0.8, 1.3, 0.5)
	if Machine.is_kind(id):
		return {"mech_lift": Vector3(2.9, 5.6, 2.9), "mech_gate": Vector3(3.9, 6.3, 0.6), "mech_bridge": Vector3(3.3, 3.8, 1.8), "mech_rope": Vector3(3.0, 5.2, 1.8), "mech_winch": Vector3(1.3, 1.3, 0.8), "davit": Vector3(3.0, 1.0, 0.5), "anchor_stone": Vector3(2.0, 1.8, 1.8), "anchor_wood": Vector3(2.0, 2.2, 2.0)}[id] * 0.25
	return {"brand": Vector3(0.05, 0.62, 0.05), "brush": Vector3(0.09, 0.62, 0.09), "slipway": Fittings.SLIP, "nest": Vector3(2.1, 1.0, 2.1), "galley_stone": Galley.SIZE, "galley_clay": Galley.SIZE, "galley_iron": Galley.SIZE, "pallet": Vector3(1.5, 0.20, 1.1), "bale": Vector3(0.9, 0.62, 0.62), "crate": Vector3(0.82, 0.62, 0.62), "hammock": Vector3(0.7, 0.7, 2.6), "oars": Vector3(0.34, 0.08, 2.3), "pulley": Vector3(0.16, 0.30, 0.20), "hook": Vector3(0.16, 0.34, 0.06), "hatchnet": Vector3(1.4, 0.16, 1.2)}[id]


## Кисть с краской: щетина нужного цвета.
static func brush(c: String) -> ArrayMesh:
	var key := "brush" + c
	if not _all.has(key):
		var s := Shaped.Soup.new()
		var col := Color(c) if c != "" else Color(0.86, 0.78, 0.60)
		bar(s, Vector3(0, -0.24, 0), Vector3(0, 0.10, 0), 0.011, 0.011, Shaped.SAPWOOD, 18.0)
		bar(s, Vector3(0, 0.09, 0), Vector3(0, 0.13, 0), 0.020, 0.015, IRON)
		Shaped._beam(s, PackedVector3Array([Vector3(0, 0.13, 0), Vector3(0, 0.18, 0), Vector3(0, 0.25, 0)]), [Vector3(0.020, 0, 0), Vector3(0.026, 0, 0), Vector3(0.008, 0, 0)], [Vector3(0, 0, 0.015), Vector3(0, 0, 0.019), Vector3(0, 0, 0.006)], col, 0.0)
		_all[key] = Shaped.to_mesh(s)
	return _all[key]


static func mesh(id: String) -> ArrayMesh:
	if id == "brush":
		return brush("")
	if not _all.has(id):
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
				bar(s, Vector3(0, -0.31, 0), Vector3(0.01, 0.12, 0), 0.020, 0.020, Shaped.BARK, 18.0)
				bar(s, Vector3(0.01, 0.11, 0), Vector3(0, 0.30, 0), 0.022, 0.022, Color(0.17, 0.14, 0.14), 0.0)
			"galley_stone", "galley_clay", "galley_iron":
				Galley.soup(s, {"kind": id, "meals": {}})
			"mech_lift", "mech_gate", "mech_bridge", "mech_rope", "mech_winch", "davit", "anchor_stone", "anchor_wood":
				Machine.small(s, id)
			"bale":
				_bale(s)
			"oars":
				for e: float in [-1.0, 1.0]:
					bar(s, Vector3(0.09 * e, 0, -1.15), Vector3(0.07 * e, 0, 0.5), 0.026, 0.026, Shaped.SAPWOOD, 12.0)
					bar(s, Vector3(0.07 * e, 0, 0.5), Vector3(0.09 * e, 0, 1.15), 0.075, 0.018, Shaped.SAPWOOD * 1.05, 12.0)
			"hammock":
				Berth.soup(s, [0.0, 0.42, 1.25])
			"crate":
				_crate(s)
			"pulley":
				_pulley(s)
			"hook":
				_hook(s)
			"hatchnet":
				_hatchnet(s)
		_all[id] = Shaped.to_mesh(s)
	return _all[id]


## Брус между двумя точками: полширины вбок и полвысоты вверх.
static func bar(s: Shaped.Soup, a: Vector3, b: Vector3, w: float, h: float, col: Color, kind := 0.0) -> void:
	col.a = 1.0
	var x := (b - a).normalized()
	var side := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(x)
	Shaped._beam(s, PackedVector3Array([a, b]), [side * w, side * w], [up * h, up * h], col, kind)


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
	for i in p.size():
		var t := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		var n := t.cross(Vector3.RIGHT if absf(t.x) < 0.8 else Vector3.BACK).normalized()
		var k := r * lerpf(1.0, thin, maxf(0.0, float(i) / (p.size() - 1) * 2.0 - 1.0))
		a.append(n * k)
		b.append(t.cross(n) * k)
	Shaped.tube(s, p, a, b, col, kind, 7, 1.0, 0.6)


## Блок: две щёчки, между ними колесо. Подвешен за верх.
static func _pulley(s: Shaped.Soup) -> void:
	# Блок - гладкое деревянное яйцо с тёмной канавкой и верёвочной петлёй.
	Shaped.ball(s, Vector3(0, -0.02, 0), Vector3(0, 0.135, 0), Vector3(0.105, 0, 0), Vector3(0, 0, 0.070), Shaped.HONEY, 0.0, 8)
	Shaped.tube(s, PackedVector3Array([Vector3(0, -0.10, 0), Vector3(0, 0.08, 0)]), [Vector3(0.112, 0, 0), Vector3(0.108, 0, 0)], [Vector3(0, 0, 0.018), Vector3(0, 0, 0.018)], Color("6a4630"), 0.0, 6, 0.8, 0.0)
	Shaped.tube(s, PackedVector3Array([Vector3(-0.03, 0.09, 0), Vector3(-0.045, 0.16, 0), Vector3(0, 0.20, 0), Vector3(0.045, 0.16, 0), Vector3(0.03, 0.09, 0)]), [Vector3(0, 0, 0.018), Vector3(0, 0, 0.018), Vector3(0, 0, 0.018), Vector3(0, 0, 0.018), Vector3(0, 0, 0.018)], [Vector3(0.018, 0, 0), Vector3(0.018, 0.012, 0), Vector3(0, 0.018, 0), Vector3(-0.018, 0.012, 0), Vector3(-0.018, 0, 0)], Shaped.ROPE, 0.0, 5, 1.0, -1.0)


static func _hook(s: Shaped.Soup) -> void:
	# Гак - одна толстая гнутая колбаска: сверху ушко, к острию тоньше.
	var ring := PackedVector3Array()
	for i in 9:
		var a := -PI * 0.5 + TAU * i / 8.0
		ring.append(Vector3(cos(a) * 0.038, 0.128 + sin(a) * 0.038, 0))
	cord(s, ring, 0.017, IRON * 1.1, 16.0)
	var p := PackedVector3Array([Vector3(0, 0.088, 0), Vector3(0, 0.03, 0)])
	for i in 9:
		var a := PI * 0.5 - i * 0.50
		p.append(Vector3(cos(a) * 0.068, -0.075 + sin(a) * 0.075, 0))
	cord(s, p, 0.025, IRON * 1.12, 16.0, 0.55)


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
