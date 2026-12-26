extends RefCounted
## Нагруженные места: сколько процессора ест кадр, какой худший и какие функции дороже всех.
## Буквы: g - галеон с командой в море, b - бриг с командой у якоря, v - деревня на 32 человека, s - лагерь отряда из 12, c - город: набережная и рынок.
## m - много людей на палубе галеона: 0, 10, 20, 35, 60.
## h - обмер корпуса: пробоины те же, что при полном переборе всей обшивки, а мебель обмера не просит.
## Сравнивать две версии на одной машине подряд, с --fixed-fps 60. С ключом -d (отладчик) печатает ещё и функции с числом вызовов.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gbvsc"
	for c: String in only:
		await call("_" + c)
	t.ok(true, "замер")


## Прежний перебор: на каждый пояс вся обшивка. Медленно, зато нечему ошибиться.
func _slow_gaps(s: Yard.Ship) -> Array:
	var out := []
	var rows := s.rows()
	for i in s.stations.size() - 1:
		var a := s.stations[i]
		var b := s.stations[i + 1]
		for side: float in [-1.0, 1.0]:
			var k := 1 if side > 0.0 else 0
			var top := minf(float(a.top[k]), float(b.top[k]))
			for j in rows + 60:
				var lo := Yard._bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j, rows))
				var hi := Yard._bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 1, rows))
				if hi.y - Shaped.KEEL.x * 0.5 > top + 0.2 or Yard.even(s) and lo.y - Shaped.KEEL.x * 0.5 > top - Yard.SLIVER:
					break
				var shut := func(d: Dictionary) -> bool: return Yard.covers(d, j) and d.side != 0 and signf(float(d.side)) == side
				var taken := Yard._taken(s.skins, float(a.x), float(b.x), shut)
				taken.append_array(Yard._taken(s.inner, float(a.x), float(b.x), shut))
				taken.append_array(Turret.spans(s, i, j, side))
				taken.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
				var least := 0.6 if hi.y - Shaped.KEEL.x * 0.5 > top else 0.05
				var from := float(a.x)
				for q: Vector2 in taken + [Vector2(float(b.x), float(b.x))]:
					if q.x - from > least:
						out.append([i, side, j, snappedf(from, 0.001), snappedf(q.x, 0.001)])
					from = maxf(from, q.y)
	return out


