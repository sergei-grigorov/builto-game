class_name Limbs
extends Skeleton3D
## Гладкое тело с костями: люди и звери. Кости поворачивает код, вдали тело сменяется простым.

var mi: MeshInstance3D
var names: Array = []
var joints: PackedVector3Array
var _name := ""
var _far := false
var _idx: Dictionary = {}


## name - имя тела в наборе, bones и parents - кости и кто на ком держится.
func setup(name: String, bones: Array, parents: Dictionary, material: String) -> void:
	_name = name
	names = bones
	var m := G.people(name)
	joints = m.get_meta("joints")
	for b in bones.size():
		_idx[bones[b]] = b
		add_bone(bones[b])
	for b in bones.size():
		var q: int = _idx.get(parents.get(bones[b], ""), -1)
		if q >= 0:
			set_bone_parent(b, q)
		set_bone_rest(b, Transform3D(Basis.IDENTITY, joints[b] - (joints[q] if q >= 0 else Vector3.ZERO)))
	reset_bone_poses()
	mi = MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = G.mat(material)
	Shade.cast(mi, true)
	add_child(mi)
	mi.skin = create_skin_from_rest_transforms()
	mi.skeleton = mi.get_path_to(self)
	mi.extra_cull_margin = 0.6


func joint(b: String) -> Vector3:
	return joints[_idx[b]]


## Повернуть кость; k - насколько быстро, 1 - сразу.
func pose(b: String, r: Vector3, k: float) -> void:
	var i: int = _idx[b]
	set_bone_pose_rotation(i, get_bone_pose_rotation(i).slerp(Quaternion.from_euler(r), k) if k < 1.0 else Quaternion.from_euler(r))


## Сдвиг кости от её места - для приседа и подскока.
func shift(b: String, v: Vector3, k: float) -> void:
	var i: int = _idx[b]
	var rest := get_bone_rest(i).origin + v
	set_bone_pose_position(i, get_bone_pose_position(i).lerp(rest, k))


## Без шкуры: у кого она пухлая, руном, под ней другое тело. Мясо красное.
func strip(kind: String) -> void:
	if G._people.has("a_" + kind + "_bare"):
		become("a_" + kind + "_bare")
	mi.set_instance_shader_parameter("tint", Color(0.95, 0.42, 0.36))


## Другое тело на тех же костях.
func become(name: String) -> void:
	_name = name
	mi.mesh = G.people(_name + ("_far" if _far else ""))


func near(on: bool) -> void:
	if on == _far:
		_far = not on
		mi.mesh = G.people(_name + ("_far" if _far else ""))


## Шаг: какой частью круга живёт нога, чтобы стопа не скользила. leg - длина ноги, swing - размах.
static func turn(dist: float, leg: float, swing: float) -> float:
	return dist * TAU / maxf(0.05, 4.0 * leg * sin(swing))
