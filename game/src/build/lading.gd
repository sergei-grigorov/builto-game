class_name Lading
extends RefCounted
## Погрузка тяжёлого: пушка, ящик, связка брёвен идут на стропах через борт и люк. Двое стропят, четверо выбирают канат, рея с
## блоком (или портовый кран) выносит груз за борт и ставит над люком, внизу его канатами притягивают из просвета на палубу и катят на
## место. Снимают тем же путём обратно. Сам груз на верёвке - Lift, приказ поставить или снять пушки - Guns.
##
## Место груза: {p: точка мира} - берег и причал, {boat, p} - в осях лодки или плота, {deck: номер, p: точка в осях судна} - на судне.
## Палубы считаются снизу, как в Berth.levels: 0 - трюм, -1 - самая верхняя.
##
## На борту только свои: чужой (грузчик, посыльный лавки) застропит на причале и отойдёт, дальше работает команда судна.

const LIGHT := 40.0  # кг: легче - несут на плече
const GUN := 420.0  # пушка со станком
const PINCH := 0.12  # столько должно остаться с каждой стороны люка
const ROPE := 4  # сколько человек на канате
const NEAR := 34.0  # своих зовут с такого расстояния
const REACH := 7.5  # дальше от блока груз по воздуху не водят

var lifts: Array[Lift] = []
var jobs: Array[Guns] = []
var asks: Array = []  # привезли к борту и ждут, пока команда поднимет: {v, item, body, done, wait}
var _t := 0.0
static var _boards := {}


# --- что за груз


static func weight(item: Dictionary) -> float:
	return float(item.kg) if item.has("kg") else GUN if item.id == "cannon" else Cargo.weight(item)


static func light(item: Dictionary) -> bool:
	return weight(item) <= LIGHT


static func size(item: Dictionary) -> Vector3:
	return Items.get_def("cannon").part.size if item.id == "cannon" else G.loose.size_of(item)


static func world(v: Vehicle, at: Dictionary) -> Vector3:
	if at.has("boat"):
		return (at.boat as Node3D).global_transform * (at.p as Vector3) if is_instance_valid(at.boat) else Vector3.INF
	return v.global_transform * (at.p as Vector3) if at.has("deck") else at.p


# --- люк


## Доски палуб по ярусам, в осях судна: метр вдоль судна -> [Rect2(x, z), ...] на три метра вокруг него. Так просвет ищут по
## десятку досок, а не по всей палубе.
static func boards(v: Vehicle) -> Array:
	var was: Array = _boards.get(v.get_instance_id(), [])
	if not was.is_empty() and int(was[0]) == v.deck_rev:
		return was[1]
	var lv := Berth.levels(v)
	var out := []
	for l in lv:
		out.append({})
	for p in v.parts:
		var form: String = p.data.get("form", "")
		if form != "deck" and not (form == "" and p.fix == "" and p.item in ["plank", "plank_dark"] and p.xf.basis.y.y > 0.95):
			continue
		var i := 0
		for k in lv.size():
			if absf(float(lv[k].y) - p.xf.origin.y) < absf(float(lv[i].y) - p.xf.origin.y):
				i = k
		var e: Array = p.data.get("e", [])
		var r := Rect2()
		for k in maxi(1, e.size() / 3):
			var q := p.xf * (Vector3(e[k * 3], e[k * 3 + 1], e[k * 3 + 2]) if not e.is_empty() else -p.size * 0.5)
			r = Rect2(q.x, q.z, 0, 0) if k == 0 else r.expand(Vector2(q.x, q.z))
		if e.is_empty():
			var q := p.xf * (p.size * 0.5)
			r = r.expand(Vector2(q.x, q.z)).abs()
		for c in range(floori(r.position.y) - 3, ceili(r.end.y) + 4):
			((out[i] as Dictionary).get_or_add(c, []) as Array).append(r)
	if _boards.size() > 12:
		_boards.clear()
	_boards[v.get_instance_id()] = [v.deck_rev, out]
	return out


static func covered(tier: Dictionary, p: Vector2) -> bool:
	for r: Rect2 in tier.get(floori(p.y), []):
		if p.x > r.position.x - 0.03 and p.x < r.end.x + 0.03 and p.y > r.position.y - 0.03 and p.y < r.end.y + 0.03:
			return true  # щель между досками - ещё не просвет
	return false


## Просвет вокруг точки в этом ярусе. Пустой - над головой доски.
static func gap(tier: Dictionary, p: Vector2) -> Rect2:
	if covered(tier, p):
		return Rect2()
	var list: Array = tier.get(floori(p.y), [])
	var lo := p - Vector2(3, 3)
	var hi := p + Vector2(3, 3)
	for r: Rect2 in list:
		if r.position.y < p.y + 0.06 and r.end.y > p.y - 0.06:
			if r.end.x <= p.x + 0.02:
				lo.x = maxf(lo.x, r.end.x)
			elif r.position.x >= p.x - 0.02:
				hi.x = minf(hi.x, r.position.x)
	for r: Rect2 in list:
		if r.position.x < hi.x - 0.05 and r.end.x > lo.x + 0.05:
			if r.end.y <= p.y + 0.02:
				lo.y = maxf(lo.y, r.end.y)
			elif r.position.y >= p.y - 0.02:
				hi.y = minf(hi.y, r.position.y)
	return Rect2(lo, hi - lo)


## Чистый колодец от неба до палубы d. Пустой - закрыт.
static func shaft(v: Vehicle, d: int, p: Vector2) -> Rect2:
	var all := boards(v)
	var out := Rect2(p - Vector2(3, 3), Vector2(6, 6))
	for i in range(d + 1, all.size()):
		var r := gap(all[i], p)
		if r.size.x < 0.1 or r.size.y < 0.1:
			return Rect2()
		out = out.intersection(r)
	return out


static func deck_no(v: Vehicle, deck: int) -> int:
	var n := Berth.levels(v).size()
	return clampi(deck if deck >= 0 else n + deck, 0, maxi(0, n - 1))


## Люк, через который груз попадает на палубу d поближе к near: {h - середина просвета, d - куда его оттащить, hi - с какой палубы
## его сюда спускают (-1 - с неба, реей), e - где он лежит у края люка на той палубе, up - идёт стоймя} или {no - почему нельзя}.
static func hole(v: Vehicle, d: int, s: Vector3, near: Vector3) -> Dictionary:
	var lv := Berth.levels(v)
	var y := float(lv[d].y)
	var all := boards(v)
	var wide := maxf(s.x, s.z) + PINCH * 2.0
	var slim := minf(s.x, s.z) + PINCH * 2.0
	var stand := maxf(slim, s.y + PINCH * 2.0)
	var me := Vector2(near.x, near.z)
	# Сперва люки под сеткой, потом проёмы и открытая палуба, что ближе к месту.
	var spots := []
	for p in v.parts:
		if p.data.get("form", "") == "grate":
			spots.append(Vector2(p.xf.origin.x, p.xf.origin.z))
	var n := ceili(v._len * 0.8 / 0.6)
	var grid := []
	for i in n:
		for x: float in [0.0, 0.24, -0.24]:
			grid.append(Vector2(x * v._wide, (float(i) / n - 0.5) * v._len * 0.8))
	grid.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(me) < b.distance_squared_to(me))
	spots.append_array(grid)
	var bad := []
	for p in v.parts:
		if p.item in ["mast", "cannon", "ladder"] or p.fix in ["helm", "pump", "chest", "barrel", "table", "bed"] or p.data.get("form", "") in ["galley", "bitts", "capstan"]:
			if p.item == "mast" or absf(p.xf.origin.y - y - 0.5) < 1.0:
				bad.append([Vector2(p.xf.origin.x, p.xf.origin.z), 0.55 if p.item == "mast" else maxf(p.size.x, p.size.z) * 0.5])
	var tight := false
	var best := {}
	var bs := 1e9
	for p: Vector2 in spots:
		if p.distance_to(me) - 2.5 > bs:
			continue  # всё равно дальше найденного
		var hi := d
		var r := Rect2(p - Vector2(3, 3), Vector2(6, 6))
		while hi + 1 < lv.size():
			var g := gap(all[hi + 1], p)
			if g.size.x < 0.1 or g.size.y < 0.1:
				break
			r = r.intersection(g)
			hi += 1
		if hi == d and d < lv.size() - 1:
			continue  # над головой сплошная палуба
		var sky := hi == lv.size() - 1
		var c := Vector2(r.get_center().x if r.size.x < 4.0 else p.x, r.get_center().y if r.size.y < 4.0 else p.y)
		if r.size.x > 4.0 or r.size.y > 4.0:
			# Открытая палуба: просвет меряем там, где встанет груз.
			for i in range(d + 1, hi + 1):
				r = r.intersection(gap(all[i], c))
		var flat := minf(r.size.x, r.size.y) >= slim and maxf(r.size.x, r.size.y) >= wide
		var room := 9.0 if sky else float(lv[hi + 1].y) - float(lv[hi].y)
		if not flat and (minf(r.size.x, r.size.y) < stand or s.z + 0.9 > room) or room < s.y + 0.6:
			tight = true
			continue
		var to := _edge(all[d], c, s, me) if not covered(all[d], c) else c
		var from := Vector2.INF if sky else _edge(all[hi], c, s, c)
		if to == Vector2.INF or not sky and from == Vector2.INF:
			continue
		var cost := to.distance_to(me) + (0.0 if flat else 2.5) + (0.0 if sky else 5.0)
		for q: Array in bad:
			cost += maxf(0.0, 0.9 + float(q[1]) - c.distance_to(q[0])) * 6.0 + maxf(0.0, 0.5 + float(q[1]) - to.distance_to(q[0])) * 3.0
		if cost < bs:
			bs = cost
			best = {"h": Vector3(c.x, y, c.y), "d": Vector3(to.x, y, to.y), "up": not flat, "long": r.size.y >= r.size.x, "hi": -1 if sky else hi, "lo": d}
			if not sky:
				best.e = Vector3(from.x, float(lv[hi].y), from.y)
	if best.is_empty():
		best.no = Lang.t("Не пройдёт: люк узок, нужен просвет хотя бы %s на %s м") % [G.fmt(snappedf(slim, 0.1)), G.fmt(snappedf(wide, 0.1))] if tight else Lang.t("На эту палубу нет грузового люка: оставь в верхних палубах проём и закрой его сеткой")
	return best


## Край люка на палубе, куда груз ложится целиком: поближе к to.
static func _edge(tier: Dictionary, c: Vector2, s: Vector3, to: Vector2) -> Vector2:
	var r := gap(tier, c)
	var out := Vector2.INF
	for a: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		var at := c + a * ((r.size.y if a.x == 0.0 else r.size.x) * 0.5 + maxf(s.x, s.z) * 0.5 + 0.3)
		if covered(tier, at) and covered(tier, at + a * 0.6) and (out == Vector2.INF or at.distance_to(to) < out.distance_to(to)):
			out = at
	return out


## Весь путь до палубы d: люки снизу вверх, пока над головой не откроется небо. На многопалубном судне люки сдвинуты, и груз
## идёт ступенями: опустили, прокатили до следующего, опустили ещё. {stages} или {no}.
static func route(v: Vehicle, d: int, s: Vector3, near: Vector3) -> Dictionary:
	var out := []
	var aim := near
	for i in Berth.levels(v).size():
		var h := hole(v, d, s, aim)
		if h.has("no"):
			return h
		out.append(h)
		if int(h.hi) < 0:
			return {"stages": out}
		d = int(h.hi)
		aim = h.e
	return {"no": Lang.t("На эту палубу нет грузового люка: оставь в верхних палубах проём и закрой его сеткой")}


# --- чем поднимать


