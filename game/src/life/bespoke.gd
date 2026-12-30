class_name Bespoke
extends RefCounted
## Тяжёлое на заказ: на прилавке деревенской мастерской пушки нет, но её сделают. Где умеют железо, кузнец куёт сам у своей
## наковальни; остальным её везут из города судном или катят по дороге (Ties). Задаток - половина, срок два-три дня, цена заметно выше
## городской: там пушки стоят в мастерской готовые. Готовую выкатывают к мастерской, и она ждёт хозяина.
##
## Уплыл, снял лагерь или попал под стражу раньше срока - заказ пропал вместе с задатком.
##
## Запись лежит в самой лавке, shop.order: {id, vid, i - какая лавка, what, cost, paid, by: forge или town, from - откуда везут, t - когда
## заказан, due - к какому дню, st: make - куют, wait - ждёт отправки, way - везут, roll - выкатывают, ready, at - где стоит, tie - что держит игрока}.

const HEAVY: Array[String] = ["cannon", "anvil", "anchor"]
const HOLD := 6.0  # столько суток готовое ждёт хозяина
const PACE := 0.0062  # суток на метр дороги с ночлегами, с запасом

var _t := 0.0
var _ref: Dictionary = {}  # номер заказа -> {ship, node, miss, sure}


# --- что и почём


## Что здесь делают на заказ: тяжёлое, чего на прилавке нет.
static func offers(v: Dictionary, shop: Dictionary) -> Array:
	if shop.k != "craft" or v.get("city", false):
		return []
	return HEAVY.filter(func(id: String) -> bool: return Items.has(id) and Shops.on_shelf(shop, id) == 0)


static func smith(v: Dictionary) -> bool:
	return v.knows.has("iron") or Folk.tier(v) >= 3


## Откуда привезут: ближний город, а нет его - деревня, где умеют железо. {v, days}. Пусто - неоткуда.
static func source(v: Dictionary) -> Dictionary:
	var best := {}
	var bs := 1e9
	for w: Dictionary in G.folk.around(v.p, 4, true):
		if w.id == v.id or not w.get("born", false) or w.has("empty") or not (w.get("city", false) or smith(w)) or G.folk.war.at_war(v, w):
			continue
		var by := G.folk.elder.ties.means(w, v)
		if by.is_empty():
			continue
		var way := G.flat(w.p).distance_to(G.flat(v.p))
		var cost := way + (0.0 if w.get("city", false) else 700.0)
		if cost < bs:
			bs = cost
			best = {"v": w, "days": clampf(0.8 + way * PACE * (0.35 if by.has("ship") else 0.25), 2.0, 3.0)}
	return best


## Сколько такое стоит в городе. Тяжёлое держат поштучно, поэтому от запаса цена не скачет.
static func town(v: Dictionary, id: String) -> float:
	return Folk.price(id) * Market.MARGIN * clampf(1.0 - float(v.rep) * 0.002, 0.75, 1.2) * G.folk.grudge.dear(v)


## Условия: {cost, down - задаток, days, by, from} или {no}.
static func terms(v: Dictionary, id: String) -> Dictionary:
	var there := town(v, id)
	if smith(v):
		return _terms(there * 1.6, 2.0, "forge", "")
	var s := source(v)
	if s.is_empty():
		return {"no": Lang.t("Сами такого не куют, а привезти неоткуда: до города ни дороги, ни судна")}
	return _terms(there * lerpf(1.7, 2.0, float(s.days) - 2.0), s.days, "town", s.v.id)


static func _terms(cost: float, days: float, by: String, from: String) -> Dictionary:
	var n := ceili(cost)
	return {"cost": n, "down": ceili(n * 0.5), "days": days, "by": by, "from": from}


# --- заказ


