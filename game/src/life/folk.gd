class_name Folk
extends Node3D
## Деревни: где стоят, что строят, что умеют и чем торгуют. Растут сами, а у игрока учатся быстрее.

const CELL := 380.0
const PLOT: Array[String] = ["", "r", "h"]  # места одной клетки: первое, второе у реки и хутор на отшибе
static var NAMES_M: Array[String] = Lang.list(["Мирон", "Остап", "Лука", "Тихон", "Савва", "Богдан", "Аким", "Ждан", "Рустам", "Амар", "Тао", "Кито", "Юрий", "Гаврила", "Ларс", "Омар", "Егор", "Фома", "Гордей", "Захар", "Прохор", "Елисей", "Назар", "Матвей", "Глеб", "Демьян", "Игнат", "Макар", "Семён", "Фёдор", "Арсен", "Данила"])
static var NAMES_F: Array[String] = Lang.list(["Агата", "Злата", "Марфа", "Устинья", "Лада", "Дарина", "Аиша", "Лейла", "Мэй", "Найя", "Ульяна", "Веста", "Ингрид", "Зоя", "Амина", "Тамара", "Варвара", "Дарья", "Анфиса", "Василиса", "Прасковья", "Ксения", "Софья", "Вера", "Любава", "Настасья", "Пелагея", "Алёна", "Рада", "Мила", "Фаина", "Ольга"])
static var PLACES: Array[String] = Lang.list(["Берёзовка", "Каменка", "Заречье", "Высокий Яр", "Липки", "Ольховка", "Тихая Заводь", "Семь Сосен", "Глинище", "Ветреная", "Медвежий Угол", "Соляной Брод", "Песчанка", "Рассвет", "Дальняя", "Подгорье", "Синий Мыс", "Кедровка", "Луговая", "Старая Пристань", "Сосновка", "Дубрава", "Малиновка", "Журавли", "Белый Камень", "Крутояр", "Верхний Луг", "Озёрная", "Рыбачья", "Ключи", "Хмелёвка", "Вишнёвка", "Орехово", "Гусиный Плёс", "Боровая", "Старый Брод", "Новосёлки", "Три Дуба", "Лебяжье", "Калиновка", "Родники", "Тростники", "Холмы", "Красный Яр", "Мельничная", "Перекаты", "Сухой Лог", "Чайкино", "Косогор"])  # сорок девять: см. _named
const STYLE: Dictionary = {
	"wood": {"wall": "log", "roof": "thatch", "cloth": [Color("c94f3a"), Color("efe4cf"), Color("6b7f4a"), Color("4f8f8a"), Color("d9a441")], "skin": Color(1.0, 0.97, 0.94), "crop": ["wheat", "cabbage", "carrot"], "sell": ["plank", "log", "honey", "hide", "bread", "rope"], "buy": ["ingot_iron", "salt", "glass"], "pet": "sheep"},
	"stone": {"wall": "block", "roof": "tiles", "cloth": [Color("7a6296"), Color("efe4cf"), Color("a63f35"), Color("35557f"), Color("b9835a")], "skin": Color(0.97, 0.90, 0.84), "crop": ["wheat", "potato", "flax"], "sell": ["block", "coal", "ore_iron", "cheese", "wool", "mortar"], "buy": ["plank", "meat_smoked", "cloth"], "pet": "goat"},
	"adobe": {"wall": "adobe", "roof": "flat", "cloth": [Color("e8dcc0"), Color("c9763a"), Color("4a7d86"), Color("b9402f"), Color("d9b44a")], "skin": Color(0.72, 0.55, 0.42), "crop": ["corn", "melon", "cotton"], "sell": ["adobe", "cotton", "melon", "salt", "sand", "pot"], "buy": ["plank", "bucket_water", "ingot_copper"], "pet": "camel"},
	"stilt": {"wall": "bamboo", "roof": "thatch", "cloth": [Color("d9653a"), Color("3f8a6a"), Color("e2c15a"), Color("8a3a5a"), Color("4a6a9a")], "skin": Color(0.80, 0.63, 0.48), "crop": ["rice", "tea", "corn"], "sell": ["bamboo", "rice", "tea", "banana", "fish_smoked", "medicine"], "buy": ["ingot_iron", "salt", "glass"], "pet": "chicken"},
	"tent": {"wall": "tent", "roof": "", "cloth": [Color("8a6a4c"), Color("c9b08a"), Color("6a5444"), Color("a4553a"), Color("d8d0c0")], "skin": Color(0.90, 0.76, 0.64), "crop": ["cabbage"], "sell": ["hide", "coat_fur", "meat_smoked", "bone", "fat", "hat_fur"], "buy": ["firewood", "grain", "tea"], "pet": "dog"},
}
const PRICE: Dictionary = {"candle": 2, "lamp": 5, "lamp_dish": 3, "candlestick": 12, "candelabra": 30, "sconce": 18, "lantern_wall": 36, "lantern_post": 38, "lamp_tin": 20, "lamp_deck": 22, "lamp_anchor": 44, "lamp_cabin": 50, "lamp_stern": 110, "lamp_street": 50, "chandelier_wheel": 40, "chandelier": 90, "brazier": 36, "pumpkin_lamp": 6, "chain": 8, "shell": 1, "beads": 12, "log": 4, "plank": 1, "hide": 5, "leather": 9, "honey": 8, "bread": 5, "rope": 2, "salt": 4, "glass": 7, "block": 2, "coal": 3, "ore_iron": 6, "ore_copper": 4, "ore_tin": 5, "ore_gold": 22, "cheese": 9, "wool": 4, "mortar": 2, "cloth": 9, "adobe": 1, "brick": 1, "cotton": 3, "melon": 5, "sand": 1, "pot": 4, "bamboo": 1, "rice": 2, "tea": 4, "banana": 2, "medicine": 30, "coat_fur": 60, "hat_fur": 18, "bone": 2, "fat": 3, "firewood": 1, "grain": 1, "ingot_iron": 14, "ingot_copper": 9, "ingot_bronze": 13, "ingot_tin": 9, "ingot_steel": 34, "ingot_gold": 60, "crystal": 18, "map": 15, "book": 14, "lantern": 34, "musket": 190, "cannon": 150, "anvil": 60, "gunpowder": 5, "bullet": 1, "arrow": 1, "bow": 20, "compass": 40, "spyglass": 60, "chart": 60, "saddle": 48, "nails": 1, "stick": 0, "stone": 0, "dirt": 0, "fiber": 0, "gravel": 0, "clay": 1, "feather": 1, "meat": 4, "meat_cooked": 6, "meat_smoked": 6, "fish_smoked": 6, "bucket_water": 3, "window": 20, "door": 9, "brick_raw": 0, "berries": 1, "coin": 1}
static var KNOW: Dictionary = Lang.deep({"brick": "обжигать кирпич", "glass": "делать окна со стеклом", "iron": "плавить железо", "ship": "строить корабли", "tiles": "крыть черепицей", "lamp": "делать фонари"})

var villages: Dictionary = {}  # "x,z" -> данные
var people: Array[Person] = []
var _none: Dictionary = {}
var _walked: Dictionary = {}  # хутора, которых нет в старом мире: там игрок уже ходил и видел пустое место
var born: Array[String] = []  # деревни, что основали люди игрока: их нет на карте по сиду
var _t := 2.0
var _bt := 0.0
var _at := 0.0
var _owing: Array[Dictionary] = []  # деревни впереди, которым есть что достроить
var _live: Dictionary = {}
var feud := Feud.new()
var war := War.new()
var trek := Trek.new()
var exodus := Exodus.new()
var gossip := Gossip.new()
var grudge := Grudge.new()
var defend := Defend.new()
var brigade := Brigade.new()  # пожар тушат всей деревней
var hole := Hole.new()
var seize := Seize.new()
var graves := Graves.new()
var tents := Tents.new()  # шалаши ставят и снимают руками
var farewell := Farewell.new()  # проводы погибших
var lading := Lading.new()
var refit := Refit.new()  # снарядить судно с берега и разгрузить до корпуса
var shops := Shops.new()
var lumber := Lumber.new()
var caravan := Caravan.new()
var harbor := Harbor.new()
var deeds := Deed.new()
var trespass := Trespass.new()
var culprit := Culprit.new()
var enlist := Enlist.new()
var jail := Jail.new()
var outcry := Outcry.new()  # всё, что игрок делает не со своим: кто видел и кто что делает
var trial := Trial.new()  # суд у старосты
var debts := Debt.new()  # штрафы и отработка, см. Debt
var dockside := Dockside.new()
var beach := Beach.new()
var freight := Freight.new()
var parcel := Parcel.new()  # покупки из лавок в пути
var tavern := Tavern.new()
var gang := Gang.new()
var quarter := Quarter.new()
var wharf_of := ""  # для проверок: из чего ставить мостки
var _scouting := {}  # деревни, которым сейчас ищут место под порт
var fate := Fate.new()
var throng := Throng.new()
var cannonade := Cannonade.new()  # обстрел с судов: дома вдали и люди под огнём
var deckhands := Deckhands.new()
var shore := Shore.new()
var elder := Elder.new()
var report := Report.new()
var garb: Dictionary = {}  # форма своих людей, см. Squad.form
var squad := Squad.new()
var choir := Choir.new()  # песни отряда
var crew := Squad.new(true)
var fleet := Flotilla.new()
var seas := Seas.new()
var era: Dictionary = {}  # что уже умеет сам игрок и где научился, [день, x, z]: деревни не обгоняют его. См. Ages


## Лучший металл, который освоил сам игрок: дальше него деревни не уходят.
static func reach() -> int:
	var best := 0
	for i in range(1, 5):
		if G.game.known.has("ingot_" + str(Items.METALS.keys()[i])):
			best = i
	return best


## До какого металла деревня дошла: 0 камень, 1 медь, 2 бронза, 3 железо, 4 сталь. Растёт трудом кузнеца, но не дальше игрока.
static func tier(v: Dictionary) -> int:
	return int(v.get("tier", 0))


## Инструмент этой деревни.
static func arm(v: Dictionary, kind: String) -> String:
	if kind == "":
		return ""
	var m: String = Items.METALS.keys()[clampi(tier(v), 0, 4)]
	if kind == "saw" and m == "stone":
		m = "copper"
	return "%s_%s" % [kind, m]


static func price(id: String) -> int:
	if PRICE.has(id):
		return PRICE[id]
	var d := Items.get_def(id)
	if d.has("tool") and d.tool.has("metal"):
		return {"stone": 3, "copper": 16, "bronze": 26, "iron": 36, "steel": 80}[d.tool.metal]
	if d.has("food"):
		return maxi(1, int(float(d.food.fill) / 5.0))
	return maxi(1, int(ceilf(float(d.get("w", 1.0)) * 1.5)))


static var _ids := {}  # клетка -> имена её мест


## Имя места: спрашивают их сотнями за раз, а складывать строки долго. Зовут и рабочие потоки - им таблицу не трогать.
static func id_of(c: Vector2i, n: int) -> String:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return "%d,%d" % [c.x, c.y] + PLOT[n]
	var all: Variant = _ids.get(c)
	if all == null:
		if _ids.size() > 4000:
			_ids.clear()
		all = PLOT.map(func(e: String) -> String: return "%d,%d" % [c.x, c.y] + e)
		_ids[c] = all
	return all[n]


## Где стояла бы деревня в этой клетке мира. Одинаково при одном сиде.
## У новых миров деревни жмутся к рекам и открытым местам: вдоль русла в клетке бывает и вторая, в глухом лесу их почти нет.
func site(c: Vector2i, n := 0) -> Dictionary:
	var k := id_of(c, n)
	if villages.has(k):
		return villages[k]
	if _none.has(k):
		return {}
	return _keep(k, _find(c, n, range(n).map(func(i: int) -> Vector3: return site(c, i).get("p", Vector3.INF))))


func _keep(k: String, v: Dictionary) -> Dictionary:
	if v.is_empty() or _walked.has(k):
		_none[k] = true
		return {}
	villages[k] = v
	return v


## Клетки вокруг игрока осматривают рабочие потоки заранее: полсотни проб рельефа на клетку - это рывок.
var _looked: Dictionary = {}
var _found: Array = []
var _lock := Mutex.new()


func _scout(p: Vector3) -> void:
	_take_found()
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var n := 0
	for r in 4:
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				var o := c + Vector2i(x, z)
				if maxi(absi(x), absi(z)) != r or _looked.has(o):
					continue
				if n >= 2:
					return
				n += int(_look_at(o))


## Осмотрены ли клетки вокруг места. Нет - их осмотрит рабочий поток: соседей спрашивали разом, и двадцать пять клеток рельефа занимали
## кадр в двадцать миллисекунд. За дощечкой загрузки спешим как можем.
func scouted(p: Vector3, n: int) -> bool:
	if G.player == null or not G.player.active:
		return true
	_take_found()
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var ok := true
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			var o := c + Vector2i(x, z)
			if range(PLOT.size() if G.rules >= 3 else 1).all(func(i: int) -> bool: return ready_at(o, i)):
				continue
			ok = false
			if not _looked.has(o):
				_look_at(o)
	return ok


func _take_found() -> void:
	_lock.lock()
	var got := _found
	_found = []
	_lock.unlock()
	for q: Array in got:
		for i in PLOT.size():
			var k: String = q[0] + PLOT[i]
			if not villages.has(k) and not _none.has(k):
				_keep(k, q[1 + i])


## Отдать клетку рабочему потоку.
func _look_at(o: Vector2i) -> bool:
	_looked[o] = true
	var id := "%d,%d" % [o.x, o.y]
	if PLOT.all(func(e: String) -> bool: return villages.has(id + e) or _none.has(id + e)):
		return true
	G.job(func() -> void:
		var got_ := [id]
		var at_ := []
		for i in PLOT.size():
			got_.append(_find(o, i, at_) if i == 0 or G.rules >= 3 else {})
			at_.append(got_[-1].get("p", Vector3.INF))
		_lock.lock()
		_found.append(got_)
		_lock.unlock(), false, Vector3.INF, false)
	return true


## Есть ли такая деревня. Матрос бывает родом оттуда, где игрок ещё не был: в записи её нет, но место и имя у неё те же от зерна мира.
## Без этого после загрузки его не было бы на судне, а с ним - рук у вёдер и мешков.
func knows(id: String) -> bool:
	if villages.has(id):
		return true
	var n := maxi(0, PLOT.find(id.right(1)))
	var c := id.trim_suffix(PLOT[n]).split(",")
	if c.size() != 2 or not c[0].is_valid_int() or not c[1].is_valid_int() or n > 0 and G.rules < 3:
		return false
	return not site(Vector2i(int(c[0]), int(c[1])), n).is_empty()


## Все деревни, что названы в записи. Сами они в ней есть, только если игрок там уже был, а суда у причала, матросы и долги бывают
## родом и оттуда, где его ещё не было. Место, имя и люди у таких те же от зерна мира: их вспоминают разом, до того как запись начнут
## разбирать, иначе всё, что на них ссылается, терялось бы молча.
static func named(d: Variant, out := {}) -> Dictionary:
	if d is Dictionary:
		for k: Variant in d:
			if k is String and _names(k):
				out[k] = true
			if not (k is String and k == "_walked"):
				named(d[k], out)
	elif d is Array:
		if d.is_empty() or d[0] is float:
			return out  # точка или поворот
		for e: Variant in d:
			named(e, out)
	elif d is String and _names(d):
		out[d] = true
	return out


static func _names(s: String) -> bool:
	var i := s.find(",")
	return i > 0 and s.length() < 13 and s.left(i).is_valid_int() and s.substr(i + 1).rstrip("rh").is_valid_int()


## Осмотрена ли клетка: нет - дело может подождать, пока до неё дойдут руки у потоков.
func ready_at(c: Vector2i, n: int) -> bool:
	var k := id_of(c, n)
	return villages.has(k) or _none.has(k)


## Имя места. По соседству одно и то же не встречается: ближе четырёх клеток номера расходятся всегда, а порядок имён
## у каждого мира свой. Жребий тянут и теперь: на нём держится всё, что тянут после.
func _named(c: Vector2i, n: int, lot: int) -> String:
	if G.rules < 8:
		return PLACES[lot % 20]  # мир начат раньше: места зовут по-прежнему
	var h := absi(hash([G.seed_value, "places"]))
	var step := 1 + h % 48
	if step % 7 == 0:
		step += 1  # с шагом, кратным семи, часть имён не выпала бы никогда
	return PLACES[posmod((n + 3 * c.x + 12 * c.y) * step + h / 49, PLACES.size())]


## Сам расчёт места: ничего вокруг не трогает, поэтому годится и для рабочего потока. n - которое это место клетки, was - где стоят прежние.
func _find(c: Vector2i, n: int, was: Array) -> Dictionary:
	var k := id_of(c, n)
	var second := n == 1
	var farm := n == 2
	var r := RandomNumberGenerator.new()
	r.seed = hash([G.seed_value, c.x, c.y, 77 + n])
	var near := G.rules >= 3
	if r.randf() < 0.12 and not near:
		return {}
	var best := {}
	var bs := 1e9
	for i in 14:
		var x := (c.x + r.randf_range(0.15, 0.85)) * CELL
		var z := (c.y + r.randf_range(0.15, 0.85)) * CELL
		var q: Dictionary = G.world.column(x, z)
		if q.height < 1.6 or q.height > 75.0 or q.river > 0.12 or q.biome in [0, 1, 10] or q.lava > -900.0:
			continue
		var lo := 1e9
		var hi := -1e9
		for a in 12:
			for rr: float in [9.0, 20.0]:
				var h := G.world.height(x + cos(a * TAU / 12) * rr, z + sin(a * TAU / 12) * rr)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		if lo < 0.8:
			continue
		var cost := hi - lo
		if near:
			var by := _by_river(x, z)
			if second and not by or was.any(func(q: Vector3) -> bool: return q != Vector3.INF and G.flat(q).distance_to(Vector2(x, z)) < (210.0 if farm else 150.0)):
				continue
			# У реки селятся охотнее, в чаще - почти никогда.
			cost += 0.0 if farm else (0.0 if by else 2.2) + (3.0 if q.biome in [3, 4, 8] and not by else 0.0)
		if cost < bs and not (near and Layout.holed(Vector2(x, z), 32.0)):
			bs = cost
			best = {"x": x, "z": z, "b": q.biome, "y": q.height}
	if near and not farm and not best.is_empty() and best.b in [3, 4, 8] and not _by_river(best.x, best.z) and r.randf() < 0.62:
		best = {}  # глухой лес
	if best.is_empty() or bs > (7.0 if not near else 8.0):
		return {}
	var st: String = {2: "wood", 3: "wood", 4: "wood", 5: "tent", 6: "adobe", 7: "adobe", 8: "stilt", 9: "stone"}.get(int(best.b), "wood")
	if st == "wood" and r.randf() < 0.3 and best.b == 2:
		st = "stone"
	var v := {"id": k, "p": Vector3(best.x, best.y, best.z), "style": st, "name": _named(c, n, r.randi()), "pop": 3 + r.randi() % 2, "done": [], "plots": [], "knows": {}, "rep": 0, "born": false, "work": 0.0, "last": G.sky.time, "queue": [], "fire": Vector3(best.x, best.y, best.z), "seen": false, "stock": {}, "coins": 60 + r.randi() % 80, "quest": {}, "stock_day": -1, "a0": r.randf() * TAU}
	if near and G.flat(v.p).length() > 1500.0 and _islet(v.p):
		if farm:
			return {}
		# Дикий остров: люди живут просто и ничего не слышали о большой земле, пока не подсмотрят у игрока.
		v.wild = true
		v.name = [Lang.t("Остров Рифов"), Lang.t("Остров Черепах"), Lang.t("Остров Пальм"), Lang.t("Остров Ветров"), Lang.t("Дымный остров"), Lang.t("Остров Раковин"), Lang.t("Остров Туманов"), Lang.t("Акулий остров")][r.randi() % 8]
		v.style = "stilt" if best.b in [7, 8, 6, 1] else "tent"
		v.pop = 4 + r.randi() % 4
	return v


## Есть ли рядом река, по которой можно ходить.
func _by_river(x: float, z: float) -> bool:
	for a in 8:
		for d: float in [45.0, 85.0]:
			if float(G.world.column(x + cos(a * TAU / 8.0) * d, z + sin(a * TAU / 8.0) * d).river) > 0.5:
				return true
	return false


