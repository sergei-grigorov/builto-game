class_name Seaway
## Фарватер: путь по воде, где судно не сядет на мель. Нужен рулевому, стоянке на стапель и встречным судам.


## Глубина в этом месте с учётом выкопанного дна. Меньше нуля - суша.
static func depth(p: Vector3) -> float:
	var l := G.world.water_level(p.x, p.z)
	if l < -900.0:
		return -1.0
	return l - (G.world.surface(p.x, p.z, l + 0.2) if G.terrain.loaded(p) else G.world.height(p.x, p.z))


## Путь клетками по 6 м от a до b, глубина не меньше need. У самого стапеля мелко, поэтому конец пути свободен от проверки.
static func path(a: Vector3, b: Vector3, need: float) -> Array:
	const S := 6.0
	const R := 34
	var mid := (a + b) * 0.5
	var cell := func(p: Vector3) -> Vector2i: return Vector2i(roundi((p.x - mid.x) / S), roundi((p.z - mid.z) / S))
	var from: Vector2i = cell.call(a)
	var goal: Vector2i = cell.call(b)
	if maxi(absi(from.x), absi(from.y)) > R or maxi(absi(goal.x), absi(goal.y)) > R:
		return []
	var seen := {from: from}
	var turn: Array[Vector2i] = [from]
	var i := 0
	var found := false
	while i < turn.size() and i < 5200:
		var c := turn[i]
		i += 1
		if c == goal:
			found = true
			break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var n := c + d
			if seen.has(n) or maxi(absi(n.x), absi(n.y)) > R:
				continue
			var p := Vector3(mid.x + n.x * S, 0, mid.z + n.y * S)
			var near := (n - goal).length() < 3.5
			if depth(p) < (0.4 if near else need) and n != goal:
				continue
			seen[n] = c
			turn.append(n)
	if not found:
		return []
	var out := [b]
	var c := goal
	while c != from:
		out.push_front(Vector3(mid.x + c.x * S, b.y, mid.z + c.y * S))
		c = seen[c]
	# Лишние точки на прямой выбрасываем.
	var k := 1
	while k < out.size() - 1:
		if ((out[k] - out[k - 1]) as Vector3).normalized().dot(((out[k + 1] - out[k]) as Vector3).normalized()) > 0.995:
			out.remove_at(k)
		else:
			k += 1
	return out
