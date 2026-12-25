class_name Water
extends Node3D
## Моря, реки, каналы и колодцы. Волны считаются одинаково здесь и в шейдере - по ним качаются суда.

const TILE := 16.0

var amp := 0.18
var clock := 0.0
var _tiles: Dictionary = {}
var _wait: Dictionary = {}
var _center := Vector2i(99999, 0)
var _sea: MeshInstance3D


func _ready() -> void:
	G.mat("water:near").set_shader_parameter("near_tile", 1.0)
	G.mat("water:mid").set_shader_parameter("near_tile", 0.5)
	G.mat("water:far").set_shader_parameter("near_tile", 0.5)
	_sea = MeshInstance3D.new()
	_sea.mesh = _sea_mesh()
	_sea.material_override = G.mat("water:sea")
	Shade.cast(_sea, false)
	_sea.custom_aabb = AABB(Vector3(-4096, -100, -4096), Vector3(8192, 120, 8192))
	add_child(_sea)


## Море до горизонта: крупная сетка, из середины вырезаны плитки с настоящей глубиной.
func _sea_mesh() -> ArrayMesh:
	var xs: Array[float] = [-4096.0]
	for i in range(-6, 7):
		xs.append(i * 256.0)
	xs.append(4096.0)
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var n := xs.size()
	for z in xs:
		for x in xs:
			v.append(Vector3(x, 0, z))
			uv.append(Vector2(12, 30))
			c.append(Color.WHITE)
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n + 1, a, a + n + 1, a + n])
	return _mesh(v, c, uv, idx)


static func _mesh(v: PackedVector3Array, c: PackedColorArray, uv: PackedVector2Array, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Вода над дальней плиткой земли: глубина берётся из её же вершин.
func far_tile(land: MeshInstance3D, a: Array, size: float) -> void:
	var p: PackedVector3Array = a[0]
	var n := roundi(size / 4.0) if size < 100.0 else roundi(size / 16.0)
	var row := n + 1
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var low := false
	for i in row * row:
		var q := p[i]
		low = low or q.y < 0.3
		v.append(Vector3(q.x, 0, q.z))
		uv.append(Vector2(-q.y, clampf(-q.y / 0.14, -9.0, 30.0)))
		c.append(Color.WHITE)
	if not low:
		return
	for j in n:
		for i in n:
			var k := j * row + i
			if minf(minf(p[k].y, p[k + 1].y), minf(p[k + row].y, p[k + row + 1].y)) < 0.1:
				idx.append_array([k, k + 1, k + row + 1, k, k + row + 1, k + row])
	if idx.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(v, c, uv, idx)
	mi.material_override = G.mat("water:mid" if size < 100.0 else "water:far")
	Shade.cast(mi, false)
	land.add_child(mi)


func set_hole(which: String, r: Vector4) -> void:
	match which:
		"near":
			G.mat("water:near").set_shader_parameter("hole", r)
			G.mat("water:mid").set_shader_parameter("hole", r)
			# Большие сетки прорезаны по вершинам и только когда догрузилась вся даль: без этого море стояло бы и в трюме.
			G.mat("water:far").set_shader_parameter("cut", r)
			G.mat("water:sea").set_shader_parameter("cut", r)
		"mid":
			G.mat("water:far").set_shader_parameter("hole", r)
		"far":
			G.mat("water:sea").set_shader_parameter("hole", r)


func update_around(p: Vector3) -> void:
	_sea.position = Vector3(snappedf(p.x, 256.0), 0.0, snappedf(p.z, 256.0))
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
		var m: ArrayMesh = null if q.is_empty() else _tile_mesh(k, q)
		_done.call_deferred(k, m))


## Клетки: x, z, уровень, размер, глубина и метры до кромки в четырёх углах.
static func _tile_mesh(k: Vector2i, q: PackedFloat32Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var seen := {}
	for i in range(0, q.size(), 12):
		var ids := [0, 0, 0, 0]
		for e in 4:
			var x := q[i] - k.x * TILE + (e & 1) * q[i + 3]
			var z := q[i + 1] - k.y * TILE + (e >> 1) * q[i + 3]
			var lv := q[i + 2]
			var key := Vector3(x, lv, z)
			if not seen.has(key):
				seen[key] = v.size()
				v.append(key)
				uv.append(Vector2(q[i + 4 + e], q[i + 8 + e]))
				c.append(Color(1, 1.0 if absf(lv) < 0.01 else 0.12, 1))
			ids[e] = seen[key]
		idx.append_array([ids[0], ids[1], ids[3], ids[0], ids[3], ids[2]])
	return _mesh(v, c, uv, idx)


func _done(k: Vector2i, m: ArrayMesh) -> void:
	_wait.erase(k)
	if G.world == null:
		return
	if _tiles.get(k):
		_tiles[k].queue_free()
	_tiles[k] = null
	if m == null or maxi(absi(k.x - _center.x), absi(k.y - _center.y)) > G.terrain.radius:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = G.mat("water:near")
	Shade.cast(mi, false)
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
	if _tiles.get(k) != null:  # сухой плитке ждать нечего
		_ask(k)


func _process(dt: float) -> void:
	clock += dt
	RenderingServer.global_shader_parameter_set("sea", Vector4(amp, clock, G.sky.gloom, G.sky.ice))
	Bilge.sync()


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


## Солёная ли здесь вода. Река до самого устья, озеро, болото и яма с грунтовой водой - пресные.
func is_sea(p: Vector3) -> bool:
	return absf(G.world.water_level(p.x, p.z)) < 0.01 and G.world.column(p.x, p.z).salt
