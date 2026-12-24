class_name Folk
extends Node3D
## Деревни: где стоят, что строят, что умеют и чем торгуют. Растут сами, а у игрока учатся быстрее.

const CELL := 380.0
const GROWN := 3.0  # за сколько дней ребёнок вырастает
static var NAMES_M: Array[String] = Lang.list(["Мирон", "Остап", "Лука", "Тихон", "Савва", "Богдан", "Аким", "Ждан", "Рустам", "Амар", "Тао", "Кито", "Юрий", "Гаврила", "Ларс", "Омар"])
static var NAMES_F: Array[String] = Lang.list(["Агата", "Злата", "Марфа", "Устинья", "Лада", "Дарина", "Аиша", "Лейла", "Мэй", "Найя", "Ульяна", "Веста", "Ингрид", "Зоя", "Амина", "Тамара"])
static var PLACES: Array[String] = Lang.list(["Берёзовка", "Каменка", "Заречье", "Высокий Яр", "Липки", "Ольховка", "Тихая Заводь", "Семь Сосен", "Глинище", "Ветреная", "Медвежий Угол", "Соляной Брод", "Песчанка", "Рассвет", "Дальняя", "Подгорье", "Синий Мыс", "Кедровка", "Луговая", "Старая Пристань"])
const STYLE: Dictionary = {
	"wood": {"wall": "log", "roof": "thatch", "cloth": [Color("b04a3a"), Color("d8c9a4"), Color("5c7048"), Color("46627e"), Color("8a6a4a")], "skin": Color(1.0, 0.97, 0.94), "crop": ["wheat", "cabbage", "carrot"], "sell": ["plank", "log", "honey", "hide", "bread", "rope"], "buy": ["ingot_iron", "salt", "glass"], "pet": "sheep"},
	"stone": {"wall": "block", "roof": "tiles", "cloth": [Color("6c5a8a"), Color("c7b288"), Color("7a3f3a"), Color("4d5a66"), Color("9a8a5a")], "skin": Color(0.97, 0.90, 0.84), "crop": ["wheat", "potato", "flax"], "sell": ["block", "coal", "ore_iron", "cheese", "wool", "mortar"], "buy": ["plank", "meat_smoked", "cloth"], "pet": "goat"},
	"adobe": {"wall": "adobe", "roof": "flat", "cloth": [Color("e8dcc0"), Color("c9763a"), Color("4a7d86"), Color("b9402f"), Color("d9b44a")], "skin": Color(0.72, 0.55, 0.42), "crop": ["corn", "melon", "cotton"], "sell": ["adobe", "cotton", "melon", "salt", "sand", "pot"], "buy": ["plank", "bucket_water", "ingot_copper"], "pet": "camel"},
	"stilt": {"wall": "bamboo", "roof": "thatch", "cloth": [Color("d9653a"), Color("3f8a6a"), Color("e2c15a"), Color("8a3a5a"), Color("4a6a9a")], "skin": Color(0.80, 0.63, 0.48), "crop": ["rice", "tea", "corn"], "sell": ["bamboo", "rice", "tea", "banana", "fish_smoked", "medicine"], "buy": ["ingot_iron", "salt", "glass"], "pet": "chicken"},
	"tent": {"wall": "tent", "roof": "", "cloth": [Color("8a6a4c"), Color("c9b08a"), Color("6a5444"), Color("a4553a"), Color("d8d0c0")], "skin": Color(0.90, 0.76, 0.64), "crop": ["cabbage"], "sell": ["hide", "coat_fur", "meat_smoked", "bone", "fat", "hat_fur"], "buy": ["firewood", "grain", "tea"], "pet": "dog"},
}
const PRICE: Dictionary = {"shell": 1, "beads": 12, "log": 4, "plank": 1, "hide": 5, "leather": 9, "honey": 8, "bread": 5, "rope": 2, "salt": 4, "glass": 7, "block": 2, "coal": 3, "ore_iron": 6, "ore_copper": 4, "ore_tin": 5, "ore_gold": 22, "cheese": 9, "wool": 4, "mortar": 2, "cloth": 9, "adobe": 1, "brick": 1, "cotton": 3, "melon": 5, "sand": 1, "pot": 4, "bamboo": 1, "rice": 2, "tea": 4, "banana": 2, "medicine": 30, "coat_fur": 60, "hat_fur": 18, "bone": 2, "fat": 3, "firewood": 1, "grain": 1, "ingot_iron": 14, "ingot_copper": 9, "ingot_bronze": 13, "ingot_tin": 9, "ingot_steel": 34, "ingot_gold": 60, "crystal": 18, "map": 15, "book": 14, "lantern": 34, "musket": 190, "gunpowder": 5, "bullet": 1, "arrow": 1, "bow": 20, "compass": 40, "spyglass": 60, "saddle": 48, "nails": 1, "stick": 0, "stone": 0, "dirt": 0, "fiber": 0, "gravel": 0, "clay": 1, "feather": 1, "meat": 4, "meat_cooked": 6, "meat_smoked": 6, "fish_smoked": 6, "bucket_water": 3, "window": 20, "door": 9, "brick_raw": 0, "berries": 1, "coin": 1}
static var KNOW: Dictionary = Lang.deep({"brick": "обжигать кирпич", "glass": "делать окна со стеклом", "iron": "плавить железо", "ship": "строить корабли", "tiles": "крыть черепицей", "lamp": "делать фонари"})

var villages: Dictionary = {}  # "x,z" -> данные
var people: Array[Person] = []
var _none: Dictionary = {}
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
var deeds := Deed.new()
var squad := Squad.new()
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


