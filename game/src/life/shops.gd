class_name Shops
extends RefCounted
## Лавки: съестная, мастерская и лавка всякой всячины. Своих денег и отдельного рынка у них нет: монеты в казне деревни, цены от
## Market, товар приносят люди со склада. Лавочник стоит за прилавком днём, сданное сырьё жарит, печёт, куёт и плетёт сам, и
## готовое ложится на полку. Жители и люди игрока тоже ходят за покупками.
##
## Лавка лежит в v.shops: {k, size, at, yaw, shelf - что на прилавке, raw - сданное сырьё, job - что сейчас делают}.

const OPEN := 8.0
const LUNCH := 12.6
const BACK := 13.2
const CLOSE := 19.0
const NEAR := 60.0  # ближе - всё на глазах, дальше считаем числом
const HAND := 36.0  # столько приносят со склада за ходку, кг
const ROOM := 14  # разных вещей на полках
const DAILY := 1.0  # столько доброго имени в сутки можно наторговать
const TIDY := 11.0  # дальше от прилавка с неоплаченным - уже кража

static var KINDS: Dictionary = {"stall_food": ["food", 0], "stall_craft": ["craft", 0], "shop_food": ["food", 1], "shop_craft": ["craft", 1], "shop_goods": ["goods", 1], "store_big": ["goods", 2], "store_craft": ["craft", 2]}
static var NAME: Dictionary = Lang.deep({"food": "Съестная лавка", "craft": "Мастерская", "goods": "Лавка всякой всячины", "arms": "Мастерская: оружие"})
static var BIGNAME: Dictionary = Lang.deep({"food": "Большой съестной магазин", "craft": "Большая мастерская", "goods": "Большой магазин"})
const FIREWOOD: Array[String] = ["firewood", "stick", "charcoal", "coal"]
# Что варят и пекут, если у самой вещи не сказано: [из чего, что, сколько].
const COOK: Array = [[{"flour": 2}, "bread", 1], [{"grain": 3}, "bread", 1], [{"potato": 1, "carrot": 1, "cabbage": 1}, "soup", 2], [{"meat": 2, "salt": 1}, "meat_salted", 2], [{"rice": 2}, "porridge", 1], [{"berries": 3}, "jam", 1], [{"bucket": 1}, "bucket_water", 1]]
# Сколько готового держит мастер: вещь -> штук. Металл подставляется свой.
const KEEP: Dictionary = {
	"craft": {"arrow": 16, "rope": 6, "wedge": 8, "bow": 1, "axe_": 1, "pick_": 1, "shovel_": 1, "hammer_": 1, "knife_": 1, "spear_": 2, "saw_": 1, "hoe_": 1, "nails": 24, "leather": 3, "boots": 1, "coat_leather": 1, "gunpowder": 10, "bullet": 16, "bandage": 2, "paddle": 1, "rod": 1},
	"goods": {"cloth": 4, "candle": 6, "torch": 4, "sailcloth": 2, "rope": 4, "bale": 1, "crate": 1, "keg": 1, "bucket": 1, "lamp": 1, "pot": 2, "basket": 1, "hammock": 1, "map": 1}}

var bespoke := Bespoke.new()
var unpaid: Array = []  # взято в руки и не оплачено: {v, i, id, n, cost}
var _men: Dictionary = {}  # деревня -> {номер лавки: лавочник}
var _views: Dictionary = {}  # "деревня:номер" -> Shelf
var _t := 0.0
var _slow := 4.0


# --- что за лавка


static func kind_of(shop: Dictionary) -> String:
	return shop.k


static func title(v: Dictionary, shop: Dictionary) -> String:
	return "%s, %s" % [BIGNAME[shop.k] if int(shop.size) == 2 else NAME[shop.k], v.name]


static func frame(shop: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(shop.yaw)), G.vec(shop.at))


static func open_now() -> bool:
	var h := G.sky.hour()
	return h > OPEN and h < CLOSE and not (h > LUNCH and h < BACK)


## Берёт ли такая лавка такую вещь.
static func takes(k: String, id: String) -> bool:
	if id == "coin" or not Items.has(id) or Folk.price(id) <= 0 and not id in ["stick", "stone", "fiber", "bark"]:
		return false
	var d := Items.get_def(id)
	var c := str(d.get("c", ""))
	match k:
		"food":
			return d.has("food") or id in ["salt", "firewood", "charcoal", "stick", "bucket", "waterskin", "bowl"]
		"craft":
			return id.begins_with("ore_") or id.begins_with("ingot_") or id.begins_with("log") or c == "tool" or id in ["stick", "stone", "flint", "plank", "beam", "bark", "fiber", "rope", "coal", "charcoal", "hide", "leather", "feather", "bone", "resin", "clay", "sulfur", "saltpeter", "nails", "wedge", "arrow", "bow", "musket", "bullet", "gunpowder", "paddle", "rod", "cannon"]
		_:
			return c in ["home", "wear"] or Cargo.is_cargo(id) or id.begins_with("seed") or id.begins_with("paint") or id in ["cloth", "wool", "cotton", "flax", "thread", "rag", "wax", "fat", "glass", "shell", "beads", "crystal", "pot", "bowl", "bucket", "torch", "lantern", "lamp", "map", "book", "compass", "spyglass", "saddle", "sailcloth", "rope", "chain", "paper", "clay", "hide", "medicine", "bandage", "flask", "pan", "cauldron", "waterskin"] or Lamps.has(id)


## Годится ли вещь на прилавок: готовое, а не сырьё.
static func shows(k: String, id: String) -> bool:
	if not Items.has(id) or Folk.price(id) <= 0:
		return false
	var d := Items.get_def(id)
	match k:
		"food":
			return d.has("food") and not (d.get("raw", false) or id in ["grain", "flour", "dough", "fat", "meat_burnt"]) or id in ["bucket_water", "salt"]
		"craft":
			return str(d.get("c", "")) == "tool" and id != "brush" or id in ["arrow", "bow", "musket", "bullet", "gunpowder", "rope", "nails", "wedge", "leather", "boots", "coat_leather", "bandage", "paddle", "rod", "cannon", "stone"]
	return takes("goods", id) and not id in ["wool", "cotton", "flax", "fat", "wax", "clay", "hide"]


