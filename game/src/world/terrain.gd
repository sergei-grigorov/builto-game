class_name Terrain
extends Node3D
## Земля вокруг игрока: рядом - подробные куски, вдали - простые плитки. Считается в рабочих потоках.

const CHUNK := 16.0
const TURF := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT  # оттенок травы

var radius := 2
var _chunks: Dictionary = {}  # Vector3i -> {mi, body, ver, empty}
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
var _under := false
var _lava: Dictionary = {}
var far_range := 1


func _ready() -> void:
	_mat_mid = G.mat("terrain:mid")
	_mat_far = G.mat("terrain:far")
	_mat_mid.set_shader_parameter("far_tile", 1.0)
	_mat_far.set_shader_parameter("far_tile", 1.0)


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
	if q.mi:
		q.mi.queue_free()
	if q.body:
		q.body.queue_free()
	_chunks.erase(k)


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


## Земля изменилась: перестроить куски вне очереди.
func refresh(keys: Array) -> void:
	for k: Vector3i in keys:
		_ver[k] = int(_ver.get(k, 0)) + 1
		if _chunks.has(k) or _want.has(k):
			_start(k)
	G.flora.refresh_grass(keys)


func _start(k: Vector3i) -> void:
	_want.erase(k)
	_running += 1
	var v := int(_ver.get(k, 0))
	var w := G.world
	G.job(func() -> void:
		var a: Array = w.build_chunk(k)
		var shape: ConcavePolygonShape3D = null
		if not a.is_empty():
			var pos: PackedVector3Array = a[0]
			var idx: PackedInt32Array = a[4]
			var f := PackedVector3Array()
			f.resize(idx.size())
			for i in idx.size():
				f[i] = pos[idx[i]]
			shape = ConcavePolygonShape3D.new()
			shape.set_faces(f)
			var heap := false
			for t: Vector2 in (a[5] as PackedVector2Array):
				if t.y > 0.5:
					heap = true
					break
			a.append(heap)
		_lock.lock()
		_done.append([k, v, a, shape])
		_lock.unlock())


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
		var q: Array = got[i]
		_running -= 1
		if int(_ver.get(q[0], 0)) != q[1]:
			continue
		_apply(q[0], q[2], q[3])
		n += 0 if (q[2] as Array).is_empty() else 1
	_tick -= dt
	if _tick < 0.0:
		_tick = 0.25
		_update_rects()
		_show_tiles()


func _apply(k: Vector3i, a: Array, shape: ConcavePolygonShape3D) -> void:
	if maxi(absi(k.x - _center.x), absi(k.z - _center.z)) > radius + 1:
		return
	var q: Dictionary = _chunks.get(k, {"mi": null, "body": null})
	if a.is_empty():
		if q.mi:
			q.mi.queue_free()
		if q.body:
			q.body.queue_free()
		_chunks[k] = {"mi": null, "body": null}
		return
	var m := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = a[0]
	arr[Mesh.ARRAY_NORMAL] = a[1]
	arr[Mesh.ARRAY_COLOR] = a[2]
	arr[Mesh.ARRAY_TEX_UV] = a[3]
	arr[Mesh.ARRAY_TEX_UV2] = a[5]
	arr[Mesh.ARRAY_CUSTOM0] = a[6]
	arr[Mesh.ARRAY_INDEX] = a[4]
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, TURF)
	if q.mi == null:
		q.mi = MeshInstance3D.new()
		q.mi.position = Vector3(k) * CHUNK
		add_child(q.mi)
		q.body = StaticBody3D.new()
		q.body.collision_layer = G.LAYER_TERRAIN
		q.body.collision_mask = 0
		q.body.position = q.mi.position
		var cs := CollisionShape3D.new()
		q.body.add_child(cs)
		add_child(q.body)
	q.mi.mesh = m
	q.mi.material_override = G.mat("terrain:heap" if a[7] else "terrain")
	q.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if G.opt.get("quality", 1) > 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(q.body.get_child(0) as CollisionShape3D).shape = shape
	_chunks[k] = q
	_lava_at(k)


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
	mi.mesh = pm
	mi.material_override = G.mat("lava")
	mi.position = Vector3((k.x + 0.5) * CHUNK, level, (k.z + 0.5) * CHUNK)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = a[0]
	arr[Mesh.ARRAY_NORMAL] = a[1]
	arr[Mesh.ARRAY_COLOR] = a[2]
	arr[Mesh.ARRAY_TEX_UV] = a[3]
	arr[Mesh.ARRAY_TEX_UV2] = a[5]
	arr[Mesh.ARRAY_CUSTOM0] = a[6]
	arr[Mesh.ARRAY_INDEX] = a[4]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, TURF)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = Vector3(q[1] * q[0], 0, q[2] * q[0])
	mi.material_override = _mat_mid if q[0] < 100.0 else _mat_far
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var d: Dictionary = G.world.dig(p, r, hard, squash)
	if not (d.chunks as Array).is_empty():
		refresh(d.chunks)
		G.build.ground_changed(p, r + 1.5)
		G.water.flood(p, r + 1.0)
		G.flora.ground_changed(p, r)
	return d


func pour(p: Vector3, volume: float, m: int) -> void:
	var d: Dictionary = G.world.pour(p, volume, m)
	refresh(d.chunks)
	G.build.ground_changed(p, 2.5)


func pack(p: Vector3, r: float) -> void:
	refresh(G.world.pack(p, r).chunks)


func paint(p: Vector3, r: float, m: int) -> void:
	refresh(G.world.paint(p, r, m).chunks)


func normal(p: Vector3) -> Vector3:
	var e := 0.35
	return Vector3(G.world.density(p - Vector3(e, 0, 0)) - G.world.density(p + Vector3(e, 0, 0)), G.world.density(p - Vector3(0, e, 0)) - G.world.density(p + Vector3(0, e, 0)), G.world.density(p - Vector3(0, 0, e)) - G.world.density(p + Vector3(0, 0, e))).normalized()
