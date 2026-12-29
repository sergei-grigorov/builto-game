extends RefCounted
## Строительные леса: чертёж, корпус не задет, игрок доходит до верха и на палубу, отряд ставит, шьёт с настила и разбирает, спуск, запись.
## Буквы: a - чертёж и вид, b - игрок поднимается, c - отряд ставит и разбирает, d - наращивание, спуск и запись,
## e - приказан один спуск, а леса стоят: отряд сам их разбирает и спускает (отдельным прогоном: остов уходит на воду).

var S: RefCounted
var O: RefCounted
var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "abcd"
	S = load("res://tests/run_slipway.gd").new()
	O = load("res://tests/run_orders.gd").new()
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var land: Vector3 = S._shore(t)
	t.ok(land != Vector3.INF, "берег нашёлся")
	if land == Vector3.INF:
		return
	P.set_physics_process(false)
	P.global_position = land + Vector3(0, 6, 0)
	await t.sec(5.0)
	P.set_physics_process(true)
	await t.put(Vector3(land.x, G.world.top(land.x, land.z) + 0.4, land.z))
	var s := G.folk.squad
	O._hire(s, G.folk.around(P.global_position, 3)[0], 4)
	s.order({}, "stay", true)
	t.ok(Scaffold.lay(s, {}) != "", "без судна лесов не ставят: %s" % Scaffold.lay(s, {}))
	var sh := yard(s, 13.0)
	t.ok(sh != null and sh.ribs.size() >= 7, "остов 13 м на стапеле, шпангоутов %d" % (sh.ribs.size() if sh else 0))
	if sh == null:
		return
	if only.contains("e"):
		await _down(t, s, sh)
		return
	if only.contains("a"):
		await _shape(t, sh)
	if only.contains("b"):
		await _walk(t, sh)
	if only.contains("c"):
		await _crew(t, s, sh)
	if only.contains("d"):
		await _rest(t, s)


## Стапель, киль и шпангоуты сразу, без ожидания: теми же шагами, что и отряд.
func yard(s: Squad, l: float) -> Yard.Ship:
	s.store = {"log": 900, "plank": 900, "stick": 900, "rope": 90}
	if s.lay_slip(l) != "":
		return null
	for i in 60:
		if not s.site.has("slip") or int(s.site.slip.done) >= int(s.site.slip.n):
			break
		var st := s._slip(null)
		(st[0].fn as Callable).call()
	s.site = {}
	var d := Slip.close(s.depot, 60.0)
	G.player.global_position = (d.top as Vector3) + (d.dir as Vector3).cross(Vector3.UP) * 6.0 + Vector3(0, 0.6, 0)
	if s.lay_keel(l) != "" or not s.site.has("keel"):
		return null
	var k: Dictionary = s.site.keel
	G.build.add("keel", k.xf, k.size, k.data)
	frame(s, "ribs")
	s.site = {}
	return s.ship()


func frame(s: Squad, what: String, most := 9999) -> int:
	var n := 0
	while n < most:
		var sh := s.ship()
		var p := s.next_part(sh, what)
		if p.is_empty():
			break
		G.build.add(p.item, p.xf, p.size, p.data, true)
		Yard.placed(p.item, p.data, sh.keel)
		n += 1
	return n


func all(rid: int) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for p: Build.Piece in G.build.parts.values():
		if int(p.data.get("scaf", 0)) == rid:
			out.append(p)
	return out


func wipe(rid: int) -> void:
	G.build.lifting = true
	for p in all(rid):
		G.build.remove(p.id)
	G.build.lifting = false
	Scaffold.touch(rid)


## Какие детали лесов задевают корпус: перебор столкновений всех со всеми.
func cuts(rid: int) -> Array[String]:
	var hull: Array[Build.Piece] = []
	for p: Build.Piece in G.build.parts.values():
		if (int(p.data.get("keel", 0)) == rid or int(p.data.get("rid", 0)) == rid) and not Rig.soft(p):
			hull.append(p)
	var out: Array[String] = []
	for q in all(rid):
		var own := G.build.solids(q)
		for p in hull:
			var hit := false
			for a in own:
				for b in G.build.solids(p):
					hit = hit or Scaffold.meet(q.xf * Scaffold._points(a), p.xf * Scaffold._points(b))
			if hit:
				out.append("%s и %s" % [q.data.key, p.data.get("form", p.item)])
				break
	return out


