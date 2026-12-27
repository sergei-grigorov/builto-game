class_name AbodeKit
## Мелкие вещи судового быта 17-18 веков одной сеткой на ярус: посуда, сундучки, одежда, хозяйство печи, лазарет, канатный ящик,
## крюйт-камера. Едят артелями за подвесным столом; порох лежит в корме трюма, фонарь светит туда сквозь стекло; в носу трюма
## якорный канат, вода и солонина. t - ярус: l - настил, s - сетка, box - что твёрдое [середина, размер], busy - занятые места.
## Считается в рабочем потоке, поэтому берёт только готовые списки.

const DOOR := 0.68  # половина прохода в стенах трюма


static func fill(t: Dictionary, hull: Abode.Hull, list: Array, home: Dictionary) -> void:
	(t.s as Shaped.Soup).mid = true
	if float(t.l.above) > 1e8:
		return  # под открытым небом не живут
	match str(t.how):
		"mess":
			_mess(t, hull, list, home)
			if home.has("live"):
				if home.get("wall", false):
					_wall(t, hull, float(home.live), float(t.l.above) - 0.03, false)
				_hold(t, hull, home.get("ends", [-1e9, 1e9]), float(home.live))
		"guns":
			_guns(t, hull)
		"orlop":
			_orlop(t, hull)
		"hold":
			_hold(t, hull, home.get("ends", [-1e9, 1e9]))


## Занять место у борта. INF - не нашлось.
static func _spot(t: Dictionary, hull: Abode.Hull, size: Vector2, tall: float, z0: float, z1: float, sides: Array = [1.0, -1.0], lane := 0.62) -> Vector3:
	var q := Abode.by_side(hull, t.l, t.busy, size, tall, z0, z1, sides, lane)
	if q.is_empty():
		return Vector3.INF
	(t.busy as Array[Rect2]).append(Rect2(q.at - size * 0.5, size).grow(0.03))
	return Vector3(q.at.x, float(t.l.y), q.at.y)


## Лежит ли над этим местом палуба: под открытым небом ничего не подвесить.
static func _roof(t: Dictionary, x: float, z0: float, z1: float) -> bool:
	for z: float in [z0, (z0 + z1) * 0.5, z1]:
		var c := floori(z / 0.25)
		if not (t.roof as Array).any(func(w: Dictionary) -> bool: return w.has(c) and x > float(w[c][0]) and x < float(w[c][1])):
			return false
	return true


static func _solid(t: Dictionary, at: Vector3, size: Vector3) -> void:
	t.box.append([at + Vector3(0, size.y * 0.5, 0), size])


# --- жилая палуба


static func _mess(t: Dictionary, hull: Abode.Hull, list: Array, home: Dictionary) -> void:
	var s: Shaped.Soup = t.s
	var l: Dictionary = t.l
	var y := float(l.y)
	var top := float(l.above) - 0.03
	var busy: Array[Rect2] = t.busy
	var bags := home.has("bags")
	var beds := []
	var k := 0
	for p: Build.Piece in list:
		if absf(p.xf.origin.y - y - 0.8) > 1.3:
			continue
		if p.item == "table" and p.data.has("berth"):
			var o := p.xf.origin
			var over := list.any(func(b: Build.Piece) -> bool: return b.item == "hammock" and absf(b.xf.origin.x - o.x) < 0.9 and absf(b.xf.origin.z - o.z) < 2.2 and absf(b.xf.origin.y - o.y) < 2.0)
			_laid(s, p, top, k, not over)
			k += 1
		elif p.data.get("form", "") == "galley":
			_cook(t, hull, p, top)
		elif p.item in ["hammock", "bedroll"]:
			beds.append(p)
			if p.item == "hammock" and p.fix == "sling":
				_hang(s, p)
	t.beds = beds.filter(func(p: Build.Piece) -> bool: return p.fix == "sling")
	# У борта под гамаком или в ногах лежанки сундучок либо узел. На большом корабле только мешки.
	k = 0
	for p: Build.Piece in beds:
		var o := p.xf.origin
		k += 1
		var e := signf(o.x)
		for dz: float in [0.55, -0.55, 0.0] if p.item == "hammock" else [1.25, -1.25, 1.45, -1.45]:
			if not l.wide.has(floori((o.z + dz) / 0.25)):
				continue
			var w := hull.least(o.z + dz, 0.6, y, 0.4) - 0.04
			var x := minf(absf(o.x) + 0.1, w - 0.19)
			var r := Rect2(x * e - 0.19, o.z + dz - 0.30, 0.38, 0.60)
			if x - 0.19 < 0.62 or not Abode.free_(busy, r):
				continue
			busy.append(r.grow(0.04))
			var c := Vector3(x * e, y, o.z + dz)
			if bags or k % 3 == 2:
				_sack(s, c, 0.17, 0.44, Color("4c4a4b") if bags else Color("b39a6b"))
			else:
				_chest(s, c, e, [Color("8a5a34"), Color("5f7f86"), Color("a5533c")][k % 3])
			_solid(t, c, Vector3(0.38, 0.38, 0.60))
			break
	# Вешалки по бортам: доска с колышками, на ней куртки, шляпы и мешки.
	var z := Abode.middle(l)
	z.y = minf(z.y, float(home.get("live", 1e9)) + 1.0)
	var at := z.x + 2.2
	k = 0
	while at < z.y - 2.0:
		var was := k
		for e: float in [-1.0, 1.0]:
			var w := hull.least(at, 1.2, y + 1.0, 0.75)
			var r := Rect2(w * e - (0.36 if e > 0.0 else 0.0), at - 0.65, 0.36, 1.3)
			if w < 1.2 or not Abode.free_(busy, r) or absf(hull.side(at - 0.6, y + 1.6) - hull.side(at + 0.6, y + 1.6)) > 0.14:
				continue
			if beds.any(func(p: Build.Piece) -> bool: return p.item == "hammock" and absf(p.xf.origin.z - at) < 1.7 and absf(p.xf.origin.x - w * e) < 0.75):
				continue
			_pegs(s, Vector3((w - 0.03) * e, y + 1.62, at), e, k)
			busy.append(r)
			k += 1
		at += 2.6 if k > was else 0.5
	var c := _spot(t, hull, Vector2(0.5, 0.5), 0.3, z.y - 1.8, z.x + 1.0)
	if c != Vector3.INF:
		_coil(s, c, 0.22, 4)


