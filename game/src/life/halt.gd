class_name Halt
extends RefCounted
## Привал в дороге: отряд идёт с игроком или работает рядом с ним, а ночь застала далеко от лагеря. Складывают костёр, ставят
## шалаш из жердей и лапника, ужинают из ноши, один-двое караулят по сменам, а утром все встают и берутся за то же дело с того же
## места. Уходящих в ходку без игрока (метка haul_away) привал не трогает: их ночёвка входит в срок ходки.

const DUSK := 20.3
const DAWN := 5.6
const REACH := 60.0  # дальше от игрока привала не ставят
const HOME := 70.0  # лагерь или дом ближе этого: ночуют там
const JOBS: Array[String] = ["follow", "log", "plant", "stone", "food", "fiber", "plank", "make", "stock", "snare", "unsnare", "timber", "own", "mine"]

var s: Squad
var at := Vector3.INF
var hut := Vector3.INF
var done := 0  # сколько шалашей поставили
var skip := 0.0  # до этого часа привала не ставить: игрок велел идти
var _busy: Dictionary = {}  # что сейчас делают: fire, hut
var _none := false  # шалашу нет места
var _beds: Array = []
var _jobs: Array[Dictionary] = []  # шалаши, которые сейчас ставят


func _init(of: Squad) -> void:
	s = of


func on() -> bool:
	return at != Vector3.INF


static func dark() -> bool:
	return G.sky.hour() >= DUSK or G.sky.hour() < DAWN - 0.8


## Велено идти ночью: спать не ложатся.
func marching() -> bool:
	return G.sky.time < skip


func men() -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return m.has("halt"))


## Раз в секунду из Squad.tick.
func tick() -> void:
	if on():
		_live()
		return
	for m: Dictionary in s.mates:
		if m.has("catch") and (m.job != "follow" or s.person(m) == null or G.flat(s.person(m).global_position).distance_to(G.flat(G.player.global_position)) < 20.0):
			m.erase("catch")
	if dark() and not marching() and s.host == null and not s.afloat and (not s.sea or s.ashore):
		_stop()


func _stop() -> void:
	var p := G.player
	if p.dead or p.vehicle or p.deck or p.deep > 0.4:
		return
	var me := p.global_position
	var near := func(o: Vector3) -> bool: return o != Vector3.INF and G.flat(o).distance_to(G.flat(me)) < HOME
	if not s.camp.is_empty() and near.call(s.camp.at) or near.call(p.home) or G.folk.inside(me, 45.0):
		return
	if s.cabins.houses.any(func(h: Dictionary) -> bool: return h.built and near.call((h.t as Transform3D).origin)):
		return
	var all := s.mates.filter(func(m: Dictionary) -> bool:
		if not m.job in JOBS or m.has("held") or m.has("haul_away") or m.has("foray") or m.get("away", false) or m.get("wait", false) or m.get("out", false):
			return false
		var q := s.person(m)
		return q != null and Defend.able(q) and q.alarm.is_empty() and q.global_position.distance_to(me) < REACH)
	if all.is_empty():
		return
	var f := Pitch.hearth(me, 13.0)
	if f:
		at = f.global_position
	else:
		var xf := Pitch.spot(me, Vector2(2.4, 2.4), 3.0, 16.0, 0.0, 0.6, 2.0)
		if xf.origin == Vector3.INF:
			return  # теснота или вода: подождут места получше
		at = xf.origin
	hut = Vector3.INF
	done = 0
	_busy = {}
	_none = false
	for m: Dictionary in all:
		m.halt = 1
		m.erase("supper")
		var q := s.person(m)
		if q._steps.is_empty() or not q._steps[0].has("ride"):
			s._free(q)
		(q.brain as Mate)._rest = 0.0
	G.say(Lang.t("%s: темнеет, встаём на ночь") % all[0].name)
	G.snd.say(s.person(all[0]), "talk")


