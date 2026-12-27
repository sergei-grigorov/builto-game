class_name Flock
extends Node3D
## Птицы и рыбы одной сеткой на вид: по вызову отрисовки на каждую рыбку выходило дороже самой рыбки.
## Кто за спиной, в множество не попадает.

const NEAR := 12.0  # до скольких метров самые подробные
const FAR := 30.0
const MIRROR := Transform3D(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3.ZERO)

var _sets: Dictionary = {}  # модель, ступень и сторона -> узел
var _fill: Dictionary = {}  # то же -> где стоят в этом кадре
var _eye := Vector3.ZERO
var _look := Vector3.FORWARD


func _init() -> void:
	process_priority = 5  # после того, как все сдвинулись
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(_dt: float) -> void:
	if G.player == null:
		return
	draw(G.fauna.birds, G.fauna.fishes)


func draw(birds: Array[Bird], fishes: Array[Fish]) -> void:
	for k: String in _fill:
		(_fill[k] as Array).clear()
	var cam := G.player.camera.global_transform
	_eye = cam.origin
	_look = -cam.basis.z
	for b in birds:
		if is_instance_valid(b) and not b.is_queued_for_deletion() and _ahead(b.global_position, 1.0):
			var x := b.global_transform
			_put(b.body, x, false)
			_put(b.wing, x * Transform3D(Basis(Vector3.BACK, b.flap), Vector3.ZERO), false)
			_put(b.wing, x * Transform3D(Basis.from_scale(Vector3(-1, 1, 1)) * Basis(Vector3.BACK, b.flap), Vector3.ZERO), true)
	for f in fishes:
		if is_instance_valid(f) and not f.is_queued_for_deletion() and _ahead(f.global_position, 1.0 if not f.shark else 3.0):
			var x := f.global_transform
			_put(f.model, Transform3D(x.basis * f.size, x.origin), false)
	for k: String in _fill:
		_send(k, _fill[k])


func _ahead(p: Vector3, r: float) -> bool:
	return (p - _eye).dot(_look) > -r


func _put(model: String, x: Transform3D, flip: bool) -> void:
	var d := _eye.distance_to(x.origin)
	var k := "%s|%d|%s" % [model, 0 if d < NEAR else 1 if d < FAR else 2, "-" if flip else ""]
	if not _fill.has(k):
		_fill[k] = [] as Array[Transform3D]
	(_fill[k] as Array).append(x)


func _send(k: String, list: Array) -> void:
	var n: MultiMeshInstance3D = _sets.get(k)
	if n == null:
		if list.is_empty():
			return
		var a := k.split("|")
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Coarse.mesh(a[0], [0.0, NEAR, FAR][int(a[1])])
		n = MultiMeshInstance3D.new()
		n.multimesh = mm
		n.material_override = G.mat("solid:flip" if a[2] == "-" else "solid")
		Shade.cast(n, false)
		if a[2] == "-":
			n.transform = MIRROR  # левое крыло - отражение правого: грани движок выворачивает по узлу, а не по каждому в множестве
		add_child(n)
		_sets[k] = n
	n.visible = not list.is_empty()
	if list.is_empty():
		return
	if n.multimesh.instance_count < list.size():
		n.multimesh.instance_count = list.size() + 4
	for i in list.size():
		n.multimesh.set_instance_transform(i, MIRROR * (list[i] as Transform3D) if k.ends_with("-") else list[i])
	n.multimesh.visible_instance_count = list.size()


## Сколько узлов рисуется сейчас: проверкам.
func calls() -> int:
	return _sets.values().filter(func(n: Node3D) -> bool: return n.visible).size()
