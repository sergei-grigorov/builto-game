class_name CabinPlan
## Чертежи домов, которые строит отряд: избушка, барак, каменный и жилой дом. Стены и крыши берутся из чертежей деревни
## (Blueprint, Port), здесь они разложены по этапам, снизу вверх, и к ним добавлено то, что зависит от места: фундамент, ступени.
## Начало - середина пола, фасад смотрит в -z. Деталь: [предмет, место, размер, данные, этап, этаж, порядок].

const STAGES: Array[String] = ["mark", "base", "floor", "stairs", "wall", "roof", "fit", "porch", "cellar"]
static var STAGE: Dictionary = Lang.deep({"mark": "разметка", "base": "фундамент", "floor": "перекрытие", "stairs": "лестница", "wall": "стены", "roof": "крыша", "fit": "двери и окна", "porch": "крыльцо", "cellar": "погреб"})

## walls, roofs, floors - из чего и сколько этажей бывает, sizes - размеры, beds - спальных мест в одной комнате.
static var KINDS: Array[Dictionary] = Lang.rows([
	{"id": "hut", "n": "Избушка", "about": "Одна комната, печь и дверь на улицу", "walls": ["log", "plank", "block", "adobe", "brick"], "roofs": ["thatch", "shingle", "tiles", "flat"], "floors": 2, "low": 1, "beds": [2, 3, 4]},
	{"id": "barrack", "n": "Барак", "about": "Длинный дом: комнаты в ряд, у каждой своя дверь", "walls": ["log", "plank", "block", "adobe", "brick"], "roofs": ["thatch", "shingle", "tiles"], "floors": 1, "low": 1, "beds": [4, 4, 4]},
	{"id": "stone", "n": "Каменный дом", "about": "Толстые стены, лестница внутри, комната на каждом этаже", "walls": ["ashlar", "plaster", "timber"], "roofs": ["tiles", "shingle", "thatch"], "floors": 3, "low": 1, "beds": [4, 5, 6]},
	{"id": "flat", "n": "Жилой дом", "about": "На каждом этаже своя квартира, вход с галереи по лестнице", "walls": ["log", "block", "adobe", "brick"], "roofs": ["shingle", "thatch", "tiles"], "floors": 3, "low": 2, "beds": [4, 5, 6]},
])
static var WALLS: Dictionary = Lang.deep({"log": "Брёвна", "plank": "Доски", "block": "Камень", "adobe": "Глина", "brick": "Кирпич", "ashlar": "Тёсаный камень", "plaster": "Камень под штукатуркой", "timber": "Камень и брус"})
static var ROOFS: Dictionary = Lang.deep({"thatch": "Солома", "shingle": "Дранка", "tiles": "Черепица", "flat": "Плоская"})
static var SIZES: Array[String] = Lang.list(["Малый", "Средний", "Большой"])

const HUT: Array[Vector3] = [Vector3(4.6, 2.4, 4.2), Vector3(5.2, 2.4, 4.4), Vector3(6.2, 2.4, 5.0)]
const FLAT: Array[Vector3] = [Vector3(6.0, 0, 4.6), Vector3(6.8, 0, 5.2), Vector3(7.6, 0, 5.8)]
const STONE: Array[Vector3] = [Vector3(6.0, 0, 5.4), Vector3(6.6, 0, 6.0), Vector3(7.6, 0, 6.4)]
const BAY := 3.9  # ширина комнаты барака
const DEEP := 4.6  # и её глубина
const PLANK := 0.10  # толщина дощатой стены
const FULL := 2.8  # от пола до пола в каменном доме
const RIM := 0.24  # на сколько фундамент шире осей стен
const TREAD := 0.36  # глубина ступени крыльца
## Обстановку ставят отдельным приказом.
const MOVABLE: Array[String] = ["bed", "bedroll", "table", "chair", "bench", "candle", "candlestick", "sconce", "rug", "shelf", "chest", "barrel", "lamp", "lamp_tin", "lamp_dish", "lantern_wall", "lamp_anchor"]
const ROOFING: Array[String] = ["thatch", "shingle", "tiles"]


static func kind(id: String) -> Dictionary:
	if Houses.BOOK.has(id):
		var b: Dictionary = Houses.BOOK[id]
		var fixed: bool = b.get("porch", "") in ["gallery", "portico"] or b.has("mez") or int(b.fl) == 1
		return {"id": id, "n": Lang.t(b.n), "about": Lang.t(b.about), "walls": [b.skin[0]], "roofs": b.roof, "floors": int(b.fl) if fixed else maxi(3, int(b.fl)), "low": int(b.fl) if fixed else 2, "beds": [2, 3, 4], "book": true}
	for q in KINDS:
		if q.id == id:
			return q
	return KINDS[0]


## Привести заказ к тому, что этот вид допускает.
static func tidy(o: Dictionary) -> Dictionary:
	var k := kind(o.get("kind", "hut"))
	o.kind = k.id
	if k.has("book"):
		if not o.get("roof", "") in k.roofs:
			o.roof = k.roofs[0]
		o.wall = k.walls[0]
		o.size = clampi(int(o.get("size", 1)), 0, 2)
		o.floors = clampi(int(o.get("floors", Houses.BOOK[k.id].fl)), int(k.low), int(k.floors))
		o.n = clampi(int(o.get("n", 1)), 1, 5)
		o.tone = posmod(int(o.get("tone", 0)), 4)
		o.porch = false
		o.cellar = bool(o.get("cellar", false))
		return o
	if not o.get("wall", "") in k.walls:
		o.wall = k.walls[0]
	if not o.get("roof", "") in k.roofs:
		o.roof = k.roofs[0]
	o.size = clampi(int(o.get("size", 0)), 0, 2)
	o.floors = clampi(int(o.get("floors", 1)), int(k.low), int(k.floors))
	if o.kind == "hut" and o.wall == "plank":
		o.floors = 1  # на дощатые стены второй этаж не ставят
	o.n = clampi(int(o.get("n", 1)), 1, 5)
	o.porch = bool(o.get("porch", false)) and can_porch(o)
	o.cellar = bool(o.get("cellar", false))
	return o


static func can_porch(o: Dictionary) -> bool:
	return o.kind == "stone" or o.kind == "hut" and int(o.floors) == 1


## Сколько комнат в одном доме.
static func units(o: Dictionary) -> int:
	if Houses.BOOK.has(o.kind):
		return _beds_of(o).size()
	return int(o.size) + 2 if o.kind == "barrack" else int(o.floors)


## Сколько человек в нём ляжет.
static func berths(o: Dictionary) -> int:
	if Houses.BOOK.has(o.kind):
		return _beds_of(o).reduce(func(a: int, b: int) -> int: return a + b, 0)
	return units(o) * int(kind(o.kind).beds[int(o.size)])


