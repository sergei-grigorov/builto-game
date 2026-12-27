extends RefCounted
## Чужой дом: ночью крадёшься - спят (q), шумишь - просыпаются и просят уйти (n), днём жилец приходит, ворчит и бьёт (d), вышел
## вовремя - всё спокойно и второй раз терпят меньше (o), друга не бьют (f), таверна и свой дом - не чужие (x).

var P: Player
var T: Trespass
var v: Dictionary
var r: Dictionary  # комната: {home, gate}


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "qndofx"
	P = G.player
	T = G.folk.trespass
	for q in G.folk.around(P.global_position, 14):
		if q.style == "wood" and not q.has("empty") and not Fate.holds(q):
			Ages.hurry(q)
			if (q.done as Array).size() > 4 and int(q.pop) > 3:
				v = q
				break
	t.ok(not v.is_empty(), "деревня из брёвен есть")
	if v.is_empty():
		return
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.stand(t.ground(v.p.x - 9, v.p.z - 5) + Vector3(0, 0.6, 0))
	await t.till(func() -> bool: return is_instance_valid(v.get("crew")) and G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and not q.guest).size() > 3, 40.0)
	v.queue.clear()
	v.erase("site")
	v.stage = ""
	v.work = -500.0
	# На виду живут не все, и каждому хватает своего двора: двоих селим вместе сами.
	var kin := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, v) and not (q as Person).kid and not (q as Person).guest and (q as Person).brain == null and not Doorway.of(v, (q as Person).home).is_empty())
	if kin.size() > 1:
		(kin[1] as Person).home = (kin[0] as Person).home
	for d: Vector3 in G.folk.dwellings(v):
		var home := d + Vector3(0, 0.4, 0)
		var g := Doorway.of(v, home)
		if g.is_empty():
			continue
		var x := {"v": v, "home": home, "gate": g}
		if Trespass.tenants(x).size() > 1:
			r = x
			break
	t.ok(not r.is_empty(), "дом, где живут хотя бы двое")
	if r.is_empty():
		return
	for c: String in only:
		await _calm(t)
		await call("_" + c, t)


## Чистый лист: игрок на улице, жильцы сами по себе, память стёрта.
func _calm(t: Node) -> void:
	P.want_crouch = false
	P.stick = Vector2.ZERO
	await t.put((r.gate.way as PackedVector3Array)[-1] + ((r.gate.f as Transform3D).basis.z * -4.0) + Vector3(0, 0.6, 0))
	await t.sec(3.0)
	for q in G.folk.people:
		if is_instance_valid(q) and q.brain is Trespass.Host:
			q.brain = null
	v.rep = 0
	v.erase("pry")
	P.health = 100.0
	T._seen = {}


## Точка в комнате: x вбок от двери, z вглубь.
func _in(x: float, z: float) -> Vector3:
	return (r.gate.f as Transform3D) * Vector3(x, float(r.gate.y) + 0.15, z)


func _hosts() -> Array:
	return G.folk.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.brain is Trespass.Host)


## Ночь: уложить деревню.
func _bed(t: Node) -> void:
	G.sky.time = floorf(G.sky.time) + 0.97
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q.guest:
			q._drop_steps()
			q._t = 0.0
			q.global_position = q.home
	await t.till(func() -> bool: return Trespass.tenants(r).all(func(q: Person) -> bool: return q.state == "sleep"), 20.0)


## Ходить по комнате туда-сюда, пока не сбудется.
func _pace(t: Node, f: Callable, limit: float, sneak: bool) -> bool:
	P.want_crouch = sneak
	var i := [0]
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < limit * 1000.0:
		if f.call():
			return true
		i[0] += 1
		# Шаг задаём скоростью: на слабой машине стик не поспевает.
		P.velocity = (r.gate.f as Transform3D).basis.x * (1.0 if i[0] / 12 % 2 else -1.0) * (0.9 if sneak else 2.6) + Vector3(0, P.velocity.y, 0)
		await t.get_tree().physics_frame
	return f.call()


