class_name Squad
extends RefCounted
## Люди игрока из дружных деревень. Для игрока это один отряд; здесь он разложен по местам: кто на земле и кто на каком судне
## (sea). У каждого места свой лагерь, свой запас и свои приказы, человека переводят из одного в другое. У всякого своё ремесло:
## он добывает для него запасы, тратит их и без них работает хуже. Команда живёт на судне, а на берегу - в лагере.

const FEE := 12
const BRIBE := 50  # столько стоит человек, которому всё равно, кто ты такой, см. bribe
const MEAL := 0.34  # суток между едой
static var ROLES: Dictionary = Lang.deep({"": "без должности", "helm": "рулевой", "sail": "матрос", "cook": "кок", "carp": "плотник", "guard": "стрелок", "gun": "артиллерист", "look": "вперёдсмотрящий"})
static var TRADES: Dictionary = Lang.deep({"cook": "повар", "guard": "охранник", "build": "строитель", "wood": "лесоруб", "mine": "каменотёс", "hunt": "добытчик"})
# Что уходит на ремесло: [чем пользуется (любое из), на сколько суток хватает одной штуки].
const USE: Dictionary = {"sail": [["rope", "sailcloth", "fiber"], 1.5], "carp": [["plank", "log"], 1.0], "guard": [["arrow", "stick"], 1.0], "gun": [["stone", "gunpowder"], 2.0], "wood": [["stone", "flint"], 1.5], "mine": [["stick", "log"], 1.5], "build": [["plank", "log"], 1.5], "hunt": [["rope", "fiber"], 1.5]}
# Моряк на берегу занят тем же, чем похожее сухопутное ремесло.
const LIKE: Dictionary = {"cook": "cook", "carp": "build", "sail": "hunt", "guard": "guard", "gun": "mine", "look": "hunt", "helm": "hunt", "": "hunt"}
static var JOBS: Dictionary = Lang.deep({"follow": "идёт за тобой", "cutter": "в шлюпке", "stow": "носит груз", "stay": "ждёт на месте", "log": "рубит лес", "plant": "сажает лес", "stone": "добывает камень", "food": "собирает еду", "snare": "ставит силки", "unsnare": "собирает силки", "fiber": "собирает волокно", "plank": "пилит доски", "house": "строит дом", "keel": "закладывает киль", "ribs": "ставит шпангоуты", "skin": "обшивает корпус", "deck": "стелет палубу", "guard": "охраняет", "stock": "делает запасы", "own": "занят своим ремеслом", "make": "готовит материал", "slip": "строит стапель", "boats": "готовит шлюпки", "raft": "вяжет плот", "load": "грузит судно", "freight": "носит купленный и проданный груз", "trade": "торгует для отряда", "strike": "снимает лагерь", "scrape": "чистит днище", "mine": "копает шахту", "craft": "мастерит", "ship": "строит судно", "timber": "готовит лес под судно", "furnish": "обставляет дом", "scaffold": "ставит леса", "unscaf": "разбирает леса", "mend": "заделывает пробоины", "strip": "разбирает судно"})
const EAT: Array[String] = ["bread", "stew", "meat_cooked", "poultry_cooked", "fish_cooked", "meat_smoked", "fish_smoked", "berries", "carrot", "apple", "potato", "corn", "banana", "mushroom", "coconut"]
# Это едят, когда готового нет: при мясе в запасе ягодами отряд не кормят.
const SNACK: Array[String] = ["berries", "carrot", "apple", "potato", "corn", "banana", "mushroom", "coconut"]
# Что умеют готовить впрок: [из чего, сколько выходит]. Пусто - добывают.
const CRAFT: Dictionary = {"log": [], "stone": [], "fiber": [], "food": [], "beam": [{"log": 1}, 1], "plank": [{"log": 1}, 6], "stick": [{"log": 1}, 12], "wedge": [{"stick": 1}, 6], "firewood": [{"log": 1}, 6], "rope": [{"fiber": 4}, 1], "cloth": [{"fiber": 6}, 1], "sailcloth": [{"cloth": 2, "rope": 1}, 2], "bale": [{"cloth": 2, "rope": 1}, 1], "arrow": [{"stick": 1, "stone": 1}, 8]}

var scant := false  # пайку урезали: едят реже, пока запас не восполнят
var loan := ""  # деревня, чьи это люди и судно: глава взял их в поход, см. Voyage
var sea := false  # это команда судна
var host: Object = null  # чужой отряд (Gang.Band): игрок здесь не главный
var name := ""  # имя судна
var rest: Array = []  # рядовые большой команды: такие же записи, но в полную силу не живут, см. Ranks
var mates: Array = []  # {village, index, name, trade, role, job, post, fed, tired, at, use, lack, weak}
var vessel: Vehicle = null  # судно команды
var _vessel_at := Vector3.INF  # где искать его после загрузки
var task := ""  # общее дело команды: rig - оснастить, hull - обшить и настелить палубы, scrape - чистить днище
var canvas := 1.0  # сколько парусов нести
var ashore := false  # команда на берегу
var store: Dictionary = {}  # запас лагеря: вещь -> сколько
var depot := Vector3.INF
var site: Dictionary = {}  # стройка: {queue, at} или киль
var plot: Dictionary = {}  # плот, который вяжут по приказу, см. RaftOrder
var skiff: Dictionary = {}  # шлюпка, которую строят на берегу, см. BoatOrder
var front := Front.new(self)  # штабели у стройки, см. Front
var feast := Feast.new(self)  # общий стол лагеря
var wages := Wages.new(self)  # жалованье раз в неделю
var victual := Victual.new(self)  # пропитание: сколько держать впрок и кому за ним идти
var den := Vector3.INF  # где спутники легли этой ночью: пока игрок рядом, отсюда не снимаются
var wants_boats := false  # шлюпки нужны всему отряду, а не одна по приказу
var scaf: Dictionary = {}  # леса, что ставят или разбирают: {o, rid, at, l, parts, busy}, см. Scaffold
var mine: Dictionary = {}  # шахта: что добывают и где ход
var goal: Dictionary = {}  # что готовят: {id, n, k, l}
var deals: Array = []  # поручения сделать вещь, см. Workshop
var burial := Burial.new(self)  # своих не бросают
var gifts: Array = []  # готовое несут игроку: {st, who}
var camp: Dictionary = {}  # лагерь: {at, huts, beds, ids, store - где его склад}
var post := Outpost.new(self)  # второй лагерь, у стройки
var wedge := false  # шлюпки идут клином
var afloat := false  # группа идёт за игроком на шлюпках
var course := 0.0  # куда держит рулевой
var go := false
var form: Dictionary:  # форма: {f, over}, см. Dress. Одна на всех своих: и на отряд, и на команды всех судов
	get:
		return G.folk.garb if host == null and G.folk else _garb
	set(d):
		var all := d.duplicate(true)
		form.clear()
		form.merge(all)
var _garb: Dictionary = {}  # у чужого отряда - своя
var known: Dictionary = {}  # деревни, где бывали вместе с игроком
var only: Array = []  # приказ «всем» касается только выбранных; пусто - всех
var alert := ""  # all - свистали всех наверх, guns - все к орудиям
var _tired := 0.0
var boats: Array[Lighter] = []  # шлюпки между судном и берегом
var hold_full := false  # в трюм больше не влезает
var _leave := false  # вывезут запас - и все на борт
var _told: Dictionary = {}  # о чём уже предупредили
var _check := 5.0
var tug: Tug = null  # тянут лодку
var rowers := Rowers.new(self)  # сидят в шлюпке игрока
var cruise := Cruise.new(self)  # судно идёт само: по реке, по стороне света, вдоль берега
var convoy: Array[Rowers] = []  # остальные шлюпки отряда: вторая идёт за первой, третья за второй; у каждой свои гребцы и свой плот
var consort: Rowers:  # вторая из них, см. Stowage
	get:
		if convoy.is_empty():
			convoy.append(Rowers.new(self, true))
		return convoy[0]
var stowing: Dictionary = {}  # что грузят по приказу: {v, out, full}, см. Stowage
var yard := Shipyard.new(self)  # судно, которое строят
var stock := Magazine.new(self)  # ядра, порох и вода на палубе
var strip := Strip.new(self)  # разобрать судно
var breaker := Breaker.new(self)  # пустить судно ко дну и уйти в шлюпках
var recoat := Repaint.new(self)  # перекраска готового судна
var mend := Repair.new(self)  # пробоины, вода в трюме, починка борта
var cabins := Cabin.new(self)  # дома, которые строит отряд
var court := Court.new(self)  # провинности, стража и дух людей
var trade := Errand.new(self)  # казна и торговля по приказу
var halt := Halt.new(self)  # привал в дороге
var agenda := Agenda.new(self)  # очередь дел, что важнее и кто на чём
var vigil := Vigil.new(self)  # судно ждёт, пока игрок далеко
var setup: Dictionary = {}  # кто и чем сейчас обживает палубу
var _then := ""  # что делать, когда все вернутся на борт
var _heap: Stash
var _sign := 0
var _taken: Dictionary = {}
var _t := 0.0


func _init(at_sea := false) -> void:
	sea = at_sea
	over.host = self


## Что отряд отвечает переправе, см. Crossing.
func raft_way(what: String, id: String, n: int) -> Variant:
	match what:
		"home":
			return depot
		"have":
			return count("log")
		"take":
			return spend({"log": n})
		"give":
			add({"food": "berries"}.get(id, id), n)
		"need":
			return maxi(LogRaft.fits(id, {}, Crossing.MEN), int(goal.n) - count(id) if goal.get("id", "") == id else 0)
		"hands":
			return mates.filter(func(m: Dictionary) -> bool: return m.job in BY_RAFT and person(m) != null).size()
		"word":
			return word()
	return 0


var passage := Passage.new(self)  # перевоз большой команды и спасение с погибшего судна
var ranks := Ranks.new(self)  # рядовые: работа, еда, перевод в живые и обратно
var trips := LogTrip.new(self)  # ходки за дальним лесом
var foray := Foray.new(self)  # набег или суда чужой деревни
var plunder := Plunder.new(self)  # согласие на разбой и доля добычи
var over := Crossing.new()  # плоты за добычей на тот берег
const BY_RAFT: Array[String] = ["own", "make", "stock", "log", "stone", "food", "fiber", "plank", "timber"]


## Найденное лежит за рекой: сперва ищут то же на своём берегу, а нет - собираются туда плотом. [что брать, шаги].
func _across(q: Person, what: String, it: Dictionary, test: Callable, far := 55.0) -> Array:
	if it.is_empty() or host or depot == Vector3.INF:
		return [it, []]
	var away: Variant = Crossing.beyond(depot, it.p)
	var wait := [{"go": Vector3.INF, "r": 1.0, "do": "wait", "t": 1.2, "carry": "", "fn": Callable()}]
	if away == null:
		return [it, wait]
	if not away:
		return [it, []]
	_bank = Ford.shore(depot)
	var known := Ford.spread(_bank, G.us(2500))
	var own := _near(q, func(d: Dictionary, i: Dictionary) -> bool: return Ford.ashore(_bank, i.p) and test.call(d, i), far)
	if not own.is_empty():
		return [own, []]
	if not known:
		return [it, wait]  # свой берег ещё не обошли: может, найдётся и на нём
	return [it, over.open(what, it.p, q)]


## Отряд или команда словом.
func word() -> String:
	if host:
		return Lang.t("Артель")
	return Lang.t("Команда") if sea and is_instance_valid(vessel) else Lang.t("Отряд")


## Все шлюпки отряда по порядку: первая и те, что идут за ней. Лодки у записи может и не быть (v пусто), людей тоже.
func teams() -> Array[Rowers]:
	var out: Array[Rowers] = [rowers]
	out.append_array(convoy)
	return out


## Завести ещё одну шлюпку в хвосте. Лодку ей (v) и людей (embark) даёт тот, кто просил.
func another() -> Rowers:
	return Rowers.more(self)


## Сколько всего людей, вместе с рядовыми.
func heads() -> int:
	return mates.size() + rest.size()


func count(id: String) -> int:
	return int(store.get(id, 0))


## Сколько этого под рукой: на складе и в своих шлюпках рядом с ним. Из шлюпки за нужным ходят, см. Stowage.draw.
func reach(id: String) -> int:
	return count(id) + Stowage.afloat(self, id)


var hulls: Array = []  # см. Stowage.stores
var hulls_at := 0


## Сколько этого лежит на самом складе, а не у стройки.
func shown_at(id: String) -> int:
	return front.shown(id, false)


func job_of(q: Person) -> String:
	return str((q.brain as Mate).m.job) if q.brain is Mate else ""


func add(id: String, n: int) -> void:
	store[id] = count(id) + n


func spend(need: Dictionary) -> bool:
	for id: String in need:
		if count(id) < int(need[id]):
			return false
	for id: String in need:
		store[id] = count(id) - int(need[id])
	return true


## Судно игрока рядом: на нём стоит или оно ближе полутора сотен шагов.
func near_ship() -> Vehicle:
	var p := G.player
	for v: Vehicle in [p.deck, p.vehicle]:
		if v and is_instance_valid(v) and v._len > 4.5 and v._wheels.is_empty() and _mine(v):
			return v
	if is_instance_valid(vessel) and not vessel.lost:
		return vessel
	var best: Vehicle = null
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and not v.lost and not v.sunk and v.folk == "" and v._len > 4.5 and v._wheels.is_empty() and _mine(v) and v.global_position.distance_to(p.global_position) < 150.0 and (best == null or v.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position)):
			best = v
	return best


## Не занято ли судно другой командой.
func _mine(v: Vehicle) -> bool:
	var o := G.folk.fleet.of(v)
	return o == null or o == self


## Отдать старшинство этому человеку по своей воле. Пусто - вышло, иначе почему нет. Дальше игрок рядовой или сам по себе.
func hand_over(m: Dictionary, stay := true) -> String:
	return Intrigue.hand_over(self, m, stay)


## Сколько суток человек терпит до следующей еды.
func meal() -> float:
	return MEAL * (1.6 if scant else 1.0)


func can_hire(q: Person) -> String:
	if q.kid or q.guest:
		return Lang.t("нет")
	if G.folk.exodus.foes.has(Kin.key(q.village, q.index)):
		return Lang.t("Из-за тебя я в остроге сидел. Уходи")
	if G.folk.elder.is_chief(q):
		return Lang.t("Я здесь старший, мне людей не бросить")
	if Complement.crowded(self):
		return Lang.t("%s: %d человек, больше не взять") % [word(), heads()]
	if int(q.village.rep) < 10:
		return Lang.t("Своих с тобой не отпустим: помним, как ты с людьми обошёлся") if q.village.has("bitter") else Lang.t("Сначала помоги деревне: нам нужно доверие")
	if Kin.is_old(q.village, q.index):
		return Lang.t("Стар я для походов. Зови молодых")
	var no := G.folk.grudge.refusal(q)
	if no != "":
		return no
	if int(q.village.pop) < 4:
		return Lang.t("Нас тут мало, людей отпустить не можем")
	if not willing(q):
		if G.folk.grudge.split(q.village) > 0.0:
			return Grudge.both(q)
		return [Lang.t("Не могу бросить дом. Вот если бы ты нам помогал с едой, я бы подумал"), Lang.t("Семью кормить надо, не до походов. Принесёшь к столу - поговорим"), Lang.t("Страшно мне из деревни уходить. Приходи ещё, может, решусь")][q.seed_v % 3]
	return ""


## Сколько стоит нанять того, кто по-хорошему не идёт: при ровных отношениях полсотни, а за дурную славу платят вдвое и втрое.
static func bribe(v: Dictionary) -> int:
	return BRIBE + ceili(clampi(-int(v.get("rep", 0)), 0, 100) / 5.0) * 5


## Кого не купить ни за какие деньги. Пусто - пойдёт.
func cant_buy(q: Person) -> String:
	if q.kid or q.guest:
		return Lang.t("нет")
	if G.folk.elder.is_chief(q):
		return Lang.t("Я здесь старший, мне людей не бросить")
	if Complement.crowded(self):
		return Lang.t("%s: %d человек, больше не взять") % [word(), heads()]
	return ""


## Насколько охотно здесь идут с игроком, 0..1. Главное - доброе имя: у чужих соглашается один из шести, в родной деревне почти
## каждый. Помогают угощение на столе и размер деревни, мешает слава человека, который бросает своих или служит и нашим, и вашим.
static func chance(v: Dictionary) -> float:
	return clampf((-0.25 if v.get("bitter", "") == "riot" else 0.0) + 0.04 + 0.010 * float(v.pop) + 0.0075 * float(v.rep) + 0.14 * float(v.get("kind", 0.0)) - minf(0.25, 0.04 * G.folk.exodus.count) - (0.12 if v.has("told") and G.folk.gossip.sins(v).any(func(a: Dictionary) -> bool: return a.what == "drain") else 0.0) + G.folk.squad.wages.cheer(), 0.02, 0.96) * G.folk.grudge.lure(v)


## Согласится ли: решает на сутки, но услуга деревне может передумать и сегодня.
static func willing(q: Person) -> bool:
	return float(hash([q.seed_v, G.sky.day(), q.village.id]) % 1000) / 1000.0 < chance(q.village)


static func is_woman(m: Dictionary) -> bool:
	return Kin.woman(G.folk.villages.get(m.village, {"id": m.village}), int(m.index))


## Человек идёт с игроком. out - запись того, кто из своей деревни уже ушёл: сиделец, беглец.
func hire(q: Person, out := {}) -> void:
	var hut := G.arr(q.home) if not q.guest and q._roofed(q.home) else []
	q._drop_steps()
	q._get_up()
	q.guest = true
	var m := {"village": q.village.id, "index": q.index, "name": q.pname, "trade": _trade_of(q), "role": "", "job": "follow", "work": q.role, "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "at": G.arr(q.global_position), "since": G.sky.time, "near": G.sky.time}
	if not hut.is_empty():
		m.hut = hut  # где жил: в родной деревне ночует у себя, см. Lodger
	if out.is_empty():
		Kin.hired(q.village, m, q)
	elif out.has("who"):
		m.who = out.who
	known[q.village.id] = true
	mates.append(Kin.sole(m))
	q.pname = m.name
	var b := Mate.new()
	b.m = m
	b.s = self
	b.afoot = true
	q.brain = b
	if depot == Vector3.INF:
		depot = q.global_position
	if sea:
		m.role = wanted()
		_find_vessel()
		G.say(Lang.t("%s в команде: %s%s") % [q.pname, ROLES[m.role], "" if vessel else Lang.t(". Пока судна нет, люди при тебе")], "ok")
		if vessel:
			set_role(m, m.role, vessel)
	else:
		G.say(Lang.t("%s теперь в твоём отряде: %s") % [q.pname, TRADES[m.trade]], "ok")
	if wages.pay > Wages.PAY:
		G.say(Lang.t("%s: договорились, %d монет в неделю") % [q.pname, wages.pay])
	Dress.keep(q)  # форма - сразу, облачком
	G.hud.tips.did("squad")


## Каких рук нет, те и нужнее; иначе по прежнему делу.
func _trade_of(q: Person) -> String:
	var own: String = {"smith": "build", "builder": "build", "farmer": "hunt", "fisher": "hunt", "guard": "guard", "wood": "wood", "miner": "mine"}.get(q.role, "")
	if own != "":
		return own
	for t: String in ["cook", "wood", "build", "guard", "hunt", "mine"]:
		if not mates.any(func(m: Dictionary) -> bool: return m.get("trade", "") == t):
			return t
	return "hunt"


## Какая должность сейчас нужнее.
func wanted() -> String:
	var n := {}
	for m: Dictionary in mates:
		n[m.role] = int(n.get(m.role, 0)) + 1
	var guns := 0
	if is_instance_valid(vessel):
		for p in vessel.parts:
			guns += 1 if p.item == "cannon" else 0
	for r: String in ["helm", "sail", "cook", "carp"]:
		if not n.has(r):
			return r
	if guns > 0 and int(n.get("gun", 0)) < ceili(guns / 3.0):
		return "gun"
	if int(n.get("sail", 0)) < 3 * int(n.get("guard", 0)) + 3:
		return "sail"
	return "guard" if n.has("look") else "look"


## Перевести человека в другой коллектив.
func move(m: Dictionary, to: Squad, role := "") -> String:
	if Complement.crowded(to):
		return Lang.t("Там уже нет места")
	var q := person(m)
	if q:
		_free(q)
	mates.erase(m)
	to.mates.append(m)
	for k: String in ["off", "affair", "pin", "stage", "aid"]:
		m.erase(k)
	m.job = "follow"
	m.role = ""
	if to.sea:
		m.role = role if role != "" else to.wanted()
		to._find_vessel()
	elif not m.has("trade") or str(m.trade) == "":
		m.trade = LIKE.get(m.role, "hunt")
	if q:
		var b := q.brain as Mate
		b.s = to
		b.ship = null
		b.post = {}
		b.shore = false
		q.collision_layer = G.LAYER_BODY
	if to.sea and to.vessel:
		to.set_role(m, m.role, to.vessel)
	return ""


func _find_vessel() -> void:
	if is_instance_valid(vessel) and not vessel.lost and not vessel.sunk:
		return
	vessel = null
	var v := near_ship()
	if v and v.folk == "" and (v._len > 6.0 or v.rig.spars.size() > 0):
		vessel = v
		_vessel_at = v.global_position


## Как споро идёт работа на судне: рук хватает - 1, одному на большом судне - около трети. Голодные и без припасов работают хуже.
## То же, что pace, но одно на всех за шаг: матросы у снастей спрашивают хором.
func pace_now(v: Vehicle) -> float:
	if _pace_at != Engine.get_physics_frames() or _pace_of != v:
		_pace_at = Engine.get_physics_frames()
		_pace_of = v
		_pace = pace(v)
	return _pace


var _pace_at := -1
var _pace_of: Vehicle = null
var _pace := 1.0


var lee := false  # мель под самым носом: паруса долой, пока судно не отвернёт


func pace(v: Vehicle) -> float:
	var need := v.hands()
	var n := 1.0 if G.player.deck == v or G.player.vehicle == v else 0.0
	if v == vessel and not ashore:
		for m: Dictionary in mates:
			if m.get("out", false) or m.has("held"):
				continue
			n += zeal(m) * (0.45 if m.get("weak", false) else 0.8 if str(m.get("lack", "")) != "" else 1.0)
		n += ranks.arms()
	# Одному на малом судне трудно, а на линейном корабле без людей не сделать почти ничего.
	return clampf(n / need, 0.30 if need <= 12.0 else 0.12, 1.0) * (1.3 if v == vessel and alert == "all" else 1.0)


func dismiss(q: Person) -> void:
	var b := q.brain as Mate
	mates.erase(b.m)
	q.index = Kin.back(q.village, b.m)
	q.collision_layer = G.LAYER_BODY
	b.ship = null
	b.shore = true
	b.leave = true
	G.say(Lang.t("%s уходит домой") % q.pname)


func person(m: Dictionary) -> Person:
	for q in G.folk.people:
		if is_instance_valid(q) and not q.is_queued_for_deletion() and q.brain is Mate and (q.brain as Mate).m == m:
			return q
	return null


static func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, G.world.top(p.x, p.z), p.z)


