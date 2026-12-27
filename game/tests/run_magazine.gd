extends RefCounted
## Припас на палубе. m - ящики с ядрами, порох и бочки: сколотили, поставили, привязали, наполнили из трюма; f - заряжают из ближнего;
## w - вода: вёдрами в бочку, пьют, солёная, дождь и шторм, пожар; b - воду носят с берега; a - незакреплённое в качку: ползёт, ломает перила, гамак, дверь;
## s - настоящий шторм; d - суда деревень для вида; g - разгрузка, снаряжение, эвакуация и запись знают припас; k - кадры.

var R: RefCounted
var crew: Squad


func run(t: Node, seed_v: int) -> void:
	R = load("res://tests/run_repair.gd").new()
	R.Y = load("res://tests/run_yard.gd").new()
	R.O = load("res://tests/run_orders.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.40
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "mfwbasdg"
	crew = G.folk.crew
	R.crew = crew
	for c: String in only:
		await call("_" + c, t)
		G.sky.set_weather("clear", 9.0)
		G.sky.wind = 0.1
		await R._clean(t)
		crew.stock = Magazine.new(crew)


func _ship(t: Node, model: String, men: int) -> Vehicle:
	var v: Vehicle = await R._ship(t, model, R.Y._sea(), men)
	var left := {}
	for q: Array in [["rope", 24], ["plank", 60], ["stone", 70], ["gunpowder", 200]]:
		var n := Hold.stow(v, q[0], q[1])
		if n > 0:
			left[q[0]] = n
	Hold._seen.clear()
	if not left.is_empty():
		print("    в трюм не вошло: ", left)
	return v


func _wait(t: Node, secs: float, what: Callable) -> float:
	Engine.time_scale = 5.0
	var k := 0.0
	while k < secs and not what.call():
		await t.sec(1.0)
		k += 1.0
		if int(k) % 60 == 0:
			print("      %3.0f с: %s | %s" % [k, crew.stock.note(), ", ".join(crew.stock.jobs.map(func(j: Dictionary) -> String: return "%s:%s %s" % [j.k, j.p, (crew.person(j.m).brain as Mate).post.at.snapped(Vector3.ONE * 0.1) if crew.person(j.m) else "-"]))])
		G.sky.time = 3.0 + fposmod(G.sky.time, 1.0) if fposmod(G.sky.time, 1.0) < 0.6 else 3.40
	Engine.time_scale = 1.0
	return k


func _of(v: Vehicle, id: String) -> Array[Build.Piece]:
	return Stock.all(v, id)


func _m(t: Node) -> void:
	print("  --- по приказу")
	var v := await _ship(t, "brig", 6)
	var ds := Magazine.decks(v)
	print("    палубы ", ds)
	var top: int = ds[-1].lv
	var gun := top
	for d: Dictionary in ds:
		if int(d.guns) > 0:
			gun = int(d.lv)
	var stones := Hold.count(v, "stone")
	var dust := Hold.count(v, "gunpowder")
	var spots := Magazine.racks(v, gun)
	print("    мест под ядра %d, под порох %d, под бочки %d" % [spots.size(), Magazine.kegs(v, -1).size(), Magazine.butts(v).size()])
	t.ok(spots.size() >= 2, "у пушек есть место под ядра: %d" % spots.size())
	crew.stock.given = true
	crew.stock.shot[gun] = 2
	crew.stock.powder = 1
	crew.stock.water = 1
	var secs := await _wait(t, 500.0, func() -> bool: return _of(v, "shotbox").size() == 2 and _of(v, "powderkeg").size() == 1 and _of(v, "waterbutt").size() == 1 and Stock.all(v).all(func(p: Build.Piece) -> bool: return int(p.data.ropes) > 0))
	print("    поставили за %.0f с: %s" % [secs, crew.stock.note()])
	t.ok(_of(v, "shotbox").size() == 2, "ящиков с ядрами 2: %d" % _of(v, "shotbox").size())
	t.ok(_of(v, "powderkeg").size() == 1 and _of(v, "waterbutt").size() == 1, "бочонок пороха и бочка для воды")
	t.ok(Stock.all(v).size() > 0 and Stock.all(v).all(func(p: Build.Piece) -> bool: return int(p.data.ropes) > 0), "всё привязано")
	if not _of(v, "powderkeg").is_empty() and not _of(v, "shotbox").is_empty():
		t.ok(_of(v, "powderkeg")[0].xf.origin.y < _of(v, "shotbox")[0].xf.origin.y - 1.0, "порох палубой ниже ядер")
	secs = await _wait(t, 400.0, func() -> bool: return _of(v, "shotbox").all(func(p: Build.Piece) -> bool: return Stock.count(p.data.st) >= 30) and Stock.count(_of(v, "powderkeg")[0].data.st) >= 110)
	print("    наполнили за %.0f с: %s, в трюме ядер %d" % [secs, crew.stock.note(), Hold.below(v, "stone")])
	t.ok(_of(v, "shotbox").all(func(p: Build.Piece) -> bool: return Stock.count(p.data.st) > 20), "ядра снесли из трюма: %s" % str(_of(v, "shotbox").map(func(p: Build.Piece) -> int: return Stock.count(p.data.st))))
	var hands := 0
	for j: Dictionary in crew.stock.jobs:
		hands += int(j.get("held", {}).get("stone", 0))
	t.ok(Hold.count(v, "stone") + hands == stones and Hold.count(v, "gunpowder") <= dust, "ядра не потерялись: %d из %d" % [Hold.count(v, "stone") + hands, stones])
	# Запись.
	var d: Dictionary = JSON.parse_string(JSON.stringify(crew.stock.save()))
	var n := Magazine.new(crew)
	n.restore(d)
	t.ok(int(n.shot.get(gun, 0)) == 2 and n.powder == 1 and n.water == 1, "приказ в записи: %s" % d)
	var p0 := _of(v, "shotbox")[0]
	var again: Dictionary = JSON.parse_string(JSON.stringify(p0.data))
	t.ok(Stock.count(again.st) == Stock.count(p0.data.st) and int(again.ropes) == int(p0.data.ropes), "ящик в записи вместе с ядрами")
	# Лишнее уносят, ядра возвращаются в трюм.
	crew.stock.shot[gun] = 1
	secs = await _wait(t, 200.0, func() -> bool: return _of(v, "shotbox").size() == 1 and crew.stock.jobs.is_empty())
	t.ok(_of(v, "shotbox").size() == 1 and Hold.count(v, "stone") == stones, "лишний ящик убрали, ядра на месте: %d из %d" % [Hold.count(v, "stone"), stones])


func _f(t: Node) -> void:
	print("  --- заряжают")
	var v := await _ship(t, "galleon", 1)
	var gun: Build.Piece = null
	for p in v.parts:
		if p.item == "cannon":
			gun = p
	t.ok(gun != null, "на галеоне есть пушка")
	if gun == null:
		return
	var far := Stock.charge(v, gun)
	var lv := Berth.levels(v).find(Berth.level_at(v, gun.xf.origin.y - 0.3))
	var spots := Magazine.racks(v, lv)
	var bad := 0
	for q: Dictionary in spots + Magazine.butts(v):
		for p in v.parts:
			if p.item == "cannon" and absf(p.xf.origin.y - q.at.y) < 1.3:
				var d := Battery.flat(p).affine_inverse() * Vector3(q.at.x, p.xf.origin.y, q.at.z)
				bad += 1 if absf(d.x) < 0.62 and d.z > -1.0 and d.z < 1.8 else 0
	t.ok(bad == 0, "ни одно место не на откате пушки: %d" % bad)
	spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.at as Vector3).distance_to(gun.xf.origin) < (b.at as Vector3).distance_to(gun.xf.origin))
	var box := Magazine.put(v, {"id": "shotbox", "n": 1, "load": [{"id": "stone", "n": 5}]}, spots[0], 1)
	var keg := Magazine.put(v, {"id": "powderkeg", "n": 1, "load": [{"id": "gunpowder", "n": 6}]}, spots[1], 1)
	var below := Hold.below(v, "stone")
	var close := Stock.charge(v, gun)
	t.ok(close > 0.0 and close < far - 1.0, "из ближнего ящика быстрее: %.1f с, из трюма %.1f с" % [close, far])
	t.ok(Stock.count(box.data.st) == 4 and Stock.count(keg.data.st) == 4 and Hold.below(v, "stone") == below, "ядро и порох взяты у пушки, трюм не тронут")
	for i in 4:
		Stock.charge(v, gun)
	t.ok(Stock.count(box.data.st) == 0 and Hold.below(v, "stone") == below, "ящик опустел")
	t.ok(Stock.charge(v, gun) > close and Hold.below(v, "stone") == below - 1, "кончилось - несут из трюма")
	var st := {"id": "shotbox", "n": 1, "load": []}
	t.ok(Cargo.pack(st, {"id": "bread", "n": 3}) == 3 and Cargo.pack(st, {"id": "stone", "n": 60}) == 20, "в ящик кладут только ядра и не больше сорока")


