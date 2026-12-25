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
	await _three(t)
	await _toss(t)
	t.give("log", 1)
	# Примерка и укладка рукой.
	t.hold("log", 3)
	t.give("wedge", 10)
	var g: Vector3 = t.ground(P.global_position.x + 2.6, P.global_position.z)
	await t.aim(g)
	print("    ", t.names())
	await t.shot("u_place")
	var b0 := G.build.parts.size()
	await t.do("Строить")
	await t.aim(g + Vector3(0, 0.3, 0))
	print("    ", t.names())
	await t.do("Строить")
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
		for s: Dictionary in (G.hud.screen as ChestScreen).keep.list():
			full += int(not s.is_empty())
		t.ok(full == 1, "вещь переложена в сундук")
	G.hud.close()
	P.hurt(500.0, "разбился при падении")
	await t.sec(0.4)
	await t.shot("u_death")
	P.respawn()
	G.hud.close()
	t.ok(not P.dead and G.game.sacks.size() == 1, "очнулся, мешок ждёт")


## Кнопка «Выбросить»: нажатие - одна штука, держишь - одна за другой, с плеча тоже; сквозь стену ничего не уходит.
## Три большие кнопки: первые три действия, дальше малые россыпью; ничто ни на что не наезжает.
func _three(t: Node) -> void:
	var pad: Pad = G.hud.pad
	var acts := G.player.acts
	acts.set_process(false)
	acts.list.clear()
	var ran := []
	for n: String in ["Забраться внутрь", "Съесть прямо с огня", "Подрезать вровень", "Снять", "Повернуть", "Сделать из кучи", "Лечь", "Сесть", "Поднять"]:
		acts.list.append(Acts.act(n, "@hand", "", 0.0, func() -> void: ran.append(n)))
	Rank.order(acts)
	await t.sec(0.5)
	var B: RefCounted = load("res://tests/run_buttons.gd").new()
	var bad: Array[String] = B.clash(pad)
	t.ok(bad.is_empty(), "кнопки и подписи не наезжают друг на друга: %s" % str(bad.slice(0, 4)))
	t.ok(pad._what(pad.main_at()) == "main" and pad._what(pad.second_at()) == "act1" and pad._what(pad.third_at()) == "act2" and pad._what(pad.small.place(0)) == "act3", "три большие и малая кнопки нажимаются")
	t.ok(pad.small.at.size() == 6 and pad._what(pad.small.place(0) + Vector2(-34, 20)) == "act3", "шесть малых, палец попадает и чуть мимо")
	var sat: String = pad.small.at[1].a.n
	acts.list.assign(acts.list.filter(func(a: Dictionary) -> bool: return a.n != pad.small.at[0].a.n))
	Rank.order(acts)
	await t.sec(0.4)
	t.ok(pad.small.at[1].a.n == sat and not pad.small.at.has(0), "соседняя пропала - остальные на своих местах")
	for n: String in ["Качнуть", "Ниже", "Выше", "Прибить"]:
		acts.list.append(Acts.act(n, "@hand", "", 0.0, func() -> void: ran.append(n)))
	Rank.order(acts)
	await t.sec(0.4)
	t.ok(pad.small.at.size() == 6 and pad._what(pad.small.place(5)) == "more", "не поместились - последняя «ещё»")
	pad._touch(5, pad.small.place(5))
	pad._lift(5)
	await t.sec(0.4)
	bad = B.clash(pad)
	t.ok(pad.small.at.size() == acts.list.size() - 3 + 1 and bad.is_empty(), "раскрылось второе кольцо, мест %d: %s" % [pad.small.at.size(), str(bad.slice(0, 4))])
	await t.shot("u_more")
	var last: int = pad.small.at.keys().max()
	pad._touch(5, pad.small.place(last))
	pad._lift(5)
	await t.sec(0.4)
	t.ok(ran.size() == 1 and pad.small.at.size() == 6, "нажал во втором кольце - сделано, кольцо закрылось: %s" % str(ran))
	pad._touch(5, pad.small.place(5))
	pad._lift(5)
	await t.sec(Scatter.OPEN + 0.6)
	t.ok(pad.small.at.size() == 6, "кольцо закрывается само")
	Rank.small(acts.list[0])
	Rank.order(acts)
	t.ok(pad.spot(0).n == "Съесть прямо с огня", "то, что не должно попасть под палец, уходит на малую")
	for a: Dictionary in acts.list:
		Rank.small(a)
	Rank.order(acts)
	t.ok(pad.spot(0).is_empty() and pad._what(pad.second_at()) == "" and pad.spot(3).n != "", "вредное одно - главная пуста")
	for f: Control in pad._faces.values():
		f.queue_redraw()
	await t.shot("u_three")
	acts.set_process(true)


