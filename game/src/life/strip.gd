class_name Strip
extends RefCounted
## Разобрать судно руками команды, сверху вниз: снасти, реи, мачты, обстановка, палубы и борт, шпангоуты, киль. На стапеле - с
## лесов и до последней доски, на воде - только у берега и только выше ватерлинии, а остов потом пускают ко дну. Каждую деталь
## отдирают ломом, снимают и несут к штабелю: по сходням, шлюпкой или пешком. Остановили - судно так и стоит недоразобранным.

const DRY := 0.88  # какая доля материала возвращается со стапеля
const WET := 0.60  # и с воды
const SHARE := 0.95  # больше этой доли с одной детали не получить
const BOTH := 5  # досок в одну охапку
const HAUL := 7.0  # сколько спускают мачту, с
const MINE: Array[String] = ["pry", "lower", "wait"]
const FAR := 5.0  # вдали от игрока одна деталь на человека за столько секунд

var s: Squad
var how := ""  # slip - на стапеле, sea - на воде, пусто - не разбирают
var step := ""  # haul - ведут на стапель, woods - ставят леса, clear - выгружают, take - разбирают, down - остов ко дну
var got: Dictionary = {}  # что уже сложили
var n := 0
var total := 0
var share := DRY
var _pot: Dictionary = {}  # дробные остатки: из них складываются целые
var _busy: Dictionary = {}  # деталь -> кто за неё взялся, мс
var _t := 0.0
var _far := 0.0
var _said := -1.0
var _mast: Dictionary = {}  # мачта, которую сейчас спускают: {p, men, t, node, from}


func _init(of: Squad) -> void:
	s = of


func on() -> bool:
	return how != ""


# --- что и в каком порядке


## Чем раньше снимают, тем меньше: 0 - снасти, 1 - реи, 2 - мачты, 3 - обстановка, 4 - палубы и борт, 5 - шпангоуты, 6 - балласт, 7 - киль.
static func phase(p: Build.Piece) -> int:
	var form: String = p.data.get("form", "")
	if p.data.has("scaf") or form == "slipway" or p.item == "slipway":
		return -1
	if p.item in ["yard", "boom"] or form == "nest":
		return 1
	if Rig.soft(p) or form in ["net", "flag", "hang"]:
		return 0
	if p.item == "mast" or form == "mast":
		return 2
	if form == "keel":
		return 7
	if form == "rib" or p.item == "rib":
		return 5
	if form in ["ballast", "bag"]:
		return 6
	if form in ["skin", "deck", "bulk", "inner", "port"] or p.data.has("beam"):
		return 4
	return 3


static func top(p: Build.Piece) -> float:
	var e: Array = p.data.get("e", [])
	var y := p.xf.origin.y
	for i in e.size() / 3:
		y = maxf(y, (p.xf * Vector3(e[i * 3], e[i * 3 + 1], e[i * 3 + 2])).y)
	return y


## Из чего деталь и сколько в ней: доски досками, большое брёвнами, готовую вещь снимают целой.
static func worth(p: Build.Piece) -> Dictionary:
	var out := {}
	var form: String = p.data.get("form", "")
	if form in ["ballast", "bag"]:
		out[p.item] = maxi(1, int(p.data.get("n", 1)))
	elif p.item in ["yard", "boom"]:
		out.log = maxi(1, ceili(p.size.x / 4.2))
	elif p.item == "mast":
		out.log = maxi(1, roundi(maxf(p.size.x, p.size.y) / 4.0))  # мачта бывает записана и вдоль, и стоймя
	elif form == "keel" or p.item == "keel":
		out.log = maxi(2, roundi(p.size.x / 4.0) * 2)
	elif form == "rib" or p.item == "rib":
		out.log = 2
	elif Rig.soft(p):
		out.rope = maxi(1, int(p.data.get("ropes", 1)))
	elif p.item in Draft.BOARDS or p.item in ["log", "beam"]:
		out[p.item] = maxi(1, int(p.data.get("n", 1)))
	elif Items.has(p.item):
		out[p.item] = 1
	if p.data.has("sail"):
		out.sailcloth = int(out.get("sailcloth", 0)) + maxi(1, int(p.data.sail.get("n", 1)))
	if p.nailed or p.data.get("nail", false):
		out.nails = maxi(1, int(out.get(p.item, 1)))
	return out


static func raw(id: String) -> bool:
	return id in ["plank", "plank_dark", "log", "beam", "rope", "sailcloth", "nails", "stick"]


# --- приказ


