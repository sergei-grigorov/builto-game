class_name Sashes
## Столярка исторических домов: переплёты (мелкие стёкла в свинце, частая деревянная решётка, крест), верх проёма (клинчатая перемычка,
## резной наличник, сандрик), ставни с филёнками, филёнчатые и остеклённые двери. Рисуется в проёме, см. Fitted._mold.
## data: lat - переплёт, cap - верх, leaf - цвет ставен или полотна, style - вид двери, rim - цвет рамы, out - с какой стороны улица.


const GLASS := Color("638b98")  # стекло снаружи издали: темнее голубых и белёных стен, как и настоящее днём, см. glass.gdshader


static func of(d: Dictionary) -> bool:
	return d.has("lat") or d.has("cap") or d.has("leaf") or d.has("style")


## Деревенские окна и двери своего вида не называют: у них крест в раме, крашеные ставни и дощатое полотно.
static func full(item: String, d: Dictionary) -> Dictionary:
	if of(d) and item != "shutter":
		return d
	var out := d.duplicate()
	if item == "shutter":
		out.small = true
	elif item == "window":
		out.lat = "plain"
		if d.has("shut"):
			out.leaf = Fitted.SHUT[int(d.shut) % Fitted.SHUT.size()].to_html(false)
	return out


const LEAD := Color("5d6166")


## Дверь и окно лепятся одними и теми же кусками и настоящими, и в модели дома. Дом города становится подробным целиком и по очереди, а мимо
## пробегают за секунду: простой лист с нарисованными полосами оставался у самых глаз. Куски поэтому дешёвые, см. boss.
## Работа складывается в четыре списка: точки, нормали, цвета, вид материала. f - плоскость проёма, z - на улицу.


## Выпуклая накладка: лицо и четыре ската до задней плоскости. Нормали по углам расходятся, и свет обтекает её, как пухлый брусок
## (Fitted.puff), но граней здесь десять вместо сорока четырёх, а вершин восемь. Задней грани нет: её закрывает то, на чём накладка лежит.
static func boss(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, t: Transform3D, size: Vector3, col: Color, kind := 0.0, bev := 0.022) -> void:
	var h := size * 0.5
	var m := minf(bev, minf(h.x, h.y) * 0.6)
	var ax := minf(1.0, h.y / maxf(h.x, 0.001))  # у длинной планки торцы коротки: почти весь скат смотрит поперёк неё
	var ay := minf(1.0, h.x / maxf(h.y, 0.001))
	var low: Array[Vector3] = []
	var top: Array[Vector3] = []
	var nl: Array[Vector3] = []
	var nt: Array[Vector3] = []
	for q: Vector2 in CORNERS:
		low.append(t * Vector3(q.x * h.x, q.y * h.y, -h.z))
		top.append(t * Vector3(q.x * (h.x - m), q.y * (h.y - m), h.z))
		nl.append((t.basis * Vector3(q.x * ax, q.y * ay, 0.35)).normalized())
		nt.append((t.basis * Vector3(q.x * ax * 0.35, q.y * ay * 0.35, 1.2)).normalized())
	_four(v, n, c, uv, top, nt, col, kind)
	for i in 4:
		var j := (i + 1) % 4
		_four(v, n, c, uv, [low[i], low[j], top[j], top[i]], [nl[i], nl[j], nt[j], nt[i]], col, kind)


const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]


## Брусок, видный с обеих сторон: две накладки спина к спине.
static func bar(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, t: Transform3D, size: Vector3, col: Color, kind := 0.0, bev := 0.022) -> void:
	for turn: float in [0.0, PI]:
		boss(v, n, c, uv, t * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0, size.z * 0.25)), Vector3(size.x, size.y, size.z * 0.5), col, kind, bev)


## Четырёхугольник по углам против часовой стрелки, если смотреть на лицо.
static func _four(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, p: Array[Vector3], q: Array[Vector3], col: Color, kind: float) -> void:
	for i: int in [0, 2, 1, 0, 3, 2]:
		v.append(p[i])
		n.append(q[i])
		c.append(col)
		uv.append(Vector2(kind, 0))


