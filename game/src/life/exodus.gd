class_name Exodus
extends RefCounted
## Те, кого бросили или выгнали. Лагерь, к которому долго не возвращались, снимается сам: идут в знакомую деревню, ищут реку
## и селятся у неё или ставят свою деревню на месте. Изгнанных с судна высаживает шлюпка. Вдали от игрока это только точка на
## дороге, рядом - живые люди, их стоянки и следы этих стоянок, которые за неделю сравниваются с землёй.

const FAR := 700.0  # дальше этого лагерь считается дальним
const WAIT := 7.0  # сколько суток ждут игрока рядом
const WAIT_FAR := 3.5  # и сколько вдали: оттуда видно, что он не вернётся
const REACH := 1100.0  # до знакомой деревни дальше этого пешком не пойдут
const MOB := 6  # больше разом не уходит
static var NEW: Array[String] = Lang.list(["Новый Дом", "Своя Воля", "Тихий Берег", "Отрада", "Последний Привал", "Новоселье", "Вольная", "Причал"])
static var BANISHED: Array[String] = Lang.list(["Выселки", "Горький Берег", "Обида", "Чужая Доля"])

var bands: Array = []  # {id, men, kind, at, way, to, step, t, ...}. kind: left - бросили, cast - выгнали, free - отпущены по-хорошему
var stops: Array = []  # стоянки: {at, yaw, huts, t, live}
var _loyal: Array[Squad] = []  # из них - верные игроку после бунта
var boats: Array[Squad] = []  # шлюпки с изгнанными, пока не дошли до берега
var count := 0  # скольких бросили: слава об этом идёт по деревням
var _men: Dictionary = {}  # номер ватаги -> люди
var _seen: Dictionary = {}  # стоянка -> {stage, ids, fire}
var _tick := 0.0


func tick(dt: float) -> void:
	_watch_ruin(dt)
	for b: Dictionary in bands.duplicate():
		_step(b, dt)
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 1.0
	_landing()
	_camps()


# --- кто и куда уходит


## Дошло ли до людей, что игрок не вернётся. ago - сколько суток его не видели, d - как он далеко.
static func fed_up(ago: float, d: float) -> bool:
	return ago > lerpf(WAIT, WAIT_FAR, clampf(d / FAR, 0.0, 1.0))


## Лагерь решил, что его бросили.
func abandon(s: Squad, list: Array) -> void:
	var at := G.vec(list[0].at)
	var whole := list.size() == s.mates.size() or not s.camp.is_empty()
	if not s.camp.is_empty():
		at = s.camp.at
	var met := s.known.keys()
	for m: Dictionary in list:
		s.mates.erase(m)
	if whole:
		_leave_camp(s, at)
		count += s.rest.size()
		s.rest.clear()
	count += list.size()
	var b := depart(list, at, "left", met)
	if b.to != "":
		G.say(Lang.t("Лагерь давно тебя не видел. Люди решили, что их бросили, и уходят в деревню %s") % G.folk.villages[b.to].name, "bad")
	else:
		G.say(Lang.t("Лагерь давно тебя не видел. Люди решили, что их бросили, и уходят искать новое место"), "bad")
	sour(list, s)


## Засиделись в лагере и ушли сами: прибьются к ближайшему поселению или поставят своё. Зла не держат, но расскажут.
func stray(s: Squad, list: Array) -> void:
	var at := G.vec(list[0].at)
	for m: Dictionary in list:
		s.mates.erase(m)
	var b := depart(list, at, "bored", s.known.keys())
	b.t = 0.0
	G.say((Lang.t("%s: надоело сидеть без дела, уходим в деревню %s") % [", ".join(list.map(func(m: Dictionary) -> String: return m.name)), G.folk.villages[b.to].name]) if b.to != "" else Lang.t("%s: надоело сидеть без дела, уходим искать своё место") % ", ".join(list.map(func(m: Dictionary) -> String: return m.name)), "bad")


## Собрались в дорогу. met - деревни, где они бывали вместе с игроком.
func depart(men: Array, at: Vector3, kind: String, met := []) -> Dictionary:
	at.y = G.world.top(at.x, at.z)
	var b := {"id": randi() & 0xffffff, "men": men, "kind": kind, "at": G.arr(at), "way": [], "to": "", "step": "talk", "t": 0.03, "last": G.sky.time, "nap": ""}
	var home := _friends(men, at, met)
	if home != "":
		b.to = home
		b.way = [G.arr(G.folk.villages[home].p)]
	elif kind != "cast":
		var w := water_near(at, 420.0)
		if w != Vector3.INF and G.rng.randf() < 0.6:
			var r := down_river(w)
			b.way = [G.arr(w)] + r.way
			b.to = r.to
		elif w != Vector3.INF and G.rng.randf() < 0.6:
			b.way = [G.arr(w)]
	bands.append(b)
	for m: Dictionary in men:
		_take(b, m)
	_gather(b, at)
	_by_water(b, at)
	return b


## Жители уходят те самые, что здесь жили: кто на улице, идёт как есть, кто дома - выходит из двери.
func _gather(b: Dictionary, at: Vector3) -> void:
	for i in (b.men as Array).size():
		var q := Comings.parting(str(b.men[i].village), int(b.men[i].index))
		if q:
			adopt(b, q, i)
	var row: Array = _men.get(b.id, [])
	if row.is_empty():
		return
	for i in mini((b.men as Array).size(), 8):
		if not row.any(func(q: Variant) -> bool: return is_instance_valid(q) and ((q as Person).brain as Nomad).i == i):
			_one(b, at, i, row)
	row.sort_custom(func(x: Person, y: Person) -> bool: return (x.brain as Nomad).i < (y.brain as Nomad).i)
	_men[b.id] = row


const AFLOAT := 3  # втроём уже можно вести плоты
const LONG := 140.0  # короче этого дороги плоты вязать незачем


## Дорога лежит вдоль воды - уходят плотами: шалаш, костёр, пожитки. Фарватер ищет рабочий поток, пока люди собираются.
func _by_water(b: Dictionary, at: Vector3) -> void:
	if (b.men as Array).size() < AFLOAT or b.kind == "cast" or (b.way as Array).is_empty():
		return
	var from := Squad.bank_of(at, 90.0)
	var last := G.vec(b.way[-1])
	var v: Dictionary = G.folk.villages.get(b.to, {})
	var to := Harbor.dock(v, 4.0) if not v.is_empty() and v.get("shore") != null else Squad.bank_of(last, 70.0) if v.is_empty() else Vector3.INF
	if from == Vector3.INF or to == Vector3.INF or G.flat(from).distance_to(G.flat(to)) < LONG:
		return
	G.job(func() -> void:
		var way := Harbor.fairway(from, to, 0.5)
		(func() -> void:
			if way.size() > 1 and b.step == "talk":
				b.by = way.map(func(p: Vector3) -> Array: return G.arr(p))).call_deferred(), true)