## Как здесь относятся к игроку: [словами, цвет]. Доброе имя зарабатывают просьбами, подарками и наукой.
static func mood(v: Dictionary) -> Array:
	var r := int(v.get("rep", 0))
	var word := Lang.t("враги") if r <= -30 else Lang.t("сердятся") if r < -5 else Lang.t("присматриваются") if r < 10 else Lang.t("знают тебя") if r < 35 else Lang.t("друзья") if r < 80 else Lang.t("родная деревня")
	return ["%s, %s%d" % [word, "+" if r > 0 else "", r], Color("c0392b") if r <= -30 else Color("d9782d") if r < -5 else Color("a89878") if r < 10 else Color("8fae3c") if r < 35 else Color("4f9a2e")]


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


## Где стояла бы деревня в этой клетке мира. Одинаково при одном сиде.
## У новых миров деревни жмутся к рекам и открытым местам: вдоль русла в клетке бывает и вторая, в глухом лесу их почти нет.
func site(c: Vector2i, second := false) -> Dictionary:
	var k := "%d,%d" % [c.x, c.y] + ("r" if second else "")
	if villages.has(k):
		return villages[k]
	if _none.has(k):
		return {}
	var r := RandomNumberGenerator.new()
	r.seed = hash([G.seed_value, c.x, c.y, 77 if not second else 78])
	var near := G.rules >= 3
	if r.randf() < 0.12 and not near:
		_none[k] = true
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
			if second and not by or second and G.flat(site(c).get("p", Vector3.INF)).distance_to(Vector2(x, z)) < 150.0:
				continue
			# У реки селятся охотнее, в чаще - почти никогда.
			cost += (0.0 if by else 2.2) + (3.0 if q.biome in [3, 4, 8] and not by else 0.0)
		if cost < bs:
			bs = cost
			best = {"x": x, "z": z, "b": q.biome, "y": q.height}
	if near and not best.is_empty() and best.b in [3, 4, 8] and not _by_river(best.x, best.z) and r.randf() < 0.62:
		best = {}  # глухой лес
	if best.is_empty() or bs > (7.0 if not near else 8.0):
		_none[k] = true
		return {}
	var st: String = {2: "wood", 3: "wood", 4: "wood", 5: "tent", 6: "adobe", 7: "adobe", 8: "stilt", 9: "stone"}.get(int(best.b), "wood")
	if st == "wood" and r.randf() < 0.3 and best.b == 2:
		st = "stone"
	var v := {"id": k, "p": Vector3(best.x, best.y, best.z), "style": st, "name": PLACES[r.randi() % PLACES.size()], "pop": 3 + r.randi() % 2, "done": [], "plots": [], "knows": {}, "rep": 0, "born": false, "work": 0.0, "last": G.sky.time, "queue": [], "fire": Vector3(best.x, best.y, best.z), "seen": false, "stock": {}, "coins": 60 + r.randi() % 80, "quest": {}, "stock_day": -1, "a0": r.randf() * TAU}
	if near and G.flat(v.p).length() > 1500.0 and _islet(v.p):
		# Дикий остров: люди живут просто и ничего не слышали о большой земле, пока не подсмотрят у игрока.
		v.wild = true
		v.name = [Lang.t("Остров Рифов"), Lang.t("Остров Черепах"), Lang.t("Остров Пальм"), Lang.t("Остров Ветров"), Lang.t("Дымный остров"), Lang.t("Остров Раковин"), Lang.t("Остров Туманов"), Lang.t("Акулий остров")][r.randi() % 8]
		v.style = "stilt" if best.b in [7, 8, 6, 1] else "tent"
		v.pop = 4 + r.randi() % 4
	villages[k] = v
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


func at(p: Vector3, r: float) -> Dictionary:
	for k: String in _live:
		if G.flat(villages[k].p).distance_to(G.flat(p)) < r:
			return villages[k]
	return {}