func _shape(t: Node, sh: Yard.Ship) -> void:
	print("  --- чертёж")
	for o: Dictionary in [{}, {"sides": 1}, {"bow": true, "stern": true}, {"tiers": 1}]:
		var us := Time.get_ticks_usec()
		var d := Scaffold.plan(sh, o)
		us = Time.get_ticks_usec() - us
		print("    ", o, " ", d.why, " ", d.need, " ярусы ", d.lv, " узлов ", d.ring.size() / 2, ", мс ", us / 1000)
		t.ok(d.bad == "" and not d.parts.is_empty(), "чертёж %s: %s" % [o, d.bad])
		var before := Scaffold.standing(sh.rid, sh.xf.origin, sh.len()).size()
		t.ok(before == 0, "расчёт ничего не ставит")
		Scaffold.build(sh, o)
		var bad := cuts(sh.rid)
		t.ok(bad.is_empty(), "корпус не задет: %s" % [bad.slice(0, 6)])
		# Стойки снаружи самого широкого места шпангоутов.
		var close := 9.0
		for p in all(sh.rid):
			if p.data.k == "pole":
				var q := sh.xf.affine_inverse() * p.xf.origin
				for r in sh.ribs:
					if absf(float(r.data.x) - q.x) < 0.8:
						close = minf(close, absf(q.z) - float(r.data.w))
		t.ok(close > 0.25, "от шпангоута до стоек %.2f м" % close)
		# Все ноги на грунте, все детали держатся: расчёт прочности никого не роняет.
		var feet := 0
		var hang := 0
		for p in all(sh.rid):
			if p.data.has("foot"):
				feet += 1
				var e := p.xf * Vector3(-p.size.x * 0.5, 0, 0)
				if e.y > G.world.top(e.x, e.z) + 0.05 or e.y < G.world.top(e.x, e.z) - 0.35:
					hang += 1
			G.build._dirty[p.id] = true
		var n := all(sh.rid).size()
		await t.sec(3.0)
		t.ok(hang == 0, "ног на грунте %d, мимо %d" % [feet, hang])
		t.ok(all(sh.rid).size() == n and n == d.parts.size(), "всё держится: было %d, стало %d" % [n, all(sh.rid).size()])
		t.ok((Scaffold.plan(sh, o).parts as Array).is_empty(), "второй раз ставить нечего")
		if not o.has("tiers"):
			var top: float = (d.lv as Array)[-1]
			t.ok(absf(top - Scaffold._brim({"s": sh, "st": sh.stations}, -2.0, 2.0, 1) - 0.21) < 0.35, "верхний настил вровень с бортом: %.2f" % top)
			for i in range(1, (d.lv as Array).size()):
				t.ok(float(d.lv[i]) - float(d.lv[i - 1]) >= 1.84, "между ярусами в рост: %.2f" % (float(d.lv[i]) - float(d.lv[i - 1])))
		var z := sh.xf.basis.z
		var x := sh.xf.basis.x
		if o.is_empty() or o.has("bow"):
			var tag := "all" if o.has("bow") else "both"
			await Y._look(t, sh.xf.origin + Vector3(0, 1.0, 0), z * 11.0 + x * 6.0 + Vector3(0, 4.5, 0), "sc_%s" % tag)
			await Y._look(t, sh.xf.origin + Vector3(0, 1.0, 0), z * -8.0 + x * -11.0 + Vector3(0, 5.5, 0), "sc_%s2" % tag)
		wipe(sh.rid)


## Идти к точке, как идёт человек: смотреть на неё и держать ручку вперёд. true - дошёл.
func go(t: Node, to: Vector3, limit := 12.0, r := 0.35) -> bool:
	var P := G.player
	var ok: bool = await t.till(func() -> bool:
		var d := to - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.0
		P.energy = 100.0
		P.stick = Vector2(0, -1)
		return G.flat(d).length() < r and absf(d.y) < 0.7, limit)
	P.stick = Vector2.ZERO
	return ok


