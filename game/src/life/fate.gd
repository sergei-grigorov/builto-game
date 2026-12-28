class_name Fate
extends RefCounted
## Судьба поселений. Каждому на роду написан потолок: хутор, деревня, город или портовый город. Помощь игрока поднимает его.
## Часть поселений со временем пустеет: люди уходят ватагами, стройка встаёт, дома без жильцов ветшают. В брошенное место
## потом приходят или приплывают новые люди и чинят развалины. Далеко от игрока всё это считается разом, когда он подходит.

const WAIT := 7.0  # самое раннее, через сколько суток брошенное место заселят снова
const OLD := 0.06  # доля мест, которые опустели ещё до игрока
const FALL: Array[float] = [0.10, 0.16, 0.28, 0.26]  # доля тех, кто опустеет: хутора, деревни, города, портовые города
static var WHY: Dictionary = Lang.deep({"trade": "торговля ушла в другие места", "soil": "земля перестала родить", "water": "колодцы обмелели", "hunger": "замучил голод", "ruin": "дома разорены", "war": "соседи не дают житья", "alone": "семей не осталось"})
## Что из построек новосёлы ставят заново целиком. Остальное чинят: возвращают на место то, что отвалилось.
const REDO: Array[String] = ["house", "rich", "hall", "barrack", "tall", "tower3", "manor", "stone2", "stone3", "craft", "smith", "tower", "barn", "store", "market"]
const KEEP: Array[String] = ["fire", "pier", "port", "wharf", "field", "well", "pen", "wall", "ring", "mend", "annex", "loft", "rebuild"]
const TRIM: Array[String] = ["window", "door", "shutter", "lantern_wall", "lantern_post", "candle", "lamp", "lamp_street", "lamp_tin", "lamp_deck", "lamp_anchor", "lamp_dish", "candlestick", "sconce", "chandelier_wheel", "brazier", "cloth", "chair", "sign"]
const ROOF: Array[String] = ["thatch", "shingle", "tiles", "sheet", "bough", "bough_fir"]

static var _work: Dictionary = {}  # деревня -> очередь ветшания: что отвалится следующим

var _t := 3.0
var _slow := 9.0
var _drop := 40.0
var _hive := 0.0
var _voyage: Dictionary = {}  # новосёлы ждут, пока найдут фарватер


func _init() -> void:
	_work = {}


static func _roll(v: Dictionary, k: String) -> float:
	return float(absi(hash(str(v.id) + k)) % 10000) / 10000.0


static func holds(v: Dictionary) -> bool:
	return v.has("ebb") or v.has("empty")


# --- потолок


## Ступень, выше которой место само не поднимется: 0 хутор, 1 деревня, 2 город, 3 портовый город.
static func birth(v: Dictionary) -> int:
	if not v.has("rank") and Layout.fits(v) and (not v.get("born", false) or v.has("hist")):
		v.rank = _lot(v)
	if not v.has("rank"):
		var h := _roll(v, "rank")
		var deep: bool = G.folk._shore(v) and Harbor.water(v, 14.0) > 1.8
		var cut: Array = [0.10, 0.40, 0.72] if deep else [0.24, 0.66, 0.94]
		v.rank = 0 if h < cut[0] else 1 if h < cut[1] else 2 if h < cut[2] else 3
	return int(v.rank)


## Как были рассеяны поселения: на округу в километр - один город, и только у глубокой воды, на ту же округу - не больше одного села с рынком,
## а вокруг деревни и хутора, их больше всего.
static func _lot(v: Dictionary) -> int:
	var id: String = v.id
	if id.ends_with("h"):
		return 0
	var small := 0 if _roll(v, "rank") < 0.62 else 1
	if not id.contains(",") or id.ends_with("r"):
		return small
	var c := Vector2i(int(id.get_slice(",", 0)), int(id.get_slice(",", 1)))
	var big := Vector2i(floori(c.x / 3.0), floori(c.y / 3.0))
	# Город - только в четырёх клетках из девяти, с одного края: тогда от города до города не меньше пятисот метров.
	var one := absi(hash([G.seed_value, "city", big.x, big.y])) % 4
	if c - big * 3 == Vector2i(one % 2, one / 2):
		return 3 if G.folk._shore(v) and Harbor.water(v, 14.0) > 1.8 else 2
	var two := absi(hash([G.seed_value, "town", big.x, big.y])) % 9
	return 2 if c - big * 3 == Vector2i(two % 3, two / 3) else small


## Ступень с учётом игрока. Друг поднимает хутор до деревни, а село из деревни и город из села выходят только у того, кто там свой.
## Поднятое не отнимают.
static func rank(v: Dictionary) -> int:
	var up := (2 if birth(v) == 0 else 1) if int(v.rep) >= 80 else 1 if int(v.rep) > 12 and birth(v) == 0 else 0
	var was := int(v.get("lift", 0))
	if up > was:
		v.lift = up
		if v.get("seen", false) and birth(v) + was < 3 and G.folk._live.has(v.id):
			G.say(Lang.t("%s: с тобой дела пошли в гору, будем расти дальше") % v.name, "ok")
	return clampi(birth(v) + int(v.get("climb", 0)), 0, maxi(2, birth(v))) if int(v.get("lift", 0)) == 0 else mini(3, birth(v) + maxi(int(v.lift), int(v.get("climb", 0))))


