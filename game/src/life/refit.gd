class_name Refit
## Снарядить судно с берега или разгрузить его до корпуса. Всё, что не корпус, - пушки, груз, такелаж, мебель, гамаки, лампы -
## своя команда выносит, складывает рядами у лагеря под караулом, а потом тем же путём возвращает на прежние места.
## Тяжёлое поднимают реей с блоком (Lading), посильное вчетвером несут на руках по сходням, лёгкое - поодиночке, а с рейда всё
## возит шлюпка. Вещь на берегу - обычная деталь с меткой refit, её место на судне помнит запись дела.
##
## Вещь: {id, k - какого рода, recs: [{i, xf - в осях судна, size, d}], st - как выглядит связкой, kg, size, how - чем берут,
## w - где: ship, hand - в руках, boat - в шлюпке, land - у борта под краном, shore - на своём месте в ряду, gone - пропала,
## on - откуда берут на судне, cell - место в ряду, at - где лежит сейчас, yaw}.

const HAND := 38.0  # столько несёт один, кг
const TEAM := 170.0  # столько несут вчетвером
const MEN := 12  # больше разом не занимают
const NEAR := 110.0  # дальше от игрока дело идёт по часам
const WIDE := 7.5  # половина ряда на берегу
const ROWS: Array[String] = ["gun", "load", "home", "bed", "lamp", "rope", "spar", "powder"]

var jobs: Array[Job] = []


# --- приказы


func of(v: Vehicle) -> Job:
	for j in jobs:
		if v != null and j.v == v:
			return j
	return null


## Обжитое на берегу: гамаков и столов на палубе пока не заводят.
func bare(v: Vehicle) -> bool:
	var j := of(v)
	if j == null:
		# Мир только открыли, дело ещё ищет своё судно: гамаков пока не вешать.
		return v != null and jobs.any(func(o: Job) -> bool: return not o.wake.is_empty() and v.global_position.distance_to(o.wake.at) < 10.0)
	return j.mode != "" or j.any(["shore", "land"], "bed")


## Приказ: out - разгрузить до корпуса, иначе снарядить. Повторный останавливает. Возвращает [вышло ли, ответ людей].
func order(s: Squad, v: Vehicle, out: bool) -> Array:
	var j := of(v)
	var what := "out" if out else "in"
	if j and j.mode == what and not j.stop:
		j.stop = true
		return [true, Lang.t("Отставить: начатое донесём и хватит. Остальное ждёт приказа")]
	if j and j.mode != "" and j.mode != what:
		j.stop = true
		return [false, Lang.t("Сначала донесём то, что в руках. Потом прикажи ещё раз")]
	if v.linear_velocity.length() > 1.2 or v.driven:
		return [false, Lang.t("Сначала останови судно")]
	if G.folk.lading.of(v) != null:
		return [false, Lang.t("Сначала закончим с пушками")]
	if j == null:
		j = Job.new()
		j.v = v
		j.id = randi() & 0xffffff
	j.s = s
	var no := j.begin(what)
	if no != "":
		return [false, no]
	if not j in jobs:
		jobs.append(j)
	return [true, j.word()]


## Уходит судно, а вещи ещё на берегу или в руках. Первый раз - предупредить, второй раз подряд - уйти. Пусто - можно.
func warn(v: Vehicle) -> String:
	var j := of(v)
	if j == null or not j.any(["shore", "land", "hand", "boat"]):
		return ""
	var now := Time.get_ticks_msec()
	if now - j.told < 25000:
		j.drop_all()
		return ""
	j.told = now
	var n := j.things.filter(func(t: Dictionary) -> bool: return t.w in ["shore", "land", "hand", "boat"]).size()
	return Lang.t("Сначала вернём вещи: на берегу осталось %d. Всё равно уходишь - прикажи ещё раз, они останутся там без караула") % n


## Стоит ли у этих вещей караул: при нём чужие не берут.
func guarded(p: Vector3) -> bool:
	return jobs.any(func(j: Job) -> bool: return not j.yard.is_empty() and G.flat(p).distance_to(G.flat(j.yard.at)) < 26.0 and j.on_watch() > 0)


func tick(dt: float) -> void:
	for j in jobs.duplicate():
		j.step(dt)
		if j.over:
			j.refund()
			j.close()
			jobs.erase(j)


func save() -> Array:
	return jobs.filter(func(j: Job) -> bool: return not j.over and (is_instance_valid(j.v) or not j.wake.is_empty())).map(func(j: Job) -> Dictionary: return j.save())


func restore(list: Array) -> void:
	for j in jobs:
		j.close()
	jobs.clear()
	for d: Dictionary in list:
		var j := Job.new()
		j.wake = d
		jobs.append(j)


# --- что снимают


## К какому ряду относится деталь судна. Пусто - это корпус: остаётся на месте.
static func kind(p: Build.Piece) -> String:
	var form: String = p.data.get("form", "")
	if p.item == "cannon":
		return "gun"
	if p.fix == "lashed":
		return "" if not p.data.has("st") else "powder" if powder(p.data.st) else "gun" if p.data.st.id == "cannon" else "load"
	if p.fix in ["yard", "boom"]:
		return "spar"
	if p.fix in ["line", "pulley"] or form in ["net", "flag"]:
		return "rope"
	if p.fix == "sling" or p.item == "bedroll":
		return "bed"
	if p.fix == "lamp":
		return "lamp"
	if form == "chart":
		return "home"
	if form != "" or p.fix in ["door", "shutter", "helm", "wellhead"] or p.item in ["ladder", "helm", "sign", "pump"]:
		return ""
	return "home" if Items.get_def(p.item).get("c", "") == "home" else ""


static func powder(st: Dictionary) -> bool:
	return st.id == "gunpowder" or (st.get("load", []) as Array).any(func(q: Dictionary) -> bool: return q.id == "gunpowder")


static func weigh(p: Build.Piece, k: String) -> float:
	match k:
		"gun":
			return Lading.GUN
		"load", "powder":
			return Cargo.weight(p.data.st) - float(p.data.st.get("water", 0.0))  # воду из бочки перед тем выплеснут
		"spar":
			return p.size.x * p.size.y * p.size.z * 560.0 + Rig.area(p) * 0.45
		"rope":
			return maxf(0.6, p.size.x * 0.28) if p.fix == "line" else 3.0
	var w := Items.weight({"id": p.item, "n": 1}) if Items.has(p.item) else 4.0
	for st: Dictionary in p.data.get("items", []):
		w += Items.weight(st) if not st.is_empty() else 0.0
	return w


## Стоит ли такая вещь на земле сама, как мебель.
static func stands(p: Dictionary) -> bool:
	var d := Items.get_def(p.i)
	return d.get("c", "") == "home" and not d.get("part", {}).get("fix", "") in ["sling", "lamp"] and not p.d.has("form")


## Парус, скатанный вдоль снятой реи.
static func furl(st: Dictionary, to: Node3D) -> void:
	var u := Shaped.Soup.new()
	var l := float(st.get("l", 3.6))
	for i in 5:
		var a := Vector3(l * (-0.42 + i * 0.168), 0.16 + 0.02 * (i % 2), 0.04)
		Props.bar(u, a, a + Vector3(l * 0.168, 0.02 - 0.04 * (i % 2), 0), 0.24, 0.22, Color(str(st.sail)), 12.0)
	var m := MeshInstance3D.new()
	m.mesh = Shaped.to_mesh(u)
	m.material_override = G.mat("solid")
	Shade.cast(m, true)
	to.add_child(m)


static func names(all: Dictionary) -> String:
	var a: Array[String] = []
	for id: String in all:
		if int(all[id]) > 0:
			a.append("%s %d" % [Lang.low(Items.title(id)), int(all[id])])
	return ", ".join(a)


# --- одно судно