## Маленький остров: вокруг почти сплошь море.
func _islet(p: Vector3) -> bool:
	var land := 0
	for a in 12:
		for d: float in [380.0, 620.0]:
			land += 1 if G.world.height(p.x + cos(a * TAU / 12.0) * d, p.z + sin(a * TAU / 12.0) * d) > 0.0 else 0
	return land < 7


func inside(p: Vector3, r: float) -> bool:
	for k: String in _live:
		if G.flat(villages[k].p).distance_to(G.flat(p)) < r:
			return true
	return false


func at(p: Vector3, r: float, all := false) -> Dictionary:
	for k: String in _live:
		if (all or not villages[k].has("empty")) and G.flat(villages[k].p).distance_to(G.flat(p)) < r:
			return villages[k]
	return {}


## Ближайшие деревни для карты и слухов.
## calm - только то, что уже осмотрено: для частых дел, которые могут и подождать. all - вместе с брошенными.
func around(p: Vector3, n: int, calm := false, all := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			for i in PLOT.size() if G.rules >= 3 else 1:
				if calm and not ready_at(c + Vector2i(dx, dz), i):
					continue
				var v := site(c + Vector2i(dx, dz), i)
				if not v.is_empty() and (all or not v.has("empty")):
					out.append(v)
	for k in born:
		if (all or not villages[k].has("empty")) and maxf(absf(villages[k].p.x - p.x), absf(villages[k].p.z - p.z)) < (n + 0.5) * CELL:
			out.append(villages[k])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.p.distance_to(p) < b.p.distance_to(p))
	return out


## Новая деревня тех, кого бросили или выгнали: сперва стоянка, потом первый дом. Пара обрастает детьми, одиночка живёт хутором.
func settle(p: Vector3, men: Array, kind: String) -> Dictionary:
	var from: Dictionary = villages.get(men[0].village, {})
	var cast := kind == "cast"
	var names: Array[String] = Exodus.BANISHED if cast else Exodus.NEW
	p.y = G.world.top(p.x, p.z)
	var v := {"id": "n%d" % (randi() & 0xffffff), "p": p, "style": from.get("style", "wood"), "name": names[born.size() % names.size()], "pop": men.size(), "done": [], "plots": [], "knows": (from.get("knows", {}) as Dictionary).duplicate(), "rep": 5, "born": true, "ready": true, "work": 1.3, "last": G.sky.time, "queue": [], "fire": p, "seen": G.flat(p).distance_to(G.flat(G.player.global_position)) < 60.0, "stock": {}, "coins": 10 * men.size(), "quest": {}, "stock_day": -1, "a0": G.rng.randf() * TAU, "folks": [], "new": true}
	v.pop = 0
	v.kin = []
	villages[v.id] = v
	born.append(v.id)
	Exodus.join(v, men, kind)
	if not cast and kind == "left":
		v.rep = -8
	if G.flat(p).distance_to(G.flat(G.player.global_position)) < 62.0:
		_enter(v)
	return v


func _physics_process(dt: float) -> void:
	if not Laps.on:
		_each_step(dt)
		return
	var since := Laps.open()
	_each_step(dt)
	Laps.shut(&"флот", since)


func _each_step(dt: float) -> void:
	if G.player and G.player.active:
		fleet.sail(dt)
		dockside.drift(dt)
		lading.pull()


func _exit_tree() -> void:
	Settlers.aboard.clear()
	throng.clear()
	cannonade.clear()
	deckhands.clear()
	shore.clear()


var _soon: Array[Dictionary] = []  # деревни, у которых игрок окажется с первого же кадра


## Мир ещё за дощечкой: деревню, возле которой появится игрок, достраивают здесь, по кускам. Иначе она вставала бы разом в первом
## кадре игры, и он длился бы секунды. Правда - всё готово.
func settled(us: int) -> bool:
	var until := Time.get_ticks_usec() + us
	var p := G.player.global_position
	_scout(p)
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for i in 9 * (PLOT.size() if G.rules >= 3 else 1):
		if not ready_at(c + Vector2i(i % 3 - 1, i / 3 % 3 - 1), i / 9):
			return false  # соседние места ещё осматривают потоки
	for v in around(p, 1, true, true):
		if G.flat(v.p).distance_to(G.flat(p)) < 95.0 and not _live.has(v.id) and not v in _soon:
			_soon.append(v)
			if v.get("ready", false):
				Ages.owe(v)
	for v in _soon:
		while Ages.pending(v):
			if Time.get_ticks_usec() > until:
				return false
			Ages.work(v, 10)
	return true


func _enter_tree() -> void:
	Dress.reset()
	Rim.reset()
	Chase.reset()
	if seas.get_parent() == null:
		add_child(seas)
		add_child(choir)


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"люди", since)


## То же, что в _each_frame, и в том же порядке, но с засечкой на каждую службу: прогонам.
func _timed(dt: float) -> void:
	var c := 0
	c = Laps.open()
	Dress.tick(dt)
	Laps.shut(&"люди: dress", c)
	c = Laps.open()
	feud.tick(dt)
	Laps.shut(&"люди: feud", c)
	c = Laps.open()
	war.tick(dt)
	Laps.shut(&"люди: war", c)
	c = Laps.open()
	trek.tick(dt)
	Laps.shut(&"люди: trek", c)
	c = Laps.open()
	exodus.tick(dt)
	Laps.shut(&"люди: exodus", c)
	c = Laps.open()
	deeds.tick(dt)
	Laps.shut(&"люди: deeds", c)
	c = Laps.open()
	trespass.tick(dt)
	Laps.shut(&"люди: trespass", c)
	c = Laps.open()
	outcry.tick(dt)
	Laps.shut(&"люди: outcry", c)
	c = Laps.open()
	brigade.tick(dt)
	Laps.shut(&"люди: brigade", c)
	c = Laps.open()
	jail.tick(dt)
	Laps.shut(&"люди: jail", c)
	c = Laps.open()
	trial.tick(dt)
	Laps.shut(&"люди: trial", c)
	c = Laps.open()
	debts.tick(dt)
	Laps.shut(&"люди: debts", c)
	c = Laps.open()
	tavern.tick(dt)
	Laps.shut(&"люди: tavern", c)
	c = Laps.open()
	gang.tick(dt)
	Laps.shut(&"люди: gang", c)
	c = Laps.open()
	culprit.tick(dt)
	Laps.shut(&"люди: culprit", c)
	c = Laps.open()
	enlist.tick(dt)
	Laps.shut(&"люди: enlist", c)
	c = Laps.open()
	quarter.tick(dt)
	Laps.shut(&"люди: quarter", c)
	c = Laps.open()
	G.trails.tick(dt)
	Laps.shut(&"люди: trails", c)
	c = Laps.open()
	fate.tick(dt)
	Laps.shut(&"люди: fate", c)
	c = Laps.open()
	throng.tick(dt)
	Laps.shut(&"люди: throng", c)
	c = Laps.open()
	cannonade.tick(dt)
	Laps.shut(&"люди: cannonade", c)
	c = Laps.open()
	Envoy.watch(dt)
	Laps.shut(&"люди: envoy", c)
	c = Laps.open()
	gossip.tick(dt)
	Laps.shut(&"люди: gossip", c)
	c = Laps.open()
	grudge.tick(dt)
	Laps.shut(&"люди: grudge", c)
	c = Laps.open()
	defend.tick(dt)
	Laps.shut(&"люди: defend", c)
	c = Laps.open()
	hole.tick(dt)
	Laps.shut(&"люди: hole", c)
	c = Laps.open()
	seize.tick(dt)
	Laps.shut(&"люди: seize", c)
	c = Laps.open()
	graves.tick(dt)
	Laps.shut(&"люди: graves", c)
	c = Laps.open()
	farewell.tick(dt)
	Laps.shut(&"люди: farewell", c)
	c = Laps.open()
	tents.tick(dt)
	Laps.shut(&"люди: tents", c)
	c = Laps.open()
	lading.tick(dt)
	Laps.shut(&"люди: lading", c)
	c = Laps.open()
	refit.tick(dt)
	Laps.shut(&"люди: refit", c)
	c = Laps.open()
	shops.tick(dt)
	Laps.shut(&"люди: shops", c)
	c = Laps.open()
	lumber.tick(dt)
	Laps.shut(&"люди: lumber", c)
	c = Laps.open()
	caravan.tick(dt)
	Laps.shut(&"люди: caravan", c)
	c = Laps.open()
	harbor.tick(dt)
	Laps.shut(&"люди: harbor", c)
	c = Laps.open()
	dockside.tick(dt)
	Laps.shut(&"люди: dockside", c)
	c = Laps.open()
	beach.tick(dt)
	Laps.shut(&"люди: beach", c)
	c = Laps.open()
	freight.tick(dt)
	Laps.shut(&"люди: freight", c)
	c = Laps.open()
	parcel.tick(dt)
	Laps.shut(&"люди: parcel", c)
	c = Laps.open()
	elder.tick(dt)
	Laps.shut(&"люди: elder", c)
	c = Laps.open()
	report.tick(dt)
	Laps.shut(&"люди: report", c)
	c = Laps.open()
	squad.tick(dt)
	Laps.shut(&"люди: squad", c)
	c = Laps.open()
	crew.tick(dt)
	Laps.shut(&"люди: crew", c)
	c = Laps.open()
	fleet.tick(dt)
	Laps.shut(&"люди: fleet", c)
	c = Laps.open()
	deckhands.tick(dt)
	Laps.shut(&"люди: deckhands", c)
	c = Laps.open()
	shore.tick(dt)
	Laps.shut(&"люди: shore", c)


var _apart := false


## Службы заводятся разом, а обходят своё кто раз в полсекунды, кто раз в секунду: не разведи их, и они сходились бы в одном кадре снова и
## снова. Сдвигаем начало каждой на свою долю секунды, шаг у них прежний.
func _spread() -> void:
	_apart = true
	var n := 0
	for q: Dictionary in (get_script() as Script).get_script_property_list():
		if int(q.type) != TYPE_OBJECT:
			continue
		var s: Variant = get(q.name)
		if not is_instance_valid(s) or (s as Object).get_script() == null:
			continue
		for k: String in ["_t", "_tick"]:
			if k in s and s.get(k) is float:
				n += 1
				s.set(k, float(s.get(k)) + fmod(n * 0.618, 1.0) * 0.5)


func _each_frame(dt: float) -> void:
	if G.player == null or not G.player.active:
		return
	if not _apart:
		_spread()
	var c := Laps.open()
	Rim.tick(dt)
	Detour.tick()
	Laps.shut(&"люди: обходы преград", c)
	c = Laps.open()
	_t -= dt
	_bt -= dt
	_at -= dt
	if not _owing.is_empty():
		if Ages.pending(_owing[0]):
			Ages.work(_owing[0], 10)  # каждый кадр понемногу: не успеть, пока игрок идёт, - значит, ставить у него на глазах
		else:
			_owing.pop_front()
	elif _at < 0.0 and not _ahead.is_empty():
		_at = 0.1
		var next: Dictionary = _ahead.pop_front()
		var part := Laps.open()
		if not _foresee(next):
			_ahead.append(next)
		Laps.shut(&"люди: впрок: дальнее место", part)
	Laps.shut(&"люди: деревни впрок", c)
	if Laps.on:
		_timed(dt)
	else:
		Dress.tick(dt)
		feud.tick(dt)
		war.tick(dt)
		trek.tick(dt)
		exodus.tick(dt)
		deeds.tick(dt)
		trespass.tick(dt)
		outcry.tick(dt)
		brigade.tick(dt)
		jail.tick(dt)
		trial.tick(dt)
		debts.tick(dt)
		tavern.tick(dt)
		gang.tick(dt)
		culprit.tick(dt)
		enlist.tick(dt)
		quarter.tick(dt)
		G.trails.tick(dt)
		fate.tick(dt)
		throng.tick(dt)
		cannonade.tick(dt)
		Envoy.watch(dt)
		gossip.tick(dt)
		grudge.tick(dt)
		defend.tick(dt)
		hole.tick(dt)
		seize.tick(dt)
		graves.tick(dt)
		farewell.tick(dt)
		tents.tick(dt)
		lading.tick(dt)
		refit.tick(dt)
		shops.tick(dt)
		lumber.tick(dt)
		caravan.tick(dt)
		harbor.tick(dt)
		dockside.tick(dt)
		beach.tick(dt)
		freight.tick(dt)
		parcel.tick(dt)
		elder.tick(dt)
		report.tick(dt)
		squad.tick(dt)
		crew.tick(dt)
		fleet.tick(dt)
		deckhands.tick(dt)
		shore.tick(dt)
	c = Laps.open()
	_rest_of()
	Laps.shut(&"люди: приход, стройка, обход деревень", c)


var _round: Array = []  # что осталось обойти: [дело, деревня, с какого дома]
var _inward: Array[Callable] = []  # вход в деревню по шагам, шаг за кадр; true - этому шагу нужен ещё кадр
var _starting := {}  # деревня рядом -> ей ищут место под следующую постройку


## Обход раз в секунду, но не весь разом: в одном кадре сходились вход в одну деревню, достройка другой и день жизни третьей.
func _rest_of() -> void:
	var c := Laps.open()
	if not _inward.is_empty():
		if not _inward[0].call():
			_inward.pop_front()
		Laps.shut(&"люди: вход в деревню", c)
		return
	if not _coming.is_empty() and G.turn(&"человек"):
		if not _live.has(_coming[0].id) or not _people(_coming[0], 1):
			_coming.pop_front()
		Laps.shut(&"люди: выход человека", c)
		return
	if _bt < 0.0:
		_bt = 0.9
		_build_step()
		Laps.shut(&"люди: стройка без артели", c)
		return
	if not _starting.is_empty():
		var id: String = _starting.keys()[0]
		if not _live.has(id):
			_starting.erase(id)
		elif place_soon(villages[id]):
			_starting.erase(id)
			_set_about(villages[id])
			Laps.shut(&"люди: новая постройка", c)
			return
		Laps.shut(&"люди: выбор места", c)
		c = Laps.open()
	if _round.is_empty():
		if _t <= 0.0:
			_t = 1.0
			_set_out()
			Laps.shut(&"люди: сборы в обход", c)
		return
	var until := Time.get_ticks_usec() + G.us(3000)
	while not _round.is_empty() and Time.get_ticks_usec() < until:
		var q: Array = _round.pop_front()
		if q[0] == "near":
			for k: String in _live:
				_round.append(["grow", k])
			continue
		if q[0] == "cell":
			if ready_at(q[1], q[2]) and _visit(site(q[1], q[2])):
				break
			continue
		if not villages.has(q[1]):
			continue
		var v: Dictionary = villages[q[1]]
		if q[0] == "born":
			if _visit(v):
				break
		elif not _live.has(q[1]):
			continue
		elif q[0] == "grow":
			_grow(v)
		else:
			var left := _ruins(v, -1, q[2], SLICE) if q[0] == "ruins" else _hearths(v, q[2], SLICE)
			if left >= 0:
				_round.push_front([q[0], q[1], left])
				break
	Laps.shut(&"люди: обход деревень", c)


const SLICE := 3000  # мкс телефона: осмотр домов деревни за кадр


func _set_out() -> void:
	Laps.made(&"обход деревень")
	for i in range(people.size() - 1, -1, -1):
		if not is_instance_valid(people[i]):
			people.remove_at(i)
	Ages.sync()
	var p := G.player.global_position
	_scout(p)
	G.game.explore()
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for i in 9 * PLOT.size():
		# В каждой клетке бывает и вторая деревня, у реки, и отдельный хутор.
		if i < 9 or G.rules >= 3:
			_round.append(["cell", c + Vector2i(i % 3 - 1, i / 3 % 3 - 1), i / 9])
	for k: String in born:
		_round.append(["born", k])
	_round.append(["near"])


## Далеко ли деревня и что ей от этого пора. Правда - нашлось дело на весь кадр.
func _visit(v: Dictionary) -> bool:
	if v.is_empty():
		return false
	var p := G.player.global_position
	var heavy := false
	var d := minf(G.flat(v.p).distance_to(G.flat(p)), Beach.near(v, p))
	if d < 230.0 and not _live.has(v.id) and not _owing.has(v) and (d < 100.0 or scouted(v.p, 2)):
		if v.get("ready", false):
			Ages.owe(v)
		if Ages.pending(v):
			_owing.append(v)
	elif d < 340.0 and not v.get("born", false) and not v.get("ready", false) and not v.has("sited") and Layout.fits(v) and Fate.doom(v) > G.sky.time and not _ahead.has(v):
		_ahead.append(v)
	var wide := 24.0 if v.get("city", false) or v.has("hist") and v.get("town", false) else 0.0
	if d < 62.0 + wide and not _live.has(v.id):
		Laps.made(&"вход в деревню")
		_inward = _arrive(v)
		heavy = true
	elif d < 200.0 and d > 70.0 + wide and not _live.has(v.id) and v.get("ready", false) and not Ages.pending(v) and G.sky.time - float(v.last) > 0.12 and not v.get("parted", false) and not (v.queue as Array).is_empty() and Rim.unseen(v.get("site", v.p)):
		# Игрок возвращается: стройка за это время кончилась, и сделать это надо, пока он её не видит.
		v.laying = "end"
		if not _owing.has(v):
			_owing.append(v)
	elif d > 95.0 + wide and _live.has(v.id) and (d > Rim.MAN + 40.0 + wide or not _watched(v)):
		_leave(v)
		heavy = true
	if d < 40.0 and int(squad.mates.size()) > 0:
		squad.known[v.id] = true
	if d < 40.0 and not v.seen:
		v.seen = true
		G.say((Lang.t("%s: здесь живут люди") if not v.has("empty") else Lang.t("%s: брошенное место, здесь никто не живёт")) % v.name, "ok")
		G.snd.ui("learn")
		G.hud.tips.did("village")
	return heavy


# --- застройка


## Деревня достраивается по дому за раз, пока до неё далеко: так нет рывка. См. Ages.
func _found_step(v: Dictionary) -> void:
	Ages.found(v)


var _coming: Array[Dictionary] = []


## Вход разом: новосёлы ставят место на глазах у игрока.
func _enter(v: Dictionary) -> void:
	for f in _arrive(v):
		while f.call():
			pass


## Вход по шагам: достройка, тропы, починка, обстановка - каждое в своём кадре.
func _arrive(v: Dictionary) -> Array[Callable]:
	var gone: float = G.sky.time - float(v.last) if v.get("ready", false) and not Ages.pending(v) and not v.has("grew") else 1.0
	return [
		func() -> bool:
			Ages.hurry(v)
			_owing.erase(v)
			_live[v.id] = true
			var cr := Crew.new()
			cr.setup(v)
			add_child(cr)
			v.crew = cr
			return false,
		func() -> bool:
			quarter.tread(v)
			return false,
		func() -> bool:
			_caught_up(v, gone)
			return false,
		func() -> bool:
			if not v.has("empty"):
				outcry.heal(v, gone)
				Ages.scorch(v)
				deeds.claim(v)
				_shelter(v)
			return false,
		func() -> bool: return not v.has("empty") and _furnish(v, true),
		func() -> bool:
			if not v.has("empty"):
				_welcome(v, gone)
			return false]


func _caught_up(v: Dictionary, gone: float) -> void:
	if gone > 0.12 and not v.get("parted", false) and not (v.queue as Array).is_empty() and Rim.unseen(v.get("site", v.p)):
		_finish(v)  # пока никого не было, достроили; а на виду доделают руками
		built(v)
	v.last = G.sky.time
	v.erase("parted")
	if v.has("empty"):
		fate.enter(v)


func _welcome(v: Dictionary, gone: float) -> void:
	# Люди выходят по одному за кадр: четырнадцать сразу - заметный рывок.
	_coming.append(v)
	if int(v.get("grew", 0)) > 1 and v.seen:
		G.say(Lang.t("%s: пока тебя не было, построили новое: %d. Жителей теперь %d") % [v.name, int(v.grew), int(v.pop)], "ok")
	v.erase("grew")
	if gone > 0.4:
		war.meet(v)
	for f in G.fires.list:
		if f.global_position.distance_to(v.fire) < 2.0 and not f.lit:
			f.fuel = 900.0
			f.ignite()


