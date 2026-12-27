class_name Nooks
## Домашние вещи, которых нет в сумке игрока: лавка с постелью, короб-кровать, поставец с посудой, прялка, сети на стене. Каждая - обычная
## деталь постройки (кровать, стол, полка, доска) со своим видом: data.nook. На кровати спят, в поставце лежат припасы, на стуле сидят.
## Сетки лепятся один раз и рисуются кучей, как остальные детали. Начало - середина низа, спинка в +z, лицо в -z, изголовье кровати в -z.

const OAK := Color("8f5b34")
const PINE := Color("c98f55")
const PALE := Color("dfb27a")
const DARK := Color("5e3c26")
const LIME := Color("efe3cc")
const CLAY := Color("bf6e45")
const PEWTER := Color("a9adb5")
const BRASS := Color("cf9a3c")
const STONE := Color("a79c8d")
const STRAW := Color("dcb866")
const LINEN := Color("f0e6d0")
const CLOTH: Array[Color] = [Color("b5483a"), Color("3f7a78"), Color("d09a3a"), Color("6d7f46"), Color("44587f")]

## Вид: [предмет, размер, висит ли на стене].
const KIND: Dictionary = {
	# спят
	"lavka": ["bed", Vector3(0.74, 0.46, 1.90)], "boxbed": ["bed", Vector3(1.06, 0.54, 2.06)], "canopy": ["bed", Vector3(1.40, 0.58, 2.10)],
	"cot": ["bed", Vector3(0.92, 0.44, 1.96)], "ledge": ["bed", Vector3(0.86, 0.50, 1.90)], "mat": ["bedroll", Vector3(0.84, 0.10, 1.84)], "hides": ["bedroll", Vector3(0.84, 0.14, 1.84)],
	# сидят
	"stool": ["chair", Vector3(0.36, 0.46, 0.36)], "ladderback": ["chair", Vector3(0.44, 0.96, 0.44)], "armchair": ["chair", Vector3(0.62, 1.04, 0.58)],
	"settle": ["bench", Vector3(1.40, 1.16, 0.44)], "wallbench": ["bench", Vector3(1.40, 0.46, 0.38)], "pew": ["bench", Vector3(1.90, 0.94, 0.48)],
	# едят, пишут, работают
	"trestle": ["table", Vector3(1.40, 0.76, 0.74)], "joined": ["table", Vector3(1.50, 0.78, 0.84)], "lowtable": ["table", Vector3(0.90, 0.34, 0.70)],
	"desk": ["table", Vector3(1.20, 0.80, 0.68)], "altar": ["table", Vector3(1.50, 0.98, 0.70)], "guardtable": ["table", Vector3(1.30, 0.76, 0.80)],
	# хранят
	"coffer": ["shelf", Vector3(1.00, 0.56, 0.52)], "cupboard": ["shelf", Vector3(1.00, 1.72, 0.44)], "kast": ["shelf", Vector3(1.36, 1.98, 0.56)],
	"dishes": ["shelf", Vector3(1.10, 0.74, 0.24), true], "books": ["shelf", Vector3(0.94, 1.90, 0.34)], "strongbox": ["shelf", Vector3(0.78, 0.50, 0.48)],
	"jars": ["barrel", Vector3(0.80, 0.72, 0.44)], "sacks": ["barrel", Vector3(0.96, 0.74, 0.66)], "tub": ["barrel", Vector3(0.66, 0.52, 0.66)], "rackwares": ["shelf", Vector3(1.60, 1.80, 0.44)],
	# стоят
	"cradle": ["plank", Vector3(0.50, 0.66, 0.92)], "spinning": ["plank", Vector3(0.46, 1.02, 0.78)], "clock": ["plank", Vector3(0.44, 2.02, 0.30)],
	"washstand": ["plank", Vector3(0.56, 0.96, 0.42)], "netrack": ["plank", Vector3(1.30, 1.50, 0.24)], "firewood": ["plank", Vector3(0.90, 0.62, 0.44)],
	"mantel": ["block", Vector3(1.50, 2.26, 0.08)], "corner": ["block", Vector3(1.40, 2.26, 0.08)], "tray": ["block", Vector3(1.10, 0.14, 1.00)], "forge": ["block", Vector3(1.40, 2.26, 0.30)], "quench": ["plank", Vector3(0.90, 0.50, 0.46)],
	"bellows": ["plank", Vector3(0.60, 1.00, 1.10)], "lectern": ["plank", Vector3(0.56, 1.22, 0.46)], "guns": ["plank", Vector3(1.10, 1.50, 0.26)], "millstone": ["plank", Vector3(1.10, 0.70, 1.10)],
	# висят
	"curtain": ["plank", Vector3(1.24, 0.05, 0.06), true], "picture": ["plank", Vector3(0.64, 0.52, 0.05), true], "portrait": ["plank", Vector3(0.50, 0.64, 0.05), true],
	"mirror": ["plank", Vector3(0.44, 0.58, 0.05), true], "wallmap": ["plank", Vector3(1.04, 0.76, 0.04), true], "net": ["plank", Vector3(1.30, 0.90, 0.10), true],
	"tools": ["plank", Vector3(1.10, 0.62, 0.08), true], "herbs": ["plank", Vector3(1.00, 0.44, 0.12), true], "towel": ["plank", Vector3(0.62, 0.50, 0.12), true],
	"pans": ["plank", Vector3(0.96, 0.52, 0.10), true], "pegs": ["plank", Vector3(1.00, 0.70, 0.16), true], "garlic": ["plank", Vector3(0.40, 0.62, 0.12), true],
	"spoons": ["plank", Vector3(0.70, 0.36, 0.08), true],
	# лежат
	"carpet": ["rug", Vector3(2.20, 0.03, 1.50)], "runner": ["rug", Vector3(1.80, 0.03, 0.70)], "skins": ["rug", Vector3(1.70, 0.04, 1.20)], "matting": ["rug", Vector3(1.90, 0.02, 1.30)],
}


static var NAME: Dictionary = Lang.deep({
	"lavka": "Лавка с постелью", "boxbed": "Кровать-короб", "canopy": "Кровать с пологом", "cot": "Кровать", "ledge": "Глиняная лежанка", "mat": "Циновка для сна", "hides": "Постель из шкур",
	"stool": "Табурет", "ladderback": "Плетёный стул", "armchair": "Кресло", "settle": "Скамья со спинкой", "wallbench": "Лавка", "pew": "Скамья",
	"trestle": "Стол на козлах", "joined": "Точёный стол", "lowtable": "Низкий столик", "desk": "Конторка", "altar": "Престол", "guardtable": "Стол караула",
	"coffer": "Сундук", "cupboard": "Поставец", "kast": "Шкаф", "dishes": "Полка с посудой", "books": "Шкаф с книгами", "strongbox": "Денежный сундук", "jars": "Кувшины", "sacks": "Мешки с зерном", "tub": "Кадка", "rackwares": "Стеллаж",
	"cradle": "Люлька", "spinning": "Прялка", "clock": "Напольные часы", "washstand": "Умывальник", "netrack": "Сеть на стойке", "firewood": "Поленница", "mantel": "Камин", "corner": "Глинобитный очаг", "tray": "Глиняный под",
	"forge": "Горн", "quench": "Корыто с водой", "bellows": "Мехи", "lectern": "Кафедра", "guns": "Стойка с оружием", "millstone": "Жернова",
	"curtain": "Занавески", "picture": "Картина", "portrait": "Портрет", "mirror": "Зеркало", "wallmap": "Карта на стене", "net": "Сеть", "tools": "Инструмент на стене", "herbs": "Сушёные травы", "towel": "Полочка с рушником",
	"pans": "Сковороды", "pegs": "Вешалка", "garlic": "Связка лука", "spoons": "Ложечница", "carpet": "Ковёр", "runner": "Половик", "skins": "Шкура", "matting": "Циновка"})
