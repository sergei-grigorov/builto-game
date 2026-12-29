class_name Trims
## Фигурная отделка домов: точёные балясины, колонны, резные причелины, карниз, кирпичное лицо стены, скошенные края фронтона.
## Деталь остаётся бруском или доской (на ней стоят, её рубят и красят), а рисуется этой сеткой: data.trim - имя и число звеньев,
## «rail_turned:12». Сетка одна на вид, под размер детали её тянут. См. Build.clad, Quarter.bake.

const BRICK := Vector2(1.2, 0.6)  # кусок кирпичной стены: пять рядов по четыре
const FLAT := 28.1  # кирпич одной плоскостью: рисунок того же размера, что кирпичи поштучно, см. sort_of в toon.gdshaderinc
const WHITE := Color("efe6d4")

static var _size: Dictionary = {}  # имя -> размер, под который слеплена сетка


## Имя для данных детали: вид и сколько звеньев ложится на такую длину.
static func tag(kind: String, l: float, step: float, most := 40) -> String:
	return "%s:%d" % [kind, clampi(roundi(l / step), 2, most)]


## Сетка и места: деталь заменяется ими целиком, а «skin» ложится поверх.
static func clad(xf: Transform3D, s: Vector3, data: Dictionary) -> Array:
	if data.has("skin"):
		return _bricks(xf, s, data)
	var name := ready(data.trim)
	var n: Vector3 = G.peek(_size, name)
	var b := xf.basis
	if str(data.trim).begins_with("straw") and b.x.y > 0.0:
		b = Basis(-b.x, b.y, -b.z)  # солому кладут рядами вниз по скату
	if str(data.trim).begins_with("sod") and b.z.y > 0.0:
		b = Basis(-b.x, b.y, -b.z)  # трава растёт вверх, на каком бы откосе ни лежал дёрн
	return [name, [Transform3D(Basis(b.x * (s.x / n.x), b.y * (s.y / n.y), b.z * (s.z / n.z)), xf.origin)]]


## Сетка лица стены: кирпич своего цвета или тёс внахлёст.
static func face(skin: String) -> String:
	return "siding" if skin == "board" else "brick_" + skin


## Кирпичное лицо: куски стены с уличной стороны.
static func _bricks(xf: Transform3D, s: Vector3, data: Dictionary) -> Array:
	var name := ready(face(data.skin))
	var out: Array[Transform3D] = []
	var b := xf.basis
	var side := float(data.get("out", -1))
	var nx := maxi(1, roundi(s.x / BRICK.x))
	var ny := maxi(1, roundi(s.y / BRICK.y))
	for i in nx:
		for j in ny:
			out.append(Transform3D(Basis(b.x * side * (s.x / nx / BRICK.x), b.y * (s.y / ny / BRICK.y), b.z * side), xf.origin + b.x * ((i + 0.5) / nx - 0.5) * s.x + b.y * ((j + 0.5) / ny - 0.5) * s.y + b.z * side * s.z * 0.5))
	return [name, out]


## Имя готовой сетки; лепится один раз.
static func ready(tag_: String) -> String:
	var name := "p_tr_" + tag_
	if G.has_mesh(name) and G.peek(_size, name) != null:
		return name
	# Вторая сетка - простая: для дали и для тени.
	for far: bool in [true, false]:
		var got := _mould(tag_, far)
		G.keep(_size, name, got[0])
		var m := G.sewn(got[1], true)
		if far:
			G.note(m, "husk", [[0.0, got[1][Mesh.ARRAY_VERTEX]]])
		G.keep_mesh(name + ("_far" if far else ""), m)
	return name


