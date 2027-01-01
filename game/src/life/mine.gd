class_name Mine
## Шахта артели: ищут жилу, копают к ней наклонный ход от поверхности, ставят крепи из брёвен, чтобы свод не рухнул, выносят
## землю в отвал у входа, камень и руду складывают рядом. Кончилась жила - тянут ход к следующей.

static var ORES: Dictionary = Lang.deep({"ore_iron": "Железо", "ore_copper": "Медь", "ore_tin": "Олово", "coal": "Уголь", "ore_gold": "Золото", "sulfur": "Сера", "saltpeter": "Селитра"})
const STEEP := 0.50  # уклон хода: по нему ещё можно ходить
const BITE := 1.0  # на сколько метров продвигается забой за раз
const FRAME := 2.3  # через сколько метров крепь
const R := 1.12  # полуширина хода
const SEEK := 95.0  # как далеко от лагеря ищут, м
const DEEP := 60.0


static func mat_of(id: String) -> int:
	for m: int in Ores.KIND:
		if Ores.KIND[m][0] == id:
			return m
	return 0


## Приказ: добыть n руды. Жилу ищут в рабочем потоке, это пара секунд.
static func start(s: Squad, id: String, n: int) -> String:
	if s.mates.is_empty():
		return Lang.t("Копать некому")
	var near: Vector3 = G.player.global_position
	var w := G.world
	var m := mat_of(id)
	s.mine = {"id": id, "n": n, "got": 0, "seek": true}
	var who := (s.mates if s.only.is_empty() else s.only).filter(func(o: Dictionary) -> bool: return not o.get("watch", false))
	for o: Dictionary in who:
		o.job = "mine"
		var q := s.person(o)
		if q and not s._aboard(q):
			s._free(q)
	s.agenda.told("mine", who, not s.only.is_empty())
	var mine := s.mine
	G.job(func() -> void:
		var at := vein(w, near, m, SEEK)
		_found.call_deferred(s, mine, at), true)
	return Lang.t("%s: ищем жилу, %s") % [s.word(), Lang.low(ORES[id])]


## Руда понадобилась мастерам: ищут и копают они сами, остальных от дел не отрывают.
static func dig_for(s: Squad, id: String, n: int) -> void:
	var near := s.depot
	var w := G.world
	var m := mat_of(id)
	s.mine = {"id": id, "n": n, "got": 0, "seek": true}
	var mine := s.mine
	G.job(func() -> void:
		var at := vein(w, near, m, SEEK)
		_found.call_deferred(s, mine, at), true)


## Ближайшая жила: считаем и дорогу по земле, и глубину. Глубже грунтовых вод не лезут.
static func vein(w: BuiltoWorld, c: Vector3, m: int, far: float) -> Vector3:
	var best := Vector3.INF
	var bd := 1e9
	const S := 1.8
	var n := int(far / S)
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			var d := Vector2(x, z).length() * S
			if d > far or d * 0.8 > bd:
				continue
			var px := c.x + x * S
			var pz := c.z + z * S
			var col := w.column(px, pz)
			if float(col.height) < 1.0:
				continue
			var low := maxf(float(col.height) - DEEP, float(col.table) + 1.2)
			var y := float(col.height) - 2.5
			while y > low:
				var cost := d * 0.8 + (float(col.height) - y) * 1.6
				if cost > bd:
					break
				if w.material(Vector3(px, y, pz)) == m and w.density(Vector3(px, y, pz)) > 0.0:
					bd = cost
					best = Vector3(px, y, pz)
					break
				y -= S
	return best