## Ватага на плотах: вяжут, плывут, ночуют на воде, а у места сходят и дальше идут пешком.
func _float(b: Dictionary, dt: float) -> void:
	b.last = G.sky.time
	var f: Dictionary = b.raft
	var over := G.folk.caravan.step(f, dt)
	G.folk.caravan.draw(f, dt, Lang.t("Ищут новое место") if b.to == "" else Lang.t("Плывут в деревню %s") % G.folk.villages[b.to].name)
	var p := Caravan.head(f)
	b.at = G.arr(p)
	var on := _men.has(b.id)
	# Плоты ещё вяжут - люди подходят берегом, а в пути показываются сразу на плотах.
	var from := Vector3.INF if on else Rim.entry(G.folk.caravan._dry(f, p, 0)) if f.stage == "tie" else p if Rim.near(p, false) else Vector3.INF
	var near := Rim.near(p, true) if on else from != Vector3.INF
	if near and not on:
		_show(b, from)
		for i in (b.men as Array).size() if f.stage != "tie" else 0:
			G.folk.caravan.aboard(f, i)
	elif not near and _men.has(b.id):
		_hide(b)
	if not over:
		return
	for q: Variant in _men.get(b.id, []):
		if is_instance_valid(q) and (q as Person).brain is Nomad:
			G.folk.caravan.land(f, q, ((q as Person).brain as Nomad).i)
	b.at = G.arr(_inland(G.folk.caravan._dry(f, p, 1)))  # лагерь ставят повыше, а не у самой воды
	G.folk.caravan.leave(f)
	b.erase("raft")
	b.way = [G.arr(G.folk.villages[b.to].p)] if b.to != "" else []
	b.step = "walk"


## Место подальше от кромки: вокруг сухо на два шалаша.
static func _inland(p: Vector3) -> Vector3:
	for i in 12:
		for k in 8:
			var q := p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * i * 1.5
			var wet := false
			for j in 8:
				var o := q + Vector3(cos(j * TAU / 8.0), 0, sin(j * TAU / 8.0)) * 5.5
				wet = wet or G.world.water_level(o.x, o.z) > -900.0
			if not wet and land(q.x, q.z):
				q.y = G.world.top(q.x, q.z)
				return q
			if i == 0:
				break
	return p


## Деревню разорили: кто уцелел, уходит к соседям, лучше всего в город. blame - это сделал игрок.
## part - ушли не все: так бывает после войны соседей.
func raze(v: Dictionary, blame: bool, part := false) -> void:
	if int(v.pop) < 3 or G.sky.time - float(v.get("razed", -99.0)) < 5.0:
		return
	v.razed = G.sky.time
	var n := clampi(int(v.pop) - 1, 2, 7) if not part else clampi(int(v.pop) / 3, 1, 5)
	var men := Kin.crowd(v, n) if not part else Kin.pick(v, n, true).map(func(i: int) -> Dictionary: return Kin.take(v, i))
	if men.is_empty():
		return
	var b := depart(men, v.p + Vector3(6, 0, 6), "fled")
	b.blame = blame
	b.t = 0.0
	b.to = ""
	b.way = []
	var bd := 1500.0
	for w in G.folk.around(v.p, 3, true):
		if w.id == v.id or w.has("razed") or w.get("lord", "") == v.id or not _dry(v.p, w.p):
			continue
		var d := G.flat(w.p).distance_to(G.flat(v.p)) - (450.0 if w.get("city", false) else 260.0 if w.get("town", false) else 0.0)
		if d < bd:
			bd = d
			b.to = w.id
	if b.to != "":
		b.way = [G.arr(G.folk.villages[b.to].p)]
	if v.seen:
		G.say(Lang.t("%s разорена. Уцелевшие уходят в деревню %s") % [v.name, G.folk.villages[b.to].name] if b.to != "" else Lang.t("%s разорена. Уцелевшие ищут, где осесть") % v.name, "bad")


var _ruin_t := 8.0


## Не разорили ли деревню при игроке: сгорела или разломана половина домов.
func _watch_ruin(dt: float) -> void:
	_ruin_t -= dt
	if _ruin_t > 0.0:
		return
	_ruin_t = 8.0
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		var lost := 0
		for k: String in v.get("lost", {}):
			lost += 1 if k.is_valid_int() else 0
		if lost >= 2 and lost * 2 >= G.folk.homes(v) + lost:
			raze(v, v.has("wanted"))


var foes := {}  # "деревня:номер" - с этими людьми уже не помириться


## Готового человека, который шёл не в отряде, отдаём ватаге.
func adopt(b: Dictionary, q: Person, i: int) -> void:
	q._get_up()
	q.collision_layer = G.LAYER_BODY
	var w := Nomad.new()
	w.band = b
	w.host = self
	w.i = i
	w.ghost = true
	q.brain = w
	(_men.get_or_add(b.id, []) as Array).append(q)


## Живого человека забираем из отряда вместе с телом: он уже стоит на месте.
func _take(b: Dictionary, m: Dictionary) -> void:
	for q in G.folk.people:
		if is_instance_valid(q) and q.brain is Mate and is_same((q.brain as Mate).m, m):
			(q.brain as Mate).s._free(q)
			q.collision_layer = G.LAYER_BODY
			var w := Nomad.new()
			w.band = b
			w.host = self
			w.i = (b.men as Array).find(m)
			w.ghost = true
			q.brain = w
			(_men.get_or_add(b.id, []) as Array).append(q)
			return


## Ближайшая знакомая деревня, куда можно дойти посуху.
func _friends(men: Array, at: Vector3, met: Array) -> String:
	var ids := {}
	for id: String in met:
		ids[id] = true
	for m: Dictionary in men:
		ids[m.village] = true
	var best := ""
	var bd := REACH
	for id: String in ids:
		var v: Dictionary = G.folk.villages.get(id, {})
		if v.is_empty():
			continue
		var d := G.flat(v.p).distance_to(G.flat(at))
		if d < bd and _dry(at, v.p):
			bd = d
			best = id
	return best


static func _dry(a: Vector3, b: Vector3) -> bool:
	var wet := 0
	for i in 40:
		var p := a.lerp(b, i / 39.0)
		wet += 1 if G.world.water_level(p.x, p.z) > -900.0 else 0
	return wet < 5


static func _river(x: float, z: float) -> bool:
	return float(G.world.column(x, z).river) > 0.5


static func land(x: float, z: float) -> bool:
	return G.world.water_level(x, z) < -900.0 and G.world.height(x, z) > 0.8


