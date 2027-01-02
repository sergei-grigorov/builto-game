class_name Agenda
extends RefCounted
## Очередь дел отряда, важное сверху. Новый приказ не отменяет прежний: незаконченное ждёт ниже, и к нему возвращаются сами.
## Список один, но второй очереди внутри дел не заводим: сколько сделано и что осталось, помнит тот, кто дело раздаёт (Shipyard,
## Cabin, RaftOrder и прочие), здесь только порядок и люди.
##
## Кто освободился, спрашивает дело сверху вниз, см. work: где рук уже хватает или чего-то ждут, там ему не находится работы, и он
## берётся за следующее. Так дела идут разом. «За мной», «ждать», «охранять», «своим делом» - не дела: они приостанавливают очередь
## (m.off), пока не скажут «За работу». У человека m.affair - на каком он деле, m.pin - за каким закреплён, m.stage - за каким этапом
## верфи, m.aid - кому помогает, см. Aide.

const REST: Array[String] = ["follow", "stay", "guard", "own", "cutter"]  # поведение без конца
const ENDLESS: Array[String] = ["log", "stone", "food", "fiber", "plank", "stock", "plant", "snare"]  # дела, у которых конца нет: всех людей себе не забирают
const PASSING: Array[String] = ["log", "stone", "food", "fiber", "plank", "stock"]  # из них без счёта и срока: занятие до следующего приказа
const TOLD: Array[String] = ["scaffold", "unscaf", "mend", "scrape"]  # о конце скажет тот, кто раздаёт: Squad._advance
const AWAY: Array[String] = ["trade", "foray"]  # ушли и вернутся: порядок им не меняют
const FIXED: Array[String] = ["camp", "trade", "foray"]  # крыша - прежде всего, см. Mate: эти всегда наверху
const HULL: Array[String] = ["slip", "keel", "ribs", "skin", "deck"]  # прежние приказы по одному этапу: идут мимо очереди
const DEEDS: Array[String] = ["camp", "make", "craft", "ship", "timber", "house", "furnish", "scaffold", "unscaf", "mend", "strip", "scrape", "boats", "raft", "stow", "freight", "mine", "unsnare", "trade", "foray"] + ENDLESS
const FAR := 150.0  # дальше сами за прежнее дело не берутся: сперва пусть их туда приведут

static var NAME: Dictionary = Lang.deep({"camp": "Разбить лагерь", "ship": "Построить судно", "timber": "Запасти лес под судно", "furnish": "Обставить дом", "scaffold": "Поставить леса", "unscaf": "Разобрать леса", "mend": "Заделать пробоины", "strip": "Разобрать судно", "scrape": "Вычистить днище", "boats": "Построить шлюпку", "raft": "Связать плот", "freight": "Помочь с перевозкой груза", "unsnare": "Собрать силки", "log": "Рубить лес", "stone": "Добывать камень", "food": "Собирать еду", "fiber": "Собирать волокно", "plank": "Пилить доски", "stock": "Делать запасы", "plant": "Сажать лес", "snare": "Ставить силки"})

var s: Squad
var list: Array = []  # {id, job, goal - что готовят, deal - поручение, at - где был склад, only - только закреплённые, hold - отложено, been - начато}
var ver := 0  # меняется, когда странице есть что перерисовать
var lean := false  # сейчас спрашивают только о насущном: впрок - когда и на следующих делах рук хватает
var _no := 0
var _t := 0
var _goal := {}  # чью заготовку сейчас видит Squad.goal
var _lead := 0  # у какого дела склад
var _ended := false  # дело кончилось: о возврате к прежнему скажет первый, кто за него возьмётся


func _init(of: Squad) -> void:
	s = of


## Очередь - у отряда игрока на земле. Команда судна живёт по вахтам, чужие слушают своего вожака.
func on() -> bool:
	return s.host == null and not s.sea


# --- записи


func by_id(id: int) -> Dictionary:
	for e: Dictionary in list:
		if int(e.id) == id:
			return e
	return {}


func of(job: String) -> Dictionary:
	for e: Dictionary in list:
		if e.job == job:
			return e
	return {}


## Чьё это дело в списке. Шлюпки и плоты для погрузки - часть погрузки, леса для разборки - часть разборки.
func kind(job: String) -> String:
	if job in ["raft", "boats"] and s.stowing.has("after"):
		return "stow"
	if job in ["scaffold", "unscaf"] and s.strip.on():
		return "strip"
	return job


func _add(job: String, first := true) -> Dictionary:
	_no += 1
	var e := {"id": _no, "job": job}
	if s.depot != Vector3.INF:
		e.at = G.arr(s.depot)
	if first:
		list.insert(0 if job in FIXED else _top(), e)
	else:
		list.append(e)
	ver += 1
	return e


## Первое место, которым распоряжается игрок.
func _top() -> int:
	var n := 0
	while n < list.size() and list[n].job in FIXED:
		n += 1
	return n


