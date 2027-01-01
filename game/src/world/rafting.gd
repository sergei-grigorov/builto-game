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
## step - сразу встать на него; на берегу плот сперва обустраивают, а потом сталкивают на воду.
static func board(r: LooseItem, step := true) -> Vehicle:
	var t := Transform3D(Basis(Vector3.UP, r.global_rotation.y - PI * 0.5), r.global_position)
	if r.towed:
		r.let_go()
	r.queue_free()
	var v := launch(r.st.logs, t)
	if step:
		G.player.global_position = t.origin + Vector3(0, 0.35, 0)
		G.player.velocity = Vector3.ZERO
		G.player.reset_physics_interpolation()
	G.snd.any("splash" if step else "creak", 3, t.origin, -6.0)
	return v


## Плот из этих брёвен: они лежат вдоль, нос - по -Z.
static func launch(logs: Array, t: Transform3D) -> Vehicle:
	var out := []
	for i in logs.size():
		var st: Dictionary = logs[i]
		var part: Dictionary = Items.get_def(st.id).part
		var s := Vector3(float(st.get("l", part.size.x)), part.size.y, part.size.z)
		out.append([st.id, G.xf_arr(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3((i - (logs.size() - 1) * 0.5) * 0.33, 0, 0))), G.arr(s), {"nail": true, "raft": st.duplicate()}, 200.0])
	Vehicle.restore({"xf": G.xf_arr(t), "parts": out, "water": 0.0, "moored": false, "sunk": false, "on": []})
	var v := G.game.vehicles.get_child(-1) as Vehicle
	v.freeze = false
	return v


## Плот снова становится связкой: её можно тянуть и развязать.
static func loosen(v: Vehicle) -> void:
	if v.laden():
		G.say(Lang.t("Сначала разбери всё, что стоит на плоту"), "bad")
		return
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


# --- плоты, связанные вместе


const JOINED := 8  # столько связок в одном плоту
const GAP := 0.05


## Прямоугольники связок плота в его осях: {номер: Rect2 по x и z}.
static func rects(v: Vehicle) -> Dictionary:
	var out := {}
	for p in v.parts:
		if not p.data.has("raft"):
			continue
		var k := int(p.data.get("rg", 0))
		var x := absf(p.xf.basis.x.x) * p.size.x + absf(p.xf.basis.z.x) * p.size.z
		var z := absf(p.xf.basis.x.z) * p.size.x + absf(p.xf.basis.z.z) * p.size.z
		var r := Rect2(p.xf.origin.x - x * 0.5, p.xf.origin.z - z * 0.5, x, z)
		out[k] = (out[k] as Rect2).merge(r) if out.has(k) else r
	return out


## Груз и сколько его держат брёвна, кг: [лежит, предел].
static func burden(v: Vehicle) -> Vector2i:
	var own := 0.0
	var lift := 0.0
	for p in v.parts:
		if p.data.has("raft"):
			var m := G.build._props(p).x
			own += m
			lift += p.size.x * p.size.y * p.size.z * float(Items.get_def(p.item).part.get("fill", 1.0)) * 1000.0 - m
	return Vector2i(roundi(maxf(0.0, v.mass - own)), roundi(lift))


static func _whole(v: Vehicle) -> Rect2:
	var all := rects(v)
	var out: Rect2 = all.values()[0]
	for r: Rect2 in all.values():
		out = out.merge(r)
	return out


## Ближний плот, до которого можно добросить верёвку.
static func mate(v: Vehicle) -> Vehicle:
	var best: Vehicle = null
	var bd := 4.0
	var a := _whole(v)
	for c: Node in G.game.vehicles.get_children():
		var o := c as Vehicle
		if o == null or o == v or o.lost or o.sunk or o.is_queued_for_deletion() or o.global_position.distance_to(v.global_position) > 40.0 or not o.is_raft() or rects(o).size() + rects(v).size() > JOINED:
			continue
		var b := _whole(o)
		var q := v.global_transform.affine_inverse() * (o.global_transform * Vector3(b.get_center().x, 0, b.get_center().y))
		var d := maxf(absf(q.x - a.get_center().x) - (a.size.x + b.size.x) * 0.5, absf(q.z - a.get_center().y) - (a.size.y + b.size.y) * 0.5)
		if d < bd and absf(q.y) < 1.5:
			bd = d
			best = o
	return best


