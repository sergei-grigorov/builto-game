extends RefCounted
## Ход малого судна под командой четырёх человек: ветер в борт, в корму и в лоб. Буквы: f - пена и след у борта, шторм, a - сидит на мели у берега, r - готовый шлюп, o - по заказу верфи, k - готовый кеч, s - игрок садится за вёсла, глядя в любую часть лодки.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.4
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "sro"
	var s: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 12, 24)
	await t.sec(5.0)
	if only.contains("s"):
		await _sit(s)
	if only.contains("b"):
		await _beach()
	if only.contains("a"):
		await _aground(s)
	if only.contains("f"):
		await _froth(s)
	for q: Array in [["r", "готовый шлюп", "sloop"], ["o", "заказной шлюп", "sloop"], ["k", "готовый кеч", "ketch"]]:
		if only.contains(q[0]):
			for w: Array in [["в борт", PI * 0.5], ["в корму", 0.0], ["в лоб", PI]]:
				await _go(q, w, s)


func _go(q: Array, w: Array, s: Vector3) -> void:
	var P := G.player
	P.global_position = s + Vector3(0, 12, 24)
	var d := Vehicle.wind_dir()
	var yaw := atan2(-d.x, -d.z) + float(w[1])
	var at := Transform3D(Basis(Vector3.UP, yaw), s + Vector3(0, -0.4, 0))
	var v: Vehicle = Whole.spawn(Draft.model(q[2]), at) if q[0] == "o" else Shipwright.spawn(q[2], at)
	await load("res://tests/run_ships.gd").ready(T, v)
	await T.sec(3.0)
	var c := G.folk.squad
	c.sea = true
	c.mates = []
	var home: Dictionary = G.folk.around(P.global_position, 2)[0]
	home.born = true
	for p: Build.Piece in v.rig.spars + v.rig.lines:
		if p.data.has("sail"):
			p.data.up = 0.0  # паруса ставит команда
	for i in 4:
		var m := {"village": home.id, "index": 400 + i, "name": "Матрос %d" % i, "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "tired": 0.0, "at": G.arr(P.global_position), "post": G.arr(P.global_position)}
		c.mates.append(m)
		c._bring(m)
		c.set_role(m, ["helm", "sail", "cook", "carp"][i], v)
	c.course = yaw
	print("    ", c.command("go") if c.has_method("command") else "")
	c.go = true
	c.canvas = 1.0
	v.moored = false
	var from := v.global_position
	# Секунды считаем по шагам физики: на занятой машине часы игры убегают вперёд, а судно проходит меньше.
	var tick := Engine.get_physics_frames()
	var t0 := Time.get_ticks_msec()
	var most := 0.0
	while Engine.get_physics_frames() - tick < 60 * Engine.physics_ticks_per_second and Time.get_ticks_msec() - t0 < 150000:
		await T.sec(0.5)
		G.sky.time = 3.42
		most = maxf(most, G.flat(v.linear_velocity).length())
		P.global_position = v.global_position + Vector3(0, 12, 16)
		if w[0] == "в лоб" and (Engine.get_physics_frames() - tick) % (4 * Engine.physics_ticks_per_second) < 32:
			var h := c.person(c.mates[0])
			var hb := h.brain as Mate if h else null
			print("        %d с: нос к курсу %.0f°, крутит %.2f, руль %.2f, ход %.2f вперёд %.2f, к цели %.0f м, галс %s ещё %.0f с, паруса %.1f, мель у носа %s, в обход %s, глубина %.1f, лоцман %s" % [(Engine.get_physics_frames() - tick) / Engine.physics_ticks_per_second, rad_to_deg(angle_difference(yaw, v.global_rotation.y)), v.angular_velocity.y, v._steer, G.flat(v.linear_velocity).length(), v.linear_velocity.dot(-v.global_basis.z), (v.global_position - from).dot(Vector3(-sin(yaw), 0, -cos(yaw))), hb._board if hb else 0.0, hb._board_t if hb else 0.0, v.rig.spars.map(func(p: Build.Piece) -> float: return float(p.data.get("up", 0.0))).max(), c.lee, "нет" if hb == null or hb._alt == INF else "%d°" % int(rad_to_deg(angle_difference(yaw, hb._alt))), Seaway.depth(v.global_position), v.pilot.stage if v.pilot else "-"])
	print("      шагов физики %d за %.0f с" % [Engine.get_physics_frames() - tick, (Time.get_ticks_msec() - t0) * 0.001])
	var fw := Vector3(-sin(yaw), 0, -cos(yaw))
	var way := (v.global_position - from).dot(fw)
	var tag := "%s, ветер %s" % [q[1], w[0]]
	print("      сила %s, паруса %s, масса %d, нос к курсу %.0f°, водит %s, вёсла %d, помощь людей %.2f" % [(v.global_basis.inverse() * (v.rig.force()[0] as Vector3)).snappedf(1.0), (v.rig.spars + v.rig.lines).filter(func(p: Build.Piece) -> bool: return p.data.has("sail")).map(func(p: Build.Piece) -> Array: return [p.item, snappedf(float(p.data.get("up", -1.0)), 0.1), snappedf(float(p.data.get("turn", 0.0)), 0.1), snappedf(Rig.area(p) if p.item != "line" else float(v.rig.jib(p).area), 0.1)]), int(v.mass), rad_to_deg(angle_difference(yaw, v.global_rotation.y)), v.driven, v.rows.filter(func(r: Rowing) -> bool: return r.active).size(), c.pace(v)])
	if w[0] == "в лоб":
		# С прямыми парусами против ветра почти не выбраться: кеч держится на месте, вперёд идут косые.
		var square := v.rig.spars.any(func(p: Build.Piece) -> bool: return p.fix == "yard" and p.data.has("sail"))
		T.ok(way > (-12.0 if square else 15.0), "%s: продвинулся %.0f м за минуту, до %.1f м/с" % [tag, way, most])
	else:
		T.ok(most >= 2.0 and way > 50.0, "%s: %.0f м за минуту, до %.1f м/с" % [tag, way, most])
	c.go = false
	for m: Dictionary in c.mates.duplicate():
		if c.person(m):
			c.person(m).queue_free()
			G.folk.people.erase(c.person(m))
	c.mates = []
	v.lost = true
	v.queue_free()
	await T.sec(0.5)


## Стоя в лодке, смотрят на дно, шпангоут, банку, планширь - везде есть «За вёсла».
func _sit(s: Vector3) -> void:
	var P := G.player
	for k: String in ["dinghy", "sloop"]:
		P.set_physics_process(false)
		P.global_position = s + Vector3(0, 8, 14)
		var v := Shipwright.spawn(k, Transform3D(Basis.IDENTITY, s + Vector3(0, -0.3, 0)))
		await load("res://tests/run_ships.gd").ready(T, v)
		await T.sec(4.0)
		v.moored = false
		for p: Build.Piece in v.rig.spars + v.rig.lines:
			if p.data.has("sail"):
				p.data.up = 0.0
		var got := 0
		var all := 0
		for look: Vector3 in [Vector3(0, 0.2, 0.1), Vector3(0.5, 0.3, -0.3), Vector3(0, 0.75, 0.0), Vector3(-0.6, 0.5, 0.5)]:
			P.set_physics_process(true)
			P.deck = v
			P.global_position = v.global_transform * (Mate.on_deck(v, Vector3(0.0, 0, 1.0)) + Vector3(0, 0.15, 0))
			await T.sec(0.8)
			await T.aim(v.global_transform * look)
			all += 1
			got += int(T.names().contains("За вёсла"))
		T.ok(got >= 3, "%s: «За вёсла» предлагают в %d взглядах из %d: %s" % [k, got, all, T.names()])
		T.ok(await T.do("За вёсла") and v.at_oars(), "%s: сел за вёсла сам" % k)
		var from := v.global_position
		P.energy = 100.0
		for i in 100:
			P.stick = Vector2(0, -1)
			await T.sec(0.1)
		P.stick = Vector2.ZERO
		T.ok(G.flat(v.global_position - from).length() > 5.0, "%s: прогрёб %.1f м за 10 с" % [k, G.flat(v.global_position - from).length()])
		T.ok(await T.do("Встать") and P.vehicle == null, "%s: встал" % k)
		v.lost = true
		v.queue_free()
		await T.sec(0.5)


## Судно скатили с берега, как после стройки, и сразу «полный вперёд»: должно отойти, а не скрести дно.
func _beach() -> void:
	var P := G.player
	var home: Dictionary = {}
	for q: Dictionary in G.folk.around(P.global_position, 6):
		if home.is_empty() and G.folk._shore(q):
			home = q
	var w := Squad.bank_of((G.folk._shore_xf(home) as Transform3D).origin, 40.0)
	var dry := w
	for i in 32:
		var p := w + Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0)) * 7.0
		if G.world.water_level(p.x, p.z) < -900.0 and G.world.height(p.x, p.z) > dry.y - 0.2:
			dry = Vector3(p.x, G.world.height(p.x, p.z), p.z)
	P.global_position = dry + Vector3(0, 12, 14)
	await T.sec(6.0)
	var out := ((w - dry) * Vector3(1, 0, 1)).normalized()
	for turn: float in [0.0, PI]:
		var v := Whole.spawn(Draft.model("sloop"), Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z) + turn), dry + Vector3(0, 0.8, 0)))
		v.freeze = true
		await load("res://tests/run_ships.gd").ready(T, v)
		v.go_water(true)
		T.ok(v.hauling, "судно пошло к воде")
		# Толкает игрок, плечом у борта: без рук лодка осталась бы лежать на берегу.
		await T.till(func() -> bool:
			P.global_position = v.global_transform * Vector3(v._wide * 0.5 + 0.8, 0.5, 0.0)
			return not v.hauling, 120.0)
		await T.sec(2.0)
		var c := v.global_position
		var deep := G.world.water_level(c.x, c.z) - G.world.top(c.x, c.z)
		print("      спущен: %s, глубина %.1f, осадка %.1f, масса %d, якорь %s, заморожен %s, парусов %d" % ["носом" if turn == 0.0 else "кормой", deep, v.draft(), int(v.mass), v.moored, v.freeze, (v.rig.spars + v.rig.lines).filter(func(p: Build.Piece) -> bool: return p.data.has("sail")).size()])
		var near := 99.0
		for i in 24:
			for r in range(1, 20):
				var q := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
				if not v.deep_at(q, v.draft()):
					near = minf(near, r)
		T.ok(near > 12.0, "спущен %s: до мели %.0f м" % ["носом" if turn == 0.0 else "кормой", near])
		var s := _man(v, home)
		var tick := Engine.get_physics_frames()
		var t0 := Time.get_ticks_msec()
		var far := 0.0
		while Engine.get_physics_frames() - tick < 60 * Engine.physics_ticks_per_second and Time.get_ticks_msec() - t0 < 150000:
			await T.sec(0.5)
			G.sky.time = 3.42
			P.global_position = v.global_position + Vector3(0, 12, 14)
			far = maxf(far, G.flat(v.global_position - c).length())
		T.ok(far > 25.0, "спущен %s: отошёл на %.0f м за минуту" % ["носом" if turn == 0.0 else "кормой", far])
		s.go = false
		for m: Dictionary in s.mates.duplicate():
			if s.person(m):
				s.person(m).queue_free()
				G.folk.people.erase(s.person(m))
		s.mates = []
		v.lost = true
		v.queue_free()
		await T.sec(0.5)