func _toss(t: Node) -> void:
	var P := G.player
	var pad: Pad = G.hud.pad
	var near := func(id: String) -> int:
		return G.loose.get_children().filter(func(c: Node) -> bool: return c is LooseItem and not c.is_queued_for_deletion() and (c as LooseItem).st.id == id and (c as LooseItem).global_position.distance_to(P.global_position) < 5.0).size()
	t.hold("")
	await t.sec(0.2)
	t.ok(pad._what(pad._toss_at()) == "", "с пустыми руками кнопки нет")
	var logs: int = near.call("log")
	t.hold("log", 1)
	await t.sec(0.3)
	t.ok(Hands.on_shoulder(P.bag.hand()) and pad._what(pad._toss_at()) == "toss", "бревно на плече, кнопка есть")
	await t.shot("u_toss")
	var had := P.bag.count("log")
	pad._touch(7, pad._toss_at())
	pad._lift(7)
	await t.sec(1.5)
	t.ok(P.bag.count("log") == had - 1 and near.call("log") == logs + 1, "бревно с плеча лежит рядом")
	await t.shot("u_toss2")
	t.hold("axe_iron")
	var spare: Dictionary = P.bag.left
	var kept := P.bag.slots.duplicate()
	for i in range(1, Bag.SIZE):
		P.bag.slots[i] = {}  # налегке: с полным рюкзаком бревно не взвалить
	P.bag.left = {}
	t.ok(P.acts.shoulder({"id": "log", "n": 1}) and P.bag.hand().id == "log" and P.bag.left.get("id", "") == "axe_iron", "взвалил бревно - топор в другой руке")
	await t.sec(0.6)
	await t.shot("u_other")
	pad._touch(7, pad._toss_at())
	pad._lift(7)
	await t.sec(1.0)
	t.ok(P.bag.hand().get("id", "") == "axe_iron" and P.bag.left.is_empty(), "сбросил - топор снова в рабочей")
	P.bag.left = spare
	for i in range(1, Bag.SIZE):
		P.bag.slots[i] = kept[i]
	t.hold("brick", 6)
	await t.sec(0.2)
	# Повёл пальцем прямо с кнопки: смотрит по сторонам, а не бросает.
	pad._touch(7, pad._toss_at())
	var turn := InputEventScreenDrag.new()
	turn.index = 7
	turn.position = pad._toss_at() + Vector2(60, 0)
	turn.relative = Vector2(60, 0)
	var yaw := P.yaw
	pad._input(turn)
	await t.sec(0.9)
	pad._lift(7)
	t.ok(int(P.bag.hand().get("n", 0)) == 6 and absf(P.yaw - yaw) > 0.05, "повёл пальцем с кнопки «Выбросить» - вещь в руке, взгляд повернулся")
	pad._touch(7, pad._toss_at())
	pad._lift(7)
	await t.sec(0.3)
	t.ok(int(P.bag.hand().get("n", 0)) == 5 and near.call("brick") == 1, "нажал - вылетел один кирпич")
	pad._touch(7, pad._toss_at())
	await t.sec(2.5)
	pad._lift(7)
	await t.sec(1.0)
	t.ok(P.bag.hand().is_empty() and near.call("brick") == 6, "держал - вылетели остальные: %d" % near.call("brick"))
	for c: Node in G.loose.get_children():
		if c is LooseItem and (c as LooseItem).global_position.distance_to(P.global_position) < 5.0:
			c.queue_free()
	await _narrow(t)


## В коридоре шириной метр сорок бревно с плеча остаётся внутри: и когда впереди свободно, и когда нос упёрся в стену.
func _narrow(t: Node) -> void:
	var P := G.player
	var back := P.global_position
	var o: Vector3 = t.ground(back.x - 14.0, back.z - 14.0)
	await t.stand(o + Vector3(0, 0.4, 0))
	o.y = maxf(o.y, P.global_position.y) + 0.6
	var ids: Array[int] = [G.build.add("block", Transform3D(Basis.IDENTITY, o + Vector3(0, -0.5, 0)), Vector3(9.0, 1.0, 9.0), {}, true)]
	for x: float in [-0.85, 0.85]:
		ids.append(G.build.add("block", Transform3D(Basis.IDENTITY, o + Vector3(x, 1.5, 0)), Vector3(0.3, 3.0, 8.0), {}, true))
	for wall: bool in [false, true]:
		if wall:
			ids.append(G.build.add("block", Transform3D(Basis.IDENTITY, o + Vector3(0, 1.5, -1.15)), Vector3(1.4, 3.0, 0.3), {}, true))
		await t.put(o + Vector3(0, 0.1, 0))
		await t.sec(0.6)
		t.hold("")
		t.give("log", 1)
		t.hold("log")
		await t.aim(o + Vector3(0, 1.4, -0.9 if wall else -3.5))
		await t.sec(0.3)
		var had := G.loose.get_children()
		P.acts.toss_hand()
		await t.sec(1.5)
		var out := G.loose.get_children().filter(func(c: Node) -> bool: return not c in had and c is LooseItem and (c as LooseItem).st.id == "log")
		var q := out[0] as LooseItem if out.size() == 1 else null
		var ends := [q.global_transform * Vector3(q.size().x * 0.5, 0, 0) - o, q.global_transform * Vector3(-q.size().x * 0.5, 0, 0) - o] if q else []
		t.ok(q != null and ends.all(func(e: Vector3) -> bool: return absf(e.x) < 0.75 and e.y > -0.1 and (not wall or e.z > -1.05)), "в узком коридоре бревно не ушло в стену%s: %s" % [", и впереди стена" if wall else "", ends])
		if q:
			q.queue_free()
	for i in ids:
		G.build.remove(i)
	await t.put(back + Vector3(0, 0.3, 0))
	await t.sec(0.5)