## Сколько кроватей встанет в каждой комнате дома из каталога.
static func _beds_of(o: Dictionary) -> Array:
	var q: Dictionary = Houses.BOOK[o.kind]
	var key := "%s %d %d" % [o.kind, int(o.size), int(o.get("floors", q.fl))]
	if not _berths.has(key):
		_berths[key] = (HouseBuild.build({"kind": o.kind, "size": int(o.size) - 1, "floors": int(o.get("floors", q.fl))}).rooms as Array).map(_room_beds)
	return _berths[key]


static func _room_beds(r: Dictionary) -> int:
	if r.use in ["hall", "shop"]:
		return 0
	var free := (r.half as Vector2).x * (r.half as Vector2).y * 4.0
	for b: Rect2 in r.busy:
		free -= b.get_area()
	return clampi(int(free / 5.2), 1, 6)


static var _berths: Dictionary = {}


## Одной строкой: «Каменный дом, 2 этажа».
static func title(o: Dictionary) -> String:
	var n := int(o.get("floors", 1))
	if o.kind == "own":
		return Lang.t("Твой дом")
	return str(kind(o.kind).n) + (Lang.t(", этажей: %d") % n if n > 1 else "")


# --- чертёж


## Ровное место: для картинки и примерки.
static func level(_x: float, _z: float) -> float:
	return -0.16


## Весь дом. gy(x, z) - земля в осях дома, считая от его пола. Возвращает {parts, rooms, foot, hx, hz, floors, step, ...}: см. _frame.
static func make(o: Dictionary, gy: Callable = level, no := 0) -> Dictionary:
	if Houses.BOOK.has(o.kind):
		return _finish(_book(o, gy), o)
	var h := {}
	match str(o.kind):
		"barrack":
			h = _long(o.wall, o.roof, int(o.size) + 2, BAY, DEEP)
		"stone":
			h = _stone(o, no)
		"flat":
			h = _tall(o.wall, o.roof, FLAT[int(o.size)], int(o.floors))
		_:
			var s: Vector3 = HUT[int(o.size)]
			if int(o.floors) > 1:
				h = _tall(o.wall, o.roof, s, int(o.floors))
			elif o.wall == "plank":
				h = _long("plank", "shingle" if o.roof == "flat" else str(o.roof), 1, s.x, s.z)
			else:
				h = _hut(o.wall, o.roof, s, int(o.size))
	_base(h, gy)
	var parts: Array = h.parts
	for q: Array in parts:
		if q[4] == "stairs" or q[4] == "floor":
			_reach(q, gy)
	var walls := parts.filter(func(q: Array) -> bool: return q[0] in ["window", "shutter", "ashlar"])
	Blueprint.shutters(walls, no)
	for i in (h.rooms as Array).size():
		var r: Dictionary = h.rooms[i]
		if r.get("low", false):
			_doorstep(h, r, o, gy, i)
		elif h.has("gallery"):
			var way: PackedVector3Array = r.way  # с галереи по лестнице - на землю, где бы она ни была
			way[-1].y = gy.call(way[-1].x, way[-1].z) + 0.05
			r.way = way
	if o.get("cellar", false):
		_cellar(h, gy)
	return _finish(h, o)


static func _finish(h: Dictionary, o: Dictionary) -> Dictionary:
	var parts: Array = h.parts
	for q: Array in parts:
		(q[3] as Dictionary).nail = true
		# Метка дома отряда. Балки и перемычки многоэтажного - дубовые: они вдвое крепче.
		(q[3] as Dictionary).cab = int(q[3].cab) if (q[3] as Dictionary).has("cab") else 1 if q[0] != "beam" or int(h.floors) < 2 else 2 if (q[2] as Vector3).x > 0.6 else 4
	parts.sort_custom(func(a: Array, b: Array) -> bool: return a[6] < b[6])
	for r: Dictionary in h.rooms:
		r.beds = int(kind(o.kind).beds[int(o.size)]) if not r.has("use") else _room_beds(r)
	return h


# --- дома из каталога, см. Houses


## Дом каталога на этом месте: этапы стройки, фундамент под домом и крыльцом, ступени до земли и дорога из каждой комнаты на улицу.
static func _book(o: Dictionary, gy: Callable) -> Dictionary:
	var ask := {"kind": o.kind, "tone": o.get("tone", 0), "size": int(o.size) - 1, "floors": o.floors, "roof": o.roof}
	for k: String in ["paint", "leaf"]:
		if str(o.get(k, "")) != "":
			ask[k] = o[k]
	var b := HouseBuild.build(ask)
	var w: float = b.w
	var d: float = b.d
	var lift: float = b.lift
	var fore: float = b.fore
	var inn := 0.0 if b.logs else Arch.T * 0.5
	var h := _frame(w * 0.5 - inn, d * 0.5 - inn, int(b.floors) + (1 if float(b.mez) > 0.0 else 0), float(b.H))
	h.book = o.kind
	for q: Array in b.out:
		if q[0] in MOVABLE:
			continue
		_put(h, q, q[4], q[5], q[6])
	h.ridge = b.ridge
	h.top = b.top
	if b.mat == "flat":
		h.ry = float(b.top) + 0.9
	else:
		h.slope = float(b.rise) / ((w if b.ridge == "z" else d) * 0.5)
		h.ry = float(b.top) + float(b.rise) + 0.18
	if lift <= 0.0:
		_base(h, gy)
		if fore > 1.0:
			# Под крыльцом и верандой - свой каменный цоколь.
			var x := (b.rooms[0].door as Vector3).x if Houses.BOOK[o.kind].porch == "porch" else 0.0
			var half := 1.25 if Houses.BOOK[o.kind].porch == "porch" else w * 0.5 if Houses.BOOK[o.kind].porch != "portico" else 2.95
			var low := 0.0
			for px: float in [x - half, x, x + half]:
				for pz: float in [-d * 0.5 - fore, -d * 0.5 - fore * 0.4]:
					low = minf(low, gy.call(px, pz))
			var hh := -low + 0.55
			_put(h, Blueprint._p("block", Vector3(x, -hh * 0.5 - 0.02, -d * 0.5 - fore * 0.5 - 0.06), Vector3(half * 2.0, hh, fore + 0.06)), "base", 0, 5.0)
	else:
		for q: Array in h.parts:
			if q[4] in ["floor", "porch"]:
				_reach(q, gy)
	var out := _out_of(h, b, gy, -d * 0.5 - maxf(fore, inn + RIM if lift <= 0.0 else 0.0))
	for i in (b.rooms as Array).size():
		var r: Dictionary = (b.rooms[i] as Dictionary).duplicate(true)
		r.way = _indoors(b, i, out)
		r.low = i == 0
		h.rooms.append(r)
	h.front = maxf(h.front, fore)
	h.foot = Rect2(-w * 0.5 - 0.6, -d * 0.5 - fore - 1.3, w + 1.2, d + fore + 1.9).merge(h.foot)
	if o.get("cellar", false):
		_cellar(h, gy)
	return h