class Job extends RefCounted:
	var id := 0
	var v: Vehicle
	var s: Squad
	var mode := ""  # out - выносят, in - возвращают, пусто - вещи просто лежат под караулом
	var stop := false
	var over := false
	var things: Array[Dictionary] = []
	var yard: Dictionary = {}  # где складывают: {at, yaw, x, z, deep - ряд, который заполняют, k}
	var total := 0
	var n := 0
	var told := -100000
	var wake: Dictionary = {}  # из записи: ждёт своё судно
	var men: Array[Porter] = []
	var skiff: Barge = null  # на рейде
	var gate: Dictionary = {}  # у причала: сходни
	var land: Dictionary = {}  # куда опускает кран
	var _teams: Array[Dictionary] = []
	var _lift: Lading.Lift = null
	var _plank: Node3D = null
	var _tent: Node3D = null
	var _next := 1
	var _t := 0.0
	var _far := 0.0
	var _found: Dictionary = {}  # вещь -> деталь на берегу
	var _look := -1
	var _fresh := false  # только что загрузили: караул уже у вещей
	var _pyre := -1.0
	var stones := -1.0  # камни в трюме до разгрузки: без груза их подсыпают, потом лишнее выбрасывают
	var _exit := Vector3.INF
	var _can: Dictionary = {}
	var _held := {"heavy": true, "rope": true, "spar": true}  # чего ещё ждут остальные
	var _call_up := false  # крану не хватает рук

	func any(where: Array, k := "") -> bool:
		return things.any(func(t: Dictionary) -> bool: return t.w in where and (k == "" or t.k == k))

	func left() -> int:
		return things.filter(func(t: Dictionary) -> bool: return t.w in (["ship"] if mode == "out" else ["shore"]) and t.get("how", "") != "stay").size()

	func note() -> String:
		if mode == "":
			return Lang.t("На берегу под караулом: %d") % things.filter(func(t: Dictionary) -> bool: return t.w in ["shore", "land"]).size()
		if stop:
			return Lang.t("Заканчиваем начатое")
		return (Lang.t("Выносим на берег: %d из %d") if mode == "out" else Lang.t("Ставим на места: %d из %d")) % [mini(n, total), total]

	func word() -> String:
		return (Lang.t("Разгружаем до корпуса, снять %d. Складываем рядами на берегу, у вещей караул") if mode == "out" else Lang.t("Снаряжаем судно: перенести %d, каждую вещь на своё место")) % total

	# --- начало

	func begin(what: String) -> String:
		if crew(true).is_empty():
			return Lang.t("Рук нет: команда далеко или занята")
		if not _reach():
			return Lang.t("Берег далеко: подойди к причалу или ближе полусотни метров")
		if land.is_empty() and s.ashore and not crew(true).any(func(q: Person) -> bool: return aboard(q)):
			return Lang.t("Сначала верни людей на борт: на судне никого, вещи принять некому")
		if what == "in" and not yard.is_empty() and any(["shore", "land"]) and (yard.at as Vector3).distance_to(v.global_position) > 110.0:
			return Lang.t("Снятые вещи лежат далеко: подведи судно туда, где разгружались")
		things.assign(things.filter(func(t: Dictionary) -> bool: return t.has("team") or not t.w in ["ship", "gone", "done"]))
		var add := collect() if what == "out" else gather()
		if what == "out" and add.is_empty():
			return Lang.t("Снимать нечего: на судне один корпус")
		if what == "in" and add.is_empty() and not any(["shore", "land"]):
			var no := lacks()
			if _bare_masts():
				s.task = "rig"
				return Lang.t("Судно укомплектовано, осталось оснастить мачты. Материал берём из трюма")
			return Lang.t("Судно и так укомплектовано") if no.is_empty() else Lang.t("Нести нечего. Не хватает: %s") % Refit.names(no)
		if what == "out" and stones < 0.0:
			stones = float(_keel().get("ballast", -1.0))
		mode = what
		stop = false
		things.append_array(add)
		for t in things:
			t.how = ""
		_can.clear()
		for c: Squad in [s, G.folk.fleet.of(v)]:
			if c:
				c.setup = {}  # гамак, что начали вешать, иначе окажется лишним
		_gates()
		_lay(add.filter(func(t: Dictionary) -> bool: return not t.has("cell")))
		total = left()
		n = 0
		v.moored = true
		return ""

	func _keel() -> Dictionary:
		for p in v.parts:
			if p.data.get("form", "") == "keel":
				return p.data
		return {}

	func aboard(q: Person) -> bool:
		var o := v.global_transform.affine_inverse() * q.global_position
		var lv := Berth.levels(v)
		return not lv.is_empty() and absf(o.x) < v._wide * 0.5 and absf(o.z) < v._len * 0.5 and o.y > float(lv[0].y) - 0.6

	## Как попасть на берег: у причала - сходни, на рейде - шлюпка. false - никак.
	func _reach() -> bool:
		var g := Lading.Guns.new()
		g.v = v
		land = g.landing()
		if land.has("boat"):
			land = {}
		gate = {}
		if land.is_empty() and _same_gate():
			return true
		if land.is_empty():
			return s.vessel == v and s.bank() != Vector3.INF
		var l := Lading.Lift.new()
		l.v = v
		l._gate(land, v.global_transform.affine_inverse() * (land.p as Vector3))
		gate = l.gate
		_exit = _off_pier(v.global_transform * (gate.foot as Vector3))
		_dock = {"at": v.global_position, "gate": gate, "land": land}
		return true

	var _dock: Dictionary = {}  # где стояли у причала: {at, gate, land}

	## Стоим у тех же сходней: место под краном сейчас занято снятой вещью, но причал-то на месте.
	func _same_gate() -> bool:
		if _dock.is_empty() or G.flat(v.global_position - (_dock.at as Vector3)).length() > 1.5:  # без груза судно всплывает, но стоит там же
			return false
		# Под самым бортом щель, поэтому щупаем настил там, куда опускает кран.
		var at: Vector3 = _dock.land.p
		if G.ray(at + Vector3(0, 2.5, 0), at - Vector3(0, 1.0, 0), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty():
			return false
		gate = _dock.gate
		land = _dock.land
		_exit = _off_pier(v.global_transform * (gate.foot as Vector3))
		return true

	## С причала сходят на сушу, а не в воду. INF - уже на суше или прямой дороги нет.
	func _off_pier(a: Vector3) -> Vector3:
		if G.world.water_level(a.x, a.z) < -900.0:
			return Vector3.INF
		var best := Vector3.INF
		var far := 60
		for i in 24:
			var d := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 24.0)
			for k in range(1, far):
				var p := a + d * k
				var l := G.world.water_level(p.x, p.z)
				if l < -900.0:
					far = k
					best = p + d * 1.2
					best.y = G.world.top(best.x, best.z)
					break
				var h := G.ray(p + Vector3(0, 1.2, 0), p - Vector3(0, 1.2, 0), G.LAYER_TERRAIN | G.LAYER_BUILD)
				if h.is_empty() or (h.position as Vector3).y < l:
					break
		return best

	func shore_at() -> Vector3:
		return land.p if land.has("p") else s.bank()

	## Всё, что на судне не корпус.
	func collect() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		var packs := {}
		var busy := []
		for t in things:
			busy.append_array(t.get("ps", []))
		var one: Dictionary = {"rope": 12, "bed": 3, "lamp": 3}
		for p in v.parts:
			var k := Refit.kind(p)
			if k == "" or p in busy:
				continue
			var kg := Refit.weigh(p, k)
			var at := _by(p, k)
			if one.has(k):
				var key := "%s%s%d" % [k, "" if k == "rope" else p.item, roundi(at.y)]
				var was: Dictionary = packs.get(key, {})
				if not was.is_empty() and float(was.kg) + kg <= Refit.HAND and was.ps.size() < int(one[k]):
					was.ps.append(p)
					was.kg += kg
					was.st.n = was.ps.size() if k != "rope" else 1 + was.ps.size() / 4
					continue
				packs[key] = _thing(k, p, kg, at)
				out.append(packs[key])
				continue
			out.append(_thing(k, p, kg, at))
		var inv := v.global_transform.affine_inverse()
		for c: Node in G.loose.get_children():
			var b := c as LooseItem
			if b == null or b.is_queued_for_deletion() or b.get_parent() != G.loose:
				continue
			var o := inv * b.global_position
			if things.any(func(q: Dictionary) -> bool: return q.has("item") and is_same(q.item, b)):
				continue
			if absf(o.x) > v._wide * 0.5 or absf(o.z) > v._len * 0.5 or o.y < 0.0 or o.y > 14.0:
				continue
			var t := {"id": _next, "k": "powder" if Refit.powder(b.st) else "gun" if b.st.id == "cannon" else "load", "recs": [], "st": b.st, "kg": Lading.GUN if b.st.id == "cannon" else Items.weight(b.st), "size": b.size(), "w": "ship", "on": o, "at": Vector3.ZERO, "yaw": 0.0, "how": "", "item": b, "lies": inv * b.global_transform}
			_next += 1
			out.append(t)
		return out

	func _thing(k: String, p: Build.Piece, kg: float, at: Vector3) -> Dictionary:
		var st: Dictionary = p.data.st if k in ["load", "powder"] or p.fix == "lashed" else {"id": "rope", "n": 1} if k == "rope" else {"id": "map", "n": 1} if p.data.get("form", "") == "chart" else {"id": p.item, "n": 1}
		if k == "spar":
			st.l = p.size.x
			if p.data.has("sail"):
				st.sail = str(p.data.sail.get("c", Rig.LINEN))
		var size := p.size
		if k in ["rope", "lamp", "bed"] or p.data.get("form", "") == "chart":
			size = G.loose.size_of(st)
		var t := {"id": _next, "k": k, "recs": [], "st": st, "kg": kg, "size": size, "w": "ship", "on": at, "at": Vector3.ZERO, "yaw": 0.0, "how": "", "ps": [p]}
		_next += 1
		return t

	## Где встать, чтобы снять эту деталь: снасти - с палубы у мачты, остальное - рядом с вещью.
	func _by(p: Build.Piece, k: String) -> Vector3:
		var o := p.xf.origin
		if k in ["spar", "rope"]:
			return Mate.on_deck(v, Vector3((0.8 if o.x >= 0.0 else -0.8), 0, o.z))
		var l := Berth.level_at(v, o.y - (1.2 if k == "lamp" else p.size.y * 0.5 - 0.2))
		if l.is_empty():
			return Mate.on_deck(v, Vector3(o.x * 0.6, 0, o.z))
		var z := clampf(o.z, -v._len * 0.42, v._len * 0.42)
		var w := Berth.breadth(l, z - 0.3, z + 0.3)
		return Vector3(clampf(o.x - signf(o.x) * minf(absf(o.x), 0.6), float(w[0]) + 0.3, maxf(float(w[0]) + 0.3, float(w[1]) - 0.3)), float(l.y), z)

	# --- чего не хватает

	## С берега берут и то, чего на судне не было, но нужно: пушки к пустым люкам, порох и камень к ним, снасти, воду.
	func gather() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		var from := s.depot if s.depot != Vector3.INF and s.depot.distance_to(v.global_position) < 90.0 else Vector3.INF
		var g := Lading.Guns.new()
		g.v = v
		var spots: Array = g.spots().filter(func(q: Dictionary) -> bool: return not things.any(func(t: Dictionary) -> bool: return t.k == "gun" and t.recs.any(func(r: Dictionary) -> bool: return (r.xf as Transform3D).origin.distance_to(q.xf.origin) < 0.8)))
		var loose := g._loose()
		for q: Dictionary in spots:
			var t := {"id": _next, "k": "gun", "recs": [{"i": "cannon", "xf": q.xf, "size": Items.get_def("cannon").part.size, "d": {}}], "st": {"id": "cannon", "n": 1}, "kg": Lading.GUN, "size": Items.get_def("cannon").part.size, "w": "shore", "on": (q.xf as Transform3D).origin, "at": from, "yaw": 0.0, "how": "", "cell": from}
			if not loose.is_empty():
				var b: LooseItem = loose.pop_back()
				t.at = b.global_position
				t.cell = t.at
				t.item = b
			elif from != Vector3.INF and s.count("cannon") > 0:
				s.store["cannon"] = s.count("cannon") - 1
				t.stock = true
			else:
				break
			_next += 1
			out.append(t)
		if from == Vector3.INF:
			return out
		var want := needs(out.size())  # пушки, что берут этим же приказом, тоже просят пороха и ядер
		for id: String in want:
			var k := mini(int(want[id]) - Hold.count(v, id), s.count(id))
			var one := maxf(0.05, Items.weight({"id": id, "n": 1}))
			while k > 0:
				var m := mini(k, maxi(1, int(Refit.HAND / one)))
				k -= m
				s.store[id] = s.count(id) - m
				out.append({"id": _next, "k": "stock", "recs": [], "st": {"id": id, "n": m}, "kg": one * m, "size": Vector3(0.6, 0.5, 0.5), "w": "shore", "on": _hatch(), "at": from, "cell": from, "yaw": 0.0, "how": "", "stock": true})
				_next += 1
		return out

	## Сколько чего держать в трюме: к пушкам - порох и камень, к парусам - верёвку и парусину, людям - еду и доски на починку.
	func needs(more_guns := 0) -> Dictionary:
		var guns := more_guns + Lading.Guns.guns(v).size() + things.filter(func(t: Dictionary) -> bool: return t.k == "gun" and t.w in ["shore", "land", "hand", "boat"]).size()
		var out := {"gunpowder": guns * 6, "stone": guns * 3, "plank": 12 if s.mates.size() < 8 else 24, "rope": 6, "sailcloth": 6}
		if s.vessel == v:
			# И то, что велено держать на палубе у пушек.
			var more := s.stock.wants()
			for id: String in more:
				out[id] = maxi(int(out.get(id, 0)), int(more[id])) if id in ["gunpowder", "stone"] else int(out.get(id, 0)) + int(more[id])
		for q: Array in _slack():
			out[q[0]] = int(out.get(q[0], 0)) + int(q[1])
		return out

	## Мачты, на которых ещё нет рей и парусов: сколько на них уйдёт.
	func _slack() -> Array:
		var cloth := 0
		for p in v.rig.spars:
			if not p.data.has("sail") and not p.data.has("bare"):
				cloth += int(v.rig.measure(p).n)
		return [["sailcloth", cloth]] if cloth > 0 else []

	func _bare_masts() -> bool:
		return v.parts.any(func(p: Build.Piece) -> bool: return p.item == "mast") and (v.rig.spars.is_empty() or v.rig.spars.any(func(p: Build.Piece) -> bool: return not p.data.has("sail") and not p.data.has("bare")))

	## Чего так и не нашлось: вещь -> сколько.
	func lacks() -> Dictionary:
		var out := {}
		for t in things:
			if t.w == "gone":
				for r: Dictionary in t.recs:
					out[r.i] = int(out.get(r.i, 0)) + 1
		var g := Lading.Guns.new()
		g.v = v
		var free := g.spots().size()
		if free > 0:
			out["cannon"] = maxi(int(out.get("cannon", 0)), free)
		var near := s.depot != Vector3.INF and s.depot.distance_to(v.global_position) < 90.0
		var want := needs()
		for id: String in want:
			var have := Hold.count(v, id) + (s.count(id) if near else 0)
			if have < int(want[id]) and not (id == "plank" and have > 5):
				out[id] = int(want[id]) - have
		for id: String in ["helm", "rudder"]:
			if not v.parts.any(func(p: Build.Piece) -> bool: return p.item == id) and v._len > 6.5:
				out[id] = 1
		if not v.parts.any(func(p: Build.Piece) -> bool: return p.item.begins_with("anchor")):
			out["anchor_stone"] = 1
		return out

	func _hatch() -> Vector3:
		for p in v.parts:
			if p.item == "ladder" or p.data.get("form", "") == "grate":
				return Mate.on_deck(v, p.xf.origin + Vector3(0.9, 0, 0.6))
		return Mate.on_deck(v, Vector3(0.7, 0, 0))

	# --- место на берегу

	## Ровное сухое место у лагеря, а без лагеря - у схода на берег.
	func _plot() -> void:
		var from := shore_at()
		var home: Vector3 = s.camp.at if s.camp.has("at") else s.depot
		if home == Vector3.INF or G.flat(home).distance_to(G.flat(from)) > 60.0:
			home = from
		var out := (from - v.global_position) * Vector3(1, 0, 1)
		out = out.normalized() if out.length() > 0.5 else Vector3.RIGHT
		var best := INF
		for r: float in [9.0, 14.0, 20.0, 27.0]:
			for i in 10:
				var c := home + out.rotated(Vector3.UP, i * TAU / 10.0) * r
				var yaw := atan2(-out.x, -out.z) + PI
				var b := Basis(Vector3.UP, yaw)
				var lo := INF
				var hi := -INF
				var bad := 0.0
				for x: float in [-7.0, -3.5, 0.0, 3.5, 7.0]:
					for z: float in [0.0, 4.0, 8.0, 12.0]:
						var p := c + b * Vector3(x, 0, z)
						p.y = G.world.top(p.x, p.z)
						lo = minf(lo, p.y)
						hi = maxf(hi, p.y)
						bad += 6.0 if G.world.water_level(p.x, p.z) > -900.0 else 2.0 if _blocked(p) else 0.0
				var cost := bad + maxf(0.0, hi - lo - 0.4) * 5.0 + c.distance_to(from) * 0.15
				if s.camp.has("at"):
					cost += 12.0 if G.flat(c + b * Vector3(0, 0, 6.0)).distance_to(G.flat(s.camp.at)) < 9.0 else 0.0
				if cost < best:
					best = cost
					yard = {"at": c, "yaw": yaw, "x": -Refit.WIDE, "z": 0.0, "deep": 0.0, "k": ""}
		(yard.at as Vector3).y = G.world.top(yard.at.x, yard.at.z)

	func _blocked(p: Vector3) -> bool:
		if not G.terrain.loaded(p):
			return false
		var h := G.ray(p + Vector3(0, 2.4, 0), p + Vector3(0, 0.25, 0), G.LAYER_TREE | G.LAYER_BUILD)
		return not h.is_empty()

	func spot(x: float, z: float) -> Vector3:
		var p: Vector3 = yard.at + Basis(Vector3.UP, yard.yaw) * Vector3(x, 0, z)
		p.y = G.world.top(p.x, p.z)
		return p

	## Разметить ряды: каждому роду вещей свой, порох - в стороне от остального и от огня.
	func _lay(list: Array) -> void:
		if list.is_empty():
			return
		if yard.is_empty() or not any(["shore", "land"]) or (yard.at as Vector3).distance_to(v.global_position) > 110.0:
			_plot()
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Refit.ROWS.find(a.k) * 1000 + int(a.id) < Refit.ROWS.find(b.k) * 1000 + int(b.id) if a.k != b.k else a.size.x > b.size.x)
		var keg := 0
		for t: Dictionary in list:
			if t.k == "powder":
				t.cell = _dry(keg)
				t.face = yard.yaw
				keg += 1
				continue
			var size: Vector3 = t.size
			if yard.k != t.k and yard.x > -Refit.WIDE:
				_row()
			yard.k = t.k
			var w := minf(size.x + 0.45, Refit.WIDE * 2.0)
			for i in 40:
				if yard.x + w > Refit.WIDE + 0.01:
					_row()
				if not _blocked(spot(yard.x + w * 0.5, yard.z + size.z * 0.5)):
					break
				yard.x += 0.8
			t.cell = spot(yard.x + w * 0.5, yard.z + size.z * 0.5)
			t.face = yard.yaw
			yard.x += w
			yard.deep = maxf(yard.deep, size.z)

	func _row() -> void:
		yard.x = -Refit.WIDE
		yard.z += float(yard.deep) + 0.85
		yard.deep = 0.0

	func _dry(i: int) -> Vector3:
		if not yard.has("mag"):
			var best := -INF
			for q: Vector2 in [Vector2(Refit.WIDE + 8.0, 4.0), Vector2(-Refit.WIDE - 8.0, 4.0), Vector2(0, 24.0), Vector2(Refit.WIDE + 8.0, 12.0)]:
				var p := spot(q.x, q.y)
				var d := 40.0 if not s.camp.has("at") else minf(40.0, G.flat(p).distance_to(G.flat(s.camp.at)))
				d -= 30.0 if G.world.water_level(p.x, p.z) > -900.0 else 12.0 if _blocked(p) else 0.0
				if d > best:
					best = d
					yard.mag = [q.x, q.y]
		return spot(float(yard.mag[0]) + (i % 3 - 1) * 0.95, float(yard.mag[1]) + (i / 3) * 0.95)

	# --- снять, положить, вернуть

	## Снять вещь с судна. false - её там уже нет.
	func take(t: Dictionary) -> bool:
		if t.has("item"):
			var b: Variant = t.item
			t.erase("item")
			if not is_instance_valid(b) or (b as Node).is_queued_for_deletion():
				t.w = "gone"
				return false
			t.recs = [{"i": t.st.id, "xf": v.global_transform.affine_inverse() * (b as LooseItem).global_transform, "size": t.size, "d": {}, "lies": true}]
			(b as Node).queue_free()
			t.w = "hand"
			return true
		for p: Build.Piece in t.get("ps", []):
			if not p in v.parts:
				continue
			if p.item == "cannon":
				_arm(p.xf, false)
			if p.data.has("st") and Stock.has(p.data.st.id):
				Stock.lighten(p)
			t.recs.append({"i": p.item, "xf": p.xf, "size": p.size, "d": p.data})
			p.data = p.data.duplicate()
			p.data.erase("items")  # то, что внутри, уезжает вместе с вещью
			v._free_part(p)
		t.erase("ps")
		t.w = "hand" if not t.recs.is_empty() else "gone"
		return t.w == "hand"

	## Поставить на прежнее место.
	func put(t: Dictionary) -> void:
		t.w = "done"
		n += 1
		# Вернулись блок, гак или рея - теперь, может, поднимут и то, что не осилили.
		for o in things:
			if o.get("how", "") == "stay" and o.w == "shore":
				o.how = ""
				o.erase("no")
				_can.clear()
		if t.k == "stock":
			var rest := Hold.stow(v, t.st.id, int(t.st.n))
			if rest > 0:
				s.add(t.st.id, rest)
			return
		for r: Dictionary in t.recs:
			if r.get("lies", false):
				G.loose.spawn(t.st, v.global_transform * (r.xf as Transform3D), v.linear_velocity)
				continue
			(r.d as Dictionary).erase("refit")
			v._shape(v._join(r.i, r.xf, r.size, r.d))
			if r.i == "cannon":
				_arm(r.xf, true)
		G.snd.at("place_wood2", v.global_transform * (t.on as Vector3), -5.0)

	func _arm(xf: Transform3D, on: bool) -> void:
		var g := Lading.Guns.new()
		g.v = v
		var port := g._port_at(xf)
		if port == null:
			return
		if on:
			port.data.armed = true
		else:
			port.data.erase("armed")

	## Положить на землю: мебель стоит, остальное увязано.
	func down(t: Dictionary, at: Vector3, yaw: float, w := "shore") -> void:
		var up := Vector3(0, 0.02, 0)
		var b := Basis(Vector3.UP, yaw)
		var mark := [id, int(t.id)]
		var pid := -1
		if t.recs.size() == 1 and Refit.stands(t.recs[0]):
			var r: Dictionary = t.recs[0]
			var d: Dictionary = r.d.duplicate()
			d.refit = mark
			pid = G.build.add(r.i, Transform3D(b, at + up + Vector3(0, float(r.size.y) * 0.5, 0)), r.size, d, true)
		else:
			var many := int(t.st.get("n", 1)) > 1 or Cargo.is_cargo(t.st.id)
			pid = G.build.add("lashed", Transform3D(b, at + up + Vector3(0, float(t.size.y) * 0.5, 0)), t.size, {"st": t.st, "ropes": 0 if many else 1, "refit": mark}, true)
		_found[int(t.id)] = G.build.parts.get(pid)
		t.w = w
		t.at = at
		t.yaw = yaw
		if w == "shore" and mode == "out":
			n += 1
		if t.k == "powder":
			_pyre = 0.0
		G.snd.at("place_wood", at, -6.0)

	func piece(t: Dictionary) -> Build.Piece:
		var p: Build.Piece = _found.get(int(t.id))
		if p != null and G.build.parts.get(p.id) == p and p.data.has("refit"):
			return p
		if _look != Engine.get_process_frames():
			_look = Engine.get_process_frames()
			_found.clear()
			for q: Build.Piece in G.build.parts.values():
				if q.data.has("refit") and int(q.data.refit[0]) == id:
					_found[int(q.data.refit[1])] = q
		return _found.get(int(t.id))

	## Поднять с земли. false - вещь пропала.
	func up(t: Dictionary) -> bool:
		if t.has("item"):
			var b: Variant = t.item
			t.erase("item")
			if not is_instance_valid(b) or (b as Node).is_queued_for_deletion():
				t.w = "gone"
				return false
			(b as Node).queue_free()
			t.w = "hand"
			return true
		if t.get("stock", false):
			t.erase("stock")
			t.w = "hand"
			return true
		var p := piece(t)
		if p == null:
			return _fallen(t)
		if p.item == "lashed" and p.data.has("st"):
			t.st = p.data.st
			if t.recs.size() == 1 and t.recs[0].d.has("st"):
				t.recs[0].d.st = t.st
		elif t.recs.size() == 1:
			t.recs[0].d = p.data.duplicate()
		p.data = {}
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false
		_found.erase(int(t.id))
		t.w = "hand"
		if t.k == "powder":
			_pyre = 0.0
		return true

	## Вещь не на своём месте: опрокинулась и лежит рядом - поднимают с земли. false - и рядом нет, пропала.
	func _fallen(t: Dictionary) -> bool:
		var one: Dictionary = t.recs[0] if t.recs.size() == 1 else {}
		var best: LooseItem = null
		var near := 7.0
		for n: Node in G.loose.get_children():
			var b := n as LooseItem
			if b == null or b.is_queued_for_deletion() or b.st.is_empty() or b.st.id != t.st.id and b.st.id != one.get("i", ""):
				continue
			var d := b.global_position.distance_to(t.at)
			if d < near:
				near = d
				best = b
		if best == null:
			t.w = "gone"
			return false
		if best.st.id == t.st.id:
			t.st = best.st
			if (one.get("d", {}) as Dictionary).has("st"):
				one.d.st = t.st
		best.queue_free()
		t.w = "hand"
		return true

	# --- кто и чем

	## Свои рядом, кто может взяться. wide - считая и занятых здесь.
	func crew(wide := false) -> Array[Person]:
		var list: Array[Person] = []
		for c: Squad in [G.folk.fleet.of(v), G.folk.squad, s]:
			if c == null:
				continue
			for m: Dictionary in c.mates:
				var q := c.person(m)
				if q == null or q in list or q.dead or m.has("held") or m.get("out", false) or m.get("away", false) or m.has("bound"):
					continue
				var b := q.brain as Mate
				if b == null or b.leave or b.haul != null and not (wide and b.haul is Porter) or not wide and (q.state == "sleep" or b.trip != null):
					continue
				if q.global_position.distance_to(v.global_position) < v._len * 0.5 + 60.0:
					list.append(q)
		return list

	func hands() -> int:
		return s.mates.size() if _far > 0.0 else crew(true).size()

	## Одному, на руках вчетвером, краном или никак.
	func how(t: Dictionary) -> String:
		if t.how != "":
			return t.how
		var kg := float(t.kg)
		var many := hands()
		var size: Vector3 = t.size
		if kg <= Refit.HAND and size.x < 3.2:
			t.how = "hand"
		elif t.k == "spar":
			t.how = "team" if many >= 2 else "stay"
		elif kg <= Refit.TEAM and many >= 2 and not gate.is_empty() and not gate.steep:
			t.how = "team"
		elif many >= 3 and _fits(t) == "":
			t.how = "lift"
		elif kg <= Refit.TEAM * 1.5 and many >= 2:
			t.how = "team"  # снасти для подъёма нет: на руках и на канате
		else:
			t.how = "stay"
			t.no = Lang.t("мало рук") if many < 3 else _fits(t)
		return t.how

	## Пройдёт ли краном: одинаковые считают раз.
	func _fits(t: Dictionary) -> String:
		var key := "%d %d %s" % [_deck(t), roundi(float(t.kg) / 40.0), (t.size as Vector3).snappedf(0.05)]
		if not _can.has(key):
			_can[key] = Lading.can(v, _deck(t), float(t.kg), t.size)
		return _can[key]

	func _deck(t: Dictionary) -> int:
		var y: float = (t.recs[0].xf as Transform3D).origin.y if not t.recs.is_empty() else float(t.on.y) + 0.3
		return Lading.Guns.level(v, y)

	## Дошла ли до неё очередь. Снимают сперва тяжёлое, пока есть реи, потом канаты и реи, ставят наоборот.
	func ready(t: Dictionary) -> bool:
		if mode == "out":
			return t.w == "ship" and not (t.k in ["rope", "spar"] and _held.heavy) and not (t.k == "spar" and _held.rope)
		if t.w != "shore":
			return false
		if t.k == "rope":
			return not _held.spar
		return t.k == "spar" or float(t.kg) <= Refit.HAND or not _held.spar and not _held.rope

	func _gates() -> void:
		var where: Array = ["ship", "hand"] if mode == "out" else ["shore", "land", "hand", "boat"]
		_held = {"heavy": false, "rope": false, "spar": false}
		for t in things:
			if t.w in where and t.how != "stay":
				if t.k in ["rope", "spar"]:
					_held[t.k] = true
				elif mode == "out" and how(t) == "lift":
					_held.heavy = true

	func rest() -> bool:
		var h := G.sky.hour()
		return stop or h > 21.5 or h < 5.6 or s.alert != "" or v.linear_velocity.length() > 1.5

	## Что с вещью делать дальше: {from, to, get, put, side} или пусто.
	func leg(t: Dictionary) -> Dictionary:
		var row := {"p": t.get("cell", t.at)}
		var here := {"p": t.at}
		var deck := {"deck": -1, "p": t.on}
		if mode == "out":
			match str(t.w):
				"ship":
					if rest() or not ready(t) or how(t) == "stay":
						return {}
					if skiff == null and gate.is_empty():
						return {}
					if skiff:
						return {"from": deck, "to": skiff.rail(), "get": take.bind(t), "put": _hoist.bind(t, false), "side": "deck"} if skiff.fits(t) else {}
					return {"from": deck, "to": row, "get": take.bind(t), "put": func() -> void: down(t, row.p, t.get("face", 0.0)), "side": ""}
				"land":
					return {"from": here, "to": row, "get": up.bind(t), "put": func() -> void: down(t, row.p, t.get("face", 0.0)), "side": ""}
				"boat":
					return {"from": skiff.beside(), "to": row, "get": skiff.take.bind(t), "put": func() -> void: down(t, row.p, t.get("face", 0.0)), "side": "land"} if skiff and skiff._step == "land" else {}
			return {}
		if mode != "in":
			return {}
		match str(t.w):
			"shore":
				if rest() or not ready(t) or how(t) == "stay":
					return {}
				if skiff:
					return {"from": here, "to": skiff.beside(), "get": up.bind(t), "put": skiff.load_up.bind(t), "side": "land"} if skiff._step == "land" and skiff.fits(t) else {}
				if gate.is_empty():
					return {}
				if t.how == "lift":
					return {"from": here, "to": land, "get": up.bind(t), "put": func() -> void: down(t, land.p, v.global_rotation.y, "land"), "side": ""} if not any(["land"]) and not things.any(func(o: Dictionary) -> bool: return o.w == "hand" and o.how == "lift") else {}
				return {"from": here, "to": deck, "get": up.bind(t), "put": put.bind(t), "side": ""}
			"boat":
				if skiff and skiff._step == "side" and how(t) != "lift":
					return {"from": skiff.rail(), "to": deck, "get": skiff.lift_off.bind(t), "put": put.bind(t), "side": "deck"}
		return {}

	## Из рук на талях в шлюпку.
	func _hoist(t: Dictionary, _back: bool) -> void:
		if skiff == null:
			down(t, t.cell, t.get("face", 0.0))
			return
		skiff.load_up(t, true)

	## Следующее дело для этого человека: шаги, пусто - свободен.
	func next(w: Porter) -> Array:
		if w.post == "guard":
			return _watch(w)
		if w.post == "row" and skiff:
			var r := _oar(w)
			if not r.is_empty():
				return r
		if mode == "":
			return []
		var side := "deck" if w.at.has("deck") else "land"
		for g in _teams:
			if not g.go and g.men.size() < int(g.need) and (g.side == "" or g.side == side):
				return _join(g, w)
		if _call_up and w.post == "":
			return []
		var best := {}
		var bl := {}
		var bd := INF
		for t in things:
			if not t.w in ["ship", "shore", "land", "boat"] or t.w == "shore" and mode == "out" or t.has("team"):
				continue
			var l := leg(t)
			if l.is_empty() or skiff and l.side != side or t.how == "lift" and t.w == "ship":
				continue
			var d := w.place(l.from).distance_to(w.q.global_position) + (0.0 if t.how == "hand" else 6.0)
			if d < bd:
				bd = d
				best = t
				bl = l
		if best.is_empty():
			return []
		if best.how == "hand":
			var due: bool = skiff != null and best.w != "boat"
			if due:
				skiff.due += float(best.kg)
			best.team = w
			var grab := func() -> void:
				if (bl.get as Callable).call():
					w.bear(best)
					return
				best.erase("team")
				w.acts.clear()
				if due and skiff:
					skiff.due -= float(best.kg)
			var lay := func() -> void:
				w.bear({})
				best.erase("team")
				(bl.put as Callable).call()
			return [{"to": bl.from, "t": 1.2, "do": "lift", "fn": grab}, {"to": bl.to, "t": 0.9, "do": "drop", "fn": lay}]
		if skiff and best.w != "boat":
			skiff.due += float(best.kg)
		var heavy: bool = best.k == "gun" or float(best.kg) > Refit.TEAM * 1.5
		var g := {"t": best, "l": bl, "side": bl.side if skiff else "", "men": [], "need": mini(clampi(ceili(float(best.kg) / 42.0), 2, 6), maxi(2, men.filter(func(o: Porter) -> bool: return o.post != "guard" and (skiff == null or o.at.has("deck") == w.at.has("deck"))).size())), "go": false, "wait": 0.0, "at": bl.from, "way": [], "node": null, "roll": heavy, "over": false}
		best.team = g
		_teams.append(g)
		return _join(g, w)

	# --- вчетвером

	func _join(g: Dictionary, w: Porter) -> Array:
		var i: int = g.men.size()
		g.men.append(w)
		return [{"team": g, "i": i, "to": g.at, "t": 0.0, "do": "", "fn": Callable()}]

	## Где у ноши место i-го, в осях хода.
	static func beside(g: Dictionary, i: int) -> Vector3:
		var s: Vector3 = g.t.size
		if s.x > 2.4:
			return Vector3(0.22 if i % 2 else -0.22, 0, (-0.36 + 0.72 * (i / maxf(1.0, g.men.size() - 1.0))) * minf(s.x, 7.0))
		return Vector3((s.x * 0.5 + 0.28) * (1.0 if i % 2 else -1.0), 0, -0.3 + 0.75 * (i / 2))

	func _haul(dt: float) -> void:
		for g in _teams.duplicate():
			g.men = g.men.filter(func(w: Porter) -> bool: return is_instance_valid(w.q) and not w.gone)
			if g.men.is_empty():
				_teams.erase(g)
				g.t.erase("team")
				if is_instance_valid(g.node):
					g.node.queue_free()
				if g.t.w == "hand":
					_strand(g.t, g.at)
				elif skiff and not g.go and g.t.w != "boat":
					skiff.due = maxf(0.0, skiff.due - float(g.t.kg))
				continue
			if not g.go:
				g.wait += dt
				var here: int = g.men.filter(func(w: Porter) -> bool: return w.there).size()
				if here < g.men.size() and g.wait < 25.0 or g.men.size() < int(g.need) and g.wait < 8.0 or here < 1:
					continue
				g.go = true
				if not (g.l.get as Callable).call():
					if skiff:
						skiff.due = maxf(0.0, skiff.due - float(g.t.kg))
					g.over = true
					_teams.erase(g)
					g.t.erase("team")
					continue
				g.node = Node3D.new()
				g.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				G.folk.add_child(g.node)
				_model(g.t, g.node)
				g.way = path(g.at, g.l.to)
				g.yaw = 0.0
				continue
			var was := world(g.at)
			g.at = tread(g.at, g.way, (0.72 if g.roll else 0.95) * clampf(g.men.size() * 45.0 / float(g.t.kg) + 0.4, 0.55, 1.0), dt)
			var p := world(g.at)
			var d := (p - was) * Vector3(1, 0, 1)
			if d.length() > 0.001:
				g.yaw = lerp_angle(g.yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 4.0))
			var turn := PI * 0.5 if g.t.size.x > 2.4 else 0.0
			g.node.global_transform = Transform3D(Basis(Vector3.UP, g.yaw + turn), p + Vector3(0, 1.42 if g.t.size.x > 2.4 else (0.04 if g.roll else 0.42) + g.t.size.y * 0.5, 0))
			if g.way.is_empty():
				g.over = true
				_teams.erase(g)
				g.t.erase("team")
				g.node.queue_free()
				(g.l.put as Callable).call()

	func _model(t: Dictionary, to: Node3D) -> void:
		var m := G.item_model(t.st, to)
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if m.mesh:
			var a := m.mesh.get_aabb()
			m.position = -(a.position + a.size * 0.5) * m.scale
		if t.st.has("sail"):
			Refit.furl(t.st, to)

	## Несли и бросили: вещь остаётся там, где её оставили, а с палубы возвращается на место.
	func _strand(t: Dictionary, at: Dictionary) -> void:
		if not at.has("deck"):
			down(t, at.p, 0.0)
		elif mode == "out":
			_undo(t)
		else:
			put(t)

	## Носильщика отозвали или его не стало: ноша остаётся там, где он был, а за чем только шёл - снова ничьё.
	func let_go(w: Porter) -> void:
		for t in things:
			if typeof(t.get("team")) != TYPE_OBJECT or t.team != w:
				continue
			t.erase("team")
			if t.w == "hand" and is_instance_valid(v):
				_strand(t, w.at)
			elif skiff and t.w != "boat":
				skiff.due = maxf(0.0, skiff.due - float(t.kg))

	## Что взяли из запаса команды, но так и не понесли, возвращается в запас.
	func refund() -> void:
		for t in things:
			if t.get("stock", false) and t.w == "shore" and s != null:
				t.erase("stock")
				t.w = "done"
				s.add(t.st.id, int(t.st.get("n", 1)))

	# --- дорога

	func world(p: Dictionary) -> Vector3:
		if p.has("boat"):
			return (p.boat as Node3D).global_transform * (p.p as Vector3) if is_instance_valid(p.boat) else v.global_position
		return v.global_transform * (p.p as Vector3) if p.has("deck") else p.p

	func path(a: Dictionary, b: Dictionary) -> Array:
		var deck := func(p: Vector3) -> Dictionary: return {"deck": -1, "p": p}
		if a.has("deck") and b.has("deck"):
			return Berth.way(v, a.p, b.p).map(deck)
		if not a.has("deck") and not b.has("deck") or gate.is_empty():
			return road(a.p, b.p) if not b.has("deck") and not a.has("deck") else [b]
		var rail: Vector3 = gate.rail
		if gate.steep:
			rail.x += float(gate.e) * 0.2
		var foot := {"deck": -1, "p": gate.foot, "climb": true}
		var top := {"deck": -1, "p": rail, "climb": true}
		var ground := {"p": v.global_transform * (gate.foot as Vector3)}
		if b.has("deck"):
			return road(a.p, ground.p, true) + [foot, top, deck.call(gate.deck)] + Berth.way(v, gate.deck, b.p).map(deck)
		return Berth.way(v, a.p, gate.deck).map(deck) + [top, foot] + road(ground.p, b.p, true)

	func road(a: Vector3, b: Vector3, dock := false) -> Array:
		if dock and _exit != Vector3.INF:
			var up_ := G.world.water_level(a.x, a.z) < -900.0
			return road(a, _exit) + [{"p": b}] if up_ else [{"p": _exit}] + road(_exit, b)
		var out := []
		if a.distance_to(b) > 7.0:
			for q: Array in Parcel.road(a, b).slice(1, -1):
				if int(q[3]) == 0:
					out.append({"p": Vector3(q[0], q[1], q[2])})
		out.append({"p": b})
		return out

	## Шаг по дороге: где человек или ноша окажутся через dt. Пройденное из way убирает.
	func tread(at: Dictionary, way: Array, pace: float, dt: float) -> Dictionary:
		if way.is_empty():
			return at
		var to: Dictionary = way[0]
		var a := world(at)
		var d := world(to) - a
		if not to.has("deck"):
			d.y = 0.0
		if to.get("climb", false):
			pace *= 0.45 if gate.get("steep", false) else 0.75
		if d.length() <= pace * dt + 0.01:
			way.pop_front()
			return {"deck": -1, "p": to.p} if to.has("deck") else {"p": Vector3(to.p.x, a.y if at.has("deck") else at.p.y, to.p.z), "g": at.get("g", 0)}
		var p := a + d.normalized() * pace * dt
		if to.has("deck"):
			return {"deck": -1, "p": v.global_transform.affine_inverse() * p}
		# Под ноги смотрят не каждый кадр.
		var now := Time.get_ticks_msec()
		var g := int(at.get("g", 0))
		var y: float = at.get("y", p.y)
		if now > g:
			g = now + 130
			var l := G.water.level(p)
			var wet := l > -900.0 and p.y < l - 0.4
			var h := G.ray(p + Vector3(0, 2.6 if wet else 1.3, 0), p - Vector3(0, 2.2, 0), G.LAYER_TERRAIN | G.LAYER_BUILD)  # из воды на причал вылезают и выше шага
			y = (h.position as Vector3).y if not h.is_empty() else G.world.top(p.x, p.z)
			if l > -900.0:
				y = maxf(y, l - Person.DRAFT)  # на глубине плывут, а не сходят на дно: оттуда человека выталкивало наверх, а потом возвращало
		p.y = move_toward(p.y, y, dt * 2.4)
		return {"p": p, "g": g, "y": y}

	# --- кран

	func _crane() -> void:
		if _lift != null:
			if not _lift.over:
				if _lift.hands.size() < _lift.need:
					for q in crew():
						if _lift.hands.size() < _lift.need:
							_lift.join(q)
			elif _lift.hands.is_empty():
				_lift = null
			return
		if mode == "":
			return
		var best := {}
		for t in things:
			if t.has("team"):
				continue
			if mode == "out" and t.w == "ship" and how(t) == "lift" and not rest() and ready(t) and not any(["land"]):
				if skiff and (skiff._step != "side" or not skiff.fits(t)) or skiff == null and gate.is_empty():
					continue
				if best.is_empty() or t.on.y > best.on.y:
					best = t
			elif mode == "in" and (t.w == "land" or t.w == "boat" and how(t) == "lift" and skiff and skiff._step == "side"):
				if best.is_empty():
					best = t
		var free := crew().size()
		var most := hands() - men.filter(func(w: Porter) -> bool: return w.post != "").size()
		_call_up = not best.is_empty() and most > 1 and free < mini(4, most)
		if not best.is_empty() and most < 2 and best.w != "land":
			best.how = "team" if float(best.kg) <= Refit.TEAM * 1.5 else "stay"
			best.no = Lang.t("мало рук")
		if best.is_empty() or free < 2:
			return
		var out := mode == "out"
		var side: Dictionary = {"boat": skiff, "p": Vector3(0, 0.35, 0)} if skiff else land
		var d := _deck(best)
		var o: Vector3 = (best.recs[0].xf as Transform3D).origin if not best.recs.is_empty() else (best.ps[0] as Build.Piece).xf.origin if best.has("ps") else best.on + Vector3(0, best.size.y * 0.5, 0)
		var xf: Transform3D = best.recs[0].xf if not best.recs.is_empty() else (best.ps[0] as Build.Piece).xf if best.has("ps") else Transform3D(Basis.IDENTITY, o)
		var l := Lading.Lift.new()
		l.v = v
		l.item = best.st.duplicate() if not Cargo.is_cargo(best.st.id) else best.st
		if best.k == "home":
			l.item.kg = best.kg
		var place := {"deck": d, "p": o}
		l.from = place if out else side
		l.to = side if out else place
		l.deck = d
		l.slot = {"xf": xf}
		l.done = _landed.bind(best, l)
		var was: String = best.w
		if not (take(best) if out else skiff.lift_off(best) if was == "boat" else up(best)):
			return
		if not l.plan():
			best.how = "team" if float(best.kg) <= Refit.TEAM * 1.5 else "stay"
			best.no = Lang.t("подъём не выходит")
			if out:
				_undo(best)
			elif was == "boat":
				skiff.load_up(best)
			else:
				down(best, best.cell, best.get("face", 0.0))
			return
		if skiff and out:
			skiff.due += float(best.kg)
		_lift = l
		G.folk.lading.lifts.append(l)

	func _landed(at: Transform3D, t: Dictionary, l: Lading.Lift) -> void:
		l.done = Callable()
		if l.end != "":
			# Сорвалось: вещь лежит там, где упала.
			for c: Node in G.loose.get_children():
				var b := c as LooseItem
				if b and is_same(b.st, l.item) or b and b.st.id == t.st.id and b.global_position.distance_to(at.origin) < 1.5:
					b.queue_free()
					break
			t.w = "hand"
			if Seaway.depth(at.origin) > 0.3 and mode == "out" or mode == "in":
				put(t)
				return
			down(t, at.origin, 0.0)
			return
		if mode == "in":
			put(t)
		elif skiff:
			skiff.load_up(t)
		else:
			down(t, Vector3(land.p), v.global_rotation.y, "land")

	func _undo(t: Dictionary) -> void:
		var lies: bool = t.recs[0].get("lies", false)
		put(t)
		n -= 1
		t.w = "ship"
		if lies:
			t.item = G.loose.get_child(-1)
		else:
			t.ps = v.parts.slice(v.parts.size() - t.recs.size())
		t.recs = []

	# --- шлюпка

	func _boat() -> void:
		if not land.is_empty() or s.vessel != v:
			return
		if skiff == null:
			var go := mode != "" and not rest() and left() > 0
			if not go and not (mode != "" and any(["boat"])):
				return
			if crew(true).size() < 2:
				return
			skiff = Barge.make(self)
			return
		var busy: bool = things.any(func(t: Dictionary) -> bool: return t.w == "hand" and t.how != "stay") or skiff.slings > 0
		var rows := men.filter(func(w: Porter) -> bool: return w.post == "row")
		var ride := men.filter(func(w: Porter) -> bool: return w.rides)
		var sat := ride.filter(func(w: Porter) -> bool: return w.seat >= 0).size()
		var more := left() > 0 and not rest()
		match skiff._step:
			"wait":
				if rows.size() > 0 and sat == ride.size() or skiff._t > 30.0 and sat > 0:
					skiff.shove("lower")
			"side":
				if busy or skiff._t < 2.0:
					return
				var can: bool = mode == "in" and not skiff.freight_.is_empty() or mode == "out" and more and things.any(func(t: Dictionary) -> bool: return t.w == "ship" and ready(t) and how(t) != "stay" and skiff.fits(t))
				if can and not men.any(func(w: Porter) -> bool: return w.seat < 0 and w.at.has("deck")) and not crew().any(aboard):
					# На палубе больше никого: гребцы поднимаются и носят сами.
					for w: Porter in rows:
						if w.seat >= 0:
							w.rise(skiff.rail())
				if can or sat < ride.size() and more:
					return
				if mode == "out" and (not skiff.freight_.is_empty() or men.any(func(w: Porter) -> bool: return w.post == "guard" and w.seat >= 0)):
					skiff.shove("row")
				elif skiff.freight_.is_empty():
					skiff.shove("row" if mode == "in" and more or _home_guard() else "raise")
			"land":
				if busy or skiff._t < 2.0 or sat < ride.size() or sat == 0 or _home_guard() and skiff._t < 60.0:
					return
				if mode == "out" and skiff.freight_.is_empty() or mode != "out":
					skiff.shove("home")

	## Дело гребца: сесть, а на берегу, когда носить нечего, - вернуться в шлюпку.
	func _oar(w: Porter) -> Array:
		var at: String = skiff._step
		if at in ["wait"]:
			return [{"to": skiff.rail(), "t": 0.3, "do": "", "fn": func() -> void: w.sit()}]
		if at == "land":
			for t in things:
				if t.has("team") and typeof(t.team) == TYPE_DICTIONARY and not t.team.go and t.team.men.size() < int(t.team.need):
					return []
				if t.w == ("boat" if mode == "out" else "shore") and not t.has("team") and not leg(t).is_empty():
					return []
			return [{"to": skiff.beside(), "t": 0.3, "do": "", "fn": func() -> void: w.sit()}]
		if at == "side" and w.at.has("deck") and w.rides and not things.any(func(t: Dictionary) -> bool: return not t.has("team") and not leg(t).is_empty()):
			return [{"to": skiff.rail(), "t": 0.3, "do": "", "fn": func() -> void: w.sit()}]
		return []

	# --- караул

	func on_watch() -> int:
		if _far > 0.0:
			return mini(2, s.mates.size() / 2)
		return men.filter(func(w: Porter) -> bool: return w.post == "guard" and not w.at.has("deck") and w.duty).size()

	## Вернулись ли с берега все часовые, когда стеречь больше нечего.
	func _home_guard() -> bool:
		return not any(["shore", "land", "hand"]) and men.any(func(w: Porter) -> bool: return w.post == "guard" and w.seat < 0 and not w.at.has("deck"))

	func _guards() -> void:
		var here := men.filter(func(w: Porter) -> bool: return w.post == "guard")
		var need := mode == "out" or any(["shore", "land"])
		if not need:
			_fresh = false
			for w: Porter in here:
				if skiff == null or w.at.has("deck"):
					w.post = ""
			return
		var all := crew(true).size()
		var want := 1 if all < 4 else 2 if all < 9 else 4
		if here.size() >= want:
			_fresh = false  # все уже на местах: следующий сменщик дойдёт ногами
			return
		if gate.is_empty() and not _fresh and (skiff == null or skiff._step not in ["wait", "land"]):
			return
		for q in crew():
			var ashore := not aboard(q)
			if gate.is_empty() and not _fresh and (skiff._step == "wait") == ashore:
				continue
			var w := _hire(q, "guard")
			w.turn = here.size()
			if _fresh:
				w.at = {"p": spot(-Refit.WIDE if w.turn % 2 else Refit.WIDE, -1.0)}
				w._moved = true
			elif skiff and not ashore:
				w.rides = true
			here.append(w)
			if here.size() >= want:
				break
		_fresh = false

	## Двое ходят вокруг вещей, пара сменщиков отдыхает рядом. Меняются каждые четыре часа.
	func _watch(w: Porter) -> Array:
		if skiff and w.rides and w.seat < 0 and w.at.has("deck"):
			return [{"to": skiff.rail(), "t": 0.3, "do": "", "fn": func() -> void: w.sit()}] if skiff._step == "wait" else []
		if skiff and skiff._step == "land" and _home_guard():
			w.rides = true
			return [{"to": skiff.beside(), "t": 0.3, "do": "", "fn": func() -> void: w.sit()}]
		w.rides = false
		if yard.is_empty():
			return []
		var many: int = men.filter(func(o: Porter) -> bool: return o.post == "guard").size()
		w.duty = many < 3 or (int(G.sky.time * 6.0) + w.turn / 2) % 2 == 0
		var far := float(yard.z) + float(yard.deep) + 1.6
		if w.duty:
			w.lap += 1
			var c: Vector2 = [Vector2(-Refit.WIDE - 1.2, -1.4), Vector2(Refit.WIDE + 1.2, -1.4), Vector2(Refit.WIDE + 1.2, far), Vector2(-Refit.WIDE - 1.2, far)][(w.turn * 2 + w.lap) % 4]
			var to := spot(c.x, c.y)
			return [{"to": {"p": to}, "t": randf_range(9.0, 18.0), "do": "wait", "torch": true, "face": to + (to - spot(0, far * 0.5)), "fn": Callable()}]
		var m: Dictionary = (w.q.brain as Mate).m
		if G.sky.time - float(m.fed) > Squad.MEAL and _feed(w):
			return [{"to": {"p": w.at.p}, "t": 10.0, "do": "", "state": "sit", "fn": Callable()}]
		var bed := spot((-1.0 if w.turn % 2 else 1.0) * 1.4, -3.4)
		return [{"to": {"p": bed}, "t": 8.0, "do": "", "state": "sleep" if G.sky.is_night() else "sit", "face": spot(0, 0), "fn": Callable()}]

	func _feed(w: Porter) -> bool:
		var m: Dictionary = (w.q.brain as Mate).m
		for food in Squad.EAT:
			if s.count(food) > 0 or Hold.count(v, food) > 0:
				if s.count(food) > 0:
					s.store[food] = s.count(food) - 1
				else:
					Hold.take(v, food)
				m.fed = G.sky.time
				w.q.dine(10.0, food)
				return true
		return false

	# --- ход дела

	func _hire(q: Person, post := "") -> Porter:
		var w := Porter.new()
		w.j = self
		w.q = q
		w.post = post
		w.start()
		men.append(w)
		return w

	func step(dt: float) -> void:
		if not wake.is_empty():
			_revive(dt)
			return
		if not is_instance_valid(v) or v.lost or v.sunk:
			over = true
			return
		for w in men.duplicate():
			if w.gone or not is_instance_valid(w.q) or w.q.dead:
				w.free_him()
				men.erase(w)
		var p := G.player.global_position
		var away := minf(p.distance_to(v.global_position), INF if yard.is_empty() else p.distance_to(yard.at)) > Refit.NEAR or G.folk.seas.long
		if away or G.sky.speed > 4.0:
			_by_clock(dt * maxf(1.0, G.sky.speed))
			return
		if _far > 0.0:
			_far = 0.0
			_fresh = true  # пока никто не видел, часовые уже у вещей
			_reach()
		_haul(dt)
		_t -= dt
		if _t > 0.0:
			return
		_t = 0.4
		if not gate.is_empty() and not _dock.is_empty():
			_dock.at = v.global_position  # на швартовых судно понемногу ходит, сходни ходят с ним
		_gates()
		_canopy()
		if not gate.is_empty() and mode != "" and (_plank == null or not is_instance_valid(_plank)) and not men.is_empty():
			var l := Lading.Lift.new()
			l.v = v
			l.gate = gate
			_plank = l._gangway()
		_boat()
		_guards()
		_crane()
		if mode != "":
			_call()
			_check()
		elif men.all(func(w: Porter) -> bool: return w.post == "guard" and not w.at.has("deck")) and is_instance_valid(_plank):
			_plank.queue_free()
			_plank = null
		if mode == "" and not any(["shore", "land", "hand", "boat"]) and men.is_empty() and skiff == null:
			over = true

	## Набрать людей: сперва кран и гребцы, остальные носят.
	func _call() -> void:
		if skiff and skiff._step == "wait":
			var rows := men.filter(func(w: Porter) -> bool: return w.post == "row").size()
			var most := clampi(crew(true).size() / 2, 1, 4)
			for q in crew():
				if rows >= most:
					break
				if aboard(q):
					var w := _hire(q, "row")
					w.rides = true
					rows += 1
		if rest() and not any(["land", "boat", "hand"]):
			return
		var lift := _lift != null and not _lift.over and _lift.hands.size() < mini(_lift.need, 4)
		var hands := men.filter(func(w: Porter) -> bool: return w.post == "").size()
		if lift or _call_up or hands >= Refit.MEN:
			return
		var work := 0
		for t in things:
			if t.w in ["ship", "shore", "land", "boat"] and not (t.w == "shore" and (mode == "out" or not ready(t))) and not (t.w == "ship" and not ready(t)) and not t.has("team") and how(t) != "stay" and not (t.how == "lift" and t.w == "ship"):
				work += 1 if t.how == "hand" else 3
		for q in crew():
			if hands >= mini(Refit.MEN, work + 1) or work == 0:
				break
			if skiff and not aboard(q) and not s.ashore:
				continue
			_hire(q)
			hands += 1

	## Всё ли сделано.
	func _check() -> void:
		if _lift != null or not _teams.is_empty() or things.any(func(t: Dictionary) -> bool: return t.w in ["hand", "boat", "land"]):
			return
		if skiff and not (skiff._step == "side" or skiff._step == "raise"):
			return
		if left() > 0 and not stop:
			return
		var done := mode
		var late := stop and left() > 0
		refund()
		mode = ""
		stop = false
		if skiff:
			skiff.shove("raise")
		if late:
			G.say(Lang.t("Работу остановили. На берегу под караулом: %d") % things.filter(func(t: Dictionary) -> bool: return t.w == "shore").size() if any(["shore"]) else Lang.t("Работу остановили"), "ok")
			things.assign(things.filter(func(t: Dictionary) -> bool: return t.w == "shore"))
			return
		var stay := {}
		var why := ""
		for t in things:
			if t.get("how", "") == "stay" and t.w in ["ship", "shore"]:
				stay[t.st.id] = int(stay.get(t.st.id, 0)) + 1
				why = t.get("no", "")
		var tail := "" if stay.is_empty() else Lang.t(". Не осилили: %s (%s)") % [Refit.names(stay), why]
		if done == "out":
			G.say(Lang.t("Судно разгружено до корпуса, всё на берегу под караулом") + tail, "ok")
			things.assign(things.filter(func(t: Dictionary) -> bool: return t.w == "shore"))
			return
		if stones >= 0.0 and not any(["shore"]) and _keel().has("ballast"):
			_keel().ballast = minf(stones, float(_keel().ballast))
			v._load_dirty = true
			stones = -1.0
		var no := lacks()
		if _bare_masts():
			s.task = "rig"
		G.say(Lang.t("Судно снаряжено") + tail + ("" if no.is_empty() else Lang.t(". Не хватает: %s") % Refit.names(no)), "ok" if no.is_empty() else "")
		things.assign(things.filter(func(t: Dictionary) -> bool: return t.w == "shore"))

	## Уходят без вещей: что в руках - по местам, остальное ждёт на берегу.
	func drop_all() -> void:
		_fold()
		refund()
		mode = ""
		stop = false
		things.assign(things.filter(func(t: Dictionary) -> bool: return t.w in ["shore", "land"]))

	## Людей отпустить, ношу довести до места.
	func _fold() -> void:
		for g in _teams:
			g.t.erase("team")
			if is_instance_valid(g.node):
				g.node.queue_free()
		_teams.clear()
		if _lift != null and not _lift.over:
			_lift.done = Callable()
			_lift._finish("")
		_lift = null
		for t in things:
			t.erase("team")
			if t.w in ["hand", "boat"]:
				if mode == "in":
					put(t)
				else:
					down(t, t.cell, t.get("face", 0.0))
			elif t.w == "land":
				if up(t):
					if mode == "in":
						put(t)
					else:
						down(t, t.cell, t.get("face", 0.0))
		if skiff:
			skiff.fade()
			skiff = null
		for w in men.duplicate():
			w.free_him()
		men.clear()
		if is_instance_valid(_plank):
			_plank.queue_free()
		_plank = null

	## Игрок далеко или спит: дело идёт теми же руками, но по часам.
	func _by_clock(dt: float) -> void:
		if _far == 0.0:
			_fold()
		_far += dt * float(maxi(1, s.mates.size() - 2))
		if mode == "":
			return
		var h := G.sky.hour()
		if stop or h > 21.5 or h < 5.6:
			if stop:
				_check()
			return
		var on: Dictionary = {}
		for t in things:
			if ready(t) and how(t) != "stay":
				on = t
				break
		_gates()
		if on.is_empty():
			_check()
			return
		var cost := 35.0 if on.how == "hand" else 160.0 if on.how == "team" else 320.0
		if _far < cost * (1.0 if land.has("p") else 1.6):
			return
		_far = 0.01
		if mode == "out":
			if take(on):
				down(on, on.cell, on.get("face", 0.0))
		elif up(on):
			put(on)

	func close() -> void:
		if is_instance_valid(v):
			_fold()
		else:
			for w in men.duplicate():
				w.free_him()
			men.clear()
		if is_instance_valid(_tent):
			_tent.queue_free()

	# --- навес над порохом

	func _canopy() -> void:
		if _pyre < 0.0 or not yard.has("mag"):
			return
		_pyre = -1.0
		if is_instance_valid(_tent):
			_tent.queue_free()
		_tent = null
		var k := things.filter(func(t: Dictionary) -> bool: return t.k == "powder" and t.w == "shore").size()
		if k == 0:
			return
		var deep := ((k - 1) / 3) * 0.95
		var u := Shaped.Soup.new()
		var a := Vector2(1.75, deep * 0.5 + 0.95)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var top := 1.75 if z < 0.0 else 1.35
				Props.bar(u, Vector3(a.x * x, -0.3, a.y * z), Vector3(a.x * x, top, a.y * z), 0.07, 0.07, Shaped.BARK, 12.0)
				Props.bar(u, Vector3(a.x * x, top, a.y * z), Vector3(a.x * x * 1.45, 0.0, a.y * z * 1.35), 0.02, 0.02, Shaped.ROPE)
		for i in 6:
			var x0 := lerpf(-a.x - 0.2, a.x + 0.2, i / 6.0)
			var x1 := lerpf(-a.x - 0.2, a.x + 0.2, (i + 1) / 6.0)
			var sag := 0.10 * sin((i + 0.5) / 6.0 * PI)
			var mid := (x0 + x1) * 0.5
			Props.bar(u, Vector3(mid, 1.80 - sag, -a.y - 0.2), Vector3(mid, 1.38 - sag, a.y + 0.2), x1 - x0 + 0.02, 0.03, Color(Rig.LINEN), 12.0)
		var m := MeshInstance3D.new()
		m.mesh = Shaped.to_mesh(u)
		m.material_override = G.mat("solid")
		m.visibility_range_end = 120.0
		Shade.cast(m, true)
		G.folk.add_child(m)
		m.global_transform = Transform3D(Basis(Vector3.UP, yard.yaw), spot(float(yard.mag[0]), float(yard.mag[1]) + deep * 0.5))
		_tent = m

	# --- запись

	func save() -> Dictionary:
		if not wake.is_empty():
			return wake
		var list := []
		for t in things:
			if t.w in ["gone", "done"] or t.w == "ship":
				continue
			var q := {}
			for k: String in ["id", "k", "recs", "st", "kg", "size", "w", "on", "at", "cell", "yaw", "face", "stock"]:
				if t.has(k):
					q[k] = t[k]
			if t.has("item"):
				q.at = t.at
				q.lying = true
			list.append(q)
		return {"id": id, "at": v.global_position, "len": v._len, "mode": mode, "stop": stop, "yard": yard, "total": total, "n": n, "next": _next, "stones": stones, "things": list, "sea": s != null and s.sea, "dock": _dock, "nets": _lift.nets if _lift != null and not _lift.over else []}

	## Мир загружен: найти своё судно и продолжить. Что было в руках, лежит там, куда несли.
	func _revive(dt: float) -> void:
		for c: Node in G.game.vehicles.get_children():
			var o := c as Vehicle
			if o == null or absf(o._len - float(wake.len)) > 0.3 or o.global_position.distance_to(wake.at) > 10.0:
				continue
			if not G.terrain.loaded(o.global_position):
				return
			v = o
			s = G.folk.fleet.of(v)
			if s == null:
				s = G.folk.squad
			id = int(wake.id)
			mode = wake.mode
			stop = wake.stop
			yard = wake.yard
			total = int(wake.total)
			n = int(wake.n)
			_next = int(wake.next)
			stones = float(wake.get("stones", -1.0))
			things.assign(wake.things)
			Lading.close_nets(v, wake.get("nets", []))
			_dock = wake.get("dock", {})
			wake = {}
			_fresh = true
			_reach()
			var hand := things.filter(func(t: Dictionary) -> bool: return t.w in ["hand", "boat"])
			for t in things:
				t.how = ""
				if t.has("lying"):
					t.erase("lying")
					for q: Node in G.loose.get_children():
						var b := q as LooseItem
						if b and b.st.id == t.st.id and b.global_position.distance_to(t.at) < 1.5:
							t.item = b
							break
			for t: Dictionary in hand:
				if mode == "in":
					put(t)
				else:
					down(t, t.cell, t.get("face", 0.0))
			if mode == "out":
				things.append_array(collect())
				_lay(things.filter(func(t: Dictionary) -> bool: return not t.has("cell")))
			_pyre = 0.0
			return
		_t += dt
		if _t > 600.0:
			over = true


