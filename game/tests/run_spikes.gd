extends RefCounted
## Рывки: идём по миру и смотрим, какая часть игры и когда заняла процессор дольше всего. Мерить без отрисовки (--headless).


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var v: Dictionary = G.folk.around(G.player.global_position, 2)[0]
	var from := G.player.global_position
	await walk(t, from, v.p + ((v.p as Vector3) - from).normalized() * 160.0)


## Засекает, сколько процессора съели шаг физики и обычная часть кадра у всех узлов: стоит в очереди последним.
class Tail:
	extends Node
	var from := 0
	var nodes := 0.0  # худший шаг физики: узлы
	var engine := 0.0  # он же: сам движок и отложенные вызовы
	var rest := 0.0  # обычная часть у узлов, которых нет в списке
	var after := 0.0  # отложенные вызовы и картинка после неё
	var _kind := 0

	var lone := 0  # без экрана главный поток лепит и за рабочих, см. Mill._step: это не кадр игры

	func since() -> float:
		var other := Mill.lone - lone
		lone = Mill.lone
		return maxf(0.0, float(BuiltoStructure.cpu_time() - from - other))

	func begin() -> void:
		close()
		_kind = 1
		lone = Mill.lone
		from = BuiltoStructure.cpu_time()

	func _physics_process(_dt: float) -> void:
		if _kind == 1:
			nodes = maxf(nodes, since())
			_kind = 2
			from = BuiltoStructure.cpu_time()

	func close() -> void:
		if _kind == 2:
			engine = maxf(engine, since())
		elif _kind == 4:
			after = since()
		_kind = 0

	func open() -> void:
		_kind = 3
		from = BuiltoStructure.cpu_time()

	func _process(_dt: float) -> void:
		if _kind == 3:
			rest = since()
			_kind = 4
			from = BuiltoStructure.cpu_time()


