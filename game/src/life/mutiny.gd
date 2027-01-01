class_name Mutiny
extends RefCounted
## Терпение людей. Дух падает по ступеням, и каждую видно заранее: ворчат, отказываются от тяжёлой работы, присылают выборного с
## требованием и сроком, а не выполнил - бунт. На суше недовольные забирают свою долю и уходят, на судне запирают капитана или игрока
## и уводят судно. Верные остаются с игроком. Выполнил, что просили, - всё улеглось.

const GRUMBLE := 0.35
const SULK := 0.0  # ниже этого тяжёлой работы не берут
const DEMAND := -0.25  # ниже этого шлют выборного
const HATE := -0.85  # а тут уже ненавидят
const TERM := 1.5  # суток на требование
const HEAVY: Array[String] = ["log", "stone", "mine", "slip", "keel", "ribs", "skin", "deck", "house", "ship", "timber", "scrape", "plant", "freight", "furnish", "raid"]
const PAY := 3  # монет каждому, когда просят поделиться
const YIELD := 30.0  # с таким здоровьем в драке сдаются
static var WANT: Dictionary = Lang.deep({
	"cap": "смени капитана, %s никуда не годится", "stock": "верни в общий запас, что забрал", "punish": "накажи вора, которого отпустил: %s", "feed": "накорми людей досыта, по две порции на каждого", "shore": "пристань к берегу и дай людям сойти", "share": "поделись добром, по 3 монеты каждому",
})

var c: Court
var stage := 0  # 0 всё ровно, 1 ворчат, 2 отказываются, 3 ждут ответа, 4 бунт
var low := -1.0  # с какого часа дух на дне
var ask: Dictionary = {}  # {what, who, due, thief, said, met, sure, again}
var snap: Dictionary = {}  # обобрал своих или сломал жильё: {left - секунд на ответ, who, why, now - ответа не ждут, t, said}
var riot: Dictionary = {}  # {kind: land | sea, lead, bad: [люди], good, step, t, cap}
var reached := false  # бунтовщики уже добрались до игрока
var _hit := 0.0


func _init(of: Court) -> void:
	c = of


## Дух без учёта жалованья: из-за денег ворчат и работают хуже, но ни требований, ни бунта из этого не выходит.
func spirit() -> float:
	return Regard.spirit(c.s) + c.s.wages.gloom()


## Возьмут ли люди такое дело. Пусто - возьмут.
func balk(job: String) -> String:
	if not riot.is_empty():
		return Lang.t("Тебя больше не слушают: на судне бунт") if riot.kind == "sea" else Lang.t("Тебя больше не слушают")
	if stage >= 2 and job in HEAVY:
		return Lang.t("Люди отказываются от тяжёлой работы: %s") % (", ".join(c.reasons().slice(0, 2)).replace("- ", "").replace("+ ", ""))
	return ""


## Раз в секунду из Court.tick.
func tick(dt: float) -> void:
	var s := c.s
	if not riot.is_empty():
		_riot(dt)
		return
	if s.mates.is_empty():
		stage = 0
		ask = {}
		return
	if not snap.is_empty():
		_count(dt)
		return
	if not c.purse.is_empty() and c.stripped() and _can():
		surround("steal", c.strike("steal"))
		return
	if not ask.is_empty():
		_press()
		return
	var k := spirit()
	var now := 2 if k < SULK else 1 if k < GRUMBLE else 0
	if now > stage:
		var why := c.reasons()
		c.note(_where() + (Lang.t("Люди ворчат: %s") if now == 1 else Lang.t("Люди злятся и отказываются от тяжёлой работы: %s")) % (why[0].trim_prefix("- ").trim_prefix("+ ") if not why.is_empty() else Lang.t("всё не так")))
	elif now < stage and now == 0:
		c.note(_where() + Lang.t("Люди повеселели, ворчать перестали"), "", "ok")
	stage = now
	if k >= DEMAND or s.mates.size() < 3:
		low = -1.0
		return
	if low < 0.0:
		low = G.sky.time
	elif G.sky.time - low > 0.2:
		demand()


func _where() -> String:
	return c.place(c.s.mates[0])


# --- требование


## Выборный приходит с одним требованием: с тем, что болит сильнее.
func demand() -> void:
	var s := c.s
	var thief := _thief()
	var weak := s.mates.filter(func(m: Dictionary) -> bool: return m.get("weak", false)).size()
	var what := "share"
	if not thief.is_empty():
		what = "punish"
	elif _bad_cap():
		what = "cap"
		thief = c.s.mates.filter(func(m: Dictionary) -> bool: return m.get("cap", false))[0]
	elif c.share_taken() > Court.FAIR:
		what = "stock"
	elif weak * 3 >= s.mates.size():
		what = "feed"
	elif s.sea and not s.ashore and is_instance_valid(s.vessel) and s.mates.any(func(m: Dictionary) -> bool: return G.sky.time - float(m.get("land", G.sky.time)) > 3.0):
		what = "shore"
	var list := s.mates.filter(func(m: Dictionary) -> bool: return not m.has("held") and not m.get("cap", false) and not m.get("chief", false) and not is_same(m, thief))
	if list.is_empty():
		return
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return loyalty(a) < loyalty(b))
	var m: Dictionary = list[mini(1, list.size() - 1)]
	ask = {"what": what, "who": Court.key(m), "due": G.sky.time + TERM, "thief": Court.key(thief) if not thief.is_empty() else "", "said": false, "again": false}
	stage = 3
	c.note(_where() + Lang.t("Люди выбрали одного за всех. %s говорит: %s. Срок - до завтрашнего вечера") % [m.name, want()], Court.key(m))
	G.snd.ui("ui_no", -4.0)


