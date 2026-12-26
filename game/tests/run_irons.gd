extends RefCounted
## Команда ведёт судно сама: носом прямо на ветер уваливает и уходит галсом (i), мель впереди обходит (m).
## Стоит носом к самому берегу - отталкивается шестами и уходит (b).
## От причала в городском порту, между пирсом и чужими лодками, выходит само (g).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "im"
	var kinds: Array = a[4].split(",") if a.size() > 4 else ["sloop", "brig"]
	var P := G.player
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 9, 22)
	await t.sec(3.0)
	if only.contains("g"):
		await _quay(t, Y, kinds[0])
	for k: String in kinds:
		if only.contains("i"):
			var w := Vehicle.wind_dir()
			var got: Array = await _ship(t, k, sea, atan2(w.x, w.z))
			var v: Vehicle = got[0]
			var c: Squad = got[1]
			var at := v.global_position
			print("    ", c.command("go"), " ветер ", w.snappedf(0.1), " сила ", snappedf(G.sky.wind, 0.01))
			var gone := -1
			for i in 36:
				await t.sec(5.0)
				if i % 3 == 0:
					for q: Variant in G.folk.people:
						if is_instance_valid(q) and (q as Person).brain is Mate and ((q as Person).brain as Mate).s == c and ((q as Person).brain as Mate).m.role == "helm":
							var b := (q as Person).brain as Mate
							print("        рулевой ", q.state, " ", b.task, ", крутит ", snappedf(v.angular_velocity.y, 0.001), ", руль ", snappedf(v._steer, 0.1), ", хочет ", int(rad_to_deg(angle_difference(v.global_rotation.y, b._tack(0.0)))), "°, в обход ", -999 if b._alt == INF else int(rad_to_deg(angle_difference(v.global_rotation.y, b._alt))), "°, мель у носа ", c.lee, ", заморожено ", v.freeze, ", причален ", v.moored, ", сел ", v.stuck, ", идём ", c.go)
					print("      %d с: от ветра %d°, ход %.2f, прошло %.0f м, реи %s" % [(i + 1) * 5, int(rad_to_deg(angle_difference(atan2(w.x, w.z), v.global_rotation.y))), G.flat(v.linear_velocity).length(), G.flat(v.global_position - at).length(), v.rig.spars.map(func(p: Build.Piece) -> String: return "%.1f" % float(p.data.get("up", -1.0)))])
				if gone < 0 and G.flat(v.global_position - at).length() > 40.0:
					gone = (i + 1) * 5
					break
			t.ok(gone > 0, "%s: носом на ветер, увалило и ушло на 40 м за %d с" % [k, gone])
			await _away(t, v, c)
		if only.contains("m"):
			# Носом к берегу, ветер в спину: дойти до мели команда не должна.
			var best := Vector3.ZERO
			for i in 24:
				var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0)
				if best == Vector3.ZERO and Seaway.depth(sea + d * 160.0) < 1.0 and Seaway.depth(sea + d * 40.0) > 5.0:
					best = d
			if best == Vector3.ZERO:
				print("    берега рядом нет")
				continue
			var got: Array = await _ship(t, k, sea, atan2(-best.x, -best.z))
			var v: Vehicle = got[0]
			var c: Squad = got[1]
			print("    ", c.command("go"))
			var least := INF
			for i in 200:
				await t.sec(1.0)
				least = minf(least, Seaway.depth(v.global_position) - v.draft())
				if v.stuck:
					break
			t.ok(not v.stuck, "%s: шло к берегу и не село: под килем не меньше %.1f м, идёт %s" % [k, least, c.go])
			await _away(t, v, c)
		if only.contains("b"):
			# Место, где глубина под килем есть, а в полукорпусе от носа уже берег.
			var spot := Vector3.INF
			var nose := Vector3.ZERO
			var half: float = float(Kinds.LIST[k].get("l", 36.0)) * 0.5
			for i in 48:
				var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 48.0)
				for r in range(10, 200, 2):
					if Seaway.depth(sea + d * r) < 2.0:
						var q: Vector3 = sea + d * (r - half - 3.0)
						if spot == Vector3.INF and Seaway.depth(q) > (3.0 if half < 9.0 else 4.2 if half < 15.0 else 6.0):
							spot = Vector3(q.x, sea.y, q.z)
							nose = d
						break
			if spot == Vector3.INF:
				print("    подходящего берега нет")
				continue
			var got: Array = await _ship(t, k, spot, atan2(-nose.x, -nose.z))
			var v: Vehicle = got[0]
			var c: Squad = got[1]
			var at := v.global_position
			print("    ", c.command("go"), " под килем ", Seaway.depth(at) - v.draft())
			var gone := -1
			var free := func() -> bool: return G.flat(v.linear_velocity).length() > 0.8 and range(12).all(func(i: int) -> bool: return Seaway.depth(v.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0) * (v._len * 0.5 + 3.0)) > v.draft() + 0.5)
			var hands_ := 0
			for i in 40 if v._len < 24.0 else 90:
				await t.sec(5.0)
				if v.deck_line:
					hands_ = maxi(hands_, v.deck_line.count())
				if i % 4 == 0:
					for q: Variant in G.folk.people:
						if is_instance_valid(q) and (q as Person).brain is Mate and ((q as Person).brain as Mate).s == c and ((q as Person).brain as Mate).m.role == "helm":
							var b := (q as Person).brain as Mate
							print("        стоит %.0f с, толкают %s, простор %s, обход %s, велено идти %s, осадка %.2f, верп %s" % [b._still, b._shove.snappedf(0.1), b._roomy(), b._alt != INF, c.go, v.draft(), "%s %.0f м" % [v.kedge.step, G.flat(v.kedge.spot - v.global_position).length()] if is_instance_valid(v.kedge) else "-"])
					print("      %d с: прошло %.0f м, ход %.2f, мель у носа %s, глубина %.1f" % [(i + 1) * 5, G.flat(v.global_position - at).length(), G.flat(v.linear_velocity).length(), c.lee, Seaway.depth(v.global_position)])
				if G.flat(v.global_position - at).length() > 40.0 or free.call():
					gone = (i + 1) * 5
					break
			t.ok(gone > 0 and not v.stuck, "%s: стояло носом к берегу, вышло на глубокое и идёт под парусами через %d с" % [k, gone])
			t.ok(hands_ > 0, "%s: у шестов или каната видно людей: %d" % [k, hands_])
			await _away(t, v, c)


