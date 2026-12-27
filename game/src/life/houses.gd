class_name Houses
## Каталог жилых домов 16-18 века: избы, хаты, коттеджи, фахверк, голландский щипец, кирпичные и каменные городские дома, усадьбы,
## дома с верандами и на сваях. Дом - строка таблицы: размеры, кладка, окна по фасаду, крыша и что к нему пристроено; складывает его один
## общий код из частей Arch, см. HouseBuild. Из каталога строят деревни и города (Quarter, Folk) и отряд игрока (CabinPlan).
## Ключ участка: "s" или "l", имя, цифра раскраски: «sdutch2».

## w, d - стены снаружи, fl - этажей, rich - достаток 0-3, at - где такие стоят, by - уклады, skin - кладка [низ, верх], front - окна и
## двери по фасаду снизу вверх: w - окно, D - дверь, B - дверь на балкон или галерею, G - витрина, точка - глухо. pitch - высота конька
## в долях половины пролёта, chim - труба, dorm - слуховых окон, frame - на каких этажах фахверк, tones - цвета стен.
static var BOOK: Dictionary = {
	"kurna": {"n": "Курная изба", "about": "Бедный сруб: одно окошко, дым выходит под крышей", "w": 5.0, "d": 4.4, "fl": 1, "rich": 0, "at": ["farm", "village"], "by": ["wood"], "skin": ["log"], "front": ["wD"], "ridge": "x", "roof": ["thatch", "shingle"], "pitch": 0.9, "win": [0.55, 0.50], "bare": 1, "chim": ""},
	"izba": {"n": "Изба с сенями", "about": "Горница и холодные сени под одной крышей, резные наличники, крыльцо", "w": 6.6, "d": 4.6, "fl": 1, "rich": 1, "at": ["farm", "village", "town"], "by": ["wood"], "skin": ["log"], "front": ["ww.D"], "ridge": "x", "roof": ["thatch", "shingle"], "pitch": 0.95, "cap": "carved", "barge": 1, "horse": 1, "cross": 0.72, "porch": "porch"},
	"five": {"n": "Пятистенок", "about": "Большая изба, поделённая пятой стеной на две тёплые комнаты", "w": 8.2, "d": 5.0, "fl": 1, "rich": 2, "at": ["farm", "village", "town"], "by": ["wood"], "skin": ["log"], "front": ["wwDww"], "ridge": "x", "roof": ["shingle", "thatch"], "pitch": 0.95, "cap": "carved", "barge": 1, "horse": 1, "cross": 0.62, "porch": "porch"},
	"mezon": {"n": "Дом с мезонином", "about": "Обшит тёсом, над серединой светёлка с балконом", "w": 8.6, "d": 5.6, "fl": 1, "rich": 3, "at": ["village", "town"], "by": ["wood", "stone"], "skin": ["board"], "front": ["wwDww"], "ridge": "x", "roof": ["shingle", "tiles"], "pitch": 0.72, "cap": "pediment", "lat": "grid", "mez": 4.4, "tones": ["d9c48a", "c9a27a", "a9b89a", "b7c4c8"]},
	"hata": {"n": "Хата-мазанка", "about": "Белёные глиняные стены, высокая солома, ставни и завалинка", "w": 6.8, "d": 4.6, "fl": 1, "rich": 0, "at": ["farm", "village"], "by": ["wood", "adobe"], "skin": ["plaster"], "front": ["w.Dw"], "ridge": "x", "roof": ["thatch"], "pitch": 1.1, "eave": 0.75, "socle": "8a5a3c", "bank": 1, "tones": ["f4efe2", "f2ead6", "eef0ea", "f3e6cf"]},
	"cottage": {"n": "Английский коттедж", "about": "Толстая солома, ромбы стёкол в свинце, труба на торце", "w": 6.8, "d": 4.8, "fl": 1, "rich": 1, "at": ["farm", "village"], "by": ["stone", "wood"], "skin": ["ashlar"], "front": ["w.Dw"], "ridge": "x", "roof": ["thatch", "shingle"], "pitch": 1.15, "eave": 0.65, "cap": "lintel", "lat": "diamond", "bare": 1, "chim": "side", "dorm": 2, "porch": "hood"},
	"cruck": {"n": "Фахверковый коттедж", "about": "Дубовый каркас, белёные простенки, солома", "w": 6.6, "d": 4.8, "fl": 1, "rich": 1, "at": ["farm", "village"], "by": ["stone", "wood"], "skin": ["plaster"], "front": ["wD.w"], "ridge": "x", "roof": ["thatch", "tiles"], "pitch": 1.05, "eave": 0.6, "lat": "diamond", "bare": 1, "frame": [0], "chim": "side", "tones": ["f2e8d2", "f0dcb8", "ecd9c0", "f4eee0"]},
	"cape": {"n": "Дом поселенцев", "about": "Обшит доской, труба посередине, две светёлки в крыше", "w": 7.4, "d": 5.2, "fl": 1, "rich": 1, "at": ["farm", "village", "port"], "by": ["wood", "stone"], "skin": ["board"], "front": ["wwDww"], "ridge": "x", "roof": ["shingle"], "pitch": 1.0, "cap": "ledge", "lat": "grid", "chim": "mid", "dorm": 2, "tones": ["c8c0b0", "b8a07a", "9db0a8", "d9c9a4"]},
	"farm": {"n": "Фермерский дом", "about": "Два этажа, пять окон в ряд, трубы по торцам", "w": 8.4, "d": 5.6, "fl": 2, "rich": 2, "at": ["farm", "village", "town"], "by": ["stone", "wood"], "skin": ["brick_red"], "front": ["wwDww", "wwwww"], "ridge": "x", "roof": ["tiles", "shingle"], "pitch": 0.85, "cap": "brow", "lat": "grid", "bare": 1, "chim": "two", "porch": "hood"},
	"chalet": {"n": "Горный дом", "about": "Каменный низ, дощатый верх, балкон во весь фасад и широкие свесы", "w": 7.2, "d": 6.0, "fl": 2, "rich": 2, "at": ["farm", "village"], "by": ["stone", "wood"], "skin": ["ashlar", "board"], "front": ["wDw", "wBw"], "ridge": "z", "roof": ["shingle"], "pitch": 0.55, "eave": 0.9, "verge": 1.35, "cap": "ledge", "balc": 6.8, "rail": "slat", "barge": 1, "tones": ["b98a5a", "a87a4c", "c59a68", "9c7450"]},
	"fisher": {"n": "Дом рыбака", "about": "Дощатый домик у воды: крашеные стены, навес для сетей", "w": 5.4, "d": 4.4, "fl": 1, "rich": 0, "at": ["village", "port"], "by": ["wood", "stone"], "skin": ["board"], "front": ["wD"], "ridge": "z", "roof": ["shingle", "thatch"], "pitch": 0.9, "porch": "veranda", "rail": "cross", "tones": ["b5523c", "d8c9a4", "6f94a6", "d3a24a"]},
	"pile": {"n": "Дом на сваях", "about": "Дерево и пальмовый лист, веранда с лестницей: паводок проходит снизу", "w": 5.4, "d": 4.8, "fl": 1, "rich": 1, "at": ["farm", "village", "port", "town"], "by": ["stilt"], "skin": ["board"], "front": ["wDw"], "ridge": "x", "roof": ["thatch"], "pitch": 1.1, "eave": 0.8, "lat": "slats", "lift": 1.45, "porch": "veranda", "rail": "cross", "chim": "", "tones": ["c9a765", "b9935a", "d3b578", "a98650"]},
	"longpile": {"n": "Большой дом на сваях", "about": "Дом старейшины: резные доски по крыше, широкая веранда", "w": 7.8, "d": 5.2, "fl": 1, "rich": 2, "at": ["village", "town"], "by": ["stilt"], "skin": ["board"], "front": ["wwDww"], "ridge": "x", "roof": ["thatch", "tiles"], "pitch": 1.15, "eave": 0.8, "lat": "slats", "lift": 1.45, "porch": "veranda", "rail": "turned", "barge": 1, "chim": "", "tones": ["8f5f3c", "a4683e", "7d5a40", "b07a48"]},
	"mud": {"n": "Глинобитный дом", "about": "Толстые глиняные стены, плоская крыша на брёвнах, решётки в окнах", "w": 6.0, "d": 4.8, "fl": 1, "rich": 0, "at": ["farm", "village"], "by": ["adobe"], "skin": ["mud"], "front": ["w.D"], "ridge": "z", "roof": ["flat"], "lat": "slats", "bare": 1, "win": [0.7, 0.7], "chim": "", "tones": ["d6ab74", "cf9f68", "dcb888", "c99a6c"]},
	"terrace": {"n": "Глиняный дом с террасой", "about": "Низ глухой, верх открыт галереей на улицу", "w": 6.8, "d": 5.6, "fl": 2, "rich": 2, "at": ["village", "town", "city"], "by": ["adobe"], "skin": ["mud"], "front": ["w.D", "wBw"], "ridge": "z", "roof": ["flat"], "lat": "slats", "bare": 1, "balc": 6.4, "awn": 1, "rail": "turned", "chim": "", "tones": ["e2c396", "d6ab74", "ecdcc0", "d8b488"]},
	"court": {"n": "Белёный южный дом", "about": "Побелка, арки над окнами, решётки и балкон", "w": 6.8, "d": 6.0, "fl": 2, "rich": 3, "at": ["town", "city", "port"], "by": ["adobe", "stone"], "skin": ["plaster"], "front": ["wDw", "wBw"], "ridge": "x", "roof": ["tiles", "flat"], "pitch": 0.5, "cap": "arch", "lat": "slats", "balc": 2.6, "tones": ["f6f0e2", "f3e2c2", "f0d6b4", "eaeee6"]},
	"timber": {"n": "Фахверковый дом", "about": "Верх нависает над улицей, дубовые раскосы, острый щипец", "w": 6.4, "d": 6.0, "fl": 2, "rich": 1, "at": ["village", "town", "city"], "by": ["wood", "stone"], "skin": ["ashlar", "plaster"], "front": ["wDw", "w.w"], "ridge": "z", "roof": ["tiles", "shingle"], "pitch": 1.1, "eave": 0.45, "lat": "lead", "bare": 1, "frame": [1], "jetty": 0.22, "gwin": 1, "tones": ["f1e3c6", "f0cf9a", "ecd9c0", "e8c9a4"]},
	"guild": {"n": "Высокий фахверковый дом", "about": "Три этажа уступами, под щипцом балка подъёмника", "w": 6.6, "d": 6.2, "fl": 3, "rich": 2, "at": ["town", "city"], "by": ["wood", "stone"], "skin": ["ashlar", "plaster"], "front": ["wDw", "www", "w.w"], "ridge": "z", "roof": ["tiles"], "pitch": 1.2, "eave": 0.45, "lat": "lead", "bare": 1, "frame": [1, 2], "jetty": 0.18, "gwin": 1, "hoist": 1, "tones": ["f3e6cb", "e9b98c", "d9c79a", "c9d3bc"]},
	"dutch": {"n": "Голландский дом", "about": "Узкий кирпичный фасад, ступенчатый щипец, высокие окна со ставнями", "w": 6.0, "d": 6.6, "fl": 3, "rich": 2, "at": ["town", "city", "port"], "by": ["stone", "wood"], "skin": ["brick_brown"], "front": ["wDw", "w.w", "w.w"], "ridge": "z", "roof": ["tiles"], "pitch": 1.15, "eave": 0.25, "cap": "arch", "lat": "cross", "stepped": 1, "gwin": 1, "hoist": 1, "chim": "back", "bricks": ["brick_brown", "brick_red", "brick_yellow", "brick_red"]},
	"brick": {"n": "Кирпичный городской дом", "about": "Ровные ряды подъёмных окон, белый карниз, слуховые окна", "w": 6.6, "d": 6.2, "fl": 3, "rich": 2, "at": ["town", "city", "port"], "by": ["stone", "wood"], "skin": ["brick_red"], "front": ["wDw", "www", "www"], "ridge": "x", "roof": ["tiles", "shingle"], "pitch": 0.8, "cap": "brow", "lat": "grid", "bare": 1, "cornice": 1, "portal": 1, "dorm": 2, "chim": "two", "bricks": ["brick_red", "brick_brown", "brick_yellow", "brick_red"]},
	"burgher": {"n": "Каменный городской дом", "about": "Каменный низ, крашеный верх, пояса, ставни и балкон", "w": 6.4, "d": 6.0, "fl": 3, "rich": 2, "at": ["town", "city", "port"], "by": ["stone", "adobe", "wood"], "skin": ["ashlar", "plaster"], "front": ["wDw", "wBw", "w.w"], "ridge": "z", "roof": ["tiles"], "pitch": 0.8, "eave": 0.3, "cap": "arch", "balc": 2.2, "belt": 1, "quoin": 1, "gwin": 1, "tones": ["f0cf9a", "f3bb9b", "bcd3c4", "f1e3c6"]},
	"shop": {"n": "Лавка с жильём", "about": "Внизу витрина, прилавок и навес, наверху живёт хозяин", "w": 6.8, "d": 6.0, "fl": 2, "rich": 1, "at": ["town", "city", "port"], "by": ["stone", "wood", "adobe"], "skin": ["ashlar", "plaster"], "front": ["GD", "w.w"], "ridge": "z", "roof": ["tiles"], "pitch": 0.85, "eave": 0.3, "cap": "ledge", "lat": "grid", "belt": 1, "quoin": 1, "awning": 1, "porch": "stall", "gwin": 1, "tones": ["ecd27c", "f0cdb4", "c7d6c0", "f1e3c6"]},
	"master": {"n": "Дом ремесленника", "about": "Внизу мастерская с широким окном, над ней жильё", "w": 6.2, "d": 6.0, "fl": 2, "rich": 1, "at": ["village", "town", "city"], "by": ["wood", "stone"], "skin": ["brick_brown", "plaster"], "front": ["GD", "w.w"], "ridge": "x", "roof": ["tiles", "shingle"], "pitch": 0.95, "lat": "lead", "bare": 1, "frame": [1], "jetty": 0.18, "dorm": 1, "tones": ["f1e3c6", "e6c79c", "dcd2b4", "efd3b0"]},
	"rent": {"n": "Доходный дом", "about": "Четыре этажа квартир и мансарда: тесно, зато в середине города", "w": 7.0, "d": 6.2, "fl": 4, "rich": 1, "at": ["city", "port"], "by": ["stone", "wood", "adobe"], "skin": ["ashlar", "plaster"], "front": ["wDw", "www", "www", "www"], "ridge": "x", "roof": ["tiles"], "pitch": 0.9, "curb": 1, "cap": "ledge", "bare": 1, "belt": 1, "dorm": 2, "chim": "two", "tones": ["e8d8b8", "d9c3a0", "cfd4c4", "e6bfa2"]},
	"trade": {"n": "Купеческий особняк", "about": "Портал, балкон с остеклёнными дверями, мансарда", "w": 7.4, "d": 6.6, "fl": 3, "rich": 3, "at": ["town", "city", "port"], "by": ["stone", "wood", "adobe"], "skin": ["ashlar", "plaster"], "front": ["wDw", "wBw", "www"], "ridge": "x", "roof": ["tiles"], "pitch": 0.9, "curb": 1, "cap": "pediment", "lat": "grid", "bare": 1, "balc": 3.4, "belt": 1, "quoin": 1, "cornice": 1, "portal": 1, "dorm": 3, "chim": "two", "tones": ["f3d9a4", "e9b8a0", "b9cfd2", "f2ead8"]},
	"creole": {"n": "Дом с верандой", "about": "Колониальный дом: веранда во всю ширину, двери со стеклом", "w": 7.4, "d": 5.4, "fl": 1, "rich": 2, "at": ["farm", "village", "port"], "by": ["adobe", "stilt", "stone"], "skin": ["board"], "front": ["wDw"], "ridge": "x", "roof": ["shingle", "tiles"], "pitch": 0.85, "cap": "ledge", "lat": "grid", "porch": "veranda", "rail": "turned", "glass": 1, "chim": "side", "tones": ["f2ead8", "e9d29a", "bcd3c4", "e8b79a"]},
	"gallery": {"n": "Дом с галереями", "about": "Два яруса галерей на колоннах, на каждый выходят остеклённые двери", "w": 8.4, "d": 5.8, "fl": 2, "rich": 3, "at": ["village", "town", "city", "port"], "by": ["adobe", "stone", "stilt"], "skin": ["plaster"], "front": ["wDw", "wBw"], "ridge": "x", "roof": ["tiles", "shingle"], "pitch": 0.75, "cap": "ledge", "lat": "grid", "porch": "gallery", "rail": "turned", "glass": 1, "chim": "two", "tones": ["f3e6cb", "ecd27c", "d5e0d2", "f0cdb4"]},
	"manor": {"n": "Усадьба с колоннами", "about": "Портик в четыре колонны, парадная дверь, два ряда высоких окон", "w": 11.0, "d": 7.0, "fl": 2, "rich": 3, "at": ["farm", "village", "town"], "by": ["wood", "stone", "adobe"], "skin": ["plaster"], "front": ["wwDww", "wwBww"], "ridge": "x", "roof": ["tiles", "shingle"], "pitch": 0.62, "cap": "pediment", "lat": "grid", "bare": 1, "porch": "portico", "cornice": 1, "quoin": 1, "belt": 1, "chim": "two", "tones": ["f2d58c", "f4eee0", "d9e2dc", "efc9a8"]},
}
const LEAF: Array[String] = ["4f7f7a", "9e3f2e", "3f5f8a", "5f7a48"]  # ставни и двери по раскраске
const TILE: Array[String] = ["", "b5563c", "8f4a3a", "c0704a"]
const RANK: Array[String] = ["farm", "village", "town", "city"]
const FORE: Dictionary = {"porch": 1.75, "veranda": 1.9, "gallery": 2.0, "portico": 2.2, "stall": 1.5, "hood": 0.9}