## Сухое место у ближайшей реки.
static func water_near(at: Vector3, far: float) -> Vector3:
	var r := 0.0
	while r < far:
		for i in 16:
			var x := at.x + cos(i * TAU / 16.0) * r
			var z := at.z + sin(i * TAU / 16.0) * r
			if _river(x, z):
				# Назад, пока не выйдем на сухое.
				for k in 12:
					var q := Vector3(x, 0, z).move_toward(Vector3(at.x, 0, at.z), 6.0 * (k + 1))
					if land(q.x, q.z) and not _river(q.x, q.z):
						return Vector3(q.x, G.world.top(q.x, q.z), q.z)
		r += 18.0
	return Vector3.INF


## Вдоль реки, пока не покажется деревня: {way, to}. Не показалась - встанут там, докуда дошли.
func down_river(from: Vector3) -> Dictionary:
	var way := []
	var p := from
	var dir := G.rng.randf() * TAU
	for i in 64:
		var best := Vector3.INF
		var bs := 1e9
		var turn := 0.0
		for a: float in [0.0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4, 2.0, -2.0]:
			var q := p + Vector3(cos(dir + a), 0, sin(dir + a)) * 26.0
			if not land(q.x, q.z):
				continue
			var n := 0
			for k in 6:
				n += 1 if _river(q.x + cos(k * TAU / 6.0) * 32.0, q.z + sin(k * TAU / 6.0) * 32.0) else 0
			var s := (4.0 if n == 0 else 0.0) + absf(a) * 0.8 + (1.0 if n > 4 else 0.0)
			if s < bs:
				bs = s
				best = q
				turn = a
		if best == Vector3.INF:
			break
		dir += turn
		p = best
		p.y = G.world.top(p.x, p.z)
		way.append(G.arr(p))
		if i > 4:
			for v in G.folk.around(p, 1):
				if G.flat(v.p).distance_to(G.flat(p)) < 150.0 and _dry(p, v.p):
					way.append(G.arr(v.p))
					return {"way": way, "to": v.id}
	return {"way": way, "to": ""}


# --- дорога


func _step(b: Dictionary, dt: float) -> void:
	if b.step == "float":
		_float(b, dt)
		return
	var gone := maxf(0.0, G.sky.time - float(b.last))
	b.last = G.sky.time
	var h := G.sky.hour()
	var night := h > 19.5 or h < 5.6
	var p := G.vec(b.at)
	# Скрываются чуть дальше, чем показываются: иначе на самой границе ватага топчется, то появляясь, то исчезая.
	var on := _men.has(b.id)
	var from := Rim.entry(p) if not on and Seaway.depth(p) < 0.4 else Vector3.INF
	var near := Rim.near(p, true) if on else from != Vector3.INF
	if near and not on:
		if G.flat(from).distance_to(G.flat(p)) > 4.0 and not (b.way as Array).is_empty():
			(b.way as Array).push_front(b.at)  # вошли сбоку: сперва на свою дорогу, а не мимо неё
			p = from
			b.at = G.arr(p)
		_show(b, from)
	elif not near and _men.has(b.id):
		_hide(b)
	if night and b.step in ["walk", "look"]:
		if b.nap == "":
			b.nap = _pitch(p, ceili((b.men as Array).size() / 3.0))
		return
	if b.nap != "" and not night:
		_quench(b)
	match b.step:
		"talk":
			b.t = float(b.t) - gone
			if float(b.t) <= 0.0 and not night and b.has("by"):
				b.raft = Caravan.make((b.by as Array).map(func(q: Array) -> Vector3: return G.vec(q)), ["tent", "fire", "goods"], (b.men as Array).size())
				b.erase("by")
				b.step = "float"
			elif float(b.t) <= 0.0 and not night:
				b.step = "walk" if not (b.way as Array).is_empty() else "look"
				b.t = 0.04
		"walk":
			if (b.way as Array).is_empty():
				b.step = "look" if b.to == "" else "end"
				b.t = 0.04
			elif not _men.has(b.id):
				var left := maxf(gone * Sky3D.DAY, dt) * Trek.PACE
				while left > 0.0 and not (b.way as Array).is_empty():
					var q := G.vec(b.way[0])
					var d := G.flat(q).distance_to(G.flat(p))
					if d <= left:
						left -= d
						p = q
						b.way.pop_front()
					else:
						p = p.move_toward(Vector3(q.x, p.y, q.z), left)
						left = 0.0
				b.at = G.arr(Vector3(p.x, G.world.top(p.x, p.z), p.z))
			elif G.flat(G.vec(b.way[0])).distance_to(G.flat(p)) < (14.0 if (b.way as Array).size() == 1 and b.to != "" else 5.0):
				b.way.pop_front()
		"look":
			# Выбирают место: обходят округу, присматриваются.
			b.t = float(b.t) - gone
			if float(b.t) <= 0.0:
				b.step = "end"
		"end":
			_arrive(b, p)


func _arrive(b: Dictionary, p: Vector3) -> void:
	if b.get("nap", "") != "":
		_quench(b)  # не оставлять за собой вечно живую стоянку
	bands.erase(b)
	if b.to == "":
		# Рядом чья-то деревня: зачем строиться в поле, если пустят здесь.
		for v in G.folk.around(p, 1, false, true):
			if G.flat(v.p).distance_to(G.flat(p)) < (420.0 if v.has("empty") else 160.0) and _dry(p, v.p):
				b.to = v.id
				break
	if b.to != "" and G.folk.villages.has(b.to):
		if b.get("led", false) and not G.folk.villages[b.to].has("empty"):
			for m: Dictionary in b.men:
				var q := shown(m)
				var i := Kin.back(G.folk.villages[b.to], m)  # привёл игрок
				if q:
					Comings.settle(q, G.folk.villages[b.to], i)
			_met(G.folk.villages[b.to], (b.men as Array).size())
		else:
			join(G.folk.villages[b.to], b.men, b.kind if b.kind != "fled" or b.get("blame", false) else "free")
		Kin.settle_kids(G.folk.villages[b.to], b.get("kids", []))
	else:
		var v := G.folk.settle(place_for(p), b.men, b.kind if b.kind != "fled" or b.get("blame", false) else "free")
		Kin.settle_kids(v, b.get("kids", []))
	_hide(b)