## Где складывать для стройки в c, длиной l: by - место, которое она себе выбрала. Лагерь стоит рядом - склад остаётся в нём, а к стройке
## подносят, см. Front: прежде склад уезжал к стапелю сам по себе, и целый лагерь числился брошенным. Далеко - склад одалживают, а где
## жить строителям, решает Outpost.
func lodge(c: Vector3, by: Vector3, l := 0.0) -> void:
	if post.busy or post.on() and l > Vehicle.BOAT:
		return
	if camp.is_empty():
		depot = by
		return
	if not camp.has("store"):
		camp.store = depot if depot != Vector3.INF and G.flat(depot - (camp.at as Vector3)).length() < 25.0 else (camp.at as Vector3) + Vector3(3.2, 0, -2.4)
	if G.flat(c - (camp.at as Vector3)).length() < Outpost.CLOSE + l * 0.5 or camp.has("site") and G.flat(c - (camp.site as Vector3)).length() < 20.0:
		depot = camp.store
		camp.erase("lent_store")
	else:
		depot = by
		camp.lent_store = true


## Приказ одному или всем, кто на земле. at - куда складывать; без него лагерь остаётся где был.
func order(m: Dictionary, job: String, all := false, at := Vector3.INF) -> void:
	var no := court.mutiny.balk(job)
	if no != "":
		G.say(no, "bad")
		return
	if halt.on() and (all or m.has("halt")):
		halt.go_on()
	var told := []
	for o: Dictionary in ((only if not only.is_empty() else mates) if all else [m]):
		o.near = G.sky.time
		if o.has("foray"):
			foray.recall()  # ушедших на дело сперва ждут назад
			continue
		if ashore and o.get("watch", false):
			continue  # караул остаётся на судне
		if o.job == "trade" and job != "trade" and not trade.now.is_empty():
			# С ношей на полдороге не бросают: поворачивают, сдают и тогда берутся за новое.
			trade.now.was[Court.key(o)] = job
			trade.turn_back()
			continue
		o.job = job
		o.erase("back")
		o.post = G.arr(G.player.global_position)
		o.erase("deal") if job != "craft" else null
		told.append(o)
		var q := person(o)
		if q and not _aboard(q):
			if job == "follow":
				_hail(q)
			else:
				_free(q)
	if at != Vector3.INF:
		depot = at
	elif not job in ["follow", "stay", "guard"] and (depot == Vector3.INF or camp.is_empty() and depot.distance_to(G.player.global_position) > 60.0):
		depot = spot(2.5)
	agenda.told(job, told, not all or not only.is_empty())


## «Ко мне»: начатую мелочь доводят - доносят, что на плече, доделывают последний удар - и бегут. Остальное бросают.
func _hail(q: Person) -> void:
	var keep: Array[Dictionary] = []
	if not q._steps.is_empty():
		var st: Dictionary = q._steps[0]
		if q._load.visible or str(st.get("carry", "")) != "":
			keep.append(st)
		elif q._on and q._left < 5.0:
			keep.append(st)
			if q._steps.size() > 1 and str(q._steps[1].get("carry", "")) != "":
				keep.append(q._steps[1])
	var on := q._on
	# Дело кончается не этим шагом (донести бревно к козлам, а потом распилить) - бросают всё: иначе и бревно пропадёт, и козлы заняты.
	if q._steps.slice(keep.size()).any(func(s: Dictionary) -> bool: return s.has("undo") and keep.any(func(k: Dictionary) -> bool: return k.has("undo") and Person._alike(k.undo, s.undo))):
		keep.clear()
	Person.undo(q._steps, keep)
	q._steps.clear()
	for s: Dictionary in keep:
		s.last = true  # после этого - сразу к игроку, даже если за делом тянется следующее
		q._steps.append(s)
	q._on = on and not keep.is_empty()
	if keep.is_empty():
		q._load.visible = false
	(q.brain as Mate).hail(q)


## Место на земле перед игроком.
func spot(far: float) -> Vector3:
	var p := G.player.global_position + (G.player.look() * Vector3(1, 0, 1)).normalized() * far
	p.y = G.world.top(p.x, p.z)
	return p


func _aboard(q: Person) -> bool:
	return q != null and q.brain is Mate and is_instance_valid((q.brain as Mate).ship)


func _free(q: Person) -> void:
	Person.undo(q._steps)
	q._steps.clear()
	var b := q.brain as Mate
	if b and b.stow:
		b.stow.drop(q)
		b.stow = null
	if b and b.trip:
		# Нёс по дорожке: ноша в запасе, а дорогу он дойдёт.
		for a: Dictionary in b.trip.acts:
			if a.has("undo"):
				(a.undo as Callable).call()
		b.trip.acts = b.trip.acts.filter(func(a: Dictionary) -> bool: return not a.has("undo"))
	q._on = false
	q._load.visible = false
	q.bearing = false


func tick(dt: float) -> void:
	over.tick(dt)
	breaker.tick(dt)
	strip.tick(dt)
	recoat.tick(dt)
	_look_round(dt)
	_check -= dt
	if _check < 0.0:
		_check = 20.0
		if host == null:
			_warn()
			_wait_out()
			trade.arm()
	_t -= dt
	if _t > 0.0 or mates.is_empty() and rest.is_empty() and burial.idle():
		return
	_t = 1.0
	if not burial.idle():
		burial.tick()
	if mates.is_empty() and rest.is_empty():
		return
	ranks.tick(1.0)
	yard.tick(1.0)
	trips.tick()
	foray.tick()
	plunder.tick()
	cabins.tick(1.0)
	court.tick(1.0)
	trade.tick()
	halt.tick()
	agenda.tick()
	rowers.resume()
	Stowage.tick(self)
	Tare.join(self)
	if sea:
		_watch_vessel()
		_watch_orders()
		mend.tick()
		stock.tick()
	for m: Dictionary in mates:
		_supply(m)
		var q := person(m)
		if m.has("haul_away") or m.has("foray"):
			if q:
				m.at = G.arr(q.global_position)
			continue  # ушёл за лесом: см. LogTrip
		if sea and vessel and (not ashore or m.get("watch", false)):
			_muster(m, q)
			continue
		if q == null:
			if not breaker.holds(m):
				_bring(m)
			continue
		m.at = G.arr(q.global_position)
		if m.job == "follow" or q.global_position.distance_to(G.player.global_position) < 110.0:
			m.near = G.sky.time
		# Отстал: догоняет незаметно, как и питомцы.
		if m.job == "follow" and not breaker.on() and not m.get("away", false) and not m.get("wait", false) and not m.has("halt") and not m.has("catch") and (q.brain as Mate).mourn == null and q.global_position.distance_to(G.player.global_position) > 60.0 and not afloat and not Brain.seen(q.global_position + Vector3(0, 1, 0), Rim.MAN):
			_warp(q)
	if afloat:
		_flotilla()
	if not deals.is_empty():
		Workshop.tick(self)
	post.tick()
	_draw()


## Кто остался не у дел и давно не видел игрока, тот решает, что его бросили. Моряки при судне ждут: у них есть дом и служба.
func _wait_out() -> void:
	_envy()
	vigil.tick()
	if sea and is_instance_valid(vessel):
		return
	var gone := []
	var ago := 0.0
	for m: Dictionary in mates:
		if m.job == "follow":
			m.near = G.sky.time
			continue
		var t := G.sky.time - float(m.get_or_add("near", G.sky.time))
		ago = maxf(ago, t)
		if Exodus.fed_up(t, G.flat(G.vec(m.at)).distance_to(G.flat(G.player.global_position))):
			gone.append(m)
	if not gone.is_empty():
		_told.erase("wait")
		G.folk.exodus.abandon(self, gone)
	elif ago > Exodus.WAIT_FAR * 0.6 and not _told.has("wait"):
		_told.wait = true
		G.say(Lang.t("Твои люди в лагере давно тебя не видели и поговаривают, что ты их бросил"), "bad")
	elif ago < 0.5:
		_told.erase("wait")


## Кого раз за разом не берут в вылазки, тот копит недовольство: ворчит, работает хуже и однажды уходит к другим людям.
## Берут с собой - отходит. m.stale: 0 доволен, 0.45 ворчит, 0.7 работает вполсилы, 1 готов уйти.
func _envy() -> void:
	var day := (G.sky.time - _stale_at) if _stale_at >= 0.0 else 0.0
	_stale_at = G.sky.time
	if day <= 0.0 or day > 30.0:
		return
	# Вылазка - это когда игрок ушёл далеко и с ним кто-то из своих.
	var me := G.player.global_position
	var out: bool = ([G.folk.squad] as Array).any(func(s: Squad) -> bool: return s.mates.any(func(m: Dictionary) -> bool: return m.job == "follow")) or G.player.deck != null and G.folk.fleet.of(G.player.deck) != null
	var ready := []
	for m: Dictionary in mates:
		var was := float(m.get("stale", 0.0))
		var home: Vector3 = vessel.global_position if sea and is_instance_valid(vessel) else G.vec(m.at)
		if not sea and m.job == "follow" or sea and not ashore:
			m.stale = maxf(0.0, was - day * 0.7)
		elif sea and not vigil.out.is_empty():
			m.stale = maxf(was, minf(0.55, was + day * 0.05))  # служба: ворчат, но судна не бросают
		elif out and G.flat(home).distance_to(G.flat(me)) > 110.0:
			m.stale = minf(1.3, was + day * 0.2)
		else:
			m.stale = maxf(0.0, was - day * 0.05)
		if was < 0.45 and float(m.stale) >= 0.45:
			G.say(Lang.t("%s: другие ходят с тобой, а я всё в лагере сижу. Возьми и меня") % m.name, "bad")
		if float(m.stale) >= 1.0 and not m.get("cap", false):
			ready.append(m)
	if not ready.is_empty() and G.rng.randf() < 1.0 - pow(0.6, day):
		ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.stale) > float(b.stale))
		G.folk.exodus.stray(self, ready.slice(0, 1 + G.rng.randi() % 3))


var _stale_at := -1.0


## Насколько споро работает человек: обида за своих и сидение в лагере тянут вниз.
static func zeal(m: Dictionary) -> float:
	return (0.62 if Exodus.is_sore(m) else 1.0) * (0.7 if float(m.get("stale", 0.0)) >= 0.7 else 1.0) * (1.12 if float(m.get("glad", 0.0)) > G.sky.time else 1.0) * float(m.get("slack", 1.0))


func _watch_vessel() -> void:
	if not is_instance_valid(vessel):
		vessel = null
		if _vessel_at != Vector3.INF:
			for n: Node in G.game.vehicles.get_children():
				if n is Vehicle and (n as Vehicle).folk == "" and (n as Vehicle)._len > 5.0 and _mine(n) and (n as Vehicle).global_position.distance_to(_vessel_at) < 25.0:
					vessel = n
	elif vessel.docked:
		# На стапеле судно - постройка: команда живёт рядом и чинит его, а после спуска снова поднимется на борт.
		vessel = null
		ashore = false
		for m: Dictionary in mates:
			m.job = "scrape"
			var q := person(m)
			if q:
				(q.brain as Mate).ship = null
				(q.brain as Mate).post = {}
				(q.brain as Mate).shore = false
				q.collision_layer = G.LAYER_BODY
		depot = _vessel_at + Vector3(4, 0, 0)
		depot.y = G.world.top(depot.x, depot.z)
	elif vessel.lost or vessel.sunk:
		passage.wreck(vessel.global_position, maxi(0, (_stowed().size() + count("boat")) * Lighter.SEATS - mates.size()))
		vessel = null
		_vessel_at = Vector3.INF
		ashore = false
		for m: Dictionary in mates:
			m.job = "follow"
			var q := person(m)
			if q:
				(q.brain as Mate).ship = null
				(q.brain as Mate).post = {}
				q.collision_layer = G.LAYER_BODY
		if not breaker.on():
			G.say(Lang.t("Судна больше нет: команда идёт за тобой"), "bad")
	else:
		_vessel_at = vessel.global_position


## Аврал не вечен: люди выбиваются из сил и расходятся по местам. Все вернулись с берега - идём к стапелю.
func _watch_orders() -> void:
	if alert != "":
		_tired += 1.0
		if _tired > 240.0:
			alert = ""
			_posts()
			G.say(Lang.t("Команда выбилась из сил, расходимся по местам"), "bad")
	else:
		_tired = maxf(0.0, _tired - 0.5)
	if _then in ["shore", "aboard"] and not Passage.storm():
		var what := _then
		_then = ""
		G.say(_go_ashore() if what == "shore" else _go_aboard(false), "ok")
	if _then == "dock" and boats.is_empty() and vessel and mates.all(func(m: Dictionary) -> bool: return person(m) == null or _aboard(person(m))):
		_then = ""
		G.say(_to_slip(), "ok")


## Разойтись по постам заново.
func _posts() -> void:
	for m: Dictionary in mates:
		var q := person(m)
		if q and _aboard(q):
			(q.brain as Mate).post = {}


const ABOARD := 110.0  # ближе этого команда судна - живые люди, дальше - только запись

## Моряк живёт на судне: рядом с игроком он виден, вдалеке его нет.
func _muster(m: Dictionary, q: Person) -> void:
	var near := vessel.global_position.distance_to(G.player.global_position) < ABOARD
	if q == null:
		if not near or not G.folk.knows(m.village):
			return
		var b := Mate.new()
		b.m = m
		b.s = self
		q = Brain.spawn(G.folk.villages[m.village], int(m.index), str(m.work), vessel.global_position + Vector3(0, 3, 0), b)
		b.ghost = false
		q.pname = m.name
	var mind := q.brain as Mate
	if mind.ship != vessel and not mind.shore:
		mind.ship = vessel
		mind.post = {}
	# Нанят на берегу и ещё идёт к судну: оно далеко, а сам он рядом с игроком - на глазах никто не пропадает.
	# Запас против границы: шагнул игрок на пять метров в сторону, а человек уже исчез.
	if not near and mind.afoot and (q.boarding != null or q.global_position.distance_to(G.player.global_position) < 160.0):
		return
	if not near:
		_free(q)
		G.folk.people.erase(q)
		q.queue_free()


## Раз в несколько суток ремесло забирает своё: верёвку, доску, стрелу. Нет запаса - человек работает хуже и говорит чего нет.
func _supply(m: Dictionary) -> void:
	if host:
		m.weak = false
		m.lack = ""
		return
	var trade: String = m.role if sea else str(m.get("trade", ""))
	m.weak = G.sky.time - float(m.fed) > MEAL * 3.0
	if not USE.has(trade):
		m.lack = ""
		return
	var u: Array = USE[trade]
	if not m.has("use"):
		m.use = G.sky.time
	if G.sky.time - float(m.use) < float(u[1]):
		return
	for id: String in u[0]:
		if sea and vessel and Hold.take(vessel, id) or spend({id: 1}) or person(m) != null and Stowage.grab(self, person(m).global_position, [id]) != "":
			m.use = G.sky.time
			m.lack = ""
			return
	m.lack = u[0][0]


func _bring(m: Dictionary) -> void:
	if not G.folk.knows(m.village):
		return
	if m.job in ["ship", "timber"] and yard.host_far():
		return  # остались у стапеля: там работа идёт по часам
	var at := G.vec(m.at)
	if m.has("halt") and halt.on():
		pass  # на привале: где лёг, там и встанет
	elif host == null and m.job == "follow" or host == null and at.distance_to(G.player.global_position) > 90.0 and m.job != "stay" and camp.is_empty():
		at = G.player.global_position + Vector3(2, 0, 2)
	if host is Gang.Band and at.distance_to(host.at) > 25.0:
		# Отстал от своих, а игрок ушёл: догоняет без глаз, тем же шагом.
		at = at.move_toward(host.at, 1.6)
		at.y = G.world.top(at.x, at.z)
		m.at = G.arr(at)
	if at.distance_to(G.player.global_position) > 90.0:
		return
	var abed: bool = m.has("abed") and Lodger.night() and G.flat(at).distance_to(G.flat(G.vec(m.abed))) < 6.0
	if abed:
		at = G.vec(m.abed)  # ночует у себя: в своей комнате и покажется, а не рядом с домом
	else:
		at = Person.clear_spot(cabins.outside(at))  # не в прилавок и не в штабель
	if not abed and Comings.aboard(at) and not Rim.hidden(at):
		return  # на корпусе или в воде из-за угла не выйти: покажется, когда отвернутся
	var b := Mate.new()
	b.m = m
	b.s = self
	b.shore = ashore
	var q := Brain.spawn(G.folk.villages[m.village], int(m.index), str(m.work), at, b, abed)
	b.ghost = false
	q.pname = m.name
	if abed:
		q.global_position = at
		q.hover = 12.0  # пол в доме ещё встаёт
		q.reset_physics_interpolation()


func _warp(q: Person) -> void:
	if not Rim.blind(q.global_position):
		return  # его видно: догоняет ногами
	var p := Rim.behind()
	if p != Vector3.INF:
		q.global_position = p + Vector3(0, 0.4, 0)
		q.reset_physics_interpolation()


## Куча запасов видна: брёвна, доски и камни лежат у места сбора.
func _draw() -> void:
	front.tick()
	feast.tick()
	wages.tick()
	if not _stand.is_empty() and depot != Vector3.INF and depot.distance_to(G.player.global_position) < Stash.REACH:
		var due := _stand
		_stand = {}
		for id: String in due:
			for i in int(due[id]):
				Tare.stand(self, id)
	if not _his.is_empty() and depot != Vector3.INF and depot.distance_to(G.player.global_position) < Loose.FAR:
		for st: Dictionary in _his:
			Tare.land(self, null, st)
		_his = []
	var now := hash([store, front.stamp(), depot, depot != Vector3.INF and depot.distance_to(G.player.global_position) < Stash.REACH])
	if now == _sign:
		return
	_sign = now
	if _heap == null:
		_heap = Stash.new(self)
		G.folk.add_child(_heap)
	_heap.show_all()


func note() -> String:
	var a: Array[String] = []
	for id: String in store:
		if count(id) > 0:
			a.append("%s %d" % [Lang.t("шлюпка") if id == "boat" else Lang.t("плот") if id == "raft" else Lang.low(Items.title(id)), count(id)])
	var said := Lang.t("Запас: ") + (", ".join(a) if not a.is_empty() else Lang.t("пусто"))
	var all := {}
	for v: Vehicle in Stowage.stores(self, depot if depot != Vector3.INF else G.player.global_position):
		for id: String in Stowage.things(v):
			all[id] = int(all.get(id, 0)) + int(Stowage.things(v)[id])
	if host == null and not mates.is_empty():
		said += ". " + victual.note()
	if not all.is_empty():
		said += Lang.t(". В шлюпках и на плотах: %s") % ", ".join(all.keys().map(func(id: String) -> String: return "%s %d" % [Lang.low(Items.title(id)), int(all[id])]))
	return said


# --- поручения