## Идёт ли оно ещё.
func _live(e: Dictionary) -> bool:
	match str(e.job):
		"make":
			return not (e.get("goal", {}) as Dictionary).is_empty()
		"craft":
			return s.deals.any(func(o: Dictionary) -> bool: return int(o.no) == int(e.deal))
		"camp":
			return not s.camp.is_empty() and not e.get("ready", false)
		"ship":
			return not s.yard.line.is_empty()
		"timber":
			return not s.yard.fund.is_empty()
		"house":
			return s.cabins.busy()
		"furnish":
			return s.cabins.fit.busy()
		"strip":
			return s.strip.on()
		"boats":
			return s.wants_boats or not s.skiff.is_empty() or is_instance_valid(s.tug)
		"raft":
			return not s.plot.is_empty()
		"stow":
			return not s.stowing.is_empty()
		"mine":
			return not s.mine.is_empty()
		"freight":
			return G.folk.freight.orders.any(func(o: Freight.Order) -> bool: return o.mine)
		"unsnare":
			return not G.snares.of(Trapper.tag(s)).is_empty()
		"trade":
			return not s.trade.now.is_empty()
		"foray":
			return s.foray.on()
		"scaffold", "unscaf":
			return not s.scaf.is_empty()
	return true


func _drop(e: Dictionary, done := true) -> void:
	list.erase(e)
	for m: Dictionary in s.mates:
		if int(m.get("pin", 0)) == int(e.id):
			loose(m)
		if int(m.get("affair", 0)) == int(e.id):
			m.erase("affair")
	if is_same(e.get("goal"), _goal):
		_goal = {}
	_ended = _ended or done and not e.job in AWAY
	ver += 1


## Дело сделано: так о нём говорит тот, кто его раздавал.
func over(job: String) -> void:
	for e: Dictionary in list.duplicate():
		if e.job == job and (job in TOLD or job == "camp" or not _live(e)):
			_drop(e)


## Нужна ли ещё эта заготовка: пока её тесали, игрок мог заняться другой.
func wants(g: Dictionary) -> bool:
	return is_same(s.goal, g) or list.any(func(e: Dictionary) -> bool: return is_same(e.get("goal"), g))


## Сверить список с тем, что на самом деле начато: дела начинают и кончают в разных местах, и старые записи списка не знали.
func sync() -> void:
	var g := s.goal
	if g.is_empty():
		for e: Dictionary in list.duplicate():
			if not _goal.is_empty() and is_same(e.get("goal"), _goal):
				_drop(e)  # отменили мимо очереди
	elif not list.any(func(e: Dictionary) -> bool: return is_same(e.get("goal"), g)):
		for e: Dictionary in list.duplicate():
			if e.job == "make" and e.goal.id == g.id and not Squad.BIG.has(g.id):
				_drop(e, false)  # то же самое, но другое число
		_add("make").goal = g
	for e: Dictionary in list.duplicate():
		if not _live(e) or kind(e.job) != e.job:
			_drop(e, kind(e.job) == e.job)
		elif e.get("only", false) and pinned(e).is_empty():
			e.erase("only")  # посланных не осталось: дело открыто всем
	for job: String in ["timber", "ship", "furnish", "house", "mine", "raft", "boats", "stow", "strip", "foray", "trade"]:
		if kind(job) == job and of(job).is_empty() and _live({"job": job}):
			_add(job, job in FIXED or s.mates.any(func(m: Dictionary) -> bool: return m.job == job))
	for o: Dictionary in s.deals:
		if not list.any(func(e: Dictionary) -> bool: return e.job == "craft" and int(e.deal) == int(o.no)):
			_add("craft").deal = int(o.no)
	for m: Dictionary in s.mates:
		var job := kind(str(m.job))
		if (job in TOLD or job in ENDLESS or job in ["freight", "unsnare"]) and of(job).is_empty() and _live({"job": job}):
			_add(job)
		if job == "make" and by_id(int(m.get("affair", 0))).get("job", "") != "make":
			m.affair = of("make").get("id", 0)
		if m.has("stage") and not str(m.stage) in s.yard.line:
			loose(m)  # этап закончен: свободен
	_mirror()


## Squad.goal - заготовка, что сейчас важнее: на неё смотрят переправа, покраска и экран.
func _mirror() -> void:
	_goal = of("make").get("goal", {})
	s.goal = _goal


# --- слово игрока


## Приказ отдан и уже исполняется, см. Squad.order: он встаёт первым. named - сказано поимённо: этих с дела не снимают, а прочих
## на него не зовут.
func told(job: String, who: Array, named: bool) -> void:
	if not on():
		return
	job = kind(job)
	for m: Dictionary in who:
		if named and not who.any(func(o: Dictionary) -> bool: return Court.key(o) == str(m.get("aid", ""))):
			m.erase("aid")
	if job in REST:
		for m: Dictionary in who:
			m.off = true
		ver += 1
		return
	if not named:
		for e: Dictionary in list.duplicate():
			if e.job in PASSING and e.job != job:
				_drop(e, false)
	if job in HULL:
		for m: Dictionary in who:
			loose(m)
			m.erase("off")
		return
	if not job in DEEDS:
		return
	sync()
	var e := of(job)
	if job == "craft" and not s.deals.is_empty():
		for o: Dictionary in list:
			if o.job == "craft" and int(o.deal) == int(s.deals[-1].no):
				e = o
	var fresh: bool = e.is_empty() or not e.has("been")
	if e.is_empty():
		e = _add(job)
	if not job in FIXED:
		list.erase(e)
		list.insert(_top(), e)
	e.erase("hold")
	e.been = true
	if fresh and named:
		e.only = true
	elif not named:
		e.erase("only")
	# Кого послали поимённо, того приказ «всем» с дела не снимает. Посланы все до одного - слушают новый.
	var kept := who.filter(func(m: Dictionary) -> bool: return not named and m.has("pin") and int(m.pin) != int(e.id) and by_id(int(m.pin)).has("id") and not by_id(int(m.pin)).get("hold", false))
	if kept.size() == who.size():
		kept.clear()
	for m: Dictionary in who:
		if m in kept:
			m.erase("off")
			if job == "craft":
				m.erase("deal")
				m.erase("was")
			_put(m, by_id(int(m.pin)))
			continue
		if named or int(m.get("pin", 0)) != int(e.id):
			loose(m)  # кого послали на это же дело, тот за ним и остаётся
		if job != "craft":
			m.erase("off")  # от шагающего следом вещь просят между делом: сделает и догонит
		m.affair = int(e.id)
		if named:
			m.pin = int(e.id)
	_ended = false
	_mirror()
	ver += 1