static func on_shelf(shop: Dictionary, id: String) -> int:
	return int((shop.shelf as Dictionary).get(id, 0))


## Что можно купить сейчас: [вещь, ...], дорогое последним.
static func sells(shop: Dictionary) -> Array:
	var out := (shop.shelf as Dictionary).keys().filter(func(id: String) -> bool: return on_shelf(shop, id) > 0)
	out.sort_custom(func(a: String, b: String) -> bool: return Folk.price(a) < Folk.price(b) if Folk.price(a) != Folk.price(b) else a < b)
	return out


## Цена с учётом того, что лежит на прилавке: чего много - дешевле.
static func ask(v: Dictionary, shop: Dictionary, id: String, n: int) -> int:
	return ceili(Bespoke.town(v, id) * n) if id in Bespoke.HEAVY else Market.ask(v, id, n, on_shelf(shop, id))


static func bid(v: Dictionary, shop: Dictionary, id: String, n: int) -> int:
	return Market.bid(v, id, n, on_shelf(shop, id) + int((shop.raw as Dictionary).get(id, 0)))


## Сколько ещё возьмут.
static func need(v: Dictionary, shop: Dictionary, id: String) -> int:
	if not takes(shop.k, id):
		return 0
	return clampi(maxi(Market.need(v, id), 12 if Folk.price(id) < 6 else 3) - int((shop.raw as Dictionary).get(id, 0)), 0, 200)


## Почему не торгуют. Пусто - можно.
func refuse(v: Dictionary, shop: Dictionary) -> String:
	if int(v.rep) < -20:
		return Lang.t("О тебе здесь говорят дурное. Торговать не станут, пока не загладишь вину")
	if G.folk.grudge.shuns(v):
		return G.folk.grudge.word(v)
	if not open_now():
		return Lang.t("Обед: лавочник вернётся к часу") if G.sky.hour() > LUNCH and G.sky.hour() < BACK else Lang.t("Закрыто. Лавка работает с восьми до семи вечера")
	return "" if keeper(v, shop) != null else Lang.t("Лавочник отошёл, сейчас вернётся")


func keeper(v: Dictionary, shop: Dictionary) -> Person:
	var q: Variant = (_men.get(v.id, {}) as Dictionary).get((v.shops as Array).find(shop))
	return q if is_instance_valid(q) and (q as Person).brain is Vendor and ((q as Person).brain as Vendor).here else null


## Смотрит на прилавок, а за ним стоит лавочник: торгуют и так. На склоне покупатель ниже прилавка, и самого лавочника ему загораживает доска.
func across(a: Acts, at: Vector3) -> void:
	var p := G.player
	for men: Dictionary in _men.values():
		for q: Variant in men.values():
			if not is_instance_valid(q) or not (q as Person).brain is Vendor or not ((q as Person).brain as Vendor).here:
				continue
			var way := ((q as Person).global_position - p.global_position) * Vector3(1, 0, 1)
			if way.length() > 3.2 or absf((q as Person).global_position.y - p.global_position.y) > 1.6 or G.flat(at).distance_to(G.flat((q as Person).global_position)) > 2.0:
				continue
			if way.normalized().dot((p.look() * Vector3(1, 0, 1)).normalized()) < 0.9:
				continue
			a.label = (q as Person).brain.label(q)
			(q as Person).brain.options(a, q)
			return


# --- стройка


## Какую лавку пора ставить этой деревне. Они идут вне общей очереди и порядка домов не сдвигают.
static func next(v: Dictionary) -> String:
	if v.get("wild", false) and (v.done as Array).size() < 9:
		return ""
	var d: Array = v.done
	var n := d.filter(func(k: String) -> bool: return not KINDS.has(k) and not Folk.FLEET.has(k)).size()
	if d.is_empty() or KINDS.has(d[-1]):
		return ""  # две подряд не ставят
	for q: Array in [["stall_food", 6, 4], ["stall_craft", 11, 5], ["shop_food", 15, 7], ["shop_craft", 18, 8], ["shop_goods", 24, 9]]:
		if n >= q[1] and int(v.pop) >= q[2] and not d.has(q[0]):
			return q[0]
	if v.get("city", false) and not v.style in ["tent", "stilt"]:
		if n >= 50 and not d.has("store_big"):
			return "store_big"
		if n >= 56 and not d.has("store_craft"):
			return "store_craft"
	return ""


## Лавку заложили: записать, где она.
static func found(v: Dictionary, k: String, t: Transform3D, yaw: float) -> void:
	(v.get_or_add("shops", []) as Array).append({"k": KINDS[k][0], "size": KINDS[k][1], "at": G.arr(t.origin), "yaw": yaw, "shelf": {}, "raw": {}, "last": Ages.now()})


static func stands(v: Dictionary, shop: Dictionary) -> bool:
	var at := G.vec(shop.at)
	if not (v.queue as Array).is_empty() and v.has("site") and G.flat(v.site).distance_to(G.flat(at)) < 3.0:
		return false
	return G.build.structure.near(at + Vector3(0, 1.0, 0), 4.0).size() > (7 if int(shop.size) == 0 else 20)


# --- дела


func tick(dt: float) -> void:
	_theft()
	bespoke.tick(dt)
	_t -= dt
	_slow -= dt
	if _t > 0.0:
		return
	if _caught_up():
		return  # прожитое без игрока считают по лавке за кадр: у города их полдюжины, и разом это был рывок
	_t = 1.0
	var me := G.player.global_position
	var came := false
	for id: String in _men.keys():
		if not G.folk._live.has(id) or G.folk.villages[id].has("empty"):
			for q: Variant in (_men[id] as Dictionary).values():
				Tavern._drop(q)
			_men.erase(id)
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if v.has("empty") or not v.has("shops"):
			continue
		for i in (v.shops as Array).size():
			var shop: Dictionary = v.shops[i]
			if not stands(v, shop):
				continue
			shop.last = G.sky.time
			if not came and _man(v, i, shop):
				came = true  # лавочники выходят по одному, остальные - через миг
				_t = 0.05
			_show(v, i, shop, me)
			_wheel(v, shop)
			if _slow < 0.0 and open_now():
				_errand(v, shop)
	if _slow < 0.0:
		_slow = 9.0
	for k: String in _views.keys():
		var w: Variant = _views[k]
		if not is_instance_valid(w) or (w as Shelf).global_position.distance_to(me) > NEAR + 20.0:
			if is_instance_valid(w):
				(w as Node).queue_free()
			_views.erase(k)


