extends RefCounted
## Разгрузка (Сергей 01.01): с борта уносят ящик, бочонок и тюк целиком, а не вычерпывают по охапке, и помощь игрока не делает запасы его
## личными. Буквы: a - шлюпка у берега, b - судно на рейде через шлюпку, l - то же шлюпками команды, c - игрок снимает ящики сам,
## d - его собственный ящик и отмеченный «Личное», e - записали мир посреди разгрузки и открыли снова, s - кадры (нужен экран).
const A := preload("res://tests/run_asked.gd")
const B := preload("res://tests/run_burden.gd")

var c: Array = []  # [сухое место, вода у берега, куда море]


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "acdble"
	await _settle(t)
	c = A.new()._coast(t, G.player)
	if c.is_empty():
		t.ok(false, "берега рядом нет")
		return
	await _ashore(t)
	await t.sec(6.0)
	for k: String in only:
		G.sky.time = floorf(G.sky.time) + 0.40
		match k:
			"a":
				await _boat(t, only.contains("s"))
			"b":
				await _road(t)
			"l":
				await _crew(t)
			"c":
				await _helps(t)
			"d":
				await _own(t)
			"e":
				await _saved(t, seed_v)


func _settle(t: Node) -> void:
	G.player.spared = true
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.till(func() -> bool: return G.player._landing == 0.0, 20.0)


func _ashore(t: Node) -> void:
	await t.put((c[0] as Vector3) + Vector3(0, 0.4, 0) - (c[2] as Vector3) * 2.0)


func _men(t: Node, n: int) -> Squad:
	var s: Squad = await A.new()._crew(t, (c[0] as Vector3) - (c[2] as Vector3) * 4.0, n)
	s.stowing = {}
	s.depot = (c[0] as Vector3) - (c[2] as Vector3) * 9.0
	s.depot.y = G.world.top(s.depot.x, s.depot.z)
	s.site = {}
	return s


const FULL: Array = [["crate", [["nails", 40], ["bone", 6]]], ["keg", [["bread", 30], ["salt", 4]]], ["bale", [["cloth", 12], ["rope", 9]]]]


## Поставить на судно ящик, бочонок и тюк, как их крепит сам игрок или верфь: без пометки отряда.
func _fill(v: Vehicle, more := {}, only := "") -> void:
	for q: Array in FULL.filter(func(e: Array) -> bool: return only in ["", e[0]]):
		var st := {"id": q[0], "n": 1, "load": (q[1] as Array).map(func(e: Array) -> Dictionary: return {"id": e[0], "n": e[1]})}
		if not Hold.more(v, q[0], {"st": st.merged(more), "ropes": 1}):
			print("    не встал: ", q[0])
	Hold._seen.clear()


