class_name Court
extends RefCounted
## Порядок в отряде и в команде: кто провинился и почему, кто это видел, кого взяли под стражу и чем это кончится. Дух людей держится
## на том, по делу ли наказывают и не отпускают ли воров. Водят, стерегут и кормят арестанта живые люди: см. Convoy.

## n - как называется, heavy - за это не жаль ни высадки, ни острога, all - пострадали все, crime - за что запишут в остроге.
static var KINDS: Dictionary = Lang.deep({
	"steal": {"n": "кража из запаса", "heavy": true, "all": true, "crime": 0},
	"drink": {"n": "пьянство у бочонка", "heavy": false, "all": true, "crime": 4},
	"fight": {"n": "драка с товарищем", "heavy": false, "all": false, "crime": 1},
	"sleep": {"n": "сон на вахте", "heavy": false, "all": false, "crime": 3},
	"idle": {"n": "безделье вместо работы", "heavy": false, "all": false, "crime": 3},
	"riot": {"n": "бунт", "heavy": true, "all": true, "crime": 4},
	"debt": {"n": "неоплаченный долг", "heavy": false, "all": false, "crime": 3},
	"past": {"n": "старые грехи", "heavy": true, "all": false, "crime": 0},
	"incite": {"n": "подстрекательство", "heavy": true, "all": false, "crime": 4},
	"mutiny": {"n": "дурное командование", "heavy": true, "all": true, "crime": 1},
	"grave": {"n": "раскопанная могила", "heavy": true, "all": false, "crime": 0},
	"break": {"n": "порча жилья или судна", "heavy": true, "all": true, "crime": 4},
	"fleet": {"n": "потопленное судно соседей", "heavy": true, "all": false, "crime": 4},
})
const LOOT: Array[String] = ["coin", "bread", "stew", "meat_cooked", "meat_smoked", "fish_cooked", "fish_smoked", "berries", "apple", "honey", "rope", "cloth", "gunpowder", "arrow"]
## Терпение людей: на какой раз за тяжёлый проступок (кража, драка, вахта, жильё) берут под стражу. Старшему - отряда, судна, деревни -
## один раз прощают, рядовому и жителю ни разу. Помнят FORGET суток.
const PATIENCE: Dictionary = {"head": 2, "man": 1}
const FORGET := 5.0
const REST := 2.5  # суток после одного случая другого не бывает
const NEAR := 60.0  # ближе этого люди отряда считаются вместе
const FEW := 3  # меньше людей - конвой из одного, караула нет

var s: Squad
var cases: Array = []  # {no, k, t, who, got, by - кто видел, sus - кого подозревают, tell - когда заметят, told, shut}
var deed: Dictionary = {}  # что творится прямо сейчас: {who, k, step, t, spot, pal}
var moods: Array = []  # что было на душе у людей: {w, k, t, life}
var book: Array = []  # записи для экрана отряда: {t, text, who}
var ask := false  # капитан и старшие спрашивают игрока, а не решают сами
var convoy: Convoy
var ruin: Ruin
var slips: Array = []  # когда и чем проштрафился сам старший: {t, k}
var mutiny: Mutiny
var purse: Array = []  # что игрок брал из общего запаса и клал туда: {t, v}, взятое с плюсом
var greed := 0.0  # сколько суток подряд он выгребает запас
var next_act := -1.0  # когда нрав старшего выльется в новый поступок: см. Temper
var voted := -9.0  # когда в последний раз выбирали старшего
var outlaw := 0.0  # этот отряд взбунтовался против игрока: до какого часа ещё стоит лагерем
var _next := 1
var _calm := 0.0  # до этого часа тихо
var _was := -1.0


func _init(of: Squad) -> void:
	s = of
	convoy = Convoy.new(self)
	mutiny = Mutiny.new(self)
	ruin = Ruin.new(self)


static func patience(head: bool) -> int:
	return PATIENCE.head if head else PATIENCE.man


## Тяжёлый проступок игрока-старшего. true - терпение кончилось, пора под стражу.
func strike(k: String) -> bool:
	slips = slips.filter(func(q: Dictionary) -> bool: return G.sky.time - float(q.t) < FORGET)
	slips.append({"t": G.sky.time, "k": k})
	return slips.size() >= patience(true)


## Ударил своего: тот уходит сразу, остальные запоминают. Несколько ударов подряд - одна драка.
func hit_own() -> void:
	if s.mates.is_empty() or not slips.is_empty() and slips[-1].k == "fight" and G.sky.time - float(slips[-1].t) < 0.05:
		return
	feel(Lang.t("бьёшь своих"), -0.3, 6.0)
	if strike("fight"):
		mutiny.surround("fight", true)
	else:
		_cheer(s.mates[0], [Lang.t("%s: своих бить? Ещё раз - и сам под замок пойдёшь"), Lang.t("%s: командир, это уже не дело")], "bad")


# --- кто есть кто


static func key(m: Dictionary) -> String:
	return "%s:%s:%s" % [m.get("village", ""), m.get("index", ""), m.name]


func mate(k: String) -> Dictionary:
	for m: Dictionary in s.mates:
		if key(m) == k:
			return m
	return {}


## Вороватый нрав: он у каждого шестого и на всю жизнь. Бывший сиделец - тоже. Исправился - значит исправился.
static func sly(m: Dictionary) -> bool:
	return not m.has("honest") and (m.has("thief") or hash([m.get("village", ""), m.get("index", 0), "sly"]) % 6 == 0)


static func held(m: Dictionary) -> bool:
	return m.has("held")


## Старший над этим человеком: назначенный в его группе, а нет его - старший всего отряда. На судне - капитан. Пусто - игрок сам.
func boss(m: Dictionary) -> Dictionary:
	var out := {}
	for o: Dictionary in s.mates:
		if is_same(o, m) or o.has("held") or o.get("out", false):
			continue
		if s.sea and o.get("cap", false):
			return o
		if o.get("chief", false):
			if int(o.get("team", 0)) == int(m.get("team", 0)) and int(o.get("team", 0)) > 0:
				return o
			if int(o.get("team", 0)) == 0:
				out = o
	return out


## Назначить старшим: в каждой группе он один. Повторно - снять.
func raise_up(m: Dictionary) -> String:
	if m.get("chief", false):
		m.erase("chief")
		return Lang.t("%s: больше не старший") % m.name
	for o: Dictionary in s.mates:
		if int(o.get("team", 0)) == int(m.get("team", 0)):
			o.erase("chief")
	m.chief = true
	if int(m.get("team", 0)) > 0:
		return Lang.t("%s - старший группы %d. Провинившихся свяжет и приведёт к тебе") % [m.name, int(m.team)]
	return Lang.t("%s - старший отряда. Провинившихся свяжет и приведёт к тебе") % m.name


## Где этот человек.
func at(m: Dictionary) -> Vector3:
	if m.has("me"):
		return G.player.global_position
	var q := s.person(m)
	if q:
		return q.global_position
	if s.sea and is_instance_valid(s.vessel) and (not s.ashore or m.get("watch", false)):
		return s.vessel.global_position
	return G.vec(m.at)


