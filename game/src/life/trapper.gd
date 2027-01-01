class_name Trapper
## Силки отряда и деревни: смастерить из запаса, а нет верёвки и палок - добыть их самим, поставить вокруг лагеря, утром и вечером
## обойти, добычу отнести к огню. Уходя, силки собирают.


static func tag(s: Squad) -> String:
	return "@crew" if s.sea else "@squad"


## Чей это силок: отряд или команда.
static func owner(own: String) -> Squad:
	return {"@squad": G.folk.squad, "@crew": G.folk.crew}.get(own)


## Дело «Ставить силки». Всё стоит и проверено - занимается своим.
static func work(s: Squad, q: Person) -> Array:
	var out := tend(s, q)
	return out if not out.is_empty() else s._own(q)


## Только сами силки: обойти или поставить ещё.
static func tend(s: Squad, q: Person) -> Array:
	var own := tag(s)
	var out := _round(own, q, s._taken, func(sn: Snares.Snare) -> void: _visit(s, q, sn))
	if not out.is_empty():
		return out
	var h := G.sky.hour()
	var held := s.in_hand()
	if h > 5.0 and h < 21.0 and G.snares.of(own).size() + int(held.get("snare", 0)) + int(held.get("snare_big", 0)) < G.snares.most(own):
		out = _lay(s, q, own)
	return out


## Пора ли проверить: утром и вечером, а забытый - в любой светлый час.
static func due(r: Dictionary) -> bool:
	var h := G.sky.hour()
	var gone := G.sky.time - float(r.seen)
	return gone > 0.3 and (h > 5.5 and h < 9.5 or h > 16.5 and h < 20.5) or gone > 0.8 and h > 5.5 and h < 21.0


## Ближайший силок, который пора обойти: дойти, наклониться, а что дальше - скажет fn.
static func _round(own: String, q: Person, taken: Dictionary, fn: Callable, all := false) -> Array:
	var best: Snares.Snare = null
	for sn in G.snares.of(own):
		if taken.has(sn.get_instance_id()) or not all and not due(sn.r) or not G.terrain.loaded(sn.global_position):
			continue
		if best == null or sn.global_position.distance_to(q.global_position) < best.global_position.distance_to(q.global_position):
			best = sn
	return [] if best == null else _to(best, q, taken, fn)


static func _to(best: Snares.Snare, q: Person, taken: Dictionary, fn: Callable) -> Array:
	var i := best.get_instance_id()
	var box := {"sn": best}  # снимут, пока идёт, - замыкание не споткнётся
	taken[i] = true
	return [{"go": best.global_position, "r": 1.2, "do": "lift", "t": 2.2, "face": best.global_position, "carry": "", "wait": 160.0, "snare": true, "prey": best.r.s == "held", "undo": func() -> void: taken.erase(i), "fn": func() -> void:
		taken.erase(i)
		if is_instance_valid(box.sn) and not (box.sn as Node).is_queued_for_deletion() and q.global_position.distance_to((box.sn as Node3D).global_position) < 4.0:
			fn.call(box.sn)}]


# --- отряд


static func _visit(s: Squad, q: Person, sn: Snares.Snare) -> void:
	var r := sn.r
	r.seen = G.sky.time
	match str(r.s):
		"held":
			if not sn.rotten():
				_bring(s, q, Snares.load_of(r))
			G.snares.arm(sn)
		"shut":
			G.snares.arm(sn)
		"torn":
			if not s.spend({"rope": 1}) and not s.spend({"fiber": 4}):
				G.snares.drop(sn)
				s.add("stick", 3 if r.big else 1)
				return
			G.snares.arm(sn)
	if r.get("bait", "") == "":
		r.bait = _bait(s)
		r.bt = G.sky.time
		sn.show_()


