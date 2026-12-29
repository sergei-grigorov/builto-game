extends RefCounted
## Хулиган: связки, которые игрок ломал за минуту. Рубит стену острога выданным топором (b), дыру чинят, а сажают только в целый и пустой
## острог (a), прячет топор (c), миску приносят ногами (d) и всегда (n), лишних людей в камере не запирают (p), каша берётся из запасов деревни (q), мешок узника и хлеб носят руками (r), плату материалом уносят люди (u), роет (e), тихий ночной побег удаётся (f), ломает чужой дом (g), прячется в
## доме и за дверью (h), рубит пол второго этажа (i), несёт деревне выломанное (j), рубит забор (k), жжёт у стены (m), записи посреди дела и прежних сборок открываются (s), всё вперемешку
## по зерну (z). Всё время смотрит, что никто не пропал и не возник на глазах, а части игры друг другу не противоречат.

var T: Node
var P: Player
var F: Folk
var J: Jail
var O: Outcry
var W: RefCounted  # ходьба из run_jail
var v: Dictionary
var _on := false
var _at := Vector3.INF
var _moved := 0
var _bad := {}
var _close := {}  # кто вплотную и сколько уже


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "abcdefghijkmnpqrsuxyz"
	if not await ready(t, seed_v):
		return
	_guard()
	for c: String in only:
		print("--- ", c)
		await _calm()
		await call("_" + c)
	_on = false
	t.ok(_bad.is_empty(), "за всё время никто не пропал и не возник на глазах, противоречий нет: %s" % [_bad])


## Мир, деревня из брёвен и люди в ней. Этим же начинает run_cell.
func ready(t: Node, seed_v: int) -> bool:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	P = G.player
	F = G.folk
	J = F.jail
	O = F.outcry
	W = load("res://tests/run_jail.gd").new()
	W.T = t
	W.J = J
	for q in F.around(P.global_position, 14):
		if q.style == "wood" and not q.has("empty") and not Fate.holds(q) and not q.get("city", false):
			Ages.hurry(q)
			if (q.done as Array).size() > 5 and int(q.pop) > 4:
				v = q
				break
	t.ok(not v.is_empty(), "деревня из брёвен есть")
	if v.is_empty():
		return false
	G.sky.time = floorf(G.sky.time) + 0.40
	await t.stand(t.ground(v.p.x - 9, v.p.z - 5) + Vector3(0, 0.6, 0))
	v.pop = maxi(int(v.pop), 9)
	F._people(v)
	await t.till(func() -> bool: return is_instance_valid(v.get("crew")) and _folks().size() > 4, 40.0)
	v.queue.clear()
	v.erase("site")
	v.stage = ""
	v.work = -500.0
	print("    деревня %s, людей %d, домов %d, постройки %s" % [v.name, _folks().size(), F.dwellings(v).size(), v.done])
	return true


## Провал без слов и состояния не разобрать: печатает, что говорили последним.
func _ok(yes: bool, what: String) -> void:
	T.ok(yes, what)
	if not yes:
		print("      говорили: ", Array(G.told).slice(-6))
		var on := J.on.duplicate()
		for k: String in ["ids", "things", "at", "post"]:
			on.erase(k)
		print("      острог: ", on, " суд: ", F.trial.now.get("stage", "-"), " стражник: ", (J._frame().affine_inverse() * J.guard.global_position).snappedf(0.1) if not J.on.is_empty() and is_instance_valid(J.guard) else "-", " игрок: ", (J._frame().affine_inverse() * P.global_position).snappedf(0.1) if not J.on.is_empty() else P.global_position)


func _folks() -> Array:
	return F.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.kid and not q.guest)


# --- общие правила, смотрит дважды в секунду


func _seen(p: Vector3) -> bool:
	# Тем же взглядом, что и сама игра: дома, свёрнутые в модель, тоже заслоняют, а спящий не видит ничего.
	return p.distance_to(P.global_position) < 30.0 and not Rim.covered(p)


## Погиб: тело лежит на месте, см. Farewell.
func _fallen(name_: String) -> bool:
	return F.farewell.list.any(func(r: Variant) -> bool: return is_instance_valid(r) and r.who == name_)


static func _kind(b: Brain) -> String:
	if b == null:
		return ""
	for e: Array in [["Watch", Jail.Watch], ["Taker", Jail.Taker], ["Usher", Jail.Usher], ["Keeper", Jail.Keeper], ["Convict", Jail.Convict], ["Inmate", Jail.Inmate], ["Freed", Jail.Freed], ["Bailiff", Trial.Bailiff], ["Caller", Trial.Caller], ["Returner", Trial.Returner], ["Stander", Trial.Stander], ["Hand", Outcry.Hand], ["Bearer", Ward.Bearer], ["Leaver", Leaver]]:
		if is_instance_of(b, e[1]):
			return e[0]
	return "чужой разум"


func _blame(what: String) -> void:
	if not _bad.has(what):
		print("    НЕЛАДНО: ", what)
	_bad[what] = int(_bad.get(what, 0)) + 1


## Не пропал ли кто на глазах, не возник ли и не перескочил. Смотрит каждый шаг физики: за полсекунды человек успевал зайти за угол, и
## то, что было с ним там, игрока уже не касалось, а записывали это как прыжок на виду.
func _eyes() -> void:
	var was := {}
	while _on and is_instance_valid(T):
		await T.get_tree().physics_frame
		if not is_instance_valid(P) or G.player != P:
			return
		if not _on or _moved > 0:
			was.clear()
			continue
		var now := {}
		for q: Variant in F.people:
			if is_instance_valid(q) and not (q as Person).dead and not (q as Person).is_queued_for_deletion() and (q as Person).is_inside_tree():
				now[(q as Person).get_instance_id()] = [(q as Person).pname, (q as Person).global_position, _kind((q as Person).brain)]
		for id: int in was:
			var e: Array = was[id]
			if not now.has(id):
				if _seen(e[1]) and not _fallen(e[0]):
					_tell("пропал на глазах", e)
			elif (now[id][1] as Vector3).distance_to(e[1]) > 2.0 and (_seen(e[1]) or _seen(now[id][1])):
				_blame("перенёсся на %.1f м %s" % [(now[id][1] as Vector3).distance_to(e[1]), now[id]])
		if not was.is_empty():
			for id: int in now:
				if not was.has(id) and _seen(now[id][1]):
					_tell("возник на глазах", now[id])
		was = now


## Своих - стражу, суд, соседей - в вину, а о чужих, которых ведёт ветка деревни, только сообщают.
func _tell(what: String, e: Array) -> void:
	if e[2] in ["", "чужой разум"]:
		print("    чужой %s: " % what, e)
	else:
		_blame("%s %s" % [what, e])


func _guard() -> void:
	_on = true
	_eyes()
	while _on and is_instance_valid(T):
		await T.sec(0.5)
		if not is_instance_valid(P) or G.player != P:
			return
		if not _on or _moved > 0:
			_moved = maxi(0, _moved - 1)
			_at = P.global_position
			continue
		if _at != Vector3.INF and _at.distance_to(P.global_position) > 6.0:
			_blame("игрока перенесли на %.1f" % _at.distance_to(P.global_position))
		_at = P.global_position
		for q: Person in F.people:
			if is_instance_valid(q) and not q.dead and not q.kid and not J.on.has("nab") and not q.brain is Mate:
				var d := q.global_position - P.global_position
				if G.flat(d).length() > 0.42 or absf(d.y) > 1.0 or P.rest != "" or q.state == "sleep":
					_close.erase(q)
					continue
				_close[q] = int(_close.get(q, 0)) + 1
				if _close[q] == 3:  # полторы секунды: не разминулись, а стоит
					_blame("головой в глазах у игрока: %s" % (q.brain.get_script().get_global_name() if q.brain else "житель"))
		if not J.on.is_empty():
			var h: Dictionary = F.villages[J.on.v]
			if h.has("banned"):
				_blame("сидит и выгнан")
			if not F.trial.now.is_empty():
				_blame("сидит и судят у огня")
			if J.on.has("irons") and J.on.get("day", false):
				_blame("в кандалах и на работе")
			if J.on.get("day", false) and J.on.get("tied", false):
				_blame("связан и на работе")
			if not J.on.has("go") and not J.on.has("nab") and not J.on.has("yard") and not J.on.out and not J.on.get("day", false) and J.inside(P.global_position) and J.gate.is_empty() and J.on.get("open", false):
				_blame("заперт при открытой двери")


# --- подготовка


func _put(p: Vector3) -> void:
	_moved = 3
	await T.put(p)


