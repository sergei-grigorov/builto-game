class_name Repair
extends RefCounted
## Борьба за судно руками команды. Ниже воды пробоину сразу затыкают мешками, воду носят вёдрами на верхнюю палубу и льют за
## борт, остаток собирают тряпками. По приказу «Починить пробоины» борт зашивают доской: выше воды - с качелей за бортом, на
## мелководье - вброд, на стапеле - с лесов. Выше воды в бою не чинят: начатое бросают и поднимаются.
## Оси: пробоина лежит в осях киля (x - к носу, z - к правому борту), люди ходят в осях судна.

const BAG := 0.55  # столько квадратных метров закрывает один мешок, см. Yard.gaps
const PAIL := 0.06  # кубометров в ведре: столько же черпает игрок
const WIPE := 0.02
const DRY := 0.004  # меньше уже не вода
const WADE := 1.30  # вброд по грудь
const BOARD := 0.5  # квадратных метров в доске
const OUT := 0.40  # насколько качели отстоят от борта

## Из чего делают нужное под рукой, первое по порядку.
const MAKE: Dictionary = {
	"sandbag": [{"sandbag": 1}, {"cloth": 1, "sand": 3}, {"sailcloth": 1, "sand": 3}, {"fiber": 10, "sand": 3}, {"cloth": 1, "dirt": 3}, {"cloth": 1, "gravel": 3}, {"cloth": 4}, {"sailcloth": 3}, {"fiber": 24}],
	"bucket": [{"bucket": 1}, {"plank": 3, "rope": 1}, {"plank": 3, "fiber": 4}],
	"rag": [{"rag": 1}, {"cloth": 1}, {"fiber": 6}, {"sailcloth": 1}],
}

var s: Squad
var on := false  # приказ «Починить пробоины» в силе
var leaks: Array = []
var chores: Array = []  # кто чем занят: {m, k, ...}
var woods := false  # леса ставили ради ремонта, после него их и разберут
var _key := []
var _said: Dictionary = {}
var _stairs := {"dir": 0, "in": [], "t": 0}
var _far := 0.0


func _init(of: Squad) -> void:
	s = of


# --- что пробито


## Пробоины судна: {at - место в осях киля, i, side, j - пролёт, борт и пояс, a, b - от и до по длине, raw - площадь, open - сколько
## ещё течёт, bag - заткнута ли мешком}. Открытый пушечный люк - не пробоина.
static func survey(y: Yard.Ship) -> Array:
	var out := []
	if y == null or y.stations.size() < 3:
		return out
	var g := Yard.gaps(y)
	g.pop_back()
	for q: Array in g:
		if q.size() < 8 or float(q[7]) < 0.012:
			continue
		var at: Vector3 = q[0]
		if y.skins.any(func(p: Build.Piece) -> bool: return p.data.form == "port" and p.data.get("open", false) and int(p.data.side) == int(q[3]) and Yard.covers(p.data, q[4]) and float(p.data.at[0]) < at.x and float(p.data.at[1]) > at.x):
			continue
		out.append({"at": at, "i": int(q[2]), "side": int(q[3]), "j": int(q[4]), "a": float(q[5]), "b": float(q[6]), "raw": float(q[7]), "open": float(q[1]),
			"bag": y.other.any(func(p: Build.Piece) -> bool: return p.data.form == "bag" and Vector3(float(p.data.x), float(p.data.y), float(p.data.z)).distance_to(at) < 0.8),
			"key": "%d.%d.%d.%d" % [int(q[2]), int(q[3]), int(q[4]), roundi(at.x * 4.0)]})
	return out


## Побито ли судно: рваные доски или мешки в борту. Недостроенный борт - не пробоина, его зашивает верфь.
static func hurt(y: Yard.Ship) -> bool:
	return y != null and (y.other.any(func(p: Build.Piece) -> bool: return p.data.form == "bag") or y.skins.any(func(p: Build.Piece) -> bool: return 1.0 in p.data.get("tips", [])))


static func boards(l: Dictionary) -> int:
	return maxi(1, roundi(float(l.raw) / BOARD + 0.2))


## Зашить пробоину: рваные концы прочь, на весь пролёт - новая доска того же дерева и цвета. inner - и вторая, изнутри.
static func patch(y: Yard.Ship, l: Dictionary, inner := false) -> bool:
	var like: Build.Piece = null
	var bd := 1e9
	for p in y.skins:
		if p.data.form != "skin" or int(p.data.side) != int(l.side):
			continue
		var d := (0.0 if Yard.covers(p.data, l.j) else 4.0) + (absf((float(p.data.at[0]) + float(p.data.at[1])) * 0.5 - (l.at as Vector3).x) if absf(float(p.data.at[0])) < 1e4 else absf(float(int(p.data.row) - int(l.j))))
		if d < bd:
			bd = d
			like = p
	var item := like.item if like else "plank"
	var coat := {}
	for k: String in ["paint", "paints", "tar"]:
		if like and like.data.has(k):
			coat[k] = like.data[k]
	if int(l.i) >= 0:
		for p in y.skins.duplicate():
			var t: Array = p.data.get("tips", [])
			if p.data.form == "skin" and int(p.data.side) == int(l.side) and Yard.covers(p.data, l.j) and 1.0 in t and (absf(float(p.data.at[1]) - float(l.a)) < 0.07 or absf(float(p.data.at[0]) - float(l.b)) < 0.07):
				y.skins.erase(p)
				Yard.drop(p, y.host)
	var done := false
	for kind: String in ["skin", "inner"] if inner and int(l.i) >= 0 else ["skin"]:
		var r := Yard.skin_at(y, l.i, float(l.side), l.j, (l.at as Vector3).x, kind) if int(l.i) >= 0 else _transom(y, l)
		if r.is_empty():
			continue
		r.data.n = maxi(1, roundi(float(r.len) * float(r.wide) / BOARD + 0.2))
		r.data.pegs = r.data.n
		if kind == "skin":
			r.data.merge(coat.duplicate(true))
		if y.host:
			y.host.attach(item, r.xf, r.size, r.data)
		else:
			G.build.add(item, r.xf, r.size, r.data, true)
		done = done or kind == "skin"
	Yard.touch()
	return done


static func _transom(y: Yard.Ship, l: Dictionary) -> Dictionary:
	var r := Yard._plan_transom(y, l.at)
	return r if r.has("data") and str(r.get("bad", "")) == "" else {}


## Мешки, которым затыкать больше нечего. Возвращает, сколько снято.
static func unbag(y: Yard.Ship) -> int:
	var left := survey(y)
	var n := 0
	for p in y.other.duplicate():
		if p.data.form != "bag":
			continue
		var at := Vector3(float(p.data.x), float(p.data.y), float(p.data.z))
		if not left.any(func(l: Dictionary) -> bool: return (l.at as Vector3).distance_to(at) < 0.8):
			y.other.erase(p)
			Yard.drop(p, y.host)
			n += 1
	if n > 0:
		Yard.touch()
	return n


# --- запас


func _camp() -> bool:
	return s.depot != Vector3.INF and (s.vessel == null or s.depot.distance_to(s.vessel.global_position) < 40.0)


func have(id: String) -> int:
	var v := s.vessel
	var n := Hold.count(v, id) if is_instance_valid(v) else 0
	if _camp():
		n += s.count(id)
	if v and (G.player.deck == v or G.player.vehicle == v):
		n += G.player.bag.have(id, false)
	return n


func _spend(need: Dictionary) -> bool:
	for id: String in need:
		if have(id) < int(need[id]):
			return false
	for id: String in need:
		var n := int(need[id])
		if is_instance_valid(s.vessel):
			var k := mini(n, Hold.count(s.vessel, id))
			if k > 0:
				Hold.take(s.vessel, id, k)
			n -= k
		if n > 0 and _camp():
			var k := mini(n, s.count(id))
			s.store[id] = s.count(id) - k
			n -= k
		if n > 0:
			G.player.bag.spend(id, n, false)
	return true


func give(id: String, n: int) -> void:
	if n > 0 and is_instance_valid(s.vessel):
		n = Hold.put(s.vessel, id, n)
	if n > 0:
		s.add(id, n)  # в трюме места нет: сложат на берегу


## Из чего выйдет эта вещь прямо сейчас: {need, new - придётся делать}. Пусто - не из чего.
func _means(id: String) -> Dictionary:
	for q: Dictionary in MAKE[id]:
		if q.keys().all(func(k: String) -> bool: return have(k) >= int(q[k])):
			return {"need": q, "new": not q.has(id)}
	return {}


func _tell(key: String, text: String, kind := "bad", every := 45000) -> void:
	if Time.get_ticks_msec() < int(_said.get(key, 0)):
		return
	_said[key] = Time.get_ticks_msec() + every
	if key != "war" and (G.folk.report.covers("stuff " + key) or G.folk.report.tell(s, "stuff " + key, Lang.up(text))):
		return
	G.say("%s: %s" % [s.word(), text], kind)


# --- приказ


## Идёт ли бой: у пушек стоят, по судну только что попали или рядом пираты.
func battle() -> bool:
	var v := s.vessel
	if s.alert == "guns":
		return true
	if not is_instance_valid(v):
		return false
	return G.folk.seas.ships.any(func(o: Variant) -> bool: return is_instance_valid(o) and o.kind == "pirate" and is_instance_valid(o.v) and not (o.v as Vehicle).sunk and (o.v as Vehicle).global_position.distance_to(v.global_position) < 110.0)


func yard() -> Yard.Ship:
	var v := s.vessel
	return Yard.ship_of(v.bilge.keel_piece) if is_instance_valid(v) and v.bilge.keel_piece else null


## Судно на киле, стоящее на берегу: его чинят с лесов.
func dry() -> Yard.Ship:
	if s.sea and is_instance_valid(s.vessel):
		return null
	var y := s.ship() if s.depot != Vector3.INF else Scaffold._near_ship(s)
	return y if y and y.host == null else null


