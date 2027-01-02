class_name Items
## Все предметы игры: имя, вес, модель, что с ними можно делать.
## Ключи: n имя, w вес кг, m модель, c раздел, st сколько в стопке, food еда, fuel топливо, heat что даёт жар,
## tool инструмент, part деталь постройки, fix обстановка, plant что сажает, wear одежда, light свет.

const METALS: Dictionary = {
	"stone": {"n": "Каменн", "power": 1.0, "hard": 0.55, "dur": 170, "dmg": 1.2},
	"copper": {"n": "Медн", "power": 1.35, "hard": 0.60, "dur": 260, "dmg": 1.35},
	"bronze": {"n": "Бронзов", "power": 1.65, "hard": 0.70, "dur": 420, "dmg": 1.55},
	"iron": {"n": "Железн", "power": 2.0, "hard": 0.80, "dur": 650, "dmg": 1.8},
	"steel": {"n": "Стальн", "power": 2.6, "hard": 0.95, "dur": 1200, "dmg": 2.2},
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

const DRAG := 24.0

static var all: Dictionary = {}
static var _into: Dictionary = all  # куда сейчас записывают предметы: в сам список или в новый рядом с ним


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
	if st.id in ["keel", "rib", "mast", "yard"]:
		w = minf(w, DRAG)  # крупное тащат волоком и катят, поэтому нести можно хоть киль в сто метров
	w *= float(st.get("n", 1))
	for q: Dictionary in st.get("load", []):
		w += weight(q)
	return w + float(st.get("water", 0.0))  # вода в открытой бочке, литры


static func _add(id: String, n: String, w: float, c: String, x: Dictionary = {}) -> void:
	var d := {"id": id, "n": n, "w": w, "c": c, "m": id, "st": 20}
	d.merge(x, true)
	_into[id] = d


static func _tool(kind: String, stem: String, ending: String, x: Dictionary) -> void:
	for m: String in METALS:
		if kind == "saw" and m == "stone":
			continue
		var q: Dictionary = METALS[m]
		var t := {"kind": kind, "power": q.power, "hard": q.hard, "dmg": float(x.dmg) * float(q.dmg), "metal": m}
		_add("%s_%s" % [kind, m], Lang.t(q.n + ending + " " + stem), float(x.w), "tool", {"st": 1, "dur": float(q.dur) * float(x.get("dur", 1.0)), "tool": t})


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


## Обстановка из старого мира, у которой с тех пор сменился размер, остаётся стоять на том же полу.
static func refit(id: String, xf: Transform3D, size: Vector3) -> Array:
	if id != "cannon" or size.y > 0.7:
		return [xf, size]
	var now: Vector3 = get_def(id).part.size
	return [xf.translated_local(Vector3(0, (now.y - size.y) * 0.5, 0)), now]


## Язык сменился: у тех же предметов новые названия.
static func rename() -> void:
	# Рабочие потоки читают список всё это время, поэтому новый собирается рядом и пустым список не бывает.
	var was := all
	_into = {}
	_fill()
	var now := _into
	_into = all
	for id: String in now:
		if was.has(id):
			was[id].n = now[id].n


static func setup() -> void:
	if all.is_empty():
		_into = all
		_fill()


static func _fill() -> void:
	_raw()
	_tools()
	_foods()
	_gear()
	_builds()
	_homes()
	_machines()


static func _raw() -> void:
	_add("stick", Lang.t("Палка"), 0.5, "raw", {"fuel": 60, "part": {"stuff": "wood", "size": Vector3(1.6, 0.08, 0.08), "mesh": "p_stick"}, "tool": {"kind": "stick", "power": 0.5, "hard": 0.0, "dmg": 4.0}})
	_add("firewood", Lang.t("Дрова"), 2.0, "raw", {"fuel": 240, "heat": [{"at": 380, "t": 60, "to": "charcoal", "closed": true}]})
	_add("bark", Lang.t("Кора"), 0.2, "raw", {"m": "bark", "fuel": 40})
	_add("fiber", Lang.t("Волокно"), 0.1, "raw", {"st": 50, "fuel": 10, "tinder": true})
	_add("rope", Lang.t("Верёвка"), 0.3, "raw", {"part": {"stuff": "cloth", "size": Vector3(1.0, 0.04, 0.04), "mesh": "p_peeled1", "ship": true}})
	for q: Array in [["white", Lang.t("Ромашка")], ["yellow", Lang.t("Лютик")], ["violet", Lang.t("Фиалка")], ["pink", Lang.t("Гвоздика")]]:
		_add("flower_" + str(q[0]), q[1], 0.05, "raw", {"m": "flower%d" % ["white", "yellow", "violet", "pink"].find(q[0]), "st": 50})
	_add("brush", Lang.t("Кисть"), 0.2, "tool", {"st": 5, "tool": {"kind": "brush", "power": 0.1, "hard": 0.0, "dmg": 1.0}})
	_add("rag", Lang.t("Тряпка"), 0.2, "raw", {"m": "rag"})
	_add("thread", Lang.t("Нить"), 0.05, "raw", {"st": 50})
	_add("cloth", Lang.t("Ткань"), 0.4, "raw")
	_add("wool", Lang.t("Шерсть"), 0.4, "raw", {"tinder": true, "fuel": 15})
	_add("cotton", Lang.t("Хлопок"), 0.2, "raw", {"m": "wool", "tinder": true, "fuel": 10, "plant": "cotton"})
	_add("flax", Lang.t("Лён"), 0.2, "raw", {"m": "fiber", "plant": "flax"})
	_add("hide", Lang.t("Шкура"), 2.0, "raw")
	_add("leather", Lang.t("Кожа"), 1.2, "raw")
	_add("feather", Lang.t("Перо"), 0.02, "raw", {"st": 50})
	_add("bone", Lang.t("Кость"), 0.4, "raw")
	_add("fat", Lang.t("Жир"), 0.4, "raw", {"fuel": 90, "food": {"fill": 14.0, "water": -2.0, "days": 6.0}})
	_add("wax", Lang.t("Воск"), 0.3, "raw", {"fuel": 60})
	_add("resin", Lang.t("Смола"), 0.3, "raw", {"fuel": 120})
	_add("stone", Lang.t("Камень"), 6.0, "raw", {"part": {"stuff": "stone", "size": Vector3(0.42, 0.26, 0.32), "mesh": "p_stone", "vary": 3}, "tool": {"kind": "rock", "power": 0.4, "hard": 0.2, "dmg": 6.0}})
	_add("lograft", Lang.t("Связка брёвен"), 60.0, "raw", {"st": 1, "m": "p_log", "part": {"stuff": "wood", "size": Vector3(4.0, 0.32, 0.32), "mesh": "p_log"}})
	_add("carcass", Lang.t("Туша"), 20.0, "raw", {"st": 1, "m": "meat", "heat": [{"at": 150, "t": 80, "to": "roast"}]})
	_add("roast", Lang.t("Жареная туша"), 14.0, "raw", {"st": 1, "m": "meat_cooked"})
	_add("boulder", Lang.t("Валун"), 26.0, "raw", {"st": 1, "heavy": true})
	_add("pebble", Lang.t("Галька"), 0.3, "raw", {"st": 50})
	_add("flint", Lang.t("Кремень"), 0.4, "raw", {"spark": 0.5})
	_add("pyrite", Lang.t("Пирит"), 0.4, "raw", {"spark": 0.5})
	_add("clay", Lang.t("Глина"), 2.0, "raw", {"pour": 4})
	_add("dirt", Lang.t("Земля"), 4.0, "raw", {"pour": 2})
	_add("sand", Lang.t("Песок"), 4.0, "raw", {"pour": 3, "heat": [{"at": 950, "t": 70, "to": "glass"}]})
	_add("gravel", Lang.t("Гравий"), 4.0, "raw", {"pour": 5})
	_add("mud", Lang.t("Ил"), 3.0, "raw", {"pour": 19})
	_add("snow", Lang.t("Снег"), 1.0, "raw", {"pour": 7, "heat": [{"at": 60, "t": 8, "to": "water_bowl", "need": "bowl"}]})
	_add("ice", Lang.t("Лёд"), 3.0, "raw")
	_add("limestone", Lang.t("Известняк"), 6.0, "raw", {"m": "limestone", "heat": [{"at": 700, "t": 60, "to": "lime"}], "part": {"stuff": "stone", "size": Vector3(0.5, 0.3, 0.3), "mesh": "p_block"}})
	_add("lime", Lang.t("Известь"), 1.5, "raw")
	_add("coal", Lang.t("Уголь"), 1.5, "raw", {"m": "ore_coal", "fuel": 420, "hot": 1250})
	_add("charcoal", Lang.t("Древесный уголь"), 0.6, "raw", {"fuel": 260, "hot": 1180})
	_add("ash", Lang.t("Зола"), 0.3, "raw", {"st": 50})
	for q: Array in [["copper", Lang.t("Медная руда"), 850, 55], ["tin", Lang.t("Оловянная руда"), 500, 45], ["iron", Lang.t("Железная руда"), 1050, 90], ["gold", Lang.t("Золотая руда"), 880, 60]]:
		_add("ore_" + str(q[0]), q[1], 4.0, "raw", {"heat": [{"at": q[2], "t": q[3], "to": "ingot_" + str(q[0])}]})
	_add("sulfur", Lang.t("Сера"), 1.0, "raw", {"m": "ore_sulfur"})
	_add("saltpeter", Lang.t("Селитра"), 1.0, "raw", {"m": "ore_saltpeter"})
	_add("crystal", Lang.t("Кристалл"), 1.0, "raw", {"light": {"r": 5.0, "e": 0.8, "c": Color(0.7, 0.55, 1.0)}})
	_add("basalt", Lang.t("Базальт"), 7.0, "raw", {"m": "basalt", "part": {"stuff": "stone", "size": Vector3(0.42, 0.26, 0.32), "mesh": "p_stone", "vary": 3}})
	for q: Array in [["copper", Lang.t("Слиток меди")], ["tin", Lang.t("Слиток олова")], ["bronze", Lang.t("Слиток бронзы")], ["iron", Lang.t("Железный слиток")], ["steel", Lang.t("Стальной слиток")], ["gold", Lang.t("Слиток золота")]]:
		_add("ingot_" + str(q[0]), q[1], 2.0, "raw")
	_into.ingot_iron.heat = [{"at": 1150, "t": 120, "to": "ingot_steel", "closed": true}]
	_add("brick_raw", Lang.t("Сырой кирпич"), 3.5, "raw", {"heat": [{"at": 550, "t": 40, "to": "brick"}]})
	_add("pot_raw", Lang.t("Сырой горшок"), 1.5, "raw", {"heat": [{"at": 550, "t": 45, "to": "pot"}]})
	_add("bowl_raw", Lang.t("Сырая миска"), 0.6, "raw", {"m": "bowl", "heat": [{"at": 550, "t": 30, "to": "bowl"}]})
	_add("tile_raw", Lang.t("Сырая черепица"), 1.5, "raw", {"m": "tile", "heat": [{"at": 550, "t": 35, "to": "tile"}]})
	_add("mortar", Lang.t("Раствор"), 2.0, "raw")
	_add("glass", Lang.t("Стекло"), 1.0, "raw")
	_add("nails", Lang.t("Гвозди"), 0.05, "raw", {"st": 100})
	_add("wedge", Lang.t("Клин"), 0.2, "raw", {"st": 50, "fuel": 20})
	_add("wire", Lang.t("Проволока"), 0.3, "raw")
	_add("paper", Lang.t("Бумага"), 0.05, "raw", {"st": 50, "tinder": true, "fuel": 5})
	_add("gunpowder", Lang.t("Порох"), 0.2, "raw", {"st": 50})
	_add("bullet", Lang.t("Пули"), 0.05, "raw", {"st": 60})
	_add("coin", Lang.t("Монеты"), 0.01, "raw", {"st": 999})
	_add("salt", Lang.t("Соль"), 0.3, "raw", {"st": 50})
	_add("rot", Lang.t("Гниль"), 0.2, "raw", {"m": "rot", "st": 50})
	_add("seeds", Lang.t("Семена"), 0.05, "raw", {"st": 50})
	for q: Array in [["wheat", Lang.t("Семена пшеницы")], ["cabbage", Lang.t("Семена капусты")], ["rice", Lang.t("Семена риса")], ["tea", Lang.t("Семена чая")], ["melon", Lang.t("Семена арбуза")]]:
		_add("seed_" + str(q[0]), q[1], 0.05, "raw", {"m": "seeds", "st": 50, "plant": q[0]})
	for q: Array in [["oak", Lang.t("Жёлудь")], ["birch", Lang.t("Семена берёзы")], ["fir", Lang.t("Шишка")], ["apple", Lang.t("Саженец яблони")], ["palm", Lang.t("Росток пальмы")]]:
		_add("sap_" + str(q[0]), q[1], 0.05, "raw", {"m": "seeds", "st": 50, "tree": q[0]})


static func _tools() -> void:
	_tool("axe", "топор", "ый", {"w": 1.6, "dmg": 16.0})
	_tool("pick", "кирка", "ая", {"w": 2.4, "dmg": 13.0})
	_tool("shovel", "лопата", "ая", {"w": 1.8, "dmg": 10.0})
	_tool("hoe", "мотыга", "ая", {"w": 1.5, "dmg": 8.0})
	_tool("hammer", "молоток", "ый", {"w": 1.4, "dmg": 12.0})
	_tool("knife", "нож", "ый", {"w": 0.4, "dmg": 9.0})
	_tool("saw", "пила", "ая", {"w": 1.0, "dmg": 6.0})
	_tool("spear", "копьё", "ое", {"w": 1.6, "dmg": 22.0})
	_tool("sickle", "серп", "", {"w": 0.6, "dmg": 9.0})
	for m: String in METALS:
		_into["sickle_" + m].n = Lang.t(METALS[m].n + "ый серп")


static func _foods() -> void:
	_food("berries", Lang.t("Ягоды"), 0.1, 5.0, 4.0, 3.0)
	_food("apple", Lang.t("Яблоко"), 0.2, 9.0, 7.0, 8.0)
	_food("banana", Lang.t("Банан"), 0.2, 11.0, 5.0, 4.0)
	_food("coconut", Lang.t("Кокос"), 1.0, 14.0, 22.0, 20.0)
	_food("orange", Lang.t("Апельсин"), 0.2, 8.0, 10.0, 7.0)
	_food("mushroom", Lang.t("Гриб"), 0.1, 5.0, 2.0, 2.5, {"m": "mushroom_item", "heat": [{"at": 100, "t": 18, "to": "mushroom_fried", "over": 22, "bad": "ash"}]})
	_food("mushroom_fried", Lang.t("Жареные грибы"), 0.1, 13.0, 0.0, 3.0, {"m": "mushroom_item", "dark": 0.55})
	_food("carrot", Lang.t("Морковь"), 0.15, 8.0, 5.0, 10.0, {"plant": "carrot"})
	_food("potato", Lang.t("Картофель"), 0.2, 5.0, 1.0, 16.0, {"plant": "potato", "heat": [{"at": 100, "t": 30, "to": "potato_baked", "over": 35, "bad": "ash"}]})
	_food("potato_baked", Lang.t("Печёная картошка"), 0.2, 20.0, 0.0, 3.0, {"m": "potato", "dark": 0.62})
	_food("corn", Lang.t("Кукуруза"), 0.3, 7.0, 3.0, 9.0, {"plant": "corn", "heat": [{"at": 100, "t": 26, "to": "corn_fried", "over": 30, "bad": "ash"}]})
	_food("corn_fried", Lang.t("Жареная кукуруза"), 0.3, 18.0, 0.0, 3.0, {"m": "corn", "dark": 0.72})
	_food("cabbage", Lang.t("Капуста"), 0.8, 11.0, 7.0, 9.0, {"plant_from": "cabbage"})
	_food("pumpkin", Lang.t("Тыква"), 2.0, 14.0, 6.0, 25.0, {"plant": "pumpkin", "heat": [{"at": 100, "t": 45, "to": "pumpkin_baked", "over": 40, "bad": "ash"}]})
	_food("pumpkin_baked", Lang.t("Печёная тыква"), 1.6, 32.0, 3.0, 4.0, {"m": "pumpkin", "dark": 0.66})
	_food("melon", Lang.t("Арбуз"), 2.5, 12.0, 25.0, 9.0)
	_food("grain", Lang.t("Зерно"), 0.2, 2.0, -2.0, 60.0, {"st": 50, "plant": "wheat"})
	_food("rice", Lang.t("Рис"), 0.2, 1.0, -2.0, 60.0, {"m": "grain", "st": 50})
	_food("flour", Lang.t("Мука"), 0.3, 1.0, -4.0, 40.0, {"st": 50})
	_food("dough", Lang.t("Тесто"), 0.5, 3.0, 0.0, 1.5, {"heat": [{"at": 150, "t": 40, "to": "bread", "over": 30, "bad": "ash"}]})
	_food("bread", Lang.t("Хлеб"), 0.4, 28.0, -4.0, 5.0)
	_food("herb", Lang.t("Лечебная трава"), 0.05, 1.0, 1.0, 6.0, {"st": 50, "plant": "herb", "heal": 5.0})
	_food("tea", Lang.t("Чайный лист"), 0.05, 0.0, 0.0, 40.0, {"st": 50})
	_food("egg", Lang.t("Яйцо"), 0.1, 6.0, 2.0, 7.0, {"heat": [{"at": 100, "t": 14, "to": "egg_fried", "over": 16, "bad": "ash", "need": "pan"}]})
	_food("egg_fried", Lang.t("Яичница"), 0.1, 17.0, 0.0, 1.5, {"m": "egg_fried"})
	_food("cheese", Lang.t("Сыр"), 0.5, 24.0, 0.0, 18.0)
	_food("honey", Lang.t("Мёд"), 0.4, 18.0, 0.0, 400.0, {"m": "wax", "heal": 3.0})
	_food("meat", Lang.t("Сырое мясо"), 0.8, 9.0, 0.0, 1.6, {"raw": true, "heat": [{"at": 120, "t": 36, "to": "meat_cooked", "over": 34, "bad": "meat_burnt"}], "smoke": "meat_smoked"})
	_food("meat_cooked", Lang.t("Жареное мясо"), 0.7, 38.0, -2.0, 3.5, {"heat": [{"at": 120, "t": 34, "to": "meat_burnt"}]})
	_food("meat_burnt", Lang.t("Горелое мясо"), 0.5, 6.0, -6.0, 9.0, {"heat": [{"at": 120, "t": 40, "to": "ash"}]})
	_food("meat_smoked", Lang.t("Копчёное мясо"), 0.5, 30.0, -8.0, 40.0, {"m": "meat_cooked"})
	_food("poultry", Lang.t("Сырая птица"), 0.6, 7.0, 0.0, 1.6, {"raw": true, "heat": [{"at": 120, "t": 32, "to": "poultry_cooked", "over": 30, "bad": "meat_burnt"}]})
	_food("poultry_cooked", Lang.t("Жареная птица"), 0.6, 30.0, -1.0, 3.0, {"m": "poultry", "dark": 0.62, "heat": [{"at": 120, "t": 30, "to": "meat_burnt"}]})
	for q: Array in [["perch", Lang.t("Окунь"), 0.4, 6.0], ["salmon", Lang.t("Лосось"), 1.6, 11.0], ["cod", Lang.t("Треска"), 1.4, 10.0], ["tropic", Lang.t("Рыба-бабочка"), 0.3, 5.0]]:
		_food("fish_" + str(q[0]), q[1], q[2], q[3], 1.0, 1.2, {"raw": true, "heat": [{"at": 110, "t": 24, "to": "fish_cooked", "over": 24, "bad": "ash"}], "smoke": "fish_smoked"})
	_food("fish_cooked", Lang.t("Жареная рыба"), 0.5, 27.0, 0.0, 2.5, {"m": "fish_cod", "dark": 0.62, "heat": [{"at": 110, "t": 24, "to": "ash"}]})
	_food("fish_smoked", Lang.t("Копчёная рыба"), 0.4, 23.0, -6.0, 35.0, {"m": "fish_cod", "dark": 0.72})
	_food("fish_salted", Lang.t("Солёная рыба"), 0.5, 20.0, -14.0, 70.0, {"m": "fish_perch"})
	_food("meat_salted", Lang.t("Солонина"), 0.7, 24.0, -14.0, 70.0, {"m": "meat"})
	# Блюда из котелка едят из миски, миска возвращается.
	var b := {"back": "bowl", "st": 5}
	_food("water_bowl", Lang.t("Миска воды"), 0.5, 0.0, 26.0, 30.0, b)
	_food("soup", Lang.t("Похлёбка"), 0.7, 42.0, 22.0, 2.0, b.merged({"heal": 6.0, "warm": 12.0}))
	_food("fish_soup", Lang.t("Уха"), 0.7, 44.0, 24.0, 2.0, b.merged({"m": "soup", "heal": 7.0, "warm": 12.0}))
	_food("stew", Lang.t("Рагу с мясом"), 0.8, 62.0, 12.0, 2.5, b.merged({"heal": 9.0, "warm": 14.0}))
	_food("porridge", Lang.t("Каша"), 0.6, 40.0, 10.0, 2.0, b.merged({"heal": 3.0, "warm": 10.0}))
	_food("tea_cup", Lang.t("Чай"), 0.4, 2.0, 30.0, 2.0, b.merged({"heal": 4.0, "warm": 18.0, "energy": 25.0}))
	_food("jam", Lang.t("Варенье"), 0.5, 26.0, 2.0, 200.0, b.merged({"heal": 2.0}))
	_food("milk", Lang.t("Молоко"), 0.5, 14.0, 20.0, 1.2, b)
	_food("mush_soup", Lang.t("Грибной суп"), 0.7, 38.0, 22.0, 2.0, b.merged({"m": "soup", "heal": 5.0, "warm": 12.0}))
	_food("pie", Lang.t("Пирог с ягодами"), 0.6, 46.0, 2.0, 5.0, {"heal": 3.0})
	_food("pie_raw", Lang.t("Сырой пирог"), 0.6, 6.0, 2.0, 1.5, {"m": "pie", "heat": [{"at": 150, "t": 45, "to": "pie", "over": 30, "bad": "ash"}]})
	_food("meat_pie", Lang.t("Пирог с мясом"), 0.8, 64.0, 0.0, 4.0, {"m": "pie", "heal": 4.0})
	_food("meat_pie_raw", Lang.t("Сырой пирог с мясом"), 0.8, 6.0, 0.0, 1.5, {"m": "pie", "heat": [{"at": 150, "t": 50, "to": "meat_pie", "over": 30, "bad": "ash"}]})


static func _gear() -> void:
	_add("brand", Lang.t("Горящая палка"), 0.5, "gear", {"st": 1, "hidden": true, "light": {"r": 9.0, "e": 1.5, "c": Color(1.0, 0.70, 0.38), "flame": true}, "burn": 110.0, "tool": {"kind": "torch", "power": 0.2, "hard": 0.0, "dmg": 6.0}})
	_add("torch", Lang.t("Факел"), 0.6, "gear", {"st": 5, "light": {"r": 14.0, "e": 2.1, "c": Color(1.0, 0.74, 0.44), "flame": true}, "burn": 420.0, "tool": {"kind": "torch", "power": 0.3, "hard": 0.0, "dmg": 7.0}})
	_add("lantern", Lang.t("Фонарь"), 1.0, "gear", {"st": 3, "light": {"r": 13.0, "e": 2.6, "c": Color(1.0, 0.80, 0.50)}, "burn": 3000.0})
	_add("candle", Lang.t("Свеча"), 0.1, "gear", {"light": {"r": 5.0, "e": 0.75, "c": Color(1.0, 0.80, 0.52)}, "burn": 900.0, "part": {"stuff": "cloth", "size": Vector3(0.08, 0.13, 0.08), "mesh": "candle", "fix": "lamp", "real": true}})
	_add("lamp", Lang.t("Масляная лампа"), 0.6, "gear", {"st": 5, "light": {"r": 7.0, "e": 1.6, "c": Color(1.0, 0.76, 0.42)}, "burn": 1800.0, "part": {"stuff": "brick", "size": Vector3(0.18, 0.08, 0.16), "mesh": "lamp", "fix": "lamp", "real": true}})
	Lamps.define()
	_add("bow", Lang.t("Лук"), 0.9, "gear", {"st": 1, "dur": 180.0, "tool": {"kind": "bow", "power": 1.0, "hard": 0.0, "dmg": 34.0}})
	_add("arrow", Lang.t("Стрелы"), 0.05, "gear", {"st": 50})
	_add("musket", Lang.t("Ружьё"), 4.0, "gear", {"st": 1, "dur": 300.0, "tool": {"kind": "gun", "power": 1.0, "hard": 0.0, "dmg": 110.0}})
	_add("rod", Lang.t("Удочка"), 0.7, "gear", {"st": 1, "dur": 90.0, "tool": {"kind": "rod", "power": 1.0, "hard": 0.0, "dmg": 2.0}})
	_add("fishhook", Lang.t("Крючок"), 0.02, "gear")
	_add("paddle", Lang.t("Весло"), 1.6, "gear", {"st": 1, "tool": {"kind": "paddle", "power": 1.0, "hard": 0.0, "dmg": 9.0}})
	_add("bellows", Lang.t("Меха"), 1.6, "gear", {"st": 1, "tool": {"kind": "bellows", "power": 1.0, "hard": 0.0, "dmg": 2.0}})
	_add("bucket", Lang.t("Ведро"), 1.2, "gear", {"st": 3, "tool": {"kind": "bucket", "power": 1.0, "hard": 0.0, "dmg": 4.0}})
	_add("bucket_water", Lang.t("Ведро воды"), 8.0, "gear", {"st": 1, "tool": {"kind": "water", "power": 1.0, "hard": 0.0, "dmg": 4.0}})
	_add("bucket_milk", Lang.t("Ведро молока"), 7.0, "gear", {"st": 1})
	_add("waterskin", Lang.t("Бурдюк"), 0.4, "gear", {"st": 1, "drink": 4})
	_add("bowl", Lang.t("Миска"), 0.4, "gear", {"st": 10})
	_add("pot", Lang.t("Горшок"), 1.4, "gear", {"st": 3, "cookware": "pot"})
	_add("cauldron", Lang.t("Котелок"), 2.4, "gear", {"st": 1, "cookware": "pot"})
	_add("pan", Lang.t("Сковорода"), 1.6, "gear", {"st": 1, "cookware": "pan", "tool": {"kind": "rock", "power": 0.3, "hard": 0.0, "dmg": 13.0}})
	_add("flask", Lang.t("Склянка"), 0.2, "gear", {"st": 10, "m": "medicine"})
	_add("medicine", Lang.t("Лекарство"), 0.3, "gear", {"st": 10, "heal": 55.0, "cure": true})
	_add("bandage", Lang.t("Бинт"), 0.1, "gear", {"heal": 28.0})
	_add("map", Lang.t("Карта"), 0.1, "gear", {"st": 1})
	_add("chart", Lang.t("Карта клада"), 0.1, "gear", {"st": 1})
	_add("bottle", Lang.t("Бутылка с запиской"), 0.6, "gear", {"st": 1})
	_add("book", Lang.t("Книга"), 0.5, "gear", {"st": 1})
	_add("compass", Lang.t("Компас"), 0.2, "gear", {"st": 1})
	_add("spyglass", Lang.t("Подзорная труба"), 0.7, "gear", {"st": 1})
	_add("saddle", Lang.t("Седло"), 4.0, "gear", {"st": 1})
	_into.fish_soup.m = "soup"
	_into.mush_soup.m = "soup"
	_into.bucket_water.m = "bucket_water"
	_into.bucket_milk.m = "bucket_milk"
	for q: Array in [["hat", Lang.t("Соломенная шляпа"), "head", 0.0, 6.0, 0.2], ["hat_fur", Lang.t("Меховая шапка"), "head", 7.0, -2.0, 0.6], ["shirt", Lang.t("Рубаха"), "body", 3.0, 0.0, 0.5], ["coat_leather", Lang.t("Кожаная куртка"), "body", 8.0, -1.0, 2.6], ["coat_fur", Lang.t("Шуба"), "body", 17.0, -6.0, 4.5], ["boots", Lang.t("Сапоги"), "feet", 5.0, 0.0, 1.2]]:
		_add(q[0], q[1], q[5], "wear", {"st": 1, "wear": {"slot": q[2], "warm": q[3], "cool": q[4], "armor": 0.12 if str(q[0]).begins_with("coat") else 0.04}})


static func _builds() -> void:
	_part("log", Lang.t("Бревно"), "wood", Vector3(4.0, 0.32, 0.32), "p_log", {"m": "p_log", "st": 3, "fuel": 900, "p": {"far": "p_log1", "carry": 0.085, "round": true}})
	_part("log_birch", Lang.t("Берёзовое бревно"), "wood", Vector3(4.0, 0.28, 0.28), "p_birch", {"m": "p_birch", "st": 3, "fuel": 800, "p": {"far": "p_log1", "carry": 0.10, "round": true}})
	_part("log_clean", Lang.t("Ошкуренное бревно"), "wood", Vector3(4.0, 0.30, 0.30), "p_peeled", {"m": "p_peeled", "st": 3, "fuel": 900, "p": {"far": "p_peeled1", "carry": 0.09, "round": true}})
	_part("beam", Lang.t("Брус"), "wood", Vector3(4.0, 0.2, 0.2), "p_beam", {"m": "p_beam", "st": 5, "fuel": 500, "p": {"carry": 0.12}})
	_part("plank", Lang.t("Доска"), "wood", Vector3(2.0, 0.05, 0.25), "p_plank", {"m": "p_plank", "st": 20, "fuel": 120, "p": {"carry": 0.12}})
	_part("plank_dark", Lang.t("Морёная доска"), "wood", Vector3(2.0, 0.05, 0.25), "p_plank_dark", {"m": "p_plank_dark", "st": 20, "fuel": 120, "p": {"carry": 0.12}})
	_part("bamboo", Lang.t("Бамбук"), "wood", Vector3(3.0, 0.09, 0.09), "p_bamboo", {"m": "p_bamboo", "st": 20, "fuel": 80, "p": {"carry": 0.12, "round": true}})
	_part("block", Lang.t("Тёсаный камень"), "stone", Vector3(0.5, 0.3, 0.3), "p_block", {"m": "p_block", "st": 10, "p": {"carry": 0.11}})
	_part("brick", Lang.t("Кирпич"), "brick", Vector3(0.4, 0.2, 0.2), "p_brick", {"m": "brick", "st": 40, "p": {"carry": 0.08, "alt": "p_brick2"}})
	_part("adobe", Lang.t("Саман"), "adobe", Vector3(0.4, 0.2, 0.2), "p_adobe", {"m": "adobe", "st": 40, "p": {"carry": 0.08}})
	_part("ice_block", Lang.t("Ледяной блок"), "ice", Vector3(0.5, 0.3, 0.3), "p_ice", {"m": "p_ice", "st": 20, "p": {"carry": 0.06}})
	_part("thatch", Lang.t("Солома"), "thatch", Vector3(1.0, 0.14, 1.0), "p_thatch", {"m": "thatch", "st": 20, "fuel": 30, "tinder": true, "p": {"roof": true, "carry": 0.12}})
	_part("shingle", Lang.t("Дранка"), "thatch", Vector3(1.0, 0.10, 1.0), "p_shingle", {"m": "p_shingle", "st": 20, "fuel": 90, "p": {"roof": true, "carry": 0.2}})
	_part("ashlar", Lang.t("Каменная кладка"), "stone", Vector3(1.2, 0.6, 0.4), "p_ashlar", {"m": "p_ashlar", "st": 5, "p": {"carry": 0.11}})
	_part("plaster", Lang.t("Штукатуреная стена"), "brick", Vector3(1.2, 0.6, 0.3), "p_plaster", {"m": "p_plaster", "st": 5, "p": {"carry": 0.08}})
	_part("tiles", Lang.t("Черепица"), "brick", Vector3(1.0, 0.12, 1.0), "p_tiles", {"m": "tile", "st": 20, "p": {"roof": true, "carry": 0.03, "fill": 0.5}})
	_part("sheet", Lang.t("Железный лист"), "metal", Vector3(1.0, 0.04, 1.0), "p_metal", {"m": "p_metal", "st": 20, "p": {"carry": 0.06, "roof": true}})
	_part("sailcloth", Lang.t("Парусина"), "cloth", Vector3(1.0, 0.03, 1.0), "p_cloth", {"m": "cloth", "st": 20, "p": {"carry": 0.5}})
	_part("yard", Lang.t("Рея"), "wood", Vector3(3.6, 0.13, 0.13), "p_peeled", {"m": "p_peeled", "st": 3, "fuel": 300, "p": {"far": "p_peeled1", "carry": 0.2, "round": true, "fix": "yard"}})
	_part("boom", Lang.t("Гик"), "wood", Vector3(3.2, 0.12, 0.12), "p_peeled", {"m": "p_peeled", "st": 3, "fuel": 280, "p": {"far": "p_peeled1", "carry": 0.2, "round": true, "fix": "boom"}})
	_part("keel", Lang.t("Киль"), "wood", Vector3(4.0, 0.30, 0.24), "p_beam", {"m": "p_beam", "st": 1, "shape": true, "p": {"carry": 0.06}})
	_part("rib", Lang.t("Шпангоут"), "wood", Vector3(1.0, 0.2, 0.2), "p_beam", {"m": "p_beam", "st": 1, "shape": true, "p": {"carry": 0.22}})
	_part("mast", Lang.t("Мачта"), "wood", Vector3(4.0, 0.24, 0.24), "p_mast", {"m": "p_mast", "st": 1, "p": {"far": "p_mast", "carry": 0.07, "round": true}})
	_add("sandbag", Lang.t("Мешок с песком"), 12.0, "build", {"m": "sandbag", "st": 5, "part": {"stuff": "cloth", "size": Vector3(0.75, 0.34, 0.4), "mesh": "p_sandbag", "ship": true}})
	_add("ropeladder", Lang.t("Верёвочный трап"), 3.0, "build", {"m": "rope", "st": 3, "part": {"stuff": "cloth", "size": Vector3(0.12, 2.0, 0.5), "mesh": "p_peeled1", "ship": true}})
	_add("rudder", Lang.t("Руль"), 16.0, "build", {"m": "f_rudder", "st": 1, "part": {"stuff": "wood", "size": Vector3(0.6, 1.8, 0.1), "mesh": "f_rudder", "ship": true}})
	_part("trestle", Lang.t("Козелки"), "wood", Vector3(1.0, 1.1, 0.14), "p_trestle", {"m": "p_trestle", "st": 1, "fuel": 90, "p": {"carry": 0.25, "fill": 0.2}})
	_part("bough", Lang.t("Ветка с листвой"), "thatch", Camp.BOUGH, "p_bough", {"m": "p_bough", "st": 20, "fuel": 25, "p": {"roof": true, "carry": 0.08}})
	_part("bough_fir", Lang.t("Лапник"), "thatch", Camp.BOUGH, "p_bough_fir", {"m": "p_bough_fir", "st": 20, "fuel": 30, "tinder": true, "p": {"roof": true, "carry": 0.08}})
	_part("line", Lang.t("Канат"), "cloth", Vector3(4.0, 0.04, 0.04), "p_peeled1", {"m": "rope", "hidden": true, "p": {"fix": "line"}})
	_part("pulley", Lang.t("Блок"), "wood", Vector3(0.16, 0.30, 0.20), "p_beam", {"st": 10, "p": {"fix": "pulley", "real": true}})
	_add("hook", Lang.t("Гак"), 1.2, "build", {"st": 5})
	_add("slipway", Lang.t("Секция стапеля"), 34.0, "build", {"st": 1, "part": {"stuff": "wood", "size": Fittings.SLIP, "mesh": "p_beam"}})
	_add("nest", Lang.t("Воронье гнездо"), 18.0, "build", {"st": 1, "part": {"stuff": "wood", "size": Vector3(2.1, 1.0, 2.1), "mesh": "p_beam"}})
	for q: Array in [["dragon", Lang.t("Носовая фигура: дракон")], ["horse", Lang.t("Носовая фигура: конь")], ["eagle", Lang.t("Носовая фигура: орёл")]]:
		_add("figure_" + str(q[0]), q[1], 12.0, "build", {"st": 1, "part": {"stuff": "wood", "size": Vector3(0.9, 1.2, 0.4), "mesh": "p_beam", "ship": true}})
	_add("pallet", Lang.t("Палета"), 16.0, "build", {"st": 2})
	_add("bale", Lang.t("Тюк"), 2.0, "build", {"st": 3})
	_add("bulk", Lang.t("Груз навалом"), 0.0, "build", {"st": 1, "m": "bale", "hidden": true})  # не вещь, а место в лодке, см. Burden
	_add("oars", Lang.t("Пара вёсел"), 5.0, "build", {"st": 2, "part": {"stuff": "wood", "size": Vector3(0.3, 0.12, 2.0), "mesh": "p_plank", "ship": true}})
	_add("shell", Lang.t("Ракушка"), 0.1, "raw", {"st": 40})
	_add("beads", Lang.t("Ожерелье из ракушек"), 0.2, "raw", {"m": "beads", "st": 10})
	_add("snare", Lang.t("Силок"), 0.6, "build", {"st": 10})
	_add("snare_big", Lang.t("Большой силок"), 1.4, "build", {"st": 5})
	_add("crate", Lang.t("Ящик"), 7.0, "build", {"st": 2})
	_add("trunk", Lang.t("Дорожный сундук"), 8.0, "build", {"st": 2, "m": "f_chest"})
	_add("keg", Lang.t("Бочонок"), 7.0, "build", {"st": 2, "m": "f_barrel"})
	_add("shotbox", Lang.t("Кранец для ядер"), 9.0, "build", {"st": 1})
	_add("powderkeg", Lang.t("Пороховой бочонок"), 6.0, "build", {"st": 1})
	_add("waterbutt", Lang.t("Открытая бочка"), 14.0, "build", {"st": 1})
	for g: Array in Paint.GROUPS:
		for q: Array in g[2]:
			_add("paint_" + str(q[0]), Lang.t("Краска: %s") % q[1], 0.5, "raw", {"m": "pot", "st": 20, "liq": Color(str(q[0])), "liq_w": 0.62, "liq_h": 0.90})
	for q: Array in [["galley_stone", Lang.t("Камбуз из камня"), 34.0, "stone"], ["galley_clay", Lang.t("Камбуз из глины"), 28.0, "stone"], ["galley_iron", Lang.t("Железный камбуз"), 30.0, "metal"]]:
		_add(q[0], q[1], q[2], "home", {"st": 1, "part": {"stuff": q[3], "size": Galley.SIZE, "mesh": "p_plank", "ship": true}})
	for id: String in Machine.KINDS:
		if id == "anchor":
			continue  # железный якорь - прежний предмет
		_add(id, Machine.KINDS[id].name, {"mech_winch": 18.0, "davit": 22.0, "anchor_stone": 26.0, "anchor_wood": 24.0}.get(id, 36.0), "build", {"st": 1, "part": {"stuff": "wood", "size": Machine.KINDS[id].size, "mesh": "p_beam", "ship": id == "davit" or id.begins_with("anchor")}})
	_add("hatchnet", Lang.t("Сетка на люк"), 24.0, "build", {"st": 1, "part": {"stuff": "cloth", "size": Vector3(1.4, 0.16, 1.2), "mesh": "p_beam", "ship": true}})
	_part("lashed", Lang.t("Груз"), "wood", Vector3(1, 1, 1), "p_beam", {"hidden": true, "p": {"fix": "lashed", "real": true}})
	_add("tile", Lang.t("Обожжённая черепица"), 1.2, "raw", {"st": 40})
	_add("window", Lang.t("Окно"), 3.0, "build", {"m": "glass", "st": 10, "fit": "window"})
	_add("shutter", Lang.t("Ставни"), 4.0, "build", {"m": "p_plank", "st": 10, "fit": "shutter"})
	_add("door", Lang.t("Дверь"), 8.0, "build", {"m": "p_plank", "st": 5, "fit": "door"})


static func _homes() -> void:
	_fix("workbench", Lang.t("Верстак"), 14.0, Vector3(1.4, 0.86, 0.7), {"fuel": 200})
	_fix("chest", Lang.t("Сундук"), 8.0, Vector3(0.92, 0.66, 0.54), {"fuel": 150})
	_fix("barrel", Lang.t("Бочка"), 8.0, Vector3(0.66, 0.9, 0.66), {"fuel": 150})
	_fix("shelf", Lang.t("Полка"), 6.0, Vector3(1.2, 0.8, 0.28), {"fix": "barrel", "mesh": "f_shelf", "fuel": 100})
	_fix("rug", Lang.t("Половик"), 2.0, Vector3(1.62, 0.03, 1.0), {"stuff": "cloth"})
	_fix("wellhead", Lang.t("Колодезный ворот"), 10.0, Vector3(2.2, 0.26, 0.26), {"fuel": 100})
	_fix("bed", Lang.t("Кровать"), 16.0, Vector3(0.98, 0.52, 2.0), {"fuel": 200})
	_fix("bedroll", Lang.t("Лежанка"), 3.0, Vector3(0.8, 0.14, 1.8), {"fix": "bed", "mesh": "f_bedroll", "stuff": "cloth"})
	_fix("hammock", Lang.t("Гамак"), 2.5, Vector3(0.62, 0.34, 2.0), {"fix": "sling", "mesh": "f_bedroll", "stuff": "cloth"})
	_fix("table", Lang.t("Стол"), 9.0, Vector3(1.3, 0.76, 0.8), {"fuel": 150})
	_fix("chair", Lang.t("Стул"), 4.0, Vector3(0.44, 0.9, 0.46), {"fix": "sit", "mesh": "f_chair", "fuel": 80})
	_fix("bench", Lang.t("Лавка"), 6.0, Vector3(1.4, 0.46, 0.34), {"fix": "sit", "mesh": "f_bench", "fuel": 100})
	_fix("anvil", Lang.t("Наковальня"), 30.0, Vector3(0.6, 0.76, 0.42), {"stuff": "metal"})
	_fix("loom", Lang.t("Ткацкий станок"), 12.0, Vector3(1.2, 1.5, 0.6), {"fuel": 150})
	_fix("rack", Lang.t("Сушильня"), 6.0, Vector3(1.6, 1.5, 0.5), {"fuel": 100})
	_fix("quern", Lang.t("Жернова"), 20.0, Vector3(0.84, 0.6, 0.84), {"stuff": "stone"})
	_fix("trough", Lang.t("Кормушка"), 7.0, Vector3(1.32, 0.38, 0.46), {"fuel": 100})
	_fix("sign", Lang.t("Табличка"), 3.0, Vector3(0.8, 1.28, 0.12), {"fuel": 60})
	_fix("ladder", Lang.t("Лестница"), 4.0, Vector3(0.56, 1.0, 0.08), {"fuel": 60})
	_fix("scarecrow", Lang.t("Пугало"), 4.0, Vector3(0.5, 1.8, 0.4), {"stuff": "cloth"})
	_fix("beehive", Lang.t("Улей"), 5.0, Vector3(0.54, 0.6, 0.54), {"stuff": "thatch"})
	_fix("lantern_post", Lang.t("Фонарный столб"), 8.0, Vector3(0.14, 2.1, 0.14), {"fix": "lamp", "mesh": "f_lantern_post", "light": {"r": 13.0, "e": 2.6, "c": Color(1.0, 0.80, 0.50), "at": Vector3(0, 1.9, -0.36)}, "burn": 9000.0})
	_fix("lantern_wall", Lang.t("Настенный фонарь"), 2.0, Vector3(0.14, 0.4, 0.26), {"fix": "lamp", "mesh": "f_lantern_wall", "light": {"r": 11.0, "e": 2.2, "c": Color(1.0, 0.80, 0.50), "at": Vector3(0, -0.05, -0.16)}, "burn": 9000.0})
	_fix("pump", Lang.t("Колонка"), 14.0, Vector3(0.4, 1.0, 0.4), {"stuff": "metal"})
	_add("hearth", Lang.t("Очаг"), 6.0, "home", {"m": "f_hearth", "st": 5, "fire": "hearth"})
	_add("stove", Lang.t("Печь"), 24.0, "home", {"m": "f_stove", "st": 1, "fire": "stove"})
	for q: Array in [["oven_small", Lang.t("Печурка"), 22.0], ["oven_range", Lang.t("Печь с плитой"), 32.0], ["oven_smelt", Lang.t("Плавильня"), 40.0], ["oven_big", Lang.t("Большая печь"), 46.0]]:
		_add(q[0], q[1], q[2], "home", {"m": "f_" + str(q[0]), "st": 1, "fire": q[0]})
	_fix("well", Lang.t("Колодец"), 30.0, Vector3(2.0, 2.5, 2.0), {"fix": "wellhead", "stuff": "stone"})
	_add("spit", Lang.t("Вертел"), 1.0, "home", {"m": "f_spit", "st": 5, "onfire": "spit"})
	_add("tripod", Lang.t("Тренога с котлом"), 5.0, "home", {"m": "f_tripod", "st": 5, "onfire": "tripod"})


static func _machines() -> void:
	_add("gear", Lang.t("Шестерня"), 0.8, "machine")
	_add("pipe", Lang.t("Труба"), 1.2, "machine")
	_fix("helm", Lang.t("Штурвал"), 7.0, Vector3(0.5, 1.4, 0.3))
	_fix("sail", Lang.t("Парус на мачте"), 9.0, Vector3(0.18, 4.5, 0.18))
	_fix("anchor", Lang.t("Железный якорь"), 20.0, Vector3(0.5, 0.65, 0.12), {"stuff": "metal"})
	_fix("cannon", Lang.t("Пушка"), 60.0, Vector3(0.87, 0.9, 1.7), {"stuff": "metal"})
	_fix("wheel", Lang.t("Колесо"), 6.0, Vector3(0.94, 0.94, 0.14))
