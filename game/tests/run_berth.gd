extends RefCounted
## Быт на судне: гамаки, столы, каюты, укладка груза в трюме. Буквы: g - галеон, i - ост-индский, b - бриг, h - гамак на суше.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.40
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gib"
	var vil: Dictionary = G.folk.around(P.global_position, 3)[0]
	if only.contains("h"):
		var c: Vector3 = await Y._flat(t)
		P.global_position = c + Vector3(0, 0.3, 2.6)
		for x: float in [-1.5, 1.5]:
			G.build.add("log", Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(c.x + x, G.world.top(c.x + x, c.z) + 0.8, c.z)), Vector3(2.0, 0.24, 0.24), {}, true)
		t.give("hammock", 1)
		t.hold("hammock", 1)
		await t.sec(0.4)
		await t.aim(Vector3(c.x, G.world.top(c.x, c.z), c.z))
		print("    ", P.acts.label.replace("\n", " / "), " | ", t.names())
		P.acts._place()
		await t.sec(1.5)
		var hung := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.fix == "sling")
		t.ok(hung.size() == 1, "гамак между столбами висит")
		await t.shot("be_land")
	if only.contains("f"):
		await _ferry(t, Y, O, vil)
		return
	var s0: Vector3 = Y._sea()
	for k in only.replace("h", ""):
		var kind: String = {"g": "galleon", "i": "indiaman", "b": "brig"}[k]
		G.sky.time = floorf(G.sky.time) + 1.40
		P.set_physics_process(false)
		P.global_position = s0 + Vector3(0, 8, 24)
		await t.sec(2.0)
		var v := Shipwright.spawn(kind, Transform3D(Basis.IDENTITY, s0 + Vector3(0, 0.4, 0)), 3)
		await t.sec(3.0)
		v.moored = true
		var lv := Berth.levels(v)
		print("    ", kind, " настилы: ", lv.map(func(l: Dictionary) -> String: return "y %.2f n %d до %.2f стены %s пушек %d" % [l.y, l.n, minf(99, float(l.above)), l.walls.map(func(z: float) -> String: return "%.1f" % z), l.guns]))
		var q := Berth.quarters(v)
		# Каюта в корме.
		if k != "b":
			var up: Dictionary = lv[mini(lv.size() - 2, lv.find(q) + 1)]
			var z := float((up.wide.keys() as Array).max()) * 0.25 - 2.2
			v.attach("bed", v.global_transform * Transform3D(Basis.IDENTITY, Vector3(1.0, float(up.y) + 0.26, z)), Vector3(0.98, 0.52, 2.0), {})
			var bed := v.piece_at(v.shape_owner_get_shape_index(v.parts[-1].owner_id, 0))
			Berth.claim(bed)
			t.ok(Berth.private(v, v.parts[-1].xf.origin), "каюта игрока закрыта для команды: %s" % str(Berth.room(up, z)))
		var pl := Berth.plan(v, 14)
		print("    план: гамаков %d, лежанок %d, столов %d, мест в трюме %d" % [pl.beds.filter(func(b: Dictionary) -> bool: return b.kind == "hammock").size(), pl.beds.filter(func(b: Dictionary) -> bool: return b.kind != "hammock").size(), pl.tables.size(), Hold.racks(v).size()])
		var s := G.folk.crew
		s.vessel = v
		s._vessel_at = v.global_position
		s.mates.clear()
		O._hire(s, vil, 14)
		print("    мест в трюме со всеми людьми: ", Hold.racks(v).size())
		var left := 0
		for it: Array in [["plank", 90], ["bread", 80], ["stone", 60], ["cloth", 60], ["rope", 40], ["stew", 40], ["gunpowder", 30], ["log", 6]]:
			var no := Hold.stow(v, it[0], it[1])
			left += no
			if no > 0:
				print("      не влезло: ", it[0], " ", no)
		var kinds := {}
		for p in v.parts:
			if p.fix == "lashed":
				kinds[p.data.st.id] = int(kinds.get(p.data.st.id, 0)) + 1
		t.ok(left == 0 if k != "b" else kinds.size() >= 2, "груз уложен: %s" % str(kinds))
		Engine.time_scale = 4.0
		for i in 60:  # по лестницам с палубы на палубу ходят всерьёз
			await t.sec(4.0)
			G.sky.time = floorf(G.sky.time) + 0.45
			if Berth.missing(v, 14).is_empty():
				break
		if not Berth.missing(v, 14).is_empty():
			print("    не сделано: ", Berth.missing(v, 14).title, " ", Berth.missing(v, 14).need, " в трюме досок ", Hold.count(v, "plank"), " люди: ", s.mates.map(func(m: Dictionary) -> String: return str(s.person(m).state) if s.person(m) else "-"))
		t.ok(Berth.missing(v, 14).is_empty(), "команда обжилась: гамаков %d, лежанок %d, столов %d" % [v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "hammock").size(), v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "bedroll").size(), v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "table").size()])
		_why(s, v, "перед обедом")
		for m: Dictionary in s.mates:
			m.fed = G.sky.time - 1.0
		var ate := 0
		for i in 14:
			await t.sec(2.0)
			ate = maxi(ate, s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) and s.person(m).state == "sit").size())
			if ate >= 5:
				break
		t.ok(ate > 2, "едят за столом: %d" % ate)
		Engine.time_scale = 1.0
		await _inside(t, v, q, "be_%s_eat" % k, pl.tables[0].at if not pl.tables.is_empty() else Vector3.ZERO)
		await _inside(t, v, lv[0], "be_%s_hold" % k, Vector3.INF)
		G.sky.time = floorf(G.sky.time) + 0.95
		Engine.time_scale = 4.0
		await t.sec(60.0)
		Engine.time_scale = 1.0
		_why(s, v, "ночью")
		var doze := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) and s.person(m).state == "sleep").size()
		var trespass := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) and Berth.private(v, (s.person(m).brain as Mate).post.at)).size()
		t.ok(doze >= 8, "ночью спят %d из 14" % doze)
		for m: Dictionary in s.mates:
			var b := s.person(m).brain as Mate if s.person(m) else null
			if b and Berth.private(v, b.post.at):
				print("      чужой: ", m.name, " ", m.role, " ", s.person(m).state, " ", b.post.at, " цель ", b._goal, " путь ", b._path)
		t.ok(trespass == 0, "в каюте чужих %d" % trespass)
		await _inside(t, v, q, "be_%s_night" % k, Vector3.INF)
		v.lost = true
		v.queue_free()
		await t.sec(0.5)