static func _mould(tag_: String, far: bool) -> Array:
	var s := Shaped.Soup.new()
	s.far = far
	var n := int(tag_.get_slice(":", 1)) if tag_.contains(":") else 1
	var size := Vector3.ONE
	match tag_.get_slice(":", 0):
		"rail_turned":
			size = _rail(s, n, 0.18, "turned")
		"rail_slat":
			size = _rail(s, n, 0.20, "slat")
		"rail_cross":
			size = _rail(s, n, 0.95, "cross")
		"rail_plain":
			size = _rail(s, n, 0.16, "plain")
		"fence":
			size = _fence(s, n)
		"wattle":
			size = _wattle(s, n)
		"column":
			size = _column(s)
		"post":
			size = _post(s)
		"cornice":
			size = _cornice(s, n)
		"barge":
			size = _barge(s, n)
		"finial":
			size = _finial(s)
		"horse":
			size = _horse(s)
		"brick_red":
			size = _brick(s, [Color("b4573a"), Color("a94e33"), Color("bf6244"), Color("9f4a33")], Color("d9c7a8"), HouseBuild._shade(tag_, ""))
		"brick_brown":
			size = _brick(s, [Color("8f4a34"), Color("7f4231"), Color("9a553c"), Color("74392c")], Color("cbb797"), HouseBuild._shade(tag_, ""))
		"brick_yellow":
			size = _brick(s, [Color("d8b06a"), Color("cfa45e"), Color("e0bb78"), Color("c4985a")], Color("efe2c6"), HouseBuild._shade(tag_, ""))
		"straw":
			size = _straw(s, n)
		"sod":
			size = _sod(s, n)
		"siding":
			size = _siding(s)
		"roll":
			size = _roll(s, n)
		"trap":
			size = _trap(s, n)
		"cheek":
			size = _cheek(s)
		_:
			Props.plate(s, Vector3.ZERO, Vector3(0.5, 0.5, 0.5), WHITE)
	return [size, Shaped._arrays(s)]


## Точёная стойка по кольцам [высота, радиус].
static func _lathe(s: Shaped.Soup, at: Vector3, rows: Array, col: Color, sides := 6, up := Vector3.UP) -> void:
	if s.far:
		sides = 4
		var mean := 0.0
		for q: Array in rows:
			mean += float(q[1]) / rows.size()
		rows = [[rows[0][0], mean], [rows[-1][0], mean]]
	var a := up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var b := a.cross(up).normalized()
	for i in rows.size() - 1:
		var r0 := float(rows[i][1])
		var r1 := float(rows[i + 1][1])
		var p0 := at + up * float(rows[i][0])
		var p1 := at + up * float(rows[i + 1][0])
		var tilt := up * (r0 - r1) / maxf(0.02, float(rows[i + 1][0]) - float(rows[i][0]))
		for k in sides:
			var u0 := TAU * k / sides
			var u1 := TAU * (k + 1) / sides
			var d0 := a * cos(u0) + b * sin(u0)
			var d1 := a * cos(u1) + b * sin(u1)
			var n0 := (d0 + tilt).normalized()
			var n1 := (d1 + tilt).normalized()
			var q := [[p0 + d0 * r0, n0], [p1 + d1 * r1, n1], [p0 + d1 * r0, n1], [p1 + d0 * r1, n0]]
			var face: Vector3 = ((q[1][0] as Vector3) - (q[0][0] as Vector3)).cross((q[2][0] as Vector3) - (q[0][0] as Vector3))
			for j: int in ([0, 1, 2, 0, 3, 1] if face.dot(d0) <= 0.0 else [0, 2, 1, 0, 1, 3]):
				s.v.append(q[j][0])
				s.n.append(q[j][1])
				s.c.append(Color(col.r, col.g, col.b, 0.9))
				s.uv.append(Vector2.ZERO)


static func _slab(s: Shaped.Soup, at: Vector3, size: Vector3, col: Color, kind := 0.0, turn := Basis.IDENTITY) -> void:
	var h := size * 0.5
	for f: Basis in [Basis.IDENTITY, Basis(Vector3.UP, PI), Basis(Vector3.UP, PI * 0.5), Basis(Vector3.UP, -PI * 0.5), Basis(Vector3.RIGHT, PI * 0.5), Basis(Vector3.RIGHT, -PI * 0.5)]:
		var x := f.x * f.x.abs().dot(h)
		var y := f.y * f.y.abs().dot(h)
		var z := f.z * f.z.abs().dot(h)
		s.quad(at + turn * (z - x - y), at + turn * (z + x - y), at + turn * (z + x + y), at + turn * (z - x + y), turn * f.z, col, kind, at + turn * z, 0.35)