## Заказать. Возвращает, почему нет; пусто - задаток взяли.
func place(v: Dictionary, shop: Dictionary, id: String) -> String:
	var no := G.folk.shops.refuse(v, shop)
	if no != "":
		return no
	if shop.has("order"):
		return Lang.t("Мастер занят твоим прежним заказом")
	if not id in offers(v, shop):
		return Lang.t("Такого здесь не делают")
	var q := terms(v, id)
	if q.has("no"):
		return q.no
	if not G.player.bag.take("coin", int(q.down)):
		return Lang.t("Не хватает на задаток: %d") % (int(q.down) - G.player.bag.count("coin"))
	v.coins = int(v.coins) + int(q.down)
	shop.order = {"id": randi() & 0xffffff, "vid": v.id, "i": (v.shops as Array).find(shop), "what": id, "cost": int(q.cost), "paid": int(q.down), "by": q.by, "from": q.from,
		"t": G.sky.time, "due": G.sky.time + float(q.days), "st": "make" if q.by == "forge" else "wait", "at": [], "tie": _tie(v)}
	G.folk.shops._praise(v, int(q.down))
	G.snd.ui("coin")
	return ""


## Что держит игрока у этой деревни: судно, с которого он сошёл, или лагерь отряда.
static func _tie(v: Dictionary) -> Dictionary:
	for s in Parcel.ships(v):
		if s.folk == "" or G.folk.fleet.of(s) != null or s == G.player.deck:
			return {"k": "ship", "at": G.arr(s.global_position), "len": s._len}
	for c in Parcel.camps():
		if not c.camp.is_empty() and Parcel.camp_at(c).distance_to(v.p) < 700.0:
			return {"k": "camp", "at": G.arr(Parcel.camp_at(c))}
	return {"k": "none"}


static func all() -> Array:
	var out := []
	for v: Dictionary in G.folk.villages.values():
		for shop: Dictionary in v.get("shops", []):
			if shop.has("order"):
				out.append([v, shop, shop.order])
	return out


func _r(o: Dictionary) -> Dictionary:
	return _ref.get_or_add(int(o.id), {})


func ship_of(o: Dictionary) -> Vehicle:
	var r := _r(o)
	if o.tie.k != "ship":
		return null
	var s: Variant = r.get("ship")
	if s != null:
		return s if is_instance_valid(s) else null
	for n: Node in G.game.vehicles.get_children():
		var q := n as Vehicle
		if q and absf(q._len - float(o.tie.len)) < 0.3 and G.flat(q.global_position).distance_to(G.flat(G.vec(o.tie.at))) < Parcel.AWAY:
			r.ship = q
	return r.get("ship")


## Почему заказ пропал. Пусто - в силе. Готовое ждёт и без хозяина, но не вечно.
func _void(o: Dictionary) -> String:
	if o.st in ["roll", "ready"]:
		return Lang.t("за ним так и не пришли") if G.sky.time > float(o.get("held", G.sky.time)) + HOLD else ""
	if Parcel.jailed():
		return Lang.t("тебя взяли под стражу")
	match str(o.tie.k):
		"ship":
			var s := ship_of(o)
			var r := _r(o)
			if s == null:
				r.miss = int(r.get("miss", 0)) + 1
				return Lang.t("судна больше нет") if int(r.miss) > 60 or r.has("ship") else ""
			if s.lost or s.sunk:
				return Lang.t("судна больше нет")
			if G.flat(s.global_position).distance_to(G.flat(G.vec(o.tie.at))) > Parcel.AWAY:
				return Lang.t("судно ушло")
		"camp":
			if not Parcel.camps().any(func(c: Squad) -> bool: return not c.camp.is_empty() and G.flat(Parcel.camp_at(c)).distance_to(G.flat(G.vec(o.tie.at))) < 25.0):
				return Lang.t("лагерь снят")
	return ""


## Судно уходит или лагерь снимают, а заказ не готов: раз предупредить, второй приказ подряд - уйти. Пусто - можно.
func warn(s: Vehicle, camp: Squad = null) -> String:
	var now := Time.get_ticks_msec()
	for q: Array in all():
		var o: Dictionary = q[2]
		if o.st in ["roll", "ready"]:
			continue
		if not (s != null and ship_of(o) == s or camp != null and o.tie.k == "camp" and G.flat(Parcel.camp_at(camp)).distance_to(G.flat(G.vec(o.tie.at))) < 25.0):
			continue
		var r := _r(o)
		if now - int(r.get("sure", -100000)) < 25000:
			continue
		r.sure = now
		return Lang.t("%s: заказ ещё не готов, %s. Уйдёшь - пропадёт вместе с задатком %d. Всё равно уходишь - прикажи ещё раз") % [q[0].name, when(o), int(o.paid)]
	return ""


