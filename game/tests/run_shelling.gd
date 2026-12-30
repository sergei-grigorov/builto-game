extends RefCounted
## Наводка пушек и обстрел с моря. Буквы: a - сколько пускает люк и куда ложится ядро, h - наводит игрок сам, c - залп по приморскому городу:
## дома вдали рушатся моделями, люди бегут и возвращаются, u - изба из деталей, вдали, s - сколько это стоит кадру.

var T: Node
var P: Player
var v: Dictionary
var ship: Vehicle
var mate: Mate


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	P = G.player
	P.spared = true
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = floorf(G.sky.time) + 0.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ahcus"
	if not await scene(a[4] if a.size() > 4 else "frigate28"):
		return
	if only.contains("a"):
		await _aims()
		await _between()
	if only.contains("h"):
		await _by_hand()
	if only.contains("c"):
		await _town()
	if only.contains("u"):
		await _huts()
	if only.contains("s"):
		await _cost()


## Город у моря и судно на рейде бортом к нему.
func scene(kind: String, near := 95.0, at_port := false) -> bool:
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = T
	D.Y = load("res://tests/run_yard.gd").new()
	v = await D._city()
	if v.is_empty():
		return false
	G.sky.time = floorf(G.sky.time) + 0.42
	var c: Vector3 = v.fire
	var best := Vector3.INF
	var bd := INF
	for r: float in [near, near + 15.0, near + 30.0, near + 45.0, near + 60.0, near + 80.0, near + 110.0]:
		for i in 60:
			var p := c + Vector3(cos(i * TAU / 60.0), 0, sin(i * TAU / 60.0)) * r
			var ok := true
			for k in 17:
				var q := p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * (24.0 if k < 8 else 12.0 if k < 16 else 0.0)
				ok = ok and G.world.height(q.x, q.z) < -3.2 and G.world.water_level(q.x, q.z) > -900.0
			if not ok or not G.build.structure.near(Vector3(p.x, 1.0, p.z), 26.0).is_empty():
				continue
			# Оттуда должно быть видно побольше домов: не из-за холма и не вплотную.
			var n := 0
			var d := INF
			for l: Array in v.lots:
				var gap := Vector2(l[0] - p.x, l[2] - p.z).length()
				d = minf(d, gap)
				n += int(gap < 170.0 and _open_to(p + Vector3(0, 9, 0), Vector3(l[0], float(l[1]) + 3.0, l[2])))
			if d > 45.0 and -n < bd:
				bd = -n
				best = p
	if at_port:
		# На рейде порта: набережная и склады прямо перед бортом.
		var f := G.arr_xf(v.port.xf)
		for z: float in [58.0, 66.0, 78.0, 90.0, 105.0, 120.0, 140.0]:
			for x: float in [0.0, 14.0, -14.0, 28.0, -28.0, 42.0, -42.0]:
				var p := f * Vector3(x, 0, -z)
				var ok := true
				for k in 9:
					var q := p + f.basis * Vector3([-20, -10, 0, 10, 20, 0, 0, 14, -14][k], 0, [0, 0, 0, 0, 0, 7, -7, 6, -6][k])
					ok = ok and G.world.height(q.x, q.z) < -2.4
				if ok and at_port:
					best = Vector3(p.x, 0, p.z)
					at_port = false
	T.ok(best != Vector3.INF, "рейд найден: до площади %.0f м" % (G.flat(best).distance_to(G.flat(c)) if best != Vector3.INF else -1.0))
	if best == Vector3.INF:
		return false
	best.y = G.world.water_level(best.x, best.z)
	P.set_physics_process(false)
	P.global_position = best + Vector3(0, 9, 0)
	await T.sec(4.0)
	var to := ((c - best) * Vector3(1, 0, 1)).normalized()
	ship = Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z) + PI * 0.5), best + Vector3(0, 0.3, 0)), 3)
	ship.moored = true
	await T.sec(4.0)
	var s := G.folk.crew
	s.vessel = ship
	s._vessel_at = ship.global_position
	s.ashore = false
	s.mates.clear()
	s.rest.clear()
	for i in 46:
		var m := Complement.sailor(v, s)
		m.role = "helm" if i == 0 else "gun"
		if i < Complement.LIVE:
			s.mates.append(m)
		else:
			s.rest.append(m)
	s.alert = ""
	s.command("guns")
	await T.sec(3.0)
	mate = null
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q and m.role == "gun":
			mate = q.brain
	T.ok(mate != null and is_instance_valid(mate.ship), "артиллерист на борту, пушек %d" % ship.battery.guns.size())
	ship.battery.order("open")
	await T.till(func() -> bool: return ship.battery.slots.all(func(q: Dictionary) -> bool: return q.gun == null or ship.battery.ready(q)), 90.0)
	P.deck = ship
	load_all()
	return mate != null


