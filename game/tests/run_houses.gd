extends RefCounted
## Дома каталога. p - чертежи отряда: каждый вид всех размеров стоит и не трещит; w - готовые дома в мире: стоят, игрок ногами входит в
## каждую комнату, поднимается по лестнице и выходит на балкон, потолок не ниже 2,2 м, дверь не ниже 1,95; k - каталог: ключи, наборы
## поселений, старые дома прежние; b - отряд строит дом каталога от разметки до крыши, посреди стройки - запись и загрузка. Имена видов через запятую последним словом - только они.

var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pwk"
	var one: Array = Array(a[4].split(",")) if a.size() > 4 else Houses.BOOK.keys()
	if only.contains("k"):
		_book(t)
	if not (only.contains("p") or only.contains("w") or only.contains("b")):
		return
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.2
	G.sky.time = 3.45
	var c: Vector3 = await field(t)
	await t.put(c + Vector3(0, 0.4, -14))
	G.player.set_physics_process(false)
	if only.contains("p"):
		for id: String in one:
			_plans(t, id, c)
			await t.sec(0.1)
	if only.contains("b"):
		await _squad(t, one[0] if a.size() > 4 else "izba", c)
	if only.contains("w"):
		for i in one.size():
			await _world(t, one[i], i, c)


## Ровное чистое поле в стороне от деревень: дома стоят там одни.
static func field(t: Node) -> Vector3:
	var from := G.player.global_position
	var best := from
	var least := 1e9
	for i in 3000:
		var q := from + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 7.0
		if G.world.height(q.x, q.z) < 2.0 or G.world.water_level(q.x, q.z) > -900.0:
			continue
		var by := 1e9
		for v: Dictionary in G.folk.around(q, 2):
			by = minf(by, G.flat(v.p).distance_to(G.flat(q)))
		if by < 110.0:
			continue
		var bad := 0.0
		var h := G.world.height(q.x, q.z)
		for r: float in [5.0, 10.0]:
			for k in 10:
				bad = maxf(bad, absf(G.world.height(q.x + cos(k * TAU / 10.0) * r, q.z + sin(k * TAU / 10.0) * r) - h) / (r * 0.1))
		if bad < least:
			least = bad
			best = Vector3(q.x, h, q.z)
		if bad < 0.35:
			break
	await t.put(best + Vector3(0, 1.0, 0))
	await t.sec(5.0)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(best) < 26.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.sec(1.0)
	return Vector3(best.x, G.world.top(best.x, best.z), best.z)


## Ключи, наборы поселений и прежние дома.
func _book(t: Node) -> void:
	for id: String in Houses.BOOK:
		var q: Dictionary = Houses.BOOK[id]
		var key := Houses.key_of(id, 2)
		t.ok(Houses.has(key) and Houses.id_of(key) == id and Houses.id_of(Ruins.with(key, 2)) == id and not id in Folk.STYLE, "%s: ключ %s" % [id, key])
		var h := Houses.made(key)
		t.ok((h.rooms as Array).all(func(r: Dictionary) -> bool: return float(r.high) >= 2.2), "%s: потолки %s" % [id, h.rooms.map(func(r: Dictionary) -> float: return snappedf(r.high, 0.01))])
		var doors: Array = (h.out as Array).filter(func(e: Array) -> bool: return e[0] == "door")
		t.ok(not doors.is_empty() and doors.all(func(e: Array) -> bool: return (e[2] as Vector3).y >= 1.95), "%s: дверей %d, все в рост" % [id, doors.size()])
		t.ok((q.front as Array).size() >= int(q.fl) and str(q.front[0]).contains("D"), "%s: дверь на улицу" % id)
	for old: String in ["s0", "s3", "lwood1", "lwood3", "lstone0", "ladobe2", "lstilt1", "ltent0"]:
		t.ok(not Houses.has(old) and Quarter.pieces(old).size() > 5, "%s: прежний дом прежний" % old)
	for style: String in ["wood", "stone", "adobe", "stilt", "tent"]:
		for rank in 4:
			var most := 0
			var same := 0
			for n in 6:
				var v := {"id": "%d,%d" % [n, rank], "style": style}
				var all := Houses.set_of(v, rank)
				most = maxi(most, all.size())
				var was := ""
				for i in 40:
					var k := Houses.pick(v, rank, i, [was])
					same += int(k == was)
					was = k
				t.ok(all.size() >= 2 and all.all(func(k: String) -> bool: return Quarter.size_of(k).x > 2.0), "%s, %s: %s" % [style, Houses.RANK[rank], ", ".join(all)])
			t.ok(most <= 10 and same == 0, "%s, %s: видов до %d, соседи не повторяются (%d)" % [style, Houses.RANK[rank], most, same])


