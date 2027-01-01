extends RefCounted
## Кухня отряда: готовят на костре игрока с вертелом (s), голом (b), на потухшем и на куче дров (p), места заняты - ждут (w),
## восемь ртов - один костёр (e), двадцать - второй на расстоянии (t), снимают лагерь - костёр залит (x),
## туша целиком на вертеле и куски голодным (r), охотник приносит тушу (h), что едят, то и в руках (d), при мясе в запасе ягоды не трогают, и счёт еды один (m).

var P: Player
var s: Squad
var o: Vector3


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "sbpwetxrhdm"
	P = G.player
	s = G.folk.squad
	o = await Y._flat(t)
	await t.stand(o + Vector3(0, 0.4, 0))
	for c: String in only:
		await call("_" + c, t)
		await _clean(t)


func _clean(t: Node) -> void:
	for m: Dictionary in s.mates.duplicate():
		var q := s.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.mates.clear()
	s.camp = {}
	s.store = {}
	for f in G.fires.list.duplicate():
		if f.global_position.distance_to(o) < 60.0:
			G.fires.drop(f)
	for n: Node in G.loose.get_children():
		n.queue_free()
	await t.sec(0.3)


## Лагерь без шалашей: проверяется только кухня.
func _band(t: Node, n: int, store: Dictionary) -> void:
	G.sky.time = floorf(G.sky.time) + 0.40
	var v: Dictionary = load("res://tests/run_towns.gd").alive(8)
	for i in n:
		s.mates.append({"village": v.id, "index": 40 + i, "name": "Мирон%d" % i, "trade": "cook" if i == 0 else "guard", "role": "", "job": "own", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(o), "post": G.arr(o + Vector3(18, 0, 0)), "since": G.sky.time, "near": G.sky.time})
	s.camp = {"at": o, "huts": 99, "ids": [], "fire": true, "slung": true}
	s.depot = t.ground(o.x + 4.0, o.z - 2.0)
	s.store = store.merged({"arrow": 9})
	s.feast._hot = 0  # прежние повара могли не дожарить: их порций уже не будет
	await t.sec(1.2)


func _fires() -> Array:
	return G.fires.list.filter(func(f: Fire) -> bool: return not f.folk and f.global_position.distance_to(o) < 40.0)


## Жареного всего: на складе и на столе.
func _ready() -> int:
	return s.count("meat_cooked") + s.feast.dish.reduce(func(n: int, e: Array) -> int: return n + (int(e[1]) if e[0] == "meat_cooked" else 0), 0)


## Ждать, пока сготовят want кусков; отдаёт, что делал повар.
func _watch(t: Node, want: int, limit := 70.0) -> Dictionary:
	var seen := {"most": 0, "fires": 0, "done": 0}
	var ready := [_ready()]
	Engine.time_scale = 3.0
	await t.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.5)
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and q._on and not q._steps.is_empty():
				seen[q._steps[0].do] = true
		for f: Fire in _fires():
			seen.most = maxi(seen.most, f.slots.size())
		seen.fires = maxi(seen.fires, _fires().size())
		seen.done += maxi(0, _ready() - ready[0])
		ready[0] = _ready()
		return _ready() >= want, limit)
	Engine.time_scale = 1.0
	return seen


func _made(kind: String, on: String, fuel: float, lit: bool, at: Vector3) -> Fire:
	var f := G.fires.make(at, kind)
	f.on = on
	f.fuel = fuel
	f.rebuild()
	if lit:
		f.ignite()
		f.set_meta("hero", true)
	return f


