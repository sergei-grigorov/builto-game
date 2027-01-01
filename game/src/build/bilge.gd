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
		rooms.append({"a": edge[i], "b": edge[i + 1], "cols": PackedInt32Array(), "area": 0.0, "room": 0.0, "water": 0.0, "level": -1e6, "soak": -1.0})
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
				r.soak = maxf(r.soak, o.soak)  # новая дыра переделывает отсеки, а лужи на настиле остаются
				if o.has("lift"):
					r.lift = o.lift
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
var _comes := PackedVector2Array()  # сколько сейчас льёт в каждую из holes, м3/с, и с какой скоростью, м/с
var _gush: Array[Dictionary] = []  # течи на виду: {hole - место в осях судна, k - сила, fast - скорость, jet - узел струи, to - куда падает}
var _pick := 0.0
var _roar := 0.0

const LEAKS := 3  # столько самых сильных течей показываем разом; столько же мест в bilge.gdshader
const SEEP := 0.002  # слабее этого, м3/с, - сырость, а не течь
const NEAR := 30.0  # с такого расстояния струю внутри борта уже не разглядеть, м


## Какие течи показывать: самые сильные из ближних. Показанную не бросаем, пока она не слабее прочих заметно: равные дыры мигали бы.
func _choose(v: Vehicle, eye: Vector3) -> void:
	var list := []
	if leaking > 0.0 and _comes.size() == holes.size():
		for i in holes.size():
			var at := Vector3(holes[i].x, holes[i].y, holes[i].z)
			if _comes[i].x < SEEP or (v.global_transform * at).distance_to(eye) > NEAR:
				continue
			var was := _gush.any(func(q: Dictionary) -> bool: return q.on and at.is_equal_approx(q.hole))
			list.append([_comes[i].x * (1.5 if was else 1.0), at, _comes[i]])
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for q in _gush:
		q.on = false
	for i in mini(list.size(), LEAKS):
		var had := _gush.filter(func(q: Dictionary) -> bool: return (list[i][1] as Vector3).is_equal_approx(q.hole))
		if had.is_empty():
			had = [{"hole": list[i][1], "k": 0.0, "jet": null, "to": Vector3.ZERO}]
			_gush.append(had[0])
		had[0].on = true
		had[0].come = list[i][2].x
		had[0].fast = list[i][2].y


## Пробоина: видно и слышно, откуда льёт. Над водой внутри бьёт струя, под ней или под настилом бурлит пена (её рисует сама гладь).
func _spout(v: Vehicle, dt: float) -> void:
	if _gush.is_empty() and leaking <= 0.0:
		return
	_pick -= dt
	if _pick < 0.0:
		_pick = 0.3
		_choose(v, G.player.camera.global_position)
	_roar -= dt
	var beat := _roar < 0.0
	if beat:
		_roar = 0.16
	var ax := v.get_global_transform_interpolated() * base
	var inv := base.affine_inverse()
	var mid := _mid({})
	var loud := 0.0
	var where := Vector3.ZERO
	for q in _gush:
		q.k = lerpf(q.k, float(q.come) if q.on else 0.0, 1.0 - exp(-dt * 5.0))
		var at: Vector3 = inv * (q.hole as Vector3)
		var in_ := Vector3(signf(mid.x - at.x), 0, 0) if absf(at.z) < 0.15 and keel else Vector3((mid.x - at.x) * 0.12, 0, mid.y - at.z).normalized()
		at += in_ * 0.04  # изнутри, а не в толще обшивки
		var r := room_of(v, v.global_transform * (q.hole as Vector3))
		var top := _surface(v, r, at, ax)
		var drop := at.y - top
		var falls: bool = drop > 0.03 and float(q.k) > SEEP * 0.5
		q.to = at + in_ * (clampf(float(q.fast) * 0.8 * sqrt(maxf(drop, 0.0) / 4.9), 0.14, 2.2) if falls else 0.14)
		q.to.y = _surface(v, r, q.to, ax)
		_jet(v, q, falls, ax * at, ax * (q.to as Vector3))
		if float(q.k) > loud:
			loud = q.k
			where = ax * (q.to as Vector3)
		if beat and q.on:
			Fx.gurgle(ax * (q.to as Vector3), clampf(sqrt(float(q.k)) * 2.0, 0.15, 1.0))
	_gush = _gush.filter(func(q: Dictionary) -> bool:
		if q.on or float(q.k) > SEEP * 0.1:
			return true
		if q.jet != null:
			(q.jet as Node).queue_free()
		return false)
	if beat and loud > 0.0 and G.rng.randf() < 0.35:
		G.snd.any("splash", 3, where, clampf(-18.0 + loud * 60.0, -18.0, -3.0))