## Чертёж отряда в мире: держится ли.
func _plans(t: Node, id: String, c: Vector3) -> void:
	var k := CabinPlan.kind(id)
	for size: int in [0, 2]:
		for floors in range(int(k.low), int(k.floors) + 1):
			var o := CabinPlan.tidy({"kind": id, "roof": k.roofs[size % (k.roofs as Array).size()], "size": size, "floors": floors, "tone": size + floors})
			var at := Transform3D(Basis.IDENTITY, c + Vector3(0, 0.25, 0))
			var h := CabinPlan.make(o, func(x: float, z: float) -> float: return Cabin.ground(at, x, z))
			var ids := PackedInt32Array()
			var who := {}
			for q: Array in h.parts:
				if not str(q[0]).begins_with("@"):
					var n := G.build.add(q[0], at * (q[1] as Transform3D), q[2], (q[3] as Dictionary).duplicate(), true)
					ids.append(n)
					who[n] = q
			var bad := _firm(ids, who)
			t.ok(bad == "", "%s р%d э%d: деталей %d, мест %d %s" % [id, size, floors, ids.size(), CabinPlan.berths(o), bad])
			_clear(ids)


## Отряд строит дом сам: из запаса, всеми этапами, с записью посреди дела.
func _squad(t: Node, id: String, c: Vector3) -> void:
	var C: RefCounted = load("res://tests/run_cabin.gd").new()
	C.Y = Y
	var s := G.folk.squad
	s.depot = c + Vector3(3, 0, 0)
	C._hire(s, 8, c)
	await t.sec(2.0)
	var o := CabinPlan.tidy({"kind": id, "size": 1, "tone": 1})
	var row: Array = C._site(c, CabinPlan.make(o))
	t.ok(not row.is_empty(), "%s: место есть" % id)
	if row.is_empty():
		return
	s.store = {"log": 400, "plank": 900, "stone": 900, "fiber": 400, "clay": 900}
	s.cabins.lay(o, [row[0].t])
	var h: Dictionary = s.cabins.houses[-1]
	var made := CabinPlan.make(o, func(x: float, z: float) -> float: return Cabin.ground(h.t, x, z), 0)
	s.order({}, "house", true)
	await t.put((h.t as Transform3D) * Vector3(4.5, 1.0, -13.0))
	Engine.time_scale = 6.0
	for i in 40:
		await t.sec(3.0)
		G.sky.time = 3.35
	Engine.time_scale = 1.0
	t.ok(s.cabins.busy(), "%s: посреди стройки осталось %d" % [id, s.cabins.todo.size()])
	var d := s.cabins.save()
	var left: int = d.todo.size()
	s.cabins.restore(d.duplicate(true))
	t.ok(s.cabins.todo.size() == left and s.cabins.houses[-1].o.kind == id, "%s: запись вернула %d деталей" % [id, left])
	await C._raise(t, 1500.0)
	C._whole(t, 0, made.parts)
	await C._enter(t, 0)


static func _firm(ids: PackedInt32Array, who: Dictionary) -> String:
	var v: Dictionary = G.build.structure.solve(ids)
	var bad := {}
	for n: int in v.fall:
		_tell(bad, "падает", who.get(n, []))
	for n: int in v.crack:
		_tell(bad, "трещит", who.get(n, []))
	return "" if bad.is_empty() else str(bad)


static func _tell(bad: Dictionary, how: String, q: Array) -> void:
	if q.is_empty():
		return
	var key := "%s %s/%s" % [how, q[0], q[4] if q.size() > 4 else ""]
	if not bad.has(key):
		bad[key] = [0, (q[1] as Transform3D).origin.snappedf(0.01), (q[2] as Vector3).snappedf(0.01)]
	bad[key][0] += 1


static func _clear(ids: Variant) -> void:
	G.build.lifting = true
	for id: int in ids:
		if G.build.parts.has(id):
			G.build.remove(id)
	G.build.lifting = false
	G.build._dirty.clear()