## Костёр игрока с вертелом горит: повар идёт к нему.
func _s(t: Node) -> void:
	var f := _made("campfire", "spit", 400.0, true, t.ground(o.x + 9.0, o.z + 6.0))
	await _band(t, 3, {"meat": 5, "log": 4})
	await t.put(f.global_position + Vector3(3, 0.6, 0))
	var w := await _watch(t, 4)
	await t.sec(4.0)
	t.ok(_ready() == 4 and s.count("meat") == 1, "готовит на костре игрока на троих и на него самого: %d из 5, на вертеле до %d" % [_ready(), w.most])
	t.ok(w.fires == 1, "нового костра нет: огней %d" % w.fires)
	await t.sec(4.0)
	t.ok(f.lit, "игрок у огня - его не гасят")


## Голый, потухший, с горой золы, без дров.
func _b(t: Node) -> void:
	var f := _made("campfire", "", 0.0, false, t.ground(o.x + 6.0, o.z + 6.0))
	f.ash = 4
	await _band(t, 3, {"meat": 6, "log": 3})
	await t.put(o + Vector3(24, 0.6, 0))
	var w := await _watch(t, 4)
	t.ok(_ready() == 4 and w.fires == 1, "потухший голый костёр довели до дела: готово %d, огней %d" % [_ready(), w.fires])
	t.ok(f.on == "spit" and s.count("log") < 3, "поставили вертел и подложили своих дров: брёвен осталось %d" % s.count("log"))
	t.ok(w.has("rake") and s.count("ash") >= 4, "золу сперва выгребли в запас: %d" % s.count("ash"))
	# Все отошли, светло: притушить и прибрать.
	await t.till(func() -> bool: return not f.lit and f.coals <= 0.0 and f.ash == 0, 30.0)
	if f.lit or f.coals > 0.0 or f.ash > 0:
		print("    нужен %s, занят %s, брошен %s, дров %.0f, до игрока %.0f м, сырьё %s" % [Kitchen.needed(f, null, s), Kitchen.held(f), f.has_meta("spent"), f.fuel, f.global_position.distance_to(P.global_position), Kitchen._raw(s)])
		for m: Dictionary in s.mates:
			var q := s.person(m)
			print("      %s: %s" % [m.trade, "%s, до огня %.1f м, дела %s, отдых %.0f, ест %.0f" % [q.state, q.global_position.distance_to(f.global_position), q._steps.map(func(e: Dictionary) -> String: return str(e.do)), (q.brain as Mate)._rest, q._dine] if q else "нет"])
	t.ok(not f.lit and f.coals <= 0.0 and f.ash == 0, "отстряпал, у огня никого - залил и выгреб: горит %s, угли %.0f, зола %d" % [f.lit, f.coals, f.ash])


func _p(t: Node) -> void:
	var f := _made("pile", "", 120.0, false, t.ground(o.x + 5.0, o.z - 7.0))
	await _band(t, 2, {"meat": 4, "log": 2})
	await t.put(o + Vector3(24, 0.6, 0))
	var w := await _watch(t, 3)
	t.ok(_ready() == 3 and w.fires == 1 and f.on == "spit", "сложенные дрова стали костром с вертелом: готово %d, огней %d" % [_ready(), w.fires])


## Вертел занят едой игрока: ждут, второго не разводят; освободился - готовят.
func _w(t: Node) -> void:
	var f := _made("campfire", "spit", 900.0, true, t.ground(o.x + 6.0, o.z + 4.0))
	for i in 6:
		f.put({"id": "meat_smoked", "n": 1})
	await _band(t, 3, {"meat": 3, "log": 3})
	await t.put(f.global_position + Vector3(3, 0.6, 0))
	var w := await _watch(t, 1, 24.0)
	print("    повар: ", s.mates.map(func(m: Dictionary) -> String: return "%s %s %s" % [m.trade, s.person(m).state, s.person(m)._steps.map(func(e: Dictionary) -> String: return e.do)] if s.person(m) else "нет"), ", дела ", w, ", мест занято ", f.slots.size(), ", в запасе ", s.store)
	t.ok(w.fires == 1 and w.has("wait") and f.slots.size() == 6, "место занято едой игрока: повар ждёт рядом, огней %d" % w.fires)
	while f.slots.size() > 3:
		f.take(0)
	w = await _watch(t, 3)
	t.ok(_ready() == 3 and f.slots.size() == 3 and w.fires == 1, "освободилось три места - готовит рядом с твоей едой: %d, твоих кусков %d" % [_ready(), f.slots.size()])


