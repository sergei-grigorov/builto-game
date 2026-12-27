extends RefCounted
## Замер скорости доходит до конца, называет самое дорогое и возвращает картинку как была.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	await t.sec(2.0)
	var was := {}
	for n: String in Bench.WALLS + Bench.GOODS + Bench.PLANTS:
		was[n] = G.mat(n).shader
	Bench.run()
	var b: Bench = G.game.get_children().filter(func(n: Node) -> bool: return n is Bench)[0]
	t.ok(b._steps.size() <= 30, "шагов %d" % b._steps.size())
	var back := b._bony(["house", "built"])
	t.ok(["house", "built"].all(func(n: String) -> bool: return not G.mat(n).shader.get_shader_uniform_list().is_empty()), "краска «только вершины» собирается")
	back.call()
	await t.till(func() -> bool: return b._rows.size() == b._steps.size(), 240.0)
	await t.shot("b_end")
	var told := b._told()
	print("\n".join(told))
	t.ok(b._rows.size() == b._steps.size() and told[0].begins_with("Дороже всего"), "замер дошёл до конца и назвал самое дорогое")
	t.ok(was.keys().all(func(n: String) -> bool: return G.mat(n).shader == was[n]) and G.build.visible and G.folk.visible and Cover.on and G.tree.root.use_occlusion_culling, "картинка вернулась")
