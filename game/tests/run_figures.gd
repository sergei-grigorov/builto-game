extends RefCounted
## Лёгкие люди: p - сетки, краски и позы те же, что у настоящих; d - палуба большого судна: сколько записано, столько и людей, под палубой
## никого не рисуют, подошёл - настоящий на том же месте; h - невидимый матрос доходит так же быстро, как видимый;
## l - большой отряд на суше: лагерь и марш; m - цена 60, 120 и 180 человек.

var T: Node
var s: Squad
var v: Vehicle
var D: Deckhands


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	G.sky.wind = 0.2
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pdhlm"
	for c: String in only:
		await call("_" + c)


func _p() -> void:
	for b: String in ["man0", "man1", "man2", "woman0", "woman1", "sailor", "captain", "guard", "smith"]:
		var full := Figures.body_mesh(b).surface_get_array_index_len(0) / 3
		var low := Figures.body_mesh(b, true).surface_get_array_index_len(0) / 3
		var ha := Figures.body_mesh(b).get_aabb()
		var la := Figures.body_mesh(b, true).get_aabb()
		T.ok(low < full * 0.6 and low > 60 and absf(ha.size.y - la.size.y) < 0.15, "%s: граней %d, вдали %d, рост %.2f и %.2f" % [b, full, low, ha.size.y, la.size.y])
	var c := Color("c94f3a")
	T.ok(Figures.dye(c) == Figures.dye(c) and Figures._dyes.get_pixel(Figures.dye(c), 0).is_equal_approx(c), "краска в палитре точная и одна")
	# Поза из картинки ставит кости туда же, куда их ставит настоящее тело.
	var img := Figures.poses().get_image()
	var sk := Limbs.new()
	G.folk.add_child(sk)
	sk.setup("man0", G.meta.rig, G.meta.parent, "person")
	var worst := 0.0
	for n: String in ["sit", "haul", "walk", "yard"]:
		var row := Figures.POSES.find(n) * Figures.FRAMES + 5
		var pose := Figures.pose(n, 5.0 / Figures.FRAMES)
		sk.reset_bone_poses()
		sk.shift("hips", pose.get("shift", Vector3.ZERO), 1.0)
		for b: String in G.meta.rig:
			sk.pose(b, pose.get(b, Vector3.ZERO), 1.0)
		for b in G.meta.rig.size():
			var p: Vector3 = sk.joints[b] + Vector3(0.1, -0.2, 0.05)
			var want: Vector3 = sk.get_bone_global_pose(b) * (p - sk.joints[b])
			var got := Vector3.ZERO
			for r in 3:
				var x := img.get_pixel(b * 3 + r, row)
				got[r] = x.r * p.x + x.g * p.y + x.b * p.z + x.a
			worst = maxf(worst, got.distance_to(want))
	sk.queue_free()
	T.ok(worst < 0.002, "поза фигурки и настоящего одна: расходятся на %.4f м" % worst)


func _board(kind: String, men: int) -> void:
	D = G.folk.deckhands
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var sea: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 14, 30)
	G.sky.time = floorf(G.sky.time) + 0.42
	await T.sec(4.0)
	if is_instance_valid(v):
		v.lost = true
		v.queue_free()
		await T.sec(1.0)
	v = Shipwright.spawn(kind, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
	await T.sec(5.0)
	v.freeze = true
	s = G.folk.crew
	s.mates.clear()
	s.rest.clear()
	s.sea = true
	s.vessel = v
	s.ashore = false
	var home: Dictionary = G.folk.around(P.global_position, 8)[0]
	for i in men:
		var m := Complement.sailor(home, s)
		if i < 5:
			m.role = ["helm", "cook", "carp", "look", "guard"][i]
			s.mates.append(m)
		else:
			s.rest.append(m)
	s.ranks.share()
	for id: String in ["bread", "stew"]:
		Hold.stow(v, id, 200)


func _ours() -> Deckhands.Crewed:
	for c in D.ships:
		if c.s == s:
			return c
	return null


func _eye(at: Vector3, to: Vector3) -> void:
	var P := G.player
	var a := v.global_transform * at
	var b := v.global_transform * to
	P.global_position = a - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := b - a
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))


func _together(c: Deckhands.Crewed) -> int:
	var n := 0
	for i in c.hands.size():
		for j in i:
			n += int(c.hands[i].way.is_empty() and c.hands[j].way.is_empty() and c.hands[i].at.distance_to(c.hands[j].at) < 0.4)
	return n


