class_name Kitchen
## Готовка жителей и отряда. Берут любой огонь поблизости: потухший разжигают, голому костру ставят вертел, накопившуюся золу
## выгребают. Новый костёр разводят, только когда старых не хватает на всех и в две закладки, и не впритирку к ним.
## Еда жарится на том же огне и по тем же правилам, что у игрока. Отстряпал - огонь гасят, если он больше никому не нужен.

const GOOD: Array[String] = ["hearth", "campfire", "pile", "stove", "oven_range", "oven_big", "oven_small"]
const HOURS: Array = [[6.2, 7.6], [11.2, 13.0], [17.2, 19.4]]
const BATCH := 2  # столько закладок успевают за один приём пищи
const GAP := 3.5  # от другого огня, шалаша и лежанки
const CLEAR := 2.0  # от построек и вещей
const HEAT := 150.0  # дров на одну готовку, секунд
const FUEL: Array[String] = ["firewood", "stick", "log", "plank"]
const FULL_ASH := 2  # больше - уже гора: сперва выгребают
const COMPANY := 12.0  # игрок ближе - огонь ещё его
const WARM := 5.0  # а свой греется, только если сел у самого огня: сторож в десяти шагах его не держит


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


# --- какой огонь занять


## Все огни, на которых здесь можно готовить. mine - чей огонь годится.
static func fires(home: Vector3, reach: float, mine: Callable) -> Array[Fire]:
	var out: Array[Fire] = []
	for f in G.fires.list:
		if f.kind in GOOD and f.host == null and not f.is_queued_for_deletion() and f.global_position.distance_to(home) < reach and mine.call(f):
			out.append(f)
	return out


## Сколько кусков войдёт, когда повар поставит вертел.
static func size(f: Fire) -> int:
	return maxi(6, f.capacity()) if _bare(f) else f.capacity()


## Открытый огонь, на котором ещё ничего не стоит.
static func _bare(f: Fire) -> bool:
	return not f.boxed() and f.on == ""


## Кто сейчас готовит на этом огне: [[повар, кусков], ...].
static func _at(f: Fire) -> Array:
	var out := []
	for e: Array in f.get_meta("cooks", []):
		var q := instance_from_id(int(e[0])) as Person
		# Занят чем угодно другим - у этого огня его уже нет.
		if q != null and not q.is_queued_for_deletion() and not q.dead and q._steps.any(func(s: Dictionary) -> bool: return s.get("do", "") in ["cook", "cut", "rake"]):
			out.append(e)
	return out


## Сколько места осталось. Чужую еду и туши не трогают, а брошенное прежним поваром снимают.
static func room(f: Fire) -> int:
	if f.slots.any(func(s: Dictionary) -> bool: return s.st.has("kind")) or f.on == "tripod" and f.pot.get("water", false):
		return 0
	var now := _at(f)
	var n := size(f)
	for e: Array in now:
		n -= int(e[1])
	for i in range(f.slots.size() - 1, -1, -1):
		if not f.slots[i].has("who"):
			n -= 1
		elif now.is_empty():
			f.take(i)
	return n


static func pick(all: Array[Fire], home: Vector3) -> Fire:
	var best: Fire = null
	var bs := 1e9
	for f in all:
		if room(f) < 1:
			continue
		# Горящий и с вертелом лучше, но не за тридевять земель.
		var s := f.global_position.distance_to(home) + (0.0 if f.lit else 3.0) + (4.0 if _bare(f) else 0.0)
		if s < bs:
			bs = s
			best = f
	return best


static var _soon: Array = []  # места, где уже идут разводить: [где, до каких пор ждать]


static func _planned(home: Vector3, reach: float) -> int:
	_soon = _soon.filter(func(e: Array) -> bool: return int(e[1]) > Time.get_ticks_msec())
	return _soon.filter(func(e: Array) -> bool: return (e[0] as Vector3).distance_to(home) < reach).size()


static func _forget(p: Vector3) -> void:
	_soon = _soon.filter(func(e: Array) -> bool: return (e[0] as Vector3).distance_to(p) > 0.1)


## Хватает ли этих огней на столько ртов. soon - сколько костров сейчас разводят.
static func enough(all: Array[Fire], eaters: int, soon := 0) -> bool:
	var n := soon * 6 * BATCH
	for f in all:
		n += size(f) * BATCH
		if not f.slots.is_empty() and f.slots[0].st.has("kind"):
			n += int(f.slots[0].st.get("meat", 1)) - size(f)  # вертел занят тушей: одна закладка, зато большая
	return n >= eaters


