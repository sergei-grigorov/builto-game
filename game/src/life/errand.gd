class_name Errand
extends RefCounted
## Казна отряда и торговля по приказу. Двое-трое берут из общего запаса, сколько унесут, идут в деревню пешком, через реку плотом,
## торгуют там по ценам Market, а монеты и покупки приносят обратно в общий запас. Казна - это монеты в запасе (Squad.store.coin):
## ею платят за нужное отряду, но купленное на неё общее, себе его не забирают.
##
## Поход: {v, who - ключи людей, sell, buy - что поручено, load - что несут сейчас, coin - монеты с собой, got - что купили, sold - на
## сколько продали, st: out - идут туда, deal - торгуют, home - обратно, at - где старший, way: [[x, y, z, на плоту ли], ...], i, t}.

const FAR := 900.0
const EACH := 38.0  # столько уносит один, кг
const MEN := 3
const DAYS := 3  # на столько дней еды оставляют себе
const PACE := 1.45
const DEAL := 14.0  # секунд у прилавка
const NEAR := 26.0  # на таком расстоянии от запаса или от командира ношу сдают

## Без этого лагерь встанет: пока что-то строят, материал не продают.
const STUFF: Array[String] = ["log", "log_clean", "log_birch", "plank", "plank_dark", "beam", "stick", "stone", "block", "brick", "adobe", "clay", "thatch", "shingle", "tiles", "rope", "wedge", "nails", "fiber", "sailcloth", "resin", "glass"]
const LEAVE: Dictionary = {"log": 8, "plank": 16, "rope": 6, "fiber": 12, "stick": 14, "stone": 10, "sailcloth": 4, "gunpowder": 20, "bullet": 20, "arrow": 16, "nails": 20, "wedge": 10}
const NEVER: Array[String] = ["coin", "boat", "raft", "pulley", "hook"]

var now: Dictionary = {}
var _squad: WeakRef
var _t := 0.0
var _last := -1.0
var bare := false  # пушки сняли по приказу: из запаса их обратно к люкам сами не ставят

var s: Squad:
	get:
		return _squad.get_ref()


func _init(of: Squad) -> void:
	_squad = weakref(of)


# --- казна


## Чем из общего может распоряжаться игрок: он старший, люди и монеты есть.
static func purses(at: Vector3) -> Array:
	var out := []
	for c: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if c in out or c.host != null or c.mates.is_empty() or c.count("coin") <= 0:
			continue
		var p := c.depot if c.depot != Vector3.INF else c.vessel.global_position if is_instance_valid(c.vessel) else Vector3.INF
		if p != Vector3.INF and p.distance_to(at) < FAR + 400.0 or c.mates.any(func(m: Dictionary) -> bool: return c.person(m) != null and c.person(m).global_position.distance_to(at) < 60.0):
			out.append(c)
	return out


## Расчёт из казны или из своего кармана: одни и те же правила у прилавка и у борта.
static func coins(c: Squad) -> int:
	return c.count("coin") if c else G.player.bag.count("coin")


static func pay(c: Squad, n: int) -> void:
	if c:
		c.store["coin"] = c.count("coin") - n
	else:
		G.player.bag.take("coin", n)


static func gain(c: Squad, n: int) -> void:
	if c:
		c.add("coin", n)
	else:
		G.player.bag.gain({"id": "coin", "n": n})


# --- что продать, что купить


## С кем можно торговать: ближние известные деревни, куда дойдут.
static func towns(from: Vector3) -> Array:
	var out := []
	for v: Dictionary in G.folk.around(from, 5, true):
		if v.get("born", false) and int(v.get("pop", 0)) > 0 and not v.has("empty") and (v.get("seen", false) or G.flat(v.fire).distance_to(G.flat(from)) < 220.0) and G.flat(v.fire).distance_to(G.flat(from)) < FAR:
			out.append(v)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return G.flat(a.fire).distance_to(G.flat(from)) < G.flat(b.fire).distance_to(G.flat(from)))
	return out.slice(0, 3)


## Сколько чего есть у отряда: в запасе лагеря и в общей таре на судне.
func have() -> Dictionary:
	var out := {}
	for id: String in s.store:
		if s.count(id) > 0 and Items.has(id) and not id in NEVER:
			out[id] = s.count(id)
	return out


