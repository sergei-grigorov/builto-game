extends RefCounted
## Пушечные люки и команда. Буквы: o - открыть и задраить всё судно, r - по палубам, f - огонь при задраенных и откат,
## c - прекратить огонь в шторм и в тишь, w - предупреждение в начале шторма, s - запись, h - руками игрока, i - кадры палубы.

var Y: RefCounted
var P: Player
var v: Vehicle


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	P = G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "orfcwshi"
	var name: String = a[4] if a.size() > 4 else "galleon"
	var vil: Dictionary = G.folk.around(P.global_position, 3)[0]
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 9, 22)
	await t.sec(4.0)
	v = Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -0.6, 0)), 3)
	v.moored = true
	await t.sec(4.0)
	var s := G.folk.crew
	s.vessel = v
	s._vessel_at = v.global_position
	s.mates.clear()
	O._hire(s, vil, 10)
	for i in s.mates.size():
		s.set_role(s.mates[i], ["helm", "gun", "gun", "sail", "sail", "sail", "carp", "cook", "guard", "look"][i], v)
	Hold.stow(v, "gunpowder", 60)
	Hold.stow(v, "stone", 40)
	Hold.stow(v, "bread", 40)
	await t.sec(3.0)
	var B := v.battery
	var guns := B.slots.filter(func(q: Dictionary) -> bool: return q.gun != null)
	print("    ", name, ": люков ", B.slots.size(), ", пушек у них ", guns.size(), ", рядов ", B.rows(), ", людей на судне ", s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null).size())
	t.ok(guns.size() >= 8 and guns.size() == v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size(), "у каждой пушки свой люк: %d" % guns.size())
	if only.contains("o") or only.contains("i"):
		_muzzles(t, "сначала")
		await _side(t, "gp_open")
		await _deck(t, "gp_deck_open")
		B.order("shut")
		await t.sec(1.6)
		await _deck(t, "gp_deck_work")
		t.ok(await _until(t, 90.0), "задраили по приказу: %s" % _state())
		_shut(t)
		await _side(t, "gp_shut")
		await _deck(t, "gp_deck_shut")
		B.order("open")
		t.ok(await _until(t, 90.0), "открыли по приказу: %s" % _state())
		_muzzles(t, "открыли")
	if only.contains("r") and B.rows().size() > 1:
		B.order("open")
		await _until(t, 90.0)
		var low: int = B.rows()[0]
		B.order("shut", low)
		await _until(t, 90.0)
		t.ok(B.slots.all(func(q: Dictionary) -> bool: return bool(q.port.data.open) == (q.row != low)), "задраена одна нижняя палуба")
		B.order("open", low)
		await _until(t, 90.0)
	if only.contains("f"):
		await _fire(t, s)
	if only.contains("c"):
		await _cease(t)
	if only.contains("w"):
		B.order("open")
		await _until(t, 90.0)
		G.hud.pad._toasts.clear()
		P.deck = v
		B._calm = true
		G.sky.set_weather("storm", 9.0)
		var heard := false
		for i in 40:
			P.deck = v
			G.sky.wind = 2.0
			await t.sec(0.1)
			heard = heard or G.hud.pad._toasts.any(func(m: Dictionary) -> bool: return str(m.text).contains("задраить")) or G.folk.report.now.get("key", "") == "storm"  # или человек уже идёт с этим к капитану
		t.ok(heard, "в начале шторма команда спрашивает про люки")
		G.sky.set_weather("clear", 9.0)
		G.sky.wind = 0.2
	if only.contains("s"):
		await _saved(t)
	if only.contains("h"):
		await _hands(t)


## Ждать, пока приказ выполнят.
func _until(t: Node, limit: float) -> bool:
	Engine.time_scale = 3.0
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < limit * 1000.0 and (v.battery.busy() or not v.battery._moves.is_empty()):
		await t.get_tree().process_frame
	Engine.time_scale = 1.0
	await t.sec(0.3)
	print("    заняло ", (Time.get_ticks_msec() - from) * 3 / 1000, " с игры")
	return not v.battery.busy()


