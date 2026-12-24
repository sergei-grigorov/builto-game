extends RefCounted
## Природа глазами: лес, кроны вблизи, валуны, яма и насыпь, берег, дали, зима и осень.
## Арг: f лес, c вблизи, p яма, v дали, w зима, o осень, s закат, m числа.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.opt.ink = false
	Options.apply()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.hud.visible = false
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "fcpv"
	var o: Vector3 = G.player.global_position
	await t.sec(6.0)
	if only.contains("m"):
		for i in 4:
			G.player.yaw = i * TAU / 4.0
			await t.sec(0.6)
			print("    взгляд %d: %d тыс. треугольников, %d вызовов" % [i, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	var close := {}
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var m: String = str(FloraDefs.LIST[it.k].m)
			if not close.has(m) or (it.p as Vector3).distance_to(o) < (close[m].p as Vector3).distance_to(o):
				close[m] = it
	print("    рядом: ", close.keys())
	if only.contains("f"):
		await Y._look(t, o + Vector3(0, 1.2, 0), Vector3(9, 1.6, 9), "na_forest")
		await Y._look(t, o + Vector3(0, 1.0, 0), Vector3(-9, 2.6, 7), "na_forest2")
	if only.contains("c"):
		for m: String in ["oak", "birch", "fir", "pine", "bush", "berry", "rock", "rock_big", "fern", "mushroom", "flower"]:
			if close.has(m):
				var p: Vector3 = close[m].p
				var tall := m in ["oak", "birch", "fir", "pine"]
				await t.put(p + Vector3(3, 0.5, 5))
				await t.sec(2.0)
				await Y._look(t, p + Vector3(0, 2.6 if tall else 0.3, 0), Vector3(3.0, 0.0, 5.6) if tall else Vector3(1.3, 0.9, 1.9), "na_" + m)
	if only.contains("p"):
		var q: Vector3 = await Y._flat(t)
		await t.put(q + Vector3(0, 0.5, 5))
		await t.sec(4.0)
		for i in 5:
			G.terrain.dig(q + Vector3(i * 0.5 - 1.0, 0.1 - i * 0.12, 0), 0.9, 0.9)
		G.terrain.pour(q + Vector3(3.2, 0.6, 0.5), 1.2, 22)
		G.terrain.dig(q + Vector3(3.0, 0.2, 2.6), 0.4, 0.9)
		await t.sec(3.0)
		await Y._look(t, q + Vector3(0.8, -0.3, 0), Vector3(1.2, 2.6, 4.6), "na_pit")
	if only.contains("v"):
		var best := o
		for i in 260:
			var p := o + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 14.0
			p.y = G.world.height(p.x, p.z)
			if p.y > best.y:
				best = p
		await t.put(best + Vector3(0, 0.5, 0))
		await t.sec(9.0)
		for i in 3:
			var d := Vector3(cos(i * 2.1 + 0.6), 0, sin(i * 2.1 + 0.6))
			await Y._look(t, best - d * 60.0 + Vector3(0, -6, 0), d * 66.0 + Vector3(0, 14, 0), "na_vista%d" % i)
	if only.contains("s"):
		# Солнце низко: 19:36, потом ночь.
		G.sky.time = 3.817
		await t.sec(1.5)
		var lo := Vector3(G.sky.sun_from.x, 0, G.sky.sun_from.z).normalized()
		await Y._look(t, o + lo * 6.0 + Vector3(0, 1.6, 0), lo * -7.0, "na_sunset")
		await Y._look(t, o + Vector3(0, 1.4, 0), Vector3(8, 1.4, 6), "na_dusk")
		G.sky.time = 3.99
		await t.sec(1.5)
		await Y._look(t, o + Vector3(0, 1.4, 0), Vector3(8, 1.4, 6), "na_night")
		G.sky.time = 3.42
		await t.sec(1.0)
	if only.contains("w"):
		for i in 14:
			G.sky.snow_cover = 1.0
			await t.sec(0.05)
		await Y._look(t, o + Vector3(0, 1.2, 0), Vector3(9, 1.6, 9), "na_winter")