## Из чего это делает отряд. Чего здесь нет - по цене обычной кровати, стола и так далее, см. Furnish.COST.
const COST: Dictionary = {"lavka": {"plank": 3, "fiber": 4}, "boxbed": {"plank": 10, "fiber": 6}, "canopy": {"plank": 7, "fiber": 14}, "ledge": {"clay": 10, "fiber": 4}, "mat": {"fiber": 6}, "stool": {"plank": 1}, "armchair": {"plank": 3, "fiber": 4},
	"settle": {"plank": 5}, "lowtable": {"plank": 3}, "desk": {"plank": 7}, "cupboard": {"plank": 7, "clay": 3}, "kast": {"plank": 10}, "books": {"plank": 7, "fiber": 6}, "jars": {"clay": 8}, "sacks": {"fiber": 8}, "tub": {"plank": 3},
	"cradle": {"plank": 3, "fiber": 2}, "spinning": {"plank": 3}, "clock": {"plank": 6}, "washstand": {"plank": 3, "clay": 2}, "netrack": {"plank": 2, "fiber": 6}, "firewood": {"log": 1}, "mantel": {"stone": 18, "clay": 4}, "corner": {"clay": 18},
	"tray": {"clay": 6, "plank": 1}, "forge": {"stone": 16, "clay": 6}, "guns": {"plank": 4}, "curtain": {"fiber": 4}, "net": {"fiber": 6}, "herbs": {"fiber": 3}, "garlic": {"fiber": 2}, "carpet": {"fiber": 12}, "matting": {"fiber": 6}, "pans": {"plank": 1, "clay": 2}}


static func title(id: String) -> String:
	return str(NAME[base(id)])


static func cost(id: String) -> Dictionary:
	var k := base(id)
	return COST.get(k, Furnish.COST.get(KIND[k][0], {"plank": 2, "fiber": 1}))


## Стоит само по себе и в расчёт прочности дома не входит. Столы и кровати - входят: на них кладут и ставят.
static func light(data: Dictionary, item: String, size: Vector3) -> bool:
	return data.has("perch") or data.has("nook") and (data.get("nail", false) or size.y > 0.95 or item not in ["bed", "bedroll", "table", "rug"])


## Каким телом висящее держится за стену: своё, но толще, чтобы достать до неё.
static func held(s: Vector3) -> Vector3:
	return Vector3(s.x, maxf(s.y, 0.16), s.z + 0.24)


## Имя без цифры расцветки.
static func base(id: String) -> String:
	return id.rstrip("0123456789")


static func item(id: String) -> String:
	return KIND[base(id)][0]


static func size(id: String) -> Vector3:
	return KIND[base(id)][1]


static func hung(id: String) -> bool:
	return (KIND[base(id)] as Array).size() > 2


static var _all: Dictionary = {}
static var _lock := Mutex.new()


## Вещь, слепленная один раз. Цифра в конце - расцветка. Зовут и из рабочих потоков.
static func soup(id: String) -> Shaped.Soup:
	_lock.lock()
	var s: Shaped.Soup = _all.get(id)
	if s == null:
		s = Shaped.Soup.new()
		make(s, id)
		_all[id] = s
	_lock.unlock()
	return s


## Все вещи участка одной сеткой: list - [вид, место низа].
static func fuse(list: Array) -> ArrayMesh:
	var s := Shaped.Soup.new()
	for q: Array in list:
		var o := soup(q[0])
		var t: Transform3D = q[1]
		s.v.append_array(t * o.v)
		s.n.append_array(Transform3D(t.basis, Vector3.ZERO) * o.n)
		s.c.append_array(o.c)
		s.uv.append_array(o.uv)
		if o.uv2.size() == o.v.size():
			s.uv2.append_array(o.uv2)
	return Shaped.stepped(s)  # через окно с улицы посуде хватает грубой ступени


## Коробочка с мягкими рёбрами: середина и полный размер.
static func _b(s: Shaped.Soup, c: Vector3, e: Vector3, col: Color, kind := 12.0) -> void:
	var h := e * 0.5
	if e.y > e.x and e.y > e.z:
		Props.bar(s, c - Vector3(0, h.y, 0), c + Vector3(0, h.y, 0), h.z, h.x, col, kind)
	elif e.x >= e.z:
		Props.bar(s, c - Vector3(h.x, 0, 0), c + Vector3(h.x, 0, 0), h.z, h.y, col, kind)
	else:
		Props.bar(s, c - Vector3(0, 0, h.z), c + Vector3(0, 0, h.z), h.x, h.y, col, kind)


static func _egg(s: Shaped.Soup, c: Vector3, r: Vector3, col: Color, n := 8) -> void:
	Shaped.ball(s, c, Vector3(r.x, 0, 0), Vector3(0, r.y, 0), Vector3(0, 0, r.z), col, 0.0, n)


static func _legs(s: Shaped.Soup, x: float, z: float, h: float, col: Color, w := 0.07) -> void:
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			_b(s, Vector3(a * x, h * 0.5, b * z), Vector3(w, h, w), col)


static func _jug(s: Shaped.Soup, c: Vector3, r: float, h: float, col: Color) -> void:
	Shaped.lathe(s, c, Vector3.UP, [[r * 0.62, 0.0], [r, h * 0.38], [r * 0.86, h * 0.62], [r * 0.52, h * 0.82], [r * 0.66, h]], col, 0.0, 9)


static func _plate(s: Shaped.Soup, c: Vector3, r: float, col: Color) -> void:
	Shaped.lathe(s, c, Vector3(0, 0.25, -1).normalized(), [[r * 0.55, -0.010], [r, 0.004], [r, 0.012], [r * 0.6, 0.004]], col, 0.0, 10)


## Матрас, подушка в изголовье и одеяло. top - верх постели.
static func _bedding(s: Shaped.Soup, w: float, l: float, top: float, quilt: Color, pillows := 1) -> void:
	_b(s, Vector3(0, top - 0.06, 0), Vector3(w - 0.06, 0.12, l - 0.08), LINEN, 0.0)
	_b(s, Vector3(0, top - 0.035, l * 0.14), Vector3(w + 0.01, 0.13, l * 0.68), quilt, 0.0)
	_b(s, Vector3(0, top + 0.004, -l * 0.17), Vector3(w + 0.02, 0.09, 0.13), LINEN, 0.0)
	for i in pillows:
		var x := (i - (pillows - 1) * 0.5) * w * 0.46
		_egg(s, Vector3(x, top + 0.03, -l * 0.5 + 0.24), Vector3(w * (0.36 if pillows == 1 else 0.24), 0.075, 0.16), Color("fbf4e4"), 10)


## Кожух над огнём, сужается кверху: rows - [высота, z, ширина, глубина]. box 1 - круглый, 0.45 - с мягкими углами.
static func _hood(s: Shaped.Soup, rows: Array, col: Color, box: float) -> void:
	var p := PackedVector3Array()
	var x := []
	var z := []
	for q: Array in rows:
		p.append(Vector3(0, q[0], q[1]))
		x.append(Vector3(float(q[2]) * 0.5, 0, 0))
		z.append(Vector3(0, 0, float(q[3]) * 0.5))
	Shaped.tube(s, p, x, z, col, 0.0, 14, box, 0.0)


## Складки ткани от a до b, вниз на h.
static func _drape(s: Shaped.Soup, a: Vector3, b: Vector3, h: float, col: Color, n := 4) -> void:
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		var r := a.distance_to(b) / n * 0.62
		Shaped.lathe(s, p - Vector3(0, h, 0), Vector3.UP, [[r * 1.05, 0.0], [r * 0.95, h * 0.45], [r * 0.7, h]], col, 0.0, 6)


