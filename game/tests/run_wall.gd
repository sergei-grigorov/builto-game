extends RefCounted
## Стена сруба: зарубка клином, острые концы, обрубок выпадает, вырубил больше половины ряда - дом валится.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	var o := P.global_position + Vector3(9, 0, 3)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(o) < 13.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	o.y = 0.0
	for x: float in [-3.0, 0.0, 3.0]:
		for z: float in [-3.0, 0.0, 3.0]:
			o.y = maxf(o.y, G.world.top(o.x + x, o.z + z))
	await t.sec(1.0)
	G.build.add("block", Transform3D(Basis.IDENTITY, o + Vector3(0, -0.6, 0)), Vector3(5.9, 1.2, 5.4), {}, true)
	for q: Array in Blueprint.house("log", "thatch", 4.6, 4.2, 2.4, 0):
		if (q[3] as Dictionary).has("room"):
			continue  # проверяем стены и пол, а не обстановку
		G.build.add(q[0], Transform3D(Basis.IDENTITY, o) * q[1], q[2], q[3], true)
	await t.sec(1.0)
	# Рядом может стоять целая деревня: считаем только свой дом.
	var home := func() -> Array: return G.build.parts.values().filter(func(q: Build.Piece) -> bool: return q.folk == 0 and G.flat(q.xf.origin - o).length() < 6.0)
	var n0: int = home.call().size()
	# Задняя стена без проёмов: рубим второй ряд снизу.
	var wall: Array[Build.Piece] = []
	for p: Build.Piece in G.build.parts.values():
		if p.item == "log" and absf(p.xf.origin.z - o.z - 2.1) < 0.1 and p.size.x > 3.0:
			wall.append(p)
	wall.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.y < b.xf.origin.y)
	print("    в стене рядов ", wall.size(), " деталей в доме ", n0)
	var w := wall[2]
	var a := w.xf.origin + Vector3(-0.9, 0, 0.16)
	await t.put(Vector3(a.x + 0.4, G.world.top(a.x, a.z + 1.7) + 0.1, a.z + 1.7))
	t.hold("axe_iron")
	await t.aim(a)
	print("    ", t.names())
	await t.do("Прорубить", 3)
	t.ok(w.data.has("cuts") and G.build.parts.has(w.id), "зарубка есть, бревно цело: %.2f" % float(w.data.cuts[0][1]))
	await t.sec(0.2)
	await t.shot("w_notch")
	for i in 8:
		if not G.build.parts.has(w.id):
			break
		await t.do("Прорубить")
	t.ok(not G.build.parts.has(w.id), "бревно перерублено")
	t.ok(home.call().size() > n0 - 3 and G.build._doom.is_empty(), "от одного разруба стена стоит")
	await t.sec(0.3)
	await t.shot("w_cut")
	# Второй разруб рядом: обрубок выпадает.
	var loose := G.loose.get_child_count()
	var right := _at(a + Vector3(0.42, 0, -0.16))
	t.ok(right != null, "правая половина на месте")
	if right:
		await t.aim(a + Vector3(0.42, 0, 0))
		for i in 12:
			if not G.build.parts.has(right.id):
				break
			await t.do("Прорубить")
	await t.sec(0.6)
	t.ok(G.loose.get_child_count() > loose, "узкий кусок выпал")
	await t.shot("w_gap")
	# Вырубаем дальше тот же ряд.
	await t.put(o + Vector3(1.5, 0.2, 6.5))
	await t.aim(o + Vector3(0, 1.2, 2.0))
	var steps := 0
	while steps < 9:
		var q := _at(Vector3(w.xf.origin.x - 1.2 + (steps + 1) * 0.45, w.xf.origin.y, w.xf.origin.z))
		steps += 1
		if q:
			G.build.cut(q, Vector3(w.xf.origin.x - 1.2 + steps * 0.45, w.xf.origin.y, w.xf.origin.z))
			await t.sec(0.2)
		if not G.build._doom.is_empty():
			print("    повело после разрубов: ", steps)
			break
	t.ok(G.build._doom.size() > 10, "вырубил больше половины ряда - стену повело: обречено %d" % G.build._doom.size())
	await t.sec(1.2)
	await t.shot("w_fall")
	await t.sec(4.0)
	await t.shot("w_ruin")
	print("    от дома осталось ", home.call().size(), " из ", n0)
	var solid: int = home.call().filter(func(q: Build.Piece) -> bool: return q.fix == "" and q.size.x > 0.5).size()
	t.ok(solid < n0 * 0.6, "дом развалился: стен и крыши осталось %d" % solid)
	# Бревно на земле: зарубка и острые половины.
	var at: Vector3 = t.ground(o.x - 9.0, o.z)
	var b := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, at + Vector3(0, 0.3, 0)), Vector3.ZERO)
	await t.put(at + Vector3(0.3, 0.2, 1.9))
	await t.sec(1.0)
	await t.aim(b.global_position)
	await t.do("Перерубить", 2)
	await t.shot("w_log1")
	await t.do("Перерубить", 5)
	await t.sec(1.2)
	await t.shot("w_log2")


func _at(p: Vector3) -> Build.Piece:
	for q: Build.Piece in G.build.parts.values():
		if q.item == "log" and absf((q.xf.affine_inverse() * p).x) < q.size.x * 0.5 and G.flat(q.xf.origin - p).length() < 3.0 and absf(q.xf.origin.y - p.y) < 0.05 and absf((q.xf.affine_inverse() * p).z) < 0.2:
			return q
	return null
