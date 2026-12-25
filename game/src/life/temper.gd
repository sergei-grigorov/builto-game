class_name Temper
## Нрав старшего. Правила духа для всех одни: и для игрока, и для капитана после бунта, и для вожака чужого отряда. У каждого один-два
## признака на всю жизнь, и раз в два-четыре дня они выливаются в поступок. Кто-то это видит, дух падает, а упал низко - люди выбирают
## другого. Не упёрся - обошлось без драки.

static var TRAITS: Dictionary = Lang.deep({"greedy": "жадный", "rude": "грубый", "coward": "трусоватый", "clumsy": "неумеха", "drunk": "любит выпить", "fair": "справедливый"})
## Поступок -> что останется на душе и насколько тяжело.
static var DEEDS: Dictionary = Lang.deep({
	"skim": {"w": "старший гребёт из общего себе", "k": 0.26}, "stint": {"w": "старший зажал долю", "k": 0.18},
	"wrong": {"w": "старший наказал невиновного", "k": 0.30}, "crony": {"w": "старший спустил приятелю кражу", "k": 0.22},
	"strip": {"w": "старший обобрал своих", "k": 0.6}, "flee": {"w": "старший струсил", "k": 0.20}, "spoil": {"w": "старший сгубил припасы", "k": 0.18},
	"ground": {"w": "старший посадил судно на мель", "k": 0.24}, "late": {"w": "старший дотянул до пустого котла", "k": 0.20},
	"doze": {"w": "старший пьяный проспал вахту", "k": 0.20}, "even": {"w": "старший делит поровну", "k": -0.14},
})
const LOW := -0.2  # ниже этого выбирают другого
const REST := 1.0  # суток между выборами
const TRUST := 5  # с таким доверием в чужом отряде выберут и игрока


## Один-два признака, всегда одни и те же.
static func of(m: Dictionary) -> Array[String]:
	var home: Dictionary = G.folk.villages.get(m.get("village", ""), {}) if G.folk else {}
	var a := Kin.root(home, int(m.get("index", 0))) if home.has("alias") else [m.get("village", ""), m.get("index", 0)]
	return _roll(absi(hash([a[0], a[1], "temper"])))


static func _roll(n: int) -> Array[String]:
	var all: Array = TRAITS.keys()
	var out: Array[String] = [str(all[n % all.size()])]
	var two := str(all[(n / 7) % all.size()])
	if (n / 53) % 2 == 0 and not two in out and not (two == "fair" and out[0] in ["greedy", "rude"]) and not (out[0] == "fair" and two in ["greedy", "rude"]):
		out.append(two)
	return out


static func word(m: Dictionary) -> String:
	return ", ".join(of(m).map(func(t: String) -> String: return TRAITS[t]))


## Старший этих людей, если это не игрок: вожак чужого отряда, капитан чужого судна или свой капитан, пока игрока нет на борту.
static func boss(s: Squad) -> Dictionary:
	if s.mates.is_empty():
		return {}
	if s.host:
		return s.mates[0]
	if s.sea and is_instance_valid(s.vessel) and G.player.deck != s.vessel:
		for m: Dictionary in s.mates:
			if m.get("cap", false) and not m.has("held"):
				return m
	return {}


## Раз в секунду из Court.tick.
static func tick(c: Court) -> void:
	var m := boss(c.s)
	if m.is_empty() or m.has("held"):
		return
	if c.next_act < 0.0:
		c.next_act = G.sky.time + G.rng.randf_range(1.0, 3.0)
	elif G.sky.time > c.next_act:
		c.next_act = G.sky.time + G.rng.randf_range(2.0, 4.0)
		act(c, m, pick(c.s, m))
	if c.s.host and Regard.spirit(c.s) < LOW and G.sky.time > c.voted + REST and not Brig.holds(c.s):
		Court.vote(c.s)