## Где развести ещё один костёр: ровно, сухо и не впритирку ни к чему.
static func spare(home: Vector3) -> Vector3:
	for i in 60:
		var a := i * 2.4
		var p := home + Vector3(cos(a), 0, sin(a)) * (3.8 + i * 0.18)
		p.y = G.world.top(p.x, p.z)
		if clear(p):
			return p
	return Vector3.INF


static func clear(p: Vector3) -> bool:
	if G.world.water_level(p.x, p.z) > -900.0 or absf(p.y - G.world.top(p.x + 0.8, p.z)) + absf(p.y - G.world.top(p.x, p.z + 0.8)) > 0.5:
		return false
	if G.fires.list.any(func(f: Fire) -> bool: return f.global_position.distance_to(p) < GAP):
		return false
	if _soon.any(func(e: Array) -> bool: return (e[0] as Vector3).distance_to(p) < GAP):
		return false
	if not G.build.structure.near(p + Vector3(0, 0.5, 0), CLEAR).is_empty():
		return false
	for id in G.build.structure.near(p + Vector3(0, 0.5, 0), GAP):
		var q: Build.Piece = G.build.parts.get(id)
		if q and (q.data.has("tent") or q.data.has("trek") or q.fix in ["bed", "sling"] or q.item in ["bough", "bough_fir"]):
			return false
	for n: Node in G.loose.get_children():
		if n is LooseItem and (n as LooseItem).global_position.distance_to(p) < CLEAR and Items.weight((n as LooseItem).st) > 1.5:
			return false
	return G.flora.pick_near(p + Vector3(0, 0.4, 0), 1.6).is_empty()


# --- готовка


## Шаги повара. raw - что и сколько жарить, fn получает, сколько готово. В o: eaters - сколько ртов кормят; squad - чей запас
## идёт на дрова и вертел; put и back - взять сырое и вернуть его, если готовку бросили; stir - не жарить, а помешивать варево.
static func cook(q: Person, home: Vector3, reach: float, raw: String, n: int, mine: Callable, fn: Callable, o := {}) -> Array:
	var s: Squad = o.get("squad")
	var all := fires(home, reach, mine)
	var f := pick(all, home)
	var own := f == null
	var p := Vector3.INF
	if own:
		if enough(all, int(o.get("eaters", 1)), _planned(home, reach)):
			return []  # мощностей хватает, просто заняты: подождут
		p = spare(home)
		if p == Vector3.INF:
			return []
		_soon.append([p, Time.get_ticks_msec() + 60000])
	else:
		p = f.global_position
		n = mini(n, room(f))
	# Замыкания держат огонь через словарь: сам он может исчезнуть раньше, чем до него дойдут.
	var box := {"f": f, "n": 0}
	var me := q.get_instance_id()
	var off := func() -> void:
		var it: Variant = box.f
		if not is_instance_valid(it):
			return
		var left := _at(it).filter(func(e: Array) -> bool: return int(e[0]) != me)
		(it as Fire).set_meta("cooks", left)
		if left.is_empty():
			(it as Fire).remove_meta("cook")
	var undo := func() -> void:
		off.call()
		var it: Variant = box.f
		if not is_instance_valid(it):
			return
		var got := _off_fire(it, q.pname)
		if got > 0 and o.has("back"):
			(o.back as Callable).call(got)
		_leave(it, q, s, own)  # бросил готовку - зальёт первый, кто свободен
	var steps := []
	if own:
		steps.append(_raise(p, box, s, me, n))
	else:
		_keep(f, me, n)
		if f.ash >= FULL_ASH and not f.lit and f.coals <= 0.0:
			steps.append(rake(q, f, s, undo))
	var front: bool = not own and f.boxed()
	steps.append({"go": _stand(p, f, q, front), "r": 0.7 if front else 0.8, "do": "cook", "t": 2.0, "face": p, "carry": "", "undo": undo, "fn": func() -> void:
		var it := box.f as Fire if is_instance_valid(box.f) else null
		if it == null or not _light(it, s, n):
			q._drop_steps()
			return
		if o.get("stir", false):
			return
		for i in n:
			if it.slots.size() < it.capacity() and it.put({"id": raw, "n": 1}):
				it.slots[-1].who = q.pname
				box.n = int(box.n) + 1
		if int(box.n) > 0 and o.has("put"):
			(o.put as Callable).call(int(box.n))})
	steps.append({"go": Vector3.INF, "r": 1.6, "do": "cook", "t": 9.0 if o.get("stir", false) else 75.0, "face": p, "carry": "", "undo": undo, "each": func() -> bool:
			return not is_instance_valid(box.f) or not o.get("stir", false) and (box.f as Fire).slots.all(func(e: Dictionary) -> bool: return e.get("who", "") != q.pname or e.st.id != raw),
		"fn": func() -> void:
			if not is_instance_valid(box.f):
				return
			var it := box.f as Fire
			var got := _off_fire(it, q.pname) if not o.get("stir", false) else 1
			off.call()
			if got > 0:
				fn.call(got)
			if own and s == null or not needed(it, q, s):
				q._steps.append_array(finish(q, it, s, own))
			else:
				_leave(it, q, s)})  # у огня ещё греются или готовят: зальют, когда разойдутся, см. embers
	return steps