func _e(t: Node) -> void:
	var f := _made("campfire", "spit", 300.0, false, o)
	await _band(t, 8, {"meat": 12, "log": 6})
	s.mates[1].trade = "cook"
	await t.put(o + Vector3(24, 0.6, 0))
	var w := await _watch(t, 9, 110.0)
	t.ok(_ready() == 9 and w.fires == 1, "восемь человек, два повара: один костёр, готово %d, огней %d" % [_ready(), w.fires])
	t.ok(is_instance_valid(f) and w.most == 6, "в закладке до шести кусков: %d" % w.most)


func _t(t: Node) -> void:
	_made("campfire", "spit", 300.0, false, o)
	G.build.add("bedroll", Transform3D(Basis.IDENTITY, t.ground(o.x + 4.5, o.z) + Vector3(0, 0.07, 0)), Items.get_def("bedroll").part.size, {"tent": 1}, true)
	await _band(t, 20, {"meat": 24, "log": 8})
	await t.put(o + Vector3(24, 0.6, 0))
	for i in 3:
		s.mates[i].trade = "cook"
	var w := await _watch(t, 20, 130.0)
	var gap := 1e9
	var bed := 1e9
	var all := _fires()
	for i in all.size():
		bed = minf(bed, all[i].global_position.distance_to(o + Vector3(4.5, 0, 0)))
		for j in i:
			gap = minf(gap, (all[i] as Fire).global_position.distance_to(all[j].global_position))
	print("    костры: ", all.map(func(f: Fire) -> String: return "%s на %s горит %s, угли %.0f, кусков %d, до середины %.1f" % [f.kind, f.on, f.lit, f.coals, f.slots.size(), f.global_position.distance_to(o)]), " люди ", s.mates.slice(0, 5).map(func(m: Dictionary) -> String: return "%s %s" % [m.trade, s.person(m)._steps.map(func(e: Dictionary) -> String: return e.do) if s.person(m) else "нет"]))
	t.ok(w.fires == 2, "двадцать ртов: костров %d" % w.fires)
	t.ok(gap >= Kitchen.GAP and bed >= Kitchen.GAP - 0.2, "не впритирку: между кострами %.1f м, до лежанки %.1f м" % [gap, bed])
	# Часть уже съели, а повар тем временем добыл ещё: считают, сколько кусков сняли с огня готовыми.
	var made: int = w.done
	t.ok(made >= 20, "сготовили %d" % made)


func _x(t: Node) -> void:
	await _band(t, 3, {"meat": 0, "log": 2})
	_made("campfire", "spit", 300.0, true, o)
	var own := _made("campfire", "", 300.0, true, t.ground(o.x - 9.0, o.z))
	var stops := G.folk.exodus.stops.size()
	s.strike_camp()
	await t.sec(0.3)
	t.ok(G.fires.list.all(func(f: Fire) -> bool: return f.folk or f.global_position.distance_to(o) > 1.0), "лагерь снят - костёр залит")
	t.ok(G.folk.exodus.stops.size() == stops + 1, "осталось кострище")
	t.ok(is_instance_valid(own) and own.lit, "костёр игрока в стороне не тронут")


