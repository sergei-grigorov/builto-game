extends RefCounted
## Край ближнего круга: на виду никто не появляется и не тает. Арг: t - путники мимо, w - набег,
## q - в тихой округе кто-нибудь да идёт, s - запись и загрузка посреди дальнего рейса, каравана и дороги.

var T: Node
var bad: Array = []
var only_war := false  # павших в бою не считаем
var _was := {}
var _here := {}


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "twq"
	if only.contains("t"):
		await _trek()
	if only.contains("w"):
		await _raid()
	if only.contains("q"):
		await _quiet()
	if only.contains("s"):
		await _saved(seed_v)


## Один кадр надзора: кто из пришлых появился или пропал на глазах.
func _look() -> void:
	Rim._fresh = 0.0
	var now := {}
	for q in G.folk.people:
		if is_instance_valid(q) and not q.is_queued_for_deletion() and not q.dead and q.brain and q.brain.ghost:
			now[q.get_instance_id()] = [q.global_position, q.pname, q.brain is Leaver and (q.brain as Leaver).door and G.flat((q.brain as Leaver).goal).distance_to(G.flat(q.global_position)) < 4.5, q.village, q.index]
	for id: int in now:
		if not _was.has(id) and not _here.has(id) and not Rim.hidden(now[id][0], Rim.MAN - 16.0) and not Comings.behind(now[id][0]):
			bad.append("%s появился в %.0f м" % [now[id][1], (now[id][0] as Vector3).distance_to(G.player.global_position)])
	for id: int in _was:
		if not now.has(id) and G.folk.farewell.list.any(func(r: Variant) -> bool: return is_instance_valid(r) and r.who == _was[id][1]):
			print("    погиб: ", _was[id][1])  # тело лежит на месте
			continue
		if not now.has(id) and not _was[id][2] and not Rim.hidden(_was[id][0]) and not (only_war and not Kin.has(_was[id][3], _was[id][4])) and not (is_instance_id_valid(id) and not (instance_from_id(id) as Node).is_queued_for_deletion()):
			bad.append("%s пропал в %.0f м" % [_was[id][1], (_was[id][0] as Vector3).distance_to(G.player.global_position)])
	_was = now
	_here.clear()
	for q in G.folk.people:
		if is_instance_valid(q):
			_here[q.get_instance_id()] = true  # жителя позвали на дело - он не из воздуха


func _watch(sec: float, until := Callable(), look := Callable()) -> void:
	var end := G.sky.time + sec / Sky3D.DAY
	while G.sky.time < end:
		if look.is_valid():
			_face(look.call())
		await T.get_tree().process_frame
		_look()
		if until.is_valid() and until.call():
			return


func _face(p: Vector3) -> void:
	var d := p - G.player.global_position
	if d.length() > 1.0:
		G.player.yaw = atan2(-d.x, -d.z)


func _stand(p: Vector3) -> void:
	p.y = G.world.top(p.x, p.z) + 1.0
	await T.put(p)
	await T.sec(7.0)
	_was = {}
	_look()
	bad.clear()


func _pair() -> Array:
	var all := G.folk.around(G.player.global_position, 3)
	for a: Dictionary in all:
		for b: Dictionary in all:
			var d := G.flat(a.p).distance_to(G.flat(b.p))
			if a.id == b.id or d < 330.0 or d > 850.0:
				continue
			var wet := false
			for i in 60:
				var p := (a.p as Vector3).lerp(b.p, i / 59.0)
				wet = wet or G.world.water_level(p.x, p.z) > -900.0
			if not wet:
				return [a, b]
	return []


func _trek() -> void:
	var F := G.folk
	var two := _pair()
	T.ok(two.size() == 2, "две деревни с сухой дорогой")
	if two.is_empty():
		return
	var a: Dictionary = two[0]
	var b: Dictionary = two[1]
	F.trek.list.clear()
	var len := G.flat(a.p).distance_to(G.flat(b.p))
	var d := ((b.p - a.p) as Vector3).normalized()
	await _stand((a.p as Vector3).lerp(b.p, 0.5) + d.cross(Vector3.UP) * 14.0)
	F.trek.list.clear()
	var t := F.trek.start(a, b)
	T.ok(not t.is_empty(), "вышли: %d" % int(t.get("n", 0)))
	if t.is_empty():
		return
	t.at = len * 0.5 - 150.0
	var n := int(t.n)
	var most := [0, 0.0]
	Engine.time_scale = 3.0
	await _watch(330.0, func() -> bool:
		var men: Array = (F.trek._men.get(t.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q))
		if men.size() > int(most[0]):
			most[0] = men.size()
			most[1] = (men[0] as Person).global_position.distance_to(G.player.global_position)
		return float(t.at) > len * 0.5 + 145.0, func() -> Vector3: return F.trek.place(t))
	Engine.time_scale = 1.0
	T.ok(int(most[0]) == n, "мимо прошли все: %d из %d, показались в %.0f м" % [most[0], n, most[1]])
	T.ok(float(t.at) > len * 0.5 + 120.0, "и ушли дальше: %.0f м из %.0f" % [float(t.at), len])
	T.ok(bad.is_empty(), "на глазах никто не появился и не пропал: %s" % str(bad.slice(0, 6)))
	var q: Dictionary = JSON.parse_string(JSON.stringify(F.trek.save()))[0] if not F.trek.list.is_empty() else {}
	T.ok(absf(float(q.get("at", -1.0)) - float(t.at)) < 1.0 and int(q.get("n", 0)) == n, "запись посреди пути")
	F.trek._drop(t)