static var _made: Dictionary = {}
static var _lock := Mutex.new()  # чертят и в рабочем потоке


# --- спросить


static func id_of(key: String) -> String:
	return Ruins.plain(key).substr(1).rstrip("0123456789")


static func has(key: String) -> bool:
	return BOOK.has(id_of(key))


static func title(id: String) -> String:
	return Lang.t(str(BOOK[id].n))


static func key_of(id: String, no: int) -> String:
	var q: Dictionary = BOOK[id]
	return "%s%s%d" % ["s" if str(q.skin[0]) == "ashlar" or str(q.skin[0]).begins_with("brick") or "city" in q.at else "l", id, posmod(no, 4)]


## Стены: x вдоль улицы, y в глубину.
static func size(id: String) -> Vector2:
	return Vector2(BOOK[id].w, BOOK[id].d)


## Сколько дом занимает перед фасадом: крыльцо, веранда, портик.
static func fore(id: String) -> float:
	return float(FORE.get(BOOK[id].get("porch", ""), 0.0))


## Место под дом со свесами, крыльцом и шагом у двери.
static func lot(id: String) -> Vector2:
	var q: Dictionary = BOOK[id]
	var side := 0.3 if "city" in q.at else 0.6
	return Vector2(float(q.w) + side * 2.0, float(q.d) + 0.7 + maxf(1.0, fore(id) + 0.9 + (2.2 if q.has("lift") else 0.0)))


