extends RefCounted
func face(p: Vector3) -> void:
	var P := G.player
	var d: Vector3 = p - P.global_position - Vector3(0, P._eye, 0)
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 1.4
	var v: Dictionary = G.folk.around(G.player.global_position, 1, true)[0]
	await t.stand(t.open((v.fire as Vector3) + Vector3(7, 0, 4)))
	await t.sec(14.0)
	var P := G.player
	var free := G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.guest and not q.kid and not q.dead and q.index != Elder.chief(v))
	free.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_to(P.global_position) < b.global_position.distance_to(P.global_position))
	var q: Person = free[0]
	print("ЛЮДЕЙ ", free.size())
	q.hurt(999.0, q.global_position, null)
	var r: Farewell.Rite = G.folk.farewell.list[0]
	P.set_physics_process(false)
	var last := ""
	var n := 0
	var end := Time.get_ticks_msec() + 900000
	while is_instance_valid(r) and r.stage != "left" and Time.get_ticks_msec() < end:
		var side := r.global_basis.x * 2.6 + r.global_basis.z * 1.6 + Vector3(0, 1.3, 0)
		if r.slot >= 0 and r.stage in ["lower", "fill", "cross", "stand"]:
			side = r._spot.basis.x * 3.6 + r._spot.basis.z * 3.4
		var c: Vector3 = r._spot.origin if r.stage in ["lower", "fill", "cross", "stand"] else r.global_position
		var at := c + side
		at.y = G.world.top(at.x, at.z) + (0.05 if r.stage != "carry" else 1.2)
		P.global_position = at
		P.reset_physics_interpolation()
		face(c + Vector3(0, 0.6, 0))
		if r.stage != last:
			last = r.stage
			n = 0
			print("ЭТАП ", last)
		if last == "carry" and n >= 2:
			Engine.time_scale = 6.0
		else:
			Engine.time_scale = 1.0
		await t.sec(1.1 if last in ["lay", "lower", "cross"] else 3.0)
		if is_instance_valid(r) and r.stage == last and n < 3:
			await t.shot("x_bier_%s_%d" % [last, n])
			n += 1
	print("ГОТОВО x_bier")
