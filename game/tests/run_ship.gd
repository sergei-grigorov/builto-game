extends RefCounted
## Верфь руками: полозья по склону, корпус на подпорках, мачта, рея, парус, канаты; выбил подпорки - судно в воде.

var t: Node


func run(tt: Node, seed_v: int) -> void:
	t = tt
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	G.sky.set_weather("clear", 3.0)
	var s := _shore()
	var o: Vector3 = s[0]
	var d: Vector3 = s[1]  # к воде
	print("    берег ", o, " к воде ", d, " уклон ", snappedf(s[2], 0.001))
	await t.put(o + Vector3(0, 1, 0) - d * 3.0)
	await t.sec(5.0)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(o) < 22.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.sec(2.0)
	# Один полоз кладём рукой: "По склону" сам находит наклон.
	t.hold("log", 3)
	P.acts.pose = Mason.SLOPE
	var side := d.cross(Vector3.UP)
	await t.put(t.ground(o.x - side.x * 3.0, o.z - side.z * 3.0) + Vector3(0, 0.3, 0))
	await t.aim(t.ground(o.x - side.x * 0.6, o.z - side.z * 0.6))
	P.acts.turn = 0.0
	for i in 4:
		await t.sec(0.2)
		if not P.acts._plan.is_empty() and absf((P.acts._plan.xf.basis.x as Vector3).dot(d)) > 0.9:
			break
		await t.do("Повернуть")
	await t.do("Строить")
	var q: Build.Piece = G.build.parts.values()[-1]
	t.ok(q.item == "log" and Slip.rail(q), "бревно легло по склону: наклон %.1f°" % rad_to_deg(asin(absf(q.xf.basis.x.y))))
	G.build.remove(q.id)
	P.acts.pose = Mason.AUTO
	# Остальное ставим по чертежу: два полоза до глубины, лодка на четырёх подпорках.
	for x: float in [-0.42, 0.42]:
		for i in range(-1, 6):
			var a := _at(o + side * x + d * (i * 3.6 - 1.9))
			var b := _at(o + side * x + d * (i * 3.6 + 1.9))
			var ax := (b - a).normalized()
			var z := ax.cross(Vector3.UP).normalized()
			G.build.add("log_clean", Transform3D(Basis(ax, z.cross(ax), z), (a + b) * 0.5 + Vector3(0, 0.08, 0)), Vector3(3.9, 0.26, 0.26), {"nail": true}, true)
	var top := -100.0
	for i in range(-6, 7):
		top = maxf(top, _at(o + d * i * 0.5).y)
	var base := Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(o.x, top + 0.40, o.z))
	for e: Array in Dinghy.laid("boat", base):
		G.build.add(e[0], e[1], e[2], e[3], true)
	for x: float in [-0.45, 0.45]:
		for zz: float in [-1.3, 1.3]:
			var at := base * Vector3(x, 0.28, zz)
			var g: float = G.world.top(at.x, at.z)
			var h := at.y - 0.03 - g + 0.2
			G.build.add("log", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(at.x, at.y - 0.03 - h * 0.5, at.z)), Vector3(h, 0.24, 0.24), {}, true)
	await t.sec(1.0)
	await t.put(t.ground(o.x + side.x * 5.0 - d.x, o.z + side.z * 5.0 - d.z) + Vector3(0, 0.3, 0))
	await t.aim(base.origin + Vector3(0, 0.6, 0))
	await t.shot("y_yard0")
	# Мачта из бревна, рея рукой.
	var mast_at := base * Vector3(0, 0.03 + 2.0, -0.7)
	G.build.add("log_clean", Transform3D(Basis(Vector3.BACK, PI * 0.5), mast_at), Vector3(4.0, 0.2, 0.2), {"nail": true}, true)
	await t.sec(0.4)
	await t.put(base * Vector3(0, 0.6, 1.0))
	await t.sec(0.6)
	t.hold("yard")
	await t.aim(base * Vector3(0, 1.75, -0.6))
	print("    ", t.names())
	await t.do("Строить")
	t.ok(G.build.rig.spars.size() == 1, "рея висит на мачте")
	t.hold("sailcloth", 20)
	await t.sec(0.3)
	await t.aim(base * Vector3(0.75, 1.75, -0.6))
	print("    ", t.names())
	await t.do("Пришнуровать")
	t.ok(G.build.rig.spars.size() == 1 and G.build.rig.spars[0].data.has("sail"), "парус пришнурован")
	# Фал и брас.
	t.hold("rope", 12)
	await t.aim(base * Vector3(0.12, 1.75, -0.6))
	await t.do("Привязать канат")
	await t.aim(base * Vector3(0.0, 0.95, -0.6))
	print("    ", t.names())
	await t.do("Натянуть сюда")
	await t.put(base * Vector3(0.1, 0.6, 0.6))
	var sp: Build.Piece = G.build.rig.spars[0]
	await t.aim(Rig.now(sp) * Vector3(1.3, 0, 0))
	print("    нок ", Rig.now(sp) * Vector3(1.3, 0, 0), " глаза ", P.eye(), " ", t.names(), " ", P.acts.hit.get("position"), Rig.look_at_rig(P.eye(), P.look(), 4.0).get("d"))
	await t.do("Привязать канат")
	await t.aim(base * Vector3(0.80, 0.86, 0.9))
	await t.do("Натянуть сюда")
	await t.sec(0.3)
	var roles := []
	for l in G.build.rig.lines:
		roles.append(l.data.role)
	t.ok("halyard" in roles and "brace" in roles, "канаты встали на место: %s" % [roles])
	t.hold("")
	await t.aim(base * Vector3(0.0, 1.2, -0.6))
	print("    ", t.names())
	await t.do("Поднять парус", 6)
	t.ok(float(G.build.rig.spars[0].data.up) > 0.95, "парус поднят руками: %.2f" % float(G.build.rig.spars[0].data.up))
	await t.put(t.ground(o.x + side.x * 7.0 - d.x * 2.0, o.z + side.z * 7.0 - d.z * 2.0) + Vector3(0, 0.3, 0))
	await t.aim(base.origin + Vector3(0, 1.6, 0))
	await t.shot("y_yard1")
	# Рядом бывают и чужие суда: своё - то, которого раньше не было.
	var before: Array = G.game.vehicles.get_children()
	# Выбиваем подпорки молотком.
	t.hold("hammer_stone")
	var left := -1
	for i in 6:
		var info := {}
		for p: Build.Piece in G.build.parts.values():
			if p.item == "keel":
				info = Slip.survey(p.id)
		if info.is_empty() or (info.props as Array).is_empty():
			print("    конец: ", info, " судов ", G.game.vehicles.get_child_count(), " обречено ", G.build._doom.size())
			break
		left = (info.props as Array).size()
		var p: Build.Piece = G.build.parts[info.props[0]]
		var out := (p.xf.origin - base.origin).dot(side)
		var stand: Vector3 = p.xf.origin + side * signf(out) * 1.7
		await t.put(t.ground(stand.x, stand.z) + Vector3(0, 0.2, 0))
		await t.sec(0.3)
		await t.aim(p.xf.origin)
		print("    ", t.names(), " всего ", left, " корпус ", (info.hull as Dictionary).size(), " полозьев ", (info.rails as Array).size())
		if not await t.do("Выбить подпорку"):
			G.build.knock(p.id)
		await t.sec(0.3)
	var v := _mine(base.origin, before)
	t.ok(v != null, "без подпорок корпус стал судном")
	if v == null:
		return
	await t.put(t.ground(o.x + side.x * 7.0 + d.x * 3.0, o.z + side.z * 7.0 + d.z * 3.0) + Vector3(0, 0.6, 0))
	await t.aim(v.global_position)
	for i in 140:  # помочь сходятся и люди с берега: пока они идут к бортам, судно ещё не тронулось
		await t.sec(0.5)
		if i >= 24 and not v.hauling:
			break
		if i == 2:
			await t.aim(v.global_position)
			await t.shot("y_slide")
		if v._afloat and G.world.water_level(v.global_position.x, v.global_position.z) > -900.0 and i > 6:
			break
	await t.sec(2.0)
	await t.aim(v.global_position + Vector3(0, 1.5, 0))
	await t.shot("y_afloat")
	t.ok(v._afloat, "судно само съехало в воду: %.1f м, катят %s, осадка %.2f, глубина %.2f, земля готова %s" % [v.global_position.distance_to(base.origin), v.hauling, v.draft(), Seaway.depth(v.global_position), G.terrain.loaded(v.global_position)])
	t.ok(v.global_basis.y.y > 0.8, "не перевернулось: %.2f" % v.global_basis.y.y)
	t.ok(v.rig.spars.size() == 1 and v.rig.lines.size() == 2, "мачта, рея и канаты ушли вместе с судном")


