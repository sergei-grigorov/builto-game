class_name Bilge
extends RefCounted
## Трюм: внутри корпуса моря не видно, а набранная вода лежит своей гладью и поднимается вместе с течью.
## Море убирают двумя способами. Снаружи и сверху хватает невидимой крышки по кромке борта: она рисуется раньше воды и заслоняет её,
## стоит один вызов на судно, и судов таких сколько угодно. Когда глаза внутри корпуса или борт с дырами, вода обрезается в шейдере по
## картинке обводов - таких мест три.

const W := 96  # эти же числа стоят в shaders/dry.gdshaderinc
const H := 40
const TAIL := 0.16
const SHIPS := 3

var tex: ImageTexture  # обводы картинкой; пока она никому не нужна, её нет: см. picture
var held := false  # корпус держит воздух: есть что вырезать из моря
var slot := false  # обрезан в шейдере, крышка не нужна
var _lid: MeshInstance3D = null
var _cap: ArrayMesh = null  # сетка крышки: меряется и в рабочем потоке, а узел заводит кадр
var _wet := false
var _gap := -1.0  # насколько вода внутри выше моря, сглажено
var _brim := 0.0  # самое высокое место кромки в осях судна
var _raw := Callable()  # чем испечь картинку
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
var _aged := 0.0  # сколько физика живёт с прошлого замера уровней


func measure(v: Vehicle) -> void:
	keel = false
	held = v._room >= 0.05
	if not held:
		tex = null
		_raw = Callable()
		rooms.clear()
		_cap = null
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
			if now != _sign or _cap == null:
				_sign = now
				_frame_keel(s)
				_cover(hash([now, p.xf]), _rim_keel.bind(s))
			else:
				base = base * Transform3D(Basis.IDENTITY, Vector3(0, Shaped.KEEL.x * 0.5, 0))
			return
	base = Transform3D.IDENTITY
	ship = null
	_frame_plan(v)
	_cover(0, _rim_plan.bind(v))


## Картинка обводов: пекут, когда понадобилась.
func picture() -> ImageTexture:
	if _raw.is_valid():
		_raw.call()
		_raw = Callable()
	return tex


static var _caps := {}  # крышки одинаковых лодок общие: метка -> [сетка, высота]
static var _lock := Mutex.new()


## Крышка: сетка по кромке борта в осях судна. key 0 - не запоминать.
func _cover(key: int, rim: Callable) -> void:
	_lock.lock()
	var had: Array = _caps.get(key, [])
	_lock.unlock()
	if had.is_empty():
		var pts: PackedVector3Array = rim.call()
		var top := -INF
		for p in pts:
			top = maxf(top, p.y)
		var m: ArrayMesh = null
		if not pts.is_empty():
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = pts
			m = ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		had = [m, top]
		if key != 0:
			_lock.lock()
			if _caps.size() > 40:
				_caps.clear()
			_caps[key] = had
			_lock.unlock()
	_cap = had[0]
	_brim = had[1]


## Кромка судна на киле: по планширю от транца до штевня, полосой поперёк.
func _rim_keel(s: Yard.Ship) -> PackedVector3Array:
	var row := PackedVector3Array()
	var up := s.keel.xf
	for i in s.stations.size() - 1:
		var last := i == s.stations.size() - 2
		var n := 6 if last else 3
		for c in n + int(last):
			var t := Yard._along_bow(s, i, float(c) / n)
			for k in 2:
				var y := Yard._brim(s, i, k, t)
				var p := Yard._bend(s, i, t, func(st: Dictionary) -> Vector3: return Vector3(float(st.x) + Shaped.fore(st, y), y + Shaped.KEEL.x * 0.5, Shaped.breadth(st, y)))
				row.append(up * Vector3(p.x, p.y - 0.02, maxf(p.z - 0.01, 0.0) * (k * 2 - 1)))
	var out := PackedVector3Array()
	for i in row.size() / 2 - 1:
		var j := i * 2
		out.append_array([row[j], row[j + 1], row[j + 3], row[j], row[j + 3], row[j + 2]])
	return out


