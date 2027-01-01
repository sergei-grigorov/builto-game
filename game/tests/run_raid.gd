extends RefCounted
## Дело отряда у чужой деревни. f - набег на врага вдали: дух цел, дома не спросят; n - на соседей: дух падает, часть не идёт, деревни
## ссорятся; o - игрок ничей: отвечает сам; k - набег на глазах; b - суда ночью, рубят настоящими ударами; s - запись посреди дела;
## r - земляк: робкий откажет, согласный вернётся домой; j - пойманные: острог, отработка, враг, узнают в лицо; p - суда мирной деревни;
## w - напрямик вода: дорогу ищут в обход и идут по ней, а не по воде; c - бой у судов; z - отозвали; x - зажат в прилавке; u - кнопки экрана и разговора; v - кадры ночной диверсии и набега.

var T: Node
var S: Squad
var Y: RefCounted
var W: War
var home: Dictionary
var prey: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 90.0)
	G.sky.wind = 0.1
	G.fauna._t = 1e9
	S = G.folk.squad
	Y = load("res://tests/run_yard.gd").new()
	W = G.folk.war
	G.sky.time = 6.36
	# Две деревни с сухой дорогой между ними.
	for a: Dictionary in G.folk.around(G.player.global_position, 6):
		for b: Dictionary in G.folk.around(a.p, 6):
			if home.is_empty() and a.id != b.id and a.style in ["wood", "stone"] and not a.get("wild", false) and not b.get("wild", false) and Fate.doom(a) > 90.0 and Fate.doom(b) > 90.0:
				for q: Dictionary in [a, b]:
					Ages.hurry(q)
				if Exodus._dry(a.p, b.p):
					home = a
					prey = b
	t.ok(not home.is_empty(), "деревни: %s и %s" % [home.get("name", "-"), prey.get("name", "-")])
	if home.is_empty():
		return
	await t.put(home.p + Vector3(5, 1.0, 5))
	await t.sec(5.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "fnosrjzxukbpcw"
	for k: String in only:
		print("--- ", k)
		_clean()
		G.sky.time = floorf(G.sky.time) + 1.36
		await T.put(home.p + Vector3(5, 1.0, 5))
		await T.sec(3.0)
		await call("_" + k)
		Engine.time_scale = 1.0


func _clean() -> void:
	Engine.time_scale = 1.0
	for m: Dictionary in S.mates.duplicate():
		var q := S.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	S.mates.clear()
	S.wages.restore({})
	S.plunder.restore({})
	S.store = {}
	S.depot = Vector3.INF
	S.foray = Foray.new(S)
	S.court.moods.clear()
	S.court.slips.clear()
	S.court.mutiny.stage = 0
	W.raid = {}
	W.peace(home, prey, 20)
	if not G.folk.elder.me.is_empty():
		G.folk.elder.leave_quiet()
	G.folk.trial.now = {}
	G.folk.gossip.acts.clear()
	G.folk.hole.dues.clear()
	for v: Dictionary in [home, prey]:
		v.pop = 9
		v.rep = 20
		v.coins = 80
		v.food = 40.0
		v.stock = {"rope": 30, "bread": 20, "cloth": 6, "plank": 40}
		for k: String in ["raided", "wanted", "banned", "told", "judged", "case", "empty", "tired", "scar", "convicts", "lord"]:
			v.erase(k)


func _citizen() -> void:
	Kin.found(home, 9)
	Kin.found(prey, 9)
	home.rep = 60
	G.folk.elder.join(home)
	T.ok(G.folk.elder.lives(home), "житель деревни %s" % home.name)
	home.rep = 60
	G.folk.gossip.acts.clear()
	G.folk.gossip._calm.clear()
	W._tick = 1e9  # соседи тем временем сами не ссорятся


## Отряд из людей третьей деревни.
func _band(n: int) -> void:
	var from: Dictionary = {}
	for q: Dictionary in G.folk.around(home.p, 8):
		if from.is_empty() and not q.id in [home.id, prey.id]:
			from = q
	var at: Vector3 = G.player.global_position
	for i in n:
		S.mates.append({"village": from.id, "index": 440 + i, "name": "Мирон%d" % i, "trade": "hunt", "role": "", "job": "follow", "work": "hunter", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(at + Vector3(2 + i, 0.3, 2)), "since": G.sky.time, "near": G.sky.time})
	await T.till(func() -> bool: return S.mates.all(func(m: Dictionary) -> bool: return S.person(m) != null), 12.0)


## Проматывает дорогу и дело: люди скрылись из виду, дальше по часам.
func _far() -> bool:
	# Игрок в стороне от дороги: на виду они шли бы ногами.
	var d := ((prey.p as Vector3) - (home.p as Vector3)) * Vector3(1, 0, 1)
	var off := (home.p as Vector3) + d.normalized().cross(Vector3.UP) * 320.0
	off.y = maxf(G.world.top(off.x, off.z), G.world.water_level(off.x, off.z)) + 1.0
	await T.put(off)
	G.player.health = 100.0
	for m: Dictionary in S.mates:
		var q := S.person(m)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	for i in 300:
		if not S.foray.on():
			return true
		G.sky.time += 0.02
		await T.sec(0.1)
		S.foray.tick()
	print("    застряли: ", S.foray.now, " на виду ", S.mates.filter(func(m: Dictionary) -> bool: return S.person(m) != null).size())
	return not S.foray.on()


func _f() -> void:
	_citizen()
	await _band(5)
	W.declare(home, prey, "проверка")
	var air := S.court.air()
	var r := S.foray.order("raid", prey, S.mates)
	T.ok(r[0] and S.foray.men().size() == 5, "приказ: %s" % r[1])
	T.ok(not S.foray.order("raid", prey, S.mates)[0], "второй раз не пошлёшь")
	# Чтобы исход был один и тот же, врагов дома мало, но больше горстки.
	prey.pop = 5
	prey.tier = 0
	T.ok(await _far(), "сходили и вернулись")
	T.ok(int(S.store.get("rope", 0)) + int(S.store.get("cloth", 0)) > 0 and int(S.store.get("coin", 0)) > 0, "добыча в запасе: %s" % S.store)
	T.ok(S.court.air() >= air - 0.01, "дух не упал: %.2f -> %.2f" % [air, S.court.air()])
	T.ok(G.folk.gossip.sins(home).is_empty() and not home.has("wanted") and int(home.rep) == 60, "дома не спросят: имя %d" % int(home.rep))
	T.ok(int(prey.rep) < 20 and W.at_war(home, prey), "враг запомнил: имя %d" % int(prey.rep))
	T.ok(not S.foray.order("raid", prey, S.mates)[0], "второй раз подряд брать нечего")


func _n() -> void:
	_citizen()
	await _band(9)
	var air := S.court.air()
	# За обычное жалованье на соседей не идут, см. run_plunder; за щедрое - кто согласен.
	T.ok(not S.foray.order("raid", prey, S.mates)[0], "за пять монет на соседей не идут")
	S.wages._pay = 20
	S.mates[0].sore = G.sky.time + 5.0
	S.mates[0].stale = 0.9
	var r := S.foray.order("raid", prey, S.mates)
	T.ok(r[0] and S.foray.men().size() < 9, "пошли не все, %d из 9: %s" % [S.foray.men().size(), r[1]])
	T.ok(S.court.air() < air - 0.05, "дух упал: %.2f -> %.2f" % [air, S.court.air()])
	if not r[0]:
		return
	T.ok(await _far(), "вернулись")
	T.ok(W.at_war(home, prey), "деревни теперь враждуют")
	T.ok(int(prey.rep) < 20 and not G.folk.gossip.sins(prey).is_empty(), "там спросят: имя %d" % int(prey.rep))
	# Человек из той деревни на своих не идёт никогда.
	T.ok(not S.foray._agree({"village": prey.id, "index": 3}, prey, true), "на родную деревню не идут")


func _o() -> void:
	await _band(9)
	T.ok(War.stance(G.folk.elder.village(), prey) == "none", "игрок ничей")
	var air := S.court.air()
	S.wages._pay = 20
	var r := S.foray.order("raid", prey, S.mates, true)
	T.ok(r[0] and S.court.air() <= air, "дух не вырос: %s" % r[1])
	if not r[0]:
		return
	T.ok(await _far(), "вернулись")
	T.ok(int(prey.rep) < 20 and not W.at_war(home, prey), "отвечает сам: имя %d, деревни не ссорились" % int(prey.rep))


func _s() -> void:
	_citizen()
	await _band(4)
	W.declare(home, prey, "проверка")
	T.ok(S.foray.order("raid", prey, S.mates)[0], "ушли")
	await T.sec(2.0)
	S.foray.now.got = {"coin": 5}
	S.foray.now.stage = "back"
	S.foray.now.k = 0.0
	var keep: Dictionary = JSON.parse_string(JSON.stringify(S.save()))
	_clean()
	_citizen()
	S.restore(keep)
	T.ok(S.foray.on() and S.foray.men().size() == 4 and S.foray.now.stage == "back", "после загрузки идут назад: %d, %s" % [S.foray.men().size(), S.foray.note()])
	T.ok(await _far() and S.count("coin") == 5, "донесли монет: %d" % S.count("coin"))
	T.ok(S.mates.size() == 4 and not S.mates.any(func(m: Dictionary) -> bool: return m.has("foray")), "все снова при отряде")


func _w() -> void:
	var was := [home, prey]
	var found := []
	var tried := 0
	# Все соседи ближе четырёхсот двадцати метров друг от друга: у первых трёх деревень обхода может и не быть, остров есть остров.
	var list: Array = G.folk.around(home.p, 6).filter(func(v: Dictionary) -> bool: return not v.get("wild", false) and Fate.doom(v) > 90.0)
	for a: Dictionary in list:
		for b: Dictionary in list:
			if not found.is_empty() or a.id == b.id or G.flat(a.p).distance_to(G.flat(b.p)) > 420.0 or Exodus._dry(a.p, b.p):
				continue
			tried += 1
			if Ford.overland(a.p, b.p).is_empty():
				continue
			for q: Dictionary in [a, b]:
				Ages.hurry(q)
			if not Exodus._dry(a.p, b.fire) and not Ford.overland(a.p, b.fire).is_empty():
				found = [a, b]
	T.ok(not found.is_empty(), "есть соседи через залив, к которым ведёт берег: проверено пар %d" % tried)
	if found.is_empty():
		return
	home = found[0]
	prey = found[1]
	for q: Dictionary in [home, prey]:
		Ages.hurry(q)
	await T.put(home.p + Vector3(5, 1.0, 5))
	await T.sec(3.0)
	_clean()
	_citizen()
	await _band(4)
	W.declare(home, prey, "проверка")
	var r := S.foray.order("raid", prey, S.mates)
	T.ok(r[0] and not S.foray.on(), "сперва ищут дорогу: %s" % r[1])
	T.ok(await T.till(func() -> bool: return S.foray.on(), 40.0), "нашли и пошли")
	if S.foray.on():
		var f := S.foray
		var deep := 0.0
		var far := f._way()
		for i in int(far / 3.0):
			f.now.k = i * 3.0
			var p := f.where()
			var l := G.world.water_level(p.x, p.z)
			deep = maxf(deep, l - G.world.height(p.x, p.z) if l > -900.0 else 0.0)
		f.now.k = 0.0
		var straight := G.flat(G.vec(f.now.at) - G.vec(f.now.start)).length()
		T.ok(deep < 1.4, "вся дорога по суше и мелководью, глубже всего %.1f м; длина %.0f, напрямик %.0f, поворотов %d" % [deep, far, straight, (f.now.via as Array).size()])
		f.now.k = far * 0.6
		f._home()
		T.ok(f.where().distance_to(G.vec(f.now.at)) < 3.0 and f._way() < far * 0.7 + 30.0, "отозвали с полдороги - назад тем же путём: %.0f из %.0f" % [f._way(), far])
		T.ok(await _far(), "вернулись")
	_clean()
	home = was[0]
	prey = was[1]


func _r() -> void:
	_citizen()
	W.declare(home, prey, "проверка")
	home.pop = 14
	G.folk._people(home)
	await T.sec(2.0)
	# Робкого не уговорить и на врага.
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and q.village == home and not q.guest and not q.kid and not q.woman and not Kin.is_old(home, q.index) and not G.folk.elder.is_chief(q):
			var seed_: int = q.seed_v
			for i in 400:
				q.seed_v = i
				if float(hash([i, "brave"]) % 1000) / 1000.0 < 0.18:
					break
			var r := S.foray.ask(q, prey)
			T.ok(not r[0], "робкий: %s" % r[1])
			q.seed_v = seed_
			break
	var no := 0
	var yes: Person = null
	var said := {}
	for q: Variant in G.folk.people.duplicate():
		if not is_instance_valid(q) or q.village != home or q.guest:
			continue
		var r := S.foray.ask(q, prey)
		if not r[0]:
			no += 1
			said[r[1]] = true
		elif yes == null:
			yes = q
		else:
			S.mates[-1].deed.done = true
			S.foray.tick()  # хватит одного, остальные домой
	T.ok(no > 0, "отказали: %d, %s" % [no, said.keys()])
	T.ok(yes != null and S.mates.size() == 1 and S.mates[0].has("deed"), "один согласился")
	if yes == null:
		return
	var pop := int(home.pop)
	S.mates[0].deed.done = true
	S.foray.tick()
	T.ok(S.mates.is_empty() and int(home.pop) == pop + 1 and yes.brain == null, "после дела снова дома: жителей %d -> %d" % [pop, int(home.pop)])


func _k() -> void:
	_citizen()
	await T.put(prey.p + Vector3(16, 1.0, 16))
	await T.sec(6.0)
	W.declare(home, prey, "проверка")  # раньше нельзя: увидев игрока, деревни начали бы свой набег
	G.folk._people(prey)
	await T.sec(1.0)
	await _band(6)
	var r := S.foray.order("raid", prey, S.mates)
	T.ok(r[0], "приказ: %s" % r[1])
	var kids := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.kid and q.village == prey)
	Engine.time_scale = 2.0
	var hot: bool = await T.till(func() -> bool: return not W.raid.is_empty(), 60.0)
	T.ok(hot and W.raid.men.size() >= 5 and not W.raid.foes.is_empty(), "сошлись: наших %d, их %d" % [W.raid.get("men", []).size(), W.raid.get("foes", []).size()])
	var pop := int(prey.pop)
	var over: bool = await T.till(func() -> bool: return W.raid.is_empty() and S.foray._men.is_empty(), 240.0)
	Engine.time_scale = 1.0
	T.ok(over and (not S.foray.on() or S.foray.now.stage == "back"), "бой кончился: %s, добыча %s" % [S.foray.note(), S.foray.now.get("got", S.store)])
	T.ok(pop - int(prey.pop) <= 2, "без резни: было %d, стало %d" % [pop, int(prey.pop)])
	T.ok(kids.all(func(q: Variant) -> bool: return is_instance_valid(q) and q.hp >= 1.0), "детей не тронули: %d" % kids.size())
	T.ok(S.mates.all(func(m: Dictionary) -> bool: return S.person(m) == null or S.person(m).brain is Mate), "наши снова отряд: %d" % S.mates.size())


