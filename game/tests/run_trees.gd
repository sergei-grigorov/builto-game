extends RefCounted
## Деревья не лезут на крыши и друг в друга.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var F := G.folk
	var us := Time.get_ticks_usec()
	var all := []
	for x in range(-8, 9):
		for z in range(-8, 9):
			var raw := G.world.scatter(x, z, 16.0)
			for i in range(0, raw.size(), 8):
				var d: Dictionary = FloraDefs.LIST[int(raw[i + 6])]
				if d.t == "tree":
					all.append([Vector2(raw[i], raw[i + 2]), float(Flora.CROWN.get(d.m, 1.5)) * raw[i + 3]])
	print("    плитка за ", (Time.get_ticks_usec() - us) / 289, " мкс, деревьев на гектар ", int(all.size() / (272.0 * 272.0) * 10000.0))
	var bad := 0
	for i in all.size():
		for j in range(i + 1, all.size()):
			if all[i][0].distance_to(all[j][0]) < (all[i][1] + all[j][1]) * 0.75:
				bad += 1
	t.ok(bad * 50 < all.size(), "крон, что сильно залезли друг в друга: %d из %d" % [bad, all.size()])
	var n := 0
	for q in F.around(G.player.global_position, 4):
		if n >= 2 or q.get("wild", false):
			continue
		n += 1
		Ages.hurry(q)
		await t.put(q.p + Vector3(6, 1.0, 6))
		await t.sec(9.0)
		var over := 0
		for x in range(-3, 4):
			for z in range(-3, 4):
				var k: Vector2i = Flora.cell(q.fire) + Vector2i(x, z)
				if not G.flora._near.has(k):
					continue
				for it: Dictionary in G.flora._near[k].items:
					var d: Dictionary = FloraDefs.LIST[it.k]
					if d.t != "tree" or G.flora.gone.has(it.id):
						continue
					for i in (q.plots as Array).size():
						if i < (q.done as Array).size() and q.done[i] in ["house", "hall", "rich", "barrack"] and G.flat(G.vec(q.plots[i])).distance_to(G.flat(it.p)) < 2.6 + float(Flora.CROWN.get(d.m, 1.5)) * float(it.s) * 0.9:
							over += 1
		t.ok(over == 0, "%s: деревьев над крышами %d" % [q.name, over])
		await Y._look(t, q.fire + Vector3(0, 1.0, 0), Vector3(20, 11.0, 22), "tr_village%d" % n)
