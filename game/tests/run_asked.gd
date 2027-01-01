extends RefCounted
## По словам Сергея 30.12: чего нельзя было сделать в игре. Буквы: h - в шалаш отряда заползают и выползают, a - дерево с зарубкой у стройки
## остаётся под топором, f - яблоки рвут, глядя в крону, g - деревня уносит дрова к огню, а брёвна и от дальнего дома, t - отряд прибирает
## брошенное у лагеря, p - судят один раз за всё, и верёвка не висит над тем, кого развязали, b - отряд садится в шлюпку, гребёт с игроком
## и сам, куда велено, лишние едут на плоту следом, r - запас носят в шлюпку и обратно, v - шлюпку
## с глубины подводят к берегу на вёслах, под большой груз строят вторую и ведут следом, а судно на рейде грузят шлюпкой, w - доска, что стояла у борта, не висит после спуска,
## u - приказы отряду разложены по вкладкам и влезают без прокрутки, s - борт, обшитый игроком, отряд не перешивает, а красит, после
## спуска на берегу не остаётся ни одной доски судна, а углы борта не торчат сквозь транец.
func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var P := G.player
	P.spared = true
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.45
	await t.till(func() -> bool: return P._landing == 0.0, 20.0)  # пока не встал на ноги, его держат у начала пути
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "hafgtpbrvwus"
	if only.contains("h"):
		await _hut(t, P)
	if only.contains("a"):
		await _axe(t, P)
	if only.contains("f"):
		await _fruit(t, P)
	if only.contains("g"):
		await _gifts(t, P)
	if only.contains("t"):
		await _tidy(t, P)
	if only.contains("p"):
		await _prisoner(t, P)
	if only.contains("b"):
		await _boat(t, P)
	if only.contains("r"):
		await _cargo(t, P)
	if only.contains("v"):
		await _afloat(t, P)
	if only.contains("w"):
		await _leaning(t, P)
	if only.contains("u"):
		await _tabs(t, P)
	if only.contains("s"):
		await _planked(t, P)


## Ровное открытое место рядом.
func _flat(t: Node, P: Player, r := 7.0) -> Vector3:
	for i in 400:
		var a := i * 2.4
		var q: Vector3 = P.global_position + Vector3(cos(a), 0, sin(a)) * (8.0 + i * 0.6)
		var y := G.world.top(q.x, q.z)
		var ok := G.world.water_level(q.x, q.z) < -900.0
		for k in 8:
			var e := q + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * r * 0.5
			ok = ok and absf(G.world.top(e.x, e.z) - y) < 0.35 and G.world.water_level(e.x, e.z) < -900.0
		if ok and G.build.structure.near(q, r + 2.0).is_empty():
			return Vector3(q.x, y, q.z)
	return t.ground(P.global_position.x, P.global_position.z)


func _hut(t: Node, P: Player) -> void:
	var c := _flat(t, P)
	await t.put(c + Vector3(0, 0.5, 5.0))
	await t.sec(1.0)
	var b := Transform3D(Basis.IDENTITY, c)
	for e: Array in Tents.hut(b, 2, {"nail": true, "tent": 1}):
		G.build.add(e[0], e[1], e[2], (e[3] as Dictionary).duplicate(), true)
	await t.sec(2.0)
	for side: float in [1.0, -1.0]:
		# Вход с торца, ползком.
		await t.put(c + Vector3(side * 2.6, 0.4, 0.0))
		await t.sec(0.6)
		P.want_crouch = side < 0.0  # справа он просто идёт во вход и пригибается сам
		P.yaw = PI * 0.5 * side
		P.stick = Vector2(0, -1)
		await t.till(func() -> bool: return absf(P.global_position.x - c.x) < 0.3, 5.0)
		P.stick = Vector2.ZERO
		await t.sec(0.4)
		var in_ := P.global_position - c
		t.ok(absf(in_.x) < 0.9 and absf(in_.z) < 0.6, "%s: заполз в шалаш, место %s" % ["справа" if side > 0.0 else "слева", in_.snappedf(0.01)])
		P.want_crouch = false
		await t.sec(0.5)
		P.yaw = -PI * 0.5 * side
		P.stick = Vector2(0, -1)
		await t.sec(4.0)
		P.stick = Vector2.ZERO
		await t.sec(0.8)
		var out := P.global_position - c
		t.ok(absf(out.x) > 1.6, "и выполз сам, без кнопки «сесть»: %s, приседает %.1f" % [out.snappedf(0.01), P._crouch])
	# Проснулся внутри: встать и выйти в любую сторону.
	for z: float in [-0.35, 0.35]:
		await t.put(c + Vector3(3.0, 0.4, 0.0))
		P.settle("lie", c + Vector3(0.0, 0.2, z))
		await t.sec(1.0)
		P.stand_up()
		P.yaw = PI * 0.5
		P.stick = Vector2(0, -1)
		await t.sec(5.0)
		P.stick = Vector2.ZERO
		await t.sec(0.6)
		var o := P.global_position - c
		t.ok(absf(o.x) > 1.6, "проснулся на лежанке %+.2f и выполз: %s" % [z, o.snappedf(0.01)])


func _tree(P: Player, kind: String, near := 200.0) -> Dictionary:
	var best := {}
	var bd := near
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t == "tree" and (kind == "" and float(d.r) > 0.15 or d.m == kind) and (it.p as Vector3).distance_to(P.global_position) < bd:
				bd = (it.p as Vector3).distance_to(P.global_position)
				best = it
	return best


