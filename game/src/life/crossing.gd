class_name Crossing
extends RefCounted
## Переправа за добычей: лес, камень, глина или дичь за рекой, а с ношей не поплывёшь. Артель вяжет у берега плот из своих брёвен,
## переправляется, грузит его на той стороне под завязку, возвращается и носит груз в кучу. Плот остаётся привязанным у берега: в
## следующий раз его берут готовым. Лишних не вяжут: сперва прикидывают, во сколько ходок управятся тем, что есть (Freight.reckon).
## Хозяин - артель деревни (Crew) или отряд игрока (Squad). Ушёл игрок - груз довезён, плот у своего берега.

const MEN := 3  # человек на плот
const MOST := 3  # больше плотов на одну переправу не вяжут
const RUNS := 6  # столько раз за день ещё сплавают
const LATE := 17.2  # после этого часа новую ношу не берут, пора домой

var host: Object:  # Crew или Squad; держим слабо: он и сам держит нас
	get:
		return _host.get_ref() if _host else null
	set(v):
		_host = weakref(v)
var _host: WeakRef = null

var rafts: Array = []  # {id, a, b, la, lb, side, k, yaw, n, tie, load}: a и b - где плот стоит у своего и чужого берега, la и lb - где там сходят
var trip := {}  # {what, at, stage, t, men, use, turn, got}
var _nodes := {}  # номер плота -> LogRaft
var _men := {}  # номер человека -> {q, raft, seat, on, idle, seen}
const CARRY := 35.0  # с: дольше этого, да ещё дорогу туда и обратно, ноши не ждут

var _laying: Array[Array] = []  # кто взялся нести бревно: [до какого времени ждут]
var _tying: Array[Array] = []  # и кто вяжет
var _moving: Array[Array] = []  # и кто несёт с плота в кучу
var _now := 0.0  # с: сколько идёт эта ходка
var _clock := 0.0


## Спросить хозяина: home - куда сносят (Vector3), have - сколько брёвен можно пустить на плоты, take - взять их, give - добытое дома,
## need - сколько ещё хотят, hands - сколько людей можно отпустить, word - чей плот. Отвечает его метод raft_way.
func _ask(what: String, id := "", n := 0) -> Variant:
	var h := host
	return h.raft_way(what, id, n) if h else {"home": Vector3.ZERO, "word": "", "take": false}.get(what, 0)


# --- прикидка


## Сколько плотов связать сверх тех, что есть. full - сколько полных плотов весит груз. Возят имеющимися, пока ходок в меру.
static func lacking(full: float, ready_: int, way: float, men: int) -> int:
	var fleet := []
	for i in mini(ready_, MOST):
		fleet.append(Freight.RAFT_KG)
	var p := Freight.reckon(maxf(full, 0.05) * Freight.RAFT_KG, 0.0, fleet, way, men)
	return clampi(int(p.get("build", 1)), 0, MOST - fleet.size())


## Где пересечь воду по пути from - to: {a, b, la, lb}. Пусто - воды нет, она с островами или слишком широка.
static func banks(from: Vector3, to: Vector3) -> Dictionary:
	var d := (to - from) * Vector3(1, 0, 1)
	var far := d.length()
	if far < 6.0:
		return {}
	d /= far
	var first := -1.0
	var last := -1.0
	var s := 0.0
	while s < far:
		if Seaway.depth(from + d * s) > 0.55:
			if first < 0.0:
				first = s
			last = s
		s += 1.0
	if first < 0.0 or last - first < 3.0 or last - first > 160.0:
		return {}
	s = first
	while s < last:
		if Seaway.depth(from + d * s) < 0.3:
			return {}
		s += 1.0
	var out := {"a": _wet(from + d * first), "b": _wet(from + d * last)}
	for q: Array in [["la", first, -1.0], ["lb", last, 1.0]]:
		s = q[1]
		while Seaway.depth(from + d * s) > -0.5 and absf(s - float(q[1])) < 14.0:
			s += 0.5 * float(q[2])
		var p := from + d * (s + 0.6 * float(q[2]))
		if G.world.water_level(p.x, p.z) > -900.0:
			return {}  # не берег, а отмель
		out[q[0]] = G.arr(Vector3(p.x, G.world.top(p.x, p.z), p.z))
	return out


static func _wet(p: Vector3) -> Array:
	return G.arr(Vector3(p.x, G.world.water_level(p.x, p.z), p.z))


