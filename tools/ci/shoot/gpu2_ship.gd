extends RefCounted
func eye(t: Node, v: Vehicle, e: Vector3, to: Vector3, n: String) -> void:
	var P := G.player
	P.set_physics_process(false)
	var a := v.global_transform * e
	P.global_position = a - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := v.global_transform * to - a
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(1.5)
	await t.shot(n)
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	var A := "gpu2n_" if ResourceLoader.exists("res://shaders/melt.gdshader") else "gpu2o_"
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 2
	Options.smooth(2)
	G.sky.apply_quality()
	t.get_tree().root.scaling_3d_scale = 0.75
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.sky.wind = 0.15
	var P := G.player
	var ids: Vector3 = f
	G.sky.set_weather("clear", 9.0)
	P.set_physics_process(false)
	# Деревня вечером у костра.
	G.sky.time = 3.90
	P.global_position = Vector3(ids.x + 6.0, G.world.top(ids.x + 6.0, ids.z + 5.0), ids.z + 5.0)
	P.reset_physics_interpolation()
	P.yaw = atan2(6.0, 5.0)
	P.pitch = -0.08
	await t.sec(8.0)
	await t.shot(A + "eve")
	G.sky.time = 3.42
	var sea: Vector3 = Y._sea()
	P.global_position = sea + Vector3(0, 12, 24)
	await t.sec(6.0)
	var v: Vehicle = Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
	await t.sec(9.0)
	v.freeze = true
	P.health = 100.0
	var L := v._len
	var s := 1.0
	for p: Build.Piece in v.parts:
		if p.item == "helm":
			s = signf(p.xf.origin.z)
	var main: float = Berth.levels(v)[-1].y
	var W := v._wide
	await eye(t, v, Vector3(W * 0.5 + 12.0, main + 5.0, s * L * 0.5), Vector3(0, main + 1.0, 0), A + "ship1")
	await eye(t, v, Vector3(W * 0.2, main + 2.2, -s * L * 0.2), Vector3(0, main + 1.5, s * L * 0.3), A + "ship2")
	print("ГОТОВО ship")