## Кромка дощатого корпуса: по клетке на столбик обмера.
func _rim_plan(v: Vehicle) -> PackedVector3Array:
	var out := PackedVector3Array()
	var c := v._cols
	var h := Vehicle.CELL * 0.5 + 0.03
	for i in c.size() / 5:
		if c[i * 5 + 3] - c[i * 5 + 2] < 0.1:
			continue
		var o := Vector3(c[i * 5], c[i * 5 + 3] - 0.03, c[i * 5 + 1])
		var a := o + Vector3(-h, 0, -h)
		var b := o + Vector3(h, 0, -h)
		var e := o + Vector3(h, 0, h)
		out.append_array([a, b, e, a, e, o + Vector3(-h, 0, h)])
	return out


## Трюм судна на киле считается по обводам, а не по клеткам: дно и борт в каждом столбике. Пусто - обшито меньше
## двух третей, держать воду нечему.
func columns(v: Vehicle) -> PackedFloat32Array:
	var key := _shell(v)
	if key == _hull_key:
		holes.assign(_hull_holes)
		return _hull_cols
	_hull_cols = _columns(v)
	_hull_holes = holes.duplicate()
	_hull_key = key
	return _hull_cols


var _hull_key := 0
var _hull_cols := PackedFloat32Array()
var _hull_holes: Array[Vector4] = []


## Отпечаток корпуса: киль, шпангоуты, обшивка, мешки. Повесили гамак или поставили стол - обводы прежние, обмер не нужен.
static func _shell(v: Vehicle) -> int:
	var h := 17
	for p in v.parts:
		if str(p.data.get("form", "")) in ["keel", "rib", "skin", "port", "inner", "bag"]:
			h = hash([h, p.data.hash(), p.xf, p.size])
	return h


func _columns(v: Vehicle) -> PackedFloat32Array:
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


## Размах картинки судна на киле.
func _frame_keel(s: Yard.Ship) -> void:
	var tall := 0.0
	for p in s.ribs:
		tall = maxf(tall, maxf(float(p.data.top[0]), float(p.data.top[1])))
	tall += 0.3
	var x0 := float(s.stations[0].x) - TAIL + minf(0.0, Shaped.fore(s.stations[0], tall))
	var x1 := float(s.stations[-1].x) + Shaped.fore(s.stations[-1], tall)
	box = Vector4(x0, 0.0, 1.0 / (x1 - x0), 1.0 / tall)
	# Высоту меряем от верха киля.
	base = base * Transform3D(Basis.IDENTITY, Vector3(0, Shaped.KEEL.x * 0.5, 0))
	_raw = _bake_keel.bind(s, tall, x0, x1)


