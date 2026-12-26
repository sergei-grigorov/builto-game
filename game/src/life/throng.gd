class_name Throng
extends RefCounted
## Прохожие большого города: выходят из домов, идут по улицам в гости и на площадь, стоят и разговаривают. Издали это просто
## фигурки одним множеством, а подойдёшь - на месте фигурки обычный житель, с которым можно поговорить.

const MOST: Array[int] = [18, 32, 48]  # сколько прохожих сразу, по качеству картинки
const REAL: Array[int] = [2, 4, 6]  # сколько из них рядом с игроком - настоящие
const SEE := 130.0
const NEAR := 12.0
const AWAY := 18.0
const BODY: Array[String] = ["man0", "man1", "man2", "woman0", "woman1", "smith", "sailor"]
const TRADE: Array[String] = ["trader", "builder", "weaver", "fisher", "hunter", "smith", "farmer"]

static var _figure: Dictionary = {}  # тело -> сетка для множества


class Walker:
	var i := 0  # номер жителя: по нему имя, лицо и одежда
	var body := 0
	var role := "builder"
	var size := 1.0
	var dress := Color()  # то, что уходит в шейдер
	var at := Vector3.ZERO
	var yaw := 0.0
	var way := PackedVector3Array()
	var k := 0
	var state := "in"  # in - дома, walk - идёт, talk - стоит и разговаривает
	var t := 0.0
	var foot := 0.0  # до следующей пробы высоты
	var from_y := 0.0
	var to_y := 0.0
	var spot := -1
	var q: Person = null
	var mind: Stroll = null


class Stroll extends Brain:
	var w: Walker
	var crowd: Throng
	var _slow := 0.0
	var _was := Vector3.INF

	func drive(q: Person, dt: float) -> Array:
		w.at = q.global_position
		w.yaw = q._yaw
		if w.state == "talk":
			w.t -= dt
			var o := crowd.mate(w)
			if o:
				var d := o.at - w.at
				q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 5.0))
			if w.t < 0.0:
				crowd.send(w)
			return [Vector3.ZERO, 0.0]
		if w.k >= w.way.size():
			crowd.arrive(w)
			return [Vector3.ZERO, 0.0]
		var to := Brain.to(q, w.way[w.k])
		if to.length() < 0.7:
			w.k += 1
			return [to, 1.35]
		_slow += dt
		if _slow > 1.5:
			if _was != Vector3.INF and _was.distance_to(w.at) < 0.4:
				w.k += 1  # упёрся: к следующему углу
			_was = w.at
			_slow = 0.0
		return [to, 1.35]

	## Обидели - дальше он обычный житель деревни, со всеми последствиями.
	func hurt(q: Person, _who: Node3D) -> void:
		q.guest = false
		q.brain = null


var walkers: Array[Walker] = []
var town: Quarter.Town = null
var node: Node3D = null
var _mm: Array[MultiMeshInstance3D] = []
var _star: AStar3D = null
var _doors := PackedInt32Array()
var _posts := PackedInt32Array()  # узлы вокруг площади, где стоят и разговаривают
var _made := 0  # сколько домов было, когда размечали улицы
var _busy := false
var _t := 0.0
var _turn := 0


# --- фигурки


## Простое тело с пометкой у каждой вершины: какой это брусок и на какой высоте у него сустав.
static func figure(body: String) -> ArrayMesh:
	if _figure.has(body):
		return _figure[body]
	var a := G.people(body + "_far").surface_get_arrays(0)
	var joints: PackedVector3Array = G.people(body).get_meta("joints")
	var rig: Array = G.meta.rig
	var bones: Variant = a[Mesh.ARRAY_BONES]
	var heft: Variant = a[Mesh.ARRAY_WEIGHTS]
	var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var per: int = bones.size() / n
	var uv := PackedVector2Array()
	uv.resize(n)
	for v in n:
		var best := 0
		for j in per:
			if heft[v * per + j] > heft[v * per + best]:
				best = j
		var b: String = rig[int(bones[v * per + best])]
		var side := 1.0 if b.ends_with("L") else -1.0
		if b.begins_with("leg") or b.begins_with("shin") or b.begins_with("foot"):
			uv[v] = Vector2(side, joints[rig.find("legL" if side > 0.0 else "legR")].y)
		elif b.begins_with("arm") or b.begins_with("fore") or b.begins_with("hand"):
			uv[v] = Vector2(-2.0 * side, joints[rig.find("armL" if side > 0.0 else "armR")].y)
	a[Mesh.ARRAY_TEX_UV2] = uv
	a[Mesh.ARRAY_BONES] = null
	a[Mesh.ARRAY_WEIGHTS] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_figure[body] = m
	return m


