extends RefCounted
var v: Vehicle
var pre := "sbc"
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
	G.sky.wind = 0.25
	var sea: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 14)
	await t.sec(6.0)
	for k: String in ["boat", "sailboat", "dinghy", "sloop", "longboat", "cutter"]:
		for p: Build.Piece in Shipwright.parts(k):
			var f_ := str(p.data.get("form", ""))
			if f_ in ["thwart", "oars", "lock", "rudder", "kit"] or p.item in ["mast", "hatchnet", "helm"]:
				print("   ", k, " ", f_ if f_ else p.item, " x ", snappedf(p.xf.origin.x, 0.01), " y ", snappedf(p.xf.origin.y, 0.01), " ", p.data.get("half", ""), " ", p.data.get("drop", ""), " ", p.data.get("lay", ""), " ", p.data.get("leg", ""), " ", p.size.snappedf(0.01), (p.data.list as Array).map(func(q_: Array) -> Array: return [q_[0], q_[1], q_[2], q_[3]]) if f_ == "kit" else "")
	for k: String in ["dinghy", "sloop", "longboat", "cutter", "boat", "sailboat"]:
		P.set_physics_process(false)
		P.global_position = sea + Vector3(0, 8, 14)
		v = Shipwright.spawn(k, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.3, 0)))
		await t.sec(9.0)
		P.health = 100.0
		var L := v._len
		var W := v._wide
		print("СУДНО ", k, " len ", snappedf(L, 0.01), " wide ", snappedf(W, 0.01), " y ", snappedf(v.global_position.y, 0.01), " масса ", int(v.mass), " пар ", v.rows.size())
		for p: Build.Piece in v.rig.spars + v.rig.lines:
			if p.data.has("sail"):
				p.data.up = 1.0
		await t.sec(1.5)
		v.freeze = true
		var q := maxf(L, 6.0) / 7.0
		var hi := 1.6 + (1.8 * q if not v.rig.spars.is_empty() else 0.0)
		await eye(t, Vector3(8.5 * q, 2.6 * q, -2.0 * q), Vector3(0, hi, 0), "%s_%s_side" % [pre, k])
		await eye(t, Vector3(-4.6 * q, 3.0 * q, 7.2 * q), Vector3(0, hi * 0.9, 0), "%s_%s_stern" % [pre, k])
		await eye(t, Vector3(0.35, 2.7, L * 0.5 + 0.2), Vector3(0, 0.6, -L * 0.25), "%s_%s_in" % [pre, k])
		await eye(t, Vector3(4.2 * q, 3.4 * q, -5.0 * q), Vector3(0, 0.8, 0), "%s_%s_bow" % [pre, k])
		await eye(t, Vector3(-0.2, 2.5, L * 0.5 - 1.6), Vector3(0.9, 1.3, L * 0.5 - 0.3), "%s_%s_aft" % [pre, k])
		await eye(t, Vector3(0.0, 2.6, -L * 0.12), Vector3(0, 0.5, -L * 0.36), "%s_%s_nose" % [pre, k])
		v.freeze = false
		v.moored = false
		if not v.rows.is_empty():
			var b: Build.Piece = null
			for p in v.parts:
				if p.data.get("form", "") == "thwart" and absf(float(p.data.x) - float(v.rows[0].piece.data.at)) < 0.1:
					b = p
			for p: Build.Piece in v.rig.spars + v.rig.lines:
				if p.data.has("sail"):
					p.data.up = 0.0
			v.board(v.piece_at(v.shape_owner_get_shape_index(b.owner_id, 0)))
			P.set_physics_process(true)
			P.yaw = 0.0
			P.pitch = -0.30
			P.stick = Vector2(0, -1)
			await t.sec(4.0)
			await t.shot("%s_%s_row" % [pre, k])
			P.stick = Vector2.ZERO
			P.leave_vehicle()
			P.set_physics_process(false)
		v.lost = true
		v.queue_free()
		await t.sec(0.5)
	print("ГОТОВО ", pre)