static func storey(id: String) -> float:
	return 2.4 if str(BOOK[id].skin[0]) == "log" else 2.8


## Высота до конька.
static func high(id: String) -> float:
	var q: Dictionary = BOOK[id]
	var span := float(q.w if q.ridge == "z" else q.d)
	return float(q.get("lift", 0.0)) + int(q.fl) * storey(id) + (1.1 if q.roof[0] == "flat" else span * 0.5 * float(q.get("pitch", 0.85))) + (2.4 if q.has("mez") else 0.3)


# --- что где строят


## Из каких видов сложено это поселение: до десяти разных ключей, иначе в городе росли бы вызовы отрисовки.
## v - {id, style}, rank - 0 хутор, 1 деревня, 2 городок, 3 город; port - у моря.
static func set_of(v: Dictionary, rank: int, port := false) -> Array[String]:
	var out: Array[String] = []
	var style := str(v.get("style", "wood"))
	if style == "tent" and rank < 2:
		return ["ltent0", "ltent1"] as Array[String]
	var like := "wood" if style == "tent" else style
	var place := RANK[clampi(rank, 0, 3)]
	var ids: Array = BOOK.keys().filter(func(id: String) -> bool: return like in BOOK[id].by and (place in BOOK[id].at or port and "port" in BOOK[id].at))
	var seed_ := hash(str(v.get("id", "")) + "book")
	ids.sort_custom(func(a: String, b: String) -> bool: return hash([seed_, a]) < hash([seed_, b]))
	var most: int = [4, 7, 9, 10][clampi(rank, 0, 3)]
	# Каждый вид - одной-двумя раскрасками.
	for turn in 2:
		for id: String in ids:
			if out.size() < most:
				out.append(key_of(id, absi(hash([seed_, id])) % 4 + turn * 2))
	return out