## Судно, о котором речь: на воде - своё, на берегу - стоящее на стапеле.
func hull() -> Yard.Ship:
	if how == "sea" or how == "" and is_instance_valid(s.vessel):
		return Yard.ship_of(s.vessel.bilge.keel_piece) if is_instance_valid(s.vessel) and s.vessel.bilge.keel_piece else null
	var y := s.mend.dry()
	return y if y else s.ship() if s.depot != Vector3.INF else null


func parts() -> Array:
	var now := Time.get_ticks_msec()
	if now - _seen < 4000 and not _all.is_empty():
		_all = _all.filter(func(p: Build.Piece) -> bool: return not _gone.has(p.get_instance_id()))
		return _all
	_seen = now
	_gone.clear()
	_all = _parts()
	_rows = {}
	for p: Build.Piece in _all:
		if how != "sea" or _above(p):
			var f := phase(p)
			var form: String = p.data.get("form", "")
			(_rows.get_or_add(f, []) as Array).append([p, _key(p), -top(p) * 10.0 - (4.0 if form == "deck" else 0.0) if f == 4 else 0.0])  # настил снимают раньше борта вокруг него
	return _all


var _all: Array = []  # детали судна: пересчитывать их на каждый взмах дорого
var _gone: Dictionary = {}
var _seen := -9999
var _rows: Dictionary = {}  # очередь -> [[деталь, ключ, чем меньше, тем раньше], ...]: что можно снимать
var _road: Array[Dictionary] = []  # что сейчас несут по сходням
var _late: Dictionary = {}  # из записи: было в руках и на канатах
var _pier: Array = []  # берег и сходни: искать их лучами каждый кадр дорого
var _pier_t := -9999
var _last := 0.0  # сколько секунд ждут последнюю шлюпку