func want() -> String:
	var t: String = WANT[ask.what]
	return t % c.mate(ask.thief).get("name", "") if ask.what in ["punish", "cap"] else t


## Кого отпустили последним: его и требуют наказать.
func _thief() -> Dictionary:
	for q: Dictionary in c.cases:
		if q.get("let", false):
			var m := c.mate(q.who)
			if not m.is_empty() and not m.has("held") and not m.has("owes"):
				return m
	return {}


## Дух уронил не игрок, а назначенный им капитан.
func _bad_cap() -> bool:
	if not c.s.mates.any(func(m: Dictionary) -> bool: return m.get("cap", false) and not m.has("held")):
		return false
	var sum := 0.0
	for d: Dictionary in Temper.DEEDS.values():
		for q: Dictionary in c.moods:
			if q.w == d.w:
				sum += Court._left(q)
	return sum < -0.25


## Сколько порций есть на всех.
func _meals() -> int:
	var n := 0
	for id in Squad.EAT:
		n += c.s.reach(id) + (Hold.count(c.s.vessel, id) if c.s.sea and is_instance_valid(c.s.vessel) else 0)
	return n


func _met() -> bool:
	match str(ask.what):
		"punish":
			var m := c.mate(ask.thief)
			# Связали сами - это ещё не наказание: ждут, что скажет старший.
			return m.is_empty() or m.has("owes") or m.has("held") and (m.held.what in ["sit", "cast", "jail"] or m.held.by == "" and m.held.what != "free")
		"feed":
			return _meals() >= c.s.mates.size() * 2
		"cap":
			return not c.mate(ask.thief).get("cap", false)
		"stock":
			return c.share_taken() <= Court.FAIR
		"shore":
			return c.s.ashore or not is_instance_valid(c.s.vessel)
	return ask.get("paid", false)


func _press() -> void:
	if _met():
		calm(Lang.t("сделал, о чём просили"))
		return
	var left := float(ask.due) - G.sky.time
	if left < 0.4 and not ask.get("sure", false) and left > 0.0:
		ask.sure = true
		c.note(_where() + Lang.t("Люди ждут ответа. До вечера не будет - пеняй на себя: %s") % want(), ask.who)
	if left <= 0.0:
		start()


## Раздать по монете-другой: из рюкзака, а не хватит - из общего запаса.
func pay() -> bool:
	var need := PAY * c.s.mates.size()
	var mine := mini(need, G.player.bag.count("coin"))
	if mine + c.s.count("coin") < need:
		return false
	if mine > 0:
		G.player.bag.take("coin", mine)
	c.s.add("coin", mine - need)
	if not ask.is_empty():
		ask.paid = true
	G.snd.ui("coin")
	return true


var gave := -9.0  # когда в последний раз раздавал монеты по своей воле


## Помириться самому, не дожидаясь выборного: по нескольку монет каждому, не чаще раза в сутки. Пусто - взяли.
func treat() -> String:
	if G.sky.time < gave + 1.0:
		return Lang.t("Сегодня уже раздавал. Завтра возьмут снова")
	if not pay():
		return Lang.t("Нужно %d монет: по %d каждому") % [PAY * c.s.mates.size(), PAY]
	gave = G.sky.time
	for q: Dictionary in c.moods:
		if float(q.k) < 0.0:
			q.k = float(q.k) * 0.5
	for m: Dictionary in c.s.mates:
		m.erase("sore")
	c.feel(Lang.t("поделился добром"), 0.25, 4.0)
	c.note(_where() + Lang.t("Люди довольны: %s") % Lang.t("поделился добром"), "", "ok")
	return ""


## Отдать людям еду из рюкзака.
func feed() -> int:
	var n := 0
	for id in Squad.EAT:
		var k := G.player.bag.count(id)
		if k > 0 and _meals() < c.s.mates.size() * 2:
			k = mini(k, c.s.mates.size() * 2 - _meals())
			G.player.bag.take(id, k)
			c.s.add(id, k)
			n += k
	return n


## Отказал выборному: срок теперь короткий.
func refuse() -> void:
	ask.due = minf(float(ask.due), G.sky.time + 0.25)
	ask.sure = true
	c.feel(Lang.t("выборного и слушать не стал"), -0.15, 4.0)
	c.note(Lang.t("%s: ну, смотри. Мы просили по-хорошему") % c.mate(ask.who).get("name", ""), ask.who)


## Больше к игроку не идут: дорогу к нему забывают, иначе в другой раз вспомнят старую.
func _stand_down() -> void:
	reached = false
	for m: Dictionary in c.s.mates:
		var q := c.s.person(m)
		if q and q.brain is Mate:
			(q.brain as Mate).visit = {}


