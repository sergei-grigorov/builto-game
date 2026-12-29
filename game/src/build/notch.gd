class_name Notch
## Рубленое дерево: зарубка клином с той стороны, откуда бьют, пропил ножовкой, острые концы после топора.
## Режется сама сетка детали: кора, краска, толщина и рисунок остаются прежними, меняется только место среза.

const WOOD := Color(1.0, 0.82, 0.46)
const SIDES := 6  # на сколько плоскостей через ось делим широкую грань бруса в зарубке

static var _arr: Dictionary = {}  # сетка -> её списки: видеопамять читаем один раз


## Списки сетки для резки: [точки, нормали, цвета, вид, контур, номера].
static func lists(m: Mesh) -> Array:
	if not _arr.has(m):
		Laps.asked(&"списки для резки")
		var a := m.surface_get_arrays(0)
		var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(n))
		var uv2 := PackedVector2Array()
		if a[Mesh.ARRAY_TEX_UV2] != null:
			uv2 = a[Mesh.ARRAY_TEX_UV2]
		else:
			uv2.resize(n)
		if _arr.size() > 80:
			_arr.clear()
		_arr[m] = [a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_TEX_UV], uv2, idx]
	return _arr[m]


static var _done: Dictionary = {}  # что уже вырезано: метка -> сетка


## Одеть лежащую вещь в рубленую сетку. Режет поток, а пока видна прежняя или целая. Сетка в долях размера: узел растягивают на size.
static func dress(n: MeshInstance3D, item: String, size: Vector3, cuts: Array, tips: Array) -> void:
	var key := hash([item, size, cuts, tips])
	var first := not n.has_meta("cut")
	n.set_meta("cut", key)
	n.scale = size
	if _done.has(key):
		n.mesh = _done[key]
		return
	var whole := G.mesh(str(Items.get_def(item).part.mesh))
	if first:
		n.mesh = whole
	var src := [[lists(whole), Transform3D.IDENTITY, Color.WHITE]]
	var c := cuts.duplicate(true)
	var t := tips.duplicate()
	var who: WeakRef = weakref(n)  # пока режут, бревно могли расколоть или поднять
	G.rush(func() -> void:
		var m := carve(src, size, 0.0, size.x, c, t)
		(func() -> void:
			if _done.size() > 200:
				_done.clear()
			_done[key] = m
			var o := who.get_ref() as MeshInstance3D
			if o and o.get_meta("cut", 0) == key:
				o.mesh = m).call_deferred())