func _calm() -> void:
	_moved = 1000
	if not J.on.is_empty():
		J._end(true)
	J.on = {}
	F.trial._over()
	F.trial.small.clear()
	F.trial.sites.clear()
	F.debts.list.clear()
	F.gossip.acts.clear()
	F.gossip._calm.clear()
	O.case = {}
	O.log.clear()
	O._marks.clear()
	for h: Dictionary in (v.get("holes", []) as Array).duplicate():
		h.erase("busy")
		O.lay(v, h)
	for k: String in ["case", "wanted", "banned", "book", "judged", "catch", "kills", "told", "pass", "holes", "robbed", "kept", "tools", "ran", "petty", "convicts", "haven"]:
		v.erase(k)
	if v.has("dug"):
		J.ward.fill(v)
	v.rep = 20
	v.food = 80.0
	v.court = G.sky.time + 50.0
	v.wild = true
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.left = {}
	P.bag.touch()
	P.health = 100.0
	P.energy = 100.0
	P.food = 70.0
	P.thirst = 70.0
	P.want_crouch = false
	P.stick = Vector2.ZERO
	if P.rest != "":
		P.stand_up()
	if G.hud.is_open():
		G.hud.close()
	for n: Node in G.loose.get_children():
		if n is LooseItem and (n as LooseItem).global_position.distance_to(v.fire) < 60.0:
			n.queue_free()
	for q in F.people.duplicate():
		if is_instance_valid(q) and (q.guest or q.brain != null) and is_same(q.village, v):
			F.people.erase(q)
			q.queue_free()
	F._people(v)
	J._seek = null
	G.sky.time = floorf(G.sky.time) + 1.40
	await T.put(T.open(v.fire + Vector3(5, 0, 5)))
	P.set_physics_process(true)
	await T.sec(2.0)
	for q in F.people:
		if is_instance_valid(q) and is_same(q.village, v):
			q.hp = 100.0
			q._angry = 0.0
			if q.state == "sleep":
				q._get_up()
				q.state = "idle"
	G.told.clear()
	_moved = 8


func _wait(f: Callable, limit: float) -> float:
	var t := 0.0
	while not f.call():
		if t >= limit:
			return -1.0
		await T.sec(0.25)
		t += 0.25
	return t


## Посадить: игрок уже в камере, дверь заперта. work - сразу утро рабочего дня, топор в руках.
func _jailed(work := false) -> bool:
	J.lock(v)
	var ok: bool = await W._enter()
	if J.on.has("yard") or J.on.get("go", "") == "yard":
		await _until_in(150.0)  # деревня поставила сруб на пне: сперва выкорчуют
		ok = J.inside(P.global_position)
	if J.on.has("go") or J.on.has("yard"):
		print("    не заперли: ", J.on, " осмотр: ", J.ward.state(true), " лишнее ", J.ward.junk(), " дыр ", (v.get("holes", []) as Array).size())
		return false
	if work:
		J.on.from = G.sky.day() - 1
		G.sky.time = floorf(G.sky.time) + 0.42
		J.on.last = G.sky.time
		J.on.fed = Jail._meal_no()
		J.on.erase("due")
		await W._called()
		await W._leave()
		await T.sec(0.5)
		ok = J.on.get("day", false)
	return ok


func _hold(id: String, lent := false) -> void:
	T.give(id)
	T.hold(id)
	if lent:
		P.bag.hand().lent = v.id


## Удар по детали тем, что в руке: так же, как по кнопке.
func _hit(q: Build.Piece, power := 0.35) -> void:
	if q and not G.build.parts.has(q.id):
		q = _piece(q.xf.origin, maxf(1.0, q.size.x * 0.5), [q.item])  # настил от удара расходится на доски: бьёт по той, что под рукой
	if q == null:
		return
	var at := q.xf.origin
	P.acts.hit = {"position": at}
	P.acts._wrong(q)
	G.snd.any("chop", 3, at)
	if q.fix == "" and q.size.x > 0.4:
		G.build.chew(q, at, power)
	else:
		G.build.hit_piece(q, 40.0)
	P.acts.hit = {}


## Целая деревенская деталь рядом с местом.
func _piece(at: Vector3, r: float, items: Array) -> Build.Piece:
	var best: Build.Piece = null
	var bd := INF
	for id in G.build.structure.near(at, r):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.folk > 0 and q.v == null and q.item in items and not q.data.has("gate") and q.xf.origin.distance_to(at) < bd:
			bd = q.xf.origin.distance_to(at)
			best = q
	return best


func _wall(up := 0.9) -> Build.Piece:
	return _piece(J._frame() * Vector3(0, up, Jail.HALF), 1.2, ["log", "log_clean", "log_birch"])


func _told(part: String) -> bool:
	return Array(G.told).any(func(s: String) -> bool: return s.contains(part))


# --- острог


## Сажают только в целый и пустой острог, а дверь закрыта, когда закрылась.
func _a() -> void:
	J.lock(v)
	_ok(not v.has("banned") and J.on.get("go", "") == "in", "повели в острог")
	# Внутри хлам: бревно в проёме, киль и дрова. Стена с дырой.
	var f := J._frame()
	G.loose.spawn({"id": "log", "n": 1}, f * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.25, -Jail.HALF)), Vector3.ZERO)
	G.loose.drop({"id": "stick", "n": 4}, f * Vector3(0.8, 0.5, 0.2))
	var keel := G.build.add("keel", f * Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0.3)), Items.get_def("keel").get("part", {}).get("size", Vector3(3, 0.3, 0.3)), {}, true)
	var log := _wall()
	_ok(log != null, "бревно в стене нашли")
	O._keep(v, log, "jail")
	G.build.remove(log.id)
	v.crew.pile = 12.0
	await T.sec(1.0)
	await W._walk(f * (Jail.OUT + Vector3(0, 0, -0.9)), 0.8, 90.0)
	var t := await _wait(func() -> bool: return J.on.get("go", "") == "yard" or J.on.has("yard"), 60.0)
	_ok(t >= 0.0, "внутрь не пустили, велено ждать рядом: %.0f с, осмотр %s" % [t, J.ward.state(true)])
	await W._walk(f * Jail.YARD, 0.8, 30.0)
	await _wait(func() -> bool: return J.on.has("yard"), 10.0)
	_ok(J.on.get("tied", false) and F.culprit.tied(), "ждёт связанным")
	_ok(await _wait(func() -> bool: return J.gate.get("node") != null and float(J.gate.get("k", 0.0)) > 0.5, 25.0) >= 0.0, "дверь стражник отпер, чтобы выносить")
	t = await _wait(func() -> bool: return J.ward.junk().is_empty(), 170.0)
	_ok(t >= 0.0 and not G.build.parts.has(keel), "лишнее вынесли ногами: %.0f с, осталось %s" % [t, J.ward.junk()])
	t = await _wait(func() -> bool: return Outcry.holes(v, true).is_empty(), 200.0)
	_ok(t >= 0.0, "жители вставили бревно: %.0f с, дыр %d, запас %.1f" % [t, (v.get("holes", []) as Array).size(), v.crew.pile])
	t = await _wait(func() -> bool: return J.on.get("go", "") == "in", 30.0)
	_ok(t >= 0.0, "готово - зовут внутрь: %s %s" % [J.on.get("go", "-"), J.ward.state(true)])
	_ok(await W._enter() and not J.on.has("go"), "зашёл и заперт")
	_ok(J.gate.is_empty() and not J.on.get("tied", false), "дверь встала на место, руки развязали")
	_ok(not _told("пойдёт в дело"), "за чужие брёвна не благодарили")


## Выданным топором по стене: окрик, второй удар - отняли, связали, судили.
func _b() -> void:
	_ok(await _jailed(true), "вывели на работу")
	_ok(P.bag.slots.any(func(s: Dictionary) -> bool: return s.get("lent", "") == v.id), "топор помнит, чей он")
	T.hold("axe_stone")
	v.crew.pile = 12.0
	var f := J._frame()
	await _put(f * Vector3(0, 0.3, Jail.HALF + 1.3))
	await T.sec(1.5)
	G.told.clear()
	var log := _wall()
	_hit(log)
	await T.sec(0.3)
	_ok(not O.log.is_empty() and O.log[-1].answer == "hail" and O.log[-1].lent and O.log[-1].whose == "jail", "первый удар - окликнули сразу: %s" % [O.log[-1] if not O.log.is_empty() else {}])
	_ok(_told("топор тебе на дрова дали"), "сказали, на что топор: %s" % [G.told])
	await T.sec(0.8)
	_hit(log, 0.9)
	_ok(J.on.has("nab"), "второй удар - идут брать")
	var t := await _wait(func() -> bool: return J.on.get("tied", false), 25.0)
	_ok(t >= 0.0 and P.bag.count("axe_stone") == 0, "за %.0f с отняли топор и связали" % t)
	_ok(O.help.any(func(q: Variant) -> bool: return is_instance_valid(q)), "соседи прибежали: %d" % O.help.size())
	_ok(v.has("case") and v.case.k == "breakout", "взлом острога - отдельное дело")
	var left := float(J.on.left)
	await _until_in(200.0)
	t = await _wait(func() -> bool: return J.on.has("irons"), 90.0)
	_ok(t >= 0.0 and float(J.on.left) > left + 0.8 and J.on.has("hold"), "староста решил: сидеть %.1f сут., в кандалах %.1f" % [float(J.on.left), float(J.on.get("hold", 0.0))])
	_ok(int(Trial.WEIGHT.breakout) > int(Trial.WEIGHT.steal) and J.drag() < 0.7, "тяжелее кражи, шаг медленнее: %.2f" % J.drag())
	await _until_in(60.0)
	_ok(not J.on.has("go") and not J.on.has("yard") and Outcry.holes(v, true).is_empty(), "заперли, когда стену починили: %s" % J.ward.state(true))
	G.sky.time = floorf(G.sky.time) + 1.42
	J.on.last = G.sky.time
	J.on.fed = Jail._meal_no()
	J.on.erase("due")
	await T.sec(6.0)
	_ok(not J.on.has("go") and not J.on.get("day", false) or not J.on.has("hold"), "в кандалах на работу не выпускают")