static func _open_to(a: Vector3, b: Vector3) -> bool:
	for k in range(1, 12):
		var p := a.lerp(b, k / 12.0)
		if G.world.height(p.x, p.z) > p.y:
			return false
	return true


func load_all() -> void:
	for g in ship.battery.guns:
		g.data.load = true


## Поставить игрока к борту и повернуть взглядом на точку.
func face(at: Vector3) -> void:
	var n := (at - ship.global_position) * Vector3(1, 0, 1)
	var top := 0.0
	for p in ship.parts:
		if p.data.get("form", "") == "deck":
			top = maxf(top, p.xf.origin.y)
	P.global_position = ship.global_position + n.normalized() * (ship._wide * 0.5 - 0.9) + Vector3(0, top + 0.3, 0)
	var d := at - P.eye()
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await T.sec(0.2)


func _side(at: Vector3) -> Array:
	return ship.battery.guns.filter(func(g: Build.Piece) -> bool: return (-(ship.global_transform * g.xf).basis.z).dot((at - ship.global_position).normalized()) > 0.5)


func _aims() -> void:
	print("  наводка")
	var L := ship.battery.lay
	var c: Vector3 = v.fire
	var side := _side(c)
	var g: Build.Piece = side[side.size() / 2]
	var r := L.room(g)
	print("    люк пускает: вбок %.0f°, вниз %.0f°, вверх %.0f°, добивает на %.0f м" % [rad_to_deg(r.x), rad_to_deg(r.y), rad_to_deg(r.z), L.range_of(g)])
	T.ok(r.x > 0.12 and r.x <= Gunlaying.MOST.x and r.z > 0.1, "пушке есть куда повернуться")
	var bad := 0
	for q in ship.battery.slots:
		if q.gun == null:
			continue
		# Ствол в крайних положениях не задевает краёв люка.
		var m := L.room(q.gun)
		var h := Battery.hinge(q.port.data)
		var o := Battery.flat(q.gun)
		for e: Vector2 in [Vector2(m.x, 0), Vector2(-m.x, 0), Vector2(0, m.z), Vector2(0, -m.y)]:
			var d := o.basis * (Basis(Vector3.UP, e.x) * Basis(Vector3.RIGHT, e.y) * Vector3.FORWARD)
			var from := o * Gunlaying.HUB
			var k := ((q.at as Vector3) - from).dot(q.out) / d.dot(q.out)
			var x := from + d * k - (q.at as Vector3)
			var up := x.y
			var by := (x - Vector3(0, x.y, 0)).length()
			if absf(up) > float(h.tall) * 0.5 - 0.09 or by > float(h.wide) * 0.5 - 0.09:
				bad += 1
	T.ok(bad == 0, "ствол не задевает краёв люка ни в одном крайнем положении: %d" % bad)
	# Куда ложатся ядра: считаем полёт так же, как летит само ядро.
	var worst := 0.0
	for far: float in [30.0, 60.0, 100.0, 150.0]:
		var o := ship.global_transform * Battery.flat(g)
		var at := o.origin - o.basis.z.normalized() * Vector3(1, 0, 1) * far
		at.y = 1.0
		var a := Gunlaying.solve(o, at)
		var m := Gunlaying.mouth(o, Vector2(a.x, a.y))
		var p := m[0]
		var w := m[1] * Gunlaying.SPEED
		while G.flat(p - o.origin).length() < far and p.y > -20.0:
			w.y -= 9.8 / 60.0
			p += w / 60.0
		worst = maxf(worst, absf(p.y - at.y))
		print("    до цели %.0f м: подъём %.1f°, по высоте мимо на %.2f м" % [far, rad_to_deg(a.y), p.y - at.y])
	T.ok(worst < 0.8, "ядро падает, куда навели: мимо не больше %.2f м" % worst)
	# Цель сбоку, но в пределах люка: пушка поворачивается к ней.
	await face(c)
	var o := ship.global_transform * Battery.flat(g)
	var at := o.origin + (o.basis.z * -90.0).rotated(Vector3.UP, r.x * 0.7)
	at.y = 1.5
	L.point(g, {"at": at, "foe": null})
	await T.till(func() -> bool: return L.goals.is_empty(), 20.0)
	T.ok(absf(Gunlaying.aim_of(g).x - r.x * 0.7) < 0.03, "повернулась на %.1f° из %.1f°" % [rad_to_deg(Gunlaying.aim_of(g).x), rad_to_deg(r.x)])
	var d := L.barrel(g)[1]
	T.ok(absf(angle_difference(atan2(-d.x, -d.z), atan2(-(at - o.origin).x, -(at - o.origin).z))) < 0.04, "ствол смотрит на цель")
	var box := AABB()
	for p: Vector3 in Gunlaying._halves[1].get_faces() if Gunlaying._halves.size() == 2 else PackedVector3Array():
		box = AABB(p, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(p)
	T.ok(box.size.z > 1.5 and box.size.x < 0.45 and box.size.y < 0.45, "ствол отделён от станка: %s" % box.size.snappedf(0.01))
	T.ok(L._pair.size() == 2 and L._pair[0].multimesh.instance_count == L._on.size(), "повёрнутых пушек %d, рисуются двумя вызовами" % L._on.size())
	# Цель далеко за краем люка: не бьют, а говорят, куда довернуть.
	load_all()
	var off := o.origin + (o.basis.z * -90.0).rotated(Vector3.UP, r.x + 0.6)
	await face(off)
	var n := mate.fire_all({"at": off, "foe": null, "far": 90.0, "sky": false})
	T.ok(n == 0 and int(mate.last.off) > 0 and float(mate.last.turn) > 0.3, "цель за краем люка: не бьют, довернуть влево на %.0f°" % rad_to_deg(float(mate.last.turn)))


## Своё судно вошло под выстрел: пушки молчат, а в пустую воду и мимо него бьют.
func _between() -> void:
	print("  свои на линии огня")
	var L := ship.battery.lay
	var side := _side(v.fire)
	var g: Build.Piece = side[side.size() / 2]
	var o := ship.global_transform * Battery.flat(g)
	var at := o.origin - o.basis.z * 90.0
	at.y = 5.0
	var own := Shipwright.spawn("sloop", Transform3D(ship.global_basis, (o.origin - o.basis.z * 30.0) * Vector3(1, 0, 1) + Vector3(0, 0.3, 0)), 4)  # на воду: ниже оно сразу тонет
	own.freeze = true
	await T.sec(1.0)
	load_all()
	await face(at)
	T.ok(not own.sunk, "шлюп на плаву")
	P.vehicle = own  # на нём сам игрок: теперь судно своё
	var was := L.ours(g, at)
	var aside := L.ours(g, o.origin - o.basis.z * 12.0)
	mate.fire_all({"at": at, "foe": null, "far": 90.0, "sky": false})
	P.vehicle = null
	T.ok(was == own and aside == null, "видит своё судно на линии, а не дошло до него - не помеха")
	T.ok(int(mate.last.ours) > 0, "молчат, чтобы не попасть в своих: %d" % int(mate.last.ours))
	# Чужое - последним: полный залп его топит.
	load_all()
	await face(at)
	var free := mate.fire_all({"at": at, "foe": null, "far": 90.0, "sky": false})
	T.ok(L.ours(g, at) == null and free + int(mate.last.wait) > 0, "чужое судно не помеха: бьют %d" % free)
	own.queue_free()
	await T.till(func() -> bool: return ship.battery._moves.is_empty() and L.goals.is_empty(), 25.0)


func _by_hand() -> void:
	print("  наводит игрок")
	var L := ship.battery.lay
	var side := _side(v.fire)
	var g: Build.Piece = side[side.size() / 2]
	var o := ship.global_transform * Battery.flat(g)
	P.global_position = o * Vector3(0, -0.4, 1.5)
	load_all()
	ship.battery.order("open")
	await T.till(func() -> bool: return Battery.is_out(g) and ship.battery._moves.is_empty(), 60.0)
	g.data.load = true
	Gunlaying.take(ship, g)
	var r := L.room(g)
	# В обе стороны: одну можно угадать по прежней наводке.
	for k: float in [-0.6, 0.6]:
		var d := (o.basis * -Vector3.BACK).rotated(Vector3.UP, r.x * k) + Vector3(0, 0.02, 0)
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = asin(d.normalized().y)
		await T.sec(4.0)
		T.ok(Gunlaying.held() and absf(Gunlaying.aim_of(g).x - r.x * k) < 0.08, "ствол идёт за взглядом: %.1f° при %.1f°" % [rad_to_deg(Gunlaying.aim_of(g).x), rad_to_deg(r.x * k)])
	var names := P.acts.list.map(func(a: Dictionary) -> String: return str(a.n))
	print("    ", names, " ", P.acts.label.replace("\n", " | "))
	T.ok(names.size() > 0 and names[0] == Lang.t("Выстрелить") and Lang.t("Хватит наводить") in names, "кнопки: выстрелить, хватит наводить")
	(P.acts.list[0].fn as Callable).call()
	await T.sec(0.3)
	T.ok(not g.data.get("load", false), "выстрелил сам")
	P.global_position += Vector3(0, 0, 0) + o.basis.z * 6.0
	await T.sec(0.3)
	T.ok(Gunlaying.mine.is_empty(), "отошёл - пушку отпустил")
	await T.till(func() -> bool: return ship.battery._moves.is_empty(), 20.0)


## Сколько домов ещё целы.
func _whole() -> int:
	return (v.lots as Array).filter(func(l: Array) -> bool: return int(l[6]) == 1 and Ruins.stage(l[4]) < 0).size()


func _town() -> void:
	print("  залпы по городу")
	var town: Quarter.Town = G.folk.quarter.towns.get(v.id)
	T.ok(town != null and (v.lots as Array).size() > 10, "город виден с рейда: домов %d" % (v.get("lots", []) as Array).size())
	if town == null:
		return
	var was := _whole()
	var rep := int(v.rep)
	var pick := _mark()
	var balls := 0
	for k in 7:
		load_all()
		ship.battery.order("open")
		await T.till(func() -> bool: return ship.battery.slots.all(func(q: Dictionary) -> bool: return q.gun == null or ship.battery.ready(q)), 40.0)
		await face(pick)
		var n := mate.fire_all()
		balls += n
		if k == 0:
			print("    первый залп: ", mate.last, " цель ", Gunlaying.sight(P.eye(), P.look(), ship).at.snappedf(0.1), " хотели ", pick.snappedf(0.1))
			T.ok(n >= 5, "борт бьёт: %d" % n)
		await T.sec(6.0)
		if k == 0:
			T.ok(G.folk.cannonade.under.has(v.id), "город под огнём")
			T.ok(G.folk.throng.town == null or G.folk.throng.hurried(), "прохожие бегут")
	await T.sec(6.0)
	var C := G.folk.cannonade
	var u: Dictionary = C.under.get(v.id, {})
	var st := {}
	for l: Array in v.lots:
		st[Ruins.stage(l[4])] = int(st.get(Ruins.stage(l[4]), 0)) + 1
	print("    ядер %d, попаданий %s, по стадиям %s, разрушено %s, погибло %s" % [balls, v.get("shelled", {}).values().map(func(q: Array) -> int: return q[0]), st, u.get("down"), u.get("dead")])
	# С близкого рейда дома стоят из деталей: такие считает само дело, см. Cannonade._fallen.
	T.ok(_whole() < was or int(u.get("down", 0)) > 0, "целых домов %d -> %d, разрушено %s" % [was, _whole(), u.get("down")])
	T.ok(int(v.rep) < rep and int(v.rep) < -20, "имя рухнуло: %d -> %d" % [rep, v.rep])
	C.under[v.id].until = 0
	await T.sec(1.0)
	T.ok(C.under.is_empty() and G.folk.people.all(func(q: Variant) -> bool: return not is_instance_valid(q) or (q as Person).alarm.get("do", "") != "shell"), "обстрел кончился: никто больше не бежит")


## Во что целить: дом, который с судна видно лучше других.
func _mark() -> Vector3:
	var best: Vector3 = v.fire
	var bd := INF
	for l: Array in v.lots:
		if int(l[6]) != 1:
			continue
		var p := Quarter.xf(l).origin + Vector3(0, 1.8, 0)
		var d := p.distance_to(ship.global_position)
		var y := absf(ship.battery.lay.beyond(_side(p)[0] if not _side(p).is_empty() else ship.battery.guns[0], p))
		if d + y * 400.0 < bd:
			bd = d + y * 400.0
			best = p
	return best


## Постройка из деталей, когда её участок спит: у неё нет тел, но ядро её находит.
func _huts() -> void:
	print("  изба из деталей")
	var pick := -1
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if v.done[i] in ["house", "rich", "barrack", "smith", "craft"] and not Fate._rest_of(G.vec(v.plots[i]), v.done[i]).is_empty():
			pick = i
	T.ok(pick >= 0, "изба есть: %s" % [v.done[pick] if pick >= 0 else "-"])
	if pick < 0:
		return
	var o := G.vec(v.plots[pick])
	var had := Fate._rest_of(o, v.done[pick]).size()
	var from := o + ((ship.global_position - o) * Vector3(1, 0, 1)).normalized() * 7.0 + Vector3(0, 24.0, 0)  # круто сверху: на пути нет соседних домов
	print("    до игрока %.0f м, деталей %d" % [P.global_position.distance_to(o), had])
	var falls := G.loose.get_child_count()
	for k in 7:
		Shot.fire(from + Vector3(k * 0.2 - 0.6, 0, 0), (o + Vector3(0, 1.6, 0) - from).normalized() * Gunlaying.SPEED, "ball", 260.0, null).mine = true
		await T.sec(0.7)
	await T.sec(4.0)
	var left := Fate._rest_of(o, v.done[pick]).size()
	T.ok(left < had * 0.7, "детали снимает вдали: %d -> %d" % [had, left])
	T.ok((v.get("ruin", {}) as Dictionary).has(str(pick)) or (v.get("gone", {}) as Dictionary).has(str(pick)), "записано, что чинить")
	T.ok(G.loose.get_child_count() < falls + 12, "обломки физикой не сыплются: +%d" % (G.loose.get_child_count() - falls))
	T.ok(G.folk.cannonade._shed.is_empty() and G.folk.cannonade._marked.is_empty(), "всё намеченное снято")


## Цена: три десятка ядер в воздухе над городом сразу.
func _cost() -> void:
	print("  сколько стоит")
	var C := G.folk.cannonade
	var pick := _mark()
	await face(pick)
	await T.sec(1.0)
	var worst := [0, 0]
	for part in 2:
		var all: Array[int] = []
		for k in 180:
			if part == 1 and k % 4 == 0 and k < 150:
				var from := ship.global_position + Vector3(G.rng.randf_range(-12, 12), 4, G.rng.randf_range(-12, 12))
				var o := Transform3D(Basis.IDENTITY, from)
				var a := Gunlaying.solve(o, pick + Vector3(G.rng.randf_range(-25, 25), 0, G.rng.randf_range(-25, 25)))
				var m := Gunlaying.mouth(o, Vector2(a.x, a.y))
				Shot.fire(m[0], m[1] * Gunlaying.SPEED, "ball", 260.0, null).mine = true
			var t0 := Time.get_ticks_usec()
			C.tick(1.0 / 60.0)
			var shots := G.game.get_children().filter(func(n: Node) -> bool: return n is Shot and not n.is_queued_for_deletion())
			for s: Shot in shots:
				s._physics_process(0.0)
			all.append(Time.get_ticks_usec() - t0)
			await T.get_tree().process_frame
		all.sort()
		worst[part] = all[int(all.size() * 0.95)]
		print("    %s: в среднем %d мкс, девятнадцать из двадцати не дольше %d, худший %d" % [["тишина", "обстрел"][part], all.reduce(func(x: int, y: int) -> int: return x + y, 0) / all.size(), worst[part], all[-1]])
	var t1 := Time.get_ticks_usec()
	for k in 20:
		C.track(ship.global_position + Vector3(0, 4, 0), pick - ship.global_position)
	print("    дома на пути ядра: %d мкс на выстрел" % ((Time.get_ticks_usec() - t1) / 20))
	T.ok(worst[1] < 1500, "обстрел стоит кадру не больше полутора миллисекунд: %d мкс" % worst[1])