## На борту он или на суше: судно может стоять у самого лагеря, но людей с берега на палубу так не позвать.
func on_ship(m: Dictionary) -> bool:
	if m.has("me"):
		return G.player.deck != null and G.player.deck == s.vessel
	var q := s.person(m)
	if q and q.brain is Mate:
		return is_instance_valid((q.brain as Mate).ship) and not (q.brain as Mate).shore
	return s.sea and is_instance_valid(s.vessel) and (not s.ashore or m.get("watch", false))


## Кто сейчас с ним в одном месте и на что-то годен.
func around(m: Dictionary) -> Array:
	var p := at(m)
	var sea := on_ship(m)
	return s.mates.filter(func(o: Dictionary) -> bool: return on_ship(o) == sea and not is_same(o, m) and not o.has("held") and not o.get("out", false) and at(o).distance_to(p) < NEAR)


## Откуда весть: пусто, если это рядом с игроком.
func place(m: Dictionary) -> String:
	if at(m).distance_to(G.player.global_position) < 45.0:
		return ""
	return "«%s»: " % G.folk.fleet.title(s) if s.sea and is_instance_valid(s.vessel) else Lang.t("Лагерь: ")


func note(text: String, who := "", kind := "bad", loud := true) -> void:
	book.push_front({"t": G.sky.time, "text": text, "who": who})
	book.resize(mini(book.size(), 12))
	if s.host and (s.mates.is_empty() or at(s.mates[0]).distance_to(G.player.global_position) > NEAR):
		return  # что творится в чужом отряде, издали не слышно
	if loud:
		G.say(text, kind)


# --- дух


## Что случилось и как это легло на душу: k от -1 до 1, забывается за life суток.
func feel(w: String, k: float, life := 5.0) -> void:
	stir(moods, w, k, life)


## То же для любого списка настроений: он бывает у отряда и у деревни (v.moods).
static func stir(list: Array, w: String, k: float, life := 5.0) -> void:
	for q: Dictionary in list:
		if q.w == w:
			q.k = clampf(_left(q) + k, -1.4, 0.9)
			q.t = G.sky.time
			q.life = maxf(float(q.life), life)
			return
	list.append({"w": w, "k": k, "t": G.sky.time, "life": life})


static func sum_of(list: Array) -> float:
	var sum := 0.0
	for q: Dictionary in list:
		sum += _left(q)
	return clampf(sum, -1.4, 0.8)


static func _left(q: Dictionary) -> float:
	return float(q.k) * clampf(1.0 - (G.sky.time - float(q.t)) / maxf(0.1, float(q.life)), 0.0, 1.0)


## Сколько всё это сейчас прибавляет к настроению людей. См. Regard.spirit.
func air() -> float:
	return sum_of(moods)


## Отчего у людей такое настроение: самое сильное вперёд.
func reasons() -> Array[String]:
	var list := []
	for q: Dictionary in moods:
		if absf(_left(q)) > 0.04:
			list.append([absf(_left(q)), str(q.w), _left(q) > 0.0])
	var n := maxi(1, s.mates.size())
	for q: Array in [["weak", Lang.t("голодно"), 0.4], ["sore", Lang.t("обижены"), 0.8], ["stale", Lang.t("засиделись"), 0.7]]:
		var k := s.mates.filter(func(m: Dictionary) -> bool: return m.get("weak", false) if q[0] == "weak" else Exodus.is_sore(m) if q[0] == "sore" else float(m.get("stale", 0.0)) >= 0.45).size()
		if k > 0:
			list.append([float(q[2]) * k / n, q[1], false])
	if s.wages.gloom() > 0.0:
		list.append([s.wages.gloom(), Lang.t("задержали жалованье"), false])
	if s.wages.cheer() > 0.0:
		list.append([s.wages.cheer(), Lang.t("платишь щедро"), true])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[String] = []
	for q: Array in list:
		out.append(("+ " if q[2] else "- ") + str(q[1]))
	return out


static func mood_word(k: float) -> String:
	return Lang.t("бодрый") if k > 0.7 else Lang.t("ровный") if k > 0.35 else Lang.t("ворчат") if k > 0.0 else Lang.t("злятся") if k > -0.4 else Lang.t("вот-вот взбунтуются")


## Наказали по делу: остальным от этого легче, а не обидно.
func _approve(m: Dictionary, what: String) -> void:
	var k: Dictionary = KINDS[m.held.k]
	if what in ["cast", "jail"] and not k.heavy and int(m.get("strikes", 0)) < 3:
		note(Lang.t("Команда молчит: за такое можно было и помягче") if s.sea else Lang.t("Люди молчат: за такое можно было и помягче"), key(m), "", true)
		return
	feel(Lang.t("наказан по делу"), (0.30 if k.heavy else 0.18) * (0.6 if what == "repay" else 1.0), 5.0)
	for o: Dictionary in s.mates:
		if is_same(o, m):
			continue
		o.stale = maxf(0.0, float(o.get("stale", 0.0)) - 0.3)
		if Exodus.is_sore(o):
			o.sore = minf(float(o.sore), G.sky.time + 0.3)
		o.glad = G.sky.time + 3.0
	_cheer(m, [Lang.t("%s: и правильно, нечего у своих таскать"), Lang.t("%s: давно пора. Теперь спокойнее будет"), Lang.t("%s: по делу. Спасибо, командир")] if m.held.k == "steal" else [Lang.t("%s: по делу"), Lang.t("%s: сам напросился"), Lang.t("%s: справедливо")])


## Наказали ни за что: обида та же, что и за выгнанного зря.
func _wrong(m: Dictionary) -> void:
	feel(Lang.t("наказан без вины"), -0.35, 6.0)
	for o: Dictionary in s.mates:
		o.sore = maxf(float(o.get("sore", 0.0)), G.sky.time + 2.5)
	_cheer(m, [Lang.t("%s: за что его? Он ничего не сделал"), Lang.t("%s: так и до меня дойдёт. Не дело это"), Lang.t("%s: вины-то нет, а человека взяли")], "bad")


## Кто-нибудь из своих скажет слово.
func _cheer(m: Dictionary, lines: Array, kind := "ok") -> void:
	var list := around(m)
	if list.is_empty():
		return
	var o: Dictionary = list[G.rng.randi() % list.size()]
	G.say(str(lines[G.rng.randi() % lines.size()]) % o.name, kind)
	var q := s.person(o)
	if q:
		G.snd.say(q, "talk" if kind == "ok" else "no")


## Кто-то увидел, что сделал старший, и рассказал остальным. what - ключ из Temper.DEEDS, by - кто видел, k - насколько это заметно.
## Справедливому прощают почти всё. group - Squad или деревня (словарь v): у деревни дух лежит в v.moods, см. Temper.spirit.
static func seen(group: Variant, what: String, by := "", k := 1.0) -> void:
	var d: Dictionary = Temper.DEEDS[what]
	if group is Dictionary:
		Temper.stir_village(group, d, by, k)
		return
	var squad := group as Squad
	var c := squad.court
	var m := Temper.boss(squad)
	c.feel(d.w, -float(d.k) * k * (0.4 if not m.is_empty() and "fair" in Temper.of(m) and float(d.k) > 0.0 else 1.0), 6.0)
	if by != "" and float(d.k) > 0.0:
		c.note(Lang.t("%s рассказывает: %s") % [by, d.w], key(m) if not m.is_empty() else "")


