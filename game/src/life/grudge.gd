class_name Grudge
extends RefCounted
## Друг врага. Две деревни воюют, а игрок помогает одной из них. Пока у другой об этом не слышали, он для неё прохожий, а
## дойдёт молва - косятся и гонят за околицу, потом бьют, потом встречают вчетвером: или отдавай всё, или убьём. Своё доброе
## имя смягчает. Кто помогает обеим сторонам, того не тронут, но и не поверят: имя у них растёт хуже, в отряд идут неохотно.

const MEMORY := 10.0  # суток помнят, кому игрок помогал
const MUCH := 4.0  # столько хороших дел врагу - и обида сильнее некуда
const EDGE := 46.0  # околица, м от середины деревни
const ROAD := 125.0  # дальше по дороге уже не встречают
const SILENCE := 20.0  # столько ждут ответа, потом решают сами
const ALL := 4.0  # отдал всё - столько суток не трогают
const PART := 2.0  # откупился
const FRIEND := 40  # с таким именем он там свой
# Насколько помощь заметна врагу: накормить голодных - не то же, что вооружить или пойти в бой. Единица - доброе дело на 12 очков.
const WEIGHT: Dictionary = {"stuff": 1.0, "trade": 1.0, "arms": 2.0, "fight": 1.6, "work": 0.6, "teach": 0.6, "food": 0.3, "cure": 0.3}
const DEED := 12.0
const HARD := [0.08, 0.35, 0.70]  # с какой обиды гонят, бьют, грабят
enum {NONE, GRUMBLE, ASK, BEAT, ROB}
const CALM := {"lvl": NONE, "raw": NONE, "k": 0.0, "foe": "", "split": 0.0}

var row: Row = null  # идущая ссора, одна на весь мир
var robbed: Dictionary = {}  # последний грабёж: {v, foe, t, sum}, told - уже пожаловался
var avenge: Dictionary = {}  # свои собираются отплатить: {a, b, t}
var news: Array = []  # кому ещё дойдёт, что игрок дал сдачи: {v, by, t}
var _mem: Dictionary = {}
var _in: Dictionary = {}  # сколько секунд игрок на глазах у деревни
var _hush: Dictionary = {}  # о чём недавно уже сказали
var _tick := 2.0
var _pal := 0.0


# --- кому помогал и кто об этом знает


## Игрок помог деревне делом; n - сколько очков доброго имени оно стоит.
func helped(v: Dictionary, what: String, n: float) -> void:
	if n <= 0.0 or not WEIGHT.has(what) or not G.folk.villages.has(v.get("id", "")):
		return
	G.folk.gossip.aid(v, n / DEED * float(WEIGHT[what]))
	_mem.clear()


## Торговля - тоже помощь: сотня монет оборота идёт за доброе дело, оружие и железо - вдвое.
func traded(v: Dictionary, id: String, cost: int) -> void:
	G.folk.graves.offered(v, id)
	helped(v, "arms" if arms(id) else "trade", cost * 0.01 * DEED)


static func arms(id: String) -> bool:
	return float(Items.get_def(id).get("tool", {}).get("dmg", 0.0)) >= 20.0 or id in ["arrow", "bullet", "gunpowder", "cannon", "ingot_bronze", "ingot_iron", "ingot_steel"]


func foes(v: Dictionary, id: String) -> bool:
	return G.folk.war.wars.any(func(w: Dictionary) -> bool: return w.a == v.get("id", "") and w.b == id or w.b == v.get("id", "") and w.a == id)


## Слух о помощи дошёл. Волнует он только тех, кто с этой деревней воюет.
func heard(v: Dictionary, a: Dictionary, from := "") -> void:
	_mem.clear()
	if not foes(v, a.v) or not v.get("seen", false) or _quiet("heard" + str(v.id), 0.8):
		return
	var pal: String = G.folk.villages[a.v].name
	G.say(Lang.t("%s: гости из деревни %s рассказали, что ты водишься с деревней %s. А они враждуют") % [v.name, from, pal] if from != "" else Lang.t("%s: сюда дошло, что ты водишься с деревней %s. А они враждуют") % [v.name, pal], "bad")


## Враг видел помощь своими глазами: в бою молвы не ждут.
func saw(v: Dictionary, pal: Dictionary) -> void:
	for a: Dictionary in G.folk.gossip.good:
		if a.v == pal.id and G.sky.time - float(a.t) < 0.5:
			(v.get_or_add("told", {}) as Dictionary)[a.id] = 1.0
	_mem.clear()


## Говорили ли об этом недавно. Нет - запомнить, что сказали сейчас.
func _quiet(what: String, days: float) -> bool:
	if float(_hush.get(what, -1.0)) > G.sky.time:
		return true
	_hush[what] = G.sky.time + days
	return false


## Сколько добра видел от игрока pal, насколько об этом знает v. Старое забывается.
func _sum(pal: String, v: Dictionary, since: float) -> float:
	var told: Dictionary = v.get("told", {})
	var n := 0.0
	for a: Dictionary in G.folk.gossip.good:
		if a.v == pal and told.has(a.id) and float(a.get("u", a.t)) >= since:
			n += float(a.k) * clampf(1.0 - (G.sky.time - float(a.t)) / MEMORY, 0.0, 1.0) * lerpf(0.6, 1.0, float(told[a.id]))
	return n


## Как деревня смотрит на игрока из-за своей войны: {lvl - на что решится, raw - без перемирия, k - обида, foe, split - насколько
## он и нашим, и вашим}.
func mood(v: Dictionary) -> Dictionary:
	if G.folk.war.wars.is_empty() or not v.has("id"):
		return CALM
	var now := Time.get_ticks_msec()
	var m: Dictionary = _mem.get(v.id, {})
	if m.is_empty() or now > int(m.till):
		m = _mood(v)
		m.till = now + 1500
		_mem[v.id] = m
	return m


