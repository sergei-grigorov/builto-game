class_name Ores
## Руда вкраплениями: в жиле сидят гладкие камешки, кристаллы торчат столбиками. Где они и какие - решает место, поэтому хранить нужно только вынутые.
## Обнажился при копке - видно, выкопали вокруг - вывалился. Крупный кусок приходится колоть киркой.

const CELL := 0.52
static var KIND: Dictionary = Lang.deep({
	8: ["coal", Color("33313a"), Color("4d4a55"), "Уголь"], 9: ["ore_copper", Color("5fae94"), Color("e0803f"), "Медная руда"],
	10: ["ore_tin", Color("bfc4d6"), Color("e2e5f0"), "Оловянная руда"], 11: ["ore_iron", Color("b4583a"), Color("c9714a"), "Железная руда"],
	12: ["ore_gold", Color("eab02f"), Color("f3c84c"), "Золотая руда"], 13: ["sulfur", Color("e6d33e"), Color("f6ea72"), "Сера"],
	14: ["saltpeter", Color("dcd3c2"), Color("fbf7ea"), "Селитра"], 22: ["crystal", Color("8f6fe0"), Color("b99cf4"), "Кристалл"]})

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
	for q in around(w, at, 0.6):
		# Глубокий кусок рисуется выдвинутым к поверхности (build), поэтому и взять его можно там, где он виден.
		var d := (q.p as Vector3).distance_to(at) - float(q.s) * 0.75 - clampf(w.density(q.p), 0.0, 0.5) * 0.8
		if d < minf(bd, 0.05):
			bd = d
			best = q
	return best


## Сетка всех видимых кусков одной части земли. Работает в рабочем потоке. a - ответ ядра.
static func build(w: BuiltoWorld, org: Vector3, a: Array) -> ArrayMesh:
	if a.size() < 5 or (a[4] as Array).is_empty():  # руда бывает только в «прочей» земле
		return null
	var v: PackedVector3Array = a[4][0]
	var n: PackedVector3Array = a[4][1]
	var uv: PackedVector2Array = a[4][3]
	var seen := {}
	var st: Pile = null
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
				st = Pile.new()
			# Гроздь: один крупный и несколько мелких рядом, все чуть выступают.
			var p: Vector3 = q.p - org
			var out := n[i] * clampf(d, 0.0, 0.5) * 0.8
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(c)
			shard(st, rng, p + out, q.s, q.m, n[i], true)
			var side := n[i].cross(Vector3(0.31, 0.77, 0.55)).normalized()
			var turn := rng.randf() * TAU
			var many := 3 + rng.randi() % 3
			for k in many:
				var o := side.rotated(n[i], turn + (k + rng.randf_range(-0.25, 0.25)) * TAU / many) * float(q.s) * rng.randf_range(0.52, 0.86)
				shard(st, rng, p + out * 0.9 + o, float(q.s) * rng.randf_range(0.40, 0.68), q.m, n[i])
	return st.commit() if st else null


## Собранные вершины будущей сетки.
class Pile:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var i := PackedInt32Array()

	## Вершина: блик сверху лежит в цвете, тень у породы - в его альфе.
	func put(p: Vector3, o: Vector3, col: Color, open: float) -> void:
		var q := col.lerp(Color.WHITE, pow(maxf(o.dot(Vector3(-0.45, 0.78, 0.43)), 0.0), 6.0) * 0.16)
		q.a = lerpf(0.45, 1.0, open)
		v.append(p)
		n.append(o)
		c.append(q)
		uv.append(Vector2.ZERO)
		uv2.append(Flora.octa(o))

	func commit() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_INDEX] = i
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return out


static var _eggs: Dictionary = {}


## Шар из rows колец по k точек: [точки, грани].
static func _egg(rows: int, k: int) -> Array:
	_lock.lock()
	var got: Array = _eggs.get(rows * 100 + k, [])
	if got.is_empty():
		var pts := PackedVector3Array()
		for r in rows:
			var a := PI * (r + 1.0) / (rows + 1.0)
			for i in k:
				var g := TAU * (i + 0.5 * (r % 2)) / k
				pts.append(Vector3(cos(g) * sin(a), -cos(a), sin(g) * sin(a)))
		pts.append(Vector3.UP)
		pts.append(Vector3.DOWN)
		var tri := PackedInt32Array()
		for r in rows - 1:
			for i in k:
				var j := (i + 1) % k
				if r % 2 == 0:
					tri.append_array([r * k + i, r * k + k + i, r * k + j, r * k + j, r * k + k + i, r * k + k + j])
				else:
					tri.append_array([r * k + i, r * k + k + i, r * k + k + j, r * k + i, r * k + k + j, r * k + j])
		for i in k:
			var j := (i + 1) % k
			tri.append_array([(rows - 1) * k + i, rows * k, (rows - 1) * k + j, i, j, rows * k + 1])
		tri.reverse()  # лицом наружу: у движка лицо - по часовой
		got = [pts, tri]
		_eggs[rows * 100 + k] = got
	_lock.unlock()
	return got