## Снасть для этого судна: {crane: точка блока} или {spar, pulley}, иначе {no: чего не хватает}. hang - подвесить блок, если он есть в запасе.
static func tackle(v: Vehicle, by: Vector3, hang := false) -> Dictionary:
	for k: String in G.folk._live:
		var port := Dockside._port(G.folk.villages[k])
		if port.has("crane") and G.vec(port.crane).distance_to(v.global_transform * by) < 6.0 + v._len * 0.4:
			var tip: Vector3 = Freight.gear(G.folk.villages[k], v, by).call()
			if G.flat(tip).distance_to(G.flat(v.global_transform * by)) < REACH:
				return {"crane": tip, "base": G.vec(port.crane)}
	if v.rig == null:
		return {"no": Lang.t("Поднять нечем: нужна мачта с реей и блоком или портовый кран у причала")}
	if v.rig.dirty:
		v.rig.refresh()
	var best: Build.Piece = null
	var bd := 1e9
	var bare: Build.Piece = null
	for p in v.rig.spars:
		if not p.fix in ["yard", "boom"] or p.data.get("step", "") == "bow":
			continue
		var c := Rig.pivot(p)
		var arm := p.size.x * (0.5 if p.fix == "yard" else 1.0)
		if arm < v._wide * 0.5 + 0.4:
			continue  # до борта не достаёт
		var far := absf(c.z - by.z)
		var block := v.rig.crane.pulleys.filter(func(q: Build.Piece) -> bool: return v.rig.crane.spar(q) == p)
		if not block.is_empty() and far < bd:
			bd = far
			best = block[0]
		elif bare == null or far < absf(Rig.pivot(bare).z - by.z) - 0.1 or far < absf(Rig.pivot(bare).z - by.z) + 0.1 and p.xf.origin.y < bare.xf.origin.y:
			bare = p
	if best:
		return {"spar": v.rig.crane.spar(best), "pulley": best}
	if bare == null:
		return {"no": Lang.t("Поднять нечем: нужна мачта с реей шире борта или портовый кран у причала")}
	var miss := []
	for q: Array in [["pulley", 1], ["hook", 1], ["rope", 4]]:
		if _stock(v, q[0]) < int(q[1]):
			miss.append("%s %d" % [Lang.low(Items.title(q[0])), q[1]])
	if not miss.is_empty():
		return {"no": Lang.t("На рее нет блока с гаком. Принеси на судно или подвесь сам: %s") % ", ".join(miss)}
	if not hang:
		return {"spar": bare, "pulley": null}
	for q: Array in [["pulley", 1], ["hook", 1], ["rope", 4]]:
		_spend(v, q[0], q[1])
	var e := Vector3(bare.size.x * (0.5 if bare.fix == "yard" else 0.5) - 0.3, -bare.size.y * 0.5, 0)
	v.rig.put("pulley", Transform3D(Basis.IDENTITY, Rig.now(bare) * e), Props.size("pulley"), {"on": [Rig.rid_of(bare), e.x, e.y, e.z], "rid": Rig.fresh(), "len": 1.0})
	v.rig.refresh()
	return tackle(v, by)


## Сколько такого под рукой: в трюме, в запасе команды у берега и в рюкзаке рядом.
static func _stock(v: Vehicle, id: String) -> int:
	var c := G.folk.fleet.of(v)
	var n := Hold.count(v, id)
	if c and c.depot != Vector3.INF and c.depot.distance_to(v.global_position) < 60.0:
		n += c.count(id)
	var s := G.folk.squad
	if s.depot != Vector3.INF and s.depot.distance_to(v.global_position) < 60.0:
		n += s.count(id)
	if G.player.global_position.distance_to(v.global_position) < v._len * 0.5 + 14.0:
		n += G.player.bag.count(id)
	return n


static func _spend(v: Vehicle, id: String, n: int) -> void:
	var k := mini(n, Hold.count(v, id))
	if k > 0:
		Hold.take(v, id, k)
		n -= k
	for s: Squad in [G.folk.fleet.of(v), G.folk.squad]:
		if n > 0 and s != null and s.depot != Vector3.INF and s.depot.distance_to(v.global_position) < 60.0:
			k = mini(n, s.count(id))
			s.store[id] = s.count(id) - k
			n -= k
	if n > 0:
		G.player.bag.take(id, n)


# --- можно ли и кто этим займётся


## Чьи люди служат на этом судне: его команда, отряд игрока на судах игрока и шайка, у которой он в команде.
static func crews(v: Vehicle) -> Array[Squad]:
	var out: Array[Squad] = []
	var c := G.folk.fleet.of(v)
	if c:
		out.append(c)
	if (c or v.folk == "") and not G.folk.squad in out:
		out.append(G.folk.squad)
	for b in G.folk.gang.list:
		if is_instance_valid(b.squad.vessel) and b.squad.vessel == v and not b.squad in out:
			out.append(b.squad)
	return out


## Свой ли человек на этом судне. Остальных на борт не пускают.
static func own(v: Vehicle, q: Person) -> bool:
	if not is_instance_valid(v) or not is_instance_valid(q):
		return false
	if q.brain is Mate:
		return (q.brain as Mate).s in crews(v)
	return v.folk != "" and str(q.village.get("id", "")) == v.folk


## Стоит ли этот человек на судне.
static func aboard(v: Vehicle, at: Vector3) -> bool:
	var o := v.global_transform.affine_inverse() * at
	var lv := Berth.levels(v)
	return absf(o.x) < v._wide * 0.5 and absf(o.z) < v._len * 0.5 and o.y > (float(lv[0].y) if not lv.is_empty() else -2.0) - 0.6


## Кто может взяться: ближние свои, не спят, не у руля на ходу.
static func crew(v: Vehicle) -> Array[Person]:
	var list: Array[Person] = []
	for c in crews(v):
		for m: Dictionary in c.mates:
			var q := c.person(m)
			if q == null or q.state == "sleep" or m.get("out", false) or m.get("away", false) or m.has("cap") and not v.moored and c.go or (q.brain as Mate).haul != null:
				continue
			if q.global_position.distance_to(v.global_position) < v._len * 0.5 + NEAR and not q in list:
				list.append(q)
	return list


## На чём лежит эта точка мира: палуба судна, плот рядом или берег. Место груза с точкой по низу.
static func place_of(v: Vehicle, p: Vector3) -> Dictionary:
	if aboard(v, p):
		var o := v.global_transform.affine_inverse() * p
		return {"deck": Guns.level(v, o.y + 0.3), "p": o}
	var h := G.ray(p + Vector3(0, 0.5, 0), p - Vector3(0, 0.8, 0), G.LAYER_VEHICLE, [v.get_rid()])
	if not h.is_empty() and h.collider is Vehicle:
		var raft := h.collider as Vehicle
		return {"boat": raft, "p": raft.global_transform.affine_inverse() * p}
	return {"p": p}


## Дорога по берегу, которой груз катят: точки по земле. Пусто - катить некуда или не нужно.
static func trail(a: Vector3, b: Vector3) -> Array:
	if G.flat(a).distance_to(G.flat(b)) < 0.8:
		return []
	var pts: Array = [a]
	if a.distance_to(b) > 7.0:
		for q: Array in Parcel.road(a, b).slice(1, -1):
			if int(q[3]) == 0:
				pts.append(Vector3(q[0], q[1], q[2]))
	pts.append(b)
	var out: Array = [a]
	for i in pts.size() - 1:
		var from: Vector3 = pts[i]
		var to: Vector3 = pts[i + 1]
		var n := maxi(1, ceili(from.distance_to(to) / 2.5))
		for k in range(1, n + 1):
			var p := from.lerp(to, float(k) / n)
			if k < n:
				# Над водой путь лежит по настилу, а не по дну под ним: пушка уходила сквозь причал, и грузчики падали следом в воду.
				var low := G.world.surface(p.x, p.z, p.y + 1.2)
				var h := G.ray(Vector3(p.x, p.y + 1.2, p.z), Vector3(p.x, minf(low, p.y) - 0.1, p.z), G.LAYER_TERRAIN | G.LAYER_BUILD)
				p.y = low if h.is_empty() else maxf(low, (h.position as Vector3).y)
			out.append(p)
	return out


## Свободное место на палубе d под груз s, недалеко от люка: {p - низ, в осях судна, yaw}. Пусто - негде.
static func room(v: Vehicle, d: int, s: Vector3) -> Dictionary:
	var lv := Berth.levels(v)
	var r := route(v, d, s, Vector3(0, float(lv[d].y), 0))
	if r.has("no"):
		return {}
	var y := float(lv[d].y)
	var goal: Vector3 = r.stages[0].d
	var mouth: Vector3 = r.stages[0].h
	var free := maxf(s.x, s.z) * 0.5 + 0.35
	# Под люком и там, куда груз опускают, оставляют свободно.
	var shut: Array[Rect2] = []
	for c: Vector3 in [goal, mouth]:
		shut.append(Rect2(c.x - free, c.z - free, free * 2.0, free * 2.0))
	for p in v.parts:
		var o := p.xf.origin
		var form: String = p.data.get("form", "")
		if o.y < y - 0.35 or o.y > y + 2.0 or Rig.soft(p) or form in ["skin", "inner", "trim", "rib", "cap", "keel", "net", "deck", "rail", "balcony", "turret", "beam", "port"] or form == "" and p.fix == "" and p.item != "mast":
			continue
		var m := 0.6 if p.item in ["ladder", "helm"] or form in ["grate", "capstan"] else 0.10
		var a := p.xf * AABB(p.size * -0.5, p.size) if p.item != "mast" else AABB(o - Vector3(0.35, 0, 0.35), Vector3(0.7, 1, 0.7))
		shut.append(Rect2(a.position.x - m, a.position.z - m, a.size.x + m * 2.0, a.size.z + m * 2.0))
	var best := {}
	var bs := 1e9
	var n := int(v._len * 0.42 / 0.3)
	for i in range(-n, n + 1):
		for j in range(-14, 15):
			var c := Vector2(j * 0.25, i * 0.3)
			var cost := c.distance_to(Vector2(goal.x, goal.z)) + maxf(0.0, 0.9 - absf(c.x))
			if cost >= bs:
				continue
			var w: Array = lv[d].wide.get(floori(c.y / 0.25), [0.0, 0.0])
			for turn in 2:
				var e := Vector2(s.x, s.z) * 0.5 if turn == 0 else Vector2(s.z, s.x) * 0.5
				var q := Rect2(c - e, e * 2.0)
				if q.position.x < float(w[0]) + 0.08 or q.end.x > float(w[1]) - 0.08 or shut.any(func(x: Rect2) -> bool: return x.intersects(q)):
					continue
				if [Vector2.ZERO, e * 0.8, -e * 0.8, Vector2(e.x, -e.y) * 0.8, Vector2(-e.x, e.y) * 0.8].all(func(x: Vector2) -> bool: return covered(boards(v)[d], c + x)):
					bs = cost
					best = {"p": Vector3(c.x, y, c.y), "yaw": turn * PI * 0.5}
					break
	return best


## Закреплённые в трюме и на палубах пушки, что ждут своего люка.
static func held(v: Vehicle) -> Array:
	return v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed" and p.data.has("st") and p.data.st.id == "cannon")


## Пройдёт ли такой груз на эту палубу и есть ли чем поднять. Пусто - можно, иначе причина.
static func can(v: Vehicle, deck: int, kg: float, s: Vector3) -> String:
	if not is_instance_valid(v) or v.lost or v.sunk:
		return Lang.t("Судна рядом нет")
	if Berth.levels(v).is_empty():
		return Lang.t("На судне ещё нет палубы")
	if kg <= LIGHT:
		return ""
	var f := route(v, deck_no(v, deck), s, Vector3.ZERO)
	if f.has("no"):
		return f.no
	return tackle(v, f.stages[-1].h).get("no", "")


## Завести подъём. done получает место, куда лёг груз. Нельзя - вернёт null, причину скажет can.
func lift(v: Vehicle, item: Dictionary, from: Dictionary, to: Dictionary, done := Callable()) -> Lift:
	var d := deck_no(v, int(to.get("deck", from.get("deck", -1))))
	if can(v, d, weight(item), size(item)) != "":
		return null
	var l := Lift.new()
	l.v = v
	l.item = item
	l.from = from
	l.to = to
	l.done = done
	l.deck = d
	if not l.plan():
		return null
	lifts.append(l)
	return l


## Шаги для человека, которого ставят на погрузку: первый заводит подъём, остальные встают к нему же. Пусто - груз лёгкий или нельзя.
func steps(_s: Squad, v: Vehicle, item: Dictionary, from: Dictionary, to: Dictionary, q: Person = null) -> Array:
	if light(item):
		return []
	var l: Lift = null
	for o in lifts:
		if o.v == v and is_same(o.item, item):
			l = o
	if l == null:
		l = lift(v, item, from, to)
	return l.join(q) if l else []


## Привезли к борту: лежит на причале, на плоту или в лодке ({p} или {boat, p}, точка по низу). Своя команда поднимет сама: пушку - к
## пустому люку, а нет его - в трюм, остальное - на верхнюю палубу; там и закрепит. Пусто - приняли, груз лёг у борта и ждёт рук;
## иначе причина, и груз остаётся у того, кто привёз. done получает "port", "hold", "deck" или "" - так и остался на берегу.
func receive(v: Vehicle, from: Dictionary, item := {"id": "cannon", "n": 1}, done := Callable()) -> String:
	var no := can(v, 0 if item.id == "cannon" else -1, weight(item), size(item))
	if no != "" and item.id == "cannon":
		var j := Guns.new()
		j.v = v
		no = "" if not j._fit(j.spots()).is_empty() else no
	if no == "" and light(item):
		no = Lang.t("Это носят руками")
	if no != "":
		return no
	var at := world(v, from)
	if at == Vector3.INF:
		return Lang.t("Лодка с грузом ушла")
	var body: LooseItem = G.loose.spawn(item.duplicate(true), Transform3D(Basis(Vector3.UP, v.global_rotation.y), at + Vector3(0, size(item).y * 0.5 + 0.03, 0)), Vector3.ZERO)
	asks.append({"v": v, "item": item, "body": body, "done": done, "wait": 0.0})
	return ""


