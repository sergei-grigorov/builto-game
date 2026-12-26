extends RefCounted
## Своих не бросают. Арг: l - погиб в глуши, хоронит отряд; o - двое и мало рук; d - погиб на палубе, в море; p - игрок один;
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
	var only: String = a[3] if a.size() > 3 else "lodpsf"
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
	out.ok = await T.till(func() -> bool:
		t0[0] += 1.0
		G.player.health = 100.0
		var o := ref.get_ref() as Farewell.Rite
		if o == null or o.is_queued_for_deletion():
			return true
		if out.saw.is_empty() or out.saw[-1] != o.stage:
			out.saw.append(o.stage)
			print("      ", o.stage, " рук ", o.hands.size(), ", час ", snappedf(G.sky.hour(), 0.1), " ", o.broke)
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
	Engine.time_scale = 4.0
	var r := await _through(s, "left", 300.0)
	Engine.time_scale = 1.0
	T.ok(r.ok and ["fetch", "lay", "bear", "sew", "rest", "rail", "word", "tip", "stow"].all(func(k: String) -> bool: return k in r.saw), "по порядку: %s" % str(r.saw))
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
