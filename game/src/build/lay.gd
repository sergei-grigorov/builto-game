class_name Lay
## «Положить»: вещь ложится свободно, без клиньев, как выброшенная, только ровно и туда, куда смотришь. Её поднимают,
## таскают и забирают жители. Брёвна и доски сами пристраиваются к штабелю: рядом с крайним или в ложбинку между двумя.

const NEAR := 0.45  # на сколько мимо штабеля можно смотреть, чтобы вещь к нему прижалась

static var host: Vehicle = null  # складываем на судне: все точки в его осях


static func round_(id: String) -> bool:
	return Items.get_def(id).get("part", {}).get("round", false)


## Длинное: из такого складывают штабель.
static func long_(size: Vector3) -> bool:
	return size.x > 0.9 and size.x > maxf(size.y, size.z) * 2.5


## Куда ляжет: {xf, size, still}. still - лежит надёжно и с места не сойдёт.
static func plan(st: Dictionary, hit: Dictionary, yaw: float, turn: float) -> Dictionary:
	var heap := hit.get("collider") as SitePile
	if heap and heap.takes(st.id):
		return heap.plan(st)
	host = hit.get("collider") as Vehicle
	if host == null:
		return _clear(_plan(st, hit, yaw, turn))
	# На плоту и на палубе вещь ложится на место в осях судна и едет вместе с ним.
	var g := host.global_transform
	var inv := g.affine_inverse()
	var q := _plan(st, {"position": inv * (hit.position as Vector3), "normal": inv.basis * (hit.normal as Vector3)}, yaw - g.basis.get_euler().y, turn)
	q.xf = g * (q.xf as Transform3D)
	return _clear(q)


## Что занято, сквозь то не кладут: крест-накрест вещь ложится поверх, у стены и в проёме поворачивается туда, где помещается, а негде -
## {bad}. Низ в расчёт не идёт: пол и земля под вещью неровные.
static func _clear(q: Dictionary) -> Dictionary:
	var size: Vector3 = q.size
	var xf: Transform3D = q.xf
	if host and not long_(size) or _free(xf, size):
		return q
	var turns: Array[float] = [0.0]
	if long_(size) and host == null:
		turns.append_array([0.35, -0.35, 0.7, -0.7, 1.1, -1.1, PI * 0.5] as Array[float])
	for a in turns:
		var t := Transform3D(Basis(Vector3.UP, a) * xf.basis, xf.origin)
		var up := 0.0
		while up < 0.85:
			if _free(t.translated(Vector3(0, up, 0)), size):
				q.xf = t.translated(Vector3(0, up, 0))
				q.still = false  # опустится и ляжет само, как придётся
				return q
			up += 0.03 if host else maxf(size.y * 0.3, 0.07)
	q.bad = Lang.t("Здесь не поместится")
	return q


static func _free(xf: Transform3D, size: Vector3) -> bool:
	var s := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x * 0.97, size.y * 0.5, size.z * 0.86)
	s.shape = box
	s.transform = xf.translated_local(Vector3(0, size.y * 0.18, 0))
	s.collision_mask = G.LAYER_BUILD | G.LAYER_LOOSE | G.LAYER_TREE | G.LAYER_VEHICLE
	return G.player.get_world_3d().direct_space_state.intersect_shape(s, 1).is_empty()


static func _plan(st: Dictionary, hit: Dictionary, yaw: float, turn: float) -> Dictionary:
	var size := G.loose.size_of(st)
	var pos: Vector3 = hit.position
	if long_(size) and not st.id in ["keel", "rib"] and is_zero_approx(fposmod(turn, 180.0)):
		var s := _stack(st.id, size, hit)
		if not s.is_empty():
			return s
	var b := Basis(Vector3.UP, yaw + deg_to_rad(turn))
	var n: Vector3 = hit.normal
	if st.id in ["rib"]:
		b = b * Basis(Vector3.BACK, PI * 0.5)  # шпангоут кладут плашмя
		return {"xf": Transform3D(b, pos + Vector3(0, size.x * 0.5 + 0.02, 0)), "size": size, "still": false}
	var o := pos + Vector3(0, size.y * 0.5 + 0.01, 0)
	if n.y < 0.4:
		o = pos + n * (size.z * 0.5 + 0.05)
	elif long_(size) and hit.get("collider") is StaticBody3D and not (hit.collider as Node).has_meta("region"):
		# На земле лежит по склону, оба конца касаются.
		var half := b.x * size.x * 0.46
		var ya := G.world.surface(pos.x - half.x, pos.z - half.z, pos.y + 1.5)
		var yb := G.world.surface(pos.x + half.x, pos.z + half.z, pos.y + 1.5)
		if absf(yb - ya) < size.x * 0.6:
			var x := (half * 2.0 + Vector3(0, yb - ya, 0)).normalized()
			var z := x.cross(Vector3.UP).normalized()
			b = Basis(x, z.cross(x), z)
			o = Vector3(pos.x, maxf((ya + yb) * 0.5, pos.y - 0.1), pos.z) + b.y * (size.y * 0.5 + 0.01)
			return {"xf": Transform3D(b, o), "size": size, "still": absf(yb - ya) < size.x * 0.25}
	return {"xf": Transform3D(b, o), "size": size, "still": false}