## Что привезли, поднимают по одному, когда команда свободна.
func _hear() -> void:
	for e: Dictionary in asks.duplicate():
		if e.has("near"):
			_recall(e)
			continue
		if not is_instance_valid(e.v) or e.v.lost or e.v.sunk:
			asks.erase(e)
			continue
		if e.has("job"):
			var j: Guns = e.job
			if j.over:
				asks.erase(e)
				_tell(e, "port" if j.n > 0 else "")
			continue
		if e.has("lift"):
			continue
		if not is_instance_valid(e.body) or (e.body as Node).is_queued_for_deletion():
			asks.erase(e)  # подняли по другому приказу или кто-то забрал
			_tell(e, "port" if e.item.id == "cannon" and of(e.v) != null else "")
			continue
		if of(e.v) != null or lifts.any(func(l: Lift) -> bool: return l.v == e.v):
			continue
		e.wait = float(e.wait) + 1.0
		var v: Vehicle = e.v
		if v.linear_velocity.length() > 1.2 and v.driven:
			continue
		if crew(v).size() < 3:
			if int(e.wait) == 20:
				G.say(Lang.t("Груз лежит у борта: поднять некому, нужно хотя бы трое своих"), "bad")
			continue
		_take_in(e)


func _tell(e: Dictionary, how: String) -> void:
	if e.has("done") and (e.done as Callable).is_valid():
		(e.done as Callable).call(how)


func _take_in(e: Dictionary) -> void:
	var v: Vehicle = e.v
	var s := size(e.item)
	var o: Vector3 = (e.body as LooseItem).global_position - Vector3(0, s.y * 0.5, 0)
	if e.item.id == "cannon":
		var j := Guns.new()
		j.v = v
		j.only = e.body
		if not j._fit(j.spots()).is_empty() and j.check() == "":
			jobs.append(j)
			e.job = j
			return
	var d := 0 if e.item.id == "cannon" else Berth.levels(v).size() - 1
	var to := room(v, d, s) if can(v, d, weight(e.item), s) == "" else {}
	if to.is_empty() and d == 0:
		d = Berth.levels(v).size() - 1
		to = room(v, d, s) if can(v, d, weight(e.item), s) == "" else {}
	if to.is_empty():
		if int(e.wait) % 60 == 5:
			G.say(Lang.t("Груз лежит у борта: на судне для него нет места"), "bad")
		return
	to.deck = d
	var l := Lift.new()
	l.v = v
	l.item = e.item
	l.from = place_of(v, o)
	l.to = to
	l.deck = d
	var short := Guns.new()
	short.v = v
	short._by_z = clampf(float(route(v, d, s, to.p).stages[-1].h.z), -v._len * 0.3, v._len * 0.3)
	var land := short.landing()
	if not l.from.has("boat") and not short.under(l.from) and not land.is_empty() and not land.has("boat"):
		l.trail = Lading.trail(o, land.p)
		l.from = land
	l.done = func(at: Transform3D) -> void:
		asks.erase(e)
		if l.end != "":
			G.say(l.end, "bad")
			_tell(e, "")
			return
		var inv := v.global_transform.affine_inverse()
		var data := {"st": (e.item as Dictionary).duplicate(true), "ropes": 1}
		if e.item.id == "cannon":
			data.wait = true
		v.attach("lashed", v.global_transform * Transform3D(Basis(Vector3.UP, (inv.basis * at.basis).get_euler().y), inv * at.origin), s, data)
		G.say(Lang.t("Пушка в трюме, закреплена: встанет к первому свободному люку") if e.item.id == "cannon" and d == 0 else Lang.t("Груз на палубе, закреплён: %s") % Lang.low(Items.title(e.item.id)), "ok")
		_tell(e, "hold" if d == 0 else "deck")
	if not l.plan():
		return
	(e.body as Node).queue_free()
	e.lift = l
	lifts.append(l)
	_call_hands(l)
	l.hail_near()


## Добрать своих на этот подъём.
func _call_hands(l: Lift) -> void:
	for q in crew(l.v):
		if l.hands.size() < l.need:
			l.join(q)


## Появился пустой люк - пушку из трюма ставят к нему сами, пока судно стоит.
func _fill_ports() -> void:
	for c in G.folk.fleet.crews():
		var v: Vehicle = c.vessel if is_instance_valid(c.vessel) else null
		if v == null or v.lost or v.sunk or v.linear_velocity.length() > 0.6 or of(v) != null or lifts.any(func(l: Lift) -> bool: return l.v == v):
			continue
		var list := held(v).filter(func(p: Build.Piece) -> bool: return p.data.get("wait", false))
		if list.is_empty() or crew(v).size() < 3:
			continue
		var j := Guns.new()
		j.v = v
		j.s = c
		j.only = list[0]
		if j.check() == "":
			jobs.append(j)


## Мир загружен: найти судно и сам груз.
func _recall(e: Dictionary) -> void:
	e.wait = float(e.wait) + 1.0
	for c: Node in G.game.vehicles.get_children():
		var o := c as Vehicle
		if o != null and absf(o._len - float(e.len)) < 0.3 and o.global_position.distance_to(e.near) < 8.0:
			e.v = o
	if e.has("v"):
		Lading.close_nets(e.v, e.get("nets", []))
		e.erase("nets")
		if e.get("air", false):
			# Записали, пока висела на стропах: снова лежит у борта.
			e.body = G.loose.spawn((e.item as Dictionary).duplicate(true), Transform3D(Basis.IDENTITY, e.at), Vector3.ZERO)
		else:
			for c: Node in G.loose.get_children():
				if c is LooseItem and (c as LooseItem).st.id == e.item.id and (c as LooseItem).global_position.distance_to(e.at) < 2.5:
					e.body = c
		if e.has("body"):
			e.erase("near")
			e.wait = 0.0
			return
		e.erase("v")
	if float(e.wait) > 120.0:
		asks.erase(e)


func of(v: Vehicle) -> Guns:
	for j in jobs:
		if j.v == v:
			return j
	return null


func tick(dt: float) -> void:
	for l in lifts.duplicate():
		l.step(dt)
		if l.over and l.hands.is_empty() and l.aids.is_empty():
			lifts.erase(l)
	for l in lifts:
		if not l.over and l.hands.size() < l.need and asks.any(func(e: Dictionary) -> bool: return e.get("lift") == l):
			_call_hands(l)
	_t -= dt
	if _t < 0.0:
		_t = 1.0
		_hear()
		if Engine.get_physics_frames() % 5 == 0:
			_fill_ports()
	for j in jobs.duplicate():
		j.step(dt)
		if j.over:
			jobs.erase(j)


## Груз на вылете реи кренит судно.
func pull() -> void:
	for l in lifts:
		if l.hangs() and is_instance_valid(l.v) and not l.gear.has("crane"):
			l.v.apply_force(Vector3.DOWN * weight(l.item) * 9.8, l.tip() - l.v.global_position)


func save() -> Array:
	var out := jobs.filter(func(j: Guns) -> bool: return not j.over and is_instance_valid(j.v)).map(func(j: Guns) -> Dictionary: return j.save())
	for e: Dictionary in asks:
		if e.has("near"):
			out.append({"ask": e.duplicate()})
		elif is_instance_valid(e.v) and not e.has("job"):
			var hangs := e.has("lift")
			var at: Vector3 = Lading.world(e.v, (e.lift as Lift).from) + Vector3(0, 0.6, 0) if hangs else (e.body as Node3D).global_position if is_instance_valid(e.body) else Vector3.INF
			if at != Vector3.INF:
				out.append({"ask": {"near": e.v.global_position, "len": e.v._len, "item": e.item, "at": at, "air": hangs, "wait": 0.0, "nets": (e.lift as Lift).nets if hangs else []}})
	return out


func restore(list: Array) -> void:
	lifts.clear()
	jobs.clear()
	asks.clear()
	for d: Dictionary in list:
		if d.has("ask"):
			asks.append(d.ask)
			continue
		var j := Guns.new()
		j.wake = d
		jobs.append(j)


## Приказ: поставить пушки (out - снять) на палубу deck (-2 - на все) с борта side (0 - с обоих, -1 левый, 1 правый). Возвращает ответ людей.
func order(s: Squad, v: Vehicle, out: bool, deck := -2, side := 0) -> Array:
	if of(v) != null:
		return [false, Lang.t("Пушки уже грузят: дождись или скажи «Отставить»")]
	if v.linear_velocity.length() > 1.2 and v.driven:
		return [false, Lang.t("Сначала останови судно")]
	var j := Guns.new()
	j.v = v
	j.s = s
	j.out = out
	j.deck = deck
	j.side = side
	var no := j.check()
	if no != "":
		return [false, no]
	if out:
		for p: Build.Piece in held(v):
			p.data.erase("wait")  # сняли нарочно: из трюма на их место сами не ставят
	jobs.append(j)
	return [true, (Lang.t("Снимаем пушки, всего %d") if out else Lang.t("Ставим пушки, всего %d")) % j.total]


# --- груз на верёвке


