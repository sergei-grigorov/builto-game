class_name Stowage
extends RefCounted
## Приказ отряду: снести запас лагеря в шлюпку, на плот или на судно - и обратно на берег. Носят тюки, бочонки и ящики от кучи к борту.
## Шлюпка стоит на глубине - двое садятся на вёсла и подводят её к берегу: с ношей не плывут. Судно на рейде грузят шлюпкой: набили,
## отгребли к борту, подали наверх, вернулись. Не влезло в шлюпку - по весу остатка: немного едет на плоту за ней на верёвке, а много -
## во второй шлюпке со своими гребцами. Готовых рядом нет - делают. Что куда легло, помнит сама тара на борту, см. Hold.

const NEAR := 60.0  # дальше от лагеря груз не носят, м
const REACH := 3.0  # с такого расстояния тюк ещё передают на борт, м
const PLOT := 330.0  # больше этого плот не свезёт: нужна вторая шлюпка, кг


## Куда грузят: шлюпка с игроком, та, где сидит отряд, или ближнее своё судно у берега. Разгружают то из них, где груз есть: иначе
## вместо судна на рейде принимались за пустую шлюпку, что возила к нему тюки.
static func craft(s: Squad, out := false) -> Vehicle:
	var p := G.player
	for e: Variant in [p.vehicle, p.deck, s.rowers.v, s.vessel]:
		var o: Vehicle = e if is_instance_valid(e) else null
		if _fits(o, s) and o.global_position.distance_to(p.global_position) < NEAR and not (out and things(o).is_empty()):
			return o
	var best: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o.global_position.distance_to(p.global_position) < (NEAR if best == null else best.global_position.distance_to(p.global_position)) and _fits(o, s) and not (out and things(o).is_empty()):
			best = o
	return best if best or not out else craft(s)


static func _fits(o: Vehicle, s: Squad) -> bool:
	if not is_instance_valid(o) or o.folk != "" or o.lost or o.sunk or o.stowed != null or o.hauling or o.held or not o._wheels.is_empty() or o._len < 3.0:
		return false
	var c := G.folk.fleet.of(o)
	return c == null or c == s or c == G.folk.crew


## Приказ. out - с борта на берег. Пусто - взялись, иначе почему нельзя.
static func lay(s: Squad, out: bool) -> String:
	var v := craft(s, out)
	if v == null:
		return Lang.t("Своей шлюпки или судна рядом нет: подойди к ним")
	if s.afloat:
		return Lang.t("Сначала сойдите на берег")
	if s.depot == Vector3.INF or s.depot.distance_to(v.global_position) > NEAR:
		if not out:
			return Lang.t("Груз далеко от воды: подгони шлюпку ближе к лагерю") if s.depot != Vector3.INF and s.spare_all() > 0 else Lang.t("Грузить нечего: запас лагеря пуст")
		var dry := Boarding.landing(v.global_position, 24.0, 0.6)
		if dry == Vector3.INF:
			return Lang.t("До берега далеко: подгони судно ближе")
		var d := ((dry - v.global_position) * Vector3(1, 0, 1)).normalized()
		var at := dry + d * 3.0
		at.y = G.world.top(at.x, at.z)
		s.settle(at)
	if _side(s, v).is_empty():
		return Lang.t("До берега далеко: подгони судно ближе")
	if out and not laden(v):
		return Lang.t("На борту груза нет")
	if not out and s.spare_all() <= 0 and Tare.standing(s).is_empty():
		return Lang.t("Грузить нечего: брёвна и камень с собой не возят") if s.has_raw() else Lang.t("Грузить нечего: запас лагеря пуст")
	for r: Rowers in s.teams():
		if not r.men.is_empty():
			r.quit()  # со скамьи груз не носят
	if not out:
		s.feast.back()
	s.stowing = {"v": v, "out": out, "more": [], "tried": {}, "going": {}, "seats": {}, "held": {}}
	_unkeep(s)
	if out:
		# Выгружают всё, что пришло с этой шлюпкой: и плоты, и остальные шлюпки.
		if Rowers.fits(v, s):
			s.rowers.v = v
		if Rowers.fits(v, s) or v.is_raft():
			s.stowing.more = (boats_by(s, v).slice(1) + rafts_by(s, v)).filter(func(o: Vehicle) -> bool: return o != v and laden(o))
	elif Rowers.fits(v, s):
		var p := Manifest.make(s, v)
		s.stowing.plan = p
		_adopt(s)
		var todo := []
		for k in int(p.new.y):
			todo.append("raft")
		for k in int(p.new.x):
			todo.append("boat")
		if not todo.is_empty():
			s.stowing.todo = todo
		G.say("%s: %s" % [s.word(), Manifest.say(p)], "ok")
	if v == s.vessel and s.offshore() and not s.boats.is_empty():
		s.stowing.boats = true  # у команды свои шлюпки: они уже на песке
		s.hold_full = false
	return ""


## Все свои шлюпки с вёслами у этого берега: первая - v, дальше ближние.
static func boats_by(s: Squad, v: Vehicle) -> Array:
	var out := [v]
	while out.size() < Manifest.FLEET:
		var b := _boat(s, v, out, func(_e: Vehicle) -> bool: return true)
		if b == null:
			break
		out.append(b)
	return out


## Свои плоты рядом с ней, ближние первыми.
static func rafts_by(s: Squad, v: Vehicle) -> Array:
	var out := []
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o.is_raft() and o.folk == "" and not o.lost and not o.sunk and not o.driven and not o.hauling and o != G.player.deck and o.global_position.distance_to(v.global_position) < Rowers.NEAR and Pilot.depth(o.global_position) > 0.25:
			out.append(o)
	out.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.global_position.distance_squared_to(v.global_position) < b.global_position.distance_squared_to(v.global_position))
	return out


