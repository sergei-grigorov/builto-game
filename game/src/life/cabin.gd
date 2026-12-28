class_name Cabin
extends RefCounted
## Дома, которые строит отряд: чертёж (CabinPlan) разложен на детали, люди берут их по нескольку, несут и ставят снизу вверх,
## работают с разных сторон, наверх поднимаются по стремянке, лесам или через дверь с пола. Здесь же готовые дома: где в них дверь,
## чьи кровати и как туда пройти. Обстановку раскладывает Furnish.

const WINDOW := 60  # сколько ближних деталей просматривает тот, кто ищет дело
const GAP := 2.4  # проход между домами в ряду
const HAND := 2.05  # до этой высоты над ногами достают
const FAR := 92.0  # дальше людей не видно, и работа идёт по часам
const EMPTY := {}

var s: Squad
var todo: Array = []  # что ещё поставить, по порядку: см. CabinPlan, восьмым - номер дома
var houses: Array[Dictionary] = []  # и строящиеся, и готовые
var fit := Furnish.new(self)
var credit: Dictionary = {}  # обрезки: сырьё -> доля штуки
var ver := 0
var _held: Array = []  # детали в руках: {e, m, at, t}
var _works: Works = null
var _bill: Dictionary = {}  # сырьё -> сколько ещё нужно, долями
var _bill_old := true
var _stop: Dictionary = {}  # дом -> что мешает его заложить: [{it} или {b}]
var _stop_t := 0
var _said: Dictionary = {}
var _taken: Dictionary = {}
var _clock := 0.0
var _beds: Array[Build.Piece] = []
var _beds_t := 0
var _dusk := 0.0


func _init(of: Squad) -> void:
	s = of


# --- заказ


## Земля в осях дома, считая от его пола.
static func ground(t: Transform3D, x: float, z: float) -> float:
	var p := t * Vector3(x, 0, z)
	return G.world.top(p.x, p.z) - t.origin.y


## Дома на этих местах: начало - середина пола, -z - лицо. Очередь общая, начатые раньше дома идут первыми.
func lay(o: Dictionary, seats: Array) -> void:
	var base := 0.0
	for e: Array in todo:
		base = maxf(base, float(e[6]))
	base = (floorf(base / 100000.0) + 1.0) * 100000.0 if not todo.is_empty() else 0.0
	for i in seats.size():
		var t: Transform3D = seats[i]
		var no := houses.size()
		var h := CabinPlan.make(o, func(x: float, z: float) -> float: return ground(t, x, z), no + int(absf(t.origin.x)) % 5)
		var parts: Array = h.parts
		h.erase("parts")
		h.t = t
		h.o = o.duplicate()
		h.n = parts.size()
		h.left = parts.size()
		h.up = false
		h.built = false
		houses.append(h)
		for e: Array in parts:
			e[1] = t * (e[1] as Transform3D)
			e[6] = float(e[6]) + base + i * 100000.0
			e.append(no)
			todo.append(e)
	s.site.queue = todo
	s.site.at = (seats[0] as Transform3D).origin
	_stop_t = 0
	_bill_old = true
	_said.clear()
	_move_store(houses[-seats.size()])
	ver += 1


## Склад стройки рядом с домом, но не на его месте. Старый оставляют, если он под рукой.
func _move_store(h: Dictionary) -> void:
	var t: Transform3D = h.t
	if s.depot != Vector3.INF and s.depot.distance_to(t.origin) < 13.0 and houses.all(func(q: Dictionary) -> bool: return _off(q, s.depot) > 2.4):
		return
	var best := Vector3.INF
	var bs := 1e9
	var r: Rect2 = h.foot
	for k in 24:
		var a := k * TAU / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		var far := 3.2 + maxf(absf(d.x) * maxf(-r.position.x, r.end.x), absf(d.z) * maxf(-r.position.y, r.end.y))
		var p := t * (d * far)
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) > -900.0 or houses.any(func(q: Dictionary) -> bool: return _off(q, p) < 2.6) or not G.build.structure.near(p + Vector3(0, 0.5, 0), 2.2).is_empty():
			continue
		var c := absf(p.y - t.origin.y) * 3.0 + (4.0 if d.z < -0.5 else 0.0) + p.distance_to(G.player.global_position) * 0.2
		if c < bs:
			bs = c
			best = p
	s.depot = best if best != Vector3.INF else s.spot(2.5)


## Сколько от места, занятого домом. Меньше нуля - внутри.
static func _off(h: Dictionary, p: Vector3) -> float:
	var q := (h.t as Transform3D).affine_inverse() * p
	var r: Rect2 = h.foot
	var d := Vector2(maxf(r.position.x - q.x, q.x - r.end.x), maxf(r.position.y - q.z, q.z - r.end.y))
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() if d.x > 0.0 or d.y > 0.0 else maxf(d.x, d.y)


## Простая избушка там, куда смотрит игрок: прежний приказ «дом здесь».
func quick() -> String:
	var o := CabinPlan.tidy({"kind": "hut", "wall": "log", "roof": "thatch", "size": 0, "floors": 1})
	var p := G.player
	var at := p.global_position + (p.look() * Vector3(1, 0, 1)).normalized() * 7.0
	var h := CabinPlan.make(o)
	var q := seat(h, at, atan2(at.x - p.global_position.x, at.z - p.global_position.z))
	if q.bad != "":
		return q.bad
	lay(o, [q.t])
	return ""


## Встанет ли дом сюда: {t, bad, trees}. Деревья и камни не помеха - их уберут сами.
func seat(h: Dictionary, at: Vector3, yaw: float) -> Dictionary:
	var b := Basis(Vector3.UP, yaw)
	var r: Rect2 = h.foot
	var lo := 1e9
	var hi := -1e9
	var wet := false
	var nx := maxi(2, ceili(r.size.x / 1.5))
	var nz := maxi(2, ceili(r.size.y / 1.5))
	for i in nx + 1:
		for j in nz + 1:
			var x := r.position.x + r.size.x * i / nx
			var z := r.position.y + r.size.y * j / nz
			var p := at + b * Vector3(x, 0, z)
			var y := G.world.top(p.x, p.z)
			wet = wet or G.world.water_level(p.x, p.z) > -900.0
			if absf(x) <= float(h.hx) + 0.3 and absf(z) <= float(h.hz) + 0.3 or float(h.front) > 2.0:
				lo = minf(lo, y)
				hi = maxf(hi, y)
	var t := Transform3D(b, Vector3(at.x, hi + 0.16, at.z))
	var out := {"t": t, "bad": "", "trees": 0}
	var most := 0.9 if float(h.front) > 2.0 else 1.6
	if wet:
		out.bad = Lang.t("Здесь вода")
	elif hi - lo > most:
		out.bad = Lang.t("Слишком неровно: перепад %s м, а можно до %s") % [G.fmt(snappedf(hi - lo, 0.1)), G.fmt(most)]
	else:
		out.bad = _hinder(h, t)
	out.trees = trees(h, t).size()
	return out


