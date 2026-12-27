class_name Hatch
## Люки в палубах судна. Грузовой - на две трети ширины палубы, квадратный, а где между мачтами тесно - короче вдоль судна; посередине
## между мачтами и сквозь все палубы вниз, чтобы груз и пушки шли до трюма по одной вертикали. Людской - на человека, с приставной лестницей или трапом. Где чему место, решает
## этот файл, а доски вокруг проёма, лестницы и крышки кладёт Draft.
## Промежуток - место между мачтами или между мачтой и надстройкой: {key, name, a, b, w - полуширина, cargo - ширина грузового или 0, long - его длина,
## no - почему его нельзя, front, back - сколько людских встанет спереди и сзади грузового, crew - какие числа можно без него}.
## Выбор на промежуток: {cargo, front, back, crew, at - у какой мачты двое, way - "ladder" или "stairs"}.

const CREW := 0.80  # сторона людского люка
const STAIRS := 1.50  # длина проёма под трап с перилами
const LEAST := 1.20  # меньше грузовой не бывает
const GUN := Vector2(2.10, 1.30)  # пушка проходит лёжа, вдоль судна или поперёк
const GUNWAY := 1.60  # а уступая место людским, короче этого он не станет: иначе пушка пройдёт только боком
const SHARE := 0.65  # какую долю ширины палубы он занимает
const ROOM := 0.18  # проход между людским люком и тем, что рядом
const ROW := CREW + 0.24  # сколько длины берёт ряд людских люков у грузового
const RIM := 0.15  # высота комингса
const RAIL := 0.92
static var MAST: Array = Lang.deep([["мачтой"], ["фок-мачтой", "грот-мачтой"], ["фок-мачтой", "грот-мачтой", "бизань-мачтой"], ["первой мачтой", "второй мачтой", "третьей мачтой", "четвёртой мачтой"]])


## Ключ палубы: 0 - главная, -1 и дальше - ниже неё.
static func key(o: Dictionary, di: int) -> String:
	return str(di - (o.decks as Array).size() + 1)


static func none() -> Dictionary:
	return {"cargo": false, "front": 0, "back": 0, "crew": 0, "at": "fore", "way": "ladder"}


## Чего нет в заказе, то по умолчанию: от брига - грузовой в самом просторном промежутке и по людскому спереди и сзади, на судах
## меньше - один людской. Ниже главной палубы - только людские, лучше в стороне от грузового проёма.
static func pick(o: Dictionary, k: String, gap: Dictionary, widest: bool) -> Dictionary:
	var own: Dictionary = (o.get("hatches", {}) as Dictionary).get(k, {})
	if own.has(gap.key):
		return none().merged(own[gap.key], true)
	var out := none()
	if o.has("draw") and k != "0" and not widest and not gap.has("shaft") and 1 in gap.crew:
		out.crew = 1  # на большом корабле трапы вниз есть в каждой части палубы
	if not widest:
		return out
	if k == "0" and float(o.l) >= 16.0 and float(gap.cargo) > 0.0:
		out.cargo = true
		out.front = mini(1, int(gap.front))
		out.back = mini(1, int(gap.back))
	elif float(o.l) >= 8.5:
		out.crew = 1 if 1 in gap.crew else 0
		out.back = mini(1, int(gap.back)) if gap.has("shaft") else 0
	return out


