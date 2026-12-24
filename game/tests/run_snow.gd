extends RefCounted
## Снег глазами: полный покров, тает пятнами, след у деревни.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.hud.visible = false
	var P := G.player
	P.set_physics_process(false)
	P.global_position += Vector3(0, 3, 0)
	await t.sec(6.0)
	for q: Array in [["1", 1.0, -0.35], ["2", 1.0, -0.06], ["3", 0.4, -0.35], ["4", 0.15, -0.25]]:
		for i in 12:
			G.sky.snow_cover = q[1]
			await t.sec(0.05)
		P.pitch = q[2]
		await t.sec(0.2)
		G.sky.snow_cover = q[1]
		await t.sec(0.1)
		print("    снег ", G.sky.snow_cover)
		await t.shot("w_" + q[0])
