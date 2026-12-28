extends RefCounted
## Дальняя краска земли против ближней на одном застывшем кадре: дальше семи метров земля берёт из вершин готовый цвет, и он обязан сходиться с
## посчитанным в точке. Улица, край дёрна, пашня, берег и пещера, по четыре стороны. Нужна картинка: без экрана проверять нечего.
## Точек с разницей больше 24 из 255 - доли процента, и сплошных пятен из них нет.

const FAR := {"turf": ["if (shade.w > SMOOTH) {"], "bare": ["if (shade.w > SMOOTH && abs("], "edge": ["if (shade.w > SMOOTH && bend"], "rock": ["if (kind.x <= 0.01 && winter"], "terrain_far": ["if (sort > 0.99 && abs(hill"]}
const KINDS := {"terrain_far": [":mid", ":far"], "house": [""], "lite": [""]}  # разновидности материала, у остальных - своя и мелкая сетка у ног
const MUCH := 24  # из 255
const BLOCK := 8  # сторона клетки, точек
const SHARE := 0.4  # процента кадра
const SPOT := 6  # клеток подряд: пятно

var T: Node
var _own := {}
var _near := {}


func run(t: Node, seed_v: int) -> void:
	T = t
	seed(seed_v)
	await t.begin(seed_v)
	if DisplayServer.get_name() == "headless":
		print("КРАСКА: без экрана сравнивать нечего")
		return
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.time = floorf(G.sky.time) + 1.42
	for k: String in FAR:
		var s: Shader = G.mat(k + str(KINDS.get(k, [""])[0])).shader
		var code := s.code
		t.ok(code.count(FAR[k][0]) == 1, "у краски %s дальняя ветка там же" % k)
		var n := Shader.new()
		# У шейдера, собранного из строки, нет своей папки: куски зовём полным путём, иначе он не соберётся и земля станет чёрной.
		n.code = code.replace(FAR[k][0], (FAR[k][0] as String).replace("if (", "if (false && ")).replace("#include \"", "#include \"res://shaders/")
		t.ok(not n.get_shader_uniform_list().is_empty(), "ближняя краска %s собралась" % k)
		_near[k] = n
		_own[k] = s
	# Стены: готовый цвет и две пробы тени против счёта в точке с четырьмя.
	var wall := Shader.new()
	var body := FileAccess.get_file_as_string("res://shaders/house.gdshaderinc").replace("sun_two(", "sun_soft(").replace("#include \"", "#include \"res://shaders/")
	wall.code = "shader_type spatial;\nrender_mode unshaded, fog_disabled, cull_back;\n" + body
	t.ok(body.contains("sun_soft(") and not wall.get_shader_uniform_list().is_empty(), "ближняя краска стен собралась")
	for k: String in ["house", "lite"]:
		_near[k] = wall
		_own[k] = G.mat(k).shader
	var C: GDScript = load("res://tests/run_towncost.gd")
	var v: Dictionary = C.small()
	t.ok(not v.is_empty(), "городок есть")
	if not v.is_empty():
		var at: Array = C.street(v)
		await _place("улица", at[0] + Vector3(0, 1.0, 0), 40.0)
		var i: int = (v.done as Array).find("field")
		if i >= 0:
			await _place("пашня", G.vec(v.plots[i]) + Vector3(6.0, 1.5, 0), 15.0)
		if G.folk._shore(v):
			await _place("берег", t.ground(v.shore[0], v.shore[1]) + Vector3(0, 1.0, 0), 15.0)
	# Даль: с высоты видно её всю - луга, склоны, пески и горы.
	var o := G.player.global_position
	for r: float in [0.0, 500.0]:
		var at := t.ground(o.x + r, o.z) as Vector3
		G.player.set_physics_process(false)
		await _place("даль %d," % int(r), at + Vector3(0, 45.0, 0), 25.0)
		G.player.set_physics_process(true)
	var halls := _halls()
	for i in halls.size():
		await _place("пещера %d," % (i + 1), halls[i], 20.0)