func _axe(t: Node, P: Player) -> void:
	var it := _tree(P, "")
	t.ok(not it.is_empty(), "дерево рядом: %s" % FloraDefs.LIST[it.k].n)
	var p: Vector3 = it.p
	P.bag.slots[P.bag.sel] = {"id": "axe_stone", "n": 1}
	P.bag.touch()
	await t.put(t.ground(p.x + 1.5, p.z) + Vector3(0, 0.4, 0))
	await t.sec(1.5)
	await t.sec(0.3)
	await t.aim(p + Vector3(0, 0.95, 0))
	t.ok(t.has_act("Рубить") >= 0, "топор берёт дерево: %s" % t.names())
	for i in 2:
		await t.do("Рубить")
		if i == 0:
			# Пол дома под самой кроной: клетка соберётся заново уже с ним.
			G.build.add("plank", Transform3D(Basis.IDENTITY, t.ground(p.x - 1.0, p.z) + Vector3(0, 0.15, 0)), Vector3(2.6, 0.1, 2.6), {"nail": true}, true)
			G.flora.rebuild_at(p)
		await t.sec(2.0)
		await t.aim(p + Vector3(0, 0.95, 0))
	t.ok(t.has_act("Рубить") >= 0 and G.flora.chops.has(it.id), "рядом постелили пол, а после двух ударов дерево всё ещё под топором: %s" % t.names())


func _fruit(t: Node, P: Player) -> void:
	var here := _flat(t, P)
	P.bag.slots[P.bag.sel] = {}
	for s: int in [0, 1]:
		G.sky.time = float(G.sky.SEASON_DAYS * s) + 1.45
		G.flora.planted["asked%d" % s] = {"k": FloraDefs.TREE_KIND["apple"], "p": here + Vector3(s * 7.0, 0, 0), "day": G.sky.time - 30.0}
		var at := here + Vector3(s * 7.0, 0, 0)
		at.y = G.world.top(at.x, at.z)
		G.flora.planted["asked%d" % s].p = at
		await t.put(at + Vector3(0, 0.4, 2.2))
		await t.sec(1.0)
		G.flora.rebuild_at(at)
		await t.sec(2.0)
		await t.aim(at + Vector3(0, 2.2, 0.6))
		var can: bool = t.has_act("Сорвать") >= 0
		t.ok(can == (s == 1), "%s, взгляд в крону: %s" % ["весной ещё не поспели" if s == 0 else "летом рвут", t.names()])
		await t.shot("asked_apple%d" % s)
		if can:
			var had := int(P.bag.count("apple"))
			await t.do("Сорвать")
			await t.sec(1.5)
			t.ok(int(P.bag.count("apple")) > had, "яблоки в рюкзаке: %d" % int(P.bag.count("apple")))
			await t.aim(at + Vector3(0, 2.2, 0.6))
			t.ok(t.has_act("Сорвать") < 0, "второй раз сразу не рвут")
			await t.shot("asked_apple2")


func _gifts(t: Node, P: Player) -> void:
	G.sky.time = floorf(G.sky.time) + 0.40
	var v: Dictionary = load("res://tests/run_towns.gd").alive(8, func(q: Dictionary) -> bool: return q.style != "tent")
	await t.stand(t.ground(v.p.x - 10, v.p.z - 6) + Vector3(0, 0.6, 0))
	await t.till(func() -> bool: return v.get("crew") != null and G.folk.people.filter(func(q: Person) -> bool: return q.village == v).size() > 3, 40.0)
	# Самый дальний от огня дом.
	var far := Vector3.INF
	for q: Array in v.plots + (v.get("lots", []) as Array):
		var p := Vector3(float(q[0]), 0, float(q[2]))
		if far == Vector3.INF or G.flat(p - v.fire).length() > G.flat(far - v.fire).length():
			far = p
	print("    ", v.name, ", домов ", v.plots.size(), " и ", (v.get("lots", []) as Array).size(), ", до дальнего ", snappedf(G.flat(far - v.fire).length(), 1.0), " м")
	var by := far + ((v.fire as Vector3) - far).normalized() * -9.0
	for q: Array in [["firewood", (v.fire as Vector3) + Vector3(6, 0, 5), 5], ["log", by, 2]]:
		for i in int(q[2]):
			var p: Vector3 = t.ground(q[1].x + i * 0.5, q[1].z) + Vector3(0, 0.3, 0)
			G.loose.spawn({"id": q[0], "n": 1}, Transform3D(Basis.IDENTITY, p), Vector3.ZERO)
	var hearth: Fire = null
	for f in G.fires.list:
		if f.global_position.distance_to(v.fire) < 2.5:
			hearth = f
	hearth.fuel = minf(hearth.fuel, 500.0)
	var had := hearth.fuel
	var most := [had]
	var rep := float(v.rep) + float(v.get("thank", 0.0))
	var left := func(id: String) -> int: return G.loose.get_children().filter(func(n: Node) -> bool: return n is LooseItem and not n.is_queued_for_deletion() and (n as LooseItem).st.id == id).size()
	for id: String in ["firewood", "log"]:
		var ok: bool = await t.till(func() -> bool:
			most[0] = maxf(most[0], hearth.fuel)
			return left.call(id) == 0, 240.0)
		t.ok(ok, "%s унесли: осталось %d" % [Items.title(id), left.call(id)])
	await t.till(func() -> bool:
		most[0] = maxf(most[0], hearth.fuel)
		return float(most[0]) > had + 300.0, 40.0)
	t.ok(float(most[0]) > had + 300.0, "дрова в очаге: %.0f -> %.0f" % [had, most[0]])
	t.ok(float(v.rep) + float(v.get("thank", 0.0)) > rep, "за это спасибо: %.1f -> %.1f" % [rep, float(v.rep) + float(v.get("thank", 0.0))])