func _d() -> void:
	await _board("galleon", 100)
	var top := 0.0
	for l: Dictionary in Berth.levels(v):
		top = maxf(top, float(l.y))
	_eye(Vector3(v._wide * 0.5 + 16.0, top + 3.0, 10.0), Vector3(0, top - 2.0, 0))
	await T.till(func() -> bool: return _ours() != null and _ours().look.is_empty() and _ours().hands.all(func(h: Deckhands.Hand) -> bool: return h.duty != ""), 60.0)
	await T.sec(2.0)
	var c := _ours()
	var all := s.heads()
	T.ok(c != null and c.hands.size() == s.rest.size() and all == 100, "записано %d рядовых, фигурок %d, всего людей %d" % [s.rest.size(), c.hands.size(), all])
	var placed := c.hands.filter(func(h: Deckhands.Hand) -> bool: return h.duty != "")
	T.ok(placed.size() == c.hands.size(), "место нашлось всем: %d" % placed.size())
	var lost := c.hands.filter(func(h: Deckhands.Hand) -> bool: return h.duty != "yard" and (absf(h.at.x) > v._wide * 0.5 or absf(h.at.z) > v._len * 0.5 + 0.5))
	T.ok(lost.is_empty(), "все в пределах судна: за бортом %d" % lost.size())
	T.ok(_together(c) == 0, "друг в друге не стоят: пар %d" % _together(c))
	var low := c.hands.filter(func(h: Deckhands.Hand) -> bool: return not h.out)
	T.ok(not low.is_empty() and low.all(func(h: Deckhands.Hand) -> bool: return not h.shown or D.sees(c, h.at, false, c.v.global_transform.affine_inverse() * G.player.camera.global_position, -1)), "под палубой %d, из них рисуют %d" % [low.size(), low.filter(func(h: Deckhands.Hand) -> bool: return h.shown).size()])
	T.ok(c.hands.filter(func(h: Deckhands.Hand) -> bool: return h.out).all(func(h: Deckhands.Hand) -> bool: return h.shown), "на открытой палубе видны все")
	await T.shot("sf_out")
	# Спустился на палубу, где народ: он там уже есть, и ближние стали настоящими.
	var one: Deckhands.Hand = null
	for h in c.hands:
		if h.duty != "yard" and h.way.is_empty() and h.out:
			one = h
	var name: String = one.m.name
	var at := one.at
	var pose := one.pose
	one.til = c.clock + 60.0
	_eye(at + Vector3(0.9, 1.65, 0.9), at + Vector3(0, 1.0, 0))
	await T.till(func() -> bool: return s.person(one.m) != null, 6.0)
	var q := s.person(one.m)
	T.ok(q != null and q.pname == name and s.mates.any(func(m: Dictionary) -> bool: return is_same(m, one.m)), "подошёл к нему - настоящий %s" % name)
	if q:
		await T.sec(0.3)
		var b := q.brain as Mate
		T.ok((b.post.at as Vector3).distance_to(at) < 0.6, "на том же месте: сдвиг %.2f м" % (b.post.at as Vector3).distance_to(at))
		T.ok(Deckhands._pose_of(q) == pose, "за тем же делом: %s и %s" % [pose, Deckhands._pose_of(q)])
		T.ok(q._sk.mi.get_instance_shader_parameter("shirt") == Color(Person.UNIFORM.sailor[0]), "в том же наряде")
	T.ok(s.heads() == all and c.hands.size() == s.rest.size(), "людей столько же: %d" % s.heads())
	await T.sec(4.0)
	var near: Array = c.hands.filter(func(h: Deckhands.Hand) -> bool: return h.duty != "yard" and h.at.distance_to(c.v.global_transform.affine_inverse() * G.player.global_position) < 3.0)
	T.ok(near.is_empty(), "в пределах руки только настоящие, фигурок %d" % near.size())
	T.ok(s.mates.size() <= Complement.LIVE and s.heads() == all, "настоящих %d, всего %d" % [s.mates.size(), s.heads()])
	await T.shot("sf_deck")
	# Нижняя палуба: внутри видны свои, а верхние - нет.
	var deck := -1
	for i in c.lv.size():
		if (c.free[i] as Array).size() > 12 and not D._open(c, c.free[i][0]):
			deck = i
	if deck >= 0:
		var here: Vector3 = c.free[deck][c.free[deck].size() / 2]
		var men := func() -> int:
			var n := 0
			for h in c.hands:
				n += int(D._deck(c, h.at.y) == deck and h.shown)
			for m: Dictionary in s.mates:
				var p := s.person(m)
				n += int(p != null and p.visible and D._deck(c, (p.brain as Mate).post.at.y) == deck)
			return n
		_eye(here + Vector3(0, 1.6, 0), here + Vector3(0, 1.4, -6))
		await T.sec(0.4)
		T.ok(men.call() > 0, "спустился - люди уже там: %d" % men.call())
		await T.sec(3.0)
		await T.shot("sf_low")
	# Отошёл: лишние снова рядовые, счёт тот же.
	_eye(Vector3(v._wide * 0.5 + 40.0, top + 6.0, 10.0), Vector3(0, top, 0))
	await T.sec(3.0)
	T.ok(s.heads() == all and c.hands.size() == s.rest.size(), "отошёл: всего %d, фигурок %d" % [s.heads(), c.hands.size()])
	var dead: Dictionary = s.rest[7]
	s.ranks.fell(dead)
	await T.sec(0.6)
	T.ok(s.heads() == all - 1 and c.hands.size() == s.rest.size() and not c.hands.any(func(h: Deckhands.Hand) -> bool: return is_same(h.m, dead)), "погиб - выбыл из обоих: %d" % s.heads())
	# Аврал: к пушкам встают и рядовые, а паруса поднимают с рей.
	s.alert = "guns"
	await T.sec(20.0)
	var gun := c.hands.filter(func(h: Deckhands.Hand) -> bool: return h.duty == "gun").size()
	T.ok(gun > 20, "по тревоге у пушек %d" % gun)
	await T.shot("sf_guns")
	s.alert = ""
	G.sky.time = floorf(G.sky.time) + 0.98
	await T.sec(25.0)
	var bed := c.hands.filter(func(h: Deckhands.Hand) -> bool: return h.duty == "bunk").size()
	T.ok(bed > c.hands.size() / 2, "ночью спят %d из %d" % [bed, c.hands.size()])
	T.ok(_together(c) == 0, "и ночью не друг в друге: пар %d" % _together(c))
	await T.shot("sf_night")
	var keep := s.save()
	var again := Squad.new(true)
	again.restore(keep)
	T.ok(again.heads() == s.heads(), "после записи столько же: %d" % again.heads())


