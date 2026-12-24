class_name Items
## Все предметы игры: имя, вес, модель, что с ними можно делать.
## Ключи: n имя, w вес кг, m модель, c раздел, st сколько в стопке, food еда, fuel топливо, heat что даёт жар,
## tool инструмент, part деталь постройки, fix обстановка, plant что сажает, wear одежда, light свет.

const METALS: Dictionary = {
	"stone": {"n": "Каменн", "power": 1.0, "hard": 0.55, "dur": 170, "dmg": 1.0},
	"copper": {"n": "Медн", "power": 1.35, "hard": 0.60, "dur": 260, "dmg": 1.25},
	"bronze": {"n": "Бронзов", "power": 1.65, "hard": 0.70, "dur": 420, "dmg": 1.5},
	"iron": {"n": "Железн", "power": 2.0, "hard": 0.80, "dur": 650, "dmg": 1.8},
	"steel": {"n": "Стальн", "power": 2.6, "hard": 0.95, "dur": 1200, "dmg": 2.3},
}
## Материал детали: плотность кг/м3, изгиб (груз в кг на пролёт в м делим на b*h2), сжатие кг/м2, связь кг, горит ли.
const STUFF: Dictionary = {
	"wood": {"rho": 520.0, "press": 3000.0, "bend": 260000.0, "crush": 260000.0, "joint": 130.0, "burn": true},
	"stone": {"rho": 1500.0, "press": 16000.0, "bend": 70000.0, "crush": 900000.0, "joint": 95.0, "burn": false},
	"brick": {"rho": 1300.0, "press": 12000.0, "bend": 50000.0, "crush": 700000.0, "joint": 110.0, "burn": false},
	"adobe": {"rho": 1200.0, "press": 8000.0, "bend": 24000.0, "crush": 260000.0, "joint": 70.0, "burn": false},
	"thatch": {"rho": 90.0, "press": 1200.0, "bend": 40000.0, "crush": 60000.0, "joint": 40.0, "burn": true},
	"metal": {"rho": 1800.0, "press": 12000.0, "bend": 900000.0, "crush": 900000.0, "joint": 260.0, "burn": false},
	"glass": {"rho": 700.0, "press": 1500.0, "bend": 20000.0, "crush": 30000.0, "joint": 60.0, "burn": false},
	"cloth": {"rho": 60.0, "press": 300.0, "bend": 100000.0, "crush": 9000.0, "joint": 40.0, "burn": true},
	"ice": {"rho": 900.0, "press": 3000.0, "bend": 15000.0, "crush": 120000.0, "joint": 60.0, "burn": false},
}

static var all: Dictionary = {}


static func has(id: String) -> bool:
	return all.has(id)


static func get_def(id: String) -> Dictionary:
	return all.get(id, {})


static func title(id: String) -> String:
	return all.get(id, {}).get("n", id)


static func weight(st: Dictionary) -> float:
	if st.is_empty():
		return 0.0
	var d: Dictionary = all[st.id]
	var w: float = st.get("kg", d.w)
	if d.has("part") and st.has("l"):
		w = w * float(st.l) / float(d.part.size.x)
	w *= float(st.get("k", 1))
	return w * float(st.n)


static func _add(id: String, n: String, w: float, c: String, x: Dictionary = {}) -> void:
	var d := {"id": id, "n": n, "w": w, "c": c, "m": id, "st": 20}
	d.merge(x, true)
	all[id] = d


static func _tool(kind: String, stem: String, ending: String, x: Dictionary) -> void:
	for m: String in METALS:
		if kind == "saw" and m == "stone":
			continue
		var q: Dictionary = METALS[m]
		var t := {"kind": kind, "power": q.power, "hard": q.hard, "dmg": float(x.dmg) * float(q.dmg), "metal": m}
		_add("%s_%s" % [kind, m], q.n + ending + " " + stem, float(x.w), "tool", {"st": 1, "dur": float(q.dur) * float(x.get("dur", 1.0)), "tool": t})


static func _food(id: String, n: String, w: float, fill: float, water: float, days: float, x: Dictionary = {}) -> void:
	var d := {"food": {"fill": fill, "water": water, "days": days}}
	d.merge(x, true)
	_add(id, n, w, "food", d)


static func _part(id: String, n: String, stuff: String, size: Vector3, mesh: String, x: Dictionary = {}) -> void:
	var q: Dictionary = STUFF[stuff]
	var p := {"stuff": stuff, "size": size, "mesh": mesh}
	p.merge(x.get("p", {}), true)
	var d := {"part": p, "m": x.get("m", id)}
	d.merge(x, true)
	d.erase("p")
	var fillk: float = p.get("fill", 1.0)
	_add(id, n, snappedf(size.x * size.y * size.z * float(q.rho) * fillk * float(p.get("carry", 0.45)), 0.1), "build", d)


static func _fix(id: String, n: String, w: float, size: Vector3, x: Dictionary = {}) -> void:
	var d := {"m": "f_" + id, "st": 5, "part": {"stuff": "wood", "size": size, "mesh": "f_" + id, "fix": x.get("fix", id), "real": true}}
	d.merge(x, true)
	d.erase("fix")
	if x.has("stuff"):
		d.part.stuff = x.stuff
	if x.has("mesh"):
		d.part.mesh = x.mesh
		d.m = x.mesh
	_add(id, n, w, "home", d)


static func setup() -> void:
	if not all.is_empty():
		return
	_raw()
	_tools()
	_foods()
	_gear()
	_builds()
	_homes()
	_machines()


