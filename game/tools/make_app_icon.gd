extends SceneTree
## Значок приложения: домик из брёвен и дуб на холме, всё из моделей игры.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	G.tree = self
	Items.setup()
	G.load_art()
	RenderingServer.global_shader_parameter_set("season_b", Vector4(0, 0, 0, 0.0))
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 1024)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("7cc4e8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("bcd0e0")
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.5
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe6bc")
	sun.light_energy = 2.8
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.70, PI - 0.75, 0)
	vp.add_child(sun)
	var hill := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 17.0
	sm.height = 34.0
	sm.radial_segments = 96
	sm.rings = 48
	hill.mesh = sm
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color("7fae3c")
	hm.roughness = 1.0
	hill.material_override = hm
	hill.position = Vector3(0, -16.9, 0)
	vp.add_child(hill)
	var t := Transform3D(Basis(Vector3.UP, 0.5), Vector3(-1.3, 0.0, 0.4))
	for q: Array in Blueprint.house("log", "thatch", 5.2, 4.2, 2.4, 1):
		var d: Dictionary = Items.get_def(q[0])
		var data: Dictionary = q[3]
		var p := Build.Piece.new()
		p.item = q[0]
		p.xf = t * (q[1] as Transform3D)
		p.size = q[2]
		p.mesh = d.part.mesh if d.has("part") else "p_plank"
		p.data = data
		if data.has("poly"):
			var f := Fitted.new()
			vp.add_child(f)
			f.setup(p)
			f.set_process(false)
			continue
		var m := G.model(p.mesh, vp)
		m.transform = Build.new().visual_xf(p)
	var tree := G.model("oak0_l0", vp)
	tree.transform = Transform3D(Basis(Vector3.UP, 1.0).scaled(Vector3.ONE * 1.25), Vector3(4.0, -0.5, 1.6))
	for q: Array in [[-5.4, 1.5, "fir0_l0", 0.9], [-3.6, 5.6, "fir1_l0", 1.0]]:
		var f := G.model(q[2], vp)
		f.transform = Transform3D(Basis(Vector3.UP, 0.4).scaled(Vector3.ONE * float(q[3])), Vector3(q[0], -1.0, q[1]))
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.fov = 30.0
	cam.look_at_from_position(Vector3(1.0, 4.2, -22.5), Vector3(0.6, 2.7, 0))
	DirAccess.make_dir_recursive_absolute("res://icons_app")
	for q: Array in [["res://icon.png", 512, 30.0], ["res://icons_app/main.png", 192, 30.0], ["res://icons_app/back.png", 432, 44.0]]:
		cam.fov = q[2]
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.resize(q[1], q[1], Image.INTERPOLATE_LANCZOS)
		im.save_png(q[0])
	var e := Image.create(432, 432, false, Image.FORMAT_RGBA8)
	e.save_png("res://icons_app/front.png")
	quit()
