class_name Loose
extends Node3D
## Вещи, которые лежат и падают: от ягоды до бревна. Дальние хранятся записями без тел.
## Метка own - вещь деревенская: обломок её дома или то, что житель сам нёс и выронил. За такое доброго имени не дают.

const LIMIT := 160
const FAR := 52.0

var _far: Array[Dictionary] = []
var _tick := 0.0
var litter := Litter.new()


func _ready() -> void:
	add_child(litter, false, Node.INTERNAL_MODE_BACK)  # среди вещей его не видно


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


func spawn(st: Dictionary, xf: Transform3D, vel: Vector3) -> LooseItem:
	var b := LooseItem.new()
	b.setup(st, size_of(st))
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


## Из-под низа что-то забрали: лежавшее сверху просыпается и падает.
func stir(at: Vector3, r: float) -> void:
	for c: Node in get_children():
		var q := c as LooseItem
		if q and q.freeze and not q.is_queued_for_deletion() and q.global_position.y > at.y + 0.05 and q.global_position.distance_to(at) < r + q.size().length() * 0.5:
			q.wake()


func drop(st: Dictionary, p: Vector3, vel := Vector3.ZERO) -> LooseItem:
	if vel == Vector3.ZERO:
		vel = Vector3(G.rng.randf_range(-0.8, 0.8), 1.2, G.rng.randf_range(-0.8, 0.8))
	return spawn(st, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU), p), vel)


func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0 or G.player == null:
		return
	_tick = 0.5
	var pp := G.player.global_position
	var here: Array[LooseItem] = []
	for c: Node in get_children():
		var b := c as LooseItem
		if b == null or b.is_queued_for_deletion():
			continue
		if b.global_position.distance_to(pp) > FAR:
			_put_away(b)
		elif b.global_position.y < -80.0:
			b.queue_free()
		else:
			Food.age(b.st, 0.5, b.global_position)
			here.append(b)
			if b.packed.is_empty() and b._mi:
				# Дальше тень растаяла: в снимок теней вещь не идёт.
				var cast := b.global_position.distance_to(pp) < Shade.REACH + 3.0 + b._size.length()
				var live: bool = not b.sleeping and not b.freeze
				var want := (Shade.LIVE if live else Shade.LAYER) if cast else 0
				if want != b._mi.layers & (Shade.LAYER | Shade.LIVE):
					Shade.cast(b._mi, cast, false, live)
	litter.gather(here)
	var n := 0
	for i in range(_far.size() - 1, -1, -1):
		if get_child_count() > LIMIT - 12:
			break
		var q: Dictionary = _far[i]
		var p: Vector3 = (q.xf as Transform3D).origin
		if p.distance_to(pp) < FAR - 8.0 and G.terrain.loaded(p):
			_far.remove_at(i)
			var b := spawn(q.st, q.xf, Vector3.ZERO)
			b.freeze = q.get("still", false)
			if q.get("own", false):
				b.set_meta("own", true)
			if b.freeze:
				b._settle.call_deferred()
			n += 1
			if n > 5:
				break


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
	for q in _far:
		out.append([q.st, G.xf_arr(q.xf), q.get("still", false), q.get("own", false)])
	return out


func restore(a: Array) -> void:
	for q: Array in a:
		if Items.has(q[0].id):
			_far.append({"st": q[0], "xf": G.arr_xf(q[1]), "still": q.size() > 2 and q[2], "own": q.size() > 3 and q[3]})