## Полуширина корпуса на каждой длине и высоте.
func _bake_keel(s: Yard.Ship, tall: float, x0: float, x1: float) -> void:
	var im := Image.create_empty(W, H, false, Image.FORMAT_RGBAH)
	# Борт между станциями идёт той же дугой, что и доски: у штевня и в корме она уходит от прямой вдоль киля до метра,
	# поэтому полуширину ищем по самой дуге, а не по доле пролёта.
	const FINE := 10
	for j in H:
		var y := tall * j / (H - 1)
		var f := func(st: Dictionary) -> Vector3: return Vector3(float(st.x) + Shaped.fore(st, y), y, Shaped.breadth(st, y))
		var half := PackedFloat32Array()
		half.resize(W)
		var lid := PackedFloat32Array()
		lid.resize(W)
		for k in s.stations.size() - 1:
			var a := s.stations[k]
			var e := s.stations[k + 1]
			var ta := minf(minf(float(a.top[0]), float(a.top[1])), tall)
			var te := minf(minf(float(e.top[0]), float(e.top[1])), tall)
			var knot := Yard._knot(s, k, f)
			var was: Vector3 = knot[0]
			for n in FINE:
				var t := float(n + 1) / FINE
				if knot[4]:
					t = 1.0 - (1.0 - t) * (1.0 - t)
				var now := Yard._arch(knot, t)
				# Поперёк киля толщина доски растёт вместе с наклоном борта.
				var skew := minf(0.05 * (sqrt(1.0 + pow((now.z - was.z) / maxf(absf(now.x - was.x), 0.01), 2.0)) - 1.0), 0.22)
				var lo := clampi(ceili((minf(was.x, now.x) - x0) / (x1 - x0) * (W - 1)), 0, W - 1)
				var hi := clampi(floori((maxf(was.x, now.x) - x0) / (x1 - x0) * (W - 1)), 0, W - 1)
				for i in range(lo, hi + 1):
					var q := clampf((lerpf(x0, x1, float(i) / (W - 1)) - was.x) / (now.x - was.x), 0.0, 1.0) if absf(now.x - was.x) > 0.0005 else 0.5
					half[i] = maxf(half[i], lerpf(was.z, now.z, q) + skew)
					lid[i] = maxf(lid[i], lerpf(ta, te, (n + q) / FINE))
				was = now
		# За последней станцией ещё толщина транца: без неё полоска моря лежала у самой его доски.
		var end := float(s.stations[0].x) + Shaped.fore(s.stations[0], y)
		var first := clampi(ceili((end - x0) / (x1 - x0) * (W - 1)) + 1, 0, W - 1)
		var back := maxi(0, floori((end - TAIL - x0) / (x1 - x0) * (W - 1)))
		for i in range(back, first):
			half[i] = maxf(half[i], half[first])
			lid[i] = maxf(lid[i], lid[first])
		for i in W:
			im.set_pixel(i, j, Color(half[i], lid[i] + 0.15, 1.0))
	tex = ImageTexture.create_from_image(im)


## Простой корпус из досок: дно и борт по столбикам обмера.
func _frame_plan(v: Vehicle) -> void:
	var c := v._cols
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for i in c.size() / 5:
		var p := Vector2(c[i * 5], c[i * 5 + 1])
		lo = lo.min(p)
		hi = hi.max(p)
	var n := Vector2i(((hi - lo) / Vehicle.CELL).round()) + Vector2i(3, 3)
	n = n.clamp(Vector2i(3, 3), Vector2i(200, 200))
	var a := lo - Vector2.ONE * Vehicle.CELL * 1.5
	box = Vector4(a.x, a.y, 1.0 / (n.x * Vehicle.CELL), 1.0 / (n.y * Vehicle.CELL))
	_raw = _bake_plan.bind(c, lo, n)


func _bake_plan(c: PackedFloat32Array, lo: Vector2, n: Vector2i) -> void:
	var im := Image.create_empty(n.x, n.y, false, Image.FORMAT_RGBAH)
	for i in c.size() / 5:
		var p := Vector2i(((Vector2(c[i * 5], c[i * 5 + 1]) - lo) / Vehicle.CELL).round()) + Vector2i.ONE
		if c[i * 5 + 3] - c[i * 5 + 2] > 0.1:
			im.set_pixelv(p.clamp(Vector2i.ZERO, n - Vector2i.ONE), Color(c[i * 5 + 2], c[i * 5 + 3], 1.0))
	tex = ImageTexture.create_from_image(im)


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
				doors.append({"y": float(p.data.y0) + float(p.data.get("sill", 0.0)), "piece": p})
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


## Уровни для физики. Меряют их раз в 0,1 с, а между замерами вода ходит вместе с судном: останься она на прежней мировой
## высоте, при долгом кадре судно лишилось бы опоры и черпнуло бортом.
func _gauge(v: Vehicle, dt: float) -> void:
	var y := v.global_position.y
	_aged += dt
	if _aged > 0.1:
		_aged = 0.0
		for r in rooms:
			_fill(v, r)
			r.lift = float(r.level) - y
	else:
		for r in rooms:
			if float(r.level) > -1e5 and r.has("lift"):
				r.level = y + float(r.lift)


const TRICKLE := 0.12  # щель и пробоину от ядра забивает щепой и пенькой, вода через них сочится
const POUR := 0.60  # а в снятые доски море входит в полную силу
const WIDE := Vector2(0.7, 2.4)  # между этими площадями открытого борта, м2, одно переходит в другое
const SPREAD := 9.0  # за столько секунд вода от пробоины расходится по всему трюму