static func _raw() -> void:
	_add("stick", "Палка", 0.5, "raw", {"fuel": 60, "part": {"stuff": "wood", "size": Vector3(1.6, 0.08, 0.08), "mesh": "p_stick"}, "tool": {"kind": "stick", "power": 0.5, "hard": 0.0, "dmg": 4.0}})
	_add("firewood", "Дрова", 2.0, "raw", {"fuel": 240, "heat": [{"at": 380, "t": 60, "to": "charcoal", "closed": true}]})
	_add("bark", "Кора", 0.2, "raw", {"m": "leather", "fuel": 40})
	_add("fiber", "Волокно", 0.1, "raw", {"st": 50, "fuel": 10, "tinder": true})
	_add("rope", "Верёвка", 0.3, "raw", {"part": {"stuff": "cloth", "size": Vector3(1.0, 0.04, 0.04), "mesh": "p_peeled1", "ship": true}})
	for q: Array in [["white", "Ромашка"], ["yellow", "Лютик"], ["violet", "Фиалка"], ["pink", "Гвоздика"]]:
		_add("flower_" + str(q[0]), q[1], 0.05, "raw", {"m": "flower%d" % ["white", "yellow", "violet", "pink"].find(q[0]), "st": 50})
	_add("brush", "Кисть", 0.2, "tool", {"st": 5, "tool": {"kind": "brush", "power": 0.1, "hard": 0.0, "dmg": 1.0}})
	_add("rag", "Тряпка", 0.2, "raw", {"m": "cloth"})
	_add("thread", "Нить", 0.05, "raw", {"st": 50})
	_add("cloth", "Ткань", 0.4, "raw")
	_add("wool", "Шерсть", 0.4, "raw", {"tinder": true, "fuel": 15})
	_add("cotton", "Хлопок", 0.2, "raw", {"m": "wool", "tinder": true, "fuel": 10, "plant": "cotton"})
	_add("flax", "Лён", 0.2, "raw", {"m": "fiber", "plant": "flax"})
	_add("hide", "Шкура", 2.0, "raw")
	_add("leather", "Кожа", 1.2, "raw")
	_add("feather", "Перо", 0.02, "raw", {"st": 50})
	_add("bone", "Кость", 0.4, "raw")
	_add("fat", "Жир", 0.4, "raw", {"fuel": 90, "food": {"fill": 14.0, "water": -2.0, "days": 6.0}})
	_add("wax", "Воск", 0.3, "raw", {"fuel": 60})
	_add("resin", "Смола", 0.3, "raw", {"fuel": 120})
	_add("stone", "Камень", 6.0, "raw", {"part": {"stuff": "stone", "size": Vector3(0.42, 0.26, 0.32), "mesh": "p_stone", "vary": 3}, "tool": {"kind": "rock", "power": 0.4, "hard": 0.2, "dmg": 6.0}})
	_add("lograft", "Связка брёвен", 60.0, "raw", {"st": 1, "m": "p_log1", "part": {"stuff": "wood", "size": Vector3(4.0, 0.32, 0.32), "mesh": "p_log1"}})
	_add("carcass", "Туша", 20.0, "raw", {"st": 1, "m": "meat", "heat": [{"at": 150, "t": 80, "to": "roast"}]})
	_add("roast", "Жареная туша", 14.0, "raw", {"st": 1, "m": "meat_cooked"})
	_add("boulder", "Валун", 26.0, "raw", {"st": 1, "heavy": true})
	_add("pebble", "Галька", 0.3, "raw", {"st": 50})
	_add("flint", "Кремень", 0.4, "raw", {"spark": 0.5})
	_add("pyrite", "Пирит", 0.4, "raw", {"spark": 0.5})
	_add("clay", "Глина", 2.0, "raw", {"pour": 4})
	_add("dirt", "Земля", 4.0, "raw", {"pour": 2})
	_add("sand", "Песок", 4.0, "raw", {"pour": 3, "heat": [{"at": 950, "t": 70, "to": "glass"}]})
	_add("gravel", "Гравий", 4.0, "raw", {"pour": 5})
	_add("mud", "Ил", 3.0, "raw", {"pour": 19})
	_add("snow", "Снег", 1.0, "raw", {"pour": 7, "heat": [{"at": 60, "t": 8, "to": "water_bowl", "need": "bowl"}]})
	_add("ice", "Лёд", 3.0, "raw")
	_add("limestone", "Известняк", 6.0, "raw", {"m": "stone", "heat": [{"at": 700, "t": 60, "to": "lime"}], "part": {"stuff": "stone", "size": Vector3(0.5, 0.3, 0.3), "mesh": "p_block"}})
	_add("lime", "Известь", 1.5, "raw")
	_add("coal", "Уголь", 1.5, "raw", {"m": "ore_coal", "fuel": 420, "hot": 1250})
	_add("charcoal", "Древесный уголь", 0.6, "raw", {"fuel": 260, "hot": 1180})
	_add("ash", "Зола", 0.3, "raw", {"st": 50})
	for q: Array in [["copper", "Медная руда", 850, 55], ["tin", "Оловянная руда", 500, 45], ["iron", "Железная руда", 1050, 90], ["gold", "Золотая руда", 880, 60]]:
		_add("ore_" + str(q[0]), q[1], 4.0, "raw", {"heat": [{"at": q[2], "t": q[3], "to": "ingot_" + str(q[0])}]})
	_add("sulfur", "Сера", 1.0, "raw", {"m": "ore_sulfur"})
	_add("saltpeter", "Селитра", 1.0, "raw", {"m": "ore_saltpeter"})
	_add("crystal", "Кристалл", 1.0, "raw", {"light": {"r": 5.0, "e": 0.8, "c": Color(0.7, 0.55, 1.0)}})
	_add("basalt", "Базальт", 7.0, "raw", {"m": "stone", "part": {"stuff": "stone", "size": Vector3(0.42, 0.26, 0.32), "mesh": "p_stone", "vary": 3}})
	for q: Array in [["copper", "Слиток меди"], ["tin", "Слиток олова"], ["bronze", "Слиток бронзы"], ["iron", "Железный слиток"], ["steel", "Стальной слиток"], ["gold", "Слиток золота"]]:
		_add("ingot_" + str(q[0]), q[1], 2.0, "raw")
	all.ingot_iron.heat = [{"at": 1150, "t": 120, "to": "ingot_steel", "closed": true}]
	_add("brick_raw", "Сырой кирпич", 3.5, "raw", {"heat": [{"at": 550, "t": 40, "to": "brick"}]})
	_add("pot_raw", "Сырой горшок", 1.5, "raw", {"heat": [{"at": 550, "t": 45, "to": "pot"}]})
	_add("bowl_raw", "Сырая миска", 0.6, "raw", {"m": "bowl", "heat": [{"at": 550, "t": 30, "to": "bowl"}]})
	_add("tile_raw", "Сырая черепица", 1.5, "raw", {"m": "tile", "heat": [{"at": 550, "t": 35, "to": "tile"}]})
	_add("mortar", "Раствор", 2.0, "raw")
	_add("glass", "Стекло", 1.0, "raw")
	_add("nails", "Гвозди", 0.05, "raw", {"st": 100})
	_add("wedge", "Клин", 0.2, "raw", {"st": 50, "fuel": 20})
	_add("wire", "Проволока", 0.3, "raw")
	_add("paper", "Бумага", 0.05, "raw", {"st": 50, "tinder": true, "fuel": 5})
	_add("gunpowder", "Порох", 0.2, "raw", {"st": 50})
	_add("bullet", "Пули", 0.05, "raw", {"st": 60})
	_add("coin", "Монеты", 0.01, "raw", {"st": 999})
	_add("salt", "Соль", 0.3, "raw", {"st": 50})
	_add("rot", "Гниль", 0.2, "raw", {"m": "mud", "st": 50})
	_add("seeds", "Семена", 0.05, "raw", {"st": 50})
	for q: Array in [["wheat", "Семена пшеницы"], ["cabbage", "Семена капусты"], ["rice", "Семена риса"], ["tea", "Семена чая"], ["melon", "Семена арбуза"]]:
		_add("seed_" + str(q[0]), q[1], 0.05, "raw", {"m": "seeds", "st": 50, "plant": q[0]})
	for q: Array in [["oak", "Жёлудь"], ["birch", "Семена берёзы"], ["fir", "Шишка"], ["apple", "Саженец яблони"], ["palm", "Росток пальмы"]]:
		_add("sap_" + str(q[0]), q[1], 0.05, "raw", {"m": "seeds", "st": 50, "tree": q[0]})


