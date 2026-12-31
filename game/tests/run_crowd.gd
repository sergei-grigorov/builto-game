extends RefCounted
## Люди не стоят друг в друге и во весь рост в шалаше: разбор пары по случаям (n), двое из одной точки расходятся (p), вечер у костра деревни (e),
## лагерь отряда вечером, ночью и утром (c); из ямы вылезают сами (y);
## колодец: сперва кольцо, потом шахта, а упавший вылезает по лестнице (w); яму на дороге обходят (h).


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "npecywh"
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


var _hist := {}  # человек -> последние замеры, четыре на секунду
var _tale := {}  # слившаяся пара -> как сходились


func _note(q: Person) -> void:
	var h: Array = _hist.get_or_add(q.get_instance_id(), [])
	var hut := Detour.hut_at(q.global_position, 0.3)
	h.append({"p": q.global_position, "s": "%s%s%s%s%s, цель %s%s, сторонится %s" % [q.state, " [%s]" % q._steps[0].do if not q._steps.is_empty() else "", " лезет" if not q._way.is_empty() else "", " ждёт очереди" if q._queued else "", " у шалаша" if not hut.is_empty() else "", q._path_to.snappedf(0.1), " поворот %s" % q._path[0].snappedf(0.1) if q._path.size() > 1 else "", q._crowd.snappedf(0.1)]})
	if h.size() > 16:
		h.pop_front()


## Последние три секунды двоих, пока не слились: где был каждый, что делал, куда шёл и сколько было между ними.
func _story(a: Person, b: Person) -> void:
	var k := "%s и %s" % [_kind(a), _kind(b)]
	if _tale.has(k) and Time.get_ticks_msec() - int(_tale[k]) < 20000:
		return
	_tale[k] = Time.get_ticks_msec()
	var x: Array = _hist[a.get_instance_id()]
	var y: Array = _hist[b.get_instance_id()]
	print("    СЛИЛИСЬ %s, час %.2f, до игрока %.1f, огонь %s:" % [k, G.sky.hour(), a.global_position.distance_to(G.player.global_position), str((G.folk.squad.camp.at as Vector3).snappedf(0.1)) if not G.folk.squad.camp.is_empty() else "-"])
	for i in mini(x.size(), y.size()):
		var e: Dictionary = x[x.size() - mini(x.size(), y.size()) + i]
		var f: Dictionary = y[y.size() - mini(x.size(), y.size()) + i]
		print("      %.2f м | %s %s | %s %s" % [G.flat((e.p as Vector3) - (f.p as Vector3)).length(), (e.p as Vector3).snappedf(0.1), e.s, (f.p as Vector3).snappedf(0.1), f.s])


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
		for q: Person in all:
			_note(q)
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
					if int(hold[k]) == 3:
						_story(a, b)
					if int(hold[k]) > 2:
						who["%s и %s: %s %s %s | %s %s %s, до дома %.1f и %.1f, до игрока %.1f, цели врозь на %.1f, поворотов %d и %d, час %.1f" % [_kind(a), _kind(b), a.role, a.state, a._steps.map(func(e: Dictionary) -> String: return e.do), b.role, b.state, b._steps.map(func(e: Dictionary) -> String: return e.do), a.global_position.distance_to(a.home), b.global_position.distance_to(b.home), a.global_position.distance_to(G.player.global_position), a._path_to.distance_to(b._path_to), a._path.size(), b._path.size(), G.sky.hour()]] = hold[k]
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
	var v: Dictionary = G.folk.around(o, 6)[-1]  # издалека: здешние ночью ушли бы спать домой, а не в шалаш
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