## От входной двери до земли: по крыльцу и ступеням. z - край крыльца. Ступени тут же и ставит.
static func _out_of(h: Dictionary, b: Dictionary, gy: Callable, z: float) -> Array:
	var door: Vector3 = b.rooms[0].door
	var x := door.x
	var out: Array = [door + Vector3(0, 0, 0.9), Vector3(x, float(b.lift) + 0.06, z + 0.2)]
	if float(b.lift) > 0.0:
		var foot := z - 2.35
		out.append_array([Vector3(x, float(b.lift) + 0.06, z - 0.05), Vector3(x, -0.05, z - 2.0), Vector3(x, gy.call(x, foot - 0.4) + 0.05, foot - 0.4)])
		h.foot = (h.foot as Rect2).merge(Rect2(x - 0.9, foot - 0.6, 1.8, 1.5))
		return out
	var n := 1
	var drop: float = -minf(gy.call(x, z - 0.4), gy.call(x, z - 0.9))
	for i in 3:
		n = maxi(1, ceili((drop + 0.06) / 0.25) - 1)
		drop = -gy.call(x, z - n * TREAD - 0.3)
	var rise := (drop + 0.06) / (n + 1)
	for k in range(1, n + 1):
		var y := 0.06 - rise * k
		var low: float = gy.call(x, z - k * TREAD) - 0.35
		_put(h, Blueprint._p("block", Vector3(x, (y + low) * 0.5, z - (k - 0.5) * TREAD), Vector3(1.6, y - low, TREAD)), "porch", 0, (n - k) * 0.1)
	var end := z - n * TREAD - 1.0
	out.append_array([Vector3(x, -drop + 0.05, z - n * TREAD - 0.25), Vector3(x, gy.call(x, end) + 0.05, end)])
	h.front = maxf(h.front, -float(h.hz) - (z - n * TREAD))
	h.foot = (h.foot as Rect2).merge(Rect2(x - 0.9, end, 1.8, 1.0))
	return out


## Дорога из комнаты i до улицы: через сени, по лестнице вниз этаж за этажом.
static func _indoors(b: Dictionary, i: int, out: Array) -> PackedVector3Array:
	var r: Dictionary = b.rooms[i]
	var way: Array = []
	if r.get("inner", false):
		var m: Vector3 = r.door
		var s := signf((r.c as Vector3).x - m.x)
		way = [m + Vector3(s * 0.75, 0, 0), m - Vector3(s * 0.55, 0, 0)]
	elif r.has("start"):
		var sx: Vector2 = b.sx
		var sz: float = b.sz
		var H: float = b.H
		var y := (r.c as Vector3).y
		var n := roundi((y - 0.06 - float(b.lift)) / H)
		way = [r.start]
		for f in range(n, 0, -1):
			way.append_array([Vector3(sx.y - 0.42, y, sz), Vector3(sx.y + 0.05, y, sz), Vector3(sx.x, y - H, sz), Vector3(sx.x + 0.45, y - H, sz)])
			y -= H
			if f > 1:
				way.append_array([Vector3(sx.x + 0.45, y, sz - 1.15), Vector3(sx.y - 0.42, y, sz - 1.15)])
			else:
				way.append(Vector3(sx.x + 0.45, y, sz - 1.15))
	way.append_array(out)
	return PackedVector3Array(way)


## Деталь на свой этап. y - от пола своего этажа.
static func _put(h: Dictionary, q: Array, stage: String, storey := 0, y := 0.0) -> void:
	var n := {"mark": 0.0, "base": 100.0, "floor": 1000.0 * (storey + 1), "stairs": 1000.0 * (storey + 1) + 300.0, "wall": 1000.0 * (storey + 1) + 500.0, "roof": 10000.0, "fit": 12000.0 + storey * 10.0, "porch": 13000.0, "cellar": 14000.0}[stage] as float
	(h.parts as Array).append([q[0], q[1], q[2], (q[3] as Dictionary).duplicate(), stage, storey, n + y * 10.0])


## Каркас описания: полуоси стен, этажи, крыша. ridge - вдоль чего конёк, ry - верх кровли у конька, slope - её уклон, front - сколько
## занято перед фасадом.
static func _frame(hx: float, hz: float, floors: int, step: float) -> Dictionary:
	return {"parts": [], "rooms": [], "hx": hx, "hz": hz, "floors": floors, "step": step, "front": 0.0, "ridge": "z", "ry": 0.0, "slope": 0.0, "top": 0.0, "foot": Rect2(-hx - 0.5, -hz - 0.6, hx * 2.0 + 1.0, hz * 2.0 + 1.1)}


## Комната: door - середина порога, half - полуразмеры внутри, way - дорога от двери до земли. low - дверь у самой земли.
static func _room(h: Dictionary, c: Vector3, half: Vector2, door: Vector3, way: Array, low: bool) -> void:
	(h.rooms as Array).append({"c": c, "half": half, "door": door, "way": PackedVector3Array(way), "low": low})


# --- избушка


static func _hut(mat: String, roof: String, s: Vector3, size: int) -> Dictionary:
	var q: Array = Blueprint.S[mat]
	var logs := float(q[2]) <= 0.0
	var high := 2.52 if mat == "block" else s.y
	var h := _frame(s.x * 0.5, s.z * 0.5, 1, Blueprint.storey(mat, high))
	_sort_house(h, Blueprint.house(mat, roof, s.x, s.z, high, 1 if size == 2 else 0), 0, high, true)
	_lid(h, "z", roof, s.x * 0.5, high + (0.12 if logs else 0.0))
	var door := Vector3(-0.05, 0.06, -s.z * 0.5)
	_room(h, Vector3(0, 0.06, 0), Vector2(s.x, s.z) * 0.5 - Vector2.ONE * float(q[1]) * 0.5, door, [door + Vector3(0, 0, 0.9)], true)
	return h


## Крыша: насколько высоко конёк и какой уклон.
static func _lid(h: Dictionary, ridge: String, roof: String, half: float, top: float) -> void:
	h.ridge = ridge
	h.top = top
	if roof == "flat":
		h.ry = top + 0.34
		return
	h.slope = 0.84  # rise = половина ширины * 0,84
	h.ry = top + half * 0.84 + 0.23


