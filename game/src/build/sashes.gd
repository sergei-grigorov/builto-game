class_name Sashes
## Столярка исторических домов: переплёты (мелкие стёкла в свинце, частая деревянная решётка, крест), верх проёма (клинчатая перемычка,
## резной наличник, сандрик), ставни с филёнками, филёнчатые и остеклённые двери. Рисуется в проёме, см. Fitted._mold.
## data: lat - переплёт, cap - верх, leaf - цвет ставен или полотна, style - вид двери, rim - цвет рамы, out - с какой стороны улица.


const GLASS := Color("638b98")  # стекло снаружи издали: темнее голубых и белёных стен, как и настоящее днём, см. glass.gdshader


static func of(d: Dictionary) -> bool:
	return d.has("lat") or d.has("cap") or d.has("leaf") or d.has("style")


const LEAD := Color("5d6166")


## Рама проёма со всем, что на ней: наличник, подоконник, переплёт, ставни.
static func casing(st: SurfaceTool, lo: Vector2, hi: Vector2, door: bool, c: Color, data: Dictionary) -> void:
	var w := hi.x - lo.x
	var h := hi.y - lo.y
	var m := (lo + hi) * 0.5
	var d := float(data.get("thick", 0.42))
	var side := float(data.get("out", 0))
	var cap := str(data.get("cap", ""))
	var b := 0.09 if cap == "arch" else 0.12
	var z := side * 0.02
	var put := func(at: Vector3, size: Vector3, col: Color, kind := 0.0, turn := 0.0, bev := 0.03) -> void:
		Fitted.puff(st, Transform3D(Basis(Vector3.BACK, turn), at), size, col, kind, bev)
	put.call(Vector3(m.x, hi.y + b * 0.30, z), Vector3(w + b * 2.0, b * 1.1, d), c, 12.0)
	# У двустворчатой двери косяка посередине нет, а верх один на обе створки.
	var inner := 0.0 if not data.has("pair") else -1.0 if data.get("left", false) else 1.0
	for s: float in [-1.0, 1.0]:
		if s == inner:
			continue
		put.call(Vector3(m.x + s * (w * 0.5 + b * 0.25), m.y, z), Vector3(b, h + 0.02, d - 0.04), Color(c.r, c.g, c.b, 0.93), 18.0)
	var face := side * (d * 0.5 + 0.02)
	if side != 0.0 and inner >= 0.0:
		_cap(put, cap, Vector3(m.x + inner * w * 0.5, hi.y + b * 0.8, face), w * (1.0 + inner) + b * 2.0, side, c)
	if door:
		return
	put.call(Vector3(m.x, lo.y - b * 0.30, z + side * 0.04), Vector3(w + b * 2.6, b, d + 0.08), c, 12.0)
	if cap == "carved":
		# Нижняя доска наличника с фестонами.
		put.call(Vector3(m.x, lo.y - 0.17, face), Vector3(w + 0.10, 0.12, 0.05), c)
		for i in 3:
			put.call(Vector3(m.x + (i - 1) * w * 0.34, lo.y - 0.25, face), Vector3(0.10, 0.10, 0.045), c, 0.0, PI * 0.25)
	_lattice(st, lo, hi, str(data.get("lat", "")), c)
	if side == 0.0 or not data.has("leaf") or data.get("bare", false):
		return
	var shut := Color(str(data.leaf))
	for s: float in [-1.0, 1.0]:
		var t := Transform3D(Basis(Vector3.UP, -s * side * 0.10), Vector3(m.x + s * (w * 0.5 + b + w * 0.25), m.y, side * (d * 0.5 + 0.03)))
		Fitted.puff(st, t, Vector3(w * 0.48, h + 0.08, 0.05), shut, 18.0, 0.022)
		for y: float in [-0.25, 0.25]:
			Fitted.puff(st, t * Transform3D(Basis.IDENTITY, Vector3(0, y * h, side * 0.028)), Vector3(w * 0.32, h * 0.36, 0.03), shut.lightened(0.10), 0.0, 0.014)
		for y: float in [-0.40, 0.40]:
			Fitted.puff(st, t * Transform3D(Basis.IDENTITY, Vector3(-s * w * 0.14, y * h, side * 0.045)), Vector3(w * 0.22, 0.035, 0.02), Color("4a4d52"), 0.0, 0.008)