## Дойти туда, куда ведут, пока не запрут.
func _until_in(limit: float) -> void:
	var t0 := Time.get_ticks_msec()
	while J.on.size() > 0 and (J.on.has("go") or J.on.has("yard") or J.on.has("nab")) and Time.get_ticks_msec() - t0 < limit * 1000.0:
		if J.on.get("go", "") == "in":
			await W._walk(J._frame() * (Jail.OUT + Vector3(0, 0, -0.8)), 0.6, 30.0)
			await W._walk(J._frame() * Vector3(0, 0, -0.4), 0.5, 12.0)
		elif J.on.get("go", "") == "yard":
			await W._walk(J.hold_at(), 0.9, 20.0)
		await T.sec(1.0)


## Топор спрятал: спросили, искали, запомнили, нашли потом.
func _c() -> void:
	_ok(await _jailed(true), "на работе")
	var f := J._frame()
	P.bag.take("axe_stone", 1)
	var b := G.loose.drop({"id": "axe_stone", "n": 1, "lent": v.id}, f * Vector3(3.3, 0.6, 3.6))
	var left := float(J.on.left)
	G.sky.time = floorf(G.sky.time) + 0.83
	J.on.last = G.sky.time
	await T.sec(1.0)
	_ok(J.on.get("go", "") == "in", "вечером зовут в камеру")
	await W._walk(f * (Jail.OUT + Vector3(0, 0, -0.8)), 0.6, 60.0)
	_ok(await _wait(func() -> bool: return _told("Топор где"), 8.0) >= 0.0, "топора нет - спросили")
	_ok(await _wait(func() -> bool: return not is_instance_valid(b) or b.is_queued_for_deletion(), 90.0) >= 0.0, "нашёл, где лежал: %s" % J.on.get("short", "-"))
	_ok(float(J.on.left) > left - 0.05, "срок длиннее: %.2f -> %.2f" % [left, float(J.on.left)])
	await _until_in(90.0)
	_ok(not J.on.has("go"), "и заперли")


## Миску приносят ногами, ест узник сам.
func _d() -> void:
	_ok(await _jailed(), "сидит")
	P.food = 40.0
	P.thirst = 40.0
	G.told.clear()
	J.on.fed = Jail._meal_no() - 1
	var t := await _wait(func() -> bool: return not J.ward.meal.is_empty(), 5.0)
	var q: Person = J.ward.meal.get("q")
	_ok(t >= 0.0 and is_instance_valid(q), "кто-то пошёл за едой: %s" % (q.pname if q else "-"))
	_ok(not _told("каша и вода"), "пока не принёс, не говорят")
	t = await _wait(func() -> bool: return is_instance_valid(q) and q.tray, 40.0)
	_ok(t >= 0.0, "несёт миску и ковш: %.0f с" % t)
	# Застрял: пошлют другого.
	if is_instance_valid(q) and q.brain is Ward.Bearer:
		J.ward.meal.t = Ward.LATE + 1.0
		t = await _wait(func() -> bool: return J.ward.meal.get("q") != null and J.ward.meal.q != q, 6.0)
		_ok(t >= 0.0, "первый не дошёл - послали другого")
	t = await _wait(func() -> bool: return J.on.has("bowl"), 75.0)
	_ok(t >= 0.0 and P.food < 41.0 and is_instance_valid(J.ward._dish), "миска стоит, а сытость та же: %.0f с, %.0f" % [t, P.food])
	_ok(_told("каша и вода"), "сказали, когда поставил")
	await W._walk(G.vec(J.on.get("bowl", {"at": J.on.at}).at), 0.9, 10.0)
	P.acts.list.clear()
	J.options(P.acts)
	_ok(P.acts.list.size() == 2, "есть и пить - кнопками: %s" % T.names())
	J.ward.eat()
	J.ward.drink()
	_ok(P.food > 60.0 and P.thirst > 80.0, "поел сам: %.0f, %.0f" % [P.food, P.thirst])
	if not J.on.is_empty():
		J.on.look = 0.0
	_ok(await _wait(func() -> bool: return not J.on.has("bowl"), 30.0) >= 0.0, "пустую посуду забрали на обходе")
	# Вечером все по домам: понесёт тот, кто сидит у себя, и выйдет в свою дверь.
	var r := _home()
	if r.is_empty() or J.on.is_empty():
		return
	_moved = 6
	var own: Person = null
	for o: Person in _folks():
		if o.brain == null and own == null:
			own = o
			o._drop_steps()
			o._way.clear()
			o.global_position = (r.gate.f as Transform3D) * Vector3(float(r.gate.get("mid", 0.0)), float(r.gate.y) + 0.1, float(r.gate.deep) * 0.6)
			o.reset_physics_interpolation()
	await T.sec(0.3)
	J.on.fed = Jail._meal_no()
	J.on.due = true
	var b := Ward.Bearer.new()
	b.ward = J.ward
	own._drop_steps()
	own._way.clear()
	own._get_up()
	own.brain = b
	J.ward.meal = {"q": own, "stage": "fetch", "t": 0.0, "w": 0.0}
	t = await _wait(func() -> bool: return J.on.has("bowl"), 105.0)
	_ok(t >= 0.0, "позвали из дома - вышел в дверь и принёс: %.0f с, несёт %s" % [t, "он же" if J.ward.meal.get("q", own) == own else "другой"])


## Каша из запасов деревни: у сытой убыло на порцию, у голодной миски нет, а стражник так и говорит.
func _q() -> void:
	_ok(await _jailed(), "сидит")
	v.food = 30.0
	J.on.fed = Jail._meal_no() - 1
	var was := 30.0
	var took := 0.0
	var t := 0.0
	while t < 120.0 and not J.on.has("bowl"):
		was = Larder.food(v)
		await T.sec(0.1)
		t += 0.1
		if took == 0.0 and was - Larder.food(v) > 0.3:
			took = was - Larder.food(v)
	_ok(J.on.has("bowl") and absf(took - J.ward.dish()) < 0.1, "сытая деревня: миска дошла за %.0f с, запас убыл на %.2f" % [t, took])
	# Застрявший возвращает кашу в котёл.
	J.on.erase("bowl")
	J.on.fed = Jail._meal_no() - 1
	await _wait(func() -> bool: return J.ward.meal.has("took"), 60.0)
	was = Larder.food(v)
	J.ward.stop()
	_ok(Larder.food(v) - was > 0.4, "не донёс - каша вернулась: +%.2f" % (Larder.food(v) - was))
	# Пусто.
	v.food = 0.0
	J.on.fed = Jail._meal_no() - 1
	J.on.due = true
	G.told.clear()
	P.food = 50.0
	var low := 0.0
	t = 0.0
	while t < 45.0:
		v.food = 0.0
		await T.sec(0.25)
		t += 0.25
		low = minf(low, Larder.food(v))
	_ok(not J.on.has("bowl") and low >= 0.0, "голодная деревня: миски нет, запас не ниже нуля: %.2f" % low)
	_ok(_told("самим есть нечего") and not _told("каша и вода"), "стражник сказал как есть: %s" % [Array(G.told).slice(-3)])
	_ok(Array(G.told).filter(func(s: String) -> bool: return s.contains("есть нечего")).size() == 1, "и сказал один раз")
	_ok(P.food < 50.0, "голод идёт: %.1f" % P.food)
	v.food = 25.0
	t = await _wait(func() -> bool: return J.on.has("bowl"), 100.0)
	_ok(t >= 0.0, "еда появилась - принесли: %.0f с" % t)


