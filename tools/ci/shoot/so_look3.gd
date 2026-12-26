extends RefCounted
## Каждый дом каталога из настоящих деталей: спереди, у двери, внутри, сверху по лестнице
const IDS := ["terrace", "court", "timber", "guild", "dutch", "brick", "burgher"]
func eye(t: Node, e: Vector3, to: Vector3, n: String, wait := 1.0) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = e - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - e
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(wait)
	await t.shot(n)
func go(t: Node, _f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 90.0)
	G.sky.time = 3.42
	var c: Vector3 = await load("res://tests/run_houses.gd").field(t)
	for i in IDS.size():
		var id: String = IDS[i]
		G.sky.time = 3.42
		var s: Dictionary = Houses.stand(id, Transform3D(Basis.IDENTITY, c + Vector3(0, 0.45, 0)), "", i)
		await eye(t, s.front, c + Vector3(0, Houses.high(id) * 0.45, 0), "sh_%s_1" % id, 7.0)
		var h: Dictionary = s.home
		var door: Vector3 = c + Vector3(0, 0.45, 0) + (h.rooms[0].door as Vector3)
		await eye(t, door + Vector3(-1.7, 1.7, -4.2), door + Vector3(0.3, 1.3, 0), "sh_%s_2" % id)
		await eye(t, c + Vector3(float(h.w) * 0.5 + 5.0, 3.2, float(h.d) * 0.5 + 6.5), c + Vector3(0, Houses.high(id) * 0.45, 0), "sh_%s_3" % id)
		await eye(t, s.inside, s.look, "sh_%s_4" % id)
		var r: Dictionary = h.rooms[-1]
		if (r.c as Vector3).y > 2.0:
			var o := c + Vector3(0, 0.45, 0) + (r.c as Vector3)
			await eye(t, o + Vector3((r.half as Vector2).x * 0.7, 1.6, -(r.half as Vector2).y * 0.7), o + Vector3(-1.0, 0.7, 1.5), "sh_%s_5" % id)
		G.player.global_position = c + Vector3(0, 1.0, -18)
		for f: Fire in G.fires.list.duplicate():
			if f.global_position.distance_to(c) < 14.0:
				G.fires.drop(f)
		G.build.lifting = true
		for n: int in s.ids:
			if G.build.parts.has(n):
				G.build.remove(n)
		G.build.lifting = false
		await t.sec(1.0)