## Дом для участка i. before - ключи соседей: рядом одинаковых не ставим. wide - ширина участка, 0 - любая.
static func pick(v: Dictionary, rank: int, i: int, before: Array = [], port := false, wide := 0.0) -> String:
	var all := set_of(v, rank, port)
	var ok: Array = all.filter(func(k: String) -> bool: return wide <= 0.0 or not has(k) or lot(id_of(k)).x <= wide + 0.01)
	if ok.is_empty():
		ok = [all[0]]
		for k: String in all:
			if has(k) and lot(id_of(k)).x < lot(id_of(ok[0])).x:
				ok[0] = k
	var fresh: Array = ok.filter(func(k: String) -> bool: return not k in before)
	if not fresh.is_empty():
		ok = fresh
	# Бедных домов больше, чем богатых.
	var bag := []
	for k: String in ok:
		for n in (3 if not has(k) else 4 - int(BOOK[id_of(k)].rich)):
			bag.append(k)
	return bag[absi(hash([str(v.get("id", "")), "lot", i])) % bag.size()]


## Дома у огня: в них живут поимённые жители, поэтому одна комната и дверь прямо на улицу. k - house или rich, i - номер двора.
const HEARTH: Dictionary = {
	"wood": {"house": ["kurna", "izba", "hata", "izba", "cape"], "rich": ["izba", "cape", "cruck"]},
	"stone": {"house": ["cruck", "cottage", "cape"], "rich": ["cottage", "cape"]},
	"adobe": {"house": ["mud", "hata", "mud"], "rich": ["hata", "creole"]},
	"stilt": {"house": ["pile"], "rich": ["pile", "creole"]},
}


