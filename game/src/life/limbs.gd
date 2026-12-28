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
	_now.clear()
	_put.clear()
	_at.clear()
	_stood.clear()
	for b in bones.size():
		_now.append(Quaternion.IDENTITY)
		_put.append(Quaternion.IDENTITY)
		_at.append(get_bone_rest(b).origin)
		_stood.append(get_bone_rest(b).origin)
	mi = MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = G.mat(material)
	Shade.cast(mi, true, false, true)
	add_child(mi)
	mi.skin = create_skin_from_rest_transforms()
	mi.skeleton = mi.get_path_to(self)
	mi.extra_cull_margin = 0.6


func joint(b: String) -> Vector3:
	return joints[_idx[b]]


# Поза считается здесь, а скелету отдаётся, когда разницу видно. Любая тронутая кость заставляет движок заново сложить весь скелет, вещи в руках
# и шкуру на видеочипе, а дыхание стоящего поодаль - сотые доли точки экрана. Ошибка не копится: сглаживание идёт по своей позе, не по отданной.
var _now: Array[Quaternion] = []  # поза, какая должна быть
var _put: Array[Quaternion] = []  # какая отдана скелету
var _at: PackedVector3Array  # то же про места костей
var _stood: PackedVector3Array
var _fine := 0.0  # четверть точки экрана на таком удалении, рад и м; 0 - удаление неизвестно, отдаётся всё
var _late := false  # есть неотданное
var _late_fine := 0.0  # при какой точности придержано
var _moved := -1  # кадр, в котором скелет уже тронут: остальные кости идут следом сразу


## Повернуть кость; k - насколько быстро, 1 - сразу.
func pose(b: String, r: Vector3, k: float) -> void:
	var i: int = _idx[b]
	turn_to(i, _now[i].slerp(Quaternion.from_euler(r), k) if k < 1.0 else Quaternion.from_euler(r))


## Поставить кость в этот поворот.
func turn_to(i: int, q: Quaternion) -> void:
	_now[i] = q
	if _fine > 0.0 and _moved != Engine.get_process_frames():
		if (q - _put[i]).length_squared() < _fine * _fine * 0.25:  # разность кватернионов - половина угла
			_hold()
			return
		_moved = Engine.get_process_frames()
		settle()
	if _put[i] != q:
		_stir()
	_put[i] = q
	set_bone_pose_rotation(i, q)


## Как повёрнута кость.
func turned(b: String) -> Quaternion:
	return _now[_idx[b]]


## Поза на экране сменилась: живую тень рядом пора снять заново.
func _stir() -> void:
	if mi != null and mi.layers & Shade.LIVE:
		Shade.stir = Engine.get_process_frames()


func _hold() -> void:
	if not _late:
		_late = true
		_late_fine = _fine


## Отдать скелету всё придержанное.
func settle() -> void:
	if not _late:
		return
	_late = false
	_stir()
	for i in _now.size():
		if _put[i] != _now[i]:
			_put[i] = _now[i]
			set_bone_pose_rotation(i, _now[i])
		if _stood[i] != _at[i]:
			_stood[i] = _at[i]
			set_bone_pose_position(i, _at[i])


## Сдвиг кости от её места - для приседа и подскока.
func shift(b: String, v: Vector3, k: float) -> void:
	var i: int = _idx[b]
	var p := _at[i].lerp(get_bone_rest(i).origin + v, k)
	_at[i] = p
	if _fine > 0.0 and _moved != Engine.get_process_frames():
		if p.distance_squared_to(_stood[i]) < _fine * _fine:
			_hold()
			return
		_moved = Engine.get_process_frames()
		settle()
	if _stood[i] != p:
		_stir()
	_stood[i] = p
	set_bone_pose_position(i, p)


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
	_fine = dist * deg_to_rad(G.player.camera.fov) / 4320.0  # 1080 строк на экран, четверть строки
	if _late and _fine < _late_fine * 0.5:
		settle()  # подошли ближе, а позу больше никто не меняет: лежит или спит
	var cast := dist < Shade.REACH + 5.0  # дальше тень растаяла: в снимок теней такое тело не идёт
	var want := (0 if shut else 1) | (Shade.LIVE if cast else 0)
	if want != mi.layers:
		mi.layers = want
		mi.visible = want != 0
	var on := dist < edge * (1.0 if _far else 1.18)
	if on == _far and (not on or not _name.begins_with("w:") or Dress.soon(_name)):
		_far = not on
		mi.mesh = G.people(_name + ("_far" if _far else ""))
		_dissolve(G.people(_name + ("" if _far else "_far")))
	_met = true


const MELT := 0.45  # за сколько секунд одно тело проступает сквозь другое
var _met := false  # уже показывался: первую подмену, пока его ещё никто не видел, растягивать незачем
var _old: MeshInstance3D = null
static var _melts: Array[ShaderMaterial] = []


static func melts() -> Array[ShaderMaterial]:
	if _melts.is_empty():
		var code: String = (load("res://shaders/person.gdshader") as Shader).code
		code = code.replace("#include \"", "#include \"res://shaders/").replace("res://shaders/res://", "res://")  # у собранного на ходу нет своей папки
		code = code.replace("void vertex() {", "instance uniform float melt = 0.0;\nuniform bool gone;\n\nvoid vertex() {")
		code = code.replace("void fragment() {", "void fragment() {\n\tif (!for_shade(CAMERA_VISIBLE_LAYERS) && (melt > fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.0671106, 0.0058372))))) == gone) discard;")
		var sh := Shader.new()
		sh.code = code
		for gone: bool in [false, true]:
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("gone", gone)
			_melts.append(m)
	return _melts


## Человек сменил подробность: прежнее тело тает, новое проступает по тому же зерну. Точки выбрасывать видеочипу дорого, поэтому особый
## материал надет только на эти полсекунды, а сам он - тот же шейдер person с двумя добавками.
func _dissolve(was: Mesh) -> void:
	if not _met or _old != null or mi.material_override != G.mat("person") or not mi.is_visible_in_tree():
		return
	_old = MeshInstance3D.new()
	_old.mesh = was
	_old.material_override = melts()[1]
	Shade.cast(_old, false)
	add_child(_old)
	_old.skin = mi.skin
	_old.skeleton = mi.skeleton
	_old.extra_cull_margin = mi.extra_cull_margin
	for k: String in ["shirt", "pants", "skin", "hair", "hat"]:
		var c: Variant = G.dyed(mi, k)
		if c != null:
			G.dye(_old, k, c)
	mi.material_override = melts()[0]
	var set_ := func(x: float) -> void:
		mi.set_instance_shader_parameter("melt", x)
		_old.set_instance_shader_parameter("melt", x)
	set_.call(0.0)
	var t := create_tween()
	t.tween_method(set_, 0.0, 1.0, MELT)
	t.tween_callback(func() -> void:
		mi.material_override = G.mat("person")
		_old.queue_free()
		_old = null)


## Подробное тело, каким бы ни показывали сейчас.
func fine() -> Mesh:
	return G.people(_name)


## Тело в этой позе гранями, по три точки. m - подробное или простое тело тех же костей.
func still(m: Mesh) -> PackedVector3Array:
	settle()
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
