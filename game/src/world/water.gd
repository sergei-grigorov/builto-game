class_name Water
extends Node3D
## Моря, реки, каналы и колодцы. Волны считаются одинаково здесь и в шейдере - по ним качаются суда.

const TILE := 16.0
## Все материалы воды: у ног, рядом с судном, поодаль, вдали. Плотные рисуются раньше дна, остальные - сквозь них видно - после него.
const PAINTS: Array[String] = ["water", "water_wake", "water_hull", "water_mid", "water_mid_wake", "water_mid_hull", "water_mid_thick", "water_far", "water_far:early", "water_far_thick", "water_far_thick:sea"]
const THICK := 0.8  # с такой глубины вода поодаль уже глухая

var amp := 0.18
var clock := 0.0
var _tiles: Dictionary = {}
var _wait: Dictionary = {}
var _center := Vector2i(99999, 0)
var _sea: MeshInstance3D
var _sheets: Dictionary = {}  # вода над дальней землёй: размер и клетка -> [узел, вид каждой поверхности]
var _spared: Dictionary = {}  # клетки, где стоят суда: 3 - корпус вырезан из моря в шейдере, 2 - пена у борта или след, 1 - только прикрыт крышкой
var _whole := false  # средняя даль догрузилась: ближнюю воду из дальней вырезать уже не надо


func _ready() -> void:
	_sea = MeshInstance3D.new()
	_sea.mesh = _sea_mesh()
	_sea.material_override = G.mat("water_far:early")
	Shade.cast(_sea, false)
	_sea.custom_aabb = AABB(Vector3(-4096, -100, -4096), Vector3(8192, 120, 8192))
	add_child(_sea)


## Море до горизонта: крупная сетка, из середины вырезаны клетки с настоящей глубиной.
func _sea_mesh() -> ArrayMesh:
	var xs: Array[float] = [-4096.0]
	for i in range(-6, 7):
		xs.append(i * 256.0)
	xs.append(4096.0)
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var mid := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in xs.size() - 1:
		for i in xs.size() - 1:
			var k := v.size()
			for e in 4:
				v.append(Vector3(xs[i + (e & 1)], 0, xs[j + (e >> 1)]))
				uv.append(Vector2(12, 30))
				mid.append(Vector2(xs[i] + xs[i + 1], xs[j] + xs[j + 1]) * 0.5)
			idx.append_array([k, k + 1, k + 3, k, k + 3, k + 2])
	var m := ArrayMesh.new()
	_add(m, v, uv, mid, idx)
	return m


