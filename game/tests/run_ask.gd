extends RefCounted
## Просьбы от 24.12: куча из положенного, размер по брёвнам, центровка, подтверждение, спуск с берега, шалаш, плечо, вертел. Буквы: h k l c s.

var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "hksl"
	P.bag.slots[20] = {"id": "axe_iron", "n": 1}
	P.bag.slots[21] = {"id": "knife_iron", "n": 1}
	var c: Vector3 = await Y._flat(t)
	if only.contains("h"):
		# Положенные брёвна.
		for i in 4:
			G.build.add("log", Transform3D(Basis(Vector3.UP, PI * 0.5), c + Vector3(i * 0.34 - 0.5, 0.16, 0)), Vector3(4, 0.32, 0.32))
		G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis(Vector3.UP, PI * 0.5), c + Vector3(1.6, 0.5, 0)), Vector3.ZERO)
		for i in 5:
			G.build.add("log", Transform3D(Basis.IDENTITY, c + Vector3(-9, 0.16 + i * 0.3, 0)), Vector3(4, 0.32, 0.32), {"nail": true})
		await t.sec(1.2)
		t.hold("")
		await t.put(c + Vector3(0, 0.3, 3.2))
		await t.aim(c + Vector3(0.18, 0.3, 1.0))
		print("    ", t.names())
		await t.shot("a_laid")
		await t.put(c + Vector3(-9, 0.3, 2.0))
		await t.aim(c + Vector3(-9, 0.8, 0))
		print("    стена: ", t.names())
		t.ok(not t.names().contains("Сделать"), "стену в кучу не разбирают")
		await t.put(c + Vector3(0, 0.3, 3.2))
		await t.aim(c + Vector3(0.18, 0.3, 1.0))
		t.ok(await t.do("Сделать киль"), "киль из положенного")
		await t.sec(2.5)
		var keel: LooseItem = null
		for q: Node in G.loose.get_children():
			if q is LooseItem and (q as LooseItem).st.id == "keel":
				keel = q
		t.ok(keel != null and keel.size().x > 15.5, "пять брёвен - киль %s м" % (G.fmt(keel.size().x) if keel else "нет"))
		if keel:
			await t.aim(keel.global_position + Vector3(0, 0.1, 0))
			await t.shot("a_keel")
			keel.queue_free()
		# Штабель 3 на 3, накрест, и сруб рядом.
		for q: Array in [[-6.0, 0], [6.0, 1], [14.0, 2]]:
			var o := c + Vector3(q[0], 0, -6)
			var first := -1
			for r in 3:
				for i in 3:
					var cross: bool = q[1] == 1 and r % 2 == 1
					var at := o + Vector3((i - 1) * 0.34, 0.16 + r * 0.31, 0) if not cross else o + Vector3(0, 0.16 + r * 0.31, (i - 1) * 0.34)
					if q[1] == 2:
						# Сруб: стены по кругу.
						if i == 2:
							continue
						for s in 2:
							var id := G.build.add("log", Transform3D(Basis(Vector3.UP, PI * 0.5 if s else 0.0), o + (Vector3(i * 3.4 - 1.7, 0.16 + r * 0.31 + 0.15, 0) if s else Vector3(0, 0.16 + r * 0.31, i * 3.4 - 1.7))), Vector3(4, 0.32, 0.32), {}, true)
							first = id
						continue
					first = G.build.add("log", Transform3D(Basis(Vector3.UP, 0.0 if cross else PI * 0.5), at), Vector3(4, 0.32, 0.32), {}, true)
			await t.sec(0.9)
			var ok: bool = G.build.parts.has(first) and Heap.laid(G.build.parts[first])
			var n: float = Heap.gather(o + Vector3(0, 0.3, 0), "wood").n
			print("    ", ["штабель", "накрест", "сруб"][q[1]], ": куча ", ok, ", брёвен ", n)
			t.ok(ok == (q[1] != 2), ["штабель - куча", "накрест - куча", "сруб - не куча"][q[1]])
		# Палки и верёвка - штурвал.
		for i in 9:
			G.loose.spawn({"id": "stick", "n": 1}, Transform3D(Basis(Vector3.UP, i * 0.3), c + Vector3(3 + (i % 3) * 0.2, 0.3 + i * 0.06, 0)), Vector3.ZERO)
		for i in 2:
			G.loose.spawn({"id": "rope", "n": 1}, Transform3D(Basis.IDENTITY, c + Vector3(3.6, 0.3, 0.3 * i)), Vector3.ZERO)
		await t.sec(1.2)
		t.hold("")
		await t.put(c + Vector3(3.2, 0.3, 1.8))
		for q: Node in G.loose.get_children():
			if q is LooseItem and (q as LooseItem).st.id == "stick":
				await t.aim((q as LooseItem).global_position)
				if t.names().contains("Сделать") or t.names().contains("Связать"):
					break
		print("    ", t.names())
		var o := Heap.options_at("stick", c + Vector3(3.2, 0.2, 0))
		print("    ", o.map(func(x: Dictionary) -> String: return x.n + " " + x.no))
		for x in o:
			if x.n == "Связать штурвал":
				Heap.build(x)
		await t.sec(2.0)
		t.ok(G.loose.get_children().any(func(q: Node) -> bool: return q is LooseItem and (q as LooseItem).st.id == "helm" and not q.is_queued_for_deletion()), "штурвал из палок")
		# Прибрать за собой: дальше на этом месте ставят другое, и лежащий штурвал перехватывает взгляд.
		for q: Node in G.loose.get_children():
			if q is LooseItem and G.flat((q as LooseItem).global_position - c).length() < 9.0:
				q.queue_free()
	if only.contains("k"):
		await _ship(t, c)
	if only.contains("s"):
		await _hut(t, c + Vector3(0, 0, -14))
	if only.contains("l"):
		await _load(t, c)