## Что стоит на этом месте и мешает: постройка, костёр, склад, другой дом.
func _hinder(h: Dictionary, t: Transform3D) -> String:
	var r: Rect2 = h.foot
	var c := t * Vector3(r.get_center().x, 0, r.get_center().y)
	for q in houses:
		var a: Rect2 = q.foot
		if _clash(t, r.grow(0.7), q.t, a):
			return Lang.t("Слишком близко к другому дому: нужен проход")
	for f: Fire in G.fires.list:
		if _off({"t": t, "foot": r}, f.global_position) < 1.8:
			return Lang.t("Здесь костёр: отойди от огня")
	if s.depot != Vector3.INF and not s.store.is_empty() and _off({"t": t, "foot": r}, s.depot) < 2.2:
		return Lang.t("Здесь склад отряда")
	var inv := t.affine_inverse()
	for id in G.build.structure.near(c + Vector3(0, 1.0, 0), r.size.length() * 0.5 + 1.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null:
			continue
		var q := inv * p.xf.origin
		var e := p.size.length() * 0.35
		if q.x > r.position.x - e and q.x < r.end.x + e and q.z > r.position.y - e and q.z < r.end.y + e:
			return Lang.t("Мешает деревенский дом") if p.folk > 0 else Lang.t("Мешает постройка: %s") % Lang.low(Items.title(p.item))
	for k: String in G.folk._live:
		for l: Array in (G.folk.villages[k] as Dictionary).get("lots", []):
			if Vector2(l[0], l[2]).distance_to(G.flat(c)) < r.size.length() * 0.5 + 3.6:
				return Lang.t("Мешает деревенский дом")
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and _off({"t": t, "foot": r}, (n as Vehicle).global_position) < (n as Vehicle)._len * 0.5:
			return Lang.t("Мешает судно")
	return ""


static func _clash(a: Transform3D, r: Rect2, b: Transform3D, q: Rect2) -> bool:
	for k in 2:
		var t := a if k == 0 else b
		var u := b if k == 0 else a
		var m := r if k == 0 else q
		var o := q if k == 0 else r
		var lo := Vector2(1e9, 1e9)
		var hi := -lo
		for i in 4:
			var p := t.affine_inverse() * (u * Vector3(o.position.x if i % 2 else o.end.x, 0, o.position.y if i / 2 else o.end.y))
			lo = lo.min(Vector2(p.x, p.z))
			hi = hi.max(Vector2(p.x, p.z))
		if lo.x > m.end.x or hi.x < m.position.x or lo.y > m.end.y or hi.y < m.position.y:
			return false
	return true


## Деревья и валуны на месте дома.
static func trees(h: Dictionary, t: Transform3D) -> Array:
	var out := []
	var cell := Flora.cell(t.origin)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for it: Dictionary in G.flora._near.get(cell + Vector2i(dx, dz), EMPTY).get("items", []):
				var d: Dictionary = FloraDefs.LIST[it.k]
				if d.t in ["tree", "rock"] and not G.flora.gone.has(it.id) and _off({"t": t, "foot": h.foot}, it.p) < (0.9 if d.t == "tree" else 0.3):
					out.append(it)
	return out


## Дома в ряд: n штук бок о бок с проходом, середина ряда здесь.
func row(h: Dictionary, at: Vector3, yaw: float, n: int) -> Array:
	var out := []
	var r: Rect2 = h.foot
	var b := Basis(Vector3.UP, yaw)
	for i in n:
		var p := at + b * Vector3((i - (n - 1) * 0.5) * (r.size.x + GAP), 0, 0)
		out.append(seat(h, p, yaw))
	return out


func busy() -> bool:
	return not todo.is_empty() or not _held.is_empty()


## Сырьё на всё, что ещё не поставлено.
func bill() -> Dictionary:
	if _bill_old:
		_bill_old = false
		_bill = {}
		for e: Array in todo:
			_count(e, 1.0)
	var out := {}
	for id: String in _bill:
		if float(_bill[id]) > 0.01:
			out[id] = ceili(float(_bill[id]) - 0.01)
	return out


func _count(e: Array, k: float) -> void:
	var c := CabinPlan.cost(e[0], e[2])
	if not c.is_empty():
		_bill[c[0]] = float(_bill.get(c[0], 0.0)) + float(c[1]) * k


## Одной строкой, что делается: этап и доля готового.
func note() -> String:
	if not busy():
		return fit.note()
	var e: Array = todo[0] if not todo.is_empty() else _held[0].e
	var h: Dictionary = houses[e[7]]
	return "%s: %s, %d%%" % [CabinPlan.title(h.o), CabinPlan.STAGE[e[4]], int(100.0 * (1.0 - float(h.left) / maxf(1.0, h.n)))]


# --- кому что делать


func work(q: Person) -> Array:
	if not busy():
		s._advance("house", s._after())
		return []
	var got := _clearing(q)
	if not got.is_empty():
		return got
	got = _claim(q)
	if not got.is_empty():
		return _carry_out(q, got)
	got = _supply(q)
	return got if not got.is_empty() else _aside(q)


## Без дела у стройки не топчутся: отходят к складу.
func _aside(q: Person) -> Array:
	for h in houses:
		if not h.built and _off(h, q.global_position) < 0.8:
			return [{"go": s._by_depot(q), "r": 1.6, "do": "drop", "t": 0.2, "carry": "", "fn": Callable()}]
	return []


## Мешают дерево, валун или брошенные вещи: сперва место расчищают.
func _clearing(q: Person) -> Array:
	if Time.get_ticks_msec() > _stop_t:
		_stop_t = Time.get_ticks_msec() + 2500
		_stop.clear()
		for i in houses.size():
			if houses[i].built or houses[i].up:
				continue
			var list := []
			for it: Dictionary in trees(houses[i], houses[i].t):
				list.append({"it": it})
			for n: Node in G.loose.get_children():
				var b := n as LooseItem
				if b and not b.towed and not b.is_queued_for_deletion() and _off(houses[i], b.global_position) < 0.1:
					list.append({"b": b})
			for a in G.fauna.list:
				if not a.dead and _off(houses[i], a.global_position) < -0.2:
					a.scare((houses[i].t as Transform3D).origin)  # чтобы не осталась за стенами
			if not list.is_empty():
				_stop[i] = list
	for i: int in _stop:
		for d: Dictionary in _stop[i]:
			if d.has("it") and not _taken.has(d.it.id):
				return _fell(q, d.it)
			if d.has("b") and is_instance_valid(d.b) and not _taken.has(d.b.get_instance_id()):
				return _tidy(q, d.b)
	return []


func _fell(q: Person, it: Dictionary) -> Array:
	_taken[it.id] = true
	s._taken[it.id] = true
	var done := func() -> void:
		_taken.erase(it.id)
		s._taken.erase(it.id)
		_stop_t = 0
	var side := ((s.depot - (it.p as Vector3)) * Vector3(1, 0, 1)).normalized()
	if FloraDefs.LIST[it.k].t == "rock":
		return [{"go": it.p, "r": 1.6 + float(it.get("s", 0.6)), "do": "dig", "t": 9.0, "face": it.p, "carry": "", "undo": done, "fn": func() -> void:
				Fx.burst((it.p as Vector3) + Vector3(0, 0.4, 0), Color("a5a09c"), 14, 2.4, 0.05)
				G.snd.any("pick", 3, it.p)
				G.flora.remove(it, 9999)
				done.call()}, s._put_step(q, "stone", 5, "block")]
	return [{"go": (it.p as Vector3) + side * 0.9, "r": 1.4, "do": "chop", "t": 45.0, "face": it.p, "carry": "", "undo": done, "each": func() -> bool:
			return G.flora.gone.has(it.id) or G.flora.chop(it, q.global_position, 2.4) <= 0.0, "fn": done},
		{"go": Vector3.INF, "r": 1.0, "do": "cut", "t": 4.0, "face": it.p, "carry": "", "fn": func() -> void:
			G.flora.grub(str(it.id))
			var n := 0
			for b in G.loose.get_children():
				if b is LooseItem and str((b as LooseItem).st.id).begins_with("log") and (b as LooseItem).global_position.distance_to(it.p) < 13.0 and n < 3 and not b.has_meta("own") and not b.is_queued_for_deletion():
					n += 1
					b.queue_free()}, s._put_step(q, "log", 3, "log")]


## Вещь с места стройки - в запас, а чего в запас не берут, рядом со складом.
func _tidy(q: Person, b: LooseItem) -> Array:
	var i := b.get_instance_id()
	_taken[i] = true
	var st := [{}]
	var due := {}  # в руках: см. Squad.in_hand
	return [{"go": b.global_position, "r": 1.7, "do": "lift", "t": 0.8, "face": b.global_position, "carry": "", "undo": func() -> void: _taken.erase(i), "fn": func() -> void:
			_taken.erase(i)
			var it := instance_from_id(i) as LooseItem
			if it and not it.is_queued_for_deletion():
				st[0] = it.st
				due[it.st.id] = int(it.st.get("n", 1))
				it.queue_free()},
		{"go": s._by_depot(q), "r": 1.6, "do": "drop", "t": 0.5, "face": s.depot, "carry": "block", "due": due, "undo": func() -> void:
			if not (st[0] as Dictionary).is_empty():
				G.loose.drop(st[0], q.global_position + Vector3(0, 0.8, 0))  # отвлекли по дороге: положил, где стоял
				st[0] = {}, "fn": func() -> void:
			_stop_t = 0
			due.clear()
			if (st[0] as Dictionary).is_empty():
				return
			if (st[0] as Dictionary).size() <= 2 and Items.get_def(st[0].id).c in ["raw", "build", "food"]:
				s.add(st[0].id, int(st[0].get("n", 1)))
			else:
				G.loose.drop(st[0], s._by_depot(q) + Vector3(0, 0.6, 0))}]


## Короб детали в осях дома.
func _box(e: Array) -> AABB:
	if e.size() > 8:
		return e[8]
	var x := (houses[e[7]].t as Transform3D).affine_inverse() * (e[1] as Transform3D)
	var h := (e[2] as Vector3) * 0.5
	var b := x.basis.orthonormalized()
	var r := b.x.abs() * h.x + b.y.abs() * h.y + b.z.abs() * h.z
	e.append(AABB(x.origin - r, r * 2.0))
	return e[8]


## Можно ли браться: всё, на что она опирается, уже стоит или его вот-вот положат. Соседи по ряду друг друга не ждут.
func _open(e: Array, k: int) -> bool:
	if _stop.has(e[7]) and e[4] in ["base", "floor", "mark"]:
		return false
	var box := _box(e).grow(0.08)
	for i in k:
		var o: Array = todo[i]
		# Сперва дешёвая проверка: почти все детали лежат в стороне.
		if o[7] == e[7] and (o.size() < 9 or box.intersects(o[8]) or str(o[0])[0] == "@") and _waits(e, box, o):
			return false
	for d: Dictionary in _held:
		# Ту, что взяли раньше, донесут раньше: пока идут за этой, она ляжет. А не ляжет - подождут на месте, см. _raise.
		if float(d.e[6]) < float(e[6]) and (d.get("deep", 0) as int) > 0 and _waits(e, box, d.e):
			return false
	return true


## Лежит ли под деталью то, что ещё в чужих руках.
func _early(e: Array) -> bool:
	var box := _box(e).grow(0.08)
	return _held.any(func(d: Dictionary) -> bool: return float(d.e[6]) < float(e[6]) and _waits(e, box, d.e))


func _waits(e: Array, box: AABB, o: Array) -> bool:
	if o[7] != e[7]:
		return false
	if e[4] == "cellar" and o[4] == "cellar" and str(o[0]).begins_with("@"):
		return not str(e[0]).begins_with("@") or float(e[6]) - float(o[6]) > 4.0
	if str(o[0]).begins_with("@"):
		return o[4] != "mark" or e[4] == "base"
	if not box.intersects(_box(o)):
		return false
	return o[0] != e[0] or o[4] != e[4] or absf((e[1] as Transform3D).origin.y - (o[1] as Transform3D).origin.y) > 0.04


const AT_ONCE: Dictionary = {"wall": 3, "floor": 4, "roof": 2, "stairs": 3, "porch": 3}


## Взять ближние по очереди детали, которые уже можно ставить, на свободном месте.
func _claim(q: Person) -> Array:
	var best := -1
	var bs := 1e9
	var spot := {}
	var found := 0
	for k in mini(todo.size(), WINDOW):
		var e: Array = todo[k]
		if found > 7 or best >= 0 and k > 34 and bs < 5.0:
			break
		if not _open(e, k) or not _can_pay(e):
			continue
		var st := _stand(e, q)
		found += 1
		var score := k * 0.12 + G.flat((st.at as Vector3) - q.global_position).length() * 0.05
		for d: Dictionary in _held:
			var near := (d.at as Vector3).distance_to(st.at)
			score += 14.0 if near < 0.9 else 5.0 if near < 1.7 else 0.0
		if score < bs:
			bs = score
			best = k
			spot = st
	if best < 0 or bs > 24.0 and _held.size() > 2:
		return []
	var m := (q.brain as Mate).m
	var e: Array = todo[best]
	var out := [_take(best, m, spot)]
	var most := 6 if e[0] in ["block", "brick", "adobe"] and (e[2] as Vector3).x < 1.3 else int(AT_ONCE.get(e[4], 1))
	var k := best
	while k < mini(todo.size(), best + 24) and out.size() < most:
		var o: Array = todo[k]
		if o[7] == e[7] and o[4] == e[4] and o[0] == e[0] and _open(o, k) and _can_pay(o):
			var st := _stand(o, q)
			if (st.way as PackedVector3Array).is_empty() == (spot.way as PackedVector3Array).is_empty() and (st.at as Vector3).distance_to(spot.at) < 1.9 and absf((st.at as Vector3).y - (spot.at as Vector3).y) < 0.8:
				out.append(_take(k, m, st))
				continue
		k += 1
	return out


func _take(k: int, m: Dictionary, st: Dictionary) -> Dictionary:
	var e: Array = todo[k]
	todo.remove_at(k)
	var d := {"e": e, "m": m, "at": st.at, "st": st, "t": 0, "deep": 1 if _early(e) else 0}
	_pay(e, 1.0)
	_count(e, -1.0)
	_held.append(d)
	return d


# --- чем платят


## Хватает ли на деталь: сперва готовым, потом сырьём и обрезками.
func _can_pay(e: Array) -> bool:
	var c := CabinPlan.cost(e[0], e[2])
	if c.is_empty():
		return true
	var r := CabinPlan.ready(e[0], e[2])
	if not r.is_empty() and s.count(r[0]) + float(credit.get(r[0], 0.0)) >= float(r[1]) and s.count(r[0]) > 0:
		return true
	return s.count(c[0]) + float(credit.get(c[0], 0.0)) >= float(c[1])


## k: 1 - взять из запаса, -1 - вернуть.
func _pay(e: Array, k: float) -> void:
	var c := CabinPlan.cost(e[0], e[2])
	if c.is_empty():
		return
	if k > 0.0:
		var r := CabinPlan.ready(e[0], e[2])
		if not r.is_empty() and s.count(r[0]) > 0 and s.count(r[0]) + float(credit.get(r[0], 0.0)) >= float(r[1]):
			c = r
		e[3].paid = c[0]
	elif e[3].get("paid", c[0]) != c[0]:
		c = CabinPlan.ready(e[0], e[2])
	var left := float(credit.get(c[0], 0.0)) - float(c[1]) * k
	while left < -0.0001 and s.count(c[0]) > 0:
		s.add(c[0], -1)
		left += 1.0
	while left >= 1.0:
		s.add(c[0], 1)
		left -= 1.0
	credit[c[0]] = maxf(0.0, left)


## Вернуть деталь в очередь на её место.
func _release(d: Dictionary) -> void:
	if not d in _held:
		return
	_held.erase(d)
	_pay(d.e, -1.0)
	_count(d.e, 1.0)
	var i := 0
	while i < todo.size() and float(todo[i][6]) < float(d.e[6]):
		i += 1
	todo.insert(i, d.e)


## Чего не хватает больше всего - за тем и идут, но не все за одним.
func _supply(q: Person) -> Array:
	var m := (q.brain as Mate).m
	var need := bill().duplicate()
	var coming := {}
	for o: Dictionary in s.mates:
		if o.job == "house" and str(o.get("raw", "")) != "" and not is_same(o, m):
			var p := s.person(o)
			if p and not p._steps.is_empty():
				coming[o.raw] = float(coming.get(o.raw, 0.0)) + float({"log": 3, "stone": 5, "clay": 5, "plank": 4}.get(o.raw, 2))
	if need.has("plank"):
		# Доски пилят из брёвен.
		need.log = float(need.get("log", 0)) + maxf(0.0, float(need.plank) - s.count("plank") - float(coming.get("plank", 0.0))) / 4.0
	var order := []
	for id: String in need:
		var lack := float(need[id]) - s.count(id) - float(coming.get(id, 0.0))
		if lack > 0.0:
			order.append([lack / float(need[id]) + (0.6 if id == _first_lack() else 0.0), id])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in order:
		var id: String = r[1]
		var got := s.work(q, id) if id in ["log", "plank", "stone", "fiber"] else s._craft(q, id)
		if not got.is_empty():
			m.raw = id
			return got
		var tried := int(_said.get("%s?" % id, 0)) + 1
		_said["%s?" % id] = tried
		if tried > 14 and not _said.has(id):
			_said[id] = true
			_instead(id)
	m.raw = ""
	return []


## Чего рядом не найти, без того обходятся: глину заменяет камень, солому и черепицу - дранка. Стройка не встаёт из-за одного материала.
const ELSE: Dictionary = {"tiles": "shingle", "thatch": "shingle", "plaster": "ashlar", "brick": "block", "adobe": "block"}


func _instead(id: String) -> void:
	var was := ""
	var now := ""
	for e: Array in todo:
		if ELSE.has(e[0]) and CabinPlan.cost(e[0], e[2])[0] == id:
			was = e[0]
			now = ELSE[e[0]]
			e[0] = now
			(e[3] as Dictionary).erase("paint")
	_bill_old = true
	if was == "":
		G.say(Lang.t("%s: для дома не хватает, а рядом не найти: %s. Принеси, и продолжим") % [s.word(), Lang.low(Items.title(id))], "bad")
	else:
		G.say(Lang.t("%s: рядом не найти: %s. Вместо этого берём другое: %s") % [s.word(), Lang.low(Items.title(id)), Lang.low(Items.title(now))])


## Чем занята первая деталь, за которую нечем платить.
func _first_lack() -> String:
	for k in mini(todo.size(), 12):
		if not _can_pay(todo[k]):
			return CabinPlan.cost(todo[k][0], todo[k][2])[0]
	return ""


# --- откуда ставят


## Где встать, чтобы дотянуться: {at - место ног, way - дорога туда от земли, пусто - стоит на земле, ladder - [низ, верх] стремянки}.
func _stand(e: Array, q: Person) -> Dictionary:
	var h: Dictionary = houses[e[7]]
	var x := (h.t as Transform3D).affine_inverse() * (e[1] as Transform3D)
	var c := x.origin
	var f := int(e[5])
	var floors := int(h.floors)
	var stage: String = e[4]
	var a := x.basis.x.normalized() * ((e[2] as Vector3).x * 0.5 - 0.3)
	var ends: Array[Vector3] = [c]
	if (e[2] as Vector3).x > 1.9 and absf(a.y) < 0.4:
		ends = [c - a, c + a, c] as Array[Vector3]
	match stage:
		"mark":
			return _on_ground(h, c + Vector3(signf(c.x), 0, signf(c.z)) * 0.6)
		"cellar":
			var side := 1.0 if q.seed_v % 2 else -1.0
			return _on_ground(h, Vector3((h.pit as Vector3).x + side * 2.1, 0, c.z) if c.z > -2.4 else c + Vector3(0, 0, -1.2))
		"porch":
			var side := signf(c.x - _door_x(h, c.x)) if absf(c.x - _door_x(h, c.x)) > 0.3 else 1.0 if q.seed_v % 2 else -1.0
			return _lift(h, Vector3(_door_x(h, c.x) + side * 1.75, 0, c.z), c)
		"roof":
			return _roofing(h, e, c, ends, q)
		"stairs":
			if c.z < -float(h.hz) - 0.25:
				if f <= 1:
					return _lift(h, Vector3(c.x, 0, c.z - 0.8), c)
				return _from_gallery(h, f - 1, c)
			return _inside(h, f - 1, c, q)
		"floor":
			if f > 0:
				return _inside(h, f - 1, c, q)
	if f > 0 and stage != "fit" and _aloof(h, c) > 0.05 or f > 0 and stage == "wall" and absf(c.z) > float(h.hz) + 0.05 and absf(c.x) > float(h.hx) + 0.05:
		return _lift(h, _beside(h, c), c)  # пояс, углы и брус снаружи верхнего этажа
	if f > 0:
		return _inside(h, f, c, q)
	if e[0] == "door":
		return _inside(h, 0, c, q)  # навешивают изнутри, пройдя в проём: снаружи мешает крыльцо
	# Нижний этаж: с улицы, с того конца, что ближе к краю и где свободно.
	var best := {}
	var bs := 1e9
	for p in ends:
		if _deep(h, p) > 1.1:
			continue
		var st := _lift(h, _beside(h, p), p)
		var w := G.flat((st.at as Vector3) - q.global_position).length() * 0.1
		for d: Dictionary in _held:
			w += 3.0 if (d.at as Vector3).distance_to(st.at) < 1.3 else 0.0
		if w < bs:
			bs = w
			best = st
	return best if not best.is_empty() else _inside(h, 0, c, q)


static func _door_x(h: Dictionary, x: float) -> float:
	var best := 0.0
	var bd := 1e9
	for r: Dictionary in h.rooms:
		var d := absf((r.door as Vector3).x - x)
		if d < bd:
			bd = d
			best = (r.door as Vector3).x
	return best


## Насколько точка внутри стен и насколько снаружи.
static func _deep(h: Dictionary, p: Vector3) -> float:
	return minf(float(h.hx) - absf(p.x), float(h.hz) - absf(p.z))


static func _aloof(h: Dictionary, p: Vector3) -> float:
	return maxf(absf(p.x) - float(h.hx), absf(p.z) - float(h.hz)) - 0.12


## Место у стены снаружи, напротив этой точки.
static func _beside(h: Dictionary, p: Vector3) -> Vector3:
	var ax := float(h.hx) + CabinPlan.RIM
	var az := float(h.hz) + CabinPlan.RIM
	if ax - absf(p.x) < az - absf(p.z):
		return Vector3((ax + 0.62) * (1.0 if p.x >= 0.0 else -1.0), 0, clampf(p.z, -az, az))
	return Vector3(clampf(p.x, -ax, ax), 0, (az + 0.62) * (1.0 if p.z >= 0.0 else -1.0))


func _on_ground(h: Dictionary, p: Vector3) -> Dictionary:
	var t: Transform3D = h.t
	var w := t * Vector3(p.x, 0, p.z)
	w.y = G.world.top(w.x, w.z)
	return {"at": w, "way": PackedVector3Array(), "ladder": []}


## С земли, а если высоко - со стремянки, приставленной к стене. c - куда тянутся.
func _lift(h: Dictionary, p: Vector3, c: Vector3) -> Dictionary:
	var out := _on_ground(h, p)
	var t: Transform3D = h.t
	var goal := t * c
	var up := goal.y - (out.at as Vector3).y
	if up <= HAND:
		return out
	var n := ((out.at as Vector3) - goal) * Vector3(1, 0, 1)
	n = n.normalized() if n.length() > 0.1 else t.basis.z * -1.0
	var g: Vector3 = out.at
	var feet := Vector3(g.x, goal.y - 1.35, g.z)
	var tall := feet.y - g.y
	var foot := g + n * (0.20 * tall - 0.14)
	foot.y = G.world.top(foot.x, foot.z)
	out.way = PackedVector3Array([foot + n * 0.35, feet])
	out.ladder = [foot, feet - n * 0.32 + Vector3(0, 1.0, 0)]
	out.at = feet
	return out


## Изнутри с пола этажа f, в дверь и по лестнице; до верхних рядов - с невысокой стремянки.
func _inside(h: Dictionary, f: int, c: Vector3, q: Person) -> Dictionary:
	var t: Transform3D = h.t
	var r: Dictionary = h.rooms[clampi(f, 0, (h.rooms as Array).size() - 1)]
	if int(h.floors) == 1:
		var bd := 1e9
		for o: Dictionary in h.rooms:
			var d := absf((o.c as Vector3).x - c.x) + (0.05 if q.seed_v % 2 and (o.c as Vector3).x > c.x else 0.0)
			if d < bd:
				bd = d
				r = o
	var half: Vector2 = r.half
	var p := Vector3(clampf(c.x, r.c.x - half.x + 0.5, r.c.x + half.x - 0.5), r.c.y, clampf(c.z, r.c.z - half.y + 0.5, r.c.z + half.y - 0.5))
	if r.has("hatch") and f > 0 and Vector2(p.x, p.z).distance_to(r.hatch) < 1.0:
		p.x = (r.hatch as Vector2).x - 1.0  # не над лазом
	var way := PackedVector3Array()
	var from: PackedVector3Array = r.way
	for i in range(from.size() - 1, -1, -1):
		way.append(t * from[i])
	way.append(t * p)
	var out := {"at": t * p, "way": way, "ladder": []}
	if c.y - p.y > HAND:
		var feet := t * Vector3(p.x, c.y - 1.45, p.z)
		var n := (t * p - t * Vector3(c.x, p.y, c.z)) * Vector3(1, 0, 1)
		n = n.normalized() if n.length() > 0.15 else t.basis.z
		way.append(feet)
		out.way = way
		out.ladder = [t * p + n * (0.12 * (feet.y - (t * p).y)), feet - n * 0.28 + Vector3(0, 0.75, 0)]
		out.at = feet
	return out


## С галереи этажа f.
func _from_gallery(h: Dictionary, f: int, c: Vector3) -> Dictionary:
	var t: Transform3D = h.t
	var r: Dictionary = h.rooms[f]
	var from: PackedVector3Array = r.way
	var way := PackedVector3Array()
	for i in range(from.size() - 1, 0, -1):
		way.append(t * from[i])
	var y: float = (r.door as Vector3).y
	var p := Vector3(clampf(c.x, -float(h.hx) + 0.2, float(h.hx) - 0.4), y, -float(h.hz) - 0.85)
	way.append(t * p)
	var out := {"at": t * p, "way": way, "ladder": []}
	if c.y - y > HAND:
		var feet := t * Vector3(p.x, c.y - 1.4, p.z)
		way.append(feet)
		out.way = way
		out.ladder = [t * (p + Vector3(0, 0, 0.35)), feet + t.basis.z * 0.25 + Vector3(0, 0.75, 0)]
		out.at = feet
	return out


## Место на скате: u - поперёк конька, v - вдоль.
static func _on_roof(h: Dictionary, u: float, v: float, y: float) -> Vector3:
	return Vector3(u, y, v) if h.ridge == "z" else Vector3(v, y, u)


## Крыша. Фронтоны и прогоны ставят с торцов или изнутри, кровлю - со стремянки у края и дальше ступая по уже положенной. У дома выше
## одного этажа у свеса стоят леса.
func _roofing(h: Dictionary, e: Array, c: Vector3, ends: Array[Vector3], q: Person) -> Dictionary:
	var t: Transform3D = h.t
	var span := float(h.hx if h.ridge == "z" else h.hz)
	var u := c.x if h.ridge == "z" else c.z
	var v := c.z if h.ridge == "z" else c.x
	var skin: bool = e[0] in CabinPlan.ROOFING or c.y > float(h.ry) - 0.35 or float(h.slope) == 0.0
	if not skin:
		if int(h.floors) > 1:
			return _inside(h, int(h.floors) - 1, c, q)
		var best := {}
		for p in ends:
			if _deep(h, p) < 1.0 and (best.is_empty() or G.flat((h.t as Transform3D) * p - q.global_position).length() < G.flat((best.at as Vector3) - q.global_position).length()):
				best = _lift(h, _beside(h, p), Vector3(p.x, c.y, p.z))
		return best if not best.is_empty() else _inside(h, 0, c, q)
	var side := signf(u) if absf(u) > 0.35 else 1.0 if q.seed_v % 2 else -1.0
	var edge := span + 0.30
	var eave := float(h.ry) - edge * float(h.slope)
	var way := PackedVector3Array()
	var out := {"way": way, "ladder": []}
	var low := c.y - 1.25 if absf(u) > span * 0.5 or float(h.slope) == 0.0 else eave - 0.55
	var work_v := v
	if int(h.floors) > 1:
		# Леса: зигзагом до верхнего настила.
		var deck := scaffold_top(h)
		work_v = clampf(v, -1.4, 1.4)
		for p in scaffold_way(h, side):
			way.append(t * p)
		low = deck
		way.append(t * _on_roof(h, side * (edge + 0.75), work_v, deck))
		out.scaf = side
	else:
		var foot := t * _on_roof(h, side * (edge + 0.95 + 0.16 * low), v, 0.0)
		foot.y = G.world.top(foot.x, foot.z)
		var top := t * _on_roof(h, side * (edge + 0.55), v, low)
		way.append(foot + (t.basis * _on_roof(h, side * 0.4, 0.0, 0.0)))
		way.append(top)
		out.ladder = [foot, t * _on_roof(h, side * (edge + 0.16), v, maxf(low + 1.0, eave + 0.55))]
	if absf(u) <= span * 0.5 and float(h.slope) > 0.0:
		# Верхний ряд и конёк: с нижнего ряда, ногами на скате.
		var at := minf(absf(u) + (1.05 if e[0] in CabinPlan.ROOFING else 0.8), span - 0.05)
		way.append(t * _on_roof(h, side * (edge - 0.2), work_v, float(h.ry) - (edge - 0.2) * float(h.slope)))
		way.append(t * _on_roof(h, side * at, v, float(h.ry) - at * float(h.slope)))
	out.way = way
	out.at = way[-1]
	return out


const DECK := 2.3  # не выше этого от яруса до яруса лесов


## Верхний настил лесов: так, чтобы нижний ряд кровли был по грудь.
static func scaffold_top(h: Dictionary) -> float:
	var span := float(h.hx if h.ridge == "z" else h.hz)
	return float(h.ry) - (span * 0.88) * float(h.slope) - 1.35


## Дорога по лесам с земли до верхнего яруса, в осях дома.
static func scaffold_way(h: Dictionary, side: float) -> PackedVector3Array:
	var span := float(h.hx if h.ridge == "z" else h.hz)
	var u := side * (span + 1.05)
	var top := scaffold_top(h)
	var n := maxi(1, ceili((top + 0.2) / DECK))
	var out := PackedVector3Array()
	var g := ground(h.t, u, -1.9) if h.ridge == "z" else ground(h.t, -1.9, u)
	out.append(_on_roof(h, u + side * 0.7, -2.1, g))
	for i in n:
		var z := -1.35 if i % 2 == 0 else 1.35
		var y0 := g if i == 0 else top * i / n
		out.append(_on_roof(h, u, z, y0))
		out.append(_on_roof(h, u, z, top * (i + 1) / n))
	return out


# --- сама работа


## Шаги: взять у склада, донести, поставить. Наверх и внутрь - дорожкой Trip.
func _carry_out(q: Person, got: Array) -> Array:
	var m := (q.brain as Mate).m
	m.raw = ""
	var e: Array = got[0].e
	var item: String = e[0]
	var steps := []
	var paid := not CabinPlan.cost(item, e[2]).is_empty()
	var kind := "" if not paid or item in ["window", "shutter"] else "plank" if item == "door" else item
	if paid and s.depot != Vector3.INF and s.depot.distance_to(q.global_position) < 60.0:
		steps.append({"go": s._by_depot(q), "r": 1.7, "do": "lift", "t": 0.5, "face": s.depot, "carry": "", "fn": Callable()})
	var st: Dictionary = got[0].st
	var way: PackedVector3Array = st.way
	if way.is_empty():
		for i in got.size():
			var d: Dictionary = got[i]
			d.again = func() -> void:
				q._steps.push_front({"go": Vector3.INF, "r": 1.0, "do": "build", "t": 1.0, "face": (d.e[1] as Transform3D).origin, "carry": kind, "undo": _release.bind(d), "fn": _raise.bind(d)})
			steps.append({"go": d.at if i == 0 or (d.at as Vector3).distance_to(got[i - 1].at) > 0.9 else Vector3.INF, "r": 0.9, "do": "dig" if item == "@dig" else "build", "t": CabinPlan.toil(d.e), "face": (d.e[1] as Transform3D).origin, "carry": kind, "undo": _release.bind(d), "fn": _raise.bind(d)})
		return steps
	var acts := []
	var trip := Trip.work(way, acts, kind)
	for d: Dictionary in got:
		var a := {"t": CabinPlan.toil(d.e), "face": (d.e[1] as Transform3D).origin, "at": d.at, "undo": _release.bind(d), "fn": _raise.bind(d)}
		acts.append(a)
		d.again = func() -> void:
			a.t = 1.0
			acts.push_front(a)
	var lad: Array = st.ladder
	if not lad.is_empty():
		trip.first = func() -> void: works().ladder(lad[0], lad[1])
		trip.after = func() -> void: works().leave(lad[0])
	steps.append({"go": way[0], "r": 0.8, "do": "drop", "t": 0.05, "carry": kind, "fn": Callable()})
	steps.append({"go": Vector3.INF, "r": 1.0, "do": "build", "t": 0.0, "carry": kind, "ride": func(p: Person, dt: float) -> bool: return trip.go(p, dt), "undo": func() -> void:
		var down := trip.drop(q)
		if down and q.brain is Mate:
			(q.brain as Mate).trip = down, "fn": Callable()})
	return steps


func works() -> Works:
	if not is_instance_valid(_works):
		_works = Works.new()
		G.folk.add_child(_works)
	return _works


## Держат ли человека здесь приставная лестница или леса.
func props(p: Vector3) -> bool:
	return is_instance_valid(_works) and _works.holds(p)


## Поставить деталь на место.
func _raise(d: Dictionary, quiet := false) -> void:
	if not d in _held:
		return
	var e: Array = d.e
	var h: Dictionary = houses[e[7]]
	var at: Vector3 = (e[1] as Transform3D).origin
	if not quiet and _hits_player(e):
		_release(d)
		if not _said.has("aside") or Time.get_ticks_msec() > int(_said.aside):
			_said.aside = Time.get_ticks_msec() + 9000
			G.say(Lang.t("%s: отойди, ты стоишь на месте стройки") % d.m.name, "bad")
		return
	for o in todo:
		if float(o[6]) >= float(e[6]):
			break
		if _waits(e, _box(e).grow(0.08), o):
			_release(d)  # опору так и не положили: кто-то бросил дело
			return
	if d.has("again") and _early(e):
		(d.again as Callable).call()  # под неё ещё не положили: подождать
		return
	_held.erase(d)
	match str(e[0]):
		"@peg":
			works().peg(e[7], at)
			G.snd.at("nail", at, -8.0)
		"@dig":
			var got := {"dirt": 0.0, "stone": 0, "ore": 0}
			Mine._dig(at, (e[2] as Vector3).x, got)
			s.add("dirt", int(float(got.dirt) * 2.0))
			s.add("stone", int(got.stone))
		_:
			var data: Dictionary = (e[3] as Dictionary).duplicate()
			data.erase("paid")
			if e[4] == "cellar" and e[0] == "barrel":
				# Дно ямы вышло каким вышло: бочка стоит на нём, а не по чертежу.
				var y := G.world.surface(at.x, at.z, at.y + 1.0) + (e[2] as Vector3).y * 0.5 - 0.02
				e[1] = Transform3D((e[1] as Transform3D).basis, Vector3(at.x, y if absf(y - at.y) < 1.2 else at.y, at.z))
			var id := G.build.add(e[0], e[1], e[2], data, true)
			if not quiet and G.build.parts.has(id):
				var stuff: String = (G.build.parts[id] as Build.Piece).stuff
				G.snd.at("place_wood" if stuff in ["wood", "thatch"] else "place_stone", at, -5.0)
				if e[4] == "base":
					Fx.dust(at, 1.2)
	if e[4] == "wall" and not h.up:
		h.up = true
		works().unpeg(e[7])
		for a in G.fauna.list:
			if not a.dead and _deep(h, (h.t as Transform3D).affine_inverse() * a.global_position) > 0.0:
				if Rim.hidden(a.global_position):
					a.global_position = outside(a.global_position) + Vector3(0, 0.2, 0)
					a.reset_physics_interpolation()
				else:
					a.scare((h.t as Transform3D).origin)  # выбегает сам, стена ещё не сомкнулась
	h.left = int(h.left) - 1
	_check_done(int(e[7]))


func _hits_player(e: Array) -> bool:
	if str(e[0]).begins_with("@") or G.player.rest != "" and G.player.asleep:
		return false
	var p := (e[1] as Transform3D).affine_inverse() * (G.player.global_position + Vector3(0, 0.9, 0))
	var b := (e[1] as Transform3D).basis
	var r := (e[2] as Vector3) * 0.5 + Vector3(0.28 + absf(b.x.y) * 0.6, 0.28 + absf(b.y.y) * 0.6, 0.28 + absf(b.z.y) * 0.6)
	return absf(p.x) < r.x and absf(p.y) < r.y and absf(p.z) < r.z


func _check_done(i: int) -> void:
	var h: Dictionary = houses[i]
	if int(h.left) > 0:
		return
	h.built = true
	ver += 1
	works().unpeg(i)
	works().strike(i)
	_beds_t = 0
	if not busy():
		s.site.erase("queue")
		credit.clear()
		s._advance("house", s._after())
	G.say(Lang.t("%s: %s - готово. Прикажи обставить, и можно жить") % [s.word(), Lang.low(CabinPlan.title(h.o))], "ok")
	G.snd.ui("learn", -6.0)


## Каждую секунду: кто бросил деталь, вернуть её; вдали от игрока стройка идёт по часам; в домах зажигают свет.
func tick(dt: float) -> void:
	for d: Dictionary in _held.duplicate():
		var q := s.person(d.m)
		d.t = int(d.t) + 1 if q == null or q._steps.is_empty() else 0
		if int(d.t) > 2:
			_release(d)
	if busy():
		_scaffolds()
		_by_clock(dt)
	fit.tick(dt)
	_dusk -= dt
	if _dusk < 0.0 and not houses.is_empty():
		_dusk = 6.0
		_evening()
	if is_instance_valid(_works):
		_works.tick()


func _scaffolds() -> void:
	var e: Array = todo[0] if not todo.is_empty() else _held[0].e
	var h: Dictionary = houses[e[7]]
	if e[4] == "roof" and int(h.floors) > 1:
		works().raise(e[7], h)


## Игрок далеко: людей нет, но дело идёт. Материал добывают сами, поэтому без запаса медленнее.
func _by_clock(dt: float) -> void:
	var h: Dictionary = houses[(todo[0] if not todo.is_empty() else _held[0].e)[7]]
	if (h.t as Transform3D).origin.distance_to(G.player.global_position) < FAR or G.sky.hour() < 6.0 or G.sky.hour() > 20.0:
		return
	var n := s.mates.filter(func(m: Dictionary) -> bool: return m.job == "house" and s.person(m) == null).size()
	if n == 0:
		return
	_clock += dt * minf(n, 10.0)
	while not todo.is_empty() and _clock > 0.0:
		var e: Array = todo[0]
		_clock -= CabinPlan.toil(e) + CabinPlan.HAUL
		if _can_pay(e):
			_raise(_take(0, s.mates[0], {"at": (e[1] as Transform3D).origin, "way": PackedVector3Array(), "ladder": []}), true)
			continue
		var c := CabinPlan.cost(e[0], e[2])
		_clock -= float(CabinPlan.GATHER.get(c[0], 3.0)) * 2.0
		s.add(c[0], 2 + int(c[1]))


# --- в доме живут


func lives() -> bool:
	return houses.any(func(h: Dictionary) -> bool: return h.built)


## В какой комнате эта точка: [дом, комната] или пусто.
func room_at(p: Vector3, any := true) -> Array:
	for h in houses:
		if not h.built and (not any or not h.up) or (h.t as Transform3D).origin.distance_squared_to(p) > 400.0:
			continue
		var q := (h.t as Transform3D).affine_inverse() * p
		if absf(q.x) > float(h.hx) + 1.0 or absf(q.z) > float(h.hz) + 1.0:
			continue
		for r: Dictionary in h.rooms:
			var o: Vector3 = q - (r.c as Vector3)
			if absf(o.x) < (r.half as Vector2).x + 0.12 and absf(o.z) < (r.half as Vector2).y + 0.12 and o.y > -0.6 and o.y < 2.2:
				return [h, r]
	return []


## Спальные места, которые стоят в доме, а с комнатой - только в ней. Без заснувших: лежанки на ночь сюда не входят.
func spots(h: Dictionary, only := {}) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	var inv := (h.t as Transform3D).affine_inverse()
	for r: Dictionary in h.rooms:
		if not only.is_empty() and not is_same(r, only):
			continue
		var half: Vector2 = r.half
		for id in G.build.structure.near((h.t as Transform3D) * ((r.c as Vector3) + Vector3(0, 0.6, 0)), half.length() + 0.4):
			var p: Build.Piece = G.build.parts.get(id)
			if p == null or p.fix != "bed" or p.folk > 0 or p in out:
				continue
			var q := inv * p.xf.origin - (r.c as Vector3)
			if absf(q.x) < half.x and absf(q.z) < half.y and q.y > -0.2 and q.y < 1.6:
				out.append(p)
	out.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.id < b.id)
	return out