## Ближайшие деревни для карты и слухов.
func around(p: Vector3, n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			var v := site(c + Vector2i(dx, dz))
			if not v.is_empty():
				out.append(v)
			if G.rules >= 3:
				var w := site(c + Vector2i(dx, dz), true)
				if not w.is_empty():
					out.append(w)
	for k in born:
		if maxf(absf(villages[k].p.x - p.x), absf(villages[k].p.z - p.z)) < (n + 0.5) * CELL:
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
	villages[v.id] = v
	born.append(v.id)
	Exodus.join(v, men, kind)
	if not cast and kind == "left":
		v.rep = -8
	if G.flat(p).distance_to(G.flat(G.player.global_position)) < 62.0:
		_enter(v)
	return v


func _physics_process(dt: float) -> void:
	if G.player and G.player.active:
		fleet.sail(dt)


func _enter_tree() -> void:
	if seas.get_parent() == null:
		add_child(seas)


func _process(dt: float) -> void:
	if G.player == null or not G.player.active:
		return
	_t -= dt
	_bt -= dt
	_at -= dt
	if _at < 0.0 and not _owing.is_empty():
		_at = 0.05
		if Ages.pending(_owing[0]):
			Ages.work(_owing[0], 10)
		else:
			_owing.pop_front()
	feud.tick(dt)
	war.tick(dt)
	trek.tick(dt)
	exodus.tick(dt)
	deeds.tick(dt)
	Envoy.watch(dt)
	gossip.tick(dt)
	squad.tick(dt)
	crew.tick(dt)
	fleet.tick(dt)
	if _bt < 0.0:
		_bt = 0.9
		_build_step()
	if _t > 0.0:
		return
	_t = 1.0
	for i in range(people.size() - 1, -1, -1):
		if not is_instance_valid(people[i]):
			people.remove_at(i)
	Ages.sync()
	var p := G.player.global_position
	G.game.explore()
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for i in 18 + born.size():
		# В каждой клетке бывает и вторая деревня, у реки.
		if i >= 9 and i < 18 and G.rules < 3:
			continue
		var v: Dictionary = villages[born[i - 18]] if i >= 18 else site(c + Vector2i(i % 3 - 1, i / 3 % 3 - 1), i >= 9)
		if v.is_empty():
			continue
		var d := G.flat(v.p).distance_to(G.flat(p))
		if d < 230.0 and not _live.has(v.id) and not _owing.has(v):
			if v.get("ready", false):
				Ages.owe(v)
			if Ages.pending(v):
				_owing.append(v)
		if d < 62.0 and not _live.has(v.id):
			_enter(v)
		elif d > 95.0 and _live.has(v.id):
			_leave(v)
		if d < 40.0 and int(squad.mates.size()) > 0:
			squad.known[v.id] = true
		if d < 40.0 and not v.seen:
			v.seen = true
			G.say(Lang.t("%s: здесь живут люди") % v.name, "ok")
			G.snd.ui("learn")
			G.hud.tips.did("village")
	for k: String in _live:
		_grow(villages[k])


# --- застройка


## Деревня достраивается по дому за раз, пока до неё далеко: так нет рывка. См. Ages.
func _found_step(v: Dictionary) -> void:
	Ages.found(v)


func _enter(v: Dictionary) -> void:
	var gone: float = G.sky.time - float(v.last) if v.get("ready", false) and not Ages.pending(v) and not v.has("grew") else 1.0
	Ages.hurry(v)
	_owing.erase(v)
	_live[v.id] = true
	var cr := Crew.new()
	cr.setup(v)
	add_child(cr)
	v.crew = cr
	if gone > 0.12 and not (v.queue as Array).is_empty():
		_finish(v)
		built(v)
	v.last = G.sky.time
	Ages.scorch(v)
	deeds.claim(v)
	_shelter(v)
	_furnish(v)
	_people(v)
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
	var dt: float = G.sky.time - float(v.last)
	v.last = G.sky.time
	v.work += dt * (0.9 if Larder.hungry(v) else 1.6)  # рядом с игроком живее: есть у кого учиться и кому показать
	_kin(v, dt)
	if v.has("tear"):
		_tear(v)
		return
	if G.rng.randf() < 0.2:
		_ruins(v)
		if v.has("tear"):
			return
	if (v.queue as Array).is_empty() and v.get("stage", "") == "" and (v.work > 1.2 and v.done.size() < (Ages.limit(v) if v.has("folks") else 46) or v.work > 0.15 and _lost(v) >= 0):
		v.work = 0.0
		_start_next(v)
		if v.get("crew") and not (v.queue as Array).is_empty():
			(v.crew as Crew).begin(v.done[-1])
		if not (v.queue as Array).is_empty() and _live.has(v.id):
			G.say(Lang.t("%s: начали строить %s") % [v.name, {"house": Lang.t("дом"), "rich": Lang.t("новый дом"), "field": Lang.t("огород"), "well": Lang.t("колодец"), "pen": Lang.t("загон"), "smith": Lang.t("кузницу"), "craft": Lang.t("мастерскую"), "tower": Lang.t("вышку"), "pier": Lang.t("пристань"), "boat": Lang.t("лодку"), "sailboat": Lang.t("парусник"), "dinghy": Lang.t("шлюпку"), "sloop": Lang.t("шлюп"), "cutter": Lang.t("тендер"), "ketch": Lang.t("кеч"), "brig": Lang.t("бриг"), "annex": Lang.t("пристройку к дому"), "rebuild": Lang.t("новый дом на месте старого"), "market": Lang.t("рынок"), "hall": Lang.t("ратушу"), "wall": Lang.t("ограду вокруг города")}.get(v.done[-1], Lang.t("что-то"))])
	if v.stock_day != G.sky.day():
		_restock(v)
	var fires := 0
	for f in G.fires.list:
		if f.global_position.distance_to(v.fire) < 2.0:
			fires += 1
			if G.sky.hour() > 17.0 or G.sky.hour() < 6.0:
				f.fuel = maxf(f.fuel, 300.0)
				if not f.lit and G.sky.rain < 0.35:
					f.ignite()
	if G.rng.randf() < 0.25:
		_hearths(v)
	if G.rng.randf() < 0.05:
		_people(v)
		Ages.adopt(v)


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
func _ruins(v: Dictionary) -> void:
	var whole: Dictionary = v.get_or_add("whole", {})
	var lost: Dictionary = v.get_or_add("lost", {})
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if not v.done[i] in ["house", "rich"] or lost.has(str(i)):
			continue
		var at := G.vec(v.plots[i])
		if v.has("site") and G.flat((v.site as Vector3) - at).length() < 3.0 or i == v.done.size() - 1 and not (v.queue as Array).is_empty():
			continue  # его сейчас строят
		var ids := _walls(at)
		var was := int(whole.get(str(i), 0))
		if ids.size() >= was:
			whole[str(i)] = ids.size()
			continue
		if was < 5 or ids.size() > was * 0.45:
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
		return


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
	Trek.shelter(b, {"nail": true, "folk": 1})
	for x: float in [-0.75, 0.75]:
		var o := b * Vector3(x, 0.09, 0)
		o.y = G.world.top(o.x, o.z) + 0.07
		var id := G.build.add("bedroll", Transform3D(b.basis, o), Items.get_def("bedroll").part.size, {"folk": 1}, true)
		beds.append(G.xf_arr(Berth.lie(G.build.parts[id])))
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
	G.build.lifting = true
	for id in G.build.structure.near(at, 9.5):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and (p.item == "hammock" or r.kind == "hut" and p.item in ["bedroll", "stick", "bough_fir"] and G.flat(p.xf.origin - at).length() < 2.6):
			G.build.remove(id)
	G.build.lifting = false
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
		(v.crew as Crew).queue_free()
	v.erase("crew")
	v.flaw = false
	v.stage = "" if (v.queue as Array).is_empty() else "build"
	v.plan = (v.queue as Array).duplicate()


func homes(v: Dictionary) -> int:
	var n := 0
	for k: String in v.done:
		n += 1 if k in ["house", "rich", "hall"] else 0
	return n


## Семьи: есть место в домах - рождаются дети, вырастают и берутся за дело.
func _kin(v: Dictionary, dt: float) -> void:
	Larder.live(v, dt, _live.has(v.id))
	var kids: Array = v.get_or_add("kids", [])
	for i in range(kids.size() - 1, -1, -1):
		if Ages.now() - float(kids[i]) > GROWN:
			kids.remove_at(i)
			v.pop = int(v.pop) + 1
			_forget(v)
			if _live.has(v.id):
				G.say(Lang.t("%s: ещё один ребёнок вырос") % v.name)
	if int(v.pop) + kids.size() < mini(homes(v) * 3, 26) and int(v.pop) > 1 and not Larder.hungry(v):
		# Чем больше пустых домов, тем охотнее заводят детей, а в совсем просторную деревню перебираются и чужие семьи.
		var free := mini(homes(v) * 3, 26) - int(v.pop) - kids.size()
		v.cradle = float(v.get("cradle", 0.0)) + dt * (0.6 + 0.12 * int(v.pop)) * (1.0 + 0.35 * free)
		if free >= 4:
			v.moved = float(v.get("moved", 0.0)) + dt * 0.5
			if float(v.moved) > 1.0:
				v.moved = 0.0
				v.pop = int(v.pop) + 2
				if _live.has(v.id):
					G.say(Lang.t("%s: в пустой дом въехала семья") % v.name, "ok")
					_people(v)
		if float(v.cradle) > 0.9:
			v.cradle = 0.0
			kids.append(Ages.now())
			if _live.has(v.id):
				G.say(Lang.t("%s: родился ребёнок") % v.name, "ok")
				_people(v)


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
	if v.has("fix"):
		_moved_in(v)
	if v.get("new", false) and homes(v) > 0:
		v.erase("new")
		_housed(v)
	deeds.enlist(v)
	if v.done[-1] in ["house", "rich"]:
		v.pop = maxi(int(v.pop), mini(homes(v) * 3, int(v.pop) + 1))
		if _live.has(v.id):
			_people(v)
	if _live.has(v.id):
		G.snd.at("nail", v.fire, -6.0)


const CAMP := "camp"  # под этим именем в v.lost лежит стоянка новосёлов
const GIFT := 10.0  # столько брёвен нужно подарить на дом вне очереди


func _next_kind(v: Dictionary) -> String:
	if _lost(v) >= 0:
		return "rebuild"
	if v.get("extra", false) and (v.done as Array).size() > 1:
		v.extra = false
		v.gift = float(v.gift) - GIFT
		v.bonus = int(v.get("bonus", 0)) + 1
		return "house"
	var n := {}
	for k: String in v.done:
		n[k] = int(n.get(k, 0)) + 1
	var plan: Array[String] = ["fire", "house", "house", "field", "well", "house", "pen", "craft", "house", "smith", "rich", "pier", "house", "field", "rich", "tower", "rich", "house", "rich", "rich", "rich", "rich"]
	var ship := _fleet_next(v)
	if ship != "":
		return ship
	# Суда и причал вне очереди: на порядок домов они не влияют.
	var i := 0
	for q: String in v.done:
		i += 0 if FLEET.has(q) else 1
	i = maxi(0, i - int(v.get("bonus", 0)))  # подаренные дома очередь не сдвигают
	if i >= plan.size():
		return _town(v, i - plan.size())
	var k := plan[i]
	if k == "pier" and (n.has("pier") or not _shore(v)):
		k = "house"
	if k == "rich" and v.style == "tent":
		k = "house"
	return k


## Флот растёт следом за игроком: он спустил судно - у соседей появляются лодки, поднял парус - парусники,
## построил судно на киле - такие же. Раньше него не умеет никто.
const FLEET: Dictionary = {"boat": "ship", "dinghy": "hull1", "sailboat": "sail", "sloop": "hull1", "cutter": "hull2", "ketch": "hull2", "brig": "hull3"}


## Игрок спустил судно: деревни теперь знают, какие бывают. Лодка, малое, среднее и большое судно - четыре ступени.
func saw_ship(v: Vehicle) -> void:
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
		if Ages.heard(v, FLEET[k]) and not done.has(k):
			return k
	return "boat" if done.count("boat") < 2 and done.size() > 13 else ""


## Большая деревня становится городом: рынок, ратуша, пристройки, ограда, дома получше на месте старых. Но не раньше, чем сам
## игрок освоит хотя бы три ремесла.
const TOWN: Array[String] = ["market", "annex", "rebuild", "rich", "annex", "hall", "rebuild", "wall", "rich", "annex", "tower", "rebuild", "rich", "annex", "smith", "rich", "rebuild", "annex", "rich"]


func _town(v: Dictionary, i: int) -> String:
	if v.get("wild", false) and (v.knows as Dictionary).size() < 4:
		return ""
	if Ages.crafts(v) < 3 or int(v.pop) < 9 or i >= TOWN.size():
		return ""
	if not v.get("town", false):
		v.town = true
		if v.seen:
			G.say(Lang.t("%s разрослась: теперь это город") % v.name, "ok")
	var k := TOWN[i]
	if k in ["annex", "rebuild"] and (v.style in ["tent", "stilt"] or _old_house(v, k) < 0):
		k = "house" if v.style in ["tent", "stilt"] else "rich"
	return k


## Какой дом перестраивать или расширять: самый старый из ещё не тронутых.
func _old_house(v: Dictionary, k: String) -> int:
	var did: Dictionary = v.get_or_add(k, {})
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if did.has(str(i)) or v.get("rebuild", {}).has(str(i)):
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
	for id in G.build.structure.near(at + Vector3(0, 1.4, 0), 5.2):
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or q.folk == 0 or G.flat(q.xf.origin).distance_to(G.flat(at)) > 4.3:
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
		# Старый сруб разбирают сверху вниз, потом кладут новый.
		var wall := "brick" if v.knows.has("brick") else str(STYLE[v.style].wall)
		list = Blueprint.house(wall, "tiles" if v.knows.has("tiles") or wall == "brick" else STYLE[v.style].roof, 5.6, 4.6, 2.64 if wall == "brick" else 3.0, 1)
		ids.sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.y > (G.build.parts[b] as Build.Piece).xf.origin.y)
		if _live.has(v.id):
			v.tear = ids
		else:
			for id in ids:
				if G.build.parts.has(id):
					G.build.remove(id)
		(v.get_or_add("fit", {}) as Dictionary)[str(i)] = 1
	for q: Array in list:
		q[1] = t * (q[1] as Transform3D)
	v.queue = list