## Улеглось: старое забыто, хотя и не совсем.
func calm(why: String) -> void:
	_stand_down()
	ask = {}
	riot = {}
	low = -1.0
	stage = 0
	c.mercy.clear()
	for q: Dictionary in c.cases:
		q.erase("let")
	for q: Dictionary in c.moods:
		if float(q.k) < 0.0:
			q.k = float(q.k) * 0.35
	for m: Dictionary in c.s.mates:
		m.erase("sore")
		m.stale = minf(float(m.get("stale", 0.0)), 0.3)
	c.feel(why, 0.45, 6.0)
	if not c.s.mates.is_empty():
		c.note(_where() + Lang.t("Люди довольны: %s") % why, "", "ok")


# --- бунт


## Насколько он за игрока: старшие, старые знакомые, прощённые и довольные держатся до конца.
func loyalty(m: Dictionary) -> float:
	var k := 0.25 + float(absi(hash([m.name, m.get("index", 0), "loyal"])) % 100) * 0.004
	k += 1.0 if m.get("cap", false) or m.get("chief", false) else 0.0
	k += minf(0.35, (G.sky.time - float(m.get("since", G.sky.time))) * 0.03) + (0.25 if m.has("honest") else 0.0)
	return k - (0.2 if Exodus.is_sore(m) else 0.0) - 0.3 * float(m.get("stale", 0.0)) - (0.1 if Court.sly(m) else 0.0)


## Срок вышел. Недовольные поднимаются, верные встают рядом с игроком.
func start() -> void:
	var s := c.s
	var k := spirit()
	var thief := _thief()
	var line := 0.50 - k * 0.40
	var bad := s.mates.filter(func(m: Dictionary) -> bool: return not m.has("held") and not is_same(m, thief) and loyalty(m) < line)
	if bad.size() < 2:
		bad = s.mates.filter(func(m: Dictionary) -> bool: return not m.has("held") and not is_same(m, thief) and not m.get("cap", false) and not m.get("chief", false)).slice(0, 2)
	if bad.is_empty():
		ask = {}
		return
	var good := s.mates.filter(func(m: Dictionary) -> bool: return not m in bad and not m.has("held"))
	var lead: Dictionary = c.mate(ask.get("who", "")) if c.mate(ask.get("who", "")) in bad else bad[0]
	c.runs_stop_all()
	if s.sea and is_instance_valid(s.vessel) and not s.ashore and not s.vessel.docked:
		_seize(bad, good, lead)
	else:
		_walk_out(bad, good, lead, thief, k)


## На суше: вора вяжут и спрашивают ещё раз, а потом старшему конец. Верных больше - недовольные уходят ни с чем. Меньше - игрока берут
## под стражу, и отряд дальше живёт без него.
func _walk_out(bad: Array, good: Array, lead: Dictionary, thief: Dictionary, k: float) -> void:
	var s := c.s
	var near := c.at(lead).distance_to(G.player.global_position) < 45.0 and G.player.vehicle == null and G.player.deck == null and not G.player.dead
	if not thief.is_empty() and not ask.get("again", false) and bad.size() > good.size() and k > HATE and c.refuse(thief) == "":
		# Сперва свяжут вора сами и спросят ещё раз.
		ask.again = true
		ask.due = G.sky.time + 0.5
		c.note(_where() + Lang.t("%s и ещё %d сами вяжут вора: %s. Не накажешь - будет бунт") % [lead.name, bad.size() - 1, thief.name], Court.key(lead))
		for q: Dictionary in c.cases:
			if q.who == Court.key(thief) and q.get("let", false):
				q.shut = false  # отпущенное дело открывают снова
		c.arrest(thief, lead.name)
		thief.held.seen = true
		return
	var won_ := good.size() >= bad.size()
	var took := {}
	if not won_:
		var part := float(bad.size()) / maxi(1, s.mates.size())
		for id: String in s.store.keys():
			var n := int(ceilf(s.count(id) * part))
			if n > 0:
				took[id] = n
				s.add(id, -n)
	var names := ", ".join(bad.slice(0, 3).map(func(m: Dictionary) -> String: return m.name)) + (Lang.t(" и ещё %d") % (bad.size() - 3) if bad.size() > 3 else "")
	G.snd.ui("ui_no")
	if won_:
		c.note(_where() + Lang.t("Бунт! %s уходят, но припасов им не отдали: верные встали рядом с тобой") % names)
	elif near:
		c.note(_where() + Lang.t("Бунт! Старший теперь %s. Тебя берут под стражу") % lead.name)
	else:
		c.note(_where() + Lang.t("Бунт! %s забрали свою долю и ушли: %s") % [names, Court.list_of(took) if took.size() < 5 else Lang.t("часть всего запаса")])
	var met := s.known.keys()
	if near and not won_:
		var band := _own_camp(bad, lead, took, met)
		calm(Lang.t("недовольные ушли"))
		_capture(band.squad, 2)
		return
	for m: Dictionary in bad:
		m.at = G.arr(c.at(m))
	G.folk.exodus.depart(bad, c.at(lead), "riot", met).t = 0.0
	for m: Dictionary in bad:
		s.mates.erase(m)
	calm(Lang.t("недовольные ушли"))