## Сколько построек вмещает место.
static func cap(v: Dictionary) -> int:
	var k := Ages.vigor(v)
	if v.has("hist") and rank(v) == 0:
		return 5 + int(5.0 * k)  # от двух до четырёх дворов
	return [6 + int(5.0 * k), 12 + int(10.0 * k), 26 + int(20.0 * k), Ages.CITY][rank(v)]


# --- упадок


## День, когда место начнёт пустеть. Меньше нуля - брошено ещё до игрока.
static func doom(v: Dictionary) -> float:
	if not v.has("doom"):
		var d := 1e9
		if not v.get("wild", false) and not v.has("folks"):
			var known: bool = v.get("ready", false)
			var far: bool = G.game == null or G.flat(v.p).distance_to(G.flat(G.game.spawn)) > 450.0
			if not known and far and birth(v) > 0 and _roll(v, "old") < OLD:
				d = -14.0 - 22.0 * _roll(v, "when")
				if birth(v) >= 2:
					v.town = true  # здесь стоял целый город
			elif far and _roll(v, "fall") < FALL[birth(v)]:
				d = (G.sky.time if known else 0.0) + 14.0 + 50.0 * _roll(v, "when")
		v.doom = d
	return float(v.doom)


## Довести судьбу до сегодняшнего дня. Вдали люди уходят и приходят без свидетелей.
static func live(v: Dictionary) -> void:
	if not v.get("ready", false):
		return
	for i in 4:
		if v.has("empty"):
			var back := due(v)
			if G.sky.time < back or near(v, 260.0):
				return
			revive(v, back)
			Kin.found(v, 3 + int(3.0 * _roll(v, "men%d" % int(v.lives))))
		elif v.has("ebb"):
			_drain(v)
			if not v.has("empty"):
				return
		elif G.sky.time > doom(v):
			if int(v.rep) > 12:
				v.doom = G.sky.time + 25.0  # там, где игрок друг, просто так не разбегаются
				return
			wane(v, ["trade", "soil", "water"][absi(hash(str(v.id) + "why")) % 3], float(v.doom))
		else:
			return


## Когда в брошенное место придут новые люди. Трети мест не везёт: туда не придёт никто.
static func due(v: Dictionary) -> float:
	var n := int(v.get("lives", 0))
	return float(v.empty) + WAIT + 14.0 * _roll(v, "wait%d" % n) if _roll(v, "back%d" % n) < 0.68 else 1e9


static func near(v: Dictionary, r: float) -> bool:
	return G.player != null and G.flat(v.p).distance_to(G.flat(G.player.global_position)) < r


## Место начинает пустеть: стройку бросают как есть, люди собирают вещи.
static func wane(v: Dictionary, why: String, t := -1e9) -> void:
	if holds(v):
		return
	v.ebb = {"t": G.sky.time if t < -1e8 else t, "why": why, "n": maxi(1, int(v.pop)), "span": 4.5 + 4.0 * _roll(v, "span"), "rep": int(v.rep)}
	if v.has("lot"):
		Ruins.halt(v)
	if v.get("crew"):
		v.queue = (v.crew as Crew).rest()
		v.stage = ""
	if not (v.queue as Array).is_empty() and not (v.done as Array).is_empty() and REDO.has(v.done[-1]):
		(v.get_or_add("ruin", {}) as Dictionary)[str((v.done as Array).size() - 1)] = 1
	v.queue = []
	v.stage = ""
	v.erase("site")
	v.erase("want")
	if v.get("seen", false) and near(v, 420.0):
		G.say(Lang.t("%s: %s, люди начинают уезжать") % [v.name, WHY[why]], "bad")


static func _drain(v: Dictionary) -> void:
	var e: Dictionary = v.ebb
	var k := (G.sky.time - float(e.t)) / float(e.span)
	# Помогли - передумали.
	if k < 0.8 and (not Kin.lonely(v) if e.why == "alone" else e.why == "hunger" and Larder.days(v) > 4.5 or int(v.rep) >= int(e.rep) + 14):
		v.erase("ebb")
		v.doom = G.sky.time + 30.0
		if v.get("seen", false) and near(v, 420.0):
			G.say(Lang.t("%s: люди передумали уезжать") % v.name, "ok")
		return
	var left := maxi(0, ceili(float(e.n) * (1.0 - k)))
	var go := int(v.pop) - left
	if go > 1 or go > 0 and left == 0:
		shed(v, go)
	if left == 0:
		desert(v, float(e.t) + float(e.span))


## Уходят n человек. При игроке - ватагой на глазах, вдали - просто прибавляется у соседей.
static func shed(v: Dictionary, n: int) -> void:
	n = mini(n, int(v.pop))
	var to := haven(v)
	if not near(v, 260.0):
		# Половина оседает у соседей, остальные расходятся дальше.
		for m: Dictionary in Kin.crowd(v, n):
			if not to.is_empty() and n % 2 == 0 and int(to.pop) < Folk.crowd(to):
				Kin.enter(to, m)
			n -= 1
		if int(v.pop) < 1 and not to.is_empty():
			var b := {}
			Kin.bring(v, b)
			Kin.settle_kids(to, b.get("kids", []))
		return
	var men := Kin.crowd(v, n)
	var b := G.folk.exodus.depart(men, v.fire + Vector3(4, 0, 4), "free")
	if int(v.pop) < 1:
		Kin.bring(v, b)
	b.t = 0.0
	b.why = Lang.t("Ушли из деревни %s: %s") % [v.name, WHY[v.ebb.why] if v.has("ebb") else WHY.trade]
	b.to = to.get("id", "")
	b.way = [G.arr(to.p)] if not to.is_empty() else []
	if v.get("seen", false):
		G.say(Lang.t("%s: ещё %d чел. собрали вещи и ушли") % [v.name, n], "bad")


