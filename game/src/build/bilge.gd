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
var ship: Yard.Ship = null  # остов на киле
var full := false  # трюм сравнялся с морем
var holes: Array[Vector4] = []  # место в осях судна и площадь
var solid := 1.0
## Отсеки между переборками: {a, b - границы по x киля, cols - номера столбиков, area, room, water, level}.
var rooms: Array[Dictionary] = []
var walls: Array[Dictionary] = []  # переборки: {x, top - докуда глухая, doors: [{y, w, h, open}]}
var _nodes: Array[MeshInstance3D] = []
var _sign := 0
var _wait := 0.0


func measure(v: Vehicle) -> void:
	keel = false
	if v._room < 0.05:
		tex = null
		rooms.clear()
		return
	_divide(v)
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
			if int(q.data.get("keel", 0)) != s.rid:
				continue
			match q.data.get("form", ""):
				"skin", "port":
					s.skins.append(q)
				"inner":
					s.inner.append(q)
				"bag":
					s.other.append(q)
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
	var x0 := float(s.stations[0].x) - 0.02 + minf(0.0, Shaped.fore(s.stations[0], tall))
	var x1 := float(s.stations[-1].x) + Shaped.fore(s.stations[-1], tall)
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
				if x < float(s.stations[q + 1].x) + Shaped.fore(s.stations[q + 1], y):
					k = q
					break
			var a := s.stations[k]
			var e := s.stations[k + 1]
			var xa := float(a.x) + Shaped.fore(a, y)
			var xb := float(e.x) + Shaped.fore(e, y)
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


## Разделить трюм по переборкам. Вода остаётся там, где была.
func _divide(v: Vehicle) -> void:
	var old := rooms
	rooms = []
	walls = []
	var cuts := {}
	for p in v.parts:
		if p.data.get("form", "") == "bulk":
			var k := snappedf(float(p.data.x), 0.05)
			if not cuts.has(k):
				cuts[k] = []
			cuts[k].append(p)
	var xs := cuts.keys()
	xs.sort()
	var edge: Array[float] = [-1e6]
	for x: float in xs:
		# Глухая ли от самого киля: щель внизу делает переборку бесполезной.
		var list: Array = cuts[x]
		list.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.data.y0 < b.data.y0)
		var top := 0.0
		var doors := []
		for p: Build.Piece in list:
			if float(p.data.y0) > top + 0.25:
				break
			top = maxf(top, float(p.data.y1))
			if p.data.get("door", false):
				doors.append({"y": float(p.data.y0), "piece": p})
			if float(p.data.get("rot", 0.0)) > 0.0:
				doors.append({"y": float(p.data.y0) + 0.3, "leak": float(p.data.rot)})
		if top > 0.4:
			walls.append({"x": x, "top": top, "doors": doors})
			edge.append(x)
	edge.append(1e6)
	var inv := _keel_xf(v).affine_inverse()
	for i in edge.size() - 1:
		rooms.append({"a": edge[i], "b": edge[i + 1], "cols": PackedInt32Array(), "area": 0.0, "room": 0.0, "water": 0.0, "level": -1e6})
	var c := v._cols
	for i in c.size() / 5:
		var x := (inv * Vector3(c[i * 5], c[i * 5 + 2], c[i * 5 + 1])).x if keel_piece else 0.0
		var r := room_at(x)
		r.cols.append(i)
		r.area += c[i * 5 + 4]
		r.room += maxf(0.0, c[i * 5 + 3] - c[i * 5 + 2]) * c[i * 5 + 4]
	if old.is_empty():
		for r in rooms:
			r.water = v.water * float(r.room) / maxf(v._room, 0.01)
	else:
		for o in old:
			# Середина прежнего отсека подскажет, куда теперь отнести его воду.
			var a := maxf(o.a, -30.0)
			var b := minf(o.b, 30.0)
			var parts := rooms.filter(func(r: Dictionary) -> bool: return minf(r.b, b) - maxf(r.a, a) > 0.05)
			var sum := 0.0
			for r: Dictionary in parts:
				sum += minf(r.b, b) - maxf(r.a, a)
			for r: Dictionary in parts:
				r.water += float(o.water) * (minf(r.b, b) - maxf(r.a, a)) / maxf(sum, 0.01)
	total(v)


var keel_piece: Build.Piece = null


func _keel_xf(v: Vehicle) -> Transform3D:
	keel_piece = null
	for p in v.parts:
		if p.data.get("form", "") == "keel":
			keel_piece = p
			return p.xf * Transform3D(Basis.IDENTITY, Vector3(0, Shaped.KEEL.x * 0.5, 0))
	return Transform3D.IDENTITY


func room_at(x: float) -> Dictionary:
	for r in rooms:
		if x >= float(r.a) and x < float(r.b):
			return r
	return rooms[-1] if not rooms.is_empty() else {}


func total(v: Vehicle) -> void:
	var s := 0.0
	for r in rooms:
		r.water = clampf(r.water, 0.0, r.room)
		s += r.water
	v.water = s


## Отсек, в котором стоит эта точка мира.
func room_of(v: Vehicle, p: Vector3) -> Dictionary:
	if rooms.is_empty():
		return {}
	var q := (v.global_transform * _keel_xf(v)).affine_inverse() * p
	return room_at(q.x) if keel_piece else rooms[0]


