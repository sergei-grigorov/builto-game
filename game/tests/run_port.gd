extends RefCounted
## Портовый город: набережная, пирс, форт, маяк, дома. Снимки со всех сторон и проверка, что всё стоит.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pc"
	var F := G.folk
	F.era = {"brick": true, "iron": true, "tiles": true, "ship": true, "hull1": true, "hull2": true, "hull3": true}
	var w: Dictionary = {}
	var most := 0.0
	var all := 0
	var good := 0
	var slow := 0
	var n0 := 0
	for q in F.around(G.player.global_position, 6):
		n0 += 1
		if n0 > 14 or not F._shore(q) or q.get("wild", false):
			continue
		var us := Time.get_ticks_msec()
		var got := Port.scout(F._port_job(q))
		slow = maxi(slow, Time.get_ticks_msec() - us)
		all += 1
		if got.is_empty():
			print("    ", q.name, ": порту нет места")
			continue
		var long: float = got.len
		for o: Dictionary in got.wings:
			long += o.len
		print("    %s: набережная %.0f м, участков %d, чистой воды %.0f м" % [q.name, long, got.wings.size() + 1, Port.reach(got.f, 0.0)])
		good += 1 if long > 80.0 else 0
		var cost := long + 0.4 * Port.reach(got.f, 0.0) + (25.0 if q.style in ["wood", "stone"] else 0.0)
		if cost > most:
			most = cost
			w = q
	t.ok(good * 4 >= all, "длиннее 80 м у %d из %d, поиск до %d мс" % [good, all, slow])
	t.ok(not w.is_empty(), "место для порта: %s" % w.get("name", "-"))
	if w.is_empty():
		return
	if only == "s":
		return
	Ages.hurry(w)
	await t.put(w.p + Vector3(5, 1.0, 5))
	await t.sec(8.0)
	(w.queue as Array).clear()
	w.city = true
	w.pop = 20
	if only.contains("p"):
		F.force = "port"
		F._start_next(w)
		F.force = ""
		var made: Array = (w.queue as Array).map(func(q: Array) -> Vector3: return (q[1] as Transform3D).origin)
		var us := Time.get_ticks_msec()
		F._finish(w)
		print("    поставили ", made.size(), " деталей за ", Time.get_ticks_msec() - us, " мс")
		var f := G.arr_xf(w.port.xf)
		var side: float = w.port.side
		await t.put(f * Vector3(0, 1.5, 3.0))
		await t.sec(10.0)
		var up := 0
		var lost := []
		for i in made.size():
			var ok := false
			for id in G.build.structure.near(made[i], 0.3):
				if G.build.parts.has(id) and (G.build.parts[id] as Build.Piece).xf.origin.distance_to(made[i]) < 0.25:
					ok = true
					break
			up += 1 if ok else 0
			if not ok and lost.size() < 12:
				lost.append(f.affine_inverse() * made[i])
		t.ok(up > made.size() * 0.96, "порт: деталей %d, стоит %d" % [made.size(), up])
		if not lost.is_empty():
			print("    упало: ", lost)
		print("    причалы ", w.port.berths.size(), " рейд ", w.port.roads.size(), " пирсов ", w.port.piers.size(), " лодочных мест ", w.port.slips.size(), " складов ", w.port.stores.size())
		await _flush(t, f * Vector3(-side * float(w.port.len) * 0.32, 0, -14))
		if not (w.port.wings as Array).is_empty():
			var e := G.arr_xf(w.port.wings[-1][0])
			await _see(t, Y, (f.origin + e.origin) * 0.5 + Vector3(0, 2, 0), (f.basis.z + e.basis.z).normalized() * -70.0 + Vector3(0, 40, 0), "pt_whole")
			var o := (f.origin + e.origin) * 0.5
			await _see(t, Y, o, f.basis.z * -12.0 + Vector3(0, 78, 0), "pt_over")
			await _see(t, Y, o, (f.basis.z + e.basis.z).normalized() * -170.0 + Vector3(0, 22, 0), "pt_far")
			var was := [w.port.xf, w.port.len]
			for q: Array in w.port.wings:
				var g := G.arr_xf(q[0])
				print("    участок ", q[1], " м, разрыв %.1f м, поворот %.0f" % [(G.arr_xf(was[0]) * Vector3(side * was[1] * 0.5, 0, 0)).distance_to(g * Vector3(-side * float(q[1]) * 0.5, 0, 0)), rad_to_deg(G.arr_xf(was[0]).basis.z.angle_to(g.basis.z))])
				was = q
			var m := G.arr_xf(w.port.wings[0][0])
			await _see(t, Y, m * Vector3(-side * float(w.port.wings[0][1]) * 0.5, 0.5, 2), f.basis * Vector3(-side * 7.0, 4.0, 6.0), "pt_joint")
			if (w.port.wings as Array).size() > 1:
				var m2 := G.arr_xf(w.port.wings[1][0])
				await _see(t, Y, m2 * Vector3(0, 0, -3), m2.basis * Vector3(-side * 12.0, 5.0, -14.0), "pt_boats")
			await _see(t, Y, m * Vector3(0, 1.0, 3), m.basis * Vector3(-side * 18.0, 3.0, 1.0), "pt_wing")
		for q: Array in [["pt_sea", Vector3(0, 2, 6), Vector3(-side * 18, 13, -48)], ["pt_quay", Vector3(side * 6, 1.0, 4), Vector3(-side * 20, 3.2, -1.0)], ["pt_fort", f.affine_inverse() * G.vec(w.get("fort", w.port.root)), Vector3(-side * 14, 9, -24)], ["pt_pier", Vector3(-side * float(w.port.len) * 0.32, 0.5, -14), Vector3(side * 11, 5, -20)], ["pt_top", Vector3(side * 4, 0, 2), Vector3(-side * 6, 46, -34)]]:
			await _see(t, Y, f * (q[1] as Vector3), f.basis * (q[2] as Vector3), q[0])
	if only.contains("k"):
		# Киркой и молотком - по камню: в стене остаётся дыра, а сама она стоит.
		var Y2: RefCounted = load("res://tests/run_yard.gd").new()
		var o: Vector3 = await Y2._flat(t)
		for tool: String in ["pick_iron", "hammer_iron"]:
			o.x += 9.0
			o.y = G.world.top(o.x, o.z)
			var ids := []
			for q: Array in Port.wall("ashlar", 4.0, 2.6, 0.4, []):
				ids.append(G.build.add(q[0], Transform3D(Basis.IDENTITY, o) * (q[1] as Transform3D), q[2], {"folk": 1}))
			await t.put(o + Vector3(0.3, 0.3, 1.6))
			await t.sec(1.0)
			t.give(tool, 1)
			t.hold(tool)
			var was: int = G.build.parts.size()
			var l0: int = G.loose.get_child_count()
			await t.aim(o + Vector3(0.3, 1.5, 0.2))
			print("    ", t.names())
			var hits := 0
			while G.build.parts.size() <= was and hits < 14:
				await t.aim(o + Vector3(0.3, 1.5, 0.2))
				await t.do("Выбить камень")
				hits += 1
			await t.sec(1.0)
			var up := 0
			for id in G.build.structure.near(o + Vector3(0, 1.3, 0), 2.4):
				up += 1 if G.build.parts.has(id) and G.build.parts[id].item == "ashlar" else 0
			t.ok(up >= 4 and G.loose.get_child_count() > l0, "%s: камень вылетел с %d удара, стена стоит в %d кусках" % [tool, hits, up])
			await t.shot("pt_chip_" + tool)
	if only.contains("w"):
		# Мостки у деревни: брёвна, доски и камень, всё должно стоять.
		var tr := F._shore_xf(w)
		for m: String in ["log", "plank", "block"]:
			var edge := []
			for i in 6:
				edge.append(-1.0)
			for id in G.build.structure.near(tr.origin, 40.0):
				if G.build.parts.has(id):
					G.build.remove(id)
			(w.queue as Array).clear()
			F.wharf_of = m
			F._quay(w, tr)
			F.wharf_of = ""
			var list: Array = (w.queue as Array).duplicate()
			(w.queue as Array).clear()
			for q: Array in list:
				(q[3] as Dictionary).folk = 1
				G.build.add(q[0], q[1], q[2], q[3])
			await t.put(tr * Vector3(0, 2.0, 4.0))
			await t.sec(5.0)
			var up := 0
			var lost := []
			for q: Array in list:
				var was := up
				for id in G.build.structure.near((q[1] as Transform3D).origin, 0.3):
					if G.build.parts.has(id) and G.build.parts[id].xf.origin.distance_to((q[1] as Transform3D).origin) < 0.2:
						up += 1
						break
				if up == was:
					lost.append([q[0], tr.affine_inverse() * (q[1] as Transform3D).origin, q[2]])
			if not lost.is_empty():
				print("    упало: ", lost.slice(0, 12))
			t.ok(up == list.size(), "мостки %s: деталей %d, стоит %d" % [m, list.size(), up])
			# Суда обходят пристань по Dockside._built: там должна быть вся она, какой построена, и ничего лишнего.
			var bare := {"id": "wharf_test", "shore": w.shore, "yard": w.get("yard", []), "done": ["pier", "wharf"]}
			var known := Dockside._built(bare)
			var out := []
			var used := {}
			for q: Array in list:
				var o: Vector3 = (q[1] as Transform3D).origin
				if o.y - tr.origin.y > 1.2:
					continue  # кран и бочки выше борта лодки
				var at := G.flat(o)
				var hit := -1
				for i in known.size():
					var d := at - (known[i][0] as Vector2)
					if absf(d.dot(known[i][1])) < float(known[i][3]) + 0.35 and absf(d.dot(known[i][2])) < float(known[i][4]) + 0.35:
						hit = i
						used[i] = true
				if hit < 0:
					out.append([q[0], (tr.affine_inverse() * o).snappedf(0.1)])
			t.ok(out.is_empty(), "мостки %s: суда знают их все, мимо %d %s" % [m, out.size(), out.slice(0, 6)])
			t.ok(used.size() >= known.size() - 1, "мостки %s: и лишнего не обходят, участков %d, с досками %d" % [m, known.size(), used.size()])
			await _see(t, Y, tr * Vector3(F._port_side(w) * 10.0, 0.6, -2.0), tr.basis * Vector3(F._port_side(w) * -9.0, 3.5, -10.0), "pt_wharf_" + m)
	if only.contains("c"):
		if w.has("lots"):
			# Кварталы заняли бы все места. Раскрытые дома сперва сворачиваем: разметка под ними исчезнет.
			var Q := G.folk.quarter
			if Q.towns.has(w.id):
				for h: int in Q.towns[w.id].real.keys():
					Q._fold(Q.towns[w.id], h, true)
				Q.towns[w.id].node.queue_free()
				Q.towns.erase(w.id)
			(w.lots as Array).clear()
		w.asked_lots = 999
		for k: String in ["belfry", "stone2", "stone3"]:
			w.erase("next")
			F.force = k
			F._start_next(w)
			F.force = ""
			var n: int = (w.queue as Array).size()
			var made2: Array = (w.queue as Array).duplicate()
			F._finish(w)
			var at := G.vec(w.plots[-1])
			await t.put(at + Vector3(12, 1.0, 0))
			await t.sec(7.0)
			var up := 0
			for id in G.build.structure.near(at + Vector3(0, 6, 0), 13.0):
				if G.build.parts.has(id) and G.build.parts[id].folk > 0:
					up += 1
			t.ok(n > 20 and up > n * 0.95, "%s: деталей %d, стоит %d" % [k, n, up])
			if up <= n * 0.95:
				var lost := []
				for q: Array in made2:
					var o: Vector3 = (q[1] as Transform3D).origin
					var ok := false
					for id in G.build.structure.near(o, 0.3):
						ok = ok or G.build.parts.has(id) and G.build.parts[id].xf.origin.distance_to(o) < 0.2
					if not ok:
						lost.append([q[0], o - at, q[2]])
				print("    упало: ", lost.slice(0, 16))
			var yaw := atan2(at.x - w.p.x, at.z - w.p.z)
			await _see(t, Y, at + Vector3(0, 3.0, 0), Basis(Vector3.UP, yaw) * Vector3(5.5, 3.0, -14.0), "pt_" + k)