## Промежутки палубы от носа к корме.
static func gaps(d: Draft, di: int) -> Array:
	var o := d.o
	var L := d.s.len()
	var y := float(o.decks[di])
	var main := di == (o.decks as Array).size() - 1
	var xs: Array = (o.masts as Array).map(func(q: Array) -> float: return d.mast_x(float(q[0]) * L)) if d.on(o, "masts") or not "masts" in o.none else []
	xs.sort()
	xs.reverse()
	var bow := Yard.nose(d.s) - 1.0
	var stern := -L * 0.5 + 1.0
	var at_bow := Lang.t("у носа")
	var at_stern := Lang.t("у кормы")
	if main:
		stern = -L * 0.5 + 2.6  # за штурвалом
		for q: Dictionary in Draft.rooms(o, L):
			if int(q.k) > 0:
				continue
			# Перед надстройкой - место дверям и лестницам наверх.
			if q.st == "aft":
				stern = d._edge(q) + 1.75
				at_stern = Lang.t("перед ютом")
			else:
				bow = d._edge(q) - 1.55
				at_bow = Lang.t("перед баком")
	var names: Array = MAST[clampi(xs.size() - 1, 0, 3)]
	var edge := [bow] + xs + [stern]
	var out := []
	for i in edge.size() - 1:
		var b: float = float(edge[i]) - (0.42 if i > 0 else 0.0)
		var a: float = float(edge[i + 1]) + (0.42 if i < edge.size() - 2 else 0.0)
		# Мачта может стоять и внутри надстройки: люк всё равно только на открытой части.
		a = maxf(a, stern)
		b = minf(b, bow)
		if b - a < CREW + ROOM * 2.0:
			continue
		var title := Lang.t("Вся палуба") if xs.is_empty() else Lang.t("Между %s и %s") % [names[i - 1], names[i]] if i > 0 and i < edge.size() - 2 else Lang.t("Перед %s, %s") % [names[0], at_bow] if i == 0 else Lang.t("За %s, %s") % [names[xs.size() - 1], at_stern]
		var half := minf(Shaped.breadth(d.s.stations[Yard._segment(d.s, a)], y), Shaped.breadth(d.s.stations[Yard._segment(d.s, b)], y))
		var mid := Shaped.breadth(d.s.stations[Yard._segment(d.s, (a + b) * 0.5)], y)
		var g := {"key": str(i), "name": title, "a": a, "b": b, "w": mid, "cargo": 0.0, "long": 0.0, "no": "", "front": 0, "back": 0, "crew": [0]}
		if not main:
			g.no = Lang.t("грузовой люк - на верхней палубе, вниз он идёт сам")
		else:
			# Две трети ширины. Чтобы спереди и сзади прошли людские, он уступает им длину, а не ширину.
			var side := mid * 2.0 * SHARE
			var long := minf(side, b - a - 0.3)
			if b - a - long < ROW * 2.0 and b - a - ROW * 2.0 >= GUNWAY:
				long = b - a - ROW * 2.0
			if long >= LEAST and (int(o.get("guns", 0)) == 0 and (o.ports as Array).all(func(n: int) -> bool: return n == 0) or minf(side, long) >= GUN.y and maxf(side, long) >= GUN.x):
				g.cargo = floorf(side * 20.0 + 0.001) / 20.0
				g.long = minf(g.cargo, floorf(long * 20.0 + 0.001) / 20.0)
				var row := 0 if b - a - float(g.long) < ROW * 2.0 - 0.01 else 2 if half > CREW + 0.75 else 1
				g.front = row
				g.back = row
			else:
				g.no = Lang.t("здесь грузовому тесно: нужно хотя бы %s м") % G.fmt(LEAST if long < LEAST else GUN.y if minf(side, long) < GUN.y else GUN.x)
		(g.crew as Array).append(1)
		if half > CREW + 0.75:
			g.crew.append(2)
			if b - a > CREW * 2.0 + ROOM * 3.0:
				g.crew.append(4)
		out.append(g)
	return out


## Все проёмы судна по палубам: ключ палубы -> [{x0, x1, z0, z1, crew, way, e}]. e - у какого края проёма верх лестницы.
static func openings(d: Draft) -> Dictionary:
	var out := {}
	var o := d.o
	var n: int = (o.decks as Array).size()
	var shafts := []
	d.hatchways.clear()
	for di in range(n - 1, -1, -1):
		var k := key(o, di)
		var list := gaps(d, di)
		var wide := {}
		for g: Dictionary in list:
			# Проём от грузового люка верхней палубы идёт и здесь: для людских он такой же сосед.
			for q: Dictionary in shafts:
				var c := (float(q.x0) + float(q.x1)) * 0.5
				if c > float(g.a) and c < float(g.b):
					g.shaft = q
					var spare := minf(float(g.b) - c, c - float(g.a)) - (float(q.x1) - float(q.x0)) * 0.5
					g.front = 0 if spare < ROW - 0.01 else 2 if float(g.w) > CREW + 0.95 else 1
					g.back = g.front
			if wide.is_empty() or wide.has("shaft") and not g.has("shaft") or wide.has("shaft") == g.has("shaft") and float(g.b) - float(g.a) > float(wide.b) - float(wide.a):
				wide = g
		var holes: Array = shafts.duplicate()
		for g: Dictionary in list:
			var set_ := pick(o, k, g, is_same(g, wide))
			g.set = set_
			var a := float(g.a)
			var b := float(g.b)
			var c := (a + b) * 0.5
			var side := 0.0
			if g.has("shaft"):
				side = float(g.shaft.x1) - float(g.shaft.x0)
				c = (float(g.shaft.x0) + float(g.shaft.x1)) * 0.5
			if di == n - 1 and set_.cargo and float(g.cargo) > 0.0:
				side = float(g.long)
				var q := {"x0": c - side * 0.5, "x1": c + side * 0.5, "z0": -float(g.cargo) * 0.5, "z1": float(g.cargo) * 0.5, "crew": false}
				holes.append(q)
				shafts.append(q)
			var zz := clampf(float(g.w) * 0.42, 0.72, maxf(0.72, float(g.w) - CREW * 0.5 - 0.55))
			var spots := []  # [x, z]
			if side > 0.0:
				for q: Array in [[mini(int(set_.front), int(g.front)), (c + side * 0.5 + b) * 0.5], [mini(int(set_.back), int(g.back)), (c - side * 0.5 + a) * 0.5]]:
					if int(q[0]) == 1:
						spots.append([q[1], 0.0])
					elif int(q[0]) == 2:
						spots.append_array([[q[1], -zz], [q[1], zz]])
			else:
				match int(set_.crew) if int(set_.crew) in g.crew else 0:
					1:
						spots.append([c, 0.0])
					2:
						var x := b - CREW * 0.5 - ROOM if set_.at == "fore" else a + CREW * 0.5 + ROOM
						spots.append_array([[x, -zz], [x, zz]])
					4:
						var dx := minf(zz, (b - a) * 0.5 - CREW * 0.5 - ROOM)
						for e: float in [1.0, -1.0]:
							spots.append_array([[c + dx * e, -zz], [c + dx * e, zz]])
			for p: Array in spots:
				# Одному на оси тесно или под ним проём ниже: встаёт у борта.
				for z: float in [float(p[1]), zz, -zz] if float(p[1]) == 0.0 else [float(p[1])]:
					var q := _seat(d, di, float(p[0]), z, a, b, str(set_.way), holes, out)
					if not q.is_empty():
						holes.append(q)
						break
		# Умолчание без спуска не оставляем: людской встаёт в другом промежутке, а если и там тесно - вместо грузового.
		if (o.get("hatches", {}) as Dictionary).get(k, {}).is_empty() and not list.is_empty() and float(o.l) >= 8.5 and not holes.any(func(q: Dictionary) -> bool: return q.crew):
			var free := list.filter(func(g: Dictionary) -> bool: return not g.set.cargo and not g.has("shaft"))
			free.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p.b) - float(p.a) > float(q.b) - float(q.a))
			for g: Dictionary in free + list.filter(func(g: Dictionary) -> bool: return g.set.cargo):
				var rest: Array = holes
				if g.set.cargo:
					rest = holes.filter(func(q: Dictionary) -> bool: return not q in shafts)
				var q := {}
				for z: float in [0.0, float(g.w) * 0.42, -float(g.w) * 0.42]:
					if q.is_empty():
						q = _seat(d, di, (float(g.a) + float(g.b)) * 0.5, z, g.a, g.b, str(g.set.way), rest, out)
				if q.is_empty():
					continue
				if g.set.cargo:
					g.set.cargo = false
					shafts.clear()
				g.set.crew = 1
				holes = rest + [q]
				break
		out[k] = holes
		d.hatchways[k] = list
	return out