static func _found(s: Squad, mine: Dictionary, at: Vector3) -> void:
	if s.mine != mine or G.game == null:
		return
	if at == Vector3.INF:
		s.mine = {}
		_done(s, Lang.t("%s рядом нет. Отведи нас в другое место, лучше к скалам") % ORES[mine.id], "bad")
		return
	# Вход выбирают так, чтобы ход шёл с пологим уклоном: ближе к лагерю и не в воду.
	var best := {}
	for i in 24:
		var a := i * TAU / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		var l := 4.0
		while l < 100.0:
			var p := at + d * l
			var h := G.world.height(p.x, p.z)
			if h - at.y <= l * STEEP:
				break
			l += 1.0
		var p := at + d * l
		var h := G.world.height(p.x, p.z)
		if h < 1.2 or G.world.water_level(p.x, p.z) > -900.0:
			continue
		var cost := l + p.distance_to(G.player.global_position) * 0.5
		for id in G.build.structure.near(Vector3(p.x, h, p.z), 5.0):
			cost += 6.0
		if best.is_empty() or cost < float(best.cost):
			best = {"cost": cost, "p": Vector3(p.x, G.world.top(p.x, p.z), p.z), "d": d}
	if best.is_empty():
		s.mine = {}
		_done(s, Lang.t("К жиле не подобраться: кругом вода"), "bad")
		return
	var mouth: Vector3 = best.p
	var out: Vector3 = best.d
	var side := out.cross(Vector3.UP)
	mine.erase("seek")
	mine.pts = [G.arr(mouth + out * 1.2 + Vector3(0, 0.2, 0)), G.arr(at - Vector3(0, 0.9, 0))]
	mine.k = 0.0
	mine.frames = 0
	mine.dump = G.arr(mouth + out * 7.5 + side * 4.5)
	mine.out = 0
	s.lodge(mouth, Squad._ground(mouth + out * 5.0 - side * 3.5))
	G.say(Lang.t("%s: нашли, %s в %d м под землёй. Копаем ход, метров %d") % [s.word(), Lang.low(ORES[mine.id]), int(G.world.height(at.x, at.z) - at.y), int(length(mine))], "ok")


static func _done(s: Squad, text: String, kind := "ok") -> void:
	for o: Dictionary in s.mates:
		if o.job == "mine":
			o.job = "own" if not s.camp.is_empty() else "stay"
			o.post = G.arr(s.depot if s.depot != Vector3.INF else G.player.global_position)
	G.say("%s: %s" % [s.word(), text], kind)


static func length(m: Dictionary) -> float:
	var l := 0.0
	for i in (m.pts as Array).size() - 1:
		l += G.vec(m.pts[i]).distance_to(G.vec(m.pts[i + 1]))
	return l


## Точка пола хода на таком расстоянии от входа и направление вглубь.
static func spot(m: Dictionary, k: float) -> Array:
	var pts: Array = m.pts
	for i in pts.size() - 1:
		var a := G.vec(pts[i])
		var b := G.vec(pts[i + 1])
		var l := a.distance_to(b)
		if k <= l or i == pts.size() - 2:
			return [a.lerp(b, minf(1.0, k / maxf(l, 0.01))), (b - a).normalized()]
		k -= l
	return [G.vec(pts[0]), Vector3.DOWN]


## Дорога внутри: от входа по изломам хода до забоя и обратно.
static func _way(m: Dictionary, k: float) -> Array:
	var out := []
	var run := 0.0
	var step := func(p: Vector3) -> Dictionary: return {"go": p, "r": 0.9, "do": "walk", "t": 0.05, "carry": "", "fn": Callable()}
	out.append(step.call(spot(m, 0.0)[0]))
	for i in range(1, (m.pts as Array).size() - 1):
		run += G.vec(m.pts[i - 1]).distance_to(G.vec(m.pts[i]))
		if run < k - 1.0:
			out.append(step.call(G.vec(m.pts[i])))
	return out


static func _back(list: Array, carry: String) -> Array:
	var out := []
	for i in range(list.size() - 1, -1, -1):
		var d: Dictionary = (list[i] as Dictionary).duplicate()
		d.carry = carry
		out.append(d)
	return out


static func note(m: Dictionary) -> String:
	if m.is_empty():
		return ""
	if m.has("seek"):
		return Lang.t("ищут жилу")
	return Lang.t("%s: %d из %d, ход %d м") % [ORES[m.id], int(m.got), int(m.n), int(m.k)]