## Долго не видели или проспали ночь: прожитое считаем числом. Пока мы здесь, всё делают руками. Правда - одну лавку сейчас сочли.
func _caught_up() -> bool:
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if v.has("empty") or not v.has("shops"):
			continue
		for shop: Dictionary in v.shops:
			var away := G.sky.time - float(shop.get("last", 0.0))
			if away > 0.35 and stands(v, shop):
				settle(v, shop, away)
				return true
	return false


## Прожить без игрока: сырьё пошло в дело, со склада подвезли, что-то раскупили.
func settle(v: Dictionary, shop: Dictionary, days: float) -> void:
	shop.last = G.sky.time
	if shop.has("job"):
		_done(shop)
	for n in mini(int(days * 14.0), 40):
		var j := pick_job(v, shop)
		if j.is_empty():
			break
		_begin(shop, j)
		_done(shop)
	for id: String in (shop.shelf as Dictionary).keys():
		shop.shelf[id] = maxi(0, int(shop.shelf[id]) - G.rng.randi() % (1 + mini(3, int(days * 2.0))))
		if int(shop.shelf[id]) == 0:
			shop.shelf.erase(id)
	for n in ROOM:
		var id := _lack(v, shop)
		if id == "":
			break
		var k := _load(v, id)
		v.stock[id] = Market.have(v, id) - k
		shop.shelf[id] = on_shelf(shop, id) + k


## Чего из складского ещё нет на прилавке.
static func _lack(v: Dictionary, shop: Dictionary) -> String:
	if (shop.shelf as Dictionary).size() >= ROOM:
		return ""
	var best := ""
	for id: String in v.stock:
		if id in Bespoke.HEAVY and not v.get("city", false):
			continue  # в деревне тяжёлое делают только на заказ
		if Market.have(v, id) > 1 and shows(shop.k, id) and on_shelf(shop, id) < 2 and (best == "" or on_shelf(shop, id) < on_shelf(shop, best) or on_shelf(shop, id) == on_shelf(shop, best) and hash([id, G.sky.day()]) < hash([best, G.sky.day()])):
			best = id
	return best


## Сколько берут со склада за раз: половину, но не больше, чем унести.
static func _load(v: Dictionary, id: String) -> int:
	return clampi(mini(ceili(Market.have(v, id) * 0.5), int(HAND / maxf(0.05, Items.weight({"id": id, "n": 1})))), 1, 24)


# --- мастерство


## За что взяться: {need, out, n, how}. Пусто - не из чего или всего хватает.
static func pick_job(v: Dictionary, shop: Dictionary) -> Dictionary:
	var raw: Dictionary = shop.raw
	if shop.k == "food":
		for q: Array in COOK:
			if on_shelf(shop, q[1]) < 12 and (q[0] as Dictionary).keys().all(func(id: String) -> bool: return int(raw.get(id, 0)) >= int(q[0][id])):
				return {"need": q[0], "out": q[1], "n": q[2], "how": "cook"}
		for id: String in raw:
			var heat: Array = Items.get_def(id).get("heat", [])
			if int(raw[id]) > 0 and not heat.is_empty() and on_shelf(shop, heat[0].to) < 20:
				var n := mini(3, int(raw[id]))
				return {"need": {id: n}, "out": heat[0].to, "n": n, "how": "cook"}
		return {}
	var metal: String = Items.METALS.keys()[clampi(Folk.tier(v), 0, 4)]
	for k: String in KEEP[shop.k]:
		var id := k + metal if k.ends_with("_") else k
		if not Items.has(id) or on_shelf(shop, id) + Market.have(v, id) >= int(KEEP[shop.k][k]) or id in ["gunpowder", "bullet"] and not Bespoke.smith(v):
			continue
		for r: Dictionary in Recipes.of(id):
			if (r.need as Dictionary).keys().all(func(e: String) -> bool: return int(raw.get(e, 0)) >= int(r.need[e])):
				return {"need": r.need, "out": id, "n": int(r.n), "how": "forge" if id.begins_with("ingot") or id.contains("_") and metal != "stone" else "build"}
	# В городе пушки стоят готовые: льют их не чаще раза в двое суток и больше двух не держат.
	if v.get("city", false) and int(shop.size) > 0 and on_shelf(shop, "cannon") < 2 and G.sky.time - float(shop.get("cast", -9.0)) > 2.0:
		return {"need": {}, "out": "cannon", "n": 1, "how": "forge"}
	return {}


static func _begin(shop: Dictionary, j: Dictionary) -> void:
	for id: String in j.need:
		shop.raw[id] = int(shop.raw[id]) - int(j.need[id])
		if int(shop.raw[id]) <= 0:
			shop.raw.erase(id)
	shop.job = {"out": j.out, "n": j.n, "how": j.how}
	if j.out == "cannon":
		shop.cast = G.sky.time


static func _done(shop: Dictionary) -> void:
	var j: Dictionary = shop.job
	shop.shelf[j.out] = on_shelf(shop, j.out) + int(j.n)
	shop.erase("job")


# --- сделки


## Купить у лавки n штук. pick - товар уже в руках. Возвращает причину отказа.
func buy(v: Dictionary, shop: Dictionary, id: String, n: int) -> String:
	return deal(v, shop, {id: n}, {})


func sell(v: Dictionary, shop: Dictionary, id: String, n: int) -> String:
	return deal(v, shop, {}, {id: n})


