class_name Bowwork
## Гальюн большого корабля: водорез перед форштевнем, на его конце носовая фигура, от неё к скулам гнутые регели в три ряда со
## стойками, между верхними - решётчатая площадка. Едет вместе с фигурой (data.head), поэтому отдельной детали нет.


## Насколько водорез вынесен вперёд.
static func jut(L: float) -> float:
	return clampf(L * 0.052, 1.4, 3.0)


## Точки в осях фигуры, at - её место в осях киля. main - главная палуба: регели приходят к борту под самым фальшбортом.
static func plan(s: Yard.Ship, at: Vector3, main: float) -> Dictionary:
	var L := s.len()
	var st := s.stations[-1]
	var deep := float(s.keel.data.draw)
	var knee := []  # [y, x у штевня, x наружу]
	for i in 9:
		var t := i / 8.0
		var y := lerpf(deep + 0.3, at.y - 0.15, t)
		var x := L * 0.5 + Shaped.fore(st, y) + 0.10 + L * 0.007
		knee.append([snappedf(y - at.y, 0.01), snappedf(x - at.x - 0.25, 0.01), snappedf(minf(lerpf(x, at.x, pow(t, 1.7)), at.x) - at.x + 0.12, 0.01)])
	# Концы регелей лежат на борту у последнего шпангоута, один над другим.
	var a: Dictionary = {}
	for q in s.stations:
		if q.has("p"):
			a = q
	var rails := []
	for r in 3:
		var y := main + Shaped.KEEL.x * 0.5 + 0.75 - r * 0.85
		var from := Vector3(float(a.x) + Shaped.fore(a, y) + 0.2, y, Shaped.breadth(a, y - Shaped.KEEL.x * 0.5) + 0.10)
		var to := at + Vector3(-0.15, 0.10 - r * 0.42, 0.16)
		# Скула полная: сперва регель огибает её, потом круто уходит к фигуре и провисает.
		var bow := Vector3(L * 0.5 + Shaped.fore(st, y) - 0.1, y - 0.25, from.z * 0.80)
		var mid := Vector3(lerpf(bow.x, to.x, 0.45), minf(y, to.y) - 0.45, from.z * 0.34)
		var line := []
		for i in 13:
			var p := _bez(from, bow, mid, to, i / 12.0)
			line.append_array([snappedf(p.x - at.x, 0.01), snappedf(p.y - at.y, 0.01), snappedf(p.z, 0.01)])
		rails.append(line)
	return {"knee": knee, "rails": rails}


static func _bez(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t


static func soup(s: Shaped.Soup, d: Dictionary) -> void:
	var gold := Color("e6b84a")
	var knee: Array = d.knee
	s.mark("knee")
	var w := 0.17
	for i in knee.size() - 1:
		var a: Array = knee[i]
		var b: Array = knee[i + 1]
		var tw := lerpf(1.0, 0.6, float(i) / knee.size())
		for e: float in [1.0, -1.0]:
			var z := Vector3(0, 0, w * tw * e)
			var p := [Vector3(a[1], a[0], 0) + z, Vector3(a[2], a[0], 0) + z, Vector3(b[2], b[0], 0) + z, Vector3(b[1], b[0], 0) + z]
			var c := (p[0] + p[2]) * 0.5 - z * 2.0 as Vector3
			s.tri(p[0], p[1], p[2], Vector3(0, 0, e), Shaped.DARK, 12.0, c)
			s.tri(p[0], p[2], p[3], Vector3(0, 0, e), Shaped.DARK, 12.0, c)
	var edge := PackedVector3Array()
	var side := []
	var up := []
	for i in knee.size():
		edge.append(Vector3(knee[i][2], knee[i][0], 0))
	for i in edge.size():
		var t := (edge[mini(i + 1, edge.size() - 1)] - edge[maxi(i - 1, 0)]).normalized()
		side.append(Vector3(0, 0, w * 1.15))
		up.append(t.cross(Vector3.BACK).normalized() * 0.10)
	Shaped._beam(s, edge, side, up, Shaped.DARK.lightened(0.05), 12.0)
	var all := []
	for r in (d.rails as Array).size():
		var l: Array = d.rails[r]
		var path := PackedVector3Array()
		for i in range(0, l.size(), 3):
			path.append(Vector3(l[i], l[i + 1], l[i + 2]))
		all.append(path)
		for e: float in [1.0, -1.0]:
			s.mark("rail:%d" % r)
			var q := PackedVector3Array()
			var sd := []
			var uu := []
			for i in path.size():
				q.append(path[i] * Vector3(1, 1, e))
			for i in q.size():
				var t := (q[mini(i + 1, q.size() - 1)] - q[maxi(i - 1, 0)]).normalized()
				var n := t.cross(Vector3.UP).normalized()
				var k := lerpf(0.085, 0.055, i / 12.0)
				sd.append(n * k)
				uu.append(n.cross(t) * k * 1.3)
			Shaped._beam(s, q, sd, uu, gold.darkened(0.06 * r), 12.0)
	# Стойки гальюна поперёк регелей.
	for i: int in [4, 6, 7, 8, 9, 10]:
		for e: float in [1.0, -1.0]:
			s.mark("timber")
			var q := PackedVector3Array()
			for r in all.size():
				q.append((all[r] as PackedVector3Array)[i] * Vector3(1, 1, e))
			q.append(q[-1] + Vector3(-0.10, -0.30, -0.12 * e))
			var sd := []
			var uu := []
			for k in q.size():
				sd.append(Vector3(0.065, 0, 0))
				uu.append(Vector3(0, 0, 0.055))
			Shaped._beam(s, q, sd, uu, gold.darkened(0.12), 12.0)
	# Решётка: поперечины между верхними регелями и три продольных бруса.
	var top: PackedVector3Array = all[0]
	s.mark("grating")
	var bars := 8 if s.far else 18
	for i in bars:
		var t := lerpf(4.0, 11.2, i / (bars - 1.0))
		var p := top[int(t)].lerp(top[mini(int(t) + 1, 12)], t - int(t)) - Vector3(0, 0.10, 0)
		if p.z > 0.12:
			Shaped._beam(s, PackedVector3Array([p, p * Vector3(1, 1, -1)]), [Vector3(0.03, 0, 0), Vector3(0.03, 0, 0)], [Vector3(0, 0.025, 0), Vector3(0, 0.025, 0)], Shaped.SAPWOOD, 18.0)
	for f: float in [-0.5, 0.0, 0.5]:
		var q := PackedVector3Array()
		var sd := []
		var uu := []
		for i in range(4, 12):
			q.append(top[i] * Vector3(1, 1, f) - Vector3(0, 0.07, 0))
			sd.append(Vector3(0, 0, 0.03))
			uu.append(Vector3(0, 0.025, 0))
		Shaped._beam(s, q, sd, uu, Shaped.SAPWOOD, 18.0)
