extends RefCounted
func eye(t: Node, at: Vector3, to: Vector3, n: String, wait := 1.0) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	await t.sec(wait)
	await t.shot(n)
func go(t: Node, _f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.hud.visible = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 9, 22)
	await t.sec(4.0)
	for k: String in ["snow", "sloop", "barge", "ketch", "schooner"]:
		var v := Whole.spawn(Kinds.order(k), Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.2, 0)))
		v.moored = true
		await t.sec(12.0)
		v.freeze = true
		for z: float in [-0.30, 0.30]:
			var at := v.global_transform * Vector3(0, 0, z * v._len)
			at.y = G.water.level(at) + 0.7
			await eye(t, at, at + v.global_basis * Vector3(0.0, -0.9 if z < 0.0 else 0.2, signf(z) * 4.0), "m_ship_%s%d" % [k, int(z > 0.0)])
		await eye(t, v.global_transform * Vector3(v._wide * 0.5 + 8.0, 7.0, -v._len * 0.6), v.global_position + Vector3(0, 3, 0), "m_ship_%s2" % k)
		await eye(t, v.global_transform * Vector3(v._wide * 0.5 + 4.0, 3.0, v._len * 0.8), v.global_transform * Vector3(0, 1.0, v._len * 0.45), "m_ship_%s3" % k)
		v.queue_free()
		await t.sec(0.5)
