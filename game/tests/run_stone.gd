extends RefCounted
## Валуны: поднять, поставить, бросить, расколоть одним другой.

var t: Node


func run(tt: Node, seed_v: int) -> void:
	t = tt
	await t.begin(seed_v)
	var P := G.player
	var it := _rock()
	t.ok(not it.is_empty(), "валун найден")
	if it.is_empty():
		return
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.touch()
	await _near(it.p)
	print("    ", t.names())
	await t.shot("s_rock")
	await t.do("Поднять")
	t.ok(P.acts.hand_id() == "boulder", "валун в руках")
	t.ok(G.flora.gone.has(it.id), "на месте его больше нет")
	await t.sec(0.5)
	await t.shot("s_hold")
	await t.do("Положить")
	await t.sec(1.2)
	var b := _loose()
	t.ok(b != null and P.acts.hand_id() == "", "валун стоит на земле")
	# Второй валун рядом: бросаем первый в него, пока не расколется.
	await t.aim(b.global_position)
	await t.do("Поднять")
	t.ok(P.acts.hand_id() == "boulder", "поднят снова")
	var g: Vector3 = t.ground(P.global_position.x + 2.2, P.global_position.z)
	var other := G.loose.spawn({"id": "boulder", "n": 1}, Transform3D(Basis.IDENTITY, g + Vector3(0, 0.35, 0)), Vector3.ZERO)
	await t.sec(0.8)
	await t.aim(other.global_position)
	await t.do("Бросить")
	await t.sec(0.35)
	await t.shot("s_throw")
	await t.sec(1.2)
	t.ok(not is_instance_valid(other) or float(other.notch.get("w", 0.0)) > 0.5, "бросок ударил по камню")
	P.bag.slots[P.bag.sel] = {"id": "boulder", "n": 1}
	P.bag.touch()
	if not is_instance_valid(other):
		other = G.loose.spawn({"id": "boulder", "n": 1}, Transform3D(Basis.IDENTITY, g + Vector3(0, 0.35, 0)), Vector3.ZERO)
		await t.sec(0.8)
	for i in 6:
		if not is_instance_valid(other) or other.is_queued_for_deletion():
			break
		await t.put(other.global_position + Vector3(-1.5, 0.2, 0))
		await t.aim(other.global_position)
		await t.do("Расколоть")
		await t.sec(0.3)
		if i == 0:
			await t.shot("s_smash")
	await t.sec(0.5)
	t.ok(not is_instance_valid(other), "валун расколот валуном")
	var n := 0
	for c: Node in G.loose.get_children():
		if (c as LooseItem).st.id == "stone":
			n += 1
	t.ok(n >= 3, "камни на земле: %d" % n)
	# Сменил ячейку - валун лёг на землю.
	P.bag.slots[P.bag.sel] = {"id": "boulder", "n": 1}
	P.bag.sel = (P.bag.sel + 1) % Bag.BELT
	P.bag.touch()
	await t.sec(0.6)
	t.ok(P.bag.count("boulder") == 0 and _loose() != null, "валун не прячется в рюкзак")
	await t.shot("s_end")


func _near(p: Vector3) -> void:
	await t.put(p + Vector3(1.3, 0.5, 0.3))
	await t.sec(0.6)
	await t.aim(p + Vector3(0, 0.15, 0))


## Ровно ли вокруг: на косогоре положенный валун укатился бы вниз.
func _level(p: Vector3) -> bool:
	for a in 8:
		if absf(G.world.height(p.x + cos(a * TAU / 8.0) * 3.0, p.z + sin(a * TAU / 8.0) * 3.0) - G.world.height(p.x, p.z)) > 0.35:
			return false
	return true


func _rock() -> Dictionary:
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].m == "rock" and it.s < 1.05 and it.p.y > 0.5 and _level(it.p):
				return it
	var o := G.player.global_position
	for r in range(1, 14):
		for a in 8:
			var q := o + Vector3(cos(a * TAU / 8.0), 0, sin(a * TAU / 8.0)) * r * 16.0
			for it: Dictionary in G.flora.items_of(Flora.cell(q)):
				if FloraDefs.LIST[it.k].m == "rock" and it.s < 1.0 and it.p.y > 0.8 and _level(it.p):
					return it
	return {}


func _loose() -> LooseItem:
	for c: Node in G.loose.get_children():
		if (c as LooseItem).st.id == "boulder" and not c.is_queued_for_deletion():
			return c
	return null
