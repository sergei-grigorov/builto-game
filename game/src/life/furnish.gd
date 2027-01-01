class_name Furnish
extends RefCounted
## Обстановка домов отряда. Комнату меряют клетками, вещи расставляют так, чтобы от двери оставался проход к каждой кровати, печи и
## столу, потом люди мастерят их у склада и заносят по одной. Годится и дом, который игрок построил сам: см. adopt.

static var SETS: Array[Dictionary] = Lang.rows([
	{"n": "Только лежанки", "about": "Солома и ткань на полу, зато быстро"},
	{"n": "Скромно", "about": "Кровати, стол со скамьёй, сундук, свеча и печурка с трубой"},
	{"n": "Уютно", "about": "Кровати, печь с плитой, стол со стульями, полка, сундук, бочка, свет и половик"},
	{"n": "Изба", "about": "Печь у входа, стол в дальнем углу, лавки вдоль стен, на них и спят. Сундук, полка с посудой, рушник", "style": "wood", "rich": 0, "use": "live", "trade": 0},
	{"n": "Дом рыбака", "about": "То же, но на стене сеть, у двери бочка и кадка", "style": "wood", "rich": 0, "use": "live", "trade": 1},
	{"n": "Мастеровой", "about": "Очаг с кожухом, кровати-короба, верстак и инструмент на стене", "style": "stone", "rich": 1, "use": "live", "trade": 2},
	{"n": "Горожанин", "about": "Камин с полкой, точёный стол со стульями, кровать с пологом, шкаф, картины и занавески", "style": "town", "rich": 1, "use": "live"},
	{"n": "Контора купца", "about": "Конторка с книгами, карта, денежный сундук, шкаф и часы. Спят в других комнатах", "style": "town", "rich": 1, "use": "office"},
	{"n": "Гостиная", "about": "Камин, кресла вокруг стола, книги, портреты и зеркало. Спят в других комнатах", "style": "town", "rich": 2, "use": "parlour"},
	{"n": "Спальня", "about": "Кровать с пологом, умывальник, шкаф, сундук, зеркало и ковёр", "style": "town", "rich": 1, "use": "bed"},
	{"n": "Глинобитный дом", "about": "Угловой очаг, лежанки из глины, низкий стол, кувшины и циновка", "style": "adobe", "rich": 0, "use": "live"},
	{"n": "Дом на сваях", "about": "Огонь на глиняном поду, циновки для сна, низкий столик, сети и травы", "style": "stilt", "rich": 0, "use": "live"},
	{"n": "Казарма", "about": "Койки рядами, стойка с оружием, стол караула, вешалки", "style": "town", "rich": 0, "use": "guard"},
])
## Из чего делают: сырьё, которое отряд добывает сам.
const COST: Dictionary = {"bedroll": {"fiber": 5}, "bed": {"plank": 5, "fiber": 5}, "table": {"plank": 5}, "chair": {"plank": 2}, "bench": {"plank": 2}, "shelf": {"plank": 3}, "chest": {"plank": 5}, "barrel": {"plank": 5}, "rug": {"fiber": 8}, "bunk": {"log": 1, "plank": 6, "fiber": 5}, "candle": {"fiber": 2}, "lamp_dish": {"clay": 2}, "oven_small": {"stone": 12}, "oven_range": {"stone": 20}}
const BEDS: Array[String] = ["bed", "bedroll", "bunk"]
const CELL := 0.2
const WALK := 3  # клеток в ширину занимает проход
const TIER := 1.06  # на сколько второй ярус нар выше первого
const FREE := 1
const PASS := 2  # ходят, но ничего не ставят: у двери, у лаза

var c: Cabin
var jobs: Array = []  # {h, r - номера дома и комнаты, item, t - место в осях дома, data, i}
var plans: Array = []  # комнаты, которым ещё не придумали обстановку: [дом, комната, набор]
var _busy: Dictionary = {}  # номер вещи -> {m, t}
var _next := 1
var _shown: Dictionary = {}  # номер вещи -> модель у склада


func _init(of: Cabin) -> void:
	c = of


# --- приказ


## Обставить дом или одну его комнату (room): номер набора из SETS. Возвращает, почему нельзя.
func order(i: int, set_: int, room := -1) -> String:
	if i < 0 or i >= c.houses.size():
		return Lang.t("Дома рядом нет: подойди к нему или войди внутрь")
	var h: Dictionary = c.houses[i]
	if not h.built:
		return Lang.t("Дом ещё не достроен: сперва стены и крыша, потом мебель")
	jobs = jobs.filter(func(j: Dictionary) -> bool: return int(j.h) != i or room >= 0 and int(j.r) != room or _busy.has(j.i))
	plans = plans.filter(func(p: Array) -> bool: return int(p[0]) != i or room >= 0 and int(p[1]) != room)
	var by := share(i)
	for r in (h.rooms as Array).size():
		if room >= 0 and r != room:
			continue
		plans.append([i, r, set_, by[r]])
	h.erase("tight")
	h.set = set_
	if s().depot == Vector3.INF or s().depot.distance_to((h.t as Transform3D).origin) > 45.0:
		c._move_store(h)
	_lack.clear()
	return ""


func s() -> Squad:
	return c.s


func busy() -> bool:
	return not jobs.is_empty() or not plans.is_empty()


func note() -> String:
	return Lang.t("Обстановка: осталось %d") % jobs.size() if not jobs.is_empty() else ""


## Сколько спальных мест должно стать в каждой комнате: на весь отряд и на игрока, а не сколько влезет. Соседние дома отряда, которые
## ещё не обставлены, берут свою долю, обставленные - уже взяли. В каждой комнате хотя бы одно.
func share(i: int) -> PackedInt32Array:
	var h: Dictionary = c.houses[i]
	var rooms := (h.rooms as Array).size()
	var need := s().mates.size() + 1
	var bare := rooms
	for k in c.houses.size():
		var d: Dictionary = c.houses[k]
		if k == i or (d.t as Transform3D).origin.distance_to((h.t as Transform3D).origin) > Cabin.REACH:
			continue
		if d.has("set"):
			need -= c.spots(d).size() + jobs.filter(func(j: Dictionary) -> bool: return int(j.h) == k and j.item in BEDS).size()
		elif d.o.kind != "own":
			bare += (d.rooms as Array).size()
	need = maxi(ceili(float(need) * rooms / bare), rooms)
	var out := PackedInt32Array()
	for r in rooms:
		out.append(need / rooms + int(r < need % rooms))
	return out


## Как уложить need человек там, где просторно только room: [кроватей на полу, из них с нарами во втором ярусе]. lone - сколько
## кроватей уже стоит без второго яруса.
static func split(room: int, need: int, tiers: bool, lone := 0) -> Vector2i:
	var least := maxi(0, ceili((need - lone) * 0.5))
	var low := least if tiers else clampi(room, least, maxi(least, need))
	return Vector2i(low, maxi(0, need - low))


## Обстановка комнаты в стиле набора, как она встала бы в пустой: для картинки и сметы. Детали в осях дома.
func sample(i: int, set_: int, no: int) -> Array:
	var h: Dictionary = c.houses[i]
	var r: Dictionary = h.rooms[no]
	var q: Dictionary = SETS[set_]
	var room := {"c": r.c, "half": r.half, "use": q.use, "high": 2.35, "men": share(i)[no]}
	if q.has("trade"):
		room.trade = q.trade
	if r.has("hatch"):
		room.hatch = r.hatch
	if not r.has("hatch") or float((r.c as Vector3).y) < 1.0:
		room.door = r.door
	return _homely(Rooms.fit(room, q.style, q.rich, _own_no(i, no)))


