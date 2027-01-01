class_name Workshop
## Поручение «сделай вот это»: любая вещь, одному человеку или всему отряду. Чего не хватает, добывают сами, нет верстака или
## плавильни - сперва ставят. Тяжёлое в одиночку не делают: взявшийся зовёт с собой других, а мало людей - подходит и
## говорит, что не справятся. Готовое приносят в руки, крупное ждёт у склада.
##
## Заказы лежат в Squad.deals: {no, id, n, k - из скольких брёвен, got, work - сделано секунд}. У занятого человека в m.deal
## номер заказа, а в m.was - что он делал раньше.

const LIFT := 42.0  # кг, которые один ещё удержит на весу, пока крепит
const PILE := 110.0  # столько сырья один перекидает за раз
const BASIC: Array[String] = ["log", "stone", "food", "fiber"]
const GAME: Array[String] = ["meat", "hide", "bone", "fat"]
const FIRM: Array[String] = ["anvil", "workbench", "loom", "rack", "quern"]
const HOT := 380  # жарче этого костёр не даст: нужна плавильня
const SMELTER := 28  # камней в плавильне
const LOAD := 5  # ударов работы на одну ношу камня
const NEAR := 26.0  # так далеко от склада верстак ещё свой
const FREE: Array[String] = ["own", "stay", "follow", "stock", "log", "stone", "food", "fiber", "plank", "plant"]


# --- из чего и как


static var _from := {}  # вещь -> [способы]: {how, need, n, at, t}


## Все способы получить вещь. Пусто - люди такого не добудут.
static func ways(id: String) -> Array:
	if _from.has(id):
		return _from[id]
	var out := []
	if id in BASIC or Squad.DIRT.has(id):
		out.append({"how": "gather", "need": {}, "n": 1})
	elif id in GAME:
		out.append({"how": "hunt", "need": {}, "n": 1})
	elif Mine.ORES.has(id):
		out.append({"how": "mine", "need": {}, "n": 1})
	else:
		if Squad.CRAFT.has(id) and not (Squad.CRAFT[id] as Array).is_empty():
			out.append({"how": "make", "need": Squad.CRAFT[id][0], "n": Squad.CRAFT[id][1], "at": "", "t": 5.0})
		elif Squad.MORE.has(id):
			out.append({"how": "make", "need": Squad.MORE[id][0], "n": Squad.MORE[id][1], "at": "", "t": 6.0})
		for r: Dictionary in Recipes.of(id):
			out.append({"how": "make", "need": r.need, "n": r.n, "at": r.at, "t": float(r.t) * 2.5 + 3.0})
		for d: Dictionary in FloraDefs.LIST:
			if (d.get("give", {}) as Dictionary).has(id) and d.t in ["pick", "berry"]:
				out.append({"how": "pick", "need": {}, "n": 1})
				break
		for src: String in Items.all:
			for q: Dictionary in Items.get_def(src).get("heat", []):
				if q.get("to", "") == id and src != id:
					var need := {src: 1}
					if q.has("need"):
						need[q.need] = 1
					need[{true: "charcoal", false: "firewood"}[int(q.at) > HOT]] = 1
					out.append({"how": "heat", "need": need, "n": 1, "at": "smelter" if int(q.at) > HOT else "fire", "t": 9.0, "keep": q.get("need", "")})
		match id:
			"bucket_water":
				out.append({"how": "water", "need": {"bucket": 1}, "n": 1})
			"water_bowl":
				out.append({"how": "water", "need": {"bowl": 1}, "n": 1})
	_from[id] = out
	return out


## Лучший способ: тот, на который уже всё есть, иначе первый, который людям по силам.
static func way(s: Squad, id: String, path: Array = []) -> Dictionary:
	if id in path or path.size() > 9:
		return {}
	var best := {}
	var most := -1.0
	for w: Dictionary in ways(id):
		var here := path + [id]
		var ok := true
		var got := 0.0
		for e: String in w.need:
			if s.reach(e) >= int(w.need[e]):
				got += 1.0
			elif way(s, e, here).is_empty():
				ok = false
				break
		if ok and FIRM.has(w.get("at", "")) and not _bench(s, w.at) and s.reach(w.at) < 1 and way(s, w.at, here).is_empty():
			ok = false
		if not ok:
			continue
		var k := got / maxf(1.0, (w.need as Dictionary).size())
		if k > most:
			most = k
			best = w
	return best


