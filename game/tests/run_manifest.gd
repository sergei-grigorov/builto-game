extends RefCounted
## Расклад погрузки (Сергей 01.01: «припасы первым делом погрузили в лодку и забили её, а сами на плоту ехали»): сперва
## считают, на чём увезти людей и груз, чего нет - строят, потом носят, и люди садятся в лодку. Буквы: p - одни расчёты,
## b - шлюпка и плот на деле, d - две шлюпки, s - кадр (нужен экран).
const A := preload("res://tests/run_asked.gd")


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	P.spared = true
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.till(func() -> bool: return P._landing == 0.0, 20.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pb"
	var by := A.new()
	var c: Array = by._coast(t, P)
	if c.is_empty():
		print("    берега рядом нет")
		return
	var dry: Vector3 = c[0]
	var out: Vector3 = c[2]
	await t.put(dry + Vector3(0, 0.4, 0) - out * 2.0)
	await t.sec(6.0)
	var s: Squad = await by._crew(t, dry - out * 4.0, 3)
	s.depot = dry - out * 7.0
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	if only.contains("p"):
		await _plans(t, s, by._spawn_boat(c[1], out))
	if only.contains("b"):
		await _real(t, s, by._spawn_boat(c[1], out), 11, 3, {"bread": 60, "nails": 400, "ingot_iron": 20, "rope": 8, "log": 9}, 1, 1, only.contains("s"))
	if only.contains("d"):
		await _real(t, s, by._spawn_boat(c[1], out), 14, 8, {"bread": 90, "nails": 600, "ingot_iron": 30, "rope": 14, "log": 3, "stone": 30, "plank": 60}, 2, 0, false)


func _clear(s: Squad) -> void:
	for p: Build.Piece in Tare.standing(s):
		Tare.lift(p.id)


func _fake(s: Squad, n: int) -> void:
	while s.mates.size() > n:
		s.mates.pop_back()
	while s.mates.size() < n:
		s.mates.append(s.mates[0].merged({"index": 800 + s.mates.size()}, true))


func _plans(t: Node, s: Squad, v: Vehicle) -> void:
	await t.sec(2.0)
	var was := s.mates.duplicate()
	var full := Manifest.holds(v, 6)
	t.ok(Manifest.seats(v) == 6 and int(full.ground) == int(Manifest.BOAT.ground) and int(full.stack) == int(Manifest.BOAT.stack) and is_equal_approx(float(full.kg), float(Manifest.BOAT.kg)), "в шлюпке 6 мест, и при всех людях остаются нос и корма: %s" % full)
	t.ok(int(Manifest.holds(v, 4).ground) == int(full.ground) + 1 and int(Manifest.holds(v, 1).ground) == int(full.ground) + 1, "пустую банку груз занимает, а пара вёсел свободна всегда: %s, %s" % [Manifest.holds(v, 4), Manifest.holds(v, 1)])
	# [людей, ящиков, бочонков, запас, шлюпок, плотов]
	for q: Array in [
		[3, 1, 1, {"bread": 30, "nails": 50}, 1, 0],
		[3, 11, 1, {"bread": 30, "nails": 550}, 1, 1],
		[5, 4, 0, {"nails": 200}, 1, 0],
		[5, 5, 2, {"nails": 250, "bread": 60}, 1, 1],
		[8, 4, 1, {"nails": 200, "bread": 30}, 1, 1],
		[10, 8, 2, {"nails": 400, "bread": 60}, 2, 0],
		[10, 20, 3, {"nails": 900, "bread": 90}, 3, 0],
		[11, 24, 4, {"nails": 1100, "bread": 120}, 3, 1],
		[3, 1, 0, {"nails": 30, "stone": 400, "log": 40}, 1, 0],
		[3, 1, 0, {"nails": 30, "plank": 50}, 1, 0],
	]:
		_clear(s)
		_fake(s, q[0])
		for i in int(q[1]):
			Tare.stand(s, "crate")
		for i in int(q[2]):
			Tare.stand(s, "keg")
		s.store = (q[3] as Dictionary).duplicate()
		var p := Manifest.make(s, v)
		print("    ", Manifest.say(p), " | ", Manifest.load_of(s), " места ", p.keep, " на плоту людей ", p.ride, " лишних мест под груз ", p.spare)
		t.ok(Tare.standing(s).size() == int(q[1]) + int(q[2]), "тара вся стоит: %d" % Tare.standing(s).size())
		t.ok(int(p.boats) == int(q[4]) and int(p.rafts) == int(q[5]), "людей %d, ящиков %d, бочонков %d: шлюпок %d, плотов %d" % [q[0], q[1], q[2], p.boats, p.rafts])
		t.ok((p.keep as Array).reduce(func(a: int, b: int) -> int: return a + b, 0) + int(p.ride) == int(q[0]) + 1, "всем есть место: %s и %d на плоту" % [p.keep, p.ride])
	# Отплыли далеко: брёвна остались у прежнего склада, вернулись - они снова в запасе.
	var home := s.depot
	s.store = {"log": 7, "stone": 5, "bread": 9}
	s.settle(home + Vector3(300, 0, 0))
	t.ok(s.count("log") == 0 and s.count("stone") == 0 and s.count("bread") == 9, "на новом берегу брёвен из прежнего лагеря нет: %s" % s.store)
	s.restore(s.save())
	s.settle(home + Vector3(10, 0, 0))
	t.ok(s.count("log") == 7 and s.count("stone") == 5 and s.behind.is_empty(), "вернулись - они там, где лежали: %s" % s.store)
	s.depot = home
	s.mates.assign(was)
	_clear(s)
	s.store = {}
	v.lost = true
	v.queue_free()
	await t.sec(0.5)


func _real(t: Node, s: Squad, v: Vehicle, crates: int, men: int, store: Dictionary, boats: int, rafts: int, look: bool) -> void:
	await t.sec(2.0)
	_clear(s)
	if s.mates.size() < men:
		s = await A.new()._crew(t, s.depot, men)
	for i in crates:
		Tare.stand(s, "crate")
	Tare.stand(s, "keg")
	s.store = store.duplicate()
	var said := Stowage.lay(s, false)
	t.ok(said == "", "взялись грузить %s" % said)
	var p: Dictionary = s.stowing.plan
	print("    ", Manifest.say(p), " новых ", p.new, " места ", p.keep)
	t.ok(int(p.boats) == boats and int(p.rafts) == rafts, "расклад: шлюпок %d, плотов %d" % [p.boats, p.rafts])
	s.order({}, "stow", true)
	var early := false
	var built := 0.0
	Engine.time_scale = 4.0
	for i in 2400:
		await t.sec(1.0)
		if s.stowing.is_empty():
			break
		if s.stowing.has("todo") or s.stowing.has("after"):
			early = early or Stowage.laden(v)
			built = i
		if i % 60 == 0:
			print("      ", i, " с: строят ", s.stowing.get("after", {}).get("kind", "-"), ", ждёт ", s.stowing.get("todo", []), ", ящиков у склада ", Tare.standing(s).size(), ", в шлюпке ", Tare.aboard(v).size(), ", на прочих ", (s.stowing.more as Array).map(func(o: Variant) -> int: return Tare.aboard(o).size() if is_instance_valid(o) else -1), ", люди ", s.mates.map(func(m: Dictionary) -> String: return m.job), " ", s.plot.get("logs", []).size(), "/", s.skiff.get("on", "-"))
	Engine.time_scale = 1.0
	t.ok(s.stowing.is_empty(), "погрузка кончилась")
	t.ok(not early, "пока не построили недостающее, в шлюпку ничего не клали; строили %d с" % built)
	var left := Manifest.load_of(s)
	t.ok(int(left.crates) + int(left.others) == 0, "у склада не осталось ни тары с запасом, ни еды: %s, %s" % [left, s.store])
	var all := Stowage.boats_by(s, v)
	var tow := Stowage.rafts_by(s, v)
	t.ok(all.size() == boats and tow.size() == rafts and tow.all(func(o: Vehicle) -> bool: return Stowage.laden(o)), "шлюпок %d, плотов %d, плоты с грузом" % [all.size(), tow.size()])
	t.ok(all.all(func(o: Vehicle) -> bool: return o.kept < 0), "после погрузки места больше не держат")
	# Игрок в шлюпке, отряд садится: на плоту никого.
	s.rowers.v = v
	print("    ", s.rowers.embark(s.mates.duplicate()))
	await t.till(func() -> bool: return s.teams().all(func(r: Rowers) -> bool: return r._in.all(func(b: bool) -> bool: return b)), 60.0)
	var on_raft := 0
	var aboard := 0
	for r: Rowers in s.teams():
		for i in r.men.size():
			aboard += 1
			on_raft += int((r._place[r._sit[i]].on as Vehicle).is_raft())
	t.ok(aboard == s.mates.size() and on_raft == 0, "в шлюпках все %d из %d, на плоту %d" % [aboard, s.mates.size(), on_raft])
	if look:
		await _shot(t, v)
	for r: Rowers in s.teams():
		r.drop()
	for o: Vehicle in all + tow:
		o.lost = true
		o.queue_free()
	await t.sec(1.0)


func _shot(t: Node, v: Vehicle) -> void:
	var P := G.player
	G.hud.visible = false
	P.hands.visible = false
	var cam := Camera3D.new()
	cam.cull_mask = P.camera.cull_mask
	cam.environment = P.camera.environment
	cam.attributes = P.camera.attributes
	G.game.add_child(cam)
	var o := v.global_position
	for i in 3:
		var d := Basis(Vector3.UP, i * 2.1) * Vector3(4.5, 3.4, 4.5)
		cam.look_at_from_position(o + d, o)
		cam.make_current()
		cam.reset_physics_interpolation()
		await t.sec(0.3)
		await t.shot("manifest_%d" % i)
	P.camera.make_current()
	cam.queue_free()
	G.hud.visible = true
