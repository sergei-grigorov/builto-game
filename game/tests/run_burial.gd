extends RefCounted
## Своих не бросают. Арг: l - погиб в глуши, хоронит отряд; o - двое и мало рук; d - погиб на палубе, в море; p - игрок один;
## b - с рейда на берег: вопрос, шлюпка, могила, возврат; g - берег вплотную, по сходням; r - то же, а капитан ждёт на берегу; n - капитан молчит, утром в море; c - на чужом судне; m - погиб на марсе;
## s - запись посреди похорон, на суше и на палубе; f - игрок ушёл, вдали похоронили по часам.

var T: Node
var R: RefCounted  # помощники run_order: отряд и судно
var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	T = t
	R = load("res://tests/run_order.gd").new()
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.15
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	R.Y = Y
	R.vil = G.folk.around(G.player.global_position, 1)[0]
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "lodpsfbgrncm"
	for c in only:
		match c:
			"l":
				await _land(6, false)
			"o":
				await _land(2, true)
			"d":
				await _sea()
			"p":
				await _alone()
			"s":
				await _saved()
			"f":
				await _far()
			"b":
				await _bank(false)
			"g":
				await _bank(true)
			"r":
				await _bank(true, true)
			"n":
				await _silent()
			"c":
				await _foreign()
			"m":
				await _aloft()


func _face(p: Vector3) -> void:
	var d := p - G.player.global_position
	if d.length() > 0.5:
		G.player.yaw = atan2(-d.x, -d.z)
		G.player.pitch = -0.2


func _kill(s: Squad, i: int) -> Array:
	var m: Dictionary = s.mates[i]
	var q := s.person(m)
	q.hurt(999.0, q.global_position, null)
	return [m, q]


## Следит за обрядом до конца: этапы по порядку, тело не прыгает.
func _through(s: Squad, stop: String, sec: float) -> Dictionary:
	var out := {"saw": [], "jump": 0.0, "hats": 0, "ok": false}
	var r: Farewell.Rite = s.burial.of(s.burial.list[0].id)
	var ref: WeakRef = weakref(r)
	var last := [Vector3.INF]
	var t0 := [0.0]
	var why := [""]
	out.ok = await T.till(func() -> bool:
		t0[0] += 1.0
		G.player.health = 100.0
		var o := ref.get_ref() as Farewell.Rite
		if o == null or o.is_queued_for_deletion():
			return true
		if out.saw.is_empty() or out.saw[-1] != o.stage:
			out.saw.append(o.stage)
			print("      ", o.stage, " рук ", o.hands.size(), ", час ", snappedf(G.sky.hour(), 0.1), " ", o.broke)
		if o is Burial.Deck and (o as Burial.Deck)._land and int(t0[0]) % 40 == 0:
			var say := (o as Burial.Deck)._land.why
			if say != str(out.get("why", "")):
				out.why = say
				print("        ждут: %s, час %.1f, велено «%s», шлюпок в деле %d, вода %.2f" % [say, G.sky.hour(), str((o as Burial.Deck).rec.get("ask", "")), s.boats.size(), s.vessel.water])
		var at := o._body.global_position
		if o._deck and is_instance_valid(o._deck):
			at = o._deck.global_transform.affine_inverse() * at
		if last[0] != Vector3.INF and o._body.visible:
			out.jump = maxf(out.jump, at.distance_to(last[0]))
		last[0] = at
		_face(o._body.global_position)
		if o.stage in ["stand", "word"]:
			for q: Variant in o.hands.values():
				out.hats = maxi(out.hats, int(is_instance_valid(q) and (q as Person)._sk._name.ends_with("_bare")))
		return o.stage == stop, sec)
	return out