## Чего не достать: этого нет в запасе, и сделать или найти это люди не могут.
static func lacks(s: Squad, id: String, path: Array = []) -> Array[String]:
	var out: Array[String] = []
	if id in path or not way(s, id).is_empty():
		return out
	var all := ways(id)
	if all.is_empty():
		out.append(id)
		return out
	for e: String in all[0].need:
		if s.reach(e) < int(all[0].need[e]):
			for q in lacks(s, e, path + [id]):
				if not q in out:
					out.append(q)
	var at: String = all[0].get("at", "")
	if out.is_empty() and FIRM.has(at) and not at in path:
		out.append_array(lacks(s, at, path + [id]))
	return out


## Сколько нужно людей: по самому тяжёлому, что держат на весу, и по всей куче сырья.
static func hands(id: String, k := 0) -> int:
	match id:
		"keel":
			return clampi(ceili(k * 0.5), 2, 8)
		"mast":
			return clampi(ceili(k * 0.7), 2, 6)
		"rib", "slipway":
			return clampi(ceili(k * 0.45), 2, 5)
		"yard":
			return clampi(ceili(k * 0.5), 1, 4)
	if Oven.built(id):
		return 1 if int(Oven.of(id).stones) < 20 else 2
	var all := 0.0
	for w: Dictionary in ways(id):
		if w.how == "make":
			for e: String in w.need:
				all += Items.weight({"id": e, "n": int(w.need[e])})
			break
	return clampi(maxi(ceili(Items.weight({"id": id, "n": 1}) / LIFT), ceili(all / PILE)), 1, 6)


## Сырьё на одну штуку.
static func need_of(s: Squad, id: String, k := 0) -> Dictionary:
	if Squad.BIG.has(id):
		return {"log": maxi(1, k)}
	if Oven.built(id):
		return {"stone": int(Oven.of(id).stones)}
	return way(s, id).get("need", {})


static func title(o: Dictionary) -> String:
	if Oven.built(o.id):
		return Oven.of(o.id).n
	return Squad.BIG[o.id] if Squad.BIG.has(o.id) else Items.title(o.id)


# --- поручить


## who - кому поручили. Возвращает, что ответили.
static func order(s: Squad, id: String, n: int, who: Array, k := 0) -> Array:
	if who.is_empty():
		return [Lang.t("Поручать некому"), "bad"]
	if not Squad.BIG.has(id) and not Oven.built(id):
		var no := lacks(s, id)
		if way(s, id).is_empty():
			var names: Array[String] = []
			for q in no.slice(0, 4):
				names.append(Lang.low(Items.title(q)))
			return [Lang.t("%s: не из чего. Сами не достанем: %s. Принеси - сделаем") % [Items.title(id), ", ".join(names)], "bad"]
	if _at_sea(s) and FIRM.has(way(s, id).get("at", "")) or _at_sea(s) and way(s, id).get("at", "") in ["smelter", "fire"]:
		return [Lang.t("На судне такого не сделать: сойдём на берег"), "bad"]
	var o := {"no": 1 + s.deals.reduce(func(m: int, q: Dictionary) -> int: return maxi(m, int(q.no)), 0), "id": id, "n": n, "k": k, "got": 0, "work": 0.0}
	s.deals.append(o)
	if not _at_sea(s) and (s.depot == Vector3.INF or s.camp.is_empty() and s.depot.distance_to(G.player.global_position) > 60.0):
		s.depot = s.spot(2.5)
	for m: Dictionary in who:
		enlist(s, m, o)
	s.agenda.told("craft", who, who.size() < s.mates.size())
	var need := hands(id, k)
	var name: String = who[0].name if who.size() == 1 else s.word()
	if need > s.mates.size():
		return [Lang.t("%s: иду смотреть, хватит ли нас") % name, "ok"]
	if need > who.size():
		return [Lang.t("%s: сделаю, но возьму с собой ещё %d") % [name, need - who.size()], "ok"]
	return [Lang.t("%s: сделаем. %s") % [name, title(o)] if who.size() > 1 else Lang.t("%s: сделаю. %s") % [name, title(o)], "ok"]


static func enlist(s: Squad, m: Dictionary, o: Dictionary) -> void:
	if not m.has("deal"):
		m.was = m.job
	m.deal = int(o.no)
	m.job = "craft"
	var q := s.person(m)
	if q and not s._aboard(q):
		s._free(q)


static func leave(s: Squad, m: Dictionary) -> void:
	var was: String = m.get("was", "own")
	m.erase("deal")
	m.erase("was")
	if m.job != "craft":
		return
	m.job = was if was != "craft" else "own"
	m.post = G.arr(s.depot if s.depot != Vector3.INF else G.player.global_position)


