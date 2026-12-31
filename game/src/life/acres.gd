class_name Acres
extends RefCounted
## Земля вокруг домов: огороды за дворами, полосы пашни и выгон с изгородью. Участок: [x, z, поворот, ширина, глубина, что].
## Всё лежит по рельефу. Издали - ровный лоскут на участок, рядом - вскопанные грядки, посев кусками поля и плетни.

const NEAR := 70.0  # с этого места видны борозды
const KINDS: Array[String] = ["garden", "field", "pasture"]
const CROP: Array = [[Color("d9b64f"), 0.62], [Color("8fae4a"), 0.36], [Color("6f8f3e"), 0.44], [Color("c9a94e"), 0.55], [Color("7a5636"), 0.0], [Color("9db75c"), 0.30]]  # рожь, капуста, лён, ячмень, пар, горох
const SOIL := Color("6e4d31")
const TILLED := Color(0.43, 0.415, 0.405)  # вскопанная земля чуть темнее и сырее нетронутой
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


## Огород это или пашня.
static func tilled(v: Dictionary, p: Vector3) -> bool:
	return v.get("acres", []).any(func(a: Array) -> bool: return int(a[5]) != 2 and spot(a).near(Vector2(p.x, p.z), 0.05))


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

	## Грань как есть: свои точки, нормали и цвета, лицом по часовой стрелке. back - видна и с изнанки, теми же точками.
	func put(p: Array[Vector3], up: Array[Vector3], col: Array[Color], back := false) -> void:
		for i: int in [0, 1, 2, 0, 2, 1] if back else [0, 1, 2]:
			v.append(p[i] - at)
			n.append(up[i])
			c.append(col[i])
			uv.append(Vector2.ZERO)

	## Одно и то же от подробного к простому в одной сетке: ступень движок берёт сам, по величине на экране, и лишнего вызова это не стоит.
	## Точки чужих ступеней видеочип не считает.
	static func ladder(all: Array[Ink], sizes: Array[float]) -> ArrayMesh:
		var out := ArrayMesh.new()
		var v_ := PackedVector3Array()
		var n_ := PackedVector3Array()
		var c_ := PackedColorArray()
		var near := PackedInt32Array()
		var lods := {}
		for i in all.size():
			if all[i].v.is_empty():
				return out
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = all[i].v
			a[Mesh.ARRAY_NORMAL] = all[i].n
			a[Mesh.ARRAY_COLOR] = all[i].c
			var st := SurfaceTool.new()
			st.create_from_arrays(a)
			st.index()
			var b := st.commit_to_arrays()
			var idx: PackedInt32Array = b[Mesh.ARRAY_INDEX]
			if i > 0 and idx.size() >= near.size():
				continue  # не проще ближней: такую ступень движок не берёт
			for e in idx.size():
				idx[e] += v_.size()
			v_.append_array(b[Mesh.ARRAY_VERTEX])
			n_.append_array(b[Mesh.ARRAY_NORMAL])
			c_.append_array(b[Mesh.ARRAY_COLOR])
			if i == 0:
				near = idx
			else:
				lods[sizes[i - 1]] = idx
		var uv_ := PackedVector2Array()
		uv_.resize(v_.size())
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v_
		arr[Mesh.ARRAY_NORMAL] = n_
		arr[Mesh.ARRAY_COLOR] = c_
		arr[Mesh.ARRAY_TEX_UV] = uv_
		arr[Mesh.ARRAY_INDEX] = near
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
		return out

	## Вскопанная земля для краски "bare:fine": цвет - оттенок породы (0,5 - как нарисована), в CUSTOM1 точка стоит на своём месте.
	func earth() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA8_UNORM)
		for i in v.size():
			st.set_custom(1, Color(0.0, 0.5, 0.0, 0.0))
			st.set_normal(n[i])
			st.set_color(c[i])
			st.set_uv(Vector2.ZERO)
			st.add_vertex(v[i])
		st.index()
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, null, "", Bumps.NEW)
		var m := Shaped.steps(im)
		G.note(m, "soil", true)
		return m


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


## Рядом: гряды. Их красит та же краска, что и землю вокруг, комьями и вмятинами.
static func soil(a: Array, at: Vector3) -> ArrayMesh:
	var k := Ink.new()
	k.at = at
	var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
	for q: Array in _rows(a):
		_ridge(k, f, a, q[0], float(a[4]) - (0.8 if int(a[5]) == 1 else 1.4) - _short(q[0], int(a[5])), float(q[2]) * 0.46, 0.30, TILLED, 0.14)
	return k.earth()


