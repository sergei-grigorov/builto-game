class_name Figures
extends RefCounted
## Лёгкие люди: одно множество на каждую сетку тела, узлов и костей нет. Позу берёт шейдер из картинки поз, а картинка снята с тех же
## движений, что у Person: на границе настоящего и фигурки ничего не меняется. Ближе STEP.x тело простое, дальше STEP.y - совсем простое,
## между ними одно проступает сквозь другое.

const STEP := Vector2(26.0, 32.0)
const FRAMES := 24
const POSES: Array[String] = ["idle", "walk", "sit", "eat", "row", "haul", "bail", "helm", "swing", "sway", "sleep", "yard", "climb", "cook", "sew", "talk"]
## Сколько секунд длится круг каждой позы.
const SPAN: Array[float] = [6.0, 0.87, 6.0, 3.3, 2.4, 2.1, 2.42, 10.5, 1.15, 3.3, 4.8, 3.6, 1.01, 2.1, 2.03, 5.0]

static var _mesh: Dictionary = {}  # "тело:ступень" -> сетка
static var _raw: Dictionary = {}  # совсем простые тела числами: из них складывают общую сетку, см. Host._muster
static var flocks := true  # выключают только в проверке, чтобы сличить картинку
static var _tex: ImageTexture = null
static var _dye: Dictionary = {}  # цвет -> номер в палитре
static var _dyes: Image = null
static var _dye_tex: ImageTexture = null


## Один человек толпы.
class Fig:
	var look: Dictionary = {}  # см. Figures.look
	var at := Vector3.ZERO  # место в осях хозяина
	var yaw := 0.0
	var pose := "idle"
	var phase := 0.0
	var shown := true
	var _set := ""  # в каком множестве и под каким номером
	var _no := 0


static func clear() -> void:
	Limbs._melts.clear()
	_asked.clear()
	_stand.clear()
	_wardrobe = null
	_mesh.clear()
	_raw.clear()
	_mats.clear()
	_tex = null
	_dye.clear()
	_dyes = null
	_dye_tex = null


# --- кто во что одет


## Наряды приходят отдельным файлом: нет его - все одеты по-старому.
static func _dress() -> GDScript:
	if _wardrobe == null and ResourceLoader.exists("res://src/life/dress.gd"):
		_wardrobe = load("res://src/life/dress.gd")
	return _wardrobe if _wardrobe and _wardrobe.call("ready") else null


static var _wardrobe: GDScript = null


## Тело, краски и рост жителя i: те же, что даст Person.setup.
static func look(v: Dictionary, i: int, role: String, wear := "", squad: Squad = null, m := {}) -> Dictionary:
	var d := _dress()
	if d:
		var l: Dictionary = d.look(v, i, role, wear, d.suit(squad, m) if squad else {})
		var skin_: Color = l.skin
		skin_ = Color(snappedf(skin_.r, 0.02), snappedf(skin_.g, 0.02), snappedf(skin_.b, 0.02))
		var n := Kin.seed_of(v, i)
		return paint(str(l.far).trim_suffix("_far"), l.shirt, l.pants, skin_, l.hair, l.hat, lerpf(0.94, 1.04, float((n / 19) % 100) / 100.0), float(n % 97) / 97.0)
	var s := Kin.seed_of(v, i)
	var woman := s % 2 == 0 and wear == ""
	var body: String = (["woman0", "woman1", "woman0"] if woman else ["man0", "man1", "man2"])[(s / 23) % 3]
	if not woman:
		body = wear if wear != "" else {"farmer": "man2", "smith": "smith", "fisher": "sailor"}.get(role, body)
	var suit: Array = Person.UNIFORM.get(body, [])
	var skin: Color = Folk.STYLE[v.style].skin * lerpf(0.92, 1.0, snappedf(float(s % 100) / 100.0, 0.25))
	skin.a = 1.0
	return paint(body, Color(suit[0]) if suit else Person.top(s, body, Folk.STYLE[v.style].cloth), Color(suit[1]) if suit else Person.legwear(s, woman), skin,
			Color(Person.HAIR[-1]) if Kin.grey(v, i) else Person.mane(s, v), Color.WHITE, lerpf(0.94, 1.04, float((s / 19) % 100) / 100.0), float(s % 97) / 97.0)