## Один подъём. Идёт по отрезкам: strap - стропят, up - вверх, over - за борт или над люк, down - вниз, draw - канатами из просвета
## на палубу, free - отпускают строп, roll - катят, cast - снимают крепёж, lash - крепят.
class Lift extends RefCounted:
	var v: Vehicle
	var item: Dictionary
	var from: Dictionary
	var to: Dictionary
	var done := Callable()
	var need := 6
	var over := false
	var end := ""  # почему не довезли
	var deck := 0
	var legs: Array = []  # {n, a, b - места, secs, ya, yb - поворот, tip - лежит или стоймя}
	var leg := 0
	var k := 0.0
	var gear: Dictionary = {}
	var hands: Array[Hand] = []  # свои
	var aids: Array[Hand] = []  # чужие: стропят на причале
	var trail: Array = []  # точки мира: откуда груз катят по берегу до борта
	var tail: Array = []  # куда откатывают снятое
	var shore: Dictionary = {}  # где берег, если груз ходит только внутри судна
	var node: Node3D = null
	var slot: Dictionary = {}  # пушке: место у люка {xf - в осях судна}
	var nets: Array = []  # снятые сетки люков
	var _strop: MeshInstance3D
	var _hook: MeshInstance3D
	var _ropes: Array[MeshInstance3D] = []
	var _wait := 0.0
	var _t := 0.0
	var _dt := 0.0
	var _late := 0.0
	var _was := 0.0  # как стояла рея
	var _turn := [0.0, 0.0]  # поворот реи: у борта и над люком
	var gate: Dictionary = {}  # переход с берега на борт: {foot, rail, deck - в осях судна, steep - трап, а не сходни}
	var _ramp: Node3D = null
	var _rigs: Array = []  # на каждую ступень: где стоят на канате и где он сходит к рукам
	var _line := []  # где стоят на канате, в осях судна или мира
	var _fall := Vector3.ZERO  # у мачты канат уходит к рукам
	var _warned := false

	func _size() -> Vector3:
		return Lading.size(item)

	func plan() -> bool:
		var ok := _route()
		if not ok:
			shut_hatch()  # пути нет: снятые сетки люков кладут на место
		return ok

	func _route() -> bool:
		if from.has("deck") and to.has("deck"):
			return _shift()
		var into := to.has("deck")
		if not _plan(from if into else to, to if into else from, deck, into):
			return false
		var out_ := from if into else to
		_gate(out_, v.global_transform.affine_inverse() * Lading.world(v, out_))
		# По берегу - на своих катках или волоком, до борта и от него.
		if trail.size() > 1:
			legs = _ground(trail, float(legs[0].ya)) + legs
		if tail.size() > 1:
			legs.append_array(_ground(tail, 0.0))
		return true

	func _ground(pts: Array, face: float) -> Array:
		var out := []
		var up := Vector3(0, _size().y * 0.5, 0)
		var was: Variant = null
		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var ry := atan2(-(b - a).x, -(b - a).z) - v.global_rotation.y
			var l := _leg("roll", {"p": a + up}, {"p": b + up}, maxf(0.6, a.distance_to(b) / 0.8), ry if was == null else was, ry, 0.0, 0.0)
			l.st = 0
			l.ins = true
			out.append(l)
			was = ry
		if not out.is_empty() and face != 0.0:
			out[-1].yb = face
		return out

	## С палубы на палубу: из трюма через люк вверх и вниз к месту. За борт груз не выносят.
	func _shift() -> bool:
		var a := int(from.deck)
		if a == deck:
			var up := Vector3(0, _size().y * 0.5, 0)
			var o := (from.p as Vector3) + up
			var goal: Vector3 = (slot.xf as Transform3D).origin if slot.has("xf") else (to.p as Vector3) + up
			var way := []
			var ry := _roll(way, o, goal, float(from.get("yaw", 0.0)), slot.xf.basis.get_euler().y if slot.has("xf") else float(to.get("yaw", 0.0)), 0)
			way.append(_leg("lash", {"deck": 0, "p": goal}, {"deck": 0, "p": goal}, 2.6, ry, ry, 0.0, 0.0))
			way[-1].st = 0
			for l: Dictionary in way:
				l.ins = true
			legs = way
			var line := []
			for i in Lading.ROPE:
				line.append({"deck": 0, "p": Vector3(o.x, from.p.y, o.z) + Vector3(1.1 if i % 2 else -1.1, 0, 1.5 if i < 2 else -1.5)})
			_rigs = [{"line": line, "fall": line[0].p}]
		else:
			if not _plan({}, from, a, false):
				return false
			var up := legs.slice(0, _over_leg())
			var turn: float = _turn[1]
			var rigs := _rigs
			_rigs = []
			if not _plan({}, to, deck, true):
				return false
			var down := legs.slice(_over_leg() + 1)
			for l: Dictionary in down:
				l.st = int(l.st) + rigs.size()
			var mid := _leg("over", up[-1].b, down[0].a, 0.0, up[-1].yb, down[0].ya, up[-1].tb, down[0].ta)
			mid.st = rigs.size()
			mid.ins = true
			legs = up + [mid] + down
			_rigs = rigs + _rigs
			_turn = [turn, _turn[1]]
		if not shore.is_empty():
			_gate(shore, v.global_transform.affine_inverse() * Lading.world(v, shore))
		return true

	## Отрезки между местом за бортом и местом на палубе. Без места за бортом - только до точки над люком.
	func _plan(out_: Dictionary, in_: Dictionary, deck_: int, into: bool) -> bool:
		var s := _size()
		var lv := Berth.levels(v)
		var goal: Vector3 = in_.get("p", Vector3(0, float(lv[deck_].y), 0))
		var f := Lading.route(v, deck_, s, goal)
		if f.has("no"):
			return false
		var stages: Array = f.stages
		var sky: Dictionary = stages[-1]
		if gear.is_empty() or gear.has("no"):
			gear = Lading.tackle(v, sky.h, true)
		if gear.has("no"):
			return false
		var half := s.y * 0.5
		if out_.is_empty():
			out_ = {"deck": 0, "p": Vector3(sky.h.x, float(lv[-1].y), sky.h.z)}
		var o: Vector3 = v.global_transform.affine_inverse() * Lading.world(v, out_)
		var hang := (s.z if sky.up else s.y) * 0.5
		var top := maxf(maxf(Freight.brim(v, sky.h.z), Freight.brim(v, clampf(o.z, -v._len * 0.4, v._len * 0.4))), o.y) + 0.9 + hang
		for l: Dictionary in lv:
			if l.wide.has(floori(float(sky.h.z) / 0.25)):
				top = maxf(top, float(l.y) + 1.3 + hang)
		top = minf(top, _block_y() - 1.5)
		var low := out_.duplicate()
		low.p = (out_.p as Vector3) + Vector3(0, half, 0)
		var air := {"air": true, "of": out_, "y": top}
		var way := []
		var at := Vector3.ZERO  # где груз лежит на палубе
		var ry := 0.0
		for i in range(stages.size() - 1, -1, -1):
			var h: Dictionary = stages[i]
			var n := stages.size() - 1 - i
			var y := float(lv[int(h.lo)].y)
			var along := 0.0 if h.long else PI * 0.5
			var lie := 1.0 if h.up else 0.0
			var drop := (s.z if h.up else s.y) * 0.5
			var well := {"deck": 0, "p": Vector3(h.h.x, y + drop + 0.12, h.h.z)}
			var on := {"deck": 0, "p": Vector3(h.d.x, y + half, h.d.z)}
			var first := way.size()
			if i == stages.size() - 1:
				var over_ := {"deck": 0, "p": Vector3(h.h.x, top, h.h.z)}
				way.append_array([_leg("strap", low, low, 3.0, along, along, 0.0, 0.0), _leg("up", low, air, 0.0, along, along, 0.0, lie), _leg("over", air, over_, 0.0, along, along, lie, lie), _leg("down", over_, well, 0.0, along, along, lie, lie)])
			else:
				# С палубы на палубу: блок под балкой над люком.
				var yh := float(lv[int(h.hi)].y)
				var rest := {"deck": 0, "p": Vector3(h.e.x, yh + half, h.e.z)}
				ry = _roll(way, at, rest.p, ry, along, n)
				first = way.size()
				var beam := Vector3(h.h.x, float(lv[int(h.hi) + 1].y) - 0.22, h.h.z)
				var lift_ := minf(0.35, beam.y - yh - s.y - 0.45)
				var off := {"deck": 0, "p": rest.p + Vector3(0, maxf(0.06, lift_), 0)}
				var over_ := {"deck": 0, "p": Vector3(h.h.x, off.p.y, h.h.z)}
				way.append_array([_leg("strap", rest, rest, 2.4, along, along, 0.0, 0.0), _leg("up", rest, off, 1.4, along, along, 0.0, 0.0), _leg("over", off, over_, 2.6, along, along, 0.0, lie), _leg("down", over_, well, 0.0, along, along, lie, lie)])
				for k_ in range(first, way.size()):
					way[k_].beam = beam
			way.append_array([_leg("draw", well, on, 2.8, along, along, lie, 0.0), _leg("free", on, on, 1.6, along, along, 0.0, 0.0)])
			for k_ in range(first, way.size()):
				way[k_].st = n
				if way[first].has("beam"):
					way[k_].beam = way[first].beam
			at = on.p
			ry = along
			_rigs.append(_stand(h) if i < stages.size() - 1 else {})
			_open_hatch(h.h, 1e9 if int(h.hi) < 0 else float(lv[int(h.hi)].y) + 0.4)
		if in_.has("p") and (in_.p as Vector3).distance_to(stages[0].d) > 0.4:
			var last: Vector3 = (slot.xf as Transform3D).origin if slot.has("xf") and (into or not to.has("deck")) else (in_.p as Vector3) + Vector3(0, half, 0)
			ry = _roll(way, at, last, ry, slot.xf.basis.get_euler().y if slot.has("xf") and (into or not to.has("deck")) else float(in_.get("yaw", ry)), stages.size() - 1)
			way.append(_leg("lash", {"deck": 0, "p": last}, {"deck": 0, "p": last}, 2.6, ry, ry, 0.0, 0.0))
			way[-1].st = stages.size() - 1
		legs = way
		if not into:
			legs = []
			way.reverse()
			for l: Dictionary in way:
				var q := l.duplicate()
				q.merge({"n": {"strap": "free", "up": "down", "down": "up", "free": "strap", "lash": "cast"}.get(l.n, l.n), "a": l.b, "b": l.a, "ya": l.yb, "yb": l.ya, "ta": l.tb, "tb": l.ta}, true)
				legs.append(q)
		for l: Dictionary in legs:
			l.ins = into
		_rig(o, sky.h)
		_rigs[0] = {"line": _line, "fall": _fall}
		return true

	## Где переходят с берега на борт: в стороне от груза, по сходням, а где борт высок - по верёвочному трапу.
	func _gate(place: Dictionary, o: Vector3) -> void:
		var e := signf(o.x) if o.x != 0.0 else 1.0
		var best := 1e9
		for dz: float in [3.0, -3.0, 4.0, -4.0, 2.2, -2.2]:
			var z := o.z + dz
			if absf(z) > v._len * 0.36:
				continue
			var deck_ := Mate.on_deck(v, Vector3(e * (v._wide * 0.5 - 0.8), 0, z))
			var rail := Vector3(e * (_side_x(e, z) + 0.12), maxf(deck_.y, Freight.brim(v, z)) + 0.06, z)
			var foot := Vector3(o.x, o.y, z)
			var h := {}
			if not place.has("boat"):
				var w := v.global_transform * foot
				h = G.ray(w + Vector3(0, 1.6, 0), w - Vector3(0, 1.8, 0), G.LAYER_TERRAIN | G.LAYER_BUILD)
				if h.is_empty():
					continue
				foot = v.global_transform.affine_inverse() * (h.position as Vector3)
			else:
				foot = o + Vector3(0, 0, signf(dz) * 0.8)
			var cost := absf(rail.y - foot.y) + absf(dz) * 0.1 + (6.0 if absf(Freight.open_z(v, e, z) - z) > 0.05 else 0.0)  # не на ванты и не на пушку
			if cost < best:
				best = cost
				var steep := absf(rail.y - foot.y) > absf(rail.x - foot.x) * 0.75
				if steep:
					foot.x = rail.x + e * 0.22
				gate = {"foot": foot, "rail": rail, "deck": deck_, "steep": steep, "e": e}
		if gate.is_empty():
			var deck_ := Mate.on_deck(v, Vector3(e * (v._wide * 0.5 - 0.8), 0, clampf(o.z, -v._len * 0.36, v._len * 0.36)))
			gate = {"foot": o, "rail": Vector3(e * (v._wide * 0.5 + 0.15), Freight.brim(v, deck_.z) + 0.06, deck_.z), "deck": deck_, "steep": true, "e": e}

	## Насколько борт выпирает в этом месте.
	func _side_x(e: float, z: float) -> float:
		var from := v.global_transform * Vector3(e * (v._wide * 0.5 + 2.0), Freight.brim(v, z) - 0.15, z)
		var to_ := v.global_transform * Vector3(0, Freight.brim(v, z) - 0.15, z)
		var h := G.ray(from, to_, G.LAYER_VEHICLE)
		return absf((v.global_transform.affine_inverse() * (h.position as Vector3)).x) if not h.is_empty() and h.collider == v else v._wide * 0.5

	func _leg(n: String, a: Dictionary, b: Dictionary, secs: float, ya: float, yb: float, ta: float, tb: float) -> Dictionary:
		return {"n": n, "a": a, "b": b, "secs": secs, "ya": ya, "yb": yb, "ta": ta, "tb": tb}

	## Прокатить по палубе. Возвращает, как груз повёрнут в конце.
	func _roll(way: Array, a: Vector3, b: Vector3, ry: float, face: float, n: int) -> float:
		if a.distance_to(b) < 0.3:
			return ry
		var pts := _bend(a, b)
		for i in pts.size():
			var d: Vector3 = (pts[i] - a) * Vector3(1, 0, 1)
			var to_y := face if i == pts.size() - 1 else atan2(-d.x, -d.z)
			way.append(_leg("roll", {"deck": 0, "p": a}, {"deck": 0, "p": pts[i]}, maxf(0.8, d.length() / 0.75), ry, to_y, 0.0, 0.0))
			way[-1].st = n
			a = pts[i]
			ry = to_y
		return ry

	## Где стоят на канате у люка внутри судна: на той палубе, с которой спускают, по другую сторону от груза.
	func _stand(h: Dictionary) -> Dictionary:
		var y := float(Berth.levels(v)[int(h.hi)].y)
		var d := ((h.h as Vector3) - (h.e as Vector3)) * Vector3(1, 0, 1)
		var tier: Dictionary = Lading.boards(v)[int(h.hi)]
		var line := []
		for a: float in [0.0, PI * 0.5, -PI * 0.5]:
			var u := d.normalized().rotated(Vector3.UP, a)
			var out := []
			for i in 12:
				var p: Vector3 = h.h + u * (1.3 + i * 0.35)
				if Lading.covered(tier, Vector2(p.x, p.z)) and (out.is_empty() or p.distance_to(Vector3(out[-1].p.x, p.y, out[-1].p.z)) > 0.65):
					out.append({"deck": 0, "p": Vector3(p.x, y, p.z)})
			if out.size() > line.size():
				line = out
			if line.size() >= Lading.ROPE:
				break
		if line.is_empty():
			line = [{"deck": 0, "p": Vector3(h.e.x, y, h.e.z)}]
		return {"line": line.slice(0, Lading.ROPE), "fall": (line[0].p as Vector3).lerp(Vector3(h.h.x, y, h.h.z), 0.6) + Vector3(0, 0.15, 0)}

	## Дорога по палубе в обход мачт.
	func _bend(a: Vector3, b: Vector3) -> Array:
		for p in v.parts:
			if p.item != "mast":
				continue
			var m := Vector3(p.xf.origin.x, a.y, p.xf.origin.z)
			var c := Geometry3D.get_closest_point_to_segment(m, a, Vector3(b.x, a.y, b.z))
			if c.distance_to(m) < 1.1 and c.distance_to(a) > 0.3 and c.distance_to(b) > 0.3:
				var side := signf(b.x - m.x) if absf(b.x - m.x) > 0.2 else 1.0
				return [Vector3(m.x + side * 1.35, a.y, m.z), b]
		return [b]

	## Высота блока над килем судна.
	func _block_y() -> float:
		if gear.has("crane"):
			return (v.global_transform.affine_inverse() * (gear.crane as Vector3)).y
		return Rig.now(gear.spar).origin.y - 0.2

	## Как повернуть рею к борту и к люку, где встать с канатом.
	func _rig(o: Vector3, h: Vector3) -> void:
		_line = []
		if gear.has("crane"):
			_fall = gear.base
			var away := ((gear.base as Vector3) - v.global_position) * Vector3(1, 0, 1)
			away = away.normalized() if away.length() > 0.5 else Vector3.RIGHT
			for i in Lading.ROPE:
				var p: Vector3 = (gear.base as Vector3) + away * (1.7 + i * 0.75)
				p.y = G.world.surface(p.x, p.z, p.y + 1.0) if G.world.water_level(p.x, p.z) < -900.0 else (gear.base as Vector3).y + 0.05
				_line.append({"p": p})
			return
		var spar: Build.Piece = gear.spar
		_was = float(spar.data.get("turn", 0.0))
		var most := Rig.SWING if spar.data.has("sail") else PI
		for i in 2:
			var bd := 1e9
			var goal: Vector3 = [o, h][i]
			for n in 49:
				var t := lerpf(-most, most, n / 48.0)
				var p := _tip_at(t)
				var d := Vector2(p.x - goal.x, p.z - goal.z).length() + absf(t) * 0.05
				if d < bd:
					bd = d
					_turn[i] = t
		var c := Rig.pivot(spar)
		var dir := signf(c.z - h.z) if absf(c.z - h.z) > 0.3 else 1.0
		if absf(c.z + dir * 4.0) > v._len * 0.42:
			dir = -dir
		var foot := Mate.on_deck(v, Vector3(c.x + 0.42, 0, c.z + dir * 0.5))
		_fall = foot + Vector3(0, 0.15, 0)
		for i in Lading.ROPE:
			var p := Mate.on_deck(v, Vector3(c.x + 0.42 + 0.22 * (i % 2), 0, c.z + dir * (1.5 + i * 0.72)))
			_line.append({"deck": -1, "p": p if absf(p.y - foot.y) < 0.6 else Vector3(p.x, foot.y, p.z)})

	## Где блок при таком повороте реи, в осях судна.
	func _tip_at(t: float) -> Vector3:
		var spar: Build.Piece = gear.spar
		var was: Variant = spar.data.get("turn")
		spar.data.turn = t
		var e: Array = (gear.pulley as Build.Piece).data.on
		var p := Rig.now(spar) * Vector3(e[1], e[2], e[3])
		if was == null:
			spar.data.erase("turn")
		else:
			spar.data.turn = was
		return p

	func tip() -> Vector3:
		if now().has("beam"):
			return v.global_transform * (now().beam as Vector3)
		if not gear.has("crane") and not gear.has("spar"):
			return node.global_position + Vector3(0, 2.0, 0)
		if gear.has("crane"):
			return gear.crane
		return v.global_transform * _tip_at(float((gear.spar as Build.Piece).data.get("turn", 0.0)))

	## Сетки над этим колодцем снимают, а потом кладут обратно.
	func _open_hatch(h: Vector3, till: float) -> void:
		for p: Build.Piece in v.parts.duplicate():
			if p.data.get("form", "") == "grate" and p.xf.origin.y > h.y + 0.4 and p.xf.origin.y < till and absf(p.xf.origin.x - h.x) < p.size.x * 0.5 + 0.2 and absf(p.xf.origin.z - h.z) < p.size.z * 0.5 + 0.2:
				nets.append({"xf": p.xf, "size": p.size, "data": p.data, "item": p.item})
				v._free_part(p)

	func shut_hatch() -> void:
		if is_instance_valid(v):
			Lading.close_nets(v, nets)
		nets = []

	func now() -> Dictionary:
		return legs[mini(leg, legs.size() - 1)]

	func hangs() -> bool:
		return not over and now().n in ["up", "over", "down"]

	## Место на отрезке в мире.
	func _at(p: Dictionary) -> Vector3:
		if p.has("air"):
			var q := v.global_transform.affine_inverse() * Lading.world(v, p.of)
			return v.global_transform * Vector3(q.x, p.y, q.z)
		return Lading.world(v, p)

	func step(dt: float) -> void:
		_dt = dt
		for h in hands.duplicate():
			if not is_instance_valid(h.q) or h.q.dead:
				hands.erase(h)
		if over:
			_drop_ramp()
			_late += dt
			if _late > 60.0:
				for h: Hand in hands.duplicate() + aids.duplicate():
					h._free()
			return
		if not is_instance_valid(v) or v.lost or v.sunk or v.linear_velocity.length() > 2.0 and v.driven:
			fail(Lang.t("Судно не стоит на месте: груз пришлось опустить"))
			return
		if node == null:
			_show()
		for h in aids.duplicate():
			if not is_instance_valid(h.q) or h.q.dead or not h.q._steps.any(func(s: Dictionary) -> bool: return s.has("ride")):
				aids.erase(h)  # его отвлекли: стропят без него
		if _ramp == null and not gate.is_empty() and hands.any(func(h: Hand) -> bool: return not h.at.has("deck") or h.role < 2 and aids.is_empty() and (from.is_empty() or not from.has("deck"))):
			_ramp = _gangway()
		_t += dt
		var l := now()
		if _manned(l.n):
			_wait = 0.0
		elif _t > 0.2 and _wait < 35.0:
			_wait += dt
			_pose()
			return
		if leg == 0 and k == 0.0:
			G.snd.any("creak", 3, node.global_position, -8.0)
		var secs: float = l.secs
		if secs <= 0.0:
			secs = maxf(1.0, _at(l.a).distance_to(_at(l.b)) / (0.95 if l.n == "over" else 0.62))
			# Вчетвером канат идёт ровно, вдвоём - еле-еле.
			secs *= 1.0 if hands.is_empty() else clampf(float(Lading.ROPE) / maxf(1.0, _pullers()), 1.0, 2.2)
		var was := k
		k = minf(1.0, k + dt / secs)
		if l.n in ["up", "down", "over"] and int(was * 5.0) != int(k * 5.0):
			G.snd.any("creak", 3, tip(), -9.0)
		if l.n == "roll" and int(was * secs / 0.8) != int(k * secs / 0.8):
			G.snd.at("place_wood2", node.global_position, -10.0)
		_pose()
		_beware()
		if k >= 1.0:
			_next()

	func _next() -> void:
		var l := now()
		if l.n == "free" or l.n == "draw" or l.n == "down":
			G.snd.at("place_wood", node.global_position, -5.0)
		if l.n == "lash":
			G.snd.at("nail", node.global_position, -4.0)
		leg += 1
		k = 0.0
		_wait = minf(_wait, 20.0)  # опоздавших ждут на каждом отрезке, но всё меньше
		if leg >= legs.size():
			leg = legs.size() - 1
			_finish("")

	func fail(why: String) -> void:
		if over:
			return
		var at := node.global_transform if is_instance_valid(node) else Transform3D(Basis.IDENTITY, _at(from) if is_instance_valid(v) else G.player.global_position)
		G.loose.spawn(item.duplicate(), at, Vector3.ZERO)
		_finish(why)

	func _finish(why: String) -> void:
		over = true
		end = why
		shut_hatch()
		if gear.has("spar") and is_instance_valid(v) and gear.spar in v.parts:
			(gear.spar as Build.Piece).data.turn = _was
		var at := node.global_transform if is_instance_valid(node) else Transform3D()
		for n in _ropes:
			n.queue_free()
		_ropes.clear()
		if is_instance_valid(node):
			node.queue_free()
		if done.is_valid():
			done.call(at)

	func _pullers() -> int:
		return hands.filter(func(h: Hand) -> bool: return h.role > 1 and h.there).size()

	## Все ли на местах для этого дела. Без людей (груз ведёт кто-то другой) идёт само.
	func _manned(n: String) -> bool:
		if hands.is_empty():
			return true
		if leg <= _shore_end() and not aids.is_empty():
			return aids.all(func(h: Hand) -> bool: return h.there)
		var pair := hands.filter(func(h: Hand) -> bool: return h.role < 2)
		if n in ["up", "over", "down"]:
			var men := hands.filter(func(h: Hand) -> bool: return h.role > 1)
			return men.is_empty() or men.filter(func(h: Hand) -> bool: return h.there).size() >= mini(3, men.size())
		return pair.all(func(h: Hand) -> bool: return h.there)

	## Под грузом не стоят.
	func _beware() -> void:
		if _warned or not hangs():
			return
		var p := G.player.global_position
		if p.y < node.global_position.y - 0.8 and G.flat(p).distance_to(G.flat(node.global_position)) < 1.2:
			_warned = true
			G.say(Lang.t("Отойди, груз над головой!"), "bad")

	func _show() -> void:
		var s := _size()
		node = Node3D.new()
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if item.has("look"):
			var m := MeshInstance3D.new()
			m.mesh = Beach.mesh(item.look)
			m.material_override = G.mat("solid")
			var box := m.mesh.get_aabb()
			var z := 0.8 / maxf(maxf(box.size.x, box.size.z), 0.8)
			m.scale = Vector3.ONE * z
			m.position = -box.get_center() * z
			Shade.cast(m, true)
			node.add_child(m)
		else:
			var m := G.item_model(item, node)
			m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_strop = MeshInstance3D.new()
		_strop.mesh = Lading.strop(s, Lading.style(item))
		_strop.material_override = G.mat("solid")
		Shade.cast(_strop, true)
		node.add_child(_strop)
		G.folk.add_child(node)
		_hook = MeshInstance3D.new()
		_hook.mesh = Props.mesh("hook")
		_hook.material_override = G.mat("solid")
		_hook.top_level = true
		node.add_child(_hook)
		for i in 7:
			var r := MeshInstance3D.new()
			r.mesh = Rig._mesh_of("tube")
			r.material_override = G.mat("solid")
			G.dye(r, "tint", Color("b99a63"))
			r.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			Shade.cast(r, i < 1)
			G.folk.add_child(r)
			_ropes.append(r)

	func _gangway() -> Node3D:
		if not gate.steep:
			var g := Wares.Gangway.new(v, v.global_transform * (gate.foot as Vector3), gate.rail)
			G.folk.add_child(g)
			return g
		var tall := absf(float(gate.rail.y) - float(gate.foot.y)) + 0.25
		var u := Shaped.Soup.new()
		for x: float in [-0.2, 0.2]:
			Props.cord(u, PackedVector3Array([Vector3(x, 0, 0), Vector3(x, -tall * 0.5, 0.02), Vector3(x, -tall, 0)]), 0.018, Color("c9a876"))
		for i in int(tall / 0.32):
			Props.bar(u, Vector3(-0.23, -0.2 - i * 0.32, 0), Vector3(0.23, -0.2 - i * 0.32, 0), 0.028, 0.022, Shaped.SAPWOOD, 12.0)
		var m := MeshInstance3D.new()
		m.mesh = Shaped.to_mesh(u)
		m.material_override = G.mat("solid")
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		v.add_child(m)
		m.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(gate.rail.x + float(gate.e) * 0.02, gate.rail.y, gate.rail.z))
		return m

	func _drop_ramp() -> void:
		if is_instance_valid(_ramp) and hands.is_empty():
			_ramp.queue_free()
			_ramp = null

	## Поставить груз, рею и верёвки туда, где они сейчас.
	func _pose() -> void:
		var l := now()
		var e := smoothstep(0.0, 1.0, k) if l.n != "roll" else k
		var p := _at(l.a).lerp(_at(l.b), e)
		var tilt := lerpf(l.ta, l.tb, smoothstep(0.1, 0.9, k))
		var swing := Vector3.ZERO
		if hangs():
			# Качается слегка: канат не жёсткий.
			var amp := 0.05 * sin(PI * k) if l.n != "over" else 0.09
			swing = Vector3(sin(_t * 1.5) * amp, 0, cos(_t * 1.2) * amp)
		var yaw := lerp_angle(l.ya, l.yb, smoothstep(0.0, 0.5, k) if l.n == "roll" else e)
		var b := v.global_basis.orthonormalized() if hangs() == false and (l.b as Dictionary).has("deck") else Basis(Vector3.UP, v.global_rotation.y)
		node.global_transform = Transform3D(b * Basis(Vector3.UP, yaw + (sin(_t * 0.7) * 0.05 if hangs() else 0.0)) * Basis(Vector3.RIGHT, -tilt * PI * 0.5), p + swing)
		if gear.has("spar"):
			var into := to.has("deck")
			var t := 0.0
			if l.n == "over" and not l.has("beam"):
				t = lerpf(_turn[0] if into else _turn[1], _turn[1] if into else _turn[0], e)
			else:
				# Заранее, пока стропят, рею ставят куда нужно.
				t = move_toward(float((gear.spar as Build.Piece).data.get("turn", 0.0)), _turn[0] if into == (leg < _over_leg()) else _turn[1], _dt * 0.8)
			(gear.spar as Build.Piece).data.turn = t
		_lines(l)

	func _over_leg() -> int:
		for i in legs.size():
			if legs[i].n == "over" and not legs[i].has("beam"):
				return i
		return 0

	func _lines(l: Dictionary) -> void:
		var on: bool = l.n in ["strap", "up", "over", "down", "draw", "free"]
		_strop.visible = on and (l.n != "strap" or k > 0.3) and (l.n != "free" or k < 0.6)
		var up := _size().y * 0.5 + 0.8
		var ring := node.global_position + Vector3(0, up, 0)
		if l.n == "strap" and k < 0.3 or l.n == "free" and k > 0.6:
			ring.y += 0.7  # гак ещё не подали или уже подняли
		var top := tip()
		_hook.visible = on
		_hook.global_transform = Transform3D(Basis(Vector3.UP, v.global_rotation.y), ring + Vector3(0, 0.10, 0))
		var segs := []
		if on:
			segs.append([top, ring + Vector3(0, 0.22, 0), 0.03])
			var fall := _foot()
			if l.has("beam"):
				segs.append([top, fall, 0.022])
			elif gear.has("spar"):
				# От блока вдоль реи к мачте, вниз по мачте и на палубу к рукам.
				var c := v.global_transform * (Rig.pivot(gear.spar) + Vector3(0.2, -0.1, 0))
				segs.append([top, c, 0.022])
				segs.append([c, fall, 0.022])
			else:
				segs.append([top, fall + Vector3(0, 0.6, 0), 0.022])
			var last := Vector3.INF
			for h in hands:
				if h.role > 1 and h.there and is_instance_valid(h.q):
					var g := h.q.global_position + Vector3(0, 0.95, 0)
					if last == Vector3.INF or g.distance_to(fall) > last.distance_to(fall):
						last = g
			if last != Vector3.INF:
				segs.append([fall, last, 0.022])
		if l.n in ["draw", "roll", "over"]:
			# Оттяжки: с палубы груз тянут к себе и придерживают.
			for h in hands:
				if h.role < 2 and h.there and is_instance_valid(h.q) and (l.n != "over" or h.q.global_position.distance_to(node.global_position) < 9.0):
					var o := node.global_transform.affine_inverse() * h.q.global_position
					segs.append([node.global_transform * Vector3(signf(o.x) * _size().x * 0.4, 0.0, signf(o.z) * _size().z * 0.35), h.q.global_position + Vector3(0, 0.95, 0) + h.q.global_basis * Vector3(0, 0, -0.35), 0.018])
		for i in _ropes.size():
			_ropes[i].visible = i < segs.size()
			if i < segs.size():
				Rig._stretch(_ropes[i], segs[i][0], segs[i][1], segs[i][2])

	## Где канат сходит к рукам на этой ступени, в мире.
	func _foot() -> Vector3:
		var r: Dictionary = _rigs[int(now().get("st", 0))]
		return r.fall if gear.has("crane") and not now().has("beam") else v.global_transform * (r.fall as Vector3)

	# --- люди

	## Взять человека на погрузку. Возвращает его шаги; у спутника игрока шаги не нужны, он идёт за делом сам.
	func join(q: Person) -> Array:
		if q == null or over or hands.any(func(h: Hand) -> bool: return h.q == q) or aids.any(func(h: Hand) -> bool: return h.q == q):
			return []
		var h := Hand.new()
		h.l = self
		h.q = q
		if not Lading.own(v, q):
			# Чужих на борт не пускают: застропят на причале и отойдут.
			var last := _shore_end()
			if leg > last or leg == last and k > 0.0 or aids.size() >= 2 or Lading.aboard(v, q.global_position):
				return []
			h.alien = true
			h.role = aids.size()
			h.start()
			aids.append(h)
		else:
			if hands.size() >= need or gate.is_empty() and not Lading.aboard(v, q.global_position):
				return []
			h.start()
			hands.append(h)
			_roles()
		return [{"ride": func(_q: Person, dt: float) -> bool: return not h.go(dt), "do": "haul", "here": true, "go": Vector3.INF, "r": 1.0, "t": 0.0, "fn": Callable()}]

	## Последний отрезок, который делают на берегу: докатили и застропили. -1 - груз поднимают не с берега.
	func _shore_end() -> int:
		if from.has("deck"):
			return -1
		for i in legs.size():
			if legs[i].n == "strap":
				return i
		return -1

	## Кто привёз и ещё стоит рядом, помогает застропить.
	func hail_near() -> void:
		var at := Lading.world(v, from)
		for q: Variant in G.folk.people:
			if aids.size() < 2 and is_instance_valid(q) and not (q as Person).dead and not (q as Person).kid and not (q as Person).guest and q.brain == null and q._steps.is_empty() and q.state != "sleep" and q._angry <= 0.0 and q._scare <= 0.0 and (q as Person).global_position.distance_to(at) < 12.0 and (q as Person).global_position.y > at.y - 1.0 and not Lading.own(v, q):  # кто упал в воду, до груза пошёл бы сквозь борт
				var todo := join(q)
				if not todo.is_empty():
					(q as Person).assign(todo)

	## Двое у груза, остальные на канате. Мало людей - у груза один.
	func _roles() -> void:
		var pair := 2 if hands.size() >= 4 else 1
		for i in hands.size():
			hands[i].role = i if i < pair else 2 + i - pair

	## Где сейчас место этого человека: {p, deck?} , куда смотреть и что делать.
	func spot(h: Hand) -> Dictionary:
		var l := now()
		if h.alien:
			var e_ := -1.0 if h.role == 0 else 1.0
			if leg > _shore_end():
				return {"at": _beside(from, e_, 2.4), "face": _at(l.a), "task": ""}
			if l.n == "roll" and is_instance_valid(node):
				return {"at": {"p": node.global_transform * Vector3(e_ * (_size().x * 0.5 + 0.42), -_size().y * 0.5, 0.35)}, "face": node.global_position, "task": "", "pace": 0.85}
			return {"at": _by_end(e_) if is_instance_valid(node) else _beside(from, e_, 1.0), "face": _at(l.a), "task": "lift"}
		if h.role > 1:
			var line: Array = _rigs[int(l.get("st", 0))].line
			return {"at": line[mini(h.role - 2, line.size() - 1)], "face": _foot(), "task": "haul" if hangs() and k > 0.0 else ""}
		var s := _size()
		var e := -1.0 if h.role == 0 else 1.0
		var into: bool = l.ins
		if leg <= _shore_end() and not aids.is_empty():
			return {"at": _deck_leg()[0 if e < 0.0 else 1], "face": _at(l.a), "task": ""}  # стропят грузчики, свои ждут на палубе
		if hangs() or l.n == "draw":
			# Пока груз в воздухе, под ним никого: отходят, потом ждут там, где он ляжет, в стороне.
			if into and l.n == "up" and k < 0.4 and not l.has("beam") and aids.is_empty():
				return {"at": _beside(from, e, 1.9), "face": _at(l.a), "task": ""}
			if not into and l.n in ["over", "down"] and not l.has("beam"):
				return {"at": _beside(to, e, 2.4), "face": _at(l.b), "task": ""}
			return {"at": _deck_leg()[0 if e < 0.0 else 1], "face": node.global_position if is_instance_valid(node) else _at(l.b), "task": "haul" if l.n == "draw" else ""}
		var w := s.x * 0.5 + 0.42
		var c := node.global_transform if is_instance_valid(node) else Transform3D(Basis.IDENTITY, _at(l.a))
		var p := c * Vector3(e * w, -s.y * 0.5, 0.35 if l.n == "roll" else 0.0)
		var task: String = {"strap": "lift", "free": "lift", "cast": "bail", "lash": "build", "roll": ""}.get(l.n, "")
		if (l.b as Dictionary).has("deck"):
			return {"at": {"deck": 0, "p": v.global_transform.affine_inverse() * p}, "face": c.origin, "task": task, "pace": 0.8 if l.n == "roll" else 0.0}
		if l.n in ["strap", "free"] and is_instance_valid(node):
			return {"at": _by_end(e), "face": c.origin, "task": task}
		return {"at": {"p": p}, "face": c.origin, "task": task, "pace": 0.85 if l.n == "roll" else 0.0}

	## У груза на берегу стоят с его концов вдоль борта: оттуда отходят прямо в сторону, а не под ним.
	func _by_end(e: float) -> Dictionary:
		var z := v.global_basis.z.normalized()
		var half := absf(node.global_basis.x.dot(z)) * _size().x * 0.5 + absf(node.global_basis.z.dot(z)) * _size().z * 0.5
		return {"p": node.global_position + z * e * (half + 0.42) - Vector3(0, _size().y * 0.5, 0)}

	## Место в стороне от груза на берегу или в лодке.
	func _beside(place: Dictionary, e: float, r: float) -> Dictionary:
		var p := Lading.world(v, place)
		var out := (p - v.global_position) * Vector3(1, 0, 1)
		out -= v.global_basis.z.normalized() * out.dot(v.global_basis.z.normalized())
		out = out.normalized() if out.length() > 0.2 else Vector3.RIGHT
		if place.has("boat"):
			return {"p": p + v.global_basis.z.normalized() * e * minf(r, 1.2)}
		p += out * r * 0.25 + v.global_basis.z.normalized() * e * r
		return {"p": p}

	## Откуда тянут груз из просвета: за тем местом, куда он ляжет.
	func _deck_leg() -> Array:
		for l: Dictionary in legs:
			if l.n == "draw" and l.st == now().st:
				var a: Vector3 = l.a.p if l.ins else l.b.p
				var b: Vector3 = l.b.p if l.ins else l.a.p
				var d := (b - a) * Vector3(1, 0, 1)
				d = d.normalized() if d.length() > 0.2 else Vector3(0, 0, 1)
				var y := b.y - _size().y * 0.5
				var c := Vector3(b.x, y, b.z) + d * (_size().z * 0.5 + 0.9)
				var x := d.cross(Vector3.UP) * 0.5
				return [{"deck": deck, "p": c - x}, {"deck": deck, "p": c + x}]
		var r: Array = _rigs[0].line
		return [r[0], r[0]]


