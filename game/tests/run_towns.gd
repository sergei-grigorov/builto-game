extends RefCounted
## Поселения: сколько их и какие, сколько дворов, где стоят дома и дороги, как хутор растёт. Буквы: p - только разметка, w - подойти, g - рост, e - тридцать дней без игрока, d - вывести планы.
## Съёмке: load("res://tests/run_towns.gd").make(ступень) - место нужной ступени, готовое и размеченное.


## Ближайшее место этой ступени: 0 хутор, 1 деревня, 2 село, 3 город. Отдаёт {v, c - середина, r - радиус}. Дома встают, когда игрок ближе 460 м.
## style - уклад (wood, stone, adobe, stilt, tent), пусто - любой. Нет такой ступени рядом - поднимает ближайшее место.
static func make(tier: int, style := "") -> Dictionary:
	var all := G.folk.around(G.player.global_position, 9).filter(func(q: Dictionary) -> bool: return not q.get("wild", false) and not q.get("born", false) and Fate.doom(q) > 500.0 and (style == "" or q.style == style))
	if all.is_empty():
		return {}
	var got := all.filter(func(q: Dictionary) -> bool: return Fate.birth(q) == tier)
	if got.is_empty():
		got = all.filter(func(q: Dictionary) -> bool: return tier < 3 or G.folk._shore(q))
		got = [got[0] if not got.is_empty() else all[0]]
		got[0].rank = tier
	var v: Dictionary = got[0]
	G.folk.quarter.lay_out(v)
	return {"v": v, "c": v.p, "r": radius(v)}


## Живая деревня рядом для проверок, где нужны руки и дома: не хутор на два двора, если есть место крупнее, и людей не
## меньше least. fit - что ещё от неё нужно, far - на сколько клеток искать. Пусто - такой нет.
static func alive(least := 8, fit := Callable(), far := 6) -> Dictionary:
	var all := G.folk.around(G.player.global_position, far).filter(func(q: Dictionary) -> bool: return not q.get("wild", false) and not q.has("empty") and not q.get("city", false) and not Fate.holds(q))
	for tier: int in [1, 0, 2]:
		for q: Dictionary in all:
			if Fate.birth(q) != tier or fit.is_valid() and not fit.call(q):
				continue
			Ages.hurry(q)
			if q.has("empty") or tier > 0 and (q.done as Array).size() < 6:
				continue
			q.pop = maxi(int(q.pop), least)
			return q
	return {}


## Найдётся ли в деревне место под n новых построек сразу. big - большие дома.
static func places(v: Dictionary, n: int, big := true) -> bool:
	var q := v.duplicate()
	q.plots = (v.plots as Array).duplicate()
	for i in n:
		var p: Vector3 = G.folk._find_place(q, 4.4 if big else 3.8, big, 0.0 if big else 8.6)
		if p == Vector3.INF:
			return false
		(q.plots as Array).append(G.arr(p))
	return true


## Деревня из брёвен или камня, где есть место под n построек: тесное село для проверок стройки не годится.
static func roomy(n: int, big := true, least := 14, styles := ["wood", "stone"]) -> Dictionary:
	for q: Dictionary in G.folk.around(G.player.global_position, 9):
		if not q.style in styles or q.get("wild", false) or q.has("empty") or Fate.holds(q) or Fate.birth(q) > 2:
			continue
		Ages.hurry(q)
		if not q.has("empty") and places(q, n, big):
			q.pop = maxi(int(q.pop), least)
			return q
	return {}


static func radius(v: Dictionary) -> float:
	var r: float = Layout.CORE[Layout.tier(v)]
	for l: Array in v.get("lots", []):
		r = maxf(r, G.flat(v.p).distance_to(Vector2(l[0], l[2])))
	return r


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pwg"
	await t.begin(seed_v)
	if only.contains("p") or only.contains("d"):
		_plans(t, only.contains("d"))
	if only.contains("w"):
		await _walk(t)
	if only.contains("g"):
		await _rise(t)
	if only.contains("e"):
		_month(t)


