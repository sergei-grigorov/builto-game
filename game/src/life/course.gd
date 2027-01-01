class_name Course
## Ход одной командой: вверх и вниз по реке, до поселения, по стороне света, до земли, до порта, вдоль берега. Здесь только расчёт: куда идти
## дальше. Ведут Cruise (судно) и Rowers (шлюпка). Годится для рабочего потока: смотрит лишь G.world и то, что ему дали.
##
## Приказ: {k, yaw, towns, keep}. k: up и down - по реке, town - до ближайшего поселения по воде, way - по стороне света yaw (рад, как
## rotation.y: нос смотрит по -Z), land - до ближайшей земли, port - до ближайшей пристани, along - вдоль берега в сторону yaw.
## towns - что знают о деревнях: [{id, name, at: Vector3 у воды, pier: есть ли причал}]. keep - память хода, её ведёт сам расчёт.
##
## В keep лежат только числа, строки и списки чисел: её можно записать вместе с миром. Русло ведут по середине между берегами (river у
## столбца), в море путь ищут волной. Всё меряют числом проб, а не часами: на телефоне и здесь ответ один и тот же.

const RUN := 360.0  # обычный кусок, м
const MOST := 500.0  # длиннее не бывает, разве что до рейда осталось чуть дальше
const STEP := 14.0  # шаг по руслу
const AHEAD := 1600.0  # на столько вперёд смотрят, не тупик ли
const SIGHT := 1000.0  # на столько вперёд высматривают, что обходить, идя по стороне света
const COAST := 55.0  # так далеко от берега держатся, идя вдоль него
const BAY := 420.0  # бухту с таким входом проходят мимо
const MARGIN := 0.3  # в море к мели ближе не жмутся
const D8: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


## Следующий кусок пути, метров 150-500. need - сколько воды нужно под килем, wide - сколько места в каждую сторону.
## Отдаёт {way: точки по воде без начальной, end, id, keep}. end: "" - идти ещё есть куда, спросить снова с новым keep; иначе последняя
## точка way - место для рейда, а end - чем кончилось: sea - река вышла к морю, town, land, port, wall - упёрлись в сушу, shoal - дальше мелко.
## Пустой way - отсюда никуда не пройти.
static func leg(from: Vector3, what: Dictionary, need: float, wide: float) -> Dictionary:
	var g := _plan(from, what, need, wide)
	g.way = _mend(G.flat(from), g.way, need)
	return g


static func _plan(from: Vector3, what: Dictionary, need: float, wide: float) -> Dictionary:
	var k := str(what.get("k", ""))
	var keep: Dictionary = (what.get("keep", {}) as Dictionary).duplicate(true)
	if str(keep.get("k", k)) != k:
		keep = {}  # приказ сменили: прежняя память не годится
	keep.k = k
	var p := G.flat(from)
	var nose := Vector2(-sin(float(what.get("yaw", 0.0))), -cos(float(what.get("yaw", 0.0))))
	if _deep(p) < 0.0:
		return _done([], "shoal", keep)
	# Дорога уже найдена целиком: отдают следующий её кусок.
	if keep.has("way"):
		var next := _follow(p, keep)
		if not next.is_empty():
			return next
		keep.erase("way")
	match k:
		"up", "down":
			return _river(p, k, Vector2.ZERO, need, wide, keep)
		"town", "port":
			return _town(p, k, what.get("towns", []), need, wide, keep)
		"land":
			return _land(p, nose, need, wide, keep)
	# В реке держать курс или берег сбоку негде: выходят к морю руслом в ту сторону, куда ближе.
	var l := _look(p)
	if l.y > 0.5 and l.z < 0.5:
		return _river(p, k, nose, need, wide, keep)
	keep.erase("d")
	return _way(p, nose, need, wide, keep) if k == "way" else _along(p, nose, need, wide, keep)


# --- вода


static func _deep(p: Vector2) -> float:
	var l := G.world.water_level(p.x, p.y)
	return l - G.world.height(p.x, p.y) if l > -900.0 else -1.0


## Глубина, русло ли это (больше половины - да) и солёная ли вода. Русло видно и в море: пока дно не ушло ниже речного.
static func _look(p: Vector2) -> Vector3:
	var l := G.world.water_level(p.x, p.y)
	if l < -900.0:
		return Vector3(-1, 0, 0)
	var h := G.world.height(p.x, p.y)
	if h < -6.0:
		return Vector3(l - h, 0, 1)  # так глубоко бывает только море, а целый столбец спрашивать втрое дольше
	var c: Dictionary = G.world.column(p.x, p.y)
	return Vector3(l - h, float(c.river), 1.0 if c.salt else 0.0)


static func _bed(p: Vector2) -> bool:
	return _look(p).y > 0.5


## Сама река, а не её устье, где вода уже солёная.
static func _sweet(p: Vector2) -> bool:
	var l := _look(p)
	return l.y > 0.5 and l.z < 0.5


static func _dry(p: Vector2) -> bool:
	return G.world.water_level(p.x, p.y) < -900.0


## Сколько метров от a к b идти чисто: воды хватает и посередине, и на side в обе стороны. INF - до самого конца.
static func _reach(a: Vector2, b: Vector2, need: float, side := 0.0) -> float:
	var far := a.distance_to(b)
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * side
	var r := 0.0
	var i := 0
	while r < far:
		var p := a + d * r
		if _deep(p) < need or side > 0.0 and i % 2 == 1 and (_deep(p + n) < need or _deep(p - n) < need):
			return r
		r += 3.5
		i += 1
	return INF if _deep(b) >= need else far


static func _free(a: Vector2, b: Vector2, need: float, side := 0.0) -> bool:
	return _reach(a, b, need, side) == INF


## Хватает ли воды со всех сторон на r.
static func _round(p: Vector2, r: float, need: float) -> bool:
	for i in 12:
		if _deep(p + Vector2.from_angle(i * TAU / 12.0) * r) < need:
			return false
	return true


# --- что отдают


static func _done(way: Array, end: String, keep: Dictionary, id: Variant = "") -> Dictionary:
	return {"way": way.map(func(q: Vector2) -> Vector3: return Vector3(q.x, maxf(-2.0, G.world.water_level(q.x, q.y)), q.y)), "end": end, "id": id, "keep": keep}


## Ищут пробами через три с половиной метра, и угол отмели порой проскакивает между ними. Готовый кусок смотрят вчетверо чаще и, где мелко,
## берут мористее.
static func _mend(p: Vector2, way: Array, need: float) -> Array:
	var out := []
	var a := p
	for w: Vector3 in way:
		var b := G.flat(w)
		var n := int(a.distance_to(b) / 1.0)
		var r := 0
		# У самого судна глубину не спрашивают: где стоит, оттуда и уходит.
		if out.is_empty() and _deep(a) < need:
			r = 12
		while r < n:
			var q := a.lerp(b, float(r) / n)
			if _deep(q) < need:
				var side := (b - a).normalized().orthogonal()
				for o: float in [1.5, -1.5, 3.0, -3.0, 5.0, -5.0, 8.0, -8.0]:
					if _free(a, q + side * o, need + 0.05) and _free(q + side * o, b, need + 0.05):
						q += side * o
						out.append(Vector3(q.x, w.y, q.y))
						break
				r += 8
			r += 1
		out.append(w)
		a = b
	return out


## Готовую дорогу отводят от валунов и скал в воде: дно под ними глубокое, и расчёт по глубине их не видит, а нос шлюпки - вполне.
## gone - что из них уже сколото, см. Flora.gone. Негде обойти - оставляют, как было. Для рабочего потока.
static func skirt(from: Vector3, way: Array, need: float, wide: float, gone: Dictionary) -> Array:
	var stones := _stones(from, way, need, wide + 8.0, gone)
	if stones.is_empty():
		return way
	var out := []
	var a := G.flat(from)
	var tight := maxf(wide - 0.8, wide * 0.6)  # с запасом не разойтись - впритирку
	for w: Vector3 in way:
		var b := _aside(G.flat(w), stones, need, wide)
		if b == Vector2.INF:
			b = _aside(G.flat(w), stones, need, tight)
			b = G.flat(w) if b == Vector2.INF else b
		var left := stones.duplicate()
		for k in 12:
			var hit := _hit(a, b, left, wide)
			if hit.is_empty():
				break
			var q := _by(a, b, hit, stones, need, wide)
			if q == Vector2.INF and not _hit(a, b, [hit], tight).is_empty():
				q = _by(a, b, hit, stones, need, tight)
			if q == Vector2.INF:
				left.erase(hit)  # мимо этого иначе не пройти, но за ним могут быть другие
				continue
			out.append(Vector3(q.x, w.y, q.y))
			a = q
		out.append(Vector3(b.x, w.y, b.y))
		a = b
	return out