func low(l: Dictionary) -> bool:
	var v := s.vessel
	var p := v.global_transform * v.bilge.keel_piece.xf * (l.at as Vector3)
	var w := G.water.level(p)
	return w > -900.0 and p.y < w + (0.22 if l.get("low", false) else 0.10)


func refresh(force := false) -> void:
	var v := s.vessel
	if not is_instance_valid(v) or v.bilge.keel_piece == null:
		leaks = []
		_hull_was = 0
		return
	var k := [v.get_instance_id(), v.rev]
	if k != _key or force:
		_key = k
		wrecks = broken(v)
		# Обмер борта у большого судна долгий. Внесли бочку или повесили гамак - борт прежний, мерить нечего.
		var hull := _hull(v)
		if hull != _hull_was or force:
			_hull_was = hull
			var was := {}
			for l: Dictionary in leaks:
				was[l.key] = l.get("low", false)
			leaks = survey(yard())
			for l: Dictionary in leaks:
				l.low = was.get(l.key, false)
	for l: Dictionary in leaks:
		l.low = low(l)


var _hull_was := 0


## Приметы одного корпуса: доски, люки, шпангоуты, мешки в пробоинах. Вещи и снасти сюда не входят.
static func _hull(v: Vehicle) -> int:
	var h := hash(v.get_instance_id())
	for p in v.parts:
		var form: String = p.data.get("form", "")
		if form != "" and not form in ["net", "flag", "chart"]:
			h = hash([h, p.get_instance_id(), p.data.get("open", false), p.data.get("tips", 0), p.data.get("at", 0)])
	return h


var wrecks: Array = []  # выломанные перила и двери: {k, p, i, at}, см. Adrift


static func broken(v: Vehicle) -> Array:
	var out := []
	for e: Dictionary in Adrift.rails(v):
		if e.torn:
			out.append({"k": "rail", "p": e.p, "i": e.i, "at": e.at})
	for p in v.parts:
		if p.data.has("burst"):
			for i: Variant in p.data.burst:
				out.append({"k": "door", "p": p, "i": int(i), "at": p.xf * Vector3(0, 0, float(Shaped.doors_of(p.data)[int(i)]))})
	return out


func _count_wrecks() -> String:
	var a := wrecks.filter(func(w: Dictionary) -> bool: return w.k == "rail").size()
	var b := wrecks.size() - a
	return (Lang.t("Выломано секций перил: %d") % a if a > 0 else "") + (". " if a > 0 and b > 0 else "") + (Lang.t("Сорвано дверей: %d") % b if b > 0 else "")


## Пробоины словами: сколько, где, чего и сколько нужно и есть ли это.
func note(list: Array = leaks) -> String:
	if list.is_empty() and not wrecks.is_empty() and is_same(list, leaks):
		return _count_wrecks() + Lang.t(". Нужно досок: %d, есть %d") % [wrecks.size() * 2, have("plank")]
	if list.is_empty():
		return Lang.t("Пробоин нет")
	var under := list.filter(func(l: Dictionary) -> bool: return l.get("low", false))
	var n := 0
	for l: Dictionary in list:
		n += boards(l) * (2 if l.get("low", false) else 1)
	var a := Lang.t("Пробоин: %d") % list.size()
	if not under.is_empty():
		var shut := under.filter(func(l: Dictionary) -> bool: return l.bag).size()
		a += Lang.t(", ниже воды %d, заткнуто мешками %d") % [under.size(), shut]
	return a + Lang.t(". Нужно досок: %d, есть %d") % [n, have("plank") if is_instance_valid(s.vessel) else s.count("plank")]


## Приказ команде на борту. Возвращает ответ.
func order() -> String:
	refresh(true)
	if on:
		on = false
		return Lang.t("Отставить ремонт")
	if leaks.is_empty():
		return Lang.t("Чинить нечего: пробоин нет")
	if battle():
		return Lang.t("Не время: под огнём за борт не полезем. Ниже воды заткнём мешками, остальное после боя")
	var up := leaks.filter(func(l: Dictionary) -> bool: return not l.low)
	var under := leaks.filter(func(l: Dictionary) -> bool: return l.low)
	var no := shoal() if not under.is_empty() else ""
	if up.is_empty() and no != "":
		return no
	on = true
	_said.clear()
	var a := ""
	if not up.is_empty():
		a = Lang.t("Вывешиваем качели, чиним на ходу") if s.go else Lang.t("Вывешиваем качели, чиним с них")
	if not under.is_empty():
		a += (". " if a != "" else "") + (no if no != "" else Lang.t("Ниже воды чиним вброд: доска снаружи, доска изнутри"))
	return a + ". " + note()


## Достать ли до подводных пробоин вброд. Пусто - достать, иначе почему нет.
func shoal() -> String:
	var v := s.vessel
	if v.draft() > WADE and not v.stuck:
		return Lang.t("Осадка %s м, а вброд достаём до %s м: ниже воды чинить только на стапеле") % [G.fmt(v.draft()), G.fmt(WADE)] + ". " + _bags()
	if not v.moored and not v.stuck:
		return Lang.t("Ниже воды чинят на мелководье: подведи судно к берегу и отдай якорь")
	for l: Dictionary in leaks:
		if l.low and _bed(v, l).is_empty():
			return Lang.t("Здесь глубоко, вброд до пробоины не достать: нужна глубина до %s м или стапель") % G.fmt(WADE) + ". " + _bags()
	return ""


## Чем живо судно, пока до пробоин не достать: держат ли мешки, чего нет и что делают люди.
func _bags() -> String:
	var v := s.vessel
	var under := leaks.filter(func(l: Dictionary) -> bool: return l.low)
	var shut := under.filter(func(l: Dictionary) -> bool: return l.bag).size()
	var a := Lang.t("Мешки держат")
	if shut < under.size():
		a = Lang.t("Затыкаем мешками: готово %d из %d") % [shut, under.size()] if not _means("sandbag").is_empty() or _count("plug") > 0 else Lang.t("Заткнуть нечем: нужны мешки с песком, а нет ни мешков, ни ткани, ни волокна")
	if v.water < DRY:
		return a
	if _pumps(v) != null or not _means("bucket").is_empty() or _count("pail") > 0:
		return a + ". " + Lang.t("Воду откачиваем")
	return a + ". " + Lang.t("Черпать нечем: нужно ведро, или три доски и верёвка на новое")


## Где стоять на дне снаружи у пробоины: {at - в мире}. Пусто - глубоко или не достать.
func _bed(v: Vehicle, l: Dictionary) -> Dictionary:
	var k := v.global_transform * v.bilge.keel_piece.xf
	var p := k * (l.at as Vector3)
	var out := (k.basis.z * float(l.side) if int(l.side) != 0 else -k.basis.x) * Vector3(1, 0, 1)
	for far: float in [0.75, 1.0, 1.4]:
		var q := p + out.normalized() * far
		q.y = G.world.top(q.x, q.z)
		var w := G.world.water_level(q.x, q.z)
		if w > -900.0 and w - q.y > WADE + 0.12:
			continue
		if p.y - q.y < 2.1 and p.y - q.y > -0.4:
			return {"at": q}
	return {}


# --- раз в секунду


func tick() -> void:
	var v := s.vessel
	for j: Dictionary in chores.duplicate():
		var q := s.person(j.m)
		if q == null or not q.brain is Mate or not is_same((q.brain as Mate).chore, j) or not is_instance_valid(v):
			drop(j)
		elif Time.get_ticks_msec() - int(j.seen) > 6000:
			_end(q.brain, q, j)  # увели под стражу или на берег: течь ждёт других рук
	if not is_instance_valid(v) or v.sunk or v.lost or s.breaker.on():
		return  # судно бросают: не до ремонта
	refresh()
	_idle = 0.0 if not chores.is_empty() else _idle + 1.0
	if _idle > 3.0 and not _rungs.is_empty():
		_unlean()
	if on and leaks.is_empty() and chores.is_empty():
		on = false
		G.say(Lang.t("%s: пробоины заделаны, борт цел") % s.word(), "ok")
	if on and battle() and chores.any(func(j: Dictionary) -> bool: return j.k in ["hang", "pass"]):
		_tell("war", Lang.t("бросаем ремонт, все на борт!"))
	if s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null):
		_unseen(v)


## Игрок далеко и людей не видно: то же самое по часам.
func _unseen(v: Vehicle) -> void:
	_far += 1.0
	var n := mini(s.mates.size(), 6)
	if n == 0:
		return
	var under := leaks.filter(func(l: Dictionary) -> bool: return l.low and _gushes(l))
	if not under.is_empty() and _far > 12.0:
		_far = 0.0
		var w := _means("sandbag")
		if not w.is_empty() and _spend(w.need):
			_lay_bag(under[0])
	elif v.water > 0.0 and not _means("bucket").is_empty():
		_scoop(v, n * PAIL / 16.0)


## Вычерпать из самого залитого отсека. Отдаёт, сколько вышло.
func _scoop(v: Vehicle, n: float) -> float:
	var r := _wet(v)
	if r.is_empty():
		return 0.0
	var k := minf(n, float(r.water))
	r.water = float(r.water) - k
	if float(r.water) < DRY:
		r.water = 0.0
	v.bilge.total(v)
	return k


static func _wet(v: Vehicle) -> Dictionary:
	var best := {}
	for r in v.bilge.rooms:
		if float(r.water) > 0.0 and (best.is_empty() or float(r.water) > float(best.water)):
			best = r
	return best


# --- кому что делать


static var DOES: Dictionary = Lang.deep({"plug": "несёт мешок к течи", "pail": "носит воду вёдрами", "wipe": "собирает воду тряпкой", "pump": "качает помпу", "hang": "чинит борт с качелей", "pass": "подаёт доски за борт", "wade": "чинит борт вброд", "prop": "подпирает доску изнутри", "join": "чинит перила и двери"})


static func word(j: Dictionary) -> String:
	return DOES.get(str(j.k), Breaker.DOES.get(str(j.k), ""))


