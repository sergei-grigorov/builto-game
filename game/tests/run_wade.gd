extends RefCounted
## Вода, гроза и вежливость: через реку жители и звери плывут, а не идут по дну; в дождь деревня работает, в грозу сидит по домам;
## в чуме спят внутри; просители не лезут в лицо.
## run_wade.gd <сид> [буквы частей: s вплавь, f издали, k ребёнок и женщина, l с ношей, d зверь, r дождь, t чум, b просители, w мост вместо брода]


class Goer extends Brain:
	var to_ := Vector3.ZERO
	var sp := 1.5

	func drive(q: Person, _dt: float) -> Array:
		var d := Brain.to(q, to_)
		return [d.normalized(), sp] if d.length() > 0.7 else [Vector3.ZERO, 0.0]


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "sfkldrtbw"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 5.0)
	G.sky.time = floorf(G.sky.time) + 0.45
	var by := {}
	for q in G.folk.around(G.player.global_position, 30):
		if not q.has("empty") and not by.has(q.style) and not Fate.holds(q):
			by[q.style] = q
	var v: Dictionary = by.get("wood", by.values()[0])
	if "s" in only or "f" in only or "k" in only or "l" in only or "d" in only:
		var ford := _ford(v.p)
		if ford.is_empty():
			t.ok(false, "реки рядом нет")
		else:
			await _river(t, v, ford, only)
	if "w" in only:
		await _bridge(t, v)
	if "r" in only:
		await _rain(t, v)
	if "t" in only:
		if by.has("tent"):
			await _tent(t, by.tent)
		else:
			t.ok(false, "деревни из чумов нет")
	if "b" in only:
		await _beg(t, v)


## Место, где реку можно переплыть: [берег, другой берег].
## alone - брода рядом нет: иначе идут им, а не вплавь, и это верно.
func _ford(c: Vector3, most := 80.0, alone := false) -> Array:
	for r in range(10, 400, 6):
		for k in 24:
			var a := k * TAU / 24.0
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			if G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z) < 2.0:
				continue
			for j in 8:
				var d := Vector3(cos(j * PI / 8.0), 0, sin(j * PI / 8.0))
				var ends := []
				for s: float in [-1.0, 1.0]:
					for m in range(3, 34):
						var q: Vector3 = p + d * s * m
						if G.world.water_level(q.x, q.z) < G.world.top(q.x, q.z) - 0.25:
							ends.append(q + d * s * 1.5)
							break
				if ends.size() == 2 and G.flat(ends[0] - ends[1]).length() > 9.0 and G.flat(ends[0] - ends[1]).length() < most and (not alone or _no_shoal(ends[0], ends[1])):
					return ends
	return []


## Глубже ли по горло каждая переправа в округе, через реку и наискось.
func _no_shoal(a: Vector3, b: Vector3) -> bool:
	var u := ((b - a) * Vector3(1, 0, 1)).normalized()
	var s := u.cross(Vector3.UP)
	for k in range(-9, 10):
		var deep := 0.0
		for i in 40:
			var q := a.lerp(b, -0.15 + 1.3 * i / 39.0) + s * k * 2.5
			deep = maxf(deep, _wet(q))
		if deep < 1.7:
			return false
	return true


func _wet(p: Vector3) -> float:
	return G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z)


## Высота головы над водой.
func _head(q: Person) -> float:
	var sk: Limbs = q._sk
	var b: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk._idx["head"])
	return (b * Vector3(0, 0.22, 0)).y - G.water.level(q.global_position)