## Дело одному человеку: крепь, забой или руда.
static func work(s: Squad, q: Person) -> Array:
	var m := s.mine
	if m.is_empty() or m.has("seek"):
		return []
	if int(m.got) >= int(m.n):
		var got := int(m.got)
		s.mine = {}
		_done(s, Lang.t("%s добыли: %d. Лежит у шахты, земля в отвале") % [ORES[m.id], got])
		return []
	# Сначала крепь: без неё дальше не копают.
	var at := next_frame(m) if not m.get("prop", false) else -1.0
	if at >= 0.0 or m.get("prop", false):
		if m.get("prop", false):
			return s._logs(q) if s.count("log") < 6 else []
		if not s.spend({"log": 2}):
			return s._logs(q)
		m.prop = true
		var w := _way(m, at)
		var due := {"log": 2}
		var back := func() -> void:
			m.prop = false
			s.add("log", 2)
		var go := _back(_back(w, "log"), "log")
		for st: Dictionary in go:
			st.undo = back
			st.due = due
		return [{"go": s._by_depot(q), "r": 1.7, "do": "lift", "t": 0.6, "face": s.depot, "carry": "", "undo": back, "due": due, "fn": Callable()}] + go + [{"go": spot(m, at)[0], "r": 1.3, "do": "build", "t": 4.0, "face": spot(m, at)[0], "carry": "log", "undo": back, "due": due, "fn": func() -> void:
				m.prop = false
				frame(m, at)
				m.prop_k = at
				m.frames = int(m.frames) + 1}] + _back(w, "")
	if m.get("busy", false):
		# У забоя тесно: остальные запасают брёвна на крепи.
		return s._logs(q) if s.count("log") < 10 else []
	m.busy = true
	if float(m.k) < length(m) - 0.3:
		return _drive(s, q, m)
	return _pick(s, q, m)


## Продвинуть забой и вынести вынутое.
static func _drive(s: Squad, q: Person, m: Dictionary) -> Array:
	var k := minf(float(m.k) + BITE, length(m))
	var w := _way(m, float(m.k))
	var stand: Vector3 = spot(m, maxf(0.0, float(m.k) - 0.7))[0]
	var got := {"dirt": 0.0, "stone": 0, "ore": 0}
	return w + [{"go": stand, "r": 1.2, "do": "dig", "t": 5.0, "face": spot(m, k)[0], "carry": "", "undo": func() -> void: m.busy = false, "fn": func() -> void:
		m.busy = false
		m.k = k
		bite(m, k, got)}] + _haul(s, q, m, w, got)


## Руда вокруг забоя: выбирают куски, а когда их нет - ход тянут к следующей жиле.
static func _pick(s: Squad, q: Person, m: Dictionary) -> Array:
	var end: Vector3 = spot(m, float(m.k))[0] + Vector3(0, 0.9, 0)
	var want := mat_of(m.id)
	var best := {}
	for o in Ores.around(G.world, end, 3.4):
		if int(o.m) == want and (best.is_empty() or (o.p as Vector3).distance_to(end) < (best.p as Vector3).distance_to(end)):
			best = o
	var w := _way(m, float(m.k))
	if best.is_empty():
		var w2 := G.world
		m.busy = true
		m.seek = true
		G.job(func() -> void:
			var at := _next_vein(w2, end, want)
			_extend.call_deferred(s, m, at), true)
		return []
	var got := {"dirt": 0.0, "stone": 0, "ore": 0}
	return w + [{"go": spot(m, float(m.k) - 0.5)[0], "r": 1.3, "do": "dig", "t": 5.0, "face": best.p, "carry": "", "undo": func() -> void: m.busy = false, "fn": func() -> void:
		m.busy = false
		# Кирка снимает породу между забоем и куском, вместе с ним выходит и мелочь рядом.
		var p: Vector3 = best.p
		var mid := p + (end - p).normalized() * 0.5
		_dig(mid, 0.85, got, want)
		for o in Ores.around(G.world, p, 0.95):
			if int(o.m) == want:
				Ores.take(o.c)
				got.ore += Ores.worth(o.s)
		_dig(p, 0.6, got, want)}] + _haul(s, q, m, w, got)