## Обмен: get - что берут с прилавка, give - что сдают. Разница монетами. hand - отдать в руки сразу, иначе товар ждёт доставки.
## purse - платит казна отряда: сдают из общего запаса, вырученное туда же, а купленное общее и ждёт доставки.
func deal(v: Dictionary, shop: Dictionary, get: Dictionary, give: Dictionary, hand := true, extra := 0, purse: Squad = null) -> String:
	var no := refuse(v, shop)
	if no != "":
		return no
	var bag := G.player.bag
	if purse and hand and not get.is_empty():
		return Lang.t("Куплено на казну - значит, общее. Себе не забрать: закажи доставку в лагерь или на судно")
	var sum := {"buy": extra, "sell": 0}
	for id: String in get:
		if int(get[id]) > on_shelf(shop, id):
			return Lang.t("Столько на прилавке нет: %s") % Lang.low(Items.title(id))
		sum.buy += ask(v, shop, id, int(get[id]))
	for id: String in give:
		if int(give[id]) > (purse.count(id) if purse else bag.count(id)) or int(give[id]) > need(v, shop, id):
			return Lang.t("Столько не возьмём: %s") % Lang.low(Items.title(id))
		sum.sell += bid(v, shop, id, int(give[id]))
	var net: int = sum.buy - sum.sell
	if net > 0 and Errand.coins(purse) < net:
		return Lang.t("Не хватает монет: %d") % (net - Errand.coins(purse))
	if net < 0 and int(v.coins) < -net:
		return Lang.t("Столько монет в казне нет, только %d. Возьми разницу товаром") % int(v.coins)
	for id: String in give:
		if purse:
			purse.store[id] = purse.count(id) - int(give[id])
		else:
			bag.take(id, int(give[id]))
		shop.raw[id] = int(shop.raw.get(id, 0)) + int(give[id])
		G.folk.grudge.traded(v, id, bid(v, shop, id, int(give[id])))
	if net > 0:
		Errand.pay(purse, net)
	elif net < 0:
		Errand.gain(purse, -net)
	v.coins = int(v.coins) + net
	for id: String in get:
		shop.shelf[id] = on_shelf(shop, id) - int(get[id])
		if int(shop.shelf[id]) <= 0:
			shop.shelf.erase(id)
		G.folk.grudge.traded(v, id, ask(v, shop, id, int(get[id])))
		if hand and id in Bespoke.HEAVY:
			_set_out(v, shop, id, int(get[id]))
		elif hand:
			bag.gain({"id": id, "n": int(get[id])})
	_praise(v, sum.buy + sum.sell)
	G.snd.ui("coin", -4.0)
	var q := keeper(v, shop)
	if q and hand and not get.is_empty():
		(q.brain as Vendor).hand_over(q)
	return ""


## Тяжёлое в руки не подать: выкатывают к мастерской. Купленное ждёт в записи лавки, пока его не прикатят.
func _set_out(v: Dictionary, shop: Dictionary, id: String, n: int) -> void:
	for i in n:
		(shop.get_or_add("out", []) as Array).append([id, i])
	_wheel(v, shop)
	if shop.has("out"):
		G.say(Lang.t("%s: сейчас выкатят к мастерской") % Items.title(id), "ok")


var _wheels := {}  # лавка -> {q, late}: кто катит и сколько ещё ждать свободного человека


## Катит свободный житель, на глазах - только руками. Бросил на полдороге - возьмётся другой.
func _wheel(v: Dictionary, shop: Dictionary) -> void:
	if not shop.has("out"):
		return
	var key := "%s %s" % [v.id, shop.at]
	var r: Dictionary = _wheels.get_or_add(key, {"q": null, "late": G.sky.time + 0.1})
	if is_instance_valid(r.q) and (r.q as Person)._steps.any(func(e: Dictionary) -> bool: return e.get("wheel", "") == key):
		return
	var id: String = shop.out[0][0]
	var s: Vector3 = Items.get_def(id).part.size
	var at := Bespoke._yard(shop, s) + Shops.frame(shop).basis.z * -1.9 * int(shop.out[0][1])
	at.y = G.world.top(at.x, at.z)
	var put := func() -> void:
		(shop.out as Array).pop_front()
		if (shop.out as Array).is_empty():
			shop.erase("out")
		_wheels.erase(key)
		G.loose.spawn({"id": id, "n": 1}, Transform3D(Basis(Vector3.UP, float(shop.yaw)), at + Vector3(0, s.y * 0.5 + 0.05, 0)), Vector3.ZERO)
		G.snd.at("metal", at, -4.0)
		G.say(Lang.t("%s: стоит у мастерской, забирай") % Items.title(id), "ok")
	var from: Vector3 = Shops.frame(shop) * (ShopPlan.spots(int(shop.size)).door as Vector3)
	var q: Person = null
	for w: Person in Freight.idlers(v):
		if q == null or w.global_position.distance_to(from) < q.global_position.distance_to(from):
			q = w
	if q == null:
		if G.sky.time > float(r.late) and Rim.hidden(at):
			put.call()
		return
	r.q = q
	var side := at + (from - at).normalized() * 1.25
	q.assign([{"go": from, "r": 1.4, "do": "lift", "t": 1.6, "face": from, "carry": "", "wait": 60.0, "fn": Callable(), "wheel": key},
		{"go": side, "r": 0.7, "do": "drop", "t": 1.0, "face": at, "carry": "cannon" if id == "cannon" else Wares.look(id, 0), "wait": 120.0, "fn": put, "wheel": key}])


## Добрый покупатель - тоже знакомство: по крохам и не больше очка в сутки.
func _praise(v: Dictionary, sum: int) -> void:
	if sum < 10:
		return
	var day: Array = v.get("shopped", [G.sky.day(), 0.0])
	if int(day[0]) != G.sky.day():
		day = [G.sky.day(), 0.0]
	var k := minf(clampf(sum / 100.0, 0.2, 0.5), DAILY - float(day[1]))
	if k > 0.0:
		G.folk.thanks(v, k)
		day[1] = float(day[1]) + k
	v.shopped = day


## Отвезти купленное. to - судно, {"camp": отряд} или {"p": место}; pack - bale, barrel, chest. Пусто - взялись, иначе причина.
func deliver(v: Dictionary, items: Array, to: Variant, pack := "bale", common := false) -> String:
	return Parcel.send(v, {}, items, to, pack, common)


## Во что обойдётся доставка.
func fee(v: Dictionary, items: Array, to: Variant, pack := "bale") -> int:
	return Parcel.fee(v, items, to, pack)


# --- взял в руки


## Взять с прилавка рассмотреть: заплатить можно, пока не ушёл.
func take(v: Dictionary, i: int, id: String) -> void:
	var shop: Dictionary = v.shops[i]
	if on_shelf(shop, id) <= 0:
		return
	var cost := ask(v, shop, id, 1)
	shop.shelf[id] = on_shelf(shop, id) - 1
	if int(shop.shelf[id]) <= 0:
		shop.shelf.erase(id)
	G.player.bag.gain({"id": id, "n": 1})
	unpaid.append({"v": v.id, "i": i, "id": id, "n": 1, "cost": cost})
	var q := keeper(v, shop)
	if q:
		G.say(Lang.t("%s: смотри, смотри. С тебя %d монет, если берёшь") % [q.pname, cost])


