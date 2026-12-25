class_name Debt
extends RefCounted
## Долг за проступок: штраф забирают из рюкзака сразу, а чего не хватило, приносят потом - монеты пострадавшему, материал на
## починку к стройке, еду в общий запас. В минус счёт не уходит. Платят в тех же местах - половину заработка удерживают. Напомнят на
## полпути и за сутки, а просрочил - об этом пойдёт молва, и судить будут везде, куда она дошла. Пока сидишь, срок стоит. Кому должен:
## {village, index, name} - человек, {village} - вся деревня, {crew, name} - отряд или команда судна.

const HOLD := 0.5  # доля заработка, которую удерживают в счёт долга
const AFTER := 3.0  # суток на расплату, когда вышел
const KIND := 25  # с таким добрым именем пострадавший прощает часть
const EASE := 0.25
## Чем можно заменить: бревно бревном, доску доской.
const SAME: Array = [["log", "log_clean", "log_birch"], ["plank", "plank_dark"], ["stone", "limestone", "basalt"], ["thatch", "shingle"]]
const ANY := "any"  # мерок любого материала: отработка

var list: Array = []  # {id, who, coins, full, goods, need, until, days, t, why, told, acts, jail}
var taken := Callable()  # что принесли отряду или команде: func(who, goods)
var _t := 0.0
var _marks := {}


# --- завести


## Штраф. Возвращает долг, пусто - расплатился на месте.
static func fine(who: Dictionary, coins: int, goods := {}, days := 5.0, why := "") -> Dictionary:
	var now := mini(coins, G.player.bag.count("coin"))
	if now > 0:
		G.player.bag.take("coin", now)
		_hand(who, now)
	var left := {}
	for id: String in goods:
		if int(goods[id]) > 0:
			left[id] = int(goods[id])
	if now > 0:
		G.snd.ui("coin")
		G.say(Lang.t("С тебя взяли монет: %d") % now, "bad")
	if coins - now <= 0 and left.is_empty():
		return {}
	var old := owed(who)
	if not old.is_empty() and str(old.why) == why:
		old.coins = int(old.coins) + coins - now
		for id: String in left:
			old.goods[id] = int(old.goods.get(id, 0)) + int(left[id])
			old.need[id] = int(old.need.get(id, 0)) + int(left[id])
		old.until = maxf(float(old.until), G.sky.time + days)
		return old
	var d := {"id": randi() & 0xffffff, "who": who.duplicate(), "coins": coins - now, "full": coins, "goods": left, "need": left.duplicate(), "until": G.sky.time + days, "days": days, "t": G.sky.time, "why": why, "told": 0, "acts": []}
	G.folk.debts.list.append(d)
	G.say(Lang.t("За тобой долг: %s. Отдать: %s, срок %s сут.") % [sum(d), name_of(who), G.fmt(snappedf(days, 0.1))], "bad")
	return d


static func name_of(who: Dictionary) -> String:
	var v: Dictionary = G.folk.villages.get(who.get("village", ""), {})
	if who.has("name"):
		return Lang.t("%s, деревня %s") % [who.name, v.name] if not v.is_empty() else str(who.name)
	return Lang.t("деревня %s") % v.get("name", "?")


## Что осталось, словами.
static func sum(d: Dictionary) -> String:
	var out: Array[String] = []
	if int(d.coins) > 0:
		out.append(Lang.t("монет %d") % int(d.coins))
	for id: String in d.goods:
		out.append(Lang.t("мерок материала %d") % int(d.goods[id]) if id == ANY else "%s %d" % [Lang.low(Items.title(id)), int(d.goods[id])])
	return ", ".join(out) if not out.is_empty() else Lang.t("ничего")


static func _is(a: Dictionary, b: Dictionary) -> bool:
	return a.get("crew", "") == b.get("crew", "") and a.get("village", "") == b.get("village", "") and int(a.get("index", -1)) == int(b.get("index", -1))


static func owed(who: Dictionary) -> Dictionary:
	for d: Dictionary in G.folk.debts.list:
		if _is(d.who, who):
			return d
	return {}


## Все долги этой деревне: общие и отдельным людям.
static func of_village(id: String) -> Array:
	return G.folk.debts.list.filter(func(d: Dictionary) -> bool: return d.who.get("village", "") == id)


static func overdue(who: Dictionary) -> Dictionary:
	var d := owed(who)
	return d if not d.is_empty() and late(d) else {}


static func late(d: Dictionary) -> bool:
	return G.sky.time > float(d.until) and not d.get("jail", false)


# --- отдать


static func _hand(who: Dictionary, n: int) -> void:
	var v: Dictionary = G.folk.villages.get(who.get("village", ""), {})
	if not v.is_empty():
		v.coins = int(v.get("coins", 0)) + n


