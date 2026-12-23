extends RefCounted
## Первые шаги: собрать, сделать топор, свалить дерево, костёр трением, пожарить, сгорание.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	# Мелочь с земли.
	var it := _find("Палка")
	t.ok(not it.is_empty(), "на земле есть палка")
	if not it.is_empty():
		await t.put(it.p + Vector3(1.2, 0.4, 0))
		await t.aim(it.p + Vector3(0, 0.05, 0))
		print("    ", t.names())
		await t.shot("s_stick")
		await t.do("Поднять")
		t.ok(P.bag.count("stick") >= 1, "палка поднята")
	t.give("stone", 2)
	t.give("fiber", 8)
	t.give("stick", 5)
	t.ok(_craft("rope") and _craft("axe_stone"), "верёвка и каменный топор из рюкзака")
	# Дерево.
	it = _tree()
	t.ok(not it.is_empty(), "рядом есть дерево")
	t.hold("axe_stone")
	var d: Vector3 = (P.global_position - it.p) * Vector3(1, 0, 1)
	await t.put(t.ground(it.p.x + d.normalized().x * 1.5, it.p.z + d.normalized().z * 1.5) + Vector3(0, 0.2, 0))
	await t.aim(it.p + Vector3(0, 1.0, 0))
	print("    ", t.names())
	for i in 4:
		await t.do("Рубить")
	await t.aim(it.p + Vector3(0, 1.0, 0))
	P.acts.press(0)
	await t.sec(0.30)
	await t.shot("s_chop")
	P.acts.release()
	var n := 4
	while n < 60 and t.has_act("Рубить") >= 0:
		await t.do("Рубить")
		n += 1
		await t.aim(it.p + Vector3(0, 1.0, 0))
	print("    ударов до падения: ", n)
	t.ok(n < 40, "дерево падает за разумное число ударов")
	await t.sec(1.2)
	await t.shot("s_fall")
	await t.sec(3.5)
	var log: LooseItem = null
	var wood := 0
	for c in G.loose.get_children():
		if c.st.id in ["log", "log_birch"]:
			log = c
		if c.st.id in ["stick", "firewood"]:
			wood += 1
	t.ok(log != null, "на земле лежит бревно")
	t.ok(wood > 1, "ветки отломались: %d" % wood)
	if log:
		await t.put(log.global_position + Vector3(0, 0.6, 1.7))
		await t.aim(log.global_position)
		print("    ", t.names())
		await t.shot("s_log")
		await t.do("Перерубить", 1)
		var k := 1
		while is_instance_valid(log) and not log.is_queued_for_deletion() and k < 20:
			await t.aim(log.global_position)
			await t.do("Перерубить")
			k += 1
		t.ok(k < 20, "бревно перерублено за %d" % k)
	# Костёр.
	t.hold("firewood", 3)
	var g: Vector3 = t.ground(P.global_position.x + 2.0, P.global_position.z + 3.0)
	await t.put(g + Vector3(0, 0.2, 1.6))
	await t.aim(g)
	print("    ", t.names())
	t.ok(await t.do("Сложить костёр"), "костёр сложен")
	t.ok(G.fires.list.size() >= 1, "огонь есть в мире")
	var f: Fire = null
	for q in G.fires.list:
		if q.global_position.distance_to(P.global_position) < 4.0:
			f = q
	t.hold("stick", 1)
	await t.aim(f.global_position + Vector3(0, 0.2, 0))
	print("    ", t.names())
	n = 0
	while not f.lit and n < 40:
		await t.do("Тереть палки")
		if n == 4:
			P.acts.press(0)
			await t.sec(0.3)
			await t.shot("s_rub")
			P.acts.release()
			await t.sec(0.6)
		n += 1
	t.ok(f.lit, "огонь добыт трением за %d движений" % n)
	t.hold("meat", 2)
	await t.aim(f.global_position + Vector3(0, 0.2, 0))
	await t.sec(0.2)
	print("    ", t.names())
	await t.do("Жарить")
	t.ok(f.slots.size() == 1 and f.slots[0].st.id == "meat", "мясо на огне, ещё сырое")
	f.fuel = 2000.0
	Engine.time_scale = 6.0
	await t.sec(14.0)
	print("    ", t.names())
	await t.shot("s_fire")
	var got := false
	var burnt := false
	for i in 40:
		await t.sec(4.0)
		if f.slots[0].st.id == "meat_cooked":
			got = true
		if f.slots[0].st.id in ["meat_burnt", "ash"]:
			burnt = true
			break
	Engine.time_scale = 1.0
	t.ok(got, "мясо прожарилось не сразу")
	t.ok(burnt, "забытое мясо сгорело")
	await t.shot("s_burnt")


func _find(n: String) -> Dictionary:
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].n == n:
				return it
	return {}


func _tree() -> Dictionary:
	var best := {}
	var bd := 1e9
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t == "tree" and float(d.len) > 0.0 and it.p.distance_to(G.player.global_position) < bd:
				bd = it.p.distance_to(G.player.global_position)
				best = it
	return best


func _craft(id: String) -> bool:
	var m := BagMenu.new()
	for r: Dictionary in Recipes.list:
		if r.out == id and m._missing(r, m._at_hand()) == 0:
			for k: String in r.need:
				G.player.bag.take(k, r.need[k])
			G.player.bag.gain({"id": id, "n": r.n})
			m.free()
			return true
	m.free()
	return false