## Кровати в домах отряда, кроме той, где спит игрок. Заодно решает, кому какая.
func beds() -> Array[Build.Piece]:
	if Time.get_ticks_msec() < _beds_t:
		return _beds
	_beds_t = Time.get_ticks_msec() + 3000
	_beds = []
	for h in houses:
		if h.built:
			_beds.append_array(spots(h))
	var mine := _beds.filter(_is_mine)
	if mine.is_empty() and _beds.size() > s.mates.size():
		mine = [_beds[0]]  # игрок ещё не ложился, но место за ним
	for p: Build.Piece in mine:
		_beds.erase(p)
	_deal()
	return _beds


## Там, где игрок лёг в последний раз, его и место. См. Game.sleep.
static func _is_mine(p: Build.Piece) -> bool:
	return G.player.home != Vector3.INF and G.player.home.distance_to(p.xf.origin + Vector3(0, 0.6, 0) + p.xf.basis.x * 0.9) < 0.4


const REACH := 90.0  # дальше от работы в свой дом ночевать не идут
var _own: Dictionary = {}  # человек -> его кровать
var _left: Array[String] = []  # кому кровати в домах не досталось


static func _who(m: Dictionary) -> String:
	return "%s %s %s" % [m.get("village", ""), m.get("index", ""), m.name]