## Пока у новосёлов нет ни одного дома, живут в шалаше или гамаках у огня.
func _shelter(v: Dictionary) -> void:
	if not v.get("new", false):
		return
	var lost: Dictionary = v.get_or_add("lost", {})
	if homes(v) > 0:
		v.erase("new")
		_housed(v)
	elif not lost.has(CAMP):
		lost[CAMP] = _refuge(v, (v.fire as Vector3) + Vector3(cos(float(v.a0) + 2.0), 0, sin(float(v.a0) + 2.0)) * 5.0)


## Первый дом готов: со стоянки перебираются в него.
func _housed(v: Dictionary) -> void:
	if (v.get("lost", {}) as Dictionary).has(CAMP):
		for i in (v.done as Array).size():
			if v.done[i] in ["house", "rich"]:
				_vacate(v, CAMP, G.vec(v.plots[i]))
				return


func _leave(v: Dictionary) -> void:
	_live.erase(v.id)
	_close(v)
	v.last = G.sky.time
	for i in range(people.size() - 1, -1, -1):
		if not is_instance_valid(people[i]) or people[i].village == v and people[i].brain == null:
			if is_instance_valid(people[i]):
				people[i].queue_free()
			people.remove_at(i)


func _grow(v: Dictionary) -> void:
	if v.has("empty"):
		v.last = G.sky.time
		return
	var dt: float = G.sky.time - float(v.last)
	v.last = G.sky.time
	v.work += dt * (0.9 if Larder.hungry(v) else 1.6) * (1.0 + minf(2.0, (v.get("lots", []) as Array).size() / 40.0))  # рядом с игроком живее: есть у кого учиться и кому показать
	# Проспали или отсидели несколько суток рядом: дни проходят по порядку, у каждого своя погода, а не одна на все.
	var turns := clampi(ceili(dt * 3.0), 1, 240) if dt > 0.4 else 1
	for i in turns:
		if turns > 1:
			Ages.clock = G.sky.time - dt * (1.0 - (i + 1.0) / turns)
		Larder.live(v, dt / turns, true)
	Ages.clock = -1.0
	if not v.has("ebb"):
		elder.steward.pass_time(v, dt)
		Kin.live(v, dt)
	if v.has("tear"):
		_pull_down(v)
		return
	if v.has("keel_wait"):
		if not keel_waits(v) and not (v.queue as Array).is_empty():
			if v.get("crew"):
				(v.crew as Crew).begin(v.done[-1])
			_begun(v)
		return
	if (v.queue as Array).is_empty() and v.get("stage", "") == "" and elder.steward.waits(v):
		# Приказ старосты: берутся сразу, не дожидаясь своей очереди.
		v.work = 0.0
		_starting[v.id] = true
		return
	if G.rng.randf() < 0.2:
		var left := _ruins(v, -1, 0, SLICE)
		if left >= 0:
			_round.append(["ruins", v.id, left])
		if v.has("tear"):
			return
	var free: bool = (v.queue as Array).is_empty() and v.get("stage", "") == "" and not _starting.has(v.id)
	if free and _live.has(v.id) and _lost(v) < 0 and (v.has("cast") or v.has("next_lot") or v.work > 1.2 and G.rng.randf() < 0.5):
		if v.has("next_lot") and quarter.build_next(v):
			if v.get("crew"):
				(v.crew as Crew).begin("lot")
			return
		if not v.has("next_lot") and Ruins.renew(quarter, v):
			v.work = 0.0
			return
	if free and (Ages.room(v) or not v.has("ebb") and Ruins.alive(v) < Quarter.want(v)) and (v.work > 1.2 or v.work > 0.15 and _lost(v) >= 0):
		v.work = 0.0
		# Сперва крыша взамен порушенной, а потом улица: иначе трое новосёлов ночуют у костра и кладут церковь.
		if _lost(v) < 0 and G.rng.randf() < 0.6 and _live.has(v.id) and quarter.build_next(v):
			if v.get("crew"):
				(v.crew as Crew).begin("lot")
			G.say(Lang.t("%s: строят новый дом") % v.name, "ok")
			return
		if not Ages.room(v):
			return
		_starting[v.id] = true
	if v.stock_day != G.sky.day():
		_restock(v)
	var fires := 0
	for f in G.fires.list:
		if f.global_position.distance_to(v.fire) < 2.0:
			fires += 1
			if G.sky.hour() > 17.0 or G.sky.hour() < 6.0:
				f.fuel = maxf(f.fuel, 300.0)
				if not f.lit and not storm() and _tended(v, f):
					f.ignite()
	if G.rng.randf() < 0.25:
		var left := _hearths(v, 0, SLICE)
		if left >= 0:
			_round.append(["hearths", v.id, left])
	var roofs := dwellings(v).size()
	if G.rng.randf() < 0.05 or int(_roofs.get(v.id, roofs)) != roofs:
		if not _coming.has(v):
			_coming.append(v)
		Ages.adopt(v)
	_roofs[v.id] = roofs


## Место под постройку выбрано: закладывают.
func _set_about(v: Dictionary) -> void:
	if not (v.queue as Array).is_empty() or v.get("stage", "") != "" or v.has("tear"):
		return  # за это время взялись за другое: выбранное подождёт
	_start_next(v)
	if v.get("crew") and not (v.queue as Array).is_empty():
		(v.crew as Crew).begin(v.done[-1])
	_begun(v)


var _roofs := {}  # место -> сколько в нём было жилья: прибавилось или убыло - пора глянуть, кто где живёт


## Сказать игроку, что строят.
func _begun(v: Dictionary) -> void:
	if not (v.queue as Array).is_empty() and _live.has(v.id):
		G.say(Lang.t("%s: начали строить %s") % [v.name, {"house": Lang.t("дом"), "rich": Lang.t("новый дом"), "field": Lang.t("огород"), "well": Lang.t("колодец"), "pen": Lang.t("загон"), "smith": Lang.t("кузницу"), "craft": Lang.t("мастерскую"), "tower": Lang.t("вышку"), "pier": Lang.t("пристань"), "boat": Lang.t("лодку"), "sailboat": Lang.t("парусник"), "dinghy": Lang.t("шлюпку"), "sloop": Lang.t("шлюп"), "cutter": Lang.t("тендер"), "ketch": Lang.t("кеч"), "brig": Lang.t("бриг"), "galleon": Lang.t("галеон"), "annex": Lang.t("пристройку к дому"), "rebuild": Lang.t("новый дом на месте старого"), "market": Lang.t("рынок"), "stall_food": Lang.t("прилавок со снедью"), "stall_craft": Lang.t("прилавок мастера"), "shop_food": Lang.t("съестную лавку"), "shop_craft": Lang.t("лавку мастера"), "shop_goods": Lang.t("лавку всякой всячины"), "store_big": Lang.t("большой магазин"), "store_craft": Lang.t("большую мастерскую"), "hall": Lang.t("ратушу"), "wall": Lang.t("ограду вокруг города"), "barrack": Lang.t("барак на две семьи"), "tall": Lang.t("дом в два этажа"), "tower3": Lang.t("дом в три этажа"), "manor": Lang.t("особняк"), "barn": Lang.t("сарай"), "cellar": Lang.t("погреб"), "stone2": Lang.t("каменный дом в два этажа"), "stone3": Lang.t("каменный дом в три этажа"), "store": Lang.t("склад"), "port": Lang.t("порт"), "wharf": Lang.t("пристань с мостками"), "belfry": Lang.t("колокольню"), "ring": Lang.t("городскую стену"), "pub": Lang.t("таверну"), "sober": Lang.t("вытрезвитель"), "block": Lang.t("помост на площади"), "jail": Lang.t("острог"), "loft": Lang.t("второй этаж над старым домом")}.get(v.done[-1], Lang.t("что-то"))])


## Игрок принёс материал, а стройки нет: сразу выбирают место и закладывают дом. Деревне больше некуда расти - чинят старое
## или пристраивают к дому. Отдаёт, начали ли.
func use_gift(v: Dictionary) -> bool:
	var crew := v.get("crew") as Crew
	if crew == null or not (v.queue as Array).is_empty() or v.get("stage", "") != "" or v.has("tear") or Fate.holds(v) or float(v.get("push", 0.0)) < 0.9:
		return false
	v.push = 0.0
	v.lot_at = minf(float(v.get("lot_at", 0.0)), G.sky.time)
	if not v.has("cast") and quarter.build_next(v):
		crew.begin("lot", true)
		G.say(Lang.t("%s: из твоего материала закладывают новый дом") % v.name, "ok")
		return true
	if Ruins.alive(v) < Quarter.want(v) and Ruins.renew(quarter, v):
		return true
	var paid := float(v.get("gift", 0.0)) > 0.0
	if _lost(v) < 0 and not Ages.room(v):
		if Fate.mend(v):
			return true
		if not paid or v.style in ["tent", "stilt"] or _old_house(v, "annex") < 0:
			return false
		v.gift = float(v.gift) - GIFT * 0.5
		v.bonus = int(v.get("bonus", 0)) + 1
		v.done.append("annex")
		_renew(v, "annex")
	else:
		if _lost(v) < 0:
			if _find_place(v, 3.4, false) == Vector3.INF:
				return false
			v.extra = v.get("extra", false) or paid
		for i in 3:
			_start_next(v)
			if not (v.queue as Array).is_empty():
				break
	if (v.queue as Array).is_empty():
		return false
	v.work = 0.0
	crew.begin(v.done[-1], true)
	if v.done[-1] in ["house", "rich"]:
		G.say(Lang.t("%s: из твоего материала закладывают новый дом") % v.name, "ok")
	else:
		_begun(v)
	return true


## Стены дома на этом участке.
func _walls(at: Vector3) -> Array[int]:
	var out: Array[int] = []
	for id in G.build.structure.near(at + Vector3(0, 1.2, 0), 5.2):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.folk > 0 and G.flat(q.xf.origin - at).length() < 4.5 and not (q.item == "block" and q.size.x > 3.0):
			out.append(id)
	return out


func _lost(v: Dictionary) -> int:
	for k: String in v.get("lost", {}):
		if k != CAMP:
			return int(k)
	return -1


## Сгорел или развален чей-то дом: развалины разбирают, семья перебирается в гамак или шалаш, потом дом ставят заново.
## from, us - как у _hearths.
func _ruins(v: Dictionary, force := -1, from := 0, us := 0) -> int:
	var whole: Dictionary = v.get_or_add("whole", {})
	var lost: Dictionary = v.get_or_add("lost", {})
	var since := Time.get_ticks_usec()
	for i in range(from, mini((v.done as Array).size(), (v.plots as Array).size())):
		if us > 0 and i > from and Time.get_ticks_usec() - since > G.us(us):
			return i
		if not v.done[i] in ["house", "rich"] or lost.has(str(i)):
			continue
		var at := G.vec(v.plots[i])
		if v.has("site") and G.flat((v.site as Vector3) - at).length() < 3.0 or i == v.done.size() - 1 and not (v.queue as Array).is_empty():
			continue  # его сейчас строят
		var ids := _walls(at)
		var was := int(whole.get(str(i), 0))
		if ids.size() >= was and i != force:
			whole[str(i)] = ids.size()
			continue
		if was < 5 or ids.size() > was * 0.45 and i != force:
			continue
		var r := _refuge(v, at)
		lost[str(i)] = r
		whole.erase(str(i))
		ids.sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.y > (G.build.parts[b] as Build.Piece).xf.origin.y)
		if not ids.is_empty():
			v.tear = ids
		for q in people:
			if is_instance_valid(q) and q.village == v and G.flat(q.home - at).length() < 1.0:
				q.home = G.vec(r.at) + Vector3(0, 0.3, 0)
				q._get_up()
				if q.state == "sleep":
					q.state = "idle"
		G.say(Lang.t("%s: семья осталась без дома. Пока живут в %s, развалины разберут и построят новый") % [v.name, Lang.t("гамаках") if r.kind == "hammock" else Lang.t("шалаше")], "bad")
		return -1
	return -1


## Временное жильё рядом с участком: {at, beds, kind}.
func _refuge(v: Dictionary, at: Vector3) -> Dictionary:
	var beds := []
	var near := Berth.pairs(at, 15.0).filter(func(q: Dictionary) -> bool: return G.flat((q.xf.origin as Vector3) - at).length() > 5.4)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.xf.origin as Vector3).distance_to(at) < (b.xf.origin as Vector3).distance_to(at))
	for q: Dictionary in near:
		if beds.size() < 3 and (beds.is_empty() or G.flat(G.arr_xf(beds[0]).origin - (q.xf.origin as Vector3)).length() < 9.0) and not beds.any(func(o: Array) -> bool: return G.arr_xf(o).origin.distance_to(q.xf.origin) < 1.5):
			var data: Dictionary = q.data.duplicate()
			data.folk = 1
			var id := G.build.add("hammock", q.xf, q.size, data, true)
			beds.append(G.xf_arr(Berth.lie(G.build.parts[id])))
	if beds.size() > 1:
		return {"at": G.arr(G.arr_xf(beds[0]).origin), "beds": beds, "kind": "hammock"}
	var best: Vector3 = v.fire + Vector3(5.0, 0, 0)
	var bs := 1e9
	for i in 32:
		var a := i * TAU / 16.0
		var p := at + Vector3(cos(a), 0, sin(a)) * (7.0 if i < 16 else 9.5)
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) > -900.0 or absf(p.y - G.world.top(p.x + 1.3, p.z)) + absf(p.y - G.world.top(p.x, p.z + 1.3)) > 0.7:
			continue
		var c := G.build.structure.near(p, 2.4).size() * 10.0 + p.distance_to(v.fire) * 0.3
		if c < bs:
			bs = c
			best = p
	best.y = G.world.top(best.x, best.z)
	var b := Transform3D(Basis(Vector3.UP, atan2(best.x - v.fire.x, best.z - v.fire.z)), best)
	var ids := []
	tents.up(Tents.hut(b, 2, {"nail": true, "folk": 1}, 1.5), ids, best, Freight.idlers(v), func() -> void:
		for id: int in ids:
			if G.build.parts.has(id) and (G.build.parts[id] as Build.Piece).item == "bedroll":
				beds.append(G.xf_arr(Berth.lie(G.build.parts[id]))), v)
	return {"at": G.arr(best), "beds": beds, "kind": "hut"}


## Новый дом готов: временное жильё убирают, семья въезжает.
func _moved_in(v: Dictionary) -> void:
	var i := int(v.fix)
	v.erase("fix")
	_vacate(v, str(i), G.vec(v.plots[i]))


## Временное жильё k убирают, его жильцы живут теперь в to.
func _vacate(v: Dictionary, k: String, to: Vector3) -> void:
	var r: Dictionary = (v.get("lost", {}) as Dictionary).get(k, {})
	(v.get("lost", {}) as Dictionary).erase(k)
	if r.is_empty():
		return
	var at := G.vec(r.at)
	var ids := []
	for id in G.build.structure.near(at, 9.5):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and (p.item == "hammock" or r.kind == "hut" and p.item in ["bedroll", "stick", "bough_fir"] and G.flat(p.xf.origin - at).length() < 2.6):
			ids.append(id)
	tents.down(ids, at, Freight.idlers(v), v)
	for q in people:
		if is_instance_valid(q) and q.village == v and G.flat(q.home - at).length() < 1.2:
			q.home = to + Vector3(0, 0.4, 0)
			q._get_up()
	if _live.has(v.id):
		G.say(Lang.t("%s: новый дом готов, семья въехала") % v.name, "ok")


func _close(v: Dictionary) -> void:
	for q in people:
		if is_instance_valid(q) and q.village == v:
			q._drop_steps()
	if v.get("crew"):
		v.queue = (v.crew as Crew).rest()
		(v.crew as Crew).leave()
		(v.crew as Crew).queue_free()
	v.erase("crew")
	v.flaw = false
	v.stage = "" if (v.queue as Array).is_empty() else "build"
	v.plan = (v.queue as Array).duplicate()


func homes(v: Dictionary) -> int:
	var n: int = (v.get("loft", {}) as Dictionary).size()
	for i in (v.done as Array).size():
		var k: String = v.done[i]
		if UNITS.has(k) and stands(v, i):
			n += int(UNITS[k])
	return maxi(0, n - Fate.broken(v)) + Ruins.alive(v)


## Построено ли это на самом деле: не нашлось участка - в списке стоит место костра, а дома нет.
func stands(v: Dictionary, i: int) -> bool:
	if i >= (v.plots as Array).size() or v.done[i] in ["fire", "wall", "ring", "mend"] or not v.has("fire"):
		return true
	return G.flat(G.vec(v.plots[i])).distance_squared_to(G.flat(v.fire)) > 1.0


## Гроза: ветер и ливень, все по домам. В обычный дождь живут как всегда.
static func storm() -> bool:
	return G.sky.rain > 0.8


## Сколько семей помещается в постройке.
const UNITS: Dictionary = {"house": 1, "rich": 1, "hall": 1, "manor": 1, "barrack": 2, "tall": 2, "tower3": 3, "stone2": 2, "stone3": 3}


## Все жилые места деревни: в бараке - по комнатам, в высоком доме - по этажам.
func dwellings(v: Dictionary) -> Array:
	var out := []
	var lost: Dictionary = v.get("lost", {})
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		var k: String = v.done[i]
		if not UNITS.has(k) or k == "hall" or i == (v.done as Array).size() - 1 and not (v.queue as Array).is_empty():
			continue  # последний ещё строят: крыши над головой там нет
		if not stands(v, i):
			continue  # такого дома нет, а не спят у костра
		if lost.has(str(i)):
			out.append(G.vec(lost[str(i)].at))
			continue
		var at := G.vec(v.plots[i])
		if k == "barrack":
			var x := Basis(Vector3.UP, atan2(at.x - v.p.x, at.z - v.p.z)).x
			out.append(at + x * 2.34)
			out.append(at - x * 2.34)
			continue
		var n := int(UNITS[k]) + (1 if (v.get("loft", {}) as Dictionary).has(str(i)) else 0)
		for f in n:
			out.append(at + Vector3(0, f * Blueprint.storey(_mat(v, k), _tall(v, k)), 0))
	return out


## Из чего кладут высокие дома и какой высоты у них этаж.
func _mat(v: Dictionary, k: String) -> String:
	if k in ["stone2", "stone3"]:
		return "block"
	if k in ["tall", "tower3", "manor"] and (v.knows.has("brick") or v.style == "stone"):
		return "brick"
	return str(STYLE[v.style].wall)


func _tall(v: Dictionary, k: String) -> float:
	return {"brick": 2.64, "block": 2.52, "adobe": 2.4}.get(_mat(v, k), 2.4)


## Сколько людей уживается: в деревне, городе и большом городе.
static func crowd(v: Dictionary) -> int:
	var n := 0
	for l: Array in v.get("lots", []):
		n += int((l[4] as String)[0] != "p")
	# У площади тоже живут: поставили там новые дома - есть кому в них селиться.
	return mini(maxi(26, 2 * (G.folk.homes(v) - Ruins.alive(v))), 60) + 2 * n


## Прошло dt суток: припасы и люди, см. Larder и Kin.
func _kin(v: Dictionary, dt: float) -> void:
	Larder.live(v, dt, _live.has(v.id))
	elder.steward.pass_time(v, dt)
	Kin.live(v, dt)


## Состав изменился: детей пересоздаём, взрослые на месте.
func _forget(v: Dictionary) -> void:
	for i in range(people.size() - 1, -1, -1):
		if is_instance_valid(people[i]) and people[i].village == v and people[i].kid:
			people[i].queue_free()
			people.remove_at(i)
	if _live.has(v.id):
		_people(v)


## Стройка закончена.
func built(v: Dictionary) -> void:
	if (v.done as Array).is_empty():
		return
	v.erase("site")
	if v.has("pit") and not (_live.has(v.id) and v.get("crew")):
		dig_out(v)
	if v.has("lot"):
		quarter.finished(v)
		if _live.has(v.id):
			G.snd.at("nail", v.fire, -6.0)
		return
	if v.has("fix"):
		_moved_in(v)
	if v.get("new", false) and homes(v) > 0:
		v.erase("new")
		_housed(v)
	deeds.enlist(v)
	elder.built(v, v.done[-1])
	if _live.has(v.id):
		G.snd.at("nail", v.fire, -6.0)


const CAMP := "camp"  # под этим именем в v.lost лежит стоянка новосёлов
const GIFT := 10.0  # столько брёвен нужно подарить на дом вне очереди


var force := ""  # проверкам: построить именно это


