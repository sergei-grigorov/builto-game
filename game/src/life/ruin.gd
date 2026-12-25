class_name Ruin
extends RefCounted
## Жильё отряда ломает сам старший: шалаши лагеря, дома, палубу и переборки судна, койки. Считаются не удары, а то, чего не стало: сломал
## и поставил другое - никто не в обиде. Деталь-другая - ворчат, жить негде - дух вниз, во второй раз - под стражу: см. Court.PATIENCE.
## Приказ снять лагерь, стапель и брошенное сюда не попадают.

const LOOK := 240.0  # сколько секунд после удара приглядывают за жильём: огонь и обвал делают своё не сразу
const FIX := 20.0  # столько дают, чтобы поставить замену

var c: Court
var list: Array = []  # {k - что это, id, h - дом, v - судно, camp, n - сколько было, most - без скольких жить нельзя, t, said}


func _init(of: Court) -> void:
	c = of


## Игрок ломает или снимает деталь. Звать до того, как её не стало.
static func hit(q: Build.Piece) -> void:
	if q.folk > 0:
		return
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if not s.mates.is_empty():
			s.court.ruin._touch(q)


func _touch(q: Build.Piece) -> void:
	for r: Dictionary in _where(q):
		var had := list.filter(func(o: Dictionary) -> bool: return o.id == r.id)
		if not had.is_empty():
			had[0].t = 0.0
			continue
		r.n = _count(r)
		r.most = {"tent": maxi(3, r.n / 3), "house": maxi(6, r.n / 14), "ship": 6}.get(r.k, 1)
		r.t = 0.0
		r.said = false
		list.append(r)


## Чьё это место: одна деталь бывает и лежанкой, и частью дома.
func _where(q: Build.Piece) -> Array:
	var s := c.s
	var bed: bool = q.fix in ["bed", "sling"]
	if q.v != null:
		if q.v != s.vessel or q.v.docked:
			return []
		if bed:
			return [{"k": "berth", "id": "berth", "v": q.v}]
		return [{"k": "ship", "id": "ship", "v": q.v}] if q.data.get("form", "") in ["deck", "bulk", "door"] else []
	var p := q.xf.origin
	if bed:
		return [{"k": "bed", "id": "bed"}] if q in _beds() else []
	if q.data.has("tent") and not s.camp.is_empty() and p.distance_to(s.camp.at) < 20.0:
		return [{"k": "tent", "id": "tent %d" % int(q.data.tent), "no": int(q.data.tent), "camp": s.camp}]
	if q.data.has("cab"):
		for h: Dictionary in s.cabins.houses:
			if h.built and Cabin._off(h, p) < 0.8 and s.mates.any(func(m: Dictionary) -> bool: return c.at(m).distance_to(p) < 120.0):
				return [{"k": "house", "id": "house %d" % h.get_or_add("no", G.rng.randi() & 0xffffff), "h": h}]
	return []


func _beds() -> Array:
	var s := c.s
	s._beds_at = 0
	s.cabins._beds_t = 0
	s.camp_beds()
	return s._beds + s.cabins.beds()


func _count(r: Dictionary) -> int:
	match str(r.k):
		"berth":
			return r.v.parts.filter(func(o: Build.Piece) -> bool: return o.fix in ["bed", "sling"]).size()
		"ship":
			return r.v.parts.filter(func(o: Build.Piece) -> bool: return o.data.get("form", "") in ["deck", "bulk", "door"]).size()
		"bed":
			return _beds().size()
		"tent":
			return c.s.camp_ids().filter(func(id: int) -> bool: return int((G.build.parts[id] as Build.Piece).data.get("tent", -1)) == int(r.no) and (G.build.parts[id] as Build.Piece).fix == "").size()
	var n := 0
	var at: Vector3 = (r.h.t as Transform3D).origin
	for id in G.build.structure.near(at + Vector3(0, 2.0, 0), (r.h.foot as Rect2).size.length() * 0.5 + 3.0):
		var p: Build.Piece = G.build.parts.get(id)
		n += int(p != null and p.data.has("cab") and p.fix != "bed" and Cabin._off(r.h, p.xf.origin) < 0.8)
	return n


