extends RefCounted
## Открытое море: дальний ход, торговец (t), пираты (p), абордаж (a - отбились, u - некому отбиваться), гады (b), ракушки на днище (f).


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.4
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "tpbf"
	var S: Seas = G.folk.seas
	# Ищем открытое море: по спирали от старта.
	var c := Vector3.INF
	for r in range(400, 6000, 160):
		for i in 20:
			var p := P.global_position + Vector3(cos(i * TAU / 20.0) * r, 0, sin(i * TAU / 20.0) * r)
			if G.world.height(p.x, p.z) < -9.0 and Seas.shore(p, 300.0) > 300.0:
				c = Vector3(p.x, 0, p.z)
				break
		if c != Vector3.INF:
			break
	t.ok(c != Vector3.INF, "открытое море в %d м" % int(c.distance_to(P.global_position)))
	P.set_physics_process(false)
	P.global_position = c + Vector3(0, 9, 12)
	await t.sec(6.0)
	var ship := Shipwright.spawn("brig", Transform3D(Basis.looking_at(Vehicle.wind_dir(), Vector3.UP), c + Vector3(0, 0.2, 0)))
	await t.sec(4.0)
	P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
	P.set_physics_process(true)
	await t.till(func() -> bool: return Seas.mine() == ship and S.open, 12.0)
	t.ok(Seas.mine() == ship and S.open, "игрок на судне в открытом море: %s" % str(S.open))
	var crew := G.folk.crew
	var v: Dictionary = G.folk.around(P.global_position, 12)[0]
	for i in 7:
		crew.mates.append({"village": v.id, "index": 400 + i, "name": ["Егор", "Лука", "Марк", "Фома", "Глеб", "Клим", "Тихон"][i], "trade": "wood", "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(ship.global_position)})
		crew.mates[-1].role = crew.wanted()
	crew.vessel = ship
	await t.sec(2.0)
	S._next = 1e9
	P.yaw = ship.global_rotation.y
	var p0 := ship.global_position
	print("    ", crew.command("go"))
	for i in 10:
		await t.sec(4.0)
		var f: Array = ship.rig.force()
		print("      v %.1f сила %.0f масса %.0f паруса %s" % [ship.linear_velocity.length(), (f[0] as Vector3).length(), ship.mass, str(ship.rig.spars.map(func(p: Build.Piece) -> float: return snappedf(float(p.data.up), 0.1)))])
	t.ok(ship.global_position.distance_to(p0) > 15.0, "по ветру прошли %.1f м, %.1f м/с" % [ship.global_position.distance_to(p0), ship.linear_velocity.length()])
	print("    ", S.start())
	var d0 := G.sky.time
	await t.sec(6.0)
	t.ok(S.long and G.sky.speed > 5.0, "дальний ход: за 6 с прошло %.3f суток" % (G.sky.time - d0))
	if only.contains("t"):
		S.meet(ship, "trader")
		for i in 60:  # чертёж встречного готовит рабочий поток
			if not S.ships.is_empty():
				break
			await t.sec(0.5)
		t.ok(S.ships.size() == 1, "торговец на горизонте")
		var far := S.ships[0].v.global_position.distance_to(P.global_position)
		t.ok(far > Rim.sight(), "и появился там, где его ещё не видно: %.0f м" % far)
		S.ships[0].v.global_position = ship.global_position - ship.global_basis.z * 140.0
		await t.sec(3.0)
		t.ok(not S.long, "дальний ход прервался")
		var q := S.ships[0]
		q.v.global_position = ship.global_position + ship.global_basis.x * 26.0
		await t.sec(4.0)
		_look(P, q.v.global_position + Vector3(0, 2, 0))
		await t.sec(1.0)
		print("      люди ", q.men.map(func(m: Person) -> float: return snappedf(m.global_position.distance_to(q.v.global_position), 0.1)), " идёт ", q.v.linear_velocity.length(), " крен ", q.v.global_basis.y.y, " вода ", q.v.water)
		t.ok(S.hail() == q, "торговца можно окликнуть: %s" % str(G.player.acts.list.map(func(x: Dictionary) -> String: return x.n)))
		await t.shot("se_trader")
		q.talk()
		await t.sec(0.5)
		await t.shot("se_talk")
		G.hud.close()
		q._leave()
		await t.sec(1.5)
	if only.contains("p"):
		S.meet(ship, "pirate")
		for i in 60:
			if not S.ships.is_empty():
				break
			await t.sec(0.5)
		var q := S.ships[0]
		q.v.global_position = ship.global_position + ship.global_basis.x * 42.0
		q._gun = 6.0
		var holes := ship.water
		for i in 10:
			await t.sec(2.5)
			_look(P, q.v.global_position + Vector3(0, 3, 0))
			if i == 2:
				await t.sec(0.3)
				await t.shot("se_pirate")
			print("      далеко %.0f  скорость %.1f  вода у нас %.2f  до залпа %.1f" % [q.v.global_position.distance_to(ship.global_position), q.v.linear_velocity.length(), ship.water, q._gun])
		for r: Dictionary in q.v.bilge.rooms:
			r.water = float(r.get("room", 60.0))
		q.v.water = q.v._room
		print("      отсеки ", q.v.bilge.rooms)
		await t.sec(2.0)
		t.ok(q == null or not is_instance_valid(q) or q.gone, "пираты потоплены, вода у нас была %.2f стала %.2f" % [holes, ship.water])
	if only.contains("a") or only.contains("u"):
		await _raid(t, ship, only.contains("a"))
	if only.contains("b"):
		for k: String in ["whale", "dolphin", "orca", "shark", "turtle", "ray"]:
			for b in S.beasts:
				b.queue_free()
			S.beasts.clear()
			S.meet(ship, k)
			var b := S.beasts[0]
			b.global_position = ship.global_position + ship.global_basis.x * 14.0 + Vector3(0, -1, 0)
			if k == "whale":
				b._t = 4.0
			await t.sec(6.5)
			await Y._look(t, (b.global_position + ship.global_position) * 0.5 + Vector3(0, 1, 0), ship.global_basis * Vector3(17, 8, 9), "se_" + k)
			P.set_physics_process(false)
			var hp := b.hp
			var at: Vector3 = b._parts[0].global_position
			Shot.fire(at + Vector3(0, 6, 0), Vector3(0, -40, 0), "arrow", 30.0, P)
			await t.sec(0.6)
			t.ok(b.hp < hp, "%s: стрела попала, вода в трюме %.2f" % [k, ship.water])
			P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0.5, 0, 0.5)) + Vector3(0, 0.3, 0))
			P.set_physics_process(true)
			await t.sec(1.0)
	if only.contains("f"):
		ship.bilge.keel_piece.data.foul = 0.7
		Fouling.grow(ship, 0.1)
		await Y._look(t, ship.global_transform * Vector3(0, -0.6, 0), ship.global_basis * Vector3(8, -1.6, 2), "se_foul")
		t.ok(ship.foul > 0.69, "обросло: %.2f" % ship.foul)


