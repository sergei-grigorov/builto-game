extends RefCounted
## Большой город: порт, кварталы, рост, дома вблизи настоящие. Арг: c - город, t - городок, v - деревня.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "c"
	var F := G.folk
	var Q := F.quarter
	F.era = {"brick": true, "iron": true, "tiles": true, "ship": true, "hull1": true, "hull2": true, "hull3": true}
	var w: Dictionary = {}
	for q in F.around(G.player.global_position, 6):
		if w.is_empty() and q.style in ["wood", "stone"] and F._shore(q) and Harbor.water(q, 16.0) > 1.4 and not Port.site(F._shore_xf(q), F._port_side(q)).is_empty():
			w = q
	t.ok(not w.is_empty(), "место: %s" % w.get("name", "-"))
	Ages.hurry(w)
	await t.put(w.p + Vector3(5, 1.0, 5))
	await t.sec(6.0)
	(w.queue as Array).clear()
	w.town = true
	w.pop = 24
	if only.contains("c"):
		w.city = true
		F.force = "port"
		F._start_next(w)
		F.force = ""
		F._finish(w)
	w.asked_lots = 0
	w.erase("masonry")
	F._leave(w)
	if Q.towns.has(w.id):
		# Прежние дома вместе с раскрытыми: разметка будет новая.
		for i: int in Q.towns[w.id].real.keys():
			Q._fold(Q.towns[w.id], i, true)
		Q.towns[w.id].node.queue_free()
		Q.towns.erase(w.id)
	w.erase("lots")
	w.erase("streets")
	w.erase("acres")
	for i in 160:
		await t.sec(0.5)
		if w.has("lots") and not (w.lots as Array).is_empty():
			break
	var stone: int = (w.lots as Array).filter(func(l: Array) -> bool: return (l[4] as String)[0] == "s").size()
	t.ok((w.lots as Array).size() > (60 if w.get("city", false) else 18), "домов %d, из них каменных %d, хотели %d" % [w.lots.size(), stone, Quarter.want(w)])
	var town: Quarter.Town = Q.towns[w.id]
	for i in 120:
		await t.sec(0.5)
		if Quarter._cooked(town) and not town.dirty:
			break
	print("    моделей ", town.mm.size(), " треугольников ", _tris(town))
	await _once(t, town, "у площади")
	var c: Vector3 = w.fire
	var f := G.arr_xf(w.port.xf) if w.has("port") else Transform3D(Basis(Vector3.UP, float(w.a0)), c)
	var blind := DisplayServer.get_name() == "headless"  # без отрисовки кадров много, а снимать нечего
	if not blind:
		await Y._look(t, f * Vector3(0, 4, 40), f.basis * Vector3(-46, 58, -95), "ci_top")
		await Y._look(t, f * Vector3(0, 6, 20), f.basis * Vector3(20, 10, -75), "ci_sea")
		await Y._look(t, c + Vector3(0, 1.0, 0), Vector3(14, 3.0, 14), "ci_square")
	if only.contains("m"):
		# Плавность: через весь город к морю. Замерять без отрисовки.
		var S: RefCounted = load("res://tests/run_spikes.gd").new()
		var a1: Vector3 = f * Vector3(3.0, 0, 210.0)
		await t.put(a1 + Vector3(0, 1.0, 0))
		await t.sec(4.0)
		var slow: Array = await S.walk(t, a1, f * Vector3(3.0, 0, -6.0))
		t.ok(slow.filter(func(q: Array) -> bool: return q[0] > 16000.0).size() < 6, "кадров дольше 16 мс в городе: %d" % slow.filter(func(q: Array) -> bool: return q[0] > 16000.0).size())
		return
	print("    на площади: вызовов %d, треугольников %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	# Пешком от околицы к площади: рядом не должно быть ни картинок с горизонта, ни упрощённых домов.
	if only.contains("w"):
		var a0: Vector3 = c + Vector3(150, 0, 20)
		await t.put(a0 + Vector3(0, 1.5, 0))
		await t.sec(6.0)
		G.player.set_physics_process(false)
		var bad := 0
		var flat := 0
		var late := 0
		var steps := 0
		while G.flat(G.player.global_position).distance_to(G.flat(c)) > 14.0 and steps < 500:
			var q := G.player.global_position.move_toward(Vector3(c.x, G.player.global_position.y, c.z), 0.35)
			q.y = G.world.top(q.x, q.z) + 0.4
			G.player.global_position = q
			G.player.reset_physics_interpolation()
			await t.sec(0.05)
			steps += 1
			if steps % 20 == 0:
				for i in w.lots.size():
					var l: Array = w.lots[i]
					var d := G.flat(q).distance_to(Vector2(l[0], l[2]))
					if int(l[6]) == 1 and d < 14.0 and not (town.real.has(i) and town.real[i].done) and not town.ward.has(i):
						late += 1
						if late < 4:
							print("    опоздал дом %d: %.0f м, раскрыто %d, есть %s, осталось %d" % [i, d, town.real.size(), town.real.has(i), town.real[i].todo.size() if town.real.has(i) else -1])
					if int(l[6]) == 1 and d < 34.0 and not town.fine.has(i) and not (town.real.has(i) and town.real[i].get("seen", false)):
						bad += 1
						print("    упрощён дом %d: %.1f м, раскрыт %s" % [i, d, town.real.has(i)])
				for id: String in _horizon()._homes:
					for at: Vector3 in _horizon()._homes[id].spots:
						if G.flat(at).distance_to(G.flat(q)) < 70.0 and not G.build.shown(at + Vector3(0, 1.0, 0)):
							flat += 1
		print("    шагов ", steps, ", до площади ", G.flat(G.player.global_position).distance_to(G.flat(c)))
		t.ok(late == 0, "дома ближе 14 м настоящие или заперты коробом: проскочить можно в %d" % late)
		t.ok(bad == 0, "упрощённых домов ближе 34 м: %d" % bad)
		t.ok(flat == 0, "непроснувшихся построек ближе 70 м: %d" % flat)
		if not blind:
			await Y._look(t, c + Vector3(0, 1.0, 0), Vector3(14, 3.0, 14), "ci_walk")
		return
	# Подойти к дому: он должен стать настоящим.
	var pick: Array = w.lots[mini(6, w.lots.size() - 1)]
	await t.put(Quarter.xf(pick) * Vector3(0, 1.2, -6.0))
	for i in 160:
		await t.sec(0.5)
		if town.real.has(w.lots.find(pick)) and town.real[w.lots.find(pick)].done:
			break
	var no: int = w.lots.find(pick)
	t.ok(town.real.has(no) and town.real[no].done, "дом вблизи настоящий, раскрыто %d" % town.real.size())
	await t.sec(4.0)
	if town.real.has(no):
		var up: int = (town.real[no].ids as Array).filter(func(id: int) -> bool: return G.build.parts.has(id)).size()
		t.ok(up == (town.real[no].ids as Array).size(), "стоит весь: %d из %d" % [up, town.real[no].ids.size()])
	await Y._look(t, Quarter.xf(pick) * Vector3(0, 2.0, 0), Quarter.xf(pick).basis * Vector3(5.0, 0.6, -9.0), "ci_street")
	# Отошёл - свернулся, выстрелил - раскрылся и сломался.
	await t.put(Quarter.xf(pick) * Vector3(0, 1.2, -74.0))
	for i in 40:
		await t.sec(0.5)
		if i > 8 and not town.real.has(no):
			break
	await _once(t, town, "отошли")
	t.ok(not town.real.has(no), "издалека снова модель: до дома %.0f м, раскрыто %d" % [G.flat(G.player.global_position).distance_to(Vector2(pick[0], pick[2])), town.real.size()])
	var at: Vector3 = Quarter.xf(pick) * Vector3(0, 2.0, 0)
	var from: Vector3 = Quarter.xf(pick) * Vector3(1.2, 2.2, -10.0)  # издалека на пути мог оказаться чужой дом или дерево
	# Дом-модель от ядра становится битой моделью, см. Cannonade.batter, а раскрытый ломается по деталям.
	var hit := func(l: Array) -> bool: return int(l[6]) == 2 or Ruins.stage(l[4]) >= 1
	Shot.fire(from, (Quarter.xf(pick) * Vector3(1.2, 2.2, 0) - from).normalized() * 60.0, "ball", 40.0, G.player)
	for i in 20:
		await t.sec(0.5)
		if i > 4 and (w.lots as Array).any(hit):
			break
	t.ok((w.lots as Array).any(hit), "ядро пробило дом: %s" % [w.lots[no]])
	await Y._look(t, at, Quarter.xf(pick).basis * Vector3(4.0, 1.0, -10.0), "ci_hole")
	# Рост: новый дом по одной детали.
	await t.put(c + Vector3(4, 1.0, 4))
	await t.sec(5.0)
	w.lots[-1][6] = 0
	w.lot_at = 0.0
	(w.queue as Array).clear()
	w.stage = ""
	t.ok(Q.build_next(w), "заложили новый дом, деталей %d" % (w.queue as Array).size())
	F._finish(w)
	F.built(w)
	await t.sec(1.0)
	t.ok(int(w.lots[-1][6]) == 1, "дом достроен и живёт в квартале")


## Простой дом нарисован ровно в одном месте: в куче своего вида или в общей сетке двора.
func _once(t: Node, town: Quarter.Town, where: String) -> void:
	var got := []
	for i in 40:
		await t.sec(0.25)
		got = Yonder.odd(town)
		if not got.is_empty() and town.molding.is_empty() and town.fresh.is_empty():
			break
	var far := 0
	for c: Dictionary in town.yards.values():
		far += (c.live as Dictionary).size()
	print("    %s: дворов одной сеткой %d, домов в них %d" % [where, town.yards.size(), far])
	t.ok(not got.is_empty() and got[0].is_empty() and got[1].is_empty(), "%s: каждый простой дом нарисован ровно раз, [ни разу, дважды] = %s" % [where, got])


func _tris(town: Quarter.Town) -> int:
	var n := 0
	for k: String in town.mm.keys() + town.fine.keys().map(func(i: int) -> String: return "=%d" % i):
		var mm: MultiMesh = (town.mm[k] if town.mm.has(k) else town.fine[int(k.substr(1))]).multimesh
		if not k.begins_with("~") and mm.mesh.get_surface_count() > 0:
			n += mm.instance_count * mm.mesh.get_faces().size() / 3
	return n


func _horizon() -> Horizon:
	for n: Node in G.game.find_children("*", "", true, false):
		if n is Horizon:
			return n
	return null