func _next_kind(v: Dictionary) -> String:
	if force != "":
		return force
	var own := elder.steward.next(v)
	if own != "":
		return own
	if _lost(v) >= 0:
		return "rebuild"  # сперва крыша погорельцам, и на том же месте, а огород и барак подождут
	if v.get("want") is String and Fate.fits(v, v.want):
		return Fate.grant(v)
	if v.get("extra", false) and (v.done as Array).size() > 1:
		v.extra = false
		v.gift = float(v.gift) - GIFT
		v.bonus = int(v.get("bonus", 0)) + 1
		return "house"
	var n := {}
	for k: String in v.done:
		n[k] = int(n.get(k, 0)) + 1
	var plan: Array[String] = ["fire", "house", "house", "field", "well", "house", "pen", "craft", "house", "smith", "rich", "pier", "house", "field", "rich", "tower", "rich", "wharf", "house", "rich", "rich", "rich", "rich"]
	var ship := _fleet_next(v)
	if ship != "":
		return ship
	var shop := Shops.next(v)
	if shop != "" and not (v.get("nofit", []) as Array).has(shop):
		return shop
	# Суда и причал вне очереди: на порядок домов они не влияют.
	var i := 0
	for q: String in v.done:
		i += 0 if FLEET.has(q) or Shops.KINDS.has(q) else 1
	i = maxi(0, i - int(v.get("bonus", 0)))  # подаренные дома очередь не сдвигают
	i += int(v.get("skip", 0))  # чему не нашлось места, то пропускают: пристроить и перестроить можно и в тесноте
	if i >= plan.size():
		var far := _town(v, i - plan.size())
		if far == "" and v.has("skip"):
			v.erase("skip")  # список прошли до конца: в другой раз снова поищут место под пропущенное
			v.erase("nofit")
		return far
	var k := plan[i]
	if k in ["house", "rich"] and int(v.pop) > homes(v) * 2 + 3 and homes(v) > 3 and not v.style in ["tent", "stilt"] and n.get("barrack", 0) < 2:
		return "barrack"  # тесно: ставят барак сразу на несколько семей
	if k == "pier" and (n.has("pier") or not _shore(v)):
		k = "house"
	if k == "wharf" and not _can_wharf(v):
		k = "rich"
	if k == "rich" and v.style == "tent":
		k = "house"
	return k


## Мостки ставят те, у кого уже есть причал, а порта и других мостков ещё нет.
func _can_wharf(v: Dictionary) -> bool:
	var d: Array = v.done
	return d.has("pier") and not d.has("wharf") and not d.has("port") and _shore(v)


## Флот растёт следом за игроком: он спустил судно - у соседей появляются лодки, поднял парус - парусники,
## построил судно на киле - такие же. Раньше него не умеет никто.
const FLEET: Dictionary = {"boat": "ship", "dinghy": "hull1", "sailboat": "sail", "sloop": "hull1", "cutter": "hull2", "ketch": "hull2", "brig": "hull3", "galleon": "hull4"}


## Игрок спустил судно: деревни теперь знают, какие бывают. Лодка, малое, среднее и большое судно - четыре ступени.
func saw_ship(v: Vehicle) -> void:
	harbor.note(v)
	Ages.learn("ship", v.global_position)
	if v.parts.any(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "keel"):
		Ages.learn("hull1", v.global_position)
		if v._len > 9.0:
			Ages.learn("hull2", v.global_position)
		if v._len > 15.5:
			Ages.learn("hull3", v.global_position)
	if not v.rig.spars.is_empty():
		Ages.learn("sail", v.global_position)


func _fleet_next(v: Dictionary) -> String:
	var done: Array = v.done
	if v.get("wild", false) and not v.knows.has("ship"):
		return ""
	if not Ages.heard(v, "ship") or not _live.has(v.id) and done.filter(func(q: String) -> bool: return FLEET.has(q)).size() > done.size() / 9 or done.size() < 5 or v.get("no_ships", false) or FLEET.has(done[-1]) or not _shore(v):
		return ""
	if not done.has("pier"):
		return "pier"
	for k: String in FLEET:
		if Ages.heard(v, FLEET[k]) and not done.has(k) and (harbor.fits(v, k) or not v.has("shoal") and G.rng.randf() < 0.05 and k != "galleon"):
			return k
	return "boat" if done.count("boat") < 2 and done.size() > 13 else ""


## Большая деревня становится городом: рынок, ратуша, пристройки, ограда, дома получше на месте старых. Но не раньше, чем сам
## игрок освоит хотя бы три ремесла.
const TOWN: Array[String] = ["market", "wharf", "pub", "annex", "barn", "loft", "rich", "hall", "jail", "barrack", "cellar", "wall", "rich", "loft", "tall", "tower", "annex", "manor", "rebuild", "smith", "loft", "tall", "rich", "tower3", "annex", "manor", "rich", "tall"]


func _town(v: Dictionary, i: int) -> String:
	if v.get("wild", false) and (v.knows as Dictionary).size() < 4:
		return ""
	if Ages.crafts(v) < 3 or int(v.pop) < 9 or i >= TOWN.size() + CITY.size():
		return ""
	if not v.get("town", false):
		v.town = true
		if v.seen:
			G.say(Lang.t("%s разрослась: теперь это город") % v.name, "ok")
	if i >= TOWN.size():
		return _city(v, i - TOWN.size())
	var k := TOWN[i]
	if k == "wharf" and not _can_wharf(v):
		k = "rich"
	if k in ["barrack", "tall", "tower3", "manor", "barn", "cellar"] and v.style in ["tent", "stilt"]:
		return "house"
	if k in ["annex", "rebuild", "loft"] and (v.style in ["tent", "stilt"] or _old_house(v, k) < 0):
		k = "house" if v.style in ["tent", "stilt"] else "rich"
	return k


## Большой город: каменные дома в два и три этажа, склады, а у воды порт. Нужны люди и пять ремёсел игрока.
const CITY: Array[String] = ["port", "stone2", "store", "stone3", "pub", "stone2", "belfry", "sober", "market", "block", "manor", "stone3", "store", "stone2", "tower", "stone3", "stone2", "manor", "stone3", "stone2", "stone2", "stone3"]


func _city(v: Dictionary, i: int) -> String:
	if int(v.pop) < 16 or Ages.crafts(v) < 5:
		return ""
	if not v.get("city", false):
		v.city = true
		v.city_at = snappedf(Ages.now(), 0.01)
		if v.seen:
			G.say(Lang.t("%s стала большим городом") % v.name, "ok")
	var k := CITY[i]
	if k == "port":
		k = "stone2"
	if not (v.done as Array).has("port") and _shore(v) and _port_known(v) and not (v.port_site as Dictionary).is_empty():
		return "port"
	return k


## Какой дом перестраивать или расширять: самый старый из ещё не тронутых.
func _old_house(v: Dictionary, k: String) -> int:
	var did: Dictionary = v.get_or_add(k, {})
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if k != "rebuild" and (v.get("yards", {}) as Dictionary).has(str(i)):
			continue  # дом каталога не надстраивают: его кладут заново, и краска другая
		if did.has(str(i)) or v.get("rebuild", {}).has(str(i)) or v.get("loft", {}).has(str(i)) or k == "loft" and v.get("annex", {}).has(str(i)):
			continue
		if v.done[i] == "house" or k == "annex" and v.done[i] == "rich":
			return i
	return -1


## Работа на старом месте: пристройка сзади или новый большой дом вместо тесного.
func _renew(v: Dictionary, k: String) -> void:
	var i := _old_house(v, k)
	v.plots.append(G.arr(G.vec(v.plots[i]) if i >= 0 else v.fire))
	if i < 0:
		return
	(v[k] as Dictionary)[str(i)] = 1
	var at := G.vec(v.plots[i])
	var yaw := atan2(at.x - v.p.x, at.z - v.p.z)
	var low := 1e9
	var ids: Array[int] = []
	var book: String = (v.get("yards", {}) as Dictionary).get(str(i), "")
	for id in G.build.structure.near(at + Vector3(0, 1.4, 0), 5.2 if book == "" else 7.5):
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or q.folk == 0 or G.flat(q.xf.origin).distance_to(G.flat(at)) > (4.3 if book == "" else 4.8):
			continue
		if q.item == "plank" and Flora.low(q):
			low = minf(low, q.xf.origin.y)
		if not (q.item == "block" and q.size.x > 3.0):
			ids.append(id)
	if low > 1e8:
		return
	var t := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, low - 0.03, at.z))
	v.site = t.origin
	var list := []
	if k == "annex":
		var rich: bool = v.done[i] == "rich"
		var w := 6.2 if rich else 4.6 if i % 2 else 5.2
		var d := 5.0 if rich else 4.2
		list = Blueprint.annex(STYLE[v.style].wall, w, d)
		var g := G.world.top(at.x + sin(yaw) * (d * 0.5 + 1.2), at.z + cos(yaw) * (d * 0.5 + 1.2))
		list.push_front(Blueprint._p("block", Vector3(0, (g - low) * 0.5 - 0.35, d * 0.5 + 1.3), Vector3(w - 0.5, maxf(0.4, low - g + 0.7), 2.3)))
	else:
		# Старый сруб разбирают сверху вниз, потом кладут новый: просторнее или выше на этаж.
		var wall := "brick" if v.knows.has("brick") else str(STYLE[v.style].wall)
		if book != "":
			var next := Houses.key_of(Houses.id_of(book), int(book.right(1)) + 1)
			v.yards[str(i)] = next
			list = Houses.pieces(next, true)
		elif k == "loft":
			wall = str(STYLE[v.style].wall)
			list = Blueprint.tall(wall, STYLE[v.style].roof, 4.6 if i % 2 else 5.2, 4.2, _tall(v, "house"), 2, 0, i)
		else:
			list = Blueprint.house(wall, "tiles" if v.knows.has("tiles") or wall == "brick" else STYLE[v.style].roof, 5.6, 4.6, 2.64 if wall == "brick" else 3.0, 1, i)
		ids.sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.y > (G.build.parts[b] as Build.Piece).xf.origin.y)
		if _live.has(v.id):
			v.tear = ids
		else:
			for id in ids:
				if G.build.parts.has(id):
					G.build.remove(id)
		(v.get_or_add("fit", {}) as Dictionary)[str(i)] = 1
		for f: Fire in G.fires.list.duplicate():
			if f.folk and G.flat(f.global_position).distance_to(G.flat(at)) < 4.0:
				G.fires.drop(f)  # старую печь разбирают вместе с домом, у нового своя
	for q: Array in list:
		q[1] = t * (q[1] as Transform3D)
	v.queue = list


## Старый дом разбирает бригада, см. Crew._prying. А пока игрок не видит, дело идёт по часам, с той же скоростью.
func _pull_down(v: Dictionary) -> void:
	var ids: Array = v.tear
	while not ids.is_empty() and not G.build.parts.has(ids[0]):
		ids.pop_front()
	if ids.is_empty():
		v.erase("tear")
	elif Rim.unseen((G.build.parts[ids[0]] as Build.Piece).xf.origin):
		_tear(v, true)


## После загрузки номера деталей другие: недоразобранный дом узнаём по новым.
func retear(now: Dictionary) -> void:
	for id: String in villages:
		var v: Dictionary = villages[id]
		if v.has("tear"):
			v.tear = (v.tear as Array).filter(func(i: Variant) -> bool: return now.has(int(i))).map(func(i: Variant) -> int: return now[int(i)])
			if (v.tear as Array).is_empty():
				v.erase("tear")


## Разом, по нескольку деталей: только там, куда не смотрят.
func _tear(v: Dictionary, quiet := false) -> void:
	var ids: Array = v.tear
	G.build.lifting = true
	for i in 3:
		while not ids.is_empty():
			var id: int = ids.pop_front()
			if G.build.parts.has(id):
				var p: Build.Piece = G.build.parts[id]
				if not quiet:
					Fx.dust(p.xf.origin, 0.8)
					G.snd.at("place_wood2" if i else "chop1", p.xf.origin, -8.0)
				G.build.remove(id)
				break
	G.build.lifting = false
	if ids.is_empty():
		v.erase("tear")