## Вещи узника несёт стражник, потом мешок стоит у поста. Бывший сиделец ходит за хлебом ногами, и спросят, если его видели.
func _r() -> void:
	T.give("rope")
	J.lock(v)
	var t := await _wait(func() -> bool: return is_instance_valid(J.guard) and J.guard._load.visible, 8.0)
	_ok(t >= 0.0 and not (J.on.things as Array).is_empty(), "мешок с вещами несёт стражник")
	await W._enter()
	t = await _wait(func() -> bool: return not J.on.has("go") and is_instance_valid(J.ward._bag), 10.0)
	_ok(t >= 0.0 and not J.guard._load.visible and J.ward._bag.global_position.distance_to(G.vec(J.on.post)) < 2.0, "заперли: мешок стоит у поста, руки пустые")
	J._end(true)
	await T.sec(0.3)
	_ok(not is_instance_valid(J.ward._bag), "острог пуст: мешка из вещей узника больше нет")
	# Хлеб.
	var q: Person = null
	for o: Person in _folks():
		if o.brain == null and o.state != "sleep" and q == null and not Chase.roofed(o.global_position):
			q = o
	if q == null:
		_ok(false, "есть кого позвать в отряд")
		return
	F.squad.hire(q)
	await T.sec(1.0)
	var m: Dictionary = F.squad.mates[-1]
	q = F.squad.person(m)
	m.thief = true
	m.barred = v.id
	m.fed = G.sky.time
	var had := P.bag.count("bread")
	var was := Larder.food(v)
	G.told.clear()
	_ok(q != null and J._filch(v, m, q), "пошёл за хлебом")
	await T.sec(0.3)
	_ok(P.bag.count("bread") == had, "пока не дошёл, хлеба нет")
	t = await _wait(func() -> bool: return _told("стащил припасы"), 60.0)
	_ok(t >= 0.0 and is_instance_valid(q) and q.global_position.distance_to(v.fire) < 4.5 and was - Larder.food(v) > 1.5, "взял у котла сам: %.0f с, запас %.1f -> %.1f" % [t, was, Larder.food(v)])
	_ok(_told("Спросят с тебя") != _told("никто не видел"), "спросят, только если видели: %s" % [Array(G.told).slice(-2)])
	t = await _wait(func() -> bool: return P.bag.count("bread") >= had + 2, 60.0)
	_ok(t >= 0.0, "принёс и отдал: %.0f с" % t)
	F.squad.dismiss(q)
	await _put(T.open(T.ground(v.p.x - 9, v.p.z - 5) + Vector3(0, 0.6, 0)))  # до сих пор стоял в закрытой камере: туда с топором не войти
	# Отнятое по дороге на суд возвращают из рук в руки, и из прежних записей тоже.
	F.trial.small.clear()
	F.gossip.acts.clear()  # за хлеб здесь не судят: пока есть дело, инструмент не отдают
	v.erase("case")
	v.erase("wanted")
	v.kept = [{"id": "axe_stone", "n": 1}]
	var axes := P.bag.count("axe_stone")
	t = await _wait(func() -> bool: return is_instance_valid(F.trial._giver) and (F.trial._giver.brain is Trial.Returner or P.bag.count("axe_stone") > axes), 10.0)
	_ok(t >= 0.0, "инструмент несут")
	var o: Person = F.trial._giver
	t = await _wait(func() -> bool: return P.bag.count("axe_stone") > axes, 70.0)
	if t < 0.0:
		print("      дело %s, инструмент %s, несёт %s" % [v.get("case", {}).get("k", "-"), v.get("tools"), [o.pname, o.state, o.global_position.distance_to(P.global_position), o.brain is Trial.Returner, o._path] if is_instance_valid(o) else "-"])
	_ok(t >= 0.0 and is_instance_valid(o) and o.global_position.distance_to(P.global_position) < 3.0 and not v.has("tools"), "отдали в руки: %.0f с" % t)


## Плату материалом люди уносят сами: сложенное у ног - связками, дальнее - ходят и приносят.
func _u() -> void:
	var c := v.crew as Crew
	var store := func(id: String) -> float:
		var n := 0.0
		for g: Dictionary in v.get("given", []):
			n += float(g.n) if g.id == id else 0.0
		return n + (c.pile / Gifts.unit(id) if c.raw() == id else 0.0)
	var at: Vector3 = T.open((v.fire as Vector3) + Vector3(48, 0, 10), 24.0)
	await _put(T.open((v.fire as Vector3) + Vector3(9, 0, 9)))
	var was: float = store.call("block")
	Jail._to_haul(v, "block", 9, at)
	await T.sec(1.0)
	_ok(absf(float(store.call("block")) - was) < 0.1, "сама плата в запас не попала")
	var got := {"far": false, "load": false}
	var t := await _wait(func() -> bool:
		for q: Person in _folks():
			if q.brain is Jail.Hauler:
				got.far = got.far or q.global_position.distance_to(at) < 3.0
				got.load = got.load or q._load.visible
		return float(store.call("block")) > was + 8.5, 200.0)
	_ok(got.far and got.load, "сходили за ней и несли на себе")
	_ok(t >= 0.0 and not v.has("haul") or t >= 0.0 and (v.haul as Array).all(func(r: Dictionary) -> bool: return float(r.n) < 0.5), "принесли всё: %.0f с, в запасе %.1f -> %.1f, осталось %s" % [t, was, store.call("block"), v.get("haul", [])])
	# У ног: больше шести штук.
	was = store.call("plank")
	P.bag.gain({"id": "plank", "n": 20})
	Jail.take_pay(v, [["plank", 20, 0.0]])
	await T.sec(0.5)
	_ok(P.bag.count("plank") == 0 and absf(float(store.call("plank")) - was) < 0.1 and G.loose.get_children().any(func(n: Node) -> bool: return n is LooseItem and (n as LooseItem).st.id == "plank" and int((n as LooseItem).st.get("n", 1)) > 1), "двадцать досок лежат связками перед игроком")
	await _put(T.open(P.global_position - P.look() * Vector3(1, 0, 1) * 5.0, 5.0))  # отошёл и не мешает носить
	t = await _wait(func() -> bool: return float(store.call("plank")) > was + 19.0, 150.0)
	_ok(t >= 0.0, "унесли в штабель: %.0f с, %.1f -> %.1f" % [t, was, store.call("plank")])


## Сосед застрял в камере и бревно на пороге: дверь всё равно закроют, но никого лишнего не запрут, и миску принесут.
func _p() -> void:
	J.lock(v)
	var f := J._frame()
	await W._walk(f * (Jail.OUT + Vector3(0, 0, -0.8)), 0.6, 90.0)
	var came := await _wait(func() -> bool: return J.on.get("open", false), 40.0)
	if came < 0.0 and is_instance_valid(J.guard):
		print("      стражник %s, разум %s, сперва идёт в %s, тревога %s, дорога %s" % [(f.affine_inverse() * J.guard.global_position).snappedf(0.1), _kind(J.guard.brain), J.guard.inbound, J.guard.alarm, J.guard._path])
	_ok(came >= 0.0 and await W._walk(f * Vector3(0, 0, -0.4), 0.5, 15.0), "дверь отперли, вошёл: %.0f с" % came)
	_moved = 8
	var men := _folks().filter(func(q: Person) -> bool: return q.brain == null)
	for i in mini(2, men.size()):
		var q: Person = men[i]
		q._drop_steps()
		q._way.clear()
		q._get_up()
		q.state = "idle"
		q._t = 200.0
		q.global_position = f * (Vector3(1.2, 0.1, 0.6) if i == 0 else Vector3(0.1, 0.1, -Jail.HALF))
		q.reset_physics_interpolation()
	var t := await _wait(func() -> bool: return not J.on.has("go"), 90.0)
	_ok(t >= 0.0 and J.gate.is_empty(), "заперли, хотя в камере и на пороге стояли люди: %.0f с" % t)
	_ok(men.slice(0, 2).all(func(q: Variant) -> bool: return not is_instance_valid(q) or not J.inside((q as Person).global_position)), "соседей внутри не заперли")
	J.on.fed = Jail._meal_no() - 1
	t = await _wait(func() -> bool: return J.on.has("bowl"), 100.0)
	_ok(t >= 0.0, "и миску принесли: %.0f с" % t)


