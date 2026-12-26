extends RefCounted
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	await load("res://tests/run_dress.gd").new()._rows(t, Y)
