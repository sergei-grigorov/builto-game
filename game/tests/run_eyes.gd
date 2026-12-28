extends RefCounted
## Обход глазами игрока перед отдачей: кадры, которые смотрит человек. Нужна картинка (xvfb).
## Буквы: p - каждая общественная постройка (снаружи и две внутри), h - дома деревни, где стоят настоящие, b - берег с лодками,
## m - устья пещер (с кромки, из ямы и с другой стороны), w - деревенские мостки, f - удар по жителю пустой рукой, d - темнота в глубине пещеры.
## Вторая половина построек - зерно на двоих: «p0» и «p1».

var T: Node
var P: Player


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.42
	P.health = 1e9
	t.hold("")
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "phb"
	if only.contains("p"):
		await _publics(0 if only.contains("0") else 1 if only.contains("1") else -1)
	if only.contains("h"):
		await _houses()
	if only.contains("b"):
		await _beach()
	if only.contains("m"):
		await _mouths()
	if only.contains("w"):
		await _pier()
	if only.contains("f"):
		await _fist()
	if only.contains("d"):
		await _dark()


## В глубине пещеры темнота закрывает всё раньше, чем кончается загруженная земля, и сгущается постепенно, а не ровной чертой.
func _dark() -> void:
	P.set_physics_process(false)
	P.deep = 12.0
	var land := Terrain.CHUNK * 2.0  # под землёй куски стоят на два вокруг при любой дальности
	for shut: float in [0.9, 1.0]:  # у пещеры есть вход, и наглухо она закрыта редко
		P.closed_in = shut
		await T.till(func() -> bool: return absf(G.sky._cave - shut) < 0.02, 20.0)
		var z: Vector2 = G.sky.haze
		T.ok(z.y < land - 2.0 and z.x > 13.0 and z.x < z.y - 8.0, "в пещере, закрытой на %.1f, темнота от %.0f до %.0f м, земля стоит до %.0f м" % [shut, z.x, z.y, land])
	P.deep = 0.0
	P.closed_in = 0.0
	P.set_physics_process(true)


## Яма, в которую игрок спрыгнул: стенки под самым дёрном со всех сторон.
func _mouths() -> void:
	var W := G.world
	var c := P.global_position
	var got: Array[Vector3] = []
	for r in range(2, 120):
		for i in r * 6:
			var a := TAU * i / (r * 6.0)
			var p := c + Vector3(cos(a), 0, sin(a)) * r * 5.0
			var h := W.height(p.x, p.z)
			if h > 4.0 and h - W.top(p.x, p.z) > 2.2 and got.all(func(q: Vector3) -> bool: return G.flat(q).distance_to(G.flat(p)) > 40.0):
				got.append(Vector3(p.x, h, p.z))
				if got.size() >= 3:
					break
		if got.size() >= 3:
			break
	T.ok(got.size() == 3, "устьев пещер: %d" % got.size())
	for n in got.size():
		var o := got[n]
		await T.put(Vector3(o.x, W.top(o.x, o.z) + 1.0, o.z))
		await T.sec(5.0)
		for i in 4:
			var d := Vector3(cos(i * PI * 0.5), 0, sin(i * PI * 0.5))
			var eye := Vector3(o.x, o.y - 0.7, o.z) - d * 0.8
			await _eye(eye, eye + d * 4.0 + Vector3(0, 0.25, 0), "mouth%d_in%d" % [n, i], 1.5)
		await _eye(o + Vector3(6.5, 2.6, 2.0), o - Vector3(0, 0.6, 0), "mouth%d_out" % n, 1.5)