func _state() -> String:
	var B := v.battery
	return "открыто %d из %d, выкачено %d" % [Battery.open_ports(v).size(), B.slots.size(), B.slots.filter(func(q: Dictionary) -> bool: return q.gun != null and Battery.is_out(q.gun)).size()]


## Дуло каждой выкаченной пушки: насколько за бортом и насколько мимо середины люка.
func _muzzles(t: Node, when: String) -> void:
	var lo := INF
	var hi := -INF
	var off := 0.0
	var tall := 0.0
	var n := 0
	for q in v.battery.slots:
		if q.gun == null or not Battery.is_out(q.gun):
			continue
		var d: Vector3 = q.gun.xf * Mate.MOUTH - (q.at as Vector3)
		var o := d.dot(q.out)
		var c := d - (q.out as Vector3) * o
		n += 1
		lo = minf(lo, o)
		hi = maxf(hi, o)
		off = maxf(off, Vector2(c.x, c.z).length())
		tall = maxf(tall, absf(c.y))
	t.ok(n > 0 and lo > 0.25 and hi < 0.62, "%s: дула за бортом от %.2f до %.2f м, пушек %d" % [when, lo, hi, n])
	t.ok(off < 0.10 and tall < 0.12, "стволы по центру люка: вбок %.2f, по высоте %.2f" % [off, tall])


## Задраено: дуло внутри, за крышкой, посреди палубы проход.
func _shut(t: Node) -> void:
	var out := -INF
	var gap := INF
	for q in v.battery.slots:
		if q.gun == null:
			continue
		out = maxf(out, (q.gun.xf * Mate.MOUTH - (q.at as Vector3)).dot(q.out))
		var tail: Vector3 = q.gun.xf * Vector3(0, 0, q.gun.size.z * 0.5)
		gap = minf(gap, absf(tail.dot(q.out)))
	t.ok(Battery.open_ports(v).is_empty(), "все крышки опущены")
	t.ok(out < -0.06, "дула за крышками: %.2f" % out)
	t.ok(gap > 0.35, "от откаченной пушки до середины палубы %.2f, проход вдвое шире" % gap)
	var bad := 0
	for q in v.battery.slots:
		var u := PhysicsRayQueryParameters3D.create(v.global_transform * ((q.at as Vector3) + (q.out as Vector3) * 0.7), v.global_transform * ((q.at as Vector3) - (q.out as Vector3) * 0.25), G.LAYER_VEHICLE)
		if v.get_world_3d().direct_space_state.intersect_ray(u).is_empty():
			bad += 1
	t.ok(bad == 0, "в закрытый люк рука не проходит, дыр %d" % bad)


