class_name Beach
extends RefCounted
## Берег у поселения: на козлах по доске растёт лодка, рядом лежат перевёрнутые, сушатся сети, стоят штабели леса и кладки
## ящиков, бочонков и тюков. Всё это настоящие запасы: жители выносят товар из склада к воде, а потом уносят обратно, пилят
## брёвна на доски, а доски пускают на лодку. Взял игрок - у деревни убыло, положил - прибыло.
## Издалека берег рисуется парой сеток на поселение, без людей живёт по часам. Состояние лежит в v.beach и сохраняется с деревней.

const SHOW := 170.0  # ближе берег виден
const HIDE := 200.0
const FULL := 8  # ящиков в одной кладке
const LOGS := 10  # брёвен в штабеле
const PLANKS := 24
const BUNCH := 4  # досок за одну ходку
const CARRY: Array[String] = ["plank", "crate", "trunk", "keg", "bale", "sack"]
const GRAIN: Array[String] = ["grain", "flour", "salt", "potato", "carrot", "cabbage", "rice", "corn", "cotton", "wool", "feather", "coal"]
const STEP := 2.2  # клетка разметки
const N := 40
## Что и сколько раскладывать: деревня, городок, город.
const PLAN: Array = [
	["skiff", "box", "log", "hull", "plank", "net", "box", "hull"],
	["skiff", "box", "log", "hull", "plank", "box", "net", "hull", "box", "log", "hull"],
	["skiff", "box", "log", "hull", "plank", "box", "net", "box", "hull", "box", "log", "plank", "hull", "box", "log", "net", "hull"]]
const ROOM: Dictionary = {"skiff": 4.2, "box": 2.3, "log": 2.5, "plank": 2.2, "hull": 2.6, "net": 2.0}

var _views := {}  # деревня -> Strand
var _jobs := {}  # человек -> {v, q, back}: что у него в руках и как вернуть, если он пропадёт
var _asked := {}  # чей берег сейчас размечает рабочий поток
var _sweep: Array = []  # места, с которых ещё не убраны кусты
var _lay: Array = []  # детали лодок, что ждут очереди встать на козлы: [деревня, деталь]
var _t := 0.0
var _turn := 0  # через ход: то дальние поселения, то лодка и штабели ближнего
var _near: Array[Dictionary] = []


# --- общий ход


static func has(v: Dictionary) -> bool:
	return not (v.get("beach", {}) as Dictionary).get("spots", []).is_empty()


static func spots(v: Dictionary, k: String) -> Array:
	return (v.beach.spots as Array).filter(func(s: Dictionary) -> bool: return s.k == k) if has(v) else []


static func _alive(v: Dictionary) -> bool:
	return not v.has("empty") and not v.get("dead", false) and int(v.get("pop", 0)) > 0


static func _rank(v: Dictionary) -> int:
	return 2 if v.get("city", false) else 1 if v.get("town", false) else 0


## Насколько игрок близко к берегу этой деревни: жители выходят и к тем, кто приплыл с моря, а не пришёл по улице.
static func near(v: Dictionary, p: Vector3) -> float:
	return Vector2(v.beach.spots[0].xf[9], v.beach.spots[0].xf[11]).distance_to(G.flat(p)) + 16.0 if has(v) else INF


## Земля под человеком не подгружена, и сам он стоит: ведём его к берегу по высоте рельефа.
func _march(q: Person, dt: float) -> void:
	if not q._crew_ok():
		return
	var o := q._follow(dt)
	var go := o != Vector3.INF and o.length_squared() > 0.01
	if go:
		q._yaw = Creature.glide(q, o.normalized(), 1.5, q._yaw, dt)
	q._animate(dt, 1.5 if go else 0.0, q.global_position.distance_to(G.player.global_position))


## Свободный житель, до которого очередь сама не дойдёт: он слишком далеко от игрока, чтобы думать.
func _call(v: Dictionary) -> void:
	for q: Person in G.folk.people:
		if is_instance_valid(q) and q.village == v and q.brain == null and not q.guest and not q.kid and q._steps.is_empty() and q.state != "sleep" and not G.terrain.loaded(q.global_position) and G.sky.hour() > 6.5 and G.sky.hour() < 18.5 and G.sky.rain < 0.45:
			var steps := next(v, q)
			if not steps.is_empty():
				q._get_up()
				q._steps = steps
				q._on = false
				q._left = 0.0
			return


func tick(dt: float) -> void:
	for j: Dictionary in _jobs.values():
		if is_instance_valid(j.q) and not (j.q as Person)._steps.is_empty() and not G.terrain.loaded((j.q as Person).global_position):
			_march(j.q, dt)
	for i in mini(5, _lay.size()):
		var e: Array = _lay.pop_front()
		if G.folk.villages.has(e[0].id) and not standing_at(e[1]):
			_nail(e[0], e[1])
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.4
	for id: int in _jobs.keys():
		var j: Dictionary = _jobs[id]
		if not is_instance_valid(j.q) or (j.q as Person)._steps.is_empty():
			# Ушёл из виду с ношей: товар возвращается, откуда взят.
			_jobs.erase(id)
			(j.back as Callable).call()
	if not _sweep.is_empty():
		_clean(_sweep.pop_back())
	if not Dinghy.ready():
		return
	var me := G.player.global_position
	_turn = (_turn + 1) % 5
	if _turn == 0:
		_near.clear()
		for k: String in G.folk.villages:
			var v: Dictionary = G.folk.villages[k]
			var d := G.flat(v.p).distance_squared_to(G.flat(me))
			if d < SHOW * SHOW and v.get("ready", false):
				_near.append(v)
			elif d > HIDE * HIDE and _views.has(k):
				(_views[k] as Node).queue_free()
				_views.erase(k)
		return
	for i in _near.size():
		var v := _near[i]
		var k: String = v.id
		if not v.has("beach") or int(v.beach.rank) != _rank(v) or bool(v.beach.port) != v.has("port"):
			if not _asked.has(k) and _asked.size() < 1 and G.folk._shore(v):
				_survey(v)
			if not v.has("beach"):
				continue
		if not has(v):
			continue
		if not _views.has(k):
			_pass(v)
			var n := Strand.new()
			n.host = self
			n.v = v
			G.game.add_child(n)
			_views[k] = n
		(_views[k] as Strand).look(me)
		if _turn - 1 == i % 4:
			if G.folk._live.has(k) and _alive(v):
				_live(v, me)
			else:
				_pass(v)


func touch(v: Dictionary) -> void:
	if _views.has(v.id):
		(_views[v.id] as Strand).dirty = true


## Кусты и камни на месте склада убирают, по одному месту за раз.
func _clean(p: Vector3) -> void:
	var c := Flora.cell(p)
	for x in range(-1, 2):
		for z in range(-1, 2):
			for it: Dictionary in G.flora.items_of(c + Vector2i(x, z)).duplicate():
				if G.flat(it.p).distance_to(G.flat(p)) < 2.6 and not G.flora.gone.has(it.id):
					G.flora.remove(it, 900)


# --- разметка