## Во что нрав выльется сегодня.
static func pick(s: Squad, m: Dictionary) -> String:
	var all: Array[String] = []
	for t in of(m):
		all.append_array({"greedy": ["skim", "stint"], "rude": ["wrong", "crony"], "coward": ["flee"], "clumsy": ["ground", "late"] if s.sea else ["spoil", "late"], "drunk": ["doze"], "fair": ["even"]}[t])
	var out := all[G.rng.randi() % all.size()]
	return "strip" if out == "skim" and G.rng.randf() < 0.12 else out


## Поступок по-настоящему: вещи уходят из запаса, человека вяжут, старший спит. Возвращает, что вышло.
static func act(c: Court, m: Dictionary, what: String) -> String:
	var s := c.s
	var near := c.at(m).distance_to(G.player.global_position) < 60.0
	var k := 1.0
	match what:
		"strip":
			# Забрал почти всё: ждать не станут - выбирают другого, а этого под стражу за кражу.
			_skim(s, m, 0.85)
			Court.seen(s, what, "")
			var new := Court.vote(s)
			if not new.is_empty() and not m.has("held") and m in s.mates and c.refuse(m) == "":
				c.cases.push_front({"no": c._next, "k": "steal", "t": G.sky.time, "who": Court.key(m), "got": m.get("sack", {}), "by": Lang.t("все"), "sus": [], "tell": 0.0, "told": true, "shut": false})
				c._next += 1
				m.erase("sack")
				c.arrest(m, new.get("name", ""))
				c.sentence(m, "sit", 3, new.get("name", ""))
			return what
		"skim":
			k = _skim(s, m, G.rng.randf_range(0.2, 0.35))
			if k <= 0.0:
				what = "stint"
				k = 1.0
		"spoil":
			for id in Squad.EAT:
				s.store[id] = s.count(id) - s.count(id) / 5 if s.count(id) > 0 else 0
		"late":
			for o: Dictionary in s.mates:
				o.fed = minf(float(o.fed), G.sky.time - Squad.MEAL * 1.5)
		"wrong", "crony":
			var list := s.mates.filter(func(o: Dictionary) -> bool: return not is_same(o, m) and not o.has("held") and not o.get("cap", false))
			if list.is_empty():
				return ""
			var o: Dictionary = list[G.rng.randi() % list.size()]
			if what == "crony":
				_skim(s, o, 0.12)
			elif near and s.mates.size() > 2 and c.arrest(o, m.name) == "":
				c.sentence(o, "sit", 1, m.name)
				k = 0.4  # остальное добавит сам арест без вины: см. Court._wrong
		"doze":
			if near and c.deed.is_empty():
				c.begin(m, "sleep")
	if s.host is Gang.Band and what == "stint" and (s.host as Gang.Band).me:
		(s.host as Gang.Band).fine += 2
	var eyes := c.around(m)
	G.folk.culprit.plot.spot(s, m, what)
	Court.seen(s, what, eyes[G.rng.randi() % eyes.size()].name if not eyes.is_empty() else "", k)
	return what


## Отгрести долю общего запаса себе в мешок. Возвращает, насколько это заметно.
static func _skim(s: Squad, m: Dictionary, part: float) -> float:
	var all := 0.0
	var got := 0.0
	var sack: Dictionary = m.get_or_add("sack", {})
	for id: String in s.store.keys():
		if not Items.has(id) or s.count(id) <= 0:
			continue
		all += Court.value(id) * s.count(id)
		if id in Squad.EAT or id == "coin":
			var n := int(ceilf(s.count(id) * part))
			s.add(id, -n)
			sack[id] = int(sack.get(id, 0)) + n
			got += Court.value(id) * n
	return clampf(got / maxf(1.0, all) * 3.0, 0.0, 1.5)