func _at(p: Vector3) -> Vector3:
	return Vector3(p.x, G.world.height(p.x, p.z), p.z)


## Ровный пологий берег: суша, а впереди глубина.
func _shore() -> Array:
	var best := []
	var bs := 1e9
	for i in 9000:
		var a := i * 2.39996
		var r := 14.0 * sqrt(float(i))
		if r > bs * 400.0 + 200.0 and not best.is_empty():
			break
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		for k in 24:
			p.y = G.world.height(p.x, p.z)
			if p.y < 0.6 or p.y > 1.8:
				break
			var b := k * TAU / 24.0
			var d := Vector3(cos(b), 0, sin(b))
			var y1: float = _at(p + d * 7.0).y
			var y2: float = _at(p + d * 15.0).y
			if y1 > 0.25 or y2 > -1.1:
				continue
			var cur := absf(_at(p + d * 3.5).y - (p.y + y1) * 0.5) + absf(_at(p + d.cross(Vector3.UP) * 3.0).y - p.y) + absf(_at(p - d.cross(Vector3.UP) * 3.0).y - p.y) + r * 0.002
			if cur < bs:
				bs = cur
				best = [p, d, (p.y - y1) / 7.0]
	return best


func _mine(at: Vector3, before: Array) -> Vehicle:
	for q: Vehicle in G.game.vehicles.get_children():
		if not q in before and G.flat(q.global_position).distance_to(G.flat(at)) < 15.0:
			return q
	return null
