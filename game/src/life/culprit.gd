class_name Culprit
extends RefCounted
## Провинился сам игрок - в чужом отряде или в команде судна. Взял из общего, полез в драку, проспал вахту, ломал судно: кто видел,
## тот скажет старшему, а пропажу заметят и без свидетелей. Старший подходит, говорит, в чём дело, и решает: выговор и вычет из
## доли, губа, высадка, острог. Водят и стерегут те же люди и по тем же правилам, что и у своего отряда игрока (см. Convoy), только
## игрока не тащат: он идёт сам, а не идёт - окрикнут, потом ударят.

const EYES := 13.0  # с такого расстояния видно, что делают руки
const HEAR := 9.0
const STEP := 0.25
const WAIT := 26.0  # столько старший ждёт ответа, секунд
const PATIENCE: Array[float] = [9.0, 8.0, 7.0]  # до окрика, до второго, до удара
const HIT := 7.0
const FORGIVE := 6.0  # суток помнят проступок
const FAR := 120.0  # дальше этого от лагеря или судна не ищут

## Насколько тяжёл проступок: 1 - выговор и вычет, 2 и больше - губа, с 5 - высадка. petty - за мелочь и впервые, all - обобрал
## до нитки: взял всё съестное или всё важное, ruin - разрушил шалаш, избушку, снёс мачту.
const WEIGHT: Dictionary = {"debt": 2, "past": 3, "mutiny": 3, "incite": 3, "steal": 2, "petty": 1, "all": 4, "fight": 2, "fleet": 3, "break": 1, "bunk": 2, "ruin": 4, "sleep": 1, "idle": 1, "grave": 5}
const PETTY := 12  # монет: дороже - уже не мелочь
const SOON := 3.0  # суток: второй раз так скоро - губа, хоть бы и за мелочь
const DEAR: Array[String] = ["coin", "gunpowder", "rope", "medicine", "bandage", "sailcloth", "arrow"]

var me: Dictionary = {}  # запись арестанта для Convoy: {name, me, fed, held}; пусто - на воле
var at := ""  # чья это губа: ключ отряда или рейса
var book: Dictionary = {}  # ключ -> [когда провинился, ...]
var cases: Array = []  # ещё не разобранное: {at, k, got, t, tell, saw}
var talk: Dictionary = {}  # разбор: {case, stage, t, near}
var fed: Dictionary = {}  # ключ -> какую пайку уже получил, см. Ration
var watch: Dictionary = {}  # вахта: {at, from, to, t}
var beaten := 0  # сколько раз ударили за эту дорогу
var firm: Company = null  # команда судна под видом отряда
var penance := Penance.new(self)  # миска и работы
var low := Underdog.new(self)  # жизнь рядовым
var plot := Intrigue.new(self)  # против плохого старшего
var pal: Cellmate = null  # кого заперли вместе с ним
var jailer: Squad = null  # свои бывшие люди: у них нет ни отряда Gang, ни рейса. После загрузки ставит тот, кто их ведёт
var done := Callable()  # чем кончилось: free, part, jail, gone, beaten
var _t := 0.0
var _nag := 0
var _still := 0.0
var _was := -1.0  # который был час: проспал вахту - время прыгнуло
var _blows: Array = []  # когда бил своих
var _mark: Node3D = null
var _step := ""
var _bolt := 0.0  # насколько отодвинут засов или распутан узел
var _held_at := Vector3.INF
var _next_watch := 0.0


# --- где служит


## Чужой отряд или команда, в которой сейчас игрок: {at, s, v, name, band | trip}. Пусто - ни у кого.
func crew() -> Dictionary:
	for b in G.folk.gang.list:
		if b.me and not b.squad.mates.is_empty():
			return {"at": b.id, "s": b.squad, "v": b.home(), "name": b.lead().name, "band": b, "strict": b.strict()}
	var t := _trip()
	if t.is_empty():
		return {}
	var s: Vehicle = t.ship
	return {"at": key(t), "s": firm.squad if firm and is_same(firm.trip, t) else null, "v": G.folk.villages[t.from], "name": Lang.t("Капитан"), "trip": t, "strict": 1.0 if s._len < 9.0 else 1.5 if s._len < 16.0 else 2.2}


static func key(t: Dictionary) -> String:
	return str(int(t.id))


## Рейс, в котором игрок нанят или едет попутчиком, пока он у этого судна.
func _trip() -> Dictionary:
	for t: Dictionary in G.folk.harbor.trips:
		if (t.get("hired", false) or t.get("lift", false)) and is_instance_valid(t.ship) and not (t.ship as Vehicle).lost and not t.get("foe", false):
			var s: Vehicle = t.ship
			if G.player.deck == s or s.global_position.distance_to(G.player.global_position) < FAR:
				return t
	return {}


