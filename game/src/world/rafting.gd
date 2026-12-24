class_name Rafting
## Сплав: до девяти брёвен, связанных верёвкой, плывут плотом. Игрок тянет связку за собой, жители гонят её стоя.

const MOST := 9


## Связать брёвна рядом с этим: одно - основа, остальные подтягиваются к нему.
static func near(b: LooseItem) -> Array[LooseItem]:
	var out: Array[LooseItem] = [b]
	for c: Node in G.loose.get_children():
		var q := c as LooseItem
		if q and q != b and not q.is_queued_for_deletion() and Heap.kind_of(q.st.id) == "wood" and out.size() < MOST and q.global_position.distance_to(b.global_position) < 6.0:
			out.append(q)
	return out


static func tie(b: LooseItem) -> void:
	var all := near(b)
	if all.size() < 2:
		return
	var logs := []
	var kg := 0.0
	var c := Vector3.ZERO
	for q in all:
		logs.append(q.st.duplicate())
		kg += q.mass
		c += q.global_position / all.size()
		if q != b:
			q.queue_free()
	var x := b.global_basis.x * Vector3(1, 0, 1)
	x = x.normalized() if x.length() > 0.2 else Vector3.RIGHT
	b.queue_free()
	var l := G.water.level(c)
	var y := maxf(c.y, l) if l > -900.0 else c.y
	var r := G.loose.spawn({"id": "lograft", "n": 1, "logs": logs, "mass": kg}, Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3(c.x, y + 0.15, c.z)), Vector3.ZERO)
	r.wake()
	G.snd.any("creak", 3, c, -4.0)


static func untie(r: LooseItem) -> void:
	var logs: Array = r.st.logs
	for i in logs.size():
		var z := (i - (logs.size() - 1) * 0.5) * 0.36
		var q := G.loose.spawn(logs[i], r.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.02, z)), Vector3(0, 0.2, 0))
		q.wake()
	r.queue_free()
	G.player.bag.gain({"id": "rope", "n": 1}, r.global_position)


## Залезть на связку: брёвна становятся плотом, на нём стоят и гребут веслом или толкаются шестом.
static func board(r: LooseItem) -> Vehicle:
	var logs: Array = r.st.logs
	var out := []
	for i in logs.size():
		var st: Dictionary = logs[i]
		var part: Dictionary = Items.get_def(st.id).part
		var s := Vector3(float(st.get("l", part.size.x)), part.size.y, part.size.z)
		out.append([st.id, G.xf_arr(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3((i - (logs.size() - 1) * 0.5) * 0.33, 0, 0))), G.arr(s), {"nail": true, "raft": st.duplicate()}, 200.0])
	var t := Transform3D(Basis(Vector3.UP, r.global_rotation.y - PI * 0.5), r.global_position)
	if r.towed:
		r.let_go()
	r.queue_free()
	Vehicle.restore({"xf": G.xf_arr(t), "parts": out, "water": 0.0, "moored": false, "sunk": false, "on": []})
	var v := G.game.vehicles.get_child(-1) as Vehicle
	v.freeze = false
	G.player.global_position = t.origin + Vector3(0, 0.35, 0)
	G.player.velocity = Vector3.ZERO
	G.player.reset_physics_interpolation()
	G.snd.any("splash", 3, t.origin, -6.0)
	return v


## Плот снова становится связкой: её можно тянуть и развязать.
static func loosen(v: Vehicle) -> void:
	var logs := []
	var kg := 0.0
	for p in v.parts:
		if p.data.has("raft"):
			logs.append(p.data.raft)
			kg += Items.weight(p.data.raft)
	var t := v.global_transform
	v.lost = true
	v.queue_free()
	var r := G.loose.spawn({"id": "lograft", "n": 1, "logs": logs, "mass": kg}, t * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.05, 0)), Vector3.ZERO)
	r.wake()


static func size_of(st: Dictionary) -> Vector3:
	var l := 1.0
	for q: Dictionary in st.logs:
		l = maxf(l, Items.get_def(q.id).part.size.x if not q.has("l") else float(q.l))
	return Vector3(l, 0.32, (st.logs as Array).size() * 0.33)


static func show(st: Dictionary, parent: Node3D) -> void:
	var n: int = (st.logs as Array).size()
	for i in n:
		var m := G.item_model(st.logs[i], parent)
		m.position = Vector3(0, 0, (i - (n - 1) * 0.5) * 0.33)
	# Вязка: два ремня поперёк.
	for x: float in [-0.32, 0.32]:
		var r := G.model("p_peeled1", parent)
		r.scale = Vector3(n * 0.33 + 0.1, 0.05, 0.05)
		r.rotation.y = PI * 0.5
		r.position = Vector3(size_of(st).x * x, 0.17, 0)


# --- жители


