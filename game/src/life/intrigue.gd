class_name Intrigue
extends RefCounted
## Что рядовой может против плохого старшего: рассказать команде, чему сам был свидетель, накормить людей, подговорить недовольного,
## подбросить старшему вещь из общего запаса и предложить выборы. Верят тому, кому доверяют; пустых слов не прощают, а кого
## поймали на подговоре или с уликой в руках, того судят.

const HEARD := 4.0  # с таким доверием верят на слово
const FRESH := 1.5  # суток помнит, что видел
const SEE := 26.0

var c: Culprit
var saw: Dictionary = {}  # что застал за старшим: {at, what, t}
var _done := {}  # с кем и о чём сегодня уже говорил
var bait: Dictionary = {}  # подброшено: {at, id, n, t}


func _init(of: Culprit) -> void:
	c = of


## Старший что-то сделал: видел ли это игрок. Зовёт Temper.act.
func spot(s: Squad, m: Dictionary, what: String) -> void:
	var k := c.crew()
	if k.is_empty() or k.get("s") != s or not Temper.DEEDS.has(what) or float(Temper.DEEDS[what].k) <= 0.0:
		return
	var q := s.person(m)
	if q == null or q.global_position.distance_to(G.player.global_position) > SEE or G.player.asleep:
		return
	saw = {"at": k.at, "what": what, "t": G.sky.time}
	G.say(Lang.t("Ты видел: %s") % Temper.DEEDS[what].w)


## Каков дух у этих людей к своему старшему.
static func air(k: Dictionary) -> float:
	return Regard.spirit(k.s) if k.has("band") else float(k.trip.get("air", 0.6))


static func _blame(k: Dictionary, what: String, by: String, n: float) -> void:
	if k.has("band"):
		Court.seen(k.s, what, by, n)
	elif k.has("trip"):
		k.trip.air = clampf(float(k.trip.get("air", 0.6)) - float(Temper.DEEDS[what].k) * n, -1.0, 1.0)


func _once(key: String) -> bool:
	if int(_done.get(key, -1)) == G.sky.day():
		return false
	if _done.size() > 40:
		_done.clear()
	_done[key] = G.sky.day()
	return true


# --- разговор


## Кнопки в разговоре с простым человеком команды. boss - говорят с самим старшим.
func options(a: Acts, k: Dictionary, q: Person, boss: bool) -> void:
	if k.is_empty() or boss or not c.me.is_empty():
		return
	if saw.get("at", "") == k.at and G.sky.time - float(saw.t) < FRESH:
		a.list.append(Acts.act(Lang.t("Рассказать: %s") % Temper.DEEDS[saw.what].w, "@talk", "", 0.0, func() -> void: tell(k, q)))
	var bite := G.player.bag.hand()
	if not bite.is_empty() and str(bite.id) in Squad.EAT and k.has("band"):
		a.list.append(Acts.act(Lang.t("Угостить: %s") % Lang.low(Items.title(bite.id)), bite.id, "put", 0.4, func() -> void: feed(k, q)))
	if air(k) < 0.35:
		a.list.append(Acts.act(Lang.t("Подговорить против старшего"), "@talk", "", 0.0, func() -> void: incite(k, q)))
		a.list.append(Acts.act(Lang.t("Предложить выборы"), "@talk", "", 0.0, func() -> void: vote(k, q)))


## Рассказал, что видел сам. Верят, если доверяют или если тут есть второй свидетель.
func tell(k: Dictionary, q: Person) -> void:
	var what: String = saw.get("what", "")
	saw = {}
	if what == "":
		return
	var other: bool = k.has("band") and (k.s as Squad).court.around((k.s as Squad).mates[0]).size() > 2 and G.rng.randf() < 0.35
	if Underdog.trust(k) >= HEARD or other:
		_blame(k, what, Lang.t("Новенький"), 0.8)
		Underdog.raise(k, 1.0)
		G.say(Lang.t("%s: и я такое замечал. Ну, старшой...") % q.pname if other else Lang.t("%s: тебе верю. Надо людям сказать") % q.pname, "ok")
	else:
		Underdog.raise(k, -1.0)
		G.say(Lang.t("%s: без году неделя у нас, а уже на старшего наговариваешь") % q.pname, "bad")