func debt(v: Dictionary, i: int) -> int:
	var n := 0
	for e: Dictionary in unpaid:
		n += int(e.cost) if e.v == v.id and int(e.i) == i else 0
	return n


func pay(v: Dictionary, i: int) -> void:
	var n := debt(v, i)
	if not G.player.bag.take("coin", n):
		G.say(Lang.t("Не хватает монет: %d") % (n - G.player.bag.count("coin")), "bad")
		return
	v.coins = int(v.coins) + n
	unpaid = unpaid.filter(func(e: Dictionary) -> bool: return e.v != v.id or int(e.i) != i)
	_praise(v, n)
	G.snd.ui("coin")


func put_back(v: Dictionary, i: int) -> void:
	for e: Dictionary in unpaid.duplicate():
		if e.v == v.id and int(e.i) == i and G.player.bag.take(e.id, int(e.n)):
			var shop: Dictionary = v.shops[i]
			shop.shelf[e.id] = on_shelf(shop, e.id) + int(e.n)
			unpaid.erase(e)


## Унёс и не заплатил.
func _theft() -> void:
	if unpaid.is_empty():
		return
	var me := G.player.global_position
	var lost := {}
	for e: Dictionary in unpaid.duplicate():
		var v: Dictionary = G.folk.villages.get(e.v, {})
		if v.is_empty() or int(e.i) >= (v.get("shops", []) as Array).size():
			unpaid.erase(e)
			continue
		if G.vec(v.shops[int(e.i)].at).distance_to(me) < TIDY + 3.0 * float(v.shops[int(e.i)].size):
			continue
		unpaid.erase(e)
		var q: Dictionary = lost.get_or_add(e.v, {"cost": 0, "things": {}, "at": G.vec(v.shops[int(e.i)].at)})
		q.cost += int(e.cost)
		q.things[e.id] = int(q.things.get(e.id, 0)) + int(e.n)
	for id: String in lost:
		G.say(Lang.t("Ты ушёл, не заплатив: %d монет") % lost[id].cost, "bad")
		G.folk.gossip.spoil(lost[id].at, "steal", clampi(2 + int(lost[id].cost) / 12, 2, 12), {"things": lost[id].things, "cost": lost[id].cost})


# --- люди


## Лавочник: один и тот же человек. Утром идёт из дома, вечером домой; игрок только подошёл к деревне - он уже на месте.
func _man(v: Dictionary, i: int, shop: Dictionary) -> bool:
	var men: Dictionary = _men.get_or_add(v.id, {})
	var h := G.sky.hour()
	var want := h > OPEN - 0.35 and h < CLOSE
	var q: Variant = men.get(i)
	if is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Vendor:
		((q as Person).brain as Vendor).closing = not want
		return false
	men.erase(i)
	if not want or G.sky.time < float(shop.get("shut", -1.0)):
		return false
	var t := frame(shop)
	var b := Vendor.new()
	b.house = self
	b.v = v
	b.i = i
	var seat: Vector3 = t * (ShopPlan.spots(int(shop.size)).at as Vector3)
	var home := _home(v, i)
	b.home = home
	var far := seat.distance_to(G.player.global_position) > 34.0 and Rim.hidden(seat)  # не на глазах - уже за прилавком, а то выходит из дома
	var p := Brain.spawn(v, 80 + i, {"food": "farmer", "craft": "smith", "goods": "trader"}[shop.k], seat if far else home, b)
	if far:
		b.sit(p)
	men[i] = p
	return true


## Где живёт лавочник: крыльцо одного из домов.
static func _home(v: Dictionary, i: int) -> Vector3:
	var list := G.folk.dwellings(v)
	if list.is_empty():
		return v.fire
	var d: Vector3 = list[(i * 3 + 1) % list.size()]
	var out := d + ((v.fire as Vector3) - d).normalized() * Vector3(1, 0, 1) * 3.6
	# У большого дома в стольких шагах от середины ещё стена: ждут его у порога, а то лавочник так и ломился бы внутрь.
	var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
	if not g.is_empty():
		var way: PackedVector3Array = g.way
		out = way[-1] - (g.f as Transform3D).basis.z * 0.6
	for r: Array in Route.yards(v, out):
		out = Route.outside(r, out, 0.9)
	out.y = G.world.top(out.x, out.z)
	return out


## Сколько этого несут сейчас со склада на прилавки: ни там, ни там его уже и ещё нет.
static func carried(v: Dictionary, id: String) -> int:
	var n := 0
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and is_same(q.village, v):
			for s: Dictionary in q._steps:
				if s.has("has"):
					n += int(s.has[1]) if s.has[0] == id else 0
					break
	return n


## Кто-то идёт за покупками, кто-то несёт своё на продажу, кто-то подносит товар со склада. Всё своими ногами.
func _errand(v: Dictionary, shop: Dictionary) -> void:
	var t := frame(shop)
	var S := ShopPlan.spots(int(shop.size))
	var free := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.village == v and not q.guest and not q.kid and not q.dead and q.brain == null and q._steps.is_empty() and q._talk <= 0.0 and q.state != "sleep")
	var crew: Variant = v.get("crew")
	if is_instance_valid(crew):
		free = free.filter(func(q: Person) -> bool: return not (crew as Crew).lays(q))  # кто строит, за покупками пойдёт после
	if free.is_empty():
		return
	var q: Person = free[G.rng.randi() % free.size()]
	var front: Vector3 = t * ((S.door if int(shop.size) == 2 else S.front) as Vector3)
	front.y = G.world.top(front.x, front.z)
	var face: Vector3 = t * (S.at as Vector3)
	var id := _lack(v, shop)
	if id != "" and G.rng.randf() < 0.6:
		var n := _load(v, id)
		v.stock[id] = Market.have(v, id) - n
		var from := Beach.store(v)
		var back := func() -> void: v.stock[id] = Market.have(v, id) + n
		var look := Wares.look(id, 0)
		q.assign([{"go": from, "r": 1.2, "do": "lift", "t": 1.6, "face": from, "carry": "", "fn": Callable(), "undo": back, "has": [id, n]},
			{"go": front, "r": 1.0, "do": "drop", "t": 1.2, "face": face, "carry": look, "undo": back, "has": [id, n], "fn": func() -> void: shop.shelf[id] = on_shelf(shop, id) + n}])
		return
	if G.rng.randf() > 0.35 or int(v.get("bought_day", -1)) == G.sky.day() * 100 + int(G.sky.hour()):
		return
	v.bought_day = G.sky.day() * 100 + int(G.sky.hour())
	customer(v, shop, q, front, face)


