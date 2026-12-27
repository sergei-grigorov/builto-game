class_name Acres
extends RefCounted
## Земля вокруг домов: огороды за дворами, полосы пашни и выгон с изгородью. Участок: [x, z, поворот, ширина, глубина, что].
## Всё лежит по рельефу. Издали - одна плоская сетка на поселение, рядом - грядки, всходы и плетни отдельными кусками.

const NEAR := 70.0  # с этого места видны борозды
const KINDS: Array[String] = ["garden", "field", "pasture"]
const CROP: Array = [[Color("d9b64f"), 0.62], [Color("8fae4a"), 0.36], [Color("6f8f3e"), 0.44], [Color("c9a94e"), 0.55], [Color("7a5636"), 0.0], [Color("9db75c"), 0.30]]  # рожь, капуста, лён, ячмень, пар, горох
const SOIL := Color("6e4d31")
const WOOD := Color("a07447")
const LEAF := Color(0.86, 0.86, 0.80)  # всходы темнее колоса
const FURLONGS: Array[int] = [1, 4, 6, 6]  # клиньев пашни по ступеням


## Где лежит земля этого места. Считается в потоке, вслед за улицами.
static func plan(job: Dictionary, streets: Array[Layout.Street], ways: Array, taken: Array[Layout.Spot], rnd: RandomNumberGenerator) -> Array:
	var out := []
	var t := int(job.tier)
	var c := G.flat(job.fire)
	var used: Array = job.used
	var land: Array[Layout.Spot] = []
	var tent: bool = job.style == "tent"
	if not tent:
		for l: Array in job.fresh:
			if (l[4] as String)[0] != "l":
				continue
			var f := Vector2(sin(float(l[3])), cos(float(l[3])))
			var deep := rnd.randf_range(5.0, 7.5) if t < 3 else 4.5
			var o := Layout.spot(Vector2(l[0], l[2]) + f * (Quarter.size_of(Ruins.plain(l[4])).y * 0.5 + 1.8 + deep * 0.5), l[3], Vector2(rnd.randf_range(5.5, 7.4), deep), 0.0)
			if not _fits(o, streets, taken, land, used, 2.2, 0.35):
				continue
			land.append(o)
			out.append(_note(o, 0))
	# Пашня за околицей: клин из нескольких полос, свой у каждой дороги.
	var r := Layout.CORE[t]
	for q in taken:
		r = maxf(r, q.c.distance_to(c))
	var left: int = 0 if tent else FURLONGS[t]
	var green := 1 if t < 3 else 0
	for i in 60:
		if left + green < 1:
			break
		var a := i * 2.39996 + float(job.a0)
		var far := r * rnd.randf_range(0.55, 0.95) + 24.0 + i * 0.9
		var p := c + Vector2.from_angle(a) * far
		var field := left > 0
		var size := Vector2(rnd.randi_range(3, 5) * 7.0, rnd.randf_range(26.0, 36.0)) if field and t > 0 else Vector2(14.0, 20.0) if field else Vector2(20.0, 16.0)
		var o := Layout.spot(p, a + rnd.randf_range(-0.5, 0.5), size, 0.0)
		if not _fits(o, streets, taken, land, used, 4.5, 2.0) or _over(o, ways):
			continue
		land.append(o)
		out.append(_note(o, 1 if field else 2))
		if field:
			left -= 1
		else:
			green -= 1
	return out


static func _note(o: Layout.Spot, kind: int) -> Array:
	return [snappedf(o.c.x, 0.01), snappedf(o.c.y, 0.01), snappedf(o.yaw, 0.001), snappedf(o.h.x * 2.0, 0.1), snappedf(o.h.y * 2.0, 0.1), kind]


static func _over(o: Layout.Spot, ways: Array) -> bool:
	for a: Array in ways:
		for i in range(0, a.size() - 1, 2):
			if o.near(Vector2(a[i], a[i + 1]), 3.0):
				return true
	return false