static func _tools() -> void:
	_tool("axe", "топор", "ый", {"w": 1.6, "dmg": 16.0})
	_tool("pick", "кирка", "ая", {"w": 2.4, "dmg": 13.0})
	_tool("shovel", "лопата", "ая", {"w": 1.8, "dmg": 10.0})
	_tool("hoe", "мотыга", "ая", {"w": 1.5, "dmg": 8.0})
	_tool("hammer", "молоток", "ый", {"w": 1.4, "dmg": 12.0})
	_tool("knife", "нож", "ый", {"w": 0.4, "dmg": 11.0})
	_tool("saw", "пила", "ая", {"w": 1.0, "dmg": 6.0})
	_tool("spear", "копьё", "ое", {"w": 1.6, "dmg": 22.0})
	_tool("sickle", "серп", "", {"w": 0.6, "dmg": 9.0})
	for m: String in METALS:
		all["sickle_" + m].n = METALS[m].n + "ый серп"


static func _foods() -> void:
	_food("berries", "Ягоды", 0.1, 5.0, 4.0, 3.0)
	_food("apple", "Яблоко", 0.2, 9.0, 7.0, 8.0)
	_food("banana", "Банан", 0.2, 11.0, 5.0, 4.0)
	_food("coconut", "Кокос", 1.0, 14.0, 22.0, 20.0)
	_food("orange", "Апельсин", 0.2, 8.0, 10.0, 7.0)
	_food("mushroom", "Гриб", 0.1, 5.0, 2.0, 2.5, {"m": "mushroom_item", "heat": [{"at": 100, "t": 18, "to": "mushroom_fried", "over": 22, "bad": "ash"}]})
	_food("mushroom_fried", "Жареные грибы", 0.1, 13.0, 0.0, 3.0, {"m": "mushroom_item", "dark": 0.55})
	_food("carrot", "Морковь", 0.15, 8.0, 5.0, 10.0, {"plant": "carrot"})
	_food("potato", "Картофель", 0.2, 5.0, 1.0, 16.0, {"plant": "potato", "heat": [{"at": 100, "t": 30, "to": "potato_baked", "over": 35, "bad": "ash"}]})
	_food("potato_baked", "Печёная картошка", 0.2, 20.0, 0.0, 3.0, {"m": "potato", "dark": 0.62})
	_food("corn", "Кукуруза", 0.3, 7.0, 3.0, 9.0, {"plant": "corn", "heat": [{"at": 100, "t": 26, "to": "corn_fried", "over": 30, "bad": "ash"}]})
	_food("corn_fried", "Жареная кукуруза", 0.3, 18.0, 0.0, 3.0, {"m": "corn", "dark": 0.72})
	_food("cabbage", "Капуста", 0.8, 11.0, 7.0, 9.0, {"plant_from": "cabbage"})
	_food("pumpkin", "Тыква", 2.0, 14.0, 6.0, 25.0, {"plant": "pumpkin", "heat": [{"at": 100, "t": 45, "to": "pumpkin_baked", "over": 40, "bad": "ash"}]})
	_food("pumpkin_baked", "Печёная тыква", 1.6, 32.0, 3.0, 4.0, {"m": "pumpkin", "dark": 0.66})
	_food("melon", "Арбуз", 2.5, 12.0, 25.0, 9.0)
	_food("grain", "Зерно", 0.2, 2.0, -2.0, 60.0, {"st": 50, "plant": "wheat"})
	_food("rice", "Рис", 0.2, 1.0, -2.0, 60.0, {"m": "grain", "st": 50})
	_food("flour", "Мука", 0.3, 1.0, -4.0, 40.0, {"st": 50})
	_food("dough", "Тесто", 0.5, 3.0, 0.0, 1.5, {"heat": [{"at": 150, "t": 40, "to": "bread", "over": 30, "bad": "ash"}]})
	_food("bread", "Хлеб", 0.4, 28.0, -4.0, 5.0)
	_food("herb", "Лечебная трава", 0.05, 1.0, 1.0, 6.0, {"st": 50, "plant": "herb", "heal": 5.0})
	_food("tea", "Чайный лист", 0.05, 0.0, 0.0, 40.0, {"st": 50})
	_food("egg", "Яйцо", 0.1, 6.0, 2.0, 7.0, {"heat": [{"at": 100, "t": 14, "to": "egg_fried", "over": 16, "bad": "ash", "need": "pan"}]})
	_food("egg_fried", "Яичница", 0.1, 17.0, 0.0, 1.5, {"m": "egg"})
	_food("cheese", "Сыр", 0.5, 24.0, 0.0, 18.0)
	_food("honey", "Мёд", 0.4, 18.0, 0.0, 400.0, {"m": "wax", "heal": 3.0})
	_food("meat", "Сырое мясо", 0.8, 9.0, 0.0, 1.6, {"raw": true, "heat": [{"at": 120, "t": 36, "to": "meat_cooked", "over": 34, "bad": "meat_burnt"}], "smoke": "meat_smoked"})
	_food("meat_cooked", "Жареное мясо", 0.7, 38.0, -2.0, 3.5, {"heat": [{"at": 120, "t": 34, "to": "meat_burnt"}]})
	_food("meat_burnt", "Горелое мясо", 0.5, 6.0, -6.0, 9.0, {"heat": [{"at": 120, "t": 40, "to": "ash"}]})
	_food("meat_smoked", "Копчёное мясо", 0.5, 30.0, -8.0, 40.0, {"m": "meat_cooked"})
	_food("poultry", "Сырая птица", 0.6, 7.0, 0.0, 1.6, {"raw": true, "heat": [{"at": 120, "t": 32, "to": "poultry_cooked", "over": 30, "bad": "meat_burnt"}]})
	_food("poultry_cooked", "Жареная птица", 0.6, 30.0, -1.0, 3.0, {"m": "poultry", "dark": 0.62, "heat": [{"at": 120, "t": 30, "to": "meat_burnt"}]})
	for q: Array in [["perch", "Окунь", 0.4, 6.0], ["salmon", "Лосось", 1.6, 11.0], ["cod", "Треска", 1.4, 10.0], ["tropic", "Рыба-бабочка", 0.3, 5.0]]:
		_food("fish_" + str(q[0]), q[1], q[2], q[3], 1.0, 1.2, {"raw": true, "heat": [{"at": 110, "t": 24, "to": "fish_cooked", "over": 24, "bad": "ash"}], "smoke": "fish_smoked"})
	_food("fish_cooked", "Жареная рыба", 0.5, 27.0, 0.0, 2.5, {"m": "fish_cod", "dark": 0.62, "heat": [{"at": 110, "t": 24, "to": "ash"}]})
	_food("fish_smoked", "Копчёная рыба", 0.4, 23.0, -6.0, 35.0, {"m": "fish_cod", "dark": 0.72})
	_food("fish_salted", "Солёная рыба", 0.5, 20.0, -14.0, 70.0, {"m": "fish_perch"})
	_food("meat_salted", "Солонина", 0.7, 24.0, -14.0, 70.0, {"m": "meat"})
	# Блюда из котелка едят из миски, миска возвращается.
	var b := {"back": "bowl", "st": 5}
	_food("water_bowl", "Миска воды", 0.5, 0.0, 26.0, 30.0, b)
	_food("soup", "Похлёбка", 0.7, 42.0, 22.0, 2.0, b.merged({"heal": 6.0, "warm": 12.0}))
	_food("fish_soup", "Уха", 0.7, 44.0, 24.0, 2.0, b.merged({"m": "soup", "heal": 7.0, "warm": 12.0}))
	_food("stew", "Рагу с мясом", 0.8, 62.0, 12.0, 2.5, b.merged({"heal": 9.0, "warm": 14.0}))
	_food("porridge", "Каша", 0.6, 40.0, 10.0, 2.0, b.merged({"heal": 3.0, "warm": 10.0}))
	_food("tea_cup", "Чай", 0.4, 2.0, 30.0, 2.0, b.merged({"heal": 4.0, "warm": 18.0, "energy": 25.0}))
	_food("jam", "Варенье", 0.5, 26.0, 2.0, 200.0, b.merged({"heal": 2.0}))
	_food("milk", "Молоко", 0.5, 14.0, 20.0, 1.2, b)
	_food("mush_soup", "Грибной суп", 0.7, 38.0, 22.0, 2.0, b.merged({"m": "soup", "heal": 5.0, "warm": 12.0}))
	_food("pie", "Пирог с ягодами", 0.6, 46.0, 2.0, 5.0, {"heal": 3.0})
	_food("pie_raw", "Сырой пирог", 0.6, 6.0, 2.0, 1.5, {"m": "pie", "heat": [{"at": 150, "t": 45, "to": "pie", "over": 30, "bad": "ash"}]})
	_food("meat_pie", "Пирог с мясом", 0.8, 64.0, 0.0, 4.0, {"m": "pie", "heal": 4.0})
	_food("meat_pie_raw", "Сырой пирог с мясом", 0.8, 6.0, 0.0, 1.5, {"m": "pie", "heat": [{"at": 150, "t": 50, "to": "meat_pie", "over": 30, "bad": "ash"}]})


