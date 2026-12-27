extends RefCounted
## Острог по замечаниям с телефона: место без пней, а в стоящем срубе пень и бугры убирают на глазах (p), метка с первого кадра там, куда
## идти (m), постоял у двери, отошёл и вернулся - не побег, а ушёл далеко - побег (o), вышел, пока дверь закрывают (w), велели выйти, а дверь закрыта (k), рухнувшее чинят до конца (h), в тесной камере стражник не лезет лицом в лицо (c),
## монеты в долге от этого не растут (d). Мир и люди - из run_rogue.

var T: Node
var R: RefCounted
var J: Jail
var P: Player
var v: Dictionary


func run(t: Node, seed_v: int) -> void:
	T = t
	R = load("res://tests/run_rogue.gd").new()
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pmowkhcd"
	if not await R.ready(t, seed_v):
		return
	J = R.J
	P = R.P
	v = R.v
	for c: String in only:
		print("--- ", c)
		await R._calm()
		await call("_" + c)


func _ok(yes: bool, what: String) -> void:
	R._ok(yes, what)


## Где сейчас метка. INF - метки нет.
func _mark() -> Vector3:
	return (J.goad._mark as Node3D).global_position if is_instance_valid(J.goad._mark) and not J.goad._mark.is_queued_for_deletion() else Vector3.INF


func _marked(p: Vector3) -> bool:
	return _mark() != Vector3.INF and G.flat(_mark() - p).length() < 0.4


## Пень от срубленного дерева: такой же, какой остаётся после топора.
func _stump(id: String, p: Vector3) -> void:
	p.y = G.world.top(p.x, p.z)
	var cut := PackedFloat32Array()
	cut.resize(Flora.CUT)
	G.flora._stump({"k": 0, "id": id, "p": p, "s": 1.0, "a": 0.0, "t": 0.5}, cut, 0.6)
	G.flora.rebuild_at(p)


## Сруб у деревни уже стоит, никто в нём не сидит, а игрок поодаль.
func _hut() -> Transform3D:
	J.lock(v)
	var f := J._frame()
	await R._calm()
	return f


func _junk(f: Transform3D) -> void:
	G.loose.drop({"id": "stick", "n": 2}, f * Vector3(0.9, 0.5, 0.9))


## Пока ждут, в камере всё время есть что вынести: иначе осмотр кончится раньше проверки.
func _busy(f: Transform3D, sec: float) -> void:
	var t := 0.0
	while t < sec:
		if J.ward.junk().is_empty():
			_junk(f)
		await T.sec(0.5)
		t += 0.5


# --- место и пол


func _p() -> void:
	var a := Jail.place(v)
	_ok(a != Vector3.INF, "место под острог есть")
	if a != Vector3.INF:
		_stump("cell_a", a)
		var b := Jail.place(v)
		_ok(b != Vector3.INF and G.flat(b - a).length() > Jail.HALF, "на пень сруб не ставят: сдвинули на %.1f м" % G.flat(b - a).length())
		G.flora.stumps.erase("cell_a")
		(G.flora._stump_cells[G.flora.cell(a)] as Array).erase("cell_a")
		G.flora.rebuild_at(a)
	var f := await _hut()
	_stump("cell_b", f * Vector3(0.6, 0, 0.7))
	var hump := f * Vector3(-0.9, 0, 0.3)
	for i in 60:
		if G.world.top(hump.x, hump.z) - f.origin.y > 0.55:
			break
		G.terrain.pour(Vector3(hump.x, G.world.top(hump.x, hump.z), hump.z), 0.12, 2)
	await T.sec(1.0)
	var high := G.world.top(hump.x, hump.z) - f.origin.y
	_ok(high > 0.45, "в камере бугор %.2f м и пень" % high)
	J.lock(v)
	_ok(G.flora.stumps.has("cell_b"), "сам собой пень не исчез")
	_ok(J.on.get("go", "") == "yard" and _marked(J.hold_at()), "сруб не готов - сразу зовут к столбу: %s" % J.on.get("go", "-"))
	await R.W._walk(J.hold_at(), 0.9, 90.0)
	var seen := {"near": 99.0, "tool": ""}
	var t: float = await R._wait(func() -> bool:
		if not G.flora.stumps.has("cell_b"):
			return true
		if is_instance_valid(J.guard):
			seen.near = G.flat(J.guard.global_position - f * Vector3(0.6, 0, 0.7)).length()
			seen.tool = J.guard.brain.tool if J.guard.brain else ""
		return false, 120.0)
	_ok(t >= 0.0 and float(seen.near) < 2.0, "пень выкорчевал стражник: %.0f с, стоял в %.1f м, в руках %s" % [t, float(seen.near), seen.tool])
	t = await R._wait(func() -> bool: return J.on.get("go", "") == "in", 120.0)
	high = G.world.top(hump.x, hump.z) - f.origin.y
	_ok(t >= 0.0 and high < 0.32, "пол ровный, ожидание кончилось: ещё %.0f с, бугор %.2f м, осмотр «%s»" % [t, high, J.ward.state(true)])
	_ok(await R.W._enter() and not J.on.has("go"), "зашёл и заперт")


