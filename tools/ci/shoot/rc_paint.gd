extends RefCounted
func go(t: Node, _f: Vector3, Y: RefCounted) -> void:
	var T: RefCounted = load("res://tests/run_repaint.gd").new()
	T.Y = Y
	T.R = load("res://tests/run_repair.gd").new()
	T.R.Y = Y
	T.R.O = load("res://tests/run_orders.gd").new()
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.40
	T.s = G.folk.crew
	T.R.crew = T.s
	await T._i(t)