## Снять закрепление.
func loose(m: Dictionary) -> void:
	m.erase("pin")
	m.erase("stage")


## Озлобленные от тяжёлой работы отказываются, см. Mutiny: сами они к ней тоже не вернутся.
func _balks(e: Dictionary) -> bool:
	var no := s.court.mutiny.balk(e.job)
	if no != "":
		G.say(no, "bad")
	return no != ""


## Закрепить человека за делом, а на верфи - и за этапом. Идёт туда сразу.
func pin(m: Dictionary, e: Dictionary, stage := "") -> void:
	if e.job in FIXED or _balks(e):
		return
	if how_far(e, m) > FAR:
		G.say("%s: %s" % [short(m), Lang.t("далеко отсюда, %d м: отведи людей туда") % roundi(how_far(e, m))], "bad")
		return
	m.erase("aid")
	m.erase("off")
	m.pin = int(e.id)
	m.erase("stage")
	if stage != "":
		m.stage = stage
	e.erase("hold")
	_put(m, e)
	_call(m)
	ver += 1


func unpin(m: Dictionary) -> void:
	loose(m)
	_call(m)
	ver += 1


## Одним касанием: закреплён - отпустить, нет - послать.
func send(m: Dictionary, e: Dictionary, stage := "") -> void:
	if int(m.get("pin", 0)) == int(e.id) and str(m.get("stage", "")) == stage:
		unpin(m)
	else:
		pin(m, e, stage)


func shift(e: Dictionary, d: int) -> void:
	var i := list.find(e)
	var j := clampi(i + d, _top(), list.size() - 1)
	if i < _top() or i == j:
		return
	list.remove_at(i)
	list.insert(j, e)
	_mirror()
	ver += 1


## Сделать первым: на него переходят сразу, а не когда кончат начатое.
func first(e: Dictionary) -> void:
	if _balks(e):
		return
	e.erase("hold")
	shift(e, -list.size())
	for m: Dictionary in s.mates:
		if _hired(m) and not m.has("pin") and int(m.get("affair", 0)) != int(e.id):
			_call(m)
	rouse()


## Отложить: остаётся в списке, но никто за него не возьмётся.
func hold(e: Dictionary, yes: bool) -> void:
	if yes:
		var who := men(e)
		e.hold = true
		for m: Dictionary in pinned(e):
			loose(m)
		for m: Dictionary in who:
			_base(m)
			_call(m)
	else:
		e.erase("hold")
	rouse()
	ver += 1


## Отменить совсем. Недостроенный дом стоит как есть, и его только откладывают.
func cancel(e: Dictionary) -> String:
	var who := men(e)
	match str(e.job):
		"house":
			hold(e, true)
			return ""
		"camp":
			var wait := G.folk.parcel.warn(null, s)
			return wait if wait != "" else s.strike_camp()
		"trade":
			s.trade.turn_back()
			return ""
		"foray":
			s.foray.recall()
			return ""
		"make":
			if is_same(s.goal, e.goal):
				s.goal = {}
				_goal = {}
			e.goal = {}
		"craft":
			for o: Dictionary in s.deals.duplicate():
				if int(o.no) == int(e.deal):
					Workshop.close(s, o)
		"ship":
			s.yard.quit()
		"timber":
			s.yard.fund = {}
			s.yard.ver += 1
		"furnish":
			var f := s.cabins.fit
			f.plans.clear()
			f.jobs = f.jobs.filter(func(j: Dictionary) -> bool: return f._busy.has(j.i))
		"strip":
			s.strip.stop()
		"boats":
			BoatOrder.drop(s)
			s.wants_boats = false
		"raft":
			RaftOrder.drop(s)
		"stow":
			Stowage._done(s, Lang.t("погрузку отставили"), "ok")
		"mine":
			s.mine = {}
		"unsnare":
			Trapper._done(s)
		"scaffold", "unscaf":
			if not "scaf" in s.yard.line:
				s.scaf = {}
		"mend":
			s.scaf = {}
			s.mend.woods = false
	_drop(e, false)
	for m: Dictionary in who:
		if m in s.mates:
			if not m.job in REST:
				_base(m)
			_call(m)
	_mirror()
	rouse()
	return ""