## У каждой комнаты свой номер: соседние дома одного набора обставлены по-разному.
func _own_no(i: int, no: int) -> int:
	var o := (c.houses[i].t as Transform3D).origin
	return absi(hash([roundi(o.x), roundi(o.z)])) % 60 + no * 7


## Чего отряд сам не делает: металл. Вместо подсвечников - свечи, люстр и настенных светильников нет.
static func _homely(list: Array) -> Array:
	var out := []
	for q: Array in list:
		if q[0] in ["sconce", "chandelier", "chandelier_wheel"] or q[0] == "beam" and (q[3] as Dictionary).has("room"):
			continue
		if q[0] in ["candlestick", "candelabra"]:
			var x: Transform3D = q[1]
			var low: float = x.origin.y - Lamps.low(q[0])
			q = ["candle", Transform3D(x.basis, Vector3(x.origin.x, low + Lamps.low("candle"), x.origin.z)), Items.get_def("candle").part.size, q[3]]
		out.append(q)
	return out


## Название и цена вещи из чертежа: у домашней утвари свои.
static func key_of(q: Array) -> String:
	return str((q[3] as Dictionary).get("nook", q[0])).rstrip("0123456789")


static func cost_of(id: String) -> Dictionary:
	return Nooks.cost(id) if Nooks.KIND.has(id) else COST.get(id, {"stone": 12} if id in ["stove", "hearth"] else {"plank": 5})


static func title_of(id: String) -> String:
	return Lang.t("второй ярус нар") if id == "bunk" else Lang.low(Nooks.title(id) if Nooks.KIND.has(id) else Items.title(id))


## Что и сколько понадобится на дом (или комнату room): для страницы, без замера комнат.
func guess(i: int, set_: int, room := -1) -> Dictionary:
	var h: Dictionary = c.houses[i]
	if SETS[set_].has("style"):
		var made := {}
		for r in (h.rooms as Array).size():
			if room < 0 or r == room:
				for q: Array in sample(i, set_, r):
					var k := key_of(q)
					made[k] = int(made.get(k, 0)) + 1
		return made
	var by := share(i)
	var rooms := by.size()
	var list := {}
	var had := c.spots(h).size()
	for r in rooms:
		var q := split(int(h.rooms[r].get("beds", 2)), by[r], h.o.kind == "barrack")
		if set_ == 0:
			q = Vector2i(by[r], 0)
		for n: Array in [["bedroll" if set_ == 0 else "bed", q.x], ["bunk", q.y]]:
			var more := maxi(0, int(n[1]) - had)
			had = maxi(0, had - int(n[1]))
			if more > 0:
				list[n[0]] = int(list.get(n[0], 0)) + more
	if set_ > 0:
		list.merge({"table": rooms, "candle": rooms, "chest": rooms, "bench" if set_ == 1 else "chair": rooms * (1 if set_ == 1 else 2), "oven_small" if set_ == 1 else "oven_range": rooms})
	if set_ > 1:
		list.merge({"shelf": rooms, "barrel": rooms, "rug": rooms, "lamp_dish": rooms})
	return list


static func price(list: Dictionary) -> Dictionary:
	var out := {}
	for id: String in list:
		var cost := cost_of(id)
		for r: String in cost:
			out[r] = int(out.get(r, 0)) + int(cost[r]) * int(list[id])
	return out


## Сырьё на то, что уже решено поставить.
func bill() -> Dictionary:
	var out := {}
	for j in jobs:
		if not _busy.has(j.i):
			var cost: Dictionary = j.get("cost", COST[j.item])
			for id: String in cost:
				out[id] = int(out.get(id, 0)) + int(cost[id])
	return out


# --- замер комнаты


class Grid:
	var nx := 0
	var nz := 0
	var a := Vector2.ZERO  # угол комнаты в осях дома
	var d := Vector2.ONE  # размер клетки
	var y := 0.0  # пол
	var g := PackedByteArray()
	var start := Vector2i.ZERO
	var must: Array = []  # к чему должен остаться проход: Rect2i
	var _sum := PackedInt32Array()  # сколько свободных клеток левее и выше
	var _full := PackedInt32Array()  # то же для занятых, вместе с каймой в клетку вокруг комнаты: стена за краем - тоже опора

	func twin() -> Grid:
		var q := Grid.new()
		q.nx = nx
		q.nz = nz
		q.a = a
		q.d = d
		q.y = y
		q.g = g.duplicate()
		q.start = start
		q.must = must.duplicate()
		return q

	func at(i: int, j: int) -> int:
		return g[j * nx + i] if i >= 0 and j >= 0 and i < nx and j < nz else 0

	func mid(i: float, j: float) -> Vector2:
		return a + Vector2(i, j) * d

	func cell(p: Vector2) -> Vector2i:
		var q := (p - a) / d
		return Vector2i(clampi(floori(q.x), 0, nx - 1), clampi(floori(q.y), 0, nz - 1))

	func fill(r: Rect2, v: int, only := -1) -> void:
		var lo := cell(r.position + d * 0.35)
		var hi := cell(r.end - d * 0.35)
		if r.end.x < a.x or r.end.y < a.y or r.position.x > a.x + nx * d.x or r.position.y > a.y + nz * d.y:
			return
		for j in range(lo.y, hi.y + 1):
			for i in range(lo.x, hi.x + 1):
				if only < 0 or g[j * nx + i] == only:
					g[j * nx + i] = v

	## Сколько свободных клеток в прямоугольнике: таблица сумм, чтобы перебор мест не считал их заново.
	func sum_up() -> void:
		_sum.resize((nx + 1) * (nz + 1))
		_sum.fill(0)
		for j in nz:
			var line := 0
			for i in nx:
				line += int(g[j * nx + i] == 1)
				_sum[(j + 1) * (nx + 1) + i + 1] = _sum[j * (nx + 1) + i + 1] + line
		_full.resize((nx + 3) * (nz + 3))
		_full.fill(0)
		for j in nz + 2:
			var line := 0
			for i in nx + 2:
				line += int(i == 0 or j == 0 or i > nx or j > nz or g[(j - 1) * nx + i - 1] == 0)
				_full[(j + 1) * (nx + 3) + i + 1] = _full[j * (nx + 3) + i + 1] + line

	func open(i: int, j: int, w: int, l: int) -> int:
		var i0 := clampi(i, 0, nx)
		var j0 := clampi(j, 0, nz)
		var i1 := clampi(i + w, 0, nx)
		var j1 := clampi(j + l, 0, nz)
		return _sum[j1 * (nx + 1) + i1] - _sum[j0 * (nx + 1) + i1] - _sum[j1 * (nx + 1) + i0] + _sum[j0 * (nx + 1) + i0]

	## Сколько клеток занято в прямоугольнике: край комнаты и клетка за ним годятся, дальше не смотрят.
	func shut(i: int, j: int, w: int, l: int) -> int:
		var m := nx + 3
		var a0 := (j + 1) * m
		var a1 := (j + 1 + l) * m
		return _full[a1 + i + 1 + w] - _full[a0 + i + 1 + w] - _full[a1 + i + 1] + _full[a0 + i + 1]

	## Где пройдёт человек: 1 - квадрат в три клетки с этим углом свободен.
	func lanes() -> PackedByteArray:
		var out := PackedByteArray()
		out.resize(nx * nz)
		var deep := PackedInt32Array()  # сколько рядов подряд вниз отсюда годны на всю ширину прохода
		deep.resize(nx)
		for j in range(nz - 1, -1, -1):
			var run := 0
			for i in range(nx - 1, -1, -1):
				run = run + 1 if g[j * nx + i] != 0 else 0
				deep[i] = deep[i] + 1 if run >= WALK else 0
				out[j * nx + i] = int(deep[i] >= WALK)
		return out

	## Проход шириной в три клетки: куда можно дойти от двери. -1 - никак, иначе откуда пришёл.
	func flood() -> PackedInt32Array:
		var from := PackedInt32Array()
		from.resize(nx * nz)
		from.fill(-1)
		var s := _near_start()
		if s < 0:
			return from
		from[s] = s
		var free := lanes()
		var line := PackedInt32Array([s])
		var k := 0
		while k < line.size():
			var q := line[k]
			k += 1
			var i := q % nx
			if i < nx - 1 and from[q + 1] < 0 and free[q + 1]:
				from[q + 1] = q
				line.append(q + 1)
			if i > 0 and from[q - 1] < 0 and free[q - 1]:
				from[q - 1] = q
				line.append(q - 1)
			if q + nx < free.size() and from[q + nx] < 0 and free[q + nx]:
				from[q + nx] = q
				line.append(q + nx)
			if q >= nx and from[q - nx] < 0 and free[q - nx]:
				from[q - nx] = q
				line.append(q - nx)
		return from

	func wide(i: int, j: int) -> bool:
		for v in range(j, j + WALK):
			for u in range(i, i + WALK):
				if g[v * nx + u] == 0:
					return false
		return true

	func _near_start() -> int:
		var best := -1
		var bd := 99
		for j in range(maxi(0, start.y - 5), mini(nz - WALK + 1, start.y + 4)):
			for i in range(maxi(0, start.x - 5), mini(nx - WALK + 1, start.x + 4)):
				var e := absi(i - start.x) + absi(j - start.y)
				if e < bd and wide(i, j):
					bd = e
					best = j * nx + i
		return best

	## Клетка прохода вплотную к этой вещи, ближняя к её середине; -1 - не подойти.
	func side(from: PackedInt32Array, r: Rect2i) -> int:
		var best := -1
		var bd := 1e9
		var o := Vector2(r.position) + Vector2(r.size) * 0.5 - Vector2.ONE * WALK * 0.5
		for j in range(maxi(0, r.position.y - WALK), mini(nz - WALK + 1, r.end.y + 1)):
			for i in range(maxi(0, r.position.x - WALK), mini(nx - WALK + 1, r.end.x + 1)):
				var e := (Vector2(i, j) - o).length()
				if from[j * nx + i] >= 0 and e < bd:
					bd = e
					best = j * nx + i
		return best

	func ok() -> bool:
		var from := flood()
		return must.all(func(r: Rect2i) -> bool: return side(from, r) >= 0)