## Взять под погрузку то, что по раскладу нужно и уже есть: держать в шлюпках места людям, плоты привязать за шлюпками.
static func _adopt(s: Squad) -> void:
	var o := s.stowing
	var p: Dictionary = o.plan
	var boats := boats_by(s, o.v).slice(0, int(p.boats))
	var rafts := rafts_by(s, o.v).slice(0, int(p.rafts))
	for i in boats.size():
		(boats[i] as Vehicle).kept = int(p.keep[i])
		var r: Rowers = s.teams()[i] if i < s.teams().size() else s.another()
		r.v = boats[i]
		r.raft = rafts[i] if i < rafts.size() else null
	# Запись о лодке одна: бывшая третья могла стать второй.
	for r: Rowers in s.teams().slice(boats.size()):
		if is_instance_valid(r.v) and r.v in boats or is_instance_valid(r.raft) and r.raft in rafts:
			r.release()
	for i in rafts.size():
		(rafts[i] as Vehicle).kept = clampi(int(p.ride) - i * Manifest.RIDE, 0, Manifest.RIDE)
	o.more = rafts + boats.slice(1)


## Мест под людей больше не держат: погрузка кончилась или началась другая.
static func _unkeep(s: Squad) -> void:
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and (n as Vehicle).kept >= 0 and (n as Vehicle).global_position.distance_to(G.player.global_position) < NEAR * 3.0:
			(n as Vehicle).kept = -1


## Ближняя к этому месту своя шлюпка с вёслами, годная по условию.
static func _boat(s: Squad, near: Vehicle, but: Array, ok: Callable) -> Vehicle:
	var best: Vehicle = null
	var bd := Rowers.NEAR
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o == null or o in but or o.rows.is_empty() or not o.visible or not Rowers.fits(o, s) or Pilot.depth(o.global_position) < 0.2:
			continue
		var d := o.global_position.distance_to(near.global_position)
		if d < bd and ok.call(o):
			bd = d
			best = o
	return best


## Что лежит на борту в таре: вещь -> сколько.
static func things(v: Vehicle) -> Dictionary:
	var all := {}
	for st: Dictionary in Hold.boxes(v):
		for q: Dictionary in st.get("load", []):
			all[q.id] = int(all.get(q.id, 0)) + int(q.get("n", 1))
	return all


## Где встать у борта, чтобы подать: [место, вплавь ли, откуда плыть]. Пусто - не достать.
static func _side(s: Squad, v: Vehicle) -> Array:
	var d := (s.depot - v.global_position) * Vector3(1, 0, 1)
	if d.length() < 0.1:
		d = Vector3.RIGHT
	d = d.normalized()
	# Борт ближе носа и кормы: выходим из коробки корпуса в сторону лагеря.
	var b := v.global_basis.orthonormalized()
	var hx := v._wide * 0.5 + 0.55
	var hz := v._len * 0.5 + 0.35
	var lx := absf(d.dot(b.x))
	var lz := absf(d.dot(b.z))
	var k := minf(hx / maxf(lx, 0.001), hz / maxf(lz, 0.001))
	var by := v.global_position + d * k
	by.y = G.world.top(by.x, by.z)
	if Pilot.depth(by) < 1.15:
		return [by, false, by]
	# У борта уже по горло: дальше всех заходят туда, где по пояс, и подают через воду. Не дотянуться - на ялике.
	var from := (s.depot - by) * Vector3(1, 0, 1)
	var far := minf(from.length(), NEAR)
	var ford := Vector3.INF
	var r := 0.5
	while r < far:
		var p := by + from.normalized() * r
		if Pilot.depth(p) < 1.05:
			ford = Vector3(p.x, G.world.top(p.x, p.z), p.z)
			break
		r += 0.5
	if ford == Vector3.INF:
		return []
	if r <= REACH:
		return [ford, false, ford]
	var l := G.world.water_level(ford.x, ford.z)
	by.y = l if l > -900.0 else G.world.water_level(by.x, by.z)
	return [by, true, Vector3(ford.x, by.y, ford.z)]


## Есть ли что выгружать: груз или своя тара, пусть и пустая.
static func laden(v: Vehicle) -> bool:
	return not things(v).is_empty() or not Tare.aboard(v).is_empty() or not Tare.afoot(v).is_empty()


static func _busy(s: Squad, but: Person = null) -> bool:
	return s.mates.any(func(m: Dictionary) -> bool: return m.job == "stow" and s.person(m) and s.person(m) != but and not s.person(m)._steps.is_empty())


## Следующая ноша этого человека. Пусто - нечего или ждут.
static func work(s: Squad, q: Person) -> Array:
	var o := s.stowing
	if o.is_empty():
		return []
	var v: Vehicle = o.v if is_instance_valid(o.v) else null
	if v == null or v.lost or v.sunk or s.depot == Vector3.INF or v.global_position.distance_to(s.depot) > NEAR + 15.0:
		return _done(s, Lang.t("Шлюпка ушла: погрузку бросили"), "bad")
	if o.has("row") or o.has("after") or o.has("todo") or o.get("leg", "") != "":
		return []  # шлюпку ведут или строят: остальные ждут у груза
	if o.get("boats", false):
		return _ferried(s, q, v)
	if o.out:
		return _off(s, q, v)
	return _on(s, q, v)


static func _load_of(id: String, have: int) -> int:
	return mini(have, maxi(1, int(38.0 / maxf(0.1, Items.weight({"id": id, "n": 1})))))


## Сколько кг ещё возьмёт эта посудина, считая то, что к ней уже несут.
static func _free(s: Squad, v: Vehicle) -> float:
	return 0.0 if s.stowing.get("full", {}).has(v.get_instance_id()) else Hold.room(v) - float(s.stowing.going.get(v.get_instance_id(), 0.0))


## Весит ли остаток в лагере больше, чем унесёт плот.
static func _left(s: Squad) -> float:
	var w := 0.0
	for id: String in s.store:
		if not id in ["boat", "raft"] and s._spare(id, true) > 0:
			w += Items.weight({"id": id, "n": 1}) * s._spare(id, true)
	return w


