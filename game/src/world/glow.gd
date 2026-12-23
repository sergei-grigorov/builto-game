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


## Отдать шейдерам самые заметные огни. Дальний прибавляет яркость плавно, чтобы свет не вспыхивал.
## room - сколько ещё можно добавить света 0..1: днём огонь виден, но землю не красит, а в сумерках
## добавляет ровно столько, чтобы трава не выгорала до жёлтого.
static func push(eye: Vector3, room: float) -> int:
	var best: Array = []
	for g in all:
		if g.is_visible_in_tree() and g.power > 0.0:
			var d := g.global_position.distance_to(eye)
			if d < 48.0 + g.reach:
				best.append([d / (g.reach * 0.5 + 1.0), d, g])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in LIMIT:
		var at := Vector4(0, -9999, 0, 1)
		var c := Vector4.ZERO
		if i < best.size():
			var g: Glow = best[i][2]
			var p := g.global_position
			at = Vector4(p.x, p.y, p.z, 1.0 / (g.reach * g.reach))
			var l := g.color.lerp(Color.WHITE, 0.22).srgb_to_linear() * g.power * room * clampf((48.0 + g.reach - best[i][1]) * 0.2, 0.0, 1.0)
			c = Vector4(l.r, l.g, l.b, 0.0)
		RenderingServer.global_shader_parameter_set("fire%d" % i, at)
		RenderingServer.global_shader_parameter_set("glow%d" % i, c)
	return mini(best.size(), LIMIT)