## Ровное сухое место поблизости, не вплотную к чужому.
static func place_for(p: Vector3) -> Vector3:
	var best := p
	var bs := 1e9
	for r: float in [0.0, 16.0, 30.0, 46.0, 64.0]:
		for i in 12 if r > 0.0 else 1:
			var q := p + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * r
			if not land(q.x, q.z):
				continue
			var s := G.folk._slope(q, 9.0)
			var wet := 0
			for k in 8:
				wet += 0 if land(q.x + cos(k * TAU / 8.0) * 13.0, q.z + sin(k * TAU / 8.0) * 13.0) else 1
			var c := (s.y - s.x) * 2.0 + wet * 1.5 + r * 0.04 + G.build.structure.near(q, 14.0).size() * 0.3
			if c < bs:
				bs = c
				best = Vector3(q.x, G.world.top(q.x, q.z), q.z)
	return best


## Пришли в готовую деревню и осели. Кидалово помнят, но из дома не гонят; за выгнанных спросят как за убитых.
static func join(v: Dictionary, men: Array, kind: String, seen: Array = []) -> void:
	if v.has("empty"):
		Fate.revive(v)  # брошенное место снова заселяют
	(v.get_or_add("folks", []) as Array).append_array(men.map(func(m: Dictionary) -> Dictionary: return {"village": m.village, "index": m.index, "name": m.name}))
	for k in men.size():
		var m: Dictionary = men[k]
		var q: Person = seen[k] if k < seen.size() else shown(m)
		var i := Kin.enter(v, m)
		if q:
			Comings.settle(q, v, i)  # пришёл - и остался: тот же человек
	bitter(v, kind)
	_met(v, men.size())


static func _met(v: Dictionary, n: int) -> void:
	if G.folk._live.has(v.id):
		G.say(Lang.t("%s: пришли новые жители, %d") % [v.name, n])
		G.folk._people(v)


static func bitter(v: Dictionary, kind: String) -> void:
	var r := int(v.get("rep", 0))
	match kind:
		"left":
			v.rep = mini(r - 10, clampi(r - 30, -18, 8))
			v.bitter = kind
			G.folk.gossip.bad(v, "left", 20, true)
		"riot":
			# Довёл своих до бунта: таким старшим здесь не доверяют.
			v.rep = mini(r - 20, clampi(r - 40, -35, -5))
			v.bitter = kind
			G.folk.gossip.bad(v, "riot", 30, true)
		"bored":
			v.rep = r - 4
		"fled":
			# Беглецы рассказали, кто их разорил: имя здесь придётся отрабатывать.
			v.rep = mini(r - 15, -18)
			v.banned = G.sky.time
			if v.get("seen", false):
				G.say(Lang.t("%s: беглецы рассказали, что их дома разорил ты") % v.name, "bad")
		"jail":
			# На самой грани: ненавидят, но ещё не хватают.
			v.rep = mini(r, -45)
			v.erase("wanted")
			v.banned = G.sky.time
		"cast":
			v.rep = mini(r - 40, -60)
			v.bitter = kind
			G.folk.gossip.bad(v, "cast", 45, true)


# --- обида своих


## Свои бросили своих: оставшиеся несколько дней работают хуже и говорят сквозь зубы, кто-то уходит следом. Возвращает ушедших.
func sour(gone: Array, from: Squad, stay := []) -> Array:
	var out := []
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates.duplicate():
			if m in gone or m.get("out", false):
				continue
			m.sore = G.sky.time + 2.5 + minf(3.0, (G.sky.time - float(m.get("since", G.sky.time))) * 0.25)
			if s == from and not m in stay and G.rng.randf() < 0.14 and out.size() < 2:
				out.append(m)
	for m: Dictionary in out:
		G.say(Lang.t("%s уходит следом: со своими так не поступают") % m.name, "bad")
	if gone.size() > 0 and G.folk.squad.mates.size() + G.folk.crew.mates.size() > out.size():
		G.say(Lang.t("Остальные обижены за своих: работать будут хуже"), "bad")
	return out


static func is_sore(m: Dictionary) -> bool:
	return float(m.get("sore", 0.0)) > G.sky.time


# --- выгнать с судна


## Земля поблизости, куда дойдёт шлюпка.
static func shore_near(c: Vector3, far := 240.0) -> Vector3:
	var r := 8.0
	while r < far:
		for i in 24:
			var p := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if land(p.x, p.z):
				p += Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * 4.0
				return Vector3(p.x, G.world.top(p.x, p.z), p.z)
		r += 9.0
	return Vector3.INF


## Отпустить людей: с судна их ссаживают, а с земли расходятся по домам. Кому до дома далеко, те уходят вместе и без обиды.
func release(list: Array) -> String:
	var said := ""
	var far := []
	var from: Squad = null
	for m: Dictionary in list:
		var s := G.folk.fleet.holder(m)
		if s == null:
			continue
		if s.sea and is_instance_valid(s.vessel) and (not s.ashore or m.get("watch", false)):
			said = cast(s, m)
			continue
		var q := s.person(m)
		var home: Vector3 = G.folk.villages.get(m.village, {}).get("p", Vector3.INF)
		if q:
			m.at = G.arr(q.global_position)
			s._free(q)
		if q and home != Vector3.INF and G.flat(home).distance_to(G.flat(q.global_position)) < 160.0:
			q.index = Kin.back(G.folk.villages[m.village], m)
			(q.brain as Mate).leave = true
			s.mates.erase(m)
		else:
			far.append(m)
			from = s
		said = Lang.t("%s уходит из отряда") % m.name
	if not far.is_empty():
		var b := depart(far, G.vec(far[0].at), "free", from.known.keys())
		b.t = 0.0
		b.led = true
		for m: Dictionary in far:
			G.folk.fleet.holder(m).mates.erase(m)
	return said


## Выгнать с судна: уйдёт на шлюпке, когда покажется берег. Возвращает, что ответили.
func cast(s: Squad, m: Dictionary) -> String:
	var q := s.person(m)
	m.out = true
	m.erase("cap")
	if q:
		(q.brain as Mate).post = {}
	if shore_near(s.vessel.global_position) == Vector3.INF:
		return Lang.t("%s больше не работает, но ест со всеми. Покажется земля - заберёт шлюпку и уйдёт") % m.name
	return Lang.t("%s собирает вещи и готовит шлюпку") % m.name


## Раз в секунду: не показался ли берег, не сошла ли шлюпка на песок.
func _landing() -> void:
	for s in G.folk.fleet.crews():
		if not is_instance_valid(s.vessel) or s.ashore or not s.boats.is_empty():
			continue
		for m: Dictionary in s.mates.duplicate():
			if not m.get("out", false):
				continue
			var at := shore_near(s.vessel.global_position)
			if at == Vector3.INF:
				break
			_lower(s, m, at)
			break
	for s: Squad in boats.duplicate():
		var l: Lighter = s.boats[0] if not s.boats.is_empty() else null
		if l == null or not is_instance_valid(l):
			boats.erase(s)
			_settle(s.mates, G.vec(s.mates[0].at))
		elif l._step == "land":
			boats.erase(s)
			var at := l.land
			_beach(l)
			_settle(s.mates, at)
		elif G.player.global_position.distance_to(l.global_position) > 260.0:
			boats.erase(s)
			var at := l.land
			l._drop()
			_settle(s.mates, at)


