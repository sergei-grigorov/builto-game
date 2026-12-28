extends RefCounted
## Отдельный поток отрисовки. Ключ --render-thread separate или safe стоит до --path, сцены одни и те же, числа сравниваем.
## f - лес, v - деревня, c - город, s - судно в море, d - копка, z - окно меняет размер и сворачивается, w - запись, выход и загрузка
## трижды подряд; t - ловушка: сорок секунд сетки рождаются и гаснут в рабочих потоках, пока главный спорит за них с отрисовкой;
## o - та же ловушка по-старому, через общий пул движка: с отдельным потоком отрисовки обязана зависнуть, нужна, чтобы проверить
## саму ловушку; g - общие таблицы: полторы минуты рабочие потоки лепят дома, суда и лодки, а главный зовёт те же функции, меняет язык,
## листает карту и каталог верфи и бежит по городу. Везде: сколько главный поток считал сам и сколько ждал отрисовку.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	print("    поток отрисовки: ", "отдельный" if Options.apart() else "общий", ", ядер ", OS.get_processor_count())
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "fvsdzw"
	Mill.tally = {}
	if not only.contains("w") or only.length() > 1:
		await t.begin(seed_v)
		_light()
		G.opt.tips = false
		G.sky.set_weather("clear", 90.0)
		G.sky.time = 3.42
	for k: String in only:
		print("--- ", k)
		if k == "w":
			await _w(seed_v)
		else:
			await call("_" + k)
		_tally()
	_calm()


## Что считали рабочие потоки, тяжёлое первым: где заказали, сколько раз, сколько всего, самое долгое и сколько ждало в котле.
func _tally() -> void:
	var t: Dictionary = Mill.tally
	Mill.tally = {}
	var all := t.keys()
	all.sort_custom(func(a: String, b: String) -> bool: return t[a][1] > t[b][1])
	for k: String in all.slice(0, 25):
		print("      дела %-22s %4d раз, %7.0f мс, самое долгое %6.0f, ждало до %6.0f" % [k, t[k][0], t[k][1] / 1000.0, t[k][2] / 1000.0, t[k][3] / 1000.0])


func _light() -> void:
	Engine.max_fps = 0
	Engine.max_physics_steps_per_frame = 3
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Lens.share = 0.35  # видеочипа нет, рисует процессор: чем меньше точек, тем ближе к телефону
	Lens.fit()
	Lens.fit()
	G.sky._shade.setup(false, 512)


## Ни множества, ни надписи движок не сглаживает: при отдельном потоке отрисовки он делал бы это из чужого потока.
func _calm() -> void:
	var bad := {}
	var n := 0
	for q: Node in T.get_tree().root.find_children("*", "", true, false):
		if q is MultiMeshInstance3D or q is CanvasItem:
			n += 1
			if q.is_physics_interpolated():
				bad[str(q.get_path()).left(120)] = true
	T.ok(n > 20 and bad.is_empty(), "движение не сглаживается: %d множеств и надписей, забытых %d %s" % [n, bad.size(), bad.keys().slice(0, 6)])


func _cost(what: String, time := 8.0) -> void:
	var c := Clock.new()
	T.add_child(c)
	await T.sec(time)
	c.queue_free()
	var k := float(maxi(1, c.n))
	print("    %-22s кадр %.1f мс, худший %.0f; главный считал %.1f (физика %.1f), ждал отрисовку %.1f; кадров %d" % [what, c.all / k, c.worst, (c.work + c.phys) / k, c.phys / k, c.wait / k, c.n])


func _f() -> void:
	await T.sec(4.0)
	await _cost("лес")


func _v() -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	await T.put(v.p + Vector3(5, 1.0, 5))
	await T.sec(15.0)
	await _cost("деревня, людей %d" % G.folk.people.size())
	G.player.stick = Vector2(0, -1)
	G.player.want_run = true
	await _cost("бег по деревне")
	G.player.stick = Vector2.ZERO
	T.ok(G.folk.people.size() > 0, "деревня живёт")
	await T.shot("split_v")