## Следующая жила рядом с забоем: по прямой и не круче хода.
static func _next_vein(w: BuiltoWorld, c: Vector3, m: int) -> Vector3:
	var best := Vector3.INF
	var bd := 1e9
	const S := 1.3
	for x in range(-16, 17):
		for z in range(-16, 17):
			for y in range(-7, 8):
				var o := Vector3(x, y, z) * S
				var l := o.length()
				if l < 3.0 or l > bd or absf(o.y) > Vector2(o.x, o.z).length() * 0.55:
					continue
				var p := c + o
				if w.material(p) == m and w.density(p) > 0.0 and p.y > float(w.column(p.x, p.z).table) + 1.0 and w.height(p.x, p.z) - p.y > 2.5:
					bd = l
					best = p
	return best


static func _extend(s: Squad, m: Dictionary, at: Vector3) -> void:
	m.erase("seek")
	m.busy = false
	if s.mine != m:
		return
	if at == Vector3.INF:
		var got := int(m.got)
		s.mine = {}
		_done(s, Lang.t("Жила кончилась. %s: вынули %d из %d") % [ORES[m.id], got, int(m.n)], "bad")
		return
	(m.pts as Array).append(G.arr(at - Vector3(0, 0.9, 0)))
	G.say(Lang.t("%s: жила выбрана, тянем ход к следующей, ещё %d м") % [s.word(), int(length(m) - float(m.k))])


## Вынести: землю в отвал, камень и руду к лагерю.
static func _haul(s: Squad, q: Person, m: Dictionary, w: Array, got: Dictionary) -> Array:
	var i := int(m.out)
	m.out = i + 1
	var dump := G.vec(m.dump) + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(float(i % 40)) * 0.42
	dump.y = G.world.top(dump.x, dump.z)
	return _back(w, "block") + [{"go": dump, "r": 1.7, "do": "drop", "t": 0.9, "face": dump, "carry": "block", "fn": func() -> void:
		if float(got.dirt) > 0.05:
			var p := Vector3(dump.x, G.world.top(dump.x, dump.z) + 0.15, dump.z)
			G.terrain.pour(p, minf(1.4, float(got.dirt) * 0.7), 2)
			G.snd.at("pour1", dump, -4.0)}, {"go": s._by_depot(q), "r": 1.7, "do": "drop", "t": 0.6, "face": s.depot, "carry": "block", "fn": func() -> void:
		if int(got.stone) > 0:
			s.add("stone", int(got.stone))
		if int(got.ore) > 0:
			s.add(m.id, int(got.ore))
			m.got = int(m.got) + int(got.ore)
			G.game.learn_item(m.id)
		G.snd.at("place_stone", s.depot, -5.0)}]


## Один заход забоя: выбирают породу под ход в рост человека.
static func bite(m: Dictionary, k: float, got: Dictionary) -> void:
	var at: Array = spot(m, k)
	var p: Vector3 = at[0]
	for y: float in [0.75, 1.45]:
		_dig(p + Vector3(0, y, 0), R - 0.18 * (y - 0.75), got, mat_of(m.id))


## want - какая руда нужна: попалась по дороге, идёт в счёт.
static func _dig(p: Vector3, r: float, got: Dictionary, want := 0) -> void:
	var chunks := Ores.around(G.world, p, r)
	var d: Dictionary = G.world.dig(p, r, 0.98, 1.0)
	if (d.chunks as Array).is_empty():
		return
	G.terrain.refresh(d)
	G.build.ground_changed(p, r + 1.0)
	G.flora.ground_changed(p, r)
	G.loose.undercut(p, r + 0.6)
	var rem: PackedFloat32Array = d.removed
	for m in rem.size():
		if rem[m] <= 0.0:
			continue
		if BuiltoWorld.material_hardness(m) > 0.3:
			got.stone += int(ceil(rem[m] * 2.0))
			got.dirt += rem[m] * 0.35  # щебень тоже идёт в отвал
		else:
			got.dirt += rem[m]
	for o in chunks:
		if G.world.density(o.p) < -float(o.s) * 0.3:
			Ores.take(o.c)
			if int(o.m) == want and want > 0:
				got.ore += Ores.worth(o.s)
	G.snd.any("pick", 3, p, -3.0)
	Fx.burst(p, Color("a5a09c"), 10, 2.0, 0.05)


