class_name GameWorld
extends Node3D
## Собирает мир: открывает его по сиду, ставит игрока и ждёт, пока вокруг появится земля.

const FIRST_SEED := 1

var world_seed := FIRST_SEED

var _opening := false

@onready var terrain: BuiltoWorld = %Terrain
@onready var player: Player = %Player
@onready var controls: TouchControls = %TouchControls
@onready var _cover: ColorRect = %Cover
@onready var _debug: DebugPanel = %DebugPanel
@onready var _toolbar: Toolbar = %Toolbar


func _ready() -> void:
	player.setup(terrain, controls)
	_toolbar.setup(player)
	_debug.setup(self)
	controls.buttons = [_debug.new_world_button, _toolbar.bag_slot, _toolbar.tamp_button]
	_debug.new_world_requested.connect(func() -> void: open(randi()))
	open(FIRST_SEED)


func _process(_delta: float) -> void:
	terrain.set_viewer(player.position)
	if _opening and terrain.is_settled():
		_opening = false
		_cover.hide()
		player.active = true
		_toolbar.say("Держи палец на земле, чтобы копать")


## Мир готов, игрок может ходить.
func is_open() -> bool:
	return not _opening


func open(new_seed: int) -> void:
	world_seed = new_seed
	_opening = true
	_cover.show()
	player.active = false
	controls.release_all()
	terrain.start(new_seed)
	player.place(Vector3(0.0, terrain.get_surface_height(0.0, 0.0), 0.0))
	terrain.set_viewer(player.position)
