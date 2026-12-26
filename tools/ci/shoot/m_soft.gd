extends RefCounted
## Округлые вещи вблизи: свет без граней. Ряд предметов на земле, утро и вечер.
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	P.set_physics_process(false)
	var at := P.global_position
	var sets := [["f_bench", "f_chair", "f_wheel", "f_ladder", "f_workbench"], ["pan", "bellows", "candle", "lamp", "paddle"], ["banana", "coconut", "shell", "corn", "carrot"], ["pick_iron", "shovel_iron", "spear_iron", "f_anchor", "f_cannon"]]
	for h: float in [0.36, 0.70]:
		G.sky.time = floorf(G.sky.time) + 1.0 + h
		for k in sets.size():
			var box := Node3D.new()
			t.add_child(box)
			var x := -2.0
			for m: String in sets[k]:
				var n := G.model(m, box)
				var s: float = 0.75 / maxf(0.05, G.mesh(m).get_aabb().get_longest_axis_size())
				n.scale = Vector3.ONE * s
				n.global_position = at + Vector3(x, 1.2, -2.2) - G.mesh(m).get_aabb().get_center() * s
				x += 1.0
			P.yaw = 0.0
			P.pitch = -0.05
			await t.sec(1.5)
			await t.shot("m_soft_%d_%d" % [int(h * 100), k])
			box.queue_free()
	P.set_physics_process(true)
