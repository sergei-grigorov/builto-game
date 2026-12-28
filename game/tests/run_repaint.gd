extends RefCounted
## Перекраска готового судна. Буквы: b - бриг на якоре: борт с качелей, палуба, мачты, перерыв и запись; m - на ходу только палуба;
## g - краски нет: сходят на берег, наберут, сварят, вернутся и докрасят; h - своей кистью борт судна на плаву; i - страница и кадры.

var Y: RefCounted
var R: RefCounted
var s: Squad


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	R = load("res://tests/run_repair.gd").new()
	R.Y = Y
	R.O = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.36
	s = G.folk.crew
	R.crew = s
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bmhgn"
	for c: String in only:
		G.sky.time = floorf(G.sky.time) + 1.36
		s.recoat = Repaint.new(s)
		await call("_" + c, t)
		await R._clean(t)


## Сколько мест этого пояса какого цвета.
func _tally(v: Vehicle, key: String) -> Dictionary:
	var out := {}
	Yard.touch()
	for q: Dictionary in Repaint.spots(Yard.ship_of(v.bilge.keel_piece)):
		if q.key == key:
			var c := Repaint.tone(q.p, q.tag, q.sub)
			out[c] = int(out.get(c, 0)) + 1
	return out


## Ждать конца работы, день не кончается.
func _wait(t: Node, sec: float, stop := Callable()) -> Dictionary:
	var saw := {"out": 0, "in": 0, "off": 0}
	Engine.time_scale = 4.0
	for i in int(sec):
		await t.sec(1.0)
		G.sky.time = floorf(G.sky.time) + clampf(fposmod(G.sky.time, 1.0), 0.36, 0.6)
		for j: Dictionary in s.recoat.jobs:
			saw["out" if j.lot.out else "in"] += 1
			if j.has("swing") and is_instance_valid(j.swing) and s.person(j.m):
				var p := s.person(j.m).global_position
				if p.distance_to((j.swing as Node3D).global_transform * Vector3(0, (j.swing as Repair.Swing).at, 0)) > 1.2 and str(j.p) == "hang":
					saw.off += 1
		if i % 30 == 0:
			print("      ", i, " с: ", s.recoat.note(), " красят ", s.recoat.jobs.map(func(j: Dictionary) -> String: return "%s %s осталось %d" % [j.lot.key, j.p, j.lot.items.size()]), " краска ", s.recoat.pot)
		if not s.recoat.on or stop.is_valid() and stop.call():
			break
	Engine.time_scale = 1.0
	return saw


func _b(t: Node) -> void:
	print("  --- бриг на якоре")
	var v: Vehicle = await R._ship(t, "brig", Y._sea(), 8)
	var y := s.mend.yard()
	var was := Repaint.now(y)
	print("    сейчас ", was)
	t.ok(was.size() == Draft.COATS.size() and was.values().any(func(c: String) -> bool: return c != ""), "расцветку судна читают с досок")
	var deck0 := _tally(v, "deck")
	var want := {"side": "8a3626", "deck": "c98a2e", "mast": "f2ecdf"}
	var b := s.recoat.bill(want)
	t.ok(int(b["8a3626"].need) > 0 and int(b["8a3626"].have) == 0 and s.recoat.short(want).size() == 3, "смета: %s" % s.recoat.brief(want))
	var no := s.recoat.order(want, false)
	t.ok(not s.recoat.on, "без краски не начинают: %s" % no)
	for c: String in b:
		Hold.put(v, "paint_" + c, int(b[c].need) + 1)
	var all := s.recoat.left
	var hull := func(o: Vehicle) -> int: return o.parts.filter(func(p: Build.Piece) -> bool: return str(p.data.get("form", "")) in ["keel", "rib", "skin", "port", "deck", "inner", "bulk", "cap"]).size()
	var parts: int = hull.call(v)
	print("    ", s.recoat.order(want, false))
	t.ok(s.recoat.on, "приказ принят, частей %d" % all)
	var saw := await _wait(t, 400.0, func() -> bool: return s.recoat.left < all / 2)
	t.ok(s.recoat.left < all and int(saw.out) > 0 and int(saw["in"]) > 0, "красят и с качелей, и с палубы: %s" % str(saw))
	# Перерыв: что покрашено, остаётся.
	s.recoat.stop()
	await t.sec(1.0)
	t.ok(s.recoat.jobs.is_empty() and v.find_children("*", "", false, false).all(func(n: Node) -> bool: return not n is Repair.Swing or n.is_queued_for_deletion()), "отставили - качели сняты")
	s.recoat.order(want, false)
	var d: Dictionary = str_to_var(var_to_str(s.recoat.save()))
	s.recoat = Repaint.new(s)
	s.recoat.restore(d)
	t.ok(s.recoat.on and s.recoat.want == want, "приказ пережил запись")
	await _wait(t, 700.0)
	t.ok(not s.recoat.on and s.recoat.left == 0, "докрасили: осталось %d, под водой %d" % [s.recoat.left, s.recoat.wet])
	t.ok(_tally(v, "deck").keys() == ["c98a2e"] and _tally(v, "mast").keys() == ["f2ecdf"], "палуба и мачты: %s, было %s" % [_tally(v, "deck"), deck0])
	var side := _tally(v, "side")
	t.ok(int(side.get("8a3626", 0)) >= side.values().reduce(func(m: int, n: int) -> int: return m + n, 0) - s.recoat.wet, "борт: %s" % str(side))
	t.ok(str(Repaint.now(s.mend.yard()).belt) == str(was.belt), "чего не велели, не тронули")
	t.ok(hull.call(v) == parts, "корпус цел: деталей %d, было %d" % [hull.call(v), parts])
	var away := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) == null or not s._aboard(s.person(m)) or s.person(m).global_position.distance_to(v.global_position) > v._len)
	t.ok(away.is_empty(), "все на борту, не видно: %s" % str(away.map(func(m: Dictionary) -> String: return "%s %s" % [m.name, m.role])))
	t.ok(int(saw.off) == 0, "с качелей никто не сорвался: %d" % int(saw.off))
	var e: Dictionary = str_to_var(var_to_str(v.save()))
	v.lost = true
	v.queue_free()
	await t.sec(0.5)
	var had: int = G.game.vehicles.get_child_count()
	Vehicle.restore(e)
	await t.sec(1.0)
	var u: Vehicle = G.game.vehicles.get_child(had)
	t.ok(_tally(u, "deck").keys() == ["c98a2e"], "после загрузки судна цвет тот же")
	s.vessel = u