## Клетки комнаты: где есть пол и ничего не стоит.
func survey(h: Dictionary, r: Dictionary) -> Grid:
	var q := Grid.new()
	var o: Vector3 = r.c
	var half: Vector2 = r.half
	q.nx = maxi(4, roundi(half.x * 2.0 / CELL))
	q.nz = maxi(4, roundi(half.y * 2.0 / CELL))
	q.d = Vector2(half.x * 2.0 / q.nx, half.y * 2.0 / q.nz)
	q.a = Vector2(o.x, o.z) - half
	q.g.resize(q.nx * q.nz)
	var t: Transform3D = h.t
	var hit := G.ray(t * (o + Vector3(0, 0.6, 0)), t * (o - Vector3(0, 0.5, 0)), G.LAYER_BUILD)
	q.y = ((t.affine_inverse() * (hit.position as Vector3)).y if not hit.is_empty() else o.y)
	var box := BoxShape3D.new()
	box.size = Vector3(q.d.x * 0.8, 1.25, q.d.y * 0.8)
	var sp := PhysicsShapeQueryParameters3D.new()
	sp.shape = box
	sp.collision_mask = G.LAYER_BUILD | G.LAYER_TERRAIN | G.LAYER_TREE
	var space := G.game.get_world_3d().direct_space_state
	for j in q.nz:
		for i in q.nx:
			var m := q.mid(i + 0.5, j + 0.5)
			var p := t * Vector3(m.x, q.y, m.y)
			sp.transform = Transform3D(t.basis, p + Vector3(0, 0.92, 0))
			# Второй луч рядом: первый мог уйти в щель между досками пола.
			var ok := [Vector3.ZERO, Vector3(0.05, 0, 0.06)].any(func(o_: Vector3) -> bool: return not G.ray(p + o_ + Vector3(0, 0.5, 0), p + o_ - Vector3(0, 0.45, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty()) and space.intersect_shape(sp, 1).is_empty()
			q.g[j * q.nx + i] = FREE if ok else 0
	# Низкое (лежанки, сундуки) лучом поверху не видно.
	var inv := t.affine_inverse()
	for id in G.build.structure.near(t * (o + Vector3(0, 0.5, 0)), half.length()):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.fix == "" or p.item in ["rug", "door", "window", "shutter"] or p.fix == "lamp":
			continue
		var x := inv * p.xf
		if x.origin.y > q.y - 0.2 and x.origin.y < q.y + 1.2:
			q.fill(_rect(x, p.size), 0)
	for f: Fire in G.fires.list:
		var x := inv * f.global_position
		if Vector2(x.x, x.z).distance_to(Vector2(o.x, o.z)) < half.length() and f.boxed() and x.y < q.y - 1.0:
			q.fill(Rect2(x.x - 0.3, x.z - 0.3, 0.7, 0.7), 0)  # труба от печи снизу
	# У двери и у лаза не ставят ничего.
	for d: Dictionary in h.rooms:
		if absf((d.door as Vector3).y - o.y) < 0.8 and absf((d.door as Vector3).x - o.x) < half.x + 0.3:
			var z := (d.door as Vector3).z
			var into := 1.0 if o.z > z else -1.0
			q.fill(Rect2((d.door as Vector3).x - 0.62, minf(z, z + into * 1.45), 1.24, 1.45), PASS, FREE)
	var from: Vector3 = (r.way as PackedVector3Array)[0]
	q.fill(Rect2(from.x - 0.4, from.z - 0.4, 0.8, 0.8), PASS, FREE)
	q.start = q.cell(Vector2(from.x, from.z) - q.d * (WALK - 1) * 0.5)
	if r.has("hatch"):
		q.fill(Rect2((r.hatch as Vector2) - Vector2(1.05, 1.05), Vector2(2.1, 2.1)), PASS, FREE)
		if o.y < 1.0:
			var u := q.cell(r.hatch - Vector2(0.75, 0.3))
			q.must.append(Rect2i(u, Vector2i.ONE))
	if q.y < 1.0 or not r.has("hatch"):
		var u := q.cell(Vector2((r.door as Vector3).x, (r.door as Vector3).z + 0.5 * signf(o.z - (r.door as Vector3).z)))
		q.must.append(Rect2i(u, Vector2i.ONE))
	return q


static func _rect(x: Transform3D, size: Vector3) -> Rect2:
	var b := x.basis.orthonormalized()
	var e := Vector2(absf(b.x.x) * size.x + absf(b.z.x) * size.z, absf(b.x.z) * size.x + absf(b.z.z) * size.z)
	return Rect2(Vector2(x.origin.x, x.origin.z) - e * 0.5, e)


## Лучшее место для вещи спинкой к стене: {t, r}. score(середина, номер стороны) - чем меньше, тем лучше.
func _place(q: Grid, size: Vector3, score: Callable, wall := true) -> Dictionary:
	q.sum_up()
	var list := []
	for k in 4:
		var w := maxi(1, ceili((size.x if k % 2 == 0 else size.z) / q.d.x - 0.12))
		var l := maxi(1, ceili((size.z if k % 2 == 0 else size.x) / q.d.y - 0.12))
		for j in q.nz - l + 1:
			for i in q.nx - w + 1:
				if q.open(i, j, w, l) < w * l:
					continue
				if wall:
					var edge := w if k % 2 == 0 else l
					var behind := q.shut(i, j + l, w, 1) if k == 0 else q.shut(i + w, j, 1, l) if k == 1 else q.shut(i, j - 1, w, 1) if k == 2 else q.shut(i - 1, j, 1, l)
					if behind < edge * 0.7:
						continue
					var back := q.open(i, j + l, w, 1) if k == 0 else q.open(i + w, j, 1, l) if k == 1 else q.open(i, j - 1, w, 1) if k == 2 else q.open(i - 1, j, 1, l)
					if back > edge * 0.3:
						continue
				var solid := [q.shut(i, j + l, w, 1), q.shut(i + w, j, 1, l), q.shut(i, j - 1, w, 1), q.shut(i - 1, j, 1, l)]
				var m := q.mid(i + w * 0.5, j + l * 0.5)
				var e := float(score.call(m, k))
				# В углу и бок о бок вещи занимают меньше места.
				for n in 4:
					if n != k and int(solid[n]) >= (w if n % 2 == 0 else l) * 0.7:
						e -= 0.6
				list.append([e, i, j, w, l, k])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n in mini(list.size(), 16):
		var e: Array = list[n]
		var r := Rect2i(e[1], e[2], e[3], e[4])
		var was := q.g.duplicate()
		for j in range(r.position.y, r.end.y):
			for i in range(r.position.x, r.end.x):
				q.g[j * q.nx + i] = 0
		q.must.append(r)
		if q.ok():
			return {"t": _seat(q, r, size, e[5]), "r": r, "k": e[5]}
		q.must.pop_back()
		q.g = was
	return {}


func _solid(q: Grid, i: int, j: int, w: int, l: int) -> int:
	var n := 0
	for v in range(j, j + l):
		for u in range(i, i + w):
			n += int(q.at(u, v) == 0)
	return n


## Место вещи внутри занятых клеток: спинкой вплотную к стене, а боком - к тому соседу, что рядом.
static func _seat(q: Grid, r: Rect2i, size: Vector3, k: int) -> Transform3D:
	var lo := q.mid(r.position.x, r.position.y)
	var hi := q.mid(r.end.x, r.end.y)
	var e := Vector2(size.x, size.z) if k % 2 == 0 else Vector2(size.z, size.x)
	var m := (lo + hi) * 0.5
	match k:
		0:
			m.y = hi.y - e.y * 0.5 - 0.02
		1:
			m.x = hi.x - e.x * 0.5 - 0.02
		2:
			m.y = lo.y + e.y * 0.5 + 0.02
		3:
			m.x = lo.x + e.x * 0.5 + 0.02
	return Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3(m.x, q.y + size.y * 0.5, m.y))


# --- что куда


## Придумать обстановку одной комнаты и поставить её в очередь.
func _plan(i: int, no: int, set_: int, most: int) -> void:
	var h: Dictionary = c.houses[i]
	var r: Dictionary = h.rooms[no]
	var t: Transform3D = h.t
	# Соломенные лежанки уступают место кроватям.
	var had := 0
	var old: Array = []  # кровати, которые уже стоят, в осях дома
	for p: Build.Piece in c.spots(h, r):
		if p.item == "bedroll" and set_ > 0 and p.data.has("cab"):
			G.build.lifting = true
			G.build.remove(p.id)
			G.build.lifting = false
			s().add("fiber", 4)
		else:
			had += 1
			if p.item == "bed" and p.data.has("cab") and not str(p.data.get("nook", "")).begins_with("canopy") and not str(p.data.get("nook", "")).begins_with("boxbed"):
				old.append(t.affine_inverse() * p.xf)
	# Над какими ещё нет второго яруса.
	var lone := old.filter(func(x: Transform3D) -> bool: return x.origin.y < (r.c as Vector3).y + 0.8 and not old.any(func(y: Transform3D) -> bool: return y.origin.y > x.origin.y + 0.5 and G.flat(y.origin - x.origin).length() < 0.3))
	var need := maxi(0, most - had)
	var clean := survey(h, r)
	if SETS[set_].has("style"):
		_style(i, no, set_, need, clean)
		return
	var q := clean
	var door := Vector2((r.door as Vector3).x, (r.door as Vector3).z)
	if r.has("hatch") and float((r.c as Vector3).y) > 1.0:
		door = r.hatch
	var mid := Vector2((r.c as Vector3).x, (r.c as Vector3).z)
	var stove := Vector2.INF
	var made: Array = []
	var put := func(id: String, x: Transform3D, data := {}) -> void:
		made.append({"h": i, "r": no, "item": id, "t": x, "data": data, "i": _next})
		_next += 1
	var beds: Array = []
	var short := 0
	# Место каждому важнее стола и печи: не поместились все - раскладываем заново, без стола, потом и без печи.
	for tight in 3:
		made.clear()
		beds.clear()
		stove = Vector2.INF
		q = clean.twin()
		if set_ > 0 and tight < 2 and not _has_stove(h, r):
			var id := "oven_small" if set_ == 1 else "oven_range"
			var body: Vector3 = Oven.of(id).body
			var e := _place(q, body + Vector3(0.12, 0, 0.12), func(m: Vector2, _k: int) -> float: return -m.distance_to(door) * 0.35 + absf(m.x - mid.x) * -0.2)
			if not e.is_empty():
				var x: Transform3D = e.t
				x.origin.y = q.y
				stove = Vector2(x.origin.x, x.origin.z)
				put.call(id, x)
		var room := func(bed: String, want: int) -> void:
			var size: Vector3 = Items.get_def(bed).part.size
			while beds.size() < want:
				var e := _place(q, size + Vector3(0.10, 0, 0.04), func(m: Vector2, k: int) -> float: return -m.distance_to(door) * 0.30 + (0.0 if k % 2 == 0 else 0.35) + (3.0 if stove != Vector2.INF and m.distance_to(stove) < 1.2 else 0.0))
				if e.is_empty():
					return
				beds.append(e)
				put.call(bed, e.t)
		# В бараке спят в два яруса: так остаётся место для стола. В избе второй ярус - когда кроватям тесно.
		var tiers: bool = h.o.get("kind", "") == "barrack"
		var low := split(int(r.get("beds", 2)) - had, need, tiers, lone.size()).x if set_ > 0 else need
		var table := {}
		# Стол ставят раньше последней кровати: иначе на него не останется места.
		room.call("bed" if set_ > 0 else "bedroll", maxi(1, low - 1) if set_ > 0 and not tiers and low > 0 else low)
		if set_ > 0 and tight == 0:
			table = _place(q, Items.get_def("table").part.size, func(m: Vector2, _k: int) -> float: return m.distance_to(mid) * 0.15 + absf(m.distance_to(door) - 1.8) * 0.3)
		room.call("bed" if set_ > 0 else "bedroll", low)
		short = need - beds.size()
		if set_ > 0:
			var under := beds.map(func(e: Dictionary) -> Transform3D: return e.t) + lone
			for n in mini(short, under.size()):
				put.call("bunk", (under[n] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, TIER, 0)))
				short -= 1
			# И на нары не хватило: лежанки вдоль стен.
			var n := beds.size()
			room.call("bedroll", n + maxi(0, short))
			short -= beds.size() - n
		if not table.is_empty():
			var x: Transform3D = table.t
			put.call("table", x)
			put.call("candle", _on(x, "table", "candle", Vector3(-0.35, 0, 0.12)), {"on": false, "left": 1.0, "cab": 1})
			_seats(q, x, set_, put)
		if short <= 0:
			break
	if short > 0:
		_pass_on(i, h, short)
	if set_ > 0:
		var cs: Vector3 = Items.get_def("chest").part.size
		var e := _place(q, cs, func(m: Vector2, _k: int) -> float: return _nearest(beds, m) * 0.5 - m.distance_to(door) * 0.1)
		if not e.is_empty():
			put.call("chest", e.t, {"items": []})
			if set_ > 1:
				put.call("lamp_dish", _on(e.t, "chest", "lamp_dish", Vector3(0.2, 0, 0)), {"on": false, "left": 1.0, "cab": 1})
	if set_ > 1:
		var bs: Vector3 = Items.get_def("barrel").part.size
		var e := _place(q, bs, func(m: Vector2, _k: int) -> float: return m.distance_to(stove if stove != Vector2.INF else door) * 0.4)
		if not e.is_empty():
			put.call("barrel", e.t, {"items": []})
		_shelf(h, r, q, stove, put)
		var rs: Vector3 = Items.get_def("rug").part.size
		q.sum_up()
		var best := Vector2.INF
		var bd := 1e9
		var w := ceili(rs.x / q.d.x - 0.2)
		var l := ceili(rs.z / q.d.y - 0.2)
		for j in q.nz - l + 1:
			for k in q.nx - w + 1:
				if _solid(q, k, j, w, l) == 0:
					var m := q.mid(k + w * 0.5, j + l * 0.5)
					if m.distance_to(mid) < bd and m.distance_to(door) > 0.9:
						bd = m.distance_to(mid)
						best = m
		if best != Vector2.INF:
			put.call("rug", Transform3D(Basis.IDENTITY, Vector3(best.x, q.y + rs.y * 0.5, best.y)))
	# Дорожки к кроватям - в обход всего, что здесь встанет.
	var from := q.flood()
	var paths := []
	for e: Dictionary in beds:
		paths.append([(e.t as Transform3D).origin, _path(q, from, q.side(from, e.r))])  # и для того, кто спит над ним
	for was: Array in r.get("paths", []):
		if not paths.any(func(p: Array) -> bool: return (p[0] as Vector3).distance_to(was[0]) < 0.3):
			paths.append(was)
	r.paths = paths
	r.fit = set_
	jobs.append_array(made)
	if jobs.is_empty() and plans.is_empty():
		_done(h)
	c._beds_t = 0