## Уровень воды в отсеке: гладь всегда горизонтальна, поэтому при крене вода уходит к низкому борту.
func _fill(v: Vehicle, r: Dictionary) -> void:
	if float(r.water) < 0.005 or (r.cols as PackedInt32Array).is_empty():
		r.level = -1e6
		return
	var t := v.global_transform
	var c := v._cols
	var lo := 1e9
	var hi := -1e9
	var f := PackedFloat32Array()
	var cols: PackedInt32Array = r.cols
	var step := maxi(1, cols.size() / 60) | 1
	for q in range(0, cols.size(), step):
		var i := cols[q]
		var y := (t * Vector3(c[i * 5], c[i * 5 + 2], c[i * 5 + 1])).y
		var h := c[i * 5 + 3] - c[i * 5 + 2]
		f.append_array([y, h, c[i * 5 + 4] * step])
		lo = minf(lo, y)
		hi = maxf(hi, y + h)
	for k in 12:
		var mid := (lo + hi) * 0.5
		var s := 0.0
		for q in f.size() / 3:
			s += clampf(mid - f[q * 3], 0.0, f[q * 3 + 1]) * f[q * 3 + 2]
		if s < float(r.water):
			lo = mid
		else:
			hi = mid
	r.level = lo


## Течь, перелив через двери и щели, уровни. inflow - сколько пришло в каждый отсек, м3/с.
func flow(v: Vehicle, dt: float) -> void:
	if rooms.is_empty():
		return
	var t := v.global_transform * _keel_xf(v)
	for q in holes:
		var p := v.global_transform * Vector3(q.x, q.y, q.z)
		var l := G.water.level(p)
		if l < -900.0:
			continue
		var r := room_at((t.affine_inverse() * p).x)
		var inner: float = r.level
		if l > p.y and float(r.water) < float(r.room):
			r.water += q.w * 0.12 * sqrt(19.6 * maxf(0.0, l - maxf(p.y, inner))) * dt
			leaking = 1.0
		elif inner > p.y and inner > l:
			r.water -= q.w * 0.12 * sqrt(19.6 * (inner - maxf(p.y, l))) * dt  # пробоина над водой: вода сама уходит за борт
	for i in walls.size():
		if i + 1 >= rooms.size():
			break
		var w := walls[i]
		var a := rooms[i]
		var b := rooms[i + 1]
		var base := (t * Vector3(w.x, 0, 0)).y
		var hi: Dictionary = a if float(a.level) > float(b.level) else b
		var low: Dictionary = b if hi == a else a
		if float(hi.level) < -1e5:
			continue
		var move := 0.0
		var gap := func(y: float, wide: float, tall: float, k: float) -> float:
			var sill := base + y
			var head := float(hi.level) - maxf(sill, float(low.level))
			return minf(float(hi.level) - sill, tall) * wide * k * sqrt(19.6 * head) if head > 0.0 else 0.0
		for d: Dictionary in w.doors:
			if d.has("leak"):
				move += gap.call(d.y, 0.25 * float(d.leak), 0.3, 0.4)
			else:
				# Закрытая дверь только сочится, открытая пускает поток.
				move += gap.call(float(d.y) + 0.12, 0.84, 1.8, 0.42 if d.piece.data.get("open", false) else 0.004)
		move += gap.call(float(w.top), 2.0, 2.0, 0.4)
		move = minf(move * dt, float(hi.water) * 0.25)
		# Не перегоняем через уровень: иначе вода будет скакать туда-сюда.
		move = minf(move, maxf(0.0, float(hi.level) - float(low.level)) * minf(float(a.area), float(b.area)) * 0.4 if float(low.level) > -1e5 else move)
		hi.water -= move
		low.water += move
		if move > dt * 0.4:
			rush = maxf(rush, move / dt)
	total(v)


var leaking := 0.0
var rush := 0.0
var _tick := 0.0


func inverse(v: Vehicle) -> Transform3D:
	return (v.global_transform * base).affine_inverse()


func show(v: Vehicle, dt: float) -> void:
	leaking = maxf(0.0, leaking - dt)
	_wait -= dt
	if tex == null or v._room < 0.05 or v.water < 0.02:
		full = false
		for n in _nodes:
			n.visible = false
		return
	if _wait < 0.0:
		_wait = 0.1
		for r in rooms:
			_fill(v, r)
	if rush > 0.3 and _tick < Time.get_ticks_msec():
		_tick = Time.get_ticks_msec() + 900
		G.snd.any("splash", 3, v.global_position, clampf(-6.0 + rush * 2.0, -6.0, 6.0))
	rush = maxf(0.0, rush - dt * 2.0)
	var sea := G.water.level(v.global_position)
	full = sea > -900.0 and rooms.all(func(r: Dictionary) -> bool: return float(r.level) > sea - 0.03 or float(r.room) < 0.05)
	while _nodes.size() < rooms.size():
		var n := MeshInstance3D.new()
		n.mesh = PlaneMesh.new()
		n.material_override = G.mat("bilge").duplicate()
		n.top_level = true
		Shade.cast(n, false)
		v.add_child(n)
		_nodes.append(n)
	var inv := Projection(inverse(v))
	for i in _nodes.size():
		var n := _nodes[i]
		n.visible = not full and i < rooms.size() and float(rooms[i].level) > -1e5
		if not n.visible:
			continue
		var r := rooms[i]
		(n.mesh as PlaneMesh).size = Vector2.ONE * (v._len + v._wide + 3.0)
		n.global_position = Vector3(v.global_position.x, float(r.level), v.global_position.z)
		var m := n.material_override as ShaderMaterial
		m.set_shader_parameter("hull_inv", [inv, Projection(), Projection()])
		m.set_shader_parameter("hull_box", [box, box, box])
		m.set_shader_parameter("hull_kind", Vector4(1.0 if keel else 0.0, 0, 0, 0))
		m.set_shader_parameter("hull0", tex)
		m.set_shader_parameter("part", Vector2(maxf(r.a, -1e4), minf(r.b, 1e4)) if keel else Vector2(-1e4, 1e4))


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