static func make(s: Shaped.Soup, id: String) -> void:
	var kind := base(id)
	var no := int(id.substr(kind.length())) if id != kind else 0
	var hue := CLOTH[no % CLOTH.size()]
	var e := size(id)
	match kind:
		"lavka":
			_b(s, Vector3(0, 0.33, 0), Vector3(e.x, 0.07, e.z), PINE)
			for z: float in [-0.8, 0.8]:
				_b(s, Vector3(0, 0.15, z), Vector3(e.x - 0.10, 0.30, 0.08), OAK)
			_bedding(s, e.x, e.z, e.y, hue)
		"cot":
			_legs(s, e.x * 0.5 - 0.04, e.z * 0.5 - 0.04, 0.46, OAK, 0.08)
			for x: float in [-1.0, 1.0]:
				_b(s, Vector3(x * (e.x * 0.5 - 0.03), 0.28, 0), Vector3(0.06, 0.14, e.z), PINE)
			_b(s, Vector3(0, 0.56, -e.z * 0.5 + 0.03), Vector3(e.x, 0.42, 0.06), PINE)
			_b(s, Vector3(0, 0.36, e.z * 0.5 - 0.03), Vector3(e.x, 0.24, 0.06), PINE)
			_bedding(s, e.x - 0.08, e.z - 0.10, e.y, hue)
		"boxbed":
			# Короб: стенки в головах и ногах, верх с карнизом, занавеска сдвинута к ногам. Бока открыты: к какой стене станет, заранее не знаем.
			var top := 1.96
			_b(s, Vector3(0, 0.21, 0), Vector3(e.x, 0.42, e.z), OAK)
			for z: float in [-1.0, 1.0]:
				_b(s, Vector3(0, top * 0.5, z * (e.z * 0.5 - 0.03)), Vector3(e.x, top, 0.06), OAK)
			_b(s, Vector3(0, top, 0), Vector3(e.x + 0.04, 0.08, e.z + 0.04), DARK)
			_bedding(s, e.x - 0.10, e.z - 0.12, e.y, hue)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * (e.x * 0.5 - 0.02), top - 0.12, 0), Vector3(0.05, 0.16, e.z), OAK)
				_drape(s, Vector3(a * (e.x * 0.5 - 0.05), top - 0.18, e.z * 0.5 - 0.10), Vector3(a * (e.x * 0.5 - 0.05), top - 0.18, e.z * 0.5 - 0.46), 1.24, CLOTH[(no + 1) % 5], 3)
		"canopy":
			var top := 2.06
			for a: float in [-1.0, 1.0]:
				var x := a * (e.x * 0.5 - 0.05)
				for b: float in [-1.0, 1.0]:
					Shaped.lathe(s, Vector3(x, 0, b * (e.z * 0.5 - 0.05)), Vector3.UP, [[0.05, 0.0], [0.05, 0.55], [0.032, 0.62], [0.05, 0.86], [0.030, 1.10], [0.034, top]], DARK, 12.0, 8)
				_b(s, Vector3(x, 0.32, 0), Vector3(0.07, 0.18, e.z - 0.1), DARK)
				_b(s, Vector3(x, top - 0.05, 0), Vector3(0.07, 0.20, e.z), hue, 0.0)
				_drape(s, Vector3(x, top - 0.1, -e.z * 0.5 + 0.06), Vector3(x, top - 0.1, -e.z * 0.5 + 0.40), 1.52, hue, 3)
				_drape(s, Vector3(x, top - 0.1, e.z * 0.5 - 0.06), Vector3(x, top - 0.1, e.z * 0.5 - 0.24), 1.52, hue, 2)
			_b(s, Vector3(0, 0.80, -e.z * 0.5 + 0.05), Vector3(e.x - 0.1, 0.70, 0.06), DARK)
			_b(s, Vector3(0, 0.32, e.z * 0.5 - 0.05), Vector3(e.x - 0.1, 0.22, 0.06), DARK)
			_b(s, Vector3(0, top - 0.05, e.z * 0.5 - 0.02), Vector3(e.x, 0.20, 0.06), hue, 0.0)
			_b(s, Vector3(0, top + 0.03, 0), Vector3(e.x + 0.02, 0.05, e.z + 0.02), hue * 0.92, 0.0)
			_bedding(s, e.x - 0.14, e.z - 0.12, e.y, CLOTH[(no + 2) % 5], 2)
		"ledge":
			_b(s, Vector3(0, 0.21, 0), Vector3(e.x, 0.42, e.z), LIME, 0.0)
			_b(s, Vector3(0, 0.43, 0), Vector3(e.x + 0.03, 0.05, e.z + 0.03), CLAY, 0.0)
			_bedding(s, e.x - 0.04, e.z - 0.06, e.y, hue)
		"mat":
			_b(s, Vector3(0, 0.025, 0), Vector3(e.x, 0.05, e.z), STRAW, 0.0)
			for i in 5:
				_b(s, Vector3(0, 0.052, (i - 2) * 0.36), Vector3(e.x, 0.016, 0.04), hue, 0.0)
			_b(s, Vector3(0, 0.065, 0.34), Vector3(e.x - 0.06, 0.06, 1.05), hue.lerp(LINEN, 0.35), 0.0)
			_egg(s, Vector3(0, 0.10, -0.72), Vector3(0.22, 0.065, 0.11), LINEN)
		"hides":
			_egg(s, Vector3(0, 0.035, 0), Vector3(0.44, 0.045, 0.94), Color("8a6a4c"), 12)
			_egg(s, Vector3(0.02, 0.085, 0.22), Vector3(0.41, 0.055, 0.66), Color("d9ccb4"), 12)
			_egg(s, Vector3(0, 0.12, -0.70), Vector3(0.24, 0.07, 0.13), Color("a4764f"))
		"stool":
			Shaped.lathe(s, Vector3(0, 0.40, 0), Vector3.UP, [[0.15, 0.0], [0.185, 0.02], [0.185, 0.05], [0.15, 0.065]], PINE, 12.0, 12)
			for i in 3:
				var a := i * TAU / 3.0 + 0.5
				var d := Vector3(cos(a), 0, sin(a))
				Props.bar(s, d * 0.10 + Vector3(0, 0.41, 0), d * 0.16, 0.024, 0.024, OAK, 12.0)
		"ladderback":
			_b(s, Vector3(0, 0.45, 0), Vector3(e.x - 0.02, 0.05, e.z - 0.02), STRAW, 0.0)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.19, 0.23, -0.19), Vector3(0.045, 0.46, 0.045), OAK)
				_b(s, Vector3(a * 0.19, 0.48, 0.19), Vector3(0.045, 0.96, 0.045), OAK)
				_b(s, Vector3(a * 0.19, 0.20, 0), Vector3(0.03, 0.03, 0.36), OAK)
			for y: float in [0.62, 0.76, 0.89]:
				_b(s, Vector3(0, y, 0.19), Vector3(0.36, 0.06, 0.03), PINE)
			_b(s, Vector3(0, 0.22, -0.19), Vector3(0.36, 0.03, 0.03), OAK)
		"armchair":
			_legs(s, 0.26, 0.24, 0.42, DARK, 0.06)
			_b(s, Vector3(0, 0.40, 0), Vector3(0.58, 0.12, 0.54), hue, 0.0)
			_b(s, Vector3(0, 0.76, 0.25), Vector3(0.56, 0.56, 0.09), hue, 0.0)
			_b(s, Vector3(0, 1.05, 0.26), Vector3(0.60, 0.06, 0.08), DARK)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.29, 0.66, -0.01), Vector3(0.07, 0.05, 0.52), DARK)
				_b(s, Vector3(a * 0.29, 0.54, -0.23), Vector3(0.05, 0.24, 0.05), DARK)
				_b(s, Vector3(a * 0.29, 0.75, 0.26), Vector3(0.05, 0.62, 0.05), DARK)
		"settle":
			_b(s, Vector3(0, 0.43, -0.02), Vector3(e.x, 0.05, 0.42), PINE)
			_b(s, Vector3(0, 0.21, 0.10), Vector3(e.x - 0.06, 0.38, 0.04), OAK)
			for i in 4:
				_b(s, Vector3((i - 1.5) * 0.34, 0.80, 0.19), Vector3(0.32, 0.70, 0.04), PINE if i % 2 else PALE)
			_b(s, Vector3(0, 1.13, 0.19), Vector3(e.x, 0.06, 0.08), OAK)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * (e.x * 0.5 - 0.02), 0.32, 0), Vector3(0.05, 0.64, 0.42), OAK)
				_egg(s, Vector3(a * (e.x * 0.5 - 0.02), 0.66, -0.12), Vector3(0.04, 0.05, 0.10), OAK)
		"wallbench":
			_b(s, Vector3(0, 0.43, 0), Vector3(e.x, 0.07, e.z), PINE)
			for a: float in [-0.52, 0.52]:
				_b(s, Vector3(a, 0.20, 0), Vector3(0.07, 0.40, e.z - 0.08), OAK)
			_b(s, Vector3(0, 0.36, -e.z * 0.5 + 0.03), Vector3(e.x - 0.04, 0.07, 0.03), PALE)
		"pew":
			_b(s, Vector3(0, 0.43, -0.03), Vector3(e.x, 0.05, 0.38), OAK)
			_b(s, Vector3(0, 0.74, 0.20), Vector3(e.x, 0.36, 0.05), OAK)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * (e.x * 0.5 - 0.03), 0.47, 0), Vector3(0.06, 0.94, 0.46), DARK)
		"trestle", "guardtable":
			_b(s, Vector3(0, 0.73, 0), Vector3(e.x, 0.06, e.z), PINE if kind == "trestle" else OAK)
			for a: float in [-1.0, 1.0]:
				for b: float in [-1.0, 1.0]:
					Props.bar(s, Vector3(a * e.x * 0.34, 0.0, b * e.z * 0.40), Vector3(a * e.x * 0.34, 0.70, b * -e.z * 0.26), 0.035, 0.035, OAK, 12.0)
			_b(s, Vector3(0, 0.34, 0), Vector3(e.x * 0.70, 0.07, 0.05), OAK)
			if kind == "trestle":
				_supper(s, e.y, no)
			else:
				_jug(s, Vector3(0.42, 0.76, 0.12), 0.08, 0.20, PEWTER)
				for i in 4:
					_b(s, Vector3(-0.1 + i * 0.09, 0.765, -0.1 + (i % 2) * 0.12), Vector3(0.07, 0.008, 0.10), LINEN if i % 2 else hue, 0.0)
		"joined":
			_b(s, Vector3(0, 0.75, 0), Vector3(e.x, 0.06, e.z), OAK)
			for a: float in [-1.0, 1.0]:
				for b: float in [-1.0, 1.0]:
					Shaped.lathe(s, Vector3(a * (e.x * 0.5 - 0.10), 0, b * (e.z * 0.5 - 0.10)), Vector3.UP, [[0.045, 0.0], [0.045, 0.14], [0.030, 0.20], [0.062, 0.38], [0.030, 0.56], [0.045, 0.60], [0.045, 0.73]], DARK, 12.0, 8)
				_b(s, Vector3(a * (e.x * 0.5 - 0.10), 0.09, 0), Vector3(0.05, 0.05, e.z - 0.2), DARK)
			_b(s, Vector3(0, 0.66, 0), Vector3(e.x - 0.14, 0.11, e.z - 0.14), OAK * 0.95)
			_b(s, Vector3(0, 0.785, 0), Vector3(e.x * 0.62, 0.012, e.z + 0.01), hue, 0.0)
			_supper(s, e.y + 0.01, no + 1)
		"lowtable":
			_b(s, Vector3(0, 0.31, 0), Vector3(e.x, 0.05, e.z), PINE)
			_legs(s, 0.36, 0.26, 0.29, OAK, 0.07)
			_supper(s, e.y, no)
		"desk":
			_b(s, Vector3(0, 0.77, 0), Vector3(e.x, 0.06, e.z), OAK)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.42, 0.40, 0.03), Vector3(0.30, 0.70, 0.56), OAK)
				for y: float in [0.24, 0.42, 0.60]:
					_b(s, Vector3(a * 0.42, y, -0.26), Vector3(0.26, 0.15, 0.03), PINE)
					_egg(s, Vector3(a * 0.42, y, -0.29), Vector3(0.02, 0.02, 0.02), BRASS, 6)
			# Раскрытая счётная книга, чернильница с пером, столбики монет.
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.095 - 0.05, 0.815, -0.06), Vector3(0.18, 0.024, 0.26), LINEN, 0.0)
			_b(s, Vector3(-0.05, 0.804, -0.06), Vector3(0.40, 0.012, 0.29), hue, 0.0)
			_jug(s, Vector3(0.24, 0.80, 0.06), 0.035, 0.06, Color("2f3440"))
			Props.bar(s, Vector3(0.24, 0.84, 0.06), Vector3(0.31, 1.00, 0.10), 0.018, 0.004, LINEN)
			for i in 3:
				Shaped.lathe(s, Vector3(0.40 + i * 0.05, 0.80, -0.12 + (i % 2) * 0.05), Vector3.UP, [[0.018, 0.0], [0.018, 0.03 + i * 0.012]], BRASS, 16.0, 8)
			_b(s, Vector3(-0.44, 0.84, 0.16), Vector3(0.20, 0.08, 0.26), CLOTH[(no + 3) % 5], 0.0)
			_b(s, Vector3(-0.44, 0.90, 0.15), Vector3(0.18, 0.05, 0.24), CLOTH[(no + 1) % 5], 0.0)
		"altar":
			_b(s, Vector3(0, 0.46, 0), Vector3(e.x - 0.06, 0.92, e.z - 0.06), STONE, 0.0)
			_b(s, Vector3(0, 0.95, 0), Vector3(e.x, 0.06, e.z), LINEN, 0.0)
			_b(s, Vector3(0, 0.70, -e.z * 0.5 + 0.01), Vector3(0.62, 0.52, 0.03), hue, 0.0)
			_b(s, Vector3(0, 1.00, 0), Vector3(0.36, 0.05, 0.26), DARK, 0.0)
			_b(s, Vector3(0, 1.035, 0), Vector3(0.33, 0.02, 0.24), LINEN, 0.0)
		"coffer", "strongbox":
			var col := OAK if kind == "coffer" else DARK
			_b(s, Vector3(0, 0.21, 0), Vector3(e.x, 0.36, e.z), col)
			_b(s, Vector3(0, 0.44, 0), Vector3(e.x + 0.02, 0.12, e.z + 0.02), col.lerp(PINE, 0.35))
			for a: float in [-0.36, 0.36]:
				_b(s, Vector3(a * e.x, 0.27, 0), Vector3(0.06, 0.46, e.z + 0.05), Shaped.IRON, 16.0)
			_b(s, Vector3(0, 0.36, -e.z * 0.5 - 0.015), Vector3(0.10, 0.13, 0.03), BRASS, 16.0)
			if kind == "coffer":
				for a: float in [-0.17, 0.17]:
					_egg(s, Vector3(a, 0.20, -e.z * 0.5 - 0.004), Vector3(0.09, 0.10, 0.02), hue)
		"cupboard":
			# Поставец: внизу дверцы, вверху открытые полки с посудой.
			_b(s, Vector3(0, 0.40, 0), Vector3(e.x, 0.80, e.z), OAK)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.24, 0.40, -e.z * 0.5), Vector3(0.40, 0.62, 0.04), PINE)
				_egg(s, Vector3(a * 0.07, 0.44, -e.z * 0.5 - 0.03), Vector3(0.022, 0.022, 0.022), BRASS, 6)
				_b(s, Vector3(a * (e.x * 0.5 - 0.03), 1.24, 0.08), Vector3(0.05, 0.90, 0.28), OAK)
			_b(s, Vector3(0, 1.24, e.z * 0.5 - 0.03), Vector3(e.x - 0.06, 0.88, 0.04), OAK * 0.86)
			_b(s, Vector3(0, 0.82, 0), Vector3(e.x + 0.04, 0.05, e.z + 0.03), DARK)
			_b(s, Vector3(0, 1.24, 0.08), Vector3(e.x - 0.06, 0.04, 0.26), OAK)
			_b(s, Vector3(0, 1.69, 0.07), Vector3(e.x + 0.06, 0.06, 0.34), DARK)
			_crockery(s, 0.845, 0.08, e.x - 0.2, no)
			_crockery(s, 1.262, 0.08, e.x - 0.2, no + 1)
		"dishes":
			for y: float in [0.05, 0.42]:
				_b(s, Vector3(0, y, 0), Vector3(e.x, 0.04, e.z), PINE)
				_b(s, Vector3(0, y + 0.07, -e.z * 0.5 + 0.02), Vector3(e.x, 0.02, 0.02), OAK)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * (e.x * 0.5 - 0.02), 0.36, 0.02), Vector3(0.04, 0.72, 0.18), OAK)
			_crockery(s, 0.07, 0.01, e.x - 0.18, no)
			_crockery(s, 0.44, 0.01, e.x - 0.18, no + 1)
		"kast":
			_b(s, Vector3(0, 1.00, 0.02), Vector3(e.x - 0.06, 1.72, e.z - 0.06), OAK)
			_b(s, Vector3(0, 0.09, 0), Vector3(e.x, 0.18, e.z), DARK)
			_b(s, Vector3(0, 1.90, 0), Vector3(e.x + 0.06, 0.12, e.z + 0.05), DARK)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.31, 1.02, -e.z * 0.5 + 0.02), Vector3(0.52, 1.52, 0.05), OAK.lerp(PINE, 0.4))
				for y: float in [0.66, 1.38]:
					_b(s, Vector3(a * 0.31, y, -e.z * 0.5 - 0.015), Vector3(0.34, 0.50, 0.04), OAK)
				_b(s, Vector3(a * (e.x * 0.5 - 0.06), 1.02, -e.z * 0.5 + 0.01), Vector3(0.09, 1.60, 0.06), DARK)
				_egg(s, Vector3(a * 0.09, 1.02, -e.z * 0.5 - 0.03), Vector3(0.025, 0.035, 0.025), BRASS, 6)
		"books":
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * (e.x * 0.5 - 0.03), 0.95, 0), Vector3(0.05, 1.90, e.z), OAK)
			_b(s, Vector3(0, 0.95, e.z * 0.5 - 0.02), Vector3(e.x - 0.06, 1.86, 0.03), DARK)
			for i in 5:
				var y := 0.05 + i * 0.45
				_b(s, Vector3(0, y, 0), Vector3(e.x, 0.05, e.z), OAK)
				if i == 4:
					break
				var x := -e.x * 0.5 + 0.10
				var k := 0
				while x < e.x * 0.5 - 0.12:
					var w := 0.045 + 0.018 * float((k * 7 + i * 3 + no) % 3)
					var h := 0.24 + 0.03 * float((k * 5 + i) % 4)
					if (k + i * 2 + no) % 9 != 8:
						_b(s, Vector3(x + w * 0.5, y + 0.03 + h * 0.5, 0.0), Vector3(w, h, 0.20), CLOTH[(k + i) % 5].lerp(DARK, 0.25), 0.0)
					x += w + 0.008
					k += 1
		"rackwares":
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * (e.x * 0.5 - 0.03), 0.90, 0), Vector3(0.06, 1.80, e.z), OAK)
			for i in 4:
				var y := 0.12 + i * 0.52
				_b(s, Vector3(0, y, 0), Vector3(e.x, 0.05, e.z), PINE)
				if i < 3:
					for j in 4:
						var x := (j - 1.5) * 0.36
						match (i * 3 + j + no) % 4:
							0:
								_egg(s, Vector3(x, y + 0.13, 0), Vector3(0.13, 0.12, 0.13), Color("d8b98a"))
							1:
								_jug(s, Vector3(x, y + 0.03, 0), 0.10, 0.28, CLAY)
							2:
								_b(s, Vector3(x, y + 0.13, 0), Vector3(0.26, 0.20, 0.26), PALE)
							_:
								for r in 2:
									_b(s, Vector3(x, y + 0.075 + r * 0.09, 0), Vector3(0.26, 0.085, 0.28), CLOTH[(i + r + no) % 5], 0.0)
		"jars":
			for q: Array in [[-0.22, 0.02, 0.19, 0.62], [0.17, 0.05, 0.17, 0.50], [0.02, -0.14, 0.09, 0.24]]:
				_jug(s, Vector3(q[0], 0, q[1]), q[2], q[3], CLAY if float(q[3]) > 0.55 else Color("8f5a40"))
				_egg(s, Vector3(q[0], q[3], q[1]), Vector3(float(q[2]) * 0.6, 0.03, float(q[2]) * 0.6), LINEN)
		"sacks":
			for q: Array in [[-0.24, 0.10, 0.24, 0.60], [0.22, 0.10, 0.23, 0.52], [0.0, -0.16, 0.20, 0.40]]:
				_egg(s, Vector3(q[0], float(q[3]) * 0.42, q[1]), Vector3(q[2], float(q[3]) * 0.46, float(q[2]) * 0.85), Color("d3b487"), 10)
				_egg(s, Vector3(q[0], float(q[3]) * 0.92, q[1]), Vector3(0.09, 0.08, 0.08), Color("d3b487"))
				Props.hoop(s, Vector3(q[0], float(q[3]) * 0.84, q[1]), Vector3.UP, 0.055, 0.014, Shaped.ROPE, 0.0, 8)
		"tub":
			Shaped.lathe(s, Vector3.ZERO, Vector3.UP, [[0.25, 0.0], [0.31, 0.46], [0.31, 0.48], [0.27, 0.48], [0.25, 0.40]], PINE, 12.0, 14)
			Shaped.lathe(s, Vector3(0, 0.38, 0), Vector3.UP, [[0.27, 0.0], [0.27, 0.02]], Color("7fb7c4"), 0.0, 14)
			for y: float in [0.10, 0.36]:
				Props.hoop(s, Vector3(0, y, 0), Vector3.UP, 0.262 + y * 0.13, 0.016, Shaped.IRON, 16.0, 14)
		"cradle":
			# Люлька на полозьях: стоит у кровати, качают ногой.
			for z: float in [-0.30, 0.30]:
				var p := PackedVector3Array()
				for i in 7:
					var a := (i - 3) * 0.28
					p.append(Vector3(sin(a) * 0.30, 0.33 - cos(a) * 0.30, z))
				Props.cord(s, p, 0.026, OAK, 12.0)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.19, 0.27, 0), Vector3(0.04, 0.26, 0.84), PINE)
			_b(s, Vector3(0, 0.38, -0.42), Vector3(0.40, 0.50, 0.04), PINE)
			_b(s, Vector3(0, 0.28, 0.42), Vector3(0.40, 0.28, 0.04), PINE)
			_b(s, Vector3(0, 0.62, -0.28), Vector3(0.40, 0.04, 0.30), OAK)
			_b(s, Vector3(0, 0.16, 0), Vector3(0.36, 0.04, 0.80), OAK)
			_b(s, Vector3(0, 0.32, 0.10), Vector3(0.36, 0.14, 0.58), hue, 0.0)
			_egg(s, Vector3(0, 0.34, -0.28), Vector3(0.14, 0.06, 0.10), LINEN)
		"spinning":
			_b(s, Vector3(0, 0.36, 0.10), Vector3(0.14, 0.06, 0.60), PINE)
			for q: Vector3 in [Vector3(-0.14, 0, -0.10), Vector3(0.14, 0, -0.10), Vector3(0, 0, 0.36)]:
				Props.bar(s, Vector3(q.x * 0.4, 0.35, q.z * 0.8 + 0.04), q, 0.022, 0.022, OAK, 12.0)
			Props.hoop(s, Vector3(0, 0.62, -0.10), Vector3.RIGHT, 0.26, 0.028, OAK, 12.0, 18)
			for i in 4:
				var a := i * PI / 4.0
				var d := Vector3(0, cos(a), sin(a)) * 0.25
				Props.bar(s, Vector3(0, 0.62, -0.10) - d, Vector3(0, 0.62, -0.10) + d, 0.010, 0.010, PALE, 12.0)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.05, 0.50, -0.10), Vector3(0.03, 0.30, 0.03), OAK)
			_b(s, Vector3(0, 0.66, 0.32), Vector3(0.03, 0.62, 0.03), OAK)
			_egg(s, Vector3(0, 0.90, 0.32), Vector3(0.09, 0.12, 0.09), LINEN)
		"clock":
			_b(s, Vector3(0, 0.22, 0), Vector3(0.42, 0.44, 0.28), DARK)
			_b(s, Vector3(0, 0.92, 0), Vector3(0.30, 1.00, 0.22), OAK)
			_b(s, Vector3(0, 1.66, 0), Vector3(0.44, 0.50, 0.30), DARK)
			_b(s, Vector3(0, 1.96, 0), Vector3(0.36, 0.10, 0.26), OAK)
			Shaped.lathe(s, Vector3(0, 1.66, -0.155), Vector3(0, 0, -1), [[0.15, 0.004], [0.165, 0.016], [0.18, 0.0]], LINEN, 0.0, 16)
			Props.bar(s, Vector3(0, 1.66, -0.175), Vector3(0, 1.76, -0.175), 0.010, 0.005, DARK)
			Props.bar(s, Vector3(0, 1.66, -0.175), Vector3(0.07, 1.63, -0.175), 0.010, 0.005, DARK)
			Shaped.lathe(s, Vector3(0, 0.80, -0.112), Vector3(0, 0, -1), [[0.07, 0.008], [0.08, 0.0]], BRASS, 16.0, 12)
		"washstand":
			_legs(s, 0.22, 0.15, 0.74, OAK, 0.05)
			_b(s, Vector3(0, 0.75, 0), Vector3(e.x, 0.05, e.z), PINE)
			_b(s, Vector3(0, 0.24, 0), Vector3(e.x - 0.08, 0.04, e.z - 0.08), PINE)
			Shaped.lathe(s, Vector3(-0.06, 0.775, 0), Vector3.UP, [[0.08, 0.0], [0.17, 0.09], [0.18, 0.09], [0.15, 0.05]], Color("eef0ea"), 0.0, 12)
			_jug(s, Vector3(0.18, 0.775, 0.05), 0.07, 0.18, Color("eef0ea"))
			_b(s, Vector3(0, 0.40, -0.18), Vector3(0.26, 0.30, 0.02), LINEN, 0.0)
		"netrack":
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.60, 0.75, 0), Vector3(0.06, 1.50, 0.06), OAK)
				_b(s, Vector3(a * 0.60, 0.03, 0), Vector3(0.07, 0.06, 0.24), OAK)
			_b(s, Vector3(0, 1.44, 0), Vector3(1.26, 0.06, 0.06), OAK)
			_mesh_net(s, Vector3(0, 1.42, 0), 1.10, 1.10)
		"firewood":
			for r in 3:
				for i in 6 - r % 2:
					var x := (i - (5.0 - r % 2) * 0.5) * 0.14
					Props.bar(s, Vector3(x, 0.08 + r * 0.14, -0.20), Vector3(x, 0.08 + r * 0.14, 0.20), 0.066, 0.064, Shaped.BARK if (i + r) % 3 else PALE, 12.0)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.43, 0.31, 0), Vector3(0.05, 0.62, 0.05), OAK)
		"mantel":
			# Камин: портал, полка, над ней кожух до потолка. Сам огонь (Fire) горит перед задней стенкой.
			var side := STONE if no % 2 == 0 else CLAY
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.63, 0.55, -0.32), Vector3(0.24, 1.10, 0.84), side, 0.0)
			_b(s, Vector3(0, 0.55, 0.05), Vector3(1.10, 1.10, 0.08), Color("4b3a34"), 0.0)
			_b(s, Vector3(0, 1.14, -0.33), Vector3(1.56, 0.12, 0.92), DARK)
			_hood(s, [[1.18, -0.30, 1.46, 0.80], [1.34, -0.30, 1.42, 0.76], [1.70, -0.20, 1.14, 0.56], [2.26, -0.10, 0.92, 0.38]], LIME, 0.45)
			_b(s, Vector3(0, 0.02, -0.42), Vector3(1.46, 0.05, 1.02), CLAY, 0.0)
			_jug(s, Vector3(-0.48, 1.20, -0.66), 0.06, 0.18, Color("e9efe9"))
			_b(s, Vector3(0.44, 1.23, -0.66), Vector3(0.14, 0.07, 0.09), BRASS, 16.0)
		"corner":
			# Глинобитный очаг: округлое устье, колпак сужается к потолку.
			for a: float in [-1.0, 1.0]:
				_egg(s, Vector3(a * 0.62, 0.46, -0.30), Vector3(0.13, 0.52, 0.42), LIME, 12)
			_hood(s, [[0.84, -0.28, 1.36, 0.80], [0.98, -0.28, 1.46, 0.92], [1.22, -0.25, 1.30, 0.80], [1.60, -0.17, 0.96, 0.56], [2.26, -0.08, 0.66, 0.38]], LIME, 1.0)
			_b(s, Vector3(0, 0.50, 0.04), Vector3(1.16, 1.00, 0.06), Color("5a4038"), 0.0)
			_b(s, Vector3(0, 0.02, -0.40), Vector3(1.36, 0.05, 0.96), CLAY, 0.0)
		"tray":
			# Глиняный под в деревянной раме: на полу из жердей огонь без него не разводят.
			_b(s, Vector3(0, 0.06, 0), Vector3(e.x - 0.10, 0.12, e.z - 0.10), CLAY, 0.0)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(0, 0.07, a * (e.z * 0.5 - 0.04)), Vector3(e.x, 0.14, 0.08), OAK)
				_b(s, Vector3(a * (e.x * 0.5 - 0.04), 0.07, 0), Vector3(0.08, 0.14, e.z), OAK)
		"forge":
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.62, 0.42, -0.42), Vector3(0.16, 0.84, 0.92), CLAY, 0.0)
				_b(s, Vector3(a * 0.62, 1.10, -0.70), Vector3(0.05, 0.60, 0.05), Shaped.IRON, 16.0)
			_b(s, Vector3(0, 0.55, 0.08), Vector3(1.40, 1.10, 0.14), CLAY * 0.9, 0.0)
			_hood(s, [[1.32, -0.32, 1.42, 0.94], [1.48, -0.32, 1.40, 0.92], [1.82, -0.18, 0.96, 0.60], [2.26, -0.06, 0.66, 0.40]], LIME.lerp(Color("6b5b50"), 0.35), 0.45)
		"quench":
			_b(s, Vector3(0, 0.23, 0), Vector3(e.x, 0.46, e.z), OAK)
			_b(s, Vector3(0, 0.47, 0), Vector3(e.x - 0.12, 0.02, e.z - 0.12), Color("7fb7c4"), 0.0)
			for a: float in [-0.3, 0.3]:
				_b(s, Vector3(a, 0.24, 0), Vector3(0.05, 0.48, e.z + 0.03), Shaped.IRON, 16.0)
		"bellows":
			_legs(s, 0.22, 0.38, 0.60, OAK, 0.07)
			_b(s, Vector3(0, 0.62, 0.05), Vector3(0.50, 0.05, 0.90), PINE)
			_b(s, Vector3(0, 0.90, 0.08), Vector3(0.50, 0.05, 0.86), PINE)
			for y: float in [0.70, 0.77, 0.84]:
				_b(s, Vector3(0, y, 0.10), Vector3(0.46, 0.06, 0.80), Color("6b4632"), 0.0)
			Props.bar(s, Vector3(0, 0.66, -0.36), Vector3(0, 0.62, -0.55), 0.04, 0.04, Shaped.IRON, 16.0)
			_b(s, Vector3(0.20, 0.97, 0.30), Vector3(0.05, 0.05, 0.50), OAK)
		"lectern":
			_b(s, Vector3(0, 0.52, 0), Vector3(0.12, 1.00, 0.12), DARK)
			_b(s, Vector3(0, 0.04, 0), Vector3(0.50, 0.08, 0.42), DARK)
			Props.bar(s, Vector3(-0.27, 1.10, 0), Vector3(0.27, 1.10, 0), 0.20, 0.025, OAK, 12.0)
			_b(s, Vector3(0, 1.14, 0), Vector3(0.40, 0.03, 0.28), LINEN, 0.0)
		"guns":
			_b(s, Vector3(0, 0.08, 0), Vector3(e.x, 0.16, e.z), OAK)
			_b(s, Vector3(0, 1.06, 0.08), Vector3(e.x, 0.08, 0.08), OAK)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.52, 0.60, 0.09), Vector3(0.06, 1.20, 0.06), OAK)
			for i in 5:
				var x := (i - 2) * 0.19
				if i < 3:
					Props.bar(s, Vector3(x, 0.14, -0.05), Vector3(x, 0.50, 0.0), 0.040, 0.026, DARK, 12.0)
					Props.bar(s, Vector3(x, 0.48, 0.0), Vector3(x, 1.44, 0.05), 0.016, 0.016, Shaped.IRON, 16.0)
				else:
					Props.bar(s, Vector3(x, 0.14, -0.04), Vector3(x, 1.36, 0.05), 0.016, 0.016, PINE, 12.0)
					Props.bar(s, Vector3(x, 1.34, 0.05), Vector3(x, 1.50, 0.055), 0.030, 0.010, PEWTER, 16.0)
		"millstone":
			_legs(s, 0.36, 0.36, 0.34, OAK, 0.12)
			for y: float in [0.34, 0.52]:
				Shaped.lathe(s, Vector3(0, y, 0), Vector3.UP, [[0.50, 0.0], [0.52, 0.03], [0.52, 0.13], [0.49, 0.16]], STONE, 0.0, 18)
			_b(s, Vector3(0.36, 0.76, 0), Vector3(0.05, 0.20, 0.05), OAK)
		"curtain":
			Props.bar(s, Vector3(-e.x * 0.5, 0.025, 0), Vector3(e.x * 0.5, 0.025, 0), 0.016, 0.016, OAK, 12.0)
			for a: float in [-1.0, 1.0]:
				_drape(s, Vector3(a * (e.x * 0.5 - 0.02), 0.02, -0.01), Vector3(a * (e.x * 0.5 - 0.22), 0.02, -0.01), 1.00, hue if no < 5 else LINEN, 3)
				_egg(s, Vector3(a * e.x * 0.5, 0.025, 0), Vector3(0.03, 0.03, 0.03), BRASS, 6)
		"picture", "portrait":
			_frame(s, e, Color("7f9a92") if kind == "picture" else Color("5a4a3a"), DARK if no % 2 else BRASS * 0.9)
			if kind == "portrait":
				_egg(s, Vector3(0, 0.22, -0.012), Vector3(0.15, 0.12, 0.012), hue)
				_egg(s, Vector3(0, 0.33, -0.018), Vector3(0.09, 0.03, 0.012), LINEN)
				_egg(s, Vector3(0, 0.42, -0.020), Vector3(0.065, 0.085, 0.014), Color("e6b48c"))
				_egg(s, Vector3(0, 0.49, -0.018), Vector3(0.085, 0.05, 0.016), DARK)
			elif no % 3 == 0:
				_egg(s, Vector3(0, 0.13, -0.012), Vector3(0.24, 0.06, 0.010), Color("4f7f8a"))
				_b(s, Vector3(0.02, 0.21, -0.018), Vector3(0.22, 0.04, 0.012), DARK, 0.0)
				_egg(s, Vector3(-0.02, 0.30, -0.018), Vector3(0.07, 0.08, 0.010), LINEN)
				_egg(s, Vector3(0.10, 0.28, -0.018), Vector3(0.05, 0.06, 0.010), LINEN)
			elif no % 3 == 1:
				_egg(s, Vector3(-0.08, 0.14, -0.012), Vector3(0.18, 0.07, 0.010), Color("5f7a46"))
				_egg(s, Vector3(0.12, 0.15, -0.013), Vector3(0.13, 0.08, 0.010), Color("4d6a3e"))
				_egg(s, Vector3(0.14, 0.36, -0.012), Vector3(0.05, 0.05, 0.010), Color("f3cf7a"))
			else:
				for q: Array in [[-0.09, 0.20, "c94f3a"], [0.02, 0.18, "d9a441"], [0.11, 0.21, "7f9a56"], [0.0, 0.28, "a8432f"]]:
					_egg(s, Vector3(q[0], q[1], -0.018), Vector3(0.06, 0.06, 0.014), Color(str(q[2])))
		"mirror":
			_frame(s, e, Color("c9dde0"), BRASS)
			_egg(s, Vector3(0, e.y + 0.01, 0), Vector3(0.10, 0.05, 0.02), BRASS)
		"wallmap":
			_b(s, Vector3(0, e.y * 0.5, 0), Vector3(e.x - 0.04, e.y - 0.06, 0.02), Color("ecd8a8"), 0.0)
			for y: float in [0.02, e.y - 0.02]:
				_b(s, Vector3(0, y, 0), Vector3(e.x, 0.04, 0.04), DARK)
			for q: Array in [[-0.26, 0.46, 0.16, 0.13], [-0.18, 0.26, 0.09, 0.12], [0.12, 0.48, 0.18, 0.12], [0.24, 0.28, 0.12, 0.10], [0.02, 0.18, 0.05, 0.04]]:
				_egg(s, Vector3(q[0], q[1], -0.010), Vector3(q[2], q[3], 0.008), Color("9db068"))
			_egg(s, Vector3(0.40, 0.14, -0.012), Vector3(0.05, 0.05, 0.008), Color("c94f3a"))
		"net":
			_b(s, Vector3(0, e.y - 0.03, 0.02), Vector3(e.x, 0.05, 0.05), OAK)
			_mesh_net(s, Vector3(0, e.y - 0.04, 0), 1.16, 0.74)
			for i in 5:
				_egg(s, Vector3((i - 2) * 0.26, 0.12 + 0.05 * absf(i - 2.0), -0.03), Vector3(0.05, 0.05, 0.05), PALE if i % 2 else Color("c94f3a"))
		"tools":
			_b(s, Vector3(0, 0.55, 0.02), Vector3(e.x, 0.07, 0.04), OAK)
			for i in 5:
				var x := (i - 2) * 0.21
				_b(s, Vector3(x, 0.30, -0.01), Vector3(0.03, 0.46, 0.03), PINE)
				match (i + no) % 3:
					0:
						_b(s, Vector3(x, 0.10, -0.02), Vector3(0.14, 0.07, 0.05), Shaped.IRON, 16.0)
					1:
						_b(s, Vector3(x + 0.05, 0.12, -0.02), Vector3(0.12, 0.14, 0.02), PEWTER, 16.0)
					_:
						_b(s, Vector3(x, 0.10, -0.02), Vector3(0.05, 0.20, 0.02), PEWTER, 16.0)
		"herbs":
			_b(s, Vector3(0, 0.42, 0), Vector3(e.x, 0.03, 0.03), OAK)
			for i in 5:
				var x := (i - 2) * 0.20
				_b(s, Vector3(x, 0.34, 0), Vector3(0.02, 0.14, 0.02), Shaped.ROPE, 0.0)
				_egg(s, Vector3(x, 0.17, 0), Vector3(0.075, 0.14, 0.055), [Color("7f9a56"), Color("9a8fb0"), Color("b98a4a")][(i + no) % 3])
		"garlic":
			for i in 7:
				_egg(s, Vector3((i % 2 - 0.5) * 0.11, 0.08 + i * 0.075, -0.01), Vector3(0.065, 0.060, 0.055), LINEN if no % 2 == 0 else Color("d9a05a"))
		"towel":
			# Полочка в красном углу: вышитый рушник и крынка с колосьями.
			_b(s, Vector3(0, 0.30, 0), Vector3(e.x, 0.04, e.z), PINE)
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(a * 0.22, 0.12, -0.05), Vector3(0.14, 0.38, 0.02), LINEN, 0.0)
				_b(s, Vector3(a * 0.22, 0.03, -0.062), Vector3(0.14, 0.06, 0.012), CLOTH[0], 0.0)
				_b(s, Vector3(a * 0.22, -0.02, -0.062), Vector3(0.14, 0.025, 0.012), CLOTH[0], 0.0)
			_jug(s, Vector3(0, 0.32, 0), 0.055, 0.13, CLAY)
			for i in 5:
				Props.bar(s, Vector3(0, 0.42, 0), Vector3((i - 2) * 0.05, 0.60, (i % 2) * 0.03), 0.010, 0.010, STRAW)
		"pans":
			_b(s, Vector3(0, 0.49, 0.02), Vector3(e.x, 0.05, 0.04), Shaped.IRON, 16.0)
			for i in 3:
				var x := (i - 1) * 0.31
				var r := 0.10 + 0.02 * float(i)
				_b(s, Vector3(x, 0.38, 0), Vector3(0.025, 0.20, 0.02), Shaped.IRON, 16.0)
				Shaped.lathe(s, Vector3(x, 0.17, 0.0), Vector3(0, 0, -1), [[r * 0.8, -0.02], [r, 0.02], [r * 0.9, 0.03]], Color("b8683c") if i != 1 else Shaped.IRON, 16.0, 12)
		"spoons":
			_b(s, Vector3(0, 0.32, 0.01), Vector3(e.x, 0.06, 0.05), OAK)
			for i in 6:
				var x := (i - 2.5) * 0.11
				_b(s, Vector3(x, 0.20, -0.02), Vector3(0.016, 0.22, 0.012), PALE)
				_egg(s, Vector3(x, 0.07, -0.02), Vector3(0.030, 0.042, 0.014), PALE, 6)
		"pegs":
			_b(s, Vector3(0, 0.64, 0.05), Vector3(e.x, 0.08, 0.04), OAK)
			for i in 4:
				_b(s, Vector3((i - 1.5) * 0.24, 0.63, 0.0), Vector3(0.03, 0.03, 0.10), PINE)
			_drape(s, Vector3(-0.44, 0.62, 0), Vector3(-0.24, 0.62, 0), 0.62, hue, 2)
			_drape(s, Vector3(0.02, 0.62, 0), Vector3(0.20, 0.62, 0), 0.50, CLOTH[(no + 2) % 5], 2)
			_egg(s, Vector3(0.38, 0.58, -0.01), Vector3(0.12, 0.05, 0.07), STRAW)
			_egg(s, Vector3(0.38, 0.63, 0.0), Vector3(0.07, 0.06, 0.05), STRAW)
		"carpet", "runner", "matting":
			var ground := hue if kind != "matting" else STRAW
			_b(s, Vector3(0, 0.012, 0), Vector3(e.x, 0.022, e.z), ground, 0.0)
			var band := CLOTH[(no + 2) % 5].lerp(LINEN, 0.3) if kind != "matting" else STRAW * 0.88
			for a: float in [-1.0, 1.0]:
				_b(s, Vector3(0, 0.017, a * (e.z * 0.5 - 0.10)), Vector3(e.x - 0.12, 0.020, 0.06), band, 0.0)
				_b(s, Vector3(a * (e.x * 0.5 - 0.10), 0.017, 0), Vector3(0.06, 0.020, e.z - 0.14), band, 0.0)
				if kind != "matting":
					for i in 9:
						_b(s, Vector3(a * (e.x * 0.5 + 0.03), 0.008, (i - 4) * (e.z - 0.1) / 9.0), Vector3(0.06, 0.012, 0.03), LINEN, 0.0)
			if kind == "carpet":
				for i in 3:
					_egg(s, Vector3((i - 1) * 0.56, 0.020, 0), Vector3(0.20, 0.012, 0.30), LINEN.lerp(band, 0.3), 8)
					_egg(s, Vector3((i - 1) * 0.56, 0.024, 0), Vector3(0.10, 0.012, 0.16), ground, 8)
		"skins":
			_egg(s, Vector3(0, 0.012, 0), Vector3(0.62, 0.022, 0.44), Color("7a5a40"), 14)
			for a: float in [-1.0, 1.0]:
				for b: float in [-1.0, 1.0]:
					_egg(s, Vector3(a * 0.52, 0.010, b * 0.42), Vector3(0.20, 0.016, 0.14), Color("7a5a40"))
			_egg(s, Vector3(-0.72, 0.014, 0), Vector3(0.14, 0.022, 0.13), Color("6a4c36"))