## Людской люк у этой точки. Низ его лестницы не должен попасть в проём палубы ниже, а сам он - туда, куда приходит лестница сверху:
## тогда он отступает вдоль судна.
static func _seat(d: Draft, di: int, x: float, z: float, a: float, b: float, way: String, holes: Array, above: Dictionary) -> Dictionary:
	var over: Array = above.get(key(d.o, di + 1), []) if di + 1 < (d.o.decks as Array).size() else []
	var long := STAIRS if way == "stairs" else CREW
	for step: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.4, -1.4, 1.8, -1.8]:
		var cx := x + step
		if cx - long * 0.5 < a + 0.05 or cx + long * 0.5 > b - 0.05:
			if long > CREW and absf(step) > 1.7:
				long = CREW  # трапу здесь не хватает длины: будет приставная лестница
			continue
		var q := {"x0": cx - long * 0.5, "x1": cx + long * 0.5, "z0": z - CREW * 0.5, "z1": z + CREW * 0.5, "crew": true, "way": "stairs" if long > CREW else "ladder", "e": 1.0}
		if holes.any(func(h: Dictionary) -> bool: return meets(q, h, 0.10)):
			continue
		# Сверху сюда спускается чья-то лестница: ей нужен пол.
		if over.any(func(h: Dictionary) -> bool: return h.crew and meets(q, h, 0.12)):
			continue
		if d.more.any(func(p: Build.Piece) -> bool: return p.item in ["helm", "pump", "cannon"] and absf(p.xf.origin.y - Shaped.KEEL.x * 0.5 - float(d.o.decks[di]) - 0.6) < 0.9 and p.xf.origin.x > float(q.x0) - 0.45 and p.xf.origin.x < float(q.x1) + 0.45 and p.xf.origin.z > float(q.z0) - 0.45 and p.xf.origin.z < float(q.z1) + 0.45):
			continue
		# Верх лестницы - с той стороны, где просторнее: подойти к ней мешает мачта.
		q.e = 1.0 if b - float(q.x1) > float(q.x0) - a - 0.1 else -1.0
		return q
	return {}


static func meets(p: Dictionary, q: Dictionary, room: float) -> bool:
	return float(p.x0) < float(q.x1) + room and float(p.x1) > float(q.x0) - room and float(p.z0) < float(q.z1) + room and float(p.z1) > float(q.z0) - room


## Доски одного пролёта и одной полосы вокруг проёмов: [[x0, x1, z0, z1]...]. INF - край полосы, а не проёма.
static func around(list: Array, x0: float, x1: float, edge: Callable) -> Array:
	var out := [[x0, x1, -INF, INF]]
	for q: Dictionary in list:
		var next := []
		for c: Array in out:
			var u0 := maxf(float(c[0]), float(q.x0))
			var u1 := minf(float(c[1]), float(q.x1))
			var lo := maxf(float(c[2]), (edge.call((u0 + u1) * 0.5) as Vector2).x)
			var hi := minf(float(c[3]), (edge.call((u0 + u1) * 0.5) as Vector2).y)
			if u1 - u0 < 0.03 or float(q.z1) < lo + 0.03 or float(q.z0) > hi - 0.03:
				next.append(c)
				continue
			if u0 - float(c[0]) > 0.06:
				next.append([c[0], u0, c[2], c[3]])
			if float(q.z0) - lo > 0.07:
				next.append([u0, u1, c[2], float(q.z0)])
			if hi - float(q.z1) > 0.07:
				next.append([u0, u1, float(q.z1), c[3]])
			if float(c[1]) - u1 > 0.06:
				next.append([u1, c[1], c[2], c[3]])
		out = next
	return out