## Куда уходят: к живым соседям, лучше в город.
static func haven(v: Dictionary) -> Dictionary:
	var best := {}
	var bd := 1300.0
	for w in G.folk.around(v.p, 2, true):
		if w.id == v.id or holds(w) or w.has("razed") or not Exodus._dry(v.p, w.p):
			continue
		var d := G.flat(w.p).distance_to(G.flat(v.p)) - (450.0 if w.get("city", false) else 260.0 if w.get("town", false) else 0.0)
		if d < bd:
			bd = d
			best = w
	return best


## Дети остались без взрослых: их берут к себе ближайшие соседи. b.kids - кто, skip - откуда ушли.
static func shelter(b: Dictionary, p: Vector3, skip := "") -> void:
	var list: Array = b.get("kids", [])
	b.erase("kids")
	if list.is_empty():
		return
	var to := haven({"id": skip, "p": p})
	if to.is_empty():
		var bd := INF
		for w in G.folk.around(p, 4):
			var d := G.flat(w.p).distance_to(G.flat(p))
			if w.id != skip and d < bd:
				bd = d
				to = w
	if not to.is_empty():
		Kin.settle_kids(to, list)


## Последние ушли: место ничьё. Репутации, долгов и вражды здесь больше нет.
static func desert(v: Dictionary, t: float) -> void:
	var why: String = v.ebb.why if v.has("ebb") else "trade"
	v.empty = t
	v.left = why
	Kin.blame(v, why if int(v.pop) > 0 or v.has("ebb") else "alone")
	var left := {}
	Kin.bring(v, left)
	shelter(left, v.p, v.id)
	Kin.clear(v)
	v.quest = {}
	v.rep = 0
	for k: String in ["ebb", "feuds", "wanted", "banned", "bitter", "lord", "convicts", "tear", "folks", "new", "want", "razed", "scar", "owed"]:
		if k != "folks" or not str(v.id).begins_with("n"):
			v.erase(k)
	v.lost = {}
	v.whole = {}
	for k: String in G.folk.villages:
		if G.folk.villages[k].get("lord", "") == v.id:
			G.folk.villages[k].erase("lord")
	var W := G.folk.war
	for w: Dictionary in W.wars.duplicate():
		if w.a == v.id or w.b == v.id:
			W.wars.erase(w)
	for s: Vehicle in Harbor.ships_of(v):
		if G.folk.harbor._idle(s):
			s.folk = ""  # брошенные лодки ничьи
	if G.folk._live.has(v.id):
		hush(v)
		if v.get("seen", false):
			G.say(Lang.t("%s: ушли последние жители. Место брошено") % v.name, "bad")


## Пусто: ни людей, ни огня.
static func hush(v: Dictionary) -> void:
	for q: Variant in G.folk.people.duplicate():
		if is_instance_valid(q) and (q as Person).village == v and (q as Person).brain == null:
			(q as Person).depart()
	for f in G.fires.list:
		if f.global_position.distance_to(v.fire) < 40.0 and f.kind != "campfire":
			f.fuel = 0.0


# --- ветшание


## Какая доля отвалилась к этому дню: мелочь, крыши, стены.
static func worn(age: float) -> Array[float]:
	return [clampf((age - 0.6) / 4.0, 0.0, 1.0), 0.94 * clampf((age - 3.0) / 7.0, 0.0, 1.0), 0.66 * clampf((age - 8.0) / 15.0, 0.0, 1.0)]


## Пора ли ветшать дальше.
static func rotting(v: Dictionary) -> bool:
	return v.has("empty") and v.get("ready", false) and G.sky.time - float(v.get("rot_at", -99.0)) > 0.7


## Шаг ветшания: сперва по два участка за раз собираем, из чего они сложены, потом снимаем до most деталей.
static func rot(v: Dictionary, most := 24) -> void:
	var w: Dictionary = _work.get(v.id, {})
	if w.is_empty():
		w = {"i": 0, "seen": {}, "a": [], "b": [], "c": [], "plots": {}}
		_work[v.id] = w
	var n := mini((v.done as Array).size(), (v.plots as Array).size())
	if int(w.i) < n:
		for k in 2 if most < 1000 else n:
			if int(w.i) < n:
				_survey(v, w, int(w.i))
				w.i = int(w.i) + 1
		if int(w.i) >= n:
			for k: String in ["a", "b", "c"]:
				(w[k] as Array).sort()
				(w[k] as Array).reverse()
			if not v.has("rot"):
				v.rot = {"a": (w.a as Array).size(), "b": (w.b as Array).size(), "c": (w.c as Array).size()}
		if most < 1000:
			return
	var want := worn(G.sky.time - float(v.empty))
	var room := most
	G.build.lifting = true
	for q in 3:
		var k: String = ["a", "b", "c"][q]
		var list: Array = w[k]
		var stay := int(float(v.rot[k]) * (1.0 - want[q]))
		while list.size() > stay and room > 0:
			_shed_piece(v, list.pop_front(), w)
			room -= 1
	if room > 0:
		_loose(v, w)
		v.rot_at = G.sky.time
	G.build.lifting = false