# --- человек


## Носильщик, гребец или часовой: идёт по палубам, сходням и берегу, несёт, кладёт, стережёт.
class Porter extends Lading.Hand:
	var j: Job
	var post := ""  # пусто - носит, row - на вёслах, guard - стережёт
	var acts: Array = []
	var seat := -1
	var rides := false  # поедет в шлюпке
	var duty := true
	var turn := 0
	var lap := 0
	var gone := false
	var _box: Node3D = null
	var _k := 0.0
	var _idle := 0.0
	var _last := false
	var _ask := 0.0
	var _fresh := true  # в этот шаг место назначено заново
	var _moved := true  # место назначено заново: к нему его и ставят

	## Ставит его на место, которое насчитала работа. Насчитала далеко - идёт туда шагом: разом не переносят ни при каком деле.
	func _put(p: Vector3, dt: float, why: String) -> void:
		var far := q.global_position.distance_to(p)
		if _fresh or far <= 0.6:
			q.global_position = p
			return
		if far > 3.4 * dt + 0.6 and G.game.auto:  # шаг в прогоне бывает по полсекунды: метр за раз - обычная ходьба
			print("      работа насчитала далеко: %s, %s, %.1f м, %s -> %s, числится %s, дело %s, дороги %d, тревога %s, до игрока %.0f" % [q.pname, why, far, q.global_position.snappedf(0.1), p.snappedf(0.1), at, acts[0].get("do", "") if not acts.is_empty() else "-", _way.size(), q.alarm.get("do", "-"), q.global_position.distance_to(G.player.global_position)])
		q.global_position = q.global_position.move_toward(p, 3.4 * dt)

	func start() -> void:
		var o := j.v.global_transform.affine_inverse() * q.global_position
		at = {"deck": -1, "p": o} if j.aboard(q) else {"p": q.global_position}
		_home = at.duplicate()
		if not at.has("deck") and not j.gate.is_empty() and j.s.sea and j.s.vessel == j.v:
			_home = {"deck": -1, "p": Mate.on_deck(j.v, Vector3(0.7, 0, 0))}  # матрос с берега кончает дело на судне: по сходням, а не разом
		q._drop_steps()
		q._get_up()
		var b := q.brain as Mate
		b._clear_dish()
		b._meal = 0.0
		if is_same(b.s.setup.get("who"), b.m):
			b.s.setup = {}
		b.haul = self

	func place(p: Dictionary) -> Vector3:
		return j.world(p)

	func sit() -> void:
		if j.skiff == null:
			return
		var had := j.men.filter(func(w: Porter) -> bool: return w.seat >= 0).map(func(w: Porter) -> int: return w.seat)
		seat = 0
		while seat in had:
			seat += 1

	## Сошли: на берегу или обратно на палубе.
	func rise(to: Dictionary) -> void:
		seat = -1
		at = to.duplicate()
		_moved = true
		_home = at.duplicate()
		acts = []
		_way = []
		_k = 0.0

	## Взять вещь в руки; пустая - руки свободны.
	func bear(t: Dictionary) -> void:
		if is_instance_valid(_box):
			_box.queue_free()
		_box = null
		q._load.visible = false
		if t.is_empty():
			return
		q._load.mesh = null
		q._load.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.05, -0.3))
		q._load.visible = true
		_box = Node3D.new()
		q.add_child(_box)
		j._model(t, _box)
		var s: Vector3 = t.size
		var long := maxf(s.x, s.z)
		var k := minf(1.0, 0.95 / maxf(long, 0.1)) if long < 1.7 else minf(1.0, 1.7 / long)
		_box.scale = Vector3.ONE * k
		if long >= 1.7:
			q._load.transform.origin.y = 1.5
			_box.transform = Transform3D(Basis(Vector3.UP, 0.0 if s.z > s.x else PI * 0.5).scaled(Vector3.ONE * k), Vector3(0.27, 1.5, 0))
		else:
			_box.position = Vector3(0, 1.02, -0.28 - s.z * k * 0.5)

	func go(dt: float) -> bool:
		if gone or j.over or not is_instance_valid(j.v):
			free_him()
			return false
		q.velocity = Vector3.ZERO
		q.stroll = 0.0
		q.collision_layer = 0
		var b := q.brain as Mate
		b.tool = "torch" if post == "guard" and duty and G.sky.is_night() else ""
		if seat >= 0:
			if not is_instance_valid(j.skiff):
				rise({"deck": -1, "p": Mate.on_deck(j.v, Vector3(0.7, 0, 0))})
				return true
			var a: Array = j.skiff.chair(seat)
			q.global_position = a[0]
			q._yaw = a[1]
			q.state = "sit"
			_do("row" if a[2] else "")
			_moved = true
			return true
		if not _moved and not (there and not acts.is_empty() and acts[0].has("team")) and q.global_position.distance_to(place(at)) > 1.0:
			# Столкнули, упал или отстал от общей ноши: дальше идёт оттуда, где он есть, а не оказывается там, где числился.
			var o := j.v.global_transform.affine_inverse() * q.global_position
			at = {"deck": -1, "p": o} if j.aboard(q) else {"p": q.global_position}
			_k = 0.0
			_way = j.path(at, acts[0].to) if not acts.is_empty() else []
		_fresh = _moved
		_moved = false
		if acts.is_empty():
			_way = []
			_k = 0.0
			there = false
			_ask -= dt
			if _ask <= 0.0:
				_ask = 0.4
				acts = j.next(self)
			if not acts.is_empty():
				_idle = 0.0
				_last = false
			else:
				_idle += dt
				# Постоял без дела - к себе, на палубу или где был.
				if _idle > (1e9 if post != "" else 0.2 if j._call_up else 1e9 if j.skiff and not at.has("deck") and j.s.sea else 12.0 if j.skiff else 2.5) and not _last:
					_last = true
					acts = [{"to": _home, "t": 0.0, "do": "", "fn": free_him}]
				else:
					q.state = "idle"
					_do("")
					_put(place(at), dt, "ждёт")
					return true
			_way = j.path(at, acts[0].to)
		var e: Dictionary = acts[0]
		if e.has("team"):
			return _together(e, dt)
		if not _way.is_empty():
			_walk(dt, 1.25 if _box else 1.75)
			return true
		if e.to.has("deck") != at.has("deck"):
			at = e.to.duplicate()
		_put(place(at), dt, "у дела")
		var f: Vector3 = e.get("face", place(e.to)) - q.global_position
		if G.flat(f).length() > 0.15:
			q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 7.0))
		_do(e.do)
		q.state = e.get("state", "work" if e.do != "" else "idle")
		_k += dt
		if _k < float(e.t):
			return true
		_k = 0.0
		acts.pop_front()
		if q.state == "sleep":
			q.state = "idle"
		if (e.fn as Callable).is_valid():
			(e.fn as Callable).call()
		if not acts.is_empty():
			_way = j.path(at, acts[0].to)
		return not gone

	func _walk(dt: float, pace: float) -> void:
		var was := place(at)
		var climb: bool = _way[0].get("climb", false) and j.gate.get("steep", false)
		at = j.tread(at, _way, pace, dt)
		var p := place(at)
		var d := p - was
		if climb:
			var hull := j.v.global_basis.x * -float(j.gate.e)
			q._yaw = lerp_angle(q._yaw, atan2(-hull.x, -hull.z), 1.0 - exp(-dt * 9.0))
		elif G.flat(d).length() > 0.002:
			q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 9.0))
		q.stroll = minf(pace, d.length() / maxf(dt, 0.001))
		q.state = "walk"
		_do("")
		_put(p, dt, "идёт")

	## Рядом с ношей, которую несут вместе.
	func _together(e: Dictionary, dt: float) -> bool:
		var g: Dictionary = e.team
		if (g.go or g.over) and not there:
			# Взялись без него: не догоняет ношу напрямик и не оказывается там, куда её донесли, а берёт другое дело оттуда, где стоит.
			(g.men as Array).erase(self)
			acts = []
			q._load.visible = false
			q.state = "idle"
			_do("")
			return true
		if g.over:
			at = g.at.duplicate()
			acts = []
			q._load.visible = false
			return true
		if not g.go:
			if not _way.is_empty():
				_walk(dt, 1.75)
				return true
			there = true
			var o := Job.beside(g, e.i)
			_put(place(at) + Basis(Vector3.UP, q._yaw) * Vector3(o.x, 0, minf(absf(o.z), 0.8) * signf(o.z)), dt, "ждёт остальных")
			q.state = "idle"
			_do("wait")
			return true
		at = g.at.duplicate()
		var turn: float = g.get("yaw", 0.0)
		var p := place(at) + Basis(Vector3.UP, turn) * Job.beside(g, e.i)
		q._yaw = lerp_angle(q._yaw, turn, 1.0 - exp(-dt * 6.0))
		q.stroll = 0.9
		q.state = "walk"
		q._load.mesh = null
		q._load.transform.origin.y = 1.5 if g.t.size.x > 2.4 else 1.0
		q._load.visible = true
		_do("")
		# Ждали не всех: опоздавший догоняет ношу шагом, а не оказывается у неё разом.
		q.global_position = p if q.global_position.distance_to(p) < 0.5 else q.global_position.move_toward(p, 3.4 * dt)
		return true

	func _do(what: String) -> void:
		if q.brain:
			q.brain.task = what

	func free_him() -> void:
		if gone:
			return
		gone = true
		j.men.erase(self)
		j.let_go(self)
		if not is_instance_valid(q):
			return
		bear({})
		if q.dead:
			return
		q.stroll = 0.0
		q.collision_layer = G.LAYER_BODY
		if q.state in ["sit", "sleep", "work"]:
			q.state = "idle"
		var b := q.brain as Mate
		if b and b.haul == self:
			b.haul = null
			b.task = ""
			b.tool = ""
			if at.has("deck") and is_instance_valid(b.ship) and is_instance_valid(j.v):
				b.post = {"at": at.p, "yaw": q._yaw - j.v.global_rotation.y}
				b._goal = {}
				b._post = {}