## Команда из четырёх человек на борту и приказ идти, куда смотрит нос.
func _man(v: Vehicle, home: Dictionary) -> Squad:
	var s := G.folk.squad
	s.sea = true
	s.mates = []
	home.born = true
	for i in 4:
		var m := {"village": home.id, "index": 400 + i, "name": "Матрос %d" % i, "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "tired": 0.0, "at": G.arr(v.global_position), "post": G.arr(v.global_position)}
		s.mates.append(m)
		s._bring(m)
		s.set_role(m, ["helm", "sail", "cook", "carp"][i], v)
	s.course = v.global_rotation.y
	s.go = true
	s.canvas = 1.0
	v.moored = false
	return s


## Судно вынесло на отмель у самого берега: люди стаскивают его шестами и плечом, хоть лодку, хоть кеч, и уходят на глубину.
func _aground(sea: Vector3) -> void:
	var P := G.player
	var home: Dictionary = G.folk.around(sea, 2)[0]
	for q: Array in [["boat7", 0.12, 0.30], ["sloop", 0.40, 0.60], ["ketch", 0.90, 1.15]]:
		var k: String = q[0]
		var at := Vector3.INF
		var most := 0.0
		for i in 48:
			var d := Vector3(cos(i * TAU / 48.0), 0, sin(i * TAU / 48.0))
			for r in range(8, 400, 2):
				var p := sea + d * r
				if G.world.water_level(p.x, p.z) < -900.0:
					break
				var e := G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z)
				if e < float(q[2]) and e > float(q[1]):
					if at == Vector3.INF or r < most:
						at = p
						most = r
					break
		if at == Vector3.INF:
			T.ok(false, "%s: отмель нашлась" % k)
			return
		P.global_position = at + Vector3(0, 12, 14)
		await T.sec(6.0)
		var out := (sea - at).normalized()
		var tf := Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z) + PI * 0.5), at + Vector3(0, 0.6, 0))
		var v: Vehicle = Whole.spawn(Kinds.order(k), tf) if k == "boat7" else Shipwright.spawn(k, tf)
		await load("res://tests/run_ships.gd").ready(T, v)
		await T.sec(3.0)
		var c := v.global_position
		var s := _man(v, home)
		var tick := Engine.get_physics_frames()
		var far := 0.0
		var flips := 0
		var was := false
		while Engine.get_physics_frames() - tick < 150 * Engine.physics_ticks_per_second:
			await T.sec(0.5)
			P.global_position = v.global_position + Vector3(0, 12, 14)
			far = maxf(far, G.flat(v.global_position - c).length())
			flips += int(v.stuck != was)
			was = v.stuck
		var deep := Pilot.depth(v.global_position)
		T.ok(far > 12.0 and deep > v.draft() + 0.2, "%s: сошёл с мели (%.1f м при осадке %.1f), отошёл на %.0f м, теперь глубина %.1f" % [k, Pilot.depth(c), v.draft(), far, deep])
		T.ok(flips < 4, "%s: на мель и с мели переходил раз: %d" % [k, flips])
		s.go = false
		for m: Dictionary in s.mates.duplicate():
			if s.person(m):
				s.person(m).queue_free()
				G.folk.people.erase(s.person(m))
		s.mates = []
		v.lost = true
		v.queue_free()
		await T.sec(0.5)


