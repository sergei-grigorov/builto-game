extends SceneTree
## Превращает двоичный пакет моделей (tools/art/build.py) в ресурсы Godot.
## godot --headless --path game --script res://tools/import_models.gd -- <папка с models.bin>


func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	_models(dir + "/models.bin")
	_rigs(dir + "/rigs.bin")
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
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if nv > 8 else 0)
		m.resource_name = name
		lib.create_item(i)
		lib.set_item_name(i, name)
		lib.set_item_mesh(i, m)
	print("моделей ", lib.get_item_list().size(), " ", ResourceSaver.save(lib, "res://assets/models/models.res", ResourceSaver.FLAG_COMPRESS))


## Люди и звери: сетка с костями, места суставов - в пометке "joints".
func _rigs(path: String) -> void:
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
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.resource_name = name
		m.set_meta("joints", joints)
		lib.create_item(i)
		lib.set_item_name(i, name)
		lib.set_item_mesh(i, m)
	print("тел с костями ", lib.get_item_list().size(), " ", ResourceSaver.save(lib, "res://assets/models/people.res", ResourceSaver.FLAG_COMPRESS))