## Развести свой костёр с вертелом.
static func _raise(p: Vector3, box: Dictionary, s: Squad, me: int, n: int) -> Dictionary:
	return {"go": p, "r": 1.5, "do": "rake", "t": 4.0, "face": p, "carry": "", "undo": func() -> void: _forget(p), "fn": func() -> void:
		_forget(p)
		var it := G.fires.make(p + Vector3(0, 0.02, 0), "campfire")
		it.folk = s == null
		it.camp = s != null
		it.on = "spit"
		it.rebuild()
		_keep(it, me, n)
		box.f = it
		G.snd.at("place_wood", p, -8.0)}


static func _keep(f: Fire, who: int, n: int) -> void:
	var all := _at(f).filter(func(e: Array) -> bool: return int(e[0]) != who)
	all.append([who, n])
	f.set_meta("cooks", all)
	f.set_meta("cook", who)


## Снять с огня то, что клал этот повар.
static func _off_fire(f: Fire, who: String) -> int:
	var got := 0
	for i in range(f.slots.size() - 1, -1, -1):
		if f.slots[i].get("who", "") == who:
			f.take(i)
			got += 1
	return got


## Где встать: у печи перед топкой, у костра со своей стороны, а двое - друг против друга.
static func _stand(p: Vector3, f: Fire, q: Person, front: bool) -> Vector3:
	if front:
		return p - f.global_basis.z * 1.05
	var d := (q.global_position - p) * Vector3(1, 0, 1)
	d = d.normalized() if d.length() > 0.3 else Vector3.RIGHT
	if f != null:
		var now := _at(f)
		var o := instance_from_id(int(now[0][0])) as Person if not now.is_empty() and int(now[0][0]) != q.get_instance_id() else null
		if o:
			var e := (o.global_position - p) * Vector3(1, 0, 1)
			if e.length() < 2.5 and e.length() > 0.1:
				d = -e.normalized()
	var at := p + d * 1.2
	at.y = G.world.top(at.x, at.z)
	return at


## Дрова, вертел, огонь. Отряд берёт их из своего запаса, как взял бы игрок; деревне хватает щепок.
static func _light(f: Fire, s: Squad, n: int) -> bool:
	if f.fuel < HEAT:
		if s == null:
			f.fuel = HEAT
		else:
			for id in FUEL:
				while f.fuel < HEAT and s.count(id) > 0:
					if id == "log":
						# Бревно колют: один полешек в огонь, остальные в запас.
						s.add("log", -1)
						s.add("firewood", 6)
						return _light(f, s, n)
					s.add(id, -1)
					f.add_fuel(id)
		if f.fuel < 40.0 and f.coals < 40.0:
			return false
	if _bare(f) and n > 1 and s != null and s.count("spit") + s.count("stick") / 3 < 1 and s.spend({"log": 1}):
		s.add("stick", 12)  # вертел строгают из бревна, остальные палки в запас
	if _bare(f) and n > 1 and (s == null or s.spend({"spit": 1}) or s.spend({"stick": 3})):
		f.on = "spit"
		f.rebuild()
		G.snd.at("place_wood", f.global_position, -6.0)
	if not f.lit:
		f.ignite()
		f.remove_meta("hero")
	return true


# --- туша целиком


const LONG := 2.1  # длиннее на вертел не лезет: разделывают на куски


## Войдёт ли зверь на вертел.
static func fits(kind: String) -> bool:
	return float(G.meta.animals[kind].len) <= LONG


## Свободный вертел под тушу: на огне больше ничего нет.
static func spit(all: Array[Fire], home: Vector3) -> Fire:
	var best: Fire = null
	for f in all:
		if not f.boxed() and (f.on == "spit" or _bare(f)) and room(f) >= 6 and (best == null or f.global_position.distance_to(home) < best.global_position.distance_to(home)):
			best = f
	return best