## Шаги для одного дела. need - чего не хватило: тогда идут добывать именно это.
func work(q: Person, job: String) -> Array:
	var me: Dictionary = (q.brain as Mate).m if q.brain is Mate else {}
	if me.has("haul_away"):
		return trips.steps(q, me)
	if not post.busy and job in Outpost.SITE and post.has(me):
		return post.inside(work.bind(q, job))
	if depot == Vector3.INF:
		depot = q.global_position  # складывать начнут там, где стоят
	if job in ["own", "make", "mine", "stock", "log", "stone", "food", "fiber", "plank"]:
		var box := _storage(q)
		if not box.is_empty():
			return box
		var lie := tidy(q)
		if not lie.is_empty():
			return lie
	if job in BY_RAFT:
		var by := over.next(q)
		if not by.is_empty():
			return by
	match job:
		"own":
			return _own(q)
		"make":
			return _make(q)
		"craft":
			return Workshop.work(self, q)
		"slip":
			return _slip(q)
		"scaffold", "unscaf":
			return Scaffold.work(self, q, job)
		"mend":
			return mend.work(q)
		"strip":
			return strip.work(q)
		"boats":
			return _boats(q)
		"raft":
			return RaftOrder.work(self, q)
		"load":
			return _loading(q) if vessel else []
		"ship":
			var by := yard.work(q)
			return by if not by.is_empty() else tidy(q)
		"timber":
			return yard.hoard(q)
		"freight":
			return G.folk.freight.help(self, q)
		"scrape":
			return _scrape(q)
		"stow":
			return Stowage.work(self, q)
		"mine":
			return Mine.work(self, q)
		"log":
			return _logs(q)
		"plant":
			var p := Rafting.room(depot, 7.0, 30.0)
			if p == Vector3.INF:
				return []
			var kinds: Array = FloraDefs.TREE_KIND.keys()
			var kind: String = kinds[G.rng.randi() % 3]
			for k: Vector2i in G.flora._near:
				# Сажают то, что здесь и растёт.
				for it: Dictionary in G.flora._near[k].items:
					var sap: String = FloraDefs.LIST[it.k].get("sap", "")
					if sap != "" and Items.has(sap) and G.rng.randf() < 0.05:
						kind = Items.get_def(sap).tree
			return [{"go": p, "r": 1.3, "do": "dig", "t": 3.5, "face": p, "carry": "", "fn": func() -> void:
				if Rafting.vacant(p, 2.6):
					G.flora.plant_tree(kind, p)
					G.snd.at("step_dirt1", p, -6.0)}]
		"stone":
			return _stones(q)
		"food":
			return victual.gather(q)
		"fiber":
			return _pick(q, job)
		"snare":
			return Trapper.work(self, q)
		"unsnare":
			return Trapper.pack(self, q)
		"plank":
			var near := _fetch(q, "plank")
			if not near.is_empty():
				return near
			if count("log") < 1:
				return _logs(q)
			return [{"go": _by_depot(q), "r": 1.6, "do": "saw", "t": 6.0, "face": depot, "carry": "", "fn": func() -> void:
				if spend({"log": 1}):
					add("plank", 4)
				Fx.burst(depot + Vector3(0, 0.8, 0), Color("e3b878"), 10, 1.0)}]
		"stock":
			var call_ := victual.chore(q, me)
			if not call_.is_empty():
				return call_
			var need := {"log": 12, "stone": 12, "food": maxi(10, heads() * 3), "fiber": 16, "plank": 24}
			var best := "log"
			var bk := 1e9
			for id: String in need:
				var k := float(_food() if id == "food" else count(id)) / float(need[id]) + G.rng.randf() * 0.3
				if k < bk:
					bk = k
					best = id
			return work(q, best)
		"house":
			return _house(q)
		"furnish":
			return cabins.fit.work(q)
		"keel", "ribs", "skin", "deck":
			return _hull(q, job)
	return []


## Своё ремесло: повар готовит, строитель строит начатое, остальные держат запас лагеря.
func _own(q: Person) -> Array:
	var m := (q.brain as Mate).m
	var help := G.folk.freight.help(self, q) if host == null else []
	if not help.is_empty():
		return help  # на берегу лежит свой груз: сперва он
	if sea and ashore and not hold_full and goal.is_empty() and (boats.any(func(l: Lighter) -> bool: return l.laden()) or spare_weight() > 220.0) and not boats.is_empty() and offshore():
		# Лагерь пополнил запас, судно на рейде: лишнее сразу везут в трюм.
		var go_ := _loading(q, false)
		if not go_.is_empty():
			return go_
	match str(LIKE.get(m.role, "hunt") if sea else m.get("trade", "hunt")):
		"cook":
			var meal_ := victual.duty(q)
			if meal_.is_empty():
				meal_ = Kitchen.mess(self, q)  # прибрать за собой у огня
			return meal_ if not meal_.is_empty() else victual.forage(q) if raw_food() < feast.want() * 3 and not victual.barren() else []
		"build":
			if not (site.get("queue", []) as Array).is_empty():
				return _house(q)
			if site.has("keel"):
				return _hull(q, "keel")
			return work(q, "plank") if count("plank") < 40 else []
		"wood":
			return _logs(q) if count("log") < 24 else work(q, "plant")
		"mine":
			return _stones(q) if count("stone") < 30 else []
		"hunt":
			var call_ := victual.chore(q, m)
			if not call_.is_empty():
				return call_
			if victual.stock() >= maxi(30, heads() * 3) and count("fiber") < 40:
				var grass := _pick(q, "fiber")
				if not grass.is_empty():
					return grass
			return victual.gather(q) if victual.stock() < victual.goal() else []
	return []


## В пути есть нечего: добывают сами - бьют зверя поблизости и делят на всех, а нет его - ищут ягоды и коренья.
func forage(q: Person) -> Array:
	var m := (q.brain as Mate).m
	var trip := Larder.hunt(q, q.global_position, 38.0, func(_n: float) -> void:
		G.say(Lang.t("%s добывает дичь: отряд сыт") % m.name, "ok")
		for o: Dictionary in mates:
			var p := person(o)
			if o == m or p and p.global_position.distance_to(q.global_position) < 40.0:
				o.fed = G.sky.time)
	if not trip.is_empty():
		return trip
	var a := G.rng.randf() * TAU
	var at := q.global_position + Vector3(cos(a), 0, sin(a)) * 7.0
	return [{"go": at, "r": 1.4, "do": "lift", "t": 6.0, "carry": "", "wait": 8.0, "fn": func() -> void: m.fed = G.sky.time - MEAL * 0.5}]


func _food() -> int:
	var n := 0
	for id in EAT:
		n += count(id)
	return n


## Сколько сырого ждёт огня.
func raw_food() -> int:
	return Hold.RAW.keys().reduce(func(n: int, id: String) -> int: return n + (count(id) if not id in EAT else 0), 0)


## Добытое ложится в лагере.
func gain(_q: Person, id: String, n: int) -> void:
	add(id, n)


var _full := 0


func _by_depot(q: Person) -> Vector3:
	var a := float(q.seed_v % 628) / 100.0
	return depot + Vector3(cos(a), 0, sin(a)) * 1.9


## Где мастерить у склада: [где стоять, куда смотреть]. Лицом наружу, на свободном месте, чтобы изделие не легло в штабель.
func _craft_spot(q: Person) -> Array[Vector3]:
	var from := float(q.seed_v % 628) / 100.0
	for r: float in [1.9, 2.8, 3.7]:
		for i in 8:
			var d := Vector3(cos(from + i * TAU / 8.0), 0, sin(from + i * TAU / 8.0))
			var at := depot + d * r
			var to := depot + d * (r + 1.1)
			at.y = G.world.top(at.x, at.z)
			to.y = G.world.top(to.x, to.z)
			if absf(to.y - at.y) < 0.5 and G.world.water_level(to.x, to.z) < -900.0 and Person.fits(at + Vector3(0, 0.05, 0)) and Person.fits(to + Vector3(0, 0.05, 0)) and Person.fits((at + to) * 0.5 + Vector3(0, 0.05, 0)) and not G.fires.list.any(func(o: Fire) -> bool: return G.flat(o.global_position - to).length() < 1.6):
				return [at, to]
	return [_by_depot(q), depot]


func _put_step(q: Person, id: String, n: int, carry: String) -> Dictionary:
	return {"go": _by_depot(q), "r": 1.6, "do": "drop", "t": 0.6, "face": depot, "carry": carry, "fn": func() -> void:
		if n > 0:
			gain(q, id, n)
		G.snd.at("place_wood" if id in ["log", "plank"] else "place_stone", depot, -5.0)}


func _near(q: Person, test: Callable, far := 55.0) -> Dictionary:
	var best := {}
	var bd := far
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var d := (it.p as Vector3).distance_to(depot) * 0.5 + (it.p as Vector3).distance_to(q.global_position) * 0.6
			if d >= bd or _taken.has(it.id) or G.flora.gone.has(it.id) or it.get("young", false) or absf((it.p as Vector3).y - q.global_position.y) > 9.0 or not test.call(FloraDefs.LIST[it.k], it):
				continue
			bd = d
			best = it
	return best


var _seek: Dictionary = {}  # что ищут -> поиск кольцами, см. Flora.scout
var _dry: Dictionary = {}  # что кончилось вокруг -> когда напомнить снова
const FAR: Array[float] = [170.0, 260.0, 360.0]


## Ещё ищут, где взять: круг не пройден или следующий будет шире.
func seeking() -> bool:
	return _seek.values().any(func(k: Dictionary) -> bool: return not k.has("done") or (k.best as Dictionary).is_empty() and int(k.wide) < FAR.size() - 1)


## Ближний лес или трава кончились: ищут кольцами вокруг, раз от разу шире, несколько десятков клеток за раз.
func _afar(q: Person, what: String, test := Callable()) -> Dictionary:
	var k: Dictionary = _seek.get(what, {})
	var now := Time.get_ticks_msec()
	var old: Dictionary = k.get("best", {})
	if k.has("ours"):
		# Поляну нашёл один - остальные рвут там же, а не ищут каждый заново, пока прочие стоят и ждут ответа.
		var more := _patch(old.p, test)
		if not more.is_empty():
			return more
		k = {}
		old = {}
	if k.is_empty() or k.has("done") and (not old.is_empty() and (_taken.has(old.id) or G.flora.gone.has(old.id)) or old.is_empty() and now > int(k.t) + 8000):
		var wide := mini(int(k.get("wide", -1)) + 1, FAR.size() - 1) if old.is_empty() else int(k.get("wide", 0))
		k = {"c": q.global_position, "i": 0, "best": {}, "t": now, "wide": wide, "test": test}
		_seek[what] = k
	if not k.has("done"):
		G.flora.scout(k, _taken, 240, FAR[int(k.wide)], test)
	if not k.has("done"):
		return {}
	var it: Dictionary = k.best
	if it.is_empty():
		if int(k.wide) == FAR.size() - 1 and now > int(_dry.get(what, 0)):
			_dry[what] = now + 240000
			if what != "log" or host != null:  # о лесе скажет LogTrip, когда поищет и дальше
				G.say((Lang.t("%s: лес вокруг кончился, брёвна взять негде. Привези или посади новый") if what == "log" else Lang.t("%s: травы на волокно вокруг больше нет. Привези")) % word(), "bad")
	elif Crossing.beyond(depot, it.p) != null:
		if test.is_valid() and not Crossing.beyond(depot, it.p):
			k.ours = true
		else:
			k.erase("done")  # это за рекой, и туда уже собираются: в другой раз ищут заново
			_seek.erase(what)
	return it




var _look_t := 0.0
var _bank := {}  # свой берег, который ещё обходят взглядом, см. Ford.shore


## Поиск идёт сам, а не только когда кто-то снова спросит: спрашивают раз в две-три секунды, и отряд стоял, пока круг не пройден.
func _look_round(dt: float) -> void:
	_look_t -= dt
	if _look_t > 0.0:
		return
	_look_t = 0.12
	if not _bank.is_empty() and Ford.spread(_bank, G.us(1500)):
		_bank = {}
	for what: String in _seek:
		var k: Dictionary = _seek[what]
		if not k.has("done"):
			G.flora.scout(k, _taken, 240, FAR[int(k.wide)], k.get("test", Callable()))
			return


## Ближайшее к p, что ещё не сорвано и никем не занято, на том же берегу: своя клетка и соседние.
func _patch(p: Vector3, test: Callable) -> Dictionary:
	var some: Array = []
	for x in range(-2, 3):
		for z in range(-2, 3):
			var c := Flora.cell(p) + Vector2i(x, z)
			for it: Dictionary in G.flora._near[c].items if G.flora._near.has(c) else G.flora.items_of(c):
				var d := G.flat((it.p as Vector3) - p).length_squared()
				if d < 40.0 * 40.0 and not _taken.has(it.id) and not G.flora.gone.has(it.id) and not it.get("young", false) and test.call(FloraDefs.LIST[it.k], it):
					some.append([d, it])
	some.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# Воду на прямой ищут только до ближних: за рекой оказывалась вся поляна, и каждую травинку мерили зря.
	for e: Array in some.slice(0, 16):
		if not Ford.crosses(p, e[1].p):
			return e[1]
	return {}


## Лежащее рядом подбирают раньше, чем валят лес или бьют камень.
const NEARBY := 45.0
const PICK: Array[String] = ["log", "plank", "beam", "stick", "firewood", "bamboo", "charcoal", "bark", "stone", "block", "fiber", "rope", "cloth", "sailcloth", "clay", "sand", "lime", "resin", "wedge", "bone", "fat", "hide"]


## Одно и то же дело берёт любое бревно: берёзовое и ошкуренное не хуже соснового.
static func same(id: String, what: String) -> bool:
	return id in Heap.WOOD if what == "log" else id == what


## Ничьё, своё или от дерева, которое свалил игрок. Деревенское (упало под их топором, лежит у их огня или куплено) не трогают.
func ours(b: LooseItem) -> bool:
	if Ration.his(b.st) and (host != null or Ration.private(b.st)):
		return false  # тара игрока: в чужом отряде она его, а в своём - если он так велел
	if b.has_meta("own") or b.towed or b._wet or b.linear_velocity.length() > 0.4 or not b.notch.is_empty() or not b._cut.is_empty() or G.player.acts.target == b:
		return false
	var p := b.global_position
	for k: String in G.folk._live:
		var v: Dictionary = G.folk.villages.get(k, {})
		var c: Variant = v.get("crew")
		if is_instance_valid(c) and ((c as Crew).taken(b.get_instance_id()) or b in (c as Crew)._logs):
			return false
		if v.has("fire") and G.flat(p - (v.fire as Vector3)).length() < 30.0 and G.flat(p - depot).length() > 14.0:
			return false  # у деревенского огня: положено для них
	for l: Dictionary in G.folk.lumber.list:
		if G.flat(p - G.vec(l.at)).length() < 16.0:
			return false
	return true


## Ближайшая такая вещь на земле. Пусто - рядом ничего нет.
func lying(q: Person, what: String, far := NEARBY) -> LooseItem:
	var best: LooseItem = null
	var bd := far
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or not same(b.st.id, what) or _taken.has(b.get_instance_id()):
			continue
		var d := G.flat(b.global_position - depot).length() * 0.5 + G.flat(b.global_position - q.global_position).length() * 0.5
		if d < bd and absf(b.global_position.y - q.global_position.y) < 9.0 and ours(b):
			bd = d
			best = b
	return best


## Припас, что годится всему отряду: еда и материал. Положил у самого склада - помог с разгрузкой, а не потерял. В запасе только счёт,
## поэтому ношеное, отмеренное и начатое, крупное и чужое так и лежит, см. Keep.Pool.
static func supply_(st: Dictionary) -> bool:
	return Items.get_def(st.id).get("c", "") in ["food", "raw", "build"] and not Cargo.is_cargo(st.id) and not Hands.on_shoulder(st) and st.keys().all(func(k: String) -> bool: return k in ["id", "n", "f"])


const TIDY := 28.0  # от склада: всё полезное ближе этого отряд прибирает, даже если запаса хватает
const IDLE := 12000  # мс: столько оно лежит нетронутым. Положил себе под руку - не выхватывают
var _lain := {}  # вещь -> когда её заметили лежащей
var _tidied := 0


## Брошенное у лагеря - в запас: брёвна, доски, палки, дрова. То, возле чего стоит игрок, полежит минуту: он из этого строит.
func tidy(q: Person) -> Array:
	var now := Time.get_ticks_msec()
	if host or depot == Vector3.INF or now < _tidied:
		return []
	if G.folk.people.filter(func(o: Variant) -> bool: return is_instance_valid(o) and not (o as Person)._steps.is_empty() and (o as Person)._steps[0].has("tidy") and is_same((o as Person)._steps[0].tidy, _lain)).size() >= 2:
		return []
	var box := Tare.stray(self, q)
	if not box.is_empty():
		box[0].tidy = _lain
		return box
	var best := ""
	var it: LooseItem = null
	var bd := INF
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or _taken.has(b.get_instance_id()):
			continue
		var what := "log" if same(b.st.id, "log") else str(b.st.id)
		var d := G.flat(b.global_position - depot).length()
		if d > TIDY or d < 2.4 and what in Stash.PILED or not (what in PICK or d < Tare.YARD and supply_(b.st)) or not ours(b):
			continue
		var since := int(_lain.get_or_add(b.get_instance_id(), now))
		var by_me := b.global_position.distance_to(G.player.global_position) < 5.0
		if now - since < (60000 if by_me else IDLE):
			continue
		if d < bd:
			bd = d
			best = what
			it = b
	if _lain.size() > 400:
		_lain.clear()
	if best == "":
		_tidied = now + 3000
		return front.back(q)
	var steps := _fetch(q, best, it)
	for s: Dictionary in steps:
		s.tidy = _lain
	return steps


## Подойти, взять охапку таких же и отнести в запас.
func _fetch(q: Person, what: String, one: LooseItem = null) -> Array:
	if host or depot == Vector3.INF or one == null and not what in PICK:
		return []
	var b := one if one != null else lying(q, what)
	if b == null:
		return []
	var i := b.get_instance_id()
	var at := b.global_position
	_taken[i] = true
	var got := [0.0]
	var box := {"b": b}  # вещь мог подобрать игрок: замыкание держит её через словарь
	var most := 3.0 if what == "log" else 40.0
	return [{"go": at, "r": 1.7, "do": "lift", "t": 1.0, "face": at, "carry": "", "undo": func() -> void: _taken.erase(i), "fn": func() -> void:
			_taken.erase(i)
			if not is_instance_valid(box.b) or (box.b as Node).is_queued_for_deletion():
				q._steps.clear()  # подобрал игрок
				return
			var it := box.b as LooseItem
			for o in G.loose.same_near(it, 2.6) + _mix(it, what):
				if float(got[0]) < most and ours(o) and not o.is_queued_for_deletion() and (o == it or not _taken.has(o.get_instance_id())):
					got[0] = float(got[0]) + maxf(0.34, Gifts.pieces(o.st))
					o.queue_free()
			G.loose.stir(at, 2.6)},
		{"go": _by_depot(q), "r": 1.6, "do": "drop", "t": 0.6, "face": depot, "carry": what if what in ["log", "plank", "stick", "firewood", "beam", "bamboo"] else "block", "undo": func() -> void:
			if float(got[0]) > 0.0 and is_instance_valid(q) and q.is_inside_tree():
				G.loose.drop({"id": what, "n": maxi(1, roundi(float(got[0])))}, q.global_position + Vector3(0, 0.7, 0)), "fn": func() -> void:
			gain(q, what, maxi(1, roundi(float(got[0]))))
			G.snd.at("place_wood" if what in ["log", "plank", "beam", "stick"] else "place_stone", depot, -5.0)}]


## Брёвна другой породы рядом с этим: их берут той же охапкой.
func _mix(b: LooseItem, what: String) -> Array[LooseItem]:
	var out: Array[LooseItem] = []
	if what != "log":
		return out
	for n: Node in G.loose.get_children():
		var o := n as LooseItem
		if o and o != b and o.st.id != b.st.id and same(o.st.id, what) and o.global_position.distance_to(b.global_position) < 2.6:
			out.append(o)
	return out


func _logs(q: Person) -> Array:
	var near := _fetch(q, "log")
	if not near.is_empty():
		return near
	var tree := func(d: Dictionary, _i: Dictionary) -> bool: return d.t == "tree" and float(d.len) > 0.0 and d.log != ""
	var it := _near(q, tree)
	if it.is_empty():
		it = _afar(q, "log")
		if (not it.is_empty() or _seek.has("log") and _seek.log.has("done")) and trips.far(it) and trips.gather():
			return trips.steps(q, (q.brain as Mate).m) if q.brain is Mate and (q.brain as Mate).m.has("haul_away") else []
		if it.is_empty():
			return []
	var go := _across(q, "log", it, tree)
	if not (go[1] as Array).is_empty():
		return go[1]
	it = go[0]
	_taken[it.id] = true
	var beats := [0]
	var due := {}  # брёвна на плече: в записи они уже в запасе, см. in_hand
	var side := ((depot - (it.p as Vector3)) * Vector3(1, 0, 1)).normalized()
	return [{"go": (it.p as Vector3) + side * 0.9, "r": 1.4, "do": "chop", "t": 45.0, "face": it.p, "carry": "", "undo": func() -> void: _taken.erase(it.id), "each": func() -> bool:
			if G.flora.gone.has(it.id):
				return true
			if not G.flora._near.has(Flora.cell(it.p)):
				beats[0] += 1
				if int(beats[0]) > 9:
					G.flora.fell_far(it)
				return int(beats[0]) > 9
			return G.flora.chop(it, q.global_position, 2.4) <= 0.0, "fn": func() -> void: _taken.erase(it.id)},
		{"go": Vector3.INF, "r": 1.0, "do": "cut", "t": 5.0, "face": it.p, "carry": "", "fn": func() -> void:
			due.log = 3
			lift_logs(it.p)}] + _by_water(q, it) + [_put_step(q, "log", 3, "log").merged({"due": due})]


## Свои брёвна от этого дерева забирают с земли, чужих не трогают.
func lift_logs(at: Vector3) -> void:
	var n := 0
	for b in G.loose.get_children():
		if b is LooseItem and same((b as LooseItem).st.id, "log") and (b as LooseItem).global_position.distance_to(at) < 13.0 and n < 3 and not b.is_queued_for_deletion() and not b.has_meta("own"):
			n += 1
			b.queue_free()


