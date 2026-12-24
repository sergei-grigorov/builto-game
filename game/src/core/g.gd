class_name G
## Общая доска: ссылки на части игры и мелкие помощники. Всё живёт, пока открыт мир.

const LAYER_TERRAIN := 1
const LAYER_BUILD := 2
const LAYER_TREE := 4
const LAYER_BODY := 8  # звери, люди, игрок
const LAYER_LOOSE := 16  # вещи и обломки
const LAYER_VEHICLE := 32
const LAYER_AREA := 64
const SOLID := LAYER_TERRAIN | LAYER_BUILD | LAYER_TREE | LAYER_VEHICLE

static var tree: SceneTree
static var game: Node3D
static var world: BuiltoWorld
static var terrain: Terrain
static var flora: Flora
static var water: Water
static var sky: Sky3D
static var build: Build
static var loose: Loose
static var fires: Fires
static var fauna: Fauna
static var folk: Folk
static var trails: Trails
static var player: Player
static var hud: Hud
static var snd: Snd
static var saver: Saver
static var seed_value: int = 1
static var rules: int = Saver.NEW_WORLD  # по каким правилам построен рельеф
static var world_name: String = Lang.t("Мир")
static var rng := RandomNumberGenerator.new()
static var opt: Dictionary = {}

static var _models: Dictionary = {}
static var _people: Dictionary = {}
static var _mats: Dictionary = {}
static var _icons: Dictionary = {}
static var meta: Dictionary = {}
static var _jobs: Array[int] = []


static func load_art() -> void:
	if not _models.is_empty():
		return
	var lib: MeshLibrary = load("res://assets/models/models.res")
	for i in lib.get_item_list():
		_models[lib.get_item_name(i)] = lib.get_item_mesh(i)
	_thin_tuft("tuft0")
	for n: String in ["p_brick", "p_brick2", "p_plank", "p_plank_dark", "p_block", "p_ashlar", "p_plaster", "p_beam", "p_adobe", "p_tiles", "p_thatch", "p_shingle", "p_cloth", "p_ice", "p_metal"]:
		if _models.has(n):
			_models[n + "_far"] = _slab(_models[n], n in ["p_thatch", "p_shingle"])
	for n: String in ["p_log1", "p_peeled1", "p_bamboo", "p_stick"]:
		if _models.has(n):
			_models[n + "_far"] = _prism(_models[n], 7)
	var pl: MeshLibrary = load("res://assets/models/people.res")
	for i in pl.get_item_list():
		_people[pl.get_item_name(i)] = pl.get_item_mesh(i)
	meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/meta.json"))


## Пучок травы с запасными сетками для дали: травинка из шести треугольников, из трёх и из одного.
## Вблизи видна плавная дуга, за десять шагов её уже не отличить.
static func _thin_tuft(name: String) -> void:
	var a := (_models[name] as Mesh).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var root := PackedInt32Array(range(v.size()))
	var top := func(i: int) -> int:
		while root[i] != i:
			i = root[i]
		return i
	for i in range(0, idx.size(), 3):
		root[top.call(idx[i + 1])] = top.call(idx[i])
		root[top.call(idx[i + 2])] = top.call(idx[i])
	var blades := {}
	for i in v.size():
		blades.get_or_add(top.call(i), []).append(i)
	var some := PackedInt32Array()
	var few := PackedInt32Array()
	for b: Array in blades.values():
		b.sort_custom(func(x: int, y: int) -> bool: return uv[x].y < uv[y].y)
		if b.size() < 6:
			continue
		var tip: int = b[-1]
		var f := idx.find(b[0]) / 3 * 3
		var side := (v[idx[f + 2]] - v[idx[f]]).cross(v[idx[f + 1]] - v[idx[f]])
		var p := func(q: PackedInt32Array, i: int, j: int, k: int) -> void:
			q.append_array([i, j, k] if (v[k] - v[i]).cross(v[j] - v[i]).dot(side) >= 0.0 else [i, k, j])
		var c: int = b[2]
		var d: int = b[3]
		if v[b[0]].distance_to(v[c]) > v[b[1]].distance_to(v[c]):
			c = b[3]
			d = b[2]
		p.call(some, b[0], b[1], d)
		p.call(some, b[0], d, c)
		p.call(some, c, d, tip)
		p.call(few, b[0], b[1], tip)
	for i in 2:
		a[Mesh.ARRAY_INDEX] = [some, few][i]
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_models["%s_%d" % [name, i + 1]] = out