## Притянуть второй плот вплотную, бок к боку или торец к торцу, и связать: дальше это один плот.
static func join(v: Vehicle, o: Vehicle) -> void:
	var b := _whole(o)
	var rel := v.global_transform.affine_inverse() * o.global_transform
	var turn := Basis.IDENTITY if rel.basis.z.z >= 0.0 else Basis(Vector3.UP, PI)
	var c3 := rel * Vector3(b.get_center().x, 0, b.get_center().y)
	var want := Vector2(c3.x, c3.z)
	var mine := rects(v)
	var best := Vector2.INF
	for r: Rect2 in mine.values():
		var h := (r.size + b.size) * 0.5 + Vector2.ONE * GAP
		for d: Vector2 in [Vector2(h.x, 0), Vector2(-h.x, 0), Vector2(0, h.y), Vector2(0, -h.y)]:
			var c := r.get_center() + d
			var box := Rect2(c - b.size * 0.5, b.size)
			if mine.values().any(func(e: Rect2) -> bool: return e.intersects(box)):
				continue
			if c.distance_to(want) < best.distance_to(want):
				best = c
	var mid := turn * Vector3(b.get_center().x, 0, b.get_center().y)
	var t := v.global_transform * Transform3D(turn, Vector3(best.x, 0, best.y) - mid)
	var p := G.player
	if p.deck == o:
		p.global_position = t * (o.global_transform.affine_inverse() * p.global_position) + Vector3(0, 0.05, 0)
		p.deck = v
		p._was_deck = v.global_transform
		p.reset_physics_interpolation()
	var k0 := int(mine.keys().max()) + 1
	for q in o.parts:
		if q.data.has("raft"):
			q.data.rg = int(q.data.get("rg", 0)) + k0
		v.attach(q.item, t * q.xf, q.size, q.data)
		v.parts[-1].hp = q.hp
	for f in G.fires.aboard(o):
		f.global_transform = t * f._seat
		f.ride(v)
	o.lost = true
	o.queue_free()
	G.snd.at("place_wood2", t.origin)
	G.snd.any("splash", 3, t.origin, -6.0)


## Развязать: каждая связка снова сама по себе, вещи остаются на той, где стоят. Возвращает, сколько плотов вышло.
static func split(v: Vehicle) -> int:
	var all := rects(v)
	var me := v.global_transform.affine_inverse() * G.player.global_position
	var stay := _over(all, me)
	for k: int in all.keys():
		if k == stay:
			continue
		var c := (all[k] as Rect2).get_center()
		var t := Transform3D(Basis.IDENTITY, Vector3(c.x, 0, c.y))
		var out := []
		for p: Build.Piece in v.parts.duplicate():
			if int(p.data.get("rg", 0)) != k if p.data.has("raft") else _over(all, p.xf.origin) != k:
				continue
			var data := p.data.duplicate()
			data.erase("rg")
			out.append([p.item, G.xf_arr(t.affine_inverse() * p.xf), G.arr(p.size), data, p.hp])
			v._free_part(p, true)
		Vehicle.restore({"xf": G.xf_arr(v.global_transform * t), "parts": out, "water": 0.0, "moored": false, "sunk": false, "on": []})
		var n := G.game.vehicles.get_child(-1) as Vehicle
		n.freeze = false
		for f in G.fires.aboard(v):
			if _over(all, f._seat.origin) == k:
				f.ride(n)
		var from: Vector2 = c - (all[stay] as Rect2).get_center()
		n.linear_velocity = v.linear_velocity + v.global_basis * Vector3(from.x, 0, from.y).normalized() * 0.5
	return all.size()


## Над какой связкой точка: ближняя по плану.
static func _over(all: Dictionary, p: Vector3) -> int:
	var best := 0
	var bd := 1e9
	for k: int in all:
		var r: Rect2 = all[k]
		var q := Vector2(p.x, p.z)
		var d := q.distance_to(q.clamp(r.position, r.end))
		if d < bd:
			bd = d
			best = k
	return best