func _w(t: Node) -> void:
	print("  --- вода")
	var v := await _ship(t, "brig", 5)
	crew.stock.given = true
	crew.stock.water = 1
	var b := Magazine.put(v, {"id": "waterbutt", "n": 1, "water": 0.0}, Magazine.butts(v)[0], 1)
	# Выше неё в этом месте палубы нет: ют и бак в счёт не идут, бочка стоит у мачты.
	var row := floori(b.xf.origin.z / 0.25)
	t.ok(Berth.levels(v).all(func(l: Dictionary) -> bool: return not l.wide.has(row) or float(l.y) < b.xf.origin.y), "бочка на верхней палубе")
	await t.sec(3.0)
	t.ok(crew.stock.source().is_empty(), "в открытом море пресной воды нет")
	# Река под боком: ведро на верёвке из-за борта.
	crew.stock._source = {"kind": "side"}
	crew.stock._source_t = 1e9
	var secs := await _wait(t, 420.0, func() -> bool: return float(b.data.st.water) > Stock.BUTT * 0.9)
	print("    налили за %.0f с, вёдер %d, в бочке %.0f л" % [secs, crew.stock.poured, b.data.st.water])
	t.ok(float(b.data.st.water) > Stock.BUTT * 0.9 and crew.stock.poured >= 14, "бочку наполнили вёдрами: %d" % crew.stock.poured)
	crew.stock._source = {}
	await _wait(t, 60.0, func() -> bool: return crew.stock.jobs.is_empty())  # последние вёдра донесли
	for m: Dictionary in crew.mates:
		m.sip = 0.0
	b.data.erase("more")
	var had := float(b.data.st.water)
	await _wait(t, 90.0, func() -> bool: return float(b.data.st.water) <= had - 3.0)
	t.ok(float(b.data.st.water) <= had - 2.0, "люди пьют из бочки: было %.0f, стало %.0f" % [had, b.data.st.water])
	# Морская вода портит бочку.
	Stock.pour(b.data.st, 5.0, true)
	t.ok(b.data.st.get("salt", false) and Stock.near(v, "water", Vector3.ZERO) == null, "солёную не пьют")
	Stock.spill(b.data.st)
	t.ok(not b.data.st.has("salt") and float(b.data.st.water) == 0.0, "выплеснули - снова пустая")
	G.sky.rain = 0.9
	b.data.st.water = 20.0
	for i in 200:
		Magazine.weather(v, b, 1.0)
	var wet := float(b.data.st.water)
	t.ok(wet > 24.0, "дождь доливает: %.0f" % wet)
	b.data.st.water = 150.0
	G.sky.rain = 0.0
	G.sky.wind = 2.0
	for i in 400:
		Magazine.weather(v, b, 1.0)
	t.ok(float(b.data.st.water) < 120.0 and float(b.data.st.water) >= Stock.BUTT * 0.5, "шторм расплёскивает: %.0f" % b.data.st.water)
	G.sky.wind = 0.1
	# Пожар тушат из бочки.
	b.data.st.water = 150.0
	var deck: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") == "deck" and p.xf.origin.y > 2.0 and absf(p.xf.origin.z) < 5.0 and Vector2(p.xf.origin.x - b.xf.origin.x, p.xf.origin.z - b.xf.origin.z).length() > 2.0:
			deck = p
	G.fires.ignite_vehicle(deck, v)
	var lit := not Magazine.blaze(v).is_empty()
	secs = await _wait(t, 40.0, func() -> bool: return Magazine.blaze(v).is_empty())
	t.ok(lit and Magazine.blaze(v).is_empty() and float(b.data.st.water) < 150.0, "пожар залили из бочки за %.0f с, воды ушло %.0f" % [secs, 150.0 - float(b.data.st.water)])


