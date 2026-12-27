class_name Hole
extends RefCounted
## Прорубил борт судна, которое держится на воде. Судят не удары, а дыру: порт, люк, дверь и доску на замену режут и ставят, и за
## это не спрашивают. Матрос отвечает перед капитаном (Culprit), капитан перед командой (Court), остальные перед деревней, чьё это
## судно (Gossip, Trial). Своё судно без людей можно рубить сколько угодно. Приказ пустить ко дну, разборка и стапель не в счёт.

const LOOK := 240.0  # сколько секунд приглядывают за бортом после удара
const FIX := 20.0  # столько дают, чтобы закрыть дыру
const FOUND := 14.0  # через столько находят течь, если никто не видел
const NEAR := 8.0  # так близко к свежей щепе - уже под подозрением
const WET := 0.3  # такая доля трюма под водой - судно тонет
const TOOLS: Array[String] = ["axe", "saw", "pick", "hoe", "shovel", "hammer"]
const HULL: Array[String] = ["skin", "inner", "port", "transom"]

var list: Array = []  # {v, was - старые дыры, hull, open, t, at - место в осях судна, saw, no, heard, water, done}
var dues: Array = []  # награды, что ждут дома: {home, n}
var _t := 0.0
var saves: Array[Stanch] = []  # чужие команды, что сейчас спасают своё судно
var _later: Array = []  # из записи: ждут, пока судно появится


static func hull(q: Build.Piece) -> bool:
	return q != null and q.v != null and q.data.get("form", "") in HULL


## Перед кем отвечает игрок за это судно: trip, crew, village. Пусто - ни перед кем.
static func judge(v: Vehicle) -> String:
	if not is_instance_valid(v) or v.lost or v.docked or Breaker.marked(v, "prize") and v.folk == "" and G.folk.fleet.of(v) == null or not v._afloat and not v.sunk or v.bilge.keel_piece == null:
		return ""
	var c := G.folk.culprit.crew()
	if c.has("trip") and c.trip.ship == v:
		return "trip"
	var s := G.folk.fleet.of(v)
	if s != null and not s.mates.is_empty():
		return "" if s.breaker.on() or s.strip.on() or s.host != null or not s.court.mutiny.riot.is_empty() else "crew"
	return "village" if G.folk.villages.has(v.folk) else ""


## Удар по детали. Звать до того, как её не стало.
func touch(q: Build.Piece, at: Vector3) -> void:
	if not hull(q) or q.v.sunk or judge(q.v) == "":
		return
	var v := q.v
	var r := _of(v)
	if r.is_empty():
		r = _new(v)
	r.t = 0.0
	r.at = v.global_transform.affine_inverse() * at
	r.done = false
	var men := _men(v)
	if r.saw == "":
		var w := G.folk.culprit.witness(men, Culprit.EYES * 1.6)
		if w:
			r.saw = w.pname
			r.no = w.index
	var near: Person = null
	for q_: Person in men:
		if q_.state != "sleep" and q_.global_position.distance_to(at) < Culprit.HEAR and (near == null or q_.global_position.distance_to(at) < near.global_position.distance_to(at)):
			near = q_
	r.heard = r.heard or near != null
	if near == null and r.saw != "":
		for q_: Person in men:
			near = q_ if q_.index == int(r.no) else near
	if near and judge(v) == "village":
		var c := _rescue(v)
		if c:
			c.alarm(near, at, r.saw != "")


## Рейс, чьи люди сейчас на этом судне.
static func _voyage(v: Vehicle) -> Dictionary:
	for t: Dictionary in G.folk.harbor.trips:
		if is_same(t.get("ship"), v) and G.folk.harbor._men.has(t.id) and v._len >= 6.5 and not t.get("foe", false) and not t.get("wreck", false) and t.get("leg", "") != "ashore":
			return t
	return {}


## Команда этого судна поднялась к помпам. null - на нём никого.
func _rescue(v: Vehicle) -> Stanch:
	for c in saves:
		if c.s.vessel == v:
			return c
	var t := _voyage(v)
	if t.is_empty() or v.bilge.keel_piece == null:
		return null
	var c := Stanch.new(t)
	saves.append(c)
	return c


## Моряк чужого судна занят течью? Зовёт Harbor.Hand.
func crewed(h: Harbor.Hand, q: Person, dt: float) -> bool:
	for c in saves:
		if c.s.vessel == h.ship:
			return c.hand(h, q, dt)
	return false


## Перегнулся через борт и разглядел вора.
func spotted(v: Vehicle, q: Person) -> void:
	var r := _of(v)
	if not r.is_empty() and r.saw == "":
		r.saw = q.pname
		r.no = q.index