func _by_water(_q: Person, it: Dictionary) -> Array:
	var r := Rafting.route(it.p, depot)
	if r.is_empty():
		return []
	return [{"go": r.a, "r": 2.6, "do": "drop", "t": 1.2, "carry": "log", "fn": func() -> void: G.snd.any("splash", 3, r.a, -4.0)}, Rafting.ride(r.a, r.b),
		{"go": Vector3.INF, "r": 1.0, "do": "lift", "t": 0.4, "carry": "", "fn": func() -> void: over.adopt(r.a, r.b, 3)}]


func _stones(q: Person) -> Array:
	var near := _fetch(q, "stone")
	if not near.is_empty():
		return near
	var rock := func(d: Dictionary, i: Dictionary) -> bool: return d.t == "rock" and float(d.r) < 2.0 and Seaway.depth(i.p) < 0.6  # под водой киркой не бьют: над валуном на дне кружили вплавь
	var it := _near(q, rock, 80.0)
	var go := _across(q, "stone", it, rock, 80.0)
	if not (go[1] as Array).is_empty():
		return go[1]
	it = go[0]
	# Нет валунов - камень выбирают из одной ямы у лагеря, а не тычут киркой где попало.
	var at: Vector3 = it.p if not it.is_empty() else Toil.dugout(depot)
	at.y = G.world.top(at.x, at.z)
	return [{"go": at, "r": 1.6 + float(it.get("s", 0.6)) if not it.is_empty() else 1.0, "do": "ore" if not it.is_empty() else "dig", "t": 9.0, "face": at, "soil": "stone", "carry": "", "fn": func() -> void:
			G.snd.any("pick", 3, at)
			Fx.burst(at + Vector3(0, 0.4, 0), Color("a5a09c"), 12, 2.4, 0.05)},
		_put_step(q, "stone", 5, "block")]


func _pick(q: Person, what: String) -> Array:
	var near := _fetch(q, what)
	if not near.is_empty():
		return near
	var grows := func(d: Dictionary, i: Dictionary) -> bool:
		if d.t == "berry":
			return what == "food" and G.flora.has_berries(i)
		if d.t != "pick" or not d.has("give"):
			return false
		for id: String in d.give:
			if what in ["fiber", "stick"] and id == what or what == "food" and (id in EAT or Hold.RAW.has(id)):
				return true
		return false
	var it := _near(q, grows, 80.0)
	if it.is_empty() and what == "fiber":
		it = _afar(q, what, grows)
	if it.is_empty():
		return []
	var go := _across(q, what, it, grows, 80.0)
	if not (go[1] as Array).is_empty():
		return go[1]
	it = go[0]
	var out := [_pluck(it, q)]
	# За одной травинкой не ходят: рвут охапку, что растёт рядом с первой. Канаты и паруса большого судна вязли на половину всей стройки.
	if depot != Vector3.INF:
		var far_ := G.flat((it.p as Vector3) - depot).length()
		var more := []
		for x in range(-1, 2):
			for z in range(-1, 2):
				var c := Flora.cell(it.p) + Vector2i(x, z)
				for o: Dictionary in G.flora._near[c].items if G.flora._near.has(c) else G.flora.items_of(c):
					if not _taken.has(o.id) and not G.flora.gone.has(o.id) and not o.get("young", false) and G.flat((o.p as Vector3) - (it.p as Vector3)).length() < (7.0 if far_ < 20.0 else 14.0 if far_ < 60.0 else 20.0) and absf((o.p as Vector3).y - (it.p as Vector3).y) < 3.0 and grows.call(FloraDefs.LIST[o.k], o):
						more.append(o)
		more.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.p as Vector3).distance_squared_to(it.p) < (b.p as Vector3).distance_squared_to(it.p))
		var most := 4 if far_ < 20.0 else 8 if far_ < 60.0 else 14  # шли далеко - и охапка больше
		for o: Dictionary in more.slice(0, most * 3):
			if out.size() > most:
				break
			if not Ford.crosses(it.p, o.p):
				out.append(_pluck(o, q))
	return out


## Сорвать одно растение.
func _pluck(it: Dictionary, q: Person) -> Dictionary:
	_taken[it.id] = true
	return {"go": it.p, "r": 1.0, "do": "lift", "t": 1.2, "face": it.p, "carry": "", "undo": func() -> void: _taken.erase(it.id), "fn": func() -> void:
		_taken.erase(it.id)
		if G.flora.gone.has(it.id):
			return
		var d: Dictionary = FloraDefs.LIST[it.k]
		for id: String in d.get("give", {}):
			gain(q, id, int(d.give[id]))
		if d.t == "berry":
			G.flora.gone["b" + str(it.id)] = G.sky.day() + 3
			G.flora.rebuild_at(it.p)
		else:
			G.flora.remove(it, d.get("grow", 4))}


# --- дом


## Простая избушка там, куда смотрит игрок. Другие дома заказывают на странице: см. HouseScreen и Cabin.
func lay_house() -> String:
	return cabins.quick()


func _house(q: Person) -> Array:
	return cabins.work(q)


# --- судно


## Киль под отряд: на берегу перед игроком, носом направо.
func lay_keel(l := 9.0) -> String:
	var p := G.player
	var c := p.global_position + (p.look() * Vector3(1, 0, 1)).normalized() * 4.0
	var yaw := p.yaw
	# Стапель рядом - киль кладут на него и вдоль него, носом от воды. Короткий стапель сперва наращивают вверх по берегу.
	var sl := Slip.close(c, 45.0)
	if not sl.is_empty() and l > Vehicle.BOAT and Fittings.slip_of(float(sl.wide)) < Fittings.slip_for(l):
		return Slip.fits(sl, l)
	if not sl.is_empty():
		var more := Slip.short(sl, l)
		if more > 0 and site.get("long", 0.0) != l:
			var up: Vector3 = -(sl.dir as Vector3)
			var bad := _shore(sl.top, up, more * float(sl.step))
			if bad != "":
				return bad
			var last := -1
			for id: int in sl.ids:
				if last < 0 or (G.build.parts[id] as Build.Piece).xf.origin.y > (G.build.parts[last] as Build.Piece).xf.origin.y:
					last = id
			site = {"slip": {"at": sl.top, "dir": up, "n": more, "done": 0, "last": last, "g": Fittings.slip_of(float(sl.wide))}, "long": l}
			lodge(sl.top, _ground((sl.top as Vector3) + (sl.dir as Vector3).cross(Vector3.UP) * _beside(l)), l)
			G.say(Lang.t("%s: стапель короток для киля %s м, сперва нарастим его. Секций: %d") % [word(), G.fmt(l), more], "ok")
			return ""
		c = Slip.berth(sl, l)
		yaw = atan2(-(sl.dir as Vector3).z, -(sl.dir as Vector3).x) * -1.0 - PI * 0.5
	elif not Slip.anywhere and Slip.site(c, l).bad != "":
		# Здесь киль не заложить: ищут ближний берег и идут туда.
		var to := Slip.look(c, l, SHORE + l * 6.0)
		if to.bad != "":
			return to.bad
		var go := maxf(0.0, float(to.edge) - l * 0.5 - 1.5)
		c += (to.dir as Vector3) * go
		yaw = atan2(-(to.dir as Vector3).z, -(to.dir as Vector3).x) * -1.0 - PI * 0.5
		G.say(Lang.t("%s: идём к берегу, %d м %s") % [word(), int(go), Vehicle.side_of(to.dir)], "ok")
	c.y = G.world.top(c.x, c.z)
	var st := {"id": "keel", "n": 1, "l": l}
	var q := Yard._plan_keel(st, {"position": c, "normal": Vector3.UP}, null, yaw)
	if sl.is_empty() and (q.bad != "" or _hot(c, l * 0.5) or _tight(c, l, yaw)):
		# Под ногами косогор или рядом огонь - ищут место ровнее неподалёку, а не отказываются от всей постройки.
		var g := _even(c, l, yaw)
		if not g.is_empty():
			var go := G.flat(g.at).distance_to(G.flat(c))
			var hot: bool = q.bad == "" and _hot(c, l * 0.5)
			var tight: bool = q.bad == "" and not hot
			q = Yard._plan_keel(st, {"position": g.at, "normal": Vector3.UP}, null, g.yaw)
			if q.bad == "":
				if go > 1.0:
					G.say((Lang.t("%s: здесь огонь, киль положим в стороне, %d м %s") if hot else Lang.t("%s: здесь тесно, киль положим рядом, %d м %s") if tight else Lang.t("%s: здесь неровно, киль положим рядом, %d м %s")) % [word(), ceili(go), Vehicle.side_of((g.at - c).normalized())], "ok")
				c = g.at
	if q.bad != "":
		return q.bad
	site = {"keel": q, "at": c, "need": {"log": ceili((l - 4.0) / 3.0) + 1}}
	# Склад сбоку: киль ложится вдоль взгляда, и впереди брёвна оказались бы под самым корпусом.
	lodge(c, _ground(c + (((q.xf as Transform3D).basis.x if sl.is_empty() else sl.dir as Vector3) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP) * _beside(l)), l)
	return ""


## Есть ли рядом открытый огонь: стройку в досягаемости искр не затевают. r - сколько занимает сама стройка.
static func _hot(c: Vector3, r: float) -> bool:
	return G.fires.list.any(func(f: Fire) -> bool: return is_instance_valid(f) and f.host == null and not f.boxed() and G.flat(f.global_position).distance_to(G.flat(c)) < r + SPARK)


const SPARK := 5.0  # дальше от костра дерево не тлеет, с запасом


## Ровное сухое место под киль вокруг c, ближайшее: {at, yaw}. Пусто - такого рядом нет.
func _even(c: Vector3, l: float, yaw: float) -> Dictionary:
	var r := 0.0
	while r <= 36.0:
		for i in 1 if r == 0.0 else 12:
			var a := i * TAU / 12.0
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			p.y = G.world.top(p.x, p.z)
			if _hot(p, l * 0.5):
				continue
			for k in 4:
				var turn := yaw + k * PI * 0.25
				var x := Basis(Vector3.UP, turn + PI * 0.5).x
				var lo := 1e9
				var hi := -1e9
				var ok := true
				for j in 9:
					var o := p + x * l * (j / 8.0 - 0.5)
					var g := G.world.surface(o.x, o.z, p.y + 2.5)
					lo = minf(lo, g)
					hi = maxf(hi, g)
					var w := G.world.water_level(o.x, o.z)
					ok = ok and hi - lo < 1.2 and (w < -900.0 or w < g) and (j % 2 or G.build.structure.near(Vector3(o.x, g + 0.6, o.z), 1.6).is_empty())
					if not ok:
						break
				ok = ok and not _tight(p, l, turn)
				if ok and Slip.look(p, l, l * 0.5 + maxf(l * 1.5, 12.0)).bad == "" or ok and Slip.anywhere:
					return {"at": p, "yaw": turn}
		r += 3.0
	return {}


## Тесно ли килю: у борта с каждой стороны нужен проход, иначе за домом или забором люди не обойдут стройку.
func _tight(c: Vector3, l: float, yaw: float) -> bool:
	var x := Basis(Vector3.UP, yaw + PI * 0.5).x
	var side := x.cross(Vector3.UP)
	for i in 5:
		for e: float in [-1.0, 0.0, 1.0]:
			var o := c + x * l * (i / 4.0 - 0.5) + side * e * _beside(l)
			if not G.build.structure.near(Vector3(o.x, G.world.top(o.x, o.z) + 0.6, o.z), 1.6).is_empty():
				return true
	return false


## Склад стройки сбоку от судна, не под его бортом. Крупнее шлюпки - за лесами и тропой вокруг них: штабели ложатся метра на три вокруг
## склада, и прежде они перегораживали дорогу к лесам.
static func _beside(l: float) -> float:
	return 3.4 + l * 0.17 if l <= Vehicle.BOAT else l * 0.17 + Scaffold.SWEEP + Scaffold.PAD + 3.2


## Поместятся ли полозья отсюда вдоль dir: ровно ли, сухо ли и не стоит ли там чего.
func _shore(at: Vector3, dir: Vector3, l: float) -> String:
	var was := G.world.top(at.x, at.z)
	var r := Fittings.SLIP.x
	while r < l + Fittings.SLIP.x:
		var p := at + dir * minf(r, l)
		var y := G.world.top(p.x, p.z)
		if absf(y - was) > Fittings.SLIP.x * 0.55 or G.world.water_level(p.x, p.z) > -900.0 and G.world.water_level(p.x, p.z) > y + 0.1:
			return Lang.t("Стапелю нужно %s м ровного берега, а здесь столько нет") % G.fmt(l)
		p.y = y
		for id in G.build.structure.near(p + Vector3(0, 0.6, 0), 1.6):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.data.get("form", "") != "slipway":
				return Lang.t("Стапелю мешает постройка: нужно %s м свободного берега") % G.fmt(l)
		was = y
		r += Fittings.SLIP.x
	return ""


