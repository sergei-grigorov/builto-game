class_name Bilge
extends RefCounted
## Трюм: внутри корпуса моря не видно, а набранная вода лежит своей гладью и поднимается вместе с течью.

const W := 56
const H := 40
const SHIPS := 3

var tex: ImageTexture
var keel := false
var base := Transform3D.IDENTITY  # оси картинки в осях судна
var box := Vector4.ZERO
var level := -1e6  # уровень воды в трюме, в осях судна
var ship: Yard.Ship = null  # остов на киле
var full := false  # трюм сравнялся с морем
var holes: Array[Vector4] = []  # место в осях судна и площадь
var solid := 1.0
var _node: MeshInstance3D
var _mat: ShaderMaterial
var _sign := 0
var _wait := 0.0


func measure(v: Vehicle) -> void:
	keel = false
	if v._room < 0.05:
		tex = null
		return
	for p in v.parts:
		if p.data.get("form", "") == "keel":
			keel = true
			base = p.xf
			var s := _ship(v, p)
			if s.stations.size() < 2:
				keel = false
				break
			ship = s
			var now := hash(s.ribs.map(func(q: Build.Piece) -> Array: return [q.data.x, q.data.top]))
			if now != _sign or tex == null:
				_sign = now
				_bake_keel(s)
			return
	base = Transform3D.IDENTITY
	_bake_plan(v)


## Трюм судна на киле считается по обводам, а не по клеткам: дно и борт в каждом столбике. Пусто - обшито меньше
## двух третей, держать воду нечему.
func columns(v: Vehicle) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	holes.clear()
	for p in v.parts:
		if p.data.get("form", "") != "keel":
			continue
		var s := _ship(v, p)
		for q in v.parts:
			if q.data.get("form", "") == "skin" and int(q.data.get("keel", 0)) == s.rid:
				s.skins.append(q)
		if s.stations.size() < 3:
			return out
		var g := Yard.gaps(s)
		solid = g.pop_back()
		if solid < 0.66:
			return out
		var up := p.xf * Transform3D(Basis.IDENTITY, Vector3(0, Shaped.KEEL.x * 0.5, 0))
		for q: Array in g:
			var at := p.xf * (q[0] as Vector3)
			holes.append(Vector4(at.x, at.y, at.z, q[1]))
		var step := clampf(s.len() / 24.0, 0.3, 0.7)
		var x := float(s.stations[0].x) + step * 0.5
		while x < s.len() * 0.5:
			var k := Yard._segment(s, x)
			var a := s.stations[k]
			var b := s.stations[k + 1]
			var t := (x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05)
			var top := minf(minf(float(a.top[0]), float(a.top[1])), minf(float(b.top[0]), float(b.top[1])))
			var rows := s.rows()
			var prof := PackedVector3Array()
			for j in rows + 1:
				prof.append(Yard._bend(s, k, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j, rows)))
			var z := step * 0.5
			while z < prof[-1].z:
				var y := 0.05
				for j in rows:
					if prof[j + 1].z >= z:
						y = lerpf(prof[j].y, prof[j + 1].y, clampf((z - prof[j].z) / maxf(prof[j + 1].z - prof[j].z, 0.001), 0.0, 1.0)) - Shaped.KEEL.x * 0.5
						break
				for e: float in [-1.0, 1.0]:
					var f := up * Vector3(x, y, z * e)
					out.append_array([f.x, f.z, f.y, f.y + maxf(top - y, 0.0), step * step])
				z += step
			x += step
		return out
	return out


static func _ship(v: Vehicle, k: Build.Piece) -> Yard.Ship:
	var s := Yard.Ship.new()
	s.keel = k
	s.host = v
	s.rid = int(k.data.get("rid", 0))
	for q in v.parts:
		if q.data.get("form", "") == "rib" and int(q.data.get("keel", 0)) == s.rid:
			s.ribs.append(q)
	Yard._stations(s)
	return s


## Полуширина корпуса на каждой длине и высоте.
func _bake_keel(s: Yard.Ship) -> void:
	var tall := 0.0
	for p in s.ribs:
		tall = maxf(tall, maxf(float(p.data.top[0]), float(p.data.top[1])))
	tall += 0.3
	var x0 := float(s.stations[0].x) - 0.02
	var x1 := float(s.stations[-1].x) + float(s.stations[-1].get("rake", 0.0)) * tall
	var im := Image.create_empty(W, H, false, Image.FORMAT_RGBAH)
	# Обводы самих станций считаем один раз на строку.
	for j in H:
		var y := tall * j / (H - 1)
		var b := PackedFloat32Array()
		for st in s.stations:
			b.append(Shaped.breadth(st, y))
		var f := func(st: Dictionary) -> Vector3: return Vector3(0, 0, b[s.stations.find(st)])
		for i in W:
			var x := lerpf(x0, x1, float(i) / (W - 1))
			var k := s.stations.size() - 2
			for q in s.stations.size() - 1:
				if x < float(s.stations[q + 1].x) + float(s.stations[q + 1].get("rake", 0.0)) * y:
					k = q
					break
			var a := s.stations[k]
			var e := s.stations[k + 1]
			var xa := float(a.x) + float(a.get("rake", 0.0)) * y
			var xb := float(e.x) + float(e.get("rake", 0.0)) * y
			var t := (x - xa) / maxf(xb - xa, 0.05)
			var half := 0.0
			if t >= 0.0 and t <= 1.0:
				half = Yard._bend(s, k, t, f).z
			var top := lerpf(minf(minf(float(a.top[0]), float(a.top[1])), tall), minf(minf(float(e.top[0]), float(e.top[1])), tall), clampf(t, 0.0, 1.0))
			im.set_pixel(i, j, Color(half, top + 0.15, 1.0))
	tex = ImageTexture.create_from_image(im)
	box = Vector4(x0, 0.0, 1.0 / (x1 - x0), 1.0 / tall)
	# Высоту меряем от верха киля.
	base = base * Transform3D(Basis.IDENTITY, Vector3(0, Shaped.KEEL.x * 0.5, 0))


