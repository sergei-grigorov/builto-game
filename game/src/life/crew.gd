class_name Crew
extends Node3D
## Артель деревни: рубит деревья, носит брёвна, пилит доски и кладёт дом по одной детали. Поначалу строит с
## ошибками: пожалеет балок - крыша рухнет, тогда обломки разбирают и делают как надо.
## Живёт, только пока игрок рядом; без него деревня растёт по часам (Folk).

const TRIP := 6.0  # сколько запаса даёт одна ходка
const ROOM := 26.0  # больше у стройки не складывают
const SAW := 0.45
const STEP := 1.6  # одна видимая штука в куче

var v: Dictionary
var pile := 0.0
var heap: SitePile
var _taken: Dictionary = {}  # деревья и вещи, за которые уже взялись
var _logs: Array[LooseItem] = []
var _crash := 0.0


func setup(village: Dictionary) -> void:
	v = village
	pile = float(v.get("pile", 0.0))
	heap = SitePile.new(self)
	add_child(heap)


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
	if not _seek.is_empty() and not _seek.has("done"):
		G.flora.scout(_seek, _taken)
	v.pile = pile
	heap.show_pile(raw(), pile)
	if _crash > 0.0:
		_crash -= dt
		if _crash <= 0.0:
			if v.stage == "launch":
				v.stage = ""
				G.folk.launch(v, true)
				G.folk.built(v)
			else:
				_after_crash()


## Подарок игрока: бревно легло в кучу, и артель пустит его на дом сверх своих планов.
func gift(st: Dictionary) -> void:
	var worth := float(WORTH.get(st.id, 0.0)) * int(st.get("n", 1))
	pile = minf(ROOM, pile + worth * STEP)
	_owe(worth)


func _owe(worth: float) -> void:
	v.gift = float(v.get("gift", 0.0)) + worth
	G.folk.thanks(v, worth * 0.8)
	if float(v.gift) >= Folk.GIFT and not v.get("extra", false):
		v.extra = true
		v.rep = int(v.rep) + 8
		G.say(Lang.t("%s: из твоих брёвен строим ещё один дом. Спасибо!") % v.name, "ok")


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
	if q.role == "smith" and Folk.tier(v) < Ages.metal(v) and G.rng.randf() < 0.6:
		return _forging(q)
	if q.role == "hunter" and not _taken.has("hunt") and Larder.want(v):
		var trip := Larder.hunt(q, v.fire, 75.0, func(n: float) -> void:
			Larder.add(v, n * 0.8)
			v.stock["hide"] = int(v.stock.get("hide", 0)) + 1
			G.snd.at("thud", v.fire, -6.0))
		if not trip.is_empty():
			return trip
	var given := _given()
	if not given.is_empty():
		return given
	var queue: Array = v.queue
	if not queue.is_empty() and q.role in ["builder", "smith", "hunter"] and pile >= cost(queue[0]):
		return _laying()
	var want := minf(need(), ROOM)
	if queue.is_empty():
		want = 9.0 if G.rng.randf() < 0.35 else 0.0  # запас впрок
	if pile < want:
		return _fetching(q)
	return []


const WORTH: Dictionary = {"log": 1.0, "log_clean": 1.0, "log_birch": 1.0, "beam": 0.6, "plank": 0.18, "plank_dark": 0.18, "block": 0.25, "stone": 0.1, "brick": 0.1, "adobe": 0.2, "bamboo": 0.4, "thatch": 0.2, "tiles": 0.1, "shingle": 0.1}


## Брёвна, доски и камень, что игрок оставил у деревни: жители подбирают их и пускают на новый дом сверх своих планов.
func _given() -> Array:
	# Сперва развалины: пока на участке хлам, новый дом не поставить.
	for k: String in v.get("lost", {}):
		var i := int(k)
		if k != Folk.CAMP and i < (v.plots as Array).size():
			var at := G.vec(v.plots[i])
			for b in _rubble(at, 7.5):
				if not _taken.has(b.get_instance_id()):
					return _haul(b, at, 7.5)
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or _taken.has(b.get_instance_id()) or b.linear_velocity.length() > 0.4:
			continue
		var worth := float(WORTH.get(b.st.id, 0.0))
		if worth <= 0.0 or b.global_position.distance_to(v.fire) > 30.0:
			continue
		var id := b.get_instance_id()
		_taken[id] = true
		var to := store()
		return [{"go": b.global_position, "r": 1.3, "do": "lift", "t": 0.8, "face": b.global_position, "carry": "", "undo": func() -> void: _taken.erase(id), "fn": func() -> void:
				_taken.erase(id)
				if is_instance_valid(b) and not b.is_queued_for_deletion():
					_owe(worth * int(b.st.get("n", 1)))
					b.queue_free()},
			{"go": to, "r": 1.8, "do": "drop", "t": 0.6, "face": to, "carry": "log", "fn": func() -> void:
				pile += 1.5
				G.snd.at("place_wood", to, -5.0)}]
	return []