var heap := Vector3.ZERO  # вода, что ещё не разошлась: куда и насколько она тянет судно, м3 на метр плеча
var inrush := 0.0  # самая сильная струя, что падает внутрь в воздухе, м3/с
var jet := Vector3.ZERO  # где она, в осях судна
var spring := Vector3.ZERO  # где течёт сильнее всего, хоть и под водой внутри
var _seep := 0.0  # и сколько там, м3/с
var _roar := 0.0


## Пробоина: видно и слышно, откуда льёт. Над водой внутри бьёт струя, под ней или под настилом - бурлит.
func _spout(v: Vehicle, dt: float) -> void:
	_roar -= dt
	if _seep < 0.002 or _roar > 0.0 or v.global_position.distance_to(G.player.global_position) > 30.0:
		return
	_roar = 0.14
	var at := v.global_transform * spring
	var in_ := ((v.global_transform * v.center_of_mass - at) * Vector3(1, 0, 1)).normalized()
	at += in_ * 0.10  # изнутри, а не в толще обшивки
	var r := room_of(v, at)
	var top := _top(v, r)
	var k := clampf(sqrt(_seep) * 2.2, 0.22, 1.1)
	if at.y > top + 0.03:
		var to := at + in_ * (0.30 + 0.55 * k)
		to.y = top
		Fx.toss(at, to, Color("c4e6f2"), 14)
		Fx.gurgle(to, k * 0.6)
	else:
		Fx.gurgle(Vector3(at.x, top, at.z) + in_ * 0.12, k)
	if G.rng.randf() < 0.3:
		G.snd.any("splash", 3, at, clampf(-18.0 + _seep * 60.0, -18.0, -3.0))


## Течь, перелив через двери и щели, уровни. inflow - сколько пришло в каждый отсек, м3/с.
func flow(v: Vehicle, dt: float) -> void:
	if rooms.is_empty():
		return
	_gauge(v, dt)
	var t := v.global_transform * _keel_xf(v)
	var inv := t.affine_inverse()
	var open := 0.0  # сколько борта открыто морю, м2
	var seas := PackedFloat32Array()
	for q in holes:
		var p := v.global_transform * Vector3(q.x, q.y, q.z)
		var l := G.water.level(p)
		seas.append(l)
		if l > p.y:
			open += q.w
	var k := lerpf(TRICKLE, POUR, smoothstep(WIDE.x, WIDE.y, open))
	var worst := 0.0
	var most := 0.0
	heap *= exp(-dt / SPREAD)
	for i in holes.size():
		var q := holes[i]
		var p := v.global_transform * Vector3(q.x, q.y, q.z)
		var l := seas[i]
		if l < -900.0:
			continue
		var at := inv * p
		var r := room_at(at.x)
		var inner: float = r.level
		if l > p.y and float(r.water) < float(r.room):
			var come := q.w * k * sqrt(19.6 * maxf(0.0, l - maxf(p.y, inner)))
			r.water += come * dt
			heap += (v.global_transform.basis * (Vector3(q.x, q.y, q.z) - v.center_of_mass) * Vector3(1, 0, 1)) * come * dt
			leaking = 1.0
			if come > worst and p.y > inner:
				worst = come
				jet = Vector3(q.x, q.y, q.z)
			if come > most:
				most = come
				spring = Vector3(q.x, q.y, q.z)
		elif inner > p.y and inner > l:
			r.water -= q.w * k * sqrt(19.6 * (inner - maxf(p.y, l))) * dt  # пробоина над водой: вода сама уходит за борт
	inrush = worst
	_seep = most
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

const FILM := Vector2(0.012, 0.075)  # насколько вода поверх настила, пока весь трюм под ним не набрался
var _sole := -1e6  # нижний настил в осях судна, если он на виду; ниже -1e5 - его нет или он закрыт
var _sole_rev := -1


