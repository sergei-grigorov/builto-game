class_name Ores
## Руда вкраплениями: в жиле сидят гранёные куски. Где они и какие - решает место, поэтому хранить нужно только вынутые.
## Обнажился при копке - видно, выкопали вокруг - вывалился. Крупный кусок приходится колоть киркой.

const CELL := 0.52
static var KIND: Dictionary = Lang.deep({
	8: ["coal", Color("35353c"), Color("5a5b68"), "Уголь"], 9: ["ore_copper", Color("45b08e"), Color("e58a4a"), "Медная руда"],
	10: ["ore_tin", Color("b9bdd0"), Color("e6e8f4"), "Оловянная руда"], 11: ["ore_iron", Color("a8593a"), Color("d8a27c"), "Железная руда"],
	12: ["ore_gold", Color("f2b52c"), Color("ffe27a"), "Золотая руда"], 13: ["sulfur", Color("e8d83c"), Color("fff48c"), "Сера"],
	14: ["saltpeter", Color("dcd3c2"), Color("fbf7ea"), "Селитра"], 22: ["crystal", Color("9a6be6"), Color("d9b8ff"), "Кристалл"]})

const IDS: Array[String] = ["coal", "ore_copper", "ore_tin", "ore_iron", "ore_gold", "sulfur", "saltpeter", "crystal"]

static var gone: Dictionary = {}  # вынутые куски: Vector3i -> true
static var _lock := Mutex.new()


static func is_ore(m: int) -> bool:
	return KIND.has(m)


## Кусок в этой клетке: {c, p, s - поперечник, m} или пусто.
static func at_cell(w: BuiltoWorld, c: Vector3i) -> Dictionary:
	var h := hash(c)
	if h % 100 >= 58:
		return {}
	var p := (Vector3(c) + Vector3(0.2, 0.2, 0.2) + Vector3((h >> 7) & 255, (h >> 13) & 255, (h >> 19) & 255) / 255.0 * 0.6) * CELL
	var m := w.material(p)
	if not KIND.has(m):
		return {}
	var f := float((h >> 4) & 1023) / 1023.0
	var s := lerpf(0.13, 0.19, f * 1.7) if f < 0.58 else lerpf(0.22, 0.29, (f - 0.58) * 3.0) if f < 0.90 else lerpf(0.42, 0.54, (f - 0.90) * 10.0)
	_lock.lock()
	var out: bool = gone.has(c)
	_lock.unlock()
	return {} if out else {"c": c, "p": p, "s": s, "m": m}


static func take(c: Vector3i) -> void:
	_lock.lock()
	gone[c] = true
	_lock.unlock()


## Сколько руды даёт кусок.
static func worth(s: float) -> int:
	return 1 if s < 0.2 else 2 if s < 0.35 else 5


