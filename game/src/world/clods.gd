class_name Clods
extends Node3D
## Земля в полёте: мягкие комки летят дугой и поднимают облачка пыли. Мир узнаёт о них раньше
## показа, здесь только картинка.

const CLOD_LIMIT := 64
const PUFF_LIMIT := 48
const PUFF_SECONDS := 0.55
const GRAVITY := 14.0
## Из порции рисуем столько комков: один крупный и мелочь вокруг.
const CLOD_SIZES: Array[float] = [1.0, 0.62, 0.45]

var _clods: Array[Clod] = []
var _puffs: Array[Puff] = []
var _random := RandomNumberGenerator.new()

@onready var _clod_view: MultiMeshInstance3D = $ClodView
@onready var _puff_view: MultiMeshInstance3D = $PuffView


class Clod:
	var position: Vector3
	var velocity: Vector3
	var spin_axis: Vector3
	var spin: float
	var size: Vector3
	var look: Color
	var age := 0.0
	var life: float


class Puff:
	var position: Vector3
	var drift: Vector3
	var size: float
	var age := 0.0


func _ready() -> void:
	_clod_view.multimesh.instance_count = CLOD_LIMIT
	_puff_view.multimesh.instance_count = PUFF_LIMIT
	_clod_view.multimesh.visible_instance_count = 0
	_puff_view.multimesh.visible_instance_count = 0


func _process(delta: float) -> void:
	if _clods.is_empty() and _puffs.is_empty():
		return
	_move_clods(delta)
	_move_puffs(delta)


## Порция земли летит из точки в точку заданное время.
func throw(from: Vector3, to: Vector3, seconds: float, cubic_metres: float) -> void:
	var radius := clampf(pow(cubic_metres * 0.24, 1.0 / 3.0) * 0.75, 0.07, 0.2)
	for share in CLOD_SIZES:
		if _clods.size() >= CLOD_LIMIT:
			return
		var spread := (1.0 - share) * 0.45
		var clod := Clod.new()
		clod.life = seconds * _random.randf_range(0.85, 1.0)
		clod.position = from + _scatter(0.12 + spread * 0.5)
		var target := to + _scatter(spread) + Vector3.DOWN * 0.1
		clod.velocity = (target - clod.position) / clod.life
		clod.velocity.y += GRAVITY * clod.life * 0.5
		clod.spin_axis = (_scatter(1.0) + Vector3.UP * 0.01).normalized()
		clod.spin = _random.randf_range(2.0, 7.0)
		clod.size = (
			Vector3(_random.randf_range(0.85, 1.15), _random.randf_range(0.75, 0.95), 1.0)
			* radius
			* share
		)
		clod.look = Color(_random.randf(), _random.randf(), 0.0)
		_clods.append(clod)
	_puff(from, radius * 0.9)


func clear() -> void:
	_clods.clear()
	_puffs.clear()
	_clod_view.multimesh.visible_instance_count = 0
	_puff_view.multimesh.visible_instance_count = 0


func _move_clods(delta: float) -> void:
	var view := _clod_view.multimesh
	var alive: Array[Clod] = []
	for clod in _clods:
		clod.age += delta
		clod.velocity.y -= GRAVITY * delta
		clod.position += clod.velocity * delta
		if clod.age < clod.life:
			var turn := Basis(clod.spin_axis, clod.spin * clod.age)
			view.set_instance_transform(
				alive.size(), Transform3D(turn * Basis.from_scale(clod.size), clod.position)
			)
			view.set_instance_custom_data(alive.size(), clod.look)
			alive.append(clod)
		elif clod.size.x > 0.08:
			_puff(clod.position, clod.size.x)
	_clods = alive
	view.visible_instance_count = alive.size()


func _move_puffs(delta: float) -> void:
	var view := _puff_view.multimesh
	var alive: Array[Puff] = []
	for puff in _puffs:
		puff.age += delta
		var life := 1.0 - puff.age / PUFF_SECONDS
		if life <= 0.0:
			continue
		puff.position += puff.drift * delta * life
		var size := puff.size * (1.5 - life * 0.9)
		view.set_instance_transform(
			alive.size(), Transform3D(Basis.from_scale(Vector3.ONE * size), puff.position)
		)
		view.set_instance_custom_data(alive.size(), Color(life, 0.0, 0.0))
		alive.append(puff)
	_puffs = alive
	view.visible_instance_count = alive.size()


func _puff(place: Vector3, size: float) -> void:
	for i in 2:
		if _puffs.size() >= PUFF_LIMIT:
			return
		var puff := Puff.new()
		puff.position = place + _scatter(size)
		puff.drift = _scatter(0.5) + Vector3.UP * 0.5
		puff.size = size * _random.randf_range(0.8, 1.3)
		_puffs.append(puff)


func _scatter(reach: float) -> Vector3:
	return Vector3(
		_random.randf_range(-reach, reach),
		_random.randf_range(-reach, reach) * 0.5,
		_random.randf_range(-reach, reach)
	)
