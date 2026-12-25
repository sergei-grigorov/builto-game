extends RefCounted
## Караван плотов: ход по часам и запись (h), лесорубы плывут в лес, ночуют на плотах и везут брёвна домой (l), ватага уходит по воде (x).

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "hlx"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.36
	if only.contains("h"):
		_clock()
	if only.contains("x"):
		await _band()
	if only.contains("l"):
		await _wood()


## Без игрока: связали по часам, плыли днём, ночью стояли, пришли. Запись посреди пути ничего не теряет.
func _clock() -> void:
	var A := G.folk.caravan
	var p := G.player.global_position + Vector3(900, 0, 0)
	var way: Array = [p, p + Vector3(0, 0, 200), p + Vector3(150, 0, 300)]
	var f := Caravan.make(way, ["tent", "fire", "goods"], 3)
	T.ok(absf(Caravan.length(f) - 380.3) < 1.0, "длина пути %.0f м" % Caravan.length(f))
	var was := G.sky.time
	G.sky.time = floorf(was) + 0.7
	f.last = G.sky.time
	f.t = G.sky.time
	A.step(f, 0.1)
	T.ok(f.stage == "tie", "сразу не отплывают")
	G.sky.time += 0.06
	A.step(f, 0.1)
	T.ok(f.stage == "go" and (f.rafts as Array).all(func(r: Dictionary) -> bool: return int(r.tie) >= 2), "связали по часам")
	G.sky.time += 0.02
	A.step(f, 0.1)
	var gone := float(f.at)
	T.ok(gone > 5.0 and gone < 200.0, "по часам прошли %.0f м" % gone)
	G.sky.time = floorf(G.sky.time) + 0.9
	A.step(f, 0.1)
	A.step(f, 0.1)
	T.ok(f.stage == "night" and float(f.at) <= gone + 1.0, "ночью стоят: %s" % f.stage)
	var g: Dictionary = bytes_to_var(var_to_bytes(f))
	A.drop(f)
	var done := false
	for i in 60:
		G.sky.time += 0.02
		done = A.step(g, 0.1)
		if done:
			break
	T.ok(done, "после загрузки дошли: %.0f м из %.0f" % [float(g.at), Caravan.length(g)])
	Caravan.turn_back(g)
	T.ok(float(g.at) == 0.0 and Caravan.head(g).distance_to(way[2]) < 1.0, "обратно той же водой")
	A.drop(g)
	G.sky.time = was


