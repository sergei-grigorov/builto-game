class_name Limbs
extends Skeleton3D
## Гладкое тело с костями: люди и звери. Кости поворачивает код, вдали тело сменяется простым.

var mi: MeshInstance3D
var names: Array = []
var joints: PackedVector3Array
var _name := ""
var _far := false
var lazy := false  # подробное тело складывать в стороне, а до того показывать простое: см. Dress.soon
var shut := false  # закрыт от глаз: рисовать незачем, а тень из-за угла видна
var _idx: Dictionary = {}


## name - имя тела в наборе, bones и parents - кости и кто на ком держится.
func setup(name: String, bones: Array, parents: Dictionary, material: String) -> void:
	_name = name
	names = bones
	_wait()
	var m := G.people(name + ("_far" if _far else ""))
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
	_wait()
	mi.mesh = G.people(_name + ("_far" if _far else ""))


func _wait() -> void:
	if lazy and not _far and _name.begins_with("w:") and not Dress.soon(_name):
		_far = true


## Близко ли глаза. Обратно к простому телу - на пару шагов дальше, чем к подробному: на границе никто не мигает.
func near(dist: float, edge: float) -> void:
	var cast := dist < Shade.REACH + 5.0  # дальше тень растаяла: в снимок теней такое тело не идёт
	var want := (0 if shut else 1) | (Shade.LAYER if cast else 0)
	if want != mi.layers:
		mi.layers = want
		mi.visible = want != 0
	var on := dist < edge * (1.0 if _far else 1.18)
	if on == _far and (not on or not _name.begins_with("w:") or Dress.soon(_name)):
		_far = not on
		mi.mesh = G.people(_name + ("_far" if _far else ""))


## Тело в этой позе гранями, по три точки. m - подробное или простое тело тех же костей.
func still(m: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	var to: Array[Transform3D] = []
	for b in names.size():
		to.append(get_bone_global_pose(b) * Transform3D(Basis.IDENTITY, -joints[b]))
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var n := bones.size() / v.size()
		var p := PackedVector3Array()
		p.resize(v.size())
		for i in v.size():
			var q := Vector3.ZERO
			for k in n:
				var f := w[i * n + k]
				if f > 0.01:
					q += to[bones[i * n + k]] * v[i] * f
			p[i] = q
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in idx:
			out.append(p[i])
	return out


## Шаг: какой частью круга живёт нога, чтобы стопа не скользила. leg - длина ноги, swing - размах.
static func turn(dist: float, leg: float, swing: float) -> float:
	return dist * TAU / maxf(0.05, 4.0 * leg * sin(swing))
