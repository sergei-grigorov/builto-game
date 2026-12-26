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
var info := {}
## Ступени сетки: [[граница, точек в списке], ...], вершин.
func steps(m: Mesh, s: int) -> Array:
	var key := "%d:%d" % [m.get_instance_id(), s]
	if not info.has(key):
		var d := RenderingServer.mesh_get_surface(m.get_rid(), s)
		var l := []
		for q: Dictionary in d.get("lods", []):
			l.append([float(q.edge_length), (q.index_data as PackedByteArray).size() / (2 if int(d.vertex_count) <= 65536 else 4)])
		info[key] = [int(d.get("index_count", 0)) if int(d.get("index_count", 0)) > 0 else int(d.vertex_count), int(d.vertex_count), l, int(d.get("index_count", 0)) > 0]
	return info[key]
const ID := "shader_type spatial;\nrender_mode unshaded, fog_disabled;\nuniform vec4 c : source_color;\nuniform float own = 0.0;\nvarying flat vec3 v;\nvoid vertex() { int i = INSTANCE_ID; v = pow(vec3(float(i & 15), float((i >> 4) & 15), float((i >> 8) & 15)) / 15.0, vec3(2.2)); }\nvoid fragment() { ALBEDO = own > 0.5 ? v : c.rgb; }"
func still(what: String) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	for i in 3:
		await RenderingServer.frame_post_draw
	await T.shot("g3_" + what)
	names.clear()
	var vp := T.get_viewport()
	var rid := vp.get_viewport_rid()
	var ri := func(k: int) -> int: return RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, k)
	print("== %s: картинка %d вызовов, %d тыс. треугольников" % [what, ri.call(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), ri.call(RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000])
	var cam := vp.get_camera_3d()
	var fr := cam.get_frustum()
	var fwd := -cam.global_basis.z
	var plane := Plane(fwd, cam.global_position)
	var mul := tan(deg_to_rad(cam.fov) * 0.5) * 2.0 * vp.get_visible_rect().size.aspect() * 0.5  # как в движке: 1/проекция по ширине
	mul = tan(deg_to_rad(cam.fov) * 0.5) * vp.get_visible_rect().size.aspect()
	var thr := vp.mesh_lod_threshold / (vp.get_texture().get_size().x * vp.scaling_3d_scale)
	var list := []
	for n: Node in T.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or not g.layers & cam.cull_mask:
			continue
		var m: Mesh = null
		var many := 1
		if g is MeshInstance3D:
			m = g.mesh
		elif g is MultiMeshInstance3D and g.multimesh:
			m = g.multimesh.mesh
			many = g.multimesh.visible_instance_count if g.multimesh.visible_instance_count >= 0 else g.multimesh.instance_count
		if m == null or many == 0:
			continue
		var box: AABB = g.global_transform * g.get_aabb()
		if g.custom_aabb.size != Vector3.ZERO:
			box = g.global_transform * g.custom_aabb
		var out := false
		for p: Plane in fr:
			if p.is_point_over(box.get_support(-p.normal)):
				out = true
				break
		var away := cam.global_position.distance_to(box.get_center())
		if g.visibility_range_end > 0.0 and away > g.visibility_range_end or g.visibility_range_begin > 0.0 and away < g.visibility_range_begin:
			out = true
		if out:
			continue
		var a := plane.distance_to(box.get_support(fwd))
		var b := plane.distance_to(box.get_support(-fwd))
		var dist := 0.0 if a * b < 0.0 else minf(absf(a), absf(b))
		var tri := 0
		var full := 0
		var ver := 0.0
		var lod := 0
		var k := g.global_basis.get_scale()
		var big := maxf(k.x, maxf(k.y, k.z)) * g.lod_bias
		if g is MultiMeshInstance3D and many > 0:
			pass
		for s in m.get_surface_count():
			var q := steps(m, s)
			var cnt: int = q[0]
			var pick := 0
			for i in range((q[2] as Array).size() - 1, -1, -1):
				if float(q[2][i][0]) * big / maxf(dist * mul, 0.0001) < thr:
					cnt = q[2][i][1]
					pick = i + 1
					break
			tri += cnt / 3
			full += int(q[0]) / 3
			ver += minf(float(q[1]), cnt) if pick > 0 else float(q[1])
			lod = maxi(lod, pick)
		list.append({"g": g, "m": m, "many": many, "tri": tri * many, "full": full * many, "ver": ver * many, "lod": lod, "of": (steps(m, 0)[2] as Array).size(), "d": dist, "far": cam.global_position.distance_to(G_near(box, cam.global_position)), "mat": matname(g.material_override if g.material_override else m.surface_get_material(0)), "who": who(g), "name": meshname(m), "px": 0, "seen": {}})
	# Кто на самом деле виден: каждый узел своим цветом, затем каждая копия своим.
	var sh := Shader.new()
	sh.code = ID
	var was := []
	for i in list.size():
		var e: Dictionary = list[i]
		var g: GeometryInstance3D = e.g
		was.append([g.material_override, g.material_overlay])
		var m := ShaderMaterial.new()
		m.shader = sh
		var j := i + 1
		m.set_shader_parameter("c", Color((j & 15) / 15.0, ((j >> 4) & 15) / 15.0, ((j >> 8) & 15) / 15.0))
		g.material_override = m
		e.idm = m
	var o_aa := vp.screen_space_aa
	var o_ms := vp.msaa_3d
	var o_sc := vp.scaling_3d_scale
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.scaling_3d_scale = 1.0
	G.hud.visible = false
	for i in 4:
		await RenderingServer.frame_post_draw
	var one := vp.get_texture().get_image()
	one.convert(Image.FORMAT_RGB8)
	one.save_png("/tmp/shots/g3_%s_id.png" % what)
	for e: Dictionary in list:
		(e.idm as ShaderMaterial).set_shader_parameter("own", 1.0)
	for i in 4:
		await RenderingServer.frame_post_draw
	var two := vp.get_texture().get_image()
	two.convert(Image.FORMAT_RGB8)
	for i in list.size():
		(list[i].g as GeometryInstance3D).material_override = was[i][0]
	vp.screen_space_aa = o_aa
	vp.msaa_3d = o_ms
	vp.scaling_3d_scale = o_sc
	G.hud.visible = true
	var x := one.get_data()
	var y := two.get_data()
	var bad := 0
	for i in range(0, x.size(), 3):
		var j := roundi(x[i] / 17.0) + roundi(x[i + 1] / 17.0) * 16 + roundi(x[i + 2] / 17.0) * 256 - 1
		if absi(x[i] - roundi(x[i] / 17.0) * 17) > 4:
			bad += 1
		if j >= 0 and j < list.size():
			list[j].px += 1
			var c := roundi(y[i] / 17.0) + roundi(y[i + 1] / 17.0) * 16 + roundi(y[i + 2] / 17.0) * 256
			list[j].seen[c] = int(list[j].seen.get(c, 0)) + 1
	var all := [0, 0, 0.0, 0, 0]
	var sums := {}
	for e: Dictionary in list:
		var part := float((e.seen as Dictionary).size()) / float(e.many)
		var hid: float = e.tri * (1.0 - minf(part, 1.0))
		all[0] += e.tri
		all[1] += e.full
		all[2] += e.ver
		all[3] += int(e.tri) if e.px == 0 else 0
		all[4] += int(hid)
		for k: String in ["краска " + e.mat, "кто " + e.who, "вещь %s | %s | %s" % [e.who, e.mat, e.name]]:
			var s: Array = sums.get_or_add(k, [0, 0, 0, 0.0, 0, 0, 0, 1e9, 0.0, 0])
			s[0] += 1
			s[1] += e.many
			s[2] += e.tri
			s[3] += e.ver
			s[4] += e.px
			s[5] += int(e.tri) if e.px == 0 else 0
			s[6] += int(hid)
			s[7] = minf(s[7], e.far)
			s[8] = maxf(s[8], e.far)
			s[9] += e.full
	print("   по счёту: узлов %d, треугольников %d тыс. (без ступеней %d), вершин %d тыс.; в узлах, которых не видно вовсе, %d тыс., в копиях, которых не видно, %d тыс.; брака цвета %d" % [list.size(), all[0] / 1000, all[1] / 1000, int(all[2]) / 1000, all[3] / 1000, all[4] / 1000, bad])
	print("   | что | узлов | копий | тыс. треугольников | тыс. вершин | % экрана | невидимые узлы, тыс. | невидимые копии, тыс. | ближе | дальше | без ступеней")
	for head: String in ["краска ", "кто ", "вещь "]:
		var keys := sums.keys().filter(func(k: String) -> bool: return k.begins_with(head))
		keys.sort_custom(func(a: String, b: String) -> bool: return sums[a][3] > sums[b][3])
		for k: String in keys.slice(0, 60 if head == "вещь " else 25):
			var s: Array = sums[k]
			print("   | %s | %d | %d | %.1f | %.1f | %.2f | %.1f | %.1f | %.0f | %.0f | %.1f" % [k, s[0], s[1], s[2] / 1000.0, s[3] / 1000.0, 100.0 * s[4] / (x.size() / 3), s[5] / 1000.0, s[6] / 1000.0, s[7], s[8], s[9] / 1000.0])
	Engine.time_scale = 1.0
	T.get_tree().paused = false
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
	print("ГОТОВО")
