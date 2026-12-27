class_name Wherry
## Малые суда до десяти метров: шлюпка, шлюп, баркас, тендер. Банки, вёсла и шлюпочная мелочь: отпорный крюк, черпак, якорёк,
## решётка на дне, кнехты. Одни и те же правила и для готового судна, и для заказа на верфи.

const HEMP := Color("c9a876")


## Банки с уключинами и парой вёсел на каждой. xs - места банок от середины киля, bare - банки без вёсел.
static func oars(s: Yard.Ship, xs: Array, bare: Array = []) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	if s.len() > 10.5:
		s.keel.data.oared = true
	# Сперва все банки, потом уключины, потом вёсла: веслу надо знать, на что оно ляжет.
	for q: String in ["plank", "log", "oars"]:
		for x: float in xs + bare:
			var r := Rowing.plan_thwart(s, Vector3(x, 0, 0)) if q == "plank" else Rowing.plan_lock(s, Vector3(x - 0.32, 0, 0)) if q == "log" else Rowing.plan_oars(s, Vector3(x - 0.32, 0, 0))
			if not r.has("data") or q != "plank" and x in bare:
				continue
			r.data.n = 1
			var p := Shipwright._piece(q, r.xf, r.size, r.data)
			s.other.append(p)
			out.append(p)
	return out


## Мелочь малого судна одной деталью: [вид, x, y, z, поворот, размер]. Лежит в корпусе одной сеткой с ним и ничего не стоит кадру.
## Сколько от середины до борта на этом отрезке у самого пола (y - в осях киля).
static func _side(s: Yard.Ship, a: float, b: float, y: float) -> float:
	var out := INF
	for i in 5:
		out = minf(out, Rowing.reach(s, lerpf(a, b, i / 4.0), y - Shaped.KEEL.x * 0.5))
	return out


## Где у борта лежит багор: сразу за убранными вёслами, не на лопастях.
static func _clear(s: Yard.Ship, z: float) -> float:
	for p in Rowing.of(s, "oars"):
		var a: Array = p.data.get("rest", p.data.get("lay", []))
		if a.size() > 3:
			z = minf(z, float(a[2]) - 0.15 - 0.9 * absf(cos(float(a[3]))))
	return maxf(z, 0.12)


