extends RefCounted
## Тяжёлый груз: тюк волоком на верёвке, бочонок катят, лёгкое - на плечо.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	var b := P.bag
	var c: Vector3 = await Y._flat(t)
	await t.put(c + Vector3(0, 0.4, 0))
	for i in Bag.SIZE:
		b.slots[i] = {}
	b.touch()
	var bale := {"id": "bale", "n": 1, "load": [{"id": "stone", "n": 30}]}
	var kg := Cargo.weight(bale)
	print("    тюк ", kg, " кг, предел ", Bag.LIMIT)
	var o := G.loose.spawn(bale, Transform3D(Basis.IDENTITY, c + Vector3(0, 0.6, -2.0)), Vector3.ZERO)
	await t.sec(1.0)
	await t.aim(o.global_position + Vector3(0, 0.15, 0))
	t.ok(t.has_act("Тащить волоком") >= 0 and t.has_act("Взвалить") < 0, "тяжёлый тюк не взвалить, а тащить: %s" % t.names())
	await t.do("Тащить волоком")
	t.ok(not o.towed, "без верёвки не потащишь")
	b.gain({"id": "rope", "n": 1})
	await t.sec(0.2)
	await t.aim(o.global_position + Vector3(0, 0.15, 0))
	await t.do("Тащить волоком")
	t.ok(o.towed and Haul.busy(), "верёвка привязана")
	# Идём спиной к грузу двенадцать секунд.
	var from := o.global_position
	var at := P.global_position
	P.yaw = PI
	P.stick = Vector2(0, -1)
	for i in 12:
		await t.sec(1.0)
		if i == 5:
			await t.shot("hl_drag")
	P.stick = Vector2.ZERO
	var way := G.flat(o.global_position).distance_to(G.flat(from))
	t.ok(way > 6.0 and G.flat(P.global_position).distance_to(G.flat(o.global_position)) < 4.0, "протащил %.1f м, сам прошёл %.1f м" % [way, G.flat(P.global_position).distance_to(G.flat(at))])
	t.ok(o.global_position.y - G.world.top(o.global_position.x, o.global_position.z) < 0.9, "тюк на земле, а не летит")
	await t.sec(0.3)
	t.ok(t.has_act("Отпустить") >= 0, "отпустить можно, не глядя на груз: %s" % t.names())
	await t.do("Отпустить")
	t.ok(not o.towed and not Haul.busy(), "отпустил")
	# --- бочонок
	await t.put(c + Vector3(6, 0.4, 0))
	var keg := {"id": "keg", "n": 1, "load": [{"id": "stone", "n": 34}]}
	var k := G.loose.spawn(keg, Transform3D(Basis.IDENTITY, c + Vector3(6, 0.7, -2.0)), Vector3.ZERO)
	P.yaw = 0.0
	await t.sec(1.0)
	await t.aim(k.global_position + Vector3(0, 0.1, 0))
	print("    бочонок ", Cargo.weight(keg), " кг: ", t.names())
	await t.do("Катить")
	t.ok(k.towed and k.rolled, "бочонок катят")
	from = k.global_position
	P.pitch = -0.4
	P.yaw = 0.0
	P.stick = Vector2(0, -1)
	var turn := 0.0
	var was := k.global_basis.x
	for i in 60:
		await t.sec(0.1)
		turn += was.angle_to(k.global_basis.x)
		was = k.global_basis.x
		if i == 30:
			await t.shot("hl_roll")
	P.stick = Vector2.ZERO
	way = G.flat(k.global_position).distance_to(G.flat(from))
	t.ok(way > 5.0, "прокатил %.1f м" % way)
	t.ok(absf(k.global_basis.y.y) < 0.35, "лежит на боку: %.2f" % k.global_basis.y.y)
	t.ok(turn > way / 0.31 * 0.55, "вертится: %.0f рад на %.1f м" % [turn, way])
	await t.do("Отпустить")
	await t.sec(1.0)
	await t.aim(k.global_position + Vector3(0, 0.1, 0))
	await t.do("Поставить на дно")
	await t.sec(1.0)
	t.ok(absf(k.global_basis.y.y) > 0.9, "стоит на дне: %.2f" % k.global_basis.y.y)
	await t.shot("hl_stand")
	# --- лёгкий ящик по-прежнему на плечо
	await t.put(c + Vector3(-6, 0.4, 0))
	var box := G.loose.spawn({"id": "crate", "n": 1, "load": [{"id": "cloth", "n": 3}]}, Transform3D(Basis.IDENTITY, c + Vector3(-6, 0.7, -2.0)), Vector3.ZERO)
	P.yaw = 0.0
	await t.sec(1.0)
	await t.aim(box.global_position + Vector3(0, 0.1, 0))
	t.ok(t.has_act("Взвалить") >= 0 and t.has_act("Тащить волоком") < 0, "лёгкий ящик: %s" % t.names())