## Ограда вокруг города: столбы и по три бревна между ними, с четырьмя воротами.
func _palisade(v: Dictionary) -> Array:
	var out := []
	var r := 12.0
	for p: Array in v.plots:
		r = maxf(r, G.flat(G.vec(p)).distance_to(G.flat(v.p)) + 6.0)
	r = minf(r, 44.0)
	var n := int(TAU * r / 4.4)
	for i in n:
		if i % maxi(1, n / 4) == 0:
			continue  # ворота
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var p := Vector3(v.p.x + cos(a) * r, 0, v.p.z + sin(a) * r)
		var q := Vector3(v.p.x + cos(b) * r, 0, v.p.z + sin(b) * r)
		if G.world.water_level(p.x, p.z) > -900.0 or G.world.water_level(q.x, q.z) > -900.0:
			continue
		p.y = G.world.top(p.x, p.z)
		q.y = G.world.top(q.x, q.z)
		if absf(p.y - q.y) > 2.2:
			continue
		out.append(["log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), p + Vector3(0, 0.75, 0)), Vector3(2.5, 0.26, 0.26), {"tips": [0.0, 1.0]}])
		var x := (q - p).normalized()
		var z := x.cross(Vector3.UP).normalized()
		for k in 3:
			out.append(["log", Transform3D(Basis(x, z.cross(x), z), (p + q) * 0.5 + Vector3(0, 0.35 + k * 0.52, 0) + z * 0.2), Vector3(p.distance_to(q), 0.2, 0.2), {"nail": true}])
	return out


## Утоптанные дорожки от огня к домам.
func _roads(v: Dictionary) -> void:
	quarter.lay(v)


func _shore(v: Dictionary) -> bool:
	if not v.has("shore"):
		v.shore = _shore_at(v.p)
	return v.shore != null


## Где у места вода: [x, z, куда], null - рядом нет. Кольцами через пять метров: редкие кольца проскакивали мимо узких рек.
static func _shore_at(from: Vector3) -> Variant:
	var r := 24.0
	while r < 86.0:
		for i in 28:
			var a := i * TAU / 28.0
			var d := Vector3(cos(a), 0, sin(a))
			var p := from + d * r
			if G.world.water_level(p.x, p.z) < -900.0:
				continue
			var q := p + d * 7.0
			var l := G.world.water_level(q.x, q.z)
			if l > -900.0 and G.world.height(q.x, q.z) < l - 1.0:
				return [p.x, p.z, a]
		r += 5.0
	return null


## Свободное место под дом: по кольцам вокруг огня, где ровнее. INF - места нет.
const TALL: Dictionary = {"tall": Vector2(6.0, 4.6), "tower3": Vector2(6.0, 4.6), "manor": Vector2(7.6, 5.8)}  # с галереей и лестницей вдоль фасада, см. Blueprint.tall
const NEAR_STAIR := 5.0  # от лестницы до середины соседней постройки: половина дома с выпусками брёвен и проход


## Где у высокого дома кончается лестница, а под ней ходят: три точки вдоль фасада. Дом стоит лицом к огню.
static func _stair(v: Dictionary, p: Vector3, size: Vector2) -> Array[Vector2]:
	var to := G.flat((v.p as Vector3) - p).normalized()
	var side := Vector2(-to.y, to.x)
	var out: Array[Vector2] = []
	for x: float in [-0.5, 0.0, 0.5]:
		out.append(G.flat(p) + to * (size.y * 0.5 + 2.9) + side * size.x * x)
	return out


## Не упрётся ли лестница этого дома в соседа, а сам он - в лестницу соседа. front - размер дома с лестницей, ноль - её нет.
static func _stair_free(v: Dictionary, p: Vector3, half: float, front: Vector2) -> bool:
	var mine := _stair(v, p, front) if front != Vector2.ZERO else ([] as Array[Vector2])
	for i in (v.plots as Array).size():
		var k := str(v.done[i]) if i < (v.done as Array).size() else ""
		if k in ["fire", "wall", "mend"]:
			continue
		var o := G.vec(v.plots[i])
		if mine.any(func(e: Vector2) -> bool: return e.distance_to(G.flat(o)) < NEAR_STAIR):
			return false
		if TALL.has(k) and _stair(v, o, TALL[k]).any(func(e: Vector2) -> bool: return e.distance_to(G.flat(p)) < minf(half + 0.6, NEAR_STAIR)):
			return false
	return not (v.get("lots", []) as Array).any(func(o: Array) -> bool: return mine.any(func(e: Vector2) -> bool: return e.distance_to(Vector2(o[0], o[2])) < NEAR_STAIR))


## Место под постройку. front - у дома лестница на улицу: сперва ищут, где она ни во что не упрётся, а нет такого - где просто свободно.
static func _find_place(v: Dictionary, half: float, big: bool, gap := 0.0, deep := 0.0, steep := 2.4, front := Vector2.ZERO) -> Vector3:
	if front != Vector2.ZERO or (v.done as Array).any(func(k: String) -> bool: return TALL.has(k)):
		var got := _spot(v, half, big, gap, deep, steep, front, true)
		if got != Vector3.INF:
			return got
	return _spot(v, half, big, gap, deep, steep, front, false)


static func _spot(v: Dictionary, half: float, big: bool, gap: float, deep: float, steep: float, front: Vector2, strict: bool) -> Vector3:
	var thin := []
	for ring: float in ([10.5, 17.5, 25.0, 32.0] if not big else [25.0, 32.0, 38.0]) + ([38.0] if v.get("town", false) else []) + ([45.0, 52.0, 59.0, 66.0, 73.0] if (v.get("lots", []) as Array).size() > 20 else [45.0, 52.0, 59.0] if v.get("city", false) else [45.0, 52.0]):  # большое село занято своими дворами до самой околицы: новое встаёт за ней; дальние кольца - когда ближе всё занято: лучше дом на отшибе, чем никакого
		var seats := 9 if ring < 40.0 else 15 if ring < 50.0 else 19 if (v.get("lots", []) as Array).size() <= 20 else int(ring * 0.6)  # за околицей села места наперечёт: щупают через десять шагов, а не через двадцать
		var fits: Array = []  # [оценка, место]
		for q in seats:
			var a: float = v.a0 + (q + (0.5 if ring > 15.0 and ring < 20.0 else 0.0)) * TAU / seats
			var p := Vector3(v.p.x + cos(a) * ring, 0, v.p.z + sin(a) * ring)
			var busy := false
			for o: Array in v.plots:
				if G.flat(G.vec(o)).distance_to(G.flat(p)) < maxf(gap, 9.4 if big else 7.6 if ring > 12.0 else 6.9):
					busy = true
			for o: Array in v.get("lots", []):
				busy = busy or Vector2(o[0], o[2]).distance_to(G.flat(p)) < (9.6 if big else 8.0)
			if busy or strict and not _stair_free(v, p, half, front) or G.world.water_level(p.x, p.z) > -900.0 or Graves.taken(v, p.x, p.z, half) or v.has("hist") and (Layout.onto(v, p.x, p.z, half - 0.6) or v.get("acres", []).any(func(e: Array) -> bool: return Acres.spot(e).near(G.flat(p), half))):
				continue
			var s := _slope(p, half)
			if steep < 2.0 and absf(_porch_top(v, p) - (s.x + s.y) * 0.5) > 0.45:
				continue  # сойти с крыльца некуда: склон поднимается к самой двери или уходит из-под лестницы
			if s.y - s.x <= steep and (ring < 30.0 or _reached(v.p, p)):
				fits.append([(s.y - s.x) * 5.0 + ring * 0.5, Vector3(p.x, s.y, p.z)])
		# Пустоту под землёй щупать дорого: пробуем с лучшего места, и первое цельное - то самое.
		fits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for q: Array in fits:
			var p: Vector3 = q[1]
			if not Layout.holed(G.flat(p), half) and (deep <= 0.0 or firm(p, 1.3, deep)):
				return p
			thin.append(p)
	# Глубокой породы нет нигде: дому без подпола хватит и полутора метров цельной земли под ним самим.
	for p: Vector3 in thin if deep <= 0.0 else []:
		if [Vector2.ZERO, Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)].all(func(e: Vector2) -> bool: return not G.world.hollow(p.x + e.x * half * 0.8, p.z + e.y * half * 0.8, 1.5)):
			return p
	return Vector3.INF


## Дойдёт ли пеший от костра до этого места: по дороге нет ни обрыва, ни воды, ни провала. Издали ровная площадка бывает и на утёсе.
static func _reached(from: Vector3, to: Vector3) -> bool:
	var n := ceili(G.flat(from).distance_to(G.flat(to)) / 2.0)
	var was: float = G.world.top(from.x, from.z)
	for i in n:
		var q := from.lerp(to, (i + 1.0) / n)
		var y: float = G.world.top(q.x, q.z)
		if absf(y - was) > 1.6 or G.world.water_level(q.x, q.z) > y + 0.5:
			return false
		was = y
	return true


## Какова земля там, где кончается лестница свайного дома: он стоит лицом к огню.
static func _porch_top(v: Dictionary, p: Vector3) -> float:
	var to := (((v.p as Vector3) - p) * Vector3(1, 0, 1)).normalized()
	var top := -INF
	for r: float in [5.6, 6.8]:
		var o := p + to * r
		top = maxf(top, G.world.top(o.x, o.z))
	return top


## Цельная ли земля под местом на deep вглубь: над пещерой колодец и погреб не копают.
static func firm(p: Vector3, r: float, deep: float) -> bool:
	for o: Vector3 in [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		var q := p + o
		var top: float = G.world.top(q.x, q.z)
		var y := 0.8
		while y < deep:
			if G.world.density(Vector3(q.x, top - y, q.z)) < 0.0:
				return false
			y += 0.4
	return true


## Из чего сложена постройка этого рода в этой деревне: [детали в её осях, стоит ли на каменном цоколе]. i - номер участка.
func drawing(v: Dictionary, k: String, i: int) -> Array:
	var st: Dictionary = STYLE[v.style]
	var list := []
	var plinth := true
	var book := Houses.yard(v, k, i)
	if book != "":
		(v.get_or_add("yards", {}) as Dictionary)[str(i)] = book  # какой дом стоит, такой и отстроят заново
		return [Houses.pieces(book, true), not Quarter.bare(book)]
	match k:
		"house":
			if v.style == "tent":
				list = Blueprint.tent()
				plinth = false
			elif v.style == "stilt":
				list = Blueprint.stilt(4.4, 3.8, i)
				plinth = false
			else:
				list = Blueprint.house(st.wall, st.roof, 4.6 if i % 2 else 5.2, 4.2, 2.4, 0, i)
		"rich":
			var wall := "brick" if v.knows.has("brick") or v.style == "stone" or i > 11 and Ages.heard(v, "brick", Ages.LAG) else str(st.wall)
			list = Blueprint.house(wall, "tiles" if wall == "brick" else st.roof, 6.2, 5.0, 2.64 if wall == "brick" else 2.72, 1, i)
		"hall":
			list = Blueprint.house("brick" if v.knows.has("brick") else st.wall, "tiles", 8.0, 6.2, 3.3 if v.knows.has("brick") else 3.32, 1)
		"barrack":
			list = Blueprint.barrack(st.wall, st.roof, 2, i)
		"tall", "tower3":
			list = Blueprint.tall(_mat(v, k), "tiles" if _mat(v, k) == "brick" else st.roof, 6.0, 4.6, _tall(v, k), 3 if k == "tower3" else 2, 0, i)
		"manor":
			list = Blueprint.tall(_mat(v, k), "tiles" if _mat(v, k) == "brick" else st.roof, 7.6, 5.8, _tall(v, k), 2, 2, i)
		"stone2", "stone3":
			list = Port.house(6.6 if i % 2 else 7.4, 6.0, 3 if k == "stone3" else 2, Port.FACADE[(i + v.done.size()) % Port.FACADE.size()], i % 3 == 0, i)
		"belfry":
			list = Port.belfry()
		"store":
			list = Blueprint.store()
		"barn":
			list = Blueprint.barn(st.wall, st.roof)
		"cellar":
			list = Blueprint.cellar()
			plinth = false
		"jail":
			list = Jail.hut(4)
			plinth = false
		"pub", "sober":
			# У кочевников и на сваях стен из брёвен не кладут, но эти дома ставят срубом.
			var log_: bool = v.style in ["tent", "stilt"]
			var wall := "log" if log_ else str(st.wall)
			var roof := "thatch" if log_ else str(st.roof)
			list = Blueprint.pub(wall, roof) if k == "pub" else Blueprint.sober(wall, roof)
		"block":
			list = Blueprint.block()
			plinth = false
		"market":
			list = Blueprint.market()
			plinth = false
		"well":
			list = Blueprint.well()
			plinth = false
		"pen":
			list = Blueprint.pen(5.4, 4.6)
			plinth = false
		"smith", "craft":
			list = Blueprint.shed(k)
			plinth = false
		"tower":
			list = Blueprint.tower()
			plinth = false
		_ when Shops.KINDS.has(k):
			var wood: bool = v.style in ["tent", "stilt"]
			list = ShopPlan.drawing(Shops.KINDS[k][0], Shops.KINDS[k][1], "log" if wood else str(st.wall), "thatch" if wood else str(st.roof))
			plinth = int(Shops.KINDS[k][1]) > 0
	return [list, plinth]


## Где встать этой постройке: [место, полуширина, дом из каталога, на сваях ли, большая ли]. Ничего не ставит и не меняет.
## again - номер прежнего участка, если дом поднимают на старом месте.
static func _seat_for(v: Dictionary, k: String, i: int, again := -1) -> Array:
	var big := k in ["hall", "barrack", "tall", "tower3", "manor", "stone2", "stone3", "pub", "block", "belfry", "store_big", "store_craft"]
	var half := 5.2 if k.begins_with("store_") else 4.0 if k.begins_with("shop_") else 4.4 if big else 3.8 if k == "store" else 3.4 if k == "barn" else 3.4 if k in ["house", "rich", "market", "sober"] else 2.4
	var book := Houses.yard(v, k, i)
	if book != "":
		half = maxf(half, Houses.size(Houses.id_of(book)).x * 0.5 + 0.4)
	var deep := float({"well": 7.0, "cellar": 4.5}.get(k, 0.0))
	var piled: bool = v.style == "stilt" and k == "house" or book != "" and Houses.BOOK[Houses.id_of(book)].has("lift")
	var best := Vector3.INF
	if again >= 0:
		best = G.vec(v.plots[again])
	else:
		best = _known(v, k, i)
	if best == Vector3.INF and piled:
		best = _find_place(v, half, big, 8.6 if book != "" else 0.0, deep, 1.2)  # на круче лестница свайного дома упёрлась бы в склон
	if best == Vector3.INF:
		best = _find_place(v, half, big, 8.6 if book != "" else 0.0, deep, 2.4, TALL.get(k, Vector2.ZERO) if book == "" else Vector2.ZERO)
	return [best, half, book, piled, big]


## Место, выбранное, когда игрок только подходил: дом там уже видели издали. INF - не выбирали или теперь занято.
static func _known(v: Dictionary, k: String, i: int) -> Vector3:
	var known: Array = v.get("sited", [])
	if i >= known.size() or (known[i] as Array).is_empty() or known[i][0] != k:
		return Vector3.INF
	var best := G.vec(known[i][1])
	for o: Array in v.plots:
		if G.flat(G.vec(o)).distance_to(G.flat(best)) < 6.0:
			return Vector3.INF
	return best


var _ahead: Array[Dictionary] = []  # места впереди, где ещё не были: выбираем, где встанут дома
var _shades := {}  # место -> его тень: растёт в уме, ничего не ставя


## Пока до нового места далеко, выбрать, где встанут его постройки: издали видно те же дома на тех же местах, что и вблизи.
## За вызов - одна постройка, место ей ищет рабочий поток. true - больше делать нечего.
var _drafts: Dictionary = {}  # деревня -> {ключ: [сам список, его копия, сколько уже переписано]}
const COPY := 40  # дворов и пашен за раз


## Списки города читает рабочий поток, а здесь они тем временем меняются, поэтому ему нужна копия. Двух сотен дворов со всем, что в них,
## за один кадр переписывать не надо: деревня ещё за триста метров. Правда - всё переписано.
func _copied(v: Dictionary, q: Dictionary) -> bool:
	var d: Dictionary = _drafts.get_or_add(v.id, {})
	var left := COPY
	for k: String in ["lots", "acres", "streets", "ways", "graves"]:
		if not v.has(k):
			continue
		if not v[k] is Array:
			q[k] = v[k].duplicate(true)
			continue
		var from: Array = v[k]
		if not d.has(k) or not is_same(d[k][0], from) or (d[k][1] as Array).size() > from.size():
			d[k] = [from, []]
		var to: Array = d[k][1]
		while to.size() < from.size():
			if left <= 0:
				return false
			left -= 1
			var one: Variant = from[to.size()]
			to.append(one.duplicate(true) if one is Array or one is Dictionary else one)
		q[k] = to
	_drafts.erase(v.id)
	return true


## Копия деревни для рабочего потока; пусто - ещё не вся переписана.
func _shade(v: Dictionary) -> Dictionary:
	var q := v.duplicate()
	for k: String in ["done", "plots"]:
		q[k] = (v[k] as Array).duplicate()
	for k: String in ["yards", "knows"]:
		q[k] = (v.get(k, {}) as Dictionary).duplicate()
	return q if _copied(v, q) else {}


func _foresee(v: Dictionary) -> bool:
	if v.get("born", false) or v.has("sited"):
		_shades.erase(v.id)
		return true
	if not v.has("streets") and not quarter.lay_soon(v):
		return false  # улицы ещё размечает рабочий поток
	if not _shades.has(v.id):
		if not _shore_soon(v):
			return false
		var q := _shade(v)
		if q.is_empty():
			return false
		q.hist = 1
		q.sites = []
		q.full = Ages.size_now(q)
		_shades[v.id] = q
		return false
	var s: Dictionary = _shades[v.id]
	if s.get("busy", false):
		return false
	var i: int = s.plots.size()
	if i >= int(s.full):
		v.sited = s.sites
		_shades.erase(v.id)
		return true
	Ages.clock = G.sky.time * (i + 1.0) / float(s.full)
	Ages.adopt(s)
	var k := _next_kind(s)
	Ages.clock = -1.0
	if k == "":
		s.full = i
		return false
	s.done.append(k)
	var at: Vector3 = s.get("fire", s.p)
	var site := []
	if k == "fire":
		at = Vector3(s.p.x, G.world.top(s.p.x, s.p.z), s.p.z)
		s.fire = at
	elif not (k in ["pier", "port", "wharf", "annex", "rebuild", "loft", "wall"] or FLEET.has(k)):
		s.busy = true
		G.job(func() -> void:
			var seat := Folk._seat_for(s, k, i)
			(func() -> void:
				s.busy = false
				if seat[0] == Vector3.INF:
					Folk._sat(s, at, [])
					return
				if seat[2] != "":
					s.yards[str(i)] = seat[2]
				Folk._sat(s, seat[0], [k, G.arr(seat[0])])).call_deferred(), false, s.p, false)
		return false
	_sat(s, at, site)
	return false


static func _sat(s: Dictionary, at: Vector3, site: Array) -> void:
	s.plots.append(G.arr(at))
	s.sites.append(site)
	s.pop = maxi(int(s.pop), Layout.souls(s))


var _seats := {}  # деревня -> {k, i, lots, seat, busy}: место под следующую постройку, найденное рабочим потоком


func _picked(v: Dictionary) -> bool:
	return force == "" and v.has("pick") and int(v.pick[1]) == (v.plots as Array).size()


## Что строить дальше и где, решают заранее: за вызов - один шаг, а место, берег и цельную землю под ним щупает рабочий поток. Правда - можно
## закладывать, см. _start_next. Без игрока, за дощечкой загрузки, всё считается сразу.
func place_soon(v: Dictionary) -> bool:
	if force != "" or G.player == null or not G.player.active:
		return true
	var s: Dictionary = _seats.get_or_add(v.id, {})
	if s.get("busy", false) or not _shore_soon(v):
		return false
	var i: int = v.plots.size()
	if not _picked(v):
		v.pick = [_next_kind(v), i]
		return false
	var k: String = v.pick[0]
	if k == "port" and not (v.get("port_site", {}) as Dictionary).is_empty() and not (v.port_site as Dictionary).has("spit"):
		_port_ask(v)  # до места ещё далеко: косу успеют примерить
		return false
	if k in ["", "fire", "pier", "port", "wharf", "annex", "rebuild", "loft", "wall"] or FLEET.has(k) or _known(v, k, i) != Vector3.INF:
		return true
	if s.has("seat") and s.k == k and s.i == i and s.lots == (v.get("lots", []) as Array).size():
		return true
	var q := _shade(v)
	if q.is_empty():
		return false
	s.busy = true
	s.k = k
	s.i = i
	s.lots = (v.get("lots", []) as Array).size()
	s.erase("seat")
	G.job(func() -> void:
		var seat := Folk._seat_for(q, k, i)
		(func() -> void:
			s.seat = seat
			s.busy = false).call_deferred(), false, v.p, false)
	return false


func _shore_soon(v: Dictionary) -> bool:
	if v.has("shore"):
		return true
	var s: Dictionary = _seats.get_or_add(v.id, {})
	if s.get("busy", false):
		return false
	s.busy = true
	var p: Vector3 = v.p
	G.job(func() -> void:
		var got: Variant = Folk._shore_at(p)
		(func() -> void:
			s.busy = false
			if not v.has("shore"):
				v.shore = got).call_deferred(), false, p, false)
	return false


func _start_next(v: Dictionary) -> void:
	var k: String = v.pick[0] if _picked(v) else _next_kind(v)
	v.erase("pick")
	var ready: Dictionary = _seats.get(v.id, {})
	if not ready.get("busy", false):
		_seats.erase(v.id)
	if k == "":
		return
	v.done.append(k)
	var c: Vector3 = v.p
	var i: int = v.plots.size()
	if k == "fire":
		c.y = G.world.top(c.x, c.z)
		v.fire = c
		v.plots.append(G.arr(c))
		var f := G.fires.make(c, "hearth", 0.0)
		f.on = "spit"
		f.fuel = 900.0
		f.rebuild()
		f.ignite()
		return
	if k in ["pier", "port", "wharf"] or FLEET.has(k):
		_water_work(v, k)
		return
	var again := _lost(v) if k == "rebuild" else -1
	if again >= 0:
		v.fix = again
		k = v.done[again]
		i = again
	elif k in ["annex", "rebuild", "loft"]:
		_renew(v, k)
		return
	if k == "wall":
		v.plots.append(G.arr(v.fire))
		v.queue = _palisade(v)
		v.site = v.fire
		_roads(v)
		return
	var seat: Array = ready.seat if again < 0 and ready.has("seat") and ready.k == k and ready.i == i and ready.lots == (v.get("lots", []) as Array).size() else _seat_for(v, k, i, again)
	var best: Vector3 = seat[0]
	var half: float = seat[1]
	var book: String = seat[2]
	var piled: bool = seat[3]
	var big: bool = seat[4]
	if k == "belfry" and v.has("church"):
		best = G.vec(v.church)
		v.erase("church")
	if best == Vector3.INF:
		_no_room(v)
		return
	v.plots.append(G.arr(best))
	var yaw := atan2(best.x - v.p.x, best.z - v.p.z)  # фасадом к огню
	var s := _slope(best, half)
	if k == "field":
		_field(v, best)
		return
	var st: Dictionary = STYLE[v.style]
	var plan := drawing(v, k, i)
	var list: Array = plan[0]
	var plinth: bool = plan[1]
	var y := s.y + (0.16 if plinth else 0.0)
	if not plinth and k != "tower":
		y = (s.x + s.y) * 0.5
	if k == "tower":
		y = s.x + 0.4
	if piled:
		y = clampf(_porch_top(v, best) - 0.1, y, maxf(y, minf(y + 0.6, s.x + 0.85)))  # сваи повыше, чтобы нижняя ступень не ушла в склон, но до земли с низкой стороны достают
	var t := Transform3D(Basis(Vector3.UP, yaw), Vector3(best.x, y, best.z))
	if plinth:
		var h := s.y - s.x + 0.7
		var w := 10.2 if k == "barrack" else 9.6 if k.begins_with("store_") else 6.4 if k.begins_with("shop_") else 8.8 if big else 6.9 if k == "rich" else 5.9
		var base := Blueprint.foot(list, Vector2(w, w - 1.1)) if book == "" else Quarter._foot(book)
		list.push_front(Blueprint._p("block", Vector3(0, -h * 0.5, 0), Vector3(base.x, h, base.y)))
		if book == "":
			_doorsteps(list, t, h, -base.y * 0.5, not TALL.has(k))
			if TALL.has(k) and (s.y - s.x > 0.5 or _stoop(k, t, Blueprint.storey(_mat(v, k), _tall(v, k))) > 0.42):
				list.append_array(_landing(k, t, h, Blueprint.storey(_mat(v, k), _tall(v, k))))
		else:
			list.append_array(_steps(book, t, h, base))
	for q: Array in list:
		q[1] = t * (q[1] as Transform3D)
	if k == "jail":
		v.prison = [G.arr(t.origin), yaw]
		if G.player == null or G.flat(G.player.global_position - t.origin).length() > 45.0:
			Jail.clear(Transform3D(Basis(Vector3.UP, yaw), t.origin))  # на глазах корчует и ровняет стражник, см. Ward
	elif k == "pub":
		(v.get_or_add("pubs", []) as Array).append([G.arr(t.origin), yaw])
	elif k in ["sober", "block"]:
		v[k] = [G.arr(t.origin), yaw]
	elif Shops.KINDS.has(k):
		Shops.found(v, k, t, yaw)
		if k == "shop_food":
			_shop_stove(t)
	var pit := []  # [место, радиус]: копают сверху вниз
	if k == "cellar":
		pit = [[t * Vector3(0, -0.2, -3.1), 0.8], [t * Vector3(0, -0.5, -2.1), 1.0]]
		for f in 2:
			for z: float in [-0.9, 0.0, 0.9]:
				pit.append([t * Vector3(0, -0.5 - f * 0.8, z + 0.3), 1.25])
	if k == "well":
		pit = [[Vector3(best.x, y - 0.4, best.z), 0.75]]
		for d in 5:
			pit.append([Vector3(best.x, y - 1.0 - d * 0.8, best.z), 0.75])
	if not pit.is_empty():
		v.pit = pit.map(func(q: Array) -> Array: return [G.arr(q[0]), q[1]])
		# Колодец копают, когда вокруг уже сложено каменное кольцо: открытой ямы посреди деревни нет ни на глазах, ни без игрока.
		if k != "well" and (not _live.has(v.id) or Rim.hidden(t.origin)):
			dig_out(v)
	v.queue = Blueprint.shutters(list, (v.plots as Array).size())
	v.site = t.origin
	if k == "pen":
		for n in 2 + i % 2:
			G.fauna._pets.append({"k": st.pet, "p": G.arr(t.origin + Vector3(n - 0.8, 0.6, 0.4)), "hp": 40.0, "tame": true, "trust": 9.0, "grown": 1.0, "sad": false, "milk": -9, "wool": -9, "v": v.id})


## Докопать яму под погреб или колодец. most - сколько выемок за раз; при игроке копают лопатами, см. Crew._digging.
func dig_out(v: Dictionary, most := 99) -> void:
	var pit: Array = v.get("pit", [])
	while most > 0 and not pit.is_empty():
		most -= 1
		var q: Array = pit.pop_front()
		G.terrain.dig(G.vec(q[0]), float(q[1]), 0.9)
	if pit.is_empty():
		v.erase("pit")


## Места под постройку нет. Дом, которого нет, в построенных не числится: берутся за следующее. Трём подряд негде встать -
## вокруг всё занято, и новую стройку несколько суток не начинают.
func _no_room(v: Dictionary) -> void:
	var k: String = v.done[-1]
	if Shops.KINDS.has(k) and not (v.get_or_add("nofit", []) as Array).has(k):
		(v.nofit as Array).append(k)
	v.done[-1] = "mend"  # номера участков и построек должны совпадать, а такую запись в счёт не берут
	v.plots.append(G.arr(v.fire))
	var n: int = v.done.size()
	for i in range(n - 3, n):
		if i < 0 or v.done[i] != "mend" or G.vec(v.plots[i]).distance_to(v.fire) > 0.5:
			return
	(v.done as Array).resize(n - 3)
	(v.plots as Array).resize(n - 3)
	v.skip = int(v.get("skip", 0)) + 3
	if _live.has(v.id) and v.get("seen", false) and not v.has("tight"):
		G.say(Lang.t("%s: строить больше негде, вокруг всё занято") % v.name)
	v.tight = snappedf(Ages.now(), 0.01)


## Камень у порога каждой двери: у барака их две. Земля дальше уходит вниз больше, чем на шаг, - от камня спускаются ступени.
func _doorsteps(list: Array, t: Transform3D, h: float, front: float, down: bool) -> void:
	var at := []
	for q: Array in list:
		var o := (q[1] as Transform3D).origin
		if q[0] == "door" and o.y < 1.8 and absf(o.z - front) < 1.0:
			at.append(o.x)
	for x: float in at if at.size() > 1 else [-0.05]:
		list.append(Blueprint._p("block", Vector3(x, -h * 0.5 - 0.14, front - 0.35), Vector3(1.4, h, 0.9)))
		var top := -0.14
		var z := front - 0.80
		for i in 8 if down else 0:
			var e := t * Vector3(x, 0, z - 0.25)
			if t.origin.y + top - G.world.top(e.x, e.z) < 0.45:
				break
			top -= 0.27
			var deep := maxf(0.3, t.origin.y + top - G.world.top(e.x, e.z) + 0.25)
			list.append(Blueprint._p("block", Vector3(x, top - deep * 0.5, z - 0.17), Vector3(1.4, deep, 0.34)))
			z -= 0.34


## Насколько земля у низа наружной лестницы ниже её начала.
func _stoop(k: String, t: Transform3D, step: float) -> float:
	var front := -(5.8 if k == "manor" else 4.6) * 0.5
	var foot := (7.6 if k == "manor" else 6.0) * 0.5 - 0.90 - step * 0.98
	var worst := 0.0
	for q: Vector2 in [Vector2(foot - 0.9, front - 2.6), Vector2(foot - 1.5, front - 2.11)]:
		var low := t * Vector3(q.x, 0, q.y)
		worst = maxf(worst, t.origin.y - 0.14 - G.world.top(low.x, low.z))
	return worst


## На склоне под галереей высокого дома - каменная площадка от порога до низа лестницы, см. Doorway.of: иначе жилец шагал бы
## с порога в пустоту. С площадки на землю сходят по ступени.
func _landing(k: String, t: Transform3D, h: float, step: float) -> Array:
	var front := -(5.8 if k == "manor" else 4.6) * 0.5
	var foot := (7.6 if k == "manor" else 6.0) * 0.5 - 0.90 - step * 0.98
	var left := foot - 1.35
	var out := [Blueprint._p("block", Vector3((left - 0.75) * 0.5, -h * 0.5 - 0.14, front - 0.85), Vector3(-0.75 - left, h, 1.0)),
		Blueprint._p("block", Vector3((left + foot - 0.35) * 0.5, -h * 0.5 - 0.14, front - 1.68), Vector3(1.0, h, 0.66))]
	var drop := _stoop(k, t, step)
	if drop > 0.3 and drop <= 0.6:
		out.append(Blueprint._p("block", Vector3(foot - 0.9, -h * 0.5 - 0.14 - drop * 0.5, front - 2.24), Vector3(1.0, h, 0.46)))
	elif drop > 0.6:
		# Уступ выше шага: от площадки у низа лестницы до самой земли идут каменные ступени, навстречу тому, кто поднимается.
		var mid := front - 2.11
		var top := -0.14
		var x := foot - 0.88
		var wide := 1.05
		for i in 12:
			var o := t * Vector3(x, 0, mid)
			var down := maxf(0.3, t.origin.y + top - G.world.top(o.x, o.z) + 0.2)
			out.append(Blueprint._p("block", Vector3(x, top - down * 0.5, mid), Vector3(wide, down, 1.1)))
			var e := t * Vector3(x - wide * 0.5 - 0.3, 0, mid)
			if t.origin.y + top - G.world.top(e.x, e.z) < 0.34:
				break
			x -= wide * 0.5 + 0.17
			wide = 0.34
			top -= 0.27
	return out


## Цоколь под крыльцом дома из каталога и ступени от него до земли.
func _steps(key: String, t: Transform3D, h: float, base: Vector2) -> Array:
	var out := []
	var q: Dictionary = Houses.BOOK[Houses.id_of(key)]
	var fore := Houses.fore(Houses.id_of(key))
	var x := (Houses.made(key, true).rooms[0].door as Vector3).x
	var z := -base.y * 0.5
	if fore > 1.0:
		var wide := 2.5 if q.porch == "porch" else float(q.w)
		out.append(Blueprint._p("block", Vector3(x if q.porch == "porch" else 0.0, -h * 0.5 - 0.02, -float(q.d) * 0.5 - fore * 0.5), Vector3(wide, h, fore + 0.02)))
		z = -float(q.d) * 0.5 - fore
	var low := t * Vector3(x, 0, z - 0.9)
	var drop := clampf(t.origin.y - G.world.top(low.x, low.z), 0.15, 1.6)
	var n := maxi(1, ceili(drop / 0.24) - 1)
	for i in n:
		var y := -drop * (i + 1) / (n + 1)
		out.append(Blueprint._p("block", Vector3(x, y - h * 0.5, z - 0.18 - i * 0.36), Vector3(1.6, h, 0.36)))
	return out


## Печь съестной лавки: в рабочем углу, устьем к лавочнику.
func _shop_stove(t: Transform3D) -> void:
	var f := G.fires.make(t * Vector3(-1.75, 0.06, ShopPlan.DEPTH * 0.5 - 0.62), "stove", t.basis.get_euler().y)
	f.folk = true
	f.fuel = 300.0
	f.rebuild()


func _stove(t: Transform3D, w: float, d: float) -> void:
	var f := G.fires.make(t * Blueprint.stove_at(w, d), "stove", t.basis.get_euler().y)
	f.folk = true
	f.fuel = 300.0
	f.rebuild()


## Дома, построенные до 1.3.0, стояли почти пустыми, а колодцы - без ворота. Обживаем, когда игрок подходит.
## one - по дому за раз; правда - дома ещё есть.
func _furnish(v: Dictionary, one := false) -> bool:
	var fit: Dictionary = v.get_or_add("fit", {})
	var started := false
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		var k: String = v.done[i]
		if fit.has(str(i)) or (v.get("yards", {}) as Dictionary).has(str(i)) or not k in ["house", "rich", "well"]:
			continue
		if one and started:
			return true
		started = true
		fit[str(i)] = 1
		var at := G.vec(v.plots[i])
		var have := {}
		var door: Build.Piece = null
		var low := 1e9
		for id in G.build.structure.near(at + Vector3(0, 1.0, 0), 4.6):
			var q: Build.Piece = G.build.parts.get(id)
			if q == null or q.folk == 0:
				continue
			have[q.item] = true
			if q.item == "door":
				door = q
			if q.item == "plank" and Flora.low(q):
				low = minf(low, q.xf.origin.y)
			elif q.item == "block" and k == "well":
				low = minf(low, q.xf.origin.y - 0.13)
		if low > 1e8:
			continue
		var yaw := atan2(at.x - v.p.x, at.z - v.p.z)
		if k == "well":
			if not have.has("wellhead"):
				_put(v, ["wellhead", Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, low + 1.42, at.z)), Vector3(2.2, 0.26, 0.26), {}])
			continue
		if v.style in ["tent", "stilt"] or have.has("shelf") or door == null:
			continue
		var w := 6.2 if k == "rich" else 4.6 if i % 2 else 5.2
		var d := 5.0 if k == "rich" else 4.2
		var t := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, low - 0.03, at.z))
		for id in G.build.structure.near(at + Vector3(0, 0.8, 0), 3.6):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.folk > 0 and q.item in ["bed", "bedroll", "chest", "table"]:
				G.build.remove(id)
		for q: Array in Blueprint.interior(w, d, 1 if k == "rich" else 0, float((Blueprint.S.get(STYLE[v.style].wall, Blueprint.S.log) as Array)[1]), Blueprint.STYLE_OF.get(STYLE[v.style].wall, "wood"), i):
			_put(v, [q[0], t * (q[1] as Transform3D), q[2], q[3]])
	return false


