extends RefCounted
## Всё ногами и на глазах: l - верных после бунта высаживают шлюпкой, r - беглец плывёт сам, c - игрока спускают в шлюпку, b - хлеб подаёт
## матрос, h - назначенный с берега сам добирается на судно, w - пресную воду привозят бочонками. Никто не прыгает с места на место.

const LEAP := 1.2  # м за шаг физики: больше - перенос

var O: RefCounted
var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	O = load("res://tests/run_order.gd").new()
	O.Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	G.sky.time = 3.35
	O.vil = G.folk.around(G.player.global_position, 3)[0]
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "lrcbhw"
	for k: String in only:
		G.sky.time = floorf(G.sky.time) + 1.35
		G.folk.squad.mates.clear()
		var got: Array = await O.ship(t)
		var v: Vehicle = got[0]
		var s: Squad = got[1]
		match k:
			"l":
				await _loyal(v, s)
			"r":
				await _runaway(v, s)
			"c":
				await _cast(v)
			"b":
				await _bread(v, s)
			"h":
				await _hired(v, s)
			"w":
				await _water(v, s)
		_clear(v, s)
		await t.sec(1.0)


func _clear(v: Vehicle, s: Squad) -> void:
	for q: Variant in G.folk.people.duplicate():
		if is_instance_valid(q) and (q as Person).brain is Mate:
			G.folk.people.erase(q)
			(q as Person).queue_free()
	s.mates.clear()
	G.folk.squad.mates.clear()
	G.player.deck = null
	if is_instance_valid(v):
		v.lost = true
		v.queue_free()


## Следить за людьми, пока дело не кончится. Отдаёт [кончилось, с, самый большой прыжок].
func _follow(men: Array, end: Callable, secs: float) -> Array:
	var was := {}
	var most := 0.0
	var t0 := Time.get_ticks_msec()
	var steps := int(secs * Engine.physics_ticks_per_second)
	for i in steps:
		await T.get_tree().physics_frame
		for q: Variant in men:
			if not is_instance_valid(q):
				continue
			var p := (q as Node3D).global_position
			var id := (q as Node3D).get_instance_id()
			if was.has(id):
				var d := p.distance_to(was[id])
				if d > most:
					most = d
					if d > LEAP:
						print("      прыжок %.1f м: %s -> %s" % [d, (was[id] as Vector3).snappedf(0.1), p.snappedf(0.1)])
			was[id] = p
		if i % 600 == 0:
			print("      %.0f с: " % (i / float(Engine.physics_ticks_per_second)), men.map(func(q: Variant) -> String: return "%s %s" % [(q as Node3D).global_position.snappedf(0.1), "перелезает" if q is Person and (q as Person).boarding else (q as Person).state if q is Person else ""] if is_instance_valid(q) else "нет"))
		if end.call():
			return [true, (Time.get_ticks_msec() - t0) * 0.001, most]
	return [false, secs, most]


func _aboard(v: Vehicle, q: Person) -> bool:
	var a := v.global_transform.affine_inverse() * q.global_position
	return absf(a.x) < v._wide * 0.5 + 0.3 and absf(a.z) < v._len * 0.5 + 0.5


func _dry(q: Variant) -> bool:
	return is_instance_valid(q) and Seaway.depth((q as Person).global_position) < 0.5


func _loyal(v: Vehicle, s: Squad) -> void:
	var land := Exodus.shore_near(v.global_position, 900.0)
	var left := s.mates.slice(0, 3)
	var men := left.map(func(m: Dictionary) -> Person: return s.person(m))
	T.ok(land != Vector3.INF and men.all(func(q: Variant) -> bool: return q != null), "верных трое, берег в %.0f м" % land.distance_to(v.global_position))
	G.folk.exodus.put_ashore(s, left, land)
	T.ok(left.all(func(m: Dictionary) -> bool: return m in G.folk.squad.mates and not m in s.mates), "они в отряде игрока, а не в команде")
	var r := await _follow(men, func() -> bool: return G.folk.exodus._loyal.is_empty() and men.all(func(q: Variant) -> bool: return _dry(q)), 240.0)
	T.ok(r[0], "дошли до берега за %.0f с" % r[1])
	T.ok(r[2] < LEAP, "никого не переносило: %.2f м" % r[2])
	T.ok(left.all(func(m: Dictionary) -> bool: return G.folk.squad.person(m) != null and m.job == "stay"), "ждут на берегу живыми")