## Нижний настил, на который смотрят: слань шлюпки или пол трюма. У судёнышка с глухой палубой вровень с бортом под неё не видно.
func _floor(v: Vehicle) -> float:
	if _sole_rev != v.deck_rev:
		_sole_rev = v.deck_rev
		var all := Berth.levels(v)
		_sole = float(all[0].y) if not all.is_empty() else -1e6
		if all.size() == 1 and _brim - _sole < 0.40:
			_sole = -1e6
	return _sole


## Докуда вода доходит на вид. Под настилом её не видно, и судно набирало четверть трюма, а внутри было сухо: она плещется
## через щели и стоит лужами поверх досок, пока настоящий уровень их не догонит. Отдаёт [высота в мире, сколько настила в воде].
func _seen_at(v: Vehicle, r: Dictionary, dt := 0.0) -> Array:
	var y := v.global_position.y + float(r.get("lift", -1e6))
	var sole := _floor(v)
	if sole < -1e5 or float(r.water) < 0.005 or (r.cols as PackedInt32Array).is_empty():
		return [y, 1.0]
	var t := v.global_transform
	var mid := clampf((r.a + r.b) * 0.5, -v._len * 0.3, v._len * 0.3) if r.a > -1e5 and r.b < 1e5 else 0.0
	var at := (t * _keel_xf(v) * Vector3(mid, 0, 0)) if keel_piece else t * Vector3(0, 0, 0)
	var base := t.affine_inverse() * at
	var deck := (t * Vector3(base.x, sole, base.z)).y
	var low := (t * Vector3(base.x, _low(v, r), base.z)).y
	# На качке уровень под досками ходит вверх-вниз, а лужам мигать незачем: растут и сохнут плавно.
	var u := clampf((y - low) / maxf(deck - low, 0.05), 0.0, 1.0)
	u = lerpf(float(r.get("damp", u * 0.5)), u, 1.0 - exp(-dt * 0.5))
	r.damp = u
	return [maxf(y, deck + lerpf(FILM.x, FILM.y, u)), clampf(0.30 + u * 1.15, 0.0, 1.0)]


## Дно отсека в осях судна.
func _low(v: Vehicle, r: Dictionary) -> float:
	if not r.has("low"):
		var y := INF
		for i: int in r.cols:
			y = minf(y, v._cols[i * 5 + 2])
		r.low = y
	return r.low


## Высота воды или настила там, куда бьёт струя.
func _top(v: Vehicle, r: Dictionary) -> float:
	if r.is_empty():
		return v.global_position.y
	if float(r.water) >= 0.005 and r.has("lift"):
		return _seen_at(v, r)[0]
	var sole := _floor(v)
	return (v.global_transform * Vector3(0, sole if sole > -1e5 else _low(v, r), 0)).y


## Из мира в оси картинки. Место берём то, где судно нарисовано: между шагами физики его ведут плавно, и вырез по шагу отставал бы от борта.
func inverse(v: Vehicle) -> Transform3D:
	return (v.get_global_transform_interpolated() * base).affine_inverse()