## Наличник одним пухлым ободом: снаружи поднимается от стены (z back) к лицу (face), внутрь спускается к стеклу или полотну (deep).
## У двери нижней стороны нет, у створки двустворчатой - ещё и той, где она сходится с другой. lone - какой стороны нет: -1, 1 или 0.
static func _rim(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, f: Transform3D, w: float, h: float, b: float, back: float, face: float, deep: float, col: Color, door: bool, lone := 0.0) -> void:
	var loops: Array = []
	for q: Array in [[b, back, 1.0, 0.25], [b - 0.022, face, 0.35, 1.2], [0.028, face, -0.35, 1.2], [-0.012 if door else 0.0, deep, -1.0, 0.45]]:  # к полотну обод подходит внахлёст: в щель светил бы проём
		var row: Array = [[] as Array[Vector3], [] as Array[Vector3]]
		for k: Vector2 in CORNERS:
			var x := 0.0 if lone != 0.0 and signf(k.x) == signf(lone) else k.x
			var y := 0.0 if door and k.y < 0.0 else k.y
			(row[0] as Array[Vector3]).append(f * Vector3(k.x * w * 0.5 + x * float(q[0]), k.y * h * 0.5 + y * float(q[0]), q[1]))
			(row[1] as Array[Vector3]).append((f.basis * Vector3(x * float(q[2]), y * float(q[2]), q[3])).normalized())
		loops.append(row)
	for i in 4:
		if door and i == 0 or lone > 0.0 and i == 1 or lone < 0.0 and i == 3:
			continue
		var j := (i + 1) % 4
		var tone := Color(col.r, col.g, col.b, 0.93) if i % 2 == 1 else col
		for k in 3:
			var o: Array = loops[k]
			var e: Array = loops[k + 1]
			_four(v, n, c, uv, [o[0][i], o[0][j], e[0][j], e[0][i]], [o[1][i], o[1][j], e[1][j], e[1][i]], tone, 18.0 if i % 2 == 1 else 12.0)


## Проём с улицы: наличник, верх, подоконник, ставни. face - лицо наличника, deep - где стекло или полотно; fine - со всей мелочью.
static func street(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, f: Transform3D, w: float, h: float, door: bool, data: Dictionary, face: float, deep: float, fine: bool) -> void:
	var rim := Color(str(data.get("rim", "c27d45" if door else "f1e3c6")))
	var cap := str(data.get("cap", ""))
	var b := 0.09 if cap == "arch" else 0.12
	# У двустворчатой двери косяка посередине нет, а верх один на обе створки.
	var inner := 0.0 if not data.has("pair") else -1.0 if data.get("left", false) else 1.0
	_rim(v, n, c, uv, f, w, h, b, minf(deep, face - 0.12), face, deep, rim, door, inner)
	var put := func(at: Vector3, size: Vector3, col: Color, kind := 0.0, turn := 0.0, bev := 0.022) -> void:
		boss(v, n, c, uv, f * Transform3D(Basis(Vector3.BACK, turn), at), size, col, kind, bev)
	var open: bool = float(data.get("out", 0)) != 0.0  # где улица, неизвестно - ни верха, ни подоконника
	if inner >= 0.0 and open:
		_cap(put, cap, Vector3(inner * w * 0.5, h * 0.5 + b * 0.8, face), w * (1.0 + inner) + b * 2.0, rim, fine)
	if door or not open:
		return
	put.call(Vector3(0, -h * 0.5 - b * 0.30, face - 0.02), Vector3(w + b * 2.6, b, 0.12), rim, 12.0)
	if cap == "carved" and fine:
		# Нижняя доска наличника с фестонами.
		put.call(Vector3(0, -h * 0.5 - 0.17, face), Vector3(w + 0.10, 0.12, 0.05), rim)
		for i in 3:
			put.call(Vector3((i - 1) * w * 0.34, -h * 0.5 - 0.25, face), Vector3(0.10, 0.10, 0.045), rim, 0.0, PI * 0.25)
	if not data.has("leaf") or data.get("bare", false):
		return
	var shut := Color(str(data.leaf))
	for s: float in [-1.0, 1.0]:
		var t := f * Transform3D(Basis(Vector3.UP, -s * 0.10), Vector3(s * (w * 0.5 + b + w * 0.25), 0, face + 0.01))
		boss(v, n, c, uv, t, Vector3(w * 0.48, h + 0.08, 0.05), shut, 18.0)
		for y: float in [-0.25, 0.25]:
			boss(v, n, c, uv, t * Transform3D(Basis.IDENTITY, Vector3(0, y * h, 0.032)), Vector3(w * 0.32, h * 0.36, 0.025), shut.lightened(0.10), 0.0, 0.014)
		for y: float in ([-0.40, 0.40] if fine else []):
			boss(v, n, c, uv, t * Transform3D(Basis.IDENTITY, Vector3(-s * w * 0.14, y * h, 0.045)), Vector3(w * 0.22, 0.035, 0.02), IRON, 0.0, 0.008)


