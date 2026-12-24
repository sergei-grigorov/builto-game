extends RefCounted
## Жизнь порта. Арг: m - осадка и посадка судов по чертежам, p - кто стоит в порту, w - разгрузка и отход, l - малые лодки,
## r - развалины вместо города, s - сохранение.

var T: Node
var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	T = t
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "p"
	if only.contains("m"):
		await _measure()
	if not only.lstrip("m").is_empty():
		var w := await _city()
		if w.is_empty():
			return
		if only.contains("p"):
			await _who(w)
		if only.contains("w"):
			await _work(w)
		if only.contains("l"):
			await _small(w)
		if only.contains("s"):
			await _saved(w)
		if only.contains("r"):
			await _ruins(w)


## Город с портом у берега.
func _city() -> Dictionary:
	var F := G.folk
	F.era = {"brick": true, "iron": true, "tiles": true, "ship": true, "hull1": true, "hull2": true, "hull3": true, "hull4": true, "sail": true}
	var w := {}
	for q in F.around(G.player.global_position, 8):
		if w.is_empty() and q.style in ["wood", "stone"] and F._shore(q) and Harbor.water(q, 16.0) > 1.4 and not Port.site(F._shore_xf(q), F._port_side(q)).is_empty():
			w = q
	T.ok(not w.is_empty(), "место: %s" % w.get("name", "-"))
	if w.is_empty():
		return w
	Ages.hurry(w)
	w.town = true
	w.city = true
	w.pop = 24
	await T.put(w.p + Vector3(5, 1.0, 5))
	await T.sec(5.0)
	(w.queue as Array).clear()
	F.force = "port"
	F._start_next(w)
	F.force = ""
	F._finish(w)
	F.built(w)
	await T.sec(1.0)
	T.ok(w.has("port") and not (w.port as Dictionary).is_empty(), "порт построен: причалов %d, мест на рейде %d" % [w.port.berths.size(), w.port.roads.size()])
	for q: Dictionary in w.port.berths:
		print("    причал глубина %.1f длина %.0f" % [float(q.deep), float(q.l)])
	return w


func _measure() -> void:
	var c := G.player.global_position
	var at := Vector3.INF
	for r: float in [300.0, 500.0, 800.0, 1200.0]:
		for i in 24:
			var p := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if at == Vector3.INF and Dockside._floats(p, 0.0, 60.0, 8.0) and Dockside._floats(p, PI * 0.5, 60.0, 8.0):
				at = Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	T.ok(at != Vector3.INF, "глубокая вода %s" % at)
	G.player.set_physics_process(false)
	G.player.global_position = at + Vector3(14, 22, 0)
	for i in 80:
		await T.sec(0.5)
		if G.terrain.loaded(at) and G.terrain._running == 0 and G.terrain._want.is_empty():
			break
	for k: String in Dockside.DEEP:
		var s := Shipwright.spawn(k, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.6, 0)), 3)
		s.moored = false
		var got := 0.0
		for i in 14:
			await T.sec(1.0)
			got = s.global_position.y - at.y
		var low := 0.0
		for p in s.parts:
			low = minf(low, (s.global_transform * p.xf).origin.y - at.y)
		print("    %s: длина %.1f ширина %.1f деталей %d линия %.2f осадка %.2f низ %.2f наклон %.2f" % [k, s._len, s._wide, s.parts.size(), got, s.draft(), low, s.global_basis.y.y])
		s.lost = true
		s.queue_free()
		await T.sec(0.5)
	G.player.set_physics_process(true)


func _state(w: Dictionary) -> void:
	for t: Dictionary in G.folk.dockside.ships_at(w.id):
		print("      ", t.plan, " место ", t.slot, " нога ", t.leg, " снять ", t.down, " взять ", t.up, " уйдёт через %.2f" % float(t.t))