## Края полосы j пролёта i на высоте y: место вдоль судна -> [слева, справа].
static func edge(s: Yard.Ship, i: int, j: int, m: int, y: float) -> Callable:
	var xa := float(s.stations[i].x)
	var dx := maxf(float(s.stations[i + 1].x) - xa, 0.05)
	return func(x: float) -> Vector2:
		var w := maxf(0.05, Yard._bend(s, i, (x - xa) / dx, func(st: Dictionary) -> Vector3: return Vector3(0, 0, Shaped.breadth(st, y))).z - 0.02)
		return Vector2(w * (2.0 * j / m - 1.0), w * (2.0 * (j + 1) / m - 1.0))


## Доска палубы на куске c = [x0, x1, z0, z1] полосы j пролёта i.
static func board(s: Yard.Ship, i: int, j: int, m: int, y: float, c: Array) -> Dictionary:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var side := edge(s, i, j, m, y)
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for k in 5:
		var x := lerpf(c[0], c[1], k / 4.0)
		var u := (x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05)
		var over: float = float(b.get("rake", 0.0)) * y * u if not a.has("lean") else Shaped.fore(a, y) * (1.0 - u)
		var e: Vector2 = side.call(x)
		var z0 := maxf(e.x, float(c[2]))
		var z1 := maxf(z0 + 0.03, minf(e.y, float(c[3])))
		lo.append(Vector3(x + over, y + Shaped.KEEL.x * 0.5 - Shaped.THICK, z0))
		hi.append(Vector3(x + over, y + Shaped.KEEL.x * 0.5 - Shaped.THICK, z1))
	var r := Yard._ribbon(s, lo, hi, Vector3.UP)
	r.data.merge({"form": "deck", "at": [snappedf(c[0], 0.01), snappedf(c[1], 0.01)], "y": y, "strip": j, "k": maxi(1, roundi(float(r.wide) / 0.26))})
	if float(c[2]) > -1e5 or float(c[3]) < 1e5:
		r.data.zz = [snappedf(maxf(float(c[2]), -1e6), 0.01), snappedf(minf(float(c[3]), 1e6), 0.01)]
	return r


# --- руками


## Настил, у которого стоит этот взгляд: [высота, выше ли он главной палубы, трюмный ли это пол, крыт ли он другим]. Пусто - нет настила.
static func _level(s: Yard.Ship, q: Vector3) -> Dictionary:
	var y := q.y - Shaped.KEEL.x * 0.5
	var ys := Draft.levels(s)
	var best := {}
	var main := -1.0
	for h: float in ys:
		var x0 := INF
		var x1 := -INF
		for p in s.decks:
			if absf(float(p.data.y) - h) < 0.1:
				x0 = minf(x0, float(p.data.at[0]))
				x1 = maxf(x1, float(p.data.at[1]))
		if x1 - x0 > s.len() * 0.6:
			main = h
		if absf(h - y) < 0.5 and (best.is_empty() or absf(h - y) < absf(float(best.y) - y)):
			best = {"y": h}
	if best.is_empty():
		return {}
	best.main = main
	best.floor = best.y == ys[0] and float(best.y) < 0.95 and ys.size() > 1
	return best