## Камни у дороги, которые торчат выше, чем ходит киль: [[где, радиус]].
static func _stones(from: Vector3, way: Array, need: float, far: float, gone: Dictionary) -> Array:
	var cells := {}
	var a := G.flat(from)
	for w: Vector3 in way:
		var b := G.flat(w)
		var n := maxi(1, ceili(a.distance_to(b) / 8.0))
		for i in n + 1:
			var q := a.lerp(b, float(i) / n)
			for x in range(floori((q.x - far) / Flora.CELL), floori((q.x + far) / Flora.CELL) + 1):
				for z in range(floori((q.y - far) / Flora.CELL), floori((q.y + far) / Flora.CELL) + 1):
					cells[Vector2i(x, z)] = true
		a = b
	var out := []
	for c: Vector2i in cells:
		var raw: Variant = G.world.scatter(c.x, c.y, Flora.CELL)
		for i in raw.size() / 8:
			var o: int = i * 8
			var d: Dictionary = FloraDefs.LIST[int(raw[o + 6])]
			if d.t != "rock" or gone.has("%d" % int(raw[o + 7])):
				continue
			var big := float(raw[o + 3])
			var r := float(d.r) * big
			var deep := G.world.water_level(raw[o], raw[o + 2]) - float(raw[o + 1])
			if deep > 0.1 and deep - (float(d.h) * big if d.has("h") else r * 1.3) < need:
				out.append([Vector2(raw[o], raw[o + 2]), r])
	return out


## Первый камень, который корпус заденет на этом отрезке. Того, у которого уже стоят, не считают: от него как раз и уходят.
static func _hit(a: Vector2, b: Vector2, stones: Array, wide: float) -> Array:
	var best := []
	var least := INF
	var d := (b - a).normalized()
	for s: Array in stones:
		var t := ((s[0] as Vector2) - a).dot(d)
		if t <= 0.0 or t >= least or (s[0] as Vector2).distance_to(Geometry2D.get_closest_point_to_segment(s[0], a, b)) >= float(s[1]) + wide:
			continue
		least = t
		best = s
	return best


## Точка сбоку от камня, через которую его обходят: ближе к прежней дороге - лучше, и чтобы за ней не ждал другой.
static func _by(a: Vector2, b: Vector2, s: Array, stones: Array, need: float, wide: float) -> Vector2:
	var n := (b - a).normalized().orthogonal()
	var at := Geometry2D.get_closest_point_to_segment(s[0], a, b)
	var best := Vector2.INF
	var least := INF
	for side: float in [1.0, -1.0]:
		for more: float in [0.4, 1.5, 3.0, 5.0, 8.0]:
			var q := (s[0] as Vector2) + n * side * (float(s[1]) + wide + more)
			var cost := q.distance_to(at) + (30.0 if not _hit(q, b, stones, wide).is_empty() else 0.0)
			if cost < least and _hit(a, q, stones, wide).is_empty() and _free(a, q, need) and _free(q, b, need):
				least = cost
				best = q
	return best


## Сама точка дороги легла на камень: сдвигают её рядом.
static func _aside(p: Vector2, stones: Array, need: float, wide: float) -> Vector2:
	var near := func(q: Vector2) -> bool: return stones.any(func(s: Array) -> bool: return q.distance_to(s[0]) < float(s[1]) + wide)
	if not near.call(p):
		return p
	for r: float in [1.5, 3.0, 5.0, 8.0]:
		for i in 12:
			var q := p + Vector2.from_angle(i * TAU / 12.0) * r
			if _deep(q) >= need and not near.call(q):
				return q
	return Vector2.INF


static func _long(way: Array) -> float:
	var s := 0.0
	for i in range(1, way.size()):
		s += (way[i - 1] as Vector2).distance_to(way[i])
	return s


## Отрезать от дороги first-го метра вперёд. Хвост короче четверти куска не оставляют: уходит вместе с ним.
static func _cut(way: Array, most := RUN) -> Array:
	if _long(way) <= maxf(most * 1.25, minf(MOST, most * 1.4)):
		return [way, []]
	var out := [way[0]]
	var s := 0.0
	for i in range(1, way.size()):
		var a: Vector2 = way[i - 1]
		var b: Vector2 = way[i]
		var l := a.distance_to(b)
		if s + l > most:
			var c := a.lerp(b, (most - s) / l)
			out.append(c)
			return [out, [c] + way.slice(i)]
		s += l
		out.append(b)
	return [out, []]


## Дорога найдена до самого конца: первый кусок отдают, а помнят всю: спросить могут и с полдороги. way начинается с места, где стоят.
static func _lay(way: Array, end: String, keep: Dictionary, id: Variant = "") -> Dictionary:
	var c := _cut(way)
	if (c[1] as Array).is_empty():
		keep.erase("way")
		return _done((c[0] as Array).slice(1), end, keep, id)
	var flat := []
	for q: Vector2 in way:
		flat.append_array([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
	keep.way = flat
	keep.end = end
	keep.id = id
	return _done((c[0] as Array).slice(1), "", keep, id)


## Продолжить найденную дорогу с того места, где сейчас. Снесло далеко - пусто, ищут заново.
static func _follow(p: Vector2, keep: Dictionary) -> Dictionary:
	var f: Array = keep.way
	var way := []
	for i in range(0, f.size() - 1, 2):
		way.append(Vector2(float(f[i]), float(f[i + 1])))
	var best := 45.0
	var at := -1
	for i in way.size() - 1:
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, way[i], way[i + 1]))
		if d < best - 0.5:
			best = d
			at = i
	if at < 0:
		return {}
	# Ближние точки пропускают: до них всего ничего, а сворачивать пришлось бы круто.
	at += 1
	while at < way.size() - 1 and p.distance_to(way[at]) < 12.0:
		at += 1
	return _lay([p] + way.slice(at), str(keep.end), keep, keep.get("id", ""))


## Лишние точки прочь: держатся дороги не дальше чем на off, и под каждым новым отрезком воды хватает. side - с запасом по бокам.
static func _thin(way: Array, off: float, need: float, side := 0.0) -> Array:
	var out := [way[0]]
	var i := 0
	while i < way.size() - 1:
		var j := i + 1
		while j + 1 < way.size() and (way[i] as Vector2).distance_to(way[j + 1]) < 160.0 and _snug(way, i, j + 1, off) and _free(way[i], way[j + 1], need, side):
			j += 1
		out.append(way[j])
		i = j
	return out


static func _snug(way: Array, i: int, j: int, off: float) -> bool:
	for k in range(i + 1, j):
		if (way[k] as Vector2).distance_to(Geometry2D.get_closest_point_to_segment(way[k], way[i], way[j])) > off:
			return false
	return true


## Сгладить: каждую точку тянут к соседям, если там не мельче, чем нужно.
static func _soft(way: Array, need: float, times := 2) -> Array:
	var out := way.duplicate()
	for t in times:
		var was := out.duplicate()
		for i in range(1, out.size() - 1):
			var q: Vector2 = (was[i - 1] + was[i] * 2.0 + was[i + 1]) * 0.25
			if _deep(q) >= need and _free(out[i - 1], q, need) and _free(q, was[i + 1], need):
				out[i] = q
	return out


# --- русло


## Сколько от p до края русла в сторону n. Дальше most не смотрят: там развилка или плёс.
static func _bank(p: Vector2, n: Vector2, most: float) -> float:
	var r := 3.0
	while r < most and _bed(p + n * r):
		r += 3.0
	if r >= most:
		return most
	var a := r - 3.0
	for i in 2:
		var m := (a + r) * 0.5
		if _bed(p + n * m):
			a = m
		else:
			r = m
	return (a + r) * 0.5