## Ключ дома для двора деревни или пусто: у кочевников чумы, а у поселений из старых записей всё прежнее.
static func yard(v: Dictionary, k: String, i: int) -> String:
	if not v.has("hist") or not k in ["house", "rich"] or not HEARTH.has(v.style):
		return ""
	var had: Dictionary = v.get("yards", {})
	if had.has(str(i)):
		return had[str(i)]
	var list: Array = HEARTH[v.style][k]
	var n := absi(hash(str(v.id) + "yard")) + i
	return key_of(list[n % list.size()], n / list.size() + i)


static var _ahead: Dictionary = {}  # дома, что чертит или уже начертил рабочий поток: ключ -> готов ли


## Начерчены ли дома, один из которых встанет в деревне следующим; нет - их чертит рабочий поток. Дом с обстановкой разом - рывок.
static func soon(v: Dictionary) -> bool:
	var ok := true
	for k: String in ["house", "rich"]:
		var key := yard(v, k, (v.plots as Array).size())
		if key == "" or _ahead.get(key, false):
			continue
		ok = false
		if not _ahead.has(key):
			_ahead[key] = false
			G.job(func() -> void:
				pieces(key, true)
				(func() -> void: _ahead[key] = true).call_deferred(), false, Vector3.INF, false)
	return ok


