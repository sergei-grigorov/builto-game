extends RefCounted
## Обводы всех чертежей по числам: нос выпуклый, ни одна ватерлиния и ни один шпангоут не прогнуты внутрь, пояса идут ровно.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	for name: String in Shipwright.PLANS:
		var s := _hull(name)
		var rows := s.rows()
		var w := float(s.keel.data.w)
		var h := float(s.keel.data.h)
		var L := s.len()
		# Борт у носа на разной высоте: точки между станциями берутся так же, как их берут доски.
		var worst := 0.0
		var where := ""
		for f: float in [0.12, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.95]:
			var line := PackedVector2Array()
			for i in s.stations.size() - 1:
				if float(s.stations[i + 1].x) < 0.0:
					continue
				for c in 4:
					var u := c / 4.0
					if i + 2 == s.stations.size():
						u = Yard._along_bow(s, i, u)
					line.append(Vector2(lerpf(float(s.stations[i].x), float(s.stations[i + 1].x), u), Yard._bend(s, i, u, func(st: Dictionary) -> Vector3: return Vector3(0, 0, Shaped.breadth(st, h * f))).z))
			var d := _dent(line)
			if d.x > worst:
				worst = d.x
				where = "на %.1f м от середины, высота %.1f из %.1f м" % [d.y, h * f, h]
		t.ok(worst < w * 0.012, "%s: борт к носу нигде не вогнут, прогиб %d мм %s" % [name, roundi(worst * 1000.0), where])
		# Пояс вдоль судна: без волны, то есть от мидели к штевню только поднимается.
		var dip := 0.0
		for j in range(1, rows):
			var last := -1e9
			for i in s.stations.size() - 1:
				if float(s.stations[i].x) < L * 0.05:
					continue
				for c in 4:
					var y := Yard._bend(s, i, c / 4.0, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j, rows)).y
					dip = maxf(dip, last - y)
					last = maxf(last, y)
		t.ok(dip < 0.02, "%s: пояса к носу поднимаются без волны, провал %d мм" % [name, roundi(dip * 1000.0)])


## Наибольший прогиб линии внутрь от хорды: x - метров, y - где.
func _dent(p: PackedVector2Array) -> Vector2:
	var out := Vector2.ZERO
	for i in p.size():
		for j in range(i + 2, mini(p.size(), i + 14)):
			for k in range(i + 1, j):
				var d := lerpf(p[i].y, p[j].y, (p[k].x - p[i].x) / (p[j].x - p[i].x)) - p[k].y
				if d > out.x:
					out = Vector2(d, p[k].x)
	return out


func _hull(name: String) -> Yard.Ship:
	var s := Yard.Ship.new()
	for p: Build.Piece in Shipwright.parts(name, 0):
		if p.item == "keel":
			s.keel = p
		else:
			s.ribs.append(p)
	Yard._stations(s)
	return s
