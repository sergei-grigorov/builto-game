class_name Crew
extends Node3D
## Артель деревни: рубит деревья, носит брёвна, пилит доски и кладёт дом по одной детали. Поначалу строит с
## ошибками: пожалеет балок - крыша рухнет, тогда обломки разбирают и делают как надо.
## Живёт, только пока игрок рядом; без него деревня растёт по часам (Folk).

const TRIP := 6.0  # сколько запаса даёт одна ходка
const ROOM := 26.0  # больше у стройки не складывают
const SAW := 0.45

var v: Dictionary
var pile := 0.0
var _heap: MultiMeshInstance3D
var _heap_n := -1
var _taken: Dictionary = {}  # деревья и вещи, за которые уже взялись
var _logs: Array[LooseItem] = []
var _crash := 0.0


func setup(village: Dictionary) -> void:
	v = village
	pile = float(v.get("pile", 0.0))
	_heap = MultiMeshInstance3D.new()
	_heap.multimesh = MultiMesh.new()
	_heap.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_heap.material_override = G.mat("multi:built")
	Shade.cast(_heap, true)
	add_child(_heap)


func raw() -> String:
	return {"wood": "log", "stone": "block", "adobe": "adobe", "stilt": "bamboo", "tent": "log"}[v.style]


## Где складывают: у стройки, а без неё - у околицы.
func store() -> Vector3:
	var c: Vector3 = v.get("site", v.fire + Vector3(cos(float(v.a0) + 0.35), 0, sin(float(v.a0) + 0.35)) * 7.5)
	if v.has("site"):
		var out := (v.fire as Vector3 - c) * Vector3(1, 0, 1)
		c += out.normalized() * 4.6 + out.normalized().cross(Vector3.UP) * 2.6
	c.y = G.world.top(c.x, c.z)
	return c


static func cost(q: Array) -> float:
	var s: Vector3 = q[2]
	return clampf(s.x * s.y * s.z * 2.6, 0.12, 3.0) if not str(q[0]) == "block" or s.x < 2.0 else 2.0


## Сколько ещё нужно на всю стройку.
func need() -> float:
	var n := 0.0
	for q: Array in v.queue:
		n += cost(q)
		if n > ROOM:
			break
	return n


func _process(dt: float) -> void:
	v.pile = pile
	_draw_heap()
	if _crash > 0.0:
		_crash -= dt
		if _crash <= 0.0:
			if v.stage == "launch":
				v.stage = ""
				G.folk.launch(v, true)
				G.folk.built(v)
			else:
				_after_crash()


func _draw_heap() -> void:
	var n := clampi(ceili(pile / 1.6), 0, 15)
	if n == _heap_n:
		return
	_heap_n = n
	var at := store()
	var m := raw()
	var mm := _heap.multimesh
	mm.instance_count = 0
	mm.mesh = G.mesh({"log": "p_log1", "block": "p_block", "adobe": "p_adobe", "bamboo": "p_bamboo"}[m])
	mm.instance_count = n
	var size := Vector3(3.0, 0.27, 0.27) if m == "log" else Vector3(3.0, 0.12, 0.12) if m == "bamboo" else Vector3(0.52, 0.28, 0.32)
	var row := 0
	var i := 0
	var per := 5
	while i < n:
		for k in mini(per - row, n - i):
			var x := (k - (per - row - 1) * 0.5) * size.z * 1.04
			var p := Vector3(0, (row + 0.5) * size.y * 0.9, x)
			if m in ["block", "adobe"]:
				p = Vector3((k - 2) * size.x * 1.03, (row + 0.5) * size.y, 0.0)
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(size), at + p))
			i += 1
		row += 1
		if row >= per:
			break


# --- кому что делать


## Шаги для этого жителя: куда идти, что делать, сколько и чем кончить. Пусто - дела нет.
func next(q: Person) -> Array:
	if v.has("tear"):
		return []
	var stage: String = v.get("stage", "")
	if stage in ["crash", "launch"]:
		return []
	if stage == "clear":
		return _clearing()
	if q.role == "smith" and Folk.tier(v) < Folk.reach() and G.rng.randf() < 0.6:
		return _forging(q)
	var queue: Array = v.queue
	if not queue.is_empty() and q.role in ["builder", "smith", "hunter"] and pile >= cost(queue[0]):
		return _laying()
	var want := minf(need(), ROOM)
	if queue.is_empty():
		want = 9.0 if G.rng.randf() < 0.35 else 0.0  # запас впрок
	if pile < want:
		return _fetching(q)
	return []