# --- дом по ключу


static func made(key: String, open := false) -> Dictionary:
	key = Ruins.plain(key)
	var name := key + ("o" if open else "")
	_lock.lock()
	var got: Dictionary = _made.get(name, {})
	_lock.unlock()
	if got.is_empty():
		got = HouseBuild.build({"kind": id_of(key), "tone": int(key.right(1)), "open": open})
		_lock.lock()
		_made[name] = got
		_lock.unlock()
	return got


## Детали дома для деревни и города, вместе с обстановкой.
## lot - номер участка: у соседей в одинаковых домах внутри по-разному, а очаг под трубой на месте.
static func pieces(key: String, open := false, lot := 0) -> Array:
	var h := made(key, open)
	var out := []
	for q: Array in h.out + furnish(h, int(Ruins.plain(key).right(1)), lot):
		# Всё сбито гвоздями и сложено на растворе, как и у отряда: см. CabinPlan._finish.
		var data: Dictionary = (q[3] as Dictionary).duplicate()
		data.nail = true
		if not data.has("cab"):
			data.cab = 1 if q[0] != "beam" else 2 if (q[2] as Vector3).x > 0.6 else 4
		out.append([q[0], q[1], q[2], data])
	return out


## Обстановка всех комнат дома: внизу живут и торгуют, наверху спят. no - чтобы у соседей всё стояло по-разному.
static func furnish(h: Dictionary, no: int, lot := 0) -> Array:
	var q: Dictionary = h.q
	var way := HouseBuild.ways(h)
	var out := []
	for i in (h.rooms as Array).size():
		var r: Dictionary = (h.rooms[i] as Dictionary).duplicate()
		if r.use == "hall":
			continue
		if i > 0 and not r.has("inner"):
			r.use = "bed"
			r.erase("door")
		out.append_array(Rooms.fit(r, way, mini(int(q.rich), 2), no + i * 7 + (lot % 12 * 5 if i > 0 else 0), 0.16 if h.logs else Arch.T))
	return out