# --- ход дела


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 2.0
	var seen := {}
	for q: Array in all():
		var v: Dictionary = q[0]
		var o: Dictionary = q[2]
		seen[int(o.id)] = true
		var why := _void(o)
		if why != "":
			_lose(v, q[1], why)
			continue
		_step(v, q[1], o)
		_show(v, q[1], o)
	for id: int in _ref.keys():
		if not seen.has(id):
			_hide(_ref[id])
			_ref.erase(id)


func _step(v: Dictionary, shop: Dictionary, o: Dictionary) -> void:
	match str(o.st):
		"make":
			if G.sky.time >= float(o.due) and Shops.open_now() and not _await_hands(v, shop, o):
				_roll_out(v, shop, o, Shops.frame(shop) * ((ShopPlan.spots(int(shop.size)).door) as Vector3))
		"wait":
			var w: Dictionary = G.folk.villages.get(o.from, {})
			var way := G.flat(w.p).distance_to(G.flat(v.p)) if not w.is_empty() else 0.0
			if G.sky.time < float(o.due) - way * PACE * 0.25 - 0.6:
				return
			if w.is_empty() or w.has("empty") or G.folk.war.at_war(v, w) or G.folk.elder.ties.means(w, v).is_empty():
				var s := source(v)
				if s.is_empty():
					return  # дороги пока нет: ждём судно
				o.from = s.v.id
				w = s.v
			G.folk.elder.ties.wait.append({"deal": {"what": "order", "sell": {o.what: 1}, "buy": {}, "from": w.id, "to": v.id, "got": {}, "coins": 0, "left": {}, "order": int(o.id)}, "t": 0.0, "foot": not G.folk.elder.ties.means(w, v).has("ship")})
			o.st = "way"
			o.sent = G.sky.time
		"roll":
			var by: Variant = _r(o).get("by")
			if is_instance_valid(by) and (by as Person)._steps.any(func(e: Dictionary) -> bool: return e.get("order", 0) == int(o.id)) and G.sky.time < float(o.held) + 0.3:
				return  # катит, и пусть докатит: срок - для тех, кого уже нет
			if _r(o).has("again") and int(_r(o).again) < 5 and Shops.open_now():
				if not _await_hands(v, shop, o):
					_roll_out(v, shop, o, _r(o).from)  # того, кто катил, отвлекли: зовут другого, а не ставят пушку из воздуха
				return
			if not _r(o).get("roll", false) or G.sky.time > float(o.held) + 0.06:
				o.st = "ready"  # загрузились, пока его катили, или катить стало некому: уже на месте
		"way":
			if Market.have(v, o.what) > 0 and not _await_hands(v, shop, o):
				# Привезли на склад деревни: оттуда к мастерской катят люди.
				v.stock[o.what] = Market.have(v, o.what) - 1
				_roll_out(v, shop, o, Beach.store(v))
			elif Market.have(v, o.what) <= 0 and G.sky.time > float(o.sent) + 0.4 and not _carried(o):
				o.st = "wait"  # не доехали: шлют снова
				o.due = G.sky.time + 1.0
				if v.get("seen", false):
					G.say(Lang.t("%s: заказ в дороге пропал, везут другой") % v.name, "bad")


static func _carried(o: Dictionary) -> bool:
	var mine := func(t: Dictionary) -> bool: return t.has("deal") and int(t.deal.get("order", 0)) == int(o.id)
	return G.folk.elder.ties.wait.any(mine) or G.folk.harbor.trips.any(mine) or G.folk.trek.list.any(mine) or G.folk.harbor._seek.has("deal") and mine.call(G.folk.harbor._seek)


## Место у мастерской: сбоку от входа, ровное и пустое.
static func _yard(shop: Dictionary, s: Vector3) -> Vector3:
	var t := Shops.frame(shop)
	var half: float = [1.6, 3.2, 4.8][int(shop.size)]
	var best := t * Vector3(half + 0.9, 0, -2.2)
	for x: float in [half + 0.9, -half - 0.9, half + 2.4, -half - 2.4]:
		for z: float in [-2.2, -0.6, 1.2, -4.0]:
			var p := t * Vector3(x, 0, z)
			p.y = G.world.top(p.x, p.z)
			if not Ford.deep(p.x, p.z) and G.build.structure.near(p + Vector3(0, 0.8, 0), maxf(s.x, s.z) * 0.6).is_empty():
				return p
	best.y = G.world.top(best.x, best.z)
	return best


