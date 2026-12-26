class_name Elder
extends RefCounted
## Игрок в своей деревне. Житель: дом, паёк, общий запас и своя доля дел. Староста, а в городе голова: его выбирают на сходе, он
## решает, что строить, что запасать и с кем торговать, а люди исполняют. Доверие к нему тает от голода, жадности и проигранных
## войн, и тогда его снимают. Уйти с поста и уехать можно всегда. Запись одна: жить можно только в одной деревне.

const JOIN := 25  # с таким именем принимают в жители
const NEED: Array = [[60, 3.0, 40.0], [70, 4.0, 60.0], [80, 5.0, 90.0]]  # деревня, городок, город: имя, суток прожить, вклад
const DUE := 3.0  # раз во столько суток смотрят, помогал ли своим
const SHARE := 6.0  # столько дела ждут за это время
const REST := 2.0  # не выбрали - раньше второй раз сход не соберут
const DOLE := 9.0  # на столько монет добра в день можно взять из общего
const GREED := 14.0  # а старосте прощают столько
const LOW := 40.0  # ниже этого доверия требуют перемен: то же, что Temper.LOW у отрядов
const POINT := 75.0  # столько очков доверия в единице общего духа, см. Temper.spirit
const GRACE := 2.0  # суток на то, чтобы исправиться
const NEAR := 200.0  # дальше этого деревней не покомандуешь
const LINE := 3  # столько приказов на стройку ждут очереди

var me: Dictionary = {}  # {v, since, work - весь вклад, share - с последней проверки, due, slack, home, own, head, post, news, ...}
var moot: Moot = null
var steward := Steward.new()
var ties := Ties.new()
var law := Law.new()
var voyage := Voyage.new()
var _t := 1.0


# --- кто есть кто


static func size(v: Dictionary) -> int:
	return 2 if v.get("city", false) else 1 if v.get("town", false) else 0


static func post(v: Dictionary) -> String:
	return Lang.t("староста") if size(v) == 0 else Lang.t("голова города")


func lives(v: Dictionary) -> bool:
	return not me.is_empty() and me.v == v.get("id", "")


func heads(v: Dictionary) -> bool:
	return lives(v) and me.get("head", false)


func village() -> Dictionary:
	return G.folk.villages.get(me.get("v", ""), {})


## Деревня под рукой у старосты: в ней и рядом приказы слышат сразу.
func near(v: Dictionary) -> bool:
	return minf(G.flat(v.p).distance_to(G.flat(G.player.global_position)), Beach.near(v, G.player.global_position)) < NEAR


## Старший деревни, номер среди жителей: он постоянный, пока не ушёл и не погиб. Меньше нуля - никого.
static func chief(v: Dictionary) -> int:
	if v.is_empty() or v.has("empty") or int(v.get("pop", 0)) < 1:
		return -1
	if not v.has("chief") or not Kin.of(v).any(func(r: Dictionary) -> bool: return int(r.i) == int(v.chief)):
		v.chief = _pick(v)
	return int(v.chief)


## Нулевой торгует, ему не до того: старшим зовут кого-то из первых за ним.
static func _pick(v: Dictionary, but := -1) -> int:
	var list := Kin.ids(v)
	if list.is_empty():
		return -1
	var some := list.slice(1, 5).filter(func(i: int) -> bool: return i != but)
	return int(some[absi(hash([v.id, "chief", but])) % some.size()]) if not some.is_empty() else list[0]


## Человек с этим номером, если он сейчас на виду.
static func person(v: Dictionary, i: int) -> Person:
	for q in G.folk.people:
		if is_instance_valid(q) and q.index == i and not q.guest and not q.kid and not q.dead and is_same(q.village, v):
			return q
	return null


static func name_at(v: Dictionary, i: int) -> String:
	var q := person(v, i)
	if q:
		return q.pname
	return Person.name_of(v, i)


func is_chief(q: Person) -> bool:
	return q != null and not q.guest and not q.kid and not heads(q.village) and q.index == chief(q.village)


## Чем человек отличается от прочих: староста, а при игроке-старосте - его заместитель.
func rank(q: Person) -> String:
	if q.guest or q.kid or q.brain != null and not q.brain is Moot.Voter and not q.brain is Herald:
		return ""
	if is_chief(q):
		return post(q.village)
	return Lang.t("заместитель старосты") if heads(q.village) and q.index == int(me.get("deputy", -1)) else ""