func _h() -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 8, 30)
	await T.sec(8.0)
	for kind: String in ["cutter", "brig", "galleon", "liner1"]:
		var v := Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -1.0, 0)))
		await T.sec(2.0)
		for turn in 2 if v._len < 35.0 else 0:  # на линейном полный перебор шёл бы минуты
			if turn == 1:
				for x: float in [-0.25, 0.05, 0.3]:
					v.breach(v.global_transform * Vector3(v._wide * 0.5 * signf(x), 0.9, v._len * x), 0.6)
				await T.sec(0.3)
			var s: Yard.Ship = null
			for p in v.parts:
				if p.data.get("form", "") == "keel":
					s = Bilge._ship(v, p)
			for q in v.parts:
				match str(q.data.get("form", "")):
					"skin", "port":
						s.skins.append(q)
					"inner":
						s.inner.append(q)
			var u := Time.get_ticks_usec()
			var was := _slow_gaps(s)
			var t1 := Time.get_ticks_usec() - u
			u = Time.get_ticks_usec()
			var g := Yard.gaps(s)
			var t2 := Time.get_ticks_usec() - u
			g.pop_back()
			var now := g.filter(func(q: Array) -> bool: return int(q[2]) >= 0).map(func(q: Array) -> Array: return [q[2], q[3], q[4], snappedf(q[5], 0.001), snappedf(q[6], 0.001)])
			T.ok(was == now, "%s%s: щелей %d, перебором %d; %.1f мс вместо %.1f" % [kind, ", пробит" if turn == 1 else "", now.size(), was.size(), t2 / 1000.0, t1 / 1000.0])
			var room := v._room
			v._measure()
			var cols := v._cols.duplicate()
			var holes := v.bilge.holes.duplicate()
			T.ok(v.bilge._columns(v) == cols and v.bilge.holes == holes and absf(v._room - room) < 0.001, "%s: запомненный обмер тот же, что свежий: столбиков %d, дыр %d" % [kind, cols.size() / 5, holes.size()])
			u = Time.get_ticks_usec()
			v._measure()
			print("    обмер без новой обшивки %.1f мс" % ((Time.get_ticks_usec() - u) / 1000.0))
		# Гамак, стол и лавка прибавляются к обмеренному: итог тот же, что у полного обмера.
		v._measure()
		v._dirty = false
		v._redraw()
		var rev := v.deck_rev
		var took := 0
		var u := 0
		for e: Array in [["hammock", Vector3(0.9, 3.4, 1.0)], ["table", Vector3(-1.1, 3.0, -2.0)], ["bench", Vector3(-1.6, 3.0, -2.0)]]:
			u = Time.get_ticks_usec()
			v.attach(e[0], v.global_transform * Transform3D(Basis.IDENTITY, e[1]), Items.get_def(e[0]).part.size, {"berth": "b0"})
			took = maxi(took, Time.get_ticks_usec() - u)
		var quick: bool = not v._hull_dirty and v.deck_rev == rev
		var drawn := {}
		for m: String in v._laid:
			drawn[m] = (v._laid[m] as Array).duplicate(true)
		var clean := not v._dirty
		v._redraw()
		T.ok(clean and drawn == v._laid, "%s: стол и лавка легли в рисунок так же, как при полной перерисовке: множеств %d, вещей %d" % [kind, drawn.size(), drawn.values().reduce(func(n: int, e: Array) -> int: return n + e[0].size(), 0)])
		v._weigh()
		var a := [v.mass, v.center_of_mass, v.inertia, v._len, v._wide, v._room, v._solid_sum]
		var wood := v._solid.duplicate()
		v._measure()
		var b := [v.mass, v.center_of_mass, v.inertia, v._len, v._wide, v._room, v._solid_sum]
		var near := func(x: Variant, y: Variant) -> bool: return (x as Vector3).distance_to(y) < maxf((y as Vector3).length() * 1e-4, 0.001) if x is Vector3 else absf(float(x) - float(y)) < maxf(absf(float(y)) * 1e-4, 0.001)
		var same := wood.size() == v._solid.size()
		for i in wood.size() if same else 0:
			same = same and (wood[i] as Vector4).distance_to(v._solid[i]) < 0.01
		T.ok(quick and same and range(a.size()).all(func(i: int) -> bool: return near.call(a[i], b[i])), "%s: с мебелью вес, осадка и плавучесть те же, что после полного обмера: %s, клеток %d; на вещь %.1f мс" % [kind, str(a).left(90), wood.size(), took / 1000.0])
		if EngineDebugger.is_active():
			print("@@ обмер ", kind)
			EngineDebugger.profiler_enable("scripts", true)
			for i in 10:
				v._measure()
				v._redraw()
				await T.get_tree().process_frame
			EngineDebugger.profiler_enable("scripts", false)
			print("@@ конец")
		v.queue_free()
		await T.sec(0.5)


func _g() -> void:
	await _sail("galleon", 10, "галеон в море", true)


func _b() -> void:
	await _sail("brig", 8, "бриг на якоре", false)


func _sail(kind: String, n: int, name: String, go: bool) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	var s := G.folk.squad
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 8, 20)
	await T.sec(10.0)
	var ship := Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -1.6, 0)))
	await T.sec(4.0)
	await _see(name + ", пустой")
	_crowd(v, n)
	s.sea = true
	var roles := ["helm", "sail", "sail", "cook", "guard", "gun", "carp", "look", "sail", "gun"]
	for i in n:
		s.set_role(s.mates[i], roles[i], ship)
	s.go = go
	s.course = ship.global_rotation.y
	G.player.global_position = ship.global_position + Vector3(0, 9, 14)
	await T.sec(8.0)
	await _see("%s, команда %d" % [name, n])
	for m: Dictionary in s.mates.duplicate():
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates = []
	s.sea = false
	s.go = false
	ship.queue_free()
	await T.sec(1.0)


## l - то же на линейном первого ранга: постановка, 24 человека.
func _l() -> void:
	await _packed("liner1", [24])


## m - много людей на одной палубе: сколько стоит каждый следующий.
func _m() -> void:
	await _packed("galleon", [10, 20, 35, 60])