## Ближайший к месту сбора остов на киле.
func ship() -> Yard.Ship:
	var best: Build.Piece = null
	for id in G.build.structure.near(depot, 90.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "keel" and (best == null or p.xf.origin.distance_to(depot) < best.xf.origin.distance_to(depot)):
			best = p
	Yard.touch()
	return Yard.ship_of(best) if best else null


## Следующая деталь корпуса: {item, xf, size, data, need}. Пусто - этот этап закончен.
func next_part(s: Yard.Ship, what: String) -> Dictionary:
	var L := s.len()
	var k := maxf(L / 3.2, 2.0)
	var w := float(s.keel.data.get("w", minf(Yard.rib_half(k), L * 0.24)))
	var h := float(s.keel.data.get("h", Yard.rib_tall(k)))
	match what:
		"ribs":
			var a := -L * 0.5 + (0.25 if L >= Yard.BIG or Yard.modern(s) else 0.8)
			var b := Yard.nose(s)
			var n := maxi(3, roundi((b - a) / 1.25))
			var order := range(n + 1)
			order.sort_custom(func(i: int, j: int) -> bool: return absf(i - n * 0.5) < absf(j - n * 0.5))
			for i: int in order:
				var x := snappedf(lerpf(a, b, float(i) / n), 0.05)
				if s.ribs.any(func(p: Build.Piece) -> bool: return absf(float(p.data.x) - x) < 0.58):
					continue
				var d := Yard.design(s, x, w, h)
				var top := float(d.h)
				var data := {"form": "rib", "keel": s.rid, "x": x, "w": d.w, "h": d.h, "m": d.m, "top": [top, top], "k": int(k)}
				if s.ribs.is_empty():
					data.base = [w, h]
				return {"item": "rib", "xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + top * 0.5, 0)), "size": Vector3(Shaped.RIB.x, top, float(d.w) * 2.0), "data": data, "need": {"log": maxi(2, int(k / 2.0))}}
		"skin":
			for j in s.rows() + 4:
				for side: float in [-1.0, 1.0]:
					for i in s.stations.size() - 1:
						var r := Yard.skin_at(s, i, side, j, (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5)
						if not r.is_empty():
							return _board(r)
			if Yard.transom(s):
				var r := Yard._plan_transom(s, Vector3.ZERO)
				if r.bad == "":
					return _board(r)
		"deck":
			var y := snappedf(h * 0.52, 0.05)
			for p in s.decks:
				y = float(p.data.y)
			var m := Yard.strips(s)
			for i in s.stations.size() - 1:
				var x := (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5
				for j in m:
					if absf(x) < 0.8 and absi(j * 2 - m + 1) <= 1 and L > 8.0:
						continue  # здесь остаётся люк в трюм
					var r := Yard.deck_at(s, i, y, j, m, x)
					if not r.is_empty():
						return _board(r)
	return {}


func _board(r: Dictionary) -> Dictionary:
	var c := maxi(1, roundi(float(r.len) * float(r.wide) / 0.5 + 0.2))
	r.data.n = c
	r.data.pegs = c
	return {"item": "plank", "xf": r.xf, "size": r.size, "data": r.data, "need": {"plank": c}}


## Корпус по старым приказам: киль, шпангоуты, обшивка, палуба подряд. Работу раздаёт Shipyard.
func _hull(q: Person, what: String) -> Array:
	if what == "keel" and site.has("slip"):
		return _slip(q)  # стапель короток: сперва наращивают
	return yard.hull(q, what)


## Скрести днище судна на стапеле всем вместе.
func _scrape(q: Person) -> Array:
	var s := ship()
	if s == null or s.host or float(s.keel.data.get("foul", 0.0)) <= 0.0:
		G.say(Lang.t("Днище чистое. Прикажи, что чинить, или спускай судно"), "ok")
		_advance("scrape", "own" if not camp.is_empty() else "stay")
		return []
	var i := mates.find((q.brain as Mate).m)
	var x := lerpf(-0.4, 0.4, fmod(i * 0.37 + G.rng.randf() * 0.2, 1.0)) * s.len()
	var side := 1.0 if i % 2 else -1.0
	var at := s.xf * Vector3(x, 0.6, side * (float(s.keel.data.get("w", 1.5)) * 0.8 + 0.7))
	return [{"go": at, "r": 1.8, "do": "saw", "t": 4.0, "face": s.xf * Vector3(x, 0.6, 0), "carry": "", "fn": func() -> void: Fouling.scrape(s, 0.03, at)}]


## Чем заняться, когда приказ выполнен: обустроить лагерь или ждать рядом.
func _after() -> String:
	for m: Dictionary in mates:
		if m.job != "follow":
			m.post = G.arr(depot)
	return "own" if not camp.is_empty() else "stay"


## Этап закончен - вся артель переходит к следующему.
func _advance(was: String, next: String) -> void:
	for m: Dictionary in mates:
		if m.job == was:
			m.job = next
	agenda.over(was)


# --- лагерь


## Чего ещё не хватает лагерю: костёр с вертелом, лежанки под крышей игрока, шалаши на троих. Считают и игрока. Пусто - готов.
func _camp_next(lit := false) -> Dictionary:
	if camp.is_empty():
		return {}
	var at: Vector3 = camp.at
	if not _hut.is_empty() and is_same(_hut.ids, camp.ids) and not (_hut.rest as Array).is_empty():
		return {"what": "rise", "at": _hut.at}  # этот ещё ставят: его лежанок пока нет, и лагерь не готов
	if camp.has("rest"):
		return {"what": "rise", "at": at}  # не достроили до записи
	if not lit and not camp.get("fire", false):
		return {"what": "fire", "at": at}
	var need := post.men.size() if post.busy else mates.size() + 1 - (post.men.size() if post.on() else 0)
	if need > int(camp.get("for", need)):
		# Людей прибавилось: место под шалаш и деревья под гамаки ищут заново.
		camp.erase("full")
		camp.erase("slung")
		camp.grown = true
	camp["for"] = need
	var have := beds().size()
	if have < need and not camp.get("full", false):
		var free := Pitch.bunks(at, 14.0)
		if not free.is_empty():
			return {"what": "bunk", "at": free[0].origin, "xf": free[0]}
		if int(camp.huts) < need:
			var xf := Pitch.spot(at, Pitch.HUT, 3.9, 16.0 if int(camp.huts) < 4 else 18.0, 0.7 + int(camp.huts) * 2.1, Pitch.GAP, Pitch.HEARTH, [[depot, 1.6]])
			if xf.origin != Vector3.INF:
				return {"what": "hut", "at": xf.origin, "xf": xf, "beds": 3 if int(camp.huts) > 0 else mini(3, need - have)}
		if have == 0 and int(camp.huts) == 0:
			G.say(Lang.t("%s: шалашам здесь нет места, ляжем как придётся. Найди место поровнее") % word(), "bad")
		camp.full = true  # тесно: больше шалашей не встанет, дальше гамаки
	# Кому крыши не хватило, тем вешают гамаки, если рядом есть пара деревьев.
	if not camp.get("slung", false):
		if have < need:
			var best := {}
			for q: Dictionary in Berth.pairs(at, 13.0):
				if best.is_empty() or (q.xf.origin as Vector3).distance_to(at) < (best.xf.origin as Vector3).distance_to(at):
					best = q
			if not best.is_empty():
				return {"what": "sling", "at": best.xf.origin, "plan": best}
		camp.slung = true
	return {}


## Лежанки и гамаки лагеря, ближние первыми.
func beds() -> Array:
	var out := []
	if camp.is_empty():
		return out
	for id in G.build.structure.near(camp.at, 20.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.fix in ["bed", "sling"] and p.folk == 0 and p.item != "bed" and not Tents.packed(p):
			out.append(p)
	# Место игрока - его постель, а нет её, то последнее: своих на неё не кладут, пока есть другие.
	var own := func(p: Build.Piece) -> bool: return not p.data.has("tent") or G.player.home != Vector3.INF and G.flat(G.player.home).distance_to(G.flat(p.xf.origin)) < 0.9
	out.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.id < b.id if own.call(a) == own.call(b) else own.call(b))
	return out


func bed_of(m: Dictionary) -> Build.Piece:
	var own := cabins.bed_of(m)  # свой дом лучше шалаша
	if own:
		return own
	if post.has(m) and not post.busy:
		return post.inside(bed_of.bind(m))
	var i := post.men.find(Court.key(m)) if post.busy else cabins.turn(m)  # места лагеря - тем, кому в домах не хватило
	if post.on() and not post.busy and cabins.houses.is_empty():
		i = mates.filter(func(o: Dictionary) -> bool: return not post.has(o)).find(m)
	return _beds[i] if i >= 0 and i < camp_beds() else null


## Сколько мест в лагере.
func camp_beds() -> int:
	var now := Time.get_ticks_msec()
	if now > _beds_at:
		_beds_at = now + 3000
		_beds = beds()
	return _beds.size()


var _beds: Array = []
var _beds_at := 0


var _hut := {}  # шалаш, который сейчас ставят, см. Tents


var _pitcher: Variant = null  # кто сейчас несёт костёр или лежанку


## Чего ещё не хватает шалашу, который ставят: без этого после загрузки он так и остался бы недостроенным.
func _unbuilt() -> Array:
	if _hut.is_empty() or not is_same(_hut.ids, camp.get("ids")):
		return camp.get("rest", [])
	return (_hut.rest as Array).map(func(e: Array) -> Array: return [e[0], G.xf_arr(e[1]), G.arr(e[2]), e[3]])


## Стоит ли ещё этот лагерь.
func _lives(c: Dictionary) -> bool:
	return is_same(c, camp) or is_same(c, post.camp)


## Сделать что-то в этом лагере: в своём или во втором.
func _in(c: Dictionary, fn: Callable) -> void:
	if is_same(c, camp):
		fn.call()
	elif is_same(c, post.camp):
		post.inside(fn)


func _camp_step(q: Person) -> Array:
	if not post.busy and q.brain is Mate and post.has((q.brain as Mate).m):
		return post.inside(_camp_step.bind(q))
	if not _hut.is_empty() and not camp.is_empty() and is_same(_hut.ids, camp.ids) and not (_hut.rest as Array).is_empty():
		return G.folk.tents.steps(q, _hut) if Tents.hands(_hut) < Tents.HANDS else []
	_hut = {}
	if camp.has("rest"):
		# Не достроили до записи: доделывают тот же шалаш, а не начинают новый.
		var left: Array = (camp.rest as Array).map(func(e: Array) -> Array: return [e[0], G.arr_xf(e[1]), G.vec(e[2]), e[3]])
		camp.erase("rest")
		var c0 := Vector3.ZERO
		for e: Array in left:
			c0 += (e[1] as Transform3D).origin / left.size()
		c0.y = G.world.top(c0.x, c0.z)
		var was := camp
		_hut = G.folk.tents.up(left, camp.ids, c0, [q], func() -> void: _in(was, _built))
		return q._steps if not _hut.is_empty() else []
	var c := _camp_next()
	# Взялся один. Дело у него перебили или он пропал с глаз - берётся следующий, а не стоит недостроенный лагерь до утра.
	var taken: bool = is_instance_valid(_pitcher) and (_pitcher as Person)._steps.any(func(e: Dictionary) -> bool: return e.has("lair") and is_same(e.lair, camp.ids))
	if taken and c.get("what", "") == "fire":
		c = _camp_next(true)  # один разводит огонь, а остальные тем временем берутся за шалаш
		taken = c.get("what", "") != "hut"
	if c.is_empty() and not taken:
		agenda.over("camp")
	if c.is_empty() or taken:
		return []
	var own := camp  # пока несут, лагерь могли снять или разбить в другом месте
	if c.what != "hut":
		_pitcher = q
	var p: Vector3 = c.at
	p.y = G.world.top(p.x, p.z)
	if c.what == "hut":
		camp.huts = int(camp.huts) + 1
		var up := func() -> void: _in(own, _built)
		_hut = G.folk.tents.up(Tents.hut(c.xf, int(c.beds), {"nail": true, "tent": int(camp.huts)}), camp.ids, p, [q], up)
		return q._steps if not _hut.is_empty() else []
	var aside := p + Vector3(-4.0, 0, 3.0)
	var by := _reach(q, p, aside) if c.what == "bunk" else Vector3.INF
	return [{"lair": own.ids, "go": aside, "r": 1.6, "do": "lift", "t": 1.6, "face": aside, "carry": "", "wait": 15.0, "fn": Callable()},
		{"lair": own.ids, "go": by if by != Vector3.INF else p + Vector3(0.9, 0, 0.9), "r": 0.8 if by != Vector3.INF else 1.8, "do": "tie", "t": 4.0, "face": p, "carry": "firewood" if c.what == "fire" else "bedroll", "fn": func() -> void: _in(own, _settle_in.bind(c, p))}]


## Костёр, гамак или лежанка на месте.
func _settle_in(c: Dictionary, p: Vector3) -> void:
	if c.what == "fire":
		if camp.get("fire", false):
			return
		camp.fire = true
		var f := G.fires.make(p + Vector3(0, 0.02, 0), "campfire")
		f.camp = true
		f.fuel = 900.0
		f.on = "spit"
		f.rebuild()
		f.ignite()
	elif c.what == "sling":
		(camp.ids as Array).append(G.build.add("hammock", c.plan.xf, c.plan.size, c.plan.data, true))
	elif c.what == "bunk":
		(camp.ids as Array).append(G.build.add("bedroll", c.xf, Items.get_def("bedroll").part.size, {"tent": 1}, true))
	G.snd.at("place_wood", p, -3.0)
	_built()


func _built() -> void:
	if _camp_next().is_empty():
		_camped()


## Откуда стелют лежанку: свободное место рядом, с которого до неё ничего не загораживает - обычно вход шалаша. Прежде вставали всегда
## с одного угла, и если там скат, то к лежанке не подойти никогда. INF - такого места нет.
static func _reach(q: Person, p: Vector3, from: Vector3) -> Vector3:
	var best := Vector3.INF
	var bs := 1e9
	for r: float in [1.2, 1.6, 2.0, 2.4]:
		for i in 16:
			var a := i * TAU / 16.0
			var o := p + Vector3(cos(a), 0, sin(a)) * r
			o.y = G.world.top(o.x, o.z)
			var cost := r * 2.0 + G.flat(o).distance_to(G.flat(from)) * 0.3
			if cost > bs or absf(o.y - p.y) > 0.6 or G.water.level(o) > o.y + 0.2 or not q.fits(o + Vector3(0, 0.05, 0)):
				continue
			if G.ray(o + Vector3(0, 0.55, 0), p + Vector3(0, 0.45, 0), G.LAYER_BUILD).is_empty():
				bs = cost
				best = o
	return best


func _camped() -> void:
	if post.busy:
		G.say(Lang.t("%s: второй лагерь готов") % word(), "ok")
		camp.erase("grown")
		return
	G.say((Lang.t("%s: лагерь расширили, спальных мест хватает всем") if camp.get("grown", false) else Lang.t("%s: лагерь разбит")) % word(), "ok")
	camp.erase("grown")
	agenda.over("camp")
	if not goal.is_empty():
		for m: Dictionary in mates:
			if m.job == "own":
				m.job = "make"  # крыша есть - назад к заготовкам


## Ближайшее сухое место, где вокруг хватит земли на костёр и шалаши. INF - до берега далеко.
static func _ashore(at: Vector3) -> Vector3:
	for r in range(4, 21, 2):
		for i in 16:
			var p := at + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
			if range(8).all(func(k: int) -> bool: return G.world.water_level(p.x + cos(k * TAU / 8.0) * 4.0, p.z + sin(k * TAU / 8.0) * 4.0) < -900.0) and G.world.water_level(p.x, p.z) < -900.0:
				return Vector3(p.x, G.world.top(p.x, p.z), p.z)
	return Vector3.INF


## calm - дел у людей не меняют: лагерь переносят к стройке.
func make_camp(at: Vector3, calm := false) -> String:
	if G.world.water_level(at.x, at.z) > -900.0:
		at = _ashore(at)  # стоя по щиколотку в воде, показывают на берег рядом
		if at == Vector3.INF:
			return Lang.t("Здесь вода, лагерь ставят на берегу")
	if not camp.is_empty():
		return Lang.t("Лагерь уже стоит. Сними его, потом ставь новый")
	# Костёр игрока рядом - лагерь ставят вокруг него, второго не разводят.
	var f := Pitch.hearth(at, 13.0)
	# У недостроенного судна огня не разводят.
	var hull := func(p: Vector3) -> bool: return yard.at != Vector3.INF and not yard.o.is_empty() and G.flat(p).distance_to(G.flat(yard.at)) < float(yard.o.l) * 0.5 + SPARK
	if f == null and (hull.call(at) or Pitch.spot(at, Pitch.HUT, 3.9, 16.0, 0.7).origin == Vector3.INF):
		# Шалаш здесь не поставить: косогор, лес или дома. Ищут место рядом, а нет его - говорят сразу.
		var was := at
		at = Vector3.INF
		for i in 60:
			var a := i * 2.4
			var p := was + Vector3(cos(a), 0, sin(a)) * (8.0 + i * 0.7)
			p.y = G.world.top(p.x, p.z)
			if G.world.water_level(p.x, p.z) < -900.0 and absf(p.y - was.y) < 9.0 and not hull.call(p) and Pitch.spot(p, Pitch.HUT, 3.9, 16.0, 0.7).origin != Vector3.INF:
				at = p
				break
		if at == Vector3.INF:
			return Lang.t("Здесь шалаш не поставить: неровно или тесно. Найди место поровнее")
		G.say(Lang.t("%s: здесь тесно, встанем рядом, %d м %s") % [word(), ceili(G.flat(at).distance_to(G.flat(was))), Vehicle.side_of((at - was).normalized())], "ok")
	camp = {"at": f.global_position if f else at, "huts": 0, "ids": [], "fire": f != null, "lent": f != null}
	at = camp.at
	# Штабеля - в стороне: до огня и шалашей от них тоже проход.
	var xf := Pitch.spot(at, Vector2(4.6, 4.2), 5.0, 13.0, -0.64, 1.0, 4.4)
	depot = xf.origin if xf.origin != Vector3.INF else at + Vector3(3.2, 0, -2.4)
	depot.y = G.world.top(depot.x, depot.z)
	camp.store = depot
	for m: Dictionary in [] if calm else mates if only.is_empty() else only:
		if m.job in ["follow", "stay", "make"]:  # заготовки подождут крыши: потом к ним вернутся
			m.job = "own"
			m.erase("off")
	if agenda.on() and agenda.of("camp").is_empty():
		agenda._add("camp")
	return ""


## Всё, из чего сложен лагерь. После загрузки номеров в списке нет, поэтому ищем и по метке.
func camp_ids() -> Array[int]:
	var out: Array[int] = []
	for id: int in camp.get("ids", []):
		if G.build.parts.has(id):
			out.append(id)
	for id in G.build.structure.near(camp.at, 16.0):
		if (G.build.parts[id] as Build.Piece).data.has("tent") and not id in out and not Tents.packed(G.build.parts[id]):
			out.append(id)
	return out


## Снять: шалаши и лежанки разобраны, костёр залит, запас остаётся у людей и ляжет на новом месте. calm - дел у людей не меняют.
func strike_camp(calm := false) -> String:
	if camp.is_empty():
		return Lang.t("Лагеря нет")
	if not calm and post.on():
		post.close()
	if not _hut.is_empty():
		G.folk.tents.drop(_hut)
		_hut = {}
	var packs := {}  # шалаш -> его детали
	for id in camp_ids():
		(packs.get_or_add(int((G.build.parts[id] as Build.Piece).data.get("tent", 0)), []) as Array).append(id)
	for f in G.fires.list.duplicate():
		if not f.folk and (f.camp and f.global_position.distance_to(camp.at) < 40.0 or not camp.get("lent", false) and f.global_position.distance_to(camp.at) < 0.6):
			Kitchen.douse(f)
	for kind: String in ["crate", "keg", "bale"]:
		for p: Build.Piece in _tare(kind):
			G.build.lifting = true
			G.build.remove(p.id)
			G.build.lifting = false
			add("fiber" if kind == "bale" else "plank", 8 if kind == "bale" else 4)
	camp = {}
	if not calm:
		trade.turn_back()
	for m: Dictionary in [] if calm else mates:
		if m.job == "trade" and not trade.now.is_empty():
			trade.now.was[Court.key(m)] = "follow"
			continue
		m.job = "follow"
		var q := person(m)
		if q and not _aboard(q):
			_free(q)
	# Каждый шалаш разбирают двое-трое, потом догоняют.
	var hands := mates.map(func(m: Dictionary) -> Person: return person(m)).filter(func(q: Person) -> bool: return q != null and not _aboard(q) and q.alarm.is_empty())
	var k := 0
	for n: int in packs:
		var c := Vector3.ZERO
		for id: int in packs[n]:
			c += (G.build.parts[id] as Build.Piece).xf.origin / (packs[n] as Array).size()
		c.y = G.world.top(c.x, c.z)
		var size := maxi(1, ceili(float(hands.size()) / packs.size()))
		G.folk.tents.down(packs[n], c, hands.slice(k * size, (k + 1) * size))
		k += 1
	Trapper.gather(self)
	return ""


# --- заготовки


## Приготовить n штук и сложить здесь. Крупное (киль, шпангоут, мачта, рея, секция стапеля) - из стольких брёвен.
func prepare(what: Dictionary, at: Vector3) -> void:
	goal = what
	goal.got = 0
	depot = at
	var told := []
	for m: Dictionary in mates if only.is_empty() else only:
		if m.role != "helm" or vessel == null or ashore:
			m.job = "make"
			told.append(m)
			var q := person(m)
			if q and not _aboard(q):
				_free(q)
	agenda.told("make", told, not only.is_empty())


func goal_note() -> String:
	if goal.is_empty():
		return ""
	var id: String = goal.id
	var n := int(goal.n)
	if BIG.has(id):
		return Lang.t("%s из %d %s: %d из %d") % [BIG[id], int(goal.k), G.plural(int(goal.k), Lang.t("бревна"), Lang.t("брёвен"), Lang.t("брёвен")), int(goal.got), n]
	return Lang.t("%s: %d из %d") % [Lang.t("Еда") if id == "food" else Items.title(id), mini(_have(id), n), n]


static var BIG: Dictionary = Lang.deep({"keel": "Киль", "rib": "Шпангоут", "mast": "Мачта", "yard": "Рея", "slipway": "Секция стапеля"})


func _have(id: String) -> int:
	return _food() if id == "food" else count(id)


## Длина бревна под такую крупную деталь.
static func big_len(id: String, k: int) -> float:
	return clampf(Yard.keel_len(k) if id == "keel" else Yard.mast_len(k) if id == "mast" else 2.6 + k * 1.4 if id == "yard" else 2.4, 1.6, 14.0)


func _make(q: Person) -> Array:
	if goal.is_empty():
		return []
	var id: String = goal.id
	if BIG.has(id):
		if int(goal.got) >= int(goal.n):
			return _made()
		if int(goal.got) + int(goal.get("busy", 0)) >= int(goal.n):
			return []
		if not spend({"log": int(goal.k)}):
			return _logs(q)
		goal.busy = int(goal.get("busy", 0)) + 1
		var g := goal
		goal.seq = int(goal.get("seq", int(goal.got))) + 1  # каждому своё бревно
		var a := int(goal.seq)
		var p := depot + Vector3(2.4 + 0.5 * (a % 6), 0.6, 2.0 + 1.2 * (a / 6))
		p.y = G.world.top(p.x, p.z)
		var key := "goal %d %d" % [get_instance_id(), a]
		var hit := [0]
		return [{"go": p + Vector3(0, 0, 0.9), "r": 1.2, "do": "cut", "t": 30.0, "face": p, "carry": "", "due": {"log": int(goal.k)}, "each": func() -> bool:
			hit[0] += 1
			Rising.at(key, Transform3D(Basis(Vector3.UP, 0.3), p), "log", Vector3(Squad.big_len(id, int(g.k)), 0.34, 0.34), hit[0] / 8.0)
			return hit[0] >= 8, "undo": func() -> void:
			Rising.done(key)
			g.busy = int(g.busy) - 1
			add("log", int(g.k)), "fn": func() -> void:
			Rising.done(key)
			g.busy = int(g.busy) - 1
			if not agenda.wants(g):
				return
			g.got = int(g.got) + 1
			var k := int(g.k)
			var st := {"id": id, "n": 1}
			match id:
				"keel":
					st.l = Yard.keel_len(k)
				"rib":
					st.k = k
				"mast":
					st.l = Yard.mast_len(k)
				"yard":
					st.l = 2.6 + k * 1.4
			G.loose.spawn(st, Transform3D(Basis(Vector3.UP, 0.3), p + Vector3(0, 0.5, 0)), Vector3.ZERO)
			G.snd.at("place_wood", p)}]
	if _have(id) >= int(goal.n):
		return _made()
	return _craft(q, id, true)


func _made() -> Array:
	G.say(Lang.t("%s: готово. %s") % [word(), goal_note()], "ok")
	goal = {}
	for m: Dictionary in mates:
		if m.job == "make":
			m.job = "own" if not camp.is_empty() else "stay"
			m.post = G.arr(depot)
	return []


## Сделать партию вещи, а нет сырья - добыть его.
func _craft(q: Person, id: String, goods := false) -> Array:
	var near := _fetch(q, id)
	if near.is_empty() and not goods:
		near = Stowage.draw(self, q, id, 12 if id in ["log", "plank", "stone", "nails", "brick"] else 4)  # уже есть, только погружено. goods - велено наделать именно этого
	if not near.is_empty():
		return near
	match id:
		"log":
			return _logs(q)
		"stone":
			return _stones(q)
		"food", "fiber":
			return _pick(q, id)
	if DIRT.has(id) and not CRAFT.has(id):
		return _earth(q, id)
	var c := recipe(id)
	if c.is_empty():
		if Time.get_ticks_msec() > _full:
			_full = Time.get_ticks_msec() + 30000
			var miss: Array[String] = []
			for r: Dictionary in Recipes.list:
				if r.out == id and miss.is_empty():
					for e: String in r.need:
						if count(e) < int(r.need[e]) and recipe(e).is_empty():
							miss.append(Lang.low(Items.title(e)))
			G.say(Lang.t("%s: %s делать не из чего%s. Принеси или прикажи добыть") % [word(), Lang.low(Items.title(id)), Lang.t(", нужно: ") + ", ".join(miss) if not miss.is_empty() else ""], "bad")
		return []
	for r: String in c[0]:
		if count(r) < int(c[0][r]):
			return _craft(q, r)
	var saws: bool = (c[0] as Dictionary).has("log")
	var by := _craft_spot(q)
	if saws:
		by = [_by_depot(q), depot]
	var most := 1 if goods else int(BULK.get(id, 1))
	for r: String in c[0]:
		most = mini(most, count(r) / int(c[0][r]))
	return [{"go": by[0], "r": 1.6 if saws else 0.5, "do": "saw" if saws else "build", "t": 5.0 + 2.5 * (most - 1), "face": by[1], "bench": not saws, "carry": "", "fn": func() -> void:
		for i in most:
			if spend(c[0]):
				gain(q, id, int(c[1]))
		if (c[0] as Dictionary).has("log"):
			Fx.burst(depot + Vector3(0, 0.8, 0), Color("e3b878"), 10, 1.0)}]


const BULK: Dictionary = {"rope": 5, "cloth": 3, "plank": 3}  # вьют, ткут и пилят, пока есть из чего: сел за работу - за одной верёвкой не садятся
const DIRT: Dictionary = {"dirt": 2, "sand": 3, "clay": 4, "gravel": 5}
## Как делают то, чего нет в списке выше. Остальное берут из общих рецептов.
const MORE: Dictionary = {"charcoal": [{"log": 1}, 3], "ash": [{"log": 1}, 3], "lime": [{"stone": 3, "log": 1}, 2], "flint": [{"stone": 4}, 1], "resin": [{"log": 2}, 1], "glass": [{"sand": 2, "charcoal": 1}, 1]}


## Из чего и сколько выходит за раз: [{сырьё}, штук]. Пусто - сделать нельзя.
func recipe(id: String) -> Array:
	if CRAFT.has(id):
		return CRAFT[id]
	if MORE.has(id):
		return MORE[id]
	if id.begins_with("paint_"):
		for g: Array in Paint.GROUPS:
			for q: Array in g[2]:
				if "paint_" + str(q[0]) == id:
					var raw: String = {Lang.t("Зола и уголь"): "charcoal", Lang.t("Земля, глина и ил"): "clay", Lang.t("Известь"): "lime"}.get(g[0], "fiber")
					return [{raw: 3}, 1]
	for q: Dictionary in Recipes.of(id):
		if (q.need as Dictionary).keys().all(func(e: String) -> bool: return e in ["log", "stone", "fiber"] or CRAFT.has(e) or MORE.has(e) or DIRT.has(e) or count(e) >= int(q.need[e])):
			return [q.need, q.n]
	return []


## Копнуть земли, песка, глины: ищут место рядом, где она выходит наверх.
func _earth(q: Person, id: String) -> Array:
	var m: int = DIRT[id]
	for i in 60:
		var a := G.rng.randf() * TAU
		var d := 6.0 + sqrt(G.rng.randf()) * 70.0
		var p := depot + Vector3(cos(a), 0, sin(a)) * d
		p.y = G.world.top(p.x, p.z)
		if p.y < 0.1:
			continue
		for deep: float in [0.3, 0.9, 1.5]:
			if G.world.material(p - Vector3(0, deep, 0)) != m:
				continue
			return [{"go": p, "r": 1.4, "do": "dig", "t": 6.0, "face": p, "carry": "", "fn": func() -> void:
				var got := {"dirt": 0.0, "stone": 0, "ore": 0}
				Mine._dig(p - Vector3(0, deep * 0.6, 0), 0.6, got)}, _put_step(q, id, 5, "block")]
	return []


# --- хранение


const TARE: Dictionary = {"keg": 45, "bale": 60, "crate": 70}  # сколько вещей в одной


## Что из запаса лежит в такой таре.
func kept(kind: String) -> Dictionary:
	var out := {}
	for id: String in store:
		if count(id) > 0 and Items.has(id) and not id in ["log", "plank", "beam", "bale", "crate", "trunk", "keg"]:
			var b := "crate" if id == "resin" else Cargo.box_for(id)  # смола рядом с едой не стоит
			if b == kind or kind in ["crate", "trunk"] and b in ["crate", "trunk"]:
				out[id] = count(id)
	return out


func _tare(kind: String) -> Array:
	var out := []
	for id in G.build.structure.near(depot, Tare.YARD + 0.8):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("camp_box") and (p.data.st.id == kind or kind == "crate" and p.data.st.id == "trunk"):
			out.append(p)
	return out


## Запаса много, а складывать не во что: сами сколачивают ящик, бочонок или шьют тюк и ставят рядком.
func _storage(q: Person) -> Array:
	if depot == Vector3.INF or _boxing:
		return []
	for kind: String in ["crate", "keg", "bale"]:
		var n := 0
		var all := kept(kind)
		for id: String in all:
			n += int(all[id])
		var have := _tare(kind).size()
		if n < 12 or have >= mini(5, ceili(n / float(TARE[kind]))):
			continue
		var need := {"fiber": 10} if kind == "bale" else {"plank": 5}
		if kind != "bale" and count("plank") < 5 and count("log") <= Feast.SPARE:
			continue  # последние брёвна - огню и вертелу: ящик подождёт, пока принесут ещё
		if not spend(need):
			return _craft(q, "fiber" if kind == "bale" else "plank")
		_boxing = true
		var off := func() -> void:
			_boxing = false
			for e: String in need:
				add(e, int(need[e]))
		var id := "trunk" if kind == "crate" and have % 2 == 1 else kind
		var at := Tare.spot(self, id)
		var by := _craft_spot(q)
		return [{"go": by[0], "r": 0.5, "do": "build", "t": 7.0, "face": by[1], "bench": true, "carry": "", "undo": off, "due": need, "fn": Callable()},
			{"go": at + Vector3(0.9, 0, 0), "r": 1.2, "do": "drop", "t": 1.0, "face": at, "carry": "block", "undo": off, "due": need, "fn": func() -> void:
				_boxing = false
				Tare.stand(self, id, at)
				G.snd.at("place_wood2", at)
				G.say(Lang.t("%s: сделали %s под запас") % [word(), Lang.low(Items.title(id))])}]
	return []


var _boxing := false


## Тара из лагеря под взглядом игрока: что в ней и чьё.
static func box_options(a: Acts, p: Build.Piece) -> void:
	var s: Squad = null
	for c: Squad in [G.folk.squad] + G.folk.fleet.crews() + G.folk.gang.list.map(func(b: Gang.Band) -> Squad: return b.squad):
		if c.sea == (int(p.data.camp_box) == 2) and (c.depot != Vector3.INF and c.depot.distance_to(p.xf.origin) < Tare.YARD + 1.0 or not c.camp.is_empty() and G.flat((c.camp.at as Vector3) - p.xf.origin).length() < 24.0 or c.post.on() and G.flat((c.post.camp.at as Vector3) - p.xf.origin).length() < 24.0):
			s = c  # склад могли на время унести к стройке, а лагерь стоит и тара его
	a.label = Items.title(p.data.st.id)
	if s == null:
		a.label += Lang.t("\nПусто, лагерь ушёл")
		a.list.append(Acts.act(Lang.t("Забрать"), "@hand", "take", 0.6, func() -> void:
			G.build.lifting = true
			G.build.remove(p.id)
			G.build.lifting = false
			G.player.bag.gain({"id": p.data.st.id, "n": 1}, p.xf.origin)))
		return
	var kind: String = p.data.st.id
	var all := s.kept(kind)
	var names: Array[String] = []
	for id: String in all:
		names.append("%s %d" % [Lang.low(Items.title(id)), int(all[id])])
	a.label += "\n" + (", ".join(names) if not names.is_empty() else Lang.t("пусто"))
	Cargo.keep_acts(a, Keep.Pool.new(s, kind, p.xf.origin), kind, func() -> bool:
		# Уносят тару вместе с её долей запаса.
		var load := {"id": kind, "n": 1, "load": []}
		if Ration.foreign(s):
			load.theirs = 1  # чужая тара своей не станет
		else:
			load.common = 2  # перенёс в другое место или в шлюпку - она всё равно отрядная
		var share := maxi(1, s._tare(kind).size())
		var gone := {}
		for id: String in all:
			var n := ceili(int(all[id]) / float(share))
			gone[id] = n - Cargo.pack(load, {"id": id, "n": n})
		if not Haul.take(a, load, p.xf.origin):
			return false
		for id: String in gone:
			s.add(id, -int(gone[id]))
			G.folk.culprit.took(s, id, int(gone[id]))
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false
		return true)



# --- стапель


## Стапель под судно с килем такой длины: первая секция перед игроком, дальше вниз до воды.
const SHORE := 150.0  # дальше этого берег под судно не ищут


func lay_slip(l: float) -> String:
	var at := spot(4.0)
	var draw := float(yard.o.get("draw", 0.0)) if absf(float(yard.o.get("l", 0.0)) - l) < 0.6 else 0.0
	var g := Fittings.slip_for(l)
	var step := float((Fittings.SLIPS[g].size as Vector3).x)
	var to := Slip.seek(at, l, SHORE if l <= Vehicle.BOAT * 1.6 else 1400.0, draw)
	if to.bad != "":
		return to.bad
	var best: Vector3 = to.dir
	var far := float(to.edge)
	while far > 0.5 and Slip._deep((to.c as Vector3) + best * (far - 0.5)) > 0.05:
		far -= 0.5  # до самой кромки: судно стоит целиком на сухом
	# Берег не под ногами: место выбирают у самой воды, туда и идут.
	var here := at
	if at != to.c or far > l * 2.0:
		at = to.c
		var go := maxf(0.0, far - l - 0.8)
		at += best * go
		at.y = G.world.top(at.x, at.z)
		far -= go
		var way := (at - here) * Vector3(1, 0, 1)
		G.say(Lang.t("%s: идём к берегу, %d м %s") % [word(), int(way.length()), Vehicle.side_of(way)], "ok")
	# Судно стоит вдоль полозьев и целиком на берегу: не хватает места до воды - стапель начинают выше.
	if far < l + 0.8:
		var back := l + 0.8 - far
		var bad := _shore(at, -best, back)
		if bad != "":
			return bad
		at -= best * back
		at.y = G.world.top(at.x, at.z)
		far += back
	for f: Fire in G.fires.list:
		if f.host == null and not f.boxed() and Geometry2D.get_closest_point_to_segment(Vector2(f.global_position.x, f.global_position.z), Vector2(at.x, at.z), Vector2((at + best * far).x, (at + best * far).z)).distance_to(Vector2(f.global_position.x, f.global_position.z)) < 3.0:
			return Lang.t("Здесь горит костёр, судно займётся: потуши его или отойди в сторону")
	# Полозья идут по дну до глубины, где судно всплывёт само.
	var end := far
	while end < far + 60.0 + l:
		var p := at + best * end
		var w := G.world.water_level(p.x, p.z)
		if w > -900.0 and w - G.world.top(p.x, p.z) > Fittings.deep_for(l):
			break
		end += 1.5
	site = {"slip": {"at": at, "dir": best, "n": ceili(l * 0.45 / step) + ceili(end / step), "done": 0, "last": -1, "g": g}}
	lodge(at + best * l * 0.4, _ground(at + best * l * 0.4 + Vector3(-best.z, 0, best.x) * _beside(l)), l)
	return ""


func _slip(q: Person) -> Array:
	if not site.has("slip"):
		return []
	var s: Dictionary = site.slip
	if int(s.done) >= int(s.n):
		site.erase("slip")
		if site.has("long"):
			var bad := lay_keel(float(site.long))
			if bad == "" and site.has("keel"):
				return []
			site = {}
			G.say("%s: %s" % [word(), bad], "bad")
			_advance("keel", _after())
			return []
		G.say(Lang.t("%s: стапель готов, клади на него киль") % word(), "ok")
		_advance("slip", _after())
		return []
	var g := int(s.get("g", 0))
	var logs := int(Fittings.SLIPS[g].logs)
	var sz: Vector3 = Fittings.SLIPS[g].size
	if s.get("busy", false):
		return _logs(q) if count("log") < logs * 3 else []
	if not spend({"log": logs}):
		return _logs(q)
	s.busy = true
	var d: Vector3 = s.dir
	var last: Build.Piece = G.build.parts.get(int(s.last))
	if last == null:
		last = Slip.tail(s.at, d, g)  # после загрузки номера прежней секции нет: её находят на месте
	var hit: Vector3 = s.at if last == null else last.xf.origin + d * (sz.x * 0.9)
	hit.y = G.world.top(hit.x, hit.z)
	var side := Vector3(-d.z, 0, d.x)
	return [{"go": hit + side * (sz.z * 0.5 + 0.65), "r": 1.9, "do": "build", "t": 5.0 + g * 3.0, "face": hit, "carry": "log", "due": {"log": logs}, "undo": func() -> void:
		s.busy = false
		add("log", logs), "fn": func() -> void:
		s.busy = false
		if not is_same(site.get("slip"), s):
			add("log", logs)
			return  # пока нёс, стапель уже закончили
		# Место - то, что свободно сейчас: вдали секции кладут по часам, и его могли уже занять.
		var end := Slip.tail(s.at, d, g)
		if end:
			last = end
			hit = last.xf.origin + d * (sz.x * 0.9)
			hit.y = G.world.top(hit.x, hit.z)
		var r := Fittings.plan_slip({"position": hit, "normal": Vector3.UP, "dir": d}, last, atan2(d.x, d.z), g)
		if r.get("bad", "") != "" or not r.has("data"):
			add("log", logs)
			s.done = int(s.n)
			s.bad = str(r.get("bad", ""))
			return
		s.last = G.build.add("slipway", r.xf, r.size, r.data, true)
		s.done = int(s.done) + 1
		G.snd.at("place_wood2", hit, -3.0)}]


# --- шлюпки


## Идти за игроком по воде. Шлюпок на всех нет - сперва разобьют лагерь и построят.
func by_boat() -> String:
	var need := ceili(mates.size() / 4.0)
	_gather_rafts(need)
	if crafts() < need:
		if camp.is_empty():
			var bad := make_camp(spot(5.0))
			if bad != "":
				return bad
		wants_boats = true
		for m: Dictionary in mates:
			m.job = "boats"
		return Lang.t("Плыть не на чем: нужно плотов или шлюпок %d, есть %d. Разбиваем лагерь и вяжем плоты") % [need, crafts()]
	if not camp.is_empty():
		return Lang.t("Сначала снимите лагерь")
	var w := bank_of(G.player.global_position, 60.0)
	if w == Vector3.INF:
		return Lang.t("Воды рядом нет: веди нас к реке или морю")
	_claim(need)
	wants_boats = false
	afloat = true
	for m: Dictionary in mates:
		m.job = "follow"
		var q := person(m)
		if q:
			_free(q)
	if count("boat") < need:
		return Lang.t("Идём за тобой по воде, плотов: %d") % (need - count("boat"))
	return Lang.t("Идём за тобой на шлюпках: %d") % need


## На чём отряд может плыть: свои шлюпки и связанные плоты.
func crafts() -> int:
	return count("boat") + count("raft") + _beached().size()


## Свои пустые шлюпки и плоты у берега рядом: построенные стоят в воде, а не в запасе.
func _beached() -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	var c := depot if depot != Vector3.INF else G.player.global_position
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and v.folk == "" and not v.lost and not v.sunk and not v.driven and v.stowed == null and v != vessel and v != G.player.deck and not Rowers._taken(self, v) and v._len < 6.6 and v._afloat and not v.hauling and v.rig.spars.is_empty() and not v.laden() and minf(v.global_position.distance_to(c), v.global_position.distance_to(G.player.global_position)) < 45.0:
			out.append(v)
	return out


var _claimed: Array[Vector3] = []  # где стояли шлюпки, в которые садится отряд


## Садятся в то, что стоит у берега.
func _claim(need: int) -> void:
	for v in _beached():
		if count("boat") + count("raft") >= need:
			return
		var raft := v.is_raft()
		add("raft" if raft else "boat", 1)
		if raft:
			_claimed.push_back(v.global_position)
		else:
			_claimed.push_front(v.global_position)
		v.lost = true
		v.queue_free()


## Недостающее берут из брошенных у берега связок, а нет их - вяжут на глазах, см. _boats.
func _gather_rafts(need: int) -> void:
	for c: Node in G.loose.get_children():
		var b := c as LooseItem
		if crafts() < need and b and b.st.id == "lograft" and not b.towed and not b.is_queued_for_deletion() and b.global_position.distance_to(G.player.global_position) < 45.0:
			b.queue_free()
			add("raft", 1)


func _boats(q: Person) -> Array:
	if not skiff.is_empty():
		return BoatOrder.work(self, q)
	if not plot.is_empty():
		return RaftOrder.work(self, q)
	if not wants_boats and not is_instance_valid(tug):
		_advance("boats", _after())
		return []
	var need := ceili(mates.size() / 4.0)
	if G.game.vehicles.get_children().any(func(n: Node) -> bool: return n is Vehicle and (n as Vehicle).hauling and (n as Vehicle).folk == ""):
		return []  # одну ещё толкают в воду
	if crafts() >= need:
		wants_boats = false
		G.say(Lang.t("%s: плоты готовы, %d. Снимай лагерь и веди") % [word(), crafts()], "ok")
		_advance("boats", "own")
		return []
	if count("plank") < 24 or count("rope") < 2:
		# Плот проще шлюпки: пять брёвен и верёвка.
		if count("rope") < 1:
			return _craft(q, "rope")
		var r := Rafting.recipe(count)
		if r.is_empty():
			return _craft(q, "log")
		if RaftOrder.lay(self, false) != "":
			return []
		return RaftOrder.work(self, q)
	if count("log") < 2:
		return _craft(q, "log")
	if BoatOrder.lay(self, G.player.global_position) != "":
		return []
	return BoatOrder.work(self, q)


## Шлюпка целиком одной сеткой: на ней только сидят и гребут. Дальше она сама рисуется попроще.
static func boat_mesh() -> ArrayMesh:
	return G.once("boat/whole", Baked.mesh.bind("boat/whole", func() -> ArrayMesh: return Shaped.stepped(_boat(false))))


const BOAT := 13.0  # дальше шлюпка рисуется простой сеткой


## Шлюпка узлом: вблизи подробная, поодаль простая, тень всегда от простой.
static func boat_node() -> Node3D:
	var out := Node3D.new()
	for i in 3:
		var m := MeshInstance3D.new()
		m.mesh = boat_mesh() if i == 0 else boat_far()
		m.material_override = G.mat("solid")
		Shade.cast(m, i == 2, i == 2)
		if i == 0:
			Shaped.ranged(m, 0.0, BOAT)
		elif i == 1:
			Shaped.ranged(m, BOAT, 0.0)
		out.add_child(m)
	out.add_child(Rowing.Shell.new(Rowing.base(), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), "dinghy"))
	return out


## Она же для взгляда издали: без шпангоутов и фасок.
static func boat_far() -> ArrayMesh:
	return G.once("boat/far", Baked.mesh.bind("boat/far", func() -> ArrayMesh: return Shaped.to_mesh(_boat(true))))


static func _boat(far: bool) -> Shaped.Soup:
	var all := Shaped.Soup.new()
	var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	for p: Build.Piece in Rowing.base():
		if not Shaped.of(p.data) or p.data.form == "oars" or far and p.data.form in ["rib", "ballast", "bag", "lock", "grate"]:
			continue
		var s := Shaped.soup(p.item, p.size, p.data, true, far)
		var t := turn * p.xf
		all.v.append_array(t * s.v)
		all.n.append_array(Transform3D(t.basis, Vector3.ZERO) * s.n)
		all.c.append_array(s.c)
		all.uv.append_array(s.uv)
		all.uv2.append_array(s.uv2)
	return all


var _heading := Vector3.FORWARD
var _fleet: Array = []  # [узел, скорость]


## Шлюпки идут следом за игроком по воде вереницей, у берега группа высаживается.
func _flotilla() -> void:
	var n := ceili(mates.size() / 4.0)
	while _fleet.size() < n:
		var b: Node3D
		if _fleet.size() < count("boat"):
			b = boat_node()
		else:
			b = Rafting.craft(Rafting.bundle())
			b.set_meta("raft", true)
		G.folk.add_child(b)
		# Не под ногами у игрока: в воде позади него, а негде - у ближнего берега.
		var back := G.player.global_position + Basis(Vector3.UP, G.player.yaw) * Vector3((_fleet.size() % 2) * 5.0 - 2.5, 0, 6.5 + _fleet.size() * 3.0)
		var l := G.world.water_level(back.x, back.z)
		if not _claimed.is_empty():
			b.global_position = _claimed.pop_front()
		elif l > -900.0 and l - G.world.height(back.x, back.z) > 0.6:
			b.global_position = Vector3(back.x, l - 0.15, back.z)
		else:
			b.global_position = bank_of(G.player.global_position, 60.0) + Vector3(0, -0.15, _fleet.size() * 3.0)
		_fleet.append(b)
	var p := G.player
	var wet := G.world.water_level(p.global_position.x, p.global_position.z) > -900.0 or p.deck != null or p.vehicle != null
	if not wet and bank_of(p.global_position, 14.0) == Vector3.INF:
		land_boats()


## Высадка: люди сходят на берег рядом с игроком, шлюпки забирают с собой.
func land_boats() -> void:
	afloat = false
	var left := 0
	for b: Node3D in _fleet:
		if b.has_meta("raft"):
			# Плот не потащишь: бросают у берега.
			Rafting.leave(Rafting.bundle(), b.global_transform)
			add("raft", -1)
			left += 1
		b.queue_free()
	_fleet.clear()
	for m: Dictionary in mates:
		m.job = "follow"
		var q := person(m)
		if q:
			q.collision_layer = G.LAYER_BODY
			_warp(q)
	G.say((Lang.t("%s: высадились, плоты бросили у берега. Что прикажешь?") if left > 0 else Lang.t("%s: высадились. Что прикажешь?")) % word(), "ok")


## Место человека в шлюпке и сама шлюпка: её двигает тот, кто на носу.
func seat(m: Dictionary, dt: float) -> Array:
	var i := mates.find(m)
	var k := i / 4
	if k >= _fleet.size():
		return []
	var b: Node3D = _fleet[k]
	if i % 4 == 0:
		var p := G.player.global_position
		var to: Vector3 = p if k == 0 else (_fleet[k - 1] as Node3D).global_position
		var near := 6.0
		if wedge:
			# Клином: уступами от игрока на оба борта.
			var fw := G.player.velocity if G.player.deck == null and G.player.vehicle == null else (G.player.vehicle if G.player.vehicle else G.player.deck).linear_velocity
			fw *= Vector3(1, 0, 1)
			if fw.length() > 0.6:
				_heading = _heading.lerp(fw.normalized(), 1.0 - exp(-dt * 0.8)).normalized()
			to = p - _heading * (k / 2 + 1) * 5.5 + _heading.cross(Vector3.UP) * (1.0 if k % 2 == 0 else -1.0) * (k / 2 + 1) * 4.6
			near = 0.8
		var d := (to - b.global_position) * Vector3(1, 0, 1)
		var far := d.length()
		var v := d.normalized() * clampf((far - near) * 0.8, 0.0, 7.5)
		# Борт о борт не трутся.
		for o: Node3D in _fleet:
			var gap := (b.global_position - o.global_position) * Vector3(1, 0, 1)
			if o != b and gap.length() < 4.2:
				v += (gap.normalized() if gap.length() > 0.05 else Vector3.RIGHT) * (4.2 - gap.length()) * 1.2
		var at := b.global_position + v * dt
		var l := G.water.level(at)
		if l > -900.0 and l - G.world.height(at.x, at.z) > 0.35:
			b.global_position = Vector3(at.x, l - 0.12, at.z)
			if v.length() > 0.3:
				b.global_rotation.y = lerp_angle(b.global_rotation.y, atan2(-v.x, -v.z), 1.0 - exp(-dt * 2.0))
		elif far > 90.0:
			var w := bank_of(p, 60.0)
			if w != Vector3.INF:
				b.global_position = w
	var o := Vector3((-0.36 if i % 2 else 0.36), 0.30, [0.0, 0.0, 0.95, 0.95][i % 4])
	return [b.global_transform * o, b.global_rotation.y + PI]  # все лицом к корме: иначе ноги задних упрутся в гребцов


## Ближайшая вода, где пройдёт шлюпка.
static func bank_of(c: Vector3, far: float) -> Vector3:
	var r := 0.0
	while r < far:
		for i in 16:
			var p := c + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * r
			var l := G.world.water_level(p.x, p.z)
			if l > -900.0 and l - G.world.height(p.x, p.z) > 0.6:
				return Vector3(p.x, l, p.z)
			if r == 0.0:
				break
		r += 2.5
	return Vector3.INF


# --- судовая команда


func set_role(m: Dictionary, role: String, v: Vehicle) -> void:
	m.role = role
	if v:
		vessel = v
		_vessel_at = v.global_position
	var q := person(m)
	if q == null:
		return
	_free(q)
	var b := q.brain as Mate
	b.post = {}
	if v and not ashore:
		b.shore = false
		b.ship = v
	q.collision_layer = G.LAYER_BODY
	if role == "helm" and v:
		course = v.global_rotation.y
		go = false


## Почему этот приказ судну сейчас никто не выполнит. Пусто - есть кому.
func deaf(what: String) -> String:
	_find_vessel()
	if vessel == null:
		return Lang.t("Судна рядом нет")
	if mates.is_empty():
		return Lang.t("Приказывать некому: набери команду в деревнях")
	if not court.mutiny.riot.is_empty():
		return court.mutiny.balk(what)
	if breaker.on():
		return Lang.t("Не до того: уходим с судна")
	return ""


## Почему судну сейчас не тронуться. Пусто - можно.
func unready() -> String:
	if ashore:
		return Lang.t("Сначала все на борт")
	if not mates.any(func(m: Dictionary) -> bool: return m.role == "helm") and G.player.vehicle != vessel:
		return Lang.t("Нужен рулевой: поставь человека к штурвалу или встань сам")
	if stock.recall():
		return Lang.t("Погоди, люди на берегу с вёдрами. Уже бегут назад")
	return ""


## Приказ судну целиком. Возвращает ответ команды.
func command(what: String) -> String:
	var no := deaf(what)
	if no != "":
		return no
	G.folk.elder.voyage.ordered(self, what)
	if what in ["go", "slow", "load", "long"] or what == "moor" and vessel.moored:
		var wait := G.folk.parcel.warn(vessel)
		if wait == "" and what != "load":
			wait = G.folk.refit.warn(vessel)
		if wait != "":
			return wait
	match what:
		"go", "slow":
			no = unready()
			if no != "":
				return no
			if not go:
				course = vessel.global_rotation.y
			go = true
			canvas = 1.0 if what == "go" else 0.4
			if vessel.moored:
				Weigh.order(vessel, true)
			var few := Complement.short(self)
			if few != "":
				return few
			return Lang.t("Есть полный вперёд! Ставим все паруса") if what == "go" else Lang.t("Есть малый вперёд! Несём половину парусов")
		"stop":
			go = false
			return Lang.t("Ложимся в дрейф, паруса убираем")
		"hold":
			course = vessel.global_rotation.y
			return Lang.t("Есть держать курс! Идём прямо, пока не прикажешь иначе")
		"course":
			course = G.player.yaw
			return Lang.t("Новый курс принят: идём туда, куда ты смотришь")
		"left", "right":
			course += deg_to_rad(30.0) * (1.0 if what == "left" else -1.0)
			return Lang.t("Есть лево руля!") if what == "left" else Lang.t("Есть право руля!")
		"all", "guns":
			if alert == what:
				alert = ""
				_posts()
				return Lang.t("Отбой. Все по местам")
			if ashore:
				return Lang.t("Сначала все на борт")
			if _tired > 120.0:
				return Lang.t("Нужен отдых: люди ещё не отдышались")
			alert = what
			_posts()
			G.snd.at("whistle", vessel.global_position, 0.0)
			return Lang.t("Свистать всех наверх! Все к парусам и насосам") if what == "all" else Lang.t("К орудиям! Заряжаем пушки")
		"long":
			if G.folk.seas.long:
				G.folk.seas.slow(Lang.t("Идём обычным ходом"))
				return Lang.t("Дальний ход отменён")
			return G.folk.seas.start()
		"roads":
			return roads()
		"moor":
			go = false
			return Weigh.order(vessel, vessel.moored)
		"ladder":
			return SideLadder.order(vessel, not vessel.trap)
		"boat_down", "boat_up":
			return Falls.order(vessel, what == "boat_up")
		"full", "half", "furl":
			canvas = {"full": 1.0, "half": 0.45, "furl": 0.0}[what]
			return {"full": Lang.t("Ставим все паруса"), "half": Lang.t("Берём рифы, половина парусов"), "furl": Lang.t("Паруса убираем")}[what]
		"rig":
			task = "" if task == what else what
			return Lang.t("Отставить работы") if task == "" else Lang.t("Оснащаем мачты. Материал берём из трюма")
		"mend":
			if ashore:
				return Lang.t("Сначала все на борт")
			return mend.order()
		"fitout", "strip":
			return G.folk.refit.order(self, vessel, what == "strip")[1]
		"shore":
			return _go_ashore()
		"load":
			if not ashore:
				return Lang.t("Команда и так на борту")
			hold_full = false
			for m: Dictionary in mates:
				if m.get("watch", false):
					continue
				m.job = "load"
				var q := person(m)
				if q:
					_free(q)
			return Lang.t("Готовимся к отплытию: везём запас на шлюпках в трюм") if not boats.is_empty() and offshore() else Lang.t("Готовимся к отплытию: переносим запас на судно")
		"aboard":
			if ashore and not _leave and not boats.is_empty() and offshore():
				var w := 0.0
				for id: String in store:
					if Items.has(id):
						w += Items.weight({"id": id, "n": 1}) * count(id)
				if w > 25.0:
					if not camp.is_empty():
						strike_camp()
					goal = {}
					hold_full = false
					_leave = true
					for m: Dictionary in mates:
						if not m.get("watch", false):
							m.job = "load"
							var q := person(m)
							if q:
								_free(q)
					return Lang.t("Сворачиваемся: сначала вывезем запас на шлюпках, потом все на борт. Прикажешь ещё раз - бросаем и уходим")
			_leave = false
			return _go_aboard(true)
		"dock":
			if not ashore:
				return Lang.t("Сначала сойдите на берег и поставьте стапель")
			var bad := _slip_for().get("bad", "") as String
			if bad != "":
				return bad
			if heads() < ceili(vessel.hands() * 0.5):
				return Lang.t("Рук мало: такое судно вытянут человек %d") % ceili(vessel.hands() * 0.5)
			_go_aboard(false)
			_then = "dock"
			return Lang.t("Возвращаемся на судно на шлюпках и ведём его к стапелю. Тебя ждём на берегу")
	return ""


## «Встать на рейд»: к ближнему берегу или порту на свою глубину, там якорь. Место ищут от берега к морю.
func roads(v: Dictionary = {}) -> String:
	var p := vessel.global_position
	var from := Vector3(v.shore[0], 0, v.shore[1]) if v.has("shore") else Exodus.shore_near(p, 700.0)
	if from == Vector3.INF:
		return Lang.t("Берега не видно")
	var need := vessel.draft() + 0.8
	var best := Vector3.INF
	var bd := INF
	for i in 24:
		var d := Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0))
		for k in range(3, 26):
			var q := from + d * k * 8.0
			if Seaway.depth(q) < need or Seaway.depth(q + d * vessel._len * 0.6) < need or Seaway.depth(q - d * vessel._len * 0.6) < need or Seaway.depth(q + d.cross(Vector3.UP) * vessel._len * 0.6) < need or Seaway.depth(q - d.cross(Vector3.UP) * vessel._len * 0.6) < need:
				continue
			var c := k * 8.0 + q.distance_to(p) * 0.25
			if c < bd:
				bd = c
				best = q
			break
	if best == Vector3.INF:
		return Lang.t("Здесь мелко: рейда под такую осадку нет")
	if G.flat(best - p).length() < vessel._len * 0.8:
		go = false
		vessel.moored = true
		vessel.set_meta("swing", true)
		return Lang.t("Стоим на рейде, якорь отдан")
	best.y = p.y
	G.folk.elder.voyage.sail_to(self, best, Lang.t("на рейд"))
	vessel.set_meta("swing", true)
	return Lang.t("Идём на рейд, там отдадим якорь")


## Где сейчас этот человек.
func depot_at(m: Dictionary) -> Vector3:
	return G.vec(m.at)


## Построить базовую шлюпку: на берегу она встанет у воды, на судне ляжет в запас и сойдёт на воду, когда понадобится.
func build_boat() -> String:
	var v := vessel if sea and is_instance_valid(vessel) and not ashore else null
	var have := func(id: String) -> int: return Hold.count(v, id) + (count(id) if depot != Vector3.INF and depot.distance_to(v.global_position) < 60.0 else 0)
	if v:
		for q: Array in [["plank", 24], ["rope", 2]]:
			if int(have.call(q[0])) < int(q[1]):
				return Lang.t("Нужно ещё: %s, %d") % [Lang.low(Items.title(q[0])), int(q[1]) - int(have.call(q[0]))]
		for q: Array in [["plank", 24], ["rope", 2]]:
			var k := mini(int(q[1]), Hold.count(v, q[0]))
			Hold.take(v, q[0], k)
			store[q[0]] = count(q[0]) - (int(q[1]) - k)
		add("boat", 1)
		return Lang.t("Сколотили шлюпку, лежит на рострах: спустим, когда пойдём на берег")
	if not skiff.is_empty():
		return Lang.t("Шлюпку уже строим")
	wants_boats = false
	var bad := BoatOrder.lay(self, G.player.global_position)
	return bad if bad != "" else Lang.t("Шлюпку закладываем у берега: киль, шпангоуты, обшивка, потом столкнём в воду")


## Настоящие шлюпки, которые судно везёт с собой: на палубе или на шлюпбалках.
func _stowed() -> Array:
	var out := []  # без вида: к лодкам добавят и шлюпки-детали
	out.assign(G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and not (n as Vehicle).lost and (n as Vehicle).stowed == vessel and (n as Vehicle)._len < 10.6))
	if out.is_empty() and is_instance_valid(vessel):
		for p: Build.Piece in Boats.on(vessel).slice(0, 1):
			out.append(Boats.unship(vessel, p))  # первую берут с балок, остальные ждут на своих местах
	return out