## Снятые сетки люков - на место.
static func close_nets(v: Vehicle, list: Array) -> void:
	for n: Dictionary in list:
		v.attach(n.item, v.global_transform * (n.xf as Transform3D), n.size, n.data)


## Как стропят: пушку, бревно и туше - две петли, коробки - крест-накрест, мелочь - сетка.
static func style(item: Dictionary) -> String:
	if item.id in ["cannon", "carcass", "mast", "keel"] or str(item.id).begins_with("log") or item.get("look", "") in ["log", "plank"]:
		return "loops"
	return "cross" if Cargo.is_cargo(item.id) or item.has("look") else "net"


## Стропы вокруг груза размером s, сходятся к гаку над ним.
static func strop(s: Vector3, how: String) -> ArrayMesh:
	var u := Shaped.Soup.new()
	var h := s * 0.5 + Vector3(0.02, 0.02, 0.02)
	var top := Vector3(0, s.y * 0.5 + 0.8, 0)
	var line := func(a: Vector3, b: Vector3) -> void: Props.bar(u, a, b, 0.02, 0.02, Color("c9a876"), 0.0)
	match how:
		"loops":
			var ax := 0 if s.x > s.z else 2
			for e: float in [-0.30, 0.30]:
				var c := Vector3.ZERO
				c[ax] = s[ax] * e
				var w := Vector3.ZERO
				w[2 - ax] = h[2 - ax] * 0.92
				line.call(top, c + w + Vector3(0, h.y * 0.2, 0))
				line.call(top, c - w + Vector3(0, h.y * 0.2, 0))
				line.call(c + w + Vector3(0, h.y * 0.2, 0), c + w * 0.8 - Vector3(0, h.y * 0.75, 0))
				line.call(c - w + Vector3(0, h.y * 0.2, 0), c - w * 0.8 - Vector3(0, h.y * 0.75, 0))
				line.call(c + w * 0.8 - Vector3(0, h.y * 0.75, 0), c - w * 0.8 - Vector3(0, h.y * 0.75, 0))
		"cross":
			for e: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				var c := e * h
				line.call(top, c + Vector3(0, h.y, 0))
				line.call(c + Vector3(0, h.y, 0), c - Vector3(0, h.y, 0))
				line.call(c - Vector3(0, h.y, 0), Vector3(0, -h.y, 0))
		_:
			for i in 5:
				var t := lerpf(-1.0, 1.0, i / 4.0)
				for ax: int in [0, 2]:
					var a := Vector3.ZERO
					a[ax] = h[ax] * t
					var b := Vector3.ZERO
					b[2 - ax] = h[2 - ax]
					line.call(a + b - Vector3(0, h.y, 0), a - b - Vector3(0, h.y, 0))
					line.call(a + b - Vector3(0, h.y, 0), a * 0.8 + b * 0.9 + Vector3(0, h.y * 0.9, 0))
					line.call(a - b - Vector3(0, h.y, 0), a * 0.8 - b * 0.9 + Vector3(0, h.y * 0.9, 0))
			for x: float in [-0.8, 0.8]:
				for z: float in [-0.8, 0.8]:
					line.call(Vector3(h.x * x, h.y * 0.9, h.z * z), top)
	return Shaped.to_mesh(u)


