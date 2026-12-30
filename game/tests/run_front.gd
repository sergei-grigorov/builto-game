extends RefCounted
## Один приказ «построить шлюпку»: чего нет, добывают сами, материал лежит штабелем у киля и убывает по мере стройки. Буквы:
## b - шлюпка с пустым складом вдали от воды, n - с ношей не стучат и не едят, f - отряд ночью спит, пока игрок ходит рядом,
## w - вечером кончают дела, v - в деревне у стройки лежит то, что пойдёт в дело.

var T: Node
var W: RefCounted
var s: Squad


func run(t: Node, seed_v: int) -> void:
	T = t
	W = load("res://tests/run_wake.gd").new()
	W.T = t
	W.Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bfw"
	s = G.folk.squad
	W.s = s
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	G.fauna._t = 1e9
	if only.contains("b"):
		await _boat()
	if only.contains("f") or only.contains("w"):
		W.home = await W.Y._flat(t)
	if only.contains("f"):
		await _wander()
	if only.contains("w"):
		await _evening()
	if only.contains("v"):
		await _village()
	Engine.time_scale = 1.0


func _village() -> void:
	print("    в штабель годится: ", Items.all.keys().filter(func(id: String) -> bool: return Staples.fits(id)))
	var v: Dictionary = G.folk.around(G.player.global_position, 6)[0]
	await T.put(T.ground(v.p.x + 14.0, v.p.z + 6.0) + Vector3(0, 0.5, 0))
	W._clock(8.0)
	await T.sec(5.0)
	var c: Crew = v.crew
	v.work = 0.0
	G.folk.force = "house"
	G.folk._start_next(v)
	G.folk.force = ""
	T.ok(not (v.queue as Array).is_empty(), "начат дом: %s, деталей %d" % [v.done[-1], (v.queue as Array).size()])
	await T.put(T.ground(v.site.x + 11.0, v.site.z + 8.0) + Vector3(0, 0.5, 0))
	c.pile = 22.0
	Engine.time_scale = 3.0
	var kinds := {}
	var took := {}
	for i in 100:
		await T.sec(1.5)
		c.pile = maxf(c.pile, 14.0)
		for id: String in c._mix:
			kinds[id] = maxi(int(kinds.get(id, 0)), int(c._mix[id]))
			if not c.staples.at("site", id).is_empty():
				took[id] = true
		if i % 20 == 19:
			print("    в очереди %d, запас %.1f, сырьём %.1f, штабели %s, несут %s" % [(v.queue as Array).size(), c.pile, c._rest, c._mix, G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, v) and not (q as Person)._steps.is_empty()).map(func(q: Person) -> String: return str(q._steps[0].do) + ":" + str(q._steps[0].get("carry", "")))])
		if not took.is_empty() and not took.has("shot"):
			var h: Array = c.staples.rects()
			if h.size() >= 2 or i > 80 and not h.is_empty():
				took.shot = true
				await W.Y._look(T, (h[0][0] as Transform3D).origin + Vector3(0, 0.5, 0), Vector3(5, 3.0, 5), "front_site")
				await T.put(T.ground(v.site.x + 11.0, v.site.z + 8.0) + Vector3(0, 0.5, 0))
	Engine.time_scale = 1.0
	T.ok(kinds.size() > 0 and took.size() > 0, "у стройки лежит то, что пойдёт следующим: %s" % kinds)


## Берег, где стапель встанет: [вода, суша].
func _shore() -> Array:
	var B: RefCounted = load("res://tests/run_boat.gd").new()
	var w: Vector3 = B._bay()
	G.player.set_physics_process(false)
	G.player.global_position = w + Vector3(0, 6, 0)
	await T.sec(6.0)
	G.player.set_physics_process(true)
	return [w, B._dry(w)]