## Люди выбирают другого старшего. Прежний уступает, а упёрся - его вяжут и гонят. Выбрать могут и игрока, если ему верят больше.
## Возвращает нового: запись человека, {"me": true} - игрок, пусто - выбирать не из кого. В деревне выбирают так же, но кто там глава,
## решает её узел: сюда передают нынешнего (now) и насколько верят игроку (mine), а назад получают, кого выбрали.
static func vote(group: Variant, now := {}, mine := -9.0) -> Dictionary:
	if group is Dictionary:
		return Temper.choose(group, now, mine)
	var squad := group as Squad
	var c := squad.court
	var old := Temper.boss(squad)
	var list := squad.mates.filter(func(m: Dictionary) -> bool: return not is_same(m, old) and not m.has("held") and not m.get("out", false))
	c.voted = G.sky.time
	if old.is_empty() or list.is_empty():
		return {}
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Temper.trust(a) > Temper.trust(b))
	var new: Dictionary = list[0]
	var band := squad.host as Gang.Band if squad.host is Gang.Band else null
	for q: Dictionary in c.moods:
		q.k = float(q.k) * (0.3 if float(q.k) < 0.0 else 1.0)
	if band and band.me and band.trust >= Temper.TRUST and 0.2 + band.trust * 0.09 > Temper.trust(new):
		_crown(band)
		return {"me": true}
	squad.mates.erase(new)
	squad.mates.push_front(new)
	if old.get("cap", false):
		old.erase("cap")
		new.cap = true
		if is_instance_valid(squad.vessel):
			squad.set_role(old, "sail", squad.vessel)
			squad.set_role(new, "helm", squad.vessel)
	c.feel(Lang.t("выбрали нового старшего"), 0.40, 6.0)
	c.note(c.place(new) + Lang.t("Люди выбрали нового старшего: %s. Прежний, %s, теперь как все") % [new.name, old.name], key(new), "")
	var hard := Temper.of(old).any(func(t: String) -> bool: return t in ["greedy", "rude"]) and absi(hash([old.name, "stubborn"])) % 3 == 0
	if hard and squad.mates.size() > 3 and c.refuse(old) == "":
		c.note(c.place(new) + Lang.t("%s уступать не хочет. Его вяжут и гонят") % old.name, key(old))
		c.cases.push_front({"no": c._next, "k": "mutiny", "t": G.sky.time, "who": key(old), "got": {}, "by": Lang.t("все"), "sus": [], "tell": 0.0, "told": true, "shut": false})
		c._next += 1
		c.arrest(old, new.name)
		c.sentence(old, "cast", 0, new.name)
	return new


## Чужой отряд выбрал старшим игрока: люди, лагерь и запас теперь его.
static func _crown(b: Gang.Band) -> void:
	var from := b.squad
	var to := G.folk.squad
	for m: Dictionary in from.mates.duplicate():
		if Complement.crowded(to):
			break
		var q := from.person(m)
		if q:
			from._free(q)
			(q.brain as Mate).s = to
		from.mates.erase(m)
		m.job = "follow"
		m.near = G.sky.time
		to.mates.append(m)
	for id: String in from.store:
		to.add(id, from.count(id))
	from.store = {}
	if to.camp.is_empty() and not from.camp.is_empty():
		to.camp = from.camp
		from.camp = {}
		to.depot = from.depot
	b.me = false
	b.job = {}
	b.close()
	G.folk.gang.list.erase(b)
	to.court.feel(Lang.t("выбрали старшим тебя"), 0.3, 8.0)
	G.say(Lang.t("Люди выбрали старшим тебя. Их %d, лагерь и запас теперь твои") % to.mates.size(), "ok")


# --- отчего срываются


## Отчего он может сорваться и насколько это вероятно за сутки: [доля, причина].
func urge(m: Dictionary) -> Array:
	if m.has("held") or m.get("out", false) or m.get("cap", false) or m.get("chief", false) or G.sky.time < float(m.get("quiet", 0.0)):
		return [0.0, ""]
	var k := 0.004
	var why := ""
	if sly(m):
		k += 0.055
		why = Lang.t("руки сами тянутся")
	if G.sky.time - float(m.fed) > Squad.MEAL * 2.2:
		k += 0.07
		why = Lang.t("голоден")
	if Exodus.is_sore(m):
		k += 0.04
		why = Lang.t("обижен") if why == "" else why
	if float(m.get("stale", 0.0)) >= 0.45:
		k += 0.03
		why = Lang.t("засиделся") if why == "" else why
	if s.sea and not s.ashore and G.sky.time - float(m.get("land", G.sky.time)) > 6.0:
		k += 0.02
		why = Lang.t("давно не был на берегу") if why == "" else why
	return [k * (0.4 if m.has("honest") else 1.0), why]


## Что он сделает: голодный и вороватый берут чужое, обиженный дерётся, остальные ленятся.
func _choose(m: Dictionary) -> String:
	var hungry: bool = G.sky.time - float(m.fed) > Squad.MEAL * 2.2
	var w := {"steal": 0.2 + (2.0 if sly(m) else 0.0) + (2.0 if hungry else 0.0), "fight": 0.3 + (1.4 if Exodus.is_sore(m) else 0.0), "idle": 0.5 + (0.8 if float(m.get("stale", 0.0)) >= 0.45 else 0.0), "sleep": 0.0, "drink": 0.0, "break": 0.15 if Exodus.is_sore(m) and not s.camp.is_empty() and int(s.camp.huts) > 0 and not on_ship(m) else 0.0}
	if (m.role if s.sea else str(m.get("trade", ""))) in ["guard", "look"] or m.job == "guard":
		w.sleep = 1.0
	if keg():
		w.drink = 0.7
	if loot().is_empty():
		w.steal = 0.0
	if around(m).is_empty():
		w.fight = 0.0
	var sum := 0.0
	for k: String in w:
		sum += float(w[k])
	var x := G.rng.randf() * sum
	for k: String in w:
		x -= float(w[k])
		if x <= 0.0 and float(w[k]) > 0.0:
			return k
	return "idle"


func keg() -> bool:
	return s.count("keg") > 0 or s.sea and is_instance_valid(s.vessel) and Hold.boxes(s.vessel).any(func(st: Dictionary) -> bool: return st.id == "keg")


## Что можно стащить: вещи, которые и правда лежат в запасе или в трюме.
func loot() -> Dictionary:
	var out := {}
	for id in LOOT:
		var n := s.count(id) + (Hold.count(s.vessel, id) if s.sea and is_instance_valid(s.vessel) else 0)
		if n > 0:
			out[id] = n
	return out