## Разбирают по нескольку деталей в секунду, пыль и стук.
func _tear(v: Dictionary) -> void:
	var ids: Array = v.tear
	G.build.lifting = true
	for i in 3:
		while not ids.is_empty():
			var id: int = ids.pop_front()
			if G.build.parts.has(id):
				var p: Build.Piece = G.build.parts[id]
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
	for p: Array in v.plots:
		var at := G.vec(p)
		var d := G.flat(at).distance_to(G.flat(v.fire))
		if d < 5.0 or d > 40.0:
			continue
		var n := int(d / 1.3)
		for i in range(2, n - 2):
			var q: Vector3 = (v.fire as Vector3).lerp(at, float(i) / n)
			q.y = G.world.top(q.x, q.z)
			if G.world.material(q - Vector3(0, 0.1, 0)) == 1:
				G.terrain.paint(q, 0.9, 21)


func _shore(v: Dictionary) -> bool:
	if not v.has("shore"):
		v.shore = null
		for r: float in [26.0, 36.0, 48.0, 62.0]:
			for i in 20:
				var a := i * TAU / 20.0
				var p: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * r
				if G.world.water_level(p.x, p.z) > -900.0 and v.shore == null:
					var q: Vector3 = v.p + Vector3(cos(a), 0, sin(a)) * (r + 7.0)
					if G.world.water_level(q.x, q.z) > -900.0 and G.world.height(q.x, q.z) < G.world.water_level(q.x, q.z) - 1.0:
						v.shore = [p.x, p.z, a]
	return v.shore != null