## Трое в отряде игрока у точки c.
func _men(t: Node, c: Vector3) -> Squad:
	var s := G.folk.squad
	var from: Dictionary = G.folk.around(G.player.global_position, 14)[0]
	for i in 3 - s.mates.size():
		s.mates.append({"village": from.id, "index": 440 + i, "name": "Мирон%d" % i, "trade": ["build", "wood", "hunt"][i], "role": "", "job": "own", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "since": G.sky.time, "near": G.sky.time, "at": G.arr(c + Vector3(2 + i, 0.5, 2))})
	await t.sec(2.0)
	return s


func _prisoner(t: Node, P: Player) -> void:
	var c := _flat(t, P, 10.0)
	await t.put(c + Vector3(0, 0.5, 5.0))
	var s: Squad = await _men(t, c)
	s.store = {"rope": 10, "bread": 40, "stew": 20}
	var m: Dictionary = s.mates[0]
	var co := s.court
	for i in 2:
		co.cases.push_front({"no": 900 + i, "k": "sleep", "t": G.sky.time - 0.2 * i, "who": Court.key(m), "got": {}, "by": s.mates[1].name, "sus": [Court.key(m)], "tell": 0.0, "told": true, "shut": false})
	t.ok(co.arrest(m) == "", "взяли под стражу")
	await t.till(func() -> bool: return s.person(m) != null and s.person(m).tied, 40.0)
	var q := s.person(m)
	t.ok(q != null and q.tied, "связан")
	await t.sec(4.0)
	print("    верёвка нарисована: ", q._cord != null)
	co.sentence(m, "sit", 1)
	t.ok(co.open_cases().is_empty(), "приговор один на всё: открытых дел %d" % co.open_cases().size())
	# Срок вышел, а он в это время спит.
	q._lying = true
	q.state = "sleep"
	q.tied = false
	await t.sec(0.3)
	t.ok(q._cord == null, "развязали спящего - верёвки над ним нет")


