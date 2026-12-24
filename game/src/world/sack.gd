class_name Sack
extends StaticBody3D
## Мешок с вещами на месте гибели.

var items: Array = []


func setup(list: Array) -> void:
	items = list
	collision_layer = G.LAYER_LOOSE
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.6, 0.6, 0.6)
	cs.shape = b
	cs.position.y = 0.3
	add_child(cs)
	G.model("sack", self)


func take() -> void:
	var rest := []
	for st: Dictionary in items:
		if G.player.bag.weight() + Items.weight(st) < Bag.LIMIT and G.player.bag.room_for(st) > 0:
			G.player.bag.gain(st, global_position)
		else:
			rest.append(st)
	items = rest
	G.snd.ui("bag")
	if items.is_empty():
		G.game.sacks.erase(self)
		queue_free()
	else:
		G.say(Lang.t("Остальное не унести: слишком тяжело"))
