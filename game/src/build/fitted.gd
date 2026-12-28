class_name Fitted
extends Node3D
## Окно, ставни или дверь точно по форме проёма, даже если он кривой.

var piece: Build.Piece
var _leaf: Node3D
var _body: StaticBody3D
var _angle := 0.0
var _swing := 1.0  # левая створка двустворчатой двери навешена с другого края


## Краска ложится на раму и полотно.
func tone() -> void:
	for n: Node in find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.material_override == G.mat("solid"):
			G.dye(m, "tint", Paint.over(Color(str(piece.data.paint)), m.mesh, "door") if piece.data.has("paint") else Color.WHITE)


func setup(p: Build.Piece) -> void:
	piece = p
	transform = p.xf
	var poly := PackedVector2Array()
	for q: Array in p.data.poly:
		poly.append(Vector2(q[0], q[1]))
	var door := p.item != "window"
	var hinge := 0.0
	_swing = -1.0 if p.data.get("left", false) else 1.0
	for q in poly:
		hinge = minf(hinge * _swing, q.x * _swing) * _swing
	# Полотно - само тело: петля, форма и поворот у него одни. Рамы и стекла пока нет, см. look.
	_body = StaticBody3D.new()
	_body.collision_layer = G.LAYER_BUILD
	_body.collision_mask = 0
	_body.set_meta("pid", p.id)
	_leaf = _body
	_leaf.position.x = hinge if door else 0.0
	var off := Vector3(-_leaf.position.x, 0, 0)
	var own := _body.create_shape_owner(_body)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	if _square(poly, lo, hi):
		_body.shape_owner_set_transform(own, Transform3D(Basis.IDENTITY, Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, 0) + off))
		_body.shape_owner_add_shape(own, G.build._shape(Vector3(snappedf(hi.x - lo.x, 0.001), snappedf(hi.y - lo.y, 0.001), 0.08)))
	else:
		var cv := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for q in poly:
			pts.append(Vector3(q.x, q.y, 0.04) + off)
			pts.append(Vector3(q.x, q.y, -0.04) + off)
		cv.points = pts
		_body.shape_owner_add_shape(own, cv)
	add_child(_leaf)
	if p.data.get("open", false):
		_angle = 1.7
		_leaf.rotation.y = _angle * _swing


static func _square(poly: PackedVector2Array, lo: Vector2, hi: Vector2) -> bool:
	if poly.size() != 4:
		return false
	for q in poly:
		if minf(absf(q.x - lo.x), absf(q.x - hi.x)) > 0.002 or minf(absf(q.y - lo.y), absf(q.y - hi.y)) > 0.002:
			return false
	return true


## Рама и полотно. Поодаль вместо них общая на участок простая модель, поэтому заводим их, только когда подошли: окон в высоком доме
## полсотни, и все эти узлы разом входили в мир.
func look() -> void:
	if _frame:
		return
	var p := piece
	var poly := PackedVector2Array()
	for q: Array in p.data.poly:
		poly.append(Vector2(q[0], q[1]))
	var door := p.item != "window"
	var off := Vector3(-_leaf.position.x, 0, 0)
	_frame = MeshInstance3D.new()
	Shade.cast(_frame, true)
	_frame.material_override = G.mat("solid")
	var mi := MeshInstance3D.new()
	_dress(p, poly, door, off, _frame, mi)
	mi.material_override = G.mat("solid" if door else "glass")
	Shade.cast(mi, door)
	add_child(_frame)
	_leaf.add_child(mi)
	if p.data.has("paint") and not raw:
		tone()


var _frame: MeshInstance3D


## Рама неподвижна: её тень входит в общую сетку участка, см. Build._mould_shade. Пусто - рама ещё лепится и пока бросает тень сама.
func still_shade() -> Array:
	if raw or _frame == null or _frame.mesh == null or _frame.mesh.get_surface_count() == 0:
		return []
	Shade.cast(_frame, false)
	return [_frame.mesh, piece.xf]


var lean := false  # поодаль вместо окна стоит его простая модель, общая на участок


