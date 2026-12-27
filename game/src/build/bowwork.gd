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
		var y := main + Shaped.KEEL.x * 0.5 + Shipwright.PROW + 0.10 - r * 0.75
		var from := Vector3(float(a.x) + Shaped.fore(a, y) + 0.2, y, Shaped.breadth(a, y - Shaped.KEEL.x * 0.5) + 0.10)
		var to := at + Vector3(-0.15, 0.55 - r * 0.42, 0.16)
		# Скула полная: сперва регель огибает её, потом круто уходит к фигуре и провисает.
		var bow := Vector3(L * 0.5 + Shaped.fore(st, y) - 0.1, y - 0.03 * r, from.z * 0.80)
		var mid := Vector3(lerpf(bow.x, to.x, 0.45), minf(y, to.y) - 0.10 - r * 0.15, from.z * 0.34)
		var line := []
		for i in 13:
			var p := _bez(from, bow, mid, to, i / 12.0)
			line.append_array([snappedf(p.x - at.x, 0.01), snappedf(p.y - at.y, 0.01), snappedf(p.z, 0.01)])
		rails.append(line)
	# Отхожие места команды - у борта перед стеной бака, чем больше корабль, тем больше.
	var seats := []
	var bk := Yard.beak(s)
	if bk >= 0:
		var x0 := float(s.stations[bk].x) + Yard.beak_out(s, bk, true) + 0.9
		for n in clampi(roundi((L - 24.0) / 11.0), 1, 3):
			var x := x0 + n * 0.75
			var w := Shaped.breadth(s.stations[Yard._segment(s, x)], main + 0.2)
			if s.stations.size() > Yard._segment(s, x) + 1:
				w = minf(w, Shaped.breadth(s.stations[Yard._segment(s, x) + 1], main + 0.2))
			if w > 1.3 and x < L * 0.5 - 1.0:
				seats.append([snappedf(x - at.x, 0.01), snappedf(main + Shaped.KEEL.x * 0.5 - at.y, 0.01), snappedf(w - 0.42, 0.01)])
	# Кат-балки: торчат за борт у стены бака, под ними на стопоре висит якорь.
	var cats := []
	if bk >= 0:
		var x := float(s.stations[bk].x) + 0.7
		var y := main + Shipwright.PROW + 0.22
		var w := Shaped.breadth(s.stations[bk], y)
		var ax := L * 0.30
		var st_ := s.stations[Yard._segment(s, ax)]
		var ay := minf(float(st_.top[0]), float(st_.top[1])) - 0.35
		var base := Shaped.KEEL.x * 0.5
		for p: Vector3 in [Vector3(x - 1.1, y + base, w - 1.0), Vector3(x + 0.55, y + base + 0.32, w + 1.15), Vector3(ax, ay + base, Shaped.breadth(st_, ay) + 0.22)]:
			cats.append_array([snappedf(p.x - at.x, 0.01), snappedf(p.y - at.y, 0.01), snappedf(p.z, 0.01)])
	return {"knee": knee, "rails": rails, "seats": seats, "cats": cats}


## Точка верхнего регеля, t - от борта (0) до фигуры (12).
static func _on(l: Array, t: float) -> Vector3:
	var i := clampi(int(t), 0, l.size() / 3 - 2)
	return Vector3(l[i * 3], l[i * 3 + 1], l[i * 3 + 2]).lerp(Vector3(l[i * 3 + 3], l[i * 3 + 4], l[i * 3 + 5]), t - i)


const FROM := 2.0  # решётка начинается ещё над бортом, чтобы на неё ступить с палубы
const TO := 11.2