## Звено перил: поручень, нижний брус и балясины. Длина вдоль x, высота по y.
static func _rail(s: Shaped.Soup, n: int, step: float, kind: String) -> Vector3:
	var l := n * step
	var wood := WHITE
	_slab(s, Vector3(0, 0.44, 0), Vector3(l, 0.07, 0.13), wood, 12.0)
	_slab(s, Vector3(0, -0.36, 0), Vector3(l, 0.07, 0.09), wood, 12.0)
	for i in n:
		var x := (i + 0.5) * step - l * 0.5
		match kind:
			"turned":
				_lathe(s, Vector3(x, -0.33, 0), [[0.0, 0.034], [0.09, 0.030], [0.14, 0.020], [0.32, 0.048], [0.46, 0.028], [0.56, 0.018], [0.62, 0.032], [0.74, 0.034]], wood)
			"slat":
				_slab(s, Vector3(x, 0.03, 0), Vector3(0.13, 0.76, 0.03), wood, 18.0)
			"plain":
				_slab(s, Vector3(x, 0.03, 0), Vector3(0.05, 0.76, 0.05), wood, 18.0)
			"cross":
				for e: float in [-1.0, 1.0]:
					_slab(s, Vector3(x, 0.03, 0.0), Vector3(Vector2(step - 0.06, 0.74).length(), 0.06, 0.045), wood, 12.0, Basis(Vector3.BACK, e * atan2(0.74, step - 0.06)))
				if i < n - 1:
					_slab(s, Vector3(x + step * 0.5, 0.03, 0), Vector3(0.07, 0.76, 0.07), wood, 18.0)
	return Vector3(l, 0.95, 0.13)


static func _fence(s: Shaped.Soup, n: int) -> Vector3:
	var l := n * 0.16
	for y: float in [-0.28, 0.24]:
		_slab(s, Vector3(0, y, 0.03), Vector3(l, 0.08, 0.05), Color("a9794c"), 12.0)
	for i in n:
		var h := 0.98 + 0.04 * sin(i * 2.3)
		var x := (i + 0.5) * 0.16 - l * 0.5
		_slab(s, Vector3(x, h * 0.5 - 0.55, -0.02), Vector3(0.12, h, 0.035), Color("b98a58") if i % 2 else Color("ad7d4d"), 18.0)
		_slab(s, Vector3(x, h - 0.55, -0.02), Vector3(0.082, 0.082, 0.033), Color("b98a58"), 18.0, Basis(Vector3.BACK, PI * 0.25))
	return Vector3(l, 1.1, 0.14)


static func _wattle(s: Shaped.Soup, n: int) -> Vector3:
	var l := n * 0.42
	for i in n + 1:
		_lathe(s, Vector3(i * 0.42 - l * 0.5, -0.55, 0), [[0.0, 0.035], [1.12, 0.028]], Color("8a6238"), 5)
	for r in 8:
		for i in n:
			var z := 0.045 * (1.0 if (i + r) % 2 else -1.0)
			_slab(s, Vector3((i + 0.5) * 0.42 - l * 0.5, -0.46 + r * 0.125, z), Vector3(0.44, 0.10, 0.05), Color("a67c4a") if r % 2 else Color("96703f"), 12.0)
	return Vector3(l, 1.1, 0.16)


## Колонна вдоль x: база, ствол с утонением, капитель. Стоймя её ставит поворот детали.
static func _column(s: Shaped.Soup) -> Vector3:
	var c := WHITE
	_slab(s, Vector3(-1.46, 0, 0), Vector3(0.08, 0.42, 0.42), c)
	_lathe(s, Vector3(-1.42, 0, 0), [[0.0, 0.20], [0.06, 0.205], [0.10, 0.165], [0.14, 0.18], [0.18, 0.15], [1.0, 0.15], [2.60, 0.122], [2.64, 0.15], [2.68, 0.13], [2.78, 0.19]], c, 12, Vector3.RIGHT)
	_slab(s, Vector3(1.43, 0, 0), Vector3(0.14, 0.42, 0.42), c)
	return Vector3(3.0, 0.42, 0.42)


## Столб крыльца: четырёхгранный, посередине точёная «дынька».
static func _post(s: Shaped.Soup) -> Vector3:
	var c := WHITE
	_slab(s, Vector3(-0.80, 0, 0), Vector3(0.80, 0.18, 0.18), c, 12.0)
	_slab(s, Vector3(0.90, 0, 0), Vector3(0.60, 0.18, 0.18), c, 12.0)
	_lathe(s, Vector3(-0.42, 0, 0), [[0.0, 0.06], [0.06, 0.10], [0.12, 0.065], [0.40, 0.115], [0.55, 0.115], [0.84, 0.065], [0.90, 0.10], [1.04, 0.07]], c, 8, Vector3.RIGHT)
	return Vector3(2.4, 0.2, 0.2)


