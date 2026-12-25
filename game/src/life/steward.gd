class_name Steward
extends RefCounted
## Приказы старосты: что строить, на что налегать и сколько держать впрок. Исполняют их те же люди тем же делом, что и всегда: артель
## ставит дом, лесорубы валят деревья, охотники ходят на зверя. Пока игрок рядом, всё это видно, а вдали идёт по часам.
## Запас деревни при старосте настоящий: он не обновляется сам, его пополняют и тратят.

static var NAMES: Dictionary = Lang.deep({"house": "Дом", "rich": "Просторный дом", "barrack": "Барак на две семьи", "tall": "Дом в два этажа", "stone2": "Каменный дом", "field": "Огород", "pen": "Загон", "well": "Колодец", "barn": "Амбар", "cellar": "Погреб", "store": "Склад", "craft": "Мастерская", "smith": "Кузница", "market": "Рынок", "pub": "Таверна", "hall": "Ратуша", "jail": "Острог", "tower": "Вышка", "wall": "Ограда", "pier": "Пристань", "wharf": "Мостки у пристани", "boat": "Лодка", "dinghy": "Шлюпка", "sailboat": "Парусник", "sloop": "Шлюп", "cutter": "Тендер", "ketch": "Кеч", "brig": "Бриг", "galleon": "Галеон"})
static var USE: Dictionary = Lang.deep({"house": "место для семьи", "rich": "место для семьи, с печью", "barrack": "место для двух семей", "tall": "место для двух семей", "stone2": "место для двух семей", "field": "больше еды летом и осенью", "pen": "мясо и молоко круглый год", "well": "вода у дома", "barn": "еды впрок на два дня больше", "cellar": "еды впрок на два дня больше", "store": "больше места под запас", "craft": "верёвки, ткань, утварь", "smith": "инструмент и гвозди", "market": "в день больше товара и еды", "pub": "вечерами людям веселее", "hall": "дом для схода и городских дел", "jail": "куда запереть вора", "tower": "врага видно издали", "wall": "ограда вокруг домов", "pier": "рыба и место для лодок", "wharf": "место для судов", "boat": "рыбачить и возить груз", "dinghy": "возить груз", "sailboat": "ходить под парусом", "sloop": "торговать с соседями", "cutter": "торговать с соседями", "ketch": "торговать, берёт много", "brig": "большое торговое судно", "galleon": "самое большое судно"})
const HOMES: Array[String] = ["house", "rich", "barrack", "tall", "stone2"]
const WORKS: Array[String] = ["field", "pen", "well", "barn", "cellar", "store", "craft", "smith", "market", "pub", "hall", "jail", "tower", "wall", "pier", "wharf"]
const MOST: Dictionary = {"well": 2, "smith": 2, "craft": 3, "pub": 2, "jail": 1, "hall": 1, "wall": 1, "tower": 3, "barn": 2, "cellar": 2, "market": 2, "pen": 3, "field": 6, "store": 3, "pier": 1, "wharf": 1}
static var FOCUS: Dictionary = Lang.deep({"even": "Поровну", "food": "Еда", "wood": "Лес", "stone": "Камень"})
const RAW: Array[String] = ["log", "plank", "block", "bamboo", "stone"]  # это само собой на складе не появляется
## Кто чем занят, по номеру жителя: двое из четырёх на том, на что велено налечь, охотник всегда при своём деле.
const HANDS: Dictionary = {"even": ["wood", "stone", "", "food"], "food": ["food", "", "wood", "food"], "wood": ["wood", "wood", "", "food"], "stone": ["stone", "stone", "", "food"]}

static var _cost := {}


func _me() -> Dictionary:
	return G.folk.elder.me


func _on(v: Dictionary) -> bool:
	return G.folk.elder.heads(v)


# --- стройка