static func deal(s: Squad, m: Dictionary) -> Dictionary:
	for o: Dictionary in s.deals:
		if int(o.no) == int(m.get("deal", 0)):
			return o
	return {}


static func team(s: Squad, o: Dictionary) -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return m.job == "craft" and int(m.get("deal", 0)) == int(o.no))


static func close(s: Squad, o: Dictionary) -> void:
	for m: Dictionary in s.mates:
		if int(m.get("deal", 0)) == int(o.no):
			leave(s, m)
	s.deals = s.deals.filter(func(q: Dictionary) -> bool: return int(q.no) != int(o.no))


static func note(s: Squad, m: Dictionary) -> String:
	var o := deal(s, m)
	return Lang.t("делает: %s") % Lang.low(title(o)) if not o.is_empty() else ""


# --- работа


static func _at_sea(s: Squad) -> bool:
	return s.sea and not s.ashore and is_instance_valid(s.vessel)


## На борту мастерят из запаса судна, не сходя с вахты: добывать там негде.
static func tick(s: Squad) -> void:
	if not _at_sea(s):
		return
	for o: Dictionary in s.deals.duplicate():
		var men := team(s, o)
		if men.is_empty():
			close(s, o)
			continue
		var need := hands(o.id, int(o.k))
		if men.size() < need and s.mates.size() < need:
			G.say(Lang.t("%s: %s не вывезем. Тут нужно %d %s, а нас %d. Найми ещё - сделаем") % [men[0].name, Lang.low(title(o)), need, G.plural(need, Lang.t("человек"), Lang.t("человека"), Lang.t("человек")), s.mates.size()], "bad")
			close(s, o)
			continue
		var raw := need_of(s, o.id, int(o.k))
		var miss: Array = raw.keys().filter(func(e: String) -> bool: return s.count(e) < int(raw[e]))
		if not miss.is_empty():
			# Простую заготовку сделают тут же, если есть из чего.
			var w := way(s, miss[0])
			if w.get("how", "") == "make" and str(w.get("at", "")) == "" and s.spend(w.need):
				s.add(miss[0], int(w.n))
				continue
			G.say(Lang.t("%s: на борту нет: %s. Сойдём на берег - добудем") % [men[0].name, ", ".join(miss.map(func(e: String) -> String: return Lang.low(Items.title(e))))], "bad")
			close(s, o)
			continue
		o.work = float(o.work) + minf(men.size(), need) / float(need)
		if float(o.work) >= span(o, way(s, o.id)):
			var q := s.person(men[0])
			if q:
				_done(s, q, o, q.global_position)


static func work(s: Squad, q: Person) -> Array:
	var m := (q.brain as Mate).m
	var o := deal(s, m)
	if o.is_empty():
		leave(s, m)
		return []
	var men := team(s, o)
	var need := hands(o.id, int(o.k))
	if men.size() < need:
		if is_same(men[0], m):
			return _call(s, q, o, men, need)
		return []
	# Чего не хватает на следующую штуку: каждый берётся за своё.
	var todo := _todo(s, o)
	if not todo.is_empty():
		var step := _fetch(s, q, o, todo)
		if not step.is_empty():
			o.erase("stuck")
			return step
		return _stuck(s, q, o, todo)
	return _assemble(s, q, o, men, need)


## Одному не поднять: зовёт свободных. Не хватает и вместе с ними - идёт сказать.
static func _call(s: Squad, q: Person, o: Dictionary, men: Array, need: int) -> Array:
	var free := s.mates.filter(func(m: Dictionary) -> bool: return (m.job in FREE or s.agenda.lends(m)) and not m.get("away", false) and not m.get("out", false) and not m.get("watch", false) and s.person(m) != null)
	free.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return s.person(a).global_position.distance_squared_to(q.global_position) < s.person(b).global_position.distance_squared_to(q.global_position))
	var miss := need - men.size()
	if free.size() >= miss:
		var to: Array = free.slice(0, miss)
		var mate := s.person(to[0])
		var names: Array = to.map(func(m: Dictionary) -> String: return str(m.name))
		return [{"go": mate.global_position, "r": 2.4, "do": "talk", "t": 1.6, "face": mate.global_position, "carry": "", "fn": func() -> void:
			for m: Dictionary in to:
				if m.job in FREE or s.agenda.lends(m):
					enlist(s, m, o)
			G.say(Lang.t("%s: одному не поднять, беру с собой: %s") % [q.pname, ", ".join(names)], "ok")}]
	var me := G.player.global_position
	return [{"go": me, "r": 2.6, "do": "talk", "t": 1.0, "face": me, "carry": "", "wait": 30.0, "fn": func() -> void:
		var have := s.mates.size()
		G.say(Lang.t("%s: %s не вывезем. Тут нужно %d %s, а нас %d. Найми ещё - сделаем") % [q.pname, Lang.low(title(o)), need, G.plural(need, Lang.t("человек"), Lang.t("человека"), Lang.t("человек")), have] if have < need else Lang.t("%s: %s не вывезем, остальные заняты. Нужно %d %s") % [q.pname, Lang.low(title(o)), need, G.plural(need, Lang.t("человек"), Lang.t("человека"), Lang.t("человек"))], "bad")
		close(s, o)}]