## Как подписать игрока рядом с именем деревни.
func tag(v: Dictionary) -> String:
	return "" if not lives(v) else Lang.t(", ты %s") % post(v) if me.head else Lang.t(", ты житель")


# --- житель


## Почему не примут. Пусто - примут.
func why_not_join(v: Dictionary) -> String:
	if lives(v):
		return Lang.t("Ты и так наш")
	if v.has("banned") or v.has("wanted"):
		return Lang.t("После того, что ты натворил? Нет")
	if G.folk.grudge.shuns(v):
		return Lang.t("С друзьями наших врагов под одной крышей не живём")
	if int(v.rep) < JOIN:
		return Lang.t("Мы тебя мало знаем. Помоги деревне делом, тогда поговорим")
	if not me.is_empty():
		var old := village()
		return Lang.t("Ты уже живёшь в деревне %s. Сперва попрощайся там") % old.get("name", "?")
	if v.has("ebb"):
		return Lang.t("У нас самих люди уходят. Не место это для новой жизни")
	return ""


func join(v: Dictionary) -> String:
	var no := why_not_join(v)
	if no != "":
		return no
	me = {"v": v.id, "since": G.sky.time, "work": 0.0, "share": 0.0, "due": G.sky.time + DUE, "slack": 0, "home": [], "own": false, "head": false, "post": 0.0,
		"news": [], "queue": [], "focus": "even", "norm": 4, "took": [G.sky.day(), 0.0], "last": G.sky.time}
	_house(v)
	G.snd.ui("learn")
	if me.home.is_empty():
		return Lang.t("Живи с нами! Пустого дома сейчас нет, поставим тебе новый, а пока ночуй у огня")
	return Lang.t("Живи с нами! Твой дом тебя и ждал") if me.own else Lang.t("Живи с нами! Дом для тебя есть, он пустует. Идёт на %s отсюда, метров %d") % [TalkScreen.side(G.vec(me.home) - (v.fire as Vector3)), maxi(1, roundi(G.flat(G.vec(me.home)).distance_to(G.flat(v.fire))))]


## Где жить: свой построенный дом, пустующий, а если людям не тесно - освобождают крайний. Нет ни одного - закладывают новый.
func _house(v: Dictionary) -> void:
	var own := G.folk.deeds.find(v)
	if not own.is_empty():
		_settle(own.at, true)
		return
	var all := G.folk.dwellings(v)
	for i in range(all.size() - 1, -1, -1):
		if _tenants(v, all[i]).is_empty():
			_settle((all[i] as Vector3) + Vector3(0, 0.4, 0), false)
			return
	if all.size() > 1 and all.size() * 3 >= int(v.pop) + 1:
		var last: Vector3 = all[-1]
		var i := 0
		for q in _tenants(v, last):
			q.home = (all[i % (all.size() - 1)] as Vector3) + Vector3(0, 0.4, 0)
			i += 1
		_settle(last + Vector3(0, 0.4, 0), false)
		return
	if not v.get("want") is String:
		v.want = "house"


func _settle(at: Vector3, own: bool) -> void:
	me.home = G.arr(at)
	me.own = own
	if G.player.home == Vector3.INF:
		G.player.home = at


static func _tenants(v: Dictionary, at: Vector3) -> Array[Person]:
	var out: Array[Person] = []
	for q in G.folk.people:
		if is_instance_valid(q) and not q.guest and is_same(q.village, v) and G.flat(q.home - at).length() < 0.8 and absf(q.home.y - at.y) < 1.2:
			out.append(q)
	return out


## Дома, где селятся сами жители: дом игрока не занимают.
func vacant(v: Dictionary, list: Array) -> Array:
	if not lives(v) or me.home.is_empty() or list.size() < 2:
		return list
	var at := G.vec(me.home)
	return list.filter(func(p: Vector3) -> bool: return G.flat(p - at).length() > 0.8 or absf(p.y - at.y) > 1.2)


## У себя ли он в этом доме: туда жильцы присматривать не приходят.
func at_home(p: Vector3) -> bool:
	return voyage.at_home(p) or not me.is_empty() and not me.home.is_empty() and G.vec(me.home).distance_to(p) < 5.5