## Уже не жильё: лагерь сняли, судно продали или подняли на стапель, дом перестраивают.
func _gone(r: Dictionary) -> bool:
	match str(r.k):
		"tent":
			return not is_same(r.camp, c.s.camp)
		"house":
			return not r.h.built or not r.h in c.s.cabins.houses
		"berth", "ship":
			return not is_instance_valid(r.v) or r.v != c.s.vessel or r.v.docked
	return false


## Раз в секунду из Court.tick.
func tick(dt: float) -> void:
	if list.is_empty():
		return
	for r: Dictionary in list.duplicate():
		r.t = float(r.t) + dt
		if float(r.t) > LOOK or _gone(r) or not c.mutiny.riot.is_empty() or Brig.holds():
			list.erase(r)
			continue
		var bed: bool = r.k in ["bed", "berth"]
		if bed and float(r.t) < FIX:
			continue  # снял и переносит на другое место
		var now := _count(r)
		var lost := int(r.n) - now
		if lost > 0 and lost < int(r.most) and not r.said:
			r.said = true
			c.feel(Lang.t("ломаешь наше жильё"), -0.08, 3.0)
			c._cheer(c.s.mates[0], [Lang.t("%s: эй, мы же там спим!"), Lang.t("%s: командир, ты чего? Оставь стену")], "bad")
		if lost < int(r.most) or float(r.t) < FIX and lost < int(r.most) * 2 and now > 0:
			continue
		if bed and now >= c.s.mates.size():
			continue  # лишнее место, спать всем есть где
		list.erase(r)
		_judge(r)


func _judge(r: Dictionary) -> void:
	var bed: bool = r.k in ["bed", "berth"]
	c.feel(Lang.t("оставил нас без койки") if bed else Lang.t("сломал наше судно") if r.k == "ship" else Lang.t("сломал наш лагерь"), -0.3 if bed else -0.55, 8.0)
	if c.strike("break"):
		c.mutiny.surround("break", true)
	elif not bed and not _roof():
		c.mutiny.surround("break")
	else:
		c.note({"tent": Lang.t("Шалаш развалился: сломал его ты. Второй раз терпеть не станут"), "house": Lang.t("В доме больше не жить: сломал его ты. Второй раз терпеть не станут"), "ship": Lang.t("Палуба разворочена: сломал её ты. Второй раз терпеть не станут")}.get(r.k, Lang.t("Людям негде спать: места убрал ты. Второй раз терпеть не станут")))
		c._cheer(c.s.mates[0], [Lang.t("%s: и где нам теперь спать?"), Lang.t("%s: своими же руками всё и развалил")], "bad")


## Осталось ли у людей хоть какое-то целое жильё.
func _roof() -> bool:
	var s := c.s
	if s.sea and is_instance_valid(s.vessel) and not s.ashore:
		return false  # на судне оно одно
	return _beds().size() * 2 >= s.mates.size()


## Человек отряда со зла разнёс угол шалаша: несколько палок долой. Возвращает, что сломано: [вещь, место, размер, data].
static func tear(s: Squad) -> Array:
	var out := []
	if s.camp.is_empty():
		return out
	var ids := s.camp_ids().filter(func(id: int) -> bool: return (G.build.parts[id] as Build.Piece).fix == "")
	if ids.is_empty():
		return out
	var p: Vector3 = (G.build.parts[ids[-1]] as Build.Piece).xf.origin
	ids.sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.distance_squared_to(p) < (G.build.parts[b] as Build.Piece).xf.origin.distance_squared_to(p))
	for id: int in ids.slice(0, 3):
		if G.build.parts.has(id):
			var q: Build.Piece = G.build.parts[id]
			out.append([q.item, G.xf_arr(q.xf), G.arr(q.size), {"nail": true, "tent": q.data.tent}])
			G.build.remove(id)
	G.snd.at("thud", p)
	return out


## Сломал - сам и поставил обратно.
static func mend(list: Array) -> void:
	for q: Array in list:
		G.build.add(q[0], G.arr_xf(q[1]), G.vec(q[2]), q[3], true)
