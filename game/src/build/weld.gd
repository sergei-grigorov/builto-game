class_name Weld
## Много одинаково крашеных сеток - одной, в рабочем потоке: у каждой прежней был свой вызов отрисовки, часто ради одной-единственной вещи.
## Картинка та же: точки стоят там же, а упрощённые виды сетки собраны из тех же самых упрощённых видов её частей.

const FORMS := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_INDEX  # второй вид (UV2) нужен только контурам: с ними не сливаем
const STEPS := 4  # столько упрощённых видов

static var on := true  # выключают только в проверке, чтобы сравнить картинку
static var _parts: Dictionary = {}  # сетка -> [[точки, стороны, цвета, вид, грани, [[с какой ошибки, грани]...]]...], пусто - не годится


static func _of(m: Mesh) -> Array:
	var had: Variant = G.peek(_parts, m)
	if had != null:
		return had
	var out := []
	for s in m.get_surface_count():
		var kept: Variant = G.peek(Quarter._arrays, m) if s == 0 else null  # спросить у видеочипа - значит ждать его
		var a: Array = kept if kept != null else m.surface_get_arrays(s)
		if not m is ArrayMesh or (m as ArrayMesh).surface_get_format(s) & 0xfff & ~FORMS or (m as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES or a[Mesh.ARRAY_NORMAL] == null:
			out = []
			break
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var c := PackedColorArray()
		if a[Mesh.ARRAY_COLOR] != null:
			c = a[Mesh.ARRAY_COLOR]
		else:
			c.resize(v.size())
			c.fill(Color.WHITE)
		var uv := PackedVector2Array()
		if a[Mesh.ARRAY_TEX_UV] != null:
			uv = a[Mesh.ARRAY_TEX_UV]
		else:
			uv.resize(v.size())
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var less := []
		if a[Mesh.ARRAY_INDEX] != null and not idx.is_empty():
			var raw := RenderingServer.mesh_get_surface(m.get_rid(), s)
			var wide: bool = (raw.get("index_data", PackedByteArray()) as PackedByteArray).size() >= idx.size() * 4
			for q: Dictionary in raw.get("lods", []):
				var b: PackedByteArray = q.index_data
				var i2 := PackedInt32Array()
				if wide:
					i2 = b.to_int32_array()
				else:
					i2.resize(b.size() / 2)
					for i in i2.size():
						i2[i] = b.decode_u16(i * 2)
				less.append([float(q.edge_length), i2])
			less.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		out.append([v, a[Mesh.ARRAY_NORMAL], c, uv, idx, less])
	return G.keep(_parts, m, out)


## rows - [[сетка, место]...], at - середина будущего узла. Пусто - среди сеток есть такая, что слить нельзя.
static func join(rows: Array, at: Vector3) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var edges := {}
	var parts := []  # [с какой точки, часть]
	for q: Array in rows:
		var t: Transform3D = q[1]
		var list := _of(q[0])
		if list.is_empty():
			return null
		for p: Array in list:
			parts.append([v.size(), p])
			_shift(idx, p[4], v.size())
			v.append_array(t.translated(-at) * (p[0] as PackedVector3Array))
			n.append_array(Transform3D(t.basis, Vector3.ZERO) * (p[1] as PackedVector3Array))
			c.append_array(p[2])
			uv.append_array(p[3])
			for e: Array in p[5]:
				edges[e[0]] = true
	if v.is_empty():
		return null
	for i in n.size():
		n[i] = n[i].normalized()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	# Каждая часть берёт свой упрощённый вид не раньше, чем взяла бы его сама.
	var less := {}
	var all := edges.keys()
	all.sort()
	var had := idx.size()
	for i in mini(STEPS, all.size()):
		var edge: float = all[(i + 1) * all.size() / mini(STEPS, all.size()) - 1]
		var to := PackedInt32Array()
		for q: Array in parts:
			var pick: PackedInt32Array = q[1][4]
			for e: Array in q[1][5]:
				if e[0] <= edge:
					pick = e[1]
			_shift(to, pick, q[0])
		if to.size() < had * 0.9 and not to.is_empty():
			had = to.size()
			less[edge] = to
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], less)
	return m


static func _shift(to: PackedInt32Array, idx: PackedInt32Array, by: int) -> void:
	var from := to.size()
	to.append_array(idx)
	if by > 0:
		for i in range(from, to.size()):
			to[i] += by


## Места из чисел множества. Пусто - среди вещей есть крашеные: их цвет в точку сетки не помещается.
static func places(f: PackedFloat32Array, painted: bool) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in range(0, f.size(), 16 if painted else 12):
		if painted and (f[i + 12] != 1.0 or f[i + 13] != 1.0 or f[i + 14] != 1.0 or f[i + 15] != 1.0):
			return []
		out.append(Transform3D(Vector3(f[i], f[i + 4], f[i + 8]), Vector3(f[i + 1], f[i + 5], f[i + 9]), Vector3(f[i + 2], f[i + 6], f[i + 10]), Vector3(f[i + 3], f[i + 7], f[i + 11])))
	return out
