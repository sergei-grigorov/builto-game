class_name Plunder
extends RefCounted
## Разбой по уговору: набег на мирную деревню и нападение на чужое судно. За обычное жалованье на такое не идёт никто, а за щедрое
## соглашаются, и у каждого своя цена: нрав, обиды, привязанность к игроку, долги, прошлые дела, родня среди тех, на кого идут. Кто
## против, остаётся при лагере или судне и не бунтует; погнали силой - дух падает, и человек может уйти. Кто пойдёт и почему
## остальные нет, видно до приказа. После дела люди ждут долю. Сам набег ведёт Foray, нападение на судно - Prize.

const NEED := 2  # меньше не ходят
const FLOOR := 6.0  # дешевле никто: обычное жалованье платят за мирную службу
const NEVER := 99.0
const KIN := 40  # деревни дружат так, что люди там переженились
const TERM := 2.0  # суток ждут долю
const PART := 0.5  # людям - половина добытого, как водилось; остальное - в общий запас
const WARES := 0.5  # товар ещё надо сбыть: в дележе он идёт вполцены
const MOST := 30  # больше этого на человека не ждут
const SULK := 20.0  # суток помнят, что погнали силой или обделили

## Отчего отказался. Говорит он это сам, вслух.
static var SAY: Dictionary = Lang.deep({
	"home": "%s: там мой дом и родня. Ни за какие деньги", "pals": "%s: у наших там родня, рука не поднимется",
	"weak": "%s: сперва накорми, на ногах еле стою", "debt": "%s: сперва отдай, что за прошлое должен",
	"cut": "%s: посулишь, а потом срежешь. Знаем уже", "gyp": "%s: в прошлый раз доли не дождались. Хватит",
	"sore": "%s: сперва помирись со мной, потом зови", "stale": "%s: то в лагере держишь, то под виселицу зовёшь. Нет",
	"forced": "%s: один раз силой погнал, второй не выйдет", "fair": "%s: честных людей грабить? Без меня",
	"coward": "%s: страшно. За такое вешают", "low": "%s: на душе и так скверно, не до разбоя",
})
## Дело только в деньгах: отвечают по-разному, чтобы не читать одно и то же.
static var DEAR: Array[String] = Lang.list(["%s: за %s монет под виселицу не пойду", "%s: %s монет - это за честную работу", "%s: грабить за %s монет? Ищи других"])
static var WORD: Dictionary = Lang.deep({"5": "пять", "8": "восемь", "12": "двенадцать", "20": "двадцать"})

var s: Squad
var share: Dictionary = {}  # {due - до какого часа ждут, n - монет каждому, who: [ключи людей], said}
var prize: Prize  # чужое судно, которое берут сейчас
var tells: Array = []  # ограбленные ещё в пути: {t - когда дойдут и расскажут, v, cost, took}


func _init(of: Squad) -> void:
	s = of
	prize = Prize.new(of)


# --- кто на что согласен


