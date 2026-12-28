class_name Graves
extends RefCounted
## Кладбища за околицей. Каждая настоящая смерть жителя оставляет могилу: холмик, крест, имя и отчего умер. Ушедшие, завербованные и
## изгнанные могил не оставляют: см. Kin.die и Kin.leave. Место выбирают один раз, стройка его обходит: см. taken.
## Всё лежит в записи деревни: v.graves = {n - скольких похоронили, p - [x, z], yaw, s - годные места, at - день, когда искали место,
## list - [{k - место или -1, если могилы ещё нет, n - имя, w, a - возраст, d - день, y - причина, old - была до игрока,
## h - высота земли до копки (значит, раскопана), c - где стоит крест, s - скелет показался, b - кости забрали,
## m - раскопал игрок, никто не видел: когда заметят, u - до какого дня ищут, кто это сделал}]}.

const MOST := 60
const PITCH := Vector2(1.75, 2.9)
const COLS := 10
const ROWS := 6
const HALF := Vector2(9.4, 9.4)
const ROOM := 15.0  # столько от середины кладбища держат свободным
const ADULT := 18
const DEEP := 1.1  # на такой глубине лежит скелет
const BUILD := 165.0
const DROP := 200.0
const SHOW := 125.0
const TOUCH := 45.0  # ближе крест твёрдый и на нём читается имя
const GREEN := 25.0  # за столько суток холмик зарастает
const CLAY := Color("8a5f3e")
const SOD := Color("86ab3d")
const WOOD: Array[Color] = [Color("a87a4c"), Color("93714f")]
const SPOTS: Array[Vector2] = [Vector2(0, -0.72), Vector2(0, -0.35), Vector2(0, 0.0), Vector2(0, 0.42), Vector2(0, 0.78)]  # голова, грудь, таз, колени, стопы

var yards := {}  # деревня -> Rows
var _t := 0.0
var _hunt := {}  # ищем место: {v, list, best, score}
var lone: Array = []  # могилы вдали от деревень: товарищи и те, кого хоронил игрок: {n, w, a, d, y, p, yaw}
var _stones := {}  # какие из них сейчас видны: запись -> Lone
var fresh := {}  # последняя запись: по ней находят могилу тому, кто только что погиб, см. Farewell
var mine := false  # копает сам игрок, см. Acts._dig
static var _mesh := {}


# --- кого хоронят


static func book(v: Dictionary) -> Dictionary:
	return v.get_or_add("graves", {"n": 0, "list": []})


## Житель умер. r - его запись в Kin, why - отчего, см. Kin.die.
func bury(v: Dictionary, r: Dictionary, why: String) -> void:
	var g := book(v)
	g.n = int(g.n) + 1
	fresh = {"k": -1, "n": Kin.full(r), "w": bool(r.w), "a": maxi(0, int(Kin.age(r))), "d": int(Ages.now()), "y": why}
	(g.list as Array).append(fresh)
	_trim(g)


## Старейшие уходят в траву. Раскопанные остаются: их игрок помнит.
static func _trim(g: Dictionary) -> void:
	var list: Array = g.list
	var most := mini(MOST, (g.s as Array).size()) if g.has("s") else MOST
	var over := list.size() - most
	if over < 1:
		return
	var left := []
	for e: Dictionary in list:
		if over > 0 and not e.has("h"):
			over -= 1
		else:
			left.append(e)
	list.assign(left)


## Скольких похоронили здесь при игроке, вместе с теми, чьи могилы уже заросли.
static func count(v: Dictionary) -> int:
	return int((v.get("graves", {}) as Dictionary).get("n", 0))


# --- что на кресте


static func text(e: Dictionary) -> String:
	var who := str(e.n)
	if e.get("old", false):
		return who if who != "" else Lang.t("Имя стёрлось")
	var n := maxi(ADULT, int(e.a))  # взрослеют здесь за двенадцать дней, но на кресте детских лет не бывает
	var age := G.plural(n, Lang.t("год"), Lang.t("года"), Lang.t("лет"))
	return "%s, %d %s\n%s" % [who, n, age, Lang.t("День %d: %s") % [int(e.d) + 1, cause(str(e.get("y", "")), bool(e.w))]]


static func cause(why: String, w: bool) -> String:
	match why:
		"age":
			return Lang.t("дожила свой век") if w else Lang.t("дожил свой век")
		"raid":
			return Lang.t("погибла в набеге") if w else Lang.t("погиб в набеге")
		"march":
			return Lang.t("не вернулась из похода") if w else Lang.t("не вернулся из похода")
		"tree":
			return Lang.t("придавило дерево")
		"player":
			return Lang.t("погибла от твоей руки") if w else Lang.t("погиб от твоей руки")
		"beast:bear", "beast:polar":
			return Lang.t("задрал медведь")
		"beast:wolf":
			return Lang.t("загрызли волки")
		"beast:tiger":
			return Lang.t("задрал тигр")
		"beast:boar":
			return Lang.t("напал кабан")
	if why.begins_with("beast:"):
		var kind := why.get_slice(":", 1)
		return Lang.t("напал зверь: %s") % Lang.low(Species.ALL[kind].n) if Species.ALL.has(kind) else Lang.t("напал зверь")
	return Lang.t("погибла") if w else Lang.t("погиб")


