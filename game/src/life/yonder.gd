class_name Yonder
## Дальние дома города - по одной сетке на двор в сто с лишним метров. Видов домов десятки, и куча почти каждого вида - один дом, то есть свой
## вызов отрисовки на три сотни граней. Рисунка на стенах с такого расстояния уже нет (lite гасит его к шестидесяти метрам), цвет и свет
## считаются в вершинах, поэтому сросшиеся дома на вид те же самые.
## Каждый дальний дом нарисован ровно в одном месте: либо здесь, либо в куче своего вида. Сетку лепит рабочий поток, а встаёт она только
## вместе с новой раскладкой города, см. Quarter._draw: в том же кадре дом уходит из кучи. Подошли к дому, сожгли или снесли его - его вершины
## тут же сходятся в точку, перестраивать ради этого ничего не нужно.

const SIDE := 128.0  # как у дальних куч, см. Quarter.PLOT
const STAY := 66.0  # м до ближней стены: ближе рисунок уже проступает. С запасом: город перекладывают раз в пять метров пути
const COME := 74.0  # а берём отсюда: на самой границе дом не ходил бы туда-сюда
const LEAST := 3  # меньше домов не сращиваем
const PATIENCE := 3000  # мс: одного-двух недостающих ждём столько, чтобы на ходу не лепить двор ради каждого

static var _raws: Dictionary = {}  # вид дома -> точки его самой простой модели и её ступени


## Дом i стоит в общей сетке двора. Ложь - ему место в куче. Зовёт раскладка; j - она сама.
static func keeps(t: Quarter.Town, j: Dictionary, i: int, spot: Dictionary, gap: float) -> bool:
	var off := gap - float(spot.girth)
	if off < STAY or spot.bare or spot.has("lone"):
		return false
	var y: Vector2i = spot.yard
	var h: Array = j.hold.get(y, [])
	var c: Dictionary = h[0] if not h.is_empty() else j.ready.get(y, t.yards.get(y, {}))
	var here: bool = not c.is_empty() and is_same(c.lots, j.lots) and is_same(c.live.get(i), spot)
	if here or off >= COME:
		(j.want.get_or_add(y, []) as Array).append([i, spot])
	if not here:
		return false
	if h.is_empty():
		h = [c, {}]
		j.hold[y] = h
	h[1][i] = true
	return true


## Раскладка готова: кучи уже переставлены, и в этом же кадре встают и пустеют дворы.
static func settle(t: Quarter.Town, j: Dictionary) -> void:
	for y: Vector2i in j.ready:
		if is_same(t.fresh.get(y), j.ready[y]):
			t.fresh.erase(y)
	for y: Vector2i in t.yards.keys():
		if not j.hold.has(y) or not is_same(j.hold[y][0], t.yards[y]):
			_free(t.yards[y])
			t.yards.erase(y)
	for y: Vector2i in j.hold:
		var c: Dictionary = j.hold[y][0]
		for i: int in c.live.keys():
			if not (j.hold[y][1] as Dictionary).has(i):
				_blank(c, i)
		if c.node == null:
			var n := MeshInstance3D.new()
			n.mesh = c.mesh
			n.material_override = G.mat("lite")
			n.position = _middle(y)
			Shade.cast(n, false)
			t.node.add_child(n)
			c.node = n
			Laps.made(&"двор вдали")
		t.yards[y] = c
	for y: Vector2i in j.want:
		if t.molding.has(y) or t.fresh.has(y):
			continue
		var list: Array = j.want[y]
		var c: Dictionary = t.yards.get(y, {})
		if c.is_empty():
			if list.size() < LEAST:
				continue
		else:
			var lack := list.size() - (c.live as Dictionary).size()
			var old: bool = Time.get_ticks_msec() - int(c.born) > PATIENCE
			if lack < LEAST and not (lack > 0 and old) and int(c.holes) <= (c.live as Dictionary).size():
				continue
		_mold(t, y, list, j.lots)


## Дома i здесь больше нет: сразу, не дожидаясь раскладки.
static func leave(t: Quarter.Town, i: int) -> void:
	for all: Dictionary in [t.yards, t.fresh]:
		for y: Vector2i in all:
			if (all[y].live as Dictionary).has(i):
				_blank(all[y], i)


static func _middle(y: Vector2i) -> Vector3:
	return Vector3((y.x + 0.5) * SIDE, 0, (y.y + 0.5) * SIDE)


## Все точки дома - в одну: граней без площади видеочип не рисует. Места лежат в начале списка точек, по двенадцать байт.
static func _blank(c: Dictionary, i: int) -> void:
	c.live.erase(i)
	c.holes += 1
	var none := PackedByteArray()
	none.resize(int(c.at[i][1]) * 12)
	(c.mesh as ArrayMesh).surface_update_vertex_region(0, int(c.at[i][0]) * 12, none)


static func _free(c: Dictionary) -> void:
	if is_instance_valid(c.node):
		(c.node as Node3D).visible = false
		(c.node as Node).queue_free()