## Детали одного участка: [очередь, номер, участок]. Стены осыпаются сверху, одни дома быстрее других.
static func _survey(v: Dictionary, w: Dictionary, i: int) -> void:
	var kind: String = v.done[i]
	if KEEP.has(kind) or Folk.FLEET.has(kind):
		return
	var at := G.vec(v.plots[i])
	var key := Vector2i(roundi(at.x), roundi(at.z))
	if w.plots.has(key):
		return
	w.plots[key] = i
	var big := kind in ["hall", "barrack", "tall", "tower3", "manor", "stone2", "stone3", "pub", "block", "belfry"]
	var r := 6.6 if big else 4.9
	var tall := 1.0
	var ids := []
	for id in G.build.structure.near(at + Vector3(0, 4.0, 0), 11.0 if big else 7.5):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.folk == 0 or p.v or w.seen.has(id) or G.flat(p.xf.origin - at).length() > r or p.item in ["chest", "barrel"]:
			continue
		if p.item in ["block", "ashlar"] and p.size.x > 3.0 and p.size.z > 3.0:
			continue  # основание остаётся
		w.seen[id] = true
		ids.append(p)
		tall = maxf(tall, p.xf.origin.y - at.y)
	var own := _roll(v, "wear%d" % i)
	for p: Build.Piece in ids:
		var h := (p.xf.origin.y - at.y) / tall + _roll(v, "p%d" % p.id) * 0.12
		if TRIM.has(p.item) or p.data.has("poly"):
			(w.a as Array).append([_roll(v, "t%d" % p.id), p.id, i])
		elif ROOF.has(p.item):
			(w.b as Array).append([own * 0.6 + _roll(v, "r%d" % p.id) * 0.4, p.id, i])
		elif p.fix == "" and h > 0.12:
			(w.c as Array).append([h + own * 0.9, p.id, i])


static func _shed_piece(v: Dictionary, q: Array, _w: Dictionary) -> void:
	var p: Build.Piece = G.build.parts.get(int(q[1]))
	if p == null:
		return
	_note(v, p, int(q[2]))
	var lay: bool = p.stuff in ["wood", "stone"] and p.fix == "" and not p.data.has("poly") and absi(hash([v.id, p.id])) % 9 == 0 and int(v.get("rubble", 0)) < 46 and p.size.x < 6.0
	var item := p.item
	var size := p.size
	var at := p.xf.origin
	G.build.remove(p.id)
	if lay:
		v.rubble = int(v.get("rubble", 0)) + 1
		_lie(item, size, at, _roll(v, "y%d" % int(q[1])) * TAU)


## Чего лишилась постройка: дома потом ставят заново, прочее чинят по этому списку.
static func _note(v: Dictionary, p: Build.Piece, i: int) -> void:
	if REDO.has(v.done[i]):
		if p.fix == "" and not TRIM.has(p.item):
			(v.get_or_add("ruin", {}) as Dictionary)[str(i)] = 1
		return
	var d := p.data.duplicate(true)
	d.erase("items")
	((v.get_or_add("gone", {}) as Dictionary).get_or_add(str(i), []) as Array).append([p.item, G.xf_arr(p.xf), G.arr(p.size), d])


## Упавшая деталь лежит рядом по уклону земли.
static func _lie(item: String, size: Vector3, from: Vector3, a: float) -> void:
	var c := from + Vector3(cos(a), 0, sin(a)) * 2.6
	var d := Vector3(cos(a * 3.0), 0, sin(a * 3.0)) * size.x * 0.45
	var p := c - d
	var q := c + d
	if G.world.water_level(c.x, c.z) > -900.0:
		return
	p.y = G.world.top(p.x, p.z)
	q.y = G.world.top(q.x, q.z)
	if absf(p.y - q.y) > size.x * 0.6:
		return
	var x := (q - p).normalized()
	var z := x.cross(Vector3.UP).normalized()
	G.build.add(item, Transform3D(Basis(x, z.cross(x), z), (p + q) * 0.5 + Vector3(0, size.y * 0.5 - 0.05, 0)), size, {"folk": 1, "nail": true, "trek": 1}, true)


## Что осталось висеть ни на чём, тоже падает.
static func _loose(v: Dictionary, w: Dictionary) -> void:
	for turn in 3:
		var fell := false
		for k: String in ["a", "b", "c"]:
			for q: Array in (w[k] as Array).duplicate():
				var p: Build.Piece = G.build.parts.get(int(q[1]))
				if p == null:
					w[k].erase(q)
				elif G.build.structure.neighbors(p.id).is_empty() and not G.build._grounded(p):
					_shed_piece(v, q, w)
					w[k].erase(q)
					fell = true
		if not fell:
			return


## Игрок рядом с руинами: изредка что-нибудь отваливается на глазах.
func _crumble(v: Dictionary) -> void:
	var w: Dictionary = _work.get(v.id, {})
	if w.is_empty():
		return
	var age := G.sky.time - float(v.empty)
	for k: String in ["a", "b", "c"] if age < 4.0 else ["b", "c", "a"] if age < 11.0 else ["c", "b"]:
		for q: Array in (w[k] as Array).slice(0, 30):
			var p: Build.Piece = G.build.parts.get(int(q[1]))
			if p == null:
				w[k].erase(q)
				continue
			var d := p.xf.origin.distance_to(G.player.global_position)
			if d < 6.0 or d > 46.0:
				continue
			w[k].erase(q)
			_note(v, p, int(q[2]))
			Fx.dust(p.xf.origin, 1.1)
			G.snd.any("creak", 3, p.xf.origin, -2.0)
			G.build.knock(p.id, Vector3(G.rng.randf_range(-0.6, 0.6), 0, G.rng.randf_range(-0.6, 0.6)))
			return