func _live() -> void:
	var all := men()
	if all.is_empty() or not dark() and G.sky.hour() > DAWN and G.sky.hour() < DUSK:
		rise()
		return
	_beds = []
	for id in G.build.structure.near(at, 18.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("halt") and not Tents.packed(p) and p.fix == "bed":
			_beds.append(p)
	var f := fire()
	if f and f.fuel < 150.0 and all.any(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).global_position.distance_to(at) < 8.0):
		f.fuel = 420.0  # караульный подкинул


func fire() -> Fire:
	return G.fires.near_lit(at, 1.6)


## Утро: встали, залили костёр, разобрали шалаш и пошли.
func rise() -> void:
	if men().any(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).global_position.distance_to(G.player.global_position) < REACH):
		G.say(Lang.t("Светает, отряд поднимается"))
	_strike()


## Игрок велел идти дальше: до полудня привала не будет.
func go_on() -> void:
	skip = floorf(G.sky.time) + (1.5 if G.sky.hour() > 12.0 else 0.5)
	if on():
		_strike()


func _strike() -> void:
	var huts := {}  # место шалаша -> его детали: у каждого свои руки
	for id: int in G.build.structure.near(at, 18.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("halt") and not Tents.packed(p):
			(huts.get_or_add(int(p.data.halt), []) as Array).append(id)
	for j: Dictionary in _jobs:
		G.folk.tents.drop(j)
	_jobs.clear()
	for f in G.fires.list.duplicate():
		if f.has_meta("halt") or f.camp and f.global_position.distance_to(at) < 1.0:
			if f.global_position.distance_to(at) < 1.6:
				Kitchen.douse(f)
	var hands := []
	for m: Dictionary in men():
		m.erase("halt")
		m.erase("supper")
		if m.job == "follow":
			m.catch = 1  # догонит сам, пешком
		var q := s.person(m)
		if q:
			s._free(q)
			q.lodging = null
			if q.state in ["sleep", "sit"]:
				q._get_up()
				q.state = "idle"
			(q.brain as Mate)._rest = 0.0
			hands.append(q)
	var k := 0
	for n: int in huts:
		var c := Vector3.ZERO
		for id: int in huts[n]:
			c += (G.build.parts[id] as Build.Piece).xf.origin / (huts[n] as Array).size()
		c.y = G.world.top(c.x, c.z)
		var part := hands.slice(k * hands.size() / huts.size(), maxi((k + 1) * hands.size() / huts.size(), k * hands.size() / huts.size() + 1))
		G.folk.tents.down(huts[n], c, part)
		k += 1
	at = Vector3.INF
	hut = Vector3.INF
	_beds = []


## Что ещё не сделано: сперва огонь, потом крыша, по лежанке на человека.
func _task(q: Person) -> Array:
	if fire() == null and not _busy.has("fire") and G.sky.rain < 0.6:
		_busy.fire = true
		var a := G.rng.randf() * TAU
		var o := at + Vector3(cos(a), 0, sin(a)) * 6.0
		var free := func() -> void: _busy.erase("fire")
		return [{"go": o, "r": 1.4, "do": "lift", "t": 3.0, "face": o, "carry": "", "wait": 20.0, "undo": free, "fn": Callable()},
			{"go": at + Vector3(0.9, 0, 0.6), "r": 1.6, "do": "build", "t": 3.5, "face": at, "carry": "firewood", "wait": 25.0, "undo": free, "fn": func() -> void:
				_busy.erase("fire")
				if on():
					_light()}]
	for j: Dictionary in _jobs:
		if not (j.rest as Array).is_empty() and Tents.hands(j) < Tents.HANDS:
			return G.folk.tents.steps(q, j)  # шалаш уже ставят: вместе быстрее
	var need := ceili(men().size() / 3.0)
	if done < need and not _none:
		var xf := Pitch.spot(at, Pitch.HUT, 3.9, 14.0, 0.7 + done * 2.1)
		if xf.origin == Vector3.INF:
			_none = true
			return []
		var n := mini(3, men().size() - done * 3)
		done += 1
		hut = xf.origin
		var j := G.folk.tents.up(Tents.hut(xf, n, {"nail": true, "halt": done}), [], xf.origin, [q])
		if j.is_empty():
			return []  # никто не видел: уже стоит
		_jobs.append(j)
		return q._steps
	return []


func _light() -> void:
	var old := Pitch.hearth(at, 1.2)
	var f := old if old else G.fires.make(at + Vector3(0, 0.02, 0), "campfire")
	if old == null:
		f.camp = true
		f.set_meta("halt", true)
	f.fuel = maxf(f.fuel, 420.0)
	f.rebuild()
	f.ignite()


## Что делает на привале этот человек: [куда, как быстро].
func drive(b: Mate, q: Person, dt: float) -> Array:
	if not q._steps.is_empty():
		var go := q._follow(dt)
		return [go, 1.9 if go != Vector3.ZERO else 0.0]
	var h := G.sky.hour()
	var night := h > Defend.DARK or h < Defend.DAWN
	if night and G.folk.defend.on_watch(s, b.m):
		q.lodging = null
		return G.folk.defend.patrol(b, q, at)
	if q.state != "sleep":
		q._steps = _task(q)
		if not q._steps.is_empty():
			q._on = false
			q._left = 0.0
			return [Vector3.ZERO, 0.0]
	var i := men().find(b.m)
	if night:
		if i < _beds.size() and is_instance_valid(_beds[i]):
			return b._to_bed(q, _beds[i], "sleep")
	# У огня: ужинают, а кому не хватило крыши, тут же и ложатся.
	var a := i * TAU / maxf(5.0, men().size()) + 0.6
	var seat := at + Vector3(cos(a), 0, sin(a)) * (2.6 if night else 1.9)
	var v := Brain.to(q, seat)
	b._late = b._late + dt if v.length() < 4.0 and v.length() > 0.8 and q.state == "walk" else 0.0
	if v.length() > 0.8 and b._late < 10.0 and not q.state in ["sit", "sleep"]:  # место занято или загорожено - садится, где стоит
		q.state = "walk"
		return [v, 1.8 if v.length() < 12.0 else 3.6]
	if q.state != "sleep":
		q._yaw = atan2(-(at.x - q.global_position.x), -(at.z - q.global_position.z))
		q.home = q.global_position
		q.state = "sleep" if night else "sit"
	if q.state == "sit" and not b.m.has("supper"):
		b.m.supper = 1
		_supper(b, q)
	return [Vector3.ZERO, 0.0]


## Ужин из ноши: из запаса отряда, а нет там - из рюкзака игрока, если он рядом.
func _supper(b: Mate, q: Person) -> void:
	for id in Squad.EAT:
		var ok := s.spend({id: 1})
		if not ok and G.player.bag.count(id) > 0 and G.sky.time - float(b.m.fed) > s.meal() * 0.7 and q.global_position.distance_to(G.player.global_position) < 20.0:
			b.ask_food()
			return
		if ok:
			b.m.fed = G.sky.time
			q.dine(16.0, id)
			return


func options(a: Acts) -> void:
	if on():
		a.list.append(Acts.act(Lang.t("Идти дальше"), "@talk", "", 0.0, func() -> void:
			go_on()
			G.say(Lang.t("Поднимаемся, идём дальше"))))


func save() -> Dictionary:
	return {"at": G.arr(at), "hut": G.arr(hut) if hut != Vector3.INF else [], "done": done, "skip": skip} if on() else {"skip": skip}


func restore(d: Dictionary) -> void:
	skip = float(d.get("skip", 0.0))
	if d.has("at"):
		at = G.vec(d.at)
		hut = G.vec(d.hut) if not (d.hut as Array).is_empty() else Vector3.INF
		done = int(d.done)
	else:
		for m: Dictionary in s.mates:
			m.erase("halt")
