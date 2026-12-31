class_name Loose
extends Node3D
## Вещи, которые лежат и падают: от ягоды до бревна. Дальние хранятся записями без тел.
## Метка own - вещь деревенская: обломок её дома или то, что житель сам нёс и выронил. За такое доброго имени не дают.

const LIMIT := 160
const FAR := 52.0

var _far: Array[Dictionary] = []
var _tick := 0.0
var litter := Litter.new()
var spill := Spill.new()


func _ready() -> void:
	add_child(litter, false, Node.INTERNAL_MODE_BACK)  # среди вещей его не видно
	add_child(spill, false, Node.INTERNAL_MODE_BACK)
	var rock := G.mesh(Items.get_def("boulder").get("m", "boulder"))
	if rock != null:
		G.job(func() -> void: G.ripen([LooseItem.hull(rock, 1.0)]))  # к первому обвалу форма уже есть
	_samples = ["stone", "flint", "stick", "firewood", "bark", "resin"]


var _samples: Array[String] = []  # чьи образцы для россыпи ещё не сняты: первый снимок стоит целой вещи с телом, и посреди обвала ему не место


var _soon: Array[Array] = []  # [что, где, скорость, деревенское ли]


## Бросить на землю мелочь, которой сразу много: ветки упавшего дерева, камни обвала. Поодаль она летит россыпью, см. Spill, у ног игрока -
## настоящими вещами, по одной за кадр. lazy - никто, кроме игрока, её здесь не ищет.
func later(st: Dictionary, p: Vector3, vel := Vector3.ZERO, own := false, lazy := false) -> void:
	if vel == Vector3.ZERO:
		vel = Vector3(G.rng.randf_range(-0.8, 0.8), 1.2, G.rng.randf_range(-0.8, 0.8))
	if not spill.take(st, p, vel, own, lazy):
		real(st, p, vel, own)


func real(st: Dictionary, p: Vector3, vel: Vector3, own: bool) -> void:
	_soon.append([st, p, vel, own])


const HOLD := 1500  # мс: дольше формы не ждём, дальше её вылепит кадр


## Родить тело не раньше, чем подойдёт очередь: сколько бы их ни просили разом, за кадр - одно на всех. ripe - готово ли то, без чего ему
## рано: неготовое пропускает других вперёд.
func next(fn: Callable, ripe := Callable()) -> void:
	_soon.append([fn, ripe, Time.get_ticks_msec() + HOLD])


func _shed() -> void:
	var i := 0
	while i < _soon.size() and _soon[i][0] is Callable and (_soon[i][1] as Callable).is_valid() and Time.get_ticks_msec() < int(_soon[i][2]) and not _soon[i][1].call():
		i += 1
	if i >= _soon.size():
		return
	var q: Array = _soon.pop_at(i)
	if q[0] is Callable:
		(q[0] as Callable).call()
		return
	var b := drop(q[0], q[1], q[2])
	if q[3]:
		b.set_meta("own", true)


func size_of(st: Dictionary) -> Vector3:
	var d: Dictionary = Items.get_def(st.id)
	if st.id in ["keel", "rib", "mast"]:
		return Yard.size_of(st)
	if st.id == "lograft":
		return Rafting.size_of(st)
	if Stock.has(st.id):
		return Stock.SIZE[st.id]
	if Props.has(st.id):
		var z := Props.size(st.id)
		return Vector3(float(st.g[0]), z.y, float(st.g[1])) if st.has("g") else z
	if st.id == "trestle":
		return Camp.size_of(float(st.get("k", 2)))
	if d.has("part") and not d.part.get("real", false) and str(d.m).begins_with("p_"):
		var s: Vector3 = d.part.size
		if st.has("l"):
			s.x = st.l
		return s
	var m: Mesh = G.mesh(d.get("m", st.id))
	if m == null:
		return Vector3.ONE * 0.15
	var a := m.get_aabb().size
	return Vector3(maxf(a.x, 0.09), maxf(a.y, 0.07), maxf(a.z, 0.09)) * float(st.get("s", 1.0))