## Отчего не едят и не спят: вода, тревога, чем заняты.
func _why(s: Squad, v: Vehicle, when: String) -> void:
	print("    ", when, ": час ", snappedf(G.sky.hour(), 0.1), " вода ", snappedf(v.water, 0.01), " тревога «", s.alert, "» отсеки ", v.bilge.rooms.map(func(r: Dictionary) -> float: return snappedf(float(r.water), 0.01)) if "rooms" in v.bilge else "", " крен ", snappedf(rad_to_deg(v.global_basis.y.angle_to(Vector3.UP)), 0.1))
	for m: Dictionary in s.mates.slice(0, 5):
		var q := s.person(m)
		print("      ", m.name, " ", m.role, " ", q.state if q else "-", " сыт ", snappedf(G.sky.time - float(m.fed), 0.01), " ", (q.brain as Mate).task if q and q.brain is Mate else "", " ", (q.brain as Mate).post.at if q and q.brain is Mate else "", " цель ", (q.brain as Mate)._goal.get("at", "") if q and q.brain is Mate else "", " вахта ", m.get("watch", false))


func _inside(t: Node, v: Vehicle, l: Dictionary, name: String, at: Vector3) -> void:
	var P := G.player
	var keys: Array = l.wide.keys()
	var z: float = (float(keys.min()) + float(keys.max())) * 0.125
	var from := Vector3(0.0, float(l.y) + 1.35, z + 5.0)
	var to := Vector3(0.0, float(l.y) + 0.7, z - 3.0)
	if at != Vector3.INF:
		from = at + Vector3(-signf(at.x) * 1.5, 1.45, 2.6)
		to = at + Vector3(0, 0.7, 0)
	P.set_physics_process(false)
	for i in 3:
		P.global_position = v.global_transform * from - Vector3(0, P._eye, 0)
		var d := (v.global_transform.basis * (to - from)).normalized()
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = asin(d.y)
		P.reset_physics_interpolation()
		await t.sec(0.2)
	await t.shot(name)