## Люк, который прорубают доской: людской - на человека у взгляда, грузовой - квадрат посередине между мачтами.
static func hand(s: Yard.Ship, q: Vector3, cargo: bool) -> Dictionary:
	var l := _level(s, q)
	if l.is_empty() or not s.decks.any(func(p: Build.Piece) -> bool: return absf(float(p.data.y) - float(l.y)) < 0.1 and q.x > float(p.data.at[0]) - 0.8 and q.x < float(p.data.at[1]) + 0.8):
		return Yard._no(s, Lang.t("Люк прорубают в палубе: сначала настели её"))
	var y := float(l.y)
	if l.floor:
		return Yard._no(s, Lang.t("Это пол трюма: под ним только балласт"))
	var masts := s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow").map(func(p: Build.Piece) -> float: return (s.xf.affine_inverse() * (s.host.global_transform * p.xf.origin if s.host else p.xf.origin)).x)
	var wide := Shaped.breadth(s.stations[Yard._segment(s, q.x)], y)
	var c := Vector2(snappedf(q.x, 0.05), snappedf(q.z, 0.05))
	var hx := CREW * 0.5
	var hz := hx
	if cargo:
		if y > float(l.main) + 0.1:
			return Yard._no(s, Lang.t("Грузовой люк делают в главной палубе, а не на надстройке"))
		if y < float(l.main) - 0.1:
			return Yard._no(s, Lang.t("Грузовой люк рубят сверху, с главной палубы: вниз он идёт сам"))
		var a := -s.len() * 0.5 + 1.0
		var b := Yard.nose(s) - 1.0
		for x: float in masts:
			if x < q.x:
				a = maxf(a, x + 0.42)
			else:
				b = minf(b, x - 0.42)
		for p in s.decks:
			# Надстройка кроет палубу: под неё не заходим.
			if float(p.data.y) > y + 0.5:
				if float(p.data.at[1]) <= q.x:
					a = maxf(a, float(p.data.at[1]) + 0.9)
				elif float(p.data.at[0]) >= q.x:
					b = minf(b, float(p.data.at[0]) - 0.9)
				else:
					return Yard._no(s, Lang.t("Над этим местом палуба: грузовому люку нужно открытое небо"))
		c = Vector2((a + b) * 0.5, 0.0) if Yard.snap else Vector2(c.x, 0.0)
		wide = Shaped.breadth(s.stations[Yard._segment(s, c.x)], y)
		var room := 2.0 * minf(c.x - a, b - c.x)
		hz = floorf(wide * 2.0 * SHARE * 20.0) / 40.0
		hx = minf(hz, floorf((room - 0.3) * 20.0) / 40.0)
		if hx * 2.0 < LEAST:
			return Yard._no(s, Lang.t("Грузовому люку здесь тесно: нужно хотя бы %s м") % G.fmt(LEAST))
	elif Yard.snap and absf(c.y) < 0.35:
		c.y = 0.0
	if absf(c.y) + hz > wide - 0.25:
		return Yard._no(s, Lang.t("Слишком близко к борту"))
	var r := {"x0": c.x - hx, "x1": c.x + hx, "z0": c.y - hz, "z1": c.y + hz, "crew": not cargo, "way": "ladder", "e": -1.0 if (s.xf.basis.inverse() * G.player.look()).x > 0.0 else 1.0}
	for x: float in masts:
		if x > r.x0 - 0.35 and x < r.x1 + 0.35 and absf(c.y) < hz + 0.35:
			return Yard._no(s, Lang.t("Здесь мачта"))
	for p in s.other:
		if p.data.form in ["coam", "grate"] and absf(float(p.data.y) - y) < 0.3:
			var o := s.xf.affine_inverse() * (s.host.global_transform * p.xf.origin if s.host else p.xf.origin)
			if meets(r, {"x0": o.x - p.size.x * 0.5, "x1": o.x + p.size.x * 0.5, "z0": o.z - p.size.z * 0.5, "z1": o.z + p.size.z * 0.5}, 0.1):
				return Yard._no(s, Lang.t("Здесь уже есть люк"))
	var out := coaming(s, r, y)
	out.why = Lang.t("Грузовой люк, %s м на %s, сквозь все палубы до трюма. Сверху его кроет сетка") % [G.fmt(hz * 2.0), G.fmt(hx * 2.0)] if cargo else Lang.t("Людской люк с крышкой. Потом поставь в него лестницу: она сама достанет до нижнего настила")
	return out


## Прорубить уже поставленный люк: доски под ним и балки вокруг. Грузовой идёт и сквозь палубы ниже.
static func carve(s: Yard.Ship, d: Dictionary, size: Vector3, z: float) -> void:
	var r := {"x0": float(d.x) - size.x * 0.5, "x1": float(d.x) + size.x * 0.5, "z0": z - size.z * 0.5, "z1": z + size.z * 0.5, "crew": d.crew}
	var m := Yard.strips(s)
	var ys := Draft.levels(s)
	for y: float in ys:
		if absf(y - float(d.y)) > 0.1 and (d.crew or y > float(d.y) or y == ys[0] and y < 0.95):
			continue
		for p: Build.Piece in s.decks.duplicate():
			var at: Array = p.data.at
			if absf(float(p.data.y) - y) > 0.1 or int(p.data.strip) < 0 or float(at[1]) < float(r.x0) + 0.03 or float(at[0]) > float(r.x1) - 0.03:
				continue
			var i := Yard._segment(s, (float(at[0]) + float(at[1])) * 0.5)
			var j := int(p.data.strip)
			var zz: Array = p.data.get("zz", [-INF, INF])
			var left := around([r], at[0], at[1], edge(s, i, j, m, float(p.data.y)))
			if left.size() == 1 and left[0][2] == -INF and left[0][3] == INF and is_equal_approx(left[0][0], at[0]) and is_equal_approx(left[0][1], at[1]):
				continue
			var item := p.item
			Yard.drop(p, s.host)
			for c: Array in left:
				c[2] = maxf(float(c[2]), float(zz[0]))
				c[3] = minf(float(c[3]), float(zz[1]))
				if float(c[3]) - float(c[2]) < 0.05:
					continue
				var o := board(s, i, j, m, float(p.data.y), c)
				o.data.n = maxi(1, roundi(float(o.len) * float(o.wide) / 0.5 + 0.2))
				o.data.pegs = o.data.n
				_add(s, item, o.xf, o.size, o.data)
		for p: Build.Piece in s.masts.duplicate():
			var o := s.xf.affine_inverse() * (s.host.global_transform * p.xf if s.host else p.xf)
			if p.data.get("beam", "") != "cross" or absf(float(p.data.y) - y) > 0.4 or float(p.data.y) > y or o.origin.x + 0.1 < float(r.x0) + 0.02 or o.origin.x - 0.1 > float(r.x1) - 0.02:
				continue
			var a := o.origin.z - p.size.x * 0.5
			var b := o.origin.z + p.size.x * 0.5
			if b < float(r.z0) or a > float(r.z1):
				continue
			var d2 := p.data.duplicate(true)
			var item := p.item
			var sz := p.size
			Yard.drop(p, s.host)
			for c: Array in [[a, float(r.z0) - 0.05], [float(r.z1) + 0.05, b]]:
				if float(c[1]) - float(c[0]) > 0.35:
					_add(s, item, s.xf * Transform3D(o.basis, Vector3(o.origin.x, o.origin.y, (float(c[0]) + float(c[1])) * 0.5)), Vector3(float(c[1]) - float(c[0]), sz.y, sz.z), d2.duplicate(true))
	Yard.touch()