## Бревно семигранной призмой: издали и для тени этого достаточно.
static func _prism(m: Mesh, sides: int) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var box := m.get_aabb()
	var o := box.get_center()
	var col := [Vector3.ZERO, Vector3.ZERO]
	var cnt := [0, 0]
	var kind := [uv[0].x, uv[0].x]
	for i in n.size():
		var k := 1 if absf(n[i].x) > 0.7 else 0
		col[k] += Vector3(c[i].r, c[i].g, c[i].b)
		kind[k] = uv[i].x
		cnt[k] += 1
	var tone: Array[Color] = []
	for k in 2:
		var q: Vector3 = col[k] / maxi(1, cnt[k])
		tone.append(Color(q.x, q.y, q.z) if cnt[k] > 0 else tone[0])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(p: Vector3, nn: Vector3, k: int) -> void:
		st.set_normal(nn)
		st.set_color(tone[k])
		st.set_uv(Vector2(kind[k], 0.0))
		st.set_uv2(Flora.octa((p - o).normalized()))
		st.add_vertex(p)
	for i in sides:
		var u := Vector3(0, cos(TAU * i / sides), sin(TAU * i / sides))
		var w := Vector3(0, cos(TAU * (i + 1) / sides), sin(TAU * (i + 1) / sides))
		var h := box.size * 0.5
		var pu := o + Vector3(0, u.y * h.y, u.z * h.z)
		var pw := o + Vector3(0, w.y * h.y, w.z * h.z)
		var x := Vector3(h.x, 0, 0)
		for q: Array in [[pu - x, u], [pu + x, u], [pw + x, w], [pu - x, u], [pw + x, w], [pw - x, w]]:  # лицом наружу: по часовой
			put.call(q[0], q[1], 0)
		for q: Vector3 in [o + x, pw + x, pu + x]:
			put.call(q, Vector3.RIGHT, 1)
		for q: Vector3 in [o - x, pu - x, pw - x]:
			put.call(q, Vector3.LEFT, 1)
	return st.commit()


## Та же деталь простым бруском: издали фаски и складки не видны, а треугольников в четыре раза меньше.
static func _slab(m: Mesh, rows := false) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var box := m.get_aabb()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		for e: float in [-1.0, 1.0]:
			var nn := Vector3.ZERO
			nn[axis] = e
			var col := Vector3.ZERO
			var k := 0
			var kind := uv[0].x
			for i in v.size():
				if n[i].dot(nn) > 0.7:
					col += Vector3(c[i].r, c[i].g, c[i].b)
					kind = uv[i].x
					k += 1
			if k == 0:
				col = Vector3(c[0].r, c[0].g, c[0].b)
				k = 1
			col /= k
			var o := box.get_center() + nn * box.size * 0.5
			var p := Vector3.ZERO
			var q := Vector3.ZERO
			p[(axis + 1) % 3] = box.size[(axis + 1) % 3] * 0.5
			q[(axis + 2) % 3] = box.size[(axis + 2) % 3] * 0.5
			if rows and axis == 1 and e > 0.0:
				# Кровля: четыре ряда внахлёст, ячейки разного тона - черепица и солома узнаются и издали.
				for r in 4:
					var x0 := box.position.x + box.size.x * r / 4.0
					var x1 := x0 + box.size.x / 4.0
					for w in 5:
						var z0 := box.position.z + box.size.z * (w + 0.5 * (r % 2)) / 5.0
						var z1 := minf(z0 + box.size.z / 5.0, box.end.z)
						if w == 0:
							z0 = box.position.z
						var y := box.end.y
						var lift := box.size.y * 0.10
						var tone := 0.86 + 0.26 * fmod((r * 5 + w) * 0.618, 1.0)
						var cc := Color(col.x * tone, col.y * tone, col.z * tone)
						for g: Vector3 in [Vector3(x0, y - lift, z0), Vector3(x1, y + lift * 0.5, z1), Vector3(x0, y - lift, z1), Vector3(x0, y - lift, z0), Vector3(x1, y + lift * 0.5, z0), Vector3(x1, y + lift * 0.5, z1)]:
							st.set_normal(nn)
							st.set_color(cc)
							st.set_uv(Vector2(kind, 0.0))
							st.set_uv2(Flora.octa((g - box.get_center()).normalized()))
							st.add_vertex(g)
				continue
			var f := [o - p - q, o - p + q, o + p + q, o - p - q, o + p + q, o + p - q]
			if e < 0.0:
				f.reverse()
			for w: Vector3 in f:
				st.set_normal(nn)
				st.set_color(Color(col.x, col.y, col.z))
				st.set_uv(Vector2(kind, 0.0))
				st.set_uv2(Flora.octa((w - box.get_center()).normalized()))
				st.add_vertex(w)
	return st.commit()