func _river(t: Node, v: Dictionary, ford: Array, only: String) -> void:
	var a: Vector3 = t.ground(ford[0].x, ford[0].z)
	var b: Vector3 = t.ground(ford[1].x, ford[1].z)
	var mid := (a + b) * 0.5
	print("    брод: ширина %.1f, глубина %.1f" % [G.flat(a - b).length(), _wet(mid)])
	await t.stand(a + Vector3(0, 0.5, 0) + (a - b).normalized() * 2.0)
	G.player.set_physics_process(false)
	for part: String in ["s", "f", "k", "l"]:
		if not part in only:
			continue
		var far := part == "f"
		var side := (b - a).cross(Vector3.UP).normalized() * (0.0 if part == "s" else 1.6)
		G.player.global_position = (a - (b - a).normalized() * 30.0 if far else mid + (b - a).cross(Vector3.UP).normalized() * 5.0) + Vector3(0, 1.0, 0)
		if not far:
			G.player.global_position.y = G.water.level(mid) + 0.4
		G.player.yaw = atan2(-(mid.x - G.player.global_position.x), -(mid.z - G.player.global_position.z))
		await t.sec(1.0)
		var g := Goer.new()
		g.to_ = b + side
		var i := 0
		while part == "k" and hash([v.id, i]) % 2 != 0:
			i += 1  # женщина
		var q := Brain.spawn(v, i, "farmer", a + side, g, true)
		g.ghost = true
		if part == "k":
			q.make_kid(0.7)
		if part == "l":
			q._load.visible = true
			q._bear("log")
			q._steps = [{"go": b, "r": 1.0, "do": "drop", "t": 1.0, "carry": "log", "fn": Callable()}]
		var low := 9.0
		var lean := 0.0
		var bed := 0
		var deep := 0
		var shot := false
		var ok := false
		var T := 0.0
		while T < 90.0 and is_instance_valid(q):
			await t.sec(0.25)
			T += 0.25
			var w := _wet(q.global_position)
			if w > 1.6:
				deep += 1
				if q._swim >= 1.0:
					low = minf(low, _head(q))
					lean = maxf(lean, -q._sk.rotation.x)
				if q.global_position.y - G.world.top(q.global_position.x, q.global_position.z) < 0.25:
					bed += 1
				if not shot and deep > 8:
					shot = true
					await t.shot("wade_" + part)
			if G.flat(q.global_position - g.to_).length() < 1.2:
				ok = true
				break
		var name: String = {"s": "вплавь", "f": "издали", "k": "ребёнок", "l": "с ношей"}[part]
		t.ok(ok, "%s: переплыл за %.0f с" % [name, T])
		if not far:
			t.ok(deep > 4 and lean > 0.9 and low > 0.0 and low < 0.8, "%s: лёг на воду (наклон %.2f), макушка над водой не ниже %.2f" % [name, lean, low])
		t.ok(deep > 0 and bed == 0, "%s: по дну не идёт: замеров на глубине %d, у дна %d" % [name, deep, bed])
		if is_instance_valid(q):
			await t.sec(1.0)
			t.ok(q._swim == 0.0 and absf(q._sk.rotation.x) < 0.01, "%s: на берегу встал" % name)
			G.folk.people.erase(q)
			q.queue_free()
	if "d" in only:
		for far: bool in [false, true]:
			G.player.global_position = mid + (b - a).cross(Vector3.UP).normalized() * (24.0 if far else 6.0) + Vector3(0, 1.0, 0)
			await t.sec(0.5)
			var c: Creature = G.fauna.add("deer", Vector3(mid.x, G.water.level(mid) - 0.8, mid.z))
			var bed := 0
			var over := 0
			for k in 40:
				await t.sec(0.25)
				if not is_instance_valid(c):
					break
				if k > 8 and _wet(c.global_position) > c.draft() * 1.5:
					var y := G.water.level(c.global_position) - c.global_position.y
					bed += int(y > c.draft() * 1.25)
					over += int(y < c.draft() * 0.6)
				if k == 14 and not far:
					await t.shot("wade_deer")
			t.ok(bed == 0 and over == 0, "олень %s плывёт: на дне %d, над водой %d" % ["вдали" if far else "рядом", bed, over])
			var land := false
			for k in 200:
				if far and is_instance_valid(c):
					G.player.global_position = Vector3(c.global_position.x, G.water.level(mid) + 1.0, c.global_position.z) + (b - a).cross(Vector3.UP).normalized() * 24.0
				if not is_instance_valid(c) or _wet(c.global_position) < 0.3:
					land = true
					break
				await t.sec(0.25)
				if k % 30 == 0:
					print("    олень ", c.state, " место ", c.global_position - mid, " скорость ", c._way, " ", c._goal - c.global_position, " вода ", c._wet, " ", c._afloat, " загружено ", G.terrain.loaded(c.global_position))
			t.ok(land, "олень выбрался на берег")
			if is_instance_valid(c):
				G.fauna.list.erase(c)
				c.queue_free()
	G.player.set_physics_process(true)


