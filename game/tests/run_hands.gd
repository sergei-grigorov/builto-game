extends RefCounted
## Руки игрока: подобранное сразу в руке (g), на борт с воды (b), трапы у чужих судов (l), вода в реках пресная (r).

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
	var only: String = a[3] if a.size() > 3 else "gblr"
	if only.contains("g"):
		await _grab(t, await Y._flat(t))
	if only.contains("r"):
		await _rivers(t)
	if only.contains("b"):
		await _board(t, Y._sea())
	if only.contains("l"):
		await _ladders(t, Y._sea())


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
			for e: Array in Dinghy.laid("boat", Transform3D(Basis.IDENTITY, s + Vector3(0, 0.3, 0))):
				ids.append(G.build.add(e[0], e[1], e[2], e[3], true))
			v = Vehicle.from_pieces(ids, null)
			G.folk.harbor._cargo(v, {"plank": 10, "cloth": 4})
			var h := Harbor.Hand.new()
			h.ship = v
			h.helm = true
			h.trip = {"leg": "stay", "to": "", "from": "", "stuck": 0.0}
			h.at = Vector3(0, 0.05, 0.22 * v._len)
			Brain.spawn(G.folk.around(s, 1, true)[0], 10, "trader", v.global_position, h, true)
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
	# Осевшее судно берут и через борт: встают на палубу, а не на дно трюма под люком.
	var in_ := big.global_transform.affine_inverse() * Climb.berth(big)
	t.ok(in_.y > 2.0, "через борт палубного судна - на палубу: %.2f" % in_.y)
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
	# Трап судно опускает само: прибитый к борту снимается, см. SideLadder.
	big.trap = true
	await t.till(func() -> bool: return Climb.let_down(big), 25.0)
	for q: Build.Piece in big.side_ladder.pieces if big.side_ladder else []:
		if int(q.data.side) == 1:
			at = big.global_transform * q.xf.origin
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


## Плывём к трапу и лезем, пока не встанем на палубу.
func _go_up(t: Node, v: Vehicle, p: Build.Piece) -> bool:
	var low := v.global_transform * p.xf * Vector3(0.9, -p.size.y * 0.5, 0)
	P.set_physics_process(true)
	P.deck = null
	await t.put(Vector3(low.x, G.water.level(low) - 1.3, low.z))
	for i in 200:
		# Смотрит на борт у трапа, а не на саму верёвку: у верха она уже за спиной. Перелез через край - дальше не бежит.
		var o := v.global_transform.affine_inverse() * P.global_position
		var d := v.global_transform * Vector3(0, o.y, p.xf.origin.z) - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.2
		P.stick = Vector2.ZERO if P.deck == v and not P.climbing and absf(o.x) < absf((p.xf * Vector3(0, p.size.y * 0.5, 0)).x) else Vector2(0, -1)
		await t.sec(0.1)
		if P.deck == v and P.is_on_floor() and not P.climbing and not P.in_water:
			P.stick = Vector2.ZERO
			return true
	P.stick = Vector2.ZERO
	return false


func _off(v: Vehicle, up := Vector3(0, 14, 0)) -> void:
	P.stick = Vector2.ZERO
	P.set_physics_process(false)
	P.deck = null
	P.velocity = Vector3.ZERO
	P.global_position = v.global_position + v.global_basis.x * (v._wide * 0.5 + 12.0) + up


## Чужое судно стоит - трап спущен, идёт - поднят. Пираты и враги не спускают.
func _ladders(t: Node, s: Vector3) -> void:
	_hand("")
	var home: Dictionary = G.folk.around(s, 1, true)[0]
	var rep := int(home.rep)
	home.rep = 5
	var hung := func(v: Vehicle) -> Array: return v.side_ladder.pieces if v.side_ladder else []
	for plan: String in ["dinghy", "sloop", "cutter", "ketch", "brig", "fluyt", "galleon", "indiaman"]:
		P.set_physics_process(false)
		P.global_position = s + Vector3(22, 14, 0)
		var v := Shipwright.spawn(plan, Transform3D(Basis.IDENTITY, s + Vector3(0, 0.6, 0)))
		v.folk = str(home.id)
		v.moored = true
		home.sailed = G.sky.time  # иначе деревня посылает судно в свой рейс, и ведёт его уже она: ход ему не задать
		var n := v.parts.size()
		await t.sec(6.0)
		await t.till(func() -> bool: return v.side_ladder != null and v.side_ladder._side == 0.0 and v.side_ladder._calm != 0.0 and (v.side_ladder.pieces.size() > 0 or v.side_ladder._calm < 0.0), 25.0)
		var rail := -1e9
		for i in v._cols.size() / 5:
			if absf(v._cols[i * 5 + 1]) < 1.0:
				rail = maxf(rail, (v.global_transform * Vector3(0, v._cols[i * 5 + 3], 0)).y)
		rail -= G.water.level(v.global_position)
		var p: Array = hung.call(v)
		print("      %s: борт %.2f м над водой, трапов %d %s" % [plan, rail, p.size(), str(p.map(func(q: Build.Piece) -> Array: return [q.xf.origin.snappedf(0.1), snappedf(q.size.y, 0.1)]))])
		if rail < Climb.LOW - 0.3:
			t.ok(p.is_empty(), "%s: борт низкий, трап ни к чему" % plan)
		elif rail > Climb.LOW + 0.15:
			t.ok(p.size() == 2 and Climb.let_down(v), "%s: спущен с обоих бортов до воды" % plan)
		if v.side_ladder:
			var us := Time.get_ticks_usec()
			var spots := v.side_ladder._free(1.0)
			var ms := [(Time.get_ticks_usec() - us) / 1000.0, 0.0]
			var seen := 0
			for z in spots:
				us = Time.get_ticks_usec()
				var line := v.side_ladder._try(z, 1.0)
				ms[1] = maxf(ms[1], (Time.get_ticks_usec() - us) / 1000.0)
				seen += 1
				if not line.is_empty():
					break
			print("      мест %d, посмотрели %d: список %.1f мс, самое долгое место %.1f мс" % [spots.size(), seen, ms[0], ms[1]])
		t.ok(v.parts.size() == n and not v.parts.any(func(q: Build.Piece) -> bool: return q.item == "ropeladder"), "%s: среди деталей судна трапа нет" % plan)
		for q: Build.Piece in p.duplicate():
			var ok := await _go_up(t, v, q)
			await t.sec(3.0)
			var o := v.global_transform.affine_inverse() * P.global_position
			t.ok(ok and P.deck == v and not P.in_water and absf(o.x) < v._wide * 0.5, "%s: по трапу с борта %d влез и стоишь на палубе, %s" % [plan, int(q.data.side), o.snappedf(0.1)])
			_off(v)
		if plan == "ketch":
			await _moods(t, v, home, hung)
		v.lost = true
		v.queue_free()
		await t.sec(0.5)
	await _strangers(t, s, hung)
	home.rep = rep