func show(v: Vehicle, dt: float) -> void:
	leaking = maxf(0.0, leaking - dt)
	if leaking > 0.0:
		_spout(v, dt)
	else:
		inrush = 0.0
		_seep = 0.0
	_wait -= dt
	_wet = held and v.water > (0.012 if _wet else 0.02)
	if not _wet:
		full = false
		_gap = -1.0
		for n in _nodes:
			n.visible = false
		_shut(v)
		return
	var spot := v.get_global_transform_interpolated().origin
	var y := v.global_position.y
	if _wait < 0.0:
		_wait = 0.1
		_aged = 0.0
		for r in rooms:
			_fill(v, r)
			r.lift = float(r.level) - y  # между замерами гладь качается вместе с судном, а не висит над слани и не ныряет под неё
	if rush > 0.3 and _tick < Time.get_ticks_msec():
		_tick = Time.get_ticks_msec() + 900
		G.snd.any("splash", 3, v.global_position, clampf(-6.0 + rush * 2.0, -6.0, 6.0))
	rush = maxf(0.0, rush - dt * 2.0)
	var sea := G.water.level(v.global_position)
	if sea > -900.0:
		# Сравнялась ли вода внутри с морем, судим не по каждой волне и с запасом: иначе гладь мигает.
		var low := 1.0
		for r in rooms:
			if float(r.room) >= 0.05:
				low = minf(low, y + float(r.get("lift", -1.0)) - sea)
		_gap = lerpf(_gap, low, 1.0 - exp(-dt * 1.5))
		# Лужа в лодке, что сидит высоко, тоже бывает вровень с морем, но это не потоп: крышка и вырез остаются.
		full = _gap > (-0.12 if full else -0.03) and v.water > v._room * (0.45 if full else 0.55)
	else:
		full = false
	_shut(v)
	while _nodes.size() < rooms.size():
		var n := MeshInstance3D.new()
		n.mesh = PlaneMesh.new()
		n.material_override = G.mat("bilge").duplicate()
		n.material_override.render_priority = -2  # раньше крышки, а то скрылась бы под ней
		n.top_level = true
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # место ей ставят каждый кадр
		Shade.cast(n, false)
		v.add_child(n)
		_nodes.append(n)
	var inv := Projection(inverse(v))
	var wide := Vector2.ONE * (v._len + v._wide + 3.0)
	for i in _nodes.size():
		var n := _nodes[i]
		n.visible = not full and i < rooms.size() and float(rooms[i].level) > -1e5
		if not n.visible:
			continue
		var r := rooms[i]
		if (n.mesh as PlaneMesh).size != wide:
			(n.mesh as PlaneMesh).size = wide
		var seen := _seen_at(v, r, dt)
		n.global_position = spot + Vector3(0, float(seen[0]) - y, 0)
		var m := n.material_override as ShaderMaterial
		m.set_shader_parameter("cover", seen[1])
		m.set_shader_parameter("hull_inv", [inv, Projection(), Projection()])
		m.set_shader_parameter("hull_box", [box, box, box])
		m.set_shader_parameter("hull_kind", Vector4(1.0 if keel else 0.0, 0, 0, 0))
		m.set_shader_parameter("hull0", picture())
		m.set_shader_parameter("part", Vector2(maxf(r.a, -1e4), minf(r.b, 1e4)) if keel else Vector2(-1e4, 1e4))


## Крышка лежит, пока внутри сухо и судно не обрезано в шейдере.
func _shut(v: Vehicle) -> void:
	var on := held and _cap != null and not full and not slot and not v.sunk and v.global_basis.y.y > 0.3
	if _lid == null:
		if not on:
			return
		_lid = MeshInstance3D.new()
		_lid.material_override = G.mat("lid")
		_lid.material_override.render_priority = -1  # до воды, но после глади в трюме
		Shade.cast(_lid, false)
		v.add_child(_lid)
	if _lid.mesh != _cap:
		_lid.mesh = _cap
	_lid.visible = on


## Нужен ли судну вырез в шейдере: 3 - глаза внутри ниже борта, 2 - в борту дыры, 1 - большое, море видно и в порты, 0 - хватит крышки.
func _needs(v: Vehicle, eye: Vector3) -> int:
	var o := v.get_global_transform_interpolated().affine_inverse() * eye
	if o.y < _brim + 0.15 and absf(o.z) < v._len * 0.5 + 1.0 and absf(o.x) < v._wide * 0.5 + 0.3:
		return 3
	if not holes.is_empty() or _cap == null:
		return 2
	return 1 if v._len > Dinghy.SHORT else 0


