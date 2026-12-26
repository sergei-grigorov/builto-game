extends RefCounted
## Сохранить мир, закрыть, открыть снова и сверить.


func run(t: Node, seed_v: int) -> void:
	var dir := Saver.create("Проверка", seed_v)
	await t.begin(seed_v, dir)
	var P := G.player
	t.give("plank", 7)
	P.bag.slots[0] = {"id": "axe_iron", "n": 1, "d": 77.0}
	var o := P.global_position
	G.terrain.dig(o + Vector3(4, -0.3, 0), 1.2, 0.5)
	var hole := G.world.top(o.x + 4, o.z)
	var id := G.build.add("chest", Transform3D(Basis.IDENTITY, t.ground(o.x, o.z + 3) + Vector3(0, 0.33, 0)), Vector3(0.92, 0.66, 0.54), {"items": [{"id": "coin", "n": 5}]})
	var f := G.fires.make(t.ground(o.x + 2, o.z + 2), "hearth")
	f.fuel = 300.0
	f.ignite()
	f.put({"id": "meat", "n": 1, "f": 1.0})
	G.folk.spawn_boat(Transform3D(Basis.IDENTITY, o + Vector3(0, 3, -6)))
	var cow := G.fauna.add("cow", o + Vector3(3, 1, 3))
	cow.tame = true
	await t.sec(1.5)
	var tm := G.sky.time
	var pieces := G.build.parts.size()
	var t0 := Time.get_ticks_msec()
	G.saver.save()
	print("    сохранение мс ", Time.get_ticks_msec() - t0, " байт ", FileAccess.get_file_as_bytes(G.saver.path + "/world.bin").size())
	G.saver.shot()
	var g: Game = t.game
	t.P = null
	await g.dispose()
	await t.sec(0.3)
	await t.begin(seed_v, dir)
	P = G.player
	t.ok(P.bag.count("plank") == 7 and P.bag.slots[0].id == "axe_iron" and absf(P.bag.slots[0].d - 77.0) < 0.1, "рюкзак цел")
	t.ok(P.global_position.distance_to(o) < 1.5, "игрок на месте: %.2f" % P.global_position.distance_to(o))
	t.ok(absf(G.world.top(o.x + 4, o.z) - hole) < 0.05, "яма осталась")
	t.ok(G.build.parts.size() == pieces, "построек столько же: %d" % G.build.parts.size())
	var coins := 0
	for i: int in G.build.parts:
		for s: Dictionary in G.build.parts[i].data.get("items", []):
			coins += int(s.get("n", 0))
	t.ok(coins >= 5, "сундук не пуст")
	t.ok(G.fires.list.any(func(q: Fire) -> bool: return q.slots.size() == 1), "очаг и мясо на месте")
	# Рядом может стоять и судно деревни: оно собирается в стороне и приходит когда успеет. Считаем лодки у нас.
	var all: Array = G.game.vehicles.get_children().map(func(v: Node3D) -> Array: return [snappedf(v.global_position.distance_to(o), 0.1), (v as Vehicle).parts.size(), (v as Vehicle).get_meta_list()])
	t.ok(all.filter(func(q: Array) -> bool: return float(q[0]) < 14.0).size() == 1, "лодка на месте: %s" % [all])
	t.ok(absf(G.sky.time - tm) < 0.02, "время не сбилось")
	await t.sec(3.0)
	var cows := 0
	for c in G.fauna.list:
		cows += int(c.kind == "cow" and c.tame)
	t.ok(cows == 1, "корова на месте")
	t.ok(Saver.worlds().size() > 0 and Saver.worlds()[0].name == "Проверка", "мир есть в списке")
	Saver.erase(dir)
	G.saver.path = ""