## Один и тот же путь по судну: на глазах и невидимкой.
func _h() -> void:
	await _board("galleon", 6)
	await T.sec(3.0)
	var m: Dictionary = s.mates[4]
	var secs := []
	for hid: bool in [false, true]:
		var q := s.person(m)
		if q == null:
			T.ok(false, "матрос не вышел на палубу")
			return
		D.clear()
		D._t = 1e9
		q.veil(hid)
		var b := q.brain as Mate
		var l: Dictionary = Berth.levels(v)[-2]
		b.post = {"at": Vector3(0.5, float(l.y) + 0.02, -v._len * 0.3), "yaw": 0.0}
		b._goal = {}
		b.keep = {"at": Vector3(-0.5, float(l.y) + 0.02, v._len * 0.3), "yaw": 0.0, "pose": "idle", "duty": "watch", "til": G.sky.time + 1.0}
		var to: Vector3 = b.keep.at
		var t0 := Engine.get_physics_frames()
		await T.till(func() -> bool: return (b.post.at as Vector3).distance_to(to) < 0.05, 60.0)
		secs.append(float(Engine.get_physics_frames() - t0) / Engine.physics_ticks_per_second)
		b.keep = {}
	D._t = 0.0
	T.ok(absf(secs[0] - secs[1]) < 0.6, "дорога по судну: на глазах %.1f с, невидимкой %.1f с" % secs)


func _spent() -> float:
	var us := Time.get_ticks_usec()
	for i in 120:
		G.folk.column.tick(1.0 / 60.0)
	return (Time.get_ticks_usec() - us) * 0.001 / 120.0


