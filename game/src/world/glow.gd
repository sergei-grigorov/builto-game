class_name Glow
extends Node3D
## Источник света от огня: костёр, факел, лампа. Настоящих ламп у движка нет - Sky3D берёт четыре ближних
## огня и отдаёт их шейдерам числами. Так огонь почти ничего не стоит видеочипу и не тормозит при появлении.

const LIMIT := 4

static var all: Array[Glow] = []

var color := Color.WHITE
var reach := 6.0
var power := 1.0


static func make(parent: Node, c: Color, r: float, e: float, at := Vector3.ZERO) -> Glow:
	var g := Glow.new()
	g.color = c
	g.reach = r
	g.power = e
	g.position = at
	parent.add_child(g)
	return g


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


static var _held: Array = [null, null, null, null]  # кому сейчас отдано каждое место
static var _share: Array[float] = [0.0, 0.0, 0.0, 0.0]  # и насколько он разгорелся


## Отдать шейдерам самые заметные огни. Дальний прибавляет яркость плавно, чтобы свет не вспыхивал.
## room - сколько ещё можно добавить света 0..1: днём огонь виден, но землю не красит, а в сумерках
## добавляет ровно столько, чтобы трава не выгорала до жёлтого.
static func push(eye: Vector3, room: float, dt := 1.0) -> int:
	var best: Array = []
	var most := 0.0
	var top := -1
	for i in all.size():
		var g := all[i]
		if g.power <= 0.0:
			continue
		var d := g.global_position.distance_to(eye)
		if d < 48.0 + g.reach and g.is_visible_in_tree():
			var sum := g.power * g.reach * g.reach / (d + g.reach)
			if d < 24.0 and sum > most:
				most = sum
				top = best.size()
			best.append([d / (g.reach * 0.5 + 1.0), i])
	# Большому огню место всегда: иначе четверо с факелами, встав рядом с игроком, гасили костёр на всю деревню.
	if top >= 0:
		best[top][0] = -1.0
	best.sort()  # по первому числу; сравнивает сам движок: огней в городке десятки, и расставляют их каждый кадр
	# Свечи одной люстры - один огонь поярче: иначе они заняли бы все места.
	var pick := {}  # огонь -> во сколько раз ярче
	for q: Array in best:
		var g := all[q[1]]
		var at := g.global_position
		var near: Glow = null
		for o: Glow in pick:
			if o.global_position.distance_to(at) < 0.9:
				near = o
				break
		if near:
			pick[near] = minf(pick[near] + 0.12 * g.power / maxf(near.power, 0.01), 1.5)
		elif pick.size() < LIMIT:
			pick[g] = 1.0
		else:
			break
	# Место переходит от огня к огню не рывком: прежний сперва гаснет, потом разгорается новый.
	var wait := pick.keys().filter(func(g: Glow) -> bool: return not g in _held)
	var lit := 0
	var reach_ := AABB()  # всё, куда достаёт хоть один огонь
	for i in LIMIT:
		var g: Glow = _held[i] if is_instance_valid(_held[i]) and (_held[i] as Glow).is_visible_in_tree() else null
		_share[i] = move_toward(_share[i], 1.0 if pick.has(g) else 0.0, dt * 4.0) if g else 0.0
		if _share[i] <= 0.0 and not pick.has(g):
			g = wait.pop_front() if not wait.is_empty() else null
			_share[i] = minf(dt * 4.0, 1.0) if g else 0.0
		_held[i] = g
		var at := Vector4(0, -9999, 0, 1)
		var c := Vector4.ZERO
		if g:
			lit += 1
			var p := g.global_position
			var r := g.reach * sqrt(maxf(_share[i], 0.01))
			var box := AABB(p - Vector3.ONE * r, Vector3.ONE * r * 2.0)
			reach_ = box if lit == 1 else reach_.merge(box)
			at = Vector4(p.x, p.y, p.z, 1.0 / (g.reach * g.reach * maxf(_share[i], 0.01)))  # разгорается пятном от середины: яркостью вышло бы темнее у соседних огней
			var l := g.color.lerp(Color.WHITE, 0.22).srgb_to_linear() * g.power * float(pick.get(g, 1.0)) * room * clampf((48.0 + g.reach - p.distance_to(eye)) * 0.2, 0.0, 1.0)
			c = Vector4(l.r, l.g, l.b, 0.0)
		RenderingServer.global_shader_parameter_set("fire%d" % i, at)
		RenderingServer.global_shader_parameter_set("glow%d" % i, c)
	# Шар вокруг всех огней: кто за ним, тот о них и не спрашивает, см. fires_on в toon. Шар по углам куба, поэтому с запасом.
	var mid := reach_.get_center()
	RenderingServer.global_shader_parameter_set("fire_box", Vector4(mid.x, mid.y, mid.z, reach_.size.length_squared() * 0.25))
	return lit
