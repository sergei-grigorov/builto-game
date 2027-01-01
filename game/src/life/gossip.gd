class_name Gossip
extends RefCounted
## Молва о проступках игрока. В дальние деревни слух доходит через столько суток, сколько до них идти, а по соседству с игроком
## его приносят только люди: сходили в гости и рассказали. С каждым пересказом он слабеет, через месяц его забывают. А тяжёлое, пока
## за него не ответили, не забывают нигде: рано или поздно о нём узнают в каждом месте, а между портами вести везут суда. Ответил -
## больше не ищут нигде и слух дальше не идёт, но там, где его уже слышали, имя надо возвращать делами. См. Trial.

const SPEED := 240.0  # м в сутки
const NEAR := 900.0  # ближе к игроку новости носят ногами
const OLD := 28.0  # суток помнят
const FADE := 0.62  # что остаётся от слуха после пересказа
const WALK := 520.0  # ближе этого свои сами сходят и сдадут
const PASS := 260.0  # чужая деревня на пути: завернут, если она не дальше
const EYES := 45.0  # с такого расстояния видят, что творится
const SAIL := 2.5  # во столько раз быстрее вести идут от порта к порту
const HOLD := 0.5  # слабее этого слух о тяжёлом не становится
const GRAVE: Array[String] = ["steal", "wreck", "fleet", "fire", "kill", "riot", "fled", "debt", "grave", "breakout"]  # об этом помнят, пока не ответил
static var WHAT: Dictionary = Lang.deep({"hit": "бьёт людей", "kill": "убивает людей", "fire": "жжёт дома", "break": "ломает чужое", "steal": "таскает из чужих сундуков", "cast": "выгоняет своих за борт", "left": "бросает своих", "riot": "довёл своих до бунта", "fled": "сбежал из-под стражи", "wreck": "рушит дома", "fleet": "топит чужие суда", "debt": "не платит долгов", "drain": "увёл людей, и деревня опустела", "grave": "тревожит мёртвых", "breakout": "ломает острог"})

## Насколько ссорит две деревни проступок жителя одной в другой. Тяжёлое - сразу вражда.
const QUARREL: Dictionary = {"steal": 9, "break": 7, "hit": 12, "wreck": 90, "fleet": 90, "fire": 90, "kill": 90, "grave": 40, "breakout": 12}
# Свои видели: [насколько портится настроение, с какой вероятностью уходит].
const SHOCK: Dictionary = {"steal": [0.14, 0.03], "break": [0.14, 0.03], "hit": [0.28, 0.12], "fire": [0.38, 0.20], "wreck": [0.36, 0.16], "fleet": [0.30, 0.10], "kill": [0.60, 0.42], "grave": [0.34, 0.14]}

var acts: Array = []  # {id, t, v, at: [x, z], k, what, open - ещё не ответил, tried - уже судили, shut - когда закрыли}
var good: Array = []  # чем игрок помогал деревням, what у всех aid. Само по себе не дурно, но слушают и враги этих деревень. См. Grudge
var _calm: Dictionary = {}  # деревня и проступок -> когда следующий раз считать
var _tick := 3.0


## Игрок набедокурил у деревни v. k - насколько упадёт там его имя. known - уже вычли, осталось пустить слух. info - подробности для
## суда: см. Trial.
func bad(v: Dictionary, what: String, k: int, known := false, info := {}) -> void:
	if v.is_empty() or not G.folk.villages.has(v.get("id", "")):
		return
	if G.folk.trial.hush(v, what, k, known, info):
		return  # мелочь: окрикнули и ждут, что исправит
	var was := int(v.rep)
	var key := str(v.id) + what
	if not known:
		if float(_calm.get(key, -1.0)) > G.sky.time:
			return
		_calm[key] = G.sky.time + 0.012
		v.rep = int(v.rep) - toll(v, what, k)
		G.say(Lang.t("%s: это видели. Репутация %d") % [v.name, int(v.rep)], "bad")
	if what in ["kill", "fire"]:
		v.wanted = G.sky.time  # за такое берут под стражу: см. Jail
		if what == "kill":
			v.kills = int(v.get("kills", 0)) + 1
	var id := _note(v, what, k, true, not info.get("petty", false))
	_quarrel(id, what == "steal" and (info.get("bulk", false) or k >= 12))
	if what in Trial.KINDS and not G.folk.trial.charge(v, what, k if known else was - int(v.rep), info, id) and not what in ["kill", "fire"]:
		Jail.ban(v)
	if not info.get("pact", false):  # на разбой шли по уговору: своим это не новость, см. Plunder
		_mates(v, what)