func _raid() -> void:
	var F := G.folk
	var two := _pair()
	if two.is_empty():
		return
	var a: Dictionary = two[0]
	var b: Dictionary = two[1]
	await _stand(b.p + Vector3(6, 0, 6))
	await _watch(3.0)
	for v: Dictionary in two:
		v.pop = maxi(int(v.pop), 9)
	T.ok(F._live.has(b.id), "деревня живая")
	_face(a.p)
	bad.clear()
	only_war = true
	F.war.strike(a, b)
	T.ok(not F.war.raid.is_empty(), "набег: %d" % int(F.war.raid.get("n", 0)))
	_look()
	T.ok(bad.is_empty(), "воины вышли не на глазах: %s" % str(bad.slice(0, 6)))
	Engine.time_scale = 3.0
	await _watch(240.0, func() -> bool: return F.war.raid.is_empty())
	await _watch(60.0)
	Engine.time_scale = 1.0
	T.ok(F.war.raid.is_empty(), "бой кончился")
	T.ok(bad.is_empty(), "и ушли своими ногами: %s" % str(bad.slice(0, 6)))
	only_war = false


func _quiet() -> void:
	var F := G.folk
	var two := _pair()
	if two.is_empty():
		return
	for v: Dictionary in F.around(two[0].p, 2):
		v.born = true
		v.pop = maxi(int(v.pop), 6)
	await _stand((two[0].p as Vector3).lerp(two[1].p, 0.55) + Vector3(5, 0, 5))
	F.trek.list.clear()
	G.sky.time = floorf(G.sky.time) + 1.4
	for i in 8:
		F.trek._calm = -9.0
		F.trek._stir()
		if not F.trek.list.is_empty():
			break
		await _watch(1.0)
	T.ok(not F.trek.list.is_empty(), "в тихой округе кто-то уже идёт")
	if F.trek.list.is_empty():
		return
	var t: Dictionary = F.trek.list[-1]
	var far := G.flat(F.trek.place(t)).distance_to(G.flat(G.player.global_position))
	T.ok(far > 60.0 and far < 330.0, "и недалеко: %.0f м" % far)
	Engine.time_scale = 3.0
	await _watch(200.0, func() -> bool: return F.trek._men.has(t.id))
	Engine.time_scale = 1.0
	T.ok(F.trek._men.has(t.id), "дошёл до игрока живым")
	T.ok(bad.is_empty(), "и не из воздуха: %s" % str(bad.slice(0, 6)))
	# Море: проходящее судно начинается записью за краем.
	var D := F.dockside
	var n := D.far.size()
	for i in 40:
		D._calm = -9.0
		if D._plots.is_empty():
			D._passing()
		await T.sec(0.25)
		if D.far.size() > n:
			break
	print("      проходящих судов: ", D.far.size() - n, " портов рядом ", Dockside._coast(G.player.global_position, 2).size())


## Сохранить, закрыть мир и открыть заново, как это делает игрок.
func _again(seed_v: int) -> void:
	var dir := Saver.create("Край", seed_v)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	Engine.time_scale = 1.0
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(seed_v, dir, rules)
	G.saver.path = ""
	Saver.erase(dir)
	G.opt.tips = false


## Все рейсы с этим номером, и настоящие, и в записи: должен быть ровно один.
func _voyages(id: int) -> Array:
	return (G.folk.harbor.trips + G.folk.dockside.far).filter(func(t: Dictionary) -> bool: return int(t.id) == id)


func _bodies(who: Array) -> Array:
	return who.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Node).is_queued_for_deletion())