func _mood(v: Dictionary) -> Dictionary:
	var out := CALM.duplicate()
	var rep := float(v.get("rep", 0)) / 100.0
	for w: Dictionary in G.folk.war.wars:
		if w.a != v.id and w.b != v.id:
			continue
		var pal: String = w.b if w.a == v.id else w.a
		var theirs := _sum(pal, v, -1.0)
		if theirs < 0.05 or not G.folk.villages.has(pal):
			continue
		var both := minf(_sum(v.id, v, float(w.since)), _sum(pal, v, float(w.since)))
		if both > 0.1:
			out.split = maxf(out.split, clampf(both * 0.5, 0.05, 1.0))
		var k := theirs / MUCH * (1.0 - clampf(rep, 0.0, 0.6)) * (1.0 + clampf(-rep, 0.0, 0.5))
		if k <= float(out.k):
			continue
		out.k = k
		out.foe = pal
		out.raw = ROB if k >= HARD[2] else BEAT if k >= HARD[1] else ASK if k >= HARD[0] else GRUMBLE
		if _sum(v.id, v, -1.0) >= theirs * 0.5:
			out.raw = GRUMBLE  # помогал и им: ворчат, но не трогают
	out.lvl = mini(out.raw, GRUMBLE) if G.sky.time < float(v.get("truce", -1.0)) else out.raw
	return out


# --- и нашим, и вашим


## Насколько игрок двуличен в глазах деревни, 0..1: помогает и ей, и тому, с кем она воюет, и ей об этом рассказали.
func split(v: Dictionary) -> float:
	return mood(v).split


## Доля, с какой здесь растёт доброе имя.
func trust(v: Dictionary) -> float:
	var s := split(v)
	return lerpf(0.8, 0.5, s) if s > 0.0 else 1.0


## Во сколько раз реже соглашаются идти в отряд.
func lure(v: Dictionary) -> float:
	var s := split(v)
	return lerpf(0.6, 0.3, s) if s > 0.0 else 1.0


static func both(q: Person) -> String:
	return [Lang.t("И нашим, и вашим... Не, не пойду"), Lang.t("Сегодня ты за нас, завтра за них. Нет, я лучше дома"), Lang.t("Определись сперва, чей ты, а потом людей зови")][q.seed_v % 3]


# --- что говорят


func refusal(q: Person) -> String:
	var m := mood(q.village)
	return Lang.t("Ты с деревней %s хлеб делишь. Там людей и ищи") % G.folk.villages[m.foe].name if int(m.raw) >= ASK else ""


## Чем встретят в разговоре. Пусто - как всех.
func word(v: Dictionary) -> String:
	if outcast(v):
		return Lang.t("Ты под стражей. Отсидишь, тогда и поговорим.") if not G.folk.jail.on.is_empty() else Lang.t("Тебя отсюда выгнали. Без даров разговора не будет.")
	var m := mood(v)
	if int(m.raw) >= ASK:
		var pal: String = G.folk.villages[m.foe].name
		return Lang.t("Ты с деревней %s хлеб делишь, а они нам враги. Торговать с тобой не будем.") % pal if shuns(v) else Lang.t("Слышали мы, что ты водишься с деревней %s. Говори быстро и уходи.") % pal
	if float(m.split) > 0.0:
		return Lang.t("И нашим, и вашим... Не поймёшь, чей ты. Ну, говори, зачем пришёл.")
	if G.sky.time - float(v.get("proud", -99.0)) < 2.0:
		return Lang.t("Слышали, как ты отделал наших врагов. Свой человек, заходи!")
	return ""


## Выгнан и ещё не прощён или сидит у них: какая уж тут торговля.
static func outcast(v: Dictionary) -> bool:
	var on := G.folk.jail.on
	return v.has("banned") and G.sky.time >= float(v.get("pass", 0.0)) or not on.is_empty() and on.v == v.get("id", "")


## Не торгуют совсем.
func shuns(v: Dictionary) -> bool:
	if outcast(v):
		return true
	var m := mood(v)
	return int(m.lvl) >= BEAT or int(m.lvl) >= ASK and v.has("spurn")


## Во сколько раз для него дороже.
func dear(v: Dictionary) -> float:
	return 1.3 if int(mood(v).raw) >= ASK else 1.0


## Житель узнал игрока: вместо приветствия хмурится. true - руки не подаст.
func scowl(q: Person) -> bool:
	var m := mood(q.village)
	if int(m.lvl) < GRUMBLE:
		return false
	if not _quiet("scowl" + str(q.village.id), 0.2):
		G.say("%s: %s" % [q.pname, Lang.t("и нашим, и вашим... Чей ты вообще?") if float(m.split) > 0.0 else Lang.t("глядите, кто пришёл. Дружок деревни %s") % G.folk.villages[m.foe].name], "bad")
	return true


# --- время идёт


func tick(dt: float) -> void:
	if row != null:
		row.run(dt)
		if row != null and row.over:
			row = null
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 2.0
	_tell()
	_pay_back()
	if G.folk.war.wars.is_empty():
		_in.clear()
		return
	_pals()
	if row != null or not _may():
		return
	var me := G.flat(G.player.global_position)
	for w: Dictionary in G.folk.war.wars:
		for id: String in [w.a, w.b]:
			var v: Dictionary = G.folk.villages.get(id, {})
			if v.is_empty() or not v.get("ready", false) or v.has("empty"):
				continue
			var d := G.flat(v.p).distance_to(me)
			if d > ROAD + 20.0:
				_in.erase(id)
				continue
			if d < 40.0 and not v.has("met"):
				v.met = G.sky.time
			_in[id] = float(_in.get(id, 0.0)) + 2.0
			if ripe(v, d) and G.rng.randf() < (0.25 if d < 40.0 else 0.10) and start(v, plan(v)):
				return


## Пора ли: человека знают, он тут не первый день и уже успел намозолить глаза, а с прошлого раза прошли сутки.
func ripe(v: Dictionary, d: float) -> bool:
	var lvl := int(mood(v).lvl)
	if lvl < ASK or v.has("wanted") or v.has("banned") or G.sky.time < float(v.get("spite", -1.0)) or float(_in.get(v.id, 0.0)) < 14.0:
		return false
	if not v.has("met") or G.sky.time < float(v.met) + 0.12:
		return false
	return d < 38.0 or lvl == ROB and d > EDGE + wide(v) and d < ROAD