## Что нужно добыть или сделать прямо сейчас, самое глубокое по цепочке. Пусто - всё на месте.
static func _todo(s: Squad, o: Dictionary) -> Array:
	var out := []
	var need := need_of(s, o.id, int(o.k))
	for e: String in need:
		_dig(s, e, int(need[e]), out, [o.id])
	if not Squad.BIG.has(o.id) and not Oven.built(o.id):
		_place(s, str(way(s, o.id).get("at", "")), out, [o.id])
	return out


static func _dig(s: Squad, id: String, n: int, out: Array, path: Array) -> void:
	if s.count(id) >= n or path.size() > 10 or id in path:
		return
	if s.reach(id) >= n:
		out.append({"id": id, "how": "aboard", "want": n - s.count(id)})
		return
	var w := way(s, id, path)
	if w.is_empty():
		out.append({"id": id, "n": n, "how": "none"})
		return
	var was := out.size()
	for e: String in w.need:
		_dig(s, e, int(w.need[e]), out, path + [id])
	_place(s, str(w.get("at", "")), out, path + [id])
	if out.size() == was:
		var c := w.duplicate()
		c.id = id
		c.want = n - s.count(id)
		out.append(c)


## Верстак, наковальня, станок, плавильня: нет рядом - сперва ставят.
static func _place(s: Squad, at: String, out: Array, path: Array) -> void:
	if at == "smelter":
		if _fire(s, true) == null:
			var was := out.size()
			_dig(s, "stone", SMELTER, out, path)
			if out.size() == was:
				out.append({"id": "smelter", "how": "build", "need": {"stone": SMELTER}})
	elif at in FIRM and not _bench(s, at):
		var was := out.size()
		_dig(s, at, 1, out, path)
		if out.size() == was:
			out.append({"id": at, "how": "set", "need": {}})


static func _bench(s: Squad, at: String) -> Build.Piece:
	if s.depot == Vector3.INF:
		return null
	for id in G.build.structure.near(s.depot, NEAR):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.fix == at:
			return p
	return null


static func _fire(s: Squad, hot: bool) -> Fire:
	var best: Fire = null
	for f in G.fires.list:
		if f.global_position.distance_to(s.depot) < NEAR and (f.kind == "oven_smelt" if hot else not f.boxed()) and (best == null or f.global_position.distance_to(s.depot) < best.global_position.distance_to(s.depot)):
			best = f
	return best


## Взяться за одно из дел. Добывать можно вместе, а делать одну и ту же заготовку - кому-то одному.
static func _fetch(s: Squad, q: Person, o: Dictionary, todo: Array) -> Array:
	var busy: Dictionary = o.get_or_add("busy", {})
	for w: Dictionary in todo:
		var id: String = w.id
		var steps := []
		match str(w.how):
			"gather":
				return s._craft(q, id)
			"hunt":
				return s._hunt(q)
			"pick":
				return _herbs(s, q, id)
			"mine":
				if s.mine.is_empty():
					Mine.dig_for(s, id, maxi(4, int(w.want) + 2))
				return Mine.work(s, q)
			"aboard":
				var got := Stowage.draw(s, q, id, int(w.want))
				if got.is_empty():
					continue
				return got
			"none":
				continue
		if float(busy.get(id, 0.0)) > G.sky.time:
			continue
		match str(w.how):
			"water":
				steps = _water(s, q, w)
			"heat":
				steps = _heat(s, q, w)
			"make":
				steps = _make(s, q, w)
			"set":
				steps = _install(s, id)
			"build":
				steps = _smelter(s)
		if steps.is_empty():
			continue
		busy[id] = G.sky.time + 0.08
		var last: Dictionary = steps[-1]
		var fn: Callable = last.fn
		last.fn = func() -> void:
			busy.erase(id)
			fn.call()
		var undo: Callable = steps[0].get("undo", Callable())
		for st: Dictionary in steps:
			st.undo = func() -> void:
				busy.erase(id)
				if undo.is_valid():
					undo.call()
		return steps
	return []