## Главный вход: зовёт Mate, когда человек на борту. true - занят борьбой за судно, прочее подождёт.
func hand(mind: Mate, q: Person, dt: float) -> bool:
	if not mind.chore.is_empty() and (mind.chore.k in Strip.MINE or mind.chore.k == "coat"):
		return false  # разбирает судно, дело недолгое
	if mind.chore.is_empty():
		if leaks.is_empty() and wrecks.is_empty() and mind.ship.water < DRY:
			return false
		mind.ask -= dt
		if mind.ask > 0.0:
			return false
		mind.ask = 0.7
		mind.chore = _assign(mind, q)
		if mind.chore.is_empty():
			return false
		mind.chore.m = mind.m
		chores.append(mind.chore)
	var j := mind.chore
	j.seen = Time.get_ticks_msec()
	mind.stride = 0.0
	mind.task = ""
	mind.tool = ""
	q.state = "idle"
	match str(j.k):
		"plug":
			_plug(mind, q, j, dt)
		"pail":
			_pail(mind, q, j, dt)
		"wipe":
			_wipe(mind, q, j, dt)
		"pump":
			_pump(mind, q, j, dt)
		"hang":
			_hang(mind, q, j, dt)
		"pass":
			_pass(mind, q, j, dt)
		"wade":
			_wade(mind, q, j, dt)
		"prop":
			_prop(mind, q, j, dt)
		"join":
			_join(mind, q, j, dt)
	if j.get("done", false):
		_end(mind, q, j)
	return true


func _end(mind: Mate, q: Person, j: Dictionary) -> void:
	drop(j)
	mind.chore = {}
	mind.ask = 0.1
	mind._goal = {}
	mind._path = []
	q._load.visible = false
	q.tip = 0.0


## Дело брошено: материал и вёдра назад, качели вверх, место у трапа свободно.
func drop(j: Dictionary) -> void:
	chores.erase(j)
	for id: String in j.get("held", {}):
		give(id, int(j.held[id]))
	j.held = {}
	(_stairs["in"] as Array).erase(j)
	for k: String in ["swing", "parcel"]:
		if j.has(k) and is_instance_valid(j[k]):
			(j[k] as Node).queue_free()
			j.erase(k)


func _count(k: String) -> int:
	return chores.filter(func(j: Dictionary) -> bool: return j.k == k).size()


func _taken(l: Dictionary) -> bool:
	return chores.any(func(j: Dictionary) -> bool: return j.has("leak") and j.leak.key == l.key and j.k in ["plug", "hang", "wade"])


func _assign(mind: Mate, q: Person) -> Dictionary:
	var v := mind.ship
	var role := str(mind.m.role)
	if v != s.vessel or mind.m.get("out", false) or role == "helm" and s.go or role == "helm" and G.player.vehicle != v and not v.moored or v.bilge.keel_piece == null:
		return {}
	var war := battle()
	if war and role in ["gun", "guard"] and s.mates.size() > 3:
		return {}  # у пушек свои руки нужны
	# Течь: сперва мешок, вода потом.
	for l: Dictionary in leaks:
		if l.low and _gushes(l) and not _taken(l) and not chores.any(func(j: Dictionary) -> bool: return j.k == "plug" and (j.leak.at as Vector3).distance_to(l.at) < 0.8):
			var w := _means("sandbag")
			if w.is_empty():
				_tell("bag", Lang.t("течь нечем заткнуть: нужны мешки с песком, а нет ни мешков, ни ткани, ни волокна"))
				break
			if _spend(w.need):
				return {"k": "plug", "leak": l, "held": {"sandbag": 1}, "new": w.new, "p": "store"}
	if v.water >= DRY:
		if v.water > 0.10 and _count("pump") == 0 and _pumps(v) != null:
			return {"k": "pump", "held": {}}
		var most := clampi(ceili(v.water * 4.0), 1, 2 if war else clampi(s.mates.size() - 1, 1, 7))
		var wet := v.water > 0.045
		if _count("pail") + _count("wipe") < (most if wet else 1):
			var id := "bucket" if wet else "rag"
			var w := _means(id)
			if w.is_empty() and not wet and not _means("bucket").is_empty():
				id = "bucket"  # тряпки нет: последние капли тоже ведром
				w = _means(id)
			if w.is_empty() and _count("pail") + _count("wipe") > 0:
				pass  # все вёдра в деле
			elif w.is_empty():
				_tell(id, Lang.t("воду нечем черпать: нужно ведро, или три доски и верёвка на новое") if wet else Lang.t("остаток воды нечем собрать: нужна тряпка, ткань или волокно"))
			elif _spend(w.need):
				return {"k": "pail" if id == "bucket" else "wipe", "held": {id: 1}, "new": w.new, "p": "store", "no": _place()}
	if not wrecks.is_empty() and not war and q.state != "sleep" and not Battery.rough() and _count("join") < 2:
		# Перила и двери чинят без приказа: дело палубное, за борт лезть не нужно.
		for w: Dictionary in wrecks:
			if not chores.any(func(j: Dictionary) -> bool: return j.k == "join" and is_same(j.w, w)):
				if _spend({"plank": 2}):
					return {"k": "join", "w": w, "held": {"plank": 2}, "p": "store"}
				_tell("join", Lang.t("перила и двери чинить нечем: нужны доски"))
				break
	if not on or war or q.state == "sleep":
		return {}
	# Напарник тому, кто уже за бортом.
	for j: Dictionary in chores:
		if j.k == "hang" and not j.has("mate"):
			j.mate = true
			return {"k": "pass", "held": {}, "with": j}
		if j.k == "wade" and not j.has("mate"):
			j.mate = true
			return {"k": "prop", "held": {}, "with": j}
	var free := leaks.filter(func(l: Dictionary) -> bool: return not _taken(l))
	for l: Dictionary in free:
		if not l.low and _count("hang") < 2 and not chores.any(func(j: Dictionary) -> bool: return j.k == "hang" and absf((j.leak.at as Vector3).x - (l.at as Vector3).x) < 2.4 and int(j.leak.side) == int(l.side)):
			var got := _planks(l, 1)
			return {"k": "hang", "leak": l, "held": got, "p": "rail"} if not got.is_empty() else {}
	if free.any(func(l: Dictionary) -> bool: return l.low) and shoal() == "" and _count("wade") < 2:
		for l: Dictionary in free:
			if l.low:
				var got := _planks(l, 2)
				return {"k": "wade", "leak": l, "held": got, "p": "rail"} if not got.is_empty() else {}
	return {}


## Своё место у воды и у борта: первое, что никем не занято.
func _place() -> int:
	var n := 0
	while chores.any(func(j: Dictionary) -> bool: return int(j.get("no", -1)) == n):
		n += 1
	return n


func _planks(l: Dictionary, k: int) -> Dictionary:
	var n := boards(l) * k
	if _spend({"plank": n}):
		return {"plank": n}
	_tell("plank", Lang.t("досок не хватает: нужно %d, есть %d") % [n, have("plank")])
	return {}


static func _pumps(v: Vehicle) -> Build.Piece:
	for p in v.parts:
		if p.item == "pump":
			return p
	return null


# --- дорога по судну


## Что под ногами в этом месте: настил, а под ним, если высоко, дно трюма. x, z - в осях судна, y - от какой высоты вниз.
static func ground(v: Vehicle, x: float, z: float, y: float) -> float:
	var best := -1e9
	for l: Dictionary in Berth.levels(v):
		var w: Array = l.wide.get(floori(z / 0.25), [])
		if not w.is_empty() and x > float(w[0]) - 0.1 and x < float(w[1]) + 0.1 and float(l.y) <= y + 0.3:
			best = maxf(best, float(l.y))
	var hold := 1e9
	var bd := 1e9
	for i in v._cols.size() / 5:
		var d := Vector2(v._cols[i * 5] - x, v._cols[i * 5 + 1] - z).length_squared()
		if d < bd:
			bd = d
			hold = v._cols[i * 5 + 2]
	if hold > 1e8:
		return best if best > -1e8 else 0.0
	return maxf(best, hold + 0.03)


static var _holes := {}


## Просветы в палубах, через которые лазают: at - где стоит человек на краю, n - от лестницы к нему, own - лестница там своя.
static func openings(v: Vehicle) -> Array:
	var was: Array = _holes.get(v.get_instance_id(), [])
	if not was.is_empty() and int(was[0]) == v.deck_rev:
		return was[1]
	var out := []
	var rects := []
	var masts := []
	for p in v.parts:
		var form: String = p.data.get("form", "")
		if p.item == "ladder" and p.data.has("tilt"):
			# Наклонная: лезут с той стороны, куда она спускается, а к верху подходят с другой - там нет поручня.
			var head := p.xf * Vector3(0, p.size.y * 0.5, 0)
			var run := (p.xf * Vector3(0, -p.size.y * 0.5, 0) - head) * Vector3(1, 0, 1)
			var n := run.normalized() if run.length() > 0.05 else (p.xf.basis.z * Vector3(1, 0, 1)).normalized()
			out.append({"at": head + n * 0.38, "n": n, "own": true, "in": head - n * 0.5})
		elif p.item == "ladder":
			var n := (p.xf.basis.z * Vector3(1, 0, 1)).normalized()
			out.append({"at": p.xf.origin + n * 0.38 + Vector3(0, p.size.y * 0.5, 0), "n": n, "own": true})
		elif form == "mast" or p.item == "mast":
			masts.append(p.xf.origin)
		elif form == "deck" or form == "" and p.fix == "" and p.item in ["plank", "plank_dark"] and p.xf.basis.y.y > 0.95:
			var e: Array = p.data.get("e", [])
			var lo := Vector3.INF
			var hi := -Vector3.INF
			for i in maxi(e.size() / 3, 4):
				var h := p.size * 0.5
				var q := p.xf * (Vector3(e[i * 3], e[i * 3 + 1], e[i * 3 + 2]) if not e.is_empty() else Vector3(h.x if i & 1 else -h.x, 0, h.z if i & 2 else -h.z))
				lo = lo.min(q)
				hi = hi.max(q)
			rects.append([lo, hi, p.xf.origin.y])
	for l: Dictionary in Berth.levels(v):
		var y := float(l.y)
		if out.any(func(o: Dictionary) -> bool: return o.own and absf(o.at.y - y) < 0.6):
			continue
		var shut := {}
		for r: Array in rects:
			if absf(float(r[2]) - y) < 0.45 and r[0].x < 0.18 and r[1].x > -0.18:
				for c in range(floori(r[0].z / 0.25 + 0.2), ceili(r[1].z / 0.25 - 0.2)):
					shut[c] = true
		var cells: Array = (l.wide.keys() as Array).filter(func(c: int) -> bool: return not shut.has(c))
		cells.sort()
		var from := 0
		for i in cells.size():
			if i + 1 < cells.size() and int(cells[i + 1]) == int(cells[i]) + 1:
				continue
			var a := int(cells[from]) * 0.25
			var b := int(cells[i]) * 0.25 + 0.25
			from = i + 1
			if b - a > 0.45 and not masts.any(func(m: Vector3) -> bool: return absf(m.z - (a + b) * 0.5) < 0.35):
				out.append({"at": Vector3(0, y, minf(a + 0.42, (a + b) * 0.5)), "n": Vector3.BACK, "own": false})
	_holes[v.get_instance_id()] = [v.deck_rev, out]
	return out


