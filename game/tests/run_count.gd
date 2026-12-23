extends RefCounted
func run(t: Node, seed_v: int) -> void:
	for n: String in ["p_brick","p_brick2","p_log","p_log1","p_plank","p_block","p_block2","p_tiles","p_tiles1","p_thatch","p_thatch1","p_beam","p_beam1","p_adobe","p_peeled","p_peeled1","p_stick","p_birch","p_shingle","p_stone0","p_bamboo"]:
		var m := G.mesh(n)
		print(n, " ", m.get_faces().size() / 3 if m else -1)
	await t.sec(0.1)