## Середина русла напротив p, если идут в сторону d, а полуширина была w (0 - ещё не знают): [точка, полуширина, чисто ли: false - сбоку
## открылась другая река, и точка здесь просто впереди]. Пусто - русла нет.
static func _mid(p: Vector2, d: Vector2, w: float) -> Array:
	var n := Vector2(-d.y, d.x)
	var off := 0.0
	if not _bed(p):
		off = INF
		for r: float in [3.0, 6.0, 9.0, 12.0, 16.0]:
			if _bed(p + n * r):
				off = r
			elif _bed(p - n * r):
				off = -r
			if off != INF:
				break
		if off == INF:
			return []
	var most := 2.0 * w + 8.0 if w > 0.0 else 30.0
	var c := p + n * off
	var l := _bank(c, -n, most) - off
	var r := _bank(c, n, most) + off
	if w <= 0.0:
		return [p + n * (r - l) * 0.5, clampf((l + r) * 0.5, 4.0, 18.0), true]
	if l + r <= 2.0 * w + 6.0:
		return [p + n * (r - l) * 0.5, clampf((l + r) * 0.5, w - 1.5, w + 1.5), true]
	return [p, w, false]


## Развилка: куда прямее всего, чтобы вода впереди была видна. По берегам не правят - они уводят в чужое русло.
static func _sight(p: Vector2, d: Vector2) -> Vector2:
	for i: int in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6]:
		var t := d.rotated(i * PI / 24.0)
		if _bed(p + t * 60.0) and _bed(p + t * 48.0) and _bed(p + t * 36.0) and _bed(p + t * 24.0) and _bed(p + t * 12.0):
			return t
	return Vector2.ZERO


