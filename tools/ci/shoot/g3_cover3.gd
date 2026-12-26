extends RefCounted
## Чем занят кадр: треугольники и вершины по видам вещей с той ступенью, какую взял движок, и сколько точек экрана вещь на самом деле закрыла.
var T: Node
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
func up(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, G.world.top(p.x, p.z) + 1.65), p.z)
func who(n: Node) -> String:
	var way: Array[String] = []
	var q := n
	while q and q != T and q != T.get_tree().root:
		var s: Script = q.get_script()
		if s:
			var c := str(s.get_global_name())
			way.push_front(c if c != "" else s.resource_path.get_file().get_basename())
		q = q.get_parent()
	way.erase("Game")
	return "/".join(way.slice(0, 2)) if not way.is_empty() else "?"
var names := {}
func matname(m: Material) -> String:
	for q: String in G._mats:
		if G._mats[q] == m:
			return q
	return "?" if m == null else (m as ShaderMaterial).shader.resource_path.get_file().get_basename() if m is ShaderMaterial and (m as ShaderMaterial).shader else m.get_class()
func meshname(m: Mesh) -> String:
	if names.is_empty():
		for k: Variant in G._models:
			names[G._models[k]] = str(k)
		for k: String in Quarter._mesh:
			for i in (Quarter._mesh[k] as Array).size():
				names[Quarter._mesh[k][i]] = "дом %s #%d" % [k.left(24), i]
	return names.get(m, m.resource_name if m and m.resource_name != "" else "-")
func ri(k: int) -> int:
	return RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, k)
func num(n := 2) -> Array:
	for i in n:
		await RenderingServer.frame_post_draw
	return [ri(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), ri(RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)]
func cull(on: bool) -> void:
	T.get_tree().root.use_occlusion_culling = on
func pic() -> PackedByteArray:
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	last = im
	return im.get_data()