static var _far := {}  # клетки дома и цели -> [до какого времени верно, за рекой ли]


## За рекой ли это место: по прямой глубина, а моста, брода и берега в обход поблизости нет. null - дорогу ещё ищут.
static func beyond(from: Vector3, to: Vector3) -> Variant:
	var key := Vector4i(roundi(from.x / 6.0), roundi(from.z / 6.0), roundi(to.x / 6.0), roundi(to.z / 6.0))
	var was: Array = _far.get(key, [])
	if not was.is_empty() and float(was[0]) > Route._now():
		return was[1]
	var out := false
	if Ford.crosses(from, to):
		var way: Variant = Ford.ask(from, to, 1.8)
		if way == null:
			return null
		out = (way as PackedVector3Array).is_empty()
	if _far.size() > 200:
		_far.clear()
	_far[key] = [Route._now() + 90.0, out]
	return out


# --- начать


## Собраться за реку: what - за чем, at - где оно. Возвращает шаги для этого человека; пусто - не выйдет, и добывают по-старому.
func open(what: String, at: Vector3, q: Person) -> Array:
	if not trip.is_empty():
		return next(q)
	var h := G.sky.hour()
	if h < 5.8 or h > 15.0 or Folk.storm() or not LogRaft.KG.has(what):
		return []
	var c := banks(_ask("home"), at)
	if c.is_empty():
		return []
	var mine := rafts.filter(func(r: Dictionary) -> bool: return G.vec(r.a).distance_to(G.vec(c.a)) < 45.0 and G.vec(r.b).distance_to(G.vec(c.b)) < 60.0)
	var many := maxi(1, int(_ask("hands")))
	var full := maxf(0.1, float(_ask("need", what)) * float(LogRaft.KG[what]) / maxf(LogRaft.room(mini(MEN, many)), 1.0))
	var way := G.vec(c.a).distance_to(G.vec(c.b))
	# Плотов не больше, чем есть кому на них плыть: хотя бы двое на каждый.
	var top := clampi(ceili(many / 2.0), 1, MOST)
	var more := clampi(lacking(full, mine.size(), way, many), 1 if mine.is_empty() else 0, maxi(0, top - mine.size()))
	var wood := int(_ask("have"))
	for r: Dictionary in mine:
		wood -= maxi(0, LogRaft.LOGS - int(r.n))
	while more > 0 and wood < more * LogRaft.LOGS:
		more -= 1
	if wood < 0 or mine.is_empty() and more < 1:
		return []  # вязать не из чего
	var fresh := []
	for i in more:
		var r := c.duplicate(true)
		r.merge({"id": randi() & 0xffffff, "side": 0, "k": 0.0, "yaw": _yaw_of(c), "n": 0, "tie": 0, "load": {}})
		rafts.append(r)
		fresh.append(r)
	# Полупустые плоты не гоняют: берут столько, на сколько наберётся груза и людей.
	var use := mini(mini(mine.size(), top), maxi(1, ceili(full))) + fresh.size()
	trip = {"what": what, "at": G.arr(at), "stage": "build", "t": 0.0, "men": mini(many, use * MEN), "use": (mine + fresh).slice(mine.size() + fresh.size() - use if fresh.size() > 0 else 0).slice(0, use).map(func(r: Dictionary) -> int: return int(r.id)), "turn": 0, "got": 0}
	_men.clear()
	_laying.clear()
	_tying.clear()
	_moving.clear()
	return next(q)


static func _yaw_of(r: Dictionary) -> float:
	var d := G.vec(r.b) - G.vec(r.a)
	return atan2(-d.x, -d.z)


## Плот, связанный на той стороне из добытых брёвен, пригнали домой: пусть и дальше служит. Недостающие брёвна добавят потом.
func adopt(far: Vector3, near: Vector3, n: int) -> void:
	if rafts.size() >= MOST:
		return
	var c := banks(_ask("home"), far + (far - near).normalized() * 8.0)
	if c.is_empty() or rafts.any(func(r: Dictionary) -> bool: return G.vec(r.a).distance_to(G.vec(c.a)) < 45.0):
		for r: Dictionary in rafts:
			if not c.is_empty() and int(r.n) < LogRaft.LOGS and int(r.side) == 0 and trip.is_empty() and G.vec(r.a).distance_to(G.vec(c.a)) < 45.0:
				r.n = mini(LogRaft.LOGS, int(r.n) + n)  # пригнанные брёвна идут в тот же плот
				break
		return
	c.merge({"id": randi() & 0xffffff, "side": 0, "k": 0.0, "yaw": _yaw_of(c), "n": mini(n, LogRaft.LOGS), "tie": 0, "load": {}})
	rafts.append(c)