func _settle(men: Array, at: Vector3) -> void:
	for s in _loyal.duplicate():
		if is_same(s.mates, men):
			_landed(s)
			return
	for m: Dictionary in men:
		m.at = G.arr(at)
	var b := depart(men, at, "cast")
	b.way = [] if b.to == "" else b.way
	G.say(Lang.t("Изгнанные высадились. Доброго слова о тебе здесь не скажут"), "bad")


## Шлюпка остаётся у берега: теперь она их.
func _beach(l: Lighter) -> void:
	var t := l.global_transform
	if is_instance_valid(l._own):
		l._own.stow(null)
		l._own.global_transform = t
		l._own.reset_physics_interpolation()
		l._own.visible = true
		l._own.moored = true
		l._own = null
	elif l.raft.is_empty():
		Shipwright.spawn("dinghy", Transform3D(t.basis, t.origin + Vector3(0, 0.3, 0))).moored = true
	l._drop()


## Изгнанный забирает шлюпку, пару, если найдётся, и немного припасов.
func _lower(s: Squad, m: Dictionary, at: Vector3) -> void:
	var who := [m]
	var woman := Squad.is_woman(m)
	var pair := s.mates.filter(func(o: Dictionary) -> bool: return o != m and not o.get("cap", false) and not o.get("out", false) and Squad.is_woman(o) != woman)
	if not pair.is_empty():
		who.append(pair[G.rng.randi() % pair.size()])
	for o: Dictionary in s.mates:
		if o.get("out", false) and not o in who and who.size() < Lighter.SEATS:
			who.append(o)
	var craft := s.boat_for(who.size())
	if craft.is_empty() and at.distance_to(s.vessel.global_position) > s.vessel._wide + 30.0:
		if not m.get("told", false):
			m.told = true
			G.say(Lang.t("%s: шлюпки нет, и связать плот не из чего. Подойди к берегу ближе") % m.name, "bad")
		return
	for o: Dictionary in sour(who, s, who):
		if who.size() < Lighter.SEATS:
			who.append(o)
	var out := Squad.new(true)
	out.vessel = s.vessel
	out.known = s.known
	var took: Array[String] = []
	for id: String in Squad.EAT + ["rope", "plank", "fiber"]:
		var k := mini(who.size() * (2 if id in Squad.EAT else 6), Hold.count(s.vessel, id) / 4)
		if k > 0 and took.size() < 4:
			Hold.take(s.vessel, id, k)
			took.append("%s %d" % [Lang.low(Items.title(id)), k])
	for o: Dictionary in who:
		s.mates.erase(o)
		out.mates.append(o)
		o.at = G.arr(at)
		var q := _body(o)
		if q:
			s._free(q)
			var b := q.brain as Mate
			b.s = out
			b.shore = true
			b.ship = null
			b.post = {}
			q._get_up()
	var names := ", ".join(who.map(func(o: Dictionary) -> String: return o.name))
	G.say(Lang.t("%s: забрали шлюпку и уходят к берегу") % names if took.is_empty() else Lang.t("%s: забрали шлюпку, %s и уходят к берегу") % [names, ", ".join(took)], "bad")
	if craft.is_empty() or s.vessel.global_position.distance_to(G.player.global_position) > 105.0:
		_settle(out.mates, at)
		return
	var l := Lighter.launch(out, out.mates, at, 1, craft[0])
	l._step = "wait"
	l._put(l._side(1.0), s.vessel.global_rotation.y)
	out.boats.append(l)
	boats.append(out)


## Верные старшему после бунта: им дают шлюпку, и до берега они гребут сами. Дальше они в отряде игрока и ждут там, где сошли.
## Далеко от глаз - уже там. Шлюпки нет - прыгают за борт и плывут.
func put_ashore(s: Squad, left: Array, at: Vector3) -> void:
	var home := G.folk.squad
	var v := s.vessel
	var far := not is_instance_valid(v) or Boarding.hidden(v.global_position) or v.global_position.distance_to(G.player.global_position) > 105.0
	var craft := [] if far else s.boat_for(left.size())
	var wait := left.duplicate()
	for m: Dictionary in left:
		s.mates.erase(m)
		m.job = "stay"
		m.at = G.arr(at)
		m.post = m.at
		home.mates.append(m)
	for k in craft.size():
		var who := wait.slice(0, Lighter.room(craft[k]))
		wait = wait.slice(who.size())
		if who.is_empty():
			break
		var out := Squad.new(true)
		out.vessel = v
		out.known = s.known
		for m: Dictionary in who:
			out.mates.append(m)
			var q := _body(m)
			if q:
				_hand_over(q, s, out)
		var l := Lighter.launch(out, out.mates, at, 1 + k, craft[k])
		l._step = "wait"
		l._put(l._side(1.0), v.global_rotation.y)
		out.boats.append(l)
		boats.append(out)
		_loyal.append(out)
	for m: Dictionary in wait:
		var q := _body(m)
		if q == null:
			continue
		if far:
			G.folk.people.erase(q)
			q.queue_free()
			continue
		_hand_over(q, s, home)
		Boarding.dive(q, v, 1.0 if (v.global_transform.affine_inverse() * q.global_position).x >= 0.0 else -1.0)


static func _hand_over(q: Person, from: Squad, to: Squad) -> void:
	from._free(q)
	q._get_up()
	q.tied = false
	var b := q.brain as Mate
	b.s = to
	b.shore = true
	b.ship = null
	b.post = {}


## Шлюпка с верными дошла или ушла из виду: дальше они ждут на берегу.
func _landed(s: Squad) -> void:
	_loyal.erase(s)
	for m: Dictionary in s.mates:
		var q := _body(m)
		if q:
			(q.brain as Mate).s = G.folk.squad
			m.at = G.arr(q.global_position)
			m.post = m.at


static func _body(m: Dictionary) -> Person:
	for q in G.folk.people:
		if is_instance_valid(q) and q.brain is Mate and is_same((q.brain as Mate).m, m):
			return q
	return null


# --- люди рядом с игроком


func _show(b: Dictionary, p: Vector3) -> void:
	var men := []
	for i in mini((b.men as Array).size(), 8):
		_one(b, p, i, men)
	_men[b.id] = men