## Печи топят утром и вечером: в холод - весь день. Свечи зажигают в сумерках.
## from, us - с какого дома и сколько времени смотреть. Отдаёт, с какого продолжить; -1 - обошли все.
func _hearths(v: Dictionary, from := 0, us := 0) -> int:
	var at := Time.get_ticks_usec()
	var h := G.sky.hour()
	var want := h > 5.5 and h < 8.5 or h > 17.0 and h < 22.5 or G.sky.temperature(v.p) < 4.0
	for f in G.fires.list if from == 0 else []:
		if f.folk and (f.lot or G.flat(f.global_position).distance_to(G.flat(v.p)) < 60.0):
			if want and not f.lit:
				if not f.lot and not _tended(v, f):
					continue  # на глазах огонь сам не займётся: ждёт хозяев
				f.fuel = maxf(f.fuel, 260.0)
				f.ignite()
			elif want:
				f.fuel = maxf(f.fuel, 120.0)
			elif f.lit and f.fuel > 20.0 and not Kitchen.held(f):  # в обед на нём готовят: он гас под поваром и дотлевал ничей
				f.fuel = 20.0
	var dark := h > 17.5 or h < 6.5
	for i in range(from, mini((v.done as Array).size(), (v.plots as Array).size())):
		if us > 0 and i > from and Time.get_ticks_usec() - at > G.us(us):
			return i
		if v.done[i] in ["house", "rich", "pub", "sober", "tall", "manor", "barrack", "stone2", "stone3"]:
			var home_in := -1  # есть ли кто дома: спрашивают, только когда пора зажигать
			for id in G.build.structure.near(G.vec(v.plots[i]) + Vector3(0, 1.2, 0), 5.2 if v.done[i] == "pub" else 3.4):
				var q: Build.Piece = G.build.parts.get(id)
				# Фонарь у двери, за которым смотрят, горит до рассвета и живёт по своим часам, см. Fixture. Здесь его гасили в одиннадцать,
				# он тут же звал фонарщика, и тот всю ночь ходил от двери к двери вместо сна.
				if q and q.folk > 0 and q.fix == "lamp" and not q.data.get("watch", false):
					var lit := dark and (h > 17.0 and h < 23.0 or h < 6.5 and h > 5.0)
					if lit != bool(q.data.get("on", false)):
						# Свечу зажигает и гасит тот, кто дома; пустой дом на виду стоит тёмным.
						if home_in == -1:
							home_in = int(_someone(G.vec(v.plots[i]), 4.6))
						if home_in == 0 and not Rim.hidden(q.xf.origin):
							continue
					q.data.on = lit
					q.data.left = 1.0
	return -1


## Есть ли у огня человек. Нет, а место на виду, - посылают разжечь.
func _tended(v: Dictionary, f: Fire) -> bool:
	var at := f.global_position
	if _someone(at, 4.2) or Rim.hidden(at):
		return true
	if f.boxed():
		return false  # печь в доме: затопят, когда кто-нибудь вернётся
	var box := {"f": f}
	_send_light(v, at, {"do": "cook", "carry": "firewood", "fn": func() -> void:
		if is_instance_valid(box.f):
			(box.f as Fire).fuel = maxf((box.f as Fire).fuel, 260.0)
			(box.f as Fire).ignite()})
	return false


## Послать ближнего свободного человека зажечь огонь. По одному на все огни: следующий пойдёт, когда этот дойдёт.
func _send_light(v: Dictionary, at: Vector3, how: Dictionary) -> void:
	for q: Variant in people:
		if is_instance_valid(q) and not (q as Person)._steps.is_empty() and (q as Person)._steps[-1].has("hearth"):
			return  # уже идут
	var free := Freight.idlers(v)
	if free.is_empty():
		return
	free.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	how.merge({"go": at, "r": 1.7, "t": 2.6, "face": at, "hearth": true, "late": true})  # без late после восьми вечера дело бросали бы, не дойдя
	(free[0] as Person).assign([how])


## Можно ли фонарю загореться прямо сейчас: рядом человек или никто этого не увидит. Нет - посылают человека, и огонь зажжёт он (lit).
func may_light(p: Vector3, lit: Callable) -> bool:
	var foot := Vector3(p.x, minf(p.y, G.world.height(p.x, p.z) + 0.1), p.z)  # фонарь висит, а стоят под ним
	if G.player.asleep or _someone(foot, 4.2) or Rim.hidden(p):
		return true
	var v := _whose(p)
	if not v.is_empty():
		_dim[Vector3i(p * 4.0)] = {"p": foot, "lit": lit, "v": v.id, "t": Time.get_ticks_msec()}
		_lighters(v)
	return false


## Чьё это место: ближайшее обитаемое поселение, считая и его набережную. Порт большого города бывает дальше, чем оживает сам город: игрок
## стоит у фонаря, а жители ещё не вышли. Поэтому ищем среди всех, а не только среди живых сейчас, - фонарщик придёт и оттуда.
func _whose(p: Vector3) -> Dictionary:
	var best := {}
	var bd := 160.0
	for v in around(p, 1, true):
		if v.has("empty") or not (_live.has(v.id) or v.get("ready", false) or v.get("born", false)):
			continue
		var d := G.flat(v.p).distance_to(G.flat(p))
		if v.has("port") and v.port.has("len"):
			d = minf(d, maxf(0.0, G.flat(G.arr_xf(v.port.xf).origin).distance_to(G.flat(p)) - float(v.port.len) * 0.5))
		if d < bd:
			bd = d
			best = v
	return best


const LIGHTERS := 6  # больше фонарщиков разом не выходит
const ROUND := 3  # больше огней одному не достаётся
var _dim := {}  # фонари, что пора зажечь: место -> {p, lit, v, t - когда просили}
var _dim_t := 0


## Фонарщики. Каждый тёмный фонарь достаётся тому, кто дойдёт до него раньше всех, считая и дорогу через прежние его фонари: дальний конец
## набережной берёт тот, кто к нему ближе, а не тот, кто первым вышел. Идут свободные жители, те, кто ещё только собирается за дело, и прохожие.
func _lighters(v: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if now < _dim_t:
		return
	_dim_t = now + 700
	for k: Vector3i in _dim.keys():
		if now - int(_dim[k].t) > 6000:
			_dim.erase(k)  # больше не просит: горит или скрылся
	var taken := {}
	var out := 0
	var men := []  # [человек, где он будет, сколько до того пройдёт, фонари]
	for q: Variant in people:
		if not is_instance_valid(q) or not is_same((q as Person).village, v):
			continue
		var p := q as Person
		var has := lamps_of(p)
		for k: Vector3i in has:
			taken[k] = true
		out += int(not has.is_empty())
		if has.is_empty() and _can_light(p):
			men.append([p, p.global_position, 0.0 if p._steps.is_empty() else 12.0, []])
	var left := _dim.keys().filter(func(k: Vector3i) -> bool: return _dim[k].v == v.id and not taken.has(k))
	if left.is_empty():
		return
	var c: Vector3 = _dim[left[left.size() / 2]].p
	men = men.filter(func(m: Array) -> bool: return c.distance_to(m[1]) < 90.0)
	if men.is_empty() and out < LIGHTERS:
		_lampman(v, left)  # все при деле или далеко: из дома выходит тот, кто сегодня с фонарями
		return
	men.sort_custom(func(x: Array, y: Array) -> bool: return c.distance_squared_to(x[1]) < c.distance_squared_to(y[1]))
	men.resize(mini(men.size(), 14))
	while not left.is_empty():
		var best := INF
		var who := []
		var at := Vector3i.ZERO
		for m: Array in men:
			var busy: int = (m[3] as Array).size()
			if busy >= ROUND or busy == 0 and out >= LIGHTERS:
				continue
			for k: Vector3i in left:
				var d: float = float(m[2]) + (m[1] as Vector3).distance_to(_dim[k].p)
				if d < best:
					best = d
					who = m
					at = k
		if who.is_empty():
			break
		out += int((who[3] as Array).is_empty())
		(who[3] as Array).append(at)
		who[1] = _dim[at].p
		who[2] = best + 4.0  # пока зажигает, прошёл бы ещё столько
		left.erase(at)
	for m: Array in men:
		if (m[3] as Array).is_empty():
			continue
		var p: Person = m[0]
		if p.brain:
			_give_lamps(p.brain, m[3])
			continue
		p.assign((m[3] as Array).map(func(k: Vector3i) -> Dictionary: return {"go": _dim[k].p, "r": 1.7, "do": "lift", "t": 1.6, "face": _dim[k].p, "carry": "", "late": true, "lamp": k, "fn": _dim[k].lit}))


func _give_lamps(b: Brain, keys: Array) -> void:
	for k: Vector3i in keys:
		b.lamps.append({"k": k, "p": _dim[k].p, "fn": _dim[k].lit})


## Выйти фонарщику: взрослый житель, которого сейчас нет на виду. Появляется он, как все: из двери, из-за стены, см. Comings.
func _lampman(v: Dictionary, left: Array) -> void:
	var here := {}
	for q: Variant in people:
		if is_instance_valid(q) and is_same((q as Person).village, v):
			here[(q as Person).index] = true
	var away: Array = lumber.away(v) if v.has("cut") else []
	if Kin.of(v).any(func(r: Dictionary) -> bool: return not r.has("r")):
		Kin.duties(v)  # новые люди, а дела им ещё не раздали
	for r: Dictionary in Kin.of(v):
		var i := int(r.i)
		if here.has(i) or i in away:
			continue
		# Первый - самый дальний от игрока: до него дольше идти. Остальные - ближние к нему, по дороге.
		var me := G.player.global_position
		var first: Vector3i = left.reduce(func(a: Vector3i, b: Vector3i) -> Vector3i: return b if me.distance_squared_to(_dim[b].p) > me.distance_squared_to(_dim[a].p) else a)
		var at: Vector3 = _dim[first].p
		var mine := left.duplicate()
		mine.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return at.distance_squared_to(_dim[a].p) < at.distance_squared_to(_dim[b].p))
		var b := Lampman.new()
		_give_lamps(b, mine.slice(0, ROUND))
		var in_ := (((v.p as Vector3) - at) * Vector3(1, 0, 1)).normalized()
		Brain.spawn(v, i, str(r.r), at + in_ * 1.3, b)
		return


## Фонарщик: обходит свои фонари и уходит домой.
class Lampman extends Brain:
	var _free := 0.0

	func label(q: Person) -> String:
		return "%s, %s\n%s" % [q.pname, Lang.t("фонарщик"), Lang.t("Зажигаю фонари") if not lamps.is_empty() else Lang.t("Иду домой, вечер")]

	func drive(q: Person, dt: float) -> Array:
		if not lamps.is_empty():
			_free = 0.0
			return light(q, dt)
		_free += dt
		done = _free > 3.0  # вдруг рядом ещё один
		return [Vector3.ZERO, 0.0]


## Какие фонари он сейчас идёт зажигать.
static func lamps_of(p: Person) -> Array:
	if p.brain:
		return p.brain.lamps.map(func(e: Dictionary) -> Vector3i: return e.k)
	return p._steps.filter(func(s: Dictionary) -> bool: return s.has("lamp")).map(func(s: Dictionary) -> Vector3i: return s.lamp)


## Можно ли послать его к фонарю: прохожий, свободный или тот, кто к своему делу ещё не приступил и ничего не несёт.
static func _can_light(p: Person) -> bool:
	if p.dead or p.kid or p.state == "sleep" or p._angry > 0.0 or p._scare > 0.0 or p._talk > 0.0 or not p.alarm.is_empty() or not p._way.is_empty():
		return false
	if p.brain is Throng.Stroll or p.brain is Lampman:
		return true
	return p.brain == null and p.village.get("crew") != null and not p.guest and not p._on and not p._load.visible and not p._steps.any(func(s: Dictionary) -> bool: return s.has("ride") or s.has("here") or s.has("high") or s.has("hearth") or s.has("track") or s.get("prey", false))


func _someone(at: Vector3, r: float) -> bool:
	return people.any(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and absf((q as Person).global_position.y - at.y) < 3.2 and G.flat((q as Person).global_position).distance_to(G.flat(at)) < r)


static func _slope(p: Vector3, r: float) -> Vector2:
	var lo := 1e9
	var hi := -1e9
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			var h := G.world.top(p.x + x * r, p.z + z * r)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return Vector2(lo, hi)