## Воду носят с берега: сошёл, набрал, поднялся. Отозвали у колодца - возвращается сам и ведро не теряет.
func _b(t: Node) -> void:
	print("  --- вода с берега")
	var v := await _ship(t, "brig", 2)
	crew.stock.given = true
	crew.stock.water = 1
	var b := Magazine.put(v, {"id": "waterbutt", "n": 1, "water": 0.0}, Magazine.butts(v)[0], 1)
	Hold.put(v, "bucket", 1)
	Hold._seen.clear()
	var pails := Hold.count(v, "bucket") + crew.count("bucket")  # на судне есть и свои
	v.global_basis = Basis(Vector3.UP, 0.0)
	v.freeze = true
	v.linear_velocity = Vector3.ZERO
	# Причал вдоль борта: настил вровень с водой и бочка с насосом чуть поодаль.
	var side := v._wide * 0.5 + 0.7
	var level := G.water.level(v.global_position)
	for i in 14:
		for k in 5:
			G.build.add("plank", Transform3D(Basis.IDENTITY, Vector3(v.global_position.x + side + 1.0 + k * 2.0, level + 0.75, v.global_position.z - 3.0 + i * 0.5)), Vector3(2.0, 0.1, 0.5), {}, true)
	await t.sec(1.0)
	var by := Magazine.gang(v)
	t.ok(not by.is_empty(), "с борта есть куда сойти: %s" % by)
	if by.is_empty():
		return
	var well: Vector3 = (by.foot as Vector3) + Vector3(5.0, 0, 0)
	crew.stock._source = by.merged({"kind": "shore", "at": well})
	crew.stock._source_t = 1e9
	var man: Person = null
	Engine.time_scale = 3.0
	for i in 200:
		await t.sec(0.25)
		for j: Dictionary in crew.stock.jobs:
			var q := crew.person(j.m)
			if j.get("walk", false) and q and not q._steps.is_empty() and q._on and q._steps.size() == 4:
				man = q
		if man:
			break
	t.ok(man != null, "дошёл до воды и черпает")
	if man == null:
		Engine.time_scale = 1.0
		return
	crew._free(man)
	var far := 0.0
	var back := false
	var last := man.global_position
	for i in 120:
		await t.sec(0.25)
		far = maxf(far, man.global_position.distance_to(last))
		last = man.global_position
		if not (man.brain as Mate).shore:
			back = (man.brain as Mate).ship == v  # через миг он уже может пойти за новым ведром
			break
	await t.sec(1.0)
	t.ok(back, "отозванный вернулся на борт сам")
	t.ok(far < 3.0, "без скачков: самый длинный шаг %.1f м" % far)
	var hands := 0
	for j: Dictionary in crew.stock.jobs:
		hands += int(j.held.get("bucket", 0))
	Hold._seen.clear()
	t.ok(Hold.count(v, "bucket") + crew.count("bucket") + hands == pails, "ведро не потеряно: было %d, в трюме %d, в запасе %d, в руках %d" % [pails, Hold.count(v, "bucket"), crew.count("bucket"), hands])
	for i in 400:
		await t.sec(0.25)
		if crew.stock.poured > 0:
			break
	t.ok(crew.stock.poured > 0 and float(b.data.st.water) >= Stock.PAIL - 1.0, "потом воду всё же принесли: вёдер %d" % crew.stock.poured)
	Engine.time_scale = 1.0
	v.freeze = false