static func _add(s: Yard.Ship, item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> void:
	if s.host:
		s.host.attach(item, xf, size, data)
	else:
		G.build.add(item, xf, size, data)


## Лестница, что подносят к людскому люку сверху или снизу: встаёт в него сама, от нижнего настила до верхнего. Пусто - люка рядом нет.
static func hand_ladder(s: Yard.Ship, q: Vector3) -> Dictionary:
	var ys := Draft.levels(s)
	for p in s.other:
		if p.data.form != "coam" or not p.data.get("crew", true):
			continue
		var o := s.xf.affine_inverse() * (s.host.global_transform * p.xf.origin if s.host else p.xf.origin)
		if absf(q.x - o.x) > p.size.x * 0.5 + 0.7 or absf(q.z - o.z) > p.size.z * 0.5 + 0.7 or q.y > o.y + 1.2 or q.y < o.y - 2.8:
			continue
		var y := float(p.data.y)
		var low := 0.12
		for h: float in ys:
			if h < y - 0.6:
				low = maxf(low, h)
		var r := {"x0": o.x - p.size.x * 0.5, "x1": o.x + p.size.x * 0.5, "z0": o.z - p.size.z * 0.5, "z1": o.z + p.size.z * 0.5, "e": float(p.data.get("e", 1.0)), "way": "stairs" if p.size.x > CREW * 1.4 else "ladder"}
		var out := ladder(s, r, y, low)
		var at: Vector3 = (out.xf as Transform3D).origin
		var near: Array = s.host.parts if s.host else Array(G.build.structure.near(at, 1.2)).map(func(i: int) -> Build.Piece: return G.build.parts.get(i)).filter(func(k: Build.Piece) -> bool: return k != null)
		if near.any(func(k: Build.Piece) -> bool: return k.item == "ladder" and (s.host.global_transform * k.xf.origin if s.host else k.xf.origin).distance_to(at) < 0.9):
			return Yard._no(s, Lang.t("Лестница в этом люке уже стоит"))
		out.why = Lang.t("Лестница в люк: вниз %s м") % G.fmt(y - low)
		return out
	return {}


# --- что встаёт в проём


## Комингс с крышкой и поручнем вокруг людского люка. y - настил, край крышки с петлями - напротив верха лестницы.
## Под палубой вдоль проёма идут два бруса: на них опираются концы балок, которые он разрезал.
static func coaming(s: Yard.Ship, q: Dictionary, y: float) -> Dictionary:
	var size := Vector3(float(q.x1) - float(q.x0), 1.0, float(q.z1) - float(q.z0))
	var c := Vector3((float(q.x0) + float(q.x1)) * 0.5, Shaped.KEEL.x * 0.5 + y, (float(q.z0) + float(q.z1)) * 0.5)
	var run := [-INF, INF]
	for p in s.ribs:
		var x := float(p.data.x) + Shaped.RIB.x * 0.5 + 0.1
		if x < float(q.x0) - 0.06:
			run[0] = maxf(run[0], x)
		elif x > float(q.x1) + 0.06:
			run[1] = minf(run[1], x)
	var data := {"form": "coam", "keel": s.rid, "x": snappedf(c.x, 0.01), "y": snappedf(y, 0.01), "z": snappedf(c.z, 0.01), "crew": q.crew, "e": float(q.get("e", 1.0)), "open": true}
	if is_finite(run[0]) and is_finite(run[1]):
		data.run = [snappedf(float(run[0]) - c.x, 0.01), snappedf(float(run[1]) - c.x, 0.01)]
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, c), "size": size, "data": data, "cost": 3, "bad": ""}


## Решётка грузового люка: её снимают краном.
static func grating(s: Yard.Ship, q: Dictionary, y: float) -> Dictionary:
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3((float(q.x0) + float(q.x1)) * 0.5, Shaped.KEEL.x * 0.5 + y + RIM * 1.1 + 0.03, (float(q.z0) + float(q.z1)) * 0.5)), "size": Vector3(float(q.x1) - float(q.x0) + 0.06, 0.10, float(q.z1) - float(q.z0) + 0.06), "data": {"form": "grate", "keel": s.rid, "x": snappedf((float(q.x0) + float(q.x1)) * 0.5, 0.01), "y": y, "cargo": true}, "cost": 1, "bad": ""}


