extends RefCounted
## Осмотреться на старте: снимки в четыре стороны.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	print("старт ", G.player.global_position, " биом ", G.world.biome(G.player.global_position.x, G.player.global_position.z))
	t.stats()
	await t.shot("look0")
	for i in 3:
		t.P.yaw += PI * 0.5
		await t.sec(0.4)
		await t.shot("look%d" % (i + 1), 0.6)
	t.stats()
	for v in G.folk.around(G.player.global_position, 1).slice(0, 3):
		print("деревня ", v.name, " ", v.style, " ", v.p, " ", v.p.distance_to(G.player.global_position))
