extends RefCounted
## Съёмка со стороны: своя камера сама ищет, откуда предмет виден целиком, а игрок стоит за ней. Надписи и кнопки убраны.

var T: Node
var cam: Camera3D
var _a := 0.6  # с какой стороны снимали в прошлый раз


func _init(t: Node) -> void:
	T = t
	cam = Camera3D.new()
	cam.fov = 58.0
	cam.cull_mask = G.player.camera.cull_mask  # без предметов, что живут только в карте теней
	G.folk.add_child(cam)


## Встать так, чтобы между камерой и точкой ничего не было. far - расстояние.
func look(c: Vector3, far := 4.6) -> void:
	var best := Vector3.INF
	var bs := -1e9
	for h: float in [1.7, 2.6, 3.6]:
		for i in 24:
			var a := _a + i * TAU / 24.0
			var p := c + Vector3(cos(a), 0, sin(a)) * far + Vector3(0, h, 0)
			var low := G.world.top(p.x, p.z)
			if p.y < low + 0.5 or p.y < G.water.level(p) + 0.5:
				continue
			var free := 0
			for o: Vector3 in [Vector3(0, 0.3, 0), Vector3(0, 1.3, 0), Vector3(0.9, 0.6, 0), Vector3(-0.9, 0.6, 0), Vector3(0, 0.6, 0.9), Vector3(0, 0.6, -0.9)]:
				free += int(G.ray(c + o, p, G.SOLID | G.LAYER_VEHICLE | G.LAYER_BUILD).is_empty())
			var s := free * 1.0 - absf(wrapf(a - _a, -PI, PI)) * 0.5 - absf(h - 2.6) * 0.3
			if s > bs:
				bs = s
				best = p
	if best == Vector3.INF:
		best = c + Vector3(3, 3, 3)
	_a = atan2(best.z - c.z, best.x - c.x)
	cam.global_position = best
	cam.look_at(c + Vector3(0, 0.5, 0))
	cam.reset_physics_interpolation()
	cam.make_current()
	var P := G.player
	var back := (best - c) * Vector3(1, 0, 1)
	P.global_position = best + back.normalized() * 1.5
	P.reset_physics_interpolation()
	var d := c - P.global_position - Vector3(0, P._eye, 0)
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)


## Обряд от начала до конца: по несколько кадров на каждый шаг.
func rite(get_r: Callable, tag: String, limit: int) -> void:
	var P := G.player
	P.set_physics_process(false)
	G.hud.visible = false
	var last := ""
	var n := 0
	var end := Time.get_ticks_msec() + limit * 1000
	var told := [""]
	var tell := func(r: Farewell.Rite) -> void:
		var d := r as Burial.Deck
		if d and d._land and d._land.why != told[0]:
			told[0] = d._land.why
			print("  ждут: ", told[0], ", вопрос ", d.rec.get("ask", "-"), ", день %.2f" % G.sky.time)
	while Time.get_ticks_msec() < end:
		var r: Farewell.Rite = get_r.call()
		if r == null or r.stage == "left":
			break
		P.health = 100.0
		if r.stage in ["lie", "fetch", "rest", "aloft"] and r.stage == last and n >= 2 and (r.stage != "aloft" or n >= 5):
			# Ждать долго, а рисовать нечего: без картинки игра идёт куда быстрее.
			RenderingServer.render_loop_enabled = false
			Engine.time_scale = 4.0
			var was := last
			while Time.get_ticks_msec() < end:
				await T.get_tree().physics_frame
				r = get_r.call()
				if r == null or r.stage != was:
					break
				tell.call(r)
			Engine.time_scale = 1.0
			RenderingServer.render_loop_enabled = true
			continue
		var c := r._spot.origin if r.stage in ["lower", "fill", "cross", "stand"] and not r is Burial.Deck and not r is Shipmates else r.global_position
		look(c, 6.0 if r.stage in ["hoist", "embark", "rail", "word", "tip", "stow", "ride", "bridge"] else 4.6)
		if r.stage != last:
			last = r.stage
			n = 0
			print("ЭТАП ", tag, " ", last, " ", r.broke)
		await T.sec(0.7 if last in ["lay", "lower", "cross", "tip", "word", "sew", "hoist", "embark", "rail", "heave", "bridge"] else 1.6)
		r = get_r.call()
		if r and r.stage == last and n < (5 if last in ["hoist", "embark", "bridge", "tip", "aloft"] else 3):
			await T.shot("x_%s_%s_%d" % [tag, last, n])
			n += 1
	stop()


func stop() -> void:
	G.hud.visible = true
	G.player.camera.make_current()
	G.player.set_physics_process(true)
