extends RefCounted
## Замер скорости доходит до конца, называет самое дорогое и возвращает картинку как была.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	await t.sec(2.0)
	var was := {}
	var ground: Array = Terrain.PAINTED + ["terrain_far:mid", "terrain_far:far"]
	for n: String in Bench.WALLS + Bench.GOODS + Bench.PLANTS + Water.PAINTS + ground:
		was[n] = G.mat(n).shader
	Bench.run()
	var b: Bench = G.game.get_children().filter(func(n: Node) -> bool: return n is Bench)[0]
	t.ok(b._steps.size() <= 40, "шагов %d" % b._steps.size())
	var back := b._bony(["house", "built"])
	t.ok(["house", "built"].all(func(n: String) -> bool: return not G.mat(n).shader.get_shader_uniform_list().is_empty()), "краска «только вершины» собирается")
	back.call()
	for q: Array in [["вода одним цветом", Water.PAINTS, b._bony(Water.PAINTS)], ["дно одним цветом", ground, b._recut(ground, Bench._bed)]]:
		back = q[2]
		t.ok(q[1].all(func(n: String) -> bool: return not G.mat(n).shader.get_shader_uniform_list().is_empty()), "краска «%s» собирается" % q[0])
		back.call()
	await t.till(func() -> bool: return b._rows.size() == b._steps.size(), 300.0)
	await t.shot("b_end")
	var told := b._told()
	print("\n".join(told))
	t.ok(b._rows.size() == b._steps.size() and told[0].begins_with("Дороже всего"), "замер дошёл до конца и назвал самое дорогое")
	t.ok(was.keys().all(func(n: String) -> bool: return G.mat(n).shader == was[n]) and G.build.visible and G.folk.visible and Cover.on and G.tree.root.use_occlusion_culling, "картинка вернулась")
	t.ok(b._rows.all(func(r: Array) -> bool: return r.size() == 10) and b._rows[0][9] > 0.0, "физика посчитана: %.1f мс, шагов на кадр %.1f" % [b._rows[0][8], b._rows[0][9]])
