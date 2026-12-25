extends RefCounted
## Руки игрока: подобранное сразу в руке (g), на борт с воды (b), вода в реках пресная (r).

var P: Player


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gbr"
	if only.contains("g"):
		await _grab(t, await Y._flat(t))
	if only.contains("r"):
		await _rivers(t)
	if only.contains("b"):
		await _board(t, Y._sea())


func _hand(id: String, x := {}) -> void:
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.left = {}
	P.bag.sel = 0
	if id != "":
		P.bag.slots[0] = {"id": id, "n": 1}
		P.bag.slots[0].merge(x)
	P.bag.touch()


func _grab(t: Node, o: Vector3) -> void:
	_hand("axe_stone")
	await t.put(o + Vector3(0, 0.2, 1.6))
	for q: Array in [["stone", Vector3(0, 0.1, 0)], ["knife_stone", Vector3(0.5, 0.1, 0)]]:
		G.loose.spawn({"id": q[0], "n": 1}, Transform3D(Basis.IDENTITY, o + q[1]), Vector3.ZERO)
	await t.sec(1.0)
	var see := func(id: String) -> Vector3:
		for c: Node in G.loose.get_children():
			if c is LooseItem and (c as LooseItem).st.id == id and not c.is_queued_for_deletion():
				return (c as LooseItem).global_position
		return Vector3.INF
	await t.aim(see.call("stone"))
	await t.do("Поднять")
	t.ok(P.acts.hand_id() == "stone" and P.bag.count("axe_stone") == 1, "камень поднят и сразу в руке: %s" % P.acts.hand_id())
	await t.aim(see.call("knife_stone"))
	await t.do("Поднять")
	t.ok(P.acts.hand_id() == "knife_stone", "нож поднят и сразу в руке: %s" % P.acts.hand_id())
	# Пояс полон: вещь из руки уходит в карман.
	for i in Bag.BELT:
		P.bag.slots[i] = {"id": ["axe_stone", "knife_stone", "hammer_stone", "pick_stone", "torch", "rope"][i], "n": 1}
	for i in range(Bag.BELT, Bag.SIZE):
		P.bag.slots[i] = {}
	P.bag.sel = 1
	P.bag.touch()
	G.loose.spawn({"id": "clay", "n": 2}, Transform3D(Basis.IDENTITY, o + Vector3(0, 0.1, 0)), Vector3.ZERO)
	await t.sec(1.0)
	await t.aim(see.call("clay"))
	await t.do("Поднять")
	t.ok(P.acts.hand_id() == "clay" and P.bag.sel == 1 and P.bag.count("knife_stone") == 1, "пояс полон: глина в руке, нож в кармане")
	var b: LooseItem = G.loose.spawn({"id": "boulder", "n": 1}, Transform3D(Basis.IDENTITY, o + Vector3(0.2, 0.4, 0)), Vector3.ZERO)
	await t.sec(1.5)
	await t.aim(b.global_position)
	await t.do("Поднять")
	t.ok(P.acts.hand_id() == "boulder" and P.bag.count("clay") == 2, "валун в руках, глина в кармане: %s" % P.acts.hand_id())
	await t.do("Положить")
	await t.sec(0.5)
	_hand("torch", {"lit": true, "x": 200.0})
	G.loose.spawn({"id": "flint", "n": 1}, Transform3D(Basis.IDENTITY, o + Vector3(-0.3, 0.1, 0.2)), Vector3.ZERO)
	await t.sec(1.0)
	await t.aim(see.call("flint"))
	await t.do("Поднять")
	t.ok(P.acts.hand_id() == "flint" and P.bag.left.get("id", "") == "torch" and P.bag.left.get("lit", false), "кремень в руке, горящий факел в другой")
	# Обе кнопки стройки - сразу.
	_hand("log")
	P.bag.slots[0].n = 2
	await t.aim(o + Vector3(-1.0, 0, -0.6))
	t.ok(t.has_act("Строить") == 0 and t.has_act("Положить") == 1, "бревно в руке: %s" % t.names())
	var n0 := G.build.parts.size()
	await t.do("Положить")
	await t.sec(0.3)
	t.ok(see.call("log") != Vector3.INF and G.build.parts.size() == n0, "«Положить» кладёт сразу")
	await t.aim(o + Vector3(1.4, 0, -0.8))
	print("      ", t.names(), " | ", P.acts._plan_bad)
	await t.do("Строить")
	await t.sec(0.3)
	t.ok(G.build.parts.size() == n0 + 1 and P.bag.count("log") == 0, "«Строить» следом строит сразу")


func _wait_deck(t: Node, v: Vehicle, sec: float) -> bool:
	return await t.till(func() -> bool: return P.deck == v, sec)