## Вязка: по два каната поперёк каждой связки и петли между соседними.
static func ropes(v: Vehicle) -> ArrayMesh:
	var s := Shaped.Soup.new()
	var all := rects(v)
	var y := 0.17
	for k: int in all:
		var r: Rect2 = all[k]
		for e: float in [0.18, 0.82]:
			var z := lerpf(r.position.y, r.end.y, e)
			Props.bar(s, Vector3(r.position.x - 0.02, y, z), Vector3(r.end.x + 0.02, y, z), 0.025, 0.02, Shaped.ROPE)
			for x: float in [r.position.x - 0.02, r.end.x + 0.02]:
				Props.bar(s, Vector3(x, y, z), Vector3(x, -0.1, z), 0.025, 0.02, Shaped.ROPE)
		for j: int in all:
			if j <= k:
				continue
			var q: Rect2 = all[j]
			var near := r.grow(GAP * 1.6).intersection(q)
			if near.size.x < 0.01 or near.size.y < 0.01:
				continue
			for e: float in [0.2, 0.5, 0.8]:
				var c := near.get_center()
				var side := near.size.x < near.size.y
				var a := Vector3(c.x - 0.35, y + 0.01, lerpf(near.position.y, near.end.y, e)) if side else Vector3(lerpf(near.position.x, near.end.x, e), y + 0.01, c.y - 0.35)
				Props.bar(s, a, a + (Vector3(0.7, 0, 0.12) if side else Vector3(0.12, 0, 0.7)), 0.025, 0.025, Shaped.ROPE)
	return Shaped.to_mesh(s)


## Из чего отряд свяжет плот: брёвна, брусья, на худой конец доски. have - сколько есть. Пусто - не из чего.
static func recipe(have: Callable) -> Dictionary:
	if int(have.call("rope")) < 1:
		return {}
	for q: Array in [["log", 5], ["log_clean", 5], ["log_birch", 5], ["beam", 5], ["plank", 12]]:
		if int(have.call(q[0])) >= int(q[1]):
			return {q[0]: q[1], "rope": 1}
	return {}


static func bundle(id := "log") -> Dictionary:
	var logs := []
	var kg := 0.0
	for i in 5:
		logs.append({"id": id, "n": 1})
		kg += Items.weight(logs[-1])
	return {"id": "lograft", "n": 1, "logs": logs, "mass": kg}


## Плот отряда: брёвна вдоль хода, верх на высоте 0.26 над началом узла.
static func craft(st: Dictionary) -> Node3D:
	var n := Node3D.new()
	var b := Node3D.new()
	b.rotation.y = PI * 0.5
	b.position.y = 0.10
	n.add_child(b)
	show(st, b)
	LogRaft.steer(n, size_of(st).x * 0.5, 0.10)
	return n


## Бросить плот на воде: его подберёт кто угодно.
static func leave(st: Dictionary, at: Transform3D) -> void:
	var r := G.loose.spawn(st, at * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.12, 0)), Vector3.ZERO)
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
		if l < -900.0 or absf(l - a.y) > 0.4 or l - G.world.height(p.x, p.z) < 0.45:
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


## Ноша на дне ялика, за спиной гребца: везут её, а не держат в руках.
static func _laden(n: Node3D, pack: String) -> void:
	if Burden.in_hand(pack):
		var heap := Burden.armful(pack)
		heap.position = Vector3(0.95, 0.14, 0.0)
		n.add_child(heap)
		return
	var m := MeshInstance3D.new()
	m.mesh = Beach.mesh(pack) if pack in Beach.CARRY else SitePile.look(pack)[0]
	m.material_override = G.mat("solid")
	n.add_child(m)
	if m.mesh:
		var a := m.mesh.get_aabb()
		m.position = Vector3(0.95, 0.14, 0.0) - (a.position + a.size * Vector3(0.5, 0.0, 0.5))


