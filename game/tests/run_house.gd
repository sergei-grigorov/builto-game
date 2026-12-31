extends RefCounted
## Надстройка на палубе: стойки по шпангоутам, стены, крыша. И парус под бушпритом, и шлюпка на палубе.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var F: RefCounted = load("res://tests/run_fit.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.45
	var P := G.player
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 20)
	await t.sec(5.0)
	var v := Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.4), s + Vector3(0, -1.6, 0)))
	v.moored = true
	await t.sec(5.0)
	var ship: Yard.Ship = F._ship(v)
	var top := 0.0
	for q in ship.decks:
		if absf(float(q.data.at[0])) < 2.0:
			top = maxf(top, float(q.data.y))
	print("    палуба на ", top)
	var xs: Array[float] = []
	for st: Dictionary in ship.stations:
		if st.has("p") and st.p and absf(float(st.x)) < 3.4:
			xs.append(float(st.x))
	print("    шпангоуты ", xs)
	P.bag.slots[0] = {"id": "beam", "n": 20}
	P.bag.slots[1] = {"id": "plank", "n": 20}
	P.bag.slots[2] = {"id": "plank", "n": 20}
	P.bag.slots[8] = {"id": "nails", "n": 60}
	P.bag.slots[9] = {"id": "wedge", "n": 60}
	P.bag.sel = 0
	P.bag.touch()
	var loc := v.global_transform.affine_inverse() * ship.xf
	loc.origin += loc.basis.y * Shaped.KEEL.x * 0.5
	var kx := func(p: Vector3) -> Vector3: return v.global_transform * loc * p
	P.global_position = kx.call(Vector3(xs[0] - 1.8, top + 0.4, 0.0))
	P.set_physics_process(true)
	await t.sec(1.0)
	Yard.mode["beam"] = 2
	for x: float in [xs[0], xs[2]]:
		for z: float in [-1.0, 1.0]:
			# У первого шпангоута сзади дверь каюты: становимся с другой стороны.
			P.global_position = kx.call(Vector3(x + (1.6 if x == xs[0] else -1.6), top + 0.3, 0.0))
			await t.sec(0.5)
			# Целим в палубу чуть ближе к себе: у третьего шпангоута сразу за ним комингс люка, и на качке взгляд цеплял его,
			# а к комингсу брус просто приставляют.
			await t.aim(kx.call(Vector3(x + (0.08 if x == xs[0] else -0.12), top + 0.04, z)))
			if z < 0:
				print("    ", t.names())
				await t.shot("h_post%d" % int(x))
			var had := v.parts.size()
			var see: Array = P.acts.names() if P.acts.has_method("names") else [t.names()]
			await t.do("Поставить")
			await t.sec(0.2)
			if v.parts.size() <= had:
				print("    не встала: стою ", kx.call(Vector3.ZERO).distance_to(P.global_position), " м от середины, на полу ", P.is_on_floor(), ", цель ", kx.call(Vector3(x + 0.05, top + 0.12, z)).distance_to(P.eye()), " м, было в подсказке ", see, ", теперь ", t.names(), ", брусьев ", P.bag.slots[0], ", занят ", P.hands.busy)
	var posts := v.parts.filter(func(q: Build.Piece) -> bool: return q.data.get("beam", "") == "post")
	if posts.size() < 4:
		for q: Build.Piece in v.parts.slice(-5):
			print("    последним поставлено ", q.id, " ", q.size, " ", loc.affine_inverse() * q.xf.origin, " ", q.data)
		print("    брусьев осталось ", P.bag.slots[0], ", на земле рядом ", G.build.pieces_near(P.global_position, 5.0).size() if G.build.has_method("pieces_near") else -1)
	t.ok(posts.size() == 4, "стоек %d" % posts.size())
	for q: Build.Piece in posts:
		print("      ", loc.affine_inverse() * q.xf.origin, " ", q.size)
	if posts.size() < 4:
		return
	# Доска к стойке - стена.
	P.bag.sel = 1
	P.bag.touch()
	var n0 := v.parts.size()
	for i in 9:
		P.global_position = kx.call(Vector3((xs[0] + xs[2]) * 0.5, top + 0.3, -0.6))
		await t.sec(0.3)
		await t.aim(kx.call(Vector3(xs[2] - 0.17, top + 0.35 + i * 0.22, 0.98)))
		if i % 4 == 0:
			print("    ", t.names())
			await t.shot("h_wall%d" % i)
		await t.do("Строить")
	t.ok(v.parts.size() >= n0 + 5, "досок в стене %d" % (v.parts.size() - n0))
	await Y._look(t, kx.call(Vector3((xs[0] + xs[2]) * 0.5, top + 1.0, 0)), v.global_basis * loc.basis * Vector3(3.5, 2.4, 4.5), "h_house")
	# Парус под бушпритом.
	var sprit: Build.Piece = null
	for q in v.parts:
		if q.data.get("step", "") == "bow":
			sprit = q
	print("    бушприт ", sprit != null)
	if sprit:
		P.bag.slots[3] = {"id": "yard", "n": 1}
		P.bag.slots[4] = {"id": "cloth", "n": 30}
		P.bag.sel = 3
		P.bag.touch()
		var tip := v.global_transform * (sprit.xf * Vector3(sprit.size.x * 0.12, -0.08, 0))
		P.set_physics_process(false)
		P.global_position = tip + v.global_basis * loc.basis * Vector3(0.6, 0.0, 1.6) - Vector3(0, 2.4, 0)
		await t.sec(0.3)
		var k0 := v.rig.spars.size()
		var pl := G.build._plan_spar("yard", Items.get_def("yard").part.size, tip, Vector3.DOWN, v.piece_at(v.shape_owner_get_shape_index(sprit.owner_id, 0)))
		v.rig.put("yard", v.global_transform.affine_inverse() * pl.xf, pl.size, {"mast": Rig.rid_of(sprit), "rid": Rig.fresh()})
		await t.sec(0.4)
		t.ok(v.rig.spars.size() == k0 + 1, "рея под бушпритом")
		var y: Build.Piece = v.rig.spars[-1]
		print("    парус на ней ", v.rig.measure(y))
		y.data.sail = {"h": v.rig.measure(y).h, "n": v.rig.measure(y).n}
		y.data.up = 1.0
		await t.sec(1.0)
		await Y._look(t, v.global_transform * y.xf.origin, v.global_basis * loc.basis * Vector3(5, 1.5, 7), "h_low")
		await t.shot("h_sprit")
	# Шлюпка на палубе едет вместе с судном.
	var b := Shipwright.spawn("sloop", Transform3D(v.global_basis, kx.call(Vector3(0.6, top + 1.2, 0))))
	await t.sec(0.3)
	b.stow(v)
	var rel := v.global_transform.affine_inverse() * b.global_position
	v.moored = false
	v.linear_velocity = v.global_basis.z * -4.0
	await t.sec(3.0)
	t.ok((v.global_transform.affine_inverse() * b.global_position).distance_to(rel) < 0.05, "шлюпка едет с судном")
	await Y._look(t, b.global_position, v.global_basis * Vector3(6, 4, 3), "h_boat")
	b.stow(null)
	t.ok(b.stowed == null and not b.freeze, "шлюпка снята")