func _boat() -> void:
	var c: Array = await _shore()
	var out := (((c[1] as Vector3) - (c[0] as Vector3)) * Vector3(1, 0, 1)).normalized()
	var dry := (c[1] as Vector3) + out * 7.0
	dry.y = G.world.top(dry.x, dry.z)
	await T.put(dry + Vector3(0, 0.5, 0))
	await T.sec(4.0)
	W.home = dry
	W._clock(7.0)
	W._men([["wood", "own"], ["hunt", "own"], ["mine", "own"], ["build", "own"], ["guard", "own"], ["wood", "own"]], dry)
	s.depot = dry + out * 14.0
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	s.store = {"bread": 60, "log": 1, "fiber": 12}
	await T.sec(1.0)
	var said := s.build_boat()
	T.ok(not s.skiff.is_empty(), "приказ принят с пустым складом: %s" % said)
	if s.skiff.is_empty():
		return
	var had: int = G.game.vehicles.get_child_count()
	var o := s.skiff
	var laid := 0
	var most := 0
	var bad := []
	var empty := 0
	var seen := {}
	Engine.time_scale = 4.0
	for i in 900:
		await T.sec(1.0)
		G.sky.time = floorf(G.sky.time) + 0.40
		for m: Dictionary in s.mates:
			m.fed = G.sky.time
			var q := s.person(m)
			if q == null:
				continue
			if q._on and q._load.visible and not q._steps.is_empty() and not q._steps[0].do in Person.HOLDS:
				bad.append("%s с ношей" % q._steps[0].do)
			if q._on and not q._steps.is_empty() and q._steps[0].do == "lift" and s.front.at != Vector3.INF and G.flat(q.global_position - s.front.at).length() < 8.0 and not is_instance_valid(s.front._view):
				empty += 1
		if s.front.at != Vector3.INF:
			for id: String in s.front.have:
				most = maxi(most, s.front.has(id))
		if s.skiff.is_empty():
			break
		laid = maxi(laid, int(o.on))
		if laid > 45 and not seen.has("a") and s.front.at != Vector3.INF:
			seen.a = true
			Engine.time_scale = 1.0
			await W.Y._look(T, s.front.at.lerp((o.at as Transform3D).origin, 0.5) + Vector3(0, 0.4, 0), out * 6.0 + Vector3(0, 3.4, 0) + out.cross(Vector3.UP) * 3.0, "front_boat")
			Engine.time_scale = 4.0
		if not seen.has("b") and seen.has("a"):
			for m: Dictionary in s.mates:
				var q := s.person(m)
				if q and is_instance_valid(q._laid) and q._on and q._left > 1.2:
					seen.b = true
					Engine.time_scale = 1.0
					await W.Y._look(T, q.global_position + Vector3(0, 0.9, 0), Vector3(-sin(q._yaw + 2.4), 0, -cos(q._yaw + 2.4)) * 3.0 + Vector3(0, 0.9, 0), "front_laid")
					Engine.time_scale = 4.0
					break
		if i % 30 == 29:
			print("    %d с: деталей %d из %d, на складе %s, у киля %s, нужно %s, дела %s" % [i, int(o.on), BoatOrder.parts(o).size(), {"log": s.shown_at("log"), "plank": s.shown_at("plank"), "rope": s.shown_at("rope")}, s.front.have, s.front.asks.values().map(func(e: Dictionary) -> Dictionary: return e.need), s.mates.map(func(m: Dictionary) -> String: return "-" if s.person(m) == null or s.person(m)._steps.is_empty() else s.person(m)._steps[0].do)])
	Engine.time_scale = 1.0
	await T.sec(4.0)
	T.ok(s.skiff.is_empty() and G.game.vehicles.get_child_count() > had, "шлюпка построена по одному приказу, деталей %d" % laid)
	T.ok(most >= 4, "материал лежал у киля, до %d штук одного" % most)
	T.ok(bad.is_empty(), "с ношей на плече не стучат: %s" % str(bad.slice(0, 4)))
	T.ok(empty == 0, "из пустого места ничего не берут: %d" % empty)
	T.ok(s.store.values().all(func(n: int) -> bool: return n >= 0), "запас не ушёл в минус: %s" % s.store)


## Игрок ночью ходит и работает рядом, а спутники всё равно ложатся.
func _wander() -> void:
	var home: Vector3 = W.home
	await T.put(home + Vector3(0, 0.4, 0))
	if not s.camp.is_empty():
		s.strike_camp()
	W._clock(20.0)
	W._men([["wood", "follow"], ["hunt", "follow"], ["guard", "follow"], ["build", "follow"], ["cook", "follow"]], home)
	s.store = {"bread": 60}
	await T.sec(2.0)
	W._clock(22.0)
	Engine.time_scale = 4.0
	for i in 12:
		var p: Vector3 = T.ground(home.x + (7.0 if i % 2 else -7.0), home.z + (i % 3) * 3.0)
		await T.put(p + Vector3(0, 0.4, 0))
		await T.sec(8.0)
	print("    ", G.sky.clock_text(), " ", W._where())
	T.ok(W._down() >= 4, "игрок ходит рядом, а отряд спит: %d из 5" % W._down())
	Engine.time_scale = 1.0


## Стемнело - с досками не бегают: сидят у огня, потом ложатся.
func _evening() -> void:
	var home: Vector3 = W.home
	await T.put(home + Vector3(0, 0.4, 0))
	W._clock(16.0)
	s.store = {"log": 40, "plank": 60, "bread": 60, "stone": 60, "fiber": 60}
	s.depot = home + Vector3(3, 0, -2)
	W._men([["wood", "own"], ["hunt", "own"], ["mine", "own"], ["build", "own"], ["wood", "own"], ["cook", "own"]], home)
	if s.camp.is_empty():
		s.make_camp(home)
	Engine.time_scale = 4.0
	await T.sec(60.0)
	W._clock(21.5)
	await T.sec(40.0)
	print("    ", G.sky.clock_text(), " ", W._where())
	T.ok(W._down() >= 4, "к десяти вечера лежат или сидят: %d из 6" % W._down())
	Engine.time_scale = 1.0
