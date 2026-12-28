class_name Horizon
extends Node3D
## То, что видно у края земли: рощи силуэтами и деревни с дымом из труб, ночью - огоньки в окнах.

const TILE := 256.0
const FAR_VILLAGE := 900.0
const SHAPE := 300.0  # ближе вместо картинки стоит модель того самого дома, что там построен
const FLAT := 95.0  # ближе картинка дома стоит, только если он построен и ещё не нарисован

var _woods: Dictionary = {}  # Vector2i -> числа картинок
var _field := Scape.Field.new("groves", TILE)
var _wait: Dictionary = {}
var _homes: Dictionary = {}  # деревня -> {node, spots, mm, lights}
var _t := 0.0
var _whose: Dictionary = {}  # дом, см. Build.guard -> деревня


## Дом целиком стал деталями или целиком спрятался: картинка меняется в этом же кадре.
func _turned(names: Array, _on: bool) -> void:
	var ids := {}
	for house: String in names:
		if _homes.has(_whose.get(house, "")):
			ids[_whose[house]] = true
	for id: String in ids:
		_match(id, G.player.global_position)


func _process(dt: float) -> void:
	if G.world == null or G.player == null or not visible:
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	if not G.build.turned.is_connected(_turned):
		G.build.turned.connect(_turned)
	var p := G.player.global_position
	_woods_around(p)
	_field.flush(_woods, self, p, 0.5)
	_villages(p)


func _woods_around(p: Vector3) -> void:
	var c := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	var r: int = [2, 3, 3][clampi(G.opt.get("quality", 1), 0, 2)]
	for k: Vector2i in _woods.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > r:
			_woods.erase(k)
			_field.touch()
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var k := c + Vector2i(dx, dz)
			if not _woods.has(k) and not _wait.has(k):
				_wait[k] = true
				var w := G.world
				G.job(func() -> void: _done.call_deferred(k, w.groves(k.x, k.y, TILE)), false, Vector3((k.x + 0.5) * TILE, 0, (k.y + 0.5) * TILE))
	# Там, где уже стоят настоящие деревья, силуэты не нужны.
	if G.flora.field._late:
		return
	var fc := Vector2i(floori(p.x / Flora.FAR), floori(p.z / Flora.FAR))
	var n := Flora.far_rings()
	for dx: int in [-n, n]:
		for dz: int in [-n, n]:
			if not G.flora._far.has(fc + Vector2i(dx, dz)):
				return
	Scape.mat("groves").set_shader_parameter("hole", Vector4(fc.x - n, fc.y - n, fc.x + n + 1, fc.y + n + 1) * Flora.FAR)


func _done(k: Vector2i, b: PackedFloat32Array) -> void:
	_wait.erase(k)
	if G.world == null or _woods.has(k):
		return
	var out := PackedFloat32Array()
	Scape._load()
	for i in b.size() / 6:
		var o := i * 6
		var p := Vector3(b[o], b[o + 1] - 0.4, b[o + 2])
		var g := int(b[o + 5])
		var rnd := fmod(b[o + 4], 1.0)
		if g == 3:
			Scape.push(out, "oak0" if rnd < 0.6 else "birch0", p, b[o + 3], rnd, Scape.LEAF)
		else:
			# Сплошной лес - полоса из десятка деревьев, вперемешку с лиственными и хвойными.
			Scape.push(out, ["grove0" if rnd < 0.7 else "grove3", "grove1", "grove2"][g], p, b[o + 3], rnd, Scape.CONIFER if g > 0 else Scape.LEAF)
	_woods[k] = out
	_field.touch()


## Одна деревня за раз: чья очередь - ту и сверяем.
func _villages(p: Vector3) -> void:
	var near := {}
	for v: Dictionary in G.folk.around(p, 2, true, true):
		if G.flat(v.p).distance_to(G.flat(p)) < FAR_VILLAGE:
			near[v.id] = v
	for id: String in _homes.keys():
		if not near.has(id):
			_homes[id].node.queue_free()
			for house: String in _homes[id].names:
				G.build.unguard(house)
				_whose.erase(house)
			_homes.erase(id)
	for id: String in near:
		var v: Dictionary = near[id]
		if not _homes.has(id) or _homes[id].n != _known(v):
			if _homes.has(id):
				_homes[id].node.queue_free()
			_homes[id] = _settle(v)
		_heed(id, p)
		_match(id, p)


const HEED := 150.0  # ближе следим, на каких участках стоят детали дома: просыпаются они метрах в восьмидесяти


## Какие участки занимает каждый дом: по ним Build меняет его с моделью целиком.
func _heed(id: String, p: Vector3) -> void:
	var h: Dictionary = _homes[id]
	for i in (h.spots as Array).size():
		var d := G.flat(h.spots[i]).distance_to(G.flat(p))
		if d > HEED:
			if d > HEED * 1.7 and h.walls[i] >= 0:
				h.walls[i] = -1
				G.build.unguard(h.names[i])
			continue
		var f := _stand(h.v, h.spots[i])
		var s: Vector2 = Quarter.size_of(h.books[i]) if h.books[i] != "" else Vector2(8, 8)
		var tall := Quarter.tall_of(h.books[i]) if h.books[i] != "" else 8.0
		var n := G.build.stir_of(f, s, tall)
		if n != h.walls[i]:
			h.walls[i] = n
			G.build.guard(h.names[i], G.build.holds(f, s, tall))