func _land(n: int, few: bool) -> void:
	print("  в глуши, людей ", n)
	var s: Squad = await R.fresh(T, n)
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	for m: Dictionary in s.mates:
		m.job = "follow"
	await T.sec(3.0)
	await T.till(func() -> bool: return s.person(s.mates[0]) != null, 20.0)
	var had := G.folk.graves.lone.size()
	var got := _kill(s, 0)
	T.ok(s.mates.size() == n - 1 and s.burial.list.size() == 1, "погиб %s, тело на земле, в отряде %d" % [got[0].name, s.mates.size()])
	Engine.time_scale = 4.0
	var r := await _through(s, "gone" if few else "left", 260.0)
	Engine.time_scale = 1.0
	var want := ["call", "lower", "fill", "cross", "stand"] if few else ["call", "lay", "carry", "lower", "fill", "cross", "stand"]
	T.ok(r.ok and want.all(func(k: String) -> bool: return k in r.saw), "хоронит отряд: %s" % str(r.saw))
	T.ok(G.folk.graves.lone.size() == had + 1 and str(G.folk.graves.lone[-1].n) == str(got[0].name), "крест с именем стоит")
	T.ok(float(r.jump) < 1.3, "тело не прыгало: %.2f" % r.jump)
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null or (s.person(m).brain as Mate).mourn == null and s.person(m).poles == 0), "и пошли дальше")
	T.ok(s.burial.list.is_empty(), "запись отряда чиста")


func _ship() -> Squad:
	await R.fresh(T, 0)
	var got: Array = await R.ship(T)
	var s: Squad = got[1]
	s.go = false
	return s


func _sea() -> void:
	print("  на палубе")
	var s: Squad = await _ship()
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	var v := s.vessel
	Hold.put(v, "cloth", 3)
	s.store["cloth"] = maxi(3, s.count("cloth"))
	s.store["rope"] = maxi(3, s.count("rope"))
	s.store["stone"] = maxi(3, s.count("stone"))
	var c0 := s.count("cloth") + Hold.count(v, "cloth")
	var on := s.mates.filter(func(m: Dictionary) -> bool: return s._aboard(s.person(m)))
	T.ok(on.size() >= 5, "команда на борту: %d" % on.size())
	var got := _kill(s, s.mates.find(on[1]))
	T.ok(s.burial.list.size() == 1 and s.burial.list[0].sea, "погиб %s, лежит на палубе" % got[0].name)
	s.burial.list[0].ask = "sea"
	Engine.time_scale = 4.0
	var r := await _through(s, "left", 300.0)
	Engine.time_scale = 1.0
	T.ok(r.ok and ["fetch", "lay", "bear", "sew", "rest", "rail", "word", "tip", "stow"].all(func(k: String) -> bool: return k in r.saw), "по порядку: %s" % str(r.saw))
	await T.sec(9.0)
	T.ok(not G.folk.farewell.list.any(func(o: Variant) -> bool: return is_instance_valid(o) and o is Burial.Deck and o.stage != "left"), "второй раз не провожают")
	T.ok(c0 - s.count("cloth") - Hold.count(v, "cloth") == 1, "парусины ушёл один кусок")
	T.ok(float(r.jump) < 1.4, "тело не прыгало: %.2f" % r.jump)
	T.ok(s.burial.list.is_empty(), "запись чиста")
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null or (s.person(m).brain as Mate).mourn == null), "все по местам")
	v.lost = true
	s.mates.clear()
	s.vessel = null
	v.queue_free()
	await T.sec(1.0)


func _alone() -> void:
	print("  один")
	var s: Squad = await R.fresh(T, 1)
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	await T.sec(3.0)
	var had := G.folk.graves.lone.size()
	_kill(s, 0)
	await T.sec(4.0)
	var r: Farewell.Rite = s.burial.of(s.burial.list[0].id)
	var P := G.player
	r.hail(P.acts)
	T.ok(not P.acts.list.any(func(a: Dictionary) -> bool: return Lang.like(a.n, "Похоронить")) or G.folk.at(r.global_position, 95.0).is_empty() == false, "без ямы не похоронить")
	var o := r.global_position + r.global_basis.x * 1.6
	for y: float in [0.0, -0.5, -0.9]:
		G.terrain.dig(Vector3(o.x, G.world.height(o.x, o.z) + y, o.z), 0.8, 0.9)
	await T.sec(1.5)
	P.acts.list.clear()
	r.hail(P.acts)
	var at := -1
	for i in P.acts.list.size():
		if Lang.like(P.acts.list[i].n, "Похоронить"):
			at = i
	T.ok(at >= 0, "яма есть - можно похоронить")
	if at < 0:
		return
	(P.acts.list[at].fn as Callable).call()
	var ref: WeakRef = weakref(r)
	T.ok(await T.till(func() -> bool: return ref.get_ref() == null, 40.0), "похоронил сам")
	T.ok(G.folk.graves.lone.size() == had + 1, "крест стоит")
	T.ok(G.world.height(o.x, o.z) - G.world.top(o.x, o.z) < 0.35, "земля вровень: %.2f" % (G.world.height(o.x, o.z) - G.world.top(o.x, o.z)))