func _plans(t: Node, draw: bool) -> void:
	var F := G.folk
	var rk := [[], [], [], []]
	for v in F.around(G.player.global_position, 9):
		if not v.get("wild", false) and not v.get("born", false):
			rk[Fate.birth(v)].append(v)
	var n: Array = rk.map(func(q: Array) -> int: return q.size())
	t.ok(n[0] > n[1] and n[0] + n[1] > (n[2] + n[3]) * 5 and n[2] + n[3] > 0, "хуторов %d, деревень %d, сёл %d, городов %d" % n)
	var near := 1e9
	for v: Dictionary in rk[3]:
		for w: Dictionary in rk[3]:
			if v.id != w.id:
				near = minf(near, G.flat(v.p).distance_to(G.flat(w.p)))
	var close := 1e9
	for v: Dictionary in rk[0]:
		for w: Dictionary in rk[2] + rk[3]:
			close = minf(close, G.flat(v.p).distance_to(G.flat(w.p)))
	t.ok(close > 110.0, "от хутора до села или города не меньше %.0f м" % close)
	t.ok(near > 490.0, "между городами не меньше %.0f м" % near)
	for r in 4:
		for v: Dictionary in rk[r].slice(0, 5):
			var us := Time.get_ticks_usec()
			F.quarter.lay_out(v)
			us = Time.get_ticks_usec() - us
			var homes: int = (v.lots as Array).filter(func(l: Array) -> bool: return (l[4] as String)[0] != "p").size()
			print("ПЛАН ступень %d %s %s %s: домов %d, хотели %d из %d, общественных %d, дорог к соседям %d, улиц %d, построек %d/%d, разметка %d мс" % [r, v.id, v.name, v.style, homes, Layout.want(v), Layout.most(v), v.lots.size() - homes, v.ways.size(), v.streets.size(), Ages.size_now(v), Ages.limit(v), us / 1000])
			_check(t, v)
			if draw:
				var hs := []
				for y in 60:
					for x in 60:
						var p := Vector2(v.p.x + (x - 30) * 8.0, v.p.z + (y - 30) * 8.0)
						hs.append(-99 if Layout.wet(p.x, p.y, 0.0) else roundi(G.world.height(p.x, p.y)))
				print("РИСУНОК ", JSON.stringify({"n": "%s %d" % [v.name, r], "c": [v.p.x, v.p.z], "h": hs, "lots": v.lots.map(func(l: Array) -> Array: return l + [Quarter.room_of(l[4]).x, Quarter.room_of(l[4]).y]), "s": v.streets, "w": v.ways, "core": Layout.CORE[r], "a": v.acres}))


