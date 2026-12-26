extends RefCounted
var v: Vehicle
func eye(t: Node, e: Vector3, to: Vector3, n: String, wait := 0.8) -> void:
	var P := G.player
	P.set_physics_process(false)
	var a := v.global_transform * Vector3(e.z, e.y, -e.x)
	var b := v.global_transform * Vector3(to.z, to.y, -to.x)
	P.global_position = a - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := b - a
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(wait)
	await t.shot(n)
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.sky.wind = 0.15
	var sea: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 14, 34)
	await t.sec(6.0)
	var k := "indiaman4"
	var c: Dictionary = Shipwright.PLANS[k]
	v = Shipwright.spawn(k, Transform3D(Basis.IDENTITY, sea + Vector3(0, -float(c.draw), 0)))
	await t.sec(14.0)
	v.freeze = true
	P.health = 100.0
	var L := float(c.l)
	var W := v._wide * 0.5
	var ds: Array = c.decks
	var tier: int = ds.size() - (2 if (c.zones as Array).size() == 5 else 1)
	var main := float(ds[tier - 1]) + 0.15
	var low := float(ds[tier - (c.tiers as Array).size()]) + 0.15
	print("СУДНО ", k, " y ", v.global_position.y, " прямо ", v.global_basis.y.y, " вода ", v.water, " масса ", v.mass, " тяжесть ", v.center_of_mass)
	print("ВЫЗОВЫ ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " треуг ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	await eye(t, Vector3(-L * 0.62, main + 5.0, L * 0.75), Vector3(0, main, 0), "indi_%s_1" % k)
	await eye(t, Vector3(0, main, L * 0.72), Vector3(0, main + 1.0, 0), "indi_%s_2" % k)
	await eye(t, Vector3(-L * 0.85, main + 2.0, L * 0.16), Vector3(-L * 0.4, main, 0), "indi_%s_3" % k)
	await eye(t, Vector3(L * 0.72, main + 2.0, L * 0.30), Vector3(L * 0.3, main - 1.0, 0), "indi_%s_4" % k)
	await eye(t, Vector3(L * 0.17, main + 1.65, 0.8), Vector3(-L * 0.2, main + 1.3, 0), "indi_%s_5" % k)
	await eye(t, Vector3(-L * 0.17, main + 4.3, 1.0), Vector3(L * 0.2, main + 0.5, 0), "indi_%s_6" % k)
	await eye(t, Vector3(L * 0.26, low + 1.65, 1.0), Vector3(-L * 0.2, low + 1.0, -1.0), "indi_%s_7" % k)
	await eye(t, Vector3(-L * 0.18, low + 1.65, 0.5), Vector3(-L * 0.10, low + 0.9, W * 0.95), "indi_%s_8" % k)
	await eye(t, Vector3(L * 0.66, main + 5.0, L * 0.16), Vector3(L * 0.47, main, 0), "indi_%s_9" % k)
	await eye(t, Vector3(L * 0.42 + 2.6, main + 1.65, 2.2), Vector3(L * 0.60, main + 0.6, 0), "indi_%s_10" % k)
	await eye(t, Vector3(L * 0.30, main + 1.65, 1.5), Vector3(L * 0.55, main + 0.9, 1.0), "indi_%s_11" % k)
	print("ГОТОВО indi_indiaman4")