## Наклонить судно и прогнать качку вручную: так видно, что ломается от наклона и массы, а не от случая.
func _heel(v: Vehicle, deg: float, secs: float, axis := Vector3.BACK) -> void:
	v.global_basis = Basis(Vector3.UP, 0.5) * Basis(axis, deg_to_rad(deg))
	if v.adrift == null:
		v.adrift = Adrift.new(v)
	v.adrift._was = Vector3.INF
	v.adrift._scan = 0.0
	v.adrift._key = Vector2i(-1, -1)
	for i in int(secs * 60.0):
		v.adrift.step(1.0 / 60.0)


func _a(t: Node) -> void:
	print("  --- незакреплённое в качку")
	var v := await _ship(t, "galleon", 4)
	v.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	v.freeze = true
	v.set_physics_process(false)
	G.player.global_position = v.global_position + Vector3(0, 14, 0)
	var rails := Adrift.rails(v)
	print("    секций перил ", rails.size())
	t.ok(rails.size() > 4, "на баке и юте есть перила: %d" % rails.size())
	if rails.is_empty():
		return
	rails.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a.at.x) > absf(b.at.x))
	var r: Dictionary = rails[0]
	var lv := Berth.level_at(v, (r.at as Vector3).y)
	var side := signf((r.at as Vector3).x)
	var full := func() -> Dictionary: return {"id": "shotbox", "n": 1, "load": [{"id": "stone", "n": 40}]}
	var at := Vector3(0.0, float(lv.y), (r.at as Vector3).z)
	# Привязанное стоит при любом крене.
	var tied := Magazine.put(v, full.call(), {"at": at, "yaw": 0.0}, 1)
	var was := tied.xf.origin
	_heel(v, -22.0 * side, 4.0)
	t.ok(tied.xf.origin.is_equal_approx(was) and tied in v.parts, "привязанный ящик не сдвинулся при крене 22")
	Stock.redraw(v, tied)
	tied.data.ropes = 0
	_heel(v, -3.0 * side, 4.0)
	t.ok(tied.xf.origin.is_equal_approx(was), "без верёвки при крене 3 тоже стоит")
	print("    вес ящика %.0f кг, перила держат %.0f Дж" % [Cargo.weight(tied.data.st), Adrift.RAIL])
	# Лёгкое остаётся у перил.
	tied.data.st.load = [{"id": "stone", "n": 1}]
	_heel(v, -16.0 * side, 5.0)
	t.ok(tied in v.parts and absf(tied.xf.origin.x) > 0.5 and Adrift.rails(v).all(func(e: Dictionary) -> bool: return not e.torn), "лёгкий ящик сполз к перилам и остался: %.1f" % tied.xf.origin.x)
	v._free_part(tied)
	# Тяжёлое с разгона выламывает секцию и уходит за борт.
	var heavy := Magazine.put(v, full.call(), {"at": at, "yaw": 0.0}, 0)
	var loose := G.loose.get_child_count()
	_heel(v, -16.0 * side, 6.0)
	var torn := Adrift.rails(v).filter(func(e: Dictionary) -> bool: return e.torn)
	t.ok(not heavy in v.parts, "ящик ушёл за борт")
	t.ok(torn.size() == 1, "выломана одна секция перил: %d, журнал %s" % [torn.size(), v.adrift.log])
	t.ok(G.loose.get_child_count() > loose, "в воду ушла вещь, обломки рядом")
	crew.mend.refresh(true)
	t.ok(crew.mend.wrecks.size() == 1, "в списке повреждений: %s" % crew.mend.note())
	# Просто стоит на палубе, не привязанное и не поставленное: в шторм едет так же.
	G.sky.wind = 2.0
	var b := G.loose.spawn(full.call(), v.global_transform * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.24, 0)), Vector3.ZERO)
	b.freeze = true
	v.global_basis = Basis(Vector3.UP, 0.5)
	b.global_transform = v.global_transform * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.24, 0))
	v.adrift._look = 0
	v.adrift._gather()
	var own := Stock.all(v, "shotbox")
	t.ok(b.is_queued_for_deletion() and own.size() == 1 and Adrift.loose(own[0]), "вещь, стоявшая на палубе, стала незакреплённым грузом: %d" % own.size())
	for p in own:
		v._free_part(p)
	G.sky.wind = 0.1
	# Внутри: гамак, чужой припас, дверь.
	v.adrift.log.clear()
	var low: Dictionary = Berth.levels(v)[0]
	var z := 0.0
	for c: int in low.wide:
		if float(low.wide[c][1]) - float(low.wide[c][0]) > 2.6 and absf(c * 0.25 + 2.5) < absf(z + 2.5) and low.walls.all(func(w: float) -> bool: return absf(w - c * 0.25) > 1.0):
			z = c * 0.25
	var floor_ := float(low.y)
	v.attach("hammock", v.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.55 * side, floor_ + Berth.HANG, z)), Items.get_def("hammock").part.size, {"ends": [0.0, 0.55, 1.35]})
	var net: Build.Piece = v.parts[-1]
	var keg := Magazine.put(v, {"id": "powderkeg", "n": 1, "load": [{"id": "gunpowder", "n": 100}]}, {"at": Vector3(0.95 * side, floor_, z), "yaw": 0.0}, 0)
	heavy = Magazine.put(v, full.call(), {"at": Vector3(-0.9 * side, floor_, z), "yaw": 0.0}, 0)
	_heel(v, -20.0 * side, 5.0)
	print("    журнал ", v.adrift.log)
	t.ok(not net in v.parts and v.adrift.log.has("net"), "гамак на пути порван")
	t.ok(heavy in v.parts, "сквозь борт изнутри не уходит")
	print("    бочонок цел: ", keg in v.parts)
	var bulk: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") == "bulk" and (p.data.get("door", false) or p.size.y > Shaped.DOOR.y + 0.14):
			bulk = p
	if bulk and not bulk.data.get("door", false):
		var d: Dictionary = bulk.data.duplicate(true)
		d.door = true
		d.open = false
		Yard.replace(bulk, v, d)
		bulk = v.parts[-1]
	if bulk == null:
		print("    на этом судне переборок с дверью нет: дверь не проверена")
	else:
		if heavy in v.parts:
			v._free_part(heavy)
		var dz := bulk.xf.origin.z
		var dy := bulk.xf.origin.y - bulk.size.y * 0.5
		var c := bulk.xf * Vector3(0, 0, float(Shaped.doors_of(bulk.data)[0]))
		var from := 2.2 if Berth.level_at(v, dy + 0.3).wide.has(floori((dz + 2.2) / 0.25)) else -2.2
		heavy = Magazine.put(v, full.call(), {"at": Vector3(c.x, float(Berth.level_at(v, dy + 0.3).y), dz + from), "yaw": 0.0}, 0)
		_heel(v, 20.0 * signf(from), 4.0, Vector3.RIGHT)
		t.ok(v.adrift.log.has("door"), "дверь переборки выбита: %s, ящик z %.1f, стена %.1f" % [v.adrift.log, heavy.xf.origin.z, dz])
		if heavy in v.parts:
			v._free_part(heavy)
	# Починка: перила и дверь.
	v.global_basis = Basis(Vector3.UP, 0.5)
	for p in Stock.all(v):
		v._free_part(p)
	v.set_physics_process(true)
	v.freeze = false
	crew.mend.refresh(true)
	var broke := crew.mend.wrecks.size()
	var secs := await _wait(t, 240.0, func() -> bool: return crew.mend.wrecks.is_empty())
	t.ok(broke > 0 and crew.mend.wrecks.is_empty() and Adrift.rails(v).all(func(e: Dictionary) -> bool: return not e.torn), "отряд починил сам за %.0f с: было сломано %d" % [secs, broke])


