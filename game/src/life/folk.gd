class_name Folk
extends Node3D
## Деревни: где стоят, что строят, что умеют и чем торгуют. Растут сами, а у игрока учатся быстрее.

const CELL := 380.0
const GROWN := 3.0  # за сколько дней ребёнок вырастает
const NAMES_M: Array[String] = ["Мирон", "Остап", "Лука", "Тихон", "Савва", "Богдан", "Аким", "Ждан", "Рустам", "Амар", "Тао", "Кито", "Юрий", "Гаврила", "Ларс", "Омар"]
const NAMES_F: Array[String] = ["Агата", "Злата", "Марфа", "Устинья", "Лада", "Дарина", "Аиша", "Лейла", "Мэй", "Найя", "Ульяна", "Веста", "Ингрид", "Зоя", "Амина", "Тамара"]
const PLACES: Array[String] = ["Берёзовка", "Каменка", "Заречье", "Высокий Яр", "Липки", "Ольховка", "Тихая Заводь", "Семь Сосен", "Глинище", "Ветреная", "Медвежий Угол", "Соляной Брод", "Песчанка", "Рассвет", "Дальняя", "Подгорье", "Синий Мыс", "Кедровка", "Луговая", "Старая Пристань"]
const STYLE: Dictionary = {
	"wood": {"wall": "log", "roof": "thatch", "cloth": [Color("b04a3a"), Color("d8c9a4"), Color("5c7048"), Color("46627e"), Color("8a6a4a")], "skin": Color(1.0, 0.97, 0.94), "crop": ["wheat", "cabbage", "carrot"], "sell": ["plank", "log", "honey", "hide", "bread", "rope"], "buy": ["ingot_iron", "salt", "glass"], "pet": "sheep"},
	"stone": {"wall": "block", "roof": "tiles", "cloth": [Color("6c5a8a"), Color("c7b288"), Color("7a3f3a"), Color("4d5a66"), Color("9a8a5a")], "skin": Color(0.97, 0.90, 0.84), "crop": ["wheat", "potato", "flax"], "sell": ["block", "coal", "ore_iron", "cheese", "wool", "mortar"], "buy": ["plank", "meat_smoked", "cloth"], "pet": "goat"},
	"adobe": {"wall": "adobe", "roof": "flat", "cloth": [Color("e8dcc0"), Color("c9763a"), Color("4a7d86"), Color("b9402f"), Color("d9b44a")], "skin": Color(0.72, 0.55, 0.42), "crop": ["corn", "melon", "cotton"], "sell": ["adobe", "cotton", "melon", "salt", "sand", "pot"], "buy": ["plank", "bucket_water", "ingot_copper"], "pet": "camel"},
	"stilt": {"wall": "bamboo", "roof": "thatch", "cloth": [Color("d9653a"), Color("3f8a6a"), Color("e2c15a"), Color("8a3a5a"), Color("4a6a9a")], "skin": Color(0.80, 0.63, 0.48), "crop": ["rice", "tea", "corn"], "sell": ["bamboo", "rice", "tea", "banana", "fish_smoked", "medicine"], "buy": ["ingot_iron", "salt", "glass"], "pet": "chicken"},
	"tent": {"wall": "tent", "roof": "", "cloth": [Color("8a6a4c"), Color("c9b08a"), Color("6a5444"), Color("a4553a"), Color("d8d0c0")], "skin": Color(0.90, 0.76, 0.64), "crop": ["cabbage"], "sell": ["hide", "coat_fur", "meat_smoked", "bone", "fat", "hat_fur"], "buy": ["firewood", "grain", "tea"], "pet": "dog"},
}
const PRICE: Dictionary = {"log": 4, "plank": 1, "hide": 5, "leather": 9, "honey": 8, "bread": 5, "rope": 2, "salt": 4, "glass": 7, "block": 2, "coal": 3, "ore_iron": 6, "ore_copper": 4, "ore_tin": 5, "ore_gold": 22, "cheese": 9, "wool": 4, "mortar": 2, "cloth": 9, "adobe": 1, "brick": 1, "cotton": 3, "melon": 5, "sand": 1, "pot": 4, "bamboo": 1, "rice": 2, "tea": 4, "banana": 2, "medicine": 30, "coat_fur": 60, "hat_fur": 18, "bone": 2, "fat": 3, "firewood": 1, "grain": 1, "ingot_iron": 14, "ingot_copper": 9, "ingot_bronze": 13, "ingot_tin": 9, "ingot_steel": 34, "ingot_gold": 60, "crystal": 18, "map": 15, "book": 14, "lantern": 34, "musket": 190, "gunpowder": 5, "bullet": 1, "arrow": 1, "bow": 20, "compass": 40, "spyglass": 60, "saddle": 48, "nails": 1, "stick": 0, "stone": 0, "dirt": 0, "fiber": 0, "gravel": 0, "clay": 1, "feather": 1, "meat": 4, "meat_cooked": 6, "meat_smoked": 6, "fish_smoked": 6, "bucket_water": 3, "window": 20, "door": 9, "brick_raw": 0, "berries": 1, "coin": 1}
const KNOW: Dictionary = {"brick": "обжигать кирпич", "glass": "делать окна со стеклом", "iron": "плавить железо", "ship": "строить корабли", "engine": "собирать машины", "tiles": "крыть черепицей", "lamp": "делать фонари"}

