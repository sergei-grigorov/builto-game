extends SceneTree
## Превращает двоичный пакет моделей (tools/art/build.py) в ресурсы Godot.
## godot --headless --path game --script res://tools/import_models.gd -- <папка с models.bin>


func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	if FileAccess.file_exists(dir + "/models.bin"):
		_models(dir + "/models.bin")
	_rigs(dir + "/rigs.bin")
	if not FileAccess.file_exists(dir + "/meta.json"):
		quit()
		return
	var f := FileAccess.open("res://assets/models/meta.json", FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(dir + "/meta.json"))
	f.close()
	quit()


func _models(path: String) -> void:
	var b := FileAccess.get_file_as_bytes(path)
	var lib := MeshLibrary.new()
	var o := 4
	for i: int in b.decode_s32(0):
		var ln := b.decode_s32(o)
		var nv := b.decode_s32(o + 4)
		var nf := b.decode_s32(o + 8)
		o += 12
		var name := b.slice(o, o + ln).get_string_from_utf8()
		o += ln
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		a[Mesh.ARRAY_NORMAL] = b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		a[Mesh.ARRAY_COLOR] = b.slice(o, o + nv * 16).to_color_array()
		o += nv * 16
		a[Mesh.ARRAY_TEX_UV] = b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		a[Mesh.ARRAY_TEX_UV2] = b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		a[Mesh.ARRAY_INDEX] = b.slice(o, o + nf * 12).to_int32_array()
		o += nf * 12
		if not name in FACETED:
			_soften(a)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], _rowed(a, _steps(a, name)), Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if nv > 8 else 0)
		m.resource_name = name
		lib.create_item(i)
		lib.set_item_name(i, name)
		lib.set_item_mesh(i, m)
	print("упрощённых ступеней ", _kept)
	print("сглажено вершин ", _softened)
	print("моделей ", lib.get_item_list().size(), " ", ResourceSaver.save(lib, "res://assets/models/models.res", ResourceSaver.FLAG_COMPRESS))


const FACETED: Array[String] = ["crystal", "nails", "starfish0", "starfish1", "f_propeller", "agave"]  # гранёные по природе и тонкие, где лицо и изнанка сходятся ребром
var _softened := 0