func _c() -> void:
	var F := G.folk
	F.era = {"brick": true, "iron": true, "tiles": true, "ship": true, "hull1": true, "hull2": true, "hull3": true}
	var w: Dictionary = {}
	for q in F.around(G.player.global_position, 6):
		if w.is_empty() and q.style in ["wood", "stone"] and F._shore(q) and Harbor.water(q, 16.0) > 1.4 and not Port.site(F._shore_xf(q), F._port_side(q)).is_empty():
			w = q
	T.ok(not w.is_empty(), "место для города: %s" % w.get("name", "-"))
	Ages.hurry(w)
	await T.put(w.p + Vector3(5, 1.0, 5))
	await T.sec(6.0)
	(w.queue as Array).clear()
	w.town = true
	w.city = true
	w.pop = 24
	w.asked_lots = 0
	for k: String in ["masonry", "lots", "streets", "acres"]:
		w.erase(k)
	F._leave(w)
	if F.quarter.towns.has(w.id):
		for i: int in F.quarter.towns[w.id].real.keys():
			F.quarter._fold(F.quarter.towns[w.id], i, true)
		F.quarter.towns[w.id].node.queue_free()
		F.quarter.towns.erase(w.id)
	await T.till(func() -> bool: return w.has("lots") and not (w.lots as Array).is_empty(), 80.0)
	await T.sec(25.0)
	await _cost("город, домов %d" % (w.get("lots", []) as Array).size())
	await T.shot("split_c")


func _s() -> void:
	var sea: Vector3 = load("res://tests/run_yard.gd").new()._sea()
	G.player.global_position = sea + Vector3(0, 8, 24)
	await T.sec(4.0)
	var v := Shipwright.spawn("ketch", Transform3D(Basis(Vector3.UP, 0.5), sea - Vector3(0, float(Shipwright.PLANS["ketch"].k) * 0.13, 0)))
	await T.sec(8.0)
	await T.put(v.global_transform * Vector3(0, 4.0, 0))
	await T.sec(4.0)
	await _cost("судно в море")
	T.ok(is_instance_valid(v) and v.global_basis.y.y > 0.9, "судно на плаву")
	await T.shot("split_s")


func _d() -> void:
	var p := G.player.global_position
	var c := Clock.new()
	T.add_child(c)
	for i in 24:
		G.terrain.dig(p + Vector3(sin(i * 0.7) * 6.0, -0.5, cos(i * 0.7) * 6.0), 1.4, 0.6)
		await T.sec(0.25)
	c.queue_free()
	print("    копка                  кадр %.1f мс, худший %.0f; ждал отрисовку %.1f" % [c.all / maxi(1, c.n), c.worst, c.wait / maxi(1, c.n)])
	T.ok(c.n > 5, "копка прошла")
	await T.shot("split_d")


func _z() -> void:
	var was := DisplayServer.window_get_size()
	for s: Vector2i in [Vector2i(1200, 600), Vector2i(1600, 720), Vector2i(900, 700), was]:
		DisplayServer.window_set_size(s)
		await T.sec(0.4)
		T.get_tree().root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		T.get_tree().root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		await T.sec(0.4)
	if DisplayServer.get_name() == "headless":
		print("    без экрана окна нет: смену размера проверяет только прогон с отрисовкой")
	else:
		T.ok(DisplayServer.window_get_size().x > 0, "окно пережило смену размера")
	await _cost("после смены размера", 3.0)


func _t() -> void:
	await _trap(func(fn: Callable) -> void: G.job(fn))