## Люди, которые могут увидеть: на судне - команда, на суше - отряд.
func _men(c: Dictionary) -> Array:
	if c.has("trip"):
		return (G.folk.harbor._men.get(c.trip.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead)
	return ((c.s as Squad).mates.map(func(m: Dictionary) -> Person: return (c.s as Squad).person(m))).filter(func(q: Variant) -> bool: return q != null)


## Кто из них видит игрока. Спящий не видит, спиной и сквозь палубу - тоже, в темноте - только вблизи или у огня.
func witness(men: Array, far := EYES) -> Person:
	var p := G.player
	var dark := G.sky.is_night() and G.fires.near_lit(p.global_position, 6.0) == null
	var best: Person = null
	for q: Person in men:
		if q.state == "sleep" or q.has_meta("nods") or q._lying:
			continue
		var d := (p.global_position - q.global_position)
		if d.length() > (far * 0.45 if dark else far) or absf(d.y) > 4.0:
			continue
		var f := Vector3(-sin(q._yaw), 0, -cos(q._yaw))
		if G.flat(d).length() > 2.2 and f.dot((d * Vector3(1, 0, 1)).normalized()) < 0.05:
			continue
		if not G.ray(q.global_position + Vector3(0, 1.5, 0), p.eye(), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty():
			continue
		if best == null or d.length() < best.global_position.distance_to(p.global_position):
			best = q
	return best


## Держат ли сейчас игрока в этом отряде: вожак не раздаёт дел, и лагерь с места не снимают.
func mine(s: Squad) -> bool:
	return not me.is_empty() and squad() == s or not talk.is_empty() and not talk.crew.is_empty() and is_same(talk.crew.get("s"), s)


## Чей это конвой. null - на воле или те люди пропали.
func squad() -> Squad:
	if at == "":
		return null
	if at == "own":
		return jailer
	if firm and key(firm.trip) == at:
		return firm.squad
	for b in G.folk.gang.list:
		if b.id == at:
			return b.squad
	return null


# --- взять под стражу со стороны


## Любая команда берёт игрока под стражу: чужой отряд, чужое судно или бывшие свои после бунта. why - за что (steal, fight, sleep,
## idle, break, mutiny), what и days - приговор, пусто - по тяжести. fn получит, чем кончилось. Дальше губа, работы, высадка, острог
## и побег идут сами, пока кто-то раз в секунду зовёт s.tick. true - взяли.
func take_player(s: Squad, why: String, what := "", days := 0, fn := Callable()) -> bool:
	if s == null or s.mates.is_empty() or not me.is_empty() or G.player.dead or not G.folk.jail.on.is_empty():
		return false
	var c := {}
	for b in G.folk.gang.list:
		if b.squad == s:
			c = {"at": b.id, "s": s, "v": b.home(), "name": b.lead().name, "band": b, "strict": b.strict()}
	if firm and firm.squad == s:
		c = crew()
	if c.is_empty():
		jailer = s
		c = {"at": "own", "s": s, "v": G.folk.villages.get(s.mates[0].get("village", ""), {}), "name": s.mates[0].name, "strict": 1.5}
	talk = {}
	cases.clear()
	done = fn
	(book.get_or_add(c.at, []) as Array).append(G.sky.time)
	_arrest(c, {"at": c.at, "k": why, "saw": "", "got": {}}, what if what != "" else "sit", days if days > 0 else clampi(int(WEIGHT.get(why, 3)), 1, 3))
	return true


# --- проступки


## Взял из общего запаса. member - отряд, где он свой; чужой, пойманный за руку, просто вор.
func took(s: Squad, id: String, n: int) -> void:
	if n <= 0 or not s.host is Gang.Band:
		return
	var b := s.host as Gang.Band
	var c := crew()
	if not b.me:
		var q := witness(s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(o: Variant) -> bool: return o != null))
		if q and not b.home().is_empty():
			G.snd.say(q, "no")
			G.say(Lang.t("%s: эй, это не твоё! Вор!") % q.pname, "bad")
			_rumour(b.home(), "steal", 5)
		return
	Ration.took(b.id, id, n)
	if c.get("at", "") == b.id:
		_steal(c, id, n, _bare(id, n, s.count(id), func() -> bool: return not Squad.EAT.any(func(e: String) -> bool: return s.count(e) > 0)))


## Обобрал ли: еды в запасе больше нет совсем или вынес всё важное.
static func _bare(id: String, n: int, left: int, hungry: Callable) -> bool:
	return id in Squad.EAT and hungry.call() or id in DEAR and left <= 0 and n > 2


## Взял из груза на судне.
func pilfer(t: Dictionary, id: String, n: int) -> void:
	n = mini(n, int((t.load as Dictionary).get(id, 0)))
	if n <= 0:
		return
	t.load[id] = int(t.load[id]) - n
	if int(t.load[id]) <= 0:
		(t.load as Dictionary).erase(id)
	G.folk.harbor._cargo(t.ship, t.load)
	G.player.bag.gain({"id": id, "n": n})
	var c := crew()
	if not c.is_empty():
		_steal(c, id, n, (t.load as Dictionary).is_empty())


func _steal(c: Dictionary, id: String, n: int, bare := false) -> void:
	var q := witness(_men(c))
	var o := _open(c.at, "steal")
	if o.is_empty():
		o = _case(c.at, "steal", "", G.rng.randf_range(0.03, 0.09))
	o.got[id] = int(o.got.get(id, 0)) + n
	if bare:
		o.all = true
	if q and o.saw == "":
		_caught(o, q)


## Положил обратно, пока не хватились, - и дела нет.
func gave(s: Squad, id: String, n: int) -> void:
	if not s.host is Gang.Band:
		return
	var b := s.host as Gang.Band
	_return(b.id, id, n)
	if Ration.gave(b.id, id, n) and b.me:
		b.trust += 1
		G.say(Lang.t("%s: для всех принёс? Это по-нашему") % b.lead().name, "ok")


func _return(who: String, id: String, n: int) -> void:
	var o := _open(who, "steal")
	if o.is_empty() or not (o.got as Dictionary).has(id):
		return
	o.got[id] = int(o.got[id]) - n
	if int(o.got[id]) <= 0:
		(o.got as Dictionary).erase(id)
	if (o.got as Dictionary).is_empty() and o.saw == "":
		cases.erase(o)


## Ударил своего. true - разберутся по порядку, false - это уже не драка, а нападение.
func hit(who: String) -> bool:
	_blows = _blows.filter(func(t: int) -> bool: return Time.get_ticks_msec() - t < 12000)
	_blows.append(Time.get_ticks_msec())
	if not me.is_empty():
		_resist()
		return true
	if _blows.size() > 3:
		return false
	var c := crew()
	if c.is_empty() or c.at != who:
		return false
	var o := _open(who, "fight")
	if o.is_empty():
		o = _case(who, "fight", Lang.t("вся команда") if c.has("trip") else Lang.t("весь отряд"), 0.0)
		G.say(Lang.t("%s: своих бить? Сейчас разберёмся") % c.name, "bad")
	return true


## Ломает судно, на котором идёт.
## hull - бьёт по борту: без свидетелей об этом узнают по самой дыре, см. Hole.
func broke(v: Vehicle, hull := false) -> void:
	var c := crew()
	if c.is_empty() or not c.has("trip") or c.trip.ship != v or not me.is_empty() or not _open(c.at, "break").is_empty():
		return
	var q := witness(_men(c), EYES * 1.6)
	if hull and q == null:
		return
	var o := _case(c.at, "break", "", G.rng.randf_range(0.004, 0.012))  # стук слышно по всему судну
	if q:
		_caught(o, q)


## Сломал деталь судна или лагеря, в котором живёт. Одна-две - выговор и вычет, а снёс шалаш или мачту - это уже не мелочь.
func wreck(q: Build.Piece) -> void:
	var c := crew()
	if c.is_empty() or not me.is_empty():
		return
	if c.has("trip"):
		if q.v == null or q.v != c.trip.ship:
			return
	elif not q.data.has("tent") and not q.data.has("camp_box") or (c.band as Gang.Band).at.distance_to(q.xf.origin) > 18.0:
		return
	var o := _open(c.at, "break")
	if o.is_empty():
		var w := witness(_men(c), EYES * 1.6)
		if w == null and Hole.hull(q):
			return
		o = _case(c.at, "break", "", G.rng.randf_range(0.004, 0.012))
		if w:
			_caught(o, w)
	o.n = int(o.get("n", 0)) + 1
	o.tell = maxf(float(o.tell), G.sky.time + 0.006)  # пока ломает, не подходят: сперва поглядят, чем кончится
	if int(o.n) > 2 or q.item in ["mast", "helm", "yard", "keel", "rib"] or q.data.get("form", "") in ["keel", "rib"]:
		o.ruin = true
	elif q.fix in ["bed", "sling"] or q.item in ["bedroll", "hammock"] or q.data.has("tent"):
		o.bunk = true  # где люди спят, того не трогают: за это губа и в первый раз


## Раскопал могилу, пока идёт с чужим отрядом. Не видели - и дела нет.
func grave() -> void:
	var c := crew()
	if c.is_empty() or not me.is_empty() or not _open(c.at, "grave").is_empty():
		return
	var q := witness(_men(c), EYES * 1.6)
	if q:
		_caught(_case(c.at, "grave", "", 0.004), q)


## Старший говорит, что терпение кончилось: сроки, перекличка, вахта.
func charge(who: String, k: String, saw := "") -> void:
	if me.is_empty() and _open(who, k).is_empty():
		_case(who, k, saw, 0.0)


func _case(who: String, k: String, saw: String, later: float) -> Dictionary:
	var o := {"at": who, "v": (crew().get("v", {}) as Dictionary).get("id", ""), "k": k, "got": {}, "t": G.sky.time, "tell": G.sky.time + later, "saw": saw}
	cases.append(o)
	return o


func _open(who: String, k: String) -> Dictionary:
	for o: Dictionary in cases:
		if o.at == who and o.k == k:
			return o
	return {}


func _caught(o: Dictionary, q: Person) -> void:
	o.saw = q.pname
	o.tell = minf(float(o.tell), G.sky.time + 0.004)
	q._yaw = atan2(q.global_position.x - G.player.global_position.x, q.global_position.z - G.player.global_position.z)
	G.snd.say(q, "no")
	G.say((Lang.t("%s: эй! Ты что это из общего берёшь?") if o.k == "steal" else Lang.t("%s: ты что творишь? Сейчас старшему скажу")) % q.pname, "bad")


## Сколько раз он здесь уже попадался.
func strikes(who: String) -> int:
	var all: Array = (book.get(who, []) as Array).filter(func(t: float) -> bool: return G.sky.time - t < FORGIVE)
	book[who] = all
	return all.size()


# --- порядок


func tick(dt: float) -> void:
	if not me.is_empty() or _mark != null or not penance.duty.is_empty():
		_point(dt)
	_t += dt
	if _t < STEP:
		return
	dt = _t
	_t = 0.0
	if G.player.dead:
		if not me.is_empty() or not talk.is_empty():
			clear()
			done = Callable()
		elif firm and not firm.alive() and not Breakaway.on():
			clear()
		else:
			_dismiss()
		if firm:
			firm.squad.court.tick(dt)  # игрок погиб, а конвой ещё на берегу: гребёт к себе и без него
		return
	if not _pal_was.is_empty() and G.player.active:
		pal = Cellmate.make(_pal_was.m, _pal_was.blame)
		_pal_was = {}
	if firm and not firm.alive() and not Breakaway.on():
		if not me.is_empty() and is_instance_valid(firm.ship) and not firm.trip.get("foe", false):
			me.held.over = "free" if G.player.deck == firm.ship else "gone"  # рейс кончился или судно ушло без него
			me.held.step = "over"
			_over(firm.squad, me.held)
		else:
			clear()
	elif firm and me.is_empty() and talk.is_empty():
		_dismiss()
	if firm:
		firm.squad.court.tick(dt)
	if pal:
		pal.tick(dt)
	if not me.is_empty():
		_custody(dt)
		_was = G.sky.time
		return
	if not G.folk.debts.taken.is_valid():
		G.folk.debts.taken = _taken
	var c := crew()
	if talk.is_empty():
		low.tick(c, dt)
		plot.tick(c)
	penance.serve(c)
	if cases.is_empty() and talk.is_empty() and watch.is_empty() and G.sky.time < _next_watch and G.sky.time < _sniff:
		_was = G.sky.time
		return
	_vigil(c, dt)
	_was = G.sky.time
	if talk.is_empty():
		_hunted(c)
	if c.is_empty():
		for o: Dictionary in cases.duplicate():
			if G.sky.time - float(o.t) > 0.3:
				cases.erase(o)
				if o.k == "steal" and o.saw != "":
					_rumour(G.folk.villages.get(o.v, {}), "steal", 5)  # ушёл с чужим добром, а люди видели
		talk = {}
		return
	if not talk.is_empty():
		_hear(c, dt)
		return
	for o: Dictionary in cases:
		if o.at == c.at and G.sky.time >= float(o.tell) and _close(c):
			_summon(c, o)
			return


## Рядом ли он со своими: за беглецом по лесам не ходят, спросят, когда вернётся.
func _close(c: Dictionary) -> bool:
	return c.has("trip") or (c.band as Gang.Band).at.distance_to(G.player.global_position) < 60.0


## Дело дошло до старшего: он идёт к игроку.
func _summon(c: Dictionary, o: Dictionary) -> void:
	cases.erase(o)
	if o.k == "steal" and (o.got as Dictionary).is_empty():
		return
	if o.k == "steal" and o.saw == "" and _men(c).size() > 1 and G.rng.randf() > 0.45 + 0.2 * strikes(c.at):
		# Никто не видел, и на игрока не думают. Но в отряде это запомнят.
		G.say(Lang.t("Из общего пропало: %s. Кто взял, не знают. Косятся друг на друга") % Court.list_of(o.got), "bad")
		if c.has("band"):
			(c.band as Gang.Band).trust = maxi(0, (c.band as Gang.Band).trust - 1)
		return
	if c.has("trip") and (c.trip.ship as Vehicle)._len < 8.0:
		talk = {"case": o, "stage": "ask", "t": 0.0, "crew": c, "small": true}
		_ask(c)
		return
	if c.has("trip") and c.s == null:
		firm = Company.make(self, c.trip)
		if firm == null:
			return
		c.s = firm.squad
	if o.get("grab", false):
		_grab(c, o)
		return
	talk = {"case": o, "stage": "go", "t": 0.0, "crew": c, "small": false}
	G.say(Lang.t("%s идёт к тебе: разговор есть") % _boss(c), "bad")


## Топит судно у всех на глазах: тут не спрашивают, а сразу вяжут.
func _grab(c: Dictionary, o: Dictionary) -> void:
	G.say(Lang.t("%s: держи его! Он борт прорубил, судно топит!") % _boss(c), "bad")
	talk = {"case": o, "stage": "ask", "t": 0.0, "crew": c, "small": (c.trip.ship as Vehicle)._len < 8.0}
	answer("silent")


func _boss(c: Dictionary) -> String:
	if not c.has("trip"):
		return c.name
	var men := _men(c)
	return Lang.t("Капитан %s") % (men[0] as Person).pname if not men.is_empty() else Lang.t("Капитан")


func _hear(c: Dictionary, dt: float) -> void:
	talk.crew = c
	talk.t = float(talk.t) + dt
	var q := _speaker(c)
	var far := q.global_position.distance_to(G.player.global_position) if q else 99.0
	if talk.stage == "go":
		if far < 3.2 or float(talk.t) > 30.0:
			talk.stage = "ask"
			talk.t = 0.0
			_ask(c)
		return
	if far > 16.0 and not talk.small and not talk.get("ran", false) and float(talk.t) > 2.0:
		talk.ran = true
		G.say(Lang.t("%s: стой, когда с тобой говорят!") % _boss(c), "bad")
	if float(talk.t) > WAIT:
		answer("silent")


func _speaker(c: Dictionary) -> Person:
	var men := _men(c)
	return men[0] if not men.is_empty() else null


func _ask(c: Dictionary) -> void:
	var o: Dictionary = talk.case
	var who := _boss(c)
	var text := ""
	match str(o.k):
		"steal":
			text = Lang.t("%s: %s видел, как ты брал из общего: %s. Что скажешь?") % [who, o.saw, Court.list_of(o.got)] if o.saw != "" else Lang.t("%s: из общего пропало: %s. Ты там вертелся. Твоя работа?") % [who, Court.list_of(o.got)]
		"fight":
			text = Lang.t("%s: у нас своих не бьют. Что скажешь?") % who
		"break":
			text = Lang.t("%s: ты ломаешь судно, на котором идёшь. Что скажешь?") % who
			if o.get("hole", false) and o.saw == "":
				text = Lang.t("%s: борт прорублен изнутри, щепа свежая, а топор у тебя. Твоя работа?") % who
		"fleet":
			text = Lang.t("%s: судно соседям продырявил? Теперь на всех нас косо смотрят. Что скажешь?") % who
		"debt":
			text = Lang.t("%s: срок вышел, а долга как не было, так и нет. Что скажешь?") % who
		"past":
			text = Lang.t("%s: дошло до нас, как ты от прежних ушёл. И ведь промолчал. Что скажешь?") % who
		"incite":
			text = Lang.t("%s: за моей спиной людей мутишь? Что скажешь?") % who
		"grave":
			text = Lang.t("%s: ты тревожил мёртвых. Мы так не живём. Что скажешь?") % who
		"sleep":
			text = Lang.t("%s: твоя вахта, а ты спишь или гуляешь. Что скажешь?") % who
		_:
			text = Lang.t("%s: все работают, а ты нет. Что скажешь?") % who
	G.say(text, "bad")
	var q := _speaker(c)
	if q:
		G.snd.say(q, "no")


## Что ответил игрок: back - вернул и признался, own - признался, deny - отпирается, silent - промолчал.
func answer(how: String) -> void:
	if talk.is_empty() or talk.stage != "ask":
		return
	var c: Dictionary = talk.crew
	var o: Dictionary = talk.case
	var ran: bool = talk.get("ran", false)
	talk = {}
	if c.has("s") and c.s != null:
		_rest_all(c.s)
	var got: Dictionary = o.got
	var many := 0
	for id: String in got:
		many += int(got[id])
	var cost := 0.0
	for id: String in got:
		cost += float(Folk.price(id)) * int(got[id])
	var had := strikes(c.at)
	var soon := (book.get(c.at, []) as Array).any(func(t: float) -> bool: return G.sky.time - t < SOON)
	var k := str(o.k)
	if k == "steal":
		k = "all" if o.get("all", false) else "petty" if cost <= PETTY and had == 0 else "steal"
	elif k == "break" and o.get("ruin", false):
		k = "ruin"
	elif k == "break" and o.get("bunk", false):
		k = "bunk"
	var level := int(WEIGHT[k]) + mini(had, 3) + (1 if ran else 0) + (1 if k == "steal" and cost > 40.0 else 0)
	var least := 1 if int(WEIGHT[k]) == 1 and not soon else 2  # ниже этого не опустится, как ни кайся
	var who := _boss(c)
	var debt := 0
	match how:
		"back":
			for id: String in got:
				if G.player.bag.take(id, int(got[id])):
					_restore(c, id, int(got[id]))
			debt = roundi(cost * 0.5)
			level -= 1
		"own":
			debt = roundi(cost * 1.5) if o.k == "steal" else 0
			level -= 1 if o.k != "steal" else 0
		"deny", "silent":
			if o.k == "steal":
				var found := got.keys().filter(func(id: String) -> bool: return id != "coin" and G.player.bag.count(id) >= int(got[id]))
				if o.saw == "" and found.is_empty() and G.rng.randf() < 0.65 - 0.2 * had:
					G.say(Lang.t("%s: ладно, верю. Но я за тобой присмотрю") % who)
					return
				if how == "deny" and (o.saw != "" or not found.is_empty()):
					G.say(Lang.t("%s: врёшь ещё! А это в мешке что?") % who if not found.is_empty() else Lang.t("%s: врёшь ещё! Люди видели") % who, "bad")
					level += 1
				for id: String in found:
					if G.player.bag.take(id, int(got[id])):
						_restore(c, id, int(got[id]))
				debt = roundi(cost * (0.5 if not found.is_empty() else 1.5))
			elif o.get("hole", false) and o.saw == "" and G.rng.randf() < 0.65 - 0.2 * had:
				G.say(Lang.t("%s: ладно, верю. Но я за тобой присмотрю") % who)
				return
			elif how == "deny":
				level += 1
	if o.k == "break":
		debt += int(o.get("n", 1)) * 3
		level += 2 if o.get("flood", false) else 0  # вода в трюме: могли утонуть все
	if o.k == "past":
		level += 1  # скрыл, кто он такой
		for a: Dictionary in G.folk.gossip.acts:
			if a.id in (o.get("acts", []) as Array):
				a.judged = true
	(book.get_or_add(c.at, []) as Array).append(G.sky.time)
	_judge(c, o, maxi(level, least), debt)


func _restore(c: Dictionary, id: String, n: int) -> void:
	if c.has("band"):
		(c.band as Gang.Band).squad.add(id, n)
	else:
		c.trip.load[id] = int((c.trip.load as Dictionary).get(id, 0)) + n
		G.folk.harbor._cargo(c.trip.ship, c.trip.load)


## Кому должен: этой команде или отряду.
static func debtor(who: String, name_ := "") -> Dictionary:
	return {"crew": who, "name": name_}


## Принесли в счёт долга вещи: отряду - в запас, на судно - к грузу.
func _taken(who: Dictionary, goods: Dictionary) -> void:
	for b in G.folk.gang.list:
		if b.id == str(who.get("crew", "")):
			for id: String in goods:
				b.squad.add(id, int(goods[id]))
	for t: Dictionary in G.folk.harbor.trips:
		if key(t) == str(who.get("crew", "")) and is_instance_valid(t.ship):
			for id: String in goods:
				_restore({"trip": t}, id, int(goods[id]))


## Команду этого судна не убирают с глаз: она стережёт игрока на берегу или гонится за ним.
func keeps(t: Dictionary) -> bool:
	return (firm != null and is_same(firm.trip, t) or Breakaway.on() and is_same(Breakaway.now.trip, t)) and is_instance_valid(t.ship) and (t.ship as Vehicle).global_position.distance_to(G.player.global_position) < 320.0


## Приговор: чем тяжелее и чем чаще, тем строже.
func _judge(c: Dictionary, o: Dictionary, level: int, debt: int) -> void:
	var who := _boss(c)
	var fine := debt + roundi(2.0 * float(c.strict)) * maxi(1, level) if o.k != "debt" else 0
	Underdog.raise(c, -maxi(1, level - 1))
	if fine > 0:
		# Берут сразу, сколько есть, остальное - долг: его удерживают из доли, а просрочишь - посадят.
		Debt.fine(debtor(c.at, who), fine, {"plank": int(o.get("n", 1))} if o.k == "break" else {}, 5.0, str(o.k))
	if level <= 1 or o.k == "idle" and level <= 2 and float(c.strict) < 1.2:
		G.say((Lang.t("%s: на первый раз прощаю. Сломал - почини, и штраф, монет: %d") if o.k == "break" else Lang.t("%s: на первый раз прощаю. Штраф, монет: %d")) % [who, fine], "bad")
		_dismiss()
		return
	if c.has("trip") and (c.trip.ship as Vehicle)._len < 8.0:
		G.say(Lang.t("%s: на лодке губы нет. Дальше без тебя") % who, "bad")
		c.trip.hired = false
		c.trip.lift = false
		if Seaway.depth(G.player.global_position) > 1.0:
			G.folk.harbor._adrift_off(c.trip.ship, c.v)
		return
	# Сажают куда чаще, чем высаживают: от изгнанного пользы ноль. Гонят за тяжёлое и не впервые, да и то не всегда.
	var had := strikes(c.at)
	var what := "cast" if level >= 5 and had > 2 and G.rng.randf() < 0.5 or level >= 5 and had > 1 and G.rng.randf() < 0.25 else "sit"
	if level >= 6 and not Court.gaol((c.trip.ship as Vehicle).global_position if c.has("trip") else G.player.global_position, 1500.0 if c.has("trip") else 260.0).is_empty():
		what = "jail"
	if o.get("flood", false) and what == "sit":
		what = "cast"  # топил всех: трюм до земли, а там высадят
	if o.k == "past" and c.has("trip") and c.trip.get("lift", false) and not Court.gaol((c.trip.ship as Vehicle).global_position, 1500.0).is_empty() and G.rng.randf() < 0.7:
		what = "jail"  # пассажира проще сдать в порту: всё равно туда плывут
	var days := clampi(level - 1, 1, 3)
	done = Callable()  # ждал исхода прежней стражи - этот приговор не о нём
	_arrest(c, o, what, days)


func _arrest(c: Dictionary, o: Dictionary, what: String, days: int) -> void:
	at = c.at
	beaten = 0
	_nag = 0
	_bolt = 0.0
	_step = ""
	var s: Squad = c.s
	me = {"name": Lang.t("игрок"), "me": true, "village": "", "index": -1, "job": "own", "role": "", "fed": G.sky.time, "held": {"how": "rope", "step": "seize", "what": what, "days": days, "until": 0.0, "just": true, "k": o.k if o.k != "petty" else "steal", "by": s.mates[0].name, "saw": o.saw, "found": "", "when": G.sky.time, "since": G.sky.time, "tries": 0}}
	me.held.how = s.court.how(me)
	penance.enter(me.held)
	if G.player.rest != "":
		G.player.stand_up()
	var who := _boss(c)
	var where: String = {"hold": Lang.t("в трюм"), "mast": Lang.t("к мачте"), "rope": Lang.t("к огню, под присмотр") if s.court.convoy.hearth(G.player.global_position) else Lang.t("под присмотр")}[me.held.how]
	match what:
		"sit":
			G.say(Lang.t("%s: пойдёшь %s, дней: %d") % [who, where, days], "bad")
		"cast":
			G.say(Lang.t("%s: таких нам не надо. Посидишь под замком, а как будет земля - высадим") % who if me.held.how != "rope" else Lang.t("%s: таких нам не надо. Утром проводим, и чтоб духу твоего не было") % who, "bad")
		"jail":
			G.say(Lang.t("%s: хватит. Сдам тебя страже, в острог") % who, "bad")
	Debt.hold(true)  # пока сидит, срок уплаты стоит
	s.court.convoy.start(me)


# --- под стражей


func _custody(dt: float) -> void:
	var s := squad()
	if s == null:
		s = _revive()
	if s == null or s.mates.is_empty():
		_lost_t += dt
		if _lost_t > 12.0:
			G.say(Lang.t("Стеречь тебя больше некому"))
			clear()
			done = Callable()
		return
	_lost_t = 0.0
	var h: Dictionary = me.held
	var cv := s.court.convoy
	if h.step != "over" and cv.of(me) == null:
		cv.start(me)
	if h.step != _step:
		_entered(s, h, str(h.step))
		_step = h.step
	match str(h.step):
		"seize", "lead", "out", "march":
			_drive_on(s, h, dt)
		"in":
			_sit(s, h, dt)
		"toil":
			if not _overboard(s, h):
				penance.toil(s, h, dt)
		"aboard":
			_return_aboard(s, h, dt)
		"run":
			if _swims(s, h):
				Breakaway.begin(s.vessel, firm.trip if firm else {}, 1.0)._swim()
			elif _away(s):
				h.over = "gone"
				h.step = "over"
		"over":
			_over(s, h)


var _lost_t := 0.0
var _pal_was: Dictionary = {}  # сосед из записи: появится, когда мир загрузится


## После загрузки команда судна собирается заново, как только люди на палубе.
func _revive() -> Squad:
	for t: Dictionary in G.folk.harbor.trips:
		if key(t) == at and is_instance_valid(t.ship) and (G.folk.harbor._men.get(t.id, []) as Array).size() >= mini(2, Dockside.hands_of(t.ship)):
			firm = Company.make(self, t)
			return firm.squad if firm else null
	return null


## Сменился шаг: что говорят.
func _entered(s: Squad, h: Dictionary, step: String) -> void:
	var by: String = s.mates[0].name
	_nag = 0
	_still = 0.0
	match step:
		"lead":
			h.erase("loose")
			h.erase("pin")
			_bolt = 0.0
			G.say({"hold": Lang.t("%s: иди в трюм. Сам, без глупостей"), "mast": Lang.t("%s: ступай к мачте"), "rope": Lang.t("%s: руки давай. Теперь иди, куда ведут") if not h.get("here", false) else Lang.t("%s: руки давай. Огня нет, садись тут")}[h.how] % by, "bad")
		"in":
			G.snd.at("door_close" if h.how == "hold" else "creak1", G.player.global_position, -3.0)
			if h.what == "sit":
				if float(h.until) <= 0.0:
					h.until = G.sky.time + int(h.days)
				G.say((Lang.t("Засов задвинут. Сидеть %s") if h.how == "hold" else Lang.t("Привязали. Сидеть %s")) % Court.days_left(h), "bad")
			else:
				G.say(Lang.t("Засов задвинут. Выпустят, когда покажется земля") if h.how == "hold" else Lang.t("Связали. Сидишь, пока не решат"), "bad")
		"out":
			G.say(Lang.t("%s: выходи. Поднимайся на палубу") % by if h.how != "rope" else Lang.t("%s: вставай, развяжем") % by, "ok" if h.what in ["sit", "free"] else "bad")
		"boat":
			G.say(Lang.t("%s: садись в шлюпку. Дальше тебе не с нами") % by, "bad")
		"march":
			G.say(Lang.t("%s: ступай к страже, вон ворота") % by, "bad")
		"run":
			G.say(Lang.t("Тревога! Тебя ищут: уходи подальше и с глаз долой"), "bad")
	G.player.acts.dirty = true


## Идти велено, а он стоит или сворачивает: окрик, второй окрик, удар. Бить будут, пока не пойдёт, но не до смерти.
func _drive_on(s: Squad, h: Dictionary, dt: float) -> void:
	if _overboard(s, h):
		return
	var boat := s.court.convoy.of(me).boat
	if h.step == "seize" or s.court.convoy.goal(me) == Vector3.INF or is_instance_valid(boat) and boat.me:
		return
	_still += dt * (0.4 if G.flat(G.player.velocity).length() > 0.7 else 1.0)  # обходит шалаш или ищет трап - не ослушание
	if not s.court.convoy.balks(me, 0.6):
		_still = 0.0
	if _still < PATIENCE[mini(_nag, PATIENCE.size() - 1)]:
		return
	_still = 0.0
	_nag += 1
	var by: String = s.mates[0].name
	var men := _convoy_men(s)
	if _nag == 1:
		G.say({"lead": Lang.t("%s: кому сказано? Иди!"), "out": Lang.t("%s: выходи, не задерживай")}.get(h.step, Lang.t("%s: шагай!")) % by, "bad")
	elif _nag == 2:
		G.say(Lang.t("%s: последний раз говорю. Иди, или хуже будет") % by, "bad")
	else:
		_strike(men)
	if not men.is_empty():
		G.snd.say(men[0], "no")


func _convoy_men(s: Squad) -> Array:
	var r := s.court.convoy.of(me)
	if r == null:
		return []
	return (r.men + r.hunters).map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Variant) -> bool: return q != null and (q as Person).global_position.distance_to(G.player.global_position) < 6.0)


