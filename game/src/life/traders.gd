class_name Traders
## Какие суда ходят от порта к порту: виды из каталога Kinds в их размерах. Рейс помнит чертёж строкой: "k/snow" - вид каталога,
## а просто "brig" - чертёж Shipwright, каким судно строили прежние версии: такие и дальше остаются собой.
## Кто куда заходит, решают осадка и длина, а кого встретишь чаще - берег, век и то, чему здесь уже научились.

const MARK := "k/"
const BIG := 26.0  # длиннее этого судно большое: деталей в нём тысячи
const HUGE := 33.0  # а такое - целая улица каменного города: больше одного рядом не бывает
## Сколько настоящих судов держит порт: [больших, всего] на слабом, среднем и сильном телефоне. На телефоне не замерено: предел
## взят с запасом по счёту треугольников.
const MOST: Array[Vector2i] = [Vector2i(1, 2), Vector2i(1, 3), Vector2i(2, 4)]
const LONG: Array[float] = [33.0, 99.0, 99.0]  # на слабом телефоне самых больших нет
const LANDS: Array[String] = ["english", "dutch", "french", "iberia", "north", "south", "west"]

static var _of := {}  # чертёж -> размеры
static var _line := {}  # чертёж -> где начало координат стоящего судна над водой: по готовому корпусу
static var _kept := {}  # чертёж -> детали: большое судно считается секунды, а копия - мгновение
static var _lock := Mutex.new()


static func has(plan: String) -> bool:
	return Kinds.LIST.has(plan.trim_prefix(MARK)) if plan.begins_with(MARK) else Shipwright.PLANS.has(plan)


static func kind(plan: String) -> Dictionary:
	return Kinds.LIST.get(plan.trim_prefix(MARK), {}) if plan.begins_with(MARK) else {}


## {l, wide, deep - сколько воды нужно, h - борт над килем, draw, bow, stern, sprit, masts}
static func of(plan: String) -> Dictionary:
	var c: Dictionary = _of.get(plan, {})
	if not c.is_empty():
		return c
	if plan.begins_with(MARK):
		var id := plan.trim_prefix(MARK)
		var k: Dictionary = Kinds.LIST[id]
		var z := Kinds.size(id)
		c = {"l": z.x, "wide": z.y, "deep": Kinds.deep(id), "draw": Kinds.draught(id), "n": int(k.n), "square": true}
		if k.has("l"):
			var up := func(a: Array) -> float: return 0.0 if a.is_empty() else -float(a[0]) if float(a[0]) < 0.0 else Draft.HEAD * a.size() + Draft.LIP - float(k.r)
			c.merge({"h": float(k.d[-1]) + float(k.r), "stern": up.call(k.get("a", [])), "bow": up.call(k.get("f", [])), "sprit": float(k.get("j", 0.0)), "masts": k.m})
		else:
			var p: Dictionary = Shipwright.PLANS[k.base]
			c.merge({"h": Shipwright.tall(p), "stern": float(p.stern), "bow": float(p.bow), "sprit": float(p.get("sprit", 0.0)), "masts": (p.masts as Array).map(func(m: Array) -> Array: return [m[0], m[1], ""])})
	else:
		var p: Dictionary = Shipwright.PLANS[plan]
		var deep := float(Dockside.DEEP.get(plan, 1.5))
		c = {"l": float(p.l), "wide": float(p.k), "deep": deep, "draw": deep * 0.75, "n": 0, "h": float(p.get("h", float(p.l) * 0.16)), "stern": float(p.get("stern", 0.0)), "bow": float(p.get("bow", 0.0)), "sprit": float(p.get("sprit", 0.0)), "masts": p.masts}
	_of[plan] = c
	return c


static func line(plan: String) -> float:
	var had: Variant = G.peek(_line, plan)
	if had != null:
		return had
	if plan.begins_with(MARK):
		return -float(of(plan).draw) - Shaped.KEEL.x * 0.5
	return float(Dockside.LINE.get(plan, 0.0))


## Как называть в разговоре: «шхуна», «флейт».
static func title(plan: String) -> String:
	if not plan.begins_with(MARK):
		return str(Dockside.KIND.get(plan, ""))
	var s := str(Kinds.NAME.get(plan.trim_prefix(MARK), ""))
	return s.left(1).to_lower() + s.substr(1)


