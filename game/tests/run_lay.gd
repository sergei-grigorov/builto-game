extends RefCounted
## «Положить» и жители: штабель без клиньев (s), брёвна у деревни забирают (g), развалины увозят (r), загон обходят (p).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "sgrp"
	var v: Dictionary = G.folk.around(P.global_position, 1)[0]
	if only.contains("s"):
		var o: Vector3 = await Y._flat(t)
		await t.put(o + Vector3(0, 0.3, 1.9))
		await t.sec(2.0)
		for i in Bag.SIZE:
			P.bag.slots[i] = {}
		P.bag.slots[0] = {"id": "log", "n": 3}
		P.bag.sel = 0
		P.bag.touch()
		await t.aim(o)
		print("    ", t.names())
		t.ok(t.has_act("Строить") == 0 and t.has_act("Положить") == 1, "в руке бревно: строить и положить, обе кнопки рядом")
		await t.shot("y_ghost")
		await t.do("Положить")
		await t.sec(0.6)
		var one := _logs()
		t.ok(one.size() == 1, "бревно лежит свободно: %d, построено %d" % [one.size(), G.build.structure.near(o, 4.0).size()])
		await t.aim(one[0].global_position + Vector3(0, 0, 0.35))
		await t.do("Положить")
		await t.sec(0.6)
		var two := _logs()
		var gap: Vector3 = two[1].global_position - two[0].global_position
		t.ok(absf(gap.length() - 0.32) < 0.05 and absf(gap.y) < 0.12, "второе вплотную: %s" % gap)
		P.bag.slots[0] = {"id": "log", "n": 1}
		P.bag.touch()
		await t.aim((two[0].global_position + two[1].global_position) * 0.5 + Vector3(0, 0.2, 0))
		await t.do("Положить")
		await t.sec(2.5)
		var three := _logs()
		t.ok(three.size() == 3 and three[2].global_position.y - two[0].global_position.y > 0.2, "третье в ложбинке: выше на %.2f" % (three[2].global_position.y - two[0].global_position.y if three.size() == 3 else 0.0))
		await t.shot("y_stack")
		var top: LooseItem = three[2]
		var y0 := top.global_position.y
		three[0].queue_free()
		await t.sec(2.0)
		t.ok(top.global_position.y < y0 - 0.1, "нижнее забрали, верхнее упало на %.2f" % (y0 - top.global_position.y))
		for c in _logs():
			c.queue_free()
	P.set_physics_process(true)
	await t.put(v.fire + Vector3(0, 1.0, 14.0))
	await t.sec(8.0)
	if only.contains("g"):
		for i in 4:
			var p: Vector3 = v.fire + Vector3(-9.0 + i * 0.6, 0, 9.0)
			p.y = G.world.top(p.x, p.z)
			Lay.put({"id": "log", "n": 1}, {"xf": Transform3D(Basis.IDENTITY, p + Vector3(0, 0.17, 0)), "still": true})
		await t.sec(0.5)
		var n0 := _logs().size()
		for i in 12:
			G.sky.time = floorf(G.sky.time) + 0.4
			G.sky.rain = 0.0
			await t.sec(10.0)
			if _logs().size() <= n0 - 4:
				break
		t.ok(_logs().size() <= n0 - 3, "положенные брёвна забрали: было %d, осталось %d" % [n0, _logs().size()])
	if only.contains("r"):
		var i: int = v.done.find("house")
		var at := G.vec(v.plots[i])
		G.folk._ruins(v)
		var ids: Array = G.build.structure.near(at + Vector3(0, 1.4, 0), 5.2)
		for id: int in ids:
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.folk > 0 and p.item != "block" and G.flat(p.xf.origin - at).length() < 4.4:
				G.build.knock(id)
		await t.sec(6.0)
		P.set_physics_process(false)
		await Y._look(t, at + Vector3(0, 1.0, 0), Vector3(7, 4, 7), "y_ruin")
		var n0 := _near(at)
		var said := false
		Engine.time_scale = 2.0
		for k in 75:
			G.sky.time = floorf(G.sky.time) + 0.4
			G.sky.rain = 0.0
			G.folk._ruins(v)
			await t.sec(10.0)
			said = said or v.get("lost", {}).has(str(i))
			if _near(at) == 0:
				break
			if k % 6 == 5:
				print("    через ", (k + 1) * 10, " с лежит ", _near(at), ", люди: ", G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v).map(func(q: Person) -> String: return "%s %s %s %.0f м" % [q.role, q.state, str(q._steps[0].do) if not q._steps.is_empty() else "-" if q.brain == null else str(q.brain.get_script().get_global_name()), G.flat(q.global_position - at).length()]))
		Engine.time_scale = 1.0
		P.set_physics_process(false)
		await Y._look(t, at + Vector3(0, 1.0, 0), Vector3(7, 4, 7), "y_ruin2")
		t.ok(said and _near(at) < maxi(4, n0 / 6), "развалины увозят: лежало %d, осталось %d" % [n0, _near(at)])
	if only.contains("p"):
		# Загон есть не у каждой деревни: ближняя могла вместо него поставить лавку.
		var near: Array = G.folk.around(P.global_position, 6).filter(func(q: Dictionary) -> bool: return "pen" in q.done)
		t.ok(not near.is_empty(), "загон есть")
		if not near.is_empty():
			v = near[0]
			var k: int = v.done.find("pen")
			var c := G.vec(v.plots[k])
			P.set_physics_process(true)
			await t.stand(t.ground(c.x + 10.0, c.z + 3.0) + Vector3(0, 0.6, 0))
			var men := func() -> Array: return G.folk.people.filter(func(x: Variant) -> bool: return is_instance_valid(x) and x.village == v and not x.kid and not x.guest and x.brain == null)
			await t.till(func() -> bool: return not men.call().is_empty(), 40.0)
			await t.sec(3.0)
			var q: Person = men.call()[0]
			for go: Array in [["мимо", Vector3(-7, 0, 0.3), Vector3(7, 0, -0.2)], ["изнутри наружу", Vector3(0.5, 0, 0), Vector3(0, 0, 8)], ["внутрь", Vector3(0, 0, 8), Vector3(0.3, 0, 0.3)]]:
				q._drop_steps()
				var p: Vector3 = c + go[1]
				p.y = G.world.top(p.x, p.z) + 0.2
				q.global_position = p
				var spent := 0.0
				while spent < 25.0:
					q._steps.clear()
					q.brain = null
					q.state = "walk"
					q._t = 20.0
					q._scare = 0.0
					q._goal = c + go[2]
					await t.sec(0.25)
					spent += 0.25
					if G.flat(q.global_position - c - go[2]).length() < 1.2:
						break
				t.ok(spent < 20.0, "%s загона за %.1f с" % [go[0], spent])


func _logs() -> Array[LooseItem]:
	var out: Array[LooseItem] = []
	for c: Node in G.loose.get_children():
		if c is LooseItem and not c.is_queued_for_deletion() and c.st.id == "log":
			out.append(c)
	return out


func _near(at: Vector3) -> int:
	var n := 0
	for c: Node in G.loose.get_children():
		if c is LooseItem and not c.is_queued_for_deletion() and G.flat(c.global_position - at).length() < 7.5 and Gifts.WORTH.has(c.st.id):
			n += 1
	return n
