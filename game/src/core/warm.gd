class_name Warm
extends Node3D
## Краски, которых за дощечкой загрузки ещё не видно: одежда, дальние фигуры, тающее тело, стекло, лодка, лава. Видеочип телефона
## собирает каждую при первом показе и встаёт на десятые доли секунды, поэтому показываем по крошке каждой, пока дощечка не ушла.

## Материалы G.mat по сеткам: одни рисуются порознь, другие множеством.
const ALONE: Array[String] = ["caster", "solid", "solid:hand", "solid:flip", "solid:liq", "solid:skin", "multi", "multi:built", "house", "built", "fused", "glass", "bilge", "lid", "lava", "halo", "smudge", "leaf_near", "leaf", "turf", "bare", "edge", "rock", "terrain", "terrain_far:mid", "terrain_far:far", "water:near", "water:mid", "water:far"]
const CROWDS: Array[String] = ["caster", "solid", "solid:flip", "multi", "multi:built", "house", "melt", "multi:plain", "built", "smudge", "leaf", "leaf:0", "leaf:1", "leaf:2", "leaf:3", "leaf:4", "multi:0", "multi:1", "multi:2", "multi:3", "multi:4"]

var _todo: Array[Callable] = []


func _ready() -> void:
	for m in ALONE:
		_todo.append(_alone.bind(G.mat(m)))
	_todo.append(_alone.bind(Fx._flat(Color.WHITE)))
	_todo.append(_alone.bind(Fx._flat(Color.WHITE, 1.0)))
	for m in CROWDS:
		_todo.append(_crowd.bind(G.mat(m)))
	for name in ["trees", "groves", "homes"]:
		_todo.append(_crowd.bind(Scape.mat(name)))
	for step in 4:
		_todo.append(_figures.bind(step))
	_todo.append(_body.bind("person", 0))
	_todo.append(_body.bind("person:hand", 0))
	for i in 2:
		_todo.append(_body.bind("", i))
	_todo.append(_body.bind("solid:skin", 0))
	_todo.append(_body.bind("person", 0, "man1_far"))
	for i in 2:
		_todo.append(_body.bind("", i, "man1_far"))


## Приготовить ещё немного, не дольше limit мкс. true - всё стоит перед глазами.
func step(limit: int) -> bool:
	var t := Time.get_ticks_usec()
	while not _todo.is_empty() and Time.get_ticks_usec() - t < limit:
		(_todo.pop_back() as Callable).call()
	return _todo.is_empty()


func _put(n: Node3D) -> void:
	n.position = Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), -2.0)
	n.scale = Vector3.ONE * 0.01
	add_child(n)


static var _kinds: Array[Mesh] = []


## По одной сетке на каждый склад вершин: краска собирается отдельно на каждый. Все модели набора и слепленная в игре.
static func _forms() -> Array[Mesh]:
	if _kinds.is_empty():
		var s := Shaped.Soup.new()
		Shaped.tube(s, PackedVector3Array([Vector3.ZERO, Vector3.RIGHT]), [Vector3.UP, Vector3.UP], [Vector3.BACK, Vector3.BACK], Color.WHITE, 0.0, 4)
		var seen := {}
		for m: Mesh in [Shaped.to_mesh(s)] + G._models.values():
			if m is ArrayMesh and m.get_surface_count() > 0 and not seen.has((m as ArrayMesh).surface_get_format(0)):
				seen[(m as ArrayMesh).surface_get_format(0)] = true
				_kinds.append(m)
	return _kinds


func _alone(m: Material) -> void:
	for f in _forms():
		var n := MeshInstance3D.new()
		n.mesh = f
		n.material_override = m
		Shade.cast(n, true)  # и в снимок теней тоже
		_put(n)


func _crowd(m: Material) -> void:
	for f in _forms():
		for paint: bool in [false, true]:
			var n := MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = paint
			mm.mesh = f
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			n.multimesh = mm
			n.material_override = m
			Shade.cast(n, true)
			_put(n)


func _figures(step_: int) -> void:
	var n := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Figures.body_mesh("man1", step_ > 1)
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	n.multimesh = mm
	n.material_override = Figures.mat(step_)
	Shade.cast(n, step_ < 2)
	_put(n)


## Живое тело с костями. Пустой материал - одно из двух тающих.
func _body(material: String, melt: int, shape := "") -> void:
	var sk := Limbs.new()
	sk.setup("man1", G.meta.rig, G.meta.parent, material if material != "" else "person")
	if material == "":
		sk.mi.material_override = Limbs.melts()[melt]
	if shape != "":
		sk.mi.mesh = G.people(shape)
	_put(sk)