## Настоящий шторм: какой крен бывает и что делает команда с непривязанным.
func _s(t: Node) -> void:
	print("  --- шторм")
	var v := await _ship(t, "brig", 1)
	crew.mates[0].role = "helm"
	var q: Dictionary = Magazine.butts(v)[0]
	var tied := Magazine.put(v, {"id": "waterbutt", "n": 1, "water": 100.0}, q, 1)
	var was := tied.xf.origin
	Hold.take(v, "rope", Hold.count(v, "rope"))
	var free := Magazine.put(v, {"id": "shotbox", "n": 1, "load": [{"id": "stone", "n": 30}]}, {"at": Vector3(0, float(Berth.levels(v)[-1].y), 0.4), "yaw": 0.0}, 0)
	var from := free.xf.origin
	G.sky.set_weather("storm", 3.0)
	G.sky.rain = 1.0
	G.sky.wind = 2.0
	var most := 0.0
	var pull := 0.0
	Engine.time_scale = 3.0
	for i in 60:
		await t.sec(1.0)
		G.player.global_position = v.global_position + Vector3(0, 14, 0)
		most = maxf(most, rad_to_deg(acos(clampf(v.global_basis.y.y, -1.0, 1.0))))
		if v.adrift:
			pull = maxf(pull, v.adrift.tilt)
	Engine.time_scale = 1.0
	print("    крен до %.1f, уклон с рывками до %.2f, волна %.2f, ящик ушёл на %.2f м, журнал %s" % [most, pull, G.water.amp, free.xf.origin.distance_to(from), v.adrift.log if v.adrift else "-"])
	t.ok(tied in v.parts and tied.xf.origin.is_equal_approx(was), "привязанная бочка на месте")
	t.ok(v.adrift != null, "качку считают")