## Не нашли поблизости: через минуту поисков скажут чего.
static func _stuck(s: Squad, q: Person, o: Dictionary, todo: Array) -> Array:
	if todo.all(func(w: Dictionary) -> bool: return float((o.get("busy", {}) as Dictionary).get(w.id, 0.0)) > G.sky.time):
		return []  # всё уже кто-то делает
	if s.mine.has("seek"):
		return []
	if not o.has("stuck"):
		o.stuck = G.sky.time
	elif G.sky.time - float(o.stuck) > 0.12 and not o.get("told", false):
		o.told = true
		var names: Array[String] = []
		for w: Dictionary in todo.slice(0, 3):
			names.append(Lang.low(Items.title(w.id)) if Items.has(w.id) else str(w.id))
		G.say(Lang.t("%s: для «%s» не нашли поблизости: %s. Принеси или отведи нас туда, где это есть") % [q.pname, Lang.low(title(o)), ", ".join(names)], "bad")
	return []


static func _make(s: Squad, q: Person, w: Dictionary) -> Array:
	var b := _bench(s, str(w.get("at", ""))) if str(w.get("at", "")) in FIRM else null
	var at := _stand(b, q) if b else s._by_depot(q)
	var face := b.xf.origin if b else s.depot
	var wood: bool = (w.need as Dictionary).has("log")
	return [{"go": at, "r": 1.4, "do": "forge" if w.get("at", "") == "anvil" else "saw" if wood else "build", "t": float(w.t), "face": face, "carry": "", "fn": func() -> void:
		if s.spend(w.need):
			s.add(w.id, int(w.n))
			if wood:
				Fx.burst(face + Vector3(0, 0.8, 0), Color("e3b878"), 10, 1.0)}]


static func _stand(b: Build.Piece, q: Person) -> Vector3:
	var z := (b.xf.basis.z * Vector3(1, 0, 1)).normalized()
	if (q.global_position - b.xf.origin).dot(z) < 0.0:
		z = -z
	var p := b.xf.origin + z * (b.size.z * 0.5 + 0.55)
	p.y = G.world.top(p.x, p.z)
	return p


static func _heat(s: Squad, q: Person, w: Dictionary) -> Array:
	var hot: bool = w.at == "smelter"
	var f := _fire(s, hot)
	if f == null:
		var p := Kitchen.spare(s.depot)
		if p == Vector3.INF:
			return []
		return [{"go": p, "r": 1.5, "do": "build", "t": 4.0, "face": p, "carry": "", "fn": func() -> void:
			var n := G.fires.make(p + Vector3(0, 0.02, 0), "campfire")
			n.folk = true
			n.fuel = 260.0
			n.rebuild()
			n.ignite()}]
	var c := f.global_position
	var at := c - f.global_basis.z * (Oven.of(f.kind).body as Vector3).z * 0.5 - f.global_basis.z * 0.7 if f.boxed() else c + (q.global_position - c).normalized() * 1.0
	return [{"go": at, "r": 0.9, "do": "cook", "t": float(w.t), "face": c, "carry": "", "each": func() -> bool:
			if is_instance_valid(f):
				f.fuel = maxf(f.fuel, 40.0)
				if not f.lit:
					f.ignite()
			return false, "fn": func() -> void:
			if s.spend(w.need):
				s.add(w.id, int(w.n))
				if w.keep != "":
					s.add(w.keep, 1)}]


static func _water(s: Squad, q: Person, w: Dictionary) -> Array:
	for r in range(2, 60, 2):
		for i in 12:
			var a := i * TAU / 12.0 + r
			var p := s.depot + Vector3(cos(a), 0, sin(a)) * r
			var l := G.world.water_level(p.x, p.z)
			if l > -900.0 and l - G.world.top(p.x, p.z) < 0.6:
				p.y = l
				return [{"go": p, "r": 1.6, "do": "lift", "t": 2.0, "face": p, "carry": "", "fn": Callable()}, s._put_step(q, w.id, 0, "")] .map(func(st: Dictionary) -> Dictionary:
					if st.do == "drop":
						st.fn = func() -> void:
							if s.spend(w.need):
								s.add(w.id, 1)
					return st)
	return []