## Дойдёт ли он ночевать сюда: кто идёт за игроком - если игрок рядом, остальные - от своего поста или от склада.
func _reaches(m: Dictionary, p: Vector3) -> bool:
	if m.job == "follow":
		return p.distance_to(G.player.global_position) < 45.0
	var at := G.vec(m.post) if m.job in ["stay", "guard"] and m.has("post") else s.depot if s.depot != Vector3.INF else G.vec(m.at)
	return p.distance_to(at) < REACH


## Раздать кровати: у кого есть своя, тот на ней и остаётся, остальным - по порядку.
func _deal() -> void:
	var free := _beds.duplicate()
	var was := _own
	_own = {}
	_left = []
	for again: bool in [true, false]:
		for m in s.mates:
			var k := _who(m)
			if _own.has(k):
				continue
			for p: Build.Piece in free:
				if (not again or was.get(k) == p) and _reaches(m, p.xf.origin):
					_own[k] = p
					free.erase(p)
					break
	for m in s.mates:
		if not _own.has(_who(m)):
			_left.append(_who(m))


## Кровать этого человека в доме отряда.
func bed_of(m: Dictionary) -> Build.Piece:
	if houses.is_empty():
		return null
	beds()
	var p: Build.Piece = _own.get(_who(m))
	return p if p and G.build.parts.get(p.id) == p and _reaches(m, p.xf.origin) else null