static func _mold(t: Quarter.Town, y: Vector2i, list: Array, lots: Array) -> void:
	t.molding[y] = true
	var mid := _middle(y)
	G.job(func() -> void:
		var got := weld(list, mid)
		(func() -> void:
			t.molding.erase(y)
			for q: Array in list:
				if got.is_empty() or not got.live.has(q[0]):
					q[1].lone = true  # срастить такой дом нельзя: больше не просим
			if not is_instance_valid(t.node) or got.is_empty() or not is_same(t.v.get("lots"), lots):
				return
			got.merge({"node": null, "holes": 0, "lots": lots, "born": Time.get_ticks_msec()})
			t.fresh[y] = got
			if t.molding.is_empty():
				t.dirty = true).call_deferred(), false, mid)


## Срастить дома: list - [[номер, его место, см. Quarter._spot]...]. Отдаёт {mesh, at: номер -> [первая точка, сколько], live: номер -> место}.
static func weld(list: Array, mid: Vector3) -> Dictionary:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var at := {}
	var live := {}
	var rows := []  # [часть дома, с какой точки она начинается]
	var sizes := {}
	for q: Array in list:
		var raw := _raw(q[1].key)
		if raw.is_empty():
			continue
		var f: Transform3D = q[1].f
		f.origin -= mid
		var from := v.size()
		for part: Dictionary in raw:
			rows.append([part, v.size()])
			_shift(idx, part.idx, v.size())
			v.append_array(f * (part.v as PackedVector3Array))
			n.append_array(Transform3D(f.basis, Vector3.ZERO) * (part.n as PackedVector3Array))
			c.append_array(part.c)
			uv.append_array(part.uv)
			for k: float in part.steps:
				sizes[snappedf(k, 0.01)] = true
		at[q[0]] = [from, v.size() - from]
		live[q[0]] = q[1]
	if live.is_empty():
		return {}
	# Ступени, что движок выбирал каждой куче: на каждую величину - самая простая, какая ей не больше.
	var steps := {}
	var all := sizes.keys()
	all.sort()
	var was := idx.size()
	for k: float in all:
		var out := PackedInt32Array()
		for r: Array in rows:
			var best: PackedInt32Array = r[0].idx
			var bk := 0.0
			for z: float in r[0].steps:
				if z <= k and z > bk:
					bk = z
					best = r[0].steps[z]
			_shift(out, best, r[1])
		if out.size() < was * 0.8:
			was = out.size()
			steps[k] = out
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], steps)
	return {"mesh": m, "at": at, "live": live}


static func _shift(to: PackedInt32Array, part: PackedInt32Array, by: int) -> void:
	var from := to.size()
	to.resize(from + part.size())
	for i in part.size():
		to[from + i] = part[i] + by


## Самая простая модель дома точками, по частям: и дерево, и кладку красит один lite, см. Quarter._painted. Пусто - срастить её нельзя.
static func _raw(key: String) -> Array:
	var had: Variant = G.peek(_raws, key)
	if had != null:
		return had
	var out := []
	var m: ArrayMesh = Quarter.model(key)[3]
	Laps.asked(&"дом вдали")
	for s in m.get_surface_count() if G.noted(m, "soil") == null else 0:
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array(range(v.size())) if a[Mesh.ARRAY_INDEX] == null else a[Mesh.ARRAY_INDEX] as PackedInt32Array
		var steps := {}
		for l: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), s).get("lods", []):
			var b: PackedByteArray = l.index_data
			var ids := PackedInt32Array()
			if v.size() <= 65536:
				ids.resize(b.size() / 2)
				for i in ids.size():
					ids[i] = b.decode_u16(i * 2)
			else:
				ids = b.to_int32_array()
			steps[float(l.edge_length)] = ids
		if v.is_empty() or a[Mesh.ARRAY_NORMAL] == null or a[Mesh.ARRAY_COLOR] == null or a[Mesh.ARRAY_TEX_UV] == null:
			out = []
			break
		out.append({"v": v, "n": a[Mesh.ARRAY_NORMAL], "c": a[Mesh.ARRAY_COLOR], "uv": a[Mesh.ARRAY_TEX_UV], "idx": idx, "steps": steps})
	return G.keep(_raws, key, out)


## Все ли простые дома нарисованы ровно по разу: [ни разу, дважды]. Проверкам; пока город раскладывают - пусто.
static func odd(t: Quarter.Town) -> Array:
	if t.dirty or not t.sorting.is_empty():
		return []
	var n := {}
	for name: String in t.order:
		if t.mm.has(name) and (name.contains("#1") or name.contains("#3")):
			for i: int in t.order[name]:
				n[i] = int(n.get(i, 0)) + 1
	for y: Vector2i in t.yards:
		for i: int in t.yards[y].live:
			n[i] = int(n.get(i, 0)) + 1
	var lost := t.plain.keys().filter(func(i: int) -> bool: return not n.has(i))
	return [lost, n.keys().filter(func(i: int) -> bool: return n[i] > 1)]