## Травы, лён, ракушки - всё, что растёт и лежит вокруг.
static func _herbs(s: Squad, q: Person, id: String) -> Array:
	var it := s._near(q, func(d: Dictionary, i: Dictionary) -> bool: return (d.t == "pick" or d.t == "berry" and G.flora.has_berries(i)) and (d.get("give", {}) as Dictionary).has(id), 85.0)
	if it.is_empty():
		return []
	s._taken[it.id] = true
	return [{"go": it.p, "r": 1.0, "do": "lift", "t": 1.2, "face": it.p, "carry": "", "undo": func() -> void: s._taken.erase(it.id), "fn": func() -> void:
		s._taken.erase(it.id)
		var d: Dictionary = FloraDefs.LIST[it.k]
		for g: String in d.give:
			s.add(g, int(d.give[g]))
		if d.t == "berry":
			G.flora.gone["b" + str(it.id)] = G.sky.day() + 3
			G.flora.rebuild_at(it.p)
		else:
			G.flora.remove(it, d.get("grow", 4))}]


static func _install(s: Squad, id: String) -> Array:
	var size: Vector3 = Items.get_def(id).part.size
	var xf := _spot(s, Vector2(size.x, size.z + 1.2))
	if xf.origin == Vector3.INF:
		return []
	# Берут готовую из запаса, несут к месту и ставят.
	return [{"go": s.depot, "r": 2.2, "do": "lift", "t": 1.4, "face": s.depot, "carry": "", "fn": Callable()},
		{"go": xf.origin + xf.basis.z * 1.2, "r": 1.4, "do": "drop", "t": 1.2, "face": xf.origin, "carry": id, "fn": func() -> void:
		if s.spend({id: 1}):
			G.build.add(id, xf.translated(Vector3(0, size.y * 0.5, 0)), size, {}, true)
			G.snd.at("place_wood2", xf.origin)}]


static func _smelter(s: Squad) -> Array:
	var xf := _spot(s, Vector2(2.2, 2.8))
	if xf.origin == Vector3.INF:
		return []
	var key := "smelt %d" % s.get_instance_id()
	var put := [0]
	var out := []
	for i in 3:
		# Камень носят от кучи: принёс, уложил, пошёл за следующим.
		out.append(_grab(s, Rising.done.bind(key)))
		out.append({"go": xf.origin - xf.basis.z * 1.5, "r": 1.4, "do": "build", "t": 14.0, "face": xf.origin, "carry": "stone", "undo": Rising.done.bind(key), "each": func() -> bool:
			put[0] += 1
			Rising.at(key, xf, "stone", Oven.of("oven_smelt").body, put[0] / (3.0 * LOAD))
			return put[0] % LOAD == 0, "fn": Callable()})
	out[-1].fn = func() -> void:
		Rising.done(key)
		if s.spend({"stone": SMELTER}):
			var f := G.fires.make(xf.origin + Vector3(0, 0.02, 0), "oven_smelt", xf.basis.get_euler().y)
			f.folk = true
			G.snd.at("place_stone", xf.origin)
	return out


## Взять ношу камня из кучи у склада.
static func _grab(s: Squad, undo := Callable()) -> Dictionary:
	var out := {"go": s.depot, "r": 2.2, "do": "lift", "t": 1.2, "face": s.depot, "carry": "", "fn": Callable()}
	if undo.is_valid():
		out.undo = undo
	return out


## Свободное ровное место у склада.
static func _spot(s: Squad, f: Vector2) -> Transform3D:
	var home := s._heap as Stash if is_instance_valid(s._heap) else null
	if home == null or home._at == Vector3.INF:
		return Transform3D(Basis.IDENTITY, s.depot + Vector3(3.0, 0, 3.0))
	for ring in range(3, 12):
		for k in 12:
			var a := k * TAU / 12.0 + ring
			var xf := Stash._seat(s.depot + Vector3(cos(a), 0, sin(a)) * (ring * 0.9), f)
			if home._free(xf, f):
				return Transform3D(Basis.IDENTITY, xf.origin)
	return Transform3D(Basis.IDENTITY, Vector3.INF)