static func war(plan: String) -> bool:
	return kind(plan).get("sort", "") == "war"


# --- постройка


## Детали судна в осях киля. Можно в рабочем потоке. stage: 0 - киль и шпангоуты, 1 - обшивка, 2 - палубы, 3 - всё с парусами.
static func parts(plan: String, stage := 3) -> Array:
	if not plan.begins_with(MARK):
		return Shipwright.parts(plan, stage)
	_lock.lock()
	var had: Array = _kept.get(plan, [])
	_lock.unlock()
	if had.is_empty():
		had = Baked.plan(plan)
		if had.is_empty():
			had = Whole.list(Kinds.order(plan.trim_prefix(MARK)))
		_lock.lock()
		if _kept.size() > 5:
			_kept.erase(_kept.keys()[0])
		_kept[plan] = had
		_lock.unlock()
	if stage < 3:
		had = had.filter(func(p: Build.Piece) -> bool:
			var form := str(p.data.get("form", ""))
			if stage < 2:
				return form in (["keel", "rib"] if stage == 0 else ["keel", "rib", "skin", "port", "cap"])
			return not p.item in ["mast", "yard", "rope", "line", "nest"] and not form in ["flag", "net", "nest"] and not p.data.has("sail"))
	return Shipwright.again(had)


## Как готовый корпус сядет на воду своим весом. Считается по обмеру корпуса, поэтому годится и до того, как судно в мире.
static func sit(plan: String, v: Vehicle) -> void:
	if not plan.begins_with(MARK) or v._cols.is_empty():
		return
	var lo := -8.0
	var hi := 8.0
	for k in 18:
		var y := (lo + hi) * 0.5
		var t := 0.0
		for i in v._cols.size() / 5:
			t += clampf(y - v._cols[i * 5 + 2], 0.0, v._cols[i * 5 + 3] - v._cols[i * 5 + 2]) * v._cols[i * 5 + 4]
		for q in v._solid:
			t += q.w * clampf((y - q.y) / 0.34 + 0.5, 0.0, 1.0)  # дерево под водой тоже держит, см. Vehicle._buoy
		if t * 1000.0 < v.mass:
			lo = y
		else:
			hi = y
	G.keep(_line, plan, -lo)


static func spawn(plan: String, at: Transform3D, stage := 3) -> Vehicle:
	if not plan.begins_with(MARK):
		return Shipwright.spawn(plan, at, stage)
	var v := Vehicle.new()
	v.transform = at
	for p in _fit(v, plan, stage):
		v._shape(p)
	return stand(v, at)


