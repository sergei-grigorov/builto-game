extends RefCounted
## Обстановка домов: в каждом виде комнаты вещи не пересекают друг друга, стены, окна и двери, от порога доходят до каждой, есть где спать,
## сидеть и готовить, а у соседей всё по-разному. Буквы: p - чертежи (без мира), w - дом в мире: стоит, не падает, хозяин спит и ест.

const TOUCH: Array[String] = ["candle", "candlestick", "candelabra", "lamp_dish", "sconce", "chandelier", "chandelier_wheel", "beam"]


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pw"
	if only.contains("p"):
		_plans(t)
	if only.contains("w"):
		await _world(t, seed_v)


## Все комнаты, которые бывают: [имя, комната, уклад, достаток].
static func rooms() -> Array:
	var out := []
	for s: String in ["wood", "stone", "adobe", "stilt", "town"]:
		var th: float = {"wood": 0.32, "stone": 0.34, "adobe": 0.36, "stilt": 0.145, "town": 0.24}[s]
		out.append(["%s_poor" % s, Rooms.plain(4.6 if s != "stilt" else 4.4, 4.2 if s != "stilt" else 3.8, 0, th), s, 0])
		out.append(["%s_mid" % s, Rooms.plain(5.2, 4.2, 0, th), s, 0])
		out.append(["%s_rich" % s, Rooms.plain(6.2, 5.0, 1, th), s, 1])
		out.append(["%s_manor" % s, Rooms.plain(7.6, 5.8, 1, th), s, 2])
	for u: String in ["parlour", "bed", "shop", "tavern", "store", "stable", "smithy", "mill", "chapel", "guard", "office", "school", "ward", "hall"]:
		for big: bool in [false, true]:
			var r := Rooms.plain(7.8 if big else 5.4, 6.4 if big else 4.6, 1, 0.32, u)
			r.high = 2.9
			out.append(["%s%s" % [u, "_big" if big else ""], r, "town", 1 + int(big)])
	return out


func _plans(t: Node) -> void:
	var us := 0
	var n := 0
	for q: Array in rooms():
		var seen := {}
		var least := 99
		for no in 12:
			var from := Time.get_ticks_usec()
			var list := Rooms.fit(q[1], q[2], q[3], no)
			us += Time.get_ticks_usec() - from
			n += 1
			var bad := check(list, q[1], q[2], q[3], no)
			t.ok(bad.is_empty(), "%s №%d: %s" % [q[0], no, "вещей %d" % list.size() if bad.is_empty() else str(bad)])
			seen[hash(list.map(func(e: Array) -> Array: return [e[3].get("nook", e[0]), (e[1] as Transform3D).origin.snapped(Vector3.ONE * 0.2)]))] = 1
			least = mini(least, list.size())
		t.ok(seen.size() >= 8, "%s: разных обстановок %d из 12, вещей от %d" % [q[0], seen.size(), least])
	print("    комната считается %.1f мс" % (us / 1000.0 / n))


static func _name(e: Array) -> String:
	return str((e[3] as Dictionary).get("nook", e[0]))