func _walk(t: Node, sh: Yard.Ship) -> void:
	print("  --- игрок поднимается")
	var s := G.folk.squad
	var P := G.player
	frame(s, "skin")
	frame(s, "deck")
	sh = s.ship()
	var d := Scaffold.build(sh, {})
	var bad := cuts(sh.rid)
	t.ok(bad.is_empty(), "обшитый корпус не задет: %s" % [bad.slice(0, 6)])
	await t.sec(1.0)
	var top := int((d.lv as Array).size() - 1)
	for side: float in [1.0, -1.0]:
		var w := Scaffold.web(sh.rid, sh.xf.origin, sh.len())
		var seen := Scaffold._reachable(w, -1)
		var goal := -1
		var decks := 0
		for i in (w.n as Array).size():
			var q: Dictionary = w.n[i]
			if q.k != "deck" or (sh.xf.affine_inverse() * (q.p as Vector3)).z * side < 0.0:
				continue
			decks += 1
			if not seen.has(i):
				t.ok(false, "на настил %s.%s дороги нет" % [q.g, q.lv])
			elif int(q.lv) == top and (goal < 0 or float(seen[i][2]) > float(seen[goal][2])):
				goal = i
		t.ok(goal >= 0, "борт %+d: настилов %d, самый дальний верхний найден" % [int(side), decks])
		if goal < 0:
			continue
		var path := Scaffold.way(w, -1, goal)
		path.append(w.n[goal].p)
		var foot := path[0]
		var from := foot + (foot - path[1]) * Vector3(1, 0, 1) * 0.6
		await t.put(Vector3(from.x, G.world.top(from.x, from.z) + 0.1, from.z))
		await t.sec(0.6)
		var low := P.global_position.y
		var far := true
		for p in path:
			if not await go(t, p):
				far = false
				print("    застрял у ", sh.xf.affine_inverse() * P.global_position, " шёл к ", sh.xf.affine_inverse() * p)
				await Y._look(t, P.global_position + Vector3(0, 1, 0), (P.global_position - sh.xf.origin).normalized() * 5.0 + Vector3(0, 3, 0), "sc_stuck")
				break
		t.ok(far and absf(P.global_position.y - (w.n[goal].p as Vector3).y) < 0.15, "борт %+d: по лестницам с земли на самый верх, поднялся на %.1f м" % [int(side), P.global_position.y - low])
		if not far:
			continue
		# Вдоль борта по верхнему настилу до другого конца.
		var last := goal
		for i: int in seen:
			var q: Dictionary = w.n[i]
			if q.k == "deck" and int(q.lv) == top and (sh.xf.affine_inverse() * (q.p as Vector3)).z * side > 0.0 and (q.p as Vector3).distance_to(w.n[goal].p) > (w.n[last].p as Vector3).distance_to(w.n[goal].p):
				last = i
		var along := Scaffold.way(w, goal, last)
		along.append(w.n[last].p)
		var good := true
		var least := 1e9
		for p in along:
			good = good and await go(t, p)
			least = minf(least, P.global_position.y)
		t.ok(good and least > (w.n[goal].p as Vector3).y - 0.2, "прошёл вдоль всего борта, %.1f м" % (w.n[last].p as Vector3).distance_to(w.n[goal].p))
		await t.shot("sc_top%d" % int(side))
		# По сходням на палубу.
		var gang: Build.Piece = null
		for p in all(sh.rid):
			if p.data.k == "gang" and (sh.xf.affine_inverse() * p.xf.origin).z * side > 0.0:
				gang = p
		t.ok(gang != null, "сходни на палубу есть")
		if gang:
			var e: Array = gang.data.p
			var near := 1
			for i: int in seen:
				if w.n[i].k == "deck" and int(w.n[i].lv) == top and int(w.n[i].g) == int(gang.data.g):
					near = i
			var steps := Scaffold.way(w, last, near)
			var a := gang.xf * Vector3(e[0], e[1], 0)
			steps.append(a - gang.xf.basis.x * 0.25)
			for i in e.size() / 2:
				steps.append(gang.xf * Vector3(e[i * 2], e[i * 2 + 1], 0))
			steps.append(steps[-1] + gang.xf.basis.x * 0.5)
			var on := true
			for p in steps:
				on = on and await go(t, p, 8.0, 0.4)
			var y := (sh.xf.affine_inverse() * P.global_position).y
			var deck: float = sh.decks[0].data.y + 0.15
			t.ok(on and absf(y - deck) < 0.2, "сошёл на палубу: ноги на %.2f, палуба на %.2f" % [y, deck])
			await t.shot("sc_deck%d" % int(side))
	await Y._look(t, sh.xf.origin + Vector3(0, 1.5, 0), sh.xf.basis.z * 9.0 + sh.xf.basis.x * 5.0 + Vector3(0, 5.5, 0), "sc_clad")
	# Любую деталь снимают рукой, верёвка тоже возвращается.
	var P0 := G.player
	var c: Build.Piece = null
	for p in all(sh.rid):
		if p.data.has("tie") and int(p.data.lv) == 0:
			c = p
	t.hold("")
	var had := [P0.bag.count("stick"), P0.bag.count("rope")]
	P0.acts.hit = {"position": c.xf.origin}
	P0.acts._dismantle(c)
	t.ok(P0.bag.count("stick") == int(had[0]) + 1 and P0.bag.count("rope") == int(had[1]) + 1, "снял поперечину рукой: палка и верёвка в рюкзаке")
	wipe(sh.rid)
	G.build.lifting = true
	for p: Build.Piece in G.build.parts.values():
		if p.item == "plank" and int(p.data.get("keel", 0)) == sh.rid:
			G.build.remove(p.id)
	G.build.lifting = false
	Yard.touch()


