class_name Wares
extends StaticBody3D
## Груз заказа, как он лежит: штабель на берегу или на палубе. Каждая ноша - своя коробка, бочонок, мешок, бревно или вязанка досок.
## Рядом - сходни. Груз на талях - в Lading.

const ROOM := Vector3(3.2, 1.5, 1.9)  # столько места нужно одному штабелю

var order: Freight.Order
var solid := false  # на берегу об него спотыкаются, на палубе он только виден
var _sign := 0
var _mm := {}
var _box := CollisionShape3D.new()
var _tall := 0.0


func _init(o: Freight.Order, hard: bool) -> void:
	order = o
	solid = hard
	collision_layer = G.LAYER_BUILD if hard else 0
	collision_mask = 0
	_box.shape = BoxShape3D.new()
	_box.disabled = true
	add_child(_box)
	if hard:
		add_to_group("hurdle")


## Штабель обходят, см. Detour: и вблизи, и издали, где о него не споткнуться.
func hurdle() -> Array:
	return Detour.box(self, _box)


## Ближним боком прочь из штабеля.
func aside(p: Vector3) -> Vector3:
	var xf := global_transform * _box.transform
	var o := xf.affine_inverse() * p
	var gap := (_box.shape as BoxShape3D).size * 0.5 - o.abs()
	return xf.basis.x * (1.0 if o.x >= 0.0 else -1.0) if gap.x < gap.z else xf.basis.z * (1.0 if o.z >= 0.0 else -1.0)


## Где у штабеля стоят те, кто кладёт и берёт: за последним рядом, а где там уже не мостовая - перед первым.
func edge() -> Vector2:
	var s := (_box.shape as BoxShape3D).size.z * 0.5
	return Vector2(-1.3, 1.3) if _box.disabled else Vector2(minf(-1.3, _box.position.z - s - 0.35), maxf(1.3, _box.position.z + s + 0.35))


## Как ноша выглядит в руках и в штабеле.
static func look(id: String, i := 0) -> String:
	if id.begins_with("log"):
		return "log"
	if id in ["plank", "plank_dark", "bamboo", "beam", "stick"]:
		return "plank"
	if id.begins_with("bucket"):
		return "keg"
	if Cargo.is_cargo(id) or id == "cannon":
		return id  # уже увязано: заказ из лавки, см. Parcel
	return Beach.pack_of(id, i)


## list - ноши: [вещь, сколько, номер]. Кладут по восемь коробок в штабель, брёвна и доски отдельно.
func lay(list: Array) -> void:
	var now := hash(list)
	if now == _sign:
		return
	_sign = now
	var boxes := []
	var logs := 0
	var planks := 0
	var guns := 0
	for q: Array in list:
		match look(q[0], q[2]):
			"log":
				logs += int(q[1])
			"plank":
				planks += int(q[1])
			"cannon":
				guns += int(q[1])
			_:
				boxes.append([q[0], int(q[2]), "s"])
	var piles := []
	var i := 0
	while i < boxes.size() and piles.size() < 4:
		piles.append({"k": "box", "got": boxes.slice(i, i + Beach.FULL)})
		i += Beach.FULL
	if logs > 0:
		piles.append({"k": "log", "n": mini(logs, Beach.LOGS)})
	if planks > 0:
		piles.append({"k": "plank", "n": mini(planks, Beach.PLANKS)})
	var groups := {}
	var all := AABB()
	for k in piles.size():
		var at: Vector3 = [Vector3.ZERO, Vector3(ROOM.x, 0, 0), Vector3(-ROOM.x, 0, 0), Vector3(0, 0, ROOM.z), Vector3(ROOM.x, 0, ROOM.z), Vector3(-ROOM.x, 0, ROOM.z)][k] if solid else Vector3(0, 0.0, 0) + Vector3(ROOM.x * k, 0, 0)
		if not solid and k > 1:
			break  # на палубе места на два штабеля
		var spot := Transform3D(Basis.IDENTITY, at)
		for q: Array in Beach.laid(piles[k], transform * spot) if solid else Beach.layout(piles[k]):
			var t: Transform3D = Transform3D(Basis.IDENTITY, at) * (q[1] as Transform3D)
			(groups.get_or_add(q[0], []) as Array).append(t)
			var a := t * Beach.mesh(q[0]).get_aabb()
			all = a if all.size == Vector3.ZERO else all.merge(a)
	for g in mini(guns, 3):
		var t := Transform3D(Basis.IDENTITY, Vector3(-ROOM.x - 1.1 * g, 0, ROOM.z))
		(groups.get_or_add("cannon", []) as Array).append(t)
		var a := t * Beach.mesh("cannon").get_aabb()
		all = a if all.size == Vector3.ZERO else all.merge(a)
	for k: String in _mm.keys():
		if not groups.has(k):
			(_mm[k] as Node).queue_free()
			_mm.erase(k)
	for k: String in groups:
		var n: MultiMeshInstance3D = _mm.get(k)
		if n == null:
			n = G.many()
			n.multimesh = MultiMesh.new()
			n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			n.multimesh.mesh = Beach.mesh(k)
			n.material_override = G.mat("multi:built")
			n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			n.visibility_range_end = Beach.HIDE
			Shade.cast(n, true)
			add_child(n)
			_mm[k] = n
		var l: Array = groups[k]
		n.multimesh.instance_count = l.size()
		for j in l.size():
			n.multimesh.set_instance_transform(j, l[j])
	_tall = all.end.y
	_box.disabled = not solid or list.is_empty()
	if not _box.disabled:
		(_box.shape as BoxShape3D).size = all.size.max(Vector3.ONE * 0.1)
		_box.position = all.get_center()
		_make_room()


