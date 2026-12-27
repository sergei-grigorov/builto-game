extends RefCounted
## Шестьдесят суток жизни восьми деревень и города. f - игрока нет рядом, всё идёт по часам; n - игрок живёт в одной из деревень, и она
## живёт по-настоящему, 5 - вдали, заглядывая раз в пять суток, а не каждые; остальные по часам. Судьбу мест не трогаем: пустеть им положено, но редко. Вырождения быть не должно.

const DAYS := 60


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "f"
	var F := G.folk
	var P := G.player
	var list: Array = []
	var city: Dictionary = {}
	for v: Dictionary in F.around(P.global_position, 4):
		if v.get("wild", false):
			continue
		Ages.hurry(v)
		if v.has("empty"):
			continue
		if v.get("city", false) or v.get("town", false) and city.is_empty():
			city = v
		if list.size() < 8 and (v.done as Array).size() > 3:
			list.append(v)
		if list.size() >= 8 and not city.is_empty():
			break
	if not city.is_empty() and not list.has(city):
		list.append(city)
	t.ok(list.size() >= 8, "поселений под наблюдением %d, город: %s" % [list.size(), city.get("name", "нет")])
	var start := list.map(func(v: Dictionary) -> int: return int(v.pop))
	var low := start.duplicate()
	var hungry := list.map(func(_v: Dictionary) -> int: return 0)
	var built := list.map(func(v: Dictionary) -> int: return (v.done as Array).size())
	_line(list)
	var home: Dictionary = list[0]
	for v: Dictionary in list:
		Larder.book[v.id] = []
	if only.contains("n"):
		await t.stand((home.fire as Vector3) + Vector3(5, 0.8, 5))
		await t.sec(8.0)
	else:
		P.set_physics_process(false)
		P.global_position = home.p + Vector3(0, 400, 0)
	var ages := 0.0
	var seen_low := 99
	var leap := 5 if only.contains("5") else 1  # 5 - как игрок, что заходит раз в пять суток
	for day in range(0, DAYS, leap):
		for part in 4 if only.contains("n") else 1:
			var step := 0.25 if only.contains("n") else float(leap)
			if only.contains("n"):
				# Как после сна: часы вперёд, потом несколько минут вживую.
				G.sky.skip(step * 24.0 - 0.6)
				G.flora.skip(step)
				Engine.time_scale = 4.0
				await t.sec(8.0)
				Engine.time_scale = 1.0
				P.food = 90.0
				P.thirst = 90.0
				P.fresh = 90.0
				P.health = 100.0
				if P.dead:
					t.ok(false, "день %d: игрок погиб у костра" % day)
					P.respawn()
					G.hud.close()
				if P.global_position.distance_to(home.fire) > 30.0:
					await t.stand((home.fire as Vector3) + Vector3(5, 0.8, 5))
				seen_low = mini(seen_low, F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, home)).size())
			else:
				G.sky.time += step
				await t.sec(0.3)
		for i in list.size():
			var v: Dictionary = list[i]
			if not F._live.has(v.id):
				Ages.hurry(v)
			low[i] = mini(low[i], int(v.pop))
			hungry[i] += leap * int(Larder.hungry(v))
		if leap > 1 or day % 5 == 4:
			_line(list)
	print("    на глазах в %s было не меньше %d" % [home.name, seen_low])
	print("    самое малое %s, голодных суток %s, построек %s -> %s" % [low, hungry, built, list.map(func(v: Dictionary) -> int: return (v.done as Array).size())])
	for i in list.size():
		var d: Array = list[i].done
		if hungry[i] >= DAYS / 3:
			print("    голодает %s: людей %d, огородов %d, загонов %d, причал %s, сверх потолка %d, просят %s" % [list[i].name, int(list[i].pop), d.count("field"), d.count("pen"), d.has("pier"), int(list[i].get("over", 0)), list[i].get("want", "-")])
	for i in list.size():
		if hungry[i] > 0:
			_books(list[i])
	for v: Dictionary in list:
		var why := {}
		for e: Dictionary in Graves.book(v).get("list", []) if not v.has("empty") else []:
			var k := str(e.get("y", ""))
			why[k] = int(why.get(k, 0)) + 1
		print("    %s: могил по причинам %s" % [v.name, why])
	var now := list.map(func(v: Dictionary) -> int: return int(v.pop))
	var gone := list.filter(func(v: Dictionary) -> bool: return v.has("empty"))
	ages = float(now.reduce(func(x: int, y: int) -> int: return x + y, 0)) / maxf(1.0, start.reduce(func(x: int, y: int) -> int: return x + y, 0))
	t.ok(gone.size() <= 2, "опустело %d: %s" % [gone.size(), gone.map(func(v: Dictionary) -> String: return "%s (%s)" % [v.name, v.get("why", v.get("ebb", {}).get("why", "?"))])])
	t.ok(ages > 0.75, "людей стало %.2f от прежнего: %s -> %s" % [ages, start, now])
	t.ok(list.filter(func(v: Dictionary) -> bool: return not v.has("empty") and int(v.pop) < 4).size() <= 1, "еле живых нет")
	t.ok(range(list.size()).all(func(i: int) -> bool: return hungry[i] < DAYS / 3), "никто не голодает треть срока")
	t.ok(range(list.size()).all(func(i: int) -> bool: return (list[i].done as Array).size() >= built[i] or list[i].has("empty") or list[i].has("ebb")), "построек не убыло")
	t.ok(list.all(func(v: Dictionary) -> bool: return v.has("empty") or not Kin.lonely(v)), "мужчины и женщины есть везде")
	if only.contains("n"):
		t.ok(home.has("empty") or seen_low >= 1, "при игроке деревня не вымерла: %d жителей" % int(home.pop))


## Приход и расход по пять суток: порций в сутки и откуда, сколько съедали, сколько дней шла чёрная полоса и что осталось.
func _books(v: Dictionary) -> void:
	print("    припасы, %s: пашни %d участков на %.0f порций" % [v.name, (v.get("acres", []) as Array).size(), Larder._land(v)])
	var rows: Array = Larder.book[v.id]
	var i := 0
	while i < rows.size():
		var from := float(rows[i][0])
		var days := 0.0
		var ate := 0.0
		var got := 0.0
		var bad := 0.0
		var part := PackedFloat32Array()
		part.resize(Larder.FROM.size())
		var left := 0.0
		while i < rows.size() and float(rows[i][0]) < from + 5.0:
			var r: Array = rows[i]
			var dt := float(r[1])
			days += dt
			got += float(r[3]) * dt
			ate += float(r[4]) * dt
			bad += dt * int(r[5])
			for k in part.size():
				part[k] += (r[2] as PackedFloat32Array)[k] * dt
			left = float(r[6])
			i += 1
		days = maxf(days, 0.001)
		print("      день %5.1f: приход %.0f, едят %.0f, худых дней %.1f, осталось %.0f | %s" % [from, got / days, ate / days, bad, left, ", ".join(range(part.size()).map(func(k: int) -> String: return "%s %.0f" % [Larder.FROM[k], part[k] / days]))])


func _line(list: Array) -> void:
	print("    день %5.1f  " % G.sky.time, " ".join(list.map(func(v: Dictionary) -> String: return "%s %d+%d%s еды%.0f дом%d" % [str(v.name).left(7), int(v.pop), (v.get("kids", []) as Array).size(), "!" if v.has("empty") else "~" if v.has("ebb") else "", Larder.days(v), (v.done as Array).size()])), "  войн ", G.folk.war.wars.size(), " судов ", G.game.vehicles.get_child_count())