func _start_next(v: Dictionary) -> void:
	var k := _next_kind(v)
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
	if k == "pier" or FLEET.has(k):
		_water_work(v, k)
		return
	var again := _lost(v) if k == "rebuild" else -1
	if again >= 0:
		v.fix = again
		k = v.done[again]
		i = again
	elif k in ["annex", "rebuild"]:
		_renew(v, k)
		return
	if k == "wall":
		v.plots.append(G.arr(v.fire))
		v.queue = _palisade(v)
		v.site = v.fire
		_roads(v)
		return
	var half := 4.4 if k == "hall" else 3.4 if k in ["house", "rich", "market"] else 2.4
	# Место: по кольцам вокруг огня, где ровнее.
	var best := Vector3.INF
	var bs := 1e9
	if again >= 0:
		best = G.vec(v.plots[again])
	for ring: float in [] if again >= 0 else ([10.5, 17.5, 25.0, 32.0] if k != "hall" else [25.0, 32.0, 38.0]) + ([38.0] if v.get("town", false) else []):
		for q in 9:
			var a: float = v.a0 + (q + (0.5 if ring > 15.0 and ring < 20.0 else 0.0)) * TAU / 9.0
			var p := Vector3(v.p.x + cos(a) * ring, 0, v.p.z + sin(a) * ring)
			var busy := false
			for o: Array in v.plots:
				if G.flat(G.vec(o)).distance_to(G.flat(p)) < (7.6 if ring > 12.0 else 6.9):
					busy = true
			if busy or G.world.water_level(p.x, p.z) > -900.0:
				continue
			var s := _slope(p, half)
			if s.y - s.x > 2.4:
				continue
			var score := (s.y - s.x) * 5.0 + ring * 0.5
			if score < bs:
				bs = score
				best = Vector3(p.x, s.y, p.z)
		if best != Vector3.INF:
			break
	if best == Vector3.INF:
		v.plots.append(G.arr(v.fire))  # место занято: номера участков и построек должны совпадать
		return
	v.plots.append(G.arr(best))
	var yaw := atan2(best.x - v.p.x, best.z - v.p.z)  # фасадом к огню
	var s := _slope(best, half)
	var st: Dictionary = STYLE[v.style]
	var list := []
	var plinth := true
	match k:
		"house":
			if v.style == "tent":
				list = Blueprint.tent()
				plinth = false
			elif v.style == "stilt":
				list = Blueprint.stilt(4.4, 3.8)
				plinth = false
			else:
				list = Blueprint.house(st.wall, st.roof, 4.6 if i % 2 else 5.2, 4.2, 2.4, 0)
		"rich":
			var wall := "brick" if v.knows.has("brick") or v.style == "stone" or i > 11 and Ages.heard(v, "brick", Ages.LAG) else str(st.wall)
			list = Blueprint.house(wall, "tiles" if wall == "brick" else st.roof, 6.2, 5.0, 2.64 if wall == "brick" else 2.72, 1)
		"hall":
			list = Blueprint.house("brick" if v.knows.has("brick") else st.wall, "tiles", 8.0, 6.2, 3.3 if v.knows.has("brick") else 3.32, 1)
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
		"field":
			_field(v, best)
			return
	var y := s.y + (0.06 if plinth else 0.0)
	if not plinth and k != "tower":
		y = (s.x + s.y) * 0.5
	if k == "tower":
		y = s.x + 0.4
	var t := Transform3D(Basis(Vector3.UP, yaw), Vector3(best.x, y, best.z))
	if plinth:
		var h := s.y - s.x + 0.7
		var w := 8.8 if k == "hall" else 6.9 if k == "rich" else 5.9
		list.push_front(Blueprint._p("block", Vector3(0, -h * 0.5, 0), Vector3(w, h, w - 1.1)))
		list.append(Blueprint._p("block", Vector3(-0.05, -h * 0.5 - 0.14, -w * 0.5 + 0.2), Vector3(1.4, h, 0.9)))
	for q: Array in list:
		q[1] = t * (q[1] as Transform3D)
	if k == "well":
		G.terrain.dig(Vector3(best.x, y - 0.4, best.z), 0.75, 0.9)
		for d in 5:
			G.terrain.dig(Vector3(best.x, y - 1.0 - d * 0.8, best.z), 0.75, 0.9)
	v.queue = list
	v.site = t.origin
	if k in ["house", "rich"] and not v.style in ["tent", "stilt"]:
		_stove(t, 6.2 if k == "rich" else 4.6 if i % 2 else 5.2, 5.0 if k == "rich" else 4.2)
	if k == "pen":
		for n in 2 + i % 2:
			G.fauna._pets.append({"k": st.pet, "p": G.arr(t.origin + Vector3(n - 0.8, 0.6, 0.4)), "hp": 40.0, "tame": true, "trust": 9.0, "grown": 1.0, "sad": false, "milk": -9, "wool": -9})