func _tidy(t: Node, P: Player) -> void:
	var c := _flat(t, P, 12.0)
	await t.put(c + Vector3(0, 0.5, 6.0))
	var s: Squad = await _men(t, c)
	s.store = {"log": 60, "plank": 60, "rope": 30, "fiber": 60, "stone": 40, "bread": 60, "stick": 60, "stew": 40}
	s.make_camp(c)
	await t.sec(8.0)
	# Запаса хватает: раньше такое лежало бы вечно.
	var o := c + Vector3(-11, 0, -4)
	var put := []
	for q: Array in [["log", 2], ["plank", 6], ["stick", 4], ["firewood", 3]]:
		for i in int(q[1]):
			o.x += 0.35
			put.append(G.loose.spawn({"id": q[0], "n": 1}, Transform3D(Basis(Vector3.UP, PI * 0.5), t.ground(o.x, o.z) + Vector3(0, 0.3, 0)), Vector3.ZERO))
	var was := s.store.duplicate()
	var t0 := Time.get_ticks_msec()
	# Только положенное: сучья от своей рубки падают и потом, и их прибирают следом.
	var left := func() -> int: return put.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion()).size()
	await t.till(func() -> bool:
		for m: Dictionary in s.mates:
			m.job = "own"
			m.fed = G.sky.time
		return left.call() == 0, 330.0)  # сперва ставят шалаши, а прибирают вдвоём и между делом
	print("    прибирали %.0f с" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if left.call() > 0:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			print("    %s: %s" % [m.name, q._steps.map(func(e: Dictionary) -> String: return "%s %s" % [e.do, e.get("carry", "")]) if q else null])
	t.ok(left.call() == 0, "у лагеря прибрано: осталось %d" % left.call())
	await t.till(func() -> bool: return int(s.store.get("firewood", 0)) >= 3, 40.0)  # подняли, а до запаса ещё несут
	for id: String in ["log", "plank", "stick", "firewood"]:
		print("    ", id, " ", was.get(id, 0), " -> ", s.store.get(id, 0))
	t.ok(int(s.store.get("firewood", 0)) >= 3, "дрова в запасе: %d" % int(s.store.get("firewood", 0)))


## Берег с глубиной рядом: [сухое место, вода в четырёх метрах от него, куда море].
func _coast(t: Node, P: Player) -> Array:
	for r: float in [60.0, 120.0, 200.0, 300.0, 420.0, 560.0, 760.0, 1000.0]:
		for i in 40:
			var a := i * TAU / 40.0
			var p := P.global_position + Vector3(cos(a), 0, sin(a)) * r
			if Pilot.depth(p) < 1.6:
				continue
			for k in 16:
				var d := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
				# От воды к берегу: ровный пляж, а за спиной простор.
				var far := range(1, 13).all(func(j: int) -> bool: return Pilot.depth(p - d * j * 5.0) > 1.0)
				if not far:
					continue
				for j in range(3, 26):
					var q := p + d * j
					if Pilot.depth(q) > 0.0:
						continue
					var y := G.world.top(q.x, q.z)
					var w := q - d * 4.5
					var lie := G.world.water_level(w.x, w.z)
					if Pilot.depth(w) > 0.75 and Pilot.depth(w) < 1.5 and y < lie + 0.9 and absf(G.world.top(q.x + d.x * 5.0, q.z + d.z * 5.0) - y) < 1.4 and G.world.water_level(q.x + d.x * 5.0, q.z + d.z * 5.0) < -900.0:
						return [Vector3(q.x, y, q.z), Vector3(w.x, lie, w.z), -d]
					break
	return []


func _crew(t: Node, c: Vector3, n: int) -> Squad:
	var s := G.folk.squad
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.store = {}
	s.camp = {}
	var from: Dictionary = G.folk.around(G.player.global_position, 14)[0]
	for i in n:
		s.mates.append({"village": from.id, "index": 470 + i, "name": "Гребец%d" % i, "trade": "wood", "role": "", "job": "stay", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "since": G.sky.time, "near": G.sky.time, "at": G.arr(c + Vector3((i % 3) - 1.0, 0.4, float(i / 3))), "post": G.arr(c + Vector3((i % 3) - 1.0, 0.4, float(i / 3)))})
	await t.sec(2.5)
	return s


func _spawn_boat(w: Vector3, out: Vector3, kind := "dinghy") -> Vehicle:
	var side := out.cross(Vector3.UP)
	var v := Whole.spawn(Kinds.order(kind), Transform3D(Basis(Vector3.UP, atan2(-side.x, -side.z)), w + Vector3(0, 0.1, 0)))
	v.freeze = false
	return v


func _boat(t: Node, P: Player) -> void:
	var c := _coast(t, P)
	if c.is_empty():
		print("    берега с глубиной рядом нет")
		return
	var dry: Vector3 = c[0]
	var out: Vector3 = c[2]
	await t.put(dry + Vector3(0, 0.4, 0) - out * 2.0)
	await t.sec(6.0)
	var v := _spawn_boat(c[1], out)
	await t.sec(2.0)
	var s: Squad = await _crew(t, dry - out * 4.0, 3)
	var r := s.rowers
	print("    ", r.embark(s.mates.duplicate()), " глубина ", snappedf(Pilot.depth(v.global_position), 0.01))
	await t.till(func() -> bool: return r.men.size() == 3 and r._in.all(func(b: bool) -> bool: return b), 50.0)
	t.ok(r.men.size() == 3 and r._in.all(func(b: bool) -> bool: return b), "трое сели в шлюпку: %s" % str(r._in))
	var rows := range(r.men.size()).map(func(i: int) -> int: return int(r._place[r._sit[i]].row))
	t.ok(rows.filter(func(k: int) -> bool: return k >= 0).size() == 3, "сели за вёсла: пары %s" % str(rows))
	# Загрузили запись, сделанную в шлюпке: садятся снова.
	s.rowers = Rowers.new(s)
	r = s.rowers
	await t.sec(3.0)
	t.ok(r.men.size() == 3 and r.v == v, "после загрузки снова в шлюпке: %d" % r.men.size())
	# Сами, куда велено; игрок остался на берегу.
	var goal: Vector3 = v.global_position + out * 42.0
	var from := v.global_position
	print("    ", r.row_to(goal))
	await t.till(func() -> bool: return r.to == Vector3.INF, 90.0)
	await t.sec(0.5)
	t.ok(G.flat(v.global_position - goal).length() < 9.0, "дошли на вёслах: до места %.1f м, прошли %.1f" % [G.flat(v.global_position - goal).length(), G.flat(v.global_position - from).length()])
	var apart := 0.0
	for i in r.men.size():
		var q := s.person(r.men[i])
		apart = maxf(apart, (q.global_position - v.global_transform * (r._place[r._sit[i]].at as Vector3)).length() if q else 9.0)
	t.ok(apart < 0.4, "сидят на своих местах и в пути: %.2f м" % apart)
	# Игрок садится на первую банку: гребёт он, а остальные с ним.
	var bench: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") == "thwart" and (bench == null or p.xf.origin.z < bench.xf.origin.z):
			bench = p
	# Пока земля под лодкой не встала, игрока держим: иначе игра вернёт его туда, откуда он исчез.
	P.set_physics_process(false)
	P.global_position = v.global_position + Vector3(0, 1.2, 0)
	P._seen_at = Vector3.INF
	await t.till(func() -> bool: return G.terrain.loaded(v.global_position), 40.0)
	P.set_physics_process(true)
	P.deck = v
	v.board(v.piece_at(v.shape_owner_get_shape_index(bench.owner_id, 0)))
	await t.sec(1.0)
	var me := r._me()
	t.ok(range(r.men.size()).all(func(i: int) -> bool: return r._place[r._sit[i]].on != v or G.flat((r._at[i] as Vector3) - me).length() > 0.5), "игроку уступили место")
	from = v.global_position
	P.stick = Vector2(0, -1)
	var with_me := 0
	for i in 60:
		await t.sec(0.2)
		with_me = maxi(with_me, v._hands.size())
	P.stick = Vector2.ZERO
	t.ok(with_me > 0 and G.flat(v.global_position - from).length() > 5.0, "гребут вместе с игроком: пар %d, прошли %.1f м" % [with_me, G.flat(v.global_position - from).length()])
	print("    ", r.quit())
	await t.till(func() -> bool: return r.men.is_empty(), 120.0)
	print("    вышли у глубины ", snappedf(Pilot.depth(v.global_position), 0.01), ", люди ", s.mates.map(func(m: Dictionary) -> Array: return [m.job, snappedf(Pilot.depth(s.person(m).global_position), 0.01) if s.person(m) else 99.0]))
	await t.sec(8.0)
	print("    люди ", s.mates.map(func(m: Dictionary) -> Array: return [m.job, s.person(m).state, snappedf(Pilot.depth(s.person(m).global_position), 0.01), snappedf(s.person(m).global_position.distance_to(v.global_position), 0.1)] if s.person(m) else []))
	var on_land := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and Pilot.depth(s.person(m).global_position) < 0.6).size()
	t.ok(r.men.is_empty() and on_land == 3, "сошли на берег: %d" % on_land)
	P.leave_vehicle()
	await t.put(dry + Vector3(0, 0.4, 0) - out * 2.0)
	# Восьмерых шлюпка не возьмёт: лишние на плоту, и он идёт следом.
	v.global_position = c[1]
	v.linear_velocity = Vector3.ZERO
	var logs := []
	for i in 6:
		logs.append({"id": "log", "n": 1, "l": 4.2})
	var raft := Rafting.launch(logs, Transform3D(Basis(Vector3.UP, v.global_rotation.y), (c[1] as Vector3) + out * 7.0 + Vector3(0, 0.1, 0)))
	s = await _crew(t, dry - out * 4.0, 8)
	r = s.rowers
	print("    ", r.embark(s.mates.duplicate()))
	t.ok(r.raft == raft, "плот взяли на буксир")
	await t.till(func() -> bool: return r.men.size() >= 8 and r._in.all(func(b: bool) -> bool: return b), 70.0)
	var by := range(r.men.size()).filter(func(i: int) -> bool: return r._place[r._sit[i]].on == raft).size()
	t.ok(by > 0 and r.men.size() - by >= 4, "в шлюпке %d, на плоту %d, на берегу %d" % [r.men.size() - by, by, r._more.size()])
	print("    ", r.row_to(v.global_position + out * 40.0))
	await t.till(func() -> bool: return r.to == Vector3.INF, 120.0)
	t.ok(G.flat(raft.global_position - v.global_position).length() < 11.0 and G.flat(v.global_position - c[1]).length() > 25.0, "плот идёт за шлюпкой: до него %.1f м, прошли %.1f" % [G.flat(raft.global_position - v.global_position).length(), G.flat(v.global_position - c[1]).length()])
	r.drop()
	for o: Vehicle in [v, raft]:
		o.lost = true
		o.queue_free()
	await t.sec(1.0)