## Что на берегу уже занято: [x, z, радиус].
static func _used(v: Dictionary) -> Array:
	var out := []
	for i in (v.plots as Array).size():
		var k: String = v.done[i] if i < (v.done as Array).size() else ""
		if k in ["wall", "pier", "port", "wharf"] or Folk.FLEET.has(k):
			continue
		out.append([v.plots[i][0], v.plots[i][2], 7.6 if k in ["hall", "barrack", "tall", "tower3", "manor", "belfry", "store", "pub", "stone2", "stone3"] else 6.0])
	for l: Array in v.get("lots", []):
		out.append([l[0], l[2], 5.6])
	if v.has("fort"):
		out.append([v.fort[0], v.fort[2], 14.0])
	if v.has("prison"):
		out.append([v.prison[0][0], v.prison[0][2], 7.0])
	out.append([v.fire.x, v.fire.z, 7.0])
	if v.get("shore") == null:
		return out  # деревня без воды
	var s: Array = v.shore
	var d := Vector2(cos(float(s[2])), sin(float(s[2])))
	for i in range(-3, 7):
		out.append([float(s[0]) + d.x * i * 2.5, float(s[1]) + d.y * i * 2.5, 3.0])  # причал и дорога к нему
	var y: Array = v.get("yard", [])
	if not y.is_empty():
		for i in range(-3, 5):
			out.append([float(y[0]) + float(y[2]) * i * 3.0, float(y[1]) + float(y[3]) * i * 3.0, 5.0])  # стапель
	if v.has("port"):
		var f := G.arr_xf(v.port.xf)
		var half := float(v.port.len) * 0.5
		var x := -half
		while x < half + 5.0:
			for z: float in [0.0, 7.0]:
				var p := f * Vector3(minf(x, half), 0, z)
				out.append([p.x, p.z, 7.0])
			x += 5.0
	return out


func _survey(v: Dictionary) -> void:
	_asked[v.id] = true
	if v.get("shore") == null:
		return
	var used := _used(v)
	var rank := _rank(v)
	var port := v.has("port")
	var at := Vector2(v.shore[0], v.shore[1])
	var old: Array = v.beach.spots if v.has("beach") else []
	# Начатая лодка стоит, где стояла.
	var keep := old.filter(func(s: Dictionary) -> bool: return s.k == "skiff")
	for s: Dictionary in keep:
		used.append([s.xf[9], s.xf[11], ROOM.skiff])
	var plan: Array = (PLAN[rank] as Array).slice(keep.size())
	G.job(func() -> void:
		var got := find(at, plan, used)
		(func() -> void:
			_asked.erase(v.id)
			if G.game == null or not G.folk.villages.has(v.id):
				return
			_settle(v, keep + got if keep.size() + got.size() > 2 else [], old, rank, port)).call_deferred(), false, Vector3.INF, false)


## Берег разметили: переложить, что было, а новому дать первые запасы.
func _settle(v: Dictionary, list: Array, old: Array, rank: int, port: bool) -> void:
	list = list.filter(func(s: Dictionary) -> bool:
		return s.k == "skiff" and s.has("n") or G.build.structure.near(Vector3(s.xf[9], s.xf[10] + 0.5, s.xf[11]), 1.6).is_empty())
	var fresh := not v.has("beach")
	v.beach = {"rank": rank, "port": port, "spots": list, "t": G.sky.time, "mine": (v.beach.mine if not fresh else {})}
	for s: Dictionary in list:
		_sweep.append(Vector3(s.xf[9], s.xf[10], s.xf[11]))
		match str(s.k):
			"box":
				if not s.has("got"):
					s.got = []
			"skiff":
				if not s.has("n"):
					s.n = 0
					s.st = "build"
			"net":
				pass
			_:
				if not s.has("n"):
					s.n = 0
	if fresh:
		if not list.is_empty():
			_first(v)
	else:
		var logs := 0
		var planks := 0
		var hulls := 0
		var own := []
		for s: Dictionary in old:
			match str(s.k):
				"log":
					logs += int(s.n)
				"plank":
					planks += int(s.n)
				"hull":
					hulls += int(s.n)
					if int(s.n) > 0 and s.has("own"):
						own.append(s.own)
				"box":
					for b: Array in s.got:
						if not put_box(v, b):
							_push(v, b)
		add(v, "log", logs)
		add(v, "plank", planks)
		add(v, "hull", hulls)
		for s: Dictionary in spots(v, "hull"):
			if int(s.n) > 0 and not own.is_empty():
				s.own = own.pop_back()
	touch(v)


## Первые запасы: сколько успели скопить к приходу игрока.
func _first(v: Dictionary) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(str(v.id) + "beach")
	for s: Dictionary in spots(v, "log"):
		s.n = 3 + r.randi() % (LOGS - 3)
	for s: Dictionary in spots(v, "plank"):
		s.n = 6 + r.randi() % (PLANKS - 8)
	for s: Dictionary in spots(v, "hull"):
		s.n = 1 if r.randf() < 0.75 else 0
	for s: Dictionary in spots(v, "skiff"):
		s.n = upto(parts(v, s), r.randi() % 12) if (v.done as Array).size() > 3 else 0
	var sell: Array = Folk.STYLE[v.style].sell
	for i in want(v):
		var id: String = sell[r.randi() % sell.size()]
		if Items.has(id) and not id in ["plank", "log"]:
			put_box(v, [id, 2 + r.randi() % 5, "f" if Items.get_def(id).has("food") else "s"])


## Ровные места у воды. Считается в рабочем потоке.
static func find(at: Vector2, plan: Array, used: Array) -> Array:
	var w := G.world
	var h := PackedFloat32Array()
	var l := PackedFloat32Array()
	h.resize(N * N)
	l.resize(N * N)
	var o := at - Vector2.ONE * (N - 1) * STEP * 0.5
	for z in N:
		for x in N:
			var i := z * N + x
			h[i] = w.top(o.x + x * STEP, o.y + z * STEP)
			l[i] = w.water_level(o.x + x * STEP, o.y + z * STEP)
	# До ближайшей воды и где она: волной от всех мокрых клеток.
	var wet := PackedInt32Array()
	wet.resize(N * N)
	wet.fill(-1)
	var front := []
	for i in N * N:
		if l[i] > -900.0 and h[i] < l[i] - 0.05:
			wet[i] = i
			front.append(i)
	var k := 0
	while k < front.size():
		var i: int = front[k]
		k += 1
		var src := Vector2i(wet[i] % N, wet[i] / N)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c := Vector2i(i % N, i / N) + d
			if c.x < 0 or c.y < 0 or c.x >= N or c.y >= N or wet[c.y * N + c.x] >= 0 or (c - src).length_squared() > 49:
				continue
			wet[c.y * N + c.x] = wet[i]
			front.append(c.y * N + c.x)
	# Между деревьями не складывают: место нужно открытое.
	var trees: Array[Vector2] = []
	var span := N * STEP
	var c0 := Vector2i(floori(o.x / Flora.CELL), floori(o.y / Flora.CELL))
	for cz in ceili(span / Flora.CELL) + 1:
		for cx in ceili(span / Flora.CELL) + 1:
			var a := w.scatter(c0.x + cx, c0.y + cz, Flora.CELL)
			for i in range(0, a.size(), 8):
				if FloraDefs.LIST[int(a[i + 6])].t == "tree":
					trees.append(Vector2(a[i], a[i + 2]))
	var good := PackedByteArray()
	good.resize(N * N)
	var all: Array[Vector2i] = []
	for z in range(1, N - 1):
		for x in range(1, N - 1):
			var i := z * N + x
			if wet[i] < 0 or wet[i] == i:
				continue
			var up := h[i] - l[wet[i]]
			if up < 0.22 or up > 3.0:
				continue
			var bad := false
			for q: int in [i - 1, i + 1, i - N, i + N]:
				bad = bad or absf(h[q] - h[i]) > 0.62
			if bad:
				continue
			var p := o + Vector2(x, z) * STEP
			if trees.any(func(t: Vector2) -> bool: return t.distance_squared_to(p) < 6.2):
				continue
			for u: Array in used:
				if p.distance_to(Vector2(u[0], u[1])) < float(u[2]) + 1.4:
					bad = true
					break
			if bad or w.road(p.x, p.y) > 0.15:
				continue
			good[i] = 1
			all.append(Vector2i(x, z))
	# Середина берега: где ровного больше всего и до причала недалеко.
	var mid := Vector2.INF
	var bs := 0.0
	for c in all:
		var n := 0
		for dz in range(-5, 6):
			for dx in range(-5, 6):
				var q := c + Vector2i(dx, dz)
				if q.x >= 0 and q.y >= 0 and q.x < N and q.y < N:
					n += good[q.y * N + q.x]
		var s := n - (o + Vector2(c) * STEP).distance_to(at) * 0.5
		if s > bs:
			bs = s
			mid = o + Vector2(c) * STEP
	if mid == Vector2.INF:
		return []
	# От середины к краям, но ближе к песку, чем к лесу.
	var cost := func(c: Vector2i) -> float:
		var i := c.y * N + c.x
		return (o + Vector2(c) * STEP).distance_to(mid) + 1.6 * maxf(0.0, Vector2(c).distance_to(Vector2(wet[i] % N, wet[i] / N)) * STEP - 5.0)
	all.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return cost.call(a) < cost.call(b))
	var out := []
	for kind: String in plan:
		for c in all:
			var p := o + Vector2(c) * STEP
			var i := c.y * N + c.x
			var sea := o + Vector2(wet[i] % N, wet[i] / N) * STEP
			var far := p.distance_to(sea)
			if far > 12.5 or kind in ["skiff", "hull"] and far > 8.0 or kind == "skiff" and far < 3.0 or kind in ["box", "plank"] and far < 4.0:
				continue
			if kind == "skiff":
				var n := 0
				for dz in range(-2, 3):
					for dx in range(-2, 3):
						var q := c + Vector2i(dx, dz)
						n += good[q.y * N + q.x] if q.x >= 0 and q.y >= 0 and q.x < N and q.y < N else 0
				if n < 17:
					continue
			if out.any(func(s: Dictionary) -> bool: return Vector2(s.xf[9], s.xf[11]).distance_to(p) < float(ROOM[s.k]) + float(ROOM[kind])):
				continue
			var d := (sea - p).normalized()
			var up := Vector3(h[i - 1] - h[i + 1], STEP * 2.0, h[i - N] - h[i + N]).normalized()
			var z := -Vector3(d.x, 0, d.y)
			var x := up.cross(z).normalized()
			out.append({"k": kind, "xf": G.xf_arr(Transform3D(Basis(x, up, x.cross(up)), Vector3(p.x, h[i], p.y)))})
			break
	return out


