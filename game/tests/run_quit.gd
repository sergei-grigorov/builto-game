extends RefCounted
func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	await t.sec(0.5)