## Гамаки всей палубы идут в одну сетку: на большом корабле их под сотню.
static func _hang(s: Shaped.Soup, p: Build.Piece) -> void:
	var one := Shaped.Soup.new()
	Berth.soup(one, p.data.get("ends", [0.0, 0.55, 1.35]))
	s.v.append_array(p.xf * one.v)
	s.n.append_array(Transform3D(p.xf.basis, Vector3.ZERO) * one.n)
	s.c.append_array(one.c)
	s.uv.append_array(one.uv)
	s.uv2.append_array(one.uv2)


## Накрытый стол: канаты от углов к бимсам держат его в качку (ropes - над столом не висит гамак), посуда стоит посередине в бортике.
static func _laid(s: Shaped.Soup, p: Build.Piece, top: float, k: int, ropes: bool) -> void:
	s.mid = false  # посуду и одежду разглядывают вблизи
	var o := p.xf.origin
	var y := o.y + p.size.y * 0.5
	for e: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0] if ropes else []:
			var a := Vector3(o.x + e * 0.35, y - 0.03, o.z + f * 0.58)
			Props.bar(s, a, Vector3(a.x + e * 0.03, top, a.z), 0.013, 0.013, Shaped.ROPE)
			_dot(s, a + Vector3(0, 0.05, 0), Vector3(0.028, 0.03, 0.028), Shaped.ROPE)
		Props.bar(s, Vector3(o.x + e * 0.11, y + 0.015, o.z - 0.52), Vector3(o.x + e * 0.11, y + 0.015, o.z + 0.52), 0.010, 0.018, Shaped.OAK, 12.0)
	_jug(s, Vector3(o.x, y, o.z - 0.40), Color("7d8f76") if k % 2 else Color("a4623f"))
	_bowls(s, Vector3(o.x + 0.01, y, o.z - 0.18), 3 + k % 2)
	_dot(s, Vector3(o.x, y + 0.045, o.z + 0.06), Vector3(0.075, 0.05, 0.11), Color("c98f4e"))
	for f: float in [0.24, 0.34, 0.44]:
		_mug(s, Vector3(o.x + (0.03 if f == 0.34 else -0.03), y, o.z + f))
	s.mid = true


static func _dot(s: Shaped.Soup, at: Vector3, r: Vector3, c: Color, kind := 0.0) -> void:
	Shaped.ball(s, at, Vector3(r.x, 0, 0), Vector3(0, r.y, 0), Vector3(0, 0, r.z), c, kind, 8)


static func _jug(s: Shaped.Soup, at: Vector3, c: Color) -> void:
	Shaped.lathe(s, at, Vector3.UP, [[0.045, 0.0], [0.075, 0.03], [0.085, 0.10], [0.060, 0.17], [0.042, 0.20], [0.050, 0.235], [0.036, 0.23]], c, 13.0, 12)
	Props.cord(s, PackedVector3Array([at + Vector3(0, 0.21, 0.045), at + Vector3(0, 0.20, 0.10), at + Vector3(0, 0.13, 0.115), at + Vector3(0, 0.08, 0.08)]), 0.010, c * 0.9)


static func _bowls(s: Shaped.Soup, at: Vector3, n: int) -> void:
	for i in n:
		Shaped.lathe(s, at + Vector3(0.004 * (i % 2), i * 0.022, 0), Vector3.UP, [[0.035, 0.0], [0.065, 0.018], [0.085, 0.055], [0.080, 0.058], [0.058, 0.026], [0.01, 0.018]], Shaped.SAPWOOD * (0.9 + 0.05 * i), 23.0, 12)


static func _mug(s: Shaped.Soup, at: Vector3) -> void:
	Shaped.lathe(s, at, Vector3.UP, [[0.032, 0.0], [0.036, 0.01], [0.034, 0.085], [0.028, 0.083], [0.027, 0.06], [0.004, 0.058]], Color("8d6a48"), 12.0, 9)
	Props.cord(s, PackedVector3Array([at + Vector3(0.034, 0.07, 0), at + Vector3(0.060, 0.062, 0), at + Vector3(0.058, 0.030, 0), at + Vector3(0.034, 0.022, 0)]), 0.006, Color("7a5a3c"))