## Игрок рядом, а все заняты: ждут свободного человека, а не ставят заказ на место сами. true - ещё ждут, но не дольше пары часов.
func _await_hands(v: Dictionary, shop: Dictionary, o: Dictionary) -> bool:
	var near: bool = G.folk._live.has(v.id) and Shops.frame(shop).origin.distance_to(G.player.global_position) < 120.0
	if not near or not Freight.idlers(v).is_empty():
		return false
	var r := _r(o)
	if not r.has("late"):
		r.late = G.sky.time + 0.1
	return G.sky.time < float(r.late)


## Выкатить к мастерской: при игроке это делают руками.
func _roll_out(v: Dictionary, shop: Dictionary, o: Dictionary, from: Vector3) -> void:
	var at := _yard(shop, Items.get_def(o.what).part.size)
	o.at = G.arr(at)
	o.held = G.sky.time
	var put := func() -> void:
		if o.st == "roll":
			o.st = "ready"
			G.snd.at("metal", at, -4.0)
			G.say(Lang.t("%s: заказ готов, стоит у мастерской: %s. Осталось заплатить %d") % [v.name, Lang.low(Items.title(o.what)), int(o.cost) - int(o.paid)], "ok")
	o.st = "roll"
	var q: Person = null
	if G.folk._live.has(v.id) and at.distance_to(G.player.global_position) < 120.0:
		for w: Person in Freight.idlers(v):
			if q == null or w.global_position.distance_to(from) < q.global_position.distance_to(from):
				q = w
		if q == null:
			# Свободных так и не нашлось: зовут того, кто ещё только идёт к делу с пустыми руками, а не ставит пушку воздух.
			for w: Variant in G.folk.people:
				if not is_instance_valid(w) or (w as Person).village != v or w.brain != null or w.guest or w.kid or w.dead or w._on or w._load.visible or w.state == "sleep" or not w.alarm.is_empty() or w._steps.any(func(e: Dictionary) -> bool: return e.has("ride") or e.has("here") or e.has("high")):
					continue
				if q == null or w.global_position.distance_to(from) < q.global_position.distance_to(from):
					q = w
	if q == null:
		put.call()
		return
	_r(o).roll = true
	_r(o).by = q
	_r(o).from = from
	var tried := int(_r(o).get("again", 0)) + 1
	_r(o).erase("again")
	var left := func() -> void: _r(o).again = tried
	var near := from + (at - from).normalized() * 1.0
	q.assign([{"go": from, "r": 1.4, "do": "lift", "t": 1.6, "face": from, "carry": "", "wait": 60.0, "order": int(o.id), "fn": Callable(), "undo": left},
		{"go": at + (near - at).normalized() * 1.25, "r": 0.7, "do": "drop", "t": 1.0, "face": at, "carry": "cannon" if o.what == "cannon" else Wares.look(o.what, 0), "wait": 120.0, "order": int(o.id), "fn": put, "undo": left}])


func _lose(v: Dictionary, shop: Dictionary, why: String) -> void:
	var o: Dictionary = shop.order
	G.say(Lang.t("Заказ в мастерской, %s, пропал вместе с задатком %d: %s") % [v.name, int(o.paid), why], "bad")
	_hide(_r(o))
	if o.st in ["ready", "roll"]:
		v.stock[o.what] = Market.have(v, o.what) + 1  # продадут другому
	shop.erase("order")


# --- забрать


## Заплатить остаток и забрать самому: стоит у мастерской, дальше свои руки, кран или плот.
func collect(v: Dictionary, shop: Dictionary) -> String:
	var no := _settle_up(v, shop, 0)
	if no != "":
		return no
	var o: Dictionary = shop.order
	_hide(_r(o))
	shop.erase("order")
	var s: Vector3 = Items.get_def(o.what).part.size
	G.loose.spawn({"id": o.what, "n": 1}, Transform3D(Basis(Vector3.UP, float(shop.yaw)), G.vec(o.at) + Vector3(0, s.y * 0.5 + 0.05, 0)), Vector3.ZERO)
	return ""


