class_name Leaver
extends Brain
## Дело кончено, а игрок ещё смотрит: человек не тает в воздухе, а уходит своими ногами. В деревне - в ближайший дом, в поле - прочь,
## откуда шёл, и пропадает, только когда его уже не видно. См. Person._free_will.

const LONG := 240.0  # дольше этого не провожают

var goal := Vector3.INF
var door := false  # цель - дверь дома: в неё и войдёт
var _t := 0.0


## Кому уходить пешком: кто сам на земле и на виду. С палубы, из лодки и мёртвые - нет.
static func wants(q: Person, b: Brain) -> bool:
	if q.dead or b is Leaver or b.get("ship") != null or b.get("boat") != null or not q.is_inside_tree() or not G.player.active:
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
	var v := Brain.to(q, goal)
	bound = goal if door else Vector3.INF
	if door and v.length() < 3.2 or Rim.unseen(q.global_position) or _t > LONG and v.length() > 3.2:
		done = true
	return [v.normalized(), 1.5]