# --- место


## Занимает ли кладбище эту землю: здесь не строят. pad - полуширина постройки.
static func taken(v: Dictionary, x: float, z: float, pad := 0.0) -> bool:
	var g: Dictionary = v.get("graves", {})
	return g.has("p") and Vector2(x, z).distance_to(Vector2(g.p[0], g.p[1])) < ROOM + pad


static func _roll(v: Dictionary, k: String) -> float:
	return float(absi(hash(str(v.id) + k)) % 10000) / 10000.0


## Место в осях кладбища: ряды от деревни вглубь, в ряду от середины к краям.
static func seat(k: int) -> Vector2:
	var c := k % COLS
	var x := (c / 2 + 0.5) * (1.0 if c % 2 == 0 else -1.0)
	return Vector2(x * PITCH.x, (k / COLS - (ROWS - 1) * 0.5) * PITCH.y)


static func frame(g: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(g.yaw)), Vector3(g.p[0], 0, g.p[1]))


func _start(v: Dictionary) -> void:
	var out := []
	# За околицей: дальше домов, но так, чтобы дойти было недалеко.
	var from := 74.0 if v.get("city", false) else 60.0 if v.get("town", false) else 52.0
	if v.has("hist"):
		from = [34.0, 48.0, 56.0, 74.0][Layout.tier(v)]
	for i in 9 if not v.has("hist") else 18:
		for j in 16:
			var a := (j + _roll(v, "yard%d" % i)) * TAU / 16.0
			out.append([v.p.x + cos(a) * (from + i * 8.0), v.p.z + sin(a) * (from + i * 8.0), i * 2.0])
	_hunt = {"v": v, "list": out, "best": [], "score": 1e8}


## По одному месту за кадр: каждое - это дворы всей деревни, соседи вокруг и сотня проб рельефа.
func _seek() -> void:
	for i in 1:
		if (_hunt.list as Array).is_empty() or float(_hunt.list[0][2]) > float(_hunt.score):
			_found(_hunt.v)
			return
		var c: Array = _hunt.list.pop_front()
		var s := _judge(_hunt.v, c[0], c[1]) + float(c[2])
		if s < float(_hunt.score):
			_hunt.score = s
			_hunt.best = c