# --- метка


func _m() -> void:
	var f := await _hut()
	_junk(f)
	await T.sec(1.0)
	J.lock(v)
	_ok(J.on.get("go", "") == "yard" and _marked(J.hold_at()), "в камере хлам - метка сразу у столба, а не внутри")
	await R._until_in(170.0)
	_ok(not J.on.has("go") and not J.on.has("yard") and J.inside(P.global_position), "вынесли и заперли")
	if J.on.is_empty():
		return
	J._send("out")
	_ok(_mark() != Vector3.INF and not J.inside(_mark()), "на работу - метка снаружи с первого кадра")
	J.on.erase("go")
	J._free()
	_ok(_marked(G.vec(J.on.post)) and not J.inside(_mark()), "на волю - метка у поста с первого кадра")


# --- вышел и вернулся


func _o() -> void:
	_ok(await R._jailed(), "сидит")
	if J.on.is_empty() or J.on.has("go"):
		return
	# Сруб теперь точно исправен. Приводят снова: дверь отпирает стражник и идёт осматривать.
	await R._calm()
	J.lock(v)
	var f := J._frame()
	P.health = 100.0
	_ok(J.on.get("go", "") == "in", "ведут в камеру")
	await R.W._walk(f * (Jail.OUT + Vector3(0, 0, -0.8)), 0.6, 90.0)
	var w: float = await R._wait(func() -> bool: return J.on.get("open", false) and float(J.gate.get("k", 0.0)) > 0.9, 60.0)
	_ok(w >= 0.0, "стражник отпер: %.0f с" % w)
	await R.W._walk(f * Vector3(0, 0, -0.5), 0.5, 10.0)
	_ok(J.inside(P.global_position) and int(J.on.get("scan", 4)) < 4, "вошёл, а сруб ещё осматривают: %d" % int(J.on.get("scan", 4)))
	await R.W._walk(f * (Jail.OUT + Vector3(0, 0, -0.6)), 0.5, 10.0)
	_ok(not J.on.out and not J.on.has("nab") and P.health > 99.0, "вышел посреди осмотра - не побег")
	_junk(f)  # а в камере нашлось лишнее
	await R.W._walk(f * Vector3(0, 0, -0.5), 0.5, 10.0)
	_ok(not J.on.out and not J.on.has("nab") and P.health > 99.0, "и зашёл обратно")
	w = await R._wait(func() -> bool: return J.on.get("go", "") == "yard", 60.0)
	_ok(w >= 0.0 and J.ajar(), "осмотрели, нашли хлам: ждать снаружи, дверь открыта, %.0f с" % w)
	var left := float(J.on.left)
	var rep := int(v.rep)
	var blows := J.goad.blows
	P.health = 100.0
	await R.W._walk(f * (Jail.OUT + Vector3(0, 0, -0.6)), 0.5, 15.0)
	_ok(not J.on.out and not J.on.has("nab"), "вышел за открытую дверь - не побег")
	_ok(J.on.get("go", "") == "yard" and _marked(J.hold_at()), "велено постоять у столба")
	await _busy(f, 32.0)
	_ok(J.goad.blows == blows and P.health > 99.0 and not J.on.has("nab"), "стоит у двери - не бьют: здоровье %.0f" % P.health)
	# Отошёл дальше: окрик и время вернуться.
	G.told.clear()
	await _busy(f, 0.5)
	await T.put(T.open(J.hold_at() - f.basis.z * 10.0, 3.0))
	await T.sec(1.5)
	_ok(R._told("А ну назад") and not J.on.has("nab") and not J.on.out, "отошёл - окликнули, но не ловят")
	await R.W._walk(J.hold_at(), 1.0, 30.0)
	_ok(not J.on.has("nab") and not J.on.out and P.health > 99.0 and int(v.rep) == rep and float(J.on.left) <= left, "вернулся сам: здоровье %.0f, имя %d, срок прежний" % [P.health, int(v.rep)])
	# Ушёл далеко - ловят, а вернулся сам - тревога снята.
	await _bolt()
	_ok(J.on.has("nab") or float(J.on.left) > left, "ушёл далеко и не послушался - побег, ловят")
	if not J.on.has("nab"):
		return  # схватили в тот же миг: вернуться самому было уже нельзя
	P.health = 100.0
	await T.put(J.hold_at() + Vector3(0, 0.3, 0))
	await T.sec(1.0)
	_ok(not J.on.has("nab") and not J.on.out and not J.on.is_empty(), "вернулся сам - тревогу сняли")
	_ok(P.health > 99.0 and int(v.rep) == rep and float(J.on.left) <= left, "без побоев, срока и худой славы: здоровье %.0f, имя %d, срок %.2f -> %.2f" % [P.health, int(v.rep), left, float(J.on.left)])
	# Снова ушёл и стоит: взяли, срок вырос, но стоячего не били.
	P.health = 100.0
	left = float(J.on.left)
	await _bolt()
	var t: float = await R._wait(func() -> bool: return J.on.has("go") and not J.on.has("nab"), 60.0)
	_ok(t >= 0.0 and int(v.rep) < rep and float(J.on.left) > left, "настоящий побег: поймали за %.0f с, имя %d, срок %.2f -> %.2f" % [t, int(v.rep), left, float(J.on.left)])
	_ok(P.health > 99.0, "стоял и не бежал - не били: здоровье %.0f" % P.health)


