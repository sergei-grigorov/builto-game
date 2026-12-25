extends RefCounted
var v: Vehicle
func eye(t: Node, e: Vector3, to: Vector3, n: String, wait := 0.7) -> void:
	var P := G.player
	P.set_physics_process(false)
	var a := v.global_transform * e
	var b := v.global_transform * to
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
	P.global_position = sea + Vector3(0, 12, 24)
	await t.sec(6.0)
	for k: String in ["brig", "galleon"]:
		v = Shipwright.spawn(k, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
		await t.sec(9.0)
		v.freeze = true
		P.health = 100.0
		var L := v._len
		print("СУДНО ", k, " len ", L, " wide ", v._wide, " ярусы ", Berth.levels(v).map(func(l_: Dictionary) -> Array: return [snappedf(l_.y, 0.01), (l_.wide as Dictionary).size()]))
		for p: Build.Piece in v.parts:
			if p.item in ["helm", "door", "bed", "table", "chest", "stove"] or p.data.get("form", "") in ["balcony", "bulk"] or p.data.has("pane"):
				print("  ", p.item, " ", p.data.get("form", ""), " ", p.fix, " ", p.xf.origin.snappedf(0.1), " ", p.size.snappedf(0.1), " пан " if p.data.has("pane") else "", p.data.get("doors", ""), " ", p.data.get("y", ""))
		var s := 1.0
		for p: Build.Piece in v.parts:
			if p.item == "helm": s = signf(p.xf.origin.z)
		var T := Berth.levels(v)
		var main: float = T[-1].y
		var q := L / 17.0
		var W := v._wide
		await eye(t, Vector3(W * 0.5 + 9.0 * q, main + 4.0 * q, s * L * 0.55), Vector3(0, main + 1.0, s * L * 0.18), "lk_%s_1" % k)
		await eye(t, Vector3(-W * 0.5 - 5.0 * q, main + 1.6 * q, s * L * 0.36), Vector3(0, main + 0.4, s * L * 0.33), "lk_%s_2" % k)
		await eye(t, Vector3(0.6, main + 2.5 * q, s * (L * 0.5 + 6.5 * q)), Vector3(0, main + 0.6 * q, s * L * 0.4), "lk_%s_3" % k)
		await eye(t, Vector3(W * 0.2, main + 2.2, -s * L * 0.2), Vector3(0, main + 1.5, s * L * 0.3), "lk_%s_4" % k)
		if k == "brig":
			v.lost = true
			v.queue_free()
			await t.sec(0.5)
	print("ГОТОВО lk1")
