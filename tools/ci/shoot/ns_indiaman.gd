extends RefCounted
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.player.health = 100.0
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	G.player.set_physics_process(false)
	var at: Vector3 = Y._sea()
	G.player.global_position = at + Vector3(0, 20, 50)
	await t.sec(3.0)
	await load("res://tests/run_abode.gd").new().one(t, "indiaman", at, true)
	print("ГОТОВО")