## Пойманных вне вражды судят, при вражде - нет.
func _j() -> void:
	for jail: bool in [true, false]:
		_clean()
		_citizen()
		await _band(4)
		var had: Variant = prey.get("prison")
		if jail:
			prey.prison = [G.arr(prey.p + Vector3(20, 0, 0)), 0.0]
		else:
			prey.erase("prison")
		S.foray.now = {"kind": "raid", "v": prey.id, "side": "peace", "home": home.id, "stage": "do", "k": 0.0, "at": G.arr(prey.p), "from": G.arr(home.p), "start": G.arr(home.p), "got": {}, "cut": 0.0, "saw": true, "fight": true, "n": 4, "last": G.sky.time, "id": 77}
		for m: Dictionary in S.mates:
			m.foray = 77
		var who: Dictionary = S.mates[0]
		var q := S.person(who)
		G.folk.people.erase(q)
		q.queue_free()
		await T.sec(0.2)
		T.ok(S.foray._seize(who, null) and S.mates.size() == 3 and S.foray.caught.size() == 1, "схвачен: %s" % S.foray.note())
		T.ok((prey.get("convicts", []) as Array).size() == int(jail), "в остроге сидельцев %d" % (prey.get("convicts", []) as Array).size())
		var days := float(S.foray.caught[0].t) - G.sky.time
		T.ok(absf(days - (Foray.JAIL if jail else Foray.WORK)) < 0.1, "срок %.1f" % days)
		S.foray._close()
		T.ok(S.mates.all(func(m: Dictionary) -> bool: return m.get("shame", "") == prey.id and m.barred == prey.id), "остальных запомнили в лицо")
		var keep: Dictionary = JSON.parse_string(JSON.stringify(S.foray.save()))
		S.foray.restore(keep)
		T.ok(S.foray.caught.size() == 1, "запись помнит пойманного")
		if jail:
			Jail.freed(prey, prey.convicts[0])  # тем же путём, что и срок, выкуп и помилование
			T.ok((prey.convicts as Array).is_empty() and int(prey.pop) == 9, "вышел и жителем там не стал")
		else:
			G.sky.time += Foray.WORK + 0.05
			S.foray.tick()
		T.ok(S.foray.caught.size() == 1 and S.foray.caught[0].has("eta") and S.mates.size() == 3, "на воле, но ещё идёт")
		S.foray.caught[0].eta = 0.0
		var near: bool = await T.till(func() -> bool:
			S.foray.tick()
			return S.mates.size() == 4, 30.0)
		var o := S.person(who) if not S.mates.is_empty() and S.mates[-1].name == who.name else null
		o = S.person(S.mates[-1]) if o == null and near else o
		T.ok(near and S.foray.caught.is_empty(), "вернулся в отряд: %.0f м от игрока" % (o.global_position.distance_to(G.player.global_position) if o else -1.0))
		prey.rep = 30
		S.foray.tick()
		T.ok(not S.mates.any(func(m: Dictionary) -> bool: return m.has("shame") or m.has("barred")), "имя вернулось - простили и людей")
		if had == null:
			prey.erase("prison")
		else:
			prey.prison = had
	S.foray.now = {"v": prey.id, "side": "foe", "id": 78}
	T.ok(not S.foray._seize(S.mates[0], null) and S.mates.size() == 4, "у врага своей деревни под суд не попадают")
	S.foray.now = {}