## Куда здесь тянется русло. about - примерно туда (ноль - всё равно): ищут самую длинную воду в эту сторону.
static func _axis(p: Vector2, about: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var top := 0.0
	for i in 24 if about == Vector2.ZERO else 15:
		var d := Vector2.from_angle(i * PI / 24.0) if about == Vector2.ZERO else about.rotated((i - 7) * PI / 24.0)
		var s := 0.0
		for e: float in [1.0, -1.0]:
			var r := 6.0
			while r < 90.0 and _bed(p + d * e * r):
				r += 6.0
			s += r
		if about != Vector2.ZERO:
			s *= maxf(0.3, d.dot(about))
		if s > top:
			top = s
			best = d
	return best


## Вышла ли река в этом месте к морю: рядом с руслом, сбоку, есть где встать.
static func _gate(p: Vector2, d: Vector2, w: float, need: float) -> bool:
	var n := Vector2(-d.y, d.x)
	for e: float in [1.0, -1.0]:
		if _deep(p + n * e * (w + 14.0)) >= need + 0.5 and _deep(p + n * e * (w + 24.0)) >= need + 0.5:
			return true
	return false


## Пройти руслом от p в сторону d. Отдаёт {pts - середина русла через STEP, d, w - с чем кончили, end: "" - русло идёт дальше, "sea" -
## разошлось в море, "shoal" - тупик или мель, open - с какой точки рядом море, sweet - с какой вода пресная; -1 - такой нет}.
## blind - на глубину не смотрят: меряют, где море.
static func _trace(p: Vector2, d: Vector2, w: float, need: float, far: float, blind := false) -> Dictionary:
	var out := {"pts": [], "d": d, "w": w, "end": "", "open": -1, "sweet": -1}
	var s := 0.0
	var step := 22.0 if blind else STEP
	while s < far:
		var m := _mid(p + d * step, d, w)
		if m.is_empty():
			var l := _look(p + d * step)
			out.end = "sea" if l.z > 0.5 and l.x > 0.0 else "shoal"
			break
		var q: Vector2 = m[0]
		w = m[1]
		var on := Vector2.ZERO if m[2] else _sight(p, d)
		if on != Vector2.ZERO:
			q = p + on * step
		if not blind and not _free(p, q, need):
			# Посередине мельче обычного: обходят гряду сбоку, но из русла не выходят.
			var by := _squeeze(p, q, w, need)
			if by.is_empty():
				out.end = "shoal"
				break
			(out.pts as Array).append(by[0])
			q = by[1]
		var l := _look(q)
		d = d.slerp((q - p).normalized(), 0.65 if m[2] else 0.4)
		s += p.distance_to(q)
		p = q
		(out.pts as Array).append(q)
		if l.z < 0.5:
			if out.sweet < 0:
				out.sweet = (out.pts as Array).size() - 1
		elif out.open < 0 and _gate(q, d, w, need):
			out.open = (out.pts as Array).size() - 1
		out.d = d
		out.w = w
	return out


## Протиснуться от p к q между мелями: [точка на полпути, точка взамен q]. Чем ближе к середине, тем лучше, пусто - никак.
static func _squeeze(p: Vector2, q: Vector2, w: float, need: float) -> Array:
	const OFF: Array[float] = [0.0, 1.5, -1.5, 3.0, -3.0, 5.0, -5.0, 7.0, -7.0]
	var n := (q - p).normalized().orthogonal()
	for b in OFF:
		if absf(b) > w or _deep(q + n * b) < need:
			continue
		for a in OFF:
			var h := (p + q) * 0.5 + n * a
			if absf(a) < w and _free(p, h, need) and _free(h, q + n * b, need):
				return [h, q + n * b]
	return []


## Какая из двух сторон русла - вниз: та, где до моря ближе. Стоят уже в устье - та, где пресной воды не видно. По очереди, кусками:
## ближнее море находят раньше, чем уйдут далеко в другую сторону.
static func _down(p: Vector2, d: Vector2, w: float, need: float) -> Vector2:
	var salt := _look(p).z > 0.5
	var arms := [{"p": p, "d": d, "w": w, "s": 0.0}, {"p": p, "d": -d, "w": w, "s": 0.0}]
	for lap in 9:
		var hit := [INF, INF]
		for i in 2:
			var a: Dictionary = arms[i]
			if a.p == null:
				continue
			var t := _trace(a.p, a.d, a.w, need, 700.0, true)
			var n: int = t.sweet if salt else t.open
			if n >= 0:
				hit[i] = n
			elif t.end == "sea" and not salt:
				hit[i] = (t.pts as Array).size()
			a.p = null if t.end != "" or (t.pts as Array).is_empty() else t.pts[-1]
			a.d = t.d
			a.w = t.w
		if minf(hit[0], hit[1]) < INF:
			return d if (float(hit[0]) <= float(hit[1])) != salt else -d
	return d if d.y > 0.0 or d.y == 0.0 and d.x > 0.0 else -d  # моря не нашли: лишь бы «вверх» и «вниз» были в разные стороны


## Тупик: вернуться к развилке, которую только что прошли бы прямо, и взять другое русло, где прямее. Пусто - развилок нет.
static func _other(pts: Array, d0: Vector2, need: float) -> Dictionary:
	var been := pts + range(1, 10).map(func(k: int) -> Vector2: return pts[0] - d0 * 14.0 * k)
	for i in range(pts.size() - 1, -1, -1):
		var p: Vector2 = pts[i]
		var on := ((p - pts[i - 1]) as Vector2).normalized() if i > 0 else d0
		var arms := []
		for a in range(-7, 8):
			var d := on.rotated(a * PI / 12.0)
			if absi(a) >= 2 and _bed(p + d * 26.0) and _bed(p + d * 38.0) and _bed(p + d * 50.0):
				arms.append([absi(a), d])
		arms.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for a: Array in arms:
			var m := _mid(p + (a[1] as Vector2) * 32.0, a[1], 0.0)
			if m.is_empty() or not _free(p, m[0], need):
				continue
			var t := _trace(m[0], a[1], m[1], need, AHEAD)
			# Не то же ли это русло, которым шли или собирались идти.
			if (t.pts as Array).size() > 8 and been.all(func(o: Vector2) -> bool: return o.distance_to(t.pts[6]) > 40.0):
				t.pts = pts.slice(0, i + 1) + [m[0]] + t.pts
				t.open = t.open + i + 2 if t.open >= 0 else -1
				t.sweet = t.sweet + i + 2 if t.sweet >= 0 else -1
				return t
	return {}


## Дорога до ближней по воде реки. sweet - до самой пресной воды: там уже не спутать, где у реки верх. Протоку через косу или островок за реку
## принимают, только если ничего лучше рядом нет. Пусто - рек поблизости нет.
static func _mouth(p: Vector2, sweet: bool, need: float, wide: float) -> Array:
	var short := []
	var goal := func(q: Vector2, kind: int, h: float) -> bool:
		if h < need or not (kind == 1 or kind == 3 and not sweet) or q.distance_to(p) < 30.0 or short.any(func(o: Vector2) -> bool: return o.distance_to(q) < 200.0):
			return false
		var d := _axis(q, Vector2.ZERO)
		var n := 0
		for e: float in [1.0, -1.0]:
			n += (_trace(q, d * e, 10.0, need, 450.0, true).pts as Array).size()
		if n < 20:
			short.append(q)
		return n >= 20
	var shut := []
	for lap in 2:
		var w := _wave(p, need, 2400, func(_q: Vector2) -> float: return 0.0, goal, shut)
		if not w.hit:
			break
		var fit := _fit(w.way, need, wide)
		if fit.shoal == Vector2.INF:
			return fit.way
		shut.append(fit.shoal)
	return _route(p, short[0], need, wide) if not short.is_empty() else []


## Вверх и вниз. nose - приказ другой, а река только по пути: идут туда, куда ближе эта сторона.
static func _river(p: Vector2, k: String, nose: Vector2, need: float, wide: float, keep: Dictionary) -> Dictionary:
	var lead := [p]
	var at := p
	var here := _look(p)
	if here.y < 0.5:
		if here.z > 0.5 and (k == "down" or keep.has("d")):
			return _done(_stay(p, need, wide), "sea", keep)  # уже в море
		lead = _mouth(p, k == "up", need, wide)
		if lead.size() < 2:
			return _done([], "shoal", keep)
		if _long(lead) > 200.0:
			return _lay(lead, "", keep)  # сперва до устья, а там видно, где верх
		at = lead[-1]
	var d: Vector2
	if keep.has("d"):
		# Кусок мог кончиться и посреди развилки: прежняя сторона важнее, чем где воды больше.
		var was := Vector2(float(keep.d[0]), float(keep.d[1])).normalized()
		d = _sight(at, was)
		d = d if d != Vector2.ZERO else _axis(at, was)
	else:
		d = _axis(at, Vector2.ZERO)
	var m := _mid(at, d, float(keep.get("w", 0.0)))
	if m.is_empty():
		return _done([], "shoal", keep)
	var c: Vector2 = m[0]
	if not keep.has("d"):
		if nose != Vector2.ZERO:
			d = d if d.dot(nose) >= 0.0 else -d
		else:
			d = _down(c, d, m[1], need)
			d = -d if k == "up" else d
	if _deep(c) < need:
		c = at
	var t := _trace(c, d, m[1], need, AHEAD)
	if t.end == "shoal":
		var o := _other([c] + t.pts, d, need)
		if not o.is_empty() and (o.pts as Array).size() > (t.pts as Array).size() + 4:
			t = o
	var pts: Array = t.pts
	# Первую точку берут впереди, а не сбоку: к середине русла выходят плавно.
	var skip := 0
	while skip < pts.size() - 1 and ((pts[skip] as Vector2).distance_to(at) < 20.0 or (pts[skip] - at as Vector2).dot(d) < 0.0) and _free(at, pts[skip + 1], need):
		skip += 1
	var sweet: bool = keep.get("sweet", false) or here.z < 0.5
	# Вверх из устья: первое море - то, откуда вошли.
	var first: int = t.open if sweet or k != "up" else INF
	if first == INF:
		first = -1
		for i in range(maxi(0, t.sweet), pts.size()) if t.sweet >= 0 else []:
			if _look(pts[i]).z > 0.5 and _gate(pts[i], ((pts[i] - pts[i - 1]) as Vector2).normalized() if i > 0 else d, t.w, need):
				first = i
				break
	var head := lead if lead.size() > 1 else [p]
	var whole := head + pts.slice(skip)
	var base := head.size() - skip  # на столько номера в whole больше, чем в pts
	if first >= 0 and _long(whole.slice(0, first + base + 1)) < MOST:
		if nose != Vector2.ZERO:
			keep.erase("d")
			return _done(_neat(whole.slice(0, first + base + 1), need), "", keep)
		var moor := _outside(whole, first + base, t, need, wide)
		if not moor.is_empty():
			return _done(_neat(moor, need, 1), "sea", _heading(keep, t.d, true))
	var cut := _cut(whole)
	var last: bool = (cut[1] as Array).is_empty()
	var way: Array = cut[0]
	if last and t.end != "":
		if t.end == "sea":
			if nose != Vector2.ZERO:
				keep.erase("d")
				return _done(_neat(_onward(way, need), need), "", keep)
			var moor := _outside(way, way.size() - 1, t, need, wide)
			return _done(_neat(moor if not moor.is_empty() else way, need, 1), "sea", _heading(keep, t.d, true))
		# Мель: встают там, где под судном ещё просторно, но далеко от неё не пятятся.
		var n := way.size()
		while n > 2 and way.size() - n < 5 and not _round(way[n - 1], wide, need):
			n -= 1
		if not _round(way[n - 1], wide, need):
			n = way.size()
		way = way.slice(0, n)
		if way.size() < 2 or _long(way) < 12.0:
			return _done([p], "shoal", _heading(keep, d, sweet))
		return _done(_neat(way, need), "shoal", _heading(keep, d, sweet))
	if way.size() < 2:
		return _done([], "shoal", keep)
	for i in range(1, way.size(), 4):
		sweet = sweet or _look(way[i]).z < 0.5
	return _done(_neat(way, need), "", _heading(keep, ((way[-1] - way[-2]) as Vector2).normalized(), sweet, m[1]))


## Выйти из устья и встать сбоку от прохода, чуть впереди. at - с какой точки дороги рядом море. Плавно свернуть негде - проходят дальше, и
## только потом согласны и на крутой поворот.
static func _outside(way: Array, at: int, t: Dictionary, need: float, wide: float) -> Array:
	if at == way.size() - 1:
		way = _onward(way, need)
	var by: Vector2 = way[mini(way.size() - 1, at + 3)]
	for lap in 3:
		for i in range(at, mini(way.size(), at + 16), 4) if way.size() > at + 4 else [way.size() - 1]:
			var on := ((way[i] - way[maxi(0, i - 2)]) as Vector2).normalized() if i > 0 else t.d as Vector2
			var o := {"near": lap == 0 or i > at + 3, "bend": 0.3 if lap < 2 else -0.35, "from": at - 2, "ray": [way[i], on, float(t.w) + wide + 4.0]}
			var moor := _moor(way.slice(0, maxi(2, i + 1)), by, need, wide, o)
			if not moor.is_empty():
				return moor
	return []


## Русло кончилось у самого берега: сперва выходят на открытую воду, сворачивают уже там.
static func _onward(way: Array, need: float) -> Array:
	var out := way.duplicate()
	if way.size() > 1:
		var d := ((way[-1] - way[maxi(0, way.size() - 3)]) as Vector2).normalized()
		while out.size() - way.size() < 3 and _free(out[-1], out[-1] + d * STEP, need):
			out.append(out[-1] + d * STEP)
	return out


static func _heading(keep: Dictionary, d: Vector2, sweet: bool, w := 0.0) -> Dictionary:
	keep.d = [snappedf(d.x, 0.001), snappedf(d.y, 0.001)]
	keep.w = snappedf(w, 0.1)
	keep.sweet = sweet
	return keep


## Путь с места, где стоят: сгладить, выбросить лишнее, начальную точку не отдавать. tail - сколько последних точек не трогать.
static func _neat(way: Array, need: float, tail := 0) -> Array:
	if way.size() < 3:
		return way.slice(1)
	var n := way.size() - tail
	return (_thin(_soft(way.slice(0, n), need), 1.2, need) + way.slice(n)).slice(1)


# --- рейд


## Годится ли место: воды с запасом, кругом на wide * 2 не мельче, чем нужно, и не поперёк прохода в реку.
static func _calm(p: Vector2, need: float, wide: float) -> bool:
	if _deep(p) < need + 0.5 or not _round(p, maxf(wide * 2.0, 7.0), need) or not _round(p, wide, need):
		return false
	var l := _look(p)
	if l.z < 0.5:
		return true
	for i in 8:
		if _look(p + Vector2.from_angle(i * TAU / 8.0) * (wide * 2.0 + 3.0)).y > 0.3:
			return false
	return l.y < 0.1


## Остаться здесь или встать рядом, если здесь стоять нельзя.
static func _stay(p: Vector2, need: float, wide: float) -> Array:
	if _calm(p, need, wide) and (_deep(p) <= need + 3.5 or _dry_near(p, 60.0) != Vector2.INF):
		return [p]
	var m := _moor([p], p, need, wide, {"sweet": _look(p).z < 0.5})
	return m.slice(1) if m.size() > 1 else [p]


## Где встать в конце дороги way: на малой глубине, поближе к by, и чтобы с дороги туда было чисто. Отдаёт дорогу вместе с этим местом,
## пусто - негде. Уговоры в o: off - к by не ближе, near - только рядом, bend - насколько круто можно свернуть (косинус), from - раньше
## какой точки не сворачивать, ray - [точка, куда, полуширина]: выход из реки, его не занимают, sweet - можно и в реке.
static func _moor(way: Array, by: Vector2, need: float, wide: float, o := {}) -> Array:
	var c: Vector2 = way[-1]
	var on: Vector2 = o.ray[1] if o.has("ray") else ((c - way[-2]) as Vector2).normalized() if way.size() > 1 else Vector2.ZERO
	var laps := [[10, 9.0, need + 3.0] if wide > 2.5 else [13, 6.0, need + 3.0], [13, 14.0, need + 4.5], [13, 14.0, INF]]
	for lap: Array in laps.slice(0, 1) if o.get("near", false) else laps:
		var spots := []
		var n: int = lap[0]
		for x in range(-n, n + 1):
			for z in range(-n, n + 1):
				var q := c + Vector2(x, z) * float(lap[1])
				var far := q.distance_to(by)
				if x * x + z * z > n * n or far < float(o.get("off", 0.0)) or o.has("ray") and _before(q, o.ray):
					continue
				var h := _deep(q)
				if h < need + 0.5 or h > float(lap[2]):
					continue
				var l := _look(q)
				if (l.y > 0.1 if l.z > 0.5 else not o.get("sweet", false)):
					continue  # проход в реку не занимают
				spots.append([far + 0.4 * q.distance_to(c) + 6.0 * maxf(0.0, h - need - 3.0) - 20.0 * on.dot((q - c).normalized()), q])
		spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var tries := 0
		for s: Array in spots:
			tries += 1
			if tries > 70:
				break
			if not _calm(s[1], need, wide):
				continue
			var road := _turn_off(way, s[1], need, wide, float(o.get("bend", -0.35)), int(o.get("from", way.size() - 14)))
			if not road.is_empty():
				return road
	return []


## Прямо перед выходом из реки: там ходят другие.
static func _before(q: Vector2, ray: Array) -> bool:
	var v := q - (ray[0] as Vector2)
	return v.dot(ray[1]) > -40.0 and absf(v.cross(ray[1])) < float(ray[2])


## Свернуть с дороги к месту q: как можно раньше, чтобы не ломать путь, но не срезая по мели и не назад.
static func _turn_off(way: Array, q: Vector2, need: float, wide: float, bend: float, from: int) -> Array:
	for i in range(clampi(from, 0, way.size() - 1), way.size()):
		var a: Vector2 = way[i]
		if a.distance_to(q) < 2.0:
			return way.slice(0, i + 1)
		if i > 0 and ((a - way[i - 1]) as Vector2).normalized().dot((q - a).normalized()) < (maxf(bend, 0.2) if i < way.size() - 1 else bend):
			continue
		if _free(a, q, need + 0.15, minf(wide, 3.0)):
			return way.slice(0, i + 1) + [q]
	return []


# --- море


## Дорога по воде от a до b: прямо, а нельзя - волной. Начинается с a, пусто - не пройти. slack - сойдёт и место рядом с b.
static func _route(a: Vector2, b: Vector2, need: float, wide: float, slack := 0.0) -> Array:
	if _free(a, b, need, minf(wide, 4.0)):
		return [a, b]
	var near := maxf(22.0, slack)
	var w := _wave(a, need, 2600, func(q: Vector2) -> float: return q.distance_to(b), func(q: Vector2, _kind: int, _h: float) -> bool: return q.distance_to(b) < near)
	var way := _pull(w.way, need, wide) if w.hit else []
	if way.is_empty():
		return []
	if way.size() > 1 and _free(way[-2], b, need, minf(wide, 4.0)):
		way[-1] = b
	elif _free(way[-1], b, need):
		way.append(b)
	elif slack <= 0.0:
		return []
	return way


## Волна по воде от a. Русло и пресная вода - клетками по 12 м, открытое море - по 24: видно на километры, а протоку не перешагнут.
## guess - сколько ещё осталось (не больше, чем на самом деле), goal - пришли ли (место, русло 1 и море 2, глубина). shut - места, где уже упёрлись в мель, most - сколько
## клеток смотреть, far - дороги длиннее не нужны. Отдаёт {way: клетки от a, hit, full - не хватило клеток, left - сколько осталось}; не
## дошли - way до той клетки, где осталось меньше всего.
## Не Harbor.fairway: тот ищет к одной точке, у её конца глубину не смотрит, а когда дороги нет, ищет втрое дольше.
static func _wave(a: Vector2, need: float, most: int, guess: Callable, goal: Callable, shut := [], far := INF, cell := 12.0, sea_only := false) -> Dictionary:
	# Клетки лежат в сплошных списках, а не в словаре: так вдвое быстрее. R - сколько их в каждую сторону, с краю - забор.
	const R := 240
	const W := R * 2 + 1
	var mid := R * W + R
	var cost := PackedFloat32Array()
	cost.resize(W * W)
	cost.fill(far if far < 1e9 else 1e9)
	var deep := PackedFloat32Array()  # глубина, -100 - ещё не смотрели
	deep.resize(W * W)
	deep.fill(-100.0)
	var kind := PackedByteArray()  # 1 - русло, 2 - солёная
	kind.resize(W * W)
	var rest := PackedFloat32Array()
	rest.resize(W * W)
	var from := PackedInt32Array()
	from.resize(W * W)
	var done := PackedByteArray()
	done.resize(W * W)
	for i in W:
		for q: int in [i, W + i, W * (W - 2) + i, W * (W - 1) + i, i * W, i * W + 1, i * W + W - 2, i * W + W - 1]:
			cost[q] = -1.0
	var hop := PackedInt32Array()
	var long := PackedFloat32Array()
	for d in D8:
		hop.append(d.y * W + d.x)
		long.append(d.length() * cell)
	var l := _look(a)
	cost[mid] = 0.0
	deep[mid] = l.x
	kind[mid] = (1 if l.y > 0.5 else 0) + (2 if l.z > 0.5 else 0)
	rest[mid] = guess.call(a)
	var base := rest[mid]
	var bins: Array[PackedInt32Array] = [PackedInt32Array([mid])]
	var at := 0
	var n := 0
	var near := INF
	var last := mid
	var hit := false
	var sea := need + MARGIN
	var bank := 0.5 if cell > 8.0 else need
	while at < bins.size() and n < most:
		if bins[at].is_empty():
			at += 1
			continue
		var c := bins[at][-1]
		bins[at].resize(bins[at].size() - 1)
		if done[c]:
			continue
		done[c] = 1
		n += 1
		var x := c % W - R
		var y := c / W - R
		var p := a + Vector2(x, y) * cell
		var s := cost[c]
		if goal.call(p, kind[c], deep[c]):
			last = c
			hit = true
			break
		if rest[c] < near:
			near = rest[c]
			last = c
		var big := kind[c] >= 2 and x % 2 == 0 and y % 2 == 0
		# В море мелкий шаг нужен в самом начале - судно могло стоять в тесноте - и у берега: там прячется устье.
		var fine := kind[c] != 2 or absi(x) < 6 and absi(y) < 6
		var shore := not big
		for step: int in [2, 1]:
			if not big if step == 2 else not (fine or shore):
				continue
			for i in 8:
				var q := c + hop[i] * step
				var g := s + long[i] * step
				if g >= cost[q]:
					continue
				var o := p + Vector2(D8[i]) * cell * step
				var m := deep[q]
				if m == -100.0:
					if shut.is_empty() or not shut.any(func(u: Vector2) -> bool: return u.distance_to(o) < 20.0):
						l = _look(o)
						m = l.x
						kind[q] = (1 if l.y > 0.5 else 0) + (2 if l.z > 0.5 else 0)
						if sea_only and kind[q] == 1:
							m = -1.0
					else:
						m = -1.0
					deep[q] = m
					rest[q] = guess.call(o)
				if step == 2:
					if m < sea or _deep((p + o) * 0.5) < sea:
						shore = true
						continue
				# В русле мель посередине не смотрят: между клетками есть глубже, найдут потом.
				elif m < (bank if kind[q] & 1 else need):
					continue
				elif (kind[q] | kind[c] == 2 or cell < 8.0) and _deep((p + o) * 0.5) < need:
					continue
				elif kind[q] == 2 and not big and not (absi(x) < 6 and absi(y) < 6) and ((q % W - R) % 2 != 0 or (q / W - R) % 2 != 0):
					continue
				if m < need:
					# У самого берега реки мелко: держатся середины, а не режут углы. А в проход с моря входят по глубокому, не поперёк отмели.
					g += cell if kind[q] & kind[c] & 1 else cell * 6.0
				var f := g + rest[q]
				if g >= cost[q] or f > far:
					continue
				cost[q] = g
				from[q] = c
				var k := maxi(0, int((f - base) / cell))
				while bins.size() <= k:
					bins.append(PackedInt32Array())
				bins[k].append(q)
				at = mini(at, k)
	var way := []
	var c := last
	while c != mid:
		way.push_front(a + Vector2(c % W - R, c / W - R) * cell)
		c = from[c]
	way.push_front(a)
	return {"way": way, "hit": hit, "full": n >= most, "left": near}


## Натянуть дорогу из клеток по морю: углы срезают, но с запасом от мелей. Пусто - между клетками оказалась мель, где - в bad.
static func _pull(way: Array, need: float, wide: float, bad := []) -> Array:
	var out := [way[0]]
	var i := 0
	while i < way.size() - 1:
		var j := i + 1
		# Дальше - вдвое, пока видно, потом ближе: каждую точку проверять незачем.
		var hop := 1
		while j < way.size() - 1:
			var k := mini(way.size() - 1, j + hop)
			if _free(way[i], way[k], need + 0.1, wide + 4.0):
				j = k
				hop *= 2
			elif hop > 1:
				hop = 1
			else:
				break
		if j == i + 1 and not _free(way[i], way[j], need):
			# Между крупными клетками спряталась коса: смотрят вокруг неё мелко.
			var by := _thread(way[i], way[j], need)
			if by.is_empty():
				bad.append(way[j])
				return []
			out.append_array(by)
		else:
			out.append(way[j])
		i = j
	return out


## Пройти от a к b, которые рядом, там, где на прямой мель: клетки по 5 м и всюду глубоко. Отдаёт точки после a, пусто - не пройти.
static func _thread(a: Vector2, b: Vector2, need: float) -> Array:
	for more: float in [0.12, 0.0]:
		var w := _wave(a, need + more, 220, func(q: Vector2) -> float: return q.distance_to(b), func(q: Vector2, _kind: int, _h: float) -> bool: return q.distance_to(b) < 5.0, [], INF, 5.0)
		var way: Array = w.way
		if w.hit and range(1, way.size()).all(func(k: int) -> bool: return _free(way[k - 1], way[k], need)):
			return _thin(way, 1.5, need).slice(1)
	return []


## Ближайшее к by место, где воды хватает: в море или в русле. Озеро не в счёт: туда с моря не попасть. INF - нет ближе far.
static func _water(by: Vector2, need: float, far: float, pond := false) -> Vector2:
	var r := 0.0
	while r < far:
		var n := maxi(1, int(TAU * r / 13.0))
		for i in n:
			var q := by + Vector2.from_angle(i * TAU / n) * r
			var h := _deep(q)
			if h < 0.5:
				continue
			var l := _look(q)
			if l.y > 0.5 or h >= need and (l.z > 0.5 or pond):
				return q
		r += 11.0
	return Vector2.INF


## Ближняя суша кругом, по одной на сторону света из двенадцати, от ближних к дальним.
static func _shores(p: Vector2, far: float) -> Array:
	var out := []
	var got := {}
	var r := 12.0
	while r < far:
		var n := maxi(12, int(TAU * r / clampf(r * 0.1, 12.0, 34.0)))
		for i in n:
			var s := i * 12 / n
			if got.has(s):
				continue
			var q := p + Vector2.from_angle(i * TAU / n) * r
			if Exodus.land(q.x, q.y):
				got[s] = true
				out.append(q)
				far = minf(far, r * 1.6 + 120.0)
		r += clampf(r * 0.12, 12.0, 34.0)
	return out


# --- до поселения


static func _town(p: Vector2, k: String, towns: Array, need: float, wide: float, keep: Dictionary) -> Dictionary:
	var pond := _look(p).z < 0.5
	var list := []
	for t: Dictionary in towns:
		if k == "port" and not t.get("pier", false):
			continue
		var at := G.flat(t.at)
		if at.distance_to(p) < 4200.0:
			list.append({"id": t.id, "at": at, "far": at.distance_to(p)})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.far < b.far)
	# Стоят у деревни и просят к поселению - значит, к другому. Своё - только если плыть больше некуда или туда и шли.
	var mine := []
	if str(keep.get("id", "")) != "":
		var same := list.filter(func(t: Dictionary) -> bool: return str(t.id) == str(keep.id))
		list = same if not same.is_empty() else list
	else:
		mine = list.filter(func(t: Dictionary) -> bool: return t.far < 120.0)
		list = list.filter(func(t: Dictionary) -> bool: return t.far >= 120.0)
	var goals := []
	for t: Dictionary in list:
		if goals.size() >= 6:
			break
		t.to = _water(t.at, need + MARGIN, 240.0, pond and float(t.far) < 500.0)
		if t.to != Vector2.INF:
			goals.append(t)
	if not goals.is_empty():
		var got := _nearest(p, k, goals, need, wide, keep)
		if not got.is_empty():
			keep.id = got.id
			return _lay(got.way, got.end, keep, got.id)
	if not mine.is_empty():
		return _done(_stay(p, need, wide), k, keep, mine[0].id)
	return _done([], k, keep)