## Где сейчас всё: вещь -> сколько, по запасу, рукам, судам, шлюпкам команды и лежащей таре. Тару считают тоже.
func _all(s: Squad) -> Dictionary:
	var out := {}
	var into := func(id: String, n: int) -> void:
		if n != 0:
			out[id] = int(out.get(id, 0)) + n
	for id: String in s.store:
		into.call(id, s.count(id))
	var held := s.in_hand()
	for id: String in held:
		into.call(id, int(held[id]))
	var tare := Tare.standing(s).map(func(p: Build.Piece) -> Dictionary: return p.data.st)
	for n: Node in G.game.vehicles.get_children():
		if n is Vehicle and not (n as Vehicle).lost and n.visible:
			tare.append_array((n as Vehicle).parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed" and p.data.has("st") and Cargo.is_cargo(p.data.st.id)).map(func(p: Build.Piece) -> Dictionary: return p.data.st))
	for n: Node in G.loose.get_children():
		if n is LooseItem and not n.is_queued_for_deletion() and Cargo.is_cargo((n as LooseItem).st.id):
			tare.append((n as LooseItem).st)
	if s.has_method("save") and "his" in s.save():
		tare.append_array(s.save().his)
	for st: Dictionary in tare:
		if st.id != Burden.ID:
			into.call(st.id, 1)
		for e: Dictionary in st.get("load", []):
			into.call(e.id, int(e.get("n", 1)))
	for l: Lighter in s.boats:
		var all: Dictionary = l.all_in()
		for id: String in all:
			into.call(id, int(all[id]))
	return out


func _same(a: Dictionary, b: Dictionary) -> String:
	var bad: Array[String] = []
	for id: String in a.merged(b):
		if int(a.get(id, 0)) != int(b.get(id, 0)):
			bad.append("%s было %d, стало %d" % [id, int(a.get(id, 0)), int(b.get(id, 0))])
	return ", ".join(bad)


## Смотреть за разгрузкой, пока не кончится. {bad - когда что-то пропало или удвоилось, gut - какую тару вычерпывали, whole - какую несли
## целиком и с чем, hands - что видно в руках}. each - что ещё сделать в каждый миг; правда - хватит смотреть.
func _watch(t: Node, s: Squad, v: Vehicle, secs: float, each := Callable()) -> Dictionary:
	var was := _all(s)
	var r := {"bad": "", "gut": {}, "whole": {}, "hands": {}, "two": 0}
	var on := v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed" and p.data.has("st") and p.data.st.id in Tare.ALL).map(func(p: Build.Piece) -> Array: return [p, _kg(p.data.st)])
	var till := Time.get_ticks_msec() + int(secs * 1000.0)
	while not s.stowing.is_empty() and Time.get_ticks_msec() < till:
		await t.sec(0.1 * Engine.time_scale)
		if r.bad == "":
			r.bad = _same(was, _all(s))
		for q: Array in on:
			if is_instance_valid(v) and q[0] in v.parts and _kg(q[0].data.st) < float(q[1]) - 0.01:
				r.gut[q[0].data.st.id] = true
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null or q._steps.is_empty():
				continue
			var step: Dictionary = q._steps[0]
			if q._load.visible:
				r.hands[str(step.get("carry", ""))] = true
			for id: String in step.get("due", {}):
				if id in Tare.ALL:
					r.whole[id] = (step.due as Dictionary).duplicate()
		r.two = maxi(r.two, s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m)._load.visible).size())
		if each.is_valid() and each.call():
			break
	if r.bad == "":
		r.bad = _same(was, _all(s))
	return r


func _kg(st: Dictionary) -> float:
	return Items.weight(st)


func _clear(t: Node, s: Squad, boats: Array) -> void:
	s.stowing = {}
	for m: Dictionary in s.mates:
		if s.person(m):
			s._free(s.person(m))
		m.job = "stay"
	s.rowers.quit()
	for p: Build.Piece in Tare.standing(s):
		Tare.lift(p.id)
	s.store = {}
	for n: Node in G.loose.get_children():
		if n is LooseItem and Cargo.is_cargo((n as LooseItem).st.id):
			n.queue_free()
	for v: Variant in boats:
		if is_instance_valid(v):
			v.lost = true
			v.queue_free()
	await t.sec(0.6)


func _kinds(list: Array) -> Dictionary:
	var out := {}
	for p: Build.Piece in list:
		out[p.data.st.id] = int(out.get(p.data.st.id, 0)) + 1
	return out


# --- a


func _boat(t: Node, shots: bool) -> void:
	var v: Vehicle = A.new()._spawn_boat(c[1], c[2])
	await t.sec(2.0)
	var s: Squad = await _men(t, 3)
	_fill(v)
	Hold.heap(v, "stone", 9)
	var was := Stowage.things(v)
	print("    в шлюпке ", was)
	t.ok(Stowage.lay(s, true) == "", "взялись выгружать шлюпку")
	s.order({}, "stow", true)
	var n := [0]
	var r := await _watch(t, s, v, 200.0, func() -> bool:
		n[0] += 1
		if shots and n[0] in [60, 90, 120]:
			t.shot("unload_a%d" % n[0])
		return false)
	t.ok(s.stowing.is_empty() and not Stowage.laden(v), "шлюпка пуста: %s" % Stowage.things(v))
	t.ok(r.gut.is_empty(), "из тары на борту ничего не вычерпывали: %s" % str(r.gut.keys()))
	t.ok(r.whole.size() == 3 and int(r.whole.get("crate", {}).get("nails", 0)) == 40 and int(r.whole.get("keg", {}).get("bread", 0)) == 30 and int(r.whole.get("bale", {}).get("cloth", 0)) == 12, "ящик, бочонок и тюк несли целиком, каждый один человек: %s" % str(r.whole))
	t.ok(["crate", "keg", "bale"].all(func(k: String) -> bool: return r.hands.has(k)), "и в руках видно их же: %s" % str(r.hands.keys()))
	var on := _kinds(Tare.standing(s))
	t.ok(on == {"crate": 1, "keg": 1, "bale": 1}, "у склада стоит столько же тары: %s" % str(on))
	t.ok(_same(was, s.store.duplicate()) == "", "в запасе ровно то, что было: %s" % str(s.store))
	t.ok(r.bad == "", "и ни на миг ничего не пропало и не удвоилось %s" % r.bad)
	var near := Tare.standing(s)
	var tight := INF
	for i in near.size():
		for j in i:
			tight = minf(tight, G.flat(near[i].xf.origin - near[j].xf.origin).length())
	t.ok(tight > 0.7, "тара стоит рядом, а не друг в друге: %.2f м" % tight)
	if shots:
		var P := G.player
		await t.put(s.depot + Vector3(-6.0, 0.4, 3.0))
		await t.aim(s.depot + Vector3(-2.5, 0.4, 0))
		await t.sec(1.0)
		await t.shot("unload_camp")
		print("    ", t.names(), " ", P.global_position.snappedf(0.1))
	await _clear(t, s, [v])