const IRON := Color("4a4d52")


## Верх проёма. Без fine - одной накладкой: окон в высоком доме полсотни.
static func _cap(put: Callable, cap: String, at: Vector3, w: float, c: Color, fine: bool) -> void:
	if not fine:
		if cap != "":
			var tone := Color("b4573a") if cap == "brow" else Color("e4d6bc") if cap == "arch" else Color("8f5a34") if cap == "lintel" else c
			var high := {"ledge": 0.08, "lintel": 0.20, "carved": 0.34, "pediment": 0.24}.get(cap, 0.24) as float
			put.call(at + Vector3(0, 0.01 + high * 0.5, 0.0), Vector3(w + 0.14, high, 0.08), tone)
			if cap in ["carved", "pediment"]:
				put.call(at + Vector3(0, 0.07 + high, 0.0), Vector3(w * 0.42, 0.14, 0.08), tone)
				put.call(at + Vector3(0, 0.01 + high * 0.45, 0.045), Vector3(w * 0.7, high * 0.35, 0.02), tone.darkened(0.18))
		return
	match cap:
		"ledge":
			put.call(at + Vector3(0, 0.06, 0.02), Vector3(w + 0.12, 0.07, 0.16), c)
		"lintel":
			put.call(at + Vector3(0, 0.03, -0.06), Vector3(w + 0.36, 0.20, 0.20), Color("8f5a34"), 12.0)
		"arch":
			# Клинчатая перемычка: семь камней веером, средний выше.
			for i in 7:
				var k := (i - 3) / 3.0
				put.call(at + Vector3(k * w * 0.46, 0.13 - k * k * 0.05, -0.02), Vector3(w * 0.145, 0.25 if i != 3 else 0.33, 0.14), Color("e8dcc4") if i % 2 == 1 else Color("d8c8ac"), 0.0, -k * 0.28, 0.02)
		"brow":
			# Кирпичный лучок над окном.
			for i in 9:
				var k := (i - 4) / 4.0
				put.call(at + Vector3(k * w * 0.48, 0.10 - k * k * 0.06, -0.02), Vector3(w * 0.10, 0.21, 0.12), Color("b4573a") if i % 2 == 0 else Color("a34a31"), 0.0, -k * 0.34, 0.016)
		"carved":
			# Резной наличник: полка, кокошник и подвески.
			put.call(at + Vector3(0, 0.05, 0), Vector3(w + 0.16, 0.10, 0.07), c)
			put.call(at + Vector3(0, 0.28, 0.02), Vector3(w + 0.22, 0.055, 0.12), c)
			put.call(at + Vector3(0, 0.17, -0.01), Vector3(w * 0.92, 0.17, 0.04), c.darkened(0.16))
			for i in 5:
				put.call(at + Vector3((i - 2) * w * 0.19, 0.17, 0.02), Vector3(0.085, 0.085, 0.04), c, 0.0, PI * 0.25, 0.02)
			for i in 3:
				put.call(at + Vector3((i - 1) * w * 0.22, 0.37 + (0.05 if i == 1 else 0.0), 0.01), Vector3(0.15, 0.15 if i != 1 else 0.20, 0.05), c, 0.0, PI * 0.25, 0.04)
			for s: float in [-1.0, 1.0]:
				put.call(at + Vector3(s * (w * 0.5 + 0.03), -0.08, 0), Vector3(0.07, 0.20, 0.06), c)
		"pediment":
			# Сандрик: полка и треугольный фронтончик.
			put.call(at + Vector3(0, 0.06, 0.02), Vector3(w + 0.20, 0.08, 0.16), c)
			for s: float in [-1.0, 1.0]:
				var l := w * 0.5 + 0.14
				put.call(at + Vector3(s * l * 0.48, 0.10 + l * 0.17, 0.02), Vector3(l * 1.08, 0.07, 0.15), c, 0.0, -s * 0.34)
			put.call(at + Vector3(0, 0.14, -0.02), Vector3(w * 0.62, 0.10, 0.06), c.darkened(0.06))
			put.call(at + Vector3(0, 0.22, -0.02), Vector3(w * 0.30, 0.09, 0.06), c.darkened(0.06))


