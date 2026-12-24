extends RefCounted
## Горы вдали: ближние склоны, снежные шапки, лес на склонах.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.44
	var P := G.player
	var best := Vector3(0, -1e9, 0)
	for x in range(-60, 61):
		for z in range(-60, 61):
			var h := G.world.height(x * 90.0, z * 90.0)
			if h > best.y:
				best = Vector3(x * 90.0, h, z * 90.0)
	print("    вершина ", best)
	var i := 0
	for far: float in [260.0, 620.0, 1100.0]:
		var at := best
		var top := -1e9
		for k in 12:
			var q := best + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * far
			var h := G.world.height(q.x, q.z)
			if h > 1.0 and h < best.y - 20.0 and (top < 0.0 or h < top):
				top = h
				at = Vector3(q.x, h, q.z)
		await t.put(at + Vector3(0, 14, 0))
		P.set_physics_process(false)
		P.global_position = at + Vector3(0, 14, 0)
		var d := best - P.eye()
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = atan2(d.y * 0.5, Vector2(d.x, d.z).length())
		await t.sec(5.0)
		await t.shot("pk_%d" % i)
		P.set_physics_process(true)
		i += 1
