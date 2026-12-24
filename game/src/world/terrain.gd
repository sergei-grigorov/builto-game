class_name Terrain
extends Node3D
## Земля вокруг игрока: рядом - подробные куски, вдали - простые плитки. Считается в рабочих потоках.
## Кусок 16 м - одна сетка, пока в нём не копали. Потом он состоит из восьми частей по 8 м, и каждая
## правка перестраивает только те, до которых достала. Части одной правки встают в одном кадре.

const CHUNK := 16.0
const TURF := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT  # оттенок травы

var radius := 2
var _chunks: Dictionary = {}  # Vector3i -> {mi, body, parts}, части - {mi, body} по номеру 8-метровой клетки
var _flying: Dictionary = {}  # Vector3i -> сколько сборок куска целиком в работе
var _part_ver: Dictionary = {}
var _bodies: Array = []  # тела столкновений ставим по одному за кадр: физика строит их в главном потоке
var _grass_dirty: Dictionary = {}
var _grass_wait := 0.0
var _want: Dictionary = {}  # Vector3i -> версия, которую ждём
var _ver: Dictionary = {}
var _done: Array = []
var _lock := Mutex.new()
var _running := 0
var _center := Vector3i(99999, 0, 0)
var _cols: Dictionary = {}  # Vector2i -> [минимум y, максимум y] кусков поверхности
var _tiles: Dictionary = {}  # [размер, x, z] -> узел
var _tile_wait: Dictionary = {}
var _near_rect := Vector4()
var _mid_rect := Vector4()
var _mat_mid: ShaderMaterial
var _mat_far: ShaderMaterial
var _tick := 0.0
var _again: Dictionary = {}  # куски, которым сменили одежду: перестроить, когда не до срочного
var _under := false
var _lava: Dictionary = {}
var magma: Magma
var horizon: Horizon
var far_range := 1


func _ready() -> void:
	magma = Magma.new()
	magma.visible = false
	add_child(magma)
	horizon = Horizon.new()
	add_child(horizon)
	_mat_mid = G.mat("terrain_far:mid")
	_mat_far = G.mat("terrain_far:far")


func key_at(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CHUNK), floori(p.y / CHUNK), floori(p.z / CHUNK))


func _column(c: Vector2i) -> Array:
	if not _cols.has(c):
		var lo := 1e9
		var hi := -1e9
		for i in 5:
			for j in 5:
				var h := G.world.height((c.x + i * 0.25) * CHUNK, (c.y + j * 0.25) * CHUNK)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		_cols[c] = [floori((lo - 3.0) / CHUNK), floori((hi + 2.0) / CHUNK)]
	return _cols[c]


func _needed(c: Vector3i) -> Dictionary:
	var out := {}
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var r: Array = _column(Vector2i(c.x + dx, c.z + dz))
			var pr := maxi(absi(dx), absi(dz))
			for y in range(r[0], r[1] + 1):
				out[Vector3i(c.x + dx, y, c.z + dz)] = pr
	# Под землёй нужен запас шире: в пещере видно дальше соседнего куска.
	var w := 2 if G.player and G.player.deep > 4.0 else 1
	for dx in range(-w, w + 1):
		for dz in range(-w, w + 1):
			for dy in range(-1, 2):
				var k := Vector3i(c.x + dx, c.y + dy, c.z + dz)
				if not out.has(k):
					out[k] = maxi(maxi(absi(dx), absi(dz)), absi(dy)) * 2
	return out


func update_around(p: Vector3) -> void:
	var c := key_at(p)
	var under: bool = G.player and G.player.deep > 4.0
	if c == _center and under == _under:
		return
	_under = under
	_center = c
	var need := _needed(c)
	for k: Vector3i in _chunks.keys():
		if not need.has(k) and (maxi(absi(k.x - c.x), absi(k.z - c.z)) > radius or absi(k.y - c.y) > 2):
			_drop(k)
	_want.clear()
	for k: Vector3i in need:
		if not _chunks.has(k):
			_want[k] = need[k]
	_tiles_around(p)
	if _cols.size() > 900:
		_cols.clear()


func _drop(k: Vector3i) -> void:
	var q: Dictionary = _chunks[k]
	_free_piece(q)
	for i: Vector3i in q.parts:
		_free_piece(q.parts[i])
	_chunks.erase(k)


func _free_piece(q: Dictionary) -> void:
	if q.mi:
		q.mi.queue_free()
	if q.body:
		q.body.queue_free()
	q.mi = null
	q.body = null