## Снять шкуру и взвалить на плечо. fn получает тушу и сколько вышло шкур.
static func hoist(c: Creature, undo: Callable, fn: Callable) -> Dictionary:
	var box := {"it": c, "hide": 0}
	var p := c.global_position
	return {"go": p, "r": 1.35 + c.length() * 0.3, "late": true, "do": "cut", "flesh": c.length(), "tool": "knife", "t": 3.4, "face": p, "carry": "", "undo": undo, "each": func() -> bool:
			if not is_instance_valid(box.it) or (box.it as Creature).is_queued_for_deletion():
				return true
			var o := box.it as Creature
			G.snd.at("knife", o.global_position, -3.0)
			if not o.skinned:
				o.flay()
				box.hide = int(o.d.get("hide", 0))
			return false,
		"fn": func() -> void:
			undo.call()
			if not is_instance_valid(box.it) or (box.it as Creature).is_queued_for_deletion() or (box.it as Creature).meat_left <= 0:
				return
			var o := box.it as Creature
			if not o.skinned:
				o.flay()
				box.hide = int(o.d.get("hide", 0))
			var st := o.as_load()
			G.fauna.list.erase(o)
			o.queue_free()
			fn.call(st, int(box.hide))}


## Туша st уже на плече: насадить на вертел у огня f, дождаться, срезать куски. bite(что) - кусок едоку или в запас,
## done(кусков) - всё срезано. Без огня его сперва разводят в точке p.
static func roast(q: Person, f: Fire, p: Vector3, st: Dictionary, s: Squad, bite: Callable, done: Callable) -> Array:
	var me := q.get_instance_id()
	var box := {"f": f, "on": false}
	var n := int(st.meat)
	var part := "poultry_cooked" if Species.ALL[st.kind].has("poultry") else "meat_cooked"
	var lay := func() -> void:
		if box.has("laid"):
			return  # об одной туше помнят несколько шагов
		box.laid = true
		var o := q.global_position + q.global_basis.z * -0.7
		o.y = G.world.top(o.x, o.z) + 0.05
		G.fauna.lay(st, o)
	var off := func() -> void:
		if is_instance_valid(box.f):
			var it := box.f as Fire
			it.set_meta("cooks", _at(it).filter(func(e: Array) -> bool: return int(e[0]) != me))
	var undo := func() -> void:
		off.call()
		if not box.on:
			lay.call()
			return
		if is_instance_valid(box.f):
			_leave(box.f, q, s)
		if not is_instance_valid(box.f) or (box.f as Fire).slots.is_empty() or not (box.f as Fire).slots[0].st.has("kind"):
			return
		# Бросил на полдороге: жареное доедят и без него, сырое ляжет рядом.
		var left := (box.f as Fire).take(0)
		if left.id == "roast":
			for i in int(left.meat):
				bite.call(part)
		else:
			st.meat = int(left.meat)
			lay.call()
	var steps := []
	if f == null:
		_soon.append([p, Time.get_ticks_msec() + 60000])
		var e := _raise(p, box, s, me, 6)
		e.carry = "beast"
		e.beast = st
		var was: Callable = e.undo
		e.undo = func() -> void:
			was.call()
			lay.call()
		steps.append(e)
	else:
		p = f.global_position
		_keep(f, me, 6)
	steps.append({"go": _stand(p, f, q, false), "r": 0.8, "late": true, "do": "cook", "t": 1.8, "face": p, "carry": "beast", "beast": st, "undo": undo, "fn": func() -> void:
		var it := box.f as Fire if is_instance_valid(box.f) else null
		if it != null and it.fuel < HEAT and s == null:
			it.fuel = HEAT
		if it == null or not _light(it, s, 2) or it.on != "spit" or not it.put(st.duplicate()):
			off.call()
			lay.call()
			q._steps.clear()
			return
		it.slots[-1].who = q.pname
		box.on = true
		G.snd.at("hiss", p, -8.0)})
	steps.append({"go": Vector3.INF, "r": 1.6, "late": true, "do": "cook", "t": 160.0, "face": p, "carry": "", "undo": undo, "each": func() -> bool:
			if not is_instance_valid(box.f) or (box.f as Fire).slots.is_empty():
				return true
			var it := box.f as Fire
			if it.fuel < 25.0 and not _light(it, s, 2):
				return true
			return it.slots[0].st.id == "roast",
		"fn": func() -> void:
			if not is_instance_valid(box.f) or (box.f as Fire).slots.is_empty() or (box.f as Fire).slots[0].st.id != "roast":
				undo.call()
				q._steps.clear()
				return
			G.say(Lang.t("%s: готово, %s с вертела! Кто голоден - к огню") % [q.pname, Lang.low(Species.ALL[st.kind].n)], "ok")})
	steps.append({"go": Vector3.INF, "r": 1.6, "late": true, "do": "cut", "flesh": 1.0, "hung": true, "tool": "knife", "t": 40.0, "face": p, "carry": "", "undo": undo, "each": func() -> bool:
			if not is_instance_valid(box.f) or (box.f as Fire).slots.is_empty():
				return true
			var e: Dictionary = (box.f as Fire).slots[0].st
			if int(e.get("meat", 0)) <= 0:
				return true
			e.meat = int(e.meat) - 1
			(box.f as Fire)._draw_slots()
			G.snd.at("knife", p, -5.0)
			bite.call(part)
			return int(e.meat) <= 0,
		"fn": func() -> void:
			off.call()
			done.call(n)
			if not is_instance_valid(box.f):
				return
			var it := box.f as Fire
			if not it.slots.is_empty() and it.slots[0].st.has("kind"):
				it.take(0)  # остов с вертела долой
				if s:
					s.add("bone", maxi(1, int(Species.ALL[st.kind].get("bone", 1))))
			if not needed(it, q, s):
				q._steps.append_array(finish(q, it, s))
			else:
				_leave(it, q, s)})
	return steps