## Один гладкий камешек, как галька у набора: яйцо со своими пропорциями и одним пухлым боком. up - куда торчит из породы,
## big - главный в грозди: у него колец больше. Кристаллы - пучок гранёных столбиков.
static func shard(st: Pile, rng: RandomNumberGenerator, at: Vector3, s: float, m: int, up := Vector3.UP, big := false, rock := false) -> void:
	var col: Array = KIND[m]
	if m == 22 and not rock:
		for i in 3 if big else 1:
			_prism(st, rng, at, (up + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.4, 0.7), rng.randf_range(-0.7, 0.7)) * (0.35 + 0.35 * i)).normalized(), s * rng.randf_range(0.9, 1.25), s * rng.randf_range(0.17, 0.24), col)
		return
	var tilt := up.cross(Vector3(0.31, 0.77, 0.55)).normalized()
	var b := Basis(tilt, up, tilt.cross(up)) * Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
	var c := (col[1] as Color).lerp(col[2], 1.0 if rng.randf() < 0.62 else 0.0) if m == 9 else (col[1] as Color).lerp(col[2], rng.randf())
	if rock:
		c = Color("b9b2a6")
	var form := Vector3(rng.randf_range(0.52, 0.64), rng.randf_range(0.42, 0.50), rng.randf_range(0.44, 0.52))
	var egg: Array = _egg(8, 18) if rock else _egg(5, 13) if big else _egg(3, 10)
	var pts: PackedVector3Array = egg[0]
	var side := Vector3(rng.randfn(), rng.randfn() * 0.5, rng.randfn()).normalized() * rng.randf_range(0.10, 0.22)
	var from := st.v.size()
	for q in pts:
		# С одного бока пухлее: r = 1 + side.q, нормаль поправлена на наклон.
		var w := side.dot(q)
		var o := ((q * (1.0 + 2.0 * w) - side) / form).normalized()
		st.put(at + b * (q * (1.0 + w) * form) * s, b * o, c, smoothstep(-0.7, 0.5, o.y))
	for i: int in egg[1]:
		st.i.append(from + i)


## Шестигранный столбик с притуплённой макушкой.
static func _prism(st: Pile, rng: RandomNumberGenerator, at: Vector3, d: Vector3, h: float, r: float, col: Array) -> void:
	var u := d.cross(Vector3(0.31, 0.77, 0.55)).normalized()
	var w := u.cross(d)
	var c := (col[1] as Color).lerp(col[2], rng.randf())
	var a0 := rng.randf()
	for i in 6:
		var g0 := a0 + TAU * i / 6.0
		var g1 := a0 + TAU * (i + 1) / 6.0
		var o0 := u * cos(g0) + w * sin(g0)
		var o1 := u * cos(g1) + w * sin(g1)
		var f := (o0 + o1).normalized()
		# Нормали между гранью и ребром: грани читаются, рёбра мягкие.
		var n0 := (f * 1.5 + o0).normalized()
		var n1 := (f * 1.5 + o1).normalized()
		var top := at + d * h * 0.62
		var tip := at + d * h
		for q: Array in [[at - d * h * 0.15 + o0 * r * 0.85, n0, 0.0], [top + o0 * r, n0, 0.7], [top + o1 * r, n1, 0.7], [at - d * h * 0.15 + o0 * r * 0.85, n0, 0.0], [top + o1 * r, n1, 0.7], [at - d * h * 0.15 + o1 * r * 0.85, n1, 0.0], [top + o0 * r, (n0 + d * 0.8).normalized(), 0.8], [tip, (f * 0.5 + d).normalized(), 1.0], [top + o1 * r, (n1 + d * 0.8).normalized(), 0.8]]:
			st.i.append(st.v.size())
			st.put(q[0], q[1], c.lerp(Color(0.95, 0.90, 1.0), 0.45 * float(q[2]) * float(q[2])), 0.35 + 0.65 * float(q[2]))


static var _lumps: Dictionary = {}


## Крупный кусок отдельно: камень, облепленный рудой.
static func lump(id: String) -> ArrayMesh:
	var had: Variant = G.peek(_lumps, id)
	if had == null:
		var st := Pile.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(id)
		var m := 11
		for q: int in KIND:
			if KIND[q][0] == id:
				m = q
		shard(st, rng, Vector3.ZERO, 0.60, m, Vector3.UP, true, true)
		for i in 9:  # комки руды наполовину торчат из серого валуна
			var h := 0.85 - i * 0.17
			var d := Vector3(sqrt(maxf(0.0, 1.0 - h * h)), h, 0.0).rotated(Vector3.UP, i * 2.4)
			shard(st, rng, d * Vector3(0.29, 0.24, 0.27), rng.randf_range(0.18, 0.27), m, d, true)
		had = G.keep(_lumps, id, st.commit())
	return had


const LUMP := 0.95  # во сколько раз глыба с рудой больше обычной


## Слепить заранее всё, что понадобится drop для этих кусков: модель глыбы и её форму. Зовут из рабочего потока.
static func ready(all: Array[Dictionary]) -> void:
	for q in all:
		if float(q.s) > 0.35:
			G.ripen([LooseItem.hull(lump(KIND[q.m][0]), LUMP)])


## Вывалить кусок: мелкий - рудой, крупный - глыбой, которую ещё колоть.
static func drop(q: Dictionary, from: Vector3) -> void:
	take(q.c)
	var id: String = KIND[q.m][0]
	var to := (from - (q.p as Vector3)).normalized()
	var p: Vector3 = q.p + to * 0.12
	var v := to * 1.1 + Vector3(0, 0.5, 0)
	Fx.burst(q.p, KIND[q.m][1], 8, 2.0, 0.05)
	if float(q.s) > 0.35:
		G.loose.spawn({"id": "boulder", "n": 1, "s": LUMP, "ore": id}, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), p), v)
		G.snd.at("thud", p)
	else:
		for i in worth(q.s):
			if i > 0 or from.distance_to(p) > Spill.CLEAR:  # первый - сразу, остальные по одному за кадр
				G.loose.later({"id": id, "n": 1}, p + to * 0.1 * i, v, false, true)
			else:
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
