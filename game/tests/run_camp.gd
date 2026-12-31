extends RefCounted
## Из куч: козелки и шалаш, печь с трубой и в проёме, колодец над ямой.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "cow"
	var home: Vector3 = await Y._flat(t)
	for c in G.fauna.list.duplicate():
		c.queue_free()
	G.fauna.list.clear()
	G.fauna._t = 1e9  # игрок стоит смирно у печи: случайный медведь его задирал
	if only.contains("c"):
		await _shelter(t, Y, home)
	if only.contains("o"):
		await _ovens(t, Y, home + Vector3(7, 0, 0) if only.contains("c") else home)
	if only.contains("w"):
		await _well(t, Y, home + Vector3(-6, 0, 2))


func _pile(id: String, n: int, at: Vector3, r := 0.5) -> void:
	for i in n:
		var p := at + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * r * sqrt((i + 0.5) / n)
		p.y = G.world.top(p.x, p.z) + 0.25 + 0.12 * (i % 4)
		G.loose.spawn({"id": id, "n": 1}, Transform3D(Basis(Vector3.UP, i * 0.7), p), Vector3.ZERO)


## Только то, что стоит здесь: палки и ветки бывают и в деревенских сушилках.
static func _ours(y: RefCounted, o: Vector3, id: String) -> Array:
	return y._find(id).filter(func(p: Build.Piece) -> bool: return G.flat(p.xf.origin - o).length() < 9.0)


func _loose(id: String) -> LooseItem:
	for q: Node in G.loose.get_children():
		if q is LooseItem and (q as LooseItem).st.id == id and not q.is_queued_for_deletion():
			return q
	return null


## Куда смотреть, чтобы увидеть именно эту деталь: у козел между ног пусто.
func _part(p: Build.Piece, eye: Vector3) -> Vector3:
	for i in 200:
		var q := p.xf * (Vector3(sin(i * 1.7), sin(i * 2.9), sin(i * 4.3)) * 0.5 * p.size)
		var h := G.player.acts.see(eye, (q - eye).normalized())
		if not h.is_empty() and h.has("collider") and G.build.piece_at(h.collider, h.shape) == p:
			return h.position
	return p.xf.origin


## Залезть можно с чем угодно в руке, лишь бы не с бревном на плече; вход - на большой кнопке, рубка и «Снять» за ним.
func _enter(t: Node, Y: RefCounted, o: Vector3) -> void:
	var P := G.player
	var keep := P.bag.slots.duplicate(true)
	var bad := PackedStringArray()
	var last := ""
	for id: String in ["", "axe_stone", "axe_iron", "knife_stone", "hammer_stone", "shovel_stone", "pick_stone", "saw_iron", "hoe_stone", "spear_stone", "sickle_stone", "bow", "torch", "bucket", "rope", "map", "mushroom", "log", "beam"]:
		if id != "" and not Items.has(id):
			print("      нет вещи ", id)
			continue
		var near: Array = _ours(Y, o, "trestle")
		near.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.z > b.xf.origin.z)
		for from: Array in [[Vector3(2.0, 0.2, 0.2), _ours(Y, o, "bough")[0].xf.origin], [Vector3(0.0, 0.2, 3.2), _part(near[0], o + Vector3(0.0, 1.62, 3.2))]]:
			P.bag.slots[0] = {} if id == "" else {"id": id, "n": 1}
			P.bag.sel = 0
			P.bag.touch()
			await t.put(o + from[0])
			await t.aim(from[1])
			var n: int = t.has_act("Забраться внутрь")
			last = "%s: %s" % [id, t.names()]
			if n != 0 and not id in ["log", "beam"] or n >= 0 and id in ["log", "beam"]:
				bad.append(last)
			elif id == "axe_stone":
				print("      ", last)
	for s in bad:
		print("      ", s)
	t.ok(bad.is_empty(), "в шалаш лезут с любой вещью в руке, с бревном на плече - нет")
	P.bag.slots.assign(keep)
	P.bag.touch()