## Покупатель: подошёл, выбрал, унёс домой. Охотник и земледелец сперва сдают своё.
func customer(v: Dictionary, shop: Dictionary, q: Person, front: Vector3, face: Vector3) -> void:
	var give := ""
	if shop.k == "food" and q.role in ["hunter", "farmer", "fisher"]:
		give = {"hunter": "meat", "farmer": "grain", "fisher": "fish_perch"}[q.role]
	elif shop.k == "craft" and q.role in ["builder", "hunter"]:
		give = {"builder": "stick", "hunter": "hide"}[q.role]
	var steps := [{"go": front, "r": 0.9, "do": "idle", "t": 3.5, "face": face, "carry": Wares.look(give, 0) if give != "" else "", "fn": func() -> void:
		if give != "":
			var k := 3
			shop.raw[give] = int(shop.raw.get(give, 0)) + k
			v.coins = maxi(0, int(v.coins) - bid(v, shop, give, k))}]
	if not sells(shop).is_empty():
		var home := q.home
		var out := home + (front - home).normalized() * Vector3(1, 0, 1) * 3.4
		out.y = G.world.top(out.x, out.z)
		var last := {"go": out, "r": 1.4, "do": "idle", "t": 0.8, "face": home, "carry": "", "fn": Callable()}
		steps.append({"go": front, "r": 1.2, "do": "idle", "t": 2.0, "face": face, "carry": "", "fn": func() -> void:
			# Берёт из того, что лежит на прилавке, а пуст прилавок - уходит с пустыми руками.
			var list := sells(shop).filter(func(o: String) -> bool: return on_shelf(shop, o) > 0)
			if list.is_empty():
				return
			var id: String = list[G.rng.randi() % mini(list.size(), 4)]
			v.coins = int(v.coins) + ask(v, shop, id, 1)
			shop.shelf[id] = on_shelf(shop, id) - 1
			if int(shop.shelf[id]) <= 0:
				shop.shelf.erase(id)
			last.do = "drop"
			last.carry = Wares.look(id, 0)
			if G.player.global_position.distance_to(front) < 14.0:
				G.snd.at("coin", front, -10.0)})
		steps.append(last)
	q.assign(steps)


## Люди игрока рядом с лавкой: проголодался - купил хлеба из своей доли, кончилась снасть - взял верёвку. Монеты из общего запаса.
func mate_buys(s: Squad, m: Dictionary, q: Person) -> bool:
	var v := G.folk.at(q.global_position, NEAR)
	if v.is_empty() or not v.has("shops") or s.count("coin") < 4 or not open_now():
		return false
	for shop: Dictionary in v.shops:
		var want := ""
		for id: String in sells(shop):
			if shop.k == "food" and id in Squad.EAT and G.sky.time - float(m.fed) > Squad.MEAL or str(m.get("lack", "")) == id:
				want = id
				break
		if want == "" or keeper(v, shop) == null:
			continue
		var t := frame(shop)
		var S := ShopPlan.spots(int(shop.size))
		var front: Vector3 = t * ((S.door if int(shop.size) == 2 else S.front) as Vector3)
		front.y = G.world.top(front.x, front.z)
		q._steps = [{"go": front, "r": 1.0, "do": "idle", "t": 2.6, "face": t * (S.at as Vector3), "carry": "", "fn": func() -> void:
			var cost := ask(v, shop, want, 1)
			if on_shelf(shop, want) > 0 and s.spend({"coin": cost}):
				shop.shelf[want] = on_shelf(shop, want) - 1
				if int(shop.shelf[want]) <= 0:
					shop.shelf.erase(want)
				v.coins = int(v.coins) + cost
				if shop.k == "food":
					m.fed = G.sky.time
				else:
					s.add(want, 1)}]
		q._on = false
		q._left = 0.0
		return true
	return false


# --- вид


func _show(v: Dictionary, i: int, shop: Dictionary, me: Vector3) -> void:
	var key := "%s:%d" % [v.id, i]
	if G.vec(shop.at).distance_to(me) > NEAR:
		return
	var w: Variant = _views.get(key)
	if not is_instance_valid(w):
		w = Shelf.new()
		(w as Shelf).v = v
		(w as Shelf).i = i
		G.folk.add_child(w)
		(w as Shelf).global_transform = frame(shop)
		_views[key] = w
	(w as Shelf).lay(shop)


func save() -> Array:
	return unpaid


func restore(a: Array) -> void:
	unpaid = a
	_men.clear()
	_views.clear()


## Товар на прилавке и полках: настоящие вещи, каждую можно рассмотреть, купить или взять в руки.
class Shelf extends Node3D:
	var v: Dictionary
	var i := 0
	var _sign := 0

	func _init() -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	func lay(shop: Dictionary) -> void:
		var list := Shops.sells(shop)
		# В большом магазине на верхней полке лежит запас того, чего много: зал не пустует.
		var more: Array = ShopPlan.spots(int(shop.size)).get("more", [])
		var many := list.filter(func(id: String) -> bool: return Shops.on_shelf(shop, id) >= 3 and not id in Bespoke.HEAVY) if not more.is_empty() else []
		var now := hash([list, many, list.map(func(id: String) -> int: return mini(3, Shops.on_shelf(shop, id)))])
		if now == _sign:
			return
		_sign = now
		for c in get_children():
			c.queue_free()
		var at: Array = ShopPlan.spots(int(shop.size)).shelf
		for k in mini(list.size(), at.size()):
			var w := Good.new()
			w.shelf = self
			w.id = list[list.size() - 1 - k]
			add_child(w)
			w.position = at[k]
			w.build(k)
		for k in mini(more.size(), many.size() * 3):
			var w := Good.new()
			w.shelf = self
			w.id = many[k % many.size()]
			add_child(w)
			w.position = more[k]
			w.build(k + 2)


