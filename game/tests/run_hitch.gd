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
	var end := at + int(sec * 1e6)
	var next := at
	while Time.get_ticks_usec() < end:
		if every.is_valid() and Time.get_ticks_usec() > next:
			next += 500000
			every.call()
		await t.get_tree().process_frame
		var now := Time.get_ticks_usec()
		d.append((now - at) / 1000.0)
		at = now
	d.sort()
	print("%-10s кадров %d, средний %.1f мс, 95%% %.1f, худшие %.0f %.0f %.0f" % [what, d.size(), sec * 1000.0 / d.size(), d[int(d.size() * 0.95)], d[-1], d[-2], d[-3]])