## Запись посреди: тело не теряется и не двоится.
func _saved() -> void:
	print("  запись")
	var s: Squad = await R.fresh(T, 5)
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	await T.sec(2.0)
	var had := G.folk.graves.lone.size()
	_kill(s, 0)
	Engine.time_scale = 4.0
	await _through(s, "carry", 160.0)
	var d: Dictionary = bytes_to_var(var_to_bytes(s.save()))
	T.ok((d.burial as Array).size() == 1 and G.folk.graves.save_lone().size() == had, "несут: в записи тело, могилы ещё нет")
	await _through(s, "fill", 160.0)
	d = bytes_to_var(var_to_bytes(s.save()))
	T.ok((d.burial as Array).is_empty() and G.folk.graves.save_lone().size() == had + 1, "засыпают: в записи уже крест")
	await _through(s, "left", 100.0)
	Engine.time_scale = 1.0
	# Ночь после гибели: загрузили - лежит там же.
	_kill(s, 0)
	await T.sec(3.0)
	d = bytes_to_var(var_to_bytes(s.save()))
	var o: Farewell.Rite = s.burial.of(s.burial.list[0].id)
	var at := o.global_position
	o.queue_free()
	await T.sec(0.2)
	s.burial.restore(d.burial)
	Rim._fresh = 5.0
	T.ok(await T.till(func() -> bool: return s.burial.of(s.burial.list[0].id) != null, 5.0), "после загрузки тело на месте")
	o = s.burial.of(s.burial.list[0].id)
	T.ok(o != null and o.global_position.distance_to(at) < 0.6, "там же, где лежал")
	# На палубе.
	var c: Squad = await _ship()
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	_kill(c, 1)
	Engine.time_scale = 4.0
	await _through(c, "rest", 200.0)
	Engine.time_scale = 1.0
	d = bytes_to_var(var_to_bytes(c.save()))
	T.ok((d.burial as Array).size() == 1 and d.burial[0].sewn, "зашит и ждёт - так и записано")
	o = c.burial.of(c.burial.list[0].id)
	o._free_hands()
	o.queue_free()
	await T.sec(0.2)
	c.burial.restore(d.burial)
	T.ok(await T.till(func() -> bool: return c.burial.of(c.burial.list[0].id) != null, 5.0), "после загрузки лежит на палубе")
	c.burial.list[0].ask = "sea"
	Engine.time_scale = 4.0
	var r := await _through(c, "left", 200.0)
	Engine.time_scale = 1.0
	T.ok(r.ok and "tip" in r.saw, "и команда проводила: %s" % str(r.saw))


func _far() -> void:
	print("  игрок ушёл")
	var s: Squad = await R.fresh(T, 4)
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	var had := G.folk.graves.lone.size()
	_kill(s, 0)
	await T.sec(2.0)
	await T.put(G.player.global_position + Vector3(260, 30, 0))
	await T.sec(4.0)
	G.sky.time += 0.2
	T.ok(await T.till(func() -> bool: return s.burial.list.is_empty(), 20.0), "похоронили без нас")
	T.ok(G.folk.graves.lone.size() == had + 1, "крест стоит")


func _drop(s: Squad) -> void:
	var v := s.vessel
	v.lost = true
	s.mates.clear()
	s.vessel = null
	v.queue_free()
	await T.sec(1.0)


