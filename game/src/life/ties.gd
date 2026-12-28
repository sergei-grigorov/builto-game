class_name Ties
extends RefCounted
## Деревня старосты и её соседи: с кем торговать, кому помочь, с кем воевать и мириться. Везёт товар своё судно, если к соседям есть
## вода, а нет - носильщики пешком. Поход - это те же люди на той же дороге, только с оружием. Всё это обычные рейсы и путники, здесь
## лишь то, что они везут и чем это кончилось.

const FAR := 1200.0
const PACK := 24.0  # кг на носильщика
const MEN := 4
const ARMY := 6
const CALM := 1.0  # суток между просьбами о мире

var wait: Array = []  # приказы, для которых ещё ищут дорогу: {deal, t}
var _legs := {}  # рейс -> {to, way}: путь к следующему порту, его ищет поток
var _t := 1.0


func _E() -> Elder:
	return G.folk.elder


# --- соседи


## Кого в деревне знают: до кого можно дойти или доплыть, ближние первыми.
func known(v: Dictionary) -> Array:
	var out := G.folk.villages.values().filter(func(w: Dictionary) -> bool:
		return w.id != v.id and w.get("born", false) and not w.has("empty") and not w.get("dead", false) and (w.get("seen", false) or G.flat(w.p).distance_to(G.flat(v.p)) < 520.0) and G.flat(w.p).distance_to(G.flat(v.p)) < FAR)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return G.flat(a.p).distance_to(G.flat(v.p)) < G.flat(b.p).distance_to(G.flat(v.p)))
	return out.slice(0, 8)


## Как две деревни относятся друг к другу, словами.
func regard(v: Dictionary, w: Dictionary) -> String:
	var W := G.folk.war
	if w.get("lord", "") == v.id:
		return Lang.t("платят нам дань")
	if v.get("lord", "") == w.id:
		return Lang.t("мы платим им дань")
	if W.at_war(v, w):
		return Lang.t("воюем")
	var k := W.value(v, w)
	return Lang.t("дружим") if k > 45 else Lang.t("ладим") if k > 5 else Lang.t("косимся друг на друга") if k > -40 else Lang.t("на ножах")


## Чем везти: {ship, kg}. Без судна - пешком. Пусто - дороги нет.
func means(v: Dictionary, w: Dictionary) -> Dictionary:
	if G.folk._shore(v) and G.folk._shore(w):
		var best: Vehicle = null
		for s: Vehicle in Harbor.ships_of(v):
			if G.folk.harbor._idle(s) and not s.has_meta("kept") and (best == null or s._len > best._len):
				best = s
		if best:
			return {"ship": best, "kg": maxf(120.0, minf(900.0, Hold.room(best)))}
	return {"kg": PACK * MEN} if G.flat(v.p).distance_to(G.flat(w.p)) < 900.0 else {}


static func heft(goods: Dictionary) -> float:
	var kg := 0.0
	for id: String in goods:
		kg += Items.weight({"id": id, "n": 1}) * int(goods[id])
	return kg


# --- приказы


## Обещано ли это судно приказу, который ещё не отправлен.
func claims(s: Vehicle) -> bool:
	return wait.any(func(q: Dictionary) -> bool: return is_same(q.get("ship"), s))


## Почему к ним сейчас не послать.
func why_not(v: Dictionary, w: Dictionary) -> String:
	if not _E().heads(v):
		return Lang.t("Приказывает здесь староста")
	if G.folk.war.at_war(v, w):
		return Lang.t("С ними война")
	if wait.any(func(q: Dictionary) -> bool: return q.deal.to == w.id) or _under_way(v, w):
		return Lang.t("Туда уже отправились. Дождись, пока вернутся")
	if means(v, w).is_empty():
		return Lang.t("Туда не добраться: нет ни судна, ни дороги")
	return ""


func _under_way(v: Dictionary, w: Dictionary) -> bool:
	return G.folk.harbor.trips.any(func(t: Dictionary) -> bool: return t.has("deal") and t.from == v.id and t.to == w.id) or G.folk.trek.list.any(func(t: Dictionary) -> bool: return t.has("deal") and t.from == v.id and t.to == w.id)


## Торговый рейс: sell - что везём, buy - что привезти взамен. Товар снимают со склада сразу. Пусто - приказ принят.
func trade(v: Dictionary, w: Dictionary, sell: Dictionary, buy: Dictionary) -> String:
	return _send(v, w, {"what": "trade", "sell": sell, "buy": buy})