## Чем меньше, тем лучше. 1e9 - не годится.
func _judge(v: Dictionary, x: float, z: float) -> float:
	var o := Vector2(x, z)
	for q: Array in (v.plots as Array) + (v.get("lots", []) as Array):
		if Vector2(q[0], q[2]).distance_to(o) < 19.0:
			return 1e9
	for k: String in ["church", "fort"]:
		if v.has(k) and Vector2(v[k][0], v[k][2]).distance_to(o) < 24.0:
			return 1e9
	if v.has("prison") and Vector2(v.prison[0][0], v.prison[0][2]).distance_to(o) < 21.0:
		return 1e9
	var y: Array = v.get("yard", [])
	if not y.is_empty() and Vector2(y[0], y[1]).distance_to(o) < 24.0:
		return 1e9
	for w in G.folk.around(Vector3(x, 0, z), 1, true, true):
		if w.id != v.id and Vector2(w.p.x, w.p.z).distance_to(o) < 58.0:
			return 1e9  # это уже соседи
	if v.has("hist") and (Layout.onto(v, x, z, 14.0) or v.get("acres", []).any(func(a: Array) -> bool: return Acres.spot(a).near(o, 14.0))):
		return 1e9
	var lo := 1e9
	var hi := -1e9
	for i in 5:
		for j in 5:
			var p := Vector2(x + (i - 2) * 5.2, z + (j - 2) * 5.2)
			if G.world.water_level(p.x, p.y) > -900.0 or G.world.road(p.x, p.y) > 0.2:
				return 1e9
			var h := G.world.height(p.x, p.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	if lo < 0.9 or hi - lo > 6.0 or G.world.column(x, z).river > 0.12:
		return 1e9
	if not G.build.structure.near(Vector3(x, (lo + hi) * 0.5, z), 13.0).is_empty() or G.flat(G.player.home).distance_to(o) < 18.0:
		return 1e9
	return (hi - lo) * 4.0


func _found(v: Dictionary) -> void:
	var best: Array = _hunt.best
	_hunt = {}
	var g := book(v)
	g.at = snappedf(G.sky.time, 0.01)
	if best.is_empty():
		return  # тесный берег или скалы: посмотрят ещё раз завтра
	g.p = [snappedf(best[0], 0.1), snappedf(best[1], 0.1)]
	g.yaw = snappedf(atan2(g.p[0] - v.p.x, g.p[1] - v.p.z) + (_roll(v, "turn") - 0.5) * 0.3, 0.001)
	var f := frame(g)
	g.s = []
	for k in COLS * ROWS:
		var q := f * Vector3(seat(k).x, 0, seat(k).y)
		var a := q + f.basis.z
		var b := q - f.basis.z
		if absf(G.world.height(a.x, a.z) - G.world.height(b.x, b.z)) < 1.0:
			g.s.append(k)  # не на обрыве
	_first(v, g)


## Могилы, которые старше игрока. У новосёлов кладбище начнётся с первой смерти.
func _first(v: Dictionary, g: Dictionary) -> void:
	if v.has("folks"):
		return
	var n := 2 + int(_roll(v, "dead") * 3.0) + mini(4, (v.done as Array).size() / 5)
	if v.get("city", false):
		n = 18 + int(_roll(v, "dead") * 9.0)
	elif v.get("town", false):
		n = 10 + int(_roll(v, "dead") * 6.0)
	var out := []
	for i in n:
		var s := absi(hash([v.id, "old", i]))
		out.append({"k": -1, "n": Kin.full(Kin._by_seed(s, i)) if s % 5 < 3 else "", "w": s % 2 == 0, "old": true})
	g.list = out + (g.list as Array)
	_trim(g)


# --- дни идут


func tick(dt: float) -> void:
	if not _hunt.is_empty():
		_seek()
	_t -= dt
	if not _round.is_empty():
		_visit(_round.pop_back(), G.player.global_position)
		return
	if _t > 0.0:
		return
	_t = 0.5
	var me := G.player.global_position
	_lone(me)
	for id: String in yards.keys():
		if G.flat(me).distance_to(yards[id].mid()) > DROP:
			yards[id].queue_free()
			yards.erase(id)
	for v in G.folk.around(me, 1, true, true):
		if G.flat(v.p).distance_to(G.flat(me)) <= BUILD + 60.0:
			_round.append(v)


var _round: Array[Dictionary] = []  # деревни, чьи кладбища в этот обход ещё не смотрели: по одной за кадр


func _visit(v: Dictionary, me: Vector3) -> void:
	for once in 1:
		if v.get("fire") == null or Ages.pending(v):
			continue
		var g := book(v)
		if not g.has("p"):
			if (Quarter.want(v) > 0 or v.has("hist")) and not v.has("asked_lots"):
				continue  # улицы ещё размечают: околицы пока не видно
			if _hunt.is_empty() and G.sky.time - float(g.get("at", -9.0)) > 1.0 and (not v.has("folks") or not (g.list as Array).is_empty()):
				_start(v)
			continue
		_search(v, g)
		var at := Vector3(g.p[0], G.world.height(g.p[0], g.p[1]), g.p[1])
		var d := G.flat(at).distance_to(G.flat(me))
		var y: Rows = yards.get(v.id)
		if y:
			y.solid(d < TOUCH)
		# И кладбище, и новая могила появляются, только когда туда не смотрят.
		var due: bool = y == null or (g.list as Array).any(func(e: Dictionary) -> bool: return int(e.k) < 0 and not G.folk.farewell.cares(e))
		if not due or d > BUILD or not Rim.unseen(at, SHOW):
			continue
		_dig_in(g)
		if y == null:
			y = Rows.new()
			yards[v.id] = y
			G.folk.add_child(y)
			y.setup(v)
		else:
			y.redo()


# --- одинокие могилы


## Холмик и крест там, где похоронили. Узел появляется сразу: его ставят люди или игрок.
func add_lone(e: Dictionary, f: Transform3D) -> void:
	var o := e.duplicate()
	o.erase("k")
	o.p = G.arr(Vector3(f.origin.x, G.world.top(f.origin.x, f.origin.z), f.origin.z))
	o.yaw = snappedf(f.basis.get_euler().y, 0.001)
	lone.append(o)
	if G.vec(o.p).distance_to(G.player.global_position) < SHOW:
		_put_lone(o)


func _put_lone(e: Dictionary) -> void:
	var n := Lone.new()
	n.e = e
	_stones[e.p] = n
	G.folk.add_child(n)
	n.setup()


func _lone(me: Vector3) -> void:
	for e: Dictionary in lone:
		var d := G.vec(e.p).distance_to(me)
		var on := is_instance_valid(_stones.get(e.p))
		if not on and d < SHOW - 5.0:
			_put_lone(e)
		elif on and d > SHOW + 10.0:
			(_stones[e.p] as Node).queue_free()
			_stones.erase(e.p)


## Яму игрока засыпали: земля снова вровень.
func close_pit(p: Vector3) -> void:
	for k in 8:
		for i in 9:
			var x := p.x + (cos(i * TAU / 8.0) * 0.75 if i < 8 else 0.0)
			var z := p.z + (sin(i * TAU / 8.0) * 0.75 if i < 8 else 0.0)
			var y := G.world.top(x, z)
			if y < G.world.height(x, z) - 0.06:
				G.terrain.pour(Vector3(x, y, z), 0.10, 2)


## В записи: и те, кого как раз опускают.
func save_lone() -> Array:
	var out := lone.duplicate(true)
	for r: Variant in G.folk.farewell.list:
		if is_instance_valid(r) and (r as Farewell.Rite).crew and not r is Burial.Deck and (r as Farewell.Rite).stage in ["lower", "fill", "cross"]:
			var o: Dictionary = (r as Farewell.Rite).e.duplicate()
			var f: Transform3D = (r as Farewell.Rite)._spot
			o.p = G.arr(f.origin)
			o.yaw = f.basis.get_euler().y
			out.append(o)
	return out


## Дать место каждому, кто ждёт могилы.
static func _dig_in(g: Dictionary) -> void:
	_trim(g)
	var free := _free(g)
	for e: Dictionary in g.list:
		if int(e.k) < 0 and not free.is_empty() and not G.folk.farewell.cares(e):
			e.k = int(free.pop_front())


## Места, где ещё никто не лежит и сейчас не копают.
static func _free(g: Dictionary) -> Array:
	var busy := {}
	for e: Dictionary in g.list:
		busy[int(e.k)] = true
		busy[G.folk.farewell.holds(e)] = true
	return (g.s as Array).filter(func(k: Variant) -> bool: return not busy.has(int(k)))


## Место для новой могилы. -1 - кладбище полно.
static func vacant(g: Dictionary) -> int:
	_trim(g)
	var free := _free(g)
	return int(free[0]) if not free.is_empty() else -1


## Ряды неровные: каждую копали отдельно.
static func spot(v: Dictionary, g: Dictionary, k: int) -> Transform3D:
	var q := seat(k)
	var s := absi(hash([v.id, k, "spot"]))
	return frame(g) * Transform3D(Basis(Vector3.UP, (s % 100 - 50) * 0.0016), Vector3(q.x + (s / 100 % 100 - 50) * 0.002, 0, q.y + (s / 10000 % 100 - 50) * 0.003))


## Холмик над местом f лежит по склону; по записи e он чуть больше или меньше.
static func heap(v: Dictionary, e: Dictionary, f: Transform3D, k := -1, old := false) -> Transform3D:
	var big := 0.9 + (_look(v, e, k) % 21) * 0.01
	var a := f * Vector3(0, 0, -0.8)
	var b := f * Vector3(0, 0, 0.8)
	var tilt := atan2(G.world.top(a.x, a.z) - G.world.top(b.x, b.z), 1.6)
	return f * Transform3D(Basis(Vector3.RIGHT, tilt) * Basis.from_scale(Vector3(big, (0.75 if old else 1.0) * big, big)), Vector3.ZERO)


## Крест в головах стоит чуть криво. y - высота земли под ним.
static func post(v: Dictionary, e: Dictionary, f: Transform3D, k: int, old := false, y := INF) -> Transform3D:
	var s := _look(v, e, k)
	var c := f * Vector3(0, 0, -1.12)
	c.y = y if y != INF else G.world.top(c.x, c.z)
	var lean := Basis(Vector3.UP, (s / 21 % 21 - 10) * 0.012) * Basis(Vector3.BACK, (s / 441 % 21 - 10) * (0.011 if old else 0.005)) * Basis(Vector3.RIGHT, (s / 9261 % 21 - 10) * 0.007)
	return Transform3D(f.basis * lean * Basis.from_scale(Vector3.ONE * (0.92 + (s / 7 % 17) * 0.01)), c)


static func _look(v: Dictionary, e: Dictionary, k: int) -> int:
	return absi(hash([v.id, k, e.n]))


# --- копка


## Землю копнули в точке p: не могила ли это. Зовёт Terrain.
func ground_changed(p: Vector3, r: float) -> void:
	for id: String in yards:
		if G.flat(p).distance_to(yards[id].mid()) < 14.0 + r:
			yards[id].touched(p, r)


## Подпись и дела для земли под взглядом, см. Acts._o_ground.
func options(a: Acts, p: Vector3) -> void:
	for id: String in yards:
		var y: Rows = yards[id]
		if G.flat(p).distance_to(y.mid()) > 14.0:
			continue
		var e := y.near(p)
		if e.is_empty():
			return
		a.label = text(e)
		if e.get("s", false) and not e.get("b", false):
			a.label = Lang.t("Скелет") + "\n" + a.label
			a.list.push_front(Acts.act(Lang.t("Взять кости"), "bone", "take", 0.7, func() -> void:
				if e.get("b", false):
					return
				e.b = true
				G.player.bag.gain({"id": "bone", "n": 4}, p)
				if is_instance_valid(y):
					y.redo()))
		return


## Деревьям и кустам здесь не место: в том же виде, что Quarter.floors.
func floors(c: Vector3, r: float) -> Array:
	var out := []
	for id: String in yards:
		var g: Dictionary = yards[id].g
		if absf(g.p[0] - c.x) < r + 13.0 and absf(g.p[1] - c.z) < r + 13.0:
			out.append([frame(g).affine_inverse(), HALF.x, HALF.y, 0.0, true])
	return out


## То же для дальнего леса, см. Quarter.glades.
func glades(c: Vector3, r: float) -> Array:
	var out := []
	for id: String in yards:
		var g: Dictionary = yards[id].g
		if absf(g.p[0] - c.x) < r + 13.0 and absf(g.p[1] - c.z) < r + 13.0:
			for i in 4:
				out.append(Vector2(g.p[0] + (4.5 if i % 2 else -4.5), g.p[1] + (4.5 if i / 2 else -4.5)))
	return out


# --- потревожил мёртвых


const HARM := 28
const LOOK := 6.0  # суток ищут, кто раскопал
const FOUND := 8.0  # с такого расстояния видят, что за кости несут
const MORN := 7.5 / 24.0


## Игрок вскрыл могилу до скелета. Видели - хватают, не видели - утром найдут. Кладбище вымершей деревни ничьё.
func opened(v: Dictionary, e: Dictionary, p: Vector3) -> void:
	if v.has("empty") or int(v.pop) < 1:
		return
	G.folk.culprit.grave()
	if int(Trial._witness(v, p)[0]) >= 0:
		_blame(v, e, {"at": p})
		return
	var day := floorf(G.sky.time)
	e.m = snappedf(day + MORN + (0.0 if G.sky.time < day + MORN else 1.0), 0.01)
	var J := G.folk.gossip
	if J._mates(v, "grave"):
		J._note(v, "grave", HARM, false)  # деревня узнает потом, через своих
		J._send(v, J.acts.filter(func(a: Dictionary) -> bool: return a.v == v.id and a.what == "grave")[-1])


func _blame(v: Dictionary, e: Dictionary, info: Dictionary) -> void:
	e.erase("m")
	e.erase("u")
	info.cost = 10.0
	info.family = _kin_of(v, e)
	var q := Kin.body(v, int(info.family)) if int(info.family) >= 0 else null
	if q:
		Feud.add(q, 2)  # родня этого не забудет
	if v.get("city", false):
		v.wanted = G.sky.time  # старосты там нет: стража сразу ведёт в острог
	G.folk.gossip.bad(v, "grave", HARM, false, info)


## Кто из живых той же семьи, что и покойный. -1 - никого или имя стёрлось.
static func _kin_of(v: Dictionary, e: Dictionary) -> int:
	var f := (Kin.SURS_F if e.w else Kin.SURS_M).find(str(e.n).get_slice(" ", 1)) if str(e.n).contains(" ") else -1
	for r: Dictionary in Kin.of(v):
		if f >= 0 and int(r.f) == f:
			return int(r.i)
	return -1


## Утром раскопанное находят. Кто это сделал, не знают и наугад не винят, но с костями в мешке попадаться нельзя.
func _search(v: Dictionary, g: Dictionary) -> void:
	for e: Dictionary in g.list:
		if e.has("m") and G.sky.time >= float(e.m):
			e.erase("m")
			if v.has("empty"):
				continue
			e.u = snappedf(G.sky.time + LOOK, 0.01)
			if G.folk._live.has(v.id):
				G.say(Lang.t("%s: на кладбище раскопали могилу. Ищут, кто потревожил мёртвых") % v.name, "bad")
		elif e.has("u"):
			if G.sky.time > float(e.u) or v.has("empty"):
				e.erase("u")
			elif e.get("b", false) and G.player.bag.count("bone") > 0 and G.folk._live.has(v.id):
				var q := _spies(v, FOUND)
				if q:
					_evidence(v, e, q)
					return


static func _spies(v: Dictionary, far: float) -> Person:
	return G.folk.culprit.witness(G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.kid and not q.guest and not q.dead), far)