## Пять ужинов и завтраков подряд, лёг сразу, как стемнело: миска есть всегда, кто бы ни застрял и ни пропал по дороге.
func _n() -> void:
	_ok(await _jailed(), "сидит")
	for i in 5:
		if J.on.is_empty():
			return
		J.on.left = 3.0
		J.on.from = G.sky.day() + 1
		_moved = 8
		G.sky.time = floorf(G.sky.time) + (0.80 if i % 2 == 0 else 1.22)
		J.on.last = G.sky.time
		J.on.fed = Jail._meal_no()
		J.on.erase("bowl")
		J.on.erase("due")
		P.fresh = 40.0
		P.food = 50.0
		P.health = 100.0
		G.game.sleep(null)
		await _wait(func() -> bool: return J.ward.meal.has("q"), 10.0)
		var q: Variant = J.ward.meal.get("q")
		if i == 1 and is_instance_valid(q):
			J.ward.meal.t = 999.0  # первый увяз в дороге
		elif i == 2 and is_instance_valid(q) and q != J.guard:
			await T.sec(1.0)
			_moved = 6
			F.people.erase(q)  # пропал совсем
			(q as Person).queue_free()
		elif i == 3:
			J.ward._fails = 2  # жители не донесли: очередь стражника
			J.ward.stop()
		var t := await _wait(func() -> bool: return J.on.has("bowl"), 150.0)
		_ok(t >= 0.0, "миска %d, %.1f ч: через %.0f с, неудач %d, игрок %s, несёт %s" % [i + 1, G.sky.hour(), t, J.ward._fails, (J._frame().affine_inverse() * P.global_position).snappedf(0.1), J.ward.meal.get("stage", "-")])
		if t < 0.0:
			return


## Снял только верхний слой - заметили, дали тумака и закопали.
func _e() -> void:
	_ok(await _jailed(), "сидит")
	_ok(J.ward.state(true) == "", "срезанный порог ямой не считают: %s" % J.ward.state(true))
	var at := J._frame() * Vector3(1.2, 0, 0.4)
	at.y = G.world.top(at.x, at.z)
	P.acts._dig(at, Vector3.UP, 0.3, 0.6)
	await T.sec(0.5)
	_ok(v.has("dug") and J.ward.state(true) == "pit", "снятый слой виден: %s" % J.ward.state(true))
	P.health = 100.0
	if not J.on.is_empty():
		J.on.look = 0.0
	var t := await _wait(func() -> bool: return P.health < 99.0, 30.0)
	_ok(t >= 0.0 and P.health > 60.0, "дал тумака: %.0f с, здоровье %.0f" % [t, P.health])
	t = await _wait(func() -> bool: return not v.has("dug"), 60.0)
	_ok(t >= 0.0 and G.world.top(at.x, at.z) > at.y - 0.12, "закопал лопатой: %.0f с" % t)
	_ok(await _wait(func() -> bool: return J.gate.is_empty(), 20.0) >= 0.0 and J.inside(P.global_position), "вышел и запер")


## Тихо, руками и между обходами - можно.
func _f(pause := 0.0) -> void:
	_ok(await _jailed(), "сидит")
	if J.on.is_empty() or J.on.has("go"):
		return
	G.sky.time = floorf(G.sky.time) + 0.97
	J.on.last = G.sky.time
	J.on.fed = Jail._meal_no()
	J.on.erase("due")
	J.on.look = Jail.GAP * 2.0
	await T.sec(4.0)
	var f := J._frame()
	await W._walk(f * Vector3(0, 0, Jail.HALF - 0.75), 0.4, 8.0)
	P.want_crouch = true
	var out := 0
	var t0 := Time.get_ticks_msec()
	var caught := 0
	var near := {}  # кто не давал начать: сколько раз
	# Расшатывает, только пока стражник за углом, а как идёт к двери - ждёт.
	while out < 3 and Time.get_ticks_msec() - t0 < 200000 and not J.on.has("nab"):
		# Ждёт, пока рядом никого: ни стражника, ни припозднившегося соседа.
		var far := not F.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and not q.brain is Jail.Inmate and q.state != "sleep" and q.global_position.distance_to(f * Vector3(0, 0, Jail.HALF)) < 5.0)
		if not far:
			for q: Person in F.people:
				if is_instance_valid(q) and not q.brain is Jail.Inmate and q.state != "sleep" and q.global_position.distance_to(f * Vector3(0, 0, Jail.HALF)) < 5.0:
					var who := "%s %s %s, под крышей %s" % [q.pname, _kind(q.brain), q.state, Chase.roofed(q.global_position)]
					near[who] = int(near.get(who, 0)) + 1
		var log := _wall(0.45 + 0.27 * out)
		if log == null:
			break
		if far:
			P.acts.list.clear()
			P.acts.label = ""
			J.wall_acts(P.acts, log, log.xf.origin)
			if P.acts.list.is_empty():
				break
			(P.acts.list[-1].fn as Callable).call()
			if not G.build.parts.has(log.id):
				out += 1
		if P.health < 95.0:
			caught += 1
			P.health = 100.0
		await T.sec(0.45)
	print("    за %.0f с мешали: %s, осмотр через %.3f сут." % [(Time.get_ticks_msec() - t0) * 0.001, near, float(J.on.get("look", 0.0))])
	_ok(out >= 3, "руками, тихо: вынул %d, тумаков %d" % [out, caught])
	_ok(not J.on.has("nab"), "никто не поднял тревоги")
	await _wait(func() -> bool: return is_instance_valid(J.guard) and (f.affine_inverse() * J.guard.global_position).z < -1.5, 60.0)
	if pause > 0.0:
		print("    выжидает ещё %.0f с" % pause)
		await T.sec(pause)
		await _wait(func() -> bool: return is_instance_valid(J.guard) and (f.affine_inverse() * J.guard.global_position).z < -1.5, 60.0)
	if pause <= 0.0:
		# Лезет, как полез бы игрок: стражник только что ушёл за угол, а рядом никто не идёт. В любую другую минуту - буква t.
		var was := [-9.0]
		var t1 := await _wait(func() -> bool:
			if not is_instance_valid(J.guard):
				return false
			var z := (f.affine_inverse() * J.guard.global_position).z
			var left: bool = z < -1.5 and float(was[0]) >= -1.5
			was[0] = z
			return left and not F.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and not q.brain is Jail.Inmate and not q.brain is Jail.Watch and q.state != "sleep" and q.global_position.distance_to(f * Vector3(0, 0, 10.0)) < 14.0), clampf(float(J.on.get("look", 0.0)) * Sky3D.DAY - 15.0, 0.0, 45.0))  # дольше нельзя: придёт осмотр и увидит дыру
		print("    ждал своей минуты %.0f с" % t1)
	await _put(f * Vector3(0, 0.3, Jail.HALF + 1.1))
	P.want_crouch = true
	await T.sec(1.0)
	_ok(J.on.get("out", false) and not J.on.has("nab"), "выбрался, и этого не видели")
	# Уходит туда, где темно и нет людей: у огня его видно издалека, и это правильно.
	var side := f.basis.z
	var least := INF
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.4, -1.4]:
		var d := f.basis.z.rotated(Vector3.UP, a)
		var n := absf(a) * 0.5
		for k in range(1, 6):
			var q: Vector3 = f.origin + d * (6.0 * k)
			n += 4.0 if G.fires.near_lit(q, 8.0) else 0.0
			for o: Person in F.people:
				if is_instance_valid(o) and o.state != "sleep" and not o.brain is Jail.Watch and G.flat(o.global_position - q).length() < 12.0:
					n += 1.0
		if n < least:
			least = n
			side = d
	for i in 9:
		P.health = 100.0  # ночью за околицей звери, а проверяют здесь стражу
		if J.on.is_empty() or J.on.has("nab"):
			break
		await _put(T.open(P.global_position + side * 6.0, 6.0))
		P.want_crouch = true
		await T.sec(0.7)
	_ok(not J.on.has("nab") and G.flat(P.global_position - f.origin).length() > 30.0, "ушёл от стен незамеченным: %.0f м" % G.flat(P.global_position - f.origin).length())
	if J.on.has("nab"):
		for o: Person in F.people:
			if is_instance_valid(o) and o.state != "sleep" and not o._lying and o.global_position.distance_to(P.global_position) < 30.0:
				print("      мог видеть %s: %s, разум %s, до игрока %.1f м, до дома %.1f, дело %s, цель в %.1f, огонь рядом %s" % [o.pname, o.state, _kind(o.brain), o.global_position.distance_to(P.global_position), o.global_position.distance_to(o.home), "-" if o._steps.is_empty() else o._steps[0].do, G.flat(o._goal - o.global_position).length(), G.fires.near_lit(P.global_position, 6.0) != null])
	if not J.on.is_empty():
		J.on.look = 0.0
	var t := await _wait(func() -> bool: return J.on.is_empty() or J.on.has("nab"), 40.0)
	_ok(t >= 0.0, "на обходе хватились: %.0f с" % t)
	t = await _wait(func() -> bool:
		P.health = 100.0
		return J.on.is_empty(), 100.0)
	_ok(t >= 0.0 and v.has("wanted") and not P.dead, "поискали и не нашли: побег удался, %.0f с" % t)
	_ok(v.has("case") and v.case.k == "breakout", "но за взлом ещё спросят")


## Тот же побег, но в случайную минуту: прохожие и стражник каждый раз на другом месте.
func _t() -> void:
	await _f(randf_range(0.5, 40.0))