func _ship(t: Node, c: Vector3) -> void:
	var P := G.player
	for L: float in [4.0, 7.0, 10.0, 16.0, 28.0, 43.0]:
		print("    киль ", L, ": шаг ", snappedf(Yard.step(L, 0.5 + 0.3 * L / 3.0), 0.01))
	P.bag.slots[0] = {"id": "keel", "n": 1, "l": 13.0}
	P.bag.sel = 0
	P.bag.touch()
	await t.put(c + Vector3(0, 0.3, 3.2))
	await t.aim(c + Vector3(0, 0, 0.6))
	t.ok(await t.do("Поставить"), "киль")
	await t.sec(0.4)
	var kp: Build.Piece = Y._find("keel")[0]
	for x: float in [0.35, 3.0, -3.3, 1.7, 4.8, -1.4, -4.5]:
		P.bag.slots[0] = {"id": "rib", "n": 1, "k": 11 if x == 0.35 else 11}
		P.bag.touch()
		kp = Y._find("keel")[0]
		var at: Vector3 = kp.xf * Vector3(x, 0.12, 0)
		var by := at + kp.xf.basis.z * 1.9
		await t.put(t.ground(by.x, by.z) + Vector3(0, 0.05, 0))
		await t.aim(at)
		print("    ", t.names().replace("\\n", " / "))
		if x == 3.0:
			await t.shot("a_rib")
		await t.do("Поставить")
		Yard.touch()
	var xs: Array = Y._find("rib").map(func(r: Build.Piece) -> float: return r.data.x)
	xs.sort()
	print("    места ", xs, " ширина ", Y._find("rib").map(func(r: Build.Piece) -> float: return r.data.w))
	t.ok(xs.has(0.0) and xs.size() >= 6, "шпангоуты по центру: %d" % xs.size())
	# Снять: со второго нажатия.
	t.hold("hammer_iron")
	var r: Build.Piece = Y._find("rib")[0]
	var n0: int = Y._find("rib").size()
	var hand: Vector3 = r.xf * Vector3(0, 0.3 - r.size.y * 0.5, 0.0)
	var by := hand + kp.xf.basis.z * 1.9
	await t.put(t.ground(by.x, by.z) + Vector3(0, 0.05, 0))
	await t.aim(r.xf * Vector3(0, 0.5 - r.size.y * 0.5, float(r.data.w) * 0.6))
	print("    ", t.names())
	# Голый шпангоут снимают сразу, обшитый - со второго нажатия.
	await t.do("Разобрать")
	await t.sec(0.3)
	t.ok(Y._find("rib").size() == n0 - 1, "голый шпангоут снят сразу")
	# Обшить, поставить штурвал и скатить.
	Y._fill(kp, false)
	r = Y._find("rib")[0]
	n0 = Y._find("rib").size()
	P.acts.hit = {"position": r.xf.origin}
	P.acts._dismantle(r)
	t.ok(Y._find("rib").size() == n0 and P.acts._sure(r), "обшитый с первого раза не снимается")
	Y._deck(Y._find("keel")[0], 1.2)
	await t.sec(1.0)
	kp = Y._find("keel")[0]
	t.hold("helm")
	P.set_physics_process(false)
	P.global_position = kp.xf * Vector3(-2.2, 1.5, 0.9)
	await t.sec(0.3)
	await t.aim(kp.xf * Vector3(-3.6, 1.45, 0.25))
	print("    ", t.names())
	await t.shot("a_helm")
	P.set_physics_process(true)
	await t.do("Поставить")
	await t.sec(0.4)
	var h: Array = Y._find("helm")
	t.ok(h.size() == 1 and absf((kp.xf.affine_inverse() * (h[0] as Build.Piece).xf.origin).z) < 0.02, "штурвал по оси")
	if h.is_empty():
		return
	var v: Vehicle = Y.lift(h[0])
	await t.sec(1.0)
	print("    катится ", v.hauling, " вода ", v.water_near(300.0), " осадка ", v.draft())
	# К берегу поближе.
	if not v.hauling:
		var w := v.water_near(300.0)
		if not w.is_empty():
			var p := v.global_position + (w.d as Vector3) * (float(w.r) - 22.0)
			P.global_position = Vector3(p.x, G.world.top(p.x, p.z) + 1.0, p.z) + Vector3(5, 0, 5)
			await t.sec(5.0)
			v.global_position = Vector3(p.x, G.world.top(p.x, p.z) + 1.2, p.z)
			for k: Vector2i in G.flora._near:
				for it: Dictionary in G.flora._near[k].items:
					if it.p.distance_to(p) < 32.0:
						G.flora.gone[it.id] = 0
			G.flora.refresh_season()
			await t.sec(4.0)
			v.go_water()
	for i in 80:
		# Сама лодка не едет: толкает игрок.
		P.global_position = v.global_position + v.global_basis.x * (v._wide * 0.5 + 0.8)
		await t.sec(0.5)
		if i in [4, 16, 32]:
			await Y._look(t, v.global_position + Vector3(0, 1, 0), Vector3(11, 5, 9), "a_roll%d" % i)
		if not v.hauling:
			break
	await t.sec(4.0)
	await Y._look(t, v.global_position + Vector3(0, 1, 0), Vector3(11, 5, 9), "a_float")
	t.ok(v._afloat and v.global_basis.y.y > 0.9, "судно само дошло до воды: наклон %.2f" % v.global_basis.y.y)