## Что не так с обстановкой: пусто - всё хорошо.
static func check(list: Array, room: Dictionary, _style: String, _rich: int, _no: int) -> Array:
	var bad := []
	var c: Vector3 = room.c
	var half: Vector2 = room.half
	var solid := []
	var floor_ := []
	for e: Array in list:
		var name := _name(e)
		var x: Transform3D = e[1]
		var s: Vector3 = e[2]
		var d := absf(x.basis.x.y) * s.x + absf(x.basis.y.y) * s.y + absf(x.basis.z.y) * s.z
		var low := x.origin.y - d * 0.5 - c.y
		var r := Furnish._rect(x, s)
		if (e[3] as Dictionary).has("fire"):
			var hearth := Rect2(Vector2(x.origin.x, x.origin.z) - Vector2(0.48, 0.48), Vector2(0.96, 0.96))
			solid.append([name, hearth, 0.0, 0.9])
			floor_.append([name, hearth])
			continue
		if name in TOUCH:
			continue
		if not Rect2(Vector2(c.x, c.z) - half, half * 2.0).grow(0.03).encloses(r):
			bad.append("%s в стене" % name)
		if low + s.y > float(room.high) + 0.03:
			bad.append("%s в потолке" % name)
		if e[0] == "rug":
			continue
		if not (e[3] as Dictionary).get("nail", false):
			if low > 0.02:
				bad.append("%s висит на %.2f" % [name, low])
			if not name.rstrip("0123456789") in ["mantel", "corner", "tray", "forge"]:  # до них дотягиваются через сам огонь
				floor_.append([name, r])
		solid.append([name, r, low, low + s.y])
	for i in solid.size():
		for j in i:
			var a: Array = solid[i]
			var b: Array = solid[j]
			var pair := [str(a[0]).rstrip("0123456789"), str(b[0]).rstrip("0123456789")]
			if pair.has("hearth") and (pair.has("mantel") or pair.has("corner") or pair.has("tray") or pair.has("forge")):
				continue
			var x := (a[1] as Rect2).intersection(b[1])
			var seat: bool = pair.any(func(n: String) -> bool: return n in ["trestle", "joined", "lowtable", "desk", "guardtable"]) and pair.any(func(n: String) -> bool: return n in ["stool", "ladderback", "wallbench", "armchair"])
			if minf(x.size.x, x.size.y) > (0.12 if seat else 0.03) and minf(a[3], b[3]) - maxf(a[2], b[2]) > 0.03:
				bad.append("%s и %s" % [a[0], b[0]])
	# Пройти от двери к каждой вещи.
	var g := Furnish.Grid.new()
	g.nx = roundi(half.x * 2.0 / 0.1)
	g.nz = roundi(half.y * 2.0 / 0.1)
	g.d = Vector2(half.x * 2.0 / g.nx, half.y * 2.0 / g.nz)
	g.a = Vector2(c.x, c.z) - half
	var tall := func(p: Vector2) -> bool:
		return solid.all(func(q: Array) -> bool: return float(q[2]) > 1.75 or not (q[1] as Rect2).grow(0.22).has_point(p)) and Rect2(g.a, half * 2.0).grow(-0.22).has_point(p)
	var door: Vector3 = room.door
	var into := 1.0 if door.z < c.z else -1.0
	var begin := g.cell(Vector2(door.x, door.z + into * 0.55))
	# У лестницы посреди этажа входят не от стены: ищем ближайшую клетку, где можно стать.
	var bd := 1e9
	var first := begin
	for i in g.nx:
		for j in g.nz:
			var e := Vector2(i, j).distance_to(Vector2(begin))
			if e < bd and e < 13.0 and tall.call(g.mid(i + 0.5, j + 0.5)):
				bd = e
				first = Vector2i(i, j)
	begin = first
	var been := {begin: true}
	var line: Array[Vector2i] = [begin]
	while not line.is_empty():
		var u: Vector2i = line.pop_back()
		for o: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var w := u + o
			if not been.has(w) and w.x >= 0 and w.y >= 0 and w.x < g.nx and w.y < g.nz and tall.call(g.mid(w.x + 0.5, w.y + 0.5)):
				been[w] = true
				line.append(w)
	if been.size() < 60:
		bad.append("от двери не ступить")
	for q: Array in floor_:
		# За стол садятся протиснувшись вдоль лавки, к остальному подходят вплотную.
		var by: bool = str(q[0]).rstrip("0123456789") in ["trestle", "joined", "lowtable", "guardtable", "desk", "wallbench", "stool", "ladderback", "armchair"]
		var r := (q[1] as Rect2).grow(0.95 if by else 0.65)
		if not been.keys().any(func(w: Vector2i) -> bool: return r.has_point(g.mid(w.x + 0.5, w.y + 0.5))):
			bad.append("%s не достать" % q[0])
	var has := func(items: Array) -> bool: return list.any(func(e: Array) -> bool: return e[0] in items)
	if room.use == "live":
		if not has.call(["bed", "bedroll"]):
			bad.append("негде спать")
		if not has.call(["table"]):
			bad.append("нет стола")
		if not has.call(["chair", "bench"]):
			bad.append("негде сесть")
		if not has.call(["hearth", "stove"]):
			bad.append("нет огня")
		if not has.call(["shelf"]):
			bad.append("некуда сложить")
	return bad


func _world(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var at: Vector3 = await Y._flat(t)
	at.y += 0.5
	G.build.add("block", Transform3D(Basis.IDENTITY, at - Vector3(0, 0.9, 0)), Vector3(8.0, 1.8, 8.0), {"folk": 1}, true)
	var made := []
	for q: Array in Blueprint.house("log", "thatch", 5.2, 4.2, 2.4, 0, 1):
		var x: Transform3D = Transform3D(Basis.IDENTITY, at) * (q[1] as Transform3D)
		var data: Dictionary = q[3]
		data.folk = 1
		if data.has("fire"):
			Rooms.kindle(q[0], x, data)
		else:
			made.append([G.build.add(q[0], x, q[2], data, true), q[0], data.get("nook", "")])
	await t.put(at + Vector3(0, 0.3, -4.0))
	await t.sec(8.0)
	var gone := made.filter(func(q: Array) -> bool: return not G.build.parts.has(q[0]))
	t.ok(gone.is_empty(), "дом стоит целиком, упало: %s" % [gone])
	var f: Fire = null
	for g: Fire in G.fires.list:
		if g.folk and g.global_position.distance_to(at) < 5.0:
			f = g
	t.ok(f != null and f.fuel > 0.0, "печь стоит и заправлена")
	var bed: Build.Piece = null
	for q: Array in made:
		if q[1] == "bed" and G.build.parts.has(q[0]):
			bed = G.build.parts[q[0]]
	await t.put(at + Vector3(0, 0.3, -1.2))
	await t.sec(1.0)
	t.ok(G.player.global_position.distance_to(at) < 3.0 and G.player.global_position.y > at.y - 0.2, "вошёл и стоит на полу")
	t.ok(bed != null and bed.fix == "bed", "кровать настоящая")
	var w := {}
	for id in G.build.structure.near(at + Vector3(0, 1, 0), 3.5):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("nook"):
			w[p.den] = true
	t.ok(not w.is_empty() and w.keys().all(func(k: Vector3i) -> bool: return G.build._regions[k].get("room") != null), "утварь нарисована: участков %d" % w.size())
	await t.shot("sr_world")