# --- b


func _road(t: Node) -> void:
	var out: Vector3 = c[2]
	var v: Vehicle = A.new()._spawn_boat((c[1] as Vector3) + out * 4.0, out)
	var ship := Whole.spawn(Kinds.order("sloop"), Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z) + PI * 0.5), (c[1] as Vector3) + out * 24.0))
	await t.sec(2.0)
	ship.moored = true
	var s: Squad = await _men(t, 4)
	s.vessel = ship
	_fill(ship)
	_fill(ship)
	var size := Props.size("pallet")
	ship.attach("lashed", ship.global_transform * Transform3D(Basis.IDENTITY, Mate.on_deck(ship, Vector3(0, 0, -1.0)) + Vector3(0, size.y * 0.5, 0)), size, {"st": {"id": "pallet", "n": 1, "load": [{"id": "plank", "n": 14}]}, "ropes": 1})
	await t.sec(0.5)
	var was := Stowage.things(ship)
	var tare := _kinds(Tare.aboard(ship))
	print("    на судне ", was, " ", tare)
	t.ok(Stowage.lay(s, true) == "" and s.stowing.v == ship, "взялись разгружать судно на рейде")
	s.order({}, "stow", true)
	var trips := [0, ""]
	var r := await _watch(t, s, ship, 420.0, func() -> bool:
		var leg := str(s.stowing.get("leg", ""))
		if leg != trips[1]:
			trips[0] += 1 if leg == "there" else 0
			trips[1] = leg
			print("      ", leg, " в шлюпке ", _kinds(Tare.aboard(v)), " ", Stowage.things(v), " на судне ", _kinds(Tare.aboard(ship)))
		return false)
	t.ok(s.stowing.is_empty() and not Stowage.laden(ship) and not Stowage.laden(v), "судно и шлюпка пусты, ходок %d: %s, %s" % [trips[0], Stowage.things(ship), Stowage.things(v)])
	t.ok(r.gut.is_empty(), "в трюме ничего не вычерпывали: %s" % str(r.gut.keys()))
	var on := _kinds(Tare.standing(s))
	t.ok(on == tare, "у склада вся тара с судна: %s" % str(on))
	t.ok(_same(was, s.store.duplicate()) == "", "и весь запас: %s %s" % [str(s.store), _same(was, s.store.duplicate())])
	t.ok(r.bad == "", "по дороге ничего не пропало и не удвоилось %s" % r.bad)
	# Ничего целиком не входит: лодка без мест. Не кружат впустую, а возят иначе.
	s.vessel = null
	await _clear(t, s, [v, ship])


# --- l