## Тычок: больно, но не смертельно. Кто рядом, тот и бьёт.
func _strike(men: Array) -> void:
	if men.is_empty():
		return
	beaten += 1
	var p := G.player
	var q: Person = men[beaten % men.size()]
	q._work = 0.0
	G.snd.any("thud", 1, p.global_position)
	p.shake(0.5)
	p.velocity += ((p.global_position - q.global_position) * Vector3(1, 0, 1)).normalized() * 2.4
	if p.health > 22.0:
		p.hurt(minf(HIT, p.health - 15.0), Lang.t("получил от конвоя"))
	G.say([Lang.t("%s: шевелись!"), Lang.t("%s: доходит, нет?"), Lang.t("%s: сам напросился")][beaten % 3] % q.pname, "bad")
	var b := _band()
	if b:
		b.trust = maxi(0, b.trust - 1)
	if beaten >= 5:
		_harder()


func _band() -> Gang.Band:
	for b in G.folk.gang.list:
		if b.id == at:
			return b
	return null


## Дерётся с конвоем: наваливаются все, а в море терпеть не станут.
func _resist() -> void:
	var s := squad()
	if s == null:
		return
	var men := s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Variant) -> bool: return q != null and (q as Person).global_position.distance_to(G.player.global_position) < 9.0)
	for i in mini(2, men.size()):
		_strike(men)
	if not me.is_empty() and _blows.size() > 2:
		_harder()