## По решётке ходят, леера по краям держат, о сиденья спотыкаются.
static func shapes(d: Dictionary) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	var l: Array = d.rails[0]
	var up := Vector3(0, -0.05, 0)
	for k in 6:
		var a := _on(l, lerpf(FROM, TO, k / 6.0)) + up
		var b := _on(l, lerpf(FROM, TO, (k + 1) / 6.0)) + up
		var c := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for p: Vector3 in [a, b]:
			for e: float in [1.0, -1.0]:
				pts.append(p * Vector3(1, 1, e))
				pts.append(p * Vector3(1, 1, e) - Vector3(0, 0.10, 0))
		c.points = pts
		out.append(c)
		if k > 0:
			for e: float in [1.0, -1.0]:
				var w := ConvexPolygonShape3D.new()
				var q := PackedVector3Array()
				for p: Vector3 in [a, b]:
					for h: float in [0.0, 0.95]:
						q.append(p * Vector3(1, 1, e) + Vector3(0, h, 0.03 * e))
						q.append(p * Vector3(1, 1, e) + Vector3(0, h, -0.03 * e))
				w.points = q
				out.append(w)
	for s: Array in d.get("seats", []):
		for e: float in [1.0, -1.0]:
			var b := ConvexPolygonShape3D.new()
			var pts := PackedVector3Array()
			for x: float in [-0.30, 0.30]:
				for y: float in [0.0, 0.44]:
					for z: float in [-0.27, 0.27]:
						pts.append(Vector3(float(s[0]) + x, float(s[1]) + y, (float(s[2]) + z) * e))
			b.points = pts
			out.append(b)
	return out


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
	for i: int in [3, 5, 6, 7, 8, 9, 10]:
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
	# Решётка: поперечины между верхними регелями и продольные бруски, по ней ходят.
	var l: Array = d.rails[0]
	s.mark("grating")
	var bars := 12 if s.far else 34
	for i in bars:
		var p := _on(l, lerpf(FROM, TO, i / (bars - 1.0))) - Vector3(0, 0.08, 0)
		if p.z > 0.12:
			Shaped._beam(s, PackedVector3Array([p, p * Vector3(1, 1, -1)]), [Vector3(0.035, 0, 0), Vector3(0.035, 0, 0)], [Vector3(0, 0.025, 0), Vector3(0, 0.025, 0)], Shaped.SAPWOOD, 18.0)
	for f: float in [-0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75]:
		if s.far:
			break
		var q := PackedVector3Array()
		var sd := []
		var uu := []
		for i in 9:
			q.append(_on(l, lerpf(FROM, TO, i / 8.0)) * Vector3(1, 1, f) - Vector3(0, 0.055, 0))
			sd.append(Vector3(0, 0, 0.03))
			uu.append(Vector3(0, 0.025, 0))
		Shaped._beam(s, q, sd, uu, Shaped.SAPWOOD, 18.0)
	# Леер на стойках по краям.
	for e: float in [1.0, -1.0]:
		var last := Vector3.INF
		for i in 6:
			var p := _on(l, lerpf(3.6, TO, i / 5.0)) * Vector3(1, 1, e)
			s.mark("stanchion")
			Shaped._beam(s, PackedVector3Array([p, p + Vector3(0, 0.95, 0)]), [Vector3(0.022, 0, 0), Vector3(0.022, 0, 0)], [Vector3(0, 0, 0.022), Vector3(0, 0, 0.022)], Shaped.IRON, 16.0)
			if last != Vector3.INF:
				for h: float in [0.50, 0.93]:
					Shaped._cord(s, last + Vector3(0, h, 0), p + Vector3(0, h, 0), 0.02)
			last = p
	var cats: Array = d.get("cats", [])
	if cats.size() == 9:
		for e: float in [1.0, -1.0]:
			var a := Vector3(cats[0], cats[1], float(cats[2]) * e)
			var b := Vector3(cats[3], cats[4], float(cats[5]) * e)
			var ring := Vector3(cats[6], cats[7], float(cats[8]) * e)
			var x := (b - a).normalized()
			var n := x.cross(Vector3.UP).normalized()
			s.mark("cathead")
			Shaped._beam(s, PackedVector3Array([a, b]), [n * 0.13, n * 0.13], [n.cross(x) * 0.13, n.cross(x) * 0.13], Shaped.DARK, 12.0)
			Shaped._beam(s, PackedVector3Array([b - x * 0.03, b + x * 0.05]), [n * 0.15, n * 0.15], [n.cross(x) * 0.15, n.cross(x) * 0.15], gold, 12.0)
			# Подпорка снизу, стопор от конца балки и найтов у борта.
			var foot := a.lerp(b, 0.45) + Vector3(0, -0.75, -0.25 * e)
			Shaped._beam(s, PackedVector3Array([foot, a.lerp(b, 0.75) - Vector3(0, 0.12, 0)]), [n * 0.07, n * 0.07], [x * 0.09, x * 0.09], Shaped.DARK, 12.0)
			Shaped._cord(s, b - Vector3(0, 0.12, 0), ring, 0.035)
			Shaped._cord(s, a + Vector3(0, 0.10, 0), ring + Vector3(-0.25, 0.15, 0), 0.028)
	for q: Array in d.get("seats", []):
		for e: float in [1.0, -1.0]:
			s.mark("seat")
			var c := Vector3(float(q[0]), float(q[1]) + 0.21, float(q[2]) * e)
			Shaped._beam(s, PackedVector3Array([c - Vector3(0.28, 0, 0), c + Vector3(0.28, 0, 0)]), [Vector3(0, 0, 0.25), Vector3(0, 0, 0.25)], [Vector3(0, 0.21, 0), Vector3(0, 0.21, 0)], Shaped.BOARD, 12.0)
			# Доска с круглым отверстием.
			var hole := c + Vector3(0, 0.235, 0)
			for k in 10:
				var u := Vector3(cos(k * TAU / 10.0), 0, sin(k * TAU / 10.0)) * 0.11
				var v := Vector3(cos((k + 1) * TAU / 10.0), 0, sin((k + 1) * TAU / 10.0)) * 0.11
				s.tri(hole, hole + u, hole + v, Vector3.UP, Color("1c1613"), 0.0, hole - Vector3(0, 0.1, 0))