func _stove(t: Transform3D, w: float, d: float) -> void:
	var f := G.fires.make(t * Blueprint.stove_at(w, d), "stove", t.basis.get_euler().y)
	f.folk = true
	f.fuel = 300.0
	f.rebuild()


## Дома, построенные до 1.3.0, стояли почти пустыми, а колодцы - без ворота. Обживаем, когда игрок подходит.
func _furnish(v: Dictionary) -> void:
	var fit: Dictionary = v.get_or_add("fit", {})
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		var k: String = v.done[i]
		if fit.has(str(i)) or not k in ["house", "rich", "well"]:
			continue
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
		for q: Array in Blueprint.interior(w, d, 1 if k == "rich" else 0):
			_put(v, [q[0], t * (q[1] as Transform3D), q[2], q[3]])
		_stove(t, w, d)


## Печи топят утром и вечером: в холод - весь день. Свечи зажигают в сумерках.
func _hearths(v: Dictionary) -> void:
	var h := G.sky.hour()
	var want := h > 5.5 and h < 8.5 or h > 17.0 and h < 22.5 or G.sky.temperature(v.p) < 4.0
	for f in G.fires.list:
		if f.folk and G.flat(f.global_position).distance_to(G.flat(v.p)) < 60.0:
			if want and not f.lit:
				f.fuel = maxf(f.fuel, 260.0)
				f.ignite()
			elif want:
				f.fuel = maxf(f.fuel, 120.0)
			elif f.lit and f.fuel > 20.0:
				f.fuel = 20.0
	var dark := h > 17.5 or h < 6.5
	for i in mini((v.done as Array).size(), (v.plots as Array).size()):
		if v.done[i] in ["house", "rich"]:
			for id in G.build.structure.near(G.vec(v.plots[i]) + Vector3(0, 1.2, 0), 3.4):
				var q: Build.Piece = G.build.parts.get(id)
				if q and q.folk > 0 and q.fix == "lamp":
					q.data.on = dark and (h > 17.0 and h < 23.0 or h < 6.5 and h > 5.0)
					q.data.left = 1.0


func _slope(p: Vector3, r: float) -> Vector2:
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
	for x in 4:
		G.terrain.paint(Vector3(p.x - 2.4 + x * 1.6, G.world.top(p.x - 2.4 + x * 1.6, p.z), p.z), 1.4, 18)
		for z in 6:
			var q := Vector3(p.x - 2.4 + x * 1.6, 0, p.z - 2.4 + z * 0.8)
			q.y = G.world.top(q.x, q.z)
			if G.flora.sow(cr[(x / 2) % cr.size()], q):
				var key := Flora.crop_key(q)
				G.flora.crops[key].g = G.rng.randf_range(0.3, 1.0)
				G.flora.crops[key].w = 1.0
	G.build.add("scarecrow", Transform3D(Basis.IDENTITY, Vector3(p.x, G.world.top(p.x, p.z - 3.2) + 0.9, p.z - 3.2)), Vector3(0.5, 1.8, 0.4), {"folk": 1}, true)


