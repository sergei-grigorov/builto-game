extends RefCounted
## Окна и дверь дома: издали простые, вплотную настоящие; шов между ними, тень, открытая дверь.
func eye(t: Node, a: Vector3, b: Vector3, n: String, wait := 1.0) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = a - Vector3(0, P._eye, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := b - a
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(wait)
	await t.shot(n)

func go(t: Node, f: Vector3, _Y: RefCounted) -> void:
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.42
	var got: Dictionary = load("res://tests/run_towns.gd").make(3)
	var v: Dictionary = got.v
	G.player.global_position = v.p + Vector3(0, 6, 0)
	G.player.set_physics_process(false)
	await t.sec(12.0)
	var lots: Array = (v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1 and Houses.has(l[4]) and Ruins.stage(l[4]) < 0)
	lots.sort_custom(func(a: Array, b: Array) -> bool: return Quarter.tall_of(a[4]) > Quarter.tall_of(b[4]))
	for i in 2:
		var l: Array = lots[i * 3]
		var x := Quarter.xf(l)
		var d := Quarter.size_of(l[4]).y * 0.5
		var mid := x * Vector3(0, 2.6, -d)
		print("ДОМ ", l[4])
		for m: float in [22.0, 12.0, 8.0, 5.0, 2.6]:
			await eye(t, x * Vector3(1.2, 1.7, -d - m), mid if m > 4.0 else x * Vector3(0, 1.6, -d), "sc_windows_%d_%d" % [i, int(m)], 6.0 if m > 20.0 else 1.6)
		for id in G.build.structure.near(x * Vector3(0, 1.2, -d), 3.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.item == "door" and p.node is Fitted and not p.data.get("open", false):
				(p.node as Fitted).toggle()
				break
		await eye(t, x * Vector3(0.6, 1.7, -d - 3.2), x * Vector3(0, 1.4, 0), "sc_windows_%d_open" % i, 2.0)
		await eye(t, x * Vector3(0, 1.7, 0.6), x * Vector3(0, 1.5, -d), "sc_windows_%d_in" % i, 2.0)
