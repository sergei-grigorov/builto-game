class_name Warp
## Верповка: как судну отойти от стенки и подойти к ней, никого и ничего не задев. Сперва его отводят от стенки, курса не меняя, потом
## ведут на чистую воду и только там разворачивают. К причалу - тем же путём обратно. Всё считается по обводу с выносом: бушприт за
## носом, руль, гик и шлюпка за кормой. Считать можно в потоке: мира, кроме глубин, здесь не трогают.

const S := 2.0  # шаг, которым ищут дорогу
const REACH := 130.0  # дальше этого от причала чистую воду не ищут
const SIDE := 1.5  # ближе к чужому идут, только если иначе никак
const ROOM := 1.5  # запас вокруг разворота


## Обвод судна по чертежу: полосы вдоль корпуса [от, до, полуширина], вперёд - плюс.
static func outline(l: float, wide: float, sprit: float) -> Array:
	var over := maxf(2.4, l * 0.14)  # свес носа с фигурой, а за кормой - руль, гик и шлюпка на балках
	var out := [[-l * 0.5, l * 0.5, wide * 0.5 + 0.2], [l * 0.5, l * 0.5 + over, wide * 0.27], [-l * 0.5 - over, -l * 0.5, wide * 0.36]]
	if sprit > over:
		out.append([l * 0.5 + over, l * 0.5 + sprit + 0.6, 0.6])
	return out


static func by_plan(plan: String) -> Array:
	var c := Traders.of(plan)
	return outline(float(c.l), float(c.wide), float(c.sprit))


## Обвод судна, что уже стоит в мире. Чертежа может и не быть: его построил игрок.
static func by_hull(s: Vehicle, plan := "") -> Array:
	return by_plan(plan) if Traders.has(plan) else [[-s._hi.z - 0.4, -s._lo.z + 0.4, s._wide * 0.5 + 0.2]]


## Докуда корпус достаёт от своей середины.
static func reach(o: Array) -> float:
	var r := 0.0
	for q: Array in o:
		r = maxf(r, Vector2(maxf(absf(q[0]), absf(q[1])), q[2]).length())
	return r


## Тот же обвод прямоугольниками на воде, см. Dockside._box. pad - насколько шире.
static func rects(o: Array, at: Vector3, yaw: float, pad := 0.0) -> Array:
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	return o.map(func(q: Array) -> Array: return Dockside._box(at + f * (float(q[0]) + float(q[1])) * 0.5, yaw, float(q[1]) - float(q[0]) + pad * 2.0, float(q[2]) * 2.0 + pad * 2.0))


static func hits(o: Array, at: Vector3, yaw: float, walls: Array, pad := 0.0) -> bool:
	var r := reach(o) + pad * 1.5
	var c := G.flat(at)
	var me := []
	for w: Array in walls:
		var far := r + float(w[3]) + float(w[4])
		if c.distance_squared_to(w[0]) > far * far:
			continue
		if me.is_empty():
			me = rects(o, at, yaw, pad)
		for q: Array in me:
			if Dockside._cross(q, w):
				return true
	return false


## Сколько от точки до прямоугольника.
static func gap(p: Vector2, w: Array) -> float:
	var d := p - (w[0] as Vector2)
	return Vector2(maxf(0.0, absf(d.dot(w[1])) - float(w[3])), maxf(0.0, absf(d.dot(w[2])) - float(w[4]))).length()


## Чисто ли вокруг настолько, что судно развернётся на месте.
static func open(o: Array, at: Vector3, need: float, walls: Array) -> bool:
	var r := reach(o) + ROOM
	var c := G.flat(at)
	for w: Array in walls:
		if gap(c, w) < r:
			return false
	for i in 8:
		var a := i * TAU / 8.0
		if Dockside._deep(at + Vector3(cos(a), 0, sin(a)) * r * 0.62) < need:
			return false
	return Dockside._deep(at) >= need