## Упорствует: губы ему мало. На судне сажают в шлюпку прямо сейчас, отряд отбирает заработанное и гонит.
func _harder() -> void:
	var s := squad()
	if s == null or me.is_empty():
		return
	var by: String = s.mates[0].name
	if firm and key(firm.trip) == at:
		var t := firm.trip
		var ship := firm.ship
		G.say(Lang.t("%s: всё, хватит. В шлюпку его, и пусть плывёт куда хочет") % by, "bad")
		clear()
		t.hired = false
		t.lift = false
		if not G.folk.harbor._adrift_off(ship, G.folk.villages[t.from]):
			G.folk.harbor._hold(t, ship)
		return
	var b := _band()
	var own := s if at == "own" else null
	clear()
	if own:
		# Бывшие свои: на судне - в шлюпку, на суше - взашей.
		var home: Dictionary = G.folk.villages.get(own.mates[0].get("village", ""), {})
		if not (own.sea and is_instance_valid(own.vessel) and G.player.deck == own.vessel and not home.is_empty() and G.folk.harbor._adrift_off(own.vessel, home)):
			G.say(Lang.t("%s: вставай и проваливай. Увижу ещё раз - пожалеешь") % by, "bad")
		_tell_end("beaten")
	if b:
		var n := mini(G.player.bag.count("coin"), roundi(12.0 * b.strict()))
		if n > 0 and G.player.bag.take("coin", n):
			G.say(Lang.t("Артельные отобрали у тебя заработанное, монет: %d") % n, "bad")
		b.kick(Lang.t("%s: вставай и проваливай. Увижу ещё раз - пожалеешь") % by)


