class_name Ford
## Дорога в обход воды: мост, мостки, брод, берег вокруг заводи. Ищется по клеткам понемногу за кадр, по одной на всех,
## и помнится: следующий носильщик идёт по готовой.

const CELL := 2.0
const DEEP := 1.0  # глубже этого уже плывут
const UP := 0.40  # на настил выше этого ногой не ступить, см. Person.STEP: вход искали сбоку, где доски уже по колено, и шли вдоль моста вплавь
const EASY := 0.12  # такой порожек тело переходит не прыгая; выше - ступить можно, но лучше обойти к концу моста, где вровень
const TIME := 220  # столько микросекунд поиск тратит за один раз
const KEEP := 60.0  # секунд дорога считается верной
const NEAR: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

static var _known := {}  # [откуда, куда, втрое ли] -> [до каких пор, дорога]
static var _job := {}  # что ищем сейчас


## Глубоко ли здесь. Мост и мостки над водой - уже не вода.
static func deep(x: float, z: float) -> bool:
	var l := G.world.water_level(x, z)
	if l < -900.0 or l - G.world.top(x, z) < DEEP:
		return false
	return G.ray(Vector3(x, l + 3.2, z), Vector3(x, l - 0.7, z), G.LAYER_BUILD).is_empty()


## Лежит ли глубокая вода на прямой от a до b.
static func crosses(a: Vector3, b: Vector3) -> bool:
	var n := ceili(G.flat(b - a).length() / 1.8)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		if deep(p.x, p.z):
			return true
	return false


const ROUND := 84.0  # вокруг дома дальше этого травы и валунов не ищут
static var _shores := {}  # клетка дома -> {c, seen, open, t}


## Свой берег вокруг дома: клетка -> за сколько шагов до неё доходят посуху или по мосту. Растёт понемногу при каждом вопросе. Раньше воду
## искали на прямой до каждой травинки за восемьдесят метров, и у реки игра вставала на секунды.
static func shore(home: Vector3) -> Dictionary:
	var k := Vector2i(roundi(home.x / 4.0), roundi(home.z / 4.0))
	var m: Dictionary = _shores.get(k, {})
	if m.is_empty() or float(m.t) < Route._now():
		if _shores.size() > 6:
			_shores.clear()
		var at := Vector2i(roundi(home.x / CELL), roundi(home.z / CELL))
		m = {"c": at, "seen": {at: 0}, "open": [at], "i": 0, "t": Route._now() + KEEP * 4.0}
		_shores[k] = m
	return m


## Дорастить берег, но не дольше us микросекунд. Отдаёт, весь ли он уже известен.
static func spread(m: Dictionary, us: int) -> bool:
	var open: Array = m.open
	var seen: Dictionary = m.seen
	var i: int = m.i
	var till := Time.get_ticks_usec() + us
	var wide := ceili(ROUND / CELL)
	while i < open.size() and Time.get_ticks_usec() < till:
		var c: Vector2i = open[i]
		i += 1
		for d in NEAR:
			var n := c + d
			if seen.has(n) or maxi(absi(n.x - (m.c as Vector2i).x), absi(n.y - (m.c as Vector2i).y)) > wide:
				continue
			var wet := deep(n.x * CELL, n.y * CELL)
			seen[n] = -1 if wet else int(seen[c]) + 1
			if not wet:
				open.append(n)
	m.i = i
	return i >= open.size()


## Дойдут ли туда своим берегом, и не втрое дальше, чем по прямой.
static func ashore(m: Dictionary, p: Vector3) -> bool:
	var at := Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))
	var n := int((m.seen as Dictionary).get(at, -1))
	return n >= 0 and n * CELL <= Vector2(at - (m.c as Vector2i)).length() * CELL * 1.8 + 12.0


## Высота, на которой здесь идут: земля, дно брода или настил, и настил ли это. -1000 - глубокая вода.
static func _height(x: float, z: float) -> Vector2:
	var l := G.world.water_level(x, z)
	var y := G.world.top(x, z)
	if l < -900.0:
		var on := _ashore(x, y, z)
		return Vector2(on, 1.0) if on > -900.0 else Vector2(y, 0.0)
	var h := G.ray(Vector3(x, l + 3.2, z), Vector3(x, maxf(l - 0.7, y + 0.05), z), G.LAYER_BUILD)
	return Vector2((h.position as Vector3).y, 1.0) if not h.is_empty() else Vector2(-1000.0 if l - y > DEEP else y, 0.0)


