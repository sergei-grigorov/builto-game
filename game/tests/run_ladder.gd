extends RefCounted
## Верёвочный трап своего судна: по приказу его спускает и поднимает матрос (o), сам игрок делает это кнопкой у борта (p), сам собой он
## не двигается, на ходу его не спускают, в записи остаётся (s).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ops"
	var P := G.player
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 9, 22)
	await t.sec(3.0)
	var v := Whole.spawn(Kinds.order("warbrig" if only.contains("o") else "brig"), Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.2, 0)))
	v.moored = true
	await t.sec(6.0)
	P.set_physics_process(true)
	P.global_position = v.global_transform * Mate.on_deck(v, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0)
	await t.sec(2.0)
	var low := func() -> bool: return v.side_ladder != null and not v.side_ladder.pieces.is_empty() and v.side_ladder._job == "" and v.side_ladder._lines.is_empty()
	var off := func() -> bool: return v.side_ladder == null or v.side_ladder.pieces.is_empty()
	t.ok(off.call(), "сам трап не спущен")
	if only.contains("o"):
		var crew: Squad = G.folk.fleet.crews()[0] if not G.folk.fleet.crews().is_empty() else G.folk.fleet.lead()
		t.ok(SideLadder.order(v, true) != "" and not v.trap, "без людей приказ не исполнить")
		load("res://tests/run_orders.gd").new()._hire(crew, G.folk.around(P.global_position, 6)[0], 7)
		crew.vessel = v
		await t.sec(4.0)
		print("    ", crew.command("ladder"), " людей ", Weigh.crew(v).size())
		t.ok(v.trap, "приказ принят")
		var from := Time.get_ticks_msec()
		await t.till(low, 60.0)
		t.ok(low.call(), "матросы спустили трап: %d, за %d с" % [v.side_ladder.pieces.size(), (Time.get_ticks_msec() - from) / 1000])
		await t.sec(8.0)
		t.ok(low.call(), "висит, пока не прикажут")
		print("    ", crew.command("ladder"))
		await t.till(off, 60.0)
		t.ok(off.call(), "матросы подняли")
		if Falls.davits(v).is_empty():
			t.ok(false, "шлюпбалок нет")
		else:
			var m := Falls.pick(v, false)
			print("    ", crew.command("boat_down"))
			await t.till(func() -> bool: return v.falls.is_empty(), 90.0)
			await t.sec(1.0)
			var b := m._near_boat()
			t.ok(b != null and b.stowed == null, "шлюпка на воде: %s" % (b.stowed if b else "нет"))
			print("    ", crew.command("boat_up"))
			await t.till(func() -> bool: return v.falls.is_empty(), 90.0)
			t.ok(m._boat != null and m.k() < 0.02, "шлюпка снова на палубе")
		crew.mates.clear()
		await t.sec(1.0)
	if only.contains("p"):
		var side: float = 1.0
		var got := false
		for z: float in [0.6, 0.0, 1.4, 2.4, -1.0, -2.0, 3.4]:
			for s: float in [1.0, -1.0]:
				if got:
					continue
				side = s
				P.global_position = v.global_transform * Mate.on_deck(v, Vector3((v.side_ladder._half(z) - 0.55) * s, 0, z)) + Vector3(0, 0.2, 0)
				P.look_toward(v.global_transform * Vector3(20.0 * s, 1.0, z)) if P.has_method("look_toward") else null
				await t.sec(0.8)
				if t.names().contains("Спустить трап"):
					await t.do("Спустить трап")
					await t.sec(1.2)
					got = not off.call()
		t.ok(got, "сам спустил у борта: %s" % t.names())
		await t.sec(1.0)
		t.ok(await t.do("Поднять трап"), "и сам поднимает")
		await t.sec(1.0)
		t.ok(off.call() and not v.trap, "трап на борту")
		t.ok(await t.do("Спустить трап") and v.trap, "спустил снова")
	if only.contains("s"):
		v.trap = true
		var d: Dictionary = v.save()
		t.ok(d.get("trap", false), "в записи трап спущен")
	v.lost = true
	v.queue_free()
	await t.sec(0.5)