## Рама настоящего проёма: с улицы со всем, что на ней, из комнаты - голый наличник. Стекло или полотно стоит посередине стены.
static func casing(st: SurfaceTool, lo: Vector2, hi: Vector2, door: bool, data: Dictionary) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var w := hi.x - lo.x
	var h := hi.y - lo.y
	var d := float(data.get("thick", 0.42)) * 0.5
	var side := float(data.get("out", 0))
	var mid := Transform3D(Basis.IDENTITY, Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, 0))
	for e: float in [1.0, -1.0]:
		var f := mid * Transform3D(Basis(Vector3.UP, 0.0 if e > 0.0 else PI), Vector3.ZERO)
		var like := data if e > 0.0 or not door else mirrored(data)
		if e == side:
			street(v, n, c, uv, f, w, h, door, like, d + 0.02, 0.0, true)
			continue
		var inner := 0.0 if not like.has("pair") else -1.0 if like.get("left", false) else 1.0
		_rim(v, n, c, uv, f, w, h, 0.09 if str(data.get("cap", "")) == "arch" else 0.12, 0.0, d - 0.02 if side != 0.0 else d, 0.0, Color(str(data.get("rim", "c27d45" if door else "f1e3c6"))), door, inner)
	_give(st, v, n, c, uv)
	if not door:
		_lattice(st, lo, hi, str(data.get("lat", "")), Color(str(data.get("rim", "f1e3c6"))))


## Та же дверь с другой стороны: ручка и петли меняются местами.
static func mirrored(data: Dictionary) -> Dictionary:
	var out := data.duplicate()
	if data.get("left", false):
		out.erase("left")
	else:
		out.left = true
	return out


static func _give(st: SurfaceTool, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array) -> void:
	for i in v.size():
		st.set_color(c[i])
		st.set_uv(uv[i])
		st.set_normal(n[i])
		st.add_vertex(v[i])


## Переплёт. lead - прямые стёкла в свинце, diamond - ромбами, grid - частая деревянная решётка, cross - крест со свинцом, pair - на две створки.
static func _lattice(st: SurfaceTool, lo: Vector2, hi: Vector2, lat: String, c: Color) -> void:
	var w := hi.x - lo.x
	var h := hi.y - lo.y
	var m := (lo + hi) * 0.5
	var thin := func(a: Vector2, b: Vector2, th: float, d: float, col: Color) -> void: Fitted._bar(st, a, b, th, d, col, th < 0.02)  # у свинца боков не видно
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
		"plain":
			thin.call(Vector2(m.x, lo.y), Vector2(m.x, hi.y), 0.05, 0.07, c)
			if h > 0.5:
				thin.call(Vector2(lo.x, lerpf(lo.y, hi.y, 0.6)), Vector2(hi.x, lerpf(lo.y, hi.y, 0.6)), 0.05, 0.07, c)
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


## Настоящее полотно, с обеих сторон.
static func leaf(st: SurfaceTool, lo: Vector2, hi: Vector2, off: Vector3, data: Dictionary) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var mid := Transform3D(Basis.IDENTITY, Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, 0) + off)
	panel(v, n, c, uv, mid, hi.x - lo.x, hi.y - lo.y, data, true)
	panel(v, n, c, uv, mid * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), hi.x - lo.x, hi.y - lo.y, mirrored(data), true)
	_give(st, v, n, c, uv)