## Раз в секунду: кто спасает судно, и не течёт ли у кого само.
func _watch_leaks() -> void:
	for c: Stanch in saves.duplicate():
		if not c.tick():
			saves.erase(c)
	for t: Dictionary in G.folk.harbor.trips:
		if is_instance_valid(t.get("ship")) and (t.ship as Vehicle).water > Stanch.BAILS and not saves.any(func(c: Stanch) -> bool: return is_same(c.trip, t)):
			_rescue(t.ship)


## Ядро с судна игрока или таран: это слышали все, кто рядом.
func struck(v: Vehicle, at: Vector3, ram := false) -> void:
	if ram and is_instance_valid(v) and not v.sunk:
		G.folk.seize.rammed(v)
	if v == null or v.sunk or judge(v) != "village":
		return
	var r := _of(v)
	if r.is_empty():
		r = _new(v)
	r.t = 0.0
	r.at = v.global_transform.affine_inverse() * at
	r.gun = true
	var men := _men(v).filter(func(q: Person) -> bool: return q.state != "sleep")
	if r.saw == "" and not men.is_empty():
		r.saw = (men[0] as Person).pname
		r.no = (men[0] as Person).index


func _new(v: Vehicle) -> Dictionary:
	var r := {"v": v, "was": _survey(v).map(func(l: Dictionary) -> Array: return [int(l.i), int(l.side), int(l.j)]), "hull": Repair._hull(v), "open": [], "t": 0.0, "at": Vector3.ZERO, "saw": "", "no": -1, "heard": false, "gun": false, "water": v.water, "done": false}
	list.append(r)
	return r


func _of(v: Vehicle) -> Dictionary:
	for r: Dictionary in list:
		if is_instance_valid(r.v) and r.v == v:
			return r
	return {}


static func _survey(v: Vehicle) -> Array:
	return Repair.survey(Yard.ship_of(v.bilge.keel_piece))


## Люди, чьё это судно: команда, а у стоящего в порту - жители рядом.
func _men(v: Vehicle) -> Array:
	match judge(v):
		"trip":
			return G.folk.culprit._men(G.folk.culprit.crew())
		"crew":
			var s := G.folk.fleet.of(v)
			return s.mates.map(func(m: Dictionary) -> Person: return s.person(m) if not m.has("held") else null).filter(func(q: Variant) -> bool: return q != null)
		"village":
			return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).village.get("id", "") == v.folk and (q as Person).global_position.distance_to(v.global_position) < Gossip.EYES)
	return []


## Новые дыры. Мешок, что положил сам игрок, дыру закрывает, а мешок команды - нет: это она спасает судно от него.
func _open(r: Dictionary) -> Array:
	var v: Vehicle = r.v
	var now := Repair._hull(v)
	if now != int(r.hull):
		r.hull = now
		var y := Yard.ship_of(v.bilge.keel_piece)
		r.open = Repair.survey(y).filter(func(l: Dictionary) -> bool:
			if [int(l.i), int(l.side), int(l.j)] in r.was:
				return false
			return not y.other.any(func(p: Build.Piece) -> bool: return p.data.form == "bag" and not p.data.has("tight") and Vector3(float(p.data.x), float(p.data.y), float(p.data.z)).distance_to(l.at) < 0.8))
	return r.open


static func low(v: Vehicle, l: Dictionary) -> bool:
	var p := v.global_transform * v.bilge.keel_piece.xf * (l.at as Vector3)
	var w := G.water.level(p)
	return v.sunk or w > -900.0 and p.y < w + 0.10


func tick(dt: float) -> void:
	if not _later.is_empty():
		_wake()
	_t += dt
	if _t < 1.0:
		return
	_watch_leaks()
	if list.is_empty() and dues.is_empty():
		_t = 0.0
		return
	if not dues.is_empty():
		_reward()
	for r: Dictionary in list.duplicate():
		r.t = float(r.t) + _t
		var who := judge(r.v)
		if who == "" or float(r.t) > LOOK:
			list.erase(r)
			continue
		if float(r.t) < 2.0:
			continue
		var v: Vehicle = r.v
		var open := _open(r)
		var wet := open.filter(func(l: Dictionary) -> bool: return low(v, l))
		r.wets = int(r.get("wets", 0)) + 1 if not wet.is_empty() else 0
		if int(r.wets) < 3 and v.water < float(r.water) + 0.03:
			wet = []  # плеснуло волной на качке: дыра ещё не в воде
		var flood := not wet.is_empty() and v.water > maxf(v._room * 0.1, float(r.water) + v._room * 0.05)
		if open.is_empty():
			if float(r.t) > FIX:
				list.erase(r)  # закрыл за собой: и говорить не о чем
			continue
		match who:
			"trip":
				_trip(r, wet, flood)
			"crew":
				if not wet.is_empty() and (float(r.t) >= FIX or v.water > v._room * WET):
					list.erase(r)
					_crew(r, wet)
			"village":
				# Видели - ждать, пока он доломает, не станут.
				r.age = float(r.get("age", 0.0)) + _t
				if float(r.t) >= (FIX if r.saw == "" or wet.is_empty() else FIX * 0.4) or r.saw != "" and not wet.is_empty() and float(r.age) > FIX * 0.7:
					list.erase(r)
					_village(r, open, wet)
	_t = 0.0