func _quay(t: Node, Y: RefCounted, k: String) -> void:
	var R: RefCounted = load("res://tests/run_freight.gd").new()
	R.T = t
	R.Y = Y
	R.F = G.folk.freight
	var port: Dictionary = await R._city()
	if port.is_empty() or not port.has("port"):
		print("    порта рядом нет")
		return
	G.player.set_physics_process(true)
	var v: Vehicle = await R._berth(port, k)
	if v == null:
		return
	G.player.global_position = v.global_transform * Mate.on_deck(v, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0)
	await t.sec(1.0)
	var c: Squad = G.folk.fleet.crews()[0] if not G.folk.fleet.crews().is_empty() else G.folk.fleet.lead()
	load("res://tests/run_orders.gd").new()._hire(c, G.folk.around(G.player.global_position, 6)[0], clampi(ceili(v.hands()), 8, 20))
	c.vessel = v
	await t.sec(4.0)
	var at := v.global_position
	print("    ", c.command("go"), " место ", at.snappedf(0.1), " нос ", (-v.global_basis.z).snappedf(0.1), " длина ", v._len, " ширина ", v._wide)
	OS.set_environment("BUILTO_HELM", "1")
	var gone := -1
	for i in 60:
		await t.sec(5.0)
		if i % 3 == 0:
			var b: Mate = null
			for q: Variant in G.folk.people:
				if is_instance_valid(q) and (q as Person).brain is Mate and ((q as Person).brain as Mate).s == c and ((q as Person).brain as Mate).m.role == "helm":
					b = (q as Person).brain
			print("      %d с: прошло %.0f м, ход %.2f, место %s, нос %s, толкают %s, точек %d, дальше %s, y %.1f, глубина %.1f" % [(i + 1) * 5, G.flat(v.global_position - at).length(), G.flat(v.linear_velocity).length(), v.global_position.snappedf(0.1), (-v.global_basis.z).snappedf(0.1), b._shove.snappedf(0.1) if b else "-", b._lane.size() if b else -1, (b._lane[0] as Vector3).snappedf(0.1) if b and not b._lane.is_empty() else "-", v.global_position.y, Seaway.depth(v.global_position)])
			for o: Node in v.get_colliding_bodies():
				if o is Vehicle:
					var q: Vehicle = o
					print("          упёрлось в судно ", snappedf(q._len, 0.1), " м, ", int(q.mass), " кг, якорь ", q.moored, ", где ", (q.global_position - v.global_position).snappedf(0.1), " нос ", (-q.global_basis.z).snappedf(0.1), " y ", snappedf(q.global_position.y, 0.1), " чьё ", q.folk, " вморожено ", q.freeze)
				elif o is StaticBody3D:
					print("          упёрлось в ", o.name, " ", o.get_parent().name)
		if G.flat(v.global_position - at).length() > 60.0:
			gone = (i + 1) * 5
			break
	t.ok(gone > 0, "%s: вышло из порта за %d с" % [k, gone])


func _ship(t: Node, k: String, sea: Vector3, yaw: float) -> Array:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 9, 22)
	var v := Whole.spawn(Kinds.order(k), Transform3D(Basis(Vector3.UP, yaw), sea + Vector3(0, -0.2, 0)))
	v.moored = true
	await t.sec(6.0)
	P.set_physics_process(true)
	P.global_position = v.global_transform * Mate.on_deck(v, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0)
	await t.sec(1.0)
	var c: Squad = G.folk.fleet.crews()[0] if not G.folk.fleet.crews().is_empty() else G.folk.fleet.lead()
	load("res://tests/run_orders.gd").new()._hire(c, G.folk.around(P.global_position, 6)[0], clampi(ceili(v.hands()), 8, 20))
	c.vessel = v
	await t.sec(4.0)
	return [v, c]


func _away(t: Node, v: Vehicle, c: Squad) -> void:
	c.command("stop")
	c.mates.clear()
	await t.sec(0.5)
	v.lost = true
	v.queue_free()
	await t.sec(1.0)