var villages: Dictionary = {}  # "x,z" -> данные
var people: Array[Person] = []
var _none: Dictionary = {}
var _t := 2.0
var _bt := 0.0
var _live: Dictionary = {}
var era: Dictionary = {}  # что уже умеет сам игрок: деревни не обгоняют его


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
func site(c: Vector2i) -> Dictionary:
	var k := "%d,%d" % [c.x, c.y]
	if villages.has(k):
		return villages[k]
	if _none.has(k):
		return {}
	var r := RandomNumberGenerator.new()
	r.seed = hash([G.seed_value, c.x, c.y, 77])
	if r.randf() < 0.12:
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
		if hi - lo < bs:
			bs = hi - lo
			best = {"x": x, "z": z, "b": q.biome, "y": q.height}
	if best.is_empty() or bs > 7.0:
		_none[k] = true
		return {}
	var st: String = {2: "wood", 3: "wood", 4: "wood", 5: "tent", 6: "adobe", 7: "adobe", 8: "stilt", 9: "stone"}.get(int(best.b), "wood")
	if st == "wood" and r.randf() < 0.3 and best.b == 2:
		st = "stone"
	var v := {"id": k, "p": Vector3(best.x, best.y, best.z), "style": st, "name": PLACES[r.randi() % PLACES.size()], "pop": 3 + r.randi() % 2, "done": [], "plots": [], "knows": {}, "rep": 0, "born": false, "work": 0.0, "last": G.sky.time, "queue": [], "fire": Vector3(best.x, best.y, best.z), "seen": false, "stock": {}, "coins": 60 + r.randi() % 80, "quest": {}, "stock_day": -1, "a0": r.randf() * TAU}
	villages[k] = v
	return v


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
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.p.distance_to(p) < b.p.distance_to(p))
	return out


func _process(dt: float) -> void:
	if G.player == null or not G.player.active:
		return
	_t -= dt
	_bt -= dt
	if _bt < 0.0:
		_bt = 0.9
		_build_step()
	if _t > 0.0:
		return
	_t = 1.0
	var p := G.player.global_position
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var v := site(c + Vector2i(dx, dz))
			if v.is_empty():
				continue
			var d := G.flat(v.p).distance_to(G.flat(p))
			if d < 115.0 and not v.get("ready", false):
				_found_step(v)
			if d < 62.0 and not _live.has(v.id):
				_enter(v)
			elif d > 95.0 and _live.has(v.id):
				_leave(v)
			if d < 40.0 and not v.seen:
				v.seen = true
				G.say("%s: здесь живут люди" % v.name, "ok")
				G.snd.ui("learn")
				G.hud.tips.did("village")
	for k: String in _live:
		_grow(villages[k])


# --- застройка


## Деревня появляется по дому за раз, пока до неё далеко: так нет рывка.
func _found_step(v: Dictionary) -> void:
	v.born = true
	v.last = G.sky.time
	if v.done.size() >= 6 + mini(6, int(G.sky.time / 3.0)):
		v.ready = true
		return
	_start_next(v)
	_finish(v)


func _enter(v: Dictionary) -> void:
	while not v.get("ready", false):
		_found_step(v)
	_live[v.id] = true
	var cr := Crew.new()
	cr.setup(v)
	add_child(cr)
	v.crew = cr
	# Пока игрока не было, деревня жила своей жизнью.
	var gone: float = G.sky.time - float(v.last)
	if gone > 0.5:
		v.work += gone * 0.7
		for i in int(gone * 4.0):
			_kin(v, 0.25)
		while v.work > 1.6 and v.done.size() < 22:
			v.work -= 1.6
			if not (v.queue as Array).is_empty():
				_finish(v)
				built(v)
			_start_next(v)
			_finish(v)
			built(v)
	elif gone > 0.12 and not (v.queue as Array).is_empty():
		_finish(v)
		built(v)
	v.last = G.sky.time
	_people(v)
	for f in G.fires.list:
		if f.global_position.distance_to(v.fire) < 2.0 and not f.lit:
			f.fuel = 900.0
			f.ignite()