static func _cap(put: Callable, cap: String, at: Vector3, w: float, side: float, c: Color) -> void:
	match cap:
		"ledge":
			put.call(at + Vector3(0, 0.06, side * 0.02), Vector3(w + 0.12, 0.07, 0.16), c)
		"lintel":
			put.call(at + Vector3(0, 0.03, -side * 0.06), Vector3(w + 0.36, 0.20, 0.20), Color("8f5a34"), 12.0)
		"arch":
			# Клинчатая перемычка: семь камней веером, средний выше.
			for i in 7:
				var k := (i - 3) / 3.0
				put.call(at + Vector3(k * w * 0.46, 0.13 - k * k * 0.05, -side * 0.02), Vector3(w * 0.145, 0.25 if i != 3 else 0.33, 0.14), Color("e8dcc4") if i % 2 == 1 else Color("d8c8ac"), 0.0, -k * 0.28, 0.02)
		"brow":
			# Кирпичный лучок над окном.
			for i in 9:
				var k := (i - 4) / 4.0
				put.call(at + Vector3(k * w * 0.48, 0.10 - k * k * 0.06, -side * 0.02), Vector3(w * 0.10, 0.21, 0.12), Color("b4573a") if i % 2 == 0 else Color("a34a31"), 0.0, -k * 0.34, 0.016)
		"carved":
			# Резной наличник: полка, кокошник и подвески.
			put.call(at + Vector3(0, 0.05, 0), Vector3(w + 0.16, 0.10, 0.07), c)
			put.call(at + Vector3(0, 0.28, side * 0.02), Vector3(w + 0.22, 0.055, 0.12), c)
			put.call(at + Vector3(0, 0.17, -side * 0.01), Vector3(w * 0.92, 0.17, 0.04), c.darkened(0.16))
			for i in 5:
				put.call(at + Vector3((i - 2) * w * 0.19, 0.17, side * 0.02), Vector3(0.085, 0.085, 0.04), c, 0.0, PI * 0.25, 0.02)
			for i in 3:
				put.call(at + Vector3((i - 1) * w * 0.22, 0.37 + (0.05 if i == 1 else 0.0), side * 0.01), Vector3(0.15, 0.15 if i != 1 else 0.20, 0.05), c, 0.0, PI * 0.25, 0.04)
			for s: float in [-1.0, 1.0]:
				put.call(at + Vector3(s * (w * 0.5 + 0.03), -0.08, 0), Vector3(0.07, 0.20, 0.06), c)
		"pediment":
			# Сандрик: полка и треугольный фронтончик.
			put.call(at + Vector3(0, 0.06, side * 0.02), Vector3(w + 0.20, 0.08, 0.16), c)
			for s: float in [-1.0, 1.0]:
				var l := w * 0.5 + 0.14
				put.call(at + Vector3(s * l * 0.48, 0.10 + l * 0.17, side * 0.02), Vector3(l * 1.08, 0.07, 0.15), c, 0.0, -s * 0.34)
			put.call(at + Vector3(0, 0.14, -side * 0.02), Vector3(w * 0.62, 0.10, 0.06), c.darkened(0.06))
			put.call(at + Vector3(0, 0.22, -side * 0.02), Vector3(w * 0.30, 0.09, 0.06), c.darkened(0.06))