## Замер хода в этом месте: пол, свод и стены. Пусто - над головой небо, крепить нечего.
static func gauge(m: Dictionary, k: float) -> Dictionary:
	var at: Array = spot(m, k)
	var d := ((at[1] as Vector3) * Vector3(1, 0, 1)).normalized()
	var side := d.cross(Vector3.UP).normalized()
	var c: Vector3 = at[0] + Vector3(0, 1.1, 0)
	var w := G.world
	var solid := func(p: Vector3) -> bool: return w.density(p) > 0.0
	var far := func(from: Vector3, dir: Vector3, most: float) -> float:
		var l := 0.0
		while l < most and not solid.call(from + dir * l):
			l += 0.05
		return l
	var up: float = far.call(c, Vector3.UP, 3.0)
	if up >= 3.0 or up < 0.2:
		return {}
	# Над сводом должна быть настоящая кровля, а не козырёк дёрна.
	for e: float in [-0.5, 0.5]:
		var roof := c + Vector3(0, up, 0) + d * e
		if not solid.call(roof + Vector3(0, 0.55, 0)) or not solid.call(roof + Vector3(0, 0.95, 0)):
			return {}
	const T := 0.10
	var best := {}
	var high := up - T
	while high > 0.45:
		# Верхняк на этой высоте: сколько места до стен по всей его толщине.
		var l := 9.0
		var r := 9.0
		for y: float in [high - T, high + T]:
			for z: float in [-T, T]:
				l = minf(l, far.call(c + Vector3(0, y, 0) + d * z, -side, 1.7))
				r = minf(r, far.call(c + Vector3(0, y, 0) + d * z, side, 1.7))
		if minf(l, r) > 0.55:
			# Стойки под концами: им нужно место до самого пола.
			var pl := l
			var pr := r
			var low := -0.55
			while low < high - T:
				for z: float in [-T, T]:
					pl = minf(pl, far.call(c + Vector3(0, low, 0) + d * z, -side, 1.7))
					pr = minf(pr, far.call(c + Vector3(0, low, 0) + d * z, side, 1.7))
				low += 0.2
			var score := high * 0.55 + minf(pl, 1.1) + minf(pr, 1.1)
			if minf(pl, pr) > 0.5 and (best.is_empty() or score > float(best.score)):
				best = {"score": score, "high": high, "l": l, "r": r, "pl": pl - T - 0.02, "pr": pr - T - 0.02}
		high -= 0.08
	if best.is_empty():
		return {}
	best.c = c
	best.d = d
	best.side = side
	var foot := []
	for q: Array in [[-1.0, best.pl], [1.0, best.pr]]:
		foot.append(c.y - float(far.call(c + side * float(q[0]) * float(q[1]), Vector3.DOWN, 3.0)))
	best.foot = foot
	return best


## Где ставить следующую крепь: первая - там, где ход уже ушёл под землю. -1 - пока негде.
static func next_frame(m: Dictionary) -> float:
	var k := float(m.get("prop_k", -1.0))
	k = k + FRAME if k >= 0.0 else 0.6
	while k < float(m.k) - 0.9:
		if not gauge(m, k).is_empty():
			return k
		k += 0.25
	return -1.0


## Крепь: две стойки вплотную к стенам и верхняк под сводом.
static func frame(m: Dictionary, k: float) -> void:
	var g := gauge(m, k)
	if g.is_empty():
		return
	var c: Vector3 = g.c
	var side: Vector3 = g.side
	const D := 0.18
	var top := c.y + float(g.high)
	for i in 2:
		var e := (-float(g.pl) if i == 0 else float(g.pr))
		var low := float(g.foot[i]) - 0.04
		var high := top - D * 0.5
		var at := Vector3(c.x, (low + high) * 0.5, c.z) + side * e
		G.build.add("log", Transform3D(Basis(Vector3.UP, -side, Vector3.UP.cross(-side)).orthonormalized(), at), Vector3(maxf(0.5, high - low), D, D), {"mine": true}, true)
	var a := -minf(float(g.l), float(g.pl) + 0.22)
	var b := minf(float(g.r), float(g.pr) + 0.22)
	var mid := Vector3(c.x, top, c.z) + side * (a + b) * 0.5
	G.build.add("log", Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), mid), Vector3(b - a, D, D), {"mine": true}, true)
	G.snd.at("nail", mid, -2.0)