## Готовый дом из настоящих деталей в этом месте мира, с обстановкой: для съёмки и проверок. t - середина пола, фасад в -z.
## {ids, box - габарит в мире, inside - глаза внутри, look - куда смотреть, front - точка перед фасадом, home - чертёж}.
static func stand(id: String, t: Transform3D, _style := "", no := 0) -> Dictionary:
	var key := key_of(id, no)
	var h := made(key)
	var ids: Array[int] = []
	var list := []
	if float(h.lift) <= 0.0:
		var f := float(h.fore)
		var s := Quarter._foot(key)
		list.append(["block", Transform3D(Basis.IDENTITY, Vector3(0, -0.9, 0)), Vector3(s.x, 1.8, s.y), {}])
		if f > 0.0:
			list.append(["block", Transform3D(Basis.IDENTITY, Vector3(0, -1.8, -(s.y + f) * 0.5)), Vector3(s.x, 3.6, f), {}])
		var x := (h.rooms[0].door as Vector3).x
		for i in 3:
			list.append(["block", Transform3D(Basis.IDENTITY, Vector3(x, -0.95 - i * 0.2, -s.y * 0.5 - f - 0.17 - i * 0.34)), Vector3(1.6, 1.5, 0.36), {}])
	list.append_array(pieces(key))
	var box := AABB(t.origin, Vector3.ZERO)
	for q: Array in list:
		if (q[3] as Dictionary).has("fire"):
			(Rooms.kindle(q[0], t * (q[1] as Transform3D), {"fire": q[3].fire, "folk": 1}) as Fire).ignite()
			continue
		var data: Dictionary = q[3]
		data.folk = 1
		if q[0] in ["barrel", "shelf", "chest"]:
			data.items = []
		var xf := t * (q[1] as Transform3D)
		ids.append(G.build.add(q[0], xf, q[2], data, true))
		var e := (q[2] as Vector3).length() * 0.5
		if e < 4.0:
			box = box.merge(AABB(xf.origin - Vector3.ONE * e * 0.7, Vector3.ONE * e * 1.4))
	var r: Dictionary = h.rooms[-1 if (h.rooms[-1] as Dictionary).has("inner") else 0]
	var half: Vector2 = r.half
	var c: Vector3 = r.c
	return {"ids": ids, "box": box, "inside": t * (c + Vector3(-half.x * 0.72, 1.62, -half.y * 0.72)), "look": t * (c + Vector3(half.x * 0.7, 0.8, half.y * 0.7)), "front": t * Vector3(-float(h.w) * 0.55, 1.9, -float(h.d) * 0.5 - high(id) * 1.25 - 2.0), "home": h}


## Комнаты: {c, half, door, use, holes, busy, keep, hatch}, см. Rooms.
static func rooms(key: String) -> Array:
	return made(key).rooms


## Объёмы для дальней модели: [обвод стен, низ, верх, цвет, вид, высота крыши, конёк, кладка].
static func blocks(key: String) -> Array:
	return made(key).blocks
