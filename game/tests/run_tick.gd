extends RefCounted
## Сколько стоят люди и суда: кадр целиком, без людей, без судов, и каждая часть Folk порознь - в среднем и в худший раз.
## Сравнивают две версии игры: один и тот же файл кладут в обе. Запускать с --fixed-fps 60: тогда на кадр всегда один шаг физики.
## Считается время главного потока на процессоре, а не по часам: занятая другими прогонами машина его почти не портит.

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
	print("кадр: %.2f мс, из них люди %.2f, суда %.2f; разброс кадра %.2f" % [a, a - b, a - c, float(full.max()) - float(full.min())])
	var list := []
	for n in PARTS:
		var o: Variant = G.folk.get(n)
		if o == null or not o.has_method("tick"):
			continue
		# Трижды по пять секунд, берут самый тихий раз: чужая работа только добавляет, а своё редкое дело попадает в каждый.
		var sum := INF
		var worst := INF
		for k in 3:
			var all := 0
			var top := 0
			for i in 300:
				var u := Time.get_ticks_usec()
				o.tick(0.0167)
				u = Time.get_ticks_usec() - u
				all += u
				top = maxi(top, u)
				if i % 60 == 59:
					await T.get_tree().process_frame
			sum = minf(sum, all / 300.0)
			worst = minf(worst, top)
		list.append([sum, worst, n])
	list.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	print("части, мкс на кадр (худший), всего %.0f: " % list.reduce(func(k: float, e: Array) -> float: return k + float(e[0]), 0.0), ", ".join(list.slice(0, 14).map(func(e: Array) -> String: return "%s %.0f (%d)" % [e[2], e[0], e[1]])))


func _mid(list: Array) -> float:
	var x := list.duplicate()
	x.sort()
	return (float(x[1]) + float(x[2])) * 0.5


## Сколько главный поток пробыл на процессоре, мкс. Ядро обновляет это раз в несколько миллисекунд: годится на сотню кадров, не на вызов.
static func _cpu() -> float:
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ)
	return float(f.get_line().get_slice(" ", 0)) / 1000.0 if f else float(Time.get_ticks_usec())


## Средний кадр, пока эти узлы стоят, мс.
func _frames(off: Array) -> float:
	for n: Node in off:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await T.sec(0.4)
	var u := _cpu()
	for i in 120:
		await T.get_tree().process_frame
	u = _cpu() - u
	for n: Node in off:
		n.process_mode = Node.PROCESS_MODE_INHERIT
	return u / 120.0 / 1000.0