func _laying() -> Array:
	var got: Array = []
	var sum := 0.0
	var large := (v.queue as Array).size() > 90 or (v.get("plan", []) as Array).size() > 150
	while not (v.queue as Array).is_empty() and got.size() < (3 if not large else 9):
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
		steps.append({"go": stand if i == 0 else Vector3.INF, "r": 1.5, "do": "build", "t": 0.9 if not large else 0.3, "face": e[1].origin, "carry": "", "undo": func() -> void: G.folk._put(v, e), "fn": func() -> void:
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
				G.say(Lang.t("%s: кузнец сделал инструмент, теперь у всех %s") % [v.name, {"copper": Lang.t("медный"), "bronze": Lang.t("бронзовый"), "iron": Lang.t("железный"), "steel": Lang.t("стальной")}[metal]], "ok")}]


func _fetching(q: Person) -> Array:
	var steps := []
	var home := store()
	var kind := raw()
	if kind == "log" and v.style != "tent" or v.style == "tent":
		_logs.assign(_logs.filter(func(o: Variant) -> bool: return is_instance_valid(o)))
		for b in _logs.duplicate():
			if not _taken.has(b):
				_taken[b] = true
				steps = [{"go": b.global_position, "r": 1.7, "do": "lift", "t": 1.0, "face": b.global_position, "carry": "", "fn": func() -> void:
					_logs.erase(b)
					_taken.erase(b)
					if is_instance_valid(b):
						b.queue_free()}]
				break
		if steps.is_empty():
			var it := _tree(q)
			if it.is_empty():
				v.bare = true  # рядом вырублено: пора собирать лесоповал
				if G.rng.randf() < 0.45:
					var p := _plant()
					if not p.is_empty():
						return [p]
				it = _far_tree(q)
			if not it.is_empty():
				_taken[it.id] = true
				var beats := [0]
				var side := (home - (it.p as Vector3)) * Vector3(1, 0, 1)
				return [{"go": (it.p as Vector3) + side.normalized() * 0.9, "r": 1.4, "do": "chop", "t": 40.0, "face": it.p, "carry": "", "each": func() -> bool:
					if G.flora.gone.has(it.id):
						return true
					if not G.flora._near.has(Flora.cell(it.p)):
						# Далеко от игрока лес не нарисован: рубит без зарубок.
						beats[0] += 1
						if int(beats[0]) > 9:
							G.flora.fell_far(it)
							return true
						return false
					return G.flora.chop(it, q.global_position, 2.3) <= 0.0, "fn": func() -> void:
					_taken.erase(it.id)
					_mark_logs(it)}] + _way_home(it, home)
			return []  # живых деревьев не видно: ищут дальше, а воздух не рубят
	else:
		steps = [{"go": _wild(q), "r": 2.0, "do": "cut" if kind == "bamboo" else "dig", "t": 7.0, "carry": "", "fn": Callable()}]
	steps.append({"go": home, "r": 1.9, "do": "drop", "t": 0.6, "carry": kind, "fn": func() -> void:
		pile += TRIP
		G.snd.at("place_wood" if kind in ["log", "bamboo"] else "place_stone", home, -4.0)})
	if kind == "log" and G.rng.randf() < SAW and not (v.queue as Array).is_empty():
		steps.append({"go": home, "r": 2.2, "do": "saw", "t": 5.0, "face": home, "carry": "", "fn": func() -> void: Fx.burst(home + Vector3(0, 0.8, 0), Color("e3b878"), 10, 1.0)})
	return steps


## Вырубку у деревни засаживают тем, что здесь росло.
func _plant() -> Dictionary:
	var p := Rafting.room(v.p, 15.0, 44.0)
	if p == Vector3.INF:
		return {}
	var kind: String = {"wood": "birch", "stone": "fir", "tent": "fir", "stilt": "palm", "adobe": "palm"}.get(v.style, "")
	var all: Array = FloraDefs.TREE_KIND.keys()
	if not kind in all:
		kind = all[0]
	return {"go": p, "r": 1.3, "do": "dig", "t": 3.2, "face": p, "carry": "", "fn": func() -> void:
		if Rafting.vacant(p, 2.6):
			G.flora.plant_tree(kind, p)
			G.snd.at("step_dirt1", p, -6.0)}