## Верх настила, что лежит у воды уже над сухим берегом, или -1000. Мост тянется дальше уреза, и вровень с землёй только самый его конец:
## пока досок над сушей не видели, край моста искали у воды, где до них уже высоко, и дороги на мост не находили вовсе.
static func _ashore(x: float, y: float, z: float) -> float:
	var h := G.ray(Vector3(x, y + 1.6, z), Vector3(x, y + 0.05, z), G.LAYER_BUILD)
	if h.is_empty():
		return -1000.0
	var top: float = (h.position as Vector3).y
	# Не забор и не бревно: ровно и вокруг.
	var flat := 0
	for d: Vector2i in NEAR.slice(0, 4):
		var o := Vector3(x + d.x * 0.35, top, z + d.y * 0.35)
		flat += int(not G.ray(o + Vector3(0, 0.12, 0), o - Vector3(0, 0.12, 0), G.LAYER_BUILD).is_empty())
	if flat < 3:
		return -1000.0
	return top if by_water(x, z) else -1000.0


## Есть ли вода здесь или в семи метрах вокруг.
static func by_water(x: float, z: float) -> bool:
	if G.world.water_level(x, z) > -900.0:
		return true
	for r: float in [3.0, 7.0]:
		for d in NEAR:
			var o := Vector2(d).normalized() * r
			if G.world.water_level(x + o.x, z + o.y) > -900.0:
				return true
	return false


## Перейдёт ли с одной высоты на другую. По земле - хоть в горку, на настил - только с такого же уровня.
static func _step(a: Vector2, b: Vector2, far: float) -> bool:
	if a.x < -900.0 or b.x < -900.0:
		return false
	if a.y == b.y:
		return absf(a.x - b.x) < 0.9 * far
	return b.x - a.x < UP and a.x - b.x < 0.55  # взойти труднее, чем сойти


## Настил ли здесь над водой.
static func decked(p: Vector3) -> bool:
	return _height(p.x, p.z).y > 0.0


## Дойти ли по прямой: ни глубины, ни уступа выше шага - на мост входят с его конца, а не сбоку из воды.
static func _open(a: Vector3, b: Vector3) -> bool:
	var n := maxi(1, ceili(G.flat(b - a).length()))
	var y := _height(a.x, a.z)
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		var h := _height(p.x, p.z)
		if not _step(y, h, 1.0) or y.y != h.y and _brim(a.lerp(b, float(i - 1) / n), p) > EASY:
			return false
		y = h
	return true


## Ступить ли на настил или с него там, где эта прямая пересекает его край. Меряют у самого края: в двух метрах от него берег ещё вровень с
## досками, а под ними уже по колено, и в мост упирались сбоку. Отдаёт, какой там порог; INF - не ступить.
static func _brim(a: Vector3, b: Vector3) -> float:
	var n := maxi(2, ceili(G.flat(b - a).length() / 0.25))
	var y := _height(a.x, a.z)
	var most := 0.0
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		var h := _height(p.x, p.z)
		if y.y != h.y:
			if not _step(y, h, 0.25):
				return INF
			most = maxf(most, absf(h.x - y.x))
		y = h
	return most


## То же место настила, но не у самой кромки: по краю шириной в ладонь с бревном не ходят.
static func _inward(p: Vector3) -> Vector3:
	var y := _height(p.x, p.z)
	if y.y == 0.0:
		return p
	var off := Vector3.ZERO
	for d in NEAR:
		var o := Vector3(d.x, 0, d.y).normalized() * 0.7
		var h := _height(p.x + o.x, p.z + o.z)
		if h.y == 0.0 or absf(h.x - y.x) > 0.2:
			off -= o
	var to := p + off.limit_length(0.5)
	var at := _height(to.x, to.z)
	return to if at.y > 0.0 and absf(at.x - y.x) < 0.2 else p


static func _key(a: Vector3, b: Vector3, k: float) -> Vector4i:
	return Vector4i(floori(a.x / 6.0), floori(a.z / 6.0), hash(Vector2i(floori(b.x / 3.0), floori(b.z / 3.0))), int(k * 10.0))


const LONG := 60.0  # м: дальше этого ищут не всю дорогу, а обход одной воды на ней