## Раз в секунду из Squad.tick.
func tick(dt: float) -> void:
	if s.host:
		convoy.tick(dt)  # в чужом отряде судят не так, но водят и стерегут так же
		_terms(0.0)
		if not deed.is_empty():
			_watch_deed(dt)
		if s.host is Gang.Band:
			Temper.tick(self)
		if outlaw > 0.0:
			Mutiny.camp(self)
		return
	var days := clampf(G.sky.time - _was, 0.0, 1.5) if _was >= 0.0 else 0.0
	_was = G.sky.time
	for m: Dictionary in s.mates:
		if not s.sea or s.ashore and not m.get("watch", false) or not is_instance_valid(s.vessel):
			m.land = G.sky.time
	moods = moods.filter(func(q: Dictionary) -> bool: return absf(_left(q)) > 0.01)
	cases = cases.filter(func(c: Dictionary) -> bool: return G.sky.time - float(c.t) < 9.0)
	_larder(days)
	_mischief(days)
	if not deed.is_empty():
		_watch_deed(dt)
	for c: Dictionary in cases:
		if not c.told and G.sky.time >= float(c.tell):
			_tell(c)
	_terms(days)
	_dues()
	convoy.tick(dt)
	ruin.tick(dt)
	mutiny.tick(dt)
	Temper.tick(self)


# --- общий запас


## Во что вещь ценят в отряде: еда вдвое дороже, её ждут все.
static func value(id: String) -> float:
	return Folk.price(id) * (2.0 if id in Squad.EAT else 1.0)


## Игрок взял из общего запаса (n > 0) или положил туда (n < 0). На стройку отряда не считается: это общее дело.
func drew(id: String, n: int) -> void:
	if s.host == null and n != 0 and not s.mates.is_empty():
		purse.append({"t": G.sky.time, "v": value(id) * n, "id": id, "n": n})
		_larder(0.0)


## Сколько чего игрок унёс из общего за сутки, за вычетом возвращённого.
func carried() -> Dictionary:
	var out := {}
	for q: Dictionary in purse:
		if G.sky.time - float(q.t) < 1.0 and q.has("id"):
			out[q.id] = int(out.get(q.id, 0)) + int(q.n)
	for id: String in out.keys():
		if int(out[id]) <= 0:
			out.erase(id)
	return out


const ALL := 0.7  # унёс столько всей еды или всего остального - это уже не «много взял», а обобрал


## Обобрал: почти вся еда или почти всё важное ушло к старшему за одни сутки.
func stripped() -> bool:
	var got := carried()
	if got.is_empty():
		return false
	for food: bool in [true, false]:
		var took := 0.0
		var have := 0.0
		var ids := {}
		for id: String in s.store.keys() + got.keys():
			ids[id] = true
		for id: String in ids:
			if not Items.has(id) or (id in Squad.EAT) != food:
				continue
			took += value(id) * int(got.get(id, 0))
			have += value(id) * (s.count(id) + (Hold.count(s.vessel, id) if s.sea and is_instance_valid(s.vessel) else 0))
		if took / maxf(1.0, took + have) >= ALL and took >= (value("bread") * s.mates.size() if food else 45.0):
			return true
	return false


## Какую долю общего он выгреб за двое суток. Своё, что сам принёс, вычитается.
func share_taken() -> float:
	var out := 0.0
	var back := 0.0
	for q: Dictionary in purse:
		if float(q.v) < 0.0:
			back -= float(q.v)
		elif G.sky.time - float(q.t) < 2.0:
			out += float(q.v)
	var net := maxf(0.0, out - back)
	if net <= 0.0:
		return 0.0
	var have := 0.0
	for id: String in s.store:
		have += value(id) * s.count(id) if Items.has(id) else 0.0
	if s.sea and is_instance_valid(s.vessel):
		for st: Dictionary in Hold.boxes(s.vessel):
			for q: Dictionary in st.get("load", []):
				have += value(q.id) * int(q.get("n", 1))
	return net / maxf(1.0, have + net)


const FAIR := 0.27  # больше этой доли брать старшему уже нехорошо


## Старший берёт сам - это не кража, но люди считают. Вернул или прошло время - забывают.
func _larder(days: float) -> void:
	if purse.is_empty():
		greed = maxf(0.0, greed - days)
		return
	purse = purse.filter(func(q: Dictionary) -> bool: return G.sky.time - float(q.t) < (2.0 if float(q.v) > 0.0 else 8.0))
	var k := share_taken()
	greed = greed + days if k > FAIR else maxf(0.0, greed - days)
	var name := Lang.t("выгребаешь общий запас")
	var was := moods.filter(func(q: Dictionary) -> bool: return q.w == name)
	if k <= FAIR:
		if not was.is_empty():
			moods.erase(was[0])
			feel(name, maxf(float(was[0].k) * 0.3, -0.15), 1.0)
		return
	var bad := -clampf((k - 0.15) * 1.1 + 0.14 * greed, 0.12, 1.2)
	if was.is_empty():
		moods.append({"w": name, "k": bad, "t": G.sky.time, "life": 4.0})
		_cheer(s.mates[0], [Lang.t("%s: командир, а нам что останется?"), Lang.t("%s: общее же, а ты полными руками"), Lang.t("%s: так и до пустого котла недалеко")], "bad")
	else:
		was[0].k = bad
		was[0].t = G.sky.time


## Случаются проступки редко: на шестерых сытых - раз в неделю-другую, у голодных и обиженных чаще. Двух сразу не бывает.
func _mischief(days: float) -> void:
	if days <= 0.0 or not mutiny.riot.is_empty() or not deed.is_empty() or G.sky.time < _calm or s.mates.size() < 2 or s.mates.any(func(m: Dictionary) -> bool: return m.has("held")):
		return
	if cases.any(func(c: Dictionary) -> bool: return not c.shut and G.sky.time - float(c.t) < REST):
		return
	var sum := 0.0
	var all := []
	for m: Dictionary in s.mates:
		var u := float(urge(m)[0])
		sum += u
		all.append([u, m])
	if G.rng.randf() > 1.0 - exp(-minf(sum, 0.25) * days):
		return
	var x := G.rng.randf() * sum
	for q: Array in all:
		x -= float(q[0])
		if x <= 0.0 and float(q[0]) > 0.0:
			begin(q[1], _choose(q[1]))
			return


# --- проступок


## Начать проступок: человек сам пойдёт и сделает. Вдали от игрока всё случится по часам.
func begin(m: Dictionary, k: String) -> void:
	deed = {"who": key(m), "k": k, "step": "wait" if k == "steal" else "go", "t": 0.0, "late": 0.0, "pal": ""}
	_calm = G.sky.time + REST
	if k == "fight":
		var list := around(m)
		if list.is_empty():
			deed.k = "idle"
		else:
			deed.pal = key(list[G.rng.randi() % list.size()])


## Человек на глазах у игрока? Тогда проступок делает он сам, см. sneak. Иначе - по часам.
func _watch_deed(dt: float) -> void:
	var m := mate(deed.who)
	if m.is_empty() or m.has("held"):
		deed = {}
		return
	deed.late = float(deed.late) + dt
	var q := s.person(m)
	if deed.step == "caught":
		if q == null or float(deed.late) > 60.0:
			deed = {}
		return
	if q == null or float(deed.late) > 240.0:
		if float(deed.late) > 30.0:
			finish()
		return
	if deed.step == "wait" and _dares(q, float(deed.late)):
		deed.step = "go"
		s._free(q)


