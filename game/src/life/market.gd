class_name Market
## Почём торгуют в поселении. Одни и те же правила у прилавка и у борта: чего мало, то дороже, чего завались - дешевле, доброе имя
## сбавляет цену. Крупная партия сама двигает цену: каждая следующая штука считается уже по новому остатку.

const MARGIN := 1.25  # продают на четверть дороже цены
const OTHER := 0.65  # берут то, что им не особенно нужно
const SWING := 0.3  # на столько нехватка поднимает, а избыток роняет


static func have(v: Dictionary, id: String) -> int:
	return int((v.get("stock", {}) as Dictionary).get(id, 0))


static func wanted(v: Dictionary, id: String) -> bool:
	return id in (Folk.STYLE[v.style].buy as Array) or str((v.get("quest", {}) as Dictionary).get("id", "")) == id


static func _scale(v: Dictionary) -> float:
	return 2.6 if v.get("city", false) else 1.7 if v.get("town", false) else 1.0


## Сколько такого добра обычно лежит у них на складе.
static func norm(v: Dictionary, id: String) -> float:
	var d := Items.get_def(id)
	var k := 6.0
	if wanted(v, id):
		k = 10.0
	elif d.get("c", "") == "tool" or d.get("c", "") == "gear" or d.get("c", "") == "wear":
		k = 2.0
	elif Folk.price(id) > 20:
		k = 2.0
	elif id in ["plank", "log", "stone", "block", "brick", "adobe", "bamboo", "firewood"]:
		k = 16.0
	return k * _scale(v)


const MADE: Array[String] = ["cloth", "sailcloth", "glass", "gunpowder", "bullet", "musket", "cannon", "nails", "chain", "paper", "medicine", "compass", "spyglass"]


## Городская работа: железо, оружие, порох, ткани. В городе мастера рядом, а в глушь это везут, поэтому там дороже и берут охотно.
static func made(id: String) -> bool:
	if id in MADE or id.begins_with("ingot_"):
		return true
	var t: Dictionary = Items.get_def(id).get("tool", {})
	return str(t.get("metal", "stone")) != "stone"


static func place(v: Dictionary, id: String) -> float:
	return 1.0 if not made(id) else 0.8 if v.get("city", false) else 0.92 if v.get("town", false) else 1.25


## Нехватка дороже, избыток дешевле.
static func _dear(v: Dictionary, id: String, stock: float) -> float:
	return clampf(1.0 + SWING * (1.0 - stock / norm(v, id)), 1.0 - SWING * 0.75, 1.0 + SWING)


## Сколько ещё готовы взять: еду - пока не полны закрома, остальное - пока не лежит вдвое против обычного.
static func need(v: Dictionary, id: String) -> int:
	if Folk.price(id) <= 0:
		return 0
	var fill := Beach._fill(id)
	if fill > 0.0:
		return clampi(int((Larder.keep(v) * Larder.eaters(v) - Larder.food(v)) / fill) + 4, 0, 200)
	return maxi(0, int(norm(v, id) * (3.0 if wanted(v, id) else 2.0)) - have(v, id))


## Сколько монет просят за n штук. more - сколько такого лежит помимо склада, на прилавке лавки.
static func ask(v: Dictionary, id: String, n: int, more := 0) -> int:
	var good := clampf(1.0 - float(v.rep) * 0.002, 0.75, 1.2) * G.folk.grudge.dear(v)  # другу врага дороже
	var stock := float(have(v, id) + more)
	var sum := 0.0
	for i in n:
		sum += Folk.price(id) * MARGIN * place(v, id) * good * _dear(v, id, stock - i - 0.5)
	return maxi(1, ceili(sum - 0.001)) if n > 0 else 0


## Сколько монет дают за n штук. На дурную славу скидывают, доброе имя прибавляет к тому, что им не к спеху.
static func bid(v: Dictionary, id: String, n: int, more := 0) -> int:
	var far := place(v, id)
	var k := far * (1.0 if wanted(v, id) or far > 1.0 else OTHER + 0.1 * clampf(float(v.rep) / 100.0, 0.0, 1.0)) * clampf(1.0 + float(v.rep) * 0.004, 0.8, 1.0) / G.folk.grudge.dear(v)
	var stock := float(have(v, id) + more)
	var sum := 0.0
	for i in n:
		sum += Folk.price(id) * k * _dear(v, id, stock + i + 0.5)
	return maxi(1, floori(sum + 0.001)) if n > 0 else 0


## Сколько штук возьмут на эти монеты.
static func afford(v: Dictionary, id: String, coins: int, most: int) -> int:
	var n := most
	while n > 0 and bid(v, id, n) > coins:
		n -= maxi(1, n / 12)
	return maxi(0, n)