func _hut(t: Node, c: Vector3) -> void:
	var P := G.player
	c = t.ground(c.x, c.z)
	var C := func(id: String, st: Dictionary, at: Vector3, look: Vector3) -> bool:
		P.bag.slots[0] = st
		P.bag.sel = 0
		P.bag.touch()
		await t.put(t.ground(at.x, at.z) + Vector3(0, 0.05, 0))
		await t.aim(look)
		return await t.do("Поставить")
	for z: float in [0.0, -2.6]:
		await C.call("", {"id": "trestle", "n": 1, "k": 5}, c + Vector3(0.3, 0, z + 2.0), t.ground(c.x, c.z + z))
	var ts: Array = Y._find("trestle")
	if ts.size() < 2:
		t.ok(false, "козелки: %d" % ts.size())
		return
	P.bag.slots[0] = {"id": "stick", "n": 5}
	P.bag.slots[1] = {"id": "stick", "n": 20}
	P.bag.slots[2] = {"id": "stick", "n": 20}
	P.bag.touch()
	var a: Vector3 = (ts[0] as Build.Piece).xf.origin
	var b: Vector3 = (ts[1] as Build.Piece).xf.origin
	P.bag.slots[3] = {"id": "bough", "n": 20}
	var plan := Camp._ridge({"id": "stick", "n": 5}, ts[0], 0.0)
	var rid := G.build.add("stick", plan.xf, plan.size, plan.data)
	var r: Build.Piece = G.build.parts[rid]
	for side: float in [-1.0, 1.0]:
		for u in 7:
			var s := Camp._slope(r, -1.2 + u * 0.4, side)
			var y: Vector3 = s[2]
			var x: Vector3 = ((s[1] as Vector3) - (s[0] as Vector3)).normalized()
			G.build.add("stick", Transform3D(Basis(x, y, x.cross(y)), ((s[0] as Vector3) + (s[1] as Vector3)) * 0.5), Vector3((s[0] as Vector3).distance_to(s[1]), 0.07, 0.07), {"camp": "rafter", "ridge": r.data.rid, "side": side, "u": -1.2 + u * 0.4, "cost": 1})
	await t.sec(0.6)
	t.hold("")
	var mid := (a + b) * 0.5
	var ax := G.flat(b - a).normalized()
	var axis := Vector3(ax.x, 0, ax.y)
	# Ползком.
	await t.put(t.ground(a.x - axis.x * 1.8, a.z - axis.z * 1.8) + Vector3(0, 0.1, 0))
	await t.aim(mid)
	print("    ", t.names())
	P.want_crouch = true
	P.stick = Vector2(0, -1)
	await t.till(func() -> bool: return G.flat(P.global_position - mid).length() < 0.9, 6.0)
	P.stick = Vector2.ZERO
	print("    ползком: до середины ", snappedf(G.flat(P.global_position - mid).length(), 0.01), " кап ", P._cap.height)
	t.ok(G.flat(P.global_position - mid).length() < 1.3, "заползли внутрь")
	await t.shot("a_crawl")
	P.want_crouch = false
	await t.put(t.ground(a.x - axis.x * 1.8, a.z - axis.z * 1.8) + Vector3(0, 0.1, 0))
	var leg: Vector3 = (ts[0] as Build.Piece).size
	await t.aim((ts[0] as Build.Piece).xf * Vector3(-0.368 * leg.x, -0.3 * leg.y, 0))  # середина ноги, см. Camp.legs
	print("    ", t.names())
	t.ok(await t.do("Забраться"), "забрались")
	await t.sec(1.0)
	t.ok(P.rest == "sit" and G.flat(P.global_position - mid).length() < 0.8, "сидим в шалаше")
	await t.shot("a_hut")
	P.stick = Vector2(0, -1)
	await t.sec(2.6)
	P.stick = Vector2.ZERO
	print("    вышли на ", snappedf(G.flat(P.global_position - mid).length(), 0.1))
	t.ok(G.flat(P.global_position - mid).length() > 0.9, "выползли")
	P.want_crouch = false