## Лежащее рядом вдоль того же направления: {c, x, h, w, len}. h и w - высота и ширина в поперечнике.
static func _mates(at: Vector3, id: String, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rod := round_(id)
	if host:
		for p in host.parts:
			if p.fix == "lashed" and long_(p.size) and round_(p.data.st.id) == rod and p.xf.origin.distance_to(at) < reach + p.size.x * 0.5:
				out.append({"c": p.xf.origin, "x": p.xf.basis.x, "h": p.size.y, "w": p.size.z, "len": p.size.x, "n": p})
		return out
	for c: Node in G.loose.get_children():
		var q := c as LooseItem
		if q == null or q.is_queued_for_deletion() or q.towed or q._wet or not long_(q.size()) or round_(q.st.id) != rod or not Items.get_def(q.st.id).has("part") or q.st.id in ["keel", "rib", "lograft"]:
			continue
		if q.global_position.distance_to(at) < reach + q.size().x * 0.5 and absf(q.global_basis.x.y) < 0.35 and (rod or absf(q.global_basis.y.y) > 0.9):
			out.append({"c": q.global_position, "x": q.global_basis.x.normalized(), "h": q.size().y, "w": q.size().z, "len": q.size().x, "n": q})
	for i in G.build.structure.near(at, reach + 2.0):
		var p: Build.Piece = G.build.parts.get(i)
		if p and p.fix == "" and not Shaped.of(p.data) and not p.data.has("poly") and long_(p.size) and p.stuff == "wood" and round_(p.item) == rod and absf(p.xf.basis.orthonormalized().x.y) < 0.35 and (rod or absf(p.xf.basis.orthonormalized().y.y) > 0.9):
			out.append({"c": p.xf.origin, "x": p.xf.basis.orthonormalized().x, "h": p.size.y, "w": p.size.z, "len": p.size.x, "n": p})
	return out


## Место в штабеле, ближнее к взгляду: ложбинка или доска поверх, иначе вплотную с краю.
static func _stack(id: String, size: Vector3, hit: Dictionary) -> Dictionary:
	var pos: Vector3 = hit.position
	var all := _mates(pos, id, 2.2)
	var lead := {}
	var bd := 1e9
	for q in all:
		var a: Vector3 = q.c - (q.x as Vector3) * q.len * 0.5
		var b: Vector3 = q.c + (q.x as Vector3) * q.len * 0.5
		var d: float = pos.distance_to(Geometry3D.get_closest_point_to_segment(pos, a, b)) - q.w * 0.5
		if d < bd:
			bd = d
			lead = q
	if lead.is_empty() or bd > NEAR + size.z * 0.5:
		return {}
	var x: Vector3 = lead.x
	var side := x.cross(Vector3.UP).normalized()
	var o: Vector3 = lead.c
	# Поперечник штабеля: u - вбок, y - вверх, всё от середины ведущего бревна.
	var row: Array[Vector4] = []
	for q in all:
		var d: Vector3 = q.c - o
		if absf((q.x as Vector3).dot(x)) < 0.97 or absf(d.dot(x)) > (q.len + size.x) * 0.5 - 0.3:
			continue
		row.append(Vector4(d.dot(side), d.y - x.y * d.dot(x), q.w, q.h))
	var spots: Array[Vector2] = []
	var rod := round_(id)
	for i in row.size():
		var a := row[i]
		for e: float in [-1.0, 1.0]:
			var u := a.x + e * (a.z + size.z) * 0.5 * 1.01
			var p := o + side * u
			if host and not host.has_floor(p + Vector3(0, 0.6, 0), 0.05):
				continue
			var y := (host.floor_at(p + Vector3(0, 0.6, 0)) if host else G.world.surface(p.x, p.z, p.y + 0.6)) + size.y * 0.5 - o.y
			if absf(y - a.y) < 0.35 * (a.w + size.y) or a.y - a.w * 0.5 < y - size.y * 0.5 + 0.12:
				spots.append(Vector2(u, y + 0.005))
		if not rod:
			spots.append(Vector2(a.x, a.y + (a.w + size.y) * 0.5 + 0.002))
			continue
		for j in range(i + 1, row.size()):
			var b := row[j]
			var ra := (a.z + size.z) * 0.5
			var rb := (b.z + size.z) * 0.5
			var d := Vector2(b.x - a.x, b.y - a.y)
			var l := d.length()
			if l < 0.05 or l > (ra + rb) * 0.93 or absf(d.y) > absf(d.x) * 0.5:
				continue
			var k := (ra * ra - rb * rb + l * l) / (2.0 * l)
			var up := Vector2(-d.y, d.x) / l * (1.0 if d.x > 0.0 else -1.0)
			spots.append(Vector2(a.x, a.y) + d / l * k + up * sqrt(maxf(0.0, ra * ra - k * k)) * 1.004)
	var look := Vector2((pos - o).dot(side), pos.y - o.y - x.y * (pos - o).dot(x))
	var best := Vector2.INF
	bd = 1e9
	for s in spots:
		var free := true
		for a in row:
			var gap := Vector2(s.x - a.x, s.y - a.y)
			if rod and gap.length() < (a.z + size.z) * 0.5 - 0.02 or not rod and absf(gap.x) < (a.z + size.z) * 0.5 - 0.02 and absf(gap.y) < (a.w + size.y) * 0.5 - 0.01:
				free = false
				break
		if free and s.distance_to(look) < bd:
			bd = s.distance_to(look)
			best = s
	if best == Vector2.INF or bd > 0.75 + size.z:
		return {}
	var z := x.cross(Vector3.UP).normalized()
	return {"xf": Transform3D(Basis(x, z.cross(x), z), o + side * best.x + Vector3(0, best.y, 0)), "size": size, "still": true}


static func put(st: Dictionary, q: Dictionary, on: Vehicle = null) -> LooseItem:
	if on:
		on.attach("lashed", q.xf, q.size, {"st": st, "ropes": 0})
		return null
	if q.has("heap"):
		if is_instance_valid(q.heap):
			(q.heap as SitePile).crew.gift(st)
			return null
	var b := G.loose.spawn(st, q.xf, Vector3.ZERO)
	if q.still:
		b.freeze = true
	return b


# --- любая вещь на плоту и на палубе


## Кучка из n одинаковых вещей: места каждой в долях размера.
static func heap_spots(n: int) -> PackedVector3Array:
	var k := 1 if n < 2 else 2 if n < 4 else 4 if n < 10 else 5
	return ([PackedVector3Array([Vector3.ZERO]), PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0)]), PackedVector3Array(), PackedVector3Array([Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.45), Vector3(-0.45, 0, 0.5), Vector3(0.5, 0, 0.5)]), PackedVector3Array([Vector3(-0.5, -0.4, -0.5), Vector3(0.5, -0.4, -0.45), Vector3(-0.45, -0.4, 0.5), Vector3(0.5, -0.4, 0.5), Vector3(0.05, 0.4, 0)])] as Array[PackedVector3Array])[k - 1]


