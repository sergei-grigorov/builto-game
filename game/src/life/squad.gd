class_name Squad
extends RefCounted
## Отряд игрока: до шести человек из дружных деревень. Рубят, добывают, собирают еду, строят дом и судно по тем же правилам,
## что и игрок, а на борту берут должности. Едят, отдыхают и спят, поэтому дела идут с перерывами.

const MOST := 6
const FEE := 12
const MEAL := 0.34  # суток между едой
const ROLES: Dictionary = {"": "без должности", "helm": "рулевой", "sail": "матрос", "cook": "кок", "guard": "стрелок", "gun": "артиллерист"}
const JOBS: Dictionary = {"follow": "идёт за тобой", "stay": "ждёт на месте", "log": "рубит лес", "plant": "сажает лес", "stone": "добывает камень", "food": "собирает еду", "fiber": "собирает волокно", "plank": "пилит доски", "house": "строит дом", "keel": "закладывает киль", "ribs": "ставит шпангоуты", "skin": "обшивает корпус", "deck": "стелет палубу", "guard": "охраняет", "stock": "делает запасы"}
const EAT: Array[String] = ["bread", "stew", "meat_cooked", "fish_cooked", "meat_smoked", "fish_smoked", "berries", "carrot", "apple", "potato", "corn", "banana", "mushroom", "coconut"]

var mates: Array = []  # {village, index, name, role, job, post, fed, tired, at}
var store: Dictionary = {}  # запас отряда: вещь -> сколько
var depot := Vector3.INF
var site: Dictionary = {}  # стройка: {queue, at}
var course := 0.0  # куда держит рулевой
var go := false
var _heap: MultiMeshInstance3D
var _sign := 0
var _taken: Dictionary = {}
var _t := 0.0


func count(id: String) -> int:
	return int(store.get(id, 0))


func add(id: String, n: int) -> void:
	store[id] = count(id) + n


func spend(need: Dictionary) -> bool:
	for id: String in need:
		if count(id) < int(need[id]):
			return false
	for id: String in need:
		store[id] = count(id) - int(need[id])
	return true


func can_hire(q: Person) -> String:
	if mates.size() >= MOST:
		return "В отряде уже шестеро"
	if q.kid or q.guest:
		return "нет"
	if int(q.village.rep) < 10:
		return "Сначала помоги деревне: нам нужно доверие"
	if int(q.village.pop) < 4:
		return "Нас тут мало, людей отпустить не можем"
	return ""


func hire(q: Person) -> void:
	q._drop_steps()
	q._get_up()
	q.village.pop = int(q.village.pop) - 1
	q.guest = true
	var m := {"village": q.village.id, "index": q.index, "name": q.pname, "role": "", "job": "follow", "work": q.role, "fed": G.sky.time, "tired": 0.0, "at": G.arr(q.global_position)}
	mates.append(m)
	var b := Mate.new()
	b.m = m
	b.s = self
	q.brain = b
	if depot == Vector3.INF:
		depot = q.global_position
	G.say("%s теперь в твоём отряде" % q.pname, "ok")
	G.hud.tips.did("squad")


func dismiss(q: Person) -> void:
	var b := q.brain as Mate
	mates.erase(b.m)
	q.village.pop = int(q.village.pop) + 1
	b.leave = true
	G.say("%s уходит домой" % q.pname)


func person(m: Dictionary) -> Person:
	for q in G.folk.people:
		if is_instance_valid(q) and q.brain is Mate and (q.brain as Mate).m == m:
			return q
	return null


## Приказ одному или всем.
func order(m: Dictionary, job: String, all := false) -> void:
	for o: Dictionary in mates if all else [m]:
		if o.role != "" and _aboard(person(o)) and job not in ["follow", "stay"]:
			continue
		o.job = job
		o.post = G.arr(G.player.global_position)
		var q := person(o)
		if q:
			_free(q)
	if job in ["log", "stone", "food", "fiber", "plank", "plant", "stock", "house", "keel", "ribs", "skin", "deck"] and (depot == Vector3.INF or depot.distance_to(G.player.global_position) > 60.0):
		depot = G.player.global_position + G.player.look() * Vector3(1, 0, 1) * 2.5
		depot.y = G.world.top(depot.x, depot.z)