## Что за игроком здесь помнят и ещё не простили.
func sins(v: Dictionary) -> Array:
	var told: Dictionary = v.get("told", {})
	return acts.filter(func(a: Dictionary) -> bool: return told.has(a.id) and not fair(v, a) and not a.has("shut") and float(a.t) > float(v.get("clean", -INF)) and (a.get("open", false) or G.sky.time - float(a.t) < OLD))


## Во что обходится проступок: чем лучше о тебе думали, тем больше теряешь, а за повтор спрашивают строже.
func toll(v: Dictionary, what: String, k: int) -> int:
	var part: float = {"kill": 0.8, "fire": 0.6, "wreck": 0.5, "fleet": 0.5, "grave": 0.5}.get(what, 0.25)
	return maxi(roundi(k * (1.0 if sins(v).is_empty() else 1.3)), roundi(k * 0.5 + maxf(0.0, float(v.rep)) * part))


## Запомнить проступок. here - в самой деревне о нём уже знают. Возвращает его номер.
func _note(v: Dictionary, what: String, k: int, here: bool, grave := true) -> String:
	# Одинаковые выходки подряд - один слух, только громче.
	var home := G.folk.elder.village()
	var side := War.stance(home, v)  # какими деревни были в тот час: помирятся потом - задним числом не судят
	for a: Dictionary in acts:
		if a.v == v.id and a.what == what and not a.has("shut") and G.sky.time - float(a.t) < 0.5 and str(a.get("side", side)) == side:
			a.k = mini(int(a.k) + k, 60)
			return a.id
	var id := "%x" % (randi() & 0xffffff)
	acts.append({"id": id, "t": snappedf(G.sky.time, 0.01), "v": v.id, "at": [roundf(v.p.x), roundf(v.p.z)], "k": k, "what": what, "open": grave and what in GRAVE, "side": side, "home": home.get("id", "")})
	if here:
		(v.get_or_add("told", {}) as Dictionary)[id] = 1.0
	return id


## В своей деревне за сделанное врагам не судят и имени не теряют.
static func fair(v: Dictionary, a: Dictionary) -> bool:
	return a.get("side", "") == "foe" and a.get("home", "") == v.get("id", "?")


## Пострадали соседи: за своего жителя отвечает вся деревня. Мелочь портит отношения, грабёж, кровь и пожар - это уже вражда.
func _quarrel(id: String, heavy := false) -> void:
	for a: Dictionary in acts:
		if a.id != id or a.get("side", "") != "peace":
			continue
		var n := 90 if heavy else int(QUARREL.get(a.what, 0))
		var due := n - int(a.get("cost", 0))
		if due <= 0:
			return
		a.cost = n
		var home: Dictionary = G.folk.villages.get(a.home, {})
		var v: Dictionary = G.folk.villages.get(a.v, {})
		if home.is_empty() or v.is_empty():
			return
		G.folk.war.shift(home, v, -due)
		if n >= 90 and int(home.pop) >= War.FEW and int(v.pop) >= War.FEW:
			G.folk.war.declare(v, home, Lang.t("ваш житель натворил у нас бед"))
		return


## Отдельная весть, которую не складывают с прежними: просроченный долг, побег из-под суда.
func mark(v: Dictionary, what: String, k: int) -> String:
	for a: Dictionary in acts:
		if a.v == v.id and a.what == what and not a.has("shut"):
			return a.id
	return _note(v, what, k, true)


