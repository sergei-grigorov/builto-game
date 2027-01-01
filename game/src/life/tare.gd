class_name Tare
## Бочонки, ящики и тюки, что стоят в лагере отряда: в них лежит его запас. При погрузке их уносят на борт вместе с тем, что внутри, при
## разгрузке ставят обратно. Новых для этого никто не делает: чему тары не хватило, то несут как есть, см. Burden.

const KINDS: Array[String] = ["keg", "crate", "bale"]  # сундук стоит среди ящиков
const ALL: Array[String] = ["keg", "crate", "trunk", "bale"]


## Вся тара у склада.
static func standing(s: Squad) -> Array:
	var out := []
	for k in KINDS:
		out.append_array(s._tare(k))
	return out


static func _same(a: String, b: String) -> bool:
	return a == b or a in ["crate", "trunk"] and b in ["crate", "trunk"]


## Что положить в эту тару, чтобы нести: вещь -> сколько. free - сколько тары ещё не унесли вместе с этой, kg - сколько войдёт в лодку.
static func fill(s: Squad, p: Build.Piece, free: Array, kg: float) -> Dictionary:
	var kind: String = p.data.st.id
	kg = minf(kg, float(Cargo.KG[kind]) - 1.0) - Items.weight({"id": kind, "n": 1})
	var out := {}
	for pass_ in 2:
		for id: String in s.store:
			var have := s._spare(id, true)
			if have <= 0 or out.has(id) or id in ["boat", "raft"] or Cargo.is_cargo(id) or id in Stash.PILED or Burden.is_long(id):
				continue
			var own := Cargo.box_for(id)
			var kin := free.filter(func(e: Build.Piece) -> bool: return _same(e.data.st.id, own))
			if pass_ == 0:
				if not _same(kind, own):
					continue
			elif not kin.is_empty() or kind == "bale" or kind == "keg" and free.any(func(e: Build.Piece) -> bool: return _same(e.data.st.id, "crate")):
				continue  # для этого стоит своя тара, в тюк твёрдое не кладут, а в бочонок - только если нет ящика
			if Cargo.foul({"id": kind, "load": load_of(out)}, id):
				continue
			var one := maxf(0.02, Items.weight({"id": id, "n": 1}))
			var n := mini(ceili(have / float(maxi(1, kin.size() if pass_ == 0 else 1))), int(kg / one))
			if n > 0 and out.size() < Cargo.PLACES:
				out[id] = n
				kg -= n * one
	return out


static func load_of(what: Dictionary) -> Array:
	var out := []
	for id: String in what:
		out.append({"id": id, "n": int(what[id])})
	return out


static func weight(kind: String, what: Dictionary) -> float:
	return Items.weight({"id": kind, "n": 1, "load": load_of(what)})


## Поднять с земли. false - её тут уже нет.
static func lift(id: int) -> bool:
	if not G.build.parts.has(id):
		return false
	G.build.lifting = true
	G.build.remove(id)
	G.build.lifting = false
	return true


const HEAT := 2.6  # ближе к костру её не ставят, м
const YARD := 8.6  # дальше от середины склада тару не ставят, м


## Место в своём ряду у склада, где ещё ничего не стоит: бочонки к бочонкам, ящики к ящикам. Ряды заняты - рядом, через проход, а и там
## тесно или вода - где угодно вокруг: друг в друга тару не ставят.
static func spot(s: Squad, id: String) -> Vector3:
	var row := maxi(0, ["crate", "keg", "bale"].find("crate" if id == "trunk" else id))
	var busy: Array = standing(s).map(func(p: Build.Piece) -> Vector3: return p.xf.origin)
	for n: Node in G.loose.get_children():
		# Ящик игрока стоит здесь же сам по себе: его тоже обходят.
		if n is LooseItem and not n.is_queued_for_deletion() and Cargo.is_cargo((n as LooseItem).st.id):
			busy.append((n as LooseItem).global_position)
	for x: float in [-2.2 - row * 1.1, -5.5, -6.6, -7.7]:
		for i in 12:
			var at := _vacant(s, s.depot + Vector3(x, 0, -1.8 + i * 1.05), busy)
			if at != Vector3.INF:
				return at
	for r: float in [3.2, 4.3, 5.4, 6.5, 7.6]:
		for i in 20:
			var at := _vacant(s, s.depot + Vector3(cos(i * TAU / 20.0), 0, sin(i * TAU / 20.0)) * r, busy)
			if at != Vector3.INF:
				return at
	return s.depot