## Свободный вертел в деревне: общий огонь или костёр поблизости.
static func village_spit(v: Dictionary) -> Fire:
	return spit(fires(v.fire, 20.0, func(f: Fire) -> bool: return f.folk or f.global_position.distance_to(v.fire) < 2.0), v.fire)


## Охотник принёс небольшого зверя к общему огню, а вертел свободен: жарит целиком и нарезает всем. false - жарить негде.
static func feast(q: Person, v: Dictionary, st: Dictionary) -> bool:
	if st.is_empty() or not fits(st.kind) or G.sky.hour() > 19.3:
		return false
	var f := village_spit(v)
	if f == null:
		return false
	q._steps.assign(roast(q, f, Vector3.INF, st, null, func(part: String) -> void:
		share(v, part, q)
		Larder.add(v, 0.84), func(_n: int) -> void: pass))
	return true


## Кусок с вертела деревенскому: тому, кто рядом и не занят. Отдаёт, взял ли кто.
static func share(v: Dictionary, part: String, cook_: Person) -> bool:
	for o in G.folk.people:
		if is_instance_valid(o) and o != cook_ and o.village == v and not o.guest and o.brain == null and o._steps.is_empty() and o.state != "sleep" and o._dine <= 0.0 and o._talk <= 0.0 and o.global_position.distance_to(cook_.global_position) < 16.0:
			if o.state == "sit":
				o.dine(14.0, part)
			else:
				o.assign([Fare.eat(part, 7.0)])
			return true
	return false


# --- после готовки


## Заняты ли огнём прямо сейчас: на нём еда, у него повар, или его разжёг игрок и стоит рядом.
static func held(f: Fire) -> bool:
	return not f.slots.is_empty() or f.pot.get("water", false) or not _at(f).is_empty() or f.has_meta("hero") and f.global_position.distance_to(G.player.global_position) < COMPANY


## Повар уходит, а огонь ещё горит: отстряпал при людях, бросил на полдороге, отвлекли, погиб. Помечает: дальше огонь ничей, и зальёт
## его любой свободный, см. embers.
static func _leave(f: Fire, q: Person, s: Squad, own := false) -> void:
	if f.boxed() or not f.lit and f.coals <= 0.0:
		return
	f.set_meta("spent", true)
	if own and s == null:
		f.set_meta("lone", true)
	if not needed(f, q, s):
		f.fuel = minf(f.fuel, 90.0)  # никто не придёт - долго один гореть не будет


## Готовка кончена, а огонь горит, и у него никого: первый свободный подходит и заливает. s - отряд, пусто - деревня.
static func embers(q: Person, s: Squad = null) -> Array:
	var now := Time.get_ticks_msec()
	for f in G.fires.list:
		if not f.has_meta("spent") or f.host != null or f.is_queued_for_deletion() or f.boxed():
			continue
		var p := f.global_position
		if s == null and G.flat(p).distance_to(G.flat(q.village.fire)) > 34.0 or s != null and (f.folk or p.distance_to(q.global_position) > 45.0):
			continue
		var h := G.sky.hour()
		if not f.lit and f.coals <= 0.0 or s == null and not f.has_meta("lone") and (h > 17.0 or h < 6.3):
			f.remove_meta("spent")  # погас сам, или настал вечер и это общий огонь деревни
			continue
		if int(f.get_meta("dousing", 0)) > now or (held(f) if f.has_meta("lone") else needed(f, q, s)):
			continue
		if s and str((q.brain as Mate).m.job) == "follow" and G.player.global_position.distance_to(p) > 30.0:
			continue  # все уже ушли за игроком: назад не бегут
		f.set_meta("dousing", now + 40000)
		var out := finish(q, f, s, f.has_meta("lone"))
		out[0].go = p
		for e: Dictionary in out:
			e.embers = true
		return out
	return []