## Идти за караваном, пока не сменится дело. Возвращает, что видели.
func _along(f: Dictionary, men: Callable, over: Callable, limit := 700) -> Dictionary:
	var A := G.folk.caravan
	var o := {"laid": 0, "on": 0, "gap": 0.0, "wet": 0, "night": false, "rest": 0, "far": 0.0, "sunk": -INF, "touch": 99.0}
	Engine.time_scale = 4.0
	for i in limit:
		await T.sec(1.0)
		G.sky.rain = 0.0
		if over.call():
			break
		var h := G.sky.hour()
		if f.stage == "go" and not o.night and float(f.at) > 25.0 and Caravan.length(f) - float(f.at) > 25.0:
			G.sky.time = floorf(G.sky.time) + 0.815  # вечер застаёт в пути
		elif h > 16.0 and f.stage == "tie":
			G.sky.time -= 0.3
		G.player.global_position = Caravan.head(f) + Vector3(0, 13, 0)
		var r: Dictionary = A._of(f)
		for q: Dictionary in f.rafts:
			o.laid = maxi(o.laid, int(q.n))
		if f.stage != "tie":
			o.on = maxi(o.on, (r.on as Dictionary).size())
		var nodes: Array = r.nodes
		if LogRaft.worst() > maxf(o.sunk, 0.02):
			for n: Variant in nodes:
				if is_instance_valid(n) and (n as LogRaft).aground() > 0.02:
					var at: Vector3 = (n as Node3D).global_position
					print("      в земле %.2f м: %s, пройдено %.0f из %.0f, стоянка %.2f, над водой %.2f, дно под серединой %.2f" % [(n as LogRaft).aground(), f.stage, float(f.at), Caravan.length(f), float(r.nb), at.y - G.water.level(at), G.water.level(at) - G.world.height(at.x, at.z)])
		o.sunk = maxf(o.sunk, LogRaft.worst())
		for k in nodes.size() - 1:
			if is_instance_valid(nodes[k]) and is_instance_valid(nodes[k + 1]) and (f.stage != "go" or float(r.nb) > 0.0):
				o.touch = minf(o.touch, G.flat((nodes[k] as Node3D).global_position).distance_to(G.flat((nodes[k + 1] as Node3D).global_position)))
		if f.stage == "go" and nodes.size() > 1 and float(f.at) > 30.0 and Caravan.length(f) - float(f.at) > 30.0 and float(r.nb) <= 0.0:
			for k in nodes.size() - 1:
				o.gap = maxf(o.gap, absf((nodes[k] as Node3D).global_position.distance_to((nodes[k + 1] as Node3D).global_position) - Caravan.GAP))
		for q: Variant in men.call():
			if not is_instance_valid(q):
				continue
			var p: Person = q
			if f.stage == "go" and r.move and p.global_position.y < G.water.level(p.global_position) - 0.3:
				o.wet += 1
			if f.stage == "night" and p.state in ["sit", "sleep"] and float(r.nb) >= 1.0:
				o.night = true
				var on := nodes.any(func(n: Variant) -> bool: return is_instance_valid(n) and G.flat((n as Node3D).global_position).distance_to(G.flat(p.global_position)) < 3.0)
				o.rest += 1 if on else 0
				o.far = maxf(o.far, 0.0 if on else 1.0)
		if f.stage == "night" and int(o.rest) > 12:
			G.sky.time = floorf(G.sky.time) + (1.3 if h > 12.0 else 0.3)  # выспались
		if i % 40 == 39:
			print("      ", f.stage, " %.0f из %.0f м, час %.1f, плоты " % [float(f.at), Caravan.length(f), h], (f.rafts as Array).map(func(q: Dictionary) -> String: return "%s%d/%d" % [q.kind, int(q.n), int(q.tie)]), " на борту %d из %d" % [(r.on as Dictionary).size(), int(r.men)], " ", men.call().map(func(q: Variant) -> String: return (str((q as Person)._steps[0].do) if not (q as Person)._steps.is_empty() else (q as Person).state) if is_instance_valid(q) else "-"))
	Engine.time_scale = 1.0
	return o


func _tell(o: Dictionary, who: String) -> void:
	T.ok(int(o.laid) == LogRaft.LOGS, "%s: плоты связаны, брёвен в плоту %d" % [who, int(o.laid)])
	T.ok(int(o.on) >= 2, "%s: на борту %d" % [who, int(o.on)])
	T.ok(float(o.gap) < 2.5, "%s: идут друг за другом, строй разошёлся на %.1f м" % [who, float(o.gap)])
	T.ok(float(o.sunk) < 0.03, "%s: ни один плот не в земле (%.2f м)" % [who, float(o.sunk)])
	T.ok(float(o.touch) > 2.7, "%s: на стоянке не наезжают друг на друга (%.1f м)" % [who, float(o.touch)])
	T.ok(int(o.wet) == 0, "%s: никто не плывёт рядом (%d)" % [who, int(o.wet)])