## Решился: ночь, игрок далеко или смотрит в другую сторону. Долго ждать не может и рискнёт.
func _dares(q: Person, late: float) -> bool:
	var p := q.global_position
	var h := G.sky.hour()
	var dark := h > 21.5 or h < 5.0
	return (dark or p.distance_to(G.player.global_position) > 22.0 or late > 70.0) and not Brain.seen(p + Vector3(0, 1.0, 0), 30.0)


## Взял из запаса: на два-три дня еды или горсть чего поценнее.
func grab() -> Dictionary:
	var got := {}
	var all := loot()
	var ids := all.keys()
	ids.shuffle()
	for id: String in ids.slice(0, 2):
		var n := mini(G.rng.randi_range(2, 4), maxi(1, int(all[id]) / 2))
		var k := mini(n, s.count(id))
		s.add(id, -k)
		if n > k and s.sea and is_instance_valid(s.vessel):
			Hold.take(s.vessel, id, n - k)
		got[id] = n
	return got


## Дело сделано. caught - игрок видел сам. Возвращает запись о случае.
func finish(caught := false) -> Dictionary:
	var m := mate(deed.who)
	var k: String = deed.k
	var got: Dictionary = deed.get("got", {})
	if k == "steal" and got.is_empty() and not caught:
		got = grab()
	var pal: Dictionary = mate(deed.pal) if deed.pal != "" else {}
	var torn: Array = deed.get("torn", [])
	if k == "break" and not caught and torn.is_empty():
		torn = Ruin.tear(s)
		if torn.is_empty():
			k = "idle"
	deed = {}
	if m.is_empty() or k == "steal" and got.is_empty() and not caught:
		return {}
	var near := around(m)
	near.shuffle()
	var by := ""
	if caught:
		by = Lang.t("ты сам")
	elif not pal.is_empty():
		by = pal.name
		pal.sore = maxf(float(pal.get("sore", 0.0)), G.sky.time + 0.7)
	elif not near.is_empty() and G.rng.randf() < {"steal": 0.55, "break": 1.0}.get(k, 0.85):
		by = near[0].name
	var sus := [key(m)]
	for o: Dictionary in near.slice(1, 3):
		sus.append(key(o))
	sus.shuffle()
	var c := {"no": _next, "k": k, "t": G.sky.time, "who": key(m), "got": got, "by": by, "sus": sus, "tell": G.sky.time + (0.0 if caught else G.rng.randf_range(0.01, 0.03) if by != "" else G.rng.randf_range(0.03, 0.10)), "told": caught, "shut": false}
	if not torn.is_empty():
		c.torn = torn
	if not pal.is_empty():
		c.pal = key(pal)
	_next += 1
	cases.push_front(c)
	m.strikes = int(m.get("strikes", 0)) + 1
	if caught:
		note(Lang.t("%s: %s. Ты видел это сам") % [m.name, KINDS[k].n], key(m), "bad", false)
	return c


static func list_of(got: Dictionary) -> String:
	return ", ".join(got.keys().map(func(id: String) -> String: return "%s %d" % [Lang.low(Items.title(id)), int(got[id])]))


## Пропажу заметили или кто-то видел: говорят игроку. Есть капитан или старший - дальше он сам.
func _tell(c: Dictionary) -> void:
	c.told = true
	var m := mate(c.who)
	if m.is_empty():
		c.shut = true
		return
	if c.k != "steal" and c.by == "":
		c.shut = true  # никто не видел, и пропажи нет
		return
	var text := ""
	if c.by != "":
		text = Lang.t("%s видел: %s, %s") % [c.by, m.name, KINDS[c.k].n] + (": " + list_of(c.got) if not (c.got as Dictionary).is_empty() else "")
	else:
		var names := (c.sus as Array).map(func(k: String) -> String: return mate(k).get("name", "")).filter(func(n: String) -> bool: return n != "")
		text = Lang.t("Из запаса пропало: %s. У запаса вертелись: %s") % [list_of(c.got), ", ".join(names)]
	note(place(m) + text, key(m))
	G.snd.ui("ui_no", -6.0)
	var b := boss(m)
	if not b.is_empty() and not ask:
		_by_boss(c, m, b)


## Открытое дело, в котором он виновен (proof) или хотя бы под подозрением.
func case_of(m: Dictionary, proof := false) -> Dictionary:
	var k := key(m)
	for c: Dictionary in cases:
		if c.told and not c.shut and (c.who == k and c.by != "" or not proof and c.by == "" and k in (c.sus as Array)):
			return c
	return {}


func open_cases() -> Array:
	return cases.filter(func(c: Dictionary) -> bool: return c.told and not c.shut and not mate(c.who).is_empty())


## Показать, что в мешке. Нашлось - вина доказана, и вещи вернулись в запас. Не нашлось - человеку обидно, но не надолго.
func search(m: Dictionary) -> bool:
	var k := key(m)
	for c: Dictionary in cases:
		if c.who == k and not c.shut and not (c.got as Dictionary).is_empty():
			note(Lang.t("%s: в мешке нашлось %s") % [m.name, list_of(c.got)], k, "ok")
			give_back(c)
			c.by = Lang.t("обыск") if c.by == "" else c.by
			c.told = true
			return true
	m.sore = maxf(float(m.get("sore", 0.0)), G.sky.time + 0.6)
	note(Lang.t("%s: смотри, коли не веришь. Ничего чужого нет") % m.name, k)
	return false


func give_back(c: Dictionary) -> void:
	for id: String in c.got:
		var n := int(c.got[id])
		c.cost = float(c.get("cost", 0.0)) + Folk.price(id) * n
		if s.sea and is_instance_valid(s.vessel) and not s.ashore:
			n = Hold.put(s.vessel, id, n)
		s.add(id, n)
	c.found = list_of(c.got)
	c.got = {}


# --- под стражу


## Почему взять под стражу нельзя; пусто - можно.
func refuse(m: Dictionary) -> String:
	if m.has("held"):
		return Lang.t("%s и так под стражей") % m.name
	if m.get("out", false):
		return Lang.t("%s уже собирает вещи") % m.name
	if how(m) != "hold" and not _rope(false):
		return Lang.t("Нужна верёвка: в запасе ни верёвки, ни волокна на неё")
	return ""


## Как его держать: в трюме за решёткой, у мачты или на верёвке.
func how(m: Dictionary) -> String:
	if m.has("me"):
		# Подпрыгнул или стоит на трапе - всё ещё на судне.
		var p := G.player
		var on := s.sea and is_instance_valid(s.vessel) and (p.deck == s.vessel or p.deck == null and not p.in_water and p.global_position.distance_to(s.vessel.global_position) < s.vessel._len * 0.55)
		return Convoy.cell(s.vessel).how if on else "rope"
	var q := s.person(m)
	if q and q.brain is Mate and (q.brain as Mate).shore:
		return "rope"
	if s.sea and is_instance_valid(s.vessel) and not s.vessel.docked and (not s.ashore or m.get("watch", false)):
		return Convoy.cell(s.vessel).how
	return "rope"