## Разложить дом из Blueprint.house по этапам. y0 - пол этого этажа, high - высота стены, last - над ним крыша.
static func _sort_house(h: Dictionary, list: Array, storey: int, high: float, last: bool) -> void:
	var y0 := storey * float(h.step)
	for q: Array in list:
		var y := (q[1] as Transform3D).origin.y - y0
		if q[0] in MOVABLE or (q[3] as Dictionary).has("room"):
			continue
		if q[0] in ["door", "window", "shutter"]:
			_put(h, q, "fit", storey, 0.0 if q[0] == "door" else 0.2)
		elif last and y > high - 0.005:
			_put(h, q, "roof", storey, y + (20.0 if q[0] in ROOFING or absf((q[2] as Vector3).z - 0.25) < 0.001 or q[0] == "adobe" and (q[2] as Vector3).y < 0.1 else 0.0))
		elif q[0] == "plank" and y < 0.1:
			_put(h, q, "floor", storey, 0.0)
		else:
			_put(h, q, "wall", storey, y)


# --- барак и дощатый дом: конёк вдоль фасада


## Стена вдоль x от x0 до x1. Доски стоят на ребре, остальное кладут как в деревне.
static func _rows(mat: String, x0: float, x1: float, high: float, holes: Array, y0 := 0.0, lap := 0.0) -> Array:
	var c := (x0 + x1) * 0.5
	var own := holes.map(func(o: Array) -> Array: return [float(o[0]) - c, float(o[1]) - c, o[2], o[3]])
	var list := Blueprint._wall("log" if mat == "plank" else mat, x1 - x0, high, own, y0)
	for q: Array in list:
		q[1] = Transform3D(Basis.IDENTITY, Vector3(c, 0, 0)) * (q[1] as Transform3D)
	return _boards(list, lap) if mat == "plank" else list


## Из каждого бревна - доска на ребро той же длины. Обшивка внахлёст: нижний край доски накрывает ту, что под ней, и стена не светится
## щелями. lap - с какой стороны улица: -1 или 1, 0 - стена внутри дома.
static func _boards(list: Array, lap := 0.0) -> Array:
	return list.map(func(q: Array) -> Array: return ["plank", (q[1] as Transform3D) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + lap * 0.11), Vector3.ZERO), Vector3((q[2] as Vector3).x, PLANK * 0.8, 0.345 if lap != 0.0 else 0.306), {}])


static func _long(mat: String, roof: String, bays: int, wide: float, d: float) -> Dictionary:
	var q: Array = Blueprint.S.get(mat, [0.30, PLANK, 0.0])
	var rh: float = q[0]
	var th: float = q[1]
	var logs := float(q[2]) <= 0.0 and mat != "plank"
	var lift := rh * 0.5 if logs else 0.0
	var over := 0.22 if logs else 0.05 if mat == "plank" else th * 0.5
	var high := 2.52 if mat == "block" else 2.4
	var W := wide * bays
	var h := _frame(W * 0.5, d * 0.5, 1, high)
	var axes: Array[float] = []
	for k in bays + 1:
		axes.append(-W * 0.5 + k * wide)
	# Дверь и окно в каждой комнате, сзади ещё окно.
	var front := []
	var back := []
	var dx := -wide * 0.5 + 1.2
	for k in bays:
		var c := axes[k] + wide * 0.5
		front.append([c + dx - 0.5, c + dx + 0.5, 0.0, 2.05])
		front.append([c + 0.45, c + 1.25, 1.0, 1.75])
		back.append([c - 0.4, c + 0.4, 1.0, 1.75])
	for side: float in [-1.0, 1.0]:
		var holes := front if side < 0.0 else back
		var t := Transform3D(Basis.IDENTITY, Vector3(0, 0, side * d * 0.5))
		var spans := [[axes[0] - over, axes[-1] + over]]
		if logs or mat == "plank":
			spans = range(bays).map(func(k: int) -> Array: return [axes[k] - (over if k == 0 else 0.0), axes[k + 1] + (over if k == bays - 1 else 0.0)])
		for sp: Array in spans:
			var mine := holes.filter(func(o: Array) -> bool: return float(o[0]) > float(sp[0]) and float(o[1]) < float(sp[1]))
			for e: Array in Blueprint._move(_rows(mat, sp[0], sp[1], high, mine, 0.0, side), t):
				_put(h, e, "wall", 0, (e[1] as Transform3D).origin.y)
	var long := d + over * 2.0 if logs else d - PLANK if mat == "plank" else d - th
	for k in bays + 1:
		var t := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(axes[k], 0, 0))
		var out := k == 0 or k == bays
		for e: Array in Blueprint._move(_rows(mat, -long * 0.5, long * 0.5, high, [[-0.4, 0.4, 1.0, 1.75]] if out else [], lift, 0.0 if not out else 1.0 if k else -1.0), t):
			_put(h, e, "wall", 0, (e[1] as Transform3D).origin.y)
		if lift > 0.0:
			_put(h, Blueprint._p(mat, Vector3(axes[k], lift * 0.5, 0), Vector3(long, lift, th), PI * 0.5), "wall")
		if out:
			_put(h, _fitted("window" if mat != "adobe" else "shutter", Vector3(axes[k], 1.375, 0), 0.88, 0.75, PI * 0.5, mat, 1 if k else -1), "fit", 0, 0.2)
		if mat == "plank":
			for s: float in [-1.0, 1.0]:
				_put(h, Blueprint._post(axes[k], 0.0, high, s * (d * 0.5 + 0.11), 0.13), "wall")
	for k in bays:
		var c := axes[k] + wide * 0.5
		var n := roundi((d - 0.2) / 0.5)
		var bw := (d - 0.2) / n
		for i in n:
			_put(h, Blueprint._p("plank", Vector3(c, 0.03, -d * 0.5 + 0.1 + (i + 0.5) * bw), Vector3(wide - 0.2, 0.06, bw - 0.006)), "floor", 0, k * 0.1)
		_put(h, _fitted("door", Vector3(c + dx, 1.02, -d * 0.5), 0.98, 2.02, 0.0, mat, -1), "fit")
		var g := "window" if mat != "adobe" else "shutter"
		_put(h, _fitted(g, Vector3(c + 0.85, 1.375, -d * 0.5), 0.80, 0.75, 0.0, mat, -1), "fit", 0, 0.2)
		_put(h, _fitted(g, Vector3(c, 1.375, d * 0.5), 0.80, 0.75, 0.0, mat, 1), "fit", 0, 0.2)
		var door := Vector3(c + dx, 0.06, -d * 0.5)
		_room(h, Vector3(c, 0.06, 0), Vector2(wide, d) * 0.5 - Vector2.ONE * th * 0.5, door, [door + Vector3(0, 0, 0.9)], true)
	# Крыша считается в осях дома с коньком вдоль z, а потом поворачивается.
	var top := high + (0.12 if logs else 0.0)
	var rise := d * 0.42
	var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	for k in bays + 1:
		var y := high
		while y < top + rise - 0.25:
			var l := (d + 0.1) * (1.0 - maxf(0.0, y - top + 0.15) / rise)
			if l > 0.35:
				var e := Blueprint._p(mat, Vector3(0, y + 0.15, axes[k]), Vector3(l, 0.30, 0.26))
				if mat == "plank":
					e = _boards([e], 0.0 if k > 0 and k < bays else 1.0 if k else -1.0)[0]
				e[1] = turn * (e[1] as Transform3D)
				_put(h, e, "roof", 0, y + 0.15)
			y += 0.30
	var ang := atan2(rise, d * 0.5)
	var len := sqrt(rise * rise + d * d * 0.25) + 0.55
	for k in bays:
		var a := axes[k] - (0.45 if k == 0 else 0.0)
		var b := axes[k + 1] + (0.45 if k == bays - 1 else 0.0)
		var mid := (a + b) * 0.5
		var put := func(e: Array, more: float) -> void:
			e[1] = turn * (e[1] as Transform3D)
			_put(h, e, "roof", 0, (e[1] as Transform3D).origin.y + more)
		put.call(Blueprint._p("beam", Vector3(0, top + rise - 0.06, mid), Vector3(b - a, 0.18, 0.18), PI * 0.5), 0.0)
		if roof != "tiles":
			put.call(Blueprint._p("log", Vector3(0, top + rise + 0.27, mid), Vector3(b - a + (0.12 if bays == 1 else 0.0), 0.25, 0.25), PI * 0.5), 20.0)
		for s: float in [-1.0, 1.0]:
			put.call(Blueprint._p("beam", Vector3(s * d * 0.27, top + rise * 0.46 - 0.06, mid), Vector3(b - a, 0.16, 0.16), PI * 0.5), 0.0)
			var n := maxi(2, roundi((b - a) / 1.9))
			for i in 2:
				for j in n:
					var u := (i + 0.5) / 2.0 * len
					put.call(Blueprint._p(roof, Vector3(s * u * cos(ang), top + rise + 0.13 - u * sin(ang), lerpf(a, b, (j + 0.5) / n)), Vector3(len / 2.0 + 0.06, 0.13, (b - a) / n + 0.02), 0.0, -s * ang), 20.0)
	_lid(h, "x", roof, d * 0.5, top)
	return h


