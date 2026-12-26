class_name Notch
## Рубленое дерево: зарубка клином с той стороны, откуда бьют, пропил ножовкой, острые концы после топора.
## Сетка строится по настоящим размерам детали, поэтому волокна и кора не тянутся.

const ROUND: Array[String] = ["log", "log_clean", "log_birch", "bamboo", "yard", "boom", "stick"]
const N := 20
const WOOD := Color(1.0, 0.82, 0.46)


## cuts - зарубки [x, сколько срублено 0..1, y и z стороны удара, 1 - пила]; tips - острота левого и правого конца 0..1.
static func make(item: String, size: Vector3, cuts: Array, tips: Array) -> ArrayMesh:
	var round_ := item in ROUND
	var src := _look(item)
	var half := size.x * 0.5
	var rad := maxf(size.y, size.z) * 0.5
	var xs: Array[float] = [-half, half]
	var taper := minf(rad * 1.5, half * 0.8)
	for i in 2:
		if float(tips[i]) > 0.0:
			for q: float in [0.02, 0.35, 0.7, 1.0]:
				xs.append((-half + taper * q) if i == 0 else (half - taper * q))
		else:
			for q: float in [0.10, 0.32]:
				xs.append((-half + rad * q) if i == 0 else (half - rad * q))
	for c: Array in cuts:
		var w := _width(rad, c)
		for q: float in [-1.0, -0.55, -0.12, 0.0, 0.12, 0.55, 1.0] if c[4] < 0.5 else [-1.0, -0.98, 0.98, 1.0]:
			xs.append(clampf(float(c[0]) + w * q, -half, half))
	xs.sort()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var rings: Array[PackedVector3Array] = []
	var deep: Array[PackedFloat32Array] = []
	var line: Array[float] = []
	for x in xs:
		if not line.is_empty() and x - line[-1] < 0.002:
			continue
		line.append(x)
		var ring := PackedVector3Array()
		var cutaway := PackedFloat32Array()
		for i in N:
			var a := i * TAU / N
			var d := Vector2(cos(a), sin(a))
			var p := Vector2(d.x * size.y, d.y * size.z) * 0.5
			if not round_:
				# Брус: точки круга ложатся на стороны прямоугольника.
				p = d / maxf(absf(d.x), absf(d.y)) * 0.5
				p = Vector2(p.x * size.y, p.y * size.z)
			var gone := 0.0
			for c: Array in cuts:
				gone = maxf(gone, _bite(x - float(c[0]), d, c, rad))
			for t in 2:
				if float(tips[t]) > 0.0:
					var e := (x + half) if t == 0 else (half - x)
					if e < taper:
						var rag := 0.16 * sin(a * 3.0 + x * 7.0 + t) + 0.10 * sin(a * 5.0 + 2.0)
						gone = maxf(gone, clampf((1.0 - e / taper) * (0.80 + rag) * float(tips[t]), 0.0, 0.93))
			p *= 1.0 - gone
			for t in 2:
				# Целый торец окатан по краю, а не обрублен под прямым углом.
				var e := ((x + half) if t == 0 else (half - x)) / rad
				if float(tips[t]) <= 0.0 and e < 0.32:
					p *= 1.0 - 0.22 * pow(1.0 - e / 0.32, 2.0)
			ring.append(Vector3(x, p.x, p.y))
			cutaway.append(gone)
		rings.append(ring)
		deep.append(cutaway)
	var uv2 := PackedVector2Array()
	# Контур (ink) - та же сетка, вывернутая наружу: ему нужны верный обход граней и гладкие нормали.
	var add := func(p: Vector3, nn: Vector3, bare: bool) -> void:
		uv2.append(Flora.octa(Vector3(0, p.y, p.z).normalized() if Vector2(p.y, p.z).length() > 0.001 else nn))
		v.append(p)
		n.append(nn)
		col.append(WOOD if bare else src[0])
		uv.append(Vector2(12.0 if bare else src[1], 0.0))
	# Нормаль в точке - среднее по соседним граням: и кора, и затёс лепные, без гранёного скола.
	var soft: Array[PackedVector3Array] = []
	for j in rings.size():
		var row := PackedVector3Array()
		for i in N:
			var to := rings[mini(j + 1, rings.size() - 1)][i] - rings[maxi(j - 1, 0)][i]
			var nn := to.cross(rings[j][(i + 1) % N] - rings[j][(i + N - 1) % N])
			var o := Vector3(0, rings[j][i].y, rings[j][i].z)
			row.append((-nn if nn.dot(o) < 0.0 else nn).normalized() if nn.length_squared() > 1e-14 else o.normalized())
		soft.append(row)
	for j in rings.size() - 1:
		for i in N:
			var k := (i + 1) % N
			var a := rings[j][i]
			var b := rings[j][k]
			var c := rings[j + 1][k]
			var e := rings[j + 1][i]
			var bare := maxf(maxf(deep[j][i], deep[j][k]), maxf(deep[j + 1][i], deep[j + 1][k])) > 0.03
			var flat := (c - a).cross(e - b)
			if flat.length_squared() < 1e-12:
				continue
			flat = flat.normalized()
			var out := Vector3(0, a.y + b.y + c.y + e.y, a.z + b.z + c.z + e.z)
			if flat.dot(out) < 0.0:
				flat = -flat
			var q := [[a, soft[j][i]], [b, soft[j][k]], [c, soft[j + 1][k]], [a, soft[j][i]], [c, soft[j + 1][k]], [e, soft[j + 1][i]]]
			if (b - a).cross(c - a).dot(flat) > 0.0:
				q = [q[0], q[2], q[1], q[0], q[5], q[2]]
			for p: Array in q:
				add.call(p[0], (flat * 0.25 + (p[1] as Vector3)).normalized() if round_ or bare else flat, bare)
	for t in 2:
		var ring := rings[0] if t == 0 else rings[-1]
		var x := ring[0].x
		var out := Vector3(-1 if t == 0 else 1, 0, 0)
		for i in N:
			var k := (i + 1) % N
			for p: Vector3 in [Vector3(x, 0, 0), ring[k], ring[i]] if t == 0 else [Vector3(x, 0, 0), ring[i], ring[k]]:
				uv2.append(Flora.octa((Vector3(0, p.y, p.z).normalized() + out * 0.8).normalized()))
				v.append(p)
				n.append(out)
				col.append(src[2])
				uv.append(Vector2(src[3], 0.0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _width(rad: float, c: Array) -> float:
	return 0.012 if c[4] > 0.5 else maxf(0.05, rad * (0.45 + 0.75 * float(c[1])))


## Сколько дерева ушло в этой точке: со стороны удара глубже, с обратной - только под конец.
static func _bite(dx: float, d: Vector2, c: Array, rad: float) -> float:
	var w := _width(rad, c)
	if absf(dx) > w:
		return 0.0
	var side := d.dot(Vector2(c[2], c[3])) * 0.5 + 0.5
	var k := float(c[1])
	if c[4] > 0.5:
		return clampf(k * 1.9 - (1.0 - side) * 1.2, 0.0, 0.95)
	return clampf((k * 1.55 - (1.0 - side) * 0.85), 0.0, 0.90) * (1.0 - absf(dx) / w)


## Как выглядит целая деталь: цвет и вид боков, цвет и вид торца.
static func _look(item: String) -> Array:
	match item:
		"log":
			return [Color(0.557, 0.364, 0.214), 17.0, Color(0.859, 0.676, 0.424), 17.0]
		"log_birch":
			return [Color(0.870, 0.732, 0.538), 20.0, Color(0.870, 0.732, 0.538), 20.0]
		"plank_dark":
			return [Color(0.541, 0.380, 0.248), 12.0, Color(0.541, 0.380, 0.248), 12.0]
		"bamboo":
			return [Color(0.807, 0.735, 0.461), 0.0, Color(0.88, 0.82, 0.56), 0.0]
		"log_clean", "yard", "boom", "stick":
			return [Color(0.850, 0.660, 0.410), 0.0, Color(0.859, 0.676, 0.424), 17.0]
	return [Color(0.948, 0.745, 0.470), 12.0, Color(0.948, 0.745, 0.470), 12.0]


static func of(data: Dictionary) -> bool:
	return data.has("cuts") or data.has("tips")


## Прибавить к зарубке у этого места; начать новую, если рядом нет. Возвращает её глубину 0..1.
static func chop(data: Dictionary, size: Vector3, local: Vector3, amount: float, saw: bool) -> float:
	var cuts: Array = data.get_or_add("cuts", [])
	var x := clampf(local.x, -size.x * 0.5, size.x * 0.5)
	for c: Array in cuts:
		if absf(float(c[0]) - x) < 0.24:
			c[1] = float(c[1]) + amount
			return float(c[1])
	var s := Vector2(local.y / maxf(size.y, 0.01), local.z / maxf(size.z, 0.01)).normalized()
	cuts.append([snappedf(x, 0.01), amount, snappedf(s.x, 0.01), snappedf(s.y, 0.01), 1.0 if saw else 0.0])
	return amount


## Данные двух половин после перерубания: где чужой конец, там острый скол или ровный спил.
static func halves(data: Dictionary, x: float, size: Vector3) -> Array:
	var tips: Array = data.get("tips", [0.0, 0.0])
	var sharp := 1.0
	var rest: Array = []
	for c: Array in data.get("cuts", []):
		if absf(float(c[0]) - x) < 0.24:
			sharp = 0.0 if c[4] > 0.5 else 1.0
		else:
			rest.append(c)
	var out: Array = []
	for i in 2:
		var len := size.x * 0.5 + x if i == 0 else size.x * 0.5 - x
		var mid := (-size.x * 0.5 + len * 0.5) if i == 0 else (size.x * 0.5 - len * 0.5)
		var d := data.duplicate(true)
		d.erase("cuts")
		d.sev = int(d.get("sev", 0)) & (1 if i == 0 else 2) | (2 if i == 0 else 1)  # какой конец перерублен
		d.erase("rid")
		d.tips = [tips[0], sharp] if i == 0 else [sharp, tips[1]]
		if float(d.tips[0]) + float(d.tips[1]) <= 0.0:
			d.erase("tips")
		var mine: Array = []
		for c: Array in rest:
			if (float(c[0]) < x) == (i == 0):
				var q := c.duplicate()
				q[0] = float(c[0]) - mid
				mine.append(q)
		if not mine.is_empty():
			d.cuts = mine
		out.append({"len": len, "mid": mid, "data": d})
	return out