## Комната в выбранном стиле: места ищет Rooms по обмеру, а не по чертежу. Кому не хватило кровати, тому второй ярус или лежанка.
func _style(i: int, no: int, set_: int, need: int, q: Grid) -> void:
	var h: Dictionary = c.houses[i]
	var r: Dictionary = h.rooms[no]
	var look: Dictionary = SETS[set_]
	var inv := (h.t as Transform3D).affine_inverse()
	var o: Vector3 = Vector3((r.c as Vector3).x, q.y, (r.c as Vector3).z)
	var room := {"c": o, "half": r.half, "use": look.use, "high": 2.35, "men": need, "grid": q, "cold": _has_stove(h, r)}
	if look.has("trade"):
		room.trade = look.trade
	if r.has("hatch"):
		room.hatch = r.hatch
	if not r.has("hatch") or float((r.c as Vector3).y) < 1.0:
		room.door = r.door
	# Окна, двери и то, что уже висит, - с настоящих стен.
	var list := []
	for id in G.build.structure.near((h.t as Transform3D) * (o + Vector3(0, 1.2, 0)), (r.half as Vector2).length() + 0.6):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.item in ["window", "shutter", "door"]:
			list.append([p.item, inv * p.xf, p.size, p.data])
	Rooms.openings(list, room)
	var plan := Rooms.Plan.new(room, look.style, look.rich, _own_no(i, no))
	for id in G.build.structure.near((h.t as Transform3D) * (o + Vector3(0, 1.4, 0)), (r.half as Vector2).length() + 0.4):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("cab") and p.data.get("nail", false) and (inv * p.xf).origin.y > q.y + 0.9:
			plan.busy_wall(inv * p.xf, p.size)
	plan.furnish()
	var rest: bool = look.use in ["live", "bed", "guard"]
	while rest and plan.beds.size() < need and not plan.bed("lavka0" if look.style == "wood" else "cot%d" % (no % 5), func(m: Vector2, _k: int) -> float: return -m.distance_to(plan.door) * 0.3).is_empty():
		pass
	var made := []
	for e: Array in _homely(plan.out + ([] if plan.fire.is_empty() else [[plan.fire.kind, plan.fire.t, Vector3(1.0, 0.9, 1.0), {"fire": plan.fire.flue}]])):
		var data: Dictionary = (e[3] as Dictionary).duplicate()
		data.erase("room")
		if Items.get_def(e[0]).get("part", {}).get("fix", "") == "lamp":
			data = {"on": false, "left": 1.0, "cab": 1, "perch": 1}
		elif e[0] in ["shelf", "barrel"]:
			data.items = []
		made.append({"h": i, "r": no, "item": e[0], "t": e[1], "data": data, "cost": cost_of(key_of(e)).duplicate(), "i": _next})
		_next += 1
	var short := need - plan.beds.size()
	if rest:
		# Над простой кроватью помещается второй ярус, над кроватью с пологом - нет.
		for b: Array in plan.beds:
			var job: Array = made.filter(func(j: Dictionary) -> bool: return j.t == b[0])
			if short > 0 and not job.is_empty() and Nooks.base(job[0].data.get("nook", "")) in ["lavka", "cot"]:
				made.append({"h": i, "r": no, "item": "bunk", "t": (b[0] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, TIER, 0)), "data": {}, "i": _next})
				_next += 1
				short -= 1
		while short > 0 and not plan.bed("bedroll", func(_m: Vector2, _k: int) -> float: return 0.0).is_empty():
			made.append({"h": i, "r": no, "item": "bedroll", "t": (plan.out[-1] as Array)[1], "data": {}, "i": _next})
			_next += 1
			short -= 1
	if short > 0:
		_pass_on(i, h, short)
	var from := q.flood()
	var paths := []
	for b: Array in plan.beds:
		paths.append([(b[0] as Transform3D).origin, _path(q, from, q.side(from, b[1]))])
	for was: Array in r.get("paths", []):
		if not paths.any(func(p: Array) -> bool: return (p[0] as Vector3).distance_to(was[0]) < 0.3):
			paths.append(was)
	r.paths = paths
	r.fit = set_
	jobs.append_array(made)
	if jobs.is_empty() and plans.is_empty():
		_done(h)
	c._beds_t = 0