func _q(t: Node) -> void:
	await _bed(t)
	t.ok(Trespass.tenants(r).all(func(q: Person) -> bool: return q.state == "sleep"), "ночь, все спят: %d" % Trespass.tenants(r).size())
	await t.put(_in(0, 1.4))
	await t.sec(0.6)
	t.ok(not T.room.is_empty(), "игра знает, что игрок в чужом доме")
	var woke: bool = await _pace(t, func() -> bool: return not _hosts().is_empty(), 14.0, true)
	t.ok(not woke, "крадучись четырнадцать секунд - никто не проснулся")


func _n(t: Node) -> void:
	await _bed(t)
	await t.put(_in(0, 1.4))
	var t0 := Time.get_ticks_msec()
	var woke: bool = await _pace(t, func() -> bool: return not _hosts().is_empty(), 40.0, false)
	t.ok(woke, "топал - разбудил через %.1f с" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if not woke:
		print("    час %.1f, комната %s, на полу %s, скорость %.1f, слышали %s, жильцы %s" % [G.sky.hour(), T.room.keys(), P.is_on_floor(), P.ground_speed(), T._heard.values(), Trespass.tenants(r).map(func(q: Person) -> Array: return [q.state, snappedf(q.global_position.distance_to(P.global_position), 0.1), snappedf(q.global_position.y - P.global_position.y, 0.1)])])
		for q in G.folk.people:
			if is_instance_valid(q) and is_same(q.village, v):
				print("      %s №%d %s%s%s, разум %s, дом его в %.1f м от этого, выше на %.1f, сам в %.1f м" % [q.pname, q.index, q.state, " ребёнок" if q.kid else "", " чужой" if q.guest else "", q.brain.label(q).split("\n")[0] if q.brain else "-", G.flat(q.home - (r.home as Vector3)).length(), q.home.y - (r.home as Vector3).y, q.global_position.distance_to(r.home)])
		return
	var q: Person = _hosts()[0]
	t.ok(q.state == "sit" and not q._lying, "сел на постели")
	P.want_crouch = true
	t.ok(await t.till(func() -> bool: return T._seen.has("said"), 15.0), "просит уйти: %s" % T._seen.get("said", ""))
	var f := (r.gate.f as Transform3D).affine_inverse()
	await t.sec(3.0)
	var at := f * q.global_position
	t.ok(absf(at.x) > 0.6 or at.z > 1.5, "выход не загородил: %.1f вбок, %.1f от порога" % [at.x, at.z])
	t.ok(int(v.rep) == 0, "с первого раза имя цело")
	Engine.time_scale = 4.0
	t.ok(await t.till(func() -> bool: return int(T.room.get("stage", 0)) > 0, 30.0), "второе предупреждение: %s" % T._seen.said)
	Engine.time_scale = 1.0
	t.ok(_hosts().size() == Trespass.tenants(r).size(), "поднялся весь дом: %d" % _hosts().size())
	await t.put((r.gate.way as PackedVector3Array)[-1] + ((r.gate.f as Transform3D).basis.z * -5.0) + Vector3(0, 0.5, 0))
	t.ok(await t.till(func() -> bool: return Trespass.tenants(r).all(func(o: Person) -> bool: return o.brain == null and o.state == "sleep"), 30.0), "ушёл - легли обратно")
	t.ok(P.health > 99.0, "никто не дрался")


func _d(t: Node) -> void:
	G.sky.time = floorf(G.sky.time) + 0.42
	await t.till(func() -> bool: return Trespass.tenants(r).all(func(q: Person) -> bool: return q.state != "sleep"), 30.0)
	await t.put(_in(0, 1.6))
	P.want_crouch = true
	Engine.time_scale = 3.0
	t.ok(await t.till(func() -> bool: return not _hosts().is_empty(), 20.0), "жилец бросил дела и идёт")
	# Первым может крикнуть ребёнок: ждём самого хозяина.
	t.ok(await t.till(func() -> bool: return _hosts().any(func(q: Person) -> bool: return (q.brain as Trespass.Host).met), 40.0), "пришёл, спросил: %s" % T._seen.get("said", ""))
	if _hosts().is_empty():
		Engine.time_scale = 1.0
		return
	var q: Person = _hosts()[0]
	t.ok(Doorway.inside(r.gate, q.global_position), "он в доме")
	await t.sec(6.0)
	var at := (r.gate.f as Transform3D).affine_inverse() * q.global_position
	t.ok(absf(at.x) > 0.6 or at.z > 1.5, "выход свободен: %.1f вбок, %.1f от порога" % [at.x, at.z])
	var d := G.player.global_position - q.global_position
	t.ok(absf(angle_difference(q._yaw, atan2(-d.x, -d.z))) < 0.5, "не спускает глаз")
	t.ok(await t.till(func() -> bool: return int(T.room.get("stage", 0)) == 1, 60.0), "ворчит: %s" % T._seen.said)
	t.ok(int(v.rep) == 0 and P.health > 99.0, "пока только словами")
	t.ok(await t.till(func() -> bool: return int(T.room.get("stage", 0)) == 2, 40.0), "последний раз: %s" % T._seen.said)
	t.ok(await t.till(func() -> bool: return int(T._seen.get("hit", 0)) > 0, 60.0), "ударил")
	Engine.time_scale = 1.0
	t.ok(P.health < 97.0 and P.health > 20.0 and int(v.rep) < 0, "здоровья %.0f, репутация %d" % [P.health, int(v.rep)])
	await t.put((r.gate.way as PackedVector3Array)[-1] + ((r.gate.f as Transform3D).basis.z * -5.0) + Vector3(0, 0.5, 0))
	t.ok(await t.till(func() -> bool: return _hosts().is_empty(), 12.0), "вышел - отстал")
	var h := P.health
	await t.sec(3.0)
	t.ok(P.health >= h - 0.5, "следом с кулаками не бежит")


func _o(t: Node) -> void:
	G.sky.time = floorf(G.sky.time) + 0.45
	await t.put(_in(0, 1.6))
	await t.sec(1.5)
	await t.put((r.gate.way as PackedVector3Array)[-1] + ((r.gate.f as Transform3D).basis.z * -5.0) + Vector3(0, 0.5, 0))
	await t.sec(1.0)
	t.ok(_hosts().is_empty() and int(v.rep) == 0, "заглянул и вышел - никому дела нет")
	var k := Trespass.patience(v)
	v.pry = [G.sky.day(), 1]
	t.ok(Trespass.patience(v) < k * 0.7, "второй раз за день терпят меньше: %.2f против %.2f" % [Trespass.patience(v), k])
	v.pry = [G.sky.day() - 1, 3]
	t.ok(is_equal_approx(Trespass.patience(v), k), "назавтра забыли")
	v.rep = 60
	t.ok(Trespass.patience(v) > k * 1.8, "друга терпят дольше: %.2f" % Trespass.patience(v))


func _f(t: Node) -> void:
	G.sky.time = floorf(G.sky.time) + 0.42
	v.rep = 70
	await t.put(_in(0, 1.6))
	P.want_crouch = true
	Engine.time_scale = 5.0
	await t.till(func() -> bool: return int(T.room.get("stage", 0)) >= 3, 120.0)
	var said: String = T._seen.get("said", "")
	await t.sec(20.0)
	Engine.time_scale = 1.0
	t.ok(int(T._seen.get("hit", 0)) == 0 and P.health > 95.0, "друга не бьют: %s" % said)


func _x(t: Node) -> void:
	t.ok(T.where(_in(0, 1.6)).get("key", "") != "", "жилой дом - чужой")
	P.home = _in(0.5, 2.0)
	t.ok(T.where(_in(0, 1.6)).is_empty(), "а где своя постель - нет")
	P.home = Vector3.INF
	t.ok(T.where((r.gate.f as Transform3D) * Vector3(0, 0, -2.0)).is_empty(), "у порога снаружи - улица")
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if v.done[i] in ["pub", "market", "store", "hall", "jail", "smith"]:
			t.ok(T.where(G.vec(v.plots[i]) + Vector3(0, 0.6, 0)).is_empty(), "%s - место общее" % v.done[i])