## Человек на погрузке: идёт к своему месту по палубам, трапам и через борт, делает своё и возвращается, откуда пришёл.
class Hand extends RefCounted:
	var l: Lift
	var q: Person
	var role := 0  # 0 и 1 - у груза, дальше - на канате
	var alien := false  # чужой: только на причале
	var there := false
	var at: Dictionary = {}  # где сейчас: {deck, p} на судне или {p}
	var _home: Dictionary = {}
	var _to := Vector3.INF
	var _way: Array = []
	var _gone := false

	func start() -> void:
		var s := q.global_position
		at = {"deck": -1, "p": l.v.global_transform.affine_inverse() * s} if Lading.aboard(l.v, s) else {"p": s}
		_home = at.duplicate()
		q._drop_steps()
		q._get_up()
		if q.brain is Mate:
			(q.brain as Mate).haul = self

	func _world(p: Dictionary) -> Vector3:
		return l.v.global_transform * (p.p as Vector3) if p.has("deck") else p.p

	## Дорога от места к месту.
	func _path(a: Dictionary, b: Dictionary) -> Array:
		if a.has("deck") and b.has("deck"):
			return Berth.way(l.v, a.p, b.p).map(func(p: Vector3) -> Dictionary: return {"deck": -1, "p": p})
		if not a.has("deck") and not b.has("deck") or l.gate.is_empty():
			return [b]
		var sea := a if b.has("deck") else b
		var ship := b if b.has("deck") else a
		var deck: Vector3 = l.gate.deck
		var rail: Vector3 = l.gate.rail
		var foot: Vector3 = l.gate.foot
		if l.gate.steep:
			rail.x += float(l.gate.e) * 0.2  # спиной к воде, лицом к борту
		var out := [{"deck": -1, "p": foot, "climb": true}, {"deck": -1, "p": rail, "climb": true}, {"deck": -1, "p": deck}]
		out.append_array(Berth.way(l.v, deck, ship.p).map(func(p: Vector3) -> Dictionary: return {"deck": -1, "p": p}))
		if b.has("deck"):
			return out
		var back := [sea, {"deck": -1, "p": foot, "climb": true}, {"deck": -1, "p": rail, "climb": true}, {"deck": -1, "p": deck}]
		back.reverse()
		return Berth.way(l.v, ship.p, deck).map(func(p: Vector3) -> Dictionary: return {"deck": -1, "p": p}) + back

	## Кадр работы. false - свободен.
	func go(dt: float) -> bool:
		if _gone or not is_instance_valid(l.v):
			_free()
			return false
		var end := l._shore_end()
		var leave := l.over or alien and (l.leg > end + 1 or l.leg == end + 1 and l.k > 0.5)
		var s: Dictionary = {"at": _home, "face": Vector3.INF, "task": ""} if leave else l.spot(self)
		var goal: Vector3 = _world(s.at)
		if _to == Vector3.INF or _to.distance_to(goal) > (0.9 if there and s.get("pace", 0.0) > 0.0 else 0.35):
			_to = goal
			_way = _path(at, s.at)
			there = false
		elif not _way.is_empty():
			_way[-1] = s.at
		q.velocity = Vector3.ZERO
		q.stroll = 0.0
		q.collision_layer = 0
		if s.get("pace", 0.0) > 0.0 and _way.is_empty():
			_way = [s.at]  # идёт рядом с грузом
		if not _way.is_empty():
			var to: Dictionary = _way[0]
			var a := _world(at)
			var v := _world(to) - a
			var steep: bool = l.gate.get("steep", false)
			var pace: float = (0.75 if steep else 1.3) if to.get("climb", false) else 1.75
			var next := _world(to) if v.length() <= pace * dt else a + v.normalized() * pace * dt
			if _under(next) and (not _under(a) or _off(next) < _off(a)):
				# Под висящим грузом не ходят: ждут, пока пронесут, а оказались под ним - отступают.
				if _under(a) and not to.get("climb", false):
					var away := (a - l.node.global_position) * Vector3(1, 0, 1)
					var p := a + (away.normalized() if away.length() > 0.05 else Vector3.RIGHT) * pace * dt
					at = {"deck": -1, "p": l.v.global_transform.affine_inverse() * p} if at.has("deck") else {"p": p}
				_task("")
				q.state = "idle"
				q.global_position = _world(at)
				return true
			if v.length() <= pace * dt:
				at = {"deck": -1, "p": to.p} if to.has("deck") else {"p": to.p}
				_way.pop_front()
			else:
				var p := a + v.normalized() * pace * dt
				at = {"deck": -1, "p": l.v.global_transform.affine_inverse() * p} if to.has("deck") else {"p": p}
			if to.get("climb", false) and steep:
				var hull := l.v.global_basis.x * -float(l.gate.e)
				q._yaw = lerp_angle(q._yaw, atan2(-hull.x, -hull.z), 1.0 - exp(-dt * 9.0))
			elif G.flat(v).length() > 0.06:
				q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 9.0))
			q.stroll = minf(pace, v.length() / maxf(dt, 0.001))
			q.state = "walk"
			_task("")
			q.global_position = _world(at)
			if _way.is_empty() and s.get("pace", 0.0) <= 0.0 or s.get("pace", 0.0) > 0.0 and v.length() < 0.4:
				there = true
			return true
		there = true
		if leave:
			_free()
			return false
		var here := _world(at)
		if _under(here):
			# Стоял и ждал, а груз пронесли прямо над ним: отступает.
			var away := (here - l.node.global_position) * Vector3(1, 0, 1)
			here += (away.normalized() if away.length() > 0.05 else Vector3.RIGHT) * 1.3 * dt
			at = {"deck": -1, "p": l.v.global_transform.affine_inverse() * here} if at.has("deck") else {"p": here}
		q.global_position = here
		var f: Vector3 = s.face - q.global_position
		if G.flat(f).length() > 0.1:
			q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 7.0))
		_task(s.task)
		q.state = "work" if s.task != "" else "idle"
		return true

	func _off(p: Vector3) -> float:
		return G.flat(p).distance_to(G.flat(l.node.global_position))

	func _under(p: Vector3) -> bool:
		return l.hangs() and is_instance_valid(l.node) and p.y < l.node.global_position.y - l._size().y * 0.5 - 0.2 and _off(p) < 1.2

	func _task(what: String) -> void:
		if q.brain:
			q.brain.task = what
		if not q._steps.is_empty():
			q._steps[0].do = what

	func _free() -> void:
		_gone = true
		l.hands.erase(self)
		l.aids.erase(self)
		if not is_instance_valid(q):
			return
		q.stroll = 0.0
		q.collision_layer = G.LAYER_BODY
		var b := q.brain as Mate
		if b and b.haul == self:
			b.haul = null
			if at.has("deck") and is_instance_valid(b.ship) and is_instance_valid(l.v):
				b.post = {"at": at.p, "yaw": q._yaw - l.v.global_rotation.y}
				b._goal = {}


