class_name Rising
extends Node3D
## Начатая вещь на глазах, пока над ней работают: печь растёт камень за камнем, бревно под киль или мачту лежит на подкладках и светлеет под
## топором. Готовую вещь ставит тот, кто работал, а этот вид убирают в тот же миг, поэтому из облака ничего не возникает.

const LOST := 8.0  # с без ударов: работу бросили

static var _on := {}  # ключ -> узел

var kind := ""
var size := Vector3.ONE
var live := Callable()
var _k := -1.0
var _step := -1
var _view: MeshInstance3D
var _idle := 0.0


## Показать, сколько сделано: k от 0 до 1. live - дело ещё в силе.
static func at(key: String, x: Transform3D, what: String, dim: Vector3, k: float, alive := Callable()) -> void:
	var o: Variant = _on.get(key)
	if not is_instance_valid(o) or (o as Node).is_queued_for_deletion():
		o = Rising.new()
		o.kind = what
		o.size = dim
		o.live = alive
		G.folk.add_child(o)
		o.global_transform = x
		_on[key] = o
	(o as Rising)._grow(clampf(k, 0.0, 1.0))


## Готово: дальше вещь настоящая.
static func done(key: String) -> void:
	var o: Variant = _on.get(key)
	_on.erase(key)
	if is_instance_valid(o):
		(o as Node).queue_free()


func _grow(k: float) -> void:
	_idle = 0.0
	if k <= _k:
		return
	_k = k
	var most := 6 if kind == "log" else 12 if kind == "frame" else clampi(roundi(size.x * size.y * size.z * 26.0), 14, 46)
	var n := maxi(1, ceili(k * most))
	if n == _step:
		return
	_step = n
	if _view == null:
		_view = MeshInstance3D.new()
		_view.material_override = G.mat("solid")
		_view.visibility_range_end = 90.0
		add_child(_view)
	var s := Shaped.Soup.new()
	if kind == "log":
		_log(s, k)
	elif kind == "frame":
		_frame(s, n)
	else:
		_stones(s, n, most)
	_view.mesh = Shaped.to_mesh(s)


## Кора сходит, и дерево светлеет от конца к концу.
func _log(s: Shaped.Soup, k: float) -> void:
	var l := size.x
	var d := size.y
	for x: float in [-0.32, 0.32]:
		Props.bar(s, Vector3(x * l, 0.08, -0.45), Vector3(x * l, 0.08, 0.45), 0.16, 0.16, Color("6f5238"), 12.0)
	var cut := lerpf(-0.5, 0.5, k) * l
	if k < 0.99:
		Props.bar(s, Vector3(cut, 0.16 + d * 0.5, 0), Vector3(l * 0.5, 0.16 + d * 0.5, 0), d, d, Color("6b4d33"), 12.0)
	if k > 0.01:
		Props.bar(s, Vector3(-l * 0.5, 0.16 + d * 0.46, 0), Vector3(cut, 0.16 + d * 0.46, 0), d * 0.9, d * 0.9, Color("b8946a"), 12.0)


## Столярное: сперва ножки, потом обвязка, сверху доска за доской.
func _frame(s: Shaped.Soup, n: int) -> void:
	var x := size.x * 0.5 - 0.06
	var z := size.z * 0.5 - 0.06
	var wood := Color("b8946a")
	var dark := Color("9a7650")
	for i in mini(n, 4):
		var p := Vector3(x if i % 2 else -x, 0, z if i / 2 else -z)
		Props.bar(s, p, p + Vector3(0, size.y * 0.92, 0), 0.09, 0.09, dark)
	for i in clampi(n - 4, 0, 2):
		var side := z if i else -z
		Props.bar(s, Vector3(-x, size.y * 0.35, side), Vector3(x, size.y * 0.35, side), 0.07, 0.07, dark)
	for i in clampi(n - 6, 0, 6):
		var side := ((i + 0.5) / 6.0 - 0.5) * size.z
		Props.bar(s, Vector3(-size.x * 0.5, size.y * 0.95, side), Vector3(size.x * 0.5, size.y * 0.95, side), 0.05, size.z / 6.0 - 0.01, wood)


## Ряд за рядом по кругу топки; спереди остаётся устье.
func _stones(s: Shaped.Soup, n: int, most: int) -> void:
	var rows := maxi(3, roundi(size.y / 0.24))
	var ring := ceili(float(most) / rows)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in most:
		var a := (float(i % ring) + 0.5 * float(i / ring % 2)) / ring * TAU
		var y := (float(i / ring) + 0.5) * size.y / rows
		var p := Vector3(sin(a) * size.x * 0.42, y, cos(a) * size.z * 0.42)
		var c := Color("8d8a84").lerp(Color("6f6a63"), rng.randf())
		var w := TAU / ring * 0.24 * (size.x + size.z)
		var mouth := cos(a) < -0.8 and y < size.y * 0.45
		if i < n and not mouth:
			var out := Vector3(sin(a), 0, cos(a))
			Shaped.ball(s, p, out.cross(Vector3.UP) * w, Vector3(0, size.y / rows * 0.62, 0), out * 0.17, c, 0.0, 7)


func _process(dt: float) -> void:
	_idle += dt
	if _idle < LOST or live.is_valid() and live.call() and _idle < 240.0:
		return
	if fmod(_idle, 2.0) < dt and Rim.hidden(global_position):
		queue_free()  # бросили: материал унесли обратно в запас, пока никто не видел