static func _fits(o: Layout.Spot, streets: Array[Layout.Street], taken: Array[Layout.Spot], land: Array[Layout.Spot], used: Array, tall: float, gap: float) -> bool:
	for q in land:
		if o.cross(q, gap):
			return false
	for s in streets:
		if s.main or s.end > 1.0:
			for i in s.pts.size() - 1:
				for k in 4:
					if o.near(s.pts[i].lerp(s.pts[i + 1], k / 4.0), s.half + 0.6):
						return false
	for u: Array in used:
		if o.near(Vector2(u[0], u[1]), float(u[2])):
			return false
	for q in taken:
		if o.cross(q, gap - 0.3):
			return false
	var lo := 1e9
	var hi := -1e9
	for i in 5:
		for k in 5:
			var p := o.c + o.x * (i - 2) * 0.5 * o.h.x + Vector2(sin(o.yaw), cos(o.yaw)) * (k - 2) * 0.5 * o.h.y
			if Layout.wet(p.x, p.y, 0.35) or Layout.hole(p.x, p.y):
				return false
			var h := G.world.height(p.x, p.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo < tall


static func spot(a: Array) -> Layout.Spot:
	return Layout.spot(Vector2(a[0], a[1]), a[2], Vector2(a[3], a[4]), 0.0)


# --- сетки


class Ink:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var at := Vector3.ZERO

	func tri(a: Vector3, b: Vector3, d: Vector3, col: Color, up: Vector3) -> void:
		for p: Vector3 in [a, b, d]:
			v.append(p - at)
			n.append(up)
			c.append(col)
			uv.append(Vector2.ZERO)

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, up: Vector3) -> void:
		# Лицом туда, куда смотрит up: порядок вершин по часовой стрелке.
		if (d - a).cross(b - a).dot(up) >= 0.0:
			tri(a, b, d, col, up)
			tri(b, e, d, col, up)
		else:
			tri(a, d, b, col, up)
			tri(b, d, e, col, up)

	## Грань с плавным светом: у каждой стороны своя нормаль.
	func soft(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, na: Vector3, nb: Vector3) -> void:
		var face := (d - a).cross(b - a) if not a.is_equal_approx(b) else (d - a).cross(e - a)
		var flip := face.dot(na + nb) < 0.0
		for q: Array in ([[a, na], [d, na], [b, nb], [b, nb], [d, na], [e, nb]] if flip else [[a, na], [b, nb], [d, na], [b, nb], [e, nb], [d, na]]):
			v.append((q[0] as Vector3) - at)
			n.append(q[1])
			c.append(col)
			uv.append(Vector2.ZERO)

	func done() -> ArrayMesh:
		return Quarter._done(v, n, c, uv)


static func _ground(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, G.world.height(x, z) + up, z)


## Вскопанная земля: дёрн на полосах снят так же, как на дорогах, поэтому край у пашни живой, а не по линейке.
static func dig(v: Dictionary, out: PackedFloat32Array, boxes: Array[AABB]) -> void:
	for a: Array in v.get("acres", []):
		var kind := int(a[5])
		if kind == 2:
			continue
		var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
		var strips := maxi(1, roundi(float(a[3]) / 7.0)) if kind == 1 else 1
		var w := float(a[3]) / strips
		var half := w * 0.5 - 0.35
		var y: float = (v.fire as Vector3).y
		var box := AABB(Vector3(a[0], y - 1.0, a[1]), Vector3.ONE)
		for i in strips:
			var x := -float(a[3]) * 0.5 + (i + 0.5) * w
			# Дорожка из кругов скругляет концы, поэтому полоса короче на полширины, а середина чуть гуляет.
			var z := maxf(0.5, float(a[4]) * 0.5 - half * 0.55)
			var last := f * Vector3(x + sway(-z, a), 0, -z)
			for e in 4:
				var to := -z + (e + 1) * z * 0.5
				var p := f * Vector3(x + sway(to, a), 0, to)
				out.append_array([last.x, last.z, p.x, p.z, half * (0.94 + 0.10 * float(absi(hash([x, e])) % 10) / 10.0)])
				box = box.expand(Vector3(p.x, y, p.z))
				last = p
		boxes.append(box.grow(half + 1.0))