func _shelter(t: Node, Y: RefCounted, o: Vector3) -> void:
	var P := G.player
	t.hold("")
	# Ветки с дерева.
	var tree := {}
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].m in ["fir", "oak"] and it.p.distance_to(o) > 17.0 and (tree.is_empty() or it.p.distance_to(o) < tree.p.distance_to(o)):
				tree = it
	if not tree.is_empty():
		var by: Vector3 = tree.p + (o - tree.p).normalized() * 1.6
		await t.put(t.ground(by.x, by.z) + Vector3(0, 0.1, 0))
		await t.sec(0.4)
		await t.aim(tree.p + Vector3(0, 1.2, 0))
		print("    дерево: ", t.names())
		t.ok(await t.do("Нарвать"), "ветки с листвой рвутся")
		t.ok(P.bag.count("bough") + P.bag.count("bough_fir") == 2, "две ветки в рюкзаке")
	t.give("fiber", 20)
	_pile("stick", 5, o)
	await t.put(o + Vector3(0, 0.2, 2.4))
	await t.sec(1.2)
	await t.aim(_loose("stick").global_position)
	print("    ", t.names())
	await t.shot("c_heap")
	t.ok(await t.do("Связать козелки"), "козелки связаны")
	await t.sec(2.0)
	var e := _loose("trestle")
	t.ok(e != null and int(e.st.k) == 5, "козелки из пяти палок: %s" % (e.st if e else "нет"))
	await t.shot("c_trestle")
	if e == null:
		return
	e.queue_free()
	for z: float in [-1.3, 1.3]:
		P.bag.slots[0] = {"id": "trestle", "n": 1, "k": 5}
		P.bag.sel = 0
		P.bag.touch()
		await t.put(o + Vector3(0.0, 0.2, z + 2.2))
		P.yaw = 0.0
		await t.aim(o + Vector3(0.02, 0, z))
		await t.do("Поставить")
	var n: int = _ours(Y, o, "trestle").size()
	t.ok(n == 2, "козелков стоит %d" % n)
	# Перекладина из палок.
	P.bag.slots[0] = {"id": "stick", "n": 20}
	P.bag.touch()
	var tr: Build.Piece = _ours(Y, o, "trestle")[0]
	await t.put(o + Vector3(1.8, 0.2, -1.3))
	await t.aim(Camp.fork(tr) - Vector3(0, 0.25, 0))
	print("    ", t.names())
	await t.do("Поставить")
	await t.sec(0.4)
	var sticks: Array = _ours(Y, o, "stick")
	t.ok(sticks.size() == 1, "перекладина лежит: палок %d %s" % [sticks.size(), sticks.map(func(p: Build.Piece) -> String: return "%s %s" % [(p.xf.origin - o).snappedf(0.1), p.data]) if sticks.size() != 1 else ""])
	await t.shot("c_ridge")
	if sticks.is_empty():
		return
	var r: Build.Piece = sticks[0]
	# Ветка без остова проваливается.
	P.bag.slots[0] = {"id": "bough", "n": 20}
	P.bag.touch()
	await t.aim(r.xf.origin)
	print("    ", t.names())
	await t.do("Поставить")
	t.ok(_ours(Y, o, "bough").size() == 1, "ветка легла")
	await t.sec(1.6)
	t.ok(_ours(Y, o, "bough").size() == 0, "и провалилась без палок")
	for side: float in [1.0, -1.0]:
		await t.put(o + Vector3(1.9 * side, 0.2, 0))
		P.bag.slots[0] = {"id": "stick", "n": 20}
		P.bag.touch()
		for i in 5:
			await t.aim(r.xf * Vector3(-1.2 + i * 0.6, 0, 0))
			await t.do("Поставить")
	var ribs: Array = _ours(Y, o, "stick")
	t.ok(ribs.size() >= 10, "остов: %d палок" % (ribs.size() - 1))
	await Y._look(t, o + Vector3(0, 0.8, 0), Vector3(3.6, 1.2, 3.6), "c_frame")
	for side: float in [1.0, -1.0]:
		await t.put(o + Vector3(2.0 * side, 0.2, 0))
		for i in 14:
			P.bag.slots[0] = {"id": "bough" if side > 0.0 else "bough_fir", "n": 20}
			P.bag.touch()
			await t.aim(r.xf.origin - Vector3(0, 0.1, 0) + Vector3(0, 0, -1.2 + (i % 4) * 0.8))
			if i == 0:
				print("    ветка: ", t.names())
			if t.has_act("Поставить") < 0 or P.acts._plan_bad != "":
				break
			await t.do("Поставить")
	await t.sec(1.5)
	var b: int = _ours(Y, o, "bough").size() + _ours(Y, o, "bough_fir").size()
	t.ok(b >= 10, "веток на шалаше %d" % b)
	await Y._look(t, o + Vector3(0, 0.7, 0), Vector3(3.4, 1.4, 3.8), "c_hut")
	await _enter(t, Y, o)
	await t.put(o + Vector3(0, 0.1, 0.2))
	await t.sec(0.5)
	t.ok(G.sky.sheltered(), "под навесом сухо: %s" % (P.global_position - o))
	await t.shot("c_in")
	# Полежал, выполз - и снова стоит в полный рост, без меню паузы.
	P.settle("lie", P.global_position)
	await t.sec(0.5)
	P.stand_up()
	await t.sec(0.6)
	t.ok(P._crouch > 0.9 and P._eye < 0.8, "в шалаше на четвереньках: глаза на %.2f" % P._eye)
	P.yaw = 0.0
	P.stick = Vector2(0, -1)
	var out: bool = await t.till(func() -> bool: return not Camp.low_near(P.global_position), 12.0)
	P.stick = Vector2.ZERO
	await t.sec(1.5)
	t.ok(out and P._crouch < 0.05 and P._eye > 1.5 and not P.want_crouch, "снаружи встал сам: глаза на %.2f" % P._eye)


