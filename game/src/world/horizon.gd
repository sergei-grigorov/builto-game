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


var _line: Array[String] = []  # деревни, до которых в этом обходе ещё не дошло
var _house := 0  # и до какого дома в последней из них
var _stage := 0


## Раз в полсекунды обойти всё вдали. Рощи, их сетка, список деревень и каждая деревня - свой кадр: разом это выходило дольше всего
## остального кадра.
func _process(dt: float) -> void:
	if G.world == null or G.player == null or not visible:
		return
	_t -= dt
	var p := G.player.global_position
	if not _line.is_empty():
		var id: String = _line[-1]
		if _homes.has(id):
			var c := Laps.open()
			_house = _heed(id, p, _house, Time.get_ticks_usec() + G.us(1500))
			c = Laps.cut(&"даль: дома на виду", c)
			if _house > 0:
				return  # дворов у города сотня: остальные - в следующем кадре
			_match(id, p)
			Laps.shut(&"даль: модель или детали", c)
		_house = 0
		_line.pop_back()
		return
	if _t > 0.0:
		return
	if not G.player.active:
		_stage = 0  # за дощечкой загрузки - всё сразу
		_step(p)
		_step(p)
	_step(p)


func _step(p: Vector3) -> void:
	var c := Laps.open()
	match _stage:
		0:
			if not G.build.turned.is_connected(_turned):
				G.build.turned.connect(_turned)
			_woods_around(p)
			Laps.shut(&"даль: рощи", c)
		1:
			_field.flush(_woods, self, p, 0.5)
			Laps.shut(&"даль: сетка рощ", c)
		_:
			_villages(p)
			Laps.shut(&"даль: деревни", c)
	_stage = (_stage + 1) % 3
	if _stage == 0:
		_t = 0.5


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
	var since := Laps.open()
	_plant(k, b)
	Laps.shut(&"сдача: рощи вдали", since)


func _plant(k: Vector2i, b: PackedFloat32Array) -> void:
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


## Какие деревни вдали есть. Дома в них сверяют следом, по деревне за кадр.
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
			var had: Dictionary = _homes.get(id, {})
			_homes[id] = _settle(v)
			if not had.is_empty():
				had.node.queue_free()
				for i in (had.names as Array).size():
					var j: int = _homes[id].names.find(had.names[i])
					if j < 0:
						G.build.unguard(had.names[i])
						_whose.erase(had.names[i])
					else:
						_homes[id].casts[j] = had.casts[i]  # вырос соседний двор, а не этот
				_heed(id, p)  # прежние модели уже убраны: новые - в этом же кадре
				_match(id, p)
	_line.assign(near.keys())
	if not G.player.active:
		# За дощечкой загрузки ждать нечего.
		for id: String in _line:
			_heed(id, p)
			_match(id, p)
		_line.clear()


const HEED := SHAPE  # ближе следим, на каких участках стоят детали дома: просыпаются они метрах в восьмидесяти
const STILL := 40.0  # дом, который ломают или чинят у нас на глазах, лепим заново, когда отойдём


## Какие участки занимает каждый дом: по ним Build меняет его с моделью целиком. Возвращает, с какого дома продолжить: 0 - все.
func _heed(id: String, p: Vector3, from := 0, until := 0) -> int:
	var h: Dictionary = _homes[id]
	var one := false
	for i in range(from, (h.spots as Array).size()):
		if until > 0 and i > from and Time.get_ticks_usec() > until:
			return i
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
		var cast: Dictionary = h.casts[i]
		var fresh: bool = n != h.walls[i]
		if fresh or h.late.has(i):
			h.walls[i] = n
			var keys := G.build.holds(f, s, tall)
			# Дом только что построен рядом, модели у него ещё нет: беречь под неё место незачем, иначе и деталей не покажут, и модели нет.
			# Показан он пока частью - тоже ждём: модель легла бы поверх показанных стен.
			var may: bool = G.build.opened(h.names[i]) >= 0 or not cast.is_empty() or h.books[i] != "" or d > FLAT or keys.all(G.build._seen)
			if may and G.build.guard(h.names[i], keys, d > FLAT):
				h.late.erase(i)
			else:
				h.late[i] = not keys.is_empty()
		if int(cast.get("n", -1)) != n and (d > STILL or cast.is_empty()) and (G.build.opened(h.names[i]) >= 0 or h.late.get(i, false)) and not one and not _rising(h.v, h.spots[i]):
			_cast(id, h, i, n, f, s, tall)
			one = true  # перебор деталей: по дому за обход
	return 0