## Который он среди тех, кому кровати в доме не досталось: по этому счёту им раздают места в лагере и лежанки.
func turn(m: Dictionary) -> int:
	if houses.is_empty():
		return s.mates.find(m)
	beds()
	return _left.find(_who(m))


## Место на полу под лежанку для того, кому не досталось кровати ни в доме, ни в лагере. null - и на полу тесно.
func nook(m: Dictionary) -> Variant:
	if houses.is_empty():
		return null
	var i := turn(m) - s.camp_beds()
	if turn(m) < 0 or i < 0 and m.job != "follow":
		return null
	if _rolls_ver != ver or Time.get_ticks_msec() > _rolls_t:
		_rolls_ver = ver
		_rolls_t = Time.get_ticks_msec() + 120000
		_rolls = []
		for h in houses:
			var o := (h.t as Transform3D).origin
			if not h.built:
				continue
			for r: Dictionary in h.rooms:
				var got := fit.rolls(h, r) if o.distance_to(G.player.global_position) < 62.0 else []
				if got.is_empty() and o.distance_to(G.player.global_position) >= 62.0:
					# Вдали от игрока стен нет в расчёте: ложатся рядком посреди комнаты.
					for k in 3:
						var x := (h.t as Transform3D) * Transform3D(Basis.IDENTITY, (r.c as Vector3) + Vector3((k - 1) * 0.9, 0, 0))
						got.append([x, PackedVector3Array([x.origin])])
				_rolls.append_array(got)
	var all := _rolls.filter(func(q: Array) -> bool: return _reaches(m, (q[0] as Transform3D).origin))
	if i < 0:
		i = all.size() - 1 - turn(m)  # в лагерь за спиной игрока не уходят: стелют с другого края
	return all[i][0] if i >= 0 and i < all.size() else null