## Игрок вошёл в брошенное место.
func enter(v: Dictionary) -> void:
	v.erase("grew")
	hush(v)
	if not v.get("seen", false) or G.sky.time - float(v.get("told_at", -9.0)) < 0.5:
		return
	v.told_at = G.sky.time
	G.say(Lang.t("%s: здесь никого. Говорят, %s, и люди ушли") % [v.name, WHY.get(v.get("left", "trade"), WHY.trade)])


# --- новая жизнь


## Место снова живое: люди пришли, прошлое забыто, дома чинят по одному.
static func revive(v: Dictionary, t := -1.0) -> void:
	if v.has("empty"):
		Ruins.weather(v, (G.sky.time if t < 0.0 else t) - float(v.empty))
		if G.folk.quarter.towns.has(v.id):
			(G.folk.quarter.towns[v.id] as Quarter.Town).dirty = true
	for k: String in ["empty", "ebb", "town", "city", "city_at", "masonry", "cast", "next_lot", "trod", "rubble", "rot", "rot_at", "owed", "told", "want", "traffic", "starve", "poor"]:
		v.erase(k)
	_work.erase(v.id)
	v.lives = int(v.get("lives", 0)) + 1
	v.rep = 0
	Kin.clear(v)
	v.food = 12.0
	v.stock = {}
	v.coins = 30
	v.work = 1.0
	v.last = G.sky.time if t < 0.0 else t
	v.doom = v.last + 45.0 + 70.0 * _roll(v, "again%d" % int(v.lives))


## Семей под целой крышей меньше, чем домов: столько мест пропало в развалинах.
static func broken(v: Dictionary) -> int:
	var n := 0
	for k: String in v.get("ruin", {}):
		if int(k) < (v.done as Array).size():
			n += int(Folk.UNITS.get(v.done[int(k)], 0))
	return n


## Взяться за следующую развалину. quick - вдали, без свидетелей: остатки убираем сразу.
static func mend(v: Dictionary, quick := false) -> bool:
	if holds(v) or v.has("tear") or not (v.queue as Array).is_empty() or G.folk._lost(v) >= 0:
		return false
	var ruin: Dictionary = v.get("ruin", {})
	while not ruin.is_empty():
		var k: String = ruin.keys()[0]
		if G.folk.homes(v) == 0:
			# Жить негде: сперва дом, а кузница и навесы подождут.
			for e: String in ruin:
				if int(e) < (v.done as Array).size() and Folk.UNITS.has(v.done[int(e)]):
					k = e
					break
		ruin.erase(k)
		var i := int(k)
		if i >= mini((v.done as Array).size(), (v.plots as Array).size()):
			continue
		var at := G.vec(v.plots[i])
		var ids := _rest_of(at, v.done[i])
		var lost: Dictionary = v.get_or_add("lost", {})
		var tent: bool = not quick and G.folk.homes(v) == 0 and not lost.has(k)
		lost[k] = G.folk._refuge(v, at) if tent else {"at": G.arr(at), "beds": [], "kind": "none"}
		(v.get_or_add("whole", {}) as Dictionary).erase(k)
		(v.get("fit", {}) as Dictionary).erase(k)
		(v.get("loft", {}) as Dictionary).erase(k)
		(v.get("annex", {}) as Dictionary).erase(k)
		v.bonus = int(v.get("bonus", 0)) + 1  # чинят, а не строят новое: очередь построек не сдвигается
		if quick:
			G.build.lifting = true
			for id: int in ids:
				G.build.remove(id)
			G.build.lifting = false
		elif not ids.is_empty():
			ids.sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.y > (G.build.parts[b] as Build.Piece).xf.origin.y)
			v.tear = ids
		if not quick and v.get("seen", false):
			G.say(Lang.t("%s: разбирают развалину, на её месте поставят новый дом") % v.name, "ok")
		return true
	v.erase("ruin")
	return _patch(v)


## Остатки постройки на участке.
static func _rest_of(at: Vector3, kind: String) -> Array:
	var big := kind in ["hall", "barrack", "tall", "tower3", "manor", "stone2", "stone3"]
	var out := []
	for id in G.build.structure.near(at + Vector3(0, 4.0, 0), 11.0 if big else 7.5):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.v == null and G.flat(p.xf.origin - at).length() < (6.6 if big else 4.9):
			out.append(id)
	return out


## Острог, таверну, помост и прочее не сносят: возвращают отвалившееся на место.
static func _patch(v: Dictionary) -> bool:
	var gone: Dictionary = v.get("gone", {})
	if gone.is_empty():
		v.erase("gone")
		return false
	var k: String = gone.keys()[0]
	var list: Array = gone[k]
	gone.erase(k)
	list.reverse()
	v.done.append("mend")
	v.plots.append(v.plots[int(k)])
	v.bonus = int(v.get("bonus", 0)) + 1
	v.queue = list.map(func(q: Array) -> Array: return [q[0], G.arr_xf(q[1]), G.vec(q[2]), q[3]])
	v.site = G.vec(v.plots[int(k)])
	if v.get("crew"):
		(v.crew as Crew).begin("mend")
	if v.get("seen", false) and G.folk._live.has(v.id):
		G.say(Lang.t("%s: чинят старую постройку") % v.name, "ok")
	return true