func _moods(t: Node, v: Vehicle, home: Dictionary, hung: Callable) -> void:
	v.moored = false
	# Ход судна считают в среднем за три секунды, и на волне порог переходят то на второй, то на пятой.
	for i in 70:
		v.linear_velocity = -v.global_basis.z * 2.4
		_off(v)
		await t.sec(0.1)
		if v.side_ladder._job == "up":
			break
	print("      ход в среднем %.2f м/с, на якоре %s, рейс деревни %s" % [v.side_ladder._way.length(), v.moored, v.has_meta("tramp")])
	t.ok(v.side_ladder._job == "up", "на ходу трап велено поднять: людей на борту нет, поднять некому")
	v.linear_velocity = Vector3.ZERO
	v.moored = true
	await t.till(func() -> bool: return Climb.let_down(v), 14.0)
	t.ok(Climb.let_down(v), "встало - спустили снова")
	v._hull_dirty = true
	await t.sec(1.0)
	t.ok(Climb.let_down(v) and not v._hull_dirty, "судно обмерили заново, трап на месте")
	home.rep = Harbor.DREGS - 5
	await t.sec(1.5)
	t.ok(v.side_ladder._job == "up", "врагу трап не оставляют")
	home.rep = 5
	# Свой, повешенный руками: второй рядом не нужен.
	var q: Build.Piece = v.side_ladder.pieces[0] if v.side_ladder and not v.side_ladder.pieces.is_empty() else null
	if q == null:
		await t.till(func() -> bool: return Climb.let_down(v), 14.0)
		q = hung.call(v)[0]
	var at := q.xf
	var size := q.size
	v.side_ladder.furl()
	v.attach("ropeladder", v.global_transform * at, size, {"form": "hang", "x": 0.0, "side": 1, "steps": true})
	await t.sec(5.0)
	t.ok((hung.call(v) as Array).is_empty() and Climb.let_down(v), "трап уже повешен руками: команда свой не спускает")


func _strangers(t: Node, s: Vector3, hung: Callable) -> void:
	var mine := Shipwright.spawn("ketch", Transform3D(Basis.IDENTITY, s + Vector3(0, 0.6, 0)))
	mine.moored = true
	for kind: String in ["trader", "pirate"]:
		var k := Skipper.new()
		k.kind = kind
		k.home = G.folk.seas
		G.folk.seas.add_child(k)
		k.launch(s + Vector3(30, 0, 0), mine)
		G.folk.seas.ships.append(k)
		_off(k.v)
		for i in 8:
			await t.sec(0.5)
			_off(k.v)
		t.ok((hung.call(k.v) as Array).is_empty(), "%s на ходу %.1f м/с: трапа нет" % [kind, k.v.linear_velocity.length()])
		if kind == "trader":
			k.talk()
			G.hud.close()
			for i in 40:
				await t.sec(0.5)
				_off(k.v)
				if not (hung.call(k.v) as Array).is_empty():
					break
			var p: Array = hung.call(k.v)
			t.ok(not p.is_empty(), "торговец лёг в дрейф и спустил трапов: %d" % p.size())
			if not p.is_empty():
				t.ok(await _go_up(t, k.v, p[0]), "влез к торговцу")
				k._wait = 0.0
				await t.sec(8.0)
				await t.till(func() -> bool: return (hung.call(k.v) as Array).is_empty(), 40.0)
				t.ok(P.deck == k.v and not P.in_water and (hung.call(k.v) as Array).is_empty(), "торговец пошёл %.1f м/с, трап поднят, ты на палубе" % k.v.linear_velocity.length())
		else:
			k.set_physics_process(false)
			k.v.moored = true
			await t.sec(8.0)
			t.ok((hung.call(k.v) as Array).is_empty(), "пират стоит %.1f м/с, трапа нет" % k.v.linear_velocity.length())
		_off(k.v)
		G.folk.seas.ships.erase(k)
		k.gone = true
		k._men_off()
		k.v.lost = true
		k.v.queue_free()
		k.queue_free()
		await t.sec(0.5)
	t.ok(mine.side_ladder == null, "своему судну никто трап не вешает")
	mine.lost = true
	mine.queue_free()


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