# --- запасы


static func count(v: Dictionary, k: String) -> int:
	var n := 0
	for s: Dictionary in spots(v, k):
		n += (s.got as Array).size() if k == "box" else int(s.n)
	return n


static func cap(v: Dictionary, k: String) -> int:
	return spots(v, k).size() * {"box": FULL, "log": LOGS, "plank": PLANKS, "hull": 1}[k]


## Прибавить или убрать брёвна, доски, лодки. Возвращает, сколько вышло.
func add(v: Dictionary, k: String, n: int) -> int:
	var most: int = {"log": LOGS, "plank": PLANKS, "hull": 1}[k]
	var left := absi(n)
	var list := spots(v, k)
	if n < 0:
		list.reverse()
	for s: Dictionary in list:
		var d := mini(left, most - int(s.n) if n > 0 else int(s.n))
		s.n = int(s.n) + (d if n > 0 else -d)
		left -= d
	touch(v)
	return absi(n) - left


## Коробка - [вещь, сколько, откуда]: "f" - из общих припасов, "s" - из товара.
func put_box(v: Dictionary, b: Array) -> bool:
	var best: Dictionary = {}
	for s: Dictionary in spots(v, "box"):
		if (s.got as Array).size() < FULL and (best.is_empty() or (s.got as Array).size() > (best.got as Array).size()):
			best = s
	if best.is_empty():
		return false
	(best.got as Array).append(b)
	touch(v)
	return true


func take_box(v: Dictionary) -> Array:
	var best: Dictionary = {}
	for s: Dictionary in spots(v, "box"):
		if not (s.got as Array).is_empty() and (best.is_empty() or (s.got as Array).size() < (best.got as Array).size()):
			best = s
	if best.is_empty():
		return []
	touch(v)
	return (best.got as Array).pop_back()


## Сколько порций в одной штуке этой еды.
static func _fill(id: String) -> float:
	return float(Items.get_def(id).get("food", {}).get("fill", 0.0)) / 45.0


## Взять со склада, что можно вынести к воде. Последнее не трогают.
func _pull(v: Dictionary) -> Array:
	if Larder.days(v) > 2.6 and G.rng.randf() < 0.4:
		var id: String = (["fish_salted", "bread", "grain", "potato"] as Array)[G.rng.randi() % 4]
		if Items.has(id) and _fill(id) > 0.0:
			var n := clampi(int(3.0 / _fill(id)), 2, 8)
			v.food = Larder.food(v) - _fill(id) * n
			return [id, n, "f"]
	var all := []
	var stock: Dictionary = v.get("stock", {})
	for id: String in stock:
		if int(stock[id]) > 1 and not id in ["map", "coin", "plank", "log"]:
			all.append(id)
	if all.is_empty():
		return []
	var id: String = all[G.rng.randi() % all.size()]
	var n := mini(ceili(int(stock[id]) * 0.5), 6)
	stock[id] = int(stock[id]) - n
	return [id, n, "s"]


## Вернуть на склад.
func _push(v: Dictionary, b: Array) -> void:
	if b.is_empty():
		return
	if str(b[2]) == "f" and _fill(b[0]) > 0.0:
		Larder.add(v, _fill(b[0]) * int(b[1]))
	else:
		var stock: Dictionary = v.get_or_add("stock", {})
		stock[b[0]] = int(stock.get(b[0], 0)) + int(b[1])


## Сколько коробок сейчас держат у воды: то выносят к отправке, то убирают, полный круг - полсуток.
static func want(v: Dictionary) -> int:
	var k := 0.5 + 0.5 * sin(TAU * (G.sky.time * 2.0 + float(absi(hash(v.id)) % 100) / 100.0))
	return roundi(cap(v, "box") * lerpf(0.2, 0.7, k)) if has(v) else 0


## Во что убрано.
static func pack_of(id: String, i := 0) -> String:
	return "sack" if id in GRAIN else Cargo.box_for(id, i)


# --- жизнь без людей


## Поселение далеко: берег живёт по часам, без ходьбы.
func _pass(v: Dictionary) -> void:
	var b: Dictionary = v.beach
	var gone: float = G.sky.time - float(b.t)
	if gone < 0.04:
		return
	b.t = G.sky.time
	if not _alive(v):
		return
	for i in clampi(int(gone / 0.04), 1, 16):
		var d := want(v) - count(v, "box")
		if d > 0:
			var x := _pull(v)
			if not x.is_empty() and not put_box(v, x):
				_push(v, x)
		elif d < 0:
			_push(v, take_box(v))
		if count(v, "log") < cap(v, "log") / 2:
			add(v, "log", 1)
		if count(v, "plank") < cap(v, "plank") / 2 and add(v, "log", -1) > 0:
			add(v, "plank", BUNCH)
		for s: Dictionary in spots(v, "skiff"):
			for j in 2:
				if s.st == "build" and add(v, "plank", -1) > 0:
					var all := parts(v, s)
					s.n = upto(all, int(all[mini(int(s.n), all.size() - 1)][4]))
					if int(s.n) >= all.size():
						s.st = "dry"
						s.t = G.sky.time + 0.1


# --- лодка на козлах


static var _plans := {}


## Детали лодки в мире в порядке постройки: козлы, а на них та самая лодка, что потом сойдёт на воду. У детали пятым - шаг работы.
static func parts(v: Dictionary, s: Dictionary) -> Array:
	if int(s.get("rid", 0)) == 0:
		s.rid = Rig.fresh()  # номер киля: по нему доски узнают свою лодку и после загрузки
	var key := "%s %d" % [v.id, int(s.rid)]
	if not _plans.has(key):
		if _plans.size() > 6:
			_plans.clear()
		_plans[key] = _draw(s)
	return _plans[key]


## Сколько деталей стоит, когда этот шаг закончен.
static func upto(all: Array, step: int) -> int:
	var n := 0
	while n < all.size() and int(all[n][4]) <= step:
		n += 1
	return n


const TABLE := 0.30  # на сколько киль поднят над песком
const TRESTLES := 3  # шагов работы на козлы