func _cargo(t: Node, P: Player) -> void:
	var c := _coast(t, P)
	if c.is_empty():
		return
	var dry: Vector3 = c[0]
	var out: Vector3 = c[2]
	await t.put(dry + Vector3(0, 0.4, 0) - out * 2.0)
	await t.sec(6.0)
	var v := _spawn_boat(c[1], out)
	await t.sec(2.0)
	var s: Squad = await _crew(t, dry - out * 4.0, 3)
	s.depot = dry - out * 6.0
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	s.store = {"bread": 30, "plank": 12, "rope": 6}
	t.ok(Stowage.lay(s, true) != "", "с пустой шлюпки выгружать нечего")
	t.ok(Stowage.lay(s, false) == "", "взялись грузить")
	s.order({}, "stow", true)
	await t.till(func() -> bool: return s.stowing.is_empty(), 150.0)
	var on := Stowage.things(v)
	t.ok(int(on.get("bread", 0)) == 30 and int(on.get("plank", 0)) == 12 and int(on.get("rope", 0)) == 6 and s.spare_all() == 0, "всё в шлюпке: %s, в лагере %d" % [on, s.spare_all()])
	t.ok(s.rowers.v == null or s.rowers.room() >= 2, "место людям осталось")
	s.rowers.v = v
	print("    мест рядом с грузом: ", s.rowers.room())
	t.ok(s.rowers.room() >= 2, "рядом с грузом ещё сядут гребцы: %d" % s.rowers.room())
	t.ok(Stowage.lay(s, true) == "", "взялись выгружать")
	s.order({}, "stow", true)
	await t.till(func() -> bool: return s.stowing.is_empty(), 150.0)
	t.ok(Stowage.things(v).is_empty() and s.count("bread") >= 28 and s.count("plank") == 12, "всё на берегу: %s" % s.store)
	# Больше, чем поднимет шлюпка: остаток на плот.
	var logs := []
	for i in 6:
		logs.append({"id": "log", "n": 1, "l": 4.2})
	var raft := Rafting.launch(logs, Transform3D(Basis(Vector3.UP, v.global_rotation.y), (c[1] as Vector3) + out * 5.0 + Vector3(0, 0.1, 0)))
	await t.sec(1.0)
	s.store = {"ingot_iron": 400}
	t.ok(Stowage.lay(s, false) == "", "взялись грузить железо")
	s.order({}, "stow", true)
	await t.till(func() -> bool: return s.stowing.is_empty(), 280.0)
	print("    железа в шлюпке %d, на плоту %d, на берегу %d; на плот влезет %d кг" % [int(Stowage.things(v).get("ingot_iron", 0)), int(Stowage.things(raft).get("ingot_iron", 0)), s.count("ingot_iron"), int(Hold.room(raft))])
	t.ok(s.rowers.raft == raft and int(Stowage.things(raft).get("ingot_iron", 0)) > 0, "что не влезло в шлюпку, легло на плот")
	for o: Vehicle in [v, raft]:
		o.lost = true
		o.queue_free()
	# Судно на глубине: к нему подплывают на связке.
	var ship := Whole.spawn(Kinds.order("sloop"), Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z) + PI * 0.5), (c[1] as Vector3) + out * 14.0))
	await t.sec(2.0)
	ship.moored = true
	s.store = {"bread": 30, "plank": 12}
	t.ok(Stowage.lay(s, false) == "", "взялись грузить судно: %s" % Stowage.lay(s, false))
	s.order({}, "stow", true)
	await t.till(func() -> bool: return s.stowing.is_empty(), 200.0)
	t.ok(int(Stowage.things(ship).get("bread", 0)) == 30 and s.spare_all() == 0, "запас на судне: %s" % Stowage.things(ship))
	t.ok(Stowage.lay(s, true) == "", "взялись разгружать судно")
	s.order({}, "stow", true)
	await t.till(func() -> bool: return s.stowing.is_empty(), 200.0)
	t.ok(Stowage.things(ship).is_empty() and s.count("bread") >= 26, "и обратно на берегу: %s" % s.store)
	ship.lost = true
	ship.queue_free()
	await t.sec(0.5)