## Пройти от одного места до другого и замерить каждую часть игры на каждом кадре. Возвращает долгие кадры.
func walk(t: Node, from: Vector3, to: Vector3) -> Array:
	Engine.max_fps = 60
	var P := G.player
	P.set_physics_process(false)
	var parts: Array[Node] = []
	for n: Node in [G.game, G.terrain, G.water, G.flora, G.build, G.folk, G.fauna, G.fires, G.sky, G.hud, G.loose, G.snd]:
		for q: Node in [n] + n.get_children():
			if q.get_script() != null and q.has_method("_process") and q.is_processing() and not q in parts:
				parts.append(q)
	for q in parts:
		q.set_process(false)
	var way := from.distance_to(to)
	var pipes := _pipes()
	var seen := pipes
	var since := Time.get_ticks_usec()
	Laps.on = true
	var sum := {}
	var worst := {}
	var slow := []
	var calls := {}  # узел -> его долгие вызовы
	var n := 0
	var at := 0.0
	var tail := Tail.new()
	tail.process_priority = 100000
	tail.process_physics_priority = 100000
	t.add_child(tail)
	t.get_tree().physics_frame.connect(tail.begin)
	var dbg := EngineDebugger.is_active()  # ключ -d: ещё и функции, см. run_load
	if dbg:
		print("@@ проход")
		EngineDebugger.profiler_enable("scripts", true)
	while at < way:
		tail.nodes = 0.0
		tail.engine = 0.0
		tail.open()
		await t.get_tree().process_frame
		tail.close()
		var dt := 1.0 / 60.0
		at += 7.0 * dt
		var p := from.lerp(to, at / way)
		p.y = maxf(G.world.surface(p.x, p.z, 200.0), 0.5) + 0.3
		P.global_position = p
		P.yaw = atan2(-(to.x - from.x), -(to.z - from.z)) + sin(at * 0.05) * 0.6
		var all := 0.0
		var top := ""
		var tm := 0.0
		for q: Array in [["узлы, физика", tail.nodes], ["движок, физика", tail.engine], ["узлы, кадр", tail.rest], ["после кадра", tail.after]]:
			sum[q[0]] = float(sum.get(q[0], 0.0)) + float(q[1])
			worst[q[0]] = maxf(float(worst.get(q[0], 0.0)), q[1])
			all += float(q[1])
			if float(q[1]) > tm:
				tm = q[1]
				top = q[0]
		for q in parts:
			if not is_instance_valid(q):
				continue
			var a := BuiltoStructure.cpu_time()
			q.call("_process", dt)
			var us := BuiltoStructure.cpu_time() - a
			var k: String = (q.get_script() as Script).resource_path.get_file()
			var laps := Laps.take()
			if us > 1500:
				# Долгий вызов: из чего он, по засечкам.
				var by: Dictionary = laps[0]
				var names := by.keys()
				names.sort_custom(func(x: StringName, y: StringName) -> bool: return by[x] > by[y])
				(calls.get_or_add(k, []) as Array).append([us, int(at), ", ".join(names.slice(0, 9).map(func(x: StringName) -> String: return "%s %.1f" % [x, by[x] / 1000.0])), laps[1]])
			sum[k] = float(sum.get(k, 0.0)) + us
			worst[k] = maxf(float(worst.get(k, 0.0)), us)
			all += us
			if us > tm:
				tm = us
				top = k
		n += 1
		var got := _pipes()
		var took := Laps.take()
		var made: Dictionary = took[1]
		if tail.rest > 2500.0:
			var by: Dictionary = took[0]
			var names := by.keys()
			names.sort_custom(func(x: StringName, y: StringName) -> bool: return by[x] > by[y])
			(calls.get_or_add("узлы, кадр", []) as Array).append([tail.rest, int(at), ", ".join(names.slice(0, 9).map(func(x: StringName) -> String: return "%s %.1f" % [x, by[x] / 1000.0])), made])
		if got != seen:
			print("  краски на %d м (сетка, поверхность, при рисовании, уточнение): %s, кадр %.0f мс, вставлено %s" % [int(at), range(4).map(func(i: int) -> int: return got[i] - seen[i]), (Time.get_ticks_usec() - since) / 1000.0, made])
			seen = got
		since = Time.get_ticks_usec()
		if n % 400 == 0:
			print("  ", n, " кадров, ", int(at), " из ", int(way), " м, ", Time.get_ticks_msec())
		if all > 4000.0:
			slow.append([all, top, tm, int(at)])
	if dbg:
		EngineDebugger.profiler_enable("scripts", false)
		print("@@ конец")
	t.get_tree().physics_frame.disconnect(tail.begin)
	tail.queue_free()
	Laps.on = false
	print("красок собрано за проход (сетка, поверхность, при рисовании, уточнение): ", range(4).map(func(i: int) -> int: return _pipes()[i] - pipes[i]), ", до него ", pipes)
	print("кадров %d, дольше 4 мс: %d, дольше 8 мс: %d, дольше 16 мс: %d, дольше 25 мс: %d" % ([n, slow.size()] + [8000.0, 16000.0, 25000.0].map(func(e: float) -> int: return slow.filter(func(q: Array) -> bool: return q[0] > e).size())))
	var keys := sum.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return worst[a] > worst[b])
	for k: String in keys.slice(0, 14):
		print("    %-18s в среднем %6.0f мкс, худший %7.0f мкс" % [k, sum[k] / n, worst[k]])
	slow.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for q: Array in slow.slice(0, 25):
		print("    %6.0f мкс: %s %.0f, на %d м" % q)
	for k: String in calls:
		var list: Array = calls[k]
		list.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
		print("ДОЛГИЕ ВЫЗОВЫ ", k, ": ", list.size())
		for q: Array in list.slice(0, 12):
			print("      %.1f мс на %d м: %s; вставлено %s" % [q[0] / 1000.0, q[1], q[2], q[3]])
	t.ok(true, "замер")
	for q in parts:
		if is_instance_valid(q):
			q.set_process(true)
	P.set_physics_process(true)
	return slow


## Сколько раз видеочип собирал краски. При рисовании - это и есть замерший кадр. Нужна картинка (xvfb).
static func _pipes() -> Array:
	return [Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION].map(func(m: int) -> int: return int(Performance.get_monitor(m)))