func _saved(seed_v: int) -> void:
	# Дорога: игрок стоит прямо у неё, путники рядом.
	var two := _pair()
	T.ok(two.size() == 2, "две деревни с сухой дорогой")
	if two.size() == 2:
		var a: Dictionary = two[0]
		var b: Dictionary = two[1]
		var len := G.flat(a.p).distance_to(G.flat(b.p))
		await _stand((a.p as Vector3).lerp(b.p, 0.5) + (b.p - a.p as Vector3).normalized().cross(Vector3.UP) * 12.0)
		G.folk.trek.list.clear()
		var t := G.folk.trek.start(a, b)
		t.at = len * 0.5 - 30.0
		t.n = 3
		t.food = 7.0
		await T.sec(4.0)
		var id := int(t.id)
		var at := float(t.at)
		await _again(seed_v)
		await T.sec(5.0)
		var got: Array = G.folk.trek.list.filter(func(q: Dictionary) -> bool: return int(q.id) == id)
		T.ok(got.size() == 1 and int(got[0].n) == 3 and absf(float(got[0].get("food", 0.0)) - 7.0) < 0.01, "путники после загрузки те же и с той же ношей: %d" % got.size())
		if got.size() == 1:
			var men := _bodies(G.folk.trek._men.get(got[0].id, []))
			T.ok(men.size() == 3, "рядом с игроком живых ровно трое: %d" % men.size())
			T.ok(absf(float(got[0].at) - at) < 40.0, "и там же, где были: %.0f м -> %.0f м" % [at, float(got[0].at)])
	# Вода: караван под боком, а судно вот-вот покажется.
	var w := {}
	var way: Array = []
	for q: Dictionary in G.folk.around(G.player.global_position, 6):
		if not way.is_empty() or not G.folk._shore(q) or q.get("shore") == null:
			continue
		var from := Harbor.dock(q, 14.0)
		for i in 4:
			var o := Dockside._open(from, 1.6)
			if way.is_empty() and o != Vector3.INF and from.distance_to(o) > 480.0:
				way = Harbor.fairway(from, o, 1.6)
				w = q
	T.ok(way.size() > 1, "порт с выходом в море: %s" % w.get("name", "-"))
	if way.size() < 2:
		return
	var here := Exodus.shore_near(way[0], 60.0)
	await _stand(here if here != Vector3.INF else w.p)
	var D := G.folk.dockside
	var line := Rim.walk(way[0], way.slice(1).map(func(p: Vector3) -> Array: return G.arr(p)), 440.0)
	var back := way.filter(func(p: Vector3) -> bool: return p.distance_to(way[0]) < (line[0] as Vector3).distance_to(way[0]) - 20.0)
	back.reverse()
	var spot := {"slot": "b0", "at": G.arr(way[0]), "yaw": 0.0, "road": false, "gate": G.arr(way[0])}
	var t := D._trip(w, w, null, "cutter", spot, line[0])
	G.folk.harbor.trips.erase(t)
	t.way = back.map(func(p: Vector3) -> Array: return G.arr(p))
	t.leg = "out"
	t.fresh = true
	t.load = {"cloth": 9, "plank": 5}
	D._remember(t)
	var id := int(t.id)
	var f := Caravan.make(way, ["tent", "fire", ""], 4, true)  # путь длинный: за время проверки не доплывут
	f.rafts[2].load = {"log": 12}
	f.at = 25.0
	var men := []
	for i in 4:
		men.append({"village": w.id, "index": 700 + i, "name": "Путник %d" % i, "work": "hunter"})
	var band := {"id": 4242, "men": men, "kind": "bored", "at": G.arr(Caravan.head(f)), "way": [], "to": "", "step": "float", "t": 0.0, "last": G.sky.time, "nap": "", "raft": f}
	G.folk.exodus.bands.append(band)
	await T.sec(3.0)
	var was := Rim.sight()
	print("      до записи: рейсов ", _voyages(id).size(), ", людей на плотах ", _bodies(G.folk.exodus._men.get(4242, [])).size(), ", видно до ", was)
	await _again(seed_v)
	for i in 3:
		await T.sec(5.0)
		var v := _voyages(id)
		T.ok(v.size() == 1, "судно одно: %d" % v.size())
		if v.size() == 1 and v[0].leg == "out":
			T.ok(int(v[0].load.get("cloth", 0)) == 9 and int(v[0].load.get("plank", 0)) == 5, "груз при нём: %s" % str(v[0].load))
	var list: Array = G.folk.exodus.bands.filter(func(q: Dictionary) -> bool: return int(q.id) == 4242)
	T.ok(list.size() == 1 and (list[0].men as Array).size() == 4, "ватага одна, людей в записи %d" % (list[0].men.size() if list.size() == 1 else -1))
	if list.size() != 1:
		return
	var live := _bodies(G.folk.exodus._men.get(list[0].id, []))
	T.ok(live.size() == 4, "живых на плотах %d" % live.size())
	T.ok(G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and not q.is_queued_for_deletion() and q.index >= 700 and q.index < 704).size() == 4, "двойников нет")
	T.ok(list[0].has("raft"), "всё ещё в пути на плотах: %s" % list[0].step)
	if not list[0].has("raft"):
		return
	T.ok(int(list[0].raft.rafts[2].load.get("log", 0)) == 12, "брёвна на плоту: %s" % str(list[0].raft.rafts[2].load))
	# Дошло до порта: груз на складе или ещё на судне, но не дважды.
	var town: Dictionary = G.folk.villages[w.id]
	town.stock_day = G.sky.day()
	var v := _voyages(id)[0] as Dictionary
	if not is_instance_valid(v.get("ship")):
		var cloth := int(town.get("stock", {}).get("cloth", 0)) + int(v.load.get("cloth", 0))
		v.last = G.sky.time - 600.0 / Sky3D.DAY
		D = G.folk.dockside
		D._reckon(v)
		D._unload(v, 1.0)
		T.ok(int(town.stock.get("cloth", 0)) + int(v.load.get("cloth", 0)) == cloth, "выгрузили по часам, ткани столько же: %d" % cloth)
	else:
		print("      судно уже настоящее, разгрузку проверяет dockside o")