## Свет по округлому ложится плавно: где соседние грани сходятся положе 50 градусов, а нормали у общей точки разные, берём одну на всех,
## и большая грань весит больше малой. Углы досок, камней и ящиков остаются углами.
func _soften(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var up := PackedInt32Array(range(v.size()))
	var root := func(i: int) -> int:
		while up[i] != i:
			i = up[i]
		return i
	var sum := PackedVector3Array()
	sum.resize(v.size())
	var edges := {}
	var touched := {}
	for t in range(0, ix.size(), 3):
		var face := (v[ix[t + 2]] - v[ix[t]]).cross(v[ix[t + 1]] - v[ix[t]])
		if face.length() < 1e-9:
			continue
		if face.dot(n[ix[t]] + n[ix[t + 1]] + n[ix[t + 2]]) < 0.0:
			face = -face
		for k in 3:
			var i := ix[t + k]
			var j := ix[t + (k + 1) % 3]
			sum[i] += face
			var from := Vector3i((v[i] * 5000.0).round())
			var to := Vector3i((v[j] * 5000.0).round())
			var turn := to < from
			var key := [to, from] if turn else [from, to]
			var mine := [face.normalized(), j if turn else i, i if turn else j]
			if not edges.has(key):
				edges[key] = mine
				continue
			var o: Array = edges[key]
			if rad_to_deg((o[0] as Vector3).angle_to(mine[0])) > 50.0:
				continue
			for e: int in [1, 2]:
				if rad_to_deg(n[o[e]].angle_to(n[mine[e]])) > 3.0:
					up[root.call(o[e])] = root.call(mine[e])
					touched[o[e]] = true
					touched[mine[e]] = true
	if touched.is_empty():
		return
	var all := {}
	for i in v.size():
		var r: int = root.call(i)
		all[r] = all.get(r, Vector3.ZERO) + sum[i]
	for i: int in touched:
		var to: Vector3 = all[root.call(i)]
		if to.length() > 1e-9:
			n[i] = to.normalized()
			_softened += 1
	a[Mesh.ARRAY_NORMAL] = n


## Упрощённые ступени: вблизи модель как в рендере, дальше движок сам берёт проще по размеру на экране.
## Возвращает {метров на точку экрана: индексы}.
func _steps(a: Array, name: String) -> Dictionary:
	if (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() < 180 or name.contains("_l2"):
		return {}
	var im := ImporterMesh.new()
	var b := a.duplicate()
	b[Mesh.ARRAY_BONES] = null
	b[Mesh.ARRAY_WEIGHTS] = null
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, b)
	im.generate_lods(50.0, -1.0, [])
	var out := {}
	var was := (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	for i in im.get_surface_lod_count(0):
		var idx := im.get_surface_lod_indices(0, i)
		if idx.size() < was * 0.75 and idx.size() >= 36:
			out[im.get_surface_lod_size(0, i)] = idx
			was = idx.size()
	_kept += out.size()
	return out


var _kept := 0


## Те же треугольники, но соседние - подряд: видеочип помнит полтора-два десятка последних вершин, и общую считает один раз, а не заново
## на каждый треугольник. Сами вершины, ступени и рисунок те же. Правит a на месте, отдаёт ступени.
static func _rowed(a: Array, steps: Dictionary) -> Dictionary:
	a[Mesh.ARRAY_INDEX] = _row(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_INDEX])
	for k: float in steps:
		steps[k] = _row(a[Mesh.ARRAY_VERTEX], steps[k])
	return steps


static func _row(v: PackedVector3Array, ix: PackedInt32Array) -> PackedInt32Array:
	var q := []
	q.resize(Mesh.ARRAY_MAX)
	q[Mesh.ARRAY_VERTEX] = v
	q[Mesh.ARRAY_INDEX] = ix
	var s := SurfaceTool.new()
	s.create_from_arrays(q)
	s.optimize_indices_for_cache()
	return s.commit_to_arrays()[Mesh.ARRAY_INDEX]


## Люди и звери: сетка с костями, места суставов - в пометке "joints".
func _rigs(path: String) -> void:
	var parts := {}
	var b := FileAccess.get_file_as_bytes(path)
	var lib := MeshLibrary.new()
	var o := 4
	for i: int in b.decode_s32(0):
		var ln := b.decode_s32(o)
		var nv := b.decode_s32(o + 4)
		var nf := b.decode_s32(o + 8)
		var nj := b.decode_s32(o + 12)
		o += 16
		var name := b.slice(o, o + ln).get_string_from_utf8()
		o += ln
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		a[Mesh.ARRAY_NORMAL] = b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		a[Mesh.ARRAY_COLOR] = b.slice(o, o + nv * 16).to_color_array()
		o += nv * 16
		a[Mesh.ARRAY_TEX_UV] = b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		a[Mesh.ARRAY_TEX_UV2] = b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		a[Mesh.ARRAY_BONES] = b.slice(o, o + nv * 16).to_int32_array()
		o += nv * 16
		a[Mesh.ARRAY_WEIGHTS] = b.slice(o, o + nv * 16).to_float32_array()
		o += nv * 16
		a[Mesh.ARRAY_INDEX] = b.slice(o, o + nf * 12).to_int32_array()
		o += nf * 12
		var joints := b.slice(o, o + nj * 12).to_vector3_array()
		o += nj * 12
		if name.begins_with("w_"):
			parts[name.substr(2)] = {"a": a, "steps": _rowed(a, _steps(a, name))}  # часть наряда: в сетку её сложит Dress
			continue
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], _rowed(a, _steps(a, name)))
		m.resource_name = name
		m.set_meta("joints", joints)
		lib.create_item(i)
		lib.set_item_name(i, name)
		lib.set_item_mesh(i, m)
	var dress := Resource.new()
	dress.set_meta("parts", parts)
	print("частей одежды ", parts.size(), " ", ResourceSaver.save(dress, "res://assets/models/dress.res", ResourceSaver.FLAG_COMPRESS))
	if lib.get_item_list().is_empty():
		return  # в пакете одни наряды
	print("тел с костями ", lib.get_item_list().size(), " ", ResourceSaver.save(lib, "res://assets/models/people.res", ResourceSaver.FLAG_COMPRESS))
