extends RefCounted
func eye(t: Node, at: Vector3, to: Vector3, n: String, wait := 1.5) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	await t.sec(wait)
	await t.shot(n)
func go(t: Node, f: Vector3, _Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.hud.visible = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	P.set_physics_process(false)
	var o: Vector3 = f
	var i := 0
	for k: Array in [["cape", 0], ["cape", 1], ["trade", 0], ["izba", 1], ["creole", 0], ["burgher", 1]]:
		var s := Houses.stand(k[0], Transform3D(Basis.IDENTITY, Vector3(o.x + 12.0 + i * 15.0, G.world.top(o.x + 12.0 + i * 15.0, o.z + 12.0) + 1.2, o.z + 12.0)), "", k[1])
		P.global_position = s.inside - Vector3(0, 1.6, 0)
		await t.sec(9.0)
		if k[0] == "izba":
			for id: int in s.ids:
				var p: Build.Piece = G.build.parts.get(id)
				if p and p.item.begins_with("log"):
					var c := (s.box as AABB).get_center()
					var out := (p.xf.origin - c) * Vector3(1, 0, 1)
					P.global_position = p.xf.origin + out.normalized() * 3.0
					P.reset_physics_interpolation()
					P.camera.global_position = P.global_position + Vector3(0, 1.6, 0)
					Paint.put(p, "8a3626")
			P.global_position = s.inside - Vector3(0, 1.6, 0)
			await t.sec(4.0)
		await eye(t, s.inside, s.look, "m_house_%s%d_in" % k)
		await eye(t, (s.look as Vector3) + Vector3(0, 0.8, 0), s.inside, "m_house_%s%d_im" % k)
		await eye(t, (s.front as Vector3) + Vector3(0, 1, -3), (s.box as AABB).get_center() + Vector3(0, 1, 0), "m_house_%s%d_out" % k)
		await eye(t, (s.box as AABB).get_center() + Vector3(0.3, 0.2, 0), (s.box as AABB).get_center() + Vector3(0, 4, -1.5), "m_house_%s%d_top" % k)
		i += 1
