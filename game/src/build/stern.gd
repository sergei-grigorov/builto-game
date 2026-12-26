class_name Stern
## Убранство кормы: пилястры между окнами сплошного ряда, пояса под ними и над ними, доска под имя судна и раковины под
## застеклёнными галереями. Одна деталь на всю корму: сетка сливается с судном, издали остаются пояса да доска.
## data: {form, keel, sig, h - верх борта, floors: [[низ окон, верх окон, [оси пилястр], [разрывы поясов]]...], x: [[высота, вынос]...],
## w: [[высота, полуширина]...], board: [высота, полуширина]}. Всё от станции кормы, высоты над килем.


## Что положить на корму этого судна. Пусто - сплошных рядов нет.
static func plan(d: Draft) -> Dictionary:
	var s := d.s
	if s.stations.is_empty() or not Yard.transom(s):
		return {}
	var st := s.stations[0]
	var up := Shaped.KEEL.x * 0.5
	var rows := {}  # низ окон -> окна этого ряда
	for p in s.skins:
		if p.data.has("pane") and int(p.data.side) == 0 and int(p.data.get("rows", 3)) == Draft.TALL:
			(rows.get_or_add(int(p.data.row), []) as Array).append(p)
	var floors := []
	for r: int in rows:
		var list: Array = rows[r]
		var y0 := Shaped.spot(st, r, s.rows()).y - up
		var y1 := Shaped.spot(st, r + Draft.TALL, s.rows()).y - up
		var wide := Shaped.spot(st, r, s.rows()).z + 0.05
		var zs := list.map(func(p: Build.Piece) -> float: return (float(p.data.z[0]) + float(p.data.z[1])) * 0.5 * wide)
		zs.sort()
		# Двери этого этажа: там пояс и пилястры расступаются.
		var gaps := []
		for p in s.other:
			if p.data.form == "balcony" and float(p.data.y) < y0 and float(p.data.y) > y0 - 1.1:
				for g: Dictionary in p.data.get("doors", []):
					if float(p.xf.origin.x) + float(g.p[0]) < float(st.x) + 0.1:
						var z := float(p.xf.origin.z) + float(g.p[1])
						gaps.append([snappedf(z - float(g.w) * 0.5 - 0.13, 0.01), snappedf(z + float(g.w) * 0.5 + 0.13, 0.01)])
		var pil := []
		for i in zs.size() - 1:
			if float(zs[i + 1]) - float(zs[i]) < 1.05:
				pil.append(snappedf((float(zs[i]) + float(zs[i + 1])) * 0.5, 0.01))
		var end := minf(float(zs[-1]) + 0.41, Shaped.breadth(st, y1) - 0.04)
		pil.append_array([snappedf(-end, 0.01), snappedf(end, 0.01)])
		floors.append([snappedf(y0, 0.01), snappedf(y1, 0.01), pil, gaps])
	if floors.is_empty():
		return {}
	floors.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var brim := minf(float(st.top[0]), float(st.top[1]))
	var xs := []
	var ws := []
	for k in 9:
		var y := lerpf(float(floors[0][0]) - 0.5, brim, k / 8.0)
		xs.append([snappedf(y, 0.01), snappedf(Shaped.fore(st, y) - Shaped.RIB.x * 0.5 - Shaped.THICK - 0.005, 0.001)])
		ws.append([snappedf(y, 0.01), snappedf(Shaped.breadth(st, y) + 0.05, 0.001)])
	var data := {"form": "stern", "keel": s.rid, "h": snappedf(brim, 0.01), "floors": floors, "x": xs, "w": ws}
	var room := brim - float(floors[-1][1])
	if room > 0.55:
		data.board = [snappedf(float(floors[-1][1]) + 0.12 + (room - 0.12) * 0.45, 0.01), snappedf(minf(Shaped.breadth(st, brim) * 0.62, 2.4), 0.01)]
	data.sig = str(hash([floors, data.get("board", 0)]))
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(float(st.x), up, 0)), "size": Vector3(0.3, brim, Shaped.breadth(st, brim) * 2.0), "data": data, "cost": 4, "bad": ""}


static func _at(list: Array, y: float) -> float:
	for i in range(1, list.size()):
		if y <= float(list[i][0]) or i == list.size() - 1:
			return lerpf(list[i - 1][1], list[i][1], clampf((y - float(list[i - 1][0])) / maxf(float(list[i][0]) - float(list[i - 1][0]), 0.01), 0.0, 1.0))
	return float(list[0][1])


static func _face(d: Dictionary, y: float, z: float, out := 0.0) -> Vector3:
	return Vector3(_at(d.x, y) - out, y, z)