## Переплёт. lead - прямые стёкла в свинце, diamond - ромбами, grid - частая деревянная решётка, cross - крест со свинцом, pair - на две створки.
static func _lattice(st: SurfaceTool, lo: Vector2, hi: Vector2, lat: String, c: Color) -> void:
	var w := hi.x - lo.x
	var h := hi.y - lo.y
	var m := (lo + hi) * 0.5
	var thin := func(a: Vector2, b: Vector2, th: float, d: float, col: Color) -> void: Fitted._bar(st, a, b, th, d, col)
	match lat:
		"diamond":
			var step := 0.20
			var n := ceili((w + h) / step)
			for k in range(1, n):
				var u := k * step
				# Косая черта x + y = u и ей навстречу, обрезанные по раме.
				var a := Vector2(maxf(0.0, u - h), minf(u, h))
				var b := Vector2(minf(u, w), maxf(0.0, u - w))
				if a.distance_to(b) > 0.05:
					thin.call(lo + a, lo + b, 0.014, 0.028, LEAD)
					thin.call(Vector2(hi.x - a.x, lo.y + a.y), Vector2(hi.x - b.x, lo.y + b.y), 0.014, 0.030, LEAD)
			thin.call(Vector2(m.x, lo.y), Vector2(m.x, hi.y), 0.06, 0.09, c)
		"lead", "cross":
			var nx := maxi(2, roundi(w / 0.17))
			var ny := maxi(2, roundi(h / 0.21))
			for i in range(1, nx):
				thin.call(Vector2(lerpf(lo.x, hi.x, float(i) / nx), lo.y), Vector2(lerpf(lo.x, hi.x, float(i) / nx), hi.y), 0.014, 0.028, LEAD)
			for i in range(1, ny):
				thin.call(Vector2(lo.x, lerpf(lo.y, hi.y, float(i) / ny)), Vector2(hi.x, lerpf(lo.y, hi.y, float(i) / ny)), 0.014, 0.030, LEAD)
			thin.call(Vector2(m.x, lo.y), Vector2(m.x, hi.y), 0.07, 0.10, c)
			if lat == "cross":
				thin.call(Vector2(lo.x, lerpf(lo.y, hi.y, 0.62)), Vector2(hi.x, lerpf(lo.y, hi.y, 0.62)), 0.075, 0.11, c)
		"grid":
			# Подъёмное окно: частая решётка, поперёк - толстая средняя планка.
			var nx := maxi(2, roundi(w / 0.27))
			var ny := maxi(2, roundi(h / 0.30))
			for i in range(1, nx):
				thin.call(Vector2(lerpf(lo.x, hi.x, float(i) / nx), lo.y), Vector2(lerpf(lo.x, hi.x, float(i) / nx), hi.y), 0.028, 0.055, c)
			for i in range(1, ny):
				thin.call(Vector2(lo.x, lerpf(lo.y, hi.y, float(i) / ny)), Vector2(hi.x, lerpf(lo.y, hi.y, float(i) / ny)), 0.028 if i != ny / 2 else 0.055, 0.058 if i != ny / 2 else 0.08, c)
		"slats":
			# Южное окно: стекла нет, деревянная решётка.
			var nx := maxi(3, roundi(w / 0.13))
			for i in range(1, nx):
				thin.call(Vector2(lerpf(lo.x, hi.x, float(i) / nx), lo.y), Vector2(lerpf(lo.x, hi.x, float(i) / nx), hi.y), 0.045, 0.06, c)
			for y: float in [0.33, 0.67]:
				thin.call(Vector2(lo.x, lerpf(lo.y, hi.y, y)), Vector2(hi.x, lerpf(lo.y, hi.y, y)), 0.045, 0.07, c)
		_:
			# Створки: средник и по две перекладины.
			thin.call(Vector2(m.x, lo.y), Vector2(m.x, hi.y), 0.06, 0.08, c)
			for y: float in ([0.36, 0.70] if h > 0.7 else [0.55]):
				thin.call(Vector2(lo.x, lerpf(lo.y, hi.y, y)), Vector2(hi.x, lerpf(lo.y, hi.y, y)), 0.035, 0.06, c)