## Корпус и обмер по чертежу. Отдаёт детали, которым нужны свои узлы.
static func _fit(v: Vehicle, plan: String, stage: int) -> Array[Build.Piece]:
	var later := v.assemble(parts(plan, stage), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
	if stage == 3:
		sit(plan, v)
	return later


## Собранное судно встаёт в мир.
static func stand(v: Vehicle, at: Transform3D) -> Vehicle:
	v.transform = at
	v.lost = false
	G.game.vehicles.add_child(v)
	v.reset_physics_interpolation()
	return v


## То же судно, но строит его рабочий поток, а узлы пушек и фонарей ставятся понемногу за кадр: разом это десятки миллисекунд.
## fn получает его в главном потоке ещё не в мире: либо stand(), либо free().
static func raise(plan: String, stage: int, fn: Callable) -> void:
	var v := Vehicle.new()
	v.lost = true  # пока не готово, для мира его нет
	G.job(func() -> void:
		var later := _fit(v, plan, stage)
		v.bilge.picture()
		G.ripen(v.solids())
		_furnish.call_deferred(v, later, fn), true, Vector3.INF, true)


static func _furnish(v: Vehicle, later: Array[Build.Piece], fn: Callable) -> void:
	while not later.is_empty() and fn.is_valid():
		var u := Time.get_ticks_usec()
		var most := G.spare(1500, 400)
		while not later.is_empty() and Time.get_ticks_usec() - u < most:
			v._shape(later.pop_back())
		G.spent(u)
		if not later.is_empty():
			await G.tree.process_frame
	if fn.is_valid():
		fn.call(v)
	else:
		v.free()  # пока строили, мир закрыли


# --- кого ждать


## Чей это берег: соседние порты одной страны, дальше - другая.
static func land(p: Vector3) -> String:
	return LANDS[absi(hash(Vector2i(floori(p.x / 1800.0), floori(p.z / 1800.0)))) % LANDS.size()]


## Век, до которого здесь дошло судостроение: вместе с молвой о судах игрока.
static func century(v: Dictionary) -> int:
	return 18 if Ages.heard(v, "hull4") else 17 if Ages.heard(v, "hull3") else 16 if Ages.heard(v, "hull2") else 15


## Насколько часто этот вид заходит сюда. 0 - никогда. Старые суда служат ещё век, а военные в торговом порту редкость.
static func often(id: String, v: Dictionary) -> float:
	var c: Dictionary = Kinds.LIST[id]
	var now := century(v)
	var l := Kinds.size(id).x
	if l < 6.5 or c.s == "boats" and c.sort == "war" or now < int(c.age[0]) or l > {15: 16.0, 16: 24.0, 17: 33.0, 18: 99.0}[now] or l > LONG[Dockside._rank()]:
		return 0.0
	var old := now - int(c.age[1])
	var k := 1.0 if old <= 0 else 0.3 if old == 1 else 0.08
	if c.has("land") and not land(v.p) in c.land:
		k *= 0.25
	if c.sort == "war":
		if Dockside._port(v).is_empty() and not v.get("town", false):
			return 0.0
		k *= 0.04 if c.s == "line" else 0.15
	return k


## Виды, что могут прийти, в случайном порядке: частые чаще впереди. most - длиннее не нужны, least - короче.
static func draw(v: Dictionary, least := 0.0, most := 99.0) -> Array[String]:
	var list := []
	for id: String in Kinds.LIST:
		var l := Kinds.size(id).x
		var k := often(id, v) if l >= least and l <= most else 0.0
		if k > 0.0:
			list.append([-log(maxf(1e-6, G.rng.randf())) / k, MARK + id])
	list.sort()
	var out: Array[String] = []
	for q: Array in list:
		out.append(q[1])
	return out


const YARD: Dictionary = {"cutter": Vector2(12.0, 14.6), "ketch": Vector2(14.6, 18.6), "brig": Vector2(18.6, 24.5), "galleon": Vector2(24.5, 32.0)}

## Что деревня заложит вместо прежнего тендера, кеча, брига или галеона: здешний вид того же разряда, которому у берега хватит
## воды. Пусто - воды мало, и строят маленькое судно по старому чертежу.
static func home(v: Dictionary, k: String) -> String:
	if not YARD.has(k):
		return ""
	var best := ""
	var most := 0.0
	for id: String in Kinds.LIST:
		var z := Kinds.size(id)
		if z.x < YARD[k].x or z.x >= YARD[k].y or Kinds.LIST[id].sort == "war" or Harbor.water(v, 10.0 + z.x * 0.6) < Kinds.deep(id):
			continue
		var c := often(id, v) * (0.6 + 0.4 * fposmod(hash(str(v.id) + id) * 0.000137, 1.0))  # у каждой деревни свой, и всегда один
		if c > most:
			most = c
			best = MARK + id
	return best


## Кого встретить в открытом море: торговца или пирата под стать судну игрока.
static func stranger(what: String, at: Vector3, foe: float) -> String:
	var near := G.folk.around(at, 1)
	if what == "trader" and not near.is_empty():
		var list := draw(near[0], 12.0, clampf(foe * 1.4, 18.0, 31.0)).filter(func(p: String) -> bool: return not war(p))
		return list[0] if not list.is_empty() else MARK + "sloop"
	var fast := ["sloop", "schooner", "bermuda", "brigantine", "topschooner", "xebec"]
	return MARK + str(fast[G.rng.randi() % (2 if foe < 14.0 else 4 if foe < 22.0 else 6)])


## Длиннее какого судна порт сейчас не примет: рядом уже стоят или идут эти.
static func longest(trips: Array) -> float:
	var big := 0
	var huge := 0
	for t: Dictionary in trips:
		var l := float(of(t.plan).l) if has(str(t.plan)) else 0.0
		big += 1 if l > BIG else 0
		huge += 1 if l > HUGE else 0
	return BIG if big >= MOST[Dockside._rank()].x else HUGE if huge > 0 else 99.0