## Простая модель закрытого окна или двери прямой формы: [имя, место]. Пусто - издали рисовать нужно само окно.
func afar() -> Array:
	if absf(_angle) > 0.02:
		return []
	var q := Fitted.simple(piece)
	if q.is_empty():
		return []
	Fitted.ensure(q)
	return [q[0], q[1]]


## Слепить простую модель, если такой ещё не было. q - ответ simple.
static func ensure(q: Array) -> void:
	if not G.has_mesh(q[0]):
		G.keep_mesh(q[0], Quarter.lone(q[2], q[3]))


## Форма закрытого полотна в мире: [место, размер]. Та же, что у самого узла, см. setup.
static func pane(p: Build.Piece) -> Array:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q: Array in p.data.poly:
		lo = lo.min(Vector2(q[0], q[1]))
		hi = hi.max(Vector2(q[0], q[1]))
	return [p.xf * Transform3D(Basis.IDENTITY, Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, 0)), Vector3(snappedf(hi.x - lo.x, 0.001), snappedf(hi.y - lo.y, 0.001), 0.08)]


## То же без узла и без сетки: [имя, место, что лепить, каким]. Мира не трогает.
static func simple(p: Build.Piece) -> Array:
	var d := p.data
	if d.has("paint") or d.get("open", false) or (d.poly as Array).size() != 4:
		return []
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q: Array in d.poly:
		lo = lo.min(Vector2(q[0], q[1]))
		hi = hi.max(Vector2(q[0], q[1]))
	for q: Array in d.poly:
		if minf(absf(float(q[0]) - lo.x), absf(float(q[0]) - hi.x)) > 0.03 or minf(absf(float(q[1]) - lo.y), absf(float(q[1]) - hi.y)) > 0.03:
			return []
	var side := signf(float(d.get("out", 0)))
	var name := "fit_%s_%d_%d" % [p.item, int(side), int(d.shut) % SHUT.size() if d.has("shut") else -1] + ("_%x" % hash(manner(d)) if d.has("lat") or d.has("cap") or d.has("leaf") or d.has("style") else "")
	var like := {"out": side}
	if d.has("shut"):
		like.shut = d.shut
	for k: String in MANNER:
		if d.has(k):
			like[k] = d[k]
	var mid := (lo + hi) * 0.5
	return [name, p.xf * Transform3D(Basis.from_scale(Vector3((hi.x - lo.x) / LONE.x, (hi.y - lo.y) / LONE.y, 1.0)), Vector3(mid.x, mid.y, 0.0)), p.item, like]


const MANNER: Array[String] = ["lat", "cap", "leaf", "style", "rim", "bare", "pair", "left"]


## Чем проём отличается от простого: переплёт, верх, цвет створок, вид полотна, цвет рамы, без ставен.
static func manner(d: Dictionary) -> Array:
	return MANNER.map(func(k: String) -> Variant: return d.get(k, ""))


const LONE := Vector2(0.95, 1.1)  # размер, под который лепится простая модель: потом она тянется под своё окно


static var _wait: Dictionary = {}  # что сейчас лепит рабочий поток: вид -> кому отдать
var raw := false  # сетки ещё нет
var eager := false  # вместо неё пока простая модель: готова будет - перерисовать дом
var _due := Callable()


## Ждать поток нельзя: слепить сетки сейчас.
func mold_now() -> void:
	if raw and _due.is_valid():
		_due.call()