## Дома не стоят в воде, друг на друге и на дороге, смотрят на свою улицу.
func _check(t: Node, v: Dictionary) -> void:
	var wet := 0
	var over := 0
	var onto := 0
	var back := 0
	var all: Array = []
	for l: Array in v.lots:
		if Publics.is_key(l[4]) and Publics.kind(l[4]) in ["wall", "rampart", "tower", "gate"]:
			continue
		var s := Layout.spot(Vector2(l[0], l[2]), float(l[3]), Quarter.size_of(l[4]), 0.0)
		for q: Layout.Spot in all:
			over += int(s.cross(q, 0.0))
		all.append(s)
		if Layout.level(s, true, 0.0).is_empty():
			wet += 1
			var lo := 1e9
			var hi := -1e9
			var pool := 0
			for i in 5:
				for k in 5:
					var p := s.c + s.x * (i * 0.5 - 1.0) * s.h.x + Vector2(sin(s.yaw), cos(s.yaw)) * (k * 0.5 - 1.0) * s.h.y
					lo = minf(lo, G.world.height(p.x, p.y))
					hi = maxf(hi, G.world.height(p.x, p.y))
					pool += int(Layout.wet(p.x, p.y, 0.5))
			print("      %s у (%.0f, %.0f), %.0f м от середины: в воде проб %d, перепад %.1f м, провал %s" % [l[4], l[0], l[2], G.flat(v.p).distance_to(s.c), pool, hi - lo, Layout.over_hole(s, 0.0)])
		var near := 1e9
		for q: Array in v.streets:
			var p := Layout.unpack(q[0])
			for i in p.size() - 1:
				var o := Geometry2D.get_closest_point_to_segment(s.c, p[i], p[i + 1])
				if o.distance_to(s.c) < near:
					near = o.distance_to(s.c)
				for k in 5:
					if s.near(p[i].lerp(p[i + 1], k / 4.0), float(q[1]) - 0.1):
						onto += 1
						break
		var fwd := -Vector2(sin(s.yaw), cos(s.yaw))
		var step := s.c + fwd * (s.h.y + 7.0)
		if not (Publics.is_key(l[4]) and (Publics.apart(l[4]) or Publics.kind(l[4]) in ["warehouse", "customs", "port_office"])) and not (v.streets as Array).any(func(q: Array) -> bool: return Layout.near_line(q[0], step.x, step.y) < 6.0):
			back += 1
	t.ok(wet == 0 and over == 0 and onto == 0, "%s: в воде или на круче %d, друг на друге %d, на улице %d" % [v.name, wet, over, onto])
	t.ok(back == 0, "%s: боком к ближней улице %d из %d" % [v.name, back, v.lots.size()])
	_ring(t, v)


## В городской стене нет щелей, куда пройдёт человек. Дальше SEA звена нет нарочно: там вода, круча или чужой двор.
func _ring(t: Node, v: Dictionary) -> void:
	const SEA := 4.0
	var links: Array = []
	for l: Array in v.lots:
		if Publics.is_key(l[4]) and Publics.kind(l[4]) in ["wall", "rampart", "tower", "gate"]:
			var s := Layout.spot(Vector2(l[0], l[2]), float(l[3]), Quarter.size_of(l[4]), 0.0)
			links.append([s.c - s.x * s.h.x, s.c + s.x * s.h.x, l[4]])
	var holes := []
	for i in links.size():
		for e in 2:
			var end: Vector2 = links[i][e]
			var near := 1e9
			for k in links.size():
				if k != i:
					near = minf(near, end.distance_to(Geometry2D.get_closest_point_to_segment(end, links[k][0], links[k][1])))
			if near > 0.8 and near < SEA:  # на повороте кольца оси расходятся на полметра, но изнутри звенья уже внахлёст
				holes.append("%s у (%.0f, %.0f): %.1f м" % [links[i][2], end.x, end.y, near])
	t.ok(holes.is_empty(), "%s: звеньев стены %d, щелей между ними %d %s" % [v.name, links.size(), holes.size(), str(holes).left(400)])


## Места домов известны издали и потом не меняются.
func _stay(t: Node) -> void:
	var F := G.folk
	var v := {}
	for q in F.around(G.player.global_position, 9):
		if v.is_empty() and Fate.birth(q) == 1 and not q.get("wild", false) and not q.get("born", false) and not q.has("sited") and Fate.doom(q) > 500.0 and Layout.fits(q):
			v = q
	t.ok(not v.is_empty(), "есть деревня, где ещё не были")
	if v.is_empty():
		return
	await t.put(t.ground(v.p.x + 300.0, v.p.z) + Vector3(0, 1, 0))
	await t.till(func() -> bool: return v.has("sited"), 60.0)
	t.ok(v.has("sited") and not v.get("born", false), "%s: за 300 м места выбраны, а стройки нет: %d" % [v.name, (v.get("sited", []) as Array).size()])
	if not v.has("sited"):
		return
	var was: Array = (v.sited as Array).duplicate(true)
	await t.put(t.ground(v.p.x + 180.0, v.p.z) + Vector3(0, 1, 0))
	await t.till(func() -> bool: return v.get("ready", false), 120.0)
	var same := 0
	var all := 0
	for i in was.size():
		if (was[i] as Array).is_empty() or i >= v.done.size():
			continue
		all += 1
		if v.done[i] == was[i][0] and G.vec(v.plots[i]).distance_to(G.vec(was[i][1])) < 0.3:
			same += 1
		else:
			print("      сдвинулся №%d: ждали %s, стоит %s в %.1f м" % [i, was[i][0], v.done[i], G.flat(G.vec(v.plots[i])).distance_to(G.flat(G.vec(was[i][1])))])
	t.ok(v.get("ready", false) and all > 3 and same == all, "дома встали там, где их видели издали: %d из %d" % [same, all])


