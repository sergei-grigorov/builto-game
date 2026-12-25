extends RefCounted
## Звери: пасутся, пугаются, охота, туша, приручение, верховая езда, волк ночью, рыбалка, огород, сезоны.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var P := G.player
	var F := G.fauna
	var o := P.global_position
	var all: Array = Species.ALL.keys()
	# Парад зверей.
	var fwd := Vector3(-sin(P.yaw), 0, -cos(P.yaw))
	var right := Vector3(cos(P.yaw), 0, -sin(P.yaw))
	for i in all.size():
		var q := o + fwd * (6.0 + (i / 6) * 3.4) + right * ((i % 6) - 2.5) * 2.6
		var c := F.add(all[i], t.ground(q.x, q.z) + Vector3(0, 0.4, 0))
		c.tame = true
		c._yaw = P.yaw + 1.9
		c.set_physics_process(false)  # белый медведь и волк охотятся с первого кадра: на занятой машине парад успевал загрызть игрока
	await t.sec(1.6)
	await t.aim(o + fwd * 9.0 + Vector3(0, 0.6, 0))
	await t.shot("l_zoo")
	for c in F.list.duplicate():
		if c.kind != "deer":
			F.list.erase(c)
			c.queue_free()
	P.health = 100.0
	var deer: Creature = null
	for c in F.list:
		if c.kind == "deer":
			deer = c
			c.set_physics_process(true)
	# Поляна без деревьев и воды: иначе итог зависит от того, что выросло рядом.
	var glade := _glade(o)
	await t.stand(glade + Vector3(0, 0.3, 0))  # пока земля не встала, можно провалиться и погибнуть
	deer.global_position = t.ground(glade.x + 4.0, glade.z) + Vector3(0, 0.3, 0)
	await t.sec(0.3)
	deer.tame = false
	var d0 := deer.global_position
	await t.sec(2.0)
	t.ok(deer.state == "flee" and deer.global_position.distance_to(d0) > 3.0, "олень убегает: %.1f м" % deer.global_position.distance_to(d0))
	# Стрелой.
	t.give("arrow", 10)
	t.hold("bow")
	deer.state = "idle"
	deer.set_physics_process(false)
	deer.global_position = t.ground(P.global_position.x + 7, P.global_position.z) + Vector3(0, 0.3, 0)
	deer.set_physics_process(true)
	deer.state = "idle"
	deer._t = 9.0
	deer.tame = true
	for i in 9:
		deer.tame = true
		if deer.dead:
			break
		deer.velocity = Vector3.ZERO
		deer.state = "idle"
		deer.global_position = t.ground(P.global_position.x + 7, P.global_position.z) + Vector3(0, 0.1, 0)
		await t.aim(deer.global_position + Vector3(0, 0.95, 0))
		P.acts.press(0)
		await t.sec(0.9)
		if i == 0:
			await t.shot("l_bow")
		deer.global_position = t.ground(P.global_position.x + 7, P.global_position.z) + Vector3(0, 0.1, 0)
		await t.aim(deer.global_position + Vector3(0, 0.95, 0))
		P.acts.release()
		await t.sec(0.5)
	t.ok(deer.dead, "олень добыт стрелами, осталось %d" % int(deer.hp))
	if not deer.dead:
		deer.hurt(999, o, P)
	await t.sec(1.5)
	await t.put(deer.global_position + Vector3(1.4, 0.3, 0))
	t.hold("knife_iron")
	await t.aim(_middle(deer))
	print("    ", t.names())
	await t.shot("l_carcass")
	await t.do("Снять шкуру")
	await t.aim(_middle(deer))
	print("    ", t.names())
	for i in 8:
		if t.has_act("Разделать") >= 0:
			await t.do("Разделать")
	t.ok(P.bag.count("hide") > 0 and P.bag.count("meat") >= 6, "шкура %d, мясо %d, кости %d, жир %d" % [P.bag.count("hide"), P.bag.count("meat"), P.bag.count("bone"), P.bag.count("fat")])
	# Приручить лошадь и поехать.
	t.hold("apple", 5)
	var h := F.add("horse", t.ground(P.global_position.x + 2, P.global_position.z + 1) + Vector3(0, 0.3, 0))
	h.trust = 4.0
	await t.sec(0.5)
	print("    лошадь ", h.state, " ", h.global_position.distance_to(P.global_position), " рука ", P.acts.hand_id())
	t.give("apple", 5)
	t.give("saddle", 1)
	t.hold("apple", 5)
	await t.aim(h.global_position + Vector3(0, 1.0, 0))
	print("    ", t.names())
	await t.do("Покормить", 2)
	t.ok(h.tame, "лошадь приручена")
	t.hold("saddle")
	await t.aim(h.global_position + Vector3(0, 1.0, 0))
	await t.do("Оседлать")
	# Лошадь может стоять у дерева: подходим то справа, то слева.
	for i in 8:
		if P.mount == null:
			await t.put(h.global_position + h.global_basis.x * (1.3 if i % 2 == 0 else -1.3) + Vector3(0, 0.3, 0))
			await t.sec(0.25)
			await t.aim(h.global_position + Vector3(0, 1.0, 0))
			await t.do("Сесть")
	t.ok(P.mount == h, "сел верхом")
	P.stick = Vector2(0, -1)
	P.want_run = true
	var a := h.global_position
	await t.sec(3.0)
	await t.shot("l_ride")
	t.ok(h.global_position.distance_to(a) > 14.0, "скачет: %.1f м за 3 с" % h.global_position.distance_to(a))
	P.stick = Vector2.ZERO
	P.want_run = false
	P.dismount()
	await t.put(glade + Vector3(0, 0.3, 0))
	await t.sec(1.0)
	# Волк ночью: нападает, боится огня.
	G.sky.time = floorf(G.sky.time) + 0.95
	await t.sec(1.0)
	var w := F.add("wolf", t.ground(P.global_position.x + 9, P.global_position.z) + Vector3(0, 0.3, 0))
	P.health = 100.0
	t.hold("")
	await t.sec(5.0)
	t.ok(P.health < 100.0, "волк кусает ночью: здоровье %d" % int(P.health))
	await t.aim(w.global_position + Vector3(0, 0.6, 0))
	await t.shot("l_wolf")
	var f := G.fires.make(t.ground(P.global_position.x, P.global_position.z + 1.5), "hearth")
	f.fuel = 500.0
	f.ignite()
	await t.sec(1.5)
	P.health = 100.0
	await t.sec(4.0)
	t.ok(P.health > 80.0, "у костра волк отступил: здоровье %d, до него %.1f" % [int(P.health), w.global_position.distance_to(P.global_position) if is_instance_valid(w) else 99.0])
	await t.shot("l_campnight")
	F.list.erase(w)
	w.queue_free()
	# Огород.
	G.sky.time = floorf(G.sky.time) + 1.4
	# Дождь студит воздух, и морковь не растёт: здесь нужна ясная погода.
	G.sky.weather = "clear"
	G.sky._next_weather = 99.0
	G.sky.rain = 0.0
	var g: Vector3 = t.ground(P.global_position.x + 1.5, P.global_position.z - 1.5)
	t.hold("hoe_iron")
	await t.aim(g)
	await t.do("Вспахать", 2)
	t.hold("carrot", 4)
	await t.aim(g)
	print("    ", t.names())
	await t.do("Посеять")
	t.ok(G.flora.crops.size() > 0, "посеяно")
	t.hold("bucket_water", 1)
	await t.aim(g)
	await t.do("Вылить")
	for k: String in G.flora.crops:
		G.flora.crops[k].w = 1.2
	for i in 4:
		for k: String in G.flora.crops:
			G.flora.crops[k].w = 1.2
		G.flora.skip(1.0)
	t.hold("")
	await t.aim(g + Vector3(0, 0.1, 0))
	print("    ", t.names())
	await t.do("Собрать урожай")
	t.ok(P.bag.count("carrot") >= 4, "урожай собран: моркови %d" % P.bag.count("carrot"))
	# Рыбалка. Дикие хищники поблизости тут ни при чём.
	for c: Creature in F.list.duplicate():
		if not c.tame and str(Species.ALL[c.kind].mood) in ["wild", "angry"]:
			F.list.erase(c)
			c.queue_free()
	F.set_process(false)  # и новые не придут
	P.health = 100.0
	var s := _water()
	await t.put(s[0] + Vector3(0, 0.5, 0))
	await t.sec(5.0)
	t.hold("rod")
	await t.aim(s[1])
	P.pitch = 0.1
	await t.sec(0.3)
	await t.do("Забросить")
	await t.sec(1.8)
	print("    удочка: ", P.acts.angler.state, " ", t.names())
	t.ok(P.acts.angler.state == "wait", "поплавок на воде")
	await t.shot("l_fish")
	P.acts.angler._t = 0.1
	await t.till(func() -> bool: return t.has_act("Подсекай") >= 0, 6.0)  # клюёт недолго: ждём поклёвку, а не полсекунды
	print("    ", t.names())
	await t.do("Подсекай")
	var tm := 0.0
	while P.acts.angler.state == "fight" and tm < 40.0:
		P.acts.held = P.acts.angler._tension < 0.6
		await t.sec(0.1)
		tm += 0.1
	P.acts.held = false
	var n := 0
	for q in ["perch", "salmon", "cod", "tropic"]:
		n += P.bag.count("fish_" + q)
	t.ok(n > 0, "рыба поймана за %.0f с" % tm)
	F.set_process(true)
	# Времена года на одном месте.
	await t.put(o + Vector3(0, 0.5, 0))
	await t.sec(3.0)
	P.yaw = 0.6
	P.pitch = 0.0
	for q: Array in [["summer", 10.45], ["autumn", 17.45], ["winter", 24.45]]:
		G.sky.time = q[1]
		G.sky.weather = "clear"
		G.sky.snow_cover = 1.0 if q[0] == "winter" else 0.0
		G.sky.rain = 0.0
		G.flora.refresh_season()
		await t.sec(2.5)
		await t.shot("l_" + str(q[0]))
	G.sky.weather = "rain"
	G.sky.rain = 0.8
	await t.sec(2.0)
	await t.shot("l_snowfall")