## За эти проступки ответил: заплатил или отсидел. Больше за них не ищут нигде.
func settle(ids: Array, tell := true) -> void:
	var n := 0
	for a: Dictionary in acts:
		if a.id in ids and not a.has("shut"):
			n += 1 if a.get("open", false) else 0
			a.open = false
			a.shut = G.sky.time
	if n < 1 or not tell:
		return
	var rest := acts.filter(func(a: Dictionary) -> bool: return a.get("open", false))
	if rest.is_empty():
		G.say(Lang.t("Расплатился сполна: тебя больше нигде не ищут. Но доброе имя придётся возвращать делами"), "ok")
		return
	var where := {}
	for a: Dictionary in rest:
		where[G.folk.villages.get(a.v, {}).get("name", "?")] = true
	G.say(Lang.t("За это тебя больше не ищут. Осталось дел: %d, %s") % [rest.size(), ", ".join(where.keys().slice(0, 4))], "ok")


## Отсидел здесь: за всё, что натворил в этой деревне, ответил. Долги остаются.
func served(v: Dictionary) -> void:
	settle(acts.filter(func(a: Dictionary) -> bool: return a.v == v.id and a.what != "debt" or (v.get("judged", {}) as Dictionary).has(a.id) and a.what != "debt").map(func(a: Dictionary) -> String: return a.id))


## Сколько суток идёт весть о проступке до этой деревни.
func lag(v: Dictionary, a: Dictionary) -> float:
	var from: Dictionary = G.folk.villages.get(a.v, {})
	var by_sea: bool = "port" in v.get("done", []) and "port" in from.get("done", [])
	return G.flat(v.p).distance_to(Vector2(a.at[0], a.at[1])) / (SPEED * (SAIL if by_sea else 1.0))


## Что здесь знают такого, за что спросят, как только увидят: не ответил и скрылся или не платит. Кого уже судили, того за то же не
## трогают.
func open_here(v: Dictionary) -> Array:
	var told: Dictionary = v.get("told", {})
	var past: Dictionary = v.get("judged", {})
	return acts.filter(func(a: Dictionary) -> bool:
		return a.get("open", false) and told.has(a.id) and not fair(v, a) and not past.has(a.id) and (a.what == "debt" or not a.get("tried", false)))


## Игрок помог деревне делом. Помощь одного дня - одна новость.
func aid(v: Dictionary, k: float) -> void:
	for a: Dictionary in good:
		if a.v == v.id and G.sky.time - float(a.t) < 0.5:
			a.k = minf(float(a.k) + k, 6.0)
			a.u = G.sky.time  # помогал и позже: войну могли объявить днём
			return
	var id := "%x" % (randi() & 0xffffff)
	good.append({"id": id, "t": snappedf(G.sky.time, 0.01), "v": v.id, "at": [roundf(v.p.x), roundf(v.p.z)], "k": k, "what": "aid"})
	(v.get_or_add("told", {}) as Dictionary)[id] = 1.0


const BEAST := 8  # столько весит рука, поднятая на деревенскую скотину
const BRAVE := 14  # на столько растёт имя там, где услышали


## Капитан остался на гибнущем судне: добрая весть, идёт по всем деревням. Начинают её те, кто ближе.
func brave(p: Vector3) -> void:
	var id := "%x" % (randi() & 0xffffff)
	var first: Array = G.folk.around(p, 2, true)
	if first.is_empty():
		return
	var a := {"id": id, "t": snappedf(G.sky.time, 0.01), "v": "", "at": [roundf(p.x), roundf(p.z)], "k": BRAVE, "what": "brave"}
	good.append(a)
	for v: Dictionary in first:
		hear(v, a, 1.0)