## То же готовыми красками: body - имя тела без «_far» или своя сетка с костями.
static func paint(body: Variant, shirt: Color, pants: Color, skin: Color, hair: Color, hat: Color, size: float, phase := 0.0) -> Dictionary:
	return {"body": body, "a": float(dye(shirt) + 256 * dye(pants) + 65536 * dye(skin)), "b": float(dye(hair) + 256 * dye(hat)), "size": size, "phase": phase}


## Номер краски в общей палитре. Переполнилась - ближайшая из тех, что есть.
static func dye(c: Color) -> int:
	c.a = 1.0
	var k := c.to_rgba32()
	if _dye.has(k):
		return _dye[k]
	if _dyes == null:
		_dyes = Image.create(256, 1, false, Image.FORMAT_RGBA8)
		_dye_tex = ImageTexture.create_from_image(_dyes)
	if _dye.size() >= 256:
		var best := 0
		var bd := INF
		for i in 256:
			var o := _dyes.get_pixel(i, 0)
			var d := Vector3(o.r - c.r, o.g - c.g, o.b - c.b).length_squared()
			if d < bd:
				bd = d
				best = i
		return best
	var n := _dye.size()
	_dye[k] = n
	_dyes.set_pixel(n, 0, c)
	_dye_tex.update(_dyes.duplicate())  # см. Lawn.flush
	return n


# --- сетки


static func _key(body: Variant, low: bool) -> String:
	return "%s:%d" % [body if body is String else str((body as Mesh).get_instance_id()), int(low)]


## Тело толпы, сразу. Кто может подождать, сперва спрашивает soon.
static func body_mesh(body: Variant, low := false) -> ArrayMesh:
	var key := _key(body, low)
	if not _mesh.has(key):
		var a := _shape(G.people(str(body) + "_far") if body is String else body, low)
		_mesh[key] = _cast(a)
		if low:
			_raw[key] = a
	return _mesh[key]