## Дорога от причала на чистую воду, курс всё время один. to - ведут не на любую, а к этому месту. soft - чего касаются, только если
## иначе не пройти: стрела крана, лодки на привязи. Пусто - дороги нет.
static func lead(o: Array, at: Vector3, yaw: float, need: float, walls: Array, soft := [], to := Vector3.INF) -> Array:
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var r := Vector3(-f.z, 0, f.x)
	var l := -float(o[0][0]) * 2.0
	var near := walls.filter(func(w: Array) -> bool: return gap(G.flat(at), w) < REACH + reach(o))
	# С кем уже борт о борт или на ком стоит, от тех как раз и отходят.
	var on := near.filter(func(w: Array) -> bool: return hits(o, at, yaw, [w]))
	if not on.is_empty():
		near = near.filter(func(w: Array) -> bool: return not w in on)
		soft = soft + on
	# У причала бывает мельче, чем судну хочется: там, где оно стоит, оно и пройдёт.
	var bed := INF
	for k: float in [-0.45, 0.0, 0.45]:
		bed = minf(bed, Dockside._deep(at + f * l * k))
	var least := minf(need, bed)
	var spot := func(c: Vector2i) -> Vector3: return at + r * c.x * S + f * c.y * S
	var goal := Vector2i(roundi((to - at).dot(r) / S), roundi((to - at).dot(f) / S)) if to != Vector3.INF else Vector2i.ZERO
	var from := {Vector2i.ZERO: Vector2i.ZERO}
	var cost := {Vector2i.ZERO: 0.0}
	var tax := {}  # во сколько раз дороже чистой воды: -1 - нельзя
	var bins: Array = [[Vector2i.ZERO]]
	var i := 0
	var n := 0
	while i < bins.size() and n < 6000:
		if bins[i] == null or (bins[i] as Array).is_empty():
			i += 1
			continue
		var c: Vector2i = (bins[i] as Array).pop_back()
		if int(float(cost[c]) / S) < i:
			continue  # сюда уже дошли дешевле
		n += 1
		var p: Vector3 = spot.call(c)
		if to != Vector3.INF and c == goal or to == Vector3.INF and open(o, p, need, near):
			var out := [p]
			while c != Vector2i.ZERO:
				c = from[c]
				out.push_front(spot.call(c))
			if to != Vector3.INF:
				out.append(Vector3(to.x, p.y, to.z))
			return _straight(o, out, yaw, near, soft, l, least)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var q := c + d
			if Vector2(q).length() * S > REACH:
				continue
			if not tax.has(q):
				var x: Vector3 = spot.call(q)
				tax[q] = -1.0 if not Dockside._floats(x, yaw, l, least) or hits(o, x, yaw, near) else 9.0 if hits(o, x, yaw, soft) else 3.0 if hits(o, x, yaw, near, SIDE) else 1.0
			if float(tax[q]) < 0.0:
				continue
			# Между шагами тоже никого: судно длинное, а бушприт тонкий.
			if d.x != 0 and float(tax[q]) > 1.0 and hits(o, spot.call(c).lerp(spot.call(q), 0.5), yaw, near):
				continue
			var g := float(cost[c]) + d.length() * S * float(tax[q])
			if cost.has(q) and float(cost[q]) <= g:
				continue
			cost[q] = g
			from[q] = c
			var b := int(g / S)
			while bins.size() <= b:
				bins.append(null)
			if bins[b] == null:
				bins[b] = []
			(bins[b] as Array).append(q)
	return []


## Лишние повороты долой: где между двумя точками прямая чиста, там и идут прямо.
static func _straight(o: Array, way: Array, yaw: float, walls: Array, soft: Array, l: float, need: float) -> Array:
	var out := [way[0]]
	var i := 0
	while i < way.size() - 1:
		var k := way.size() - 1
		while k > i + 1 and not _clean(o, way[i], way[k], yaw, walls, soft, l, need, way.slice(i, k + 1)):
			k -= 1
		out.append(way[k])
		i = k
	return out


static func _clean(o: Array, a: Vector3, b: Vector3, yaw: float, walls: Array, soft: Array, l: float, need: float, by: Array) -> bool:
	var d := (b - a).normalized()
	if by.all(func(p: Vector3) -> bool: return ((p - a) - d * (p - a).dot(d)).length() < 0.05):
		return true  # и так шли прямо
	var n := ceili(a.distance_to(b))
	for i in range(1, n + 1):
		var p := a.lerp(b, i / float(n))
		if hits(o, p, yaw, walls, SIDE) or hits(o, p, yaw, soft) or not Dockside._floats(p, yaw, l, need):
			return false
	return true


## Клетки, через которые фарватеру нельзя: в них или рядом стоит причал либо судно. Ключ - клетка, значение - кто рядом.
static func grid(a: Vector3, step: float, walls: Array, wide: float) -> Dictionary:
	var out := {}
	for w: Array in walls:
		var r := float(w[3]) + float(w[4]) + wide + step
		var c: Vector2 = ((w[0] as Vector2) - G.flat(a)) / step
		var n := ceili(r / step)
		for x in range(floori(c.x) - n, ceili(c.x) + n + 1):
			for z in range(floori(c.y) - n, ceili(c.y) + n + 1):
				if gap(G.flat(a) + Vector2(x, z) * step, w) < wide + step * 0.75:
					(out.get_or_add(Vector2i(x, z), []) as Array).append(w)
	return out


## Заденет ли судно кого-то на прямой между двумя точками. wide - сколько ему нужно в каждую сторону.
static func barred(a: Vector2, b: Vector2, walls: Array, wide: float) -> bool:
	var d := (b - a).normalized()
	var me := [(a + b) * 0.5, d, Vector2(-d.y, d.x), a.distance_to(b) * 0.5 + wide * 0.5, wide]
	return walls.any(func(w: Array) -> bool: return Dockside._cross(me, w))