## Вырезать из целого. src - [[списки сетки, где она в целом, краска]], full - размеры целого, x0 и long - середина и длина того куска,
## что от него остался, метры. cuts - зарубки от середины куска [x, сколько срублено 0..1, y и z стороны удара, 1 - пила];
## tips - острота левого и правого конца 0..1. Точки - в долях целого.
static func carve(src: Array, full: Vector3, x0: float, long: float, cuts: Array, tips: Array) -> ArrayMesh:
	var rad := maxf(full.y, full.z) * 0.5
	var lo := x0 - long * 0.5
	var hi := x0 + long * 0.5
	var taper := minf(rad * 1.5, long * 0.4)
	var zones: Array = []  # [от, до, где резать]
	for c: Array in cuts:
		var w := _width(rad, c)
		var x := float(c[0]) + x0
		zones.append([x - w * 2.0, x + w * 2.0, [x - w * 2.0, x - w, x - w * 0.55, x - w * 0.12, x + w * 0.12, x + w * 0.55, x + w, x + w * 2.0]] if c[4] < 0.5 else [x - w, x + w, [x - w, x - w * 0.98, x + w * 0.98, x + w]])
	if float(tips[0]) > 0.0:
		zones.append([lo, lo + taper, [lo + taper * 0.02, lo + taper * 0.35, lo + taper * 0.7, lo + taper]])
	if float(tips[1]) > 0.0:
		zones.append([hi - taper, hi, [hi - taper, hi - taper * 0.7, hi - taper * 0.35, hi - taper * 0.02]])
	var open := [lo > -full.x * 0.5 + 0.02, hi < full.x * 0.5 - 0.02]  # с какой стороны кусок отрублен от целого
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var bare: Array = []  # грани среза: по три точки в метрах
	for q: Array in src:
		var a: Array = q[0]
		var t: Transform3D = q[1]
		var tone: Color = q[2]
		var base := v.size()
		var av: PackedVector3Array = a[0] if t == Transform3D.IDENTITY else t * (a[0] as PackedVector3Array)
		var an: PackedVector3Array = a[1]
		if t != Transform3D.IDENTITY:
			an = Transform3D(t.basis, Vector3.ZERO) * an  # растяжение целого добавит узел
		var ac: PackedColorArray = a[2]
		if tone != Color.WHITE:
			ac = ac.duplicate()
			for i in ac.size():
				ac[i] = Color(ac[i].r * tone.r, ac[i].g * tone.g, ac[i].b * tone.b, ac[i].a)
		var au: PackedVector2Array = a[3]
		var a2: PackedVector2Array = a[4]
		var ai: PackedInt32Array = a[5]
		v.append_array(av)
		n.append_array(an)
		col.append_array(ac)
		uv.append_array(au)
		uv2.append_array(a2)
		for i in range(0, ai.size(), 3):
			var i0 := ai[i]
			var i1 := ai[i + 1]
			var i2 := ai[i + 2]
			var xa := av[i0].x * full.x
			var xb := av[i1].x * full.x
			var xc := av[i2].x * full.x
			var least := minf(xa, minf(xb, xc))
			var most := maxf(xa, maxf(xb, xc))
			if most < lo - 0.001 and open[0] or least > hi + 0.001 and open[1]:
				continue
			var knives := PackedFloat32Array()
			if open[0] and least < lo:
				knives.append(lo)
			if open[1] and most > hi:
				knives.append(hi)
			var hit := false
			for z: Array in zones:
				if most > float(z[0]) + 0.0005 and least < float(z[1]) - 0.0005:
					hit = true
					for x: float in z[2]:
						if x > least + 0.0005 and x < most - 0.0005:
							knives.append(x)
			if not hit and knives.is_empty():
				idx.append_array([base + i0, base + i1, base + i2])
				continue
			# Точка: [место, нормаль, цвет, контур].
			var polys: Array = [[[av[i0], an[i0], ac[i0], a2[i0]], [av[i1], an[i1], ac[i1], a2[i1]], [av[i2], an[i2], ac[i2], a2[i2]]]]
			knives.sort()
			var along := Vector3(full.x, 0, 0)
			for x in knives:
				# Ножи идут слева направо: следующий режет только то, что правее.
				var rest: Array = polys.pop_back()
				polys.append_array(_split(rest, along, x))
			if hit:
				var p0 := Vector2(av[i0].y, av[i0].z).normalized()
				if absf(p0.angle_to(Vector2(av[i1].y, av[i1].z).normalized())) + absf(p0.angle_to(Vector2(av[i2].y, av[i2].z).normalized())) > 0.7:
					var fine: Array = []
					for poly: Array in polys:
						var mx := 0.0
						for p: Array in poly:
							mx += (p[0] as Vector3).x
						mx = mx / poly.size() * full.x
						if not zones.any(func(z: Array) -> bool: return mx > float(z[0]) and mx < float(z[1])):
							fine.append(poly)
							continue
						var bits: Array = [poly]
						for k in SIDES:
							var ang := (k + 0.5) * PI / SIDES
							var next: Array = []
							for q2: Array in bits:
								next.append_array(_split(q2, Vector3(0, cos(ang), sin(ang)), 0.0))
							bits = next
						fine.append_array(bits)
					polys = fine
			for poly: Array in polys:
				var mid := 0.0
				for p: Array in poly:
					mid += (p[0] as Vector3).x
				mid = mid / poly.size() * full.x
				if open[0] and mid < lo or open[1] and mid > hi:
					continue
				var deep := 0.0
				var at: Array[Vector3] = []
				for p: Array in poly:
					var o: Vector3 = p[0]
					var g := 0.0
					if hit:
						g = _gone(o, full.x, x0, lo, hi, taper, cuts, tips, rad)
					deep = maxf(deep, g)
					at.append(Vector3(_lens(o, full.x, x0, cuts, rad) if hit else o.x, o.y * (1.0 - g), o.z * (1.0 - g)))
				if deep > 0.03:
					for k in range(1, poly.size() - 1):
						bare.append_array([at[0], at[k], at[k + 1]])
					continue
				var from := v.size()
				for k in poly.size():
					v.append(at[k])
					n.append(poly[k][1])
					col.append(poly[k][2])
					uv.append(au[i0])
					uv2.append(poly[k][3])
				for k in range(1, poly.size() - 1):
					idx.append_array([from, from + k, from + k + 1])
	_seal(bare, full, lo, hi, open, tips)
	_shave(bare, full, v, n, col, uv, uv2, idx)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	if idx.size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Разрезать многоугольник плоскостью dot(место, n) = d: сперва то, что ниже, потом то, что выше. Обход граней сохраняется.