static func _gear() -> void:
	_add("brand", "Горящая палка", 0.5, "gear", {"st": 1, "hidden": true, "light": {"r": 9.0, "e": 1.5, "c": Color(1.0, 0.70, 0.38), "flame": true}, "burn": 110.0, "tool": {"kind": "torch", "power": 0.2, "hard": 0.0, "dmg": 6.0}})
	_add("torch", "Факел", 0.6, "gear", {"st": 5, "light": {"r": 14.0, "e": 2.1, "c": Color(1.0, 0.74, 0.44), "flame": true}, "burn": 420.0, "tool": {"kind": "torch", "power": 0.3, "hard": 0.0, "dmg": 7.0}})
	_add("lantern", "Фонарь", 1.0, "gear", {"st": 3, "light": {"r": 13.0, "e": 2.6, "c": Color(1.0, 0.80, 0.50)}, "burn": 3000.0})
	_add("candle", "Свеча", 0.1, "gear", {"light": {"r": 5.0, "e": 0.75, "c": Color(1.0, 0.80, 0.52)}, "burn": 900.0, "part": {"stuff": "cloth", "size": Vector3(0.08, 0.13, 0.08), "mesh": "candle", "fix": "lamp", "real": true}})
	_add("lamp", "Масляная лампа", 0.6, "gear", {"st": 5, "light": {"r": 7.0, "e": 1.6, "c": Color(1.0, 0.76, 0.42)}, "burn": 1800.0, "part": {"stuff": "brick", "size": Vector3(0.18, 0.08, 0.16), "mesh": "lamp", "fix": "lamp", "real": true}})
	_add("bow", "Лук", 0.9, "gear", {"st": 1, "dur": 180.0, "tool": {"kind": "bow", "power": 1.0, "hard": 0.0, "dmg": 34.0}})
	_add("arrow", "Стрелы", 0.05, "gear", {"st": 50})
	_add("musket", "Ружьё", 4.0, "gear", {"st": 1, "dur": 300.0, "tool": {"kind": "gun", "power": 1.0, "hard": 0.0, "dmg": 110.0}})
	_add("rod", "Удочка", 0.7, "gear", {"st": 1, "dur": 90.0, "tool": {"kind": "rod", "power": 1.0, "hard": 0.0, "dmg": 2.0}})
	_add("hook", "Крючок", 0.02, "gear")
	_add("paddle", "Весло", 1.6, "gear", {"st": 1, "tool": {"kind": "paddle", "power": 1.0, "hard": 0.0, "dmg": 9.0}})
	_add("bellows", "Меха", 1.6, "gear", {"st": 1, "tool": {"kind": "bellows", "power": 1.0, "hard": 0.0, "dmg": 2.0}})
	_add("bucket", "Ведро", 1.2, "gear", {"st": 3, "tool": {"kind": "bucket", "power": 1.0, "hard": 0.0, "dmg": 4.0}})
	_add("bucket_water", "Ведро воды", 8.0, "gear", {"st": 1, "tool": {"kind": "water", "power": 1.0, "hard": 0.0, "dmg": 4.0}})
	_add("bucket_milk", "Ведро молока", 7.0, "gear", {"st": 1})
	_add("waterskin", "Бурдюк", 0.4, "gear", {"st": 1, "drink": 4})
	_add("bowl", "Миска", 0.4, "gear", {"st": 10})
	_add("pot", "Горшок", 1.4, "gear", {"st": 3, "cookware": "pot"})
	_add("cauldron", "Котелок", 2.4, "gear", {"st": 1, "cookware": "pot"})
	_add("pan", "Сковорода", 1.6, "gear", {"st": 1, "cookware": "pan", "tool": {"kind": "rock", "power": 0.3, "hard": 0.0, "dmg": 13.0}})
	_add("flask", "Склянка", 0.2, "gear", {"st": 10, "m": "medicine"})
	_add("medicine", "Лекарство", 0.3, "gear", {"st": 10, "heal": 55.0, "cure": true})
	_add("bandage", "Бинт", 0.1, "gear", {"heal": 28.0})
	_add("map", "Карта", 0.1, "gear", {"st": 1})
	_add("book", "Книга", 0.5, "gear", {"st": 1})
	_add("compass", "Компас", 0.2, "gear", {"st": 1})
	_add("spyglass", "Подзорная труба", 0.7, "gear", {"st": 1})
	_add("saddle", "Седло", 4.0, "gear", {"st": 1})
	all.fish_soup.m = "soup"
	all.mush_soup.m = "soup"
	all.bucket_water.m = "bucket_water"
	all.bucket_milk.m = "bucket_milk"
	for q: Array in [["hat", "Соломенная шляпа", "head", 0.0, 6.0, 0.2], ["hat_fur", "Меховая шапка", "head", 7.0, -2.0, 0.6], ["shirt", "Рубаха", "body", 3.0, 0.0, 0.5], ["coat_leather", "Кожаная куртка", "body", 8.0, -1.0, 2.6], ["coat_fur", "Шуба", "body", 17.0, -6.0, 4.5], ["boots", "Сапоги", "feet", 5.0, 0.0, 1.2]]:
		_add(q[0], q[1], q[5], "wear", {"st": 1, "wear": {"slot": q[2], "warm": q[3], "cool": q[4], "armor": 0.12 if str(q[0]).begins_with("coat") else 0.04}})