static func _draw(s: Dictionary) -> Array:
	var f := G.arr_xf(s.xf)
	var flat := Basis(Vector3.UP, f.basis.get_euler().y)
	var boat := Dinghy.fresh("boat", int(s.rid))
	var keel: Array = boat[0]
	var l := (keel[2] as Vector3).x
	var top := -1e9
	for z in range(-3, 4):
		for x: float in [-0.7, 0.7]:
			var p := f.origin + flat * Vector3(x, 0, z * l / 6.0)
			top = maxf(top, G.world.height(p.x, p.z))
	var low := Shaped.KEEL.x * 0.5 + Shaped.deep(keel[3], l)
	var base := Transform3D(flat, Vector3(f.origin.x, top + TABLE + low, f.origin.z))
	var out := []
	var ground := func(p: Vector3) -> Vector3: return Vector3(p.x, G.world.height(p.x, p.z) - 0.12, p.z)
	var bar := func(a: Vector3, b: Vector3, thick: float, step: int) -> void:
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP if absf(x.y) < 0.8 else flat.z).normalized()
		out.append(["log", Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), Vector3(a.distance_to(b), thick, thick), {"prop": 1, "v2": 1}, step])
	var i := 0
	for z: float in [-0.30 * l, 0.30 * l]:
		# Козлы: поперечина под килем на двух расставленных ногах, а верх ног держит днище с боков.
		var y := -low - 0.09
		bar.call(base * Vector3(-0.78, y, z), base * Vector3(0.78, y, z), 0.18, i)
		for e: float in [-1.0, 1.0]:
			bar.call(ground.call(base * Vector3(0.98 * e, 0, z)), base * Vector3(0.60 * e, 0.16, z), 0.15, i)
		i += 1
	for q: Array in boat:
		out.append([q[0], base * Dinghy.TURN * (q[1] as Transform3D), q[2], q[3], int(q[4]) + TRESTLES - 1])
	for k in out.size():
		out[k][3].skiff = k + 1
	return out


## Какие детали уже стоят: номер -> деталь.
static func standing(s: Dictionary) -> Dictionary:
	var out := {}
	for id in G.build.structure.near(Vector3(s.xf[9], s.xf[10] + 0.7, s.xf[11]), 4.5):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("skiff"):
			out[int(p.data.skiff) - 1] = p
	return out


static func standing_at(e: Array) -> bool:
	for id in G.build.structure.near((e[1] as Transform3D).origin, 0.3):
		var p: Build.Piece = G.build.parts.get(id)
		if p and int(p.data.get("skiff", 0)) == int(e[3].skiff):
			return true
	return false


## Поселение рядом: лодка из записи встаёт деталями, а готовая сходит на воду.
func _live(v: Dictionary, me: Vector3) -> void:
	v.beach.t = G.sky.time
	_call(v)
	for s: Dictionary in spots(v, "skiff"):
		if s.st == "wait":
			if G.sky.time > float(s.t):
				s.st = "build"
				_anew(s)
			continue
		var all := parts(v, s)
		var up := standing(s)
		var on := int(s.get("on", 0))
		if on > 3 and up.size() < on / 2 and _lay.is_empty():
			# Лодку разнесли: остатки убирают и начинают заново.
			_strip(up)
			_anew(s)
			s.st = "build"
			continue
		if on < int(s.n):
			# Без игрока успели больше: ставим понемногу за кадр, чтобы не было рывка.
			if _lay.is_empty():
				for i in mini(all.size(), int(s.n)):
					if not up.has(i):
						_lay.append([v, all[i]])
				s.on = int(s.n)
			continue
		if not _lay.is_empty():
			continue
		s.on = up.size()
		s.n = up.size()
		if s.st == "build" and up.size() == all.size():
			s.st = "dry"
			s.t = G.sky.time + 0.06
			if me.distance_to(Vector3(s.xf[9], s.xf[10], s.xf[11])) < 60.0:
				G.say(Lang.t("%s: лодку на берегу дошили, теперь смолят") % v.name)
		elif s.st == "dry" and up.size() < all.size():
			s.st = "build"
		elif s.st == "dry" and G.sky.time > float(s.t) and G.sky.hour() > 6.5 and G.sky.hour() < 19.0:
			_finish(v, s, up)


## Лодка просохла: на воду, а если своих уже хватает - перевернуть рядом с остальными или продать соседям.
func _finish(v: Dictionary, s: Dictionary, up: Dictionary) -> void:
	var c := Vector3(s.xf[9], s.xf[10], s.xf[11])
	var own: int = G.game.vehicles.get_children().filter(func(q: Node) -> bool: return q is Vehicle and (q as Vehicle).folk == str(v.id) and (q as Vehicle).global_position.distance_to(c) < 120.0).size()
	var near := G.player.global_position.distance_to(c) < 70.0
	var spot := Vector3.INF
	for i in 5:
		var p := mooring(c, G.arr_xf(s.xf).basis * Vector3.FORWARD, own + i)
		if p != Vector3.INF and _open(p):
			spot = p
			break
	if own < 3 and spot != Vector3.INF:
		var hull: Array[int] = []
		var props := []
		for i: int in up:
			var p: Build.Piece = up[i]
			if p.data.has("prop"):
				if near:
					props.append(p.id)
				else:
					G.build.remove(p.id)
				continue
			p.folk = 0
			p.data.erase("folk")
			p.data.erase("skiff")
			hull.append(p.id)
		var ship := Vehicle.from_pieces(hull, null)
		if ship:
			ship.folk = str(v.id)
			if near:
				ship.berth = spot
				ship.go_water(true, props)
				G.say(Lang.t("%s: новую лодку спустили с берега на воду") % v.name, "ok")
			else:
				ship.global_position = spot
				ship.moored = true
				ship.reset_physics_interpolation()
	elif count(v, "hull") < cap(v, "hull"):
		var it := Dinghy.survey(up.values())
		_strip(up)
		for h: Dictionary in spots(v, "hull"):
			if int(h.n) == 0:
				h.n = 1
				h.erase("own")
				if Dinghy.altered(it):
					h.own = Dinghy.pack(it)
				break
		touch(v)
		if near:
			G.say(Lang.t("%s: готовую лодку перевернули сушиться рядом с остальными") % v.name)
	elif not near or not Brain.seen(c + Vector3(0, 1, 0), 90.0):
		_strip(up)
		v.coins = int(v.coins) + 30
	else:
		return
	s.st = "wait"
	_anew(s)
	s.t = G.sky.time + 0.15 + G.rng.randf() * 0.3


## Козлы пусты: следующая лодка - другая, со своим номером киля.
static func _anew(s: Dictionary) -> void:
	s.n = 0
	s.on = 0
	s.erase("rid")


## Детали перевёрнутой лодки: свои, если её переделали, иначе по чертежу.
static func hull_of(s: Dictionary) -> Array:
	return Dinghy.copy(Dinghy.unpack(s.own), Rig.fresh()) if s.has("own") else Dinghy.fresh("boat")


func _nail(v: Dictionary, e: Array) -> void:
	G.folk._put(v, [e[0], e[1], e[2], (e[3] as Dictionary).duplicate(true)])


func _strip(up: Dictionary) -> void:
	for i: int in up:
		G.build.remove((up[i] as Build.Piece).id)


## Где лодке стоять на воде: прямо от берега, где под днищем есть метр.
static func mooring(c: Vector3, d: Vector3, i := 0) -> Vector3:
	d = (d * Vector3(1, 0, 1)).normalized()
	var side: Vector3 = Vector3(-d.z, 0, d.x) * [0.0, 3.4, -3.4, 6.8, -6.8][i % 5]
	for r in range(2, 26):
		var p := c + d * r + side
		var l := G.world.water_level(p.x, p.z)
		if l > -900.0 and l - G.world.height(p.x, p.z) > 0.9:
			p += d * 1.5
			p.y = l + 0.2
			return p
	return Vector3.INF