## Новый дом готов: если игрок ночует у огня, это его дом.
func built(v: Dictionary, k: String) -> void:
	if not lives(v):
		return
	if me.home.is_empty() and k in ["house", "rich"] and not (v.plots as Array).is_empty():
		var all := G.folk.dwellings(v)
		if not all.is_empty():
			_settle((all[-1] as Vector3) + Vector3(0, 0.4, 0), false)
			note(Lang.t("Дом для тебя готов"), "ok")
	if heads(v):
		feel(Lang.t("построили, что задумали"), 3.0)


## Помощь деревне идёт в общий счёт: по нему судят, свой человек или нахлебник, и стоит ли выбирать его старшим.
func credit(v: Dictionary, k: float) -> void:
	if lives(v) and k > 0.0:
		me.work = float(me.work) + k
		me.share = float(me.share) + k


## Паёк с общего стола, раз в день.
func ration(v: Dictionary) -> String:
	if int(me.get("ate", -1)) == G.sky.day():
		return Lang.t("Сегодня ты своё уже получил. Завтра приходи")
	if Larder.days(v) < 1.0:
		return Lang.t("Самим есть нечего. Потерпи вместе с нами")
	me.ate = G.sky.day()
	var id: String = "bread" if Larder.days(v) < 4.0 else (["bread", "cheese", "fish_smoked", "meat_smoked"] as Array)[(G.sky.day() + int(me.since)) % 4]
	Larder.add(v, -2.0 * Larder.worth(id))
	G.player.bag.gain({"id": id, "n": 2})
	return Lang.t("Держи, это твоя доля: %s, 2 шт") % Lang.low(Items.title(id))


## Взять из общего запаса. Жителю дают понемногу, старосту никто не остановит, но всё видят. Пусто - взял.
func take(v: Dictionary, id: String, n := 1) -> String:
	if not lives(v) or int(v.stock.get(id, 0)) < n:
		return Lang.t("Этого в запасе нет")
	var had := float(me.took[1]) if int(me.took[0]) == G.sky.day() else 0.0
	var cost := float(maxi(1, Folk.price(id)) * n)
	if not me.head and (had > 0.0 and had + cost > DOLE or cost > DOLE * 2.0):
		return Lang.t("Хватит на сегодня: запас общий") if had > 0.0 else Lang.t("Вещь дорогая, даром не отдадим")
	if me.head:
		_mark(v, id, n)
	v.stock[id] = int(v.stock[id]) - n
	G.player.bag.gain({"id": id, "n": n})
	me.took = [G.sky.day(), had + cost]
	if me.head and had + cost > GREED:
		feel(Lang.t("гребёшь общее себе"), -(had + cost - maxf(GREED, had)) / 9.0)
	return ""


## Положить своё в общий запас.
func put(v: Dictionary, id: String, n: int) -> void:
	if not G.player.bag.take(id, n):
		return
	v.stock[id] = int(v.stock.get(id, 0)) + n
	returned(id, n)
	n = int(G.folk.outcry.honest(v, id, n))
	G.folk.thanks(v, minf(6.0, 0.12 * Folk.price(id) * n), "stuff")


## Уехать: дом отдают другим, имя остаётся.
func leave() -> void:
	var v := village()
	if me.is_empty():
		return
	if me.head:
		step_down(true)
	if not me.own and G.player.home != Vector3.INF and at_home(G.player.home):
		G.player.home = Vector3.INF
	if moot:
		moot.cancel()
	me = {}
	if not v.is_empty():
		G.say(Lang.t("%s: счастливой дороги. Заходи, как свой") % v.name, "ok")


# --- пост