func _m(t: Node) -> void:
	print("  --- на ходу")
	var v: Vehicle = await R._ship(t, "cutter", Y._sea(), 6)
	Hold.put(v, "paint_7a8045", 12)
	s.go = true
	v.moored = false
	t.ok(not s.recoat.still(), "судно идёт")
	s.recoat.order({"side": "7a8045", "deck": "7a8045"}, false)
	for i in 60:
		s.go = true
		s.recoat._look = 0.0
		await t.sec(0.5)
	t.ok(s.recoat.jobs.all(func(j: Dictionary) -> bool: return not j.lot.out), "за борт на ходу не лезут")
	t.ok(int(_tally(v, "deck").get("7a8045", 0)) > 0, "палубу красят: %s" % str(_tally(v, "deck")))
	s.go = false
	v.moored = true


func _g(t: Node) -> void:
	print("  --- за краской на берег")
	var sea: Vector3 = Y._sea()
	var shore := Exodus.shore_near(sea, 400.0)
	var at := sea
	if shore != Vector3.INF:
		var d := ((sea - shore) * Vector3(1, 0, 1)).normalized()
		for k in range(8, 60, 2):
			var p := shore + d * k
			if Seaway.depth(p) > 2.0:
				at = p
				break
	var v: Vehicle = await R._ship(t, "cutter", at, 7)
	s.add("boat", 2)
	var want := {"deck": "e6b84a"}
	var said := s.recoat.order(want, true)
	print("    ", said)
	t.ok(s.recoat.gather and s.ashore, "сходят на берег за краской")
	await _wait(t, 900.0, func() -> bool: return not s.recoat.gather)
	print("    цель ", s.goal, " запас ", s.store, " несут ", s.recoat.pack, ", до склада %.0f м" % s.depot.distance_to(v.global_position))
	var got := int(s.recoat.pack.get("paint_e6b84a", 0)) + s.count("paint_e6b84a")
	t.ok(got <= 2 + s.mates.size() * 2, "сварили сколько нужно, а не без конца: %d" % got)
	t.ok(not s.recoat.gather and (int(s.recoat.pack.get("paint_e6b84a", 0)) > 0 or s.mend.have("paint_e6b84a") > 0), "краску сварили: %s" % str(s.recoat.pack))
	await _wait(t, 500.0)
	t.ok(_tally(v, "deck").keys() == ["e6b84a"], "вернулись и покрасили: %s" % str(_tally(v, "deck")))