## Кто из отряда это видел: настроение падает, а кто-то собирает вещи. Ушедший расскажет там, где осядет.
func _mates(v: Dictionary, what: String) -> bool:
	if not SHOCK.has(what) or War.stance(G.folk.elder.village(), v) == "foe":
		return false  # гражданин бьёт врагов своей деревни: люди это понимают
	var me := G.player.global_position
	var out := []
	var saw := 0
	var from: Squad = null
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null or q.state == "sleep" or q.global_position.distance_to(me) > EYES:
				continue
			saw += 1
			(m.get_or_add("saw", {}) as Dictionary)[what] = G.sky.time
			var own := 2.0 if m.village == v.id else 1.0
			m.stale = clampf(float(m.get("stale", 0.0)) + float(SHOCK[what][0]) * minf(own, 1.6), 0.0, 1.3)
			if what in ["hit", "fire", "kill"]:
				m.sore = maxf(float(m.get("sore", 0.0)), G.sky.time + 2.0)
			if G.rng.randf() < float(SHOCK[what][1]) * own and (from == null or from == s) and out.size() < 3 and not m.get("cap", false) and not s._aboard(q):
				out.append(m)
				from = s
	if saw > 0 and out.is_empty() and float(_calm.get("mates" + what, -1.0)) < G.sky.time:
		_calm["mates" + what] = G.sky.time + 0.03
		G.say(Lang.t("Свои видели, как ты это сделал. Отряд помрачнел"), "bad")
	if not out.is_empty():
		var names := ", ".join(out.map(func(m: Dictionary) -> String: return m.name))
		for m: Dictionary in out:
			from.mates.erase(m)
		G.folk.exodus.depart(out, me, "bored", from.known.keys().filter(func(id: String) -> bool: return id != v.id)).t = 0.0
		G.say(Lang.t("%s: на такое мы не подписывались. Уходим") % names, "bad")
	return saw > 0


## Чужую вещь тронули: считается, только если это видел кто-то из жителей.
## whose - чьё это, если известно: силки деревня ставит и дальше шестидесяти метров, и там кражу не замечал никто. Пусто - чья земля.
func spoil(p: Vector3, what: String, k: int, info := {}, whose := {}) -> void:
	var v := whose if not whose.is_empty() else G.folk.at(p, 60.0)
	if v.is_empty():
		return
	info.at = p
	if what == "steal":
		G.folk.outcry.deed("steal", p, null, {}, whose)
		for id: String in info.get("things", {}):
			Outcry.rob(v, id, int(info.things[id]))
	if what == "break" and not info.has("parts"):
		G.folk.trial.hacked(v, p)  # ломают по бревну, а судят по дому: сперва посмотрят, что осталось
		return
	if seen_by(v, p):
		bad(v, what, k, false, info)
	elif float(_calm.get("own" + what, -1.0)) < G.sky.time:
		_calm["own" + what] = G.sky.time + 0.012
		if _mates(v, what):
			_note(v, what, k, false)  # деревня узнает потом, через своих
			_send(v, acts.filter(func(a: Dictionary) -> bool: return a.v == v.id and a.what == what)[-1])


## Стоит ли это на земле деревни: её огород или загон.
static func theirs(p: Vector3, kind: String) -> bool:
	var v := G.folk.at(p, 60.0)
	if v.is_empty():
		return false
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if v.done[i] == kind and G.flat(G.vec(v.plots[i])).distance_to(G.flat(p)) < 4.6:
			return true
	return false


static func seen_by(v: Dictionary, p: Vector3) -> bool:
	return G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and q.state != "sleep" and q.global_position.distance_to(p) < EYES)


## Деревня узнала. loud - какой доли слух дошёл.
func hear(v: Dictionary, a: Dictionary, loud: float, from := "") -> void:
	var cost := 0 if a.has("shut") or not WHAT.has(a.what) else toll(v, a.what, int(a.k))  # до того, как запомнили: первый слух - ещё не повтор
	(v.get_or_add("told", {}) as Dictionary)[a.id] = loud
	if a.what == "aid":
		G.folk.grudge.heard(v, a, from)
		return
	if fair(v, a):
		return  # врагам и поделом
	if a.get("v", "") == v.id:
		_quarrel(a.id)
	if a.what == "brave":
		v.rep = int(v.rep) + maxi(4, roundi(BRAVE * loud))
		if v.get("seen", false):
			G.say(Lang.t("%s: здесь рассказывают, как капитан не бросил своё судно. Репутация %d") % [v.name, int(v.rep)], "ok")
		return
	if a.has("shut"):
		return  # за это он уже ответил: дальше не рассказывают
	var k := roundi(int(a.k) * loud)
	if k <= 0:
		return
	v.rep = int(v.rep) - roundi(cost * loud)
	v.rumor = {"what": a.what, "t": G.sky.time}
	if v.get("seen", false):
		G.say(Lang.t("%s: гости из деревни %s рассказали, что ты %s") % [v.name, from, WHAT[a.what]] if from != "" else Lang.t("%s: сюда дошли слухи, что ты %s") % [v.name, WHAT[a.what]], "bad")