func _laying() -> Array:
	var got: Array = []
	var sum := 0.0
	while not (v.queue as Array).is_empty() and got.size() < 3:
		var c := cost(v.queue[0])
		if sum + c > pile and not got.is_empty() or got.size() > 0 and (got[0][1] as Transform3D).origin.distance_to((v.queue[0][1] as Transform3D).origin) > 3.2:
			break
		sum += c
		got.append(v.queue.pop_front())
	pile = maxf(0.0, pile - sum)
	var p: Vector3 = (got[0][1] as Transform3D).origin
	var c: Vector3 = v.get("site", p)
	# Встаёт снаружи дома, лицом к детали.
	var out := (p - c) * Vector3(1, 0, 1)
	if out.length() < 0.5:
		out = (v.fire as Vector3 - c) * Vector3(1, 0, 1)
	var stand := p + out.normalized() * (0.9 + maxf(0.0, 2.6 - out.length() * 0.5) * 0.3)
	var steps := []
	for i in got.size():
		var e: Array = got[i]
		steps.append({"go": stand if i == 0 else Vector3.INF, "r": 1.5, "do": "build", "t": 0.9, "face": e[1].origin, "carry": "", "undo": func() -> void: G.folk._put(v, e), "fn": func() -> void:
			G.folk._put(v, e)
			G.snd.at("place_wood" if Items.get_def(e[0]).get("part", {}).get("stuff", "wood") == "wood" else "place_stone", (e[1] as Transform3D).origin, -6.0)
			if (v.queue as Array).is_empty() and i == got.size() - 1:
				done()})
	return steps


## Кузнец: ломает руду у скалы, несёт в горн, куёт. Три ходки - и вся деревня переходит на новый металл.
func _forging(q: Person) -> Array:
	var rock := _wild(q)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].t == "rock" and (it.p as Vector3).distance_to(v.p) < 60.0 and (it.p as Vector3).distance_to(q.global_position) < rock.distance_to(q.global_position):
				rock = it.p
	var fire: Vector3 = v.fire
	for i in (v.done as Array).size():
		if v.done[i] == "smith" and i < (v.plots as Array).size():
			fire = G.vec(v.plots[i])
	var metal: String = Items.METALS.keys()[Folk.tier(v) + 1]
	return [{"go": rock, "r": 2.1, "do": "ore", "t": 9.0, "face": rock, "carry": "", "fn": func() -> void: G.snd.any("pick", 3, rock, -4.0)},
		{"go": fire, "r": 2.0, "do": "forge", "t": 8.0, "face": fire, "carry": "block", "fn": func() -> void:
			v.forge = int(v.get("forge", 0)) + 1
			G.snd.at("anvil1", fire, -2.0)
			if int(v.forge) >= 3:
				v.forge = 0
				v.tier = Folk.tier(v) + 1
				v.stock_day = -1
				G.say("%s: кузнец сделал инструмент, теперь у всех %s" % [v.name, {"copper": "медный", "bronze": "бронзовый", "iron": "железный", "steel": "стальной"}[metal]], "ok")}]