## Взбунтовавшиеся ставят свой лагерь тут же: теперь это чужой отряд со своим старшим.
func _own_camp(bad: Array, lead: Dictionary, took: Dictionary, met: Array) -> Gang.Band:
	var s := c.s
	var b := Gang.Band.new()
	b.id = "%x" % (randi() & 0xffffff)
	b.kind = "wander"
	b.v = str(lead.village)
	b.seen = true
	b.at = s.camp.at if not s.camp.is_empty() else c.at(lead)
	b.move = G.sky.time + 99.0  # пока держат игрока, с места не снимаются
	var q := Squad.new()
	q.host = b
	q.store = took
	for id in met:
		q.known[id] = true
	b.squad = q
	var men := [lead] + bad.filter(func(m: Dictionary) -> bool: return not is_same(m, lead))
	for m: Dictionary in men:
		var p := s.person(m)
		m.at = G.arr(c.at(m))
		s.mates.erase(m)
		m.erase("chief")
		m.erase("beaten")
		m.job = "own"
		m.post = G.arr(b.at)
		q.mates.append(m)
		if p:
			s._free(p)
			(p.brain as Mate).s = q
	if not s.camp.is_empty():
		q.camp = s.camp  # лагерь теперь их, игрок в нём не хозяин
		s.camp = {}
	q.depot = s.depot if s.depot != Vector3.INF else b.at
	q.court.outlaw = G.sky.time + 0.3
	G.folk.gang.list.append(b)
	return b


## Игрока берут под стражу его же бывшие люди, дальше порядки общие для любой команды: см. Brig.
func _capture(squad: Squad, days: int, why := "mutiny", lost := 0) -> void:
	if not Brig.take_player(squad, why, "sit", days, squad.court.mutiny._verdict):
		_verdict("beaten")
		return
	_fine(squad, why, lost)
	Debt.hold(true)  # пока сидит, срок уплаты стоит


## Кроме губы - возместить: чего не вернул и сверху, а за жильё - лесом. lost - цена того, чего в мешке уже не нашли.
static func _fine(squad: Squad, why: String, lost: int) -> void:
	if not why in ["steal", "break", "fight"] or squad.mates.is_empty():
		return
	var who := {"crew": squad.host.id if squad.host else "own", "name": squad.mates[0].name}
	var had := G.player.bag.count("coin")
	var goods := {}
	if why == "break":
		goods = {"log": 6} if squad.host else {"plank": 12}
	if not G.folk.debts.taken.is_valid():
		G.folk.debts.taken = Mutiny.brought
	Debt.fine(who, {"steal": 10 + lost, "fight": 15}.get(why, 6), goods, 5.0, why)
	squad.add("coin", had - G.player.bag.count("coin"))


## Игрок принёс отряду в счёт долга: в общий запас.
static func brought(who: Dictionary, goods: Dictionary) -> void:
	for b: Gang.Band in G.folk.gang.list:
		if b.id == who.get("crew", ""):
			for id: String in goods:
				b.squad.add(id, int(goods[id]))


## Отряда или команды под этим именем больше нет: долг ждут на новом месте.
static func _owed_to(crew: String, who: Dictionary) -> void:
	for d: Dictionary in G.folk.debts.list:
		if d.who.get("crew", "") == crew:
			d.who = who


## Чем кончилась стража: free - отсидел и теперь здесь рядовой, остальное - ушёл, высадили или сдали страже.
func _verdict(how: String) -> void:
	var s := c.s
	if how != "jail":  # в остроге срок держит уже острог
		Debt.hold(false)
	if s.host:
		var b := s.host as Gang.Band
		b.me = how == "free"  # остался с ними простым человеком: см. Culprit
		c.outlaw = G.sky.time + 0.3
		return
	if riot.is_empty():
		return
	riot.step = "sail"
	riot.t = 0.0
	riot.done = true
	if how == "free" and G.player.deck == s.vessel:
		_part_ways(true)


## Отряд, который взбунтовался и держит свой лагерь: игрок отсидел и ушёл - снимаются и живут сами, как распущенный лагерь.
static func camp(c: Court) -> void:
	var s := c.s
	var b := s.host as Gang.Band
	if b == null or s.mates.is_empty():
		return
	if G.folk.culprit.at == b.id and not G.folk.culprit.done.is_valid():
		Brig.resume(s, c.mutiny._verdict)  # после загрузки
	if Brig.holds(s) or b.me or G.sky.time < c.outlaw:
		return
	var men := s.mates.duplicate()
	var at := c.at(men[0])
	for m: Dictionary in men:
		m.at = G.arr(c.at(m))
	G.folk.exodus.depart(men, at, "riot", s.known.keys()).t = 0.0
	s.mates.clear()
	c.outlaw = 0.0
	_owed_to(b.id, {"village": men[0].village})
	G.say(Lang.t("Бывшие твои снялись с лагеря и уходят жить своей жизнью"))
	b.close()
	G.folk.gang.list.erase(b)


