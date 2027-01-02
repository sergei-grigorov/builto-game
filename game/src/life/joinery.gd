class_name Joinery
extends Node3D
## Козлы у стапеля: здесь бревно на глазах становится шпангоутом, мачтой или реей, а доски сходят из-под пилы. Готовое вдвоём
## несут к килю, поднимают и крепят. Что и когда делать, решает Shipyard, здесь - место, вид и движение.
## Работа: {op, bench, state: feed - носят брёвна, hew - тешут, ready - ждёт рук, haul - несут, set - крепят, done}.

const HIGH := 0.66  # верх козел
const BEAT := 1.15  # взмах топора
const FAR := 70.0  # дальше форму по ходу дела не лепят

var yard: Shipyard
var benches: Array = []  # [{xf, op - чем занят, legs}]
var jobs: Array = []
var saws: Array = []  # пильные козлы: {xf, busy, log, stack, k}


## Нужны ли этой детали козлы: тешут из брёвен и несут вдвоём.
static func heavy(op: Dictionary) -> bool:
	return op.op == "add" and (op.item in Draft.BIG or op.item in Fittings.FIGURES) or op.op == "rig" and op.kind in ["yard", "boom"]


static func long(op: Dictionary) -> float:
	var s: Vector3 = op.size
	return maxf(s.x, s.z)


# --- место


## Расставить козлы вокруг судна: сухо, ровно, ничего не стоит и не растёт, поближе к складу.
func settle(n: int) -> void:
	var spots := places(n * 2)
	for i in spots.size():
		var b := {"xf": spots[i]}
		_legs(b, 0.95)
		# Первые козлы под топор, вторые под пилу, дальше по очереди.
		if i % 2:
			saws.append(b)
		else:
			benches.append(b)
	if not yard.ready.is_empty():
		stack(yard.ready)  # запись открыли: заготовки уже лежат