## Одна вещь на прилавке.
class Good extends StaticBody3D:
	var shelf: Shelf
	var id := ""

	func _model(to: Node3D) -> MeshInstance3D:
		var m := G.item_model({"id": id, "n": 1}, to)
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		m.visibility_range_end = 30.0  # мелочь на полке издали не видна, а рисовать её стоит столько же
		for c in m.get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).visibility_range_end = 30.0
		return m

	func build(k: int) -> void:
		collision_layer = G.LAYER_LOOSE
		collision_mask = 0
		var hold := Node3D.new()
		add_child(hold)
		var m := _model(hold)
		var box := m.transform * m.get_aabb()
		for c in m.get_children():
			if c is MeshInstance3D:
				box = box.merge(m.transform * ((c as MeshInstance3D).transform * (c as MeshInstance3D).get_aabb()))
		# Длинное кладут вдоль прилавка, крупное показывают уменьшенным: образец.
		if box.size.y > maxf(box.size.x, box.size.z) * 1.6:
			hold.rotation.z = PI * 0.5
			box = Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO) * box
		elif box.size.z > box.size.x * 1.4:
			hold.rotation.y = PI * 0.5
			box = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO) * box
		var z := minf(1.0, minf(0.52 / maxf(0.01, maxf(box.size.x, box.size.z)), 0.42 / maxf(0.01, box.size.y)))
		hold.scale = Vector3.ONE * z
		var c := box.get_center() * z
		hold.position = -Vector3(c.x, box.position.y * z, c.z)
		# Мелочь лежит горкой по две-три штуки, иначе её на прилавке не разглядеть. Осталась одна - одна и лежит.
		var wide := box.size.x * z
		var n := mini(3, Shops.on_shelf(shelf.v.shops[shelf.i], id))
		if n > 1 and wide < 0.26 and box.size.z * z < 0.30:
			for e in n - 1:
				# Лепим заново: копируя узел, движок спрашивает видеосервер о каждой настройке и всякий раз ждёт конца кадра.
				var twin := Node3D.new()
				twin.transform = hold.transform
				_model(twin)
				var side := 1.0 if e == 0 else -1.0
				twin.position += Vector3(side * (wide + 0.03), 0, 0.03 * (e - 0.5))
				add_child(twin)
			wide = wide * n + 0.06
		rotation.y = [0.12, -0.18, 0.05, 0.22, -0.1][k % 5]
		var cs := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = Vector3(wide, box.size.y * z, box.size.z * z).max(Vector3(0.18, 0.14, 0.18))
		cs.shape = s
		cs.position.y = s.size.y * 0.5
		add_child(cs)

	func hail(a: Acts) -> void:
		var v := shelf.v
		var shop: Dictionary = v.shops[shelf.i]
		var S := G.folk.shops
		var n := Shops.on_shelf(shop, id)
		if n <= 0:
			return
		var cost := Shops.ask(v, shop, id, 1)
		a.label = Lang.t("%s ×%d, %d монет за штуку") % [Items.title(id), n, cost]
		var no := S.refuse(v, shop)
		if no == "":
			a.list.append(Acts.act(Lang.t("Купить: %d монет") % cost, id, "take", 0.4, func() -> void:
				var bad := S.buy(v, shop, id, 1)
				if bad != "":
					G.say(bad, "bad")))
			a.list.append(Acts.act(Lang.t("Весь товар"), "@talk", "", 0.0, func() -> void: G.hud.open("shop", [v, shelf.i])))
			if id in Bespoke.HEAVY:
				return
		else:
			a.label += "\n" + no
		a.list.append(Rank.low(Acts.act(Lang.t("Взять в руки"), "@hand", "take", 0.35, func() -> void: S.take(v, shelf.i, id))))