## Почему сход не соберут. Пусто - можно.
func why_not_run(v: Dictionary) -> String:
	if not lives(v):
		return Lang.t("Сперва поживи с нами")
	if me.head:
		return Lang.t("Ты и так старший")
	var n: Array = NEED[size(v)]
	var lived := G.sky.time - float(me.since)
	if lived < float(n[1]):
		var left := ceili(float(n[1]) - lived)
		return Lang.t("Ты здесь без году неделя. Поживи ещё %d %s") % [left, G.plural(left, Lang.t("день"), Lang.t("дня"), Lang.t("дней"))]
	if int(v.rep) < int(n[0]):
		return Lang.t("Не все тебе верят. Сделай для людей больше")
	if float(me.work) < float(n[2]):
		return Lang.t("Дел твоих пока мало: принеси еды, леса, помоги со стройкой")
	if G.sky.time - float(me.get("lost", -99.0)) < REST:
		return Lang.t("Сход недавно решил. Дай людям передумать")
	if moot:
		return Lang.t("Сход уже собирается")
	if G.sky.hour() < 7.0 or G.sky.hour() > 19.0 or Folk.storm():
		return Lang.t("Сход собирают днём и в хорошую погоду")
	return ""


## Насколько довольны прежним старостой, 0..100: сыты ли, мирно ли живут.
static func chief_trust(v: Dictionary) -> float:
	var d := Larder.days(v)
	var k := 45.0 + float(absi(hash([v.id, "ct", chief(v)])) % 25)
	k += 8.0 if d > 3.5 else -26.0 if d < 0.9 else -10.0 if d < 1.8 else 0.0
	k += 30.0 * Temper.spirit(v)
	k -= 14.0 if v.has("lord") else 0.0
	for w: Dictionary in G.folk.war.wars:
		k -= 7.0 if w.a == v.id or w.b == v.id else 0.0
	return clampf(k, 0.0, 100.0)


## Стоит ли этот житель за игрока. Обиженный - никогда, а остальных убеждают имя, дела и промахи прежнего старосты.
func backs(v: Dictionary, i: int) -> bool:
	if (v.get("feuds", []) as Array).any(func(f: Dictionary) -> bool: return int(f.get("i", -1)) == i):
		return false
	# Всех не убедить: в каждой деревне найдётся кто-то против, как и кто-то за.
	return 0.5 + (float(absi(hash([v.id, i, "mind"])) % 1000) / 1000.0 - 0.5) * 0.75 < clampf(_pull(v), 0.18, 0.82)


func _pull(v: Dictionary) -> float:
	if me.get("head", false):
		return 0.5 + (trust() - 48.0) / 80.0
	var n: Array = NEED[size(v)]
	return 0.46 + (int(v.rep) - int(n[0])) / 70.0 + clampf((float(me.get("work", 0.0)) - float(n[2])) / 220.0, 0.0, 0.18) + (54.0 - chief_trust(v)) / 150.0


## Доля голосов за: чтобы заранее знать, стоит ли.
func hope(v: Dictionary) -> float:
	var all := Kin.voters(v)
	var k := 0
	for i in all:
		k += 1 if backs(v, i) else 0
	return float(k) / maxi(1, all.size())


static func hope_word(k: float) -> String:
	return Lang.t("скорее выберут") if k > 0.65 else Lang.t("могут выбрать") if k > 0.5 else Lang.t("вряд ли выберут")


## Созвать сход у огня.
func run(v: Dictionary) -> String:
	var no := why_not_run(v)
	if no != "":
		return no
	moot = Moot.new()
	moot.start(v, "elect", func(yes: bool) -> void:
		moot = null
		if not lives(v):
			return
		if yes:
			_win(v)
		else:
			me.lost = G.sky.time
			G.say(Lang.t("%s: старший остаётся прежний, %s") % [v.name, name_at(v, chief(v))], "bad"))
	return ""


func _win(v: Dictionary) -> void:
	me.head = true
	me.post = G.sky.time
	v.moods = []
	me.queue = []
	me.last = G.sky.time
	me.day = G.sky.day()
	me.deputy = chief(v)
	me.erase("ask")
	G.snd.ui("learn")
	G.say(Lang.t("%s: теперь ты %s. Дела решают в разговоре с любым из своих") % [v.name, post(v)], "ok")


## Сложить полномочия: старшим снова становится кто-то из своих, а игрок остаётся жителем.
func step_down(quiet := false) -> void:
	var v := village()
	if v.is_empty() or not me.head:
		return
	me.head = false
	me.queue = []
	me.erase("ask")
	var new := Court.vote(v, {"me": true})
	v.chief = int(new.get("index", _pick(v)))
	if not quiet:
		G.say(Lang.t("%s: ты сложил полномочия. Старшим выбрали другого: %s") % [v.name, name_at(v, chief(v))], "ok")