## Пахарь ведёт борозду на глаз: ряды плавно гуляют, все вместе.
static func sway(z: float, a: Array) -> float:
	return sin(z * 0.19 + float(a[0])) * 0.30 + sin(z * 0.47 + float(a[1])) * 0.10 if int(a[5]) == 1 else 0.0


## Издали: полосы пашни и огороды ровными лоскутами.
static func flat(list: Array, at: Vector3, winter: bool) -> ArrayMesh:
	var k := Ink.new()
	k.at = at
	for a: Array in list:
		var kind := int(a[5])
		if kind == 2:
			_rails(k, a, false)
			continue
		var n := maxi(1, roundi(float(a[3]) / 7.0)) if kind == 1 else 1
		var w := float(a[3]) / n
		for i in n:
			_sheet(k, a, -float(a[3]) * 0.5 + i * w + (0.35 if n > 1 else 0.0), w - (0.7 if n > 1 else 0.0), SOIL if winter else _tone(a, i, w), 0.05)
	return k.done()


## Цвет лоскута - тот, что глаз собирает с настоящих гряд: иначе на подходе поле разом светлеет. Пашню засевают полосой, огород - по грядке.
static func _tone(a: Array, strip: int, w: float) -> Color:
	var field := int(a[5]) == 1
	var rows := 1 if field else maxi(1, int((w - 1.3) / 1.35))
	var sum := Color(0, 0, 0)
	for j in rows:
		var crop: Array = CROP[absi(hash([a[0], strip if field else j + 7])) % CROP.size()]
		sum += SOIL.lerp(crop[0] * LEAF, (0.65 if field else 0.55) if float(crop[1]) > 0.0 else 0.0)
	sum /= rows
	sum.a = 1.0
	return sum


static func _sheet(k: Ink, a: Array, x: float, w: float, col: Color, up: float) -> void:
	var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
	var rows := maxi(2, ceili(float(a[4]) / 3.0))
	var cols := maxi(1, ceili(w / 3.0))
	for i in cols:
		for j in rows:
			var q: Array[Vector3] = []
			for e: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var p := f * Vector3(x + (i + e.x) * w / cols, 0, (float(j + e.y) / rows - 0.5) * float(a[4]))
				q.append(_ground(p.x, p.z, up))
			var up_ := (q[2] - q[0]).cross(q[1] - q[0]).normalized()
			if up_.y < 0.0:
				up_ = -up_
			# Свет ложится, как на гряды: у них есть бока, и поле, повёрнутое ими к солнцу, светлее ровного.
			k.soft(q[0], q[1], q[2], q[3], col, _slant(up_, f.basis.x, i), _slant(up_, f.basis.x, i + 1))


static func _slant(up: Vector3, side: Vector3, i: int) -> Vector3:
	return (up + side * [-0.55, 0.0, 0.55, 0.0][i % 4]).normalized()