static func _stand(v: Dictionary, at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(at.x - v.p.x, at.z - v.p.z)), at)


## Дом виден либо моделью, либо деталями. Где ещё ничего не построено, модель стоит только издали.
func _match(id: String, p: Vector3) -> void:
	var h: Dictionary = _homes[id]
	var seen := PackedFloat32Array()
	var solid := {}
	for i in (h.spots as Array).size():
		var d := G.flat(h.spots[i]).distance_to(G.flat(p))
		var open := G.build.opened(h.names[i])
		if open == 0 or open < 0 and d > FLAT:
			seen.append(i)
			# Дом не должен меняться на другой: что стоит там на самом деле, то и видно издали.
			if d < SHAPE and h.books[i] != "" and Quarter.cook(h.books[i]):
				solid[i] = true
	var key := hash([seen, solid.keys(), G.sky.night > 0.45])
	if key != h.key:
		h.key = key
		h.seen = seen
		_draw(h.v, h, seen, solid)


func _draw(v: Dictionary, h: Dictionary, seen: PackedFloat32Array, solid: Dictionary) -> void:
	for n: Node in h.node.get_children():
		n.queue_free()
	if seen.is_empty():
		return
	var b := PackedFloat32Array()
	var lamps: Array = []
	var pic: String = {"wood": "home0", "stone": "home1", "adobe": "home2", "stilt": "home3", "tent": "home3"}[v.style]
	for q in seen:
		var i := int(q)
		var at: Vector3 = h.spots[i]
		if solid.has(i):
			var m := MeshInstance3D.new()
			m.mesh = Quarter.model(h.books[i])[1]
			m.material_override = Quarter._coat(m.mesh)
			m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			Shade.cast(m, false)
			h.node.add_child(m)
			var s: Vector2 = G.folk._slope(at, 3.4)
			m.global_transform = Transform3D(_stand(v, at).basis, Vector3(at.x, (s.x + s.y) * 0.5 if Quarter.bare(h.books[i]) else s.y + 0.16, at.z))
		else:
			Scape.push(b, pic, at - Vector3(0, 0.3, 0), 0.8 if v.style == "tent" else 1.0, fmod(i * 0.37, 1.0), Scape.HOME)
		if i % 2 == 0 and v.style != "adobe" and not v.has("empty"):
			Scape.push(b, "smoke", at + Vector3(0.5, 4.2, 0), 1.0, fmod(i * 0.37, 1.0), Scape.SMOKE)
		for s: float in [-1.3, 1.5]:
			lamps.append(Transform3D(Basis(), at + Vector3(s, 1.5, s)))
	if not b.is_empty():
		h.node.add_child(Scape.node(b, "homes"))
	if G.sky.night > 0.45 and not v.has("empty"):
		var lights := G.many()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var box := BoxMesh.new()
		box.size = Vector3(0.7, 0.8, 0.7)
		mm.mesh = box
		mm.instance_count = lamps.size()
		for i in lamps.size():
			mm.set_instance_transform(i, lamps[i])
		lights.multimesh = mm
		lights.material_override = Fx._flat(Color("ffc86a"), 1.0)
		Shade.cast(lights, false)
		h.node.add_child(lights)


static func _known(v: Dictionary) -> int:
	return (v.plots as Array).size() * 1000 + (v.get("sited", []) as Array).size()


func _settle(v: Dictionary) -> Dictionary:
	var spots: Array = []
	var books: Array[String] = []  # какой дом на этом месте, пусто - известен только уклад
	# Что уже построено, а дальше - места, выбранные заранее (Folk._foresee): пока деревня поднимается, ни один дом не сдвинется.
	var sited: Array = v.get("sited", [])
	for i in maxi(mini((v.plots as Array).size(), (v.done as Array).size()), sited.size()):
		var k := ""
		var at := Vector3.INF
		if i < (v.plots as Array).size() and i < (v.done as Array).size():
			k = v.done[i]
			at = G.vec(v.plots[i]) if v.plots[i] is Array else Vector3.INF
		elif i < sited.size() and not (sited[i] as Array).is_empty():
			k = sited[i][0]
			at = G.vec(sited[i][1])
		if k in ["house", "rich", "craft", "smith", "barrack", "tall", "tower3", "manor", "barn"] and at != Vector3.INF and G.flat(at - (v.p as Vector3)).length() > 1.0:
			spots.append(at)
			books.append(Houses.yard(v, k, i))
	if spots.is_empty():
		# Сюда ещё никто не доходил: дворы стоят вокруг костра.
		for i in 5:
			var a := float(v.a0) + i * 1.2566
			var q: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * (13.0 + 2.5 * (i % 3))
			q.y = G.world.height(q.x, q.z)
			spots.append(q)
			books.append("")
	var root := Node3D.new()
	add_child(root)
	var names: Array[String] = []
	var walls: Array[int] = []
	for at: Vector3 in spots:
		names.append("%s:%d,%d" % [v.id, roundi(at.x), roundi(at.z)])
		walls.append(-1)
		_whose[names[-1]] = v.id
	return {"v": v, "node": root, "spots": spots, "books": books, "names": names, "walls": walls, "seen": PackedFloat32Array(), "key": -1, "n": _known(v)}