# --- места


func raft(id: int) -> Dictionary:
	for r: Dictionary in rafts:
		if int(r.id) == id:
			return r
	return {}


func used() -> Array:
	return (trip.get("use", []) as Array).map(func(id: int) -> Dictionary: return raft(id)).filter(func(r: Dictionary) -> bool: return not r.is_empty())


## Где сходят на берег. Плоты стоят рядком, и у каждого свой сход.
func shore(r: Dictionary, side: int) -> Vector3:
	var p := G.vec(r.la if side == 0 else r.lb)
	var o := p + _beside(r)
	if G.world.water_level(o.x, o.z) < -900.0:
		p = o
	p.y = G.world.top(p.x, p.z)
	return p


func _beside(r: Dictionary) -> Vector3:
	var d := ((G.vec(r.b) - G.vec(r.a)) * Vector3(1, 0, 1)).normalized()
	return d.cross(Vector3.UP) * 3.3 * [0, 1, -1, 2, -2][rafts.find(r) % 5]


var _docks := {}  # плот -> [его место в ряду, стоянка у своего берега, у чужого]


## Где он стоит у этого берега: носом к нему, но весь на воде.
func _dock(r: Dictionary, side: int) -> Vector3:
	var i := rafts.find(r)
	var d: Array = _docks.get(int(r.id), [])
	if d.is_empty() or int(d[0]) != i:
		var a := G.vec(r.a) + _beside(r)
		var b := G.vec(r.b) + _beside(r)
		var yaw := _yaw_of(r)
		d = [i, LogRaft.off(a, yaw, b - a, a.distance_to(b) * 0.45), LogRaft.off(b, yaw, a - b, a.distance_to(b) * 0.45)]
		_docks[int(r.id)] = d
	return d[1 + side]


## Где плот сейчас. Вяжут его тут же, на мелкой воде у берега.
func place(r: Dictionary) -> Vector3:
	var a := _dock(r, 0)
	var b := _dock(r, 1)
	if int(r.tie) < 2:
		return a
	if int(r.side) == 1:
		var c := a
		a = b
		b = c
	return a.lerp(b, smoothstep(0.0, 1.0, float(r.k)))


# --- кому что делать


func holds(q: Person) -> bool:
	return not trip.is_empty() and _men.has(q.get_instance_id())


## Шаги для этого человека, если он при переправе. Пусто - пусть занимается своим.
func next(q: Person) -> Array:
	if trip.is_empty():
		return []
	var id := q.get_instance_id()
	if not _men.has(id):
		if not trip.stage in ["build", "out"] or _men.size() >= int(trip.men) or q.kid or q.guest and host is Crew:
			return []
		var seats := {}
		for m: Dictionary in _men.values():
			seats[int(m.raft)] = int(seats.get(int(m.raft), 0)) + 1
		var best := int(trip.use[0])
		for k: int in trip.use:
			if int(seats.get(k, 0)) < int(seats.get(best, 0)):
				best = k
		var taken := _men.values().filter(func(m: Dictionary) -> bool: return int(m.raft) == best).map(func(m: Dictionary) -> int: return int(m.seat))
		var seat := 0
		while seat in taken:
			seat += 1
		_men[id] = {"q": q, "raft": best, "seat": seat, "on": false, "idle": 0, "seen": 0.0}
	var m: Dictionary = _men[id]
	m.seen = 0.0
	match str(trip.stage):
		"build":
			return _lay(q)
		"out":
			return _board(q, m, 0) if int(raft(m.raft).side) == 0 else []
		"work":
			return _gather(q, m)
		"back":
			return _board(q, m, 1) if int(raft(m.raft).side) == 1 else []
		"unload":
			return _carry(q)
	return []


## Взялся за дело: до какого времени на него рассчитывают.
func _claim(list: Array[Array], t: float) -> Array:
	var mine := [_now + t]
	list.append(mine)
	return mine


## Сколько рук занято. Кто взялся и пропал - застрял в дороге, отвлёкся, - того не ждут: его долю берёт другой.
func _busy(list: Array[Array]) -> int:
	var n := 0
	for e in list:
		n += int(float(e[0]) > _now)
	return n