## Насколько человеку верят как старшему.
static func trust(m: Dictionary) -> float:
	var k := float(absi(hash([m.name, m.get("index", 0), "trust"])) % 100) * 0.006 + minf(0.3, (G.sky.time - float(m.get("since", G.sky.time))) * 0.02)
	for t in of(m):
		k += {"greedy": -0.3, "rude": -0.35, "coward": -0.2, "clumsy": -0.15, "drunk": -0.25, "fair": 0.5}[t]
	return k


# --- деревня


## Дух деревни от того, как ею правят, от -1.4 до 0.8. Доброе имя игрока тут ни при чём: см. v.rep.
static func spirit(v: Dictionary) -> float:
	return Court.sum_of(v.get("moods", []))


static func stir_village(v: Dictionary, d: Dictionary, by: String, k: float) -> void:
	var list: Array = v.get_or_add("moods", [])
	Court.stir(list, d.w, -float(d.k) * k, 8.0)  # в деревне помнят дольше, чем в походе
	if by != "" and float(d.k) > 0.0 and v.get("seen", false) and G.flat(v.p).distance_to(G.flat(G.player.global_position)) < 70.0:
		G.say(Lang.t("%s: %s рассказывает, %s") % [v.name, by, d.w], "bad")


## Кого выберут главой: из взрослых жителей, кому верят больше. now - нынешний {"index"} или {"me": true}, mine - вера игроку.
static func choose(v: Dictionary, now := {}, mine := -9.0) -> Dictionary:
	var best := {}
	var bs := -9.0
	for i in Kin.ids(v).slice(0, 14):
		if int(now.get("index", -1)) == i:
			continue
		var m := {"village": v.id, "index": i, "name": Person.name_of(v, i)}
		var k := trust(m)
		if k > bs:
			bs = k
			best = m
	for q: Dictionary in v.get("moods", []):
		q.k = float(q.k) * (0.3 if float(q.k) < 0.0 else 1.0)
	Court.stir(v.get_or_add("moods", []), Lang.t("выбрали нового старшего"), 0.4, 6.0)
	return {"me": true} if mine > bs and not now.has("me") else best


# --- чужие суда в рейсе: команды отрядом у них нет, поэтому только счёт


## Нрав капитана этого рейса. no - который он по счёту: сместили одного - у другого свой.
static func skipper(t: Dictionary) -> Array[String]:
	return _roll(absi(hash([t.get("from", ""), int(t.get("id", 0)), int(t.get("cap_no", 0)), "temper"])))


static func sail(t: Dictionary) -> void:
	if not t.has("temper_t"):
		t.temper_t = G.sky.time + G.rng.randf_range(1.0, 3.0)
		t.air = 0.6
	if G.sky.time < float(t.temper_t):
		return
	t.temper_t = G.sky.time + G.rng.randf_range(2.0, 4.0)
	var all := skipper(t)
	var trait_: String = all[G.rng.randi() % all.size()]
	var what: String = {"greedy": "skim", "rude": "wrong", "coward": "flee", "clumsy": "ground", "drunk": "doze", "fair": "even"}[trait_]
	var on: bool = is_instance_valid(t.get("ship")) and G.player.deck == t.ship
	if what == "skim":
		for id: String in t.get("load", {}):
			t.load[id] = int(ceilf(float(t.load[id]) * 0.85))
	elif what == "ground" and not on:
		t.t = float(t.get("t", 0.0)) + 0.08  # вдали от глаз просто опоздает
	t.air = clampf(float(t.air) - float(DEEDS[what].k) * (0.4 if "fair" in all else 1.0), -1.0, 1.0)
	if on:
		G.say(Lang.t("Матросы шепчутся: %s") % DEEDS[what].w, "bad" if what != "even" else "")
	if float(t.air) < LOW:
		t.cap_no = int(t.get("cap_no", 0)) + 1
		t.air = 0.4
		if on:
			G.say(Lang.t("Команда сместила капитана и выбрала другого: %s") % ", ".join(skipper(t).map(func(q: String) -> String: return TRAITS[q])), "")