## «За работу»: кто шёл следом, стоял или был при своём ремесле, возвращается к очереди.
func resume(who: Array) -> int:
	var n := 0
	sync()
	for e: Dictionary in list:
		if not e.get("hold", false) and not e.job in FIXED:
			if _balks(e):
				return 0
			break
	for m: Dictionary in who:
		if not m in idle([m]) or not m.job in REST:
			continue
		m.erase("off")
		_base(m)
		_call(m)
		n += 1
	rouse(true)
	ver += 1
	return n


## Кто не у дел по слову игрока: идёт следом, стоит, охраняет, занят своим.
func idle(who: Array) -> Array:
	return who.filter(func(m: Dictionary) -> bool: return m.has("off") and not _gone(m) and Rowers.of(s, m) == null)


func _base(m: Dictionary) -> void:
	m.job = "own" if not s.camp.is_empty() else "stay"
	if s.depot != Vector3.INF:
		m.post = G.arr(s.depot)


## Бросить начатое и спросить дело заново. С ношей на плече сперва донесёт.
func _call(m: Dictionary) -> void:
	var q := s.person(m)
	if q == null or not q.brain is Mate or _gone(m) or s._aboard(q):
		return
	var b := q.brain as Mate
	b._haste = 0.0
	b._wait = minf(b._wait, 0.3)
	if not q._load.visible and not (not q._steps.is_empty() and q._steps[0].has("ride")):
		s._free(q)


# --- кому что делать


## В отряде ли он сейчас: за лесом, на деле, под стражей и на ночлеге в дороге очередь его не трогает.
func _gone(m: Dictionary) -> bool:
	return m.has("haul_away") or m.has("foray") or m.has("held") or m.has("halt") or m.get("away", false) or m.get("out", false) or m.get("wait", false) or m.get("watch", false) or str(m.job) in AWAY


## Берёт ли он дела из очереди.
func _hired(m: Dictionary) -> bool:
	return not m.has("off") and not _gone(m) and str(m.job) != "unsnare" and (str(m.job) in ["own", "stay"] or kind(str(m.job)) in DEEDS)


## Можно ли одолжить его с другого дела: позвать поднять тяжёлое, см. Workshop.
func lends(m: Dictionary) -> bool:
	return on() and _hired(m) and not m.has("pin") and not m.has("aid") and not str(m.job) in ["craft", "stow"]


## Закреплён за стройкой, а она вся ждёт, что игрок решит о лесах: пока берётся за другое. Закрепление при нём, решат - вернётся.
func _spare(m: Dictionary) -> bool:
	return m.has("pin") and by_id(int(m.pin)).get("job", "") == "ship" and s.yard.stands()


func _takes(e: Dictionary, m: Dictionary) -> bool:
	if e.get("hold", false) or e.job in FIXED:
		return false
	if m.has("pin") and int(m.pin) != int(e.id) and not _spare(m):
		return false
	if e.get("only", false) and int(m.get("pin", 0)) != int(e.id):
		return false
	if e.job == "craft" and int(m.get("deal", 0)) != int(e.deal) and (m.has("deal") or s.mates.any(func(o: Dictionary) -> bool: return int(o.get("deal", 0)) == int(e.deal))):
		return false  # мастера там уже есть и сами позовут, если не справятся
	return e.job != "unsnare" and how_far(e, m) < FAR


## Хватает ли там уже рук, когда есть и другие дела.
func _full(e: Dictionary, m: Dictionary) -> bool:
	var there := men(e).filter(func(o: Dictionary) -> bool: return not is_same(o, m))
	if e.job in ENDLESS:
		return there.size() >= ceili(s.mates.filter(_hired).size() * 0.5)
	if e.job == "make" and not Squad.BIG.has(e.goal.id):
		var n := there.filter(func(o: Dictionary) -> bool: return s.person(o) != null and not s.person(o)._steps.is_empty()).size()
		var left := int(e.goal.n) - s._have(e.goal.id)
		return left > 0 and n * int(Shipyard.YIELD.get(e.goal.id, 1)) >= left
	return false


## Дело свободному человеку: сперва самое важное, где ему есть чем помочь. Зовёт Mate вместо Squad.work.
func work(q: Person, job: String) -> Array:
	var m := (q.brain as Mate).m
	if not on() or job != str(m.job) or not _hired(m):
		return s.work(q, job)
	# Накормить своих важнее: повар у котла, и добытчик, которого он позвал.
	var eat := s.victual.chore(q, m)
	if eat.is_empty() and job == "own":
		eat = s.victual.duty(q)
	if not eat.is_empty():
		return eat
	if list.is_empty() or of(kind(job)).is_empty() and job in DEEDS:
		sync()
	var boss := Aide.boss(self, m)
	if not boss.is_empty():
		var by: Variant = Aide.work(self, q, m, boss)
		if by != null:
			return by
	var many := list.size() > 1 and not m.has("pin")
	var later := []  # где рук уже хватает или осталось только впрок: спросят ещё раз, если на других делах места не нашлось
	for e: Dictionary in list.duplicate():
		if not e in list or not _takes(e, m):
			continue
		if e.job in ["ship", "timber"] and s.yard.host_far():
			m.job = e.job
			m.affair = int(e.id)
			return []  # игрок далеко: у стапеля работа идёт по часам
		if many and (e.job == "ship" or _full(e, m)):
			later.append(e)
			if e.job != "ship":
				continue
		lean = many
		var r := attempt(e, q, m)
		lean = false
		if not r.is_empty() or e.job == "stow" and kind(str(m.job)) == "stow":
			return r  # на погрузке шлюпку ждут все вместе
	for e: Dictionary in later:
		var r := attempt(e, q, m) if e in list else []
		if not r.is_empty():
			return r
	if str(m.job) == "own" or not list.any(func(e: Dictionary) -> bool: return e.job == kind(str(m.job))):
		return s.work(q, str(m.job))
	return []


