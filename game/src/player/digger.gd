class_name Digger
extends Node
## Руки игрока: копает плотную землю, собирает рыхлую в мешок и высыпает.
## Всё происходит там, куда нажал палец.

signal said(message: String)

const REACH := 4.5
const BLOW_SECONDS := 0.4
## Кулак долетает до земли на середине замаха.
const BLOW_LANDS := 0.2
const COLLECT_SECONDS := 0.1
const GRAB_SECONDS := 0.4
const COLLECT_RADIUS := 0.6
const COLLECT_CUBIC_METRES := 0.17
const POUR_CUBIC_METRES := 0.4

var _terrain: BuiltoWorld
var _controls: TouchControls
var _camera: Camera3D
var _player: Player
var _bag: Bag
var _effort := 0.0
var _swinging := false
var _landed := false
var _grab_left := 0.0


func setup(terrain: BuiltoWorld, controls: TouchControls, player: Player, camera: Camera3D) -> void:
	_terrain = terrain
	_controls = controls
	_player = player
	_camera = camera
	_bag = player.bag
	_controls.tapped.connect(_pour)


func _physics_process(delta: float) -> void:
	var target := {}
	if _player.active and _controls.holding:
		target = _aim(_controls.hold_point)
	if target.is_empty():
		_effort = 0.0
		_swinging = false
		_landed = false
		return

	_effort += delta
	_grab_left -= delta
	if target["loose"]:
		_collect(target)
	else:
		_dig(target)


func _dig(target: Dictionary) -> void:
	if not _swinging:
		_swinging = true
		_effort = 0.0
		_player.model.work(CharacterModel.Work.DIG)
	if _effort < BLOW_LANDS:
		return
	if _landed:
		if _effort >= BLOW_SECONDS:
			_swinging = false
			_landed = false
		return
	_landed = true
	_terrain.dig(target["position"], target["normal"], target["direction"], _player.get_feet())


func _collect(target: Dictionary) -> void:
	if _effort < COLLECT_SECONDS:
		return
	_effort = 0.0
	_swinging = false
	if _bag.room() <= 0:
		said.emit("Мешок полон. Коснись земли, чтобы высыпать")
		return
	if _grab_left <= 0.0:
		_grab_left = GRAB_SECONDS
		_player.model.work(CharacterModel.Work.GRAB)
	var limit := mini(_bag.room(), _to_fill(COLLECT_CUBIC_METRES))
	_bag.add(_terrain.collect(target["position"], COLLECT_RADIUS, limit))


func _pour(point: Vector2) -> void:
	if not _player.active:
		return
	if _bag.amount <= 0:
		said.emit("Мешок пуст. Держи палец на рыхлой земле, чтобы собрать")
		return
	var target := _aim(point)
	if target.is_empty():
		return
	_player.model.work(CharacterModel.Work.THROW)
	var portion := mini(_bag.amount, _to_fill(POUR_CUBIC_METRES))
	# Бросаем от пояса, чуть вперёд: комки видно сразу, и в глаза они не летят.
	var hands := _player.get_feet() + Vector3.UP * _player.eye_height() * 0.6
	hands += -_player.basis.z * 0.5
	_bag.take(_terrain.pour(hands, target["position"], target["normal"], portion))


func _aim(point: Vector2) -> Dictionary:
	var direction := _camera.project_ray_normal(point)
	var target := _terrain.aim(_camera.project_ray_origin(point), direction, REACH)
	if not target.is_empty():
		target["direction"] = direction
	return target


static func _to_fill(cubic_metres: float) -> int:
	return int(cubic_metres * BuiltoWorld.FILL_PER_CUBIC_METRE)
