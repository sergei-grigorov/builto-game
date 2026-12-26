extends RefCounted
## Одни и те же места до и после: город, дом внутри, вечер, причал, палуба и кубрик. Имя кадра начинается с метки из /tmp/g3_tag.txt, если она есть.
var T: Node
var tag := "x"
func look(p: Vector3, to: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = p - Vector3(0, P._eye, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var d := to - p
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
func up(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, G.world.top(p.x, p.z) + 1.65), p.z)
func matname(m: Material) -> String:
	for q: String in G._mats:
		if G._mats[q] == m:
			return q
	return "?" if m == null else (m as ShaderMaterial).shader.resource_path.get_file().get_basename() if m is ShaderMaterial and (m as ShaderMaterial).shader else m.get_class()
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
func num() -> int:
	for i in 2:
		await RenderingServer.frame_post_draw
	return RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
func snap(n: String, p: Vector3, to: Vector3, when: float, wait := 12.0) -> void:
	G.sky.time = when
	look(p, to)
	await T.sec(wait)
	G.sky.time = when
	look(p, to)
	await T.sec(0.6)
	await T.shot("g3_sum_%s_%s" % [tag, n])
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	G.hud.visible = false
	var all: int = await num()
	var calls := RenderingServer.viewport_get_render_info(T.get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var by := {}
	for g: GeometryInstance3D in T.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree() or not g.layers & 1:
			continue
		var m: Mesh = g.mesh if g is MeshInstance3D else g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null
		if m == null or m.get_surface_count() == 0:
			continue
		# У модели из двух частей считаем по первой: она и есть почти вся.
		var k := matname(g.material_override if g.material_override else m.surface_get_material(0)).get_slice(":", 0)
		var q: Array = by.get_or_add(k, [[], 0.0, 0.0])
		q[0].append(g)
		var many: int = 1 if g is MeshInstance3D else g.multimesh.instance_count
		for s in m.get_surface_count():
			var st := steps(m, s)
			q[1] += float(st[0]) / 3.0 * many
			q[2] += float(st[1]) * many
	# Команд на вершину по компилятору Turnip (Adreno 618), без преамбулы.
	var cost := {"built": 206, "house": 655 if tag == "old" else 397, "multi": 932, "leaf": 577, "leaf_near": 577, "solid": 306, "person": 200, "crowd": 300, "crowd_melt": 300}
	var sum := 0.0
	var vert := 0.0
	var line := []
	for k: String in by:
		for g: Variant in by[k][0]:
			RenderingServer.instance_set_visible((g as GeometryInstance3D).get_instance(), false)
		var b: int = await num()
		for g: Variant in by[k][0]:
			RenderingServer.instance_set_visible((g as GeometryInstance3D).get_instance(), true)
		var tri := all - b
		var ver: float = tri * float(by[k][2]) / maxf(1.0, by[k][1])
		vert += ver
		sum += ver * float(cost.get(k, 250))
		if tri > 1500:
			line.append("%s %.0f/%.0f" % [k, tri / 1000.0, ver / 1000.0])
	print("СЧЁТ %s: вызовов %d, треугольников %d тыс., вершин %.0f тыс., команд на вершины %.0f млн; треугольники/вершины по краскам: %s" % [n, calls, all / 1000, vert / 1000.0, sum / 1000000.0, ", ".join(line)])
	if tag == "new":
		# Модели домов прежней краской: картинка обязана совпасть.
		var a := T.get_viewport().get_texture().get_image()
		var was := []
		for g: MultiMeshInstance3D in T.get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
			if g.multimesh and g.multimesh.mesh and g.multimesh.mesh.has_meta("plain") and g.material_override == null:
				was.append(g)
				g.material_override = G.mat("house")
		await num()
		await num()
		var b := T.get_viewport().get_texture().get_image()
		for g: MultiMeshInstance3D in was:
			g.material_override = null
		a.convert(Image.FORMAT_RGB8)
		b.convert(Image.FORMAT_RGB8)
		var x := a.get_data()
		var y := b.get_data()
		var bad := 0
		var top := 0
		for i in x.size():
			var d := absi(x[i] - y[i])
			bad += int(d > 6)
			top = maxi(top, d)
		print("РАЗНИЦА %s: моделей %d, точек иначе %.4f%%, наибольшая %d" % [n, was.size(), 100.0 * bad / x.size(), top])
	G.hud.visible = true
	Engine.time_scale = 1.0
	T.get_tree().paused = false
func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	T = t
	tag = "new" if ResourceLoader.exists("res://src/world/cover.gd") else "old"
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.0
	var R: RefCounted = load("res://tests/run_towns.gd").new()
	var got: Dictionary = await R.make(3)
	var c: Vector3 = got.c
	c.y = G.world.top(c.x, c.z)
	look(up(c + Vector3(9, 0, 9)), up(c))
	await t.sec(28.0)
	var up1 := Vector3(0, 0.6, 0)
	await snap("street", up(c + Vector3(24, 0, 3)), up(c + Vector3(60, 0, 10)), 3.42)
	await snap("street2", up(c + Vector3(24, 0, 3)), up(c + Vector3(-20, 0, 30)) + up1, 3.42)
	await snap("square", up(c + Vector3(9, 0, 9)), up(c), 3.50)
	await snap("eve", up(c + Vector3(9, 0, 9)), up(c + Vector3(-9, 0, -30)) + up1, 3.82)
	await snap("walls", up(c + Vector3(40, 0, 25)), up(c + Vector3(55, 0, -20)) + up1, 3.60)
	var best: Array = []
	for l: Array in got.v.lots:
		if int(l[6]) == 1 and (best.is_empty() or G.flat(c).distance_to(Vector2(l[0], l[2])) < G.flat(c).distance_to(Vector2(best[0], best[2]))):
			best = l
	var h := Quarter.xf(best)
	await snap("inside", h * Vector3(0.6, 1.9, -1.2), h * Vector3(-1.0, 1.0, 1.5), 3.42)
	await snap("window", h * Vector3(-1.4, 1.7, 0.6), h * Vector3(-6.0, 1.2, 1.6), 3.42)
	await snap("far", up(c + Vector3(70, 0, 70)) + Vector3(0, 14, 0), c, 3.42, 16.0)
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = t
	var w: Dictionary = await D._city()
	if not w.is_empty():
		var f := G.arr_xf(w.port.xf)
		var p := f * Vector3(0, 0, 4.0)
		p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + 1.7
		await snap("pier", p, f * Vector3(0, 0, -30.0), 3.45, 40.0)
		await snap("pier2", p, p + f.basis * Vector3(20, 0, 4), 3.45)
	print("ГОТОВО")