## Полотно двери: panel - филёнки, glass - остеклённая сверху, иначе доски на перекладинах.
static func leaf(st: SurfaceTool, lo: Vector2, hi: Vector2, off: Vector3, data: Dictionary) -> void:
	var c := Color(str(data.get("leaf", "c98046")))
	var w := hi.x - lo.x
	var h := hi.y - lo.y
	var mid := Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, 0) + off
	var style := str(data.get("style", "plank"))
	var put := func(x: float, y: float, size: Vector3, col: Color, kind := 0.0, z := 0.0, bev := 0.02) -> void:
		Fitted.puff(st, Transform3D(Basis.IDENTITY, mid + Vector3(x, y, z)), size, col, kind, bev)
	if style == "plank":
		var n := maxi(2, roundi(w / 0.22))
		for i in n:
			put.call((i + 0.5) * w / n - w * 0.5, 0.0, Vector3(w / n - 0.008, h - 0.02, 0.07), c if i % 2 else c.darkened(0.07), 18.0)
		for y: float in [-0.30, 0.30]:
			for s: float in [-1.0, 1.0]:
				put.call(0.0, y * h, Vector3(w - 0.08, 0.13, 0.045), c.darkened(0.22), 12.0, s * 0.045)
				put.call(-w * 0.12, y * h, Vector3(w * 0.62, 0.035, 0.02), Color("4a4d52"), 0.0, s * 0.072, 0.008)
	else:
		put.call(0.0, 0.0, Vector3(w - 0.01, h - 0.02, 0.05), c, 18.0)
		var glass := style == "glass"
		var cols := 2 if w > 0.75 else 1
		var rows: Array = [[-0.36, 0.20], [0.12, 0.62]] if glass else [[-0.34, 0.24], [0.0, 0.30], [0.35, 0.22]]
		for s: float in [-1.0, 1.0]:
			for i in rows.size():
				var pane: bool = glass and i == 1
				for k in (1 if pane else cols):
					var pw := (w - 0.18) if pane else (w - 0.12 * (cols + 1)) / cols
					var x := 0.0 if pane else (k - (cols - 1) * 0.5) * (pw + 0.12)
					put.call(x, float(rows[i][0]) * h, Vector3(pw, float(rows[i][1]) * h, 0.03), Color("8fc3d2") if pane else c.lightened(0.12), 16.0 if pane else 0.0, s * 0.026, 0.014)
			if glass:
				for y: float in [-0.06, 0.12, 0.30]:
					put.call(0.0, y * h, Vector3(w - 0.14, 0.03, 0.03), c.lightened(0.05), 0.0, s * 0.045, 0.01)
				if w > 0.5:
					put.call(0.0, 0.12 * h, Vector3(0.03, 0.62 * h, 0.03), c.lightened(0.05), 0.0, s * 0.045, 0.01)
	var grip := (w * 0.5 - 0.12) * (-1.0 if data.get("left", false) else 1.0)
	for s: float in [-1.0, 1.0]:
		put.call(grip, -0.02 * h, Vector3(0.07, 0.07, 0.07), Color("e0b13e"), 16.0, s * 0.07, 0.03)