func loaded(p: Vector3) -> bool:
	return _chunks.has(key_at(p))


## Доля готового вокруг точки, для экрана загрузки.
func progress() -> float:
	if _center.x == 99999:
		return 0.0
	var need := _needed(_center)
	var n := 0
	for k: Vector3i in need:
		if _chunks.has(k):
			n += 1
	return float(n) / need.size()


## Земля изменилась: перестроить задетые части вне очереди. d - ответ ядра на правку.
func refresh(d: Dictionary) -> void:
	var items: Array = []
	var whole := {}
	for p: Vector3i in d.parts:
		var c := Vector3i(p.x >> 1, p.y >> 1, p.z >> 1)
		if _chunks.has(c):
			_part_ver[p] = int(_part_ver.get(p, 0)) + 1
			items.append([p, true, _part_ver[p]])
		elif _flying.has(c):
			whole[c] = true
	if not items.is_empty():
		_build(items)
	for c: Vector3i in whole:
		_start(c)
	for k: Vector3i in d.chunks:
		_grass_dirty[k] = true
	if G.flora != null:
		G.flora.dug(d.chunks)
	_grass_wait = 0.4


## Земля та же, а рисунок на ней другой (протоптали дорогу): перестроим кусок, как только разойдёмся со срочным.
func again(k: Vector3i) -> void:
	if _chunks.has(k) or _flying.has(k):
		_again[k] = true


func _start(k: Vector3i) -> void:
	_want.erase(k)
	_again.erase(k)
	_flying[k] = int(_flying.get(k, 0)) + 1
	_ver[k] = int(_ver.get(k, 0)) + 1
	var items: Array = []
	if G.world.split(k):
		for i in 8:
			var p := k * 2 + Vector3i(i & 1, i >> 2, (i >> 1) & 1)
			_part_ver[p] = int(_part_ver.get(p, 0)) + 1
			items.append([p, true, _part_ver[p]])
	else:
		items.append([k, false, _ver[k]])
	_build(items, k)


## Построить сетки в рабочих потоках; готовы все - отдать разом.
func _build(items: Array, chunk: Variant = null) -> void:
	_running += 1
	var w := G.world
	var batch := {"left": items.size(), "got": [], "chunk": chunk, "ver": _ver.get(chunk, 0) if chunk != null else 0}
	for q: Array in items:
		G.job(func() -> void:
			var a: Array = w.build_part(q[0]) if q[1] else w.build_chunk(q[0])
			var mesh: ArrayMesh = null
			var shape: Array[ConcavePolygonShape3D] = []
			var ore: ArrayMesh = null
			if not a.is_empty():
				mesh = _mesh(a)
				shape = _shapes(a[2], CHUNK * (0.5 if q[1] else 1.0))
				ore = Ores.build(w, Vector3(q[0]) * CHUNK * (0.5 if q[1] else 1.0), a)
			_lock.lock()
			batch.got.append([q[0], q[1], q[2], mesh, shape, ore])
			batch.left -= 1
			if batch.left == 0:
				_done.append(batch)
			_lock.unlock())


## Земля для столкновений четвертями куска: движок строит дерево граней при первом касании, и целый кусок разом - это рывок.
static func _shapes(f: PackedVector3Array, side: float) -> Array[ConcavePolygonShape3D]:
	var out: Array[ConcavePolygonShape3D] = []
	var quarter: Array[PackedVector3Array] = [f]
	if f.size() > 3000:
		quarter = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		var half := side * 1.5
		for i in range(0, f.size(), 3):
			var q := quarter[(1 if f[i].x + f[i + 1].x + f[i + 2].x > half else 0) + (2 if f[i].z + f[i + 1].z + f[i + 2].z > half else 0)]
			q.append(f[i])
			q.append(f[i + 1])
			q.append(f[i + 2])
	for q in quarter:
		if q.is_empty():
			continue
		var s := ConcavePolygonShape3D.new()
		s.set_faces(q)
		out.append(s)
	return out


## С какого расстояния видна прореженная сетка: метров на точку экрана, около 18 и 36 метров от глаз.
const THIN: Array[float] = [0.025, 0.05]