## Нужен ли этот огонь ещё кому-нибудь: на нём еда, рядом греются, темно или холодно.
static func needed(f: Fire, q: Person, s: Squad = null) -> bool:
	if not f.lit:
		return false
	if not f.slots.is_empty() or f.pot.get("water", false) or _at(f).any(func(e: Array) -> bool: return q == null or int(e[0]) != q.get_instance_id()):
		return true
	var p := f.global_position
	var h := G.sky.hour()
	if h > 17.0 or h < 6.3 or G.sky.temperature(p) < 5.0:
		return true
	var by := p.distance_to(G.player.global_position) < COMPANY
	if s == null:
		return by and f.has_meta("hero")  # разжёг игрок - ему и гасить, пока он тут
	if by or chef(s) and s.feast.short() > 0 and not _raw(s).is_empty() and s.mates.any(func(m: Dictionary) -> bool:
			var o := s.person(m)
			return o != null and str(m.role if s.sea else m.get("trade", "")) == "cook" and o.global_position.distance_to(p) < 3.0 * REACH):
		return true  # сырое ещё есть: повар сейчас положит следующее
	return s.mates.any(func(m: Dictionary) -> bool:
		var o := s.person(m)
		return o != null and o != q and not o.dead and o._steps.is_empty() and (o.state in ["sit", "sleep"] or o._dine > 0.0) and o.global_position.distance_to(p) < WARM)


## Погасить и прибрать за собой.
static func finish(q: Person, f: Fire, s: Squad = null, own := false) -> Array:
	var out := [quench(q, f)]
	var box := {"f": f}
	var end: Callable = out[0].fn
	out[0].fn = func() -> void:
		if is_instance_valid(box.f):
			(box.f as Fire).remove_meta("spent")
			(box.f as Fire).remove_meta("dousing")
		end.call()
	out[0].undo = func() -> void:
		if is_instance_valid(box.f):
			(box.f as Fire).remove_meta("dousing")
			_leave(box.f, q, s, own)  # отвлекли с ведром в руках: зальёт другой
	if own and s == null:
		out[0].fn = func() -> void: douse(box.f)
	elif not f.boxed():
		out.append(rake(q, f, s))
	return out


## Залить из ведра, а вдали от воды засыпать землёй. В печи просто закрывают вьюшку.
static func quench(_q: Person, f: Fire) -> Dictionary:
	var box := {"f": f, "done": false}
	var p := f.global_position
	var shut := f.boxed()
	var wet := not G.folk.at(p, 45.0).is_empty() or _water_near(p)
	return {"go": Vector3.INF, "r": 1.6, "do": "cook" if shut else "quench", "t": 1.2 if shut else 2.6, "face": p, "carry": "", "wet": wet, "each": func() -> bool:
			if shut or box.done or not is_instance_valid(box.f):
				return false
			box.done = true
			Fx.burst(p + Vector3(0, 0.7, 0), Color("bfe0ee") if wet else Color("6f5540"), 16, 1.5, 0.04, 0.0, Vector3.DOWN)
			G.snd.at("splash1" if wet else "step_dirt1", p, -6.0)
			(box.f as Fire).quench()
			return false,
		"fn": func() -> void:
			if not is_instance_valid(box.f):
				return
			if shut:
				(box.f as Fire).fuel = minf((box.f as Fire).fuel, 6.0)
			elif not box.done:
				(box.f as Fire).quench()}


## Отправить человека залить огонь перед дорогой.
static func send(q: Person, f: Fire) -> void:
	var e := quench(q, f)
	e.go = f.global_position
	q._steps = [e]
	q._on = false
	q._left = 0.0


static func _water_near(p: Vector3) -> bool:
	return Squad.bank_of(p, 45.0) != Vector3.INF


## Выгрести золу: присел и гребёт. У отряда она идёт в запас - на щёлок, краску и грядки, в деревне её уносят.
static func rake(_q: Person, f: Fire, s: Squad = null, undo := Callable()) -> Dictionary:
	var box := {"f": f}
	var p := f.global_position
	var out := {"go": Vector3.INF, "r": 1.6, "do": "rake", "t": 3.6, "face": p, "carry": "", "each": func() -> bool:
			Fx.burst(p + Vector3(0, 0.12, 0), Color("a39e98"), 7, 0.9, 0.03)
			G.snd.at("step_dirt1", p, -12.0)
			return not is_instance_valid(box.f),
		"fn": func() -> void:
			if not is_instance_valid(box.f):
				return
			var it := box.f as Fire
			if s and it.ash > 0:
				s.add("ash", it.ash)
			it.ash = 0
			it._draw_wood()}
	if undo.is_valid():
		out.go = p
		out.undo = undo
	return out