static func around(w: BuiltoWorld, p: Vector3, r: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lo := Vector3i(((p - Vector3.ONE * r) / CELL).floor())
	var hi := Vector3i(((p + Vector3.ONE * r) / CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var q := at_cell(w, Vector3i(x, y, z))
				if not q.is_empty() and w.density(q.p) > -float(q.s) * 0.3:
					out.append(q)
	return out


## Кусок, на который смотрят.
static func aimed(w: BuiltoWorld, at: Vector3) -> Dictionary:
	var best := {}
	var bd := 1e9
	for q in around(w, at, 0.4):
		var d := (q.p as Vector3).distance_to(at) - float(q.s) * 0.75
		if d < minf(bd, 0.05):
			bd = d
			best = q
	return best


## Сетка всех видимых кусков одной части земли. Работает в рабочем потоке. a - ответ ядра.
static func build(w: BuiltoWorld, org: Vector3, a: Array) -> ArrayMesh:
	if a.size() < 2 or (a[1] as Array).is_empty():
		return null
	var v: PackedVector3Array = a[1][0]
	var n: PackedVector3Array = a[1][1]
	var uv: PackedVector2Array = a[1][3]
	var seen := {}
	var st: SurfaceTool = null
	for i in v.size():
		if uv[i].y < 1.01:
			continue
		for deep: float in [0.02, 0.22]:
			var c := Vector3i(((org + v[i] - n[i] * deep) / CELL).floor())
			if seen.has(c):
				continue
			seen[c] = true
			var q := at_cell(w, c)
			if q.is_empty():
				continue
			var d := w.density(q.p)
			if d < -float(q.s) * 0.3 or d > float(q.s) * 1.1:
				continue
			if st == null:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
			# Гроздь: один крупный и несколько мелких рядом, все чуть выступают.
			var p: Vector3 = q.p - org
			var out := n[i] * clampf(d, 0.0, 0.5) * 0.8
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(c)
			shard(st, rng, p + out, q.s, q.m)
			var side := n[i].cross(Vector3(0.31, 0.77, 0.55)).normalized()
			for k in 2 + rng.randi() % 3:
				var o := side.rotated(n[i], rng.randf() * TAU) * float(q.s) * rng.randf_range(0.7, 1.2)
				shard(st, rng, p + out * 0.9 + o, float(q.s) * rng.randf_range(0.28, 0.55), q.m)
	return st.commit() if st else null


## Один гранёный кусок неправильной формы.
static func shard(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, s: float, m: int) -> void:
	var col: Array = KIND[m]
	var b := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
	var tall := 1.7 if m == 22 else 1.0
	var pts := PackedVector3Array()
	# Два кольца со срезами: сверху и снизу плоские грани, по поясу острые.
	var k := 5 + rng.randi() % 2
	for ring in 2:
		for i in k:
			var g := TAU * (i + ring * 0.5) / k + rng.randf_range(-0.22, 0.22)
			var r := rng.randf_range(0.40, 0.55)
			pts.append(Vector3(cos(g) * r, (0.16 if ring else -0.16) * tall + rng.randf_range(-0.07, 0.07), sin(g) * r))
	pts.append(Vector3(rng.randf_range(-0.12, 0.12), 0.46 * tall, rng.randf_range(-0.12, 0.12)))
	pts.append(Vector3(rng.randf_range(-0.12, 0.12), -0.46 * tall, rng.randf_range(-0.12, 0.12)))
	for i in pts.size():
		pts[i] = b * pts[i] * s
	var tri := PackedInt32Array()
	for i in k:
		var j := (i + 1) % k
		tri.append_array([i, k + i, j, j, k + i, k + j, k + i, k * 2, k + j, i, j, k * 2 + 1])
	for i in tri.size() / 3:
		var p0 := pts[tri[i * 3]]
		var p1 := pts[tri[i * 3 + 1]]
		var p2 := pts[tri[i * 3 + 2]]
		var nn := (p2 - p0).cross(p1 - p0).normalized()
		if nn.dot(p0 + p1 + p2) < 0.0:
			nn = -nn
			var t := p1
			p1 = p2
			p2 = t
		var c: Color = (col[1] as Color).lerp(col[2], rng.randf() * rng.randf())
		c = c.lightened(0.10) if i % 3 == 0 else c.darkened(0.08) if i % 3 == 1 else c
		for p: Vector3 in [p0, p1, p2]:
			st.set_normal(nn)
			st.set_color(c)
			st.set_uv(Vector2.ZERO)
			st.set_uv2(Flora.octa(p.normalized()))
			st.add_vertex(at + p)


static var _lumps: Dictionary = {}


## Крупный кусок отдельно: камень, облепленный рудой.
static func lump(id: String) -> ArrayMesh:
	if not _lumps.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(id)
		var m := 11
		for q: int in KIND:
			if KIND[q][0] == id:
				m = q
		shard(st, rng, Vector3.ZERO, 0.52, m)
		for i in 4:
			shard(st, rng, Vector3(0.24, 0, 0).rotated(Vector3.UP, i * 1.6) + Vector3(0, rng.randf_range(-0.1, 0.12), 0), rng.randf_range(0.2, 0.3), m)
		_lumps[id] = st.commit()
	return _lumps[id]


## Одна вынутая руда: небольшой гранёный кусок.
static func piece(id: String) -> ArrayMesh:
	var key := id + "/1"
	if not _lumps.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(id) + 5
		var m := 11
		for q: int in KIND:
			if KIND[q][0] == id:
				m = q
		shard(st, rng, Vector3.ZERO, 0.20, m)
		shard(st, rng, Vector3(0.07, -0.02, 0.03), 0.12, m)
		shard(st, rng, Vector3(-0.05, 0.01, -0.07), 0.10, m)
		_lumps[key] = st.commit()
	return _lumps[key]


## Вывалить кусок: мелкий - рудой, крупный - глыбой, которую ещё колоть.
static func drop(q: Dictionary, from: Vector3) -> void:
	take(q.c)
	var id: String = KIND[q.m][0]
	var to := (from - (q.p as Vector3)).normalized()
	var p: Vector3 = q.p + to * 0.12
	var v := to * 1.1 + Vector3(0, 0.5, 0)
	Fx.burst(q.p, KIND[q.m][1], 8, 2.0, 0.05)
	if float(q.s) > 0.35:
		G.loose.spawn({"id": "boulder", "n": 1, "s": 0.95, "ore": id}, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), p), v)
		G.snd.at("thud", p)
	else:
		for i in worth(q.s):
			G.loose.spawn({"id": id, "n": 1}, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), p + to * 0.1 * i), v)
	G.game.learn_item(id)


static func store() -> Array:
	var out := []
	for c: Vector3i in gone:
		out.append_array([c.x, c.y, c.z])
	return out


static func restore(a: Array) -> void:
	_lock.lock()
	gone.clear()
	for i in a.size() / 3:
		gone[Vector3i(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])] = true
	_lock.unlock()