func _load(t: Node, c: Vector3) -> void:
	var P := G.player
	t.hold("")
	await t.put(c + Vector3(0, 0.3, 3))
	var b := G.loose.spawn({"id": "log", "n": 1}, Transform3D(Basis.IDENTITY, c + Vector3(0, 0.5, 1.2)), Vector3.ZERO)
	await t.sec(1.0)
	await t.aim(b.global_position)
	print("    ", t.names())
	t.ok(await t.do("Взвалить"), "взвалили")
	await t.sec(0.8)
	P.pitch = 0.0
	await t.sec(0.3)
	await t.shot("a_log")
	for k: String in ["deer", "boar", "rabbit", "chicken", "sheep"]:
		P.bag.slots[P.bag.sel] = {}
		P.bag.touch()
		var q := G.fauna.add(k, c + Vector3(0, 0.3, 1.0))
		q.hurt(999.0, c, P)
		await t.sec(1.6)
		if k != "deer":
			q.skinned = true
		q.shoulder()
		await t.sec(0.7)
		print("    ", k, " ", P.bag.hand())
		await t.shot("a_" + k)
	t.ok(P.bag.hand().get("id", "") == "carcass", "туша на плече")
	# Положить и снова поднять.
	var st := P.bag.hand().duplicate()
	P.bag.slots[P.bag.sel] = {}
	P.bag.touch()
	G.loose.drop(st, c + Vector3(0, 0.6, 1.0))
	await t.sec(1.2)
	t.ok(G.fauna.list.any(func(q: Creature) -> bool: return q.dead and q.kind == "sheep" and q.skinned), "туша снова на земле")
	# Вертел.
	var f := G.fires.make(c + Vector3(4, 0, 0), "pile", 0.0)
	f.on = "spit"
	f.fuel = 900.0
	f.rebuild()
	f.ignite()
	await t.put(c + Vector3(4, 0.3, 2.1))
	P.bag.slots[P.bag.sel] = st
	P.bag.touch()
	await t.aim(f.global_position + Vector3(0, 0.3, 0))
	print("    ", t.names())
	t.ok(await t.do("Насадить"), "на вертеле")
	await t.sec(0.5)
	await t.shot("a_spit")
	f.temp = 400.0
	f.slots[0].p = 79.0
	await t.sec(3.0)
	t.hold("")
	await t.sec(0.3)
	print("    ", t.names())
	await t.shot("a_roast")
	var food := P.food
	P.food = 20.0
	t.ok(await t.do("Есть с вертела"), "едим с вертела")
	t.ok(P.food > 40.0, "сытость %d" % int(P.food))
	await t.do("Есть с вертела", 9)
	print("    ", t.names(), " слотов ", f.slots.size())
	t.ok(t.has_act("Есть с вертела") < 0 and await t.do("Снять кости"), "туша съедена, остались кости")
	t.ok(f.slots.is_empty(), "вертел пуст")
	# На углях не горит.
	f.put({"id": "meat_cooked", "n": 1, "f": 1.0})
	f.lit = false
	f.coals = 400.0
	f.temp = 300.0
	f.slots[0].p = 33.9
	for i in 8:
		f.temp = 300.0
		await t.sec(0.5)
	t.ok(f.slots[0].st.id == "meat_cooked", "на углях не сгорело")