## Лавочник. Днём за прилавком, сырьё несёт к печи или верстаку и возвращается с готовым; обедает; вечером идёт домой.
class Vendor extends Brain:
	var house: Shops
	var v: Dictionary
	var i := 0
	var home := Vector3.ZERO
	var closing := false
	var here := false  # за прилавком
	var _way: Array = []  # дорожка внутри лавки, в мире
	var _in := false
	var _work := 0.0
	var _busy := false
	var _hello := 0.0
	var _seek := 0.0  # когда снова искать дело
	var _give := 0.0
	var _out := false
	var _late := 0.0
	var _level := 0.0
	var _dined := -1

	func _shop() -> Dictionary:
		return v.shops[i]

	## Палатка стоит на улице без пола, а земля под ней неровная: идёт и стоит по ней, а не по чертежу.
	func _soles(p: Vector3) -> Vector3:
		if int(_shop().size) > 0:
			return p
		var y := Boarding.sole(p)
		return Vector3(p.x, y, p.z) if absf(y - p.y) < 0.6 else p

	func _t() -> Transform3D:
		return Shops.frame(_shop())

	func _s() -> Dictionary:
		return ShopPlan.spots(int(_shop().size))

	func label(q: Person) -> String:
		var s := "%s, %s\n%s" % [q.pname, Lang.t("лавочница") if q.woman else Lang.t("лавочник"), Shops.title(v, _shop())]
		return s

	## Игрок только пришёл в деревню: лавочник уже на месте.
	func sit(q: Person) -> void:
		_in = true
		here = true
		q.global_position = _soles(_t() * (_s().at as Vector3))
		q.reset_physics_interpolation()

	func hand_over(q: Person) -> void:
		_give = 1.2
		q._work = 0.0

	func options(a: Acts, q: Person) -> bool:
		var S := G.folk.shops
		var shop := _shop()
		var n := S.debt(v, i)
		if n > 0:
			a.list.append(Acts.act(Lang.t("Заплатить: %d монет") % n, "coin", "put", 0.4, func() -> void: S.pay(v, i)))
			a.list.append(Acts.act(Lang.t("Вернуть на прилавок"), "@hand", "put", 0.4, func() -> void: S.put_back(v, i)))
		var no := S.refuse(v, shop)
		if no == "":
			a.list.append(Acts.act(Lang.t("Торговать"), "coin", "", 0.0, func() -> void: G.hud.open("shop", [v, i])))
		else:
			a.label += "\n" + no
		a.list.append(Acts.act(Lang.t("Поговорить"), "@talk", "", 0.0, func() -> void: G.hud.open("talk", q)))
		return true

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			G.folk.gossip.bad(v, "hit", 15)
			closing = true
			_shop().shut = G.sky.time + 0.4  # в этот день уже не откроет
			_leave(q)

	func _leave(_q: Person) -> void:
		here = false
		_out = true
		_way = []

	## Идёт по своей лавке: по точкам, дверь открывает и закрывает.
	func _step(q: Person, dt: float, sp: float) -> bool:
		if _way.is_empty():
			q.stroll = 0.0
			return false
		# На дорожке у входа стоит игрок: лавочник обходит его, а не ждёт, пока тот уступит место.
		if _way.size() > 1 and G.flat(G.player.global_position).distance_to(G.flat(_way[0])) < 0.95 and G.flat(q.global_position).distance_to(G.flat(_way[0])) < 1.2:
			_way.pop_front()
		var to: Vector3 = _soles(_way[0]) - q.global_position
		var door := Doorway._door(_t().origin) if int(_shop().size) > 0 else null
		if door and door.xf.origin.distance_to(q.global_position) < 1.5:
			Doorway.swing(door.id, G.flat(door.xf.origin).distance_to(G.flat(q.global_position)) < 1.15 or to.dot(door.xf.origin - q.global_position) > 0.0)
		if to.length() <= sp * dt:
			q.global_position = _soles(_way.pop_front())
		else:
			q.global_position = _soles(q.global_position + to.normalized() * sp * dt)
			if G.flat(to).length() > 0.05:
				q._yaw = lerp_angle(q._yaw, atan2(-to.x, -to.z), 1.0 - exp(-dt * 8.0))
		q.velocity = Vector3.ZERO
		q.stroll = sp
		q.state = "walk"
		return true

	func _look_at(q: Person, p: Vector3, dt: float) -> void:
		var d := Brain.to(q, p)
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 6.0))

	func drive(q: Person, dt: float) -> Array:
		task = ""
		tool = ""
		var t := _t()
		var s := _s()
		var h := G.sky.hour()
		_hello -= dt
		_give -= dt
		if closing or _out:
			return _go_home(q, dt, t, s)
		if not _in:
			# Из дома к лавке - по улице, дальше по дорожке к прилавку.
			var gate: Vector3 = t * (s.way[0] as Vector3)
			var d := Brain.to(q, gate)
			_late += dt
			if d.length() < 1.1 or _late > 60.0 and Rim.leap(q.global_position, gate):
				_in = true
				for p: Vector3 in s.way:
					_way.append(t * p)
				_way.append(t * (s.at as Vector3))
				return [Vector3.INF, 0.0]
			q.state = "walk"
			bound = gate if d.length() > 8.0 else Vector3.INF
			return [d, 1.7]  # дома обходит сам Person, второй раз за кадр не надо
		if _step(q, dt, 1.4):
			return [Vector3.INF, 0.0]
		_level -= dt
		if _level < 0.0:
			_level = 1.0  # земля достроилась или её копнули
			q.global_position = _soles(q.global_position)
		q.velocity = Vector3.ZERO
		var shop := _shop()
		if _busy:
			# У печи или верстака: работа идёт, пока не готово.
			here = false
			_work -= dt
			q.state = "work"
			task = str(shop.job.how) if shop.has("job") else "forge" if _forging(shop) else "cook"
			if task == "forge":
				tool = Folk.arm(v, "hammer")
			_look_at(q, t * ((s.work as Vector3) + Vector3(0.6 if int(shop.size) == 0 else 0.0, 0, 0.8)), dt)
			if _work <= 0.0:
				_busy = false
				if shop.has("job"):
					q._carry(Wares.look(shop.job.out, 0) if not shop.job.how == "cook" else "")
				_way = [t * (s.at as Vector3)]
			return [Vector3.INF, 0.0]
		if not here:
			# Вернулся к прилавку с готовым.
			here = true
			q._carry("")
			if shop.has("job"):
				Shops._done(shop)
				G.snd.at("place_wood2", q.global_position, -9.0)
		var me := G.player.global_position
		var near := me.distance_to(q.global_position) < 6.5 and (not _forging(shop) or G.flat(me).distance_to(G.flat(t * (s.front as Vector3))) < 2.6)
		if h > Shops.LUNCH and h < Shops.BACK:
			q.state = "sit" if int(shop.size) > 0 else "idle"
			if _dined != G.sky.day():
				_dined = G.sky.day()
				q.dine(26.0)
			return [Vector3.INF, 0.0]
		if near:
			_look_at(q, me, dt)
			if _hello <= 0.0:
				_hello = 90.0
				if not G.folk.grudge.scowl(q):
					q.wave()
					G.snd.say(q, "hi", -4.0)
			if _give > 0.0:
				task = "lift"
				q.state = "work"
				return [Vector3.INF, 0.0]
		else:
			_look_at(q, t * (s.front as Vector3), dt)
			_seek -= dt
			if not shop.has("job") and _seek <= 0.0:
				_seek = 1.0  # не из чего - склад за кадр не пополнится
				var j := Shops.pick_job(v, shop)
				if not j.is_empty():
					Shops._begin(shop, j)
			if shop.has("job") or _forging(shop):
				_busy = true
				_work = 16.0 if shop.has("job") else 40.0
				_way = [t * (s.work as Vector3)]
				return [Vector3.INF, 0.0]
		q.state = "idle"
		return [Vector3.INF, 0.0]

	## Куёт тяжёлое на заказ: у наковальни, пока не готово.
	func _forging(shop: Dictionary) -> bool:
		return shop.has("order") and shop.order.st == "make"

	func _go_home(q: Person, dt: float, t: Transform3D, s: Dictionary) -> Array:
		here = false
		if _in:
			_in = false
			if _shop().has("job"):
				Shops._done(_shop())
			q._carry("")
			_way = []
			var back: Array = (s.way as Array).duplicate()
			back.reverse()
			for p: Vector3 in back:
				_way.append(t * p)
		if _step(q, dt, 1.5):
			return [Vector3.INF, 0.0]
		var d := Brain.to(q, home)
		_late += dt
		if d.length() < 1.4 or _late > 90.0 and not Brain.seen(q.global_position + Vector3(0, 1, 0)):
			done = true
		q.state = "walk"
		return [d, 1.6]  # дома обходит сам Person, второй раз за кадр не надо