## Чем на нём заняты сейчас: до погрузки строят недостающие шлюпки и плоты, до разборки судна - леса.
func _now(e: Dictionary) -> String:
	if e.job == "stow" and s.stowing.has("after"):
		return "boats" if s.stowing.after.kind == "boat" else "raft"
	return "scaffold" if e.job == "strip" and s.strip.step == "woods" else str(e.job)


## Спросить это дело. Пусто - здесь ему сейчас делать нечего.
func attempt(e: Dictionary, q: Person, m: Dictionary) -> Array:
	var was := str(m.job)
	var job := _now(e)
	match job:
		"craft":
			if int(m.get("deal", 0)) != int(e.deal):
				for o: Dictionary in s.deals:
					if int(o.no) == int(e.deal):
						Workshop.enlist(s, m, o)
		"make":
			s.goal = e.goal
	m.job = job
	var r := Trapper.tend(s, q) if job == "snare" else s.work(q, job)
	if job == "make":
		if s.goal.is_empty():
			_drop(e)
		_mirror()
	if not r.is_empty():
		_took(m, e)
	elif str(m.job) == job and was != job and (not m.has("pin") or _spare(m)):
		m.job = was
	return r


func _took(m: Dictionary, e: Dictionary) -> void:
	if int(m.get("affair", 0)) != int(e.id):
		m.affair = int(e.id)
		ver += 1
	if _ended and e in list and not e.job in ENDLESS:
		_ended = false
		if not e.has("been"):
			G.say(Lang.t("%s: берёмся за следующее: %s") % [s.word(), Lang.low(title(e))], "ok")
		else:
			G.say(Lang.t("%s: возвращаемся к делу: %s") % [s.word(), Lang.low(title(e))], "ok")
	e.been = true


func _put(m: Dictionary, e: Dictionary) -> void:
	if e.job == "craft" and int(m.get("deal", 0)) != int(e.deal):
		for o: Dictionary in s.deals:
			if int(o.no) == int(e.deal):
				Workshop.enlist(s, m, o)
	m.job = _now(e)
	m.affair = int(e.id)


## Раз в пару секунд: кто встал у склада или на пост, сам дела не спросит - его зовут. Остальные спрашивают, когда освободятся.
func tick() -> void:
	if not on():
		return
	_t += 1
	if _t % 2 == 1:
		return
	for m: Dictionary in s.mates:
		if str(m.job) in ["follow", "guard", "cutter"]:
			if not m.has("off"):
				m.off = true
				ver += 1
		elif m.has("off") and kind(str(m.job)) in DEEDS and not str(m.job) in AWAY + ["craft", "unsnare"]:
			m.erase("off")
			ver += 1
	Aide.tick(self)
	sync()
	rouse()
	_store()


func rouse(all := false) -> void:
	for m: Dictionary in s.mates:
		if not _hired(m) or m.has("aid") and not Aide.boss(self, m).is_empty():
			continue
		if not (str(m.job) == "stay" or str(m.job) == "own" and (all or str(m.get("trade", "")) == "guard" or s.person(m) == null)):
			continue
		for e: Dictionary in list:
			if _takes(e, m) and not (e.job == "ship" and s.yard.halt):
				_put(m, e)
				break


## Без лагеря склад идёт за главным делом: вернулись к прежнему - и складывают снова там. Стоит лагерь - склад в нём.
func _store() -> void:
	if not s.camp.is_empty():
		return
	for e: Dictionary in list:
		if e.get("hold", false) or e.job in FIXED or how_far(e) > FAR or e.job == "ship" and s.yard.halt:
			continue
		if int(e.id) != _lead:
			_lead = int(e.id)
			if e.has("at") and s.depot != Vector3.INF and G.flat(G.vec(e.at)).distance_to(G.flat(s.depot)) > 14.0:
				s.settle(G.vec(e.at))
		if s.depot != Vector3.INF:
			e.at = G.arr(s.depot)
		return


## Где это дело. INF - всё равно где.
func place(e: Dictionary) -> Vector3:
	match str(e.job):
		"ship", "timber":
			return s.yard.at
		"house":
			return s.site.get("at", Vector3.INF)
		"raft":
			return s.plot.get("dry", Vector3.INF)
		"boats":
			return (s.skiff.at as Transform3D).origin if not s.skiff.is_empty() else Vector3.INF
		"stow":
			return (s.stowing.v as Vehicle).global_position if is_instance_valid(s.stowing.get("v")) else Vector3.INF
		"mine":
			return G.vec(s.mine.dump) if s.mine.has("dump") else Vector3.INF
		"scaffold", "unscaf":
			return s.scaf.get("at", Vector3.INF)
		"camp":
			return s.camp.get("at", Vector3.INF)
		"make", "furnish":
			return G.vec(e.at) if e.has("at") else Vector3.INF
	return Vector3.INF


