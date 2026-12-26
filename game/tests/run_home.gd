extends RefCounted
## Дом под топором: шов через стену, крыша без балок, пол по доске, обшивка от угла до угла, контур на зарубках.

var o: Vector3


func _house(t: Node, at: Vector3) -> void:
	o = at
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(o) < 13.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	for x: float in [-3.0, 0.0, 3.0]:
		for z: float in [-3.0, 0.0, 3.0]:
			o.y = maxf(o.y, G.world.top(o.x + x, o.z + z))
	await t.sec(1.0)
	G.build.add("block", Transform3D(Basis.IDENTITY, o + Vector3(0, -0.6, 0)), Vector3(5.9, 1.2, 5.4), {}, true)
	for q: Array in Blueprint.house("log", "thatch", 4.6, 4.2, 2.4, 0):
		if (q[3] as Dictionary).has("room"):
			continue  # проверяем стены и пол, а не обстановку
		q[3].folk = 1
		G.build.add(q[0], Transform3D(Basis.IDENTITY, o) * q[1], q[2], q[3], true)
	await t.sec(1.0)


func _count(f: Callable) -> int:
	var n := 0
	for p: Build.Piece in G.build.parts.values():
		n += 1 if f.call(p) else 0
	return n


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.opt.ink = true
	Options.apply()
	var P := G.player
	var home := P.global_position
	await _house(t, home + Vector3(9, 0, 3))
	var all := G.build.parts.size()
	# Толчок расчёту: всё, что построено правильно, стоит.
	var kept := {}
	for id: int in G.build.parts:
		G.build._dirty[id] = true
		var p: Build.Piece = G.build.parts[id]
		kept[id] = "%s %s %s от дома %s, лот %s" % [p.item, p.size.snappedf(0.01), str(p.data).left(120), (p.xf.origin - o).snappedf(0.1), p.data.get("lot", "")]
	await t.sec(2.5)
	for id: int in kept:
		if not G.build.parts.has(id):
			print("    упало ", kept[id])
	t.ok(G.build.parts.size() == all, "целый дом стоит сам: %d из %d" % [G.build.parts.size(), all])
	# Пол снимаем по одной доске.
	await t.put(o + Vector3(0, 0.1, 0.6))
	t.hold("")
	await t.aim(o + Vector3(0.3, 0.06, -0.4))
	print("    ", t.names())
	var n0 := P.bag.count("plank")
	var floor_n := _count(func(p: Build.Piece) -> bool: return p.item == "plank" and absf(p.xf.origin.y - o.y - 0.03) < 0.02)
	await t.do("Снять")
	await t.sec(1.5)
	var floor_m := _count(func(p: Build.Piece) -> bool: return p.item == "plank" and absf(p.xf.origin.y - o.y - 0.03) < 0.02)
	t.ok(floor_n > 6 and floor_m == floor_n and P.bag.count("plank") == n0 + 1, "сняли одну доску пола: настилов %d, стало досок %d, в рюкзаке +%d" % [floor_n, floor_m, P.bag.count("plank") - n0])
	# Обшивка: доска длиннее остатка - режется по углу.
	t.hold("plank", 12)
	t.give("wedge", 20)
	await t.sec(0.5)
	await t.put(o + Vector3(0, 0.1, 0.2))
	for y: float in [0.75, 1.05]:
		for x: float in [-1.9, 1.9, 0.0]:
			t.hold("plank", 3)
			await t.sec(0.3)
			await t.aim(o + Vector3(x, y, 1.98))
			for i in 4:
				if not P.acts._plan.is_empty() and absf((P.acts._plan.xf.basis.x as Vector3).x) > 0.9:
					break
				await t.do("Повернуть")
				await t.sec(0.1)
			await t.sec(0.2)
			await t.do("Строить")
	var lo := 9.0
	var hi := -9.0
	var sum := 0.0
	var rows := {}
	for p: Build.Piece in G.build.parts.values():
		if p.item == "plank" and p.data.has("pegs"):
			lo = minf(lo, p.xf.origin.x - o.x - p.size.x * 0.5)
			hi = maxf(hi, p.xf.origin.x - o.x + p.size.x * 0.5)
			sum += p.size.x
			rows[roundi((p.xf.origin.y - o.y) * 10.0)] = true
	t.ok(lo < -2.08 and hi > 2.08 and lo > -2.25 and hi < 2.25, "обшивка от угла до угла: %.2f..%.2f, досок на %.2f м в %d рядах" % [lo, hi, sum, rows.size()])
	await t.put(o + Vector3(0, 0.1, -1.2))
	await t.aim(o + Vector3(0, 0.9, 2.0))
	await t.shot("h_boards")
	await t.sec(3.0)
	var hung := _count(func(p: Build.Piece) -> bool: return p.item == "plank" and p.data.has("pegs"))
	t.ok(hung >= 4, "доски не отпали: %d" % hung)
	# Крыша без балок.
	var roof := _count(func(p: Build.Piece) -> bool: return p.item == "thatch")
	for p: Build.Piece in G.build.parts.values():
		if p.item == "beam" and p.xf.origin.y > o.y + 2.3:
			G.build.remove(p.id)
	await t.sec(1.2)
	await t.shot("h_roof")
	await t.sec(2.0)
	var left := _count(func(p: Build.Piece) -> bool: return p.item == "thatch")
	t.ok(left < roof and left > 0, "без балок упала часть крыши: было %d, осталось %d" % [roof, left])
	# Шов: рубим брёвна одно над другим.
	await _house(t, home + Vector3(-12, 0, -6))
	await t.put(o + Vector3(0.4, 0.2, 5.0))
	t.hold("axe_iron")
	var cut := 0
	for y: float in [0.9, 1.2, 1.5, 1.8, 2.1]:
		var best: Build.Piece = null
		for p: Build.Piece in G.build.parts.values():
			if p.item == "log" and absf(p.xf.origin.z - o.z - 2.1) < 0.1 and p.size.x > 3.0 and (best == null or absf(p.xf.origin.y - o.y - y) < absf(best.xf.origin.y - o.y - y)):
				best = p
		if best == null:
			break
		G.build.cut(best, best.xf.origin + Vector3(0.3, 0, 0))
		cut += 1
		await t.sec(0.3)
		if cut == 2:
			await t.aim(o + Vector3(0.3, 1.1, 2.1))
			await t.shot("h_cut")
			var tip := o + Vector3(0.05, best.xf.origin.y - o.y, 2.1)
			await t.aim(tip + Vector3(-0.1, 0, 0.1))
			print("    ", t.names())
			await t.do("Подровнять торец")
			await t.sec(0.3)
			await t.shot("h_trim")
			var blunt := _count(func(p: Build.Piece) -> bool: return p.data.has("sev") and not p.data.has("tips"))
			t.ok(blunt == 1, "остриё срезано: %d" % blunt)
		if not G.build._doom.is_empty():
			break
	t.ok(cut in [3, 4] and G.build._doom.size() > 10, "стена раскрылась по шву после %d брёвен: обречено %d" % [cut, G.build._doom.size()])
	await t.sec(3.0)
	await t.shot("h_seam")