func _crew(t: Node, s: Squad, sh: Yard.Ship) -> void:
	print("  --- отряд")
	var P := G.player
	s.store = {"log": 12, "plank": 60, "stick": 60, "rope": 4, "fiber": 80, "bread": 40}
	var out := sh.xf.basis.z * Vector3(1, 0, 1) * 9.0
	await t.put(t.ground(sh.xf.origin.x + out.x, sh.xf.origin.z + out.z) + Vector3(0, 0.3, 0))
	s.order({}, "stay", true)
	await t.sec(4.0)
	t.ok(all(sh.rid).is_empty(), "без приказа лесов не ставят")
	var bad := Scaffold.lay(s, {"sides": 2})
	t.ok(bad == "", "приказ: %s" % bad)
	s.order({}, "scaffold", true)
	var plan := Scaffold.plan(sh, {"sides": 2})
	print("    ", plan.why, " ", plan.need)
	var up := 0.0
	var air := 0
	Engine.time_scale = 5.0
	var shots := 0
	for i in 520:
		await t.sec(2.0)
		_day()
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null:
				continue
			if not (q.brain as Mate).high.is_empty():
				up = maxf(up, q.global_position.y - G.world.top(q.global_position.x, q.global_position.z))
			elif q.global_position.y - G.world.top(q.global_position.x, q.global_position.z) > 0.9 and not q._steps.is_empty() and not q._steps[0].has("ride"):
				air += 1
				if air in [1, 5, 20]:
					var o := q.global_position
					var h := G.ray(o + Vector3(0, 0.5, 0), o - Vector3(0, 1.5, 0), G.SOLID | G.LAYER_LOOSE, [q.get_rid()])
					var on: Build.Piece = G.build.piece_of(h.collider, h.shape) if not h.is_empty() and G.build.has_method("piece_of") else null
					print("      над землёй %.1f: %s, %s, дело %s, под ногами %s %s, путь %d, до склада %.1f" % [o.y - G.world.top(o.x, o.z), m.name, q.state, q._steps[0].do, h.get("collider", "пусто"), on.item if on else "", q._way.size(), o.distance_to(s.depot)])
		if i % 12 == 5 and shots < 3 and up > 1.0:
			shots += 1
			Engine.time_scale = 1.0
			await Y._look(t, sh.xf.origin + sh.xf.basis.z * 3.0 + Vector3(0, 1.2, 0), sh.xf.basis.z * 8.0 + sh.xf.basis.x * 4.0 + Vector3(0, 3.0, 0), "sc_work%d" % shots)
			Engine.time_scale = 5.0
		if not s.mates.any(func(m: Dictionary) -> bool: return m.job == "scaffold"):
			print("    поставили за ", i * 2, " с")
			if s.ship() == null:
				print("    судна нет: склад ", s.depot, " был киль ", sh.xf.origin, " он цел ", G.build.parts.has(sh.keel.id), " дела ", s.mates.map(func(m: Dictionary) -> String: return m.job))
				for n: Node in G.game.vehicles.get_children():
					if n is Vehicle and (n as Vehicle).global_position.distance_to(sh.xf.origin) < 60.0:
						print("      на воде ", (n as Vehicle)._len, " м, деталей ", (n as Vehicle).parts.size(), " где ", (n as Vehicle).global_position, " плывёт ", (n as Vehicle)._afloat)
				print("      вода ", G.world.water_level(sh.xf.origin.x, sh.xf.origin.z), " деталей рядом ", G.build.structure.near(sh.xf.origin, 9.0).size(), " погода ", G.sky.weather, " обломков ", G.loose.get_child_count())
			break
	Engine.time_scale = 1.0
	t.ok(G.build.parts.has(sh.keel.id) and s.ship() != null, "расчищая место, дерево на судно не уронили")
	if s.ship() == null:
		return
	t.ok(all(sh.rid).size() == plan.parts.size(), "леса стоят: деталей %d из %d, в запасе %s" % [all(sh.rid).size(), plan.parts.size(), s.store])
	t.ok(s.mates.all(func(m: Dictionary) -> bool: return m.job == "stay"), "приказ исполнен, дальше ждут: %s" % s.mates[0].job)
	t.ok(up > 1.7, "верхний ярус ставили с нижнего, стоя на высоте %.1f м" % up)
	t.ok(air < 4, "по воздуху не ходят: %d" % air)
	t.ok(cuts(sh.rid).is_empty(), "корпус не задет")
	# --- верхние доски обшивки пришивают с настила
	var need := frame_until_high(s, sh)
	print("    пришито снизу ", need)
	s.store["plank"] = 80
	s.order({}, "skin", true)
	var nailed := 0
	var from_deck := 0
	var miss: Array[String] = []  # как шили мимо настила
	var was := s.ship().skins.size()
	Engine.time_scale = 4.0
	for i in 500:
		await t.sec(0.6)
		_day()
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not q._steps.is_empty() and q._on and q._steps[0].get("do", "") == "build":
				var face: Vector3 = q._steps[0].face
				var gy := G.world.top(face.x, face.z)
				if not Scaffold.stand(sh, face).is_empty():
					nailed += 1
					if not (q.brain as Mate).high.is_empty() and q.global_position.y - gy > 1.4 and G.flat(q.global_position - face).length() < maxf(2.2, G.flat((Scaffold.stand(sh, face).at as Vector3) - face).length() + 0.5):
						from_deck += 1
						if shots < 4:
							shots += 1
							Engine.time_scale = 1.0
							await Y._look(t, q.global_position + Vector3(0, 0.8, 0), sh.xf.basis.z * 4.5 + sh.xf.basis.x * 2.0 + Vector3(0, 1.4, 0), "sc_nail")
							Engine.time_scale = 4.0
					elif miss.size() < 14:
						var st := Scaffold.stand(sh, face)
						var mates_: Array = s.mates.map(func(o: Dictionary) -> float: return snappedf(s.person(o).global_position.distance_to(q.global_position), 0.1) if not is_same(o, m) and s.person(o) else 99.0)
						miss.append("%s на лесах %s, доска %.1f, человек %.1f, до доски %.1f, место на %.1f в %.1f, сам в %.1f от места, до ближнего товарища %.1f" % [m.name, not (q.brain as Mate).high.is_empty(), face.y - gy, q.global_position.y - gy, G.flat(q.global_position - face).length(), (st.at as Vector3).y - gy, G.flat((st.at as Vector3) - face).length(), G.flat(q.global_position - (st.at as Vector3)).length(), mates_.min()])
		if from_deck > 12:
			break
	Engine.time_scale = 1.0
	for w in miss:
		print("      ", w)
	t.ok(from_deck > 3 and from_deck > nailed * 0.8, "верхние доски шьют с настила: %d взглядов из %d" % [from_deck, nailed])
	t.ok(s.ship().skins.size() > was, "и доски ложатся: было %d, стало %d" % [was, s.ship().skins.size()])
	# --- разборка: сверху вниз, материал в запас
	var back := {}
	for p in all(sh.rid):
		var got := Scaffold.back(p)
		for id: String in got:
			back[id] = int(back.get(id, 0)) + int(got[id])
	s.order({}, "stay", true)
	await t.sec(6.0)
	var had := s.store.duplicate()
	var sewn := s.ship().skins.size()
	bad = Scaffold.unlay(s)
	t.ok(bad == "", "приказ разобрать: %s" % bad)
	var lay := _loose(sh)  # палки от срубленных деревьев
	s.order({}, "unscaf", true)
	Engine.time_scale = 5.0
	var above := true
	for i in 520:
		await t.sec(2.0)
		_day()
		var decks := {}
		for p in all(sh.rid):
			decks[int(p.data.lv)] = int(decks.get(int(p.data.lv), 0)) + 1
		if decks.has(1) and int(decks.get(0, 0)) < plan.parts.filter(func(e: Dictionary) -> bool: return int(e.lv) == 0).size():
			above = false
		if not s.mates.any(func(m: Dictionary) -> bool: return m.job == "unscaf"):
			print("    разобрали за ", i * 2, " с")
			break
	Engine.time_scale = 1.0
	await t.sec(1.0)
	t.ok(all(sh.rid).is_empty(), "лесов нет, осталось %d" % all(sh.rid).size())
	t.ok(above, "разбирали сверху вниз")
	var lost := []
	# Леса сняты - люди сразу вернулись к обшивке и доски уже взяли.
	had["plank"] = int(had.get("plank", 0)) - (s.ship().skins.size() - sewn)
	for f: Dictionary in s.yard._flight.values():
		for id: String in f.need:
			had[id] = int(had.get(id, 0)) - int(f.need[id])
	for id: String in back:
		if s.count(id) - int(had.get(id, 0)) != int(back[id]):
			lost.append("%s: ждали %d, вернули %d" % [id, back[id], s.count(id) - int(had.get(id, 0))])
	t.ok(lost.is_empty(), "весь материал в запасе %s %s" % [back, lost])
	t.ok(not s.ship().keel.data.has("scaf_plan"), "у киля о лесах ничего не осталось")
	t.ok(_loose(sh) <= lay, "ничего не упало: на земле было %d, стало %d" % [lay, _loose(sh)])
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			t.ok((q.brain as Mate).high.is_empty() and q.global_position.y < G.world.top(q.global_position.x, q.global_position.z) + 0.8, "%s на земле" % m.name)


