class_name G
## Общая доска: ссылки на части игры и мелкие помощники. Всё живёт, пока открыт мир.

const LAYER_TERRAIN := 1
const LAYER_BUILD := 2
const LAYER_TREE := 4
const LAYER_BODY := 8  # звери, люди, игрок
const LAYER_LOOSE := 16  # вещи и обломки
const LAYER_VEHICLE := 32
const LAYER_AREA := 64
const LAYER_WARD := 128  # короб сложенного дома: игрока не пускает, а выстрелы и взгляд проходят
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
static var snares: Snares
static var folk: Folk
static var trails: Trails
static var treasure: Treasure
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


static func load_art() -> void:
	for f in art_steps():
		f.call()


## То же по частям: каждую модель лепит свой шаг, чтобы меню и шкала под ним жили. Порядок важен.
static func art_steps() -> Array[Callable]:
	var out: Array[Callable] = []
	if not _models.is_empty():
		return out
	out.append(func() -> void:
		_mold_id = PhysicsServer3D.space_create()
		_mold = PhysicsServer3D.space_get_direct_state(_mold_id)
		var lib: MeshLibrary = load("res://assets/models/models.res")
		for i in lib.get_item_list():
			_models[lib.get_item_name(i)] = lib.get_item_mesh(i))
	out.append(func() -> void:
		var helm: Mesh = _models.get("f_helm")
		if helm and _rim(helm) < 0.0:
			_models["f_helm"] = _about(helm))  # слеплен колесом к носу: рулевой видел бы перед собой стойку
	for n: String in ["p_brick", "p_brick2", "p_plank", "p_plank_dark", "p_block", "p_ashlar", "p_plaster", "p_beam", "p_adobe", "p_tiles", "p_thatch", "p_shingle", "p_cloth", "p_ice", "p_metal"]:
		out.append(func() -> void:
			if _models.has(n):
				_models[n + "_far"] = _slab(_models[n], false, (PILLOW.get(n, [Vector3.ZERO]) as Array)[0]))
	out.append(func() -> void:
		if _models.has("p_ashlar"):
			_models["p_step"] = _plain(_models["p_ashlar"], 13.0))
	for n: String in PILLOW:
		out.append(func() -> void:
			if _models.has(n):
				_models[n + "_mid"] = _pillow(_models[n], PILLOW[n][0], PILLOW[n][1])
				_models[n + "_grout"] = _grout(_models[n + "_far"]))
	for n: String in ["p_log1", "p_peeled1", "p_bamboo", "p_stick"]:
		out.append(func() -> void:
			if _models.has(n):
				_models[n + "_far"] = _prism(_models[n], 7))
	out.append(func() -> void: _models["p_mast"] = Rig._mesh_of("mast"))
	for n: String in ["p_curb0", "p_curb1", "p_curb_l"]:
		out.append(func() -> void:
			if _models.has(n):
				_models[n] = _backed(_models[n]))
	out.append(func() -> void:
		for i in 3:
			_models["apple_bare0_l%d" % i] = _without(_models["apple0_l%d" % i], 21.0))  # яблоня, с которой яблоки уже сняли
	out.append(Flooring.bake)
	out.append(Snares.keep)
	out.append(Stock.keep)
	for k: String in ["spar", "tube", "furl", "square", "course", "topsail", "gaff", "slant", "lateen", "lug"]:
		out.append(func() -> void: Rig._mesh_of(k))  # заранее: иначе парус лепился бы в тот миг, когда к берегу подходит первое судно
	for part in 24:
		out.append(func() -> void:
			var all := _models.keys()
			for i in range(part, all.size(), 24):
				var m := trim(shared(_models[all[i]])) if String(all[i]).begins_with("p_") else shared(_models[all[i]])
				kinds(m)
				_models[all[i]] = m
				if all[i] == str(Items.get_def("boulder").get("m", "boulder")):
					LooseItem.hull(m, 1.0))  # грани для формы глыбы - тоже
	out.append(func() -> void:
		var pl: MeshLibrary = load("res://assets/models/people.res")
		for i in pl.get_item_list():
			_people[pl.get_item_name(i)] = pl.get_item_mesh(i))
	out.append(func() -> void: meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/meta.json")))
	return out


## Где вдоль судна обод штурвала: выше стойки только он. Больше нуля - со стороны рулевого.
static func _rim(m: Mesh) -> float:
	var z := 0.0
	var n := 0
	for q: Vector3 in m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if q.y > 1.2:
			z += q.z
			n += 1
	return z / maxi(n, 1)


## Та же модель, повёрнутая кругом: точки на своих номерах, поэтому и упрощённые виды годятся прежние.
static func _about(m: Mesh) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		var l: PackedVector3Array = a[k]
		for i in l.size():
			l[i] = Vector3(-l[i].x, l[i].y, -l[i].z)
		a[k] = l
	if a[Mesh.ARRAY_TANGENT] != null:
		var l: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		for i in l.size() / 4:
			l[i * 4] = -l[i * 4]
			l[i * 4 + 2] = -l[i * 4 + 2]
		a[Mesh.ARRAY_TANGENT] = l
	var lods := {}
	for q: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), 0).get("lods", []):
		var raw: PackedByteArray = q.index_data
		var ids := PackedInt32Array()
		var wide := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 65535
		for i in raw.size() / (4 if wide else 2):
			ids.append(raw.decode_u32(i * 4) if wide else raw.decode_u16(i * 2))
		lods[float(q.edge_length)] = ids
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods, (m as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return out


## Кладка с десятка метров: размер обычного камня и скругление, метры.
const PILLOW: Dictionary = {"p_block": [Vector3(0.9, 0.36, 0.34), 0.085], "p_adobe": [Vector3(1.1, 0.40, 0.36), 0.095], "p_brick": [Vector3(0.62, 0.24, 0.24), 0.055], "p_brick2": [Vector3(0.62, 0.24, 0.24), 0.055]}


## Камень кладки в 44 грани: лицо выпуклое, края уходят вглубь к шву, поэтому стена бугристая и сбоку, а не только по рисунку.
## Торцы закрыты соседями, поэтому валик по краю есть только с лица и изнутри.
static func _pillow(m: Mesh, size: Vector3, r: float) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var sum := Vector3.ZERO
	for q in c:
		sum += Vector3(q.r, q.g, q.b)
	sum /= c.size()
	# Лицо - три кольца от шва к середине: [доля скругления вбок, вглубь, наклон нормали, тон].
	var rings := [[0.0, 0.80, 1.05, 0.62], [0.36, 0.20, 0.62, 0.90], [1.0, 0.0, 0.10, 1.03]]
	var sunk := 0.504 - r * 0.80 / size.z
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		for e: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = e
			var ring: Array = []
			for k in 12 if axis == 2 else 4:
				var su: float = [-1.0, 1.0, 1.0, -1.0][k % 4]
				var sw: float = [-1.0, -1.0, 1.0, 1.0][k % 4]
				var q: Array = rings[k / 4]
				var p := n * 0.504
				var nn := n
				var tone := sum * (float(q[3]) if axis == 2 else 0.80)
				p[u] = su * (0.504 - float(q[0]) * r / size[u])
				p[w] = sw * (0.504 - float(q[0]) * r / size[w])
				if axis == 2:
					p.z = e * (0.504 - float(q[1]) * r / size.z)
					nn[u] = su * float(q[2])
					nn[w] = sw * float(q[2])
				else:
					p.z = signf(p.z) * sunk
				ring.append([p, (nn / size).normalized(), Color(tone.x, tone.y, tone.z)])
			var idx: Array = [0, 1, 2, 0, 2, 3]
			if axis == 2:
				idx = [8, 9, 10, 8, 10, 11]
				for o in [0, 4]:
					for k in 4:
						idx.append_array([o + k, o + (k + 1) % 4, o + 4 + (k + 1) % 4, o + k, o + 4 + (k + 1) % 4, o + 4 + k])
			if e > 0.0:
				idx.reverse()
			for i: int in idx:
				st.set_normal(ring[i][1])
				st.set_color(ring[i][2])
				st.set_uv(Vector2(uv[0].x, 0.0))
				st.set_uv2(Flora.octa((ring[i][0] as Vector3).normalized()))
				st.add_vertex(ring[i][0])
	return st.commit()


## Та же деталь без рисунка кладки: ступень и плита - один окатанный камень, а не кусок стены.
static func _plain(m: Mesh, kind: float) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	for i in uv.size():
		uv[i].x = kind
	a[Mesh.ARRAY_TEX_UV] = uv
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


## Камням цоколя - спина: слеплены они без задней стенки, и пока на фундаменте нет пола, изнутри их было видно насквозь.
static func _backed(m: Mesh) -> Mesh:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var back := INF
	for p in v:
		back = minf(back, p.z)
	# Край дыры - рёбра, у которых грань только с одной стороны.
	var once := {}
	for t in range(0, idx.size(), 3):
		for e in 3:
			var i := idx[t + e]
			var j := idx[t + (e + 1) % 3]
			var there := [v[j].snappedf(0.001), v[i].snappedf(0.001)]
			if once.has(there):
				once.erase(there)
			else:
				once[[v[i].snappedf(0.001), v[j].snappedf(0.001)]] = [i, j]
	var rim: Array = once.values().filter(func(q: Array) -> bool: return v[q[0]].z < back + 0.16 and v[q[1]].z < back + 0.16)
	if rim.is_empty():
		return m
	# У каждого камня своя дыра: точки края, связанные рёбрами.
	var own := {}
	var root := func(k: Vector3) -> Vector3:
		while own[k] != k:
			k = own[k]
		return k
	for q: Array in rim:
		for i: int in q:
			var k := v[i].snappedf(0.001)
			if not own.has(k):
				own[k] = k
		own[root.call(v[q[0]].snappedf(0.001))] = root.call(v[q[1]].snappedf(0.001))
	var mid := {}
	for q: Array in rim:
		var k: Vector3 = root.call(v[q[0]].snappedf(0.001))
		var had: Array = mid.get(k, [Vector3.ZERO, 0])
		mid[k] = [(had[0] as Vector3) + v[q[0]], int(had[1]) + 1]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	for q: Array in rim:
		var had: Array = mid[root.call(v[q[0]].snappedf(0.001))]
		var o := (had[0] as Vector3) / float(had[1])
		o.z = minf(o.z, back)
		for p: Array in [[v[q[1]], q[1]], [v[q[0]], q[0]], [o, q[0]]]:
			idx.append(v.size())
			v.append(p[0])
			n.append((Vector3(0, 0.25, -1.0) + (n[p[1]] as Vector3) * 0.5).normalized())
			c.append(c[p[1]])
			uv.append(uv[p[1]])
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = v
	all[Mesh.ARRAY_NORMAL] = n
	all[Mesh.ARRAY_COLOR] = c
	all[Mesh.ARRAY_TEX_UV] = uv
	all[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	return out


## Та же модель без граней одного вида.
static func _without(m: Mesh, kind: float) -> Mesh:
	var a := m.surface_get_arrays(0)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var was: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(uv.size()))
	var ids := PackedInt32Array()
	for i in range(0, was.size(), 3):
		if roundf(uv[was[i]].x) != kind:
			ids.append_array(was.slice(i, i + 3))
	if ids.size() == was.size():
		return m
	a[Mesh.ARRAY_INDEX] = ids
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


## Раствор между камнями: тёмная сердцевина стены, чтобы сквозь швы не светила улица.
static func _grout(slab: Mesh) -> ArrayMesh:
	var a := slab.surface_get_arrays(0)
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	for i in c.size():
		c[i] = Color(c[i].r * 0.62, c[i].g * 0.60, c[i].b * 0.58)
	a[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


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
## round - размер камня кладки: нормали по углам чуть завалены, и стена не выглядит листом; брусок чуть больше, без щелей.
static func _slab(m: Mesh, rows := false, round := Vector3.ZERO) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var box := m.get_aabb() if round == Vector3.ZERO else AABB(Vector3.ONE * -0.504, Vector3.ONE * 1.008)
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
				st.set_normal(nn if round == Vector3.ZERO else ((nn + (w.sign() - nn) * 0.42) / round).normalized())
				st.set_color(Color(col.x, col.y, col.z))
				st.set_uv(Vector2(kind, 0.0))
				st.set_uv2(Flora.octa((w - box.get_center()).normalized()))
				st.add_vertex(w)
	return st.commit()


## Работа в фоновом потоке, см. Mill. long - долгое неделимое дело (судно целиком, фарватер), at - где это в мире: ближнее к игроку берут
## раньше. draws - заводит ли дело сетки, картинки или материалы: долгое обычно только считает. Важно лишь прогонам без экрана, см. Mill._step.
static func job(fn: Callable, long := false, at := Vector3.INF, draws := not long) -> void:
	Mill.add(fn, Mill.LONG if long else Mill.PLAIN, at, draws)


## Дело, чей ответ ждут в q[key]: туда его кладёт главный поток, он же оттуда и читает.
static func ask(q: Dictionary, key: String, fn: Callable, long := true, draws := not long) -> void:
	job(func() -> void:
		var got: Variant = fn.call()
		(func() -> void:
			q[key] = got
			Laps.made(&"сдача: ответ")).call_deferred(), long, Vector3.INF, draws)


## Долгое дело по кускам: их разбирают все свободные потоки, и ни один не занят надолго. Готово всё - done в главном потоке получает
## ответы в том же порядке.
static func batch(parts: Array, done: Callable, at := Vector3.INF) -> void:
	if parts.is_empty():
		done.call([])
		return
	var got := []
	got.resize(parts.size())
	var left := [parts.size()]
	for i in parts.size():
		var part: Callable = parts[i]
		job(func() -> void:
			var one: Variant = part.call()
			(func() -> void:
				got[i] = one
				left[0] -= 1
				if left[0] == 0:
					var since := Laps.open()
					done.call(got)
					Laps.shut(&"сдача: по кускам", since)).call_deferred(), false, at)


static var _guard := Mutex.new()
static var _once: Dictionary = {}  # лепится один раз на всю игру, см. once


## Общие таблицы готового читает главный поток, а пополняют и рабочие. Прочесть словарь, пока в него кладут, - верное падение,
## поэтому брать из них и класть - только через peek и keep. Замок держится мгновение, само дело считают без него.
static func peek(t: Dictionary, key: Variant) -> Variant:
	_guard.lock()
	var got: Variant = t.get(key)
	_guard.unlock()
	return got


## Положить готовое. Если то же самое успел слепить другой поток, остаётся его: на нём уже могут стоять ссылки. Возвращает то, что лежит.
static func keep(t: Dictionary, key: Variant, v: Variant) -> Variant:
	_guard.lock()
	var got: Variant = t.get(key)
	if got == null:
		t[key] = v
		got = v
	_guard.unlock()
	return got


static func once(key: String, make: Callable) -> Variant:
	var got: Variant = peek(_once, key)
	return got if got != null else keep(_once, key, make.call())


static var _scrap: Array = []


## Тысячи мелких вещей (детали ушедшего судна) отпускаем понемногу: разом это рывок.
static func scrap(list: Array) -> void:
	_scrap.append_array(list)


static func sweep() -> void:
	if not _scrap.is_empty():
		_scrap.resize(maxi(0, _scrap.size() - 40))


static var _urgent: Array[Array] = []  # [дело, где это, долгое ли]
static var _racing: Array[int] = [0, 0]  # сколько в работе: коротких, долгих


## Срочная мелочь для того, что у самых глаз (дом рядом, его окна): идёт впереди земли и травы. Но не вся сразу: быстрых
## ядер мало, и они нужны самому кадру.
## Узел, который могут убрать, делу не отдаём ни здесь, ни в job: при вызове движок заглядывает в каждый захваченный, а главный поток
## может его в этот миг освобождать. Отдаём номер (get_instance_id), а узел по нему берёт уже call_deferred.
## at - где это: из ждущих берут ближнее к игроку. Дома впереди бегущего кроили по порядку, и тот, к которому он свернул, ждал всех прежних.
## long - дом целиком: у таких свой поток. Рамы и кучи дома, что уже стоит у глаз, - дело на миг, а ждали они, пока скроят соседний.
static func rush(fn: Callable, at := Vector3.INF, long := false) -> void:
	_urgent.append([fn, at, long])
	_race()


## Ближнее из срочных; чьё место неизвестно, то под рукой. Из равных - что ждёт дольше.
static func _nearest(long: bool) -> Callable:
	var best := -1
	var bd := INF
	for i in _urgent.size():
		if _urgent[i][2] != long:
			continue
		var at: Vector3 = _urgent[i][1]
		var d := 12.0 if at == Vector3.INF or player == null else flat(at).distance_to(flat(player.global_position))
		if d < bd:
			bd = d
			best = i
	return _urgent.pop_at(best)[0] if best >= 0 else Callable()


static func _race() -> void:
	for k in 2:
		if _racing[k] > 0:
			continue
		var fn := _nearest(k == 1)
		if not fn.is_valid():
			continue
		_racing[k] += 1
		Mill.add(func() -> void:
			fn.call()
			_raced.call_deferred(k), Mill.RUSH)


static func _raced(k: int) -> void:
	_racing[k] -= 1
	_race()


static var _mold: PhysicsDirectSpaceState3D  # пустое пространство, в котором формы лепятся загодя
static var _mold_id := RID()
static var _mold_lock := Mutex.new()


## Движок физики лепит сложную форму (дерево граней, выпуклую оболочку), когда её впервые о чём-то спросят, обычно посреди кадра.
## Спрашиваем сами из рабочего потока, в стороне от мира: в кадре ей останется только встать на место.
static func ripen(shapes: Array) -> void:
	if _mold == null:
		return
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = 0
	_mold_lock.lock()
	for s: Shape3D in shapes:
		if s == null or s is ConvexPolygonShape3D and (s as ConvexPolygonShape3D).points.size() < 4:
			continue
		q.shape = s
		_mold.intersect_shape(q, 1)
	_mold_lock.unlock()


const SHARE := 5000  # мкс на кадр у всего, что терпит: перерисовка вдали, раскладка домов, сборка судов, лес
static var _took := 0
static var _took_at := -1


## Сколько мкс можно занять в этом кадре работе, которая терпит. Соседи делят один запас, чтобы их порции не сложились в рывок.
static func spare(most: int, least := 250) -> int:
	if _took_at != Engine.get_process_frames():
		_took_at = Engine.get_process_frames()
		_took = 0
	return clampi(us(SHARE) - _took, us(least), us(most))


static var pace := 1.0 if OS.has_feature("mobile") else 1.0 / 6.0


## Все пределы времени писаны для телефона. Машина прогонов вшестеро быстрее и за то же время успевала вшестеро больше: кадр там выходил не
## тем, что на телефоне. Поэтому на ней и предел вшестеро короче. За дощечкой загрузки спешим как можем.
static func us(phone: int) -> int:
	return phone if player == null or not player.active else maxi(1, int(phone * pace))


static var _posts: Array[Callable] = []


## Готовое от рабочих потоков: поставить узел, одеть сетку. Приходит оно пачками, и всё вставало в одном кадре. Теперь по два за кадр; пока
## копают, не ждём: край ямы и трава меняются вместе с землёй.
static func post(fn: Callable) -> void:
	if game != null and game.veiled:
		_posts.append(fn)  # за дощечкой - тоже по очереди: разом они занимали кадр в полсекунды, и шкала стояла
		return
	if player == null or not player.active or terrain == null or not terrain._digs.is_empty():
		var since := Laps.open()
		fn.call()
		Laps.shut(&"сдача: сразу, пока копают", since)
		Laps.made(&"сдача сразу")
	else:
		_posts.append(fn)


static func deliver() -> void:
	if game != null and game.veiled:
		var until := Time.get_ticks_usec() + 10000
		while not _posts.is_empty() and Time.get_ticks_usec() < until:
			var one: Callable = _posts.pop_front()
			if one.is_valid():
				one.call()
		return
	var most := maxi(2, _posts.size() / 8) if player != null and player.active else _posts.size()
	for i in mini(most, _posts.size()):
		var fn: Callable = _posts.pop_front()
		if fn.is_valid():
			fn.call()


static var _asks: Dictionary = {}  # служба -> [вес, с какого кадра ждёт, когда просила]
static var _mine: StringName = &""
static var _mine_at := -1


## Тяжёлая служба в кадре одна: раскладка дома, картинка города, сбор и вставка участка, новая земля, лес, рождение человека. Каждая по
## отдельности мала, а вместе они и были рывками на бегу. Просят каждый кадр, пока есть дело; очередь за тем, кто дольше ждёт, вес её
## приближает. Правда - твой кадр.
## must - дело у самого игрока: своего кадра не ждёт, но и время на него своё, короткое.
static func turn(who: StringName, weight := 1.0, must := false) -> bool:
	if must or player == null or not player.active:
		return true
	var f := Engine.get_process_frames()
	var q: Array = _asks.get(who, [])
	if q.is_empty() or int(q[2]) < f - 1:
		q = [weight, f, f]
		_asks[who] = q
	q[0] = weight
	q[2] = f
	if _mine_at != f:
		_mine_at = f
		_mine = who
		var most := -1.0
		for k: StringName in _asks:
			var e: Array = _asks[k]
			var score := (f - int(e[1]) + 1) * float(e[0])
			if int(e[2]) >= f - 1 and score > most:
				most = score
				_mine = k
	if _mine != who:
		return false
	q[1] = f
	return true


## Столько заняли: since - когда начали.
static func spent(since: int) -> void:
	spare(0)
	_took += Time.get_ticks_usec() - since


static var _cost: Dictionary = {}  # дело, которое не разделить, -> сколько мкс оно заняло на этой машине
static var _late: Dictionary = {}  # дело -> сколько кадров подряд ему не хватало места


## Поместится ли в этот кадр неделимое дело, судя по тому, сколько оно заняло здесь в прошлый раз: телефон в несколько раз медленнее
## машины, на которой его меряли. Одно в кадре можно всегда, дольше шести кадров не ждёт никто. since - начало ещё не записанной работы.
static func room(what: StringName, since := 0) -> bool:
	spare(0)
	var had := _took + (Time.get_ticks_usec() - since if since > 0 else 0)
	var wait := int(_late.get(what, 0))
	if had < us(700) or had + int(_cost.get(what, 0)) <= us(SHARE) or wait >= 6:
		_late.erase(what)
		return true
	_late[what] = wait + 1
	return false


static func cost(what: StringName, since: int) -> void:
	_cost[what] = maxi(Time.get_ticks_usec() - since, int(int(_cost.get(what, 0)) * 0.9))


## Есть ли готовое, что ещё не поставлено.
static func waits() -> bool:
	return not _posts.is_empty()


## Осталось ли что-нибудь в работе. Стоя ждать нельзя: рабочий поток сам ждёт кадра, когда отдаёт сетку видеосерверу, и оба встали бы
## навсегда. Поэтому дают пройти кадру и спрашивают снова.
static func finish_jobs() -> bool:
	return Mill.busy() or not _urgent.is_empty()


## Отпустить всё, что держит мир. Без этого связка с ядром выгружается раньше своих объектов.
static func clear() -> void:
	_scrap.clear()
	_posts.clear()
	_asks.clear()
	game = null
	world = null
	terrain = null
	flora = null
	water = null
	sky = null
	build = null
	loose = null
	fires = null
	snares = null
	treasure = null
	fauna = null
	folk = null
	player = null
	hud = null
	snd = null
	saver = null


## Перед выходом: шрифты и модели из общих полей должны уйти раньше движка.
static func bye() -> void:
	Mill.close()
	clear()
	_mold = null
	if _mold_id.is_valid():
		PhysicsServer3D.free_rid(_mold_id)
		_mold_id = RID()
	_models.clear()
	_people.clear()
	Dress.bye()
	_mats.clear()
	_icons.clear()
	Kit._font = null
	Kit._bold = null
	Kit._boxes.clear()
	Kit._pics.clear()
	MapView._cache.clear()
	Fx._mats.clear()
	Fx._puffs.clear()
	Fx._cloud = null
	Quarter._mesh.clear()
	Cover._pool.clear()
	Vanes._mesh.clear()
	Fitted._made.clear()
	Fitted._wait.clear()
	LooseItem._flat = null
	Sight._tri.clear()
	Sight._due.clear()
	Limbs._known.clear()
	Sight._ask = null
	Shaped._moulds.clear()
	Shaped._baked.clear()
	Notch._done.clear()
	Notch._arr.clear()
	Build._carved.clear()
	Figures.clear()
	Quarter._arrays.clear()
	Ruins._kept.clear()
	Ores._lumps.clear()
	Scape._mats.clear()
	Scape._quad = null
	Rig._meshes.clear()
	Fire._thread = null
	Fouling._mesh = null
	Yard._cache.mesh = null
	_once.clear()
	Tavern._mug = null
	Tavern._cowl = null
	Props._all.clear()
	Flora._pebble = null
	Berth._made.clear()
	Magazine._big.clear()
	Beach._made.clear()
	LogRaft._made.clear()
	Crossing._far.clear()
	Wares.Gangway._made.clear()
	Freight._hatches.clear()
	Beach._plans.clear()
	Dinghy._coat.clear()
	Bilge._caps.clear()
	Rowing._oar.clear()
	Berth._ghost = ["", null]
	Quarter._cold.clear()
	Ores._eggs.clear()
	tree.quit()


static func mesh(name: String) -> Mesh:
	return peek(_models, name)


## Сетка, слепленная по ходу игры, под своим именем.
static func keep_mesh(name: String, m: Mesh) -> void:
	var now := shared(m)
	_guard.lock()
	var was: Variant = _models.get(name)  # прежняя уйдёт уже без замка
	_models[name] = now
	_guard.unlock()


## Все сетки сразу, своим списком.
static func meshes() -> Array:
	_guard.lock()
	var all := _models.values()
	_guard.unlock()
	return all


## Та же сетка, у которой соседние грани делят вершины. Слепленное треугольник за треугольником видеочип считал по три вершины на грань,
## а домов и отделки на улице - половина всех вершин кадра.
static func shared(m: Mesh) -> Mesh:
	if not m is ArrayMesh or m.get_surface_count() != 1 or (m as ArrayMesh).surface_get_format(0) & (Mesh.ARRAY_FORMAT_INDEX | Mesh.ARRAY_FORMAT_CUSTOM0):
		return m
	Laps.asked(&"сшить грани")
	var a := m.surface_get_arrays(0)
	if a.is_empty() or not a[Mesh.ARRAY_VERTEX] is PackedVector3Array or (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() < 9:
		return m
	var out := sewn(a)
	out.resource_name = m.resource_name
	return out


const TRIM := 600  # вершин: крупные вещи одиночные, а перебирать их на загрузке долго


## Готовая деталь постройки без лишних вершин. У камня их было 96, а разных 56: соседние грани хранили одну точку дважды, с нормалью, что
## расходится в третьем знаке. У лоскута пола из 128 вершин в деле были сорок. Таких деталей в кадре тысячи. Порядок граней прежний, упрощённые
## виды (lods) остаются.
static func trim(m: Mesh) -> Mesh:
	if not m is ArrayMesh or m.get_surface_count() != 1 or (m as ArrayMesh).get_blend_shape_count() > 0 or (m as ArrayMesh).surface_get_array_len(0) > TRIM:
		return m
	var form := (m as ArrayMesh).surface_get_format(0)
	if not form & Mesh.ARRAY_FORMAT_INDEX or form & (Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_BONES) or (m as ArrayMesh).surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return m
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var lods := {}
	for q: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), 0).get("lods", []):
		var raw: PackedByteArray = q.index_data
		var ids := PackedInt32Array()
		for i in raw.size() / 2:  # вершин меньше 65 тысяч: номера по два байта
			ids.append(raw.decode_u16(i * 2))
		lods[float(q.edge_length)] = ids
	var kept := {}  # какая она -> новый номер
	var to := PackedInt32Array()
	to.resize(v.size())
	to.fill(-1)
	var from := PackedInt32Array()
	var lists: Array = [a[Mesh.ARRAY_INDEX]] + lods.values()
	for l: PackedInt32Array in lists:
		for i in l:
			if to[i] >= 0:
				continue
			var key := [v[i].snapped(Vector3.ONE * 0.0001), n[i].snapped(Vector3.ONE * 0.01)]
			for k: int in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
				if a[k] != null:
					key.append(a[k][i])
			if not kept.has(key):
				kept[key] = from.size()
				from.append(i)
			to[i] = kept[key]
	if from.size() > v.size() * 0.96:
		return m
	for k in Mesh.ARRAY_MAX:
		if a[k] == null or k == Mesh.ARRAY_INDEX:
			continue
		var wide: int = a[k].size() / v.size()  # у касательных на вершину четыре числа
		var out: Variant = a[k].duplicate()
		out.resize(from.size() * wide)
		for i in from.size():
			for e in wide:
				out[i * wide + e] = a[k][from[i] * wide + e]
		a[k] = out
	var again := func(l: PackedInt32Array) -> PackedInt32Array:
		var out := l.duplicate()
		for i in out.size():
			out[i] = to[out[i]]
		return out
	a[Mesh.ARRAY_INDEX] = again.call(a[Mesh.ARRAY_INDEX])
	for d: float in lods:
		lods[d] = again.call(lods[d])
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods, form & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	made.resource_name = m.resource_name
	for k in m.get_meta_list():
		note(made, k, m.get_meta(k))
	if noted(made, "tone") == null:
		note(made, "tone", Paint.mean(m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]))  # краску считают от него, а с другим счётом вершин он вышел бы иным
	return made