## Велели на берег: тело несут с судна, хоронят на суше, и все возвращаются. close - судно стоит у самого берега.
func _bank(close: bool, wait := false) -> void:
	print("  на берег, ", "по сходням" if close else "шлюпкой")
	var s: Squad = await _ship()
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	var v := s.vessel
	s.store["cloth"] = 3
	s.store["rope"] = maxi(3, s.count("rope"))
	s.store["stone"] = 3
	var by := s.bank()
	var far := by == Vector3.INF
	if far:
		by = Exodus.shore_near(v.global_position, 900.0)
		print("      берег далеко: %.0f м" % G.flat(by).distance_to(G.flat(v.global_position)))
	if by == Vector3.INF:
		T.ok(false, "берега нет и вдали")
		return
	if close:
		# Бортом к берегу, на расстоянии доски: дно здесь ни при чём, проверяем дорогу.
		var o := (v.global_position - by) * Vector3(1, 0, 1)
		var to := by + o.normalized() * (v._wide * 0.5 + 4.5)
		v.global_transform = Transform3D(Basis(Vector3.UP, atan2(o.x, o.z) + PI * 0.5), Vector3(to.x, v.global_position.y, to.z))
		v.freeze = true
		G.player.set_physics_process(false)
		if far:
			G.player.global_position = v.global_transform * Vector3(0, 9, 0)
			await T.till(func() -> bool: return G.terrain.loaded(by), 60.0)
		await T.sec(2.0)
		if wait:
			G.player.deck = null
			var dry := by - o.normalized() * 2.0
			G.player.global_position = Vector3(dry.x, G.world.top(dry.x, dry.z) + 0.3, dry.z)
		else:
			G.player.global_position = v.global_transform * (Mate.on_deck(v, Vector3.ZERO) + Vector3(0, 0.2, 0))
			G.player.deck = v
		G.player._was_deck = v.global_transform  # судно переставили мы, а не волны: игрока за ним не уносит
		G.player.set_physics_process(true)
		await T.sec(3.0)
		T.ok((G.player.deck == v) != wait, "игрок %s" % ("на берегу" if wait else "на палубе"))
	var had := G.folk.graves.lone.size()
	var n := s.mates.size()
	var got := _kill(s, s.mates.find(s.mates.filter(func(m: Dictionary) -> bool: return s._aboard(s.person(m)) and m.role != "helm")[0]))
	var id: int = s.burial.list[0].id
	Engine.time_scale = 4.0
	var r := await _through(s, "rest", 200.0)
	T.ok(r.ok, "зашит и ждёт: %s" % str(r.saw))
	T.ok(await T.till(func() -> bool: return str(s.burial.list[0].get("ask", "")) == "wait", 120.0), "старший спросил")
	if s.burial.list[0].get("ask", "") != "wait":
		var o := s.burial.of(id) as Burial.Deck
		print("      ответ «%s», палуба игрока %s, свои %s, доклад %s, пауза %.0f, берег %s, поиск %s" % [s.burial.list[0].get("ask", ""), G.player.deck == v, Report.mine() == s, G.folk.report.now.get("key", "-"), G.folk.report._calm, o._land.near() if o and o._land else "-", o._land.seek if o and o._land else "-"])
	if wait:
		T.ok(not Landfall._call.is_empty(), "окликнул с борта")
		G.player.acts.list.clear()
		Landfall.hail(G.player.acts)
	else:
		var last := [""]
		T.ok(await T.till(func() -> bool:
			var now: Dictionary = G.folk.report.now
			var o: Person = s.person(now.m) if not now.is_empty() else null
			var line := "нет доклада, вопрос «%s», палуба игрока %s, пауза %.0f" % [s.burial.list[0].get("ask", ""), G.player.deck == v, G.folk.report._calm]
			if o:
				var at: Vector3 = (o.brain as Mate).post.get("at", Vector3.ZERO)
				line = "%s: %s %s, стоит %s, игрок %s, точек пути %d, прошло %.0f, палуба игрока %s" % [now.key, now.m.name, now.step, at.snappedf(0.5), Knock.spot(v).snappedf(0.5), ((o.brain as Mate).visit.get("path", []) as Array).size(), floorf(float(now.late) / 10.0) * 10.0, G.player.deck == v]
			if line != last[0]:
				last[0] = line
				print("        ", line)
			return now.get("step", "") == "say" and str(now.key).begins_with("burial"), 150.0), "подошёл и ждёт ответа")
		G.player.acts.list.clear()
		G.folk.report.hail(G.player.acts)
	var say := G.player.acts.list.filter(func(a: Dictionary) -> bool: return Lang.like(a.n, "На берег"))
	T.ok(say.size() == 1, "есть ответ «На берег»")
	if say.is_empty():
		return
	(say[0].fn as Callable).call()
	T.ok(s.burial.list[0].ask == "shore", "велено на берег")
	var hull := [-1]
	var eye := _hull.bind(s, hull)
	if not close:
		T.get_tree().physics_frame.connect(eye)
	r = await _through(s, "gone", 900.0 if far and not close else 260.0)
	if not close:
		T.get_tree().physics_frame.disconnect(eye)
		T.ok(hull[0] > 0, "у шлюпки виден корпус: сеток %d" % hull[0])
	var want := ["heave", "bridge"] if close else ["heave", "hoist", "embark", "ride"]
	T.ok(r.ok and want.all(func(k: String) -> bool: return k in r.saw), "с палубы на берег: %s" % str(r.saw))
	T.ok(float(r.jump) < 1.6, "тело не прыгало: %.2f" % r.jump)
	T.ok(s.burial.list.size() == 1 and not s.burial.list[0].sea, "дальше хоронят на суше")
	if s.burial.list.is_empty() or s.burial.of(id) == null:
		Engine.time_scale = 1.0
		return
	r = await _through(s, "left", 400.0)
	T.ok(r.ok and ["carry", "lower", "fill", "cross"].all(func(k: String) -> bool: return k in r.saw), "могила: %s" % str(r.saw))
	T.ok(G.folk.graves.lone.size() == had + 1 and str(G.folk.graves.lone[-1].n) == str(got[0].name), "крест с именем на берегу")
	var back: bool = await T.till(func() -> bool: return not s.ashore and s.boats.is_empty() and s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null or s._aboard(s.person(m))), 260.0)
	T.ok(back, "все вернулись на судно")
	if not back:
		print("      на берегу %s, шлюпок %d, возврат %s, доска %s, судно %s" % [s.ashore, s.boats.size(), s.burial._home, s.burial._foot, v.global_position])
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not s._aboard(q):
				var b := q.brain as Mate
				print("        %s: стоит %s, %s, дело %s, доска %s, берег %s, обряд %s, шаги %d, путь %d, в воде %s" % [m.name, q.global_position, q.state, m.job, b.gang, b.shore, b.mourn != null, q._steps.size(), q._way.size(), q._afloat])
	T.ok(s.mates.size() == n - 1, "никто не потерялся: %d" % s.mates.size())
	Engine.time_scale = 1.0
	await _drop(s)