## Надеть сетки. Новый вид окна лепит рабочий поток: десяток миллисекунд посреди кадра - это рывок.
func _dress(p: Build.Piece, poly: PackedVector2Array, door: bool, off: Vector3, frame: MeshInstance3D, pane: MeshInstance3D) -> void:
	var key := _key(p, poly)
	if _made.has(key) or G.player == null or not G.player.active:
		var got := _pair(p, poly, door, off)
		frame.mesh = got[0]
		pane.mesh = got[1]
		return
	raw = true
	var give := func(got: Array) -> void:
		frame.mesh = got[0]
		pane.mesh = got[1]
		raw = false
		_due = Callable()
		if piece.data.has("paint"):
			tone()
		if eager:
			eager = false
			G.build.fresh(piece)
	_due = func() -> void: give.call(_pair(p, poly, door, off))
	if _wait.has(key):
		(_wait[key] as Array).append([get_instance_id(), give])
		return
	_wait[key] = [[get_instance_id(), give]]
	var data := p.data.duplicate(true)
	var item := p.item
	G.rush(func() -> void:
		var got := _mold(item, data, poly, door, off)
		(func() -> void:
			_made[key] = got
			for q: Array in _wait.get(key, []):
				if is_instance_id_valid(q[0]):
					(q[1] as Callable).call(got)
			_wait.erase(key)).call_deferred(), p.xf.origin if p.v == null else Vector3.INF)


static var _made: Dictionary = {}  # одинаковых окон и дверей в городе сотни: лепим каждый вид один раз


## Готовые сетки проёма: [рама, полотно или стекло].
static func _pair(p: Build.Piece, poly: PackedVector2Array, door: bool, off: Vector3) -> Array:
	var key := _key(p, poly)
	if not _made.has(key):
		if _made.size() > 400:
			_made.clear()
		_made[key] = _mold(p.item, p.data, poly, door, off)
	return _made[key]


static func _key(p: Build.Piece, poly: PackedVector2Array) -> int:
	return hash([p.item, poly, int(p.data.get("out", 0)), int(p.data.shut) % SHUT.size() if p.data.has("shut") else -1, float(p.data.get("thick", 0.42)), manner(p.data), bool(p.data.get("left", false))])


static func _mold(item: String, data: Dictionary, poly: PackedVector2Array, door: bool, off: Vector3) -> Array:
	# Рама: у прямого проёма - пухлый наличник, у кривого - планки по контуру.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := poly.size()
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	var plain := n == 4 and (hi - lo).x > 0.3
	for q in poly:
		plain = plain and minf(absf(q.x - lo.x), absf(q.x - hi.x)) < 0.03 and minf(absf(q.y - lo.y), absf(q.y - hi.y)) < 0.03
	var wood := Color(str(data.get("rim", "c27d45" if door else "f1e3c6")))
	if plain and Sashes.of(data):
		Sashes.casing(st, lo, hi, door, wood, data)
	elif plain:
		_casing(st, lo, hi, door, wood, int(data.get("out", 0)), SHUT[int(data.shut) % SHUT.size()] if data.has("shut") else Color(0, 0, 0, 0), float(data.get("thick", 0.42)))
	else:
		for i in n:
			_bar(st, poly[i], poly[(i + 1) % n], 0.075, 0.12, wood if i % 2 else wood * 0.94)
	if not door and not plain:
		# Переплёт кривого окна.
		_bar(st, Vector2(0, lo.y), Vector2(0, hi.y), 0.045, 0.06, wood * 0.9)
		if hi.y - lo.y > 0.6:
			_bar(st, Vector2(lo.x, 0), Vector2(hi.x, 0), 0.045, 0.06, wood * 0.9)
	var tri := Geometry2D.triangulate_polygon(poly)
	var pane := SurfaceTool.new()
	pane.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t := 0.05 if door else 0.012
	for s: float in [1.0, -1.0]:
		for i in range(0, tri.size(), 3):
			for k in 3:
				var v := poly[tri[i + (k if s < 0.0 else 2 - k)]]
				# Прозрачность вершины говорит шейдеру, где улица: оттуда днём стекло темнее, а из комнаты видно насквозь.
				var c := Color(Color("bfe0e4"), 1.0 if s == signf(float(data.get("out", 0))) else 0.0)
				if door:
					var pl := floori(v.x / 0.22)
					c = Color("a97848") if pl % 2 else Color("9a6d42")
				pane.set_color(c)
				pane.set_uv(Vector2.ZERO)
				pane.set_normal(Vector3(0, 0, s))
				pane.add_vertex(Vector3(v.x, v.y, s * t * 0.5) + off)
	if door and plain:
		pane = SurfaceTool.new()
		pane.begin(Mesh.PRIMITIVE_TRIANGLES)
		if Sashes.of(data):
			Sashes.leaf(pane, lo, hi, off, data)
		else:
			_leaf_of(pane, lo, hi, off, item == "shutter")
	elif door:
		_planks(pane, poly, off, t)
	var frame := _stepped(st)
	if plain:
		G.note(frame, "husk", [[0.0, _blocks(frame.get_faces())]])
	return [frame, _stepped(pane)]


