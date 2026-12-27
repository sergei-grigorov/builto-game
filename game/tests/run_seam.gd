extends RefCounted
## Границы подробности: насколько заметно, когда ближний вид сменяется дальним. Игрок идёт, а смотрим неподвижной камерой с места, откуда
## он вышел: всё, что изменилось между соседними шагами, - смена вида, а не ход. Нужна картинка (xvfb).
## Арг: f лес, g глазами игрока против солнца и по солнцу, h дома, s судно; k - ещё и кадры глазами игрока через границу. c - без картинки: на ходу каждое дерево нарисовано ровно одним видом.

const STEP := 1.0
const LOUD := 12  # на сколько из 255 должен сдвинуться цвет точки, чтобы глаз это поймал

var t: Node
var cam: Camera3D
var worst := {}


func run(tt: Node, seed_v: int) -> void:
	t = tt
	await t.begin(seed_v)
	G.opt.tips = false
	G.opt.quality = 1
	G.opt.grass = 1
	Options.apply()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.hud.visible = false
	G.player.hands.visible = false
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "f"
	if only.contains("c"):
		await _whole()
		return
	cam = Camera3D.new()
	cam.far = 4000.0
	t.add_child(cam)
	if only.contains("f"):
		await _forest(only.contains("k"))
	if only.contains("g"):
		await _series()
	if only.contains("h"):
		await _village(only.contains("k"))
	if only.contains("s"):
		await _ship(only.contains("k"))


## Идём через лес: ни одно дерево, куст или скала не должны ни пропасть между ступенями, ни остаться без картинки.
func _whole() -> void:
	var from := G.player.global_position
	var lost := 0
	var bare := 0
	var twice := 0
	var all := 0
	var most := 0
	for i in 24:
		_at(from + Vector3(1, 0, 0.6).normalized() * i * 3.0, Vector3.RIGHT)
		await t.sec(0.6)
		var F := G.flora
		var held := {}  # ступень -> где стоят
		for g: Vector3i in F._groups:
			for m: String in F._groups[g]:
				var b: PackedFloat32Array = F._groups[g][m].multimesh.buffer
				for q in range(0, b.size(), 12):
					var key := Vector3i(roundi(b[q + 3] * 50.0), g.y, roundi(b[q + 11] * 50.0))
					twice += 1 if held.has(key) else 0
					held[key] = m
		var far := {}
		for k: Vector2i in F._far:
			var mm: MultiMesh = F._far[k].multimesh
			var b: PackedFloat32Array = mm.buffer if mm else PackedFloat32Array()
			for q in range(0, b.size(), 16):
				far[Vector2i(roundi(b[q + 3] * 50.0), roundi(b[q + 11] * 50.0))] = true
		most = maxi(most, F._near.size())
		var p := G.player.global_position
		for k: Vector2i in F._near:
			for it: Dictionary in F._near[k].items:
				if F.chops.has(it.id) or F.planted.has(it.id):
					continue
				var d: Dictionary = FloraDefs.LIST[it.k]
				var n: String = F._kin(d, it)
				var e := Flora.reach_of(it.p.x, it.p.z, p)
				var edge := Flora._edge()
				var pic: bool = Scape.has(Flora.picture(n)) and d.t != "pick"
				var step: int = Flora.SMALL if not Flora._stepped(n) else 0 if e < Flora.BODY else 1 if e < Flora.FORM else Flora.LOW if pic else Flora.FADE
				if e > edge - 0.2:
					continue
				all += 1
				if not held.has(Vector3i(roundi(it.p.x * 50.0), step, roundi(it.p.z * 50.0))):
					lost += 1
					if lost < 6:
						print("    нет ", n, " ступень ", step, " в ", snappedf(e, 0.1), " м")
				if pic and Flora._stepped(n) and not G.folk.quarter.glades(it.p, 40.0).any(func(g: Vector2) -> bool: return absf(g.x - it.p.x) < 6.0 and absf(g.y - it.p.z) < 6.0) and not far.has(Vector2i(roundi(it.p.x * 50.0), roundi(it.p.z * 50.0))):
					bare += 1
					if bare < 6:
						print("    нет картинки: ", n)
	t.ok(all > 500 and lost == 0, "каждое растение стоит в своей ступени: проверено %d, пропало %d" % [all, lost])
	t.ok(twice == 0, "в одной ступени дважды не стоит: %d" % twice)
	t.ok(bare == 0, "у каждого дерева, куста и скалы есть картинка вдали: без неё %d" % bare)
	print("клеток с растениями не больше ", most)
	# Срубили - картинки вдали тоже нет.
	var seen := func(p: Vector3) -> bool:
		var k := Vector2i(floori(p.x / Flora.FAR), floori(p.z / Flora.FAR))
		if not G.flora._far.has(k) or G.flora.field._late:
			return false
		var b: PackedFloat32Array = G.flora.field.node.multimesh.buffer  # get_instance_transform без картинки всегда отвечает нулём
		for q in range(0, b.size(), 16):
			if Vector2(b[q + 3] - p.x, b[q + 11] - p.z).length() < 0.1:
				return true
		return false
	var tree := {}
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if tree.is_empty() and FloraDefs.LIST[it.k].t == "tree" and seen.call(it.p):
				tree = it
	t.ok(not tree.is_empty(), "у дерева есть картинка")
	if tree.is_empty():
		return
	G.flora.remove(tree, 0)
	t.ok(await t.till(func() -> bool: return not seen.call(tree.p), 8.0), "срубили - картинка вдали пропала")


