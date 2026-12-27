extends RefCounted
## Люди не стоят друг в друге и во весь рост в шалаше: двое из одной точки расходятся (p), вечер у костра деревни (e),
## лагерь отряда вечером, ночью и утром (c); из ямы вылезают сами (y).


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pecy"
	for c: String in only:
		await call("_" + c, t)


func _gap(a: Person, b: Person) -> float:
	return G.flat(a.global_position - b.global_position).length()


func _p(t: Node) -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 2)[0]
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(t)
	await t.stand(o + Vector3(6, 0.4, 0))
	G.sky.time = floorf(G.sky.time) + 0.42
	var men: Array[Person] = []
	for i in 5:
		var q := Brain.spawn(v, 900 + i, "trader", o, Brain.new())
		q.global_position = o + Vector3(0, 0.2, 0)
		men.append(q)
	await t.sec(5.0)
	var least := 9.0
	for i in 5:
		for j in i:
			least = minf(least, _gap(men[i], men[j]))
	t.ok(least > 0.5, "пятеро из одной точки разошлись: ближе всего %.2f м" % least)
	var far := 0.0
	for q in men:
		far = maxf(far, G.flat(q.global_position - o).length())
	t.ok(far < 2.5, "но остались рядом: дальше всех %.1f м" % far)
	for q in men:
		G.folk.people.erase(q)
		q.queue_free()


func _kind(q: Person) -> String:
	return "%s№%d" % [(q.brain.get_script() as Script).get_global_name() if q.brain else "житель", q.index]


## Замер по всем парам раз в четверть секунды: [пар-замеров, слившихся (ближе 0,35 м), худший случай, замеров подряд, кто].
func _watch(t: Node, men: Callable, sec: float) -> Array:
	var n := 0
	var bad := 0
	var least := 9.0
	var hold := {}  # пара -> сколько замеров подряд вместе
	var long := 0
	var who := {}
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < sec * 1000.0:
		await t.sec(0.25)
		var all: Array = men.call()
		for i in all.size():
			for j in i:
				var a: Person = all[i]
				var b: Person = all[j]
				if a._lying or b._lying or absf(a.global_position.y - b.global_position.y) > 1.2 or not a._way.is_empty() or not b._way.is_empty():
					continue
				n += 1
				var g := _gap(a, b)
				var k := "%d:%d" % [a.get_instance_id(), b.get_instance_id()]
				if g < 0.35:
					bad += 1
					hold[k] = int(hold.get(k, 0)) + 1
					long = maxi(long, hold[k])
					if int(hold[k]) > 2:
						who["%s и %s: %s %s %s | %s %s %s, до дома %.1f и %.1f" % [_kind(a), _kind(b), a.role, a.state, a._steps.map(func(e: Dictionary) -> String: return e.do), b.role, b.state, b._steps.map(func(e: Dictionary) -> String: return e.do), a.global_position.distance_to(a.home), b.global_position.distance_to(b.home)]] = hold[k]
				else:
					hold.erase(k)
				least = minf(least, g)
	return [n, bad, least, long, who]


func _e(t: Node) -> void:
	var v := {}
	for q in G.folk.around(G.player.global_position, 14):
		if q.style == "wood" and not q.has("empty") and not Fate.holds(q):
			Ages.hurry(q)
			if int(q.pop) > 5:
				v = q
				break
	G.sky.time = floorf(G.sky.time) + 0.70
	await t.stand(t.ground(v.fire.x + 7, v.fire.z + 5) + Vector3(0, 0.6, 0))
	var men := func() -> Array: return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and q.is_inside_tree())
	await t.till(func() -> bool: return (men.call() as Array).size() > 4, 30.0)
	Engine.time_scale = 2.0
	await t.sec(20.0)
	G.sky.time = floorf(G.sky.time) + 0.79
	var most := [0]
	var fireside := func() -> Array:
		G.sky.time = minf(G.sky.time, floorf(G.sky.time) + 0.81)  # позже первые уже расходятся по домам
		most[0] = maxi(most[0], (men.call() as Array).filter(func(q: Person) -> bool: return q.state == "sit" and q.global_position.distance_to(v.fire) < 4.5).size())
		return men.call()
	# Кто рубил лес, тому до огня ещё идти.
	await t.till(func() -> bool:
		fireside.call()
		return most[0] > 1, 60.0)
	var w := await _watch(t, fireside, 35.0)
	print("    кто где: ", (men.call() as Array).map(func(q: Person) -> String: return "№%d %s, до огня %.0f, до игрока %.0f, цель %.0f, в работе %d, дорога %d, земля %s, час %.1f, путь %d" % [q.index, q.state, q.global_position.distance_to(v.fire), q.global_position.distance_to(G.player.global_position), q.global_position.distance_to(q._goal), q._steps.size(), q._way.size(), G.terrain.loaded(q.global_position), G.sky.hour(), q._path.size()]))
	print("    людей %d, у огня сидят %d, замеров %d, слились %d, ближе всего %.2f м, дольше всего %d замеров подряд" % [(men.call() as Array).size(), most[0], w[0], w[1], w[2], w[3]])
	t.ok(most[0] > 1, "вечером сидят у огня: %d" % most[0])
	t.ok(w[3] < 6 and float(w[1]) < 0.01 * maxf(1.0, float(w[0])), "не сидят и не стоят друг в друге: %d из %d %s" % [w[1], w[0], w[4]])
	G.sky.time = floorf(G.sky.time) + 0.86
	w = await _watch(t, men, 25.0)
	Engine.time_scale = 1.0
	t.ok(w[3] < 6 and float(w[1]) < 0.01 * maxf(1.0, float(w[0])), "и дома тоже: %d из %d %s" % [w[1], w[0], w[4]])