## На судне: капитана или игрока под замок, якорь поднять - и прочь.
func _seize(bad: Array, good: Array, lead: Dictionary) -> void:
	var s := c.s
	var cap := {}
	for m: Dictionary in good:
		if m.get("cap", false):
			cap = m
	var here: bool = G.player.deck == s.vessel or G.player.vehicle == s.vessel
	riot = {"kind": "sea", "lead": Court.key(lead), "bad": bad.map(func(m: Dictionary) -> String: return Court.key(m)), "good": good.map(func(m: Dictionary) -> String: return Court.key(m)), "step": "face" if here else "sail", "t": 0.0, "cap": Court.key(cap) if not cap.is_empty() else "", "ask": ask.get("what", "share"), "thief": ask.get("thief", "")}
	ask = {}
	reached = false
	stage = 4
	lead.cap = cap.is_empty() and not here
	if not lead.cap:
		lead.erase("cap")
	if not cap.is_empty():
		cap.held = {"how": c.how(cap), "step": "seize", "since": G.sky.time, "until": 0.0, "what": "", "days": 0, "just": false, "riot": true, "k": "idle", "no": 0, "by": lead.name, "saw": "", "found": "", "when": G.sky.time}
		c.convoy.start(cap)
	c.note(_where() + (Lang.t("Бунт на судне! %s и ещё %d идут к тебе. Договаривайся, дерись или прыгай за борт") if here else Lang.t("Бунт на судне! %s и ещё %d заперли капитана и уводят судно. Догони и поднимись на борт")) % [lead.name, bad.size() - 1], Court.key(lead))
	G.snd.ui("ui_no")
	if not here:
		_away()


# --- обобрал своих


## Кто сейчас рядом с игроком и может его остановить.
func _by_me() -> Array:
	var p := G.player.global_position
	return c.s.mates.filter(func(m: Dictionary) -> bool: return not m.has("held") and not m.get("out", false) and c.s.person(m) != null and c.at(m).distance_to(p) < 45.0)


func _can() -> bool:
	return snap.is_empty() and riot.is_empty() and not G.player.dead and not Brig.holds() and _by_me().size() > 1


## Обобрал или оставил без крыши: тут не ворчат и не ждут выборного, а сразу подходят. Полминуты вернуть или дать лес на новое. now - это
## уже не первый раз: ответа не ждут, сразу под стражу.
func surround(why: String, now := false, say := "") -> void:
	if not _can():
		return
	var list := _by_me()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Temper.trust(a) > Temper.trust(b))
	var m: Dictionary = list[0]
	ask = {}
	stage = 3
	snap = {"left": 9.0 if now else 35.0, "who": Court.key(m), "said": now, "why": why, "now": now, "t": G.sky.time}
	var text: String = Lang.t("%s: опять? Один раз простили. Хватит, руки давай") if now else Lang.t("%s: стой. Это на всех было. Клади обратно, живо") if why == "steal" else Lang.t("%s: стой. Ты нас без крыши оставил. Клади в запас лес на новую: шесть брёвен или две дюжины досок")
	c.note((say if say != "" else text) % m.name, Court.key(m))
	G.snd.ui("ui_no")


func _count(dt: float) -> void:
	if snap.now:
		pass
	elif snap.why == "break":
		if _timber() >= 24.0:
			snap = {}
			_stand_down()
			stage = 1
			c.feel(Lang.t("дал лес на новое жильё"), 0.25, 5.0)
			G.say(Lang.t("Лес взяли. Но больше так не делай"))
			return
	elif not c.stripped():
		snap = {}
		_stand_down()
		stage = 1
		c.feel(Lang.t("обобрал своих, но вернул"), -0.25, 4.0)
		G.say(Lang.t("Положил обратно - разошлись. Но запомнили"))
		return
	snap.left = float(snap.left) - dt
	if float(snap.left) < 14.0 and not snap.said:
		snap.said = true
		G.say((Lang.t("%s: последний раз говорю: верни в запас") if snap.why == "steal" else Lang.t("%s: последний раз говорю: клади лес в запас")) % c.mate(snap.who).get("name", ""), "bad")
	if float(snap.left) > 0.0:
		return
	_depose()


## Сколько леса он положил в запас с тех пор, как потребовали, в досках.
func _timber() -> float:
	var n := 0.0
	for q: Dictionary in c.purse:
		if float(q.t) >= float(snap.t) and int(q.get("n", 0)) < 0:
			n -= int(q.n) * float({"log": 4.0, "log_birch": 4.0, "log_clean": 4.0, "beam": 4.0, "plank": 1.0, "plank_dark": 1.0}.get(q.id, 0.0))
	return n


## Не вернул: унесённое отбирают, старшим выбирают другого, и он судит. На сторону игрока встают, только если дух был высок.
func _depose() -> void:
	var s := c.s
	var lead := c.mate(snap.who)
	var why: String = snap.why
	snap = {}
	c.slips.clear()
	if lead.is_empty():
		return
	var proud := Regard.spirit(s) - c.air() > 0.9 and c.air() > -0.1
	var bad := s.mates.filter(func(m: Dictionary) -> bool: return not m.has("held") and not (proud and loyalty(m) > 0.75 and not is_same(m, lead)))
	var good := s.mates.filter(func(m: Dictionary) -> bool: return not m in bad)
	var got := c.carried()
	c.purse.clear()
	var lost := 0.0
	for id: String in got:
		var n := mini(int(got[id]), G.player.bag.count(id))
		lost += float(Folk.price(id)) * (int(got[id]) - n)
		if n > 0 and G.player.bag.take(id, n):
			s.add(id, n)
	c.runs_stop_all()
	if s.sea and is_instance_valid(s.vessel) and G.player.deck == s.vessel:
		_seize(bad, good, lead)
		c.note(Lang.t("Довёл команду - больше ты не старший. Капитан теперь %s") % lead.name)
		give_up(why, 3, roundi(lost))
		return
	c.note(Lang.t("Довёл отряд - больше ты не старший. Теперь это %s, он и рассудит") % lead.name)
	var took := s.store.duplicate()
	s.store = {}
	var band := _own_camp(bad, lead, took, s.known.keys())
	calm(Lang.t("старший теперь другой"))
	_capture(band.squad, 2, why, roundi(lost))


