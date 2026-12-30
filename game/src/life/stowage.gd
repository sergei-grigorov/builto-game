class_name Stowage
extends RefCounted
## Приказ отряду: снести запас лагеря в шлюпку, на плот или на судно - и обратно на берег. Носят охапками от кучи к борту. Стоит судно
## у самого берега - подают через борт, а на глубине подплывают к нему на связке. Что куда легло, помнит сама тара на борту, см. Hold.

const NEAR := 60.0  # дальше от лагеря груз не носят, м
const WADE := 9.0  # на столько от кромки ещё подают вброд, м


## Куда грузят: шлюпка с игроком, та, где сидит отряд, или ближнее своё судно у берега.
static func craft(s: Squad) -> Vehicle:
	var p := G.player
	for o: Vehicle in [p.vehicle, p.deck, s.rowers.v, s.vessel]:
		if _fits(o, s) and o.global_position.distance_to(p.global_position) < NEAR:
			return o
	var best: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o and o.global_position.distance_to(p.global_position) < (NEAR if best == null else best.global_position.distance_to(p.global_position)) and _fits(o, s):
			best = o
	return best


static func _fits(o: Vehicle, s: Squad) -> bool:
	if not is_instance_valid(o) or o.folk != "" or o.lost or o.sunk or o.stowed != null or o.hauling or o.held or not o._wheels.is_empty() or o._len < 3.0:
		return false
	var c := G.folk.fleet.of(o)
	return c == null or c == s or c == G.folk.crew


## Приказ. out - с борта на берег. Пусто - взялись, иначе почему нельзя.
static func lay(s: Squad, out: bool) -> String:
	var v := craft(s)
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
		s.depot = dry + d * 3.0
		s.depot.y = G.world.top(s.depot.x, s.depot.z)
	if _side(s, v).is_empty():
		return Lang.t("До берега далеко: подгони судно ближе")
	if out and things(v).is_empty():
		return Lang.t("На борту груза нет")
	if not out and s.spare_all() <= 0:
		return Lang.t("Грузить нечего: запас лагеря пуст")
	if not s.rowers.men.is_empty():
		s.rowers.quit()  # со скамьи груз не носят
	s.stowing = {"v": v, "out": out, "full": false}
	return ""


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
	var w := Squad.bank_of(s.depot, NEAR)
	if w == Vector3.INF:
		return []
	by.y = w.y
	return [by, G.flat(by - w).length() > 2.5, w]


## Следующая охапка этого человека. Пусто - нечего.
static func work(s: Squad, q: Person) -> Array:
	var o := s.stowing
	if o.is_empty():
		return []
	var v: Vehicle = o.v if is_instance_valid(o.v) else null
	if v == null or v.lost or v.sunk or s.depot == Vector3.INF or v.global_position.distance_to(s.depot) > NEAR + 15.0:
		return _done(s, Lang.t("Шлюпка ушла: погрузку бросили"), "bad")
	var side := _side(s, v)
	if side.is_empty():
		return _done(s, Lang.t("До берега далеко: подгони судно ближе"), "bad")
	return _off(s, q, v, side) if o.out else _on(s, q, v, side)


static func _load_of(id: String, have: int) -> int:
	return mini(have, maxi(1, int(38.0 / maxf(0.1, Items.weight({"id": id, "n": 1})))))


static func _on(s: Squad, q: Person, v: Vehicle, side: Array) -> Array:
	var id := ""
	for k: String in s.store:
		if s._spare(k, true) > 0 and not k in ["boat", "raft"]:
			id = k
			break
	if id != "" and s.stowing.full:
		return _raft(s, v)
	if id == "":
		return _wait(s, Lang.t("Всё погружено"))
	var n := _load_of(id, s._spare(id, true))
	s.spend({id: n})
	var due := {id: n}
	var back := func() -> void:
		for k: String in due:
			s.add(k, int(due[k]))
		due.clear()
	var into := func() -> void:
		var left := Hold.stow(v, id, n) if is_instance_valid(v) else n
		if left > 0 and is_instance_valid(s.rowers.raft) and s.rowers.v == v:
			# На плот - сколько держат брёвна.
			var k := mini(left, int(Hold.room(s.rowers.raft) / maxf(0.1, Items.weight({"id": id, "n": 1}))))
			left -= k - Hold.stow(s.rowers.raft, id, k) if k > 0 else 0
		due.clear()
		if left > 0:
			s.add(id, left)
			if not s.stowing.is_empty():
				s.stowing.full = true
		G.snd.at("place_wood2", q.global_position, -8.0)
	var carry := "log" if id == "log" else "plank" if id == "plank" else "block"
	var steps := [{"go": s._by_depot(q), "r": 1.6, "do": "lift", "t": 0.8, "face": s.depot, "carry": "", "undo": back, "due": due, "fn": Callable()}]
	steps.append_array(_cross(side, q, carry, back, due, "drop", into, v.global_position))
	return steps