static func kit(s: Yard.Ship) -> Dictionary:
	var L := s.len()
	var boat := Yard.boat(s.keel.data, L)
	var list := []
	var floor_ := func(x: float) -> float:
		var y := 0.0
		for p in s.decks:
			if x > float(p.data.at[0]) - 0.1 and x < float(p.data.at[1]) + 0.1:
				y = maxf(y, float(p.data.y))
		return y + Shaped.KEEL.x * 0.5
	var put := func(k: String, x: float, y: float, z: float, yaw := 0.0, big := 1.0) -> void:
		list.append([k, snappedf(x, 0.01), snappedf(y, 0.01), snappedf(z, 0.01), snappedf(yaw, 0.01), snappedf(big, 0.01)])
	var bench: Array = Rowing.of(s, "thwart").map(func(p: Build.Piece) -> float: return float(p.data.x))
	bench.sort()
	if boat and not bench.is_empty():
		# Открытая лодка: на дне решётка, крюк лежит на банках вдоль борта, черпак у кормы, якорёк с бухтой в носу.
		var n := bench.size()
		var x := (float(bench[0]) + float(bench[1])) * 0.5 if n > 1 else 0.0
		put.call("sole", x, floor_.call(x) + 0.02, 0.0, 0.0, 0.62)
		var a := float(bench[0])
		var o := Rowing.spot(s, a)
		var u := Rowing.spot(s, float(bench[-1]))
		if not o.is_empty() and not u.is_empty() and n > 1:
			put.call("hook", (a + float(bench[-1])) * 0.5, Shaped.KEEL.x * 0.5 + (float(o.seat) + float(u.seat)) * 0.5 + 0.07, _clear(s, minf(float(o["in"]), float(u["in"])) - 0.30), 0.0, clampf((float(bench[-1]) - a) * 0.5 + 0.35, 0.8, 1.5))
		put.call("scoop", x + 0.16, floor_.call(x) + 0.06, -0.30, 0.5)
		var bow := minf(float(bench[-1]) + 0.55, L * 0.5 - 1.25)
		var on := 0.045 if bow > L * 0.5 - 1.55 else 0.0  # на носовой решётке, см. Shipwright._oared
		# У мачты якорёк и бухта лежат по сторонам от неё, а не в её дереве.
		var mast := s.masts.any(func(p: Build.Piece) -> bool: return p.item == "mast" and absf(float(p.data.x) - bow) < 0.55)
		put.call("grapnel", bow, floor_.call(bow) + 0.05 + on, 0.34 if mast else 0.12, 0.0 if mast else 0.4)
		put.call("coil", bow - 0.05, floor_.call(bow) + 0.03 + on, -0.34 if mast else -0.22, 0.0, 0.8)
		if L > 8.0:
			put.call("anker", (float(bench[1]) + float(bench[2])) * 0.5, floor_.call(0.0) + 0.17, 0.0, 0.0, 1.0)
			put.call("coil", float(bench[0]) + 0.42, floor_.call(float(bench[0])) + 0.03, 0.30, 0.0, 1.0)
	elif not s.decks.is_empty():
		# Палубное: кнехты в носу и по кормовым углам, брашпиль для якорного каната, бухты и крюк у борта.
		var bow := L * 0.5 - 1.75
		put.call("bitts", bow, floor_.call(bow), 0.0, PI * 0.5, 1.0)
		if L > 9.0:
			put.call("windlass", bow - 0.75, floor_.call(bow - 0.75), 0.0, 0.0, 1.0)
		for e: float in [-1.0, 1.0]:
			var x := -L * 0.5 + 0.62
			var o := Rowing.spot(s, x)
			if not o.is_empty():
				put.call("cleat", x, Shaped.KEEL.x * 0.5 + float(o.top) + 0.06, (float(o.gun) - 0.05) * e, 0.0, 0.8)
			x = L * 0.5 - 1.9
			o = Rowing.spot(s, x)
			if not o.is_empty():
				put.call("cleat", x, Shaped.KEEL.x * 0.5 + float(o.top) + 0.06, (float(o.gun) - 0.05) * e, 0.0, 0.8)
		var x := bow - 0.1
		var o := Rowing.spot(s, x)
		if not o.is_empty():
			put.call("coil", x - 0.35, floor_.call(x - 0.35) + 0.03, float(o["in"]) - 0.42, 0.0, 1.1)
		if not bench.is_empty():
			o = Rowing.spot(s, float(bench[-1]))
			if not o.is_empty():
				# У борта, но целиком внутри: в корме он сходится, и дальний конец крюка выглядывал сквозь обшивку.
				var mid := (float(bench[0]) + float(bench[-1])) * 0.5
				put.call("hook", mid, floor_.call(0.0) + 0.05, _side(s, mid - 1.45, mid + 1.45, floor_.call(0.0)) - 0.12, 0.0, 1.2)
				x = float(bench[0]) + 0.45
				put.call("scoop", x, floor_.call(x) + 0.05, 0.34 - _side(s, x - 0.4, x + 0.4, floor_.call(x)), 0.7)
	if list.is_empty():
		return {}
	return {"xf": s.xf, "size": Vector3(0.6, 0.3, 0.6), "data": {"form": "kit", "keel": s.rid, "list": list}, "cost": 1, "bad": ""}


## Есть ли у этой мелочи твёрдое тело: о брашпиль и кнехт спотыкаются, крюк и бухта не мешают. [середина, половины размеров].
static func solid(d: Dictionary) -> Array:
	var out := []
	for q: Array in d.list:
		var o := Vector3(q[1], q[2], q[3])
		match str(q[0]):
			"bitts":
				out.append([o + Vector3(0, 0.26, 0), Vector3(0.08, 0.26, 0.26)])
			"windlass":
				out.append([o + Vector3(0, 0.26, 0), Vector3(0.14, 0.28, 0.62)])
			"anker":
				out.append([o, Vector3(0.24, 0.16, 0.17)])
	return out