## Лишнее: сверх еды на DAYS дней, материала для начатой стройки и рабочего запаса.
func spare(days := DAYS) -> Dictionary:
	var out := have()
	var busy := not s.site.is_empty() or not s.goal.is_empty() or s.yard.at != Vector3.INF or not s.cabins.houses.is_empty() or not s.scaf.is_empty()
	var keep := ceili((s.heads() + 1) * days / Squad.MEAL)
	# Еду оставляют разную: по очереди с каждой кучки, начиная с той, что меньше.
	var food: Array = out.keys().filter(func(id: String) -> bool: return Items.get_def(id).has("food"))
	food.sort_custom(func(a: String, b: String) -> bool: return out[a] < out[b])
	for i in food.size():
		var part := mini(int(out[food[i]]), ceili(float(keep) / (food.size() - i)))
		keep -= part
		out[food[i]] = int(out[food[i]]) - part
	for id: String in out.keys():
		if id in STUFF and busy:
			out[id] = 0
		elif id == "cannon":
			out[id] = maxi(0, int(out[id]) - _ports())  # свободные люки сперва займут сами
		elif str(Items.get_def(id).get("c", "")) == "tool":
			out[id] = maxi(0, int(out[id]) - s.mates.size())
		else:
			out[id] = maxi(0, int(out[id]) - int(LEAVE.get(id, 0)))
		if int(out[id]) <= 0:
			out.erase(id)
	return out


func _ports() -> int:
	if not is_instance_valid(s.vessel):
		return 0
	var j := Lading.Guns.new()
	j.v = s.vessel
	return j.spots().size()


## Из лишнего - то, что в этой деревне возьмут.
func offer(v: Dictionary, days := DAYS) -> Dictionary:
	var out := {}
	var all := spare(days)
	for id: String in all:
		var n := mini(int(all[id]), Market.need(v, id))
		if n > 0 and Folk.price(id) > 0:
			out[id] = n
	return out


## Что там можно купить: со склада и с прилавков.
static func goods(v: Dictionary) -> Dictionary:
	var out := {}
	for id: String in v.get("stock", {}):
		if Market.have(v, id) > 0 and Items.has(id):
			out[id] = Market.have(v, id)
	for shop: Dictionary in v.get("shops", []):
		for id: String in shop.shelf:
			out[id] = int(out.get(id, 0)) + int(shop.shelf[id])
	out.erase("coin")
	return out


static func weigh(d: Dictionary) -> float:
	var kg := 0.0
	for id: String in d:
		kg += Items.weight({"id": id, "n": 1}) * int(d[id])
	return kg


# --- приказ


func _hands() -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return not m.get("out", false) and not m.get("away", false) and not m.has("held") and not m.get("watch", false) and not m.get("weak", false) and m.job != "trade" and s.person(m) != null and not s._aboard(s.person(m)))


## Отправить людей торговать. Возвращает [вышло ли, ответ].
func start(v: Dictionary, sell: Dictionary, buy: Dictionary) -> Array:
	if not now.is_empty():
		return [false, Lang.t("Люди уже ушли торговать: %s") % _town()]
	if sell.is_empty() and buy.is_empty():
		return [false, Lang.t("Нечего продать и не выбрано, что купить")]
	if int(v.rep) < -20 or G.folk.grudge.shuns(v):
		return [false, Lang.t("%s: с нами там торговать не станут") % v.name]
	if G.sky.hour() < 5.8 or G.sky.hour() > 17.5:
		return [false, Lang.t("Поздно идти: пойдём утром")]
	var men := _hands()
	if men.size() < 2:
		return [false, Lang.t("Идти некому: нужно хотя бы двое свободных на берегу")]
	var from: Vector3 = s.depot if s.depot != Vector3.INF else s.person(men[0]).global_position
	var way := Parcel.road(from, v.fire)
	if way.is_empty():
		return [false, Lang.t("Туда не дойти: кругом вода")]
	var n := clampi(ceili(maxf(weigh(sell), weigh(buy)) / EACH), 2, mini(MEN, men.size()))
	men.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return s.person(a).global_position.distance_to(from) < s.person(b).global_position.distance_to(from))
	men = men.slice(0, n)
	var take := _fit(sell, n * EACH)
	for id: String in take:
		take[id] = mini(int(take[id]), s.count(id))
	var cost := 0
	for id: String in buy:
		cost += Market.ask(v, id, int(buy[id]))
	now = {"v": v.id, "who": men.map(func(m: Dictionary) -> String: return Court.key(m)), "sell": take, "buy": _fit(buy, n * EACH), "load": {}, "coin": 0, "cost": ceili(cost * 1.25), "got": {}, "sold": 0, "spent": 0, "st": "pack", "at": G.arr(from), "way": way, "i": 1, "t": 0.0, "was": {}}
	for m: Dictionary in men:
		now.was[Court.key(m)] = m.job
		m.job = "trade"
		s._free(s.person(m))
	_last = G.sky.time
	var cut: bool = weigh(sell) > weigh(take) + 0.5
	return [true, Lang.t("%s: пошли торговать, %d чел.") % [v.name, n] + (Lang.t(" Унесут не всё, остальное в другой раз") if cut else "")]


