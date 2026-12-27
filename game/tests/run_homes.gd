extends RefCounted
## Жильё растёт с деревней: барак, этажи, особняк, сарай, погреб. Всё должно стоять само.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var F := G.folk
	var v: Dictionary = {}
	v = load("res://tests/run_towns.gd").roomy(3)
	await t.put(v.p + Vector3(40, 1, 0))
	await t.sec(7.0)
	v.pop = 14
	(v.queue as Array).clear()
	F.era = {"brick": true, "iron": true, "tiles": true}
	for k: String in ["jail", "stone2", "stone3", "store", "barrack", "tall", "tower3", "manor", "barn", "cellar", "loft"]:
		v.erase("next")
		_spare(t)
		if k != "loft" and not load("res://tests/run_towns.gd").places(v, 1):
			v = load("res://tests/run_towns.gd").roomy(3)  # здесь уже всё занято
			await t.put(v.p + Vector3(40, 1, 0))
			await t.sec(7.0)
			(v.queue as Array).clear()
		if k == "loft" and F._old_house(v, "loft") < 0:
			print("    надстраивать нечего: во дворах дома из каталога")
			continue
		var was: int = F.homes(v)
		var n0: int = G.build.parts.size()
		_start(F, v, k)
		var made: int = (v.queue as Array).size()
		F._finish(v)
		var at := G.vec(v.plots[-1])
		await t.put(at + Vector3(14, 1.0, 0))
		await t.sec(9.0)
		var stands := 0
		for id in G.build.structure.near(at + Vector3(0, 2, 0), 9.0):
			if G.build.parts.has(id) and (G.build.parts[id] as Build.Piece).folk > 0:
				stands += 1
		t.ok(made > 5 and stands > made * 0.93, "%s: деталей %d, стоит %d, семей %d -> %d" % [k, made, stands, was, F.homes(v)])
		var yaw := atan2(at.x - v.p.x, at.z - v.p.z)
		var out := Basis(Vector3.UP, yaw) * Vector3(4.5, 5.0, -11.0)
		await Y._look(t, at + Vector3(0, 2.6, 0), out, "ho_" + k)
		_spare(t)
		if k in ["tall", "tower3"]:
			var up: float = await climb(t, Transform3D(Basis(Vector3.UP, yaw), at), 6.0, 4.6, Blueprint.storey(F._mat(v, k), F._tall(v, k)), 3 if k == "tower3" else 2)
			t.ok(up > 0.9, "%s: по лестницам поднялся на %.0f%% высоты" % [k, up * 100.0])
	# Порт у прибрежной деревни.
	var w: Dictionary = {}
	for q in F.around(v.p, 9):
		if w.is_empty() and F._shore(q) and Harbor.water(q, 14.0) > 1.2 and not Port.scout(F._port_job(q)).is_empty():  # порт бывает только у большой воды
			w = q
	Ages.hurry(w)
	await t.put(w.p + Vector3(5, 1.0, 5))
	await t.sec(7.0)
	(w.queue as Array).clear()
	w.city = true
	_start(F, w, "port")
	var made: Array = (w.queue as Array).map(func(q: Array) -> Vector3: return (q[1] as Transform3D).origin)
	F._finish(w)
	await t.put(G.vec(w.plots[-1]) + Vector3(0, 1.5, 0))
	await t.sec(8.0)
	var up := 0
	for p: Vector3 in made:
		for id in G.build.structure.near(p, 0.35):
			if G.build.parts.has(id):
				up += 1
				break
	t.ok(made.size() > 60 and up > made.size() * 0.93, "порт: деталей %d, стоит %d" % [made.size(), up])
	var s: Array = w.shore
	var c := G.vec(w.site)
	await Y._look(t, c + Vector3(cos(s[2]), 0, sin(s[2])) * 5.0, Vector3(cos(s[2]), 0.45, sin(s[2])) * 20.0, "ho_port")
	print("    жильё: ", F.dwellings(v).size(), " мест")