func _evidence(v: Dictionary, e: Dictionary, q: Person, sure := 0.45) -> void:
	if G.folk.trial.off or not G.folk.trial.now.is_empty() or not G.folk.jail.on.is_empty() or G.player.dead:
		return
	G.say(Lang.t("%s: а кости у тебя откуда? С нашего кладбища!") % q.pname, "bad")
	_blame(v, e, {"at": G.player.global_position, "saw": q.index, "proof": sure, "things": {"bone": mini(4, G.player.bag.count("bone"))}})


## Принёс кости на продажу туда, где ищут, кто раскопал могилу.
func offered(v: Dictionary, id: String) -> void:
	if id != "bone":
		return
	for e: Dictionary in (v.get("graves", {}) as Dictionary).get("list", []):
		if e.has("u") and e.get("b", false):
			var q := _spies(v, 16.0)
			if q:
				_evidence(v, e, q, 0.8)
			return


# --- как выглядит


## Холмик: вытянутый ком с мягкими буграми, наполовину в земле.
static func mound(green: bool) -> ArrayMesh:
	var key := "green" if green else "clay"
	if not _mesh.has(key):
		var s := Shaped.Soup.new()
		var c := SOD if green else CLAY
		Shaped.ball(s, Vector3.ZERO, Vector3(0, 0, 0.98), Vector3(0.44, 0, 0), Vector3(0, 0.24, 0), c, 0.0, 12)
		for q: Array in [[Vector3(0.17, 0.10, -0.42), 0.21], [Vector3(-0.19, 0.09, 0.05), 0.23], [Vector3(0.14, 0.09, 0.47), 0.20], [Vector3(-0.10, 0.10, -0.62), 0.16]]:
			var k: float = q[1]
			Shaped.ball(s, q[0], Vector3(0, 0, k * 1.2), Vector3(k, 0, 0), Vector3(0, k * 0.62, 0), c.lightened(0.05), 0.0, 8)
		_mesh[key] = Shaped.to_mesh(s)
	return _mesh[key]