## Накормил человека из своего мешка.
func feed(k: Dictionary, q: Person) -> void:
	var id: String = G.player.bag.hand().get("id", "")
	if not id in Squad.EAT or not G.player.bag.take(id, 1):
		return
	q.dine(10.0, id)
	if q.brain is Mate:
		(q.brain as Mate).m.fed = G.sky.time
		(q.brain as Mate)._rest = 10.0
	c.low.worked(k)
	if _once("feed" + str(k.at)):
		Underdog.raise(k, 1.0)
		G.say(Lang.t("%s: вот спасибо. Свой человек, не то что некоторые") % q.pname, "ok")
	else:
		G.say(Lang.t("%s: спасибо") % q.pname, "ok")


## Подговорить можно того, кто и сам недоволен. Довольный донесёт.
func incite(k: Dictionary, q: Person) -> void:
	if not _once("incite%s%s" % [k.at, q.pname]):
		G.say(Lang.t("%s: говорили уже. Дай подумать") % q.pname)
		return
	var t := Underdog.trust(k)
	var low := clampf(0.35 - air(k), 0.0, 1.0)
	var x := G.rng.randf()
	if x < clampf(0.15 + low * 0.7 + t * 0.05, 0.1, 0.9):
		_blame(k, "stint", "", 0.7)
		G.say(Lang.t("%s: и мне он поперёк горла. Скажу своим") % q.pname, "ok")
	elif x > 0.72:
		G.say(Lang.t("%s: ты это мне брось. Старшему скажу") % q.pname, "bad")
		c.charge(k.at, "incite", q.pname)
	else:
		G.say(Lang.t("%s: не моё это дело") % q.pname)


## Выборы: люди решают, кому верят больше. Поверят игроку - старшим станет он.
func vote(k: Dictionary, q: Person) -> void:
	if not _once("vote" + str(k.at)):
		G.say(Lang.t("%s: сегодня уже решали") % q.pname)
		return
	if air(k) > 0.05:
		Underdog.raise(k, -1.0)
		G.say(Lang.t("%s: нас и этот устраивает. Не мути воду") % q.pname, "bad")
		return
	if k.has("band"):
		var new := Court.vote(k.s)
		if new.has("me"):
			G.say(Lang.t("Выбрали тебя! Теперь это твой отряд"), "ok")
	else:
		k.trip.cap_no = int(k.trip.get("cap_no", 0)) + 1
		k.trip.air = 0.4
		G.say(Lang.t("Команда выбрала другого капитана: %s") % ", ".join(Temper.skipper(k.trip).map(func(t: String) -> String: return Temper.TRAITS[t])), "ok")


# --- улика


## Рядом с местом старшего, с чужой вещью в руке: подбросить.
func offer(a: Acts, k: Dictionary) -> void:
	if k.is_empty() or not k.has("band") or not bait.is_empty():
		return
	var s: Squad = k.s
	var st := G.player.bag.hand()
	if st.is_empty() or s.mates.is_empty() or Cargo.is_cargo(st.id) or c._open(k.at, "steal").is_empty() or not (c._open(k.at, "steal").got as Dictionary).has(st.id):
		return
	var bed := s.bed_of(s.mates[0]) if not s.camp.is_empty() else null
	var at := bed.xf.origin if bed else Vector3.INF
	if at == Vector3.INF or at.distance_to(G.player.global_position) > 2.2:
		return
	a.list.append(Acts.act(Lang.t("Подбросить старшему: %s") % Lang.low(Items.title(st.id)), st.id, "put", 1.2, func() -> void: plant(k, st.id)))