## Что нести следующим: {id, kg} - вещь руками, {box, load, kg} - тара из лагеря с тем, что в ней. Пусто - нечего. Длинное ложится на дно
## первым, потом тара, потом то, чему тары не хватило, а пустую берут последней, если есть куда.
static func _what(s: Squad, to: Vehicle, whole := true) -> Dictionary:
	var o := s.stowing
	var ids := s.store.keys().filter(func(k: String) -> bool: return s._spare(k, true) > 0 and not k in ["boat", "raft"])
	var kg := func(k: String) -> float: return Items.weight({"id": k, "n": 1})
	if Hold.plain(to):
		var packed: bool = o.get("packed", {}).has(to.get_instance_id())  # под банками больше не ляжет
		var long := ids.filter(func(k: String) -> bool: return Burden.is_long(k))
		long.sort_custom(func(a: String, b: String) -> bool: return Burden.size_of(a).x > Burden.size_of(b).x)
		if not long.is_empty() and not packed:
			return {"id": long[0], "kg": kg.call(long[0])}  # брёвна раньше досок: доски лягут рядом
		ids = ids.filter(func(k: String) -> bool: return not Burden.is_long(k))
	var free := Tare.standing(s).filter(func(p: Build.Piece) -> bool: return not o.held.has(p.id)) if whole and not o.get("cramped", {}).has(to.get_instance_id()) else []
	var taken := int(o.seats.get(to.get_instance_id(), 0))
	for p: Build.Piece in free:
		if Hold.place(to, p.data.st.id, taken).is_empty():
			continue
		var load := Tare.fill(s, p, free, _free(s, to))
		if not load.is_empty():
			return {"box": p, "load": load, "kg": Tare.weight(p.data.st.id, load)}
	# Камень и глину берут последними: они подождут и второй ходки, а еда и снасть - нет.
	ids.sort_custom(func(a: String, b: String) -> bool: return not a in Stash.PILED and b in Stash.PILED)
	for k: String in ids:
		return {"id": k, "kg": kg.call(k)}
	for p: Build.Piece in free:
		var at := Hold.place(to, p.data.st.id, taken)
		if not at.is_empty() and not at.mid and _free(s, to) > 12.0:
			return {"box": p, "load": {}, "kg": Tare.weight(p.data.st.id, {})}
	return {}


static func _on(s: Squad, q: Person, v: Vehicle) -> Array:
	var o := s.stowing
	var ship := not Rowers.fits(v, s) and not v.is_raft()
	var to := v
	if ship and _far(s, v):
		to = _tender(s, v)
	var what := _what(s, to)
	if to != v:
		# Судно на рейде: набивают шлюпку, и двое отвозят её к борту.
		if what.is_empty() and not laden(to):
			return _wait(s, Lang.t("Всё погружено") if _left(s) <= 0.0 else Lang.t("Больше не влезает, на берегу осталось %d кг") % roundi(_left(s)))
		if what.is_empty() or _free(s, to) < 12.0:
			return [] if _busy(s, q) else _voyage(s, v, to)
	else:
		if what.is_empty() and _left(s) <= 0.0:
			return _wait(s, _told(s))
		# Сперва плоты, они для груза и связаны, а в шлюпки - на то, что осталось от людей.
		var all := (o.more as Array).filter(func(e: Variant) -> bool: return is_instance_valid(e) and (e as Vehicle).is_raft()) + [v] + (o.more as Array).filter(func(e: Variant) -> bool: return is_instance_valid(e) and not (e as Vehicle).is_raft())
		to = null
		for e: Vehicle in all:
			what = _what(s, e)
			if not what.is_empty() and _free(s, e) >= minf(12.0, what.kg):
				to = e
				break
		if to == null:
			return _more(s, v)
	if _bring(s, to):
		return []
	var side := _side(s, to)
	if side.is_empty():
		return _done(s, Lang.t("До берега далеко: подгони судно ближе"), "bad")
	if what.has("box"):
		return _tote(s, q, to, side, what)
	var id: String = what.id
	var kg := maxf(0.05, Items.weight({"id": id, "n": 1}))
	var n := mini(_load_of(id, s._spare(id, true)), maxi(1, int(_free(s, to) / kg)))
	s.spend({id: n})
	var key := to.get_instance_id()
	var due := {id: n}
	o.going[key] = float(o.going.get(key, 0.0)) + n * kg
	var free := func() -> void:
		if o.has("going"):
			o.going[key] = maxf(0.0, float(o.going.get(key, 0.0)) - n * kg)
	var back := func() -> void:
		if due.is_empty():
			return
		free.call()
		for k: String in due:
			s.add(k, int(due[k]))
		due.clear()
	var into := func() -> void:
		free.call()
		due.clear()
		var left := _stow(to, id, n) if is_instance_valid(to) else n
		if left > 0:
			s.add(id, left)
			(o.get_or_add("packed" if Burden.is_long(id) and is_instance_valid(to) and Hold.plain(to) else "full", {}) as Dictionary)[key] = true
		G.snd.at("place_wood2", q.global_position, -8.0)
	var carry := Burden.hand(id, n)
	var steps := [{"go": s._by_depot(q), "r": 1.6, "do": "lift", "t": 0.8, "face": s.depot, "carry": "", "undo": back, "due": due, "fn": Callable()}]
	steps.append_array(_cross(side, q, carry, back, due, "drop", into, to.global_position))
	return steps


## Положить на борт. В лодке вещь ложится сама собой, а в трюм судна - в его тару. Возвращает, что не влезло.
static func _stow(v: Vehicle, id: String, n: int) -> int:
	if Cargo.is_cargo(id):
		while n > 0 and Tare.put(v, id, []):
			n -= 1
		return n
	return Hold.heap(v, id, n) if Hold.plain(v) else Hold.stow(v, id, n)


## Взять из лагеря бочонок или ящик вместе с тем, что в нём, отнести и привязать на борту.
static func _tote(s: Squad, q: Person, to: Vehicle, side: Array, what: Dictionary) -> Array:
	var o := s.stowing
	var kind: String = what.box.data.st.id
	var kg := float(what.kg)
	var key := to.get_instance_id()
	var load: Dictionary = what.load
	o.seats[key] = int(o.seats.get(key, 0)) + 1
	o.going[key] = float(o.going.get(key, 0.0)) + kg
	var free := func() -> void:
		o.seats[key] = maxi(0, int(o.seats.get(key, 0)) - 1)
		o.going[key] = maxf(0.0, float(o.going.get(key, 0.0)) - kg)
	var land := func(up: bool) -> bool:
		if not is_instance_valid(to):
			return false
		if not up:
			for k: String in load:
				s.add(k, _stow(to, k, int(load[k])))  # тару тем временем унесли: несли то, что в ней было
			return true
		if Tare.put(to, kind, Tare.load_of(load)):
			return true
		(o.get_or_add("cramped", {}) as Dictionary)[key] = true
		return false
	var c := Tare.tote(s, q, what.box, load, o.held, free, land)
	return [c.step] + _cross(side, q, kind, c.back, c.due, "drop", c.into, to.global_position)


