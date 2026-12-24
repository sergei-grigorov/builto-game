class_name SitePile
extends StaticBody3D
## Куча у стройки в деревне: твёрдая, об неё спотыкаются, и подходящее бревно, доска или камень ложится в неё,
## а не проваливается насквозь. Сколько чего лежит, решает артель (Crew), здесь только вид и место.

const PER := 5  # в нижнем ряду
const MOST := 15
const SIZE: Dictionary = {"log": Vector3(3.0, 0.27, 0.27), "bamboo": Vector3(3.0, 0.12, 0.12), "block": Vector3(0.52, 0.28, 0.32), "adobe": Vector3(0.52, 0.28, 0.32)}
const LOOK: Dictionary = {"log": "p_log1", "block": "p_block", "adobe": "p_adobe", "bamboo": "p_bamboo"}

var crew: Object  # артель деревни или лесоповал: raw(), store(), gift(), v
var _view := MultiMeshInstance3D.new()
var _box := CollisionShape3D.new()
var _n := -1
var _at := Vector3.INF


func _init(of: Object) -> void:
	crew = of
	collision_layer = G.LAYER_BUILD
	collision_mask = 0
	_view.multimesh = MultiMesh.new()
	_view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_view.material_override = G.mat("multi:built")
	Shade.cast(_view, true)
	add_child(_view)
	_box.shape = BoxShape3D.new()
	_box.disabled = true
	add_child(_box)


## Место i-й штуки в осях кучи: длинное лежит пирамидой, камень и саман - рядами.
static func spot(m: String, i: int) -> Vector3:
	var s: Vector3 = SIZE[m]
	if m in ["block", "adobe"]:
		return Vector3((i % PER - 2) * s.x * 1.03, (i / PER + 0.5) * s.y, 0)
	var row := 0
	var k := i
	while k >= PER - row and row < PER - 1:
		k -= PER - row
		row += 1
	return Vector3(0, (row + 0.5) * s.y * 0.9, (k - (PER - row - 1) * 0.5) * s.z * 1.04)


func show_pile(m: String, pile: float) -> void:
	var n := clampi(ceili(pile / Crew.STEP), 0, MOST)
	if n == _n and _at != Vector3.INF:
		return
	if _n <= 0:
		_at = crew.store()  # пока лежит, никуда не переезжает
	_n = n
	global_transform = Transform3D(Basis.IDENTITY, _at)
	var s: Vector3 = SIZE[m]
	var mm := _view.multimesh
	mm.instance_count = 0
	mm.mesh = G.mesh(LOOK[m])
	mm.instance_count = n
	var box := AABB()
	for i in n:
		var p := spot(m, i)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(s), p))
		var a := AABB(p - s * 0.5, s)
		box = a if i == 0 else box.merge(a)
	_box.disabled = n == 0
	if n > 0:
		(_box.shape as BoxShape3D).size = box.size
		_box.position = box.get_center()


## Берут ли сюда такое.
func takes(id: String) -> bool:
	return Crew.WORTH.has(id) and _n < MOST


## Куда ляжет следующая штука.
func plan(st: Dictionary) -> Dictionary:
	var m: String = crew.raw()
	var size := G.loose.size_of(st)
	var p := spot(m, _n)
	p.y += (size.y - (SIZE[m] as Vector3).y) * 0.5
	return {"xf": global_transform * Transform3D(Basis.IDENTITY, p), "size": size, "still": true, "heap": self}