# --- шлюпка с рейда


## Возит вещи между судном и берегом: у борта её грузят талями, на берегу разбирают руками.
class Barge extends Lighter:
	var j: Job
	var freight_: Array[Dictionary] = []  # вещи, что уже в шлюпке
	var due := 0.0  # кг: и то, что ещё несут
	var slings := 0
	var _heap: Array[Node3D] = []

	static func make(of: Job) -> Barge:
		var b := Barge.new()
		b.j = of
		b.s = of.s
		b.slot = 3 if of.s.ashore else 1
		b.land = of.s.bank()
		var own: Array = of.s._stowed()
		b._own = own[0] if not own.is_empty() else null
		b._dress(b._own)
		G.folk.add_child(b)
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if b._own:
			b._own.visible = false
		b._step = "wait"
		b._put(b._side(1.0), of.v.global_rotation.y)
		return b

	func shove(what: String) -> void:
		if what == _step:
			return
		if what in ["row", "home"]:
			_go(what, _shore() if what == "row" else _side(0.0))
			return
		_step = what
		_t = 0.0

	func fits(t: Dictionary) -> bool:
		return due < 1.0 or due + float(t.kg) <= LOAD

	func rail() -> Dictionary:
		var o := j.v.global_transform.affine_inverse() * global_position
		return {"deck": -1, "p": Mate.on_deck(j.v, Vector3(signf(o.x) * (j.v._wide * 0.5 - 0.8), 0, o.z))}

	func beside() -> Dictionary:
		var p := global_position.move_toward(land, 1.6)
		p.y = G.world.top(p.x, p.z)
		return {"p": p}

	func chair(i: int) -> Array:
		var a: Array = _seats[i % _seats.size()]
		var row: bool = a[1] and _step in ["row", "home"]
		return [global_transform * ((a[0] as Vector3) - Vector3(0, 0.10, 0)), global_rotation.y + Rowing.face(a), row]

	func load_up(t: Dictionary, sling := false) -> void:
		t.w = "boat"
		if not sling:
			_got(t)
			return
		slings += 1
		var a := j.world(rail()) + Vector3(0, 1.0, 0)
		_swing(t, func() -> Vector3: return a, func() -> Vector3: return global_position + Vector3(0, 0.4, 0) if is_inside_tree() else Vector3.INF, func() -> void: _got(t))

	func _got(t: Dictionary) -> void:
		freight_.append(t)
		_show_things()

	func take(t: Dictionary) -> bool:
		freight_.erase(t)
		due = maxf(0.0, due - float(t.kg)) if not freight_.is_empty() else 0.0
		t.w = "hand"
		_show_things()
		return true

	func lift_off(t: Dictionary) -> bool:
		return take(t)

	func _swing(t: Dictionary, a: Callable, b: Callable, fn: Callable) -> void:
		var kind := {"bed": "bale", "rope": "bale", "powder": "keg", "home": "trunk"}.get(t.k, "crate") as String
		var top := func() -> Vector3: return (j.v.global_transform * Vector3(signf((j.v.global_transform.affine_inverse() * global_position).x) * j.v._wide * 0.4, 0, 0)) + Vector3(0, j.v._len * 0.14 + 4.5, 0)
		var q := Lading.Sling.new(kind, a, b, top, func() -> void:
			slings -= 1
			fn.call(), 2.6)
		G.folk.add_child(q)

	func _show_things() -> void:
		for n in _heap:
			n.queue_free()
		_heap.clear()
		for i in mini(freight_.size(), 6):
			var h := Node3D.new()
			add_child(h)
			var t := freight_[i]
			j._model(t, h)
			var k := minf(1.0, 0.75 / maxf(0.75, maxf(t.size.x, t.size.z))) if t.size.x < 2.4 else 1.0
			h.scale = Vector3.ONE * k
			h.position = Vector3((i % 2) * 0.5 - 0.25, 0.35 + t.size.y * k * 0.5 + (i / 4) * 0.4, ((i / 2) % 2) * 0.9 - 0.45)
			if t.size.x > 2.4:
				h.rotation.y = PI * 0.5
			_heap.append(h)

	func _physics_process(dt: float) -> void:
		if not is_instance_valid(j.v) or j.v.lost or j.v.sunk:
			fade()
			return
		_t += dt
		var rowers := j.men.filter(func(w: Porter) -> bool: return w.seat >= 0).size()
		for i in _oars.size():
			_oars[i].active = _step in ["row", "home"] and i * 2 < rowers
		match _step:
			"wait":
				_put(_side(1.0), j.v.global_rotation.y)
			"lower":
				_put(_side(1.0 - smoothstep(0.0, HANG, _t)), j.v.global_rotation.y)
				if _t > HANG:
					_step = "side"
					_t = 0.0
					G.snd.any("splash", 3, global_position, -4.0)
			"side":
				_put(_side(0.0), j.v.global_rotation.y)
			"row":
				if _way.is_empty():
					_step = "land"
					_t = 0.0
					_ashore()
					return
				_move(_way[0], dt)
			"home":
				if _way.is_empty() or global_position.distance_to(_side(0.0)) < 1.6:
					_step = "side"
					_t = 0.0
					return
				_way[-1] = _side(0.0)
				_move(_way[0], dt)
			"raise":
				_put(_side(smoothstep(0.0, HANG, _t)), j.v.global_rotation.y)
				if _t > HANG:
					_up()

	## Все из шлюпки на песок.
	func _ashore() -> void:
		var p: Vector3 = beside().p
		var side := (land - global_position).normalized().cross(Vector3.UP)
		var i := 0
		for w: Porter in j.men:
			if w.seat >= 0:
				var o := p + side * ((i % 3 - 1) * 1.1)
				o.y = G.world.top(o.x, o.z)
				w.rise({"p": o})
				i += 1
		G.snd.at("thud", global_position, -8.0)

	func _up() -> void:
		for w: Porter in j.men:
			if w.seat >= 0:
				w.rise(rail())
				w.post = ""
				w.rides = false
			elif w.post == "row":
				w.post = ""
		fade()

	func fade() -> void:
		if j.skiff == self:
			j.skiff = null
		if is_instance_valid(_own):
			_own.visible = true
		queue_free()