## Водный путь от дерева к дому: {a, b, y}. Пусто - вода далеко, путь короткий или где-то суша.
static func route(from: Vector3, home: Vector3) -> Dictionary:
	if G.flat(from - home).length() < 40.0:
		return {}
	var a := _bank(from, home, 24.0)
	var b := _bank(home, from, 34.0)
	if a == Vector3.INF or b == Vector3.INF or a.distance_to(b) < 22.0 or absf(a.y - b.y) > 0.4:
		return {}
	var n := int(a.distance_to(b) / 4.0)
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var l := G.world.water_level(p.x, p.z)
		if l < -900.0 or absf(l - a.y) > 0.4:
			return {}
	return {"a": a, "b": b}


## Ближайшая вода по пояс у этого места, лучше - по пути.
static func _bank(p: Vector3, to: Vector3, far: float) -> Vector3:
	var best := Vector3.INF
	var bs := 1e9
	for i in 24:
		var d := Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0))
		var r := 2.0
		while r < far:
			var q := p + d * r
			var l := G.world.water_level(q.x, q.z)
			if l > -900.0 and l - G.world.height(q.x, q.z) > 0.7:
				var s := r - d.dot((to - p).normalized()) * 5.0
				if s < bs:
					bs = s
					best = Vector3(q.x, l, q.z)
				break
			r += 1.5
	return best


## Перегон: житель стоит на связке и толкается шестом. Возвращает шаг для Person.
static func ride(a: Vector3, b: Vector3, n := 3) -> Dictionary:
	var st := {"id": "lograft", "n": 1, "logs": []}
	for i in n:
		st.logs.append({"id": "log", "n": 1})
	var box := {"n": null, "k": 0.0}
	return {"go": Vector3.INF, "r": 1.0, "do": "row", "t": 999.0, "carry": "", "fn": Callable(), "undo": func() -> void:
			if is_instance_valid(box.n):
				(box.n as Node).queue_free(),
		"ride": func(q: Person, dt: float) -> bool:
			if not is_instance_valid(box.n):
				var node := Node3D.new()
				G.loose.get_parent().add_child(node)
				if n > 0:
					show(st, node)
				else:
					# Без брёвен - шлюпка.
					var m := MeshInstance3D.new()
					m.mesh = Squad.boat_mesh()
					m.material_override = G.mat("solid")
					m.rotation.y = -PI * 0.5
					Shade.cast(m, true)
					node.add_child(m)
				box.n = node
				G.snd.any("splash", 3, a, -4.0)
			box.k = float(box.k) + dt * 1.9 / a.distance_to(b)
			var p := a.lerp(b, minf(1.0, box.k))
			var l := G.water.level(p)
			p.y = (l if l > -900.0 else a.y) + 0.06
			var x := (b - a) * Vector3(1, 0, 1)
			x = x.normalized()
			(box.n as Node3D).global_transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), p)
			q.global_position = p + (Vector3(0, 0.16, 0) - x * 1.1 if n > 0 else Vector3(0, 0.30, 0) - x * 0.3)
			q.velocity = Vector3.ZERO
			q._yaw = atan2(-x.x, -x.z)
			if float(box.k) >= 1.0:
				(box.n as Node).queue_free()
				q.global_position = b + Vector3(0, 0.6, 0)
				return true
			return false}


## Посадить новое на месте срубленного. it - срубленное дерево.
static func replant(it: Dictionary) -> Dictionary:
	var sap: String = FloraDefs.LIST[it.k].get("sap", "")
	if sap == "" or not Items.has(sap) or G.rng.randf() < 0.35:
		return {}
	var a := G.rng.randf() * TAU
	var p: Vector3 = it.p + Vector3(cos(a), 0, sin(a)) * 1.7
	p.y = G.world.top(p.x, p.z)
	return {"go": p, "r": 1.3, "do": "dig", "t": 3.0, "face": p, "carry": "", "fn": func() -> void:
		if G.flora._floors(Flora.cell(p)).is_empty() and G.world.water_level(p.x, p.z) < -900.0:
			G.flora.plant_tree(Items.get_def(sap).tree, p)
			G.snd.at("step_dirt1", p, -6.0)}


## Место под саженец: ровная земля вокруг c, не ближе четырёх метров к другим деревьям.
static func room(c: Vector3, r0: float, r1: float) -> Vector3:
	for i in 14:
		var a := G.rng.randf() * TAU
		var r := G.rng.randf_range(r0, r1)
		var p := c + Vector3(cos(a), 0, sin(a)) * r
		p.y = G.world.top(p.x, p.z)
		if vacant(p, 3.6):
			return p
	return Vector3.INF


static func vacant(p: Vector3, r: float) -> bool:
	if G.world.water_level(p.x, p.z) > -900.0 or not G.world.material(p - Vector3(0, 0.18, 0)) in [1, 2, 18]:
		return false
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for it: Dictionary in G.flora._near.get(Flora.cell(p) + Vector2i(dx, dz), {}).get("items", []):
				if FloraDefs.LIST[it.k].t == "tree" and G.flat((it.p as Vector3) - p).length() < r:
					return false
	return G.build.structure.near(p, 2.4).is_empty()