func plant(k: Dictionary, id: String) -> void:
	var o := c._open(k.at, "steal")
	if o.is_empty() or not G.player.bag.take(id, 1):
		return
	var q := c.witness(c._men(k), 11.0)
	if q:
		c._caught(o, q)
		c.cases.erase(o)
		c.charge(k.at, "incite", q.pname)
		G.say(Lang.t("%s: ты что это старшему подкладываешь? А ну стой!") % q.pname, "bad")
		return
	c.cases.erase(o)  # пропажу спишут на него
	bait = {"at": k.at, "id": id, "t": G.sky.time + G.rng.randf_range(0.10, 0.30)}
	G.say(Lang.t("Подложил. Найдут - спросят с него"))


## Находят утром: дух к старшему падает.
func tick(k: Dictionary) -> void:
	if bait.is_empty() or G.sky.time < float(bait.t):
		return
	if k.get("at", "") != bait.at:
		bait = {}
		return
	if G.sky.is_night():
		return
	G.say(Lang.t("Под лежанкой старшего нашли пропажу: %s") % Lang.low(Items.title(bait.id)), "bad")
	_blame(k, "skim", "", 1.3)
	(k.s as Squad).add(bait.id, 1)
	bait = {}


# --- передать старшинство


## Уйти с поста по своей воле. m - кому отдать; остаться рядовым (stay) или уйти одному. sure - уже переспросили. Возвращает ответ.
static func hand_over(s: Squad, m: Dictionary, stay := true) -> String:
	if s.host or m.is_empty() or m.has("held") or m.get("out", false):
		return Lang.t("Ему старшинство не передать")
	if s.loan != "":
		return Lang.t("Судно и люди деревенские: верни их деревне, а не передавай")
	var mut := s.court.mutiny
	if mut.stage >= 3 or not mut.riot.is_empty():
		return Lang.t("Сейчас не до того: люди ждут ответа")
	if s.sea and is_instance_valid(s.vessel):
		return _hand_ship(s, m, stay)
	var men := s.mates.filter(func(o: Dictionary) -> bool: return not o.has("held") and not o.get("out", false))
	var took := s.store.duplicate()
	s.store = {}
	var b := mut._own_camp(men, m, took, s.known.keys())
	b.me = stay
	b.trust = 4
	b.worked = G.sky.time
	b.move = G.sky.time + 1.2
	G.say(Lang.t("%s теперь старший. Ты в отряде как все: дело даст он") % m.name if stay else Lang.t("%s теперь старший. Ты уходишь один, они остаются жить своей жизнью") % m.name, "ok")
	return ""


## Судно переходит к новому капитану и дальше ходит по портам, как всякое другое.
static func _hand_ship(s: Squad, m: Dictionary, stay: bool) -> String:
	var v := s.vessel
	var home: Dictionary = G.folk.villages.get(m.get("village", ""), {})
	var ports := G.folk.around(v.global_position, 6, true).filter(func(w: Dictionary) -> bool: return not w.has("empty") and G.folk._shore(w))
	if not home.is_empty() and G.folk._shore(home):
		ports.erase(home)
		ports.push_front(home)
	if s.ashore or not s.boats.is_empty():
		return Lang.t("Сперва собери всех на борту")
	var was := v.folk
	var ok := false
	for i in range(1, ports.size()):
		v.folk = ports[0].id
		if G.folk.harbor.set_out(ports[0], ports[i], v):
			ok = true
			break
	if not ok:
		v.folk = was
		return Lang.t("Идти им некуда: рядом нет деревень с берегом. Подойди ближе к порту")
	var t: Dictionary = G.folk.harbor.trips[-1]
	t.hired = stay
	t.faith = 3.0
	for o: Dictionary in s.mates:
		var q := s.person(o)
		if q:
			G.folk.people.erase(q)
			q.queue_free()
	s.court.runs_clear()
	s.mates.clear()
	s.rest.clear()
	s.vessel = null
	s._vessel_at = Vector3.INF
	s.go = false
	v.moored = true
	G.say(Lang.t("%s теперь капитан. Ты на судне простой матрос") % m.name if stay else Lang.t("%s теперь капитан. Судно уходит с ними, а ты сходишь") % m.name, "ok")
	return ""