func _rope(take: bool) -> bool:
	for id: String in ["rope", "fiber"]:
		var n := 1 if id == "rope" else 4
		if s.count(id) >= n:
			if take:
				s.add(id, -n)
			return true
		if s.host:
			return true  # в чужом отряде верёвка своя, в мешок к игроку за ней не лезут
		if s.sea and is_instance_valid(s.vessel) and Hold.count(s.vessel, id) >= n:
			return Hold.take(s.vessel, id, n) if take else true
		if G.player.bag.count(id) >= n and at(s.mates[0]).distance_to(G.player.global_position) < NEAR:
			return G.player.bag.take(id, n) if take else true
	return false


## Взять под стражу. by - кто приказал, пусто - игрок. Подойдут двое, возьмут и поведут.
func arrest(m: Dictionary, by := "") -> String:
	var bad := refuse(m)
	if bad != "":
		return bad
	var w := how(m)
	if w != "hold":
		_rope(true)
	var c := case_of(m, true)
	if c.is_empty():
		for o: Dictionary in cases:
			if o.who == key(m) and not o.shut and not (o.got as Dictionary).is_empty():
				search(m)  # при задержании смотрят в мешок
				c = o
				break
	if not deed.is_empty() and deed.who == key(m):
		c = finish(true)
	if not c.is_empty() and not (c.got as Dictionary).is_empty():
		give_back(c)
	m.held = {"how": w, "step": "seize", "since": G.sky.time, "until": 0.0, "what": "", "days": 0, "just": not c.is_empty(), "k": c.get("k", "idle"), "no": c.get("no", 0), "by": by, "saw": c.get("by", ""), "found": c.get("found", ""), "when": c.get("t", G.sky.time)}
	m.erase("chief")
	var q := s.person(m)
	if q:
		s._free(q)
		q._get_up()
	if c.is_empty():
		_wrong(m)
	var men := around(m).size()
	var who := by if by != "" else Lang.t("Ты")
	var text := {"hold": Lang.t("%s: велит запереть в трюме. %s, %s"), "mast": Lang.t("%s: трюма нет, велит привязать к мачте. %s, %s"), "rope": Lang.t("%s: велит связать. %s, %s")}[w] as String
	var why: String = KINDS[m.held.k].n if m.held.just else Lang.t("вины не нашли")
	if by != "":
		note(place(m) + text % [who, m.name, why], key(m), "")
	elif men == 0:
		G.say(Lang.t("Вести некому: управляйся сам"), "bad")
	elif men + 1 < FEW + 1:
		G.say(Lang.t("Людей мало: поведёт один, караула не будет"))
	else:
		G.say({"hold": Lang.t("%s: двое ведут в трюм"), "mast": Lang.t("%s: двое ведут к мачте"), "rope": Lang.t("%s: двое идут вязать")}[w] % m.name, "ok")
	convoy.start(m)
	return ""


## Что решили: sit - отсидит days суток, cast - высадить или прогнать, jail - сдать в острог, free - отпустить. Пока сидит, можно передумать.
func sentence(m: Dictionary, what: String, days := 2, by := "") -> String:
	if by == "":
		s.breaker.punished()
	if not m.has("held"):
		return Lang.t("%s не под стражей") % m.name
	var h: Dictionary = m.held
	if what == "free":
		pardon(m)
		return ""
	if what == "jail" and gaol(at(m), 1e9).is_empty():
		return Lang.t("Острога поблизости не знаем: сдать некому")
	if what == "repay" and not h.just:
		return Lang.t("Возмещать нечего: вины не нашли")
	var first: bool = h.what == ""
	h.what = what
	h.days = days
	h.until = G.sky.time + days if what == "sit" else 0.0
	if first or what != "sit" and not h.get("felt", false):
		h.felt = what != "sit"
		if h.just:
			_approve(m, what)
	_all_told(m, int(h.no))
	if what == "repay":
		_owe(m, by)
		h.what = "free"
		convoy.judged(m)
		return ""
	if by != "":
		note(place(m) + (Lang.t("%s решил: %s, губа, дней: %d") % [by, m.name, days] if what == "sit" else Lang.t("%s решил: %s уходит из команды, как будет земля") % [by, m.name]), key(m), "")
	elif what == "sit":
		G.say(Lang.t("%s: губа, дней: %d") % [m.name, days], "ok")
	elif what == "cast":
		G.say(Lang.t("%s: высадят, как покажется земля") % m.name if s.sea and h.how != "rope" else Lang.t("%s: развяжут, и ступай куда хочешь") % m.name, "ok")
	else:
		var v := gaol(at(m), 1e9)
		G.say(Lang.t("%s: сдадут в острог, деревня %s") % [m.name, v.name], "ok")
	convoy.judged(m)
	return ""


## Судят один раз и за всё, что за ним накопилось: иначе он выходил из-под стражи, а в списке висел такой же прошлый случай, и его
## приходилось вязать снова.
func _all_told(m: Dictionary, no: int) -> void:
	for c: Dictionary in cases:
		if no > 0 and int(c.no) == no or c.who == key(m) and not c.shut:
			if not (c.got as Dictionary).is_empty() and int(c.no) != no:
				give_back(c)
			c.shut = true


# --- возместить


## Во что обошёлся проступок, в монетах: взятое и ещё половина сверху, а без пропажи - по обычаю.
func cost(k: String, no: int) -> int:
	for c: Dictionary in cases:
		if int(c.no) == no and float(c.get("cost", 0.0)) > 0.0:
			return clampi(ceili(float(c.cost) * 1.5), 3, 40)
	return {"fight": 10, "break": 9, "drink": 6}.get(k, 5)


## Будет отдавать из своей доли, пока не рассчитается: за драку - тому, кого бил, за остальное - в общий запас. Сломал - сам и починит.
func _owe(m: Dictionary, by: String) -> void:
	var h: Dictionary = m.held
	var n := cost(h.k, int(h.no))
	m.owes = {"n": int(m.get("owes", {}).get("n", 0)) + n, "t": G.sky.time, "k": h.k, "to": "", "torn": []}
	for c: Dictionary in cases:
		if int(c.no) == int(h.no):
			m.owes.to = c.get("pal", "")
			m.owes.torn = c.get("torn", [])
	note(place(m) + (Lang.t("%s решил: %s возместит, %d монет из своей доли") % [by, m.name, n] if by != "" else Lang.t("%s возместит: %d монет из своей доли") % [m.name, n]), key(m), "")


const SHARE := 2  # монет за полсуток уходит из доли должника


func _dues() -> void:
	for m: Dictionary in s.mates:
		if not m.has("owes") or m.has("held") or G.sky.time - float(m.owes.t) < 0.5:
			continue
		var o: Dictionary = m.owes
		o.t = G.sky.time
		if not (o.torn as Array).is_empty():
			Ruin.mend(o.torn)
			o.torn = []
			note(place(m) + Lang.t("%s починил шалаш, который сломал") % m.name, key(m), "")
		var n := mini(SHARE, int(o.n))
		o.n = int(o.n) - n
		var pal := mate(o.to)
		if pal.is_empty():
			s.add("coin", n)
		if int(o.n) > 0:
			continue
		m.erase("owes")
		if not pal.is_empty():
			pal.erase("sore")
		feel(Lang.t("виновный всё возместил"), 0.12, 4.0)
		note(place(m) + (Lang.t("%s рассчитался с человеком по имени %s") % [m.name, pal.name] if not pal.is_empty() else Lang.t("%s рассчитался с общим запасом") % m.name), key(m), "ok")


