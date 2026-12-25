extends RefCounted
## Сверка теней на набережной, площади, улице и с высоты: см. run_drawcount.gd.
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var C: RefCounted = load("res://tests/run_drawcount.gd").new()
	C.T = t
	C._letters = "pmtv"
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = t
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	var w: Dictionary = await D._city()
	if w.is_empty():
		print("города нет")
		return
	await C._town(w)
	await C._port(w)