## Нет ли здесь подводных камней и чужих лодок. Дальше от игрока ничего этого ещё нет, там верим на слово.
static func _open(p: Vector3) -> bool:
	for i in 9:
		var q := p + Vector3((i % 3 - 1) * 1.6, 0, (i / 3 - 1) * 1.6)
		if not G.ray(q + Vector3(0, 0.8, 0), q - Vector3(0, 0.75, 0), G.LAYER_TREE | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty():
			return false
	return true


# --- работа жителей


## Где лежит склад поселения.
static func store(v: Dictionary) -> Vector3:
	var out := Vector3(v.fire) + Vector3(cos(float(v.a0) + 1.2), 0, sin(float(v.a0) + 1.2)) * 3.4
	if v.has("port"):
		return G.vec(v.port.store)
	for k: String in ["store", "barn", "market", "hall"]:
		var i := (v.done as Array).find(k)
		if i >= 0 and i < (v.plots as Array).size():
			var p := G.vec(v.plots[i])
			out = p + ((v.fire as Vector3) - p).normalized() * Vector3(1, 0, 1) * (4.4 if k != "market" else 3.4)
			break
	out.y = G.world.top(out.x, out.z)
	return out


## К какому месту подойти: к ближнему заполненному или свободному штабелю этого рода.
static func _spot(v: Dictionary, k: String, full: bool) -> Vector3:
	var most: int = {"box": FULL, "log": LOGS, "plank": PLANKS}[k]
	for s: Dictionary in spots(v, k):
		var n: int = (s.got as Array).size() if k == "box" else int(s.n)
		if n > 0 if full else n < most:
			return Vector3(s.xf[9], s.xf[10], s.xf[11])
	return Vector3.INF


## Дело на берегу для свободного жителя, шагами для Person. Пусто - дела нет.
func next(v: Dictionary, q: Person) -> Array:
	if not has(v) or not _alive(v) or q.kid or q.guest or not _views.has(v.id) or not v.get("crew"):
		return []
	var busy := 0
	for j: Dictionary in _jobs.values():
		busy += 1 if j.v == v.id else 0
	if busy >= mini(3 + _rank(v) * 2, maxi(2, int(v.pop) / 2)):
		return []
	# Кто уже у воды, остаётся там; кто в деревне, идёт не с пустыми руками.
	var here := G.flat(q.global_position).distance_to(Vector2(v.beach.spots[0].xf[9], v.beach.spots[0].xf[11])) < 24.0
	var ways: Array = [_sew, _wood, _shift] if here and G.rng.randf() < 0.7 else [_shift, _sew, _wood]
	for f: Callable in ways:
		var steps: Array = f.call(v, q)
		if not steps.is_empty():
			return steps
	return []


## Ходка: взять здесь, положить там. take возвращает, получилось ли; back - вернуть, если донести не вышло.
func _trip(v: Dictionary, q: Person, from: Vector3, to: Vector3, box: Callable, take: Callable, give: Callable, back: Callable) -> Array:
	var id := q.get_instance_id()
	var got := [false]
	_leave(id)
	_jobs[id] = {"v": v.id, "q": q, "back": func() -> void:
		if got[0]:
			got[0] = false
			back.call()}
	return [{"go": from, "r": 1.9, "do": "lift", "t": 1.0, "face": from, "carry": "", "fn": func() -> void:
			got[0] = take.call()
			if not got[0]:
				q._drop_steps.call_deferred()
				return
			if q._steps.size() > 0:
				q._steps[0].carry = box.call()
			G.snd.at("place_wood2", from, -12.0)},
		{"go": to, "r": 1.9, "do": "drop", "t": 0.7, "face": to, "carry": "", "fn": func() -> void:
			_jobs.erase(id)
			if got[0]:
				got[0] = false
				give.call()
				G.snd.at("place_wood", to, -8.0)
				Fx.dust(to, 0.35)}]


## Взялся за новое, не донеся прежнего: ноша возвращается, откуда взята.
func _leave(id: int) -> void:
	if _jobs.has(id):
		var back: Callable = _jobs[id].back
		_jobs.erase(id)
		back.call()


## Товар: к воде или обратно на склад, смотря чего там больше положенного.
func _shift(v: Dictionary, q: Person) -> Array:
	var d := want(v) - count(v, "box")
	var hold := []
	var name := func() -> String: return pack_of(hold[0][0], int(hold[0][1]))
	var home := store(v)
	if d > 0:
		var to := _spot(v, "box", false)
		if to == Vector3.INF:
			return []
		return _trip(v, q, home, to, name, func() -> bool:
			var b := _pull(v)
			if not b.is_empty():
				hold.append(b)
			return not b.is_empty(), func() -> void:
			if not put_box(v, hold[0]):
				_push(v, hold[0]), func() -> void: _push(v, hold[0]))
	if d < 0:
		var from := _spot(v, "box", true)
		if from == Vector3.INF:
			return []
		return _trip(v, q, from, home, name, func() -> bool:
			var b := take_box(v)
			if not b.is_empty():
				hold.append(b)
			return not b.is_empty(), func() -> void: _push(v, hold[0]), func() -> void:
			if not put_box(v, hold[0]):
				_push(v, hold[0]))
	return []


## Лес: приплывшее бревно в штабель, из штабеля на пилу, лишнее - на стройку и в товар.
func _wood(v: Dictionary, q: Person) -> Array:
	var logs := count(v, "log")
	var planks := count(v, "plank")
	var pile := _spot(v, "log", true)
	var crew: Crew = v.crew
	if logs > 0 and planks < cap(v, "plank") * 0.6:
		# Распилить у штабеля.
		var to := _spot(v, "plank", false)
		_leave(q.get_instance_id())
		_jobs[q.get_instance_id()] = {"v": v.id, "q": q, "back": func() -> void: pass}
		var saw := {"go": pile, "r": 2.3, "do": "saw", "t": 6.0, "face": pile, "carry": "", "fn": func() -> void:
			if add(v, "log", -1) < 1:
				q._drop_steps.call_deferred()
			Fx.burst(pile + Vector3(0, 0.8, 0), Color("e3b878"), 10, 1.0)}
		return [saw, {"go": to, "r": 1.9, "do": "drop", "t": 0.7, "face": to, "carry": "plank", "fn": func() -> void:
			_jobs.erase(q.get_instance_id())
			add(v, "plank", BUNCH)
			G.snd.at("place_wood", to, -7.0)}]
	if logs > 2 and crew.raw() == "log" and crew.pile < minf(crew.need(), Crew.ROOM * 0.5):
		return _trip(v, q, pile, crew.store(), func() -> String: return "log", func() -> bool: return add(v, "log", -1) > 0, func() -> void: crew.pile += Crew.STEP * 1.5, func() -> void: add(v, "log", 1))
	if planks > cap(v, "plank") * 0.85:
		var from := _spot(v, "plank", true)
		return _trip(v, q, from, store(v), func() -> String: return "plank", func() -> bool: return add(v, "plank", -BUNCH) > 0, func() -> void: _push(v, ["plank", BUNCH, "s"]), func() -> void: add(v, "plank", BUNCH))
	if logs < cap(v, "log") * 0.7:
		# Лес сплавляют по воде: его вытаскивают у кромки.
		var to := _spot(v, "log", false)
		var s: Dictionary = spots(v, "log")[0]
		var sea := G.arr_xf(s.xf).basis * Vector3.FORWARD * Vector3(1, 0, 1)
		var edge := to
		for i in 14:
			var p := to + sea * (i + 1.0)
			if G.world.water_level(p.x, p.z) > G.world.height(p.x, p.z):
				break
			edge = p
		edge.y = G.world.top(edge.x, edge.z)
		return _trip(v, q, edge, to, func() -> String: return "log", func() -> bool:
			G.snd.any("splash", 3, edge, -10.0)
			return true, func() -> void: add(v, "log", 1), func() -> void: pass)
	return []


## Лодка: взять доску из штабеля и прибить следующую деталь.
func _sew(v: Dictionary, q: Person) -> Array:
	for s: Dictionary in spots(v, "skiff"):
		if s.st != "build":
			continue
		if _jobs.values().any(func(j: Dictionary) -> bool: return j.v == v.id and j.has("sew")):
			return []
		var all := parts(v, s)
		var up := standing(s)
		for i in all.size():
			if up.has(i):
				continue
			# Один шаг - пояс обшивки целиком, пара шпангоутов, банка: за раз несут и прибивают всё, что к нему относится.
			var todo := all.filter(func(e: Array) -> bool: return e[4] == all[i][4] and not up.has(int(e[3].skiff) - 1))
			var kind := "log" if str(all[i][0]) in ["log", "keel", "mast"] else "plank"
			var from := _spot(v, kind, true)
			if from == Vector3.INF:
				return []
			var p := Vector3.ZERO
			for e: Array in todo:
				p += (e[1] as Transform3D).origin / todo.size()
			var c := Vector3(s.xf[9], s.xf[10], s.xf[11])
			# Встаёт у борта, а не внутри корпуса.
			var side := (G.arr_xf(s.xf).basis.x * Vector3(1, 0, 1)).normalized()
			var off := (p - c).dot(side)
			var at := p + side * ((1.75 if off >= 0.0 else -1.75) - off)
			at.y = G.world.top(at.x, at.z)
			var rid := int(s.rid)
			var steps := _trip(v, q, from, at, func() -> String: return kind, func() -> bool: return add(v, kind, -1) > 0, func() -> void:
				if int(s.get("rid", 0)) != rid:
					return
				var now := standing(s)
				for e: Array in todo:
					if not now.has(int(e[3].skiff) - 1):
						_nail(v, e)
						s.n = int(s.n) + 1
						s.on = int(s.get("on", 0)) + 1
				G.snd.at("nail", p, -4.0), func() -> void: add(v, kind, 1))
			_jobs[q.get_instance_id()].sew = true
			steps[1].do = "build"
			steps[1].t = 5.0
			steps[1].face = p
			steps[1].r = 0.8
			return steps
	return []


## Ноша в руках жителя.
static func bear(q: Person, kind: String) -> void:
	if q._load.visible and q._load.mesh == mesh(kind):
		return
	q._load.mesh = mesh(kind)
	if kind == "plank":
		q._load.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3(2.3, 0.14, 0.22)), Vector3(0.27, 1.50, 0.0))
	else:
		var a := q._load.mesh.get_aabb()
		var k := 0.62 / maxf(a.size.x, 0.5)
		q._load.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3(0, 1.05, -0.26 - a.size.z * k * 0.5) - a.get_center() * k)
	q._load.visible = true