## Что сказать в конце: сколько легло и на чём.
static func _told(s: Squad) -> String:
	var kg := func(e: Vehicle) -> int:
		var all := things(e)
		var w := 0.0
		for id: String in all:
			w += Items.weight({"id": id, "n": 1}) * int(all[id])
		return roundi(w)
	var said := ""
	for e: Variant in s.stowing.get("more", []):
		if is_instance_valid(e) and not things(e).is_empty():
			said += (Lang.t(", на плоту %d кг") if (e as Vehicle).is_raft() else Lang.t(", во второй шлюпке %d кг")) % kg.call(e)
	if said == "":
		return Lang.t("Всё погружено")
	return Lang.t("Всё погружено: в шлюпке %d кг") % kg.call(s.stowing.v) + said


# --- шлюпку ведут на вёслах


## Далеко ли до борта от кромки берега: пешком туда не подать.
static func _far(s: Squad, v: Vehicle) -> bool:
	var side := _side(s, v)
	return not side.is_empty() and side[1]


## Подвести шлюпку к берегу у лагеря, если она на глубине. true - ведут, подождите.
static func _bring(s: Squad, v: Vehicle) -> bool:
	var o := s.stowing
	if o.tried.has(v.get_instance_id()) or v.is_raft() or v.rows.is_empty() or not Rowers.fits(v, s) or not _far(s, v):
		return false
	var at := _berth(s, v)
	if at == Vector3.INF:
		o.tried[v.get_instance_id()] = true
		return false
	return _row(s, v, at, true)


## Где ей встать: вода у лагеря, не занятая другой лодкой. Без v - где столкнуть в воду ту, что ещё построят.
static func _berth(s: Squad, v: Vehicle) -> Vector3:
	var long := v._len if v else 5.0
	var w := Squad.bank_of(s.depot, NEAR)
	if w == Vector3.INF:
		return w
	var t := ((w - s.depot) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
	for k: float in [0.0, 5.0, -5.0, 9.0, -9.0, 14.0, -14.0]:
		var p := Squad.bank_of(s.depot + t * k, NEAR) if k != 0.0 else w
		if p != Vector3.INF and G.game.vehicles.get_children().all(func(n: Node) -> bool: return n == v or not n is Vehicle or (n as Vehicle).lost or G.flat((n as Vehicle).global_position - p).length() > ((n as Vehicle)._len + long) * 0.5 + 1.0):
			return p
	return w


## Двое (на одной паре вёсел - один) садятся и гребут туда. false - некому или не на чем.
static func _row(s: Squad, v: Vehicle, to: Vector3, ashore: bool) -> bool:
	var o := s.stowing
	var r: Rowers = s.rowers if v == o.v or v == o.get("by") else null
	for e: Rowers in s.teams():
		if e.v == v:
			r = e
	if r == null:
		r = s.another()
	var men := s.mates.filter(func(m: Dictionary) -> bool: return m.job == "stow" and s.person(m) != null and s.person(m)._steps.is_empty() and not m.has("held"))
	if men.is_empty():
		return true
	men.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return s.person(a).global_position.distance_squared_to(v.global_position) < s.person(b).global_position.distance_squared_to(v.global_position))
	men = men.slice(0, clampi(v.rows.size(), 1, 2))
	r.v = v
	r.embark(men)
	r.row_to(to, ashore)
	if r.men.is_empty() or r.to == Vector3.INF and not ashore:
		o.tried[v.get_instance_id()] = true
		for m: Dictionary in men:
			m.job = "stow"
		r._clear()
		return false
	o.row = {"r": r, "v": v, "men": men, "ashore": ashore, "till": Time.get_ticks_msec() + 90000}
	return true


## Раз в секунду: дошла ли шлюпка, готов ли плот или вторая шлюпка, подают ли груз на судно.
static func tick(s: Squad) -> void:
	var o := s.stowing
	if o.is_empty():
		return
	if not is_instance_valid(o.v):
		s.stowing = {}
		return
	if not o.has("row"):
		for v: Variant in [o.v] + o.more:
			if is_instance_valid(v):
				_ease(v)
	if o.has("after"):
		_built(s)
	elif o.has("todo"):
		_begin(s)
	elif o.has("row"):
		_rowed(s)
	elif o.get("leg", "") == "swap":
		_swap(s)


## Грузят у самого берега, и под грузом шлюпка садилась носом на песок, а корма уходила под воду: полный трюм ещё до отплытия. Коснулась
## дна - её сталкивают туда, где глубже: до борта там всё ещё вброд.
static func _ease(v: Vehicle) -> void:
	if v.is_raft() or v._len > 10.6 or v.sunk or v.driven or v.held or not v._touch():
		return
	var best := Vector3.ZERO
	var most := Pilot.depth(v.global_position)
	for i in 12:
		var e := Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0))
		var deep := minf(Pilot.depth(v.global_position + e * v._len * 0.7), 3.0)
		if deep > most:
			most = deep
			best = e
	if best != Vector3.ZERO:
		v.heave(best)


static func _rowed(s: Squad) -> void:
	var o := s.stowing
	var w: Dictionary = o.row
	var r: Rowers = w.r
	var v: Vehicle = w.v if is_instance_valid(w.v) else null
	var late: bool = Time.get_ticks_msec() > int(w.till)
	if v and not v.lost and not v.sunk and not late and not r.men.is_empty() and r.to != Vector3.INF:
		return
	if v and not r.men.is_empty() and w.ashore:
		if r.men.size() > r._in.count(true) and not late:
			return  # ещё садятся
		r.quit(true)
	o.erase("row")
	if v:
		v.moored = true  # держат за верёвку: волной не унесёт
		o.tried[v.get_instance_id()] = true
	if w.ashore or v == null:
		for m: Dictionary in w.men:
			if m in s.mates and m.job in ["follow", "stay", "cutter"]:
				m.job = "stow"
	if o.get("leg", "") == "there":
		o.leg = "swap" if v else ""
	elif o.get("leg", "") == "back":
		o.leg = ""
		for k: String in ["full", "packed", "cramped"]:
			if o.has(k) and is_instance_valid(o.get("by")):
				(o[k] as Dictionary).erase((o.by as Vehicle).get_instance_id())  # шлюпка вернулась пустой: места снова есть