## Подойти к селу издалека: дома видны раньше, чем до них дойти, и по дороге сами не прибавляются.
func _walk(t: Node) -> void:
	var F := G.folk
	await _stay(t)
	var all := []
	for far: int in [9, 14, 20]:  # сёла редки: ищем и за дальними соседями
		if all.is_empty():
			all = F.around(G.player.global_position, far).filter(func(q: Dictionary) -> bool: return not q.get("wild", false) and not q.get("born", false) and not q.has("streets") and q.style != "tent" and Fate.birth(q) == 2 and Fate.doom(q) > 500.0)
	t.ok(not all.is_empty(), "есть село, где ещё не были")
	if all.is_empty():
		return
	var v: Dictionary = all[0]
	await t.put(t.ground(v.p.x + 390.0, v.p.z) + Vector3(0, 1, 0))
	for i in 160:
		await t.sec(0.5)
		if v.has("streets"):
			break
	t.ok(v.has("streets") and not v.born, "%s: улицы и дома видны за %.0f м" % [v.name, G.flat(v.p).distance_to(G.flat(G.player.global_position))])
	if not v.has("streets"):
		return
	var n: int = v.lots.filter(func(l: Array) -> bool: return int(l[6]) == 1).size()
	await t.put(t.ground(v.p.x + 180.0, v.p.z) + Vector3(0, 1, 0))
	for i in 240:
		await t.sec(0.5)
		if v.get("ready", false):
			break
	await t.put(t.ground(v.p.x + 8.0, v.p.z + 8.0) + Vector3(0, 1, 0))
	await t.sec(6.0)
	var now: int = v.lots.filter(func(l: Array) -> bool: return int(l[6]) == 1).size()
	t.ok(absi(now - n) <= 1, "пока шёл, домов не прибавилось: %d и %d" % [n, now])
	t.ok(F.homes(v) >= 35 and F.homes(v) <= 125, "дворов в селе %d, жителей %d, поимённо %d, на виду %d" % [F.homes(v), int(v.pop), (v.kin as Array).size(), F.people.size()])
	t.ok(G.world.road(v.streets[0][0][4], v.streets[0][0][5]) > 0.5, "улица протоптана")
	var bad := 0
	for i in v.plots.size():
		if not F.stands(v, i):
			print("      места не нашлось и не построено: №%d %s" % [i, v.done[i]])
			continue
		var on: bool = i > 0 and not v.done[i] in ["pier", "wharf", "port"] and not Folk.FLEET.has(v.done[i]) and v.streets.any(func(q: Array) -> bool: return Layout.near_line(q[0], v.plots[i][0], v.plots[i][2]) < 2.2)
		if on:
			print("      на улице: №%d %s, до костра %.1f м" % [i, v.done[i], G.flat(G.vec(v.plots[i])).distance_to(G.flat(v.fire))])
		bad += int(i > 0 and not v.done[i] in ["pier", "wharf", "port"] and not Folk.FLEET.has(v.done[i]) and v.streets.any(func(q: Array) -> bool: return Layout.near_line(q[0], v.plots[i][0], v.plots[i][2]) < 2.2))
	t.ok(bad == 0, "построек у площади поперёк улицы: %d из %d" % [bad, v.plots.size()])