## Сколько из этого поднимут: по очереди, пока хватает рук.
static func _fit(d: Dictionary, kg: float) -> Dictionary:
	var out := {}
	var ids := d.keys()
	# Дорогое на вес - вперёд.
	ids.sort_custom(func(a: String, b: String) -> bool: return Folk.price(a) / maxf(0.05, Items.weight({"id": a, "n": 1})) > Folk.price(b) / maxf(0.05, Items.weight({"id": b, "n": 1})))
	for id: String in ids:
		var one := maxf(0.01, Items.weight({"id": id, "n": 1}))
		var n := mini(int(d[id]), int(kg / one))
		if n > 0:
			out[id] = n
			kg -= one * n
	return out


func _town() -> String:
	return G.folk.villages.get(now.get("v", ""), {}).get("name", "?")


func men() -> Array:
	return s.mates.filter(func(m: Dictionary) -> bool: return m.job == "trade" and Court.key(m) in now.get("who", []))


## Повернуть обратно: позвали или сняли лагерь. Ношу донесут, где бы ни был командир.
func turn_back() -> void:
	if now.is_empty() or now.st == "home":
		return
	if now.st == "pack":
		_unload()
		_finish()
		return
	now.st = "home"
	now.way = _back()
	now.i = 1


func _back() -> Array:
	var goal := _home()
	var a := G.vec(now.at)
	var out := Parcel.road(a, goal)
	return out if not out.is_empty() else [[a.x, a.y, a.z, 0], [goal.x, goal.y, goal.z, 0]]


## Куда несут: к запасу лагеря, а нет его - к командиру.
func _home() -> Vector3:
	return s.depot if s.depot != Vector3.INF and not s.camp.is_empty() else G.player.global_position if s.depot == Vector3.INF else s.depot


# --- ход


func tick() -> void:
	if now.is_empty():
		return
	var sec := maxf(0.0, G.sky.time - _last) * Sky3D.DAY if _last >= 0.0 else 0.0
	_last = G.sky.time
	var who := men()
	if who.is_empty():
		_lost()
		return
	var v: Dictionary = G.folk.villages.get(now.v, {})
	if v.is_empty():
		turn_back()
	var here := who.filter(func(m: Dictionary) -> bool: return s.person(m) != null)
	if now.st in ["out", "home"] and s.person(who[0]) != null:
		now.at = G.arr(s.person(who[0]).global_position)  # старшего отвлекли - место всё равно его
	match str(now.st):
		"pack":
			now.t = float(now.t) + sec
			if here.is_empty() or float(now.t) > 90.0 or here.all(func(m: Dictionary) -> bool: return _by(s.person(m), G.vec(now.way[0])) < 4.0) and float(now.t) > 6.0:
				_take_load()
		"deal":
			if G.sky.hour() > 7.3 and G.sky.hour() < 19.0:
				now.t = float(now.t) + sec
			if float(now.t) > DEAL:
				_trade(v)
		"home":
			if _by_point(G.vec(now.at), _home()) < 5.0:
				_unload()
				_finish()
				return
	if now.is_empty() or not now.st in ["out", "home"]:
		return
	# Людей не видно (загрузка) или время прыгнуло: идут по счёту.
	if here.is_empty() or sec > 12.0:
		_walk(sec)
		for i in here.size():
			var q := s.person(here[i])
			var p := G.vec(now.at) + Vector3(i * 0.9, 0.3, 0)
			if not Rim.leap(q.global_position, p):
				continue  # его видно: дойдёт сам
			q._drop_steps()
			q.global_position = Vector3(p.x, G.world.top(p.x, p.z) + 0.3, p.z)
			q.reset_physics_interpolation()