## Заплатить остаток и отправить на судно или в лагерь.
func send(v: Dictionary, shop: Dictionary, to: Variant) -> String:
	var o: Dictionary = shop.order
	var items := [{"id": o.what, "n": 1}]
	var fee := G.folk.shops.fee(v, items, to)
	var no := _settle_up(v, shop, fee)
	if no != "":
		return no
	no = G.folk.shops.deliver(v, items, to)
	if no != "":
		var back: int = int(o.cost) - int(o.paid) + fee
		v.coins = int(v.coins) - back
		G.player.bag.gain({"id": "coin", "n": back})
		return no
	_hide(_r(o))
	shop.erase("order")
	return ""


func _settle_up(v: Dictionary, shop: Dictionary, extra: int) -> String:
	if not shop.has("order") or shop.order.st != "ready":
		return Lang.t("Заказ ещё не готов")
	var no := G.folk.shops.refuse(v, shop)
	if no != "":
		return no
	var n: int = int(shop.order.cost) - int(shop.order.paid) + extra
	if not G.player.bag.take("coin", n):
		return Lang.t("Не хватает монет: %d") % (n - G.player.bag.count("coin"))
	v.coins = int(v.coins) + n
	G.folk.shops._praise(v, n)
	G.snd.ui("coin")
	return ""


# --- слова и вид


static func when(o: Dictionary) -> String:
	var d := maxf(0.0, float(o.due) - G.sky.time)
	return Lang.t("осталось меньше суток") if d < 1.0 else Lang.t("осталось суток: %d") % ceili(d)


static func say(v: Dictionary, o: Dictionary) -> String:
	var what := Items.title(o.what)
	match str(o.st):
		"make":
			return Lang.t("%s: куют здесь, %s") % [what, when(o)]
		"wait", "way":
			var w: String = G.folk.villages.get(o.from, {}).get("name", "?")
			return (Lang.t("%s: везут из поселения %s, %s") if o.st == "way" else Lang.t("%s: готовят в поселении %s, %s")) % [what, w, when(o)]
		"roll":
			return Lang.t("%s: выкатывают к мастерской") % what
	return Lang.t("%s: готово, стоит у мастерской. Осталось заплатить %d. Ждут ещё %d сут.") % [what, int(o.cost) - int(o.paid), maxi(1, ceili(float(o.held) + HOLD - G.sky.time))]


func _show(v: Dictionary, shop: Dictionary, o: Dictionary) -> void:
	var r := _r(o)
	var on: bool = o.st == "ready" and G.vec(o.at).distance_to(G.player.global_position) < 110.0
	if not on:
		_hide(r)
	elif not is_instance_valid(r.get("node")):
		var n := Stand.new()
		n.v = v
		n.shop = shop
		G.folk.add_child(n)
		n.global_transform = Transform3D(Basis(Vector3.UP, float(shop.yaw)), G.vec(o.at))
		n.build(o.what)
		r.node = n


static func _hide(r: Dictionary) -> void:
	if is_instance_valid(r.get("node")):
		(r.node as Node).queue_free()
	r.erase("node")


## Готовый заказ у мастерской.
class Stand extends StaticBody3D:
	var v: Dictionary
	var shop: Dictionary

	func build(id: String) -> void:
		collision_layer = G.LAYER_LOOSE
		collision_mask = 0
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var s: Vector3 = Items.get_def(id).part.size
		var hold := Node3D.new()
		hold.position.y = s.y * 0.5
		add_child(hold)
		G.item_model({"id": id, "n": 1}, hold).physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = s
		cs.shape = b
		cs.position.y = s.y * 0.5
		add_child(cs)

	func hail(a: Acts) -> void:
		if not shop.has("order"):
			return
		var o: Dictionary = shop.order
		a.label = Bespoke.say(v, o)
		var no := G.folk.shops.refuse(v, shop)
		if no != "":
			a.label += "\n" + no
			return
		a.list.append(Acts.act(Lang.t("Заплатить %d и забрать") % (int(o.cost) - int(o.paid)), "coin", "put", 0.5, func() -> void:
			var bad := G.folk.shops.bespoke.collect(v, shop)
			G.say(bad if bad != "" else Lang.t("Забирай: стоит у мастерской"), "bad" if bad != "" else "ok")))
		a.list.append(Acts.act(Lang.t("Доставить..."), "@talk", "", 0.0, func() -> void: G.hud.open("shop", [v, int(o.i), "order"])))