## Игрок велел спустить, а вокруг корпуса леса: разобрать их - дело отряда, а не игрока.
func _down(t: Node, s: Squad, sh: Yard.Ship) -> void:
	print("  --- спуск, когда стоят леса")
	print("    обшито ", frame(s, "skin"), ", леса: ", Scaffold.build(sh, {}).why)
	sh = s.ship()
	var rid := sh.rid
	var n := all(rid).size()
	t.ok(n > 20, "леса стоят: деталей %d" % n)
	var back := {}
	for p in all(rid):
		var got := Scaffold.back(p)
		for id: String in got:
			back[id] = int(back.get(id, 0)) + int(got[id])
	s.store = {"log": 40, "plank": 80, "stick": 60, "rope": 40, "bread": 60}
	var had := s.store.duplicate()
	var y := s.yard
	y.take(sh.keel)
	y.line.clear()
	await t.sec(1.0)
	var boats: Array = G.game.vehicles.get_children()
	y.want("launch")
	t.ok(y._why_launch() == "", "спуску ничего, кроме лесов, не мешает: %s" % y._why_launch())
	var made := func() -> Array: return G.game.vehicles.get_children().filter(func(q: Node) -> bool: return not q in boats and (q as Vehicle).folk == "")
	var early := false
	var high := 0
	var seen := false
	Engine.time_scale = 5.0
	for i in 520:
		await t.sec(2.0)
		_day()
		var left := all(rid).size()
		high = maxi(high, s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and not (s.person(m).brain as Mate).high.is_empty()).size())
		if left > 0 and left < n * 0.7 and not seen:
			seen = true
			Engine.time_scale = 1.0
			await Y._look(t, sh.xf.origin + Vector3(0, 1.5, 0), sh.xf.basis.z * 11.0 + sh.xf.basis.x * 6.0 + Vector3(0, 4.0, 0), "sc_down")
			Engine.time_scale = 5.0
		if i % 20 == 0:
			print("      %d с: лесов %d, очередь %s, стоят %s, дела %s" % [i * 2, left, y.line, y.halt, s.mates.map(func(m: Dictionary) -> String: return "%s %s" % [m.job, s.person(m)._steps[0].do if s.person(m) and not s.person(m)._steps.is_empty() else "-"])])
		if not (made.call() as Array).is_empty():
			early = left > 0
			print("    разобрали и спустили за ", i * 2, " с, поднималось людей ", high)
			break
	Engine.time_scale = 1.0
	t.ok(not (made.call() as Array).is_empty(), "отряд спустил судно сам, лесов осталось %d, говорят %s" % [all(rid).size(), G.told.slice(-3)])
	t.ok(not early and all(rid).is_empty(), "сперва убрали леса")
	var lost := []
	for id: String in back:
		if s.count(id) < int(had.get(id, 0)) + int(back[id]):
			lost.append("%s: было %d, с лесов %d, стало %d" % [id, int(had.get(id, 0)), int(back[id]), s.count(id)])
	t.ok(lost.is_empty(), "дерево с лесов в запасе %s %s" % [back, lost])
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			t.ok((q.brain as Mate).high.is_empty(), "%s слез с лесов" % m.name)
	for v: Vehicle in made.call():
		v.lost = true
		v.queue_free()
	await t.sec(1.0)


