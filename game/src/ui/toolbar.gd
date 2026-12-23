class_name Toolbar
extends Label
## Подсказка под датой: появляется и сама гаснет.

const MESSAGE_SECONDS := 2.5

var _message_left := 0.0


func setup(player: Player) -> void:
	player.digger.said.connect(say)


func say(message: String) -> void:
	text = message
	_message_left = MESSAGE_SECONDS


func _process(delta: float) -> void:
	_message_left -= delta
	modulate.a = clampf(_message_left * 2.0, 0.0, 1.0)
