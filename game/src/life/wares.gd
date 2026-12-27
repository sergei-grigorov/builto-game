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
		for q: Array in Beach.layout(piles[k]):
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
	var _steps: MeshInstance3D = null
	var _in := Transform3D.IDENTITY  # трап на палубу, в осях судна
	const OVER := 0.08  # rail - на 6 см выше оси планширя, а его верх - на 10, и доска толщиной 6

	func _init(s: Vehicle, a: Vector3, b: Vector3) -> void:
		ship = s
		foot = a
		rail = b
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		material_override = G.mat("solid")
		mesh = plank(a.distance_to(s.global_transform * b))
		Shade.cast(self, true)
		var l := mesh.get_aabb().size.x
		_body = Wares.footing(self, Vector3(l, 0.12, 0.74), Vector3(0, -0.03, 0))
		_inside()

	## С борта на палубу: где она ниже шага, к планширю приставлен трап из той же доски.
	func _inside() -> void:
		if not ship.is_inside_tree():
			return
		var e := signf(rail.x) if rail.x != 0.0 else 1.0
		var deck := Mate.on_deck(ship, Vector3(rail.x - e * 0.9, 0, rail.z))
		var drop := rail.y + OVER - deck.y
		if deck == Vector3.ZERO or drop < 0.45 or drop > 2.2:
			return
		var a := Vector3(rail.x - e * 0.08, rail.y + OVER, rail.z)
		var b := Vector3(a.x - e * minf(drop * 1.1, absf(a.x) + ship._wide * 0.2), deck.y + 0.03, rail.z)
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP).normalized()
		_in = Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5)
		_steps = MeshInstance3D.new()
		_steps.top_level = true
		_steps.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_steps.material_override = G.mat("solid")
		_steps.mesh = plank(maxf(0.3, a.distance_to(b) - 0.35))
		add_child(_steps)
		Wares.footing(_steps, Vector3(_steps.mesh.get_aabb().size.x, 0.12, 0.74), Vector3(0, -0.03, 0))

	static func plank(l: float) -> ArrayMesh:
		l = snappedf(l + 0.35, 0.25)
		if not _made.has(l):
			var u := Shaped.Soup.new()
			for z: float in [-0.19, 0.19]:
				Props.bar(u, Vector3(-l * 0.5, 0, z), Vector3(l * 0.5, 0, z), 0.175, 0.03, Shaped.SAPWOOD, 12.0)
			for i in int(l / 0.42):
				var x := -l * 0.5 + 0.3 + i * 0.42
				Props.bar(u, Vector3(x, 0.045, -0.34), Vector3(x, 0.045, 0.34), 0.03, 0.018, Shaped.BARK, 12.0)
			_made[l] = Shaped.to_mesh(u)
		return _made[l]

	func _process(_dt: float) -> void:
		if not is_instance_valid(ship):
			queue_free()
			return
		# Доска лежит НА планшире: над его верхом, с поправкой на уклон, и заходит за него на ладонь, а не пробивает брус.
		var b := ship.global_transform * rail
		b.y += OVER + 0.14 * absf(b.y - foot.y) / maxf(G.flat(b - foot).length(), 0.3)
		var x := (b - foot).normalized()
		var z := x.cross(Vector3.UP).normalized()
		var half := mesh.get_aabb().size.x * 0.5
		global_transform = Transform3D(Basis(x, z.cross(x), z), b + x * (0.14 - half))
		if _steps:
			_steps.global_transform = ship.global_transform * _in