## Окно или дверь с колодой по толщине стены.
static func _fitted(item: String, at: Vector3, w: float, hh: float, yaw: float, mat: String, out: int) -> Array:
	var q := Blueprint._out(Blueprint._fit(item, at.x, at.y, at.z, w, hh, yaw), out)
	q[3].thick = 0.22 if mat == "plank" else 0.5 if mat == "log" else 0.42
	return q


# --- этажи с галереей


static func _tall(mat: String, roof: String, s: Vector3, floors: int) -> Dictionary:
	var high: float = Blueprint.TALLER[mat]
	var step := Blueprint.storey(mat, high)
	var w := s.x
	var d := s.z
	var th: float = Blueprint.S[mat][1]
	var h := _frame(w * 0.5, d * 0.5, floors, step)
	h.front = 3.0
	h.gallery = true
	var all := Blueprint.tall(mat, roof, w, d, high, floors, 0)
	var at := 0
	for f in floors:
		var n := Blueprint.house(mat, roof if f == floors - 1 else "none", w, d, high, 0).size()
		_sort_house(h, all.slice(at, at + n), f, high, f == floors - 1)
		at += n
		if f == floors - 1:
			break
		if float(Blueprint.S[mat][2]) > 0.0:
			_belt(h, mat, w, d, f, high)
		# До следующего дома идут балки, настил, галерея и лестница к ней - уже в том порядке, в каком их ставят.
		var first := Vector3(0, 0.03 + (f + 1) * step, -d * 0.5 + 0.1 + (d - 0.2) / roundi((d - 0.2) / 0.5) * 0.5)
		var i := 0
		while at < all.size() and not (all[at][0] == "plank" and (all[at][1] as Transform3D).origin.distance_to(first) < 0.02):
			var e: Array = all[at]
			var o := (e[1] as Transform3D).origin
			if absf((e[2] as Vector3).z - th) < 0.001 and e[0] == mat:
				_put(h, e, "wall", f, high + i * 0.001)  # коротыши между балками держат стену следующего этажа
			else:
				_put(h, e, "floor" if o.z > -d * 0.5 - 0.7 and (e[2] as Vector3).x > d else "stairs", f + 1, i * 0.01)
			at += 1
			i += 1
	for q: Array in h.parts:
		if q[0] == "door":
			# Внутрь, а не наружу: распахнутая на галерею или на ступени створка загородила бы дорогу.
			q[1] = (q[1] as Transform3D) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
			q[3].out = 1
	_lid(h, "z", roof, w * 0.5, (floors - 1) * step + high + (0.12 if mat == "log" else 0.0))
	h.foot = Rect2(-w * 0.5 - 0.6, -d * 0.5 - 3.3, w + 1.2, d + 3.9)
	var top := w * 0.5 - 0.90
	var foot := top - step * 0.98
	for f in floors:
		var door := Vector3(-0.05, 0.06 + f * step, -d * 0.5)
		var way: Array = [Vector3(0, 0, 0.9), Vector3(0, 0, -0.85)]
		for n in range(f, 0, -1):
			var y := (n - f) * step
			way.append_array([Vector3(top + 0.3, y, -0.85), Vector3(top + 0.3, y, -2.11), Vector3(top, y, -2.11), Vector3(foot, y - step, -2.11)])
			if n > 1:
				way.append_array([Vector3(foot - 0.55, y - step, -2.11), Vector3(foot - 0.55, y - step, -0.85)])
			else:
				way.append(Vector3(foot - 0.9, y - step - 0.2, -2.3))
		if f == 0:
			var gap := foot - (0.75 if w > 5.0 else 0.35)
			way.append_array([Vector3(gap, -0.05, -0.85), Vector3(gap, -0.1, -1.6), Vector3(foot - 0.9, -0.2, -2.3)])
		_room(h, Vector3(0, 0.06 + f * step, 0), Vector2(w, d) * 0.5 - Vector2.ONE * th * 0.5, door, way.map(func(p: Vector3) -> Vector3: return door + p), f == 0)
	return h


