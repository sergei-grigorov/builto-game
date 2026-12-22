class_name Toolbar
extends VBoxContainer
## Панель внизу: подсказка, мешок и трамбовка.

const MESSAGE_SECONDS := 2.5

var _message_left := 0.0

@onready var bag_slot: BagSlot = $Slots/BagSlot
@onready var tamp_button: Button = $Slots/TampButton
@onready var _message: Label = $Message


func setup(player: Player) -> void:
	bag_slot.setup(player.bag)
	tamp_button.toggled.connect(func(pressed: bool) -> void: player.digger.tamping = pressed)
	player.digger.said.connect(say)


func say(text: String) -> void:
	_message.text = text
	_message_left = MESSAGE_SECONDS


func _process(delta: float) -> void:
	_message_left -= delta
	_message.modulate.a = clampf(_message_left * 2.0, 0.0, 1.0)