## Одна сторона полотна: panel - филёнки, glass - остеклённая сверху, иначе доски на перекладинах. f - середина полотна, z - на нас.
## whole - нужны и кромки: распахнутую дверь видно с торца. data.small - ставень, без ручки.
static func panel(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, f: Transform3D, w: float, h: float, data: Dictionary, whole := false) -> void:
	var small: bool = data.get("small", false)
	var col := Color(str(data.get("leaf", "c98046")))
	var style := str(data.get("style", "plank"))
	var hand := -1.0 if data.get("left", false) else 1.0
	var put := func(x: float, y: float, z: float, size: Vector3, tone: Color, kind := 0.0, bev := 0.014) -> void:
		boss(v, n, c, uv, f * Transform3D(Basis.IDENTITY, Vector3(x, y, z)), size, tone, kind, bev)
	if style == "plank":
		Quarter._quad(v, n, c, uv, f * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.004)), w - 0.01, h - 0.02, col.darkened(0.5), 0.0)  # в щелях темно, а не просвет
		var k := maxi(2, roundi(w / 0.22))
		for i in k:
			put.call((i + 0.5) * w / k - w * 0.5, 0.0, 0.0175, Vector3(w / k - 0.006, h - 0.02, 0.035), col if (i if hand > 0.0 else k - 1 - i) % 2 else col.darkened(0.07), 18.0, 0.018)
		for y: float in [-0.30, 0.30]:
			put.call(0.0, y * h, 0.045, Vector3(w - 0.08, 0.13 if not small else 0.08, 0.045), col.darkened(0.22), 12.0)
			put.call(-hand * w * 0.12, y * h, 0.072, Vector3(w * 0.62, 0.035, 0.02), IRON, 0.0, 0.008)
	else:
		if whole:
			put.call(0.0, 0.0, 0.0125, Vector3(w - 0.01, h - 0.02, 0.025), col, 18.0, 0.004)
		else:
			Quarter._quad(v, n, c, uv, f * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.025)), w, h, col, 18.0)
		var glass := style == "glass"
		var cols := 2 if w > 0.75 else 1
		var rows: Array = [[-0.36, 0.20], [0.12, 0.62]] if glass else [[-0.34, 0.24], [0.0, 0.30], [0.35, 0.22]]
		for i in rows.size():
			var pane: bool = glass and i == 1
			for k in (1 if pane else cols):
				var pw := (w - 0.18) if pane else (w - 0.12 * (cols + 1)) / cols
				put.call(0.0 if pane else (k - (cols - 1) * 0.5) * (pw + 0.12), float(rows[i][0]) * h, 0.032, Vector3(pw, float(rows[i][1]) * h, 0.018), Color("8fc3d2") if pane else col.lightened(0.12), 16.0 if pane else 0.0)
		if glass:
			for y: float in [-0.06, 0.12, 0.30]:
				put.call(0.0, y * h, 0.045, Vector3(w - 0.14, 0.03, 0.03), col.lightened(0.05), 0.0, 0.01)
			if w > 0.5:
				put.call(0.0, 0.12 * h, 0.045, Vector3(0.03, 0.62 * h, 0.03), col.lightened(0.05), 0.0, 0.01)
		# Петли: по ним и видно, что это дверь, а не щит.
		for y: float in [-0.36, 0.36]:
			put.call(-hand * (w * 0.5 - 0.075), y * h, 0.034, Vector3(0.13, 0.055, 0.018), IRON, 0.0, 0.008)
	if not small:
		put.call(hand * (w * 0.5 - 0.12), -0.02 * h, 0.065, Vector3(0.07, 0.07, 0.07), Color("e0b13e"), 16.0, 0.022)