## Разгрузить и снарядить, уйти в шлюпках, записать: припас нигде не теряется и не появляется из ничего.
func _g(t: Node) -> void:
	print("  --- вместе с другими приказами")
	var v := await _ship(t, "brig", 4)
	var gun := 0
	for d: Dictionary in Magazine.decks(v):
		if int(d.guns) > 0:
			gun = int(d.lv)
	Magazine.put(v, {"id": "shotbox", "n": 1, "load": [{"id": "stone", "n": 30}]}, Magazine.racks(v, gun)[0], 2)
	Magazine.put(v, {"id": "powderkeg", "n": 1, "load": [{"id": "gunpowder", "n": 90}]}, Magazine.kegs(v, -1)[0], 1)
	Magazine.put(v, {"id": "waterbutt", "n": 1, "water": 100.0}, Magazine.butts(v)[0], 1)
	Hold._seen.clear()
	var pails := Hold.count(v, "bucket")
	Hold._seen.clear()
	# Шлюпки: воду из открытой бочки берут вёдрами.
	var goods := {}
	for q: Array in Breaker.goods(v):
		goods[q[0]] = int(q[1])
	t.ok(int(goods.get("bucket_water", 0)) == pails and pails >= 3 and int(goods.get("bucket", 0)) == 0, "в шлюпки пойдёт воды вёдер: %d" % int(goods.get("bucket_water", 0)))
	t.ok(Breaker.take(v, "bucket_water", 2) and Hold.count(v, "bucket") == pails - 2 and is_equal_approx(float(_of(v, "waterbutt")[0].data.st.water), 80.0), "два ведра зачерпнули: в бочке %.0f" % _of(v, "waterbutt")[0].data.st.water)
	# Разгрузка: снимают с содержимым, воду выплёскивают, возвращают привязанным.
	var j := Refit.Job.new()
	j.v = v
	j.s = crew
	var mine: Array = j.collect().filter(func(q: Dictionary) -> bool: return Stock.has(q.st.id))
	t.ok(mine.size() == 3, "разгрузка видит припас: %d" % mine.size())
	var kinds := mine.map(func(q: Dictionary) -> String: return q.k)
	t.ok(kinds.has("powder"), "порох несут порохом: %s" % [kinds])
	for q: Dictionary in mine:
		if q.st.id == "waterbutt":
			t.ok(float(q.kg) < 20.0, "бочку несут пустой: %.0f кг" % q.kg)
		j.take(q)
	t.ok(Stock.all(v).is_empty(), "с судна сняли")
	for q: Dictionary in mine:
		j.put(q)
	var box := _of(v, "shotbox")
	t.ok(box.size() == 1 and Stock.count(box[0].data.st) == 30 and int(box[0].data.ropes) == 2, "ящик вернулся с ядрами и привязан")
	t.ok(_of(v, "powderkeg").size() == 1 and Stock.count(_of(v, "powderkeg")[0].data.st) == 90, "порох вернулся")
	t.ok(_of(v, "waterbutt").size() == 1 and float(_of(v, "waterbutt")[0].data.st.water) == 0.0, "бочка вернулась пустой")
	crew.stock.given = true
	crew.stock.shot[gun] = 2
	crew.stock.water = 2
	t.ok(int(j.needs().stone) >= 80 and int(j.needs().get("bucket", 0)) == 1, "снаряжая, берут и ядра к ящикам: %d" % int(j.needs().stone))
	# Начатое: доски сколоченной бочки не пропадают ни в записи, ни когда дело брошено.
	var had := Hold.count(v, "plank") + crew.count("plank")
	crew.stock.jobs.append({"k": "set", "id": "waterbutt", "made": true, "held": {"rope": 1}, "m": crew.mates[0], "p": "bear"})
	var back: Dictionary = crew.stock.save().back
	t.ok(int(back.get("plank", 0)) == 6 and int(back.get("rope", 0)) == 2, "ноша в записи: %s" % back)
	crew.stock.drop(crew.stock.jobs[-1])
	Hold._seen.clear()
	t.ok(Hold.count(v, "plank") + crew.count("plank") == had + 6, "брошенное вернулось в запас")
	crew.breaker.job = {"k": "sink"}
	t.ok(not crew.breaker.on() or crew.stock.busy(v), "покидают судно - припасом не занимаются")
	crew.breaker.job = {}