## Не к спеху: ночью спят, а игроку сейчас не до них - он в пути, на судне, под стражей, под землёй, с просителем или в чужом бою.
func _may() -> bool:
	var p := G.player
	var h := G.sky.hour()
	if p.dead or p.asleep or p.vehicle != null or p.deck != null or p.in_water or G.hud.is_open() or not G.folk.jail.on.is_empty() or not G.folk.war.raid.is_empty() or h < 6.5 or h > 19.8:
		return false
	if p.global_position.y < G.world.top(p.global_position.x, p.global_position.z) - 3.0:
		return false
	return not G.folk.people.any(func(q: Person) -> bool:
		return is_instance_valid(q) and q.brain != null and q.global_position.distance_to(p.global_position) < 40.0 and (q.brain is Envoy and not (q.brain as Envoy).gone or q.brain is Jail.Taker or q.brain is Jail.Usher or q.brain is Exodus.Nomad and (q.brain as Exodus.Nomad).band.has("ring")))


static func wide(v: Dictionary) -> float:
	return 24.0 if v.get("city", false) else 0.0


## Сколько своих рядом с игроком; стражник идёт за двоих.
static func power() -> float:
	var n := 0.0
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q != null and not s._aboard(q) and not m.get("away", false) and q.global_position.distance_to(G.player.global_position) < 26.0:
				n += 2.0 if m.get("trade", "") == "guard" or m.get("role", "") == "guard" else 1.0
	return n


## На что решатся сейчас: с людьми за спиной игрока связываться не спешат, а с пустым рюкзаком и грабить незачем.
func plan(v: Dictionary) -> int:
	var lvl := int(mood(v).lvl)
	var p := power()
	if lvl == ASK and v.has("spurn"):
		lvl = BEAT  # в прошлый раз просили по-хорошему
	if lvl == ROB and (p >= 6.0 or p >= 3.0 and G.rng.randf() < p / 6.0 or worth() < 12.0):
		lvl = BEAT
	if lvl == BEAT and p >= 4.0:
		lvl = ASK
	return lvl


## Дружба с деревней - сама по себе новость, даже если давно ей не помогал.
func _pals() -> void:
	_pal -= 2.0
	if _pal > 0.0:
		return
	_pal = 30.0
	for w: Dictionary in G.folk.war.wars:
		for id: String in [w.a, w.b]:
			var v: Dictionary = G.folk.villages.get(id, {})
			if not v.is_empty() and v.get("seen", false) and is_friend(v) and not G.folk.gossip.good.any(func(a: Dictionary) -> bool: return a.v == id and G.sky.time - float(a.t) < 3.0):
				G.folk.gossip.aid(v, 1.2 + 0.6 * Regard.fame(v))
				_mem.clear()


static func is_friend(v: Dictionary) -> bool:
	return int(v.rep) >= FRIEND or int(v.rep) >= 25 and float(v.get("kind", 0.0)) >= 1.5


# --- ссора


## Седые в драку не лезут, а детей тем более не пускают.
static func old(s: int, v: Dictionary) -> bool:
	return Person.mane(s, v).is_equal_approx(Color(Person.HAIR[-1]))


## Кто может выйти к игроку: взрослые, на ногах, не при деле. Сперва мужики, сперва ближние.
static func hands(v: Dictionary) -> Array[Person]:
	var out: Array[Person] = []
	for q in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q.guest and not q.kid and not q.dead and q.brain == null and q.state != "sleep" and q.hp >= 40.0 and not Kin.is_old(v, q.index) and (q._steps.is_empty() or not q._steps[0].has("ride")):
			out.append(q)
	var me := G.player.global_position
	var far := func(q: Person) -> float: return q.global_position.distance_to(me) + (40.0 if q.woman else 0.0)
	out.sort_custom(func(a: Person, b: Person) -> bool: return far.call(a) < far.call(b))
	return out


## Начать. На дороге, где деревня уже не видна, выходят из-за деревьев.
func start(v: Dictionary, lvl: int) -> bool:
	if row != null or lvl < ASK:
		return false
	var m := mood(v)
	var pal: Dictionary = G.folk.villages.get(m.foe, {})
	if pal.is_empty():
		return false
	var r := Row.new()
	r.v = v
	r.pal = pal
	r.k = m.k
	var men := hands(v)
	if G.flat(v.p).distance_to(G.flat(G.player.global_position)) > EDGE + wide(v):
		if lvl != ROB:
			return false
		r.road = true
		men = _ambush(v, 4 if float(m.k) > 0.9 else 3)
	elif lvl == ROB and men.size() < 3:
		lvl = BEAT
	r.lvl = lvl
	var n := mini(men.size(), 1 if lvl == ASK else 1 + int(float(m.k) > 0.45) if lvl == BEAT else 3 + int(float(m.k) > 0.9 or power() > 0.0))
	if n == 0:
		return false
	v.spite = G.sky.time + 1.0
	for i in n:
		r.enlist(men[i])
	row = r
	return true


## Люди на дороге: появляются там, куда игрок не смотрит. В деревне их меньше не станет: это те, кто в отлучке.
func _ambush(v: Dictionary, n: int) -> Array[Person]:
	var out: Array[Person] = []
	if int(v.pop) < n + 1:
		return out
	var me := G.player.global_position
	var way := (((v.p as Vector3) - me) * Vector3(1, 0, 1)).normalized()
	var at := Vector3.INF
	for i in 11:
		var p := me + way.rotated(Vector3.UP, (i + 1) / 2 * 0.5 * (1 if i % 2 else -1)) * 30.0
		if G.world.water_level(p.x, p.z) < -900.0 and (Comings.behind(p) or Rim.hidden(Vector3(p.x, G.world.top(p.x, p.z), p.z))):
			at = p
			break
	if at == Vector3.INF:
		return out
	var i := 300
	while out.size() < n:
		i += 1
		var s := hash([v.id, i])
		if s % 2 == 0 or old(s, v):
			continue
		out.append(Brain.spawn(v, i, ["hunter", "builder", "smith"][out.size() % 3], at + way.cross(Vector3.UP) * (out.size() - 1.5) * 1.6, Brain.new()))
	return out


