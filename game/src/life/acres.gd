class_name Acres
extends RefCounted
## Земля вокруг домов: огороды за дворами, полосы пашни и выгон с изгородью. Участок: [x, z, поворот, ширина, глубина, что].
## Всё лежит по рельефу. Издали - одна плоская сетка на поселение, рядом - грядки, всходы и плетни отдельными кусками.

const NEAR := 95.0  # с этого места видны борозды
const KINDS: Array[String] = ["garden", "field", "pasture"]
const CROP: Array = [[Color("d9b64f"), 0.62], [Color("8fae4a"), 0.36], [Color("6f8f3e"), 0.44], [Color("c9a94e"), 0.55], [Color("7a5636"), 0.0], [Color("9db75c"), 0.30]]  # рожь, капуста, лён, ячмень, пар, горох
const SOIL := Color("6e4d31")
const WOOD := Color("a07447")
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
			if Layout.wet(p.x, p.y, 0.35):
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

	func done() -> ArrayMesh:
		return Quarter._done(v, n, c, uv)


static func _ground(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, G.world.height(x, z) + up, z)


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
			var crop: Array = CROP[(absi(hash([a[0], i])) if kind == 1 else 1) % CROP.size()]
			_sheet(k, a, -float(a[3]) * 0.5 + i * w + (0.35 if n > 1 else 0.0), w - (0.7 if n > 1 else 0.0), SOIL.lerp(crop[0], 0.0 if winter else 0.75), 0.10)
	return k.done()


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
			k.quad(q[0], q[1], q[2], q[3], col, up_)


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
			_ridge(k, f, x, long - (0.6 if kind == 1 else 1.4), inside / rows * 0.40, 0.24, SOIL, 0.0)
			if not winter and float(crop[1]) > 0.0:
				_ridge(k, f, x, long - 1.2, inside / rows * (0.30 if kind == 1 else 0.24), 0.2 + float(crop[1]) * (1.0 if kind == 1 else 0.8), crop[0], 0.10)
	if kind == 0:
		_rails(k, a, true)
	return k.done()


## Гряда или ряд всходов: покатый валик вдоль рельефа, верх чуть неровный.
static func _ridge(k: Ink, f: Transform3D, x: float, long: float, half: float, tall: float, col: Color, wave: float) -> void:
	var n := maxi(2, ceili(long / 2.4))
	var last: Array[Vector3] = []
	for i in n + 1:
		var o := f * Vector3(x, 0, (float(i) / n - 0.5) * long)
		var h := G.world.height(o.x, o.z)
		var up := tall * (1.0 - wave + 2.0 * wave * float(absi(hash([i, x])) % 100) / 100.0)
		var row: Array[Vector3] = []
		for q: Vector2 in [Vector2(-half, 0.02), Vector2(-half * 0.62, up * 0.85), Vector2(half * 0.62, up * 0.85), Vector2(half, 0.02)]:
			row.append(o + f.basis.x * q.x + Vector3(0, h + q.y, 0))
		if not last.is_empty():
			for e in 3:
				var out: Vector3 = (f.basis.x * float([-0.8, 0.0, 0.8][e]) + Vector3(0, float([0.6, 1.0, 0.6][e]), 0)).normalized()
				k.quad(last[e], last[e + 1], row[e], row[e + 1], col * ([0.86, 1.0, 0.92][e] as float), out)
		last = row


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