## Ноша на талях: с причала или из лодки вверх, выше борта, над палубой к люку и вниз - на палубу или сквозь люк в трюм, либо той же
## дорогой обратно. У низкого борта её просто передают руками.
class Sling extends Node3D:
	var from: Callable
	var to: Callable
	var top: Callable  # где висит блок; пусто - без верёвки
	var done: Callable
	var over := Callable()  # выше чего пронести
	var secs := 3.2
	var stay := 0.0  # сколько ещё лежит там, куда опустили
	var _t := 0.0
	var _rope: MeshInstance3D = null
	var _box: MeshInstance3D
	var _ring := 0.75  # на какой высоте над ношей сходятся стропы

	func _init(kind: String, a: Callable, b: Callable, high: Callable, fn: Callable, t: float) -> void:
		from = a
		to = b
		top = high
		done = fn
		secs = t
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_box = MeshInstance3D.new()
		_box.mesh = Beach.mesh(kind)
		_box.material_override = G.mat("solid")
		var box := _box.mesh.get_aabb()
		var k := 1.0 if kind == "cannon" else 0.8 / maxf(maxf(box.size.x, box.size.z), 0.8)
		if kind in ["log", "plank"]:
			# Единичная сетка: растягиваем до настоящего бревна или вязанки досок.
			_box.scale = Vector3(3.0, 0.27, 0.27) if kind == "log" else Vector3(2.0, 0.16, 0.44)
		else:
			_box.scale = Vector3.ONE * k
			_box.position = -box.get_center() * k + Vector3(0, box.size.y * k * 0.5, 0)
		Shade.cast(_box, true)
		add_child(_box)
		if top.is_valid():
			# Стропы вокруг ноши и гак, как у всякого груза.
			var s := Vector3(3.0, 0.27, 0.27) if kind == "log" else Vector3(2.0, 0.16, 0.44) if kind == "plank" else box.size * k
			var bands := MeshInstance3D.new()
			bands.mesh = Lading.strop(s, Lading.style({"id": kind, "look": kind}))
			bands.material_override = G.mat("solid")
			bands.position.y = 0.0 if kind in ["log", "plank"] else s.y * 0.5
			add_child(bands)
			_ring = bands.position.y + s.y * 0.5 + 0.8
			_rope = MeshInstance3D.new()
			_rope.mesh = Rig._mesh_of("tube")
			_rope.material_override = G.mat("solid")
			G.dye(_rope, "tint", Color("b99a63"))
			_rope.top_level = true
			Shade.cast(_rope, false)
			add_child(_rope)

	func _process(dt: float) -> void:
		_t += dt
		if not from.is_valid() or not to.is_valid() or not done.is_valid():
			queue_free()  # шлюпки или судна, что вели груз, уже нет
			return
		var a: Vector3 = from.call()
		var b: Vector3 = to.call()
		if a == Vector3.INF or b == Vector3.INF:
			queue_free()
			return
		var k := clampf(_t / secs, 0.0, 1.0)
		var high := maxf(maxf(a.y, b.y), over.call() if over.is_valid() else -INF) + (0.9 if _rope else 0.7)
		var y := lerpf(a.y, high, smoothstep(0.0, 0.40, k)) if k < 0.5 else lerpf(high, b.y, smoothstep(0.66, 1.0, k))
		var p := a.lerp(b, smoothstep(0.34, 0.68, k))
		global_transform = Transform3D(Basis(Vector3.UP, sin(_t * 1.3) * 0.25), Vector3(p.x, y, p.z))
		if _rope:
			var t: Vector3 = top.call()
			Rig._stretch(_rope, Vector3(p.x, y + _ring, p.z), Vector3(lerpf(p.x, t.x, 0.35), t.y, lerpf(p.z, t.z, 0.35)), 0.03)
		if k >= 1.0:
			set_process(false)
			G.snd.at("place_wood2", global_position, -7.0)
			done.call()
			if stay <= 0.0:
				queue_free()
				return
			if _rope:
				_rope.visible = false
			get_tree().create_timer(stay).timeout.connect(queue_free)


# --- приказ о пушках


