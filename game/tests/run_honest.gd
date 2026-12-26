extends RefCounted
## По-честному: люди не возникают, не тают и не прыгают на глазах. Арг: g - дело кончено рядом с игроком, s - позвали туда, куда
## игрок смотрит, v - дорога в деревню и обратно, d - день в деревне, c - уходящие не копятся, m - проводы
## погибшего от носилок до креста, o - старик умер во сне.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = floorf(G.sky.time) + 0.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gscvd"
	var v := G.folk.around(G.player.global_position, 1, true)[0]
	if only.contains("v"):
		await _road(v)
	await _stand(v)
	if only.contains("g"):
		await _gone(v)
	if only.contains("s"):
		await _called(v)
	if only.contains("c"):
		await _many(v)
	if only.contains("m"):
		await _mourn(v, false)
	if only.contains("o"):
		await _mourn(v, true)
	if only.contains("d"):
		await _day(v)


func _clean(what: String) -> void:
	var g: Node = T.guard
	T.ok(g.bad.is_empty(), "%s: никто не возник, не пропал и не прыгнул %s %s" % [what, g.kinds, g.bad.slice(0, 6)])
	g.bad.clear()
	g.kinds.clear()


func _face(p: Vector3) -> void:
	var d := p - G.player.global_position
	if d.length() > 0.5:
		G.player.yaw = atan2(-d.x, -d.z)
		G.player.pitch = -0.08


## На площади, лицом к костру.
func _stand(v: Dictionary) -> void:
	T.guard.on = false
	await T.stand(T.open((v.fire as Vector3) + Vector3(7, 0, 4)))
	_face(v.fire)
	await T.sec(7.0)
	T.guard.on = true
	await T.sec(1.0)
	_clean("пришёл")


func _watch(sec: float, until := Callable()) -> bool:
	var t := 0.0
	while t < sec:
		await T.get_tree().physics_frame
		t += 1.0 / 60.0
		G.player.health = 100.0
		G.player.food = 90.0
		G.player.thirst = 90.0
		if until.is_valid() and until.call():
			return true
	return false


## Пришлый стоит перед игроком, и дело его кончено: уходит ногами в дом.
func _gone(v: Dictionary) -> void:
	Engine.time_scale = 3.0
	var p: Vector3 = T.open(v.fire + Vector3(2, 0, -3))
	T.guard.on = false
	var b := Brain.new()
	var q := Brain.spawn(v, 960, "farmer", p, b, true)
	await T.sec(1.0)
	T.guard.on = true
	b.done = true
	var from := q.global_position
	await T.sec(1.0)
	T.ok(is_instance_valid(q) and q.brain is Leaver, "дело кончено, а человек ещё здесь и уходит")
	var far := [0.0, q.global_position]
	print("    идёт в дом: %s, до порога %.0f м" % [q.brain.get("door"), G.flat(q.brain.get("goal") - from).length()])
	var ref: WeakRef = weakref(q)
	var ok := await _watch(240.0, func() -> bool:
		if ref.get_ref() == null or not is_instance_valid(q) or q.is_queued_for_deletion():
			return true
		_face(q.global_position)
		far[0] = G.flat(q.global_position - from).length()
		far[1] = q.global_position
		return false)
	T.ok(ok and float(far[0]) > 4.0, "ушёл с глаз, прошёл %.0f м, пропал в %.0f м от игрока%s" % [far[0], (far[1] as Vector3).distance_to(G.player.global_position), "" if ok else ", не ушёл: %s %s" % [far[1], q.brain.get("_in")]])
	Engine.time_scale = 1.0
	_clean("уход")