func _fire(t: Node, s: Squad) -> void:
	var B := v.battery
	B.order("shut")
	await _until(t, 90.0)
	for q in B.slots:
		if q.gun:
			q.gun.data.load = true
	# Смотрим поперёк судна на правый борт.
	var q0: Dictionary = B.slots.filter(func(q: Dictionary) -> bool: return q.gun != null and q.side > 0)[0]
	var n: Vector3 = v.global_basis * (q0.out as Vector3)
	P.yaw = atan2(-n.x, -n.z)
	P.pitch = 0.0
	await t.sec(0.2)
	var mate := s.person(s.mates[1]).brain as Mate
	var shot := mate.fire_all()
	var want := B.slots.filter(func(q: Dictionary) -> bool: return q.gun != null and q.side == q0.side).size()
	t.ok(shot == 0 and B.waiting() == want, "огонь при задраенных: сразу %d, ждут люков %d из %d" % [shot, B.waiting(), want])
	var back := 0
	Engine.time_scale = 3.0
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 80000 and B.waiting() > 0:
		await t.get_tree().process_frame
		for q in B.slots:
			if q.gun and q.side == q0.side and B.moving(q.gun) and float(B._moves[q.gun].rate) > 2.0:
				back += 1
	Engine.time_scale = 1.0
	await t.sec(0.5)
	var spent := B.slots.filter(func(q: Dictionary) -> bool: return q.gun != null and q.side == q0.side and not q.gun.data.get("load", false)).size()
	t.ok(B.waiting() == 0 and spent > 0, "открыли, накатили и дали залп: %d за %d с" % [spent, (Time.get_ticks_msec() - from) * 3 / 1000])
	t.ok(back > 0, "после выстрела пушка откатывается")
	t.ok(B.slots.filter(func(q: Dictionary) -> bool: return q.side != q0.side and q.port.data.open).is_empty(), "другой борт остался задраен")
	await _side(t, "gp_fired")
	Engine.time_scale = 3.0
	var again := false
	from = Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 60000 and not again:
		await t.get_tree().process_frame
		again = B.slots.any(func(q: Dictionary) -> bool: return q.side == q0.side and q.gun != null and q.gun.data.get("load", false) and B.ready(q))
	Engine.time_scale = 1.0
	t.ok(again, "зарядили и снова накатили")


func _cease(t: Node) -> void:
	var B := v.battery
	B.order("open")
	await _until(t, 90.0)
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.rain = 0.0
	B.hot = true
	t.ok(not B.cease() and not B.busy() and Battery.open_ports(v).size() == B.slots.size(), "в тихую погоду прекратили огонь - люки открыты")
	G.sky.set_weather("storm", 9.0)
	G.sky.wind = 2.0
	B.hot = true
	t.ok(B.cease() and B.busy(), "в шторм прекратили огонь - пошли задраивать")
	await _until(t, 90.0)
	t.ok(Battery.open_ports(v).is_empty() and B.slots.all(func(q: Dictionary) -> bool: return q.gun == null or not Battery.is_out(q.gun)), "пушки закачены, люки задраены: %s" % _state())
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.rain = 0.0


func _saved(t: Node) -> void:
	var B := v.battery
	B.order("open")
	await _until(t, 90.0)
	B.order("shut", B.rows()[-1])
	await _until(t, 90.0)
	var was := _state()
	var at := []
	for q in B.slots:
		at.append(q.gun.xf.origin if q.gun else Vector3.ZERO)
	var d := v.save()
	v.lost = true
	v.queue_free()
	await t.sec(0.5)
	d = str_to_var(var_to_str(d))
	Vehicle.restore(d)
	await t.sec(1.5)
	v = G.game.vehicles.get_child(-1) as Vehicle
	G.folk.crew.vessel = v
	var far := 0.0
	var m := v.battery.slots
	for i in mini(at.size(), m.size()):
		if m[i].gun:
			far = maxf(far, (at as Array).map(func(o: Vector3) -> float: return o.distance_to(m[i].gun.xf.origin)).min())
	t.ok(_state() == was and far < 0.02, "после загрузки как было: %s, сдвиг %.3f" % [_state(), far])
	v.moored = true
	await t.sec(2.0)
	_muzzles(t, "загрузили")