## Из одной сетки ядра - до двух поверхностей: чистая трава и всё остальное. Имена материалов лежат в метке.
static func _mesh(parts: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	var mats: Array[String] = []
	for i in 2:
		var a: Array = parts[i]
		if a.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = a[0]
		arr[Mesh.ARRAY_NORMAL] = a[1]
		arr[Mesh.ARRAY_COLOR] = a[2]
		arr[Mesh.ARRAY_TEX_UV] = a[3]
		arr[Mesh.ARRAY_TEX_UV2] = a[5]
		arr[Mesh.ARRAY_CUSTOM0] = a[6]
		arr[Mesh.ARRAY_INDEX] = a[4]
		var far := {}
		if a.size() > 7:
			for k in (a[7] as Array).size():
				if (a[7][k] as PackedInt32Array).size() < (a[4] as PackedInt32Array).size():
					far[THIN[k]] = a[7][k]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], far, TURF)
		mats.append(["turf", "terrain"][i])
	m.set_meta("mats", mats)
	return m


func _process(dt: float) -> void:
	if G.world == null:
		return
	var limit := 4 if G.player == null or not G.player.active else 3
	while _running < limit and not _want.is_empty():
		var best: Vector3i
		var bp := 1000
		for k: Vector3i in _want:
			if _want[k] < bp:
				bp = _want[k]
				best = k
		_start(best)
	if _running < 2 and _want.is_empty() and not _again.is_empty():
		var k := Vector3i.ZERO
		var near := 1 << 30
		for i: Vector3i in _again:
			var d := maxi(absi(i.x - _center.x), absi(i.z - _center.z)) * 4 + absi(i.y - _center.y)
			if d < near:
				near = d
				k = i
		if _chunks.has(k):
			_start(k)
		else:
			_again.erase(k)
	_lock.lock()
	var got := _done
	_done = []
	_lock.unlock()
	var n := 0
	for i in got.size():
		if n >= 2 and G.player and G.player.active:
			_lock.lock()
			_done.append_array(got.slice(i))
			_lock.unlock()
			break
		_running -= 1
		n += 1 if _apply(got[i]) else 0
	# За кадр - одна четверть земли; ближние куски ждать не могут и ставятся целиком в _place.
	if not _bodies.is_empty() and _body(_bodies[0], true):
		_bodies.pop_front()
	if not _grass_dirty.is_empty():
		_grass_wait -= dt
		if _grass_wait < 0.0:
			G.flora.refresh_grass(_grass_dirty.keys())
			_grass_dirty.clear()
	_tick -= dt
	if _tick < 0.0:
		_tick = 0.25
		_update_rects()
		_show_tiles()


func _apply(batch: Dictionary) -> bool:
	if batch.chunk != null:
		var k: Vector3i = batch.chunk
		_flying[k] -= 1
		if _flying[k] <= 0:
			_flying.erase(k)
		if batch.ver != _ver[k] or maxi(absi(k.x - _center.x), absi(k.z - _center.z)) > radius + 1:
			return false
		if not _chunks.has(k):
			_chunks[k] = {"mi": null, "body": null, "parts": {}}
			_lava_at(k)
	var any := false
	for g: Array in batch.got:
		var part: bool = g[1]
		var k: Vector3i = g[0]
		var c := Vector3i(k.x >> 1, k.y >> 1, k.z >> 1) if part else k
		if not _chunks.has(c) or part and _part_ver.get(k, 0) != g[2]:
			continue
		var q: Dictionary = _chunks[c]
		if part:
			if not q.parts.has(k):
				q.parts[k] = {"mi": null, "body": null}
			q = q.parts[k]
		_place(q, Vector3(k) * CHUNK * (0.5 if part else 1.0), g[3], g[4], g[5])
		any = any or g[3] != null
	# Пока не готовы все восемь частей, видна прежняя целая сетка.
	for g: Array in batch.got:
		var k: Vector3i = g[0]
		var q: Dictionary = _chunks.get(Vector3i(k.x >> 1, k.y >> 1, k.z >> 1) if g[1] else k, {})
		if g[1] and not q.is_empty() and q.mi:
			var full: bool = q.parts.size() == 8
			for i: Vector3i in q.parts:
				if q.parts[i].mi:
					q.parts[i].mi.visible = full
			if full:
				_free_piece(q)
	return any


