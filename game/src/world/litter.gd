class_name Litter
extends Node3D
## Одинаковые вещи, что легли и не шевелятся, рисуются одной сеткой на клетку: сложенные у костра поленья были по три вызова отрисовки каждое.
## Тела остаются у вещей, меняется только то, кто рисует. Вещь тронули - она тут же рисует себя сама.

const SIDE := 8.0

var _sets: Dictionary = {}  # [сетка, приподнятость, клетка] -> {ids, node, spots}


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Кого можно рисовать вместе: лежит, целая, своей краски и огонька на ней нет.
static func calm(b: LooseItem) -> bool:
	var m := b._mi
	if not b.freeze or m == null:
		return false
	var tint: Variant = G.dyed(m, "tint")
	return not b.towed and m.mesh != null and m.get_child_count() == 0 and m.material_override == G.mat("solid") and (tint == null or tint == Color.WHITE or tint == LooseItem.BLACK) and not b.st.get("lit", false) and not b.is_queued_for_deletion()


var _by: Dictionary = {}  # кто с кем лежит, пока идёт обход
var _redo: Array = []  # кучки, которые собрать заново: [ключ, номера], по одной за кадр


## Обход вещей, см. Loose: очередную - в её кучку.
func sort(b: LooseItem) -> void:
	if calm(b):
		var c := b.global_position / SIDE
		var k := [b._mi.mesh, snappedf(float(G.dyed(b._mi, "lift")), 0.02), Vector3i(floori(c.x), floori(c.y), floori(c.z)), b.st.has("soot")]
		(_by.get_or_add(k, []) as Array).append(b.get_instance_id())


## Обошли всех: какие кучки стали другими.
func gather() -> void:
	_redo.clear()
	for k: Array in _sets:
		if not _by.has(k):
			_redo.append([k, []])
	for k: Array in _by:
		if _sets.has(k) and _sets[k].ids != _by[k] or not _sets.has(k) and (_by[k] as Array).size() > 1:
			_redo.append([k, _by[k]])
	_by = {}
	_cast()


## Собрать заново одну кучку. Все разом были рывком дважды в секунду: у обвала их ложится полторы сотни вещей. Ложь - больше нечего.
func step() -> bool:
	if _redo.is_empty():
		return false
	var q: Array = _redo.pop_back()
	_free(q[0])
	var list := []
	for id: int in q[1]:
		var b := instance_from_id(id) as LooseItem
		if b != null and b.is_inside_tree() and b.packed.is_empty() and calm(b):  # пока ждали очереди, её могли взять
			list.append(b)
	if list.size() > 1:
		_make(q[0], list)
	return true


func _cast() -> void:
	var eye := G.player.global_position
	for k: Array in _sets:
		var n: MultiMeshInstance3D = _sets[k].node
		var cast := eye.distance_to((Vector3(k[2]) + Vector3.ONE * 0.5) * SIDE) < Shade.REACH + SIDE
		if cast != (n.layers & Shade.LAYER != 0):
			Shade.cast(n, cast)


func _make(k: Array, list: Array) -> void:
	var at: Array[Transform3D] = []
	var spots: Array[Transform3D] = []
	var ids: Array = []
	for b: LooseItem in list:
		at.append(b._mi.global_transform)
		ids.append(b.get_instance_id())
		if b._smudge:
			spots.append(b._smudge.global_transform)
			b._smudge.visible = false
		b._mi.visible = false
		b.packed = k
		b.set_meta("lay", b.global_transform)  # о сдвиге тело узнаёт само: по тому же оповещению движок ведёт за узлом физику, и выключать его нельзя
	var n := _crowd(k[0], G.mat("solid"), at)
	n.set_instance_shader_parameter("lift", k[1])
	if k[3]:
		n.set_instance_shader_parameter("tint", LooseItem.BLACK)
	Shade.cast(n, true)
	var s: MultiMeshInstance3D = null
	if not spots.is_empty():
		s = _crowd(LooseItem._spot(), G.mat("smudge"), spots)
		s.visibility_range_end = 16.0 + SIDE  # пятно тает к шестнадцати метрам само
		Shade.cast(s, false)
	_sets[k] = {"ids": ids, "node": n, "spots": s}


func _crowd(m: Mesh, paint: Material, at: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var n := G.many()
	n.multimesh = mm
	n.material_override = paint
	add_child(n)
	return n


## Вещь тронули, забрали или перекрасили: вся её кучка снова рисует себя сама, до следующего сбора.
func out(b: LooseItem) -> void:
	if not b.packed.is_empty():
		_free(b.packed)


## Движок сообщает о месте и тогда, когда оно прежнее. Настоящий сдвиг - лежачую передвинули руками.
func moved(b: LooseItem) -> void:
	if not (b.get_meta("lay", Transform3D()) as Transform3D).is_equal_approx(b.global_transform):
		out(b)


func _free(k: Array) -> void:
	var q: Dictionary = _sets.get(k, {})
	if q.is_empty():
		return
	_sets.erase(k)
	for id: int in q.ids:
		var b := instance_from_id(id) as LooseItem
		if b:
			b.packed = []
			if is_instance_valid(b._mi):
				b._mi.visible = true
			if is_instance_valid(b._smudge):
				b._smudge.visible = true
	for n: Node3D in [q.node, q.spots]:
		if n:
			n.visible = false
			n.queue_free()


## Сколько вещей сейчас рисуется вместе и сколькими сетками: проверкам.
func count() -> Vector2i:
	var n := 0
	for k: Array in _sets:
		n += (_sets[k].ids as Array).size()
	return Vector2i(n, _sets.size())
