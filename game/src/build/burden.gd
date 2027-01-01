class_name Burden
## Груз навалом: вещь лежит сама собой, а не в ящике, взявшемся из ниоткуда. Камень кучей, доски и брёвна вдоль лодки под банками,
## верёвка бухтой. Для всех остальных это такая же тара (см. Cargo, Hold): в ней считают, берут и кладут. Видно ровно то, что положили,
## и с каждой вещью куча растёт.

const ID := "bulk"
const DRAWN := 36  # больше в одной куче не рисуем: дальше растёт только счёт
const LONG := 1.2  # длиннее этого кладут вдоль борта
const HEAP := Vector3(0.88, 0.62, 0.60)  # место под кучу
const CLOSE := 0.84  # куча лежит вплотную: у камня и бухты углов нет

static var _looks := {}


## Вид вещи: [сетка, материал, как встать серединой в ноль, размер].
static func look(id: String) -> Array:
	if not _looks.has(id):
		var n := Node3D.new()
		var m := G.item_model({"id": id, "n": 1}, n, false)
		var a := (m.mesh.get_aabb() if m.mesh else AABB(Vector3.ZERO, Vector3.ONE * 0.1))
		var s := (a.size * m.scale).max(Vector3.ONE * 0.05)
		var b := Basis.from_scale(m.scale)
		# Что стоит столбиком или тянется вбок, кладут длинной стороной вдоль.
		if s.z > s.x * 1.05:
			b = Basis(Vector3.UP, PI * 0.5) * b
			s = Vector3(s.z, s.y, s.x)
		_looks[id] = [m.mesh, "multi:built", Transform3D(b, -(b * a.get_center())), s]
		n.free()
	return _looks[id]


static func size_of(id: String) -> Vector3:
	return look(id)[3]


static func is_long(id: String) -> bool:
	return size_of(id).x > LONG


## Что из этого рисуем: [вещь, сколько], крупное вниз.
static func _shown(load: Array) -> Array:
	var all := 0
	for q: Dictionary in load:
		all += int(q.get("n", 1))
	var k := minf(1.0, DRAWN / float(maxi(1, all)))
	var out := []
	for q: Dictionary in load:
		if Items.has(q.id):
			out.append([str(q.id), ceili(int(q.get("n", 1)) * k)])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		var x := size_of(a[0])
		var y := size_of(b[0])
		return x.x * x.y * x.z > y.x * y.y * y.z)
	return out


## Раскладка: [[вещь, место, размер], ...], низ кучи в нуле, середина над нулём. Короткое - рядами, ряд на ряд, и кверху куча сходится,
## длинное - столбиками до верха места, столбик к столбику.
static func lay(load: Array, room: Vector3) -> Array:
	if room.x > LONG:
		return _stacks(load, room)
	var out := []
	var layer := []
	var x := 0.0
	var z := 0.0
	var y := 0.0
	var deep := 0.0
	var high := 0.0
	var wide := Vector2(room.x, room.z)
	for q: Array in _shown(load):
		var s := size_of(q[0])
		for i in int(q[1]):
			if x > 0.0 and x + s.x > wide.x + 0.02:
				x = 0.0
				z += deep
				deep = 0.0
			if z > 0.0 and z + s.z > wide.y + 0.02:
				_settle(layer, out)
				layer = []
				x = 0.0
				z = 0.0
				deep = 0.0
				y += high * 0.80
				high = 0.0
				if y > room.y + 0.20:
					return out  # выше не громоздят, дальше растёт только счёт
				wide = (wide * 0.93).max(Vector2(0.40, 0.30))
			layer.append([q[0], Vector3(x + s.x * 0.5, y + s.y * 0.5, z + s.z * 0.5), s])
			x += s.x * CLOSE
			deep = maxf(deep, s.z * CLOSE)
			high = maxf(high, s.y)
	_settle(layer, out)
	return out


static func _stacks(load: Array, room: Vector3) -> Array:
	var all := []
	var z := 0.0
	for q: Array in _shown(load):
		var s := size_of(q[0])
		var up := maxi(1, int((room.y + 0.01) / s.y))
		var along := maxi(1, int((room.x + 0.01) / s.x))
		for i in int(q[1]):
			var j := i % (up * along)
			if j == 0 and i > 0:
				z += s.z * 1.02
			all.append([q[0], Vector3((j % along + 0.5) * s.x * 1.005, (j / along + 0.5) * s.y, z + s.z * 0.5), s])
		z += s.z * 1.02
	var out := []
	_settle(all, out)
	return out


## Ряд ставят серединой над нулём, и ни одна вещь не лежит ровно по линейке.
static func _settle(layer: Array, out: Array) -> void:
	if layer.is_empty():
		return
	var a := Vector2.ONE * INF
	var b := -a
	for q: Array in layer:
		var h: Vector3 = q[2] * 0.5
		a = a.min(Vector2(q[1].x - h.x, q[1].z - h.z))
		b = b.max(Vector2(q[1].x + h.x, q[1].z + h.z))
	var mid := (a + b) * 0.5
	for q: Array in layer:
		var r := float(absi(hash([q[0], out.size()])) % 1000) / 1000.0 - 0.5
		var sway := 0.02 if (q[2] as Vector3).x > LONG else 0.5
		out.append([q[0], Transform3D(Basis(Vector3.UP, r * sway), (q[1] as Vector3) - Vector3(mid.x, 0, mid.y)), q[2]])