## Дверь или окно в модели дома. Стены у неё сплошные, поэтому всё лежит на стене, а не в проёме. flat - издали: лист с рисунком.
static func far(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, f: Transform3D, size: Vector3, win: bool, data: Dictionary, flat: bool) -> void:
	var d := float(data.get("thick", 0.42)) * 0.5
	if not flat:
		street(v, n, c, uv, f, size.x, size.y, not win, data, d + 0.07, d + 0.01, not win)
		if not win:
			panel(v, n, c, uv, f * Transform3D(Basis.IDENTITY, Vector3(0, 0, d)), size.x, size.y, data)
			return
	var rim := Color(str(data.get("rim", "f1e3c6" if win else "c27d45")))
	var leaf_ := Color(str(data.get("leaf", "c98046")))
	var at := func(x: float, y: float, z: float) -> Transform3D: return f * Transform3D(Basis.IDENTITY, Vector3(x, y, d + z))
	var quad := func(x: float, y: float, z: float, w: float, h: float, col: Color, kind := 0.0) -> void: Quarter._quad(v, n, c, uv, at.call(x, y, z), w, h, col, kind)
	if flat:
		quad.call(0.0, 0.0, 0.0, size.x + 0.22, size.y + 0.22, rim)
		var cap := str(data.get("cap", ""))
		var inner := 0.0 if not data.has("pair") else -1.0 if data.get("left", false) else 1.0
		if cap != "" and inner >= 0.0:
			var tone := Color("b4573a") if cap == "brow" else Color("e4d6bc") if cap == "arch" else Color("8f5a34") if cap == "lintel" else rim
			var high := {"ledge": 0.08, "lintel": 0.20, "carved": 0.34, "pediment": 0.24}.get(cap, 0.24) as float
			quad.call(inner * size.x * 0.5, size.y * 0.5 + 0.10 + high * 0.5, 0.02, size.x * (1.0 + inner) + 0.38, high, tone)
		if not win:
			quad.call(0.0, 0.0, 0.01, size.x, size.y, leaf_, 18.0)
			var plank: bool = str(data.get("style", "plank")) == "plank"
			if data.get("style", "") == "glass":
				quad.call(0.0, size.y * 0.12, 0.02, size.x * 0.76, size.y * 0.62, GLASS, 16.0)
			for y: float in [-0.30, 0.30] if plank else [-0.36] if data.get("style", "") == "glass" else [-0.34, 0.0, 0.35]:
				quad.call(0.0, y * size.y, 0.02, size.x * 0.78, size.y * (0.06 if plank else 0.20), leaf_.darkened(0.22) if plank else leaf_.lightened(0.08))
			return
	quad.call(0.0, 0.0, 0.01, size.x, size.y, haze(data) if flat else GLASS if data.get("lat", "") != "slats" else Color("4a3626"), 16.0 if data.get("lat", "") != "slats" else 0.0)
	if flat:
		quad.call(0.0, 0.0, 0.03, 0.065, size.y, rim)
		if lat_cross(data):
			quad.call(0.0, size.y * 0.12, 0.031, size.x, 0.07, rim)
		if data.has("leaf") and not data.get("bare", false):
			for s: float in [-1.0, 1.0]:
				quad.call(s * (size.x * 0.75 + 0.11), 0.0, 0.02, size.x * 0.48, size.y + 0.1, leaf_, 18.0)
		return
	var lat := str(data.get("lat", ""))
	var lead := lat in ["lead", "cross", "diamond"]
	if lat == "":
		for y: float in ([0.36, 0.70] if size.y > 0.7 else [0.55]):
			quad.call(0.0, (y - 0.5) * size.y, 0.022, size.x, 0.035, rim)
	elif lat != "plain":
		var nx := maxi(2, roundi(size.x / (0.17 if lead else 0.27)))
		var ny := maxi(2, roundi(size.y / (0.21 if lead else 0.30)))
		for i in range(1, nx):
			quad.call((float(i) / nx - 0.5) * size.x, 0.0, 0.02, 0.022 if lead else 0.032, size.y, LEAD if lead else rim)
		for i in range(1, ny):
			quad.call(0.0, (float(i) / ny - 0.5) * size.y, 0.022, size.x, 0.022 if lead else 0.032, LEAD if lead else rim)
	boss(v, n, c, uv, at.call(0.0, 0.0, 0.03), Vector3(0.065, size.y, 0.04), rim)
	if lat in ["cross", "plain"]:
		boss(v, n, c, uv, at.call(0.0, size.y * 0.12, 0.032), Vector3(size.x, 0.07, 0.04), rim)


## Стекло листом: переплёт издали тоньше точки, и глаз видит его одним цветом со стеклом. Без этого окно на смене ступени темнело бы.
static func haze(data: Dictionary) -> Color:
	match str(data.get("lat", "")):
		"lead", "cross", "diamond":
			return GLASS.lerp(LEAD, 0.18)
		"grid":
			return GLASS.lerp(Color(str(data.get("rim", "f1e3c6"))), 0.18)
		"slats":
			return Color("4a3626")
	return GLASS


## Поперечина посередине у простого вида издали.
static func lat_cross(d: Dictionary) -> bool:
	return str(d.get("lat", "")) in ["cross", "plain", ""]