## Щепа свежая, а топор у него, и сам он рядом или стук слышали. Нет этого - на него и не думают.
func _clue(r: Dictionary) -> bool:
	var v: Vehicle = r.v
	if r.gun:
		return true
	if not TOOLS.any(func(k: String) -> bool: return not G.player.bag.tool_of(k).is_empty()):
		return false
	return r.heard or (v.global_transform * (r.at as Vector3)).distance_to(G.player.global_position) < NEAR


static func _boards(open: Array) -> int:
	return open.reduce(func(n: int, l: Dictionary) -> int: return n + Repair.boards(l), 0)


# --- матрос и попутчик


## Прорубил до воды. Видели - хватают сразу, не видели - ищут, кто это. Вода поднялась, пока не спросили, - дело тяжелее.
func _trip(r: Dictionary, wet: Array, flood: bool) -> void:
	var K := G.folk.culprit
	if wet.is_empty() or not K.me.is_empty():
		return
	var c := K.crew()
	var o: Dictionary = r.get("case", {})
	if r.done:
		if flood and not o.is_empty() and o in K.cases:
			o.flood = true
		return
	if r.saw == "" and float(r.t) < FOUND:
		return
	r.done = true
	if r.saw == "" and (not _clue(r) or G.rng.randf() > 0.45 + 0.2 * K.strikes(c.at)):
		G.say(Lang.t("Борт прорублен изнутри, щепа свежая. Кто это сделал, не знают"), "bad")
		return
	o = K.talk.case if not K.talk.is_empty() and K.talk.case.k == "break" else K._open(c.at, "break")
	if o.is_empty():
		o = K._case(c.at, "break", r.saw, 0.0)
	r.case = o
	o.ruin = true
	o.hole = true
	o.n = maxi(int(o.get("n", 0)), _boards(wet))
	if flood:
		o.flood = true
	if r.saw != "":
		o.saw = r.saw
		o.grab = true
		o.tell = G.sky.time


# --- капитан


## Свой борт. Первый раз спрашивают и чинят, второй раз или когда судно тонет - под стражу, старшим будет другой.
func _crew(r: Dictionary, wet: Array) -> void:
	var v: Vehicle = r.v
	var s := G.folk.fleet.of(v)
	var c := s.court
	var sinks := v.water > v._room * WET
	if r.saw == "" and (not _clue(r) or G.rng.randf() > 0.45 + 0.2 * c.slips.size()):
		c.feel(Lang.t("кто-то портит судно"), -0.1, 3.0)
		c.note(Lang.t("Борт прорублен изнутри, щепа свежая. Кто это сделал, не знают"))
		return
	c.feel(Lang.t("прорубил борт под нами"), -0.7 if sinks else -0.4, 8.0)
	var again := c.strike("break")
	if (again or sinks) and c.mutiny._can():
		c.mutiny.surround("break", true, Lang.t("%s: судно под нами топишь? Хватит, руки давай") if sinks else "")
		return
	var m: Dictionary = s.mates[0]
	c.note((Lang.t("%s: командир, ты зачем борт прорубил? Течёт же! Сейчас заделаем. Второй раз терпеть не станем") if r.saw != "" else Lang.t("%s: борт прорублен, щепа свежая, а топор у тебя. Зачем? Заделаем, но второй раз терпеть не станем")) % m.name, Court.key(m))


# --- судно деревни


