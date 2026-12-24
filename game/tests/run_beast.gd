extends RefCounted
## Морские гады вблизи.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.42
	var P := G.player
	var c := Vector3(P.global_position)
	for r in range(400, 6000, 160):
		var ok := false
		for i in 20:
			var p := P.global_position + Vector3(cos(i * TAU / 20.0) * r, 0, sin(i * TAU / 20.0) * r)
			if G.world.height(p.x, p.z) < -9.0 and Seas.shore(p, 300.0) > 300.0:
				c = Vector3(p.x, 0, p.z)
				ok = true
				break
		if ok:
			break
	P.set_physics_process(false)
	P.global_position = c + Vector3(0, 9, 12)
	await t.sec(6.0)
	var a := OS.get_cmdline_user_args()
	var list: Array = a[3].split(",") if a.size() > 3 else ["whale", "dolphin", "orca", "shark", "turtle", "ray"]
	var ship := Shipwright.spawn("cutter", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.2, 0)))
	ship.moored = true
	await t.sec(2.0)
	for k: String in list:
		G.folk.seas.beasts.clear()
		var pod: Array[SeaBeast] = []
		for i in {"dolphin": 5, "orca": 3}.get(k, 1):
			var b := SeaBeast.new()
			b.kind = k
			b.slot = i
			b.prey = ship
			G.folk.seas.add_child(b)
			b.global_position = c + Vector3(9 + i, -0.5, -4)
			pod.append(b)
		await t.sec(5.0)
		var b := pod[0]
		if k == "whale":
			b._t = 4.5
			await t.sec(3.0)
		if k in ["dolphin", "orca"]:
			for i in pod.size():
				pod[i]._next = 0.05 + i * 0.22
				pod[i]._dive = 0.0
			for i in 60:
				await t.sec(0.05)
				if b.global_position.y > 0.75:
					break
		for q in pod:
			q.set_process(false)
		var h := b.global_position
		var f := (b._fw * Vector3(1, 0, 1)).normalized()
		var big: float = {"whale": 3.0, "orca": 1.7, "shark": 1.2, "dolphin": 1.0}.get(k, 0.8)
		P.set_physics_process(false)
		await Y._look(t, h, (f * 1.1 + f.cross(Vector3.UP) * 3.4 + Vector3(0, 0.9, 0)) * big, "be_" + k)
		P.set_physics_process(false)
		for q in pod:
			q.queue_free()
		await t.sec(0.3)
