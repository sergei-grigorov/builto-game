class_name Water
extends Node3D
## Моря, реки, каналы и колодцы. Волны считаются одинаково здесь и в шейдере - по ним качаются суда.

const TILE := 16.0

var amp := 0.18
var clock := 0.0
var _tiles: Dictionary = {}
var _wait: Dictionary = {}
var _center := Vector2i(99999, 0)
var _far: MeshInstance3D
var _mat_near: ShaderMaterial
var _mat_far: ShaderMaterial


func _ready() -> void:
	_mat_near = G.mat("water:near")
	_mat_near.set_shader_parameter("near_tile", 1.0)
	_mat_far = G.mat("water:far")
	_far = MeshInstance3D.new()
	_far.mesh = _far_mesh()
	_far.material_override = _mat_far
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_far.position.y = -0.02
	_far.custom_aabb = AABB(Vector3(-3000, -100, -3000), Vector3(6000, 120, 6000))
	add_child(_far)


## Большая плоскость с мелкой сеткой у центра: по ней вырезается место ближней воды.
func _far_mesh() -> ArrayMesh:
	var xs: Array[float] = [-3000, -900, -300]
	for i in range(-18, 19):
		xs.append(i * 8.0)
	xs.append_array([300.0, 900.0, 3000.0])
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var n := xs.size()
	for z in xs:
		for x in xs:
			v.append(Vector3(x, 0, z))
			c.append(Color(1, 1, 1))
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n + 1, a, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func set_hole(r: Vector4) -> void:
	_mat_far.set_shader_parameter("hole", r)
	_mat_near.set_shader_parameter("hole", r)


func update_around(p: Vector3) -> void:
	_far.position = Vector3(snappedf(p.x, 16.0), -0.02, snappedf(p.z, 16.0))
	var c := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if c == _center:
		return
	_center = c
	var r := G.terrain.radius
	for k: Vector2i in _tiles.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > r:
			if _tiles[k]:
				_tiles[k].queue_free()
			_tiles.erase(k)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var k := Vector2i(c.x + dx, c.y + dz)
			if not _tiles.has(k):
				_ask(k)


func _ask(k: Vector2i) -> void:
	if _wait.has(k):
		return
	_wait[k] = true
	var w := G.world
	G.job(func() -> void:
		var q := w.water_tile(k.x, k.y)
		_done.call_deferred(k, q))


func _done(k: Vector2i, q: PackedFloat32Array) -> void:
	_wait.erase(k)
	if G.world == null:
		return
	if _tiles.get(k):
		_tiles[k].queue_free()
	_tiles[k] = null
	if q.is_empty() or maxi(absi(k.x - _center.x), absi(k.y - _center.y)) > G.terrain.radius:
		return
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var seen := {}
	var depth := {}
	for i in q.size() / 4:
		for a: Vector2 in [Vector2.ZERO, Vector2(2, 0), Vector2(0, 2), Vector2(2, 2)]:
			var kk := Vector2(q[i * 4], q[i * 4 + 1]) + a
			var d: Array = depth.get(kk, [0.0, 0])
			depth[kk] = [d[0] + q[i * 4 + 3], d[1] + 1]
	for i in q.size() / 4:
		var ids := []
		for a: Vector2 in [Vector2.ZERO, Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]:
			var kk := Vector2(q[i * 4], q[i * 4 + 1]) + a
			var lv := q[i * 4 + 2]
			var key := Vector3(kk.x, lv, kk.y)
			if not seen.has(key):
				seen[key] = v.size()
				v.append(Vector3(kk.x - k.x * TILE, lv, kk.y - k.y * TILE))
				var d: Array = depth[kk]
				c.append(Color(clampf(d[0] / d[1] / 12.0, 0.0, 1.0), 1.0 if absf(lv) < 0.01 else 0.12, 0))
			ids.append(seen[key])
		idx.append_array([ids[0], ids[1], ids[2], ids[0], ids[2], ids[3]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat_near
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(k.x * TILE, 0, k.y * TILE)
	mi.extra_cull_margin = 3.0
	add_child(mi)
	_tiles[k] = mi


func flood(p: Vector3, r: float) -> void:
	for t: Vector2i in G.world.flood(p.x, p.z, r):
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if _tiles.has(t + Vector2i(dx, dz)):
					_ask(t + Vector2i(dx, dz))
	var k := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if _tiles.has(k):
		_ask(k)


func _process(dt: float) -> void:
	clock += dt
	RenderingServer.global_shader_parameter_set("sea", Vector4(amp, clock, G.sky.gloom, G.sky.ice))


func wave(x: float, z: float) -> float:
	return (sin(x * 0.18 + clock * 1.1) * 0.5 + sin(z * 0.23 - clock * 0.9 + x * 0.07) * 0.35 + sin((x + z) * 0.41 + clock * 1.7) * 0.15) * amp


## Высота воды в точке с волной или -1000, если сухо.
func level(p: Vector3) -> float:
	var l := G.world.water_level(p.x, p.z)
	if l < -900.0:
		return l
	return l + (wave(p.x, p.z) if absf(l) < 0.01 else 0.0)


## Есть ли вода в этой точке: под землёй ниже моря бывает и сухая пещера.
func covers(p: Vector3) -> bool:
	var l := level(p)
	if p.y > l:
		return false
	return G.world.surface(p.x, p.z, l + 0.5) < p.y + 0.6 or G.world.top(p.x, p.z) < p.y + 0.6


func is_sea(p: Vector3) -> bool:
	return absf(G.world.water_level(p.x, p.z)) < 0.01 and G.world.column(p.x, p.z).river < 0.3