static var _arcs: Array[ArrayMesh] = []  # струя дугой, несколько видов: их меняют на ходу, и утолщения бегут вниз


## Дуга в единичной клетке: выходит вдоль z, падает на единицу. Место и размах даёт узел.
static func _arc(i: int) -> ArrayMesh:
	const RINGS := 9
	const SIDES := 6
	while _arcs.size() < 4:
		var pts := PackedVector3Array()
		var nrm := PackedVector3Array()
		var idx := PackedInt32Array()
		for k in RINGS:
			var t := float(k) / (RINGS - 1)
			var along := Vector3(0, -2.0 * t, 1.0).normalized()
			var up := along.cross(Vector3.RIGHT)
			# У дыры струя шире и ровнее, ниже собирается в жгут и мнётся.
			var fat := lerpf(1.25, 0.80, minf(t * 2.0, 1.0)) * (1.0 + 0.24 * t * sin(t * 11.0 - _arcs.size() * TAU / 4.0))
			for j in SIDES:
				var a := j * TAU / SIDES
				var n := Vector3.RIGHT * cos(a) + up * sin(a)
				pts.append(Vector3(0, -t * t, t) + Vector3(n.x, n.y * 0.13, n.z * 0.13) * fat)
				nrm.append(n)
				if k > 0:
					var b := (k - 1) * SIDES
					var c := (j + 1) % SIDES
					idx.append_array([b + j, b + SIDES + j, b + c, b + c, b + SIDES + j, b + SIDES + c])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pts
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_arcs.append(m)
	return _arcs[i % 4]


func _jet(v: Vehicle, q: Dictionary, on: bool, from: Vector3, to: Vector3) -> void:
	var n: MeshInstance3D = q.jet
	if n == null:
		if not on:
			return
		n = MeshInstance3D.new()
		n.material_override = Fx._flat(Color("bfe2ec"))
		n.top_level = true
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		Shade.cast(n, false)
		v.add_child(n)
		q.jet = n
	n.visible = on
	if not on:
		return
	n.mesh = _arc(Time.get_ticks_msec() / 70)
	var way := (to - from) * Vector3(1, 0, 1)
	var side := Vector3.UP.cross(way.normalized())
	n.global_transform = Transform3D(Basis(side * clampf(sqrt(float(q.k)) * 0.42, 0.02, 0.13), Vector3.UP * maxf(from.y - to.y, 0.03), way), from)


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
	_comes.resize(holes.size())
	_comes.fill(Vector2.ZERO)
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
			var fast := sqrt(19.6 * maxf(0.0, l - maxf(p.y, inner)))
			var come := q.w * k * fast
			_comes[i] = Vector2(come, fast)
			r.water += come * dt
			heap += (v.global_transform.basis * (Vector3(q.x, q.y, q.z) - v.center_of_mass) * Vector3(1, 0, 1)) * come * dt
			leaking = 1.0
			if come > worst and p.y > inner:
				worst = come
		elif inner > p.y and inner > l:
			r.water -= q.w * k * sqrt(19.6 * (inner - maxf(p.y, l))) * dt  # пробоина над водой: вода сама уходит за борт
	inrush = worst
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

# Под досками настила воды не видно, и судно набирало четверть трюма, а внутри было сухо. Поэтому вид воды складывается из двух:
# лужи лежат на настиле и едут вместе с ним, их тем больше, чем полнее трюм под досками, а настоящая гладь, всегда ровная,
# поднимается сквозь них - сперва у низкого борта. Обе считает одна сетка на отсек, см. bilge.gdshader. Физики это не касается.
const FILM := Vector2(0.010, 0.030)  # лужи над настилом, м: от первых капель до полного трюма под ним
const SOAK := 0.006  # столько воды на метр площади, м, уже стоит первыми лужами
const GROW := Vector2(0.16, 0.25)  # как быстро лужи растекаются и сохнут, долей настила в секунду
const SIGHT := Vector2(45.0, 140.0)  # дальше не рисуем лужи и не рисуем гладь, м
var _sole := -1e6  # нижний настил в осях картинки; ниже -1e5 - его нет или он закрыт
var _sole_rev := -1
var _damp := 0.0  # насколько промок самый мокрый отсек