## Плетень вокруг огорода.
static func hedge(a: Array, at: Vector3) -> ArrayMesh:
	var k := Ink.new()
	k.at = at
	if int(a[5]) == 0:
		_rails(k, a, true)
	return k.done()


## Ряды участка: [где поперёк, что посеяно, шаг между рядами, клин]. Пашню засевают полосой, огород - грядами вразнобой.
static func _rows(a: Array, only := -1) -> Array:
	var out := []
	var field := int(a[5]) == 1
	var strips := maxi(1, roundi(float(a[3]) / 7.0)) if field else 1
	var w := float(a[3]) / strips
	var inside := w - (0.9 if field else 1.3)
	var rows := maxi(1, int(inside / (1.15 if field else 1.35)))
	for i in strips:
		for j in rows:
			if only < 0 or i == only:
				out.append([-float(a[3]) * 0.5 + i * w + (w - inside) * 0.5 + (j + 0.5) * inside / rows, absi(hash([a[0], i if field else j + 7])) % CROP.size(), inside / rows, i])
	return out


const CUT := 12.0  # кусок поля вдоль ряда, м
const FEET := 9.5  # до середины куска ближе - растения гуще и подробнее
const THICKET := 0.0125  # с какой погрешности посев - сплошная зелень: на телефоне это метров с девяти


## Посев кусками: [клин, от, до] - доли ряда. Поле одной сеткой стояло бы в полной подробности целиком, лишь бы подойти к краю.
static func patches(a: Array) -> Array:
	var out := []
	if int(a[5]) == 2:
		return out
	var n := maxi(1, ceili(float(a[4]) / CUT))
	for i in maxi(1, roundi(float(a[3]) / 7.0)) if int(a[5]) == 1 else 1:
		if _rows(a, i).all(func(q: Array) -> bool: return float(CROP[q[1]][1]) <= 0.0):
			continue  # пар
		for j in n:
			out.append([i, float(j) / n, float(j + 1) / n])
	return out


## Середина куска поперёк и вдоль участка до середины участка: на столько дальше его надо видеть, см. Quarter._till.
static func off(a: Array, q: Array) -> float:
	var strips := maxi(1, roundi(float(a[3]) / 7.0)) if int(a[5]) == 1 else 1
	return Vector2(((float(q[0]) + 0.5) / strips - 0.5) * float(a[3]), ((float(q[1]) + float(q[2])) * 0.5 - 0.5) * float(a[4])).length()


## Кусок посева: рядом кусты и колосья, дальше - одна густая зелень с рваным верхом.
static func crop(a: Array, q: Array, at: Vector3) -> ArrayMesh:
	var all: Array[Ink] = []
	for step: int in [1, 2]:
		var k := Ink.new()
		k.at = at
		_sow(k, a, q, step)
		all.append(k)
	return Ink.ladder(all, [THICKET])


## То, чего в нём не хватает у самых ног: тонкие стебли между кустами, листья и кочаны. Прибавка, а не замена: ничего не меняется на глазах.
static func plants(a: Array, q: Array, at: Vector3) -> ArrayMesh:
	var k := Ink.new()
	k.at = at
	_sow(k, a, q, 0)
	return k.done()