## Рядом: гряды, на них всходы, вокруг огорода плетень.
static func close(a: Array, at: Vector3, winter: bool) -> ArrayMesh:
	var k := Ink.new()
	k.at = at
	var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
	var kind := int(a[5])
	var long := float(a[4])
	if kind == 2:
		return k.done()
	var strips := maxi(1, roundi(float(a[3]) / 7.0)) if kind == 1 else 1
	var w := float(a[3]) / strips
	for i in strips:
		var pitch := 1.15 if kind == 1 else 1.35
		var inside := w - (0.9 if kind == 1 else 1.3)
		var rows := maxi(1, int(inside / pitch))
		for j in rows:
			var crop: Array = CROP[absi(hash([a[0], i if kind == 1 else j + 7])) % CROP.size()]
			var x := -float(a[3]) * 0.5 + i * w + (w - inside) * 0.5 + (j + 0.5) * inside / rows
			_ridge(k, f, a, x, long - (0.8 if kind == 1 else 1.4) - _short(x, kind), inside / rows * 0.46, 0.30, SOIL, 0.14)
			if not winter and float(crop[1]) > 0.0:
				_ridge(k, f, a, x, long - 1.8 - _short(x, kind), inside / rows * (0.27 if kind == 1 else 0.24), 0.2 + float(crop[1]) * (0.62 if kind == 1 else 0.5), crop[0] * LEAF, 0.10)
	if kind == 0:
		_rails(k, a, true)
	return k.done()


## Сами растения, когда стоишь у поля: рожь и ячмень колосьями, остальное кустиками.
static func plants(a: Array, at: Vector3) -> ArrayMesh:
	var k := Ink.new()
	k.at = at
	var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
	var kind := int(a[5])
	var long := float(a[4])
	var strips := maxi(1, roundi(float(a[3]) / 7.0)) if kind == 1 else 1
	var w := float(a[3]) / strips
	for i in strips:
		var inside := w - (0.9 if kind == 1 else 1.3)
		var rows := maxi(1, int(inside / (1.15 if kind == 1 else 1.35)))
		for j in rows:
			var sort := absi(hash([a[0], i if kind == 1 else j + 7])) % CROP.size()
			var crop: Array = CROP[sort]
			if float(crop[1]) <= 0.0:
				continue
			var x := -float(a[3]) * 0.5 + i * w + (w - inside) * 0.5 + (j + 0.5) * inside / rows
			var row := long - 2.1 - _short(x, kind)
			var n := maxi(2, int(row / 0.56))
			for e in n:
				var r := float(absi(hash([x, e])) % 1000) / 1000.0
				var z := (float(e) + 0.5 + (r - 0.5) * 0.4) / n * row - row * 0.5
				var o := f * Vector3(x + sway(z, a) + (r - 0.5) * 0.16, 0, z)
				o.y = G.world.height(o.x, o.z) + 0.16
				var tall := (0.2 + float(crop[1])) * (0.88 + 0.26 * r)
				if sort in [0, 3]:
					_ears(k, o, tall, crop[0], r)
				else:
					_bush(k, o, tall * 0.62, crop[0], r)
	return k.done()


## Куст ржи: три стебля с тяжёлыми колосьями.
static func _ears(k: Ink, o: Vector3, tall: float, col: Color, r: float) -> void:
	for i in 3:
		var a := i * 2.094 + r * 6.28
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var root := o + d * 0.05
		var neck := o + d * 0.15 + Vector3(0, tall * 0.72, 0)
		var tip := o + d * 0.24 + Vector3(0, tall * 1.18, 0)
		var stem := Color(0.60, 0.66, 0.30)
		k.soft(root - side * 0.022, root + side * 0.022, neck - side * 0.014, neck + side * 0.014, stem, d, d)
		k.soft(root + side * 0.022, root - side * 0.022, neck + side * 0.014, neck - side * 0.014, stem, -d, -d)
		var mid := neck.lerp(tip, 0.42)
		var ring: Array[Vector3] = [d * 0.052, side * 0.052, -d * 0.052, -side * 0.052]
		for e in 4:
			var u := ring[e]
			var v := ring[(e + 1) % 4]
			var nu := (u.normalized() + Vector3(0, 0.25, 0)).normalized()
			var nv := (v.normalized() + Vector3(0, 0.25, 0)).normalized()
			k.soft(neck, neck, mid + u, mid + v, col, nu, nv)
			k.soft(mid + u, mid + v, tip, tip, col * Color(1.08, 1.06, 1.0), nu, nv)