## Между кладкой двух этажей - обвязка из бруса: на неё, а не на концы балок, ложатся верхние стены.
static func _belt(h: Dictionary, mat: String, w: float, d: float, f: int, high: float) -> void:
	var th: float = Blueprint.S[mat][1]
	var y := f * float(h.step) + high + 0.10
	for s: float in [-1.0, 1.0]:
		_put(h, Blueprint._p("beam", Vector3(s * w * 0.5, y, 0), Vector3(d - th, 0.195, th), PI * 0.5), "wall", f, high + 0.1)
		# Спереди и сзади - между балками, а у углов до самого края.
		var at: Array[float] = [-w * 0.5 - th * 0.5]
		for i in 5:
			var x := -w * 0.5 + 0.30 + (w - 0.6) * i / 4.0
			at.append_array([x - 0.105, x + 0.105] as Array[float])
		at.append(w * 0.5 + th * 0.5)
		for i in range(0, at.size(), 2):
			_put(h, Blueprint._p("beam", Vector3((at[i] + at[i + 1]) * 0.5, y, s * d * 0.5), Vector3(at[i + 1] - at[i], 0.195, th)), "wall", f, high + 0.1)


# --- каменный дом


static func _stone(o: Dictionary, no: int) -> Dictionary:
	var s: Vector3 = STONE[int(o.size)]
	var floors := int(o.floors)
	const T := 0.32
	var tone := {"ashlar": Port.FACADE[1], "plaster": Port.FACADE[1 + absi(no) % 5], "timber": Port.FACADE[0]}[o.wall] as String
	var h := _frame(s.x * 0.5, s.z * 0.5, floors, FULL)
	var top := floors * FULL
	for q: Array in Port.house(s.x, s.z, floors, tone, false):
		var p := (q[1] as Transform3D).origin
		var size: Vector3 = q[2]
		if q[0] in MOVABLE or q[3].has("pipe") or absf(size.x - 0.80) < 0.01 and absf(size.z - 0.80) < 0.01:
			continue  # трубу выведет печь, когда её поставят
		if q[0] == "beam" and absf(size.x - 0.52) < 0.001 and absf(p.x) < 0.3:
			continue  # над проёмом концу балки не на чем лежать
		if o.wall == "ashlar" and q[0] == "plaster":
			q[0] = "ashlar"
			(q[3] as Dictionary).erase("paint")
		var f := clampi(floori((p.y + 0.01) / FULL), 0, floors - 1)
		var y := p.y - f * FULL
		if q[0] in ["door", "window"]:
			_put(h, q, "fit", f, 0.0 if q[0] == "door" else 0.2)
		elif q[0] == "tiles" and size.x < 0.5:
			var top_ := _put_ridge(h, q, o.roof)
			_put(h, top_, "roof", f, p.y + 25.0)
		elif q[0] == "tiles":
			# Скат одной плитой никто не поднимет: кладут полосами.
			var n := roundi(size.z / 2.2)
			for i in n:
				_put(h, [o.roof, (q[1] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, ((i + 0.5) / n - 0.5) * size.z)), Vector3(size.x, size.y, size.z / n + 0.01), {}], "roof", f, p.y + 20.0)
		elif p.y > top - 0.1 or q[3].has("belt") and p.y > top - 0.2:
			if q[0] == "beam" and absf(size.y - 0.16) < 0.001:
				q[2] = Vector3(size.x, 0.22, 0.18)  # прогону под черепицей нужна высота
			_put(h, q, "roof", f, p.y)
		elif q[0] == "beam" and size.x > 2.5:
			# Длинный пояс фахверка - из трёх брусьев между стойками.
			for i in 3:
				_put(h, ["beam", (q[1] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3((i - 1) * size.x / 3.0, 0, 0)), Vector3(size.x / 3.0, size.y, size.z), q[3]], "wall", f, y + 6.0)
		elif q[0] == "plank":
			_put(h, q, "floor", f)
		elif q[0] == "ladder":
			_put(h, q, "stairs", f, y * 0.1)
		elif q[0] == "stick" or q[0] == "beam" and size.x < 1.6 and size.z < 0.14:
			_put(h, q, "stairs", f, 1.0 + y)
		else:
			_put(h, q, "wall", f, y + (6.0 if q[0] == "beam" or q[3].has("belt") or q[3].has("quoin") or size.z < 0.3 else 0.0))
	var n := roundi((s.z - T * 2.0) / 0.5)
	for i in n:
		var bw := (s.z - T * 2.0) / n
		_put(h, Blueprint._p("plank", Vector3(0, 0.03, -s.z * 0.5 + T + (i + 0.5) * bw), Vector3(s.x - T * 2.0, 0.06, bw - 0.006)), "floor")
	_lid(h, "z", o.roof, s.x * 0.5, top)
	h.slope = 0.72
	h.ry = top + s.x * 0.36 + 0.17
	h.hx = s.x * 0.5 - T * 0.5
	h.hz = s.z * 0.5 - T * 0.5
	var x := s.x * 0.5 - 0.82
	for f in floors:
		var door := Vector3(0, 0.05 + f * FULL, -s.z * 0.5 + 0.1)
		var way: Array = [door + Vector3(0, 0, 0.9)]
		if f > 0:
			var z := s.z - 0.9
			way = [Vector3(x - 0.75, f * FULL, z), Vector3(x, f * FULL, z), Vector3(x, 0, z), Vector3(minf(1.2, x - 0.6), 0, z * 0.6), Vector3(0, 0, 0.9)].map(func(p: Vector3) -> Vector3: return p + Vector3(0, 0.05, -s.z * 0.5 + 0.1))
		_room(h, Vector3(0, 0.06 + f * FULL, 0), Vector2(s.x * 0.5 - T, s.z * 0.5 - T), door, way, true)
		if floors > 1:
			h.rooms[-1].hatch = Vector2(x, s.z * 0.5 - 0.6)  # лаз и лестница: тут ничего не ставят
	return h


## Конёк каменного дома: у черепицы - крашеный брус, у соломы и дранки - бревно.
static func _put_ridge(_h: Dictionary, q: Array, roof: String) -> Array:
	var t: Transform3D = q[1]
	var long := (q[2] as Vector3).z
	var up := Transform3D(Basis(Vector3.UP, PI * 0.5), t.origin + Vector3(0, 0.05, 0))
	return ["beam", up, Vector3(long, 0.16, 0.30), {"paint": "a84f38"}] if roof == "tiles" else ["log", up, Vector3(long, 0.25, 0.25), {}]


# --- то, что зависит от места