## Далеко ли до него: одному человеку или ближнему из всех.
func how_far(e: Dictionary, m := {}) -> float:
	var p := place(e)
	if p == Vector3.INF:
		return 0.0
	if not m.is_empty():
		return G.flat(G.vec(m.at)).distance_to(G.flat(p))
	var d := INF
	for o: Dictionary in s.mates:
		d = minf(d, G.flat(G.vec(o.at)).distance_to(G.flat(p)))
	return d if d < INF else 0.0


# --- этапы верфи


## За каким этапом он закреплён; помощник - за тем, на котором тот, кому он помогает. Пусто - берёт, что идёт по очереди.
func stage_of(m: Dictionary) -> String:
	var boss := Aide.boss(self, m)
	var st := stage_now(boss) if not boss.is_empty() else ""
	if st == "":
		st = str((m if boss.is_empty() else boss).get("stage", ""))
	return st if st in s.yard.line else ""


## Дело на своём этапе: зовёт Shipyard._work прежде общего. Пусто - этапа за ним нет или там сейчас ждут: помогает прочим.
func stage_work(q: Person) -> Array:
	var st := stage_of((q.brain as Mate).m) if on() and q.brain is Mate else ""
	if st == "":
		return []
	var y := s.yard
	var r := bench(q, func(j: Dictionary) -> bool: return j.op.st == st)
	if not r.is_empty():
		return r
	match st:
		"slip":
			return y._slip(q)
		"keel":
			return [] if "slip" in y.line or s.site.has("slip") else y._lay(q)
		"scaf":
			return y._on_part(q, st, Scaffold.stage(s, q)) if y.frame() else []
		"launch":
			return []  # спускают последним, своим чередом
	return y._on_part(q, st, y._stage(q, st)) if not y.done(st) and y._why(st) == "" else []


## Взяться за начатое на козлах, но только за это.
func bench(q: Person, test: Callable) -> Array:
	var shop := s.yard.shop
	if not is_instance_valid(shop):
		return []
	var all := shop.jobs
	shop.jobs = all.filter(test)
	var r := s.yard._join(q) if not shop.jobs.is_empty() else []
	shop.jobs = all
	return r


## На каком этапе он занят прямо сейчас.
func stage_now(m: Dictionary) -> String:
	var q := s.person(m)
	if q == null or q._steps.is_empty() or m.job != "ship":
		return ""
	var id := q.get_instance_id()
	for k: String in s.yard._flight:
		if int(s.yard._flight[k].get("who", 0)) == id:
			return s.yard._flight[k].st
	var j := bench_of(q)
	if not j.is_empty():
		return j.op.st
	if q._steps.any(func(st: Dictionary) -> bool: return st.has("due") and st.do == "build") and not (s.scaf.get("busy", {}) as Dictionary).is_empty():
		return "scaf"
	return ""


## У каких козел или с какой ношей он сейчас.
func bench_of(q: Person) -> Dictionary:
	if not is_instance_valid(s.yard.shop) or q == null or q._steps.is_empty():
		return {}
	for j: Dictionary in s.yard.shop.jobs:
		if q in j.men or q._steps.any(func(st: Dictionary) -> bool: return st.do in ["cut", "drop"] and (st.get("face", Vector3.INF) as Vector3).distance_to((j.node as Node3D).global_position) < 2.5):
			return j
	return {}


# --- для экрана


## Кто на этом деле.
func men(e: Dictionary) -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool:
		match str(e.job):
			"make":
				return m.job == "make" and int(m.get("affair", 0)) == int(e.id)
			"craft":
				return m.job == "craft" and int(m.get("deal", 0)) == int(e.deal)
			"ship":
				return m.job == "ship" or m.job in HULL
			"foray":
				return m.has("foray")
			"camp":
				var q := s.person(m)
				return q != null and q._steps.any(func(st: Dictionary) -> bool: return st.has("lair") or st.has("tent"))
		return kind(str(m.job)) == str(e.job))


func pinned(e: Dictionary, stage := "") -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return int(m.get("pin", 0)) == int(e.id) and (stage == "" or str(m.get("stage", "")) == stage))


func title(e: Dictionary) -> String:
	match str(e.job):
		"make":
			var id := str(e.goal.id)
			return Lang.t("Заготовить: %s") % Lang.low(Squad.BIG[id] if Squad.BIG.has(id) else Lang.t("Еда") if id == "food" else Items.title(id))
		"craft":
			for o: Dictionary in s.deals:
				if int(o.no) == int(e.deal):
					return Lang.t("Смастерить: %s") % Lang.low(Workshop.title(o))
		"ship":
			var name: String = Kinds.NAME.get(s.yard.o.get("kind", ""), "")
			return Lang.t("Построить судно: %s, %s м") % [Lang.low(name), G.fmt(float(s.yard.o.l))] if name != "" else Lang.t("Построить судно: %s м") % G.fmt(float(s.yard.o.get("l", 0.0)))
		"house":
			var h := _house()
			return Lang.t("Построить: %s") % Lang.low(CabinPlan.title(h.o)) if not h.is_empty() else Lang.t("Построить дом")
		"mine":
			return Lang.t("Шахта: %s") % Lang.low(Mine.ORES.get(s.mine.get("id", ""), ""))
		"raft":
			return Lang.t("Связать плот с пушкой") if s.plot.get("gun", false) else NAME.raft
		"boats":
			return NAME.boats if not s.skiff.is_empty() or not s.wants_boats else Lang.t("Добыть лодки на всех")
		"stow":
			return Lang.t("Выгрузить на берег") if s.stowing.get("out", false) else Lang.t("Погрузить запас")
		"trade":
			return Lang.t("Торговля: %s") % s.trade._town()
		"foray":
			return Lang.t("Вылазка: %s") % Foray.town(s.foray.now).get("name", "?")
	return NAME.get(e.job, str(e.job))