static func _pack(c: Color) -> float:
	return float(c.r8 * 65536 + c.g8 * 256 + c.b8)


## Одежда и рост те же, что даст Person.setup жителю с этим номером.
static func dress(w: Walker, v: Dictionary, i: int) -> void:
	w.i = i
	w.role = TRADE[i % TRADE.size()]
	var s := hash([v.id, i])
	var woman := s % 2 == 0
	w.body = [3, 4, 3][(s / 23) % 3] if woman else {"farmer": 2, "smith": 5, "fisher": 6}.get(w.role, (s / 23) % 3)
	var pal: Array = Folk.STYLE[v.style].cloth
	var look := BODY[w.body]
	var suit: Array = Person.UNIFORM.get(look, [])
	w.dress = Color(float(absi(s) % 100) / 100.0, _pack(Color(suit[0]) if suit else Person.top(s, look, pal)), _pack(Color(suit[1]) if suit else Person.legwear(s, woman)), _pack(Person.mane(s, v)))
	w.size = lerpf(0.94, 1.04, float((s / 19) % 100) / 100.0)


# --- улицы


## Разметить, где ходят: улица перед каждым домом, двери, площадь. Считается в рабочем потоке.
func _survey() -> void:
	_busy = true
	var v := town.v
	_made = (v.lots as Array).size()
	var job := {"lots": (v.lots as Array).duplicate(true), "fire": v.fire, "a0": v.a0, "port": v.port.xf if v.has("port") else null, "plots": []}
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if not v.done[i] in ["fire", "wall", "pier", "port", "mend"] and not Folk.FLEET.has(v.done[i]):
			job.plots.append([v.plots[i][0], v.plots[i][2], 4.4 if v.done[i] in ["hall", "barrack", "tall", "tower3", "manor", "belfry", "store", "pub", "stone2", "stone3"] else 3.4])
	for e: Array in v.get("acres", []):
		if int(e[5]) == 0:
			job.plots.append([e[0], e[1], minf(e[3], e[4]) * 0.45])
	var whose := town
	G.job(func() -> void:
		var net := chart(job)
		(func() -> void:
			_busy = false
			if whose == town:
				_star = net.star
				_doors = net.doors
				_posts = net.posts).call_deferred())


