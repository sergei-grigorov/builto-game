extends RefCounted
## Рывки: самые долгие кадры, пока стоим, копаем, бежим и сидим у костра. Мерить на настоящем или
## виртуальном видеочипе (tests/shader_cost.gd), программная отрисовка всё смажет.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	var o := P.global_position
	await t.sec(3.0)
	await _m(t, "стоим", 4.0, Callable())
	var n := [0]
	await _m(t, "копаем", 8.0, func() -> void:
		var a: float = n[0] * 0.45
		var p: Vector3 = o + Vector3(cos(a) * 2.2, 0, sin(a) * 2.2)
		p.y = G.world.surface(p.x, p.z, p.y + 3.0)
		G.terrain.dig(p, 0.75, 0.5)
		n[0] += 1)
	await _m(t, "насыпаем", 5.0, func() -> void: G.terrain.pour(o + Vector3(3.0, 1.0, 1.0), 0.12, 2))
	await t.put(t.ground(o.x + 6, o.z + 6) + Vector3(0, 0.4, 0))
	await _m(t, "костёр", 3.0, func() -> void:
		if G.fires.get_child_count() < 3:
			var f := G.fires.make(t.ground(o.x + 7, o.z + 7), "pile")
			f.fuel = 300.0
			f.ignite())
	P.stick = Vector2(0, -1)
	P.want_run = true
	await _m(t, "бежим", 9.0, Callable())
	P.stick = Vector2.ZERO
	t.ok(true, "рывки сняты")


func _m(t: Node, what: String, sec: float, every: Callable) -> void:
	var d: Array[float] = []
	var at := Time.get_ticks_usec()
	var own: Array[float] = []
	var slow := []
	var lone := Mill.lone
	var was := BuiltoStructure.cpu_time()
	var end := at + int(sec * 1e6)
	var next := at
	while Time.get_ticks_usec() < end:
		if every.is_valid() and Time.get_ticks_usec() > next:
			next += 500000
			every.call()
		await t.get_tree().process_frame
		var now := Time.get_ticks_usec()
		# Без экрана главный поток лепит и за рабочих, до 12 мс за кадр: на телефоне этого в кадре нет.
		var other := (Mill.lone - lone) / 1000.0
		lone = Mill.lone
		var cpu := (BuiltoStructure.cpu_time() - was) / 1000.0 - other
		was = BuiltoStructure.cpu_time()
		own.append(cpu)
		if cpu > 6.0:
			slow.append([cpu, own.size(), other, G.terrain._running, G.terrain._after.size(), G.flora._plans.size(), G.loose.get_child_count()])
		d.append((now - at) / 1000.0 - other)
		at = now
	d.sort()
	own.sort()
	slow.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for q: Array in slow.slice(0, 4):
		print("    долгий кадр %s: %.1f мс, %d-й; за рабочих ещё %.1f; земля в работе %d, дел после копки %d, лес считают %d, вещей %d" % ([what] + q))
	print("%-10s сам главный поток: средний %.1f, 95%% %.1f, худшие %.1f %.1f %.1f" % [what, own.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / own.size(), own[int(own.size() * 0.95)], own[-1], own[-2], own[-3]])
	print("%-10s кадров %d, средний %.1f мс, 95%% %.1f, худшие %.0f %.0f %.0f" % [what, d.size(), sec * 1000.0 / d.size(), d[int(d.size() * 0.95)], d[-1], d[-2], d[-3]])