static func _vacant(s: Squad, at: Vector3, busy: Array) -> Vector3:
	if G.flat(at - s.depot).length() > YARD or busy.any(func(o: Vector3) -> bool: return G.flat(o).distance_to(G.flat(at)) < 0.9):
		return Vector3.INF
	if G.fires.list.any(func(f: Fire) -> bool: return G.flat(f.global_position).distance_to(G.flat(at)) < HEAT):
		return Vector3.INF  # у огня бочонок тлеет, а от него займутся и шалаши
	at.y = G.world.top(at.x, at.z)
	if absf(at.y - s.depot.y) < 1.6 and G.world.water_level(at.x, at.z) < -900.0 and G.build.structure.near(at + Vector3(0, 0.45, 0), 0.5).is_empty():
		return at
	return Vector3.INF


static func stand(s: Squad, id: String, at := Vector3.INF) -> void:
	if at == Vector3.INF or standing(s).any(func(p: Build.Piece) -> bool: return G.flat(p.xf.origin).distance_to(G.flat(at)) < 0.7):
		at = spot(s, id)
	var size := Cargo.size(id)
	G.build.add("lashed", Transform3D(Basis.IDENTITY, at + Vector3(0, size.y * 0.5, 0)), size, {"st": {"id": id, "n": 1, "load": []}, "ropes": 0, "camp_box": 2 if s.sea else 1, "crew": s.name}, true)


# --- принесли или поставил игрок


const CALM := 4000  # мс: столько ящик стоит нетронутым, прежде чем за ним пойдут. Опустил передохнуть - из рук не выхватывают
const OWN_WAY := 60000  # мс: а этот игрок сам унёс из лагеря, ему виднее, зачем


## Донесли: общую тару ставят в свой ряд, а что в ней - в запас; тара игрока встаёт рядом как есть, со всем, что внутри. Склада уже нет -
## ставят под ноги тому, кто нёс.
static func land(s: Squad, q: Person, st: Dictionary) -> void:
	var camp := s.depot != Vector3.INF
	if camp and not Ration.his(st):
		pour(s, st)
		stand(s, st.id)
		return
	if not Ration.his(st):
		st.common = 1
	var at := spot(s, st.id) if camp else q.global_position if is_instance_valid(q) else G.player.global_position
	G.loose.spawn(st, Transform3D(Basis.IDENTITY, at + Vector3(0, Cargo.size(st.id).y * 0.5 + 0.03, 0)), Vector3.ZERO)


## Что лежит в этой таре: вещь -> сколько.
static func inside(st: Dictionary) -> Dictionary:
	var out := {}
	for e: Dictionary in st.get("load", []):
		out[e.id] = int(out.get(e.id, 0)) + int(e.get("n", 1))
	return out


## Что в руках у несущего тару st: то, что в ней, и она сама. Тара игрока в запас не идёт, её помнят отдельно, см. borne.
static func due_of(st: Dictionary) -> Dictionary:
	return {} if Ration.his(st) else inside(st).merged({st.id: 1})


## Тара самого игрока, которую сейчас несут или везут в шлюпке: дела в запись не идут, а она пропасть не должна, см. Squad.save.
static func borne(s: Squad) -> Array:
	var out := []
	for m: Dictionary in s.mates:
		var q := s.person(m)
		for e: Dictionary in q._steps if q else []:
			for st: Dictionary in e.get("his", []):
				if not out.any(func(o: Dictionary) -> bool: return is_same(o, st)):
					out.append(st)
	for l: Lighter in s.boats:
		for b: Dictionary in l.boxes:
			if b.get("own", false):
				out.append(b.st)
	return out


## Раз в секунду: игрок помог с разгрузкой и поставил общую тару у склада - она там и остаётся, а что в ней, то в запасе отряда. Поставил
## в стороне, а люди ждут без дела - пусть донесут.
static func join(s: Squad) -> void:
	if s.depot == Vector3.INF or s.host != null or s.mates.is_empty() or s.depot.distance_to(G.player.global_position) > 60.0:
		return
	var far := false
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or not b.st.has("common") or not ready(b):
			continue
		if G.flat(b.global_position - s.depot).length() > YARD or absf(b.global_position.y - s.depot.y) > 2.0:
			far = far or int(b.st.common) == 1
			continue
		var kind: String = b.st.id
		var at := b.global_position
		at.y = G.world.surface(at.x, at.z, at.y + 0.5)
		var all := pour(s, b.st)
		b.queue_free()
		stand(s, kind, at)
		G.say(Lang.t("%s: в общий запас. %s") % [s.word(), all] if all != "" else Lang.t("%s: пригодится") % s.word(), "ok")
	if far and not s.afloat and not s.halt.on():
		_help(s)