func _packed(kind: String, crews: Array) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	var s := G.folk.squad
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 8, 20)
	await T.sec(10.0)
	var u := Time.get_ticks_usec()
	var ship := Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -1.6, 0)))
	print("   %s: постановка %.0f мс" % [kind, (Time.get_ticks_usec() - u) / 1000.0])
	var top := 0.0
	for i in 240:
		var f := BuiltoStructure.cpu_time()
		await T.get_tree().process_frame
		top = maxf(top, (BuiltoStructure.cpu_time() - f) / 1000.0)
	print("   худший кадр после постановки %.1f мс" % top)
	G.player.global_position = ship.global_position + Vector3(0, 9, 14)
	await T.sec(4.0)
	print("   форм у корпуса %d, деталей %d" % [ship.get_shape_owners().size(), ship.parts.size()])
	await _see(kind + ", людей 0")
	var roles := ["sail", "sail", "gun", "gun", "carp", "guard", "gun", "sail", "cook", "look"]
	s.sea = true
	for n: int in crews:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q:
				G.folk.people.erase(q)
				q.queue_free()
		_crowd(v, n)
		for i in n:
			s.set_role(s.mates[i], "helm" if i == 0 else roles[i % roles.size()], ship)
		s.go = true
		s.course = ship.global_rotation.y
		await T.sec(20.0)
		await _see("%s, людей %d" % [kind, n])


func _crowd(v: Dictionary, n: int) -> void:
	var s := G.folk.squad
	s.mates = []
	for i in n:
		var m := {"village": v.id, "index": 400 + i, "name": "Матрос %d" % i, "trade": "wood", "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(G.player.global_position), "post": G.arr(G.player.global_position)}
		s.mates.append(m)
		s._bring(m)


func _v() -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	Ages.hurry(v)
	v.pop = 32
	G.player.set_physics_process(false)
	G.player.global_position = T.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 1, 0)
	await T.sec(35.0)
	await _see("деревня, жителей %d" % int(v.pop))


func _s() -> void:
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(T)
	await T.stand(o + Vector3(6, 0.4, 0))
	_crowd(v, 12)
	for m: Dictionary in G.folk.squad.mates:
		m.job = "own"
	await T.sec(30.0)
	await _see("лагерь отряда, 12 человек")
	G.folk.squad.mates = []


func _c() -> void:
	var D: RefCounted = load("res://tests/run_dockside.gd").new()
	D.T = T
	var w: Dictionary = await D._city()
	if w.is_empty():
		return
	var f := G.arr_xf(w.port.xf)
	G.player.set_physics_process(false)
	G.player.global_position = f * Vector3(0, 1.5, 4)
	await T.sec(60.0)
	await _see("город, набережная")
	G.player.global_position = (w.fire as Vector3) + Vector3(5, 1.0, 5)
	await T.sec(15.0)
	await _see("город, рынок")


func _see(name: String) -> void:
	var near := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.global_position.distance_to(G.player.global_position) < 40.0).size()
	print("== %s: людей %d (ближе 40 м %d), зверей %d, судов %d, вещей %d, деталей %d, узлов %d" % [name, G.folk.people.size(), near, G.fauna.list.size(), G.game.vehicles.get_child_count(), G.loose.get_child_count(), G.build.parts.size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	print("   физика: в движении %d, пар %d, групп %d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	var dbg := EngineDebugger.is_active()
	if dbg:
		print("@@ ", name)
		EngineDebugger.profiler_enable("scripts", true)
	var ms: Array[float] = []
	for i in 600:
		var u := BuiltoStructure.cpu_time()
		await T.get_tree().process_frame
		ms.append((BuiltoStructure.cpu_time() - u) / 1000.0)
	var worst := ms.duplicate()
	worst.sort()
	print("   кадр: среднее %.2f мс, середина %.2f, p95 %.2f, p99 %.2f, худшие %s, дольше 16 мс %d, дольше 30 мс %d" % [ms.reduce(func(k: float, e: float) -> float: return k + e, 0.0) / 600.0, worst[300], worst[570], worst[594], str(worst.slice(-4).map(func(e: float) -> float: return snappedf(e, 0.1))), worst.filter(func(e: float) -> bool: return e > 16.0).size(), worst.filter(func(e: float) -> bool: return e > 30.0).size()])
	if dbg:
		EngineDebugger.profiler_enable("scripts", false)
		print("@@ конец")