# --- судно на рейде


## Чем возить на судно: своя шлюпка рядом. Нет её - само судно: каждый подгребает к нему на ялике со своей ношей.
static func _tender(s: Squad, v: Vehicle) -> Vehicle:
	var o := s.stowing
	if is_instance_valid(o.get("by")) and Rowers.fits(o.by, s):
		return o.by
	var b := _boat(s, v, [v], func(_e: Vehicle) -> bool: return true)
	if b == null or o.has("slow"):
		return v
	o.by = b
	return b


## Рейс к борту судна.
static func _voyage(s: Squad, v: Vehicle, by: Vehicle) -> Array:
	var d := (by.global_position - v.global_position) * Vector3(1, 0, 1)
	var x := (v.global_basis.x * Vector3(1, 0, 1)).normalized()
	x *= 1.0 if x.dot(d) >= 0.0 else -1.0
	var along := clampf(d.dot(v.global_basis.z), -v._len * 0.22, v._len * 0.22)
	var at := v.global_position + x * (v._wide * 0.5 + by._len * 0.5 + 0.7) + (v.global_basis.z * Vector3(1, 0, 1)).normalized() * along
	s.stowing.leg = "there"
	if not _row(s, by, at, false):
		s.stowing.leg = ""
		s.stowing.slow = true  # грести некому или нечем: возят на яликах
		s.stowing.erase("by")
	elif not s.stowing.has("row"):
		s.stowing.leg = ""
	return []


## У борта: сидящие в шлюпке подают груз наверх или принимают вниз, по одной ноше.
static func _swap(s: Squad) -> void:
	var o := s.stowing
	var by: Vehicle = o.by if is_instance_valid(o.get("by")) else null
	if by == null:
		o.leg = ""
		return
	var a: Vehicle = o.v if o.out else by
	var b: Vehicle = by if o.out else o.v
	# Ящики, бочонки и тюки подают целиком.
	var whole := Tare.aboard(a) + Tare.afoot(a)
	for e: Variant in whole:
		if o.out and Hold.room(by) < 12.0:
			break
		var st := Tare.of(e)
		if o.out and Items.weight(st) > _bears(by):
			continue
		if Tare.board(b, st):
			Tare.unstow(a, e)
			G.snd.at("place_wood2", by.global_position, -6.0)
			return
		if things(a).is_empty():
			break
	# Ящик не вошёл, а в шлюпке уже что-то есть - он поедет следующей ходкой. Не входит и в пустую - его возят по частям, весь рейс.
	# На судно из шлюпки такое тоже перекладывают: в трюме стоит своя тара.
	var loose := _apart(a)
	if o.out and loose.is_empty() and not whole.is_empty() and not laden(by):
		o.gut = true
	var gut: bool = not o.out or o.get("gut", false)
	var all := things(a) if gut else loose
	var id := str(all.keys()[0]) if not all.is_empty() else ""
	var n := _load_of(id, int(all[id])) if id != "" else 0
	var done: bool = id == "" or o.out and Hold.room(by) < 12.0
	if not done:
		# Сперва смотрят, сколько встанет, и берут столько же: вернуть лишнее значило бы сколотить под него на судне новый ящик.
		var left := _stow(b, id, n)
		_take(a, id, n - left, gut)
		if left > 0:
			done = true
			if not o.out and s.stowing.get("full", {}).is_empty():
				# В трюме места нет: что осталось в шлюпке, везут назад и выгружают.
				G.say("%s: %s" % [s.word(), Lang.t("Больше не влезает")], "bad")
				o.v = by
				o.out = true
				o.erase("by")
		G.snd.at("place_wood2", by.global_position, -8.0)
	if not done:
		return
	o.erase("gut")
	if o.out and by != o.v and not laden(by):
		# Сходили впустую: в эту шлюпку не встаёт ничего. Больше её не гоняют, остальное каждый возит на ялике.
		o.slow = true
		o.erase("by")
	elif not o.out and things(by).is_empty():
		# Пустому ящику в трюме места не нашлось: остаётся в шлюпке, а не катается туда и обратно.
		for e: Variant in Tare.aboard(by):
			(e as Build.Piece).data.erase("camp")
		for e: Variant in Tare.afoot(by):
			Tare.of(e).erase("common")
	var r := s.rowers
	var at := _berth(s, by)
	var said := r.row_to(at, true) if at != Vector3.INF else ""
	if said == "" or r.to == Vector3.INF:
		r.quit(true)
	o.leg = "back"
	o.row = {"r": r, "v": by, "men": r.men.duplicate() if not r.men.is_empty() else s.mates.filter(func(m: Dictionary) -> bool: return m.job in ["follow", "stay"]), "ashore": true, "till": Time.get_ticks_msec() + 90000}


## Сколько ещё кг выдержит эта лодка. Мест в ней может быть больше, чем она поднимет.
static func _bears(v: Vehicle) -> float:
	if v.is_raft():
		var b := Rafting.burden(v)
		return (b.y - b.x) * 0.75
	var kg := v._room * 540.0 - maxf(0.0, v.mass - v._room * 200.0)
	if not Hold.benches(v).is_empty():
		kg = minf(kg, Hold.OPEN_KG - float(Hold.boxes(v).reduce(func(w: float, st: Dictionary) -> float: return w + Cargo.weight(st), 0.0)))
	return kg