## Стражник зарыл яму и уже закрывает дверь, а узник успел шагнуть за порог.
func _w() -> void:
	_ok(await R._jailed(), "сидит")
	if J.on.is_empty() or J.on.has("go"):
		return
	var f := J._frame()
	var at := f * Vector3(1.2, 0, 0.4)
	at.y = G.world.top(at.x, at.z)
	P.acts._dig(at, Vector3.UP, 0.3, 0.6)
	await T.sec(0.5)
	J.on.look = 0.0
	var t: float = await R._wait(func() -> bool: return J.on.get("open", false), 40.0)
	_ok(t >= 0.0, "стражник отпер, чтобы зарыть: %.0f с" % t)
	t = await R._wait(func() -> bool: return not J.on.get("open", false) and not J.gate.is_empty(), 90.0)
	_ok(t >= 0.0 and not v.has("dug"), "зарыл и закрывает: %.0f с" % t)
	P.health = 100.0
	await T.put(f * (Jail.OUT + Vector3(0, 0.2, -0.4)))
	await T.sec(1.0)
	_ok(not J.on.out and not J.on.has("nab") and P.health > 99.0 and J.on.has("go"), "вышел, пока дверь закрывали, - не побег: велено %s" % J.on.get("go", "-"))


## Велели выйти к столбу, а он в камере, и дверь уже закрыли. Днём его выпускают на работу, а не держат так вечно.
func _k() -> void:
	_ok(await R._jailed(), "сидит")
	if J.on.is_empty() or J.on.has("go"):
		return
	J._send("yard", "arrest")
	J.on.from = G.sky.day() - 1
	G.sky.time = floorf(G.sky.time) + 0.5
	J.on.last = G.sky.time
	J.on.fed = Jail._meal_no()
	J.on.erase("due")
	var t: float = await R._wait(func() -> bool: return J.on.get("go", "") == "out" and J.on.get("open", false), 45.0)
	_ok(t >= 0.0, "отперли и зовут на работу: %.0f с, велено %s" % [t, J.on.get("go", "-")])
	await R.W._leave()
	await T.sec(1.0)
	_ok(J.on.get("day", false), "вышел и работает")