## Нижний настил, на который смотрят: слань шлюпки или пол трюма. У судёнышка с глухой палубой вровень с бортом под неё не видно.
## Заодно меряет, сколько воды в каждом отсеке помещается под ним.
func _floor(v: Vehicle) -> float:
	if _sole_rev == v.deck_rev and (rooms.is_empty() or rooms[0].has("under")):
		return _sole
	_sole_rev = v.deck_rev
	var all := Berth.levels(v)
	var y := float(all[0].y) if not all.is_empty() else -1e6
	if all.size() == 1 and _brim - y < 0.40:
		y = -1e6
	var inv := base.affine_inverse()
	for r in rooms:
		r.under = 0.0
		r.low = 1e6
		for i: int in r.cols:
			var lo := v._cols[i * 5 + 2]
			r.under += clampf(y - lo, 0.0, v._cols[i * 5 + 3] - lo) * v._cols[i * 5 + 4]
			r.low = minf(r.low, (inv * Vector3(0, lo, 0)).y)
	_sole = (inv * Vector3(0, y, 0)).y if y > -1e5 else -1e6
	return _sole


## Какая доля настила должна быть мокрой: первые лужи стоят сразу, а сплошь вода ложится, когда трюм под досками полон.
func _due(v: Vehicle, r: Dictionary) -> float:
	if not _wet or float(r.water) < 0.005:
		return 0.0
	if _floor(v) < -1e5:
		return 1.0
	return 0.30 * minf(float(r.water) / maxf(float(r.area) * SOAK, 0.001), 1.0) + 0.70 * pow(clampf(float(r.water) / maxf(float(r.under), 0.01), 0.0, 1.0), 0.7)


## Насколько лужи этого отсека возвышаются над настилом.
func _film(r: Dictionary) -> float:
	return lerpf(FILM.x, FILM.y, clampf(r.soak, 0.0, 1.0))


## Середина отсека в осях картинки: вдоль и поперёк.
func _mid(r: Dictionary) -> Vector2:
	var b := box.x + 1.0 / maxf(box.z, 0.001)
	if keel:
		return Vector2((maxf(box.x, r.get("a", -1e6)) + minf(b, r.get("b", 1e6))) * 0.5, 0.0)
	return Vector2((box.x + b) * 0.5, box.y + 0.5 / maxf(box.w, 0.001))


## Ровная гладь на мировой высоте y, записанная в осях картинки: высота у начала осей и уклон вдоль x и z.
static func _plane(y: float, ax: Transform3D) -> Vector3:
	return Vector3(y - ax.origin.y, -ax.basis.x.y, -ax.basis.z.y) / maxf(ax.basis.y.y, 0.3)


## Мировая высота воды в отсеке; ax - где сейчас нарисованы оси картинки. Ниже -1e5 - воды нет.
func _height(v: Vehicle, r: Dictionary, ax: Transform3D) -> float:
	if float(r.water) < 0.005 or not r.has("lift") or float(r.lift) < -1e5:
		return -1e6
	# Замер стоит на месте судна в физике, а рисуют его между шагами.
	return (ax * base.affine_inverse()).origin.y + float(r.lift)


## Высота воды или сухого настила над точкой корпуса, всё в осях картинки.
func _surface(v: Vehicle, r: Dictionary, at: Vector3, ax: Transform3D) -> float:
	if r.is_empty():
		return at.y
	var y := _floor(v)
	y = y + (_film(r) if float(r.soak) > 0.01 else 0.0) if y > -1e5 else float(r.low)
	var h := _height(v, r, ax)
	if h > -1e5:
		var p := _plane(h, ax)
		y = maxf(y, p.x + p.y * at.x + p.z * at.z)
	return y


## Как вода в отсеке выглядит сейчас: y - высота глади посередине отсека в мире, cover - какая доля настила мокрая, 0 - сухо.
func look(v: Vehicle, r: Dictionary) -> Dictionary:
	var ax := v.get_global_transform_interpolated() * base
	var m := _mid(r)
	var at := Vector3(m.x, 0, m.y)
	at.y = _surface(v, r, at, ax)
	return {"y": (ax * at).y, "cover": clampf(r.soak, 0.0, 1.0)}


## Из мира в оси картинки. Место берём то, где судно нарисовано: между шагами физики его ведут плавно, и вырез по шагу отставал бы от борта.
func inverse(v: Vehicle) -> Transform3D:
	return (v.get_global_transform_interpolated() * base).affine_inverse()


