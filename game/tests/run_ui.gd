extends RefCounted
## Окна интерфейса: рюкзак, ремесло, карта, справочник, сундук, табличка, пауза, примерка.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	for q: Array in [["axe_iron", 1], ["pick_copper", 1], ["stick", 14], ["stone", 7], ["fiber", 22], ["meat", 3], ["berries", 12], ["log", 2], ["plank", 18], ["flint", 3], ["map", 1], ["compass", 1], ["torch", 2], ["coat_fur", 1], ["hat", 1], ["clay", 9], ["bucket_water", 1], ["soup", 2], ["ingot_iron", 4], ["rope", 5]]:
		t.give(q[0], q[1])
	P.bag.slots[1].d = 120.0
	P.food = 38.0
	P.thirst = 22.0
	P.energy = 55.0
	await t.sec(0.5)
	await t.shot("u_game")
	G.hud.open("bag")
	await t.sec(0.3)
	(G.hud.screen as BagMenu)._tap((G.hud.screen as BagMenu)._slots[4])
	await t.sec(0.2)
	await t.shot("u_bag")
	G.hud.open("craft")
	await t.sec(0.4)
	var m := G.hud.screen as BagMenu
	for c: Node in m._list.get_children():
		if (c as RecipeCell).recipe.out == "axe_stone":
			(c as RecipeCell).tapped.emit((c as RecipeCell).recipe)
	await t.sec(0.2)
	await t.shot("u_craft")
	var n := P.bag.count("axe_stone")
	m._start()
	await t.sec(2.5)
	t.ok(P.bag.count("axe_stone") == n + 1, "топор сделан через окно ремесла")
	G.hud.open("craft", "workbench")
	await t.sec(0.4)
	await t.shot("u_bench")
	G.hud.open("map")
	await t.sec(5.0)
	await t.shot("u_map")
	G.hud.open("guide")
	await t.sec(0.3)
	await t.shot("u_guide")
	G.hud.open("pause")
	await t.sec(0.3)
	await t.shot("u_pause")
	G.hud.close()
	# Примерка и укладка рукой.
	t.hold("log", 3)
	t.give("wedge", 10)
	var g: Vector3 = t.ground(P.global_position.x + 2.6, P.global_position.z)
	await t.aim(g)
	print("    ", t.names())
	await t.shot("u_place")
	var b0 := G.build.parts.size()
	await t.do("Положить")
	await t.aim(g + Vector3(0, 0.3, 0))
	print("    ", t.names())
	await t.do("Положить")
	t.ok(G.build.parts.size() >= b0 + 2, "два бревна уложены: %d" % (G.build.parts.size() - b0))
	await t.shot("u_place2")
	t.hold("chest", 1)
	await t.aim(t.ground(P.global_position.x, P.global_position.z + 2.2))
	await t.do("Поставить")
	t.hold("")
	await t.aim(t.ground(P.global_position.x, P.global_position.z + 2.2) + Vector3(0, 0.3, 0))
	print("    ", t.names())
	await t.do("Открыть")
	await t.sec(0.3)
	t.ok(G.hud.name_open == "chest", "сундук открылся")
	await t.shot("u_chest")
	if G.hud.name_open == "chest":
		(G.hud.screen as ChestScreen)._move((G.hud.screen as ChestScreen)._slots[24 + 2], 1)
		await t.sec(0.2)
		var full := 0
		for s: Dictionary in (G.hud.screen as ChestScreen).piece.data.items:
			full += int(not s.is_empty())
		t.ok(full == 1, "вещь переложена в сундук")
	G.hud.close()
	P.hurt(500.0, "разбился при падении")
	await t.sec(0.4)
	await t.shot("u_death")
	P.respawn()
	G.hud.close()
	t.ok(not P.dead and G.game.sacks.size() == 1, "очнулся, мешок ждёт")