## Лаз в палубе на этой высоте, что ближе к z. Нет ни трапа, ни просвета - у сетки люка или посередине.
static func shaft(v: Vehicle, z: float, y: float) -> Dictionary:
	var best := {}
	for o: Dictionary in openings(v):
		if absf(o.at.y - y) < 0.6 and (best.is_empty() or absf(o.at.z - z) < absf(best.at.z - z)):
			best = o
	if best.is_empty():
		best = {"at": Vector3(0, y, 0), "n": Vector3.BACK, "own": true}
		var bd := 1e9
		for p in v.parts:
			if p.data.get("form", "") == "grate" and absf(p.xf.origin.y - y) < 0.6 and absf(p.xf.origin.z - z) < bd:
				bd = absf(p.xf.origin.z - z)
				best.at = Vector3(p.xf.origin.x, y, p.xf.origin.z)
	return best


## Лаз на верхнюю из палуб с просветом.
static func hatch(v: Vehicle, z: float) -> Vector3:
	var y := -1e9
	for o: Dictionary in openings(v):
		y = maxf(y, float(o.at.y))
	return shaft(v, z, y if y > -1e8 else 0.0).at * Vector3(1, 0, 1)


## Дорога по судну: по ярусу - вдоль прохода, между ярусами - через лаз каждой палубы по пути.
static func route(v: Vehicle, a: Vector3, b: Vector3) -> Array:
	var lane := 0.42 if a.x + b.x >= 0.0 else -0.42
	if absf(a.y - b.y) < 0.75:
		if Vector2(a.x - b.x, a.z - b.z).length() < 1.8:
			return [b]
		return Berth.clear(v, a, [Vector3(lane, a.y, a.z), Vector3(lane, b.y, b.z), b])
	var up := b.y > a.y
	var mid := []
	for l: Dictionary in Berth.levels(v):
		if float(l.y) > minf(a.y, b.y) + 0.5 and float(l.y) < maxf(a.y, b.y) + 0.3:
			mid.append(float(l.y))
	if mid.is_empty():
		mid.append(maxf(a.y, b.y))
	if not up:
		mid.reverse()
	var out := []
	var at := a
	for i in mid.size():
		var o := shaft(v, (at.z + b.z) * 0.5, mid[i])
		var h: Vector3 = o.at
		var to: float = b.y if i == mid.size() - 1 else mid[i] if up else mid[i + 1]
		if Vector2(at.x - h.x, at.z - h.z).length() > 1.4:
			out.append(Vector3(lane, at.y, at.z))
		if not up and o.has("in"):
			out.append(Vector3(o["in"].x, at.y, o["in"].z))
		out.append_array([Vector3(h.x, at.y, h.z), Vector3(h.x, to, h.z)])
		at = Vector3(h.x, to, h.z)
		if up and o.has("in"):
			at = Vector3(o["in"].x, to, o["in"].z)
			out.append(at)
	if Vector2(b.x - at.x, b.z - at.z).length() > 1.4:
		out.append(Vector3(lane, b.y, b.z))
	out.append(b)
	return Berth.clear(v, a, out)


var _rungs := {}  # приставные трапы, что спустили в люки на время работ
var _idle := 0.0


## В люке нет своего трапа - ставят приставной: две тетивы и перекладины, от настила внизу до палубы и выше, чтобы держаться.
func _lean(v: Vehicle, o: Dictionary, low: float, top: float) -> void:
	if o.own:
		return
	var key := "%d %.1f %.1f" % [v.get_instance_id(), o.at.y, o.at.z]
	if _rungs.has(key) and is_instance_valid(_rungs[key]):
		return
	var n: Vector3 = o.n
	var tall := top - low + 0.55
	var q := Shaped.Soup.new()
	for x: float in [-0.24, 0.24]:
		Props.bar(q, Vector3(x, 0.0, 0), Vector3(x, tall, 0), 0.030, 0.022, Shaped.BOARD, 12.0)
	for i in int((tall - 0.12) / 0.29):
		Props.bar(q, Vector3(-0.25, 0.24 + i * 0.29, 0.012), Vector3(0.25, 0.24 + i * 0.29, 0.012), 0.022, 0.016, Shaped.BOARD * 0.92, 12.0)
	var m := MeshInstance3D.new()
	m.mesh = Shaped.to_mesh(q)
	m.material_override = G.mat("solid")
	Shade.cast(m, true)
	v.add_child(m)
	m.transform = Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), Vector3(o.at.x, low, o.at.z) - n * 0.38)
	_rungs[key] = m
	G.snd.any("creak", 3, m.global_position, -10.0)


func _unlean() -> void:
	for m: Variant in _rungs.values():
		if is_instance_valid(m):
			m.queue_free()
	_rungs.clear()


## Идти по судну к месту. На трапе - в одну сторону и с просветом, встречные ждут. true - уже там.
func _go(mind: Mate, q: Person, j: Dictionary, dt: float, at: Vector3, yaw: float, sp := 1.7) -> bool:
	if not j.has("goal") or (j.goal as Vector3).distance_to(at) > 0.12:
		j.goal = at
		j.path = route(mind.ship, mind.post.at, at)
		(_stairs["in"] as Array).erase(j)
	return _along(mind, q, j, dt, yaw, sp)


func _along(mind: Mate, q: Person, j: Dictionary, dt: float, yaw: float, sp := 1.7) -> bool:
	var path: Array = j.path
	if path.is_empty():
		(_stairs["in"] as Array).erase(j)
		mind.post.yaw = lerp_angle(float(mind.post.yaw), yaw, 1.0 - exp(-dt * 9.0))
		return true
	var p: Vector3 = mind.post.at
	var v := (path[0] as Vector3) - p
	var steep: bool = absf(v.y) > 0.5 and absf(v.y) > Vector2(v.x, v.z).length() * 1.2 and not j.get("free", false)
	var crowd: Array = _stairs["in"]
	# Кто на трапе, тот отмечается каждый шаг. Дело бросили, человека увели или сбили с ног - лаз за ним не держат.
	var beat := Time.get_ticks_msec()
	j.beat = beat
	for k in range(crowd.size() - 1, -1, -1):
		if beat - int((crowd[k] as Dictionary).get("beat", 0)) > 3000:
			crowd.remove_at(k)
	var next: Vector3 = path[1] if path.size() > 1 else path[0]
	var hole: bool = not steep and not j.get("free", false) and absf(next.y - (path[0] as Vector3).y) > 0.5 and Vector2(next.x - (path[0] as Vector3).x, next.z - (path[0] as Vector3).z).length() < 0.2
	j.erase("queue")
	if (steep or hole and Vector2(v.x, v.z).length() < 1.05) and not j in crowd:
		var dir := 1 if (v.y if steep else next.y - (path[0] as Vector3).y) > 0.0 else -1
		var now := Time.get_ticks_msec()
		if not crowd.is_empty() and (int(_stairs.dir) != dir or now - int(_stairs.t) < int(2100.0 / maxf(Engine.time_scale, 0.1))):
			mind.task = "wait"
			q.state = "work"
			j.queue = true
			return false
		crowd.append(j)
		j.shaft = Vector2((path[0] as Vector3).x, (path[0] as Vector3).z)
		_stairs.dir = dir
		_stairs.t = now
		var far: Vector3 = path[0] if steep else next
		var o := shaft(mind.ship, far.z, maxf(p.y, far.y))
		_lean(mind.ship, o, minf(p.y, far.y), float(o.at.y))
	if not steep and j in crowd and not hole and Vector2(p.x, p.z).distance_to(j.get("shaft", Vector2.ZERO)) > 0.7:
		crowd.erase(j)  # отошёл от лаза: следующий
	var who := _blocked(mind, j, v) if not steep else {}
	if not who.is_empty():
		j.hold = float(j.get("hold", 0.0)) + dt
		if float(j.hold) < 1.2 or hole and who.get("queue", false) and not j in crowd:
			mind.task = "wait"
			q.state = "work"
			j.queue = hole and who.get("queue", false)
			return false
	elif float(j.get("hold", 0.0)) > 0.0:
		j.hold = maxf(0.0, float(j.hold) - dt * 0.5)
	sp = sp * (0.6 if steep else 1.0) * clampf(Squad.zeal(mind.m), 0.6, 1.0)
	mind.stride = 0.0 if steep else sp
	q.state = "work" if steep else "walk"
	if steep:
		# По трапу лезут лицом к нему, перебирая перекладины.
		mind.task = "climb"
		mind.post.yaw = lerp_angle(float(mind.post.yaw), _face(-(shaft(mind.ship, p.z, maxf(p.y, (path[0] as Vector3).y)).n as Vector3)), 1.0 - exp(-dt * 9.0))
	var step := sp * dt
	if v.length() <= step:
		mind.post.at = path[0]
		path.pop_front()
	else:
		mind.post.at = p + v.normalized() * step
	if Vector2(v.x, v.z).length() > 0.05:
		mind.post.yaw = lerp_angle(float(mind.post.yaw), atan2(-v.x, -v.z), 1.0 - exp(-dt * 9.0))
	return false