func _wood() -> void:
	var F := G.folk
	var v: Dictionary = {}
	var f := {}
	for q in F.around(G.player.global_position, 7):
		if q.style in ["wood", "stone"] and int(q.pop) > 0 and not q.has("cut"):
			f = Lumber.forest(q)
			if not (f.get("way", {}) as Dictionary).is_empty():
				v = q
				break
	T.ok(not v.is_empty(), "лес у воды: деревня %s" % v.get("name", "-"))
	if v.is_empty():
		return
	print("    водой %.0f м" % (f.way.a as Vector3).distance_to(f.way.b))
	await T.put(v.p + Vector3(6, 2.0, 6))
	G.player.set_physics_process(false)
	await T.sec(6.0)
	v.pop = maxi(int(v.pop), 8)
	F._people(v)
	await T.sec(1.0)
	var c := F.lumber._depart(v, f)
	T.ok(c.get("stage", "") == "float" and (c.raft.rafts as Array).size() == 3, "собираются плыть: плотов %d" % (c.raft.rafts as Array).size())
	var men := func() -> Array: return F.lumber._men.get(c.id, [])
	var bank := Caravan.head(c.raft)
	G.player.global_position = bank + Vector3(0, 13, 0)
	await T.sec(3.0)
	for q: Variant in men.call():
		if is_instance_valid(q) and G.flat((q as Person).global_position).distance_to(G.flat(bank)) > 40.0:
			(q as Person)._drop_steps()
			(q as Person).global_position = F.caravan._dry(c.raft, bank, 0) + Vector3(0, 0.5, 0)
	var o: Dictionary = await _along(c.raft, men, func() -> bool: return c.stage != "float")
	_tell(o, "лесорубы")
	T.ok(c.stage == "work" and c.stop != "", "доплыли и поставили лагерь: %s" % c.stage)
	if c.stage != "work":
		return
	c.logs = 26.0
	G.sky.time = floorf(G.sky.time) + 1.35
	c.t = G.sky.time
	await T.sec(2.0)
	T.ok(c.stage == "haul" and Caravan.length(c.raft) > 20.0, "набрали, грузят плоты: %s" % str((c.raft.rafts as Array).map(func(r: Dictionary) -> String: return "%s:%d" % [r.kind, int(r.load.get("log", 0))])))
	o = await _along(c.raft, men, func() -> bool: return c.stage != "haul" or not c in F.lumber.list)
	T.ok(c.stage == "unload", "пришли домой, разгружают: %s" % c.stage)
	T.ok(int(o.on) >= 2, "обратно плыли на плотах: %d" % int(o.on))
	Engine.time_scale = 4.0
	for i in 200:
		await T.sec(1.0)
		if not c in F.lumber.list:
			break
	Engine.time_scale = 1.0
	T.ok(not c in F.lumber.list and not v.has("cut"), "брёвна дома")
	G.player.set_physics_process(true)


func _band() -> void:
	var F := G.folk
	# Два места на одной воде: где-нибудь рядом, от берега до берега.
	var from := Vector3.INF
	var way: Array = []
	for i in 400:
		var r := sqrt(float(i)) * 16.0
		var p := G.player.global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * r
		if not Exodus.land(p.x, p.z):
			continue
		var a := Squad.bank_of(p, 20.0)
		if a == Vector3.INF:
			continue
		for k in 8:
			var q := p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * 190.0
			var b := Squad.bank_of(q, 30.0) if Exodus.land(q.x, q.z) else Vector3.INF
			if b == Vector3.INF or absf(a.y - b.y) > 0.3 or a.distance_to(b) < Exodus.LONG:
				continue
			way = Harbor.fairway(a, b, 0.5)
			if way.size() > 1:
				from = p
				break
		if from != Vector3.INF:
			break
	T.ok(from != Vector3.INF, "путь по воде есть: точек %d" % way.size())
	if from == Vector3.INF:
		return
	from.y = G.world.top(from.x, from.z)
	G.player.set_physics_process(false)
	G.player.global_position = from + Vector3(0, 13, 0)
	await T.sec(6.0)
	var v: Dictionary = F.around(from, 6, true)[0]
	var men := []
	for i in 5:
		men.append({"village": v.id, "index": 60 + i, "name": Person.name_of(v, 60 + i), "role": "", "at": G.arr(from)})
	var b := {"id": randi() & 0xffffff, "men": men, "kind": "bored", "at": G.arr(from), "way": [G.arr(way[-1])], "to": "", "step": "talk", "t": 0.03, "last": G.sky.time, "nap": ""}
	F.exodus.bands.append(b)
	F.exodus._by_water(b, from)
	for i in 60:
		await T.sec(0.5)
		if b.step == "float":
			break
		b.t = 0.0 if b.has("by") else 0.03
	T.ok(b.step == "float" and b.has("raft"), "ватага уходит по воде: %s" % b.step)
	if b.step != "float":
		return
	T.ok((b.raft.rafts as Array).map(func(r: Dictionary) -> String: return r.kind) == ["tent", "fire", "goods"], "шалаш, костёр и припасы на разных плотах")
	var o: Dictionary = await _along(b.raft, func() -> Array: return F.exodus._men.get(b.id, []), func() -> bool: return b.step != "float")
	_tell(o, "ватага")
	T.ok(o.night and int(o.rest) > 0 and float(o.far) < 1.0, "ночевали на плотах: %d" % int(o.rest))
	T.ok(b.step != "float" and not b.has("raft"), "сошли на берег и идут дальше: %s" % b.step)
	F.exodus._hide(b)
	F.exodus.bands.erase(b)
