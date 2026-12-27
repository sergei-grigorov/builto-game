extends RefCounted
## Судно деревни разворачивают на месте шестами: нос над отмелью, дорога за кормой. Кадры с 3-4 м, пока люди упираются, и общий.
## Место ищут настоящее, у берега деревни: под судном шест до дна достаёт, а впереди мелко. Ничего не подкладывают и не ускоряют.


func eye(at: Vector3, to: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.velocity = Vector3.ZERO
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))


## Где нос встанет над отмелью, а за кормой вода: [место, куда нос]. need - сколько воды судну нужно, l - длина.
func spot(c: Vector3, l: float, need: float) -> Array:
	for r in range(0, 180, 6):
		for i in 24:
			var p := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			var here := Seaway.depth(p)
			if here < need + 0.6 or here > 4.2:
				continue
			for k in 16:
				var a := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
				# Впереди мелко, но под самим судном чисто: развернуться есть где.
				if Seaway.depth(p + a * (l * 0.5 + 9.0)) > need + 0.4:
					continue
				var clear := true
				for j in 12:
					clear = clear and Seaway.depth(p + a.rotated(Vector3.UP, j * TAU / 12.0) * (l * 0.5 + 0.5)) > need + 0.2
				for q: float in [12.0, 18.0, 24.0, 30.0]:
					clear = clear and Seaway.depth(p - a * q) > need + 0.5
				if clear:
					return [Vector3(p.x, G.world.water_level(p.x, p.z) + 0.1, p.z), a]
	return []