## Пройти ногами с земли на верхнюю галерею: перила не мешают и вторая лестница не бьёт по голове. Доля пройденной высоты.
static func climb(t: Node, f: Transform3D, w: float, d: float, step: float, floors: int) -> float:
	var P := G.player
	var z1 := -d * 0.5 - 1.46
	var mid := z1 - 0.65
	var top := w * 0.5 - 0.95
	var foot := top - step * 0.98
	var way: Array[Vector2] = [Vector2(foot - 0.7, mid)]
	for i in floors - 1:
		if i > 0:
			way.append_array([Vector2(top + 0.35, z1 + 0.6), Vector2(foot - 0.5, z1 + 0.6), Vector2(foot - 0.5, mid)])
		way.append(Vector2(top + 0.35, mid))
	way.append(Vector2(top + 0.35, z1 + 0.6))
	var a := f * Vector3(foot - 2.2, 0, mid)
	await t.put(Vector3(a.x, G.world.top(a.x, a.z) + 0.3, a.z))
	P.set_physics_process(true)
	var low := P.global_position.y
	var trace := PackedStringArray()
	for q in way:
		var to := f * Vector3(q.x, 0, q.y)
		for i in 160:
			var go := G.flat(to - P.global_position)
			if go.length() < 0.22:
				break
			P.yaw = atan2(-go.x, -go.y)
			P.stick = Vector2(0, -0.6)
			await t.sec(0.1)
		var p := f.affine_inverse() * P.global_position
		var h := G.ray(P.global_position + Vector3(0, 0.3, 0), P.global_position + Vector3(0, 0.3, 0) + ((to - P.global_position) * Vector3(1, 0, 1)).normalized() * 0.9, G.SOLID, [P.get_rid()]) if G.flat(to - P.global_position).length() > 0.22 else {}
		var by: Build.Piece = G.build.piece_at(h.collider, h.shape) if not h.is_empty() and (h.collider as CollisionObject3D).collision_layer & G.LAYER_BUILD else null
		trace.append("(%.1f, %.1f) на %.2f%s" % [p.x, p.z, p.y, "" if h.is_empty() else " упёрся: %s %s" % [by.item if by else "земля или дерево", by.size.snappedf(0.01) if by else ""]])
	P.stick = Vector2.ZERO
	await t.sec(0.3)
	if (P.global_position.y - low) / ((floors - 1) * step) < 0.9:
		print("    игрок: жив %s, управляют %s, шагает %s, отдых «%s», экран %s, руки заняты %s, сидит в %s" % [not P.dead, P.active, P.is_physics_processing(), P.rest, G.hud.screen, P.hands.busy, P.vehicle])
		print("    дорога по лестнице, низ её в %.1f, земля под ним на %.2f: %s" % [foot, G.world.top((f * Vector3(foot, 0, mid)).x, (f * Vector3(foot, 0, mid)).z) - f.origin.y, " | ".join(trace)])
	return (P.global_position.y - low) / ((floors - 1) * step)


## Меряем дома, а не выживание: погибший у лестницы игрок на неё не взойдёт. Хищников уводим, а погиб всё же - говорим и поднимаем.
func _spare(t: Node) -> void:
	var P := G.player
	for c: Creature in G.fauna.list.filter(func(b: Creature) -> bool: return Defend.wild(b)):
		G.fauna.list.erase(c)
		c.queue_free()
	if P.dead:
		var said := PackedStringArray()
		for n: Node in (G.hud.screen as Node).find_children("*", "Label", true, false) if is_instance_valid(G.hud.screen) else []:
			said.append((n as Label).text)
		print("    игрок погиб по дороге: ", " / ".join(said))
		P.respawn()
		G.hud.close()
	P.health = 100.0
	P.food = 90.0
	P.thirst = 90.0
	P.fresh = 90.0


func _start(F: Node, v: Dictionary, k: String) -> void:
	# Заставляем строить именно это.
	var was: Array = v.done.duplicate()
	var p: Array = v.plots.duplicate()
	F.force = k
	F._start_next(v)
	F.force = ""
	if v.done.size() == was.size():
		print("не начали ", k, " ", p.size())