func _c(t: Node) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(t)
	await t.stand(o + Vector3(0, 0.4, 0))
	var s := G.folk.squad
	s.mates.clear()
	var v: Dictionary = G.folk.around(o, 2)[0]
	G.sky.time = floorf(G.sky.time) + 0.36
	for i in 6:
		s.mates.append({"village": v.id, "index": 40 + i, "name": "Мирон%d" % i, "trade": ["cook", "build", "wood", "hunt", "mine", "guard"][i], "role": "", "job": "own", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(o), "post": G.arr(o), "since": G.sky.time, "near": G.sky.time})
	await t.sec(1.0)
	s.make_camp(t.ground(o.x + 5, o.z))
	s.store = {"log": 30, "bread": 60, "plank": 60, "fiber": 60, "stone": 40, "stick": 40}
	Engine.time_scale = 4.0
	await t.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.6)
		for m: Dictionary in s.mates:
			m.near = G.sky.time
		return s.camp.get("fire", false) and int(s.camp.huts) >= 2 and s._camp_next().is_empty(), 60.0)
	t.ok(int(s.camp.huts) >= 2, "шалаши стоят: %d" % int(s.camp.huts))
	var men := func() -> Array: return s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Variant) -> bool: return q != null)
	var bad := [0, 0, ""]
	var look := func() -> void:
		for q: Person in men.call():
			var r := Detour.hut_at(q.global_position, -0.1)
			if r.is_empty():
				continue
			bad[1] += 1
			if not q._lying and q.state != "sit" and not (q._under and q.state == "idle") and q._duck < 0.55:
				bad[0] += 1
				bad[2] = "%s %s %.2f" % [q.state, q._steps.map(func(e: Dictionary) -> String: return e.do), q._duck]
	var worst := 0
	var close := 9.0
	var pairs := {}
	for e: Array in [[0.90, 14.0, "вечер"], [0.98, 14.0, "ночь"], [1.24, 16.0, "утро"]]:
		G.sky.time = floorf(G.sky.time) + float(e[0])
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < float(e[1]) * 1000.0:
			var w := await _watch(t, men, 0.6)
			worst = maxi(worst, int(w[3]))
			close = minf(close, float(w[2]))
			pairs.merge(w[4])
			look.call()
		print("    %s: %s" % [e[2], (men.call() as Array).map(func(q: Person) -> String: return q.state)])
	Engine.time_scale = 1.0
	t.ok(bad[1] > 0 and bad[0] <= bad[1] / 20, "в шалаше лежат, сидят или согнуты: во весь рост %d из %d %s" % bad)
	t.ok(worst < 3, "в лагере не стоят друг в друге: ближе всего %.2f м %s" % [close, pairs])
	s.mates.clear()
	s.camp = {}


class Walks extends Brain:
	var to_ := Vector3.ZERO

	func drive(q: Person, _dt: float) -> Array:
		var d := Brain.to(q, to_)
		q.state = "walk" if d.length() > 1.0 else "idle"
		return [d.normalized(), 1.6 if d.length() > 1.0 else 0.0]


## Яма глубже человеческого роста с отвесными стенками: вылезает и идёт дальше.
func _y(t: Node) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(t)
	await t.stand(o + Vector3(0, 0.4, 7))
	var c: Vector3 = t.ground(o.x, o.z)
	for k in 5:
		for i in 4:
			var a := i * TAU / 4.0
			G.world.dig(c + Vector3(cos(a) * 0.5, 0.2 - k * 0.6, sin(a) * 0.5), 0.8, 0.98, 1.0)
	var d: Dictionary = G.world.dig(c - Vector3(0, 2.0, 0), 0.8, 0.98, 1.0)
	Mine._dig(c - Vector3(0, 1.0, 0), 1.0, {"dirt": 0.0, "stone": 0, "ore": 0})
	G.terrain.refresh(d)
	await t.sec(3.0)
	var b := Walks.new()
	b.to_ = t.ground(o.x + 14.0, o.z)
	var v: Dictionary = G.folk.around(o, 2)[0]
	var low: float = G.world.top(c.x, c.z)
	var q := Brain.spawn(v, 960, "farmer", Vector3(c.x, low + 0.1, c.z), b)
	q.global_position = Vector3(c.x, low + 0.1, c.z)
	print("    глубина ямы %.1f м" % (c.y - low))
	var jump := [0.0, q.global_position]
	var out: bool = await t.till(func() -> bool:
		jump[0] = maxf(jump[0], (jump[1] as Vector3).distance_to(q.global_position))
		jump[1] = q.global_position
		return G.flat(q.global_position - b.to_).length() < 2.0, 60.0)
	print("    где он: от середины %.1f м, ниже края на %.1f, на земле %s, шаг %s, застрял %.1f, путь %d, рельеф под ним %.1f" % [G.flat(q.global_position - c).length(), c.y - q.global_position.y, q.is_on_floor(), q.state, q._stuck, q._path.size(), c.y - G.world.top(q.global_position.x, q.global_position.z)])
	t.ok(c.y - low > 1.6 and out, "вылез из ямы и дошёл: осталось %.1f м" % G.flat(q.global_position - b.to_).length())
	t.ok(float(jump[0]) < 1.5, "без скачков: за кадр не больше %.2f м" % float(jump[0]))
	G.folk.people.erase(q)
	q.queue_free()