## Сидит: срок идёт, носят миску, караульный клюёт носом.
func _sit(s: Squad, h: Dictionary, dt: float) -> void:
	var cv := s.court.convoy
	var r := cv.of(me)
	if r == null:
		return
	_nod(s, r)
	if h.get("loose", false):
		_missed(s, h, dt)
		return
	penance.sit(s, h, dt)
	if h.step != "in" or h.has("bowl"):
		return
	if _shift_camp(s, h):
		return
	if h.what in ["sit", "free"] and G.sky.time >= float(h.until):
		cv.judged(me)
	elif h.what == "jail" and (firm and G.sky.time - float(h.since) > 4.0 or not firm and Court.gaol(G.player.global_position, Convoy.GAOL).is_empty()):
		# До острога не дойти или ворот больше нет: не сидеть же без срока.
		if firm:
			h.what = "cast"
			G.say(Lang.t("%s: до острога не дошли. Высадим у первой земли") % _boss(crew()) if not crew().is_empty() else Lang.t("До острога не дошли. Высадят у первой земли"), "bad")
		else:
			h.what = "sit"
			h.days = 3
			h.until = maxf(G.sky.time + 0.5, float(h.since) + 3.0)
			G.say(Lang.t("До острога далеко. Отсидишь здесь, дней: %d") % 3, "bad")
	elif h.what in ["cast", "jail"] and firm:
		# Показалась земля или порт: ложатся в дрейф, чтобы спустить шлюпку.
		_look_t -= dt
		if _look_t <= 0.0:
			_look_t = 2.0
			var p := firm.ship.global_position
			firm.trip.stop = Exodus.shore_near(p, Convoy.SHORE) != Vector3.INF if h.what == "cast" else not Court.gaol(p, Convoy.SHORE + 60.0).is_empty()
	elif h.what == "cast" and h.how == "rope" and G.sky.hour() > 6.0 and G.sky.hour() < 19.0 and G.sky.time - float(h.since) > 0.15:
		cv.judged(me)  # утром выводят за лагерь и прощаются
	_bolt = maxf(0.0, _bolt - dt * 0.01)


var _look_t := 0.0


## Команда ночует на берегу или разбирает развалины: сидельца везут туда же на шлюпке и держат у костра. Снялись с якоря - обратно.
func _shift_camp(s: Squad, h: Dictionary) -> bool:
	if firm == null or h.what != "sit":
		return false
	var fire := Vector3.INF
	if firm.trip.has("camp") and firm.trip.leg in ["ashore", "spoil"]:
		for o: Dictionary in G.folk.exodus.stops:
			if o.id == str(firm.trip.camp) and o.live:
				fire = G.vec(o.at)
	var r := s.court.convoy.of(me)
	if h.how != "rope" and fire != Vector3.INF and s.boats.is_empty():
		h.camp = G.arr(fire + Vector3(1.9, 0, 0.6))
		G.say(Lang.t("%s: поднимайся. Едешь с нами на берег") % s.mates[0].name)
		s.court.convoy._step(r, "out")
		return true
	if h.has("camp") and h.how == "rope" and fire == Vector3.INF:
		firm.trip.stop = true  # судно ждёт шлюпку
		G.say(Lang.t("%s: снимаемся. Ступай к шлюпке") % s.mates[0].name)
		s.court.convoy.embark(r)
		return true
	return false


## К шлюпке идёт сам, на судне снова в трюм.
func _return_aboard(s: Squad, h: Dictionary, dt: float) -> void:
	var r := s.court.convoy.of(me)
	if G.player.deck == s.vessel and not is_instance_valid(r.boat):
		firm.trip.erase("stop")
		h.erase("camp")
		h.erase("spot")
		h.how = s.court.how(me)
		s.court.convoy._step(r, "lead")
		return
	_drive_on(s, h, dt)


## После полуночи караульного клонит в сон. На урезанной пайке сидельцу верят меньше, и спят реже.
func _nod(s: Squad, r: Convoy.Run) -> void:
	var h := G.sky.hour()
	var deep := h > 0.4 and h < 4.6
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q == null:
			continue
		var on := deep and is_same(m, r.warden) and hash([at, G.sky.day(), m.name]) % 10 < (8 if int(me.held.get("tries", 0)) == 0 else 4)
		if on != q.has_meta("nods"):
			if on:
				q.set_meta("nods", true)
			else:
				q.remove_meta("nods")
			q._shut_eyes(on)


## Стоит ли сейчас кто-то над душой и не спит: тогда к засову лучше не лезть.
func guarded() -> Person:
	var s := squad()
	if s == null:
		return null
	return witness(s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Variant) -> bool: return q != null), 7.0)


## Взялся за засов или за узел. Скрипит: кто не спит и видит, тот окрикнет.
func fiddle() -> void:
	if me.is_empty() or me.held.step != "in":
		return
	var h: Dictionary = me.held
	G.snd.at("creak1", G.player.global_position, -12.0)
	var q := guarded()
	if q:
		_bolt = 0.0
		h.fuss = int(h.get("fuss", 0)) + 1
		G.snd.say(q, "no")
		if int(h.fuss) > 1:
			h.ration = 0.5
			if h.what == "sit" and int(h.fuss) == 2:
				h.until = float(h.until) + 1.0
				G.say(Lang.t("%s: опять? Ещё день тебе, и на полмиски") % q.pname, "bad")
				return
		G.say((Lang.t("%s: руки от засова! Сядь") if h.how == "hold" else Lang.t("%s: не дёргайся, вижу!")) % q.pname, "bad")
		return
	_bolt += (0.13 if h.how == "hold" else 0.09) * (1.7 if pal else 1.0)  # вдвоём быстрее
	if _bolt < 1.0:
		return
	_bolt = 0.0
	h.loose = true
	G.snd.at("door_open" if h.how == "hold" else "rope", G.player.global_position, -10.0)
	G.say(Lang.t("Засов поддался. Тихо: спящего не буди, на глаза не попадайся") if h.how == "hold" else Lang.t("Узел распутан. Отходи тихо, пока не хватились"), "ok")
	G.player.acts.dirty = true


## Сидеть долго и скучно: несколько часов проходят разом. Миску за это время приносили.
func idle_away() -> void:
	if me.is_empty() or me.held.step != "in":
		return
	var h: Dictionary = me.held
	var hours := 4.0
	if h.what == "sit":
		hours = clampf((float(h.until) - G.sky.time) * 24.0 + 0.05, 0.2, 4.0)
	hours = minf(hours, penance.till_meal())
	G.hud.fade(Lang.t("Идут часы"), func() -> void:
		var p := G.player
		G.sky.skip(hours)
		G.flora.skip(hours / 24.0)
		p.bag.age(hours / 24.0 * Sky3D.DAY, p.global_position)
		p.food = maxf(minf(p.food, 25.0), p.food - hours * 1.6)
		p.thirst = maxf(minf(p.thirst, 25.0), p.thirst - hours * 1.9)
		p.fresh = maxf(minf(p.fresh, 20.0), p.fresh - hours * 2.0))