static func box_of(list: Array) -> Vector3:
	var a := AABB()
	for i in list.size():
		var s: Vector3 = list[i][2]
		var one := AABB((list[i][1] as Transform3D).origin - s * 0.5, s)
		a = one if i == 0 else a.merge(one)
	return Vector3(maxf(-a.position.x, a.end.x) * 2.0, a.end.y, maxf(-a.position.z, a.end.z) * 2.0).max(Vector3(0.2, 0.08, 0.2))


static func size(load: Array, room: Vector3) -> Vector3:
	return box_of(lay(load, room))


## Нарисовать кучу под этим узлом, низ на высоте y.
static func show(load: Array, parent: Node3D, room: Vector3, y := 0.0) -> void:
	var by := {}
	for q: Array in lay(load, room):
		(by.get_or_add(q[0], []) as Array).append(q[1])
	for id: String in by:
		var as_ := look(id)
		if as_[0] == null:
			continue
		var n := G.many()
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.mesh = as_[0]
		n.material_override = G.mat(as_[1])
		Shade.cast(n, true)
		var list: Array = by[id]
		n.multimesh.instance_count = list.size()
		for i in list.size():
			n.multimesh.set_instance_transform(i, (list[i] as Transform3D).translated(Vector3(0, y, 0)) * (as_[2] as Transform3D))
		parent.add_child(n)


# --- в лодке


static func room_of(p: Build.Piece) -> Vector3:
	return G.vec(p.data.room) if p.data.has("room") else HEAP


## Содержимое поменялось: кучи на судне перерисовать, пустые убрать.
static func settle(v: Vehicle) -> void:
	for p: Build.Piece in v.parts.filter(func(e: Build.Piece) -> bool: return e.fix == "lashed" and e.data.has("st") and e.data.st.id == ID):
		var load: Array = p.data.st.get("load", [])
		var now := hash(load)
		if int(p.data.get("seen", 0)) == now:
			continue
		var data := p.data
		var low := p.xf.origin - p.xf.basis.y * p.size.y * 0.5
		var turn := p.xf.basis
		v.detach(p)
		if load.is_empty():
			continue
		data.seen = now
		var s := size(load, room_of(p))
		v.attach("lashed", v.global_transform * Transform3D(turn, low + turn.y * s.y * 0.5), s, data)


## Груз [[вещь, сколько], ...] в лодке, которой деталей не хватает (ялик команды - одна модель): тара между банками, остальное кучами,
## длинное на дне. Места те же, что у Cargo.tied, под ноги гребцам не кладут.
static func aboard(parent: Node3D, freight: Array) -> void:
	var boxes := []
	var heaps := []
	var long := []
	for q: Array in freight:
		if Cargo.is_cargo(q[0]):
			for i in int(q[1]):
				boxes.append(str(q[0]))
		elif Items.has(q[0]):
			(long if is_long(q[0]) else heaps).append({"id": q[0], "n": int(q[1])})
	if not long.is_empty():
		var on := Node3D.new()
		on.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.12, 0.0))
		parent.add_child(on)
		show(long, on, Vector3(4.05, 0.26, 0.6))
	var spots := Cargo.MANNED.filter(func(p: Vector3) -> bool: return p.y < 0.3)
	var lift := 0.0 if long.is_empty() else size(long, Vector3(4.05, 0.26, 0.6)).y
	var n := 0
	for id: String in boxes:
		if n >= spots.size() + 1:
			break
		var m := G.item_model({"id": id, "n": 1}, parent)
		var a := m.mesh.get_aabb() if m.mesh else AABB()
		var k := 0.62
		m.scale = Vector3.ONE * k
		var at: Vector3 = spots[n] if n < spots.size() else spots[0] + Vector3(0, 0.40, 0)
		m.position = at + Vector3(0, lift, 0) - (a.position + a.size * Vector3(0.5, 0.0, 0.5)) * k
		n += 1
	# Что осталось - по кучам на свободные места.
	var left := maxi(1, spots.size() - n)
	for i in mini(left, heaps.size()):
		var on := Node3D.new()
		on.position = (spots[mini(n + i, spots.size() - 1)] as Vector3) + Vector3(0, lift, 0)
		on.scale = Vector3.ONE * 0.86
		parent.add_child(on)
		var here := []
		for j in range(i, heaps.size(), left):
			here.append(heaps[j])
		show(here, on, HEAP)


# --- в руках


## Как выглядит охапка в руках: сама вещь, и столько, сколько взяли.
static func hand(id: String, n: int) -> String:
	if Cargo.is_cargo(id) or id == "cannon" or id.begins_with("log") and n == 1:
		return Wares.look(id, 0)
	return "%s:%s:%d" % [ID, id, clampi(n, 1, 12)]


static func in_hand(kind: String) -> bool:
	return kind.begins_with(ID + ":")


## Охапка узлом: короткое держат перед собой, длинное несут на плече. low - середина низа.
static func armful(kind: String) -> Node3D:
	var w := kind.split(":")
	var id := w[1]
	var n := Node3D.new()
	var load := [{"id": id, "n": int(w[2])}]
	if is_long(id):
		show(load, n, Vector3(size_of(id).x + 0.02, 0.4, 0.30))
	else:
		var room := Vector3(0.62, 0.5, 0.44)
		var s := size(load, room)
		show(load, n, room)
		n.scale = Vector3.ONE * minf(1.0, 0.66 / maxf(maxf(s.x, s.y), s.z))
	return n
