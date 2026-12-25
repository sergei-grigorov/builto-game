class_name Kitchen
## Готовка жителей и отряда: у свободной печи, плиты, очага или вертела. Все заняты - разводят рядом свой костёр с вертелом,
## готовят, снимают и заливают его; кострище потом зарастает. Еда жарится на том же огне и по тем же правилам, что у игрока.

const GOOD: Array[String] = ["hearth", "campfire", "stove", "oven_range", "oven_big", "oven_small"]
const HOURS: Array = [[6.2, 7.6], [11.2, 13.0], [17.2, 19.4]]


## Время ли готовить: номер приёма пищи или -1.
static func meal() -> int:
	var h := G.sky.hour()
	for i in HOURS.size():
		if h > float(HOURS[i][0]) and h < float(HOURS[i][1]):
			return G.sky.day() * 3 + i
	return -1


## Сколько рук нужно на кухне в деревне.
static func cooks(v: Dictionary) -> int:
	return clampi(ceili(int(v.pop) / 4.0), 1, 4)


## Свободное место у огня. mine - годится ли этот огонь.
static func free_fire(home: Vector3, reach: float, mine: Callable) -> Fire:
	var best: Fire = null
	for f in G.fires.list:
		if not f.kind in GOOD or f.global_position.distance_to(home) > reach or not f.boxed() and f.on != "spit" or _busy(f) or not f.pot.is_empty() or not mine.call(f):
			continue
		# Осталось от прежнего повара, который ушёл.
		while not f.slots.is_empty() and f.slots[0].has("who"):
			f.take(0)
		if f.slots.is_empty() and (best == null or f.global_position.distance_to(home) < best.global_position.distance_to(home)):
			best = f
	return best


static func _busy(f: Fire) -> bool:
	if not f.has_meta("cook"):
		return false
	var q := instance_from_id(int(f.get_meta("cook"))) as Person
	return q != null and not q._steps.is_empty()


## Где развести свой костёр: рядом, на свободном ровном месте.
static func spare(home: Vector3) -> Vector3:
	for i in 24:
		var a := i * 2.4
		var p := home + Vector3(cos(a), 0, sin(a)) * (3.2 + i * 0.22)
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) > -900.0 or absf(p.y - G.world.top(p.x + 0.8, p.z)) + absf(p.y - G.world.top(p.x, p.z + 0.8)) > 0.5:
			continue
		if G.build.structure.near(p + Vector3(0, 0.4, 0), 1.7).is_empty() and not G.fires.list.any(func(f: Fire) -> bool: return f.global_position.distance_to(p) < 2.2):
			return p
	return Vector3.INF


## Шаги повара. raw - что и сколько жарить, fn получает готовое.
static func cook(q: Person, home: Vector3, reach: float, raw: String, n: int, mine: Callable, fn: Callable) -> Array:
	var box := {"f": free_fire(home, reach, mine), "own": false}
	var steps := []
	var free := func() -> void:
		if is_instance_valid(box.f):
			(box.f as Fire).remove_meta("cook")
			if box.own:
				douse(box.f)  # бросил готовку - костёр без присмотра не оставляют
	if box.f == null:
		var p := spare(home)
		if p == Vector3.INF:
			return []
		box.own = true
		box.p = p
		steps.append({"go": p, "r": 1.5, "do": "build", "t": 4.0, "face": p, "carry": "", "fn": func() -> void:
			var f := G.fires.make(p + Vector3(0, 0.02, 0), "campfire")
			f.folk = true
			f.on = "spit"
			f.fuel = 260.0
			f.rebuild()
			f.ignite()
			f.set_meta("cook", q.get_instance_id())
			box.f = f
			G.snd.at("place_wood", p, -8.0)})
	else:
		(box.f as Fire).set_meta("cook", q.get_instance_id())
	var at: Vector3 = box.p if box.own else (box.f as Fire).global_position + (-(box.f as Fire).global_basis.z * 1.05 if (box.f as Fire).boxed() else Vector3.ZERO)
	var look: Vector3 = box.p if box.own else (box.f as Fire).global_position
	steps.append({"go": at, "r": 0.7 if not box.own and (box.f as Fire).boxed() else 1.5, "do": "cook", "t": 2.0, "face": look, "carry": "", "undo": free, "fn": func() -> void:
		var f := box.f as Fire
		if not is_instance_valid(f):
			q._drop_steps()
			return
		f.fuel = maxf(f.fuel, 150.0)
		if not f.lit:
			f.ignite()
		for i in mini(n, f.capacity()):
			if f.put({"id": raw, "n": 1}):
				f.slots[-1].who = q.pname})
	steps.append({"go": Vector3.INF, "r": 1.6, "do": "cook", "t": 75.0, "face": look, "carry": "", "undo": free, "each": func() -> bool:
			return not is_instance_valid(box.f) or (box.f as Fire).slots.all(func(s: Dictionary) -> bool: return s.st.id != raw),
		"fn": func() -> void:
			var f := box.f as Fire
			if not is_instance_valid(f):
				return
			var got := 0
			while not f.slots.is_empty():
				f.take(0)
				got += 1
			f.remove_meta("cook")
			fn.call(got)})
	if box.own:
		steps.append({"go": Vector3.INF, "r": 1.6, "do": "lift", "t": 1.6, "face": look, "carry": "", "fn": func() -> void: douse(box.f)})
	return steps


## Залить свой костёр: пар, а на земле остаётся кострище.
static func douse(f: Fire) -> void:
	if not is_instance_valid(f):
		return
	var p := f.global_position
	f.put_out()
	Fx.dust(p + Vector3(0, 0.4, 0), 1.1, Color("e6e4e0"))
	G.fires.drop(f)
	G.folk.exodus.stops.append({"id": str(randi() & 0xffffff), "at": G.arr(p), "yaw": 0.0, "huts": 0, "t": G.sky.time, "live": false})


## Обед в деревне: кто первым освободился, тот и повар. Готовит из общих припасов.
static func village(q: Person) -> Array:
	var v := q.village
	var m := meal()
	if m < 0 or q.kid or q.brain != null or Larder.food(v) < 0.5 or not G.folk._live.has(v.id):
		return []
	var k: Dictionary = v.get_or_add("cooks", {"m": m, "n": 0})
	if int(k.m) != m:
		k.m = m
		k.n = 0
	if int(k.n) >= cooks(v):
		return []
	k.n = int(k.n) + 1
	var steps := cook(q, v.fire, 34.0, "meat", 3, func(f: Fire) -> bool: return f.folk or f.global_position.distance_to(v.fire) < 2.0, func(_n: int) -> void:
		q.dine(16.0)
		for o in G.folk.people:
			if o.village == v and o.state == "sit" and o.global_position.distance_to(q.global_position) < 12.0:
				o.dine(16.0))
	if steps.is_empty():
		k.n = int(k.n) - 1
	return steps