## Своя цена: [монет в неделю, что мешает сильнее всего, сколько это прибавило]. kind: raid - набег, boats - ломать суда, sea - пиратство.
func price(m: Dictionary, v: Dictionary, kind: String) -> Array:
	var x := 6.5 + 12.5 * float(absi(hash([m.get("village", ""), m.get("name", ""), "price"])) % 1000) / 1000.0
	var top := ["", 0.0]
	var add := func(key: String, k: float) -> void:
		if k > float(top[1]):
			top[0] = key
			top[1] = k
	var all := Temper.of(m)
	for t in all:
		var k: float = {"greedy": -3.0, "rude": -2.0, "drunk": -1.0, "clumsy": 0.0, "coward": 4.0, "fair": 4.0}[t]
		x += k
		add.call(t, k)
	x -= 4.0 if Court.sly(m) else 0.0
	x -= 3.5 * clampf(s.court.mutiny.loyalty(m) - 0.5, -0.5, 1.0)
	x -= minf(4.0, 1.3 * float(m.get("raids", 0)))  # не впервой
	if G.sky.time - float(m.get("fed", G.sky.time)) > Squad.MEAL * 1.5:
		x -= 2.0  # голод толкает и на чужое
	for q: Array in [
		["debt", 3.0 * ceilf(s.wages.weeks())], ["cut", 3.0 if G.sky.time - s.wages.cut < Wages.RUE else 0.0],
		["gyp", 4.0 if G.sky.time < float(m.get("gyp", -1.0)) else 0.0], ["sore", 6.0 if Exodus.is_sore(m) else 0.0],
		["stale", 3.0 * float(m.get("stale", 0.0)) if float(m.get("stale", 0.0)) >= 0.45 else 0.0],
		["forced", 3.0 if G.sky.time < float(m.get("forced", -1.0)) else 0.0], ["low", 2.5 * maxf(0.0, 0.5 - Regard.spirit(s))]]:
		x += float(q[1])
		add.call(q[0], float(q[1]))
	var home: Dictionary = G.folk.villages.get(m.get("village", ""), {})
	if not home.is_empty() and not v.is_empty():
		if G.folk.war.at_war(home, v):
			x -= 4.0
		elif G.folk.war.value(home, v) >= KIN:
			x += 5.0
			add.call("pals", 5.0)
	x += {"sea": -1.0, "boats": -3.0}.get(kind, 0.0)
	return [maxf(FLOOR, x), top[0], top[1]]


## Почему не пойдёт; пусто - пойдёт. Против врага своей деревни - дело военное, там отказываются только земляки. rate - за сколько.
func why(m: Dictionary, v: Dictionary, kind: String, rate := 0) -> String:
	if m.get("village", "") == v.get("id", "?"):
		return "home"
	if m.has("deed") or War.stance(G.folk.elder.village(), v) == "foe":
		return ""
	if m.get("weak", false):
		return "weak"
	if rate <= 0:
		rate = s.wages.pay
	var p := price(m, v, kind)
	if float(p[0]) <= rate:
		return ""
	# О своём говорит, если дело в нём, а не в деньгах: без этой помехи согласился бы. И когда платить больше уже некуда.
	return str(p[1]) if p[1] != "" and (float(p[0]) - float(p[2]) <= rate or rate >= Wages.STEPS[-1]) else "pay"


## Спросить всех: {go: [люди], stay: [[человек, почему]]}.
func poll(list: Array, v: Dictionary, kind: String, rate := 0) -> Dictionary:
	var out := {"go": [], "stay": []}
	for m: Dictionary in list:
		var no := why(m, v, kind, rate)
		if no == "":
			out.go.append(m)
		else:
			out.stay.append([m, no])
	return out


func word(m: Dictionary, key: String, i := 0) -> String:
	if key == "pay":
		return DEAR[i % DEAR.size()] % [m.name, WORD.get(str(s.wages.pay), str(s.wages.pay))]
	return str(SAY[key]) % m.name


## Что ответили, строками: сперва счёт, потом отказы словами самих людей. Разное - вперёд, чтобы не читать одно и то же.
func lines(p: Dictionary, most := 3) -> Array[String]:
	var out: Array[String] = [Lang.t("На дело согласны %d из %d") % [p.go.size(), p.go.size() + p.stay.size()]]
	var list: Array = p.stay.duplicate()
	var said := {}
	for pass_ in 2:
		for q: Array in list.duplicate():
			if out.size() <= most and (pass_ == 1 or not said.has(q[1])):
				list.erase(q)
				out.append(word(q[0], q[1], int(said.get(q[1], 0))))
				said[q[1]] = int(said.get(q[1], 0)) + 1
	if not list.is_empty():
		out.append(Lang.t("Против и ещё %d") % list.size())
	return out


## Одной строкой: для ответа на приказ.
func brief(p: Dictionary) -> String:
	return ". ".join(lines(p, 1))


## Сколько людей добавит прибавка: «За 12 монет пойдут 3, за 20 - 6». Пусто - дороже некуда или никого не прибавится.
func forecast(list: Array, v: Dictionary, kind: String) -> String:
	var out := []
	var was: int = poll(list, v, kind).go.size()
	for n in Wages.STEPS:
		var k: int = poll(list, v, kind, n).go.size() if n > s.wages.pay else was
		if k > was:
			was = k
			out.append((Lang.t("За %d монет пойдут %d") if out.is_empty() else Lang.t("за %d - %d")) % [n, k])
	return ", ".join(out)