## Небольшого зверя несут целиком и кладут у запаса: дальше дело повара. Крупного разделывают на месте.
static func _bring(s: Squad, q: Person, st: Dictionary) -> void:
	var name := Lang.low(Species.ALL[st.kind].n)
	var home := s._by_depot(q)
	if not Kitchen.fits(st.kind):
		var n := maxi(1, int(st.meat))
		q._steps.assign([{"go": Vector3.INF, "r": 1.0, "do": "cut", "t": 5.0, "carry": "", "fn": Callable()}, {"go": home, "r": 1.6, "do": "drop", "t": 0.6, "face": s.depot, "carry": "carcass", "wait": 160.0, "due": {"meat": n}, "undo": func() -> void: s.add("meat", n), "fn": func() -> void:
			s.gain(q, "meat", n)
			s.gain(q, "hide", int(Species.ALL[st.kind].get("hide", 1)))
			G.say(Lang.t("%s принёс добычу из силка: %s") % [q.pname, name], "ok")}])
		return
	var lay := func() -> void:
		var o := q.global_position + q.global_basis.z * -0.8
		G.fauna.lay(st, Vector3(o.x, G.world.top(o.x, o.z) + 0.05, o.z))
	q._steps.assign([{"go": home, "r": 1.9, "do": "drop", "t": 0.8, "face": s.depot, "carry": "beast", "beast": st, "wait": 160.0, "undo": lay, "fn": func() -> void:
		lay.call()
		G.say(Lang.t("%s принёс добычу из силка: %s") % [q.pname, name], "ok")}])


static func _bait(s: Squad) -> String:
	for id: String in ["carrot", "grain", "berries", "corn", "apple", "cabbage"]:
		if s.count(id) > 2 and s.spend({id: 1}):
			return id
	return ""


static func _lay(s: Squad, q: Person, own: String) -> Array:
	var mine := G.snares.of(own)
	# Один из пяти - большой, на косулю, если хватает верёвки.
	var big := mine.size() > 1 and not mine.any(func(sn: Snares.Snare) -> bool: return sn.r.big) and (s.count("snare_big") > 0 or s.count("rope") > 1 and s.count("stick") > 3)
	var id := "snare_big" if big else "snare"
	if s.count(id) < 1:
		return _make(s, q, id)
	var p := spot(s.depot, 30.0, 80.0, own)
	if p == Vector3.INF or not s.spend({id: 1}):
		return []
	var hold := {id: 1}
	var back := func() -> void: s.add(id, 1)
	return [{"go": s._by_depot(q), "r": 1.6, "do": "lift", "t": 0.8, "face": s.depot, "carry": "", "due": hold, "undo": back, "fn": func() -> void: G.snd.at("rub", q.global_position, -12.0)},
		{"go": p, "r": 1.1, "do": "lift", "t": 5.0, "face": p, "carry": "", "wait": 160.0, "due": hold, "undo": back, "fn": func() -> void:
			if q.global_position.distance_to(p) > 4.0 or G.snares.refuse(p, Vector3.UP, own) != "":
				back.call()
				return
			G.snares.add(p, G.rng.randf() * TAU, big, own, _bait(s))
			G.snd.at("creak", p, -10.0, 0.3)}]


## Смастерить: палки и волокно, каких не хватает, собирают сами.
static func _make(s: Squad, q: Person, id: String) -> Array:
	if s.count("stick") < (4 if id == "snare_big" else 2):
		var out := s._fetch(q, "stick")
		if out.is_empty():
			out = s._pick(q, "stick")
		if not out.is_empty():
			return out
	if s.count("rope") < 1 and s.count("fiber") < 4:
		var out := s._fetch(q, "rope")
		if out.is_empty():
			out = s._pick(q, "fiber")
		return out if not out.is_empty() else _grass(s.depot, func() -> void: s.gain(q, "fiber", 3))
	return s._craft(q, id)


## Нарвать травы на волокно: годится любая лужайка поблизости.
static func _grass(c: Vector3, fn: Callable) -> Array:
	for i in 20:
		var a := G.rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(6.0, 26.0)
		p.y = G.world.top(p.x, p.z)
		if absf(p.y - c.y) < 6.0 and G.world.material(p - Vector3(0, 0.18, 0)) == 1 and G.world.water_level(p.x, p.z) < -900.0:
			return [{"go": p, "r": 1.2, "do": "lift", "t": 4.5, "face": p, "carry": "", "fn": func() -> void:
				G.snd.any("step_grass", 2, p, -6.0)
				fn.call()}]
	return []