## Поверхность ровной воды: uv - глубина и метры до кромки, mid - середина клетки.
static func _add(m: ArrayMesh, v: PackedVector3Array, uv: PackedVector2Array, mid: PackedVector2Array, idx: PackedInt32Array) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = mid
	arr[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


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


## Вода над дальней плиткой земли: глубина берётся из её же вершин. Мель и глубина - разными поверхностями: сквозь глубокую воду
## дна не видно, она рисуется плотной раньше него, и видеочип под ней ничего не красит.
## Отдаёт [сетка, плотная ли каждая её поверхность] или пусто; зовут из рабочего потока.
static func far_mesh(a: Array, size: float) -> Array:
	var p: PackedVector3Array = a[0]
	const N := 16  # клеток сетки на плитку
	const PART := 4  # и на клетку выреза: ею шагает край более подробной воды
	const ROW := N + 1
	var low := false
	for i in ROW * ROW:
		if p[i].y < 0.1:
			low = true
			break
	if not low:
		return []
	var m := ArrayMesh.new()
	var kinds: Array[bool] = []
	for thick: bool in [true, false]:
		var v := PackedVector3Array()
		var uv := PackedVector2Array()
		var mid := PackedVector2Array()
		var idx := PackedInt32Array()
		for bz in N / PART:
			for bx in N / PART:
				var from := v.size()
				var any := false
				for j in PART:
					for i in PART:
						var k := (bz * PART + j) * ROW + bx * PART + i
						var hi := maxf(maxf(p[k].y, p[k + 1].y), maxf(p[k + ROW].y, p[k + ROW + 1].y))
						if (hi < -THICK) != thick or minf(minf(p[k].y, p[k + 1].y), minf(p[k + ROW].y, p[k + ROW + 1].y)) >= 0.1:
							continue
						any = true
						var q := from + j * (PART + 1) + i
						idx.append_array([q, q + 1, q + PART + 2, q, q + PART + 2, q + PART + 1])
				if not any:
					continue
				var c := (Vector2(bx, bz) + Vector2(0.5, 0.5)) * (size * PART / N)
				for j in PART + 1:
					for i in PART + 1:
						var q := p[(bz * PART + j) * ROW + bx * PART + i]
						v.append(Vector3(q.x, 0, q.z))
						uv.append(Vector2(-q.y, clampf(-q.y / 0.14, -9.0, 30.0)))
						mid.append(c)
		if not idx.is_empty():
			_add(m, v, uv, mid, idx)
			kinds.append(thick)
	return [m, kinds] if not kinds.is_empty() else []


## Повесить готовый лист на плитку земли.
func far_tile(land: MeshInstance3D, made: Array, size: float) -> void:
	if made.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = made[0]
	mi.extra_cull_margin = 3.0  # в шторм лист горбится валами
	Shade.cast(mi, false)
	land.add_child(mi)
	var key := Vector3i(int(size), roundi(land.position.x / size), roundi(land.position.z / size))
	if _sheets.size() > 200:
		for k: Vector3i in _sheets.keys():
			if not is_instance_valid(_sheets[k][0]):
				_sheets.erase(k)
	_sheets[key] = [mi, made[1]]
	_dress(key)


## Чем красить лист воды. Рядом с судном глубокая вода остаётся прозрачной: её вырезают корпус и крышка, а плотная легла бы раньше них.
func _dress(k: Vector3i) -> void:
	var ship: int = _spared.get(k, 0)
	if k.x == int(TILE):
		var t: MeshInstance3D = _tiles.get(Vector2i(k.y, k.z))
		if t != null:
			t.material_override = G.mat(["water", "water", "water_wake", "water_hull"][ship])
		return
	if not _sheets.has(k):
		return
	if not is_instance_valid(_sheets[k][0]):
		_sheets.erase(k)
		return
	var mi: MeshInstance3D = _sheets[k][0]
	for i in mi.mesh.get_surface_count():
		var thick: bool = _sheets[k][1][i] and ship == 0
		var n: String = ["water_mid", "water_mid", "water_mid_wake", "water_mid_hull"][ship]
		if k.x > 100:
			n = "water_far"
			thick = thick and _whole
		mi.set_surface_override_material(i, G.mat(n + "_thick" if thick else n))


## Где стоят суда, чьё нутро ниже моря: cut - вырезанные из воды в шейдере, lids - прикрытые крышкой, foam - где пена судов
## на плаву. Прямоугольники на плане.
func spare(cut: Array[Rect2], lids: Array[Rect2], foam: Array[Rect2]) -> void:
	var got := {}
	for sort in 3:
		for r: Rect2 in [lids, foam, cut][sort]:
			for s: int in [int(TILE), 64, 256]:
				for x in range(floori(r.position.x / s), floori(r.end.x / s) + 1):
					for z in range(floori(r.position.y / s), floori(r.end.y / s) + 1):
						got[Vector3i(s, x, z)] = sort + 1
	if got == _spared:
		return
	var was := _spared
	_spared = got
	for k: Vector3i in was:
		if got.get(k, 0) != was[k]:
			_dress(k)
	for k: Vector3i in got:
		if not was.has(k):
			_dress(k)


func set_hole(which: String, r: Vector4) -> void:
	match which:
		"near":
			for m: String in ["water", "water_wake", "water_hull", "water_mid", "water_mid_wake", "water_mid_hull", "water_mid_thick"]:
				G.mat(m).set_shader_parameter("hole", r)
			# Большие сетки прорезаны по клеткам и только когда догрузилась вся даль: без этого море стояло бы и в трюме.
			G.mat("water_far").set_shader_parameter("cut", r)
			G.mat("water_far:early").set_shader_parameter("cut", r)
		"mid":
			G.mat("water_far").set_shader_parameter("hole", r)
			G.mat("water_far_thick").set_shader_parameter("hole", r)
			for m: String in ["water_mid", "water_mid_wake", "water_mid_hull", "water_mid_thick"]:
				G.mat(m).set_shader_parameter("brim", r)
			if not _whole:
				_whole = true
				for k: Vector3i in _sheets.keys():
					_dress(k)
		"far":
			G.mat("water_far_thick:sea").set_shader_parameter("hole", r)
			_sea.material_override = G.mat("water_far_thick:sea")


## Краски воды в этот час. Для всех точек кадра они одни: считаем здесь, пять раз в секунду, а не в каждой точке.
## sun - свет солнца, fill - полутон, dir - откуда солнце и его сила, low - небо у горизонта, fog - туман и где он начинается, lamp - свет на пене.
func tint(sun: Vector3, fill: Vector3, dir: Vector4, low: Color, fog: Vector4, span: Vector2, lamp: Vector3) -> void:
	var g: float = G.sky.gloom
	var dusk := 1.0 - smoothstep(0.28, 0.75, dir.y)
	var gold := (1.0 - smoothstep(0.18, 0.42, dir.y)) * (1.0 - g) * 0.8
	var a := Vector3(0.440, 0.755, 0.765).lerp(Vector3(0.14, 0.32, 0.52), g)
	var b := Vector3(0.275, 0.590, 0.690).lerp(Vector3(0.08, 0.21, 0.43), g)
	var c := Vector3(0.185, 0.420, 0.610).lerp(Vector3(0.04, 0.12, 0.34), g)
	# Шторм: море не синее, а тёмное, серо-зелёное, и солнца в нём нет.
	var rough: float = G.sky.gale * (1.0 - G.sky.night)
	a = a.lerp(Vector3(0.300, 0.440, 0.450), rough * 0.85)
	b = b.lerp(Vector3(0.170, 0.310, 0.345), rough * 0.85)
	c = c.lerp(Vector3(0.105, 0.215, 0.265), rough * 0.85)
	var warm := ((sun + fill) / Vector3(1.03, 1.0, 0.96)).lerp(Vector3.ONE, g)
	var up := Vector3(low.r, low.g, low.b) * Vector3(0.66, 0.94, 1.12).lerp(Vector3(0.96, 0.92, 0.98), dusk)
	var brink := _lin(Vector3(0.660, 0.840, 0.700).lerp(Vector3(0.22, 0.34, 0.44), g))
	var froth := _lin(Vector3(0.985, 0.985, 0.960)) * lamp.max(Vector3.ONE * 0.12)
	var set_ := {
		"shoal": Vector4(a.x, a.y, a.z, 1.0 - g * 0.70),
		"middle": Vector4(b.x, b.y, b.z, G.sky.ice),
		"deep": Vector4(c.x, c.y, c.z, gold),
		"warm": Vector4(warm.x, warm.y, warm.z, dusk * dir.w if dir.y < 0.74 else 0.0),
		"above": Vector4(up.x, up.y, up.z, 0.44 + 0.26 * dusk),
		"side": Vector4(dir.x, 0.0, dir.z, 0.86 * Vector2(dir.x, dir.z).length()),
		"haze": fog,
		"span": Vector4(span.x, span.y, 0.0, 0.0),
		"brink": Vector4(brink.x, brink.y, brink.z, 0.0),
		"froth": Vector4(froth.x, froth.y, froth.z, 0.0),
	}
	for k: String in set_:
		if _tint.get(k) != set_[k]:
			_tint[k] = set_[k]
			for m: String in PAINTS:
				G.mat(m).set_shader_parameter(k, set_[k])


var _tint: Dictionary = {}


## Из привычных чисел цвета в линейные, тем же многочленом, что и lin в toon.gdshaderinc.
static func _lin(c: Vector3) -> Vector3:
	return c * (c * (c * 0.305306011 + Vector3.ONE * 0.682171111) + Vector3.ONE * 0.012522878)


func update_around(p: Vector3) -> void:
	var mid := Vector3(snappedf(p.x, 256.0), 0.0, snappedf(p.z, 256.0))
	if mid != _sea.position:
		_sea.position = mid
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
		G.post.call_deferred(_done.bind(k, m)), false, Vector3((k.x + 0.5) * TILE, 0, (k.y + 0.5) * TILE))