static func _frame(s: Shaped.Soup, e: Vector3, inside: Color, rim: Color) -> void:
	_b(s, Vector3(0, e.y * 0.5, 0.005), Vector3(e.x - 0.08, e.y - 0.08, 0.03), inside, 0.0)
	for a: float in [-1.0, 1.0]:
		_b(s, Vector3(a * (e.x * 0.5 - 0.03), e.y * 0.5, 0), Vector3(0.06, e.y, 0.05), rim)
		_b(s, Vector3(0, e.y * 0.5 + a * (e.y * 0.5 - 0.03), 0), Vector3(e.x, 0.06, 0.05), rim)


## Чем накрыт стол: миски, каравай, кувшин, ложки.
static func _supper(s: Shaped.Soup, y: float, no: int) -> void:
	_egg(s, Vector3(-0.16, y + 0.045, 0.06), Vector3(0.13, 0.065, 0.10), Color("c98b47"), 10)
	_jug(s, Vector3(0.14, y, 0.10), 0.07, 0.20, CLAY if no % 2 == 0 else PEWTER)
	for q: Vector2 in [Vector2(0.28, -0.14), Vector2(-0.30, -0.16)]:
		Shaped.lathe(s, Vector3(q.x, y, q.y), Vector3.UP, [[0.04, 0.0], [0.085, 0.045], [0.075, 0.045], [0.04, 0.02]], PINE if no % 2 == 0 else PEWTER, 0.0, 10)
		Props.bar(s, Vector3(q.x + 0.12, y + 0.008, q.y - 0.05), Vector3(q.x + 0.12, y + 0.008, q.y + 0.07), 0.010, 0.006, PALE)


