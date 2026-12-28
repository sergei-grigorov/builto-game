extends SceneTree
## Стенд для замера шейдеров на виртуальном Adreno: каждый материал игры по очереди, без света огня и с ним.
## Какие - после «--», без них - все.
## Нужен Mesa с драйвером turnip и drm-shim: IR3_SHADER_DEBUG=fs печатает команды каждого шейдера.


func _initialize() -> void:
	G.tree = self
	_go()


func _go() -> void:
	var cam := Camera3D.new()
	cam.position.z = 3.0
	root.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.9, 0.4, 0)
	root.add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 9.0
	lamp.visible = false
	root.add_child(lamp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.fog_enabled = true
	root.add_child(env)
	await _wait(20)
	var q := MeshInstance3D.new()
	q.mesh = _quad()
	var own := {
		"пусто": "shader_type spatial;\nvoid fragment(){ALBEDO=vec3(0.5);}",
		"пусто+спец.режимы": "shader_type spatial;\nrender_mode specular_disabled, ambient_light_disabled, fog_disabled;\nvoid fragment(){ALBEDO=vec3(0.5);}\nvoid light(){DIFFUSE_LIGHT+=ATTENUATION*LIGHT_COLOR;}",
		"без теней": "shader_type spatial;\nrender_mode specular_disabled, ambient_light_disabled, fog_disabled, shadows_disabled;\nvoid fragment(){ALBEDO=vec3(0.5);}\nvoid light(){DIFFUSE_LIGHT+=ATTENUATION*LIGHT_COLOR;}",
		"вершинный свет": "shader_type spatial;\nrender_mode vertex_lighting, specular_disabled, ambient_light_disabled, fog_disabled;\nvoid fragment(){ALBEDO=vec3(0.5);}",
		"без света": "shader_type spatial;\nrender_mode unshaded, fog_disabled;\nvoid fragment(){ALBEDO=vec3(0.5);}",
	}
	for n: String in own:
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = own[n]
		q.material_override = m
		if q.get_parent() == null:
			root.add_child(q)
		printerr("== ", n)
		await _wait(12)
	for n: String in OS.get_cmdline_user_args() if not OS.get_cmdline_user_args().is_empty() else PackedStringArray(["terrain", "turf", "bare", "edge", "rock", "terrain_far:mid", "solid", "multi", "multi:built", "multi:grass", "leaf", "leaf_near", "house", "built", "clean", "lite", "person", "water", "sky", "lava"]):
		q.material_override = G.mat(n)
		if q.get_parent() == null:
			root.add_child(q)
		for l in [false, true]:
			printerr("== ", n, " огонь" if l else "")
			lamp.visible = l
			await _wait(12)
	quit()


func _quad() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	a[Mesh.ARRAY_TEX_UV2] = a[Mesh.ARRAY_TEX_UV]
	a[Mesh.ARRAY_CUSTOM0] = PackedByteArray([128, 128, 128, 255, 128, 128, 128, 255, 128, 128, 128, 255, 128, 128, 128, 255])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


func _wait(n: int) -> void:
	for i in n:
		await process_frame