func _water() -> Array:
	for r in range(1, 60):
		for i in 24:
			var a := i * TAU / 24.0
			var d := Vector3(cos(a), 0, sin(a))
			var p := G.player.global_position + d * r * 6.0
			if G.world.water_level(p.x, p.z) < -900.0:
				continue
			var e := p + d * 6.0
			if G.world.water_level(e.x, e.z) < -900.0 or G.world.height(e.x, e.z) > -0.8:
				continue
			for k in 12:
				var b := p - d * k * 0.5
				if G.world.water_level(b.x, b.z) < -900.0:
					return [Vector3(b.x, G.world.top(b.x, b.z), b.z), e]
	return [G.player.global_position, G.player.global_position]


func _glade(o: Vector3) -> Vector3:
	var best := o
	var most := -1.0
	for r in range(0, 9):
		for k in 12:
			var q := o + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * r * 3.0
			var h := G.world.height(q.x, q.z)
			var flat := absf(G.world.height(q.x + 4.0, q.z) - h) + absf(G.world.height(q.x, q.z + 4.0) - h)
			if h < 1.2 or flat > 1.2:
				continue
			var near := 9.0
			for c: Vector2i in G.flora._near:
				for it: Dictionary in G.flora._near[c].items:
					if FloraDefs.LIST[it.k].has("r"):
						near = minf(near, G.flat(it.p).distance_to(G.flat(q)))
			if near > most:
				most = near
				best = Vector3(q.x, h, q.z)
	return best


## Середина того, что видно: лежачая туша - не там, где стоял зверь.
func _middle(n: Node3D) -> Vector3:
	var box := AABB()
	for m: Node in n.find_children("*", "MeshInstance3D", true, false):
		var q := m as MeshInstance3D
		if q.is_visible_in_tree() and q.mesh != null:
			var b := q.global_transform * q.mesh.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
	return box.get_center()