static func _builds() -> void:
	_part("log", "Бревно", "wood", Vector3(4.0, 0.32, 0.32), "p_log", {"m": "p_log", "st": 3, "fuel": 900, "p": {"far": "p_log1", "carry": 0.085, "round": true}})
	_part("log_birch", "Берёзовое бревно", "wood", Vector3(4.0, 0.28, 0.28), "p_birch", {"m": "p_birch", "st": 3, "fuel": 800, "p": {"far": "p_log1", "carry": 0.10, "round": true}})
	_part("log_clean", "Ошкуренное бревно", "wood", Vector3(4.0, 0.30, 0.30), "p_peeled", {"m": "p_peeled", "st": 3, "fuel": 900, "p": {"far": "p_peeled1", "carry": 0.09, "round": true}})
	_part("beam", "Брус", "wood", Vector3(4.0, 0.2, 0.2), "p_beam", {"m": "p_beam", "st": 5, "fuel": 500, "p": {"carry": 0.12}})
	_part("plank", "Доска", "wood", Vector3(2.0, 0.05, 0.25), "p_plank", {"m": "p_plank", "st": 20, "fuel": 120, "p": {"carry": 0.12}})
	_part("plank_dark", "Морёная доска", "wood", Vector3(2.0, 0.05, 0.25), "p_plank_dark", {"m": "p_plank_dark", "st": 20, "fuel": 120, "p": {"carry": 0.12}})
	_part("bamboo", "Бамбук", "wood", Vector3(3.0, 0.09, 0.09), "p_bamboo", {"m": "p_bamboo", "st": 20, "fuel": 80, "p": {"carry": 0.12, "round": true}})
	_part("block", "Тёсаный камень", "stone", Vector3(0.5, 0.3, 0.3), "p_block", {"m": "p_block", "st": 10, "p": {"carry": 0.11}})
	_part("brick", "Кирпич", "brick", Vector3(0.4, 0.2, 0.2), "p_brick", {"m": "brick", "st": 40, "p": {"carry": 0.08, "alt": "p_brick2"}})
	_part("adobe", "Саман", "adobe", Vector3(0.4, 0.2, 0.2), "p_adobe", {"m": "adobe", "st": 40, "p": {"carry": 0.08}})
	_part("ice_block", "Ледяной блок", "ice", Vector3(0.5, 0.3, 0.3), "p_ice", {"m": "p_ice", "st": 20, "p": {"carry": 0.06}})
	_part("thatch", "Солома", "thatch", Vector3(1.0, 0.14, 1.0), "p_thatch", {"m": "thatch", "st": 20, "fuel": 30, "tinder": true, "p": {"roof": true, "carry": 0.12}})
	_part("shingle", "Дранка", "thatch", Vector3(1.0, 0.10, 1.0), "p_shingle", {"m": "p_shingle", "st": 20, "fuel": 90, "p": {"roof": true, "carry": 0.2}})
	_part("tiles", "Черепица", "brick", Vector3(1.0, 0.12, 1.0), "p_tiles", {"m": "tile", "st": 20, "p": {"roof": true, "carry": 0.03, "fill": 0.5}})
	_part("sheet", "Железный лист", "metal", Vector3(1.0, 0.04, 1.0), "p_metal", {"m": "p_metal", "st": 20, "p": {"carry": 0.06, "roof": true}})
	_part("sailcloth", "Парусина", "cloth", Vector3(1.0, 0.03, 1.0), "p_cloth", {"m": "cloth", "st": 20, "p": {"carry": 0.5}})
	_part("yard", "Рея", "wood", Vector3(3.6, 0.13, 0.13), "p_peeled", {"m": "p_peeled", "st": 3, "fuel": 300, "p": {"far": "p_peeled1", "carry": 0.2, "round": true, "fix": "yard"}})
	_part("boom", "Гик", "wood", Vector3(3.2, 0.12, 0.12), "p_peeled", {"m": "p_peeled", "st": 3, "fuel": 280, "p": {"far": "p_peeled1", "carry": 0.2, "round": true, "fix": "boom"}})
	_part("keel", "Киль", "wood", Vector3(4.0, 0.30, 0.24), "p_beam", {"m": "p_beam", "st": 1, "shape": true, "p": {"carry": 0.06}})
	_part("rib", "Шпангоут", "wood", Vector3(1.0, 0.2, 0.2), "p_beam", {"m": "p_beam", "st": 1, "shape": true, "p": {"carry": 0.22}})
	_part("mast", "Мачта", "wood", Vector3(4.0, 0.24, 0.24), "p_peeled", {"m": "p_peeled", "st": 1, "p": {"far": "p_peeled1", "carry": 0.07, "round": true}})
	_add("sandbag", "Мешок с песком", 12.0, "build", {"m": "sandbag", "st": 5, "part": {"stuff": "cloth", "size": Vector3(0.75, 0.34, 0.4), "mesh": "sandbag", "ship": true}})
	_add("ropeladder", "Верёвочный трап", 3.0, "build", {"m": "rope", "st": 3, "part": {"stuff": "cloth", "size": Vector3(0.12, 2.0, 0.5), "mesh": "p_peeled1", "ship": true}})
	_add("rudder", "Руль", 16.0, "build", {"m": "f_rudder", "st": 1, "part": {"stuff": "wood", "size": Vector3(0.6, 1.8, 0.1), "mesh": "f_rudder", "ship": true}})
	_part("trestle", "Козелки", "wood", Vector3(1.0, 1.1, 0.14), "p_trestle", {"m": "p_trestle", "st": 1, "fuel": 90, "p": {"carry": 0.25, "fill": 0.2}})
	_part("bough", "Ветка с листвой", "thatch", Camp.BOUGH, "p_bough", {"m": "p_bough", "st": 20, "fuel": 25, "p": {"roof": true, "carry": 0.08}})
	_part("bough_fir", "Лапник", "thatch", Camp.BOUGH, "p_bough_fir", {"m": "p_bough_fir", "st": 20, "fuel": 30, "tinder": true, "p": {"roof": true, "carry": 0.08}})
	_part("line", "Канат", "cloth", Vector3(4.0, 0.04, 0.04), "p_peeled1", {"m": "rope", "hidden": true, "p": {"fix": "line"}})
	_part("pulley", "Блок", "wood", Vector3(0.16, 0.30, 0.20), "p_beam", {"st": 10, "p": {"fix": "pulley", "real": true}})
	_add("hook", "Гак", 1.2, "build", {"st": 5})
	_add("slipway", "Секция стапеля", 34.0, "build", {"st": 1, "part": {"stuff": "wood", "size": Fittings.SLIP, "mesh": "p_beam"}})
	_add("nest", "Воронье гнездо", 18.0, "build", {"st": 1, "part": {"stuff": "wood", "size": Vector3(2.1, 1.0, 2.1), "mesh": "p_beam"}})
	for q: Array in [["dragon", "Носовая фигура: дракон"], ["horse", "Носовая фигура: конь"], ["eagle", "Носовая фигура: орёл"]]:
		_add("figure_" + str(q[0]), q[1], 12.0, "build", {"st": 1, "part": {"stuff": "wood", "size": Vector3(0.9, 1.2, 0.4), "mesh": "p_beam", "ship": true}})
	_add("pallet", "Палета", 16.0, "build", {"st": 2})
	_add("bale", "Тюк", 2.0, "build", {"st": 3})
	_add("oars", "Пара вёсел", 5.0, "build", {"st": 2, "part": {"stuff": "wood", "size": Vector3(0.3, 0.12, 2.0), "mesh": "p_plank", "ship": true}})
	_add("shell", "Ракушка", 0.1, "raw", {"st": 40})
	_add("beads", "Ожерелье из ракушек", 0.2, "raw", {"m": "shell", "st": 10})
	_add("crate", "Ящик", 7.0, "build", {"st": 2})
	_add("trunk", "Дорожный сундук", 8.0, "build", {"st": 2, "m": "f_chest"})
	_add("keg", "Бочонок", 7.0, "build", {"st": 2, "m": "f_barrel"})
	for g: Array in Paint.GROUPS:
		for q: Array in g[2]:
			_add("paint_" + str(q[0]), "Краска: %s" % q[1], 0.5, "raw", {"m": "pot", "st": 20, "liq": Color(str(q[0])), "liq_w": 0.62, "liq_h": 0.90})
	for q: Array in [["galley_stone", "Камбуз из камня", 34.0, "stone"], ["galley_clay", "Камбуз из глины", 28.0, "stone"], ["galley_iron", "Железный камбуз", 30.0, "metal"]]:
		_add(q[0], q[1], q[2], "home", {"st": 1, "part": {"stuff": q[3], "size": Galley.SIZE, "mesh": "p_plank", "ship": true}})
	for id: String in Machine.KINDS:
		if id == "anchor":
			continue  # железный якорь - прежний предмет
		_add(id, Machine.KINDS[id].name, {"mech_winch": 18.0, "davit": 22.0, "anchor_stone": 26.0, "anchor_wood": 24.0}.get(id, 36.0), "build", {"st": 1, "part": {"stuff": "wood", "size": Machine.KINDS[id].size, "mesh": "p_beam", "ship": id == "davit" or id.begins_with("anchor")}})
	_add("hatchnet", "Сетка на люк", 24.0, "build", {"st": 1, "part": {"stuff": "cloth", "size": Vector3(1.4, 0.16, 1.2), "mesh": "p_beam", "ship": true}})
	_part("lashed", "Груз", "wood", Vector3(1, 1, 1), "p_beam", {"hidden": true, "p": {"fix": "lashed", "real": true}})
	_add("tile", "Обожжённая черепица", 1.2, "raw", {"st": 40})
	_add("window", "Окно", 3.0, "build", {"m": "glass", "st": 10, "fit": "window"})
	_add("shutter", "Ставни", 4.0, "build", {"m": "p_plank", "st": 10, "fit": "shutter"})
	_add("door", "Дверь", 8.0, "build", {"m": "p_plank", "st": 5, "fit": "door"})