## Место под силок в кольце вокруг c: из дюжины случайных берут то, где гуще кусты и ближе вода.
static func spot(c: Vector3, lo: float, hi: float, own: String) -> Vector3:
	var best := Vector3.INF
	var top := -1.0
	for i in 12:
		var a := G.rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(lo, hi)
		if not G.terrain.loaded(p):
			continue
		p.y = G.world.top(p.x, p.z)
		if absf(p.y - c.y) > 10.0 or G.snares.list.any(func(sn: Snares.Snare) -> bool: return sn.global_position.distance_to(p) < 12.0):
			continue
		if G.snares.refuse(p, G.terrain.normal(p), own) != "" or not Snares.quiet(p):
			continue
		var k := Snares.place(p)
		if k > top and Crossing.beyond(c, p) == false:
			top = k
			best = p
	return best


## Собрать все силки: снимают лагерь или больше не нужны. Берутся один-два человека, остальные идут за игроком.
static func gather(s: Squad) -> void:
	var left := G.snares.of(tag(s)).size()
	for m: Dictionary in s.mates:
		if left <= 0:
			return
		var q := s.person(m)
		if q and not s._aboard(q) and m.job in ["follow", "own", "snare"]:
			m.job = "unsnare"
			s._free(q)
			left -= 3


static func pack(s: Squad, q: Person) -> Array:
	var out := _round(tag(s), q, s._taken, func(sn: Snares.Snare) -> void: _pocket(s, sn), true)
	if out.is_empty() and G.snares.of(tag(s)).is_empty():
		_done(s)
	return out


static func _done(s: Squad) -> void:
	for m: Dictionary in s.mates:
		if m.job == "unsnare":
			m.job = "follow" if s.camp.is_empty() else "own"


## Силок и всё, что в нём, - в запас.
static func _pocket(s: Squad, sn: Snares.Snare) -> void:
	_spoils(sn, func(id: String, n: int) -> void: s.add(id, n))
	if sn.r.s == "torn":
		s.add("stick", 3 if sn.r.big else 1)
	else:
		s.add(sn.item(), 1)
		if sn.r.get("bait", "") != "":
			s.add(sn.r.bait, 1)
	G.snares.drop(sn)
	if G.snares.of(tag(s)).is_empty():
		_done(s)  # последний снят: не ждут, пока каждый спросит о новом деле


static func _spoils(sn: Snares.Snare, fn: Callable) -> void:
	if sn.r.s != "held" or sn.rotten():
		return
	var d: Dictionary = Species.ALL[sn.r.k]
	for id: String in ["meat", "poultry", "hide", "feather"]:
		if int(d.get(id, 0)) > 0:
			fn.call(id, int(d[id]))


# --- вдали от игрока


## Хозяева далеко от глаз: обход по часам, утром и вечером, с тем же итогом.
static func by_clock(sn: Snares.Snare) -> void:
	var r := sn.r
	if r.own == "" or sn.global_position.distance_to(G.player.global_position) < 110.0:
		return
	var s := owner(r.own)
	if s == null:
		var v: Dictionary = G.folk.villages.get(r.own, {})
		if v.is_empty() or v.has("empty"):
			G.snares.drop(sn)  # деревни больше нет, петля сгнила
		elif not G.folk._live.has(r.own) and due(r):
			_spoils(sn, func(id: String, n: int) -> void:
				if id in ["meat", "poultry"]:
					Larder.add(v, n * 0.8)
				elif id == "hide":
					(v.get_or_add("stock", {}) as Dictionary)["hide"] = int(v.stock.get("hide", 0)) + n)
			r.seen = G.sky.time
			G.snares.arm(sn)
		return
	if s.mates.is_empty():
		r.own = ""  # отряд разошёлся, силок остался игроку
		return
	if not s.mates.any(func(m: Dictionary) -> bool: return m.job == "snare"):
		if s.camp.is_empty():
			_pocket(s, sn)
			if G.snares.of(r.own).is_empty():
				_done(s)
		return
	if not due(r):
		return
	_spoils(sn, func(id: String, n: int) -> void: s.add(id, n))
	if r.s == "torn" and not s.spend({"rope": 1}) and not s.spend({"fiber": 4}):
		_pocket(s, sn)
		return
	G.snares.arm(sn)
	r.bait = _bait(s)
	sn.show_()


# --- деревня