static func soup(s: Shaped.Soup, d: Dictionary) -> void:
	for q: Array in d.list:
		if s.far and q[0] in ["scoop", "coil", "grapnel", "cleat", "hook"]:
			continue
		var from := s.v.size()
		_one(s, str(q[0]), float(q[5]))
		var t := Transform3D(Basis(Vector3.UP, float(q[4])), Vector3(q[1], q[2], q[3]))
		for i in range(from, s.v.size()):
			s.v[i] = t * s.v[i]
			s.n[i] = t.basis * s.n[i]


static func _one(s: Shaped.Soup, k: String, big: float) -> void:
	match k:
		"sole":
			# Решётка под ногами: вода уходит под неё, ноги сухие.
			for i in 5:
				Props.bar(s, Vector3(-0.38, 0.0, (i - 2) * 0.115 * big / 0.62), Vector3(0.38, 0.0, (i - 2) * 0.115 * big / 0.62), 0.024, 0.016, Shaped.SAPWOOD, 12.0)
			for i in 6:
				Props.bar(s, Vector3((i - 2.5) * 0.135, 0.022, -0.27 * big / 0.62), Vector3((i - 2.5) * 0.135, 0.022, 0.27 * big / 0.62), 0.022, 0.014, Shaped.SAPWOOD * 0.94, 12.0)
		"hook":
			# Отпорный крюк: древко, железный наконечник и крючок сбоку.
			Props.bar(s, Vector3(-big, 0, 0), Vector3(big, 0, 0), 0.020, 0.020, Shaped.SAPWOOD, 12.0)
			Props.bar(s, Vector3(big - 0.10, 0, 0), Vector3(big + 0.16, 0, 0), 0.026, 0.024, Shaped.IRON, 16.0)
			Props.cord(s, PackedVector3Array([Vector3(big + 0.02, 0, 0.015), Vector3(big + 0.06, 0, 0.075), Vector3(big + 0.01, 0, 0.115), Vector3(big - 0.05, 0, 0.10)]), 0.013, Shaped.IRON, 16.0)
		"scoop":
			# Черпак: долблёный ковш с ручкой.
			Props.bar(s, Vector3(-0.13, 0.0, 0), Vector3(0.13, 0.0, 0), 0.085, 0.022, Shaped.DARK, 12.0)
			for e: float in [-1.0, 1.0]:
				Props.bar(s, Vector3(-0.13, 0.055, 0.078 * e), Vector3(0.11, 0.045, 0.078 * e), 0.013, 0.050, Shaped.OAK, 12.0)
			Props.bar(s, Vector3(-0.13, 0.055, -0.08), Vector3(-0.13, 0.055, 0.08), 0.015, 0.055, Shaped.OAK, 12.0)
			Props.bar(s, Vector3(-0.13, 0.085, 0), Vector3(-0.36, 0.115, 0), 0.020, 0.018, Shaped.OAK, 12.0)
		"grapnel":
			# Якорёк-кошка о четырёх лапах, лежит на боку.
			Props.bar(s, Vector3(-0.27, 0.06, 0), Vector3(0.20, 0.05, 0), 0.022, 0.022, Shaped.IRON, 16.0)
			for i in 4:
				var a := i * PI * 0.5 + PI * 0.25
				var o := Vector3(0, cos(a), sin(a))
				Props.cord(s, PackedVector3Array([Vector3(0.20, 0.05, 0), Vector3(0.19, 0.05, 0) + o * 0.09, Vector3(0.10, 0.05, 0) + o * 0.155, Vector3(0.03, 0.05, 0) + o * 0.165]), 0.017, Shaped.IRON, 16.0, 0.6)
			Props.hoop(s, Vector3(-0.31, 0.06, 0), Vector3(0, 0, 1), 0.045, 0.012, Shaped.IRON, 16.0, 12)
		"coil":
			for i in 3:
				Props.hoop(s, Vector3(0.008 * i, 0.012 + i * 0.030, 0.006 * i), Vector3.UP, (0.17 - 0.018 * i) * big, 0.017, HEMP * (0.92 + 0.05 * i), 0.0, 16)
			Props.hoop(s, Vector3(0, 0.012, 0), Vector3.UP, 0.12 * big, 0.017, HEMP * 0.9, 0.0, 14)
		"anker":
			# Анкерок с пресной водой на полозьях: ёмкость, без которой баркас в море не посылали.
			var p := PackedVector3Array()
			var a := []
			var b := []
			for i in 7:
				var u := (i / 3.0 - 1.0)
				var r := 0.155 - 0.035 * u * u
				p.append(Vector3(u * 0.23, 0, 0))
				a.append(Vector3(0, r, 0))
				b.append(Vector3(0, 0, r))
			Shaped.tube(s, p, a, b, Shaped.OAK, 12.0, 12, 1.0, 0.0)
			for x: float in [-0.17, -0.08, 0.08, 0.17]:
				var u := x / 0.23
				Props.hoop(s, Vector3(x, 0, 0), Vector3.RIGHT, 0.158 - 0.035 * u * u, 0.012, Shaped.IRON, 16.0, 14)
			for x: float in [-0.14, 0.14]:
				Props.bar(s, Vector3(x, -0.145, -0.15), Vector3(x, -0.145, 0.15), 0.030, 0.028, Shaped.DARK, 12.0)
			Props.bar(s, Vector3(0, 0.15, 0), Vector3(0, 0.19, 0), 0.022, 0.022, Shaped.DARK, 0.0)
		"bitts":
			# Парный кнехт с перекладиной, на нём виток каната.
			for e: float in [-1.0, 1.0]:
				Props.bar(s, Vector3(0.17 * e, -0.03, 0), Vector3(0.17 * e, 0.50, 0), 0.062, 0.062, Shaped.OAK, 18.0)
				Props.bar(s, Vector3(0.17 * e, 0.48, 0), Vector3(0.17 * e, 0.545, 0), 0.076, 0.076, Shaped.DARK, 0.0)
			Props.bar(s, Vector3(-0.32, 0.31, 0), Vector3(0.32, 0.31, 0), 0.048, 0.048, Shaped.DARK, 12.0)
			for i in 3:
				Props.hoop(s, Vector3(0.17, 0.10 + 0.036 * i, 0), Vector3.UP, 0.088, 0.018, HEMP, 0.0, 14)
		"windlass":
			# Брашпиль: барабан поперёк палубы между двумя стойками, палы, гнёзда для вымбовок.
			for e: float in [-1.0, 1.0]:
				Props.bar(s, Vector3(0, -0.03, 0.47 * e), Vector3(0, 0.52, 0.47 * e), 0.10, 0.055, Shaped.OAK, 18.0)
				Props.bar(s, Vector3(0.05, 0.02, 0.47 * e), Vector3(0.34, 0.02, 0.47 * e), 0.05, 0.05, Shaped.OAK, 12.0)
				Props.bar(s, Vector3(0, 0.32, 0.50 * e), Vector3(0, 0.32, 0.66 * e), 0.090, 0.090, Shaped.DARK, 12.0)
			Props.bar(s, Vector3(0, 0.32, -0.44), Vector3(0, 0.32, 0.44), 0.115, 0.115, Shaped.HONEY, 12.0)
			for e: float in [-0.30, 0.0, 0.30]:
				Props.hoop(s, Vector3(0, 0.32, e), Vector3.BACK, 0.122, 0.014, Shaped.IRON, 16.0, 14)
			for i in 4:
				Props.hoop(s, Vector3(0, 0.32, 0.09 + 0.040 * i), Vector3.BACK, 0.130, 0.020, HEMP, 0.0, 14)
			Props.bar(s, Vector3(-0.02, 0.42, -0.16), Vector3(-0.24, 0.92, -0.16), 0.026, 0.026, Shaped.SAPWOOD, 12.0)
		"cleat":
			Props.bar(s, Vector3(0, -0.05, 0), Vector3(0, 0.045 * big, 0), 0.050 * big, 0.026, Shaped.DARK, 12.0)
			Props.bar(s, Vector3(-0.15 * big, 0.055 * big, 0), Vector3(0.15 * big, 0.055 * big, 0), 0.026, 0.024, Shaped.DARK, 12.0)