# --- вид


static var _made := {}


static func mesh(k: String) -> Mesh:
	if not _made.has(k):
		match k:
			"log":
				_made[k] = G.mesh("p_log")  # ступени проще движок берёт сам
			"plank":
				_made[k] = G.mesh(Items.get_def("plank").part.mesh)
			"keg":
				_made[k] = G.mesh("f_barrel")
			"trunk":
				_made[k] = G.mesh("f_chest")
			"cannon":
				_made[k] = G.mesh("f_cannon")
			"sack":
				_made[k] = _sack()
			"hull":
				_made[k] = Dinghy.flipped()
			"net":
				_made[k] = _net()
			_:
				_made[k] = Props.mesh(k)
	return _made[k]


## Мешок: пузатый, сверху перехвачен верёвкой.
static func _sack() -> ArrayMesh:
	var s := Shaped.Soup.new()
	var c := Color(0.80, 0.68, 0.47)
	var rings: Array = [[0.0, 0.21], [0.05, 0.28], [0.26, 0.30], [0.44, 0.24], [0.55, 0.10], [0.60, 0.075], [0.70, 0.13]]
	var pts := PackedVector3Array()
	var a := []
	var b := []
	for r: Array in rings:
		pts.append(Vector3(0, r[0], 0))
		a.append(Vector3(r[1], 0, 0))
		b.append(Vector3(0, 0, float(r[1]) * 0.82))
	Shaped.tube(s, pts, a, b, c, 22.0, 14, 1.0, 0.0)
	for t: float in [0.565, 0.600]:
		Props.hoop(s, Vector3(0, t, 0), Vector3.UP, 0.086, 0.020, Shaped.ROPE, 22.0, 12)
	return Shaped.stepped(s)


## Сеть на сушилке: две рогатины, жердь и обвисшее полотно с поплавками.
static func _net() -> ArrayMesh:
	var s := Shaped.Soup.new()
	for x: float in [-1.35, 1.35]:
		Props.bar(s, Vector3(x, -0.2, 0.35), Vector3(x, 1.55, 0.0), 0.04, 0.04, Shaped.BARK, 18.0)
		Props.bar(s, Vector3(x, -0.2, -0.35), Vector3(x, 1.55, 0.0), 0.04, 0.04, Shaped.BARK, 18.0)
	Props.bar(s, Vector3(-1.6, 1.52, 0), Vector3(1.6, 1.52, 0), 0.035, 0.035, Shaped.SAPWOOD, 12.0)
	var hang := func(x: float, y: float) -> Vector3:
		return Vector3(x, 1.5 - y * (1.0 + 0.16 * sin(x * 2.6 + 0.7)), 0.07 + 0.10 * sin(x * 4.0) * y)
	for i in 14:
		var x := -1.2 + i * 2.4 / 13.0
		for j in 3:
			Props.bar(s, hang.call(x, j * 0.36), hang.call(x, (j + 1) * 0.36), 0.009, 0.009, Shaped.ROPE)
	for j in 5:
		for i in 9:
			Props.bar(s, hang.call(-1.2 + i * 2.4 / 9.0, j * 0.25 + 0.06), hang.call(-1.2 + (i + 1) * 2.4 / 9.0, j * 0.25 + 0.06), 0.009, 0.009, Shaped.ROPE * 0.92)
	for i in 6:
		var p: Vector3 = hang.call(-1.1 + i * 0.44, 1.08)
		Shaped.ball(s, p, Vector3(0.062, 0, 0), Vector3(0, 0.050, 0), Vector3(0, 0, 0.050), Color(0.78, 0.36, 0.22), 0.0, 9)
	return Shaped.to_mesh(s)


## Где под этой точкой штабеля земля или мостовая, в его осях по высоте. f - где стоит штабель, в мире.
static func under(f: Transform3D, x: float, z: float) -> float:
	var p := f * Vector3(x, 0, z)
	var y := Dockside.pave(p) if G.folk and G.player else -INF
	if y == -INF or absf(y - p.y) > 1.0:
		y = G.world.top(p.x, p.z)
	return (y - p.y) / maxf(0.5, f.basis.y.y)


## То же, но каждая вещь лежит на земле под собой, а не на ровной плоскости через середину штабеля: берег горбится, и с края
## бочки висели над песком. Длинное - брёвна, доски, лодка, сеть - ложится по склону целиком.
static func laid(s: Dictionary, f: Transform3D) -> Array:
	if s.k == "box":
		return layout(s, f)
	if s.k == "log":
		return _stacked(layout(s), f)
	var e := 1.4 if s.k == "plank" else 1.2
	var a := under(f, -e, 0.0)
	var b := under(f, e, 0.0)
	var c := under(f, 0.0, -0.5)
	var d := under(f, 0.0, 0.5)
	var x := Vector3(e * 2.0, b - a, 0).normalized()
	var up := Vector3(0, d - c, 1.0).cross(x).normalized()
	var ends := (a + b) * 0.5 if s.k == "plank" else (a + b + c + d) * 0.25
	# Горб посередине или яма: вещь ложится между ними, чтобы края не висели.
	var y := ends + (clampf((under(f, 0.0, 0.0) - ends) * 0.5, -0.12, 0.12) if e < 1.4 else 0.0) - 0.01
	var hang := 0.0
	for o: Vector2 in [Vector2(-e, -0.5), Vector2(e, -0.5), Vector2(-e, 0.5), Vector2(e, 0.5)]:
		hang = maxf(hang, y + (b - a) / (e * 2.0) * o.x + (d - c) * o.y - under(f, o.x, o.y))
	y -= clampf(hang - 0.02, 0.0, 0.16)
	var t := Transform3D(Basis(x, up, x.cross(up)), Vector3(0, y, 0))
	return layout(s).map(func(q: Array) -> Array: return [q[0], t * (q[1] as Transform3D)])