func show(v: Vehicle, dt: float) -> void:
	leaking = maxf(0.0, leaking - dt)
	_wait -= dt
	_wet = held and v.water > (0.012 if _wet else 0.02)
	if leaking <= 0.0:
		inrush = 0.0
	if not held:
		_gush_off()
	_spout(v, dt)
	if not held or not _wet and _damp < 0.01 and _gush.is_empty():
		full = false
		_gap = -1.0
		_damp = 0.0
		for r in rooms:
			r.soak = 0.0
		for n in _nodes:
			n.visible = false
		_shut(v)
		return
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
	_damp = 0.0
	for r in rooms:
		var due := _due(v, r)
		var was: float = r.soak
		r.soak = due if was < 0.0 else move_toward(was, due, dt * (GROW.x if due > was else GROW.y))
		_damp = maxf(_damp, r.soak)
	_paint(v, dt)


## Убрать струи: корпус больше не держит воздух или судна уже нет.
func _gush_off() -> void:
	for q in _gush:
		if q.jet != null:
			(q.jet as Node).queue_free()
	_gush.clear()


var _tilt := Vector2.ZERO  # куда и насколько лужи стекли: за качкой они не поспевают
var _sets: Array[Dictionary] = []  # что уже стоит в красках: каждая замена пересылает материал заново
var _sheet := Vector4.ZERO  # под какой размах сделана сетка


## Сетка воды в каждом отсеке: лежит в осях корпуса, высоту каждой её точки считает шейдер.
func _paint(v: Vehicle, dt: float) -> void:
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
		_sets.append({})
		_sheet = Vector4.ZERO
	var ax := v.get_global_transform_interpolated() * base
	var far := maxf(0.0, ax.origin.distance_to(G.player.camera.global_position) - v._len * 0.5)
	var sole := _floor(v)
	var slope := _plane(0.0, ax)
	_tilt = _tilt.lerp(Vector2(slope.y, slope.z), 1.0 - exp(-dt * 0.9))
	var leaks: Array[Vector4] = []
	for q in _gush:
		if leaks.size() < LEAKS and float(q.k) > SEEP * 0.1:
			leaks.append(Vector4(q.to.x, q.to.z, clampf(sqrt(float(q.k)) * 4.5, 0.0, 1.0), 0.0))
	var spots := leaks.size()
	leaks.resize(LEAKS)
	if _sheet != box:
		_sheet = box
		for n in _nodes:
			_span(n.mesh as PlaneMesh, v)
			n.custom_aabb = AABB(Vector3(-v._len, -1.0, -v._len), Vector3(v._len * 2.0, _brim + 3.0, v._len * 2.0))
	for i in _nodes.size():
		var n := _nodes[i]
		n.visible = false
		if full or i >= rooms.size() or ax.basis.y.y < 0.3 or far > SIGHT.y:
			continue
		var r := rooms[i]
		var h := _height(v, r, ax)
		var lay := _plane(h, ax) if h > -1e5 and _wet else Vector3(-1e6, 0, 0)
		var on := sole > -1e5 and (float(r.soak) > 0.01 or spots > 0) and far < SIGHT.x
		if not on:
			# Лужи издали не видны, а гладь - только если поднялась над настилом хоть где-то.
			if h < -1e5 or not _wet or sole > -1e5 and lay.x + absf(lay.y) * v._len * 0.5 + absf(lay.z) * v._wide * 0.5 < sole:
				continue
		n.visible = true
		n.global_transform = ax
		_give(i, "lay", lay)
		_give(i, "pool", Vector3(sole, _film(r), clampf(r.soak, 0.0, 1.0)))
		_give(i, "run", _tilt)
		_give(i, "spots", spots)
		if spots > 0:
			_give(i, "leak", leaks)
		if _sets[i].get("box") != box:
			_sets[i].box = box
			_give(i, "hull_box", [box, box, box])
			_give(i, "hull_kind", Vector4(1.0 if keel else 0.0, 0, 0, 0))
		_give(i, "hull0", picture())
		_give(i, "part", Vector2(maxf(r.a, -1e4), minf(r.b, 1e4)) if keel else Vector2(-1e4, 1e4))


func _give(i: int, what: String, value: Variant) -> void:
	if _sets[i].get(what) != value:
		_sets[i][what] = value
		(_nodes[i].material_override as ShaderMaterial).set_shader_parameter(what, value)


## Сетка по размаху корпуса. Гладь переламывается о настил, и клетки нужны только для этого сгиба: полметра у шлюпки, пара метров у линейного.
func _span(m: PlaneMesh, v: Vehicle) -> void:
	var long := 1.0 / maxf(box.z, 0.001)
	var wide := v._wide + 0.4 if keel else 1.0 / maxf(box.w, 0.001)
	var at := _mid({})
	m.size = Vector2(long, wide)
	m.center_offset = Vector3(at.x, 0, at.y)
	m.subdivide_width = clampi(int(long / 0.9), 3, 28)
	m.subdivide_depth = clampi(int(wide / 0.28), 5, 15)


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