## Отдал или бросил свою долю. Сравнивают саму запись: числа у двоих бывают одинаковы.
static func _let(list: Array[Array], mine: Array) -> void:
	for i in list.size():
		if is_same(list[i], mine):
			list.remove_at(i)
			return


## Плот вяжут на глазах: бревно за бревном, потом две жерди верёвкой.
func _lay(q: Person) -> Array:
	var r: Dictionary = {}
	for o: Dictionary in used():
		if int(o.tie) < 2:
			r = o
			break
	if r.is_empty():
		return []
	var at := shore(r, 0)
	var spot := at.lerp(place(r), 0.35)
	spot.y = G.world.top(spot.x, spot.z)
	if int(r.n) + _busy(_laying) < LogRaft.LOGS:
		var from: Vector3 = _ask("home")
		var mine := _claim(_laying, CARRY + minf(G.flat(from - q.global_position).length() + G.flat(from - spot).length(), 90.0))
		var due := {}  # бревно в руках: см. Squad.in_hand
		var box := [true]
		var free := func() -> void:
			if box[0]:
				box[0] = false
				_let(_laying, mine)
				if due.has("log"):
					due.clear()
					_ask("give", "log", 1)
		return [{"go": from, "r": 2.2, "do": "lift", "t": 0.9, "face": from, "carry": "", "due": due, "undo": free, "fn": func() -> void:
				if _ask("take", "log", 1):
					due.log = 1
				else:
					q._drop_steps.call_deferred()
				G.snd.at("place_wood2", from, -8.0)},
			{"go": spot, "r": 1.7, "do": "drop", "t": 0.9, "face": place(r), "carry": "log", "due": due, "undo": free, "fn": func() -> void:
				if int(r.n) >= LogRaft.LOGS:
					free.call()  # пока шёл, его бревно положил другой: это снова в запас
					return
				due.clear()
				free.call()
				r.n = mini(LogRaft.LOGS, int(r.n) + 1)
				G.snd.at("place_wood", place(r), -3.0)
				G.snd.any("splash", 3, place(r), -12.0)}]
	if int(r.n) >= LogRaft.LOGS and _busy(_tying) < 1:
		var knot := _claim(_tying, 25.0)
		return [{"go": spot, "r": 1.6, "do": "tie", "t": 6.0, "face": place(r), "carry": "", "undo": func() -> void: _let(_tying, knot), "fn": func() -> void:
			_let(_tying, knot)
			r.tie = mini(2, int(r.tie) + 1)
			G.snd.any("creak", 3, place(r), -6.0)
			if int(r.tie) >= 2:
				G.snd.any("splash", 3, place(r), -4.0)}]
	return [_rest(at)]


## Ждать у воды, пока остальные доделают.
func _rest(at: Vector3) -> Dictionary:
	var a := G.rng.randf() * TAU
	return {"go": at + Vector3(cos(a), 0, sin(a)) * 1.6, "r": 1.6, "do": "wait", "t": 2.5, "carry": "", "fn": Callable()}


## На плот и до другого берега.
func _board(q: Person, m: Dictionary, side: int) -> Array:
	var r := raft(m.raft)
	var at := shore(r, side)
	var id := q.get_instance_id()
	return [{"go": at, "r": 2.0, "do": "wait", "t": 0.3, "wait": 60.0, "carry": "", "fn": Callable()},
		{"go": Vector3.INF, "r": 1.0, "do": LogRaft.seat(m.seat)[1], "t": 999.0, "carry": "", "fn": Callable(), "undo": func() -> void:
			if m.on:
				m.on = false
				_quit(m, r), "ride": func(p: Person, _dt: float) -> bool: return _sail(p, id, 1 - side)}]


## Отозвали посреди переправы: сходит с плота и добирается до ближнего берега сам, а не остаётся в воздухе там, где был плот.
func _quit(m: Dictionary, r: Dictionary) -> void:
	var n: Variant = _nodes.get(int(r.id))
	if is_instance_valid(m.q) and is_instance_valid(n):
		Rafting.ashore(m.q, n, shore(r, int(r.side) if float(r.k) < 0.5 else 1 - int(r.side)))