## Штабель вырос на том месте, где кто-то стоит: тот отходит, а не остаётся внутри.
func _make_room() -> void:
	if not is_inside_tree() or not G.folk:
		return
	var xf := global_transform * _box.transform
	var half := (_box.shape as BoxShape3D).size * 0.5
	for q: Variant in G.folk.people:
		if not is_instance_valid(q) or (q as Person).dead or (q as Person).boarding != null or not (q as Person).is_inside_tree():
			continue
		var p := (q as Person).global_position
		if p.distance_squared_to(global_position) > 100.0:
			continue
		var o := xf.affine_inverse() * (p + Vector3(0, 0.2, 0))
		if absf(o.x) > half.x + 0.1 or absf(o.z) > half.z + 0.1 or absf(o.y) > half.y:
			continue
		var out := aside(p)
		var gap := half.x - absf(o.x) if absf(out.dot(xf.basis.x)) > 0.5 else half.z - absf(o.z)
		(q as Person)._way = PackedVector3Array([p + out * (gap + 0.45)])
		(q as Person)._gate = {}
		(q as Person)._exit = true
		(q as Person)._pause = 0.0


## Взгляд на штабель: чей груз, сколько ещё везти, своё можно забрать руками.
func hail(a: Acts) -> void:
	a.label = G.folk.freight.note(order)
	if not order.mine:
		_steal(a)
		return
	var l := G.folk.freight.spare(order)
	for q: Dictionary in order.lots:
		if q.has("parcel") and q.at == "shore" and q["in"] and int(q.get("busy", 0)) == 0:
			var id := int(q.parcel)
			a.label = G.folk.parcel.say(G.folk.parcel.of(id)) + "\n" + a.label
			if not G.folk.parcel.of(id).get("common", false):
				a.list.append(Acts.act(Lang.t("Забрать самому"), str(q.id), "take", 0.7, func() -> void: G.folk.parcel.take(a, id)))
			break
	if order.parcels():
		return
	if not l.is_empty():
		a.list.append(Acts.act(Lang.t("Взвалить самому: %s ×%d") % [Lang.low(Items.title(l.id)), int(l.n)], str(l.id), "take", 0.7, func() -> void: G.folk.freight.by_hand(a, order, l)))
	a.list.append(Acts.act(Lang.t("Как идёт погрузка"), "@talk", "", 0.0, func() -> void: G.hud.open("deal", [order.v, order.ship])))


## Чужой груз без присмотра: унести можно, но это кража, и увидят - запомнят.
func _steal(a: Acts) -> void:
	for l: Dictionary in order.lots:
		if l.at != "shore" or l.get("done", false) or int(l.get("busy", 0)) != 0 or l.has("sling"):
			continue
		a.list.append(Acts.act(Lang.t("Стащить: %s ×%d") % [Lang.low(Items.title(l.id)), int(l.n)], str(l.id), "take", 0.9, func() -> void:
			if l.at != "shore" or int(l.get("busy", 0)) != 0 or not order.lots.any(func(q: Dictionary) -> bool: return is_same(q, l)):
				return
			var st := {"id": l.id, "n": 1} if Hands.on_shoulder({"id": l.id, "n": 1}) else {"id": Cargo.box_for(l.id, int(l.i)), "n": 1, "theirs": true, "load": [{"id": l.id, "n": int(l.n)}]}
			if not a.shoulder(st):
				return
			order.lots.erase(l)
			G.folk.gossip.spoil(global_position, "steal", 6, {"things": {l.id: int(l.n)}})
			G.folk.freight._show(order)))
		Rank.low(a.list[-1])
		return