func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	G.hud.visible = false
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = floorf(G.sky.time) + 1.40
	var F := G.folk
	var H := F.harbor
	var v: Dictionary = {}
	var w: Dictionary = {}
	var got: Array = []
	for q: Dictionary in F.around(P.global_position, 8):
		if v.is_empty() and q.style != "tent" and F._shore(q) and Harbor.water(q, 14.0) > 1.9:
			var here := spot(Harbor.dock(q, 11.5), 12.3, 1.15)
			print("деревня ", q.name, ", отмель рядом с глубиной: ", not here.is_empty())
			if here.is_empty():
				continue
			for o: Dictionary in F.around(q.p, 3):
				if v.is_empty() and o.id != q.id and F._shore(o) and not Harbor.fairway(Harbor.dock(q, 11.5), Harbor.dock(o, 11.5), 1.2).is_empty():
					v = q
					w = o
					got = here
	if v.is_empty():
		print("НЕТ деревень с отмелью, между которыми пройдёт тендер. ГОТОВО x_turn")
		return
	Ages.hurry(v)
	Ages.hurry(w)
	var at := Harbor.dock(v, 11.5)
	P.set_physics_process(false)
	eye(at + Vector3(0, 12, 0), at + Vector3(4, 0, 0))
	await t.sec(4.0)
	await t.till(func() -> bool: return G.terrain._running == 0 and G.terrain._want.is_empty(), 60.0)
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and G.flat((n as Vehicle).global_position - at).length() < 110.0:
			(n as Vehicle).lost = true
			n.queue_free()
	await t.sec(0.5)
	var ship := Shipwright.spawn("cutter", Transform3D(Basis(Vector3.UP, float(v.shore[2])), at), 3)
	ship.folk = str(v.id)
	ship.moored = true
	await t.sec(4.0)
	print("ПЕРЕД РЕЙСОМ бродит по счёту %s, физика %s, рейсов %s" % [ship.has_meta("tramp"), ship.is_physics_processing(), H.trips.map(func(q: Dictionary) -> bool: return q.get("tramp", false))])
	H.trips.clear()
	if not H.set_out(v, w, ship):
		print("НЕТ рейса: ", v.name, " - ", w.name, ". ГОТОВО x_turn")
		return
	var tr: Dictionary = H.trips[-1]
	F.freight._clock(F.freight.of_trip(tr), 9.0)
	tr.t = 0.0
	await t.sec(3.0)
	var p: Vector3 = got[0]
	var a: Vector3 = got[1]
	eye(p + a.rotated(Vector3.UP, 1.2) * 12.0 + Vector3(0, 5.0, 0), p)
	ship.global_position = p
	await t.sec(1.0)
	await t.till(func() -> bool: return G.terrain.loaded(p) and G.terrain._running == 0 and G.terrain._want.is_empty(), 60.0)
	ship.moored = false
	ship.weigh = {}
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO
	ship.global_transform = Transform3D(Basis.looking_at(a, Vector3.UP), p)
	ship.reset_physics_interpolation()
	var aft := p - a * 30.0
	tr.leg = "out"
	tr.off = G.arr(p)
	tr.hail = 0.0
	tr.stuck = 0.0
	tr.astern = 0.0
	tr.look = 900.0
	tr.way = [G.arr(aft)] + (tr.back as Array).slice(0, 1)
	eye(p + a.rotated(Vector3.UP, 1.2) * 12.0 + Vector3(0, 5.0, 0), p)
	var from := ship.global_rotation.y
	var ok: bool = await t.till(func() -> bool: return ship.deck_line != null and ship.deck_line.count() > 0, 40.0)
	print("МЕСТО ", p, " глубина %.1f, впереди %.1f, длина %.1f, осадка %.1f, у шестов %s, на борту %d, на плаву %s" % [Seaway.depth(p), Seaway.depth(p + a * (ship._len * 0.5 + 9.0)), ship._len, float(tr.need), ok, H._hands_on(tr), ship._afloat])
	for i in 12:
		var l := ship.deck_line
		var fw := -ship.global_basis.z
		var c := ship.global_position
		# Кто сейчас стоит у шеста: [место, куда упирается], в осях судна.
		var men := []
		if l and l.kind != "line":
			for k: int in l._on:
				if Time.get_ticks_msec() - int(l._on[k]) < 700:
					men.append([l._spots[k].at, l._spots[k].get("out", Vector3.RIGHT * signf((l._spots[k].at as Vector3).x + 0.001))])
		var one: Array = men[i / 4 % men.size()] if not men.is_empty() else [Vector3(ship._wide * 0.36, 1.0, -ship._len * 0.3), Vector3.RIGHT]
		var post: Vector3 = one[0]
		var out: Vector3 = one[1]
		match i % 4:
			0:  # из-за борта, 4 м: человек, руки и шест до воды
				eye(ship.global_transform * (post + out * 4.2 + Vector3(0, 1.3, 1.6 if post.z < 0.0 else -1.6)), ship.global_transform * (post + out * 0.9 + Vector3(0, 0.5, 0)))
			1:  # с палубы, 3 м, сбоку от него
				eye(ship.global_transform * (post + out * 0.9 + Vector3(0, 2.1, 2.7 if post.z < 0.0 else -2.7)), ship.global_transform * (post + out * 0.2 + Vector3(0, 0.9, 0)))
			2:  # сверху вдоль шеста: видно, как уходит в воду до дна
				eye(ship.global_transform * (post + out * 3.0 + Vector3(0, 2.4, 2.0 if post.z < 0.0 else -2.0)), ship.global_transform * (post + out * 1.6 + Vector3(0, -0.6, 0)))
			3:  # всё судно, 12 м: паруса полощут, шесты с двух бортов
				eye(c + ship.global_basis * out * 11.0 + fw * 5.0 + Vector3(0, 5.0, 0), c + Vector3(0, 1.6, 0))
		await t.sec(0.35)
		print("КАДР x_turn_%d: парус растравлен на %.2f, дела у команды %s, у шестов %d, разворот на месте %s, повернули на %.2f рад, крутит %.3f рад/с, ход %.2f, корпус над водой %.2f, спускают кормой %.1f, на мели %.3f" % [i, ship.rig._ease, (H._men.get(tr.id, []) as Array).map(func(q: Variant) -> String: return "%s/%s" % [(q as Person).state, (q as Person).brain.task] if is_instance_valid(q) and (q as Person).brain else "-"), ship.deck_line.count() if ship.deck_line else 0, tr.get("spin", false), angle_difference(from, ship.global_rotation.y), ship.angular_velocity.y, G.flat(ship.linear_velocity).length(), ship.global_position.y - G.water.level(ship.global_position), float(tr.get("astern", 0.0)), float(tr.stuck)])
		for n: Node in t.get_tree().root.find_children("*", "", true, false):
			if n is Person and (n as Person).global_position.distance_to(c) < 30.0 and G.water.level((n as Person).global_position) > (n as Person).global_position.y + 0.3:
				var q := n as Person
				print("  В ВОДЕ ", q.name, " ", q.state, "/", q.brain.task if q.brain else "-", ", кто ведёт ", (q.brain.get_script() as Script).get_global_name() if q.brain else "никто", ", наш рейс ", q in (H._men.get(tr.id, []) as Array), ", в осях судна ", ship.to_local(q.global_position).snappedf(0.1))
		await t.shot("x_turn_%d" % i)
		await t.sec(1.4)
	P.set_physics_process(true)
	print("ГОТОВО x_turn")