func _one(b: Dictionary, p: Vector3, i: int, men: Array) -> void:
	var m: Dictionary = b.men[i]
	var v: Dictionary = G.folk.villages.get(m.village, {})
	if v.is_empty():
		return
	var w := Nomad.new()
	w.band = b
	w.host = self
	w.i = i
	var q := Brain.spawn(v, int(m.index), str(m.get("work", "hunter")), p + Vector3(cos(i * 1.9), 0, sin(i * 1.9)) * 1.6, w)
	q.pname = m.name
	men.append(q)


## Чьё это тело: запись m идёт в ватаге на глазах у игрока.
static func shown(m: Dictionary) -> Person:
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and (q as Person).brain is Nomad:
			var w := (q as Person).brain as Nomad
			if w.i < (w.band.men as Array).size() and is_same(w.band.men[w.i], m):
				return q
	return null


func _hide(b: Dictionary) -> void:
	for q: Variant in _men.get(b.id, []):
		if is_instance_valid(q) and (q as Person).brain:
			(q as Person).brain.done = true
	_men.erase(b.id)


## Позвать брошенных обратно: угостить или заплатить. С выгнанными разговора нет.
func amends(b: Dictionary) -> void:
	bands.erase(b)
	Fate.shelter(b, G.vec(b.at))
	_quench(b)
	var s := G.folk.squad
	for q: Variant in _men.get(b.id, []):
		if is_instance_valid(q):
			var w := Mate.new()
			w.s = s
			w.m = b.men[((q as Person).brain as Nomad).i]
			(q as Person).brain = w
	_men.erase(b.id)
	for m: Dictionary in b.men:
		m.job = "follow"
		m.near = G.sky.time
		m.sore = G.sky.time + 2.0
		m.at = b.at
		s.mates.append(Kin.sole(m))
	count = maxi(0, count - (b.men as Array).size())
	G.say(Lang.t("Ладно, идём с тобой. Но больше так не делай"), "ok")


# --- стоянки и их следы


func _pitch(p: Vector3, huts: int) -> String:
	var id := str(randi() & 0xffffff)
	stops.append({"id": id, "at": G.arr(p), "yaw": 0.7, "huts": clampi(huts, 1, 4), "t": G.sky.time, "live": true})
	return id


func _quench(b: Dictionary) -> void:
	for s: Dictionary in stops:
		if s.id == b.nap:
			s.live = false
			s.t = G.sky.time
			var f: Variant = _seen.get(s.id, {}).get("fire")
			for q: Variant in _men.get(b.id, []):
				if is_instance_valid(f) and is_instance_valid(q) and (q as Person).global_position.distance_to((f as Fire).global_position) < 20.0:
					Kitchen.send(q, f)
					break
	b.nap = ""


## Покинутый лагерь отряда становится такой же стоянкой: дальше его съедает время.
func _leave_camp(s: Squad, at: Vector3) -> void:
	if not s.camp.is_empty():
		var huts := int(s.camp.huts)
		var hearth: Fire = null
		for f in G.fires.list.duplicate():
			if f.kind == "campfire" and f.global_position.distance_to(at) < 2.5:
				if hearth == null and not Rim.hidden(at):
					hearth = f
					f.camp = false
					f.folk = true
					Kitchen.douse(f)
				else:
					G.fires.drop(f)
		var id := str(randi() & 0xffffff)
		if Rim.hidden(at):
			G.folk.tents.down(s.camp_ids(), at, [])
		else:
			# Бросили как есть: те же шалаши и стоят, пока на них смотрят, а потом их возьмёт время.
			var ids := s.camp_ids()
			for i in ids:
				var d := (G.build.parts[i] as Build.Piece).data
				d.erase("tent")
				d.trek = 1
			_seen[id] = {"stage": 1, "ids": ids, "fire": hearth}
		stops.append({"id": id, "at": G.arr(at), "yaw": 0.7, "huts": clampi(huts, 1, 6), "t": G.sky.time, "live": false})
	s.camp = {}
	s.site = {}
	s.goal = {}
	s.mine = {}
	s.store.clear()  # запас унесли с собой
	s._sign = 0


## Что осталось от стоянки: 0 живая, 1 только что ушли, 2 шалаши осели, 3 несколько палок, 4 трава.
static func ruin(s: Dictionary) -> int:
	if s.live:
		return 0
	var t: float = G.sky.time - float(s.t)
	return 1 if t < 1.5 else 2 if t < 4.0 else 3 if t < 8.0 else 4


func _camps() -> void:
	for s: Dictionary in stops.duplicate():
		var k := ruin(s)
		var d := G.flat(G.vec(s.at)).distance_to(G.flat(G.player.global_position))
		var was: Dictionary = _seen.get(s.id, {})
		if k == 1 and not was.is_empty() and was.stage == 0 and is_instance_valid(was.get("fire")) and (was.fire as Fire).lit and G.sky.time - float(s.t) < 0.012:
			continue  # костёр как раз заливают
		if not was.is_empty() and (d > 140.0 or was.stage != k and Rim.unseen(G.vec(s.at))):
			_wipe(s.id)
		if k == 4:
			stops.erase(s)
		elif d < 125.0 and not _seen.has(s.id) and (d > Rim.MAN - 6.0 or s.live or Rim.hidden(G.vec(s.at))):
			_dress(s, k)


func _wipe(id: String) -> void:
	var q: Dictionary = _seen.get(id, {})
	G.build.lifting = true
	for i: int in q.get("ids", []):
		if G.build.parts.has(i):
			G.build.remove(i)
	G.build.lifting = false
	if is_instance_valid(q.get("fire")):
		G.fires.drop(q.fire)
	_seen.erase(id)


func hut(s: Dictionary, i: int) -> Transform3D:
	var n := int(s.huts)
	var a := float(s.yaw) + i * TAU / maxf(3.0, n)
	var p := G.vec(s.at) + Vector3(cos(a), 0, sin(a)) * (4.4 + 0.25 * n)
	p.y = G.world.top(p.x, p.z)
	return Transform3D(Basis(Vector3.UP, -a + PI * 0.5), p)