## Наличник для снимка теней: вместо каждого пухлого бруска в 44 грани - ровный короб, а бруски тоньше точки карты не нужны вовсе.
static func _blocks(f: PackedVector3Array) -> PackedVector3Array:
	const ONE := 132  # точек в бруске, см. puff
	if f.size() % ONE != 0:
		return f
	var out := PackedVector3Array()
	for i in range(0, f.size(), ONE):
		var box := AABB(f[i], Vector3.ZERO)
		for k in range(1, ONE):
			box = box.expand(f[i + k])
		var dims := [box.size.x, box.size.y, box.size.z]
		dims.sort()
		if dims[0] < 0.08 and dims[1] < 0.08:
			continue
		for a in 3:
			var u := (a + 1) % 3
			var w := (a + 2) % 3
			for e in 2:
				var q := []
				for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var p := box.position
					p[a] += box.size[a] * e
					p[u] += box.size[u] * c.x
					p[w] += box.size[w] * c.y
					q.append(p)
				for k: int in ([0, 2, 1, 0, 3, 2] if e == 1 else [0, 1, 2, 0, 2, 3]):
					out.append(q[k])
	return out


## Сетка с упрощёнными ступенями: у города сотни окон, и вдали они обходятся десятком граней.
static func _stepped(st: SurfaceTool) -> Mesh:
	var a := st.commit_to_arrays()
	if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:
		return ArrayMesh.new()
	st.index()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	return Shaped.steps(im)


const SHUT: Array[Color] = [Color("4f8f8a"), Color("c94f3a"), Color("d9a83a"), Color("6d8f5a"), Color("4a6f9a")]


## Пухлый брусок: фаска по рёбрам, нормали расходятся от середины грани - свет обтекает его, как игрушку. kind - рисунок материала.
static func puff(st: SurfaceTool, t: Transform3D, size: Vector3, c: Color, kind := 0.0, bev := 0.035, k := 0.35) -> void:
	var h := size * 0.5
	var m := minf(bev, minf(h.x, minf(h.y, h.z)) * 0.6)
	var at := func(s: Vector3, a: int) -> Array:
		var e := h - Vector3.ONE * m
		e[a] = h[a]
		var n := s * k
		n[a] = s[a] * (1.0 + k)
		return [t * (s * e), (t.basis * n).normalized()]
	var put := func(q: Array) -> void:
		# Порядок обхода выбираем по нормали.
		var f: Vector3 = ((q[2][0] as Vector3) - (q[0][0] as Vector3)).cross((q[1][0] as Vector3) - (q[0][0] as Vector3))
		for i: int in ([0, 1, 2] if f.dot(q[0][1] + q[1][1] + q[2][1]) > 0.0 else [0, 2, 1]):
			st.set_color(c)
			st.set_uv(Vector2(kind, 0.0))
			st.set_normal(q[i][1])
			st.add_vertex(q[i][0])
	for a in 3:
		var u := (a + 1) % 3
		var w := (a + 2) % 3
		for s: float in [-1.0, 1.0]:
			var q := []
			for e: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var g := Vector3.ZERO
				g[a] = s
				g[u] = e[0]
				g[w] = e[1]
				q.append(at.call(g, a))
			put.call([q[0], q[1], q[2]])
			put.call([q[0], q[2], q[3]])
			# Фаска между гранями a и u вдоль w.
			for s2: float in [-1.0, 1.0]:
				var g0 := Vector3.ZERO
				g0[a] = s
				g0[u] = s2
				var g1 := g0
				g0[w] = -1.0
				g1[w] = 1.0
				put.call([at.call(g0, a), at.call(g1, a), at.call(g1, u)])
				put.call([at.call(g0, a), at.call(g1, u), at.call(g0, u)])
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var g := Vector3(x, y, z)
				put.call([at.call(g, 0), at.call(g, 1), at.call(g, 2)])