func _z() -> void:
	_citizen()
	await _band(4)
	W.declare(home, prey, "проверка")
	T.ok(S.foray.order("raid", prey, S.mates)[0], "ушли")
	Engine.time_scale = 2.0
	var from: Vector3 = S.person(S.mates[0]).global_position
	for i in 5:
		await T.sec(2.0)
		var o := S.person(S.mates[0])
		if o:
			print("    идёт: %s, %s, скорость %.1f, до цели %.0f м, путь %d, выход %d, обход воды %d, бой %s, шаг %s" % [o.global_position.snappedf(0.1), o.state, o.velocity.length(), G.flat(o.global_position - G.vec(S.foray.now.at)).length(), o._path.size(), o._way.size(), o._bank.size(), (o.brain as Mate).trip != null, S.foray.now.stage])
	var stuck := S.person(S.mates[0])
	if stuck.global_position.distance_to(from) < 8.0:
		for k in stuck.get_slide_collision_count():
			var h := stuck.get_slide_collision(k)
			print("    задел: ", h.get_collider(), " норм ", h.get_normal().snappedf(0.1), " в ", (h.get_position() - stuck.global_position).snappedf(0.1))
		for id in G.build.structure.near(stuck.global_position + Vector3(0, 1.0, 0), 1.6):
			var p_: Build.Piece = G.build.parts.get(id)
			if p_:
				print("    рядом: %s %s %s размер %s место %s" % [p_.item, p_.fix, p_.data.get("form", p_.data.keys()), p_.size.snappedf(0.01), (p_.xf.origin - stuck.global_position).snappedf(0.1)])
		print("    путь: ", Array(stuck._path), " помехи ", Detour.near(stuck.global_position, G.vec(S.foray.now.at)).map(func(r: Array) -> String: return "%s %.2f %.1fx%.1f" % [r[5], Route.gap(r, stuck.global_position), r[1], r[2]]), " раз ", stuck._path_v, " упор %.1f" % stuck._mark_t)
	var far := S.person(S.mates[0]).global_position.distance_to(from)
	S.foray.recall()
	T.ok(far > 8.0, "до того шли: %.0f м" % far)
	T.ok(S.foray.now.stage == "back", "отозвали с полдороги: %.0f м" % far)
	var ok: bool = await T.till(func() -> bool: return not S.foray.on(), 60.0)
	T.ok(ok and S.mates.size() == 4 and int(prey.rep) == 20 and not S.mates.any(func(m: Dictionary) -> bool: return m.has("foray") or m.has("shame")), "вернулись, ничего не сделав: имя %d" % int(prey.rep))
	# Приказ «За мной» тоже зовёт назад.
	S.foray.order("raid", prey, S.mates)
	S.order(S.mates[0], "follow", true)
	T.ok(S.foray.now.stage == "back", "«За мной» - тоже назад")