## Команда судна на берегу, её шлюпки лежат на песке: груз с судна привозят они.
static func _ferried(s: Squad, q: Person, v: Vehicle) -> Array:
	for l: Lighter in s.boats:
		if l._step == "land" and not l.trip and l.laden():
			# Ящик или бочонок сносят вместе с тем, что в нём, россыпь - охапками.
			var box: Dictionary = l.boxes.pop_back() if not l.boxes.is_empty() else {}
			var id := str(l.freight[0][0]) if box.is_empty() else ""
			var n := _load_of(id, int(l.freight[0][1])) if box.is_empty() else 0
			var st: Dictionary = {} if box.is_empty() else box.st if box.own else {"id": box.id, "n": 1, "load": Tare.load_of(box.load)}
			if box.is_empty():
				l.pick(id, n)
			var due := {id: n} if box.is_empty() else Tare.due_of(st)
			var his := [st] if Ration.his(st) else []
			var now := {"l": l, "up": false, "over": false}
			var back := func() -> void:
				if now.over:
					return
				now.over = true
				due.clear()
				his.clear()
				if not now.up and is_instance_valid(now.l) and now.l._step == "land" and not now.l.trip:
					# Не дошёл до шлюпки: всё лежит в ней, как лежало.
					if box.is_empty():
						now.l.put(id, n)
					else:
						now.l.put_box(box.id, box.load, box.st)
				elif box.is_empty():
					s.add(id, n)
				else:
					Tare.land(s, q, st)
			var carry := Burden.hand(id, n) if box.is_empty() else str(box.id)
			var to := s._by_depot(q) if box.is_empty() else Tare.spot(s, box.id) + Vector3(0.9, 0, 0)
			return [{"go": l.global_position, "r": 3.2, "do": "lift", "t": 0.9, "face": l.global_position, "carry": "", "undo": back, "due": due, "his": his, "fn": func() -> void:
					now.up = true
					if is_instance_valid(now.l):
						now.l._show_pile()},
				{"go": to, "r": 1.6, "do": "drop", "t": 0.7, "face": s.depot, "carry": carry, "undo": back, "due": due, "his": his, "fn": func() -> void:
					back.call()
					G.snd.at("place_wood2", q.global_position, -8.0)}]
	if s.boats.is_empty():
		s.stowing.erase("boats")
		return []
	if s.boats.any(func(l: Lighter) -> bool: return l.trip):
		return []
	if not laden(v):
		return _wait(s, Lang.t("Всё выгружено"))
	if _busy(s, q):
		return []
	for l: Lighter in s.boats:
		var men := l.men.filter(func(m: Dictionary) -> bool: return s.person(m) != null and not m.get("watch", false))
		if l._step == "land" and not men.is_empty():
			l.haul(men.slice(0, 3), true)
			return []
	return _wait(s, Lang.t("Грести к судну некому"))


# --- не влезло


## В шлюпку больше не влезает. Берут, что есть рядом, а нет - делают: под небольшой остаток плот, под большой вторую шлюпку.
static func _more(s: Squad, v: Vehicle) -> Array:
	var o := s.stowing
	if _busy(s):
		return []  # у других ещё ноша в руках
	var rest := Manifest.load_of(s)
	if o.has("plan") and not o.has("again") and int(rest.crates) + int(rest.others) > 0:
		# Расклад ошибся: вещи легли не так плотно. Добавляют то, чего не хватило, но один раз.
		o.again = true
		var p: Dictionary = o.plan
		var add := "raft" if int(p.rafts) < int(p.boats) else "boat"
		p["rafts" if add == "raft" else "boats"] += 1
		if add == "boat":
			p.keep.append(mini(2, maxi(0, int(p.people) - 1)))
		o.todo = [add]
		G.say((Lang.t("%s: не всё влезло. Свяжем под остальное ещё плот") if add == "raft" else Lang.t("%s: не всё влезло. Построим под остальное ещё шлюпку")) % s.word(), "ok")
		return []
	return _wait(s, Lang.t("Больше не влезает, на берегу осталось %d кг") % roundi(_left(s)))


## Начать следующую постройку из расклада. Раз в секунду.
static func _begin(s: Squad) -> void:
	var o := s.stowing
	var men := s.mates.filter(func(m: Dictionary) -> bool: return m.job == "stow")
	if men.is_empty():
		return
	var kind: String = (o.todo as Array).pop_front()
	var slip := _berth(s, null)  # не там, где стоит первая: столкнули бы одну на другую
	var bad := BoatOrder.lay(s, slip if slip != Vector3.INF else s.depot) if kind == "boat" else RaftOrder.lay(s, false)
	if bad != "":
		# Построить негде - грузят на то, что есть.
		G.say("%s: %s" % [s.word(), bad], "bad")
		o.again = true
		o.plan["boats" if kind == "boat" else "rafts"] -= 1
		if (o.todo as Array).is_empty():
			o.erase("todo")
		for m: Dictionary in men:
			m.job = "stow"
		_adopt(s)
		return
	o.after = {"men": men, "kind": kind, "wait": 0}
	for m: Dictionary in men:
		m.job = "boats" if kind == "boat" else "raft"


## Плот или шлюпка из расклада готовы: строить следующее или носить.
static func _built(s: Squad) -> void:
	var o := s.stowing
	var w: Dictionary = o.after
	if not s.skiff.is_empty() if w.kind == "boat" else not s.plot.is_empty():
		return
	# Шлюпку ещё сталкивают в воду: ждём, пока закачается у берега.
	w.wait = int(w.wait) + 1
	if w.kind == "boat" and int(w.wait) < 60 and _boat(s, o.v, [o.v] + o.more, func(e: Vehicle) -> bool: return e._afloat and not e.hauling) == null:
		return
	o.erase("after")
	if (o.todo as Array).is_empty():
		o.erase("todo")
	for m: Dictionary in w.men:
		if m in s.mates and m.job != "follow":
			m.job = "stow"
	_adopt(s)


# --- с борта


## Взять вещи с борта. Из тары, которую уносят целиком, не берут, пока не велено её разобрать (gut). Опустела та тара, что ставили под
## этот груз, - её уносят вместе с последней ношей: на борту она не остаётся.
static func _take(v: Vehicle, id: String, n: int, gut := false) -> bool:
	if gut:
		if not Hold.take(v, id, n):
			return false
	else:
		if int(_apart(v).get(id, 0)) < n:
			return false
		var whole := _whole(v)
		var list := Hold.boxes(v).filter(func(st: Dictionary) -> bool: return not whole.any(func(e: Dictionary) -> bool: return is_same(e, st)))
		for st: Dictionary in list.filter(func(e: Dictionary) -> bool: return not Stock.has(e.id)) + list.filter(func(e: Dictionary) -> bool: return Stock.has(e.id)):
			for q: Dictionary in (st.get("load", []) as Array).duplicate():
				if q.id == id and n > 0:
					var k := mini(n, int(q.get("n", 1)))
					q.n = int(q.get("n", 1)) - k
					n -= k
					if int(q.n) <= 0:
						(st.load as Array).erase(q)
		Hold.redraw(v)
	Hold._seen.erase(v.get_instance_id())
	for p: Build.Piece in v.parts.filter(func(e: Build.Piece) -> bool: return e.fix == "lashed" and e.data.has("made")):
		if (p.data.st.get("load", []) as Array).is_empty():
			v.detach(p)
	return true