## Разбор по случаям: двоих ставят в исходные точки и смотрят, разводит ли их что-нибудь. Печатает каждый шаг, пока они вместе.
func _n(t: Node) -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 2)[0]
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(t)
	await t.stand(o + Vector3(0, 0.4, 9))
	G.sky.time = floorf(G.sky.time) + 0.42
	# [что, где первый, куда, где второй, куда, скорость второго, занятие второго]
	for c: Array in [
			["в одну точку с разных сторон", Vector3(-4, 0, -1.2), Vector3(3, 0, 0), Vector3(-4, 0, 1.2), Vector3(3, 0, 0), 1.6, "walk"],
			["бок о бок к соседним местам", Vector3(-4, 0, 0), Vector3(4, 0, -0.45), Vector3(-4.1, 0, 0.1), Vector3(4, 0, 0.45), 1.6, "walk"],
			["догоняет", Vector3(-3, 0, 0), Vector3(6, 0, 0), Vector3(-4, 0, 0), Vector3(6, 0, 0.1), 2.4, "walk"],
			["навстречу", Vector3(-4, 0, 0), Vector3(5, 0, 0), Vector3(4, 0, 0), Vector3(-5, 0, 0), 1.6, "walk"],
			["мимо сидящего", Vector3(-4, 0, 0), Vector3(4, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, 0), 0.0, "sit"],
			["мимо занятого делом", Vector3(-4, 0, 0), Vector3(4, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, 0), 0.0, "work"],
			["оба стоят в одной точке за делом", Vector3(0, 0, 0), Vector3(0, 0, 0), Vector3(0.05, 0, 0), Vector3(0.05, 0, 0), 0.0, "work"],
			["оба сидят в одной точке", Vector3(0, 0, 0), Vector3(0, 0, 0), Vector3(0.05, 0, 0), Vector3(0.05, 0, 0), 0.0, "sit"]]:
		for fast: float in [1.0, 4.0]:
			var men: Array[Person] = []
			for i in 2:
				var b := Doer.new()
				b.to_ = t.ground(o.x + (c[2 + i * 2] as Vector3).x, o.z + (c[2 + i * 2] as Vector3).z)
				b.sp = 1.6 if i == 0 else float(c[5])
				b.what = str(c[6]) if i == 1 or (c[1] as Vector3) == Vector3.ZERO else "walk"
				var q := Brain.spawn(v, 940 + i, "trader", o, b)
				q.global_position = t.ground(o.x + (c[1 + i * 2] as Vector3).x, o.z + (c[1 + i * 2] as Vector3).z) + Vector3(0, 0.1, 0)
				q.reset_physics_interpolation()
				men.append(q)
			Engine.time_scale = fast
			var hold := 0
			var most := 0
			var least := 9.0
			var steps := PackedStringArray()
			for k in 28:
				await t.sec(0.25)
				var a := men[0]
				var b := men[1]
				var g := _gap(a, b)
				least = minf(least, g)
				hold = hold + 1 if g < 0.35 else 0
				most = maxi(most, hold)
				if g < 0.8 and steps.size() < 12:
					steps.append("%.2f м, врозь вдоль %.2f поперёк %.2f, шаг %.1f и %.1f, поворот %.0f и %.0f град, сторонятся %s %s" % [g, absf(a.global_position.x - b.global_position.x), absf(a.global_position.z - b.global_position.z), a.velocity.length(), b.velocity.length(), rad_to_deg(a._yaw), rad_to_deg(b._yaw), a._crowd.snappedf(0.1), b._crowd.snappedf(0.1)])
			Engine.time_scale = 1.0
			t.ok(most < 3, "%s, время x%d: слиты %d замеров подряд, ближе всего %.2f м" % [c[0], int(fast), most, least])
			if most >= 1:
				print("      ", "\n      ".join(steps))
			for q in men:
				G.folk.people.erase(q)
				q.queue_free()
			await t.sec(0.2)
	# Игрок стоит у самого места и не уходит, как пленный у костра: ждут его недолго, а не до утра.
	for c: Array in [["место в шаге за игроком", 1.1], ["место в полушаге перед ним", -0.9], ["игрок на самом месте", 0.0]]:
		await t.stand(o + Vector3(0, 0.4, 0))
		var b := Doer.new()
		b.polite = true
		b.to_ = t.ground(o.x + float(c[1]), o.z)
		var q := Brain.spawn(v, 940, "trader", o, b)
		q.global_position = t.ground(o.x - 5.0, o.z + 0.3) + Vector3(0, 0.1, 0)
		q.reset_physics_interpolation()
		var near := 0.4 if float(c[1]) != 0.0 else 1.0
		var late := 0.0
		while late < 25.0 and G.flat(q.global_position - b.to_).length() > near + 0.1:
			await t.sec(0.25)
			late += 0.25
		t.ok(late < 20.0, "%s: дошёл за %.0f с, до места %.2f м, до игрока %.2f м" % [c[0], late, G.flat(q.global_position - b.to_).length(), G.flat(q.global_position - G.player.global_position).length()])
		G.folk.people.erase(q)
		q.queue_free()
		await t.sec(0.2)


