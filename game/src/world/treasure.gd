class_name Treasure
extends Node3D
## Клады. Где они зарыты, решает сид мира: земля поделена на клетки, и в клетке, где есть остров посреди моря, на нём почти
## наверняка лежит сундук. На глухих берегах материка - изредка. Самих мест в записи нет: клетки вокруг игрока каждый раз
## осматривает рабочий поток, а помним мы только вырытое, см. taken.
## Узнают о кладе по карте (вещь chart): её приносит море в бутылке, продаёт трактирщик, находят на взятом судне. Пока карту
## не развернули, она ничья: место ей выбирают из ближних, когда она уже в рюкзаке, см. _fill. Без карты клад тоже можно
## найти: над ним примета, см. sign_of.
## Место: {c - клетка, p - где зарыто (верх земли), deep - глубина крышки, isle - на острове ли, kind - какая примета, yaw,
## lot - жребий содержимого, mid - середина острова, span - сколько метров показать на карте}.

const CELL := 512.0
const STEP := 32.0  # шаг, с которым высматривают острова
const EDGE := 384.0  # столько смотрят за край клетки: остров должен поместиться весь
const LOW := 0.1  # выше этого над морем - суша
const FAR := 12  # дальше стольких клеток карта не уводит
const CHOICE := 5  # из стольких ближних мест выбирают чистой карте
const SHOW := 95.0  # ближе примета видна
const TOWN := 130.0  # ближе к деревне не зарывали
const NEAR := 1500.0  # до таких мест от дома - самые скромные клады
const RICH := 7000.0  # а с таких - самые богатые
const COINS := Vector2i(700, 2000)
const PRICE := 180  # карта в таверне, монет
const STOCK := 5  # суток трактирщик ждёт следующую
const STEPS := 0.75  # шаг, м

static var SIGNS: Array[String] = Lang.list(["Камни сложены крестом", "Покосившийся столбик", "Земля здесь просела"])

var taken: Dictionary = {}  # вырытые: клетка -> true
var next := 0.0  # с какого дня море может вынести бутылку
var _cells: Dictionary = {}  # осмотренные клетки: место или пусто
var _signs: Dictionary = {}  # клетка -> узел приметы; null - ещё лепится
var _pure: BuiltoWorld  # та же земля, но без единой ямы: иначе раскопанное место при новом заходе переехало бы
var _gate := Mutex.new()
var _busy := false
var _mid := Vector2i.MAX  # вокруг какой клетки осматривают
var _ring := 0  # круги ближе этого осмотрены
var _t := 0.0


# --- где зарыто


static func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## Клад клетки c или пусто. Зовёт рабочий поток: ничего, кроме чистой земли w, не трогает. towns(клетка) - деревни рядом.
static func find(w: BuiltoWorld, seed_v: int, c: Vector2i, towns := Callable()) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_v, c.x, c.y, "klad"])
	var luck := r.randf()
	var n := int((CELL + EDGE * 2.0) / STEP)
	var o := Vector2(c) * CELL - Vector2(EDGE, EDGE)
	var dry := PackedByteArray()
	dry.resize(n * n)
	var all := 0
	for z in n:
		for x in n:
			if w.height(o.x + (x + 0.5) * STEP, o.y + (z + 0.5) * STEP) > LOW:
				dry[z * n + x] = 1
				all += 1
	if all == 0 or all == n * n:
		return {}
	var at := func(i: int) -> Vector2: return o + Vector2(i % n + 0.5, i / n + 0.5) * STEP
	var homes: Variant = null
	for q: Dictionary in _lands(dry, n):
		var salt := func(i: int) -> bool: return w.column(at.call(i).x, at.call(i).y).salt
		if luck > (0.9 if q.isle else 0.09) or q.isle and not (q.sea as Array).all(salt):
			continue
		var box := Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)).grow(-1.0)
		var list: Array = (q.land if q.isle else q.rim.keys()).filter(func(i: int) -> bool: return box.has_point(at.call(i)))
		for k in mini(18, list.size() * 2):
			var i: int = list[r.randi() % list.size()]
			if not q.isle and not salt.call(q.rim[i]):
				continue  # берег реки или озера
			var g: Vector2 = at.call(i) + Vector2(r.randf_range(-14, 14), r.randf_range(-14, 14))
			var p := _spot(w, g) if box.has_point(g) else Vector3.INF
			if p == Vector3.INF:
				continue
			if homes == null:
				homes = towns.call(c) if towns.is_valid() else []
			if (homes as Array).any(func(h: Vector3) -> bool: return G.flat(h).distance_to(g) < TOWN):
				continue
			var mid := g
			var span := 340.0
			if q.isle:
				var b := Rect2(at.call(q.land[0]), Vector2.ZERO)
				for j: int in q.land:
					b = b.expand(at.call(j))
				mid = b.get_center()
				span = maxf(200.0, maxf(b.size.x, b.size.y) * 1.25 + 90.0)
			return {"c": c, "p": p, "deep": r.randf_range(0.8, 1.1), "isle": q.isle, "kind": r.randi() % 3, "yaw": r.randf() * TAU, "lot": r.randi(), "mid": mid, "span": span}
	return {}