## Мост в стороне: с бревном идут по нему, налегке - только если он рядом; моста нет - плывут.
func _bridge(t: Node, v: Dictionary) -> void:
	var ford := _ford(v.p, 26.0, true)
	for q in G.folk.around(G.player.global_position, 30):
		if ford.is_empty() and not q.has("empty"):
			ford = _ford(q.p, 26.0, true)
			v = q if not ford.is_empty() else v
	if ford.is_empty():
		t.ok(false, "узкой реки рядом нет")
		return
	var a: Vector3 = t.ground(ford[0].x, ford[0].z)
	var b: Vector3 = t.ground(ford[1].x, ford[1].z)
	var u := ((b - a) * Vector3(1, 0, 1)).normalized()
	var s := u.cross(Vector3.UP)
	var l := G.world.water_level((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
	await t.stand(a + Vector3(0, 0.5, 0) - u * 3.0)
	G.sky.time = floorf(G.sky.time) + 1.40
	await t.sec(2.0)
	for off: float in [14.0, 0.0]:
		var ids := []
		if off > 0.0:
			# Настил в стороне, от сухого до сухого.
			var c := (a + b) * 0.5 + s * off
			for k in range(-14, 15):
				var p := c + u * k * 2.0
				if G.world.top(p.x, p.z) < l + 0.35 and absf(k * 2.0) < G.flat(a - b).length() * 0.5 + 12.0:
					# Сваи под каждой доской: без опоры настил рухнет.
					var bed := G.world.top(p.x, p.z) - 0.5
					for e: float in [-0.8, 0.8]:
						ids.append(G.build.add("log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(p.x, (l + 0.25 + bed) * 0.5, p.z) + s * e), Vector3(l + 0.25 - bed, 0.26, 0.26), {"nail": true}, true))
					ids.append(G.build.add("plank", Transform3D(Basis(Vector3.UP, atan2(-u.z, u.x)), Vector3(p.x, l + 0.30, p.z)), Vector3(2.06, 0.10, 2.2), {"nail": true}, true))
			await t.sec(1.0)
			print("    мост: досок ", ids.size(), " в ", off, " м, река ", snappedf(G.flat(a - b).length(), 0.1), " настил держит ", not Ford.deep(c.x, c.z))
		for heavy: bool in [true, false]:
			Ford._known.clear()
			var g := Goer.new()
			g.to_ = b + u * 6.0
			g.bound = g.to_
			var q := Brain.spawn(v, 90, "farmer", a - u * 9.0, g, true)
			if heavy:
				q._load.visible = true
				q._bear("log")
			var swam := 0
			var T := 0.0
			var way := 0.0
			var p := q.global_position
			var most := 0
			var trace := []
			while T < 110.0 and G.flat(q.global_position - g.to_).length() > 1.4:
				await t.sec(0.2)
				T += 0.2
				way += G.flat(q.global_position - p).length()
				p = q.global_position
				swam += int(q._afloat)
				if off > 0.0 and heavy and roundi(T * 5.0) % 5 == 0:
					var e := q.global_position - (a + b) * 0.5
					trace.append(str(snappedf(T, 0.1), " вдоль ", snappedf(e.dot(u), 0.1), " вбок ", snappedf(e.dot(s), 0.1), " над водой ", snappedf(q.global_position.y - l, 0.01), " ", q._afloat, " дальний ", q._afar, " углов ", q._path.size(), " отвернул ", snappedf(q._veer, 0.1), " упирался ", q._path_v, " дорогу не ищет ", snappedf(q._bank_t, 0.1), " точек ", Array(q._bank).map(func(o: Vector3) -> Array: return [snappedf((o - (a + b) * 0.5).dot(u), 0.1), snappedf((o - (a + b) * 0.5).dot(s), 0.1), snappedf(o.y - l, 0.1)])))
				if not Ford._job.is_empty():
					most = maxi(most, int(Ford._job.n))
			var there := G.flat(q.global_position - g.to_).length() < 1.5
			print("    ", "с бревном" if heavy else "налегке", ": прошёл ", snappedf(way, 0.1), " м за ", snappedf(T, 0.1), " с, вплавь ", snappedf(swam * 0.2, 0.1), " с, клеток ", most)
			if off > 0.0:
				print("    досок осталось ", ids.filter(func(id: int) -> bool: return G.build.parts.has(id)).size(), " из ", ids.size())
			if off > 0.0 and heavy:
				if swam > 3:
					print("      ", "\n      ".join(trace))
				t.ok(there and swam <= 3, "с бревном - мостом, не вплавь: на плаву %.1f с" % (swam * 0.2))
				await t.shot("wade_bridge")
			elif off > 0.0:
				t.ok(there, "налегке дошёл")
			else:
				t.ok(there and swam > 0, "моста нет - вплавь" + (" с бревном" if heavy else ""))
			G.folk.people.erase(q)
			q.queue_free()
		if off > 0.0:
			# Срубили сваи: середина рушится, а не висит над рекой на одних гвоздях.
			var mid := (a + b) * 0.5 + s * off
			t.ok(Ford.decked(mid), "на сваях мост стоит")
			for id: int in ids:
				if G.build.parts.has(id) and (G.build.parts[id] as Build.Piece).item == "log":
					G.build.remove(id)
			t.ok(await t.till(func() -> bool: return not Ford.decked(mid), 15.0), "без свай середина моста упала")
			# Настил разошёлся на доски с новыми номерами: остатки у берегов убирают целиком, иначе «моста нет» идут по ним.
			G.build.lifting = true
			for id: int in G.build.parts.keys():
				var p: Build.Piece = G.build.parts[id]
				if p.item in ["plank", "log"] and p.folk == 0 and G.flat(p.xf.origin - mid).length() < 20.0:
					G.build.remove(id)
			G.build.lifting = false
			await t.sec(0.5)


func _men(v: Dictionary) -> Array:
	return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and not q.guest)


func _rain(t: Node, v: Dictionary) -> void:
	Ages.hurry(v)
	await t.stand(t.ground(v.fire.x + 5.0, v.fire.z + 5.0) + Vector3(0, 0.6, 0))
	G.sky.time = floorf(G.sky.time) + 1.42
	await t.till(func() -> bool: return _men(v).size() > 3, 40.0)
	for w: String in ["rain", "storm"]:
		G.sky.set_weather(w, 3.0)
		G.sky.rain = 0.6 if w == "rain" else 1.0
		await t.sec(45.0)
		var out := 0
		var busy := 0
		var idle := 0
		var all := _men(v).filter(func(q: Person) -> bool: return q.brain == null)
		for k in 8:
			for q: Person in all:
				if not is_instance_valid(q):
					continue
				# Под крышей: у своего порога или в любом углу дома. В больших домах лавка и стол дальше 2.6 м от середины.
				var home := G.flat(q.global_position - q.home).length() < 2.6 or q._roofed(q.global_position + Vector3(0, 0.6, 0))
				out += int(not home)
				busy += int(q.state in ["work", "walk"] or not q._steps.is_empty())
				idle += int(home and q.state == "idle" and q._steps.is_empty())
			await t.sec(1.5)
		print("    ", w, ": людей ", all.size(), " на улице ", out / 8.0, " при деле ", busy / 8.0, " стоят дома ", idle / 8.0)
		if w == "rain":
			t.ok(out / 8.0 > all.size() * 0.5, "в дождь на улице %.1f из %d" % [out / 8.0, all.size()])
		else:
			t.ok(out / 8.0 <= all.size() * 0.35, "в грозу под крышей: на улице %.1f из %d" % [out / 8.0, all.size()])
			t.ok(idle / 8.0 <= all.size() * 0.35, "в грозу не стоят столбом: %.1f" % (idle / 8.0))
	G.sky.set_weather("clear", 5.0)
	G.sky.rain = 0.0


## Ночь в чумах: каждый лежит, и ни голова, ни ноги не вылезают за полотно.
func _tent(t: Node, v: Dictionary) -> void:
	Ages.hurry(v)
	await t.stand(t.ground(v.fire.x + 4.0, v.fire.z + 4.0) + Vector3(0, 0.6, 0))
	G.sky.time = floorf(G.sky.time) + 1.42
	await t.till(func() -> bool: return _men(v).size() > 3, 60.0)
	await t.sec(6.0)
	# Здесь смотрят, как спят в чуме, а не как отбиваются ночью от зверя: хищников уводим.
	var beasts := {}
	var away := func() -> void:
		for c: Creature in G.fauna.list.filter(func(b: Creature) -> bool: return Defend.wild(b)):
			beasts[c.kind] = int(beasts.get(c.kind, 0)) + 1
			G.fauna.list.erase(c)
			c.queue_free()
	away.call()
	G.sky.time = floorf(G.sky.time) + 0.93
	var huts: Array = G.folk.dwellings(v)
	var trace := {}
	var t0 := Time.get_ticks_msec()
	await t.till(func() -> bool:
		away.call()  # на место уведённых приходят новые
		for q: Person in _men(v):
			var w: Array = trace.get_or_add(q.get_instance_id(), [])
			if Time.get_ticks_msec() - t0 > w.size() * 8000:
				w.append("%s %.0f м, цель от дома %.0f, _t %.0f, углов %d, тупик %.0f%s%s" % [q.state, G.flat(q.global_position - q.home).length(), G.flat(q._goal - q.home).length(), q._t, q._path.size(), q._vain, ", вода" if q._afloat else "", ", дело " + str(q._steps[0].get("do", "")) if not q._steps.is_empty() else ", тревога " + str(q.alarm.do) if not q.alarm.is_empty() else ", " + q.brain.label(q).replace("\n", " ") if q.brain else ""] + " в %.1f ч" % G.sky.hour())
		return _men(v).all(func(q: Person) -> bool: return q._lying), 70.0)
	print("    хищников увели: ", beasts)
	for q: Person in _men(v):
		if not q._lying:
			print("      не лёг %s, дом выше костра на %.1f, до костра %.0f м: %s" % [q.role, q.home.y - (v.fire as Vector3).y, G.flat(q.home - (v.fire as Vector3)).length(), " | ".join(trace.get(q.get_instance_id(), []))])
	var lie := _men(v).filter(func(q: Person) -> bool: return q._lying)
	print("    чумов ", huts.size(), " людей ", _men(v).size(), " на ногах: ", _men(v).filter(func(q: Person) -> bool: return not q._lying).map(func(q: Person) -> Array: return [q.role, q.kid, q.state, snappedf(G.flat(q.global_position - q.home).length(), 0.1), q.brain != null, q._t]))
	t.ok(lie.size() >= _men(v).size() - 1, "ночью легли: %d из %d" % [lie.size(), _men(v).size()])
	var out := []
	var inn := 0
	for q: Person in lie:
		for h: Vector3 in huts:
			if G.flat(q.global_position - h).length() > 1.6:
				continue
			inn += 1
			for z: float in [-0.88, 0.86]:
				var e: Vector3 = q.global_transform * Vector3(0, 0.3 / q.scale.y, z)
				if not _within(h, e):
					out.append([q.pname, z, snappedf(G.flat(e - h).length(), 0.01)])
	for q: Person in lie:
		if huts.all(func(h: Vector3) -> bool: return G.flat(q.global_position - h).length() > 1.6):
			var near: Vector3 = huts.reduce(func(a: Vector3, b: Vector3) -> Vector3: return a if q.global_position.distance_to(a) < q.global_position.distance_to(b) else b)
			print("    лежит в %s, дом %s, постель %s" % [q.global_position.snappedf(0.1), q.home.snappedf(0.1), q._bunk().origin.snappedf(0.1)])
			print("    не в чуме: %s №%d, место %d, до чума %.1f м, дом его в %.1f м от чума, гостит %s" % [q.pname, q.index, q._slot, G.flat(q.global_position - near).length(), G.flat(q.home - near).length(), q._own != Vector3.INF])
	t.ok(inn >= mini(lie.size(), huts.size() * 2) and out.is_empty(), "в чумах %d, торчат наружу: %s" % [inn, out])
	if inn > 0:
		for q: Person in lie:
			if G.flat(q.global_position - q.home).length() < 1.6:
				var g := Doorway.of(v, q.home)
				if not g.is_empty():
					var eye_: Vector3 = (g.f as Transform3D) * Vector3(0, 1.3, -1.2)
					G.player.set_physics_process(false)
					G.player.global_position = eye_ - Vector3(0, G.player._eye, 0)
					var d := q.home - eye_
					G.player.yaw = atan2(-d.x, -d.z)
					G.player.pitch = -0.5
					await t.sec(0.6)
					await t.shot("wade_tent")
					G.player.set_physics_process(true)
				break
	G.sky.time = floorf(G.sky.time) + 1.45


## Точка под полотнищами чума: ни одно не отделяет её от середины.
func _within(h: Vector3, p: Vector3) -> bool:
	for id in G.build.structure.near(h + Vector3(0, 1.2, 0), 2.6):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.item == "sailcloth" and G.flat(q.xf.origin - h).length() < 1.5:
			var n := (q.xf.origin - h) * Vector3(1, 0, 1)
			# Наклонная плоскость полотна: наружу и вверх.
			var up := q.xf.basis.y.normalized()
			if up.dot(n) < 0.0:
				up = -up
			if up.dot(p - q.xf.origin) > 0.06 and n.normalized().dot((p - h) * Vector3(1, 0, 1)) > 0.6:
				return false
	return true


func _beg(t: Node, v: Dictionary) -> void:
	var c: Vector3 = t.ground(v.fire.x + 24.0, v.fire.z + 9.0)
	for k in 40:
		var q: Vector3 = t.ground(v.fire.x + cos(k * 2.4) * (22.0 + k), v.fire.z + sin(k * 2.4) * (22.0 + k))
		if range(16).any(func(i: int) -> bool: return not G.ray(q + Vector3(0, 0.45, 0), q + Vector3(cos(i * PI / 8.0) * 4.5, 0.45, sin(i * PI / 8.0) * 4.5), G.SOLID | G.LAYER_LOOSE).is_empty()):
			continue
		if G.world.water_level(q.x, q.z) < -900.0 and absf(q.y - G.world.top(q.x + 5.0, q.z)) + absf(q.y - G.world.top(q.x, q.z + 5.0)) + absf(q.y - G.world.top(q.x - 5.0, q.z)) < 1.6:
			c = q
			break
	G.sky.time = floorf(G.sky.time) + 1.40
	await t.stand(c + Vector3(0, 0.6, 0))
	G.player.yaw = 0.0
	await t.sec(2.0)
	# Гонец.
	var e := Envoy.new()
	e.need = 5.0
	var g := Brain.spawn(v, 71, "farmer", t.ground(c.x, c.z - 13.0), e, true)
	t.ok(await t.till(func() -> bool: return is_instance_valid(g) and e._met, 40.0), "гонец дошёл")
	var near := await _walk_into(t, g, 14)
	t.ok(near > 0.95, "гонец не лезет в лицо: ближе всего %.2f м" % near)
	await t.sec(1.5)
	var r := G.flat(g.global_position - G.player.global_position).length()
	if r <= 1.35:
		# Прижат ли к стене и что его держит: на ровном месте он отступает за полсекунды.
		var hit := []
		for i in 12:
			var from := g.global_position + Vector3(0, 0.6, 0)
			var h := G.ray(from, from + Vector3(cos(i * PI / 6.0), 0, sin(i * PI / 6.0)) * 0.7, g.collision_mask, [g.get_rid()])
			var part: Build.Piece = G.build.piece_at(h.collider, h.shape) if not h.is_empty() else null
			hit.append("-" if h.is_empty() else part.item if part else str(h.collider.name))
		var out := (g.global_position - G.player.global_position) * Vector3(1, 0, 1)
		print("      гонец: игрок с ним под углом %.0f, вокруг через 30 градусов %s, %s, отходит %s, воля %s, говорит %.1f, на палубе %s, игрок сидит «%s», скорости %.1f и %.1f, место %s" % [rad_to_deg(atan2(-out.z, -out.x)), hit, g.state, g._aside, g.brain != null, g._talk, G.player.deck != null, G.player.rest, G.flat(g.velocity).length(), G.flat(G.player.velocity).length(), g.global_position.snappedf(0.1)])
	t.ok(r > 1.35 and r < 3.4, "стоит в двух шагах: %.2f м" % r)
	await t.shot("wade_envoy")
	G.folk.people.erase(g)
	g.queue_free()
	# Носильщик подойдёт к своему месту, даже если игрок стоит у самого штабеля.
	await t.stand(c + Vector3(0, 0.6, 0))
	await t.till(func() -> bool: return v.get("crew") != null, 30.0)
	var w := Brain.spawn(v, 72, "builder", t.ground(c.x + 1.0, c.z - 12.0), Brain.new(), true)
	w.brain = null
	var box := [0]
	w.assign([{"go": t.ground(c.x, c.z - 0.9), "r": 1.5, "do": "drop", "t": 0.5, "face": c, "carry": "log", "fn": func() -> void: box[0] = 1}])
	var t0 := Time.get_ticks_msec()
	var came: bool = await t.till(func() -> bool: return box[0] == 1, 22.0)
	t.ok(came, "к штабелю подошёл, хотя там стоит игрок: %.1f с" % ((Time.get_ticks_msec() - t0) * 0.001))
	G.folk.people.erase(w)
	w.queue_free()
	# Беженцы.
	await t.stand(c + Vector3(0, 0.6, 0))
	G.player.yaw = 0.0
	var men := []
	for i in 5:
		men.append({"village": v.id, "index": 740 + i * 7, "name": Person.name_of(v, 740 + i * 7), "role": "", "at": G.arr(c)})
	var ex: Exodus = G.folk.exodus
	var from: Vector3 = t.ground(c.x + 2.0, c.z - 17.0)
	var b := ex.depart(men, from, "fled")
	b.t = 0.0
	b.to = ""
	b.way = [G.arr(t.ground(c.x, c.z + 60.0))]
	b.step = "walk"  # пешком: у воды они могли бы уйти плотами
	for k in 5:
		if await t.till(func() -> bool: return b.has("ring"), 14.0):  # могли войти и сбоку, метров за пятьдесят
			break
		var lead: Variant = (ex._men.get(b.id, [null]) as Array)[0]
		print("      шаг ", b.step, " привал «", b.nap, "» дорога ", b.way, " запись ", b.at, " игрок ", G.player.global_position, " первый ", "нет" if not is_instance_valid(lead) else "%s %s шагов %d воля %s" % [lead.global_position, lead.state, lead._steps.size(), lead.brain is Exodus.Nomad])
	t.ok(b.has("ring"), "беженцы просят")
	var row: Array = ex._men.get(b.id, [])
	await t.sec(9.0)
	var d := []
	var gap := 9.0
	for q: Person in row:
		d.append(snappedf(G.flat(q.global_position - G.player.global_position).length(), 0.01))
		for o: Person in row:
			if o != q:
				gap = minf(gap, G.flat(q.global_position - o.global_position).length())
	t.ok(row.size() == 5 and d.min() > 1.5 and d.max() < 3.6 and gap > 0.6, "полукругом: до игрока %s, между собой не ближе %.2f" % [d, gap])
	await t.shot("wade_ring")
	near = await _walk_into(t, row[0], 10)
	t.ok(near > 0.9, "расступаются: ближе всего %.2f м" % near)
	t.ok(await t.till(func() -> bool: return not b.has("ring"), 30.0), "постояли и пошли дальше")
	near = 9.0
	for k in 40:
		await t.sec(0.25)
		for q: Variant in row:
			if is_instance_valid(q):
				near = minf(near, G.flat((q as Person).global_position - G.player.global_position).length())
	t.ok(near > 0.9, "проходят мимо, а не сквозь: ближе всего %.2f м" % near)


## Игрок идёт прямо на человека. Отдаёт, как близко тот оказался.
func _walk_into(t: Node, q: Person, n: int) -> float:
	var near := 9.0
	# С чистой стороны: в деревне у игрока за спиной то бревно, то дерево.
	for i in 16:
		var a := i * TAU / 16.0
		var o: Vector3 = t.ground(q.global_position.x + cos(a) * 3.2, q.global_position.z + sin(a) * 3.2) + Vector3(0, 0.1, 0)
		var clear := absf(o.y - q.global_position.y) < 0.6
		for h: float in [0.35, 1.2]:
			for side: float in [-0.3, 0.3]:
				var off := Vector3(-sin(a) * side, h, cos(a) * side)
				clear = clear and G.ray(o + off, q.global_position + off, G.SOLID | G.LAYER_LOOSE | G.LAYER_BODY, [q.get_rid(), G.player.get_rid()]).is_empty()
		if clear:
			G.player.global_position = o
			G.player.reset_physics_interpolation()
			break
	var from := G.player.global_position
	for k in n:
		if not is_instance_valid(q):
			break
		var d := (q.global_position - G.player.global_position) * Vector3(1, 0, 1)
		near = minf(near, d.length())
		if d.length() < 1.0:
			var hit := []
			for i in 8:
				var c := q.global_position + Vector3(0, 0.6, 0)
				var h := G.ray(c, c + Vector3(cos(i * PI / 4.0), 0, sin(i * PI / 4.0)) * 0.7, q.collision_mask, [q.get_rid()])
				hit.append("-" if h.is_empty() else h.collider.name)
			print("      вплотную %.2f м, шаг %d, %s, отходит %s, скорость %.1f против %.1f, вокруг %s" % [d.length(), k, q.state, q._aside, G.flat(q.velocity).length(), G.flat(G.player.velocity).length(), hit])
		G.player.yaw = atan2(-d.x, -d.z)
		G.player.stick = Vector2(0, -0.6)
		await t.sec(0.25)
	G.player.stick = Vector2.ZERO
	t.ok(G.flat(G.player.global_position - from).length() > 1.5, "игрок шёл на него: %.1f м" % G.flat(G.player.global_position - from).length())
	return near