## Выбил бревно под окном, и решётка рухнула. Жители без запаса леса ставят всё заново, и сруб снова цел.
func _h() -> void:
	_ok(await R._jailed(), "сидит")
	if J.on.is_empty() or J.on.has("go"):
		return
	var log: Build.Piece = R._piece(J._frame() * Vector3(Jail.HALF, 0.75, 0), 1.2, ["log", "log_clean", "log_birch"])
	_ok(log != null, "бревно под окном нашли")
	if log == null:
		return
	v.crew.pile = 0.0
	G.build.remove(log.id)
	await T.sec(2.0)
	J.ward.survey(v)
	var gone := (v.get("holes", []) as Array).size()
	J.nab("breakout")
	J.nabbed(J.guard)
	_ok(J.on.get("go", "") == "yard" and gone > 0, "не хватает деталей: %d, ждать у столба" % gone)
	await R.W._walk(J.hold_at(), 0.9, 30.0)
	var t: float = await R._wait(func() -> bool: return Outcry.holes(v, true).is_empty() and J.ward.survey(v, false) == 0.0, 420.0)
	_ok(t >= 0.0, "жители добыли лес и починили: %.0f с, осталось дыр %d" % [t, Outcry.holes(v, true).size()])
	await R._until_in(120.0)
	_ok(not J.on.has("go") and not J.on.has("yard") and J.inside(P.global_position), "завели и заперли")
	var up := (J.on.ids as Array).filter(func(id: int) -> bool: return G.build.parts.has(id)).size()
	_ok(up == (J.on.ids as Array).size() and J.ward.survey(v, false) == 0.0, "сруб цел: %d из %d" % [up, (J.on.ids as Array).size()])


## Уйти от столба далеко и подождать, пока хватятся.
func _bolt() -> void:
	var f := J._frame()
	if J.ward.junk().is_empty():
		_junk(f)
	if J.on.get("go", "") != "yard" and not J.on.has("yard"):
		J._send("yard", "arrest")
	await T.put(J.hold_at() + Vector3(0, 0.3, 0))
	await T.sec(1.0)
	await T.stand(T.open(J.hold_at() - f.basis.z * 24.0, 6.0))
	var left := float(J.on.left)
	for i in 240:
		if J.on.has("nab") or float(J.on.left) > left + 0.1:
			break  # стражник бывает рядом: ловит сразу
		if J.ward.junk().is_empty():
			_junk(f)  # приберётся - позовёт внутрь, и это уже другой случай
		await T.sec(0.25)


# --- в углу


func _c() -> void:
	_ok(await R._jailed(), "сидит")
	if J.on.is_empty() or J.on.has("go"):
		return
	var f := J._frame()
	await R.W._walk(f * Vector3(Jail.HALF - 0.6, 0, Jail.HALF - 0.6), 0.4, 10.0)
	var g := J.guard
	J.nab("hit")
	(g.brain as Jail.Watch)._beat = 14.0  # рука занята: раньше он за это время подходил вплотную
	var least := 99.0
	var been := false
	var t := 0.0
	while t < 40.0 and is_instance_valid(g):
		if J.inside(g.global_position):
			been = true
			least = minf(least, G.flat(g.global_position - P.global_position).length())
		elif been and not J.on.has("nab"):
			break
		await T.get_tree().physics_frame
		t += 1.0 / 60.0
	_ok(been and least > 1.15 and least < 2.0, "ближе вытянутой руки не подошёл: %.2f м" % least)
	_ok(is_instance_valid(g) and not J.inside(g.global_position), "после поимки отошёл за дверь: %.0f с" % t)


# --- долг


func _d() -> void:
	Debt.fine({"village": v.id}, 100, {}, 5.0, "проверка")
	_ok(await R._jailed(), "сидит, за ним долг 100")
	if J.on.is_empty() or J.on.has("go"):
		return
	_junk(J._frame())
	J._open(true)
	await T.sec(1.2)
	for i in 2:
		await _bolt()
		await T.put(J.hold_at() + Vector3(0, 0.3, 0))
		await T.sec(1.5)
	await _bolt()
	await R._wait(func() -> bool: return J.on.has("go") and not J.on.has("nab"), 60.0)
	var all: Array = G.folk.debts.list
	_ok(all.size() == 1 and int(all[0].coins) == 100, "после двух ложных побегов и одного настоящего долг тот же: %s" % [all.map(func(d: Dictionary) -> int: return int(d.coins))])
	J._free()
	J._end(true)
	_ok(all.size() == 1 and int(all[0].coins) == 100, "и после отсидки")
