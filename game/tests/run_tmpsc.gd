extends RefCounted
## Временный: что падает при разборке и откуда шьют верхние доски.


func run(t: Node, seed_v: int) -> void:
	var C: RefCounted = load("res://tests/run_scaffold.gd").new()
	C.S = load("res://tests/run_slipway.gd").new()
	C.O = load("res://tests/run_orders.gd").new()
	C.Y = load("res://tests/run_yard.gd").new()
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "nu"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var land: Vector3 = C.S._shore(t)
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(5.0)
	P.set_physics_process(true)
	await t.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.4, land.z))
	var s := G.folk.squad
	C.O._hire(s, G.folk.around(P.global_position, 3)[0], 4)
	s.order({}, "stay", true)
	var sh: Yard.Ship = C.yard(s, 13.0)
	s.store = {"log": 12, "plank": 80, "stick": 60, "rope": 4, "fiber": 80, "bread": 40}
	var out := sh.xf.basis.z * Vector3(1, 0, 1) * 9.0
	await t.put(t.ground(sh.xf.origin.x + out.x, sh.xf.origin.z + out.z) + Vector3(0, 0.3, 0))
	await t.sec(2.0)
	Scaffold.build(sh, {"sides": 2})
	await t.sec(2.0)
	print("    деталей ", C.all(sh.rid).size())
	if only.contains("n"):
		print("    пришито снизу ", C.frame_until_high(s, sh))
		s.order({}, "skin", true)
		Engine.time_scale = 4.0
		for i in 160:
			await t.sec(0.6)
			C._day()
			for m: Dictionary in s.mates:
				var q := s.person(m)
				if q and not q._steps.is_empty() and q._on and q._steps[0].get("do", "") == "build":
					var face: Vector3 = q._steps[0].face
					var gy := G.world.top(face.x, face.z)
					var k := sh.xf.affine_inverse() * face
					print("      %s доска y %.2f x %.1f z %.1f | сам y %.2f, до доски %.2f, на настиле %s" % [m.name, face.y - gy, k.x, k.z, q.global_position.y - gy, G.flat(q.global_position - face).length(), (q.brain as Mate).high])
		Engine.time_scale = 1.0
		s.order({}, "stay", true)
		await t.sec(6.0)
	if only.contains("u"):
		print("    разборка: ", Scaffold.unlay(s))
		s.order({}, "unscaf", true)
		Engine.time_scale = 5.0
		var had := {}
		var loose := 0
		for i in 2400:
			await t.sec(0.4)
			C._day()
			var now := {}
			for p in C.all(sh.rid):
				now[p.data.key] = "%s/%d y%.1f" % [p.data.k, int(p.data.lv), p.xf.origin.y]
			var n: int = G.loose.get_children().filter(func(o: Node) -> bool: return o is LooseItem and (o as LooseItem).st.id in ["stick", "plank"] and (o as Node3D).global_position.distance_to(sh.xf.origin) < 14.0).size()
			var gone := had.keys().filter(func(k: Variant) -> bool: return not now.has(k)).map(func(k: Variant) -> String: return "%s=%s" % [k, had[k]])
			if n > loose:
				print("      %4.0f с: на земле %d, исчезли: %s | заняты %s" % [i * 0.4, n, ", ".join(gone), (s.scaf.get("busy", {}) as Dictionary).keys()])
			loose = maxi(loose, n)
			had = now
			if not s.mates.any(func(m: Dictionary) -> bool: return m.job == "unscaf"):
				print("    разобрали за ", i * 0.4)
				break
		Engine.time_scale = 1.0
		print("    в запасе ", s.store)
