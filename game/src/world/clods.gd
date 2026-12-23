class_name Clods
extends Node3D
## Земля в полёте: мягкие комки летят дугой и поднимают облачка пыли. Мир узнаёт о них раньше
## показа, здесь только картинка. Упавшие комья какое-то время лежат сверху.

const CLOD_LIMIT := 64
const REST_LIMIT := 40
const REST_SECONDS := 45.0
const REST_CHECK_SECONDS := 0.5
const PUFF_LIMIT := 72
const PUFF_SECONDS := 0.7
## Клубов на одно облачко.
const PUFFS_TOGETHER := 4
const GRAVITY := 14.0
## Из порции рисуем столько комков: один крупный и мелочь вокруг.
const CLOD_SIZES: Array[float] = [1.0, 0.62, 0.45]

var _clods: Array[Clod] = []
var _puffs: Array[Puff] = []
var _resting: Array[Clod] = []
var _terrain: BuiltoWorld
var _until_check := 0.0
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
	var look: float
	var age := 0.0


func _ready() -> void:
	_clod_view.multimesh.instance_count = CLOD_LIMIT + REST_LIMIT
	_puff_view.multimesh.instance_count = PUFF_LIMIT
	_clod_view.multimesh.visible_instance_count = 0
	_puff_view.multimesh.visible_instance_count = 0


func setup(terrain: BuiltoWorld) -> void:
	_terrain = terrain


func _process(delta: float) -> void:
	if _clods.is_empty() and _puffs.is_empty() and _resting.is_empty():
		return
	_check_resting(delta)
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
	puff(from, radius * 0.9, PUFFS_TOGETHER)


## Клубы пыли вокруг точки.
func puff(place: Vector3, size: float, count: int) -> void:
	for i in count:
		if _puffs.size() >= PUFF_LIMIT:
			return
		var aside := _scatter(1.0)
		var cloud := Puff.new()
		cloud.position = place + aside * size * 1.6
		cloud.drift = aside * size * 5.0 + Vector3.UP * _random.randf_range(0.3, 0.8)
		cloud.size = size * _random.randf_range(0.55, 1.05)
		cloud.look = _random.randf()
		_puffs.append(cloud)


func clear() -> void:
	_clods.clear()
	_resting.clear()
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
			continue
		if clod.size.x > 0.08:
			puff(clod.position, clod.size.x, PUFFS_TOGETHER)
		if _random.randf() < 0.45:
			_lay_down(clod)
	_clods = alive
	var shown := alive.size()
	for clod in _resting:
		# Под конец ком уходит в землю.
		var share := smoothstep(0.0, 1.0, clod.life - clod.age)
		var turn := Basis(clod.spin_axis, clod.spin)
		view.set_instance_transform(
			shown, Transform3D(turn * Basis.from_scale(clod.size * share), clod.position)
		)
		view.set_instance_custom_data(shown, clod.look)
		shown += 1
	view.visible_instance_count = shown


func _lay_down(clod: Clod) -> void:
	var hit := _terrain.aim(clod.position + Vector3.UP * 0.8, Vector3.DOWN, 2.4)
	if hit.is_empty():
		return
	if _resting.size() >= REST_LIMIT:
		_resting.pop_front()
	clod.position = hit["position"] + Vector3.UP * clod.size.y * 0.35
	clod.age = 0.0
	clod.life = REST_SECONDS * _random.randf_range(0.6, 1.0)
	_resting.append(clod)


## Землю под комом могли убрать: тогда и его нет.
func _check_resting(delta: float) -> void:
	for clod in _resting:
		clod.age += delta
	_until_check -= delta
	if _until_check > 0.0:
		return
	_until_check = REST_CHECK_SECONDS
	_resting = _resting.filter(
		func(clod: Clod) -> bool:
			if clod.age >= clod.life:
				return false
			var hit := _terrain.aim(clod.position + Vector3.UP * 0.5, Vector3.DOWN, 1.0)
			return (
				not hit.is_empty()
				and absf(hit["position"].y - clod.position.y) < clod.size.y * 0.8 + 0.04
			)
	)


func _move_puffs(delta: float) -> void:
	var view := _puff_view.multimesh
	var alive: Array[Puff] = []
	for cloud in _puffs:
		cloud.age += delta
		var life := 1.0 - cloud.age / PUFF_SECONDS
		if life <= 0.0:
			continue
		cloud.position += cloud.drift * delta * life
		# Быстро раздувается, потом съёживается до нуля.
		var size := cloud.size * minf((1.0 - life) * 6.0 + 0.3, 1.0) * smoothstep(0.0, 0.65, life)
		view.set_instance_transform(
			alive.size(), Transform3D(Basis.from_scale(Vector3.ONE * size), cloud.position)
		)
		view.set_instance_custom_data(alive.size(), Color(cloud.look, 0.0, 0.0))
		alive.append(cloud)
	_puffs = alive
	view.visible_instance_count = alive.size()


func _scatter(reach: float) -> Vector3:
	return Vector3(
		_random.randf_range(-reach, reach),
		_random.randf_range(-reach, reach) * 0.5,
		_random.randf_range(-reach, reach)
	)
