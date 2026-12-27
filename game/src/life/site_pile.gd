class_name SitePile
extends StaticBody3D
## Штабель в деревне: твёрдый, об него спотыкаются, и такая же вещь ложится в него, а не проваливается насквозь.
## Рисуется тем, что в нём лежит, вещами настоящего размера: брёвна пирамидой, доски стопкой, кирпич рядами.
## Сколько чего лежит, решают артель (Crew, Gifts) и лесоповал, здесь только вид и место.

const PER := 5  # в нижнем ряду пирамиды
const MOST := 15
const MANY := 48  # мелкого больше не рисуем: дальше растёт только счёт

var crew: Object  # артель деревни или лесоповал: raw(), store(), gift(), v
var id := ""  # что лежит
var _view := G.many()
var _box := CollisionShape3D.new()
var _n := -1
var _at := Transform3D.IDENTITY


func _init(of: Object) -> void:
	crew = of
	collision_layer = G.LAYER_BUILD
	collision_mask = 0
	_view.multimesh = MultiMesh.new()
	_view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_view.material_override = G.mat("multi:built")
	Shade.cast(_view, true)
	add_child(_view)
	_box.shape = BoxShape3D.new()
	_box.disabled = true
	add_child(_box)
	if not of is Crew:
		add_to_group("hurdle")  # кучи артели обходят и так, см. Route.stacks


# --- как что складывают


static var _dims := {}


## Настоящий размер одной вещи.
static func size_of(what: String) -> Vector3:
	if not _dims.has(what):
		var d: Dictionary = Items.get_def(what)
		if d.has("part"):
			_dims[what] = d.part.size
		else:
			var s := G.mesh(d.get("m", what)).get_aabb().size
			_dims[what] = Vector3(maxf(s.x, 0.09), maxf(s.y, 0.07), maxf(s.z, 0.09))
	return _dims[what]


## Сетка вещи и как её повернуть и растянуть, чтобы середина встала в ноль.
static func look(what: String) -> Array:
	var d: Dictionary = Items.get_def(what)
	if d.has("part"):
		var one := G.mesh(str(d.part.mesh) + ("0" if d.part.has("vary") else ""))
		if not str(d.part.mesh).begins_with("p_"):
			return [one, Transform3D(Basis.IDENTITY, -one.get_aabb().get_center())]  # вылеплена в настоящую величину: второй раз не сжимаем
		return [one, Transform3D(Basis.from_scale(d.part.size), Vector3.ZERO)]
	var m := G.mesh(d.get("m", what))
	return [m, Transform3D(Basis.IDENTITY, -m.get_aabb().get_center())]


## Рядов вдоль, поперёк и в высоту. Кругляк складывают пирамидой: там своя раскладка.
static func grid(what: String) -> Vector3i:
	var s := size_of(what)
	if Lay.round_(what):
		return Vector3i(1, PER, PER - 1)
	return Vector3i(1 if s.x > 1.05 else clampi(roundi(2.0 / s.x), 2, 5), clampi(roundi(1.2 / s.z), 1, 5), clampi(int(1.1 / s.y), 1, 10))


## Сколько таких войдёт в один штабель.
static func most(what: String) -> int:
	var g := grid(what)
	return MOST if Lay.round_(what) else mini(MANY, g.x * g.y * g.z)


## Место на земле под полный штабель: вдоль и поперёк.
static func foot(what: String) -> Vector2:
	var s := size_of(what)
	var g := grid(what)
	return Vector2(s.x * g.x * 1.03, s.z * g.y * 1.04)


## Место i-й штуки в осях штабеля.
static func spot(what: String, i: int) -> Vector3:
	var s := size_of(what)
	if Lay.round_(what):
		var row := 0
		var k := i
		while k >= PER - row and row < PER - 1:
			k -= PER - row
			row += 1
		return Vector3(0, (row + 0.5) * s.y * 0.9, (k - (PER - row - 1) * 0.5) * s.z * 1.04)
	var g := grid(what)
	var on := i % (g.x * g.y)
	return Vector3((on % g.x - (g.x - 1) * 0.5) * s.x * 1.03, (i / (g.x * g.y) + 0.5) * s.y, (on / g.x - (g.y - 1) * 0.5) * s.z * 1.04)


# --- этот штабель


## Запас артели: счёт отвлечённый, а лежит столько вещей, на сколько его хватает.
func show_pile(m: String, pile: float) -> void:
	var n := ceili(pile / Gifts.unit(m) - 0.01)
	if _n <= 0 and n > 0:
		# Пока лежит, никуда не переезжает.
		put_at(crew.place() if crew is Crew else Transform3D(Basis.IDENTITY, crew.store()))
	lay(m, n)


func put_at(xf: Transform3D) -> void:
	_at = xf
	if is_inside_tree():
		global_transform = xf


func _enter_tree() -> void:
	global_transform = _at


func hurdle() -> Array:
	return Detour.box(self, _box)


func amount() -> int:
	return maxi(0, _n)


func lay(what: String, count: int) -> void:
	var n := clampi(count, 0, most(what))
	if n == _n and what == id:
		return
	_n = n
	id = what
	var s := size_of(what)
	var as_ := look(what)
	var mm := _view.multimesh
	mm.instance_count = 0
	mm.mesh = as_[0]
	mm.instance_count = n
	var box := AABB()
	for i in n:
		var p := spot(what, i)
		# Руками ровно не положишь: каждая чуть повёрнута.
		var sway := Basis(Vector3.UP, (float(absi(hash([what, i])) % 100) / 100.0 - 0.5) * (0.02 if s.x > 1.05 else 0.10))
		mm.set_instance_transform(i, Transform3D(sway, p) * (as_[1] as Transform3D))
		var a := AABB(p - s * 0.5, s)
		box = a if i == 0 else box.merge(a)
	_box.disabled = n == 0
	if n > 0:
		(_box.shape as BoxShape3D).size = box.size
		_box.position = box.get_center()


## Берут ли сюда такое: к своим ложатся только такие же.
func takes(what: String) -> bool:
	return _n < most(id) and (what == id or crew is Lumber.Yarding and what.begins_with("log") and Gifts.WORTH.has(what))


## Куда ляжет следующая штука.
func plan(st: Dictionary) -> Dictionary:
	var size := G.loose.size_of(st)
	var p := spot(id, _n)
	p.y += (size.y - size_of(id).y) * 0.5
	return {"xf": global_transform * Transform3D(Basis.IDENTITY, p), "size": size, "still": true, "heap": self}


func label() -> String:
	return Lang.t("Куча стройки: %s") % crew.v.name + ("\n%s ×%d" % [Items.title(id), _n] if _n > 0 else "")