## Деревянный крест из двух скруглённых брусков, у нового дерево светлее.
static func cross(old: bool) -> ArrayMesh:
	var key := "cross%d" % int(old)
	if not _mesh.has(key):
		var s := Shaped.Soup.new()
		var c := WOOD[int(old)]
		Props.bar(s, Vector3(0, -0.35, 0), Vector3(0, 1.02, 0), 0.055, 0.045, c, 12.0)
		Props.bar(s, Vector3(-0.31, 0.70, 0.035), Vector3(0.31, 0.72, 0.035), 0.04, 0.052, c.lightened(0.06), 12.0)
		_mesh[key] = Shaped.to_mesh(s)
	return _mesh[key]


## Скелет во весь рост на спине: голова к кресту. Кости круглые, как у игрушки.
static func skeleton() -> ArrayMesh:
	if _mesh.has("bones"):
		return _mesh.bones
	var s := Shaped.Soup.new()
	var b := Remains.BONE
	var d := Remains.SHADE.lerp(b, 0.5)
	var t := 0.026
	var ball := func(p: Vector3, r: Vector3, c: Color, n: int) -> void:
		Shaped.ball(s, p, Vector3(r.x, 0, 0), Vector3(0, r.y, 0), Vector3(0, 0, r.z), c, 0.0, n)
	var limb := func(a: Vector3, e: Vector3, k: float) -> void:
		Props.bar(s, a, e, t * k, t * k, b)
		for p: Vector3 in [a, e]:
			ball.call(p, Vector3(1.5, 1.3, 1.5) * t * k, b, 6)
	# Череп: круглый, с глазницами и челюстью.
	ball.call(Vector3(0, 0.05, -0.75), Vector3(0.105, 0.095, 0.12), b, 12)
	ball.call(Vector3(0, 0.055, -0.635), Vector3(0.062, 0.055, 0.055), d, 8)
	for i in 9:
		ball.call(Vector3(0, 0.0, -0.56 + i * 0.062), Vector3(1.25, 1.1, 1.0) * t, b, 6)
	Props.bar(s, Vector3(0, 0.098, -0.48), Vector3(0, 0.098, -0.22), t * 0.9, t * 0.5, d)
	for e: float in [-1.0, 1.0]:
		ball.call(Vector3(0.042 * e, 0.128, -0.715), Vector3(0.026, 0.017, 0.028), Color("4a3b30"), 8)
		for i in 5:
			var z := -0.49 + i * 0.062
			var w := 0.125 + 0.022 * minf(i, 4 - i)
			Props.bar(s, Vector3(0, 0.0, z), Vector3(w * e, 0.045, z + 0.012), t * 0.6, t * 0.55, b)
			Props.bar(s, Vector3(w * e, 0.045, z + 0.012), Vector3(0.03 * e, 0.095, z + 0.03), t * 0.6, t * 0.55, b)
		limb.call(Vector3(0.02 * e, 0.05, -0.545), Vector3(0.185 * e, 0.03, -0.53), 0.7)
		limb.call(Vector3(0.20 * e, 0.02, -0.52), Vector3(0.265 * e, 0.0, -0.24), 0.95)
		limb.call(Vector3(0.265 * e, 0.0, -0.24), Vector3(0.235 * e, 0.0, 0.02), 0.8)
		ball.call(Vector3(0.23 * e, 0.0, 0.075), Vector3(0.035, 0.018, 0.055), d, 8)
		Props.bar(s, Vector3(0, 0.0, 0.03), Vector3(0.12 * e, 0.03, -0.02), 0.05, 0.03, b)
		limb.call(Vector3(0.10 * e, 0.0, 0.05), Vector3(0.115 * e, 0.0, 0.43), 1.15)
		limb.call(Vector3(0.115 * e, 0.0, 0.43), Vector3(0.10 * e, 0.0, 0.78), 0.95)
		ball.call(Vector3(0.115 * e, 0.02, 0.84), Vector3(0.036, 0.055, 0.05), d, 8)
	_mesh.bones = Shaped.to_mesh(s)
	return _mesh.bones