func _hands(t: Node) -> void:
	var B := v.battery
	G.folk.crew.mates.clear()
	await t.sec(1.0)
	for q in B.slots:
		if q.gun:
			B.roll(q.gun, true, 0.1)
		B.lid(q.port, true, 0.1)
	await t.sec(1.0)
	var q: Dictionary = B.slots.filter(func(o: Dictionary) -> bool: return o.gun != null and Battery.is_out(o.gun))[0]
	var g: Build.Piece = q.gun
	var say := func(p: Build.Piece) -> Array:
		P.acts.list.clear()
		P.acts.label = ""
		var c := v.piece_at(v.shape_owner_get_shape_index(p.owner_id, 0))
		if p.item == "cannon":
			P.acts._o_fixture(c)
		else:
			P.acts._o_ship_part(c)
		return P.acts.list.map(func(o: Dictionary) -> String: return o.n)
	var press := func(p: Build.Piece, n: String) -> bool:
		say.call(p)
		for o: Dictionary in P.acts.list:
			if o.n == n:
				(o.fn as Callable).call()
				return true
		return false
	print("    у люка: ", say.call(q.port), " | у пушки: ", say.call(g))
	t.ok(press.call(q.port, "Задраить люк"), "крышку опускают руками")
	await t.sec(4.0)
	t.ok(not q.port.data.open and not Battery.is_out(g), "пушка сперва откатилась, крышка закрылась")
	g.data.load = true
	t.ok(not (say.call(g) as Array).has("Выстрелить"), "из закатанной не выстрелить")
	t.ok(press.call(q.port, "Открыть люк"), "открыть люк рукой")
	await t.sec(1.5)
	t.ok(press.call(g, "Накатить пушку"), "накатить пушку рукой")
	await t.sec(3.0)
	t.ok(B.ready(q) and press.call(g, "Выстрелить"), "выкаченная стреляет")
	await t.sec(1.0)
	t.ok(not Battery.is_out(g), "и откатывается")
	press.call(g, "Накатить пушку")
	await t.sec(3.0)
	t.ok(press.call(g, "Откатить пушку"), "откатить рукой")
	await t.sec(3.0)
	B.loaded(g)
	t.ok(not Battery.is_out(g) and not B.busy(), "откаченную самим команда не трогает: выкачена %s, держим %s, ждут %s" % [Battery.is_out(g), g.data.get("hold"), B.slots.filter(func(o: Dictionary) -> bool: return o.todo != "").map(func(o: Dictionary) -> Array: return [o.todo, o.row, o.side, is_same(o.gun, g)])])
	# Пока игрок стоит за пушкой, она на него не едет.
	press.call(g, "Накатить пушку")
	await t.sec(3.0)
	P.set_physics_process(false)
	P.deck = v
	P.global_position = v.global_transform * (g.xf * Vector3(0, -0.43, 1.3))
	B.roll(g, false)
	await t.sec(1.0)
	t.ok(float(B._moves.get(g, {"k": 0.0}).k) > 0.9, "на игрока пушка не наезжает")
	P.global_position += Vector3(0, 12, 0)
	await t.sec(3.0)
	t.ok(not Battery.is_out(g), "отошёл - откатилась")


# --- кадры


func _side(t: Node, name: String) -> void:
	var q: Dictionary = v.battery.slots.filter(func(o: Dictionary) -> bool: return o.gun != null and o.side > 0)[-1]
	var x := v.global_basis * (q.out as Vector3)
	var at := v.global_transform * (q.at as Vector3)
	await Y._look(t, at, x * 5.5 + x.cross(Vector3.UP) * 4.0 + Vector3(0, 1.6, 0), name)
	await Y._look(t, at, x * 1.9 + x.cross(Vector3.UP) * 1.3 + Vector3(0, 0.6, 0), name + "_near")
	P.set_physics_process(false)


func _deck(t: Node, name: String) -> void:
	var q: Dictionary = v.battery.slots.filter(func(o: Dictionary) -> bool: return o.gun != null and o.side > 0)[0]
	var out: Vector3 = q.out
	var fw := out.cross(Vector3.UP)
	var o: Vector3 = Battery.flat(q.gun).origin
	var eye := Vector3(o.x, o.y + 1.10, o.z) - out * o.dot(out) - fw * 1.8
	var to := (q.at as Vector3) + fw * 1.6 + Vector3(0, -0.1, 0)
	P.set_physics_process(false)
	for i in 3:
		P.global_position = v.global_transform * eye - Vector3(0, P._eye, 0)
		var d := (v.global_basis * (to - eye)).normalized()
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = asin(d.y)
		P.reset_physics_interpolation()
		await t.sec(0.15)
	await t.shot(name)