func _field(v: Dictionary, p: Vector3) -> void:
	var cr: Array = STYLE[v.style].crop
	var fresh: bool = _live.has(v.id) and not Rim.hidden(p)
	for x in 4:
		G.terrain.paint(Vector3(p.x - 2.4 + x * 1.6, G.world.top(p.x - 2.4 + x * 1.6, p.z), p.z), 1.4, 18)
		for z in 6:
			var q := Vector3(p.x - 2.4 + x * 1.6, 0, p.z - 2.4 + z * 0.8)
			q.y = G.world.top(q.x, q.z)
			if G.flora.sow(cr[(x / 2) % cr.size()], q):
				var key := Flora.crop_key(q)
				G.flora.crops[key].g = 0.02 if fresh else G.rng.randf_range(0.3, 1.0)  # при игроке только посеяли
				G.flora.crops[key].w = 1.0
	G.build.add("scarecrow", Transform3D(Basis.IDENTITY, Vector3(p.x, G.world.top(p.x, p.z - 3.2) + 0.9, p.z - 3.2)), Vector3(0.5, 1.8, 0.4), {"folk": 1}, true)


const PIER := 9  # метров в деревенском причале


func _water_work(v: Dictionary, k: String) -> void:
	var s: Array = v.shore
	var a: float = s[2]
	var p := Vector3(s[0], 0, s[1])
	p.y = G.world.water_level(p.x, p.z)
	var yaw := atan2(-cos(a), -sin(a))
	if k == "pier":
		var list := Blueprint.pier(PIER)
		var t := Transform3D(Basis(Vector3.UP, yaw), p - Vector3(cos(a), 0, sin(a)) * 2.0)
		for q: Array in list:
			q[1] = t * (q[1] as Transform3D)
			_drive_pile(q)
		v.queue = list
		v.site = p - Vector3(cos(a), 0, sin(a)) * 3.0
	elif k in ["port", "wharf"]:
		_quay(v, Transform3D(Basis(Vector3.UP, yaw), p - Vector3(cos(a), 0, sin(a)) * 2.0), k == "port")
	elif _keel_ripe(v, k):
		_lay_keel(v, k)
	else:
		v.keel_wait = k
		v.queue = []
	v.plots.append(G.arr(v.get("site", p)))


## Кадр у причала: x вдоль берега, -z к воде, высота - уровень воды.
func _shore_xf(v: Dictionary) -> Transform3D:
	var s: Array = v.shore
	var a: float = s[2]
	var p := Vector3(s[0], G.world.water_level(s[0], s[1]), s[1])
	return Transform3D(Basis(Vector3.UP, atan2(-cos(a), -sin(a))), p - Vector3(cos(a), 0, sin(a)) * 2.0)


## По какую сторону от причала строить: стапель должен остаться свободным.
func _port_side(v: Dictionary) -> float:
	var y := _yard(v)
	var t := _shore_xf(v)
	return -1.0 if not y.is_empty() and (t.affine_inverse() * Vector3(y[0], t.origin.y, y[1])).x > 0.0 else 1.0


## Свая доходит до дна: чертёж даёт ей 3.8 м, а у конца мостков бывает глубже. Не достав до дна, она висела ни на чём и падала.
static func _drive_pile(q: Array) -> void:
	var t: Transform3D = q[1]
	var size: Vector3 = q[2]
	if q[0] != "log" or absf(t.basis.x.normalized().y) < 0.9 or t.origin.y > G.world.water_level(t.origin.x, t.origin.z):
		return  # не свая: бревно лежит или стоит на настиле, как столб крана
	var top := t.origin.y + size.x * 0.5
	var low := minf(G.world.height(t.origin.x, t.origin.z) - 0.6, t.origin.y - size.x * 0.5)
	q[1] = Transform3D(t.basis, Vector3(t.origin.x, (top + low) * 0.5, t.origin.z))
	q[2] = Vector3(top - low, size.y, size.z)


## Где идёт деревенская пристань: [по какую сторону от причала, где по каждому её пролёту начинается вода]. Считают один раз: по этой
## линии её и строят, и обходят, см. Dockside._built.
func _quay_line(v: Dictionary) -> Array:
	if v.has("quay"):
		return v.quay
	var t := _shore_xf(v)
	var side := _port_side(v)
	var edge := []
	var was := 0.0
	for i in 8:
		var got := 99.0
		var z := 7.0
		while z > -9.0:
			var p := t * Vector3(side * (2.9 + i * 3.0), 0, z)
			var l := G.world.water_level(p.x, p.z)
			if l > -900.0 and G.world.height(p.x, p.z) < l - 0.2:
				got = z
				break
			z -= 0.5
		if got > 90.0:
			break  # берег ушёл в сторону: дальше набережной нет
		was = got if i == 0 else clampf(got, was - 1.0, was + 1.0)
		edge.append(was)
	var out := [side, edge]
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		v.quay = out
	return out


## Набережная с той стороны от причала, где нет стапеля. У большого города - каменный порт, у остальных - мостки.
func _quay(v: Dictionary, t: Transform3D, grand := false) -> void:
	if grand:
		var q: Dictionary = v.get("port_site", {})
		v.erase("port_site")
		if q.is_empty():
			q = Port.scout(_port_job(v))
		if not q.is_empty() and not q.has("spit"):
			q.spit = Mouth.spit({"id": v.id}, q, Mouth.others(v), 1200)  # порт ставят сразу, за дощечкой загрузки: примерить косу раньше было некогда
		if not q.is_empty():
			var f: Transform3D = q.f
			for w: Dictionary in [q] + (q.wings as Array):
				_unwharf(w.f, float(w.len) * 0.5)
			Port.cut(f, -float(q.len) * 0.5 - 0.5, float(q.len) * 0.5 + 0.5, 0.5, Port.DEEP + 6.4, 0.0)
			_clear(f, float(q.len) * 0.5 + 18.0, -32.0, Port.DEEP + 9.0)
			for w: Dictionary in q.wings:
				Port.cut(w.f, -float(w.len) * 0.5 - 2.5, float(w.len) * 0.5 + 0.5, 0.5, Port.DEEP + 3.4, 0.0)
				_clear(w.f, float(w.len) * 0.5 + 10.0, -32.0, Port.DEEP + 6.0)
			v.queue = Port.plan(v, q)
			v.site = f * Vector3(0, 0, 5.0)
			return
	v.erase("quay")
	var line := _quay_line(v)
	var side: float = line[0]
	var edge: Array = line[1]
	# Из чего мостки: у кого что под рукой - брёвна, доски или камень.
	var mats: Array = ["log", "plank", "block"] if v.style in ["wood", "stone"] else ["plank", "log"]
	var list := Blueprint.port(edge, side, wharf_of if wharf_of != "" else "block" if v.style == "stone" and Ages.crafts(v) > 1 else mats[absi(hash(str(v.id) + "wharf")) % mats.size()])
	for q: Array in list:
		q[1] = t * (q[1] as Transform3D)
		_drive_pile(q)
		if q[0] == "block" and (q[2] as Vector3).y > 3.0:
			# Каменный столб доходит до дна.
			var o: Vector3 = (q[1] as Transform3D).origin
			var top := o.y + (q[2] as Vector3).y * 0.5
			var low := minf(G.world.height(o.x, o.z) - 0.5, top - 1.0)
			q[1] = Transform3D((q[1] as Transform3D).basis, Vector3(o.x, (top + low) * 0.5, o.z))
			q[2] = Vector3((q[2] as Vector3).x, top - low, (q[2] as Vector3).z)
	v.queue = list
	v.site = t * Vector3(side * 8.0, 0, 3.0)
	_clear(t * Transform3D(Basis.IDENTITY, Vector3(side * 14.0, 0, 0)), 14.0, -16.0, 6.0)


func _port_job(v: Dictionary) -> Dictionary:
	return {"p": v.p, "fire": v.get("fire", v.p), "shore": v.shore, "yard": _yard(v)}


## Место под порт ищут заранее и в потоке. true - уже известно, есть ли оно.
func _port_known(v: Dictionary) -> bool:
	if v.has("port_site"):
		# Берег под набережную ровняют разом, поэтому начинают, когда туда не смотрят.
		var q: Dictionary = v.port_site
		return q.is_empty() or not _live.has(v.id) or Rim.unseen((q.f as Transform3D).origin)
	if not _live.has(v.id):
		v.port_site = Port.scout(_port_job(v))
		return true
	_port_ask(v)
	return false


## Найти место под порт и примерить косу - рабочему потоку. Место уже есть - только примерить.
func _port_ask(v: Dictionary) -> void:
	if _scouting.has(v.id):
		return
	_scouting[v.id] = true
	var job := _port_job(v)
	var had: Dictionary = (v.get("port_site", {}) as Dictionary).duplicate(true)
	var me := {"id": v.id}
	var others := Mouth.others(v)
	G.job(func() -> void:
		var got := had if not had.is_empty() else Port.scout(job)
		if not got.is_empty():
			got.spit = Mouth.spit(me, got, others)
		(func() -> void:
			_scouting.erase(v.id)
			v.port_site = got).call_deferred(), true, Vector3.INF, false)


## Старые мостки на месте новой набережной разбирают.
func _unwharf(f: Transform3D, half: float) -> void:
	var back := f.affine_inverse()
	for id in G.build.structure.near(f.origin, half + 12.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.folk == 0 or p.data.has("lot") or not p.item in ["log", "plank", "beam", "barrel", "block"]:
			continue
		var o := back * p.xf.origin
		if absf(o.x) < half + 1.0 and o.z > -14.0 and o.z < 5.0 and o.y < 4.0:
			G.build.remove(id)


## Скалы и деревья на месте стройки убирают. Кадр: x - вдоль, z - поперёк.
func _clear(f: Transform3D, half: float, z0: float, z1: float) -> void:
	var back := f.affine_inverse()
	var c := Flora.cell(f.origin)
	for x in range(-3, 4):
		for z in range(-3, 4):
			for it: Dictionary in G.flora.items_of(c + Vector2i(x, z)).duplicate():
				var o := back * (it.p as Vector3)
				if absf(o.x) < half and o.z > z0 and o.z < z1 and not G.flora.gone.has(it.id):
					G.flora.remove(it, 900)


## Где у этой деревни стапель: рядом с причалом, где берег полого уходит в воду. [место, направление к воде]
func _yard(v: Dictionary) -> Array:
	if not v.has("yard"):
		v.yard = []
		var s: Array = v.shore
		var best := 1e9
		for turn: float in [0.0, 0.35, -0.35]:
			var a: float = float(s[2]) + turn
			var d := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-d.z, 0, d.x)
			for off: float in [6.5, -6.5, 9.5, -9.5, 13.0, -13.0]:
				var o := Vector3(s[0], 0, s[1]) + side * off
				for t in range(-16, 10):
					var p := o + d * t
					var l := G.world.water_level(p.x, p.z)
					if l < -900.0:
						continue
					# Кромка воды найдена: выше по склону место под корпус, ниже - глубина.
					var up := G.world.height(p.x - d.x * 4.5, p.z - d.z * 4.5) - l
					var top := G.world.height(p.x - d.x * 7.5, p.z - d.z * 7.5) - l
					var deep := l - G.world.height(p.x + d.x * 7.0, p.z + d.z * 7.0)
					if up > 0.25 and up < 2.2 and top < 3.2 and deep > 0.9 and absf(off) + absf(up - 0.8) * 4.0 < best:
						best = absf(off) + absf(up - 0.8) * 4.0
						v.yard = [p.x - d.x * 4.5, p.z - d.z * 4.5, d.x, d.z, l]
					break
	return v.yard


## Заложить судно: полозья от берега в глубину, корпус на подпорках. Дальше его собирает артель.
static var _hulls: Dictionary = {}  # чертёж -> готов ли; считает рабочий поток


## Готов ли чертёж судна, которое закладывают. Посчитать его в кадре - остановка на секунды, поэтому считает поток, а деревня подождёт.
func _keel_ripe(v: Dictionary, k: String) -> bool:
	if _yard(v).is_empty() or k in Dinghy.KINDS and Dinghy.known(k):
		return true
	var own := Traders.home(v, k)
	var name := own if own != "" else harbor.tuned(v, k)
	var small := k in Dinghy.KINDS
	if not _hulls.has(name):
		_hulls[name] = false
		G.job(func() -> void:
			if small:
				Dinghy.sample(k)
			else:
				Traders.parts(name)
			(func() -> void: _hulls[name] = true).call_deferred(), true)
	return _hulls[name]


## Ждёт ли деревня чертёж. now - ждать некогда, считаем сразу.
func keel_waits(v: Dictionary, now := false) -> bool:
	if not v.has("keel_wait"):
		return false
	if not now and not _keel_ripe(v, v.keel_wait):
		return true
	var k: String = v.keel_wait
	v.erase("keel_wait")
	_lay_keel(v, k)
	if not (v.plots as Array).is_empty() and v.has("site"):
		v.plots[-1] = G.arr(v.site)
	return false


func _lay_keel(v: Dictionary, k: String) -> void:
	var y := _yard(v)
	if y.is_empty():
		v.no_ships = true
		v.done.pop_back()
		v.done.append("boat")
		return
	var d := Vector3(y[2], 0, y[3])
	var o := Vector3(y[0], 0, y[1])
	var side := d.cross(Vector3.UP)
	var kind := k
	var own := Traders.home(v, k)
	var size := Vector2(float(Shipwright.PLANS[k].l), Yard.rib_half(float(Shipwright.PLANS[k].k)) * 1.3)
	if own != "":
		size = Vector2(float(Traders.of(own).l), float(Traders.of(own).wide) * 0.65)
	var at := func(p: Vector3) -> Vector3: return Vector3(p.x, G.world.height(p.x, p.z), p.z)
	var list := []
	# Полозья под размер судна: под лодку два бревна, под большое - шире, толще и дальше вверх по берегу. Прежние остаются.
	var wide := clampf(size.y * 0.20, 0.42, 1.5)
	var up_ := -1 - ceili(maxf(0.0, size.x - 9.0) / 3.6)
	if not v.get("rails", false) or float(v.get("rails_w", 0.42)) < wide - 0.25 or int(v.get("rails_up", -1)) > up_:
		v.rails = true
		v.rails_w = maxf(wide, float(v.get("rails_w", 0.42)))
		v.rails_up = mini(up_, int(v.get("rails_up", -1)))
		var fat := clampf(0.26 + (wide - 0.42) * 0.14, 0.26, 0.42)
		for x: float in [-wide, wide]:
			for i in range(up_, 5):
				var a: Vector3 = at.call(o + side * x + d * (i * 3.6 - 1.9))
				var b: Vector3 = at.call(o + side * x + d * (i * 3.6 + 1.9))
				var ax := (b - a).normalized()
				var z := ax.cross(Vector3.UP).normalized()
				list.append(["log_clean", Transform3D(Basis(ax, z.cross(ax), z), (a + b) * 0.5 + Vector3(0, fat * 0.3, 0)), Vector3(3.9, fat, fat), {"nail": true}])
	var top := -100.0
	if size.x > 8.0:
		o -= d * (size.x * 0.5 - 4.0)  # большому корпусу место выше по берегу
	for i in range(-7, 8):
		top = maxf(top, (at.call(o + d * i * size.x / 15.0) as Vector3).y)
	var base := Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(o.x, top + 0.42, o.z))
	var lift := 0.28 if size.x < Dinghy.SHORT else 0.0  # у лодки скула круглая, подпорка достаёт выше
	for x: float in [-0.42 * size.y, 0.42 * size.y]:
		var many := maxi(2, roundi(size.x / 5.0))  # подпорок вдоль борта столько, сколько нужно длине
		for k_ in many:
			var zz := lerpf(-0.31, 0.30, float(k_) / (many - 1)) * size.x
			var p := base * Vector3(x, lift, zz)
			var h := p.y - 0.03 - G.world.height(p.x, p.z) + 0.2
			list.append(["log", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(p.x, p.y - 0.03 - h * 0.5, p.z)), Vector3(h, 0.24, 0.24), {"prop": 1}])
	if kind in Dinghy.KINDS:
		list.append_array(Dinghy.laid(kind, base))
	else:
		var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, Shaped.KEEL.x * 0.5 - 0.03, 0))
		var name := own if own != "" else harbor.tuned(v, kind)
		v.draft = name
		# Паруса ставят, если видели их у игрока; остальное доделают потом, уже на воде.
		for p: Build.Piece in Traders.parts(name, 3 if Ages.heard(v, "sail") or (Shipwright.PLANS[kind].masts as Array).is_empty() else 2):
			var data: Dictionary = p.data.duplicate(true)
			data.nail = true
			data.hull = 1
			list.append([p.item, base * turn * p.xf, p.size, data])
	v.queue = list
	v.site = base.origin
	v.keel = G.xf_arr(base)


## Судно готово. Игрок рядом - выбивают подпорки, и оно съезжает само; далеко - просто стоит у причала.
func launch(v: Dictionary, seen: bool) -> void:
	if not v.has("site"):
		return
	var c: Vector3 = v.site
	var hull: Array[int] = []
	var props: Array[int] = []
	var big := float(Shipwright.PLANS[v.done[-1]].l) if Shipwright.PLANS.has(v.done[-1]) else 0.0
	if Traders.has(str(v.get("draft", ""))):
		big = float(Traders.of(v.draft).l)
	for id in G.build.structure.near(c + Vector3(0, 1.0, 0), maxf(7.0, big * 0.6 + 4.0)):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.data.has("prop"):
			props.append(id)
		elif p and p.folk > 0 and p.data.has("hull"):
			hull.append(id)
	if hull.size() < 6:
		return
	for id in hull:
		var p: Build.Piece = G.build.parts[id]
		p.folk = 0
		p.data.erase("folk")
		p.data.erase("hull")
	for p: Build.Piece in G.build.rig.spars + G.build.rig.lines:
		if p.data.has("hull"):
			p.folk = 0
			p.data.erase("folk")
			p.data.erase("hull")
	for id in props if not seen else []:
		G.build.remove(id)
	var ship := Vehicle.from_pieces(hull, null)
	if ship == null:
		return
	ship.folk = str(v.id)
	if v.has("draft"):
		(v.get_or_add("plans", {}) as Dictionary)[Harbor._key(ship)] = v.draft
		if not str(v.draft).begins_with(Traders.MARK) and not harbor.fits(v, v.done[-1]):
			# Не рассчитали осадку: сядет у самого причала. Впредь такое не строят.
			v.shoal = v.done[-1]
			harbor.jobs.append({"v": v.id, "ship": ship, "why": "doom", "stage": "doom", "t": 0.03, "last": G.sky.time})
		elif v.get("leaky", false) and seen:
			harbor.leak(v, ship, v.draft)
	v.erase("leaky")
	v.erase("draft")
	var n: int = 0
	for q: String in v.done:
		n += 1 if FLEET.has(q) else 0
	var s: Array = v.shore
	var out := Vector3(cos(float(s[2])), 0, sin(float(s[2])))
	# По обе стороны причала, каждое следующее дальше от берега.
	var spot := Vector3(s[0], 0, s[1]) + out * (6.0 + ((n - 1) / 2) * 7.0) + Vector3(-out.z, 0, out.x) * (3.2 + big * 0.22 if n % 2 == 0 else -3.2 - big * 0.22) + out * big * 0.6
	spot.y = G.world.water_level(s[0], s[1]) + 0.25
	if seen:
		ship.berth = spot
		# Стапель по другую сторону причала: судно обводят вокруг его конца.
		var pier := Vector3(s[0], spot.y, s[1])
		var across := Vector3(-out.z, 0, out.x)
		var here := signf((c - pier).dot(across))
		if v.done.has("pier") and here != signf((spot - pier).dot(across)):
			for side: float in [here, -here]:
				ship.berth_by.append(pier + out * (PIER + 2.0 + big * 0.5) + across * side * (1.8 + big * 0.22))
		ship.go_water(true, props)  # подпорки выбивают люди
		if G.player.global_position.distance_to(c) < 70.0:
			G.say(Lang.t("%s: %s на воду!") % [v.name, {"boat": Lang.t("спускают лодку"), "sailboat": Lang.t("спускают парусник"), "dinghy": Lang.t("спускают шлюпку"), "sloop": Lang.t("спускают шлюп"), "cutter": Lang.t("спускают тендер"), "ketch": Lang.t("спускают кеч"), "brig": Lang.t("спускают бриг"), "galleon": Lang.t("спускают галеон")}.get(v.done[-1], Lang.t("спускают судно"))], "ok")
	else:
		ship.global_position = spot
		ship.moored = true
		ship.reset_physics_interpolation()


## Лодка на якоре: вёсельная или с мачтой. Числится за ближней деревней.
func spawn_boat(t: Transform3D, kind := "boat") -> Vehicle:
	var b := Dinghy.launch(Dinghy.fresh(kind), t, str(at(t.origin, 200.0).get("id", "")))
	b.moored = true
	return b