static func _by(q: Person, p: Vector3) -> float:
	return G.flat(q.global_position).distance_to(G.flat(p))


static func _by_point(a: Vector3, b: Vector3) -> float:
	return G.flat(a).distance_to(G.flat(b))


func _walk(sec: float) -> void:
	while sec > 0.0:
		if int(now.i) >= (now.way as Array).size():
			_there()
			return
		var e: Array = now.way[int(now.i)]
		var a := G.vec(now.at)
		var b := Vector3(e[0], e[1], e[2])
		var d := _by_point(a, b)
		if d > PACE * sec:
			var c := a.move_toward(b, PACE * sec)
			now.at = [c.x, G.world.top(c.x, c.z), c.z]
			return
		sec -= d / PACE
		now.at = [e[0], e[1], e[2]]
		now.i = int(now.i) + 1


## Дорога кончилась: у деревни торгуют, дома сдают.
func _there() -> void:
	if now.st == "out":
		now.st = "deal"
		now.t = 0.0
	elif now.st == "home" and _by_point(G.vec(now.at), _home()) > 5.0:
		now.way = _back()  # запас или командир уже в другом месте
		now.i = 1


## Взяли ношу из запаса и монеты на покупки. Чего за это время не стало, того не берут.
func _take_load() -> void:
	for id: String in now.sell:
		var n := mini(int(now.sell[id]), s.count(id))
		if n > 0:
			s.store[id] = s.count(id) - n
			now.load[id] = n
	var c := mini(int(now.cost), s.count("coin"))
	s.store["coin"] = s.count("coin") - c
	now.coin = c
	now.st = "out"
	now.i = 1


## Торг: продают, что берут, потом покупают на вырученное и то, что дали с собой.
func _trade(v: Dictionary) -> void:
	for id: String in (now.load as Dictionary).keys():
		var n := Market.afford(v, id, int(v.coins), mini(int(now.load[id]), Market.need(v, id)))
		if n <= 0:
			continue
		var pay := Market.bid(v, id, n)
		v.coins = int(v.coins) - pay
		(v.get_or_add("stock", {}) as Dictionary)[id] = Market.have(v, id) + n
		G.folk.grudge.traded(v, id, pay)
		now.coin = int(now.coin) + pay
		now.sold = int(now.sold) + pay
		now.load[id] = int(now.load[id]) - n
		if int(now.load[id]) <= 0:
			now.load.erase(id)
	var room := men().size() * EACH - weigh(now.load)
	for id: String in now.buy:
		var most := mini(mini(int(now.buy[id]), int(goods(v).get(id, 0))), int(room / maxf(0.01, Items.weight({"id": id, "n": 1}))))
		while most > 0 and Market.ask(v, id, most) > int(now.coin):
			most -= maxi(1, most / 10)
		if most <= 0:
			continue
		var cost := Market.ask(v, id, most)
		_draw(v, id, most)
		v.coins = int(v.coins) + cost
		now.coin = int(now.coin) - cost
		now.spent = int(now.spent) + cost
		room -= Items.weight({"id": id, "n": 1}) * most
		now.got[id] = int(now.got.get(id, 0)) + most
		G.folk.grudge.traded(v, id, cost)
	G.folk.thanks(v, clampf((int(now.sold) + int(now.spent)) / 120.0, 0.0, 1.0))
	now.st = "home"
	now.way = _back()
	now.i = 1