## Ударят ли пушки по этой цели. По мирному судну команда бьёт, только если согласна на разбой. Пусто - ударят.
func hush(to: Dictionary) -> String:
	var v: Vehicle = to.get("foe")
	if v == null or s.host != null or prize.on() or not Prize.peaceful(v):
		return ""
	var town: Dictionary = G.folk.villages.get(v.folk, {})
	var p := poll(prize.asked(), town, "sea")
	return "" if p.go.size() >= p.stay.size() else Lang.t("По мирному судну стрелять не станем. %s") % brief(p)


# --- приказ отдан


## Пошли. Кого не слушали, тот помнит: go - идут по согласию, stay - остались при лагере или судне, forced - погнали силой.
func called(go: Array, stay: Array, forced: Array) -> void:
	s.wages.bind()
	var n := go.size() + stay.size() + forced.size()
	if n == 0:
		return
	if not forced.is_empty():
		s.court.feel(Lang.t("гонишь на разбой силой"), -0.35 - 0.4 * forced.size() / n, 8.0)
		for m: Dictionary in forced:
			m.forced = G.sky.time + SULK
			m.stale = clampf(float(m.get("stale", 0.0)) + 0.3, 0.0, 1.3)
			if s.court.mutiny.loyalty(m) < 0.75 and G.rng.randf() < 0.6:
				m.quits = G.sky.time + G.rng.randf_range(0.3, 0.9)  # сходит, раз погнали, а потом уйдёт совсем
	elif not stay.is_empty():
		s.court.feel(Lang.t("посылаешь на мирных"), -0.06 - 0.25 * stay.size() / n, 6.0)


## Дело удалось: got - что добыли, who - кто ходил. С этого часа ждут долю.
func earned(got: Dictionary, who: Array) -> void:
	var sum := 0.0
	for id: String in got:
		sum += int(got[id]) * (1.0 if id == "coin" else Folk.price(id) * WARES if Items.has(id) else 0.0)
	for m: Dictionary in who:
		m.raids = int(m.get("raids", 0)) + 1
	if sum < 2.0 * who.size() or who.is_empty():
		return
	var n := clampi(roundi(sum * PART / who.size()), 2, MOST)
	var keys: Array = who.map(_key)
	if not share.is_empty():
		# Прежнюю ещё не отдал: счёт общий.
		n += int(share.n)
		for k: String in share.who:
			if not k in keys:
				keys.append(k)
	share = {"due": G.sky.time + TERM, "n": n, "who": keys, "said": false}
	s.court.note(s.court.mutiny._where() + Lang.t("Люди ждут долю: по %d монет каждому, кто ходил на дело") % n, "", "ok")


## Номер в записи бывает и дробным: сверяем целым.
static func _key(m: Dictionary) -> String:
	return "%s:%d" % [m.get("village", ""), int(m.get("index", -1))]


## Кто ещё ждёт доли.
func waiting() -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return _key(m) in share.get("who", []))


func owed() -> int:
	return waiting().size() * int(share.get("n", 0))


## Раздать долю: монетами - из казны, потом из рюкзака, food - едой из общего запаса на ту же цену. Пусто - раздал.
func pay_share(food := false) -> String:
	var need := owed()
	if need <= 0:
		share = {}
		return ""
	if food:
		var out := _ration(need)
		if out.is_empty():
			return Lang.t("Столько еды в запасе нет")
		for id: String in out:
			s.add(id, -int(out[id]))
	else:
		var from := mini(need, maxi(0, s.count("coin")))
		var mine := need - from
		if G.player.bag.count("coin") < mine:
			return Lang.t("Нужно монет: %d, а есть %d") % [need, from + G.player.bag.count("coin")]
		if from > 0:
			s.add("coin", -from)
		if mine > 0:
			G.player.bag.take("coin", mine)
			s.court.drew("coin", -mine)  # своё отдал людям: в счёт того, что брал из общего
		G.snd.ui("coin")
	for m: Dictionary in waiting():
		m.erase("gyp")
		m.stale = maxf(0.0, float(m.get("stale", 0.0)) - 0.2)
	share = {}
	s.court.feel(Lang.t("поделил добычу по чести"), 0.25, 6.0)
	s.court.note(s.court.mutiny._where() + Lang.t("Добычу поделили по чести, люди довольны"), "", "ok")
	return ""