static func _chest(s: Shaped.Soup, at: Vector3, e: float, c: Color) -> void:
	var a := at + Vector3(0, 0.155, -0.27)
	var b := at + Vector3(0, 0.155, 0.27)
	Props.bar(s, a, b, 0.165, 0.150, c, 12.0)
	Props.bar(s, a + Vector3(0, 0.175, -0.015), b + Vector3(0, 0.175, 0.015), 0.180, 0.035, c * 1.12, 12.0)
	for z: float in [-0.17, 0.17]:
		Props.bar(s, at + Vector3(-0.172, 0.165, z), at + Vector3(0.172, 0.165, z), 0.018, 0.155, Props.IRON, 16.0)
	_dot(s, at + Vector3(-0.172 * e, 0.27, 0), Vector3(0.012, 0.035, 0.028), Shaped.GOLD, 16.0)
	for f: float in [-1.0, 1.0]:
		Props.cord(s, PackedVector3Array([at + Vector3(-0.07, 0.24, 0.272 * f), at + Vector3(-0.04, 0.17, 0.296 * f), at + Vector3(0.04, 0.17, 0.296 * f), at + Vector3(0.07, 0.24, 0.272 * f)]), 0.011, Shaped.ROPE)


static func _sack(s: Shaped.Soup, at: Vector3, r: float, h: float, c: Color) -> void:
	Shaped.lathe(s, at, Vector3.UP, [[r * 0.7, 0.0], [r * 0.98, h * 0.08], [r, h * 0.42], [r * 0.82, h * 0.70], [r * 0.34, h * 0.86], [r * 0.28, h * 0.90], [r * 0.48, h]], c, 22.0, 11)
	Props.hoop(s, at + Vector3(0, h * 0.88, 0), Vector3.UP, r * 0.30, 0.014, Shaped.ROPE, 0.0, 10)


## Доска с колышками вдоль борта, at - у самого борта, e - борт.
static func _pegs(s: Shaped.Soup, at: Vector3, e: float, k: int) -> void:
	s.mid = false  # посуду и одежду разглядывают вблизи
	Props.bar(s, at - Vector3(0, 0, 0.55), at + Vector3(0, 0, 0.55), 0.022, 0.055, Shaped.HONEY, 12.0)
	for i in 4:
		var p := at + Vector3(0, 0, -0.42 + i * 0.28)
		var tip := p + Vector3(-0.10 * e, 0.03, 0)
		Props.bar(s, p, tip, 0.012, 0.012, Shaped.OAK, 12.0)
		match (i + k * 3) % 5:
			0, 3:
				_coat(s, tip, e, [Color("4a6076"), Color("8c4a3a"), Color("6d6a4c")][(i + k) % 3])
			1:
				Shaped.lathe(s, tip + Vector3(0.02 * e, -0.02, 0), Vector3(-e, 0.35, 0), [[0.02, 0.0], [0.150, 0.0], [0.158, 0.012], [0.080, 0.026], [0.078, 0.085], [0.05, 0.105], [0.01, 0.108]], Color("3f3a3a") if k % 2 else Color("c9a261"), 22.0, 12)
			2:
				Props.bar(s, tip, tip - Vector3(0, 0.16, 0), 0.006, 0.006, Shaped.ROPE)
				_sack(s, tip - Vector3(0, 0.50, 0), 0.085, 0.36, Color("b9a57c"))
	s.mid = true


static func _coat(s: Shaped.Soup, at: Vector3, e: float, c: Color) -> void:
	var path := PackedVector3Array()
	var a := []
	var b := []
	for q: Array in [[0.02, 0.03, 0.025], [-0.05, 0.085, 0.045], [-0.12, 0.125, 0.055], [-0.35, 0.115, 0.05], [-0.55, 0.13, 0.055], [-0.64, 0.12, 0.045]]:
		path.append(at + Vector3(0.03 * e, q[0], 0))
		a.append(Vector3(0, 0, q[1]))
		b.append(Vector3(q[2], 0, 0))
	Shaped.tube(s, path, a, b, c, 22.0, 10, 0.8, 0.3)
	for f: float in [-1.0, 1.0]:
		Props.cord(s, PackedVector3Array([at + Vector3(0.03 * e, -0.09, 0.10 * f), at + Vector3(0.02 * e, -0.25, 0.145 * f), at + Vector3(0.01 * e, -0.44, 0.140 * f)]), 0.036, c * 0.9, 22.0)
	for i in 3:
		_dot(s, at + Vector3(-0.022 * e, -0.17 - i * 0.12, 0), Vector3(0.008, 0.012, 0.012), Shaped.GOLD, 16.0)