func _pier() -> void:
	var w := Vector3.INF
	var side := Vector3.ZERO
	for r in range(4, 200):
		for i in 24:
			var d := Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0))
			var p := P.global_position + d * r * 5.0
			var q := p + d * 8.0
			if G.world.water_level(p.x, p.z) < -900.0 and G.world.water_level(q.x, q.z) > -900.0 and G.world.height(q.x, q.z) < G.world.water_level(q.x, q.z) - 1.2 and G.world.height(p.x, p.z) - G.world.water_level(q.x, q.z) < 0.9:
				var e := p
				while G.world.water_level(e.x, e.z) < -900.0:
					e += d * 0.25
				w = Vector3(e.x, G.world.water_level(e.x, e.z), e.z)
				side = d
				break
		if side != Vector3.ZERO:
			break
	T.ok(side != Vector3.ZERO, "берег для мостков нашёлся")
	if side == Vector3.ZERO:
		return
	await T.put(w - side * 8.0 + Vector3(0, 2.0, 0))
	await T.sec(4.0)
	var f := Transform3D(Basis(Vector3.UP, atan2(-side.x, -side.z)), w - side * 2.0)
	var ids: Array[int] = []
	for q: Array in Blueprint.pier(Folk.PIER):
		ids.append(G.build.add(q[0], f * (q[1] as Transform3D), q[2], (q[3] as Dictionary).duplicate(), true))
	await T.sec(6.0)
	var lost := 0
	for id in ids:
		lost += 0 if G.build.parts.has(id) else 1
	T.ok(lost == 0, "мостки стоят: деталей %d, упало %d" % [ids.size(), lost])
	await _eye(f * Vector3(3.4, 1.9, 2.4), f * Vector3(0, 0.3, -4.0), "pier_side", 1.5)
	await _eye(f * Vector3(0.3, 2.2, 1.0), f * Vector3(0, 0.5, -6.0), "pier_on", 1.5)
	await _eye(f * Vector3(4.0, 0.9, -5.0), f * Vector3(0, 0.2, -5.0), "pier_low", 1.5)


## Кнопка удара есть у любого взрослого, и удар доходит.
func _fist() -> void:
	var v: Dictionary = load("res://tests/run_towns.gd").alive(8)
	await T.put(v.p + Vector3(9, 1.0, 12))
	await T.sec(7.0)
	var q: Person = null
	for o: Person in G.folk.people:
		if not o.kid and not o.dead and o.visible:
			q = o
			break
	T.ok(q != null, "житель нашёлся")
	if q == null:
		return
	P.bag.sel = 0
	P.bag.slots[0] = {}
	P.global_position = q.global_position + q.global_basis.z * 1.6 + Vector3(0, 0.2, 0)
	var acts := P.acts
	acts.list.clear()
	acts._o_person(q)
	var hit: Array = acts.list.filter(func(o: Dictionary) -> bool: return o.get("foe", false))
	T.ok(hit.size() == 1, "кнопка удара пустой рукой: %s" % [acts.list.map(func(o: Dictionary) -> String: return o.n)])
	if hit.is_empty():
		return
	var hp := q.hp
	P.global_position = q.global_position + q.global_basis.z * 1.6
	acts._blow(q, false)
	T.ok(q.hp < hp, "удар дошёл: %.0f -> %.0f" % [hp, q.hp])
	await _eye(q.global_position + q.global_basis.z * 2.2 + Vector3(0, 1.6, 0), q.global_position + Vector3(0, 1.2, 0), "fist", 1.0)


func _eye(at: Vector3, to: Vector3, name: String, wait := 0.8) -> void:
	P.set_physics_process(false)
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := (to - at).normalized()
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.y, -1.0, 1.0))
	await T.sec(wait)
	await T.shot("ey_" + name)