## Отдать монеты, сколько есть. Отдал большую часть, и люди к тебе расположены - остаток скостят.
static func pay(d: Dictionary, most := 9999) -> int:
	var n := mini(mini(int(d.coins), most), G.player.bag.count("coin"))
	if n <= 0 or not G.player.bag.take("coin", n):
		return 0
	d.coins = int(d.coins) - n
	_hand(d.who, n)
	G.snd.ui("coin")
	var v: Dictionary = G.folk.villages.get(d.who.get("village", ""), {})
	if int(d.coins) > 0 and not d.has("eased") and int(d.coins) <= int(d.full) / 2 and not v.is_empty() and int(v.rep) >= KIND:
		d.eased = true
		G.say(Lang.t("%s: вижу, стараешься. Часть прощаю") % d.who.get("name", v.get("name", "")), "ok")
		forgive(d, EASE)
		return n
	_check(d)
	return n


static func forgive(d: Dictionary, k: float) -> void:
	d.coins = floori(int(d.coins) * (1.0 - k))
	for id: String in d.goods:
		d.goods[id] = floori(int(d.goods[id]) * (1.0 - k))
	_check(d)


static func _group(id: String) -> Array:
	for g: Array in SAME:
		if id in g:
			return g
	return [id]


## Что из рюкзака пойдёт в счёт: [вещь, сколько, за что, сколько спишется].
static func _fits(d: Dictionary) -> Array:
	var out := []
	for want: String in d.goods:
		var left := float(d.goods[want])
		if left <= 0.0:
			continue
		if want == ANY:
			for id: String in Envoy.WEIGHT:
				var one := float(Envoy.WEIGHT[id])
				var n := mini(G.player.bag.count(id), ceili(left / one - 0.001))
				if n > 0:
					out.append([id, n, want, n * one])
					left -= n * one
				if left <= 0.01:
					break
			continue
		for id: String in _group(want):
			var n := mini(G.player.bag.count(id), int(left))
			if n > 0:
				out.append([id, n, want, float(n)])
				left -= n
	return out


## Сдать из рюкзака то, что в списке. Деревне материал ложится к стройке, еда - в общий запас.
static func bring(d: Dictionary) -> Dictionary:
	var out := {}
	for q: Array in _fits(d):
		if G.player.bag.take(q[0], q[1]):
			out[q[0]] = int(out.get(q[0], 0)) + int(q[1])
			_less(d, q[2], float(q[3]))
	if out.is_empty():
		return out
	var v: Dictionary = G.folk.villages.get(d.who.get("village", ""), {})
	if not v.is_empty():
		for id: String in out:
			if Items.get_def(id).has("food"):
				Larder.add(v, Larder.worth(id) * int(out[id]))
			else:
				Gifts.send(v, id, int(out[id]))
	elif G.folk.debts.taken.is_valid():
		G.folk.debts.taken.call(d.who, out)
	G.snd.ui("take")
	if not done(d):
		G.say(Lang.t("Принято. Осталось: %s") % sum(d), "ok")
	_check(d)
	return out


static func _less(d: Dictionary, id: String, n: float) -> void:
	# Мерки копят дробную часть: доска - четверть бревна.
	var part: Dictionary = d.get_or_add("part", {})
	var got := float(part.get(id, 0.0)) + n
	var whole := floori(got + 0.001)
	part[id] = got - whole
	d.goods[id] = maxi(0, int(d.goods[id]) - whole)
	if int(d.goods[id]) <= 0:
		(d.goods as Dictionary).erase(id)


static func done(d: Dictionary) -> bool:
	return int(d.coins) <= 0 and (d.goods as Dictionary).values().all(func(n: int) -> bool: return n <= 0)


## Расплатился: дело закрыто, и за него больше нигде не ищут.
static func _check(d: Dictionary) -> void:
	if not done(d) or not d in G.folk.debts.list:
		return
	G.folk.debts.list.erase(d)
	G.say(Lang.t("Долг отдан: %s") % name_of(d.who), "ok")
	G.folk.gossip.settle(d.acts + ([d.shame] if d.has("shame") else []))


## Игроку платят там, где он должен: часть сразу идёт в счёт долга. Возвращает, сколько выдать на руки.
static func earn(who: Dictionary, coins: int) -> int:
	for d: Dictionary in G.folk.debts.list.duplicate():
		var same: bool = d.who.get("crew", "") == who.get("crew", "") and d.who.get("village", "") == who.get("village", "")
		if not same or int(d.coins) <= 0 or coins < 2:
			continue
		var n := mini(int(d.coins), floori(coins * HOLD))
		d.coins = int(d.coins) - n
		_hand(d.who, n)
		G.say(Lang.t("В счёт долга удержали монет: %d. Осталось: %s") % [n, sum(d)])
		_check(d)
		return coins - n
	return coins


# --- острог


## Посадили или выпустили: срок уплаты стоит, пока сидишь.
static func hold(yes: bool) -> void:
	for d: Dictionary in G.folk.debts.list.duplicate():
		if yes and not d.get("jail", false):
			d.jail = true
			d.held = G.sky.time
		elif not yes and d.get("jail", false):
			served(d)