var _rolls: Array = []  # где стелют на ночь: [место, дорожка]
var _rolls_ver := -1
var _rolls_t := 0


func way_in(h: Dictionary, r: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in r.way:
		out.append((h.t as Transform3D) * p)
	out.reverse()
	return out


## Дорожка от двери к месту в комнате: у обставленной она уже посчитана в обход мебели.
func _to_spot(h: Dictionary, r: Dictionary, to: Vector3) -> PackedVector3Array:
	var inv := (h.t as Transform3D).affine_inverse()
	for q: Array in _rolls:
		if (q[0] as Transform3D).origin.distance_to(to) < 0.05:
			return q[1]
	for q: Array in r.get("paths", []):
		if G.flat((h.t as Transform3D) * (q[0] as Vector3) - to).length() < 0.4:
			var out := PackedVector3Array()
			for p: Vector3 in q[1]:
				out.append((h.t as Transform3D) * p)
			return out
	var l := inv * to
	l.y = (r.c as Vector3).y
	l.x = clampf(l.x, (r.c as Vector3).x - (r.half as Vector2).x + 0.3, (r.c as Vector3).x + (r.half as Vector2).x - 0.3)
	l.z = clampf(l.z, (r.c as Vector3).z - (r.half as Vector2).y + 0.3, (r.c as Vector3).z + (r.half as Vector2).y - 0.3)
	return PackedVector3Array([(h.t as Transform3D) * l])


## Куда идти сейчас, чтобы попасть в to: в дверь, из двери или мимо угла дома. b.trip - если пора идти дорожкой. Отдаёт точку.
func lead(q: Person, b: Mate, to: Vector3) -> Vector3:
	if houses.is_empty():
		return to
	var here := room_at(q.global_position)
	var there := room_at(to, false)
	b.led = Vector3.INF
	if not here.is_empty():
		if not there.is_empty() and is_same(here[1], there[1]):
			if b._bed_at != Vector3.INF:
				# К кровати - в обход стола, а не напролом.
				b.trip = Trip.walk(_shorten(_to_spot(here[0], here[1], to), q.global_position))
				b.led = to
			return to
		var out := _to_spot(here[0], here[1], q.global_position)
		out.reverse()
		var way := way_in(here[0], here[1])
		way.reverse()
		b.trip = Trip.walk(_shorten(out + way, q.global_position))
		return to
	if not there.is_empty():
		var way := way_in(there[0], there[1])
		# У дверей толпа: кто ждёт вторым рядом, тоже идёт дорожкой, а не топчется, пока не решит спать на траве.
		if G.flat(way[0] - q.global_position).length() < (1.0 if b._toss < 6.0 else 2.8):
			b.trip = Trip.walk(way + _to_spot(there[0], there[1], to))
			b.led = to
			return to
		to = way[0]
	return _round(q, b, to)


## Начинать дорожку не с её начала, если человек уже дальше.
static func _shorten(way: PackedVector3Array, p: Vector3) -> PackedVector3Array:
	var best := 0
	for i in mini(way.size(), 6):
		if way[i].distance_to(p) < way[best].distance_to(p) - 0.05:
			best = i
	return way.slice(best)


## Вокруг домов и штабелей, а не сквозь.
func _round(q: Person, b: Mate, to: Vector3) -> Vector3:
	var now := Route._now()
	if b.road.is_empty() or G.flat(b.road_to - to).length() > 0.7 or now > b.road_t:
		b.road_to = to
		b.road_t = now + 3.0
		var all := []
		for h in houses:
			if (h.up or h.built) and G.flat((h.t as Transform3D).origin - q.global_position).length() < Route.LOOK:
				all.append(Route.slab(h.t, float(h.hx) + 0.28, float(h.hz) + 0.28))
				if h.has("pit"):  # погреб рядом с домом обходят, а не падают в яму
					all.append(Route.slab((h.t as Transform3D) * Transform3D(Basis.IDENTITY, (h.pit as Vector3) - Vector3(0, 0, 1.0)), 1.5, 2.9))
				if float(h.front) > 0.6 and h.built:
					var d := (h.t as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -float(h.hz) - float(h.front) * 0.5))
					if float(h.front) > 2.0:
						all.append(Route.slab(d, float(h.hx), float(h.front) * 0.5))
		if s._heap and s._heap.has_method("rects"):
			for r: Array in s._heap.rects():
				var heap := Route._rect(r[0], r[1])
				all.append(heap)
				if Route.gap(heap, q.global_position) < -0.05 and G.world.top(q.global_position.x, q.global_position.z) < q.global_position.y - 0.4:
					# Забрался на штабель: слезает с него, а не топчется наверху.
					var off := Route.leave(heap, q.global_position)
					if not off.is_empty():
						b.trip = Trip.walk(off)
						return to
		b.road = Route.around(q.global_position, to, all) if not all.is_empty() else PackedVector3Array([to])
	while b.road.size() > 1 and G.flat(b.road[0] - q.global_position).length() < 0.6:
		b.road.remove_at(0)
	return b.road[0] if not b.road.is_empty() else to