## Суда деревень: стоят с припасом на палубе, и расстановка не тормозит кадр.
func _d(t: Node) -> void:
	print("  --- для вида")
	for n: String in ["ketch", "brig", "galleon", "indiaman"]:
		var v := Shipwright.spawn(n, Transform3D(Basis.IDENTITY, R.Y._sea()))
		await t.sec(2.0)
		var u := Time.get_ticks_usec()
		Magazine.dress(v)
		var ms := (Time.get_ticks_usec() - u) / 1000.0
		var all := Stock.all(v)
		print("    %s: ящиков %d, бочек %d, порох %d, за %.1f мс" % [n, Stock.all(v, "shotbox").size(), Stock.all(v, "waterbutt").size(), Stock.all(v, "powderkeg").size(), ms])
		t.ok(all.all(func(p: Build.Piece) -> bool: return int(p.data.ropes) > 0) and (n == "ketch" or not all.is_empty()), "%s: припас стоит и привязан" % n)
		v.lost = true
		v.queue_free()
		await t.sec(0.5)


func _k(t: Node) -> void:
	print("  --- кадры")
	var v := await _ship(t, "galleon", 5)
	G.sky.time = 3.42
	var gun := 0
	for d: Dictionary in Magazine.decks(v):
		if int(d.guns) > 0:
			gun = int(d.lv)
	var n := 0
	for q: Dictionary in Magazine.racks(v, gun).slice(0, 3):
		var b := Magazine.put(v, {"id": "shotbox", "n": 1, "load": [{"id": "stone", "n": [40, 26, 12][n]}]}, q, 1)
		n += 1
		if n == 1:
			var c := v.global_transform * b.xf.origin
			var inn := v.global_basis * Vector3(-signf(b.xf.origin.x), 0, 0)
			await _snap(t, v, c + inn * 1.7 + v.global_basis.z * 0.9 + Vector3(0, 1.0, 0), c, "mg_shot")
			await _snap(t, v, c + inn * 2.6 + v.global_basis.z * 2.6 + Vector3(0, 1.5, 0), c, "mg_guns")
	var w := Magazine.put(v, {"id": "waterbutt", "n": 1, "water": 110.0}, Magazine.butts(v)[0], 1)
	var c := v.global_transform * w.xf.origin
	await _snap(t, v, c + v.global_basis * Vector3(-1.2 * signf(w.xf.origin.x + 0.01), 1.1, 1.3), c, "mg_butt")
	var k := Magazine.put(v, {"id": "powderkeg", "n": 1, "load": [{"id": "gunpowder", "n": 100}]}, Magazine.kegs(v, -1)[0], 1)
	c = v.global_transform * k.xf.origin
	await _snap(t, v, c + v.global_basis * Vector3(-1.2 * signf(k.xf.origin.x), 0.9, 0.9), c, "mg_powder")
	# Пролом в перилах: одна секция, соседние целы.
	var rails := Adrift.rails(v)
	rails.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return absf(x.at.x) > absf(y.at.x))
	if not rails.is_empty():
		var r: Dictionary = rails[0]
		if v.adrift == null:
			v.adrift = Adrift.new(v)
		v.adrift._break_rail(r)
		await t.sec(0.5)
		c = v.global_transform * (r.at as Vector3)
		await _snap(t, v, c + v.global_basis * Vector3(-2.4 * signf(r.at.x), 1.1, 1.6), c, "mg_rail")
		await _snap(t, v, c + v.global_basis * Vector3(4.5 * signf(r.at.x), 1.0, 2.5), c, "mg_rail_out")
	w.data.st.water = 30.0
	crew.stock.water = 1
	crew.stock._source = {"kind": "side"}
	crew.stock._source_t = 1e9
	var got := {}
	for i in 1800:
		await t.get_tree().process_frame
		for j: Dictionary in crew.stock.jobs:
			var q := crew.person(j.m)
			if q == null:
				continue
			var f := Vector3(-sin(q._yaw), 0, -cos(q._yaw))
			var x := f.cross(Vector3.UP)
			var me := q.global_position + Vector3(0, 0.95, 0)
			if j.k == "water" and j.p == "back" and float(j.get("t", 0.0)) > 0.62 and not got.has("pour"):
				got.pour = true
				await _snap(t, v, me + f * 0.6 + x * 1.9 + Vector3(0, 0.55, 0), me + f * 0.4 - Vector3(0, 0.15, 0), "mg_pour")
			elif j.k == "sip" and j.p == "sip" and float(j.get("t", 0.0)) > 0.8 and not got.has("sip"):
				got.sip = true
				await _snap(t, v, me + f * 1.4 + x * 1.2 + Vector3(0, 0.4, 0), me + Vector3(0, 0.2, 0), "mg_sip")
		if got.size() > 1:
			break
	print("    сняты ", got.keys())
	t.ok(got.has("pour"), "человек льёт ведро в бочку")


func _snap(t: Node, v: Vehicle, e: Vector3, to: Vector3, n: String) -> void:
	var was := Engine.time_scale
	Engine.time_scale = 0.01
	var P := G.player
	P.set_physics_process(false)
	P.global_position = e - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - e
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	for i in 7:
		v._look = -1.0
		await t.get_tree().process_frame
	await t.shot(n)
	Engine.time_scale = was
	print("      снято ", n)