## Пухлый кустик: капуста, горох, лён.
static func _bush(k: Ink, o: Vector3, tall: float, col: Color, r: float) -> void:
	var fat := tall * 0.62
	var shade := col * (0.90 + 0.22 * r)
	shade.a = 1.0
	var rings: Array = [[0.0, 0.62], [0.42, 1.0], [0.82, 0.68], [1.0, 0.0]]
	for i in 3:
		for e in 6:
			var c0 := Vector3(cos(e * PI / 3.0 + r * 6.0), 0, sin(e * PI / 3.0 + r * 6.0))
			var c1 := Vector3(cos((e + 1) * PI / 3.0 + r * 6.0), 0, sin((e + 1) * PI / 3.0 + r * 6.0))
			var lo: Array = rings[i]
			var hi: Array = rings[i + 1]
			var up := Vector3(0, float(lo[0]) * 1.1, 0)
			k.soft(o + c0 * fat * float(lo[1]) + Vector3(0, tall * float(lo[0]), 0), o + c1 * fat * float(lo[1]) + Vector3(0, tall * float(lo[0]), 0),
				o + c0 * fat * float(hi[1]) + Vector3(0, tall * float(hi[0]), 0), o + c1 * fat * float(hi[1]) + Vector3(0, tall * float(hi[0]), 0),
				shade * (Color(0.84, 0.84, 0.84) if i == 0 else Color.WHITE), (c0 + up).normalized(), (c1 + up).normalized())


## Гряда или ряд всходов: пухлый валик вдоль рельефа с круглым верхом. bump - на сколько он бугрится: земля
## комьями, всходы кустиками, и видно, что это посев, а не доска.
static func _short(x: float, kind: int) -> float:
	return float(absi(hash(snappedf(x, 0.01))) % 100) / 100.0 * (1.3 if kind == 1 else 0.3)  # ряды кончаются не по нитке


static func _ridge(k: Ink, f: Transform3D, a: Array, x: float, long: float, half: float, tall: float, col: Color, bump: float) -> void:
	var step := 0.62 if bump > 0.2 else 1.1
	var n := maxi(4, ceili(long / step))
	var last: Array[Vector3] = []
	var lean: Array[Vector3] = []
	for i in n + 1:
		var z := (float(i) / n - 0.5) * long
		var r := float(absi(hash([i, x])) % 100) / 100.0
		var o := f * Vector3(x + sway(z, a) + (r - 0.5) * half * 0.25, 0, z)
		var h := G.world.height(o.x, o.z)
		var end := 0.0 if i == 0 or i == n else 1.0  # к концам гряда сходит на нет
		var up := tall * (1.0 - bump * (0.75 if i % 2 == 1 else 0.0) - bump * 0.35 * r) * lerpf(0.12, 1.0, end)
		var fat := half * (1.0 - bump * (0.40 if i % 2 == 1 else 0.0)) * lerpf(0.55, 1.0, end)
		var row: Array[Vector3] = []
		var out: Array[Vector3] = []
		for e in 5:
			var t := PI * (1.0 - e / 4.0)
			row.append(o + f.basis.x * cos(t) * fat + Vector3(0, h - 0.12 + sin(t) * (up + 0.12), 0))
			out.append((f.basis.x * cos(t) * 0.8 + Vector3(0, 0.35 + sin(t), 0)).normalized())
		if not last.is_empty():
			var shade := col * (0.90 + 0.18 * r)
			shade.a = 1.0
			for e in 4:
				k.soft(last[e], last[e + 1], row[e], row[e + 1], shade * Color(0.80, 0.80, 0.80) if e in [0, 3] else shade, lean[e], lean[e + 1])
		last = row
		lean = out