func places(n: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var x := yard.axis()
	var c := yard.at
	var side := x.cross(Vector3.UP)
	var w := float(yard.o.get("w", 1.5))
	var L := float(yard.o.get("l", 9.0))
	var far := w + Scaffold.SWEEP + Scaffold.PAD + 1.9 if yard.wooded() else w * 1.25 + 2.9  # за лесами и за тропой вокруг них
	# У склада лежат штабели, и к ним всё время ходят с ношей: козлы ставят за ними.
	var heaps: Array[Vector3] = [yard.s.depot]
	if yard.s.front.at != Vector3.INF:
		heaps.append(yard.s.front.at)
	elif G.flat(yard.s.depot - c).length() > Front.NEAR:
		heaps.append(yard.stock())
	var all := []
	for e: float in [1.0, -1.0]:
		for i in 7:
			for k in 3:
				var p := c + x * L * (i / 6.0 - 0.5) * 0.8 + side * e * (far + k * 1.7)
				p.y = G.world.top(p.x, p.z)
				if G.world.water_level(p.x, p.z) > -900.0:
					continue
				var rough := 0.0
				for d: Vector3 in [x, -x, side, -side]:
					rough = maxf(rough, absf(G.world.top(p.x + d.x * 1.6, p.z + d.z * 1.6) - p.y))
				if rough > 0.75 or not G.build.structure.near(p + Vector3(0, 0.6, 0), 1.7).is_empty() or _tree(p):
					continue
				all.append([G.flat(p - yard.s.depot).length() + rough * 6.0 + k * 0.8, p])
	all.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for q: Array in all:
		if out.size() >= n:
			break
		if out.any(func(t: Transform3D) -> bool: return t.origin.distance_to(q[1]) < maxf(3.4, w * 1.3 + 1.2)) or benches.any(func(b: Dictionary) -> bool: return (b.xf as Transform3D).origin.distance_to(q[1]) < 3.4) or heaps.any(func(h: Vector3) -> bool: return G.flat((q[1] as Vector3) - h).length() < 4.6):
			continue
		out.append(Transform3D(Basis(x, Vector3.UP, side), q[1]))
	if out.is_empty() and benches.is_empty():
		var p := yard.s.depot + side * 2.8
		p.y = G.world.top(p.x, p.z)
		out.append(Transform3D(Basis(x, Vector3.UP, side), p))  # тесно: прямо у склада
	return out


static func _tree(p: Vector3) -> bool:
	var k0 := Flora.cell(p)
	for k: Vector2i in [k0, k0 + Vector2i(1, 0), k0 + Vector2i(-1, 0), k0 + Vector2i(0, 1), k0 + Vector2i(0, -1)]:
		if G.flora._near.has(k):
			for it: Dictionary in G.flora._near[k].items:
				if FloraDefs.LIST[it.k].t in ["tree", "rock"] and not G.flora.gone.has(it.id) and (it.p as Vector3).distance_to(p) < 2.0:
					return true
		for id: String in G.flora._stump_cells.get(k, []):
			if (G.flora.stumps[id].it.p as Vector3).distance_to(p) < 2.0:
				return true
	return false


## Двое козел: стоят на земле каждые по-своему, на ширине заготовки.
func _legs(b: Dictionary, half: float) -> void:
	if not b.has("legs"):
		b.legs = []
		for i in 2:
			var m := MeshInstance3D.new()
			m.mesh = trestle()
			m.material_override = G.mat("solid")
			Shade.cast(m, true)
			add_child(m)
			b.legs.append(m)
	for i in 2:
		var p := (b.xf as Transform3D) * Vector3(half * (1.0 if i else -1.0), 0, 0)
		p.y = G.world.top(p.x, p.z)
		(b.legs[i] as MeshInstance3D).global_transform = Transform3D((b.xf as Transform3D).basis, p)


static var _mesh: ArrayMesh


## Козлы: перекладина на четырёх ногах враскос, под ней щепа.
static func trestle() -> ArrayMesh:
	if _mesh == null:
		var s := Shaped.Soup.new()
		var c := Shaped.OAK
		Props.bar(s, Vector3(0, HIGH - 0.07, -0.55), Vector3(0, HIGH - 0.07, 0.55), 0.075, 0.075, c, 19.0)
		for z: float in [-0.42, 0.42]:
			for x: float in [-1.0, 1.0]:
				Props.bar(s, Vector3(0.05 * x, HIGH - 0.04, z), Vector3(0.27 * x, -0.12, z * 1.18), 0.05, 0.05, c * 0.9, 18.0)
			Props.bar(s, Vector3(-0.17, 0.26, z * 1.10), Vector3(0.17, 0.26, z * 1.10), 0.035, 0.035, c * 0.84, 12.0)
		_mesh = Shaped.to_mesh(s)
	return _mesh


# --- работа


func free_bench() -> Dictionary:
	for b in benches:
		if not b.has("job"):
			return b
	return {}


## Взяться за деталь. Киль тешут прямо на месте, остальное - на козлах. Нет свободных - пусто.
func start(op: Dictionary) -> Dictionary:
	var j := {"op": op, "state": "feed", "logs": 0, "carry": 0, "men": [], "hewers": 0, "k": 0.0, "shown": -1.0}
	if op.item != "keel":
		var b := free_bench()
		if b.is_empty():
			return {}
		b.job = j
		j.bench = b
	var logs := int((op.need as Dictionary).get("log", 1))
	j.feed = clampi(logs, 1, 3)
	var l := long(op)
	j.total = clampf(5.0 + l * 1.1 + logs * 1.6, 8.0, 34.0)  # секунд работы топором
	j.left = j.total
	j.node = Node3D.new()
	add_child(j.node)
	(j.node as Node3D).global_transform = _lying(j)
	if j.has("bench"):
		_legs(j.bench, clampf(l * 0.30, 0.7, 3.2))
	jobs.append(j)
	return j


## Как заготовка лежит на козлах: шпангоут плашмя, брус вдоль.
func _lying(j: Dictionary) -> Transform3D:
	var op: Dictionary = j.op
	if op.item == "keel":
		return op.xf
	var b: Transform3D = j.bench.xf
	var p := b.origin + Vector3(0, HIGH + 0.12, 0)
	if op.item == "rib":
		return Transform3D(Basis(Vector3.UP, b.basis.z, b.basis.x), p)
	return Transform3D(b.basis, p)


## Бревно легло на козлы.
func feed(j: Dictionary) -> void:
	j.logs = int(j.logs) + 1
	if int(j.logs) >= int(j.feed):
		j.state = "hew"
	_shape(j)
	G.snd.at("place_wood", (j.node as Node3D).global_position, -5.0)


## Один взмах: щепа летит, заготовка меняется. true - готово.
func hew(j: Dictionary, q: Person, power := 1.0) -> bool:
	if j.state != "hew":
		return true
	j.left = float(j.left) - BEAT * power
	j.k = clampf(1.0 - float(j.left) / float(j.total), 0.0, 1.0)
	_shape(j)
	var near := G.player.global_position.distance_to(q.global_position) < FAR
	if near:
		var f := q.global_position + Vector3(-sin(q._yaw), 0, -cos(q._yaw)) * 0.75
		f.y = (j.node as Node3D).global_position.y + 0.1
		Fx.burst(f, Color("e6bd84"), 7, 1.7, 0.045)
	if float(j.left) <= 0.0:
		j.state = "ready"
		j.t = 0.0
		if j.op.item == "keel":
			finish(j)
		return true
	return false


## Где стоять с топором: по обе стороны от заготовки, каждый на своём конце.
func side(j: Dictionary, i: int) -> Vector3:
	var t := (j.node as Node3D).global_transform
	var l := long(j.op)
	var ax := t.basis.z if j.op.item == "rib" else t.basis.x
	ax = (ax * Vector3(1, 0, 1)).normalized()
	var e := 1.0 if i % 2 else -1.0
	var out := ax.cross(Vector3.UP) * e
	var far: float = 0.22 if j.op.item != "keel" else [0.32, 0.32, 0.05, 0.05][i % 4]
	var first := Vector3.INF
	# Место занято пнём или штабелем - встают чуть дальше или ближе вдоль заготовки.
	for off: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
		var p := t.origin + ax * (l * far + off) * (1.0 if i % 4 < 2 else -1.0) * e + out * (0.95 if j.op.item != "keel" else 0.8)
		p.y = G.world.top(p.x, p.z)
		if first == Vector3.INF:
			first = p
			if j.op.item == "keel":
				return p
		if absf(l * far + off) < l * 0.5 and Person.fits(p + Vector3(0, 0.05, 0)):
			return p
	return first


## Насколько от киля до края широкого стапеля. Ноль - киль на земле или на узких полозьях: к нему подходят вплотную.
func brim(j: Dictionary) -> float:
	if j.op.item != "keel":
		return 0.0
	if not j.has("brim"):
		var t := (j.node as Node3D).global_transform
		var sl := Slip.close(t.origin, 12.0)
		j.brim = float(sl.wide) * 0.5 if not sl.is_empty() and float(sl.wide) > Fittings.SLIP.z + 0.3 and absf(((sl.top as Vector3) - t.origin).dot((sl.dir as Vector3).cross(Vector3.UP))) < 1.0 else 0.0
	return j.brim


## Где встать у широкого стапеля снаружи, напротив места p у киля. Бревно отсюда накатывают по полозьям.
func rim(j: Dictionary, p: Vector3) -> Vector3:
	var b := brim(j)
	if b <= 0.0:
		return p
	var t := (j.node as Node3D).global_transform
	var x := (t.basis.x * Vector3(1, 0, 1)).normalized()
	var z := x.cross(Vector3.UP)
	var out := t.origin + x * (p - t.origin).dot(x) + z * (b + 0.55) * (1.0 if (p - t.origin).dot(z) >= 0.0 else -1.0)
	out.y = G.world.top(out.x, out.z)
	return out


## Переступить через край широкого стапеля, по лежням и полозу, шагом. true - на месте.
static func cross(q: Person, dt: float, to: Vector3) -> bool:
	var d := (to - q.global_position) * Vector3(1, 0, 1)
	if d.length() < 0.1:
		return true
	q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 8.0))
	var p := q.global_position + d.limit_length(0.7 * dt)
	var g := G.ray(p + Vector3(0, 1.1, 0), p - Vector3(0, 1.5, 0), G.LAYER_TERRAIN | G.LAYER_BUILD)
	if not g.is_empty():
		p.y = move_toward(p.y, (g.position as Vector3).y, 1.6 * dt)
	q.global_position = p
	q.velocity = Vector3.ZERO
	return false