## Карниз: полка, выкружка и зубчики. Лицом в -z.
static func _cornice(s: Shaped.Soup, n: int) -> Vector3:
	var l := n * 0.24
	var c := WHITE
	_slab(s, Vector3(0, 0.12, -0.02), Vector3(l, 0.08, 0.30), c)
	_slab(s, Vector3(0, 0.045, 0.02), Vector3(l, 0.08, 0.22), c)
	_slab(s, Vector3(0, -0.10, 0.09), Vector3(l, 0.10, 0.09), c)
	for i in (0 if s.far else n):
		_slab(s, Vector3((i + 0.5) * 0.24 - l * 0.5, -0.03, 0.03), Vector3(0.12, 0.08, 0.16), c)
	return Vector3(l, 0.32, 0.34)


## Причелина: доска вдоль ската с фестонами.
static func _barge(s: Shaped.Soup, n: int) -> Vector3:
	var l := n * 0.26
	var c := WHITE
	_slab(s, Vector3(0, 0.07, 0), Vector3(l, 0.13, 0.05), c, 12.0)
	for i in (0 if s.far else n):
		var x := (i + 0.5) * 0.26 - l * 0.5
		_slab(s, Vector3(x, -0.02, 0), Vector3(0.16, 0.16, 0.045), c, 0.0, Basis(Vector3.BACK, PI * 0.25))
		_slab(s, Vector3(x, 0.07, 0), Vector3(0.07, 0.07, 0.07), c.darkened(0.25), 0.0, Basis(Vector3.BACK, PI * 0.25))
	return Vector3(l, 0.28, 0.07)


## Шпилёк на щипце.
static func _finial(s: Shaped.Soup) -> Vector3:
	_lathe(s, Vector3(0, -0.4, 0), [[0.0, 0.05], [0.12, 0.05], [0.18, 0.10], [0.30, 0.13], [0.42, 0.06], [0.50, 0.075], [0.80, 0.01]], WHITE, 8)
	return Vector3(0.26, 0.8, 0.26)


## Конёк: конская голова на конце охлупня, смотрит в -z.
static func _horse(s: Shaped.Soup) -> Vector3:
	var c := Color("b98350")
	_slab(s, Vector3(0, -0.14, 0.16), Vector3(0.20, 0.24, 0.50), c, 19.0)
	_slab(s, Vector3(0, 0.12, -0.10), Vector3(0.17, 0.52, 0.24), c, 18.0, Basis(Vector3.RIGHT, -0.40))
	_slab(s, Vector3(0, 0.30, -0.30), Vector3(0.15, 0.18, 0.36), c, 19.0, Basis(Vector3.RIGHT, 0.42))
	for e: float in [-1.0, 1.0]:
		_slab(s, Vector3(e * 0.05, 0.46, -0.16), Vector3(0.04, 0.12, 0.05), c)
	return Vector3(0.24, 1.0, 1.0)


## Кирпичи поштучно, перевязка через ряд. Лицо в +z, от плоскости стены на сантиметр-два.
static func _brick(s: Shaped.Soup, cols: Array, mortar: Color, tone: Color) -> Vector3:
	s.quad(Vector3(-0.6, -0.3, 0.004), Vector3(0.6, -0.3, 0.004), Vector3(0.6, 0.3, 0.004), Vector3(-0.6, 0.3, 0.004), Vector3.BACK, mortar, 0.0, Vector3.ZERO, 0.0)
	var w := 0.3
	var h := 0.12
	if s.far:
		s.clear()
		s.quad(Vector3(-0.6, -0.3, 0.018), Vector3(0.6, -0.3, 0.018), Vector3(0.6, 0.3, 0.018), Vector3(-0.6, 0.3, 0.018), Vector3.BACK, tone, FLAT, Vector3.ZERO, 0.0)
		return Vector3(1.2, 0.6, 0.3)
	for r in 5:
		var off := 0.0 if r % 2 == 0 else -w * 0.5
		for i in (4 if r % 2 == 0 else 5):
			var x0 := maxf(-0.6, -0.6 + off + i * w) + 0.007
			var x1 := minf(0.6, -0.6 + off + (i + 1) * w) - 0.007
			var c := Vector3((x0 + x1) * 0.5, -0.3 + (r + 0.5) * h, 0.02)
			var e := Vector2((x1 - x0) * 0.5, h * 0.5 - 0.007)
			var col: Color = cols[absi(hash([r, i, cols.size()])) % cols.size()]
			s.quad(c + Vector3(-e.x, -e.y, 0), c + Vector3(e.x, -e.y, 0), c + Vector3(e.x, e.y, 0), c + Vector3(-e.x, e.y, 0), Vector3.BACK, col, 0.0, c - Vector3(0, 0, 0.05), 0.55)
	return Vector3(1.2, 0.6, 0.3)


