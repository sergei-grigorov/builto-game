extends RefCounted
## Сидеть и лежать где угодно, спать без кровати.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	t.hold("")
	var o := P.global_position
	await t.aim(t.ground(o.x + 1.2, o.z + 0.3))
	print("    ", t.names())
	await t.do("Сесть")
	await t.till(func() -> bool: return P.eye().y - P.global_position.y < 1.12)
	t.ok(P.rest == "sit" and P.eye().y - P.global_position.y < 1.15, "сел на землю: глаза на %.2f м" % (P.eye().y - P.global_position.y))
	await t.shot("r_sit")
	P.energy = 40.0
	await t.sec(2.0)
	t.ok(P.energy > 46.0, "сидя отдыхаешь: %.0f" % P.energy)
	print("    ", t.names())
	await t.do("Лечь")
	await t.till(func() -> bool: return P.eye().y - P.global_position.y < 0.5)
	t.ok(P.rest == "lie" and P.eye().y - P.global_position.y < 0.5, "лёг: глаза на %.2f м" % (P.eye().y - P.global_position.y))
	await t.shot("r_lie")
	P.stick = Vector2(0, -1)
	await t.sec(0.6)
	P.stick = Vector2.ZERO
	t.ok(P.rest == "", "пошёл - встал")
	# На бревно и на стул.
	var g: Vector3 = t.ground(o.x + 3.0, o.z + 3.0)
	G.build.add("log", Transform3D(Basis.IDENTITY, g + Vector3(0, 0.16, 0)), Vector3(3.0, 0.4, 0.4), {}, true)
	G.build.add("chair", Transform3D(Basis.IDENTITY, t.ground(g.x + 3.0, g.z) + Vector3(0, 0.45, 0)), Vector3(0.44, 0.9, 0.46), {}, true)
	await t.put(g + Vector3(0, 0.3, 1.5))
	await t.sec(0.4)
	await t.aim(g + Vector3(0, 0.25, 0.1))
	print("    ", t.names())
	await t.do("Сесть")
	await t.sec(0.5)
	t.ok(P.rest == "sit" and P.global_position.y > g.y + 0.25, "сел на бревно: %.2f над землёй" % (P.global_position.y - g.y))
	P.stand_up()
	await t.put(t.ground(g.x + 3.0, g.z + 1.4) + Vector3(0, 0.3, 0))
	await t.sec(0.4)
	await t.aim(t.ground(g.x + 3.0, g.z) + Vector3(0, 0.45, 0))
	print("    ", t.names())
	await t.do("Сесть")
	t.ok(P.rest == "sit", "сел на стул")
	P.stand_up()
	# Еда сидя и лёжа, у огня - жарить и снимать, не вставая.
	await t.put(t.ground(o.x, o.z) + Vector3(0, 0.3, 0))
	var fp: Vector3 = t.ground(o.x + 1.5, o.z)
	var f := G.fires.make(fp + Vector3(0, 0.02, 0), "campfire")
	f.on = "spit"
	f.fuel = 600.0
	f.rebuild()
	f.ignite()
	for how: String in ["sit", "lie"]:
		P.settle(how, P.global_position)
		t.hold("meat_cooked", 3)
		P.food = 30.0
		await t.sec(1.2)
		await t.aim(t.ground(o.x - 1.4, o.z + 0.4))
		var first: String = G.player.acts.list[0].n
		await t.do("Съесть")
		await t.sec(0.3)
		t.ok(first == "Съесть" and P.food > 40.0 and P.rest == how, "%s: ест, сытость %.0f, кнопки: %s" % [how, P.food, t.names()])
		await t.shot("r_eat_" + how)
	P.settle("sit", P.global_position)
	t.hold("meat", 2)
	await t.sec(1.0)
	await t.aim(f.global_position + Vector3(0, 0.15, 0))
	print("    сырое у огня: ", t.names())
	t.ok(G.player.acts.target == f and t.has_act("Встать") >= 0 and t.has_act("Встать") < 3, "сидя видно огонь, «Встать» под рукой")
	P.stand_up()
	G.fires.drop(f)
	# Сон на земле.
	await t.put(t.ground(o.x, o.z) + Vector3(0, 0.3, 0))
	G.sky.time = floorf(G.sky.time) + 0.95
	await t.sec(0.5)
	await t.aim(t.ground(o.x + 1.2, o.z + 0.3))
	await t.do("Лечь")
	var day := G.sky.day()
	await t.do("Поспать")
	await t.sec(4.0)
	t.ok(G.sky.day() > day and P.rest == "" and not P.asleep, "проспал ночь на земле: %s" % G.sky.clock_text())