## Новосёлы идут на глазах: пешком или, если место у воды, на судне соседей.
func come(v: Dictionary) -> void:
	var from := donor(v)
	if _abed(from):
		return
	v.called = G.sky.time
	if from.is_empty():
		return
	# Уходят настоящие соседи: у них станет на столько же меньше.
	var men := Kin.pick(from, mini(3 + G.rng.randi() % 3, int(from.pop) - 4), true).map(func(i: int) -> Dictionary: return Kin.take(from, i))
	if men.is_empty() or _voyage.is_empty() and G.rng.randf() < 0.6 and _embark(v, from, men):
		return
	walk(v, from, men)


## Пешая ватага: появляется в стороне, откуда идёт, вне глаз игрока.
func walk(v: Dictionary, from: Dictionary, men: Array) -> Dictionary:
	var d := ((from.p as Vector3) - (v.p as Vector3)) * Vector3(1, 0, 1)
	var at: Vector3 = v.p + d.normalized() * minf(150.0, d.length() * 0.5)
	for i in 12:
		var p: Vector3 = v.p + d.normalized().rotated(Vector3.UP, (i % 2 * 2 - 1) * i * 0.25) * minf(150.0, d.length() * 0.5)
		if Exodus.land(p.x, p.z) and Exodus._dry(p, v.p) and not Brain.seen(p + Vector3(0, 2, 0), 120.0):
			at = p
			break
	var b := G.folk.exodus.depart(men, at, "free")
	b.t = 0.0
	b.to = v.id
	b.way = [G.arr(v.p)]
	b.why = Lang.t("Идём обживать брошенное место: %s") % v.name
	return b


static func donor(v: Dictionary) -> Dictionary:
	var best := {}
	var bp := 7
	for w in G.folk.around(v.p, 3, true):
		if w.id != v.id and not holds(w) and int(w.pop) > bp:
			bp = int(w.pop)
			best = w
	return best


## Снарядить судно с новосёлами: фарватер ищут рабочие потоки, рейс ведёт Harbor.
func _embark(v: Dictionary, from: Dictionary, men: Array) -> bool:
	if not G.folk._shore(v) or not from.get("born", false) or not G.folk._shore(from) or Harbor.water(from, 13.0) < 1.5 or G.folk.harbor.trips.size() > 3:
		return false
	var mine := Harbor.ships_of(from).filter(G.folk.harbor._idle)
	var start: Vector3 = (mine[0] as Vehicle).global_position if not mine.is_empty() else Harbor.dock(from, 7.0)
	if mine.is_empty() and not Dockside.hidden(start):
		return false
	var q := {"v": v, "a": from, "men": men, "way": null, "s": mine[0] if not mine.is_empty() else null, "at": start}
	_voyage = q
	var l: float = (mine[0] as Vehicle)._len if not mine.is_empty() else 7.0
	var need := (mine[0] as Vehicle).draft() + 0.15 if not mine.is_empty() else float(Harbor.DRAFT.get("sloop", 1.0)) + 0.1
	G.ask(q, "way", func() -> Array: return Harbor.route(start, v, l, need))
	return true


func _sail() -> void:
	if _voyage.is_empty() or _voyage.way == null:
		return
	var q := _voyage
	_voyage = {}
	var v: Dictionary = q.v
	var from: Dictionary = q.a
	if (q.way as Array).is_empty() or not v.has("empty"):
		if v.has("empty"):
			walk(v, from, q.men)
		else:
			for m: Dictionary in q.men:
				Kin.enter(from, m)  # место уже заняли: остаются дома
		return
	var s: Vehicle = q.s if is_instance_valid(q.s) else null
	if s == null:
		s = Shipwright.spawn("sloop", Transform3D(Basis(Vector3.UP, float(from.shore[2])), q.at), 3)
		s.folk = str(from.id)
		s.moored = true
	if not G.folk.harbor.set_out(from, v, s, q.way):
		walk(v, from, q.men)
		return
	var t: Dictionary = G.folk.harbor.trips[-1]
	t.settlers = q.men
	if v.get("seen", false):
		G.say(Lang.t("В брошенное место %s снарядили судно с новосёлами") % v.name, "ok")


var _walks: Dictionary = {}  # рейс у причала -> кто из новосёлов уже сходит: [человек, запись]


const ROWED := 170.0  # пока игрок ближе, начатую на глазах ходку довозят на глазах