## Поставили прямо в прилавок лавки: выбирается сам и идёт дальше.
func _x() -> void:
	_citizen()
	await _band(2)
	var q := S.person(S.mates[0])
	var o: Vector3 = q.global_position + Vector3(0, 0, 9)
	o.y = G.world.top(o.x, o.z)
	for d: Vector3 in [Vector3(0.55, 0.45, 0), Vector3(-0.55, 0.45, 0), Vector3(0, 0.45, 0.55), Vector3(0, 0.45, -0.55)]:
		G.build.add("plank", Transform3D(Basis(Vector3.UP, 0.0 if absf(d.x) < 0.1 else PI * 0.5), o + d), Vector3(1.2, 0.9, 0.08), {}, true)
	await T.sec(1.0)
	T.ok(not Person.fits(o + Vector3(0.45, 0, 0)) and Person.clear_spot(o + Vector3(0.45, 0, 0)).distance_to(o) > 0.6, "свободное место нашлось в стороне")
	q.global_position = o + Vector3(0, 0.05, 0)
	W.declare(home, prey, "проверка")
	S.foray.order("raid", prey, S.mates)
	Engine.time_scale = 2.0
	var ok: bool = await T.till(func() -> bool: return S.person(S.mates[0]) == null or S.person(S.mates[0]).global_position.distance_to(o) > 6.0, 40.0)
	T.ok(ok, "из загородки выбрался и пошёл")


