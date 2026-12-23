class_name Horizon
extends Node3D
## То, что видно у края земли: рощи силуэтами и деревни с дымом из труб, ночью - огоньки в окнах.

const TILE := 256.0
const FAR_VILLAGE := 900.0

var _woods: Dictionary = {}  # Vector2i -> узел
var _wait: Dictionary = {}
var _homes: Dictionary = {}  # деревня -> {node, spots, mm, lights}
var _t := 0.0


func _process(dt: float) -> void:
	if G.world == null or G.player == null or not visible:
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	var p := G.player.global_position
	_woods_around(p)
	_villages(p)


func _woods_around(p: Vector3) -> void:
	var c := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	var r: int = [2, 3, 3][clampi(G.opt.get("quality", 1), 0, 2)]
	for k: Vector2i in _woods.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > r:
			_woods[k].queue_free()
			_woods.erase(k)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var k := c + Vector2i(dx, dz)
			if not _woods.has(k) and not _wait.has(k):
				_wait[k] = true
				var w := G.world
				G.job(func() -> void: _done.call_deferred(k, w.groves(k.x, k.y, TILE)))
	# Там, где уже стоят настоящие деревья, силуэты не нужны.
	var fc := Vector2i(floori(p.x / Flora.FAR), floori(p.z / Flora.FAR))
	var n := Flora.far_rings()
	for dx: int in [-n, n]:
		for dz: int in [-n, n]:
			if not G.flora._far.has(fc + Vector2i(dx, dz)):
				return
	G.mat("multi:horizon").set_shader_parameter("hole", Vector4(fc.x - n, fc.y - n, fc.x + n + 1, fc.y + n + 1) * Flora.FAR)


func _done(k: Vector2i, b: PackedFloat32Array) -> void:
	_wait.erase(k)
	if G.world == null or _woods.has(k):
		return
	var root := Node3D.new()
	add_child(root)
	_woods[k] = root
	var groups := {}
	for i in b.size() / 6:
		var o := i * 6
		var g := int(b[o + 5])
		if not groups.has(g):
			groups[g] = []
		(groups[g] as Array).append(Transform3D(Basis(Vector3.UP, b[o + 4]).scaled(Vector3.ONE * b[o + 3]), Vector3(b[o], b[o + 1] - 0.4, b[o + 2])))
	for g: int in groups:
		root.add_child(_many("grove%d" % g, groups[g], G.mat("multi:horizon")))


func _many(mesh: String, list: Array, m: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = G.mesh(mesh)
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = m
	Shade.cast(n, false)
	return n


## Одна деревня за раз: чья очередь - ту и сверяем.
func _villages(p: Vector3) -> void:
	var near := {}
	for v: Dictionary in G.folk.around(p, 2):
		if G.flat(v.p).distance_to(G.flat(p)) < FAR_VILLAGE:
			near[v.id] = v
	for id: String in _homes.keys():
		if not near.has(id):
			_homes[id].node.queue_free()
			_homes.erase(id)
	for id: String in near:
		var v: Dictionary = near[id]
		if not _homes.has(id) or _homes[id].n != (v.plots as Array).size():
			if _homes.has(id):
				_homes[id].node.queue_free()
			_homes[id] = _settle(v)
		var h: Dictionary = _homes[id]
		# Как только рядом поднялись настоящие стены, силуэт уступает им место.
		var seen := false
		for i in (h.spots as Array).size():
			var s: Transform3D = h.spots[i]
			var on := not G.build.shown(s.origin + Vector3(0, 1.0, 0))
			seen = seen or on
			(h.mm as MultiMesh).set_instance_transform(i, s if on else Transform3D(Basis().scaled(Vector3.ZERO), s.origin))
		h.node.visible = seen
		h.smoke.visible = v.style != "tent" or G.sky.is_night()
		h.lights.visible = G.sky.night > 0.45


func _settle(v: Dictionary) -> Dictionary:
	var spots: Array = []
	for i in mini((v.plots as Array).size(), (v.done as Array).size()):
		if v.done[i] in ["house", "rich", "craft", "smith"] and v.plots[i] is Array:
			spots.append(G.vec(v.plots[i]))
	if spots.is_empty():
		# Сюда ещё никто не доходил: дворы стоят вокруг костра.
		for i in 5:
			var a := float(v.a0) + i * 1.2566
			var q: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * (13.0 + 2.5 * (i % 3))
			q.y = G.world.height(q.x, q.z)
			spots.append(q)
	var list: Array = []
	var lamps: Array = []
	var puffs: Array = []
	for i in spots.size():
		var to: Vector3 = v.p - spots[i]
		var b := Basis(Vector3.UP, atan2(-to.x, -to.z))
		var k := 0.8 if v.style == "tent" else 1.0
		list.append(Transform3D(b.scaled(Vector3(k, k, k)), spots[i]))
		for s: float in [-1.0, 1.0]:
			lamps.append(Transform3D(b, spots[i] + b * Vector3(1.2 * s, 1.6, -2.3 * s)))
		if i % 2 == 0:
			puffs.append(Transform3D(Basis(Vector3.UP, i * 1.0), spots[i]))
	var root := Node3D.new()
	add_child(root)
	var walls := _many("hamlet", list, G.mat("multi:hamlet"))
	root.add_child(walls)
	var smoke := _many("hamlet_smoke", puffs, G.mat("multi:hamlet"))
	root.add_child(smoke)
	var lights := _many("hamlet", lamps, Fx._flat(Color("ffc86a"), 1.0))
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.9, 0.2)
	lights.multimesh.mesh = box
	root.add_child(lights)
	return {"node": root, "spots": list, "mm": walls.multimesh, "smoke": smoke, "lights": lights, "n": (v.plots as Array).size()}