## Выбрался, но пока не хватились. Заметят глазами, по всплеску или когда придут сменить караул и принести миску.
func _missed(s: Squad, h: Dictionary, _dt: float) -> void:
	var r := s.court.convoy.of(me)
	var men := s.mates.map(func(m: Dictionary) -> Person: return s.person(m)).filter(func(q: Variant) -> bool: return q != null)
	var cell := _cell(s, h)
	var out := G.player.global_position.distance_to(cell) > 2.2
	var seen := witness(men) if out else null
	if seen == null and out:
		for m: Dictionary in [r.warden, r.cook]:
			var q := s.person(m) if not m.is_empty() else null
			if q and not q.has_meta("nods") and q.state != "sleep" and q.global_position.distance_to(cell) < 3.0:
				seen = q
	if Breakaway.on():
		return
	if seen:
		for q: Person in men:
			q.remove_meta("nods")
			q._shut_eyes(false)
		s.court.convoy.alarm(me)
		return
	if _away(s) or h.how != "rope" and G.player.deck == null and G.player.global_position.distance_to(s.vessel.global_position) > 60.0:
		h.over = "gone"
		h.step = "over"


## Прыгнул за борт и плывёт: с большого судна спускают шлюпку вдогонку.
func _swims(s: Squad, h: Dictionary) -> bool:
	return h.how != "rope" and is_instance_valid(s.vessel) and s.vessel._len > 9.0 and not Breakaway.on() and G.player.deck == null and G.player.in_water and s.boats.is_empty() and s.court.around(me).size() > 1


## Ушёл ли совсем: далеко, и никто не видит.
func _away(s: Squad) -> bool:
	if Breakaway.on():
		return false
	var from: Vector3 = s.vessel.global_position if s.sea and is_instance_valid(s.vessel) else _held_at
	return from != Vector3.INF and from.distance_to(G.player.global_position) > FAR


func _cell(s: Squad, h: Dictionary) -> Vector3:
	if h.how != "rope" and is_instance_valid(s.vessel):
		return s.vessel.global_transform * (Convoy.cell(s.vessel).at as Vector3)
	return G.vec(h.spot) if h.has("spot") else _held_at


## Прыгнул за борт, пока вели.
func _overboard(s: Squad, h: Dictionary) -> bool:
	if h.how == "rope" or not is_instance_valid(s.vessel) or G.player.deck == s.vessel or G.player.climbing:
		h.erase("wet")
		return false
	h.wet = float(h.get("wet", 0.0)) + STEP
	if float(h.wet) < 1.6 or not G.player.in_water and G.player.global_position.distance_to(s.vessel.global_position) < s.vessel._len * 0.6:
		return false
	h.erase("wet")
	G.say(Lang.t("%s: человек за бортом! Держи его!") % s.mates[0].name, "bad")
	s.court.convoy.alarm(me)
	return true


## Поймали: обратно, пайка меньше, срок больше. Со второго раза решают строже.
func retaken() -> void:
	var h: Dictionary = me.held
	var s := squad()
	var by: String = s.mates[0].name if s else ""
	h.erase("loose")
	if int(h.tries) == 1:
		G.say(Lang.t("%s: далеко собрался? Обратно. Полмиски в день, и сидеть дольше") % by, "bad")
	elif h.what != "jail" and int(h.tries) > 2 and not Court.gaol(G.player.global_position, 1500.0).is_empty():
		h.what = "jail"
		G.say(Lang.t("%s: третий раз. Пусть с тобой стража разбирается") % by, "bad")
	else:
		if h.what == "sit":
			h.what = "cast"
			h.until = 0.0
		G.say(Lang.t("%s: второй побег. Губы тебе мало - высадим, и дело с концом") % by, "bad")
	_step = ""


## Дошло до конца: выпустили, высадили, сдали страже или сбежал.
func _over(s: Squad, h: Dictionary) -> void:
	var how: String = h.get("over", "free")
	var key_ := at
	var by: String = s.mates[0].name
	var b := _band()
	var t: Dictionary = firm.trip if firm else {}
	var home: Dictionary = b.home() if b else G.folk.villages.get(t.get("from", ""), {})
	var to: String = h.get("to", "")
	if at == "own":
		home = G.folk.villages.get(s.mates[0].get("village", ""), {})
	var why: String = h.k
	clear()
	_tell_end(how)
	if why == "mutiny" and how == "free":
		# Сместили и наказали: теперь он среди них рядовой, и ему это припомнят.
		Underdog.mock(crew(), true)
	match how:
		"free":
			# За что отсидел, за то больше не ищут.
			G.folk.gossip.settle(G.folk.gossip.acts.filter(func(a: Dictionary) -> bool: return a.get("judged", false) and not a.has("shut")).map(func(a: Dictionary) -> String: return a.id), false)
			G.say(Lang.t("%s: отсидел - и ладно. Берись за дело, и чтоб больше такого не было") % by, "ok")
			if b:
				b.late = 0
				b.slack = 0
				if b.job.has("due"):
					b.job.due = G.sky.time + 1.0
			return
		"gone":
			G.say(Lang.t("Оторвался. Возвращаться к ним незачем, а молва тебя обгонит"), "bad")
			if not home.is_empty():
				home.rep = int(home.rep) - 8
				_rumour(home, "fled", 10, key_)
		"part":
			G.say(Lang.t("%s: ступай. И на глаза нам не попадайся") % by, "bad")
		"jail":
			var v: Dictionary = G.folk.villages.get(to, home)
			if not v.is_empty() and not G.folk.jail.lock(v):
				G.say(Lang.t("%s: принять тебя некому. Проваливай") % by, "bad")
	if b:
		b.me = false
		b.job = {}
		b.ask = ""
		b.trust = 0
	if not t.is_empty():
		t.hired = false
		t.lift = false


func _tell_end(how: String) -> void:
	var fn := done
	done = Callable()
	if fn.is_valid():
		fn.call(how)


## crew - из чьей команды он с этим ушёл: по этой пометке дело догонит его и в другой команде.
func _rumour(v: Dictionary, what: String, k: int, from := "") -> void:
	if v.is_empty() or not G.folk.villages.has(v.get("id", "")):
		return
	G.folk.gossip._note(v, what, k, true)  # дальше слух разносят сами: до порта, соседей и острога
	if from != "":
		for a: Dictionary in G.folk.gossip.acts:
			if a.v == v.id and a.what == what and G.sky.time - float(a.t) < 0.5:
				a.crew = from
				a.erase("judged")


## С чем игрок ушёл от прежних и за что ещё не ответил.
func stain() -> Array:
	return G.folk.gossip.acts.filter(func(a: Dictionary) -> bool: return a.has("crew") and not a.get("judged", false) and not a.has("shut") and G.sky.time - float(a.t) < Gossip.OLD)


## Знают ли эти люди о его прошлом: слух дошёл до их деревни или там его и помнят. own - сам признался, когда нанимался.
func _knows(who: String, v: Dictionary) -> Array:
	if v.is_empty():
		return []
	var told: Dictionary = v.get("told", {})
	return stain().filter(func(a: Dictionary) -> bool: return a.crew != who and told.has(a.id) and not who in (a.get("own", []) as Array))


## Раз в несколько секунд: в новой команде, пассажиром на судне или гостем у чужого костра - прошлое догоняет.
func _hunted(c: Dictionary) -> void:
	if G.sky.time < _sniff or not G.folk.jail.on.is_empty():
		return
	_sniff = G.sky.time + 0.012
	if not c.is_empty():
		var late := Debt.overdue(debtor(c.at))
		if not late.is_empty() and _open(c.at, "debt").is_empty() and _close(c):
			_case(c.at, "debt", "", 0.0)
			return
		var bad := _knows(c.at, c.v)
		if bad.is_empty() or not _open(c.at, "past").is_empty() or not _close(c) or witness(_men(c)) == null:
			return
		var o := _case(c.at, "past", _men(c)[0].pname, 0.0)
		o.acts = bad.map(func(a: Dictionary) -> String: return a.id)
		return
	for b in G.folk.gang.list:
		if b.squad.mates.size() < 3 or b.at.distance_to(G.player.global_position) > 16.0 or _knows(b.id, b.home()).is_empty():
			continue
		if witness(b.squad.mates.map(func(m: Dictionary) -> Person: return b.squad.person(m)).filter(func(q: Variant) -> bool: return q != null)) == null:
			continue
		G.say(Lang.t("%s: постой-ка. Это же про тебя говорили!") % b.lead().name, "bad")
		for a: Dictionary in _knows(b.id, b.home()):
			a.judged = true
		var jailed := not Court.gaol(b.at, 260.0).is_empty()
		take_player(b.squad, "past", "jail" if jailed else "sit", 3)
		return


var _sniff := 0.0


## На воле: ни дела, ни конвоя, люди вернулись к себе.
func clear() -> void:
	var s := squad()
	if s:
		var r := s.court.convoy.of(me) if not me.is_empty() else null
		if r and not r.home:
			s.court.convoy.stop(me)
		me.erase("held")
		_rest_all(s)
	if not me.is_empty():
		Debt.hold(false)
	if s:
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and q.has_meta("nods"):
				q.remove_meta("nods")
				q._shut_eyes(false)
	me = {}
	talk = {}
	at = ""
	penance.clear()
	_step = ""
	_bolt = 0.0
	G.player.acts.dirty = true
	_dismiss()