func _parts() -> Array:
	var out := []
	var y := hull()
	if y == null:
		return out
	if y.host:
		return y.host.parts.filter(func(p: Build.Piece) -> bool: return phase(p) >= 0)
	for id in G.build.structure.near(y.xf.origin, y.len() * 0.5 + 9.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or phase(p) < 0:
			continue
		if int(p.data.get("keel", 0)) == y.rid or int(p.data.get("rid", 0)) == y.rid and p.data.get("form", "") == "keel" or int(p.data.get("of", 0)) == y.rid:
			out.append(p)
		elif not p.data.has("folk") and p.folk == 0:
			# Поставленное на палубу руками: стоит внутри обводов.
			var q := y.xf.affine_inverse() * p.xf.origin
			if absf(q.x) < y.len() * 0.5 + 0.5 and absf(q.z) < float(y.keel.data.get("w", 1.5)) + 0.6 and q.y > 0.3:
				out.append(p)
	return out


## Что вернётся: {вещь: сколько}. where - slip или sea.
func plan(where: String) -> Dictionary:
	var sum := {}
	for p: Build.Piece in parts():
		var w := worth(p)
		for id: String in w:
			sum[id] = int(sum.get(id, 0)) + int(w[id])
	var out := {}
	for id: String in sum:
		out[id] = floori(int(sum[id]) * (DRY if where == "slip" else WET)) if raw(id) else int(sum[id])
	return out


func brief(where: String) -> String:
	var p := plan(where)
	var names := p.keys().filter(func(id: String) -> bool: return int(p[id]) > 0 and raw(id)).map(func(id: String) -> String: return "%s %d" % [Lang.low(Items.title(id)), int(p[id])])
	return (Lang.t("На стапеле разберут до последней доски, вернётся почти всё") if where == "slip" else Lang.t("На воде снимут всё выше ватерлинии, остов пустят ко дну. Дольше, в шторм стоят, материала меньше")) + ": " + ", ".join(names)


## Почему нельзя. Пусто - можно.
func refuse(where: String) -> String:
	if on():
		return Lang.t("Уже разбираем")
	if s.breaker.on():
		return Lang.t("Не до того: уходим с судна")
	if s.mates.is_empty():
		return Lang.t("Приказывать некому: набери команду в деревнях")
	if s.loan != "":
		return Lang.t("Судно не твоё, а деревни: разбирать не станем")
	var y := hull()
	if y == null:
		return Lang.t("Судна рядом нет")
	if where == "sea":
		if y.host == null:
			return Lang.t("Судно на стапеле: его разбирают на месте")
		if s.ashore:
			return Lang.t("Сначала все на борт")
		if _shore(y.host) == Vector3.INF:
			return Lang.t("Берег далеко: на воде разбирают у берега или причала")
		if Convoy.gangway(y.host, _shore(y.host)).is_empty() and s.breaker.craft(y.host).is_empty():
			return Lang.t("Материал возить не на чем: нужна шлюпка или причал")
	elif y.host != null and not s.can_dock():
		return s.command("dock")  # скажет, чего не хватает
	return ""


func order(where: String) -> String:
	var no := refuse(where)
	if no != "":
		return no
	how = where
	_last = 0.0
	_seen = -9999
	got = {}
	n = 0
	_pot = {}
	_busy = {}
	_mast = {}
	share = DRY
	s.go = false
	s.task = ""
	s.mend.on = false
	var y := hull()
	total = parts().size()
	if where == "sea":
		s.vessel.moored = true
		_sea_share()
		step = "clear"
		var r := G.folk.refit.order(s, s.vessel, true)
		if not r[0]:
			step = "take"
			_craft()
		return Lang.t("Разбираем на воде: сперва выгрузим всё с борта") if step == "clear" else Lang.t("Разбираем на воде, сверху вниз")
	if y.host != null:
		step = "haul"
		return s.command("dock")
	_woods()
	return Lang.t("Ставим леса, потом разбираем") if step == "woods" else Lang.t("Разбираем, сверху вниз")


## На воде низ корпуса пропадёт, поэтому с верха берут бережнее: всего выйдет около WET.
func _sea_share() -> void:
	var all := 0.0
	var up := 0.0
	for p: Build.Piece in parts():
		var w := worth(p)
		var k := 0.0
		for id: String in w:
			k += Shipyard.in_logs(id) * int(w[id])
		all += k
		up += k if _above(p) else 0.0
	share = clampf(WET * all / maxf(up, 0.01), 0.3, SHARE)


func stop() -> String:
	if not on():
		return ""
	_quit()
	return Lang.t("Отставить разборку. Судно стоит как есть: разобрано деталей %d") % n


func _quit() -> void:
	for j: Dictionary in s.mend.chores.duplicate():
		if j.k in MINE:
			var q := s.person(j.m)
			s.mend.drop(j)
			if q and q.brain is Mate:
				(q.brain as Mate).chore = {}
	_drop_mast()
	for l: Lifeboat in s.breaker.boats.duplicate():
		if not s.breaker.on():
			s.breaker.back(l)
			if l._own == null:
				s.add("boat", 1)
			l._drop()
	for m: Dictionary in s.mates:
		if m.job == "strip":
			m.job = "own" if not s.camp.is_empty() else "stay"
			var q := s.person(m)
			if q:
				s._free(q)
	how = ""
	step = ""


# --- ход дела


func _woods() -> void:
	step = "take"
	var y := hull()
	if y and y.len() > 8.0 and Scaffold.lay(s, {}) == "":
		step = "woods"
		s.order({}, "scaffold", true)
		return
	_go_work()


func _go_work() -> void:
	step = "take"
	var y := hull()
	if y and s.depot.distance_to(y.xf.origin) > 30.0:
		Scaffold._settle(s, y.xf.origin, y)
	s.order({}, "strip", true)


func tick(dt: float) -> void:
	if not _late.is_empty():
		for id: String in _late:
			s.add(id, int(_late[id]))
		_late = {}
	if not on():
		return
	if not _mast.is_empty():
		if how == "sea" and not is_instance_valid(s.vessel):
			_drop_mast()
		else:
			_lower(dt)
	_t -= dt
	if _t > 0.0:
		return
	_t = 1.0
	if s.mates.is_empty():
		_quit()
		return
	var now := Time.get_ticks_msec()
	for k: Variant in _busy.keys():
		if now - int(_busy[k]) > 90000.0 / maxf(Engine.time_scale, 0.1):
			_busy.erase(k)  # взялся и пропал
	match step:
		"haul":
			if s.vessel == null and s.mend.dry() != null:
				total = parts().size()
				_woods()
			elif s.vessel != null and s._then == "" and s.vessel.tow.is_empty() and s.vessel.linear_velocity.length() < 0.1:
				_far += 1.0
				if _far > 60.0:
					_far = 0.0
					_quit()
					G.say(Lang.t("%s: на стапель судно не зашло, разборку отложили") % s.word(), "bad")
		"woods":
			if not s.mates.any(func(m: Dictionary) -> bool: return m.job == "scaffold"):
				_go_work()
		"clear":
			var j := G.folk.refit.of(s.vessel)
			if j == null or j.mode == "":
				step = "take"
				total = parts().size()
				_craft()
		"take":
			_take_tick()


func _take_tick() -> void:
	if hull() == null and how == "slip":
		_done()
		return
	if how == "sea":
		if not is_instance_valid(s.vessel) or s.breaker.on():
			_quit()
			return
		_boats()
	if _next(Vector3.INF).is_empty() and _busy.is_empty() and _mast.is_empty() and not s.mend.chores.any(func(j: Dictionary) -> bool: return j.k in ["pry", "lower"]):
		_last += 1.0
		if how == "sea" and _last < 300.0 and s.breaker.boats.any(func(l: Lifeboat) -> bool: return l.trip or not l.freight.is_empty()):
			return  # последнюю ношу ещё везут к берегу
		_done()
		return
	# Игрок далеко и людей не видно: то же самое по часам.
	if s.mates.all(func(m: Dictionary) -> bool: return s.person(m) == null):
		_far += 1.0 * mini(s.mates.size(), 8)
		while _far > FAR:
			_far -= FAR
			var e := _next(Vector3.INF)
			if e.is_empty():
				break
			_give(_off(e.p))


func _done() -> void:
	var names := got.keys().map(func(id: String) -> String: return "%s %d" % [Lang.low(Items.title(id)), int(got[id])])
	G.say(Lang.t("%s: судно разобрано. В штабелях: %s") % [s.word(), ", ".join(names)], "ok")
	var v := s.vessel if how == "sea" else null
	var woods := how == "slip"
	_quit()
	if v:
		# Остов: ниже ватерлинии его не взять, топят на месте.
		G.say(Lang.t("Остов ниже воды не достать, пускаем его ко дну"))
		s.breaker.sink(false)
		if s.breaker.on():
			s.breaker.job.hurt = 0.0  # остов уже не дом
	elif woods:
		s.scaf = {}
		if not Scaffold.standing(0, s.depot, 60.0).is_empty():
			G.say(Lang.t("%s: леса стоят, пока не велишь разобрать") % s.word())


# --- деталь


func _key(p: Build.Piece) -> Variant:
	return p.id if p.v == null else p.get_instance_id()


## Выше ли ватерлинии: ниже на воде не берут, и нижнюю палубу тоже - с неё работают.
func _above(p: Build.Piece) -> bool:
	var v := s.vessel
	var f := phase(p)
	if f >= 5:
		return false
	if f < 4:
		return true
	var form: String = p.data.get("form", "")
	var lv := Berth.levels(v)
	var floor_: float = lv[0].y if not lv.is_empty() else 0.0
	if form == "deck":
		return p.xf.origin.y > floor_ + 0.6
	if form != "skin" and form != "inner" and form != "port":
		return p.xf.origin.y > floor_ + 0.3
	var w := v.global_transform * p.xf.origin
	return w.y > G.water.level(w) + 0.35


## Следующая деталь: по порядку, а из равных - ближняя к человеку. Мачту берут, когда на ней ничего не висит.
func _next(from: Vector3) -> Dictionary:
	parts()
	for f in 8:
		var best: Build.Piece = null
		var bk := INF
		var left := false
		for e: Array in _rows.get(f, []):
			var p: Build.Piece = e[0]
			if _gone.has(p.get_instance_id()):
				continue
			left = true
			if _busy.has(e[1]):
				continue
			var k: float = e[2]
			if from != Vector3.INF:
				k += p.xf.origin.distance_to(from) * (0.5 if f == 4 else 1.0)
			if k < bk:
				bk = k
				best = p
		if left:
			return {"p": best, "f": f} if best else {}
	return {}


## Снять деталь с судна. Возвращает, что с неё взяли.
func _off(p: Build.Piece) -> Dictionary:
	var w := worth(p)
	var st: Dictionary = p.data.get("st", {})
	for q: Dictionary in st.get("load", []):
		w[q.id] = int(w.get(q.id, 0)) + int(q.get("n", 1))
	if st.has("load"):
		st.load = []
	var at := p.xf.origin if p.v == null else p.v.global_transform * p.xf.origin
	if p.v:
		p.v._free_part(p, true)
		p.v.rig.dirty = true
	else:
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false
		G.build.rig.dirty = true
	Yard.touch()
	n += 1
	_gone[p.get_instance_id()] = true
	G.snd.any("creak", 3, at, -4.0)
	Fx.burst(at, Color("b98a58"), 5, 1.4, 0.04)
	var out := {}
	for id: String in w:
		if not Items.has(id):
			continue
		if not raw(id):
			out[id] = int(w[id])
			continue
		var k := float(_pot.get(id, 0.0)) + int(w[id]) * share
		var m := floori(k + 0.0001)
		_pot[id] = k - m
		if m > 0:
			out[id] = m
	return out


## Легло в штабель.
func _give(what: Dictionary) -> void:
	for id: String in what:
		if int(what[id]) > 0:
			s.add(id, int(what[id]))
			got[id] = int(got.get(id, 0)) + int(what[id])


func _arrive(what: Dictionary) -> void:
	for i in _road.size():
		if is_same(_road[i], what):
			_road.remove_at(i)
			_give(what)
			return


static func _look(what: Dictionary) -> String:
	for id: String in ["log", "beam", "plank", "plank_dark", "sailcloth", "rope"]:
		if int(what.get(id, 0)) > 0:
			return id
	return Breaker._look(what.keys()[0]) if not what.is_empty() else ""


# --- на стапеле


## Шаги человеку на берегу: забраться, отодрать, снять, отнести в штабель.
func work(q: Person) -> Array:
	if how != "slip" or step != "take":
		return []
	var y := hull()
	var e := _next(q.global_position)
	if y == null or e.is_empty():
		return []
	if int(e.f) == 2:
		return _mast_shift(q, e.p)
	var some: Array[Build.Piece] = [e.p]
	_busy[_key(e.p)] = Time.get_ticks_msec()
	var up := Scaffold.stand(y, (e.p as Build.Piece).xf.origin)
	if int(e.f) in [0, 4] and worth(e.p).get((e.p as Build.Piece).item, 1) < 7:
		for i in BOTH - 1:
			var k := _next((e.p as Build.Piece).xf.origin)
			if k.is_empty() or int(k.f) != int(e.f) or (k.p as Build.Piece).xf.origin.distance_to((e.p as Build.Piece).xf.origin) > 2.4 or Scaffold.stand(y, (k.p as Build.Piece).xf.origin).is_empty() != up.is_empty():
				break
			some.append(k.p)
			_busy[_key(k.p)] = Time.get_ticks_msec()
	var steps := []
	var bag := {}
	var c := some[0].xf.origin
	if up.is_empty():
		var by := _aside(y, c, q.global_position, 0.9 + 0.35 * (q.seed_v % 3))
		steps.append({"go": by, "r": 1.5, "do": "lift", "t": 0.2, "face": c, "carry": "", "wait": 16.0, "fn": Callable()})
	else:
		steps.append_array(Scaffold.climb(q, up))
	var free := func() -> void:
		for p in some:
			_busy.erase(_key(p))
		_give(bag)  # бросил ношу на полдороге: лежит у судна, в запасе она есть
		bag.clear()
	for p in some:
		steps.append({"go": Vector3.INF, "high": not up.is_empty(), "r": 1.0, "do": "cut", "t": [0.8, 2.2, 6.0, 2.0, 1.6, 6.0, 1.4, 9.0][clampi(int(e.f), 0, 7)], "face": p.xf.origin, "carry": "", "undo": free, "due": bag, "fn": func() -> void:
			_busy.erase(_key(p))
			if not G.build.parts.has(p.id):
				return
			var w := _off(p)
			for id: String in w:
				bag[id] = int(bag.get(id, 0)) + int(w[id])})
	steps.append({"go": s._by_depot(q), "r": 1.6, "do": "drop", "t": 0.6, "face": s.depot, "carry": _look(worth(some[0])), "undo": free, "due": bag, "fn": func() -> void:
		_give(bag)
		bag.clear()
		G.snd.at("place_wood", s.depot, -5.0)})
	for st: Dictionary in steps:
		st.due = bag  # в руках: см. Squad.in_hand
	return steps


## Где встать на земле у этой детали: снаружи борта, с той стороны, откуда человек идёт, или с той, где деталь.
static func _aside(y: Yard.Ship, c: Vector3, from: Vector3, more: float) -> Vector3:
	var o := y.xf.origin
	var x := (y.xf.basis.x * Vector3(1, 0, 1)).normalized()
	var z := x.cross(Vector3.UP)
	var e := (c - o).dot(z)
	e = signf(e) if absf(e) > 0.4 else 1.0 if (from - o).dot(z) >= 0.0 else -1.0
	var p := o + x * (c - o).dot(x) + z * e * (float(y.keel.data.get("w", 1.5)) * 1.04 + more)
	p.y = G.world.top(p.x, p.z)
	return p


## Мачту спускают втроём на канатах.
func _mast_shift(q: Person, p: Build.Piece) -> Array:
	var y := hull()
	if y == null:
		return []
	if _mast.is_empty():
		_mast = {"p": p, "men": 0, "t": 0.0, "need": clampi(s.mates.size(), 1, 3), "ready": 0}
	if int(_mast.men) >= int(_mast.need):
		return []
	var i := int(_mast.men)
	_mast.men = i + 1
	var foot := (_mast.p as Build.Piece).xf.origin
	var out := (y.xf.basis.z * Vector3(1, 0, 1)).normalized() * (float(y.keel.data.get("w", 1.5)) + 3.4 + i * 0.9)
	var by := foot + out + (y.xf.basis.x * Vector3(1, 0, 1)).normalized() * (i - 1) * 0.5
	by.y = G.world.top(by.x, by.z)
	var box := _mast
	return [{"go": by, "r": 1.0, "do": "haul", "t": 90.0, "face": foot, "carry": "", "undo": func() -> void:
		box.men = int(box.men) - 1
		if box.get("in%d" % i, false):
			box.ready = int(box.ready) - 1, "each": func() -> bool:
		if not box.get("in%d" % i, false):
			box["in%d" % i] = true
			box.ready = int(box.ready) + 1
		return box.get("over", false), "fn": Callable()}]


## Спускают: мачта поднимается из гнезда, ложится набок и сходит на землю или на палубу.
func _lower(dt: float) -> void:
	var p: Build.Piece = _mast.p
	if int(_mast.ready) < int(_mast.need) and float(_mast.t) <= 0.0:
		return
	var v := p.v
	if not _mast.has("node"):
		if hull() == null:
			_drop_mast()
			return
		var node := Node3D.new()
		var h: Node = v if v else G.folk
		h.add_child(node)
		var m := MeshInstance3D.new()
		m.mesh = G.mesh(p.mesh) if G.mesh(p.mesh) else null
		if p.node:
			for c: Node in p.node.find_children("*", "MeshInstance3D", true, false):
				m.mesh = (c as MeshInstance3D).mesh
				m.material_override = (c as MeshInstance3D).material_override
				break
		node.add_child(m)
		node.transform = p.xf
		_mast.node = node
		_mast.from = p.xf
		_mast.size = p.size
		_mast.got = _off(p)
		var y := hull()
		_mast.side = (y.xf.basis.z * Vector3(1, 0, 1)).normalized() if v == null else Vector3.RIGHT
		_mast.along = (y.xf.basis.x * Vector3(1, 0, 1)).normalized() if v == null else Vector3.FORWARD
		_mast.off = float(y.keel.data.get("w", 1.5)) + 1.4 if v == null else 0.8
	_mast.t = float(_mast.t) + dt
	var u := clampf(float(_mast.t) / HAUL, 0.0, 1.0)
	var from: Transform3D = _mast.from
	var size: Vector3 = _mast.size
	var lift := smoothstep(0.0, 0.25, u) * 0.7
	var turn := smoothstep(0.2, 0.85, u)
	var down := smoothstep(0.3, 1.0, u)
	var axis: Vector3 = (_mast.along as Vector3).cross(Vector3.UP).normalized()
	var at := from.origin + Vector3(0, lift, 0) + (_mast.side as Vector3) * float(_mast.off) * down
	var land_ := G.world.top(at.x, at.z) + 0.25 if v == null else Repair.rail(v, at.z, 1.0).y + 0.25
	at.y = lerpf(at.y, land_, down)
	if is_instance_valid(_mast.node):
		(_mast.node as Node3D).transform = Transform3D(Basis(axis, -PI * 0.5 * turn) * from.basis, at)
	if u >= 1.0:
		G.snd.at("thud", at if v == null else v.global_transform * at, 2.0)
		_drop_mast()


func _drop_mast() -> void:
	if _mast.is_empty():
		return
	_give(_mast.get("got", {}))  # легла или бросили на полпути - брёвна целы
	if _mast.has("node") and is_instance_valid(_mast.node):
		(_mast.node as Node).queue_free()
	_mast.over = true
	_mast = {}


# --- на воде


## Берег, куда складывать: не дальше сотни с небольшим метров.
static func _shore(v: Vehicle) -> Vector3:
	return Breaker.shore_near(v.global_position, Vector3.ZERO, Breaker.NEAR)


## Есть сходни - носят по ним, нет - вывешивают шлюпку.
func _craft() -> void:
	var v := s.vessel
	var land := _shore(v)
	if land == Vector3.INF:
		_quit()
		return
	if s.depot == Vector3.INF or s.depot.distance_to(land) > 60.0:
		s.depot = land
	if not Convoy.gangway(v, land).is_empty():
		return
	var list := s.breaker.craft(v).slice(0, 2)
	s.store["boat"] = maxi(0, s.count("boat") - list.filter(func(c: Variant) -> bool: return c == null).size())
	s.breaker.boats.clear()
	for i in list.size():
		var l := Lifeboat.hang(s.breaker, v, list[i], i, list.size())
		l.limit = Breaker.LOAD
		s.breaker.boats.append(l)
		s.boats.append(l)


## Полные шлюпки уходят к берегу, пустые ждут у борта.
func _boats() -> void:
	for l: Lifeboat in s.breaker.boats:
		if l._step != "hang" or l.freight.is_empty():
			continue
		var idle := _next(Vector3.INF).is_empty() and _busy.is_empty() and _mast.is_empty()
		if l.weight() < Breaker.LOAD * 0.75 and not idle:
			l.set_meta("call", false)  # работа ещё есть: у борта не ждут
			continue
		var men := s.breaker.people(s.vessel).filter(func(m: Dictionary) -> bool: return (s.person(m).brain as Mate).chore.is_empty() and s.breaker._far(m, l) < 2.0)
		if men.is_empty():
			l.set_meta("call", true)
			continue
		l.set_meta("call", false)
		l.ferry(men.slice(0, 2), _shore(s.vessel))


func _storm() -> bool:
	return G.water.amp > 1.05 or G.sky.wind > 0.86


## Работа на палубе: отодрать, донести до борта, в шлюпку или по сходням. true - занят.
func hand(mind: Mate, q: Person, dt: float) -> bool:
	if how != "sea" or step != "take" or mind.ship != s.vessel or s.vessel == null or mind.m.has("held"):
		return false
	var v := mind.ship
	if not mind.chore.is_empty() and not mind.chore.k in MINE:
		return false  # течь важнее
	mind.stride = 0.0
	mind.task = ""
	mind.tool = ""
	if mind.chore.is_empty():
		mind.ask_strip -= dt
		if mind.ask_strip > 0.0 or q.state == "sleep":
			return false
		mind.ask_strip = 0.5
		if _storm():
			if G.sky.time > _said:
				_said = G.sky.time + 0.2
				G.say(Lang.t("%s: штормит, разборку пережидаем") % s.word(), "bad")
			return false
		# Настил сняли из-под ног: спускаются на тот, что остался.
		var y := Repair.ground(v, (mind.post.at as Vector3).x, (mind.post.at as Vector3).z, (mind.post.at as Vector3).y + 0.3)
		if absf(y - (mind.post.at as Vector3).y) > 0.3:
			mind.post.at = Mate.on_deck(v, mind.post.at)
		var j := _job(mind)
		if j.is_empty():
			return false
		mind.chore = j
		j.m = mind.m
		j.held = {}
		s.mend.chores.append(j)
	var j := mind.chore
	j.seen = Time.get_ticks_msec()  # жив и при деле: см. Repair.tick
	q.state = "idle"
	match str(j.k):
		"wait":
			var l: Lifeboat = j.to if is_instance_valid(j.to) else null
			if l == null or l._step != "hang" or not l.get_meta("call", false) or s.mend._go(mind, q, j, dt, l.rim, Repair._face(Vector3(l.side, 0, 0)), 2.0):
				j.done = true
		"lower":
			_hold_rope(mind, q, j, dt)
		"pry":
			_pry(mind, q, j, dt)
	if j.get("done", false):
		s.mend._end(mind, q, j)
	return true


func _job(mind: Mate) -> Dictionary:
	for l: Lifeboat in s.breaker.boats:
		if l.get_meta("call", false) and l._step == "hang" and s.mend.chores.filter(func(j: Dictionary) -> bool: return j.k == "wait").size() < 2:
			return {"k": "wait", "to": l}
	var e := _next(mind.post.at)
	if e.is_empty():
		return {}
	if int(e.f) == 2:
		if _mast.is_empty():
			_mast = {"p": e.p, "men": 0, "t": 0.0, "need": clampi(s.breaker.people(s.vessel).size(), 1, 3), "ready": 0}
		if int(_mast.men) >= int(_mast.need):
			return {}
		_mast.men = int(_mast.men) + 1
		return {"k": "lower", "no": int(_mast.men) - 1, "box": _mast}
	_busy[_key(e.p)] = Time.get_ticks_msec()
	return {"k": "pry", "p": e.p, "f": int(e.f), "at": _stand(e.p, mind.post.at), "do": "go"}


## Где на палубе встать у этой детали.
func _stand(p: Build.Piece, from: Vector3) -> Vector3:
	var v := s.vessel
	var c := p.xf.origin
	var want := Vector3(c.x - signf(c.x) * 0.75 if absf(c.x) > 0.9 else c.x + 0.7, 0, c.z)
	var at := Mate.on_deck(v, want)
	at.x = clampf(at.x, -v._wide * 0.42, v._wide * 0.42)
	return at if at.distance_to(c) < 30.0 else from


func _hold_rope(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var box: Dictionary = j.box
	if box.get("over", false) or not is_same(box, _mast):
		j.done = true
		return
	if not j.has("aim"):
		var c: Vector3 = (box.p as Build.Piece).xf.origin
		j.aim = Mate.on_deck(s.vessel, Vector3([0.9, -0.9, 0.0][int(j.no)], 0, c.z + [0.9, 0.9, -1.3][int(j.no)]))
	if s.mend._go(mind, q, j, dt, j.aim, 0.0, 2.0):
		if not j.has("in"):
			j["in"] = true
			box.ready = int(box.ready) + 1
		q.state = "work"
		mind.task = "haul"


func _pry(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var p: Build.Piece = j.p
	if j.do != "carry":
		if not p in v.parts:
			_busy.erase(_key(p))
			j.done = true
			return
		_busy[_key(p)] = Time.get_ticks_msec()
		mind.tool = "axe"
		var c := p.xf.origin
		if s.mend._go(mind, q, j, dt, j.at, Repair._face((c - (j.at as Vector3)) * Vector3(1, 0, 1) + Vector3(0.001, 0, 0)), 1.9):
			j.beat = float(j.get("beat", 0.0)) + dt
			if float(j.beat) > 0.8:
				j.beat = 0.0
				q._work = 0.0
				G.snd.at("chop", v.global_transform * c, -8.0)
			if s.mend._work(mind, q, j, dt, "hew", [1.2, 3.0, 6.0, 2.4, 2.4][clampi(int(j.f), 0, 4)]):
				_busy.erase(_key(p))
				j.got = _off(p)
				j.held = j.got  # отвлекут по дороге - вернётся в запас, см. Repair.drop
				j.do = "carry"
				if (j.got as Dictionary).is_empty():
					j.done = true
		return
	s.mend._bear(q, _look(j.got))
	if Time.get_ticks_msec() - _pier_t > 2500:
		_pier_t = Time.get_ticks_msec()
		_pier = Convoy.gangway(v, _shore(v)) if s.breaker.boats.is_empty() else []
	var gang: Array = _pier if s.breaker.boats.is_empty() else []
	if not gang.is_empty():
		if s.mend._go(mind, q, j, dt, gang[0], 0.0, 1.6):
			var what: Dictionary = j.got
			var to := s.depot
			to.y = G.world.top(to.x, to.z) + 0.05
			j.got = {}
			j.held = {}
			_road.append(what)
			mind.trip = Trip.work(PackedVector3Array([v.global_transform * (gang[0] as Vector3), gang[1], to]), [{"t": 0.7, "face": to + Vector3(0.5, 0, 0), "fn": _arrive.bind(what), "undo": _arrive.bind(what)}], _look(what))
			mind.trip.task = "drop"
			mind.trip.after = func() -> void: q.collision_layer = 0
			j.done = true
		return
	var l := _free_boat(j.got)
	if l == null:
		if s.breaker.boats.is_empty():
			_give(j.got)
			j.held = {}
			j.done = true
		return  # ждёт с ношей, пока шлюпка вернётся
	if s.mend._go(mind, q, j, dt, l.rim, Repair._face(Vector3(l.side, 0, 0)), 1.6) and s.mend._work(mind, q, j, dt, "lift", 0.7):
		for id: String in (j.got as Dictionary).keys():
			var left := l.put(id, int(j.got[id]))
			got[id] = int(got.get(id, 0)) + int(j.got[id]) - left
			if left > 0:
				j.got[id] = left
			else:
				j.got.erase(id)
		G.snd.at("place_wood2", l.global_position, -10.0)
		j.done = (j.got as Dictionary).is_empty()


func _free_boat(what: Dictionary) -> Lifeboat:
	var kg := 0.0
	for id: String in what:
		kg = maxf(kg, Breaker._kg(id))
	for l: Lifeboat in s.breaker.boats:
		if l._step == "hang" and l.weight() + kg <= l.limit:
			return l
	return null


# --- сохранение


func save() -> Dictionary:
	var late := _late.duplicate()
	for what: Dictionary in _road + [_mast.get("got", {})]:
		for id: String in what:
			late[id] = int(late.get(id, 0)) + int(what[id])
	if not on():
		return {} if late.is_empty() else {"late": late}
	# Шлюпки с ростр висят у борта: в записи они снова на рострах, вывесят их заново.
	return {"how": how, "step": step, "got": got, "n": n, "total": total, "share": share, "pot": _pot, "late": late, "boats": s.breaker.boats.filter(func(l: Lifeboat) -> bool: return l._own == null).size()}


func restore(d: Dictionary) -> void:
	_late = d.get("late", {})
	how = d.get("how", "")
	step = d.get("step", "")
	got = d.get("got", {})
	n = int(d.get("n", 0))
	total = int(d.get("total", 0))
	share = float(d.get("share", DRY))
	_pot = d.get("pot", {})
	if int(d.get("boats", 0)) > 0:
		s.add("boat", int(d.boats))
	if how == "sea" and step == "take":
		step = "clear"  # шлюпки вывесят заново


func note() -> String:
	match step:
		"haul":
			return Lang.t("ведём на стапель")
		"woods":
			return Lang.t("ставим леса")
		"clear":
			return Lang.t("выгружаем всё с борта")
	return Lang.t("снято %d, осталось %d") % [n, maxi(0, total - n)]