## Судно видно в воде: обвод по ватерлинии снят, ход замерен, листы воды под ним и за кормой красятся с пеной. В шторм небо темнеет.
func _froth(sea: Vector3) -> void:
	var P := G.player
	P.global_position = sea + Vector3(0, 9, 40)
	await T.sec(4.0)
	for k: String in ["sloop", "ketch"]:
		var v := Shipwright.spawn(k, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
		await load("res://tests/run_ships.gd").ready(T, v)
		v.moored = false
		for i in 300:
			await T.get_tree().physics_frame
			v.sleeping = false
			v.apply_central_force(-v.global_basis.z * v.mass * clampf(2.5 - v.linear_velocity.dot(-v.global_basis.z), 0.0, 2.0) * 2.0)
		var q: Dictionary = Froth._all.get(v.get_instance_id(), {})
		T.ok(not q.is_empty() and float(q.wide) > v._wide * 0.25 and float(q.wide) < v._wide * 0.6 and float(q.bow) + float(q.back) > v._len * 0.5, "%s: обвод у воды: до носа %.1f, до кормы %.1f, полуширина %.1f из %.1f" % [k, q.get("bow", 0.0), q.get("back", 0.0), q.get("wide", 0.0), v._wide * 0.5])
		T.ok(float(q.get("v", 0.0)) > 0.8, "%s: ход для следа %.1f м/с, на деле %.1f" % [k, q.get("v", 0.0), G.flat(v.linear_velocity).length()])
		var c := v.global_position - v.global_basis.z * -v._len * 0.8
		var kinds := [G.water._spared.get(Vector3i(16, floori(v.global_position.x / 16.0), floori(v.global_position.z / 16.0)), 0), G.water._spared.get(Vector3i(16, floori(c.x / 16.0), floori(c.z / 16.0)), 0)]
		T.ok(kinds.min() >= 2, "%s: вода под судном и за кормой с пеной: %s" % [k, kinds])
		v.lost = true
		v.queue_free()
		await T.sec(0.5)
	G.sky.set_weather("storm", 9.0)
	G.sky.rain = 1.0
	await T.till(func() -> bool: return G.sky.gale > 0.9, 40.0)
	T.ok(G.sky.gale > 0.9, "в шторм небо и море темнеют: %.2f" % G.sky.gale)
	G.sky.set_weather("clear", 9.0)