func spawn(st: Dictionary, xf: Transform3D, vel: Vector3, still := false) -> LooseItem:
	if st.id == Burden.ID:
		# Груз навалом сам по себе не вещь: падает то, что в нём лежало.
		var last: LooseItem = null
		for q: Dictionary in st.get("load", []):
			last = spawn(q.duplicate(), xf.translated(Vector3(G.rng.randf_range(-0.3, 0.3), 0.05, G.rng.randf_range(-0.3, 0.3))), vel, still)
		return last
	Laps.made(&"вещь")
	var b := LooseItem.new()
	b.setup(st, size_of(st))
	b.freeze = still  # до входа в мир: иначе физика заводит падающее тело и тут же переделывает
	add_child(b)
	b.global_transform = xf
	b.reset_physics_interpolation()
	b.linear_velocity = vel
	var z := b._size
	if z.y > maxf(z.x, z.z) * 2.4 and absf(xf.basis.y.normalized().y) > 0.9:
		# Лопата или весло стоймя не стоит: валится плашмя.
		b.angular_velocity = (xf.basis.x if z.z <= z.x else xf.basis.z).normalized() * 2.6
	if get_child_count() > LIMIT and G.player:
		# Убираем самое дальнее, а не самое старое: иначе вещи под ногами мигали бы.
		var old: LooseItem = null
		var bd := 12.0
		for c: Node in get_children():
			var q := c as LooseItem
			if q and q != b and not q.is_queued_for_deletion() and q.global_position.distance_to(G.player.global_position) > bd:
				bd = q.global_position.distance_to(G.player.global_position)
				old = q
		if old:
			_put_away(old)
	return b


## Тело убрать, запись оставить: вернётся, когда игрок подойдёт.
func _put_away(b: LooseItem) -> void:
	_far.append({"st": b.st, "xf": b.global_transform, "still": b.freeze, "own": b.has_meta("own")})
	b.set_meta("far", true)
	b.queue_free()


## Лежачая вещь далеко: только запись.
func away(st: Dictionary, xf: Transform3D, own: bool) -> void:
	_far.append({"st": st, "xf": xf, "still": true, "own": own})


## Кто лежит в этом объёме или касается его.
func lying(box: AABB) -> Array[LooseItem]:
	var out: Array[LooseItem] = []
	for c: Node in get_children():
		var q := c as LooseItem
		if q and q.freeze and not q.is_queued_for_deletion() and box.grow(q.size().length() * 0.5).has_point(q.global_position):
			out.append(q)
	return out


## Из-под низа что-то забрали: лежавшее сверху просыпается и падает.
func stir(at: Vector3, r: float) -> void:
	var since := Laps.open()
	_stir(at, r)
	Laps.shut(&"вещи просыпаются", since)


func _stir(at: Vector3, r: float) -> void:
	for c: Node in get_children():
		var q := c as LooseItem
		if q and q.freeze and not q.is_queued_for_deletion() and q.global_position.y > at.y + 0.05 and q.global_position.distance_to(at) < r + q.size().length() * 0.5:
			q.wake()


var _under: Array = []  # [место, радиус, сколько ещё ждать]: здесь ушла опора


## Под этим местом опоры больше нет: пень выкорчевали, землю выкопали, дерево спилили. Кто на ней лежал, проснётся, когда новая земля
## встанет: раньше он провалился бы сквозь старую или так и остался висеть.
func undercut(p: Vector3, r: float) -> void:
	_under.append([p, r, 6])


func _undercut() -> void:
	for i in range(_under.size() - 1, -1, -1):
		var u: Array = _under[i]
		u[2] = int(u[2]) - 1
		if G.terrain.digging(Flora.cell(u[0])) and int(u[2]) > 0:
			continue
		_under.remove_at(i)
		for c: Node in get_children():
			var b := c as LooseItem
			if b and b.freeze and not b.is_queued_for_deletion() and absf(b.global_position.y - (u[0] as Vector3).y) < 6.0:
				var h := b.along() * 0.5
				if G.flat(Geometry3D.get_closest_point_to_segment(u[0], b.global_position - h, b.global_position + h) - (u[0] as Vector3)).length() < float(u[1]):
					b.wake()


var _turn := 0


## Раз в полсекунды - одна лежащая вещь: держит ли её ещё что-нибудь. Опору могли убрать вдали или без нас: в записи, пока игрока не было,
## отъехавшей телегой, отошедшим человеком.
func _tend(here: Array[LooseItem]) -> void:
	for i in mini(here.size(), 24):
		_turn += 1
		var b := here[_turn % here.size()]
		if b.freeze and not b.sure() and (b.settled_ground() or b.buried()):
			b.tend()
			return


