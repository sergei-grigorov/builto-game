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
	for q: Array in list:
		match look(q[0], q[2]):
			"log":
				logs += int(q[1])
			"plank":
				planks += int(q[1])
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
	for k: String in _mm.keys():
		if not groups.has(k):
			(_mm[k] as Node).queue_free()
			_mm.erase(k)
	for k: String in groups:
		var n: MultiMeshInstance3D = _mm.get(k)
		if n == null:
			n = MultiMeshInstance3D.new()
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
		return
	var l := G.folk.freight.spare(order)
	if not l.is_empty():
		a.list.append(Acts.act(Lang.t("Взвалить самому: %s ×%d") % [Lang.low(Items.title(l.id)), int(l.n)], str(l.id), "take", 0.7, func() -> void: G.folk.freight.by_hand(a, order, l)))
	a.list.append(Acts.act(Lang.t("Как идёт погрузка"), "@talk", "", 0.0, func() -> void: G.hud.open("deal", [order.v, order.ship])))


## Сходни: доска с набитыми планками от причала до борта. Один конец лежит на настиле, другой ходит вместе с судном.
class Gangway extends MeshInstance3D:
	var ship: Vehicle
	var foot := Vector3.ZERO
	var rail := Vector3.ZERO  # в осях судна
	static var _made := {}

	func _init(s: Vehicle, a: Vector3, b: Vector3) -> void:
		ship = s
		foot = a
		rail = b
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		material_override = G.mat("solid")
		mesh = plank(a.distance_to(s.global_transform * b))
		Shade.cast(self, true)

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
		var b := ship.global_transform * rail
		var x := (b - foot).normalized()
		var z := x.cross(Vector3.UP).normalized()
		global_transform = Transform3D(Basis(x, z.cross(x), z), (foot + b) * 0.5)