func _loose(sh: Yard.Ship) -> int:
	return G.loose.get_children().filter(func(n: Node) -> bool: return n is LooseItem and (n as LooseItem).st.id in ["stick", "plank"] and (n as Node3D).global_position.distance_to(sh.xf.origin) < 14.0).size()


## Работают днём и сытые: ночь и обед здесь не проверяем.
func _day() -> void:
	if fposmod(G.sky.time, 1.0) > 0.70:
		G.sky.time = floorf(G.sky.time) + 0.40
	for m: Dictionary in G.folk.squad.mates:
		m.fed = G.sky.time


## Обшить низ и дальний борт, чтобы отряду остались верхние доски у лесов.
func frame_until_high(s: Squad, sh: Yard.Ship) -> int:
	var n := 0
	sh = s.ship()
	for j in sh.rows() + 4:
		for side: float in [-1.0, 1.0]:
			for i in sh.stations.size() - 1:
				var r := Yard.skin_at(sh, i, side, j, (float(sh.stations[i].x) + float(sh.stations[i + 1].x)) * 0.5)
				if r.is_empty():
					continue
				var o: Vector3 = (r.xf as Transform3D).origin
				if side < 0.0 or o.y - G.world.top(o.x, o.z) < Scaffold.LOW + 0.15:
					G.build.add("plank", r.xf, r.size, r.data, true)
					n += 1
	Yard.touch()
	return n


