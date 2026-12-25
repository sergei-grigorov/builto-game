extends RefCounted
## Границы подробности: насколько заметно, когда ближний вид сменяется дальним. Игрок идёт, а смотрим неподвижной камерой с места, откуда
## он вышел: всё, что изменилось между соседними шагами, - смена вида, а не ход. Нужна картинка (xvfb).
## Арг: f лес, h дома, s судно, p люди; k - ещё и кадры глазами игрока через границу.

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
	cam = Camera3D.new()
	cam.far = 4000.0
	t.add_child(cam)
	if only.contains("f"):
		await _forest(only.contains("k"))
	if only.contains("h"):
		await _village(only.contains("k"))


## Лес погуще недалеко от начала.
func _forest(eyes: bool) -> void:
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
	var from := Vector3(floorf(spot.x / 16.0) * 16.0 + 8.0, 0, floorf(spot.z / 16.0) * 16.0 + 8.0)
	await _walk("лес", from, Vector3.RIGHT, 18, eyes)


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
		if G.terrain._want.is_empty() and G.terrain._running == 0 and G.flora._queue.is_empty() and G.flora._half.is_empty() and G.flora._far_wait.is_empty() and G.build._todo.is_empty() and G.build._slow.is_empty():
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


func _walk(name: String, from: Vector3, dir: Vector3, steps: int, eyes: bool) -> void:
	_at(from, dir)
	await t.sec(5.0)
	_still()
	await _calm()
	var P := G.player
	cam.global_transform = P.camera.global_transform
	cam.fov = P.camera.fov
	cam.make_current()
	G.sky._dome.visible = false
	var was: Image = null
	var top := [0.0, 0.0, 0, 0.0]
	var sum := 0.0
	for i in steps:
		_at(from + dir * i * STEP, dir)
		_still()
		await _calm()
		var im := await _frame()
		im.save_jpg("/tmp/shots/seam_%s_%02d.jpg" % [{"лес": "f", "деревня": "h"}[name], i], 0.92)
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
		var mid := from + dir * (float(top[2]) - 0.5) * STEP
		for i in 6:
			_at(mid + dir * (i - 2.5) * 3.0, dir)
			_still()
			await _calm()
			await t.shot("seamk_%s_%d" % [{"лес": "f", "деревня": "h"}[name], i])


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