## Тара, которую с этого судна уносят целиком: и привязанная, и просто брошенная на палубе.
static func _whole(v: Vehicle) -> Array:
	return (Tare.aboard(v) + Tare.afoot(v)).map(func(e: Variant) -> Dictionary: return Tare.of(e))


## Что на борту лежит не в такой таре: кучами, на палетах, в кранцах. Верхнее первым, длинное со дна - последним.
static func _apart(v: Vehicle) -> Dictionary:
	var own := _whole(v)
	var out := {}
	for long in [false, true]:
		for st: Dictionary in Hold.boxes(v):
			if own.any(func(e: Dictionary) -> bool: return is_same(e, st)):
				continue
			for q: Dictionary in st.get("load", []):
				if Burden.is_long(q.id) == long:
					out[q.id] = int(out.get(q.id, 0)) + int(q.get("n", 1))
	return out


static func _off(s: Squad, q: Person, v: Vehicle) -> Array:
	var o := s.stowing
	if not Rowers.fits(v, s) and not v.is_raft() and _far(s, v):
		# Судно на рейде: шлюпка идёт к нему пустой, а назад с грузом.
		var by := _tender(s, v)
		if by != v:
			if not laden(by):
				if not laden(v):
					return _wait(s, Lang.t("Всё выгружено"))
				return [] if _busy(s, q) else _voyage(s, v, by)
			v = by
	elif not laden(v):
		var rest := (o.more as Array).filter(func(e: Variant) -> bool: return is_instance_valid(e) and laden(e))
		if not rest.is_empty():
			v = rest[0]
	if not laden(v):
		var lost := Tare.stray(s, q)
		return lost if not lost.is_empty() else _wait(s, Lang.t("Всё выгружено"))
	var all := _apart(v)
	var asked: Dictionary = o.get_or_add("asked", {})
	var now := Time.get_ticks_msec()
	# На отвязанный ящик игрок смотрит, потому что сам за него берётся: ему уступают, но стоять над ним вечно не будут.
	var box := (Tare.aboard(v) + Tare.afoot(v)).filter(func(e: Object) -> bool:
		return not asked.has(e.get_instance_id()) and (G.player.acts.target != e or now - int(s._lain.get_or_add(e.get_instance_id(), now)) > 10000))
	if all.is_empty() and box.is_empty():
		return []  # остальное уже несут
	if _bring(s, v):
		return []
	var side := _side(s, v)
	if side.is_empty():
		return _done(s, Lang.t("До берега далеко: подгони судно ближе"), "bad")
	if not box.is_empty():
		return _fetch(s, q, v, side, box[0])
	var id: String = all.keys()[0]
	var n := _load_of(id, int(all[id]))
	var due := {}
	var at := {"v": v}  # лодки могло и не стать, пока за ней шли: замыкание держит её через словарь
	# Бросил дело с ношей в руках - она ложится в запас: на борт её обратно не понесут.
	var back := func() -> void:
		for k: String in due:
			s.add(k, int(due[k]))
		due.clear()
	# Тюк исчезает с борта, когда его взяли в руки, а не когда за ним пошли.
	var got := func() -> void:
		var k := mini(n, int(_apart(at.v).get(id, 0))) if is_instance_valid(at.v) else 0
		if k > 0 and _take(at.v, id, k):
			due[id] = k
		else:
			Tare.empty(q)  # разобрали без него
	var carry := Burden.hand(id, n)
	var steps := _cross(side, q, "", back, due, "lift", got, v.global_position, carry)
	steps.append({"go": s._by_depot(q), "r": 1.6, "do": "drop", "t": 0.7, "face": s.depot, "carry": carry, "undo": back, "due": due, "fn": func() -> void:
		back.call()
		G.snd.at("place_wood2", q.global_position, -8.0)})
	return steps


## Снять с борта тару вместе с тем, что в ней, и поставить у склада. Тару самого игрока ставят там же, но она так и остаётся его.
## e - привязанная деталь судна или вещь, брошенная на палубе.
static func _fetch(s: Squad, q: Person, v: Vehicle, side: Array, e: Variant) -> Array:
	var kind: String = Tare.of(e).id
	var key := (e as Object).get_instance_id()
	var asked: Dictionary = s.stowing.get_or_add("asked", {})  # за чем уже пошли: в самой таре не помечают, пометка ушла бы в запись мира
	asked[key] = true
	var on := {"v": v, "p": e if e is Build.Piece else null}  # судна и самой вещи могло не стать: замыкание держит их через словарь
	var due := {}
	var his := []
	var hand := []  # [тара], пока она на плече
	var back := func() -> void:
		asked.erase(key)
		if hand.is_empty():
			return
		due.clear()
		his.clear()
		Tare.land(s, q, hand.pop_back())
	var got := func() -> void:
		var p: Variant = on.p if on.p != null else instance_from_id(key)
		var here: bool = is_instance_valid(on.v) and p != null
		if here and p is LooseItem:
			here = not p.is_queued_for_deletion() and not p.towed and Tare.under(p) == on.v
		elif here:
			here = p in (on.v as Vehicle).parts
		if not here or Ration.private(Tare.of(p)):
			asked.erase(key)
			Tare.empty(q)  # её уже забрал игрок
			return
		var st := Tare.of(p)
		hand.append(st)
		due.merge(Tare.due_of(st))
		if Ration.his(st):
			his.append(st)
		Tare.unstow(on.v, p)
	var steps := _cross(side, q, "", back, due, "lift", got, v.global_position, kind)
	var at := Tare.spot(s, kind)
	steps.append({"go": at + Vector3(0.9, 0, 0), "r": 1.2, "do": "drop", "t": 0.9, "face": at, "carry": kind, "undo": back, "due": due, "fn": func() -> void:
		back.call()
		G.snd.at("place_wood2", q.global_position, -6.0)})
	for step: Dictionary in steps:
		step.his = his
	return steps


