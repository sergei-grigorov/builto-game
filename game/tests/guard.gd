extends Node
## Сторож честности: на глазах у игрока никто не появляется из воздуха, не тает и не прыгает больше чем на 2 м за шаг.
## Работает сам в любом прогоне: auto.gd печатает его находки строками «сторож». Проверку они роняют только в run_honest.

const JUMP := 2.0
const LAG := 14.0  # на самом краю видимости появляться можно

var bad: Array[String] = []
var kinds := {}  # что нашёл -> сколько раз
var on := true
var near: Array[String] = []  # прыжки ближе CLOSE на виду, сделанные самой игрой: такое роняет любой прогон
var _was := {}
var _start := {}  # где кто стоял в начале этого шага: что сдвинуто между шагами, переставила сама проверка

const CLOSE := 60.0
var _me := Vector3.INF
var _folk: Node = null


class Early extends Node:
	var g: Node

	func _ready() -> void:
		process_physics_priority = -1000

	func _physics_process(_dt: float) -> void:
		g._start.clear()
		if G.folk != null and is_instance_valid(G.folk):
			for q: Variant in G.folk.people:
				if is_instance_valid(q) and (q as Person).is_inside_tree():
					g._start[(q as Person).get_instance_id()] = (q as Person).global_position


func _ready() -> void:
	process_physics_priority = 1000
	var e := Early.new()
	e.g = self
	add_child(e)


## Фигурка вдали становится человеком на том же месте и обратно: это не появление.
static func swaps(b: Brain) -> bool:
	return b is Throng.Stroll or b is Harbor.Hand


static func seen(p: Vector3) -> bool:
	return p.distance_to(G.player.camera.global_position) < Rim.MAN - LAG and not Rim.hidden(p) and Brain.seen(p + Vector3(0, 1.0, 0), Rim.MAN)


static func who(q: Person) -> String:
	var b := "житель"
	if q.brain:
		var path := (q.brain.get_script() as Script).resource_path.get_file()
		b = path
		var up: Script = q.brain.get_script()
		if path == "":
			# Вложенный класс имени файла не знает: называем по надписи.
			b = q.brain.label(q).get_slice("\n", 0) if up else ""
	return "%s [%s]" % [q.pname, b]


## Погиб: тело лежит на месте, см. Farewell.
func _mourned(name_: String) -> bool:
	return "farewell" in G.folk and G.folk.farewell.list.any(func(r: Variant) -> bool: return is_instance_valid(r) and r.who == name_)


func _note(kind: String, text: String) -> void:
	kinds[kind] = int(kinds.get(kind, 0)) + 1
	if bad.size() < 60:
		bad.append("%s: %s" % [kind, text])


func _physics_process(_dt: float) -> void:
	if not on or G.player == null or not is_instance_valid(G.player) or not G.player.active or G.folk == null or not is_instance_valid(G.folk):
		_was.clear()
		return
	var me := G.player.global_position
	if _me == Vector3.INF or me.distance_to(_me) > 12.0 or Rim._fresh > 0.0 or G.player.asleep:
		_was.clear()  # игрока перенесли: он ещё ничего здесь не видел
	if _folk != G.folk:
		_was.clear()  # мир загружен заново
	_folk = G.folk
	_me = me
	var now := {}
	var first := _was.is_empty()
	for q: Variant in G.folk.people:
		if not is_instance_valid(q) or (q as Person).is_queued_for_deletion() or not (q as Person).is_inside_tree():
			continue
		var o := q as Person
		var id := o.get_instance_id()
		var p := o.global_position
		if _was.has(id):
			var w: Array = _was[id]
			if p.distance_to(w[0]) > JUMP and not o._veiled:
				var ship := o.brain != null and Comings.aboard(p)
				if not ship and (seen(w[0]) or seen(p)):
					if _start.has(id) and p.distance_to(_start[id]) > JUMP and minf(p.distance_to(me), (w[0] as Vector3).distance_to(me)) < CLOSE:
						near.append("%s на %.1f м в %.0f м" % [who(o), p.distance_to(w[0]), minf(p.distance_to(me), (w[0] as Vector3).distance_to(me))])
					_note("прыжок", "%s на %.1f м, до игрока %.0f м, %s -> %s" % [who(o), p.distance_to(w[0]), p.distance_to(me), (w[0] as Vector3).snappedf(0.1), p.snappedf(0.1)])
		elif not first and not swaps(o.brain) and not o.has_meta("swap") and seen(p):
			_note("появился", "%s в %.0f м" % [who(o), p.distance_to(me)])
		now[id] = [p, who(o) if not _was.has(id) or Engine.get_physics_frames() % 30 == id % 30 else _was[id][1], swaps(o.brain) or o.has_meta("swap"), o.pname]
	for id: int in _was:
		if not now.has(id) and not _was[id][2] and seen(_was[id][0]) and not _mourned(_was[id][3]):
			_note("пропал", "%s в %.0f м" % [_was[id][1], (_was[id][0] as Vector3).distance_to(me)])
	_was = now


func report() -> void:
	if not bad.is_empty():
		print("  сторож: ", kinds)
		for s in bad.slice(0, 12):
			print("  сторож   ", s)