## Шлюпка для дела: с палубы, из запаса или сколоченная из досок. [настоящая или пусто]; нет - пустой список.
func boat_for(men: int) -> Array:
	var real := _stowed()
	real.append_array(Boats.on(vessel))
	var out := []
	var left := men
	for i in 8:
		if left <= 0:
			break
		if i < real.size():
			left -= Lighter.room(real[i])
			out.append(real[i])
			continue
		if count("boat") <= i - real.size():
			# Новую шлюпку без подъёмника на борт не поднять: тогда вяжут плот и после бросают.
			if hoists() and Hold.count(vessel, "plank") >= 24 and Hold.count(vessel, "rope") >= 2:
				Hold.take(vessel, "plank", 24)
				Hold.take(vessel, "rope", 2)
				add("boat", 1)
			else:
				var need := Rafting.recipe(func(id: String) -> int: return Hold.count(vessel, id) + (count(id) if not ashore else 0))
				if need.is_empty():
					break
				for id: String in need:
					var k := mini(int(need[id]), Hold.count(vessel, id))
					Hold.take(vessel, id, k)
					if int(need[id]) > k:
						add(id, k - int(need[id]))
				out.append(Rafting.bundle(need.keys()[0]))
				left -= Lighter.SEATS
				continue
		left -= Lighter.room(null)
		out.append(null)
	return out


