extends RefCounted
## Край ближнего круга: на виду никто не появляется и не тает. Арг: t - путники мимо, w - набег, l - лесорубы домой с брёвнами,
## q - в тихой округе кто-нибудь да идёт.

var T: Node
var bad: Array = []
var only_war := false  # павших в бою не считаем
var _was := {}


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "twlq"
	if only.contains("t"):
		await _trek()
	if only.contains("w"):
		await _raid()
	if only.contains("l"):
		await _logs()
	if only.contains("q"):
		await _quiet()


## Один кадр надзора: кто из пришлых появился или пропал на глазах.
func _look() -> void:
	Rim._fresh = 0.0
	var now := {}
	for q in G.folk.people:
		if is_instance_valid(q) and not q.is_queued_for_deletion() and not q.dead and q.brain and q.brain.ghost:
			now[q.get_instance_id()] = [q.global_position, q.pname, q.brain is Leaver and (q.brain as Leaver).door and G.flat((q.brain as Leaver).goal).distance_to(G.flat(q.global_position)) < 4.5, q.village, q.index]
	for id: int in now:
		if not _was.has(id) and not Rim.unseen(now[id][0], Rim.MAN - 16.0):
			bad.append("%s появился в %.0f м" % [now[id][1], (now[id][0] as Vector3).distance_to(G.player.global_position)])
	for id: int in _was:
		if not now.has(id) and not _was[id][2] and not Rim.unseen(_was[id][0]) and not (only_war and not Kin.has(_was[id][3], _was[id][4])) and not (is_instance_id_valid(id) and not (instance_from_id(id) as Node).is_queued_for_deletion()):
			bad.append("%s пропал в %.0f м" % [_was[id][1], (_was[id][0] as Vector3).distance_to(G.player.global_position)])
	_was = now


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


func _logs() -> void:
	var F := G.folk
	var v: Dictionary = {}
	for q in F.around(G.player.global_position, 2):
		if q.style in ["wood", "stone"] and v.is_empty():
			v = q
	await _stand(v.p + Vector3(9, 0, 12))
	v.pop = maxi(int(v.pop), 8)
	F._people(v)
	await T.sec(1.0)
	var at := Vector3.INF
	for i in 24:
		var p: Vector3 = v.p + Vector3(cos(i * 0.26), 0, sin(i * 0.26)) * 240.0
		if at == Vector3.INF and Exodus.land(p.x, p.z) and Exodus._dry(p, v.p):
			at = Vector3(p.x, G.world.top(p.x, p.z), p.z)
	T.ok(at != Vector3.INF, "лес посуху в 240 м")
	if at == Vector3.INF:
		return
	var c := F.lumber._depart(v, {"at": at, "way": {}})
	T.ok(not c.is_empty(), "ушли")
	if c.is_empty():
		return
	var souls := Kin.of(v).size()
	_look()
	bad.clear()  # это были жители деревни
	Engine.time_scale = 3.0
	await _watch(150.0, func() -> bool: return (F.lumber._men.get(c.id, []) as Array).is_empty(), func() -> Vector3: return at)
	T.ok((F.lumber._men.get(c.id, []) as Array).is_empty(), "скрылись из виду")
	c.logs = 14.0
	c.stage = "haul"
	c.t = G.sky.time
	var pile := func() -> float: return (v.crew as Crew).pile if is_instance_valid(v.get("crew")) else float(v.get("pile", 0.0))
	var was: float = pile.call()
	var seen := [0]
	await _watch(400.0, func() -> bool:
		seen[0] = maxi(seen[0], (F.lumber._men.get(c.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person)._load.visible).size())
		return not c in F.lumber.list, func() -> Vector3: return Lumber.where(c, v))
	await _watch(20.0)
	Engine.time_scale = 1.0
	T.ok(not c in F.lumber.list, "вернулись")
	T.ok(seen[0] == int(c.n), "пришли с брёвнами на плече: %d из %d" % [seen[0], int(c.n)])
	T.ok(pile.call() >= was + 8.0 or pile.call() >= Crew.ROOM - 0.5, "брёвна в куче: %.0f -> %.0f" % [was, pile.call()])
	T.ok(Kin.of(v).size() == souls and (c.who as Array).all(func(i: int) -> bool: return G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and is_same(q.village, v) and q.index == i and not q.is_queued_for_deletion()).size() <= 1), "людей столько же, двойников нет")
	T.ok(bad.is_empty(), "на глазах никто не появился и не пропал: %s" % str(bad.slice(0, 6)))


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