func _sail(q: Person, id: int, to: int) -> bool:
	var m: Dictionary = _men.get(id, {})
	var r := raft(int(m.get("raft", 0)))
	if m.is_empty() or r.is_empty():
		return true
	m.seen = 0.0
	if int(r.side) == to:
		m.on = false
		Boarding.send(q, shore(r, to) + Vector3(0.7 * (int(m.seat) - 1), 0.05, 0.3), null, null, Callable(), _nodes.get(int(r.id)) if is_instance_valid(_nodes.get(int(r.id))) else null)
		return true
	if not m.on:
		m.on = true
		G.snd.any("creak", 3, place(r), -10.0)
		var on: LogRaft = _nodes.get(int(r.id)) if is_instance_valid(_nodes.get(int(r.id))) else null
		if on:
			Boarding.send(q, on.global_transform * (LogRaft.seat(m.seat)[0] as Vector3), on)
			return false
	var n: LogRaft = _nodes.get(int(r.id)) if is_instance_valid(_nodes.get(int(r.id))) else null
	LogRaft.stand(q, n.global_transform if n else Transform3D(Basis(Vector3.UP, float(r.yaw)), place(r)), m.seat)
	return false


## Сколько таких штук ещё войдёт на плоты этой ходки.
func space(what: String) -> int:
	var n := 0
	for r: Dictionary in used():
		n += LogRaft.fits(what, r.load, MEN)
	return n


func _load(r: Dictionary, what: String, n: int) -> void:
	# Свой плот полон - кладут на соседний.
	for o: Dictionary in [r] + used():
		var k := mini(n, LogRaft.fits(what, o.load, MEN))
		if k > 0:
			o.load[what] = int(o.load.get(what, 0)) + k
			n -= k
	trip.got = int(trip.got) + 1


## Хватит ли: плоты полны, вечереет или столько и не надо.
func _enough() -> bool:
	var on := 0
	for r: Dictionary in used():
		on += int(r.load.get(trip.what, 0))
	return G.sky.hour() > LATE or space(trip.what) < 1 or float(trip.t) > 420.0 or on > 0 and on >= int(_ask("need", trip.what)) and space(trip.what) * 2 < on


func _gather(q: Person, m: Dictionary) -> Array:
	var r := raft(m.raft)
	if int(r.side) != 1 or G.flat(q.global_position - shore(r, 1)).length() > G.flat(q.global_position - shore(r, 0)).length() + 6.0:
		_men.erase(q.get_instance_id())  # остался на своём берегу
		return []
	if _enough():
		return [_rest(shore(r, 1))]
	var out := _job(q, trip.what, shore(r, 1), r)
	m.idle = 0 if not out.is_empty() else int(m.idle) + 1
	return out if not out.is_empty() else [_rest(shore(r, 1))]