## Прибрать кострища, где зола уже горой. Пусто - всё чисто.
static func tidy(q: Person, home: Vector3, reach: float, mine: Callable, s: Squad = null) -> Array:
	for f in fires(home, reach, mine):
		if f.ash >= FULL_ASH and not f.lit and f.coals <= 0.0 and not f.boxed():
			var e := rake(q, f, s)
			e.go = f.global_position
			return [e]
	return []


## Залить свой разовый костёр: пар, а на земле остаётся кострище.
static func douse(f: Variant) -> void:
	if not is_instance_valid(f):
		return
	var it := f as Fire
	var p := it.global_position
	it.quench()
	G.fires.drop(it)
	G.folk.exodus.stops.append({"id": str(randi() & 0xffffff), "at": G.arr(p), "yaw": 0.0, "huts": 0, "t": G.sky.time, "live": false})


# --- деревня


## Обед в деревне: кто первым освободился, тот и повар. Готовит из общих припасов. now - еду только что принесли, ждать нечего.
static func village(q: Person, now := false) -> Array:
	var v := q.village
	if q.kid or q.brain != null or not G.folk._live.has(v.id):
		return []
	var left := embers(q) if not now else []
	if not left.is_empty():
		return left
	var mine := func(f: Fire) -> bool: return f.folk or f.global_position.distance_to(v.fire) < 2.0
	var m := meal() if not now else maxi(meal(), 0)
	if m < 0:
		return tidy(q, v.fire, 34.0, mine) if G.rng.randf() < 0.3 else []
	if Larder.food(v) < 0.5:
		return []
	var k: Dictionary = v.get_or_add("cooks", {"m": m, "n": 0})
	if int(k.m) != m:
		k.m = m
		k.n = 0
	if int(k.n) >= cooks(v):
		return []
	k.n = int(k.n) + 1
	var steps := cook(q, v.fire, 34.0, "meat", 3, mine, func(_n: int) -> void:
		q.dine(16.0)
		for o in G.folk.people:
			if o.village == v and o.state == "sit" and o.global_position.distance_to(q.global_position) < 12.0:
				o.dine(16.0), {"eaters": int(v.pop)})
	if steps.is_empty():
		k.n = int(k.n) - 1
	return steps


# --- отряд


## Повар отряда: что в запасе сырое, то на огонь. Огонь - любой в пределах лагеря, хоть разведённый игроком.
static func mess(s: Squad, q: Person) -> Array:
	var home: Vector3 = s.depot if s.camp.is_empty() else s.camp.at
	var me := G.player.global_position
	var mine := func(f: Fire) -> bool:
		if f.folk:
			return false
		var p := f.global_position
		return p.distance_to(home) < REACH or p.distance_to(s.depot) < REACH or s.host == null and me.distance_to(home) < 2.0 * REACH and p.distance_to(me) < REACH
	var far := 3.0 * REACH
	var all := fires(home, far, mine)
	var wood := FUEL.any(func(id: String) -> bool: return s.count(id) > 0) or all.any(func(f: Fire) -> bool: return f.fuel > HEAT * 0.6)
	var beast := _whole(s, q, home, all, wood)
	if not beast.is_empty():
		return beast
	var job := _raw(s)
	var lack := s.feast.short()
	if job.is_empty() or lack < 1:
		return tidy(q, home, far, mine, s)  # еды хватает на всех: про запас не варят
	if not wood:
		return s.work(q, "log")
	var raw: String = job[0]
	var to: String = job[1]
	var o := {"squad": s, "eaters": s.mates.size() + int(s.host == null)}
	var trip := []
	if to != "":
		o.put = func(n: int) -> void:
			s.add(raw, -mini(n, s.count(raw)))
			s.feast.cooking(n)
		o.back = func(n: int) -> void:
			s.add(raw, n)
			s.feast.cooking(-n)
		trip = cook(q, home, far, raw, mini(mini(s.count(raw), 6), lack), mine, func(got: int) -> void:
			s.add(to, got)
			s.feast.cooking(-got), o)
	else:
		o.stir = true
		trip = cook(q, home, far, raw, 1, mine, func(_got: int) -> void: _pot(s, raw), o)
	return trip if not trip.is_empty() else _queue(q, all)


const REACH := 20.0