func _aboard(q: Person) -> bool:
	return q != null and q.brain is Mate and is_instance_valid((q.brain as Mate).ship)


func _free(q: Person) -> void:
	for s: Dictionary in q._steps:
		if s.has("undo"):
			(s.undo as Callable).call()
	q._steps.clear()
	q._on = false
	q._load.visible = false


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or mates.is_empty():
		return
	_t = 1.0
	for m: Dictionary in mates:
		var q := person(m)
		if q == null:
			_bring(m)
			continue
		m.at = G.arr(q.global_position)
		# Отстал: догоняет незаметно, как и питомцы.
		if m.job == "follow" and q.global_position.distance_to(G.player.global_position) > 60.0 and not is_instance_valid((q.brain as Mate).ship):
			_warp(q)
	_draw()


func _bring(m: Dictionary) -> void:
	if not G.folk.villages.has(m.village):
		return
	var at := G.vec(m.at)
	if m.job == "follow" or at.distance_to(G.player.global_position) > 90.0 and m.job != "stay":
		at = G.player.global_position + Vector3(2, 0, 2)
	if at.distance_to(G.player.global_position) > 90.0:
		return
	var b := Mate.new()
	b.m = m
	b.s = self
	var q := Brain.spawn(G.folk.villages[m.village], int(m.index), str(m.work), at, b)
	b.ghost = false
	q.pname = m.name


func _warp(q: Person) -> void:
	for i in 8:
		var a := i * 0.8
		var p := G.player.global_position + Vector3(cos(a), 0, sin(a)) * 14.0
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) < -900.0 and not Brain.seen(p + Vector3(0, 1, 0)):
			q.global_position = p + Vector3(0, 0.4, 0)
			q.reset_physics_interpolation()
			return


## Куча запасов видна: брёвна, доски и камни лежат у места сбора.
func _draw() -> void:
	var now := hash([count("log"), count("plank") / 4, count("stone") / 3, depot])
	if now == _sign or depot == Vector3.INF:
		return
	_sign = now
	if _heap == null:
		_heap = MultiMeshInstance3D.new()
		_heap.multimesh = MultiMesh.new()
		_heap.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_heap.multimesh.mesh = G.mesh("p_log1")
		_heap.material_override = G.mat("multi:built")
		Shade.cast(_heap, true)
		G.folk.add_child(_heap)
	var n := mini(count("log"), 15)
	var pl := mini(ceili(count("plank") / 4.0), 10)
	var mm := _heap.multimesh
	mm.instance_count = 0
	mm.instance_count = n + pl
	var y := G.world.top(depot.x, depot.z)
	var i := 0
	var row := 0
	while i < n:
		for k in mini(5 - row, n - i):
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(3.2, 0.28, 0.28)), Vector3(depot.x, y + 0.14 + row * 0.25, depot.z + (k - (4 - row) * 0.5) * 0.29)))
			i += 1
		row += 1
	for k in pl:
		mm.set_instance_transform(n + k, Transform3D(Basis.from_scale(Vector3(2.4, 0.07, 0.34)), Vector3(depot.x, y + 0.05 + (k / 2) * 0.08, depot.z + 1.2 + (k % 2) * 0.38)))


func note() -> String:
	var a: Array[String] = []
	for id: String in store:
		if count(id) > 0:
			a.append("%s %d" % [Items.title(id).to_lower(), count(id)])
	return "Запас: " + (", ".join(a) if not a.is_empty() else "пусто")


# --- поручения