## Лес погуще недалеко от начала.
func _forest(eyes: bool) -> void:
	await _walk("лес", _thick(), Vector3.RIGHT, 18, eyes)


func _thick() -> Vector3:
	var home := G.player.global_position
	var spot := home
	var best := 0
	for i in 60:
		var p: Vector3 = home + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (30.0 + i * 4.0)
		if G.world.height(p.x, p.z) < 1.5 or absf(G.world.height(p.x + 40.0, p.z) - G.world.height(p.x, p.z)) > 6.0:
			continue
		var n := 0
		for x in range(-1, 5):
			for z in range(-2, 3):
				for it: Dictionary in G.flora.items_of(Flora.cell(p) + Vector2i(x, z)):
					n += 1 if FloraDefs.LIST[it.k].t == "tree" else 0
		if n > best and n < 90:
			best = n
			spot = p
	print("лес: ", spot.snapped(Vector3.ONE), ", деревьев впереди ", best, ", биом ", G.world.biome(spot.x, spot.z))
	return Vector3(floorf(spot.x / 16.0) * 16.0 + 8.0, 0, floorf(spot.z / 16.0) * 16.0 + 8.0)


## Глазами игрока, шаг три с половиной метра: против солнца и по солнцу. Кадры двух версий сравнивают склейкой.
func _series() -> void:
	var from := _thick()
	var sun := G.sky.sun_from
	for s: String in ["a", "w"]:
		var dir := Vector3(sun.x, 0, sun.z).normalized() * (1.0 if s == "a" else -1.0)
		for i in 10:
			_at(from + dir * i * 3.5, dir)
			_still()
			await _calm()
			var im := await _frame()
			im.save_jpg("/tmp/shots/%sgo_%s_%d.jpg" % [OS.get_environment("SEAM"), s, i], 0.94)
			print("  %s %d: %d тыс. треугольников, %d вызовов" % [s, i, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


## К большому судну по воде.
func _ship(eyes: bool) -> void:
	var sea: Vector3 = load("res://tests/run_yard.gd").new()._sea()
	_at(sea + Vector3(0, 0, 20), Vector3.FORWARD)
	await t.sec(6.0)
	var s := Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.5), sea + Vector3(0, -1.6, 0)))
	await t.sec(5.0)
	s.freeze = true
	await _walk("судно", sea + Vector3(0, 0, 76.0), Vector3.FORWARD, 32, eyes, 2.0)