## Ряд посуды на полке: до пятого набора глина и дерево, дальше олово и белый фаянс.
static func _crockery(s: Shaped.Soup, y: float, z: float, w: float, no: int) -> void:
	var poor := no % 10 < 5
	for i in 4:
		var x := ((i + 0.5) / 4.0 - 0.5) * w
		match (i + no) % 3:
			0:
				_jug(s, Vector3(x, y, z), 0.070, 0.20, CLAY if poor else Color("e9efe9"))
			1:
				_plate(s, Vector3(x, y + 0.125, z + 0.03), 0.115, Color("b98a5a") if poor else PEWTER)
			_:
				Shaped.lathe(s, Vector3(x, y, z), Vector3.UP, [[0.05, 0.0], [0.095, 0.075], [0.085, 0.075], [0.05, 0.02]], PINE if poor else Color("8fb0bd"), 0.0, 10)


static func _mesh_net(s: Shaped.Soup, top: Vector3, w: float, h: float) -> void:
	for i in 8:
		var x := (i - 3.5) / 7.0 * w
		var deep := h * (1.0 - 0.28 * pow(absf(x) / w * 2.0, 2.0))
		Props.cord(s, PackedVector3Array([top + Vector3(x, 0, 0), top + Vector3(x * 0.92, -deep * 0.5, -0.05), top + Vector3(x * 0.80, -deep, -0.02)]), 0.009, Shaped.ROPE)
	for j in 5:
		var y := -h * (j + 1) / 5.5
		var k := 1.0 - 0.18 * (j + 1) / 5.0
		Props.cord(s, PackedVector3Array([top + Vector3(-w * 0.5 * k, y * 0.82, -0.03), top + Vector3(0, y, -0.055), top + Vector3(w * 0.5 * k, y * 0.82, -0.03)]), 0.009, Shaped.ROPE)