func _water_work(v: Dictionary, k: String) -> void:
	var s: Array = v.shore
	var a: float = s[2]
	var p := Vector3(s[0], 0, s[1])
	p.y = G.world.water_level(p.x, p.z)
	var yaw := atan2(-cos(a), -sin(a))
	if k == "pier":
		var list := Blueprint.pier(9)
		var t := Transform3D(Basis(Vector3.UP, yaw), p - Vector3(cos(a), 0, sin(a)) * 2.0)
		for q: Array in list:
			q[1] = t * (q[1] as Transform3D)
		v.queue = list
		v.site = p - Vector3(cos(a), 0, sin(a)) * 3.0
	else:
		_lay_keel(v, k)
	v.plots.append(G.arr(v.get("site", p)))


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
	var hull := Shipwright.PLANS.has(k)
	var many: int = (v.done as Array).count("boat")
	var size: Vector2 = Vector2(float(Shipwright.PLANS[k].l), Yard.rib_half(float(Shipwright.PLANS[k].k)) * 1.3) if hull else {"boat": [Vector2(4.6, 1.6), Vector2(3.8, 1.4), Vector2(5.4, 1.8)][many % 3], "sailboat": Vector2(5.6, 1.9)}[k]
	var at := func(p: Vector3) -> Vector3: return Vector3(p.x, G.world.height(p.x, p.z), p.z)
	var list := []
	if not v.get("rails", false):
		v.rails = true
		for x: float in [-0.42, 0.42]:
			for i in range(-1, 5):
				var a: Vector3 = at.call(o + side * x + d * (i * 3.6 - 1.9))
				var b: Vector3 = at.call(o + side * x + d * (i * 3.6 + 1.9))
				var ax := (b - a).normalized()
				var z := ax.cross(Vector3.UP).normalized()
				list.append(["log_clean", Transform3D(Basis(ax, z.cross(ax), z), (a + b) * 0.5 + Vector3(0, 0.08, 0)), Vector3(3.9, 0.26, 0.26), {"nail": true}])
	var top := -100.0
	if size.x > 8.0:
		o -= d * (size.x * 0.5 - 4.0)  # большому корпусу место выше по берегу
	for i in range(-7, 8):
		top = maxf(top, (at.call(o + d * i * size.x / 15.0) as Vector3).y)
	var base := Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(o.x, top + 0.42, o.z))
	for x: float in [-0.42 * size.y, 0.42 * size.y]:
		for zz: float in [-0.31 * size.x, 0.30 * size.x]:
			var p := base * Vector3(x, 0, zz)
			var h := p.y - 0.03 - G.world.height(p.x, p.z) + 0.2
			list.append(["log", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(p.x, p.y - 0.03 - h * 0.5, p.z)), Vector3(h, 0.24, 0.24), {"prop": 1}])
	if hull:
		var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, Shaped.KEEL.x * 0.5 - 0.03, 0))
		for p: Build.Piece in Shipwright.parts(kind):
			var data: Dictionary = p.data.duplicate(true)
			data.nail = true
			data.hull = 1
			list.append([p.item, base * turn * p.xf, p.size, data])
	for e: Array in Blueprint.vessel(k, size.x, size.y) if not hull else []:
		e[1] = base * (e[1] as Transform3D)
		e[3].nail = true
		e[3].hull = 1
		list.append(e)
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
	for id in props:
		if seen:
			G.build.knock(id)
		else:
			G.build.remove(id)
	var ship := Vehicle.from_pieces(hull, null)
	if ship == null:
		return
	ship.folk = str(v.id)
	var n: int = 0
	for q: String in v.done:
		n += 1 if FLEET.has(q) else 0
	var s: Array = v.shore
	var out := Vector3(cos(float(s[2])), 0, sin(float(s[2])))
	# По обе стороны причала, каждое следующее дальше от берега.
	var spot := Vector3(s[0], 0, s[1]) + out * (6.0 + ((n - 1) / 2) * 7.0) + Vector3(-out.z, 0, out.x) * (3.2 + big * 0.22 if n % 2 == 0 else -3.2 - big * 0.22) + out * big * 0.6
	spot.y = G.world.water_level(s[0], s[1]) + 0.25
	var d := Vector3(v.yard[2], 0, v.yard[3])
	if seen:
		ship.berth = spot
		if big > 0.0:
			ship.go_water(true)
		else:
			ship.slide((d + Vector3(0, -0.12, 0)).normalized())
		G.snd.any("creak", 3, ship.global_position, 4.0)
		G.snd.at("crack", ship.global_position, 1.0)
		if G.player.global_position.distance_to(c) < 70.0:
			G.say(Lang.t("%s: %s на воду!") % [v.name, {"boat": Lang.t("спускают лодку"), "sailboat": Lang.t("спускают парусник"), "dinghy": Lang.t("спускают шлюпку"), "sloop": Lang.t("спускают шлюп"), "cutter": Lang.t("спускают тендер"), "ketch": Lang.t("спускают кеч"), "brig": Lang.t("спускают бриг")}.get(v.done[-1], Lang.t("спускают судно"))], "ok")
	else:
		ship.global_position = spot
		ship.moored = true
		ship.reset_physics_interpolation()


func spawn_boat(t: Transform3D, L: float, w: float, sail: bool) -> void:
	var parts := []
	for q: Array in Blueprint.boat(L, w, sail):
		q[3].nail = true
		parts.append([q[0], G.xf_arr(q[1]), G.arr(q[2]), q[3], 120.0])
	Vehicle.restore({"xf": G.xf_arr(t), "water": 0.0, "moored": true, "sunk": false, "folk": str(at(t.origin, 200.0).get("id", "")), "parts": parts})


func _finish(v: Dictionary) -> void:
	for q: Array in v.queue:
		_put(v, q)
	var any := not (v.queue as Array).is_empty()
	v.queue = []
	if any and FLEET.has(v.done[-1]):
		launch(v, false)


func _put(v: Dictionary, q: Array) -> void:
	var data: Dictionary = q[3]
	data.folk = 1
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
		if h < 6.0 or h > 19.5 or G.sky.rain > 0.5:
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


