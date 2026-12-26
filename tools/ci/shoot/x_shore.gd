extends RefCounted
var R: RefCounted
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
	for q: Array in [["cloth", 6], ["rope", 12], ["stone", 6], ["bread", 60]]:
		c.store[q[0]] = q[1]
	G.sky.time = floorf(G.sky.time) + 1.36
	var film: RefCounted = load("res://tests/film.gd").new(t)
	# Сперва в море, потом на берег.
	for what: String in ["sea", "shore"]:
		G.sky.time = floorf(G.sky.time) + 1.36
		var o: Person = null
		for m: Dictionary in c.mates:
			if not m.role in ["helm", "look"] and c.person(m) and c._aboard(c.person(m)):
				o = c.person(m)
		if o == null:
			break
		o.hurt(999.0, o.global_position, null)
		var id: int = c.burial.list[-1].id
		c.burial.list[-1].ask = what
		await film.rite(func() -> Farewell.Rite: return c.burial.of(id), what, 900 if what == "sea" else 1500)
		print("ГОТОВ ", what)
	var k := Skipper.new()
	G.folk.add_child(k)
	k.home = G.folk.seas
	k.launch(c.vessel.global_position + (c.vessel.global_position - c.bank()).normalized() * 45.0, c.vessel)
	k._wait = 900.0
	k._said = true
	await t.sec(5.0)
	if k.men.size() > 2 and is_instance_valid(k.men[2]):
		film.look(k.v.global_position, 12.0)
		k.men[2].hurt(999.0, k.men[2].global_position, null)
		await t.sec(1.0)
		await film.rite(func() -> Farewell.Rite:
			for x in G.folk.farewell.list:
				if is_instance_valid(x) and x is Shipmates:
					return x
			return null, "far", 240)
	print("ГОТОВО x_shore")
