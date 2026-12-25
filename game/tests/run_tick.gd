extends RefCounted
## Сколько стоят люди и суда: кадр целиком, без людей, без судов, и каждая часть Folk порознь - в среднем и в худший раз.
## Сравнивают две версии игры: один и тот же файл кладут в обе. Буквы: v - деревня, s - судно с командой.

const PARTS: Array[String] = ["feud", "war", "trek", "exodus", "deeds", "trespass", "jail", "trial", "debts", "tavern", "gang", "culprit", "quarter", "fate", "throng", "gossip", "grudge", "lading", "refit", "shops", "lumber", "caravan", "harbor", "dockside", "beach", "freight", "parcel", "elder", "report", "squad", "crew", "fleet"]

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	G.player.set_physics_process(false)
	G.player.global_position = t.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 1, 0)
	await t.sec(25.0)
	await _all("деревня")
	await _ship(v)


func _ship(v: Dictionary) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var s := G.folk.squad
	var sea: Vector3 = Y._sea()
	G.player.global_position = sea + Vector3(0, 8, 20)
	await T.sec(12.0)
	await _all("море без судна")
	var ship := Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -1.6, 0)))
	await T.sec(6.0)
	await _all("галеон без людей")
	s.sea = true
	s.mates = []
	var roles := ["helm", "sail", "sail", "cook", "guard", "gun", "carp", "look", "sail", "gun"]
	for i in roles.size():
		var m := {"village": v.id, "index": 400 + i, "name": "Матрос %d" % i, "trade": "wood", "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(G.player.global_position), "post": G.arr(G.player.global_position)}
		s.mates.append(m)
		s._bring(m)
		s.set_role(m, roles[i], ship)
	s.go = true
	s.course = ship.global_rotation.y
	G.player.global_position = ship.global_position + Vector3(0, 9, 14)
	await T.sec(8.0)
	await _all("галеон, команда %d" % s.mates.size())


func _all(name: String) -> void:
	print("== %s: людей %d, зверей %d, судов %d, деталей %d" % [name, G.folk.people.size(), G.fauna.list.size(), G.game.vehicles.get_child_count(), G.build.parts.size()])
	var full := []
	var folk := []
	var boats := []
	# Вперемешку, чтобы чужая работа на машине легла на всех поровну.
	for i in 4:
		full.append(await _frames([]))
		folk.append(await _frames([G.folk]))
		boats.append(await _frames([G.game.vehicles]))
	var a := _mid(full)
	var b := _mid(folk)
	var c := _mid(boats)
	print("кадр: процесс %.2f, физика %.2f мс; люди: %.2f + %.2f; суда: %.2f + %.2f" % [a.x, a.y, a.x - b.x, a.y - b.y, a.x - c.x, a.y - c.y])
	var list := []
	for n in PARTS:
		var o: Variant = G.folk.get(n)
		if o == null or not o.has_method("tick"):
			continue
		var sum := 0
		var worst := 0
		for i in 300:
			var u := Time.get_ticks_usec()
			o.tick(0.0167)
			u = Time.get_ticks_usec() - u
			sum += u
			worst = maxi(worst, u)
			if i % 60 == 59:
				await T.get_tree().process_frame
		list.append([sum / 300.0, worst, n])
	list.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	print("части, мкс на кадр (худший): ", ", ".join(list.slice(0, 14).map(func(e: Array) -> String: return "%s %.0f (%d)" % [e[2], e[0], e[1]])))


func _mid(list: Array) -> Vector2:
	var x := list.map(func(v: Vector2) -> float: return v.x)
	var y := list.map(func(v: Vector2) -> float: return v.y)
	x.sort()
	y.sort()
	return Vector2((x[1] + x[2]) * 0.5, (y[1] + y[2]) * 0.5)


## Средний кадр, пока эти узлы стоят.
func _frames(off: Array) -> Vector2:
	for n: Node in off:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await T.sec(0.4)
	var a := 0.0
	var b := 0.0
	for i in 60:
		await T.get_tree().process_frame
		a += Performance.get_monitor(Performance.TIME_PROCESS)
		b += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	for n: Node in off:
		n.process_mode = Node.PROCESS_MODE_INHERIT
	return Vector2(a, b) / 60.0 * 1000.0
