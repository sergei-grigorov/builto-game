class_name Digger
extends Node3D
## Руки игрока: копает плотную землю, собирает рыхлую в мешок, высыпает и трамбует.
## Всё происходит там, куда нажал палец.

signal said(message: String)

const REACH := 4.5
const BLOW_SECONDS := 0.4
const COLLECT_SECONDS := 0.1
const COLLECT_RADIUS := 0.6
const COLLECT_CUBIC_METRES := 0.17
const POUR_CUBIC_METRES := 0.4
const TAMP_SECONDS := 0.25
const TAMP_RADIUS := 0.7
const MARK_SIZE := 0.34

var tamping := false

var _terrain: BuiltoWorld
var _controls: TouchControls
var _camera: Camera3D
var _player: Player
var _bag: Bag
var _effort := 0.0

@onready var _mark: MeshInstance3D = $Mark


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
	_mark.visible = not target.is_empty()
	if target.is_empty():
		_effort = 0.0
		return

	_effort += delta
	if tamping:
		_tamp(target)
	elif target["loose"]:
		_collect(target)
	else:
		_dig(target)
	_show_mark(target)


func _dig(target: Dictionary) -> void:
	if _effort < BLOW_SECONDS:
		return
	_effort = 0.0
	_terrain.dig(target["position"], target["normal"], target["direction"], _player.get_feet())


func _collect(target: Dictionary) -> void:
	if _effort < COLLECT_SECONDS:
		return
	_effort = 0.0
	if _bag.room() <= 0:
		said.emit("Мешок полон. Коснись земли, чтобы высыпать")
		return
	var limit := mini(_bag.room(), _to_fill(COLLECT_CUBIC_METRES))
	_bag.add(_terrain.collect(target["position"], COLLECT_RADIUS, limit))


func _tamp(target: Dictionary) -> void:
	if _effort < TAMP_SECONDS:
		return
	_effort = 0.0
	_terrain.tamp(target["position"], TAMP_RADIUS)


func _pour(point: Vector2) -> void:
	if not _player.active:
		return
	if _bag.amount <= 0:
		said.emit("Мешок пуст. Держи палец на рыхлой земле, чтобы собрать")
		return
	var target := _aim(point)
	if target.is_empty():
		return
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


func _show_mark(target: Dictionary) -> void:
	var normal: Vector3 = target["normal"]
	var side := Vector3.RIGHT if absf(normal.x) < 0.8 else Vector3.FORWARD
	var forward := side.cross(normal).normalized()
	# Кольцо сжимается к удару: видно, когда он случится.
	var pulse := 1.0
	if not tamping and not target["loose"]:
		pulse = lerpf(1.15, 0.75, _effort / BLOW_SECONDS)
	_mark.global_transform = Transform3D(
		Basis(normal.cross(forward), normal, forward).scaled(Vector3.ONE * MARK_SIZE * pulse),
		target["position"] + normal * 0.03
	)


static func _to_fill(cubic_metres: float) -> int:
	return int(cubic_metres * BuiltoWorld.FILL_PER_CUBIC_METRE)