## То же для модели издали: рама, стекло, переплёт, верх и створки гранями наружу. f - плоскость проёма, z - на улицу.
static func far(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, f: Transform3D, size: Vector3, win: bool, data: Dictionary, flat: bool) -> void:
	var rim := Color(str(data.get("rim", "f1e3c6" if win else "c27d45")))
	var leaf_ := Color(str(data.get("leaf", "c98046")))
	var d := float(data.get("thick", 0.42)) * 0.5
	var at := func(x: float, y: float, z: float) -> Transform3D: return f * Transform3D(Basis.IDENTITY, Vector3(x, y, d + z))
	var quad := func(x: float, y: float, z: float, w: float, h: float, col: Color, kind := 0.0) -> void: Quarter._quad(v, n, c, uv, at.call(x, y, z), w, h, col, kind)
	if flat:
		quad.call(0.0, 0.0, 0.0, size.x + 0.22, size.y + 0.22, rim)
	else:
		Quarter._lid(v, n, c, uv, f, Vector3(size.x + 0.22, size.y + 0.22, d), rim, 0.0)
	var cap := str(data.get("cap", ""))
	var inner := 0.0 if not data.has("pair") else -1.0 if data.get("left", false) else 1.0
	if cap != "" and inner >= 0.0:
		var mid := inner * size.x * 0.5
		var span := size.x * (1.0 + inner)
		var tone := Color("b4573a") if cap == "brow" else Color("e4d6bc") if cap == "arch" else Color("8f5a34") if cap == "lintel" else rim
		var high := {"ledge": 0.08, "lintel": 0.20, "carved": 0.34, "pediment": 0.24}.get(cap, 0.24) as float
		quad.call(mid, size.y * 0.5 + 0.10 + high * 0.5, 0.02, span + 0.38, high, tone)
		if cap in ["carved", "pediment"] and not flat:
			quad.call(mid, size.y * 0.5 + 0.16 + high, 0.02, span * 0.45, 0.14, tone)
			quad.call(mid, size.y * 0.5 + 0.10 + high * 0.45, 0.03, span * 0.8, high * 0.35, tone.darkened(0.18))
	if not win:
		var glass: bool = data.get("style", "") == "glass"
		quad.call(0.0, 0.0, 0.01, size.x, size.y, leaf_, 18.0)
		if not flat:
			if str(data.get("style", "plank")) == "plank":
				for i in [-1.0, 0.0, 1.0]:
					quad.call(i * size.x * 0.25, 0.0, 0.015, 0.022, size.y, leaf_.darkened(0.35))
			if glass:
				quad.call(0.0, size.y * 0.12, 0.02, size.x * 0.76, size.y * 0.62, GLASS, 16.0)
				for y: float in [-0.06, 0.12, 0.30]:
					quad.call(0.0, y * size.y, 0.03, size.x * 0.8, 0.035, leaf_)
			for y: float in ([-0.36] if glass else [-0.34, 0.0, 0.35] if data.get("style", "") == "panel" else [-0.30, 0.30]):
				quad.call(0.0, y * size.y, 0.02, size.x * 0.78, size.y * (0.20 if data.get("style", "plank") != "plank" else 0.06), leaf_.lightened(0.12) if data.get("style", "plank") != "plank" else leaf_.darkened(0.22))
		return
	quad.call(0.0, 0.0, 0.01, size.x, size.y, GLASS if data.get("lat", "") != "slats" else Color("4a3626"), 16.0 if data.get("lat", "") != "slats" else 0.0)
	if not flat:
		var lat := str(data.get("lat", ""))
		var lead := lat in ["lead", "cross", "diamond"]
		var nx := maxi(2, roundi(size.x / (0.17 if lead else 0.27)))
		var ny := maxi(2, roundi(size.y / (0.21 if lead else 0.30)))
		for i in range(1, nx):
			quad.call((float(i) / nx - 0.5) * size.x, 0.0, 0.02, 0.022 if lead else 0.032, size.y, LEAD if lead else rim)
		for i in range(1, ny):
			quad.call(0.0, (float(i) / ny - 0.5) * size.y, 0.022, size.x, 0.022 if lead else 0.032, LEAD if lead else rim)
	quad.call(0.0, 0.0, 0.03, 0.065, size.y, rim)
	if lat_cross(data):
		quad.call(0.0, size.y * 0.12, 0.031, size.x, 0.07, rim)
	if data.has("leaf") and not data.get("bare", false):
		for s: float in [-1.0, 1.0]:
			var x := s * (size.x * 0.75 + 0.11)
			if flat:
				quad.call(x, 0.0, 0.02, size.x * 0.48, size.y + 0.1, leaf_, 18.0)
				continue
			Quarter._lid(v, n, c, uv, at.call(x, 0.0, 0.0), Vector3(size.x * 0.48, size.y + 0.08, 0.05), leaf_, 18.0)
			for y: float in [-0.25, 0.25]:
				quad.call(x, y * size.y, 0.055, size.x * 0.32, size.y * 0.36, leaf_.lightened(0.10))


static func lat_cross(d: Dictionary) -> bool:
	return str(d.get("lat", "")) in ["cross", ""]