func _rest(t: Node, s: Squad) -> void:
	print("  --- наращивание, запись, спуск")
	var sh := s.ship()
	Scaffold.build(sh, {})
	var one := {}
	for p in all(sh.rid):
		one[p.data.key] = p.xf.origin
	# Корму подняли на два яруса надстройки: леса растут вверх, прежние на месте.
	for r in sh.ribs:
		if float(r.data.x) < -2.5:
			for k in 2:
				r.data.top[k] = float(r.data.h) + 3.9
			r.data.ver = int(r.data.get("ver", 0)) + 1
			r.view = null
	Yard.touch()
	sh = s.ship()
	var d := Scaffold.build(sh, {})
	print("    ", d.why, " ярусы ", d.lv)
	t.ok(d.bad == "" and d.parts.size() > 20, "корма подросла - леса достраивают: %d деталей" % d.parts.size())
	var moved := 0
	for p in all(sh.rid):
		if one.has(p.data.key) and (one[p.data.key] as Vector3).distance_to(p.xf.origin) > 0.01:
			moved += 1
	var kept := all(sh.rid).filter(func(p: Build.Piece) -> bool: return one.has(p.data.key)).size()
	t.ok(moved == 0 and kept >= one.size() - 6, "прежние не тронуты: на месте %d из %d" % [kept, one.size()])
	var bad := cuts(sh.rid)
	t.ok(bad.is_empty(), "надстройку не режут: %s" % [bad.slice(0, 6)])
	var w := Scaffold.web(sh.rid, sh.xf.origin, sh.len())
	var seen := Scaffold._reachable(w, -1)
	var lost := []
	for i in (w.n as Array).size():
		if not seen.has(i):
			lost.append("%s %s.%s" % [w.n[i].k, w.n[i].g, w.n[i].lv])
	t.ok(lost.is_empty(), "до каждого настила есть дорога: %s" % [lost])
	var hi := Vector3(-5.0, 5.6, 0)
	var st := Scaffold.stand(sh, sh.xf * (hi + Vector3(0, 0, 1.5)))
	t.ok(not st.is_empty() and (st.path as PackedVector3Array).size() > 4 and absf((st.at as Vector3).y - (sh.xf * hi).y) < 2.3, "к борту юта встают на верхний ярус")
	var foot := sh.xf * Vector3(0, 0, 1.0)
	foot.y = G.world.top(foot.x, foot.z) + 1.2
	t.ok(Scaffold.stand(sh, foot).is_empty(), "куда достают с земли, леса не нужны")
	await Y._look(t, sh.xf.origin + Vector3(0, 2.0, 0), sh.xf.basis.z * 12.0 + sh.xf.basis.x * -8.0 + Vector3(0, 6.5, 0), "sc_poop")
	# --- запись и загрузка построек
	var n := all(sh.rid).size()
	var saved := JSON.parse_string(JSON.stringify(G.build.save())) as Array
	var mine := saved.filter(func(q: Array) -> bool: return int(q[3].get("scaf", 0)) == sh.rid)
	t.ok(mine.size() == n, "в записи деталей %d из %d" % [mine.size(), n])
	wipe(sh.rid)
	G.build.restore(mine)
	Scaffold.touch(sh.rid)
	t.ok(all(sh.rid).size() == n, "после загрузки стоят все: %d" % all(sh.rid).size())
	t.ok((Scaffold.plan(sh, {}).parts as Array).is_empty(), "и ставить больше нечего")
	s.scaf = {"o": {"sides": 1, "bow": true}, "rid": sh.rid, "at": sh.xf.origin, "l": 13.0, "parts": [], "busy": {}}
	var ss: Dictionary = JSON.parse_string(JSON.stringify(s.save()))
	var s2 := Squad.new()
	s2.restore(ss)
	t.ok(int(s2.scaf.o.sides) == 1 and s2.scaf.o.bow and (s2.scaf.at as Vector3).distance_to(sh.xf.origin) < 0.1 and not s2.scaf.has("parts"), "приказ о лесах в записи: %s" % s2.scaf)
	s.scaf = {}
	# --- леса не корпус, не подпорка и не полоз; спуск сперва останавливают, потом они остаются на берегу
	var k := Slip.survey(sh.keel.id)
	var ids := {}
	for p in all(sh.rid):
		ids[p.id] = true
	t.ok(not k.is_empty() and not (k.hull as Dictionary).keys().any(func(i: int) -> bool: return ids.has(i)) and not (k.props as Array).any(func(i: int) -> bool: return ids.has(i)) and not (k.rails as Array).any(func(i: int) -> bool: return ids.has(i)), "леса не часть корпуса, не подпорка и не полоз")
	var boats: int = G.game.vehicles.get_child_count()
	for p in all(sh.rid):
		if p.data.has("foot"):
			G.build.remove(p.id)  # выбили стойку лесов: судно не поехало
			break
	await t.sec(2.0)
	t.ok(G.game.vehicles.get_child_count() == boats, "снял стойку лесов - судно на месте")
	n = all(sh.rid).size()
	Vehicle.launch(sh.keel)
	t.ok(G.game.vehicles.get_child_count() == boats, "с лесами сперва говорят и не спускают")
	Vehicle.launch(s.ship().keel)
	await t.sec(0.5)
	t.ok(G.game.vehicles.get_child_count() == boats + 1, "второй раз подряд - спускают")
	var v: Vehicle = null
	for q: Node in G.game.vehicles.get_children():
		if q is Vehicle and (q as Vehicle).parts.any(func(p: Build.Piece) -> bool: return p.item == "keel"):
			v = q
	t.ok(v != null and not v.parts.any(func(p: Build.Piece) -> bool: return p.data.has("scaf")), "на судне лесов нет")
	t.ok(all(sh.rid).size() >= n - 2, "леса остались на берегу: %d из %d" % [all(sh.rid).size(), n])
	await t.sec(4.0)
	if v:
		await Y._look(t, sh.xf.origin + Vector3(0, 1.0, 0), sh.xf.basis.z * 12.0 + sh.xf.basis.x * 6.0 + Vector3(0, 6.0, 0), "sc_gone")
	var no := Scaffold.lay(s, {})
	t.ok(no != "", "новых без судна не ставят: %s" % no)
	t.ok(Scaffold.unlay(s) == "", "а старые разобрать можно")