## Люди из a пришли в b: каждый рассказывает, чего другой не слышал.
func visit(a: Dictionary, b: Dictionary) -> void:
	for q: Array in [[a, b], [b, a]]:
		var told: Dictionary = q[0].get("told", {})
		for act: Dictionary in acts + good:
			if told.has(act.id) and not act.has("shut") and not (q[1].get("told", {}) as Dictionary).has(act.id):
				hear(q[1], act, _thin(act, float(told[act.id]) * FADE), q[0].name)


## Тяжёлое, за что не ответили, пересказывают почти без потерь.
static func _thin(a: Dictionary, loud: float) -> float:
	return maxf(HOLD, loud) if a.get("open", false) else loud


## Есть ли у a свежая новость для b: тогда к ним и пойдут в гости.
func fresh(a: Dictionary, b: Dictionary) -> bool:
	var told: Dictionary = a.get("told", {})
	return acts.any(func(q: Dictionary) -> bool: return told.has(q.id) and not (b.get("told", {}) as Dictionary).has(q.id))


## Один-двое из видевших решают сходить в деревню и сдать.
func _send(v: Dictionary, a: Dictionary) -> void:
	var men := []
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates:
			if m.has("saw") and (m.saw as Dictionary).has(a.what) and not m.has("tell") and s.person(m) and not s._aboard(s.person(m)):
				men.append(m)
	men.shuffle()
	for m: Dictionary in men.slice(0, 1 + G.rng.randi() % 2):
		m.tell = {"a": a.id, "v": v.id, "t": G.sky.time + G.rng.randf_range(0.015, 0.06)}


## Созрел: отделяется от отряда, идёт к огню деревни, рассказывает и возвращается. Та деревня уже далеко - ждёт первой, что
## попадётся на пути, и распускает слух там.
func _walkers() -> void:
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates:
			if not m.has("tell") or G.sky.time < float(m.tell.t):
				continue
			var q := s.person(m)
			var v: Dictionary = G.folk.villages.get(m.tell.v, {})
			var list := acts.filter(func(a: Dictionary) -> bool: return a.id == m.tell.a)
			if v.is_empty() or list.is_empty():
				m.erase("tell")
				continue
			if q == null or q.state == "sleep" or s._aboard(q) or not q._steps.is_empty():
				continue
			var there := G.flat(v.p).distance_to(G.flat(q.global_position)) < WALK
			if there and (v.get("told", {}) as Dictionary).has(m.tell.a):
				m.erase("tell")
				continue
			if not there:
				v = {}
				for w in G.folk.around(q.global_position, 1, true):
					if w.born and G.flat(w.p).distance_to(G.flat(q.global_position)) < PASS and not (w.get("told", {}) as Dictionary).has(m.tell.a):
						v = w
						break
				if v.is_empty():
					continue
			var a: Dictionary = list[0]
			q._get_up()
			q._on = false
			q._left = 0.0
			m.away = true
			var back := func() -> void: m.erase("away")
			q._steps = [{"go": v.fire, "r": 7.0, "do": "idle", "t": 4.0, "face": v.fire, "carry": "", "wait": 900.0, "undo": back, "fn": func() -> void:
				back.call()
				m.erase("tell")
				if not (v.get("told", {}) as Dictionary).has(a.id):
					hear(v, a, 1.0 if there else 0.75)
					G.say(Lang.t("%s сходил в деревню %s и сдал тебя") % [m.name, v.name], "bad")}]
			if q.global_position.distance_to(G.player.global_position) < 30.0:
				G.say(Lang.t("%s куда-то засобирался") % m.name)


## Отговорить того, кто идёт сдавать: замолчит, но осадок останется.
func hush(m: Dictionary, q: Person) -> void:
	m.erase("tell")
	m.erase("saw")
	q._drop_steps()
	G.say(Lang.t("%s: ладно, я ничего не видел") % m.name, "ok")