func _leave(v: Dictionary) -> void:
	_live.erase(v.id)
	_close(v)
	v.last = G.sky.time
	for i in range(people.size() - 1, -1, -1):
		if not is_instance_valid(people[i]) or people[i].village == v:
			if is_instance_valid(people[i]):
				people[i].queue_free()
			people.remove_at(i)


func _grow(v: Dictionary) -> void:
	var dt: float = G.sky.time - float(v.last)
	v.last = G.sky.time
	v.work += dt * 1.6  # рядом с игроком живее: есть у кого учиться и кому показать
	_kin(v, dt)
	if (v.queue as Array).is_empty() and v.get("stage", "") == "" and v.work > 1.2 and v.done.size() < 22:
		v.work = 0.0
		_start_next(v)
		if v.get("crew") and not (v.queue as Array).is_empty():
			(v.crew as Crew).begin(v.done[-1])
		if not (v.queue as Array).is_empty() and _live.has(v.id):
			G.say("%s: начали строить %s" % [v.name, {"house": "дом", "rich": "новый дом", "field": "огород", "well": "колодец", "pen": "загон", "smith": "кузницу", "craft": "мастерскую", "tower": "вышку", "pier": "пристань", "boat": "лодку"}.get(v.done[-1], "что-то")])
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
	if G.rng.randf() < 0.05:
		_people(v)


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
		n += 1 if k in ["house", "rich"] else 0
	return n


## Семьи: есть место в домах - рождаются дети, вырастают и берутся за дело.
func _kin(v: Dictionary, dt: float) -> void:
	var kids: Array = v.get_or_add("kids", [])
	for i in range(kids.size() - 1, -1, -1):
		if G.sky.time - float(kids[i]) > GROWN:
			kids.remove_at(i)
			v.pop = int(v.pop) + 1
			_forget(v)
			if _live.has(v.id):
				G.say("%s: ещё один ребёнок вырос" % v.name)
	if int(v.pop) + kids.size() < mini(homes(v) * 3, 26) and int(v.pop) > 1:
		v.cradle = float(v.get("cradle", 0.0)) + dt * (0.6 + 0.12 * int(v.pop))
		if float(v.cradle) > 0.9:
			v.cradle = 0.0
			kids.append(G.sky.time)
			if _live.has(v.id):
				G.say("%s: родился ребёнок" % v.name, "ok")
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
	if v.done[-1] in ["house", "rich"]:
		v.pop = mini(homes(v) * 3, int(v.pop) + 1)
		_people(v)
	G.snd.at("nail", v.fire, -6.0)


func _next_kind(v: Dictionary) -> String:
	var n := {}
	for k: String in v.done:
		n[k] = int(n.get(k, 0)) + 1
	var plan: Array[String] = ["fire", "house", "house", "field", "well", "house", "pen", "craft", "house", "smith", "rich", "pier", "house", "field", "rich", "tower", "rich", "house", "rich", "rich", "rich", "rich"]
	var i: int = v.done.size()
	if i >= plan.size():
		return ""
	var k := plan[i]
	if k == "pier" and not _shore(v):
		k = "house"
	if k == "rich" and v.style == "tent":
		k = "house"
	return k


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
	if k in ["pier", "boat"]:
		_water_work(v, k)
		return
	var half := 3.4 if k in ["house", "rich"] else 2.4
	# Место: по кольцам вокруг огня, где ровнее.
	var best := Vector3.INF
	var bs := 1e9
	for ring: float in [10.5, 17.5, 25.0, 32.0]:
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
			var wall := "brick" if v.knows.has("brick") or v.style == "stone" or i > 11 and era.has("brick") else str(st.wall)
			list = Blueprint.house(wall, "tiles" if wall == "brick" else st.roof, 6.2, 5.0, 2.64 if wall == "brick" else 2.72, 1)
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
		var w := 6.9 if k == "rich" else 5.9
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
	if k == "pen":
		for n in 2 + i % 2:
			G.fauna._pets.append({"k": st.pet, "p": G.arr(t.origin + Vector3(n - 0.8, 0.6, 0.4)), "hp": 40.0, "tame": true, "trust": 9.0, "grown": 1.0, "sad": false, "milk": -9, "wool": -9})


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
		var side := Vector3(-sin(a), 0, cos(a)) * 2.6
		spawn_boat(Transform3D(Basis(Vector3.UP, yaw), p + Vector3(cos(a), 0, sin(a)) * 5.5 + side + Vector3(0, 0.25, 0)), 4.6, 1.6, v.knows.has("ship") or v.done.size() > 14)