## Лестница в людской люк: от настила low до y. Приставная стоит круто у края, трап положе и с перилами.
static func ladder(s: Yard.Ship, q: Dictionary, y: float, low: float) -> Dictionary:
	var e := float(q.e)
	var c := (float(q.x0) + float(q.x1)) * 0.5
	var half := (float(q.x1) - float(q.x0)) * 0.5
	var head := Vector3(c + e * (half - 0.03), y + 0.06, 0.0)
	var foot := Vector3(c - e * (half - 0.12), low - 0.05, 0.0)
	var up := (head - foot).normalized()
	var z := (float(q.z0) + float(q.z1)) * 0.5
	var data := {"form": "steps", "nail": true, "of": s.rid, "part": "hatch", "tilt": snappedf(atan2(foot.x - head.x, head.y - foot.y), 0.001)}
	if q.way == "stairs":
		data.rails = true
	return {"xf": s.xf * Transform3D(Basis(Vector3.FORWARD, up, Vector3.FORWARD.cross(up)), (head + foot) * 0.5 + Vector3(0, Shaped.KEEL.x * 0.5, z)), "size": Vector3(0.56, head.distance_to(foot), 0.10), "data": data}


# --- вид


static func soup(s: Shaped.Soup, size: Vector3, d: Dictionary) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	s.mark("coam")
	for e: float in [-1.0, 1.0]:
		Shaped._beam(s, PackedVector3Array([Vector3(-hx - 0.06, RIM * 0.5, (hz + 0.03) * e), Vector3(hx + 0.06, RIM * 0.5, (hz + 0.03) * e)]), [Vector3(0, 0, 0.045), Vector3(0, 0, 0.045)], [Vector3(0, RIM * 0.6, 0), Vector3(0, RIM * 0.6, 0)], Shaped.SAPWOOD, 12.0)
		Shaped._beam(s, PackedVector3Array([Vector3((hx + 0.03) * e, RIM * 0.5, -hz), Vector3((hx + 0.03) * e, RIM * 0.5, hz)]), [Vector3(0.045, 0, 0), Vector3(0.045, 0, 0)], [Vector3(0, RIM * 0.6, 0), Vector3(0, RIM * 0.6, 0)], Shaped.SAPWOOD, 12.0)
	if d.has("run"):
		for e: float in [-1.0, 1.0]:
			Shaped._beam(s, PackedVector3Array([Vector3(float(d.run[0]), -Shaped.THICK - 0.09, (hz + 0.10) * e), Vector3(float(d.run[1]), -Shaped.THICK - 0.09, (hz + 0.10) * e)]), [Vector3(0, 0, 0.05), Vector3(0, 0, 0.05)], [Vector3(0, 0.09, 0), Vector3(0, 0.09, 0)], Shaped.SAPWOOD, 12.0)
	if not d.get("crew", true):
		return
	# Крышка на петлях у края, противоположного верху лестницы: открытая стоит стенкой вместо поручня.
	var back := -float(d.get("e", 1.0))
	var n := 3
	for i in n:
		s.mark("lid:%d" % i)
		var z := lerpf(-hz, hz, (i + 0.5) / n)
		var w := Vector3(0, 0, hz / n + 0.006)
		if d.get("open", true):
			var x := (hx + 0.10) * back
			var tall := minf(size.x * 0.96, 0.88)  # длинная крышка складная: откинутая палубу не заслоняет
			if i == 0:
				for h: float in [0.24, 0.72]:
					var o := Vector3(x + (0.10 * h + 0.045) * back, RIM + tall * h, 0)
					Shaped._beam(s, PackedVector3Array([o + Vector3(0, 0, -hz * 0.9), o + Vector3(0, 0, hz * 0.9)]), [Vector3(0.018, 0, 0), Vector3(0.018, 0, 0)], [Vector3(0, 0.045, 0), Vector3(0, 0.045, 0)], Shaped.DARK, 12.0)
			Shaped._beam(s, PackedVector3Array([Vector3(x, RIM, z), Vector3(x + 0.10 * back, RIM + tall, z)]), [w, w], [Vector3(0.024, 0, 0), Vector3(0.024, 0, 0)], Shaped.BOARD * (0.94 + 0.05 * i), 12.0)
		else:
			Shaped._beam(s, PackedVector3Array([Vector3(-hx, RIM * 1.25, z), Vector3(hx, RIM * 1.25, z)]), [w, w], [Vector3(0, 0.024, 0), Vector3(0, 0.024, 0)], Shaped.BOARD * (0.94 + 0.05 * i), 12.0)
	s.mark("post")
	var ends := [Vector3(hx * back, 0, hz + 0.05), Vector3(-hx * back, 0, hz + 0.05), Vector3(hx * back, 0, -hz - 0.05), Vector3(-hx * back, 0, -hz - 0.05)]
	for p: Vector3 in ends:
		Shaped._beam(s, PackedVector3Array([p, p + Vector3(0, RAIL, 0)]), [Vector3(0.028, 0, 0), Vector3(0.028, 0, 0)], [Vector3(0, 0, 0.028), Vector3(0, 0, 0.028)], Shaped.SAPWOOD, 12.0)
	s.mark("hand")
	for q: Array in [[ends[0], ends[1]], [ends[2], ends[3]], [ends[0], ends[2]]]:
		for h: float in [RAIL, RAIL * 0.52]:
			var a: Vector3 = (q[0] as Vector3) + Vector3(0, h, 0)
			var b: Vector3 = (q[1] as Vector3) + Vector3(0, h, 0)
			var side := Vector3(0, 0, 0.026) if absf(a.x - b.x) > 0.1 else Vector3(0.026, 0, 0)
			Shaped._beam(s, PackedVector3Array([a, b]), [side, side], [Vector3(0, 0.022, 0), Vector3(0, 0.022, 0)], Shaped.SAPWOOD if h > 0.6 else Shaped.BOARD, 12.0)