func _board(t: Node, s: Vector3) -> void:
	_hand("")
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 14)
	await t.sec(3.0)
	for what: String in ["village", "dinghy"]:
		var v: Vehicle
		if what == "dinghy":
			v = Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, s + Vector3(0, 0.3, 0)))
		else:
			var ids: Array[int] = []
			for e: Array in Blueprint.boat(4.6, 1.5, false):
				ids.append(G.build.add(e[0], Transform3D(Basis.IDENTITY, s + Vector3(0, 0.3, 0)) * (e[1] as Transform3D), e[2], {"nail": true}, true))
			v = Vehicle.from_pieces(ids, null)
			G.folk.harbor._cargo(v, {"plank": 10, "cloth": 4})
			var h := Harbor.Hand.new()
			h.ship = v
			h.helm = true
			h.trip = {"leg": "stay", "to": "", "from": "", "stuck": 0.0}
			h.at = Vector3(0, 0.05, 0.22 * v._len)
			Brain.spawn(G.folk.around(s, 1, true)[0], 10, "trader", v.global_position, h)
		await t.sec(3.0)
		for hand: String in ["", "axe_stone"]:
			_hand(hand)
			P.set_physics_process(true)
			P.deck = null
			await t.put(v.global_position + v.global_basis.x * (v._wide * 0.5 + 1.1) + Vector3(0, -1.0, 0))
			await t.sec(1.5)
			await t.aim(v.global_transform * Vector3(v._wide * 0.45, 0.25, 0.3))
			t.ok(t.has_act("Забраться на борт") == 0, "%s, в руке «%s»: %s" % [what, hand, t.names()])
			await t.do("Забраться на борт")
			await t.sec(4.0)
			var o := v.global_transform.affine_inverse() * P.global_position
			t.ok(P.deck == v and not P.in_water and absf(o.x) < v._wide * 0.42 and absf(o.z) < v._len * 0.6, "%s: стоишь внутри и не выкидывает, место %s" % [what, o])
		v.lost = true
		v.queue_free()
		P.deck = null
		await t.sec(0.5)
	# Большое судно: без трапа не залезть, по трапу - да.
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 14)
	var big := Shipwright.spawn("ketch", Transform3D(Basis.IDENTITY, s + Vector3(0, 0.6, 0)))
	await t.sec(5.0)
	big.moored = true
	_hand("")
	P.set_physics_process(true)
	var side := func() -> Vector3: return big.global_position + big.global_basis.x * (big._wide * 0.5 + 1.5)
	var w: Vector3 = side.call()
	await t.put(Vector3(w.x, G.water.level(w) - 1.4, w.z))
	await t.sec(1.5)
	await t.aim(Vector3(big.global_position.x, G.water.level(w) + 1.0, big.global_position.z))
	t.ok(t.has_act("Забраться на борт") < 0 and P.acts.label.contains(Lang.t("Борт высокий, и трап не спущен")), "высокий борт без трапа: %s" % t.names())
	# Трап до воды: верх у кромки борта.
	var y0 := G.water.level(w)
	var top := -1e9
	for i in big._cols.size() / 5:
		if absf(big._cols[i * 5 + 1]) < 1.0:
			top = maxf(top, (big.global_transform * Vector3(0, big._cols[i * 5 + 3], 0)).y)
	var out := G.ray(Vector3(w.x, top - 0.25, w.z) + big.global_basis.x * 2.0, Vector3(big.global_position.x, top - 0.25, big.global_position.z), G.LAYER_VEHICLE)
	t.ok(not out.is_empty(), "борт найден, над водой %.2f м" % (top - y0))
	if out.is_empty():
		return
	var h := top - y0 + 0.6
	var at := Vector3(out.position.x, top + 0.06 - h * 0.5, out.position.z) + big.global_basis.x * 0.12
	big.attach("ropeladder", Transform3D(Basis(-big.global_basis.z, Vector3.UP, big.global_basis.x).orthonormalized() * Basis(Vector3.UP, PI * 0.5), at), Vector3(0.12, h, 0.5), {"form": "hang", "x": 0.0, "side": 1, "steps": true})
	await t.sec(0.6)
	t.ok(Climb.let_down(big), "трап спущен до воды")
	w = side.call()
	await t.put(Vector3(at.x, y0 - 1.4, at.z) + big.global_basis.x * 1.2)
	await t.sec(1.0)
	await t.aim(Vector3(at.x, y0 + 0.8, at.z))
	print("      ", t.names())
	var up := false
	for i in 120:
		var d := at - P.global_position
		P.yaw = atan2(-d.x, -d.z) if P.global_position.y < top - 0.3 else P.yaw
		P.pitch = 0.2
		P.stick = Vector2(0, -1)
		await t.sec(0.1)
		if P.is_on_floor() and P.deck == big and not P.climbing and P.global_position.y > y0:
			up = true
			break
	P.stick = Vector2.ZERO
	t.ok(up, "по трапу с воды поднялся на палубу чужого судна: на %.1f м над водой" % (P.global_position.y - y0))
	big.lost = true
	big.queue_free()


## Реки до самого берега пресные, море солёное. Заодно мир того, кто жаловался.
func _rivers(t: Node) -> void:
	for sd: int in [int(OS.get_cmdline_user_args()[2]), 22909805]:
		var w := BuiltoWorld.new()
		w.setup(sd, Saver.NEW_WORLD)
		var n := {"река солёная": 0, "река пресная": 0, "море солёное": 0, "глубокое море пресное": 0}
		for i in range(-140, 141):
			for j in range(-140, 141):
				var c: Dictionary = w.column(i * 9.0, j * 9.0)
				if float(c.height) > -0.2:
					continue
				if float(c.river) > 0.0:
					n["река солёная" if c.salt else "река пресная"] += 1
				elif c.salt:
					n["море солёное"] += 1
				elif float(c.height) < -9.0:
					n["глубокое море пресное"] += 1
		print("      сид ", sd, ": ", n)
		t.ok(n["река пресная"] > 60 and n["глубокое море пресное"] == 0, "сид %d: реки пресные, море солёное" % sd)