## Очаг: труба до палубы, железный лист над ней, дрова в ящике, вёдра, над плитой посуда на штанге.
static func _cook(t: Dictionary, hull: Abode.Hull, p: Build.Piece, top: float) -> void:
	var s: Shaped.Soup = t.s
	var y := float(t.l.y)
	var o := p.xf.origin
	var pipe := p.xf * Vector3(-0.36, Galley.SIZE.y * 0.5 + 0.70, -0.20)
	if top > pipe.y + 0.05:
		Shaped.lathe(s, pipe, Vector3.UP, [[0.074, 0.0], [0.074, top - pipe.y]], Galley.KINDS[p.data.kind].top, 16.0 if p.data.kind == "galley_iron" else 13.0, 12)
		Props.plate(s, Vector3(pipe.x, top - 0.012, pipe.z), Vector3(0.20, 0.014, 0.20), Props.IRON, 16.0)
		Props.hoop(s, Vector3(pipe.x, top - 0.05, pipe.z), Vector3.UP, 0.085, 0.018, Props.IRON, 16.0, 12)
	# Штанга с половником, сковородой и связками лука.
	var a := p.xf * Vector3(-0.12, 0, 0.16)
	var b := p.xf * Vector3(0.50, 0, 0.16)
	a.y = minf(top - 0.10, y + 2.0)
	b.y = a.y
	Props.bar(s, a, b, 0.012, 0.012, Props.IRON, 16.0)
	for q: Vector3 in [a, b]:
		Props.bar(s, q, Vector3(q.x, top, q.z), 0.010, 0.010, Props.IRON, 16.0)
	var ladle := a.lerp(b, 0.12)
	Props.bar(s, ladle, ladle - Vector3(0, 0.26, 0), 0.007, 0.007, Props.IRON, 16.0)
	_dot(s, ladle - Vector3(0, 0.29, 0), Vector3(0.045, 0.03, 0.045), Props.IRON, 16.0)
	var pan := a.lerp(b, 0.62)
	Props.bar(s, pan, pan - Vector3(0, 0.18, 0), 0.010, 0.010, Props.IRON, 16.0)
	Shaped.lathe(s, pan - Vector3(0, 0.30, 0), p.xf.basis.z, [[0.02, -0.015], [0.115, -0.015], [0.13, 0.02], [0.118, 0.02], [0.105, 0.0], [0.02, -0.002]], Color("35363c"), 16.0, 14)
	for f: float in [0.37, 0.87]:
		var q := a.lerp(b, f)
		Props.bar(s, q, q - Vector3(0, 0.30, 0), 0.006, 0.006, Shaped.ROPE)
		for j in 5:
			_dot(s, q - Vector3(0.022 * (j % 2 * 2 - 1), 0.05 + j * 0.055, 0.012 * (j % 3 - 1)), Vector3.ONE * (0.034 - j * 0.002), Color("c98a3e") if f < 0.5 else Color("e6dcc4"))
	# Ящик с дровами и вёдра рядом, у того же борта.
	for i in 3:
		var size := Vector2(0.44, 0.66) if i == 0 else Vector2(0.34, 0.34)
		var at := Vector3.INF
		for dir: float in [1.0, -1.0]:
			if at == Vector3.INF:
				at = _spot(t, hull, size, 0.45, o.z + (0.55 + size.y * 0.5) * dir, o.z + 2.4 * dir, [signf(o.x)])
		if at == Vector3.INF:
			continue
		if i > 0:
			_bucket(s, at)
			continue
		_box(s, at, Vector3(0.44, 0.30, 0.66))
		for j in 7:
			var q := at + Vector3((j % 3 - 1) * 0.125 + (0.06 if j > 2 and j < 5 else 0.0), 0.20 + (j / 3) * 0.095, 0)
			Props.bar(s, q - Vector3(0, 0, 0.27), q + Vector3(0, 0, 0.27 - 0.03 * (j % 2)), 0.052, 0.050, Shaped.BARK if j % 2 else Shaped.SAPWOOD * 0.9, 12.0)
		_solid(t, at, Vector3(0.44, 0.44, 0.66))