## Помощь: еда, материал, а без груза - люди с инструментом.
func aid(v: Dictionary, w: Dictionary, goods: Dictionary) -> String:
	return _send(v, w, {"what": "aid" if not goods.is_empty() else "hands", "sell": goods, "buy": {}})


func _send(v: Dictionary, w: Dictionary, deal: Dictionary) -> String:
	var no := why_not(v, w)
	if no != "":
		return no
	deal.sell = _clean(deal.sell)
	deal.buy = _clean(deal.buy)
	if deal.what == "trade" and deal.sell.is_empty() and deal.buy.is_empty():
		return Lang.t("Выбери, что везти")
	if deal.what == "hands" and int(v.pop) < 6:
		return Lang.t("Своих рук не хватает")
	var by := means(v, w)
	if maxf(heft(deal.sell), heft(deal.buy)) > float(by.kg) + 0.5:
		return Lang.t("Столько не увезти: самое большее %d кг") % int(by.kg)
	for id: String in deal.sell:
		if int(v.stock.get(id, 0)) < int(deal.sell[id]):
			return Lang.t("На складе столько нет: %s") % Lang.low(Items.title(id))
	for id: String in deal.sell:
		v.stock[id] = int(v.stock[id]) - int(deal.sell[id])
	deal.merge({"from": v.id, "to": w.id, "got": {}, "coins": 0, "left": {}})
	wait.append({"deal": deal, "t": 0.0, "foot": not by.has("ship")})
	return ""


## Порты, куда может дойти своё судно, ближние первыми.
func ports(v: Dictionary) -> Array:
	return known(v).filter(func(w: Dictionary) -> bool: return G.folk._shore(w) and not G.folk.war.at_war(v, w))


## Отправить судно в путь по портам: в каждом продают, что там берут, и покупают местное, по дороге пристают за водой и едой. Порты не
## названы - идут по ближайшим. Пусто - приказ принят.
func tour(v: Dictionary, s: Vehicle, list: Array, goods: Dictionary) -> String:
	if not _E().heads(v):
		return Lang.t("Приказывает здесь староста")
	if not is_instance_valid(s) or not G.folk.harbor._idle(s):
		return Lang.t("Судно занято")
	if list.is_empty():
		list = ports(v).slice(0, 3).map(func(w: Dictionary) -> String: return str(w.id))
	if list.is_empty():
		return Lang.t("Портов мы не знаем: идти некуда")
	goods = _clean(goods)
	if heft(goods) > maxf(120.0, minf(900.0, Hold.room(s))) + 0.5:
		return Lang.t("Столько не увезти: самое большее %d кг") % int(maxf(120.0, minf(900.0, Hold.room(s))))
	for id: String in goods:
		if int(v.stock.get(id, 0)) < int(goods[id]):
			return Lang.t("На складе столько нет: %s") % Lang.low(Items.title(id))
	for id: String in goods:
		v.stock[id] = int(v.stock[id]) - int(goods[id])
	wait.append({"deal": {"what": "tour", "sell": goods, "buy": {}, "from": v.id, "to": list[0], "ports": list.slice(1), "got": {}, "coins": 0, "left": {}}, "t": 0.0, "foot": false, "ship": s})
	return ""


## Стоянка кончилась: куда дальше. wait - путь ещё ищут, out - в следующий порт, home - домой. См. Harbor._sail.
func sail_on(t: Dictionary, s: Vehicle) -> String:
	if not _legs.has(t.id):
		var to: String = ""
		var a: Dictionary = G.folk.villages.get(t.from, {})
		while to == "" and not (t.deal.ports as Array).is_empty():
			var w: Dictionary = G.folk.villages.get(t.deal.ports.pop_front(), {})
			if not w.is_empty() and not w.has("empty") and not G.folk.war.at_war(a, w):
				to = str(w.id)
		var leg := {"to": to, "way": null}
		var from := s.global_position
		var port: Dictionary = G.folk.villages.get(to, {})
		var home := G.vec(t.home)
		var l := s._len
		var need := float(t.need)
		_legs[t.id] = leg
		# Причал порта, где стоят: сюда вошли, отсюда и выйдут, если от самого судна прохода не нашлось.
		var here := Harbor.dock(G.folk.villages[t.to], s._len) if G.folk.villages.has(t.to) else from
		G.ask(leg, "way", func() -> Array:
			var lay := func(p: Vector3) -> Array: return Harbor.route(p, port, l, need) if not port.is_empty() else Harbor.fairway(p, home, need)
			var way: Array = lay.call(from)
			return way if not way.is_empty() or here.distance_to(from) > 30.0 else lay.call(here))
		return "wait"
	var leg: Dictionary = _legs[t.id]
	if leg.way == null:
		return "wait"
	_legs.erase(t.id)
	if (leg.way as Array).is_empty() and leg.to != "":
		return "wait"  # туда не подойти, пробуем следующий
	t.way = (leg.way as Array).map(func(p: Vector3) -> Array: return G.arr(p)) if not (leg.way as Array).is_empty() else [t.home]
	if leg.to == "":
		return "home"
	t.to = leg.to
	t.deal.to = leg.to
	return "out"