func _runaway(v: Vehicle, s: Squad) -> void:
	var c := s.court
	var m: Dictionary = s.mates[3]
	var q := s.person(m)
	m.held = {"how": "hold", "step": "in", "since": G.sky.time, "until": G.sky.time + 3.0, "what": "sit", "days": 3, "just": true, "k": "steal", "no": 0, "by": "", "saw": "", "found": "", "when": G.sky.time}
	c.convoy.start(m)
	await T.sec(2.0)
	c.convoy.alarm(m)
	c.convoy.of(m).hunters = []
	T.ok(m.held.step == "run", "сбежал")
	var r := await _follow([q], func() -> bool: return not m in s.mates and _dry(q), 240.0)
	T.ok(r[0], "за бортом и на берегу за %.0f с" % r[1])
	T.ok(r[2] < LEAP, "доплыл сам, без переноса: %.2f м" % r[2])


func _cast(v: Vehicle) -> void:
	var had := G.player.bag.count("bread")
	T.ok(G.folk.harbor._adrift_off(v, O.vil), "высаживают")
	var r := await _follow([G.player], func() -> bool: return G.player.deck != null and G.player.deck != v, 60.0)
	T.ok(r[0], "в шлюпке за %.0f с" % r[1])
	T.ok(r[2] < LEAP, "спустился сам: %.2f м" % r[2])
	await T.sec(3.0)
	T.ok(G.player.bag.count("bread") == had + 1 and G.player.bag.count("paddle") > 0, "весло и хлеб")
	T.ok(G.player.deck != null and not (G.player.deck as Vehicle).freeze and not (G.player.deck as Vehicle).moored, "шлюпку отпустили")


func _bread(v: Vehicle, s: Squad) -> void:
	s.mates.clear()
	G.folk.squad.mates.clear()
	for q: Variant in G.folk.people.duplicate():
		if is_instance_valid(q) and (q as Person).brain is Mate:
			G.folk.people.erase(q)
			(q as Person).queue_free()
	v.folk = O.vil.id
	var w: Dictionary = G.folk.around(G.player.global_position, 4).filter(func(o: Dictionary) -> bool: return o.id != O.vil.id)[0]
	var p := v.global_position
	var tr := {"id": 4242, "from": O.vil.id, "to": w.id, "ship": v, "at": G.arr(p), "home": G.arr(p), "yaw": 0.0, "way": [], "back": [], "leg": "stay", "t": 90.0, "last": G.sky.time, "need": 1.0, "load": {"cloth": 9, "bread": 12}, "stuck": 0.0}
	G.folk.harbor.trips.append(tr)
	await O.wait(T, func() -> bool: return (G.folk.harbor._men.get(4242, []) as Array).size() >= 3, 30.0)
	var men: Array = G.folk.harbor._men.get(4242, [])
	var had := G.player.bag.count("bread")
	G.folk.harbor._feed_me(tr, v, 2, "Держи")
	T.ok(G.player.bag.count("bread") == had, "сам собой хлеб не появился, матросов %d" % men.size())
	var r := await _follow(men, func() -> bool: return G.player.bag.count("bread") == had + 2, 70.0)
	T.ok(r[0], "матрос принёс хлеб за %.0f с" % r[1])
	T.ok(r[2] < LEAP, "подошёл сам: %.2f м" % r[2])
	G.folk.harbor.trips.erase(tr)


func _hired(v: Vehicle, s: Squad) -> void:
	var land := Exodus.shore_near(v.global_position, 900.0)
	var out := (v.global_position - land) * Vector3(1, 0, 1)
	G.player.set_physics_process(false)
	G.player.global_position = land + out.normalized() * out.length() * 0.5 + Vector3(0, 6.0, 0)
	var q := Brain.spawn(O.vil, 460, "farmer", land, Brain.new())
	q.brain = null
	await T.sec(2.0)
	s.hire(q)
	var m: Dictionary = s.mates[-1]
	T.ok(m.role != "" and (q.brain as Mate).afoot and not _aboard(v, q), "нанят на берегу: %s, до судна %.0f м" % [m.role, G.flat(q.global_position).distance_to(G.flat(v.global_position))])
	var r := await _follow([q], func() -> bool: return is_instance_valid(q) and _aboard(v, q) and (q.brain as Mate).riding() and q.boarding == null, maxf(200.0, G.flat(q.global_position).distance_to(G.flat(v.global_position)) / 0.85 + 60.0))
	T.ok(s.person(m) != null, "по дороге не пропал")
	T.ok(r[0], "на палубе за %.0f с" % r[1])
	T.ok(r[2] < LEAP, "добрался сам: %.2f м" % r[2])
	G.player.set_physics_process(true)