func finish(j: Dictionary) -> void:
	if j.state == "done":
		return
	j.state = "done"
	jobs.erase(j)
	if j.has("bench"):
		(j.bench as Dictionary).erase("job")
		_legs(j.bench, 0.95)
	if is_instance_valid(j.node):
		(j.node as Node).queue_free()
	yard.fitted(j.op)


## Бросить: материал вернётся в запас.
func cancel(j: Dictionary) -> void:
	j.state = "done"
	jobs.erase(j)
	if j.has("bench"):
		(j.bench as Dictionary).erase("job")
	if is_instance_valid(j.node):
		(j.node as Node).queue_free()


# --- вид заготовки


## Вылепить то, что есть сейчас: брёвна рядком, наполовину тёсаный брус, гнутую ветвь.
func _shape(j: Dictionary) -> void:
	var k := float(j.k)
	if j.state == "hew" and k - float(j.shown) < 0.11 and k < 1.0 and float(j.shown) >= 0.0:
		return
	j.shown = k if j.state != "feed" else -1.0
	var n: Node3D = j.node
	if n.global_position.distance_to(G.player.global_position) > FAR and k < 1.0:
		return
	for c in n.get_children():
		c.queue_free()
	var op: Dictionary = j.op
	if j.state == "feed" or k >= 1.0:
		if k >= 1.0:
			_final(j)
			return
		var l := long(op)
		for i in int(j.logs):
			# Короткие брёвна под длинную деталь лежат встык, под остальные - рядом.
			var one := minf(4.0, l)
			var at := Vector3((i - (int(j.feed) - 1) * 0.5) * minf(one, l / int(j.feed)), 0, 0) if l > 5.0 else Vector3(0, 0, (i - (int(j.feed) - 1) * 0.5) * 0.31)
			var m := G.model("p_log1", n)
			m.transform = Transform3D((Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, 0.0)) if op.item == "rib" else Basis.IDENTITY, Vector3(at.z, at.y, at.x) if op.item == "rib" else at) * Transform3D(Basis.from_scale(Vector3(maxf(one, l / int(j.feed)), 0.28, 0.28)), Vector3.ZERO)
		return
	var m := MeshInstance3D.new()
	m.material_override = G.mat("solid")
	m.mesh = _half(op, k)
	Shade.cast(m, true)
	n.add_child(m)


