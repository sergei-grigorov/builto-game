extends RefCounted
## Где в деревне зерна 7 колодец и костёр, что под ними: своды пещер по высотам.
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	for v: Dictionary in G.folk.around(G.player.global_position, 2):
		print("ДЕРЕВНЯ %s p %s fire %s стиль %s улицы %s" % [v.name, (v.p as Vector3).snappedf(0.1), str(v.get("fire", "-")), v.style, v.has("hist")])
		for i in mini((v.done as Array).size(), (v.plots as Array).size()):
			print("  %s %s" % [v.done[i], v.plots[i]])
	for p: Vector2 in [Vector2(-68, 68), Vector2(-67.9, 68.2), Vector2(-56.4, 71.7), Vector2(-55.7, 75.7), Vector2(-67.8, 64.3), Vector2(-62, 70)]:
		var s := ""
		var y := G.world.height(p.x, p.y) + 1.0
		var was := false
		while y > -8.0:
			var full: bool = G.world.density(Vector3(p.x, y, p.y)) > 0.0
			if full != was:
				s += " %.1f %s" % [y, "земля" if full else "пусто"]
				was = full
			y -= 0.25
		print("ТОЧКА %s: высота %.1f, верх %.1f:%s" % [p, G.world.height(p.x, p.y), G.world.top(p.x, p.y), s])
	print("ГОТОВО x_well")
