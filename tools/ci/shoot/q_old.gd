extends RefCounted
## Прежние портовые дома s0-s3: ставим нетронутыми, спрашиваем прочность и смотрим, всё ли на месте через десять секунд. Служба прогонов.


func go(t: Node, _f: Vector3, _y: RefCounted) -> void:
	var R: RefCounted = load("res://tests/run_public.gd").new()
	G.sky.set_weather("clear", 90.0)
	var c: Vector3 = R._flat(G.player.global_position)
	G.player.set_physics_process(false)
	G.player.global_position = c + Vector3(0, 3, -26)
	await t.sec(4.0)
	for key: String in ["s0", "s1", "s2", "s3"]:
		for lot: int in [0, 5]:
			var s := Quarter.size_of(key)
			var f := Transform3D(Basis.IDENTITY, c)
			var ids := PackedInt32Array()
			for q: Array in Publics.plinth(Vector2(s.x + 0.3, s.y + 1.8), 1.2, -0.75) + Quarter.pieces(key, lot):
				var data: Dictionary = (q[3] as Dictionary).duplicate() if q.size() > 3 else {}
				data.folk = 1
				if q[0] in ["barrel", "shelf", "chest"]:
					data.items = []
				G.build.aloft = (q[1] as Transform3D).origin.y > 0.4
				ids.append(G.build.add(q[0], f * (q[1] as Transform3D), q[2], data, true))
			G.build.aloft = false
			await t.sec(1.0)
			var r: Dictionary = G.build.structure.solve(ids)
			var bad := []
			for i: int in Array(r.fall) + Array(r.crack):
				var p: Build.Piece = G.build.parts.get(i)
				if p and bad.size() < 6:
					bad.append("%s %s %s" % [p.item, p.xf.origin - c, p.size])
			await t.sec(10.0)
			var left := Array(ids).filter(func(i: int) -> bool: return G.build.parts.has(i)).size()
			print("ДОМ %s участок %d: деталей %d, упало бы %d, треснуло %d, через 10 с на месте %d %s" % [key, lot, ids.size(), r.fall.size(), r.crack.size(), left, bad])
			if lot == 0:
				var e := c + Vector3(-s.x * 0.8, 3.0, -s.y * 0.5 - 9.0)
				G.player.global_position = e - Vector3(0, G.player._eye, 0)
				var d := c + Vector3(0, 3.0, 0) - e
				G.player.yaw = atan2(-d.x, -d.z)
				G.player.pitch = asin(d.normalized().y)
				await t.sec(1.0)
				await t.shot("q_old_%s" % key)
			G.build.lifting = true
			for i: int in ids:
				if G.build.parts.has(i):
					G.build.remove(i)
			G.build.lifting = false
			await t.sec(2.0)
	print("ГОТОВО q_old")