## Открытый ящик из досок.
static func _box(s: Shaped.Soup, at: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	for e: float in [-1.0, 1.0]:
		Props.bar(s, at + Vector3(e * (h.x - 0.015), h.y, -h.z), at + Vector3(e * (h.x - 0.015), h.y, h.z), 0.015, h.y, Shaped.BOARD, 12.0)
		Props.bar(s, at + Vector3(-h.x + 0.03, h.y, e * (h.z - 0.015)), at + Vector3(h.x - 0.03, h.y, e * (h.z - 0.015)), 0.015, h.y, Shaped.BOARD * 0.94, 12.0)
	Props.bar(s, at + Vector3(0, 0.02, -h.z + 0.03), at + Vector3(0, 0.02, h.z - 0.03), h.x - 0.03, 0.015, Shaped.DARK, 12.0)


static func _bucket(s: Shaped.Soup, at: Vector3) -> void:
	Shaped.lathe(s, at, Vector3.UP, [[0.105, 0.0], [0.110, 0.01], [0.140, 0.26], [0.128, 0.26], [0.118, 0.17], [0.01, 0.165]], Shaped.HONEY, 12.0, 14)
	for h: float in [0.06, 0.20]:
		Props.hoop(s, at + Vector3(0, h, 0), Vector3.UP, 0.113 + h * 0.115, 0.007, Props.IRON, 16.0, 14)
	Props.cord(s, PackedVector3Array([at + Vector3(0, 0.25, -0.135), at + Vector3(0.05, 0.30, -0.10), at + Vector3(0.09, 0.31, 0), at + Vector3(0.05, 0.30, 0.10), at + Vector3(0, 0.25, 0.135)]), 0.010, Shaped.ROPE)


static func _coil(s: Shaped.Soup, at: Vector3, r: float, n: int, th := 0.032) -> void:
	for i in n:
		Props.hoop(s, at + Vector3(0.008 * (i % 2), th + i * th * 1.75, 0), Vector3.UP, r - 0.012 * (i % 2), th, Shaped.ROPE * (0.94 + 0.04 * (i % 3)), 0.0, 18)
	Props.hoop(s, at + Vector3(0, th, 0), Vector3.UP, r - th * 2.0, th, Shaped.ROPE * 0.9, 0.0, 14)


# --- пушечная палуба без постелей и кубрик


## Под бимсами банники и прибойники, вёдра у борта.
static func _guns(t: Dictionary, hull: Abode.Hull) -> void:
	var s: Shaped.Soup = t.s
	var roof := float(t.l.above) - 0.03
	var top := roof - 0.19
	var z := Abode.middle(t.l)
	var at := z.x + 3.0
	var k := 0
	while at + 1.2 < z.y - 2.0:
		var wall: bool = (t.l.walls as Array).any(func(w: float) -> bool: return absf(w - at) < 1.4)
		for e: float in [-1.0, 1.0]:
			var x := minf(hull.least(at, 2.4, top - 0.1, 0.1) - 0.45, 2.0) * e
			if wall or absf(x) < 1.2 or not _roof(t, x, at - 1.2, at + 1.2):
				continue
			for q: Array in [[-0.09, 0.055, Shaped.OAK, 12.0], [0.09, 0.075, Color("d8cfba"), 22.0]]:
				var a := Vector3(x + float(q[0]), top, at - 1.05)
				Props.bar(s, a, a + Vector3(0, 0, 2.1), 0.018, 0.018, Shaped.SAPWOOD, 12.0)
				Props.bar(s, a - Vector3(0, 0, 0.10), a + Vector3(0, 0, 0.12), q[1], q[1], q[2], q[3])
			for f: float in [-0.7, 0.7]:
				Props.cord(s, PackedVector3Array([Vector3(x - 0.17, roof, at + f), Vector3(x - 0.15, top - 0.05, at + f), Vector3(x + 0.15, top - 0.05, at + f), Vector3(x + 0.17, roof, at + f)]), 0.012, Shaped.ROPE)
		if k % 2 == 0:
			var b := _spot(t, hull, Vector2(0.34, 0.34), 0.35, at + 1.2, at + 3.4, [1.0, -1.0] if k % 4 == 0 else [-1.0, 1.0])
			if b != Vector3.INF:
				_bucket(s, b)
		k += 1
		at += 4.2


## Кубрик ниже ватерлинии: в корме каютки помощников из рам с парусиной, в носу лазарет с койками и столом лекаря.
static func _orlop(t: Dictionary, hull: Abode.Hull) -> void:
	var s: Shaped.Soup = t.s
	var y := float(t.l.y)
	var top := float(t.l.above) - 0.03
	var z := Abode.middle(t.l)
	var linen := Color("d8ccae")
	for i in 6:
		var e := -1.0 if i % 2 else 1.0
		var at := _spot(t, hull, Vector2(1.15, 2.2), 1.8, z.y - 1.4, lerpf(z.x, z.y, 0.55), [e], 0.75)
		if at == Vector3.INF:
			continue
		var x := at.x - 0.555 * e
		var w := at.x + 0.54 * e
		for f: float in [-1.08, -0.35, 1.08]:
			Props.bar(s, Vector3(x, y, at.z + f), Vector3(x, top, at.z + f), 0.035, 0.035, Shaped.HONEY, 12.0)
		for f: float in [-1.08, 1.08]:
			Props.bar(s, Vector3(x, y + 0.95, at.z + f), Vector3(w, y + 0.95, at.z + f), 0.012, 0.92, linen, 22.0)
			_solid(t, Vector3((x + w) * 0.5, y, at.z + f), Vector3(absf(w - x), 1.9, 0.06))
		Props.bar(s, Vector3(x, y + 0.95, at.z - 0.33), Vector3(x, y + 0.95, at.z + 1.06), 0.012, 0.92, linen, 22.0)
		_solid(t, Vector3(x, y, at.z + 0.36), Vector3(0.06, 1.9, 1.42))
		_cot(s, at + Vector3(0.22 * e, 0, 0.1), 0.0)
	for i in 4:
		var at := _spot(t, hull, Vector2(0.75, 2.0), 1.0, z.x + 1.4, lerpf(z.x, z.y, 0.45), [-1.0 if i % 2 else 1.0], 0.7)
		if at != Vector3.INF:
			_cot(s, at, top)
			_solid(t, at, Vector3(0.66, 0.7, 1.9))
	var c := _spot(t, hull, Vector2(0.6, 1.1), 0.9, z.x + 1.4, lerpf(z.x, z.y, 0.5), [1.0, -1.0], 0.7)
	if c == Vector3.INF:
		return
	Props.plate(s, c + Vector3(0, 0.74, 0), Vector3(0.30, 0.025, 0.55), Shaped.OAK, 12.0)
	for e: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0]:
			Props.bar(s, c + Vector3(0.24 * e, 0, 0.47 * f), c + Vector3(0.24 * e, 0.72, 0.47 * f), 0.03, 0.03, Shaped.OAK, 12.0)
	for i in 5:
		Shaped.lathe(s, c + Vector3(0.10 * (i % 2) - 0.05, 0.765, -0.40 + i * 0.12), Vector3.UP, [[0.030, 0.0], [0.034, 0.01], [0.034, 0.07], [0.014, 0.10], [0.017, 0.125]], [Color("6f8f6a"), Color("a4623f"), Color("5f7f86")][i % 3], 13.0, 9)
	_bowls(s, c + Vector3(0, 0.765, 0.32), 2)
	_solid(t, c, Vector3(0.6, 0.76, 1.1))