## Своих в драке не бросают: люди игрока, что рядом, бьются за него. Пусто - драки нет.
func stand_by(b: Mate, q: Person, dt: float) -> Array:
	if row == null or row.step != "fight" or q.global_position.distance_to(G.player.global_position) > 26.0:
		return []
	if not q._steps.is_empty():
		b.s._free(q)
	q._get_up()
	b.tool = Folk.arm(q.village, "axe" if q.seed_v % 3 else "spear")
	var id := q.get_instance_id()
	row.pals[id] = float(row.pals.get(id, 0.4)) - dt
	var to: Person = null
	for o in row.men:
		if row.able(o) and (to == null or o.global_position.distance_to(q.global_position) < to.global_position.distance_to(q.global_position)):
			to = o
	if to == null:
		return []
	var v := Brain.to(q, to.global_position)
	if q.hp < 18.0:
		q.state = "walk"
		return [-v.normalized(), 3.4 if v.length() < 9.0 else 0.0]  # раненый отходит за спины
	if v.length() > 1.6:
		q.state = "walk"
		return [v.normalized(), 4.4 if v.length() > 5.0 else 3.2]
	q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 8.0))
	b.task = "hew"
	if float(row.pals[id]) < 0.0:
		row.pals[id] = G.rng.randf_range(1.0, 1.5)
		q._work = 0.0
		G.snd.any("thud", 1, q.global_position + Vector3(0, 1, 0), -3.0)
		to.hurt(minf(9.0 + 3.0 * Folk.tier(q.village), maxf(1.0, to.hp - 4.0)), q.global_position, q)  # бьют, чтобы отстал, а не насмерть
	return [Vector3.ZERO, 0.0]


# --- добыча


static func worth() -> float:
	var bag := G.player.bag
	var n := 0.0
	for st: Dictionary in bag.slots + [bag.left]:
		if not st.is_empty():
			n += Folk.price(st.id) * int(st.get("n", 1))
	return n


## Чем откупиться на долю k от всего добра: сперва монеты, потом самое дорогое. [[вещь, сколько], ...]
static func portion(k: float) -> Array:
	var bag := G.player.bag
	var ids: Array[String] = []
	for st: Dictionary in bag.slots + [bag.left]:
		if not st.is_empty() and not st.id in ids and Folk.price(st.id) > 0:
			ids.append(st.id)
	ids.sort_custom(func(a: String, b: String) -> bool: return a == "coin" if (a == "coin") != (b == "coin") else Folk.price(a) > Folk.price(b))
	var left := worth() * k
	var out := []
	for id in ids:
		var one := float(Folk.price(id))
		var n := mini(bag.count(id), ceili(left / one - 0.001))
		if n > 0 and left > 0.01:
			out.append([id, n])
			left -= n * one
	return out


## Вынуть из рюкзака n штук как есть: с износом, записями и всем прочим.
static func pull(id: String, n: int) -> Array:
	var bag := G.player.bag
	var out := []
	for i in range(Bag.SIZE, -1, -1):
		var st: Dictionary = bag.left if i == Bag.SIZE else bag.slots[i]
		if n <= 0 or st.is_empty() or st.id != id:
			continue
		var got := st.duplicate(true)
		got.n = mini(n, int(st.get("n", 1)))
		n -= got.n
		st.n = int(st.get("n", 1)) - got.n
		if int(st.n) <= 0:
			if i == Bag.SIZE:
				bag.left = {}
			else:
				bag.slots[i] = {}
		out.append(got)
	bag.touch()
	return out


## Всё, что при себе: рюкзак, пояс и вторая рука. Одежду не снимают.
static func strip() -> Array:
	var bag := G.player.bag
	var out := []
	for i in Bag.SIZE:
		if not bag.slots[i].is_empty():
			out.append(bag.slots[i])
			bag.slots[i] = {}
	if not bag.left.is_empty():
		out.append(bag.left)
		bag.left = {}
	bag.touch()
	return out


## Добыча уходит в деревню: монеты в казну, еда к общему столу, брёвна и камень на стройку, половина прочего на продажу, а
## остальное лежит в чулане. Оттуда его и вернут, если помирятся.
func take_in(v: Dictionary, pal: Dictionary, items: Array) -> void:
	var sum := 0.0
	var kept: Array = v.get_or_add("loot", [])
	for st: Dictionary in items:
		var n := int(st.get("n", 1))
		sum += Folk.price(st.id) * n
		if st.id == "coin":
			v.coins = int(v.coins) + n
			v.loot_c = int(v.get("loot_c", 0)) + n
		elif Items.get_def(st.id).has("food"):
			Larder.add(v, float(Items.get_def(st.id).food.fill) / 45.0 * n)
		elif Gifts.WORTH.has(st.id) and not st.has("l"):
			Gifts.send(v, st.id, n)
		else:
			var sold := n / 2 if Folk.price(st.id) > 0 and Bag.limit_of(st) > 1 and not st.has("x") else 0
			if sold > 0:
				v.stock[st.id] = int(v.stock.get(st.id, 0)) + sold
				st.n = n - sold
			kept.append(st)
	v.loot_by = pal.id
	robbed = {"v": v.id, "foe": pal.id, "t": G.sky.time, "sum": sum}


## У кого просить своё назад: у самих, если войны больше нет, или у тех, кто их побил. Пусто - просить нечего.
func owed(v: Dictionary) -> Dictionary:
	if v.has("loot") and not foes(v, v.loot_by) and G.folk.villages.get(v.loot_by, {}).get("lord", "") != v.id:
		return v
	for k: String in G.folk.villages:
		var b: Dictionary = G.folk.villages[k]
		if b.has("loot") and b.get("loot_by", "") == v.get("id", "") and b.get("lord", "") == v.id:
			return b
	return {}


## Вернуть: побеждённые отдают всё, что осталось, помирившиеся - больше половины. Проданного и съеденного уже не вернуть.
func give_back(v: Dictionary) -> String:
	var b := owed(v)
	if b.is_empty():
		return ""
	var beaten: bool = b.get("lord", "") == b.loot_by
	var list: Array = b.loot
	list.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return Folk.price(p.id) > Folk.price(q.id))
	var n := 0
	for i in list.size():
		if beaten or i % 5 != 1 and i % 5 != 3:
			G.player.bag.gain(list[i])
			n += 1
	var c := mini(int(b.coins), int(b.get("loot_c", 0)) if beaten else ceili(int(b.get("loot_c", 0)) * 0.5))
	if c > 0:
		b.coins = int(b.coins) - c
		G.player.bag.gain({"id": "coin", "n": c})
	for k: String in ["loot", "loot_c", "loot_by"]:
		b.erase(k)
	G.snd.ui("take")
	if n == 0 and c == 0:
		return Lang.t("Твоё давно разошлось: что съели, что продали. Не держи зла.")
	return Lang.t("Мы у них всё перетряхнули. Вот твоё, забирай.") if b != v else Lang.t("Что уцелело - твоё. Время было такое, не держи зла.")