## Встали на ночлег на глазах: одни ставят шалаши, другой складывает костёр.
func _by_hand(s: Dictionary, at: Vector3, data: Dictionary, ids: Array) -> void:
	var men := []
	for b in bands:
		if b.nap == s.id:
			men = (_men.get(b.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
	var seen := {"stage": 0, "ids": ids, "fire": null}
	_seen[s.id] = seen
	var light := func() -> void:
		if is_same(_seen.get(s.id), seen) and not is_instance_valid(seen.fire):
			seen.fire = _hearth(at, 0)
	if men.is_empty():
		_seen.erase(s.id)  # людей не видно: поставят, когда отвернёшься
		return
	var hands := men.slice(1) if men.size() > 1 else men
	var n := int(s.huts)
	for i in n:
		G.folk.tents.up(Tents.hut(hut(s, i), 2, data, 1.5), ids, hut(s, i).origin, hands.slice(i * hands.size() / n, maxi(i * hands.size() / n + 1, (i + 1) * hands.size() / n)), light if men.size() < 2 else Callable())
	if men.size() > 1:
		var o := at + Vector3(-4.4, 0, 2.0)
		(men[0] as Person).assign([{"go": o, "r": 1.5, "do": "lift", "t": 2.4, "face": o, "carry": "", "wait": 20.0, "fn": Callable()},
			{"go": at + Vector3(0.9, 0, 0.6), "r": 1.4, "do": "tie", "t": 3.0, "face": at, "carry": "firewood", "wait": 20.0, "undo": light, "fn": light}])


static func _hearth(at: Vector3, stage: int) -> Fire:
	var f := G.fires.make(at + Vector3(0, 0.02, 0), "campfire")
	f.folk = true
	f.fuel = 900.0 if stage == 0 else 0.0
	f.on = "spit" if stage == 0 else ""
	f.rebuild()
	if stage == 0:
		f.ignite()
		for i in 2:
			if f.put({"id": "meat_smoked", "n": 1}):
				f.slots[-1].who = "band"
	return f


func _dress(s: Dictionary, stage: int) -> void:
	var at := G.vec(s.at)
	var data := {"folk": 1, "nail": true, "trek": 1}
	var ids := []
	if stage == 0 and not Rim.hidden(at):
		_by_hand(s, at, data, ids)
		return
	for i in int(s.huts):
		var b := hut(s, i)
		if stage <= 2:
			var all := Trek.shelter(b, data)
			# Осевший шалаш: лапник осыпался, один козелок упал.
			for k in all.size():
				if stage == 2 and (k > 4 and k % 2 == 0 or k < 2 or k == 4):
					G.build.lifting = true
					G.build.remove(all[k])
					G.build.lifting = false
				else:
					ids.append(all[k])
		if stage < 2:
			for x: float in [-0.75, 0.75]:
				var o := b * Vector3(x, 0.09, 0)
				o.y = G.world.top(o.x, o.z) + 0.07
				ids.append(G.build.add("bedroll", Transform3D(b.basis, o), Items.get_def("bedroll").part.size, data.duplicate(), true))
		if stage >= 2:
			for k in 3:
				var a := float(hash([s.id, i, k]) % 628) * 0.01
				var o := b * Vector3((k - 1) * 0.8, 0, 0.5 - k * 0.5)
				o.y = G.world.top(o.x, o.z) + 0.05
				ids.append(G.build.add("stick", Transform3D(Basis(Vector3.UP, a), o), Vector3(1.3 + k * 0.2, 0.08, 0.08), data.duplicate(), true))
	# Здесь рубили лес: вокруг лежат сучья.
	for k in mini(int(s.get("cut", 0)) / 3, 7) if stage < 4 else 0:
		var a := float(hash([s.id, "cut", k]) % 628) * 0.01
		var o := at + Vector3(cos(a * 3.0), 0, sin(a * 3.0)) * (6.5 + k * 1.1)
		o.y = G.world.top(o.x, o.z) + 0.05
		ids.append(G.build.add("stick", Transform3D(Basis(Vector3.UP, a), o), Vector3(1.1 + k * 0.12, 0.08, 0.08), data.duplicate(), true))
	var f: Fire = null
	if stage < 3:
		f = _hearth(at, stage)
	_seen[s.id] = {"stage": stage, "ids": ids, "fire": f}


# --- запись


func save() -> Dictionary:
	# Кто ещё в шлюпке, тот после загрузки уже на берегу.
	var all := bands.map(func(b: Dictionary) -> Dictionary: return b.duplicate(true))
	for s in boats:
		if s in _loyal:
			continue  # эти уже записаны в отряд
		all.append({"id": randi() & 0xffffff, "men": s.mates.duplicate(true), "kind": "cast", "at": s.mates[0].at, "way": [], "to": "", "step": "talk", "t": 0.02, "last": G.sky.time, "nap": ""})
	return {"bands": all, "stops": stops, "count": count, "foes": foes}


func restore(d: Dictionary) -> void:
	bands = d.get("bands", [])
	stops = d.get("stops", [])
	count = int(d.get("count", 0))
	foes = d.get("foes", {})


## Идёт со своими, ночует у костра, выбирает место.
class Nomad extends Brain:
	var band: Dictionary
	var host: Exodus
	var i := 0
	var _spot := Vector3.INF
	var _t := 0.0
	var _late := 0.0

	func _init() -> void:
		polite = true

	func label(q: Person) -> String:
		var t := Lang.t("ночует")
		if band.nap == "":
			t = {"talk": Lang.t("собирается в дорогу"), "float": Lang.t("уходит по воде искать новое место") if band.to == "" else Lang.t("плывёт в деревню %s") % G.folk.villages[band.to].name, "look": Lang.t("выбирает место для дома"), "end": Lang.t("выбирает место для дома")}.get(band.step, Lang.t("ищет, где жить") if band.to == "" else Lang.t("идёт в деревню %s") % G.folk.villages[band.to].name)
		if band.kind == "fled":
			return "%s, %s\n%s" % [q.pname, t, Lang.t("Это ты нас разорил. Уходи") if band.get("blame", false) else Lang.t("Нашей деревни больше нет, идём к людям")]
		return "%s, %s" % [q.pname, t] + ("\n" + str(band.why) if band.has("why") else "" if band.kind == "free" else Lang.t("\nС тобой только в лагере сидеть") if band.kind == "bored" else Lang.t("\nТы нас бросил") if band.kind == "left" else Lang.t("\nУходи. Нам с тобой говорить не о чем"))

	func options(a: Acts, _q: Person) -> bool:
		if band.kind == "fled" and not band.get("blame", false):
			band.asked = true
			var meal := Harbor.treat((band.men as Array).size())
			if not meal.is_empty() and not band.has("fed"):
				a.list.append(Acts.act(Lang.t("Дать еды в дорогу: %s %d") % [Lang.low(Items.title(meal[0])), meal[1]], meal[0], "put", 0.6, func() -> void:
					if G.player.bag.take(meal[0], meal[1]):
						band.fed = true
						if band.to != "":
							G.folk.thanks(G.folk.villages[band.to], 6.0, "food")
						G.say(Lang.t("%s: спасибо, добрый человек. Мы этого не забудем") % _q.pname, "ok")))
			if not Complement.crowded(G.folk.squad):
				a.list.append(Acts.act(Lang.t("Позвать в отряд"), "@talk", "", 0.0, func() -> void:
					var m: Dictionary = {}
					for o: Dictionary in band.men:
						if o.name == _q.pname and int(o.index) == _q.index:
							m = o
					if not band.has("fed") and absi(hash([_q.seed_v, G.sky.day()])) % 10 > 3:
						G.say(Lang.t("%s: сперва бы поесть да до людей дойти") % _q.pname)
						return
					band.men.erase(m)
					var row: Array = host._men.get(band.id, [])
					row.erase(_q)
					for k in row.size():
						if is_instance_valid(row[k]) and (row[k] as Person).brain is Nomad:
							((row[k] as Person).brain as Nomad).i = k  # ушёл первый - ведёт следующий
					_q.brain = null
					G.folk.squad.hire(_q, m)
					if (band.men as Array).is_empty():
						Fate.shelter(band, G.vec(band.at))  # взрослых забрал отряд, дети идут к соседям
						if band.nap != "":
							host._quench(band)
						host.bands.erase(band)))
			return true
		if band.kind != "left":
			return true
		var n: int = (band.men as Array).size() * 6
		a.list.append(Acts.act(Lang.t("Извиниться: %d монет") % n, "coin", "put", 0.6, func() -> void:
			if G.player.bag.take("coin", n):
				host.amends(band)
			else:
				G.say(Lang.t("Не хватает монет: нужно %d") % n, "bad")))
		return true

	func hurt(_q: Person, who: Node3D) -> void:
		if who == G.player:
			band.kind = "cast"

	## Беглецы сами просятся к встречному путнику.
	func _beg(q: Person) -> void:
		if i != 0 or band.kind != "fled" or band.has("asked") or band.get("blame", false) or band.step != "walk":
			return
		if q.global_position.distance_to(G.player.global_position) < 11.0 and not Complement.crowded(G.folk.squad):
			band.asked = true
			# Встают полукругом там, где он стоит, и ждут ответа.
			var c := G.player.global_position
			band.ring = [c.x, c.y, c.z, atan2(q.global_position.x - c.x, q.global_position.z - c.z), 24.0]
			q._wave = 1.6
			G.say(Lang.t("%s: добрый человек, возьми нас с собой! Руки есть, а дома больше нет") % q.pname)

	func drive(q: Person, dt: float) -> Array:
		if i == 0:
			band.at = G.arr(q.global_position)
			_beg(q)
		if q._steps.is_empty():
			# В дороге узел на плече, на привале он на земле.
			var pack: bool = i % 3 != 2 and band.nap == "" and band.step == "walk" and band.kind != "cast"
			if pack != q._load.visible:
				q._carry("sandbag" if pack else "")
		var at := G.vec(band.at)
		bound = Vector3.INF
		if not q._steps.is_empty():
			q._get_up()
			var by := q._follow(dt)
			return [by, 1.6 if by != Vector3.ZERO and by != Vector3.INF else 0.0]
		if band.step == "float":
			return G.folk.caravan.serve(band.raft, q, i, Vector3.INF)
		if band.has("ring"):
			return _plead(q, dt)
		if band.nap != "" or band.step == "talk":
			var c := at if i > 0 else q.global_position
			for s: Dictionary in host.stops:
				if s.id == band.nap:
					c = G.vec(s.at)
			var h := G.sky.hour()
			if band.nap != "" and (h > 21.5 or h < 5.2):
				var beds: Array = (host._seen.get(band.nap, {}).get("ids", []) as Array).filter(func(k: int) -> bool: return G.build.parts.has(k) and (G.build.parts[k] as Build.Piece).item == "bedroll")
				if i < beds.size():
					var r := _go(q, (G.build.parts[beds[i]] as Build.Piece).xf.origin, "sleep", 1.3)
					if q.state == "sleep":
						q.lodging = Berth.lie(G.build.parts[beds[i]])
					return r
			if band.step == "talk" and band.nap == "" and i == 0:
				q.state = "idle"
				return [Vector3.ZERO, 0.0]
			return _go(q, c + Vector3(cos(i * 1.5 + 2.2), 0, sin(i * 1.5 + 2.2)) * 1.8, "sit" if band.nap != "" else "idle", 1.3)
		if q.state in ["sleep", "sit"]:
			q._get_up()
		if band.step == "look":
			_t -= dt
			if _t <= 0.0:
				_t = 9.0 + i
				var a := G.rng.randf() * TAU
				_spot = at + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(5.0, 13.0)
			return _go(q, _spot, "idle", 1.35)
		q.state = "walk"
		if i == 0 or not host._men.has(band.id) or not is_instance_valid(host._men[band.id][0]):
			if (band.way as Array).is_empty():
				return [Vector3.ZERO, 0.0]
			bound = G.vec(band.way[0])
			return [Brain.to(q, bound).normalized(), Trek.PACE]
		var lead: Person = host._men[band.id][0]
		var v := Brain.to(q, lead.global_position + lead.global_basis.z * (1.2 + 0.8 * i) + lead.global_basis.x * (0.8 if i % 2 else -0.8))
		return [v.normalized(), 1.35 if v.length() < 3.0 else 2.6] if v.length() > 0.5 else [Vector3.ZERO, 0.0]

	## Просители: полукругом в двух шагах, лицом к игроку, задние - во втором ряду.
	func _plead(q: Person, dt: float) -> Array:
		var g: Array = band.ring
		var c := Vector3(g[0], g[1], g[2])
		if i == 0:
			g[4] = float(g[4]) - dt
			if float(g[4]) <= 0.0 or G.player.global_position.distance_to(c) > 7.0:
				band.erase("ring")
		var row := i / 5
		var n := mini((band.men as Array).size() - row * 5, 5)
		var k := i % 5
		var a := float(g[3]) + (k + 1) / 2 * (1.0 if k % 2 else -1.0) * 0.50 + (0.25 if n % 2 == 0 else 0.0) + row * 0.25
		var v := Brain.to(q, c + Vector3(sin(a), 0, cos(a)) * (2.1 + row * 1.2))
		if v.length() > 0.45 and not q._aside:
			q.state = "walk"
			return [v.normalized(), 2.1 if v.length() > 2.5 else 1.4]
		q.state = "idle"
		var me := Brain.to(q, G.player.global_position)
		q._yaw = lerp_angle(q._yaw, atan2(-me.x, -me.z), minf(1.0, dt * 6.0))
		return [Vector3.ZERO, 0.0]

	func _go(q: Person, to_: Vector3, how: String, sp: float) -> Array:
		var v := Brain.to(q, to_)
		_late = _late + q.lived if how == "sleep" else 0.0
		if v.length() > (1.3 if how == "sleep" else 0.8) and q.state != "sleep" and _late < 25.0:
			q.state = "walk"
			return [v.normalized(), sp]
		q.home = q.global_position
		q.state = how
		return [Vector3.ZERO, 0.0]