func _rest_all(s: Squad) -> void:
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if q and q.brain is Mate:
			(q.brain as Mate)._goal = {}


func _dismiss() -> void:
	if firm == null or not me.is_empty() or not talk.is_empty() or Breakaway.on() or firm.alive() and (not firm.squad.boats.is_empty() or not firm.squad.court.convoy.runs.is_empty()):
		return
	firm.close()
	firm = null


# --- вахта


## В строгом отряде и на большом судне и игроку выпадает ночная вахта: не спать и не отходить.
func _vigil(c: Dictionary, dt: float) -> void:
	if not watch.is_empty():
		if c.is_empty() or c.at != watch.at:
			watch = {}
			return
		var now := G.sky.time
		if now < float(watch.from):
			return
		var home: Vector3 = (c.trip.ship as Vehicle).global_position if c.has("trip") else (c.band as Gang.Band).at
		var slack := G.player.asleep or _was >= 0.0 and now - _was > 0.03 or G.player.rest == "lie" or home.distance_to(G.player.global_position) > (float((c.trip.ship as Vehicle)._len) * 0.6 + 6.0 if c.has("trip") else 34.0)
		watch.bad = float(watch.get("bad", 0.0)) + dt if slack else maxf(0.0, float(watch.get("bad", 0.0)) - dt * 0.5)
		if float(watch.bad) > 14.0 or _was >= 0.0 and now - _was > 0.03:
			watch = {}
			charge(c.at, "sleep")
		elif now > float(watch.to):
			watch = {}
			Underdog.raise(c, 1.0)
			G.player.bag.gain({"id": "coin", "n": 2})
			G.say(Lang.t("%s: смена. Вахту отстоял честно, вот прибавка") % _boss(c), "ok")
		return
	if c.is_empty() or G.sky.time < _next_watch:
		return
	_next_watch = G.sky.time + 0.02
	var h := G.sky.hour()
	if h < 20.4 or h > 21.6 or float(c.strict) < 1.4 or c.has("trip") and c.trip.get("lift", false):
		return
	_next_watch = G.sky.time + 0.9
	if G.rng.randf() < 0.5:
		return
	var day := floorf(G.sky.time)
	watch = {"at": c.at, "from": day + 22.0 / 24.0, "to": day + 23.9 / 24.0, "bad": 0.0}
	G.say(Lang.t("%s: сегодня твоя вахта, с десяти до полуночи. Не спи и далеко не отходи") % _boss(c))


# --- что видит и может игрок


## Действия, пока идёт разбор или игрок под стражей. true - ничего другого ему сейчас нельзя: руки связаны или он за решёткой.
func options(a: Acts) -> bool:
	if not talk.is_empty() and talk.stage == "ask":
		var o: Dictionary = talk.case
		a.label = Lang.t("%s ждёт ответа") % _boss(talk.crew)
		if o.k == "steal":
			if (o.got as Dictionary).keys().all(func(id: String) -> bool: return G.player.bag.count(id) >= int(o.got[id])):
				a.list.append(Acts.act(Lang.t("Признаться и вернуть"), "@hand", "put", 0.4, func() -> void: answer("back")))
			else:
				a.list.append(Acts.act(Lang.t("Признаться"), "@talk", "", 0.0, func() -> void: answer("own")))
		else:
			a.list.append(Acts.act(Lang.t("Повиниться"), "@talk", "", 0.0, func() -> void: answer("own")))
		a.list.append(Acts.act(Lang.t("Отпираться"), "@down", "", 0.0, func() -> void: answer("deny")))
		for q in a.list:
			Rank.low(q)  # на суде отвечают нарочно, а не касанием экрана
		return false
	if me.is_empty() or me.held.step == "run" or me.held.get("loose", false):
		Breakaway.offer(a)
	if me.is_empty():
		if not low.answers(a):
			penance.chores(a)
			_loot(a)
			_rations(a)
			plot.offer(a, crew())
		return false
	var h: Dictionary = me.held
	match str(h.step):
		"seize":
			a.label = Lang.t("К тебе идёт конвой")
			return tied()
		"lead":
			a.label = {"hold": Lang.t("Иди в трюм"), "mast": Lang.t("Ступай к мачте"), "rope": Lang.t("Иди, куда ведут")}[h.how]
			return tied()
		"out":
			a.label = Lang.t("Поднимайся на палубу") if h.how != "rope" else Lang.t("Тебя развязывают")
			return h.how == "rope"
		"march":
			a.label = Lang.t("Ступай к страже, к воротам острога")
			return true
		"aboard":
			a.label = Lang.t("Ступай к шлюпке")
			return true
		"toil":
			penance.options(a)
			return h.how != "rope"
		"boat":
			return true
		"run":
			a.label = Lang.t("Беги: ищут тебя")
			return false
		"in":
			if h.get("loose", false):
				a.label = Lang.t("Тихо: пока не хватились")
				return false
			a.label = ({"hold": Lang.t("Заперт в трюме"), "mast": Lang.t("Привязан к мачте"), "rope": Lang.t("Связан")}[h.how] as String) + (", " + Lang.t("ещё %s") % Court.days_left(h) if h.what == "sit" else ", " + Lang.t("ждёшь земли") if h.how != "rope" else "")
			var p := G.player
			penance.options(a)
			if h.how == "hold" and not h.has("bowl"):
				a.snack()  # своё из мешка под замком есть не мешают
			if h.has("bowl"):
				return true
			if p.rest == "":
				a.list.append(Acts.act(Lang.t("Лечь"), "bedroll", "", 0.0, func() -> void: p.settle("lie", p.global_position)))
			else:
				a.list.append(Acts.act(Lang.t("Поспать"), "bed", "", 0.0, func() -> void: G.game.sleep(null)))
				a.list.append(Acts.act(Lang.t("Встать"), "@up", "", 0.0, p.stand_up))
			a.list.append(Acts.act(Lang.t("Коротать время"), "@down", "", 0.0, idle_away))
			a.list.append(Acts.act(Lang.t("Отодвинуть засов") if h.how == "hold" else Lang.t("Распутать узел"), "rope" if h.how != "hold" else "@hand", "take", 1.1, fiddle, true))
			if _bolt > 0.0:
				a.bar = _bolt
			return true
	return false


## У общего костра в час раздачи.
func _rations(a: Acts) -> void:
	for b in G.folk.gang.list:
		if b.me and not b.squad.camp.is_empty() and (b.squad.camp.at as Vector3).distance_to(G.player.global_position) < 3.2 and G.player.rest == "":
			var m: Dictionary = b.squad.mates.filter(func(o: Dictionary) -> bool: return str(o.get("trade", "")) == "cook" and b.squad.person(o) != null).front() if b.squad.mates.any(func(o: Dictionary) -> bool: return str(o.get("trade", "")) == "cook" and b.squad.person(o) != null) else b.lead()
			Ration.offer(a, crew(), str(m.name))
			return


## У чужого груза на палубе: взять тайком или вернуть.
func _loot(a: Acts) -> void:
	var p := G.player
	if not is_instance_valid(p.deck) or p.deck.folk == "" or p.vehicle:
		return
	var t := _trip()
	if t.is_empty() or t.ship != p.deck:
		return
	var n := p.deck.get_node_or_null("cargo") as Node3D
	if n == null or n.global_position.distance_to(p.global_position) > 2.4:
		return
	var o := _open(key(t), "steal")
	if not o.is_empty() and o.saw == "":
		for id: String in o.got:
			if p.bag.count(id) >= int(o.got[id]):
				a.list.append(Acts.act(Lang.t("Вернуть в груз: %s") % Lang.low(Items.title(id)), id, "put", 0.6, func() -> void:
					var k := int(o.got.get(id, 0))
					if k > 0 and p.bag.take(id, k):
						_restore({"trip": t}, id, k)
						_return(key(t), id, k)))
				break
	for id: String in (t.load as Dictionary).keys().slice(0, 3):
		if int(t.load[id]) > 0 and Items.has(id):
			a.list.append(Acts.act(Lang.t("Взять тайком: %s") % Lang.low(Items.title(id)), id, "take", 0.9, func() -> void: pilfer(t, id, 3)))
			Rank.small(a.list[-1])


## Связаны ли сейчас руки.
func tied() -> bool:
	if Breaker.bound() or G.folk.jail.bound() or G.folk.trial.now.get("bind", false) and str(G.folk.trial.now.stage) == "lead":
		return true
	if me.is_empty() or me.held.get("loose", false):
		return false
	if me.held.get("free", false):
		return false
	return me.held.how == "rope" and me.held.step in ["lead", "in", "march", "walk", "aboard"] or me.held.how == "mast" and me.held.step == "in" or me.held.has("camp") and me.held.step == "boat"


## Перед шагом игрока: привязанный не ходит, связанный не прыгает.
func curb(p: Player) -> void:
	if Breaker.bound():
		p.want_jump = false
		p.want_run = false
		return
	if me.is_empty() or me.held.get("loose", false):
		return
	if tied():
		p.want_jump = false
		p.want_run = false
	if me.held.step == "in" and me.held.how != "hold" and not me.held.get("free", false):
		if p.rest == "":
			p.stick = Vector2.ZERO