## Куски суши: {isle - вокруг вода и до края далеко, land - клетки, sea - кое-какая вода у берега, rim - клетки у воды: какая это вода}.
## Острова вперёд.
static func _lands(dry: PackedByteArray, n: int) -> Array:
	var out := []
	var seen := PackedByteArray()
	seen.resize(n * n)
	for from in n * n:
		if dry[from] == 0 or seen[from]:
			continue
		var land := [from]
		var rim := {}
		var sea := []
		var isle := true
		seen[from] = 1
		var k := 0
		while k < land.size():
			var i: int = land[k]
			k += 1
			var x := i % n
			var z := i / n
			if x == 0 or z == 0 or x == n - 1 or z == n - 1:
				isle = false
				continue
			for j: int in [i - 1, i + 1, i - n, i + n]:
				if dry[j] == 0:
					rim[i] = j
					if k % 5 == 1 and sea.size() < 6:
						sea.append(j)
				elif not seen[j]:
					seen[j] = 1
					land.append(j)
		for step in 2:  # у самой воды сыро: берег - это и сотня шагов от неё
			for i: int in rim.keys():
				for j: int in [i - 1, i + 1, i - n, i + n]:
					if j >= 0 and j < n * n and dry[j] and not rim.has(j):
						rim[j] = rim[i]
		if not rim.is_empty():
			out.append({"isle": isle, "land": land, "rim": rim, "sea": sea})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.isle and not b.isle)
	return out


## Годится ли точка: сухо, ровно, под ногами почва, а не скала, и ничего не растёт. INF - нет.
static func _spot(w: BuiltoWorld, g: Vector2) -> Vector3:
	var h := w.height(g.x, g.y)
	if h < 1.1 or h > 26.0:
		return Vector3.INF
	for a in 8:
		var d := Vector2.from_angle(a * TAU / 8.0)
		if absf(w.height(g.x + d.x * 1.5, g.y + d.y * 1.5) - h) > 0.35 or absf(w.height(g.x + d.x * 4.0, g.y + d.y * 4.0) - h) > 1.2:
			return Vector3.INF
		if w.water_level(g.x + d.x * 5.0, g.y + d.y * 5.0) > -900.0:
			return Vector3.INF
	var y := w.top(g.x, g.y)
	if absf(y - h) > 0.4 or w.hollow(g.x, g.y, 4.0):
		return Vector3.INF
	for k in 5:
		if BuiltoWorld.material_hardness(w.material(Vector3(g.x, y - 0.25 - k * 0.35, g.y))) > 0.28:
			return Vector3.INF
	for q in _plants(w, g, 4.0):
		if FloraDefs.LIST[q.k].t in ["tree", "rock", "bush", "berry"] and G.flat(q.p).distance_to(g) < 1.7 + float(FloraDefs.LIST[q.k].get("r", 0.4)) * float(q.s):
			return Vector3.INF
	return Vector3(g.x, y, g.y)