## К дому и мимо него: стены, кровля, окна.
func _village(eyes: bool) -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 1)[0]
	Ages.hurry(v)
	await t.put(v.p + Vector3(6, 1, 6))
	await t.sec(8.0)
	var far: Vector3 = v.fire
	var dir := Vector3(1, 0, 0.35).normalized()
	await _walk("деревня", far - dir * 56.0, dir, 36, eyes)


func _still() -> void:
	G.sky.wind = 0.0
	G.sky.time = 3.42
	for n: Node in [G.folk, G.fauna]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	for q: Node3D in G.folk.people + G.fauna.list:
		q.visible = false


func _at(p: Vector3, d: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = Vector3(p.x, maxf(G.world.top(p.x, p.z), 0.0) + 0.05, p.z)
	P.reset_physics_interpolation()
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = -0.04


func _calm() -> void:
	for i in 500:
		if G.terrain._want.is_empty() and G.terrain._running == 0 and G.flora._queue.is_empty() and G.flora._half.is_empty() and G.flora._plans.is_empty() and G.flora._far_wait.is_empty() and G.build._todo.is_empty() and G.build._slow.is_empty():
			break
		await t.get_tree().process_frame
	await t.sec(0.45)
	for i in 3:
		await t.get_tree().process_frame


func _frame() -> Image:
	await RenderingServer.frame_post_draw
	var im: Image = t.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im


func _walk(name: String, from: Vector3, dir: Vector3, steps: int, eyes: bool, step := STEP) -> void:
	_at(from, dir)
	await t.sec(5.0)
	_still()
	await _calm()
	var P := G.player
	cam.global_transform = P.camera.global_transform
	cam.fov = P.camera.fov
	cam.cull_mask = P.camera.cull_mask  # то, что рисует только тени, игроку не видно
	cam.make_current()
	G.sky._dome.visible = false
	var was: Image = null
	var top := [0.0, 0.0, 0, 0.0]
	var sum := 0.0
	for i in steps:
		_at(from + dir * i * step, dir)
		P.visible = false
		_still()
		await _calm()
		var im := await _frame()
		im.save_jpg("/tmp/shots/" + OS.get_environment("SEAM") + "seam_%s_%02d.jpg" % [{"лес": "f", "деревня": "h", "судно": "s"}[name], i], 0.92)
		if was != null:
			var d := _differ(was, im)
			sum += d[0]
			if d[0] > top[0]:
				top = [d[0], d[1], i, d[2]]
			print("  %s, шаг %2d: сменилось %.2f%% кадра, в среднем на %.0f, ярче на %+.1f; %d тыс. треугольников, %d вызовов" % [name, i, d[0], d[2], d[1], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		was = im
	worst[name] = top
	print("%s: самый заметный шаг %d - %.2f%% кадра, ярче на %+.1f; всего за путь %.1f%%" % [name, top[2], top[0], top[1], sum])
	G.sky._dome.visible = true
	P.camera.make_current()
	if eyes:
		# То же глазами игрока: шесть кадров через границу.
		var mid := from + dir * (float(top[2]) - 0.5) * step
		for i in 6:
			_at(mid + dir * (i - 2.5) * 3.0, dir)
			_still()
			await _calm()
			await t.shot(OS.get_environment("SEAM") + "seamk_%s_%d" % [{"лес": "f", "деревня": "h", "судно": "s"}[name], i])


## Сколько точек сменило цвет, в процентах, насколько они в среднем стали ярче и какова сама разница.
static func _differ(a: Image, b: Image) -> Array:
	var x := a.get_data()
	var y := b.get_data()
	var n := 0
	var up := 0.0
	var far := 0.0
	var all := x.size() / 3
	for i in range(0, x.size(), 3):
		var r := y[i] - x[i]
		var g := y[i + 1] - x[i + 1]
		var c := y[i + 2] - x[i + 2]
		var m := maxi(maxi(absi(r), absi(g)), absi(c))
		if m > LOUD:
			n += 1
			up += r * 0.3 + g * 0.59 + c * 0.11
			far += m
	return [100.0 * n / all, up / maxi(n, 1), far / maxi(n, 1)]