func _find(root: Node, part: String) -> Button:
	for b: Node in root.find_children("*", "Button", true, false):
		if (b as Button).text.contains(part) and (b as Button).is_visible_in_tree():
			return b
	return null


func _u() -> void:
	_citizen()
	await _band(4)
	W.declare(home, prey, "проверка")
	prey.seen = true
	G.hud.open("squad")
	await T.sec(0.5)
	var b := _find(G.hud.screen, Lang.t("Чужая деревня..."))
	T.ok(b != null, "кнопка «Чужая деревня...» есть")
	if b == null:
		return
	b.pressed.emit()
	await T.sec(0.3)
	b = _find(G.hud.screen, "%s, %s" % [prey.name, Lang.t("враг")])
	T.ok(b != null, "деревня в списке и помечена врагом")
	if b:
		b.pressed.emit()
		await T.sec(0.3)
	await T.shot("raid_screen")
	T.ok(_find(G.hud.screen, Lang.t("Ломать суда")) != null, "есть «Ломать суда»")
	b = _find(G.hud.screen, Lang.t("Набег"))
	T.ok(b != null, "есть «Набег»")
	if b:
		b.pressed.emit()
	await T.sec(0.3)
	T.ok(S.foray.on() and S.foray.now.v == prey.id, "кнопка послала людей: %s" % S.foray.note())
	G.hud.open("squad")  # послали - экран закрылся
	await T.sec(0.4)
	b = _find(G.hud.screen, Lang.t("Чужая деревня..."))
	if b:
		b.pressed.emit()
		await T.sec(0.3)
	b = _find(G.hud.screen, Lang.t("Отозвать"))
	T.ok(b != null, "есть «Отозвать»")
	if b:
		b.pressed.emit()
	T.ok(S.foray.now.get("stage", "") == "back", "кнопка отозвала")
	G.hud.close()
	# Разговор с земляком.
	G.folk._people(home)
	await T.sec(1.0)
	var who: Person = null
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and q.village == home and not q.guest and not q.kid and not q.woman and q.brain == null and not G.folk.elder.is_chief(q):
			who = q
	T.ok(who != null, "земляк рядом")
	if who == null:
		return
	G.hud.open("talk", who)
	await T.sec(0.4)
	b = _find(G.hud.screen, Lang.t("Пойдём на дело: %s") % prey.name)
	T.ok(b != null, "в разговоре можно позвать на дело")
	await T.shot("raid_talk")
	if b:
		b.pressed.emit()
	await T.sec(0.3)
	T.ok(true if G.hud.screen == null else is_instance_valid(G.hud.screen), "ответил: %s" % ("пошёл" if S.mates.size() > 4 else "отказал"))
	G.hud.close()