static func chart(job: Dictionary) -> Dictionary:
	var star := AStar3D.new()
	var doors := PackedInt32Array()
	var posts := PackedInt32Array()
	var at := PackedVector3Array()
	var lots: Array = job.lots
	var w := G.world
	var add := func(p: Vector3) -> int:
		p.y = w.top(p.x, p.z)
		star.add_point(at.size(), p)
		at.append(p)
		return at.size() - 1
	var back: Array[Transform3D] = []
	var half: Array[Vector2] = []
	for l: Array in lots:
		back.append(Quarter.xf(l).affine_inverse())
		half.append(Quarter.size_of(l[4]) * 0.5 + Vector2(0.45, 0.45) if not (l[4] as String).begins_with("pgate") else Vector2(-1, -1))  # в ворота проходят
	for i in lots.size():
		var f := Quarter.xf(lots[i])
		add.call(f * Vector3(0, 0, -6.4))
	# Переулок сбоку от дома: его устье и задний двор, через который выходят на соседнюю улицу.
	for i in lots.size():
		var f := Quarter.xf(lots[i])
		for s: float in [-6.1, 6.1]:
			var side := f * Vector3(s, 0, 0)
			var free := true
			for j in lots.size():
				if j != i and absf(side.x - float(lots[j][0])) + absf(side.z - float(lots[j][2])) < 14.0:
					var o := back[j] * side
					free = free and not (absf(o.x) < half[j].x + 0.4 and absf(o.z) < half[j].y)
			if free:
				add.call(f * Vector3(s, 0, -6.4))
				add.call(f * Vector3(s, 0, 4.3))
	var fire: Vector3 = job.fire
	for i in 8:
		var a := TAU * i / 8.0
		posts.append(add.call(fire + Vector3(cos(a), 0, sin(a)) * 5.6))
	# Главная улица.
	var main := G.arr_xf(job.port) if job.port != null else Transform3D(Basis(Vector3.UP, float(job.a0)), fire)
	if lots.size() > 20:
		var near := INF
		var far := -INF
		for l: Array in lots:
			var z := (main.affine_inverse() * Vector3(l[0], l[1], l[2])).z
			near = minf(near, z)
			far = maxf(far, z)
		var z := near
		while z < far:
			add.call(main * Vector3(0, 0, z))
			z += 8.0
	var clear := func(a: Vector3, b: Vector3) -> bool:
		var mid := (a + b) * 0.5
		for i in lots.size():
			if absf(mid.x - float(lots[i][0])) + absf(mid.z - float(lots[i][2])) > 26.0:
				continue
			if _cuts(back[i] * a, back[i] * b, half[i]):
				return false
		for q: Array in job.plots:
			if Geometry2D.get_closest_point_to_segment(Vector2(q[0], q[1]), Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(Vector2(q[0], q[1])) < float(q[2]):
				return false
		if Geometry2D.get_closest_point_to_segment(Vector2(fire.x, fire.z), Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(Vector2(fire.x, fire.z)) < 1.6:
			return false
		var last := a.y
		for k in range(1, 5):
			var p := a.lerp(b, k / 4.0)
			var h := w.height(p.x, p.z)
			if w.water_level(p.x, p.z) > h - 0.1 or absf(h - last) > a.distance_to(b) * 0.25 * 0.9:
				return false
			last = h
		return true
	for i in at.size():
		for j in range(i + 1, at.size()):
			if absf(at[i].x - at[j].x) + absf(at[i].z - at[j].z) < 32.0 and at[i].distance_to(at[j]) < 23.0 and clear.call(at[i], at[j]):
				star.connect_points(i, j)
	# Двери: только там, где к ним не надо карабкаться на высокий цоколь.
	for i in lots.size():
		var l: Array = lots[i]
		if int(l[6]) == 1 and Ruins.stage(l[4]) < 0 and float(l[1]) - at[i].y < 0.8 and not star.get_point_connections(i).is_empty():
			var p := Quarter.xf(l) * Vector3(0, 0.05, -Quarter.size_of(l[4]).y * 0.5 - 0.2)
			star.add_point(at.size(), p)
			at.append(p)
			star.connect_points(i, at.size() - 1)
			doors.append(at.size() - 1)
	# Берём самый большой связный кусок улиц: из отрезанных дворов никуда не дойти.
	var group := {}
	var best := {}
	for d in doors:
		if group.has(d):
			continue
		var part := {}
		var front := [d]
		while not front.is_empty():
			var i: int = front.pop_back()
			if not part.has(i):
				part[i] = true
				group[i] = true
				front.append_array(Array(star.get_point_connections(i)))
		if part.size() > best.size():
			best = part
	var ours := func(i: int) -> bool: return best.has(i)
	return {"star": star, "doors": PackedInt32Array(Array(doors).filter(ours)), "posts": PackedInt32Array(Array(posts).filter(ours))}


## Проходит ли отрезок через прямоугольник дома (в осях дома).
static func _cuts(a: Vector3, b: Vector3, h: Vector2) -> bool:
	return AABB(Vector3(-h.x, -50.0, -h.y), Vector3(h.x * 2.0, 100.0, h.y * 2.0)).intersects_segment(Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z)) != null


# --- кто где


## Сколько народу на улицах в этот час.
func want() -> int:
	var v := town.v
	if v.has("empty") or _star == null:
		return 0
	var h := G.sky.hour()
	var k := 1.0 if h > 7.0 and h < 19.0 else 0.6 if h > 5.6 and h < 21.5 else 0.10
	if Folk.storm():
		k *= 0.25
	if v.has("ebb"):
		k *= clampf(float(v.pop) / maxf(1.0, float(v.ebb.n)), 0.0, 1.0)
	return int(minf(MOST[clampi(G.opt.get("quality", 1), 0, 2)], Ruins.alive(v) * 0.45) * k)


func tick(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 0.5
		_choose()
		if town and not _busy and (_star == null or absi((town.v.get("lots", []) as Array).size() - _made) > 2):
			_survey()
		if town and _star:
			_stir()
	if town == null:
		return
	var me := G.player.global_position
	for w in walkers:
		if w.q:
			if not is_instance_valid(w.q) or w.q.is_queued_for_deletion() or w.q.brain != w.mind:
				_gone(w)
			elif w.at.distance_squared_to(me) > AWAY * AWAY:
				_fold(w)
			continue
		if w.state == "in":
			w.t -= dt
		elif w.state == "talk":
			w.t -= dt
			var o := mate(w)
			if o:
				w.yaw = lerp_angle(w.yaw, atan2(w.at.x - o.at.x, w.at.z - o.at.z), minf(1.0, dt * 4.0))
			if w.t < 0.0:
				send(w)
		elif w.state == "walk":
			_step(w, dt)
	_real(me)
	_draw(me)


## Город, у которого есть толпа: ближайший из больших.
func _choose() -> void:
	var me := G.flat(G.player.global_position)
	var best: Quarter.Town = null
	var bd := SEE + 90.0
	for id: String in G.folk.quarter.towns:
		var t: Quarter.Town = G.folk.quarter.towns[id]
		var d := me.distance_to(G.flat(t.v.p))
		if d < bd and (t.v.get("lots", []) as Array).size() >= 12 and not t.v.has("empty"):
			bd = d
			best = t
	if best == town and (town == null or is_instance_valid(node)):
		return
	clear()
	town = best
	if town == null:
		return
	node = Node3D.new()
	G.folk.add_child(node)
	var most: int = MOST[clampi(G.opt.get("quality", 1), 0, 2)]
	for b in BODY:
		var n := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = figure(b)
		mm.instance_count = most
		mm.visible_instance_count = 0
		n.multimesh = mm
		n.material_override = G.mat("crowd")
		n.set_instance_shader_parameter("skin", Folk.STYLE[town.v.style].skin * 0.96)
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		n.custom_aabb = AABB(town.v.p - Vector3(150, 40, 150), Vector3(300, 90, 300))
		Shade.cast(n, true)
		node.add_child(n)
		_mm.append(n)


func clear() -> void:
	for w in walkers:
		_fold(w)
	walkers.clear()
	_mm.clear()
	if is_instance_valid(node):
		node.queue_free()
	node = null
	town = null
	_star = null
	_made = 0


## Дважды в секунду: выпустить недостающих, лишних отправить по домам.
func _stir() -> void:
	if _doors.size() < 4:
		return
	var n := want()
	var first := walkers.is_empty()
	while walkers.size() < n:
		var w := Walker.new()
		dress(w, town.v, 1000 + walkers.size() * 7)
		walkers.append(w)
	var out := 0
	for w in walkers:
		out += int(w.state != "in")
	for w in walkers:
		if out >= n:
			break
		if w.state == "in" and (w.t <= 0.0 or first):
			_emerge(w, first)
			out += 1
			if not first and out % 3 == 0:
				break


## Выйти из дома; first - игрок только подошёл к городу, люди уже на полпути.
func _emerge(w: Walker, first: bool) -> void:
	var me := G.player.global_position
	var best := -1
	for i in 6:
		var d: int = _doors[G.rng.randi() % _doors.size()]
		var p := _star.get_point_position(d)
		var far := p.distance_to(me)
		if far < 80.0 and far > 7.0:
			best = d
			break
		if best < 0 or far < _star.get_point_position(best).distance_to(me):
			best = d
	w.at = _star.get_point_position(best)
	w.from_y = w.at.y
	w.to_y = w.at.y
	send(w)
	if first and w.state == "walk" and w.way.size() > 2:
		w.k = 1 + G.rng.randi() % (w.way.size() - 1)
		w.at = w.way[w.k - 1].lerp(w.way[w.k], G.rng.randf())
		w.at.y = G.world.top(w.at.x, w.at.z)
		w.from_y = w.at.y
		w.to_y = w.at.y


## Новое дело: к кому-нибудь в гости или на площадь поговорить.
func send(w: Walker) -> void:
	w.spot = -1
	var to := -1
	if _posts.size() > 1 and G.rng.randf() < 0.30 and G.sky.hour() < 21.0 and G.sky.hour() > 7.0:
		w.spot = G.rng.randi() % _posts.size()
		to = _posts[w.spot]
	elif G.sky.hour() > 21.0 or G.sky.hour() < 5.6 or Folk.storm():
		# Поздно или льёт: в ближайшую дверь.
		for d in _doors:
			if to < 0 or _star.get_point_position(d).distance_squared_to(w.at) < _star.get_point_position(to).distance_squared_to(w.at):
				to = d
	else:
		var me := G.player.global_position
		for i in 5:
			to = _doors[G.rng.randi() % _doors.size()]
			if _star.get_point_position(to).distance_to(me) < 95.0:
				break
	var ids := _star.get_id_path(_star.get_closest_point(w.at), to)
	var way := PackedVector3Array()
	for id in ids:
		way.append(_star.get_point_position(id))
	if way.size() < 2:
		w.state = "in" if w.q == null else "talk"
		w.t = 4.0
		return
	# Каждый держится своей стороны улицы; в узких переулках - посередине.
	var side := (float(w.i % 9) - 4.0) * 0.28
	for i in range(1, way.size() - 1):
		if ids[i] >= _made:
			continue
		var d := (way[i + 1] - way[i - 1]) * Vector3(1, 0, 1)
		way[i] += d.normalized().rotated(Vector3.UP, PI * 0.5) * side
	w.way = way
	w.k = 0
	w.state = "walk"
	w.foot = 0.0


## Дошёл: в дом или встал поговорить.
func arrive(w: Walker) -> void:
	if w.spot >= 0:
		w.state = "talk"
		w.t = G.rng.randf_range(9.0, 26.0)
		var o := mate(w)
		if o:
			o.t = maxf(o.t, 8.0)
			if w.q == null and w.at.distance_to(o.at) < 0.7:
				w.at += Vector3(cos(float(w.i)), 0, sin(float(w.i))) * 0.9
		return
	_fold(w)
	w.state = "in"
	w.t = G.rng.randf_range(4.0, 25.0)
	if G.rng.randf() < 0.5:
		dress(w, town.v, 1000 + (w.i - 1000 + 7 * walkers.size()) % 2800)


## С кем стоит на том же месте.
func mate(w: Walker) -> Walker:
	for o in walkers:
		if o != w and o.state == "talk" and o.spot == w.spot and o.at.distance_squared_to(w.at) < 9.0:
			return o
	return null


func _step(w: Walker, dt: float) -> void:
	if w.k >= w.way.size():
		arrive(w)
		return
	var to := (w.way[w.k] - w.at) * Vector3(1, 0, 1)
	var d := to.length()
	var go := 1.3 * w.size * dt
	if d < maxf(0.25, go):
		w.k += 1
		return
	w.yaw = lerp_angle(w.yaw, atan2(-to.x, -to.z), minf(1.0, dt * 6.0))
	w.at += to / d * go
	w.foot -= go
	if w.foot <= 0.0:
		# Высоту земли спрашиваем раз в полтора метра, между ними - по прямой.
		w.foot += 1.5
		var p := w.at + to / d * minf(1.5, d)
		w.from_y = w.to_y
		w.to_y = maxf(G.world.top(p.x, p.z), w.way[w.k].y if w.k == w.way.size() - 1 and d < 3.5 and w.spot < 0 else -999.0)
	w.at.y = lerpf(w.to_y, w.from_y, clampf(w.foot / 1.5, 0.0, 1.0))


# --- вблизи - настоящий человек


func _real(me: Vector3) -> void:
	if walkers.is_empty():
		return
	_turn = (_turn + 1) % walkers.size()
	var w := walkers[_turn]
	if w.state == "in" or w.q or w.at.distance_to(me) > NEAR or w.state == "walk" and w.k >= w.way.size() - 1:
		return
	var n := 0
	for o in walkers:
		n += int(o.q != null)
	if n >= REAL[clampi(G.opt.get("quality", 1), 0, 2)]:
		return
	w.mind = Stroll.new()
	w.mind.w = w
	w.mind.crowd = self
	w.q = Brain.spawn(town.v, w.i, w.role, w.at, w.mind)
	w.q.pname = Person.name_of(town.v, w.i)
	w.q.global_position = w.at + Vector3(0, 0.06, 0)
	w.q._yaw = w.yaw
	w.q.rotation.y = w.yaw
	w.q.reset_physics_interpolation()


## Снова фигурка.
func _fold(w: Walker) -> void:
	if w.q and is_instance_valid(w.q) and w.q.brain == w.mind and w.q.is_inside_tree():
		w.at = w.q.global_position
		w.yaw = w.q._yaw
		if G.folk:
			G.folk.people.erase(w.q)
		w.q.queue_free()
	w.q = null
	w.mind = null
	w.from_y = w.at.y
	w.to_y = w.at.y
	w.foot = 0.0


## Человек ушёл с игроком, убит или стал обычным жителем: на улицу выйдет кто-то другой.
func _gone(w: Walker) -> void:
	w.q = null
	w.mind = null
	w.state = "in"
	w.t = 60.0
	dress(w, town.v, 1000 + (w.i - 1000 + 7 * walkers.size()) % 2800)


func _draw(me: Vector3) -> void:
	var n: Array[int] = [0, 0, 0, 0, 0]
	for w in walkers:
		if w.q or w.state == "in" or w.at.distance_squared_to(me) > SEE * SEE:
			continue
		var mm := _mm[w.body].multimesh
		if n[w.body] >= mm.instance_count:
			continue
		var c := w.dress
		if w.state == "talk":
			c.r = -c.r - 0.001
		mm.set_instance_transform(n[w.body], Transform3D(Basis(Vector3.UP, w.yaw).scaled(Vector3.ONE * w.size), w.at))
		mm.set_instance_custom_data(n[w.body], c)
		n[w.body] += 1
	for i in 5:
		_mm[i].multimesh.visible_instance_count = n[i]