## Команда сошла на берег, её шлюпки лежат на песке: груз с судна возят они, см. Lighter.
func _crew(t: Node) -> void:
	var P := G.player
	var out: Vector3 = c[2]
	var far := out * 24.0
	while Pilot.depth((c[1] as Vector3) + far) < 2.6 and far.length() < 46.0:
		far += out * 2.0
	var ship := Shipwright.spawn("brig", Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z) + PI * 0.5), (c[1] as Vector3) + far + Vector3(0, 0.3, 0)), 3)
	await t.sec(3.0)
	ship.moored = true
	G.folk.squad.mates.clear()
	G.folk.squad.depot = Vector3.INF
	var s := G.folk.crew
	s.vessel = ship
	s._vessel_at = ship.global_position
	s.mates.clear()
	var O: RefCounted = load("res://tests/run_orders.gd").new()
	O._hire(s, G.folk.around(P.global_position, 3)[0], 7)
	# Что стояло на судне с верфи, убираем: считать будем только своё.
	for p: Build.Piece in ship.parts.filter(func(e: Build.Piece) -> bool: return e.fix == "lashed" and e.data.has("st") and Cargo.is_cargo(e.data.st.id)):
		ship.detach(p)
	P.set_physics_process(false)
	P.global_position = ship.global_position + Vector3(0, 9, 0)
	await t.sec(4.0)
	print("    ", s.command("shore"))
	Engine.time_scale = 3.0
	await t.till(func() -> bool:
		P.global_position = ship.global_position + Vector3(0, 9, 0)
		G.sky.time = floorf(G.sky.time) + 0.45
		return not s.boats.is_empty() and s.boats.all(func(l: Lighter) -> bool: return l._step == "land"), 120.0)
	t.ok(not s.boats.is_empty() and s.boats.all(func(l: Lighter) -> bool: return l._step == "land") and s.offshore(), "команда на берегу, шлюпок %d, судно на рейде" % s.boats.size())
	_fill(ship)
	_fill(ship)
	var tare := _kinds(Tare.aboard(ship))  # ящик игрока ниже сюда не входит: лагерным он не станет
	var mine := {"id": "crate", "n": 1, "own": "me", "load": [{"id": "axe_stone", "n": 1, "d": 0.4}, {"id": "coin", "n": 7}]}
	Hold.more(ship, "crate", {"st": mine, "ropes": 1})
	var was := Stowage.things(ship)
	P.global_position = (c[0] as Vector3) + Vector3(0, 6, 0)
	print("    на судне ", was, " ", _kinds(Tare.aboard(ship)))
	t.ok(Stowage.lay(s, true) == "" and s.stowing.get("boats", false), "взялись разгружать: возят шлюпки команды")
	s.order({}, "stow", true)
	var r := await _watch(t, s, ship, 260.0, func() -> bool:
		G.sky.time = floorf(G.sky.time) + 0.45
		for m: Dictionary in s.mates:
			m.fed = G.sky.time
		return false)
	Engine.time_scale = 1.0
	t.ok(s.stowing.is_empty() and not Stowage.laden(ship) and s.boats.all(func(l: Lighter) -> bool: return not l.laden()), "судно разгружено: %s, в шлюпках %s" % [Stowage.things(ship), str(s.boats.map(func(l: Lighter) -> Dictionary: return l.all_in()))])
	t.ok(r.gut.is_empty(), "в трюме ничего не вычерпывали: %s" % str(r.gut.keys()))
	var on := _kinds(Tare.standing(s))
	t.ok(on == tare, "у склада вся тара с судна: %s" % str(on))
	was.erase("axe_stone")
	was.erase("coin")
	var got := s.store.duplicate()
	t.ok(was.keys().all(func(k: String) -> bool: return int(got.get(k, 0)) == int(was[k])) and not got.has("coin") and not got.has("axe_stone"), "запас на месте, а чужого в нём нет: %s" % str(got))
	t.ok(r.bad == "", "по дороге ничего не пропало и не удвоилось %s" % r.bad)
	var box := _loose(func(st: Dictionary) -> bool: return Ration.his(st))
	t.ok(box.size() == 1 and box[0].st.load.size() == 2 and absf(float(box[0].st.load[0].get("d", 1.0)) - 0.4) < 0.01 and G.flat(box[0].global_position - s.depot).length() < Tare.YARD + 0.5, "ящик игрока привезли и поставили у склада нетронутым: %s" % str(box.map(func(b: LooseItem) -> Dictionary: return b.st)))
	for l: Lighter in s.boats.duplicate():
		l._drop()
	await _clear(t, s, [ship])
	s.vessel = null
	s.ashore = false
	for m: Dictionary in s.mates:
		if s.person(m):
			var q := s.person(m)
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.depot = Vector3.INF
	P.set_physics_process(true)
	await _ashore(t)


# --- c


