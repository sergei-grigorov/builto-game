extends RefCounted
func go(t: Node, f: Vector3, _Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.hud.visible = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	P.set_physics_process(false)
	var fl: Node = G.game.flora if "flora" in G.game else G.flora
	var seen := {}
	await t.sec(3.0)
	for k: Vector2i in fl._near:
		for it: Dictionary in fl._near[k].get("items", []):
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t != "tree" or seen.has(d.m) or seen.size() >= 4:
				continue
			seen[d.m] = it
	for m: String in seen:
		var it: Dictionary = seen[m]
		var i := 0
		for r: float in [2.2, 1.3, 0.8]:
			var at: Vector3 = it.p + Vector3(r, 0, 0)
			at.y = G.world.top(at.x, at.z) + P._eye
			P.global_position = at - Vector3(0, P._eye, 0)
			P.reset_physics_interpolation()
			P.yaw = PI * 0.5
			P.pitch = 0.25
			await t.sec(1.5)
			await t.shot("m_veil_%s_%d" % [m, i])
			i += 1