## Оказался внутри строящегося дома или у него выросли стены вокруг: где стоять снаружи.
func outside(p: Vector3) -> Vector3:
	for h in houses:
		if (h.up or h.built) and _off(h, p) < 0.3:
			var way: PackedVector3Array = h.rooms[0].way
			var o := (h.t as Transform3D) * way[-1]
			o.y = G.world.top(o.x, o.z)
			return o
	return p


## Вечером в обставленных домах зажигают свет, а в холод топят печь: дрова из запаса.
func _evening() -> void:
	var h := G.sky.hour()
	var dark := h > 17.5 and h < 23.0 or h > 5.0 and h < 6.6
	for d in houses:
		if not d.built or (d.t as Transform3D).origin.distance_to(G.player.global_position) > 70.0:
			continue
		var home := s.mates.any(func(m: Dictionary) -> bool: return G.flat(G.vec(m.at)).distance_to(G.flat((d.t as Transform3D).origin)) < 40.0)
		for r: Dictionary in d.rooms:
			var c := (d.t as Transform3D) * ((r.c as Vector3) + Vector3(0, 1.0, 0))
			for id in G.build.structure.near(c, (r.half as Vector2).length() + 0.4):
				var p: Build.Piece = G.build.parts.get(id)
				if p and p.fix == "lamp" and p.data.has("cab") and home:
					p.data.on = dark
					p.data.left = 1.0
			if home and (dark or G.sky.temperature(c) < 4.0):
				for f: Fire in G.fires.list:
					if f.boxed() and G.flat(f.global_position - c).length() < (r.half as Vector2).length() and absf(f.global_position.y + 1.0 - c.y) < 1.5 and not f.lit and f.fuel < 60.0:
						var wood := "firewood" if s.count("firewood") > 0 else "log"
						if s.spend({wood: 1}):
							f.add_fuel(wood)
							f.ignite()


# --- сохранение


func save() -> Dictionary:
	if houses.is_empty():
		return {}
	var left := todo.duplicate()
	var cash := credit.duplicate()
	for d: Dictionary in _held:
		# Что в руках, то ещё не поставлено, а материал на него уже взят: он идёт в обрезки.
		var i := 0
		while i < left.size() and float(left[i][6]) < float(d.e[6]):
			i += 1
		left.insert(i, d.e)
		var c := CabinPlan.cost(d.e[0], d.e[2])
		if not c.is_empty():
			if d.e[3].get("paid", c[0]) != c[0]:
				c = CabinPlan.ready(d.e[0], d.e[2])
			cash[c[0]] = float(cash.get(c[0], 0.0)) + float(c[1])
	return {"todo": left.map(func(e: Array) -> Array: return e.slice(0, 8).duplicate(true)), "houses": houses.duplicate(true), "credit": cash, "fit": fit.save()}