## Фундамент: каменные плиты по длине дома до самой нижней земли под ними, и колышки разметки по углам.
static func _base(h: Dictionary, gy: Callable) -> void:
	var a := Vector2(float(h.hx) + RIM, float(h.hz) + RIM)
	var n := maxi(1, roundi(a.x * 2.0 / 3.6))
	for i in n:
		var x0 := lerpf(-a.x, a.x, float(i) / n)
		var x1 := lerpf(-a.x, a.x, float(i + 1) / n)
		var low := 0.0
		for x: float in [x0, (x0 + x1) * 0.5, x1]:
			for z: float in [-a.y, 0.0, a.y]:
				low = minf(low, gy.call(x, z))
		var hh := -low + 0.55
		_put(h, Blueprint._p("block", Vector3((x0 + x1) * 0.5, -hh * 0.5, 0), Vector3(x1 - x0, hh, a.y * 2.0)), "base", 0, i * 0.1)
	for k in 4:
		var c := Vector3(a.x * (1 if k in [1, 2] else -1), 0, a.y * (1 if k > 1 else -1))
		c.y = gy.call(c.x, c.z)
		_put(h, ["@peg", Transform3D(Basis.IDENTITY, c), Vector3.ONE * 0.1, {}], "mark", 0, k * 0.1)


## Столбы галереи и низ лестницы достают до земли и там, где она ниже.
static func _reach(q: Array, gy: Callable) -> void:
	var t: Transform3D = q[1]
	var s: Vector3 = q[2]
	if absf(t.basis.x.y) < 0.95 or t.origin.y - s.x * 0.5 > -0.35:
		return
	var low := minf(gy.call(t.origin.x, t.origin.z) - 0.30, t.origin.y - s.x * 0.5)
	var up := t.origin.y + s.x * 0.5
	q[1] = Transform3D(t.basis, Vector3(t.origin.x, (up + low) * 0.5, t.origin.z))
	q[2] = Vector3(up - low, s.y, s.z)


## Крыльцо или просто ступени от двери до земли и остаток дороги к двери.
static func _doorstep(h: Dictionary, r: Dictionary, o: Dictionary, gy: Callable, no: int) -> void:
	var door: Vector3 = r.door
	var edge := -float(h.hz) - RIM
	var way: PackedVector3Array = r.way
	var x := door.x
	var tall := h.has("gallery")
	if h.rooms[no].c.y > 1.0:
		# Верхняя комната каменного дома: по лестнице вниз и в ту же дверь.
		var first: PackedVector3Array = h.rooms[0].way
		way.append_array(first.slice(1))
		r.way = way
		r.low = false
		return
	if tall:
		_sidestep(h, r, edge, gy)
		return
	var z := edge
	if o.get("porch", false):
		z = _porch(h, x, edge, str(o.roof), gy)
	var n := 1
	var drop: float = -minf(gy.call(x, z - 0.4), gy.call(x, z - 0.9))
	for i in 3:
		n = maxi(1, ceili((drop + 0.06) / 0.25) - 1)
		drop = -gy.call(x, z - n * TREAD - 0.3)
	var rise := (drop + 0.06) / (n + 1)
	for k in range(1, n + 1):
		var y := 0.06 - rise * k
		var low: float = gy.call(x, z - k * TREAD) - 0.35
		_put(h, Blueprint._p("block", Vector3(x, (y + low) * 0.5, z - (k - 0.5) * TREAD), Vector3(1.4, y - low, TREAD)), "porch", 0, 5.0 + (n - k) * 0.1)
	way.append(Vector3(x, 0.06, z + 0.1))
	way.append(Vector3(x, -drop + 0.05, z - n * TREAD - 0.25))
	var end := z - n * TREAD - 1.0
	way.append(Vector3(x, gy.call(x, end) + 0.05, end))
	r.way = way
	h.front = maxf(h.front, -float(h.hz) - (z - n * TREAD))
	h.foot = (h.foot as Rect2).merge(Rect2(x - 0.9, end, 1.8, 1.0))


## У дома с галереей прямо перед дверью лестница: площадка у порога, а ступени с неё вбок, вдоль стены.
static func _sidestep(h: Dictionary, r: Dictionary, edge: float, gy: Callable) -> void:
	const DEEP_ := 0.94
	var way: PackedVector3Array = r.way
	var x: float = (r.door as Vector3).x
	var side := x - 0.75
	var mid := edge - DEEP_ * 0.5
	var n := 0
	var drop := 0.0
	for i in 4:
		drop = -gy.call(side - n * TREAD - 0.3, mid)
		n = maxi(0, ceili(drop / 0.25) - 1)
	var rise := drop / (n + 1)
	for k in range(0, n + 1):
		var at := x if k == 0 else side - (k - 0.5) * TREAD
		var low := minf(gy.call(at, edge), gy.call(at, edge - DEEP_)) - 0.35
		var y := -rise * k
		_put(h, Blueprint._p("block", Vector3(at, (y + low) * 0.5, mid), Vector3(1.5 if k == 0 else TREAD, y - low, DEEP_)), "porch", 0, 5.0 + (n - k) * 0.1)
	var last := way[-1]
	var out := minf(side - n * TREAD - 0.3, way[2].x)
	way = PackedVector3Array([way[0], Vector3(x, 0.06, mid)])
	for p: Vector2 in [Vector2(side - n * TREAD - 0.25, mid), Vector2(out, edge - 1.35), Vector2(minf(out, last.x), last.z)]:
		way.append(Vector3(p.x, gy.call(p.x, p.y) + 0.05, p.y))
	r.way = way


## Помост с навесом на столбах и перилами. Возвращает край, от которого идут ступени.
static func _porch(h: Dictionary, x: float, edge: float, roof: String, gy: Callable) -> float:
	const WIDE := 2.3
	const LONG := 1.35
	var z := edge - LONG
	var i := [0.0]
	var put := func(q: Array) -> void:
		_put(h, q, "porch", 0, i[0])
		i[0] += 0.01
	for s: float in [-1.0, 1.0]:
		var px := x + s * (WIDE * 0.5 - 0.09)
		put.call(Blueprint._post(px, float(gy.call(px, z + 0.09)) - 0.30, 2.02, z + 0.09, 0.15))
		put.call(Blueprint._post(px, float(gy.call(px, edge - 0.10)) - 0.30, 2.42, edge - 0.10, 0.15))
	for e: float in [z + 0.09, edge - 0.10]:
		put.call(Blueprint._p("beam", Vector3(x, -0.09, e - 0.13 if e < edge - 0.5 else e - 0.13), Vector3(WIDE, 0.18, 0.12)))
	var n := 3
	for k in n:
		var bw := (LONG - 0.02) / n
		put.call(Blueprint._p("plank", Vector3(x, 0.03, edge - 0.01 - (k + 0.5) * bw), Vector3(WIDE - 0.34, 0.06, bw - 0.006)))
	for s: float in [-1.0, 1.0]:
		var px := x + s * (WIDE * 0.5 - 0.09)
		for q: Array in Blueprint.rail(Vector3(px, 0.06, edge - 0.18), Vector3(px, 0.06, z + 0.17), 0):
			put.call(q)
	put.call(Blueprint._p("beam", Vector3(x, 2.10, z + 0.09), Vector3(WIDE + 0.3, 0.16, 0.16)))
	put.call(Blueprint._p("beam", Vector3(x, 2.50, edge - 0.10), Vector3(WIDE + 0.3, 0.16, 0.16)))
	# Навес одним скатом: верх у стены, низ над ступенями.
	var a := Vector3(0, 2.63, edge + 0.02)
	var b := Vector3(0, 2.63 - (LONG + 0.40) * 0.33, z - 0.38)
	var tilt := atan2(a.y - b.y, a.z - b.z)
	var by := Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.BACK, tilt)
	for k in 2:
		put.call([roof if roof != "flat" else "thatch", Transform3D(by, Vector3(x + (k - 0.5) * (WIDE + 0.4) * 0.5, (a.y + b.y) * 0.5 + 0.03, (a.z + b.z) * 0.5)), Vector3(a.distance_to(b), 0.12, (WIDE + 0.4) * 0.5 + 0.01), {}])
	h.foot = (h.foot as Rect2).merge(Rect2(x - WIDE * 0.5 - 0.3, z - 0.4, WIDE + 0.6, LONG))
	return z


