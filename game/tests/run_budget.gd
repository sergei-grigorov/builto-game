extends RefCounted
## Треугольники и вызовы в кадре по местам и по частям мира. Арг: v деревня, f лес, c город, порт и судно.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.opt.quality = 1
	G.opt.grass = 1
	Options.apply()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "vfsc"
	var F := G.folk
	var w: Dictionary = F.around(G.player.global_position, 1)[0]
	if only.contains("v"):
		Ages.hurry(w)
		await t.put(w.p + Vector3(6, 1.0, 6))
		await t.sec(12.0)
		var f: Vector3 = w.fire
		await _see(t, Y, f + Vector3(0, 0.5, 0), Vector3(7, 1.7, 9), "деревня")
		await _see(t, Y, f + Vector3(-2, 0.4, -2), Vector3(5, 5.5, 11), "деревня сверху")
	if only.contains("f"):
		for i in 60:
			var p: Vector3 = w.p + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (90.0 + i * 4.0)
			if G.world.biome(p.x, p.z) in [3, 4] and G.world.height(p.x, p.z) > 1.5:
				p.y = G.world.top(p.x, p.z)
				await t.put(p + Vector3(0, 1, 0))
				await t.sec(10.0)
				await _see(t, Y, p + Vector3(0, 1.0, 0), Vector3(6, 1.7, 6), "лес")
				await _see(t, Y, p + Vector3(0, 1.0, 0), Vector3(-6, 1.7, 6), "лес 2")
				break
	if only.contains("c"):
		await _city(t, Y, only)


func _city(t: Node, Y: RefCounted, only: String) -> void:
	var F := G.folk
	var Q := F.quarter
	F.era = {"brick": true, "iron": true, "tiles": true, "ship": true, "hull1": true, "hull2": true, "hull3": true}
	var w: Dictionary = {}
	for q in F.around(G.player.global_position, 6):
		if w.is_empty() and q.style in ["wood", "stone"] and F._shore(q) and Harbor.water(q, 16.0) > 1.4 and not Port.site(F._shore_xf(q), F._port_side(q)).is_empty():
			w = q
	Ages.hurry(w)
	await t.put(w.p + Vector3(5, 1.0, 5))
	await t.sec(6.0)
	(w.queue as Array).clear()
	w.town = true
	w.pop = 24
	w.city = true
	F.force = "port"
	F._start_next(w)
	F.force = ""
	F._finish(w)
	w.asked_lots = 0
	w.erase("masonry")
	F._leave(w)
	if Q.towns.has(w.id):
		for i: int in Q.towns[w.id].real.keys():
			Q._fold(Q.towns[w.id], i, true)
		Q.towns[w.id].node.queue_free()
		Q.towns.erase(w.id)
	w.erase("lots")
	w.erase("streets")
	w.erase("acres")
	for i in 160:
		await t.sec(0.5)
		if w.has("lots") and not (w.lots as Array).is_empty():
			break
	for i in 160:
		await t.sec(0.5)
		if Quarter._cooked(Q.towns[w.id]) and not Q.towns[w.id].dirty:
			break
	var c: Vector3 = w.fire
	var f := G.arr_xf(w.port.xf)
	await t.put(c + Vector3(5, 1.0, 5))
	await t.sec(25.0)
	if not only.contains("p"):
		await _see(t, Y, c + Vector3(0, 1.0, 0), Vector3(9, 1.7, 9), "город, площадь")
		await _see(t, Y, c + Vector3(0, 1.0, 0), Vector3(-9, 1.7, 7), "город, площадь 2")
	await t.put(f * Vector3(0, 1.5, 6))
	await t.sec(25.0)
	await _see(t, Y, f * Vector3(0, 1.0, 0), f.basis * Vector3(-14, 2.0, 7), "порт вдоль набережной")
	await _see(t, Y, f * Vector3(0, 1.0, 30), f.basis * Vector3(3, 2.4, -34), "порт, город с пирса")
	await _see(t, Y, f * Vector3(0, 1.0, -40), f.basis * Vector3(6, 2.4, 44), "порт, море")
	var big: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and not (n as Vehicle).lost and (big == null or (n as Vehicle)._len > big._len):
			big = n
	if big:
		await _see(t, Y, big.global_position + Vector3(0, 2.0, 0), Vector3(big._len * 0.5, 3.0, big._len * 0.7), "судно рядом")
		await _see(t, Y, big.global_transform * Vector3(0, 3.0, -big._len * 0.2), big.global_transform.basis * Vector3(0, 1.8, big._len * 0.4), "на палубе")