func _fetching(q: Person) -> Array:
	var steps := []
	var home := store()
	var kind := raw()
	if kind == "log" and v.style != "tent" or v.style == "tent":
		for b in _logs.duplicate():
			if not is_instance_valid(b):
				_logs.erase(b)
			elif not _taken.has(b):
				_taken[b] = true
				steps = [{"go": b.global_position, "r": 1.7, "do": "lift", "t": 1.0, "face": b.global_position, "carry": "", "fn": func() -> void:
					_logs.erase(b)
					_taken.erase(b)
					if is_instance_valid(b):
						b.queue_free()}]
				break
		if steps.is_empty():
			var it := _tree(q)
			if not it.is_empty():
				_taken[it.id] = true
				var side := (home - (it.p as Vector3)) * Vector3(1, 0, 1)
				return [{"go": (it.p as Vector3) + side.normalized() * 0.9, "r": 1.4, "do": "chop", "t": 40.0, "face": it.p, "carry": "", "each": func() -> bool:
					if G.flora.gone.has(it.id):
						return true
					return G.flora.chop(it, q.global_position, 2.3) <= 0.0, "fn": func() -> void:
					_taken.erase(it.id)
					_mark_logs(it)}]
			steps = [{"go": _wild(q), "r": 2.0, "do": "chop", "t": 9.0, "carry": "", "fn": Callable()}]
	else:
		steps = [{"go": _wild(q), "r": 2.0, "do": "cut" if kind == "bamboo" else "dig", "t": 7.0, "carry": "", "fn": Callable()}]
	steps.append({"go": home, "r": 1.9, "do": "drop", "t": 0.6, "carry": kind, "fn": func() -> void:
		pile += TRIP
		G.snd.at("place_wood" if kind in ["log", "bamboo"] else "place_stone", home, -4.0)})
	if kind == "log" and G.rng.randf() < SAW and not (v.queue as Array).is_empty():
		steps.append({"go": home, "r": 2.2, "do": "saw", "t": 5.0, "face": home, "carry": "", "fn": func() -> void: Fx.burst(home + Vector3(0, 0.8, 0), Color("e3b878"), 10, 1.0)})
	return steps


## Свободное дерево не в самой деревне, ближнее к складу.
func _tree(q: Person) -> Dictionary:
	var best := {}
	var bs := 58.0
	var c: Vector3 = v.p
	for k: Vector2i in G.flora._near:
		if G.flat(Vector3((k.x + 0.5) * Flora.CELL, 0, (k.y + 0.5) * Flora.CELL) - q.global_position).length() > 60.0:
			continue
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t != "tree" or float(d.len) <= 0.0 or d.log == "" or _taken.has(it.id) or G.flora.gone.has(it.id) or it.get("young", false):
				continue
			if G.flat(it.p - c).length() < 13.0 or absf(it.p.y - c.y) > 9.0 or G.flat(it.p - G.player.global_position).length() < 5.0:
				continue
			var s := G.flat(it.p - q.global_position).length()
			if s < bs:
				bs = s
				best = it
	return best


## Дерево упало: запомнить его брёвна, чтобы унести именно их, а не те, что лежат у игрока.
func _mark_logs(it: Dictionary) -> void:
	await get_tree().create_timer(5.0).timeout
	for b in G.loose.get_children():
		if b is LooseItem and str(b.st.id).begins_with("log") and b.global_position.distance_to(it.p) < 14.0 and not b in _logs and not b.has_meta("mine"):
			_logs.append(b)
			break


func _wild(q: Person) -> Vector3:
	var a := float(q.seed_v % 628) / 100.0
	for i in 8:
		var p: Vector3 = v.p + Vector3(cos(a + i * 0.8), 0, sin(a + i * 0.8)) * 33.0
		if G.world.water_level(p.x, p.z) < -900.0:
			p.y = G.world.top(p.x, p.z)
			return p
	return q.global_position


# --- ошибка, обвал, переделка


## Мастерство растёт с каждой переделкой и с тем, чему научил игрок.
func skill() -> float:
	return float(v.get("skill", 0)) + (v.knows as Dictionary).size() * 0.5


## Новая стройка: иногда артель спешит с крышей - без балок и фронтонов. Правильный список остаётся на случай обвала.
func begin(kind: String) -> void:
	v.stage = "build"
	v.plan = (v.queue as Array).duplicate()
	v.flaw = false
	if not kind in ["house", "rich"] or v.style in ["tent", "stilt"] or G.rng.randf() > 0.62 - skill() * 0.14:
		return
	var weak := []
	for q: Array in v.queue:
		var s: Vector3 = q[2]
		var y: float = (q[1] as Transform3D).origin.y - (v.site as Vector3).y
		var beam: bool = y > 2.2 and s.x > 3.5 and (q[0] == "beam" or v.style == "adobe" and q[0] == "log" and absf((q[1] as Transform3D).origin.distance_to(v.site) - y) > 0.12)
		var gable := absf(s.y - 0.30) < 0.001 and absf(s.z - 0.26) < 0.001 and y > 2.2
		if not beam and not gable:
			weak.append(q)
	if weak.size() < (v.queue as Array).size():
		v.flaw = true
		v.queue = weak