## Есть ли на судне чем поднять шлюпку из воды.
func hoists() -> bool:
	return vessel.parts.any(func(p: Build.Piece) -> bool: return p.data.get("kind", "") == "davit")


## Сойти на берег: шлюпки спускают с борта. Не хватает - сколачивают из досок, что в трюме.
var aim := false  # высаживаться туда, куда смотрит игрок


## Пологий берег по взгляду игрока, не дальше двухсот метров от судна.
func aimed_bank() -> Vector3:
	var d := (G.player.look() * Vector3(1, 0, 1)).normalized()
	var p := G.player.global_position
	var wet := false
	for i in range(3, 110):
		var q := p + d * i * 2.0
		if G.world.water_level(q.x, q.z) > -900.0:
			wet = true
			continue
		if not wet:
			continue
		q += d * 3.0
		q.y = G.world.top(q.x, q.z)
		var l := G.world.water_level(q.x - d.x * 5.0, q.z - d.z * 5.0)
		if l > -900.0 and q.y - l < 2.2 and G.flat(q - vessel.global_position).length() < 200.0 and Exodus.land(q.x, q.z):
			return q
		return Vector3.INF
	return Vector3.INF


var landing := 24  # скольких пускают на берег
var pick := ""  # кого в первую очередь: guns, sail или всех подряд
var beached := 0  # сколько шлюпок лежало на песке, когда записывали


func _go_ashore() -> String:
	if ashore:
		return Lang.t("Команда уже на берегу")
	if not boats.is_empty():
		return Lang.t("Шлюпки ещё в пути")
	if vessel.linear_velocity.length() > 1.5 or go:
		return Lang.t("Сначала останови судно")
	var at := aimed_bank() if aim else bank()
	if at == Vector3.INF:
		return Lang.t("Там не высадиться: нужен пологий берег напротив") if aim else Lang.t("Берег далеко: подойди ближе полусотни метров")
	# Караул: каждый четвёртый стережёт судно. Первыми остаются рулевой, стрелки и артиллеристы.
	var men := mates.duplicate()
	var rank := {"helm": 0, "guard": 1, "gun": 2, "look": 3}
	men.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(rank.get(a.role, 9)) > int(rank.get(b.role, 9)))
	if pick != "":
		var first := {"guns": ["gun", "guard"], "sail": ["sail", "look"]}[pick] as Array
		men = men.filter(func(m: Dictionary) -> bool: return m.role in first) + men.filter(func(m: Dictionary) -> bool: return not m.role in first)
	# Караул: каждый четвёртый, а где на борту остаются рядовые, сойти могут и все старшие, кроме рулевого.
	var stay := 0 if men.size() < 3 else 1 if passage.aboard().size() >= int(Complement.of(vessel).low) else maxi(1, roundi(men.size() * 0.25))
	stay = maxi(stay, men.size() - mini(landing, Complement.BAND))
	# Кто под стражей, того конвой привезёт следом: до тех пор он на судне, и с ним двое. См. Convoy.
	var bad := men.filter(func(m: Dictionary) -> bool: return m.has("held"))
	if not bad.is_empty():
		men = men.filter(func(m: Dictionary) -> bool: return not m.has("held")) + bad
		stay = mini(men.size() - 1, maxi(stay, bad.size() + 2))
	for m: Dictionary in men:
		m.watch = false
	var going := men.size() - stay
	var close := at.distance_to(vessel.global_position) < vessel._wide * 0.5 + 6.0
	if not close and Passage.storm():
		_then = "shore"
		return Lang.t("Шторм: шлюпки не спустить. Стихнет - пойдём на берег")
	if close:
		return _by_gang(at, men, going)
	var made := count("boat")
	var real := boat_for(going)
	made = count("boat") - made
	var have := real.size()
	if have == 0:
		return Lang.t("Шлюпок на борту нет, и плот связать не из чего: нужны 5 брёвен или 12 досок и верёвка в трюме")
	vessel.moored = true
	ashore = true
	settle(at)
	alert = ""
	hold_full = false
	_leave = false
	var i := 0
	for k in have:
		var who := []
		while who.size() < Lighter.room(real[k] if k < real.size() else null) and i < going:
			var m: Dictionary = men[i]
			i += 1
			var q := person(m)
			if q == null:
				continue
			m.job = "follow"
			_free(q)
			var b := q.brain as Mate
			b.shore = true
			b.ship = null
			b.post = {}
			who.append(m)
		if who.is_empty():
			break
		var l := Lighter.launch(self, who, at, k, real[k] if k < real.size() else null)
		boats.append(l)
		if k == 0 and G.player.deck == vessel:
			l._take_me()
	for k in range(i, men.size()):
		men[k].watch = true
	var left := men.size() - i + passage.aboard().size()
	var rafts := boats.filter(func(l: Lighter) -> bool: return not l.raft.is_empty()).size()
	if rafts > 0:
		return Lang.t("Вяжем плоты: %d, потом бросим их на воде. На судне %s") % [rafts, Lang.t("никого") if left <= 0 else Lang.t("караул, %d чел.") % left]
	return Lang.t("Спускаем шлюпки: %d%s. На судне %s") % [boats.size(), Lang.t(", из них сколотили: %d") % made if made > 0 else "", Lang.t("никого") if left <= 0 else Lang.t("караул, %d чел.") % left]


## У причала сходят по доске, один за другим.
func _by_gang(at: Vector3, men: Array, going: int) -> String:
	vessel.moored = true
	ashore = true
	settle(at)
	alert = ""
	hold_full = false
	_leave = false
	var side := (at - vessel.global_position).cross(Vector3.UP).normalized()
	for i in men.size():
		var m: Dictionary = men[i]
		m.watch = i >= going
		var q := person(m)
		if m.watch or q == null:
			continue
		m.job = "follow"
		_free(q)
		var p := at + side * ((i % 5 - 2) * 0.9) + side.cross(Vector3.UP) * (i / 5) * 0.9
		p.y = G.world.top(p.x, p.z) + 0.1
		(q.brain as Mate).gang = {"ship": vessel, "on": false, "p": p}
	return Lang.t("Сходим по сходням: %d. На судне караул, %d чел.") % [going, men.size() - going + passage.aboard().size()]


## Все на борт: к шлюпкам, на вёслах к судну, шлюпки поднять.
func _go_aboard(with_me: bool) -> String:
	if not ashore and mates.all(func(m: Dictionary) -> bool: return person(m) == null or _aboard(person(m))):
		return Lang.t("Все на борту")
	var no := passage.board(with_me)
	if no != "":
		return no
	if not camp.is_empty():
		strike_camp()
	ashore = false
	goal = {}
	for m: Dictionary in mates:
		m.erase("watch")
	var out := mates.filter(func(m: Dictionary) -> bool: return person(m) != null and not _aboard(person(m)))
	for l in boats:
		l.men = []
	# Арестант с конвоем садится в одну шлюпку, остальные - где есть место.
	var first := []
	for m: Dictionary in out:
		if m.has("held"):
			first.append_array(court.convoy.to_boats(m).filter(func(o: Dictionary) -> bool: return o in out and not o in first))
	out = first + out.filter(func(o: Dictionary) -> bool: return not o in first)
	for i in out.size():
		var k := 0
		while k < boats.size() and boats[k].men.size() + boats[k].oar.size() >= boats[k]._seats.size():
			k += 1
		if k >= boats.size():
			passage.late = true  # остальных возьмут следующей ходкой
			break
		boats[k].men.append(out[i])
	for k in boats.size():
		boats[k].trip = false
		boats[k].me = with_me and k == 0
		boats[k].recall()
	for m: Dictionary in out:
		(person(m).brain as Mate).shore = true
	return Lang.t("Все к шлюпкам! Возвращаемся на судно")


## Стапель, на который это судно влезет: {p: нижняя секция} или {bad: почему нет}.
func _slip_for() -> Dictionary:
	var low: Build.Piece = null
	for p: Build.Piece in G.build.parts.values():
		if p.data.get("form", "") == "slipway" and p.xf.origin.distance_to(vessel.global_position) < 220.0 and (low == null or p.xf.origin.y < low.xf.origin.y):
			low = p
	if low == null:
		return {"bad": Lang.t("Стапеля рядом нет: прикажи построить под это судно")}
	var ax := (low.xf.basis.x * Vector3(1, 0, 1)).normalized()
	var a := 0.0
	var b := 0.0
	for p: Build.Piece in G.build.parts.values():
		if p.data.get("form", "") == "slipway" and p.xf.origin.distance_to(low.xf.origin) < 60.0 + vessel._len and absf(p.size.z - low.size.z) < 0.3:
			var o := (p.xf.origin - low.xf.origin) * Vector3(1, 0, 1)
			if absf(o.dot(ax.cross(Vector3.UP))) < 2.5:
				a = minf(a, o.dot(ax) - p.size.x * 0.5)
				b = maxf(b, o.dot(ax) + p.size.x * 0.5)
	if Fittings.slip_of(low.size.z) < Fittings.slip_for(vessel._len * 0.8):
		return {"bad": Lang.t("Стапель узок: он под судно до %d м, а в этом %d") % [int(Fittings.SLIPS[Fittings.slip_of(low.size.z)].l), int(vessel._len)]}
	if b - a < vessel._len * 0.7:
		return {"bad": Lang.t("Стапель короткий, %d м: судну длиной %d м нужен подлиннее") % [int(b - a), int(vessel._len)]}
	return {"p": low}


## Можно ли прямо сейчас предлагать стапель: только с берега и когда он построен.
func can_dock() -> bool:
	return ashore and vessel != null and vessel._afloat and _slip_for().has("p")


## Берег рядом с судном, где можно высадиться.
func bank() -> Vector3:
	var c := vessel.global_position
	var r := vessel._len * 0.3
	while r < (55.0 if vessel._len < 24.0 else 130.0) + vessel._len * 0.5:
		for i in 24:
			var a := i * TAU / 24.0
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			if G.world.water_level(p.x, p.z) < -900.0:
				p += Vector3(cos(a), 0, sin(a)) * 3.0
				p.y = G.world.top(p.x, p.z)
				return p
		r += 2.0
	return Vector3.INF


## Сколько можно увезти, не оставив лагерь без еды и дров. all - сворачиваемся, забираем всё.
func _spare(id: String, all: bool) -> int:
	if not Items.has(id):
		return 0
	if id in RAW:
		return mini(count(id), _for_ship(id))
	return maxi(0, count(id) - (0 if all else 14 if id in EAT else 12 if id == "plank" else 0))