## Позвали прямо туда, куда смотрит игрок: приходит ногами.
func _called(v: Dictionary) -> void:
	Engine.time_scale = 3.0
	var doors := 0
	for d: Vector3 in G.folk.dwellings(v):
		var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
		print("    дом %s в %.0f м: дверь %s, комнаты не видно %s, внутри %s" % [d.snappedf(0.1), d.distance_to(v.fire), not g.is_empty(), Rim.hidden(d + Vector3(0, 0.4, 0)), not g.is_empty() and Doorway.inside(g, d + Vector3(0, 0.45, 0))])
		doors += int(not g.is_empty())
	T.ok(doors > 0, "в деревне есть дома с дверью: %d" % doors)
	for i in 3:
		var p: Vector3 = T.open(v.fire + Vector3(3.0 - i * 3.0, 0, 3.0))
		_face(p)
		await T.sec(0.4)
		var b := Brain.new()
		var q := Brain.spawn(v, 961 + i, "farmer", p, b)
		var from := q.global_position
		T.ok(G.flat(from).distance_to(G.flat(p)) > 2.0 and Rim.hidden(from), "%d: вышел за %.0f м, из дома %s" % [i, from.distance_to(p), q._exit])
		var ok := await _watch(150.0, func() -> bool: return G.flat(q.global_position).distance_to(G.flat(p)) < 1.4)
		T.ok(ok, "и дошёл: до места %.1f м" % G.flat(q.global_position).distance_to(G.flat(p)))
		b.done = true
		var again := Brain.new()
		await T.sec(1.0)
		if is_instance_valid(q) and q.brain is Leaver:
			var o := Brain.spawn(v, 961 + i, "farmer", p, again)
			T.ok(o == q, "позвали снова - вернулся тот же")
			again.done = true
	Engine.time_scale = 1.0
	_clean("пришли по зову")


## Два десятка дел подряд: уходящие не копятся, и кадр не дорожает.
func _many(v: Dictionary) -> void:
	Engine.time_scale = 3.0
	await _watch(60.0)
	var was := G.folk.people.size()
	var most := 0
	for i in 24:
		var b := Brain.new()
		Brain.spawn(v, 970 + i, "farmer", v.fire + Vector3(cos(i) * 4.0, 0, sin(i) * 4.0), b)
		await _watch(3.0)
		b.done = true
		most = maxi(most, G.folk.people.size())
	var t := 0.0
	while t < 200.0 and G.folk.people.size() > was + 2:
		await _watch(5.0)
		t += 5.0
	T.ok(G.folk.people.size() <= was + 2, "разошлись: было %d, самое большее %d, стало %d через %.0f с" % [was, most, G.folk.people.size(), t])
	Engine.time_scale = 1.0
	_clean("толпа")


## Пешком к деревне и мимо: люди выходят из домов, а не вырастают у костра.
func _road(v: Dictionary) -> void:
	var out: Vector3 = Vector3.INF
	for i in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24.0)
		var o: Vector3 = v.p + d * 130.0
		if G.world.water_level(o.x, o.z) < -900.0 and not Ford.crosses(o, v.p) and not Rim.hill(o + Vector3(0, G.world.top(o.x, o.z) - o.y + 1.6, 0), v.fire + Vector3(0, 1, 0)):
			out = o
			break
	if out == Vector3.INF:
		print("    открытой дороги к деревне нет")
		return
	T.guard.on = false
	await T.stand(T.ground(out.x, out.z) + Vector3(0, 0.3, 0))
	await T.sec(8.0)
	T.guard.on = true
	var P := G.player
	P.set_physics_process(false)
	var a := P.global_position
	var b: Vector3 = T.ground(v.fire.x + 7.0, v.fire.z + 4.0)
	for back: bool in [false, true]:
		var len := G.flat(b - a).length()
		var k := 0.0
		while k < len:
			await T.get_tree().physics_frame
			k += 5.0 / 60.0
			var o := (b if back else a).lerp(a if back else b, minf(1.0, k / len))
			P.global_position = Vector3(o.x, maxf(G.world.top(o.x, o.z), P.global_position.y - 0.2) + 0.05, o.z)
			_face(v.fire)
		await _watch(6.0)
		_clean("отошёл, глядя на деревню" if back else "подошёл")
	P.set_physics_process(true)


