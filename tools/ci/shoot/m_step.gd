extends RefCounted
## Дома на высоком цоколе: ступени, перила, стол и стулья. Спереди и сбоку, и взойти ногами.
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	if G.hud.screen != null or P.health <= 0.0 or not P.active:
		P.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 1.42
	var n := 0
	for v: Dictionary in G.folk.around(P.global_position, 14):
		var lots: Array = v.get("lots", [])
		for i in lots.size():
			var l: Array = lots[i]
			if int(l[6]) != 1 or Quarter.bare(l[4]) or n >= 8:
				continue
			var f := Quarter.xf(l)
			var b := Quarter._base(l)
			var z := b.origin.z - b.basis.get_scale().z * 0.5
			var g := f * Vector3(0, 0, z - 0.4)
			var drop := f.origin.y - G.world.top(g.x, g.z)
			if drop < 0.55:
				continue
			P.set_physics_process(false)
			var at := f * Vector3(3.0, 0, z - 5.5)
			at.y = G.world.top(at.x, at.z) + 0.2
			P.global_position = at
			await t.sec(9.0)
			var d := f * Vector3(0, 0.4, z) - (at + Vector3(0, 1.6, 0))
			P.yaw = atan2(-d.x, -d.z)
			P.pitch = asin(d.normalized().y)
			P.reset_physics_interpolation()
			await t.sec(2.0)
			await t.shot("m_step_%d" % n)
			# Взойти от земли к двери своими ногами.
			var plan := Quarter.pieces(l[4], i)
			var door := plan.filter(func(q: Array) -> bool: return q[0] == "door" and (q[1] as Transform3D).origin.y < 1.6)
			if not door.is_empty():
				var x: float = (door[0][1] as Transform3D).origin.x
				var from := f * Vector3(x, 0, z - 3.6)
				from.y = G.world.top(from.x, from.z) + 0.3
				P.global_position = from
				P.set_physics_process(true)
				var to := f * Vector3(x, 0, -Quarter.size_of(l[4]).y * 0.5 - 0.5)
				for k in 60:
					var w := to - P.global_position
					P.yaw = atan2(-w.x, -w.z)
					P.stick = Vector2(0, -1) if G.flat(w).length() > 0.5 else Vector2.ZERO
					await t.sec(0.1)
				P.stick = Vector2.ZERO
				print("  %s ступени: %s, цоколь %.2f м, до порога %.2f м, выше земли %.2f" % ["ok  " if G.flat(to - P.global_position).length() < 0.8 else "FAIL", l[4], drop, G.flat(to - P.global_position).length(), P.global_position.y - from.y])
				await t.shot("m_step_%d_door" % n)
			n += 1
	print("ДОМОВ ", n)
