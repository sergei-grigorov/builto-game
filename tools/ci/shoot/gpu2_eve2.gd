extends RefCounted
func say(what: String, c: Vector3) -> void:
	var eye := G.player.camera.global_position
	var list := []
	for g: Glow in Glow.all:
		var d := g.global_position.distance_to(eye)
		if d < 40.0:
			list.append("%.0fм сила %.2f даль %.0f %s" % [d, g.power, g.reach, "виден" if g.is_visible_in_tree() else "спрятан"])
	var mats := []
	for k: Vector3i in G.terrain._chunks:
		var q: Dictionary = G.terrain._chunks[k]
		var all: Array = [q.mi]
		for p: Vector3i in q.parts:
			all.append(q.parts[p].mi)
		for mi: Variant in all:
			if mi != null and is_instance_valid(mi) and (mi as MeshInstance3D).mesh != null:
				var box: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
				if box.grow(0.5).has_point(Vector3(c.x, G.world.top(c.x, c.z), c.z)):
					mats.append("%s %s" % ["видна" if (mi as MeshInstance3D).visible else "скрыта", (mi as MeshInstance3D).mesh.get_meta("mats", [])])
	print("ЧТО ", what, " время %.2f ночь %.2f глаз %s середина %s" % [G.sky.time, G.sky.night, eye.snappedf(0.1), c.snappedf(0.1)])
	print("  ОГНИ ", list)
	print("  ЗЕМЛЯ ", mats, " кадров ", Engine.get_process_frames())
func ready(c: Vector3) -> bool:
	for k: Vector3i in G.terrain._chunks:
		var q: Dictionary = G.terrain._chunks[k]
		var all: Array = [q.mi]
		for p: Vector3i in q.parts:
			all.append(q.parts[p].mi)
		for mi: Variant in all:
			if mi != null and is_instance_valid(mi) and (mi as MeshInstance3D).mesh != null and (mi as MeshInstance3D).visible:
				if ((mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()).grow(0.5).has_point(Vector3(c.x, G.world.top(c.x, c.z), c.z)):
					return true
	return false
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	var A: String = "gpu2e_" + str(OS.get_environment("GITHUB_RUN_ID")).right(4) + "_"
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 2
	Options.smooth(2)
	G.sky.apply_quality()
	t.get_tree().root.scaling_3d_scale = 0.75
	G.sky.set_weather("clear", 9.0)
	var P := G.player
	P.set_physics_process(false)
	P.global_position = Vector3(f.x + 6.0, G.world.top(f.x + 6.0, f.z + 5.0), f.z + 5.0)
	P.reset_physics_interpolation()
	P.yaw = atan2(6.0, 5.0)
	P.pitch = -0.08
	for i in 90:
		if ready(f) and ready(P.global_position):
			break
		await t.sec(1.0)
	await t.sec(10.0)
	G.sky.time = 3.90
	await t.sec(3.0)
	await t.shot(A + "before")
	# Пять факелов вокруг игрока: раньше костёр оставался без места и гас.
	var lamps := []
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		lamps.append(Glow.make(G.game, Color(1.0, 0.72, 0.38), 8.0, 1.3, P.global_position + Vector3(cos(a) * 2.6, 1.6, sin(a) * 2.6)))
	for i in 4:
		await t.shot(A + "lamps%d" % i)
		say("факелы %d" % i, f)
	await t.sec(3.0)
	G.sky.time = 3.90
	await t.shot(A + "lamps9")
	say("факелы", f)
	for l: Glow in lamps:
		l.queue_free()
	await t.sec(3.0)
	await t.shot(A + "after")
	say("без них", f)
	print("ГОТОВО eve ", A)
