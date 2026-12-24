extends RefCounted
## Руда вкраплениями: видна в стене, выбивается киркой, вываливается при копке, крупный кусок колется.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	var o: Vector3 = P.global_position
	var found := {}
	for i in 400000:
		var p := o + Vector3((i * 7919) % 600 - 300, 0, (i * 104729) % 600 - 300)
		var top := G.world.top(p.x, p.z)
		if top < 12.0 or found.size() > 5:
			continue
		p.y = 3.0 + fmod(i * 1.7, top - 6.0)
		var m := G.world.material(p)
		if Ores.is_ore(m) and not found.has(m) and G.world.density(p) > 2.0:
			found[m] = p
	print("    жилы: ", found)
	t.ok(found.size() >= 1, "жил рядом: %d видов" % found.size())
	P.bag.left = {"id": "torch", "n": 1, "lit": true}
	P.bag.slots[0] = {"id": "pick_iron", "n": 1}
	P.bag.sel = 0
	P.bag.touch()
	var n := 0
	for m: int in found:
		if n >= 4:
			break
		n += 1
		var c: Vector3 = found[m]
		for a in 8:
			G.terrain.dig(c + Vector3(cos(a * 0.785), 0.3, sin(a * 0.785)) * 0.9, 1.15, 1.0)
		G.terrain.dig(c + Vector3(0, 0.6, 0), 1.3, 1.0)
		P.global_position = c + Vector3(0, -0.6, 0)
		P.reset_physics_interpolation()
		await t.sec(2.5)
		var loose := 0
		for q: Node in G.loose.get_children():
			if q is LooseItem and (q as LooseItem).global_position.distance_to(c) < 4.0:
				loose += 1
		var all := Ores.around(G.world, P.eye(), 2.6)
		print("    ", Acts.MAT_NAME[m], ": вывалилось ", loose, ", в стенах ", all.size())
		var best := {}
		for q in all:
			if q.m == m and G.world.density(q.p) < float(q.s) and (best.is_empty() or (q.p as Vector3).distance_to(P.eye()) < (best.p as Vector3).distance_to(P.eye())):
				best = q
		if best.is_empty():
			continue
		await t.aim(best.p)
		await t.sec(0.3)
		await t.shot("o_%d" % m)
		print("    ", t.names())
		if n == 1:
			var was := G.loose.get_child_count()
			t.ok(t.has_act("Выбить") >= 0, "кусок в стене виден киркой")
			for i in 4:
				if G.loose.get_child_count() == was and t.has_act("Выбить") >= 0:
					await t.do("Выбить")
			await t.sec(1.0)
			t.ok(G.loose.get_child_count() > was, "кусок вывалился: +%d" % (G.loose.get_child_count() - was))
			await t.shot("o_out")
	# Крупный кусок.
	var b := G.loose.spawn({"id": "boulder", "n": 1, "s": 0.95, "ore": "ore_iron"}, Transform3D(Basis.IDENTITY, P.eye() + P.look() * 0.8), Vector3.ZERO)
	await t.sec(1.5)
	await t.aim(b.global_position)
	print("    ", t.names())
	await t.shot("o_lump")
	for i in 6:
		if is_instance_valid(b) and t.has_act("Колоть") >= 0:
			await t.do("Колоть")
	await t.sec(1.0)
	var k := 0
	for q: Node in G.loose.get_children():
		if q is LooseItem and (q as LooseItem).st.id == "ore_iron":
			k += int((q as LooseItem).st.n)
	t.ok(k >= 5, "крупный кусок расколот: руды %d" % k)
	await t.shot("o_end")
