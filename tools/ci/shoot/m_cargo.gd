extends RefCounted
## Перевозка у деревни без причала: лодка у берега с грузом, грузчики, каравелла с пушками.
var cam: Camera3D

func eye(t: Node, at: Vector3, to: Vector3, n: String, fov := 60.0) -> void:
	var P := G.player
	if cam == null:
		cam = Camera3D.new()
		var c := P.camera
		cam.near = c.near
		cam.far = maxf(c.far, 1200.0)
		cam.cull_mask = c.cull_mask
		cam.environment = c.environment
		cam.attributes = c.attributes
		G.game.add_child(cam)
	cam.fov = fov
	cam.look_at_from_position(at, to)
	cam.make_current()
	cam.reset_physics_interpolation()
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	await t.shot(n)

func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	P.spared = true
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.40
	var K := G.folk
	var F := K.freight
	var v := {}
	var spot := {}
	for q in K.around(P.global_position, 6):
		if not v.is_empty() or q.get("town", false) or q.style == "tent" or not K._shore(q):
			continue
		K.dockside._next[q.id] = 1e9
		var c: Dictionary = Traders.of("k/caravel")
		spot = K.dockside.place(q, float(c.l), float(c.wide), float(c.deep), "r")
		if not spot.is_empty() and G.flat(G.vec(spot.at)).distance_to(G.flat(Freight.gate(q))) < 120.0:
			v = q
	print("МЕСТО ", v.get("name"))
	if v.is_empty():
		return
	Ages.hurry(v)
	v.pop = 9
	v.rep = 20
	(v.queue as Array).clear()
	await t.put(v.p + Vector3(5, 1.0, 5))
	await t.sec(8.0)
	K._people(v)
	for n: Vehicle in Harbor.ships_of(v):
		n.lost = true
		n.queue_free()
	var s := Traders.spawn("k/caravel", Dockside._pose(spot, "k/caravel"), 3)
	s.moored = true
	await t.put(Freight.bank_near(v, s.global_position) + Vector3(0, 1.2, 0))
	await t.sec(6.0)
	print("ПУШЕК ", s.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size())
	v.stock = {"rope": 60, "salt": 60, "honey": 30, "plank": 80, "bread": 40}
	v.coins = 4000
	Hold.stow(s, "cloth", 18)
	Hold.stow(s, "ingot_iron", 12)
	t.give("coin", 3000)
	print("СДЕЛКА ", F.deal(v, s, {"cloth": 10, "ingot_iron": 6}, {"rope": 40, "salt": 40, "honey": 16, "plank": 40}))
	var o := F.of_ship(s)
	if o == null:
		return
	G.hud.visible = false
	P.hands.visible = false
	var to := ((s.global_position - o.pile.origin) * Vector3(1, 0, 1)).normalized()
	var side := to.cross(Vector3.UP)
	await eye(t, s.global_position + side * 17.0 - to * 8.0 + Vector3(0, 6, 0), s.global_position + Vector3(0, 2.0, 0), "c_ship", 60.0)
	var seen := {}
	Engine.time_scale = 3.0
	for i in 260:
		await t.sec(1.0)
		if G.sky.hour() > 18.0:
			G.sky.time = floorf(G.sky.time) + 1.3
			o.last = G.sky.time
		var swim := 0
		for j: Dictionary in F._jobs.values():
			if is_instance_valid(j.q) and (j.q as Person)._load.visible and Seaway.depth((j.q as Person).global_position) > 1.0:
				swim += 1
		if swim > 0:
			print("ВПЛАВЬ С НОШЕЙ ", swim)
		for f: Variant in o.ferries:
			if not is_instance_valid(f):
				continue
			var y := f as Ferry
			var k := "%s_%s" % [y.craft.kind, y._step]
			if y.hold.size() > 1 and int(seen.get(k, 0)) < 2 and y._step in ["load", "home", "unload", "row", "give"]:
				seen[k] = int(seen.get(k, 0)) + 1
				Engine.time_scale = 0.2
				var b: Transform3D = y.global_transform
				print("КАДР ", k, " нош ", y.hold.map(func(l: Dictionary) -> String: return l.id), " куча ", y._pile != null, " людей ", y.men.size())
				await eye(t, b.origin + b.basis.x * 3.4 + b.basis.z * 2.6 + Vector3(0, 2.6, 0), b.origin + Vector3(0, 0.3, 0), "c_%s_%d" % [k, seen[k]], 62.0)
				await eye(t, o.pile.origin.lerp(b.origin, 0.5) + side * 9.0 + Vector3(0, 4.0, 0), o.pile.origin.lerp(b.origin, 0.6), "c_%s_%d_w" % [k, seen[k]], 66.0)
				Engine.time_scale = 3.0
		if o.over:
			break
	Engine.time_scale = 1.0
	print("ИТОГО ", seen, " ", F.note(o))