func _l() -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(T)
	var L := G.folk.column
	var home: Dictionary = G.folk.around(o, 8)[0]
	G.sky.time = floorf(G.sky.time) + 0.40
	for men: int in [60, 120]:
		await T.stand(o + Vector3(6, 0.4, 0))
		s = G.folk.squad
		s.mates.clear()
		s.rest.clear()
		s.depot = o
		s.store = {"bread": 900}
		for i in men:
			var m := Complement.sailor(home, s)
			m.job = "own"
			m.role = ""
			m.at = G.arr(o)
			(s.mates if i < 8 else s.rest).append(m)
		await T.sec(30.0)
		var c: Column.Party = L.parties[0] if not L.parties.is_empty() else null
		T.ok(c != null and c.men.size() == s.rest.size() and s.heads() == men, "лагерь: записано %d, фигурок %d, настоящих %d" % [s.heads(), c.men.size() if c else -1, s.mates.size()])
		if c == null:
			return
		var set_ := c.men.filter(func(h: Column.Man) -> bool: return h.seat).size()
		T.ok(set_ == c.men.size(), "в лагере место есть всем: %d" % set_)
		var wet := c.men.filter(func(h: Column.Man) -> bool: return absf(h.at.y - G.world.top(h.at.x, h.at.z)) > 0.5).size()
		T.ok(wet == 0, "стоят на земле: в воздухе %d" % wet)
		await T.sec(4.0)
		var ms := _spent()
		var cost := c.host.cost()
		print("    людей %d в лагере: видно %d, вызовов %d, треугольников %d, тик %.3f мс" % [men, c.host.shown, cost.x, cost.y, ms])
		await T.shot("sf_camp%d" % men)
		# Марш: идём шестьдесят метров, колонна тянется следом.
		for m: Dictionary in s.mates + s.rest:
			m.job = "follow"
		var P := G.player
		P.set_physics_process(false)
		var last := {}
		var leap := 0.0
		for k in 130:
			var p: Vector3 = T.ground(o.x + 6 + k * 0.5, o.z)
			P.global_position = p + Vector3(0, 0.1, 0)
			P.velocity = Vector3(3, 0, 0)
			await T.sec(0.17)
			for h in c.men:
				if last.has(h) and h.shown:
					leap = maxf(leap, (last[h] as Vector3).distance_to(h.at))
				last[h] = h.at
		P.velocity = Vector3.ZERO
		ms = _spent()
		cost = c.host.cost()
		print("    людей %d на марше: видно %d, вызовов %d, треугольников %d, тик %.3f мс" % [men, c.host.shown, cost.x, cost.y, ms])
		await T.sec(12.0)
		var near := c.men.filter(func(h: Column.Man) -> bool: return h.at.distance_to(P.global_position) < 130.0).size()
		T.ok(near == c.men.size() and s.heads() == men, "колонна дошла: рядом %d из %d, всего людей %d" % [near, c.men.size(), s.heads()])
		T.ok(leap < 4.0, "никто не прыгнул: самый длинный шаг за миг %.1f м" % leap)
		await T.shot("sf_march%d" % men)
		P.set_physics_process(true)
	s.mates.clear()
	s.rest.clear()
	s.depot = Vector3.INF


## Цена палубы: тик толпы, вызовы, треугольники. До - те же люди настоящими.
func _m() -> void:
	for men: int in [60, 120, 180]:
		await _board("indiaman", men)
		_eye(Vector3(v._wide * 0.5 + 10.0, 14.0, 12.0), Vector3(0, 7.0, 0))
		await T.till(func() -> bool: return _ours() != null and _ours().look.is_empty() and _ours().hands.all(func(h: Deckhands.Hand) -> bool: return h.duty != ""), 60.0)
		await T.sec(3.0)
		var c := _ours()
		var us := Time.get_ticks_usec()
		for i in 120:
			D.tick(1.0 / 60.0)
		var ms := (Time.get_ticks_usec() - us) * 0.001 / 120.0
		var top := 0.0
		for i in 30:
			c.t = 0.0
			us = Time.get_ticks_usec()
			D.tick(0.001)
			top = maxf(top, (Time.get_ticks_usec() - us) * 0.001)
		var cost := c.host.cost()
		print("    людей %d: рядовых %d, видно %d, вызовов %d, треугольников %d, тик в среднем %.3f мс, самый долгий %.3f мс" % [s.heads(), c.hands.size(), c.host.shown, cost.x, cost.y, ms, top])
		T.ok(cost.x < 12 and ms < 1.0, "%d человек: вызовов %d, тик %.3f мс" % [men, cost.x, ms])
		await T.shot("sf_m%d" % men)