## Стоит ли кто-то прямо на дороге: пропускают, но не дольше пары секунд.
func _blocked(mind: Mate, j: Dictionary, v: Vector3) -> Dictionary:
	var me: Vector3 = mind.post.at
	var go := Vector3(v.x, 0, v.z).normalized()
	for o: Dictionary in chores + s.stock.jobs:
		if is_same(o, j) or not o.has("m"):
			continue
		var q := s.person(o.m)
		if q == null or (q.brain as Mate).post.is_empty():
			continue
		var d: Vector3 = (q.brain as Mate).post.at - me
		if absf(d.y) < 0.8 and Vector2(d.x, d.z).length() < 0.62 and Vector3(d.x, 0, d.z).normalized().dot(go) > 0.55 and (o.get("queue", false) or _turn(o) < _turn(j)):
			return o
	return {}


## Кто раньше взялся, тот и идёт первым.
func _turn(j: Dictionary) -> int:
	var i := chores.find(j)
	return i if i >= 0 else chores.size() + s.stock.jobs.find(j)


## Держать это на плече или в руках.
func _bear(q: Person, kind: String) -> void:
	q._carry(kind)


## Ящик, где лежит эта вещь, а нет такого - у люка на палубе.
func _store(v: Vehicle, from: Vector3) -> Vector3:
	var best := Vector3.INF
	for p in v.parts:
		if p.fix == "lashed" and p.data.has("st") and Cargo.is_cargo(p.data.st.id) and not Stock.has(p.data.st.id):
			var o := p.xf.origin
			if best == Vector3.INF or o.distance_to(from) < best.distance_to(from):
				best = o
	if best == Vector3.INF:
		var h := hatch(v, from.z)
		return Vector3(h.x, ground(v, h.x, h.z, from.y), h.z + 0.6)
	var x := best.x - signf(best.x) * 0.75
	return Vector3(x, ground(v, x, best.z, best.y + 0.4), best.z)


func _work(mind: Mate, q: Person, j: Dictionary, dt: float, what: String, t: float) -> bool:
	q.state = "work"
	mind.task = what
	j.t = float(j.get("t", 0.0)) + dt * clampf(s.pace(mind.ship), 0.6, 1.3)
	if float(j.t) < t:
		return false
	j.t = 0.0
	return true