## Снимают на сходе. Кого терпят - остаётся жителем, а кто довёл до беды, пусть уходит.
func _ousted(v: Dictionary) -> void:
	step_down(true)
	me.lost = G.sky.time + 3.0
	if int(v.rep) >= 20:
		v.rep = int(v.rep) - 8
		G.say(Lang.t("%s: сход снял тебя. Старший теперь %s. Живи, как все") % [v.name, name_at(v, chief(v))], "bad")
		return
	v.rep = mini(int(v.rep) - 15, -6)
	leave_quiet()
	G.say(Lang.t("%s: сход снял тебя и велел уходить из деревни") % v.name, "bad")


## Запись закрыта без прощаний.
func leave_quiet() -> void:
	if not me.is_empty() and not me.own and G.player.home != Vector3.INF and at_home(G.player.home):
		G.player.home = Vector3.INF
	if moot:
		moot.cancel()
	me = {}


## Пост потерян не по решению схода. Пусто - места больше нет: разорено или опустело. mutiny - бунт на судне, где плыл глава: деревня,
## которой он правит, узнаёт об этом и выбирает другого, чья бы команда ни взбунтовалась.
func fallen(v: Dictionary, why := "") -> void:
	if why == "mutiny":
		_disgraced()
		return
	if not lives(v):
		return
	var was: bool = me.head
	leave_quiet()
	G.say(Lang.t("%s: деревни больше нет, и ты больше не её голова") % v.name if was else Lang.t("%s: деревни, где ты жил, больше нет") % v.name, "bad")


## Не удержал судно - не удержит и деревню. Весть доходит туда с судном или молвой, и тогда сход выбирает другого.
func _disgraced() -> void:
	var v := village()
	if v.is_empty() or not me.head or me.has("shame"):
		return
	var far := G.flat(v.p).distance_to(G.flat(G.player.global_position))
	me.shame = G.sky.time + 0.1 + far / Ages.NEWS
	if near(v):
		me.shame = G.sky.time


func _shamed(v: Dictionary) -> void:
	me.erase("shame")
	step_down(true)
	me.lost = G.sky.time + 3.0
	v.rep = maxi(int(v.rep) - 25, -10)
	var text := Lang.t("%s: здесь узнали о бунте на твоём судне. Старшим выбрали другого: %s") % [v.name, name_at(v, chief(v))]
	(me.news as Array).push_front([text, snappedf(G.sky.time, 0.01), "bad"])
	G.say(text, "bad")


# --- доверие


## Доверие к старосте, 0..100. Счёт у деревни общий с отрядами, см. Court.seen: всё, что видели люди, понемногу забывается.
func trust() -> float:
	return clampf(55.0 + Temper.spirit(village()) * POINT, 0.0, 100.0)


## Люди запомнили поступок старосты: что и на сколько очков доверия.
func feel(why: String, k: float) -> void:
	var v := village()
	if v.is_empty() or not me.get("head", false) or k == 0.0:
		return
	Court.stir(v.get_or_add("moods", []), why, k / POINT, 8.0)


## За что его хвалят и ругают, самое весомое первым: [причина, очков].
func reasons() -> Array:
	var out := []
	for q: Dictionary in village().get("moods", []):
		var k := Court._left(q) * POINT
		if absf(k) > 0.6:
			out.append([str(q.w), snappedf(k, 0.1)])
	out.sort_custom(func(a: Array, b: Array) -> bool: return absf(a[1]) > absf(b[1]))
	return out


static func trust_word(k: float) -> String:
	return Lang.t("горой за тебя") if k > 80.0 else Lang.t("верят") if k > 60.0 else Lang.t("присматриваются") if k > 50.0 else Lang.t("ворчат") if k > LOW else Lang.t("хотят другого")