## step: 0 - прибавка у ног, 1 - посев, 2 - он же издали.
static func _sow(k: Ink, a: Array, q: Array, step: int) -> void:
	var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], 0, a[1]))
	var field := int(a[5]) == 1
	for row: Array in _rows(a, q[0]):
		var x: float = row[0]
		var sort: int = row[1]
		var tall: float = CROP[sort][1]
		if tall <= 0.0:
			continue
		var col: Color = CROP[sort][0]
		var long := float(a[4]) - 2.1 - _short(x, int(a[5]))
		var from := (float(q[1]) - 0.5) * long
		var to := (float(q[2]) - 0.5) * long
		var half := float(row[2]) * (0.27 if field else 0.24)
		var grain := sort in [0, 3]
		if step > 0:
			# Зелень между кустами: рядом низкая и тёмная, чтобы её закрывали сами растения, издали - в полный рост.
			var high := (0.36 if step == 1 else 1.0) * (0.16 + tall * (0.92 if grain else 0.62))
			_mass(k, f, a, x, Vector2(from, to), Vector2(q[1], 1.0 - float(q[2])), 1.9 if step == 1 else 0.64, half * (0.85 if step == 1 else 1.10), high, col * LEAF * (0.64 if step == 1 else 1.0))
		if step == 2:
			continue
		var gap: float = 0.56 if sort == 1 else 0.36 if step == 0 and sort != 2 else 0.52
		var n := maxi(1, int((to - from) / gap))
		for e in n:
			var z := lerpf(from, to, (float(e) + 0.5) / n)
			var r := float(absi(hash([snappedf(x, 0.01), snappedf(z, 0.01)])) % 1000) / 1000.0
			z += (r - 0.5) * gap * 0.5
			var wide := 0.10 * (fposmod(r * 7.31, 1.0) - 0.5)
			if step == 0 and sort != 1:
				# Между кустами, а у колосьев и с другого края ряда.
				z += 0.26
				wide = -wide - (0.0 if sort == 2 else 0.13 if e % 2 == 1 else -0.13)
				r = fposmod(r + 0.37, 1.0)
			elif sort != 1 and sort != 2:
				wide += 0.11 if e % 2 == 1 else -0.11
			if z > to:
				continue
			var o := f * Vector3(x + sway(z, a) + wide, 0, z)
			o.y = G.world.height(o.x, o.z) + 0.16
			var up := (0.2 + tall) * (0.88 + 0.26 * r)
			match sort:
				0, 3:
					_tuft(k, o, up * 0.92, Color(0.70, 0.68, 0.32), r, 3 + int(step == 0), 0.075 if step == 1 else 0.045)
					_ear(k, o, up, col, r, step == 0)
				1:
					_cabbage(k, o + Vector3(0, 0.10, 0), up * 0.60, col, r, step == 0)
				2:
					_pea(k, o, up * 0.72, col, r, step == 0)
				_:
					_tuft(k, o, up * 1.02, col, r, 3 + 2 * int(step == 0), 0.075 if step == 1 else 0.045)
					_bloom(k, o, up, r)


## Густая зелень вдоль ряда: низкий вал с рваным верхом, тёмный у земли. reach - откуда и докуда, ends - ноль у конца ряда: там она сходит
## на нет, а на стыке кусков обрывается вровень с соседним.
static func _mass(k: Ink, f: Transform3D, a: Array, x: float, reach: Vector2, ends: Vector2, pitch: float, half: float, tall: float, col: Color) -> void:
	var n := maxi(2, ceili((reach.y - reach.x) / pitch))
	var last: Array[Vector3] = []
	var lean: Array[Vector3] = []
	var tone: Array[Color] = []
	for i in n + 1:
		var z := lerpf(reach.x, reach.y, float(i) / n)
		var o := f * Vector3(x + sway(z, a), 0, z)
		var h := G.world.height(o.x, o.z) + 0.12
		var shut := i == 0 and ends.x < 0.001 or i == n and ends.y < 0.001
		var p: Array[Vector3] = []
		var up: Array[Vector3] = []
		var c: Array[Color] = []
		for e in 4:
			var r := float(absi(hash([roundi(z * 40.0), roundi(x * 40.0), e])) % 100) / 100.0
			var side := -1.0 if e < 2 else 1.0
			var top := e in [1, 2]
			var crest := (i + e) % 2 == 0  # макушки то слева, то справа: ровный вал выглядел доской
			p.append(o + f.basis.x * side * half * ((0.70 if crest else 0.34) + 0.15 * r if top else 0.95 + 0.25 * r) * (0.5 if shut else 1.0) + Vector3(0, h - o.y + ((0.05 if shut else tall * ((0.82 if crest else 0.60) + 0.18 * r)) if top else -0.14), 0))
			up.append((f.basis.x * side * (0.45 if top else 0.85) + Vector3(0, 1.0 if top else 0.45, 0)).normalized())
			var t := col * ((1.02 if crest else 0.74) + 0.14 * r if top else 0.56)
			t.a = 1.0
			c.append(t)
		if not last.is_empty():
			for e in 3:
				var flip := (last[e + 1] - last[e]).cross(p[e] - last[e]).dot(up[e] + lean[e + 1]) > 0.0
				for w: Array in [[[last[e], last[e + 1], p[e]], [lean[e], lean[e + 1], up[e]], [tone[e], tone[e + 1], c[e]]], [[last[e + 1], p[e + 1], p[e]], [lean[e + 1], up[e + 1], up[e]], [tone[e + 1], c[e + 1], c[e]]]]:
					for g: int in [0, 2, 1] if flip else [0, 1, 2]:
						k.v.append((w[0][g] as Vector3) - k.at)
						k.n.append(w[1][g])
						k.c.append(w[2][g])
						k.uv.append(Vector2.ZERO)
		last = p
		lean = up
		tone = c