## Койка-ящик: top - бимс, к которому подвешена, 0 - стоит на ножках.
static func _cot(s: Shaped.Soup, at: Vector3, top: float) -> void:
	var o := at + Vector3(0, 0.45, 0)
	for e: float in [-1.0, 1.0]:
		Props.bar(s, o + Vector3(0.30 * e, 0, -0.90), o + Vector3(0.30 * e, 0, 0.90), 0.018, 0.12, Shaped.SAPWOOD, 12.0)
		Props.bar(s, o + Vector3(-0.30, 0, 0.90 * e), o + Vector3(0.30, 0, 0.90 * e), 0.018, 0.12, Shaped.SAPWOOD, 12.0)
		for f: float in [-1.0, 1.0]:
			if top > 0.0:
				Props.bar(s, o + Vector3(0.28 * e, 0.10, 0.88 * f), Vector3(at.x + 0.12 * e, top, at.z + 0.70 * f), 0.011, 0.011, Shaped.ROPE)
			else:
				Props.bar(s, at + Vector3(0.28 * e, 0, 0.86 * f), o + Vector3(0.28 * e, 0, 0.86 * f), 0.028, 0.028, Shaped.OAK, 12.0)
	Props.plate(s, o + Vector3(0, 0.01, 0), Vector3(0.28, 0.07, 0.87), Color("d9c9a3"), 22.0)
	Props.plate(s, o + Vector3(0, 0.09, 0.22), Vector3(0.275, 0.03, 0.62), Color("7c8a90"), 22.0)
	_dot(s, o + Vector3(0, 0.12, -0.68), Vector3(0.20, 0.055, 0.12), Color("efe6cf"), 22.0)


# --- трюм


## Своё хозяйство трюма: запасные стеньги под бимсами, канатный ящик с провизией, крюйт-камера. Товара здесь нет.
static func _hold(t: Dictionary, hull: Abode.Hull, ends: Array, from := -1e9) -> void:
	var s: Shaped.Soup = t.s
	var top := float(t.l.above) - 0.03
	var z := Abode.middle(t.l)
	z.x = maxf(z.x, from)
	var long := minf((z.y - z.x) * 0.42, 7.5)
	var mid := (z.x + z.y) * 0.5
	for e: float in [-1.0, 1.0]:
		var x := minf(hull.least(mid, long, top - 0.35, 0.3) - 0.25, 1.9) * e
		if absf(x) < 1.15 or not _roof(t, x, mid - long * 0.5, mid + long * 0.5):
			continue
		for i in 2:
			var a := Vector3(x - 0.20 * i * e, top - 0.24, mid - long * 0.5 + 0.2 * i)
			var u := []
			var v := []
			for r: float in [0.055, 0.085, 0.085, 0.055]:
				u.append(Vector3(r, 0, 0))
				v.append(Vector3(0, r, 0))
			Shaped.tube(s, PackedVector3Array([a, a + Vector3(0, 0, long * 0.3), a + Vector3(0, 0, long * 0.7), a + Vector3(0, 0, long)]), u, v, Shaped.SAPWOOD * (0.95 if i else 1.02), 12.0, 8, 1.0, 0.4)
		for f: float in [-0.32, 0.0, 0.32]:
			var q := Vector3(x - 0.10 * e, top, mid + f * long)
			Props.cord(s, PackedVector3Array([q + Vector3(-0.23, 0, 0), q + Vector3(-0.21, -0.30, 0), q + Vector3(0, -0.345, 0), q + Vector3(0.21, -0.30, 0), q + Vector3(0.23, 0, 0)]), 0.016, Shaped.ROPE)
	if float(ends[0]) > -1e8:
		_wall(t, hull, float(ends[0]), top, false)
		_pantry(t, hull, z.x, float(ends[0]), top)
	if float(ends[1]) < 1e8:
		_wall(t, hull, float(ends[1]), top, true)
		_powder(t, hull, float(ends[1]), z.y, top)