func _finish(v: Dictionary) -> void:
	keel_waits(v, true)
	dig_out(v)
	while v.has("tear"):  # старый дом разобран до того, как встанет новый, иначе из стен торчат куски прежней крыши
		_tear(v, true)
	for q: Array in v.queue:
		_put(v, q)
	var any := not (v.queue as Array).is_empty()
	v.queue = []
	if any and FLEET.has(v.done[-1]):
		launch(v, false)


func _put(v: Dictionary, q: Array) -> void:
	var data: Dictionary = q[3]
	data.folk = 1
	if data.has("fire"):
		Rooms.kindle(q[0], q[1], data)
		return
	if q[0] in ["chest", "barrel", "shelf"]:
		data.items = _loot(v) if q[0] == "chest" else _pantry(v, q[0])
	G.build.add(q[0], q[1], q[2], data, true)


## Строители кладут по одной детали, пока игрок смотрит.
func _build_step() -> void:
	for k: String in _live:
		var v: Dictionary = villages[k]
		if (v.queue as Array).is_empty() or v.get("crew"):
			continue  # дом кладут сами жители: см. Crew
		var h := G.sky.hour()
		if h < 6.0 or h > 19.5 or storm():
			continue
		for i in 2:
			if (v.queue as Array).is_empty():
				break
			var q: Array = v.queue.pop_front()
			_put(v, q)
			G.snd.at("place_wood" if i == 0 else "nail", (q[1] as Transform3D).origin, -8.0)
		if (v.queue as Array).is_empty():
			built(v)


## Припасы: в бочке - мука, крупа, соль и овощи, на полке - посуда и то, что едят каждый день.
func _pantry(v: Dictionary, where: String) -> Array:
	var all: Array = ["flour", "salt", "grain", "potato", "carrot", "cabbage", "fish_salted", "meat_salted"] if where == "barrel" else ["bowl", "bread", "honey", "candle", "apple", "cheese", "herb", "mushroom"]
	var out := []
	for i in 2 + G.rng.randi() % 2:
		var id: String = all[G.rng.randi() % all.size()]
		if Items.has(id):
			out.append({"id": id, "n": 1 + G.rng.randi() % (6 if where == "barrel" else 3)})
	return out


func _loot(v: Dictionary) -> Array:
	var out := []
	var sell: Array = STYLE[v.style].sell
	for i in 2 + G.rng.randi() % 3:
		var id: String = sell[G.rng.randi() % sell.size()]
		out.append({"id": id, "n": 1 + G.rng.randi() % 4})
	return out


## most - сколько людей поставить за раз. Возвращает true, если пришли ещё не все.
func _people(v: Dictionary, most := 99) -> bool:
	Kin.duties(v)
	var have := 0
	var small := 0
	var here := {}  # чьи люди уже на виду, в том числе ушедшие по делу
	for q in people:
		if is_instance_valid(q) and is_same(q.village, v) and not q.is_queued_for_deletion():
			here[q.index] = q
			if not q.guest:
				small += int(q.kid)
				have += int(not q.kid)
	var homes_at := elder.vacant(v, dwellings(v))
	if homes_at.is_empty() and (v.get("lost", {}) as Dictionary).has(CAMP):
		homes_at.append(G.vec(v.lost[CAMP].at))
	_resettle(v, here.values(), homes_at)
	var cap: int = [5, 8, 14][clampi(G.opt.get("quality", 1), 0, 2)]
	var away: Array = lumber.away(v) if v.has("cut") else []
	var list := Kin.of(v).duplicate()
	var boss := Elder.chief(v)
	for k in list.size():
		if int(list[k].i) == boss and k > cap - 1:
			list.push_front(list.pop_at(k))  # старший на виду всегда
			break
	for k in list.size():
		var i := int(list[k].i)
		if here.has(i) or i in away:
			continue
		if have >= cap:
			break
		if most <= 0:
			return true
		most -= 1
		have += 1
		Laps.made(&"человек")
		var q := Person.new()
		q.setup(v, i)
		q.role = str(list[k].r)
		q.home = homes_at[k % homes_at.size()] if not homes_at.is_empty() else v.fire + Vector3(2, 0, 0)
		q.home += Vector3(0, 0.4, 0)
		q.job = _job(v, q.role, i)
		add_child(q)
		var a := float(q.seed_v % 628) / 100.0
		_step_out(q, v.fire + Vector3(cos(a), 0, sin(a)) * (3.5 + i % 3))
		people.append(q)
		here[i] = q
	var kids: Array = v.get("kids", [])
	for i in kids.size():
		var r: Dictionary = kids[i]
		if small >= 4:
			break
		if here.has(int(r.i)):
			continue
		if most <= 0:
			return true
		most -= 1
		small += 1
		Laps.made(&"человек")
		var q := Person.new()
		q.setup(v, int(r.i))
		q.make_kid(Kin.stage(r))
		q.home = (homes_at[i % homes_at.size()] if not homes_at.is_empty() else v.fire) + Vector3(0, 0.4, 0)
		for o: Dictionary in Kin.of(v):
			if int(o.f) == int(r.f) and here.has(int(o.i)):
				q.home = (here[int(o.i)] as Person).home  # при родителях
				break
		q.job = v.fire
		add_child(q)
		_step_out(q, v.fire + Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * 3.0)
		people.append(q)
	return false


## Чьего дома больше нет - сняли, перенесли или дали место у огня, пока крыши не было, - тот живёт отныне там, где свободнее, а не
## ложится на голую землю. Идёт туда сам, как стемнеет.
func _resettle(v: Dictionary, here: Array, homes_at: Array) -> void:
	if homes_at.is_empty():
		return
	var all := dwellings(v) + homes_at
	var load := homes_at.map(func(_h: Vector3) -> int: return 0)
	var out: Array[Person] = []
	for q: Person in here:
		if all.any(func(h: Vector3) -> bool: return G.flat(h).distance_to(G.flat(q.home)) < 1.5):
			for i in homes_at.size():
				load[i] += int((homes_at[i] as Vector3).distance_to(q.home) < 1.5)
		elif not q.guest and q.brain == null and q.state != "sleep":
			out.append(q)
	for q in out:
		var i := load.find(load.min())
		load[i] += 1
		q.home = (homes_at[i] as Vector3) + Vector3(0, 0.4, 0)


## Житель у костра. Если это место на виду, он выходит из своего дома, а нет - из-за стены или из-за околицы.
func _step_out(q: Person, w: Vector3) -> void:
	w.y = G.world.top(w.x, w.z) + 0.3
	q.global_position = w
	if not Rim.hidden(w):
		var own := q.home - Vector3(0, 0.4, 0)
		if G.flat(own).distance_to(G.flat(w)) > 2.0 and Rim.hidden(q.home) and own.distance_to(G.player.global_position) > 3.6 and not Doorway.of(q.village, q.home).is_empty():
			q.global_position = q.home + Vector3(0, 0.1, 0)  # из своего дома дорогу знает сам
		else:
			Comings.bring(q, w, true)
			q.inbound = Vector3.INF
		q._goal = w
		q.state = "walk"
		q._t = 25.0
	q.reset_physics_interpolation()


## Виден ли игроку кто-нибудь из жителей: пока видно, деревню не сворачивают.
func _watched(v: Dictionary) -> bool:
	for q: Variant in people:
		if is_instance_valid(q) and is_same((q as Person).village, v) and (q as Person).brain == null and not Rim.unseen((q as Person).global_position):
			return true
	return false


func _job(v: Dictionary, role: String, i: int) -> Vector3:
	var want: String = {"farmer": "field", "smith": "smith", "weaver": "craft", "fisher": "pier"}.get(role, "")
	for k in v.done.size():
		if v.done[k] == want and k < v.plots.size():
			return G.vec(v.plots[k])
	if role == "trader":
		return v.fire + Vector3(3.2, 0, 1.0)
	var a := float(i) * 1.9
	return v.fire + Vector3(cos(a), 0, sin(a)) * 24.0


# --- торговля, просьбы, учёба


func _restock(v: Dictionary) -> void:
	v.stock_day = G.sky.day()
	var s := {}
	var st: Dictionary = STYLE[v.style]
	for id: String in st.sell:
		s[id] = 2 + G.rng.randi() % 8
	for id: String in ["torch", "arrow", "bandage", "bucket", "seeds"]:
		if G.rng.randf() < 0.5:
			s[id] = 1 + G.rng.randi() % 4
	s["map"] = 1
	# Продают то, что сами делают: металл не лучше своего.
	var metal: String = Items.METALS.keys()[clampi(tier(v), 0, 4)]
	for k: String in ["axe", "pick", "knife", "shovel", "hoe", "saw"]:
		if G.rng.randf() < (0.6 if v.done.has("smith") else 0.4) and Items.has("%s_%s" % [k, metal]):
			s["%s_%s" % [k, metal]] = 1 + G.rng.randi() % 2
	if tier(v) > 0:
		s["ingot_" + metal] = 1 + G.rng.randi() % 3
	if tier(v) > 2 and v.done.has("smith"):
		s["nails"] = 12
	for id: String in ["candle", "lamp_dish", "candlestick"]:
		if G.rng.randf() < 0.5:
			s[id] = 1 + G.rng.randi() % 4
	if v.knows.has("lamp"):
		s["lantern"] = 1
		for id: String in ["lamp_tin", "lamp_deck", "lamp_anchor", "lamp_cabin", "sconce", "candelabra", "chandelier_wheel", "lamp_street", "lamp_stern", "chandelier", "brazier"]:
			if G.rng.randf() < 0.3:
				s[id] = 1 + G.rng.randi() % 2
	if v.knows.has("glass"):
		s["window"] = 2
	s.erase("seeds")
	for c: String in st.crop:
		var sid := "seed_" + c
		if Items.has(sid):
			s[sid] = 4
		elif Items.has(c):
			s[c] = 4
	v.stock = elder.steward.stocked(v, s)
	v.coins = maxi(int(v.coins), 50 + 14 * int(v.done.size()))


func quest_of(v: Dictionary) -> Dictionary:
	if (v.quest as Dictionary).is_empty():
		var buy: Array = STYLE[v.style].buy
		var pool: Array = buy + ["plank", "stone", "firewood", "hide", "bread", "meat_cooked", "brick", "rope", "log"]
		if Larder.days(v) < 2.0:
			pool = Larder.ASK
		var id: String = pool[G.rng.randi() % pool.size()]
		var n: int = clampi(int(26.0 / maxf(1.0, float(maxi(1, price(id))))), 1, 14)
		v.quest = {"id": id, "n": n, "pay": maxi(8, int(price(id) * n * 1.7) + 4)}
	return v.quest


## Еда от игрока ложится в общие припасы. paid - продана, а не подарена.
func feed(v: Dictionary, id: String, n: int, paid := false, fresh := 1.0) -> void:
	var one := Larder.worth(id) * lerpf(0.5, 1.0, clampf(fresh * 1.6, 0.0, 1.0))
	if one <= 0.0:
		return
	var k := one * n
	if not paid and outcry.honest(v, id, n) < 0.5:
		Larder.add(v, k)
		return  # краденое вернул: в погреб, а не в заслугу
	var dear := Larder.dear(v)
	var over := Larder.food(v) + k - Larder.keep(v) * Larder.eaters(v)
	Larder.add(v, k)
	if paid:
		return
	if over >= one:
		# В погреб больше не лезет: лишнее идёт в лавку.
		v.stock[id] = int(v.stock.get(id, 0)) + mini(n, floori(over / one))
	thanks(v, 1.2 * k * dear, "food")
	Envoy.eased(v, id, n, k)


const WASH := 7.0  # на сколько за сутки можно поднять имя, пока оно ниже нуля


## Доброе имя растёт только отсюда: здесь, в этой деревне, по крохам, пока не наберётся на целое очко. what - чем помог (см.
## Grudge.WEIGHT): об этом узнают враги деревни. Кто помогает обеим сторонам войны, тому обе верят хуже.
func thanks(v: Dictionary, k: float, what := "") -> void:
	grudge.helped(v, what, k)
	elder.credit(v, k)
	v.thank = float(v.get("thank", 0.0)) + _wash(v, k * grudge.trust(v))
	var n := floori(float(v.thank))
	if n > 0:
		v.thank = float(v.thank) - n
		v.rep = maxi(int(v.rep), mini(100, int(v.rep) + n))


## Отмываться долго: пока имя ниже нуля, верят вполсилы, а при свежей дурной славе ещё меньше, и за сутки зачтут немного,
## сколько ни вывали. Подорвать доверие куда быстрее: см. Gossip.toll.
func _wash(v: Dictionary, k: float) -> float:
	if int(v.rep) >= 0:
		return k
	k *= 0.5 if gossip.sins(v).is_empty() else 0.35
	var day := G.sky.day()
	var had: Array = v.get("wash", [day, 0.0])
	var got := float(had[1]) if int(had[0]) == day else 0.0
	k = clampf(WASH - got, 0.0, k)
	v.wash = [day, snappedf(got + k, 0.01)]
	return k


## Тепло к игроку: угощение на столе, круг в таверне. От него охотнее идут в отряд.
func warm(v: Dictionary, k: float) -> void:
	v.kind = minf(4.0, float(v.get("kind", 0.0)) + k * grudge.trust(v))


func do_quest(v: Dictionary) -> bool:
	var q := quest_of(v)
	if not G.player.bag.take(q.id, q.n):
		return false
	G.player.bag.gain({"id": "coin", "n": Debt.earn({"village": v.id}, int(q.pay))})
	thanks(v, 12.0, "food" if Items.get_def(q.id).has("food") else "cure" if q.id in ["medicine", "bandage"] else "stuff")
	v.work += 0.9
	feed(v, q.id, int(q.n), true)
	v.quest = {}
	G.snd.ui("coin")
	return true


## Чему вещь в руках может научить деревню.
static func lesson(id: String) -> String:
	if id == "brick" or id == "brick_raw":
		return "brick"
	if id in ["glass", "window"]:
		return "glass"
	if id in ["ingot_iron", "ore_iron", "ingot_steel"] or id.ends_with("_iron") or id.ends_with("_steel"):
		return "iron"
	if id in ["helm", "sail", "paddle"]:
		return "ship"
	if id in ["tiles", "tile"]:
		return "tiles"
	if Lamps.has(id) and not id in ["candle", "lamp", "lamp_dish", "pumpkin_lamp"]:
		return "lamp"
	return ""


func teach(v: Dictionary, k: String) -> void:
	if k != "ship":
		Ages.learn(k, v.p)
	v.knows[k] = true
	thanks(v, 15.0, "teach")
	v.work += 1.0
	G.snd.ui("learn")


## Игрок что-то построил рядом - жители подсмотрели.
func watched(kind: String, item: String, p: Vector3) -> void:
	var own: String = kind if kind in ["ship", "sail"] else lesson(item)
	if own != "":
		Ages.learn(own, p)
	var v := at(p, 60.0)
	if v.is_empty():
		return
	var k := "ship" if kind == "ship" else lesson(item)
	if k != "" and not v.knows.has(k):
		teach(v, k)
		G.say(Lang.t("%s: жители подсмотрели, как %s") % [v.name, KNOW[k]], "ok")


func save() -> Dictionary:
	var out := {"_kin": 1, "_fair": 1, "_walked": _walked.keys(), "_era": era, "_war": war.save(), "_trek": trek.save(), "_exodus": exodus.save(), "_deeds": deeds.save(), "_jail": jail.save(), "_debts": debts.save(), "_gang": gang.save(), "_culprit": culprit.save(), "_hole": hole.save(), "_gossip": gossip.save(), "_grudge": grudge.save(), "_lading": lading.save(), "_refit": refit.save(), "_shops": shops.save(), "_lumber": lumber.save(), "_harbor": harbor.save(), "_dockside": dockside.save(), "_seas": seas.save(), "_freight": freight.save(), "_parcel": parcel.save(), "_elder": elder.save(), "_report": report.save(), "_squad": squad.save(), "_crew": crew.save(), "_fleet": fleet.save(), "_lone": graves.save_lone()}
	for k: String in villages:
		var v: Dictionary = villages[k]
		if not v.born:
			continue
		var left: Array = (v.crew as Crew).rest() if v.get("crew") else v.queue
		var q := v.duplicate()
		q.erase("crew")
		q.erase("plan")
		if v.has("tear"):
			# Дом в улице восстановится сам, а этот так и стоит полуразобранный.
			q.tear = (v.tear as Array).filter(func(i: int) -> bool: return G.build.parts.has(i) and not (G.build.parts[i] as Build.Piece).data.has("lot"))
			if (q.tear as Array).is_empty():
				q.erase("tear")
		q.flaw = false
		q.stage = "" if left.is_empty() else "build"
		if v.has("site"):
			q.site = G.arr(v.site)
		q.p = G.arr(v.p)
		q.fire = G.arr(v.fire)
		q.queue = left.map(func(e: Array) -> Array: return [e[0], G.xf_arr(e[1]), G.arr(e[2]), e[3]])
		out[k] = q
	return out


## Мир записан до того, как появились хутора на отшибе. Где игрок уже был, там их не будет: дом не вырастает на знакомом лугу.
func _trodden() -> Array:
	var out := {}
	for q: Vector2i in G.game.seen:
		for e: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			var c := Vector2i(((Vector2(q) + e) * G.game.CELL / CELL).floor())
			out["%d,%dh" % [c.x, c.y]] = true
	return out.keys()


func restore(d: Dictionary) -> void:
	Kin.upgrade(d)
	d.erase("_kin")
	var unfair := not d.has("_fair")  # записан, когда за скотину считали и волка у загона
	d.erase("_fair")
	_walked = {}
	for k: String in d.get("_walked", _trodden()):
		_walked[k] = true
	d.erase("_walked")
	era = d.get("_era", {})
	d.erase("_era")
	war.restore(d.get("_war", {}))
	trek.restore(d.get("_trek", []))
	exodus.restore(d.get("_exodus", {}))
	deeds.restore(d.get("_deeds", {}))
	d.erase("_exodus")
	d.erase("_deeds")
	jail.restore(d.get("_jail", {}))
	debts.restore(d.get("_debts", []))
	d.erase("_jail")
	gang.restore(d.get("_gang", []))
	d.erase("_gang")
	culprit.restore(d.get("_culprit", {}))
	d.erase("_culprit")
	hole.restore(d.get("_hole", {}))
	d.erase("_hole")
	gossip.restore(d.get("_gossip", []))
	d.erase("_gossip")
	grudge.restore(d.get("_grudge", {}))
	d.erase("_grudge")
	lading.restore(d.get("_lading", []))
	d.erase("_lading")
	refit.restore(d.get("_refit", []))
	d.erase("_refit")
	shops.restore(d.get("_shops", []))
	d.erase("_shops")
	lumber.restore(d.get("_lumber", []))
	d.erase("_lumber")
	harbor.restore(d.get("_harbor", {}))
	d.erase("_harbor")
	dockside.restore(d.get("_dockside", {}))
	d.erase("_dockside")
	seas.restore(d.get("_seas", []))
	d.erase("_seas")
	freight.restore(d.get("_freight", []))
	d.erase("_freight")
	parcel.restore(d.get("_parcel", []))
	d.erase("_parcel")
	elder.restore(d.get("_elder", {}))
	d.erase("_elder")
	report.restore(d.get("_report", {}))
	d.erase("_report")
	squad.restore(d.get("_squad", {}))
	d.erase("_squad")
	crew.restore(d.get("_crew", {}))
	d.erase("_crew")
	fleet.restore(d.get("_fleet", {}))
	graves.lone = d.get("_lone", [])
	d.erase("_lone")
	d.erase("_fleet")
	d.erase("_war")
	d.erase("_trek")
	for k: String in d:
		if k.begins_with("_"):
			continue  # это записи общих дел, а не деревни
		var v: Dictionary = d[k]
		v.p = G.vec(v.p)
		v.fire = G.vec(v.fire)
		if v.has("site"):
			v.site = G.vec(v.site)
		v.queue = (v.get("queue", []) as Array).map(func(e: Array) -> Array: return [e[0], G.arr_xf(e[1]), G.vec(e[2]), e[3]])
		v.plan = (v.queue as Array).duplicate()
		villages[k] = v
		if v.has("folks") and k.begins_with("n"):
			born.append(k)
	if unfair:
		gossip.amnesty()