var last: Image
var has_cover := true
func table(what: String, most: int) -> void:
	var by := {}
	for n: Node in T.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or not g.layers & 1:
			continue
		var m: Mesh = g.mesh if g is MeshInstance3D else g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null
		if m == null or m.get_surface_count() == 0:
			continue
		var name := meshname(m)
		for r: Dictionary in G.build._regions.values():
			if r.get("room") == g:
				name = "утварь"
			for q: Array in (r.get("hewn", {}) as Dictionary).values():
				if q[0] == g:
					name = "рубленое"
		by.get_or_add("%s | %s | %s" % [who(g), matname(g.material_override if g.material_override else m.surface_get_material(0)), name], []).append(g)
	var rows := []
	var was: float = T.get_tree().root.scaling_3d_scale
	var keys := by.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return weigh(by[a]) > weigh(by[b]))
	for k: String in keys.slice(0, most):
		var a: Array = await num()
		for g: GeometryInstance3D in by[k]:
			RenderingServer.instance_set_visible(g.get_instance(), false)
		var b: Array = await num()
		for g: GeometryInstance3D in by[k]:
			RenderingServer.instance_set_visible(g.get_instance(), true)
		rows.append([k, by[k].size(), a[0] - b[0], a[1] - b[1]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
	print("-- %s: что | узлов | вызовов | тыс. треугольников" % what)
	for r: Array in rows:
		if r[3] > 800 or r[2] > 6:
			print("   | %s | %d | %d | %.1f" % [r[0], r[1], r[2], r[3] / 1000.0])
func weigh(list: Array) -> float:
	var s := 0.0
	for g: GeometryInstance3D in list:
		var m: Mesh = g.mesh if g is MeshInstance3D else g.multimesh.mesh
		s += (m.surface_get_array_len(0) if m is ArrayMesh else 24) * (1 if g is MeshInstance3D else g.multimesh.instance_count) * (1.0 if g is MeshInstance3D else 0.7)
	return s
var rounds := 25
func still(what: String) -> void:
	names.clear()
	await T.shot("g3_" + what)
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	G.hud.visible = false
	var cam := T.get_viewport().get_camera_3d()
	var home := cam.global_transform
	var worst := 0.0
	var sum := [0, 0, 0, 0]
	RenderingServer.viewport_set_measure_render_time(T.get_viewport().get_viewport_rid(), true)
	var ms := [0.0, 0.0]
	for i in rounds:
		# Глаза ходят и крутятся, кадр берём сразу, как на бегу.
		cam.global_transform = home if i == 0 else Transform3D(Basis(Vector3.UP, i * TAU / 24.0) * home.basis, home.origin + Vector3(sin(i * 2.1), 0.12 * sin(i), cos(i * 1.7)) * (0.35 if what.begins_with("inside") else 1.6))
		cull(true)
		var on: Array = await num(2)
		var a := pic()
		var ia := last
		ms[0] += RenderingServer.viewport_get_measured_render_time_cpu(T.get_viewport().get_viewport_rid())
		cull(false)
		var off: Array = await num(2)
		var b := pic()
		ms[1] += RenderingServer.viewport_get_measured_render_time_cpu(T.get_viewport().get_viewport_rid())
		var n := 0
		var top := 0
		for q in a.size():
			var d := absi(a[q] - b[q])
			n += int(d > 8)
			top = maxi(top, d)
		var bad := 100.0 * n / a.size()
		if i == 0 or bad > 0.002:
			print("   %s поворот %d: с заслонами %d вызовов %.0f тыс., без них %d и %.0f тыс.; иных точек %.4f%%, наибольшая разница %d" % [what, i, on[0], on[1] / 1000.0, off[0], off[1] / 1000.0, bad, top])
		if bad > worst and bad > 0.002:
			worst = bad
			ia.save_jpg("/tmp/shots/g3_%s_bad_on.jpg" % what, 0.9)
			last.save_jpg("/tmp/shots/g3_%s_bad_off.jpg" % what, 0.9)
		for z in 2:
			sum[z] += on[z]
			sum[z + 2] += off[z]
	print("== %s, среднее на круг: с заслонами %d вызовов %.0f тыс., без них %d и %.0f тыс.; хуже всего %.4f%%; процессор вида %.2f против %.2f мс" % [what, sum[0] / rounds, sum[1] / (rounds * 1000.0), sum[2] / rounds, sum[3] / (rounds * 1000.0), worst, ms[0] / rounds, ms[1] / rounds])
	cam.global_transform = home
	cull(true)
	if what in ["street", "inside", "square", "hill"]:
		await table(what, 55)
	Engine.time_scale = 1.0
	T.get_tree().paused = false
	G.hud.visible = true
func G_near(b: AABB, p: Vector3) -> Vector3:
	return p.clamp(b.position, b.end)
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 1
	Options.smooth(1)
	G.sky.apply_quality()
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var root := t.get_tree().root
	root.scaling_3d_scale = 0.75
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	if "T" in R:
		R.T = t
	var got: Variant = await R.make(3)
	if not got is Dictionary or (got as Dictionary).is_empty():
		print("НЕТ ГОРОДА")
		return
	var w: Dictionary = got.v
	var c: Vector3 = got.c
	c.y = G.world.top(c.x, c.z)
	print("ГОРОД ", w.name, " домов ", (w.lots as Array).size(), " окно ", t.get_viewport().get_texture().get_size())
	look(up(c + Vector3(9, 0, 9)), up(c))
	await t.sec(28.0)
	# Как на телефоне: ступень сетки выбирается по 1800 точкам ширины.
	root.mesh_lod_threshold = t.get_viewport().get_texture().get_size().x * 0.75 / 1800.0
	G.sky.time = 3.42
	look(up(c + Vector3(9, 0, 9)), up(c) - Vector3(0, 0.6, 0))
	await t.sec(12.0)
	await still("square")
	G.sky.time = 3.42
	look(up(c + Vector3(24, 0, 3)), up(c + Vector3(60, 0, 10)))
	await t.sec(12.0)
	await still("street")
	var best: Array = []
	for l: Array in w.lots:
		if int(l[6]) == 1 and (best.is_empty() or G.flat(c).distance_to(Vector2(l[0], l[2])) < G.flat(c).distance_to(Vector2(best[0], best[2]))):
			best = l
	var h := Quarter.xf(best)
	G.sky.time = 3.42
	look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(-1.0, 1.0, 1.5))
	await t.sec(12.0)
	await still("inside")
	look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(1.0, 1.5, -5.5))
	await t.sec(4.0)
	await still("inside2")
	look(up(c + Vector3(70, 0, 70)) + Vector3(0, 30, 0), c)
	await t.sec(14.0)
	await still("above")
	# Двери: распахиваем все рядом и сразу смотрим наружу.
	look(h * Vector3(0.6, 1.9, -1.2), h * Vector3(1.0, 1.5, -5.5))
	await t.sec(8.0)
	var n := 0
	for id in G.build.structure.near(h.origin, 9.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.item == "door" and p.node is Fitted:
			(p.node as Fitted).toggle()
			n += 1
	print("ДВЕРЕЙ открыто ", n)
	await t.sec(0.25)
	await still("doors")
	# Пещера под городом: оттуда закрыто всё наверху, а сама она видна вся.
	var at := Vector3.INF
	for i in 6000:
		var q := c + Vector3(G.rng.randf_range(-30, 30), -G.rng.randf_range(4, 40), G.rng.randf_range(-30, 30))
		if G.world.density(q) < -0.9 and G.world.density(q + Vector3.UP) < 0.0 and q.y < G.world.top(q.x, q.z) - 3.0 and G.world.water_level(q.x, q.z) < q.y - 1.0:
			at = q
			break
	print("ПЕЩЕРА ", at)
	if at != Vector3.INF:
		look(at, at + Vector3(1, 0, 0.3))
		await t.sec(12.0)
		await still("cave")
	# Холмы за городом.
	for i in 60:
		var q := c + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (180.0 + i * 6.0)
		if G.world.height(q.x, q.z) > 9.0:
			look(up(q), up(c))
			await t.sec(20.0)
			await still("hill")
			break
	print("ГОТОВО")