## Деревня у воды и её судно на воде у берега.
func _port() -> Vehicle:
	var sea: Dictionary = {}
	for q: Dictionary in G.folk.around(G.player.global_position, 12):
		if sea.is_empty() and q.id != home.id and G.folk._shore(q) and Harbor.water(q, 9.0) > 1.4:
			Ages.hurry(q)
			sea = q
	if sea.is_empty():
		return null
	prey = sea
	prey.rep = 20
	W.peace(home, prey, 20)
	for n: Vehicle in Harbor.ships_of(sea):
		n.lost = true
		n.queue_free()
	var at := Harbor.dock(sea, 9.0)
	await T.put(Exodus.shore_near(at, 200.0) + Vector3(0, 1.2, 0))
	await T.sec(4.0)
	var ship := Shipwright.spawn("sloop", Transform3D(Basis(Vector3.UP, 0.3), Vector3(at.x, G.world.water_level(at.x, at.z) - 0.4, at.z)), 3)
	ship.folk = str(sea.id)
	ship.moored = true
	await T.sec(3.0)
	return ship


## Мирная деревня: судна нет, дома не наградят, а ответ - вражда.
func _p() -> void:
	_citizen()
	var ship: Vehicle = await _port()
	T.ok(ship != null, "судно мирной деревни %s" % prey.name)
	if ship == null:
		return
	await _band(9)
	var air := S.court.air()
	G.sky.time = floorf(G.sky.time) + 0.95
	var r := S.foray.order("boats", prey, S.mates, true)  # за обычное жалованье - только силой
	T.ok(r[0] and S.court.air() < air - 0.2, "дух упал: %s" % r[1])
	if not r[0]:
		return
	Engine.time_scale = 2.0
	var over: bool = await T.till(func() -> bool:
		if S.foray.on():
			S.foray.now.saw = true  # чтобы исход не решал случай
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.99)
		return not S.foray.on(), 240.0)
	Engine.time_scale = 1.0
	T.ok(over and ship.has_meta("hacked"), "прорубили и вернулись")
	T.ok(W.at_war(home, prey) and G.folk.hole.dues.is_empty(), "деревни враждуют, награды нет")
	T.ok(int(prey.rep) < 20 and G.folk.gossip.acts.any(func(a: Dictionary) -> bool: return a.what == "fleet" and a.side == "peace"), "дело о судне заведено: имя %d" % int(prey.rep))