## Добыть здесь и снести на плот.
func _job(q: Person, what: String, at: Vector3, r: Dictionary) -> Array:
	var c := G.vec(trip.at)
	var put := func(kind: String, n: int, carry: String) -> Dictionary:
		return {"go": at, "r": 1.8, "do": "drop", "t": 0.8, "face": place(r), "carry": carry, "fn": func() -> void:
			if trip.is_empty():
				return
			_load(r, kind, n)
			G.snd.at("place_wood" if kind in ["log", "bamboo"] else "place_stone", place(r), -4.0)}
	match what:
		"log":
			var it := _find(q, c, 60.0, func(d: Dictionary, i: Dictionary) -> bool: return d.t == "tree" and float(d.len) > 0.0 and d.log != "" and not i.get("young", false) and G.flat(i.p - G.player.global_position).length() > 4.0)
			if it.is_empty():
				return []
			host._taken[it.id] = true
			var beats := [0]
			var side := ((at - (it.p as Vector3)) * Vector3(1, 0, 1)).normalized()
			return [{"go": (it.p as Vector3) + side * 0.9, "r": 1.4, "do": "chop", "t": 45.0, "face": it.p, "carry": "", "undo": func() -> void: host._taken.erase(it.id), "each": func() -> bool:
					if G.flora.gone.has(it.id):
						return true
					if not G.flora._near.has(Flora.cell(it.p)):
						beats[0] += 1
						if int(beats[0]) > 9:
							G.flora.fell_far(it)
						return int(beats[0]) > 9
					return G.flora.chop(it, q.global_position, 2.4, true) <= 0.0, "fn": func() -> void: host._taken.erase(it.id)},
				{"go": Vector3.INF, "r": 1.0, "do": "cut", "t": 4.0, "face": it.p, "carry": "", "fn": func() -> void:
					var n := 0
					for b in G.loose.get_children():
						if b is LooseItem and str((b as LooseItem).st.id).begins_with("log") and (b as LooseItem).global_position.distance_to(it.p) < 13.0 and n < 3 and b.has_meta("own") and not b.is_queued_for_deletion():
							n += 1
							b.queue_free()}, put.call("log", 2, "log")]
		"stone", "block":
			var it := _find(q, c, 70.0, func(d: Dictionary, i: Dictionary) -> bool: return d.t == "rock" and float(d.r) < 2.4 and G.world.water_level(i.p.x, i.p.z) < -900.0)  # валун в реке не берут
			var p: Vector3 = it.p if not it.is_empty() else c + Vector3(G.rng.randf_range(-7, 7), 0, G.rng.randf_range(-7, 7))
			if G.world.water_level(p.x, p.z) > -900.0:
				return []
			p.y = G.world.top(p.x, p.z)
			return [{"go": p, "r": 1.6 + float(it.get("s", 0.6)), "do": "dig", "t": 8.0, "face": p, "carry": "", "fn": func() -> void:
				G.snd.any("pick", 3, p)
				Fx.burst(p + Vector3(0, 0.4, 0), Color("a5a09c"), 12, 2.4, 0.05)}, put.call(what, 5 if what == "stone" else 3, "block")]
		"clay", "adobe":
			var p := at + ((c - at) * Vector3(1, 0, 1)).normalized() * 3.0 + Vector3(G.rng.randf_range(-3, 3), 0, G.rng.randf_range(-3, 3))
			p.y = G.world.top(p.x, p.z)
			return [{"go": p, "r": 1.5, "do": "dig", "t": 7.0, "face": p, "carry": "", "fn": func() -> void: G.snd.at("step_dirt1", p, -4.0)}, put.call(what, 6, "sack")]
		"bamboo":
			var p := c + Vector3(G.rng.randf_range(-8, 8), 0, G.rng.randf_range(-8, 8))
			if G.world.water_level(p.x, p.z) > -900.0:
				return []
			p.y = G.world.top(p.x, p.z)
			return [{"go": p, "r": 2.0, "do": "cut", "t": 7.0, "carry": "", "fn": Callable()}, put.call("bamboo", 3, "bamboo")]
		"fiber", "food":
			var steps := []
			for i in 3:
				var it := _find(q, c, 60.0, func(d: Dictionary, o: Dictionary) -> bool:
					if d.t == "berry":
						return what == "food" and G.flora.has_berries(o)
					return d.t == "pick" and d.has("give") and (d.give as Dictionary).keys().any(func(id: String) -> bool: return id == "fiber" if what == "fiber" else id in Squad.EAT))
				if it.is_empty():
					break
				host._taken[it.id] = true
				steps.append({"go": it.p, "r": 1.0, "do": "lift", "t": 1.2, "face": it.p, "carry": "", "undo": func() -> void: host._taken.erase(it.id), "fn": func() -> void:
					host._taken.erase(it.id)
					if FloraDefs.LIST[it.k].t == "berry":
						G.flora.gone["b" + str(it.id)] = G.sky.day() + 3
						G.flora.rebuild_at(it.p)
					else:
						G.flora.remove(it, FloraDefs.LIST[it.k].get("grow", 4))})
			if not steps.is_empty():
				steps.append(put.call(what, steps.size() * 3, "sack"))
			return steps
		"meat":
			return Larder.hunt(q, at, 85.0, func(n: float) -> void:
				if not trip.is_empty():
					_load(r, "meat", maxi(2, int(n))))
	return []


## Ближнее подходящее на том берегу.
func _find(q: Person, c: Vector3, far: float, test: Callable) -> Dictionary:
	var best := {}
	var bs := 1e9
	for k: Vector2i in G.flora._near:
		if G.flat(Vector3((k.x + 0.5) * Flora.CELL, 0, (k.y + 0.5) * Flora.CELL) - c).length() > far + Flora.CELL:
			continue
		for it: Dictionary in G.flora._near[k].items:
			var p: Vector3 = it.p
			if G.flat(p - c).length() > far or host._taken.has(it.id) or G.flora.gone.has(it.id) or absf(p.y - c.y) > 9.0 or not test.call(FloraDefs.LIST[it.k], it):
				continue
			var s := G.flat(p - q.global_position).length() + G.flat(p - c).length() * 0.4
			if s < bs and not Ford.crosses(q.global_position, p):
				bs = s
				best = it
	return best