## Простой корпус из досок: дно и борт по столбикам обмера.
func _bake_plan(v: Vehicle) -> void:
	var c := v._cols
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for i in c.size() / 5:
		var p := Vector2(c[i * 5], c[i * 5 + 1])
		lo = lo.min(p)
		hi = hi.max(p)
	var n := Vector2i(((hi - lo) / Vehicle.CELL).round()) + Vector2i(3, 3)
	n = n.clamp(Vector2i(3, 3), Vector2i(200, 200))
	var im := Image.create_empty(n.x, n.y, false, Image.FORMAT_RGBAH)
	for i in c.size() / 5:
		var p := Vector2i(((Vector2(c[i * 5], c[i * 5 + 1]) - lo) / Vehicle.CELL).round()) + Vector2i.ONE
		if c[i * 5 + 3] - c[i * 5 + 2] > 0.1:
			im.set_pixelv(p.clamp(Vector2i.ZERO, n - Vector2i.ONE), Color(c[i * 5 + 2], c[i * 5 + 3], 1.0))
	tex = ImageTexture.create_from_image(im)
	var a := lo - Vector2.ONE * Vehicle.CELL * 1.5
	box = Vector4(a.x, a.y, 1.0 / (n.x * Vehicle.CELL), 1.0 / (n.y * Vehicle.CELL))


## Уровень, на котором столько воды помещается.
func _level(v: Vehicle) -> float:
	var c := v._cols
	var lo := 1e9
	var hi := -1e9
	for i in c.size() / 5:
		lo = minf(lo, c[i * 5 + 2])
		hi = maxf(hi, c[i * 5 + 3])
	for k in 14:
		var mid := (lo + hi) * 0.5
		var s := 0.0
		for i in c.size() / 5:
			s += clampf(mid - c[i * 5 + 2], 0.0, c[i * 5 + 3] - c[i * 5 + 2]) * c[i * 5 + 4]
		if s < v.water:
			lo = mid
		else:
			hi = mid
	return lo


func inverse(v: Vehicle) -> Transform3D:
	return (v.global_transform * base).affine_inverse()


func show(v: Vehicle, dt: float) -> void:
	if tex == null or v._room < 0.05 or v.water < 0.03:
		full = false
		if _node:
			_node.visible = false
		return
	_wait -= dt
	if _wait < 0.0:
		_wait = 0.2
		var want := _level(v)
		level = want if level < -1e5 else level
		level = lerpf(level, want, 0.5)
	var y := (v.global_transform * Vector3(0, level, 0)).y
	var sea := G.water.level(v.global_position)
	full = sea > -900.0 and y > sea - 0.03
	if _node == null:
		_node = MeshInstance3D.new()
		var m := PlaneMesh.new()
		_node.mesh = m
		_mat = G.mat("bilge").duplicate()
		_node.material_override = _mat
		_node.top_level = true
		Shade.cast(_node, false)
		v.add_child(_node)
	_node.visible = not full
	if full:
		return
	(_node.mesh as PlaneMesh).size = Vector2.ONE * (v._len + v._wide + 3.0)
	_node.global_position = Vector3(v.global_position.x, y, v.global_position.z)
	_mat.set_shader_parameter("hull_inv", [Projection(inverse(v)), Projection(), Projection()])
	_mat.set_shader_parameter("hull_box", [box, box, box])
	_mat.set_shader_parameter("hull_kind", Vector4(1.0 if keel else 0.0, 0, 0, 0))
	_mat.set_shader_parameter("hull0", tex)


## Три ближайших корпуса вырезаны из моря.
static func sync() -> void:
	if G.player == null or G.game == null:
		return
	var near: Array[Vehicle] = []
	var eye := G.player.camera.global_position
	for q: Node in G.game.vehicles.get_children():
		var v := q as Vehicle
		if v and v.bilge.tex and not v.sunk and not v.bilge.full and v.global_position.distance_squared_to(eye) < 6400.0:
			near.append(v)
	near.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	var m := G.mat("water:near")
	var n := mini(near.size(), SHIPS)
	m.set_shader_parameter("hulls", n)
	if n == 0:
		return
	var inv: Array[Projection] = []
	var boxes: Array[Vector4] = []
	var kind := Vector4.ZERO
	for i in SHIPS:
		var b := near[mini(i, n - 1)].bilge
		inv.append(Projection(b.inverse(near[mini(i, n - 1)])))
		boxes.append(b.box)
		kind[i] = 1.0 if b.keel else 0.0
		m.set_shader_parameter("hull%d" % i, b.tex)
	m.set_shader_parameter("hull_inv", inv)
	m.set_shader_parameter("hull_box", boxes)
	m.set_shader_parameter("hull_kind", kind)