func _loose(ok: Callable) -> Array:
	return G.loose.get_children().filter(func(n: Node) -> bool: return n is LooseItem and not n.is_queued_for_deletion() and Cargo.is_cargo((n as LooseItem).st.id) and ok.call((n as LooseItem).st))


## Игрок сам снимает ящик со шлюпки отряда: подходит, отвязывает, взваливает. Отдаёт то, что на плече.
func _takes(t: Node, v: Vehicle, kind: String) -> Dictionary:
	var P := G.player
	_fill(v, {}, kind)
	await t.sec(0.3)
	var p: Build.Piece = v.parts.filter(func(e: Build.Piece) -> bool: return e.fix == "lashed" and e.data.st.id == kind)[0]
	t.hold("")
	var at := v.global_transform * p.xf.origin
	var side := (v.global_basis.x * Vector3(1, 0, 1)).normalized()
	side *= 1.0 if side.dot((c[0] as Vector3) - at) > 0.0 else -1.0
	var by := at + side * (v._wide * 0.5 + 0.7)
	by.y = maxf(G.world.top(by.x, by.z), v.global_position.y - 0.7)
	await t.put(by + Vector3(0, 0.3, 0))
	await t.aim(v.global_transform * (p.xf.origin + Vector3(0, p.size.y * 0.3, 0)))
	print("    в шлюпке: ", t.names().replace("\n", " / "))
	if not await t.do("Отвязать"):
		Cargo.untie(p)
	await t.sec(0.8)
	var b: Array = _loose(func(st: Dictionary) -> bool: return st.id == kind)
	t.ok(b.size() == 1, "отвязал: %d" % b.size())
	if b.is_empty():
		return {}
	await t.aim((b[0] as LooseItem).global_position + Vector3(0, 0.15, 0))
	var label := G.player.acts.label
	t.ok(label.contains("отряда") and not label.contains("Твой"), "на нём написано, что он отрядный: %s" % t.names().replace("\n", " / "))
	t.ok(t.has_act("Взять себе") >= 0, "и его можно взять себе")
	if not await t.do("Взвалить"):
		print("    прицел мимо: берём вызовом")
		Ration.share(b[0].st, Tare.under(b[0]))
		P.acts.shoulder(b[0].st)
		b[0].queue_free()
	await t.sec(0.3)
	return P.bag.hand()


## Поставить с плеча на землю в этом месте.
func _sets(t: Node, at: Vector3) -> LooseItem:
	var P := G.player
	var d := ((c[0] as Vector3) - at) * Vector3(1, 0, 1)
	d = d.normalized() if d.length() > 0.5 else Vector3.RIGHT
	await t.put(t.ground(at.x + d.x * 1.9, at.z + d.z * 1.9) + Vector3(0, 0.3, 0))
	await t.aim(t.ground(at.x, at.z))
	print("    ставит в ", t.ground(at.x, at.z).snappedf(0.1), " из ", P.global_position.snappedf(0.1), ": ", t.names().replace("\n", " / "))
	if not await t.do("Поставить"):
		var st := P.bag.hand()
		P.bag.slots[P.bag.sel] = {}
		P.bag.touch()
		G.loose.spawn(st, Transform3D(Basis.IDENTITY, t.ground(at.x, at.z) + Vector3(0, 0.5, 0)), Vector3.ZERO)
	await get_frame(t)
	var all: Array = _loose(func(_st: Dictionary) -> bool: return true)
	all.sort_custom(func(x: LooseItem, y: LooseItem) -> bool: return x.global_position.distance_to(at) < y.global_position.distance_to(at))
	return all[0] if not all.is_empty() else null


func get_frame(t: Node) -> void:
	await t.get_tree().process_frame