## Почему такое здесь не поставить. Пусто - можно приказать.
func can(v: Dictionary, k: String) -> String:
	var F := G.folk
	var hut: bool = v.style in ["tent", "stilt"]
	var done: Array = v.done
	var n := done.count(k) + (_me().queue as Array).count(k)
	if hut and k in ["rich", "barrack", "tall", "stone2", "barn", "cellar"]:
		return Lang.t("здесь так не строят")
	if n >= int(MOST.get(k, 99)):
		return Lang.t("больше не нужно")
	if Fate.holds(v):
		return Lang.t("люди уходят, строить некому")
	match k:
		"barrack":
			return Lang.t("хватит и трёх") if n >= 3 else ""
		"tall", "market", "pub", "hall", "jail", "wall":
			return "" if v.get("town", false) or int(v.pop) >= 9 else Lang.t("нужно 9 жителей")
		"stone2", "store":
			return "" if v.get("city", false) or int(v.pop) >= 14 else Lang.t("нужно 14 жителей")
		"pier":
			return "" if F._shore(v) else Lang.t("воды рядом нет")
		"wharf":
			return "" if F._can_wharf(v) else Lang.t("сперва пристань") if not done.has("pier") else Lang.t("негде")
	if Folk.FLEET.has(k):
		if not F._shore(v):
			return Lang.t("воды рядом нет")
		if not done.has("pier") and not done.has("port"):
			return Lang.t("сперва пристань")
		if not Ages.heard(v, Folk.FLEET[k]):
			return Lang.t("таких ещё не видели")
		if v.get("no_ships", false) or F._yard(v).is_empty():
			return Lang.t("нет места под стапель")
		if not F.harbor.fits(v, k):
			return Lang.t("мелко, сядет на мель")
	return ""


## Сколько примерно материала уйдёт: {id, n}.
func cost(v: Dictionary, k: String) -> Dictionary:
	var raw := raw_of(v)
	var key := "%s %s %s" % [v.style, k, v.knows.has("brick")]
	if not _cost.has(key):
		var sum := 0.0
		if Folk.FLEET.has(k):
			var c: Dictionary = Shipwright.PLANS.get(k, {"l": 5.0, "k": 1.8})
			sum = float(c.l) * float(c.k) * 2.2
		elif k == "field":
			sum = 6.0
		elif k == "pier":
			sum = 26.0
		elif k in ["wharf", "wall"]:
			sum = 60.0
		else:
			for q: Array in G.folk.drawing(v, k, (v.plots as Array).size())[0]:
				sum += Crew.cost(q)
		_cost[key] = sum
	return {"id": raw, "n": maxi(1, roundi(float(_cost[key]) / Gifts.unit(raw)))}


## Из чего здесь строят.
static func raw_of(v: Dictionary) -> String:
	var w: String = Folk.STYLE[v.style].wall
	return "log" if w in ["log", "tent"] else w


## Приказать. Место проверяют сразу, чтобы не обещать пустого. Пусто - приказ принят.
func order(v: Dictionary, k: String) -> String:
	if not _on(v):
		return Lang.t("Приказывает здесь староста")
	var no := can(v, k)
	if no != "":
		return "%s: %s" % [NAMES[k], no]
	var list: Array = _me().queue
	if list.size() >= Elder.LINE:
		return Lang.t("В очереди уже %d. Дай сперва достроить") % Elder.LINE
	if not _room(v, k):
		return Lang.t("%s: места в деревне не нашлось") % NAMES[k]
	list.append(k)
	return ""


func _room(v: Dictionary, k: String) -> bool:
	if k in ["pier", "wharf", "wall"] or Folk.FLEET.has(k):
		return true
	var big := k in ["hall", "barrack", "tall", "stone2", "pub"]
	var half := 4.4 if big else 3.8 if k == "store" else 3.4 if k in ["house", "rich", "market", "barn"] else 2.4
	return G.folk._find_place(v, half, big) != Vector3.INF


func drop(i: int) -> void:
	var list: Array = _me().queue
	if i < list.size():
		list.remove_at(i)


## Поднять приказ в начало очереди.
func first(i: int) -> void:
	var list: Array = _me().queue
	if i > 0 and i < list.size():
		list.push_front(list.pop_at(i))


func waits(v: Dictionary) -> bool:
	return _on(v) and not (_me().queue as Array).is_empty()


## Сколько приказов в очереди: столько построят и сверх обычного потолка деревни.
func line(v: Dictionary) -> int:
	return (_me().queue as Array).size() if _on(v) else 0


## Следующий приказ, для Folk._next_kind. Что стало невозможно, вычёркивают и говорят почему.
func next(v: Dictionary) -> String:
	if not waits(v):
		return ""
	var list: Array = _me().queue
	while not list.is_empty():
		var k: String = list.pop_front()
		var no := can(v, k)
		if no == "" and not _room(v, k):
			no = Lang.t("нет места")
		if no != "":
			G.folk.elder.note(Lang.t("%s: не построить, %s") % [NAMES[k], no], "bad")
			continue
		if not Folk.FLEET.has(k):
			v.bonus = int(v.get("bonus", 0)) + 1  # свой черёд домов приказ не сдвигает
		if not G.folk._live.has(v.id):
			# Построили без игрока: материал всё равно списан со склада.
			var c := cost(v, k)
			v.stock[c.id] = maxi(0, int(v.stock.get(c.id, 0)) - int(c.n))
		return k
	return ""