## Сетка со сросшимися вершинами из точек, которые ещё на руках. Всё, что о ней потом спросят, записано сразу: с отдельным потоком
## отрисовки вопрос к видеочипу стоил кадру нескольких миллисекунд ожидания.
static func sewn(a: Array, hold := false) -> ArrayMesh:
	var out := ArrayMesh.new()
	if (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return out
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.index()
	var b := st.commit_to_arrays()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
	_note(out, [a])
	if hold:
		keep(Quarter._arrays, out, b)  # из неё будут лепить дома
	return out


## Пометка на сетке. Сетки общие, а таблица пометок у движка без замка: положи один поток новую, пока другой читает соседнюю, - и читавший
## получит чужую память. Поэтому пометки сеток кладут и берут только через note и noted.
static func note(m: Mesh, k: String, v: Variant) -> void:
	_guard.lock()
	m.set_meta(k, v)
	_guard.unlock()


## Нет пометки - null.
static func noted(m: Mesh, k: String) -> Variant:
	if m == null:
		return null
	_guard.lock()
	var got: Variant = m.get_meta(k) if m.has_meta(k) else null
	_guard.unlock()
	return got


## Углы граней подряд. Не get_faces(): тот при первом вопросе лепит на самой сетке дерево граней без всякого замка, и двое рабочих, спросив
## об одной сетке разом, стирали его друг у друга под руками - игра падала при входе в мир.
static func faces(m: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in m.get_surface_count():
		if m.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var a := m.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var raw: Variant = a[Mesh.ARRAY_INDEX]
		if raw == null or (raw as PackedInt32Array).is_empty():
			out.append_array(v)
			continue
		var no: PackedInt32Array = raw
		var at := out.size()
		out.resize(at + no.size())
		for k in no.size():
			out[at + k] = v[no[k]]
	return out


## Записать на сетке средний цвет (краску считают от него, а у сросшейся он вышел бы другим) и виды её поверхностей. lists - списки точек
## всех её поверхностей.
static func _note(m: Mesh, lists: Array) -> void:
	if noted(m, "tone") == null and not lists.is_empty():
		note(m, "tone", Paint.mean(lists[0][Mesh.ARRAY_COLOR]))
	var got := {}
	for a: Array in lists:
		var was := -1
		if a[Mesh.ARRAY_TEX_UV] != null:
			for q: Vector2 in a[Mesh.ARRAY_TEX_UV]:
				var k := int(floor(q.x + 0.5))
				if k != was:
					got[k] = true
					was = k
	note(m, "kinds", got)  # целиком: недосчитанного никто не увидит


## Какие виды поверхностей есть в сетке. У готовых моделей спрошено при загрузке.
static func kinds(m: Mesh) -> Dictionary:
	var had: Variant = noted(m, "kinds")
	if had != null:
		return had
	Laps.asked(&"виды поверхностей")
	_note(m, range(m.get_surface_count()).map(func(s: int) -> Array: return m.surface_get_arrays(s)))
	return noted(m, "kinds")


static func has_mesh(name: String) -> bool:
	return peek(_models, name) != null


static func people(name: String) -> Mesh:
	return Dress.mesh(name) if name.begins_with("w:") else _people[name]


const PAINTS: Dictionary = {
	"terrain": {"ground": "ground", "noise_map": "noise", "lumps": "lumps", "dents": "dents", "clods": "clods"},
	"turf": {"ground": "ground", "noise_map": "noise", "dents": "dents"},
	"bare": {"ground": "ground", "noise_map": "noise", "dents": "dents", "clods": "clods"},
	"edge": {"ground": "ground", "noise_map": "noise", "dents": "dents", "clods": "clods"},
	"rock": {"ground": "ground", "noise_map": "noise", "lumps": "lumps", "dents": "dents"},
	"terrain_far": {"ground": "ground", "noise_map": "noise"},
	"water": {"noise_map": "noise"},
	"water_hull": {"noise_map": "noise"},
	"water_mid": {"noise_map": "noise"},
	"water_mid_hull": {"noise_map": "noise"},
	"water_wake": {"noise_map": "noise"},
	"water_mid_wake": {"noise_map": "noise"},
	"water_mid_thick": {"noise_map": "noise"},
	"water_far": {"noise_map": "noise"},
	"water_far_thick": {"noise_map": "noise"},
	"water_far_gale": {"noise_map": "noise"},
	"water_far_thick_gale": {"noise_map": "noise"},
	"bilge": {"noise_map": "noise"},
	"lava": {"noise_map": "noise"},
	"sky": {"clouds": "clouds"},
	"solid": {"ground": "ground", "lumps": "lumps"},
	"multi": {"ground": "ground", "lumps": "lumps"},
	"house": {"ground": "ground", "lumps": "lumps"},
	"melt": {"ground": "ground", "lumps": "lumps"},
	"built": {"ground": "ground"},
	"clean": {"ground": "ground"},
	"lite": {"ground": "ground", "lumps": "lumps"},
	"leaf": {"ground": "ground"},
	"grass": {"ground": "ground"},
	"leaf_near": {"ground": "ground"},
}
## Рисунки по видам материала, для красок построек и вещей (book в lit.gdshaderinc). На вид три строки: слой листа (меньше нуля -
## рисунок обёрнут вокруг ствола), сила (меньше нуля - швы светлее кирпича), с какого наклона к небу грань - верх (2 - верха нет),
## поправка уровня; потом из чего складываются оба места на листе. Нет строки - нет и рисунка. 34 - спил бревна, 35 - кирпич плоскостью.
const BOOK: Dictionary = {
	10: [Vector4(-6.0, 1.0, 2.0, 0.0), Vector4(1.0, 0.0, 0.0, 0.0), Vector4(0.0, 0.0, 1.0, 0.0)],
	11: [Vector4(-7.0, 1.0, 2.0, 0.0), Vector4(1.0, 0.0, 0.0, 0.0), Vector4(0.0, 0.0, 1.0, 0.0)],
	12: [Vector4(9.0, 0.35, 2.0, 0.0), Vector4(0.6, 0.0, 0.0, 0.0), Vector4(0.0, 0.9, 0.9, 0.0)],
	14: [Vector4(-8.0, 1.0, 2.0, 0.0), Vector4(1.0, 0.0, 0.0, 0.0), Vector4(0.0, 0.0, 1.0, 0.0)],
	18: [Vector4(9.0, 0.35, 2.0, 0.0), Vector4(0.0, 0.6, 0.0, 0.0), Vector4(0.9, 0.0, 0.9, 0.0)],
	19: [Vector4(9.0, 0.35, 2.0, 0.0), Vector4(0.0, 0.0, 0.6, 0.0), Vector4(0.9, 0.9, 0.0, 0.0)],
	20: [Vector4(-7.0, 1.0, 2.0, 0.0), Vector4(0.0, 1.0, 0.0, 0.0), Vector4(0.0, 0.0, 1.0, 0.0)],
	25: [Vector4(9.0, 0.35, 2.0, 1.4), Vector4(0.0, 2.2, 0.0, 0.0), Vector4(3.0, 0.0, 3.0, 0.0)],
	28: [Vector4(15.0, 1.0, 0.64, -1.1), Vector4(0.4167, 0.0, 0.4167, 0.0), Vector4(0.0, -0.4167, 0.0, 0.0)],
	29: [Vector4(16.0, 1.0, 0.30, -1.1), Vector4(0.4167, 0.0, 0.4167, 0.0), Vector4(0.0, 0.125, 0.0, 0.0)],
	30: [Vector4(17.0, 0.3, 0.64, -1.1), Vector4(0.4167, 0.0, 0.4167, 0.0), Vector4(0.0, -0.4167, 0.0, 0.0)],
	31: [Vector4(18.0, 1.0, 0.64, -1.1), Vector4(0.4167, 0.0, 0.4167, 0.0), Vector4(0.0, -0.4167, 0.0, 0.0)],
	32: [Vector4(10.0, 0.45, 2.0, 0.0), Vector4(1.0, 0.0, 0.0, 0.5), Vector4(0.0, 0.0, 1.0, 0.5)],
	33: [Vector4(12.0, 0.8, 0.64, 2.6), Vector4(6.0, 0.0, 6.0, 0.0), Vector4(0.0, 6.0, 0.0, 0.0)],
	34: [Vector4(10.0, 0.35, 2.0, 0.0), Vector4(0.0, 1.0, 0.0, 0.5), Vector4(0.0, 0.0, 1.0, 0.5)],
	35: [Vector4(15.0, -1.0, 0.64, 0.4), Vector4(0.4167, 0.0, 0.4167, 0.0), Vector4(0.0, -0.4167, 0.0, 0.0)],
}
const DRAWN: Array[String] = ["solid", "multi", "house", "melt", "built", "clean", "lite"]  # кто её читает; clean и lite - зимой, когда их красят built и house


static func _book() -> Array[Vector4]:
	var out: Array[Vector4] = []
	out.resize(108)
	for k: int in BOOK:
		for i in 3:
			out[k * 3 + i] = BOOK[k][i]
	return out


## У каких материалов есть контур и какой.
const INK: Dictionary = {"solid": "ink", "solid:skin": "ink:skin", "solid:flip": "ink", "solid:ship": "ink", "multi:ship": "ink", "multi": "ink", "person": "ink:skin", "person:hand": "ink:hand", "solid:hand": "ink:hand", "multi:built": "ink", "built": "ink", "clean": "ink", "lite": "ink", "house": "ink", "leaf": "ink", "grass": "ink", "leaf_near": "ink", "leaf:0": "ink:0", "leaf:1": "ink:1", "leaf:2": "ink:2", "leaf:3": "ink:3", "leaf:4": "ink:4", "multi:0": "ink:0", "multi:1": "ink:1", "multi:2": "ink:2", "multi:3": "ink:3", "multi:4": "ink:4"}


## Материалы на весь мир одни и те же - меньше переключений у видеочипа. После двоеточия - разновидность:
## solid и multi - с контуром, solid:plain, multi:plain и multi:grass - без него.
static func mat(name: String) -> ShaderMaterial:
	var had: Variant = peek(_mats, name)
	if had == null:
		var m := ShaderMaterial.new()
		var base := name.get_slice(":", 0)
		m.shader = load("res://shaders/%s.gdshader" % base)
		var paints: Dictionary = PAINTS.get(base, {})
		for p: String in paints:
			m.set_shader_parameter(p, load("res://assets/tex/%s.png" % paints[p]))
		if base in DRAWN:
			m.set_shader_parameter("book", _book())
		match name:
			"multi:built":
				m.set_shader_parameter("roofed", 1.0)
			"turf", "turf:fine", "bare:fine", "edge:fine", "rock:fine", "terrain:fine":
				m.set_shader_parameter("fine", 1.0)
			"solid:ship", "multi:ship":
				m.set_shader_parameter("tide", 1.0)
			"solid:liq":
				m.set_shader_parameter("plain", 1.0)
			"solid:skin":
				m.set_shader_parameter("gloss", 1.0)
			"ink:skin":
				m.set_shader_parameter("own_normal", 1.0)
				m.set_shader_parameter("reach", 34.0)
			"ink:hand":
				m.set_shader_parameter("width", 1.15)
		# Плотное рисуем спереди назад, насколько это известно заранее: руки, вещи, земля под ними, глубокая вода, даль. Закрытую точку
		# видеочип не считает. Движок начинает с меньших чисел.
		m.render_priority = -10 if name.ends_with(":hand") else 20 if base in ["turf", "bare", "edge", "rock", "terrain"] else 30 if base.ends_with("_thick") else 40 if base == "terrain_far" else 0
		if name.ends_with(":fine"):
			m.render_priority = 19  # мелкая сетка у ног лежит на той же земле, см. Bumps: сперва она, и закрытое под ней не красится второй раз
		had = keep(_mats, name, m)
		if INK.has(name) and opt.get("ink", false):
			(had as ShaderMaterial).next_pass = mat(INK[name])
	return had


const PLAIN_KINDS: Array[int] = [0, 12, 13, 16, 17, 18, 19, 20, 22, 23, 24, 25]  # виды, которым хватает лёгкого шейдера built
const CLEAN_KINDS: Array[int] = [0, 13, 16, 22, 23, 24]  # а на этих нет и рисунка: им - clean
const HOUSE_KINDS: Array[int] = [0, 6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 18, 19, 20, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31]  # этим - house: всё, что не качается
const LIVE_KINDS: Array[int] = [0, 1, 2, 3, 4, 10, 11, 14, 15, 21]  # а этим - leaf
const LITE_KINDS: Array[int] = [0, 6, 7, 8, 9, 12, 13, 16, 17, 18, 19, 22, 23, 24, 25, 28, 29, 30, 31]  # и поодаль - lite: всё, у чего рисунок ложится по граням, а не вокруг ствола
const LITE_NEAR: Array[int] = [0, 6, 7, 8, 9, 12, 13, 16, 17, 18, 19, 22, 23, 24, 25, 28, 29, 31]
static var _simple: Dictionary = {}  # модель и список -> хватает ли


## Есть ли в модели только эти виды поверхности.
static func only(model: String, list: Array[int]) -> bool:
	var key := [model, list]
	var had: Variant = peek(_simple, key)
	if had == null:
		var ok := true
		var m := mesh(model)
		if m == null:
			push_warning("нет сетки " + model)
			return true
		for k: int in G.kinds(m):
			ok = ok and k in list
		had = keep(_simple, key, ok)
	return had


## Чем рисовать деталь постройки: дерево, камень и кирпич - лёгким built, черепицу и штукатурку - house, ветки и фонари - общим multi.
static func built_mat(model: String) -> ShaderMaterial:
	return mat("clean" if only(model, CLEAN_KINDS) else "built" if only(model, PLAIN_KINDS) else "house" if only(model, HOUSE_KINDS) else "multi:built")


static var _snowy := false


## Лёг снег или сошёл. Шапку на камне и кирпиче считает точка, а clean этого не умеет: пока лежит снег, его красит built.
static func snow(on: bool) -> void:
	if on == _snowy:
		return
	_snowy = on
	mat("clean").shader = load("res://shaders/%s.gdshader" % ("built" if on else "clean"))
	mat("lite").shader = load("res://shaders/%s.gdshader" % ("house" if on else "lite"))
	mat("grass").shader = load("res://shaders/%s.gdshader" % ("leaf" if on else "grass"))


## Та же краска для стоящего поодаль: house и built сменяет lite, остальное годится как есть. far: 0 - рядом, 1 - дерево, камень и
## кровля уже lite, 2 - все.
static func far_mat(own: Material, far: int, model: String) -> Material:
	if far > 0 and only(model, LITE_KINDS if far > 1 else LITE_NEAR):
		return mat("lite") if own == mat("house") or own == mat("built") else own
	return built_mat(model) if own == mat("lite") else own


## Чем рисовать растение: дерево, куст и траву - лёгким leaf, камешки и палки на земле - общим multi.
## step - ступень подробности: у каждой свой промежуток расстояний, см. Flora._spans.
static func live_mat(model: String, near: bool, step := -1) -> ShaderMaterial:
	if step >= 0:
		return mat("%s:%d" % ["leaf" if only(model, LIVE_KINDS) else "multi", step])
	return mat("leaf" if only(model, LIVE_KINDS) else "multi" if near else "multi:plain")


## Включить или убрать контуры разом у всего.
static func ink(on: bool) -> void:
	_guard.lock()
	var all := _mats.keys()
	_guard.unlock()
	for name: String in all:
		if INK.has(name):
			(mat(name) as ShaderMaterial).next_pass = mat(INK[name]) if on else null


const ICONS: Dictionary = {"shotbox": "crate", "powderkeg": "keg", "waterbutt": "barrel", "chart": "map", "bottle": "flask"}  # пока своя картинка не нарисована


static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var p := "res://assets/icons/%s.png" % id
		if not ResourceLoader.exists(p) and ICONS.has(id):
			p = "res://assets/icons/%s.png" % ICONS[id]
		_icons[id] = load(p) if ResourceLoader.exists(p) else null
	return _icons[id]


## Краска или другая настройка узла для шейдера, и память о ней. Спросить её обратно у видеосервера - значит ждать, пока он
## дорисует кадр, поэтому спрашивают у нас: dyed отдаёт пусто, если не красили.
static func dye(n: GeometryInstance3D, k: String, v: Variant) -> void:
	n.set_instance_shader_parameter(k, v)
	n.set_meta("dye_" + k, v)


static func dyed(n: GeometryInstance3D, k: String) -> Variant:
	return n.get_meta("dye_" + k) if n.has_meta("dye_" + k) else null  # пустой ответ по умолчанию движок считает ошибкой


## Множество одинаковых вещей одной сеткой. Сглаживать движение каждой между шагами физики движок взялся бы из главного потока, а при
## отдельном потоке отрисовки так нельзя: данные пропали бы. Нам это и не нужно: вещи стоят, а всё множество плывёт вместе с хозяином.
static func many() -> MultiMeshInstance3D:
	var n := MultiMeshInstance3D.new()
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return n


## Слой надписей и кнопок. Их движок тоже сглаживал бы из главного потока, и на том же списке споткнулись бы оба.
static func sheet(layer: int) -> CanvasLayer:
	var n := CanvasLayer.new()
	n.layer = layer
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return n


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
	if Stock.has(st.id):
		mi.mesh = Stock.mesh(st)
		return mi
	if st.id == Burden.ID and st.has("load"):
		mi.mesh = null
		Burden.show(st.load, mi, Burden.HEAP)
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
	var k: float = d.get("dark", 1.0)
	if k < 1.0:
		k = lerpf(k, 1.0, 0.45)
		dye(mi, "tint", Color(k, k * 0.90, k * 0.80))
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
		c.mesh = mesh("p_log")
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


static var told: PackedStringArray = []  # что говорили: только для проверок


static func say(text: String, kind := "") -> void:
	if game and game.auto:
		told.append(text)
	if hud:
		hud.toast(Kin.brief(text), kind)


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
	return [game.hulls().find(v), xf_arr(at)]


static func arr_xf(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))
