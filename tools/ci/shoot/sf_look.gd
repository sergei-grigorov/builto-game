extends RefCounted
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 60.0)
	var R: RefCounted = load("res://tests/run_figures.gd").new()
	R.T = t
	await R._board("indiaman", 120)
	var v: Vehicle = R.v
	var top := 0.0
	for l: Dictionary in Berth.levels(v):
		top = maxf(top, float(l.y))
	R._eye(Vector3(v._wide * 0.5 + 9.0, top + 5.0, 12.0), Vector3(0, top - 1.0, 0))
	await t.till(func() -> bool: return R._ours() != null and R._ours().look.is_empty() and R._ours().hands.all(func(h: Deckhands.Hand) -> bool: return h.duty != ""), 90.0)
	await t.sec(3.0)
	await t.shot("sf_side")
	R._eye(Vector3(v._wide * 0.5 + 34.0, top + 8.0, 20.0), Vector3(0, top, 0))
	await t.sec(2.0)
	await t.shot("sf_far")
	var c: Deckhands.Crewed = R._ours()
	var deck: Vector3 = c.free[c.lv.size() - 2][0] if not (c.free[c.lv.size() - 2] as Array).is_empty() else Vector3(0, top, 0)
	R._eye(Vector3(0, deck.y + 1.7, v._len * 0.25), Vector3(0, deck.y + 1.0, -v._len * 0.3))
	await t.sec(5.0)
	await t.shot("sf_deck")
	for i in c.lv.size():
		if (c.free[i] as Array).size() > 12 and not G.folk.deckhands._open(c, c.free[i][0]):
			R._eye(Vector3(0.3, float(c.lv[i].y) + 1.6, v._len * 0.2), Vector3(0, float(c.lv[i].y) + 1.2, -v._len * 0.3))
			await t.sec(4.0)
			await t.shot("sf_low%d" % i)
	# Все позы в ряд: слева фигурка вблизи, ею же и меряем, как лежат кости.
	R._eye(Vector3(v._wide * 0.5 + 30.0, 5.0, 0), Vector3(v._wide * 0.5 + 40.0, 3.0, 0))
	var host := Figures.Host.new(v, AABB(Vector3(-200, -50, -200), Vector3(400, 100, 400)))
	var figs := []
	var home: Dictionary = G.folk.villages.values()[0]
	for i in Figures.POSES.size():
		for k in 2:
			var h := Figures.Fig.new()
			h.look = Figures.look(home, 5000 + i, "sailor", "sailor")
			h.pose = Figures.POSES[i]
			h.at = Vector3(v._wide * 0.5 + 37.0 + k * 0.1, 4.6 - 2.3 * k, (i - 7.5) * 0.95)
			h.yaw = PI * 0.5 + 0.5
			h.phase = 0.3
			figs.append(h)
	host.fill(figs.filter(func(h: Figures.Fig) -> bool: return h.at.y > 3.5), Vector3(v._wide * 0.5 + 30.0, 5.0, 0))
	var far := Figures.Host.new(v, host.box)
	far.fill(figs.filter(func(h: Figures.Fig) -> bool: return h.at.y < 3.5), Vector3(500, 0, 0))
	await t.sec(0.6)
	await t.shot("sf_poses")
	host.free_all()
	far.free_all()
	R._eye(Vector3(v._wide * 0.5 + 9.0, top + 7.0, 12.0), Vector3(0, top + 3.0, 0))
	R.s.go = true
	await t.sec(40.0)
	await t.shot("sf_yards")
	R.s.go = false
	var o: Vector3 = await Y._flat(t)
	G.player.set_physics_process(true)
	await t.stand(o + Vector3(6, 0.4, 0))
	var P := G.player
	P.set_physics_process(false)
	for k in 40:
		P.global_position = t.ground(o.x + 6 + k * 0.5, o.z) + Vector3(0, 0.1, 0)
		await t.sec(0.17)
	P.yaw = PI * 0.5
	P.global_position += Vector3(4, 3.5, 5)
	P.pitch = -0.2
	await t.sec(1.0)
	await t.shot("sf_march")
	P.global_position = t.ground(o.x + 6, o.z) + Vector3(0, 0.1, 0)
	var who := Brain.spawn(home, 77, "farmer", P.global_position + P.look() * Vector3(1, 0, 1) * 5.0, Brain.new())
	await t.sec(2.0)
	who.set_physics_process(false)
	who._sk._met = true
	who._sk.near(5.0, 11.0)
	await t.sec(1.0)
	who._sk.near(20.0, 11.0)
	await t.sec(0.2)
	await t.shot("sf_melt")
	print("ГОТОВО sf_look")