## Судно отнесло от склада, а травы на краску хватит на одну меру из двух: красят тем, что есть, и говорят, чего не хватило.
func _n(t: Node) -> void:
	print("  --- сырья не хватит")
	# Стоянка не дальше сорока метров от берега: на отмели за шестьдесят метров глубины не набиралось, и судно ставили в открытом море.
	var sea: Vector3 = Y._sea()
	var at := Vector3.INF
	for i in 16:
		var c0 := sea + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * 22.0 * i
		var shore := Exodus.shore_near(c0, 400.0)
		if shore == Vector3.INF:
			continue
		var d := ((c0 - shore) * Vector3(1, 0, 1)).normalized()
		for k in range(8, 40, 2):
			if at == Vector3.INF and Seaway.depth(shore + d * k) > 2.0:
				at = shore + d * k
	t.ok(at != Vector3.INF, "есть стоянка у берега")
	if at == Vector3.INF:
		return
	var v: Vehicle = await R._ship(t, "cutter", at, 7)
	print("    до берега ", snappedf(G.flat(s.bank() - v.global_position).length(), 0.1), " м")
	s.add("boat", 2)
	print("    ", s.recoat.order({"deck": "e6b84a"}, true))
	t.ok(s.recoat.gather and s.ashore, "сходят на берег за краской")
	var n := 0
	var c := Flora.cell(s.depot)
	for x in range(-28, 29):
		for z in range(-28, 29):
			for it: Dictionary in G.flora.items_of(c + Vector2i(x, z)):
				if (FloraDefs.LIST[it.k].get("give", {}) as Dictionary).has("fiber") and not G.flora.gone.has(it.id):
					G.flora.gone[it.id] = 0
					n += 1
	s.store.erase("paint_e6b84a")
	s.store["fiber"] = 4
	print("    травы вокруг не осталось: ", n)
	await _wait(t, 1200.0)
	var done := _tally(v, "deck")
	print("    цель ", s.goal, " запас ", s.store, " несут ", s.recoat.pack, " покрашено ", done, " осталось ", s.recoat.left)
	t.ok(not s.recoat.on and not s.recoat.gather and s.goal.is_empty(), "не стоят молча: приказ кончен")
	t.ok(not s.ashore, "вернулись на судно")
	t.ok(int(done.get("e6b84a", 0)) >= 30, "покрасили тем, что было: %s" % str(done))


func _h(t: Node) -> void:
	print("  --- своей кистью")
	var v: Vehicle = await R._ship(t, "brig", Y._sea(), 3)
	var P := G.player
	v.freeze = true
	var o := v.global_position + v.global_basis.x * (v._wide * 0.5 + 1.6)
	P.global_position = o + Vector3(0, 1.4, 0) - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	t.hold("brush")
	var h := P.bag.hand()
	h.c = "7a8045"
	h.x = 40
	await t.aim(v.global_position + Vector3(0, 1.4, 0))
	print("    ", t.names(), " | ", P.acts.label)
	var n0 := int(_tally(v, "side").get("7a8045", 0)) + int(_tally(v, "belt").get("7a8045", 0)) + int(_tally(v, "low").get("7a8045", 0))
	t.ok(await t.do("Красить ряд"), "ряд борта красят со стороны воды")
	await t.sec(0.4)
	var n1 := int(_tally(v, "side").get("7a8045", 0)) + int(_tally(v, "belt").get("7a8045", 0)) + int(_tally(v, "low").get("7a8045", 0))
	t.ok(n1 > n0 + 3 and int(h.get("x", 0)) < 40, "весь пояс разом: досок %d, краски ушло %d" % [n1 - n0, 40 - int(h.get("x", 0))])
	v.freeze = false


func _i(t: Node) -> void:
	var v: Vehicle = await R._ship(t, "brig", Y._sea(), 8)
	var look := func(n: String) -> void:
		await Y._look(t, v.global_position + Vector3(0, 3.0, 0), v.global_basis * Vector3(13, 5, 9), n)
		G.player.set_physics_process(false)
	await look.call("rc_before")
	var want := {"side": "8a3626", "belt": "f2ecdf", "deck": "c98a2e", "low": "2b292b"}
	for c: String in want.values():
		Hold.put(v, "paint_" + c, 16)
	G.hud.open("squad")
	await t.sec(0.8)
	var u: Variant = G.hud.screen
	if u != null and "_coats" in u:
		u._s = s
		u._page = "coat"
		u._was = Repaint.now(s.mend.yard())
		u._coats = u._was.merged(want, true)
		u._show()
		await t.sec(1.2)
		await t.shot("rc_page")
	G.hud.close()
	s.recoat.order(want, false)
	await _wait(t, 60.0)
	await look.call("rc_work")
	for k in 60:
		var on := s.recoat.jobs.filter(func(j: Dictionary) -> bool: return j.lot.out and j.p == "hang" and j.lot.items.size() > 5)
		if not on.is_empty():
			var p := s.person(on[0].m).global_position
			var out: Vector3 = v.global_basis * (on[0].g.out as Vector3)
			await Y._look(t, p + Vector3(0, 0.6, 0), out * 3.2 + out.cross(Vector3.UP) * 1.8 + Vector3(0, 0.9, 0), "rc_swing")
			G.player.set_physics_process(false)
			break
		await t.sec(1.0)
	await _wait(t, 900.0)
	await look.call("rc_after")
	t.ok(not s.recoat.on, "перекрашено")