## Прошёл день: сыты ли, есть ли запас, не стоит ли брошенная стройка.
func _day(v: Dictionary) -> void:
	var d := Larder.days(v)
	if d < 0.8:
		feel(Lang.t("люди голодают"), -9.0)
	elif d < 1.6:
		feel(Lang.t("еды на донышке"), -3.0)
	elif d >= float(me.norm):
		feel(Lang.t("еды вдоволь"), 1.5)
	var goods := 0
	for id: String in v.get("stock", {}):
		goods += int(v.stock[id]) * maxi(1, Folk.price(id))
	if goods < 30:
		feel(Lang.t("общий запас пуст"), -3.0)
	if v.has("lord"):
		feel(Lang.t("платим дань"), -2.0)
	var stuck: Array = me.get("stuck", [])
	var now := [(v.done as Array).size(), (v.queue as Array).size() / 12]
	if (v.queue as Array).is_empty() or stuck.is_empty() or stuck.slice(0, 2) != now:
		me.stuck = now + [G.sky.time]
	elif G.sky.time - float(stuck[2]) > 3.0:
		feel(Lang.t("стройка не по силам"), -3.0)


## Доверие упало: сперва приходят и говорят, чего ждут, а не дождутся - собирают сход.
func _press(v: Dictionary) -> void:
	if me.has("ask"):
		if trust() > LOW + 6.0:
			me.erase("ask")
			note(Lang.t("Люди успокоились: видят, что ты стараешься"), "ok")
		elif G.sky.time > float(me.ask) and moot == null:
			if not G.folk._live.has(v.id) or not near(v):
				if G.sky.time > float(me.ask) + 1.0:
					_ousted(v)  # решили без него
				return
			if G.sky.hour() < 7.0 or G.sky.hour() > 19.0 or Folk.storm():
				return
			moot = Moot.new()
			moot.start(v, "recall", func(stay: bool) -> void:
				moot = null
				if not heads(v):
					return
				if stay:
					me.erase("ask")
					feel(Lang.t("дали ещё одну попытку"), LOW + 14.0 - trust())
					G.say(Lang.t("%s: сход дал тебе ещё одну попытку") % v.name, "ok")
				else:
					_ousted(v))
		return
	if trust() < LOW:
		me.ask = G.sky.time + GRACE
		var why := reasons().filter(func(f: Array) -> bool: return float(f[1]) < 0.0).slice(0, 2).map(func(f: Array) -> String: return f[0])
		note(Lang.t("Люди недовольны: %s. Два дня тебе, чтобы это исправить, а там сход решит") % ", ".join(why), "bad")


# --- вынес всё


const ALL := 0.7  # вынес за сутки столько еды или добра - это уже не мелочь
const TURN := 0.06  # суток на то, чтобы вернуть


## Чего и сколько было утром и сколько старший с тех пор забрал: еда и добро считаются порознь.
func _mark(v: Dictionary, id: String, n: int) -> void:
	var g: Dictionary = me.get("grab", {})
	if int(g.get("day", -1)) != G.sky.day():
		g = {"day": G.sky.day(), "eat": 0.0, "goods": 0.0, "eat0": 0.0, "goods0": 0.0}
		for k: String in v.stock:
			g[_sort(k) + "0"] = float(g[_sort(k) + "0"]) + maxi(1, Folk.price(k)) * int(v.stock[k])
		me.grab = g
	g[_sort(id)] = float(g[_sort(id)]) + maxi(1, Folk.price(id)) * n


static func _sort(id: String) -> String:
	return "eat" if Beach._fill(id) > 0.0 else "goods"


## Вернул в запас.
func returned(id: String, n: int) -> void:
	if me.has("grab"):
		me.grab[_sort(id)] = maxf(0.0, float(me.grab[_sort(id)]) - maxi(1, Folk.price(id)) * n)


## Какую долю утреннего запаса старший унёс себе.
func grabbed() -> float:
	var g: Dictionary = me.get("grab", {})
	var k := 0.0
	for s: String in ["eat", "goods"]:
		if float(g.get(s + "0", 0.0)) >= 30.0:
			k = maxf(k, float(g[s]) / float(g[s + "0"]))
	return k