## Опора под ногами у доски, которую рисуют сами: игрок по ней идёт, а взгляд, выстрел и поиск суши лучом её не замечают.
## Без неё сходни были картинкой, и с палубы сквозь них падали в воду.
static func footing(on: Node3D, size: Vector3, at := Vector3.ZERO) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = G.LAYER_WARD
	b.collision_mask = 0
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var s := BoxShape3D.new()
	s.size = size
	b.shape_owner_add_shape(b.create_shape_owner(b), s)
	b.position = at
	on.add_child(b)
	return b


## Сходни: доска с набитыми планками от причала до борта. Один конец лежит на настиле, другой ходит вместе с судном.
class Gangway extends MeshInstance3D:
	var ship: Vehicle
	var foot := Vector3.ZERO
	var rail := Vector3.ZERO  # в осях судна
	static var _made := {}
	var _body: AnimatableBody3D = null
	var _long := 0.0
	var _steps: MeshInstance3D = null
	var _in := Transform3D.IDENTITY  # трап на палубу, в осях судна
	const LAP := 0.14  # на столько сходня заходит за планширь
	const SIDE := 0.47  # леер по краям доски
	const NEAR := 0.60  # у берега и у борта леер не доходит до конца доски
	const HEAD := 0.45
	const RISE := 0.40  # выше ступень не делают
	const TREAD := 0.30
	const SILL := 0.18  # от середины планширя до ступеней
	var _run := 0.0
	const OVER := 0.08  # rail - на 6 см выше оси планширя, а его верх - на 10, и доска толщиной 6

	func _init(s: Vehicle, a: Vector3, b: Vector3) -> void:
		ship = s
		foot = a
		rail = b
		add_to_group("gangway")
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		material_override = G.mat("solid")
		mesh = plank(a.distance_to(s.global_transform * b) + LAP - 0.14)
		Shade.cast(self, true)
		_long = mesh.get_aabb().size.x
		_body = Wares.footing(self, Vector3(_long, 0.12, 0.98), Vector3(0, -0.03, 0))
		_fit()
		_inside()

	## С борта на палубу: где она ниже шага, к фальшборту приставлены ступени. Наклонная доска на узкой палубе доставала до другого борта.
	func _inside() -> void:
		if not ship.is_inside_tree():
			return
		var e := signf(rail.x) if rail.x != 0.0 else 1.0
		var deck := Mate.on_deck(ship, Vector3(rail.x - e * 0.9, 0, rail.z))
		var drop := rail.y + OVER - deck.y
		if deck == Vector3.ZERO or drop < 0.45 or drop > 2.6:
			return
		# Верхняя ступень вровень с концом сходни: через планширь переходят по ровному.
		drop += 0.07
		var n := ceili(drop / RISE)
		var high := drop / n
		_in = Transform3D(Basis(Vector3(-e, 0, 0), Vector3.UP, Vector3(0, 0, -e)), Vector3(rail.x - e * SILL, deck.y, rail.z))
		var u := Shaped.Soup.new()
		_steps = MeshInstance3D.new()
		var body: AnimatableBody3D = null
		for k in n:
			# k = 0 - верхняя, у самого борта.
			var top := high * (n - k)
			var x := TREAD * (k + 0.5)
			Props.bar(u, Vector3(x, top - 0.03, -0.50), Vector3(x, top - 0.03, 0.50), TREAD * 0.5 + 0.02, 0.03, Shaped.SAPWOOD * (0.94 + 0.05 * (k % 2)), 12.0)
			for z: float in [-0.46, 0.46]:
				Props.bar(u, Vector3(x, 0, z), Vector3(x, top - 0.05, z), 0.035, TREAD * 0.42, Shaped.BARK, 12.0)
			var size := Vector3(TREAD, top, 1.04)
			if body == null:
				body = Wares.footing(_steps, size, Vector3(x, top * 0.5, 0))
			else:
				var b := BoxShape3D.new()
				b.size = size
				var o := body.create_shape_owner(body)
				body.shape_owner_set_transform(o, Transform3D(Basis.IDENTITY, Vector3(x, top * 0.5, 0) - body.position))
				body.shape_owner_add_shape(o, b)
		# Поручни над верхней ступенью до самого леера сходни: между ними была щель, и с планширя рядом с доской ступали за борт. К доске они
		# расходятся раструбом: судно гуляет на канатах, и доска встаёт к борту наискось.
		var a := Vector2(TREAD, 0.53)
		var c := Vector2(-SILL - 0.14, 0.74)
		for hand: float in [-1.0, 1.0]:
			var o := body.create_shape_owner(body)
			var b := BoxShape3D.new()
			b.size = Vector3(a.distance_to(c), 0.92, 0.05)
			body.shape_owner_set_transform(o, Transform3D(Basis(Vector3.UP, atan2((c.y - a.y) * hand, a.x - c.x)), Vector3((a.x + c.x) * 0.5, drop + 0.42, (a.y + c.y) * 0.5 * hand) - body.position))
			body.shape_owner_add_shape(o, b)
			for q: Vector2 in [a, c]:
				Props.bar(u, Vector3(q.x, drop - (0.30 if q == a else 0.10), q.y * hand), Vector3(q.x, drop + 0.80, q.y * hand), 0.026, 0.026, Shaped.BARK, 12.0)
			var m := (a + c) * 0.5
			Props.cord(u, PackedVector3Array([Vector3(a.x, drop + 0.76, a.y * hand), Vector3(m.x, drop + 0.70, m.y * hand), Vector3(c.x, drop + 0.76, c.y * hand)]), 0.016, Shaped.ROPE)
		_run = TREAD * n
		_steps.mesh = Shaped.to_mesh(u)
		_steps.top_level = true
		_steps.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_steps.material_override = G.mat("solid")
		add_child(_steps)

	## Место на палубе, куда сходят со ступеней, в осях судна.
	func landing() -> Vector3:
		return _in * Vector3(_run + 0.45, 0, 0) if _steps else rail - Vector3(signf(rail.x) * 0.9, 0, 0)

	static func plank(l: float) -> ArrayMesh:
		l = snappedf(l + 0.35, 0.25)
		if not _made.has(l):
			var u := Shaped.Soup.new()
			for z: float in [-0.25, 0.25]:
				Props.bar(u, Vector3(-l * 0.5, 0, z), Vector3(l * 0.5, 0, z), 0.235, 0.03, Shaped.SAPWOOD, 12.0)
			for i in int(l / 0.42):
				var x := -l * 0.5 + 0.3 + i * 0.42
				Props.bar(u, Vector3(x, 0.045, -0.46), Vector3(x, 0.045, 0.46), 0.03, 0.018, Shaped.BARK, 12.0)
			# Леер по обе стороны: столбики и канат с провисом.
			var a := -l * 0.5 + NEAR
			var b := l * 0.5 - HEAD
			var n := maxi(1, roundi((b - a) / 1.3))
			for z: float in [-SIDE, SIDE]:
				var rope := PackedVector3Array()
				for i in n + 1:
					var x := lerpf(a, b, float(i) / n)
					Props.bar(u, Vector3(x, -0.02, z), Vector3(x, 0.80, z), 0.026, 0.026, Shaped.BARK, 12.0)
					rope.append(Vector3(x, 0.76, z))
					if i < n:
						rope.append(Vector3(lerpf(a, b, (i + 0.5) / n), 0.68, z))
				Props.cord(u, rope, 0.016, Shaped.ROPE)
			_made[l] = Shaped.to_mesh(u)
		return _made[l]

	## Опора по размеру доски: настил и леер, за который не вывалиться.
	func _fit() -> void:
		var sizes := [Vector3(_long, 0.12, 0.98), Vector3(maxf(0.1, _long - NEAR - HEAD), 0.86, 0.05), Vector3(maxf(0.1, _long - NEAR - HEAD), 0.86, 0.05)]
		var at := [Vector3.ZERO, Vector3((NEAR - HEAD) * 0.5, 0.46, -SIDE - 0.02), Vector3((NEAR - HEAD) * 0.5, 0.46, SIDE + 0.02)]
		for o in _body.get_shape_owners():
			_body.remove_shape_owner(o)
		for i in 3:
			var b := BoxShape3D.new()
			b.size = sizes[i]
			var o := _body.create_shape_owner(_body)
			_body.shape_owner_set_transform(o, Transform3D(Basis.IDENTITY, at[i]))
			_body.shape_owner_add_shape(o, b)

	func _process(_dt: float) -> void:
		if not is_instance_valid(ship):
			queue_free()
			return
		if has_meta("till") and int(get_meta("till")) < Time.get_ticks_msec():
			queue_free()  # сошли все, для кого её клали
			return
		# Доска лежит НА планшире: над его верхом, с поправкой на уклон, и заходит за него на ладонь, а не пробивает брус.
		var b := ship.global_transform * rail
		b.y += OVER + 0.14 * absf(b.y - foot.y) / maxf(G.flat(b - foot).length(), 0.3)
		var x := (b - foot).normalized()
		var z := x.cross(Vector3.UP).normalized()
		# Судно на якоре гуляет на метр-другой: доску выдвигают или подбирают, иначе её конец повис бы над водой.
		var far := b.distance_to(foot) + LAP
		if (far > _long - 0.05 or far < _long - 0.65) and far < 14.0:
			mesh = plank(far)
			_long = mesh.get_aabb().size.x
			_fit()
		global_transform = Transform3D(Basis(x, z.cross(x), z), b + x * (LAP - _long * 0.5))
		if _steps:
			_steps.global_transform = ship.global_transform * _in
