extends RefCounted
## Замер скорости доходит до конца, называет самое дорогое и возвращает картинку как была.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	await t.sec(2.0)
	var was := {}
	var ground: Array = Terrain.PAINTED + ["terrain_far:mid", "terrain_far:far"]
	for n: String in Bench.WALLS + Bench.GOODS + Bench.PLANTS + Bench.LEAVES + Water.PAINTS + ground:
		was[n] = G.mat(n).shader
	var at := G.player.global_position
	var well := Player.VITAL.map(func(k: String) -> Variant: return G.player.get(k))
	Bench.run()
	G.player.hurt(60.0, "проверка")
	var b: Bench = G.game.get_children().filter(func(n: Node) -> bool: return n is Bench)[0]
	t.ok(b._steps.size() <= 48, "шагов %d" % b._steps.size())
	var back := b._bony(["house", "built"])
	t.ok(["house", "built"].all(func(n: String) -> bool: return not G.mat(n).shader.get_shader_uniform_list().is_empty()), "краска «только вершины» собирается")
	back.call()
	for q: Array in [["деревья только вершинами", Bench.LEAVES, b._bony(Bench.LEAVES)], ["вода одним цветом", Water.PAINTS, b._bony(Water.PAINTS)], ["дно одним цветом", ground, b._recut(ground, Bench._bed)]]:
		back = q[2]
		t.ok(q[1].all(func(n: String) -> bool: return not G.mat(n).shader.get_shader_uniform_list().is_empty()), "краска «%s» собирается" % q[0])
		back.call()
	await t.till(func() -> bool: return b._rows.size() == b._steps.size(), 300.0)
	await t.shot("b_end")
	var told := b._told()
	print("\n".join(told))
	t.ok(b._rows.size() == b._steps.size() and told.any(func(s: String) -> bool: return s.begins_with("Дороже всего")) and (not Jog.can() or told[0].begins_with("стоя, подолгу") and told[1].begins_with("на бегу")), "замер дошёл до конца и назвал самое дорогое")
	t.ok(not Jog.can() or b._worst.size() == 2 and b._worst.values().all(func(l: Array) -> bool: return l.size() == 3 and l.all(func(f: Array) -> bool: return not (f[5][0] as Dictionary).is_empty())) and not Laps.on, "у длинных кадров видно, из чего они: %s" % [b._worst.keys()])
	t.ok(G.player.global_position.distance_to(at) < 1.5 and G.player.stick == Vector2.ZERO, "набегался и стоит, где стоял: %.1f м" % G.player.global_position.distance_to(at))
	t.ok(not G.player.spared and range(well.size()).all(func(i: int) -> bool: return absf(float(G.player.get(Player.VITAL[i])) - float(well[i])) < 1.0), "замер игрока не ранит и не уморил: %s" % [Player.VITAL.map(func(k: String) -> String: return "%s %.0f" % [k, G.player.get(k)])])
	t.ok(was.keys().all(func(n: String) -> bool: return G.mat(n).shader == was[n]) and G.build.visible and G.folk.visible and Cover.on and Lens.view().use_occlusion_culling, "картинка вернулась")
	t.ok(b._rows.all(func(r: Array) -> bool: return r.size() == 10) and b._rows[0][9] > 0.0, "физика посчитана: %.1f мс, шагов на кадр %.1f" % [b._rows[0][8], b._rows[0][9]])
