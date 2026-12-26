extends RefCounted
## Временный: кадры ремонта. Время на снимке стоит.


func run(t: Node, seed_v: int) -> void:
	var R: RefCounted = load("res://tests/run_repair.gd").new()
	R.Y = load("res://tests/run_yard.gd").new()
	R.O = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.40
	R.crew = G.folk.crew
	var crew: Squad = R.crew
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bh"
	if only.contains("i"):
		for n: String in ["brig", "cutter"]:
			var v: Vehicle = await R._ship(t, n, R.Y._sea(), 5)
			print("    ", n, " люк ", Repair.hatch(v, 0.0), " трапов ", v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "ladder").size(), " сеток ", v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "grate").size())
			for l: Dictionary in Berth.levels(v):
				print("      ярус ", snappedf(l.y, 0.01), " z ", (l.wide.keys() as Array).min(), "..", (l.wide.keys() as Array).max())
			var z := -v._len * 0.5
			while z < v._len * 0.5:
				var row := []
				for x: float in [-1.0, -0.6, -0.3, 0.0, 0.3, 0.6, 1.0]:
					row.append("%.2f" % Repair.ground(v, x, z, 9.0))
				print("      z %.2f: %s" % [z, " ".join(row)])
				z += 0.4
			await R._clean(t)
	if only.contains("b"):
		var v: Vehicle = await R._ship(t, "brig", R.Y._sea(), 7)
		v.breach(R._side(v, 2.0, -0.4, 1.0), 0.4)
		v.flood(0.03)
		var got := {}
		for i in 1500:
			await t.get_tree().process_frame
			for j: Dictionary in crew.mend.chores:
				var q := crew.person(j.m)
				if q == null:
					continue
				var f := Vector3(-sin(q._yaw), 0, -cos(q._yaw))
				var side := f.cross(Vector3.UP)
				var me := q.global_position + Vector3(0, 0.95, 0)
				if j.k == "plug" and j.p == "hole" and not got.has("carry"):
					got.carry = true
					await _snap(t, me + f * 1.5 + side * 1.0 + Vector3(0, 0.45, 0), me + Vector3(0, 0.2, 0), "rq_carry")
				elif j.k == "plug" and j.p == "lay" and float(j.get("t", 0.0)) > 0.12 and not got.has("lay"):
					got.lay = true
					await _snap(t, me - f * 0.2 + side * 1.5 + Vector3(0, 0.55, 0), me + f * 0.4 - Vector3(0, 0.35, 0), "rq_lay")
				elif j.k == "pail" and j.p == "up" and j in crew.mend._stairs["in"] and absf((q.brain as Mate).post.at.y - 1.5) < 0.35 and not got.has("stairs"):
					got.stairs = true
					await _snap(t, me - f * 1.3 + side * 1.5 + Vector3(0, -0.35, 0), me, "rq_stairs")
					await _snap(t, me - f * 1.5 + side * 1.6 + Vector3(0, 1.7, 0), me, "rq_stairs_top")
				elif j.k == "pail" and j.p == "pour" and float(j.get("t", 0.0)) > 0.75 and not got.has("pour"):
					got.pour = true
					await _snap(t, me + f * 1.7 + side * 1.7 + Vector3(0, 0.5, 0), me + f * 0.4 - Vector3(0, 0.1, 0), "rq_pour")
				elif j.k == "pail" and j.p == "up" and Vector2((q.brain as Mate).post.at.x, 0).length() > 0.3 and (q.brain as Mate).post.at.y > 2.0 and not got.has("deck"):
					got.deck = true
					await _snap(t, me + f * 2.0 + side * 0.8 + Vector3(0, 0.3, 0), me - Vector3(0, 0.1, 0), "rq_deck")
			if got.size() >= 5:
				break
		print("    кадры ", got.keys(), " вода ", v.water, " лазы ", Repair.openings(v), " трапов поставили ", crew.mend._rungs.keys())
		Engine.time_scale = 4.0
		for i in 400:
			await t.sec(0.2)
			if v.water < 1.2:
				break
		Engine.time_scale = 1.0
		for i in 900:
			await t.get_tree().process_frame
			var row: Array = crew.mend.chores.filter(func(j: Dictionary) -> bool: return j.k == "pail" and j.p == "fill")
			if row.size() > 0:
				var q := crew.person(row[0].m)
				var me := q.global_position + Vector3(0, 0.7, 0)
				var at: Vector3 = (q.brain as Mate).post.at
				await _snap(t, v.global_transform * Vector3(-signf(at.x + 0.01) * 0.9, at.y + 1.35, at.z + 1.7), me, "rq_fill")
				break
		Engine.time_scale = 5.0
		for i in 500:
			await t.sec(0.4)
			if v.water < 0.01:
				break
		await t.sec(20.0)
		Engine.time_scale = 1.0
		G.sky.time = floorf(G.sky.time) + 0.45
		var bag: Build.Piece = null
		for p in v.parts:
			if p.data.get("form", "") == "bag":
				bag = p
		print("    вода ", v.water, " мешок ", bag.xf.origin if bag else null)
		if bag:
			var c := v.global_transform * bag.xf.origin
			var inn := ((v.global_position - c) * Vector3(1, 0, 1)).normalized()
			var fore := v.global_basis.z * Vector3(1, 0, 1)
			inn = (v.global_basis.x * -signf(bag.xf.origin.x)).normalized()
			await _snap(t, c + inn * 1.0 + fore * 0.5 + Vector3(0, 0.18, 0), c, "rq_bag")
			await _snap(t, c + inn * 0.9 - fore * 0.7 + Vector3(0, 1.35, 0), c, "rq_bag_top")
		await R._clean(t)
	if only.contains("h"):
		var v: Vehicle = await R._ship(t, "cutter", R.Y._sea(), 6)
		var hole: Vector3 = R._side(v, 1.5, 0.75, 1.0)
		v.breach(hole, 0.42)
		await t.sec(1.0)
		crew.mend.refresh(true)
		print("    ", crew.command("mend"))
		Engine.time_scale = 2.0
		var got := {}
		for i in 2500:
			await t.get_tree().process_frame
			for j: Dictionary in crew.mend.chores:
				if j.k != "hang":
					continue
				var q := crew.person(j.m)
				var out := v.global_basis * (j.g.out as Vector3) if j.has("g") else Vector3.ZERO
				var x := out.cross(Vector3.UP)
				var me := q.global_position + Vector3(0, 0.55, 0)
				if j.p == "nail" and not j.get("got", false) and float(j.get("t", 0.0)) > 1.2 and not got.has("wait"):
					got.wait = true
					await _snap(t, me + out * 2.6 + x * 1.9 + Vector3(0, 0.9, 0), me + Vector3(0, 0.35, 0), "rq_board")
				elif j.p == "nail" and j.get("got", false) and float(j.t) > 1.5 and not got.has("near"):
					got.near = true
					await _snap(t, me + out * 0.7 + x * 2.0 + Vector3(0, 0.25, 0), me, "rq_swing")
					await _snap(t, me + out * 6.0 + x * 5.0 + Vector3(0, 1.8, 0), me + Vector3(0, 0.5, 0), "rq_swing_far")
			if not crew.mend.on:
				break
		print("    кадры ", got.keys(), " дыр ", crew.mend.leaks.size())
		var out := (hole - v.global_position) * Vector3(1, 0, 1)
		await _snap(t, hole + out.normalized() * 2.6 + Vector3(0, 0.5, 0), hole, "rq_mended")
	Engine.time_scale = 1.0


func _snap(t: Node, e: Vector3, to: Vector3, n: String) -> void:
	var was := Engine.time_scale
	Engine.time_scale = 0.01
	var P := G.player
	P.set_physics_process(false)
	P.global_position = e - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - e
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	for i in 7:
		if is_instance_valid(G.folk.crew.vessel):
			G.folk.crew.vessel._look = -1.0  # время стоит, а что видно с нового места, пересчитать надо
		await t.get_tree().process_frame
	await t.shot(n)
	Engine.time_scale = was
	print("      снято ", n)