## В шлюпку больше не влезает. Второй шлюпки ради остатка не строят: его кладут на плот, и он пойдёт за ней на верёвке.
static func _raft(s: Squad, v: Vehicle) -> Array:
	var r := s.rowers
	if s.mates.any(func(m: Dictionary) -> bool: return m.job == "stow" and s.person(m) and not s.person(m)._steps.is_empty()):
		return []  # у других ещё ноша в руках
	if Hold.benches(v).is_empty():
		return _wait(s, Lang.t("Больше не влезает"))
	if r.v != v:
		r.v = v
		r.raft = null
	if r.raft == null:
		r.raft = r._raft_near()
		if r.raft and not things(r.raft).is_empty() and Hold.room(r.raft) < 40.0:
			r.raft = null
		if r.raft:
			s.stowing.full = false
			return []
	if r.raft != null:
		return _wait(s, Lang.t("Больше не влезает ни в шлюпку, ни на плот"))
	var bad := RaftOrder.lay(s, false)
	if bad != "":
		return _wait(s, Lang.t("Больше не влезает"))
	G.say(Lang.t("%s: в шлюпку больше не влезает. Свяжем плот под остальное и поведём его следом") % s.word(), "ok")
	var men := s.mates.filter(func(m: Dictionary) -> bool: return m.job == "stow")
	s.stowing.after = men
	for m: Dictionary in men:
		m.job = "raft"
	return []


## Плот под остаток связан: носить дальше.
static func tick(s: Squad) -> void:
	if not s.stowing.has("after") or not s.plot.is_empty():
		return
	var men: Array = s.stowing.after
	s.stowing.erase("after")
	if not is_instance_valid(s.stowing.v):
		s.stowing = {}
		return
	s.rowers.raft = s.rowers._raft_near()
	s.stowing.full = s.rowers.raft == null
	for m: Dictionary in men:
		if m in s.mates and m.job != "follow":
			m.job = "stow"


static func _off(s: Squad, q: Person, v: Vehicle, side: Array) -> Array:
	var all := things(v)
	if all.is_empty() and is_instance_valid(s.rowers.raft) and s.rowers.v == v:
		v = s.rowers.raft
		all = things(v)
	if all.is_empty():
		return _wait(s, Lang.t("Всё выгружено"))
	var id: String = all.keys()[0]
	var n := _load_of(id, int(all[id]))
	if not Hold.take(v, id, n):
		return []
	Hold._seen.erase(v.get_instance_id())
	var due := {id: n}
	# Бросил дело с ношей в руках - она ложится в запас: на борт её обратно не понесут.
	var back := func() -> void:
		for k: String in due:
			s.add(k, int(due[k]))
		due.clear()
	var carry := "log" if id == "log" else "plank" if id == "plank" else "block"
	var steps := _cross(side, q, "", back, due, "lift", Callable(), v.global_position, carry)
	steps.append({"go": s._by_depot(q), "r": 1.6, "do": "drop", "t": 0.7, "face": s.depot, "carry": carry, "undo": back, "due": due, "fn": func() -> void:
		due.clear()
		s.add(id, n)
		G.snd.at("place_wood2", q.global_position, -8.0)})
	return steps


## Дорога к борту и дело у него: вброд или на связке. after - что несут обратно к лагерю.
static func _cross(side: Array, q: Person, carry: String, back: Callable, due: Dictionary, what: String, fn: Callable, face: Vector3, after := "") -> Array:
	var by: Vector3 = side[0]
	if not side[1]:
		by += Vector3(G.rng.randf_range(-0.7, 0.7), 0, G.rng.randf_range(-0.7, 0.7))
		return [{"go": by, "r": 1.7, "do": what, "t": 0.9, "face": face, "carry": carry, "undo": back, "due": due, "fn": fn}]
	var w: Vector3 = side[2]
	return [{"go": w, "r": 3.4, "do": "drop", "t": 0.3, "carry": carry, "undo": back, "due": due, "fn": Callable()},
		Rafting.ride(w, by, 0),
		{"go": Vector3.INF, "r": 1.0, "do": what, "t": 1.0, "face": face, "carry": carry, "undo": back, "due": due, "fn": fn},
		Rafting.ride(by, w, 0)]


## Нести больше нечего. Пока у других ноша в руках, ждут и их.
static func _wait(s: Squad, said: String) -> Array:
	for m: Dictionary in s.mates:
		var o := s.person(m)
		if m.job == "stow" and o and not o._steps.is_empty():
			return []
	return _done(s, said, "ok")


static func _done(s: Squad, said: String, kind: String) -> Array:
	s.stowing = {}
	G.say("%s: %s" % [s.word(), said], kind)
	for m: Dictionary in s.mates:
		if m.job == "stow":
			m.job = "stay"
	return []