## Докуда искать обход, когда идти далеко: до первого сухого места за водой, что лежит на прямой. Всю дорогу в три сотни метров перебирали
## по двухметровым клеткам полминуты, и всё это время человек с узлом стоял по колено в воде. Точки отсчитаны от b: пока он идёт к ней, они
## на месте, и начатый поиск годится.
static func landing(a: Vector3, b: Vector3) -> Vector3:
	var far := G.flat(b - a).length()
	if far < LONG:
		return b
	var d := (a - b) * Vector3(1, 0, 1) / far * 1.8
	var wet := -1
	var dry := 0
	for i in range(int(far / 1.8), -1, -1):
		var p := b + d * i
		if deep(p.x, p.z):
			wet = i if wet < 0 else wet
			dry = 0
		elif wet >= 0:
			dry += 1
			if dry >= 4:
				return Vector3(p.x, G.world.top(p.x, p.z), p.z) if (wet - i) * 1.8 < LONG else b
	return b


## Дорога посуху от a до b не длиннее k прямых, а коротким обходам - хотя бы в most метров. null - ещё ищем, пусто - такой нет.
static func ask(a: Vector3, b: Vector3, k: float, most := 0.0) -> Variant:
	var key := _key(a, b, k)
	var now := Route._now()
	var was: Array = _known.get(key, [])
	if not was.is_empty() and float(was[0]) > now:
		return was[1]
	if _job.is_empty() or float(_job.seen) < now - (6.0 if _job.key == key else 1.0):
		_start(key, a, b, k, most)
	if _job.key == key:
		# Спрашивают каждый кадр - ищут по чуть-чуть, а раз в секунду-другую - кусок побольше: иначе дорога не найдётся никогда.
		var late := clampi(int((now - float(_job.seen)) * 60.0), 1, 12)
		_job.seen = now
		_look(TIME * late)
		if _job.has("way"):
			var way: PackedVector3Array = _job.way
			_job = {}
			if _known.size() > 60:
				_known.clear()
			_known[key] = [now + KEEP, way]
			return way
	return null


const WIDE := 8.0  # м: клетка дальней дороги


## Дальняя дорога по земле от a до b, в обход заливов и рек: точки поворотов и сам b. Пусто - посуху не дойти. Спрашивает только ядро мира,
## поэтому годится для рабочего потока; мостов и мостков не знает. Мелкое место переходят вброд, на кручу не лезут.
static func overland(a: Vector3, b: Vector3) -> Array:
	var all := _cells(a, b, false)
	return _taut(all) if not all.is_empty() else []


const RAFT := 170.0  # м: шире этого воду на бревнах не переходят


## То же, но с одной переправой на плоту: [повороты и сам b, где садятся, где сходят]. Пусто - и так не попасть.
static func ferried(a: Vector3, b: Vector3) -> Array:
	var all := _cells(a, b, true)
	var on := -1  # последняя сухая клетка перед водой и первая сухая за ней
	var off := -1
	for i in all.size() - 1:
		if _walks(all[i], all[i + 1]):
			continue
		if on < 0:
			on = i
		off = i + 1
	if on < 0:
		return []
	# С берега на берег плот идёт по прямой: на ней нигде не должно быть суши, а вода - одного уровня.
	var from := _wet(all[on], all[off])
	var to := _wet(all[off], all[on])
	if from == Vector3.INF or to == Vector3.INF or absf(from.y - to.y) > 0.4 or G.flat(to - from).length() > RAFT or G.flat(to - from).length() < 4.0:
		return []
	var n := ceili(G.flat(to - from).length() / 3.0)
	for i in n:
		var p := from.lerp(to, float(i) / n)
		var l := G.world.water_level(p.x, p.z)
		if l < -900.0 or absf(l - from.y) > 0.4 or l - G.world.height(p.x, p.z) < 0.45:
			return []
	var way: Array = _taut(all.slice(0, on + 1)) if on > 0 else []
	way.append_array([from, to])
	if off < all.size() - 1:
		way.append(all[off])
		way.append_array(_taut(all.slice(off)))
	else:
		way.append(b)
	return [way, from, to]


## Где от этой точки к той начинается вода, в которой плот уже держит: на её уровне.
static func _wet(a: Vector3, b: Vector3) -> Vector3:
	var n := maxi(1, ceili(G.flat(b - a).length()))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var l := G.world.water_level(p.x, p.z)
		if l > -900.0 and l - G.world.height(p.x, p.z) > 0.7:
			return Vector3(p.x, l, p.z)
	return Vector3.INF