## Шаги для одного дела. need - чего не хватило: тогда идут добывать именно это.
func work(q: Person, job: String) -> Array:
	match job:
		"log":
			return _logs(q)
		"plant":
			var p := Rafting.room(depot, 7.0, 30.0)
			if p == Vector3.INF:
				return []
			var kinds: Array = FloraDefs.TREE_KIND.keys()
			var kind: String = kinds[G.rng.randi() % 3]
			for k: Vector2i in G.flora._near:
				# Сажают то, что здесь и растёт.
				for it: Dictionary in G.flora._near[k].items:
					var sap: String = FloraDefs.LIST[it.k].get("sap", "")
					if sap != "" and Items.has(sap) and G.rng.randf() < 0.05:
						kind = Items.get_def(sap).tree
			return [{"go": p, "r": 1.3, "do": "dig", "t": 3.5, "face": p, "carry": "", "fn": func() -> void:
				if Rafting.vacant(p, 2.6):
					G.flora.plant_tree(kind, p)
					G.snd.at("step_dirt1", p, -6.0)}]
		"stone":
			return _stones(q)
		"food", "fiber":
			return _pick(q, job)
		"plank":
			if count("log") < 1:
				return _logs(q)
			return [{"go": _by_depot(q), "r": 1.6, "do": "saw", "t": 6.0, "face": depot, "carry": "", "fn": func() -> void:
				if spend({"log": 1}):
					add("plank", 4)
				Fx.burst(depot + Vector3(0, 0.8, 0), Color("e3b878"), 10, 1.0)}]
		"stock":
			var need := {"log": 12, "stone": 12, "food": 10, "fiber": 16, "plank": 24}
			var best := "log"
			var bk := 1e9
			for id: String in need:
				var k := float(_food() if id == "food" else count(id)) / float(need[id]) + G.rng.randf() * 0.3
				if k < bk:
					bk = k
					best = id
			return work(q, best)
		"house":
			return _house(q)
		"keel", "ribs", "skin", "deck":
			return _hull(q, job)
	return []


func _food() -> int:
	var n := 0
	for id in EAT:
		n += count(id)
	return n


func _by_depot(q: Person) -> Vector3:
	var a := float(q.seed_v % 628) / 100.0
	return depot + Vector3(cos(a), 0, sin(a)) * 1.9


func _put_step(q: Person, id: String, n: int, carry: String) -> Dictionary:
	return {"go": _by_depot(q), "r": 1.6, "do": "drop", "t": 0.6, "face": depot, "carry": carry, "fn": func() -> void:
		add(id, n)
		G.snd.at("place_wood" if id in ["log", "plank"] else "place_stone", depot, -5.0)}


func _near(q: Person, test: Callable, far := 55.0) -> Dictionary:
	var best := {}
	var bd := far
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if _taken.has(it.id) or G.flora.gone.has(it.id) or it.get("young", false) or absf((it.p as Vector3).y - q.global_position.y) > 9.0 or not test.call(FloraDefs.LIST[it.k], it):
				continue
			var d := (it.p as Vector3).distance_to(depot) * 0.5 + (it.p as Vector3).distance_to(q.global_position) * 0.6
			if d < bd:
				bd = d
				best = it
	return best


var _seek: Dictionary = {}


func _logs(q: Person) -> Array:
	var it := _near(q, func(d: Dictionary, _i: Dictionary) -> bool: return d.t == "tree" and float(d.len) > 0.0 and d.log != "")
	if it.is_empty():
		if _seek.is_empty() or _seek.has("done") and (_seek.best as Dictionary).is_empty() and Time.get_ticks_msec() > int(_seek.t) + 40000:
			_seek = {"c": q.global_position, "i": 0, "best": {}, "t": Time.get_ticks_msec()}
		G.flora.scout(_seek, _taken, 60)
		if not _seek.has("done"):
			return []
		it = _seek.best
		if it.is_empty():
			return []
		_seek = {}
	_taken[it.id] = true
	var beats := [0]
	var side := ((depot - (it.p as Vector3)) * Vector3(1, 0, 1)).normalized()
	return [{"go": (it.p as Vector3) + side * 0.9, "r": 1.4, "do": "chop", "t": 45.0, "face": it.p, "carry": "", "undo": func() -> void: _taken.erase(it.id), "each": func() -> bool:
			if G.flora.gone.has(it.id):
				return true
			if not G.flora._near.has(Flora.cell(it.p)):
				beats[0] += 1
				if int(beats[0]) > 9:
					G.flora.fell_far(it)
				return int(beats[0]) > 9
			return G.flora.chop(it, q.global_position, 2.4) <= 0.0, "fn": func() -> void: _taken.erase(it.id)},
		{"go": Vector3.INF, "r": 1.0, "do": "cut", "t": 5.0, "face": it.p, "carry": "", "fn": func() -> void:
			# Свои брёвна забирает с земли, чужих не трогает.
			var n := 0
			for b in G.loose.get_children():
				if b is LooseItem and str((b as LooseItem).st.id).begins_with("log") and (b as LooseItem).global_position.distance_to(it.p) < 13.0 and n < 3 and not b.is_queued_for_deletion():
					n += 1
					b.queue_free()}] + _by_water(q, it) + [_put_step(q, "log", 3, "log")]