## Наличник: толстая светлая рама, подоконник, переплёт; у дома с окном на улицу - ставни. out - с какой стороны улица.
static func _casing(st: SurfaceTool, lo: Vector2, hi: Vector2, door: bool, c: Color, out: int, shut: Color, d := 0.42) -> void:
	var w := hi.x - lo.x
	var h := hi.y - lo.y
	var m := (lo + hi) * 0.5
	var b := 0.11 if not door else 0.13
	# d - глубина наличника: у сруба он толще бревна, иначе из него торчат круглые бока венцов.
	var side := float(out)
	var z := side * 0.02
	puff(st, Transform3D(Basis.IDENTITY, Vector3(m.x, hi.y + b * 0.30, z)), Vector3(w + b * 2.2, b * 1.15, d), c, 12.0)
	for s: float in [-1.0, 1.0]:
		puff(st, Transform3D(Basis.IDENTITY, Vector3(m.x + s * (w * 0.5 + b * 0.25), m.y, z)), Vector3(b, h + 0.02, d - 0.04), Color(c.r, c.g, c.b, 0.93), 18.0)
	if door:
		return
	puff(st, Transform3D(Basis.IDENTITY, Vector3(m.x, lo.y - b * 0.30, z + side * 0.04)), Vector3(w + b * 2.6, b, d + 0.08), c, 12.0)
	puff(st, Transform3D(Basis.IDENTITY, Vector3(m.x, m.y, 0)), Vector3(0.05, h, 0.07), c, 0.0, 0.02)
	if h > 0.5:
		puff(st, Transform3D(Basis.IDENTITY, Vector3(m.x, m.y + h * 0.10, 0)), Vector3(w, 0.05, 0.07), c, 0.0, 0.02)
	if out == 0 or shut.a < 0.5:
		return
	for s: float in [-1.0, 1.0]:
		var t := Transform3D(Basis(Vector3.UP, -s * side * 0.10), Vector3(m.x + s * (w * 0.5 + b + w * 0.25), m.y, side * 0.235))
		puff(st, t, Vector3(w * 0.48, h + 0.10, 0.06), shut, 18.0, 0.026)
		for y: float in [-0.28, 0.28]:
			puff(st, t * Transform3D(Basis.IDENTITY, Vector3(0, y * h, side * 0.035)), Vector3(w * 0.40, 0.07, 0.035), shut.darkened(0.12), 0.0, 0.015)


## Полотно двери или ставня: пухлые доски стоймя, две перекладины, ручка.
static func _leaf_of(st: SurfaceTool, lo: Vector2, hi: Vector2, off: Vector3, small: bool) -> void:
	var w := hi.x - lo.x
	var h := hi.y - lo.y
	var n := maxi(2, roundi(w / 0.25))
	for i in n:
		var c := Color("d08a4c") if i % 3 == 0 else Color("c98046") if i % 3 == 1 else Color("d6945a")
		puff(st, Transform3D(Basis.IDENTITY, Vector3(lo.x + (i + 0.5) * w / n, (lo.y + hi.y) * 0.5, 0) + off), Vector3(w / n - 0.008, h - 0.02, 0.075), c, 18.0, 0.026)
	for y: float in [0.20, 0.80]:
		for s: float in [-1.0, 1.0]:
			puff(st, Transform3D(Basis.IDENTITY, Vector3((lo.x + hi.x) * 0.5, lerpf(lo.y, hi.y, y), s * 0.050) + off), Vector3(w - 0.06, 0.14 if not small else 0.08, 0.05), Color("a9683a"), 12.0, 0.022)
	if not small:
		for s: float in [-1.0, 1.0]:
			puff(st, Transform3D(Basis.IDENTITY, Vector3(hi.x - 0.14, lerpf(lo.y, hi.y, 0.48), s * 0.075) + off), Vector3(0.075, 0.075, 0.075), Color("e0b13e"), 16.0, 0.03, 0.6)