## Снять со склада, а чего там нет - с прилавков.
static func _draw(v: Dictionary, id: String, n: int) -> void:
	var k := mini(n, Market.have(v, id))
	if k > 0:
		v.stock[id] = Market.have(v, id) - k
	n -= k
	for shop: Dictionary in v.get("shops", []):
		k = mini(n, int((shop.shelf as Dictionary).get(id, 0)))
		if k > 0:
			shop.shelf[id] = int(shop.shelf[id]) - k
			if int(shop.shelf[id]) <= 0:
				shop.shelf.erase(id)
			n -= k


## Ноша и монеты - в общий запас.
func _unload() -> void:
	for d: Dictionary in [now.load, now.got]:
		for id: String in d:
			s.add(id, int(d[id]))
	s.add("coin", int(now.coin))


func _finish() -> void:
	var gain := int(now.sold) - int(now.spent)
	var got: Array[String] = []
	for id: String in now.got:
		got.append("%s ×%d" % [Lang.low(Items.title(id)), int(now.got[id])])
	if int(now.sold) + int(now.spent) > 0:
		G.say(Lang.t("Вернулись из деревни %s: наторговали на %d") % [_town(), int(now.sold)] + (Lang.t(", купили: %s") % ", ".join(got) if not got.is_empty() else "") + Lang.t(". В казне %d монет") % s.count("coin"), "ok" if gain >= 0 or not got.is_empty() else "bad")
	else:
		G.say(Lang.t("Торговцы вернулись ни с чем"), "bad")
	for m: Dictionary in men():
		m.job = _next_job(m)
	now = {}


func _next_job(m: Dictionary) -> String:
	var k := str(now.was.get(Court.key(m), "own"))
	return k if k != "trade" else "own" if not s.camp.is_empty() else "follow"


## Торговцев не осталось: ушли из отряда или погибли. Что было при них, пропало.
func _lost() -> void:
	G.say(Lang.t("Те, кто ушёл торговать, не вернулись: ноша и монеты пропали"), "bad")
	now = {}


# --- люди


## Куда идти торговцу: [направление, скорость]. Пусто - он не в походе.
func drive(b: Mate, q: Person, dt: float) -> Array:
	if now.is_empty() or b.m.job != "trade":
		return []
	var who := men()
	var i := who.find(b.m)
	if i < 0:
		b.m.job = "own" if not s.camp.is_empty() else "follow"
		return []
	if not q._steps.is_empty():
		var go := q._follow(dt)
		if i == 0:
			now.at = G.arr(q.global_position)
		return [go, PACE if go != Vector3.ZERO and go != Vector3.INF else 0.0]
	q._carry(_look(i))
	match str(now.st):
		"pack":
			var v := Brain.to(q, G.vec(now.way[0]) + Vector3(i * 1.1 - 1.0, 0, 1.4))
			q.state = "walk" if v.length() > 1.6 else "work"
			b.task = "" if v.length() > 1.6 else "lift"
			return [v.normalized(), 1.6 if v.length() > 1.6 else 0.0]
		"deal":
			var v: Dictionary = G.folk.villages.get(now.v, {})
			var c := _counter(v)
			var to := Brain.to(q, c[0] + Vector3(i * 0.9 - 0.9, 0, 0))
			if to.length() > 1.3 and to.length() < 60.0:
				q.state = "walk"
				b.bound = c[0]
				return [to.normalized(), 1.5]
			var f: Vector3 = c[1] - q.global_position
			q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 6.0))
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
	if i > 0 and s.person(who[0]) != null:
		# Идут за старшим, чуть в стороне. Через воду каждый на своём плоту за ним.
		var lead := s.person(who[0])
		if not lead._steps.is_empty() and lead._steps[0].has("ride") and not b.has_meta("wet"):
			b.set_meta("wet", true)
			var e: Array = now.way[mini(int(now.i), (now.way as Array).size() - 1) - 1] if int(now.i) > 0 else now.way[0]
			q._steps = [Rafting.ride(q.global_position, Vector3(e[0], e[1], e[2]) + Vector3(i * 2.0, 0, 0), 4)]
			q._on = false
			q._left = 0.0
			return [Vector3.ZERO, 0.0]
		var v := Brain.to(q, lead.global_position + lead.global_basis.z * 1.5 * i + lead.global_basis.x * (0.8 if i % 2 else -0.8))
		b.bound = lead.global_position
		q.state = "walk" if v.length() > 0.6 else "idle"
		return [v.normalized(), 0.0 if v.length() < 0.6 else PACE if v.length() < 3.0 else 2.8]
	now.at = G.arr(q.global_position)
	if int(now.i) >= (now.way as Array).size():
		if now.st == "out":
			_there()
		else:
			now.way = _back()  # запас или командир уже в другом месте
			now.i = 1
		return [Vector3.ZERO, 0.0]
	var e: Array = now.way[int(now.i)]
	var to := Vector3(e[0], e[1], e[2])
	if int(e[3]):
		q._steps = [Rafting.ride(q.global_position, to, 4)]
		q._on = false
		q._left = 0.0
		now.i = int(now.i) + 1
		for m: Dictionary in who:
			if s.person(m) and s.person(m).brain:
				s.person(m).brain.remove_meta("wet")
		return [Vector3.ZERO, 0.0]
	var v := Brain.to(q, to)
	if v.length() < (6.0 if int(now.i) == (now.way as Array).size() - 1 and now.st == "out" else 3.0):
		now.i = int(now.i) + 1
		return [Vector3.ZERO, 0.0]
	b.bound = to
	q.state = "walk"
	return [v.normalized(), PACE]