## Наполовину готовое: слева уже тёсаный брус, справа ещё бревно в коре. Шпангоут при этом понемногу гнётся в свой обвод.
static func _half(op: Dictionary, k: float) -> ArrayMesh:
	var s := Shaped.Soup.new()
	var pts := PackedVector3Array()
	var bent: bool = op.item == "rib"
	var l := long(op)
	if bent:
		var d: Dictionary = op.data
		var a := Shaped.arm(d, false, float(d.top[0]))
		var b := Shaped.arm(d, true, float(d.top[1]))
		var c := PackedVector2Array()
		for i in range(a.size() - 1, 0, -1):
			c.append(a[i])
		c.append_array(b)
		var far := PackedFloat32Array([0.0])
		for i in range(1, c.size()):
			far.append(far[-1] + c[i].distance_to(c[i - 1]))
		# Дуга распрямляется в бревно той же длины.
		var e := smoothstep(0.15, 0.95, k)
		for i in c.size():
			var curve := Vector2(c[i].x, c[i].y - float(d.top[0]) * 0.5)
			var line := Vector2(far[i] - far[-1] * 0.5, 0)
			var q := line.lerp(curve, e)
			pts.append(Vector3(0, q.y, q.x))
	else:
		for i in 9:
			pts.append(Vector3(l * (i / 8.0 - 0.5), 0, 0))
	var at := clampf(k * 1.1, 0.06, 0.98) * (pts.size() - 1)
	var cut := pts[int(at)].lerp(pts[mini(int(at) + 1, pts.size() - 1)], at - int(at))
	var clean := PackedVector3Array()
	var raw := PackedVector3Array()
	for i in pts.size():
		if i < at - 0.02:
			clean.append(pts[i])
	clean.append(cut)
	raw.append(cut)
	for i in pts.size():
		if i > at + 0.02:
			raw.append(pts[i])
	var sz: Vector3 = op.size
	var r := Vector2(Shaped.RIB.x, Shaped.RIB.y) * 0.5 if bent else Vector2(maxf(sz.y, 0.1), maxf(sz.z if op.item != "keel" else sz.z, 0.1)) * 0.5
	for q: Array in [[clean, r, Shaped.FRAME, 0.55], [raw, Vector2.ONE * maxf(maxf(r.x, r.y) * 1.18, 0.15), Shaped.BARK, 1.0]]:
		var path: PackedVector3Array = q[0]
		if path.size() < 2:
			continue
		var sd := []
		var up := []
		for i in path.size():
			var x := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var n := Vector3.RIGHT if bent else Vector3.UP
			sd.append(n * (q[1] as Vector2).x)
			up.append(x.cross(n).normalized() * (q[1] as Vector2).y)
		Shaped.tube(s, path, sd, up, q[2], Shaped.along(path[-1] - path[0]), 8, q[3], 0.4)
	return Shaped.to_mesh(s)


## Готовая деталь: такая же, какой встанет на судно.
func _final(j: Dictionary) -> void:
	look(j.op.item, j.op.size, j.op.data, j.node)


static func look(item: String, size: Vector3, data: Dictionary, n: Node3D) -> void:
	if Shaped.of(data):
		var m := MeshInstance3D.new()
		m.material_override = G.mat("solid")
		m.mesh = Shaped.mesh(item, size, data)
		Shade.cast(m, true)
		n.add_child(m)
	else:
		var m := G.item_model({"id": item, "n": 1, "l": size.x}, n)
		if item != "mast":
			m.scale = size if not item in ["yard", "boom"] else Vector3(size.x, m.scale.y, m.scale.z)


# --- несут вдвоём


## Плечи под ношу: где стоит i-й носильщик, пока её поднимают и несут.
func grip(j: Dictionary, i: int) -> Vector3:
	var t := (j.node as Node3D).global_transform
	var ax := ((t.basis.z if j.op.item == "rib" else t.basis.x) * Vector3(1, 0, 1)).normalized()
	var l := long(j.op)
	var p := t.origin + ax * minf(l * 0.34, 3.4) * (1.0 if i == 0 else -1.0)
	p.y = G.world.top(p.x, p.z)
	return p


