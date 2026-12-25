extends SceneTree
## Рисует лист дали: каждое дерево, роща и дом сняты с настоящих моделей, а вдали ставятся плоскими
## картинками. Так даль такая же пухлая, как вблизи, и почти ничего не стоит видеочипу.
## xvfb-run godot --path game --script res://tools/make_far.gd
## Лист 2048x1024, клетка 256: два ряда деревьев, ряд рощ (по две клетки), ряд домов, дым, куст и скалы.

const CELL := 256
const TREES: Array[String] = ["oak0", "oak1", "birch0", "birch1", "fir0", "fir1", "pine0", "palm0", "jungle0", "jungle1", "acacia0", "willow0", "apple0", "banana0", "bamboo0", "dead0"]
const GROVES: Array = [["oak0", "birch0", "oak1", "birch1", "oak0", "fir0"], ["fir0", "fir1", "pine0", "fir1", "fir0", "fir1"], ["jungle0", "jungle1", "palm0", "jungle0", "jungle1", "palm0"], ["fir0", "birch0", "oak1", "fir1", "birch1", "oak0"]]
const LOW: Array[String] = ["bush0", "rock_big0", "stack0"]  # куст и скалы: чтобы у границы моделей они не вырастали из ничего
const HOMES: Array = [["log", "thatch"], ["block", "tiles"], ["adobe", "flat"], ["bamboo", "thatch"]]

var vp: SubViewport
var cam: Camera3D
var sheet: Image
var info := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	G.tree = self
	G.opt = {"ink": false}
	Items.setup()
	G.load_art()
	var sun := Vector3(-0.70, 0.64, 0.32).normalized()  # сбоку: вблизи дерево тоже редко стоит лицом к солнцу
	for q: Array in [["sun_dir", Vector4(sun.x, sun.y, sun.z, 1.0)], ["sun_light", Vector4(0.53, 0.56, 0.36, 0.0)], ["amb_light", Vector4(0.50, 0.44, 0.60, 0.0)], ["fog_tint", Vector4(0, 0, 0, 1e6)], ["fog_span", Vector4.ZERO], ["lamp", Vector4(1, 1, 1, 1)], ["season_a", Vector4.ZERO], ["season_b", Vector4.ZERO], ["wide", Vector4(0, 1e6, 0, 0)]]:
		RenderingServer.global_shader_parameter_set(q[0], q[1])
	G.mat("multi")
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 200.0
	vp.add_child(cam)
	sheet = Image.create_empty(CELL * 8, CELL * 4, false, Image.FORMAT_RGBA8)
	for i in TREES.size():
		var r := Node3D.new()
		_put(r, TREES[i] + "_l0", Vector3.ZERO, 0.7, 1.0)
		await _shot(r, Rect2i((i % 8) * CELL, (i / 8) * CELL, CELL, CELL), str(TREES[i]))
	for i in GROVES.size():
		var r := Node3D.new()
		var g := RandomNumberGenerator.new()
		g.seed = 5 + i
		for row in 3:
			for k in 6:
				_put(r, GROVES[i][(k + row * 2) % 6] + "_l1", Vector3(-12.5 + k * 5.0 + (row % 2) * 2.5, 0, -8.0 + row * 5.0), g.randf() * TAU, g.randf_range(0.85, 1.15))
		# Подлесок: между стволами не светится пустота.
		for k in 16:
			_put(r, "bush0_l1", Vector3(-14.0 + k * 1.9, -0.1, -11.0 + (k % 3)), k * 1.3, 1.25 + 0.25 * (k % 3))
		await _shot(r, Rect2i(i * CELL * 2, CELL * 2, CELL * 2, CELL), "grove%d" % i)
	for i in HOMES.size():
		var r := Node3D.new()
		_home(r, HOMES[i][0], HOMES[i][1])
		r.rotation.y = PI + 0.62
		await _shot(r, Rect2i(i * CELL, CELL * 3, CELL, CELL), "home%d" % i)
	_smoke(Rect2i(4 * CELL, CELL * 3, CELL, CELL))
	for i in LOW.size():
		var r := Node3D.new()
		_put(r, LOW[i] + "_l0", Vector3.ZERO, 0.7, 1.0)
		await _shot(r, Rect2i((5 + i) * CELL, CELL * 3, CELL, CELL), LOW[i])
	_bleed()
	sheet.save_png("res://assets/tex/far.png")
	var f := FileAccess.open("res://assets/tex/far.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	print("даль: ", info.size(), " картинок")
	quit()


func _put(r: Node3D, mesh: String, at: Vector3, yaw: float, s: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = G.mesh(mesh)
	m.material_override = G.mat("multi")
	m.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), at)
	r.add_child(m)