## Ближняя по воде из целей: {way - дорога вместе с рейдом, id, end}. Пусто - ни до одной не дойти.
static func _nearest(p: Vector2, k: String, goals: Array, need: float, wide: float, keep: Dictionary) -> Dictionary:
	var shut := []
	var at := PackedVector2Array(goals.map(func(t: Dictionary) -> Vector2: return t.to))
	var guess := func(q: Vector2) -> float:
		var best := INF
		for o in at:
			best = minf(best, q.distance_squared_to(o))
		return maxf(0.0, sqrt(best) - 30.0)
	for lap in 2:
		var found := [{}]
		var goal := func(q: Vector2, kind: int, _h: float) -> bool:
			for i in at.size():
				if q.distance_to(at[i]) < (16.0 if kind & 1 else 30.0):
					found[0] = goals[i]
					return true
			return false
		var w := _wave(p, need, 2700 if lap == 0 else 1400, guess, goal, shut)
		# Просмотрели километры, а воде конца нет: идут туда, где ближе, и ищут снова. Каждый раз ближе прежнего - кругами не ходят.
		if not w.hit and (not w.full or float(w.left) > float(keep.get("left", guess.call(p))) - 150.0):
			return {}
		var id: Variant = found[0].id if w.hit else ""
		var cells: Array = w.way
		var s := 0.0
		for i in range(1, cells.size()):
			s += (cells[i] as Vector2).distance_to(cells[i - 1])
			if s > 1500.0 and i < cells.size() - 14:
				# Дальше дорогу уточнят по пути: вся сразу - это сотня миллисекунд.
				cells = cells.slice(0, i + 1)
				break
		var fit := _fit(cells, need, wide)
		if fit.shoal != Vector2.INF:
			shut.append(fit.shoal)  # судну здесь мелко: ищут в обход
			continue
		var way: Array = fit.way
		if not w.hit:
			keep.left = snappedf(w.left, 0.1)
		if not w.hit or cells.size() < (w.way as Array).size():
			return {"way": way, "id": id, "end": ""}
		if _look(way[-1]).z > 0.5:
			var moor := _moor(way, found[0].at, need, wide, {"off": 30.0 + wide})
			way = moor if not moor.is_empty() else way
		return {"way": way, "id": id, "end": k}
	return {}