## Готовый дом с обстановкой: стоит сам, и по нему можно пройти.
func _world(t: Node, id: String, no: int, c: Vector3) -> void:
	var at := Transform3D(Basis.IDENTITY, c + Vector3(0, 0.45, 0))
	var s := Houses.stand(id, at, "", no)
	var ids := PackedInt32Array(s.ids)
	await t.sec(1.5)
	var who := {}
	for n in ids:
		var p: Build.Piece = G.build.parts.get(n)
		if p:
			who[n] = [p.item, at.affine_inverse() * p.xf, p.size, {}]
	var bad := _firm(ids, who)
	t.ok(bad == "", "%s: стоит %d деталей %s" % [id, who.size(), bad])
	var h: Dictionary = s.home
	var x := float((h.rooms[0].door as Vector3).x)
	var edge := -float(h.d) * 0.5 - float(h.fore)
	var out: Array = [h.rooms[0].door + Vector3(0, 0, 0.9), Vector3(x, float(h.lift) + 0.06, edge + 0.3)]
	out.append_array([Vector3(x, float(h.lift), edge), Vector3(x, -0.2, edge - 2.1), Vector3(x, -0.3, edge - 2.9)] if float(h.lift) > 0.0 else [Vector3(x, -0.35, edge - 1.3), Vector3(x, -0.4, edge - 2.0)])
	for i in (h.rooms as Array).size():
		var got: String = await walk(t, at, CabinPlan._indoors(h, i, out))
		var P := G.player
		t.ok(got == "", "%s: вошёл в комнату %d %s" % [id, i, got])
		if got != "":
			continue
		var up := G.ray(P.global_position + Vector3(0, 0.3, 0), P.global_position + Vector3(0, 6.0, 0), G.SOLID)
		var high: float = 9.0 if up.is_empty() else (up.position as Vector3).y - P.global_position.y
		t.ok(high > 2.05, "%s, комната %d: над головой %.2f м" % [id, i, high])
		if i == 0 or (h.rooms[i] as Dictionary).has("inner"):
			continue
		for to: Vector3 in (h.rooms[i] as Dictionary).get("keep", []):
			got = await walk(t, at, PackedVector3Array([to + Vector3(0, 0, -0.75), to + Vector3(0, 0, 0.9)]), false)
			t.ok(got == "", "%s: вышел на балкон из комнаты %d %s" % [id, i, got])
	G.player.set_physics_process(false)
	await t.put(c + Vector3(0, 0.4, -16))
	for f: Fire in G.fires.list.duplicate():
		if f.folk and f.global_position.distance_to(c) < 14.0:
			G.fires.drop(f)
	_clear(ids)
	await t.sec(0.3)


## Пройти игроком по точкам от последней к первой, распахнув двери. Пусто - дошёл.
static func walk(t: Node, x: Transform3D, way: PackedVector3Array, from_start := true) -> String:
	var P := G.player
	P.set_physics_process(true)
	if from_start:
		await t.put(x * way[-1] + Vector3(0, 0.4, 0))
	for id in G.build.structure.near(x.origin + Vector3(0, 3.0, 0), 11.0):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.item == "door" and q.node is Fitted and not q.data.get("open", false):
			(q.node as Fitted).toggle()
	await t.sec(0.6)
	var stuck := ""
	for k in range(way.size() - 1, -1, -1):
		var to := x * way[k]
		var ok: bool = await t.till(func() -> bool:
			var v := (to - P.global_position) * Vector3(1, 0, 1)
			P.energy = 100.0
			P.health = 100.0
			P.pitch = 0.0
			P.yaw = atan2(-v.x, -v.z)
			P.stick = Vector2(0, -0.7)
			return v.length() < 0.30 and absf(to.y - P.global_position.y) < 0.8, 9.0)
		if not ok:
			var by := PackedStringArray()
			for id in G.build.structure.near(P.global_position + Vector3(0, 0.8, 0), 0.8):
				var q: Build.Piece = G.build.parts.get(id)
				if q:
					by.append("%s %s %s" % [q.data.get("nook", q.data.get("trim", q.item)), (x.affine_inverse() * q.xf.origin).snappedf(0.01), q.size.snappedf(0.01)])
			stuck = "точка %d из %d %s, сам %s, рядом %s" % [k, way.size(), way[k].snappedf(0.01), (x.affine_inverse() * P.global_position).snappedf(0.01), "; ".join(by.slice(0, 7))]
			break
	P.stick = Vector2.ZERO
	return stuck
