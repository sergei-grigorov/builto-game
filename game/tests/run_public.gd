extends RefCounted
## Общественные постройки: каждая стоит сама, детали не висят, двери и потолки в рост, до рабочего места доходишь ногами,
## дальняя модель собирается и не тяжелее нужного. Арг: s, w, a, t - стиль (камень, сруб, мазанка, солома), k<вид> - одна.


const STYLES: Dictionary = {"s": "stone", "w": "wood", "a": "adobe", "t": "thatch"}


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var arg: String = a[3] if a.size() > 3 else "s"
	var style: String = STYLES.get(arg.substr(0, 1), "stone")
	var only := arg.get_slice("=", 1) if arg.contains("=") else ""
	var names: Array = Publics.T.keys().filter(func(k: String) -> bool: return only == "" or k == only)
	var at := _flat(G.player.global_position)
	await t.put(at + Vector3(0, 1.0, -30.0))
	await t.sec(4.0)
	for k: String in names:
		await _one(t, k, style, at)
	for wood: bool in [true, false]:
		await _bridge(t, at, "wood" if wood else "stone")


## Середина самого ровного места поблизости; площадку поднимаем над землёй цоколем.
func _flat(p: Vector3) -> Vector3:
	var best := p
	var bs := 1e9
	for i in 60:
		var c := p + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (8.0 + i * 2.5)
		var lo := 1e9
		var hi := -1e9
		for x: float in [-14.0, 0.0, 14.0]:
			for z: float in [-14.0, 0.0, 14.0]:
				var h := G.world.height(c.x + x, c.z + z)
				if G.world.water_level(c.x + x, c.z + z) > h - 0.3:
					hi = 1e6
				lo = minf(lo, h)
				hi = maxf(hi, h)
		if hi - lo < bs:
			bs = hi - lo
			best = Vector3(c.x, hi + 0.1, c.z)
	return best


