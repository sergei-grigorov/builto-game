extends RefCounted
## Очнулся после смерти: на твёрдом, в рост и посуху. f - далеко от места гибели, c - над пещерой и в вырытом погребе, w - постель
## в воде, h - в доме на втором этаже, s - погиб на палубе, а судно качнуло, b - койка на судне, что ушло, u - провалился под землю,
## j - судно прошло путь разом, а игрок на палубе.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "fcwhsbuj"
	for c: String in only:
		G.player.set_physics_process(true)
		G.player.home = Vector3.INF
		await call("_" + c, t)


## Погибнуть здесь и очнуться. Отдаёт, где встал, и сколько ждал.
func _wake(t: Node, what: String, wet := false) -> Vector3:
	var P := G.player
	P.health = 1.0
	P.hurt(500.0, "проверка")
	t.ok(P.dead, what + ": погиб%s" % ("" if P.dead else ", ждёт опоры %.2f с, в толще %.2f с, живёт %s" % [P._landing, P._sunk, P.active]))
	await t.sec(1.0)
	P.respawn()
	G.hud.close()
	var t0 := Time.get_ticks_msec()
	var up: bool = await t.till(func() -> bool: return P._landing <= 0.0, 60.0)
	var hp := P.health
	await t.sec(3.0)
	var p := P.global_position
	var top := G.world.top(p.x, p.z)
	var solid := G.world.density(p + Vector3(0, 0.9, 0)) > 0.12
	var under := G.ray(p + Vector3(0, 0.5, 0), p - Vector3(0, 0.8, 0), G.SOLID, [P.get_rid()] as Array[RID])
	var text := "%s: стоит %s, верх земли %.1f, под ногами %s, ждал %.1f с, здоровье %.0f -> %.0f, в воде %s" % [what, p.snappedf(0.1), top, "пусто" if under.is_empty() else under.collider.get_class(), (Time.get_ticks_msec() - t0) / 1000.0 - 3.0, hp, P.health, P.in_water]
	t.ok(up and not under.is_empty() and not solid and P.health > hp - 3.0 and (wet or not P.in_water), text)
	return p


func _f(t: Node) -> void:
	var s: Vector3 = G.game.spawn
	await t.stand(t.ground(s.x + 420.0, s.z + 160.0) + Vector3(0, 0.6, 0))
	var p := await _wake(t, "далеко")
	t.ok(G.flat(p - s).length() < 8.0 and absf(p.y - G.world.top(p.x, p.z)) < 1.5, "у начала пути: %.1f м от него" % G.flat(p - s).length())


func _c(t: Node) -> void:
	var s: Vector3 = G.game.spawn
	# Пустота прямо под местом, где очнётся: свод в полтора метра.
	var at := Vector3(s.x + 14.0, G.world.top(s.x + 14.0, s.z), s.z)
	G.player.home = at + Vector3(0, 0.3, 0)
	await t.stand(at + Vector3(0, 0.6, 0))
	G.terrain.dig_soon(at - Vector3(0, 4.4, 0), 2.4, 1.0, func(_d: Dictionary) -> void: pass)
	await t.sec(3.0)
	await t.stand(t.ground(s.x + 300.0, s.z - 200.0) + Vector3(0, 0.6, 0))
	var p := await _wake(t, "над пещерой")
	t.ok(p.y > at.y - 1.0, "наверху, а не в пещере: %.1f при земле %.1f" % [p.y, at.y])
	await _cellar(t, true)
	await _cellar(t, false)