## Общее добро. Свою деревню судит староста, а старосту - сход: см. Trial. Чужая запомнит и расскажет соседям.
func _village(r: Dictionary, open: Array, wet: Array) -> void:
	var ship: Vehicle = r.v
	var v: Dictionary = G.folk.villages[ship.folk]
	var n := _boards(open)
	var info := {"parts": n, "goods": {"plank": n * 2}, "cost": worth(ship) if not wet.is_empty() else Trial.value({"plank": n * 2}), "ship": true, "hard": true, "at": ship.global_position}
	var what := "fleet" if not wet.is_empty() else "break"
	if what == "fleet":
		_prize(ship, v)
		var c := G.folk.culprit.crew()
		if c.has("band") and r.saw != "":
			G.folk.culprit.charge(c.at, "fleet", r.saw)  # в чужом отряде спросит ещё и старший
	var k := 26 if not wet.is_empty() else 7
	if r.saw != "":
		info.saw = int(r.no)
		info.proof = 0.95
		G.folk.gossip.bad(v, what, k, false, info)
		return
	var near := _men(ship).filter(func(q: Person) -> bool: return q.state != "sleep")
	if not near.is_empty():
		if _clue(r):
			info.saw = (near[0] as Person).index
			info.proof = 0.45  # самого дела не видели: можно и отпереться
			G.folk.gossip.bad(v, what, k, false, info)
		else:
			G.say(Lang.t("%s: у судна прорублен борт, щепа свежая. Кто это сделал, не знают") % v.name, "bad")
	elif G.folk.gossip._mates(v, what):
		# Видели только свои: деревня узнает через них.
		G.folk.gossip._note(v, what, k, false)
		G.folk.gossip._send(v, G.folk.gossip.acts.filter(func(a: Dictionary) -> bool: return a.v == v.id and a.what == what)[-1])


## Цена судна в монетах: по длине, лодка стоит мало.
static func worth(v: Vehicle) -> float:
	return clampf(v._len * v._len * 0.7, 15.0, 400.0)


## Судно врага своей деревни: дома за него благодарят, один раз за корпус.
func _prize(ship: Vehicle, v: Dictionary) -> void:
	var home := G.folk.elder.village()
	if War.stance(home, v) != "foe" or Breaker.marked(ship, "paid"):
		return
	Breaker.mark(ship, "paid")
	dues.append({"home": home.id, "n": roundi(worth(ship) * 0.5)})
	G.say(Lang.t("Вражеское судно на дне или к тому идёт. Дома, в деревне %s, за это наградят") % home.name, "ok")


## Вернулся домой: награду выносит старший. Монетами, а не хватает в казне - припасами.
func _reward() -> void:
	var home := G.folk.elder.village()
	for d: Dictionary in dues.duplicate():
		if home.get("id", "") != d.home:
			dues.erase(d)  # уже не житель
			continue
		if home.get("fire") == null or G.flat(home.fire).distance_to(G.flat(G.player.global_position)) > 30.0 or G.player.dead:
			continue
		if G.folk._live.has(home.id):
			Giver.send(home, "crate", Lang.t("несёт тебе награду"), _hand.bind(home, d))
			continue
		_hand(home, d)


func _hand(home: Dictionary, d: Dictionary) -> void:
	if not dues.has(d):
		return
	dues.erase(d)
	var got := {}
	var n := mini(int(d.n), int(home.coins) / 2)
	if n > 0:
		home.coins = int(home.coins) - n
		got.coin = n
	var left := int(d.n) - n
	var stock: Dictionary = home.get("stock", {})
	for id: String in ["bread", "rope", "plank", "cloth", "log"]:
		var k := mini(int(stock.get(id, 0)) / 2, int(left / maxf(1.0, Folk.price(id))))
		if k > 0:
			stock[id] = int(stock[id]) - k
			got[id] = k
			left -= k * Folk.price(id)
	for id: String in got:
		G.player.bag.gain({"id": id, "n": int(got[id])}, G.player.global_position)
	G.say(Lang.t("%s: за вражеское судно спасибо. Твоя награда: %s") % [home.name, Court.list_of(got)] if not got.is_empty() else Lang.t("%s: за вражеское судно спасибо. Наградить пока нечем") % home.name, "ok")


# --- запись


func save() -> Dictionary:
	return {"dues": dues.duplicate(true), "list": _later + list.filter(func(r: Dictionary) -> bool: return is_instance_valid(r.v)).map(func(r: Dictionary) -> Dictionary: return {"p": G.arr((r.v as Vehicle).global_position), "folk": (r.v as Vehicle).folk, "was": r.was, "t": r.t, "at": G.arr(r.at), "saw": r.saw, "no": r.no, "heard": r.heard, "gun": r.gun, "water": r.water, "done": r.done})}


func restore(d: Dictionary) -> void:
	list = []
	_later = d.get("list", [])
	dues = d.get("dues", [])


## Суда появляются позже деревень.
func _wake() -> void:
	for d: Dictionary in _later.duplicate():
		for n: Node in G.game.vehicles.get_children():
			var v := n as Vehicle
			if v and v.folk == d.folk and v.bilge.keel_piece != null and v.global_position.distance_to(G.vec(d.p)) < 12.0:
				_later.erase(d)
				list.append({"v": v, "was": (d.was as Array).map(func(q: Array) -> Array: return [int(q[0]), int(q[1]), int(q[2])]), "hull": 0, "open": [], "t": float(d.t), "at": G.vec(d.at), "saw": str(d.saw), "no": int(d.no), "heard": d.heard, "gun": d.get("gun", false), "water": float(d.water), "done": d.done})
				break
