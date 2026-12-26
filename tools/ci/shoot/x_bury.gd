extends RefCounted
var R: RefCounted
func face(p: Vector3) -> void:
	var P := G.player
	var d: Vector3 = p - P.global_position - Vector3(0, P._eye, 0)
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
func follow(t: Node, s: Squad, tag: String, limit: int) -> void:
	var P := G.player
	P.set_physics_process(false)
	var r: Farewell.Rite = s.burial.of(s.burial.list[0].id)
	var last := ""
	var n := 0
	var end := Time.get_ticks_msec() + limit * 1000
	while is_instance_valid(r) and not (r.stage == "left") and Time.get_ticks_msec() < end:
		var sea := r._deck != null and is_instance_valid(r._deck)
		var c := r.global_position
		var at := Vector3.ZERO
		if sea:
			var D := r as Burial.Deck
			var l: Vector3 = r.transform.origin
			var o := l + Vector3(-D._side * 2.6, 0, 3.0)
			o = Mate.on_deck(r._deck, o)
			at = r._deck.global_transform * (o + Vector3(0, 0.35, 0))
		else:
			if r.stage in ["lower", "fill", "cross", "stand"]:
				c = r._spot.origin
			at = c + Vector3(2.8, 0, 2.6)
			at.y = G.world.top(at.x, at.z) + 0.5
		P.global_position = at
		P.reset_physics_interpolation()
		face(c + Vector3(0, 0.5, 0))
		if r.stage != last:
			last = r.stage
			n = 0
			print("ЭТАП ", tag, " ", last, " ", r.broke)
		await t.sec(0.9 if last in ["lay", "lower", "cross", "tip", "word", "sew"] else 2.0)
		if is_instance_valid(r) and r.stage == last and n < 3:
			await t.shot("x_bury_%s_%s_%d" % [tag, last, n])
			n += 1
	P.set_physics_process(true)
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.15
	G.sky.time = floorf(G.sky.time) + 1.4
	R = load("res://tests/run_order.gd").new()
	R.Y = Y
	R.vil = G.folk.around(G.player.global_position, 1)[0]
	var s: Squad = await R.fresh(t, 6)
	G.sky.time = floorf(G.sky.time) + 1.4
	for m: Dictionary in s.mates:
		m.job = "follow"
	await t.sec(3.0)
	var q := s.person(s.mates[0])
	q.hurt(999.0, q.global_position, null)
	await follow(t, s, "land", 420)
	print("СУША ГОТОВА")
	await R.fresh(t, 0)
	var got: Array = await R.ship(t)
	var c: Squad = got[1]
	c.go = false
	c.store["cloth"] = 3
	c.store["rope"] = 3
	c.store["stone"] = 3
	G.sky.time = floorf(G.sky.time) + 1.4
	var o := c.person(c.mates[2])
	o.hurt(999.0, o.global_position, null)
	await follow(t, c, "sea", 420)
	print("ГОТОВО x_bury")