func _home(r: Node3D, wall: String, roof: String) -> void:
	for q: Array in Blueprint.house(wall, roof, 5.2, 4.2, 2.4, 0):
		var d := Items.get_def(q[0])
		var m := MeshInstance3D.new()
		m.material_override = G.mat("multi")
		var xf: Transform3D = q[1]
		if d.has("fit"):
			m.mesh = G.mesh("p_plank")
			var p: PackedVector2Array = q[3].get("poly", PackedVector2Array())
			m.scale = Vector3(0.9, 0.1, 0.1)
			if p.is_empty():
				m.free()
				continue
		elif d.part.get("real", false):
			m.free()
			continue
		else:
			m.mesh = G.mesh(d.part.mesh + ("0" if d.part.has("vary") else ""))
			m.transform = Transform3D(xf.basis * Basis.from_scale(q[2]), xf.origin)
		r.add_child(m)


func _shot(r: Node3D, to: Rect2i, name: String) -> void:
	vp.add_child(r)
	vp.size = to.size * 2
	await process_frame
	# Охват по вершинам: картинка прижата к низу клетки и занимает её целиком.
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for n: Node in r.get_children():
		var m := n as MeshInstance3D
		var v: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var t := m.global_transform
		for i in range(0, v.size(), 2):
			var p := t * v[i]
			lo = lo.min(Vector2(p.x, p.y))
			hi = hi.max(Vector2(p.x, p.y))
	lo.y = maxf(lo.y, -0.15)
	var wide := maxf(hi.x - lo.x, 0.1) + 0.3
	var tall := hi.y - lo.y + 0.25
	var k := float(to.size.x) / to.size.y
	var h := maxf(tall, wide / k)
	cam.size = h
	cam.position = Vector3((lo.x + hi.x) * 0.5, lo.y + h * 0.5 - 0.05, 60.0)
	var im := await _frame(to.size)
	# Где зимой лежит снег: там прозрачность 1, на остальном дереве 0,74.
	RenderingServer.global_shader_parameter_set("season_b", Vector4(1, 0, 0, 0))
	var white := await _frame(to.size)
	RenderingServer.global_shader_parameter_set("season_b", Vector4.ZERO)
	for y in to.size.y:
		for x in to.size.x:
			var c := im.get_pixel(x, y)
			var w := white.get_pixel(x, y)
			if c.a > 0.0 and w.b - c.b < 0.14:
				im.set_pixel(x, y, Color(c, c.a * 0.74))
	sheet.blit_rect(im, Rect2i(Vector2i.ZERO, to.size), to.position)
	info[name] = {"r": [to.position.x / 2048.0, to.position.y / 1024.0, to.size.x / 2048.0, to.size.y / 1024.0], "w": snappedf(h * k, 0.01), "h": snappedf(h, 0.01)}
	r.free()


func _frame(size: Vector2i) -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	im.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	return im


## Дым из трубы: мягкие клубы, светлые сверху и с солнечной стороны.
func _smoke(to: Rect2i) -> void:
	for q in 7:
		var c := Vector2(to.position.x + 90.0 + 13.0 * q + 7.0 * sin(q * 2.0), to.position.y + 232.0 - q * 29.0)
		var r := 13.0 + q * 3.8
		for y in range(int(c.y - r - 1), int(c.y + r + 1)):
			for x in range(int(c.x - r - 1), int(c.x + r + 1)):
				var d := (Vector2(x, y) - c) / r
				if to.has_point(Vector2i(x, y)) and d.length() < 1.0:
					var z := sqrt(1.0 - d.length_squared())
					sheet.set_pixel(x, y, Color("b9c0c9").lerp(Color("fbfaf4"), clampf(0.45 - d.x * 0.30 - d.y * 0.50 + z * 0.25, 0.0, 1.0)))
	info["smoke"] = {"r": [to.position.x / 2048.0, to.position.y / 1024.0, 0.125, 0.25], "w": 9.0, "h": 9.0}


## Краску за края: иначе на уменьшенных копиях листа вокруг крон белёсая кайма.
func _bleed() -> void:
	for step in 6:
		var src := sheet.duplicate() as Image
		for y in range(1, sheet.get_height() - 1):
			for x in range(1, sheet.get_width() - 1):
				if src.get_pixel(x, y).a > 0.02:
					continue
				var sum := Color(0, 0, 0, 0)
				var n := 0
				for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var c := src.get_pixel(x + o.x, y + o.y)
					if c.a > 0.02 or c.r + c.g + c.b > 0.01:
						sum += Color(c.r, c.g, c.b, 1.0)
						n += 1
				if n > 0:
					sheet.set_pixel(x, y, Color(sum.r / n, sum.g / n, sum.b / n, 0.0))