## Шаг «несём»: ведёт первый, второй держит свой конец.
func ride(q: Person, dt: float, j: Dictionary) -> bool:
	if j.state == "done" or not is_instance_valid(j.node):
		q.bearing = false
		q.stroll = 0.0
		return true
	var men: Array = j.men
	var i := men.find(q)
	if i < 0:
		q.bearing = false
		q.stroll = 0.0
		return true
	for k in range(men.size() - 1, -1, -1):
		if not is_instance_valid(men[k]) or (men[k] as Person)._steps.is_empty() or not men[k] == q and (men[k] as Person)._steps[0].get("haul") != j and j.state != "ready":
			men.remove_at(k)  # отвлекли: дальше без него
	if men.is_empty() or men[0] == q:
		_move(j, dt)
	if j.state == "done":
		q.bearing = false
		q.stroll = 0.0
		return true
	var n: Node3D = j.node
	q.bearing = j.state != "ready"
	if j.state == "set":
		# Стоят у борта и подают наверх.
		q.stroll = 0.0
		q.state = "work"
		var v := n.global_position - q.global_position
		q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 6.0))
		return false
	var at := grip(j, i)
	var was := q.global_position
	var go := (at - was) * Vector3(1, 0, 1)
	var p := was + go.limit_length(dt * 2.4)
	p.y = G.world.surface(p.x, p.z, was.y + 1.0)
	q.global_position = p
	q.velocity = Vector3.ZERO
	q.stroll = lerpf(q.stroll, G.flat(p - was).length() / maxf(dt, 0.001), 1.0 - exp(-dt * 8.0))
	q.state = "walk"
	if q.stroll > 0.25:
		var f := (p - was) * Vector3(1, 0, 1)
		q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 6.0))
	return false


## Несли и бросили: ночь, зверь, другой приказ. Ноша ложится на землю и снова ждёт рук, иначе весь этап стоял бы из-за неё навсегда.
func tend(j: Dictionary) -> void:
	j.men = (j.men as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person)._steps.is_empty())
	if not j.state in ["haul", "set"] or not (j.men as Array).is_empty():
		return
	var n: Node3D = j.node
	# Уже подавали через борт - кладут рядом с судном, а не в корпус.
	var p: Vector3 = j.way[-1] if j.state == "set" and not (j.way as Array).is_empty() else n.global_position
	p.y = G.world.top(p.x, p.z) + 0.15
	n.global_transform = Transform3D(_carried(j), p)
	j.state = "ready"
	j.t = 0.0
	j.erase("crest")


func _move(j: Dictionary, dt: float) -> void:
	var n: Node3D = j.node
	j.t = float(j.get("t", 0.0)) + dt
	var to: Transform3D = j.op.xf
	var by := yard.aside(to.origin, (n.global_position if j.state == "ready" else j.way[-1] as Vector3), Scaffold.girth(yard.ship()))
	match str(j.state):
		"ready":
			# Ждут второго, но не вечно: один дотащит и сам.
			if yard.men() < 2:
				j.t = 9.0
			var here := (j.men as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not q._steps.is_empty() and q._steps[0].get("haul") == j).size()
			if here < 2 and float(j.t) < 9.0:
				return
			j.state = "haul"
			j.t = 0.0
			j.from = n.global_transform
			var c := n.global_position
			# Сперва вдоль борта, потом к месту: сквозь стапель не ходят.
			var x := yard.axis()
			var along := c + x * (by - c).dot(x)
			j.way = [along, by] if G.flat(along - c).length() > 0.6 else [by]
			G.snd.any("creak", 3, c, -8.0)
		"haul":
			var goal: Vector3 = j.way[0]
			var p := n.global_position
			var v := (goal - p) * Vector3(1, 0, 1)
			var pace := 1.25 if (j.men as Array).size() > 1 else 0.75
			p += v.limit_length(pace * dt)
			var up := G.world.top(p.x, p.z) + 1.28
			p.y = lerpf(n.global_position.y, up, 1.0 - exp(-dt * 3.0))
			# Разворачивают на ходу так, как ей стоять.
			var b := _carried(j)
			n.global_transform = Transform3D(n.global_basis.orthonormalized().slerp(b, 1.0 - exp(-dt * 0.9)), p)
			if v.length() < 0.12:
				(j.way as Array).pop_front()
				if (j.way as Array).is_empty():
					j.way = [by]
					j.state = "set"
					j.t = 0.0
					j.from = n.global_transform
		"set":
			var span := clampf(2.0 + long(j.op) * 0.12, 2.2, 4.2)
			var k := smoothstep(0.0, 1.0, clampf(float(j.t) / span, 0.0, 1.0))
			var from: Transform3D = j.from
			# Через верх борта: поднимают, доводят над место и опускают.
			var top := maxf(from.origin.y, to.origin.y) + (0.5 if j.op.item == "rib" else 1.0 + (j.op.size as Vector3).y)
			var mid := Vector3(lerpf(from.origin.x, to.origin.x, 0.5), top, lerpf(from.origin.z, to.origin.z, 0.5))
			var a := from.origin.lerp(mid, k).lerp(mid.lerp(to.origin, k), k)
			if not j.has("crest"):
				j.crest = Scaffold.crest(yard.ship(), from.origin, to.origin)
			if float(j.crest) > -INF:
				# Вокруг уже леса: сперва вверх, над ними, и только потом к килю, а не сквозь настил.
				var half: float = (j.op.size as Vector3).y * 0.5 if j.op.item in ["rib", "mast"] else 0.3
				var over := maxf(top, float(j.crest) + half + 0.25)
				span *= 1.5
				k = clampf(float(j.t) / span, 0.0, 1.0)
				a = from.origin.lerp(to.origin, smoothstep(0.35, 0.75, k))
				a.y = lerpf(from.origin.y, over, smoothstep(0.0, 0.38, k)) if k < 0.6 else lerpf(over, to.origin.y, smoothstep(0.72, 1.0, k))
			n.global_transform = Transform3D(from.basis.orthonormalized().slerp(to.basis.orthonormalized(), smoothstep(0.05, 0.75, k)), a)
			if float(j.t) >= span:
				Heap.cloud(to.origin - Vector3(0, minf((j.op.size as Vector3).y * 0.3, 1.0), 0), 0.8, "place_wood2")
				finish(j)