## Сколько сеток у корпуса шлюпки, что везёт тело: меньше всего за дорогу, вёсла не в счёт.
func _hull(s: Squad, out: Array) -> void:
	for b: Variant in s.boats:
		if is_instance_valid(b) and b is Landfall.Hearse and (b as Lighter)._step == "row":
			# Первым в шлюпку кладут её корпус, см. Lighter._dress; тело, люди и вёсла - отдельно.
			var n := (b as Node).get_child(0).find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.mesh != null and m.visible).size()
			out[0] = n if out[0] < 0 else mini(out[0], n)


## Не ответили до утра - провожают в море.
func _silent() -> void:
	print("  капитан молчит")
	var s: Squad = await _ship()
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	_kill(s, 1)
	Engine.time_scale = 4.0
	var r := await _through(s, "rest", 200.0)
	await T.till(func() -> bool: return str(s.burial.list[0].get("ask", "")) == "wait", 120.0)
	var due: float = s.burial.list[0].get("due", 0.0)
	T.ok(due > G.sky.time + 0.5, "ждут до утра")
	await T.sec(20.0)
	T.ok(s.burial.list.size() == 1 and s.burial.of(s.burial.list[0].id).stage == "rest", "днём не торопят")
	G.sky.time = due + 0.02
	r = await _through(s, "left", 260.0)
	Engine.time_scale = 1.0
	T.ok(r.ok and "tip" in r.saw, "утром проводили в море: %s" % str(r.saw))
	await _drop(s)