## С плота в кучу.
func _carry(q: Person) -> Array:
	for r: Dictionary in used():
		for what: String in r.load:
			var n := mini(int(r.load[what]), {"log": 2, "bamboo": 2, "stone": 5, "block": 3}.get(what, LogRaft.EACH))
			if n < 1:
				continue
			r.load[what] = int(r.load[what]) - n
			var from := shore(r, 0)
			var to: Vector3 = _ask("home")
			var mine := _claim(_moving, CARRY + minf(G.flat(from - q.global_position).length() + G.flat(from - to).length(), 90.0))
			var box := [true]
			var due := {what: n}
			var done := func() -> void:
				if box[0]:
					due.clear()
					box[0] = false  # донёс или бросил по дороге - подберут; второй раз не считаем
					_let(_moving, mine)
					_ask("give", what, n)
			var carry: String = {"log": "log", "bamboo": "bamboo", "stone": "block", "block": "block", "meat": "carcass"}.get(what, "sack")
			return [{"go": from, "r": 1.9, "do": "lift", "t": 0.9, "face": place(r), "carry": "", "due": due, "undo": done, "fn": func() -> void: G.snd.at("place_wood2", from, -8.0)},
				{"go": to, "r": 2.1, "do": "drop", "t": 0.7, "face": to, "carry": carry, "wait": 90.0, "due": due, "undo": done, "fn": func() -> void:
					done.call()
					G.snd.at("place_wood" if what in ["log", "bamboo"] else "place_stone", to, -4.0)}]
	return [_rest(shore(used()[0], 0))] if not used().is_empty() else []


# --- ход дела


func tick(dt: float) -> void:
	if rafts.is_empty():
		return
	if not trip.is_empty():
		_run(dt)
	_draw(dt)


func _run(dt: float) -> void:
	trip.t = float(trip.t) + dt
	_now += dt
	for id: int in _men.keys():
		var m: Dictionary = _men[id]
		m.seen = float(m.seen) + dt
		if not is_instance_valid(m.q) or (m.q as Person).dead:
			_men.erase(id)
		elif not (m.q as Person)._steps.is_empty():
			m.seen = 0.0
		elif float(m.seen) > 25.0:
			_men.erase(id)  # отозвали на другое дело
	var all := used()
	if all.is_empty() or _men.is_empty() and float(trip.t) > 30.0:
		settle()
		return
	if (G.sky.hour() > 19.5 or G.sky.hour() < 5.0) and all.all(func(r: Dictionary) -> bool: return float(r.k) <= 0.0):
		# Стемнело. Кто на воде, тот доплывает; с того берега сперва возвращаются.
		if all.all(func(r: Dictionary) -> bool: return int(r.side) == 0) or trip.stage == "back" and float(trip.t) > 120.0:
			settle()
			return
		if trip.stage != "back":
			_stage("back")
	match str(trip.stage):
		"build":
			if all.all(func(r: Dictionary) -> bool: return int(r.tie) >= 2):
				_stage("out")
			elif float(trip.t) > 600.0:
				settle()
		"out", "back":
			var to := 1 if trip.stage == "out" else 0
			for r: Dictionary in all:
				if int(r.side) != to:
					_float(r, to, dt)
					if trip.is_empty():
						return
			if all.all(func(r: Dictionary) -> bool: return int(r.side) == to):
				_stage("work" if to == 1 else "unload")
		"work":
			# Все вернулись к плотам - пора.
			var ready := _enough() or _men.values().all(func(m: Dictionary) -> bool: return int(m.idle) > 2)
			if ready and _men.values().all(func(m: Dictionary) -> bool: return (m.q as Person)._steps.is_empty() or (m.q as Person)._steps[0].get("do", "") == "wait") or float(trip.t) > 540.0:
				_stage("back")
		"unload":
			if _busy(_moving) < 1 and all.all(func(r: Dictionary) -> bool: return LogRaft.weight(r.load) < 1.0):
				trip.turn = int(trip.turn) + 1
				if float(_ask("need", trip.what)) * float(LogRaft.KG[trip.what]) > 150.0 and int(trip.got) > 0 and int(trip.turn) < RUNS and G.sky.hour() < 15.0:
					trip.got = 0
					_stage("out")
				else:
					close()
			elif float(trip.t) > 400.0:
				settle()