static func _split(poly: Array, n: Vector3, d: float) -> Array:
	var side := PackedFloat32Array()
	var up := false
	var down := false
	for p: Array in poly:
		var h := (p[0] as Vector3).dot(n) - d
		if absf(h) < 1e-5:
			h = 0.0
		side.append(h)
		up = up or h > 0.0
		down = down or h < 0.0
	if not (up and down):
		return [poly]
	var a: Array = []
	var b: Array = []
	var many := poly.size()
	for i in many:
		var h := side[i]
		if h >= 0.0:
			a.append(poly[i])
		if h <= 0.0:
			b.append(poly[i])
		var k := i + 1 if i + 1 < many else 0
		if h * side[k] < 0.0:
			var t := h / (h - side[k])
			var p: Array = poly[i]
			var q: Array = poly[k]
			var mid := [(p[0] as Vector3).lerp(q[0], t), (p[1] as Vector3).lerp(q[1], t), (p[2] as Color).lerp(q[2], t), (p[3] as Vector2).lerp(q[3], t)]
			a.append(mid)
			b.append(mid)
	return [b, a]


## Сколько дерева ушло в этой точке целого.
static func _gone(o: Vector3, len: float, x0: float, lo: float, hi: float, taper: float, cuts: Array, tips: Array, rad: float) -> float:
	var x := o.x * len
	var d := Vector2(o.y, o.z).normalized()
	var g := 0.0
	for c: Array in cuts:
		g = maxf(g, _bite(x - x0 - float(c[0]), d, c, rad))
	for t in 2:
		if float(tips[t]) > 0.0:
			var e := maxf(0.0, (x - lo) if t == 0 else (hi - x))
			if e < taper:
				var a := d.angle()
				var rag := 0.16 * sin(a * 3.0 + (x - x0) * 7.0 + t) + 0.10 * sin(a * 5.0 + 2.0)
				g = maxf(g, clampf((1.0 - e / taper) * (0.80 + rag) * float(tips[t]), 0.0, 0.93))
	return g


## Затёс от топора - чечевицей: у края сходится на нет, а не опоясывает бревно лентой. Точки только съезжаются вдоль бревна.
static func _lens(o: Vector3, len: float, x0: float, cuts: Array, rad: float) -> float:
	var x := o.x * len
	for c: Array in cuts:
		if c[4] > 0.5:
			continue
		var mid := float(c[0]) + x0
		var w := _width(rad, c)
		var dx := absf(x - mid)
		if dx > w * 2.0:
			continue
		var side := Vector2(o.y, o.z).normalized().dot(Vector2(c[2], c[3])) * 0.5 + 0.5
		var full := maxf(0.01, float(c[1]) * 1.55)
		var k := sqrt(clampf((full - (1.0 - side) * 0.85) / full, 0.06, 1.0))
		x = mid + signf(x - mid) * (dx * k if dx <= w else lerpf(w * k, w * 2.0, (dx - w) / w))
	return x / len


## Закрыть торец там, где кусок отрублен от целого: веером от оси до края среза.
static func _seal(bare: Array, full: Vector3, lo: float, hi: float, open: Array, tips: Array) -> void:
	for t in 2:
		if not open[t] and float(tips[t]) <= 0.0:
			continue
		var x := (lo if t == 0 else hi) / full.x
		var edge: Array = []
		for i in range(0, bare.size(), 3):
			for k in 3:
				var a: Vector3 = bare[i + k]
				var b: Vector3 = bare[i + (k + 1) % 3]
				if absf(a.x - x) < 1e-4 and absf(b.x - x) < 1e-4 and absf((bare[i + (k + 2) % 3] as Vector3).x - x) > 1e-4:
					edge.append([a, b])
		for e: Array in edge:
			bare.append_array([Vector3(x, 0, 0), e[1], e[0]])