## Есть ли у этой деревни причина выслушать жалобу: ограбили из-за дружбы с ней.
func plea(v: Dictionary) -> bool:
	return not robbed.is_empty() and robbed.foe == v.get("id", "") and not robbed.has("told") and G.sky.time - float(robbed.t) < MEMORY and int(v.rep) >= 0 and G.folk.villages.has(robbed.v)


## Пожаловаться своим: кто в силах - соберёт людей, кто слаб - поделится, чем может.
func complain(v: Dictionary) -> String:
	if not plea(v):
		return ""
	robbed.told = true
	var b: Dictionary = G.folk.villages[robbed.v]
	if foes(v, b.id) and avenge.is_empty() and int(v.rep) >= 20 and int(v.pop) >= 5 and War.might(v) > War.might(b) * 0.7:
		avenge = {"a": v.id, "b": b.id, "t": G.sky.time + G.rng.randf_range(0.06, 0.16)}
		return Lang.t("Своих не бросаем! Собираем людей, деревня %s за это ответит.") % b.name
	var n := mini(int(v.coins), clampi(int(float(robbed.sum) * 0.4), 6, maxi(6, int(v.coins) / 2)))
	v.coins = int(v.coins) - n
	if n > 0:
		G.player.bag.gain({"id": "coin", "n": n})
	if Larder.days(v) > 1.5:
		Larder.add(v, -2.0)
		G.player.bag.gain({"id": "bread", "n": 2})
	return Lang.t("Из-за нас ты пострадал. Бить их сейчас сил нет, но вот, возьми: %s.") % (Lang.t("хлеб и %d монет") % n if n > 0 else Lang.t("хлеб"))


func _pay_back() -> void:
	if avenge.is_empty() or G.sky.time < float(avenge.t):
		return
	var a: Dictionary = G.folk.villages.get(avenge.a, {})
	var b: Dictionary = G.folk.villages.get(avenge.b, {})
	if a.is_empty() or b.is_empty() or not foes(a, b.id):
		avenge = {}
		return
	if not G.folk.war.raid.is_empty():
		return
	if int(a.pop) < War.FEW or not War.rested(a) or not War.rested(b):
		avenge.t = G.sky.time + 0.5  # после прошлого набега ещё не отошли
		return
	avenge = {}
	G.say(Lang.t("%s: наши пошли на деревню %s, спросят за тебя") % [a.name, b.name], "ok")
	for w: Dictionary in G.folk.war.wars:
		if w.a == a.id and w.b == b.id or w.a == b.id and w.b == a.id:
			w.next = maxf(float(w.next), G.sky.time + War.RAID)
	G.folk.war.strike(a, b)


## Дошло до своих, что игрок дал сдачи их врагам.
func _tell() -> void:
	for e: Dictionary in news.duplicate():
		if G.sky.time < float(e.t):
			continue
		news.erase(e)
		var v: Dictionary = G.folk.villages.get(e.v, {})
		if v.is_empty() or v.has("empty"):
			continue
		G.folk.thanks(v, 5.0, "fight")
		v.proud = G.sky.time
		G.say(Lang.t("%s: слышали, как ты отделал людей из деревни %s. Молодец, спасибо!") % [v.name, e.by], "ok")
	for k: String in G.folk._live:
		var v: Dictionary = G.folk.villages[k]
		if v.has("spurn") and int(mood(v).raw) == NONE:
			v.erase("spurn")  # войны нет - и обиды нет


func save() -> Dictionary:
	return {"robbed": robbed, "avenge": avenge, "news": news}


func restore(d: Dictionary) -> void:
	robbed = d.get("robbed", {})
	avenge = d.get("avenge", {})
	news = d.get("news", [])
	row = null
	_mem.clear()