static func _face(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


## Место пробоины в осях судна.
static func _spot(v: Vehicle, l: Dictionary) -> Vector3:
	return v.bilge.keel_piece.xf * (l.at as Vector3)


## Куда наружу от борта у этой пробоины.
static func _outward(v: Vehicle, l: Dictionary) -> Vector3:
	var b := v.bilge.keel_piece.xf.basis
	return ((b.z * float(l.side) if int(l.side) != 0 else -b.x) * Vector3(1, 0, 1)).normalized()


# --- ниже воды: мешок


## Достать мешок (или сшить и набить), отнести к течи, заложить.
func _plug(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var l: Dictionary = j.leak
	if not leaks.any(func(o: Dictionary) -> bool: return o.key == l.key):
		j.done = true
		return
	match str(j.p):
		"store":
			if not j.has("box"):
				j.box = _store(v, mind.post.at)
			if _go(mind, q, j, dt, j.box, 0.0, 2.4) and _work(mind, q, j, dt, "sew" if j.new else "lift", 4.0 if j.new else 0.8):
				j.p = "hole"
		"hole":
			_bear(q, "sandbag")
			var o := _outward(v, l)
			var at := _spot(v, l) - o * 0.72
			at.y = ground(v, at.x, at.z, _spot(v, l).y + 0.1)
			if _go(mind, q, j, dt, at, _face(o), 2.0):
				j.p = "lay"
		"lay":
			_bear(q, "")
			mind.post.yaw = _face(_outward(v, l))
			if not j.has("parcel"):
				j.parcel = G.model("sandbag", v)
			# Мешок опускают из рук к дыре и вминают коленом и руками.
			var o := _outward(v, l)
			var u := smoothstep(0.0, 0.8, float(j.get("t", 0.0)))
			var push := sin(float(j.get("t", 0.0)) * 9.0) * 0.02 * u
			(j.parcel as Node3D).transform = Transform3D(Basis(Vector3.UP.cross(o), Vector3.UP, o) * Basis(Vector3.RIGHT, 0.6 * sin(u * PI)), (mind.post.at + o * 0.42 + Vector3(0, 0.75, 0)).lerp(_spot(v, l) - o * 0.16 - Vector3(0, 0.28, 0), u) + o * push)
			if _work(mind, q, j, dt, "stuff", 2.2):
				(j.parcel as Node).queue_free()
				j.erase("parcel")
				(j.held as Dictionary).erase("sandbag")
				if not _lay_bag(l):
					give("sandbag", 1)
				j.done = true


func _lay_bag(l: Dictionary) -> bool:
	var y := yard()
	if y == null:
		return false
	var r := Yard._plan_bag(y, l.at)
	if not r.has("data"):
		return false
	r.data.tight = 1  # заложено с толком и законопачено: почти не сочится
	s.vessel.attach("sandbag", r.xf, r.size, r.data)
	Yard.touch()
	refresh(true)
	var p := s.vessel.global_transform * _spot(s.vessel, l)
	G.snd.any("splash", 3, p, -8.0)
	Fx.burst(p, Color("cdb78a"), 10, 1.2, 0.05)
	if not leaks.any(func(o: Dictionary) -> bool: return o.low and _gushes(o)):
		_tell("shut", Lang.t("течь заткнули мешками, откачиваем воду"), "ok", 8000)
	return true


# --- перила и двери


func _join(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var w: Dictionary = j.w
	if not w.p in v.parts:
		j.done = true
		refresh(true)
		return
	var at: Vector3 = w.at
	var out := Vector3(signf(at.x), 0, 0) if w.k == "rail" and absf(at.x) > 0.6 else Vector3(0, 0, 1.0 if (mind.post.at as Vector3).z < at.z else -1.0)
	match str(j.p):
		"store":
			if not j.has("box"):
				j.box = _store(v, mind.post.at)
			if _go(mind, q, j, dt, j.box, 0.0, 2.0) and _work(mind, q, j, dt, "lift", 0.8):
				j.p = "bear"
		"bear":
			_bear(q, "plank")
			if not j.has("by"):
				var by := at - out * 0.62
				by.y = ground(v, by.x, by.z, at.y + 0.3)
				j.by = by
			if _go(mind, q, j, dt, j.by, _face(out), 1.6):
				_bear(q, "")
				j.p = "nail"
				j.hit = 0.0
		"nail":
			mind.tool = Folk.arm(q.village, "hammer")
			mind.post.yaw = _face(out)
			j.hit = float(j.hit) - dt
			if float(j.hit) <= 0.0:
				j.hit = 0.75
				var p := v.global_transform * at
				G.snd.at("nail", p, -6.0)
				Fx.burst(p, Color("e3b878"), 4, 1.0, 0.03)
			if _work(mind, q, j, dt, "nail", 5.0):
				j.held = {}
				if w.k == "rail":
					Adrift.mend_rail(v, w.p, w.i)
				else:
					Adrift.mend_door(v, w.p, w.i)
				refresh(true)
				j.done = true


# --- вода: вёдрами и тряпкой


## Где черпать: самое низкое место залитого отсека, люди - рядком, не на одном пятачке.
func _pool(v: Vehicle, no: int) -> Vector3:
	var r := _wet(v)
	if r.is_empty():
		return Vector3.INF
	var h := hatch(v, 0.0)
	var best := Vector3.INF
	var bs := 1e9
	for i: int in r.cols:
		var c := Vector3(v._cols[i * 5], v._cols[i * 5 + 2], v._cols[i * 5 + 1])
		var k := c.y * 3.0 + absf(c.x) + absf(c.z - h.z) * 0.25
		if k < bs:
			bs = k
			best = c
	if best == Vector3.INF:
		return best
	var busy: Array = chores.filter(func(j: Dictionary) -> bool: return j.k == "plug").map(func(j: Dictionary) -> Vector3: return _spot(v, j.leak) - _outward(v, j.leak) * 0.72)
	var floor_ := ground(v, best.x, best.z, best.y + 1.0)
	var dip := {}
	if floor_ > best.y + 0.25 and (v.global_transform * Vector3(best.x, floor_, best.z)).y > float(r.level) - 0.02:
		dip = shaft(v, best.z, floor_)  # вода уже под настилом: черпают у просвета, с двух сторон
	var q := Vector3.INF
	for k in range(no, no + 6):
		if dip.is_empty():
			var z := clampf(best.z + ((k + 1) / 2) * 0.75 * (1.0 if k % 2 else -1.0), best.z - 2.4, best.z + 2.4)
			q = Vector3(best.x, ground(v, best.x, z, best.y + 1.0), z)
		else:
			q = Vector3(dip.at.x + (0.66 if k % 2 else -0.66), floor_, float(dip.at.z) + [0.0, 0.62, -0.62][(k / 2) % 3])
		if not busy.any(func(b: Vector3) -> bool: return Vector2(b.x - q.x, b.z - q.z).length() < 0.8):
			break
	return q


## Место у борта на верхней палубе: оттуда льют за борт.
static func rail(v: Vehicle, z: float, side: float) -> Vector3:
	var all := Berth.levels(v)
	var c := floori(z / 0.25)
	for i in range(all.size() - 1, -1, -1):
		var w: Array = all[i].wide.get(c, [])
		if not w.is_empty() and float(w[1]) - float(w[0]) > 0.9:
			return Vector3((float(w[1]) - 0.36) if side > 0.0 else (float(w[0]) + 0.36), float(all[i].y), z)
	return Vector3(side * v._wide * 0.28, ground(v, 0.0, z, 9.0), z)


func _pail(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	match str(j.p):
		"store":
			mind.tool = "" if j.new else "bucket"
			if not j.has("box"):
				j.box = _store(v, mind.post.at)
			if _go(mind, q, j, dt, j.box, 0.0, 2.4) and _work(mind, q, j, dt, "build" if j.new else "lift", 4.0 if j.new else 0.6):
				j.p = "down"
		"down":
			mind.tool = "bucket"
			if v.water < DRY or float(j.get("load", 0.0)) <= 0.0 and v.water < 0.03 and not _means("rag").is_empty():
				j.done = true  # остались лужи: это тряпкой
				return
			if not j.has("pool"):
				j.pool = _pool(v, int(j.no))
			if j.pool == Vector3.INF:
				j.done = true
			elif _go(mind, q, j, dt, j.pool, _face(Vector3(-signf((j.pool as Vector3).x), 0, 0)) if absf((j.pool as Vector3).x) > 0.4 else 0.0, 1.9):
				j.p = "fill"
		"fill":
			mind.tool = "bucket"
			if _work(mind, q, j, dt, "lift", 1.1):
				j.load = _scoop(v, PAIL if _means("rag").is_empty() else minf(PAIL, maxf(v.water - 0.016, 0.001)))  # лужу ведром не взять
				j.erase("pool")
				G.snd.any("splash", 3, q.global_position, -13.0)
				j.p = "up"
		"up":
			mind.tool = "bucket_water"
			if not j.has("rail"):
				var h := hatch(v, (mind.post.at as Vector3).z)
				var no := int(j.no)
				j.rail = rail(v, h.z + 0.7 + (no / 2) * 0.8, 1.0 if no % 2 else -1.0)
			var out := Vector3(signf((j.rail as Vector3).x), 0, 0)
			if _go(mind, q, j, dt, j.rail, _face(out), 1.5):
				j.p = "pour"
		"pour":
			mind.tool = "bucket_water" if float(j.get("t", 0.0)) < 0.55 else "bucket"
			q.tip = smoothstep(0.25, 0.60, float(j.get("t", 0.0))) * (1.0 - smoothstep(1.0, 1.3, float(j.get("t", 0.0))))
			var out := Vector3(signf((j.rail as Vector3).x), 0, 0)
			mind.post.yaw = _face(out)
			_stream(v, j, (j.rail as Vector3) + out * 0.80 + Vector3(0, 1.15, 0), out, 0.45, 0.95)
			if _work(mind, q, j, dt, "pour", 1.3):
				q.tip = 0.0
				j.load = 0.0
				j.poured = int(j.get("poured", 0)) + 1
				total += 1
				j.erase("rail")
				j.erase("wet")
				j.p = "down"
				if battle() and str(mind.m.role) in ["gun", "guard"] or _low_left():
					j.done = true  # новая течь важнее ведра


var total := 0  # сколько вёдер вылили за борт
var _count0 := 0  # сколько было до этой течи


## Льётся ли ещё: мешок закрыл не всё или его нет вовсе.
static func _gushes(l: Dictionary) -> bool:
	return float(l.open) > maxf(0.003, float(l.raw) * 0.05)


## Осталась ли незаткнутая течь, за которую никто не взялся.
func _low_left() -> bool:
	return leaks.any(func(l: Dictionary) -> bool: return l.low and _gushes(l) and not _taken(l)) and not _means("sandbag").is_empty()


## Струя за борт: несколько порций подряд, дугой вниз к воде.
func _stream(v: Vehicle, j: Dictionary, at: Vector3, out: Vector3, from: float, till: float) -> void:
	var t := float(j.get("t", 0.0))
	var n := int(clampf((t - from) / (till - from), 0.0, 1.0) * 4.0)
	if t < from or n <= int(j.get("wet", -1)):
		return
	j.wet = n
	var p := v.global_transform * at
	var dir := v.global_basis * (out * 0.9 + Vector3(0, 0.25, 0))
	Fx.burst(p, Color("b9dfe6"), 16, 2.6, 0.055, 0.0, dir.normalized())
	if n == 0:
		G.snd.any("splash", 3, p - Vector3(0, 1.5, 0), -9.0)


## Последние лужи: присел, протёр, поднялся и выжал за борт.
func _wipe(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	mind.tool = "rag"
	match str(j.p):
		"store":
			if not j.has("box"):
				j.box = _store(v, mind.post.at)
			if _go(mind, q, j, dt, j.box, 0.0, 2.2) and _work(mind, q, j, dt, "lift", 1.4 if j.new else 0.6):
				j.p = "down"
		"down":
			if v.water < DRY or v.water > 0.10:
				j.done = true  # сухо, или снова прибыло: тут нужно ведро
				return
			if not j.has("pool"):
				j.pool = _pool(v, int(j.get("laps", 0)) % 4)
			if _go(mind, q, j, dt, j.pool, 0.6 * (int(j.get("laps", 0)) % 5), 1.6):
				j.p = "rub"
		"rub":
			if _work(mind, q, j, dt, "stuff", 3.0):
				j.load = _scoop(v, WIPE)
				j.laps = int(j.get("laps", 0)) + 1
				j.erase("pool")
				j.p = "up"
		"up":
			if not j.has("rail"):
				j.rail = rail(v, hatch(v, (mind.post.at as Vector3).z).z + 0.7, 1.0)
			if _go(mind, q, j, dt, j.rail, _face(Vector3(signf((j.rail as Vector3).x), 0, 0)), 1.6):
				j.p = "wring"
		"wring":
			var out := Vector3(signf((j.rail as Vector3).x), 0, 0)
			if float(j.get("t", 0.0)) > 0.4 and not j.get("drip", false):
				j.drip = true
				Fx.burst(v.global_transform * ((j.rail as Vector3) + out * 0.5 + Vector3(0, 1.0, 0)), Color("b9dfe6"), 8, 0.7, 0.03, 0.0, Vector3.DOWN)
				G.snd.any("splash", 3, q.global_position, -18.0)
			if _work(mind, q, j, dt, "wring", 1.6):
				j.erase("rail")
				j.erase("drip")
				j.p = "down"
				if v.water < DRY:
					_tell("dry", Lang.t("в трюме сухо, вёдер за борт: %d") % (total - _count0), "ok", 5000)
					_count0 = total
					j.done = true


## Помпа: один качает, пока есть что.
func _pump(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var p := _pumps(v)
	if p == null or v.water < 0.05 or _low_left():
		j.done = true
		return
	var at := p.xf.origin + p.xf.basis.z.normalized() * 0.62
	at.y = p.xf.origin.y - p.size.y * 0.5 + 0.02
	if _go(mind, q, j, dt, at, _face(p.xf.origin - at), 2.2):
		q.state = "work"
		mind.task = "bail"
		_scoop(v, dt * 0.06)


# --- выше воды: качели


## Доска на двух верёвках от планширя: висит в осях судна, высоту меняют сверху.
class Swing extends Node3D:
	const HALF := 0.44
	var top := Vector3.ZERO  # где верёвки держатся, в своих осях
	var at := 0.0  # высота сиденья
	var seat: MeshInstance3D = null
	var ropes: Array[MeshInstance3D] = []

	func setup(board: bool) -> void:
		if board:
			seat = MeshInstance3D.new()
			seat.mesh = Repair.seat_mesh()
			seat.material_override = G.mat("solid")
			Shade.cast(seat, true)
			add_child(seat)
		for i in 2 if board else 1:
			var m := MeshInstance3D.new()
			m.mesh = Repair.rope_mesh()
			m.material_override = G.mat("solid")
			Shade.cast(m, false)
			add_child(m)
			ropes.append(m)
		var k := MeshInstance3D.new()
		k.mesh = Repair.knot_mesh(board)
		k.material_override = G.mat("solid")
		add_child(k)
		k.position = top
		put(top.y)

	func put(y: float) -> void:
		at = y
		if seat:
			seat.position = Vector3(0, y, 0)
		for i in ropes.size():
			var x := 0.0 if ropes.size() == 1 else HALF * (1.0 if i else -1.0)
			var a := Vector3(x, y, 0)
			var b := top + Vector3(x, 0, 0)
			var v := b - a
			if v.length() < 0.02:
				ropes[i].visible = false
				continue
			ropes[i].visible = true
			var u := v.normalized()
			var r := u.cross(Vector3.BACK if absf(u.z) < 0.9 else Vector3.RIGHT).normalized()
			ropes[i].transform = Transform3D(Basis(r, u * v.length(), r.cross(u)), a)


static var _seat: ArrayMesh
static var _rope: ArrayMesh
static var _knots: Dictionary = {}


static func seat_mesh() -> ArrayMesh:
	if _seat == null:
		var q := Shaped.Soup.new()
		for z: float in [-0.085, 0.085]:
			Props.bar(q, Vector3(-0.56, -0.03, z), Vector3(0.56, -0.03, z), 0.080, 0.028, Shaped.BOARD * (1.0 if z > 0.0 else 0.94), 12.0)
		for x: float in [-Swing.HALF, Swing.HALF]:
			# Стропа обхватывает доску снизу и сходится над ней узлом.
			for z: float in [-1.0, 1.0]:
				Shaped._cord(q, Vector3(x, -0.06, z * 0.18), Vector3(x, 0.30, 0), 0.017)
			Shaped._cord(q, Vector3(x, -0.07, -0.19), Vector3(x, -0.07, 0.19), 0.019)
			Shaped.ball(q, Vector3(x, 0.31, 0), Vector3(0.036, 0, 0), Vector3(0, 0.042, 0), Vector3(0, 0, 0.036), Shaped.ROPE)
		_seat = Shaped.to_mesh(q)
	return _seat


static func rope_mesh() -> ArrayMesh:
	if _rope == null:
		var q := Shaped.Soup.new()
		Shaped._cord(q, Vector3.ZERO, Vector3(0, 1, 0), 0.017)
		_rope = Shaped.to_mesh(q)
	return _rope


## Узлы на планшире.
static func knot_mesh(two: bool) -> ArrayMesh:
	if not _knots.has(two):
		var q := Shaped.Soup.new()
		for x: float in [-Swing.HALF, Swing.HALF] if two else [0.0]:
			for e: float in [-0.028, 0.028]:
				Shaped.tube(q, PackedVector3Array([Vector3(x + e - 0.02, 0, -0.06), Vector3(x + e + 0.02, 0, -0.06)]), [Vector3(0, 0.075, 0), Vector3(0, 0.075, 0)], [Vector3(0, 0, 0.13), Vector3(0, 0, 0.13)], Shaped.ROPE, 0.0, 8, 1.0, 0.5)
		_knots[two] = Shaped.to_mesh(q)
	return _knots[two]


## Где вешать качели: всё в осях судна. rail - откуда лезут, lip - над планширем, xf - оси качелей (x вдоль борта, z наружу),
## top, seat - высоты планширя и сиденья над началом осей.
func _rigging(v: Vehicle, l: Dictionary, sit := true) -> Dictionary:
	var y := yard()
	if y == null:
		return {}
	var k := v.bilge.keel_piece.xf
	var h: Vector3 = l.at
	var out := _outward(v, l)
	var top := 0.0
	var brim := 0.0
	var wide := 0.0
	if int(l.i) >= 0:
		var a := y.stations[l.i]
		var b := y.stations[int(l.i) + 1]
		var t := clampf((h.x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05), 0.0, 1.0)
		top = Yard._brim(y, l.i, 1 if int(l.side) > 0 else 0, t) + Shaped.KEEL.x * 0.5
		var broad := func(at: float) -> float: return Yard._bend(y, l.i, t, func(st: Dictionary) -> Vector3: return Vector3(0, 0, Shaped.breadth(st, at - Shaped.KEEL.x * 0.5))).z + Shaped.THICK
		brim = broad.call(top)
		var at := h.y - 0.9
		while at < top:
			wide = maxf(wide, broad.call(at))
			at += 0.25
		wide = maxf(wide, brim)
	else:
		var a := y.stations[0]
		top = minf(float(a.top[0]), float(a.top[1])) + Shaped.KEEL.x * 0.5
		brim = -float(a.x) - Shaped.fore(a, top) + 0.12
		wide = maxf(brim, -float(a.x) - Shaped.fore(a, h.y) + 0.12)
	var o := k * (Vector3(h.x, 0, 0) if int(l.i) >= 0 else Vector3(0, 0, h.z))
	var p := v.global_transform * k * h
	var sea := h.y - (p.y - G.water.level(p)) if G.water.level(p) > -900.0 else -9.0  # ноги над водой, даже если дыра у самой ватерлинии
	var x := Vector3.UP.cross(out)
	var side := signf(out.x) if absf(out.x) > 0.5 else 1.0
	var in_ := rail(v, o.z if int(l.i) >= 0 else o.z - signf(out.z) * 0.8, side)
	if int(l.i) < 0:
		in_.x = 0.4
	return {"rail": in_, "out": out, "xf": Transform3D(Basis(x, Vector3.UP, out), o + out * (wide + OUT)), "top": top + 0.06, "seat": minf(maxf(h.y - 0.52, sea + 0.48), top - 0.3), "back": brim - wide - OUT, "lip": o + out * brim + Vector3(0, k.origin.y - o.y + top + 0.12, 0)}


## Сидит на качелях: место человека в осях судна по высоте сиденья.
static func _sat(g: Dictionary, y: float) -> Vector3:
	return (g.xf as Transform3D) * Vector3(0, y - 0.30, 0.02)


func _hang(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var l: Dictionary = j.leak
	var stop := not on or battle()
	if not j.has("g"):
		j.g = _rigging(v, l)
	if (j.g as Dictionary).is_empty():
		j.done = true
		return
	var g: Dictionary = j.g
	var out: Vector3 = g.out
	var home: Vector3 = g.rail
	match str(j.p):
		"rail":
			if stop:
				j.done = true
				return
			_bear(q, "plank")
			if _go(mind, q, j, dt, home, _face(out), 1.7):
				_bear(q, "")
				j.p = "rig"
		"rig":
			if _work(mind, q, j, dt, "haul", 1.6):
				var w := Swing.new()
				v.add_child(w)
				w.transform = g.xf
				w.top = Vector3(0, g.top, g.back)
				w.setup(true)
				w.put(float(g.top) - 0.32)
				j.swing = w
				G.snd.any("creak", 3, w.global_position, -8.0)
				j.free = true
				j.path = [Vector3(home.x, (g.lip as Vector3).y, home.z).lerp(g.lip, 0.55), g.lip, _sat(g, w.at)]
				j.p = "over"
		"over":
			if _along(mind, q, j, dt, _face(-out), 0.9):
				j.p = "move"
		"move":
			# Сверху травят верёвки: качели идут к пробоине, вверх или вниз.
			var w: Swing = j.swing
			q.state = "sit"
			var to := float(g.top) - 0.32 if stop or j.get("up", false) else float(g.seat)
			w.put(move_toward(w.at, to, dt * (1.0 if stop else 0.55)))
			mind.post.at = _sat(g, w.at)
			mind.post.yaw = _face(-out)
			if absf(w.at - to) < 0.01:
				if stop or j.get("up", false):
					j.path = [g.lip, Vector3(home.x, (g.lip as Vector3).y, home.z).lerp(g.lip, 0.55), home]
					j.p = "back"
				else:
					j.p = "nail"
					j.t = 0.0
					j.hit = 0.0
		"nail":
			var w: Swing = j.swing
			q.state = "sit"
			mind.post.at = _sat(g, w.at)
			mind.post.yaw = _face(-out)
			if stop:
				j.p = "move"
				return
			if j.get("mate", false) and not j.get("got", false) and float(j.t) < 9.0:
				j.t = float(j.t) + dt  # ждёт доску сверху
				return
			if not j.get("got", false):
				j.got = true
				j.t = 0.0
			mind.task = "nail"
			mind.tool = Folk.arm(q.village, "hammer")
			j.t = float(j.t) + dt * clampf(s.pace(v), 0.6, 1.3)
			j.hit = float(j.hit) - dt
			if float(j.hit) <= 0.0:
				j.hit = 0.75
				var p := v.global_transform * _spot(v, l)
				G.snd.at("nail", p, -5.0)
				Fx.burst(p, Color("e3b878"), 4, 1.0, 0.03)
			if float(j.t) > 4.0 + 2.5 * boards(l):
				_mend(j, l, false)
				j.up = true
				# Рядом ещё пробито - туда, не поднимаясь.
				for o: Dictionary in leaks:
					if not o.low and not _taken(o) and int(o.side) == int(l.side) and int(o.i) >= 0 and absf((o.at as Vector3).x - (l.at as Vector3).x) < 0.55 and o.key != l.key:
						var got := _planks(o, 1)
						if not got.is_empty():
							var n := _rigging(v, o)
							n.xf = g.xf
							n.top = g.top
							n.back = g.back
							n.lip = g.lip
							n.rail = home
							j.g = n
							j.leak = o
							j.held = got
							j.up = false
							j.got = false
						break
				j.p = "move"
		"back":
			if _along(mind, q, j, dt, _face(-out), 0.9):
				j.erase("free")
				j.done = true


## Зашить и списать доски; лишнее вернуть.
func _mend(j: Dictionary, l: Dictionary, inner: bool) -> void:
	var y := yard()
	var ok := y != null and patch(y, l, inner)
	if ok:
		j.held = {}
		var n := unbag(yard())
		if n > 0:
			give("sandbag", n)
		var p := s.vessel.global_transform * _spot(s.vessel, l)
		G.snd.at("place_wood", p, -3.0)
		fixed += 1
	refresh(true)


var fixed := 0  # сколько пробоин заделали


## Подручный у планширя: подаёт доску на верёвке, травит и выбирает качели.
func _pass(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var w: Dictionary = j["with"]
	if not w in chores or w.get("done", false):
		j.done = true
		return
	if not w.has("g"):
		return
	var g: Dictionary = w.g
	var at := rail(v, (g.rail as Vector3).z + 0.95, signf((g.rail as Vector3).x))
	if not _go(mind, q, j, dt, at, _face(g.out), 1.9):
		return
	q.state = "work"
	mind.task = "wait"
	if str(w.p) in ["move", "over"]:
		mind.task = "haul"
	elif str(w.p) == "nail" and not w.get("got", false):
		mind.task = "haul"
		if not is_instance_valid(j.get("parcel")):
			var n := Swing.new()
			v.add_child(n)
			n.transform = (g.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0.62, 0, 0.10))
			n.top = Vector3(0.1, g.top, g.back)
			n.setup(false)
			var m := G.model("p_plank", n)
			m.name = "Board"
			n.put(float(g.top) - 0.1)
			j.parcel = n
		var n: Swing = j.parcel
		n.put(move_toward(n.at, float(g.seat) + 0.42, dt * 0.9))
		(n.get_node("Board") as Node3D).transform = Transform3D(Basis(Vector3.FORWARD, 0.25) * Basis.from_scale(Vector3(1.1, 0.05, 0.25)), Vector3(0, n.at - 0.05, 0))
		if absf(n.at - float(g.seat) - 0.42) < 0.02:
			w.got = true
			w.t = 0.0
			n.queue_free()
			j.erase("parcel")


# --- мелководье: вброд


func _wade(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var l: Dictionary = j.leak
	var stop := not on or battle()
	if not j.has("g"):
		j.g = _rigging(v, l)
		j.bed = _bed(v, l)
	if (j.g as Dictionary).is_empty():
		j.done = true
		return
	var g: Dictionary = j.g
	var out: Vector3 = g.out
	var home: Vector3 = g.rail
	match str(j.p):
		"rail":
			if stop or (j.bed as Dictionary).is_empty():
				j.done = true
				return
			_bear(q, "plank")
			if _go(mind, q, j, dt, home, _face(out), 1.7):
				_bear(q, "")
				var w := Swing.new()
				v.add_child(w)
				w.transform = g.xf
				w.top = Vector3(0, g.top, g.back)
				w.setup(false)
				w.put((v.global_transform.affine_inverse() * (j.bed.at as Vector3)).y - (g.xf as Transform3D).origin.y + 0.5)
				j.swing = w
				j.free = true
				j.path = [Vector3(home.x, (g.lip as Vector3).y, home.z).lerp(g.lip, 0.55), g.lip, _wet_at(v, j)]
				j.p = "over"
		"over":
			if _along(mind, q, j, dt, _face(-out), 1.0):
				j.p = "nail"
				j.t = 0.0
				j.hit = 0.0
				G.snd.any("splash", 3, q.global_position, -6.0)
		"nail":
			mind.post.at = _wet_at(v, j)
			mind.post.yaw = _face(-out)
			if stop:
				j.p = "up"
				return
			q.state = "work"
			mind.task = "build"
			mind.tool = Folk.arm(q.village, "hammer")
			j.t = float(j.t) + dt * clampf(s.pace(v), 0.6, 1.3)
			j.hit = float(j.hit) - dt
			if float(j.hit) <= 0.0:
				j.hit = 1.1
				var p := v.global_transform * _spot(v, l)
				G.snd.at("nail", p, -6.0)
				Fx.burst(p, Color("d6ecee"), 5, 1.2, 0.04)
			if float(j.t) > 6.0 + 3.0 * boards(l):
				_mend(j, l, true)
				j.p = "up"
				for o: Dictionary in leaks:
					if o.low and not _taken(o) and int(o.side) == int(l.side):
						var b := _bed(v, o)
						var got := _planks(o, 2) if not b.is_empty() else {}
						if not got.is_empty():
							j.leak = o
							j.bed = b
							j.held = got
							j.path = [_wet_at(v, j)]
							j.p = "over"
							break
		"up":
			j.path = [(j.swing as Swing).transform * Vector3(0, (j.swing as Swing).at, 0), g.lip, Vector3(home.x, (g.lip as Vector3).y, home.z).lerp(g.lip, 0.55), home]
			j.p = "back"
		"back":
			if _along(mind, q, j, dt, _face(-out), 1.0):
				j.erase("free")
				j.done = true


## Ноги стоят на дне, как бы судно ни качало.
func _wet_at(v: Vehicle, j: Dictionary) -> Vector3:
	return v.global_transform.affine_inverse() * (j.bed.at as Vector3)


## Изнутри подпирает и прибивает вторую доску.
func _prop(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var w: Dictionary = j["with"]
	if not w in chores or w.get("done", false) or str(w.p) in ["up", "back"]:
		j.done = true
		return
	var l: Dictionary = w.leak
	var o := _outward(v, l)
	var at := _spot(v, l) - o * 0.72
	at.y = ground(v, at.x, at.z, _spot(v, l).y + 0.1)
	if _go(mind, q, j, dt, at, _face(o), 1.9):
		q.state = "work"
		mind.task = "build"
		mind.tool = Folk.arm(q.village, "hammer")


# --- на берегу: стапель и леса


## Приказ «Заделать пробоины» судну на стапеле. Пусто - принято.
func lay() -> String:
	var y := dry()
	if y == null:
		return Lang.t("Судна на стапеле рядом нет")
	var list := survey(y)
	if list.is_empty():
		return Lang.t("Чинить нечего: пробоин нет")
	woods = false
	s.depot = s.depot if s.depot != Vector3.INF and s.depot.distance_to(y.xf.origin) < 40.0 else Vector3.INF
	Scaffold._settle(s, y.xf.origin, y)
	return ""


## Шаги человека: сперва леса, если высоко, потом по пробоине на каждого; кончили - леса, что ставили сами, разбирают.
func work(q: Person) -> Array:
	var y := dry()
	if y == null:
		s._advance("mend", s._after())
		return []
	var list := survey(y)
	var high := list.filter(func(l: Dictionary) -> bool:
		var p := y.xf * (l.at as Vector3)
		return p.y - G.world.top(p.x, p.z) > Scaffold.LOW)
	if not s.scaf.is_empty() and s.scaf.has("parts"):
		var up := Scaffold._raise(s, q)
		if not up.is_empty() or not s.scaf.has("parts"):
			return up
		# Последние жерди ставят другие: берётся за пробоину там, где леса уже готовы.
		for l: Dictionary in list:
			var p := y.xf * (l.at as Vector3)
			if not _busy.has(l.key) and Scaffold.done_by(s.scaf, p) and (not l in high or not Scaffold.stand(y, p).is_empty()):
				return _shore(q, y, l)
		return []
	if not high.is_empty() and Scaffold.standing(y.rid, y.xf.origin, y.len()).is_empty():
		var right := high.any(func(l: Dictionary) -> bool: return int(l.side) > 0)
		var left := high.any(func(l: Dictionary) -> bool: return int(l.side) < 0)
		s.scaf = {"o": {"sides": 0 if right and left or not right and not left else 2 if right else 1, "stern": high.any(func(l: Dictionary) -> bool: return int(l.side) == 0)}}
		woods = true
		G.say(Lang.t("%s: пробоины высоко, сперва ставим леса") % s.word(), "ok")
		return Scaffold._raise(s, q)
	var need := 0
	for l: Dictionary in list:
		need += boards(l) if not _busy.has(l.key) else 0
	if need > 0:
		var out := (y.xf.basis.z * float(list[0].side) if int(list[0].side) != 0 else -y.xf.basis.x) * Vector3(1, 0, 1)
		var way := s.front.supply(q, "mend", y.xf * (list[0].at as Vector3) + out.normalized() * 3.6, {"plank": need})
		if not way.is_empty():
			return way
	for l: Dictionary in list:
		if _busy.has(l.key):
			continue
		return _shore(q, y, l)
	if not _busy.is_empty():
		# Последнюю доску пришивает другой: пока снимают перила там, где людей уже нет, а лестницы и настил не трогают.
		if not woods or Scaffold.standing(y.rid, y.xf.origin, y.len()).is_empty():
			return []
		if not s.scaf.has("rid"):
			s.scaf = {"rid": y.rid, "at": y.xf.origin, "l": 40.0}
		return Scaffold._strike(s, q, list.map(func(l: Dictionary) -> Vector3: return y.xf * (l.at as Vector3)))
	unbag(y)
	if woods and not Scaffold.standing(y.rid, y.xf.origin, y.len()).is_empty():
		if not s.scaf.has("rid"):
			s.scaf = {"rid": y.rid, "at": y.xf.origin, "l": 40.0}
		return Scaffold._strike(s, q)
	woods = false
	s.scaf = {}
	G.say(Lang.t("%s: борт зашит новыми досками, мешки убраны. Можно спускать") % s.word(), "ok")
	s._advance("mend", s._after())
	return []


var _busy: Dictionary = {}


func _shore(q: Person, y: Yard.Ship, l: Dictionary) -> Array:
	var n := boards(l)
	if s.count("plank") < n:
		return s._craft(q, "plank")
	s.spend({"plank": n})
	_busy[l.key] = true
	var at := y.xf * (l.at as Vector3)
	var out := (y.xf.basis.z * float(l.side) if int(l.side) != 0 else -y.xf.basis.x) * Vector3(1, 0, 1)
	var by := at + out.normalized() * 1.0
	by.y = G.world.top(by.x, by.z)
	var steps := [s.front.lift(q, {"plank": n})]
	var up := Scaffold.stand(y, at)
	if up.is_empty():
		steps.append({"go": by, "r": 1.3, "do": "drop", "t": 0.2, "face": at, "carry": "plank", "fn": Callable()})
	else:
		steps.append_array(Scaffold.climb(q, up, "plank", true))
	var gone := [false]  # отменяют все оставшиеся шаги разом, а доски вернуть надо один раз
	var undo := func() -> void:
		if not gone[0]:
			gone[0] = true
			_busy.erase(l.key)
			s.add("plank", n)
	# Сперва мешок и рваные концы прочь, потом новая доска.
	steps.append({"go": Vector3.INF, "high": not up.is_empty(), "r": 1.0, "do": "cut", "t": 1.6 if l.bag else 0.9, "face": at, "carry": "", "fn": func() -> void: Fx.burst(at, Color("cdb78a"), 8, 1.2, 0.04)})
	steps.append({"go": Vector3.INF, "high": not up.is_empty(), "r": 1.0, "do": "build", "t": 2.4 + 1.2 * n, "face": at, "carry": "", "undo": undo, "fn": func() -> void:
		_busy.erase(l.key)
		var now := dry()
		if now == null or not patch(now, l):
			s.add("plank", n)
			return
		var bags := unbag(dry())
		if bags > 0:
			s.add("sandbag", bags)
		fixed += 1
		G.snd.at("nail", at, -4.0)})
	var due := {"plank": n}
	for i in steps.size():
		steps[i].hole = true
		steps[i].undo = undo
		steps[i].due = due
	return steps


# --- сохранение


func save() -> Dictionary:
	var back := {}
	for j: Dictionary in chores:
		for id: String in j.get("held", {}):
			back[id] = int(back.get(id, 0)) + int(j.held[id])
	return {"on": on, "woods": woods, "back": back} if on or woods or not back.is_empty() else {}


func restore(d: Dictionary) -> void:
	on = d.get("on", false)
	woods = d.get("woods", false)
	for id: String in d.get("back", {}):
		s.add(id, int(d.back[id]))  # что было в руках, вернулось в запас
