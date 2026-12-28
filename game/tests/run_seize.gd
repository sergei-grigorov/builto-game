extends RefCounted
## Чужое судно под чужими руками: команда выбирает якорь сама и руками (a), у штурвала игрока не терпит (h), якорь ему не даёт (k),
## пловец не останавливает судно (s), за таран окликает, а за второй берётся за оружие (r).


func run(t: Node, seed_v: int) -> void:
	var T: RefCounted = load("res://tests/run_harbor.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "hkas"
	var P := G.player
	var F := G.folk
	var H := F.harbor
	var v: Dictionary = {}
	var w: Dictionary = {}
	for q in F.around(P.global_position, 5):
		if q.style != "tent" and F._shore(q) and Harbor.water(q, 14.0) > 1.9 and not F._yard(q).is_empty():
			for o in F.around(q.p, 3) if v.is_empty() else []:
				if o.id != q.id and F._shore(o) and v.is_empty() and not Harbor.fairway(Harbor.dock(q, 5.0), Harbor.dock(o, 5.0), 0.7).is_empty():
					v = q
					w = o
	t.ok(not v.is_empty(), "соседи по воде: %s и %s" % [v.get("name", "-"), w.get("name", "-")])
	if v.is_empty():
		return
	Ages.hurry(v)
	Ages.hurry(w)
	G.sky.time = floorf(G.sky.time) + 1.36
	await t.put(v.p + Vector3(8, 1.0, 8))
	await t.sec(5.0)
	v.rep = 5
	var ship: Vehicle = T._moor(v, "cutter", 3)
	await t.sec(3.0)
	H.trips.clear()
	t.ok(H.set_out(v, w, ship), "тендер вышел в рейс")
	var tr: Dictionary = H.trips[-1]
	F.freight._clock(F.freight.of_trip(tr), 9.0)
	await T._near(t, ship)
	await t.sec(2.0)
	var men := Seize.crew(ship)
	t.ok(men.size() > 1, "команда на борту: %d" % men.size())
	P.set_physics_process(true)
	P.global_position = ship.global_transform * Mate.on_deck(ship, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0)
	await t.sec(1.0)
	if only.contains("r"):
		P.set_physics_process(false)
		ship.moored = true
		var side := ship.global_basis.x
		if Seaway.depth(ship.global_position + side * 25.0) < Seaway.depth(ship.global_position - side * 25.0):
			side = -side
		var mine := Whole.spawn(Kinds.order("sloop"), Transform3D(Basis.looking_at(-side, Vector3.UP), ship.global_position + side * 34.0))
		await t.sec(4.0)
		mine.folk = ""
		P.set_physics_process(true)
		P.global_position = mine.global_transform * Mate.on_deck(mine, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0)
		await t.sec(1.0)
		var room := ship.water
		for n in 2:
			mine.global_transform = Transform3D(Basis.looking_at(-side, Vector3.UP), ship.global_position + side * (ship._wide * 0.5 + mine._len * 0.5 + 9.0))
			if P.vehicle != mine:
				var wheel: Build.Piece = mine.parts.filter(func(p: Build.Piece) -> bool: return p.item == "helm" or p.data.get("form", "") == "rudder")[0]
				mine.board(mine.piece_at(mine.shape_owner_get_shape_index(wheel.owner_id, 0)))
			for i in 60:
				mine.sleeping = false
				mine.linear_velocity = -side * 6.0
				await t.sec(0.1)
				if i % 10 == 0 or mine in ship.get_colliding_bodies() and i % 2 == 0:
					print("      %.1f с (шаг %d), ход того судна %.1f: между %.1f, ход %.1f, заморожено %s, на приколе %s, потоплено %s, сел %s, вытащена %s, глубина %.1f, вода %.2f, у руля %s, касается %s" % [i * 0.1, Engine.get_physics_frames(), ship.linear_velocity.length(), mine.global_position.distance_to(ship.global_position), mine.linear_velocity.length(), mine.freeze, mine.moored, mine.sunk, mine.stuck, mine.held, Seaway.depth(mine.global_position), mine.water, P.vehicle == mine, mine.get_colliding_bodies().map(func(o: Node) -> String: return "%s %s" % [o.get_class(), o.name])])
				if F.seize.book.get(ship.get_instance_id(), {}).has("ram") and (n == 0 or tr.get("foe", false)):
					break
			mine.linear_velocity = Vector3.ZERO
			print("    удар ", n, " ход ", mine.linear_velocity.length(), " между ", mine.global_position.distance_to(ship.global_position), " заморожено ", ship.freeze, " судья ", Hole.judge(ship), " стоит ", ship.docked, " на плаву ", ship._afloat, " своя ", mine._len, " ", mine.folk, " команда ", Seize.crew(ship).size(), " палуба ", P.deck == mine, " книга ", F.seize.book.get(ship.get_instance_id(), {}), " вода ", ship.water - room)
			if n == 0:
				t.ok(F.seize.book.get(ship.get_instance_id(), {}).has("ram") and not tr.get("foe", false), "протаранил - окликнули")
			await t.sec(4.5)
		t.ok(tr.get("foe", false), "второй таран - команда взялась за оружие")
		t.ok(not Hole._survey(ship).is_empty() or ship.water > room + 0.05, "борт пробит: дыр %d, воды прибыло %.2f" % [Hole._survey(ship).size(), ship.water - room])
		P.leave_vehicle()
		tr.foe = false
		mine.lost = true
		mine.queue_free()
		F.seize.book.clear()
		await t.sec(1.0)
	if only.contains("k"):
		t.ok(F.seize.stops(ship) and ship.moored, "якорь трогать не дали")
		P.global_position += Vector3(0, 0.05, 0)
		await t.sec(1.0)
		F.seize._drop()
	if only.contains("h"):
		for n in 2:
			var helm: Build.Piece = ship.parts.filter(func(p: Build.Piece) -> bool: return p.item == "helm" or p.data.get("form", "") == "rudder")[0]
			ship.board(ship.piece_at(ship.shape_owner_get_shape_index(helm.owner_id, 0)))
			await t.sec(0.6)
			t.ok(F.seize.ship == ship, "окликнули: %d человек идут" % F.seize.men.size())
			var least := INF
			var walk := 0.0
			var jump := 0.0
			var was := {}
			var tick := Engine.get_physics_frames()
			for i in 240:
				await t.sec(0.1)
				var past := maxf(0.1, float(Engine.get_physics_frames() - tick) / Engine.physics_ticks_per_second)  # на занятой машине между взглядами проходит больше
				tick = Engine.get_physics_frames()
				for q: Person in F.seize.men:
					var at := ship.to_local(q.global_position)
					if was.has(q):
						jump = maxf(jump, at.distance_to(was[q]) - maxf(0.0, past - 0.1) * 2.0)
						walk += at.distance_to(was[q])
					was[q] = at
					least = minf(least, q.global_position.distance_to(P.global_position))
				if P.vehicle == null:
					break
			t.ok(P.vehicle == null, "оттащили от штурвала: подошли на %.1f м, прошли %.1f м, самый длинный шаг %.2f м" % [least, walk, jump])
			t.ok(jump < 1.2, "шли, а не прыгали")
			t.ok(ship.moored, "судно на якоре")
			await t.sec(1.0)
		t.ok(tr.get("foe", false), "второй раз - драка")
		tr.foe = false
		F.seize.book.clear()
		P.health = 100.0
	if only.contains("a"):
		await t.sec(1.0)
		P.global_position = ship.global_transform * Mate.on_deck(ship, Vector3(0, 0, 1.0)) + Vector3(0, 0.3, 0)
		tr.t = 0.0
		var hauled := 0.0
		var from := ship.global_position
		var gone_early := false
		for i in 900:
			await t.sec(0.1)
			var k := 0
			for q: Variant in H._men.get(tr.id, []):
				if is_instance_valid(q) and (q as Person).state == "work" and not ship.weigh.is_empty() and ship.to_local((q as Person).global_position).distance_to(ship.weigh.at) < 4.0:
					k += 1
			hauled += k * 0.1
			gone_early = gone_early or ship.moored == false and hauled < 1.0
			if ship.global_position.distance_to(from) > 8.0:
				break
		t.ok(hauled > 3.0 and not gone_early, "якорь выбирали руками: %.0f человеко-секунд, до этого стояли" % hauled)
		t.ok(ship.global_position.distance_to(from) > 8.0, "и пошли: %.0f м, leg %s, якорь %s, трап %d %s" % [ship.global_position.distance_to(from), tr.leg, ship.moored, ship.side_ladder.pieces.size() if ship.side_ladder else -1, ship.side_ladder._job if ship.side_ladder else ""])
		await t.till(func() -> bool: return ship.side_ladder == null or ship.side_ladder.pieces.is_empty(), 40.0)
		t.ok(ship.side_ladder == null or ship.side_ladder.pieces.is_empty(), "трап подняли")
	if only.contains("s"):
		# Носом туда, где на сорок метров вперёд глубоко: мель тут ни при чём.
		var best := -INF
		var turn := 0.0
		for i in 24:
			var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0)
			var least := INF
			for m in range(0, 45, 5):
				least = minf(least, Seaway.depth(ship.global_position + d * m))
			if least > best:
				best = least
				turn = TAU * i / 24.0
		ship.global_basis = Basis(Vector3.UP, turn)
		await t.sec(1.0)
		var fw := -ship.global_basis.z
		P.deck = null
		var o := ship.global_position + fw * (ship._len * 0.5 + 6.0)
		P.global_position = Vector3(o.x, G.world.water_level(o.x, o.z) - 1.3, o.z)
		await t.sec(0.5)
		H.trips.clear()
		ship.moored = false
		var from := ship.global_position
		for i in 120:
			await t.sec(0.1)
			ship.apply_central_impulse((fw * 2.5 - ship.linear_velocity * Vector3(1, 0, 1)) * ship.mass * 0.3)
		var me := ship.to_local(P.global_position)
		t.ok((ship.global_position - from).dot(fw) > 12.0, "пловец у носа судно не держит: прошло %.0f м" % (ship.global_position - from).dot(fw))
		t.ok(absf(me.x) > ship._wide * 0.25 or absf(me.z) > ship._len * 0.45 or me.y < -1.0, "и сквозь борт не попал: %s в воде %s" % [me.snappedf(0.1), P.in_water])