## Туша у лагеря: повар снимает шкуру, несёт на плече, жарит целиком и режет голодным.
func _r(t: Node) -> void:
	_made("campfire", "", 0.0, false, o)
	await _band(t, 5, {"log": 5})
	s.store.erase("bread")
	for i in range(1, 5):
		s.mates[i].fed = G.sky.time - Squad.MEAL * 0.8
	await t.put(o + Vector3(24, 0.6, 0))
	var kind := "deer"
	print("    олень на вертел: ", Kitchen.fits(kind), ", длина ", G.meta.animals[kind].len, ", лось ", G.meta.animals.get("moose", {}).get("len", 0), ", кабан ", G.meta.animals.get("boar", {}).get("len", 0))
	G.fauna.lay({"id": "carcass", "n": 1, "kind": kind, "bare": false, "meat": 6, "kg": 30.0, "grown": 1.0, "age": 2.0}, t.ground(o.x + 7.0, o.z + 5.0) + Vector3(0, 0.1, 0))
	var box := {"back": false, "spit": false, "roast": false, "hand": {}}
	Engine.time_scale = 3.0
	await t.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.6)
		var q := s.person(s.mates[0])
		if q and q._prey != null and q._load.visible:
			box.back = true
		if not box.roast:
			for i in range(1, 5):
				s.mates[i].fed = G.sky.time - Squad.MEAL * 0.8  # проголодались к мясу, а не раньше: с голоду ушли бы по ягоды
		for f: Fire in _fires():
			if not f.slots.is_empty() and f.slots[0].st.has("kind"):
				box.spit = true
				box.roast = box.roast or f.slots[0].st.id == "roast"
		for m: Dictionary in s.mates:
			var p := s.person(m)
			if p and p._dine > 0.0:
				box.hand[m.name] = p._food
		return box.roast and _fires().all(func(f: Fire) -> bool: return f.slots.is_empty()), 90.0)
	Engine.time_scale = 1.0
	var fed: int = s.mates.filter(func(m: Dictionary) -> bool: return G.sky.time - float(m.fed) < Squad.MEAL * 0.6).size()
	t.ok(box.back and box.spit and box.roast, "нёс на плече %s, на вертеле целиком %s, прожарил %s" % [box.back, box.spit, box.roast])
	t.ok(fed >= 4 and (box.hand as Dictionary).values().count("meat_cooked") >= 3, "голодные едят жареное мясо: сыты %d, в руках %s" % [fed, box.hand])
	t.ok(s.count("meat_cooked") > 0 and s.count("hide") > 0 and s.count("bone") > 0, "остальное в запас: мяса %d, шкур %d, костей %d" % [s.count("meat_cooked"), s.count("hide"), s.count("bone")])
	t.ok(_fires().size() == 1, "на том же костре: огней %d" % _fires().size())


## Охотник приносит небольшого зверя целиком, крупного разделывает на месте.
func _h(t: Node) -> void:
	await _band(t, 2, {"arrow": 9})
	s.mates[0].trade = "hunt"
	s.mates[1].trade = "cook"  # целиком несут тому, кто зажарит
	s.store = {"log": 2}
	await t.put(o + Vector3(20, 0.6, 0))
	for c in G.fauna.list.duplicate():
		G.fauna.list.erase(c)
		c.queue_free()
	await t.till(func() -> bool: return s.person(s.mates[0]) != null, 10.0)
	var q := s.person(s.mates[0])
	var deer := G.fauna.add("deer", t.ground(o.x + 16.0, o.z + 4.0))
	deer.hp = 1.0
	var back := [false]
	Engine.time_scale = 2.0
	var ok: bool = await t.till(func() -> bool:
		if not is_instance_valid(q):
			q = s.person(s.mates[0]) if not s.mates.is_empty() else null
		if q == null:
			return false
		if q._steps.is_empty():
			q._steps = s.victual.hunt(q)
			q._on = false
			q._left = 0.0
		back[0] = back[0] or q._prey != null and q._load.visible
		return G.fauna.list.any(func(c: Creature) -> bool: return c.dead and c.has_meta("laid") and c.global_position.distance_to(s.depot) < 5.0), 60.0)
	Engine.time_scale = 1.0
	if not ok or not back[0]:
		print("    сказано: %s, людей %s" % [G.told.slice(-8), s.mates.map(func(m: Dictionary) -> Array: return [m.job, m.at, m.get("haul_away"), m.get("foray")])])
		print("    охотник: %s, туш %s" % ["нет тела" if not is_instance_valid(q) else "%s, шаги %s, до склада %.0f м, в руках %s" % [q.state, q._steps.map(func(e: Dictionary) -> String: return e.do), q.global_position.distance_to(s.depot), q._load.visible],
			G.fauna.list.filter(func(c: Creature) -> bool: return c.dead or c.kind == "deer").map(func(c: Creature) -> String: return "%s мёртв %s, до склада %.0f м" % [c.kind, c.dead, c.global_position.distance_to(s.depot)])])
	t.ok(ok and back[0], "принёс тушу на плече и положил у склада")