## Сырья на стройку с собой не возят ни в шлюпке, ни на судне: на новом месте нарубят и накопают.
const RAW: Array[String] = ["log", "log_birch", "log_clean", "beam", "stone", "block", "firewood", "brick", "clay", "bamboo", "stick"]


## Сколько его всё же нужно судну: камня - на ядра к пушкам, дров - камбузу. Считают и то, что уже в трюме и в шлюпках на пути к нему.
func _for_ship(id: String) -> int:
	if not id in ["stone", "firewood"] or count(id) <= 0 or not is_instance_valid(vessel):
		return 0
	var n := 0
	if id == "stone":
		n = maxi(Lading.Guns.guns(vessel).size() * 3, int(stock.wants().get(id, 0)))
	elif Galley.of(vessel) != null:
		n = 12
	if n <= 0:
		return 0
	n -= Hold.count(vessel, id)
	for l in boats:
		for q: Array in l.freight:
			n -= int(q[1]) if q[0] == id else 0
	var by: Variant = stowing.get("by")
	if is_instance_valid(by):
		n -= Hold.count(by, id)
	return maxi(0, n)


## Есть ли в лагере то, что с собой не берут.
func haraw_food() -> bool:
	return RAW.any(func(id: String) -> bool: return count(id) > _for_ship(id))


const FAR_CAMP := 90.0  # дальше прежнего склада - уже другой лагерь
var behind: Array = []  # что осталось у прежних складов: [{at, store}]


## Сошли на берег с лодки или судна: здесь новый склад. Брёвна и камень остались там, где их сложили. Вернулись туда - снова в запасе.
func settle(at: Vector3) -> void:
	if depot != Vector3.INF and G.flat(depot - at).length() > FAR_CAMP:
		var load := {}
		for id in RAW:
			if count(id) > 0:
				load[id] = count(id)
				store.erase(id)
		if not load.is_empty():
			behind.append({"at": G.arr(depot), "store": load})
	depot = at
	for o: Dictionary in behind.duplicate():
		if G.flat(G.vec(o.at) - at).length() < FAR_CAMP:
			for id: String in o.store:
				add(id, int(o.store[id]))
			behind.erase(o)


## Сколько всего вещей можно погрузить.
func spare_all() -> int:
	var n := 0
	for id: String in store:
		if not id in ["boat", "raft"]:
			n += _spare(id, true)
	return n


func spare_weight() -> float:
	var w := 0.0
	for id: String in store:
		if Items.has(id):
			w += Items.weight({"id": id, "n": 1}) * _spare(id, false)
	return w


## Судно на рейде: до него только по воде.
func offshore() -> bool:
	if not is_instance_valid(vessel) or depot == Vector3.INF:
		return false
	var w := bank_of(depot, 60.0)
	return w != Vector3.INF and G.flat(vessel.global_position - w).length() > vessel._wide * 0.5 + 6.0


## Погрузка: по охапке из лагеря - в шлюпку, а если судно у самого берега, то прямо в трюм.
func _loading(q: Person, all := true) -> Array:
	var id := ""
	for k: String in store:
		if _spare(k, all) > 0:
			id = k
			break
	var ferry := not boats.is_empty() and offshore()
	if ferry:
		_send(id == "", all)
	if id == "" or hold_full:
		if ferry and boats.any(func(l: Lighter) -> bool: return l.trip or l.laden()):
			return []  # ждут, пока шлюпки обернутся
		if mates.any(func(o: Dictionary) -> bool: return o.job == "load" and person(o) != null and person(o) != q and not person(o)._steps.is_empty()):
			return []  # последняя ноша ещё в руках
		if all:
			G.say(Lang.t("Всё погружено") if not hold_full else Lang.t("Больше не влезает"), "ok")
			_advance("load", "stay")
			if _leave:
				_leave = false
				_go_aboard(true)
		return []
	if all:
		var box := _box_out(q, ferry)
		if not box.is_empty():
			return box
	var n := mini(_spare(id, all), maxi(1, int(38.0 / maxf(0.1, Items.weight({"id": id, "n": 1})))))
	var carry := Burden.hand(id, n)
	if ferry:
		var l: Lighter = null
		for b in boats:
			if b._step == "land" and b.weight() < Lighter.LOAD - 40.0 and (l == null or b.weight() > l.weight()):
				l = b
		if l == null:
			return []
		spend({id: n})
		var load := {id: n}
		var give := func() -> void: add(id, n)
		return [{"go": _by_depot(q), "r": 1.6, "do": "lift", "t": 0.8, "face": depot, "carry": "", "undo": give, "due": load, "fn": Callable()},
			{"go": l.global_position, "r": 3.2, "do": "drop", "t": 0.9, "face": l.global_position, "carry": carry, "undo": give, "due": load, "fn": func() -> void:
				var left := n
				if is_instance_valid(l) and l._step == "land":
					left = l.put(id, n)
				if left > 0:
					add(id, left)
				G.snd.at("place_wood2", q.global_position, -8.0)}]
	spend({id: n})
	var due := {id: n}  # донёс - пусто: вернуть уже нечего
	var back := func() -> void:
		for k: String in due:
			add(k, int(due[k]))
		due.clear()
	var into := func() -> void:
		due.clear()
		_put_hold(id, n)
	return [{"go": _by_depot(q), "r": 1.6, "do": "lift", "t": 0.8, "face": depot, "carry": "", "undo": back, "due": due, "fn": Callable()}] + _to_ship(carry, back, due, into)


var _held := {}  # тара из лагеря, что уже несут
var _stand := {}  # а эту несли, когда мир записали: поставить у склада
var _his := []  # и тару самого игрока: её запись целиком


## Сворачиваются: бочонки и ящики из лагеря уезжают вместе с тем, что в них.
func _box_out(q: Person, ferry: bool) -> Array:
	var l: Lighter = null
	for b in boats if ferry else []:
		if b._step == "land" and b.weight() < Lighter.LOAD - 60.0 and (l == null or b.weight() > l.weight()):
			l = b
	if ferry and l == null or not is_instance_valid(vessel):
		return []
	var free := Tare.standing(self).filter(func(p: Build.Piece) -> bool: return not _held.has(p.id))
	for p: Build.Piece in free:
		var kind: String = p.data.st.id
		if Hold.place(vessel, kind, _held.size() + (l.boxes.size() if l else 0)).is_empty():
			continue
		var load := Tare.fill(self, p, free, Lighter.LOAD - l.weight() if l else 1000.0)
		if load.is_empty():
			continue
		var ship := vessel
		var land := func(up: bool) -> bool:
			if l and (not is_instance_valid(l) or l._step != "land") or l == null and not is_instance_valid(ship):
				return false
			if up and l:
				l.put_box(kind, load)
				return true
			if up:
				return Tare.put(ship, kind, Tare.load_of(load))
			for id: String in load:
				if l:
					add(id, l.put(id, int(load[id])))
				else:
					_put_hold(id, int(load[id]))
			return true
		var c := Tare.tote(self, q, p, load, _held, func() -> void: pass, land)
		if l:
			return [c.step, {"go": l.global_position, "r": 3.2, "do": "drop", "t": 0.9, "face": l.global_position, "carry": kind, "undo": c.back, "due": c.due, "fn": c.into}]
		return [c.step] + _to_ship(kind, c.back, c.due, c.into)
	return []


## От лагеря к судну у самого берега: вброд или на ялике.
func _to_ship(carry: String, back: Callable, due: Dictionary, into: Callable) -> Array:
	var steps := []
	var w := bank_of(depot, 60.0)
	if w != Vector3.INF:
		steps.append({"go": w, "r": 3.4, "do": "drop", "t": 0.4, "carry": carry, "undo": back, "due": due, "fn": Callable()})
		var d := ((vessel.global_position - w) * Vector3(1, 0, 1)).normalized()
		var side := vessel.global_position - d * (vessel._wide * 0.5 + 1.6)
		side.y = w.y
		if side.distance_to(w) > 5.0:
			steps.append(Rafting.ride(w, side, 0))
			steps.append({"go": Vector3.INF, "r": 1.0, "do": "drop", "t": 1.0, "carry": carry, "undo": back, "due": due, "fn": into})
			steps.append(Rafting.ride(side, w, 0))
			return steps
	steps.append({"go": Vector3.INF, "r": 1.0, "do": "drop", "t": 1.0, "carry": carry, "undo": back, "due": due, "fn": into})
	return steps


## Полную шлюпку отправляют на судно. last - носить больше нечего, везут что есть.
func _send(last: bool, all: bool) -> void:
	for l in boats:
		if l._step != "land" or not l.laden() or l.weight() < Lighter.LOAD - 60.0 and not last:
			continue
		# Кто-то ещё несёт сюда охапку - подождать.
		var near := l.men.filter(func(m: Dictionary) -> bool: return person(m) != null and not m.get("watch", false))
		if near.size() < 1:
			continue
		if last and mates.any(func(m: Dictionary) -> bool: return person(m) != null and not person(m)._steps.is_empty() and m.job in (["load"] if all else ["own", "stay"])):
			continue
		l.haul(near.slice(0, 3))


# --- предупреждения


## Запасы на исходе: говорит тот, кто за них отвечает. Дважды - заранее и когда почти пусто.
func _warn() -> void:
	if mates.is_empty():
		_told.clear()
		return
	var v := vessel if sea and is_instance_valid(vessel) else null
	var camp_near := v == null or depot != Vector3.INF and depot.distance_to(v.global_position) < 160.0
	var have := func(id: String) -> int: return (Hold.count(v, id) if v else 0) + (count(id) if camp_near else 0)
	var days := victual.days()
	if v == null:
		for id in EAT:
			days += G.player.bag.count(id) * MEAL / heads()
	# Кто говорит, о чём, сколько есть, когда пора предупредить и когда почти пусто.
	var list := [["cook", Lang.t("еды на день") if days >= 0.75 else Lang.t("еды на один обед") if days > 0.0 else Lang.t("еды нет"), days, 1.6, 0.75]]
	if v:
		for q: Array in [["plank", Lang.t("досок"), 10, 3]]:
			list.append(["carp", "%s %d" % [q[1], have.call(q[0])], have.call(q[0]), q[2], q[3]])
		var guns := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon").size()
		if v.rig.spars.any(func(p: Build.Piece) -> bool: return p.data.has("sail")):
			list.append(["sail", Lang.t("верёвок %d") % have.call("rope"), have.call("rope"), 5, 2])
			list.append(["sail", Lang.t("парусины %d") % have.call("sailcloth"), have.call("sailcloth"), 5, 2])
		if guns > 0:
			list.append(["gun", Lang.t("пороха на %d выстр.") % (int(have.call("gunpowder")) / 2), have.call("gunpowder"), guns * 2, 3])
			list.append(["gun", Lang.t("камня на ядра %d") % have.call("stone"), have.call("stone"), guns, 2])
		if Galley.of(v):
			var fuel := int(Galley.of(v).data.fuel)
			for id: String in Galley.FUEL:
				fuel += int(have.call(id)) * int(Galley.FUEL[id])
			list.append(["cook", Lang.t("дров для камбуза мало"), fuel, 24, 6])
	elif not (site.get("queue", []) as Array).is_empty():
		for q: Array in [["log", Lang.t("брёвен"), 6, 1], ["beam", Lang.t("брусьев"), 3, 0.5], ["plank", Lang.t("досок"), 8, 2], ["stick", Lang.t("палок"), 6, 1]]:
			list.append(["build", "%s %d" % [q[1], have.call(q[0])], have.call(q[0]), q[2], q[3]])
	if v == null and mates.any(func(m: Dictionary) -> bool: return str(m.get("trade", "")) in ["cook", "hunt"]):
		list.pop_front()  # есть кому добывать: пойдут и добудут, а скажут, только если нечего, см. Victual
	# Каждый говорит обо всём своём разом, а не по строчке на вещь.
	var say := {}
	var worst := {}
	for q: Array in list:
		var key: String = str(q[0]) + (q[1] as String).get_slice(" ", 0)
		var now := 2 if float(q[2]) < float(q[4]) else 1 if float(q[2]) < float(q[3]) else 0
		if now > int(_told.get(key, 0)):
			if not say.has(q[0]):
				if not say.is_empty():
					continue  # остальные скажут в следующий раз
				say[q[0]] = []
			_told[key] = now
			(say[q[0]] as Array).append(q[1])
			worst[q[0]] = maxi(int(worst.get(q[0], 0)), now)
		elif float(q[2]) > float(q[3]) * 1.3:
			_told.erase(key)
	for who: String in say:
		var m: Dictionary = mates[0]
		for o: Dictionary in mates:
			if (o.role if sea else o.get("trade", "")) == who:
				m = o
				break
		G.say(Lang.t("%s, %s: запасы кончаются. Осталось: %s") % [m.name, (ROLES.get(m.role, Lang.t("матрос")) if sea else TRADES.get(m.get("trade", ""), Lang.t("спутник"))), ", ".join(say[who])], "bad" if worst[who] == 2 else "")
		G.snd.ui("take", -6.0)


func _put_hold(id: String, n: int) -> void:
	if not is_instance_valid(vessel):
		add(id, n)
		return
	var left := Hold.stow(vessel, id, n)
	if left > 0:
		add(id, left)
		if Time.get_ticks_msec() > _full:
			_full = Time.get_ticks_msec() + 30000
			G.say(Lang.t("Трюм полон: %s некуда класть") % Lang.low(Items.title(id)), "bad")
		_advance("load", "stay")
	G.snd.at("place_wood2", vessel.global_position, -8.0)


# --- на стапель


var _tow: Array = []  # путь судна к стапелю


## Стоянка: команда на берегу заводит судно в обход мелей и вытягивает его на стапель канатами.
func _to_slip() -> String:
	if not vessel._afloat:
		return Lang.t("Судно и так на суше")
	var f := _slip_for()
	if f.has("bad"):
		return f.bad
	var low: Build.Piece = f.p
	var x := low.xf.basis.x.normalized()
	if x.y > 0.0:
		x = -x
	var out := (x * Vector3(1, 0, 1)).normalized()
	var to := low.xf.origin + out * (vessel._len * 0.5 + 1.0)
	_tow = Seaway.path(vessel.global_position, to, vessel.draft())
	if _tow.is_empty():
		return Lang.t("К стапелю не пройти: кругом мель. Подкопай дно под водой")
	go = false
	vessel.moored = false
	vessel.tow = _tow
	vessel.tow_slip = low.id
	for m: Dictionary in mates:
		m.post = G.arr(low.xf.origin - out * 6.0)
	return Lang.t("Заводим судно на стапель, в обход мели. Тянем канатами!")


## Что взяли из запаса и ещё не пристроили: дела в запись не идут, поэтому в ней ноша лежит в запасе. Об одной охапке помнят
## несколько шагов подряд (step.due), считают её один раз.
func in_hand() -> Dictionary:
	var out := {}
	for m: Dictionary in mates:
		var q := person(m)
		var was := []
		for st: Dictionary in q._steps if q else []:
			if not st.has("due") or was.any(func(d: Dictionary) -> bool: return is_same(d, st.due)):
				continue
			was.append(st.due)
			for id: String in st.due:
				out[id] = int(out.get(id, 0)) + int(st.due[id])
	return out


func save() -> Dictionary:
	var store := store.duplicate()
	for l in boats:
		var all: Dictionary = l.all_in()
		for id: String in all:
			store[id] = int(store.get(id, 0)) + int(all[id])
	var held := in_hand()
	for id: String in held:
		store[id] = int(store.get(id, 0)) + int(held[id])
	# Бочонок, что в этот миг несли или везли, после загрузки снова стоит у склада.
	var tare := _stand.duplicate()
	for id: String in Tare.ALL:
		var n := int(held.get(id, 0))
		for l in boats:
			n += int(l.boxes.filter(func(b: Dictionary) -> bool: return b.id == id and not b.own).size())
		if n > 0:
			tare[id] = int(tare.get(id, 0)) + n
			store[id] = int(store.get(id, 0)) - n
			if int(store[id]) <= 0:
				store.erase(id)
	for e: Array in feast.dish:
		store[e[0]] = int(store.get(e[0], 0)) + int(e[1])  # что на столе, после загрузки снова на складе
	return {"tare": tare, "his": (_his + Tare.borne(self)).duplicate(true), "recoat": recoat.save(), "name": name, "form": form.duplicate(true), "loan": loan, "scant": scant, "known": known, "mates": mates.map(func(m: Dictionary) -> Dictionary: return m.duplicate()), "ranks": ranks.save(), "passage": passage.save(), "beached": boats.filter(func(l: Lighter) -> bool: return l._step == "land").size(), "store": store, "depot": G.arr(depot) if depot != Vector3.INF else [], "ship": G.arr(_vessel_at) if _vessel_at != Vector3.INF else [], "canvas": canvas, "task": task, "ashore": ashore, "scaf": {"o": scaf.get("o", {}), "rid": scaf.get("rid", 0), "at": G.arr(scaf.at), "l": scaf.l} if scaf.has("at") else {}, "goal": goal, "mine": mine, "deals": deals.map(func(o: Dictionary) -> Dictionary: return {"no": o.no, "id": o.id, "n": o.n, "k": o.k, "got": o.got, "work": o.work, "stock": o.get("stock", 0)}), "gifts": gifts, "burial": burial.save(), "yard": yard.save(), "cabins": cabins.save(), "mend": mend.save(), "stock": stock.save(), "breaker": breaker.save(), "strip": strip.save(), "court": court.save(), "trade": trade.save(), "vigil": vigil.save(), "halt": halt.save(), "agenda": agenda.save(), "rafts": over.rafts.duplicate(true), "trips": trips.save(), "foray": foray.save(), "behind": behind.duplicate(true), "wages": wages.save(), "plot": RaftOrder.save(self), "skiff": BoatOrder.save(self), "front": front.save(), "cruise": cruise.save(), "rowing": rowers.cruise.save(), "camp": {"at": G.arr(camp.at), "huts": camp.huts, "fire": camp.fire, "lent": camp.get("lent", false), "rest": _unbuilt(), "store": G.arr(camp.store) if camp.has("store") else [], "site": G.arr(camp.site) if camp.has("site") else [], "lent_store": camp.get("lent_store", false)} if not camp.is_empty() else {}, "post": post.save()}


func restore(d: Dictionary) -> void:
	_stand = d.get("tare", {})
	_his = d.get("his", [])
	behind = d.get("behind", [])
	wages.restore(d.get("wages", {}))
	if form.is_empty():
		form = d.get("form", {})  # в прежних записях у команд была своя: берут первую выбранную
	mates = d.get("mates", [])
	ranks.restore(d.get("ranks", {}))
	passage.restore(d.get("passage", {}))
	beached = int(d.get("beached", 1 if d.get("ashore", false) else 0))
	# В старых записях отряд бывал и больше: лишние ждут в лагере, пока их не возьмёт судно.
	while not sea and mates.size() > Complement.BAND:
		var m: Dictionary = mates.pop_back()
		m.ashore = true
		rest.append(m)
	name = d.get("name", "")
	loan = d.get("loan", "")
	scant = d.get("scant", false)
	known = d.get("known", {})
	for m: Dictionary in mates:
		if not m.has("trade"):
			m.trade = "hunt"
			m.role = ""
	store = d.get("store", {})
	depot = G.vec(d.depot) if not (d.get("depot", []) as Array).is_empty() else Vector3.INF
	_vessel_at = G.vec(d.ship) if not (d.get("ship", []) as Array).is_empty() else Vector3.INF
	canvas = float(d.get("canvas", 1.0))
	task = d.get("task", "")
	ashore = d.get("ashore", false)
	plot = RaftOrder.load_(d.get("plot", {}))
	skiff = BoatOrder.load_(d.get("skiff", {}))
	front.restore(d.get("front", {}))
	cruise.restore(d.get("cruise", {}))
	rowers.cruise.restore(d.get("rowing", {}))
	scaf = d.get("scaf", {})
	if scaf.has("at"):
		scaf.at = G.vec(scaf.at)
	goal = d.get("goal", {})
	mine = d.get("mine", {})
	deals = d.get("deals", [])
	gifts = d.get("gifts", [])
	burial.restore(d.get("burial", []))
	for k: String in ["busy", "prop"]:
		mine.erase(k)
	if mine.has("seek") and not mine.has("pts"):
		mine = {}
	mine.erase("seek")
	yard.restore(d.get("yard", {}))
	mend.restore(d.get("mend", {}))
	recoat.restore(d.get("recoat", {}))
	stock.restore(d.get("stock", {}))
	breaker.restore(d.get("breaker", {}))
	strip.restore(d.get("strip", {}))
	cabins.restore(d.get("cabins", {}))
	court.restore(d.get("court", {}))
	trade.restore(d.get("trade", {}))
	vigil.restore(d.get("vigil", {}))
	halt.restore(d.get("halt", {}))
	over.restore(d.get("rafts", []))
	trips.restore(d.get("trips", {}))
	foray.restore(d.get("foray", {}))
	var c: Dictionary = d.get("camp", {})
	if not c.is_empty():
		camp = {"at": G.vec(c.at), "huts": int(c.huts), "fire": c.fire, "lent": c.get("lent", false), "ids": []}
		if not (c.get("rest", []) as Array).is_empty():
			camp.rest = c.rest
		for k: String in ["store", "site"]:
			if not (c.get(k, []) as Array).is_empty():
				camp[k] = G.vec(c[k])
		if c.get("lent_store", false):
			camp.lent_store = true
	post.restore(d.get("post", {}))
	agenda.restore(d.get("agenda", {}))