## Полости под землёй поблизости, где есть куда встать.
func _halls() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var p := G.player.global_position
	for r in range(20, 400, 12):
		for a in 24:
			var x := p.x + cos(a * TAU / 24.0) * r
			var z := p.z + sin(a * TAU / 24.0) * r
			var top: float = G.world.top(x, z)
			for d in range(8, 26, 3):
				var o := Vector3(x, top - d, z)
				if G.world.density(o) > 0.0 or G.world.density(o + Vector3(0, 2.0, 0)) > 0.0 or G.world.density(o + Vector3(0, -2.0, 0)) <= 0.0:
					continue
				if out.all(func(q: Vector3) -> bool: return q.distance_to(o) > 40.0):
					out.append(o)
				if out.size() >= 3:
					return out
	return out


func _place(where: String, at: Vector3, wait: float) -> void:
	await T.put(at)
	await T.sec(wait)
	for i in 4:
		G.player.yaw = i * TAU / 4.0
		G.player.pitch = -0.25
		await T.sec(1.5)
		await _pair("%s %d" % [where, i])


func _pair(where: String) -> void:
	T.process_mode = Node.PROCESS_MODE_ALWAYS
	G.game.process_mode = Node.PROCESS_MODE_PAUSABLE
	T.get_tree().paused = true
	Engine.time_scale = 0.0
	var a := await _pic()
	_swap(_near)
	var b := await _pic()
	_swap(_own)
	var c := await _pic()
	Engine.time_scale = 1.0
	T.get_tree().paused = false
	var got := _diff(a, b)
	var calm := _diff(a, c)
	print("КРАСКА %s: разница больше %d у %.3f%% точек, наибольшее пятно %d клеток; сам с собой %.3f%%, пятно %d" % [where, MUCH, got[0], got[1], calm[0], calm[1]])
	var good: bool = got[0] <= SHARE + calm[0] and got[1] <= SPOT + int(calm[1])
	T.ok(good, "%s: дальняя краска сходится с ближней" % where)
	if not good:
		DirAccess.make_dir_recursive_absolute("/tmp/shots")
		var n := where.replace(" ", "_").replace(",", "")
		a.save_jpg("/tmp/shots/paint_%s_far.jpg" % n, 0.92)
		b.save_jpg("/tmp/shots/paint_%s_near.jpg" % n, 0.92)


func _swap(to: Dictionary) -> void:
	for k: String in to:
		for e: String in KINDS.get(k, ["", ":fine"]):
			G.mat(k + e).shader = to[k]


func _pic() -> Image:
	for i in 30:
		await RenderingServer.frame_post_draw  # новая краска собирается не сразу
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im


## [сколько процентов точек разошлось, сколько клеток в наибольшем пятне]. Клетка - в пятне, если разошлась половина её точек.
func _diff(a: Image, b: Image) -> Array:
	var x := a.get_data()
	var y := b.get_data()
	var w := a.get_width()
	var h := a.get_height()
	var wide := w / BLOCK
	var n := PackedInt32Array()
	n.resize((wide + 1) * (h / BLOCK + 1))
	var bad := 0
	for i in w * h:
		var o := i * 3
		if absi(x[o] - y[o]) > MUCH or absi(x[o + 1] - y[o + 1]) > MUCH or absi(x[o + 2] - y[o + 2]) > MUCH:
			bad += 1
			n[(i / w / BLOCK) * (wide + 1) + i % w / BLOCK] += 1
	var most := 0
	for i in n.size():
		if n[i] * 2 < BLOCK * BLOCK:
			continue
		var todo := [i]
		n[i] = 0
		var big := 0
		while not todo.is_empty():
			var k: int = todo.pop_back()
			big += 1
			for d: int in [-1, 1, -wide - 1, wide + 1]:
				if k + d >= 0 and k + d < n.size() and n[k + d] * 2 >= BLOCK * BLOCK:
					n[k + d] = 0
					todo.append(k + d)
		most = maxi(most, big)
	return [bad * 100.0 / (w * h), most]