## Кто ест, у того в руках ровно это: хлеб, мясо, миска похлёбки.
func _d(t: Node) -> void:
	await _band(t, 3, {"log": 2})
	for m: Dictionary in s.mates:
		m.fed = G.sky.time
	await t.put(o + Vector3(4, 0.6, 4))
	await t.aim(o + Vector3(0, 1, 0))
	await t.till(func() -> bool: return s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), 15.0)
	# Голодны с этой минуты: пока игрок шёл сюда, поесть ещё не успели.
	s.store = {"bread": 1, "stew": 1, "apple": 1}
	for m: Dictionary in s.mates:
		m.fed = G.sky.time - Squad.MEAL * 1.1
	var got := {}
	await t.till(func() -> bool:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and q._dine > 0.0 and q._dish != null and q._dish.get_child_count() > 0:
				got[q._food] = [(q._dish as BoneAttachment3D).bone_name, (q._dish.get_child(0) as MeshInstance3D).mesh]
		return got.size() == 3, 60.0)  # начатое сперва доделывают: с доской на плече за еду не садятся
	t.ok(got.size() == 3 and got.has("bread") and got.has("stew") and got.has("apple"), "едят разное: %s" % [got.keys()])
	t.ok(got.size() == 3 and got.bread[1] == G.mesh("bread") and got.apple[1] == G.mesh("apple") and got.stew[1] == G.mesh("stew"), "и в руке именно это")
	t.ok(got.size() == 3 and got.stew[0] == "handL" and got.bread[0] == "handR", "миску держат левой, хлеб подносят правой")


## Мяса много, ягод и грибов тоже: варят мясо. И никто не бежит говорить, что еды меньше дня: счёт у всех один.
func _m(t: Node) -> void:
	await _band(t, 6, {"meat": 30, "berries": 40, "mushroom": 20, "log": 10})
	s.mates[0].trade = "cook"
	var said := G.told.size()
	t.ok(absf(Voyage.days(s) - s.victual.days()) < 0.01 and Voyage.days(s) > 2.0, "в запасе на %.1f дн., говорят о %.1f" % [s.victual.days(), Voyage.days(s)])
	await _watch(t, 6, 110.0)
	var seen := {}
	for i in 60:
		await t.sec(1.0)
		for e: Array in s.feast.dish:
			seen[e[0]] = true
	t.ok(s.count("berries") == 40 and s.count("mushroom") == 20, "ягод %d из 40, грибов %d из 20, на столе были %s, готового %d" % [s.count("berries"), s.count("mushroom"), seen.keys(), _ready()])
	t.ok(_ready() >= 5 or s.count("meat") < 25, "мясо пошло в дело: сырого %d, готового %d" % [s.count("meat"), _ready()])
	t.ok(not Array(G.told).slice(said).any(func(e: String) -> bool: return e.contains("еды")), "о еде не просят: %s" % [Array(G.told).slice(said)])
	# Мясо кончилось - тогда и ягоды.
	s.store = {"berries": 30, "log": 4}
	t.ok(s.feast.short() <= 0 and not s.feast._menu().is_empty(), "без мяса на стол идут и ягоды: %s" % [s.feast._menu()])