## Уводят в открытое море, подальше от игрока.
func _away() -> void:
	var v := c.s.vessel
	var off := (v.global_position - G.player.global_position) * Vector3(1, 0, 1)
	var best := off.normalized() if off.length() > 1.0 else -v.global_basis.z
	var bs := -1e9
	for i in 16:
		var d := Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0))
		var deep := 0
		for r: float in [30.0, 70.0, 120.0, 180.0]:
			var p := v.global_position + d * r
			deep += int(G.world.water_level(p.x, p.z) > -900.0 and G.world.height(p.x, p.z) < -3.0)
		var k := deep * 1.0 + d.dot(off.normalized()) * 1.5
		if k > bs:
			bs = k
			best = d
	c.s.course = atan2(-best.x, -best.z)
	c.s.go = true
	c.s.canvas = 0.6
	v.moored = false


## Ушли: судно теперь их, у него свой капитан, и живёт оно как всякое чужое. Верных и прежнего капитана высадили на берег.
func _part_ways(stay := false) -> void:
	var s := c.s
	var v := s.vessel
	var lead := c.mate(riot.lead)
	_fallen(lead)
	var home: Dictionary = G.folk.villages.get(lead.get("village", ""), {})
	var land := Exodus.shore_near(v.global_position, 900.0)
	if land == Vector3.INF:
		land = Exodus.shore_near(v.global_position, 3000.0)
	var left := s.mates.filter(func(m: Dictionary) -> bool: return not rebel(m))
	for m: Dictionary in left:
		c.convoy.stop(m)
		m.erase("held")
		m.erase("cap")
		m.erase("watch")
		m.role = ""
		if str(m.get("trade", "")) == "":
			m.trade = "hunt"
	if not left.is_empty():
		G.folk.exodus.put_ashore(s, left, land if land != Vector3.INF else G.player.global_position)
		G.folk.squad.court.note(Lang.t("Верных тебе высадили на берег, ждут там: %s") % ", ".join(left.map(func(m: Dictionary) -> String: return m.name)), Court.key(left[0]))
	c.note(Lang.t("Судно «%s» теперь у них, капитан - %s, а ты простой матрос") % [G.folk.fleet.title(s), lead.get("name", "?")] if stay else Lang.t("Судно «%s» теперь у бунтовщиков, капитан - %s. Вернуть его можно только силой") % [G.folk.fleet.title(s), lead.get("name", "?")])
	for id: String in s.known.keys() + s.mates.map(func(m: Dictionary) -> String: return m.village):
		var w: Dictionary = G.folk.villages.get(id, {})
		if not w.is_empty() and G.flat(w.p).distance_to(G.flat(v.global_position)) < 900.0:
			Exodus.bitter(w, "riot")
			break
	if not home.is_empty():
		G.folk.gossip._note(home, "riot", 30, false)
	sail_home(s, lead, stay)
	riot = {}
	stage = 0


## Команда уводит судно насовсем: дальше ходит, как ходят суда деревень. stay - игрок остался на нём матросом.
static func sail_home(s: Squad, lead: Dictionary, stay: bool) -> void:
	var v := s.vessel
	var home: Dictionary = G.folk.villages.get(lead.get("village", ""), {})
	var who := s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Person) -> bool: return q != null)
	s.court.runs_clear()
	s.mates.clear()
	s.rest.clear()
	s.vessel = null
	s._vessel_at = Vector3.INF
	s.go = false
	v.folk = str(lead.get("village", "wild"))
	v.moored = true
	# Дальше ходит, как ходят суда деревень: порт приписки - родная деревня капитана, а нет у неё берега - ближайшая с берегом.
	var ports := G.folk.around(v.global_position, 6, true).filter(func(w: Dictionary) -> bool: return not w.has("empty") and G.folk._shore(w))
	if not home.is_empty() and G.folk._shore(home):
		ports.erase(home)
		ports.push_front(home)
	for i in range(1, ports.size()):
		if G.folk.harbor.set_out(ports[0], ports[i], v):
			v.folk = ports[0].id
			G.folk.harbor.trips[-1].hired = stay  # отсидел и остался матросом
			G.folk.harbor.take_on(G.folk.harbor.trips[-1], v, who)
			who = []
			_owed_to("own", {"crew": str(int(G.folk.harbor.trips[-1].id)), "name": lead.get("name", "")})
			break
	for q: Person in who:
		q._drop_steps()
		Boarding.retire(q, v)
	_owed_to("own", {"village": v.folk})  # в рейс не вышли: спросят в деревне капитана


## Довёл до бунта в походе - потерял и деревню, которой правил. Узел главы деревни ведёт другой файл, его может и не быть.
static func _fallen(lead: Dictionary) -> void:
	var e: Variant = G.folk.get("elder")
	if e is Object and (e as Object).has_method("fallen"):
		(e as Object).call("fallen", G.folk.villages.get(lead.get("village", ""), {}), "mutiny")


func rebel(m: Dictionary) -> bool:
	return not riot.is_empty() and Court.key(m) in (riot.bad as Array)


