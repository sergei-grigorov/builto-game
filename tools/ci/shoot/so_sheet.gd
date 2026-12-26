extends SceneTree
## so_sheet <имя> <ширина клетки> <высота> <колонок> <вид камеры,..> <что;...>: a|key - дом квартала (подробный), b|key - простой, c|key самый простой, h|kind,wall,roof,size,floors,porch - дом отряда
var vp: SubViewport
var cam: Camera3D
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	G.tree = self
	G.opt = {"ink": false}
	Items.setup()
	G.load_art()
	var sun := Vector3(-0.50, 0.70, -0.52).normalized()
	for q: Array in [["sun_dir", Vector4(sun.x, sun.y, sun.z, 1.0)], ["sun_light", Vector4(0.62, 0.60, 0.42, 0.0)], ["amb_light", Vector4(0.50, 0.46, 0.60, 0.0)], ["fog_tint", Vector4(0, 0, 0, 1e6)], ["fog_span", Vector4.ZERO], ["lamp", Vector4(1, 1, 1, 1)], ["season_a", Vector4.ZERO], ["season_b", Vector4.ZERO], ["wide", Vector4(0, 1e6, 0, 0)]]:
		RenderingServer.global_shader_parameter_set(q[0], q[1])
	G.mat("multi")
	var a := OS.get_cmdline_user_args()
	var W := int(a[1])
	var H := int(a[2])
	var cols := int(a[3])
	var views := a[4].split(",")
	var list := a[5].split(";")
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("a9cde0")
	cam = Camera3D.new()
	cam.far = 300.0
	cam.environment = env
	vp.add_child(cam)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color("8cab5a")
	ground.material_override = gm
	vp.add_child(ground)
	var n := list.size() * views.size()
	var sheet := Image.create_empty(W * cols, H * ceili(float(n) / cols), false, Image.FORMAT_RGBA8)
	var i := 0
	for e in list:
		var q := e.split("|")
		var mesh: ArrayMesh
		var y := -0.16
		if q[0] == "h":
			var k := q[1].split(",")
			var o := {"kind": k[0], "wall": k[1], "roof": k[2], "size": int(k[3]), "floors": int(k[4]), "porch": k.size() > 5 and k[5] == "1", "cellar": false}
			if k.size() > 6:
				o.tone = int(k[6])
			o = CabinPlan.tidy(o)
			var h := CabinPlan.make(o)
			var parts: Array = (h.parts as Array).filter(func(p: Array) -> bool: return not str(p[0]).begins_with("@") and p[4] != "base")
			mesh = Quarter.bake(parts, false, Vector2(float(h.hx) + CabinPlan.RIM, float(h.hz) + CabinPlan.RIM) * 2.0)
		else:
			var m := Quarter.model(q[1])
			mesh = m[{"a": 0, "b": 1, "c": 3}[q[0]]]
			y = -0.5 if not Quarter.bare(q[1]) else 0.0
		ground.position.y = y
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = G.mat("multi:built")
		vp.add_child(node)
		var box := mesh.get_aabb()
		print(e, " граней ", mesh.surface_get_array_len(0) / 3, " короб ", box.size.snappedf(0.1), " верх ", snappedf(box.end.y, 0.1))
		for s in views:
			var top := box.end.y
			var c := Vector3(box.get_center().x, (top + y) * 0.5, box.get_center().z)
			var r := Vector3(box.size.x, top - y, box.size.z).length() * 0.47
			var d := Vector3.ZERO
			match s:
				"f": d = Vector3(0.0, 0.10, -1)
				"q": d = Vector3(-0.75, 0.28, -1)
				"p": d = Vector3(0.75, 0.28, -1)
				"s": d = Vector3(-1, 0.08, 0.0)
				"b": d = Vector3(0.7, 0.35, 1)
				"r": d = Vector3(0.5, 1.6, -1)
				"d":
					d = Vector3(-0.45, 0.05, -1)
					c = Vector3(0.0, 1.5, box.position.z + 1.0)
					r = 1.9
				"e":
					d = Vector3(-0.8, -0.12, -1)
					c = Vector3(-box.size.x * 0.4, top * 0.6, -box.size.z * 0.4)
					r = 1.8
			cam.fov = 28.0
			cam.look_at_from_position(c + d.normalized() * r / sin(deg_to_rad(14.0)), c)
			for k in 3:
				await process_frame
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i((i % cols) * W, (i / cols) * H))
			i += 1
		node.free()
	sheet.convert(Image.FORMAT_RGB8)
	sheet.save_jpg("/tmp/shots/so_%s.jpg" % a[0], 0.86)
	print("ГОТОВ")
	quit()
