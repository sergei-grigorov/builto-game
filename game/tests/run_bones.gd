extends RefCounted
## Туша: кладут на землю, режут - уходят ноги и мясо, остаётся остов; на вертеле то же, кости надо снять.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var P := G.player
	var o: Vector3 = await Y._flat(t)
	await t.put(o + Vector3(0, 0.3, 2.0))
	await t.sec(1.0)
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	var full := Remains.full("sheep")
	P.bag.slots[0] = {"id": "carcass", "n": 1, "kind": "sheep", "bare": true, "meat": full, "kg": 14.0, "grown": 1.0}
	P.bag.slots[8] = {"id": "knife_stone", "n": 1}
	P.bag.sel = 0
	P.bag.touch()
	await t.aim(o)
	print("    ", t.names())
	t.ok(t.has_act("Положить") >= 0, "тушу можно положить")
	await t.do("Положить")
	await t.sec(1.0)
	var c: Creature = G.fauna.list.filter(func(q: Creature) -> bool: return q.dead and q.global_position.distance_to(o) < 2.0)[0]
	t.ok(c.dead and c.skinned and c.global_position.distance_to(o) < 0.8, "лежит, где показали")
	P.bag.slots[0] = {"id": "knife_stone", "n": 1}
	P.bag.touch()
	for i in full:
		await t.aim(c.global_position + Vector3(0, 0.2, 0))
		await t.do("Разделать")
		await t.sec(0.3)
		if i in [1, 3, full - 2]:
			await t.shot("n_cut%d" % [1, 3, full - 2].find(i))
	await t.shot("n_bones")
	t.ok(is_instance_valid(c) and not c.is_queued_for_deletion() and c.meat_left == 0, "остался остов")
	await t.aim(c.global_position + Vector3(0, 0.15, 0))
	print("    ", t.names())
	await t.do("Собрать кости")
	await t.sec(0.3)
	t.ok(P.bag.count("bone") > 0 and not is_instance_valid(c), "кости собраны: %d" % P.bag.count("bone"))
	# Вертел.
	await t.put(o + Vector3(0, 0.3, 1.5))
	var f := G.fires.make(o, "hearth", 0.0)
	f.on = "spit"
	f.fuel = 600.0
	f.rebuild()
	f.put({"id": "roast", "n": 1, "kind": "sheep", "meat": full, "full": full, "kg": 10.0, "grown": 1.0})
	P.bag.slots[0] = {}
	P.bag.touch()
	for i in full:
		await t.aim(f.global_position + Vector3(0, 0.25, 0))
		await t.do("Отрезать кусок")
		await t.sec(0.2)
		if i == full / 2:
			await t.shot("n_spit")
	await t.aim(f.global_position + Vector3(0, 0.25, 0))
	print("    ", t.names())
	await t.shot("n_spit0")
	t.ok(t.has_act("Снять кости") >= 0, "на вертеле кости")
	await t.do("Снять кости")
	t.ok(f.slots.is_empty(), "вертел свободен")