## Всё равно тесно: остальных - в следующую комнату этого дома.
func _pass_on(i: int, h: Dictionary, short: int) -> void:
	var next := plans.filter(func(p: Array) -> bool: return int(p[0]) == i and p.size() > 3)
	if next.is_empty():
		h.tight = int(h.get("tight", 0)) + short
	else:
		next[0][3] = int(next[0][3]) + short


static func _nearest(list: Array, m: Vector2) -> float:
	var d := 9.0
	for e: Dictionary in list:
		d = minf(d, Vector2((e.t as Transform3D).origin.x, (e.t as Transform3D).origin.z).distance_to(m))
	return d


func _has_stove(h: Dictionary, r: Dictionary) -> bool:
	var o := (h.t as Transform3D) * (r.c as Vector3)
	return G.fires.list.any(func(f: Fire) -> bool: return f.boxed() and absf(f.global_position.y - o.y) < 1.2 and G.flat(f.global_position - o).length() < (r.half as Vector2).length())


## Мелочь на крышке стола или сундука.
static func _on(x: Transform3D, under: String, id: String, off: Vector3) -> Transform3D:
	var top := (Items.get_def(under).part.size as Vector3).y * 0.5
	return Transform3D(x.basis, x * Vector3(off.x, top + Lamps.low(id) - Lamps.REST, off.z))