func _g() -> void:
	await _c()
	Baked.live = true  # готовое не берём: лепить должны потоки
	var keys := []
	for id: String in Houses.BOOK:
		keys.append(Houses.key_of(id, keys.size() % 4))
	for k: String in Publics.T:
		keys.append(Publics.key_of(k, ["wood", "stone", "adobe"][keys.size() % 3]))
	var ships := Kinds.LIST.keys().filter(func(k: String) -> bool: return Kinds.size(k).x < 20.0).map(func(k: String) -> String: return Traders.MARK + k)
	var tags := ["rail_turned", "rail_slat", "rail_cross", "rail_plain", "fence", "wattle"]
	var tables: Array[Dictionary] = [Quarter._arrays, Quarter._mesh, Quarter._leaves, Ruins._kept, Rig._meshes, Stock._meshes, Props._all, Ores._lumps, Traders._line, G._once]
	var done := [0, 0]
	var lock := Mutex.new()
	var made := func(i: int) -> int:  # под тем же замком, под которым пишут потоки
		lock.lock()
		var n: int = done[i]
		lock.unlock()
		return n
	var tell := func(i: int) -> void:
		lock.lock()
		done[i] += 1
		lock.unlock()
	var sent := [0, 0]
	var chart := MapView.new()
	chart.size = Vector2(600, 400)
	G.hud.add_child(chart)
	var from := Time.get_ticks_msec()
	var frames := 0
	var kept := Lang.code
	var things := ["pallet", "slipway", "nest", "crate", "bale", "hook", "hatchnet"]
	G.player.want_run = true
	while Time.get_ticks_msec() - from < 90000:
		frames += 1
		var a: String = keys[frames * 7 % keys.size()]
		var plan: String = ships[frames * 5 % ships.size()]
		var tag := "%s:%d" % [tags[frames % tags.size()], 4 + frames % 40]
		if sent[0] - int(made.call(0)) < 6:
			sent[0] += 1
			G.job(func() -> void:
				var list := Quarter.pieces(a)
				Quarter.bake(list)
				Quarter.shell(a, list)
				Ruins.pieces(a[0] + "~1" + a.substr(1))
				tell.call(0))
			G.rush(func() -> void:
				Trims.ready(tag)
				Skiff.warm()
				Quarter.pieces(a, frames % 12))
		if sent[1] - int(made.call(1)) < 2:
			sent[1] += 1
			G.job(func() -> void:
				var v := Vehicle.new()
				var later := v.assemble(Traders.parts(plan), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
				Traders.sit(plan, v)
				Shaped.prepare(v)
				later.clear()
				v.free()
				tell.call(1), true)
		# А в это время то же самое из кадра.
		for id: String in ["plank", "log", "ashlar", "brick", "roof_tiles"]:
			var d: Dictionary = Items.get_def(id)
			if d.has("part") and G.has_mesh(d.part.mesh):
				Paint.over(Color.BROWN, G.mesh(d.part.mesh), d.part.mesh)
				Quarter._prime(G.mesh(d.part.mesh), id)
		Trims.ready(tag)
		Props.mesh(things[frames % things.size()])
		Props.brush("%06x" % (frames * 7919 % 0xffffff))
		Rig._mesh_of(["spar", "tube", "furl", "square", "gaff", "slant"][frames % 6])
		Ores.lump(["coal", "ore_iron", "ore_copper", "ore_tin"][frames % 4])
		Traders.line(plan)
		Quarter.cooked(a)
		Squad.boat_far()
		Skiff._floats()
		G.mat("solid")
		if frames % 60 == 0:
			Lang.pick(["de", "fr", "ja", "ru"][frames / 60 % 4])
		if frames % 40 == 0:
			G._guard.lock()  # забываем вылепленное, чтобы таблицы всё время пополнялись
			var gone: Array = tables.map(func(t: Dictionary) -> Array: return t.values())
			for t in tables:
				t.clear()
			G._guard.unlock()
			gone.clear()
		if frames % 25 == 0:
			chart._c += Vector2(900.0, 700.0)
			chart.queue_redraw()
		if frames % 90 == 30:
			ShipView.cook(Kinds.order(plan.trim_prefix(Traders.MARK)))
		G.player.stick = Vector2(sin(frames * 0.01), -1)
		await T.get_tree().process_frame
	G.player.stick = Vector2.ZERO
	Lang.pick(kept)
	chart.queue_free()
	await T.till(func() -> bool: return int(made.call(0)) == sent[0] and int(made.call(1)) == sent[1], 60.0)
	Baked.live = false
	T.ok(frames > 30 and int(made.call(0)) == sent[0] and int(made.call(1)) == sent[1] and int(made.call(0)) > 3 and int(made.call(1)) > 1, "общие таблицы: кадров %d, домов %s, судов %s" % [frames, "%d из %d" % [done[0], sent[0]], "%d из %d" % [done[1], sent[1]]])


func _o() -> void:
	var tasks: Array[int] = []
	await _trap(func(fn: Callable) -> void:
		for i in range(tasks.size() - 1, -1, -1):
			if WorkerThreadPool.is_task_completed(tasks[i]):
				WorkerThreadPool.wait_for_task_completion(tasks[i])
				tasks.remove_at(i)
		tasks.append(WorkerThreadPool.add_task(fn)))


static func _piece(k: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 60:
		st.set_normal(Vector3.UP)
		st.set_color(Color.WHITE)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(Vector3(sin(i * k), i % 3, cos(i * k)))
	return st.commit()


func _trap(give: Callable) -> void:
	if DisplayServer.get_name() == "headless":
		T.ok(false, "ловушке нужен экран: запасной рисовальщик движка падает от сеток из разных потоков")
		return
	var done := [0]
	var lock := Mutex.new()
	var made := func() -> int:  # под тем же замком, под которым пишут потоки
		lock.lock()
		var n: int = done[0]
		lock.unlock()
		return n
	var pic := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(pic)
	var root := Node3D.new()
	T.game.add_child(root)
	var word := Kit.label("", 18 + 6 * (randi() % 4), Kit.IV)
	G.hud.add_child(word)
	var sent := 0
	var frames := 0
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 40000:
		frames += 1
		for j in 6:
			if sent - int(made.call()) > 200:
				break
			sent += 1
			# Сетка из главного потока, последняя ссылка на которую живёт только в деле, и ещё одна, рождённая в самом деле.
			var held := [_piece(frames * 0.1 + j), _piece(j + 0.3)]
			give.call(func() -> void:
				var own := _piece(held.size() + 0.7)
				var back := own.surface_get_arrays(0) if j == 0 else []  # ответ видеосервера рабочему потоку
				lock.lock()
				done[0] += 1 if back.size() >= 0 else 0
				lock.unlock())
		G.rush(func() -> void: _piece(0.2))
		var n := MeshInstance3D.new()
		n.mesh = _piece(frames * 0.01)
		n.material_override = G.mat("solid")
		root.add_child(n)
		n.position = G.player.global_position + Vector3(sin(frames), 1.0, cos(frames)) * 4.0
		if root.get_child_count() > 30:
			root.get_child(0).free()
		word.text = String.chr(0x4E00 + frames * 7 % 3000) + String.chr(0x430 + frames % 32) + str(frames)  # новая буква каждый кадр
		pic.set_pixel(frames % 256, 7, Color.RED)
		tex.update(pic.duplicate())
		if frames % 20 == 0:
			G.terrain.dig(G.player.global_position + Vector3(sin(frames) * 8.0, -0.4, cos(frames) * 8.0), 1.0, 0.4)
		await T.get_tree().process_frame
	await T.till(func() -> bool: return int(made.call()) == sent, 20.0)
	root.queue_free()
	word.queue_free()
	T.ok(frames > 30 and int(made.call()) == sent, "ловушка: кадров %d, дел отдано %d, вернулось %d" % [frames, sent, made.call()])


func _w(seed_v: int) -> void:
	var dir := Saver.create("Проверка", seed_v)
	for i in 3:
		if is_instance_valid(T.game):
			T.P = null
			await T.game.dispose()
			await T.sec(0.3)
		await T.begin(seed_v, dir)
		_light()
		await T.sec(4.0)
		var at := G.player.global_position
		G.terrain.dig(at + Vector3(4, -0.3, 0), 1.2, 0.5)
		await T.sec(1.0)
		G.saver.save()
		G.saver.shot()
		T.ok(FileAccess.file_exists(G.saver.path + "/world.bin"), "записано, заход %d" % (i + 1))
	Saver.erase(dir)
	G.saver.path = ""


## Часы кадра: стоят последними среди расчётов. Всё от конца расчётов до начала отрисовки главный ждёт прошлый кадр; при общем потоке
## сама отрисовка тоже идёт на нём.
class Clock extends Node:
	var n := 0
	var all := 0.0
	var work := 0.0
	var phys := 0.0
	var wait := 0.0
	var worst := 0.0
	var _last := 0
	var _from := 0
	var _end := 0
	var _step := 0

	func _ready() -> void:
		process_priority = 200000
		process_physics_priority = 200000
		get_tree().physics_frame.connect(_stepped)
		get_tree().process_frame.connect(_begun)

	func _stepped() -> void:
		if _step == 0:
			_step = Time.get_ticks_usec()

	func _begun() -> void:
		var now := Time.get_ticks_usec()
		var first := _step if _step > 0 else now
		if _last > 0:
			var ms := (first - _last) / 1000.0
			n += 1
			all += ms
			worst = maxf(worst, ms)
			wait += (first - _end) / 1000.0  # от конца расчётов до первого дела следующего кадра
		_last = first
		phys += (now - first) / 1000.0
		_from = now
		_step = 0

	func _process(_dt: float) -> void:
		_end = Time.get_ticks_usec()
		work += (_end - _from) / 1000.0
