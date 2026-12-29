class_name Cords
## Верёвка на связанных запястьях: витки по коже вокруг обеих рук, перехват между ними и узел с двумя концами. Одно правило и для рук
## игрока, и для жителей. Рука здесь - ось: точка и направление от пальцев к локтю.

const ROPE := Color("c8a878")
const STEPS := 28  # точек на виток
const SIDES := 7


## Толщина руки на расстоянии s от её начала. r - число или замеры через PITCH, см. girth.
static func thick(r: Variant, s: float) -> float:
	if r is float:
		return r
	var k := clampf((s - START) / PITCH, 0.0, r.size() - 1.0)
	var i := mini(int(k), r.size() - 2)
	return lerpf(r[i], r[i + 1], k - i)


## Середина верёвки в сторону v от точки p на оси руки: чуть вдавлена в кожу.
static func _rim(p: Vector3, axis: Vector3, v: Vector3, s: float, r: Variant, rope: float) -> Vector3:
	var along := v.dot(axis)
	var out := maxf((v - axis * along).length(), 0.3)
	var t := 0.0
	for k in 4:
		t = (thick(r, s + t * along) + rope * 0.92) / out
	return p + v * t


## Середина верёвки, точка за точкой. a и b - руки, r - толщина запястья: число или замеры вдоль руки, from - откуда по руке начинать, n - сколько витков, rope - полутолщина верёвки.
static func winds(a: Vector3, da: Vector3, b: Vector3, db: Vector3, r: Variant, from: float, n: int, rope: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var m := (da + db).normalized()
	for i in n * STEPS + 1:
		var s := from + rope * 2.0 * float(i) / STEPS
		var p := a + da * s
		var q := b + db * s
		var x := ((p - q) - m * (p - q).dot(m)).normalized()
		var y := m.cross(x)
		# Обход по двум дугам и двум прямым: у каждой руки верёвка лежит на коже, между руками натянута. Руки сходятся углом, и виток
		# режет каждую наискось: сколько от оси до кожи, считают в эту самую сторону.
		var arc := PI * (thick(r, s) + rope * 0.92)
		var gap := (p - q).length()
		var u := fposmod(float(i) / STEPS, 1.0) * (arc * 2.0 + gap * 2.0)
		var o := Vector3.ZERO
		if u < arc:
			var t := PI * 0.5 - u / arc * PI
			o = _rim(p, da, x * cos(t) + y * sin(t), s, r, rope)
		elif u < arc + gap:
			o = _rim(p, da, -y, s, r, rope).lerp(_rim(q, db, -y, s, r, rope), (u - arc) / gap)
		elif u < arc * 2.0 + gap:
			var t := -PI * 0.5 - (u - arc - gap) / arc * PI
			o = _rim(q, db, x * cos(t) + y * sin(t), s, r, rope)
		else:
			o = _rim(q, db, y, s, r, rope).lerp(_rim(p, da, y, s, r, rope), (u - arc * 2.0 - gap) / gap)
		out.append(o)
	return out


## Вся вязка одной сеткой. top - с какой стороны узел.
static func bind(a: Vector3, da: Vector3, b: Vector3, db: Vector3, r: Variant, from: float, n: int, rope: float, top: Vector3) -> ArrayMesh:
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var c := PackedColorArray()
	var f := PackedInt32Array()
	_tube(v, nn, c, f, winds(a, da, b, db, r, from, n, rope), rope)
	var m := (da + db).normalized()
	var mid := from + rope * n
	var o := (a + da * mid + b + db * mid) * 0.5
	var x := ((a + da * mid) - (b + db * mid)).normalized()
	var y := m.cross(x).normalized()
	y *= 1.0 if y.dot(top) >= 0.0 else -1.0
	var most := 0.0
	for i in n * 2 + 1:
		most = maxf(most, thick(r, from + rope * i))
	var tall := most + rope * 2.7
	var long := rope * (n + 1.7)
	# Перехват: два витка поперёк, в просвет между руками.
	var lash := PackedVector3Array()
	for i in 41:
		var t := i / 20.0 * TAU
		var k := pow(pow(absf(cos(t)), 4.0) + pow(absf(sin(t)), 4.0), -0.25)
		lash.append(o + y * cos(t) * k * tall + m * sin(t) * k * long + x * rope * (i / 20.0 - 1.0))
	_tube(v, nn, c, f, lash, rope * 0.9)
	# Узел и два конца.
	var knot := PackedVector3Array()
	var at := o + y * (tall + rope * 0.9)
	for i in 25:
		var t := i / 24.0 * TAU
		knot.append(at + x * (sin(t) + 2.0 * sin(2.0 * t)) * rope * 0.72 + m * (cos(t) - 2.0 * cos(2.0 * t)) * rope * 0.72 - y * sin(3.0 * t) * rope * 0.7)
	_tube(v, nn, c, f, knot, rope * 0.85)
	for e: float in [-1.0, 1.0]:
		var tail := PackedVector3Array()
		for i in 7:
			var t := i / 6.0
			tail.append(at + x * e * rope * (1.0 + 5.5 * t) - m * rope * 3.0 * t * t + y * rope * (0.5 + 1.2 * sin(t * PI) - 0.8 * t))
		_tube(v, nn, c, f, tail, rope * 0.8)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = c
	var uv := PackedVector2Array()
	uv.resize(v.size())  # 0 - простая поверхность, см. Convoy.Bonds.soft
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = f
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## Круглая верёвка по точкам: пряди косо, по цвету их и видно.
static func _tube(v: PackedVector3Array, nn: PackedVector3Array, c: PackedColorArray, f: PackedInt32Array, path: PackedVector3Array, r: float) -> void:
	var first := v.size()
	var up := Vector3.ZERO
	for i in path.size():
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if up == Vector3.ZERO:
			up = d.cross(Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.UP).normalized()
		up = (up - d * up.dot(d)).normalized()  # ведём без перекрута
		var side := d.cross(up)
		for k in SIDES:
			var t := k * TAU / SIDES
			var out := up * cos(t) + side * sin(t)
			v.append(path[i] + out * r)
			nn.append(out)
			c.append(Color.WHITE * (0.80 if (k * 2 + i * 3) % SIDES < 2 else 1.0))
	for i in path.size() - 1:
		for k in SIDES:
			var p := first + i * SIDES + k
			var q := first + i * SIDES + (k + 1) % SIDES
			f.append_array([p, p + SIDES, q, q, p + SIDES, q + SIDES])
	for e: int in [0, 1]:
		var ring := first + e * (path.size() - 1) * SIDES
		for k in range(1, SIDES - 1):
			f.append_array([ring, ring + k, ring + k + 1] if e == 0 else [ring, ring + k + 1, ring + k])


# --- руки игрока


## Как стоят связанные руки: ладони рядом, предплечья почти вместе. Левая - в зеркале.
const MINE_AT := Vector3(0.062, -0.160, -0.600)
const MINE_TURN := Vector3(-0.334, -0.314, -0.063)
const MINE := [0.0635, 0.150, 4, 0.0110]  # толщина запястья, откуда мотать, витков, полутолщина верёвки


## Ось руки игрока в осях рук: ноль модели и куда уходит локоть, см. player_arm в human.py.
static func my_arm(side: float) -> Array:
	var turn := Basis.from_euler(MINE_TURN * Vector3(1, side, side))
	return [MINE_AT * Vector3(side, 1, 1), turn * Vector3(0.40 * side, -0.62, 0.62).normalized()]


static func mine() -> ArrayMesh:
	return G.once("cords/mine", func() -> ArrayMesh:
		var a := my_arm(1.0)
		var b := my_arm(-1.0)
		return bind(a[0], a[1], b[0], b[1], MINE[0], MINE[1], MINE[2], MINE[3], Vector3(0, 1, 0.3)))


# --- жители


const FOLD := 0.49  # на сколько руки сведены к середине: запястья почти касаются
const THEIR := [0.0665, 0.036, 3, 0.0105]  # мотают на запястье, ниже шва рукава
const PITCH := 0.01  # через сколько меряют толщину руки
const START := -0.06  # и откуда, считая от края рукава: наискось виток заходит на обшлаг
const BIG := 1.10  # см. S в human.py
const SHOULDER := Vector3(0.165, 0.985, 0.0)
const WRIST := Vector3(0.268, 0.628, -0.030)  # край рукава
const ELBOW := Vector3(0.246, 0.810, 0.012)


## Ось руки жителя: руки сведены, но не подняты; ноль - на высоте плеча. От рукава к пальцам.
static func their_arm(side: float) -> Array:
	var k := Vector3(side, 1, 1)
	var turn := Basis(Vector3.BACK, -FOLD * side)
	var s := SHOULDER * k
	var at := s + turn * ((WRIST - SHOULDER) * k)
	return [(at - Vector3(0, SHOULDER.y, 0)) * BIG, (turn * ((WRIST - ELBOW) * k)).normalized()]


## Толщина руки у этого наряда от края рукава к пальцам: у обшлага раструбом она в полтора раза больше голого запястья, и верёвка одной
## толщины на всех уходила внутрь сукна. Меряют по граням правой руки, как она лежит в сетке.
static func girth(sk: Limbs) -> PackedFloat32Array:
	var m := sk.fine()
	return G.once("cords/girth%d" % m.get_instance_id(), func() -> PackedFloat32Array:
		var o := WRIST * BIG
		var d := (WRIST - ELBOW).normalized()
		var out := PackedFloat32Array()
		out.resize(20)
		var own := [sk.names.find("armR"), sk.names.find("foreR"), sk.names.find("handR")]
		for f in m.get_surface_count():
			Laps.asked(&"толщина руки")
			var a := m.surface_get_arrays(f)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var n := bones.size() / v.size()
			for i in range(0, idx.size(), 3):
				var on := 0.0
				for k in n:
					on += w[idx[i] * n + k] if bones[idx[i] * n + k] in own else 0.0
				if on < 0.5:
					continue
				for e in 3:
					# Ребро грани пересекает срезы поперёк руки.
					var p := v[idx[i + e]] - o
					var q := v[idx[i + (e + 1) % 3]] - o
					var s := p.dot(d)
					var t := q.dot(d)
					for c in range(maxi(0, ceili((minf(s, t) - START) / PITCH)), mini(out.size() - 1, floori((maxf(s, t) - START) / PITCH)) + 1):
						var x := p.lerp(q, (START + c * PITCH - s) / (t - s)) if absf(t - s) > 0.00001 else p
						out[c] = maxf(out[c], (x - d * x.dot(d)).length())
		for c in out.size():
			out[c] = out[c] * 0.985 if out[c] > 0.02 else float(THEIR[0])  # у многогранника углы дальше граней
		return out)


static func theirs(sk: Limbs) -> ArrayMesh:
	return G.once("cords/theirs%d" % sk.fine().get_instance_id(), func() -> ArrayMesh:
		var a := their_arm(1.0)
		var b := their_arm(-1.0)
		return bind(a[0], a[1], b[0], b[1], girth(sk), THEIR[1], THEIR[2], THEIR[3], Vector3.FORWARD))


## Середина вязки в тех же осях: сюда приходит верёвка от того, кто ведёт.
static func hold() -> Vector3:
	var a := their_arm(1.0)
	var p: Vector3 = (a[0] as Vector3) + (a[1] as Vector3) * (float(THEIR[1]) + float(THEIR[3]) * int(THEIR[2]))
	return Vector3(0, p.y, p.z)


static func node(m: Mesh, parent: Node3D) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = m
	Convoy.Bonds.dye(o, ROPE)
	parent.add_child(o)
	return o
