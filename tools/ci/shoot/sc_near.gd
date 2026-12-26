extends RefCounted
## Бег к городу по прямой: как упрощённая модель сменяется настоящим домом и что видно в окна и двери, пока внутри пусто.
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 1.42
	var best := {}
	for v: Dictionary in G.folk.around(P.global_position, 12):
		if best.is_empty() or int(v.pop) + (60 if v.get("port") else 0) > int(best.pop) + (60 if best.get("port") else 0):
			best = v
	var c: Vector3 = best.p
	print("ГОРОД ", best.get("name"))
	P.set_physics_process(false)
	var a := 0.7
	var from := 130.0
	P.global_position = Vector3(c.x + cos(a) * from, G.world.top(c.x + cos(a) * from, c.z + sin(a) * from) + 0.2, c.z + sin(a) * from)
	P.yaw = atan2(cos(a), sin(a))
	P.pitch = 0.0
	await t.sec(14.0)
	# Шагом бега, 5 м/с, сквозь дома не идём: поднимаемся над крыльцом, но глаза на высоте человека.
	var n := 0
	for i in 26:
		from -= 5.0
		var p := Vector3(c.x + cos(a) * from, 0, c.z + sin(a) * from)
		p.y = G.world.top(p.x, p.z) + 0.2
		P.global_position = p
		P.reset_physics_interpolation()
		await t.sec(1.0)
		await t.shot("sc_near_%02d" % n)
		n += 1
	# Вплотную к ближайшим дверям и окнам сразу после прихода и через десять секунд.
	var lots: Array = best.get("lots", [])
	var near: Array = lots.filter(func(l: Array) -> bool: return int(l[6]) == 1)
	near.sort_custom(func(x: Array, y: Array) -> bool: return G.flat(P.global_position).distance_to(Vector2(x[0], x[2])) < G.flat(P.global_position).distance_to(Vector2(y[0], y[2])))
	for i in mini(3, near.size()):
		var f: Transform3D = Quarter.xf(near[i])
		var s: Vector2 = Quarter.size_of(near[i][4])
		var at := f * Vector3(0.6, 0, -s.y * 0.5 - 3.2)
		at.y = G.world.top(at.x, at.z) + 0.2
		var d := f.origin - at
		P.global_position = at
		P.yaw = atan2(-d.x, -d.z)
		P.reset_physics_interpolation()
		for w: float in [0.5, 2.0, 10.0]:
			await t.sec(w)
			await t.shot("sc_near_door%d_%d" % [i, int(w)])
