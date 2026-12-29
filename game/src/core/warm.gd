class_name Warm
extends Node3D
## Краски, которых за дощечкой загрузки ещё не видно: одежда, дальние фигуры, тающее тело, стекло, лодка, лава. Видеочип телефона
## собирает каждую при первом показе и встаёт на десятые доли секунды, поэтому показываем по крошке каждой, пока дощечка не ушла.
## Глаза в это время видят только их, а не мир: краски собираются по одной-две за кадр, и шкала идёт.

const LAYER := 1 << 18  # слой, который видно только за дощечкой
## Материалы G.mat по сеткам: одни рисуются порознь, другие множеством.
const ALONE: Array[String] = ["caster", "solid", "solid:hand", "solid:flip", "solid:liq", "solid:skin", "multi", "multi:built", "multi:ship", "solid:ship", "house", "built", "clean", "lite", "fused", "glass", "bilge", "lid", "lava", "halo", "smudge", "leaf_near", "leaf", "turf", "bare", "edge", "rock", "terrain", "terrain_far:mid", "terrain_far:far", "water", "water_wake", "water_hull", "water_mid", "water_mid_wake", "water_mid_hull", "water_mid_thick", "water_far", "water_far_thick", "water_far_gale", "water_far_thick_gale"]
const CROWDS: Array[String] = ["caster", "solid", "solid:flip", "multi", "multi:built", "house", "melt", "multi:plain", "built", "clean", "lite", "smudge", "grass", "leaf", "leaf:0", "leaf:1", "leaf:2", "leaf:3", "leaf:4", "multi:0", "multi:1", "multi:2", "multi:3", "multi:4"]

const LATER: Array[String] = ["sky", "dive", "view", "person", "person:hand", "water_far:early", "water_far_thick:sea"]  # эти мир заводит сам, но прочесть их стоит раньше

var _todo: Array[Callable] = []
var _all := 1
var _batch := 1.0  # сколько крошек показать в этом кадре: быстро идёт - больше, кадр затянулся - снова по одной
var _last := 0
var _shown: Array = []  # [узел, сколько кадров на виду]


func _ready() -> void:
	for f in _forms():
		for m in ALONE:
			_todo.append(_alone.bind(m, f))
		for m in CROWDS + (["far:trees", "far:groves", "far:homes"] as Array[String]):
			for paint: bool in [false, true]:
				_todo.append(_crowd.bind(m, f, paint))
	for m: String in ["fx", "fx:glow"]:
		_todo.append(_alone.bind(m, _forms()[0]))
	for step_ in 4:
		_todo.append(_figures.bind(step_))
	for shape: String in ["", "man1_far"]:
		_todo.append(_body.bind("person", 0, shape))
		for i in 2:
			_todo.append(_body.bind("", i, shape))
	_todo.append(_body.bind("person:hand", 0))
	_todo.append(_body.bind("solid:skin", 0))
	_todo.reverse()  # берут с конца
	_all = _todo.size()


## Завести все материалы по одному: чтение шейдера с картинками стоит кадра, а десяток разом - остановки. Шаги зовёт меню.
static func paints() -> Array[Callable]:
	var out: Array[Callable] = []
	for m in ALONE + CROWDS + LATER + (["far:trees", "far:groves", "far:homes", "fx", "fx:glow"] as Array[String]):
		out.append(func() -> void: _paint(m))
	for i in 4:
		out.append(func() -> void: Figures.mat(i))
	out.append(func() -> void: Limbs.melts())
	return out


## Сколько уже показано, 0..1.
func done() -> float:
	return 1.0 - float(_todo.size()) / _all


## Показать ещё немного: по длине прошлого кадра видно, дорого ли это видеочипу. true - показано всё.
func step(limit: int) -> bool:
	var t := Time.get_ticks_usec()
	var took := (t - _last) / 1000.0 if _last > 0 else 100.0
	_last = t
	_batch = 1.0 if took > 40.0 else minf(_batch * (1.6 if took < 25.0 else 1.0), 24.0)
	for q: Array in _shown.duplicate():
		q[1] += 1
		if int(q[1]) > 3:
			(q[0] as Node).queue_free()
			_shown.erase(q)
	for i in int(_batch):
		if _todo.is_empty() or Time.get_ticks_usec() - t > limit:
			break
		(_todo.pop_back() as Callable).call()
	return _todo.is_empty() and _shown.is_empty()


func _put(n: Node3D, own: GeometryInstance3D, shade := true) -> void:
	n.position = Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), -2.0)
	n.scale = Vector3.ONE * 0.01
	own.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	own.layers = LAYER | (Shade.LAYER if shade else 0)  # и в снимок теней тоже
	add_child(n)
	_shown.append([n, 0])


static func _paint(name: String) -> Material:
	if name.begins_with("far:"):
		return Scape.mat(name.trim_prefix("far:"))
	return G.mat(name) if not name.begins_with("fx") else Fx._flat(Color.WHITE, 1.0 if name.ends_with("glow") else 0.0)


static var _kinds: Array[Mesh] = []


## По одной сетке на каждый склад вершин: краска собирается отдельно на каждый. Все модели набора и слепленная в игре.
static func _forms() -> Array[Mesh]:
	if _kinds.is_empty():
		var s := Shaped.Soup.new()
		Shaped.tube(s, PackedVector3Array([Vector3.ZERO, Vector3.RIGHT]), [Vector3.UP, Vector3.UP], [Vector3.BACK, Vector3.BACK], Color.WHITE, 0.0, 4)
		var seen := {}
		for m: Mesh in [Shaped.to_mesh(s)] + G.meshes():
			if m is ArrayMesh and m.get_surface_count() > 0 and not seen.has((m as ArrayMesh).surface_get_format(0)):
				seen[(m as ArrayMesh).surface_get_format(0)] = true
				_kinds.append(m)
	return _kinds


func _alone(m: String, f: Mesh) -> void:
	var n := MeshInstance3D.new()
	n.mesh = f
	n.material_override = _paint(m)
	_put(n, n)


func _crowd(m: String, f: Mesh, paint: bool) -> void:
	var n := G.many()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = paint
	mm.mesh = f
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	n.multimesh = mm
	n.material_override = _paint(m)
	_put(n, n)


func _figures(step_: int) -> void:
	var n := G.many()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Figures.body_mesh("man1", step_ > 1)
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	n.multimesh = mm
	n.material_override = Figures.mat(step_)
	_put(n, n, step_ < 2)


## Живое тело с костями. Пустой материал - одно из двух тающих.
func _body(material: String, melt: int, shape := "") -> void:
	var sk := Limbs.new()
	sk.setup("man1", G.meta.rig, G.meta.parent, material if material != "" else "person")
	if material == "":
		sk.mi.material_override = Limbs.melts()[melt]
	if shape != "":
		sk.mi.mesh = G.people(shape)
	_put(sk, sk.mi)