func _house() -> Dictionary:
	var c := s.cabins
	var e: Array = c.todo[0] if not c.todo.is_empty() else c._held[0].e if not c._held.is_empty() else []
	return c.houses[e[7]] if not e.is_empty() else {}


## Сколько сделано: {done, all, text}. Пусто - дело без счёта.
func progress(e: Dictionary) -> Dictionary:
	match str(e.job):
		"make":
			var g: Dictionary = e.goal
			return _of(int(g.get("got", 0)) if Squad.BIG.has(g.id) else mini(s._have(g.id), int(g.n)), int(g.n))
		"craft":
			for o: Dictionary in s.deals:
				if int(o.no) == int(e.deal):
					return _of(int(o.got), int(o.n))
		"ship":
			var y := s.yard
			var n := 0
			var left := 0
			for st: String in y.o.get("on", {}):
				n += int(y.have.get(st, 0))
			for st: String in y.line:
				left += maxi(1, int(y.state(st).left))
			return {"done": n, "all": n + left, "text": Lang.t("%d%%, этапов осталось %d") % [int(100.0 * n / maxf(1.0, n + left)), y.line.size()]}
		"timber":
			var t := s.yard.timber()
			return _of(mini(int(t.have), int(t.need)), int(t.need))
		"house":
			var h := _house()
			var k := 1.0 - float(h.left) / maxf(1.0, h.n) if not h.is_empty() else 0.0
			return {"done": k, "all": 1.0, "text": "%d%%" % int(k * 100.0)}
		"furnish":
			var n := s.cabins.fit.jobs.size()
			return {"done": 0, "all": 0, "text": Lang.t("осталось %d") % n} if n > 0 else {}
		"raft":
			return _of((s.plot.get("logs", []) as Array).size(), RaftOrder.size(s))
		"boats":
			if not s.skiff.is_empty():
				return _of(int(s.skiff.on), BoatOrder.parts(s.skiff).size())
			return _of(s.crafts(), ceili(s.mates.size() / 4.0)) if s.wants_boats else {}
		"mine":
			return _of(mini(int(s.mine.get("got", 0)), int(s.mine.get("n", 0))), int(s.mine.get("n", 0)))
		"strip":
			return _of(s.strip.n, s.strip.total)
		"camp":
			return _of(mini(s.camp_beds(), s.mates.size() + 1), s.mates.size() + 1)
		"scaffold":
			var left := (s.scaf.get("parts", []) as Array).size()
			return {"done": 0, "all": 0, "text": Lang.t("осталось %d") % left} if left > 0 else {}
	return {}


func _of(n: int, all: int) -> Dictionary:
	return {"done": n, "all": all, "text": Lang.t("%d из %d") % [n, all]}


## Чего ждут - простыми словами. Пусто - дело идёт.
func why(e: Dictionary) -> String:
	if e.get("hold", false):
		return Lang.t("отложено")
	if e.job == "trade":
		return ""
	if e.job == "foray":
		return s.foray.note()
	if s.mates.all(func(m: Dictionary) -> bool: return m.has("off")):
		return Lang.t("люди не у дел, ждут слова «За работу»")
	if e.job == "ship" and s.yard.stands():
		return Lang.t("ждёт решения о лесах")
	var d := how_far(e)
	if d > FAR:
		return Lang.t("далеко отсюда, %d м: отведи людей туда") % roundi(d)
	if Mate.late():
		return Lang.t("до утра")
	if Folk.storm():
		return Lang.t("пережидают грозу")
	var here := men(e)
	if here.any(func(m: Dictionary) -> bool: return m.has("haul_away")):
		return Lang.t("нет леса рядом, ушли в дальний")
	if here.any(func(m: Dictionary) -> bool: return s.person(m) != null and not s.person(m)._steps.is_empty()):
		return ""
	if e.job == "ship":
		var w := _yard_wait()
		if w != "":
			return w
	if e.job == "timber" and s.seeking() or not here.is_empty() and (s.trips._seek or s._seek.has("log") and s.seeking()):
		return Lang.t("нет леса рядом, ищут дальше")
	if here.is_empty():
		if e.get("only", false) and not pinned(e).is_empty():
			return Lang.t("ждут: %s") % names(pinned(e))
		if e.job == "camp":
			return ""
		return Lang.t("все на другом деле") if s.mates.any(func(m: Dictionary) -> bool: return _hired(m) and kind(str(m.job)) in DEEDS) else Lang.t("нет свободных рук")
	return ""