## Куда положить длинную вещь, чтобы она не вошла в постройку: чуть выше, повёрнута вокруг base или сдвинута. Свободна и так - туда же.
static func clear_of(st: Dictionary, xf: Transform3D, base: Vector3) -> Transform3D:
	var size := G.loose.size_of(st)
	var tries := [xf]
	for up: float in [0.35, 0.7]:
		var y := xf.basis.x.normalized() * size.x * 0.5
		var a := xf.origin - y
		var b := xf.origin + y + Vector3(0, up * 2.0, 0)
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP).normalized()
		tries.append(Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5))
	for turn: float in [0.15, -0.15, 0.3, -0.3, 0.5, -0.5, 0.8, -0.8, 1.2, -1.2, 1.8, -1.8]:
		var q := Transform3D(Basis(Vector3.UP, turn) * xf.basis, base + (xf.origin - base).rotated(Vector3.UP, turn))
		var h := q.basis.x.normalized() * size.x * 0.5
		var a := q.origin - h
		var b := q.origin + h
		a.y = maxf(a.y, G.world.surface(a.x, a.z, a.y + 2.0) + size.y * 0.5 + 0.05)
		b.y = maxf(b.y, G.world.surface(b.x, b.z, b.y + 2.0) + size.y * 0.5 + 0.05)
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP).normalized()
		tries.append(Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5))
	for far: float in [0.6, 1.2, 2.0, 3.0]:
		for k in 8:
			tries.append(xf.translated(Vector3(cos(k * TAU / 8.0), 0.15, sin(k * TAU / 8.0)) * far))
	for q: Transform3D in tries:
		if depth_in(size, q) < 0.03:
			return q
	return xf


## Насколько глубоко лежачий кругляк или брус вошёл в постройку, м.
static func depth_in(size: Vector3, xf: Transform3D) -> float:
	var b := BoxShape3D.new()
	b.size = Vector3(size.x * 0.98, size.y * 0.72, size.z * 0.72)  # чуть меньше самого бревна: касаться можно
	var u := PhysicsShapeQueryParameters3D.new()
	u.shape = b
	u.transform = xf.orthonormalized()
	u.collision_mask = G.LAYER_BUILD
	var pts := G.loose.get_world_3d().direct_space_state.collide_shape(u, 16)
	var most := 0.0
	for i in range(0, pts.size(), 2):
		most = maxf(most, pts[i].distance_to(pts[i + 1]) + 0.03)
	return most


func drop(st: Dictionary, p: Vector3, vel := Vector3.ZERO) -> LooseItem:
	if vel == Vector3.ZERO:
		vel = Vector3(G.rng.randf_range(-0.8, 0.8), 1.2, G.rng.randf_range(-0.8, 0.8))
	return spawn(st, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), p), vel)


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"вещи", since)


func _each_frame(dt: float) -> void:
	_shed()
	if G.player != null:
		spill.step(dt)
	_tick -= dt
	if G.player == null:
		return
	# Обход - не чаще двух раз в секунду и по частям: полторы сотни вещей за один кадр были заметным рывком.
	if not _round.is_empty():
		_visit()
	elif _tick <= 0.0:
		_span = 0.5 - _tick
		_tick = 0.5
		_here.clear()
		for c: Node in get_children():
			_round.append(c.get_instance_id())
		_round.reverse()
		_slice = ceili(_round.size() / 12.0)
		if _round.is_empty():
			_rounded()
	elif not _samples.is_empty():
		var id: String = _samples.pop_back()
		if Items.has(id):
			Spill.kind({"id": id, "n": 1})
	elif not litter.step():
		_recall()


var _round: Array[int] = []  # кого в этом обходе ещё не смотрели
var _here: Array[LooseItem] = []
var _slice := 0
var _span := 0.5  # сколько прошло с прошлого обхода


func _visit() -> void:
	var pp := G.player.global_position
	for i in mini(_slice, _round.size()):
		var b := instance_from_id(_round.pop_back()) as LooseItem
		if b == null or b.is_queued_for_deletion() or not b.is_inside_tree():
			continue
		if b.global_position.distance_to(pp) > FAR:
			_put_away(b)
		elif b.global_position.y < -80.0:
			b.queue_free()
		else:
			Food.age(b.st, _span, b.global_position)
			_here.append(b)
			litter.sort(b)
			if b.packed.is_empty() and b._mi:
				# Дальше тень растаяла: в снимок теней вещь не идёт.
				var cast := b.global_position.distance_to(pp) < Shade.REACH + 3.0 + b._size.length()
				var live: bool = not b.sleeping and not b.freeze
				var want := (Shade.LIVE if live else Shade.LAYER) if cast else 0
				if want != b._mi.layers & (Shade.LAYER | Shade.LIVE):
					Shade.cast(b._mi, cast, false, live)
	if _round.is_empty():
		_rounded()