## Ждущим на месте дел не дают, а ящик, что игрок не донёс, стоит на виду: идёт ближний из них.
static func _help(s: Squad) -> void:
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if m.job != "stay" or q == null or not q._steps.is_empty() or m.has("held") or not q.state in ["idle", "walk"] or s._aboard(q) or q._talk > 0.0 or (q.brain as Mate).late():
			continue
		var steps := stray(s, q)
		if steps.is_empty():
			return
		for e: Dictionary in steps:
			e.gift = true  # разовое дело: его доводят, что бы ни было велено, см. Mate
		q._steps.assign(steps)
		q._on = false
		q._left = 0.0
		return


## Стоит на земле и никому не нужна: её не несут, не катят, она не падает и не плывёт. На судне или на другом ящике - не стоит.
static func ready(b: LooseItem) -> bool:
	if not b.st.id in ALL or b.is_queued_for_deletion() or b.towed or b.linear_velocity.length() > 0.3 or b._wet and Pilot.depth(b.global_position) > 1.0:
		return false
	var z := b.size()
	var c := b.global_position
	var h := G.ray(c, c - Vector3(0, maxf(z.x, maxf(z.y, z.z)) * 0.5 + 0.25, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE, [b.get_rid()])
	return not h.is_empty() and not h.collider is Vehicle


## Всё из тары - в запас отряда. Отдаёт, что там было, одной строкой.
static func pour(s: Squad, st: Dictionary) -> String:
	var names: Array[String] = []
	for q: Dictionary in st.get("load", []):
		s.add(q.id, int(q.get("n", 1)))
		names.append("%s %d" % [Lang.low(Items.title(q.id)), int(q.get("n", 1))])
	return ", ".join(names.slice(0, 4)) + (Lang.t(" и другое") if names.size() > 4 else "")


## Общая тара, брошенная в стороне от склада: отнести к нему целиком. Пусто - такой нет.
static func stray(s: Squad, q: Person, far := 45.0) -> Array:
	var best: LooseItem = null
	var bd := far
	var now := Time.get_ticks_msec()
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or not b.st.has("common") or s._taken.has(b.get_instance_id()) or int(b.get_meta("vain", 0)) > now:
			continue
		if not ready(b) or G.player.acts.target == b:
			s._lain.erase(b.get_instance_id())
			continue
		if now - int(s._lain.get_or_add(b.get_instance_id(), now)) < (CALM if int(b.st.common) == 1 else OWN_WAY):
			continue
		var d := G.flat(b.global_position - s.depot).length()
		if d < bd:
			bd = d
			best = b
	if best == null:
		return []
	var id := best.get_instance_id()
	var kind: String = best.st.id
	var from := best.global_position
	var due := {}
	var got := []  # [она сама], пока на плече
	s._taken[id] = true
	var back := func() -> void:
		s._taken.erase(id)
		if got.is_empty():
			# Не дошёл или позвали: сразу за ней же не посылают, иначе к недоступной ходили бы без конца.
			var b := instance_from_id(id) as LooseItem
			if b:
				b.set_meta("vain", Time.get_ticks_msec() + 30000)
			return
		due.clear()
		land(s, q, got.pop_back())
	var at := spot(s, kind)
	return [{"go": from, "r": 1.3, "do": "lift", "t": 1.0, "face": from, "carry": "", "undo": back, "due": due, "fn": func() -> void:
			var b := instance_from_id(id) as LooseItem
			if b == null or not b.st.has("common") or not ready(b):
				s._taken.erase(id)
				empty(q)  # её уже забрал игрок
				return
			got.append(b.st)
			due.merge(due_of(b.st))
			b.queue_free()},
		{"go": at + Vector3(0.9, 0, 0), "r": 1.2, "do": "drop", "t": 0.9, "face": at, "carry": kind, "undo": back, "due": due, "fn": func() -> void:
			back.call()
			G.snd.at("place_wood2", q.global_position, -6.0)}]


## Пришёл, а брать уже нечего: назад идёт с пустыми руками, с судна - на том же ялике.
static func empty(q: Person) -> void:
	q._steps.assign(q._steps.filter(func(e: Dictionary) -> bool: return e.has("ride")))
	for e: Dictionary in q._steps:
		e.pack = ""


## Взять тару p из лагеря вместе с load и унести. held - что уже кому-то поручено, free - место, что за ней держали, больше не нужно, land(up) -
## поставить, куда несли: up - тара на плече, а не забрал ли её кто раньше; ложь - не встала, тогда несут домой.
## Отдаёт {step - шаг «поднять», back - бросили на полдороге, into - донесли, due - что в руках, см. Squad.in_hand}.
static func tote(s: Squad, q: Person, p: Build.Piece, load: Dictionary, held: Dictionary, free: Callable, land: Callable) -> Dictionary:
	var pid := p.id
	var kind: String = p.data.st.id
	var stood := p.xf.origin - Vector3(0, p.size.y * 0.5, 0)
	s.spend(load)
	held[pid] = true
	var due := load.duplicate()
	var now := {"up": false, "over": false}
	var home := func() -> void:
		due.clear()
		for k: String in load:
			s.add(k, int(load[k]))
		if now.up and s.depot != Vector3.INF:
			stand(s, kind, stood)
	var back := func() -> void:
		if now.over:
			return
		now.over = true
		held.erase(pid)
		free.call()
		home.call()
	var got := func() -> void:
		now.up = lift(pid)
		if now.up:
			due[kind] = 1
	var into := func() -> void:
		if now.over:
			return
		now.over = true
		held.erase(pid)
		free.call()
		if land.call(now.up):
			due.clear()
		else:
			home.call()
		G.snd.at("place_wood2", q.global_position, -6.0)
	var by := (q.global_position - stood) * Vector3(1, 0, 1)
	var from := stood + (by.normalized() if by.length() > 0.1 else Vector3.RIGHT) * 0.95
	from.y = G.world.top(from.x, from.z)
	return {"due": due, "back": back, "into": into, "step": {"go": from, "r": 1.1, "do": "lift", "t": 1.0, "face": stood, "carry": "", "undo": back, "due": due, "fn": got}}


# --- на борту


## Тара на этом судне, которую уносят целиком, верхняя первой. Пустую, что стоит здесь с верфи, оставляют; личное игрока не трогают.
static func aboard(v: Vehicle) -> Array:
	var out := v.parts.filter(func(p: Build.Piece) -> bool:
		if p.fix != "lashed" or not p.data.has("st") or not p.data.st.id in ALL or Ration.private(p.data.st):
			return false
		return p.data.has("camp") or not (p.data.st.get("load", []) as Array).is_empty())
	out.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.y > b.xf.origin.y)
	return out


