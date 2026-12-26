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
	var hearth: Glow = null
	var most := 0.0
	for g in all:
		if g.is_visible_in_tree() and g.power > 0.0:
			var d := g.global_position.distance_to(eye)
			if d < 48.0 + g.reach:
				best.append([d / (g.reach * 0.5 + 1.0), d, g])
				var sum := g.power * g.reach * g.reach / (d + g.reach)
				if d < 24.0 and sum > most:
					most = sum
					hearth = g
	# Большому огню место всегда: иначе четверо с факелами, встав рядом с игроком, гасили костёр на всю деревню.
	for q: Array in best:
		if q[2] == hearth:
			q[0] = -1.0
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# Свечи одной люстры - один огонь поярче: иначе они заняли бы все места.
	var pick := {}  # огонь -> во сколько раз ярче
	for q: Array in best:
		var near: Array = pick.keys().filter(func(o: Glow) -> bool: return o.global_position.distance_to((q[2] as Glow).global_position) < 0.9)
		if not near.is_empty():
			pick[near[0]] = minf(pick[near[0]] + 0.12 * (q[2] as Glow).power / maxf((near[0] as Glow).power, 0.01), 1.5)
		elif pick.size() < LIMIT:
			pick[q[2]] = 1.0
		else:
			break
	# Место переходит от огня к огню не рывком: прежний сперва гаснет, потом разгорается новый.
	var wait := pick.keys().filter(func(g: Glow) -> bool: return not g in _held)
	var lit := 0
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
			at = Vector4(p.x, p.y, p.z, 1.0 / (g.reach * g.reach * maxf(_share[i], 0.01)))  # разгорается пятном от середины: яркостью вышло бы темнее у соседних огней
			var l := g.color.lerp(Color.WHITE, 0.22).srgb_to_linear() * g.power * float(pick.get(g, 1.0)) * room * clampf((48.0 + g.reach - p.distance_to(eye)) * 0.2, 0.0, 1.0)
			c = Vector4(l.r, l.g, l.b, 0.0)
		RenderingServer.global_shader_parameter_set("fire%d" % i, at)
		RenderingServer.global_shader_parameter_set("glow%d" % i, c)
	return lit