## Вынес почти всё: сперва требуют вернуть сейчас же, потом сход снимает его и берёт под стражу.
func _robbery(v: Dictionary) -> void:
	if not me.has("theft"):
		if grabbed() >= ALL:
			me.theft = G.sky.time + TURN
			feel(Lang.t("вынес почти весь общий запас"), -14.0)
			note(Lang.t("Склад пуст, и все видели, кто его вынес. Верни сейчас же, иначе созовём сход"), "bad")
		return
	if grabbed() < ALL * 0.5:
		me.erase("theft")
		me.grab.day = -1
		feel(Lang.t("вернул взятое"), 5.0)
		note(Lang.t("Вернул - и ладно. Но люди запомнят"), "")
	elif G.sky.time > float(me.theft):
		if near(v) and G.folk._live.has(v.id) and G.sky.hour() > 6.5 and G.sky.hour() < 20.0:
			if moot == null:
				feel(Lang.t("не вернул украденного"), -40.0)
				moot = Moot.new()
				moot.start(v, "theft", func(stay: bool) -> void:
					moot = null
					if heads(v) and not stay:
						_seized(v)
					elif heads(v):
						me.erase("theft"))
		elif G.sky.time > float(me.theft) + 0.6:
			_seized(v)


## Снят и взят под стражу: в остроге, если он есть, а нет - выгнан. Судит его уже новый старший.
func _seized(v: Dictionary) -> void:
	step_down(true)
	var who := name_at(v, chief(v))
	leave_quiet()
	G.say(Lang.t("%s: сход снял тебя за кражу общего добра. Старший теперь %s, ему и судить") % [v.name, who], "bad")
	G.folk.gossip.bad(v, "steal", 24)
	if v.has("prison"):
		v.wanted = G.sky.time
	elif not v.has("banned"):
		v.rep = mini(int(v.rep), Jail.BAN)
		v.banned = G.sky.time


# --- вести


## Весть о своей деревне. Рядом её приносит человек, издали она ждёт возвращения.
func note(text: String, kind := "") -> void:
	if me.is_empty():
		return
	var v := village()
	(me.news as Array).push_front([text, snappedf(G.sky.time, 0.01), kind])
	me.news = (me.news as Array).slice(0, 14)
	if v.is_empty():
		return
	if not near(v):
		me.unread = int(me.get("unread", 0)) + 1
		return
	if G.folk._live.has(v.id) and me.head and moot == null and G.player.deck == null and _send(v, text, kind):
		return
	G.say("%s: %s" % [v.name, Lang.low(text)], kind)


func _send(v: Dictionary, text: String, kind: String) -> bool:
	if G.sky.hour() < 6.5 or G.sky.hour() > 20.0 or G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and q.brain is Herald):
		return false
	var aide := int(me.get("deputy", -1))
	var here := G.player.global_position
	var best: Person = null
	for q in G.folk.people:
		if not is_instance_valid(q) or not is_same(q.village, v) or q.kid or q.guest or q.brain != null or q.state == "sleep" or q.global_position.distance_to(here) > 70.0:
			continue
		if best == null or q.index == aide or best.index != aide and q.global_position.distance_to(here) < best.global_position.distance_to(here):
			best = q
	if best == null:
		return false
	best._drop_steps()
	best._get_up()
	var b := Herald.new()
	b.text = text
	b.kind = kind
	best.brain = b
	return true


# --- ход времени


func tick(dt: float) -> void:
	if moot:
		moot.tick(dt)
	ties.tick(dt)
	voyage.tick(dt)
	_t -= dt
	if _t > 0.0:
		return
	_t = 2.0
	_others()
	if me.is_empty():
		return
	var v := village()
	if v.is_empty():
		me = {}
		return
	if v.has("empty") or v.get("dead", false):
		fallen(v)
		return
	if near(v) and int(me.get("unread", 0)) > 0:
		var n := int(me.unread)
		me.unread = 0
		G.say(Lang.t("%s: пока тебя не было, набралось вестей: %d. Последняя: %s") % [v.name, n, Lang.low(str(me.news[0][0]))])
	if me.has("shame") and G.sky.time >= float(me.shame):
		_shamed(v)
		return
	if me.head:
		if int(me.get("day", -1)) != G.sky.day():
			me.day = G.sky.day()
			_day(v)
		_press(v)
		if me.get("head", false):
			_robbery(v)
			law.tick(v)
	else:
		_duty(v)