## Брёвна: нижние лежат каждое на своих двух концах, верхние - на двух под ними. Одной плоскостью на бугристом берегу всех не уложить.
static func _stacked(list: Array, f: Transform3D) -> Array:
	var rows := []  # номер ряда -> [высота левого и правого конца каждого бревна]
	var row := 0
	var k := 0
	const E := 1.38
	for i in list.size():
		if k >= 4 - row:
			row += 1
			k = 0
		if rows.size() <= row:
			rows.append([])
		var t: Transform3D = list[i][1]
		var r := t.basis.y.length() * 0.5
		var o := t.origin
		var a := under(f, o.x - E, o.z) + r - 0.01
		var b := under(f, o.x + E, o.z) + r - 0.01
		if row > 0:
			var low: Array = rows[row - 1]
			var one: Array = low[mini(k, low.size() - 1)]
			var two: Array = low[mini(k + 1, low.size() - 1)]
			a = maxf(one[0], two[0]) * 0.5 + minf(one[0], two[0]) * 0.5 + r * 1.8
			b = maxf(one[1], two[1]) * 0.5 + minf(one[1], two[1]) * 0.5 + r * 1.8
		rows[row].append([a, b])
		k += 1
		var x := Vector3(E * 2.0, b - a, 0).normalized()
		var turn := Basis(x, Vector3(-x.y, x.x, 0), Vector3.BACK)
		list[i] = [list[i][0], Transform3D(turn * t.basis, Vector3(o.x, (a + b) * 0.5, o.z))]
	return list


const ROW: Array = [[0, 3], [1, 4], [2, 5]]


## Куда лечь вещи второго ряда: [место, высота]. На две соседние, когда верх у них вровень, иначе на одну - посередине её крышки.
static func _atop(low: Array, taken: Array) -> Array:
	var best := []
	var bs := 1e9
	for q: Array in ROW:
		if q.any(func(j: int) -> bool: return j >= low.size() or taken.has(j) or low[j][2] == "sack"):
			continue
		var a: Array = low[q[0]]
		var b: Array = low[q[1]]
		var off := absf(float(a[1]) - float(b[1]))
		if off < 0.03 and off + float(a[1]) * 0.1 < bs:
			bs = off + float(a[1]) * 0.1
			best = [((a[0] as Vector3) + (b[0] as Vector3)) * 0.5, minf(a[1], b[1]), q]
	if not best.is_empty():
		return best
	for hard: bool in [true, false]:
		for j in low.size():
			if taken.has(j) or hard and low[j][2] == "sack":
				continue
			if best.is_empty() or float(low[j][1]) < float(best[1]):
				best = [low[j][0], low[j][1], [j]]
		if not best.is_empty():
			return best
	return [Vector3.ZERO, 0.0, []]


## Места вещей в осях штабеля: [сетка, где]. on - где штабель стоит в мире: тогда каждая коробка стоит на своей земле.
static func layout(s: Dictionary, on: Variant = null) -> Array:
	var out := []
	match str(s.k):
		"log":
			var size := Vector3(3.0, 0.27, 0.27)
			for i in int(s.n):
				var row := 0
				var k := i
				while k >= 4 - row and row < 3:
					k -= 4 - row
					row += 1
				out.append(["log", Transform3D(Basis.from_scale(size), Vector3(0.05 * ((i * 7) % 5 - 2), (row + 0.5) * size.y * 0.9, (k - (3 - row) * 0.5) * size.z * 1.04))])
		"plank":
			for i in int(s.n):
				out.append(["plank", Transform3D(Basis.from_scale(Vector3(2.4, 0.05, 0.22)), Vector3(0.04 * ((i * 5) % 7 - 3), 0.16 + (i / 4) * 0.056, (i % 4 - 1.5) * 0.24))])
			if int(s.n) > 0:
				for x: float in [-0.8, 0.8]:
					out.append(["log", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3(1.05, 0.14, 0.14)), Vector3(x, 0.06, 0))])
		"box":
			var low := []  # первый ряд: [где, верх, что это]
			var taken := []
			for i in (s.got as Array).size():
				var b: Array = s.got[i]
				var name := pack_of(b[0], int(b[1]))
				var a := mesh(name).get_aabb()
				var k := minf(1.0, 0.86 / maxf(a.size.x, a.size.z))
				var at := Vector3((i % 3 - 1) * 0.92, 0, (i / 3 - 0.5) * 0.76)
				if i > 5:
					var seat := _atop(low, taken)
					at = seat[0]
					at.y = float(seat[1]) - 0.01
					taken.append_array(seat[2])
				else:
					if on != null:
						# По нижнему краю донышка: лучше чуть утонуть в песке, чем висеть.
						var r := minf(a.size.x, a.size.z) * k * 0.35
						at.y = 1e9
						for e: Vector2 in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
							at.y = minf(at.y, under(on, at.x + e.x, at.z + e.y))
					low.append([at, at.y + a.size.y * k, name])
				var turn := Basis(Vector3.UP, 0.28 * sin(float(hash([b[0], i]) % 97)))
				var c := a.get_center()
				out.append([name, Transform3D(turn * Basis.from_scale(Vector3.ONE * k), at - turn * Vector3(c.x, a.position.y, c.z) * k)])
		"hull":
			if int(s.n) > 0:
				var key := "hull"
				var pairs := 2
				if s.has("own"):
					key = "hull:%d" % hash(s.own)
					if not _made.has(key):
						_made[key] = Dinghy.flipped(Dinghy.unpack(s.own))
					pairs = (s.own as Array).filter(func(q: Array) -> bool: return str(q[0]) == "oars").size()
				out.append([key, Transform3D(Basis(Vector3.UP, 0.12), Vector3(0, -0.02, 0))])
				for i in pairs:
					out.append(["oars", Transform3D(Basis(Vector3.UP, 0.32 + 0.14 * i), Vector3(1.45 + 0.30 * i, 0.05, 0.2 - 0.25 * i))])
		"net":
			out.append(["net", Transform3D.IDENTITY])
	return out


## Берег одного поселения: все штабели общими сетками, а тело у каждого своё, чтобы в него упирались и из него брали.
class Strand extends Node3D:
	var host: Beach
	var v: Dictionary
	var dirty := true
	var mm := {}
	var _tall: Array[Stack] = []

	func _init() -> void:
		name = "Beach"

	var _soil := 0
	var _soil_t := 0

	## Земля под штабелями та же, что когда их клали? Её копают, ровняют и насыпают, а место помнит прежнюю высоту.
	func _moved(me: Vector3) -> bool:
		var now := Time.get_ticks_msec()
		if now < _soil_t or global_position.distance_to(me) > 70.0:
			return false
		_soil_t = now + 2000
		var sum := []
		for s: Dictionary in v.beach.spots:
			for e: float in [-0.8, 0.8]:
				sum.append(roundi(Beach.under(G.arr_xf(s.xf), e, 0.0) * 40.0))
		var was := _soil
		_soil = hash(sum)
		return was != _soil

	func look(me: Vector3) -> void:
		if not _moved(me) and not dirty:
			return
		dirty = false
		var all: Array = v.beach.spots
		var c := Vector3(all[0].xf[9], all[0].xf[10], all[0].xf[11])
		global_position = c
		while _tall.size() < all.size():
			var n := Stack.new()
			n.strand = self
			add_child(n)
			_tall.append(n)
		while _tall.size() > all.size():
			(_tall.pop_back() as Node).queue_free()
		var groups := {}
		for i in all.size():
			var f := G.arr_xf(all[i].xf)
			var list := Beach.laid(all[i], f)
			f.origin -= c
			for q: Array in list:
				(groups.get_or_add(q[0], []) as Array).append(f * (q[1] as Transform3D))
			_tall[i].fit(all[i], f, list)
		for k: String in mm.keys():
			if not groups.has(k):
				(mm[k] as Node).queue_free()
				mm.erase(k)
		for k: String in groups:
			var n: MultiMeshInstance3D = mm.get(k)
			if n == null:
				n = G.many()
				n.multimesh = MultiMesh.new()
				n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
				n.multimesh.mesh = Beach.mesh(k)
				n.material_override = G.mat("multi:built")
				n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				n.visibility_range_end = 80.0 if k in ["oars", "net"] else Beach.HIDE
				Shade.cast(n, true)
				add_child(n)
				mm[k] = n
			var list: Array = groups[k]
			n.multimesh.instance_count = list.size()
			for i in list.size():
				n.multimesh.set_instance_transform(i, list[i])