## Одно кладбище рядом с игроком: по одной общей сетке на холмики и кресты, твёрдые кресты - только вблизи.
class Rows extends StaticBody3D:
	var v: Dictionary
	var g: Dictionary
	var _sets := {}  # вид -> MultiMeshInstance3D
	var _bones := {}  # место -> MeshInstance3D
	var _ground := {}  # место -> высота земли под холмиком и под крестом, пока могила цела
	var _who: Array = []  # запись по номеру твёрдого креста
	var _laid := []  # под какими местами земля уже расчищена

	func setup(of: Dictionary) -> void:
		v = of
		g = v.graves
		collision_layer = G.LAYER_BUILD
		collision_mask = 0
		position = Vector3(g.p[0], G.world.height(g.p[0], g.p[1]), g.p[1])
		redo()

	func mid() -> Vector2:
		return Vector2(g.p[0], g.p[1])

	func _list() -> Array:
		return (g.list as Array).filter(func(e: Dictionary) -> bool: return int(e.k) >= 0)

	func _spot(k: int) -> Transform3D:
		return Graves.spot(v, g, k)

	## Дёрн вокруг могил тоньше, как у дороги, см. Trails.
	func _bare() -> void:
		var now := []
		var out := PackedFloat32Array()
		var box := AABB()
		for e: Dictionary in _list():
			now.append(int(e.k))
			var f := _spot(int(e.k))
			var a := f * Vector3(0, 0, -0.55)
			var b := f * Vector3(0, 0, 0.55)
			out.append_array([a.x, a.z, b.x, b.z, 0.12])
			if not int(e.k) in _laid:
				var one := AABB(a, Vector3.ZERO).expand(b).grow(1.0)
				box = one if box.size == Vector3.ZERO else box.merge(one)
		if box.size != Vector3.ZERO:
			_laid = now
			Trails.lay(str(v.id) + " graves", out, box)

	func _height(e: Dictionary, f: Transform3D) -> Vector2:
		if e.has("h"):
			return Vector2(e.h, e.get("c", e.h))
		var k := int(e.k)
		if not _ground.has(k):
			var c := f * Vector3(0, 0, -1.12)
			_ground[k] = Vector2(G.world.top(f.origin.x, f.origin.z), G.world.top(c.x, c.z))
		return _ground[k]

	func redo() -> void:
		_bare()
		var put := {"green": [], "clay": [], "cross0": [], "cross1": []}
		for e: Dictionary in _list():
			var k := int(e.k)
			var f := _spot(k)
			var at := _height(e, f)
			var old: bool = e.get("old", false) or G.sky.time - float(e.get("d", 0)) > Graves.GREEN
			f.origin.y = at.x
			if not e.has("h"):
				put["green" if old else "clay"].append(Graves.heap(v, e, f, k, old))
			put["cross1" if old else "cross0"].append(Graves.post(v, e, f, k, old, at.y))
			_skeleton(e, f)
		for n: String in put:
			_fill(n, put[n])
		if not _who.is_empty():
			solid(false)
			solid(true)

	func _fill(n: String, list: Array) -> void:
		var m: MultiMeshInstance3D = _sets.get(n)
		if m == null:
			if list.is_empty():
				return
			m = G.many()
			m.multimesh = MultiMesh.new()
			m.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			m.multimesh.mesh = Graves.cross(n == "cross1") if n.begins_with("cross") else Graves.mound(n == "green")
			m.material_override = G.mat("multi:built")
			m.visibility_range_end = Graves.SHOW
			Shade.cast(m, n.begins_with("cross"))
			add_child(m)
			_sets[n] = m
		m.multimesh.instance_count = list.size()
		var back := global_transform.affine_inverse()
		for i in list.size():
			m.multimesh.set_instance_transform(i, back * (list[i] as Transform3D))

	## Скелет лежит в земле на своей глубине, а подкопали под ним - ложится на дно ямы.
	func _skeleton(e: Dictionary, f: Transform3D) -> void:
		var k := int(e.k)
		var n: MeshInstance3D = _bones.get(k)
		if not e.has("h") or e.get("b", false):
			if n:
				n.queue_free()
				_bones.erase(k)
			return
		if n == null:
			n = MeshInstance3D.new()
			n.mesh = Graves.skeleton()
			n.material_override = G.mat("solid")
			n.visibility_range_end = 40.0
			Shade.cast(n, true)
			add_child(n)
			_bones[k] = n
		var low := -1e9
		for q in Graves.SPOTS:
			var p := f * Vector3(q.x, 0, q.y)
			low = maxf(low, G.world.top(p.x, p.z))
		f.origin.y = minf(float(e.h) - Graves.DEEP, low + 0.02)
		n.global_transform = f

	## Могила, на холмик или в яму которой смотрят.
	func near(p: Vector3) -> Dictionary:
		for e: Dictionary in _list():
			var q := _spot(int(e.k)).affine_inverse() * Vector3(p.x, 0, p.z)
			if absf(q.x) < 0.5 and absf(q.z) < 1.05:
				return e
		return {}

	func touched(p: Vector3, r: float) -> void:
		for e: Dictionary in _list():
			var f := _spot(int(e.k))
			var q := f.affine_inverse() * Vector3(p.x, 0, p.z)
			if absf(q.x) > 0.5 + r or absf(q.z) > 1.05 + r:
				continue
			if not e.has("h"):
				if absf(q.x) > 0.5 or absf(q.z) > 1.05:
					continue  # копают рядом: холмик цел
				var at := _height(e, f)
				e.h = snappedf(at.x, 0.01)
				e.c = snappedf(at.y, 0.01)
				redo()
			else:
				_skeleton(e, f)
			if e.get("s", false):
				continue
			for o in Graves.SPOTS:
				var s := f * Vector3(o.x, 0, o.y)
				if G.world.top(s.x, s.z) < float(e.h) - Graves.DEEP + 0.14:
					e.s = true
					G.say(Lang.t("В земле лежит скелет"))
					if G.folk.graves.mine:
						G.folk.graves.opened(v, e, Vector3(f.origin.x, float(e.h), f.origin.z))
					break

	## Вблизи крест твёрдый: в него упирается и взгляд, и человек.
	func solid(on: bool) -> void:
		if on != _who.is_empty():
			return
		_who.clear()
		for c in get_children():
			if c is CollisionShape3D:
				remove_child(c)
				c.queue_free()
		if not on:
			return
		for e: Dictionary in _list():
			var f := _spot(int(e.k))
			var c := f * Vector3(0, 0, -1.12)
			c.y = _height(e, f).y + 0.5
			var b := CollisionShape3D.new()
			var s := BoxShape3D.new()
			s.size = Vector3(0.5, 1.05, 0.12)
			b.shape = s
			add_child(b)
			b.global_transform = Transform3D(f.basis, c)
			_who.append(e)

	## Взгляд на кресте.
	func hail(a: Acts) -> void:
		var i := int(a.hit.get("shape", -1))
		if i >= 0 and i < _who.size():
			a.label = Graves.text(_who[i])


