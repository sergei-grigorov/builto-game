extends RefCounted
func go(t: Node, f: Vector3, _Y: RefCounted) -> void:
	var W: RefCounted = load("res://tests/run_wild.gd").new()
	await W.go(t, f, "fmrvbd")
	print("ГОТОВО")