## Скамья или стулья у стола с открытой стороны.
func _seats(q: Grid, x: Transform3D, set_: int, put: Callable) -> void:
	var id := "bench" if set_ == 1 else "chair"
	var size: Vector3 = Items.get_def(id).part.size
	var spots := [[Vector3(0, 0, -0.62), 0.0]] if set_ == 1 else [[Vector3(-0.32, 0, -0.68), 0.0], [Vector3(0.32, 0, -0.68), 0.0]]
	for p: Array in spots:
		var t := x * Transform3D(Basis(Vector3.UP, p[1]), p[0])
		t.origin.y = q.y + size.y * 0.5
		var r := _rect(t, size)
		var lo := q.cell(r.position + q.d * 0.3)
		var hi := q.cell(r.end - q.d * 0.3)
		var was := q.g.duplicate()
		var ok := true
		for j in range(lo.y, hi.y + 1):
			for i in range(lo.x, hi.x + 1):
				ok = ok and q.at(i, j) == FREE
				q.g[j * q.nx + i] = 0
		if ok and q.ok():
			put.call(id, t)
		else:
			q.g = was


## Полка на глухом куске стены, не над печью и не поперёк окна.
func _shelf(h: Dictionary, r: Dictionary, q: Grid, stove: Vector2, put: Callable) -> void:
	var t: Transform3D = h.t
	var size: Vector3 = Items.get_def("shelf").part.size
	var half: Vector2 = r.half
	var o: Vector3 = r.c
	var best := {}
	var bs := 1e9
	for k in 4:
		var out := Basis(Vector3.UP, k * PI * 0.5).z  # к стене
		var along := out.cross(Vector3.UP)
		var far := half.y if k % 2 == 0 else half.x
		var wide := half.x if k % 2 == 0 else half.y
		var u := -wide + 0.75
		while u <= wide - 0.75:
			var p := Vector3(o.x, q.y + 1.45, o.z) + along * u
			var deep := []
			for e: float in [-0.55, 0.0, 0.55]:
				for y: float in [-0.35, 0.35]:
					var a := t * (p + along * e + Vector3(0, y, 0))
					var hit := G.ray(a, a + t.basis * out * (far + 0.4), G.LAYER_BUILD)
					var b := G.build.piece_at(hit.collider, hit.shape) if not hit.is_empty() else null
					if b == null or b.data.has("poly") or b.fix != "":
						deep.clear()
						break
					deep.append(a.distance_to(hit.position))
				if deep.is_empty():
					break
			if deep.size() == 6 and absf((deep.max() as float) - (deep.min() as float)) < 0.25:
				var x := p + out * ((deep.min() as float) - size.z * 0.5 - 0.01)
				var m := Vector2(x.x, x.z)
				var e := m.distance_to(Vector2(o.x, o.z)) * 0.1 + (5.0 if stove != Vector2.INF and m.distance_to(stove) < 1.0 else 0.0) - m.distance_to(Vector2((r.door as Vector3).x, (r.door as Vector3).z)) * 0.1
				if e < bs:
					bs = e
					best = {"t": Transform3D(Basis(Vector3.UP, k * PI * 0.5 + PI), x)}
			u += 0.25
	if not best.is_empty():
		put.call("shelf", best.t, {"items": [], "nail": true})


