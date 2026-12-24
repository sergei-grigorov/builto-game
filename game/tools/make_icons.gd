extends SceneTree
## Рисует значки предметов из их же моделей.
## xvfb-run godot --path game --script res://tools/make_icons.gd [-- только эти предметы]

const N := 128


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	G.tree = self
	Items.setup()
	G.load_art()
	RenderingServer.global_shader_parameter_set("season_b", Vector4(0, 0, 0, 0.35))
	DirAccess.make_dir_recursive_absolute("res://assets/icons")
	var vp := SubViewport.new()
	vp.size = Vector2i(N * 2, N * 2)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d3dc")
	env.ambient_light_energy = 0.95
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.5
	env.tonemap_exposure = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d8")
	sun.light_energy = 2.3
	sun.rotation = Vector3(-0.85, 0.7, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var ids: Array = Items.all.keys()
	ids.append("flame")
	# Мешочки рисуются последними: на них кладётся готовый значок урожая.
	var bags := ids.filter(func(id: String) -> bool: return id.begins_with("seed_") or id.begins_with("sap_"))
	ids = ids.filter(func(id: String) -> bool: return id not in bags) + bags
	var only := OS.get_cmdline_user_args()
	if not only.is_empty():
		ids = ids.filter(func(id: String) -> bool: return id in only)
	var sheet: Array[Image] = []
	for id: String in ids:
		var root_n := Node3D.new()
		vp.add_child(root_n)
		var d: Dictionary = Items.get_def(id)
		var mn: String = d.get("m", id)
		if not Props.has(id) and G.mesh(mn) == null:
			print("нет модели ", id, " ", mn)
			root_n.free()
			continue
		var mi: MeshInstance3D = G.item_model({"id": id, "n": 1}, root_n) if id != "flame" else G.model("flame", root_n)
		var kind: String = d.get("tool", {}).get("kind", "")
		var b := Basis.from_euler(Vector3(0, 0.62, 0))
		if Lamps.has(id) and not str(d.m).begins_with("f_"):
			Lamps.flames(id, mi)
			if id in ["pumpkin_lamp", "sconce"]:
				b = Basis.from_euler(Vector3(0, PI + 0.45, 0))
		if kind in ["axe", "pick", "shovel", "hoe", "hammer", "knife", "saw", "sickle", "spear", "paddle", "rod"] or id in ["torch", "brush", "brand", "chain"]:
			b = Basis(Vector3(0, 0, 1), -0.72) * Basis(Vector3.UP, 1.25)
		elif kind in ["gun", "bow"]:
			b = Basis(Vector3(0, 0, 1), 0.6) * Basis(Vector3.UP, 1.35)
		elif id == "arrow":
			b = Basis(Vector3(0, 0, 1), 0.8) * Basis(Vector3.UP, 1.5)
		if d.has("part") and not d.part.get("real", false) and str(d.m).begins_with("p_") and d.part.size.x > 1.2:
			mi.scale.x *= 1.5 / float(d.part.size.x)
			mi.scale.y *= 1.6 if d.part.size.y < 0.1 else 1.0
			b = Basis.from_euler(Vector3(0, 0.75, 0))
		root_n.basis = b
		var a := mi.global_transform * mi.mesh.get_aabb()
		var view := Basis.from_euler(Vector3(-0.42, 0, 0))
		# Точный охват по вершинам, чтобы значок занимал всю ячейку.
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for part: Array in _parts(mi):
			for v: Vector3 in (part[0] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var q := view.inverse() * ((part[1] as Transform3D) * v)
				lo = lo.min(q)
				hi = hi.max(q)
		var c := (lo + hi) * 0.5
		cam.size = maxf(hi.x - lo.x, hi.y - lo.y) * 1.08
		cam.global_transform = Transform3D(view, view * Vector3(c.x, c.y, hi.z + 3.0))
		cam.far = a.size.length() * 2.0 + 12.0
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		im.resize(N, N, Image.INTERPOLATE_LANCZOS)
		_rim(im)
		if id.begins_with("seed_") or id.begins_with("sap_"):
			# На мешочке - то, что из него вырастет.
			var k: String = {"wheat": "bread", "oak": "log", "birch": "log_birch", "fir": "firewood", "palm": "coconut"}.get(id.get_slice("_", 1), id.get_slice("_", 1))
			var q := Image.load_from_file("res://assets/icons/%s.png" % k)
			if q:
				q.resize(66, 66, Image.INTERPOLATE_LANCZOS)
				im.blend_rect(q, Rect2i(0, 0, 66, 66), Vector2i(58, 58))
		im.save_png("res://assets/icons/%s.png" % id)
		sheet.append(im)
		root_n.free()
	var cols := 16
	var big := Image.create(cols * N, ceili(sheet.size() / float(cols)) * N, false, Image.FORMAT_RGBA8)
	big.fill(Color("d9b483"))
	for i in sheet.size():
		big.blend_rect(sheet[i], Rect2i(0, 0, N, N), Vector2i(i % cols * N, i / cols * N))
	big.save_png("/tmp/icons.png")
	print("значков ", sheet.size())
	quit()


## Модель со всем, что на ней: [сетка, место].
func _parts(mi: MeshInstance3D) -> Array:
	var out := [[mi.mesh, mi.global_transform]]
	for c in mi.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			out.append([(c as MeshInstance3D).mesh, (c as MeshInstance3D).global_transform])
		elif c is MultiMeshInstance3D:
			var mm := (c as MultiMeshInstance3D).multimesh
			for i in mm.instance_count:
				out.append([mm.mesh, (c as MultiMeshInstance3D).global_transform * mm.get_instance_transform(i)])
	return out


## Тонкая тёплая тень по краю: значок читается и на светлом дереве ячейки.
func _rim(im: Image) -> void:
	var src := im.duplicate() as Image
	for y in N:
		for x in N:
			var c := src.get_pixel(x, y)
			if c.a > 0.9:
				continue
			var m := 0.0
			for o: Vector2i in [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2), Vector2i(0, -3)]:
				var p := Vector2i(x, y) + o
				if p.x >= 0 and p.y >= 0 and p.x < N and p.y < N:
					m = maxf(m, src.get_pixel(p.x, p.y).a)
			var k := m * 0.42 * (1.0 - c.a)
			var a := c.a + k
			if a > 0.0:
				im.set_pixel(x, y, Color((c.r * c.a + 0.27 * k) / a, (c.g * c.a + 0.15 * k) / a, (c.b * c.a + 0.07 * k) / a, a))
