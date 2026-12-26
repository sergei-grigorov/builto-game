extends RefCounted
func eye(t: Node, a: Vector3, b: Vector3, n: String, wait := 2.0) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = a - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := b - a
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(wait)
	await t.shot(n)
func go(t: Node, f0: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	G.sky.wind = 0.3
	var R: RefCounted = load("res://tests/run_dockside.gd").new()
	R.T = t
	R.Y = Y
	var w: Dictionary = await R._city(true)
	if w.is_empty():
		return
	var D := G.folk.dockside
	D._next[w.id] = 1e9
	for q: Dictionary in D.ships_at(w.id):
		G.folk.harbor.trips.erase(q)
		(q.ship as Vehicle).lost = true
		(q.ship as Vehicle).queue_free()
	D.far.clear()
	var f := G.arr_xf(w.port.xf)
	await t.put(f * Vector3(0, 1.5, 4.0))
	await t.sec(4.0)
	var spots := {}
	for plan: String in ["k/liner74", "k/indiaman3", "k/fluyt", "k/brig", "k/snow", "k/galliot", "k/hoy"]:
		var c := Traders.of(plan)
		var s := D.place(w, c.l, c.wide, c.deep)
		print("СУДНО ", plan, " место ", s.get("slot", "нет"))
		if s.is_empty():
			continue
		var u := Time.get_ticks_msec()
		var v := Traders.spawn(plan, Dockside._pose(s, plan))
		v.set_meta("plan", plan)
		v.position = Dockside._on_water(v.position, plan)
		Dockside.still(v)
		var q := D._trip(D._owner(w), w, v, plan, s)
		D._stock(q, v)
		D._goods(q, v)
		spots[plan] = v
		print("  собрано за ", Time.get_ticks_msec() - u, " мс, деталей ", v.parts.size(), " линия ", Traders.line(plan))
		await t.sec(1.0)
	await t.sec(30.0)
	await eye(t, f * Vector3(0, 1.7, 5.5), f * Vector3(0, 3.0, -30.0), "v_quay")
	await eye(t, f * Vector3(float(w.port.len) * 0.5, 14.0, 20.0), f * Vector3(0, 0.0, -50.0), "v_town")
	await eye(t, f * Vector3(-20.0, 45.0, 60.0), f * Vector3(0, 0.0, -60.0), "v_above", 4.0)
	var tip := G.vec(w.port.tip)
	await eye(t, tip + Vector3(0, 1.8, 0) - (tip - G.vec(w.port.root)).normalized() * 9.0, tip + (tip - G.vec(w.port.root)).normalized() * 12.0 + Vector3(0, 2.0, 0), "v_pier")
	for plan: String in spots:
		var v: Vehicle = spots[plan]
		var n: String = plan.trim_prefix("k/")
		await eye(t, v.global_transform * Vector3(v._wide * 0.5 + v._len * 0.75, 3.0, v._len * 0.35), v.global_transform * Vector3(0, v._len * 0.18, 0), "v_" + n)
	await eye(t, f * Vector3(30.0, 6.0, -395.0), f * Vector3(0, 4.0, 0.0), "v_far", 6.0)