## Свежий срез: светлое дерево с мягкой лепкой, без гранёного скола.
static func _shave(bare: Array, full: Vector3, v: PackedVector3Array, n: PackedVector3Array, col: PackedColorArray, uv: PackedVector2Array, uv2: PackedVector2Array, idx: PackedInt32Array) -> void:
	var soft := {}
	var flat := PackedVector3Array()
	for i in range(0, bare.size(), 3):
		var a := (bare[i] as Vector3) * full
		var f := ((bare[i + 2] as Vector3) * full - a).cross((bare[i + 1] as Vector3) * full - a)
		flat.append(f)
		for k in 3:
			var key := Vector3i(((bare[i + k] as Vector3) * full * 2000.0).round())
			soft[key] = (soft.get(key, Vector3.ZERO) as Vector3) + f
	for i in range(0, bare.size(), 3):
		var f := flat[i / 3]
		if f.length_squared() < 1e-14:
			continue
		f = f.normalized()
		for k in 3:
			var o: Vector3 = bare[i + k]
			var s: Vector3 = soft[Vector3i((o * full * 2000.0).round())]
			var nn := (f * 0.35 + (s.normalized() if s.length_squared() > 1e-16 else f)).normalized()
			idx.append(v.size())
			v.append(o)
			n.append((nn / full).normalized())  # узел растянет нормаль вместе с точками
			col.append(WOOD)
			uv.append(Vector2(12.0, 0.0))
			uv2.append(Flora.octa((nn / full).normalized()))


static func _width(rad: float, c: Array) -> float:
	return 0.012 if c[4] > 0.5 else maxf(0.05, rad * (0.45 + 0.75 * float(c[1])))


## Сколько дерева ушло в этой точке: со стороны удара глубже, с обратной - только под конец.
static func _bite(dx: float, d: Vector2, c: Array, rad: float) -> float:
	var w := _width(rad, c)
	if absf(dx) > w:
		return 0.0
	var side := d.dot(Vector2(c[2], c[3])) * 0.5 + 0.5
	var k := float(c[1])
	if c[4] > 0.5:
		return clampf(k * 1.9 - (1.0 - side) * 1.2, 0.0, 0.95)
	return clampf((k * 1.55 - (1.0 - side) * 0.85), 0.0, 0.90) * (1.0 - absf(dx) / w)


static func of(data: Dictionary) -> bool:
	return data.has("cuts") or data.has("tips")


## Прибавить к зарубке у этого места; начать новую, если рядом нет. Возвращает её глубину 0..1.
static func chop(data: Dictionary, size: Vector3, local: Vector3, amount: float, saw: bool) -> float:
	var cuts: Array = data.get_or_add("cuts", [])
	var x := clampf(local.x, -size.x * 0.5, size.x * 0.5)
	for c: Array in cuts:
		if absf(float(c[0]) - x) < 0.24:
			c[1] = float(c[1]) + amount
			return float(c[1])
	var s := Vector2(local.y / maxf(size.y, 0.01), local.z / maxf(size.z, 0.01)).normalized()
	cuts.append([snappedf(x, 0.01), amount, snappedf(s.x, 0.01), snappedf(s.y, 0.01), 1.0 if saw else 0.0])
	return amount


## Данные двух половин после перерубания: где чужой конец, там острый скол или ровный спил.
static func halves(data: Dictionary, x: float, size: Vector3) -> Array:
	var tips: Array = data.get("tips", [0.0, 0.0])
	var sharp := 1.0
	var rest: Array = []
	for c: Array in data.get("cuts", []):
		if absf(float(c[0]) - x) < 0.24:
			sharp = 0.0 if c[4] > 0.5 else 1.0
		else:
			rest.append(c)
	var out: Array = []
	for i in 2:
		var len := size.x * 0.5 + x if i == 0 else size.x * 0.5 - x
		var mid := (-size.x * 0.5 + len * 0.5) if i == 0 else (size.x * 0.5 - len * 0.5)
		var d := data.duplicate(true)
		d.erase("cuts")
		d.sev = int(d.get("sev", 0)) & (1 if i == 0 else 2) | (2 if i == 0 else 1)  # какой конец перерублен
		d.erase("rid")
		d.tips = [tips[0], sharp] if i == 0 else [sharp, tips[1]]
		if float(d.tips[0]) + float(d.tips[1]) <= 0.0:
			d.erase("tips")
		# Из какого целого вырублено и где была середина: кора и рисунок остаются на своих местах. После пилы торец ровный - это просто короткая деталь.
		d.erase("was")
		if sharp > 0.0 and (not data.has("tips") or data.has("was")):
			var was: Array = data.get("was", [size.x, 0.0])
			d.was = [was[0], snappedf(float(was[1]) + mid, 0.001)]
		var mine: Array = []
		for c: Array in rest:
			if (float(c[0]) < x) == (i == 0):
				var q := c.duplicate()
				q[0] = float(c[0]) - mid
				mine.append(q)
		if not mine.is_empty():
			d.cuts = mine
		out.append({"len": len, "mid": mid, "data": d})
	return out