## Отсидел. Монеты остались за ним, на расплату новый срок.
static func served(d: Dictionary) -> void:
	d.until = maxf(float(d.until) + G.sky.time - float(d.get("held", G.sky.time)), G.sky.time + AFTER)
	if d.has("shame"):
		G.folk.gossip.settle([d.shame], false)  # за просрочку отсидел, а новая будет новым делом
	for k: String in ["jail", "held", "spread", "shame"]:
		d.erase(k)
	d.told = 0
	_check(d)
	if not done(d):
		G.say(Lang.t("Долг за тобой остался: %s. На расплату %s сут., не отдашь - посадят снова") % [sum(d), G.fmt(snappedf(float(d.until) - G.sky.time, 0.1))], "bad")


## Работа в остроге идёт и в счёт материала, если он тот же.
static func toiled(village: String, id: String, n: int) -> void:
	for d: Dictionary in of_village(village):
		for want: String in (d.goods as Dictionary).keys():
			if want == ANY:
				_less(d, want, minf(float(d.goods[want]), n * float(Envoy.WEIGHT.get(id, 0.0))))
				return
			if id in _group(want):
				_less(d, want, minf(float(d.goods[want]), float(n)))
				return


# --- видно


## Кнопки у пострадавшего, у старшего, у кока.
static func options(a: Acts, who: Dictionary) -> void:
	for d: Dictionary in G.folk.debts.list:
		if not _is(d.who, who) and not (who.get("elder", false) and d.who.get("village", "") == who.get("village", "")):
			continue
		var n := mini(int(d.coins), G.player.bag.count("coin"))
		if n > 0:
			a.list.append(Acts.act(Lang.t("Отдать долг: %d %s") % [n, G.plural(n, Lang.t("монета"), Lang.t("монеты"), Lang.t("монет"))], "coin", "put", 0.4, func() -> void: pay(d)))
		var fit := _fits(d)
		if not fit.is_empty():
			a.list.append(Acts.act(Lang.t("Сдать: %s") % ", ".join(fit.slice(0, 3).map(func(q: Array) -> String: return "%s %d" % [Lang.low(Items.title(q[0])), q[1]])), fit[0][0], "put", 0.6, func() -> void: bring(d)))
		a.label += "\n" + Lang.t("Ты должен: %s, %s") % [sum(d), left(d)]


static func left(d: Dictionary) -> String:
	if d.get("jail", false):
		return Lang.t("после отсидки")
	var k := float(d.until) - G.sky.time
	return Lang.t("срок вышел") if k <= 0.0 else Lang.t("ещё %s сут.") % G.fmt(snappedf(maxf(0.1, k), 0.1))


## Строки для рюкзака: сколько, кому, до какого срока.
static func lines() -> Array[String]:
	var out: Array[String] = []
	var all := G.folk.debts.list.duplicate()
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.until) < float(b.until))
	for d: Dictionary in all:
		out.append(Lang.t("Долг: %s. Кому: %s, %s") % [sum(d), name_of(d.who), left(d)])
	return out


# --- время


func tick(dt: float) -> void:
	_t += dt
	if _t < 1.0:
		return
	_t = 0.0
	for d: Dictionary in list.duplicate():
		if d.get("jail", false):
			continue
		var k := float(d.until) - G.sky.time
		if k <= 0.0:
			if not d.has("spread"):
				d.spread = true
				_shame(d)
		elif int(d.told) < 1 and k < float(d.days) * 0.5 or int(d.told) < 2 and k < 1.0:
			d.told = 2 if k < 1.0 else 1
			G.say(Lang.t("Напоминают о долге: %s. Кому: %s, %s") % [sum(d), name_of(d.who), left(d)], "bad" if k < 1.0 else "")
	_sign()


## Срок вышел: об этом заговорят, и чем дальше, тем больше мест, где спросят.
func _shame(d: Dictionary) -> void:
	G.say(Lang.t("Срок вышел, а долг не отдан: %s. Об этом пойдёт молва, за это сажают") % sum(d), "bad")
	var v: Dictionary = G.folk.villages.get(d.who.get("village", ""), {})
	if not v.is_empty():
		d.shame = G.folk.gossip.mark(v, "debt", 8)


## Подпись над пострадавшим.
func _sign() -> void:
	for k: int in _marks.keys():
		var l: Variant = _marks[k]
		if is_instance_valid(l) and list.any(func(d: Dictionary) -> bool: return int(d.id) == k and int(d.coins) > 0):
			continue
		if is_instance_valid(l):
			(l as Node).queue_free()
		_marks.erase(k)
	for d: Dictionary in list:
		if int(d.coins) <= 0 or not d.who.has("index") or not d.who.has("village"):
			continue
		var l: Label3D = _marks.get(int(d.id))
		if l == null:
			var q := Elder.person(G.folk.villages.get(d.who.village, {}), int(d.who.index))
			if q == null or q.global_position.distance_to(G.player.global_position) > 18.0:
				continue
			l = Goad.label(28)
			l.position = Vector3(0, 2.2, 0)
			q.add_child(l)
			_marks[int(d.id)] = l
		l.text = Lang.t("Долг: %d") % int(d.coins)


func save() -> Array:
	return list.duplicate(true)


func restore(a: Array) -> void:
	list = a
	_marks = {}
