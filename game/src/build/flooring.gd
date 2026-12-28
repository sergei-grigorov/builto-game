class_name Flooring
## Настил. Пока его не тронули, пол комнаты - один лист: он и рисуется, и считается одной деталью. Ударили по нему - на доски распадается
## полоса под рукой, взялись за балку под ним - весь лист, полоса за полосой по одной за кадр. Доски лежат как на деле: каждая от балки
## до балки, стыки на балках. Дальше решает расчёт прочности: доска, у которой пропала балка под концом, падает.

const THICK := 0.14
const ROWS := 4  # досок в одном куске рисунка p_boards


## Лист ли это из нескольких досок: лежит плашмя и шире обычной доски.
static func sheet(p: Build.Piece) -> bool:
	return wide(p) and absf(p.xf.basis.y.y) > 0.9


## То же, но лежит или стоит - всё равно: дощатая стенка тоже из досок.
static func wide(p: Build.Piece) -> bool:
	if p.v or p.fix != "" or p.stuff != "wood" or p.size.y > THICK or p.size.x < 0.3 or not p.mesh.begins_with("p_plank"):
		return false
	for k: String in ["poly", "slat", "trim", "skin", "nook", "wares", "shop", "bar", "form", "scaf"]:
		if p.data.has(k):
			return false
	return p.size.z >= (Items.get_def(p.item).part.size as Vector3).z * 1.8


## Чем одеты доски листа вблизи: тем же рисунком, по ряду на доску. Правда - лист нарисован рядами p_boards, см. Build.clad.
static func _drawn(p: Build.Piece) -> bool:
	return p.item == "plank" and p.size.x > 1.2 and p.size.z > 0.8 and p.xf.basis.y.y > 0.95


## Лежит ли лист на этой детали: она ниже и касается его.
static func bears(q: Build.Piece, p: Build.Piece) -> bool:
	return q.xf.origin.y < p.xf.origin.y - 0.02 and q.fix == ""


## Балка или стена поперёк досок, на которой ложится стык: [где вдоль доски, от и до поперёк]. t, size - как лежит настил.
static func joist(q: Build.Piece, t: Transform3D, size: Vector3) -> Array:
	var o := t.affine_inverse() * q.xf.origin
	if o.y * signf(t.basis.y.y) > -0.02 or q.fix != "":
		return []
	var b := q.xf.basis.orthonormalized()
	var half := Mason.extent(b, q.size, t.basis.x)
	var side := Mason.extent(b, q.size, t.basis.z)
	var deep := size.z * 0.5
	if half > 0.3 or side < 0.35 or minf(o.z + side, deep) - maxf(o.z - side, -deep) < minf(0.3, deep):
		return []
	return [o.x, o.z - side, o.z + side]


static var rest: Array[int] = []  # что осталось листом после split


## Разобрать на доски полосу листа под рукой (at), пока всё, на чём он лежал, ещё на месте. Доски ложатся так, чтобы ничего не упало:
## стыками на балках, вдоль или поперёк; если пол держался только своей цельностью - остаются сбитыми между собой (data.firm). Не выходит и
## так - из полосы вынимается одна доска, а остальное лежит как лежало. Возвращает доски.
static func split(p: Build.Piece, at := Vector3.INF) -> Array[Build.Piece]:
	var B := G.build
	rest = []
	if p.data.has("lot"):
		G.folk.quarter.hurt(p.data.lot, p.id)  # дом тронут: дальше он живёт в записи, а не в чертеже квартала
	var under: Array[Build.Piece] = []
	var around := B.structure.neighbors(p.id)
	for id in around:
		var q: Build.Piece = B.parts.get(id)
		if q and bears(q, p):
			under.append(q)
	var flat := absf(p.xf.basis.y.y) > 0.9 and not under.is_empty()
	var before := _harm(PackedInt32Array([p.id]) + around) if flat else 0
	var data := p.data.duplicate(true)
	data.nail = p.nailed
	if p.folk:
		data.folk = p.folk
	data.alt = int(p.mesh.begins_with("p_plank2"))
	var was := B.lifting
	var high := B.aloft
	var free := high or not B._grounded(p)
	B.lifting = true
	B.remove(p.id)
	B.aloft = free
	# Полоса - один кусок рисунка: у остатка доски видны там же, где были.
	var many := _rows(p, p.size)
	var w := p.size.z / many
	var row := 0 if at == Vector3.INF else clampi(floori(((p.xf.affine_inverse() * at).z + p.size.z * 0.5) / w), 0, many - 1)
	var from := row / ROWS * ROWS
	var to := mini(from + ROWS, many)
	if many - to < 2:
		to = many
	var hz := p.size.z * 0.5
	var ends: Array = [Vector2(-hz, -hz + from * w), Vector2(-hz + to * w, hz)].filter(func(q: Vector2) -> bool: return q.y - q.x > 0.05)
	var left: Array = ends.map(func(q: Vector2) -> int: return _put(p, q.x, q.y, data).id)
	var band := Build.Piece.new()
	band.item = p.item
	band.mesh = p.mesh
	band.hp = p.hp
	band.size = Vector3(p.size.x, p.size.y, (to - from) * w)
	band.xf = p.xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -hz + (from + to) * 0.5 * w))
	var turned := Transform3D(Basis(p.xf.basis.z, p.xf.basis.y, -p.xf.basis.x), band.xf.origin)
	var across := Vector3(band.size.z, p.size.y, p.size.x)
	var ways: Array = [[band.xf, band.size, true, false], [turned, across, true, false], [band.xf, band.size, false, false], [turned, across, false, false], [band.xf, band.size, true, true]] if flat else [[band.xf, band.size, false, false]]
	var drawn := _drawn(p)
	var out: Array[Build.Piece] = []
	for way: Array in ways:
		out = _lay(band, way, under, data, drawn)
		if ways.size() == 1 or _harm(PackedInt32Array(out.map(func(q: Build.Piece) -> int: return q.id)) + around) <= before:
			break
		for q in out:
			B.remove(q.id)
		out.clear()
	if out.is_empty():
		# Половинам не на что лечь: лист держали стены со всех сторон. Бьют по нему - доска вынимается, остальное прибито покрепче.
		for id: int in left:
			B.remove(id)
		left = []
		if at == Vector3.INF:
			_put(p, -hz, hz, data)
		else:
			data.nail = true
			left = ends.map(func(q: Vector2) -> int: return _put(p, q.x, q.y, data).id)
			out = _one(band, at, data, drawn)
	rest.assign(left.filter(func(id: int) -> bool: return sheet(B.parts[id])))
	B.lifting = was
	B.aloft = high
	return out