func _helps(t: Node) -> void:
	var v: Vehicle = A.new()._spawn_boat(c[1], c[2])
	await t.sec(2.0)
	var s: Squad = await _men(t, 2)
	for m: Dictionary in s.mates:
		m.job = "stay"
	var out: Vector3 = c[2]
	var st := await _takes(t, v, "crate")
	t.ok(st.get("id", "") == "crate" and not Ration.his(st), "взвалил, а он всё равно не его: %s" % str(st))
	# У самого склада.
	G.told.clear()
	await _sets(t, s.depot - out.cross(Vector3.UP) * 3.4)
	var t0 := Time.get_ticks_msec()
	var ok: bool = await t.till(func() -> bool: return s.count("nails") == 40, 6.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	t.ok(ok and took < 3.5, "поставил у склада - в общем запасе через %.1f с: %s" % [took, str(s.store)])
	t.ok(_kinds(Tare.standing(s)) == {"crate": 1} and _loose(func(_e: Dictionary) -> bool: return true).is_empty(), "а ящик стоит как лагерный: %s" % str(_kinds(Tare.standing(s))))
	t.ok(Array(G.told).any(func(x: String) -> bool: return x.contains("в общий запас")), "и об этом сказали")
	# Поодаль: люди ждут без дела, донести должны сами и целиком.
	var far := _level(s, 20.0)
	await _takes(t, v, "keg")
	await _sets(t, far)
	print("    бочонок в %.0f м от склада, склад %s, место %s, лежит %s" % [G.flat(far - s.depot).length(), s.depot.snappedf(0.1), far.snappedf(0.1), str(_loose(func(_e: Dictionary) -> bool: return true).map(func(b: LooseItem) -> Array: return [b.st.id, b.global_position.snappedf(0.1), Tare.ready(b), b._wet, b.linear_velocity.length()]))])
	await t.put(t.ground(far.x + 3.0, far.z + 6.0) + Vector3(0, 0.3, 0))
	var whole := {}
	ok = await t.till(func() -> bool:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not q._steps.is_empty() and q._steps[0].get("due", {}).has("keg"):
				whole.merge(q._steps[0].due, true)
		return s.count("bread") == 30, 90.0)
	t.ok(ok and int(whole.get("bread", 0)) == 30, "бочонок в стороне донесли целиком: %s, в запасе %s" % [str(whole), str(s.store)])
	t.ok(int(_kinds(Tare.standing(s)).get("keg", 0)) == 1 and _loose(func(_e: Dictionary) -> bool: return true).is_empty(), "и стоит он у склада: %s" % str(_kinds(Tare.standing(s))))
	# Взял себе: больше не трогают, где бы ни стоял.
	await _takes(t, v, "bale")
	var b: LooseItem = await _sets(t, far)
	await t.sec(1.0)
	await t.aim(b.global_position + Vector3(0, b.size().y * 0.3, 0))
	print("    тюк в ", b.global_position.snappedf(0.1), ", игрок в ", G.player.global_position.snappedf(0.1), ": ", t.names().replace("\n", " / "))
	var pressed: bool = await t.do("Взять себе")
	await t.sec(0.3)
	t.ok(pressed and is_instance_valid(b) and Ration.his(b.st) and Ration.title(b.st) == "Твой тюк", "«Взять себе»: %s" % t.names().replace("\n", " / "))
	await t.put(t.ground(far.x + 3.0, far.z + 6.0) + Vector3(0, 0.3, 0))
	for m: Dictionary in s.mates:
		m.job = "own"
	await t.sec(25.0)
	t.ok(is_instance_valid(b) and not b.is_queued_for_deletion() and int(Tare.inside(b.st).get("cloth", 0)) == 12 and s.count("cloth") == 0, "тюк игрока стоит, где стоял, и полон: %s" % (str(b.st) if is_instance_valid(b) else "пропал"))
	if is_instance_valid(b):
		b.global_position = s.depot + out.cross(Vector3.UP) * 3.6 + Vector3(0, 0.6, 0)
		b.wake()
		await t.sec(6.0)
		t.ok(is_instance_valid(b) and Ration.his(b.st) and s.count("cloth") == 0, "и у самого склада он его")
	# Еда и материал, положенные у склада россыпью, тоже в запас, а ношеный топор - нет.
	for q: Array in [[{"id": "apple", "n": 5}, 3.4], [{"id": "axe_stone", "n": 1, "d": 0.5}, 4.2]]:
		var at: Vector3 = t.ground(s.depot.x + float(q[1]), s.depot.z + 2.5)
		G.loose.spawn(q[0], Transform3D(Basis.IDENTITY, at + Vector3(0, 0.3, 0)), Vector3.ZERO)
	await t.put(t.ground(s.depot.x - 9.0, s.depot.z) + Vector3(0, 0.3, 0))
	ok = await t.till(func() -> bool: return s.count("apple") == 5, 90.0)
	t.ok(ok and s.count("axe_stone") == 0, "яблоки у склада прибрали, топор не тронули: %s" % str(s.store))
	await _clear(t, s, [v])


## Ровное сухое место примерно в стольких метрах от склада: вдоль берега, если за ним гора.
func _level(s: Squad, r: float) -> Vector3:
	var best := s.depot - (c[2] as Vector3) * r
	var least := INF
	for k: float in [0.0, -2.0, 2.0, -4.0, 4.0, -6.0]:
		for i in 48:
			var d := Vector3(cos(i * TAU / 48.0), 0, sin(i * TAU / 48.0))
			var p := s.depot + d * (r + k)
			p.y = G.world.top(p.x, p.z)
			if G.world.water_level(p.x, p.z) > -900.0 or not Person.fits(p + Vector3(0, 0.1, 0)):
				continue
			var steep := absf(p.y - s.depot.y) * 0.1
			for j in 8:
				var e := p + Vector3(cos(j * TAU / 8.0), 0, sin(j * TAU / 8.0)) * 2.0
				steep = maxf(steep, absf(G.world.top(e.x, e.z) - p.y) + (9.0 if G.world.water_level(e.x, e.z) > -900.0 else 0.0))
			if steep < least - 0.1:
				least = steep
				best = p
	print("    место в стороне ", best.snappedf(0.1), ", уклон %.2f" % least)
	return best


# --- d


func _own(t: Node) -> void:
	var v: Vehicle = A.new()._spawn_boat(c[1], c[2])
	await t.sec(2.0)
	var s: Squad = await _men(t, 2)
	await _ashore(t)
	var mine := {"id": "crate", "n": 1, "own": "me", "load": [{"id": "axe_stone", "n": 1, "d": 0.4}, {"id": "coin", "n": 7}]}
	var hid := {"id": "keg", "n": 1, "own": "me", "priv": true, "load": [{"id": "coin", "n": 30}]}
	var all := {"id": "bale", "n": 1, "load": [{"id": "cloth", "n": 12}]}
	for st: Dictionary in [mine, hid, all]:
		Hold.more(v, st.id, {"st": st.duplicate(true), "ropes": 1})
	t.ok(Stowage.lay(s, true) == "", "взялись выгружать шлюпку с ящиком игрока")
	s.order({}, "stow", true)
	var seen := [false, ""]
	var r := await _watch(t, s, v, 120.0, func() -> bool:
		# Записали, пока его ящик на плече: в запись он идёт целиком и его, а не отрядным.
		if not seen[0] and s.mates.any(func(m: Dictionary) -> bool: return s.person(m) != null and not s.person(m)._steps.is_empty() and not (s.person(m)._steps[0].get("his", []) as Array).is_empty()):
			seen[0] = true
			var d := s.save()
			seen[1] = "%s, тара отряда %s, монет в запасе %d" % [str(d.his), str(d.tare), int(d.store.get("coin", 0))]
			t.ok((d.his as Array).size() == 1 and Ration.his(d.his[0]) and (d.his[0].load as Array).size() == 2 and int(d.store.get("coin", 0)) == 0 and int(d.tare.get("crate", 0)) == 0, "в записи ящик игрока, что на плече, так и его: %s" % seen[1])
		return false)
	t.ok(seen[0], "ящик игрока несли на плече")
	t.ok(s.stowing.is_empty() and r.bad == "", "разгрузили, ничего не пропало %s" % r.bad)
	var box := _loose(func(st: Dictionary) -> bool: return Ration.his(st))
	t.ok(box.size() == 1 and box[0].st.id == "crate" and Ration.title(box[0].st) == "Твой ящик" and G.flat(box[0].global_position - s.depot).length() < Tare.YARD + 0.5, "его ящик стоит у склада и остался его: %s" % str(box.map(func(b: LooseItem) -> String: return Ration.title(b.st))))
	if not box.is_empty():
		var load: Array = box[0].st.load
		t.ok(load.size() == 2 and absf(float(load[0].get("d", 1.0)) - 0.4) < 0.01 and int(load[1].n) == 7, "и в нём всё, как было: %s" % str(load))
	t.ok(s.count("coin") == 0 and s.count("axe_stone") == 0 and s.count("cloth") == 12, "в запас ушло только общее: %s" % str(s.store))
	var left := v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed").map(func(p: Build.Piece) -> Dictionary: return p.data.st)
	t.ok(left.size() == 1 and Ration.private(left[0]) and int(left[0].load[0].n) == 30, "отмеченный «Личное» остался в шлюпке: %s" % str(left))
	for m: Dictionary in s.mates:
		m.job = "own"
	await t.sec(20.0)
	t.ok(box.size() == 1 and is_instance_valid(box[0]) and Ration.his(box[0].st) and (box[0].st.load as Array).size() == 2, "прибирая лагерь, его не трогают")
	# Загрузили запись, где его ящик был на плече.
	s._his = [mine.duplicate(true)]
	for b: LooseItem in box:
		b.queue_free()
	await t.sec(3.0)
	box = _loose(func(st: Dictionary) -> bool: return Ration.his(st))
	t.ok(s._his.is_empty() and box.size() == 1 and int(Tare.inside(box[0].st).get("coin", 0)) == 7, "после загрузки он стоит у склада: %d" % box.size())
	# Игрок забрал ящик, пока за ним шли: идущий возвращается с пустыми руками и в запас ничего не попадает.
	s.store = {}
	Hold.more(v, "crate", {"st": {"id": "crate", "n": 1, "load": [{"id": "nails", "n": 40}]}, "ropes": 1})
	t.ok(Stowage.lay(s, true) == "", "взялись за ещё один ящик")
	s.order({}, "stow", true)
	await t.till(func() -> bool: return s.mates.any(func(m: Dictionary) -> bool: return s.person(m) != null and not s.person(m)._steps.is_empty() and s.person(m)._steps[0].has("his")), 20.0)
	var p: Build.Piece = v.parts.filter(func(e: Build.Piece) -> bool: return e.fix == "lashed" and e.data.st.id == "crate")[0]
	v.detach(p)
	Hold._seen.clear()
	var ghost := [false]
	await t.till(func() -> bool:
		for m: Dictionary in s.mates:
			ghost[0] = ghost[0] or s.person(m) != null and s.person(m)._load.visible
		return s.stowing.is_empty(), 60.0)
	t.ok(s.stowing.is_empty() and not ghost[0] and s.count("nails") == 0, "ящик забрали у него из-под носа: ничего не несёт, в запасе %s" % str(s.store))
	await _clear(t, s, [v])


# --- e


func _saved(t: Node, seed_v: int) -> void:
	var v: Vehicle = A.new()._spawn_boat(c[1], c[2])
	await t.sec(2.0)
	var s: Squad = await _men(t, 3)
	await _ashore(t)
	_fill(v)
	_fill(v)
	var was := _all(s)
	t.ok(Stowage.lay(s, true) == "", "взялись выгружать")
	s.order({}, "stow", true)
	var got: bool = await t.till(func() -> bool:
		var held := s.in_hand()
		return Tare.ALL.any(func(k: String) -> bool: return held.has(k)) and not Tare.standing(s).is_empty(), 90.0)
	t.ok(got, "пишем посреди дела: в руках %s, у склада %s, в шлюпке %s" % [str(s.in_hand()), str(_kinds(Tare.standing(s))), str(_kinds(Tare.aboard(v)))])
	var asked := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.has("asked")).size()
	t.ok(asked == 0, "на самой таре пометок «за ней пошли» нет: %d" % asked)
	var dir := Saver.create("Разгрузка", seed_v)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	G.saver.path = ""
	t.P = null
	await t.game.dispose()
	await t.sec(0.3)
	await t.begin(seed_v, dir, rules)
	G.opt.tips = false
	await _settle(t)
	s = G.folk.squad
	await t.till(func() -> bool: return s._stand.is_empty() and s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), 30.0)
	await t.sec(3.0)
	var now := _all(s)
	t.ok(_same(was, now) == "", "после загрузки всё то же: %s" % _same(was, now))
	print("    у склада ", _kinds(Tare.standing(s)), ", запас ", s.store)
	# И разгрузку доводят до конца.
	t.ok(Stowage.lay(s, true) == "", "взялись снова")
	s.order({}, "stow", true)
	await t.till(func() -> bool: return s.stowing.is_empty(), 120.0)
	t.ok(s.stowing.is_empty() and _kinds(Tare.standing(s)) == {"crate": 2, "keg": 2, "bale": 2} and int(s.count("bread")) >= 56, "довели до конца: у склада %s, запас %s" % [str(_kinds(Tare.standing(s))), str(s.store)])
	G.saver.path = ""
	Saver.erase(dir)