## Дорогу из клеток - на середину русла, а по морю - натянуть. {way, shoal - где оказалось мелко, INF - нигде}.
static func _fit(cells: Array, need: float, wide: float) -> Dictionary:
	var bed := cells.map(func(q: Vector2) -> bool: return _look(q).z < 0.5 or _look(q).y > 0.5)
	var way := [cells[0]]
	var i := 0
	while i < cells.size() - 1:
		var j := i
		while j < cells.size() - 1 and bed[j + 1] == bed[i + 1]:
			j += 1
		var run := [way[-1]] + cells.slice(i + 1, j + 1)
		if bed[i + 1]:
			var mid := _middle(run, need)
			if mid.shoal != Vector2.INF:
				return {"way": [], "shoal": mid.shoal}
			way.append_array((mid.way as Array).slice(1))
		else:
			var bad := []
			var sea := _pull(run, need, wide, bad)
			if sea.is_empty():
				return {"way": [], "shoal": bad[0]}
			way.append_array(sea.slice(1))
		i = j
	return {"way": _short(way, need, wide), "shoal": Vector2.INF}


## У моря клетки порой заводят в устье и обратно: где с воды видно дальше, там срезают.
static func _short(way: Array, need: float, wide: float) -> Array:
	var salt := way.map(func(q: Vector2) -> bool: return _look(q).z > 0.5)
	var out := [way[0]]
	var i := 0
	while i < way.size() - 1:
		var j := i + 1
		if salt[i]:
			var k := j + 1
			while k < mini(way.size(), i + 16) and salt[k]:
				if _free(way[i], way[k], need + 0.1, wide + 4.0) or (way[i] as Vector2).distance_to(way[k]) < 60.0 and _free(way[i], way[k], need + 0.1, 2.0):
					j = k
				k += 1
		out.append(way[j])
		i = j
	return out