## Сколько человек сейчас плывут с ношей в руках.
func _swim(s: Squad) -> int:
	return s.mates.filter(func(m: Dictionary) -> bool:
		var q := s.person(m)
		return q != null and q._load.visible and q.boarding == null and not q.has_meta("dory") and Seaway.depth(q.global_position) > 1.35).size()


func _kg(v: Vehicle) -> float:
	var all := Stowage.things(v)
	var w := 0.0
	for id: String in all:
		w += Items.weight({"id": id, "n": 1}) * int(all[id])
	return w


func _afloat(t: Node, P: Player) -> void:
	var c := _coast(t, P)
	if c.is_empty():
		print("    берега с глубиной рядом нет")
		return
	var dry: Vector3 = c[0]
	var out: Vector3 = c[2]
	await t.put(dry + Vector3(0, 0.4, 0) - out * 2.0)
	await t.sec(6.0)
	# Шлюпка на якоре в стороне от берега.
	var v := _spawn_boat((c[1] as Vector3) + out * 13.0, out)
	await t.sec(2.0)
	v.moored = true
	var s: Squad = await _crew(t, dry - out * 4.0, 4)
	s.depot = dry - out * 6.0
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	s.store = {"bread": 30, "rope": 20, "ingot_iron": 90}
	var far := G.flat(v.global_position - dry).length()
	t.ok(Stowage.lay(s, false) == "", "взялись грузить шлюпку на глубине")
	s.order({}, "stow", true)
	var swim := 0
	var rowed := false
	for i in 200:
		await t.sec(1.0)
		swim = maxi(swim, _swim(s))
		rowed = rowed or not s.rowers.men.is_empty()
		if s.stowing.is_empty():
			break
	print("    до берега было %.0f м, стало %.0f; в шлюпке %s, %d кг" % [far, G.flat(v.global_position - dry).length(), Stowage.things(v), int(_kg(v))])
	t.ok(rowed and G.flat(v.global_position - dry).length() < far - 5.0, "шлюпку подвели к берегу на вёслах")
	t.ok(swim == 0, "с ношей никто не плывёт: %d" % swim)
	t.ok(s.spare_all() == 0 and _kg(v) > 100.0, "всё в шлюпке, в лагере %d" % s.spare_all())
	var kinds := {}
	for p in v.parts:
		if p.fix == "lashed" and p.data.has("st"):
			kinds[p.data.st.id] = int(kinds.get(p.data.st.id, 0)) + 1
	t.ok(kinds.keys() == [Burden.ID] and int(kinds[Burden.ID]) >= 1, "груз на виду сам собой, кучами, и тары из ниоткуда нет: %s" % str(kinds))
	# Груза на две шлюпки: вторую строят до погрузки, на вёсла садятся свои, и она идёт следом.
	s.store = {"ingot_iron": 520, "plank": 24, "log": 6, "rope": 2}
	G.sky.time = floorf(G.sky.time) + 0.36  # до ночи успеть: в темноте спят, а не грузят
	var had: int = G.game.vehicles.get_child_count()
	var kg := _kg(v)
	t.ok(Stowage.lay(s, false) == "", "взялись грузить много: %d кг" % int(Stowage._left(s)))
	print("    ", Manifest.say(s.stowing.plan), ", в первой ещё ", int(Hold.room(v)), " кг")
	s.order({}, "stow", true)
	await t.till(func() -> bool: return s.stowing.has("after") or s.stowing.is_empty(), 200.0)
	t.ok(s.stowing.get("after", {}).get("kind", "") == "boat" and not s.skiff.is_empty() and is_equal_approx(_kg(v), kg), "сперва взялись строить вторую, а в первую пока не носят: %d кг" % int(_kg(v)))
	# Строят её минут пять (см. crew): тут ставим готовую на то же место, где её столкнули бы в воду.
	var slip: Vector3 = Squad.bank_of((s.skiff.at as Transform3D).origin, 45.0)
	print("    стапель у воды в %.1f м от первой" % G.flat(slip - v.global_position).length())
	BoatOrder.drop(s)
	var next := _spawn_boat(slip + out * 1.5, out)
	var track := {}
	for i in 400:
		for k in 2:
			await t.sec(0.5)
			for m: Dictionary in s.mates:
				var q := s.person(m)
				if q:
					var l: Array = track.get_or_add(q, [])
					l.append("%s%.1f %.1f/%.1f%s" % ["н " if q._load.visible else "", q.global_position.x, q.global_position.z, Seaway.depth(q.global_position), "" if q._steps.is_empty() else " " + str(q._steps[0].do)])
					if l.size() > 26:
						l.pop_front()
		if _swim(s) > swim:
			for m: Dictionary in s.mates:
				var q := s.person(m)
				if q and q._load.visible:
					print("    с ношей: ", m.job, " глубина ", snappedf(Seaway.depth(q.global_position), 0.01), " шаги ", q._steps.map(func(e: Dictionary) -> String: return "%s %s" % [e.do, e.go]), " сам ", q.global_position, " склад ", s.depot, " путь ", q._path, " берегом ", q._bank, " шёл ", track[q])
		swim = maxi(swim, _swim(s))
		if s.stowing.is_empty():
			break
	var both := Stowage.boats_by(s, v)
	var two: Vehicle = both[1] if both.size() > 1 else null
	print("    лодок было %d, стало %d; в первой %d кг, во второй %d, на берегу %d" % [had, G.game.vehicles.get_child_count(), int(_kg(v)), int(_kg(two)) if two else 0, int(Stowage._left(s))])
	for o: Vehicle in [v, two]:
		if is_instance_valid(o):
			print("    стоит в ", o.global_position.snappedf(0.1), ", воды %.2f из %.2f, вес %d, глубина %.2f, уровень %.2f, наклон %.2f" % [o.water, o._room, int(o.mass), Pilot.depth(o.global_position), G.world.water_level(o.global_position.x, o.global_position.z), o.global_basis.y.y])
	t.ok(two == next and _kg(two) > 100.0, "остаток погрузили во вторую шлюпку")
	t.ok(swim == 0, "и тут никто не плыл с ношей: %d" % swim)
	if two:
		print("    ", s.rowers.embark(s.mates.duplicate()))
		await t.till(func() -> bool: return s.rowers.men.size() > 0 and s.consort.men.size() > 0 and (s.rowers._in + s.consort._in).all(func(b: bool) -> bool: return b), 60.0)
		t.ok(s.consort.v == two and s.consort.men.size() >= 1 and s.rowers.men.size() >= 1, "у второй шлюпки свои гребцы: %d и %d" % [s.rowers.men.size(), s.consort.men.size()])
		var from := two.global_position
		print("    места второй: ", s.consort._place.map(func(a: Dictionary) -> int: return int(a.row)), " сидят на ", s.consort._sit, " пар вёсел ", two.rows.size())
		var goal: Vector3 = v.global_position + out * 45.0
		print("    ", s.rowers.row_to(goal))
		for i in 18:
			await t.till(func() -> bool: return s.rowers.to == Vector3.INF, 10.0)
			print("      первая ", v.global_position.snappedf(0.1), " воды %.2f из %.2f, вес %d, затонула %s, глубина %.2f, ход " % [v.water, v._room, int(v.mass), v.sunk, Pilot.depth(v.global_position)], v.linear_velocity.snappedf(0.1), ", вторая ", two.global_position.snappedf(0.1), " ход ", two.linear_velocity.snappedf(0.1), " газ %.2f, ведут %s, стоит %s, на плаву %s, гребут парами %s, сила %.2f" % [two.throttle, two.driven, two.moored, two._afloat, two._hands.keys(), two.row_power], " куда ", s.consort.to.snappedf(0.1))
			if s.rowers.to == Vector3.INF:
				break
		await t.sec(14.0)
		var gap := G.flat(two.global_position - v.global_position).length()
		print("    первая до цели не дошла %.0f м, вторая прошла %.0f, стоят борт о борт в %.1f м" % [G.flat(v.global_position - goal).length(), G.flat(two.global_position - from).length(), gap])
		t.ok(G.flat(v.global_position - goal).length() < 10.0 and gap < 24.0 and G.flat(two.global_position - from).length() > 15.0, "вторая пришла следом: до первой %.0f м, прошла %.0f" % [gap, G.flat(two.global_position - from).length()])
		print("    ", s.rowers.quit())
		for i in 24:
			await t.till(func() -> bool: return s.rowers.men.is_empty() and s.consort.men.is_empty(), 10.0)
			if s.rowers.men.is_empty() and s.consort.men.is_empty():
				break
			print("      к берегу: первая ", v.global_position.snappedf(0.1), " людей %d глубина %.2f" % [s.rowers.men.size(), Pilot.depth(v.global_position)], ", вторая ", two.global_position.snappedf(0.1), " людей %d глубина %.2f" % [s.consort.men.size(), Pilot.depth(two.global_position)], " куда ", s.consort.to.snappedf(0.1), " сходить ", s.consort.landing)
		t.ok(s.consort.men.is_empty(), "и пристала вслед за первой")
		two.lost = true
		two.queue_free()
	# Судно на рейде, рядом шлюпка: возят на ней.
	for o: Vehicle in [v]:
		o.lost = true
		o.queue_free()
	await t.sec(1.0)
	v = _spawn_boat((c[1] as Vector3) + out * 5.0, out)
	var ship := Whole.spawn(Kinds.order("sloop"), Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z) + PI * 0.5), (c[1] as Vector3) + out * 24.0))
	await t.sec(2.0)
	ship.moored = true
	s.vessel = ship
	for m: Dictionary in s.mates:
		m.job = "stay"
	s.store = {"bread": 40, "rope": 30, "ingot_iron": 120, "stone": 20}
	G.sky.time = floorf(G.sky.time) + 0.36
	t.ok(Stowage.lay(s, false) == "" and s.stowing.v == ship, "взялись грузить судно на рейде")
	s.order({}, "stow", true)
	var seen := 0.0
	for i in 400:
		await t.sec(1.0)
		swim = maxi(swim, _swim(s))
		if s.stowing.get("leg", "") == "there":
			seen = maxf(seen, _kg(v))
		if s.stowing.is_empty():
			break
	t.ok(int(Stowage.things(ship).get("bread", 0)) == 40 and s.spare_all() == 0 and seen > 60.0, "запас на судне: %s, за рейс в шлюпке до %d кг" % [Stowage.things(ship), int(seen)])
	t.ok(Stowage.lay(s, true) == "", "взялись разгружать судно")
	s.order({}, "stow", true)
	for i in 400:
		await t.sec(1.0)
		swim = maxi(swim, _swim(s))
		if s.stowing.is_empty():
			break
	t.ok(Stowage.things(ship).is_empty() and Stowage.things(v).is_empty() and s.count("bread") >= 36, "и обратно на берегу: %s" % s.store)
	t.ok(swim == 0, "с ношей никто не плыл: %d" % swim)
	s.vessel = null
	for o: Vehicle in [v, ship]:
		o.lost = true
		o.queue_free()
	await t.sec(0.5)