## Отпустили. Виновного - значит остальным обидно, и тем сильнее, чем больше взял и чем чаще такое прощают.
func pardon(m: Dictionary) -> void:
	var just: bool = m.held.just if m.has("held") else not case_of(m, true).is_empty()
	var k: String = m.held.k if m.has("held") else str(case_of(m, true).get("k", "idle"))
	var no := int(m.held.no) if m.has("held") else int(case_of(m, true).get("no", 0))
	var many := 0
	for c: Dictionary in cases:
		if int(c.no) == no and no > 0:
			c.shut = true
			c.let = just  # помнят, кого отпустили: см. Mutiny
			for id: String in c.got:
				many += int(c.got[id])
	_all_told(m, no)
	if m.has("held"):
		m.held.what = "free"
		m.held.until = 0.0
	if not just:
		if m.has("held"):
			feel(Lang.t("разобрались и отпустили"), 0.15, 3.0)
		convoy.judged(m)
		return
	var again := int(_soft())
	mercy.append(G.sky.time)
	var bad := (0.28 if KINDS[k].heavy else 0.12 if KINDS[k].all else 0.07) * (1.0 + 0.45 * again) + minf(0.12, 0.02 * many)
	feel(Lang.t("отпустил вора") if k == "steal" else Lang.t("спустил с рук"), -bad, 7.0)
	if G.rng.randf() < 0.4:
		m.honest = true
	m.erase("sore")
	m.quiet = G.sky.time + 6.0
	note(Lang.t("%s: спасибо, командир. Больше не повторится") % m.name, key(m), "ok")
	if k == "steal" or again > 0:
		_cheer(m, [Lang.t("%s: значит, можно таскать, и ничего не будет?"), Lang.t("%s: он наше ел, а его по головке"), Lang.t("%s: в другой раз и я возьму")] if again < 2 else [Lang.t("%s: опять отпустил! Терпение у людей не вечное"), Lang.t("%s: так дальше не пойдёт, командир")], "bad")
	if m.has("held"):
		convoy.judged(m)


var mercy: Array = []  # когда отпускали виновных


## Сколько раз за последние дни отпускали виновных.
func _soft() -> int:
	mercy = mercy.filter(func(t: float) -> bool: return G.sky.time - t < 8.0)
	return mercy.size()


## Вышел: отсидел или отпустили.
func freed(m: Dictionary) -> void:
	var h: Dictionary = m.held
	m.erase("held")
	if h.what == "sit":
		m.quiet = G.sky.time + 9.0 + 5.0 * int(h.days)
		if h.just and G.rng.randf() < 0.30 + 0.15 * int(h.days):
			m.honest = true
		note(place(m) + (Lang.t("%s вышел с губы: всё понял, больше так не буду") if h.just else Lang.t("%s вышел с губы и ни с кем не говорит")) % m.name, key(m), "ok" if h.just else "bad")
	if not h.just:
		m.sore = G.sky.time + 4.0
		if G.rng.randf() < 0.35 and not s.sea:
			G.say(Lang.t("%s: ни за что держали. Ухожу") % m.name, "bad")
			G.folk.exodus.release([m])


## Сидит под замком и голодный ночью может удрать, если рядом берег. С губы, где кормят, не бегут.
func _terms(days: float) -> void:
	for m: Dictionary in s.mates.duplicate():
		if not m.has("held"):
			continue
		var h: Dictionary = m.held
		if h.what == "sit" and h.step == "in" and G.sky.time >= float(h.until):
			convoy.judged(m)
		var hour := G.sky.hour()
		if days > 0.0 and h.step == "in" and (hour > 22.0 or hour < 4.0) and G.rng.randf() < 1.0 - exp(-itch(m) * 4.0 * days):
			note(place(m) + (Lang.t("%s перетёр верёвку и бежит!") if h.how == "rope" else Lang.t("%s выбрался из-под замка и бежит!")) % m.name, key(m))
			convoy.alarm(m)


## Насколько его тянет сбежать этой ночью, 0..1: голодный, взятый зря и без караула бегут чаще. С судна - только если рядом берег.
func itch(m: Dictionary) -> float:
	var h: Dictionary = m.held
	if h.how != "rope" and Exodus.shore_near(at(m), 120.0) == Vector3.INF:
		return 0.0
	var k := 0.05 if h.how == "rope" else 0.02
	if G.sky.time - float(h.get("ate", h.since)) > 0.75:
		k += 0.45 if h.how == "rope" else 0.25
	if not h.just:
		k += 0.15
	var r := convoy.of(m)
	return minf(0.9, k * (2.0 if r != null and r.warden.is_empty() else 1.0))


## Беглеца вернули: пайка меньше, срок больше. Во второй раз решают строже.
func retaken(m: Dictionary, by: String) -> void:
	if m.has("me"):
		G.folk.culprit.retaken()
		return
	var h: Dictionary = m.held
	note(place(m) + Lang.t("%s: поймали, снова под стражей. Пайка урезана%s") % [m.name, Lang.t(", срок больше на день") if h.what == "sit" else ""], key(m), "ok")
	if int(h.tries) > 1 and h.what == "sit" and not m.has("me"):
		var b := boss(m)
		if not b.is_empty() and not ask:
			note(place(m) + Lang.t("%s: второй побег. Высадим, как будет земля") % b.name if h.how != "rope" else Lang.t("%s: второй побег. Решай, командир: гнать его или в острог") % b.name, key(m))
			if h.how != "rope":
				h.what = "cast"
				h.until = 0.0
		else:
			note(Lang.t("%s бежал дважды. Губы ему мало: высадить или в острог") % m.name, key(m))
	if by != "":
		_cheer(m, [Lang.t("%s: далеко не ушёл")], "ok")


# --- капитан и старший


## Капитан запирает сам и сам сажает на губу, а высадку и острог оставляет игроку, если тот недалеко. Старший связывает и ждёт суда.
func _by_boss(c: Dictionary, m: Dictionary, b: Dictionary) -> void:
	if c.by == "":
		# Никто не видел: старший смотрит мешки у тех, кто вертелся рядом.
		for k: String in c.sus:
			var o := mate(k)
			if not o.is_empty() and k == c.who:
				search(o)
	if arrest(m, b.name) != "":
		return
	if not (s.sea and b.get("cap", false)):
		return
	var far := at(m).distance_to(G.player.global_position)
	var again := int(m.get("strikes", 0)) > 1
	if not again and m.held.just and c.k in ["drink", "fight"] and G.rng.randf() < 0.5:
		sentence(m, "repay", 0, b.name)
		return
	if again and far >= 400.0 and KINDS[c.k].heavy and G.rng.randf() < 0.25:
		sentence(m, "cast", 0, b.name)  # гонят реже, чем сажают: от изгнанного пользы нет
		return
	if c.k == "steal" and again and far < 400.0:
		note(place(m) + Lang.t("%s: %s попался не в первый раз. Высадить, в острог или на губу - решай ты") % [b.name, m.name], key(m))
		return
	sentence(m, "sit", 3 if again or c.k == "steal" else 2, b.name)  # в море за еду строже