func _ovens(t: Node, Y: RefCounted, o: Vector3) -> void:
	var P := G.player
	t.hold("")
	await t.put(o + Vector3(0, 0.2, 3.0))
	_pile("stone", 36, o, 1.4)
	await t.sec(1.6)
	await t.aim(_loose("stone").global_position)
	print("    ", t.names())
	t.ok(await t.do("Сделать из кучи"), "окошко печей")
	await t.sec(0.5)
	await t.shot("o_menu")
	G.hud.close()
	var opt: Array = Heap.options(_loose("stone"))
	var big := opt.filter(func(q: Dictionary) -> bool: return q.st.id == "oven_range")
	t.ok(not big.is_empty() and big[0].no == "", "печь с плитой доступна")
	Heap.build(big[0])
	await t.sec(2.4)
	t.ok(_loose("oven_range") != null, "печь вышла из облака")
	await t.shot("o_made")
	for q: Node in G.loose.get_children():
		q.queue_free()
	# Все печи в ряд под открытым небом.
	var i := 0
	for id: String in ["oven_small", "oven_range", "oven_smelt", "oven_big"]:
		var p := o + Vector3(i * 2.6 - 4.0, 0, -1.5)
		p.y = G.world.top(p.x, p.z)
		var f := G.fires.make(p, id, PI)
		f.fuel = 400.0
		f.ignite()
		i += 1
	await t.sec(6.0)
	await Y._look(t, o + Vector3(0, 0.9, -1.5), Vector3(0.5, 1.4, 6.0), "o_row")
	for f in G.fires.list.duplicate():
		G.fires.drop(f)
	# Дом с проёмом: печь спиной наружу, труба вдоль стены до крыши.
	for q: Array in Blueprint.house("log", "thatch", 5.2, 4.2, 2.4, 0):
		if (q[3] as Dictionary).has("room"):
			continue  # проверяем стены и пол, а не обстановку
		if q[0] in ["bed", "table", "chair", "bench", "barrel", "chest", "shelf", "rug", "bedroll", "workbench"]:
			continue
		G.build.add(q[0], Transform3D(Basis.IDENTITY, o + Vector3(0, 0.1, -6)) * (q[1] as Transform3D), q[2], (q[3] as Dictionary).merged({"nail": true}), true)
	await t.sec(1.0)
	var c := o + Vector3(0, 0.1, -6)
	P.bag.slots[0] = {"id": "oven_range", "n": 1}
	P.bag.sel = 0
	P.bag.touch()
	await t.put(c + Vector3(-0.5, 0.2, 0))
	await t.aim(c + Vector3(-2.0, 0.0, 0.2))
	print("    глухая стена: ", t.names())
	await t.shot("o_wall")
	for id in G.build.structure.near(c + Vector3(-2.5, 0.5, 0.2), 1.6):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.xf.origin.x - c.x < -2.2:
			print("      ", q.item, " ", q.xf.origin - c, " ", q.size)
	# Прорубаем: убираем куски брёвен в проёме.
	for id in G.build.structure.near(c + Vector3(-2.5, 0.5, 0.2), 1.6):
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or q.item != "log" or absf(q.xf.basis.x.z) < 0.8 or q.xf.origin.y > c.y + 1.05 or absf(q.xf.origin.x - c.x + 2.6) > 0.6:
			continue
		var xf := q.xf
		var size := q.size
		G.build.lifting = true
		G.build.remove(id)
		G.build.lifting = false
		for e: Array in [[-2.1, -0.45 - 0.08 * (id % 3)], [0.80 + 0.07 * (id % 2), 2.1]]:
			var len: float = e[1] - e[0]
			G.build.add("log", Transform3D(xf.basis, Vector3(xf.origin.x, xf.origin.y, c.z + (e[0] + e[1]) * 0.5)), Vector3(len, size.y, size.z), {"nail": true}, true)
	await t.sec(0.6)
	await t.aim(c + Vector3(-2.0, 0.0, 0.2))
	print("    проём: ", t.names())
	await t.shot("o_hole")
	print("    ощупь отсюда ", P.acts.hit.get("position") - c, " ", Oven.opening(P.acts.hit.position, -Basis(Vector3.UP, P.yaw).z, Oven.of("oven_range").body))
	print("    ощупь ", Oven.opening(c + Vector3(-2.0, 0.0, 0.2), Vector3(-1, 0, 0), Oven.of("oven_range").body))
	t.ok(await t.do("Поставить"), "печь в проёме")
	await t.sec(6.0)
	t.ok(G.fires.list.size() == 1 and not G.fires.list[0].hole.is_empty(), "села в проём")
	if not G.fires.list.is_empty():
		var f := G.fires.list[0]
		f.fuel = 500.0
		f.ignite()
		await t.sec(2.0)
		print("    труба ", f._pipe_h, " до ", f._pipe_to, " воротник ", f._collar)
	await t.shot("o_in")
	await Y._look(t, c + Vector3(-2.6, 1.6, 0), Vector3(-5.0, 1.0, 2.5), "o_out")