## Всё готово: собираются вокруг и делают вместе. Работа идёт, только пока все на месте.
static func _assemble(s: Squad, q: Person, o: Dictionary, men: Array, need: int) -> Array:
	var i := maxi(0, men.find((q.brain as Mate).m))
	if i >= need and need > 0:
		return []  # лишние не толкаются
	var w := way(s, o.id) if not Squad.BIG.has(o.id) and not Oven.built(o.id) else {}
	var b := _bench(s, str(w.get("at", ""))) if str(w.get("at", "")) in FIRM else null
	if not o.has("spot") or b != null:
		var free := _spot(s, Vector2(3.0, 2.6) if need > 1 else Vector2(1.6, 1.6)).origin
		o.spot = G.arr(b.xf.origin if b else free if free != Vector3.INF else s.depot)
	var c := G.vec(o.spot)
	var a := i * TAU / maxi(need, 1) + 0.6
	var at := _stand(b, q) if b and need == 1 else c + Vector3(cos(a), 0, sin(a)) * (1.0 if need == 1 else 1.7)
	at.y = G.world.top(at.x, at.z)
	var long := span(o, w)
	var unit := int(o.got)
	var me := (q.brain as Mate).m
	var here: Dictionary = o.get_or_add("here", {})
	if Oven.built(o.id):
		# Каменщик кладёт то, что сам принёс; вдвоём носят и кладут каждый своё.
		var laid := [0]
		return [_grab(s), {"go": at, "r": 1.1, "do": "build", "t": 14.0, "face": c, "carry": "stone", "each": func() -> bool:
			if int(o.got) != unit or not s.deals.any(func(x: Dictionary) -> bool: return is_same(x, o)):
				return true
			laid[0] += 1
			o.work = float(o.work) + 1.15 / float(need) * Squad.zeal(me)
			_show(s, o, c, float(o.work) / long)
			if float(o.work) < long:
				return laid[0] >= LOAD
			_done(s, q, o, c)
			return true, "fn": Callable()}]
	return [{"go": at, "r": 1.1, "do": "forge" if w.get("at", "") == "anvil" else "build", "t": 240.0, "face": c, "carry": "", "undo": func() -> void: here.erase(me.name), "each": func() -> bool:
		if int(o.got) != unit or not s.deals.any(func(x: Dictionary) -> bool: return is_same(x, o)):
			return true
		here[me.name] = Time.get_ticks_msec()
		var on := here.values().filter(func(t: int) -> bool: return Time.get_ticks_msec() - t < 2600).size()
		if on < need:
			return false
		o.work = float(o.work) + 1.15 / float(need) * Squad.zeal(me)
		_show(s, o, c, float(o.work) / long)
		if float(o.work) < long:
			return false
		_done(s, q, o, c)
		return true, "fn": func() -> void: here.erase(me.name)}]


static func _key(o: Dictionary) -> String:
	return "deal %s" % str(o.no)


## Крупное видно с первых ударов: бревно на подкладках, кладка печи или рама верстака.
static func _show(s: Squad, o: Dictionary, c: Vector3, k: float) -> void:
	var live := func() -> bool: return s.deals.any(func(x: Dictionary) -> bool: return is_same(x, o))
	if Oven.built(o.id):
		Rising.at(_key(o), Transform3D(Basis.IDENTITY, c), "stone", Oven.of(o.id).body, k, live)
	elif Squad.BIG.has(o.id):
		Rising.at(_key(o), Transform3D(Basis(Vector3.UP, 0.3), c), "log", Vector3(Squad.big_len(o.id, int(o.k)), 0.34, 0.34), k, live)
	elif _joinery(o.id) and not str(way(s, o.id).get("at", "")) in FIRM:
		var size: Vector3 = Items.get_def(o.id).part.size
		var p := Vector3(c.x, G.world.top(c.x, c.z), c.z)
		Rising.at(_key(o), Transform3D(Basis(Vector3.UP, 0.3), p), "frame", size, k, live)


## Крупная мебель из досок и бруса: её собирают на земле, на виду.
static func _joinery(id: String) -> bool:
	var d := Items.get_def(id)
	if not d.has("part") or not d.part.get("size") is Vector3 or Items.weight({"id": id, "n": 1}) <= 12.0:
		return false
	var size: Vector3 = d.part.size
	return size.x > 0.6 and size.y > 0.4 and size.y < 2.2 and ways(id).any(func(w: Dictionary) -> bool: return w.how == "make" and (w.need.has("plank") or w.need.has("log") or w.need.has("beam")))


## Сколько секунд общей работы на одну штуку.
static func span(o: Dictionary, w: Dictionary) -> float:
	if Squad.BIG.has(o.id):
		return 8.0 + int(o.k) * 2.5
	if Oven.built(o.id):
		return 10.0 + int(Oven.of(o.id).stones) * 0.4
	return clampf(float(w.get("t", 6.0)), 5.0, 40.0)