static func _middle(run: Array, need: float) -> Dictionary:
	# Сперва ровно через STEP: клетки идут лесенкой.
	var even := [run[0]]
	var left := STEP
	for i in range(1, run.size()):
		var a: Vector2 = run[i - 1]
		var l := a.distance_to(run[i])
		while l >= left and l > 0.0:
			a = a.move_toward(run[i], left)
			even.append(a)
			l = a.distance_to(run[i])
			left = STEP
		left -= l
	if (even[-1] as Vector2).distance_to(run[-1]) > 4.0:
		even.append(run[-1])
	var out := [even[0]]
	var w := 0.0
	for i in range(1, even.size()):
		var q: Vector2 = even[i]
		var d := ((even[mini(even.size() - 1, i + 3)] - even[maxi(0, i - 3)]) as Vector2).normalized()
		if _bed(q):
			var m := _mid(q, d, w)
			if not m.is_empty() and (m[0] as Vector2).distance_to(q) < 16.0:
				q = m[0]
				w = m[1]
		if (q - out[-1] as Vector2).dot(d) < 3.0 and i < even.size() - 1:
			continue  # на повороте точки сходятся: назад не ходят
		if not _free(out[-1], q, need) and not (i == 1 and _deep(out[0]) < need):
			var n := Vector2(-d.y, d.x)
			var by := []
			for r: float in [1.5, -1.5, 3.0, -3.0, 5.0, -5.0, 8.0, -8.0]:
				if _free(out[-1], q + n * r, need):
					by = [q + n * r]
					break
			if by.is_empty():
				by = _thread(out[-1], q, need)
			if by.is_empty():
				return {"way": [], "shoal": q}
			out.append_array(by.slice(0, -1))
			q = by[-1]
		out.append(q)
	return {"way": _thin(_soft(out, need), 1.2, need), "shoal": Vector2.INF}


# --- до земли


static func _land(p: Vector2, nose: Vector2, need: float, wide: float, keep: Dictionary) -> Dictionary:
	var here := _look(p)
	if here.z < 0.5:
		return _done(_stay(p, need, wide), "land", keep)  # в реке берег и так рядом
	var best := []
	var left := INF
	var tries := 0
	for l: Vector2 in _shores(p, 3000.0):
		if left < INF and p.distance_to(l) > left or tries > 2:
			break
		tries += 1
		var to := _water(l, need + 0.5, 300.0)
		if to == Vector2.INF:
			continue
		var way := _route(p, to, need, wide, 60.0) if p.distance_to(to) > 20.0 else [p]
		if way.is_empty():
			continue
		var moor := _moor(way, l, need, wide)
		if not moor.is_empty() and _long(moor) < left:
			best = moor
			left = _long(moor)
			if left < p.distance_to(l) * 1.3 + 60.0:
				break
	if not best.is_empty():
		return _lay(best if best.size() > 1 else [p, p], "land", keep)
	# Земли не видно: идут, куда смотрели, там спросят снова.
	var r := minf(_reach(p, p + nose * MOST, need + MARGIN, wide), MOST)
	return _done([p + nose * (r - 30.0 if r < MOST else MOST)], "", keep) if r > 180.0 else _done([], "land", keep)


# --- по стороне света


static func _way(p: Vector2, nose: Vector2, need: float, wide: float, keep: Dictionary) -> Dictionary:
	if not keep.has("line"):
		keep.line = [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]
	var o := Vector2(float(keep.line[0]), float(keep.line[1]))
	var s := (p - o).dot(nose)
	var off := (p - o - nose * s).length()
	if off > 700.0:
		# Обход увёл далеко: прежней черты уже не держатся, только стороны.
		o = p
		s = 0.0
		off = 0.0
		keep.line = [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]
	var deep := need + MARGIN
	var side := wide + 4.0
	var inland := _sweet(p)
	# На прежнюю черту возвращаются полого, а если она ещё занята сушей - просто держат курс.
	if off > 4.0:
		var back := o + nose * (s + maxf(MOST, off * 2.0))
		var q := p + (back - p).limit_length(MOST)
		if _free(p, q, deep, side) and _free(q, q + nose * 150.0, deep, side) and (inland or not _sweet(q)):
			return _done([q], "", keep)
	var b := _reach(p, p + nose * SIGHT, deep, side)
	if not inland:
		# С моря в реку по стороне света не заходят, даже если она выводит на другую сторону: материк есть материк.
		var on := 14.0
		while on < minf(b, SIGHT):
			if _sweet(p + nose * on):
				b = on
				break
			on += 14.0
	if b == INF:
		return _done([p + nose * MOST], "", keep)
	# Обход: за препятствием, где дальше по курсу снова чисто. Издалека берут наискось, не доходя. Вдвое длиннее прямой - уже не обход.
	var past := b + 220.0
	var clear := func(q: Vector2, _kind: int, _h: float) -> bool:
		if (q - p).dot(nose) < past:
			return false
		for r: float in [30.0, 60.0, 120.0, 190.0, 260.0, 330.0]:
			if _deep(q + nose * r) < deep:
				return false
		return _free(q, q + nose * 380.0, deep, side)
	var w := _wave(p, need, 3000, func(q: Vector2) -> float: return maxf(0.0, past - (q - p).dot(nose)), clear, [], past * 2.0 + 300.0, 12.0, not inland)
	if w.hit:
		var way := _pull(w.way, need, wide)
		if not way.is_empty():
			return _lay(way, "", keep)
	if b > 420.0:
		return _done([p + nose * minf(MOST, b - 200.0)], "", keep)  # ближе видно лучше: оттуда посмотрят ещё раз
	var lead := [p]
	var r := 14.0
	while r < b - 4.0:
		lead.append(p + nose * r)
		r += 14.0
	var moor := _moor(lead, p + nose * b, need, wide)
	if moor.size() < 2:
		moor = [p] + _stay(p, need, wide)
	return _done(_thin(moor, 1.0, need).slice(1) if moor.size() > 2 else moor.slice(1), "wall", keep)


# --- вдоль берега


## Можно ли здесь идти вдоль берега: суша не ближе r, воды с запасом и рядом не мелко. Кольца частые: между редкими прячется островок.
## on - шагнули в эту сторону с места, где всё хорошо: смотрят только вперёд.
static func _off_shore(q: Vector2, r: float, need: float, wide: float, on := Vector2.ZERO) -> bool:
	if _deep(q) < need + 0.5:
		return false
	var a := on.angle() - PI * 0.5
	var k := 0.5 if on != Vector2.ZERO else 1.0
	for i in int(24 * k) + 1:
		if _dry(q + Vector2.from_angle(a + i * TAU / 24.0) * r):
			return false
	for i in int(16 * k) + 1:
		if _dry(q + Vector2.from_angle(a + i * TAU / 16.0) * r * 0.72):
			return false
	for i in int(12 * k) + 1:
		if _deep(q + Vector2.from_angle(a + i * TAU / 12.0) * maxf(wide + 6.0, r * 0.45)) < need + 0.1:
			return false
	return true