## Хутор, которому тесно, вырастает в деревню, и дома в нём сперва участки, а не готовые.
func _rise(t: Node) -> void:
	var F := G.folk
	var all := F.around(G.player.global_position, 9).filter(func(q: Dictionary) -> bool: return not q.get("wild", false) and not q.get("born", false) and Fate.birth(q) == 0 and Ages.vigor(q) > 0.5 and Fate.doom(q) > 500.0)
	t.ok(not all.is_empty(), "есть хутор")
	if all.is_empty():
		return
	var v: Dictionary = all[0]
	Ages.hurry(v)
	t.ok(F.homes(v) <= 4 and F.homes(v) >= 1 and int(v.pop) <= 25, "%s: хутор, дворов %d, людей %d" % [v.name, F.homes(v), int(v.pop)])
	await t.put(t.ground(v.p.x + 9.0, v.p.z + 9.0) + Vector3(0, 1, 0))
	await t.sec(4.0)
	v.pop = F.homes(v) * 3
	Kin.of(v)
	Layout.thrive(v, 11.0)
	t.ok(Layout.tier(v) == 1, "тесно - стал деревней")
	for i in 100:
		await t.sec(0.5)
		if int(v.get("civic_t", 0)) == 1:
			break
	var lots: Array = v.lots.filter(func(l: Array) -> bool: return int(l[6]) == 0)
	t.ok(lots.size() >= 3 and Quarter.want(v) > 0, "намечено дворов %d, готовыми сами не встали" % lots.size())
	v.lot_at = 0.0
	(v.queue as Array).clear()
	v.stage = ""
	t.ok(F.quarter.build_next(v), "артель берётся за первый")


## Тридцать дней без игрока: места не вымирают с голоду, люди рождаются, войны не выкашивают хутора.
func _month(t: Node) -> void:
	var F := G.folk
	var all := F.around(G.player.global_position, 5).filter(func(q: Dictionary) -> bool: return not q.get("wild", false) and Fate.doom(q) > 500.0)
	# По два-три места каждой ступени: всю округу разом память телефона и прогона не держит.
	var few := [0, 0, 0, 0]
	all = all.filter(func(q: Dictionary) -> bool:
		few[Fate.birth(q)] += 1
		return few[Fate.birth(q)] <= [3, 3, 2, 1][Fate.birth(q)])
	for v: Dictionary in all:
		Ages.hurry(v)
	var was := all.map(func(q: Dictionary) -> int: return int(q.pop))
	var lean := {}
	for d in 30:
		G.sky.time += 1.0
		for v: Dictionary in all:
			Ages.hurry(v)
			if Larder.hungry(v):
				lean[v.id] = int(lean.get(v.id, 0)) + 1
	var gone := [0, 0, 0, 0]
	var n := [0, 0, 0, 0]
	var men := [0, 0, 0, 0]
	var then := [0, 0, 0, 0]
	for i in all.size():
		var v: Dictionary = all[i]
		var r := Fate.birth(v)
		n[r] += 1
		then[r] += was[i]
		men[r] += int(v.pop)
		gone[r] += int(v.has("empty") or int(v.pop) < 2)
	print("МЕСЯЦ мест по ступеням ", n, " людей было ", then, " стало ", men, " опустело ", gone, " голодных мест-дней ", lean.values().reduce(func(a: int, b: int) -> int: return a + b, 0), " из ", all.size() * 30, " войн ", F.war.wars.size())
	t.ok(gone[0] + gone[1] + gone[2] + gone[3] <= maxi(1, all.size() / 10), "опустело мест %d из %d" % [gone[0] + gone[1] + gone[2] + gone[3], all.size()])
	for r in 4:
		t.ok(n[r] == 0 or men[r] >= then[r] * 0.8, "ступень %d: людей было %d, через месяц %d" % [r, then[r], men[r]])