## Доски прислонены к борту и лежат на планшире, лодка уходит - падают.
func _leaning(t: Node, P: Player) -> void:
	var c := _flat(t, P, 12.0)
	await t.put(c + Vector3(0, 0.5, 5.0))
	var v := Whole.spawn(Kinds.order("dinghy"), Transform3D(Basis.IDENTITY, c + Vector3(0, 0.75, 0)))
	v.freeze = true
	await t.sec(1.0)
	var list: Array[LooseItem] = []
	for i in 4:
		list.append(G.loose.spawn({"id": "plank", "n": 1}, Transform3D(Basis(Vector3.UP, PI * 0.5 * (i % 2)), c + Vector3(-0.4 + 0.25 * i, 2.2 + 0.15 * i, -0.8 + 0.5 * i)), Vector3.ZERO))
	await t.till(func() -> bool: return list.all(func(b: LooseItem) -> bool: return is_instance_valid(b) and b.freeze), 25.0)
	var high := list.filter(func(b: LooseItem) -> bool: return is_instance_valid(b) and b.global_position.y > c.y + 0.5).size()
	await t.sec(20.0)  # обход успел решить, что они лежат надёжно
	print("    лежат на лодке: ", high)
	v.freeze = false
	v.global_position += Vector3(14.0, 0.3, 0)
	await t.sec(6.0)
	var hung := list.filter(func(b: LooseItem) -> bool: return is_instance_valid(b) and b.global_position.y > G.world.top(b.global_position.x, b.global_position.z) + 0.5 and absf(b.global_position.x - c.x) < 4.0)
	t.ok(high > 0 and hung.is_empty(), "лодку спустили - доски не висят: %d" % hung.size())
	v.lost = true
	v.queue_free()


