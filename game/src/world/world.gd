class_name GameWorld
extends Node3D
## Собирает мир: открывает его по сиду, ставит игрока и ждёт, пока вокруг появится земля.

const FIRST_SEED := 1
const DAB_TEXTURE_SIZE := 1024
const DABS_PER_SIDE := 10

var world_seed := FIRST_SEED

var _opening := false

@onready var terrain: BuiltoWorld = %Terrain
@onready var player: Player = %Player
@onready var clods: Clods = %Clods
@onready var sharpness: Sharpness = %Sharpness
@onready var controls: TouchControls = %TouchControls
@onready var _cover: ColorRect = %Cover
@onready var _debug: DebugPanel = %DebugPanel
@onready var _toolbar: Toolbar = %Toolbar


func _ready() -> void:
	_paint_grass()
	player.setup(terrain, controls)
	terrain.clod_thrown.connect(clods.throw)
	_toolbar.setup(player)
	player.landed.connect(_stomp)
	_debug.setup(self)
	controls.buttons = [_debug.new_world_button, _toolbar.bag_slot]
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
	clods.clear()
	terrain.start(new_seed)
	player.place(Vector3(0.0, terrain.get_surface_height(0.0, 0.0), 0.0))
	terrain.set_viewer(player.position)


## Мазки травы считаются один раз при запуске, дальше шейдер только читает готовую текстуру.
func _paint_grass() -> void:
	var pixels := BuiltoLook.make_dabs(DAB_TEXTURE_SIZE, DABS_PER_SIDE)
	var image := Image.create_from_data(
		DAB_TEXTURE_SIZE, DAB_TEXTURE_SIZE, true, Image.FORMAT_RGBA8, pixels
	)
	var material := terrain.material as ShaderMaterial
	var texture := ImageTexture.create_from_image(image)
	material.set_shader_parameter("dabs", texture)


## Игрок приземлился: насыпь под ним утаптывается, целиком и за несколько прыжков.
func _stomp(feet: Vector3) -> void:
	match terrain.stomp(feet):
		-1:
			return
		0:
			_toolbar.say("Утрамбовано")
			clods.puff(feet, 0.2, 16)
		1:
			_toolbar.say("Ещё прыжок, и земля станет плотной")
			clods.puff(feet, 0.13, 9)
		_:
			_toolbar.say("Прыгай дальше: насыпь утрамбуется")
			clods.puff(feet, 0.13, 9)