## Плывут ли из клетки в клетку: хоть одна из них в воде.
static func _floats(a: Vector3, b: Vector3) -> bool:
	return [a, b, a.lerp(b, 0.5)].any(func(p: Vector3) -> bool: return G.world.water_level(p.x, p.z) - G.world.height(p.x, p.z) > DEEP)


## Клетки дороги от a до b. raft - воду можно переплыть, но каждый её метр идёт за пять: ищут, где уже.
static func _cells(a: Vector3, b: Vector3, raft: bool) -> Array[Vector3]:
	var far := G.flat(b - a).length()
	var none: Array[Vector3] = []
	var most := far * 3.0 + 240.0
	var to := Vector2i(roundi((b.x - a.x) / WIDE), roundi((b.z - a.z) / WIDE))
	var g := {Vector2i.ZERO: 0.0}
	var from := {}
	var shut := {}
	var at := int(far / WIDE)
	var open := {at: [Vector2i.ZERO]}
	while shut.size() < 14000:
		while not open.has(at):
			at += 1
			if at * WIDE > most:
				return none
		var row: Array = open[at]
		var c: Vector2i = row.pop_back()
		if row.is_empty():
			open.erase(at)
		if shut.has(c):
			continue
		shut[c] = true
		var p := a + Vector3(c.x, 0, c.y) * WIDE
		if maxi(absi(c.x - to.x), absi(c.y - to.y)) <= 1 and _walks(p, b):
			var all: Array[Vector3] = [b]
			while from.has(c):
				all.append(a + Vector3(c.x, 0, c.y) * WIDE)
				c = from[c]
			all.append(a)
			all.reverse()
			return all
		for d in NEAR:
			var q := c + d
			var s: float = float(g[c]) + d.length() * WIDE
			if shut.has(q) or s >= float(g.get(q, 1e9)):
				continue
			var o := a + Vector3(q.x, 0, q.y) * WIDE
			if not _walks(p, o):
				if not raft or not _floats(p, o):
					continue
				s += d.length() * WIDE * 4.0
				if s >= float(g.get(q, 1e9)):
					continue
			g[q] = s
			from[q] = c
			(open.get_or_add(maxi(int((s + Vector2(q - to).length() * WIDE) / WIDE), at), []) as Array).append(q)
	return none


# --- идти по дороге с поворотами: точки от начала до конца


static func length(line: Array) -> float:
	var sum := 0.0
	for i in line.size() - 1:
		sum += G.flat(line[i + 1] - line[i]).length()
	return sum


## Место в left метрах от начала. Высоту считает тот, кто спросил.
static func spot(line: Array, left: float) -> Vector3:
	left = maxf(0.0, left)
	for i in line.size() - 1:
		var far := G.flat(line[i + 1] - line[i]).length()
		if left < far:
			return (line[i] as Vector3).lerp(line[i + 1], left / far)
		left -= far
	return line[-1]


## Сколько дороги позади у того, кто стоит здесь.
static func passed(line: Array, p: Vector3) -> float:
	var best := 0.0
	var near := 1e9
	var sum := 0.0
	for i in line.size() - 1:
		var a := G.flat(line[i])
		var b := G.flat(line[i + 1])
		var c := Geometry2D.get_closest_point_to_segment(G.flat(p), a, b)
		if c.distance_to(G.flat(p)) < near:
			near = c.distance_to(G.flat(p))
			best = sum + a.distance_to(c)
		sum += a.distance_to(b)
	return best


## Куда идти отсюда: ближний поворот впереди или самый конец.
static func ahead(line: Array, p: Vector3) -> Vector3:
	if line.size() > 2:
		var k := passed(line, p) + 4.0
		var sum := 0.0
		for i in line.size() - 1:
			sum += G.flat(line[i + 1] - line[i]).length()
			if sum > k:
				return line[i + 1]
	return line[-1]


## Пройти ли по прямой: ни глубины, ни кручи. Смотрим через два с половиной метра, чтобы не перешагнуть ручей.
static func _walks(a: Vector3, b: Vector3) -> bool:
	var n := maxi(1, ceili(G.flat(b - a).length() / 2.5))
	var was := G.world.height(a.x, a.z)
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		var y := G.world.height(p.x, p.z)
		var l := G.world.water_level(p.x, p.z)
		if l > -900.0 and l - y > DEEP or absf(y - was) > 3.2:
			return false
		was = y
	return true