## Перегон: житель стоит на корме связки и правит рулевым веслом. Возвращает шаг для Person.
static func ride(a: Vector3, b: Vector3, n := 3) -> Dictionary:
	var box := {"n": null, "k": 0.0, "a": a, "b": b, "q": null, "on": false}
	return {"go": Vector3.INF, "r": 1.0, "do": "helm" if n > 0 else "row", "t": 999.0, "carry": "", "fn": Callable(), "undo": func() -> void:
			if is_instance_valid(box.n):
				if is_instance_valid(box.q):
					ashore(box.q, _hull(box.n), box.a if float(box.k) < 0.5 else box.b)
				let_go(box.n),
		"ride": func(q: Person, dt: float) -> bool:
			if not is_instance_valid(box.n):
				if n > 0:
					var yaw := atan2(-(b - a).x, -(b - a).z)
					box.a = LogRaft.off(a, yaw, b - a, a.distance_to(b) * 0.45)
					box.b = LogRaft.off(b, yaw, a - b, a.distance_to(b) * 0.45)
					var logs := LogRaft.new(q.seed_v)
					logs.laid = n
					logs.going = true
					logs.fresh()
					box.n = logs
				else:
					# Без брёвен - шлюпка.
					box.n = Node3D.new()
					var m := Squad.boat_node()
					m.rotation.y = -PI * 0.5
					(box.n as Node3D).add_child(m)
					var pack := str(q._steps[0].get("pack", "")) if not q._steps.is_empty() else ""
					if pack != "":
						_laden(box.n, pack)
				G.loose.get_parent().add_child(box.n)
				G.snd.any("splash", 3, a, -4.0)
			box.q = q
			if box.on:
				box.k = float(box.k) + dt * 1.9 / a.distance_to(b)
			var p: Vector3 = (box.a as Vector3).lerp(box.b, minf(1.0, box.k))
			var l := G.water.level(p)
			p.y = (l if l > -900.0 else a.y) + 0.06
			var x := (b - a) * Vector3(1, 0, 1)
			x = x.normalized()
			if n > 0:
				(box.n as LogRaft).put(p, atan2(-x.x, -x.z), float(box.k) < 0.02)
				if not box.on:
					box.on = true
					Boarding.join(q, (box.n as LogRaft).global_transform * (LogRaft.seat(0)[0] as Vector3), box.n)  # с берега на плот ступают
					if q.boarding:
						return false
				LogRaft.stand(q, (box.n as LogRaft).global_transform, 0)
			else:
				(box.n as Node3D).global_transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), p)
				box.on = true
				q.set_meta("dory", box.n)
				q.global_position = p + Vector3(0, 0.30, 0) - x * 0.3
				q._yaw = atan2(-x.x, -x.z)
			q.velocity = Vector3.ZERO
			if float(box.k) >= 1.0:
				# Доплыл: сходит через борт на берег, а плот под ним не исчезает. В шлюпке у борта судна остаётся сидеть.
				if n > 0 or Boarding.landing(p) != Vector3.INF:
					ashore(q, _hull(box.n), b)
				let_go(box.n, 0.0 if n > 0 else 2.5)
				return true
			return false}


## Чьим корпусом мерить: у шлюпки он повёрнут внутри своего узла.
static func _hull(n: Node3D) -> Node3D:
	return n if n is LogRaft else n.get_child(0) as Node3D


## С плота или шлюпки на ближний берег: через борт, а дальше вброд или вплавь. near - куда, если вброд не выйти.
static func ashore(q: Person, hull: Node3D, near: Vector3) -> void:
	if q.dead or q._drop_v > 0.0 or not q.is_inside_tree() or q.is_queued_for_deletion() or not is_instance_valid(hull) or not hull.is_inside_tree():
		return
	if not Boarding.holds(hull, q.global_position):
		if q.boarding and is_same(q.boarding.base, hull):
			q.boarding = null  # ещё не ступил: остаётся на берегу
			q.collision_layer = G.LAYER_BODY
		return
	var to := Boarding.landing(hull.global_position, 14.0, 1.8)
	if to == Vector3.INF:
		to = Vector3(near.x, Boarding.sole(near), near.z)
	Boarding.send(q, to + Vector3(0, 0.05, 0), null, null, Callable(), hull)


## Плот больше не нужен: пропадает, когда с него сошли.
static func let_go(n: Node3D, least := 0.0) -> void:
	var left := 20.0
	await G.tree.create_timer(least + 0.1).timeout
	while is_instance_valid(n) and n.is_inside_tree() and left > 0.0 and G.folk and G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).boarding != null and not (q as Person).boarding.soil and (q as Person).global_position.distance_to(n.global_position) < 4.0):
		left -= 0.3
		await G.tree.create_timer(0.3).timeout
	if is_instance_valid(n):
		n.queue_free()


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