func _people(v: Dictionary) -> void:
	var have := 0
	var small := 0
	for q in people:
		if is_instance_valid(q) and q.village == v and not q.guest:
			if q.kid:
				small += 1
			else:
				have += 1
	var homes_at := []
	for i in v.done.size():
		if v.done[i] in ["house", "rich"] and i < v.plots.size():
			homes_at.append(G.vec((v.get("lost", {}) as Dictionary).get(str(i), {}).get("at", v.plots[i])))
	var folks: Array = v.get("folks", [])
	if homes_at.is_empty() and (v.get("lost", {}) as Dictionary).has(CAMP):
		homes_at.append(G.vec(v.lost[CAMP].at))
	var roles: Array[String] = ["trader", "farmer", "builder", "hunter", "farmer", "smith", "fisher", "weaver", "builder"]
	var cap: int = [5, 8, 14][clampi(G.opt.get("quality", 1), 0, 2)]
	for i in range(have, mini(int(v.pop), cap)):
		var q := Person.new()
		if i < folks.size() and villages.has(folks[i].village):
			# Знакомое лицо: тот же человек, что ходил с игроком.
			q.setup(villages[folks[i].village], int(folks[i].index))
			q.village = v
			q.index = i
			q.pname = folks[i].name
		else:
			q.setup(v, i)
		q.role = roles[i % roles.size()] if v.done.size() > 7 or not v.has("folks") else ["builder", "hunter", "farmer", "builder", "fisher"][i % 5]
		q.home = homes_at[i % homes_at.size()] if not homes_at.is_empty() else v.fire + Vector3(2, 0, 0)
		q.home += Vector3(0, 0.4, 0)
		q.job = _job(v, q.role, i)
		add_child(q)
		var a := float(q.seed_v % 628) / 100.0
		var w: Vector3 = v.fire + Vector3(cos(a), 0, sin(a)) * (3.5 + i % 3)
		w.y = G.world.top(w.x, w.z) + 0.3
		q.global_position = w
		q.reset_physics_interpolation()
		people.append(q)
	var kids: Array = v.get("kids", [])
	for i in range(small, mini(kids.size(), 4)):
		var q := Person.new()
		q.setup(v, 100 + int(float(kids[i]) * 10.0) % 1000)
		q.make_kid(clampf((G.sky.time - float(kids[i])) / GROWN, 0.0, 1.0))
		q.home = (homes_at[i % homes_at.size()] if not homes_at.is_empty() else v.fire) + Vector3(0, 0.4, 0)
		q.job = v.fire
		add_child(q)
		var w: Vector3 = v.fire + Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * 3.0
		w.y = G.world.top(w.x, w.z) + 0.3
		q.global_position = w
		q.reset_physics_interpolation()
		people.append(q)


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
	if v.knows.has("lamp"):
		s["lantern"] = 1
	if v.knows.has("glass"):
		s["window"] = 2
	s.erase("seeds")
	for c: String in st.crop:
		var sid := "seed_" + c
		if Items.has(sid):
			s[sid] = 4
		elif Items.has(c):
			s[c] = 4
	v.stock = s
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
func feed(v: Dictionary, id: String, n: int, paid := false) -> void:
	if Items.get_def(id).has("food"):
		var k := float(Items.get_def(id).food.fill) / 45.0 * n
		Larder.add(v, k)
		if not paid:
			thanks(v, 1.2 * k)


## Помощь поднимает доброе имя здесь, и только здесь: по крохам, пока не наберётся на целое очко.
func thanks(v: Dictionary, k: float) -> void:
	v.thank = float(v.get("thank", 0.0)) + k
	var n := floori(float(v.thank))
	if n > 0:
		v.thank = float(v.thank) - n
		v.rep = mini(100, int(v.rep) + n)


func do_quest(v: Dictionary) -> bool:
	var q := quest_of(v)
	if not G.player.bag.take(q.id, q.n):
		return false
	G.player.bag.gain({"id": "coin", "n": q.pay})
	v.rep = int(v.rep) + 12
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
	if id in ["lantern", "lantern_wall", "lantern_post"]:
		return "lamp"
	return ""


func teach(v: Dictionary, k: String) -> void:
	if k != "ship":
		Ages.learn(k, v.p)
	v.knows[k] = true
	v.rep = int(v.rep) + 15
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
	var out := {"_era": era, "_war": war.save(), "_trek": trek.save(), "_exodus": exodus.save(), "_deeds": deeds.save(), "_gossip": gossip.save(), "_squad": squad.save(), "_crew": crew.save(), "_fleet": fleet.save()}
	for k: String in villages:
		var v: Dictionary = villages[k]
		if not v.born:
			continue
		while v.has("tear"):
			_tear(v)
		var left: Array = (v.crew as Crew).rest() if v.get("crew") else v.queue
		var q := v.duplicate()
		q.erase("crew")
		q.erase("plan")
		q.flaw = false
		q.stage = "" if left.is_empty() else "build"
		if v.has("site"):
			q.site = G.arr(v.site)
		q.p = G.arr(v.p)
		q.fire = G.arr(v.fire)
		q.queue = left.map(func(e: Array) -> Array: return [e[0], G.xf_arr(e[1]), G.arr(e[2]), e[3]])
		out[k] = q
	return out


func restore(d: Dictionary) -> void:
	era = d.get("_era", {})
	d.erase("_era")
	war.restore(d.get("_war", {}))
	trek.restore(d.get("_trek", []))
	exodus.restore(d.get("_exodus", {}))
	deeds.restore(d.get("_deeds", {}))
	d.erase("_exodus")
	d.erase("_deeds")
	gossip.restore(d.get("_gossip", []))
	d.erase("_gossip")
	squad.restore(d.get("_squad", {}))
	d.erase("_squad")
	crew.restore(d.get("_crew", {}))
	d.erase("_crew")
	fleet.restore(d.get("_fleet", {}))
	d.erase("_fleet")
	d.erase("_war")
	d.erase("_trek")
	for k: String in d:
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