## Работа в фоновом потоке. Законченные задачи надо забирать, иначе движок хранит их вечно.
static func job(fn: Callable) -> void:
	for i in range(_jobs.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_jobs[i]):
			WorkerThreadPool.wait_for_task_completion(_jobs[i])
			_jobs.remove_at(i)
	_jobs.append(WorkerThreadPool.add_task(fn))


static func finish_jobs() -> void:
	for i in _jobs:
		WorkerThreadPool.wait_for_task_completion(i)
	_jobs.clear()


## Отпустить всё, что держит мир. Без этого связка с ядром выгружается раньше своих объектов.
static func clear() -> void:
	game = null
	world = null
	terrain = null
	flora = null
	water = null
	sky = null
	build = null
	loose = null
	fires = null
	fauna = null
	folk = null
	player = null
	hud = null
	snd = null
	saver = null


## Перед выходом: шрифты и модели из общих полей должны уйти раньше движка.
static func bye() -> void:
	clear()
	_models.clear()
	_people.clear()
	_mats.clear()
	_icons.clear()
	Kit._font = null
	Kit._bold = null
	Kit._boxes.clear()
	Kit._pics.clear()
	MapView._cache.clear()
	Fx._mats.clear()
	Quarter._mesh.clear()
	Throng._figure.clear()
	Quarter._arrays.clear()
	Ruins._kept.clear()
	tree.quit()


static func mesh(name: String) -> Mesh:
	return _models.get(name)


static func has_mesh(name: String) -> bool:
	return _models.has(name)


static func people(name: String) -> Mesh:
	return _people[name]


const PAINTS: Dictionary = {
	"terrain": {"ground": "ground", "noise_map": "noise"},
	"turf": {"ground": "ground", "noise_map": "noise"},
	"terrain_far": {"ground": "ground", "noise_map": "noise"},
	"water": {"noise_map": "noise", "dashes": "dashes"},
	"bilge": {"noise_map": "noise"},
	"lava": {"noise_map": "noise"},
	"sky": {"clouds": "clouds"},
	"solid": {"ground": "ground"},
	"multi": {"ground": "ground"},
}
## У каких материалов есть контур и какой.
const INK: Dictionary = {"solid": "ink", "solid:skin": "ink:skin", "solid:flip": "ink", "multi": "ink", "person": "ink:skin", "person:hand": "ink:hand", "solid:hand": "ink:hand", "multi:built": "ink"}


## Материалы на весь мир одни и те же - меньше переключений у видеочипа. После двоеточия - разновидность:
## solid и multi - с контуром, solid:plain, multi:plain и multi:grass - без него.
static func mat(name: String) -> ShaderMaterial:
	if not _mats.has(name):
		var m := ShaderMaterial.new()
		var base := name.get_slice(":", 0)
		m.shader = load("res://shaders/%s.gdshader" % base)
		var paints: Dictionary = PAINTS.get(base, {})
		for p: String in paints:
			m.set_shader_parameter(p, load("res://assets/tex/%s.png" % paints[p]))
		match name:
			"multi:built":
				m.set_shader_parameter("roofed", 1.0)
			"solid:liq":
				m.set_shader_parameter("plain", 1.0)
			"ink:skin":
				m.set_shader_parameter("own_normal", 1.0)
				m.set_shader_parameter("reach", 34.0)
			"ink:hand":
				m.set_shader_parameter("width", 1.15)
		_mats[name] = m
		if INK.has(name) and opt.get("ink", false):
			m.next_pass = mat(INK[name])
	return _mats[name]