## Охотник деревни держит до четырёх силков у околицы: волокно рвёт сам, прут срезает по дороге.
static func village(c: Crew, q: Person) -> Array:
	var v := c.v
	var own := str(v.id)
	var out := _round(own, q, c._taken, func(sn: Snares.Snare) -> void: _check(v, q, sn))
	if not out.is_empty():
		return out
	var h := G.sky.hour()
	if h < 6.0 or h > 19.0 or c._taken.has("snare") or G.sky.time - float(v.get("snare_t", -9.0)) < 0.12 or G.snares.of(own).size() >= G.snares.most(own):
		return []
	v.snare_t = G.sky.time
	var p := spot(v.fire, 38.0, 78.0, own)
	if p == Vector3.INF:
		v.snare_t = G.sky.time - 0.10  # сегодня там люди или стройка: поищет ещё раз скоро, а не через три часа
		return []
	c._taken["snare"] = true
	var free := func() -> void: c._taken.erase("snare")
	out = _grass(v.fire + (p - (v.fire as Vector3)) * 0.5, func() -> void: pass)
	for st: Dictionary in out:
		st.undo = free
		st.snare = true
	return out + [{"go": p, "r": 1.1, "do": "lift", "t": 5.0, "face": p, "carry": "", "wait": 160.0, "snare": true, "undo": free, "fn": func() -> void:
		free.call()
		if q.global_position.distance_to(p) < 4.0 and G.snares.refuse(p, Vector3.UP, own) == "":
			G.snares.add(p, G.rng.randf() * TAU, G.snares.of(own).size() == 3, own, ["grain", "carrot", ""][G.rng.randi() % 3])
			G.snd.at("creak", p, -10.0, 0.3)}]


const TRIES := 3  # столько раз подряд идут к одной петле, а потом полторы минуты заняты другим: вдруг к ней не подойти


## Добыча уже в петле, и за ней никто не идёт: это раньше охоты, стряпни, стройки и фонарей.
static func first(q: Person) -> Array:
	var c: Variant = q.village.get("crew")
	if q.role != "hunter" or q.brain != null or q.guest or q.kid or q.state == "sleep" or not is_instance_valid(c) or Folk.storm():
		return []
	var h := G.sky.hour()
	if h < 5.9 or h > 19.5:
		return []
	var own := str(q.village.id)
	var crew := c as Crew
	var now := Time.get_ticks_msec()
	for sn: Snares.Snare in G.snares.list:
		if sn.r.own != own or sn.r.s != "held" or crew._taken.has(sn.get_instance_id()) or not due(sn.r) or int(sn.get_meta("rest", 0)) > now or not G.terrain.loaded(sn.global_position):
			continue
		if crew.over.holds(q):
			return []  # уплыл с артелью
		var n := int(sn.get_meta("tries", 0)) + 1
		sn.set_meta("tries", n % TRIES)
		if n >= TRIES:
			sn.set_meta("rest", now + 90000)
		return _to(sn, q, crew._taken, func(o: Snares.Snare) -> void: _check(q.village, q, o))
	return []


static func _check(v: Dictionary, q: Person, sn: Snares.Snare) -> void:
	sn.remove_meta("tries")
	var r := sn.r
	r.seen = G.sky.time
	var st := Snares.load_of(r) if r.s == "held" and not sn.rotten() else {}
	G.snares.arm(sn)
	r.bait = ["grain", "carrot", ""][G.rng.randi() % 3]
	sn.show_()
	if st.is_empty():
		return
	var n := maxi(1, int(st.meat))
	# Отвлекли по дороге - туша ложится там, где он стоял, а не пропадает; подберут её как свою, см. Fare._due.
	var lay := func() -> void:
		var o := q.global_position + q.global_basis.z * -0.8
		G.fauna.lay(st, Vector3(o.x, G.world.top(o.x, o.z) + 0.05, o.z))
		(G.fauna.list[-1] as Creature).set_meta("free", true)
	q._steps.assign([{"go": v.fire, "r": 2.6, "do": "drop", "t": 0.8, "face": v.fire, "carry": "beast" if Kitchen.fits(st.kind) else "carcass", "beast": st, "wait": 160.0, "prey": true, "late": true, "undo": lay, "fn": func() -> void:
		if not Kitchen.feast(q, v, st if Kitchen.fits(st.kind) else {}):
			Larder.add(v, n * 0.8)
		v.stock["hide"] = int(v.stock.get("hide", 0)) + int(Species.ALL[st.kind].get("hide", 0))
		G.snd.at("thud", v.fire, -6.0)}])