func _water(v: Vehicle, s: Squad) -> void:
	var b := Magazine.put(v, {"id": "waterbutt", "n": 1, "water": 0.0}, Magazine.butts(v)[0], 1)
	var land := Exodus.shore_near(v.global_position, 260.0)
	var to := (land - v.global_position) * Vector3(1, 0, 1)
	v.global_position += to.normalized() * maxf(0.0, to.length() - 34.0)
	v.linear_velocity = Vector3.ZERO
	G.player.global_position = v.global_transform * (Mate.on_deck(v, Vector3(0, 0, v._len * 0.18)) + Vector3(0, 0.4, 0))
	await T.sec(3.0)
	print("    ", s.command("shore"))
	await O.wait(T, func() -> bool: return s.ashore and s.boats.any(func(l: Lighter) -> bool: return l._step == "land"), 120.0)
	var l: Lighter = s.boats[0] if not s.boats.is_empty() else null
	T.ok(l != null and l._step == "land", "шлюпка на берегу")
	if l == null:
		return
	if Magazine.fresh(l.global_position) == Vector3.INF:
		var p := land + to.normalized() * 14.0
		p.y = G.world.top(p.x, p.z)
		G.build.add("well", Transform3D(Basis.IDENTITY, p + Vector3(0, 1.25, 0)), Items.get_def("well").part.size, {}, true)
	T.ok(s.stock.spring_near(l.global_position) != Vector3.INF, "пресная вода на берегу есть, а бочка пуста")
	await T.sec(6.0)
	print("    ", s.command("aboard"))
	var men := l.men.map(func(m: Dictionary) -> Person: return s.person(m))
	var wet := [0]
	var ref: WeakRef = weakref(l)
	var r := await _follow(men, func() -> bool:
		if ref.get_ref():
			wet[0] = maxi(wet[0], (ref.get_ref() as Lighter).wet)
		return s.stock.casks > 0 or s.stock.poured > 0, 300.0)
	T.ok(r[0] and wet[0] > 0, "бочонков в шлюпке %d, на палубе за %.0f с" % [wet[0], r[1]])
	r = await _follow(men, func() -> bool: return s.stock.casks == 0 and s.stock.poured >= wet[0] * Magazine.KEG, 200.0)
	if not r[0]:
		var look := func(j: Dictionary) -> String:
			var who := s.person(j.m) if j.has("m") else null
			return "%s %s/%s, бочонок %s, путь %s, цель %s, ждёт %s %.1f, счёт %.1f, у %s" % [who.pname if who else "никто", j.get("k", "-"), j.get("p", "-"), j.has("keg"), j.get("path", []), j.get("goal", "-"), j.get("queue", false), float(j.get("hold", 0.0)), float(j.get("t", 0.0)), (who.brain as Mate).post.get("at", "-") if who and who.brain is Mate else "-"]
		print("      час %.1f, бочонков у борта %d, в сторонке %s, бочка ждёт %s, на трапе %d; припас: " % [G.sky.hour(), s.stock.casks, s.stock.aside, s.stock._roomy(v) != null, (s.mend._stairs["in"] as Array).size()], s.stock.jobs.map(look), "; течи и вёдра: ", s.mend.chores.map(look))
		print("      вода в корпусе %.2f, на мели %s, глубина %.1f, осадка %.1f, течи %s" % [v.water, v.stuck, Seaway.depth(v.global_position), v.draft(), s.mend.leaks])
		for m: Dictionary in s.mates:
			var q := s.person(m)
			print("        ", m.name, " ", m.role, " ", (q.state + "/" + q.brain.task + ", долг " + str((q.brain as Mate).duty.get("k", "-")) + ", забота " + str((q.brain as Mate).chore.get("k", "-")) + ", лезет %s, на берегу %s" % [q.boarding != null, (q.brain as Mate).shore]) if q and q.brain is Mate else "нет")
	T.ok(r[0] and float(b.data.st.water) > 1.0, "разнесли по бочкам: %.0f л" % float(b.data.st.get("water", 0.0)))