## Погреб с постелью. Сухой: свод подпёрт, просыпается внизу. Затопленный: наверху, а не в воде.
func _cellar(t: Node, dry: bool) -> void:
	var s: Vector3 = G.game.spawn
	var at := Vector3.INF
	for i in 900:
		var r := 30.0 + i * 0.9
		var x := s.x + cos(i * 2.4) * r
		var z := s.z + sin(i * 2.4) * r
		var y := G.world.top(x, z)
		var near := 0
		var flat := 0.0
		for k in 8:
			near += int(G.world.water_level(x + cos(k * 0.785) * 26.0, z + sin(k * 0.785) * 26.0) > -900.0)
			flat = maxf(flat, absf(G.world.top(x + cos(k * 0.785) * 4.0, z + sin(k * 0.785) * 4.0) - y))
		if flat < 1.2 and G.world.water_level(x, z) < -900.0 and (y > 10.0 and near == 0 if dry else y > 0.6 and y < 2.5 and near > 1):
			at = Vector3(x, y, z)
			break
	var name := "сухой погреб" if dry else "затопленный погреб"
	if at == Vector3.INF:
		print("    места под ", name, " нет")
		return
	await t.stand(at + Vector3(0, 0.6, 5.0))
	G.terrain.dig_soon(at - Vector3(0, 4.4, 0), 2.2, 1.0, func(_d: Dictionary) -> void: pass)
	await t.sec(3.0)
	for k in 4:
		var o := at + Vector3(cos(k * PI * 0.5), 0, sin(k * PI * 0.5)) * 1.3
		G.build.add("log", Transform3D(Basis(Vector3.BACK, PI * 0.5), o - Vector3(0, 4.3, 0)), Vector3(4.2, 0.24, 0.24), {"nail": true}, true)
	var bed := at - Vector3(0, 5.6, 0)
	G.player.home = bed
	var under := Perch.flooded(at - Vector3(0, 6.5, 0))
	print("    %s: %s, воды внутри %s" % [name, at.snappedf(0.1), under])
	var p := await _wake(t, name)
	if dry:
		t.ok(p.y < at.y - 4.0 and G.flat(p - at).length() < 3.0, "проснулся у себя внизу: %.1f м от верха" % (at.y - p.y))
	elif under:
		t.ok(p.y > at.y - 1.5, "проснулся наверху, а не в воде: %.1f м от верха" % (at.y - p.y))


func _w(t: Node) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var sea: Vector3 = Y._sea()
	G.player.home = sea + Vector3(0, 0.6, 0)
	var p := await _wake(t, "постель в воде")
	t.ok(G.world.water_level(p.x, p.z) < -900.0 or p.y > G.world.water_level(p.x, p.z) - 0.2, "на берегу: %.0f м от постели" % p.distance_to(sea))


func _h(t: Node) -> void:
	var s: Vector3 = G.game.spawn
	var o: Vector3 = t.open(t.ground(s.x - 12.0, s.z + 6.0), 30.0)
	o.y = G.world.top(o.x, o.z)
	for x: float in [-2.0, 2.0]:
		for z: float in [-2.0, 2.0]:
			G.build.add("log", Transform3D(Basis(Vector3.BACK, PI * 0.5), o + Vector3(x, 1.5, z)), Vector3(4.0, 0.3, 0.3), {"nail": true}, true)
	for k in 5:
		for y: float in [2.6, 5.0]:
			G.build.add("plank", Transform3D(Basis.IDENTITY, o + Vector3(0, y, -2.0 + k)), Vector3(4.4, 0.08, 1.0), {"nail": true}, true)
	var bed := G.build.add("bed", Transform3D(Basis.IDENTITY, o + Vector3(-0.8, 2.9, 0)), Items.get_def("bed").part.size, {}, true)
	await t.stand(o + Vector3(0, 0.4, 4.0))
	G.player.settle_home(G.build.parts[bed])
	await t.stand(t.ground(s.x + 260.0, s.z + 260.0) + Vector3(0, 0.6, 0))
	var p := await _wake(t, "в доме")
	t.ok(absf(p.y - o.y - 2.64) < 0.5 and G.flat(p - o).length() < 3.0, "на своём этаже: %.1f м над землёй" % (p.y - o.y))


## Судно в море, игрок на палубе.
func _ship(t: Node) -> Vehicle:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 8.0, 0)
	await t.sec(6.0)
	var v := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, sea))
	await t.sec(4.0)
	G.player.set_physics_process(true)
	G.player.come_aboard(v)
	await t.sec(1.0)
	return v