## Старший чужой деревни тоже человек со своим нравом: жадный гребёт себе, неумеха губит припасы, справедливый делит поровну. Упадёт
## дух - люди выберут другого, а верят игроку больше - позовут его.
func _others() -> void:
	var v := G.folk.at(G.player.global_position, 90.0)
	if v.is_empty() or heads(v) or v.has("empty") or int(v.get("pop", 0)) < 4 or moot:
		return
	var i := chief(v)
	if not v.has("deed_at"):
		v.deed_at = G.sky.time + G.rng.randf_range(1.0, 4.0)
	elif G.sky.time > float(v.deed_at):
		v.deed_at = G.sky.time + G.rng.randf_range(2.0, 4.0)
		var all := Temper.of({"village": v.id, "index": i})
		var what: String = {"greedy": "skim", "rude": "wrong", "coward": "flee", "clumsy": "spoil", "drunk": "doze", "fair": "even"}[all[G.rng.randi() % all.size()]]
		if what in ["skim", "spoil"]:
			v.food = Larder.food(v) * 0.85
		Court.seen(v, what, name_at(v, 0), 0.7)
	if Temper.spirit(v) >= Temper.LOW or G.sky.time - float(v.get("voted", -9.0)) < Temper.REST:
		return
	v.voted = G.sky.time
	var mine := -9.0
	if lives(v) and why_not_run(v) == "":
		mine = -0.3 + int(v.rep) * 0.012 + float(me.work) * 0.004
	var new := Court.vote(v, {"index": i}, mine)
	if new.has("me"):
		G.say(Lang.t("%s: старшим недовольны и просят тебя на его место") % v.name, "ok")
		_win(v)
	elif new.has("index"):
		v.chief = int(new.index)
		G.say(Lang.t("%s: прежнего старшего сняли, теперь это %s") % [v.name, name_at(v, chief(v))], "")


## Живёшь с нами - помогай. Сперва напоминают, потом просят съехать.
func _duty(v: Dictionary) -> void:
	if G.sky.time < float(me.due):
		return
	me.due = G.sky.time + DUE
	var did := float(me.share)
	me.share = maxf(0.0, did - SHARE)
	if did >= SHARE:
		me.slack = 0
		return
	me.slack = int(me.slack) + 1
	match int(me.slack):
		1:
			note(Lang.t("Соседи ворчат: живёшь с нами, а дела твоего не видно. Принеси еды или леса, помоги со стройкой"), "bad")
		2:
			note(Lang.t("Соседи сердятся: ещё три дня без дела - и попросят съехать"), "bad")
			v.rep = int(v.rep) - 3
		_:
			v.rep = int(v.rep) - 5
			leave_quiet()
			G.say(Lang.t("%s: нахлебники нам не нужны. Дом отдали тем, кто работает") % v.name, "bad")


func save() -> Dictionary:
	var out := me.duplicate(true)
	if not ties.wait.is_empty():
		out.wait = ties.save()
	out.voyage = voyage.save()
	return out


func restore(d: Dictionary) -> void:
	ties.restore(d.get("wait", []))
	d.erase("wait")
	voyage.restore(d.get("voyage", {}))
	d.erase("voyage")
	me = d
	moot = null


## Вестник: подходит к старосте, говорит, что случилось, и возвращается к своим делам.
class Herald extends Brain:
	var text := ""
	var kind := ""
	var _said := false
	var _t := 0.0

	func _init() -> void:
		polite = true

	func label(q: Person) -> String:
		return q.title() + ("\n" + text if _said else "")

	func options(a: Acts, _q: Person) -> bool:
		a.list.append(Acts.act(Lang.t("Понятно"), "@hand", "", 0.0, func() -> void: done = true))
		a.list.append(Acts.act(Lang.t("Дела деревни"), "@talk", "", 0.0, func() -> void:
			done = true
			G.hud.open("village", G.folk.elder.village())))
		return true

	func hurt(_q: Person, _who: Node3D) -> void:
		done = true

	func drive(q: Person, dt: float) -> Array:
		_t += dt
		var d := Brain.to(q, G.player.global_position)
		if _t > (14.0 if _said else 60.0):
			if not _said:
				G.say(text, kind)
			done = true
			return [Vector3.ZERO, 0.0]
		if d.length() > 2.4 and not _said:
			return [d.normalized(), 3.2 if d.length() > 10.0 else 1.9]
		if not _said:
			_said = true
			_t = 0.0
			q._wave = 1.4
			G.snd.say(q, "hi")
			G.say("%s: %s" % [q.pname, text], kind)
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), minf(1.0, dt * 6.0))
		return [Vector3.ZERO, 0.0]