func done() -> void:
	if not v.has("site"):
		v.stage = ""
		return
	if v.get("flaw", false):
		# Последняя доска легла - и лишний вес некому держать.
		v.stage = "crash"
		_crash = 7.0
		for id: int in _mine():
			var p: Build.Piece = G.build.parts[id]
			if p.xf.origin.y - (v.site as Vector3).y > 2.2:
				G.build.structure.set_extra(id, 300.0)  # вылезли на крышу всей артелью
			G.build._dirty[id] = true
		if G.player.global_position.distance_to(v.site) < 45.0:
			G.say("%s: крыша трещит!" % v.name, "bad")
		for q in G.folk.people:
			if q.village == v and q.global_position.distance_to(v.site) < 9.0:
				q.flee(v.site)
		return
	if Folk.FLEET.has(v.done[-1]):
		# Последний гвоздь забит: отходят, выбивают подпорки - и на воду.
		v.stage = "launch"
		_crash = 4.0
		for q in G.folk.people:
			if q.village == v and q.global_position.distance_to(v.site) < 6.0:
				q.flee(v.site)
		return
	v.stage = ""
	G.folk.built(v)


## Номера стоящих деталей этой стройки.
func _mine() -> Array:
	var out := []
	for id in G.build.structure.near((v.site as Vector3) + Vector3(0, 1.5, 0), 9.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and _slot(p.item, p.xf.origin) >= 0:
			out.append(id)
	return out


func _slot(item: String, o: Vector3) -> int:
	var plan: Array = v.plan
	for i in plan.size():
		if plan[i][0] == item and (plan[i][1] as Transform3D).origin.distance_squared_to(o) < 0.0025:
			return i
	return -1


func _after_crash() -> void:
	for id: int in _mine():
		G.build.structure.set_extra(id, 0.0)
	v.queue = rest()
	v.flaw = false
	v.skill = int(v.get("skill", 0)) + 1
	v.stage = "clear"
	for b in G.loose.get_children():
		if b is LooseItem and b.global_position.distance_to(v.site) < 9.0:
			b.set_meta("rubble", true)
	if G.player.global_position.distance_to(v.site) < 60.0:
		G.say("%s: крыша рухнула, балок пожалели. Разберут и сделают крепче" % v.name)


func _clearing() -> Array:
	for b in G.loose.get_children():
		if b is LooseItem and b.has_meta("rubble") and not _taken.has(b) and not b.is_queued_for_deletion():
			_taken[b] = true
			var kind := raw()
			return [{"go": b.global_position, "r": 3.2, "wait": 12.0, "do": "lift", "t": 0.7, "face": b.global_position, "carry": "", "fn": func() -> void:
				_taken.erase(b)
				if is_instance_valid(b):
					# Рядом лежащее забирает разом.
					for o in G.loose.get_children():
						if o is LooseItem and o != b and o.has_meta("rubble") and o.global_position.distance_to(b.global_position) < 1.6 and not _taken.has(o):
							o.queue_free()
							pile = minf(ROOM, pile + 0.8)
					b.queue_free()},
				{"go": store(), "r": 2.0, "do": "drop", "t": 0.5, "carry": kind, "fn": func() -> void: pile = minf(ROOM, pile + 1.6)}]
	for b: Object in _taken.keys().filter(func(x: Variant) -> bool: return x is Object):
		if is_instance_valid(b) and (b as LooseItem).has_meta("rubble"):
			return []  # последние обломки ещё несут
	v.stage = "build"
	if (v.queue as Array).is_empty():
		done()
	return []


## Чего ещё не хватает до правильного дома: и то, что не положено, и то, что рухнуло, и забытые балки.
func rest() -> Array:
	if not v.has("plan") or not v.has("site"):
		return v.queue
	var stand := {}
	for id: int in _mine():
		var p: Build.Piece = G.build.parts[id]
		stand[_slot(p.item, p.xf.origin)] = true
	var left := []
	for i in (v.plan as Array).size():
		if not stand.has(i):
			left.append(v.plan[i])
	return left