func _s(t: Node) -> void:
	var v := await _ship(t)
	t.ok(G.player.deck == v, "на палубе")
	var P := G.player
	P.hurt(500.0, "проверка")
	# Пока экран смерти открыт, судно разворачивает и кренит.
	v.freeze = true
	v.global_transform = v.global_transform * Transform3D(Basis.from_euler(Vector3(0.25, 0.8, 0.3)), Vector3(4, 0, 9))
	await t.sec(0.5)
	P.dead = false
	var p := await _wake(t, "погиб на палубе")
	t.ok(G.flat(p - G.game.spawn).length() < 8.0, "качка судна не унесла: %.1f м от начала пути" % G.flat(p - G.game.spawn).length())
	v.queue_free()
	await t.sec(0.5)


## Судно прошло свой путь разом: стоявший на палубе едет с ним. А ушёл с палубы сам - она его за собой не тянет.
func _j(t: Node) -> void:
	var v := await _ship(t)
	var P := G.player
	P.health = 100.0
	t.ok(P.deck == v, "на палубе")
	var was := v.global_transform.affine_inverse() * P.global_position
	v.global_position += Vector3(0, 0, v._len + 90.0)
	await t.sec(1.5)
	var now := v.global_transform.affine_inverse() * P.global_position
	t.ok(P.deck == v and not P.in_water and now.distance_to(was) < 3.0, "судно ушло на %.0f м разом - игрок на той же палубе: сдвиг по ней %.1f м, в воде %s" % [v._len + 90.0, now.distance_to(was), P.in_water])
	var s: Vector3 = G.game.spawn
	await t.stand(t.ground(s.x, s.z) + Vector3(0, 0.6, 0))
	var at := P.global_position
	v.global_position += Vector3(25, 0, 0)
	await t.sec(1.0)
	t.ok(P.deck == null and G.flat(P.global_position - at).length() < 1.0, "сошёл далеко - палуба его не тянет: %.1f м" % G.flat(P.global_position - at).length())
	v.lost = true
	v.queue_free()
	await t.sec(0.5)


func _b(t: Node) -> void:
	var v := await _ship(t)
	var beds := Berth.beds(v)
	t.ok(not beds.is_empty(), "койка есть")
	if beds.is_empty():
		return
	G.player.settle_home(v._world(beds[0]), v)
	v.global_position += Vector3(60, 0, 40)
	var s: Vector3 = G.game.spawn
	await t.stand(t.ground(s.x, s.z) + Vector3(0, 0.6, 0))
	var p := await _wake(t, "койка на судне", true)
	t.ok(p.distance_to(v.global_position) < v._len, "у своей койки, хоть судно и ушло: %.0f м от него" % p.distance_to(v.global_position))
	v.lost = true
	v.queue_free()
	await t.sec(0.5)
	p = await _wake(t, "судна больше нет")
	t.ok(G.flat(p - s).length() < 8.0, "у начала пути: %.1f м" % G.flat(p - s).length())


func _u(t: Node) -> void:
	var s: Vector3 = G.game.spawn
	var P := G.player
	await t.stand(t.ground(s.x, s.z) + Vector3(0, 0.4, 0))
	await t.sec(2.0)
	P.health = 100.0
	for deep: float in [4.0, 12.0, 60.0]:
		P._firm = Vector3.INF
		P.global_position = Vector3(s.x, G.world.top(s.x, s.z) - deep, s.z)
		P.reset_physics_interpolation()
		await t.till(func() -> bool: return P.global_position.y > G.world.top(P.global_position.x, P.global_position.z) - 0.6 and P._landing <= 0.0 and P.is_on_floor(), 25.0)
		var p := P.global_position
		t.ok(p.y > G.world.top(p.x, p.z) - 0.6 and P.health > 95.0, "провалился на %.0f м - снова наверху: %.1f м от верха, здоровье %.0f" % [deep, p.y - G.world.top(p.x, p.z), P.health])