## Ноша на плечах: шпангоут плашмя поперёк судна, брус вдоль.
func _carried(j: Dictionary) -> Basis:
	var to: Basis = (j.op.xf as Transform3D).basis.orthonormalized()
	if j.op.item == "rib":
		return Basis(Vector3.UP, to.z.cross(Vector3.UP), to.z).orthonormalized()
	var x := yard.axis()
	return Basis(x, Vector3.UP, x.cross(Vector3.UP))


# --- пила


## Свободные пильные козлы. -1 - все заняты.
func free_saw() -> int:
	for i in saws.size():
		if not saws[i].get("busy", false):
			return i
	return -1


func hold_saw(i: int, on: bool) -> void:
	saws[i].busy = on
	if not on and saws[i].has("log"):
		(saws[i].log as Node3D).visible = false


## Где стоит пильщик и куда смотрит.
func saw_at(i: int) -> Vector3:
	return (saws[i].xf as Transform3D) * Vector3(0.35, 0, 0.85)


func saw_face(i: int) -> Vector3:
	return (saws[i].xf as Transform3D) * Vector3(0.35, HIGH, 0)


## Бревно на козлах, рядом растёт стопка: on - легло, off - распилено.
func saw(i: int, on: bool) -> void:
	var q: Dictionary = saws[i]
	if on:
		if not q.has("log"):
			q.log = G.model("p_log1", self)
			q.stack = Node3D.new()
			add_child(q.stack)
			var t := (q.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.95))
			t.origin.y = G.world.top(t.origin.x, t.origin.z)
			(q.stack as Node3D).global_transform = t
		q.k = 0.0
		var m: MeshInstance3D = q.log
		m.visible = true
		m.global_transform = (q.xf as Transform3D) * Transform3D(Basis.from_scale(Vector3(2.6, 0.28, 0.28)), Vector3(0, HIGH + 0.13, 0))
		for c in (q.stack as Node3D).get_children():
			c.queue_free()
	elif q.has("log"):
		(q.log as Node3D).visible = false


## Взмах пилы: от бревна отходит ещё доска.
func rasp(i: int, by: Person) -> void:
	var q: Dictionary = saws[i]
	if not q.has("log") or not (q.log as Node3D).visible:
		return
	q.k = float(q.k) + 0.2
	var left := maxf(0.12, 1.0 - float(q.k))
	(q.log as Node3D).global_transform = (q.xf as Transform3D) * Transform3D(Basis.from_scale(Vector3(2.6, 0.28, 0.28 * left)), Vector3(0, HIGH + 0.13, 0.14 * (1.0 - left)))
	var st: Node3D = q.stack
	if by.global_position.distance_to(G.player.global_position) < FAR and st.get_child_count() < 8:
		var n := st.get_child_count()
		var m := G.model("p_plank", st)
		m.transform = Transform3D(Basis(Vector3.UP, 0.05 * sin(n * 2.3)) * Basis.from_scale(Vector3(2.4, 0.05, 0.28)), Vector3(0, 0.05 + 0.055 * (n / 2), (n % 2) * 0.31 - 0.15))
		Fx.burst((q.xf as Transform3D) * Vector3(0.35, HIGH, 0.1), Color("e8c795"), 8, 0.8, 0.03)


# --- заготовки впрок


const RIBS := 8  # шпангоутов в одной стопке
const SPARS := 4  # мачт в одном ряду
var _blanks: Array[Blanks] = []


## Готовые шпангоуты и мачты лежат стопками у стапеля и ждут своего часа. Сменились только те стопки, где прибыло или убыло.
func stack(list: Array) -> void:
	var piles := []
	for item: String in ["rib", "mast"]:
		var all := list.filter(func(r: Dictionary) -> bool: return (r.item == "rib") == (item == "rib"))
		# Широкие вниз: стопка стоит, а не кренится.
		all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.long) > float(b.long))
		var most := RIBS if item == "rib" else SPARS
		for k in ceili(all.size() / float(most)):
			piles.append([item, all.slice(k * most, (k + 1) * most)])
	for b: Blanks in _blanks.duplicate():
		if piles.filter(func(q: Array) -> bool: return q[0] == b.item).size() <= _blanks.filter(func(o: Blanks) -> bool: return o.item == b.item).find(b):
			_blanks.erase(b)
			b.queue_free()
	for item: String in ["rib", "mast"]:
		var have := _blanks.filter(func(b: Blanks) -> bool: return b.item == item)
		var want := piles.filter(func(q: Array) -> bool: return q[0] == item)
		for k in want.size():
			if k >= have.size():
				var b := Blanks.new()
				b.item = item
				b.yard = yard
				var half := _blank_half(item, want[k][1])
				b.half = half
				b.place = _blank_spot(half)
				_blanks.append(b)
				have.append(b)
			(have[k] as Blanks).lay(want[k][1])
			if (have[k] as Blanks).get_parent() == null:
				add_child(have[k])


