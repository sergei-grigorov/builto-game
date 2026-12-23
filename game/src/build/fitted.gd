class_name Fitted
extends Node3D
## Окно, ставни или дверь точно по форме проёма, даже если он кривой.

var piece: Build.Piece
var _leaf: Node3D
var _body: StaticBody3D
var _angle := 0.0


## Краска ложится на раму и полотно.
func tone() -> void:
	for n: Node in find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.material_override == G.mat("solid"):
			m.set_instance_shader_parameter("tint", Paint.over(Color(str(piece.data.paint)), m.mesh, "door") if piece.data.has("paint") else Color.WHITE)


func setup(p: Build.Piece) -> void:
	piece = p
	if p.data.has("paint"):
		tone.call_deferred()
	transform = p.xf
	var poly := PackedVector2Array()
	for q: Array in p.data.poly:
		poly.append(Vector2(q[0], q[1]))
	var door := p.item != "window"
	var hinge := 0.0
	for q in poly:
		hinge = minf(hinge, q.x)
	_leaf = Node3D.new()
	_leaf.position.x = hinge if door else 0.0
	add_child(_leaf)
	var off := Vector3(-_leaf.position.x, 0, 0)
	# Рама по контуру.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := poly.size()
	var wood := Color("b98a58")
	for i in n:
		_bar(st, poly[i], poly[(i + 1) % n], 0.075, 0.12, wood if i % 2 else wood * 0.94)
	var frame := MeshInstance3D.new()
	Shade.cast(frame, true)
	if not door:
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for q in poly:
			lo = lo.min(q)
			hi = hi.max(q)
		# Переплёт.
		_bar(st, Vector2(0, lo.y), Vector2(0, hi.y), 0.045, 0.06, wood * 0.9)
		if hi.y - lo.y > 0.6:
			_bar(st, Vector2(lo.x, 0), Vector2(hi.x, 0), 0.045, 0.06, wood * 0.9)
	frame.mesh = st.commit()
	frame.material_override = G.mat("solid")
	add_child(frame)
	var tri := Geometry2D.triangulate_polygon(poly)
	var pane := SurfaceTool.new()
	pane.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t := 0.05 if door else 0.012
	for s: float in [1.0, -1.0]:
		for i in range(0, tri.size(), 3):
			for k in 3:
				var v := poly[tri[i + (k if s < 0.0 else 2 - k)]]
				var c := Color("bfe0e4")
				if door:
					var pl := floori(v.x / 0.22)
					c = Color("a97848") if pl % 2 else Color("9a6d42")
				pane.set_color(c)
				pane.set_uv(Vector2.ZERO)
				pane.set_normal(Vector3(0, 0, s))
				pane.add_vertex(Vector3(v.x, v.y, s * t * 0.5) + off)
	if door:
		_planks(pane, poly, off, t)
	var mi := MeshInstance3D.new()
	mi.mesh = pane.commit()
	if door:
		mi.material_override = G.mat("solid")
		Shade.cast(mi, true)
	else:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.75, 0.90, 0.93, 0.28)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		Shade.cast(mi, false)
	_leaf.add_child(mi)
	_body = StaticBody3D.new()
	_body.collision_layer = G.LAYER_BUILD
	_body.collision_mask = 0
	_body.set_meta("pid", p.id)
	var cs := CollisionShape3D.new()
	var cv := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for q in poly:
		pts.append(Vector3(q.x, q.y, 0.04) + off)
		pts.append(Vector3(q.x, q.y, -0.04) + off)
	cv.points = pts
	cs.shape = cv
	_body.add_child(cs)
	_leaf.add_child(_body)
	if p.data.get("open", false):
		_angle = 1.7
		_leaf.rotation.y = _angle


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


func toggle() -> void:
	piece.data.open = not piece.data.get("open", false)
	G.snd.at("door_open" if piece.data.open else "door_close", global_position)


func _process(dt: float) -> void:
	if piece.item == "window":
		set_process(false)
		return
	var want := 1.7 if piece.data.get("open", false) else 0.0
	if absf(_angle - want) > 0.001:
		_angle = move_toward(_angle, want, dt * 4.0)
		_leaf.rotation.y = _angle
