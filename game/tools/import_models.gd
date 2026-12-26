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
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], _steps(a, name), Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if nv > 8 else 0)
		m.resource_name = name
		lib.create_item(i)
		lib.set_item_name(i, name)
		lib.set_item_mesh(i, m)
	print("упрощённых ступеней ", _kept)
	print("моделей ", lib.get_item_list().size(), " ", ResourceSaver.save(lib, "res://assets/models/models.res", ResourceSaver.FLAG_COMPRESS))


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
			parts[name.substr(2)] = {"a": a, "steps": _steps(a, name)}  # часть наряда: в сетку её сложит Dress
			continue
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], _steps(a, name))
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