func _by_water(_q: Person, it: Dictionary) -> Array:
	var r := Rafting.route(it.p, depot)
	if r.is_empty():
		return []
	return [{"go": r.a, "r": 2.6, "do": "drop", "t": 1.2, "carry": "log", "fn": func() -> void: G.snd.any("splash", 3, r.a, -4.0)}, Rafting.ride(r.a, r.b)]


func _stones(q: Person) -> Array:
	var it := _near(q, func(d: Dictionary, _i: Dictionary) -> bool: return d.t == "rock" and float(d.r) < 2.0, 80.0)
	var at: Vector3 = it.p if not it.is_empty() else q.global_position + Vector3(G.rng.randf_range(-9, 9), 0, G.rng.randf_range(-9, 9))
	at.y = G.world.top(at.x, at.z)
	return [{"go": at, "r": 1.6 + float(it.get("s", 0.6)), "do": "dig", "t": 9.0, "face": at, "carry": "", "fn": func() -> void:
			G.snd.any("pick", 3, at)
			Fx.burst(at + Vector3(0, 0.4, 0), Color("a5a09c"), 12, 2.4, 0.05)},
		_put_step(q, "stone", 5, "block")]


func _pick(q: Person, what: String) -> Array:
	var it := _near(q, func(d: Dictionary, i: Dictionary) -> bool:
		if d.t == "berry":
			return what == "food" and G.flora.has_berries(i)
		if d.t != "pick" or not d.has("give"):
			return false
		for id: String in d.give:
			if what == "fiber" and id == "fiber" or what == "food" and id in EAT:
				return true
		return false, 80.0)
	if it.is_empty():
		return []
	_taken[it.id] = true
	return [{"go": it.p, "r": 1.0, "do": "lift", "t": 1.2, "face": it.p, "carry": "", "undo": func() -> void: _taken.erase(it.id), "fn": func() -> void:
		_taken.erase(it.id)
		var d: Dictionary = FloraDefs.LIST[it.k]
		for id: String in d.get("give", {}):
			add(id, int(d.give[id]))
		if d.t == "berry":
			G.flora.gone["b" + str(it.id)] = G.sky.day() + 3
			G.flora.rebuild_at(it.p)
		else:
			G.flora.remove(it, d.get("grow", 4))}]


# --- дом


const COST: Dictionary = {"log": {"log": 1}, "beam": {"log": 1}, "plank": {"plank": 2}, "thatch": {"fiber": 2}, "stick": {"log": 0}, "door": {"plank": 3}, "window": {"plank": 2}, "block": {"stone": 1}, "shutter": {"plank": 2}}


## Место под дом: там, куда смотрит игрок.
func lay_house() -> String:
	var p := G.player
	var c := p.global_position + (p.look() * Vector3(1, 0, 1)).normalized() * 7.0
	var s := G.folk._slope(c, 3.4)
	if s.y - s.x > 1.6:
		return "Здесь слишком неровно для дома"
	if G.world.water_level(c.x, c.z) > -900.0:
		return "Здесь вода"
	var yaw := atan2(c.x - p.global_position.x, c.z - p.global_position.z)
	var list := Blueprint.house("log", "thatch", 4.6, 4.2, 2.4, 0)
	var h := s.y - s.x + 0.7
	list.push_front(Blueprint._p("block", Vector3(0, -h * 0.5, 0), Vector3(5.9, h, 4.8)))
	var t := Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, s.y + 0.06, c.z))
	var queue := []
	for q: Array in list:
		if q[0] in ["chest", "bed", "table", "chair", "shelf", "barrel", "rug", "candle", "lamp", "lantern_wall", "bedroll"]:
			continue  # обстановку хозяин ставит сам
		q[1] = t * (q[1] as Transform3D)
		queue.append(q)
	site = {"queue": queue, "at": c}
	depot = c + Vector3(cos(yaw), 0, -sin(yaw)) * 6.0
	depot.y = G.world.top(depot.x, depot.z)
	return ""