func restore(d: Dictionary) -> void:
	todo.assign(d.get("todo", []))
	houses.assign(d.get("houses", []))
	credit = d.get("credit", {})
	fit.restore(d.get("fit", {}))
	_held.clear()
	_beds_t = 0
	_bill_old = true
	for h in houses:
		h.left = 0
	for e: Array in todo:
		houses[e[7]].left = int(houses[e[7]].left) + 1
	if not todo.is_empty():
		s.site.queue = todo
		s.site.at = (houses[todo[0][7]].t as Transform3D).origin


# --- леса, стремянки и колышки


## Временное на стройке: колышки с верёвкой, стремянки, леса. Это только вид, одной сеткой на каждый род деталей.
class Works extends Node3D:
	var _pegs: Dictionary = {}  # дом -> места
	var _ladders: Array = []  # {a, b, n - сколько на ней, t}
	var _towers: Dictionary = {}  # дом -> чертёж
	var _mm: Dictionary = {}
	var _sig := 0

	func peg(i: int, p: Vector3) -> void:
		(_pegs.get_or_add(i, []) as Array).append(p)
		_draw()

	func unpeg(i: int) -> void:
		if _pegs.erase(i):
			_draw()

	func ladder(a: Vector3, b: Vector3) -> void:
		for l: Dictionary in _ladders:
			if (l.a as Vector3).distance_to(a) < 0.45:
				l.n = int(l.n) + 1
				if (b as Vector3).y > (l.b as Vector3).y:
					l.a = a
					l.b = b
				_draw()
				return
		_ladders.append({"a": a, "b": b, "n": 1, "t": 0})
		G.snd.at("place_wood2", a, -8.0)
		_draw()

	## Стоит ли он на лестнице или на настиле лесов: тел у них нет, лучом их не найти.
	func holds(p: Vector3) -> bool:
		for l: Dictionary in _ladders:
			if Geometry3D.get_closest_point_to_segment(p + Vector3(0, 0.4, 0), l.a, l.b).distance_to(p + Vector3(0, 0.4, 0)) < 1.1:
				return true
		for i: int in _towers:
			for q: Array in _towers[i]:
				var t: Transform3D = q[1]
				if t.origin.distance_squared_to(p) > 9.0:
					continue
				if q[0] == "f_ladder" and t.origin.distance_to(p + Vector3(0, 0.4, 0)) < 1.3:
					return true
				if q[0] == "p_plank":
					var o := t.affine_inverse() * p
					if absf(o.x) < 0.65 and absf(o.z) < 1.5 and p.y > t.origin.y - 0.5 and p.y < t.origin.y + 0.9:
						return true
		return false

	func leave(a: Vector3) -> void:
		for l: Dictionary in _ladders:
			if (l.a as Vector3).distance_to(a) < 0.45:
				l.n = maxi(0, int(l.n) - 1)
				l.t = Time.get_ticks_msec() + 7000
				return

	func tick() -> void:
		var was := _ladders.size()
		_ladders = _ladders.filter(func(l: Dictionary) -> bool: return int(l.n) > 0 or Time.get_ticks_msec() < int(l.t))
		if _ladders.size() != was:
			_draw()

	func raise(i: int, h: Dictionary) -> void:
		if _towers.has(i):
			return
		var out := []
		var t: Transform3D = h.t
		var span := float(h.hx if h.ridge == "z" else h.hz)
		var top := Cabin.scaffold_top(h)
		for side: float in [-1.0, 1.0]:
			var n := maxi(1, ceili((top + 0.2) / Cabin.DECK))
			var u0 := side * (span + 0.55)
			var u1 := side * (span + 1.55)
			for u: float in [u0, u1]:
				for z: float in [-1.75, 0.0, 1.75]:
					var a := t * Cabin._on_roof(h, u, z, 0.0)
					a.y = G.world.top(a.x, a.z) - 0.05
					var b := t * Cabin._on_roof(h, u, z, top + (1.0 if u == u1 else 0.1))
					out.append(["p_beam", _bar(a, b, 0.11)])
			for k in range(1, n + 1):
				var y := top * k / n
				for j in 3:
					var c := t * Cabin._on_roof(h, lerpf(u0, u1, (j + 0.5) / 3.0), 0.25 * (1.0 if k % 2 else -1.0) if k < n else 0.0, y - 0.04)
					var x := t.basis * Cabin._on_roof(h, 0, 1, 0)
					out.append(["p_plank", Transform3D(Basis(x * (3.6 if k == n else 3.0), Vector3.UP * 0.05, x.cross(Vector3.UP) * 0.31), c)])
				for z: float in [-1.75, 1.75]:
					out.append(["p_beam", _bar(t * Cabin._on_roof(h, u0, z, y - 0.12), t * Cabin._on_roof(h, u1, z, y - 0.12), 0.09)])
				out.append(["p_beam", _bar(t * Cabin._on_roof(h, u1, -1.75, y - 0.12), t * Cabin._on_roof(h, u1, 1.75, y - 0.12), 0.09)])
				# Раскос и перила.
				var y0 := top * (k - 1) / n
				out.append(["p_beam", _bar(t * Cabin._on_roof(h, u1 + side * 0.07, -1.7 if k % 2 else 1.7, y0 + 0.1), t * Cabin._on_roof(h, u1 + side * 0.07, 1.7 if k % 2 else -1.7, y - 0.15), 0.07)])
			out.append(["p_beam", _bar(t * Cabin._on_roof(h, u1, -1.75, top + 0.92), t * Cabin._on_roof(h, u1, 1.75, top + 0.92), 0.08)])
			var way := Cabin.scaffold_way(h, side)
			for k in range(1, way.size(), 2):
				out.append_array(_rungs(t * (way[k] + Cabin._on_roof(h, side * 0.30, 0.0, 0.0)), t * (way[k + 1] + Cabin._on_roof(h, side * 0.30, 0.0, 0.75)), t.basis * Cabin._on_roof(h, side, 0, 0)))
		_towers[i] = out
		G.snd.at("place_wood2", t.origin, -2.0)
		_draw()

	func strike(i: int) -> void:
		if _towers.erase(i):
			_draw()

	static func _bar(a: Vector3, b: Vector3, w: float) -> Transform3D:
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP).normalized() if absf(x.y) < 0.98 else Vector3.BACK
		return Transform3D(Basis(x * a.distance_to(b), z.cross(x) * w, z * w), (a + b) * 0.5)

	## Лестница из метровых секций между двумя точками, лицом к n.
	static func _rungs(a: Vector3, b: Vector3, n: Vector3) -> Array:
		var out := []
		var y := (b - a).normalized()
		var x := y.cross(n).normalized()
		var l := a.distance_to(b)
		var k := maxi(1, ceili(l / 1.05))
		for i in k:
			out.append(["f_ladder", Transform3D(Basis(x, y * (l / k), x.cross(y)), a.lerp(b, (i + 0.5) / k))])
		return out

	func _draw() -> void:
		var list := []
		for i: int in _pegs:
			var p: Array = _pegs[i]
			for k in p.size():
				list.append(["p_beam", _bar((p[k] as Vector3) - Vector3(0, 0.2, 0), (p[k] as Vector3) + Vector3(0, 0.45, 0), 0.07)])
				if k > 0:
					list.append(["p_beam", _bar((p[k - 1] as Vector3) + Vector3(0, 0.36, 0), (p[k] as Vector3) + Vector3(0, 0.36, 0), 0.018)])
			if p.size() == 4:
				list.append(["p_beam", _bar((p[3] as Vector3) + Vector3(0, 0.36, 0), (p[0] as Vector3) + Vector3(0, 0.36, 0), 0.018)])
		for l: Dictionary in _ladders:
			var d := ((l.a as Vector3) - (l.b as Vector3)) * Vector3(1, 0, 1)
			list.append_array(_rungs(l.a, l.b, d.normalized() if d.length() > 0.02 else Vector3.BACK))
		for i: int in _towers:
			list.append_array(_towers[i])
		var by := {}
		for q: Array in list:
			(by.get_or_add(q[0], []) as Array).append(q[1])
		for m: String in ["p_beam", "p_plank", "f_ladder"]:
			var n: MultiMeshInstance3D = _mm.get(m)
			if n == null:
				if not by.has(m):
					continue
				n = G.many()
				n.multimesh = MultiMesh.new()
				n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
				n.multimesh.mesh = G.mesh(m)
				n.material_override = G.mat("multi:built")
				Shade.cast(n, true)
				add_child(n)
				_mm[m] = n
			var a: Array = by.get(m, [])
			n.visible = not a.is_empty()
			n.multimesh.instance_count = a.size()
			for i in a.size():
				n.multimesh.set_instance_transform(i, a[i])