## Пучок узких листьев веером: у корня темно, концы светлые.
static func _tuft(k: Ink, o: Vector3, tall: float, col: Color, r: float, n: int, wide: float) -> void:
	var up := Vector3.UP
	for i in n:
		var q := fposmod(r * 5.3 + i * 0.618, 1.0)
		var a := (i + q * 0.6) * TAU / n + r * 9.0
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x) * wide
		var root := o + d * 0.05
		var tip := col * (0.90 + 0.22 * q)
		var low := col * 0.52
		tip.a = 1.0
		low.a = 1.0
		k.put([root - side, root + side, o + d * tall * (0.16 + 0.24 * q) + Vector3(0, tall * (0.62 + 0.30 * q), 0)], [(up + d * 0.4).normalized(), (up + d * 0.4).normalized(), up], [low, low, tip], true)


## Тяжёлый колос, вблизи со стеблем.
static func _ear(k: Ink, o: Vector3, tall: float, col: Color, r: float, stalk: bool) -> void:
	var a := r * 43.0
	var d := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-d.z, 0, d.x)
	var neck := o + d * tall * 0.14 + Vector3(0, tall * 0.70, 0)
	var tip := o + d * tall * 0.26 + Vector3(0, tall * 1.16, 0)
	var fat := 0.055 if stalk else 0.068
	var up := Vector3.UP
	var low := col * 0.80
	low.a = 1.0
	var mid := neck.lerp(tip, 0.36)
	for e in 3:
		var u := Vector3(cos(a + e * TAU / 3.0), 0.12, sin(a + e * TAU / 3.0))
		var w := Vector3(cos(a + (e + 1) * TAU / 3.0), 0.12, sin(a + (e + 1) * TAU / 3.0))
		k.put([mid + u * fat, tip, mid + w * fat], [u, up, w], [col, col, col])
		k.put([mid + u * fat, mid + w * fat, neck], [u, w, -d], [col, col, low])
	if stalk:
		var stem := Color(0.62, 0.64, 0.30)
		k.put([o - side * 0.024, o + side * 0.024, neck], [up, up, up], [stem * Color(0.6, 0.6, 0.6), stem * Color(0.6, 0.6, 0.6), stem], true)


## Цветок льна: два голубых лепестка бабочкой.
static func _bloom(k: Ink, o: Vector3, tall: float, r: float) -> void:
	var a := r * 43.0
	var d := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-d.z, 0, d.x)
	var top := o + d * tall * (0.12 + 0.20 * fposmod(r * 3.1, 1.0)) + Vector3(0, tall * (0.84 + 0.20 * fposmod(r * 5.7, 1.0)), 0)
	var s := 0.070
	var lift := Vector3(0, s * 0.45, 0)
	var blue := Color("86a6e6")
	var deep := Color("5d7cc4")
	for e: float in [1.0, -1.0]:
		k.put([top + d * s * e + lift, top + side * s * e + lift, top], [Vector3.UP, Vector3.UP, Vector3.UP], [blue, blue, deep], true)