## Точки от двери до клетки k, в осях дома.
func _path(q: Grid, from: PackedInt32Array, k: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	if k < 0:
		return out
	var cells: Array[Vector2i] = []
	while true:
		cells.append(Vector2i(k % q.nx, k / q.nx))
		if from[k] == k:
			break
		k = from[k]
	cells.reverse()
	# Спрямить: через свободное идут наискосок.
	var i := 0
	while i < cells.size():
		var m := q.mid(cells[i].x + WALK * 0.5, cells[i].y + WALK * 0.5)
		out.append(Vector3(m.x, q.y, m.y))
		if i == cells.size() - 1:
			break
		var j := cells.size() - 1
		while j > i + 1 and not _clear(q, cells[i], cells[j]):
			j -= 1
		i = j
	return out


static func _clear(q: Grid, a: Vector2i, b: Vector2i) -> bool:
	var n := maxi(absi(a.x - b.x), absi(a.y - b.y)) * 2
	for k in n + 1:
		var p := Vector2(a).lerp(Vector2(b), float(k) / n)
		if not q.wide(clampi(roundi(p.x), 0, q.nx - WALK), clampi(roundi(p.y), 0, q.nz - WALK)):
			return false
	return true


# --- работа


func tick(_dt: float) -> void:
	for k: int in _busy.keys():
		var q := s().person(_busy[k].m)
		_busy[k].t = int(_busy[k].t) + 1 if q == null or q._steps.is_empty() else 0
		if int(_busy[k].t) > 2:
			_drop(k)
	if plans.is_empty():
		return
	# По комнате за раз и только вблизи: мерить нужно по стоящим стенам. Пол щупаем не в самой середине: там бывает шов досок.
	var p: Array = plans[0]
	var o := (c.houses[p[0]].t as Transform3D).origin
	if o.distance_to(G.player.global_position) < 62.0 and G.build._region(Build.region_of(o + Vector3(0, 1, 0))).live and not G.ray(o + Vector3(0.23, 1.0, 0.17), o + Vector3(0.23, -1.0, 0.17), G.LAYER_BUILD).is_empty():
		plans.pop_front()
		_plan(p[0], p[1], p[2], p[3] if p.size() > 3 else int(c.houses[p[0]].rooms[p[1]].get("beds", 2)))


func _drop(k: int) -> void:
	_busy.erase(k)
	_hide(k)


func _hide(k: int) -> void:
	if _shown.has(k):
		if is_instance_valid(_shown[k]):
			(_shown[k] as Node).queue_free()
		_shown.erase(k)


func work(q: Person) -> Array:
	if not busy():
		s()._advance("furnish", s()._after())
		return []
	var m := (q.brain as Mate).m
	for j in jobs:
		if _busy.has(j.i):
			continue
		# Мелочь - только на стоящий стол или сундук.
		if j.item in ["candle", "lamp_dish", "bunk"] and jobs.any(func(o: Dictionary) -> bool: return o.h == j.h and o.r == j.r and o.item in (["bed"] if j.item == "bunk" else ["table", "chest"])):
			continue
		if (j.data as Dictionary).has("on") and jobs.any(func(o: Dictionary) -> bool: return o.h == j.h and o.r == j.r and not (o.data as Dictionary).has("on")):
			continue  # свечи - напоследок, когда есть на что поставить
		if not (j.data as Dictionary).has("nook") and s().count(j.item) > 0 and Items.get_def(j.item).has("part"):
			s().add(j.item, -1)
			_busy[j.i] = {"m": m, "t": 0}
			return _bring(q, j, {j.item: 1}, true)
		var need_: Dictionary = j.get("cost", COST[j.item])
		if s().spend(need_):
			_busy[j.i] = {"m": m, "t": 0}
			return _bring(q, j, need_, false)
	var need := bill()
	if need.has("plank"):
		need.log = maxi(0, ceili((int(need.plank) - s().count("plank")) / 4.0))
	for id: String in need:
		if s().count(id) < int(need[id]) and not (id == "plank" and s().count("log") == 0 and need.log > 0 and q.seed_v % 3 == 0):
			var got := Stowage.draw(s(), q, id, 12)
			if got.is_empty():
				got = s().work(q, id) if id in ["log", "plank", "stone", "fiber"] else s()._craft(q, id)
			if not got.is_empty():
				return got
			_lack[id] = int(_lack.get(id, 0)) + 1
			if int(_lack[id]) > 10:
				_lack.erase(id)
				_instead(id)
	return []


var _lack: Dictionary = {}  # сырьё -> сколько раз его не нашли


## Рядом нет глины или волокна: светят свечой, а вместо соломы и ткани кладут доску.
func _instead(id: String) -> void:
	for j in jobs:
		var cost: Dictionary = (j.get("cost", COST[j.item]) as Dictionary).duplicate()
		if _busy.has(j.i) or not cost.has(id):
			continue
		if j.item == "lamp_dish":
			j.item = "candle"
			continue
		cost.plank = int(cost.get("plank", 0)) + maxi(1, ceili(int(cost[id]) / 4.0))
		cost.erase(id)
		j.cost = cost


## Смастерить у склада, занести и поставить.
func _bring(q: Person, j: Dictionary, paid: Dictionary, ready: bool) -> Array:
	var h: Dictionary = c.houses[j.h]
	var r: Dictionary = h.rooms[j.r]
	var t: Transform3D = h.t
	var spot := t * (j.t as Transform3D).origin
	var k: int = j.i
	var id: String = "bed" if j.item == "bunk" else str(j.item)
	var oven: bool = id.begins_with("oven_") or (j.data as Dictionary).has("fire")
	var bench := s()._by_depot(q) + ((s()._by_depot(q) - s().depot) * Vector3(1, 0, 1)).normalized() * 0.9
	bench.y = G.world.top(bench.x, bench.z)
	paid = paid.duplicate()  # поставил - пусто: см. Squad.in_hand
	var undo := func() -> void:
		if _busy.has(k):
			_drop(k)
			for e: String in paid:
				s().add(e, int(paid[e]))
	var steps := []
	if not oven and not ready:
		# Сперва пилят, потом сколачивают, и вещь уже видна.
		var soft: bool = id in ["bedroll", "rug", "candle", "lamp_dish"]
		steps.append({"go": s()._by_depot(q), "r": 1.6, "do": "bail" if soft else "saw", "t": 3.0, "face": bench, "carry": "", "undo": undo, "fn": func() -> void: _show(k, id, bench)})
		steps.append({"go": Vector3.INF, "r": 1.6, "do": "bail" if soft else "build", "t": 3.5, "face": bench, "carry": "", "fn": Callable()})
	steps.append({"go": s()._by_depot(q), "r": 1.7, "do": "lift", "t": 0.6, "face": bench if not oven else s().depot, "carry": "", "undo": undo if ready or oven else Callable(func() -> void: pass), "fn": func() -> void: _hide(k)})
	var way := c.way_in(h, r)
	way.append_array(_reach(h, r, spot))
	var trip := Trip.work(way, [{"t": 12.0 if oven else 1.4, "face": spot, "fn": func() -> void:
		paid.clear()
		_put(j), "undo": undo}], "stone" if oven else id)
	trip.hold = _grip(id)
	steps.append({"go": way[0], "r": 0.9, "do": "drop", "t": 0.05, "carry": "stone" if oven else id, "fn": Callable()})
	steps.append({"go": Vector3.INF, "r": 1.0, "do": "build", "t": 0.0, "carry": "", "ride": func(p: Person, dt: float) -> bool: return trip.go(p, dt), "undo": func() -> void:
		var down := trip.drop(q)
		if down and q.brain is Mate:
			(q.brain as Mate).trip = down, "fn": Callable()})
	for st: Dictionary in steps:
		st.due = paid
	return steps


## Дорожка по комнате к месту вещи: по нынешним, ещё не занятым клеткам, до расстояния вытянутой руки.
func _reach(h: Dictionary, r: Dictionary, spot: Vector3) -> PackedVector3Array:
	var t: Transform3D = h.t
	var q := survey(h, r)
	var from := q.flood()
	var l := t.affine_inverse() * spot
	var u := q.cell(Vector2(l.x, l.z))
	var best := -1
	var bd := 1e9
	for k in from.size():
		if from[k] < 0:
			continue
		var m := q.mid(k % q.nx + WALK * 0.5, k / q.nx + WALK * 0.5)
		var d := absf(m.distance_to(Vector2(l.x, l.z)) - 0.95)
		if d < bd:
			bd = d
			best = k
	var out := PackedVector3Array()
	for p in _path(q, from, best):
		out.append(t * p)
	return out if not out.is_empty() else PackedVector3Array([t * Vector3(q.mid(u.x, u.y).x, q.y, q.mid(u.x, u.y).y)])


## Как несут: большое над головой, остальное перед собой.
static func _grip(id: String) -> Transform3D:
	var d: Dictionary = Items.get_def(id)
	if not d.has("part"):
		return Transform3D()
	var z: Vector3 = d.part.size
	if maxf(z.x, z.z) > 1.15:
		return Transform3D(Basis.IDENTITY if z.z >= z.x else Basis(Vector3.UP, PI * 0.5), Vector3(0, 1.80, 0.0))
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.72 + (0.0 if d.part.mesh in Build.MID else 0.0), -0.24 - z.z * 0.5))


func _show(k: int, id: String, at: Vector3) -> void:
	_hide(k)
	var n := G.item_model({"id": id, "n": 1}, G.folk)
	n.global_position = at + (Vector3(0, (Items.get_def(id).part.size as Vector3).y * 0.5, 0) if (Items.get_def(id).part.mesh as String) in Build.MID else Vector3.ZERO)
	_shown[k] = n
	G.snd.at("place_wood2", at, -7.0)


func _put(j: Dictionary) -> void:
	_drop(j.i)
	jobs.erase(j)
	var x := (c.houses[j.h].t as Transform3D) * (j.t as Transform3D)
	var id: String = j.item
	if (j.data as Dictionary).has("fire"):
		var f := Rooms.kindle(id, x, j.data)
		f.fuel = 0.0
		f._draw_wood()
		G.snd.at("place_stone", x.origin)
		Fx.dust(x.origin + Vector3(0, 0.3, 0), 0.8)
	elif id.begins_with("oven_"):
		var f := G.fires.make(x.origin, id, x.basis.get_euler().y)
		f.fuel = 0.0
		f.rebuild()
		G.snd.at("place_stone", x.origin)
		Fx.dust(x.origin + Vector3(0, 0.3, 0), 0.8)
	else:
		var data: Dictionary = (j.data as Dictionary).duplicate(true)
		data.cab = 1
		if id == "bunk":
			id = "bed"
			data.nail = true
			_bunk(x)
		G.build.add(id, x, Nooks.size(data.nook) if data.has("nook") else Items.get_def(id).part.size as Vector3, data, true)
		G.snd.at("place_wood", x.origin, -5.0)
	c._beds_t = 0
	c.ver += 1
	if jobs.is_empty() and plans.is_empty():
		_done(c.houses[j.h])