func _rounded() -> void:
	litter.gather()
	if not _under.is_empty():
		_undercut()
	var here: Array[LooseItem] = []
	for b: Variant in _here:
		if is_instance_valid(b) and not (b as LooseItem).is_queued_for_deletion() and (b as LooseItem).is_inside_tree():
			here.append(b)
	_here.clear()
	_tend(here)
	_back = _far.size()


var _back := 0  # сколько далёких записей ещё не смотрели


## Подошли к далёкой вещи - она снова тело, по одной за кадр.
func _recall() -> void:
	var pp := G.player.global_position
	_back = mini(_back, _far.size())
	for i in mini(_back, 60):
		_back -= 1
		if get_child_count() > LIMIT - 12:
			break
		var q: Dictionary = _far[_back]
		var p: Vector3 = (q.xf as Transform3D).origin
		if p.distance_to(pp) < FAR - 8.0 and G.terrain.loaded(p):
			_far.remove_at(_back)
			var b := spawn(q.st, q.xf, Vector3.ZERO, q.get("still", false))
			if q.get("own", false):
				b.set_meta("own", true)
			if b.freeze:
				b._settle.call_deferred()
			return


## Всё такое же рядом - одним движением.
func same_near(b: LooseItem, r: float) -> Array[LooseItem]:
	var out: Array[LooseItem] = [b]
	for c: Node in get_children():
		var q := c as LooseItem
		if q and q != b and not q.is_queued_for_deletion() and q.st.id == b.st.id and q.global_position.distance_to(b.global_position) < r and not q.st.has("l"):
			out.append(q)
	return out


func save() -> Array:
	var out := []
	for c: Node in get_children():
		var b := c as LooseItem
		if b and not b.is_queued_for_deletion():
			out.append([b.st, G.xf_arr(b.global_transform), b.freeze, b.has_meta("own")])
	out.append_array(spill.save())
	for q in _soon:
		if q[0] is Callable:
			continue  # глыба обвала ещё держится в своде
		out.append([q[0], G.xf_arr(Transform3D(Basis.IDENTITY, q[1])), false, q[3]])
	for q in _far:
		out.append([q.st, G.xf_arr(q.xf), q.get("still", false), q.get("own", false)])
	return out


## Есть ли над этим местом порода до самого верха земли.
static func _roofed(p: Vector3, top: float) -> bool:
	for i in ceili((top - p.y) / 0.4):
		if G.world.density(p + Vector3(0, 0.4 * i, 0)) > 0.2:
			return true
	return false


const LIGHT: Array[String] = ["stick", "firewood", "bark"]


## Провалилось ли это сквозь землю: лежит в сплошной породе, а хворост - и в пещере, где никто не копал. Своё в шахте остаётся в шахте.
static func _sunk(id: String, p: Vector3, top: float, dug: Dictionary) -> bool:
	if p.y > top - 1.5:
		return false
	if G.world.density(p) > 0.6:
		return true
	if not id in LIGHT or not _roofed(p, top):
		return false
	if dug.is_empty():
		dug[Vector3i.MAX] = true
		for k: Vector3i in G.world.edited():
			dug[k] = true
	var c := Vector3i((p / Terrain.CHUNK).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				if dug.has(c + Vector3i(x, y, z)):
					return false
	return true


func restore(a: Array) -> void:
	var dug := {}  # какие куски земли копали
	for q: Array in a:
		if Items.has(q[0].id):
			var at := G.arr_xf(q[1])
			var own: bool = q.size() > 3 and q[3]
			var top := G.world.top(at.origin.x, at.origin.z)
			var still: bool = q.size() > 2 and q[2]
			if str(q[0].id) == "arrow" and not own and at.origin.y < top - 1.5 and _roofed(at.origin, top):
				# В прежних версиях чужие стрелы пролетали сквозь землю и навсегда оставались в пещере под ней.
				at.origin.y = top + 0.1
				still = false
			elif _sunk(str(q[0].id), at.origin, top, dug):
				# Лежавшее в кучке и разбуженное проваливалось и не могло подняться, см. Litter._make.
				at.origin.y = top + 0.3
				still = false
			_far.append({"st": q[0], "xf": at, "still": still, "own": own})
