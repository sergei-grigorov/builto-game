class_name Scape
## Нарисованная даль: лист картинок и расстановка их множествами. Одна картинка - два треугольника.

const LEAF := 0.0
const CONIFER := 1.0
const HOME := 2.0
const SMOKE := 3.0
const LOW := 0.25  # прибавка к виду: куст или камень, вдали он не виден

static var _info: Dictionary = {}
static var _ids: Dictionary = {}  # имя картинки -> номер
static var _quad: ArrayMesh
static var _mats: Dictionary = {}


static func _load() -> void:
	if not _info.is_empty():
		return
	_info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tex/far.json"))
	for n: String in _info:
		_ids[n] = _ids.size()


## Материал: trees - деревья поодаль, groves - рощи у горизонта, homes - деревни. Отличаются только вырезом.
static func mat(name: String) -> ShaderMaterial:
	_load()
	if not _mats.has(name):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/far.gdshader")
		m.set_shader_parameter("sheet", load("res://assets/tex/far.png"))
		var cells: Array[Vector4] = []
		cells.resize(32)
		for n: String in _info:
			var r: Array = _info[n].r
			cells[_ids[n]] = Vector4(r[0], r[1], r[2], r[3])
		m.set_shader_parameter("cells", cells)
		_mats[name] = m
	return _mats[name]


static func has(name: String) -> bool:
	_load()
	return _ids.has(name)


## Число за числом, как ждёт MultiMesh: место и размер, потом своё (номер, зеркало, осень, вид).
static func push(b: PackedFloat32Array, name: String, p: Vector3, s: float, rnd: float, kind: float) -> void:
	var q: Dictionary = _info[name]
	b.append_array(PackedFloat32Array([float(q.w) * s, 0, 0, p.x, 0, float(q.h) * s, 0, p.y, 0, 0, 1, p.z, _ids[name], 1.0 if fmod(rnd * 13.0, 1.0) > 0.5 else 0.0, rnd, kind]))


static func node(b: PackedFloat32Array, m: String) -> MultiMeshInstance3D:
	if _quad == null:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		_quad = ArrayMesh.new()
		_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad
	mm.instance_count = b.size() / 16
	mm.buffer = b
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat(m)
	Shade.cast(n, false)
	n.extra_cull_margin = 16.0
	return n


## Все картинки одного рода одним множеством: деревья поодаль рисовали тридцать вызовов по полсотни картинок, рощи у горизонта - ещё тридцать.
## Плитки по-прежнему приходят и уходят поодиночке, а складывает их Field: ближние первыми, чтобы дальние за ними видеочип не красил.
class Field extends RefCounted:
	const WAIT := 0.25  # плитки приходят пачками: собираем пачку, а не каждую
	var node: MultiMeshInstance3D = null
	var side := 48.0
	var kind := "trees"
	var _late := false
	var _t := 0.0

	func _init(k: String, tile: float) -> void:
		kind = k
		side = tile

	func touch() -> void:
		if not _late:
			_t = WAIT
		_late = true

	## Собрать заново, если что-то сменилось. now - не ждать: идёт загрузка.
	func flush(tiles: Dictionary, parent: Node3D, eye: Vector3, dt: float, now := false) -> void:
		_t -= dt
		if not _late or _t > 0.0 and not now:
			return
		_late = false
		var keys := tiles.keys()
		var far := func(k: Vector2i) -> float: return Vector2((k.x + 0.5) * side - eye.x, (k.y + 0.5) * side - eye.z).length_squared()
		keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return far.call(a) < far.call(b))
		var all := PackedFloat32Array()
		for k: Vector2i in keys:
			all.append_array(tiles[k])
		if all.is_empty():
			if node:
				node.visible = false
			return
		if node == null:
			node = Scape.node(all, kind)
			node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			parent.add_child(node)
			return
		node.visible = true
		var mm := node.multimesh
		if mm.instance_count != all.size() / 16:
			mm.instance_count = all.size() / 16
		mm.buffer = all