## Сутки у костра: утро, дела, таверна, сон.
func _day(v: Dictionary) -> void:
	Engine.time_scale = 4.0
	for h: float in [6.0, 10.0, 14.0, 19.0, 23.0]:
		G.sky.time = floorf(G.sky.time) + h / 24.0 + (1.0 if h == 6.0 else 0.0)
		for i in 8:
			_face(v.fire + Vector3(cos(i * 0.8), 0, sin(i * 0.8)) * 20.0)
			await _watch(6.0)
		_clean("в %.0f часов" % h)
	Engine.time_scale = 1.0


## Погибшего выносят и хоронят на глазах: каждый шаг видно, сам собой никто не пропадает.
func _mourn(v: Dictionary, asleep: bool) -> void:
	var F := G.folk
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	var g := Graves.book(v)
	T.ok(await T.till(func() -> bool: return g.has("p"), 30.0), "кладбище размечено")
	await _watch(5.0)
	var free := F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.guest and not q.kid and not q.dead and q.index != Elder.chief(v))
	free.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_to(G.player.global_position) < b.global_position.distance_to(G.player.global_position))
	T.ok(free.size() >= 4, "людей хватает: %d" % free.size())
	var q: Person = free[0]
	var name := q.pname
	var n := (g.list as Array).filter(func(e: Dictionary) -> bool: return int(e.k) >= 0).size()
	if asleep:
		q._drop_steps()
		q.global_position = q.home
		q.state = "sleep"
		await T.sec(1.0)
		T.ok(q._lying, "%s спит" % name)
		F.graves.fresh = {}
		Kin.die(v, q.index, "age")
		F.farewell.fall(q, F.graves.fresh, true)
		q.dead = true
		F.people.erase(q)
		q.queue_free()
	else:
		q.hurt(999.0, q.global_position, null)
	T.ok(F.farewell.list.size() == 1, "%s лежит" % name)
	if F.farewell.list.is_empty():
		return
	var r: Farewell.Rite = F.farewell.list[0]
	Engine.time_scale = 4.0
	var saw := []
	var last := ["", 0.0, r.global_position]
	var jump := [0.0]
	var ref: WeakRef = weakref(r)
	var t := [0.0]
	var ok := await _watch(700.0, func() -> bool:
		t[0] += 1.0 / 60.0
		if ref.get_ref() == null or (ref.get_ref() as Node).is_queued_for_deletion():
			return true
		var o := ref.get_ref() as Farewell.Rite
		if o.stage != last[0]:
			print("    %s с %.0f, %.1f м от игрока, рук %d" % [o.stage, t[0], o.global_position.distance_to(G.player.global_position), o.hands.size()])
			saw.append(o.stage)
			last[0] = o.stage
		jump[0] = maxf(jump[0], o.global_position.distance_to(last[2]))
		last[2] = o.global_position
		var me := G.player.global_position
		var d := (o.global_position - me) * Vector3(1, 0, 1)
		if d.length() > 9.0:
			var p := me + d.normalized() * 0.03
			G.player.global_position = Vector3(p.x, maxf(G.world.top(p.x, p.z) + 0.05, me.y - 0.05), p.z)
		_face(o.global_position)
		return o.stage in ["left"])
	T.ok(ok, "проводы дошли до конца: %s" % str(saw))
	T.ok(["call", "lay", "carry", "lower", "fill", "cross", "stand"].all(func(s: String) -> bool: return s in saw), "всё по порядку, на глазах")
	T.ok(float(jump[0]) < 1.2, "носилки не прыгали: %.2f м" % jump[0])
	T.ok((g.list as Array).filter(func(e: Dictionary) -> bool: return int(e.k) >= 0).size() == n + 1, "крест на кладбище прибавился")
	await _watch(20.0)
	T.ok(not F.people.any(func(o: Person) -> bool: return is_instance_valid(o) and (o.brain is Farewell.Hand or o.poles != 0)), "все разошлись по своим делам")
	Engine.time_scale = 1.0
	_clean("проводы")
