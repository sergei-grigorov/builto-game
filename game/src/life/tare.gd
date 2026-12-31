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


## Место в своём ряду у склада, где ещё ничего не стоит.
static func spot(s: Squad, id: String) -> Vector3:
	var row := ["crate", "keg", "bale"].find("crate" if id == "trunk" else id)
	var all := standing(s)
	for i in 12:
		var at := s.depot + Vector3(-2.2 - maxi(0, row) * 1.1, 0, -1.8 + i * 1.05)
		if all.all(func(p: Build.Piece) -> bool: return G.flat(p.xf.origin).distance_to(G.flat(at)) > 0.7):
			return Vector3(at.x, G.world.top(at.x, at.z), at.z)
	return s.depot


static func stand(s: Squad, id: String, at := Vector3.INF) -> void:
	if at == Vector3.INF or standing(s).any(func(p: Build.Piece) -> bool: return G.flat(p.xf.origin).distance_to(G.flat(at)) < 0.7):
		at = spot(s, id)
	var size := Cargo.size(id)
	G.build.add("lashed", Transform3D(Basis.IDENTITY, at + Vector3(0, size.y * 0.5, 0)), size, {"st": {"id": id, "n": 1, "load": []}, "ropes": 0, "camp_box": 2 if s.sea else 1, "crew": s.name}, true)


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


## Тара отряда на этом судне, верхняя первой.
static func aboard(v: Vehicle) -> Array:
	var out := v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed" and p.data.has("camp") and p.data.has("st"))
	out.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.y > b.xf.origin.y)
	return out


## Поставить принесённую тару на борт и привязать.
static func put(v: Vehicle, id: String, load: Array) -> bool:
	return Hold.more(v, id, {"st": {"id": id, "n": 1, "load": load}, "ropes": 1, "camp": 1})