func _yard_wait() -> String:
	var y := s.yard
	var said := ""
	for st: String in y.line:
		var w := stage_wait(st)
		if w == "":
			return ""
		said = said if said != "" else "%s: %s" % [Lang.low(Draft.NAME[st]), w]
	return said


func stage_wait(st: String) -> String:
	var y := s.yard
	if y.asks() and y._held.has(st):
		return Lang.t("ждёт решения о лесах")
	if y.lack.has(st):
		return Lang.t("самим не добыть: %s") % Lang.low(Items.title(y.lack[st]))
	if not st in ["slip", "launch"] and y.old_woods():
		return y._why(st)
	return y._why_launch() if st == "launch" else "" if st in ["slip", "keel"] else str(y.state(st).wait) if st == "scaf" else y._why(st)


## Большое дело по частям: [{key, name, text, done, all, wait, men}]. key - этап верфи: его двигают и пропускают, прочее - для вида.
func parts(e: Dictionary) -> Array:
	var out := []
	var add := func(name: String, p: Dictionary, men_ := [], wait := "", key := "") -> void:
		out.append({"key": key, "name": name, "text": p.get("text", ""), "done": p.get("done", 0), "all": p.get("all", 0), "wait": wait, "men": men_})
	match str(e.job):
		"ship":
			var y := s.yard
			var need := {"log": 0, "plank": 0}
			var at := {}
			for st: String in y.line:
				at[st] = y.state(st)
				for id: String in need:
					need[id] = int(need[id]) + int((at[st].need as Dictionary).get(id, 0))
			for id: String in need:
				if int(need[id]) > 0:
					var bring := men(e).filter(func(m: Dictionary) -> bool: return m.get("get", "") == id and s.person(m) != null and not s.person(m)._steps.is_empty() and stage_now(m) == "")
					add.call(Lang.t("Заготовить: %s") % Lang.low(Items.title(id)), _of(mini(s.count(id), int(need[id])), int(need[id])), bring)
			for st: String in y.line:
				var q: Dictionary = at[st]
				var n := int(q.done)
				var wait := stage_wait(st)
				add.call(Draft.NAME[st], _of(n, n + int(q.left)) if int(q.left) > 0 and st != "launch" else {}, men(e).filter(func(m: Dictionary) -> bool: return stage_now(m) == st), wait, st)
		"house":
			var left := {}
			for q: Array in s.cabins.todo:
				left[q[4]] = int(left.get(q[4], 0)) + 1
			for st: String in CabinPlan.STAGES:
				if left.has(st):
					add.call(Lang.up(CabinPlan.STAGE[st]), {"text": Lang.t("осталось %d") % int(left[st])})
		"camp":
			add.call(Lang.t("Костёр"), {"text": Lang.t("готово") if s.camp.get("fire", false) else ""})
			add.call(Lang.t("Шалаши и лежанки"), progress(e), men(e))
		"raft":
			add.call(Lang.t("Брёвна"), progress(e))
			add.call(Lang.t("Связать верёвкой"), {"text": Lang.t("готово") if s.plot.has("v") else ""})
			if s.plot.get("gun", false):
				add.call(Lang.t("Вкатить пушку"), {})
		"stow":
			if s.stowing.has("after"):
				var boat: bool = s.stowing.after.kind == "boat"
				add.call(NAME.boats if boat else NAME.raft, progress({"job": "boats" if boat else "raft"}), men(e))
			for k: String in s.stowing.get("todo", []):
				add.call(NAME.boats if k == "boat" else NAME.raft, {})
			if not out.is_empty():
				add.call(Lang.t("Перенести груз"), {})
		"mine":
			if s.mine.has("pts"):
				add.call(Lang.t("Прокопать ход"), _of(int(s.mine.get("k", 0.0)), int(Mine.length(s.mine))))
				add.call(Lang.t("Добыть руду"), progress(e))
		"strip":
			if s.strip.step in ["haul", "woods", "clear"]:
				add.call(Lang.up(s.strip.note()), {})
			add.call(Lang.t("Снять и сложить"), progress(e))
	return out


## Имена покороче: «Егор, Лука и ещё 3».
static func names(who: Array, most := 3) -> String:
	return ", ".join(who.slice(0, most).map(func(m: Dictionary) -> String: return short(m))) + (Lang.t(" и ещё %d") % (who.size() - most) if who.size() > most else "")


static func short(m: Dictionary) -> String:
	return str(m.name).get_slice(" ", 0)


# --- сохранение


func save() -> Dictionary:
	if not on():
		return {}
	sync()
	return {"no": _no, "lead": _lead, "list": list.map(func(e: Dictionary) -> Dictionary:
		var o := e.duplicate(true)
		if o.has("goal"):
			o.goal.erase("busy")  # кто тесал, начнёт своё бревно заново
		return o)}


## После всех прочих дел отряда. В прежних записях очереди не было: её соберёт sync, а люди, что стояли или были при своём ремесле,
## так и остаются, пока не позовут.
func restore(d: Dictionary) -> void:
	list = d.get("list", [])
	_no = int(d.get("no", 0))
	_lead = int(d.get("lead", 0))
	_goal = {}
	if not on():
		return
	s.goal.erase("busy")
	if d.is_empty():
		for m: Dictionary in s.mates:
			if m.job in ["own", "stay"] and not m.has("lull"):
				m.off = true
	else:
		_mirror()
