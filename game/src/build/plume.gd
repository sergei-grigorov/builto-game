class_name Plume
extends RefCounted
## Дым пожара: один столб на горящий дом, тем же клубом, что у костра и трубы. Чем больше горит, тем он темнее и гуще; когда потушили -
## белый пар, а потом редкие остатки дыма. Издали пожар узнают по нему.

const NEAR := 7.5  # очаги ближе этого - один пожар
const LEAST := 3  # меньше горит - дыма ещё не видно
const MOST := 5  # столбов сразу
const TAIL := 14.0  # секунд паром и дымом исходит потушенное
const LIFE := 6.5

static var all: Array[Plume] = []

var at := Vector3.ZERO
var n := 0
var wet := false  # лили воду: сперва идёт пар
var _node: CPUParticles3D
var _cold := 0.0
var _tone := 0.25


## Раз в секунду: где сейчас горит.
static func tick(spots: Array[Vector3], dt: float) -> void:
	for q in all:
		q.n = 0
	var rest: Array[Vector3] = []
	for p in spots:
		var by: Plume = null
		for q in all:
			if G.flat(q.at - p).length() < NEAR and (by == null or G.flat(q.at - p).length() < G.flat(by.at - p).length()):
				by = q
		if by:
			by.n += 1
			by.at.y = maxf(by.at.y, p.y)
		else:
			rest.append(p)
	while rest.size() >= LEAST and all.size() < MOST:
		var from := rest[0]
		var mine := rest.filter(func(p: Vector3) -> bool: return G.flat(p - from).length() < NEAR)
		rest = rest.filter(func(p: Vector3) -> bool: return G.flat(p - from).length() >= NEAR)
		if mine.size() < LEAST:
			continue
		var q := Plume.new()
		for p: Vector3 in mine:
			q.at += p / mine.size()
		q.n = mine.size()
		q._light()
		all.append(q)
	for q: Plume in all.duplicate():
		if not q._step(dt):
			all.erase(q)


## Сюда плеснули водой.
static func soak(p: Vector3) -> void:
	for q in all:
		if G.flat(q.at - p).length() < NEAR:
			q.wet = true


static func clear() -> void:
	for q in all:
		if is_instance_valid(q._node):
			q._node.queue_free()
	all.clear()


func _light() -> void:
	_node = Fx.smoke(G.fires, at + Vector3(0, 1.4, 0))
	_node.amount = 46
	_node.lifetime = LIFE
	_node.emission_sphere_radius = 1.2
	_node.scale_amount_curve.set_point_value(0, 0.55)
	_node.color = Color(_tone, _tone * 0.97, _tone * 0.95)
	_puff(0.0)


func _puff(k: float) -> void:
	_node.scale_amount_min = lerpf(2.4, 3.8, k)
	_node.scale_amount_max = lerpf(3.6, 5.8, k)
	_node.initial_velocity_min = lerpf(1.2, 2.0, k)
	_node.initial_velocity_max = lerpf(1.7, 2.8, k)
	_node.gravity = Vector3(0.10 + G.sky.wind * 0.45, 0.10, 0.05 + G.sky.wind * 0.15)


## false - дыма больше нет.
func _step(dt: float) -> bool:
	if not is_instance_valid(_node):
		return false
	var want := 0.92  # пар
	if n > 0:
		_cold = 0.0
		var k := clampf(n / 24.0, 0.0, 1.0)
		want = lerpf(0.34, 0.20, k) + (0.14 if wet else 0.0)
		_puff(k)
		_node.emitting = true
		_node.position = at + Vector3(0, 1.4, 0)
		wet = false
	else:
		_cold += dt
		if _cold > TAIL * 0.4:
			want = 0.55  # пар вышел, дотлевает
		_puff(0.0)
		if _cold > TAIL:
			_node.emitting = false
		if _cold > TAIL + LIFE + 1.0:
			_node.queue_free()
			return false
	_tone = move_toward(_tone, want, dt * 0.16)
	_node.color = Color(_tone, _tone * 0.97, _tone * 0.95)
	return true