## Кусок того же листа от a до b поперёк досок.
static func _put(p: Build.Piece, a: float, b: float, data: Dictionary) -> Build.Piece:
	var q: Build.Piece = G.build.parts[G.build.add(p.item, p.xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, (a + b) * 0.5)), Vector3(p.size.x, p.size.y, b - a), data.duplicate(true), true)]
	q.hp = minf(q.hp, p.hp)
	return q


## Вынуть из полосы одну доску.
static func _one(p: Build.Piece, at: Vector3, data: Dictionary, drawn: bool) -> Array[Build.Piece]:
	var hz := p.size.z * 0.5
	var out: Array[Build.Piece] = []
	var n := _rows(p, p.size)
	var w := p.size.z / n
	var row := clampi(floori(((p.xf.affine_inverse() * at).z + hz) / w), 0, n - 1)
	var d := data.duplicate(true)
	d.slat = row % ROWS if drawn else -1
	d.firm = 1
	out.append(_put(p, -hz + row * w, -hz + (row + 1) * w - 0.006, d))
	for q: Vector2 in [Vector2(-hz, -hz + row * w), Vector2(-hz + (row + 1) * w, hz)]:
		if q.y - q.x > 0.05:
			out.append(_put(p, q.x, q.y, data))
	return out


static func _rows(p: Build.Piece, size: Vector3) -> int:
	return maxi(1, roundi(size.z / 1.2)) * ROWS if _drawn(p) else maxi(2, roundi(size.z / (Items.get_def(p.item).part.size as Vector3).z))


## Сколько деталей не держится или трещит.
static func _harm(ids: PackedInt32Array) -> int:
	# Сравниваем два расклада одного листа: смотреть дальше ближних трёх сотен деталей незачем, а в городе связан весь квартал.
	var s := G.build.structure
	var v: Dictionary = s.call(&"solve_near", ids, 300) if s.has_method(&"solve_near") else s.solve(ids)
	return (v.fall as PackedInt32Array).size() + (v.crack as PackedInt32Array).size()


## Настелить доски. way - [как лежат, размер настила, стыки ли на балках, сбиты ли между собой].
static func _lay(p: Build.Piece, way: Array, under: Array[Build.Piece], data: Dictionary, drawn: bool) -> Array[Build.Piece]:
	var xf: Transform3D = way[0]
	var size: Vector3 = way[1]
	var lines: Array = []
	if way[2]:
		for q in under:
			var j := joist(q, xf, size)
			if not j.is_empty():
				lines.append(j)
	lines.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var n := _rows(p, size)
	var w := size.z / n
	var out: Array[Build.Piece] = []
	for i in n:
		var z := -size.z * 0.5 + (i + 0.5) * w
		var ends: Array[float] = [-size.x * 0.5]
		for l: Array in lines:
			if z > float(l[1]) and z < float(l[2]) and float(l[0]) - ends[-1] > 0.45 and size.x * 0.5 - float(l[0]) > 0.45:
				ends.append(l[0])
		ends.append(size.x * 0.5)
		for k in ends.size() - 1:
			var d := data.duplicate(true)
			d.slat = i % ROWS if drawn else -1
			if way[3]:
				d.firm = 1
			var q: Build.Piece = G.build.parts[G.build.add(p.item, xf * Transform3D(Basis.IDENTITY, Vector3((ends[k] + ends[k + 1]) * 0.5, 0, z)), Vector3(ends[k + 1] - ends[k] - 0.006, size.y, w - 0.006), d, true)]
			q.hp = minf(q.hp, p.hp)
			out.append(q)
	return out


## Ряд досок из p_boards отдельной сеткой, посередине своей ширины.
static func bake() -> void:
	var m := G.mesh("p_boards")
	if m == null:
		return
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for r in ROWS:
		var z := (r + 0.5) * 0.3 - 0.6
		var to := PackedInt32Array()
		for i in range(0, idx.size(), 3):
			if absf((v[idx[i]].z + v[idx[i + 1]].z + v[idx[i + 2]].z) / 3.0 - z) < 0.15:
				to.append_array([idx[i], idx[i + 1], idx[i + 2]])
		var b := a.duplicate()
		b[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, Vector3(0, 0, -z)) * v
		b[Mesh.ARRAY_INDEX] = to
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		G.keep_mesh("p_boards_%d" % r, one)


## Вид доски, что была частью листа.
static func clad(xf: Transform3D, s: Vector3, row: int) -> Array:
	var b := xf.basis
	var n := maxi(1, roundi(s.x / 2.0))
	var out: Array[Transform3D] = []
	for i in n:
		out.append(Transform3D(Basis(b.x * (s.x / n / 2.0), b.y, b.z * (s.z / 0.294)), xf.origin + b.x * ((i + 0.5) / n - 0.5) * s.x + b.y * s.y * 0.5))
	return ["p_boards_%d" % row, out]