func spawn_boat(t: Transform3D, L: float, w: float, sail: bool) -> void:
	var parts := []
	for q: Array in Blueprint.boat(L, w, sail):
		q[3].nail = true
		parts.append([q[0], G.xf_arr(q[1]), G.arr(q[2]), q[3], 120.0])
	Vehicle.restore({"xf": G.xf_arr(t), "water": 0.0, "moored": true, "sunk": false, "parts": parts})


func _finish(v: Dictionary) -> void:
	for q: Array in v.queue:
		_put(v, q)
	v.queue = []


func _put(v: Dictionary, q: Array) -> void:
	var data: Dictionary = q[3]
	data.folk = 1
	if q[0] == "chest":
		data.items = _loot(v)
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
		if is_instance_valid(q) and q.village == v:
			if q.kid:
				small += 1
			else:
				have += 1
	var homes_at := []
	for i in v.done.size():
		if v.done[i] in ["house", "rich"] and i < v.plots.size():
			homes_at.append(G.vec(v.plots[i]))
	var roles: Array[String] = ["trader", "farmer", "builder", "hunter", "farmer", "smith", "fisher", "weaver", "builder"]
	var cap: int = [5, 8, 12][clampi(G.opt.get("quality", 1), 0, 2)]
	for i in range(have, mini(int(v.pop), cap)):
		var q := Person.new()
		q.setup(v, i)
		q.role = roles[i % roles.size()]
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
	if v.done.has("smith"):
		for id: String in ["axe_iron", "pick_iron", "knife_iron", "nails", "ingot_iron", "shovel_iron", "saw_iron"]:
			if G.rng.randf() < 0.6:
				s[id] = 12 if id == "nails" else 1 + G.rng.randi() % 2
	elif G.sky.day() > 0:
		for id: String in ["axe_copper", "pick_copper", "knife_copper", "ingot_copper"]:
			if G.rng.randf() < 0.45:
				s[id] = 1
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
		var id: String = pool[G.rng.randi() % pool.size()]
		var n: int = clampi(int(26.0 / maxf(1.0, float(maxi(1, price(id))))), 1, 14)
		v.quest = {"id": id, "n": n, "pay": maxi(8, int(price(id) * n * 1.7) + 4)}
	return v.quest


func do_quest(v: Dictionary) -> bool:
	var q := quest_of(v)
	if not G.player.bag.take(q.id, q.n):
		return false
	G.player.bag.gain({"id": "coin", "n": q.pay})
	v.rep = int(v.rep) + 12
	v.work += 0.9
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
	if id in ["frame_steam", "frame_fuel", "boiler", "gear"]:
		return "engine"
	if id in ["tiles", "tile"]:
		return "tiles"
	if id in ["lantern", "lantern_wall", "lantern_post"]:
		return "lamp"
	return ""


func teach(v: Dictionary, k: String) -> void:
	if not k in ["ship", "engine"]:
		era[k] = true
	v.knows[k] = true
	v.rep = int(v.rep) + 15
	v.work += 1.0
	G.snd.ui("learn")


## Игрок что-то построил рядом - жители подсмотрели.
func watched(kind: String, item: String, p: Vector3) -> void:
	var own: String = kind if kind in ["ship", "sail", "engine"] else lesson(item)
	if own != "":
		era[own] = true
	var v := at(p, 60.0)
	if v.is_empty():
		return
	var k := "ship" if kind == "ship" else lesson(item)
	if k != "" and not v.knows.has(k):
		teach(v, k)
		G.say("%s: жители подсмотрели, как %s" % [v.name, KNOW[k]], "ok")


func save() -> Dictionary:
	var out := {"_era": era}
	for k: String in villages:
		var v: Dictionary = villages[k]
		if not v.born:
			continue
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
	for k: String in d:
		var v: Dictionary = d[k]
		v.p = G.vec(v.p)
		v.fire = G.vec(v.fire)
		if v.has("site"):
			v.site = G.vec(v.site)
		v.queue = (v.get("queue", []) as Array).map(func(e: Array) -> Array: return [e[0], G.arr_xf(e[1]), G.vec(e[2]), e[3]])
		v.plan = (v.queue as Array).duplicate()
		villages[k] = v