## Одна ссора от первого слова до последнего. Шаги: come - идут, say - просят уйти, menace - задирают, demand - ждут ответа,
## fight - драка, leave - расходятся.
class Row extends RefCounted:
	var v: Dictionary
	var pal: Dictionary  # из-за кого
	var lvl := ASK
	var k := 0.0
	var men: Array[Person] = []
	var pals: Dictionary = {}  # свои в драке: человек -> когда следующий удар
	var step := "come"
	var road := false
	var over := false
	var end := ""  # чем кончилось
	var left := SILENCE
	var tried := false  # уже пробовал уболтать
	var said := ""
	var _t := 0.0
	var _yaw := 0.0
	var _at := Vector3.ZERO
	var _still := 0.0
	var _far := 0.0
	var _warned := false
	var _hits := 0
	var _run := 0.0
	var _lost := false  # имя уже пострадало
	var _calm := 0

	func enlist(q: Person) -> void:
		var b := Bully.new()
		b.r = self
		b.i = men.size()
		b.ghost = q.guest
		q._drop_steps()
		q._get_up()
		q.state = "idle"
		q.brain = b
		men.append(q)

	func able(q: Variant) -> bool:
		return is_instance_valid(q) and not q.dead and q.brain is Bully and not (q.brain as Bully).out

	func ready() -> Array:
		return men.filter(able)

	func lead() -> Person:
		var a := ready()
		return a[0] if not a.is_empty() else null

	func speak(line: String, kind := "bad") -> void:
		said = line
		var q := lead()
		if q:
			G.say("%s: %s" % [q.pname, line], kind)

	func gone() -> bool:
		return G.flat(v.p).distance_to(G.flat(G.player.global_position)) > EDGE + Grudge.wide(v)

	## Где стоит i-й: дугой перед игроком, старший посередине.
	func spot(i: int) -> Vector3:
		var c := _at if step == "demand" else G.player.global_position
		var a: float = _yaw + [0.0, 0.72, -0.72, 1.40, -1.40][i % 5]
		var r := 2.1 if i == 0 else 2.4
		# За стеной не встают: у дома дуга сдвигается туда, откуда игрока видно.
		var o: Array = _turn.get(i, [])
		if o.is_empty() or Time.get_ticks_msec() > int(o[0]):
			o = [Time.get_ticks_msec() + 700, 0.0]
			for k: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
				if _clear(c, c + Vector3(sin(a + k), 0, cos(a + k)) * r):
					o[1] = k
					break
			_turn[i] = o
		a += float(o[1])
		return c + Vector3(sin(a), 0, cos(a)) * r

	var _turn := {}  # кто на сколько сдвинулся от стены: номер -> [до каких пор, угол]

	static func _clear(a: Vector3, b: Vector3) -> bool:
		return G.ray(a + Vector3(0, 1.2, 0), b + Vector3(0, 1.2, 0), G.LAYER_BUILD).is_empty()

	func run(dt: float) -> void:
		_t += dt
		var p := G.player
		if step == "leave":
			over = _t > 1.0
			return
		var q := lead()
		if q == null:
			finish("won" if step == "fight" else "off")
			return
		if p.dead:
			finish("killed" if lvl == ROB and step == "fight" else "off")
			return
		if p.vehicle != null or p.deck != null:
			finish("fled" if step == "fight" else "off")  # на борт за ним не лезут
			return
		var d := q.global_position.distance_to(p.global_position)
		match step:
			"come":
				_yaw = atan2(q.global_position.x - p.global_position.x, q.global_position.z - p.global_position.z)
				var near := ready().filter(func(o: Person) -> bool: return o.global_position.distance_to(p.global_position) < 4.2).size()
				if (d < 3.2 or near > 0) and not _clear(q.global_position, p.global_position):
					if _t > 45.0:
						finish("off")  # игрок за стеной: постояли и ушли, сквозь стену не грозят
				elif lvl < ROB and d < 3.2:
					_open()
				elif lvl == ROB and (near >= mini(3, ready().size()) or near >= 2 and _t > 16.0):
					_open()
				elif _t > 45.0 or d > 75.0:
					finish("off")
			"say":
				_ask(dt)
			"menace":
				if _t > 2.2:
					_go("fight")
			"demand":
				_wait(dt)
			"fight":
				_brawl(dt)

	func _go(to: String) -> void:
		step = to
		_t = 0.0
		if to == "fight":
			_run = 0.0
			for o in G.folk.people:
				if is_instance_valid(o) and o.village == v and o.kid and o.global_position.distance_to(G.player.global_position) < 16.0:
					o.flee(G.player.global_position)

	func _open() -> void:
		var name: String = pal.name
		match lvl:
			ASK:
				_go("say")
				_far = G.flat(v.p).distance_to(G.flat(G.player.global_position))
				speak(Lang.t("Ты с деревней %s хлеб делишь. Уходи, пока светло") % name)
			BEAT:
				_go("menace")
				speak(Lang.t("А, дружок деревни %s! Ну-ка, иди сюда") % name)
			ROB:
				_go("demand")
				_at = G.player.global_position
				speak(Lang.t("Дружишь с деревней %s? Или отдавай всё, или убьём") % name)
				G.snd.ui("ui_no")
				G.hud.open("rob", self)

	## Просят уйти: идёт к околице - провожают, стоит - второй раз скажут жёстче, а там и до кулаков недалеко.
	func _ask(dt: float) -> void:
		if gone():
			finish("left")
			return
		var d := G.flat(v.p).distance_to(G.flat(G.player.global_position))
		if d > _far + 0.6:
			_far = d
			_still = 0.0
		_still += dt
		if _still < (16.0 if not _warned else 12.0):
			return
		_still = 0.0
		if not _warned:
			_warned = true
			speak(Lang.t("Я сказал: уходи. Третий раз повторять не буду"))
			_shove(3.0)
			return
		v.spurn = true
		lvl = BEAT
		speak(Lang.t("Сам напросился!"))
		for o: Person in Grudge.hands(v):
			if men.size() < 2:
				enlist(o)
		_go("fight")

	## Толчок к околице.
	func _shove(dmg: float) -> void:
		var p := G.player
		var out := ((p.global_position - (v.p as Vector3)) * Vector3(1, 0, 1)).normalized()
		p.hurt(minf(dmg, maxf(0.0, p.health - 5.0)), Lang.t("Вытолкали из деревни"))
		p.velocity += out * 6.0 + Vector3(0, 1.8, 0)
		G.snd.any("thud", 1, p.global_position)

	func _wait(dt: float) -> void:
		left -= dt
		if G.player.global_position.distance_to(_at) > 6.0:
			speak(Lang.t("Стой! Держи его!"))
			_go("fight")
		elif left <= 0.0:
			_grab()

	func _brawl(dt: float) -> void:
		var p := G.player
		var near := 1e9
		for q: Person in ready():
			near = minf(near, q.global_position.distance_to(p.global_position))
		if ready().size() <= men.size() / 3:
			finish("won")
		elif lvl == BEAT and gone() and not road:
			finish("beaten" if _hits > 0 else "left")
		elif lvl == BEAT and _t > 40.0:
			finish("beaten")
		_run = _run + dt if near > 4.5 else maxf(0.0, _run - dt * 2.0)
		if step == "fight" and (near > 24.0 or _run > 12.0 or _t > 100.0):
			finish("fled")

	## Удар по игроку. С кулаками меру знают, с оружием - нет.
	func land(dmg: float) -> void:
		var p := G.player
		_hits += 1
		G.snd.any("thud", 1, p.global_position)
		if lvl == BEAT and (p.health - dmg < 28.0 or _hits >= 9):
			p.hurt(minf(dmg, maxf(0.0, p.health - 20.0)), Lang.t("побили жители"))
			finish("beaten")
			return
		p.hurt(dmg, Lang.t("убили в драке"))

	## Игрок ударил кого-то из них. Первым начал он - спрос обычный, а сами полезли - пусть на себя пеняют.
	func hit(q: Person) -> void:
		if step == "leave" and end == "won" and Time.get_ticks_msec() < _calm:
			return  # замах был ещё в драке
		if step in ["come", "say", "leave"]:
			finish("off")
			if road:
				v.rep = int(v.rep) - 15
				G.folk.gossip.bad(v, "hit", 15, true)
				(q.brain as Bully).out = true
				return
			for o in men:
				if able(o):
					o.brain = null
			q.brain = null
			return
		if not _lost:
			_lost = true
			v.rep = int(v.rep) - 4
		if step in ["menace", "demand"]:
			_close()
			_go("fight")
		if q.hp <= 22.0 and q.hp > 0.0 and q.brain is Bully and not (q.brain as Bully).out:
			(q.brain as Bully).out = true
			G.say(Lang.t("%s бросил драку и убегает") % q.pname, "ok")

	# --- ответы

	## Какую долю просят: добрая слава, угощения и люди за спиной сбавляют цену.
	func share() -> float:
		return clampf(0.55 - float(v.rep) / 250.0 - 0.05 * Grudge.power() - 0.03 * float(v.get("kind", 0.0)) + (0.12 if tried else 0.0), 0.2, 0.7)

	## Каков шанс уболтать. При людях и при своих за спиной игрока старший сговорчивее.
	func charm() -> float:
		var eyes := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and not q in men and q.state != "sleep" and q.global_position.distance_to(G.player.global_position) < 18.0).size()
		return clampf((0.42 if lvl == ASK else 0.20) + float(v.rep) / 160.0 + 0.06 * float(v.get("kind", 0.0)) + 0.05 * minf(Grudge.power(), 5.0) + 0.03 * mini(eyes, 5) - 0.3 * maxf(0.0, k - HARD[2]), 0.05, 0.85)

	func hope() -> String:
		var c := charm()
		return Lang.t("скорее всего, получится") if c > 0.55 else Lang.t("может получиться") if c > 0.3 else Lang.t("вряд ли получится")

	func give_all() -> void:
		if step != "demand":
			return
		G.folk.grudge.take_in(v, pal, Grudge.strip())
		finish("gave")

	func pay() -> void:
		if step == "demand":
			_buy(share())

	func _buy(part: float) -> void:
		var items := []
		for e: Array in Grudge.portion(part):
			items.append_array(Grudge.pull(e[0], e[1]))
		G.folk.grudge.take_in(v, pal, items)
		finish("paid")

	func persuade() -> void:
		if tried or not step in ["demand", "say"]:
			return
		if G.rng.randf() < charm():
			finish("talked")
			return
		tried = true
		if step == "say":
			_still += 6.0
			speak(Lang.t("Слышать ничего не хочу. Уходи"))
			return
		left = minf(left, 10.0)
		speak(Lang.t("Зубы не заговаривай! Теперь дороже выйдет"))

	func refuse() -> void:
		if step != "demand":
			return
		_close()
		# Народу у игрока немало: кто-то из них дрогнет ещё до драки.
		if G.rng.randf() < clampf(0.13 * Grudge.power(), 0.0, 0.75):
			speak(Lang.t("Ладно, не сегодня. Но мы ещё встретимся"))
			finish("backed")
			return
		speak(Lang.t("Ну, сам выбрал. Бей его!"))
		_go("fight")

	func flee() -> void:
		if step != "demand":
			return
		_close()
		speak(Lang.t("Стой! Держи его!"))
		_go("fight")
		for q: Person in ready():
			(q.brain as Bully).daze = 1.4  # не ждали: есть фора

	## Обещал уйти: ждут терпеливее.
	func agree() -> void:
		_still = -12.0
		speak(Lang.t("Вот и ступай. Я провожу"), "")

	## Молчит: берут сами, что ближе лежит.
	func _grab() -> void:
		G.say(Lang.t("Молчишь? Сами возьмём!"), "bad")
		_shove(6.0)
		_buy(minf(0.8, share() * 1.3))

	func _close() -> void:
		if G.hud.name_open == "rob":
			G.hud.close()

	func finish(how: String) -> void:
		if step == "leave":
			return
		_close()
		var q := lead()
		var who := q.pname if q else str(v.name)
		var now := G.sky.time
		var line := ""
		match how:
			"gave":
				v.truce = now + ALL
				line = Lang.t("Проваливай. Больше тебя не тронем")
			"paid":
				v.truce = now + PART
				line = Lang.t("Сойдёт. Иди, пока отпускаем")
			"talked":
				v.spite = now + 1.0
				line = Lang.t("Ладно, языком ты чесать умеешь. Ступай") if lvl == ROB else Lang.t("Ладно, побудь до вечера. Но мы смотрим")
			"left":
				v.erase("spurn")
				line = Lang.t("Вот и ступай")
			"beaten":
				line = Lang.t("И чтоб духу твоего здесь не было!")
			"fled":
				line = Lang.t("Ушёл... Ничего, ещё встретимся")
			"won":
				v.truce = now + 1.5
				v.erase("spurn")
				if not _lost:
					v.rep = int(v.rep) - 4
				G.say(Lang.t("Отбился! В деревне %s тебя невзлюбят, но сами полезли") % v.name, "ok")
				G.folk.grudge.news.append({"v": pal.id, "by": v.name, "t": now + G.rng.randf_range(0.04, 0.12)})
			"killed":
				_rob_dead()
		if line != "" and q:
			G.say("%s: %s" % [who, line], "bad" if how != "left" and how != "talked" else "")
		step = "leave"
		end = how
		_calm = Time.get_ticks_msec() + 1500
		_t = 0.0
		G.folk.grudge._mem.clear()
		for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
			for m: Dictionary in s.mates:
				var o := s.person(m) if not pals.is_empty() else null
				if o and pals.has(o.get_instance_id()):
					o.hp = maxf(o.hp, 40.0)  # перевязались

	## Убили: из мешка забирают самое ценное, остальное бросают.
	func _rob_dead() -> void:
		for s: Sack in G.game.sacks:
			if is_instance_valid(s) and s.global_position.distance_to(G.player.global_position) < 5.0:
				var list := s.items.duplicate()
				list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Folk.price(a.id) * int(a.get("n", 1)) > Folk.price(b.id) * int(b.get("n", 1)))
				var took := list.slice(0, mini(ceili(list.size() * 0.4), list.size() - 1))
				if took.is_empty():
					return
				s.items = s.items.filter(func(a: Dictionary) -> bool: return not took.any(func(b: Dictionary) -> bool: return is_same(a, b)))
				G.folk.grudge.take_in(v, pal, took)
				v.truce = G.sky.time + PART
				G.say(Lang.t("Грабители забрали из мешка самое ценное"), "bad")
				return