## Что взять в порту на обратный или дальнейший путь: местное, что дома в цене.
static func _local(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	var purse := int(a.coins) * 0.3
	for id: String in Folk.STYLE[b.style].sell:
		var n := mini(int(b.stock.get(id, 0)) / 2, 8)
		if n > 0 and out.size() < 2 and Market.need(a, id) > 0 and Market.ask(b, id, n) <= purse:
			out[id] = n
			purse -= Market.ask(b, id, n)
	return out


## Где сейчас судно и когда его ждать.
func where(s: Vehicle) -> String:
	for q: Dictionary in wait:
		if q.get("ship") == s:
			return Lang.t("собирается в путь")
	for t: Dictionary in G.folk.harbor.trips:
		if not is_same(t.get("ship"), s):
			continue
		var to: String = G.folk.villages.get(t.to, {}).get("name", "?")
		var l := 0.0
		var p := s.global_position
		for q: Array in t.way:
			l += G.flat(G.vec(q)).distance_to(G.flat(p))
			p = G.vec(q)
		var h := maxi(1, roundi(l / (1.7 if s._len < 6.5 else 2.4) / Sky3D.DAY * 24.0))
		var more := (t.get("deal", {}) as Dictionary).get("ports", []) as Array
		match str(t.leg):
			"load":
				return Lang.t("грузится, пойдёт в %s") % to
			"out":
				return Lang.t("идёт в %s, будет часа через %d") % [to, h] + (Lang.t(", потом ещё портов: %d") % more.size() if not more.is_empty() else "")
			"stay":
				return Lang.t("стоит в порту %s") % to
			"ashore":
				return Lang.t("пристало к берегу за водой и едой")
			"home":
				return Lang.t("идёт домой, ждать часа через %d") % h
	return Lang.t("чинят на берегу") if s.hauling or not s.moored else Lang.t("у причала")


static func _clean(d: Dictionary) -> Dictionary:
	var out := {}
	for id: String in d:
		if int(d[id]) > 0:
			out[id] = int(d[id])
	return out


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 1.0
	for q: Dictionary in wait.duplicate():
		q.t = float(q.t) + 1.0
		var a: Dictionary = G.folk.villages.get(q.deal.from, {})
		var b: Dictionary = G.folk.villages.get(q.deal.to, {})
		if a.is_empty() or b.is_empty() or b.has("empty"):
			wait.erase(q)
			_return(q.deal, a)
			continue
		if q.get("asked", false):
			continue  # фарватер ищут в потоке, ответ придёт в found
		if not q.foot:
			var by := means(a, b)
			if is_instance_valid(q.get("ship")) and G.folk.harbor._idle(q.ship):
				by.ship = q.ship
			if not by.has("ship") and q.deal.what == "tour":
				wait.erase(q)
				_return(q.deal, a)
			elif not by.has("ship"):
				q.foot = true
			elif G.folk.harbor._seek.is_empty():
				q.asked = true
				G.folk.harbor._ask(a, b, by.ship)
				G.folk.harbor._seek.deal = q.deal
			continue
		wait.erase(q)
		_walk(a, b, q.deal)


## Нашёлся ли путь по воде: см. Harbor._answer. Нет - пойдут пешком, если унесут.
## open - путь-то есть, а судно в ту минуту было занято: порт из-за этого не пропускают, спросят ещё.
func found(deal: Dictionary, ok: bool, open := false) -> void:
	for q: Dictionary in wait.duplicate():
		if is_same(q.deal, deal):
			if ok:
				wait.erase(q)
			elif deal.what == "tour":
				# В первый порт не подойти - пробуют следующий, а кончились порты, остаются дома.
				q.erase("asked")
				q.again = int(q.get("again", 0)) + 1
				if open and int(q.again) < 6:
					continue
				q.again = 0
				if (deal.ports as Array).is_empty():
					wait.erase(q)
					_return(deal, G.folk.villages.get(deal.from, {}))
					_E().note(Lang.t("Судно не ушло: ни к одному порту не подойти, мелко"), "bad")
				else:
					deal.to = deal.ports.pop_front()
			else:
				q.erase("asked")
				q.foot = true


func _walk(a: Dictionary, b: Dictionary, deal: Dictionary) -> void:
	var men := ARMY if deal.what == "war" else 3 if deal.what == "hands" else clampi(ceili(maxf(heft(deal.sell), heft(deal.buy)) / PACK), 1, MEN)
	if heft(deal.sell) > PACK * MEN * 1.4 or G.folk.trek.start(a, b, men, deal).is_empty():
		_return(deal, a)
		if deal.what != "order":
			_E().note(Lang.t("В деревню %s не пройти, вернулись с полдороги") % b.name, "bad")


## По приказу собрались, а дороги по земле нет и в обход: см. Trek._sought. Груз - на склад, мир - с воды, сразу.
func no_road(deal: Dictionary, a: Dictionary, b: Dictionary) -> void:
	match str(deal.what):
		"peace":
			_parley(deal, a, b)
			home(deal, a, {}, false)
		"war":
			G.say(Lang.t("Посуху к ним не пройти"), "bad")
		_:
			_return(deal, a)
			if deal.what != "order":
				_E().note(Lang.t("В деревню %s не пройти, вернулись с полдороги") % b.name, "bad")


## Груз остался дома или вернулся ни с чем.
func _return(deal: Dictionary, a: Dictionary) -> void:
	if a.is_empty():
		return
	for id: String in deal.sell:
		a.stock[id] = int(a.stock.get(id, 0)) + int(deal.sell[id])
	deal.sell = {}


# --- на месте


## Пришли: расторговались или отдали. have - что довезли. Возвращает, что снять, что взять с собой и сколько за это платят:
## {out, into, pay}. Пешие всё решают сразу, у судна это грузят и возят, см. Freight.carry.
func settle(deal: Dictionary, a: Dictionary, b: Dictionary, have: Dictionary, by_ship: bool) -> Dictionary:
	if deal.what == "peace":
		_parley(deal, a, b)
		return {"out": [], "into": [], "pay": 0}
	var out := []
	var into := []
	var pay := 0
	var purse := int(b.coins)
	var free: bool = not deal.what in ["trade", "tour"]
	if deal.what == "tour":
		deal.buy = _local(a, b)
	for id: String in have:
		var n := int(have[id])
		var eat := Beach._fill(id) > 0.0
		if not free:
			n = Market.afford(b, id, purse - pay, mini(n, Market.need(b, id)))
			if n > 0:
				pay += Market.bid(b, id, n)
		if n <= 0:
			continue
		out.append([id, n, "f" if eat and free else "s"])
		if not by_ship:
			if eat and free:
				Larder.add(b, Larder.worth(id) * n)
			elif free and Gifts.WORTH.has(id):
				Gifts.send(b, id, n)
			else:
				b.stock[id] = int(b.stock.get(id, 0)) + n
	deal.coins = int(deal.coins) + pay
	if not by_ship and pay > 0:
		b.coins = int(b.coins) - pay
		a.coins = int(a.coins) + pay
	var spent := 0
	for id: String in deal.buy:
		var n := mini(int(deal.buy[id]), int(b.stock.get(id, 0)))
		while n > 0 and Market.ask(b, id, n) > int(a.coins) + (pay if by_ship else 0) - spent:
			n -= 1
		if n <= 0:
			continue
		spent += Market.ask(b, id, n)
		into.append([id, n, "s"])
		if not by_ship:
			b.stock[id] = int(b.stock[id]) - n
			deal.got[id] = int(deal.got.get(id, 0)) + n
	a.coins = int(a.coins) - spent
	b.coins = int(b.coins) + spent
	deal.coins = int(deal.coins) - spent
	_warm(deal, a, b, have)
	return {"out": out, "into": into, "pay": pay}


## Торговля и помощь сближают, а доброе имя старосты растёт и там.
func _warm(deal: Dictionary, a: Dictionary, b: Dictionary, have: Dictionary) -> void:
	var W := G.folk.war
	if deal.what in ["trade", "tour", "order"]:
		W.shift(a, b, 9)
		return
	var worth := 0.0
	for id: String in have:
		worth += maxi(1, Folk.price(id)) * int(have[id])
	if deal.what == "hands":
		worth = 40.0
		b.work = float(b.get("work", 0.0)) + 2.5
	W.shift(a, b, clampi(8 + int(worth / 6.0), 10, 40))
	if _E().heads(a):
		G.folk.thanks(b, clampf(worth / 8.0, 3.0, 16.0), "work" if deal.what == "hands" else "food" if Larder.hungry(b) else "stuff")
	if b.get("seen", false):
		G.say(Lang.t("%s: соседи из деревни %s пришли на помощь") % [b.name, a.name], "ok")


## Вернулись домой. left - что привезли назад.
func home(deal: Dictionary, a: Dictionary, back: Dictionary, by_ship: bool) -> void:
	if not by_ship:
		for id: String in back:
			a.stock[id] = int(a.stock.get(id, 0)) + int(back[id])
	if deal.what == "peace":
		a.coins = int(a.coins) + int(deal.gift)  # не взятые дары гонец приносит назад
	if not _E().heads(a):
		return
	var b: Dictionary = G.folk.villages.get(deal.to, {})
	var names := ", ".join(back.keys().slice(0, 3).map(func(id: String) -> String: return "%s %d" % [Lang.low(Items.title(id)), int(back[id])]))
	match str(deal.what):
		"peace":
			if deal.get("yes", false):
				_E().note(Lang.t("Гонец вернулся: с деревней %s теперь мир") % b.get("name", "?"), "ok")
				_E().feel(Lang.t("в деревне мир"), 6.0)
			else:
				_E().note(Lang.t("Гонец вернулся ни с чем: %s о мире и слышать не хочет. Дары помогли бы") % b.get("name", "?"), "bad")
		"tour":
			_E().note(Lang.t("Судно вернулось из плавания. Монет в казну: %s%s") % [("+%d" if int(deal.coins) >= 0 else "%d") % int(deal.coins), Lang.t(", привезли: %s") % names if names != "" else ""], "ok")
			_E().feel(Lang.t("торговля идёт"), 4.0)
		"trade":
			_E().note(Lang.t("Вернулись из деревни %s. Монет в казну: %s%s") % [b.get("name", "?"), ("+%d" if int(deal.coins) >= 0 else "%d") % int(deal.coins), Lang.t(", привезли: %s") % names if names != "" else ""], "ok")
			_E().feel(Lang.t("торговля идёт"), 3.0)
		"aid", "hands":
			_E().note(Lang.t("Вернулись из деревни %s: там тебя благодарят") % b.get("name", "?"), "ok")
			if Larder.days(a) < 1.6 and deal.what == "aid":
				_E().feel(Lang.t("отдал соседям, когда самим мало"), -7.0)
			else:
				_E().feel(Lang.t("помогли соседям"), 3.0)


# --- война и мир


## Чья сила больше: соседи против нас, 1 - поровну.
func odds(v: Dictionary, w: Dictionary) -> float:
	return War.might(v) / maxf(1.0, War.might(w))


static func odds_word(k: float) -> String:
	return Lang.t("мы много сильнее") if k > 1.6 else Lang.t("мы сильнее") if k > 1.1 else Lang.t("силы равны") if k > 0.85 else Lang.t("они сильнее")


func declare(v: Dictionary, w: Dictionary) -> String:
	if not _E().heads(v):
		return Lang.t("Приказывает здесь староста")
	if G.folk.war.at_war(v, w):
		return Lang.t("Война уже идёт")
	if int(v.pop) < 5:
		return Lang.t("Воевать некому")
	G.folk.war.declare(v, w, Lang.t("так решил %s") % Elder.post(v))
	for q: Dictionary in G.folk.war.wars:
		if q.a in [v.id, w.id] and q.b in [v.id, w.id]:
			q.next = G.sky.time + War.RAID * 2.0  # сами они ответят не сразу
	_E().feel(Lang.t("втянул нас в войну"), -7.0 if G.folk.war.value(v, w) > -100 and w.get("lord", "") != v.id else -3.0)
	G.folk.grudge.saw(w, v)
	return ""


## Поход: люди берут оружие и идут той же дорогой, что и путники. Дойдут - будет бой, а игрок рядом увидит его своими глазами.
func march(v: Dictionary, w: Dictionary) -> String:
	if not G.folk.war.at_war(v, w):
		return Lang.t("Сперва объяви войну")
	if int(v.pop) < 5:
		return Lang.t("Воевать некому")
	if _under_way(v, w):
		return Lang.t("Отряд уже в пути")
	var deal := {"what": "war", "sell": {}, "buy": {}, "from": v.id, "to": w.id, "got": {}, "coins": 0}
	if G.folk.trek.start(v, w, mini(ARMY, int(v.pop) - 2), deal).is_empty():
		return Lang.t("Посуху к ним не пройти")
	G.say(Lang.t("%s: мужчины берут оружие и выступают к деревне %s") % [v.name, w.name], "bad")
	return ""


## Мир предлагают словом или с дарами: чем больше отдают и чем мы сильнее, тем охотнее соглашаются. С предложением идёт гонец, ответ
## будет, когда он вернётся. Посуху не пройти - договариваются с воды, сразу. Пусто - послали.
func peace(v: Dictionary, w: Dictionary, coins := 0) -> String:
	if not G.folk.war.at_war(v, w):
		return Lang.t("Войны и так нет")
	if _under_way(v, w):
		return Lang.t("Туда уже отправились. Дождись, пока вернутся")
	if G.sky.time < float(v.get("peace_at", 0.0)):
		return Lang.t("Гонец только что вернулся. Попробуй завтра")
	if int(v.coins) < coins:
		return Lang.t("В казне столько нет")
	var deal := {"what": "peace", "sell": {}, "buy": {}, "from": v.id, "to": w.id, "got": {}, "coins": 0, "gift": coins}
	v.coins = int(v.coins) - coins
	if not G.folk.trek.start(v, w, 1, deal).is_empty():
		G.say(Lang.t("%s: гонец пошёл в деревню %s просить мира") % [v.name, w.name], "ok")
		return ""
	_parley(deal, v, w)
	home(deal, v, {}, false)
	return "" if deal.yes else Lang.t("%s: о мире и слышать не хотят. Дары помогли бы") % w.name


## Гонец дошёл и говорит с чужим старшим.
func _parley(deal: Dictionary, v: Dictionary, w: Dictionary) -> void:
	var since := 0.0
	for q: Dictionary in G.folk.war.wars:
		if q.a in [v.id, w.id] and q.b in [v.id, w.id]:
			since = G.sky.time - float(q.since)
	var k := 0.15 + 0.35 * clampf(odds(v, w) - 0.7, 0.0, 1.0) + 0.006 * int(deal.gift) + 0.06 * since + (0.2 if w.has("tired") else 0.0)
	v.peace_at = G.sky.time + CALM
	deal.yes = k >= 0.45 or not G.folk.war.at_war(v, w)
	if deal.yes and G.folk.war.at_war(v, w):
		w.coins = int(w.coins) + int(deal.gift)
		deal.gift = 0
		G.folk.war.peace(v, w, -5)


## Чем кончился бой, где бился наш или на нас: см. War._end.
func fought(a: Dictionary, b: Dictionary, win: bool) -> void:
	var E := _E()
	if E.heads(a):
		E.feel(Lang.t("победили") if win else Lang.t("поход провалился"), 11.0 if win else -12.0)
		E.note((Lang.t("Победа! %s теперь платит нам дань") if win else Lang.t("%s отбилась, наши вернулись ни с чем")) % b.name, "ok" if win else "bad")
	elif E.heads(b):
		E.feel(Lang.t("проиграли войну") if win else Lang.t("отбили набег"), -16.0 if win else 8.0)
		E.note((Lang.t("Нас разбили: платим дань деревне %s") if win else Lang.t("Отбили набег из деревни %s")) % a.name, "bad" if win else "ok")


## Горстка людей откупилась без боя и стала данницей. См. War._yield.
func bought_off(a: Dictionary, b: Dictionary, gift: int) -> void:
	var E := _E()
	if E.heads(a):
		E.feel(Lang.t("победили"), 11.0)
		E.note(Lang.t("%s откупилась без боя, монет: %d. Теперь платит нам дань") % [b.name, gift], "ok")
	elif E.heads(b):
		E.feel(Lang.t("проиграли войну"), -16.0)
		E.note(Lang.t("Нас слишком мало, чтобы биться. Платим дань деревне %s, монет: %d") % [a.name, gift], "bad")


func save() -> Array:
	return wait.map(func(q: Dictionary) -> Dictionary: return {"deal": q.deal, "t": 0.0, "foot": q.foot and q.deal.what != "tour"})


func restore(a: Array) -> void:
	wait = a