## Заметили у судов, сил поровну: дерутся.
func _c() -> void:
	_citizen()
	var ship: Vehicle = await _port()
	if ship == null:
		T.ok(false, "деревня у воды")
		return
	W.declare(home, prey, "проверка")
	await _band(5)
	G.sky.time = floorf(G.sky.time) + 0.95
	T.ok(S.foray.order("boats", prey, S.mates)[0], "ушли к судам")
	var men: Array[Person] = []
	Engine.time_scale = 2.0
	var steps := PackedStringArray()
	var t0 := Time.get_ticks_msec()
	G.told.clear()
	var fight: bool = await T.till(func() -> bool:
		G.sky.time = floorf(G.sky.time) + minf(fposmod(G.sky.time, 1.0), 0.99)
		if Time.get_ticks_msec() - t0 > steps.size() * 3000:
			var who: Array = S.mates.map(func(m: Dictionary) -> Person: return S.person(m)).filter(func(q: Variant) -> bool: return q != null)
			steps.append("%s, до судов %.0f м, наших на виду %d%s, дадут отпор %d, судов %d, прорублено %.0f, видели %s, поставленных %s" % [S.foray.now.get("stage", "-"), G.flat((who[0].global_position if not who.is_empty() else S.foray.where()) - G.vec(S.foray.now.get("at", [0, 0, 0]))).length() if S.foray.on() else -1.0, who.size(), " у %s" % who[0].global_position.snappedf(0.1) if not who.is_empty() else "", S.foray._guard(prey, who[0].global_position).size() if not who.is_empty() else -1, Foray._ships(prey).size(), float(S.foray.now.get("cut", 0.0)), S.foray.now.get("saw", "-"), men.map(func(q: Variant) -> String: return "%s %s" % [(q as Person).state, (q as Person).global_position.snappedf(0.1)] if is_instance_valid(q) else "пропал")])
		if S.foray.now.get("stage", "") == "do" and men.is_empty():
			for i in 2:
				var q := Brain.spawn(prey, 700 + i, "hunter", G.vec(S.foray.now.at) + Vector3(3 + i, 0.3, 2), Brain.new())
				# Житель появляется из своего дома, а ночью ещё и ляжет: ставим его к судам и не даём уйти. Проверяют бой, а не сон.
				q._drop_steps()
				q._way.clear()
				q._get_up()
				q.brain = Brain.new()
				q.guest = false
				q.woman = false
				q.state = "idle"
				q.global_position = T.ground(float(S.foray.now.at[0]) + 3 + i, float(S.foray.now.at[2]) + 2) + Vector3(0, 0.1, 0)
				q.reset_physics_interpolation()
				men.append(q)
		return not W.raid.is_empty(), 90.0)
	T.ok(fight, "заметили и сцепились: наших %d, их %d" % [W.raid.get("men", []).size(), W.raid.get("foes", []).size()])
	if not fight:
		print("      по шагам:\n        ", "\n        ".join(steps), "\n      говорили: ", G.told)
	var over: bool = await T.till(func() -> bool: return W.raid.is_empty() and S.foray._men.is_empty(), 240.0)
	Engine.time_scale = 1.0
	T.ok(over and S.mates.all(func(m: Dictionary) -> bool: return S.person(m) == null or S.person(m).brain is Mate), "бой кончился, наших %d: %s" % [S.mates.size(), S.foray.note()])
	T.ok(S.foray.caught.is_empty(), "у врага под суд не попали")


## Кадры: ночью у борта и набег.
func _v() -> void:
	_citizen()
	var ship: Vehicle = await _port()
	W.declare(home, prey, "проверка")
	await _band(4)
	G.sky.time = floorf(G.sky.time) + 0.95
	S.foray.order("boats", prey, S.mates)
	await T.till(func() -> bool: return S.mates.any(func(m: Dictionary) -> bool: return S.person(m) != null and (S.person(m).brain as Mate).task == "hew"), 90.0)
	await T.sec(4.0)
	var q: Person = null
	for m: Dictionary in S.mates:
		if S.person(m) and (S.person(m).brain as Mate).task == "hew":
			q = S.person(m)
	T.ok(q != null, "рубят")
	if q:
		await Y._look(T, q.global_position + Vector3(0, 0.8, 0), Vector3(4.5, 2.6, 5.0), "raid_night1")
		await Y._look(T, ship.global_position + Vector3(0, 1.0, 0), Vector3(12, 6, 12), "raid_night2")
	S.foray = Foray.new(S)
	for m: Dictionary in S.mates:
		m.erase("foray")
	G.sky.time = floorf(G.sky.time) + 1.45
	W.peace(home, prey, 20)
	await T.put(prey.p + Vector3(16, 1.0, 16))
	await T.sec(5.0)
	W.raid = {}
	prey.erase("raided")
	G.folk._people(prey)
	W.declare(home, prey, "проверка")
	S.foray.order("raid", prey, S.mates)
	await T.till(func() -> bool: return not W.raid.is_empty(), 90.0)
	await T.sec(6.0)
	if not W.raid.is_empty():
		var o: Person = W.raid.men[0]
		await Y._look(T, o.global_position + Vector3(0, 1.0, 0), Vector3(7, 4, 7), "raid_day1")
		await Y._look(T, prey.fire + Vector3(0, 1.0, 0), Vector3(16, 9, 16), "raid_day2")
	T.ok(not W.raid.is_empty(), "набег в разгаре")