## Поставить или снять пушки: одну за другой, пока не кончатся места, пушки или терпение игрока.
class Guns extends RefCounted:
	var v: Vehicle
	var s: Squad
	var out := false
	var deck := -2
	var side := 0
	var total := 0
	var n := 0  # сколько уже сделано
	var over := false
	var stop := false
	var only: Variant = null  # одна эта пушка: лежит у борта или закреплена в трюме
	var lift: Lift = null
	var wake: Dictionary = {}  # из записи: ждёт своё судно
	var _land: Dictionary = {}
	var _by_z := 0.0  # против какого места судна класть за бортом: у люка, над которым ходит рея
	var _t := 0.0

	static func guns(v: Vehicle) -> Array:
		return v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon")

	static func ship_of(v: Vehicle) -> Yard.Ship:
		var keel: Build.Piece = v.bilge.keel_piece
		return Yard.ship_of(v.piece_at(v.shape_owner_get_shape_index(keel.owner_id, 0))) if keel and keel.owner_id >= 0 else null

	static func level(v: Vehicle, y: float) -> int:
		var lv := Berth.levels(v)
		var at := 0
		for i in lv.size():
			if float(lv[i].y) < y - 0.1:
				at = i
		return at

	func _mine(o: Vector3) -> bool:
		return (deck < 0 or level(v, o.y) == deck) and (side == 0 or signf(o.x) == side)

	## Свободные места у люков: [{xf - в осях судна, port}]
	func spots() -> Array:
		var y := ship_of(v)
		var list := []
		if y == null:
			return list
		var have := guns(v)
		var inv := v.global_transform.affine_inverse()
		for p in y.skins:
			if p.data.get("form", "") != "port" or p.data.has("pane"):
				continue
			var g := Yard.gun_at(y, p)
			if g.is_empty():
				continue
			var xf := inv * (g.xf as Transform3D)
			if _mine(xf.origin) and not have.any(func(q: Build.Piece) -> bool: return q.xf.origin.distance_to(xf.origin) < 0.8):
				list.append({"xf": xf, "port": v._real(p)})
		return list

	func taken() -> Array:
		return guns(v).filter(func(p: Build.Piece) -> bool: return _mine(p.xf.origin))

	## Откуда взять пушку, ближние первыми: лежит рядом, закреплена в трюме, в ящике, в запасе у берега, в рюкзаке. {k, n, o, at - место}.
	func sources() -> Array:
		var up: float = Items.get_def("cannon").part.size.y * 0.5
		if only != null:
			if only is Build.Piece:
				return [_bound(only)] if only in v.parts else []
			return [{"k": "loose", "n": 1, "o": only, "at": Lading.place_of(v, (only as Node3D).global_position - Vector3(0, up, 0))}] if is_instance_valid(only) and not (only as Node).is_queued_for_deletion() else []
		var list := _loose().map(func(c: LooseItem) -> Dictionary: return {"k": "loose", "n": 1, "o": c, "at": Lading.place_of(v, c.global_position - Vector3(0, up, 0))})
		for p: Build.Piece in Lading.held(v):
			list.append(_bound(p))
		for p in v.parts:
			if p.fix == "lashed" and p.data.has("st") and Cargo.is_cargo(p.data.st.id) and not Ration.private(p.data.st):
				for q: Dictionary in p.data.st.get("load", []):
					if q.id == "cannon":
						list.append({"k": "box", "n": int(q.get("n", 1)), "o": p.data.st, "at": _bound(p).at})
		for c in Lading.crews(v):
			if c.depot != Vector3.INF and c.depot.distance_to(v.global_position) < 60.0 and c.count("cannon") > 0:
				list.append({"k": "store", "n": c.count("cannon"), "o": c, "at": {"p": c.depot}})
		var P := G.player
		if P.global_position.distance_to(v.global_position) < v._len * 0.5 + 14.0 and P.bag.count("cannon") > 0:
			list.append({"k": "bag", "n": P.bag.count("cannon"), "o": P, "at": Lading.place_of(v, P.global_position)})
		return list

	func _bound(p: Build.Piece) -> Dictionary:
		return {"k": "held", "n": 1, "o": p, "at": {"deck": level(v, p.xf.origin.y), "p": p.xf.origin - Vector3(0, p.size.y * 0.5, 0), "yaw": p.xf.basis.get_euler().y}}

	func _stores() -> int:
		return sources().reduce(func(k: int, e: Dictionary) -> int: return k + int(e.n), 0)

	func _loose() -> Array:
		return G.loose.get_children().filter(func(c: Node) -> bool: return c is LooseItem and not c.is_queued_for_deletion() and (c as LooseItem).st.id == "cannon" and (c as LooseItem).global_position.distance_to(v.global_position) < v._len * 0.5 + 16.0)

	## Почему не выйдет. Пусто - можно начинать.
	func check() -> String:
		if v.is_raft() or v._len < 6.5:
			return Lang.t("На лодку пушку не поставить: опрокинет")
		var todo := taken() if out else spots()
		if todo.is_empty():
			return Lang.t("Снимать нечего: пушек там нет") if out else Lang.t("Свободных пушечных люков там нет")
		var have := todo.size() if out else _stores()
		if have == 0:
			return Lang.t("Ставить нечего: пушки должны лежать на берегу рядом, в трюме или в запасе")
		if crew().size() < 3:
			return Lang.t("Мало рук: на канат и к стропам нужно хотя бы трое, лучше шестеро")
		var why := []
		todo = _fit(todo, why)
		if todo.is_empty():
			return why[0]
		total = mini(todo.size(), todo.size() if out else have)
		_aim(todo[0].xf)
		_land = landing()
		if _land.is_empty() and (out or not sources().any(func(e: Dictionary) -> bool: return e.at.has("deck"))):
			return Lang.t("Пушку некуда поставить: подойди к причалу, к крутому берегу или подгони к борту плот")
		return ""

	func _aim(xf: Transform3D) -> void:
		var r := Lading.route(v, level(v, xf.origin.y), Items.get_def("cannon").part.size, xf.origin)
		_by_z = clampf(float(r.stages[-1].h.z), -v._len * 0.3, v._len * 0.3) if r.has("stages") else 0.0

	## Те, до чьей палубы пушка пройдёт. why - почему нельзя до остальных.
	func _fit(todo: Array, why := []) -> Array:
		var by := {}
		return todo.filter(func(q: Variant) -> bool:
			var d := level(v, (q.xf as Transform3D).origin.y)
			if not by.has(d):
				by[d] = Lading.can(v, d, Lading.GUN, Items.get_def("cannon").part.size)
				if by[d] != "":
					why.append(by[d])
			return by[d] == "")

	func crew() -> Array[Person]:
		return Lading.crew(v)

	## Где за бортом положить: ровное место в пределах вылета, плот или лодка у борта. Пусто - негде.
	func landing() -> Dictionary:
		var by := Vector3(0, 0, _by_z)
		var reach := v._wide * 0.5 + 4.2
		for e: float in ([side, -side] if side != 0 else [1.0, -1.0]):
			for dz: float in [0.0, 1.2, -1.2, 2.4, -2.4, 3.8, -3.8, 5.2, -5.2]:
				for d: float in [1.3, 1.9, 2.6, 3.4]:
					var x := v._wide * 0.5 + d
					if x > reach or absf(dz) > v._len * 0.4:
						continue
					var a := v.global_transform * Vector3(e * x, 0, by.z + dz)
					var top := maxf(v.global_position.y + 5.0, a.y + 3.0)
					var h := G.ray(Vector3(a.x, top, a.z), Vector3(a.x, a.y - 5.0, a.z), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE, [v.get_rid()])
					if h.is_empty() or (h.normal as Vector3).y < 0.8:
						continue
					var p: Vector3 = h.position
					var raft := h.collider as Vehicle
					if raft:
						if raft.is_raft():
							return {"boat": raft, "p": raft.global_transform.affine_inverse() * p}
						continue
					var wl := G.world.water_level(p.x, p.z)
					if wl > -900.0 and p.y < wl + 0.05:
						continue
					# Край причала узок: проверяем, что ляжет вся пушка.
					var flat := true
					for c: Vector2 in [Vector2(0.6, 0.5), Vector2(-0.6, 0.5), Vector2(0.6, -0.5), Vector2(-0.6, -0.5)]:
						var g := G.ray(p + Vector3(c.x, 0.8, c.y), p + Vector3(c.x, -0.6, c.y), G.LAYER_TERRAIN | G.LAYER_BUILD)
						flat = flat and not g.is_empty() and absf((g.position as Vector3).y - p.y) < 0.35
					if flat:
						return {"p": p}
		return {}

	func step(dt: float) -> void:
		if not wake.is_empty():
			_revive()
			return
		if not is_instance_valid(v) or v.lost or v.sunk:
			over = lift == null or lift.over
			return
		if lift != null:
			if lift.over and lift.hands.is_empty():
				lift = null
			else:
				_call_up()
			return
		_t -= dt
		if _t > 0.0:
			return
		_t = 0.8
		if stop or n >= total:
			_end()
			return
		_next()

	func _end() -> void:
		over = true
		if n > 0:
			G.say((Lang.t("Пушки сняты: %d") if out else Lang.t("Пушки на местах и закреплены: %d")) % n, "ok")

	## Добрать людей, если кто-то ушёл.
	func _call_up() -> void:
		if lift.over or lift.hands.size() >= lift.need:
			return
		for q in crew():
			if lift.hands.size() < lift.need:
				lift.join(q)

	func _next() -> void:
		var todo := _fit(taken() if out else spots())
		if not todo.is_empty():
			_aim(todo[0].xf)
		_land = landing()
		# Что на судне, до берега не носят: из трюма пушку поднимают люком. Без берега берут только такие.
		var from := [] if out else sources().filter(func(e: Dictionary) -> bool: return e.at.has("deck") or not _land.is_empty())
		if todo.is_empty() or out and _land.is_empty() or not out and from.is_empty():
			_end()
			return
		# Снимают с верхних палуб к нижним, ставят наоборот: чтобы груз не ходил над уже стоящими.
		todo.sort_custom(func(a: Variant, b: Variant) -> bool: return a.xf.origin.y > b.xf.origin.y if out else a.xf.origin.y < b.xf.origin.y)
		var xf: Transform3D = todo[0].xf
		var port: Build.Piece = todo[0].port if not out else _port_at(xf)
		var d := level(v, xf.origin.y)
		if out:
			v._free_part(todo[0])
			_start(xf, port, d, {"deck": d, "p": xf.origin}, _row())
			return
		var src: Dictionary = from[0]
		var place: Dictionary = src.at
		var way := []
		if not place.has("deck") and not under(place):
			way = Lading.trail(Lading.world(v, place), Lading.world(v, _land))
			place = _land
		_fetch(src)
		_start(xf, port, d, place, way)

	## Достанет ли сюда рея: груз у самого борта, против своего люка.
	func under(place: Dictionary) -> bool:
		var o := v.global_transform.affine_inverse() * Lading.world(v, place)
		return absf(o.x) < v._wide * 0.5 + 4.2 and absf(o.x) > v._wide * 0.5 + 0.7 and absf(o.z - _by_z) < 4.0

	## Снятые откатывают в ряд, чтобы не мешали следующей.
	func _row() -> Array:
		if _land.has("boat"):
			return []
		var p: Vector3 = _land.p
		var z := v.global_basis.z.normalized()
		var away := (p - v.global_position) * Vector3(1, 0, 1)
		away -= z * away.dot(z)
		var q := p + away.normalized() * (1.6 + 1.3 * (n % 3)) + z * 1.9 * (n / 3)
		var h := G.ray(q + Vector3(0, 1.5, 0), q - Vector3(0, 1.5, 0), G.LAYER_TERRAIN | G.LAYER_BUILD)
		return [] if h.is_empty() else Lading.trail(p, h.position)

	func _port_at(xf: Transform3D) -> Build.Piece:
		var best: Build.Piece = null
		var bd := 1.6
		for p in Battery.ports(v):
			var e: Array = p.data.get("e", [])
			var c := Vector3.ZERO
			for i in range(0, e.size(), 3):
				c += Vector3(e[i], e[i + 1], e[i + 2]) * 3.0 / e.size()
			var o := (p.xf * c).distance_to(xf.origin)
			if o < bd:
				bd = o
				best = p
		return best

	## from - откуда поднимают, way - дорога по берегу: до борта, а у снятой - от него.
	func _start(xf: Transform3D, port: Build.Piece, d: int, from: Dictionary, way: Array) -> void:
		var l := Lift.new()
		l.v = v
		l.item = {"id": "cannon", "n": 1}
		l.from = from
		l.to = _land if out else {"deck": d, "p": xf.origin}
		l.deck = d
		l.shore = _land
		if out:
			l.tail = way
		else:
			l.trail = way
		l.slot = {"xf": xf, "port": port}
		l.done = _placed
		if not l.plan():
			_back(xf, from)
			var why := Lading.can(v, d, Lading.GUN, Lading.size(l.item))
			G.say(why if why != "" else Lang.t("Подъём не выходит"), "bad")
			stop = true
			return
		lift = l
		G.folk.lading.lifts.append(l)
		_call_up()
		l.hail_near()

	## Не вышло: пушка остаётся там, где была.
	func _back(xf: Transform3D, from: Dictionary) -> void:
		if out:
			v.attach("cannon", v.global_transform * xf, Items.get_def("cannon").part.size, {})
		else:
			G.loose.spawn({"id": "cannon", "n": 1}, Transform3D(Basis.IDENTITY, Lading.world(v, from) + Vector3(0, 0.6, 0)), Vector3.ZERO)

	## Пушку взяли с места, где она лежала.
	func _fetch(src: Dictionary) -> void:
		match src.k:
			"loose":
				(src.o as Node).queue_free()
			"held":
				v._free_part(src.o)
			"box":
				Hold._seen.erase(v.get_instance_id())
				for q: Dictionary in (src.o.load as Array).duplicate():
					if q.id == "cannon":
						q.n = int(q.get("n", 1)) - 1
						if int(q.n) <= 0:
							(src.o.load as Array).erase(q)
						break
			"store":
				(src.o as Squad).add("cannon", -1)
			"bag":
				G.player.bag.take("cannon", 1)

	func _placed(at: Transform3D) -> void:
		if lift.end != "":
			G.say(lift.end, "bad")
			stop = true
			return
		n += 1
		if out:
			G.loose.spawn({"id": "cannon", "n": 1}, at.translated(Vector3(0, 0.05, 0)), Vector3.ZERO)
			_arm(false)
		else:
			var xf: Transform3D = lift.slot.xf
			v.attach("cannon", v.global_transform * xf, Items.get_def("cannon").part.size, {})
			_arm(true)
		G.say((Lang.t("Пушка на берегу: %d из %d") if out else Lang.t("Пушка на месте: %d из %d")) % [n, total], "ok")

	func _arm(on: bool) -> void:
		var port: Build.Piece = lift.slot.get("port")
		if port == null or not port in v.parts:
			return
		port.data.armed = on
		if not on:
			port.data.erase("armed")

	# --- запись

	func save() -> Dictionary:
		if not wake.is_empty():
			return wake
		var d := {"at": v.global_position, "len": v._len, "out": out, "deck": deck, "side": side, "total": total, "n": n, "stop": stop}
		if lift != null and not lift.over:
			d.lift = {"xf": lift.slot.xf, "deck": lift.deck, "leg": lift.leg, "k": lift.k, "nets": lift.nets, "land": Lading.world(v, _land) if not _land.is_empty() else Vector3.INF, "way": lift.tail if out else lift.trail,
				"from": {"p": Lading.world(v, lift.from)} if lift.from.has("boat") else lift.from}
		elif lift != null:
			d.nets = lift.nets
		return d

	## Мир загружен: найти своё судно и продолжить с того же места.
	func _revive() -> void:
		for c: Node in G.game.vehicles.get_children():
			var o := c as Vehicle
			if o == null or absf(o._len - float(wake.len)) > 0.3 or o.global_position.distance_to(wake.at) > 8.0:
				continue
			v = o
			out = wake.out
			deck = int(wake.deck)
			side = int(wake.side)
			total = int(wake.total)
			n = int(wake.n)
			stop = wake.stop
			s = G.folk.fleet.of(v)
			var was: Dictionary = wake.get("lift", {})
			wake = {}
			if was.is_empty():
				return
			_land = landing()
			if _land.is_empty() and was.land != Vector3.INF:
				_land = {"p": was.land}
			var at: Dictionary = was.get("from", _land)
			_start(was.xf, _port_at(was.xf), int(was.deck), Lading.place_of(v, at.p) if not at.has("deck") else at, was.get("way", []))
			if lift != null:
				lift.nets = was.nets
				lift.leg = clampi(int(was.leg), 0, lift.legs.size() - 1)
				lift.k = float(was.k)
			return
		_t += 1.0
		if _t > 600.0:
			over = true
