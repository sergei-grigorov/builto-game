extends RefCounted
## Как часто артель находит руду: сто мест на суше, поиск вокруг каждого.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var c := G.player.global_position
	var n := 0
	var hit := {}
	for i in 60:
		var a := i * 2.4
		var p := c + Vector3(cos(a), 0, sin(a)) * (60.0 + i * 45.0)
		if G.world.height(p.x, p.z) < 2.0 or G.world.water_level(p.x, p.z) > -900.0:
			continue
		n += 1
		for id: String in Mine.ORES:
			var q := Mine.vein(G.world, p, Mine.mat_of(id), Mine.SEEK)
			if q != Vector3.INF:
				hit[id] = int(hit.get(id, 0)) + 1
	print("    мест ", n, " нашли: ", hit)
	t.ok(int(hit.get("ore_iron", 0)) > n * 0.3, "железо находят в %d из %d мест" % [int(hit.get("ore_iron", 0)), n])
