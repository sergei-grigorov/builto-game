class_name Leaver
extends Brain
## Дело кончено, а игрок ещё смотрит: человек не тает в воздухе, а уходит своими ногами. В деревне - в ближайший дом, в поле - прочь,
## откуда шёл, и пропадает, только когда его уже не видно. См. Person._free_will.

const LONG := 240.0  # дольше этого не провожают

var goal := Vector3.INF
var door := false  # цель - дверь дома: в неё и войдёт
var _t := 0.0
var _gate := {}  # дверь, в которую войдёт
var _trip: Trip = null
var _in := false


## Кому уходить пешком: кто сам на земле и на виду. С палубы, из лодки и мёртвые - нет.
static func wants(q: Person, b: Brain) -> bool:
	if not b.walks or q.dead or not q.is_inside_tree() or not G.player.active:
		return false
	return not Rim.unseen(q.global_position) and Seaway.depth(q.global_position) < 0.4


static func send(q: Person) -> void:
	var b := Leaver.new()
	b.ghost = true
	b.polite = true
	var v := G.folk.at(q.global_position, 90.0)
	if not v.is_empty() and (is_same(v, q.village) or not G.folk.war.at_war(v, q.village)):
		var bd := 1e9
		for p: Vector3 in G.folk.dwellings(v):
			var d := G.flat(p).distance_to(G.flat(q.global_position))
			if d < bd:
				bd = d
				b.goal = p
		b.door = b.goal != Vector3.INF
	if not b.door:
		var d := ((q.village.p as Vector3) - q.global_position) * Vector3(1, 0, 1)
		if d.length() < 60.0:
			d = (q.global_position - G.player.global_position) * Vector3(1, 0, 1)
		b.goal = q.global_position + (d.normalized() if d.length() > 1.0 else Vector3.FORWARD) * 400.0
	q._drop_steps()
	q._get_up()
	q.collision_layer = G.LAYER_BODY
	q.brain = b


func label(q: Person) -> String:
	return Lang.t("%s, возвращается домой") % q.pname


func drive(q: Person, dt: float) -> Array:
	_t += dt
	if _trip:
		if _trip.go(q, dt):
			_trip = null
			_in = true
			q.velocity = Vector3.ZERO
		return [Vector3.INF, 0.0]
	if _in:
		# Дома. Пропадает, только когда его загородили стены.
		done = _t > LONG * 2.0 or Rim.unseen(q.global_position) or not G.ray(G.player.camera.global_position, q.global_position + Vector3(0, 1.2, 0), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty()
		return [Vector3.ZERO, 0.0]
	var v := Brain.to(q, goal)
	bound = goal if door else Vector3.INF
	if door and v.length() < 6.0 and _gate.is_empty():
		var o := G.folk.at(goal, 90.0)
		_gate = Doorway.of(o, goal + Vector3(0, 0.4, 0)) if not o.is_empty() else {}
		if _gate.is_empty():
			_gate = {"none": true}
	if _gate.has("way"):
		var way: PackedVector3Array = _gate.way
		v = Brain.to(q, way[-1])
		if v.length() < 1.2:
			var back := Doorway.back(_gate)
			back.append((_gate.f as Transform3D) * Vector3(float(_gate.get("mid", 0.0)), float(_gate.y), float(_gate.deep) * 0.5))
			_trip = Trip.walk(back)
			return [Vector3.INF, 0.0]
	if Rim.unseen(q.global_position) or _t > LONG and v.length() > 3.2 or door and not _gate.has("way") and v.length() < 3.2:
		done = true
	return [v.normalized(), 1.5]