## После шага: из-за решётки и от мачты не уйти.
func pin(p: Player) -> void:
	if me.is_empty() or me.held.step != "in" or me.held.get("loose", false):
		return
	var s := squad()
	if s == null:
		return
	if me.held.how == "rope":
		if _held_at == Vector3.INF or not me.held.has("pin"):
			_held_at = p.global_position
			me.held.pin = true
		if me.held.get("free", false):
			return
		var d := (p.global_position - _held_at) * Vector3(1, 0, 1)
		if d.length() > 2.6:
			_held_at = p.global_position  # развязали поесть, и он пересел
		elif d.length() > 0.25:
			var to := _held_at + d.normalized() * 0.25
			p.global_position = Vector3(to.x, p.global_position.y, to.z)
		return
	if not is_instance_valid(s.vessel):
		return
	var o := Convoy.cell(s.vessel)
	var l := s.vessel.global_transform.affine_inverse() * p.global_position
	var r := 0.40 if o.how == "hold" else 0.12
	var c: Vector3 = o.at
	var q := Vector3(clampf(l.x, c.x - r, c.x + r), clampf(l.y, c.y - 0.05, c.y + 1.2), clampf(l.z, c.z - r, c.z + r))
	if q != l:
		p.global_position = s.vessel.global_transform * q


## Метка у места, куда велено идти: кольцо на полу и стрелка над ним, видно и сквозь палубу.
func _point(dt: float) -> void:
	var s := squad()
	var to := Vector3.INF
	if not me.is_empty() and s and me.held.step in ["lead", "out", "march", "toil", "aboard"]:
		to = s.court.convoy.goal(me)
	elif not penance.duty.is_empty():
		to = penance.spot()
	if to == Vector3.INF:
		if _mark:
			_mark.queue_free()
			_mark = null
		return
	if _mark == null:
		_mark = Node3D.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.78, 0.30, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = true
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.42
		t.outer_radius = 0.48
		t.rings = 28
		t.ring_segments = 6
		ring.mesh = t
		var cone := MeshInstance3D.new()
		var k := CylinderMesh.new()
		k.top_radius = 0.13
		k.bottom_radius = 0.0
		k.height = 0.26
		k.radial_segments = 4
		cone.mesh = k
		cone.name = "cone"
		for n: MeshInstance3D in [ring, cone]:
			n.material_override = m
			Shade.cast(n, false)
			_mark.add_child(n)
		_mark.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		G.folk.add_child(_mark)
	_mark.global_position = to + Vector3(0, 0.05, 0)
	var c := _mark.get_node("cone") as Node3D
	c.position.y = 1.25 + sin(Time.get_ticks_msec() * 0.004) * 0.10
	c.rotate_y(dt * 1.5)


## Старший идёт говорить с игроком. Пусто - занят своим. Зовётся и с суши, и с палубы: см. Court.
func lead(b: Mate, q: Person) -> Array:
	if talk.is_empty() or talk.small or not is_same(talk.crew.get("s"), b.s) or not is_same(b.m, b.s.mates[0]):
		return []
	var v := Brain.to(q, G.player.global_position)
	if v.length() > 2.0:
		q.state = "walk"
		return [v.normalized(), 2.6 if v.length() > 6.0 else 1.7]
	q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), q.lag(0.15))
	q.state = "idle"
	return [Vector3.ZERO, 0.0]


# --- команда судна


## Моряков чужого судна Convoy видит отрядом: у каждого запись, а ходить по палубе и трапам они умеют как свои.
class Company:
	var c: Culprit
	var trip: Dictionary
	var ship: Vehicle
	var squad := Squad.new()
	var was := {}  # чей был разум: запись -> [человек, прежний разум]

	static func make(of: Culprit, t: Dictionary) -> Company:
		var men: Array = (G.folk.harbor._men.get(t.id, []) as Array).filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Harbor.Hand)
		if men.is_empty():
			return null
		var o := Company.new()
		o.c = of
		o.trip = t
		o.ship = t.ship
		o.squad.host = o
		o.squad.sea = true
		o.squad.vessel = t.ship
		for i in men.size():
			var q: Person = men[i]
			var h := q.brain as Harbor.Hand
			var m := {"village": t.from, "index": q.index, "name": q.pname, "trade": "", "role": "helm" if i == 0 else "cook" if i == men.size() - 1 and men.size() > 2 else "guard" if i == 1 else "sail", "job": "own", "work": "fisher", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(q.global_position), "post": G.arr(q.global_position), "since": G.sky.time, "near": G.sky.time}
			o.squad.mates.append(m)
			o.was[q] = h
			var b := Post.new()
			b.m = m
			b.s = o.squad
			b.ship = t.ship
			b.old = h
			b.ghost = true
			b.base = h.at
			b.post = {"at": h.at, "yaw": 0.0}
			q.brain = b
		return o

	func alive() -> bool:
		return is_instance_valid(ship) and not ship.lost and not ship.sunk and not trip.get("foe", false) and G.folk.harbor._men.has(trip.id)

	## Все возвращаются к прежней службе.
	func close() -> void:
		squad.court.runs_clear()
		trip.erase("stop")
		for l: Variant in squad.boats.duplicate():
			if is_instance_valid(l):
				(l as Lighter)._drop()
		for q: Variant in was:
			if not is_instance_valid(q) or not (q as Person).brain is Post:
				continue
			var b := (q as Person).brain as Post
			(was[q] as Harbor.Hand).at = b.post.at if not b.post.is_empty() else b.base
			(was[q] as Harbor.Hand).done = b.done
			(q as Person).brain = was[q]
			(q as Person).tied = false
			(q as Person).tray = false
			if (q as Person).state == "sleep":
				(q as Person)._get_up()
			(q as Person).state = "idle"
		was.clear()
		squad.mates.clear()
		squad.host = null

	func label(q: Person, m: Dictionary) -> String:
		return "%s, %s" % [q.pname, Lang.t("капитан") if is_same(m, squad.mates[0]) else Lang.t("матрос")]

	func options(_a: Acts, _q: Person, _m: Dictionary) -> bool:
		return true

	func hurt(q: Person, _m: Dictionary) -> void:
		if q.hp <= 0.0 or not c.hit(Culprit.key(trip)):
			trip.foe = true
			q.dead = q.hp <= 0.0
			c.clear()
			c._dismiss()
			if q.dead:
				G.folk.harbor.slain.call_deferred(trip, ship)


## Матрос на время разбора и караула: слушает стражу, а свободный возвращается на своё место.
class Post extends Mate:
	var old: Harbor.Hand
	var base := Vector3.ZERO

	func _aboard(q: Person, dt: float) -> Array:
		if post.is_empty():
			post = {"at": base, "yaw": 0.0}
			_goal = {}
		q.ride(ship)
		q.global_position = ship.global_transform * (post.at as Vector3)
		q._yaw = ship.global_rotation.y + float(post.yaw)
		q.velocity = Vector3.ZERO
		q.collision_layer = G.LAYER_BODY if q.global_position.distance_to(G.player.global_position) < 14.0 else 0
		stride = 0.0
		tool = ""
		task = ""
		var c := G.folk.culprit
		if not c.talk.is_empty() and is_same(m, s.mates[0]) and G.player.deck == ship:
			# К игроку по палубе и трапам, но не вплотную.
			var o := ship.global_transform.affine_inverse() * G.player.global_position
			if (post.at as Vector3).distance_to(o) > 2.0:
				_walk(q, {"at": o, "yaw": 0.0}, dt * 1.2)
			else:
				_goal = {}
				_path = []
				stride = 0.0
				q.state = "idle"
				post.yaw = lerp_angle(float(post.yaw), atan2(post.at.x - o.x, post.at.z - o.z), 1.0 - exp(-dt * 6.0))
			return [Vector3.ZERO, 0.0]
		if s.court.aboard(self, q, dt):
			return [Vector3.ZERO, 0.0]
		if _walk(q, {"at": base, "yaw": 0.0}, dt):
			stride = 0.0
			q.state = "idle"
			if m.role == "helm" and trip_moves():
				q.state = "work"
				task = "helm"
		return [Vector3.ZERO, 0.0]

	func trip_moves() -> bool:
		return old != null and old.trip.leg in ["out", "home"]


# --- сохранение


func save() -> Dictionary:
	# Разговор со старшим не дописан до конца: после загрузки он подойдёт с тем же делом снова.
	var open := cases.duplicate(true)
	if not talk.is_empty():
		open.append((talk.case as Dictionary).duplicate(true))
	return {"me": me.duplicate(true), "at": at, "book": book.duplicate(true), "cases": open, "watch": watch.duplicate(), "fed": fed.duplicate(), "pal": pal.save() if pal else {}, "pin": G.arr(_held_at) if _held_at != Vector3.INF else []}


func restore(d: Dictionary) -> void:
	me = d.get("me", {})
	at = d.get("at", "")
	book = d.get("book", {})
	cases = d.get("cases", [])
	watch = d.get("watch", {})
	fed = d.get("fed", {})
	pal = null
	_pal_was = d.get("pal", {})
	_held_at = G.vec(d.pin) if not (d.get("pin", []) as Array).is_empty() else Vector3.INF
	talk = {}
	firm = null
	_step = ""
	if not me.is_empty() and not me.held.step in ["in", "seize"]:
		me.held.step = "in" if me.held.step in ["boat", "march", "part", "out", "toil", "aboard"] else "seize"
	if not me.is_empty():
		me.held.erase("bowl")
		me.held.erase("free")