func _house(q: Person) -> Array:
	var queue: Array = site.get("queue", [])
	if queue.is_empty():
		return []
	var e: Array = queue[0]
	var need: Dictionary = COST.get(e[0], {"plank": 1})
	if not spend(need):
		for id: String in need:
			if count(id) < int(need[id]):
				return work(q, "fiber" if id == "fiber" else id)
	queue.pop_front()
	var at: Vector3 = (e[1] as Transform3D).origin
	var out := (at - (site.at as Vector3)) * Vector3(1, 0, 1)
	if out.length() < 0.5:
		out = (depot - (site.at as Vector3)) * Vector3(1, 0, 1)
	return [{"go": at + out.normalized() * 1.0, "r": 1.7, "do": "build", "t": 1.1, "face": at, "carry": "", "undo": func() -> void:
		(site.queue as Array).push_front(e)
		for id: String in need:
			add(id, int(need[id])), "fn": func() -> void:
		var data: Dictionary = (e[3] as Dictionary).duplicate()
		data.nail = true
		G.build.add(e[0], e[1], e[2], data, true)
		G.snd.at("place_wood", at, -5.0)
		if (site.queue as Array).is_empty():
			G.say("Отряд: дом готов", "ok")}]


# --- судно


## Киль под отряд: на берегу перед игроком, носом направо.
func lay_keel(l := 9.0) -> String:
	var p := G.player
	var c := p.global_position + (p.look() * Vector3(1, 0, 1)).normalized() * 4.0
	c.y = G.world.top(c.x, c.z)
	var st := {"id": "keel", "n": 1, "l": l}
	var q := Yard._plan_keel(st, {"position": c, "normal": Vector3.UP}, null, p.yaw)
	if q.bad != "":
		return q.bad
	site = {"keel": q, "at": c, "need": {"log": ceili((l - 4.0) / 3.0) + 1}}
	depot = c - (p.look() * Vector3(1, 0, 1)).normalized() * -3.6
	depot.y = G.world.top(depot.x, depot.z)
	return ""