## Отвязанная и брошенная прямо на палубе или в лодке: её тоже уносят целиком, а не вычерпывают. Верхняя первой.
static func afoot(v: Vehicle) -> Array:
	var out := G.loose.get_children().filter(func(n: Node) -> bool:
		var b := n as LooseItem
		return b != null and not b.is_queued_for_deletion() and b.st.id in ALL and not Ration.private(b.st) and (b.st.has("common") or not (b.st.get("load", []) as Array).is_empty()) and not b.towed and under(b) == v)
	out.sort_custom(func(a: LooseItem, b: LooseItem) -> bool: return a.global_position.y > b.global_position.y)
	return out


## Судно или лодка, на которой стоит эта вещь, хотя бы и на другом ящике. null - она на берегу или в воде.
static func under(b: LooseItem) -> Vehicle:
	var c := b.global_position
	var h := G.ray(c, c - Vector3(0, 1.7, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE, [b.get_rid()])
	if not h.is_empty() and h.collider is Vehicle:
		return h.collider
	if not h.is_empty() and c.y - (h.position as Vector3).y < b.size().length() * 0.5 + 0.2:
		return null
	# Луч прошёл в щель между досками днища: смотрим, внутри ли она корпуса.
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v == null or v.lost:
			continue
		var q := v.global_transform.affine_inverse() * c
		if absf(q.x) < v._wide * 0.42 and absf(q.z) < v._len * 0.44 and q.y > v._lo.y and q.y < v._hi.y + 1.0:
			return v
	return null


## Сама тара вместе с тем, что в ней: что стоит на судне или лежит на палубе.
static func of(e: Variant) -> Dictionary:
	return (e as LooseItem).st if e is LooseItem else (e as Build.Piece).data.st


## Снять её с судна в руки.
static func unstow(v: Vehicle, e: Variant) -> void:
	if e is LooseItem:
		(e as LooseItem).queue_free()
	else:
		v.detach(e)
	Hold._seen.erase(v.get_instance_id())


## Поставить принесённую тару на борт и привязать.
static func put(v: Vehicle, id: String, load: Array) -> bool:
	return board(v, {"id": id, "n": 1, "load": load})


static func board(v: Vehicle, st: Dictionary) -> bool:
	return Hold.more(v, st.id, {"st": st, "ropes": 1, "camp": 1})