## Кого из ближних вырезать из моря в шейдере. Больше трёх не выйдет, остальных закрывает крышка. Занятое место уступают не сразу.
static func sync() -> void:
	if G.player == null or G.game == null:
		return
	var near := []
	var eye := G.player.camera.global_position
	_part(eye)
	var lids: Array[Rect2] = []
	var now := Time.get_ticks_msec()
	var look: bool = now > _look or G.game.vehicles.get_child_count() != _many
	for q: Node in G.game.vehicles.get_children():
		var v := q as Vehicle
		if v == null:
			continue
		var b := v.bilge
		var d := v.global_position.distance_to(eye)
		var dry := b.held and not v.sunk and not b.full
		if dry and look:
			lids.append(_plot(v))
		var k := b._needs(v, eye) if dry and d < 80.0 else 0
		if k > 0:
			near.append([k * -1000.0 + d - (4.0 if b.slot else 0.0), v])
		elif b.slot:
			b.slot = false
			b._shut(v)  # крышка ложится в тот же кадр, а не на следующем шаге физики: иначе внутри мелькает море
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in near.size():
		var b := (near[i][1] as Vehicle).bilge
		if b.slot != (i < SHIPS):
			b.slot = i < SHIPS
			b._shut(near[i][1])
	var n := mini(near.size(), SHIPS)
	var who: Array[int] = []
	for i in n:
		who.append((near[i][1] as Vehicle).get_instance_id())
	if look or who != _who:
		# Где стоят суда, меняется медленно: листы воды с вырезом и без перебираем три раза в секунду.
		_look = now + 330
		_many = G.game.vehicles.get_child_count()
		_who = who
		var cut: Array[Rect2] = []
		for i in n:
			cut.append(_plot(near[i][1]))
		if not look:
			lids = _lids
		_lids = lids
		G.water.spare(cut, lids, Froth.plots())
	if n != _sent.get("hulls", 0):
		_send("hulls", n)
	if n == 0:
		return
	var inv: Array[Projection] = []
	var boxes: Array[Vector4] = []
	var kind := Vector4.ZERO
	for i in SHIPS:
		var v: Vehicle = near[mini(i, n - 1)][1]
		var b := v.bilge
		inv.append(Projection(b.inverse(v)))
		boxes.append(b.box)
		kind[i] = 1.0 if b.keel else 0.0
		_send("hull%d" % i, b.picture())
	_send("hull_inv", inv)
	_send("hull_box", boxes)
	_send("hull_kind", kind)


static var _sent: Dictionary = {}  # что уже стоит в шейдере: каждая замена картинки пересобирает материал заново
static var _look := 0
static var _many := -1
static var _who: Array[int] = []
static var _lids: Array[Rect2] = []


static func _send(what: String, value: Variant) -> void:
	if _sent.has(what) and _sent[what] == value:
		return
	_sent[what] = value
	for m: String in ["water_hull", "water_mid_hull"]:  # корма большого судна бывает уже на соседнем листе моря
		G.mat(m).set_shader_parameter(what, value)


## Место судна на плане, с запасом на ход и качку.
static func _plot(v: Vehicle) -> Rect2:
	var t := v.global_transform
	var r := Rect2(G.flat(t * v._lo), Vector2.ZERO)
	for e: Vector3 in [Vector3(v._hi.x, v._lo.y, v._lo.z), Vector3(v._lo.x, v._lo.y, v._hi.z), Vector3(v._hi.x, v._lo.y, v._hi.z)]:
		r = r.expand(G.flat(t * e))
	return r.grow(4.0)


static var _arks := 0


## Под двумя ближними корпусами на воде трава и кувшинки расступаются, см. reach.gdshaderinc.
static func _part(eye: Vector3) -> void:
	var a: Vehicle = null
	var b: Vehicle = null
	var da := 60.0
	var db := 60.0
	for q: Node in G.game.vehicles.get_children():
		var v := q as Vehicle
		if v == null or not v._afloat or v.lost or v._len < 3.0:
			continue
		var d := v.global_position.distance_to(eye) - v._len * 0.5
		if d < da:
			b = a
			db = da
			a = v
			da = d
		elif d < db:
			b = v
			db = d
	var n := (1 if a else 0) + (1 if b else 0)
	if n == 0 and _arks == 0:
		return
	_arks = n
	var size := Vector4.ZERO
	for i in n:
		var v := a if i == 0 else b
		var f := (v.global_basis.z * Vector3(1, 0, 1)).normalized()
		RenderingServer.global_shader_parameter_set("ark_b" if i else "ark_a", Vector4(v.global_position.x, v.global_position.z, f.x, f.z))
		size[i * 2] = v._len * 0.5 + 0.2
		size[i * 2 + 1] = v._wide * 0.5 + 0.25
	RenderingServer.global_shader_parameter_set("ark_c", size)

