extends RefCounted
var v: Vehicle
func eye(t: Node, e: Vector3, to: Vector3, n: String, wait := 0.8) -> void:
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
	P.global_position = sea + Vector3(0, 14, 34)
	await t.sec(6.0)
	for k: String in ["brig", "frigate38", "liner74", "indiaman", "galleon"]:
		P.set_physics_process(false)
		P.global_position = sea + Vector3(0, 14, 34)
		v = Whole.spawn(Kinds.order(k), Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.8, 0)))
		await t.sec(12.0)
		v.freeze = true
		P.health = 100.0
		var L := v._len
		var W := v._wide
		var list := Boats.on(v)
		print("СУДНО ", k, " len ", snappedf(L, 0.1), " wide ", snappedf(W, 0.1), " шлюпки ", list.map(func(p: Build.Piece) -> Array: return [p.data.kind, p.data.how, p.xf.origin.snappedf(0.1)]))
		var boom: Build.Piece = null
		var side: Build.Piece = null
		var stern: Build.Piece = null
		for p: Build.Piece in list:
			if p.data.how == "boom": boom = p
			if p.data.how == "side" and side == null: side = p
			if p.data.how == "stern": stern = p
		var T := Berth.levels(v)
		var main: float = T[-1].y
		await eye(t, Vector3(W * 0.5 + L * 0.62, main + L * 0.16, -L * 0.18), Vector3(0, main + 1.5, 0), "sbh_%s_far" % k)
		if boom:
			var o: Vector3 = boom.xf.origin
			await eye(t, o + Vector3(W * 0.5 + 3.5, 3.0, 5.5), o, "sbh_%s_boom" % k)
			await eye(t, o + Vector3(0.9, -0.95, 6.6), o + Vector3(0, -0.5, 0), "sbh_%s_under" % k)
		if side:
			var o: Vector3 = side.xf.origin
			await eye(t, o + Vector3(signf(o.x) * 6.5, 1.6, 3.5), o, "sbh_%s_side" % k)
		if stern:
			var o: Vector3 = stern.xf.origin
			await eye(t, o + Vector3(3.6, 2.2, 6.0), o, "sbh_%s_stern" % k)
		v.lost = true
		v.queue_free()
		await t.sec(1.0)
	print("ГОТОВО sbg")