func _publics(half: int) -> void:
	var pub: RefCounted = load("res://tests/run_public.gd").new()
	var at: Vector3 = pub._flat(P.global_position)
	await T.put(at + Vector3(0, 1.0, -30.0))
	await T.sec(5.0)
	var n := 0
	var no := -1
	for k: String in Publics.T:
		no += 1
		if half >= 0 and no % 2 != half:
			continue
		var f := Transform3D(Basis.IDENTITY, at)
		var style := "wood" if no % 4 < 2 else "stone"
		var made := Publics.stand(k, f, style)
		await T.sec(5.0)
		var key := Publics.key_of(k, style)
		var size: Vector2 = Publics.size_of(key)
		var r := maxf(size.x, size.y)
		await _eye(at + Vector3(r * 0.55 + 2.5, 2.4, -r * 0.6 - 3.5), at + Vector3(0, float(Publics.T[k].get("tall", 5.0)) * 0.38, 0), k + "_out", 1.2)
		var way: Array = pub._enter(key, f)
		if way.size() == 2:
			var o: Vector3 = way[1] + Vector3(0, 1.65, 0)
			await _eye(o, at + Vector3(size.x * 0.3, 1.1, size.y * 0.35), k + "_in1")
			await _eye(o, at + Vector3(-size.x * 0.4, 0.9, size.y * 0.1), k + "_in2", 0.5)
		n += 1
		G.build.lifting = true
		for i: int in made.ids:
			if G.build.parts.has(i):
				G.build.remove(i)
		G.build.lifting = false
		await T.sec(0.3)
	T.ok(n > 0, "построек снято: %d" % n)


func _houses() -> void:
	var n := 0
	for v: Dictionary in G.folk.around(P.global_position, 2).slice(0, 3):
		Ages.hurry(v)
		P.set_physics_process(true)
		await T.stand(T.ground(v.p.x + 5.0, v.p.z + 5.0) + Vector3(0, 0.6, 0))
		await T.till(func() -> bool: return G.folk.quarter.towns.has(v.id) and (G.folk.quarter.towns[v.id].real as Dictionary).values().any(func(r: Dictionary) -> bool: return r.done), 60.0)
		await T.sec(6.0)
		if not G.folk.quarter.towns.has(v.id):
			continue
		var real: Dictionary = G.folk.quarter.towns[v.id].real
		var here := 0
		for i: int in real.keys():
			if here >= 7 or not real.has(i) or not real[i].done:
				continue
			var mid := Vector3.ZERO
			var all := 0
			var door := Vector3.INF
			for id: int in real[i].ids:
				var p: Build.Piece = G.build.parts.get(id)
				if p:
					mid += p.xf.origin
					all += 1
					if p.item == "door" and (door == Vector3.INF or p.xf.origin.y < door.y):
						door = p.xf.origin
			if all < 20 or door == Vector3.INF:
				continue
			mid /= all
			var into := Vector3(mid.x - door.x, 0, mid.z - door.z).normalized()
			var side := into.cross(Vector3.UP)
			var name := "h%d_%d" % [n, here]
			await _eye(door - into * 5.5 + side * 3.5 + Vector3(0, 1.0, 0), mid, name + "_out", 1.2)
			await _eye(mid + into * 8.5 - side * 3.0 + Vector3(0, 0.6, 0), mid, name + "_back")
			await _eye(door + into * 0.9 + Vector3(0, 0.7, 0), door + into * 4.0 + side * 1.5 - Vector3(0, 0.3, 0), name + "_in1", 5.0)
			await _eye(door + into * 0.9 + Vector3(0, 0.7, 0), door + into * 3.0 - side * 2.5 - Vector3(0, 0.3, 0), name + "_in2", 0.5)
			here += 1
		n += 1
	T.ok(n > 0, "деревень снято: %d" % n)


func _beach() -> void:
	var n := 0
	for p: Build.Piece in G.build.parts.values():
		if n >= 4 or p.data.get("form", "") != "keel":
			continue
		var o := p.xf.origin
		await _eye(o + p.xf.basis.z.normalized() * 4.0 + Vector3(0, 2.0, 0) + p.xf.basis.x.normalized() * 2.5, o, "boat%d" % n, 1.2)
		n += 1
	print("    лодок и судов рядом: ", n)