static func heap_size(st: Dictionary) -> Vector3:
	if st.id == "carcass" and st.has("kind"):
		var m: Dictionary = G.meta.animals[st.kind]
		return Vector3(float(m.len) * 1.9, float(m.h) * 0.55, float(m.h) * 0.9) * float(st.get("grown", 1.0))
	var s := G.loose.size_of(st)
	match heap_spots(int(st.get("n", 1))).size():
		1:
			return s
		2:
			return s * Vector3(2, 1, 1)
		4:
			return s * Vector3(2, 1, 2)
	return s * Vector3(2, 1.8, 2)


## Поставить на судно вещь из руки целой стопкой: {xf, size}.
static func load_plan(st: Dictionary, hit: Dictionary, yaw: float, turn: float) -> Dictionary:
	var q := plan(st, hit, yaw, turn)
	var size := heap_size(st)
	var xf: Transform3D = q.xf
	xf.origin += xf.basis.y * (size.y - float(q.size.y)) * 0.5
	return {"xf": xf, "size": size}


static func show_heap(st: Dictionary, parent: Node3D) -> void:
	if st.id == "carcass" and st.has("kind"):
		var q := Creature.prop(st.kind, st.get("bare", false), float(st.get("meat", 1)) / Remains.full(st.kind))
		q.scale = Vector3.ONE * float(st.get("grown", 1.0))
		q.rotation = Vector3(0, PI * 0.5, PI * 0.5)
		parent.add_child(q)
		return
	var s := G.loose.size_of(st)
	var i := 0
	for o in heap_spots(int(st.get("n", 1))):
		var m := G.item_model(st, parent)
		if m.mesh and not str(Items.get_def(st.id).get("m", "")).begins_with("p_"):
			var a := m.mesh.get_aabb()
			m.position = -(a.position + a.size * 0.5) * m.scale
		m.position += o * s
		if i > 0 and s.x < 0.6:
			m.position = o * s + (m.position - o * s).rotated(Vector3.UP, i * 1.9)
			m.rotate_y(i * 1.9)
		i += 1