## Изгородь по краю: столбики и две жерди, у огорода плетень пониже. Со стороны дома проход.
static func _rails(k: Ink, a: Array, garden: bool) -> void:
	var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
	var tall := 0.85 if garden else 1.15
	for s: Array in fence(a):
		var p: Vector3 = f * Vector3(s[0], 0, s[1])
		var q: Vector3 = f * Vector3(s[2], 0, s[3])
		var n := maxi(1, roundi(p.distance_to(q) / 2.4))
		var x := (q - p).normalized()
		var side := x.cross(Vector3.UP)
		for i in n + 1:
			var o := p.lerp(q, float(i) / n)
			_post(k, _ground(o.x, o.z, -0.2), x, side, tall + 0.3)
			if i == n:
				break
			var e := p.lerp(q, float(i + 1) / n)
			for h: float in ([0.22, 0.44, 0.66] if garden else [0.5, 0.95]):
				var b := _ground(o.x, o.z, h)
				var d := _ground(e.x, e.z, h + 0.02)
				var thick := 0.075 if garden else 0.06
				for z: float in [-1.0, 1.0]:
					k.quad(b + side * z * 0.05 + Vector3(0, -thick, 0), d + side * z * 0.05 + Vector3(0, -thick, 0), b + side * z * 0.03 + Vector3(0, thick, 0), d + side * z * 0.03 + Vector3(0, thick, 0), WOOD * (0.94 if h > 0.3 else 0.82), (side * z + Vector3(0, 0.35, 0)).normalized())


static func _post(k: Ink, o: Vector3, x: Vector3, z: Vector3, tall: float) -> void:
	for q: Array in [[x, z], [-x, z], [z, x], [-z, x]]:
		var out: Vector3 = q[0]
		var w: Vector3 = q[1]
		k.quad(o + out * 0.07 - w * 0.07, o + out * 0.07 + w * 0.07, o + out * 0.055 - w * 0.055 + Vector3(0, tall, 0), o + out * 0.055 + w * 0.055 + Vector3(0, tall, 0), WOOD * 0.8, out)
	k.quad(o + Vector3(0, tall, 0) - x * 0.055 - z * 0.055, o + Vector3(0, tall, 0) + x * 0.055 - z * 0.055, o + Vector3(0, tall, 0) - x * 0.055 + z * 0.055, o + Vector3(0, tall, 0) + x * 0.055 + z * 0.055, WOOD * 1.1, Vector3.UP)


## Стороны изгороди в осях участка: [x0, z0, x1, z1]. К дому (-z) открыто, у выгона - ворота.
static func fence(a: Array) -> Array:
	var w := float(a[3]) * 0.5
	var d := float(a[4]) * 0.5
	if int(a[5]) == 1:
		return []
	var out := [[-w, d, w, d], [-w, -d, -w, d], [w, -d, w, d]]
	if int(a[5]) == 2:
		out.append([-w, -d, -1.6, -d])
		out.append([1.6, -d, w, -d])
	return out


## Преграда для игрока там же, где изгородь.
static func bars(a: Array) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = G.LAYER_WARD
	b.collision_mask = 0
	for s: Array in fence(a):
		var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
		var p: Vector3 = f * Vector3(s[0], 0, s[1])
		var q: Vector3 = f * Vector3(s[2], 0, s[3])
		var n := maxi(1, ceili(p.distance_to(q) / 4.0))
		for i in n:
			var u := p.lerp(q, float(i) / n)
			var w := p.lerp(q, float(i + 1) / n)
			u.y = G.world.height(u.x, u.z)
			w.y = G.world.height(w.x, w.z)
			var c := CollisionShape3D.new()
			var x := BoxShape3D.new()
			x.size = Vector3(u.distance_to(w), 1.0, 0.16)
			c.shape = x
			var ax := (w - u).normalized()
			var z := ax.cross(Vector3.UP).normalized()
			c.transform = Transform3D(Basis(ax, z.cross(ax), z), (u + w) * 0.5 + Vector3(0, 0.35, 0))
			b.add_child(c)
	return b