## Лагерь на берегу, судно на рейде: запас возят на шлюпках.
func _ferry(t: Node, Y: RefCounted, O: RefCounted, vil: Dictionary) -> void:
	var P := G.player
	# Берег с глубиной рядом: идём от моря к суше.
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 12, 0)
	await t.sec(3.0)
	var best := Vector3.INF
	for i in 48:
		var d := Vector3(cos(i * TAU / 48), 0, sin(i * TAU / 48))
		var r := 10.0
		var last := Vector3.INF
		while r < 700.0:
			var p := sea + d * r
			var wl := G.world.water_level(p.x, p.z)
			if wl > -900.0 and wl - G.world.height(p.x, p.z) > 3.2:
				last = p
			elif wl < -900.0:
				if last != Vector3.INF and last.distance_to(p) < 34.0 and (best == Vector3.INF or last.distance_to(sea) < best.distance_to(sea)):
					best = last
				break
			r += 3.0
	t.ok(best != Vector3.INF, "рейд у берега")
	P.global_position = best + Vector3(0, 9, 0)
	await t.sec(6.0)
	var v := Shipwright.spawn("brig", Transform3D(Basis.IDENTITY, best + Vector3(0, 0.4, 0)), 3)
	await t.sec(3.0)
	var s := G.folk.crew
	s.vessel = v
	s._vessel_at = v.global_position
	s.mates.clear()
	O._hire(s, vil, 10)
	Hold.stow(v, "plank", 90)
	Hold.stow(v, "rope", 8)
	await t.sec(3.0)
	print("    ", s.command("shore"))
	await Y._look(t, v.global_position + Vector3(0, 5, 0), Vector3(16, 9, 18), "be_f_ship")
	P.set_physics_process(false)
	Engine.time_scale = 4.0
	for i in 60:
		await t.sec(3.0)
		P.global_position = v.global_position + Vector3(0, 12, 0)
		G.sky.time = floorf(G.sky.time) + 0.45
		if s.boats.size() > 0 and s.boats.all(func(l: Lighter) -> bool: return l._step == "land"):
			break
	t.ok(s.boats.size() > 0 and s.boats.all(func(l: Lighter) -> bool: return l._step == "land"), "шлюпок у берега: %d, рейд %s" % [s.boats.size(), str(s.offshore())])
	s.store = {"stone": 60, "bread": 60, "log": 14, "fiber": 40}
	print("    ", s.command("aboard"))
	var seen := {}
	for i in 220:
		await t.sec(2.0)
		G.sky.time = floorf(G.sky.time) + 0.45
		for l in s.boats:
			if not seen.has(l._step) and not l.freight.is_empty():
				seen[l._step] = true
				Engine.time_scale = 1.0
				await Y._look(t, l.global_position + Vector3(0, 0.6, 0), Vector3(4, 3, 5), "be_f_" + l._step)
				P.set_physics_process(false)
				Engine.time_scale = 4.0
		P.global_position = v.global_position + Vector3(0, 12, 0)
		if i % 20 == 0:
			print("      запас ", s.store, " шлюпки ", s.boats.map(func(l: Lighter) -> String: return "%s %d кг" % [l._step, int(l.weight())]), " ", s.mates.map(func(m: Dictionary) -> String: return m.job))
		if not s.ashore and s.boats.is_empty():
			break
	Engine.time_scale = 1.0
	t.ok(Hold.count(v, "stone") >= 60 and Hold.count(v, "bread") >= 40, "в трюме камень %d, хлеб %d, бревно %d, волокно %d" % [Hold.count(v, "stone"), Hold.count(v, "bread"), Hold.count(v, "log"), Hold.count(v, "fiber")])
	t.ok(not s.ashore and s.boats.is_empty(), "все на борту")