## Стена поперёк трюма с проходом посередине: у крюйт-камеры глухая, у кладовой - решётка из брусков.
static func _wall(t: Dictionary, hull: Abode.Hull, z: float, top: float, tight: bool) -> void:
	var s: Shaped.Soup = t.s
	var y := float(t.l.y)
	var step := 0.235 if tight else 0.20
	for e: float in [-1.0, 1.0]:
		var x := DOOR
		while hull.side(z, top) > x + step:
			var lo := y
			while lo < top - 0.3 and hull.side(z, lo + 0.02) < x + step:
				lo += 0.06
			if lo >= top - 0.3:
				break
			var c := x + step * 0.5
			Props.bar(s, Vector3(c * e, lo, z), Vector3(c * e, top, z), step * 0.5 - 0.004 if tight else 0.035, 0.022, (Color("a5533c") if tight else Shaped.HONEY) * (0.94 + 0.03 * (roundi(x * 9.0) % 3)), 12.0)
			x += step
		if x < DOOR + step:
			continue
		for h: float in [0.35, 1.25, top - y - 0.12]:
			var w := minf(x, hull.side(z, y + h) - 0.02)
			Props.bar(s, Vector3(DOOR * e, y + h, z - 0.045), Vector3(w * e, y + h, z - 0.045), 0.022, 0.05, Shaped.OAK, 12.0)
		Props.bar(s, Vector3((DOOR - 0.03) * e, y, z), Vector3((DOOR - 0.03) * e, top, z), 0.05, 0.05, Shaped.OAK, 12.0)
		_solid(t, Vector3((DOOR + x) * 0.5 * e, y, z), Vector3(x - DOOR + 0.1, top - y, 0.12))
	Props.bar(s, Vector3(-DOOR, top - 0.09, z), Vector3(DOOR, top - 0.09, z), 0.05, 0.07, Shaped.OAK, 12.0)
	(t.busy as Array[Rect2]).append(Rect2(-20, z - 0.1, 40, 0.2))


## Место в кладовой: у пола, а где днище сходится клином - на полке у борта, см. _shelf.
static func _store(t: Dictionary, hull: Abode.Hull, h: float, size: Vector2, tall: float, z0: float, z1: float, e: float) -> Vector3:
	var n := int(absf(z1 - z0) / 0.1)
	for i in n + 1:
		var z := lerpf(z0, z1, float(i) / maxi(n, 1))
		var x := hull.least(z, size.y, float(t.l.y) + h, tall) - 0.04 - size.x * 0.5
		var r := Rect2(x * e - size.x * 0.5, z - size.y * 0.5, size.x, size.y)
		if x - size.x * 0.5 >= 0.36 and Abode.free_(t.busy, r):
			(t.busy as Array[Rect2]).append(r.grow(0.015))
			return Vector3(x * e, float(t.l.y) + h, z)
	return Vector3.INF


## Полка по обоим бортам на такой высоте, где на неё уже встаёт бочонок. Возвращает высоту над полом, 0 - хватает пола.
static func _shelf(t: Dictionary, hull: Abode.Hull, z0: float, z1: float, deep: float) -> float:
	var s: Shaped.Soup = t.s
	var y := float(t.l.y)
	var mid := (z0 + z1) * 0.5
	var h := 0.0
	while h < 1.1 and hull.least(mid, absf(z1 - z0) * 0.5, y + h, 0.5) < 0.42 + deep:
		h += 0.1
	if h < 0.05:
		return 0.0
	var a := minf(z0, z1) + 0.12
	var b := maxf(z0, z1) - 0.12
	var n := maxi(2, ceili((b - a) / 0.4))
	for e: float in [-1.0, 1.0]:
		for i in n:
			var c := lerpf(a, b, (i + 0.5) / n)
			var w := hull.least(c, (b - a) / n, y + h - 0.05, 0.05) + 0.02
			if w < 0.5:
				continue
			# Доски полки поперёк, под передним краем стойки.
			Props.bar(s, Vector3(0.40 * e, y + h - 0.02, c), Vector3(w * e, y + h - 0.02, c), (b - a) / n * 0.5 - 0.004, 0.02, Shaped.BOARD * (0.94 + 0.05 * (i % 2)), 12.0)
			if i % 2 == 0 and hull.side(c, y + 0.05) > 0.46:
				Props.bar(s, Vector3(0.43 * e, y, c), Vector3(0.43 * e, y + h - 0.04, c), 0.03, 0.03, Shaped.OAK, 12.0)
		_solid(t, Vector3(0.62 * e, y, mid), Vector3(0.42, h, b - a))
	return h