## Чужое судно рядом: двое своих зашивают погибшего и опускают за борт.
func _foreign() -> void:
	print("  на чужом судне")
	var s: Squad = await _ship()
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	var k := Skipper.new()
	G.folk.add_child(k)
	k.home = G.folk.seas
	k.launch(s.vessel.global_position + Vector3(38, 0, 0), s.vessel)
	k._wait = 900.0
	k._said = true
	await T.sec(6.0)
	var men := k.men.filter(func(q: Variant) -> bool: return is_instance_valid(q))
	T.ok(men.size() == 4, "на торговце четверо")
	if men.size() < 4:
		return
	var o: Person = men[2]
	G.player.set_physics_process(false)
	o.hurt(999.0, o.global_position, null)
	await T.sec(1.5)
	var r: Farewell.Rite = null
	for x in G.folk.farewell.list:
		if x is Shipmates:
			r = x
	T.ok(r != null, "лежит на палубе")
	if r == null:
		return
	var ref: WeakRef = weakref(r)
	var saw := []
	Engine.time_scale = 3.0
	T.ok(await T.till(func() -> bool:
		var x: Shipmates = ref.get_ref() as Shipmates
		if x == null or x.is_queued_for_deletion():
			return true
		if is_instance_valid(x._deck):
			G.player.global_position = x._deck.global_position + Vector3(12, 6, 12)
			_face(x.global_position)
		if saw.is_empty() or saw[-1] != x.stage:
			saw.append(x.stage)
			print("      ", x.stage, " ", x.broke)
		return false, 160.0), "проводили")
	T.ok(["wrap", "sew", "grip", "rail", "word", "tip", "stow"].all(func(q: String) -> bool: return q in saw), "по порядку: %s" % str(saw))
	T.ok(await T.till(func() -> bool: return men.all(func(q: Variant) -> bool: return not is_instance_valid(q) or q.dead or q.brain is Skipper.Deckhand), 40.0), "и вернулись на места")
	Engine.time_scale = 1.0
	G.player.set_physics_process(true)
	k._leave()
	await _drop(s)


## Погиб высоко на мачте: сперва спускают на палубу на верёвке.
func _aloft() -> void:
	print("  на марсе")
	var s: Squad = await _ship()
	G.sky.time = floorf(G.sky.time) + 1.0 + 9.0 / 24.0
	var v := s.vessel
	var i := s.mates.find(s.mates.filter(func(m: Dictionary) -> bool: return s._aboard(s.person(m)) and m.role != "helm")[0])
	var q := s.person(s.mates[i])
	var o := Mate.on_deck(v, Vector3(0, 0, 0.1 * v._len))
	(q.brain as Mate).post = {"at": o + Vector3(0, 7.0, 0), "yaw": 0.0}
	q.global_position = v.global_transform * (o + Vector3(0, 7.0, 0))
	_kill(s, i)
	s.burial.list[0].ask = "sea"
	var r: Farewell.Rite = s.burial.of(s.burial.list[0].id)
	if r._deck == null:
		r._deck = v
	Engine.time_scale = 4.0
	var got := await _through(s, "left", 300.0)
	Engine.time_scale = 1.0
	T.ok(got.ok and "aloft" in got.saw and "tip" in got.saw, "спустили и проводили: %s" % str(got.saw))
	T.ok(float(got.jump) < 1.4, "тело не прыгало: %.2f" % got.jump)
	await _drop(s)
