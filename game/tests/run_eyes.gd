extends RefCounted
## Обход глазами игрока перед отдачей: кадры, которые смотрит человек. Нужна картинка (xvfb).
## Буквы: p - каждая общественная постройка (снаружи и две внутри), h - дома деревни, где стоят настоящие, b - берег с лодками.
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