## Соломенная кровля: толстые ряды пучков один на другом, x - вниз по скату, края рядов рваные.
static func _straw(s: Shaped.Soup, n: int) -> Vector3:
	const W := 2.2
	const TH := 0.24
	var row := 0.46
	var l := n * row
	var tone: Array[Color] = [Color("d9b65e"), Color("cfa84f"), Color("e2c26e"), Color("c79c47"), Color("d6b059")]
	var side := Color("b08a3e")
	var many := 2 if s.far else 14
	for r in n:
		var x0 := -l * 0.5 + r * row
		for i in many:
			var z0 := -W * 0.5 + i * W / many
			var z1 := z0 + W / many
			var tip := x0 + row + 0.05 + 0.05 * float(absi(hash([r, i, 3])) % 100) / 100.0
			if r == n - 1:
				tip = minf(tip, l * 0.5 + 0.03)
			var c: Color = tone[absi(hash([r, i])) % tone.size()]
			s.quad(Vector3(x0, TH * 0.5 - 0.055, z0), Vector3(tip, TH * 0.5, z0), Vector3(tip, TH * 0.5, z1), Vector3(x0, TH * 0.5 - 0.055, z1), Vector3.UP, c, 0.0, Vector3((x0 + tip) * 0.5, TH * 0.5 - 0.05, (z0 + z1) * 0.5), 0.35)
			var low := TH * 0.5 - 0.06 if r < n - 1 else -TH * 0.5
			s.quad(Vector3(tip, TH * 0.5, z0), Vector3(tip, TH * 0.5, z1), Vector3(tip - 0.02, low, z1), Vector3(tip - 0.02, low, z0), Vector3.RIGHT, c.darkened(0.26 if i % 2 else 0.18), 0.0, Vector3(tip, 0, (z0 + z1) * 0.5), 0.0)
	for e: float in [-1.0, 1.0]:
		s.quad(Vector3(-l * 0.5, -TH * 0.5, e * W * 0.5), Vector3(l * 0.5, -TH * 0.5, e * W * 0.5), Vector3(l * 0.5, TH * 0.5 - 0.03, e * W * 0.5), Vector3(-l * 0.5, TH * 0.5 - 0.03, e * W * 0.5), Vector3(0, 0, e), side, 0.0, Vector3.ZERO, 0.0)
	s.quad(Vector3(-l * 0.5, -TH * 0.5, -W * 0.5), Vector3(l * 0.5, -TH * 0.5, -W * 0.5), Vector3(l * 0.5, -TH * 0.5, W * 0.5), Vector3(-l * 0.5, -TH * 0.5, W * 0.5), Vector3.DOWN, side.darkened(0.2), 0.0, Vector3.ZERO, 0.0)
	return Vector3(l, TH, W)


const TURF := Color("6fa236")  # на свету того же тона, что трава рядом
const SPAN := 1.6  # звено дёрна вдоль вала