## Включить или убрать контуры разом у всего.
static func ink(on: bool) -> void:
	for name: String in _mats:
		if INK.has(name):
			(_mats[name] as ShaderMaterial).next_pass = mat(INK[name]) if on else null


static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var p := "res://assets/icons/%s.png" % id
		_icons[id] = load(p) if ResourceLoader.exists(p) else null
	return _icons[id]


static func model(name: String, parent: Node, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(name)
	mi.material_override = mat("solid")
	Shade.cast(mi, shadow)
	if parent:
		parent.add_child(mi)
	return mi


## Вид предмета с учётом его состояния: подгорело - темнее.
static func item_model(st: Dictionary, parent: Node, shadow := true) -> MeshInstance3D:
	var d: Dictionary = Items.get_def(st.id)
	var mi := model(d.get("m", st.id), parent, shadow)
	if d.get("shape", false):
		mi.mesh = Shaped.mesh(st.id, Yard.size_of(st), Yard.default_data(st))
		return mi
	if st.has("ore"):
		mi.mesh = Ores.lump(st.ore)
		return mi
	if st.id == "lograft" and st.has("logs"):
		mi.mesh = null
		Rafting.show(st, mi)
		return mi
	if Props.has(st.id):
		mi.mesh = Props.brush(str(st.get("c", ""))) if st.id == "brush" else Props.mesh(st.id)
		if st.has("g"):
			mi.scale = Vector3(float(st.g[0]) / 1.4, 1.0, float(st.g[1]) / 1.2)
		return mi
	if Ores.IDS.has(st.id):
		mi.mesh = Ores.piece(st.id)
		return mi
	var k: float = d.get("dark", 1.0)
	if k < 1.0:
		k = lerpf(k, 1.0, 0.45)
		mi.set_instance_shader_parameter("tint", Color(k, k * 0.90, k * 0.80))
	if d.has("part") and not d.part.get("real", false) and str(d.m).begins_with("p_"):
		var s: Vector3 = d.part.size
		if st.has("l"):
			s.x = st.l
		if st.id == "mast":
			s = Yard.size_of(st)
		elif st.id == "trestle":
			s = Camp.size_of(float(st.get("k", 2)))
		mi.scale = s
	elif d.has("fit") and d.m == "p_plank":
		mi.scale = Vector3(0.55, 0.9 if d.fit == "door" else 0.5, 0.05)
	if d.has("liq"):
		# Содержимое миски или ведра.
		var a := mi.mesh.get_aabb()
		var c := MeshInstance3D.new()
		c.mesh = mesh("p_log1")
		c.material_override = mat("solid:liq")
		c.set_instance_shader_parameter("tint", d.liq)
		c.scale = Vector3(0.012, a.size.x * float(d.liq_w), a.size.x * float(d.liq_w))
		c.rotation.z = PI * 0.5
		c.position = Vector3(a.get_center().x, a.position.y + a.size.y * float(d.liq_h), a.get_center().z)
		Shade.cast(c, false)
		mi.add_child(c)
	return mi


static func ray(from: Vector3, to: Vector3, mask: int, skip: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, skip)
	return game.get_world_3d().direct_space_state.intersect_ray(q)


static func say(text: String, kind := "") -> void:
	if hud:
		hud.toast(text, kind)


static func fmt(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


static func plural(n: int, one: String, few: String, many: String) -> String:
	return Lang.plural(n, one, few, many)


static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func vec(a: Variant) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


static func xf_arr(t: Transform3D) -> Array:
	var b := t.basis
	return [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, t.origin.x, t.origin.y, t.origin.z]


## Место на судне для сохранения: его номер и положение в его осях.
static func arr_seat(v: Vehicle, at: Transform3D) -> Array:
	if v == null or not is_instance_valid(v) or v.lost:
		return []
	var i := 0
	for c: Node in game.vehicles.get_children():
		if c == v:
			return [i, xf_arr(at)]
		if c is Vehicle and not (c as Vehicle).lost and not (c as Vehicle).parts.is_empty():
			i += 1
	return []


static func arr_xf(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))