## Доски настила лежат на своей опоре по всему краю: с воды между ними и брусом под ними не видно неба. Меряем нарисованное:
## низ досок у конца листа и верх того, что нарисовано под ними, у того же конца.
func _flush(t: Node, at: Vector3) -> void:
	var worst := 0.0
	var many := 0
	var best: Build.Piece = null
	for id in G.build.structure.near(at, 30.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.v != null or Build.coat(p).is_empty() or Build.coat(p)[0] != "p_boards" or absf(p.xf.basis.y.y) < 0.95:
			continue
		var top := {}
		for q: Array in Build._look(p, 0, true, false):
			if str(q[0]).begins_with("~"):
				continue
			var boards := str(q[0]).begins_with("p_boards")
			var f: PackedFloat32Array = q[1]
			for i in range(0, f.size(), 12):
				var x := p.xf.affine_inverse() * Transform3D(Vector3(f[i], f[i + 4], f[i + 8]), Vector3(f[i + 1], f[i + 5], f[i + 9]), Vector3(f[i + 2], f[i + 6], f[i + 10]), Vector3(f[i + 3], f[i + 7], f[i + 11]))
				for v: Vector3 in G.mesh(q[0]).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					var o := x * v
					if absf(o.x) > p.size.x * 0.5 - 0.004 and o.y > 0.0:
						top[boards] = minf(top.get(true, INF), o.y) if boards else maxf(top.get(false, -INF), o.y)
		if top.size() < 2:
			continue
		many += 1
		worst = maxf(worst, float(top[true]) - float(top[false]))
		if best == null or p.xf.origin.distance_to(at) < best.xf.origin.distance_to(at):
			best = p
	t.ok(many > 10 and worst < 0.008, "доски причала лежат на опоре: листов %d, просвет у края до %.0f мм" % [many, worst * 1000.0])
	if best != null and DisplayServer.get_name() != "headless":
		var P := G.player
		var side := best.xf.basis.x.normalized() * (best.size.x * 0.5 + 0.7)
		P.set_physics_process(false)
		for low: float in [0.02, 0.5]:
			P.global_position = best.xf.origin + side - best.xf.basis.z.normalized() * 1.6 + Vector3(0, best.size.y * 0.5 - low - P._eye, 0)
			await t.aim(best.xf.origin + best.xf.basis.z.normalized() * 2.0 + Vector3(0, best.size.y * 0.5, 0))
			await t.shot("pt_flank_%d" % roundi(low * 100.0))
		P.set_physics_process(true)


## Встать, дождаться, пока вокруг проснутся и нарисуются постройки, а дальние соберутся в сетки, и снять.
func _see(t: Node, Y: RefCounted, at: Vector3, off: Vector3, name: String) -> void:
	await Y._look(t, at, off, name)
	G.player.set_physics_process(false)
	for i in 160:
		var wait := 0
		for k: Vector3i in G.build._regions:
			var r: Dictionary = G.build._regions[k]
			if (r.ids as Array).is_empty():
				continue
			var d := G.build._region_dist(k)
			wait += 1 if not r.live and d < 5.0 * Build.REGION or r.live and r.dirty else 0
		for id: String in G.folk.quarter.towns:
			var town: Quarter.Town = G.folk.quarter.towns[id]
			for k: Vector3i in town.rim:
				var r: Dictionary = G.build._regions.get(k, {})
				wait += 1 if not r.is_empty() and not r.live and not (r.ids as Array).is_empty() and int(town.far.get(k, {}).get("n", -1)) != r.ids.size() else 0
		if wait == 0:
			break
		await t.sec(0.25)
	await Y._look(t, at, off, name)
