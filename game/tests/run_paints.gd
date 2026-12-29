extends RefCounted
## Новые краски против прежних (shaders/was) на одном застывшем кадре: свет теперь готов в вершинах, а картинка обязана остаться той же.
## Буквы: d - улица, пашня и берег днём, n - ночь у костра и в доме, a - осень, w - зима, c - пещеры, p - порт, f - лес, h - даль с высоты.
## Нужна картинка: без экрана проверять нечего. Обе пишутся рядом в /tmp/shots, с ними - где они разошлись.

const MUCH := 24  # из 255
const BLOCK := 8  # сторона клетки, точек
const SHARE := 4.0  # процента кадра
const SPOT := 40  # клеток подряд: пятно
const WAS := "res://shaders/was/"

var T: Node
var _old := {}  # имя краски -> прежний шейдер


func run(t: Node, seed_v: int) -> void:
	T = t
	seed(seed_v)
	await t.begin(seed_v)
	if DisplayServer.get_name() == "headless":
		print("КРАСКА: без экрана сравнивать нечего")
		return
	G.opt.tips = false
	G.sky.set_weather("clear", 900.0)
	G.sky.wind = 0.0
	G.sky.time = floorf(G.sky.time) + 0.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "dnawcpfh"
	var v: Dictionary = load("res://tests/run_towncost.gd").small()
	t.ok(not v.is_empty(), "городок есть")
	var o := G.player.global_position
	if not v.is_empty():
		var at: Array = load("res://tests/run_towncost.gd").street(v)
		var road: Vector3 = at[0] + Vector3(0, 1.0, 0)
		if only.contains("d"):
			await _place("улица", road, 40.0)
			var i: int = (v.done as Array).find("field")
			if i >= 0:
				await _place("пашня", G.vec(v.plots[i]) + Vector3(6.0, 1.5, 0), 15.0)
			if G.folk._shore(v):
				await _place("берег", t.ground(v.shore[0], v.shore[1]) + Vector3(0, 1.0, 0), 15.0)
		if only.contains("n"):
			G.sky.time = floorf(G.sky.time) + 0.92
			await _place("ночь у костра", (v.get("fire", v.p) as Vector3) + Vector3(3.0, 1.0, 0), 40.0)
			await _place("ночью на улице", road, 10.0)
			G.sky.time = floorf(G.sky.time) + 1.27
			await _place("утро", road, 10.0)
			G.sky.time = floorf(G.sky.time) + 0.42
		if only.contains("a"):
			await _when(17.42, 0.0)
			await _place("осень", road, 30.0)
		if only.contains("w"):
			await _when(24.42, 1.0)
			await _place("зима", road, 30.0)
		if only.contains("a") or only.contains("w"):
			await _when(10.42, 0.0)
	if only.contains("f"):
		var at := LogTrip.forest(o, [])
		t.ok(not at.is_empty(), "лес есть")
		if not at.is_empty():
			await _place("лес", t.ground((at[0].at as Vector3).x, (at[0].at as Vector3).z) + Vector3(0, 1.0, 0), 30.0)
	if only.contains("p"):
		for q: Dictionary in G.folk.around(o, 14):
			if q.has("port") or q.has("shore") and not q.get("wild", false):
				await _place("у воды", t.ground(q.shore[0], q.shore[1]) + Vector3(0, 1.0, 0), 40.0)
				break
	# Даль: с высоты видно её всю - луга, склоны, пески и горы.
	if only.contains("h"):
		for r: float in [0.0, 500.0]:
			var at := t.ground(o.x + r, o.z) as Vector3
			G.player.set_physics_process(false)
			await _place("даль %d" % int(r), at + Vector3(0, 45.0, 0), 25.0)
			G.player.set_physics_process(true)
	if only.contains("c"):
		var halls := _halls()
		for i in halls.size():
			await _place("пещера %d" % (i + 1), halls[i], 20.0)


func _when(day: float, snow: float) -> void:
	G.sky.time = day
	G.sky.snow_cover = snow
	G.flora.refresh_season()
	await T.sec(6.0)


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
	var own := _swap()
	var b := await _pic()
	for m: ShaderMaterial in own:
		m.shader = own[m]
	var c := await _pic()
	Engine.time_scale = 1.0
	T.get_tree().paused = false
	var got := _diff(a, b)
	var calm := _diff(a, c)
	print("КРАСКА %s: разница больше %d у %.3f%% точек, наибольшее пятно %d клеток, средняя %.2f; сам с собой %.3f%%, пятно %d" % [where, MUCH, got[0], got[1], got[2], calm[0], calm[1]])
	T.ok(got[0] <= SHARE + calm[0] and got[1] <= SPOT + int(calm[1]), "%s: новая краска как прежняя" % where)
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var w := a.get_width()
	var h := a.get_height()
	var sheet := Image.create(w * 2, h, false, Image.FORMAT_RGB8)
	sheet.blit_rect(b, Rect2i(0, 0, w, h), Vector2i.ZERO)
	sheet.blit_rect(a, Rect2i(0, 0, w, h), Vector2i(w, 0))
	sheet.save_jpg("/tmp/shots/paint_%s.jpg" % where.replace(" ", "_"), 0.92)


## Всем материалам - прежние шейдеры. Отдаёт, что вернуть.
func _swap() -> Dictionary:
	var own := {}
	for k: String in G._mats:
		var m: ShaderMaterial = G._mats[k]
		var f := m.shader.resource_path.get_file()
		if not _old.has(f):
			_old[f] = load(WAS + f) if ResourceLoader.exists(WAS + f) else null
		if _old[f] != null:
			own[m] = m.shader
			m.shader = _old[f]
	return own


func _pic() -> Image:
	for i in 30:
		await RenderingServer.frame_post_draw  # новая краска собирается не сразу
	var im := T.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im


## [сколько процентов точек разошлось, сколько клеток в наибольшем пятне, средняя разница]. Клетка - в пятне, если разошлась половина её точек.
func _diff(a: Image, b: Image) -> Array:
	var x := a.get_data()
	var y := b.get_data()
	var w := a.get_width()
	var h := a.get_height()
	var wide := w / BLOCK
	var n := PackedInt32Array()
	n.resize((wide + 1) * (h / BLOCK + 1))
	var bad := 0
	var sum := 0
	for i in w * h:
		var o := i * 3
		sum += absi(x[o] - y[o]) + absi(x[o + 1] - y[o + 1]) + absi(x[o + 2] - y[o + 2])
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
	return [bad * 100.0 / (w * h), most, sum / 3.0 / (w * h)]