## Замер: сколько ночного времени беглеца увидели бы у стены и по дороге прочь, и кто. Сам он сидит и не шевелится.
func _o() -> void:
	_ok(await _jailed(), "сидит")
	if J.on.is_empty() or J.on.has("go"):
		return
	G.sky.time = floorf(G.sky.time) + 0.97
	J.on.last = G.sky.time
	J.on.fed = Jail._meal_no()
	J.on.erase("due")
	J.on.look = 9.0
	await T.sec(4.0)
	var f := J._frame()
	var spots := [3.1, 9.0, 15.0, 21.0, 27.0, 33.0].map(func(z: float) -> Vector3: return T.open(f * Vector3(0, 0, z), 6.0))
	var by := {"стражник": [0, 0, 0, 0, 0, 0], "прохожий": [0, 0, 0, 0, 0, 0], "житель": [0, 0, 0, 0, 0, 0]}
	var who := {}
	var laps := 0
	var front := 0
	var was := 0.0
	var n := 0
	while n < 800 and not J.on.is_empty() and not J.on.has("nab"):
		await T.sec(0.25)
		n += 1
		var seen := {}
		for q: Person in F.people:
			if not is_instance_valid(q) or q.dead or q.kid or not is_same(q.village, v) or q.state == "sleep" or q._lying or q.has_meta("nods") or q.brain is Jail.Inmate:
				continue
			var kind := "стражник" if q.brain is Jail.Watch else "прохожий" if q.brain is Throng.Stroll else "житель"
			for k in spots.size():
				var d: Vector3 = spots[k] - q.global_position
				if d.length() > 10.8 or absf(d.y) > 4.0 or G.flat(d).length() > 2.2 and Vector3(-sin(q._yaw), 0, -cos(q._yaw)).dot((d * Vector3(1, 0, 1)).normalized()) < 0.05:
					continue
				if G.ray(q.global_position + Vector3(0, 1.5, 0), spots[k] + Vector3(0, 1.0, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty():
					seen[kind + str(k)] = [kind, k]
					if kind != "стражник":
						var name := "%s %s %s" % [q.pname, kind, _kind(q.brain)]
						who[name] = float(who.get(name, 0.0)) + 0.25
		for e: Array in seen.values():
			by[e[0]][e[1]] += 1
		if is_instance_valid(J.guard):
			var z := (f.affine_inverse() * J.guard.global_position).z
			front += int(z < -1.5)
			laps += int(z < 0.0 and was >= 0.0)
			was = z
	for k: String in by:
		print("    ЗАМЕР %s видит в 3, 9, 15, 21, 27, 33 м от сруба, %% времени: %s" % [k, (by[k] as Array).map(func(c: int) -> int: return roundi(c * 100.0 / maxi(1, n)))])
	print("    ЗАМЕР за %.0f с: стражник обошёл кругом %d раз, спереди %d%% времени; кто видел, с: %s" % [n * 0.25, laps, roundi(front * 100.0 / maxi(1, n)), who])


# --- на воле


func _home() -> Dictionary:
	for d: Vector3 in F.dwellings(v):
		var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
		if not g.is_empty() and int(g.door) >= 0:
			return {"home": d + Vector3(0, 0.4, 0), "gate": g}
	return {}


## Чужой дом: окрик, со второго удара идут, отнимают, судят, инструмент возвращают.
func _g() -> void:
	var r := _home()
	_ok(not r.is_empty(), "жилой дом есть")
	if r.is_empty():
		return
	_hold("axe_iron")
	var foot: Vector3 = (r.gate.way as PackedVector3Array)[-1]
	await _put(T.open(foot, 4.0))
	await T.sec(1.0)
	await _bring_eyes(P.global_position)
	var log := _piece(r.home + Vector3(0, 0.6, 0), 4.5, ["log", "log_clean", "log_birch", "plank", "beam"])
	_hit(log, 0.1)
	_ok(not O.log.is_empty() and O.log[-1].answer == "hail", "окликнули: %s" % [O.log[-1] if not O.log.is_empty() else {}])
	await T.sec(0.9)
	_hit(log, 0.1)
	_ok(O.log[-1].answer == "come" and F.trial.now.get("stage", "") == "fetch", "второй удар - идут: %s" % F.trial.now.get("stage", "-"))
	var t := await _wait(func() -> bool: return F.trial.now.get("stage", "") == "lead", 40.0)
	_ok(t >= 0.0 and P.bag.count("axe_iron") == 0 and F.culprit.tied(), "отняли топор, ведут связанным: %.0f с" % t)
	await _to_court()
	_ok(P.bag.count("axe_iron") == 1 or not J.on.is_empty(), "после суда топор вернули или сел: %s" % [F.trial.last.get("sent", {}).get("what", "-")])


func _to_court() -> void:
	for i in 40:
		if F.trial.now.is_empty():
			break
		if F.trial.now.stage in ["lead", "out"]:
			await W._walk(G.vec(F.trial.now.spot), 1.2, 20.0)
		elif F.trial.now.stage == "ask":
			F.trial.answer("own")
		await T.sec(1.0)
	await T.sec(1.5)


func _bring_eyes(p: Vector3) -> void:
	_moved = 3
	var men := _folks().filter(func(q: Person) -> bool: return q.brain == null and not q.woman)
	for i in mini(3, men.size()):
		var q: Person = men[i]
		q._drop_steps()
		q._way.clear()
		if q.state == "sleep":
			q._get_up()
		q.state = "idle"
		q._t = 40.0
		q.global_position = T.open(p + Vector3(5.0 + i, 0, 3.0 - i * 2.0), 6.0)
		var d := p - q.global_position
		q._yaw = atan2(-d.x, -d.z)
	await T.sec(0.6)


## Убежал в дом: дверь открывают, заставленную ломают, никто не тает.
func _h() -> void:
	var r := _home()
	if r.is_empty():
		return
	_ok(await _jailed(true), "на работе")
	var way := Doorway.back(r.gate)
	await _put(T.open(way[0], 3.0))
	await T.sec(2.0)
	await _bring_eyes(P.global_position)
	var g := J.guard
	J.nab("flee")
	O.call_help(v, [] as Array[Person])
	# В дом - ногами, по дорожке, дверь за собой закрыл и привалил.
	Doorway.swing(r.gate.door, true)
	P.set_physics_process(false)
	for p in way:
		while P.global_position.distance_to(p) > 0.25:
			P.global_position = P.global_position.move_toward(p, 0.35)
			await T.sec(0.06)
	P.global_position = (r.gate.f as Transform3D) * Vector3(0.6, 0.1, 2.4)
	P.set_physics_process(true)
	Doorway.swing(r.gate.door, false)
	var door: Build.Piece = G.build.parts.get(r.gate.door)
	var box := G.build.add("chest", (r.gate.f as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0.35, 0.55)), Items.get_def("chest").part.size, {}, true)
	await T.sec(3.0)
	var f := (r.gate.f as Transform3D).affine_inverse()
	for q in F.people:
		var c: Chase = null
		if is_instance_valid(q) and q.brain is Outcry.Hand:
			c = q.brain.chase
		elif is_instance_valid(q) and q.brain is Jail.Watch:
			c = q.brain._run
		if c:
			print("      ищет %s: стоит %s, %s, потерял %.1f с назад у %s, след до %d из %d, мест %d (в осях двери)" % [q.pname, (f * q.global_position).snappedf(0.1), c.stage, c.lost, (f * c.spot).snappedf(0.1), c.known, Chase.last(), c._posts.size()])
	var t := await _wait(func() -> bool: return not J.on.has("nab"), 100.0)
	_ok(t >= 0.0 and J.on.get("tied", false), "вошли и взяли в доме: %.0f с" % t)
	_ok(not G.build.parts.has(door.id) or door.data.get("open", false) or not G.build.parts.has(box), "дверь открыли или выломали")
	_ok(is_instance_valid(g) and g.global_position.distance_to(P.global_position) < 40.0, "стражник никуда не делся")
	G.build.remove(box)
	# Обратно идёт сам, конвой выходит следом.
	await W._walk(way[0], 0.8, 25.0)
	_ok(J.on.get("go", "") in ["in", "yard"] or J.on.has("yard"), "ведут назад: %s" % J.on.get("go", "-"))


## Рубит пол второго этажа в чужом доме.
func _i() -> void:
	var up := Vector3.INF
	for d: Vector3 in F.dwellings(v):
		if d.y > G.world.top(d.x, d.z) + 1.8:
			up = d
	if up == Vector3.INF:
		print("    второго этажа в этой деревне нет: проверяем нижний")
		up = _home().get("home", v.fire)
	_hold("axe_iron")
	await _put(up + Vector3(0, 0.6, 0))
	await T.sec(1.0)
	await _bring_eyes(Vector3(up.x, G.world.top(up.x, up.z), up.z) + Vector3(5, 0, 0))
	var q := _piece(up + Vector3(0, -0.2, 0), 2.6, ["plank", "beam", "log", "log_clean"])
	_ok(q != null, "пол нашли")
	for i in 3:
		_hit(q, 0.12)
		await T.sec(0.9)
	_ok(O.log.any(func(r: Dictionary) -> bool: return r.answer == "come"), "услышали и пошли: %s" % [O.log.map(func(r: Dictionary) -> String: return r.answer)])
	var seen := []
	var tick := {"t": 0}
	var t := await _wait(func() -> bool:
		var w: Person = F.trial.warden if is_instance_valid(F.trial.warden) else null
		if w and Time.get_ticks_msec() > int(tick.t):
			tick.t = Time.get_ticks_msec() + 3000
			var c: Chase = (w.brain as Trial.Bailiff).chase if w.brain is Trial.Bailiff else null
			seen.append("%s до игрока %.1f, %s, дорожка %s, просил %s, дорога %s, знает %s из %d-%d, потерял %.0f с" % [w.global_position.snappedf(0.1), w.global_position.distance_to(P.global_position), c.stage if c else "-", c.trip.pts.size() if c and c.trip else 0, w._ask.snappedf(0.1), w._path, c.known if c else -1, Chase.first, Chase.last(), c.lost if c else 0.0])
		return not F.trial.now.is_empty() and F.trial.now.stage == "lead", 60.0)
	if t < 0.0:
		var g := Doorway.of(v, up)
		print("      дом %s, дверь ведёт %s, игрок внутри %s, следы игрока %s" % [v.done[Doorway._plot(v, up)] if Doorway._plot(v, up) >= 0 else "-", g.get("way"), Doorway.inside(g, P.global_position) if not g.is_empty() else "-", Chase.marks.map(func(e: Dictionary) -> String: return "%s %s" % [(e.p as Vector3).snappedf(0.1), "под крышей" if e.under else "на улице"]).slice(-6)])
		for e: String in seen:
			print("        ", e)
	_ok(t >= 0.0, "поднялись и взяли: %.0f с, %s" % [t, F.trial.now.get("stage", "-")])


## Выломанное и краденое - не подарок.
func _j() -> void:
	var c: Crew = v.crew
	Outcry.rob(v, "log", 2.0)
	v.gift = 0.0
	G.told.clear()
	c.gifts._thanked = -99999
	c.gifts.accept("log", 2.0)
	_ok(float(v.gift) < 0.01 and not _told("спасибо!"), "за два своих бревна не благодарят: %s" % [G.told])
	c.gifts._thanked = -99999
	c.gifts.accept("log", 1.0)
	_ok(float(v.gift) > 0.5, "а честное бревно - подарок: %.1f" % float(v.gift))
	Outcry.rob(v, "bread", 2.0)
	var th := float(v.get("thank", 0.0)) + int(v.rep) * 1.0
	F.feed(v, "bread", 2)
	_ok(absf(float(v.get("thank", 0.0)) + int(v.rep) - th) < 0.01, "краденый хлеб вернул - не заслуга")
	F.feed(v, "bread", 2)
	_ok(float(v.get("thank", 0.0)) + int(v.rep) > th, "а свой - заслуга")


## Забор загона: видели - ответили, жерди вернули на место.
func _k() -> void:
	var i := (v.done as Array).find("pen")
	var at: Vector3 = G.vec(v.plots[i]) if i >= 0 else v.fire
	var q := _piece(at + Vector3(0, 0.6, 0), 4.5, ["log", "stick", "beam", "plank", "log_birch", "log_clean", "bamboo"])
	_ok(q != null, "жердь нашли, загон: %s" % (i >= 0))
	if q == null:
		return
	_hold("axe_iron")
	await _put(T.open(q.xf.origin + (q.xf.origin - at).normalized() * 1.5, 5.0))
	v.crew.pile = 12.0
	await _bring_eyes(P.global_position)
	var id := q.id
	for n in 14:
		var o: Build.Piece = G.build.parts.get(id)
		if o == null:
			break
		_hit(o, 0.8)
		await T.sec(0.2)
	_ok(not G.build.parts.has(id), "сломал")
	await T.sec(1.2)
	_hit(_piece(at + Vector3(0, 0.6, 0), 4.5, ["log", "stick", "beam", "plank", "log_birch", "log_clean", "bamboo"]), 0.2)
	await T.sec(0.4)
	_ok(O.log.any(func(r: Dictionary) -> bool: return r.answer == "come"), "пришли: %s" % [O.log.map(func(r: Dictionary) -> String: return r.k + "-" + r.answer)])
	_ok(v.has("holes") and v.has("robbed"), "деревня помнит, что выломано: %d" % (v.get("holes", []) as Array).size())
	await _to_court()
	var t := await _wait(func() -> bool: return not v.has("holes"), 260.0)
	_ok(t >= 0.0, "починили: %.0f с" % t)


## Костёр у чужой стены.
func _m() -> void:
	var r := _home()
	if r.is_empty():
		return
	var wall := _piece(r.home + Vector3(0, 0.3, 0), 4.5, ["log", "log_clean", "log_birch", "plank"])
	var side := (wall.xf.origin - (r.home as Vector3)) * Vector3(1, 0, 1)
	var p: Vector3 = wall.xf.origin + side.normalized() * 0.8
	p.y = G.world.top(p.x, p.z)
	await _put(T.open(p + side.normalized() * 2.0, 4.0))
	await _bring_eyes(P.global_position)
	var f := G.fires.make(p, "pile")
	f.set_meta("hand", true)
	f.fuel = 300.0
	f.ignite()
	_ok(await _wait(func() -> bool: return O.log.any(func(q: Dictionary) -> bool: return q.k == "hearth" and q.answer == "hail"), 6.0) >= 0.0, "огонь у стены - окликнули, горит %s" % f.lit)
	_ok(await _wait(func() -> bool: return O.log.any(func(q: Dictionary) -> bool: return q.answer == "come"), 14.0) >= 0.0, "не потушил - идут")
	G.fires.drop(f)


func _burn(n := 1) -> void:
	for id: int in J.on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.item == "log" and n > 0 and not G.fires.burning.has(id) and (J._frame().affine_inverse() * q.xf.origin).z > Jail.HALF - 0.3:
			G.fires.ignite_part(q)
			n -= 1


func _out_fires() -> void:
	for i in 12:
		if not J.blaze.hot(v):
			return
		G.fires.douse(J._frame().origin + Vector3(0, 1.2, 0), 14.0)
		await T.sec(0.5)


func _mate_in() -> Person:
	for q: Variant in J._held.get(v.id, []):
		if is_instance_valid(q) and (q as Person).brain is Jail.Convict:
			return q
	return null


## Горит далеко - пост на месте. Загорелся острог - отпирают и выводят всех, стерегут снаружи, а погасло и починили - возвращают.
func _x() -> void:
	v.convicts = [{"index": 377, "name": "Сиделец", "why": 0, "t": G.sky.time + 20.0}]
	await T.sec(4.0)
	_ok(await _jailed(), "сидит")
	await _wait(func() -> bool: return _mate_in() != null, 20.0)
	var c := _mate_in()
	_ok(c != null and J.inside(c.global_position), "и здешний сиделец тут")
	var far := G.loose.drop({"id": "log", "n": 1}, T.open(J._frame().origin + Vector3(18, 1, 18)) + Vector3(0, 0.5, 0), Vector3.ZERO) as LooseItem
	await T.sec(1.0)
	G.fires.ignite_loose(far)
	await T.sec(8.0)
	_ok(not J.blaze.hot(v) and not J.on.has("go") and not v.has("haven") and J.guard.brain is Jail.Watch and J.guard.global_position.distance_to(J._frame().origin) < 9.0, "горит в стороне, огней %d - пост на месте" % G.fires.wild.size())
	if is_instance_valid(far):
		far.queue_free()
	_burn()
	var t := await _wait(func() -> bool: return J.on.get("open", false), 15.0)
	_ok(t >= 0.0 and J.by_door() and J.on.get("go", "") == "yard" and _told("Горим"), "загорелся сруб: отпер и зовёт, %.0f с" % t)
	_ok(await W._walk(J._frame() * (Jail.OUT + Vector3(0, 0, -0.8)), 0.6, 15.0) and await W._walk(J.hold_at(), 0.9, 20.0), "вышел сам")
	t = await _wait(func() -> bool: return J.on.has("yard"), 10.0)
	_ok(t >= 0.0 and J.on.get("tied", false) and not J.on.out, "ждёт на дворе связанный, до огня %.1f м" % P.global_position.distance_to(J._frame().origin))
	t = await _wait(func() -> bool: return is_instance_valid(c) and not J.inside(c.global_position), 25.0)
	_ok(t >= 0.0, "здешнего сидельца тоже вывели: %.0f с" % t)
	_burn()
	await T.sec(6.0)
	_ok(J.on.has("yard") and J.guard.global_position.distance_to(P.global_position) < 6.0, "пока горит, стерегут снаружи: огней %d, стражник в %.1f м" % [G.fires.burning.size(), J.guard.global_position.distance_to(P.global_position)])
	await _out_fires()
	v.crew.pile = 60.0
	await _until_in(400.0)
	_ok(not J.on.has("go") and not J.on.has("yard") and J.inside(P.global_position) and J.gate.is_empty() and not v.has("haven"), "погасло, поправили, вернули: дыр %d" % Outcry.holes(v, true).size())
	t = await _wait(func() -> bool: return _mate_in() != null and J.inside(_mate_in().global_position), 30.0)
	_ok(t >= 0.0, "и сиделец на месте")


## Острог сгорел: узника внутрь не гонят и не отпускают, держат под стражей на дворе, пока не поставят заново.
func _y() -> void:
	_ok(await _jailed(), "сидит")
	var left := float(J.on.left)
	_burn(4)
	var t := await _wait(func() -> bool: return J.on.get("open", false), 15.0)
	_ok(t >= 0.0, "отпер: %.0f с" % t)
	await W._walk(J._frame() * (Jail.OUT + Vector3(0, 0, -0.8)), 0.6, 15.0)
	await W._walk(J.hold_at(), 0.9, 20.0)
	await _wait(func() -> bool: return J.on.has("yard"), 10.0)
	v.crew.pile = 0.0
	G.build.lifting = true
	for id: int in (J.on.ids as Array).duplicate():
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.id % 3 != 0 and not G.fires.burning.has(id):
			G.build.remove(id, true)
	G.build.lifting = false
	await _out_fires()
	await T.sec(12.0)
	var gone := J.ward.survey(v)
	_ok(gone > 0.5 and J.on.has("yard") and J.on.get("tied", false) and v.has("haven"), "сгорело %.0f%% сруба - держат на дворе, велено: %s" % [gone * 100.0, J.on.get("go", "-")])
	_ok(J.guard.brain is Jail.Watch and J.guard.global_position.distance_to(P.global_position) < 6.0, "стражник рядом: %.1f м" % J.guard.global_position.distance_to(P.global_position))
	_ok(float(J.on.left) <= left and not v.has("case") and not v.has("robbed"), "сгоревшее на узника не вешают: срок %.2f, было %.2f, %s" % [float(J.on.left), left, {"украдено": v.get("robbed", {}), "дело": v.has("case")}])
	for h: Dictionary in (v.get("holes", []) as Array).duplicate():
		O.lay(v, h)
	await _until_in(200.0)
	_ok(not J.on.has("go") and not J.on.has("yard") and J.inside(P.global_position) and not v.has("haven"), "поставили заново - снова под замком")


## Записались посреди дела - продолжается с того же места. Запись прежней сборки, где новых пометок нет, живёт тоже.
func _s() -> void:
	_ok(await _jailed(), "сидит")
	var old: Dictionary = bytes_to_var(var_to_bytes(J.save()))
	for k: String in ["scan", "short"]:
		old.erase(k)
	await _reload(old)
	await T.sec(3.0)
	_ok(not J.on.has("go") and not J.on.has("yard") and not J.on.out and is_instance_valid(J.guard) and J.ward.state(true) == "", "прежняя запись из камеры: сидит как сидел, осмотр «%s»" % J.ward.state(true))
	_ok(F.grudge.shuns(v), "с узником не торгуют")
	# Связан у двери, стену чинят.
	var log := _wall()
	O._keep(v, log, "jail")
	G.build.remove(log.id)
	await T.sec(1.5)
	J.nab("breakout")
	J.nabbed(J.guard)
	await T.sec(1.0)
	var mid: Dictionary = bytes_to_var(var_to_bytes(J.save()))
	await _reload(mid)
	await T.sec(2.0)
	_ok(J.on.get("tied", false) and F.culprit.tied(), "связанный остался связанным, велено: %s" % J.on.get("go", "-"))
	v.crew.pile = 12.0
	await _until_in(320.0)
	_ok(not J.on.has("go") and not J.on.has("yard") and not J.on.get("tied", false) and Outcry.holes(v, true).is_empty(), "починили, завели и развязали")
	# Прежняя запись с дороги в камеру.
	J._send("in", "arrest")
	mid = bytes_to_var(var_to_bytes(J.save()))
	mid.erase("scan")
	mid.open = true
	await _reload(mid)
	await T.sec(1.0)
	await _until_in(200.0)
	_ok(not J.on.has("go"), "прежняя запись с дороги: дошёл, осмотрели, заперли")


func _reload(d: Dictionary) -> void:
	_moved = 6
	if is_instance_valid(J.guard):
		F.people.erase(J.guard)
		J.guard.queue_free()
	if not J.gate.is_empty() and is_instance_valid(J.gate.get("node")):
		(J.gate.node as Node).queue_free()
	J.restore(d)


## Всё вперемешку: что бы ни сделал при людях, ответ есть и он от тех, от кого нужно.
func _z() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(OS.get_cmdline_user_args()[2]) if OS.get_cmdline_user_args().size() > 2 else 7, "rogue"])
	var jailed := rng.randf() < 0.6
	if jailed:
		_ok(await _jailed(true), "начинает узником на работах")
	var did := []
	for n in 9:
		if P.dead:
			break
		if not jailed and P.bag.count("axe_iron") == 0 and F.trial.now.is_empty() and J.on.is_empty():
			_hold("axe_iron")
		var what: String = ["wall", "house", "steal", "fence", "fire", "enter", "gift", "hide", "wait"][rng.randi() % 9]
		did.append(what)
		O.log.clear()
		var busy := O.busy() or not F.trial.now.is_empty() or J.on.has("yard") or J.on.has("go")
		match what:
			"wall", "house", "fence":
				var at: Vector3 = J._frame() * Vector3(0, 0.9, Jail.HALF) if what == "wall" and not J.on.is_empty() else _home().get("home", v.fire) if what != "fence" or not "pen" in v.done else G.vec(v.plots[(v.done as Array).find("pen")])
				var q := _piece(at, 4.5, ["log", "log_clean", "log_birch", "plank", "beam", "stick"])
				if q and not busy:
					await _put(T.open(q.xf.origin + ((q.xf.origin - at) * Vector3(1, 0, 1)).normalized() * 1.6, 5.0))
				for i in 3:
					if q and G.build.parts.has(q.id):
						_hit(q, 0.2)
					await T.sec(0.9)
			"steal":
				F.gossip.spoil(P.global_position, "steal", 5, {"things": {"bread": 2}})
			"fire":
				var q := _piece(P.global_position, 6.0, ["log", "plank", "log_clean", "thatch"])
				if q and not busy:
					P.acts.hit = {"position": q.xf.origin}
					P.acts._wrong(q, "fire", 14)
					P.acts.hit = {}
			"enter":
				var r := _home()
				if not r.is_empty() and not busy:
					await _put((r.gate.f as Transform3D) * Vector3(0.5, 0.3, 2.0))
					await T.sec(4.0)
			"gift":
				var was := G.told.size()
				Outcry.rob(v, "log", 1.0)
				v.crew.gifts._thanked = -99999
				v.crew.gifts.accept("log", 1.0)
				_ok(not Array(G.told).slice(was).any(func(s: String) -> bool: return s.contains("спасибо!")), "за чужое не благодарят")
			"hide":
				P.want_crouch = true
				await T.sec(3.0)
				P.want_crouch = false
		var seen := O.log.filter(func(r: Dictionary) -> bool: return int(r.n) > 0)
		if not seen.is_empty():
			_ok(seen.all(func(r: Dictionary) -> bool: return r.answer != "" or r.k in ["crash", "steal"]) or O.case.get("n", 0) > 0, "%s: ответили (%s)" % [what, seen.map(func(r: Dictionary) -> String: return "%s-%s" % [r.k, r.answer])])
		if seen.any(func(r: Dictionary) -> bool: return r.answer == "come") and not busy:
			var t := await _wait(func() -> bool: return J.on.get("tied", false) or not J.on.has("nab") and F.trial.now.get("stage", "") != "fetch", 45.0)
			_ok(t >= 0.0, "%s: дошли за %.0f с, суд %s, острог %s" % [what, t, F.trial.now.get("stage", "-"), J.on.get("go", "-")])
		await T.sec(2.0)
		P.health = maxf(P.health, 60.0)
		if not F.trial.now.is_empty() and rng.randf() < 0.7:
			await _to_court()
		if not J.on.is_empty() and (J.on.has("go") or J.on.has("yard")):
			await _until_in(25.0)
	print("    делал: ", did, " жив ", not P.dead, " репутация ", v.rep)
	_ok(not P.dead, "за хулиганство не убили")