## Туша у лагеря или склада, которую ещё можно жарить целиком.
static func game(s: Squad) -> Creature:
	for c in G.fauna.list:
		if c.dead and c.has_meta("laid") and c.meat_left > 0 and fits(c.kind) and not c.has_meta("spoken") and minf(c.global_position.distance_to(s.depot), c.global_position.distance_to(s.depot if s.camp.is_empty() else s.camp.at)) < 18.0:
			return c
	return null


## Есть ли в отряде повар на берегу: тушу оставляют ему.
static func chef(s: Squad) -> bool:
	return s.mates.any(func(m: Dictionary) -> bool: return (m.role if s.sea else m.get("trade", "")) == "cook" and m.job in ["own", "stock", "food"])


## Целая туша на вертел: снял шкуру, принёс на плече, зажарил, нарезал голодным, остальное в запас.
static func _whole(s: Squad, q: Person, home: Vector3, all: Array[Fire], wood: bool) -> Array:
	var c := game(s)
	if c == null or not wood:
		return []
	var f := spit(all, home)
	var p := Vector3.INF
	if f == null:
		if not all.is_empty() and enough(all, s.mates.size() + 1, _planned(home, 3.0 * REACH)):
			return []  # вертел занят, а мест хватает: туша подождёт
		p = spare(home)
		if p == Vector3.INF:
			return []
	if f:
		_keep(f, q.get_instance_id(), 6)  # вертел занят уже сейчас, пока туша в дороге
	c.set_meta("spoken", true)
	var i := c.get_instance_id()
	var drop := func() -> void:
		var o := instance_from_id(i)
		if o:
			o.remove_meta("spoken")
		if is_instance_valid(f):  # бросил тушу - и вертел за собой не держит
			f.set_meta("cooks", _at(f).filter(func(e: Array) -> bool: return int(e[0]) != q.get_instance_id()))
	return [hoist(c, drop, func(st: Dictionary, hide: int) -> void:
		if hide > 0:
			s.add("hide", hide)
		var it: Fire = f if is_instance_valid(f) else null
		var to := p if p != Vector3.INF else spare(home) if it == null else Vector3.INF
		if it == null and to == Vector3.INF:
			to = q.global_position
		q._steps.assign(roast(q, it, to, st, s, func(part: String) -> void: _feed_mate(s, part, q), func(_n: int) -> void: pass)))]


## Кусок голодному из своих, что рядом; сыты все - в запас.
static func _feed_mate(s: Squad, part: String, cook_: Person) -> void:
	for m: Dictionary in s.mates:
		if G.sky.time - float(m.fed) < Squad.MEAL * 0.35:
			continue
		var o := s.person(m)
		if o == null or o.global_position.distance_to(cook_.global_position) > 25.0 or o.state == "sleep" or s._aboard(o):
			continue
		m.fed = G.sky.time
		if o != cook_:
			(o.brain as Mate)._rest = 12.0
			o.dine(12.0, part)
		return
	s.add(part, 1)


## Что готовить дальше: [сырьё, что выйдет]; без второго - похлёбка. Пусто - готовить нечего.
static func _raw(s: Squad) -> Array:
	for id: String in s.store:
		if s.count(id) < 1:
			continue
		var d := Items.get_def(id)
		var h: Dictionary = (d.get("heat", [{}]) as Array)[0]
		if d.get("raw", false) and h.has("to") and not h.has("need") and not h.get("closed", false):
			return [id, str(h.to)]
	for id: String in Hold.RAW:
		if s.count(id) > 0 and id != str(Hold.RAW[id]):
			return [id, ""]
	return []


## Похлёбка: сырьё и овощ, если есть.
static func _pot(s: Squad, raw: String) -> void:
	if not s.spend({raw: 1}):
		return
	for id: String in ["carrot", "potato", "mushroom", "cabbage"]:
		if s.spend({id: 1}):
			s.add("stew", 2)
			return
	s.add(Hold.RAW.get(raw, "stew"), 1)


## Огонь занят: повар ждёт рядом минуту, а потом займётся другим. Второй костёр ради этого не разводят.
static func _queue(q: Person, all: Array[Fire]) -> Array:
	var now := Time.get_ticks_msec()
	var since := int(q.get_meta("queue", -200000))
	if now - since > 130000:
		q.set_meta("queue", now)
		since = now
	if all.is_empty() or now - since > 60000:
		return []
	var f := all[0]
	var d := (q.global_position - f.global_position) * Vector3(1, 0, 1)
	return [{"go": f.global_position + (d.normalized() if d.length() > 0.3 else Vector3.RIGHT) * 2.0, "r": 1.0, "do": "wait", "t": 9.0, "face": f.global_position, "carry": "", "fn": Callable()}]