func _done(h: Dictionary) -> void:
	s()._advance("furnish", s()._after())
	G.say(Lang.t("%s: дом обставлен. Спальных мест: %d") % [s().word(), c.spots(h).size()], "ok")
	if int(h.get("tight", 0)) > 0:
		G.say(Lang.t("Ещё %d не поместились: нужен второй дом или лагерь. Пока постелят лежанки на полу") % int(h.tight), "bad")


## Где в комнате расстелить лежанки на ночь тем, кому кроватей не досталось: [место в мире, дорожка от двери]. Проход между ними не
## нужен, но дверь остаётся свободной.
func rolls(h: Dictionary, r: Dictionary) -> Array:
	var q := survey(h, r)
	var from := q.flood()
	q.must.clear()
	var size: Vector3 = Items.get_def("bedroll").part.size
	var door := Vector2((r.door as Vector3).x, (r.door as Vector3).z)
	var out := []
	for wall: bool in [true, false]:
		while out.size() < 12:
			var e := _place(q, size + Vector3(0.06, 0, 0.0), func(m: Vector2, _k: int) -> float: return -m.distance_to(door) * 0.3, wall)
			if e.is_empty():
				break
			var x := (h.t as Transform3D) * (e.t as Transform3D)
			x.origin -= Vector3(0, size.y * 0.5, 0)
			var way := PackedVector3Array()
			for p in _path(q, from, q.side(from, e.r)):
				way.append((h.t as Transform3D) * p)
			way.append(x.origin)
			out.append([x, way])
	return out


## Стойки и лесенка второго яруса.
static func _bunk(x: Transform3D) -> void:
	var s: Vector3 = Items.get_def("bed").part.size
	var up := TIER + 0.42
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			var p := x * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(a * (s.x * 0.5 - 0.03), up * 0.5 - TIER - s.y * 0.5, b * (s.z * 0.5 - 0.03)))
			G.build.add("beam", p, Vector3(up, 0.09, 0.09), {"nail": true, "cab": 2}, true)
	G.build.add("ladder", x * Transform3D(Basis.IDENTITY, Vector3(0, -0.52, -s.z * 0.5 - 0.05)), Items.get_def("ladder").part.size, {"nail": true, "cab": 1}, true)


# --- чужой чертёж: дом, который построил игрок


## Дом под взглядом или вокруг игрока. Свой - его номер, построенный руками - запоминается как новый. -1 - дома нет.
func adopt(p: Vector3, look: Vector3) -> int:
	for q: Vector3 in [p, look]:
		if q == Vector3.INF:
			continue
		for i in c.houses.size():
			if Cabin._off(c.houses[i], q) < 0.4:
				return i
	var best := -1
	var bd := 14.0
	var made := _measure(p, look)
	if made >= 0:
		return made
	for i in c.houses.size():
		var d := (c.houses[i].t as Transform3D).origin.distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best


## Обмерить комнату, где стоит игрок или чью дверь он видит: пол, стены, дверь.
func _measure(p: Vector3, look: Vector3) -> int:
	var door: Build.Piece = null
	var bd := 1e9
	for at: Vector3 in [look, p]:
		if at == Vector3.INF or door != null:
			continue
		for id in G.build.structure.near(at, 7.0):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.item == "door" and q.folk == 0 and q.v == null and q.xf.origin.distance_to(at) < bd:
				bd = q.xf.origin.distance_to(at)
				door = q
	if door == null:
		return -1
	var z := door.xf.basis.z.normalized()
	var low := door.xf.origin - Vector3(0, door.size.y * 0.5 - 0.35, 0)
	# Внутри - та сторона двери, где над головой крыша.
	var side := 0.0
	for e: float in [1.0, -1.0]:
		var a := low + z * e * 1.0
		if not G.ray(a + Vector3(0, 1.2, 0), a + Vector3(0, 9.0, 0), G.LAYER_BUILD).is_empty() and not G.ray(a + Vector3(0, 0.3, 0), a - Vector3(0, 0.9, 0), G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty():
			side = e
			if e > 0.0 and (p - low).dot(z) > 0.0:
				break
	if side == 0.0:
		return -1
	z *= side
	var b := Basis(Vector3.UP.cross(z), Vector3.UP, z)
	var from := low + z * 1.0
	var hit := G.ray(from + Vector3(0, 0.3, 0), from - Vector3(0, 0.9, 0), G.LAYER_BUILD | G.LAYER_TERRAIN)
	var floor_: float = (hit.position as Vector3).y
	# От порога вширь и вглубь, пока не упрётся: стены могут быть и неровными, берём самое тесное из трёх лучей.
	var reach := func(o: Vector3, d: Vector3) -> float:
		var far := 9.0
		for y: float in [0.5, 1.0, 1.5]:
			var a := Vector3(o.x, floor_ + y, o.z)
			var w := G.ray(a, a + d * 9.0, G.LAYER_BUILD | G.LAYER_TERRAIN)
			if not w.is_empty():
				far = minf(far, a.distance_to(w.position))
		return far
	var deep: float = reach.call(low + z * 0.3, z) + 0.3
	var core := low + z * deep * 0.5
	var left: float = reach.call(core, -b.x)
	var right: float = reach.call(core, b.x)
	if deep > 8.9 or left > 8.9 or right > 8.9 or deep < 1.6 or left + right < 1.4:
		return -1
	var mid := core + b.x * (right - left) * 0.5
	var half := Vector2((left + right) * 0.5, deep * 0.5 - 0.1)
	var t := Transform3D(b, Vector3(mid.x, floor_ - 0.06, mid.z))
	var inv := t.affine_inverse()
	var d := inv * Vector3(door.xf.origin.x, floor_, door.xf.origin.z)
	var end := t * Vector3(d.x, 0, d.z - 1.5)
	end.y = clampf(G.world.surface(end.x, end.z, floor_ + 1.0), floor_ - 1.6, floor_ + 0.4) + 0.05
	var h := {"t": t, "o": {"kind": "own"}, "n": 0, "left": 0, "up": true, "built": true, "hx": half.x + 0.16, "hz": half.y + 0.16, "floors": 1, "step": 3.0, "front": 0.0, "ridge": "z", "ry": 3.0, "slope": 0.0, "top": 2.4,
		"foot": Rect2(-half.x - 0.5, -half.y - 0.5, half.x * 2.0 + 1.0, half.y * 2.0 + 1.0),
		"rooms": [{"c": Vector3(0, 0.06, 0), "half": half, "door": d, "low": true, "beds": clampi(roundi(half.x * half.y * 4.0 / 4.4), 1, 8), "way": PackedVector3Array([d + Vector3(0, 0, 0.9), d + Vector3(0, 0, -0.5), inv * end])}]}
	c.houses.append(h)
	return c.houses.size() - 1


# --- сохранение


func save() -> Dictionary:
	return {"jobs": jobs.duplicate(true), "plans": plans.duplicate(true), "next": _next}


func restore(d: Dictionary) -> void:
	jobs = d.get("jobs", [])
	plans = d.get("plans", [])
	_next = int(d.get("next", 1))
	_busy.clear()