func _place(q: Dictionary, at: Vector3, mesh: ArrayMesh, shape: Array[ConcavePolygonShape3D], ore: ArrayMesh = null) -> void:
	if mesh == null:
		_free_piece(q)
		return
	if q.mi == null:
		q.mi = MeshInstance3D.new()
		q.mi.position = at
		Shade.cast(q.mi, false)
		add_child(q.mi)
	q.mi.mesh = mesh
	for n: Node in q.mi.get_children():
		n.queue_free()
	if ore:
		var o := MeshInstance3D.new()
		o.mesh = ore
		o.material_override = G.mat("solid")
		o.visibility_range_end = 46.0
		Shade.cast(o, false)
		q.mi.add_child(o)
	var mats: Array = mesh.get_meta("mats")
	for i in mats.size():
		q.mi.set_surface_override_material(i, G.mat(mats[i]))
	if q.body == null and (G.player == null or not G.player.active or at.distance_squared_to(G.player.global_position) < 900.0):
		_body([q, at, shape])  # рядом ждать нельзя: провалится под землю
	else:
		_bodies.append([q, at, shape])


## Поставить землю под ноги: [кусок, место, формы]. slow - по одной форме за вызов. Возвращает, всё ли готово.
func _body(b: Array, slow := false) -> bool:
	var q: Dictionary = b[0]
	if q.mi == null:
		return true
	var shapes: Array = b[2]
	if q.body == null:
		q.body = StaticBody3D.new()
		q.body.collision_layer = G.LAYER_TERRAIN
		q.body.collision_mask = 0
		q.body.position = b[1]
		add_child(q.body)
	var k: int = b[3] if b.size() > 3 else 0
	while k < shapes.size():
		var c: CollisionShape3D
		if k < q.body.get_child_count():
			c = q.body.get_child(k)
			c.shape = shapes[k]
		else:
			c = CollisionShape3D.new()
			c.shape = shapes[k]
			q.body.add_child(c)
		k += 1
		if slow and k < shapes.size():
			if b.size() > 3:
				b[3] = k
			else:
				b.append(k)
			return false
	for i in range(q.body.get_child_count() - 1, shapes.size() - 1, -1):
		var c: Node = q.body.get_child(i)
		q.body.remove_child(c)
		c.queue_free()
	return true


func _lava_at(k: Vector3i) -> void:
	var level := -44.0
	if k.y != floori(level / CHUNK):
		var c: Dictionary = G.world.column((k.x + 0.5) * CHUNK, (k.z + 0.5) * CHUNK)
		level = c.lava
		if level < -900 or floori(level / CHUNK) != k.y:
			return
	if _lava.has(k) and is_instance_valid(_lava[k]):
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(CHUNK, CHUNK)
	pm.subdivide_width = 11
	pm.subdivide_depth = 11
	mi.mesh = pm
	mi.material_override = G.mat("lava")
	mi.position = Vector3((k.x + 0.5) * CHUNK, level, (k.z + 0.5) * CHUNK)
	Shade.cast(mi, false)
	add_child(mi)
	_lava[k] = mi


# --- дальние плитки


func _tiles_around(p: Vector3) -> void:
	var need := {}
	for q: Array in [[64.0, 2 + far_range, 16], [256.0, 2 + far_range, 16]]:
		var s: float = q[0]
		var cx := floori(p.x / s)
		var cz := floori(p.z / s)
		for i in range(-q[1], q[1] + 1):
			for j in range(-q[1], q[1] + 1):
				need["%d,%d,%d" % [int(s), cx + i, cz + j]] = [s, cx + i, cz + j, q[2]]
	for k: String in _tiles.keys():
		if not need.has(k):
			_tiles[k].queue_free()
			_tiles.erase(k)
	for k: String in need:
		if not _tiles.has(k) and not _tile_wait.has(k):
			_tile_wait[k] = true
			var q: Array = need[k]
			var w := G.world
			G.job(func() -> void:
				var a: Array = w.build_far(q[1] * q[0], q[2] * q[0], q[0], q[3])
				_tile_done.call_deferred(k, q, a))


func _tile_done(k: String, q: Array, a: Array) -> void:
	_tile_wait.erase(k)
	if G.world == null or _tiles.has(k):
		return
	var m := _mesh([[], a])
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = Vector3(q[1] * q[0], 0, q[2] * q[0])
	mi.material_override = _mat_mid if q[0] < 100.0 else _mat_far
	Shade.cast(mi, false)
	mi.custom_aabb = m.get_aabb().grow(2.0)
	add_child(mi)
	_tiles[k] = mi
	G.water.far_tile(mi, a, q[0])


