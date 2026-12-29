class_name Coarse
## Модель попроще из тех, что движок сам заготовил при сборке. Одиночной вещи он ступень подбирает по расстоянию, а множеству - по ближнему
## краю коробки: стоит игрок посреди поляны, и все цветы на ней подробные. Здесь ступень берём сами, под своё расстояние.

const PIXEL := 0.0017  # во сколько раз точка экрана мельче расстояния до неё

static var _made: Dictionary = {}


## Сетка name, какой ей хватает с расстояния from: отличие от подробной меньше точки экрана.
static func mesh(name: String, from: float) -> Mesh:
	var full := G.mesh(name)
	if full == null or from <= 0.0:
		return full
	var key := "%s@%d" % [name, roundi(from)]
	if not _made.has(key):
		_made[key] = _cut(full, from * PIXEL)
	return _made[key]


static func _cut(full: Mesh, edge: float) -> Mesh:
	var out := ArrayMesh.new()
	var less := false
	Laps.asked(&"ступень вдали")
	for s in full.get_surface_count():
		var a := full.surface_get_arrays(s)
		var raw := RenderingServer.mesh_get_surface(full.get_rid(), s)
		var left := {}
		for q: Dictionary in raw.get("lods", []):
			var b: PackedByteArray = q.index_data
			var idx := PackedInt32Array()
			if (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() <= 65536:
				idx.resize(b.size() / 2)
				for i in idx.size():
					idx[i] = b.decode_u16(i * 2)
			else:
				idx = b.to_int32_array()
			if idx.is_empty():
				continue
			if float(q.edge_length) <= edge:
				a[Mesh.ARRAY_INDEX] = idx
				less = true
			else:
				left[float(q.edge_length)] = idx
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], left)
	return out if less else full


static func tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += (m as ArrayMesh).surface_get_array_index_len(s) / 3
	return n