## Идёт к месту, а там стоит, сидит или работает.
class Doer extends Brain:
	var to_ := Vector3.ZERO
	var sp := 1.6
	var what := "walk"

	func drive(q: Person, _dt: float) -> Array:
		var d := Brain.to(q, to_)
		if sp > 0.0 and d.length() > 0.4:
			q.state = "walk"
			return [d.normalized(), sp]
		task = "hew" if what == "work" else ""
		q.state = "sit" if what == "sit" else "work" if what == "work" else "idle"
		return [Vector3.ZERO, 0.0]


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
	var jump := [0.0, q.global_position, "", ""]
	var out: bool = await t.till(func() -> bool:
		var far: float = (jump[1] as Vector3).distance_to(q.global_position)
		# Как он жил до скачка и после: иначе не узнать, вытолкнуло его из стены, сошёл ли с дорожки или переставили.
		var how := "от середины %.2f, ниже края %.2f, на полу %s, у стены %s, дорожка %d, по высотам %.1f, скорость %s, порода у пояса %.2f" % [G.flat(q.global_position - c).length(), c.y - q.global_position.y, q.is_on_floor(), q.is_on_wall(), q._way.size(), q._thin, q.velocity.snappedf(0.1), G.world.density(q.global_position + Vector3(0, 0.5, 0))]
		if far > float(jump[0]):
			jump[0] = far
			jump[2] = "сдвиг %s; было: %s; стало: %s" % [(q.global_position - (jump[1] as Vector3)).snappedf(0.01), jump[3], how]
		jump[1] = q.global_position
		jump[3] = how
		return G.flat(q.global_position - b.to_).length() < 2.0, 60.0)
	print("    где он: от середины %.1f м, ниже края на %.1f, на земле %s, шаг %s, застрял %.1f, путь %d, рельеф под ним %.1f" % [G.flat(q.global_position - c).length(), c.y - q.global_position.y, q.is_on_floor(), q.state, q._stuck, q._path.size(), c.y - G.world.top(q.global_position.x, q.global_position.z)])
	t.ok(c.y - low > 1.6 and out, "вылез из ямы и дошёл: осталось %.1f м" % G.flat(q.global_position - b.to_).length())
	print("    самый большой сдвиг за кадр %.3f м: %s" % [jump[0], jump[2]])
	t.ok(float(jump[0]) < 1.5, "без скачков: за кадр не больше %.2f м" % float(jump[0]))
	G.folk.people.erase(q)
	q.queue_free()


class Strolls extends Walks:
	func drive(q: Person, _dt: float) -> Array:
		var d := Brain.to(q, to_)
		q.state = "walk" if d.length() > 1.0 else "idle"
		return [d, 1.6 if d.length() > 1.0 else 0.0]


## Яма прямо на дороге: обходят край, а не идут сквозь пустоту. По мосткам через неё - идут.
func _h(t: Node) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(t)
	await t.stand(o + Vector3(0, 0.4, 8))
	var c: Vector3 = t.ground(o.x, o.z)
	for k in 5:
		for i in 6:
			var a := i * TAU / 6.0
			G.terrain.dig(c + Vector3(cos(a) * 0.9, 0.2 - k * 0.6, sin(a) * 0.9), 0.8, 0.98)
	await t.sec(3.0)
	t.ok(G.world.top(c.x, c.z) < c.y - 2.0, "яма на дороге: глубина %.1f м" % (c.y - G.world.top(c.x, c.z)))
	var b := Strolls.new()
	b.to_ = t.ground(c.x + 7.0, c.z + 0.3)
	var q := Brain.spawn(G.folk.around(o, 2)[0], 940, "trader", c, b)
	q.global_position = t.ground(c.x - 7.0, c.z) + Vector3(0, 0.1, 0)
	q.inbound = Vector3.INF
	var box := {"low": 9.0, "near": 9.0}
	var there: bool = await t.till(func() -> bool:
		box.low = minf(box.low, q.global_position.y - c.y)
		box.near = minf(box.near, G.flat(q.global_position - c).length())
		return G.flat(q.global_position - b.to_).length() < 1.6, 40.0)
	t.ok(there and float(box.low) > -0.8, "яму обошёл: дошёл %s, ниже всего %.1f м, ближе всего к середине %.1f м, следов %d" % [there, box.low, box.near, Pits.near(q.global_position, t.ground(c.x - 7.0, c.z)).size()])
	# Канава наискось. Стоит на твёрдом углу между её концами, а идти через неё: берёт вокруг, а не прыгает. Прежде за канаву отвечал один
	# прямоугольник, угол входил в него, и стоявшего там считали уже сидящим в яме.
	for k in 5:
		for i in range(-5, 6):
			G.terrain.dig(c + Vector3(i * 0.6, 0.2 - k * 0.6, i * 0.6), 0.8, 0.98)
	await t.sec(4.0)
	for d: float in [1.0, -1.0]:
		q._path.clear()
		q.velocity = Vector3.ZERO
		q.global_position = t.ground(c.x + 2.1 * d, c.z - 2.1 * d) + Vector3(0, 0.1, 0)
		q._yaw = atan2(-d, d)  # спиной к канаве
		b.to_ = t.ground(c.x - 5.0 * d, c.z + 5.0 * d)
		box.low = 9.0
		there = await t.till(func() -> bool:
			box.low = minf(box.low, q.global_position.y - c.y)
			return G.flat(q.global_position - b.to_).length() < 1.6, 40.0)
		t.ok(there and float(box.low) > -0.8, "с угла канаву тоже обошёл: дошёл %s, ниже всего %.1f м" % [there, box.low])
	G.folk.people.erase(q)
	q.queue_free()