## Ближайшая деревня, где есть острог.
static func gaol(p: Vector3, far: float) -> Dictionary:
	var best := {}
	var bd := far
	for id: String in G.folk.villages:
		var v: Dictionary = G.folk.villages[id]
		if not v.has("prison") or v.has("empty") or v.has("wanted") or not v.get("seen", false):
			continue
		var d := G.flat(G.vec(v.prison[0])).distance_to(G.flat(p))
		if d < bd:
			bd = d
			best = v
	return best


# --- словами


static func days_left(h: Dictionary) -> String:
	var d := maxf(0.0, float(h.until) - G.sky.time)
	return Lang.t("меньше дня") if d < 0.75 else G.plural(roundi(d), Lang.t("%d день"), Lang.t("%d дня"), Lang.t("%d дней")) % roundi(d)


## Что с ним сейчас: для подписи над человеком и для экрана отряда.
static func word(m: Dictionary) -> String:
	var h: Dictionary = m.held
	match str(h.step):
		"seize":
			return Lang.t("берут под стражу")
		"lead", "walk":
			return Lang.t("ведут под стражей")
		"bring":
			return Lang.t("ведут к тебе на суд")
		"trial":
			return Lang.t("ждёт твоего слова")
		"out":
			return Lang.t("выводят")
		"boat":
			return Lang.t("везут на берег")
		"march":
			return Lang.t("ведут в острог")
		"part":
			return Lang.t("отпускают на берегу")
		"run":
			return Lang.t("сбежал, ловят")
	var t: String = {"hold": Lang.t("заперт в трюме"), "mast": Lang.t("привязан к мачте"), "rope": Lang.t("связан")}[h.how]
	if h.get("toil", false):
		t = Lang.t("на работах под присмотром")
	if float(h.get("ration", 1.0)) < 1.0:
		t += ", " + Lang.t("на урезанной пайке")
	match str(h.what):
		"sit":
			return t + ", " + Lang.t("ещё %s") % days_left(h)
		"cast":
			return t + ", " + (Lang.t("высадят у берега") if h.how != "rope" else Lang.t("скоро прогонят"))
		"jail":
			return t + ", " + Lang.t("ждёт острога")
	return t + ", " + Lang.t("ждёт решения")


# --- люди: см. Mate


## Шаг человека на суше: [куда, как быстро]. Пусто - живёт обычной жизнью.
func drive(b: Mate, q: Person, dt: float) -> Array:
	if s.host:
		var to := G.folk.culprit.lead(b, q)
		if not to.is_empty():
			return to
	var o := convoy.land(b, q, dt)
	if not o.is_empty():
		return o
	o = mutiny.land(b, q)
	if not o.is_empty():
		return o
	return Mischief.land(self, b, q, dt) if not deed.is_empty() else []


## То же на палубе. true - занят этим.
func aboard(b: Mate, q: Person, dt: float) -> bool:
	return convoy.ship(b, q, dt) or mutiny.ship(b, q, dt) or mutiny.deck(b, q, dt) or not deed.is_empty() and Mischief.ship(self, b, q, dt)


## Дела с этим человеком в разговоре. На воровстве - прямо сейчас.
func options(a: Acts, m: Dictionary) -> void:
	var name := Lang.t("Запереть в трюме") if how(m) == "hold" else Lang.t("Привязать к мачте") if how(m) == "mast" else Lang.t("Связать")
	if not mutiny.riot.is_empty():
		if mutiny.rebel(m) and not Brig.holds(s):
			a.list.push_front(Acts.act(Lang.t("Говорить с бунтовщиками"), "@talk", "", 0.0, func() -> void: G.hud.open("court", {"s": s, "riot": true})))
		return
	if not mutiny.ask.is_empty() and mutiny.ask.who == key(m):
		a.list.push_front(Acts.act(Lang.t("Ответить на требование"), "@talk", "", 0.0, func() -> void: G.hud.open("court", {"s": s, "demand": true})))
	if m.has("held"):
		a.list.push_front(Acts.act(Lang.t("Решить, что с ним делать"), "@talk", "", 0.0, func() -> void: G.hud.open("court", {"s": s, "m": m})))
		return
	var c := case_of(m)
	if c.is_empty():
		return
	a.list.push_front(Acts.act(Lang.t("Разобраться: %s") % KINDS[c.k].n, "@talk", "", 0.0, func() -> void: G.hud.open("court", {"s": s, "m": m})))
	a.list.push_front(Acts.act(name, "rope", "", 0.4, func() -> void:
		var bad := arrest(m)
		if bad != "":
			G.say(bad, "bad")))


## Конвою не до того: начался бунт.
func runs_stop_all() -> void:
	for r: Convoy.Run in convoy.runs.values():
		if not r.m.has("held"):
			convoy.stop(r.m)


## Всех отпустить без последствий: отряда больше нет.
func runs_clear() -> void:
	for r: Convoy.Run in convoy.runs.values():
		convoy.stop(r.m)
	convoy.runs.clear()
	mutiny = Mutiny.new(self)
	mercy.clear()
	purse.clear()
	slips.clear()
	ruin.list.clear()
	greed = 0.0
	deed = {}
	cases.clear()
	moods.clear()


# --- сохранение


func save() -> Dictionary:
	return {"cases": cases.duplicate(true), "deed": {"who": deed.who, "k": deed.k, "got": deed.get("got", {}), "pal": deed.pal} if not deed.is_empty() else {}, "moods": moods.duplicate(true), "book": book.duplicate(true), "ask": ask, "next": _next, "calm": _calm, "mercy": mercy, "purse": purse.duplicate(true), "greed": greed, "slips": slips.duplicate(true), "outlaw": outlaw, "next_act": next_act, "voted": voted, "mutiny": mutiny.save()}


func restore(d: Dictionary) -> void:
	cases = d.get("cases", [])
	moods = d.get("moods", [])
	book = d.get("book", [])
	ask = d.get("ask", false)
	mercy = d.get("mercy", [])
	purse = d.get("purse", [])
	greed = float(d.get("greed", 0.0))
	slips = d.get("slips", [])
	outlaw = float(d.get("outlaw", 0.0))
	next_act = float(d.get("next_act", -1.0))
	voted = float(d.get("voted", -9.0))
	mutiny.restore(d.get("mutiny", {}))
	_next = int(d.get("next", 1))
	_calm = float(d.get("calm", 0.0))
	deed = {}
	var o: Dictionary = d.get("deed", {})
	if not o.is_empty():
		deed = {"who": o.who, "k": o.k, "step": "go", "t": 0.0, "late": 0.0, "pal": o.get("pal", "")}
		if not (o.get("got", {}) as Dictionary).is_empty():
			deed.got = o.got
	for m: Dictionary in s.mates:
		if m.has("held") and not m.held.step in ["in", "seize"]:
			# Посреди дороги запись не продолжить: конвой начнёт её заново с того места, где стоит.
			m.held.step = "in" if m.held.step in ["boat", "march", "part", "out", "trial", "bring"] else "seize"