## Нос трюма: бухты якорного каната, бочки с водой и солониной лёжа, мешки, окорока под бимсами.
static func _pantry(t: Dictionary, hull: Abode.Hull, z0: float, z1: float, top: float) -> void:
	var s: Shaped.Soup = t.s
	var h := _shelf(t, hull, z0 + 0.7, z1, 0.5)
	for i in 8:
		var size: Vector2 = Vector2(0.78, 0.78) if i < 2 else Vector2(0.62, 0.90) if i < 4 else Vector2(0.44, 0.44)
		var at := _store(t, hull, h, size, 0.6, z1 - 0.15 - size.y * 0.5, z0 + 0.7, -1.0 if i % 2 else 1.0)
		if at == Vector3.INF:
			continue
		if i < 2:
			_coil(s, at, 0.33, 6, 0.05)
		elif i < 4:
			_keg(s, at + Vector3(0, 0.36, -0.42), 0.30, 0.84, Shaped.HONEY, Props.IRON, Vector3.BACK)
			for f: float in [-0.22, 0.22]:
				Props.bar(s, at + Vector3(-0.27, 0.05, f), at + Vector3(0.27, 0.05, f), 0.05, 0.05, Shaped.DARK, 12.0)
		else:
			_sack(s, at, 0.21, 0.56, Color("c9b183") if i % 2 else Color("b79a68"))
		_solid(t, at, Vector3(size.x, 0.6, size.y))
	var z := (z0 + z1) * 0.5 + 0.5
	var w := minf(hull.least(z, 0.4, top - 0.5, 0.4) - 0.1, 1.5)
	if w < 0.7:
		return
	for e: float in [-1.0, 1.0]:
		Props.bar(s, Vector3(0.40 * e, top - 0.12, z), Vector3(w * e, top - 0.12, z), 0.018, 0.018, Shaped.OAK, 12.0)
		for x: float in [0.44, w - 0.05]:
			Props.bar(s, Vector3(x * e, top - 0.12, z), Vector3(x * e, top, z), 0.010, 0.010, Shaped.ROPE)
		for i in int((w - 0.50) / 0.21):
			var q := Vector3((0.55 + i * 0.21) * e, top - 0.13, z)
			Props.bar(s, q, q - Vector3(0, 0.12, 0), 0.006, 0.006, Shaped.ROPE)
			Shaped.lathe(s, q - Vector3(0, 0.11, 0), Vector3.DOWN, [[0.012, 0.0], [0.020, 0.04], [0.045, 0.10], [0.075, 0.18], [0.070, 0.25], [0.03, 0.285]], Color("a4513a") if i % 2 else Color("b8653f"), 0.0, 10)


## Крюйт-камера: бочонки пороха с медными обручами на подкладках, картузы. Фонарь висит снаружи и светит внутрь сквозь стекло.
static func _powder(t: Dictionary, hull: Abode.Hull, z0: float, z1: float, top: float) -> void:
	var s: Shaped.Soup = t.s
	var h := _shelf(t, hull, z0, z1 - 0.3, 0.4)
	for i in 10:
		var at := _store(t, hull, h, Vector2(0.42, 0.42), 0.62, z0 + 0.36, z1 - 0.5, -1.0 if i % 2 else 1.0)
		if at == Vector3.INF:
			continue
		Props.bar(s, at + Vector3(0, 0.03, -0.2), at + Vector3(0, 0.03, 0.2), 0.19, 0.03, Shaped.DARK, 12.0)
		_keg(s, at + Vector3(0, 0.06, 0), 0.175, 0.44, Color("7d5233"), Color("c57b45"))
		_solid(t, at, Vector3(0.42, 0.5, 0.42))
		for e: float in [-0.07, 0.07] if i < 4 else []:
			_dot(s, at + Vector3(e, 0.545, 0), Vector3(0.055, 0.05, 0.10), Color("e2d6b8"), 22.0)
	var x := DOOR + 0.24
	if hull.side(z0, float(t.l.y) + 1.3) < x + 0.25:
		return
	var c := Vector3(x, minf(float(t.l.y) + 1.55, top - 0.4), z0)
	Props.plate(s, c + Vector3(0, 0, -0.035), Vector3(0.12, 0.13, 0.012), Color("f3d79a"))
	for f: float in [-1.0, 1.0]:
		Props.bar(s, c + Vector3(0.13 * f, -0.15, -0.05), c + Vector3(0.13 * f, 0.15, -0.05), 0.02, 0.02, Shaped.OAK, 12.0)
		Props.bar(s, c + Vector3(-0.15, 0.14 * f, -0.05), c + Vector3(0.15, 0.14 * f, -0.05), 0.02, 0.02, Shaped.OAK, 12.0)
	var k := c + Vector3(0, -0.10, -0.19)
	Shaped.lathe(s, k, Vector3.UP, [[0.055, 0.0], [0.055, 0.02], [0.045, 0.025]], Props.IRON, 16.0, 8)
	Shaped.lathe(s, k + Vector3(0, 0.02, 0), Vector3.UP, [[0.045, 0.0], [0.045, 0.12]], Color("ffcf73"), 0.0, 8)
	Shaped.lathe(s, k + Vector3(0, 0.14, 0), Vector3.UP, [[0.058, 0.0], [0.055, 0.02], [0.02, 0.06], [0.01, 0.065]], Props.IRON, 16.0, 8)
	Props.bar(s, k + Vector3(0, 0.20, 0), c + Vector3(0, 0.10, -0.02), 0.010, 0.010, Props.IRON, 16.0)


static func _keg(s: Shaped.Soup, at: Vector3, r: float, h: float, c: Color, hoop: Color, up := Vector3.UP) -> void:
	Shaped.lathe(s, at, up, [[0.01, h * 0.03], [r * 0.74, h * 0.03], [r * 0.80, 0.0], [r * 0.86, h * 0.02], [r * 0.96, h * 0.25], [r, h * 0.5], [r * 0.96, h * 0.75], [r * 0.86, h * 0.98], [r * 0.80, h], [r * 0.74, h * 0.96], [0.01, h * 0.955]], c, 12.0, 14)
	for q: Array in [[0.07, 0.885], [0.28, 0.975], [0.72, 0.975], [0.93, 0.885]]:
		Props.hoop(s, at + up * h * float(q[0]), up, r * float(q[1]) + 0.004, 0.010, hoop, 16.0, 14)