## Клетки в прямые: остаются только повороты, начало убираем.
static func _taut(all: Array[Vector3]) -> Array:
	var out := []
	var i := 0
	while i < all.size() - 1:
		var j := i + 1
		var step := 1
		while j + step < all.size() and _walks(all[i], all[j + step]):
			j += step
			step *= 2
		while step > 1:
			step /= 2
			if j + step < all.size() and _walks(all[i], all[j + step]):
				j += step
		out.append(Vector3(all[j].x, G.world.height(all[j].x, all[j].z), all[j].z))
		i = j
	return out


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))


static func _start(key: Vector4i, a: Vector3, b: Vector3, k: float, least := 0.0) -> void:
	var c := _cell(a)
	var straight := G.flat(b - a).length()
	_job = {"key": key, "a": a, "b": b, "to": _cell(b), "most": maxf(straight * k, least) + 10.0, "g": {c: 0.0}, "from": {}, "shut": {}, "y": {}, "open": {0: [c]}, "at": 0, "seen": Route._now(), "n": 0}


## Кусок поиска: ближние к цели клетки разбирают первыми.
static func _look(most_ := TIME) -> void:
	var t0 := Time.get_ticks_usec()
	var g: Dictionary = _job.g
	var shut: Dictionary = _job.shut
	var open: Dictionary = _job.open
	var to: Vector2i = _job.to
	var most: float = _job.most
	while Time.get_ticks_usec() - t0 < most_:
		while not open.has(_job.at):
			_job.at += 1
			if _job.at * CELL > most:
				_job.way = PackedVector3Array()
				return
		var row: Array = open[_job.at]
		var c: Vector2i = row.pop_back()
		if row.is_empty():
			open.erase(_job.at)
		if shut.has(c):
			continue
		shut[c] = true
		_job.n += 1
		if maxi(absi(c.x - to.x), absi(c.y - to.y)) <= 1:
			_done(c)
			return
		if int(_job.n) > 6000:
			_job.way = PackedVector3Array()
			return
		var y := _floor(c)
		for d in NEAR:
			var q := c + d
			if shut.has(q):
				continue
			var h := _floor(q)
			if not _step(y, h, d.length() * CELL):
				continue
			var s: float = float(g[c]) + d.length() * CELL
			if y.y != h.y:
				var sill := _brim(Vector3(c.x, 0, c.y) * CELL, Vector3(q.x, 0, q.y) * CELL)
				if sill == INF:
					continue
				s += maxf(0.0, sill - EASY) * 80.0  # через высокий край - только если с конца моста совсем не по дороге
			if s >= float(g.get(q, 1e9)):
				continue
			g[q] = s
			_job.from[q] = c
			var at := maxi(int((s + Vector2(q - to).length() * CELL) / CELL), _job.at)
			if at * CELL <= most:
				(open.get_or_add(at, []) as Array).append(q)


static func _floor(c: Vector2i) -> Vector2:
	var y: Dictionary = _job.y
	if not y.has(c):
		y[c] = _height(c.x * CELL, c.y * CELL)
	return y[c]


## Клетки дороги спрямляются: остаются только повороты у воды.
static func _done(c: Vector2i) -> void:
	var all: Array[Vector3] = []
	while _job.from.has(c):
		all.append(_inward(Vector3(c.x * CELL, 0, c.y * CELL)))
		c = _job.from[c]
	all.reverse()
	all.append(_job.b)
	var way := PackedVector3Array()
	var p: Vector3 = _job.a
	var i := 0
	while i < all.size():
		# Дальняя точка, до которой отсюда видно посуху: шагом вдвое, потом назад.
		var j := i
		var step := 1
		while j + step < all.size() and _open(p, all[j + step]):
			j += step
			step *= 2
		while step > 1:
			step /= 2
			if j + step < all.size() and _open(p, all[j + step]):
				j += step
		# Первая точка на досках остаётся в дороге: срезав угол у конца моста, шли к тому берегу вдоль настила, по воде.
		if not decked(p):
			for k in range(i, j):
				if decked(all[k]):
					j = k
					break
		p = all[j]
		p.y = G.world.top(p.x, p.z)
		way.append(p)
		i = j + 1
	_job.way = way