static func _bar(st: SurfaceTool, a: Vector2, b: Vector2, w: float, d: float, c: Color) -> void:
	c.a = 1.0
	var u := (b - a).normalized()
	var v := Vector2(-u.y, u.x) * w * 0.5
	a -= u * w * 0.3
	b += u * w * 0.3
	var q := [a - v, b - v, b + v, a + v]
	var z := d * 0.5
	var quad := func(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, k: float) -> void:
		var nn := (p2 - p0).cross(p1 - p0).normalized()
		for x: Vector3 in [p0, p1, p2, p0, p2, p3]:
			st.set_color(c * k)
			st.set_uv(Vector2.ZERO)
			st.set_normal(nn)
			st.add_vertex(x)
	var f := func(i: int, zz: float) -> Vector3: return Vector3(q[i].x, q[i].y, zz)
	quad.call(f.call(0, z), f.call(3, z), f.call(2, z), f.call(1, z), 1.0)
	quad.call(f.call(1, -z), f.call(2, -z), f.call(3, -z), f.call(0, -z), 1.0)
	for i in 4:
		var j := (i + 1) % 4
		quad.call(f.call(i, -z), f.call(i, z), f.call(j, z), f.call(j, -z), 1.12)


static func _planks(st: SurfaceTool, poly: PackedVector2Array, off: Vector3, t: float) -> void:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	for y: float in [lerpf(lo.y, hi.y, 0.22), lerpf(lo.y, hi.y, 0.78)]:
		var a := Vector2(lo.x + 0.10, y)
		var b := Vector2(hi.x - 0.10, y)
		_bar3(st, a, b, 0.10, t + 0.05, Color("7e5638"), off)
	_bar3(st, Vector2(hi.x - 0.13, lerpf(lo.y, hi.y, 0.42)), Vector2(hi.x - 0.13, lerpf(lo.y, hi.y, 0.54)), 0.04, t + 0.13, Color("6e7176"), off)


static func _bar3(st: SurfaceTool, a: Vector2, b: Vector2, w: float, d: float, c: Color, off: Vector3) -> void:
	_bar(st, a + Vector2(off.x, off.y), b + Vector2(off.x, off.y), w, d, c)


## Тяжёлое в проёме: створка в него упирается.
func jammed() -> LooseItem:
	var s := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(piece.size.x * 0.86, piece.size.y * 0.94, 0.12)
	s.shape = box
	s.transform = Transform3D(global_basis.orthonormalized(), piece.xf.origin)
	s.collision_mask = G.LAYER_LOOSE
	for h in get_world_3d().direct_space_state.intersect_shape(s, 6):
		var q := h.collider as LooseItem
		if q and (q.size().x > 1.2 or Items.weight(q.st) > 9.0):
			return q
	return null


## Открыть или закрыть. false - закрыть не дало то, что лежит в проёме.
func toggle(alone := false) -> bool:
	if piece.item != "window" and piece.data.get("open", false) and not alone and jammed():
		G.snd.at("place_wood", global_position, -4.0)
		return false
	piece.data.open = not piece.data.get("open", false)
	if piece.data.has("pair") and not alone:
		# Двустворчатая дверь распахивается вся.
		for id in G.build.structure.near(piece.xf.origin, piece.size.x * 1.3):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q != piece and q.data.has("pair") and q.node is Fitted and absf(q.xf.origin.y - piece.xf.origin.y) < 0.1 and bool(q.data.get("open", false)) != bool(piece.data.open):
				(q.node as Fitted).toggle(true)
	if lean:
		G.build.fresh(piece)
	G.snd.at("door_open" if piece.data.open else "door_close", global_position)
	return true


func _process(dt: float) -> void:
	if piece.item == "window":
		set_process(false)
		return
	var want := 1.7 if piece.data.get("open", false) else 0.0
	if absf(_angle - want) > 0.001:
		_angle = move_toward(_angle, want, dt * 4.0)
		_leaf.rotation.y = _angle * _swing