## Пояс поперёк кормы на высоте y от from до to.
static func _band(s: Shaped.Soup, d: Dictionary, mark: String, y: float, from: float, to: float, tall: float, deep: float, col: Color) -> void:
	if to - from < 0.08:
		return
	s.mark(mark)
	var lean := (_face(d, y + 0.1, 0.0) - _face(d, y - 0.1, 0.0)).normalized()
	Shaped._beam(s, PackedVector3Array([_face(d, y, from, deep * 0.5), _face(d, y, to, deep * 0.5)]), [lean * tall, lean * tall], [Vector3(-deep, 0, 0), Vector3(-deep, 0, 0)], col, 12.0)


static func soup(s: Shaped.Soup, d: Dictionary) -> void:
	for f: Array in d.floors:
		var y0 := float(f[0]) - 0.10
		var y1 := float(f[1]) + 0.10
		# Пояса с разрывом у двери.
		var gaps: Array = (f[3] as Array).duplicate()
		gaps.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		for y: float in [y0, y1]:
			var w := _at(d.w, y)
			var from := -w
			for g: Array in gaps:
				_band(s, d, "rim", y, from, float(g[0]), 0.052, 0.060, Shaped.GOLD)
				from = float(g[1])
			_band(s, d, "rim", y, from, w, 0.052, 0.060, Shaped.GOLD)
		if s.far:
			continue
		for z: float in f[2]:
			s.mark("post")
			Shaped._beam(s, PackedVector3Array([_face(d, y0 + 0.05, z, 0.035), _face(d, y1 - 0.05, z, 0.035)]), [Vector3(0, 0, 0.050), Vector3(0, 0, 0.042)], [Vector3(-0.045, 0, 0), Vector3(-0.045, 0, 0)], Shaped.CREAM, 0.0)
			s.mark("rim")
			for y: float in [y0 + 0.10, y1 - 0.11]:
				Shaped._beam(s, PackedVector3Array([_face(d, y, z - 0.075, 0.05), _face(d, y, z + 0.075, 0.05)]), [Vector3(0, 0.030, 0), Vector3(0, 0.030, 0)], [Vector3(-0.050, 0, 0), Vector3(-0.050, 0, 0)], Shaped.GOLD, 16.0)
	if d.has("board"):
		# Доска под имя: тёмная, в золотой рамке, по концам завитки.
		var y := float(d.board[0])
		var w := float(d.board[1])
		_band(s, d, "board", y, -w, w, 0.13, 0.035, Shaped.DARK)
		_band(s, d, "rim", y + 0.14, -w - 0.03, w + 0.03, 0.024, 0.050, Shaped.GOLD)
		_band(s, d, "rim", y - 0.14, -w - 0.03, w + 0.03, 0.024, 0.050, Shaped.GOLD)
		if not s.far:
			s.mark("rim")
			for e: float in [-1.0, 1.0]:
				for q: Array in [[0.10, 0.0, 0.11], [0.25, 0.05, 0.07], [0.35, 0.10, 0.045]]:
					Shaped.ball(s, _face(d, y + float(q[1]), (w + float(q[0])) * e, 0.04), Vector3(0.05, 0, 0), Vector3(0, float(q[2]), 0), Vector3(0, 0, float(q[2])), Shaped.GOLD, 16.0, 8)


## Низ раковины: от края пола галереи гладкой чашей сходит на борт, по рёбрам золотой жгут.
static func belly(s: Shaped.Soup, data: Dictionary, ins: PackedVector3Array, outs: PackedVector3Array) -> void:
	var t := Balcony._pts(data.t)
	var tall := float(data.get("tall", Balcony.ROOM))
	var n := outs.size()
	var many := 2 if s.far else 5
	var deep := 0.78
	var rows: Array[PackedVector3Array] = []
	for k in many + 1:
		var a := float(k) / many * PI * 0.5
		var l := PackedVector3Array()
		for i in n:
			var o := outs[i].lerp(ins[i] - t[i] * (deep / tall), 1.0 - cos(a))
			l.append(Vector3(o.x, -0.10 - deep * sin(a), o.z))
		rows.append(l)
	for k in many:
		s.mark("wall:%d" % (k % 3))
		var col := Shaped.BOARD * (0.92 + 0.04 * (k % 2))
		col.a = 1.0
		for i in n - 1:
			if outs[i].distance_to(ins[i]) < 0.05 and outs[i + 1].distance_to(ins[i + 1]) < 0.05:
				continue
			var a := rows[k][i]
			var b := rows[k][i + 1]
			var c := rows[k + 1][i + 1]
			var e := rows[k + 1][i]
			var out := (b - a).cross(e - a).normalized()
			if out.dot(outs[i] - ins[i]) < 0.0:
				out = -out
			s.quad(a, b, c, e, out, col, 12.0, (a + c) * 0.5)
	s.mark("cornice")
	Balcony.strip(s, rows[many / 2], Vector3.ZERO, 0.035, 0.030, Shaped.GOLD, 16.0, 0.8)
	Balcony.strip(s, rows[many], Vector3.ZERO, 0.055, 0.050, Shaped.GOLD, 16.0, 0.8)