func _info() -> Array:
	var V := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var out := [0, 0, 0, 0]
	# Карт теней две: живое снимается каждый кадр, неподвижное - редко, но в счёт идут обе.
	for v: RID in [G.player.get_viewport().get_viewport_rid(), G.sky._shade.get_viewport_rid(), G.sky._shade._still.get_viewport_rid()]:
		var i := 0 if v == G.player.get_viewport().get_viewport_rid() else 2
		out[i] += RenderingServer.viewport_get_render_info(v, V, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		out[i + 1] += RenderingServer.viewport_get_render_info(v, V, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return out


func _see(t: Node, Y: RefCounted, at: Vector3, off: Vector3, name: String) -> void:
	await Y._look(t, at, off, "bu_" + name.replace(" ", "_").replace(",", ""))
	var P := G.player
	P.set_physics_process(false)
	t.get_tree().paused = true
	for i in 3:
		await t.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var all := _info()
	var out := []
	var cut := func(what: String, nodes: Array) -> void:
		var was := []
		for n: Variant in nodes:
			if is_instance_valid(n) and n is Node3D and (n as Node3D).visible:
				was.append(n)
				(n as Node3D).visible = false
		if was.is_empty():
			return
		for i in 2:
			await t.get_tree().process_frame
		await RenderingServer.frame_post_draw
		var q := _info()
		out.append([int(all[0]) - int(q[0]), int(all[1]) - int(q[1]), what])
		for n: Node3D in was:
			n.visible = true
	await cut.call("постройки: " , G.build.get_children().filter(func(n: Node) -> bool: return n is MultiMeshInstance3D))
	await cut.call("окна, двери", G.build.get_children().filter(func(n: Node) -> bool: return n is Fitted))
	await cut.call("прочее в постройках", G.build.get_children().filter(func(n: Node) -> bool: return not n is MultiMeshInstance3D and not n is Fitted))
	await cut.call("кварталы", G.folk.quarter.towns.values().map(func(q: Quarter.Town) -> Node: return q.node))
	await cut.call("люди", G.folk.people.duplicate())
	await cut.call("толпа", [G.folk.throng.node])
	await cut.call("суда", G.game.vehicles.get_children())
	await cut.call("люди и всё у folk", G.folk.get_children())
	var kin := {}
	for n: Node in G.folk.get_children():
		if not n in G.folk.people and n != G.folk.throng.node and n is Node3D:
			var key := (n.get_script() as Script).resource_path.get_file() if n.get_script() else str(n.name).rstrip("0123456789")
			if not kin.has(key):
				kin[key] = []
			kin[key].append(n)
	for key: String in kin:
		await cut.call("  у folk: %s (%d)" % [key, (kin[key] as Array).size()], kin[key])
	var fl := G.flora
	var near: Array = fl.views()
	for k: Vector2i in fl._near:
		near.append_array(fl._near[k].nodes)
	await cut.call("деревья рядом", near)
	await cut.call("трава", fl._grass.values())
	await cut.call("прочая зелень (вдали, камни, валики)", fl.get_children().filter(func(n: Node) -> bool: return not n in near and not n in fl._grass.values()))
	await cut.call("земля", [G.terrain])
	await cut.call("вода", [G.water])
	await cut.call("звери", [G.fauna])
	await cut.call("вещи", [G.loose])
	await cut.call("огни", [G.fires])
	out.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	print("МЕСТО %s: треуг %d, вызовов %d; тени %d, %d" % ([name] + all))
	_heavy(t)
	for q: Array in out:
		if absi(q[0]) > 1500 or absi(q[1]) > 5:
			print("      %7d %4d  %s" % q)
	t.get_tree().paused = false
	P.set_physics_process(true)


## Какие сетки тяжелее всего среди видимых построек, кварталов, судов: без учёта ступеней и угла зрения, порядок величины.
func _heavy(t: Node) -> void:
	var cam := t.get_viewport().get_camera_3d()
	var by := {}
	var roots: Array = [G.build, G.game.vehicles, G.fires]
	roots.append_array(G.folk.quarter.towns.values().map(func(q: Quarter.Town) -> Node: return q.node))
	for root: Node in roots:
		for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if not g.is_visible_in_tree() or g.layers & 1 == 0:
				continue
			var box: AABB = g.global_transform * g.get_aabb()
			if not cam.is_position_in_frustum(box.get_center()) and box.size.length() < 12.0:
				continue
			var m: Mesh = (g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D else (g as MeshInstance3D).mesh if g is MeshInstance3D else null
			if m == null:
				continue
			var k := (g as MultiMeshInstance3D).multimesh.instance_count if g is MultiMeshInstance3D else 1
			var tris := 0
			for i in m.get_surface_count():
				var c := (m as ArrayMesh).surface_get_array_index_len(i) if m is ArrayMesh else 0
				tris += (c if c > 0 else (m as ArrayMesh).surface_get_array_len(i) if m is ArrayMesh else 0) / 3
			var name := "%s/%d" % [root.name, tris]
			if not by.has(name):
				by[name] = [0, 0, 0]
			by[name][0] += tris * k
			by[name][1] += k
			by[name][2] += 1
	var ks := by.keys()
	ks.sort_custom(func(a: String, b: String) -> bool: return by[a][0] > by[b][0])
	var out := ""
	for k: String in ks.slice(0, 10):
		out += "%s x%d (%d выз.) = %d; " % [k, by[k][1], by[k][2], by[k][0]]
	print("      тяжёлые: ", out)