## Горох: ярус широких листьев вокруг стебля; вблизи между кустами - молодые, эти стоят торчком.
static func _pea(k: Ink, o: Vector3, tall: float, col: Color, r: float, young: bool) -> void:
	const N := 5
	var turn := r * TAU
	var deep := col * 0.62
	deep.a = 1.0
	var t := float(young)
	var leaf := col * (0.92 + 0.2 * r + 0.14 * t)
	leaf.a = 1.0
	var tip := leaf.lerp(Color(0.72, 0.82, 0.46), 0.35)
	var root := o + Vector3(0, tall * (0.10 + 0.20 * t), 0)
	var s := tall * (1.0 - 0.18 * t)
	for i in N:
		var m := turn + i * TAU / N + 0.3 * sin(i * 2.7 + r * 9.0)
		var d := Vector3(cos(m), 0, sin(m))
		var side := Vector3(-d.z, 0, d.x)
		var h := root + d * s * 0.48 + Vector3(0, tall * (0.46 + 0.16 * t), 0)
		_leaf(k, root, h + side * s * 0.30, h - side * s * 0.30, root + d * s * (0.86 + 0.12 * sin(i * 1.9 + r * 5.0)) + Vector3(0, tall * (0.36 + 0.20 * t), 0), (Vector3.UP + side * 0.45 - d * 0.2).normalized(), (Vector3.UP - side * 0.45 - d * 0.2).normalized(), d, deep, leaf, tip)


## Лист: от корня вверх, край отогнут наружу и вниз. Плечи у кончика скругляют его: из двух граней выходил ромб с острыми углами.
static func _leaf(k: Ink, root: Vector3, l: Vector3, g: Vector3, end: Vector3, nl: Vector3, ng: Vector3, d: Vector3, deep: Color, leaf: Color, tip: Color) -> void:
	var mid := (l + g) * 0.5
	var out := (end - mid) * 0.66 + Vector3(0, (mid.y - end.y) * 0.22 + mid.distance_to(end) * 0.06, 0)
	var ll := mid + (l - mid) * 0.74 + out
	var gg := mid + (g - mid) * 0.74 + out
	var brim := leaf.lerp(tip, 0.6)
	var nll := (nl.normalized() + d * 0.45).normalized()
	var ngg := (ng.normalized() + d * 0.45).normalized()
	# У корня лист узкий, самый широкий посередине.
	_face(k, [root, l, g], [Vector3.UP, nl, ng], [deep, leaf, leaf])
	_face(k, [l, g, ll], [nl, ng, nll], [leaf, leaf, brim])
	_face(k, [g, ll, gg], [ng, nll, ngg], [leaf, brim, brim])
	_face(k, [ll, gg, end], [nll, ngg, d + Vector3.UP * 0.6], [brim, brim, tip])


## Грань с мягким светом: у каждого угла своя нормаль и свой цвет.
static func _face(k: Ink, p: Array[Vector3], n: Array[Vector3], c: Array[Color]) -> void:
	var flip := (p[1] - p[0]).cross(p[2] - p[0]).dot(n[0] + n[1] + n[2]) > 0.0
	for i: int in ([0, 2, 1] if flip else [0, 1, 2]):
		k.v.append(p[i] - k.at)
		k.n.append(n[i].normalized())
		k.c.append(c[i])
		k.uv.append(Vector2.ZERO)


## Кочан: светлая макушка и тёмный обод листьев; вблизи поверх них - круглая головка и сами листья с отогнутыми краями.
static func _cabbage(k: Ink, o: Vector3, s: float, col: Color, r: float, leaves: bool) -> void:
	const N := 6
	var tone := 0.92 + 0.16 * r
	var pale := col.lerp(Color(0.86, 0.93, 0.62), 0.55) * tone
	var leaf := col.lerp(Color(0.36, 0.60, 0.30), 0.45) * tone
	var deep := leaf * 0.62
	var tip := leaf.lerp(Color(0.80, 0.90, 0.60), 0.35)
	pale.a = 1.0
	leaf.a = 1.0
	deep.a = 1.0
	tip.a = 1.0
	var c := o + Vector3(0, s * 0.44, 0)
	var turn := r * TAU
	var top := c + Vector3(0, s * 0.46, 0)
	var up := Vector3(0, 0.9, 0)
	if not leaves:
		for i in 5:
			var u := Vector3(cos(turn + i * TAU / 5.0), 0, sin(turn + i * TAU / 5.0))
			var v := Vector3(cos(turn + (i + 1) * TAU / 5.0), 0, sin(turn + (i + 1) * TAU / 5.0))
			_face(k, [o + u * s * 0.72 - Vector3(0, 0.05, 0), o + v * s * 0.72 - Vector3(0, 0.05, 0), top - Vector3(0, s * 0.06, 0)], [u + up, v + up, Vector3.UP], [leaf, leaf, pale])
		return
	for i in N:
		var a := turn + i * TAU / N
		var b := turn + (i + 1) * TAU / N
		var u := Vector3(cos(a), 0, sin(a))
		var v := Vector3(cos(b), 0, sin(b))
		var lo_u := c + u * s * 0.50 + Vector3(0, -s * 0.06, 0)
		var lo_v := c + v * s * 0.50 + Vector3(0, -s * 0.06, 0)
		var hi_u := c + u * s * 0.34 + Vector3(0, s * 0.33, 0)
		var hi_v := c + v * s * 0.34 + Vector3(0, s * 0.33, 0)
		_face(k, [lo_u, lo_v, hi_u], [u, v, u + up], [leaf, leaf, pale])
		_face(k, [lo_v, hi_v, hi_u], [v, v + up, u + up], [leaf, pale, pale])
		_face(k, [hi_u, hi_v, top], [u + up, v + up, Vector3.UP], [pale, pale, pale])
		var m := a + 0.45 + 0.25 * sin(i * 2.7 + r * 9.0)
		var d := Vector3(cos(m), 0, sin(m))
		var side := Vector3(-d.z, 0, d.x)
		var h := o + d * s * 0.74 + Vector3(0, s * 0.40, 0)
		_leaf(k, o + d * s * 0.22, h + side * s * 0.44, h - side * s * 0.44, o + d * s * (1.02 + 0.14 * sin(i * 1.9 + r * 5.0)) + Vector3(0, s * 0.18, 0), up - d * 0.1 + side * 0.4, up - d * 0.1 - side * 0.4, d, deep, leaf, tip)