## Колодец строят при игроке: открытой ямы не бывает, под шахтой цельная земля, упавшего крышей не накрывают.
func _w(t: Node) -> void:
	var P := G.player
	var F := G.folk
	var v := {}
	for q in F.around(P.global_position, 3):
		if q.style in ["wood", "stone"] and not q.has("empty") and not Fate.holds(q) and not q.get("city", false):
			Ages.hurry(q)
			v = q
			break
	G.sky.time = floorf(G.sky.time) + 0.42
	await t.stand(t.open((v.fire as Vector3) + Vector3(6, 0, 4)))
	await t.sec(8.0)
	F._finish(v)
	v.pop = maxi(10, int(v.pop))
	F._people(v)
	F.force = "well"
	F._start_next(v)
	F.force = ""
	var at := G.vec(v.plots[-1])
	t.ok(v.done[-1] == "well" and at.distance_to(v.fire) > 5.0 and Folk.firm(at, 1.3, 7.0), "под колодцем цельная земля: %s, до костра %.0f м" % [at.snappedf(0.1), at.distance_to(v.fire)])
	t.ok(v.has("pit") and G.world.top(at.x, at.z) > at.y - 1.0, "место размечено, а ямы ещё нет")
	if v.get("crew"):
		(v.crew as Crew).begin("well")
	var stones := func() -> int:
		return Array(G.build.structure.near(at + Vector3(0, 0.5, 0), 1.7)).filter(func(id: int) -> bool: return G.build.parts.has(id) and G.build.parts[id].item == "block").size()
	var rungs := func() -> int:
		return Array(G.build.structure.near(at - Vector3(0, 2.0, 0), 4.0)).filter(func(id: int) -> bool: return G.build.parts.has(id) and G.build.parts[id].item == "ladder").size()
	var bare := [0, 0]
	await t.stand(t.open(at + Vector3(7, 0, 0)))
	Engine.time_scale = 4.0
	var day := func() -> void:
		G.sky.time = floorf(G.sky.time) + 0.42
		P.food = 90.0
		P.thirst = 90.0
		if v.get("crew"):
			(v.crew as Crew).pile = 60.0
	await t.till(func() -> bool:
		day.call()
		if G.world.top(at.x, at.z) < at.y - 0.8:
			bare[1] += 1
			bare[0] += int(int(stones.call()) < 22)
		return not v.has("pit"), 240.0)
	t.ok(not v.has("pit") and bare[1] > 0 and bare[0] == 0, "шахту выкопали внутри кольца: камней %d, без кольца замеров %d из %d" % [stones.call(), bare[0], bare[1]])
	# Упал. Лестницу опускают, крышу над ним не кладут.
	P.global_position = at - Vector3(0, 3.6, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	var low: bool = await t.till(func() -> bool:
		day.call()
		return int(rungs.call()) >= 6, 120.0)
	await t.sec(6.0)
	t.ok(low and P.global_position.y < at.y - 1.0, "упавшему опустили лестницу: ступеней %d, игрок на %.1f м" % [rungs.call(), P.global_position.y - at.y])
	t.ok((v.queue as Array).any(func(e: Array) -> bool: return e[0] == "wellhead"), "крышу над ним не ставят")
	Engine.time_scale = 1.0
	var d := Basis(Vector3.UP, atan2(at.x - v.p.x, at.z - v.p.z)) * Vector3(0, 0, -1)
	var out: bool = await t.till(func() -> bool:
		P.energy = 100.0
		P.pitch = 0.0
		P.yaw = atan2(-d.x, -d.z)
		P.stick = Vector2(0, -1)
		return P.global_position.y > at.y - 0.6 and G.flat(P.global_position - at).length() > 1.3, 25.0)
	P.stick = Vector2.ZERO
	t.ok(out, "вылез сам: %s от середины, лезет %s" % [(P.global_position - at).snappedf(0.1), P.climbing])
	if not out:
		P.global_position = at + Vector3(6, 1, 0)
	Engine.time_scale = 4.0
	await t.till(func() -> bool:
		day.call()
		return (v.queue as Array).is_empty(), 120.0)
	Engine.time_scale = 1.0
	t.ok((v.queue as Array).is_empty(), "и колодец достроили: осталось %d" % (v.queue as Array).size())
