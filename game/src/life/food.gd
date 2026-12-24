class_name Food
## Порча еды и котелок: что получится из того, что в него положили.


static func fresh(st: Dictionary) -> float:
	return clampf(st.get("f", 1.0), 0.0, 1.0)


## Время идёт: в тепле портится быстрее, на холоде почти нет.
static func age(st: Dictionary, sec: float, p: Vector3) -> void:
	if st.is_empty():
		return
	var d: Dictionary = Items.get_def(st.id)
	if not d.has("food"):
		return
	var t := G.sky.temperature(p)
	var k := 0.04 if t < 0.0 else 0.35 if t < 6.0 else 1.0 if t < 24.0 else 1.7
	st.f = float(st.get("f", 1.0)) - sec / Sky3D.DAY * k / float(d.food.days)
	if st.f <= 0.0:
		if float(d.food.days) < 60.0:
			st.id = "rot"
			st.erase("f")
		else:
			st.f = 0.0


static func note(st: Dictionary) -> String:
	var d: Dictionary = Items.get_def(st.id)
	if not d.has("food"):
		return ""
	var f := fresh(st)
	return Lang.t("свежее") if f > 0.6 else Lang.t("полежало") if f > 0.25 else Lang.t("почти испортилось")


const VEG: Array[String] = ["carrot", "potato", "cabbage", "corn", "pumpkin", "mushroom"]
const GRAIN: Array[String] = ["grain", "rice", "flour"]
const FRUIT: Array[String] = ["berries", "apple", "orange", "banana", "melon", "honey"]


static func can_cook(id: String) -> bool:
	return id in VEG or id in GRAIN or id in FRUIT or id in ["meat", "poultry", "herb", "tea", "egg", "salt", "milk"] or (id.begins_with("fish_") and Items.get_def(id).get("raw", false))


## Блюдо по содержимому котла.
static func dish(ing: Array) -> Dictionary:
	var c := {"veg": 0, "grain": 0, "fruit": 0, "meat": 0, "fish": 0, "tea": 0, "mush": 0, "all": 0}
	for st: Dictionary in ing:
		var id: String = st.id
		var n: int = st.n
		c.all += n
		if id == "mushroom":
			c.mush += n
		if id in VEG:
			c.veg += n
		elif id in GRAIN:
			c.grain += n
		elif id in FRUIT:
			c.fruit += n
		elif id in ["meat", "poultry"]:
			c.meat += n
		elif id.begins_with("fish_"):
			c.fish += n
		elif id in ["tea", "herb"]:
			c.tea += n
	var out := "water_bowl"
	if c.meat > 0 and c.veg > 1:
		out = "stew"
	elif c.fish > 0:
		out = "fish_soup"
	elif c.meat > 0:
		out = "soup"
	elif c.grain > 0:
		out = "porridge"
	elif c.mush > 0 and c.mush >= c.veg - c.mush:
		out = "mush_soup"
	elif c.veg > 0:
		out = "soup"
	elif c.fruit > 1:
		out = "jam"
	elif c.tea > 0:
		out = "tea_cup"
	return {"id": out, "n": clampi(1 + c.all / 2, 1, 5) if out != "water_bowl" else 3}