func rebels() -> Array:
	return c.s.mates.filter(func(m: Dictionary) -> bool: return rebel(m) and not m.has("beaten"))


func _riot(dt: float) -> void:
	var s := c.s
	riot.t = float(riot.t) + dt
	if not is_instance_valid(s.vessel) or rebels().is_empty():
		won()
		return
	var here: bool = G.player.deck == s.vessel or G.player.vehicle == s.vessel
	match str(riot.step):
		"sail":
			var far := s.vessel.global_position.distance_to(G.player.global_position)
			# Догнать дают время: семь минут, пока судно из виду, и пятнадцать самое большее.
			if not here and (float(riot.t) > 900.0 or far > 230.0 and float(riot.t) > 420.0 or riot.get("done", false) and far > 60.0 and float(riot.t) > 20.0):
				_part_ways()
			elif here and not riot.get("done", false):
				riot.step = "face"
				riot.t = 0.0
				c.note(Lang.t("Бунтовщики окружили тебя: %s за старшего") % c.mate(riot.lead).get("name", ""))
		"face":
			if not here:
				riot.step = "sail"
				_away()
			elif float(riot.t) > 4.0 and (reached or float(riot.t) > 40.0) and not riot.get("asked", false) and G.hud.screen == null:
				riot.asked = true
				G.hud.open("court", {"s": s, "riot": true})
			elif float(riot.t) > 75.0:
				give_up()
		"fight":
			if not here:
				riot.step = "sail"
				_away()
			elif rebels().size() * 2 <= (riot.bad as Array).size():
				won()
		"locked":
			if G.folk.culprit.at == "own" and not G.folk.culprit.done.is_valid():
				Brig.resume(s, _verdict)  # после загрузки
			if not Brig.holds(s):
				_verdict("gone")


## Сдался или одолели: игрок под арестом у новой команды. Капитан у них свой, он и назначает наказание.
func give_up(why := "mutiny", days := 2, lost := 0) -> void:
	_stand_down()
	riot.step = "locked"
	riot.t = 0.0
	var lead := c.mate(riot.lead)
	lead.cap = true
	c.s.mates.erase(lead)
	c.s.mates.push_front(lead)  # старший в списке первый: от его имени и говорят
	c.note(Lang.t("%s теперь капитан: в трюм его!") % lead.get("name", ""))
	_away()
	_capture(c.s, days, why, lost)


## Одолели или уговорили: зачинщик под замком, остальные присмирели.
func won() -> void:
	var s := c.s
	var lead := c.mate(riot.get("lead", ""))
	var cap := c.mate(riot.get("cap", ""))
	if not cap.is_empty() and cap.has("held") and cap.held.get("riot", false):
		cap.held.what = "free"
		cap.held.just = true
		c.convoy.judged(cap)
	for m: Dictionary in s.mates:
		m.erase("beaten")
	s.go = false
	calm(Lang.t("бунт кончился"))
	if not lead.is_empty() and not lead.has("held"):
		c.cases.push_front({"no": c._next, "k": "riot", "t": G.sky.time, "who": Court.key(lead), "got": {}, "by": Lang.t("все"), "sus": [], "tell": 0.0, "told": true, "shut": false})
		c._next += 1
		c.arrest(lead, "")
	c.note(_where() + Lang.t("Бунт кончился. Зачинщика взяли под стражу, остальные снова слушают тебя"), "", "ok")


## Выполнить требование прямо на палубе. Пусто - согласились.
func settle(what: String) -> String:
	match what:
		"share":
			if not pay():
				return Lang.t("Нужно %d монет: по %d каждому") % [PAY * c.s.mates.size(), PAY]
		"feed":
			feed()
			if _meals() < c.s.mates.size() * 2:
				return Lang.t("Еды мало: нужно %d порций") % (c.s.mates.size() * 2)
		"punish":
			var m := c.mate(riot.get("thief", ""))
			if m.is_empty():
				return Lang.t("Вора здесь уже нет")
			for q: Dictionary in c.cases:
				if q.who == riot.thief:
					q.shut = false
			riot.bad = []
			won()
			c.arrest(m)
			return ""
	riot.lead = ""  # договорились - зачинщика не трогают
	won()
	return ""


func fight() -> void:
	riot.step = "fight"
	riot.t = 0.0
	G.say(Lang.t("%s: бей его!") % c.mate(riot.lead).get("name", ""), "bad")


## Игрок ударил своего. true - это бунтовщик, и счёты другие: кто получил своё, тот сдаётся.
func struck(q: Person, m: Dictionary) -> bool:
	if not rebel(m) or riot.kind != "sea":
		return false
	if riot.step == "face":
		fight()
	if q.hp <= YIELD and not m.has("beaten"):
		q.hp = YIELD
		m.beaten = true
		G.say(Lang.t("%s: всё, всё, сдаюсь") % m.name, "ok")
	return true


# --- люди


