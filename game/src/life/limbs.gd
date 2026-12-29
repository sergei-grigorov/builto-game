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
	var rest := PackedVector3Array()
	for b in bones.size():
		rest.append(get_bone_rest(b).origin)
	_pose.setup(self, rest)
	if _idx.has("legL") and _idx.has("hips"):
		_pose.track(PackedInt32Array(["hips", "legL", "legR", "chest", "armL", "armR", "head"].map(func(q: String) -> int: return _idx.get(q, -1))))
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


# Поза считается в ядре, а скелету отдаётся, когда разницу видно, см. BuiltoPose: любая тронутая кость заставляет движок заново сложить весь
# скелет, вещи в руках и шкуру на видеочипе, а дыхание стоящего поодаль - сотые доли точки экрана.
var _pose := BuiltoPose.new()
var _now: Array[Quaternion]:  # поза, какая должна быть; проверкам
	get:
		return _pose.wanted()
var _put: Array[Quaternion]:  # какая отдана скелету
	get:
		return _pose.given()
var _fine: float:  # четверть точки экрана на таком удалении, рад и м; 0 - удаление неизвестно, отдаётся всё
	get:
		return _pose.fine()
var _late_fine: float:  # при какой точности придержано
	get:
		return _pose.late_fine()


## Повернуть кость; k - насколько быстро, 1 - сразу.
func pose(b: String, r: Vector3, k: float) -> void:
	if _pose.pose(_idx[b], r, k):
		_stir()


## Поставить кость в этот поворот.
func turn_to(i: int, q: Quaternion) -> void:
	if _pose.turn_to(i, q):
		_stir()


## Человек идёт или просто стоит: все кости одним вызовом, см. BuiltoPose.walk.
func walk(k: float, head_k: float, s: float, swing: float, a: float, run: float, leg: float, sole: float, look: float, tm: float, carry: int) -> void:
	if _pose.walk(k, head_k, s, swing, a, run, leg, sole, look, tm, carry):
		_stir()


## То же вместе с самим шагом, см. BuiltoPose.stroll. Отдаёт новое место ноги в круге.
func stroll(dt: float, sp: float, phase: float, snap: bool, leg: float, sole: float, look: float, tm: float, carry: int) -> float:
	var got := _pose.stroll(dt, sp, phase, snap, leg, sole, look, tm, carry)
	if got.y > 0.0:
		_stir()
	return got.x


## Как повёрнута кость.
func turned(b: String) -> Quaternion:
	return _pose.turned(_idx[b])


## Поза на экране сменилась: живую тень рядом пора снять заново.
func _stir() -> void:
	if mi != null and mi.layers & Shade.LIVE:
		Shade.stir = Engine.get_process_frames()


## Отдать скелету всё придержанное.
func settle() -> void:
	if _pose.settle():
		_stir()


## Сдвиг кости от её места - для приседа и подскока.
func shift(b: String, v: Vector3, k: float) -> void:
	if _pose.shift(_idx[b], v, k):
		_stir()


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
	if _pose.set_fine(dist * deg_to_rad(G.player.camera.fov) / 4320.0):  # 1080 строк на экран, четверть строки
		_stir()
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


## Тело в этой позе гранями, сразу: прогонам. В игре - known, она главный поток не держит.
func still(m: Mesh) -> PackedVector3Array:
	return Limbs.cast(range(m.get_surface_count()).map(func(s: int) -> Array: return m.surface_get_arrays(s)), stance())


## Где сейчас кости: с этим позу лепят и в другом потоке.
func stance() -> Array[Transform3D]:
	settle()
	var to: Array[Transform3D] = []
	for b in names.size():
		to.append(get_bone_global_pose(b) * Transform3D(Basis.IDENTITY, -joints[b]))
	return to


static var _known := {}  # тело -> его точки, кости и веса; null - их ещё спрашивают


## Точки тела, если они уже есть. Нет - их спросит рабочий поток: главный ждал бы видеосервер до конца кадра.
static func known(m: Mesh) -> Array:
	var had: Variant = _known.get(m)
	if had != null:
		return had
	if not _known.has(m):
		if _known.size() > 120:
			_known.clear()
		_known[m] = null
		G.job(func() -> void:
			var got := range(m.get_surface_count()).map(func(s: int) -> Array: return m.surface_get_arrays(s))
			_told.call_deferred(m, got), false, Vector3.INF, false)
	return []


static func _told(m: Mesh, got: Array) -> void:
	if _known.has(m):
		_known[m] = got


static func cast(all: Array, to: Array[Transform3D]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for a: Array in all:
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