## Клетки: x, z, уровень, размер, глубина и метры до кромки в четырёх углах.
static func _tile_mesh(k: Vector2i, q: PackedFloat32Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	idx.resize(q.size() / 2)
	# Угол у соседних клеток общий: место в сетке -> номер вершины. На ступени реки уровень другой, там вершина своя.
	var size := q[3]
	var row := roundi(TILE / size) + 1
	var seen := PackedInt32Array()
	seen.resize(row * row)
	seen.fill(-1)
	var ids := PackedInt32Array([0, 0, 0, 0])
	var n := 0
	for i in range(0, q.size(), 12):
		var x := q[i] - k.x * TILE
		var z := q[i + 1] - k.y * TILE
		var lv := q[i + 2]
		var cell := roundi(z / size) * row + roundi(x / size)
		for e in 4:
			var at := cell + (e & 1) + (e >> 1) * row
			var id := seen[at]
			if id < 0 or v[id].y != lv:
				id = v.size()
				seen[at] = id
				v.append(Vector3(x + (e & 1) * size, lv, z + (e >> 1) * size))
				uv.append(Vector2(q[i + 4 + e], q[i + 8 + e]))
				c.append(Color(1, 1.0 if absf(lv) < 0.01 else 0.12, 1))
			ids[e] = id
		idx[n] = ids[0]
		idx[n + 1] = ids[1]
		idx[n + 2] = ids[3]
		idx[n + 3] = ids[0]
		idx[n + 4] = ids[3]
		idx[n + 5] = ids[2]
		n += 6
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
	Shade.cast(mi, false)
	mi.position = Vector3(k.x * TILE, 0, k.y * TILE)
	mi.extra_cull_margin = 3.0
	add_child(mi)
	_tiles[k] = mi
	_dress(Vector3i(int(TILE), k.x, k.y))


func flood(p: Vector3, r: float) -> void:
	wash(G.world.flood(p.x, p.z, r), p)


## Перерисовать плитки, куда дошла вода, и ту, где копали.
func wash(tiles: Array, p: Vector3) -> void:
	for t: Vector2i in tiles:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if _tiles.has(t + Vector2i(dx, dz)):
					_ask(t + Vector2i(dx, dz))
	var k := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if _tiles.get(k) != null:  # сухой плитке ждать нечего
		_ask(k)


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"вода", since)


var _stormy := false  # у дальней воды сейчас краска с валами


func _each_frame(dt: float) -> void:
	clock += dt
	RenderingServer.global_shader_parameter_set("sea", Vector4(amp, clock, G.sky.gloom, G.sky.ice))
	if _stormy != (amp > 0.40):
		# Валы вдали видны только в шторм, и только тогда за них платят. На этой высоте волн обе краски дают одно и то же.
		_stormy = amp > 0.40
		for m: String in ["water_far", "water_far:early", "water_far_thick", "water_far_thick:sea"]:
			G.mat(m).shader = load("res://shaders/%s%s.gdshader" % [m.get_slice(":", 0), "_gale" if _stormy else ""])
	Froth.sync(dt)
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