## Судно с новосёлами дошло: сходят на берег и остаются. С рейда их свозит шлюпка, см. Settlers, у причала идут по сходням. Без игрока
## идёт то же самое, только по часам, ходка за ходкой: подплывёт посреди высадки - застанет тех, кого ещё не свезли. Пока сошли не
## все, судно не уходит: см. Harbor._sail.
func _landing() -> void:
	for t: Dictionary in G.folk.harbor.trips:
		if not t.has("settlers") or not t.leg in ["stay", "home"]:
			continue
		var v: Dictionary = G.folk.villages.get(t.to, {})
		var s: Vehicle = t.ship if is_instance_valid(t.ship) else null
		var boat := G.folk.dockside.tenders.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Settlers and not (n as Tender).done and is_same((n as Tender).t, t))
		if v.is_empty():
			t.erase("settlers")
			continue
		var busy: bool = not boat.is_empty() or _walks.has(t.id)
		var far := s == null or s.global_position.distance_to(G.player.global_position) > (ROWED if busy else Harbor.SHOW)
		if far or t.leg == "home":
			_unseen(t, s, v, boat)
			continue
		t.erase("ferry")
		var g := Boarding.gate(v, s)
		if not g.is_empty() and boat.is_empty():
			_by_gate(t, s, v, g)
		elif boat.is_empty() and not _walks.has(t.id) and Freight.working():
			var o := Settlers.new()
			o.host = G.folk.dockside
			o.t = t
			o.ship = s
			o.b = v
			G.folk.add_child(o)
			o.start()
			G.folk.dockside.tenders.append(o)


## Без игрока: очередная ходка занимает столько же, сколько на глазах. Кого он видел в шлюпке, те уже на берегу.
func _unseen(t: Dictionary, s: Vehicle, v: Dictionary, boat: Array) -> void:
	for n: Settlers in boat:
		if n._step in ["row", "camp"]:
			Settlers.settle(v, t, n.riders, false)
		n.riders.map(func(r: Array) -> void: _dismiss(r[0]))
		n.riders = []
		n.done = true
	if _walks.has(t.id):
		var list: Array = _walks[t.id]
		_walks.erase(t.id)
		Settlers.settle(v, t, list, false)
		list.map(func(r: Array) -> void: _dismiss(r[0]))
	var left: Array = t.get("settlers", [])
	if left.is_empty():
		t.erase("settlers")
		return
	if s == null or t.leg == "home":
		t.erase("settlers")  # судна нет или оно уже ушло: сойти успели все
		Exodus.join(v, left, "free")
		return
	var one := (G.flat(s.global_position).distance_to(G.flat(Harbor.dock(v, s._len))) * 2.0 / Tender.ROW + 75.0) / Sky3D.DAY
	if not t.has("ferry"):
		t.ferry = G.sky.time
	var runs := int(Freight.shift(float(t.ferry), G.sky.time) / one)  # ночью не возят
	if runs > 0:
		t.ferry = G.sky.time
	for i in runs:
		if not t.has("settlers"):
			break
		Settlers.settle(v, t, (t.settlers as Array).slice(0, Settlers.ABOARD).map(func(m: Dictionary) -> Array: return [null, m]), false)
	if not t.has("settlers") and near(v, 260.0):
		G.say(Lang.t("%s: новосёлы сошли на берег") % v.name, "ok")


static func _dismiss(q: Variant) -> void:
	if is_instance_valid(q) and (q as Person).brain:
		(q as Person).brain.done = true


## У причала: по одному из трюма на сходни. Сошли все - остались жить.
func _by_gate(t: Dictionary, s: Vehicle, v: Dictionary, g: Dictionary) -> void:
	var list: Array = _walks.get_or_add(t.id, [])
	if list.size() < (t.settlers as Array).size():
		var b := Settlers.Passenger.new()
		b.ashore = true
		var foot := Boarding.beside(g.foot, list.size() % 4)
		var q := Settlers.person(t.settlers[list.size()], s, foot, b, null)
		list.append([q, t.settlers[list.size()]])
	elif not Settlers._climbing(list.map(func(r: Array) -> Variant: return r[0])):
		_walks.erase(t.id)
		Settlers.settle(v, t, list)


# --- заботы поселения


## Беды копятся: голод, чёрная полоса, проигранные войны, разорение.
static func trouble(v: Dictionary) -> void:
	var day := clampf(G.sky.time - float(v.get("care", G.sky.time)), 0.0, 5.0)
	v.care = G.sky.time
	if holds(v) or v.get("wild", false) or int(v.pop) < 1:
		return
	v.starve = maxf(0.0, float(v.get("starve", 0.0)) + (day if Larder.hungry(v) else -day * 0.5))
	if v.has("traffic"):
		v.traffic = maxf(0.0, float(v.traffic) - day * 0.5)
	if v.has("razed") and float(v.razed) != float(v.get("razed_was", -1.0)):
		v.razed_was = v.razed
		Ruins.sack(v, 0.4)
		if G.sky.time - float(v.razed) < 2.0 and G.rng.randf() < 0.55:
			wane(v, "ruin")
			return
	var lord: String = v.get("lord", "")
	if lord != v.get("lord_was", ""):
		v.lord_was = lord
		if lord != "":
			v.beaten = int(v.get("beaten", 0)) + 1
			if int(v.beaten) >= 2 and G.rng.randf() < 0.45:
				v.beaten = 0
				wane(v, "war")
				return
	plough(v)
	if float(v.starve) > 3.0:
		v.starve = 0.0
		if G.rng.randf() < 0.5:
			wane(v, "hunger")


## Едоков больше, чем еды: прежде домов распахивают ещё один огород. И там, где игрока нет, тоже.
static func plough(v: Dictionary, now := false) -> bool:
	if holds(v) or v.get("want") is String or int(v.get("over", 0)) >= 6 or v.get("new", false) or (v.done as Array).size() < 7:
		return false
	if not now and float(v.get("starve", 0.0)) <= 0.8 or not fits(v, "field"):
		return false
	v.want = "field"
	return true