## Погреб сбоку от дома: яма, накат, солома и бочки. «@dig» - копнуть здесь.
static func _cellar(h: Dictionary, gy: Callable) -> void:
	var x := float(h.hx) + 3.1
	var c := Vector3(x, 0, 0.4)
	c.y = (float(gy.call(x, -1.5)) + float(gy.call(x, 1.8))) * 0.5
	var t := Transform3D(Basis.IDENTITY, c)
	var i := 0
	for q: Array in [[Vector3(0, -0.2, -3.1), 0.8], [Vector3(0, -0.5, -2.1), 1.0], [Vector3(0, -0.5, -0.6), 1.25], [Vector3(0, -0.5, 0.3), 1.25], [Vector3(0, -0.5, 1.2), 1.25], [Vector3(0, -1.3, -0.6), 1.25], [Vector3(0, -1.3, 0.3), 1.25], [Vector3(0, -1.3, 1.2), 1.25]]:
		_put(h, ["@dig", t * Transform3D(Basis.IDENTITY, q[0]), Vector3(q[1], q[1], q[1]), {}], "cellar", 0, i * 0.1)
		i += 1
	for q: Array in Blueprint._move(Blueprint.cellar(), t):
		if q[0] == "barrel":
			q[3] = {"items": []}
		_put(h, q, "cellar", 0, 5.0 + (0.0 if q[0] == "barrel" else 5.0 if q[0] == "log" else 10.0) + i * 0.01)
		i += 1
	h.foot = (h.foot as Rect2).merge(Rect2(x - 1.9, -3.6, 3.8, 6.0))
	h.pit = c


# --- из чего


## Сырьё на одну деталь: [вещь, сколько]. Обрезки идут в дело, поэтому считаем долями. Пусто - труд один.
static func cost(item: String, s: Vector3) -> Array:
	var v := s.x * s.y * s.z
	match item:
		"log", "log_birch", "log_clean":
			return ["log", s.x / 4.2]
		"beam":
			return ["log", s.x / 8.0]
		"stick":
			return ["log", s.x / 18.0]
		"ladder":
			return ["log", 0.3]
		"plank", "plank_dark":
			return ["plank", maxf(0.2, s.x * maxf(s.y, s.z) / 0.55)]
		"sailcloth":
			return ["fiber", 4.0]
		"thatch":
			return ["fiber", maxf(0.3, s.x * s.z * 0.9)]
		"shingle":
			return ["plank", maxf(0.3, s.x * s.z * 0.8)]
		"tiles":
			return ["clay", maxf(0.3, s.x * s.z * 0.55)]
		"block", "ashlar":
			return ["stone", v * 2.0 if v > 1.0 else v * 7.0]
		"brick", "adobe":
			return ["clay", v * 6.5]
		"plaster":
			return ["clay", v * 3.0]
		"door":
			return ["plank", 3.0]
		"window", "shutter":
			return ["plank", 2.0]
		"barrel":
			return ["plank", 5.0]
	return [] if item.begins_with("@") else ["plank", 1.0]


## Готовая вещь, которой можно заплатить вместо сырья: [вещь, сколько].
static func ready(item: String, s: Vector3) -> Array:
	match item:
		"beam", "log_clean", "log_birch":
			return [item, s.x / 4.0]
		"block":
			return [item, s.x * s.y * s.z * (7.0 if s.x * s.y * s.z < 1.0 else 2.0)]
		"brick", "adobe":
			return [item, s.x * s.y * s.z / 0.032]
		"thatch", "shingle", "tiles":
			return [item, s.x * s.z]
		"door", "window", "shutter", "ladder", "barrel":
			return [item, 1.0]
	return []


## Сырьё на весь список: вещь -> сколько.
static func bill(parts: Array) -> Dictionary:
	var out := {}
	for q: Array in parts:
		var c := cost(q[0], q[2])
		if not c.is_empty():
			out[c[0]] = float(out.get(c[0], 0.0)) + float(c[1])
	for id: String in out:
		out[id] = ceili(float(out[id]))
	return out


## Сколько секунд рук занимает деталь.
static func toil(q: Array) -> float:
	match str(q[4]):
		"mark":
			return 2.0
		"base":
			return 7.0
		"fit":
			return 3.0
		"cellar":
			return 7.0 if str(q[0]).begins_with("@") else 2.0
	return 0.8 if q[0] in ["block", "brick", "adobe"] and (q[2] as Vector3).x < 1.3 else 1.5


const GATHER: Dictionary = {"log": 11.0, "plank": 4.2, "stone": 3.6, "fiber": 4.0, "clay": 3.2}


const HAUL := 10.0  # дорога от склада и обратно на одну деталь, с
const CROWD := 4.5  # больше рук у одного дома разом не помещается


## Примерно сколько минут уйдёт у n человек, если с запасом have ещё нужно need. Сверено с прогоном: см. tests/run_cabin.gd.
static func minutes(parts: Array, houses: int, need: Dictionary, have: Callable, n: int) -> int:
	var t := 0.0
	var more := 0.0
	for q: Array in parts:
		t += toil(q) + HAUL + (6.0 if int(q[5]) > 0 else 0.0)
	for id: String in need:
		more += maxf(0.0, float(need[id]) - float(have.call(id))) * float(GATHER.get(id, 3.0))
	return maxi(1, ceili((t * houses / clampf(n, 1.0, CROWD * houses) + more / maxf(1.0, n)) / 60.0))
