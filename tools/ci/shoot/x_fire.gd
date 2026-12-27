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
## Ничего не загораживает: ни дом, ни дерево, ни сноп под навесом.
func clear(to: Vector3, p: Vector3) -> bool:
	var w := (p - to).cross(Vector3.UP).normalized() * 0.5
	if G.world.top(p.x, p.z) > p.y - 1.0:
		return false
	for e: Vector3 in [Vector3.ZERO, w, -w, w * 3.0, w * -3.0, Vector3(0, -1.0, 0)]:
		if not G.ray(to.lerp(p, 0.12) + Vector3(0, 0.2, 0), p + e, G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE).is_empty():
			return false
	if to.distance_to(p) > 8.0:
		# Ель у самой камеры: ствол тонкий, а лапы закрывают полкадра.
		for e: Vector3 in [w * 4.0, w * -4.0, w * 7.0, w * -7.0]:
			if not G.ray(to.lerp(p, 0.45) + e, p + e, G.LAYER_TREE | G.LAYER_BUILD).is_empty() or not G.ray(to.lerp(p, 0.45) + e - Vector3(0, 1.8, 0), p + e - Vector3(0, 1.8, 0), G.LAYER_TREE).is_empty():
				return false
	return true
## Встать в far метрах от места, откуда его видно: сперва со стороны side.
func look(to: Vector3, side: Vector3, far: float, up: float) -> void:
	var s := (side * Vector3(1, 0, 1)).normalized()
	if s == Vector3.ZERO:
		s = Vector3.RIGHT
	for a: float in [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, PI, PI - 0.3, PI + 0.3, PI - 0.6, PI + 0.6, 1.3, -1.3, 1.6, -1.6]:
		var p := to + s.rotated(Vector3.UP, a) * far
		p.y = maxf(G.world.top(p.x, p.z) + 1.5, to.y + up)
		var shut := G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q.global_position + Vector3(0, 1.2, 0)).distance_to(p) < 2.4)
		# И никого между камерой и делом.
		var hid := G.folk.people.any(func(q: Variant) -> bool:
			if not is_instance_valid(q):
				return false
			var m: Vector3 = q.global_position + Vector3(0, 1.1, 0)
			return m.distance_to(to) > 1.1 and Geometry3D.get_closest_point_to_segment(m, p, to).distance_to(m) < 0.8)
		if not shut and not hid and clear(to, p):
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
	look((l.edge as Build.Piece).xf.origin + side * 1.0 + Vector3(0, 1.0, 0), side, 9.0, 1.5)
	await t.sec(0.4)
	await snap(t, "crik")
	# Что случится раньше, то и снимает.
	var hook := func() -> Array: return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Brigade.Hook and ((q as Person).brain as Brigade.Hook).task == "haul")
	var want := ["roof", "pour", "well", "chain", "line"]
	var u := Time.get_ticks_msec()
	while not want.is_empty() and not o.over and Time.get_ticks_msec() - u < 150000:
		await t.get_tree().physics_frame
		if o.spots.size() < 2 or o.water.is_empty():
			continue
		var across := (o.spots[-1] - o.spots[0]).cross(Vector3.UP)
		for k: String in want:
			var q: Person = null
			match k:
				"roof":
					q = hook.call()[0] if not hook.call().is_empty() else null
					var b := (q.brain as Brigade.Hook) if q else null
					if b and (b.p == null or b._k < 1.1):
						q = null  # снимаем, когда кровля уже подаётся
					if q:
						look((q.global_position + b.p.xf.origin) * 0.5 + Vector3(0, 0.9, 0), side, 4.5, 0.4)
				"pour":
					q = hand(func(h: Brigade.Hand, _q: Person) -> bool: return h.task == "quench")
					if q:
						look(q.global_position + Vector3(0, 1.2, 0), (o.front - q.global_position).cross(Vector3.UP), 4.0, 0.7)
				"well":
					q = hand(func(h: Brigade.Hand, m: Person) -> bool: return h.hands == "empty" and h.task == "lift" and G.flat(m.global_position - o.spots[0]).length() < 1.5)
					if q:
						look((o.water.at as Vector3) + Vector3(0, 0.4, 0), (q.global_position - (o.water.at as Vector3)).rotated(Vector3.UP, 1.2), 4.0, 0.9)
				"chain":
					q = hand(func(h: Brigade.Hand, _q: Person) -> bool: return h.hands == "full" and h.i > 0 and h.i < o.men.size() - 1)
					if q:
						look(q.global_position + Vector3(0, 1.0, 0), across, 4.0, 0.7)
				"line":
					q = o.men[o.men.size() / 2] if o.passed > 12 and o.men.size() > 4 and is_instance_valid(o.men[o.men.size() / 2]) else null
					if q:
						look((o.spots[0] + o.spots[-1]) * 0.5 + Vector3(0, 1.0, 0), across, 14.0, 7.0)
			if q:
				want.erase(k)
				if k == "pour":
					# Ждём, пока вода полетит или кровля сорвётся, и тогда время почти стоит: кадр ловит само дело.
					var had: int = o.thrown + o.torn * 1000
					var u2 := Time.get_ticks_msec()
					while o.thrown + o.torn * 1000 == had and Time.get_ticks_msec() - u2 < 6000:
						await t.get_tree().physics_frame
					Engine.time_scale = 0.1
					await t.get_tree().create_timer(0.16).timeout
				else:
					await t.sec(0.3)
				await snap(t, k)
				Engine.time_scale = 1.0
				break
	for k: String in want:
		print("НЕ ДОЖДАЛСЯ ", k)
	look((x + (o.water.at if not o.water.is_empty() else x)) * 0.5 + Vector3(0, 1.5, 0), side, 18.0, 9.0)
	await t.sec(0.5)
	await snap(t, "all")
	await till(t, func() -> bool: return o.over, 150.0, "конца")
	look(x + Vector3(0, 2.0, 0), side, 13.0, 4.0)
	await t.sec(2.0)
	await snap(t, "end")
	print("ДЕТАЛЕЙ у соседа ", Brigade.parts(R.v, l.b).size(), ", у горевшего ", Brigade.parts(R.v, l.a).size(), ", в колодце ", Brigade.left(R.v, o.water.well) if o.water.has("well") else -1)
	P.set_physics_process(true)
	print("ГОТОВО x_fire")