## Дёрн на откосе вала: сплошная кочковатая трава с пучками, а не дощечки кровли. Длинной стороной вдоль x, вниз по откосу - z.
## Кочки повторяются через всю длину, поэтому соседние звенья сходятся без шва. По торцам под травой видна земля.
static func _sod(s: Shaped.Soup, n: int) -> Vector3:
	const W := 2.6
	const TH := 0.22
	var l := n * SPAN
	var nx := n * 2
	var nz := 2 if s.far else 3
	var high := func(x: float, z: float) -> float:
		return TH * 0.5 + 0.04 + (0.0 if s.far else 0.030 * sin(x / l * TAU * n + z * 2.6) + 0.022 * sin(z * 4.1 - x / l * TAU * n * 2.0))
	var pts: Array[Vector3] = []
	var up: Array[Vector3] = []
	var col: Array[Color] = []
	for i in nx + 1:
		for j in nz + 1:
			var x := (float(i) / nx - 0.5) * l
			var z := (float(j) / nz - 0.5) * W
			var h: float = high.call(x, z)
			pts.append(Vector3(x, h, z))
			up.append(Vector3(h - float(high.call(x + 0.1, z)), 0.1, h - float(high.call(x, z + 0.1))).normalized())
			var r := float(absi(hash([i % nx, j, 5])) % 100) / 100.0  # последний ряд того же тона, что первый
			col.append(TURF * (0.90 + 0.20 * r))
	for i in nx:
		for j in nz:
			var a := i * (nz + 1) + j
			_own(s, [pts[a], pts[a + nz + 1], pts[a + nz + 2]], [up[a], up[a + nz + 1], up[a + nz + 2]], [col[a], col[a + nz + 1], col[a + nz + 2]])
			_own(s, [pts[a], pts[a + nz + 2], pts[a + 1]], [up[a], up[a + nz + 2], up[a + 1]], [col[a], col[a + nz + 2], col[a + 1]])
	# Края: полоска травы, под ней земля.
	var rim := func(a: Vector3, b: Vector3, out: Vector3) -> void:
		var last := 0.0
		for q: Array in [[0.07, TURF * 0.72], [TH + 0.09, Color("7d5c3a")]]:
			var low := float(q[0])
			var c := Color(q[1], 1.0)
			var face: Array[Vector3] = [a - Vector3(0, last, 0), b - Vector3(0, last, 0), b - Vector3(0, low, 0), a - Vector3(0, low, 0)]
			_own(s, [face[0], face[1], face[2]], [out, out, out], [c, c, c])
			_own(s, [face[0], face[2], face[3]], [out, out, out], [c, c, c])
			last = low
	for j in nz:
		rim.call(pts[j], pts[j + 1], Vector3.LEFT)
		rim.call(pts[nx * (nz + 1) + j], pts[nx * (nz + 1) + j + 1], Vector3.RIGHT)
	for i in nx:
		rim.call(pts[i * (nz + 1) + nz], pts[(i + 1) * (nz + 1) + nz], Vector3(0, 0.4, 1).normalized())
	if s.far:
		return Vector3(l, TH, W)
	# Пучки травы: по три листа, растут вверх, а не поперёк откоса. Крайний ряд свешивается над низом.
	for i in n * 6:
		var r := float(absi(hash([i, 11])) % 1000) / 1000.0
		var q := float(absi(hash([i, 23])) % 1000) / 1000.0
		var x := ((float(i) + 0.2 + 0.6 * r) / (n * 6) - 0.5) * l
		var z := lerpf(-0.44, 0.49, fposmod(q + i * 0.618, 1.0)) * W
		var root := Vector3(x, float(high.call(x, z)) - 0.02, z)
		for k in 3:
			var a := r * 40.0 + k * TAU / 3.0
			var d := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-d.z, 0, d.x) * 0.030
			var tip := root + (Vector3(0, 0.75, -0.42) + d * 0.42) * (0.17 + 0.10 * fposmod(r * 7.0 + k * 0.4, 1.0))
			var c := Color(TURF * (1.05 + 0.22 * fposmod(r * 3.0 + k * 0.3, 1.0)), 1.0)
			var low := Color(TURF * 0.70, 1.0)
			for e: float in [-1.0, 1.0]:  # лист виден с обеих сторон
				_own(s, [root + d * 0.02 + side * e, root + d * 0.02 - side * e, tip], [Vector3.UP, Vector3.UP, Vector3.UP], [low, low, c], true)
	return Vector3(l, TH, W)


## Грань со своими нормалями и цветами. as_is - порядок точек уже верный, иначе лицом туда, куда смотрят нормали.
static func _own(s: Shaped.Soup, p: Array[Vector3], n: Array[Vector3], c: Array[Color], as_is := false) -> void:
	var flip: bool = not as_is and (p[1] - p[0]).cross(p[2] - p[0]).dot(n[0] + n[1] + n[2]) > 0.0
	for i: int in [0, 2, 1] if flip else [0, 1, 2]:
		s.v.append(p[i])
		s.n.append(n[i])
		s.c.append(Color(c[i], 1.0))
		s.uv.append(Vector2.ZERO)
		if s.ink:
			s.uv2.append(Flora.octa(n[i]))