func _b() -> void:
	_citizen()
	# Судно врага у берега: цель - любая деревня у воды с сухой дорогой.
	var sea: Dictionary = {}
	for q: Dictionary in G.folk.around(G.player.global_position, 12):
		if sea.is_empty() and q.id != home.id and G.folk._shore(q) and Harbor.water(q, 9.0) > 1.4:
			Ages.hurry(q)
			sea = q
	T.ok(not sea.is_empty(), "деревня у воды: %s" % sea.get("name", "-"))
	if sea.is_empty():
		return
	prey = sea
	for n: Vehicle in Harbor.ships_of(sea):
		n.lost = true
		n.queue_free()
	var at := Harbor.dock(sea, 9.0)
	var land := Exodus.shore_near(at, 200.0)
	await T.put(land + Vector3(0, 1.2, 0))
	await T.sec(4.0)
	var ship := Shipwright.spawn("sloop", Transform3D(Basis(Vector3.UP, 0.3), Vector3(at.x, G.world.water_level(at.x, at.z) - 0.4, at.z)), 3)
	ship.folk = str(sea.id)
	ship.moored = true
	await T.sec(3.0)
	W.declare(home, sea, "проверка")
	await _band(3)
	var r := S.foray.order("boats", sea, S.mates)
	T.ok(r[0], "приказ: %s" % r[1])
	if not r[0]:
		return
	G.sky.time = floorf(G.sky.time) + 0.30
	await T.sec(2.0)
	T.ok(S.foray.now.stage in ["out", "wait"], "днём ждут: %s" % S.foray.now.stage)
	G.sky.time = floorf(G.sky.time) + 0.97
	var wet := ship.water
	Engine.time_scale = 2.0
	var struck: bool = await T.till(func() -> bool: return S.mates.any(func(m: Dictionary) -> bool: return S.person(m) != null and (S.person(m).brain as Mate).task == "hew" and S.person(m).global_position.distance_to(ship.global_position) < ship._len), 90.0)
	T.ok(struck, "рубят борт сами, у судна")
	# Топор рисуют в руке, когда на человека смотрят: к судну и поворачиваются.
	await T.aim(ship.global_position + Vector3(0, 0.5, 0))
	await T.sec(2.0)
	for m: Dictionary in S.mates:
		var q := S.person(m)
		if q and (q.brain as Mate).task == "hew":
			var o := ship.global_transform.affine_inverse() * q.global_position
			var gap := absf(o.x) - Foray._skin(ship, signf(o.x), o.z)
			T.ok(gap < 0.95 and (q._tool.mesh != null or q._covered), "%s у самого борта с топором: %.2f м, в руке «%s», виден %s, до игрока %.0f м, плывёт %s, закрыт бортом %s" % [m.name, gap, q._want_tool(), not Creature.unseen(q), q.global_position.distance_to(G.player.global_position), q._afloat, q._covered])
	var hole: bool = await T.till(func() -> bool: return ship.has_meta("hacked") or not S.foray.on(), 120.0)
	T.ok(hole and ship.has_meta("hacked"), "пробили, дыр %d" % int(ship.get_meta("holed", 0)))
	await T.till(func() -> bool: return ship.water > wet + 0.05, 40.0)
	# Решают уходить раз в секунду, а бывает, у берега стоит и второе судно: тогда сперва берутся за него.
	var gone: bool = await T.till(func() -> bool: return not S.foray.on() or S.foray.now.stage == "back", 90.0)
	print("    судов осталось: ", Foray._ships(sea).size(), ", заметили ", S.foray.now.get("saw", "-"), ", потоплено ", S.foray.now.get("sunk", 0))
	Engine.time_scale = 1.0
	T.ok(ship.water > wet + 0.05, "вода пошла: %.2f -> %.2f" % [wet, ship.water])
	T.ok(not G.folk.hole.dues.is_empty(), "за вражеское судно дома наградят")
	T.ok(gone, "уходят: %s" % S.foray.note())