func _well(t: Node, Y: RefCounted, o: Vector3) -> void:
	var P := G.player
	for d in 14:
		G.terrain.dig(Vector3(o.x, G.world.top(o.x, o.z) - 0.4 if d == 0 else o.y - 0.4 - d * 0.7, o.z), 0.75, 0.9)
	await t.sec(2.0)
	print("    яма: вода ", G.world.water_level(o.x, o.z), " земля ", o.y, " нашлась ", Well.pit(o + Vector3(1, 0, 0)))
	if Well.pit(o) == Vector3.INF:
		t.ok(false, "в яме нет воды")
		return
	var s := o + Vector3(2.6, 0, 0.5)
	_pile("stone", 15, s, 0.9)
	_pile("stick", 3, s + Vector3(0, 0, 1.4))
	_pile("plank", 3, s + Vector3(0, 0, -1.6))
	_pile("log", 1, s + Vector3(1.0, 0, 0))
	t.hold("")
	await t.put(s + Vector3(1.6, 0.4, 2.2))
	await t.sec(1.6)
	await t.aim(_loose("stone").global_position)
	print("    ", t.names())
	var opt := Heap.options(_loose("stone"))
	print("    ", opt[0].n, " ", opt[0].no)
	t.ok(opt[0].st.id == "well" and opt[0].no == "", "колодец можно сделать")
	await Y._look(t, o + Vector3(1, 0.4, 0), Vector3(3.6, 2.2, 3.6), "w_before")
	Heap.build(opt[0])
	await t.sec(2.6)
	var w: Array = _ours(Y, o, "well")
	t.ok(w.size() == 1, "колодец стоит")
	await Y._look(t, o + Vector3(0, 0.9, 0), Vector3(3.0, 1.2, 3.0), "w_well")
	if not w.is_empty():
		var by := o + Vector3(1.9, 0, 0.3)
		await t.put(t.ground(by.x, by.z) + Vector3(0, 0.1, 0))
		await t.sec(0.4)
		await t.aim((w[0] as Build.Piece).xf.origin)
		print("    ", t.names())
		t.ok(t.has_act("Попить") >= 0, "из колодца пьют")