func _update_rects() -> void:
	if _center.x == 99999:
		return
	# Подробная область без недогруженных краёв: под ней дальние плитки прячутся.
	var lo := Vector2i(_center.x - radius, _center.z - radius)
	var hi := Vector2i(_center.x + radius, _center.z + radius)
	for pass_i in radius + 1:
		if lo.x > hi.x or lo.y > hi.y:
			break
		var bad := [false, false, false, false]
		for x in range(lo.x, hi.x + 1):
			bad[0] = bad[0] or not _col_ready(Vector2i(x, lo.y))
			bad[1] = bad[1] or not _col_ready(Vector2i(x, hi.y))
		for z in range(lo.y, hi.y + 1):
			bad[2] = bad[2] or not _col_ready(Vector2i(lo.x, z))
			bad[3] = bad[3] or not _col_ready(Vector2i(hi.x, z))
		if not (bad[0] or bad[1] or bad[2] or bad[3]):
			break
		lo += Vector2i(int(bad[2]), int(bad[0]))
		hi -= Vector2i(int(bad[3]), int(bad[1]))
	var r := Vector4(lo.x * CHUNK, lo.y * CHUNK, (hi.x + 1) * CHUNK, (hi.y + 1) * CHUNK)
	if r != _near_rect:
		_near_rect = r
		_mat_mid.set_shader_parameter("hole", r)
		G.flora.set_hole(r)
		G.water.set_hole("near", r)
	var p := Vector3(_center) * CHUNK
	var cx := floori(p.x / 64.0)
	var cz := floori(p.z / 64.0)
	var n := 2 + far_range
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			if not _tiles.has("64,%d,%d" % [cx + i, cz + j]):
				return
	_mid_rect = Vector4((cx - n) * 64.0 + 2.0, (cz - n) * 64.0 + 2.0, (cx + n + 1) * 64.0 - 2.0, (cz + n + 1) * 64.0 - 2.0)
	_mat_far.set_shader_parameter("hole", _mid_rect)
	G.water.set_hole("mid", _mid_rect)
	cx = floori(p.x / 256.0)
	cz = floori(p.z / 256.0)
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			if not _tiles.has("256,%d,%d" % [cx + i, cz + j]):
				return
	G.water.set_hole("far", Vector4((cx - n) * 256.0, (cz - n) * 256.0, (cx + n + 1) * 256.0, (cz + n + 1) * 256.0))


## Дальние плитки внутри подробной области не нужны, а под землёй не нужны вовсе: в пещере
## они выглядели бы зелёной стеной.
func _show_tiles() -> void:
	var under := false
	if G.player:
		var p := G.player.global_position
		under = p.y < G.world.height(p.x, p.z) - 6.0
	horizon.visible = not under
	for k: String in _tiles:
		var mi: MeshInstance3D = _tiles[k]
		var s := float(k.get_slice(",", 0))
		var r := _near_rect if s < 100.0 else _mid_rect
		var x := mi.position.x
		var z := mi.position.z
		mi.visible = not under and not (x > r.x + 6.0 and z > r.y + 6.0 and x + s < r.z - 6.0 and z + s < r.w - 6.0)


func _col_ready(c: Vector2i) -> bool:
	var r: Array = _column(c)
	for y in range(r[0], r[1] + 1):
		if not _chunks.has(Vector3i(c.x, y, c.y)):
			return false
	return true


# --- копка и насыпь


func dig(p: Vector3, r: float, hard: float, squash := 1.0) -> Dictionary:
	var ores := Ores.around(G.world, p, r + 0.35)
	var d: Dictionary = G.world.dig(p, r, hard, squash)
	if not (d.chunks as Array).is_empty():
		# Кусок, вокруг которого не осталось породы, вываливается.
		for q in ores:
			if G.world.density(q.p) < -float(q.s) * 0.3:
				Ores.drop(q, G.player.eye() if G.player else p)
		refresh(d)
		G.build.ground_changed(p, r + 1.5)
		G.water.flood(p, r + 1.0)
		G.flora.ground_changed(p, r)
	return d


func pour(p: Vector3, volume: float, m: int) -> void:
	var d: Dictionary = G.world.pour(p, volume, m)
	refresh(d)
	G.build.ground_changed(p, 2.5)


func pack(p: Vector3, r: float) -> void:
	refresh(G.world.pack(p, r))


func paint(p: Vector3, r: float, m: int) -> void:
	refresh(G.world.paint(p, r, m))


func normal(p: Vector3) -> Vector3:
	var e := 0.35
	return Vector3(G.world.density(p - Vector3(e, 0, 0)) - G.world.density(p + Vector3(e, 0, 0)), G.world.density(p - Vector3(0, e, 0)) - G.world.density(p + Vector3(0, e, 0)), G.world.density(p - Vector3(0, 0, e)) - G.world.density(p + Vector3(0, 0, e))).normalized()
