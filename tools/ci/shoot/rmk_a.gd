extends RefCounted
var ids := []
var at := Vector3.ZERO
func clean() -> void:
	G.build.lifting = true
	for id: int in ids:
		if G.build.parts.has(id): G.build.remove(id)
	G.build.lifting = false
	ids.clear()
	for f: Fire in G.fires.list.duplicate():
		if f.global_position.distance_to(at) < 12.0: G.fires.drop(f)
func lay(list: Array) -> void:
	ids.append(G.build.add("block", Transform3D(Basis.IDENTITY, at - Vector3(0, 0.9, 0)), Vector3(11.0, 1.8, 10.0), {"folk": 1}, true))
	for q: Array in list:
		var x: Transform3D = Transform3D(Basis.IDENTITY, at) * (q[1] as Transform3D)
		var data: Dictionary = (q[3] as Dictionary).duplicate()
		data.folk = 1
		if data.has("fire"):
			var f := Rooms.kindle(q[0], x, data)
			f.ignite()
		else: ids.append(G.build.add(q[0], x, q[2], data, true))
func eye(t: Node, e: Vector3, to: Vector3, n: String) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.health = 100.0
	P.global_position = at + e - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - e
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(0.8)
	await t.shot(n)
func views(t: Node, h: Vector2, n: String, y := 0.06, dx := -0.05) -> void:
	await eye(t, Vector3(dx, y + 1.62, -h.y + 0.25), Vector3(-h.x * 0.55, y + 0.75, h.y * 0.6), n + "_a")
	await eye(t, Vector3(dx, y + 1.62, -h.y + 0.25), Vector3(h.x * 0.55, y + 0.75, h.y * 0.6), n + "_b")
	await eye(t, Vector3(h.x * 0.55, y + 1.72, h.y - 1.0), Vector3(-h.x * 0.8, y + 0.6, -h.y * 0.7), n + "_c")
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.hud.visible = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	at = await Y._flat(t)
	at.y += 0.6
	await t.put(at + Vector3(0, 1.0, -8.0))
	G.player.set_physics_process(false)
	await t.sec(6.0)
	for q: Array in [["izba0", "house", "log", "thatch", 4.6, 4.2, 2.4, 0, 0, true], ["izba1", "house", "log", "thatch", 5.2, 4.2, 2.4, 0, 1], ["izba2", "house", "log", "thatch", 5.8, 4.2, 2.4, 0, 2], ["izbar", "house", "log", "thatch", 6.2, 5.0, 2.72, 1, 3], ["stone0", "house", "block", "tiles", 5.2, 4.2, 2.52, 0, 0], ["stoner", "house", "block", "tiles", 6.2, 5.0, 2.52, 1, 1, true], ["adobe0", "house", "adobe", "flat", 5.2, 4.2, 2.4, 0, 1], ["adober", "house", "adobe", "flat", 6.2, 5.0, 2.4, 1, 2], ["stilt0", "house", "bamboo", "thatch", 4.4, 3.8, 2.21, 0, 0]]:
		clean()
		G.sky.time = 3.42
		var list: Array
		var h: Vector2
		var y := 0.06
		if q[1] == "house":
			list = Blueprint.house(q[2], q[3], q[4], q[5], q[6], q[7], q[8])
			h = Vector2(q[4], q[5]) * 0.5 - Vector2(0.16, 0.16)
		elif q[1] == "port":
			list = Port.house(q[2], 6.0, 2, Port.FACADE[1], q[3], q[4])
			h = Vector2(q[2], 6.0) * 0.5 - Vector2(0.32, 0.32)
		else:
			list = Blueprint._shell("brick", "tiles", 7.0, 5.6, 2.88, 1)
			var r := Rooms.plain(7.0, 5.6, 1, 0.24, q[2])
			r.high = 2.88
			list.append_array(Rooms.fit(r, "town", q[3], q[4], 0.24))
			h = Vector2(7.0, 5.6) * 0.5 - Vector2(0.12, 0.12)
		lay(list)
		await t.sec(4.0)
		await views(t, h, "rmk_" + str(q[0]))
		if q[1] == "port":
			await eye(t, Vector3(0.6, 2.87 + 1.62, 1.6), Vector3(-h.x * 0.6, 3.5, -h.y * 0.5), "rmk_%s_up" % q[0])
		if q.size() > 9 and q[9]:
			G.sky.time = 3.88
			await t.sec(3.0)
			await eye(t, Vector3(-0.05, 1.68, -h.y + 0.25), Vector3(0, 0.8, h.y * 0.6), "rmk_%s_n" % q[0])
	print("ГОТОВО")