## Прямая, с которой до берега везде не меньше r.
static func _clear_of(a: Vector2, b: Vector2, r: float, need: float, wide: float) -> bool:
	if not _free(a, b, need + MARGIN, wide + 4.0):
		return false
	var n := maxi(1, int(a.distance_to(b) / 18.0))
	for k in range(1, n):
		if not _off_shore(a.lerp(b, float(k) / n), r, need, wide):
			return false
	return true


## Вдоль берега, что со стороны hand: катятся вокруг суши шаром, к берегу прижимаются, но не ближе COAST. Упёрлись - отступают на шаг и
## берут мористее, а не вышло и так - протискиваются шаром поменьше.
static func _hug(p: Vector2, d: Vector2, hand: float, need: float, wide: float, far: float) -> Array:
	const S := 20.0
	var out := [p]
	var was := []  # как шли к каждой точке: [куда смотрели до неё, какой поворот взяли]
	var r := COAST
	var loose := 0  # сколько шагов подряд берега сбоку не чувствуют
	var top := 5
	var back := 14
	while (out.size() - 1) * S < far:
		if loose > 1:
			# Берег ушёл из-под борта: идут прямо к нему, а не кружат на месте.
			var l := _dry_near(p, 260.0, d, hand)
			if l == Vector2.INF:
				break
			d = (l - p).normalized()
			top = mini(top, 0)
		# Прошли теснину - отходят от берега обратно: сперва пробуют шаром побольше, но круто ради этого не сворачивают.
		var got := false
		for big: float in [minf(COAST, r + 8.0), r] if r < COAST else [r]:
			for i in range(top, -12 if big == r else -5, -1):
				var t := d.rotated(hand * i * PI / 12.0)
				if _off_shore(p + t * S, big, need, wide, t) and _free(p, p + t * S, need + 0.1):
					loose = loose + 1 if i == 5 or loose > 1 and i == 0 else 0
					was.append([d, i])
					p += t * S
					d = t
					r = big
					got = true
					break
			if got:
				break
		if got:
			out.append(p)
			top = 5
		elif back > 0 and not was.is_empty():
			back -= 1
			out.pop_back()
			p = out[-1]
			d = was[-1][0]
			top = int(was.pop_back()[1]) - 1
			loose = 0
		elif r < 16.0:
			break
		else:
			r -= 8.0
			top = 5
			loose = 0
	return out


## Ближний берег. d и hand - только с этой стороны по ходу: напротив, через пролив, чужой.
static func _dry_near(p: Vector2, far: float, d := Vector2.ZERO, hand := 0.0) -> Vector2:
	var r := 20.0
	while r < far:
		for i in 24:
			var o := Vector2.from_angle(i * TAU / 24.0)
			if hand != 0.0 and d.cross(o) * hand < -0.3:
				continue
			if _dry(p + o * r):
				return p + o * r
		r += 14.0
	return Vector2.INF


static func _along(p: Vector2, nose: Vector2, need: float, wide: float, keep: Dictionary) -> Dictionary:
	var lead := [p]
	var at := p
	var d := nose
	var l := Vector2.INF
	if keep.has("hand"):
		# Берег уже сбоку: он или мель перед ним. Другого не ищут.
		d = Vector2(float(keep.to[0]), float(keep.to[1])).normalized()
	else:
		var by := _shores(p, 2400.0)
		if by.is_empty():
			# Берега не видно: идут, куда смотрели.
			var r := minf(_reach(p, p + nose * MOST, need + MARGIN, wide), MOST)
			return _done([p + nose * (r - 30.0 if r < MOST else MOST)], "", keep) if r > 180.0 else _done([], "shoal", keep)
		l = by[0]
		var out := (p - l).normalized()
		d = Vector2(-out.y, out.x)
		d = d if d.dot(nose) >= 0.0 else -d
		# Далеко от берега - сперва к нему: туда, где станет можно идти вдоль.
		if p.distance_to(l) > COAST + 40.0:
			var q := l + out * COAST
			while q.distance_to(p) > 30.0 and not _off_shore(q, COAST * 0.9, need, wide):
				q = q.move_toward(p, 10.0)
			if q.distance_to(p) > 30.0:
				lead = _route(p, q, need, wide)
				if lead.is_empty():
					return _done(_stay(p, need, wide), "wall", keep)
				at = q
				if _long(lead) > MOST + 60.0:
					return _lay(lead, "", keep)  # сторону выберут у берега
		keep.hand = 1.0 if d.cross(-out) > 0.0 else -1.0
	var hand := float(keep.hand)
	var marks := []
	var path := _skip_bays(_hug(at, d, hand, need, wide, 1300.0), hand, need, wide, marks)
	if path.size() < 4:
		return _done(_stay(p, need, wide), "wall", keep)
	# К берегу выходят наискось, а не упираются в него и сворачивают.
	var j := 0
	if lead.size() > 1:
		lead.pop_back()
		for i in range(1, mini(path.size(), 14)):
			if _clear_of(lead[-1], path[i], COAST * 0.7, need, wide):
				j = i
	# Кусок кончают у берега: посреди входа в бухту следующий повернул бы в неё.
	var e := j
	var s := _long(lead + [path[j]])
	while e < path.size() - 1 and (s < RUN or marks.any(func(m: Vector2i) -> bool: return m.x < e and e < m.y)):
		e += 1
		s += (path[e - 1] as Vector2).distance_to(path[e])
	path = _smooth(path, need)
	var to := ((path[e] - path[maxi(0, e - 2)]) as Vector2).normalized() if e > 0 else d
	keep.to = [snappedf(to.x, 0.001), snappedf(to.y, 0.001)]
	return _lay(lead + _thin(path.slice(j, e + 1), 3.0, need + 0.1, minf(wide, 4.0)), "", keep)


static func _smooth(way: Array, need: float) -> Array:
	var out := way.duplicate()
	for t in 4:
		var was := out.duplicate()
		for i in range(1, out.size() - 1):
			var q: Vector2 = (was[i - 1] + was[i] * 2.0 + was[i + 1]) * 0.25
			if _round(q, 7.0, need + 0.1) and _free(out[i - 1], q, need + 0.1) and _free(q, was[i + 1], need + 0.1):
				out[i] = q
	return out


## Бухту проходят мимо: от мыса к мысу, если между ними чисто и вдоль берега вышло бы в полтора раза дальше. Какие точки легли на такую
## прямую, записывают в marks: [первая, последняя].
static func _skip_bays(way: Array, hand: float, need: float, wide: float, marks: Array) -> Array:
	const S := 20.0
	var i := 0
	while i < way.size() - 8 and i * S < 700.0:
		var best := -1
		var on := ((way[i + 1] - way[maxi(0, i - 1)]) as Vector2).normalized()
		var gain := 60.0
		var area := 0.0
		for j in range(i + 1, way.size()):
			area += (way[j - 1] - way[i] as Vector2).cross(way[j] - way[i])
			var c := (way[i] as Vector2).distance_to(way[j])
			# По знаку площади видно, что осталось внутри: вода бухты или сам остров.
			# А прямая назад - это уже из глубины пролива: там идут своим берегом дальше.
			if c < BAY and (j - i) * S > c * 1.5 and (j - i) * S - c > gain and area * hand < 0.0 and on.dot(way[j] - way[i]) > c * 0.1:
				gain = (j - i) * S - c
				best = j
		if best > 0 and _clear_of(way[i], way[best], COAST * 0.7, need, wide):
			var a: Vector2 = way[i]
			var b: Vector2 = way[best]
			var n := int(a.distance_to(b) / S)
			var over := []
			for k in range(1, n):
				over.append(a.lerp(b, float(k) / n))
			way = way.slice(0, i + 1) + over + way.slice(best)
			marks.append(Vector2i(i, i + over.size() + 1))
			i += over.size() + 1
		else:
			i += 1
	return way