## Что само выросло и лежит вокруг: {k - вид, p, s}.
static func _plants(w: BuiltoWorld, g: Vector2, far: float) -> Array:
	var out := []
	var lo := Vector2i(((g - Vector2.ONE * far) / Flora.CELL).floor())
	var hi := Vector2i(((g + Vector2.ONE * far) / Flora.CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var raw: Variant = w.scatter(x, z, Flora.CELL)
			for i in raw.size() / 8:
				var p := Vector3(raw[i * 8], raw[i * 8 + 1], raw[i * 8 + 2])
				if G.flat(p).distance_to(g) < far:
					out.append({"k": int(raw[i * 8 + 6]), "p": p, "s": float(raw[i * 8 + 3])})
	return out


## Деревни в клетке клада и у её краёв. Счёт долгий, поэтому только для клетки, где уже нашлось место.
static func _towns(c: Vector2i) -> Array:
	var out := []
	var lo := Vector2i(((Vector2(c) * CELL - Vector2.ONE * TOWN) / Folk.CELL).floor())
	var hi := Vector2i(((Vector2(c + Vector2i.ONE) * CELL + Vector2.ONE * TOWN) / Folk.CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var was := []
			for n in Folk.PLOT.size() if G.rules >= 3 else 1:
				was.append(G.folk._find(Vector2i(x, z), n, was.duplicate()).get("p", Vector3.INF))
			out.append_array(was.filter(func(p: Vector3) -> bool: return p != Vector3.INF))
	return out


# --- что внутри


## Насколько клад богат, 0..1: чем дальше от дома, тем больше.
static func worth(p: Vector3) -> float:
	return clampf((G.flat(p).length() - NEAR) / (RICH - NEAR), 0.0, 1.0)


const ODDS: Array = [["spyglass", 1], ["compass", 1], ["musket", 1], ["axe_steel", 1], ["pick_steel", 1], ["saw_steel", 1], ["coat_fur", 1], ["candelabra", 2], ["lamp_stern", 1], ["chandelier", 1], ["medicine", 6], ["spear_steel", 1]]
const STUFF: Array = [["crystal", 8, 18], ["gunpowder", 30, 50], ["ingot_bronze", 10, 20], ["saltpeter", 12, 20], ["sulfur", 12, 20]]


## Содержимое сундука: монеты, золото, сталь, а сверху редкости. Зависит только от места.
static func loot(s: Dictionary) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = s.lot
	var k := worth(s.p)
	var out := []
	var put := func(id: String, n: int) -> void:
		var most := int(Items.get_def(id).st)
		while n > 0:
			out.append({"id": id, "n": mini(n, most)})
			n -= most
	put.call("coin", clampi(int(lerpf(COINS.x, COINS.y, k) * r.randf_range(0.97, 1.12)), COINS.x, COINS.y))
	put.call("ingot_gold", int(lerpf(16.0, 32.0, k)) + r.randi() % 7)
	put.call("ingot_steel", int(lerpf(34.0, 64.0, k)) + r.randi() % 11)
	var stuff := STUFF.duplicate()
	for i in 1 + roundi(k):
		var q: Array = stuff.pop_at(r.randi() % stuff.size())
		put.call(q[0], r.randi_range(q[1], q[2]))
	var odds := ODDS.duplicate()
	for i in 2 + r.randi() % 2 + int(k > 0.6):
		var q: Array = odds.pop_at(r.randi() % odds.size())
		put.call(q[0], q[1])
	return out


# --- обход


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or G.player == null or not G.player.active:
		return
	_t = 0.5
	var since := Laps.open()
	var p := G.player.global_position
	_survey(p)
	_show(p)
	_fill(p)
	_wash(p)
	Laps.shut(&"клады", since)


## Карты в рюкзаке.
static func charts() -> Array:
	return (G.player.bag.slots + [G.player.bag.left]).filter(func(s: Dictionary) -> bool: return s.get("id", "") == "chart")


## Осмотреть следующие клетки: сперва те, где клад может лежать под ногами, а ждёт места чистая карта - и дальше, по кругу.
## По две за раз: телефону это десятки миллисекунд, и рабочий поток не занят надолго.
func _survey(p: Vector3) -> void:
	if _busy:
		return
	var c := cell(p)
	if c != _mid:
		_mid = c
		_ring = 0
	var far := FAR if charts().any(func(s: Dictionary) -> bool: return not s.has("klad")) and _idle(p).size() < CHOICE else 1
	var todo: Array[Vector2i] = []
	while _ring <= far:
		for i in maxi(1, _ring * 8):
			var q := c + _round(_ring, i)
			if not _cells.has(q):
				todo.append(q)
				if todo.size() == 2:
					break
		if not todo.is_empty():
			break
		_ring += 1  # этот круг осмотрен весь
	if todo.is_empty():
		return
	_busy = true
	var sd := G.seed_value
	G.job(func() -> void:
		var got := {}
		var w := land()
		for q in todo:
			got[q] = find(w, sd, q, _towns)
		_got.call_deferred(got), true)


## Клетка номер i на круге r: обход квадрата по краю.
static func _round(r: int, i: int) -> Vector2i:
	if r == 0:
		return Vector2i.ZERO
	var k := i % (r * 2) - r
	return [Vector2i(k, -r), Vector2i(r, k), Vector2i(-k, r), Vector2i(-r, -k)][i / (r * 2)]


## Земля, какой её создал сид. Заводят её в рабочем потоке: это пара десятков миллисекунд на телефоне.
func land() -> BuiltoWorld:
	_gate.lock()
	if _pure == null:
		var w := BuiltoWorld.new()
		w.setup(G.seed_value, G.rules)
		w.set_soft(true)
		_pure = w
	_gate.unlock()
	return _pure


func _got(all: Dictionary) -> void:
	_busy = false
	_cells.merge(all)
	_t = 0.0


## Клад рядом с точкой: {} - в этой клетке нет или уже вырыт.
func near(p: Vector3, far: float) -> Dictionary:
	var s: Dictionary = _cells.get(cell(p), {})
	return s if not s.is_empty() and not taken.has(s.c) and G.flat(p).distance_to(G.flat(s.p)) < far else {}


## Осмотренные клады, на которые карты в рюкзаке ещё нет: ближние вперёд.
func _idle(p: Vector3) -> Array:
	var had := {}
	for s: Dictionary in charts():
		if s.has("klad"):
			had[Vector2i(s.klad.c[0], s.klad.c[1])] = true
	var out := _cells.values().filter(func(s: Dictionary) -> bool: return not s.is_empty() and not taken.has(s.c) and not had.has(s.c))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.p as Vector3).distance_squared_to(p) < (b.p as Vector3).distance_squared_to(p))
	return out


## Чистой карте - своё место: одно из ближних, чаще на острове. Первая ведёт к самому ближнему острову.
func _fill(p: Vector3) -> void:
	for s: Dictionary in charts():
		if s.has("klad"):
			continue
		var all := _idle(p)
		if all.size() < CHOICE and _ring <= FAR:
			return  # ещё не всё осмотрено
		var isles := all.filter(func(q: Dictionary) -> bool: return q.isle)
		if not isles.is_empty() and (taken.is_empty() or G.rng.randf() < 0.85):
			all = isles
		if all.is_empty():
			return
		var q: Dictionary = all[0 if taken.is_empty() else G.rng.randi() % mini(CHOICE, all.size())]
		s.klad = {"c": [q.c.x, q.c.y], "p": G.arr(q.p), "mid": [snappedf(q.mid.x, 0.1), snappedf(q.mid.y, 0.1)], "span": q.span, "isle": q.isle, "kind": q.kind, "deep": q.deep}
		G.player.acts.dirty = true
		return


## Вырыт ли клад с этой карты.
func spent(s: Dictionary) -> bool:
	return s.has("klad") and taken.has(Vector2i(s.klad.c[0], s.klad.c[1]))


## Круг на общей карте мира: где-то здесь. Сам клад в нём не посередине.
static func ring(s: Dictionary) -> Array:
	var h := absi(hash([s.klad.c, "круг"]))
	var off := Vector2.from_angle(h % 628 * 0.01) * (30.0 + h / 628 % 50)
	return [Vector2(s.klad.p[0], s.klad.p[2]) + off, 110.0]


# --- откуда карты


## Море выносит бутылку: игрок идёт по пляжу - она блеснёт впереди у самой воды.
func _wash(p: Vector3) -> void:
	if G.sky.time < next or G.player.deck or G.player.vehicle or G.player.bag.count("chart") + G.player.bag.count("bottle") > 1 or G.world.biome(p.x, p.z) != 1:
		return
	for i in 12:
		var q := p + Vector3(0, 0, -G.rng.randf_range(9.0, 24.0)).rotated(Vector3.UP, G.player.yaw + G.rng.randf_range(-1.3, 1.3))
		q.y = G.world.top(q.x, q.z)
		# Пологий берег уходит в море далеко: воду ищут и за пять шагов, и за двадцать.
		var sea := func(a: int) -> bool:
			var far: float = [5.0, 11.0, 18.0][a / 8]
			return G.world.height(q.x + cos(a * TAU / 8.0) * far, q.z + sin(a * TAU / 8.0) * far) < -0.03
		if q.y < 0.08 or q.y > 0.7 or not G.terrain.loaded(q) or not range(24).any(sea):
			continue
		if G.world.column(q.x, q.z).river > 0.1:
			return  # это берег реки, а не моря
		next = G.sky.time + G.rng.randf_range(1.5, 3.5)
		G.loose.spawn({"id": "bottle", "n": 1}, Transform3D(Basis(Vector3.UP, G.rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5), q + Vector3(0, 0.12, 0)), Vector3.ZERO)
		Fx.burst(q + Vector3(0, 0.25, 0), Color("f4fbe0"), 7, 1.1, 0.03, 2.0)
		G.snd.at("glass", q, -4.0)
		G.say(Lang.t("У воды что-то блеснуло"))
		return


## Записку из бутылки - в руку.
static func uncork() -> void:
	G.player.bag.use_hand()
	G.snd.ui("glass", -6.0)
	G.snd.ui("page", -4.0, 0.25)
	G.player.bag.gain({"id": "chart", "n": 1})
	G.say(Lang.t("В бутылке карта клада! Разверни её"), "ok")


## Есть ли у трактирщика карта на продажу: одна в несколько суток, и не в каждой деревне сразу.
static func sells(v: Dictionary) -> bool:
	return G.sky.time > float(v.get("chart", absi(hash(v.id)) % STOCK))


static func sold(v: Dictionary, who: String) -> void:
	v.chart = G.sky.time + STOCK
	G.player.bag.gain({"id": "chart", "n": 1})
	G.snd.ui("page", -4.0)
	G.say(Lang.t("%s: моряк за долг оставил. Что там зарыто, не моё дело") % who, "ok")


## На взятом судне порой находится карта: у игрока под рукой - ему, иначе в запас отряда.
static func spoils(s: Squad, at: Vector3) -> void:
	if G.rng.randf() > 0.4:
		return
	if at.distance_to(G.player.global_position) < 40.0:
		G.player.bag.gain({"id": "chart", "n": 1})
		G.say(Lang.t("В каюте шкипера нашлась карта клада"), "ok")
	else:
		s.add("chart", 1)
		G.say(Lang.t("В каюте шкипера нашлась карта клада: она в запасе отряда"), "ok")


# --- примета


func _show(p: Vector3) -> void:
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			var s: Dictionary = _cells.get(cell(p) + Vector2i(x, z), {})
			if not s.is_empty() and not taken.has(s.c) and not _signs.has(s.c) and G.flat(s.p).distance_to(G.flat(p)) < SHOW and G.terrain.loaded(s.p):
				_signs[s.c] = null
				var w := G.world
				G.job(func() -> void:
					var m := sign_of(w, s)
					_stand.call_deferred(s, m), false, s.p)
	for c: Vector2i in _signs.keys():
		if G.flat(_cells[c].p).distance_to(G.flat(p)) > SHOW + 20.0:
			_drop(c)


func _stand(s: Dictionary, m: ArrayMesh) -> void:
	if not _signs.has(s.c) or taken.has(s.c):
		return
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = G.mat("solid")
	n.visibility_range_end = SHOW + 20.0
	Shade.cast(n, true)
	add_child(n)
	n.position = s.p
	_signs[s.c] = n


func _drop(c: Vector2i) -> void:
	if _signs.get(c) != null:
		(_signs[c] as Node).queue_free()
	_signs.erase(c)


## Сетка приметы: крест из камней, столбик или просевшая земля. Каждый камень лежит на своей высоте. Лепит рабочий поток.
static func sign_of(w: BuiltoWorld, s: Dictionary) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = int(s.lot) + 1
	var o := Shaped.Soup.new()
	var turn := Basis(Vector3.UP, float(s.yaw))
	var on := func(x: float, z: float) -> Vector3:
		var q := turn * Vector3(x, 0, z)
		return Vector3(q.x, w.top(s.p.x + q.x, s.p.z + q.z) - s.p.y, q.z)
	var rock := func(x: float, z: float, k: float, c: Color) -> void:
		var b := Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(-0.2, 0.2))
		Shaped.ball(o, on.call(x, z) + Vector3(0, k * 0.22, 0), b.x * k * r.randf_range(1.0, 1.2), b.y * k * 0.68, b.z * k * r.randf_range(0.85, 1.0), c.darkened(r.randf() * 0.14), 0.0, 10)
	var pale := Color("d8cfbd")
	match int(s.kind):
		0:
			rock.call(0.0, 0.0, 0.20, pale)
			for a in 4:
				var d := Vector2.from_angle(PI * 0.25 + a * PI * 0.5)
				for k in 4 if a in [1, 3] else 3:
					var g := d * (0.34 + k * 0.29) + Vector2(r.randf_range(-0.03, 0.03), r.randf_range(-0.03, 0.03))
					rock.call(g.x, g.y, r.randf_range(0.125, 0.165), pale)
		1:
			var foot: Vector3 = on.call(0.0, 0.0)
			var lean := (turn * Vector3(0.30, 1.0, 0.10)).normalized()
			var wood := Color("a98a64")
			Props.bar(o, foot - lean * 0.3, foot + lean * 1.25, 0.062, 0.055, wood, 12.0)
			var side := (turn * Vector3(0.94, -0.18, 0.22)).normalized()
			var hang := foot + lean * 0.98
			Props.bar(o, hang - side * 0.30 + turn.z * 0.07, hang + side * 0.36 + turn.z * 0.07, 0.022, 0.075, wood.lightened(0.10), 12.0)
			# Выцветшая тряпица, завязанная узлом.
			var rag := Color("b4473a")
			Props.hoop(o, foot + lean * 0.70, lean, 0.075, 0.026, rag, 0.0, 12)
			Props.cord(o, PackedVector3Array([foot + lean * 0.70 + turn.z * 0.09, foot + lean * 0.58 + turn.z * 0.15, foot + lean * 0.42 + turn.z * 0.13]), 0.030, rag.lightened(0.06), 0.0, 1.5)
			for a in 5:
				var g := Vector2.from_angle(a * TAU / 5.0 + 0.4) * r.randf_range(0.20, 0.28)
				rock.call(g.x, g.y, r.randf_range(0.10, 0.15), pale)
		_:
			# Тёмная проплешина с валиком осевшей земли по краю.
			var clay := Color("7c5638")
			for a in 7:
				var g := Vector2.from_angle(a * TAU / 7.0) * (0.34 if a % 2 else 0.24) * Vector2(1.35, 1.0)
				Shaped.ball(o, on.call(g.x, g.y) + Vector3(0, -0.015, 0), turn.x * 0.36, Vector3(0, 0.045, 0), turn.z * 0.28, clay.darkened(0.12 + 0.06 * (a % 2)), 0.0, 9)
			for a in 13:
				if a in [3, 9]:
					continue  # валик местами осыпался
				var g := Vector2.from_angle(a * TAU / 13.0) * r.randf_range(0.94, 1.04) * Vector2(0.98, 0.72)
				var k := r.randf_range(0.12, 0.18)
				var b := Basis(Vector3.UP, r.randf() * TAU)
				Shaped.ball(o, on.call(g.x, g.y) + Vector3(0, 0.015, 0), b.x * k * 1.35, Vector3(0, k * 0.55, 0), b.z * k, clay.lightened(0.05 + r.randf() * 0.10), 0.0, 8)
			rock.call(0.62, 0.66, 0.13, pale)
			rock.call(-0.80, 0.50, 0.10, pale)
	return Shaped.to_mesh(o)


## Подпись земли под взглядом, см. Acts._o_ground.
func options(a: Acts, p: Vector3) -> void:
	var s := near(p, 1.25)
	if not s.is_empty() and _signs.get(s.c) != null:
		a.label = SIGNS[s.kind]


# --- копка


## Землю копнули в точке p, см. Terrain.dig: примета рассыпается, а показалась крышка - вот и клад.
func ground_changed(p: Vector3, r: float) -> void:
	var s := near(p, 0.8 + r)
	if s.is_empty():
		return
	if _signs.get(s.c) != null and G.world.top(s.p.x, s.p.z) < float(s.p.y) - 0.3:
		Fx.dust(s.p, 0.7)
		_drop(s.c)
		_signs[s.c] = null  # пока игрок рядом, заново не сложится
	var lid := float(s.p.y) - float(s.deep)
	var turn := Basis(Vector3.UP, float(s.yaw))
	for x: float in [0.0, -0.35, 0.35]:
		if G.world.density((s.p as Vector3) * Vector3(1, 0, 1) + turn * Vector3(x, 0, 0) + Vector3(0, lid + 0.06, 0)) < 0.0:
			_strike(s, lid, turn)
			return


## Лопата упёрлась в крышку. Дальше сундук - обычная вещь этого мира: открывается, стоит в записи, его можно унести.
func _strike(s: Dictionary, lid: float, turn: Basis) -> void:
	taken[s.c] = true  # раньше копки: она снова зовёт ground_changed
	var size: Vector3 = Items.get_def("chest").part.size
	var c := Vector3(s.p.x, lid - size.y * 0.5, s.p.z)
	# Края осыпаются воронкой: сундук видно весь, и к нему можно подойти.
	var deep := float(s.p.y) - lid
	for k in 3:
		var up := 0.28 + maxf(0.0, deep - 0.28) * k / 2.0
		for x: float in [-0.34, 0.34]:
			G.terrain.dig(Vector3(c.x, lid + up, c.z) + turn * Vector3(x, 0, 0), 0.62 + 0.17 * k, 0.35)
	G.build.add("chest", Transform3D(turn, c), size, {"items": loot(s), "klad": true})
	G.snd.at("thud", c, 3.0)
	G.snd.at("place_wood", c, -2.0, 0.0, 0.12)
	Fx.dust(Vector3(c.x, lid, c.z), 0.8)
	G.say(Lang.t("Глухой стук: лопата упёрлась в крышку сундука!"), "ok")


## Крышку откинули в первый раз: блеск, звон и счёт найденному.
static func opened(q: Build.Piece) -> void:
	q.data.erase("klad")
	q.data = q.data  # деталь сменилась, в записи она должна быть новой
	var up := q.xf.origin + Vector3(0, q.size.y * 0.6, 0)
	for k in 3:
		Fx.burst(up + q.xf.basis.x * (k - 1) * 0.25, Color("ffd45a"), 16, 2.6, 0.045, 2.5)
		G.snd.ui("coin", -2.0 - k * 2.0, 0.12 + k * 0.22, 1.0 - k * 0.06)
	var got := {}
	for st: Dictionary in q.data.items:
		if not st.is_empty():
			got[st.id] = int(got.get(st.id, 0)) + int(st.n)
	G.say(Lang.t("Клад! Монет: %d, слитков золота: %d, стали: %d, и это не всё") % [int(got.get("coin", 0)), int(got.get("ingot_gold", 0)), int(got.get("ingot_steel", 0))], "ok")


# --- запись


func save() -> Dictionary:
	var out := []
	for c: Vector2i in taken:
		out.append_array([c.x, c.y])
	return {"taken": out, "next": next}


## В старых записях о кладах ни слова: там всё ещё зарыто.
func restore(d: Dictionary) -> void:
	var a: Array = d.get("taken", [])
	for i in a.size() / 2:
		taken[Vector2i(int(a[i * 2]), int(a[i * 2 + 1]))] = true
	next = float(d.get("next", 0.0))


# --- что нарисовано на карте


## Приметы словами. w - чистая земля, home - откуда считать дорогу.
static func words(w: BuiltoWorld, k: Dictionary, home: Vector3) -> PackedStringArray:
	var p := G.vec(k.p)
	var d := (p - home) * Vector3(1, 0, 1)
	var out := PackedStringArray()
	out.append((Lang.t("Остров в море: от родных мест на %s, метров %d") if k.isle else Lang.t("Глухой берег: от родных мест на %s, метров %d")) % [TalkScreen.side(d), int(d.length() / 50.0) * 50])
	out.append(_from(w, p))
	out.append([Lang.t("На месте крест из камней"), Lang.t("На месте покосившийся столбик"), Lang.t("На месте просевшая земля")][int(k.kind)])
	out.append(Lang.t("Зарыто на аршин с лишним") if float(k.deep) < 0.95 else Lang.t("Зарыто на полтора аршина"))
	return out


## От чего и сколько шагов: ближайший большой камень, а нет его - кромка воды.
static func _from(w: BuiltoWorld, p: Vector3) -> String:
	var best := 32.0
	var from := Vector3.INF
	var what := ""
	for q in _plants(w, G.flat(p), best):
		var far := G.flat(q.p).distance_to(G.flat(p))
		if FloraDefs.LIST[q.k].t == "rock" and far > 3.0 and far < best:
			best = far
			from = q.p
			what = Lang.t("От большого камня %s на %s") if FloraDefs.LIST[q.k].m == "rock" else Lang.t("От скалы %s на %s")
	if from == Vector3.INF:
		from = shore(w, p)
		what = Lang.t("От ближней воды %s на %s")
	var n := roundi(G.flat(from).distance_to(G.flat(p)) / STEPS)
	return what % ["%d %s" % [n, Lang.plural(n, Lang.t("шаг"), Lang.t("шага"), Lang.t("шагов"))], TalkScreen.side((p - from) * Vector3(1, 0, 1))]


## Ближайшая кромка воды.
static func shore(w: BuiltoWorld, p: Vector3) -> Vector3:
	for r in range(6, 400, 4):
		for a in 24:
			var q := p + Vector3(cos(a * TAU / 24.0), 0, sin(a * TAU / 24.0)) * r
			if w.height(q.x, q.z) < 0.0:
				return q
	return p