## Свои проболтались: кто видел, тот расскажет местным, как только разговорится с ними. И там, где это было, и дальше по пути.
func _chatter() -> void:
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates:
			if not m.has("saw"):
				continue
			var q := s.person(m)
			if q == null or q.state == "sleep":
				continue
			var v := G.folk.at(q.global_position, 60.0)
			if v.is_empty() or not G.folk.people.any(func(o: Variant) -> bool: return is_instance_valid(o) and o.village == v and not o.guest and o.state != "sleep" and o.global_position.distance_to(q.global_position) < 16.0):
				continue
			for a: Dictionary in acts:
				if not (m.saw as Dictionary).has(a.what) or G.sky.time - float(a.t) < 0.03 or (v.get("told", {}) as Dictionary).has(a.id) or G.rng.randf() > 0.3:
					continue
				hear(v, a, 0.9 if a.v == v.id else FADE)
				if v.get("seen", false):
					G.say(Lang.t("%s разговорился с местными и всё про тебя рассказал") % m.name, "bad")
				return


## Дошёл ли слух сам, без гостей: только туда, где игрока рядом нет или давно не было.
func catch_up(v: Dictionary) -> void:
	var told: Dictionary = v.get_or_add("told", {})
	for a: Dictionary in acts + good:
		if told.has(a.id) or a.has("shut"):
			continue
		var d := G.flat(v.p).distance_to(Vector2(a.at[0], a.at[1]))
		var late := lag(v, a) + 0.5
		if d < NEAR and G.flat(v.p).distance_to(G.flat(G.player.global_position)) < NEAR:
			late = maxf(late * 4.0, 4.0)  # рядом ждём гостей, но не вечно
		if a.what == "aid" and G.folk.grudge.foes(v, a.v):
			late = 0.3 + d / SPEED * 0.7  # за врагом присматривают: гостей не ждут, но и сразу не узнают
		if G.sky.time - float(a.t) >= late:
			hear(v, a, _thin(a, maxf(0.15, pow(FADE, 1.0 + d / 700.0))))


func tick(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0 or acts.is_empty() and good.is_empty():
		return
	_tick = 6.0
	good = good.filter(func(a: Dictionary) -> bool: return G.sky.time - float(a.t) < Grudge.MEMORY)
	for a: Dictionary in acts.duplicate():
		if G.sky.time - float(a.get("shut", a.t)) > OLD and not a.get("open", false):
			acts.erase(a)
	_walkers()
	_chatter()
	for v in G.folk.around(G.player.global_position, 1, true):
		if v.born:
			catch_up(v)


func save() -> Array:
	return acts + good


func restore(a: Array) -> void:
	acts = a.filter(func(q: Dictionary) -> bool: return not q.what in ["aid", "brave"])
	good = a.filter(func(q: Dictionary) -> bool: return q.what in ["aid", "brave"])


## Прежние версии судили за скотину и того, кто убил у загона волка. Кто из них прав, по записи не узнать: такие дела закрываем, имя и
## невыплаченный долг прощаем. Кража скотины весит ровно BEAST, другие кражи - иначе.
func amnesty() -> void:
	var back := {}
	for a: Dictionary in acts:
		var v: Dictionary = G.folk.villages.get(a.v, {})
		if a.what == "steal" and not a.has("shut") and int(a.k) % BEAST == 0 and int(a.k) > 0 and (v.get("done", []) as Array).has("pen"):
			a.open = false
			a.shut = G.sky.time
			v.rep = int(v.rep) + mini(int(a.k), 2 * BEAST)
			back[a.id] = v
	for d: Dictionary in G.folk.debts.list.duplicate():
		if not (d.acts as Array).is_empty() and (d.acts as Array).all(func(id: String) -> bool: return back.has(id)):
			G.folk.debts.list.erase(d)
	for v: Dictionary in G.folk.villages.values():
		if (v.get("case", {}) as Dictionary).get("beast", false) and not v.case.has("kind") and v.case.k == "steal":
			v.erase("case")
			back[v.id] = v
	if not back.is_empty():
		G.say.call_deferred(Lang.t("Дело о скотине закрыто: судили и за волка у загона. Имя и долг вернули"), "ok")