## Свободное дерево не в самой деревне, ближнее к складу.
## Дерево свалено далеко: брёвна несут к воде, связывают и сплавляют к деревне. И сажают новое на место срубленного.
func _way_home(it: Dictionary, home: Vector3) -> Array:
	var out := []
	var r := Rafting.route(it.p, home)
	if not r.is_empty():
		out = [{"go": r.a, "r": 2.6, "do": "drop", "t": 1.2, "carry": "log", "fn": func() -> void: G.snd.any("splash", 3, r.a, -4.0)},
			Rafting.ride(r.a, r.b),
			{"go": home, "r": 1.9, "do": "drop", "t": 0.6, "carry": "log", "fn": func() -> void:
				pile += TRIP * 1.5
				G.snd.at("place_wood", home, -4.0)}]
	var p := Rafting.replant(it)
	if not p.is_empty():
		out.push_front(p)
	return out


var _seek: Dictionary = {}


## Всё рядом вырублено: идут к ближайшему живому дереву, как бы далеко оно ни росло.
func _far_tree(q: Person) -> Dictionary:
	if _seek.is_empty() or _seek.has("done") and (_seek.best as Dictionary).is_empty() and Time.get_ticks_msec() > int(_seek.t) + 40000:
		_seek = {"c": q.global_position, "i": 0, "best": {}, "t": Time.get_ticks_msec()}
	if not _seek.has("done"):
		return {}
	var it: Dictionary = _seek.best
	if not it.is_empty():
		_seek = {}
	return it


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
	if Shipwright.PLANS.has(kind) and kind != "dinghy" and G.rng.randf() < 0.45 - skill() * 0.12:
		# Пожалели шпангоутов: через один. На берегу стоит, а на воде борт не выдержит.
		var ribs := [0]
		v.leaky = true
		v.queue = (v.queue as Array).filter(func(q: Array) -> bool:
			if q[3].get("form", "") != "rib":
				return true
			ribs[0] += 1
			return int(ribs[0]) % 2 == 1)
		return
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
			G.say(Lang.t("%s: крыша трещит!") % v.name, "bad")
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
	if G.player.global_position.distance_to(v.site) < 60.0:
		G.say(Lang.t("%s: крыша рухнула, балок пожалели. Разберут и сделают крепче") % v.name)


## Обломки рухнувшего дома. Узнаём по месту и роду, а не по метке: вещь, что убиралась с глаз, метку теряет.
func _rubble(at: Vector3, r: float) -> Array[LooseItem]:
	var out: Array[LooseItem] = []
	for c: Node in G.loose.get_children():
		var b := c as LooseItem
		if b and not b.is_queued_for_deletion() and G.flat(b.global_position - at).length() < r and (WORTH.has(b.st.id) or Items.get_def(b.st.id).has("fit") or Items.get_def(b.st.id).get("part", {}).has("size") and Items.get_def(b.st.id).c == "build"):
			out.append(b)
	return out


## Унести обломок со всем, что лежит вплотную. Каждая ходка убирает его с места.
func _haul(b: LooseItem, at: Vector3, r: float) -> Array:
	var id := b.get_instance_id()
	_taken[id] = true
	return [{"go": b.global_position, "r": 3.2, "wait": 12.0, "do": "lift", "t": 0.7, "face": b.global_position, "carry": "", "undo": func() -> void: _taken.erase(id), "fn": func() -> void:
			_taken.erase(id)
			var c: Vector3 = b.global_position if is_instance_valid(b) else at
			for o in _rubble(at, r):
				if o == b or o.global_position.distance_to(c) < 1.8 and not _taken.has(o.get_instance_id()):
					o.queue_free()
					pile = minf(ROOM, pile + 0.8)},
		{"go": store(), "r": 2.0, "do": "drop", "t": 0.5, "carry": raw(), "fn": func() -> void: pile = minf(ROOM, pile + 0.8)}]


func _clearing() -> Array:
	var left := _rubble(v.site, 9.0)
	for b in left:
		if not _taken.has(b.get_instance_id()):
			return _haul(b, v.site, 9.0)
	if not left.is_empty():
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