func _tabs(t: Node, P: Player) -> void:
	var s: Squad = await _men(t, P.global_position)
	SquadScreen._topic = {"land": "go", "ship": "sail"}
	G.hud.open("squad")
	await t.sec(0.6)
	var x: SquadScreen = G.hud.screen
	var long := {}
	for k: String in SquadScreen.TOPICS.land:
		SquadScreen._topic.land = k
		x._show()
		await t.sec(0.3)
		long[SquadScreen.TOPICS.land[k]] = [int(x._box.size.y), int((x._box.get_parent() as Control).size.y)]
		await t.shot("tabs_%s" % k)
	print("    высота вкладок и окна: ", long)
	for k: String in ["Идти", "Лагерь", "Работа", "Вода"]:
		t.ok(int(long[k][0]) <= int(long[k][1]) + 4, "вкладка «%s» видна целиком: %s" % [k, long[k]])
	t.ok(x._strip.get_child_count() == 6, "вкладок шесть")
	G.hud.close()
	s.only = []


func _planked(t: Node, _P: Player) -> void:
	var S: RefCounted = load("res://tests/run_shipyard.gd").new()
	S.Y = load("res://tests/run_yard.gd").new()
	var c: Vector3 = await S.Y._flat(t)
	var y := G.folk.squad.yard
	S._keel_at(y, 6.5, c)
	y.o.on = {"ribs": true}
	S._instant(y, ["ribs"])
	y.o.on = {"ribs": true, "skin": true}
	y.replan()
	# Игрок обшил половину сам: другой доской и без краски.
	var own := 0
	for e: Dictionary in (y.todo.skin as Array).duplicate():
		if e.op == "add" and int(e.data.get("side", 0)) == 1:
			G.build.add("plank_dark", e.xf, e.size, (e.data as Dictionary).duplicate(true), true)
			own += 1
	Yard.touch()
	y.o.on.paint = true
	for i in 3:
		y.replan()
	var bad := (y.todo.skin as Array).filter(func(e: Dictionary) -> bool: return e.op in ["reclad", "drop", "swap"])
	var twice := (y.todo.skin as Array).filter(func(e: Dictionary) -> bool: return e.op == "add" and int(e.data.get("side", 0)) == 1)
	var coat := (y.todo.get("paint", []) as Array).filter(func(e: Dictionary) -> bool: return e.op == "paint" and int(e.id) >= 0 and e.item == "plank_dark").size()
	t.ok(own > 8 and bad.is_empty() and twice.is_empty(), "доски игрока (%d) не снимают и вторым слоем не кроют: %d, %d" % [own, bad.size(), twice.size()])
	t.ok(coat > 8, "их только красят, где у раскраски есть цвет: %d из %d" % [coat, own])
	S._instant(y, ["skin", "deck", "rail"])
	var sh := y.ship()
	# Самая задняя точка бортовых досок и лицо транца в осях киля.
	var out := INF
	var face := INF
	for p in sh.skins:
		if p.data.get("form", "") != "skin":
			continue
		var e: Array = p.data.e
		for i in range(0, e.size() - 2, 3):
			var q := sh.xf.affine_inverse() * (p.xf * Vector3(e[i], e[i + 1], e[i + 2]))
			var rake := Shaped.fore(sh.stations[0], q.y - Shaped.KEEL.x * 0.5)
			if int(p.data.side) == 0:
				face = minf(face, q.x - rake)
			else:
				out = minf(out, q.x - rake)
	t.ok(out - 0.034 > face - 0.03, "борт кончается внутри транца: доска до %.3f, транец от %.3f" % [out - 0.034, face])
	var rid: int = sh.rid
	var had: int = G.game.vehicles.get_child_count()
	Vehicle.launch(y.keel())
	await t.sec(1.0)
	t.ok(G.game.vehicles.get_child_count() > had, "судно съехало со стапеля")
	var left := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return int(p.data.get("keel", 0)) == rid or int(p.data.get("rid", 0)) == rid).size()
	t.ok(left == 0, "после спуска на берегу деталей судна: %d" % left)
	y.o = {}
	y.s.mates.clear()
	for i in range(had, G.game.vehicles.get_child_count()):
		(G.game.vehicles.get_child(i) as Vehicle).lost = true
		G.game.vehicles.get_child(i).queue_free()