static func _cast(a: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


static var _asked: Dictionary = {}  # какие тела лепит рабочий поток
static var _stand: Dictionary = {}  # ключ сетки -> множества, где пока стоит похожее тело


## Готово ли тело; если нет - его лепят в стороне, обе ступени разом.
static func soon(body: Variant, low := false) -> bool:
	if _mesh.has(_key(body, low)):
		return true
	var id := _key(body, false)
	if not _asked.has(id):
		_asked[id] = true
		var name: String = str(body) + "_far" if body is String else ""
		var src: Mesh = body if name == "" else Dress._made.get(name) if name.begins_with("w:") else G.people(name)
		G.job(func() -> void:
			var m := src if src != null else Dress._build(name)
			Figures._came.call_deferred(body, name, m, _shape(m, false), _shape(m, true)), false, G.player.global_position if G.player else Vector3.INF)
	return false


static func _came(body: Variant, name: String, src: Mesh, a: Array, far: Array) -> void:
	if not _asked.has(_key(body, false)):
		return  # с миром уже простились
	_asked.erase(_key(body, false))
	if name.begins_with("w:") and not Dress._made.has(name):
		Dress._made[name] = src
	for low: bool in [false, true]:
		var key := _key(body, low)
		if not _mesh.has(key):
			_mesh[key] = _cast(far if low else a)
			if low:
				_raw[key] = far
		for mm: MultiMesh in _stand.get(key, []):
			mm.mesh = _mesh[key]
		_stand.erase(key)


## Дать множеству тело. Не слеплено - пока постоит простое с тем же лицом и в тех же красках: люди не пропадают ни на кадр.
static func wear(mm: MultiMesh, body: Variant, low: bool) -> void:
	if soon(body, low):
		mm.mesh = body_mesh(body, low)
		return
	(_stand.get_or_add(_key(body, low), []) as Array).append(mm)
	var q := str(body).split(":")
	var face: String = q[3] if body is String and q.size() > 3 else "man1"
	mm.mesh = body_mesh(face if _mesh.has(_key(face, low)) else "man1", low)


## Вместо весов у вершины две главные кости и доля второй. low - издали. Считает и рабочий поток.
static func _shape(src: Mesh, low: bool) -> Array:
	Laps.asked(&"тело толпы")
	var a := src.surface_get_arrays(0)
	var bones: Variant = a[Mesh.ARRAY_BONES]
	var heft: Variant = a[Mesh.ARRAY_WEIGHTS]
	var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var per: int = bones.size() / n
	var uv := PackedVector2Array()
	uv.resize(n)
	for v in n:
		var one := 0
		var two := -1
		for j in range(1, per):
			if heft[v * per + j] > heft[v * per + one]:
				two = one
				one = j
			elif two < 0 or heft[v * per + j] > heft[v * per + two]:
				two = j
		var w1: float = heft[v * per + one]
		var w2: float = heft[v * per + two] if two >= 0 else 0.0
		var k := w2 / maxf(0.001, w1 + w2)
		uv[v] = Vector2(float(bones[v * per + one]), float(bones[v * per + two]) + minf(k, 0.99) if k > 0.04 else 0.0)
	if low:
		a = _coarse(a)
		uv = _pick(uv, a.pop_back())
	a[Mesh.ARRAY_TEX_UV2] = uv
	a[Mesh.ARRAY_BONES] = null
	a[Mesh.ARRAY_WEIGHTS] = null
	return a


static func _pick(a: Variant, from: PackedInt32Array) -> Variant:
	var out: Variant = a.duplicate()
	out.resize(from.size())
	for i in from.size():
		out[i] = a[from[i]]
	return out


const CELL := Vector3(0.16, 0.24, 0.20)


## Совсем простое тело: вершины в клетке одной краски и одной кости сходятся в одну, грани без площади выпадают.
## Последним в списке возвращает, от какой вершины взята каждая.
static func _coarse(a: Array) -> Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var bones: Variant = a[Mesh.ARRAY_BONES]
	var heft: Variant = a[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / v.size()
	var by := {}
	var to := PackedInt32Array()
	to.resize(v.size())
	var from := PackedInt32Array()
	var sum: Array[Vector3] = []
	var turn: Array[Vector3] = []
	var count: Array[int] = []
	for i in v.size():
		var b := 0
		for j in per:
			if heft[i * per + j] > heft[i * per + b]:
				b = j
		var p := v[i]
		var key := [Vector3i(roundi(p.x / CELL.x), roundi(p.y / CELL.y), roundi(p.z / CELL.z)), roundi(uv[i].x), bones[i * per + b]]
		if not by.has(key):
			by[key] = from.size()
			from.append(i)
			sum.append(Vector3.ZERO)
			turn.append(Vector3.ZERO)
			count.append(0)
		var k: int = by[key]
		to[i] = k
		sum[k] += p
		turn[k] += nm[i]
		count[k] += 1
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for ch: int in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		if a[ch] != null:
			out[ch] = _pick(a[ch], from)
	var pts := PackedVector3Array()
	var nn := PackedVector3Array()
	for k in from.size():
		pts.append(sum[k] / count[k])
		nn.append(turn[k].normalized() if turn[k].length() > 0.01 else nm[from[k]])
	out[Mesh.ARRAY_VERTEX] = pts
	out[Mesh.ARRAY_NORMAL] = nn
	var idx := PackedInt32Array()
	var was: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in range(0, was.size(), 3):
		var q := [to[was[i]], to[was[i + 1]], to[was[i + 2]]]
		if q[0] != q[1] and q[1] != q[2] and q[0] != q[2] and (pts[q[1]] - pts[q[0]]).cross(pts[q[2]] - pts[q[0]]).length() > 0.0004:
			idx.append_array(q)
	out[Mesh.ARRAY_INDEX] = idx
	out.append(from)
	return out


# --- позы


## Картинка поз: строка - кадр, три точки на кость - матрица, что переносит вершину из покоя в позу.
static func poses() -> ImageTexture:
	if _tex:
		return _tex
	var names: Array = G.meta.rig
	var parent: Dictionary = G.meta.parent
	var joints: PackedVector3Array = G.people("man0").get_meta("joints")
	var img := Image.create(names.size() * 3, POSES.size() * FRAMES, false, Image.FORMAT_RGBAF)
	for p in POSES.size():
		for f in FRAMES:
			var turn := pose(POSES[p], float(f) / FRAMES)
			var all: Array[Transform3D] = []
			for b in names.size():
				var up: int = names.find(parent[names[b]])
				var o := joints[b] - (joints[up] if up >= 0 else Vector3.ZERO)
				if b == 0:
					o += turn.get("shift", Vector3.ZERO)
				var t := Transform3D(Basis(Quaternion.from_euler(turn.get(names[b], Vector3.ZERO))), o)
				all.append(all[up] * t if up >= 0 else t)
			for b in names.size():
				var t := all[b] * Transform3D(Basis.IDENTITY, -joints[b])
				if POSES[p] == "sleep":
					t = Transform3D(Basis.from_euler(Vector3(PI * 0.5, PI, 0)), Vector3(0, 0.15, 0.86)) * t
				for r in 3:
					img.set_pixel(b * 3 + r, p * FRAMES + f, Color(t.basis.x[r], t.basis.y[r], t.basis.z[r], t.origin[r]))
	_tex = ImageTexture.create_from_image(img)
	return _tex


## Повороты костей в доле u круга: числа из Person._animate и Person._labour. Синус везде целое число раз за круг, чтобы кадры смыкались.
static func pose(what: String, u: float) -> Dictionary:
	var a := u * TAU
	var s := sin(a)
	match what:
		"walk":
			var w := 0.55 * 0.94
			return {"shift": Vector3(0, -0.65 * (1.0 - cos(s * w)), 0), "hips": Vector3(0, -s * 0.06, 0), "legL": Vector3(s * w, 0, 0), "legR": Vector3(-s * w, 0, 0), "chest": Vector3(0, s * 0.09, 0),
				"armL": Vector3(-s * w * 0.95, 0, -0.05), "armR": Vector3(s * w * 0.95, 0, 0.05), "head": Vector3(0, -s * 0.06, 0)}
		"sit":
			return {"shift": Vector3(0, -0.53, 0), "chest": Vector3(s * 0.015, 0, sin(a) * 0.02), "legL": Vector3(1.50, 0.18, 0), "legR": Vector3(1.50, -0.18, 0), "armL": Vector3(0.85, 0, -0.05), "armR": Vector3(0.85, 0, 0.05), "head": Vector3(-0.10 + s * 0.06, cos(a) * 0.32, 0)}
		"eat":
			var up := smoothstep(0.35, 0.95, s)
			return {"shift": Vector3(0, -0.53, 0), "legL": Vector3(1.50, 0.18, 0), "legR": Vector3(1.50, -0.18, 0), "armL": Vector3(1.20, 0, 0.22), "armR": Vector3(1.20 + 0.85 * up, 0, -0.34 * up - 0.22 * (1.0 - up)), "head": Vector3(-0.10 - 0.14 * up + sin(a * 4.0) * 0.03 * (1.0 - up), 0, 0)}
		"row":
			var f := cos(a)
			return {"shift": Vector3(0, -0.53, 0), "chest": Vector3(0.22 * f, 0, 0), "legL": Vector3(1.50, 0.18, 0), "legR": Vector3(1.50, -0.18, 0), "armL": Vector3(1.25 - 0.35 * f, 0, -0.12), "armR": Vector3(1.25 - 0.35 * f, 0, 0.12)}
		"haul":
			var f := maxf(0.0, s)
			return {"chest": Vector3(-0.10 - 0.28 * f, 0, 0), "armL": Vector3(1.35 - 0.3 * f, 0, 0.10), "armR": Vector3(1.50 - 0.3 * f, 0, -0.10)}
		"bail":
			return {"chest": Vector3(-0.30 - s * 0.25, 0, 0), "armR": Vector3(0.95 - s * 0.55, 0, 0), "armL": Vector3(0.95 - s * 0.55, 0, 0.1), "head": Vector3(-0.1, 0, 0)}
		"helm":
			return {"chest": Vector3(-0.08, 0, 0), "armR": Vector3(1.20 + s * 0.18, 0, -0.18), "armL": Vector3(1.20 - s * 0.18, 0, 0.18), "head": Vector3(0.02, cos(a) * 0.4, 0)}
		"swing":
			var up := smoothstep(0.0, 0.52, u) * (1.0 - smoothstep(0.56, 0.68, u))
			var hit := smoothstep(0.60, 0.68, u) * (1.0 - smoothstep(0.72, 1.0, u))
			return {"chest": Vector3(-0.10 + up * 0.20 - hit * 0.18, up * -0.20 + hit * 0.14, 0), "armR": Vector3(1.0 + up * 1.55 - hit * 0.25, 0, 0.04), "armL": Vector3(1.0, 0, 0.16), "head": Vector3(-0.24 + up * 0.22, 0, 0)}
		"sway":
			return {"chest": Vector3(-0.05, 0, 0), "armR": Vector3(1.15 + s * 0.25, 0, -0.06), "armL": Vector3(1.15 - s * 0.25, 0, 0.06), "head": Vector3(-0.22, cos(a) * 0.15, 0)}
		"sleep":
			return {"head": Vector3(0.05, 0.22, 0.10), "chest": Vector3(s * 0.02, 0, 0), "armL": Vector3(0.35, 0, 0.12), "armR": Vector3(0.35, 0, -0.12), "legL": Vector3(0, 0, -0.07), "legR": Vector3(0, 0, 0.07)}
		"yard":
			# Лёг животом на рею, ноги на перте, руки подбирают парус.
			return {"chest": Vector3(-0.85 - s * 0.06, 0, 0), "legL": Vector3(-0.22, 0, 0), "legR": Vector3(-0.30, 0, 0), "armL": Vector3(1.05 + s * 0.35, 0, 0.12), "armR": Vector3(1.05 - s * 0.35, 0, -0.12), "head": Vector3(0.25, cos(a) * 0.2, 0)}
		"climb":
			return {"shift": Vector3(0, 0.03 * absf(s), 0), "hips": Vector3(-0.08, 0.10 * s, 0), "legL": Vector3(0.45 + 0.42 * s, 0, 0), "legR": Vector3(0.45 - 0.42 * s, 0, 0), "chest": Vector3(-0.05, 0.08 * s, 0), "armL": Vector3(2.15 - 0.40 * s, 0, 0.05), "armR": Vector3(2.15 + 0.40 * s, 0, -0.05), "head": Vector3(0.18, 0, 0)}
		"cook":
			return {"chest": Vector3(-0.18, 0, 0), "armR": Vector3(1.05, s * 0.25, cos(a) * 0.15), "armL": Vector3(0.75, 0, 0.2), "head": Vector3(-0.25, 0, 0)}
		"sew":
			var f := smoothstep(-0.2, 0.9, s)
			return {"shift": Vector3(0, -0.53, 0), "legL": Vector3(1.50, 0.18, 0), "legR": Vector3(1.50, -0.18, 0), "chest": Vector3(-0.20, 0, 0), "armL": Vector3(1.05, 0, 0.30), "armR": Vector3(1.05 + 0.55 * f, 0, -0.35 + 0.45 * f), "head": Vector3(-0.25, 0, 0)}
		"talk":
			var f := smoothstep(0.2, 0.9, s)
			return {"chest": Vector3(0, s * 0.06, 0), "armL": Vector3(0.03 * s, 0, -0.06), "armR": Vector3(0.75 * f, 0, 0.05 - 0.25 * f), "head": Vector3(sin(a * 2.0) * 0.05, cos(a) * 0.20, 0)}
	return {"armL": Vector3(s * 0.03, 0, -0.05 - s * 0.025), "armR": Vector3(s * 0.03, 0, 0.05 + s * 0.025), "head": Vector3(sin(a * 2.0) * 0.03, s * 0.35, cos(a) * 0.03)}


# --- множества


static var _mats: Dictionary = {}


## step: 0 - простое, 1 - оно же тает, 2 - совсем простое проступает, 3 - совсем простое. Точки выбрасывают только тающие: видеочипу это дорого.
static func mat(step: int) -> ShaderMaterial:
	if not _mats.has(step):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % ("crowd_melt" if step in [1, 2] else "crowd"))
		m.set_shader_parameter("poses", poses())
		dye(Color.WHITE)
		m.set_shader_parameter("dyes", _dye_tex)
		m.set_shader_parameter("rate", _rates())
		m.set_shader_parameter("span", STEP)
		m.set_shader_parameter("low", step == 2)
		_mats[step] = m
	return _mats[step]


## Своя копия краски дальних для общей сетки: картинка мест у каждого хозяина своя.
static func flock_mat() -> ShaderMaterial:
	var m: ShaderMaterial = mat(3).duplicate()
	m.shader = load("res://shaders/crowd_flock.gdshader")
	return m


## Одна сетка из тел list ([числа тела]...): номер человека - в CUSTOM0. Считает и рабочий поток.
static func _together(list: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var who := PackedFloat32Array()
	var idx := PackedInt32Array()
	for i in list.size():
		var a: Array = list[i]
		var from := v.size()
		v.append_array(a[Mesh.ARRAY_VERTEX])
		n.append_array(a[Mesh.ARRAY_NORMAL])
		c.append_array(a[Mesh.ARRAY_COLOR])
		uv.append_array(a[Mesh.ARRAY_TEX_UV])
		uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
		var mark := PackedFloat32Array()
		mark.resize(v.size() - from)
		mark.fill(float(i))
		who.append_array(mark)
		for k: int in a[Mesh.ARRAY_INDEX]:
			idx.append(from + k)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = who
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


static func _rates() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s in SPAN:
		out.append(1.0 / s)
	out.resize(24)
	return out


## Толпа одного хозяина: судна или города. Узел - ребёнок судна, поэтому люди качаются вместе с палубой и сами по себе ничего не стоят.
class Host:
	var node := Node3D.new()
	var sets: Dictionary = {}  # "тело:ступень" -> [узел, множество, сколько]
	var box := AABB()
	var shown := 0

	func _init(parent: Node3D, room: AABB) -> void:
		box = room
		parent.add_child(node)

	func free_all() -> void:
		if is_instance_valid(node):
			node.queue_free()
		sets.clear()
		_seat.clear()
		_last.clear()
		_all = null

	# --- дальние одной сеткой

	const FEW := 6  # меньше - незачем
	var _all: MeshInstance3D = null  # тела всех, у кого есть строка
	var _paint: ShaderMaterial = null
	var _seat: Dictionary = {}  # человек -> [строка, какое на ней тело]
	var _buf := PackedFloat32Array()  # по шестнадцать чисел на строку, как у множества
	var _pic: ImageTexture = null
	var _dirty := false
	var _busy := false
	var _again := 0  # раньше этого времени заново не складывать
	var _far := 0  # сколько дальних сейчас видно
	var _last: Array = []
	var _last_eye := Vector3.ZERO

	## У кого из толпы ещё нет строки - сложить общую сетку заново, в рабочем потоке. Пока её нет, такой рисуется множеством, как прежде.
	func _muster(figs: Array) -> void:
		if _busy or figs.size() < FEW or Time.get_ticks_msec() < _again:
			return
		var list: Array = []
		var seat := {}
		var fresh: bool = _seat.size() > 2 * shown_of(figs) + FEW  # разошлись по домам: лишние тела считать незачем
		for f: Fig in figs:
			if not f.shown:
				continue
			var key := Figures._key(f.look.body, true)
			var a: Variant = Figures._raw.get(key)
			if a == null or a[Mesh.ARRAY_COLOR] == null:
				continue  # тело ещё лепят
			fresh = fresh or not _seat.has(f) or _seat[f][1] != key
			seat[f] = [list.size(), key]
			list.append(a)
		if not fresh or list.size() < FEW:
			return
		_busy = true
		_again = Time.get_ticks_msec() + 1000
		G.job(func() -> void:
			var m := Figures._together(list)
			_mustered.call_deferred(m, seat))

	static func shown_of(figs: Array) -> int:
		var n := 0
		for f: Fig in figs:
			n += int(f.shown)
		return n

	func _mustered(m: ArrayMesh, seat: Dictionary) -> void:
		_busy = false
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			return
		if _all == null:
			_all = MeshInstance3D.new()
			_all.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			_paint = Figures.flock_mat()
			_all.material_override = _paint
			_all.custom_aabb = box
			Shade.cast(_all, false)
			node.add_child(_all)
		_all.mesh = m
		_seat = seat
		_buf = PackedFloat32Array()
		_buf.resize(seat.size() * 16)
		_pic = null
		if not _last.is_empty():
			fill(_last, _last_eye)  # строки сменились: раскладываем в том же кадре

	func _send() -> void:
		_dirty = false
		if _all == null or _buf.is_empty():
			return
		var img := Image.create_from_data(4, _buf.size() / 16, false, Image.FORMAT_RGBAF, _buf.to_byte_array())
		if _pic == null:
			_pic = ImageTexture.create_from_image(img)
			_paint.set_shader_parameter("flock", _pic)
		else:
			_pic.update(img)

	func _mark() -> void:
		if not _dirty:
			_dirty = true
			_send.call_deferred()

	func _of(key: String, body: Variant, step: int, need: int) -> Array:
		if not sets.has(key):
			var n := G.many()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			Figures.wear(mm, body, step > 1)
			n.multimesh = mm
			n.material_override = Figures.mat(step)
			n.custom_aabb = box
			Shade.cast(n, step < 2)
			node.add_child(n)
			sets[key] = [n, mm, 0]
		var q: Array = sets[key]
		if (q[1] as MultiMesh).instance_count < need:
			(q[1] as MultiMesh).instance_count = (need + 15) / 16 * 16
		return q

	## Разложить всех заново. eye - глаза в осях хозяина.
	func fill(figs: Array, eye: Vector3) -> void:
		var by := {}
		shown = 0
		_last = figs
		_last_eye = eye
		if Figures.flocks:
			_muster(figs)
		_buf.fill(0.0)
		_far = 0
		for f: Fig in figs:
			f._set = ""
			if not f.shown:
				continue
			shown += 1
			var d := f.at.distance_to(eye)
			var step := 0 if d < Figures.STEP.x - 1.5 else 3 if d > Figures.STEP.y + 1.5 else 1
			if step == 3 and Figures.flocks and _all != null and _seat.has(f) and _seat[f][1] == Figures._key(f.look.body, true):
				f._set = "*"
				f._no = _seat[f][0]
				Host.write(_buf, f._no * 16, f)
				_far += 1
				continue
			for s: int in [1, 2] if step == 1 else [step]:
				var key := "%s:%d" % [f.look.body if f.look.body is String else (f.look.body as Mesh).get_instance_id(), s]
				if not by.has(key):
					by[key] = [f.look.body, s, []]
				by[key][2].append(f)
		for key: String in by:
			var list: Array = by[key][2]
			var q := _of(key, by[key][0], by[key][1], list.size())
			var mm: MultiMesh = q[1]
			var buf := PackedFloat32Array()
			buf.resize(mm.instance_count * 16)
			for i in list.size():
				var f: Fig = list[i]
				if by[key][1] != 2:
					f._set = key
					f._no = i
				Host.write(buf, i * 16, f)
			mm.buffer = buf
			mm.visible_instance_count = list.size()
			q[2] = list.size()
			q[0].visible = true
		for key: String in sets:
			if not by.has(key):
				sets[key][1].visible_instance_count = 0
				sets[key][0].visible = false
				sets[key][2] = 0
		if _all != null:
			_all.visible = _far > 0
			_mark()

	static func write(buf: PackedFloat32Array, o: int, f: Fig) -> void:
		var k: float = f.look.size
		var c := cos(f.yaw) * k
		var s := sin(f.yaw) * k
		buf[o] = c
		buf[o + 2] = s
		buf[o + 3] = f.at.x
		buf[o + 5] = k
		buf[o + 7] = f.at.y
		buf[o + 8] = -s
		buf[o + 10] = c
		buf[o + 11] = f.at.z
		buf[o + 12] = float(Figures.POSES.find(f.pose)) + clampf(f.phase, 0.0, 0.995)
		buf[o + 13] = f.look.a
		buf[o + 14] = f.look.b

	## Один сдвинулся: переписать только его. Тающие переписываются в fill, до четверти секунды они идут по-старому.
	func move(f: Fig) -> void:
		if f._set == "*":
			if (f._no + 1) * 16 <= _buf.size():
				Host.write(_buf, f._no * 16, f)
				_mark()
			return
		if f._set == "" or not sets.has(f._set):
			return
		var mm: MultiMesh = sets[f._set][1]
		if f._no < mm.visible_instance_count:
			mm.set_instance_transform(f._no, Transform3D(Basis(Vector3.UP, f.yaw).scaled(Vector3.ONE * float(f.look.size)), f.at))

	## Вызовы и треугольники этой толпы за один проход.
	func cost() -> Vector2i:
		var out := Vector2i.ZERO
		for key: String in sets:
			if int(sets[key][2]) > 0:
				out.x += 1
				out.y += int(sets[key][2]) * ((sets[key][1] as MultiMesh).mesh.surface_get_array_index_len(0) / 3)
		if _all != null and _all.visible:
			out.x += 1
			out.y += (_all.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
		return out