## Этот дом сейчас и кладут.
static func _rising(v: Dictionary, at: Vector3) -> bool:
	return not (v.get("queue", []) as Array).is_empty() and v.get("site") is Vector3 and G.flat(v.site).distance_to(G.flat(at)) < 4.0


## Издали дом - тот самый, что стоит на этом месте: слеплен из его же деталей, с цоколем, сваями и навесом. По роду постройки его не угадать:
## кузница выходила срубом, а изба на склоне висела в воздухе. Лепит рабочий поток, по одному за раз.
func _cast(id: String, h: Dictionary, i: int, n: int, f: Transform3D, s: Vector2, tall: float) -> void:
	if Quarter._cooking != "":
		return
	var list := G.build.likeness(f, s, tall)
	var sum := hash(list)
	if not list.is_empty() and int(h.casts[i].get("sum", 0)) == sum:
		h.casts[i].n = n  # менялось у соседей
		return
	if list.is_empty() or not Quarter._ready_for(list):
		return
	Quarter._cooking = "yard"
	G.job(func() -> void:
		var m := Quarter.bake(list, false, Vector2.ZERO, false, true)
		Quarter.cook_over.call_deferred()  # отдельно: из мира могли выйти, пока лепили
		(func() -> void:
			if G.player == null or not is_inside_tree():
				return
			var since := Laps.open()
			h.casts[i] = {"n": n, "sum": sum, "mesh": Quarter._painted(m), "at": f}
			h.key = -1
			if _homes.has(id) and is_same(_homes[id], h):
				_match(id, G.player.global_position)
			Laps.shut(&"сдача: двор вдали", since)).call_deferred(), false, f.origin)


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
			if open == 0 and d < FLAT and h.books[i] == "" and (h.casts[i] as Dictionary).is_empty():
				continue  # картинка чужого дома вблизи хуже, чем миг без него
			seen.append(i)
			# Дом не должен меняться на другой: что стоит там на самом деле, то и видно издали.
			if d < SHAPE and (not (h.casts[i] as Dictionary).is_empty() or h.books[i] != "" and Quarter.cook(h.books[i])):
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
			var cast: Dictionary = h.casts[i]
			m.mesh = Quarter.model(h.books[i])[1] if cast.is_empty() else cast.mesh
			m.material_override = Quarter._coat(m.mesh)
			m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			Shade.cast(m, false)
			h.node.add_child(m)
			m.set_meta("spot", at)
			if cast.is_empty():
				var s: Vector2 = G.folk._slope(at, 3.4)
				m.global_transform = Transform3D(_stand(v, at).basis, Vector3(at.x, (s.x + s.y) * 0.5 if Quarter.bare(h.books[i]) else s.y + 0.16, at.z))
			else:
				m.global_transform = cast.at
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


## Модель дома, что стоит в этом месте: [сетка, где], пусто - её здесь нет. Для проверок.
func model_at(p: Vector3) -> Array:
	for id: String in _homes:
		for n: Node in _homes[id].node.get_children():
			if n.has_meta("spot") and not n.is_queued_for_deletion() and G.flat((n.get_meta("spot") as Vector3) - p).length() < 5.5:
				return [(n as MeshInstance3D).mesh, (n as MeshInstance3D).global_transform]
	return []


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
	var casts: Array[Dictionary] = []  # дом из своих же деталей: {n, mesh, at}, см. _cast
	for at: Vector3 in spots:
		names.append("%s:%d,%d" % [v.id, roundi(at.x), roundi(at.z)])
		walls.append(-1)
		casts.append({})
		_whose[names[-1]] = v.id
	return {"v": v, "node": root, "spots": spots, "books": books, "names": names, "walls": walls, "late": {}, "casts": casts, "seen": PackedFloat32Array(), "key": -1, "n": _known(v)}