## Ближайший к месту сбора остов на киле.
func ship() -> Yard.Ship:
	var best: Build.Piece = null
	for id in G.build.structure.near(depot, 30.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "keel" and (best == null or p.xf.origin.distance_to(depot) < best.xf.origin.distance_to(depot)):
			best = p
	Yard.touch()
	return Yard.ship_of(best) if best else null


## Следующая деталь корпуса: {item, xf, size, data, need}. Пусто - этот этап закончен.
func next_part(s: Yard.Ship, what: String) -> Dictionary:
	var L := s.len()
	var k := clampf(L / 3.2, 2.0, 7.0)
	var w := float(s.keel.data.get("w", minf(Yard.rib_half(k), L * 0.24)))
	var h := float(s.keel.data.get("h", Yard.rib_tall(k)))
	match what:
		"ribs":
			var a := -L * 0.5 + (0.25 if L >= Yard.BIG else 0.8)
			var b := L * 0.5 - (1.6 if s.keel.data.get("bow", 0) == 1 else 0.8)
			var n := maxi(3, roundi((b - a) / 1.25))
			var order := range(n + 1)
			order.sort_custom(func(i: int, j: int) -> bool: return absf(i - n * 0.5) < absf(j - n * 0.5))
			for i: int in order:
				var x := snappedf(lerpf(a, b, float(i) / n), 0.05)
				if s.ribs.any(func(p: Build.Piece) -> bool: return absf(float(p.data.x) - x) < 0.58):
					continue
				var d := Yard.design(s, x, w, h)
				var top := float(d.h)
				var data := {"form": "rib", "keel": s.rid, "x": x, "w": d.w, "h": d.h, "m": d.m, "top": [top, top], "k": int(k)}
				if s.ribs.is_empty():
					data.base = [w, h]
				return {"item": "rib", "xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + top * 0.5, 0)), "size": Vector3(Shaped.RIB.x, top, float(d.w) * 2.0), "data": data, "need": {"log": 2}}
		"skin":
			for j in s.rows() + 4:
				for side: float in [-1.0, 1.0]:
					for i in s.stations.size() - 1:
						var r := Yard.skin_at(s, i, side, j, (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5)
						if not r.is_empty():
							return _board(r)
			if Yard.transom(s):
				var r := Yard._plan_transom(s, Vector3.ZERO)
				if r.bad == "":
					return _board(r)
		"deck":
			var y := snappedf(h * 0.52, 0.05)
			for p in s.decks:
				y = float(p.data.y)
			var m := Yard.strips(s)
			for i in s.stations.size() - 1:
				var x := (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5
				for j in m:
					if absf(x) < 0.8 and absi(j * 2 - m + 1) <= 1 and L > 8.0:
						continue  # здесь остаётся люк в трюм
					var r := Yard.deck_at(s, i, y, j, m, x)
					if not r.is_empty():
						return _board(r)
	return {}


func _board(r: Dictionary) -> Dictionary:
	var c := maxi(1, roundi(float(r.len) * float(r.wide) / 0.5 + 0.2))
	r.data.n = c
	r.data.pegs = c
	return {"item": "plank", "xf": r.xf, "size": r.size, "data": r.data, "need": {"plank": c}}


func _hull(q: Person, what: String) -> Array:
	if what == "keel":
		if not site.has("keel"):
			return []
		var need: Dictionary = site.need
		if not spend(need):
			return _logs(q)
		var k: Dictionary = site.keel
		site.erase("keel")
		var at: Vector3 = (k.xf as Transform3D).origin
		return [{"go": at + (k.xf as Transform3D).basis.z * 1.4, "r": 1.6, "do": "build", "t": 7.0, "face": at, "carry": "", "undo": func() -> void:
			site.keel = k
			for id: String in need:
				add(id, int(need[id])), "fn": func() -> void:
			G.build.add("keel", k.xf, k.size, k.data)
			Heap.cloud(at, 2.6, "place_wood")
			G.say("Отряд заложил киль. Дальше - шпангоуты", "ok")
			_advance("keel", "ribs")}]
	var s := ship()
	if s == null:
		return []
	var p := next_part(s, what)
	if p.is_empty():
		var said := {"ribs": "остов готов, теперь обшивка", "skin": "корпус обшит, теперь палуба", "deck": "палуба настелена. Остались мачта, руль и спуск на воду"}
		G.say("Отряд: " + str(said[what]), "ok")
		_advance(what, {"ribs": "skin", "skin": "deck", "deck": "follow"}[what])
		return []
	if not spend(p.need):
		return work(q, (p.need as Dictionary).keys()[0])
	var at: Vector3 = (p.xf as Transform3D).origin
	var loc := s.xf.affine_inverse() * at
	var side := 1.0 if loc.z > 0.05 else -1.0 if loc.z < -0.05 else (1.0 if q.seed_v % 2 else -1.0)
	var out := (s.xf.basis.z * side * Vector3(1, 0, 1)).normalized()
	var axis := s.xf * Vector3(loc.x, 0, 0)
	var stand := axis + out * (float(s.keel.data.get("w", 1.2)) + 0.9)
	return [{"go": stand, "r": 1.9, "do": "build", "t": 2.6 if what == "ribs" else 1.3, "face": at, "carry": "", "undo": func() -> void:
		for id: String in p.need:
			add(id, int(p.need[id])), "fn": func() -> void:
		var now := ship()
		if now == null:
			return
		# Пока шёл, это место мог занять другой.
		var again := next_part(now, what)
		if again.is_empty():
			for id: String in p.need:
				add(id, int(p.need[id]))
			return
		G.build.add(again.item, again.xf, again.size, again.data, true)
		Yard.placed(again.item, again.data, now.keel)
		G.snd.at("nail" if what != "ribs" else "place_wood2", at, -4.0)}]


## Этап закончен - вся артель переходит к следующему.
func _advance(was: String, next: String) -> void:
	for m: Dictionary in mates:
		if m.job == was:
			m.job = next


# --- судовая команда


func set_role(m: Dictionary, role: String, v: Vehicle) -> void:
	m.role = role
	var q := person(m)
	if q == null:
		return
	_free(q)
	var b := q.brain as Mate
	b.ship = v if role != "" else null
	b.post = {}
	q.collision_layer = G.LAYER_BODY
	if role == "helm":
		course = v.global_rotation.y
		go = false


func save() -> Dictionary:
	return {"mates": mates.map(func(m: Dictionary) -> Dictionary:
		var o := m.duplicate()
		o.role = ""
		return o), "store": store, "depot": G.arr(depot) if depot != Vector3.INF else []}


func restore(d: Dictionary) -> void:
	mates = d.get("mates", [])
	store = d.get("store", {})
	depot = G.vec(d.depot) if not (d.get("depot", []) as Array).is_empty() else Vector3.INF