func _look(P: Player, at: Vector3) -> void:
	var d := at - P.eye()
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = atan2(d.y, Vector2(d.x, d.z).length())


## Абордаж: борта сошлись, люди перелезли, груз уносят на руках. Пока чужих на палубе нет, из трюма ничего не пропадает.
func _raid(t: Node, ship: Vehicle, fight: bool) -> void:
	var S: Seas = G.folk.seas
	var crew := G.folk.crew
	if not fight:
		for m: Dictionary in crew.mates:
			var h := crew.person(m)
			if h:
				G.folk.people.erase(h)
				h.queue_free()
		crew.mates.clear()
	ship.rig.furl() if ship.rig.has_method("furl") else null
	crew.command("stop")
	ship.moored = true
	if Hold.boxes(ship).is_empty():
		G.loose.spawn({"id": "crate", "n": 1, "load": []}, Transform3D(Basis.IDENTITY, ship.global_transform * (Mate.on_deck(ship, Vector3(0.8, 0, 2.0)) + Vector3(0, 0.6, 0))), Vector3.ZERO)
		await t.sec(1.0)
	var left := Hold.stow(ship, "salt", 20)
	var had := Hold.count(ship, "salt")
	t.ok(had > 0, "в трюме соль: %d, не влезло %d" % [had, left])
	S.ships.clear()
	S.meet(ship, "pirate")
	for i in 60:
		if not S.ships.is_empty():
			break
		await t.sec(0.5)
	var k: Skipper = S.ships[0]
	await t.sec(0.3)  # физика уже знает, где встало судно
	var off := k.men.map(func(q: Person) -> float:
		var h: Vector3 = (q.brain as Skipper.Deckhand).at
		# Доски прямо под ним: у края шканцев самая высокая палуба рядом - уже у него над головой.
		var f: Transform3D = k.v.global_transform
		var under := G.ray(f * (h + Vector3(0, 1.0, 0)), f * (h - Vector3(0, 6, 0)), G.LAYER_VEHICLE)
		var up := 9.0 if under.is_empty() else snappedf(h.y - (f.affine_inverse() * (under.position as Vector3)).y, 0.01)
		if absf(up) >= 0.3 and not under.is_empty():
			var p: Build.Piece = k.v.piece_at(under.shape)
			print("      под ним не доска: ", p.item if p else "?", " ", p.data if p else {}, " ", p.xf.origin if p else Vector3.ZERO, " ", p.size if p else Vector3.ZERO, ", он у ", h)
		return up)
	t.ok(off.size() == 4 and off.all(func(y: float) -> bool: return absf(y) < 0.3), "встречная команда стоит на палубе, а не над ней: выше досок на %s м" % [off])
	k._gun = 1e6
	k.v.global_transform = Transform3D(ship.global_basis, ship.global_position + ship.global_basis.x * (ship._wide + 9.0))
	k.v.reset_physics_interpolation()
	k._close = 13.0
	var early := false
	var bags := {}
	print("      ящики ", Hold.boxes(ship).map(func(o: Dictionary) -> String: return "%s %s" % [o.id, o.get("load", [])]))
	var crossed := 0
	var late := []
	var jump := 0.0
	var was := {}
	var lost := {}
	var carried := 0
	for i in 1500:
		await t.sec(0.1)
		if not is_instance_valid(k) or k.gone:
			break
		var over := 0
		for q: Person in k.men:
			if not is_instance_valid(q) or q.dead:
				continue
			var id := q.get_instance_id()
			var at := q.global_position
			if not q.brain is Skipper.Deckhand and not lost.has(id):
				lost[id] = true
				print("      выпал из дела: %s, теперь %s, %s, лезет %s, на нашем судне %s, на своём %s, десятую назад %s, глубина %.1f" % [q.pname, q.brain.get_script().get_path() if q.brain else "ничем не занят", q.state, q.boarding != null, (ship.global_transform.affine_inverse() * at).snapped(Vector3.ONE * 0.1), (k.v.global_transform.affine_inverse() * at).snapped(Vector3.ONE * 0.1), ((was.get(id, at) as Vector3) - at).snapped(Vector3.ONE * 0.1), Seaway.depth(at)])
			if was.has(id):
				jump = maxf(jump, at.distance_to(was[id]))
			was[id] = at
			if (q.brain is Skipper.Deckhand) and (q.brain as Skipper.Deckhand).ship == ship:
				over += 1
				for e: Variant in [(q.brain as Skipper.Deckhand).bag]:
					if not (e as Array).is_empty():
						bags[e[0]] = true
				carried += int(not (q.brain as Skipper.Deckhand).bag.is_empty())
		crossed = maxi(crossed, over)
		if crossed == 0 and Hold.count(ship, "salt") < had:
			early = true
		if i == 260:
			await t.shot("se_raid")
		if i % 25 == 0:
			print("      люди ", k.men.filter(func(q: Variant) -> bool: return is_instance_valid(q)).map(func(q: Person) -> String: return "%s %s %s ждёт %.0f путь %d" % [(q.brain as Skipper.Deckhand).at.snapped(Vector3.ONE * 0.1), q.state, q.brain.task, (q.brain as Skipper.Deckhand).look, (q.brain as Skipper.Deckhand)._way.size()] if q.brain is Skipper.Deckhand else "%s %s, лезет %s, на нашем судне %s" % [q.brain.get_script().get_path() if q.brain else "без дела", q.state, q.boarding != null, (ship.global_transform.affine_inverse() * q.global_position).snapped(Vector3.ONE * 0.1)]), " где ", (k.raid.box() if k.raid else []))
			print("      ", k.raid.step if k.raid else "-", " просвет %.1f" % (k.raid.gap() if k.raid else -1.0), " у нас ", over, " соль ", Hold.count(ship, "salt"))
		if k.raid and k.raid.step == "back":
			late = k.men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Skipper.Deckhand and (((q as Person).brain as Skipper.Deckhand).ship != k.v or (q as Person).boarding != null)).map(func(q: Person) -> String: return "%s %s, место на судне %s, путь %d, лезет %s, просвет %.1f" % [q.state, (q.brain as Skipper.Deckhand).task, (q.brain as Skipper.Deckhand).at.snappedf(0.1), (q.brain as Skipper.Deckhand)._way.size(), q.boarding != null, k.raid.gap()])
		if k.raid == null and i > 60:
			break
	t.ok(crossed > 0, "перелезли через борт: %d" % crossed)
	t.ok(not early, "без людей на борту груз на месте")
	t.ok(jump < 1.6, "никто не прыгает: за десятую долю секунды %.2f м" % jump)
	if fight:
		var down := k.men.filter(func(q: Variant) -> bool: return not is_instance_valid(q) or (q as Person).dead or (q as Person).hp < 50.0).size()
		t.ok(down > 0, "команда отбивается: ранено и убито %d" % down)
	else:
		t.ok(carried > 0 and Hold.count(ship, "salt") < had, "груз вынесли на руках: было %d, стало %d, несли %s" % [had, Hold.count(ship, "salt"), bags.keys()])
	if is_instance_valid(k):
		if not late.is_empty():
			print("      последнее, что видели у отходящих: ", late)
		var astray := k.men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and not ((q as Person).boarding == null and (q as Person).brain is Skipper.Deckhand and ((q as Person).brain as Skipper.Deckhand).ship == k.v))
		t.ok(astray.is_empty(), "все вернулись к себе, а не вернулись: %s" % [astray.map(func(q: Person) -> String: return "%s %s %s, лезет %s" % ["рулевой" if q == k.men[0] else "матрос", "у нас" if q.brain is Skipper.Deckhand else "за бортом" if q.brain is Raid.Swimmer else "без дела", q.state, q.boarding != null])])
		G.player.set_physics_process(false)
		G.player.global_position += Vector3(900, 20, 0)
		k._leave()
		await t.sec(6.0)
		var left_ := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and ((q as Person).brain is Skipper.Deckhand or (q as Person).brain is Raid.Swimmer or (q as Person).brain is Boarding.Rest)).size()
		t.ok(left_ == 0, "лишних людей не осталось: %d" % left_)