## Один штабель под рукой у игрока.
class Stack extends StaticBody3D:
	var strand: Strand
	var s: Dictionary
	var _list: Array = []
	var _box := CollisionShape3D.new()

	func _init() -> void:
		collision_layer = G.LAYER_BUILD
		collision_mask = 0
		_box.shape = BoxShape3D.new()
		_box.disabled = true
		add_child(_box)
		add_to_group("hurdle")

	func hurdle() -> Array:
		return Detour.box(self, _box)

	func fit(of: Dictionary, f: Transform3D, list: Array) -> void:
		s = of
		_list = list
		transform = f
		_box.disabled = list.is_empty() or s.k == "net"
		if _box.disabled:
			return
		var box := AABB()
		for i in list.size():
			if list[i][0] == "oars":
				continue
			var a := (list[i][1] as Transform3D) * Beach.mesh(list[i][0]).get_aabb()
			box = a if i == 0 else box.merge(a)
		(_box.shape as BoxShape3D).size = box.size.max(Vector3.ONE * 0.1)
		_box.position = box.get_center()

	func _gone(v: Dictionary, id: String, n: int) -> void:
		var mine: Dictionary = v.beach.mine
		var own := mini(n, int(mine.get(id, 0)))
		if own > 0:
			mine[id] = int(mine[id]) - own  # своё же и забрал
		if n > own and Beach._alive(v):
			_theft(v, clampi(2 + Folk.price(id) * (n - own) / 10, 2, 10), {"things": {id: n - own}})
		strand.host.touch(v)

	## Берег бывает далеко от середины деревни, но хозяева у добра те же.
	func _theft(v: Dictionary, k: int, info := {}) -> void:
		if G.folk.at(global_position, 60.0) == v:
			G.folk.gossip.spoil(global_position, "steal", k, info)
		elif Gossip.seen_by(v, global_position):
			G.folk.gossip.bad(v, "steal", k, false, info)

	func _given(v: Dictionary, id: String, n: int) -> void:
		var mine: Dictionary = v.beach.mine
		mine[id] = int(mine.get(id, 0)) + n
		n = int(G.folk.outcry.honest(v, id, n))
		if Beach._alive(v) and n > 0:
			G.folk.thanks(v, 0.06 * maxi(1, Folk.price(id)) * n, "stuff")
		G.snd.at("place_wood", global_position, -4.0)
		strand.host.touch(v)

	## Что можно сделать с этим штабелем.
	func hail(a: Acts) -> void:
		var v := strand.v
		var bag := G.player.bag
		var hand := bag.hand()
		var id := a.hand_id()
		match str(s.k):
			"log", "plank":
				var what: String = s.k
				a.label = "%s: %s ×%d" % [v.name, Lang.low(Items.title(what)), int(s.n)]
				if int(s.n) > 0:
					a.list.append(Acts.act(Lang.t("Взять бревно") if what == "log" else Lang.t("Взять доски"), "@hand", "take", 0.6, func() -> void:
						if what == "log":
							if a.shoulder({"id": "log", "n": 1}):
								s.n = int(s.n) - 1
								_gone(v, "log", 1)
						else:
							var n := mini(Beach.BUNCH, int(s.n))
							s.n = int(s.n) - n
							bag.gain({"id": "plank", "n": n}, global_position)
							_gone(v, "plank", n)))
				var most := Beach.LOGS if what == "log" else Beach.PLANKS
				if (id == what or what == "log" and id in ["log_birch", "log_clean"]) and int(s.n) < most:
					a.list.push_front(Acts.act(Lang.t("Положить в штабель"), id, "put", 0.4, func() -> void:
						bag.use_hand()
						s.n = int(s.n) + 1
						_given(v, what, 1), true))
			"box":
				var i := -1
				var far := 1e9
				for j in _list.size():
					var d := (global_transform * ((_list[j][1] as Transform3D) * Beach.mesh(_list[j][0]).get_aabb()).get_center()).distance_to(a.hit.position)
					if d < far:
						far = d
						i = j
				var got: Array = s.got
				if i >= 0 and i < got.size():
					var b: Array = got[i]
					var box := Beach.pack_of(b[0], int(b[1]))
					a.label = "%s: %s ×%d" % [v.name, Lang.low(Items.title(b[0])), int(b[1])]
					a.list.append(Acts.act(Lang.t("Забрать товар"), "@bag", "take", 0.7, func() -> void:
						if i >= got.size() or got[i] != b:
							return
						_out(i)
						bag.gain({"id": b[0], "n": int(b[1])}, global_position)
						G.snd.ui("take", -4.0)
						_gone(v, b[0], int(b[1]))))
					if Cargo.is_cargo(box):
						a.list.append(Acts.act(Lang.t("Унести целиком"), box, "take", 0.9, func() -> void:
							if i < got.size() and got[i] == b and a.shoulder({"id": box, "n": 1, "load": [{"id": b[0], "n": int(b[1])}]}):
								_out(i)
								_gone(v, b[0], int(b[1]))))
				var c: String = Items.get_def(id).get("c", "") if id != "" else ""
				if c in ["food", "raw", "build"] and not Cargo.is_cargo(id) and got.size() < Beach.FULL and hand.keys().all(func(k: String) -> bool: return k in ["id", "n", "f"]) and Food.fresh(hand) > 0.25:
					a.list.append(Acts.act(Lang.t("Оставить деревне"), id, "put", 0.5, func() -> void:
						var h := bag.hand()
						if h.get("id", "") != id or got.size() >= Beach.FULL:
							return
						var n := mini(6, int(h.n))
						bag.use_hand(n)
						got.append([id, n, "f" if Beach._fill(id) > 0.0 else "s"])
						_given(v, id, n)))
			"hull":
				a.label = Lang.t("%s: лодка сушится вверх днищем") % v.name
				a.list.append(Acts.act(Lang.t("Столкнуть на воду"), "@hand", "take", 3.0, func() -> void:
					var f := global_transform
					var at := Beach.mooring(f.origin, f.basis * Vector3.FORWARD)
					if at == Vector3.INF:
						G.say(Lang.t("Здесь слишком мелко для лодки"), "bad")
						return
					if int(s.n) < 1:
						return
					# Ту самую лодку ставят на киль, и она едет по песку в воду.
					var b := Dinghy.launch(Beach.hull_of(s), Transform3D(Basis(Vector3.UP, f.basis.get_euler().y), f.origin + Vector3(0, 0.55, 0)))
					s.n = 0
					s.erase("own")
					b.go_water(true)
					G.snd.any("creak", 3, f.origin, 2.0)
					if Beach._alive(v):
						_theft(v, 10)
					strand.host.touch(v)))

	## Коробку забрали: на её место встаёт последняя.
	func _out(i: int) -> void:
		var got: Array = s.got
		got[i] = got[-1]
		got.pop_back()