## Не справляются с потоком: людей больше, чем мест или еды, судов больше, чем причалов. Тогда нужное строят вне очереди и даже
## сверх потолка.
static func press(v: Dictionary) -> void:
	if holds(v) or v.get("want") is String or int(v.get("over", 0)) >= 6 or v.get("new", false) or (v.done as Array).size() < 7:
		return
	if plough(v):
		return
	var want := ""
	if int(v.pop) >= F_homes(v) * 3 or (v.get("kids", []) as Array).size() + int(v.pop) > F_homes(v) * 3:
		want = "barrack" if fits(v, "barrack") else "loft" if fits(v, "loft") else "house"
	else:
		var berths := 0
		if v.has("port"):
			berths = (v.port.get("berths", []) as Array).size() + (v.port.get("roads", []) as Array).size() + 2
		elif (v.done as Array).has("wharf"):
			berths = 4
		elif (v.done as Array).has("pier"):
			berths = 2
		if berths > 0 and (Harbor.ships_of(v).size() > berths or float(v.get("traffic", 0.0)) > berths * 1.3):
			want = "wharf" if fits(v, "wharf") else "store" if fits(v, "store") else ""
	if want != "" and fits(v, want):
		v.want = want


static func F_homes(v: Dictionary) -> int:
	return G.folk.homes(v)


## Можно ли здесь поставить такое.
static func fits(v: Dictionary, k: String) -> bool:
	var hut: bool = v.style in ["tent", "stilt"]
	var done: Array = v.done
	match k:
		"house":
			return true
		"barrack":
			return not hut and done.count("barrack") < 3
		"loft":
			return not hut and G.folk._old_house(v, "loft") >= 0
		"wharf":
			return G.folk._shore(v) and done.has("pier") and not done.has("wharf") and not done.has("port")
		"store":
			return done.count("store") < 3
		"field":
			return done.count("field") < 1 + int(v.pop) / 8
	return false


## Очередная постройка по нужде. Порядок остальных она не сдвигает.
static func grant(v: Dictionary) -> String:
	var k: String = v.want
	v.erase("want")
	v.bonus = int(v.get("bonus", 0)) + 1
	v.over = int(v.get("over", 0)) + 1
	return k


## Деревня на виду у игрока спит: в дорогу собираются утром, а не поднимаются с постели среди ночи.
static func _abed(v: Dictionary) -> bool:
	return not v.is_empty() and G.folk._live.has(v.id) and (G.sky.hour() > 17.0 or G.sky.hour() < 6.0)


## Из тесного города молодёжь уходит ставить свой хутор.
func _swarm(v: Dictionary) -> void:
	if G.sky.time < _hive or int(v.pop) < 14 or int(v.pop) < Folk.crowd(v) * 0.7 or holds(v) or G.folk.born.size() > 9 or v.get("wild", false) or _abed(v):
		return
	# Молодые: пара с другом или подругой. Из тех, кто дома: лесорубов с полдороги уводило в эту ватагу, и артель шла прочь от леса.
	var men := []
	for w: bool in [false, true, G.rng.randf() < 0.5]:
		for r: Dictionary in Kin.of(v):
			if bool(r.w) == w and Kin.age(r) < 40.0 and int(r.i) != Elder.chief(v) and Kin.idle(v, int(r.i)):
				men.append(Kin.take(v, int(r.i)))
				break
	if men.is_empty():
		return  # все при деле: соберутся в другой раз
	_hive = G.sky.time + G.rng.randf_range(5.0, 11.0)
	var b := G.folk.exodus.depart(men, v.fire + Vector3(4, 0, 4), "free")
	b.t = 0.0
	b.to = ""
	b.way = []
	for i in 16:
		var a := G.rng.randf() * TAU
		var p: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(260.0, 420.0)
		if Exodus.land(p.x, p.z) and Exodus._dry(v.p, p):
			b.way = [G.arr(p)]
			break
	b.why = Lang.t("В деревне %s тесно, ставим своё") % v.name
	if v.get("seen", false) and near(v, 420.0):
		G.say(Lang.t("%s: стало тесно, молодые уходят ставить своё") % v.name)


func tick(dt: float) -> void:
	_drop -= dt
	if _drop < 0.0:
		_drop = G.rng.randf_range(28.0, 75.0)
		for id: String in G.folk._live:
			if G.folk.villages[id].has("empty"):
				_crumble(G.folk.villages[id])
	_t -= dt
	if _t > 0.0:
		return
	_t = 3.0
	_sail()
	_landing()
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if v.has("empty"):
			if not _work.has(id):
				v.rot_at = -99.0
			if rotting(v):
				rot(v, 24)
			continue
		if not holds(v) and v.get("stage", "") == "":
			mend(v)
		press(v)
	for id: String in _work.keys():
		if not G.folk._live.has(id) and not rotting(G.folk.villages.get(id, {})):
			_work.erase(id)
	_slow -= 3.0
	if _slow > 0.0:
		return
	_slow = 15.0
	for v in G.folk.around(G.player.global_position, 2, true, true):
		if not v.get("ready", false) or v.has("laying") or v.has("owed"):
			continue
		trouble(v)
		live(v)
		if v.has("empty"):
			if near(v, 260.0) and G.sky.time > due(v) and G.sky.time - float(v.get("called", -9.0)) > 1.5:
				come(v)
		else:
			_swarm(v)