## Сколько земли отвести под стопку: вдоль и поперёк. Шпангоуты к середине судна шире, место берут сразу под них.
func _blank_half(item: String, list: Array) -> Vector2:
	if item == "rib":
		var wide := float(yard.o.get("w", 1.5)) + 0.2
		var high := float(yard.o.get("h", 1.5)) * 0.5 + 0.4
		for r: Dictionary in list:
			wide = maxf(wide, float(r.size[2]) * 0.5)
			high = maxf(high, float(r.size[1]) * 0.5)
		return Vector2(high, wide)
	return Vector2(list.reduce(func(m: float, r: Dictionary) -> float: return maxf(m, float(r.long)), 1.0) * 0.5, SPARS * 0.28)


## Место под стопку: сухое, ровное и пустое, ближе к судну, но в стороне от лесов, козел, склада и дороги к нему.
func _blank_spot(half: Vector2) -> Transform3D:
	var x := yard.axis()
	var z := x.cross(Vector3.UP)
	var c := yard.at
	var long := float(yard.o.get("l", 9.0)) * 0.5
	var wide := float(yard.o.get("w", 1.5)) + (Scaffold.SWEEP + Scaffold.PAD if yard.wooded() else 1.2) + 1.4
	var busy: Array[Vector3] = [yard.s.depot]
	if yard.s.front.at != Vector3.INF:
		busy.append(yard.s.front.at)
	for b: Dictionary in benches + saws:
		busy.append((b.xf as Transform3D).origin)
	var all := []
	for e: float in [1.0, -1.0]:
		for turn in 2:
			var h := half if turn == 0 else Vector2(half.y, half.x)  # h.x - вдоль судна, h.y - поперёк
			for i in 9:
				for k in 14:
					# За носом и кормой - поперёк всего, у бортов - за лесами.
					for p: Vector3 in [c + x * e * (long + 2.2 + h.x + k * 2.0) + z * (i - 4) * 2.5, c + x * (i - 4) * long * 0.28 + z * e * (wide + h.y + k * 2.5)]:
						all.append([G.flat(p - c).length() + G.flat(p - yard.s.depot).length() * 0.3, p, h, turn])
	all.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var stems := _stems(c, long + wide + half.length() * 2.0)
	for q: Array in all:
		var p: Vector3 = q[1]
		var h: Vector2 = q[2]
		var clash := func(o: Vector3, m: float) -> bool:
			var v := (o - p) * Vector3(1, 0, 1)
			return absf(v.dot(x)) < h.x + m and absf(v.dot(z)) < h.y + m
		if busy.any(func(o: Vector3) -> bool: return clash.call(o, 2.2)) or stems.any(func(o: Vector3) -> bool: return clash.call(o, 0.9)) or _blanks.any(func(o: Blanks) -> bool: return o.near(p, x, h)):
			continue
		var xf := _bed(p, x, h)
		if xf != Transform3D.IDENTITY:
			# Вдоль стопки - её собственная ось x.
			return xf if q[3] == 0 else xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	var p := c + x * (long + 2.4 + half.x) + z * _blanks.size() * half.y * 2.1
	p.y = G.world.top(p.x, p.z)
	return Transform3D(Basis(x, Vector3.UP, z), p)  # тесно: за носом, как придётся