## Подход издалека: в порту уже кто-то есть, у каждого судна команда.
func _who(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	await T.put(f * Vector3(0, 1.5, 250.0))
	await T.sec(25.0)
	_state(w)
	var here: Array = D.ships_at(w.id)
	T.ok(here.size() >= 2, "судов в порту и на подходе: %d" % here.size())
	await T.put(f * Vector3(0, 1.5, 4.0))
	await T.sec(12.0)
	_state(w)
	for t: Dictionary in D.ships_at(w.id):
		var men: Array = G.folk.harbor._men.get(t.id, [])
		if (t.ship as Vehicle).global_position.distance_to(G.player.global_position) < 125.0:
			T.ok(men.size() >= 2, "%s: на борту %d" % [t.plan, men.size()])
		var y := (t.ship as Vehicle).global_position.y
		print("      на воде ", t.plan, " линия %.2f" % (y - G.world.water_level((t.ship as Vehicle).global_position.x, (t.ship as Vehicle).global_position.z)))
	var gang: Array = D._gangs.get(w.id, [])
	T.ok(gang.size() >= 2, "грузчиков %d" % gang.size())
	await Y._look(T, f * Vector3(0, 2, -8), f.basis * Vector3(14, 9, 26), "do_port")
	await Y._look(T, f * Vector3(0, 2, -20), f.basis * Vector3(-30, 16, -60), "do_sea")
	var u := Time.get_ticks_usec()
	for i in 200:
		D.tick(0.016)
	print("    tick мкс ", (Time.get_ticks_usec() - u) / 200.0)
	u = Time.get_ticks_usec()
	for i in 200:
		D.drift(0.016)
	print("    drift мкс ", (Time.get_ticks_usec() - u) / 200.0)


## Разгрузка: грузчики и шлюпки, потом припасы и отход к следующему порту.
func _work(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	if D.ships_at(w.id).is_empty():
		await T.put(f * Vector3(0, 1.5, 250.0))
		await T.sec(20.0)
	await T.put(f * Vector3(0, 1.5, 4.0))
	await T.sec(6.0)
	var seen := {}
	for t: Dictionary in D.ships_at(w.id):
		if t.leg == "stay":
			D._goods(t, t.ship)
			t.t = 0.03
			seen[t.id] = [t, int(t.down), int(t.up)]
	T.ok(not seen.is_empty(), "стоят под разгрузкой: %d" % seen.size())
	Engine.time_scale = 4.0
	var steps := {}
	var carried := 0
	for i in 150:
		await T.sec(2.0)
		for n in D.tenders:
			if is_instance_valid(n):
				steps[n._step] = true
		for q: Variant in D._gangs.get(w.id, []):
			if is_instance_valid(q) and ((q as Person).brain as Dockside.Porter)._have:
				carried += 1
		var left := 0
		for id: int in seen:
			left += int(seen[id][0].down) + int(seen[id][0].up) if seen[id][0].leg == "stay" else 0
		if i % 15 == 0:
			print("    осталось ", left, " шаги шлюпок ", steps.keys(), " с ношей ", carried)
			for n in D.tenders:
				if is_instance_valid(n):
					print("      шлюпка ", n._step, " тюков ", n.left, " занято ", n.claim, " до причала %.0f" % n.global_position.distance_to(n._quay()), " точек ", n._way.size())
		if i == 20:
			Engine.time_scale = 1.0
			await Y._look(T, f * Vector3(0, 1, 0), f.basis * Vector3(12, 5, 14), "do_work")
			Engine.time_scale = 4.0
		if left == 0:
			break
	Engine.time_scale = 1.0
	var all := true
	for id: int in seen:
		all = all and (seen[id][0].leg != "stay" or int(seen[id][0].down) + int(seen[id][0].up) == 0)
	T.ok(all, "разгрузили и снабдили всех")
	T.ok(carried > 0, "грузчики носят: %d замеров" % carried)
	# Отход.
	G.sky.time = floorf(G.sky.time) + 1.4
	for id: int in seen:
		seen[id][0].t = 0.0
	var gone := 0
	Engine.time_scale = 4.0
	for i in 60:
		await T.sec(2.0)
		gone = 0
		for id: int in seen:
			gone += 1 if seen[id][0].leg in ["cast", "out"] or not seen[id][0] in G.folk.harbor.trips else 0
		if gone == seen.size():
			break
	Engine.time_scale = 1.0
	for id: int in seen:
		print("      ", seen[id][0].plan, " -> ", seen[id][0].leg, " в ", G.folk.villages[seen[id][0].to].name, " точек ", seen[id][0].way.size(), " пробовал ", seen[id][0].skip.size())
	T.ok(gone > 0, "ушли дальше: %d из %d" % [gone, seen.size()])
	await T.sec(14.0)
	await Y._look(T, f * Vector3(0, 2, -20), f.basis * Vector3(-20, 14, 24), "do_leave")


func _small(_w: Dictionary) -> void:
	pass


## Развалины: капитан пришёл в порт, а там никого.
func _ruins(w: Dictionary) -> void:
	var D := G.folk.dockside
	var f := G.arr_xf(w.port.xf)
	if D.ships_at(w.id).is_empty():
		await T.put(f * Vector3(0, 1.5, 250.0))
		await T.sec(20.0)
	await T.put(f * Vector3(0, 1.5, 4.0))
	await T.sec(4.0)
	var t: Dictionary = {}
	for q: Dictionary in D.ships_at(w.id):
		if q.leg == "stay":
			t = q
	T.ok(not t.is_empty(), "есть судно")
	if t.is_empty():
		return
	w.dead = true
	w.pop = 0
	w.razed = true
	var n0: int = G.build.parts.size()
	D._arrive(t, t.ship)
	T.ok(t.leg == "spoil" and D.news.has(w.id), "капитан увидел развалины, лагерь %s" % t.get("camp", "-"))
	Engine.time_scale = 3.0
	for i in 60:
		await T.sec(2.0)
		if int(t.got) >= 3:
			break
	Engine.time_scale = 1.0
	T.ok(int(t.got) >= 1, "разобрали: %d, деталей %d -> %d" % [int(t.got), n0, G.build.parts.size()])
	await Y._look(T, G.vec(t.fire), Vector3(8, 5, 8), "do_ruins")
	t.t = 0.0
	Engine.time_scale = 4.0
	for i in 60:
		await T.sec(2.0)
		if t.leg != "spoil":
			break
	Engine.time_scale = 1.0
	T.ok(t.leg != "spoil" and (t.load as Dictionary).has("log"), "лагерь сняли, груз %s, нога %s" % [t.load, t.leg])


func _saved(w: Dictionary) -> void:
	var D := G.folk.dockside
	var n: int = D.ships_at(w.id).size()
	var d := D.save()
	var raw := var_to_bytes(d)
	T.ok((d.trips as Array).size() >= mini(n, 1), "записано судов %d, байт %d" % [(d.trips as Array).size(), raw.size()])