## Один из них.
class Bully extends Brain:
	var r: Row
	var i := 0
	var out := false  # с него хватит
	var daze := 0.0
	var _hit := 0.0
	var _blow := -1.0  # замахнулся: через сколько ударит
	var _t := 0.0
	var _prey: Node3D = null
	var _look := 0.0

	func label(q: Person) -> String:
		var s := Lang.t("%s из деревни %s") % [q.pname, r.v.name]
		if out or r.step == "leave":
			return s
		return s + ("\n" + r.said if r.said != "" else "")

	func options(a: Acts, q: Person) -> bool:
		if r.step == "say":
			a.list.append(Acts.act(Lang.t("Ладно, ухожу"), "@talk", "", 0.0, r.agree))
			if not r.tried:
				a.list.append(Acts.act("%s (%s)" % [Lang.t("Объясниться"), r.hope()], "@talk", "", 0.0, r.persuade))
		elif r.step == "demand":
			a.list.append(Acts.act(Lang.t("Ответить"), "@talk", "", 0.0, func() -> void: G.hud.open("rob", r)))
		if a.hand_tool().get("dmg", 0.0) > 8.0 and a.hand_kind() in ["axe", "spear", "knife"]:
			a.list.append(Acts.act(Lang.t("Ударить"), a.hand_id(), "chop", 0.7, func() -> void: q.hurt(float(a.hand_tool().get("dmg", 9.0)), G.player.global_position, G.player)))
			a.list[-1].foe = true
		elif r.step in ["menace", "demand", "fight"]:
			a.list.append(Acts.act(Lang.t("Ударить кулаком"), "@hand", "strike", 0.55, func() -> void: q.hurt(8.0, G.player.global_position, G.player), true))
			a.list[-1].foe = true
		return true

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			r.hit(q)
		elif q.hp <= 22.0 and not out:
			out = true
			G.say(Lang.t("%s бросил драку и убегает") % q.pname, "ok")

	func _face(q: Person, v: Vector3, dt: float) -> void:
		q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 7.0))

	func _walk(q: Person, v: Vector3, sp: float, dt: float) -> Array:
		q.state = "walk"
		return [q._bypass(v, dt) if v.length() > 4.0 and not ghost else v, sp]

	func drive(q: Person, dt: float) -> Array:
		_t += dt
		_hit -= dt
		daze -= dt
		task = ""
		tool = Folk.arm(r.v, "axe" if i % 2 else "spear") if r.lvl == ROB else ""
		var v := Brain.to(q, G.player.global_position)
		var d := v.length()
		if out or r.step == "leave":
			return _away(q, v, d)
		_t = 0.0
		match r.step:
			"come":
				var w := Brain.to(q, r.spot(i))
				if w.length() > 0.7 and d > 2.0:
					return _walk(q, w, 4.3 if d > 16.0 else 3.0 if r.lvl == ROB else 2.2, dt)
				_face(q, v, dt)
			"say":
				# Идёт рядом, в трёх шагах, пока не выпроводит.
				if d > 3.4:
					return _walk(q, v, clampf(d * 0.75, 1.6, 4.4), dt)
				_face(q, v, dt)
			"menace":
				if d > 2.0:
					return _walk(q, v, 3.2, dt)
				_face(q, v, dt)
				task = "stab"
			"demand":
				var w := Brain.to(q, r.spot(i))
				if w.length() > 0.6:
					return _walk(q, w, 1.8, dt)
				_face(q, v, dt)
				task = "stab" if tool.begins_with("spear") else ""
			"fight":
				return _fight(q, dt)
		q.state = "idle"
		return [Vector3.ZERO, 0.0]

	## Кого бить: ближнего из игрока и его людей. На одного игрока лезут не больше двух сразу.
	func _pick(q: Person) -> void:
		_look = 0.5
		_prey = G.player
		var bd := q.global_position.distance_to(G.player.global_position)
		for id: int in r.pals:
			var o := instance_from_id(id) as Person
			if o and not o.dead and o.hp >= 18.0 and o.global_position.distance_to(q.global_position) < minf(bd, 7.0) + (2.0 if i > 0 else -1.0):
				bd = o.global_position.distance_to(q.global_position)
				_prey = o

	func _fight(q: Person, dt: float) -> Array:
		_look -= dt
		if _look < 0.0 or not is_instance_valid(_prey):
			_pick(q)
		var v := Brain.to(q, _prey.global_position)
		var d := v.length()
		_face(q, v, dt)
		if daze > 0.0:
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if _blow >= 0.0:
			_blow -= dt
			task = "stab" if tool == "" or tool.begins_with("spear") else "hew"
			if _blow < 0.0 and d < 2.3:
				_land(q)
			return [Vector3.ZERO, 0.0]
		var ahead := 0
		for o: Person in r.ready():
			if o != q and (o.brain as Bully)._prey == _prey and (o.brain as Bully).i < i:
				ahead += 1
		if ahead >= 2 and _prey == G.player:
			# Ждёт своей очереди, обходя сбоку.
			if d < 3.4:
				return [Vector3.UP.cross(v.normalized()) * (1.0 if i % 2 else -1.0) - v.normalized() * 0.4, 1.4]
			return _walk(q, v, 4.6 if d > 5.0 else 0.0, dt)
		if d > 1.65:
			return _walk(q, v, 4.8 if d > 4.0 else 3.4, dt)
		task = "stab" if tool == "" or tool.begins_with("spear") else "hew"
		if _hit < 0.0:
			_hit = G.rng.randf_range(1.5, 2.2)
			_blow = 0.28  # видно, что бьёт: можно отскочить
			q._work = 0.0
		return [Vector3.ZERO, 0.0]

	func _land(q: Person) -> void:
		var dmg: float = 6.0 if r.lvl == BEAT else [7.0, 9.0, 11.0, 13.0, 15.0][clampi(Folk.tier(r.v), 0, 4)]
		if _prey == G.player:
			r.land(dmg)
		elif _prey is Person:
			var o := _prey as Person
			o.hurt(minf(dmg, maxf(1.0, o.hp - 10.0)), q.global_position, q)  # своих не убивают: раненый отойдёт

	func _away(q: Person, v: Vector3, d: float) -> Array:
		if ghost:
			if d > 46.0 or _t > 8.0 and not Brain.seen(q.global_position + Vector3(0, 1, 0)) or _t > 40.0:
				done = true
			q.state = "walk"
			return [-v.normalized(), 4.0 if out else 2.6]
		if out and _t < 5.0 and d < 25.0:
			q.state = "walk"
			return [-v.normalized(), 4.4]
		var home := Brain.to(q, r.v.fire)
		if _t > 10.0 or home.length() < 8.0 and _t > 3.0 or r.step != "leave" and _t > 6.0:
			done = r.step == "leave" or _t > 12.0
		q.state = "walk"
		return [home.normalized(), 1.7 if home.length() > 6.0 else 0.0]