static func shapes(size: Vector3, d: Dictionary) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	if not d.get("crew", true):
		return out
	var back := -float(d.get("e", 1.0))
	if not d.get("open", true):
		out.append(Shaped._hull_of(Vector3(-hx, RIM * 1.25, 0), Vector3(hx, RIM * 1.25, 0), Vector3(0, 0.03, 0), Vector3(0, 0, hz)))
	for e: float in [-1.0, 1.0]:
		out.append(Shaped._hull_of(Vector3(-hx, 0.45, (hz + 0.05) * e), Vector3(hx, 0.45, (hz + 0.05) * e), Vector3(0, 0.47, 0), Vector3(0, 0, 0.03)))
	out.append(Shaped._hull_of(Vector3((hx + 0.08) * back, 0.45, -hz), Vector3((hx + 0.08) * back, 0.45, hz), Vector3(0, 0.47, 0), Vector3(0.03, 0, 0)))
	return out


## Наклонная лестница в осях детали: две тетивы, ступени и, если велено, поручни. Ступени лежат ровно, как бы круто она ни стояла.
static func steps(s: Shaped.Soup, size: Vector3, d: Dictionary, tilt: float) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	s.mark("string")
	for e: float in [-1.0, 1.0]:
		Shaped._beam(s, PackedVector3Array([Vector3(hx * e, -hy, 0), Vector3(hx * e, hy, 0)]), [Vector3(0.026, 0, 0), Vector3(0.026, 0, 0)], [Vector3(0, 0, 0.055), Vector3(0, 0, 0.055)], Shaped.SAPWOOD, 12.0)
	var n := maxi(2, roundi(size.y / 0.27))
	var flat := Vector3(0, -sin(tilt), cos(tilt))  # вглубь ступени, по горизонту
	for i in n:
		s.mark("tread:%d" % i)
		var y := -hy + (i + 0.6) * size.y / n
		Shaped._beam(s, PackedVector3Array([Vector3(-hx, y, 0), Vector3(hx, y, 0)]), [flat * 0.085, flat * 0.085], [flat.cross(Vector3.RIGHT) * 0.018, flat.cross(Vector3.RIGHT) * 0.018], Shaped.BOARD * (0.94 + 0.04 * (i % 3)), 12.0)
	if not d.get("rails", false):
		return
	for e: float in [-1.0, 1.0]:
		s.mark("hand:%d" % int(e))
		var x := (hx + 0.02) * e
		var up := Vector3(0, cos(tilt), sin(tilt)) * 0.80  # поручень прямо над тетивой
		var a := Vector3(x, -hy + 0.18, 0)
		var b := Vector3(x, hy - 0.10, 0)
		Shaped._beam(s, PackedVector3Array([a + up, b + up]), [Vector3(0.026, 0, 0), Vector3(0.026, 0, 0)], [Vector3(0, 0, 0.026), Vector3(0, 0, 0.026)], Shaped.SAPWOOD, 12.0)
		for k: float in [0.04, 0.5, 0.96]:
			var p := a.lerp(b, k)
			Shaped._beam(s, PackedVector3Array([p, p + up]), [Vector3(0.022, 0, 0), Vector3(0.022, 0, 0)], [Vector3(0, 0, 0.022), Vector3(0, 0, 0.022)], Shaped.BOARD, 12.0)


# --- крышки


## Людские люки судна: с откинутыми крышками или с закрытыми.
static func lids(v: Vehicle, open: bool) -> Array[Build.Piece]:
	return v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "coam" and p.data.get("crew", true) and p.data.get("open", true) == open)


static func turn(p: Build.Piece, v: Vehicle, open: bool) -> void:
	var d: Dictionary = p.data.duplicate(true)
	d.open = open
	Yard.replace(p, v, d)
	Yard.touch()


## Очередную крышку закрыть или откинуть. false - все уже так и стоят.
static func turn_one(v: Vehicle, shut: bool) -> bool:
	var list := lids(v, shut)
	if list.is_empty():
		return false
	G.snd.at("door_close" if shut else "door_open", v.global_transform * list[0].xf.origin)
	turn(list[0], v, not shut)
	return true


## Все разом. Возвращает, сколько повернули.
static func batten(v: Vehicle, shut: bool) -> int:
	var list := lids(v, shut)
	for p in list:
		turn(p, v, not shut)
	return list.size()


## Вес решётки по размеру: люк в рост человека - 24 кг, лодочная рыбина - около девяти.
static func heft(size: Vector3) -> float:
	return snappedf(24.0 * size.x * size.z / 1.68, 0.1)


## Лёгкая решётка: рыбина на дне лодки. Её поднимают руками, и держит она только ноги.
static func light(d: Dictionary, size: Vector3) -> bool:
	return d.get("form", "") == "grate" and not d.has("sump") and (d.get("light", false) or size.y < 0.06 and size.x < 0.7)