## Гребень соломенной крыши: валик вдоль z, прижатый перекрещёнными прутьями.
static func _roll(s: Shaped.Soup, n: int) -> Vector3:
	var l := n * 0.5
	var pts: Array[Vector2] = []
	for i in 7:
		var a := PI * i / 6.0
		pts.append(Vector2(-cos(a) * 0.38, sin(a) * 0.20 - 0.11))
	for k in n:
		var z0 := -l * 0.5 + k * 0.5
		var c := Color("c9a14c") if k % 2 else Color("d3ac57")
		for i in 6:
			var a := pts[i]
			var b := pts[i + 1]
			s.quad(Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(b.x, b.y, z0 + 0.5), Vector3(a.x, a.y, z0 + 0.5), Vector3((a.x + b.x), 0.3 + a.y + b.y, 0), c, 0.0, Vector3(0, -0.2, z0 + 0.25), 0.25)
		for e: float in [] if s.far else [-1.0, 1.0]:
			for f: float in [-1.0, 1.0]:
				_slab(s, Vector3(e * 0.24, 0.055, z0 + 0.25), Vector3(0.03, 0.02, 0.56), Color("7a5630"), 0.0, Basis(Vector3.BACK, -e * 0.62) * Basis(Vector3.UP, f * 0.5))
	for e: float in [-1.0, 1.0]:
		for i in 6:
			s.tri(Vector3(0, -0.11, e * l * 0.5), Vector3(pts[i].x, pts[i].y, e * l * 0.5), Vector3(pts[i + 1].x, pts[i + 1].y, e * l * 0.5), Vector3(0, 0, e), Color("b08a3e"), 0.0, Vector3.ZERO)
	return Vector3(0.76, 0.24, l)


## Обшивка тёсом: четыре доски внахлёст, нижний край каждой выступает. Цвет даёт краска детали.
static func _siding(s: Shaped.Soup) -> Vector3:
	const H := 0.15
	for i in 4:
		var y := -0.3 + i * H
		var c := Color("efe9dc") if i % 2 else Color("e6dfd0")
		s.quad(Vector3(-0.6, y - 0.012, 0.042), Vector3(0.6, y - 0.012, 0.042), Vector3(0.6, y + H, 0.012), Vector3(-0.6, y + H, 0.012), Vector3(0, 0.2, 1.0), c, 0.0, Vector3(0, y + H * 0.6, 0.0), 0.12)
		s.quad(Vector3(-0.6, y - 0.012, 0.0), Vector3(0.6, y - 0.012, 0.0), Vector3(0.6, y - 0.012, 0.042), Vector3(-0.6, y - 0.012, 0.042), Vector3.DOWN, c.darkened(0.35), 0.0, Vector3(0, y, 0.02), 0.0)
	return Vector3(1.2, 0.6, 0.3)


## Ряд фронтона со скошенными краями: n - на сколько сотых длины верх уже низа. Кладка ложится ровно под скат, без ступенек.
## Щека слухового окна: треугольник над скатом крыши. Спереди (-z) во всю высоту, к коньку сходит на нет.
static func _cheek(s: Shaped.Soup) -> Vector3:
	for e: float in [-0.5, 0.5]:
		s.quad(Vector3(e, -0.5, -0.5), Vector3(e, 0.5, 0.5), Vector3(e, 0.5, 0.5), Vector3(e, 0.5, -0.5), Vector3(signf(e), 0, 0), WHITE, 30.0, Vector3.ZERO, 0.0)
	return Vector3.ONE


static func _trap(s: Shaped.Soup, n: int) -> Vector3:
	var k := n * 0.0025
	for e: float in [-1.0, 1.0]:
		s.quad(Vector3(-0.5 - k, -0.5, e * 0.5), Vector3(0.5 + k, -0.5, e * 0.5), Vector3(maxf(0.0, 0.5 - k), 0.5, e * 0.5), Vector3(minf(0.0, -0.5 + k), 0.5, e * 0.5), Vector3(0, 0, e), WHITE, 30.0, Vector3.ZERO, 0.0)
	return Vector3.ONE