## Одинокая могила: холмик и твёрдый крест с именем.
class Lone extends StaticBody3D:
	var e: Dictionary

	func setup() -> void:
		collision_layer = G.LAYER_BUILD
		collision_mask = 0
		var v := {"id": "lone"}
		var f := Transform3D(Basis(Vector3.UP, float(e.yaw)), G.vec(e.p))
		f.origin.y = G.world.top(f.origin.x, f.origin.z) if G.terrain.loaded(f.origin) else f.origin.y
		var old := G.sky.time - float(e.get("d", 0)) > Graves.GREEN
		for q: Array in [[Graves.mound(old), Graves.heap(v, e, f, 0, old)], [Graves.cross(old), Graves.post(v, e, f, 0, old)]]:
			var m := MeshInstance3D.new()
			m.mesh = q[0]
			m.material_override = G.mat("solid")
			m.visibility_range_end = Graves.SHOW
			Shade.cast(m, true)
			add_child(m)
			m.global_transform = q[1]
		var c := CollisionShape3D.new()
		var x := BoxShape3D.new()
		x.size = Vector3(0.5, 1.05, 0.12)
		c.shape = x
		add_child(c)
		var o := f * Vector3(0, 0, -1.12)
		c.global_transform = Transform3D(f.basis, Vector3(o.x, G.world.top(o.x, o.z) + 0.5, o.z))

	func hail(a: Acts) -> void:
		a.label = Graves.text(e)