static func _homes() -> void:
	_fix("workbench", "Верстак", 14.0, Vector3(1.4, 0.86, 0.7), {"fuel": 200})
	_fix("chest", "Сундук", 8.0, Vector3(0.92, 0.66, 0.54), {"fuel": 150})
	_fix("barrel", "Бочка", 8.0, Vector3(0.66, 0.9, 0.66), {"fuel": 150})
	_fix("shelf", "Полка", 6.0, Vector3(1.2, 0.8, 0.28), {"fix": "barrel", "mesh": "f_shelf", "fuel": 100})
	_fix("rug", "Половик", 2.0, Vector3(1.62, 0.03, 1.0), {"stuff": "cloth"})
	_fix("wellhead", "Колодезный ворот", 10.0, Vector3(2.2, 0.26, 0.26), {"fuel": 100})
	_fix("bed", "Кровать", 16.0, Vector3(0.98, 0.52, 2.0), {"fuel": 200})
	_fix("bedroll", "Лежанка", 3.0, Vector3(0.8, 0.14, 1.8), {"fix": "bed", "mesh": "f_bedroll", "stuff": "cloth"})
	_fix("hammock", "Гамак", 2.5, Vector3(0.62, 0.34, 2.0), {"fix": "sling", "mesh": "f_bedroll", "stuff": "cloth"})
	_fix("table", "Стол", 9.0, Vector3(1.3, 0.76, 0.8), {"fuel": 150})
	_fix("chair", "Стул", 4.0, Vector3(0.44, 0.9, 0.46), {"fix": "sit", "mesh": "f_chair", "fuel": 80})
	_fix("bench", "Лавка", 6.0, Vector3(1.4, 0.46, 0.34), {"fix": "sit", "mesh": "f_bench", "fuel": 100})
	_fix("anvil", "Наковальня", 30.0, Vector3(0.6, 0.76, 0.42), {"stuff": "metal"})
	_fix("loom", "Ткацкий станок", 12.0, Vector3(1.2, 1.5, 0.6), {"fuel": 150})
	_fix("rack", "Сушильня", 6.0, Vector3(1.6, 1.5, 0.5), {"fuel": 100})
	_fix("quern", "Жернова", 20.0, Vector3(0.84, 0.6, 0.84), {"stuff": "stone"})
	_fix("trough", "Кормушка", 7.0, Vector3(1.32, 0.38, 0.46), {"fuel": 100})
	_fix("sign", "Табличка", 3.0, Vector3(0.8, 1.28, 0.12), {"fuel": 60})
	_fix("ladder", "Лестница", 4.0, Vector3(0.56, 1.0, 0.08), {"fuel": 60})
	_fix("scarecrow", "Пугало", 4.0, Vector3(0.5, 1.8, 0.4), {"stuff": "cloth"})
	_fix("beehive", "Улей", 5.0, Vector3(0.54, 0.6, 0.54), {"stuff": "thatch"})
	_fix("lantern_post", "Фонарный столб", 8.0, Vector3(0.14, 2.1, 0.14), {"fix": "lamp", "mesh": "f_lantern_post", "light": {"r": 13.0, "e": 2.6, "c": Color(1.0, 0.80, 0.50), "at": Vector3(0, 1.9, -0.36)}, "burn": 9000.0})
	_fix("lantern_wall", "Настенный фонарь", 2.0, Vector3(0.14, 0.4, 0.26), {"fix": "lamp", "mesh": "f_lantern_wall", "light": {"r": 11.0, "e": 2.2, "c": Color(1.0, 0.80, 0.50), "at": Vector3(0, -0.05, -0.16)}, "burn": 9000.0})
	_fix("pump", "Колонка", 14.0, Vector3(0.4, 1.0, 0.4), {"stuff": "metal"})
	_add("hearth", "Очаг", 6.0, "home", {"m": "f_hearth", "st": 5, "fire": "hearth"})
	_add("stove", "Печь", 24.0, "home", {"m": "f_stove", "st": 1, "fire": "stove"})
	for q: Array in [["oven_small", "Печурка", 22.0], ["oven_range", "Печь с плитой", 32.0], ["oven_smelt", "Плавильня", 40.0], ["oven_big", "Большая печь", 46.0]]:
		_add(q[0], q[1], q[2], "home", {"m": "f_" + str(q[0]), "st": 1, "fire": q[0]})
	_fix("well", "Колодец", 30.0, Vector3(2.0, 2.5, 2.0), {"fix": "wellhead", "stuff": "stone"})
	_add("spit", "Вертел", 1.0, "home", {"m": "f_spit", "st": 5, "onfire": "spit"})
	_add("tripod", "Тренога с котлом", 5.0, "home", {"m": "f_tripod", "st": 5, "onfire": "tripod"})


static func _machines() -> void:
	_add("gear", "Шестерня", 0.8, "machine")
	_add("pipe", "Труба", 1.2, "machine")
	_fix("helm", "Штурвал", 7.0, Vector3(0.5, 1.4, 0.3))
	_fix("sail", "Парус на мачте", 9.0, Vector3(0.18, 4.5, 0.18))
	_fix("anchor", "Железный якорь", 20.0, Vector3(0.5, 0.65, 0.12), {"stuff": "metal"})
	_fix("cannon", "Пушка", 60.0, Vector3(0.56, 0.6, 1.0), {"stuff": "metal"})
	_fix("wheel", "Колесо", 6.0, Vector3(0.94, 0.94, 0.14))