## Гряда: пухлый валик вдоль рельефа с круглым верхом. bump - на сколько он бугрится комьями.
static func _short(x: float, kind: int) -> float:
	return float(absi(hash(snappedf(x, 0.01))) % 100) / 100.0 * (1.3 if kind == 1 else 0.3)  # ряды кончаются не по нитке


const FOOT := 0.34  # голая земля у ног нарисована ниже своей высоты на полторы ладони: подошва гряды глубже
const SLOPE := 0.55  # длина ската на конце


static func _ridge(k: Ink, f: Transform3D, a: Array, x: float, long: float, half: float, tall: float, col: Color, bump: float) -> void:
	const ROUND: Array[Vector2] = [Vector2(-1.0, -1.0), Vector2(-0.84, 0.42), Vector2(-0.46, 0.86), Vector2(0.0, 1.0), Vector2(0.46, 0.86), Vector2(0.84, 0.42), Vector2(1.0, -1.0)]  # поперёк: доля ширины и высоты
	var n := maxi(4, ceili(long / 1.3))
	var last: Array[Vector3] = []
	var lean: Array[Vector3] = []
	for i in n + 1:
		# Конец гряды - короткий скат, который уходит в землю целиком: ни торца, ни пустого низа.
		var z := (float(i) / n - 0.5) * long if i == 0 or i == n else lerpf(-long * 0.5 + SLOPE, long * 0.5 - SLOPE, float(i - 1) / (n - 2))
		var r := float(absi(hash([i, x])) % 100) / 100.0
		var o := f * Vector3(x + sway(z, a) + (r - 0.5) * half * 0.25, 0, z)
		var h := G.world.height(o.x, o.z)
		var end := i == 0 or i == n
		var up := -FOOT if end else tall * (1.0 - bump * (0.75 if i % 2 == 1 else 0.0) - bump * 0.35 * r)
		var fat := half * (1.0 - bump * (0.40 if i % 2 == 1 else 0.0)) * (0.7 if end else 1.0)
		var row: Array[Vector3] = []
		var out: Array[Vector3] = []
		for e in ROUND.size():
			var q := ROUND[e]
			row.append(o + f.basis.x * q.x * fat + Vector3(0, h + (-FOOT if q.y < 0.0 else up * q.y if not end else -FOOT), 0))
			out.append((f.basis.x * q.x * 1.15 + Vector3(0, 0.40 if q.y < 0.0 else 0.35 + q.y, 0)).normalized())
		if not last.is_empty():
			var shade := col * (0.90 + 0.18 * r)
			shade.a = 1.0
			for e in ROUND.size() - 1:
				var low := e == 0 or e == ROUND.size() - 2
				k.soft(last[e], last[e + 1], row[e], row[e + 1], shade * Color(0.84, 0.84, 0.84) if low else shade, lean[e], lean[e + 1])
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