## Еда на эту цену: сперва то, чего больше. Не хватает - пусто.
func _ration(need: int) -> Dictionary:
	var out := {}
	var left := float(need)
	var ids := Squad.EAT.filter(func(id: String) -> bool: return s.count(id) > 0)
	ids.sort_custom(func(a: String, b: String) -> bool: return s.count(a) * Folk.price(a) > s.count(b) * Folk.price(b))
	for id: String in ids:
		if left <= 0.0:
			break
		var k := mini(s.count(id), ceili(left / maxf(1.0, Folk.price(id))))
		out[id] = k
		left -= k * Folk.price(id)
	return out if left <= 0.0 else {}


var _half := {}  # судно брали, когда мир записали: {got, who, v, at}


## Раз в секунду, вместе с делом у деревни.
func tick() -> void:
	if not _half.is_empty():
		var h := _half
		_half = {}
		earned(h.got, s.mates.filter(func(m: Dictionary) -> bool: return _key(m) in h.who))
		tells.append({"t": G.sky.time + 0.2, "v": h.v, "cost": 60.0, "at": h.at})
	if not share.is_empty():
		var list := waiting()
		if list.is_empty():
			share = {}
		elif G.sky.time > float(share.due):
			for m: Dictionary in list:
				m.gyp = G.sky.time + SULK * 0.5
			share = {}
			s.court.feel(Lang.t("зажал долю"), -0.4, 8.0)
			s.court.note(s.court.mutiny._where() + Lang.t("%s: доли так и не дождались. Второй раз на твоё слово не пойдём") % list[0].name, Court.key(list[0]))
		elif not share.said and G.sky.time > float(share.due) - TERM * 0.5:
			share.said = true
			s.court.note(s.court.mutiny._where() + Lang.t("%s: командир, а доля? По %d монет на брата выходит") % [list[0].name, int(share.n)], Court.key(list[0]), "")
	for q: Dictionary in tells.duplicate():
		if G.sky.time > float(q.t):
			tells.erase(q)
			_told(q)
	for m: Dictionary in s.mates.duplicate():
		if G.sky.time > float(m.get("quits", INF)):
			_quit(m)


## Ушёл совсем: силой на разбой не удержать. С судна - только когда рядом берег.
func _quit(m: Dictionary) -> void:
	if m.has("foray") or m.has("held") or not s.court.mutiny.riot.is_empty() or s.court.on_ship(m) or s.mates.size() < 2:
		return
	m.erase("quits")
	if Regard.spirit(s) > 0.6:
		return  # за это время всё наладилось
	m.at = G.arr(s.court.at(m))
	s.mates.erase(m)
	G.folk.exodus.depart([m], G.vec(m.at), "bored", s.known.keys()).t = 0.0
	G.say(Lang.t("%s уходит из отряда: на разбой силой не погонишь") % m.name, "bad")


## Ограбленные добрались до порта.
func _told(q: Dictionary) -> void:
	var v: Dictionary = G.folk.villages.get(q.v, {})
	if v.is_empty() or v.has("empty"):
		return
	G.say(Lang.t("%s: ограбленные моряки дошли до порта и всё рассказали") % v.name, "bad")
	G.folk.gossip.bad(v, "steal", 34, false, {"bulk": true, "hard": true, "ship": true, "pact": true, "proof": 0.95, "at": G.vec(q.at), "cost": float(q.cost)})


# --- запись: лежит вместе с делом у деревни, см. Foray.save. Своё согласие и обиды каждый помнит в своей записи


func save() -> Dictionary:
	return {"share": share.duplicate(true), "tells": tells.duplicate(true), "prize": prize.save()}


func restore(d: Dictionary) -> void:
	share = (d.get("share", {}) as Dictionary).duplicate(true)
	tells = (d.get("tells", []) as Array).duplicate(true)
	_half = d.get("prize", {})
