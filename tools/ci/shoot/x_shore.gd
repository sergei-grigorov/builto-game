extends RefCounted
var R: RefCounted
func face(p: Vector3) -> void:
	var P := G.player
	var d: Vector3 = p - P.global_position - Vector3(0, P._eye, 0)
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
func follow(t: Node, get_r: Callable, tag: String, limit: int) -> void:
	var P := G.player
	P.set_physics_process(false)
	var last := ""
	var n := 0
	var end := Time.get_ticks_msec() + limit * 1000
	while Time.get_ticks_msec() < end:
		var r: Farewell.Rite = get_r.call()
		if r == null or r.stage == "left":
			break
		var c := r.global_position
		var at := Vector3.ZERO
		var deck: Vehicle = r._deck if is_instance_valid(r._deck) else null
		if deck and r.stage in ["hoist", "embark", "ride", "tip", "stow", "word", "bridge"]:
			var side := signf((deck.global_transform.affine_inverse() * c).x)
			at = deck.global_transform * Vector3(side * (deck._wide * 0.5 + 6.5), 2.6, deck.global_transform.affine_inverse().basis.z.z * 0.0 + (deck.global_transform.affine_inverse() * c).z + 5.0)
			if r.stage == "ride":
				at = c + Vector3(4.5, 2.2, 3.5)
			at.y = maxf(at.y, G.water.level(at) + 1.2)
		elif deck:
			var l: Vector3 = deck.global_transform.affine_inverse() * c
			var o := Mate.on_deck(deck, l + Vector3(-signf(l.x) * 2.4, 0, 3.0))
			at = deck.global_transform * (o + Vector3(0, 0.35, 0))
		else:
			if r.stage in ["lower", "fill", "cross", "stand"]:
				c = r._spot.origin
			at = c + Vector3(2.8, 0, 2.6)
			at.y = maxf(G.world.top(at.x, at.z), G.water.level(at)) + 0.6
		P.global_position = at
		P.reset_physics_interpolation()
		face(c + Vector3(0, 0.5, 0))
		if r.stage != last:
			last = r.stage
			n = 0
			print("ЭТАП ", tag, " ", last, " ", r.broke)
		await t.sec(1.0 if last in ["hoist", "embark", "lay", "lower", "cross", "tip", "word", "sew"] else 2.0)
		r = get_r.call()
		if r and r.stage == last and n < (4 if last in ["hoist", "embark", "ride"] else 2):
			await t.shot("x_shore_%s_%s_%d" % [tag, last, n])
			n += 1
	P.set_physics_process(true)
func go(t: Node, _f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.15
	R = load("res://tests/run_order.gd").new()
	R.Y = Y
	R.vil = G.folk.around(G.player.global_position, 1)[0]
	await R.fresh(t, 0)
	var got: Array = await R.ship(t)
	var c: Squad = got[1]
	c.go = false
	c.store["cloth"] = 3
	c.store["rope"] = 9
	c.store["stone"] = 3
	G.sky.time = floorf(G.sky.time) + 1.36
	var k := Skipper.new()
	G.folk.add_child(k)
	k.home = G.folk.seas
	k.launch(c.vessel.global_position + (c.vessel.global_position - c.bank()).normalized() * 45.0, c.vessel)
	k._wait = 900.0
	k._said = true
	await t.sec(5.0)
	var o := c.person(c.mates[2])
	o.hurt(999.0, o.global_position, null)
	c.burial.list[0].ask = "shore"
	var id: int = c.burial.list[0].id
	await follow(t, func() -> Farewell.Rite: return c.burial.of(id) if not c.burial.list.is_empty() else null, "own", 620)
	print("БЕРЕГ ГОТОВ")
	G.player.global_position = k.v.global_position + Vector3(9, 5, 9)
	await t.sec(2.0)
	var q: Person = k.men[2]
	if is_instance_valid(q):
		q.hurt(999.0, q.global_position, null)
		await t.sec(1.0)
		await follow(t, func() -> Farewell.Rite:
			for x in G.folk.farewell.list:
				if is_instance_valid(x) and x is Shipmates:
					return x
			return null, "far", 200)
	print("ГОТОВО x_shore")