## Стволы, валуны и пни вокруг, дальше увиденного тоже.
static func _stems(c: Vector3, r: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var a := Flora.cell(c - Vector3(r, 0, r))
	var b := Flora.cell(c + Vector3(r, 0, r))
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			var k := Vector2i(i, j)
			for it: Dictionary in G.flora._near[k].items if G.flora._near.has(k) else G.flora.items_of(k):
				if FloraDefs.LIST[it.k].t in ["tree", "rock"] and not G.flora.gone.has(it.id):
					out.append(it.p)
			for id: String in G.flora._stump_cells.get(k, []):
				out.append(G.flora.stumps[id].it.p)
	return out


## Ровно ли и пусто ли на прямоугольнике h вокруг p. Отдаёт место по склону; единица - не годится.
func _bed(p: Vector3, x: Vector3, h: Vector2) -> Transform3D:
	var z := x.cross(Vector3.UP)
	var y := {}
	var low := INF
	var top := -INF
	for a: int in [-1, 0, 1]:
		for b: int in [-1, 0, 1]:
			var q := p + x * h.x * a + z * h.y * b
			if G.world.water_level(q.x, q.z) > -900.0:
				return Transform3D.IDENTITY
			y[Vector2i(a, b)] = G.world.top(q.x, q.z)
			low = minf(low, y[Vector2i(a, b)])
			top = maxf(top, y[Vector2i(a, b)])
	var run := Vector3(h.x * 2.0, float(y[Vector2i(1, 0)]) - float(y[Vector2i(-1, 0)]), 0)
	var side := Vector3(0, float(y[Vector2i(0, 1)]) - float(y[Vector2i(0, -1)]), h.y * 2.0)
	if top - low > 0.16 * (h.x + h.y) or absf(run.y) > h.x * 0.34 or absf(side.y) > h.y * 0.34:
		return Transform3D.IDENTITY
	p.y = y[Vector2i(0, 0)]
	for id in G.build.structure.near(p + Vector3(0, 0.6, 0), maxf(h.x, h.y) + 0.8):
		var o: Build.Piece = G.build.parts.get(id)
		if o == null:
			continue
		var v := (o.xf.origin - p) * Vector3(1, 0, 1)
		var r := maxf(o.size.x, o.size.z) * 0.5
		if absf(v.dot(x)) < h.x + minf(r, 3.0) + 0.5 and absf(v.dot(z)) < h.y + minf(r, 3.0) + 0.5:
			return Transform3D.IDENTITY
	for f: Fire in G.fires.list:
		if f.host == null and G.flat(f.global_position - p).length() < h.length() + 2.0:
			return Transform3D.IDENTITY
	var ax := (x * run.x + Vector3(0, run.y, 0)).normalized()
	var az := (z * side.z + Vector3(0, side.y, 0)).normalized()
	var up := az.cross(ax).normalized()
	return Transform3D(Basis(ax, up, ax.cross(up)), p)


func unstack(_item: String) -> void:
	stack(yard.ready)


## Стопка заготовок: твёрдая, её обходят, а взгляд на неё говорит, что это и сколько.
class Blanks extends StaticBody3D:
	const THICK := 0.19
	var item := "rib"
	var yard: Shipyard
	var place := Transform3D.IDENTITY
	var half := Vector2.ONE
	var _key := 0

	func _init() -> void:
		collision_layer = G.LAYER_BUILD
		collision_mask = 0
		add_to_group("hurdle")

	func _enter_tree() -> void:
		global_transform = place
		Person.clear_out(place * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)), Vector3(half.x, 2.0, half.y))

	func hurdle() -> Array:
		if not is_inside_tree():
			return []
		var x := (place.basis.x * Vector3(1, 0, 1)).normalized()
		return Detour._slab(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), place.origin), half.x, half.y, "")

	## Заденет ли её прямоугольник h вокруг p.
	func near(p: Vector3, x: Vector3, h: Vector2) -> bool:
		var v := (place.origin - p) * Vector3(1, 0, 1)
		var along := absf(place.basis.x.dot(x)) > 0.7
		return absf(v.dot(x)) < h.x + (half.x if along else half.y) + 0.7 and absf(v.dot(x.cross(Vector3.UP))) < h.y + (half.y if along else half.x) + 0.7

	func lay(list: Array) -> void:
		var key := hash(list.map(func(r: Dictionary) -> Array: return [r.item, r.size, r.data]))
		if key == _key:
			return
		_key = key
		for c in get_children():
			c.queue_free()
		for o: int in get_shape_owners():
			remove_shape_owner(o)
		for i in list.size():
			var r: Dictionary = list[i]
			var size := G.vec(r.size)
			var n := Node3D.new()
			if r.item == "rib":
				# Плашмя, килевым концом к судну.
				n.transform = Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.BACK).orthonormalized(), Vector3(size.y * 0.5 - half.x, THICK * (i + 0.5), 0))
			else:
				n.transform = Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5, (i - (list.size() - 1) * 0.5) * maxf(size.z * 1.1, 0.4)))
			Joinery.look(r.item, size, r.data, n)
			add_child(n)
			var p := Build.Piece.new()
			p.item = r.item
			p.size = size
			p.data = r.data
			var own := create_shape_owner(self)
			shape_owner_set_transform(own, n.transform)
			for s in G.build.solids(p):
				shape_owner_add_shape(own, s)

	func hail(a: Acts) -> void:
		var n := {"rib": 0, "mast": 0}
		for r: Dictionary in yard.ready:
			n[r.item] = int(n.get(r.item, 0)) + 1
		a.label = Lang.t("Заготовки для судна. Шпангоутов: %d, мачт: %d") % [int(n.rib), int(n.mast)]
		a.list.append(Acts.act(Lang.t("Как идёт постройка"), "@talk", "", 0.0, func() -> void: G.hud.open("ship", yard.s)))


func _exit_tree() -> void:
	jobs.clear()