## Что у него на плече: своя доля ноши.
func _look(i: int) -> String:
	if now.st == "pack":
		return ""
	var ids: Array = (now.load as Dictionary).keys() + (now.got as Dictionary).keys()
	return Wares.look(ids[i % ids.size()], i) if not ids.is_empty() else ""


## Где торгуются: у прилавка лавки, а нет её - у склада. [место, куда смотреть].
func _counter(v: Dictionary) -> Array:
	var ids: Array = (now.sell as Dictionary).keys() + (now.buy as Dictionary).keys()
	for shop: Dictionary in v.get("shops", []):
		if ids.is_empty() or ids.any(func(id: String) -> bool: return Shops.takes(shop.k, id)):
			var t := Shops.frame(shop)
			var S := ShopPlan.spots(int(shop.size))
			return [t * ((S.door if int(shop.size) == 2 else S.front) as Vector3), t * (S.at as Vector3)]
	var at := Beach.store(v)
	return [at + ((v.fire as Vector3) - at).normalized() * 1.6, at]


func note() -> String:
	if now.is_empty():
		return ""
	return {"pack": Lang.t("собираются торговать: %s"), "out": Lang.t("идут торговать: %s"), "deal": Lang.t("торгуют: %s"), "home": Lang.t("возвращаются с торга: %s")}[now.st] % _town()


# --- пушки на судне


## Пушка в трюме, а на палубе есть пустой люк: команда ставит её сама, как только судно стоит у берега.
func arm() -> void:
	var v := s.vessel
	var j0: Lading.Guns = G.folk.lading.of(v) if is_instance_valid(v) else null
	if j0:
		bare = j0.out
	if bare or not s.sea or not is_instance_valid(v) or not v.moored or s.go or s.ashore or s.alert != "" or G.folk.lading.of(v) != null:
		return
	if v.global_position.distance_to(G.player.global_position) > 60.0 or not Freight.working():
		return
	var j := Lading.Guns.new()
	j.v = v
	# Своё, что игрок держит при себе или положил на берегу, без приказа не берут.
	var own := j._loose().size() + (G.player.bag.count("cannon") if G.player.global_position.distance_to(v.global_position) < v._len * 0.5 + 14.0 else 0)
	if j._stores() - own <= 0 or j.spots().is_empty() or j.check() != "":
		return
	var r := G.folk.lading.order(s, v, false)
	if r[0]:
		G.say(Lang.t("Команда: есть пушка и пустой люк, ставим"), "ok")


# --- запись


func save() -> Dictionary:
	return now.duplicate(true) if not bare else now.merged({"bare": true}).duplicate(true)


func restore(d: Dictionary) -> void:
	bare = d.get("bare", false)
	d.erase("bare")
	now = d
	_last = -1.0
	if now.is_empty():
		return
	now.i = int(now.i)
	for k: String in ["sell", "buy", "load", "got"]:
		for id: String in now[k]:
			now[k][id] = int(now[k][id])
