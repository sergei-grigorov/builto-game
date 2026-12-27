extends RefCounted
## Пожар в деревне: цепочка с вёдрами с 4 м, колодец, соседняя крыша. Восемь кадров, каждый - когда это и правда происходит.
## Кадра нет - в журнале «НЕ ДОЖДАЛСЯ». Деревню, дома и поджог готовит tests/run_brigade.gd.
var R: RefCounted
var P: Player
var o: Brigade.Op
var n := 0
func eye(at: Vector3, to: Vector3) -> void:
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
## Встать в far метрах от места, откуда его видно: сперва со стороны side.
func look(to: Vector3, side: Vector3, far: float, up: float) -> void:
	var s := (side * Vector3(1, 0, 1)).normalized()
	if s == Vector3.ZERO:
		s = Vector3.RIGHT
	for a: float in [0.0, 0.5, -0.5, PI, PI - 0.5, PI + 0.5, 1.1, -1.1, 1.6, -1.6]:
		var p := to + s.rotated(Vector3.UP, a) * far
		p.y = maxf(G.world.top(p.x, p.z) + 1.5, to.y + up)
		if G.ray(to + Vector3(0, 0.3, 0), p, G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_TREE).is_empty():
			eye(p, to)
			return
	eye(to + s * far + Vector3(0, up + 2.0, 0), to)
func snap(t: Node, what: String) -> void:
	n += 1
	print("КАДР %d %s: горит %d, в цепочке %d, бегут за вёдрами %d, вылили %d, погасло %d, багром %d, вынесли %d" % [n, what, o.fires.size() if o else -1, o.men.size() if o else 0, o.going.size() if o else 0, o.thrown if o else 0, o.hits if o else 0, o.torn if o else 0, o.saved.size() if o else 0])
	await t.shot("x_fire_%d_%s" % [n, what])
func till(t: Node, f: Callable, secs: float, what: String) -> bool:
	var u := Time.get_ticks_msec()
	while Time.get_ticks_msec() - u < secs * 1000.0:
		o = G.folk.brigade.ops.get(R.v.id, o)
		if o and f.call():
			return true
		await t.get_tree().physics_frame
	print("НЕ ДОЖДАЛСЯ ", what)
	return false
func hand(f: Callable) -> Person:
	for q: Variant in o.men:
		if is_instance_valid(q) and (q as Person).brain is Brigade.Hand and f.call((q as Person).brain, q):
			return q
	return null
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	R = load("res://tests/run_brigade.gd").new()
	if not await R.pick(t):
		print("НЕТ ДЕРЕВНИ")
		return
	P = G.player
	G.hud.visible = false
	G.sky.time = floorf(G.sky.time) + 0.42
	R.v.pails = 6
	var l: Dictionary = R.lean()
	P.set_physics_process(false)
	var x: Vector3 = l.x
	var side: Vector3 = l.side
	eye(x + side * 16.0 + Vector3(0, 6.0, 0), x + Vector3(0, 1.5, 0))
	await t.sec(8.0)
	G.fires.ignite_part(l.edge)
	R._burn(l.a, 2)
	await till(t, func() -> bool: return o.seen and o.fires.size() > 3, 30.0, "крика")
	await snap(t, "crik")
	# Цепочка с четырёх метров, сбоку: передают ведро.
	if await till(t, func() -> bool: return o.passed > 1 and o.spots.size() > 1 and hand(func(h: Brigade.Hand, _q: Person) -> bool: return h.hands == "full") != null, 60.0, "цепочки"):
		for k in 2:
			var q := hand(func(h: Brigade.Hand, _q: Person) -> bool: return h.hands == "full" and h.i < o.men.size() - 1)
			if q == null:
				q = o.men[o.men.size() / 2]
			look(q.global_position + Vector3(0, 1.0, 0), (o.spots[-1] - o.spots[0]).cross(Vector3.UP) if o.spots.size() > 1 else Vector3.RIGHT, 4.0, 0.7)
			await t.sec(0.6)
			await snap(t, "chain")
	if await till(t, func() -> bool: return not o.spots.is_empty() and not o.water.is_empty() and hand(func(h: Brigade.Hand, q: Person) -> bool: return h.hands == "empty" and h.task == "lift" and G.flat(q.global_position - o.spots[0]).length() < 1.5) != null, 25.0, "у колодца"):
		look((o.water.at as Vector3) + Vector3(0, 0.4, 0), (o.spots[0] - (o.water.at as Vector3)).cross(Vector3.UP), 4.0, 0.9)
		await t.sec(0.3)
		await snap(t, "well")
	if not o.over and await till(t, func() -> bool: return hand(func(h: Brigade.Hand, _q: Person) -> bool: return h.task == "quench") != null, 25.0, "вылили"):
		var q := hand(func(h: Brigade.Hand, _q: Person) -> bool: return h.task == "quench")
		look(q.global_position + Vector3(0, 1.2, 0), (o.front - q.global_position).cross(Vector3.UP), 4.0, 0.7)
		await t.sec(0.35)
		await snap(t, "pour")
	var hook := func() -> Array: return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Brigade.Hook and ((q as Person).brain as Brigade.Hook).task == "haul")
	if not o.over and await till(t, func() -> bool: return not hook.call().is_empty(), 40.0, "багров"):
		var q: Person = hook.call()[0]
		look((q.global_position + (l.roof as Vector3)) * 0.5 + Vector3(0, 1.8, 0), side, 6.0, 0.6)
		await t.sec(0.8)
		await snap(t, "roof")
	eye(x + side * 18.0 + Vector3(0, 9.0, 0), (x + (o.water.at if not o.water.is_empty() else x)) * 0.5 + Vector3(0, 0.5, 0))
	await t.sec(0.5)
	await snap(t, "all")
	await till(t, func() -> bool: return o.over, 150.0, "конца")
	eye(x + side * 14.0 + Vector3(0, 5.0, 0), x + Vector3(0, 1.5, 0))
	await t.sec(2.0)
	await snap(t, "end")
	print("СОСЕД ЦЕЛ ", G.folk.stands(R.v, l.b), ", дом ", G.folk.stands(R.v, l.a), ", в колодце ", Brigade.left(R.v, o.water.well) if o.water.has("well") else -1)
	P.set_physics_process(true)
	print("ГОТОВО x_fire")
