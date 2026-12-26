extends RefCounted
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	var D: GDScript = load("res://tests/run_dress.gd")
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.sky.wind = 0.15
	var sea: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 12, 24)
	await t.sec(6.0)
	var v := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
	await t.sec(9.0)
	v.freeze = true
	P.health = 100.0
	var list := [["officer", false], ["bosun", false], ["marine", false], ["british", true], ["cook", false], ["gunner", true], ["french", false], ["spanish", false], ["dutch", false], ["corsair", true]]
	for r in 2:
		var made: Array = []
		var mid := Vector3.ZERO
		for i in 5:
			var at := v.global_transform * Mate.on_deck(v, Vector3((i - 2) * 0.72, 0, v._len * 0.08 + absf(i - 2) * 0.12))
			mid += at / 5.0
			made.append(D.stand(list[r * 5 + i][0], list[r * 5 + i][1], at, at + Vector3((2 - i) * 0.15, 0, 1.0)))
		var e := mid + Vector3(0.2, 1.45, 3.6)
		P.global_position = e - Vector3(0, P._eye, 0)
		P.reset_physics_interpolation()
		var d := mid + Vector3(0, 0.9, 0) - e
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = asin(d.normalized().y)
		await t.sec(1.5)
		await t.shot("dr_deck%d" % r)
		for q: Node in made:
			q.queue_free()