## Дорога к борту и дело у него: вброд или на ялике, где ноша лежит на виду. after - что несут обратно к лагерю.
static func _cross(side: Array, q: Person, carry: String, back: Callable, due: Dictionary, what: String, fn: Callable, face: Vector3, after := "") -> Array:
	var by: Vector3 = side[0]
	if not side[1]:
		# Не все в одну точку, но и не в яму рядом с ней: оттуда к берегу вброд уже не вышли бы.
		var near := by + Vector3(G.rng.randf_range(-0.7, 0.7), 0, G.rng.randf_range(-0.7, 0.7))
		if Dockside._deep(near) <= maxf(Dockside._deep(by), 1.0):
			by = near
		var work := {"go": by, "r": 1.7, "do": what, "t": 0.9, "face": face, "carry": carry, "undo": back, "due": due, "fn": fn}
		var dry := _round(by, face)
		if dry == Vector3.INF:
			return [work]
		return [_pass(dry, carry, back, due), work] + ([_pass(dry, after, back, due)] if what == "lift" else [])
	var w: Vector3 = side[2]
	return [{"go": w, "r": 3.4, "do": "drop", "t": 0.3, "carry": carry, "undo": back, "due": due, "fn": Callable()},
		_dory(Rafting.ride(w, by, 0), back, carry),
		{"go": Vector3.INF, "r": 1.0, "do": what, "t": 1.0, "face": face, "carry": carry, "undo": back, "due": due, "fn": fn},
		_dory(Rafting.ride(by, w, 0), back, after)]


static func _pass(at: Vector3, carry: String, back: Callable, due: Dictionary) -> Dictionary:
	return {"go": at, "r": 1.2, "do": "", "t": 0.0, "carry": carry, "undo": back, "due": due, "fn": Callable()}


## Рядом стоит ещё одна лодка: дорога в обход неё о глубине не знает и увела бы с ношей вокруг дальнего борта. Поэтому сперва идут
## берегом до места против своей, а уже оттуда в воду. Отдаёт это место, INF - лодка тут одна. to - сама та, к которой несут.
static func _round(by: Vector3, to: Vector3) -> Vector3:
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and not o.lost and not o.sunk and o.global_position.distance_to(to) > 0.5 and G.flat(o.global_position - by).length() < 9.0 + o._len * 0.5:
			return Boarding.landing(by, 14.0, 0.0, 1.35)  # у борта стоят и поглубже пояса: место уже выбрано
	return Vector3.INF


## Свои шлюпки и плоты с грузом у этого места: что погрузили, то и едят, и берут для дела. Раз в секунду.
static func stores(s: Squad, at: Vector3, far := 45.0) -> Array:
	var now := Time.get_ticks_msec()
	if now > s.hulls_at:
		s.hulls_at = now + 1000
		s.hulls = []
		if s.host == null:
			for n: Node in G.game.vehicles.get_children():
				var o := n as Vehicle
				if o and (Rowers.fits(o, s) or o.is_raft() and o.folk == "" and not o.lost and not o.sunk) and not Hold.boxes(o).is_empty():
					s.hulls.append(o)
	return s.hulls.filter(func(o: Variant) -> bool: return is_instance_valid(o) and G.flat((o as Vehicle).global_position - at).length() < far)


## Взять одну такую вещь из своей шлюпки или с плота. Личное не трогают.
static func grab(s: Squad, at: Vector3, ids: Array) -> String:
	for v: Vehicle in stores(s, at):
		for id: String in ids:
			if Hold.take(v, id):
				return id
	return ""


## Сколько этого лежит в шлюпках и на плотах у склада.
static func afloat(s: Squad, id: String) -> int:
	if s.depot == Vector3.INF:
		return 0
	var n := 0
	for v: Vehicle in stores(s, s.depot):
		n += Hold.count(v, id)
	return n


## Нужно для дела, а лежит в шлюпке: сходить и принести на склад. Пусто - там этого нет или не подойти.
static func draw(s: Squad, q: Person, id: String, want := 1) -> Array:
	if s.depot == Vector3.INF or not s.stowing.is_empty():
		return []
	for v: Vehicle in stores(s, s.depot):
		var have := Hold.count(v, id)
		if have < 1:
			continue
		var side := _side(s, v)
		if side.is_empty():
			continue
		var n := _load_of(id, mini(have, maxi(want, 1)))
		var at := {"v": v}
		var due := {}
		var back := func() -> void:
			for k: String in due:
				s.add(k, int(due[k]))
			due.clear()
		var got := func() -> void:
			var k := mini(n, Hold.count(at.v, id)) if is_instance_valid(at.v) else 0
			if k > 0 and Hold.take(at.v, id, k):
				due[id] = k
			else:
				Tare.empty(q)
		var carry := Burden.hand(id, n)
		var steps := _cross(side, q, "", back, due, "lift", got, v.global_position, carry)
		steps.append({"go": s._by_depot(q), "r": 1.6, "do": "drop", "t": 0.7, "face": s.depot, "carry": carry, "undo": back, "due": due, "fn": func() -> void:
			back.call()
			G.snd.at("place_wood2", q.global_position, -8.0)})
		return steps
	return []


## Ялик перевернули или человека позвали на полдороге - ноша не пропадает.
static func _dory(step: Dictionary, back: Callable, pack: String) -> Dictionary:
	var off: Callable = step.undo
	step.undo = func() -> void:
		off.call()
		back.call()
	step.pack = pack
	return step


## Нести больше нечего. Пока у других ноша в руках, ждут и их.
static func _wait(s: Squad, said: String) -> Array:
	if _busy(s):
		return []
	return _done(s, said, "ok")


static func _done(s: Squad, said: String, kind: String) -> Array:
	s.stowing = {}
	_unkeep(s)
	G.say("%s: %s" % [s.word(), said], kind)
	for m: Dictionary in s.mates:
		if m.job == "stow":
			m.job = "stay"
	return []
