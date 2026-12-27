extends RefCounted
## Башня tower3 на склоне: площадка под галереей, со всех сторон и снизу.
func eye(t: Node, at: Vector3, to: Vector3, name_: String) -> void:
	var P := G.player
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	await t.sec(2.0)
	await t.shot(name_)
func steep(p: Vector3) -> float:
	var lo := INF
	var hi := -INF
	for i in 12:
		var y := G.world.top(p.x + cos(i * TAU / 12.0) * 4.5, p.z + sin(i * TAU / 12.0) * 4.5)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return hi - lo
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var F := G.folk
	var P := G.player
	var S: RefCounted = load("res://tests/run_storeys.gd").new()
	var H: RefCounted = load("res://tests/run_homes.gd").new()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 1.42
	for q in F.around(P.global_position, 3):
		if q.style in ["wood", "stone"]:
			S._near.append(q)
	S._near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.has("hist")) < int(b.has("hist")))
	F.era = {"brick": true, "iron": true, "tiles": true}
	var best := []
	for k in 3:  # из трёх башен снимаем ту, что на самом крутом месте
		if S._near.is_empty():
			break
		var v: Dictionary = await S._roomy(t, false)
		var had: int = (v.done as Array).size()
		H._start(F, v, "tower3")
		if (v.done as Array).size() == had:
			S._near.pop_front()
			continue
		F._finish(v)
		var at := G.vec(v.plots[-1])
		print("БАШНЯ %d: %s, место %s, перепад под ней %.2f м" % [k, v.name, at.snappedf(0.1), steep(at)])
		if best.is_empty() or steep(at) > float(best[1]):
			best = [at, steep(at)]
	if best.is_empty():
		print("БАШНИ НЕТ")
		return
	var at: Vector3 = best[0]
	print("СНИМАЕМ ", at.snappedf(0.1), " перепад ", snappedf(best[1], 0.01))
	P.set_physics_process(false)
	P.global_position = at + Vector3(12, 8, 0)
	await t.sec(20.0)
	for i in 8:
		var a := i * TAU / 8.0
		var p := at + Vector3(cos(a) * 13.0, 0, sin(a) * 13.0)
		p.y = maxf(G.world.top(p.x, p.z), at.y - 3.0) + 2.2
		await eye(t, p, at + Vector3(0, 3.0, 0), "x_tower_%d" % i)
	for i in 4:
		var a := i * TAU / 4.0 + 0.4
		var p := at + Vector3(cos(a) * 6.5, 0, sin(a) * 6.5)
		p.y = G.world.top(p.x, p.z) + 1.0
		await eye(t, p, at + Vector3(0, 0.6, 0), "x_tower_foot%d" % i)
	P.set_physics_process(true)
	print("ГОТОВО x_tower")