static func _done(s: Squad, q: Person, o: Dictionary, c: Vector3) -> void:
	var need := need_of(s, o.id, int(o.k))
	o.work = 0.0
	if not s.spend(need):
		return
	var n := 1
	if Squad.BIG.has(o.id):
		var st := {"id": o.id, "n": 1}
		match str(o.id):
			"keel":
				st.l = Yard.keel_len(int(o.k))
			"rib":
				st.k = int(o.k)
			"mast":
				st.l = Yard.mast_len(int(o.k))
			"yard":
				st.l = 2.6 + int(o.k) * 1.4
		_down(st, c, int(o.got))
	elif Oven.built(o.id):
		var f := G.fires.make(c + Vector3(0, 0.02, 0), o.id, 0.0)
		f.folk = false
	else:
		n = int(way(s, o.id).get("n", 1))
		o.stock = int(o.get("stock", 0)) + n
	Rising.done(_key(o))
	G.snd.at("place_stone" if Oven.built(o.id) else "place_wood", c)
	o.got = int(o.got) + 1
	o.erase("spot")
	if int(o.got) < int(o.n):
		return
	_give(s, q, o, c)


## Отдать заказчику: лёгкое в руки, материал в запас, крупное ставят рядом.
static func _give(s: Squad, q: Person, o: Dictionary, c: Vector3) -> void:
	var n := int(o.get("stock", 0))
	var name := title(o) + (" ×%d" % n if n > 1 else "")
	close(s, o)
	if n == 0:
		G.say(Lang.t("%s: %s, готово. Стоит у склада") % [q.pname, Lang.low(name)], "ok")
		return
	var d := Items.get_def(o.id)
	if d.get("c", "") in ["raw", "food"] or d.has("part") and int(d.get("st", 1)) > 1:
		s.add(o.id, n)
		G.say(Lang.t("%s: %s, готово. Сложили в запас") % [q.pname, Lang.low(name)], "ok")
		return
	var st := {"id": o.id, "n": n}
	if Items.weight(st) > LIFT or q.global_position.distance_to(G.player.global_position) > 140.0:
		for i in n:
			_down({"id": o.id, "n": 1}, c, i)
		G.say(Lang.t("%s: %s, готово. Стоит у склада") % [q.pname, Lang.low(name)], "ok")
		return
	var m := (q.brain as Mate).m
	G.say(Lang.t("%s: %s, готово. Несу") % [q.pname, Lang.low(name)], "ok")
	s.gifts.append({"st": st, "who": m.name})


## Готовое донести до игрока: он за это время мог уйти, поэтому идут за ним.
static func bring(s: Squad, q: Person) -> Array:
	var m := (q.brain as Mate).m
	for g: Dictionary in s.gifts:
		if g.who != m.name:
			continue
		var me := G.player.global_position
		var close_ := q.global_position.distance_to(me) < 4.0
		return [{"gift": true, "go": me, "r": 2.4, "do": "drop", "t": 0.6, "face": me, "carry": "", "wait": 40.0, "fn": func() -> void:
			if q.global_position.distance_to(G.player.global_position) > 4.5 and not close_:
				return  # отошёл: догонит
			s.gifts.erase(g)
			G.player.bag.gain(g.st, q.global_position + Vector3(0, 0.8, 0))
			G.say(Lang.t("%s: вот, держи - %s") % [q.pname, Lang.low(Items.title(g.st.id))], "ok")}]
	return []


static func _down(st: Dictionary, c: Vector3, i: int) -> void:
	var p := c + Vector3(1.1 * (i % 4), 0.0, 1.1 * (i / 4))
	p.y = G.world.top(p.x, p.z) + G.loose.size_of(st).y * 0.5 + 0.1
	G.loose.spawn(st, Transform3D(Basis(Vector3.UP, 0.3), p), Vector3.ZERO)


## Всё, что можно поручить: [вещь, раздел].
static func catalog() -> Array:
	var out := []
	var seen := {}
	for id: String in Squad.BIG:
		out.append([id, "ship"])
		seen[id] = true
	for d in Oven.LIST:
		if Oven.built(d.id):
			out.append([d.id, "build"])
	for r: Dictionary in Recipes.list:
		if not seen.has(r.out):
			seen[r.out] = true
			var c: String = Items.get_def(r.out).get("c", "raw")
			out.append([r.out, "gear" if c == "wear" else c])
	for src: String in Items.all:
		for q: Dictionary in Items.get_def(src).get("heat", []):
			var id: String = q.get("to", "")
			if id != "" and not seen.has(id) and not id in ["ash", "meat_burnt"]:
				seen[id] = true
				out.append([id, Items.get_def(id).get("c", "raw")])
	return out