## Треугольники всей модели: у крупной несколько поверхностей и общие вершины, по вершинам первой их не сосчитать.
static func _tris(m: Mesh) -> int:
	var sum := 0
	for i in m.get_surface_count():
		var a := m.surface_get_arrays(i)
		sum += ((a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return sum


func _one(t: Node, k: String, style: String, at: Vector3) -> void:
	var f := Transform3D(Basis.IDENTITY, at)
	var key := Publics.key_of(k, style)
	var made := Publics.stand(k, f, style)
	await t.sec(0.6)
	var ids := PackedInt32Array(made.ids)
	var r: Dictionary = G.build.structure.solve(ids)
	var bad := []
	for i: int in Array(r.fall) + Array(r.crack):
		var p: Build.Piece = G.build.parts.get(i)
		if p and bad.size() < 6:
			bad.append("%s%s %s %s" % ["!" if i in r.crack else "", p.item, (f.affine_inverse() * p.xf.origin).snappedf(0.1), p.size.snappedf(0.1)])
	t.ok(r.fall.size() + r.crack.size() == 0, "%s: стоит, деталей %d, упало бы %d, треснуло %d %s" % [key, ids.size(), r.fall.size(), r.crack.size(), bad])
	# Двери не ниже 1,95 м; над каждым рабочим местом - не меньше 2,2 м.
	for q: Array in Publics.pieces(key):
		if q[0] == "door" and (q[2] as Vector3).x > 0.85 and (q[2] as Vector3).y < 1.95:
			t.ok(false, "%s: дверь %.2f м" % [key, (q[2] as Vector3).y])
	await t.sec(0.4)
	for s: Dictionary in Publics.spots(key):
		var o: Vector3 = f * (s.at as Vector3) + Vector3(0, 0.25, 0)
		var up := G.ray(o, o + Vector3(0, 2.4, 0), G.LAYER_BUILD)
		var h := 9.0 if up.is_empty() else (up.position as Vector3).y - o.y + 0.25
		t.ok(h > 2.15, "%s: над местом «%s» %.2f м %s" % [key, s.do, h, "" if up.is_empty() else ""])
	var way := _enter(key, f)
	if not way.is_empty():
		await _walk(t, key, way)
		if Publics.kind(key) == "windmill_post":
			await _askew(t, key, f)
	# Издали: одна сетка на постройку.
	var list := Publics.pieces(key)
	for i in 40:
		if Quarter._ready_for(list):
			break
		await t.sec(0.05)
	var far := Publics.shell(list)
	var bare := Publics.shell(list, true)
	var n := _tris(far)
	var m := _tris(bare)
	t.ok(n < 12000 and m < 6000 and m < n, "%s: издали треугольников %d, совсем вдали %d" % [key, n, m])
	G.build.lifting = true
	for i: int in ids:
		if G.build.parts.has(i):
			G.build.remove(i)
	G.build.lifting = false
	await t.sec(0.2)


## Путь ногами: от улицы через вход фасада до рабочего места. Пусто - входить некуда.
func _enter(key: String, f: Transform3D) -> Array:
	var s := Publics.size_of(key)
	var spot: Array = Publics.spots(key)
	if spot.is_empty():
		return []
	# Где двери в фасаде нет: столбовка входит по лестнице сзади, в рядах и на канатном дворе идут между столбами.
	var by: Array = {"windmill_post": [Vector3(0, 0, 7.0), Vector3(0, 2.9, 1.0)], "market_hall": [Vector3(1.6, 0, -6.0), Vector3(1.6, 0, -3.0)], "ropewalk": [Vector3(14.0, 0, -4.5), Vector3(14.0, 0, -1.3)]}.get(Publics.kind(key), [])
	if not by.is_empty():
		return [f * (by[0] as Vector3), f * (by[1] as Vector3)]
	var door := Vector3.INF
	for q: Array in Publics.pieces(key):
		var o := (q[1] as Transform3D).origin
		if q[0] == "door" and o.y - (q[2] as Vector3).y * 0.5 < 0.9 and o.z < -s.y * 0.1 and (door == Vector3.INF or o.z < door.z - 0.5):
			door = o
	if door == Vector3.INF:
		door = Vector3(0, 0, -s.y * 0.5)
	return [f * Vector3(door.x, 0.0, -s.y * 0.5 - 2.0), f * Vector3(door.x, 0.0, door.z + 1.2)]


## Игрок идёт сам, двери по пути открывает.
func _walk(t: Node, key: String, way: Array) -> void:
	var P := G.player
	for id: int in G.build.structure.near(way[1], 4.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.item == "door" and not p.data.get("open", false):
			Doorway.swing(id, true)
	P.health = 100.0
	await t.put((way[0] as Vector3) + Vector3(0, 0.6, 0))
	await t.sec(0.5)
	var from := P.global_position
	var done := false
	for i in 70:
		var d := G.flat((way[1] as Vector3) - P.global_position)
		if d.length() < 0.6:
			done = true
			break
		P.yaw = atan2(-d.x, -d.y)
		P.stick = Vector2(0, -1)
		await t.sec(0.1)
	P.stick = Vector2.ZERO
	if not done:
		var me := P.global_position
		print("    стоит ", (me - (way[1] as Vector3)).snappedf(0.01))
		for id: int in G.build.structure.near(me + Vector3(0, 0.9, 0), 1.3):
			var p: Build.Piece = G.build.parts.get(id)
			if p:
				print("      рядом ", p.item, " ", (p.xf.origin - me).snappedf(0.01), " ", p.size.snappedf(0.01), " ", p.data.get("open", ""))
	t.ok(done, "%s: вошёл ногами, не дошёл %.1f м" % [key, G.flat((way[1] as Vector3) - P.global_position).length()])


## К лестнице мельницы подходят и сбоку, и наискось: плечо упирается в перила, но наверх поднимаются с первого раза.
func _askew(t: Node, key: String, f: Transform3D) -> void:
	var P := G.player
	for from: Vector3 in [Vector3(0.4, 0, 7.0), Vector3(-0.5, 0, 7.0), Vector3(1.6, 0, 6.6), Vector3(-1.6, 0, 6.6), Vector3(2.4, 0, 5.6)]:
		await t.put(f * from + Vector3(0, 0.6, 0))
		await t.sec(0.5)
		var aim := f * Vector3(0.0, 0.0, 4.6)
		P.yaw = atan2(-(aim - P.global_position).x, -(aim - P.global_position).z)
		var low := P.global_position.y
		var took := 0.0
		# Игрок держит стик вперёд и смотрит на лестницу; на ступенях поворачивается к двери.
		while took < 6.0 and P.global_position.y < low + 2.2:
			if P.global_position.y > low + 0.5:
				var d := f * Vector3(0, 0, 1.0) - P.global_position
				P.yaw = atan2(-d.x, -d.z)
			P.stick = Vector2(0, -1)
			await t.sec(0.1)
			took += 0.1
		P.stick = Vector2.ZERO
		t.ok(P.global_position.y >= low + 2.2, "%s: на лестницу от %s поднялся на %.1f м за %.1f с, стоит %s" % [key, from, P.global_position.y - low, took, (f.affine_inverse() * P.global_position).snappedf(0.01)])


func _bridge(t: Node, at: Vector3, style: String) -> void:
	var ids := PackedInt32Array()
	for q: Array in Publics.bridge(14.0, 2.0, style):
		ids.append(G.build.add(q[0], Transform3D(Basis.IDENTITY, at + Vector3(0, 2.0, 0)) * (q[1] as Transform3D), q[2], (q[3] as Dictionary).merged({"folk": 1}), true))
	await t.sec(0.3)
	var r: Dictionary = G.build.structure.solve(ids)
	t.ok(r.fall.size() + r.crack.size() == 0, "мост %s: деталей %d, упало бы %d, треснуло %d" % [style, ids.size(), r.fall.size(), r.crack.size()])
	G.build.lifting = true
	for i: int in ids:
		if G.build.parts.has(i):
			G.build.remove(i)
	G.build.lifting = false