func _stage(s: String) -> void:
	trip.stage = s
	trip.t = 0.0
	for m: Dictionary in _men.values():
		m.idle = 0
		m.seen = 0.0


## Плот идёт, когда на нём все его люди. Кто замешкался, того ждут недолго.
func _float(r: Dictionary, to: int, dt: float) -> void:
	var mine := _men.values().filter(func(m: Dictionary) -> bool: return int(m.raft) == int(r.id))
	var on := mine.filter(func(m: Dictionary) -> bool: return m.on).size()
	if float(r.k) <= 0.0 and (on < mine.size() and float(trip.t) < 45.0 or on < 1 and float(trip.t) < 90.0):
		return
	if on < 1 and to == 1:
		settle()  # никто так и не пришёл
		return
	var a := G.vec(r.a)
	var b := G.vec(r.b)
	# Плоты держат дистанцию: следующий отходит, когда передний уже в пути.
	for o: Dictionary in used():
		if is_same(o, r):
			break
		if int(o.side) != to and float(o.k) < float(r.k) + 6.0 / maxf(a.distance_to(b), 6.0):
			return
	# За первые метры плот разворачивают носом по ходу.
	var want := _yaw_of(r) + (0.0 if to == 1 else PI)
	r.yaw = lerp_angle(float(r.yaw), want, 1.0 - exp(-dt * 0.9))
	var slow := clampf(1.15 - absf(angle_difference(float(r.yaw), want)) * 0.5, 0.25, 1.0)
	r.k = minf(1.0, float(r.k) + dt * LogRaft.PACE * slow / maxf(a.distance_to(b), 1.0))
	if float(r.k) >= 1.0:
		r.side = to
		r.k = 0.0
		G.snd.any("splash", 3, place(r), -8.0)


## Домой: плоты привязаны у своего берега, люди свободны.
func close() -> void:
	trip = {}
	_men.clear()


## Довезли, пока никто не смотрел: груз дома, плоты у берега.
func settle() -> void:
	var men := _men.values()
	close()
	for m: Dictionary in men:
		if is_instance_valid(m.q) and m.on:
			(m.q as Person)._drop_steps()  # сходит сам, см. _quit
	for r: Dictionary in rafts:
		if (int(r.side) != 0 or float(r.k) > 0.0) and is_instance_valid(_nodes.get(int(r.id))):
			Rafting.let_go(_nodes[int(r.id)])  # с этого ещё сходят, а свой стоит у берега
			_nodes.erase(int(r.id))
		r.side = 0
		r.k = 0.0
		for what: String in r.load:
			if int(r.load[what]) > 0:
				_ask("give", what, int(r.load[what]))
		r.load = {}


## Хозяин ушёл совсем: с ним и всё, что нарисовано.
func drop() -> void:
	settle()
	for id: int in _nodes:
		if is_instance_valid(_nodes[id]):
			Rafting.let_go(_nodes[id])
	_nodes.clear()


func _draw(dt: float) -> void:
	_clock -= dt
	for r: Dictionary in rafts:
		var id := int(r.id)
		var p := place(r)
		var n: LogRaft = _nodes.get(id) if is_instance_valid(_nodes.get(id)) else null
		var near := Rim.near(p, n != null or int(r.tie) < 2, Rim.RAFT)
		if not near:
			if n:
				n.queue_free()
				_nodes.erase(id)
			continue
		if n == null:
			n = LogRaft.new(id)
			G.folk.add_child(n)
			n.put(p, float(r.yaw), true)
			_nodes[id] = n
		n.laid = int(r.n)
		n.ties = int(r.tie)
		n.load = r.load
		n.going = float(r.k) > 0.0
		n.fresh()
		n.put(p, float(r.yaw))
		if _clock <= 0.0:
			n.title = "%s: %s" % [_ask("word"), Lang.t("плот")]
			n.moor(Vector3.INF if n.going or int(r.tie) < 2 else shore(r, int(r.side)))
	if _clock <= 0.0:
		_clock = 1.0


# --- запись


## Недовезённое считаем довезённым: после загрузки людей на плоту уже нет.
func restore(list: Array) -> void:
	rafts = list
	for r: Dictionary in rafts:
		r.id = int(r.id)
	settle()