## На палубе бунтовщики держатся вокруг игрока, а в драке бьют; верные бьют их. true - занят этим.
func ship(b: Mate, q: Person, dt: float) -> bool:
	if riot.is_empty() or b.m.has("held"):
		if snap.is_empty() or b.m.has("held") or G.player.deck != b.ship or b.m.role == "helm" and c.s.go:
			return false
		# Обобрал или сломал жильё: подходят все, хоть бы он и заперся в каюте.
		if Knock.enter(b, q, dt, maxi(0, c.s.mates.find(b.m))):
			q.state = "idle"
		return true
	var m := b.m
	if m.has("beaten"):
		q.state = "sit"
		b.stride = 0.0
		return true
	if not riot.step in ["face", "fight"] or m.role == "helm" and c.s.go and riot.step == "face":
		return false
	var v := b.ship
	var p := v.global_transform.affine_inverse() * G.player.global_position
	# Игрок в каюте или на другой палубе: идут к нему туда, по одному в дверь.
	var foe := rebel(m)
	if not Knock.enter(b, q, dt, maxi(0, (rebels() if foe else c.s.mates).find(m))):
		return true
	reached = reached or foe
	var list := rebels() if foe else c.s.mates.filter(func(o: Dictionary) -> bool: return not rebel(o) and not o.has("held"))
	b.stride = 0.0
	b.post.yaw = lerp_angle(float(b.post.yaw), atan2(b.post.at.x - p.x, b.post.at.z - p.z), 1.0 - exp(-dt * 8.0))
	q.state = "idle"
	if riot.step == "fight":
		q.state = "work"
		b.task = "stab"
		var now := Time.get_ticks_msec() * 0.001
		if foe and now > _hit and q.global_position.distance_to(G.player.global_position) < 1.8:
			_hit = now + maxf(0.7, 2.4 / maxi(1, list.size()))
			q._work = 0.0
			G.snd.any("thud", 1, q.global_position, -4.0)
			G.player.hurt(minf(4.0, maxf(0.0, G.player.health - 18.0)), Lang.t("побили бунтовщики"))
			if G.player.health <= 20.0:
				G.say(Lang.t("%s: хватит с него") % m.name, "bad")
				give_up()
		elif not foe and G.rng.randf() < dt * 0.25:
			var o: Array = rebels()
			var t: Dictionary = o[G.rng.randi() % o.size()] if not o.is_empty() else {}
			if not t.is_empty() and c.s.person(t):
				c.s.person(t).hp = maxf(YIELD, c.s.person(t).hp - 14.0)
				struck(c.s.person(t), t)
	return true


## Выборный идёт к игроку и говорит за всех. Обобрал своих - подходят все и встают кругом.
func land(b: Mate, q: Person) -> Array:
	if not snap.is_empty() and not b.m.has("held") and q.global_position.distance_to(G.player.global_position) < 45.0:
		var i := c.s.mates.find(b.m)
		var a := i * TAU / maxi(1, c.s.mates.size())
		return Convoy._stand(q, G.player.global_position + Vector3(sin(a), 0, cos(a)) * 2.1, G.player.global_position)
	if ask.is_empty() or ask.said or Court.key(b.m) != ask.who or not _ready(q):
		return []
	var v := Brain.to(q, G.player.global_position)
	if v.length() < 2.3:
		ask.erase("late")
	elif v.length() < 6.0:
		ask.get_or_add("late", Time.get_ticks_msec())
	# Стоит в двух шагах и не может обойти костёр или людей - скажет оттуда.
	if v.length() > 2.3 and Time.get_ticks_msec() - int(ask.get("late", Time.get_ticks_msec())) < 5000:
		q.state = "walk"
		return [v.normalized(), 2.2 if v.length() > 6.0 else 1.5]
	_speak(q)
	return [Vector3.ZERO, 0.0]


func deck(b: Mate, q: Person, dt: float) -> bool:
	if ask.is_empty() or ask.said or Court.key(b.m) != ask.who or not _ready(q) or G.player.deck != b.ship:
		return false
	var p := b.ship.global_transform.affine_inverse() * G.player.global_position
	if absf(p.y - (b.post.at as Vector3).y) > 0.9:
		var l := Berth.level_at(b.ship, p.y + 0.2)
		p.y = float(l.get("y", p.y)) + 0.02
	var d := ((b.post.at as Vector3) - p) * Vector3(1, 0, 1)
	var to := p + (d.normalized() if d.length() > 0.1 else Vector3.BACK) * 1.5
	if q.global_position.distance_to(G.player.global_position) > 2.6 and not b._walk(q, {"at": to, "yaw": atan2(to.x - p.x, to.z - p.z)}, dt):
		return true
	_speak(q)
	b._goal = {"at": Vector3.INF, "yaw": 0.0}
	return true


func _ready(q: Person) -> bool:
	return q.global_position.distance_to(G.player.global_position) < 50.0 and G.player.vehicle == null and G.player.rest == "" and not G.player.dead and G.hud.screen == null


func _speak(q: Person) -> void:
	ask.said = true
	q.state = "idle"
	G.snd.say(q, "talk")
	G.say(Lang.t("%s: я за всех. %s") % [q.pname, Lang.up(want())], "bad")
	G.hud.open("court", {"s": c.s, "demand": true})


# --- сохранение


func save() -> Dictionary:
	return {"stage": stage, "low": low, "ask": ask.duplicate(true), "riot": riot.duplicate(true), "gave": gave}


func restore(d: Dictionary) -> void:
	stage = int(d.get("stage", 0))
	low = float(d.get("low", -1.0))
	ask = d.get("ask", {})
	riot = d.get("riot", {})
	gave = float(d.get("gave", -9.0))
	if riot.get("step", "") in ["fight", "face"]:
		riot.step = "sail"
		riot.asked = false