## Что артель берёт со склада прямо на стройку: шаги для носильщика. Пусто - добывают сами.
func draw(c: Crew) -> Array:
	var v := c.v
	if not _on(v) or (v.queue as Array).is_empty():
		return []
	var id := c.raw()
	var n := mini(int(v.stock.get(id, 0)), roundi(Crew.TRIP / Gifts.unit(id)))
	if n < 1:
		return []
	var at := Beach.store(v)
	var got := [0]
	var back := func() -> void:
		v.stock[id] = int(v.stock.get(id, 0)) + int(got[0])
		got[0] = 0
	return [{"go": at, "r": 1.7, "do": "lift", "t": 0.9, "face": at, "carry": "", "undo": back, "fn": func() -> void:
			got[0] = mini(n, int(v.stock.get(id, 0)))
			v.stock[id] = int(v.stock.get(id, 0)) - int(got[0])},
		{"go": c.store(), "r": 1.9, "do": "drop", "t": 0.6, "face": c.store(), "carry": id, "undo": back, "fn": func() -> void:
			c.pile += int(got[0]) * Gifts.unit(id)
			got[0] = 0
			G.snd.at("place_wood" if id in ["log", "bamboo"] else "place_stone", c.store(), -4.0)}]


# --- запас


## Сколько одного рода материала помещается на складе.
static func room(v: Dictionary) -> int:
	return 60 + 60 * (v.done as Array).count("store") + 30 * (v.done as Array).count("barn")


static func wood_of(v: Dictionary) -> String:
	return "bamboo" if v.style == "stilt" else "log"


## Кто не занят стройкой, добывает впрок. Голодно - за едой идут и лесорубы.
func chore(c: Crew, q: Person) -> Array:
	var v := c.v
	if not _on(v) or q.role == "trader":
		return []
	var what: String = HANDS[_me().focus][q.index % 4]
	if what in ["wood", "stone"] and Larder.days(v) < 1.0:
		what = "food"
	match what:
		"wood", "stone":
			var id := wood_of(v) if what == "wood" else "block"
			if int(v.stock.get(id, 0)) >= room(v):
				return []
			return c._fetching(q, id, func() -> void: v.stock[id] = int(v.stock.get(id, 0)) + roundi(Crew.TRIP / Gifts.unit(id)))
		"food":
			if Larder.days(v) >= minf(float(_me().norm), Larder.keep(v)) or c._taken.has("hunt"):
				return []
			return Larder.hunt(q, v.fire, 85.0, func(n: float) -> void:
				if not Kitchen.feast(q, v, q.get_meta("game", {})):
					Larder.add(v, n * 0.8)
				v.stock["hide"] = int(v.stock.get("hide", 0)) + 1
				G.snd.at("thud", v.fire, -6.0))
	return []


## Насколько больше или меньше прочего добывают еды: см. Larder.live.
func yields(v: Dictionary) -> float:
	return float({"food": 1.35, "even": 1.0}.get(_me().focus, 0.88)) if _on(v) else 1.0


## Без игрока добывают по счёту: треть деревни на материале.
func pass_time(v: Dictionary, dt: float) -> void:
	if not _on(v) or G.folk._live.has(v.id) or dt <= 0.0:
		return
	var men := int(v.pop) * 0.33 * (0.5 if Larder.hungry(v) else 1.0)
	var part: Array = {"even": [2.2, 3.0], "food": [0.8, 0.6], "wood": [5.0, 0.0], "stone": [0.0, 8.0]}[_me().focus]
	var dust: Dictionary = v.get_or_add("dust", {})
	for i in 2:
		var id := wood_of(v) if i == 0 else "block"
		var had := float(dust.get(id, 0.0)) + men * float(part[i]) * dt
		dust[id] = had - floorf(had)
		var now := int(v.stock.get(id, 0))
		v.stock[id] = mini(maxi(room(v), now), now + int(had))


## Утренний товар лавки. У старосты-игрока запас не меняют на новый: к тому, что лежит, мастера добавляют сделанное за день.
func stocked(v: Dictionary, fresh: Dictionary) -> Dictionary:
	if not _on(v):
		return fresh
	var out: Dictionary = v.stock
	var most := 24 + 12 * (v.done as Array).count("store")
	for id: String in fresh:
		if id in RAW:
			continue
		var n := int(fresh[id])
		var now := int(out.get(id, 0))
		out[id] = maxi(now, n) if n < 3 or Items.get_def(id).has("tool") else mini(maxi(most, now), now + ceili(n * 0.4))
	return out
