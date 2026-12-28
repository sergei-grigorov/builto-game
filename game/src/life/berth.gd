class_name Berth
## Жизнь команды под палубой: гамаки между брусьями набора, лежанки, столы с мисками и каюты, куда матросам хода нет.

const HANG := 1.28  # на какой высоте висит гамак над палубой
const BODY := 0.34
const DAY_MEAL := 14.0  # сколько едят, с

static var _was: Dictionary = {}  # судно -> [правка, настилы]


# --- устройство судна


## Настилы судна снизу вверх: {y, above, wide: {клетка вдоль: [x0, x1]}, walls: [z], guns}.
static func levels(v: Vehicle) -> Array:
	if not is_instance_valid(v):
		return []  # судно ушло или погибло, пока груз был в пути
	var was: Array = _was.get(v.get_instance_id(), [])
	if not was.is_empty() and int(was[0]) == v.deck_rev:
		return was[1]
	var out := _levels(v.parts)
	if _was.size() > 48:
		_was.clear()
	_was[v.get_instance_id()] = [v.deck_rev, out]
	return out


## Настилы нового судна уже обмерены в рабочем потоке: [при какой правке, настилы].
static func know(v: Vehicle, floors: Array) -> void:
	if not _was.has(v.get_instance_id()):
		_was[v.get_instance_id()] = floors


## То же по одному списку деталей в осях судна: годится и для чертежа, которого в мире ещё нет.
static func _levels(parts: Array) -> Array:
	var by := {}
	for p: Build.Piece in parts:
		var form: String = p.data.get("form", "")
		if form != "deck" and not (form == "" and p.fix == "" and p.item in ["plank", "plank_dark"] and p.xf.basis.y.y > 0.95):
			continue
		var pts := PackedVector3Array()
		var e: Array = p.data.get("e", [])
		for i in e.size() / 3:
			pts.append(p.xf * Vector3(e[i * 3], e[i * 3 + 1], e[i * 3 + 2]))
		if pts.is_empty():
			var h := p.size * 0.5
			for q: Vector3 in [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]:
				pts.append(p.xf * q)
		var y := p.xf.origin.y
		var key := roundi(y / 0.35)
		for k: int in [key, key - 1, key + 1]:
			if by.has(k) and absf(float(by[k].y) - y) < 0.45:
				key = k
				break
		if not by.has(key):
			by[key] = {"y": y, "n": 0, "wide": {}, "walls": [], "guns": 0, "above": 1e9}
		var l: Dictionary = by[key]
		l.n = int(l.n) + 1
		l.y = maxf(float(l.y), y)
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for q in pts:
			lo = lo.min(q)
			hi = hi.max(q)
		for c in range(floori(lo.z / 0.25), ceili(hi.z / 0.25)):
			var w: Array = l.wide.get(c, [0.0, 0.0])
			l.wide[c] = [minf(w[0], lo.x), maxf(w[1], hi.x)]
	var out: Array = by.values().filter(func(l: Dictionary) -> bool: return int(l.n) >= 5)
	if out.is_empty():
		out = by.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.y) < float(b.y))
	for i in out.size():
		out[i].y = float(out[i].y) + Shaped.THICK * 0.5
		if i > 0:
			out[i - 1].above = float(out[i].y) - Shaped.THICK
	# Перегородки, пушки, стоячие доски и комингсы отбираем одним проходом: на каждый настил по всем деталям - рывок у большого корабля.
	var bulks: Array[Build.Piece] = []
	var guns: Array[Build.Piece] = []
	var upright: Array[Build.Piece] = []
	var coams: Array[Build.Piece] = []
	for p: Build.Piece in parts:
		var form: String = p.data.get("form", "")
		if form == "bulk":
			bulks.append(p)
		elif p.item == "cannon":
			guns.append(p)
		elif form == "" and p.fix == "" and p.item in ["plank", "plank_dark"] and absf(p.xf.basis.y.z) > 0.9:
			upright.append(p)
		if form == "coam":
			coams.append(p)
	for l: Dictionary in out:
		var rows := {}
		for p in bulks:
			var o := p.xf.origin
			if o.y - p.size.y * 0.5 < float(l.y) + 0.8 and o.y + p.size.y * 0.5 > float(l.y) + 0.8:
				l.walls.append(o.z)
		for p in guns:
			if absf(p.xf.origin.y - float(l.y) - 0.5) < 1.0:
				l.guns = int(l.guns) + 1
		for p in upright:
			var o := p.xf.origin
			if o.y > float(l.y) + 0.2 and o.y < float(l.y) + 2.4:
				var k := roundi(o.z / 0.2)
				rows[k] = float(rows.get(k, 0.0)) + p.size.z
		for k: int in rows:
			if rows[k] > 0.9:
				l.walls.append(k * 0.2)
		l.walls.sort()
		# Проёмы люков: [x0, x1, z0, z1]. Их обходят.
		l.pits = []
		l.holes = []  # и проёмы палубы над головой: под ними лампу не вешают
		for p in coams:
			var o := p.xf.origin
			var hole := [o.x - p.size.z * 0.5, o.x + p.size.z * 0.5, o.z - p.size.x * 0.5, o.z + p.size.x * 0.5]
			if absf(o.y - float(l.y)) < 0.5:
				l.pits.append(hole)
			elif o.y > float(l.y) + 1.4 and o.y < float(l.y) + 3.1:
				l.holes.append(hole)
	return out


static func level_at(v: Vehicle, y: float) -> Dictionary:
	# Настил под этой точкой: гамак висит высоко, но относится к своей палубе.
	var best := {}
	for l: Dictionary in levels(v):
		if best.is_empty() or float(l.y) <= y + 0.35:
			best = l
	return best


## Полуширина настила на отрезке вдоль судна: [слева, справа].
static func breadth(l: Dictionary, z0: float, z1: float) -> Array:
	var x0 := -1e9
	var x1 := 1e9
	for c in range(floori(z0 / 0.25), ceili(z1 / 0.25)):
		var w: Array = l.wide.get(c, [0.0, 0.0])
		x0 = maxf(x0, w[0])
		x1 = minf(x1, w[1])
	return [x0, x1]


## Помещение между переборками: [от, до] вдоль судна.
static func room(l: Dictionary, z: float) -> Array:
	var a := -1e9
	var b := 1e9
	for w: float in l.walls:
		if w <= z:
			a = maxf(a, w)
		else:
			b = minf(b, w)
	if a < -1e8 and b > 1e8:
		return [z - 1.7, z + 1.7]  # переборок нет: угол вокруг кровати
	return [a, b]


# --- каюты


static func beds(v: Vehicle) -> Array:
	return _fixed(v).beds


static var _fix: Dictionary = {}


## Кровати, трапы и решётки люков: их ищут каждый кадр, а меняются они, только когда судно перестраивают.
static func _fixed(v: Vehicle) -> Dictionary:
	var id := v.get_instance_id()
	var was: Array = _fix.get(id, [])
	if not was.is_empty() and int(was[0]) == v.deck_rev:
		return was[1]
	var out := {"beds": [], "ladders": [], "ways": [], "benches": []}
	for p in v.parts:
		if p.data.get("form", "") == "thwart":
			out.benches.append(p)
		elif p.item == "bed":
			out.beds.append(p)
		elif p.item == "ladder":
			out.ladders.append(p)
			out.ways.append(p)
		elif p.data.get("form", "") == "grate" and not p.data.has("sump"):
			out.ways.append(p)
	if _fix.size() > 12:
		_fix.clear()
	_fix[id] = [v.deck_rev, out]
	return out


## Игрок поспал здесь - это его каюта. Прежняя на этом судне освобождается.
static func claim(q: Build.Piece) -> void:
	if q == null or q.v == null or q.item != "bed":
		return
	for p: Build.Piece in beds(q.v):
		if p.data.get("own", "") == "me" and not is_same(p.data, q.data):
			p.data.erase("own")
	if q.data.get("own", "") != "me":
		q.data.own = "me"
		G.say(Lang.t("Теперь это твоя каюта: команда сюда не заходит"), "ok")


## Кровать капитана: первая свободная от игрока.
static func cap_bed(v: Vehicle) -> Build.Piece:
	var free: Build.Piece = null
	for p: Build.Piece in beds(v):
		if p.data.get("own", "") == "cap":
			return p
		if p.data.get("own", "") == "" and free == null:
			free = p
	if free:
		free.data.own = "cap"
	return free


## Чужая каюта: матросу сюда нельзя.
static func private(v: Vehicle, at: Vector3) -> bool:
	var l := level_at(v, at.y)
	for p: Build.Piece in beds(v):
		if p.data.get("own", "") == "" or not is_same(level_at(v, p.xf.origin.y), l):
			continue
		var r := room(l, p.xf.origin.z)
		if at.z > float(r[0]) - 0.1 and at.z < float(r[1]) + 0.1:
			return true
	return false


# --- где жить


## Настил для команды: под палубой, но над трюмом, лучше всего с пушками. Нет такого - нос или корма трюма.
static func quarters(v: Vehicle) -> Dictionary:
	return _quarters(levels(v))


static func _quarters(all: Array) -> Dictionary:
	var best := {}
	var bs := -1e9
	for i in all.size():
		var l: Dictionary = all[i]
		var tall := float(l.above) - float(l.y)
		if tall < 1.35 or tall > 4.5:
			continue
		var under := 0
		for k: int in l.wide:
			under += 1 if all.any(func(o: Dictionary) -> bool: return float(o.y) > float(l.y) + 1.2 and o.wide.has(k)) else 0
		if under < 10:
			continue
		var c := under * 0.1 + (4.0 if int(l.guns) > 0 else 0.0) + (3.0 if i > 0 else 0.0)
		if c > bs:
			bs = c
			best = l
	return best


## Вся обстановка на столько людей: гамаки, лежанки и столы. Зависит только от самого судна, поэтому не скачет.
static func plan(v: Vehicle, n: int) -> Dictionary:
	var key := "%d:%d" % [v.get_instance_id(), n]
	var was: Array = _plans.get(key, [])
	if not was.is_empty() and int(was[0]) == v.deck_rev:
		return was[1]
	var out := _settled(v, n)
	if _plans.size() > 16:
		_plans.clear()
	_plans[key] = [v.deck_rev, out]
	return out


static var _plans: Dictionary = {}
static var _seats: Dictionary = {}


## Судно, что вышло с верфи обжитым, помнит свои места: гамаки и столы висят и стоят там же, сколько бы ни было людей.
static func _settled(v: Vehicle, n: int) -> Dictionary:
	var home := {}
	for p in v.parts:
		if p.data.has("home"):
			home = p.data.home
	if home.is_empty() or n <= 0:
		return _plan(v, v.parts, levels(v), n)
	var out := {"beds": [], "tables": []}
	for q: Array in home.b:
		if q.size() < 6:
			out.beds.append({"kind": "bedroll", "xf": Transform3D(Basis.IDENTITY, Vector3(q[0], q[1], q[2])), "row": 0.0})
			continue
		out.beds.append({"kind": "hammock", "xf": Transform3D(Basis.IDENTITY, Vector3(q[0], q[1], q[2])), "ends": [q[3], q[4], q[5]], "row": 0.0})
	for q: Array in home.t:
		out.tables.append({"at": Vector3(q[0], q[1], q[2]), "side": float(q[3]), "both": bool(q[4]), "c": 0.0})
	if n > out.beds.size():
		# Людей больше, чем гамаков: остальным ищут место рядом.
		for b: Dictionary in _plan(v, v.parts, levels(v), n + 8).beds:
			var o: Vector3 = b.xf.origin
			if out.beds.size() < n and not (out.beds as Array).any(func(e: Dictionary) -> bool: return absf(e.xf.origin.x - o.x) < 0.7 and absf(e.xf.origin.z - o.z) < 2.2) and not (out.tables as Array).any(func(e: Dictionary) -> bool: return Vector2(e.at.x - o.x, e.at.z - o.z).length() < 1.3):
				out.beds.append(b)
	return out


## v - пусто, когда размечают чертёж: пушки тогда считают откатившимися на полный ход, а проёмы люков обходят с запасом.
static func _plan(v: Vehicle, parts: Array, all: Array, n: int, hang := true, till := 1e9) -> Dictionary:
	var out := {"beds": [], "tables": []}
	var l := _quarters(all)
	if l.is_empty() or n <= 0:
		return out
	var y := float(l.y)
	var tall := float(l.above) - y
	var shun := []
	var ribs: Array[float] = []
	var cross: Array[float] = []
	var posts := []
	for p: Build.Piece in parts:
		var o := p.xf.origin
		if p.data.get("form", "") == "rib":
			ribs.append(o.z)
		elif p.data.get("beam", "") == "cross" and absf(o.y - float(l.above)) < 0.5:
			cross.append(o.z)
		elif p.data.get("beam", "") == "post" and o.y + p.size.x * 0.5 > y + 1.5:
			posts.append(o)
		elif p.item == "mast":
			shun.append([Vector2(o.x, o.z), 0.35])
		elif absf(o.y - y - 0.5) < 1.1 and not p.data.has("berth"):
			if p.item == "cannon":
				# Пушку у люка закатывают внутрь: держим свободным и место у борта, и то, куда она откатится.
				var q := v.battery.slot_of(p) if v else {"plan": true}
				if q.is_empty():
					shun.append([Vector2(o.x, o.z), -1.0])
				else:
					var f := Battery.flat(p)
					for k: float in [0.0, float(p.data.get("roll", v.battery._reach(q))) if v else 0.95]:
						var a := f * Vector3(0, 0, k)
						shun.append([Vector2(a.x, a.z), -1.0])
			elif p.data.get("form", "") == "galley" or p.fix in ["helm", "table", "bed", "ladder", "pump", "chest", "barrel", "bench", "sit", "workbench"]:
				shun.append([Vector2(o.x, o.z), maxf(p.size.x, p.size.z) * 0.5 + 0.25, p.fix != "ladder" and p.data.get("form", "") != "galley"])
	var clear := func(a: Vector2, r: float, guns: bool) -> bool:
		for s: Array in shun:
			var d := float(s[1])
			if v == null and not guns and s.size() > 2 and s[2]:
				continue  # гамак на судне с верфи висит выше стола и бочки
			if d < 0.0:
				d = 0.8 if guns else -1e9
			if a.distance_to(s[0]) < d + r:
				return false
		for q: Array in l.pits if v == null else []:
			var near := Vector2(clampf(a.x, q[0], q[1]), clampf(a.y, q[2], q[3]))
			if absf(near.x - a.x) < r * 0.6 + 0.12 and absf(near.y - a.y) < (r if guns else 1.0) + 0.45:
				return false
		return true
	var roofed := func(x: float, z0: float, z1: float) -> bool:
		# Не под открытым небом: над этим местом должна лежать палуба.
		for z: float in [z0, (z0 + z1) * 0.5, z1]:
			var hit := false
			for o: Dictionary in all:
				if float(o.y) > y + 1.2:
					var w: Array = o.wide.get(floori(z / 0.25), [0.0, 0.0])
					hit = hit or x > float(w[0]) - 0.2 and x < float(w[1]) + 0.2 and float(w[1]) - float(w[0]) > 0.5
			if not hit:
				return false
		return true
	var free := func(z0: float, z1: float) -> bool:
		for w: float in l.walls:
			if w > z0 - 0.35 and w < z1 + 0.35:
				return false
		return z1 < till - 0.2 and (v == null or not private(v, Vector3(0, y, z0)) and not private(v, Vector3(0, y, z1)))
	# Столы ставят первыми: у борта, проход остаётся.
	var z := float((l.wide.keys() as Array).min()) * 0.25 + 1.0
	var end := float((l.wide.keys() as Array).max()) * 0.25 - 1.0
	var spots := []
	while z < end:
		var w := breadth(l, z - 0.8, z + 0.8)
		for side: float in [-1.0, 1.0]:
			var half := (float(w[1]) if side > 0.0 else -float(w[0])) - 0.12
			var both := half > 2.35
			var x := 0.95 + 0.62 + clampf(half - 2.35, 0.0, 0.16) if both else half - 0.42  # лавка у прохода не заходит за край грузового люка
			if x < 0.75:
				continue
			var at := Vector2(x * side, z)
			if free.call(z - 0.8, z + 0.8) and roofed.call(at.x, z - 0.8, z + 0.8) and clear.call(at, 0.75, true):
				spots.append({"at": Vector3(at.x, y, z), "side": side, "both": both, "c": absf(z)})
		z += 0.5
	spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.c) < float(b.c))
	var want := ceili(n / 6.0) if till > 1e8 else 1  # в носовом кубрике один стол, остальное место - под койки
	for s: Dictionary in spots:
		if out.tables.size() >= want:
			break
		if (out.tables as Array).any(func(o: Dictionary) -> bool: return (o.at as Vector3).distance_to(s.at) < 2.0):
			continue
		out.tables.append(s)
	for s: Dictionary in out.tables:
		shun.append([Vector2(s.at.x, s.at.z), 0.9, true])
	# Гамаки: от бруса до бруса вдоль судна, рядами от борта к проходу.
	ribs.sort()
	cross.sort()
	if hang and v == null and tall >= 1.9:
		_rows(out.beds, l, all, y, tall, func(c: Vector2) -> bool: return clear.call(c, 0.42, false) and free.call(c.y - 1.15, c.y + 1.15) and roofed.call(c.x, c.y - 1.15, c.y + 1.15))
	elif hang and tall >= 1.55:
		var high := y + minf(HANG, tall - 0.62)
		for beams: bool in [true, false]:
			var at: Array[float] = cross if beams else ribs
			var i := 0
			while i < at.size():
				var j := i + 1
				while j < at.size() and at[j] - at[i] < 2.05:
					j += 1
				if j >= at.size():
					break
				var z0 := at[i]
				var z1 := at[j]
				i = j
				if z1 - z0 > 3.6 or not free.call(z0, z1):
					continue
				var w := breadth(l, z0, z1)
				for side: float in [-1.0, 1.0]:
					var half := float(w[1]) if side > 0.0 else -float(w[0])
					var x := half - 0.50
					var first := true
					while x > 0.62 and (beams or first):
						var c := Vector2(x * side, (z0 + z1) * 0.5)
						if clear.call(c, 0.42, false) and roofed.call(c.x, z0, z1) and not (out.beds as Array).any(func(o: Dictionary) -> bool: return absf(o.xf.origin.x - c.x) < 0.7 and absf(o.xf.origin.z - c.y) < 2.2):
							# Концы: к бимсу над головой или к шпангоуту у борта.
							var top := minf(float(l.above) - 0.10, high + 0.75)
							var ex := 0.0 if beams else (half - 0.08 - x) * side
							out.beds.append({"kind": "hammock", "xf": Transform3D(Basis.IDENTITY, Vector3(c.x, high, c.y)), "ends": [ex, top - high, (z1 - z0) * 0.5], "row": half - x})
						first = false
						x -= 0.82
	out.beds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.row) * 3.0 + absf(a.xf.origin.z) * 0.2 < float(b.row) * 3.0 + absf(b.xf.origin.z) * 0.2)
	if out.beds.size() > n:
		out.beds.resize(n)
	# Кому не хватило брусьев - лежанка на палубе у борта.
	z = float((l.wide.keys() as Array).min()) * 0.25 + 1.2
	while z < end and out.beds.size() < n:
		var w := breadth(l, z - 0.95, z + 0.95)
		for side: float in [-1.0, 1.0]:
			var x := (float(w[1]) if side > 0.0 else -float(w[0])) - 0.55
			if out.beds.size() < n and x > 0.6 and free.call(z - 0.9, z + 0.9) and roofed.call(x * side, z - 0.9, z + 0.9) and clear.call(Vector2(x * side, z), 0.6, true):
				out.beds.append({"kind": "bedroll", "xf": Transform3D(Basis.IDENTITY, Vector3(x * side, y + 0.07, z)), "row": 9.0})
		z += 2.0
	return out


## Гамаки судна с верфи: рядами от борта к проходу, подвешены к палубе на рымах, выше пушек и столов - днём под ними ходят и работают.
static func _rows(beds: Array, l: Dictionary, all: Array, y: float, tall: float, fits: Callable) -> void:
	var up: Dictionary = {}
	for o: Dictionary in all:
		if up.is_empty() and float(o.y) > y + 1.2:
			up = o
	var high := y + minf(1.62, tall - 0.55)
	var z := float((l.wide.keys() as Array).min()) * 0.25 + 1.5
	var end := float((l.wide.keys() as Array).max()) * 0.25 - 1.3
	while z < end:
		var w := breadth(l, z - 1.1, z + 1.1)
		var o := breadth(up, z - 1.1, z + 1.1)  # борт к палубе расходится или сходится
		for side: float in [-1.0, 1.0]:
			var half := lerpf(absf(float(w[1 if side > 0.0 else 0])), absf(float(o[1 if side > 0.0 else 0])), 0.55)
			var x := half - 0.52
			while x > 0.75:
				var c := Vector2(x * side, z)
				if fits.call(c) and not beds.any(func(b: Dictionary) -> bool: return absf(b.xf.origin.x - c.x) < 0.74 and absf(b.xf.origin.z - c.y) < 2.3):
					beds.append({"kind": "hammock", "xf": Transform3D(Basis.IDENTITY, Vector3(c.x, high, c.y)), "ends": [0.0, float(l.above) - 0.06 - high, 1.14], "row": half - x})
				x -= 0.80
		z += 0.1


static func _built(v: Vehicle, key: String) -> Build.Piece:
	var id := v.get_instance_id()
	var was: Array = _made.get(id, [])
	if was.is_empty() or int(was[0]) != v.parts.size():
		var all := {}
		for p in v.parts:
			if p.data.has("berth"):
				all[p.data.berth] = p
		if _made.size() > 12:
			_made.clear()
		was = [v.parts.size(), all]
		_made[id] = was
	return (was[1] as Dictionary).get(key)


static var _made: Dictionary = {}


## Постель, что игрок повесил или постелил сам, достаётся тому, кому ещё не на чем спать. true - нашлась.
static func _adopt(v: Vehicle, key: String) -> bool:
	for p in v.parts:
		if p.item in ["hammock", "bedroll"] and not p.data.has("berth") and not p.data.has("own") and not private(v, p.xf.origin):
			p.data.berth = key
			_made.erase(v.get_instance_id())
			return true
	return false


## Чего ещё нет: {key, title, need, put}. Пусто - всё обжито.
static func missing(v: Vehicle, n: int) -> Dictionary:
	var p := plan(v, n)
	for i in p.beds.size():
		var b: Dictionary = p.beds[i]
		if _built(v, "b%d" % i) == null and not _adopt(v, "b%d" % i):
			return {"title": Lang.t("вешает гамак") if b.kind == "hammock" else Lang.t("стелет лежанку"), "at": b.xf.origin, "need": {}, "put": func() -> void:
				if not is_instance_valid(v):
					return
				var data := {"berth": "b%d" % i}
				if b.has("ends"):
					data.ends = b.ends
				v.attach(b.kind, v.global_transform * (b.xf as Transform3D), Items.get_def(b.kind).part.size, data)}
	for i in p.tables.size():
		var t: Dictionary = p.tables[i]
		if _built(v, "t%d" % i) == null:
			return {"title": Lang.t("сколачивает стол"), "at": t.at, "need": {"plank": 6}, "put": func() -> void:
				if not is_instance_valid(v):
					return
				var b := Basis(Vector3.UP, PI * 0.5)
				var s: Vector3 = Items.get_def("table").part.size
				v.attach("table", v.global_transform * Transform3D(b, t.at + Vector3(0, s.y * 0.5, 0)), s, {"berth": "t%d" % i})
				var h: Vector3 = Items.get_def("bench").part.size
				for e: float in [-1.0, 1.0] if t.both else [-float(t.side)]:
					v.attach("bench", v.global_transform * Transform3D(b, t.at + Vector3(e * 0.64, h.y * 0.5, 0)), h, {"berth": "c%d" % i})}
	return {}


## Место за столом: {at, yaw, bowl}. Пусто - столов нет.
static func seat(v: Vehicle, k: int, n: int) -> Dictionary:
	var key := "%d:%d" % [v.get_instance_id(), n]
	var was: Array = _seats.get(key, [])
	if was.is_empty() or int(was[0]) != v.parts.size():
		if _seats.size() > 16:
			_seats.clear()
		was = [v.parts.size(), _all_seats(v, n)]
		_seats[key] = was
	var all: Array = was[1]
	return all[k % all.size()] if not all.is_empty() else {}


static func _all_seats(v: Vehicle, n: int) -> Array:
	var p := plan(v, n)
	var all := []
	for i in p.tables.size():
		if _built(v, "t%d" % i) == null:
			continue
		var t: Dictionary = p.tables[i]
		for e: float in [-1.0, 1.0] if t.both else [-float(t.side)]:
			for z: float in [0.0, -0.45, 0.45]:
				# Сидят на лавке лицом к столу.
				all.append({"at": t.at + Vector3(e * 0.66, 0.30, z), "yaw": PI * 0.5 * e, "bowl": t.at + Vector3(e * 0.22, 0.77, z)})
	# Стол и сиденья, что поставил игрок, тоже годятся.
	var tops := v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "table" and not p.data.has("berth") and not p.data.get("cabin", false) and not private(v, p.xf.origin))
	for c: Build.Piece in v.parts if not tops.is_empty() else []:
		if not c.item in ["chair", "bench"] or c.data.has("berth") or c.data.get("cabin", false):
			continue
		for t: Build.Piece in tops:
			var d := t.xf.origin - c.xf.origin
			if absf(d.y) < 0.6 and Vector2(d.x, d.z).length() < 1.25:
				var to := Vector3(d.x, 0, d.z).normalized()
				var floor_ := t.xf.origin.y - t.size.y * 0.5
				all.append({"at": Vector3(c.xf.origin.x, floor_ + 0.30, c.xf.origin.z), "yaw": atan2(-to.x, -to.z), "bowl": Vector3(t.xf.origin.x, floor_ + 0.77, t.xf.origin.z) - to * 0.22})
				break
	return all


## Где спит: капитан - в каюте, остальные - по гамакам.
static func bunk(v: Vehicle, k: int, n: int, captain: bool) -> Dictionary:
	if captain:
		var b := cap_bed(v)
		if b:
			return {"at": b.xf.origin + Vector3(0, b.size.y * 0.5 - 0.06, 0), "yaw": b.xf.basis.get_euler().y}
	var p := _built(v, "b%d" % k)
	if p == null and k < n:
		# Гамаков ещё не повесили или они на берегу: спят на досках там, где им висеть, а не стоят всю ночь.
		var beds: Array = plan(v, n).beds
		if k < beds.size():
			var o: Vector3 = (beds[k].xf as Transform3D).origin
			return {"at": Vector3(o.x, float(level_at(v, o.y).get("y", o.y)) + 0.02, o.z), "yaw": (beds[k].xf as Transform3D).basis.get_euler().y}
		return nook(v, k - beds.size())
	if p == null or k >= n:
		return {}
	return {"at": p.xf.origin + Vector3(0, -0.10 if p.fix == "sling" else 0.02, 0), "yaw": p.xf.basis.get_euler().y}


static var _nooks: Dictionary = {}  # судно -> [его rev, места]


## На малом судне ни подпалубы, ни гамаков: спят на досках у бортов, в стороне от мачты, штурвала и люков. k - которое место.
static func nook(v: Vehicle, k: int) -> Dictionary:
	var was: Array = _nooks.get(v.get_instance_id(), [])
	if was.is_empty() or int(was[0]) != v.rev:
		if _nooks.size() > 16:
			_nooks.clear()
		was = [v.rev, _nook(v)]
		_nooks[v.get_instance_id()] = was
	return was[1][k] if k < was[1].size() else {}


static func _nook(v: Vehicle) -> Array:
	var out := []
	var l := {}
	for o: Dictionary in levels(v):
		if l.is_empty() or o.wide.size() > l.wide.size():
			l = o
	if l.is_empty() or l.wide.is_empty():
		return out
	var y := float(l.y)
	var shun := []
	for p in v.parts:
		var o := p.xf.origin
		if p.item == "mast" or absf(o.y - y - 0.5) < 1.1 and (p.data.get("form", "") in ["galley", "grate"] or p.fix in ["helm", "table", "bed", "ladder", "pump", "chest", "barrel", "bench", "sit", "workbench", "lashed", "cannon"] or p.item == "cannon"):
			shun.append([Vector2(o.x, o.z), 0.35 if p.item == "mast" else maxf(p.size.x, p.size.z) * 0.5 + 0.1])
	var z := float((l.wide.keys() as Array).min()) * 0.25 + 1.0
	var end := float((l.wide.keys() as Array).max()) * 0.25 - 1.0
	while z < end:
		var w := breadth(l, z - 0.9, z + 0.9)
		for side: float in [-1.0, 1.0]:
			var x := ((float(w[1]) if side > 0.0 else -float(w[0])) - 0.42) * side
			if x * side < 0.3 or (l.walls as Array).any(func(q: float) -> bool: return absf(q - z) < 1.0):
				continue
			# Ложится вдоль борта: ни ногами, ни головой ни во что.
			var free := shun.all(func(q: Array) -> bool: return Vector2(x, clampf((q[0] as Vector2).y, z - 0.9, z + 0.9)).distance_to(q[0]) > float(q[1]) + 0.25)
			if free and out.all(func(q: Dictionary) -> bool: return absf(q.at.x - x) > 0.65 or absf(q.at.z - z) > 1.9):
				out.append({"at": Vector3(x, y + 0.02, z), "yaw": 0.0})
		z += 0.25
	return out


# --- ходьба по судну


## Дорога по судну: вдоль прохода, между настилами - по трапу, чужие каюты - верхом, проёмы люков - стороной.
static func way(v: Vehicle, a: Vector3, b: Vector3) -> Array:
	var off := _off_rungs(v, a, b)
	if off != Vector3.INF:
		return [off] + way(v, off, b)
	return _past(v, a, clear(v, a, _aside(v, a, b, _way(v, a, b))))


## Застали на трапе с новым делом: сперва долезает до конца, что ближе к цели, а не идёт по воздуху на той высоте, где был. INF - стоит на настиле.
static func _off_rungs(v: Vehicle, a: Vector3, b: Vector3) -> Vector3:
	var l := level_at(v, a.y)
	if l.is_empty() or absf(a.y - float(l.y)) < 0.35:
		return Vector3.INF
	for p: Build.Piece in _fixed(v).ladders:
		var low := p.xf * Vector3(0, -p.size.y * 0.5, 0)
		var high := p.xf * Vector3(0, p.size.y * 0.5, 0)
		if low.y > high.y:
			var t := low
			low = high
			high = t
		if a.y < low.y - 0.1 or a.y > high.y + 0.1 or Geometry3D.get_closest_point_to_segment(a, low, high).distance_to(a) > 0.6:
			continue
		var end := high if b.y > a.y else low
		var on := level_at(v, end.y + 0.3)
		if on.is_empty() or absf(float(on.y) - end.y) > 0.65 or absf(float(on.y) - a.y) < 0.35:
			continue
		return Vector3(end.x, on.y, end.z)
	# Лестницы тут нет, лез через люк: заканчивает подъём или спуск прямо, а не идёт вбок на полпути. Гамак чуть выше досок - с него сходят вниз.
	var y := float(l.y)
	if b.y > a.y and a.y - y > 1.1:
		for o: Dictionary in levels(v):
			if float(o.y) > a.y:
				y = float(o.y)
				break
	return Vector3(a.x, y, a.z)


## Проём люка под этой точкой или ближе r от неё, [x0, x1, z0, z1]. Пусто - под ногами доски. На решётке над проёмом не стоят и не работают.
static func pit(l: Dictionary, p: Vector3, r := 0.0) -> Array:
	for q: Array in l.get("pits", []):
		if p.x > float(q[0]) - r and p.x < float(q[1]) + r and p.z > float(q[2]) - r and p.z < float(q[3]) + r:
			return q
	return []


## Лежит ли тут рангоут - бушприт, упавшая мачта, запасная рея - на высоте от щиколотки до головы. p - на палубе, в осях судна.
## Центр у восьмиметрового бушприта за форштевнем, а шпор на палубе: мерить надо по всей длине.
static func spar(q: Build.Piece, p: Vector3, r: float) -> bool:
	var half := q.xf.basis.x * q.size.x * 0.5
	var a := q.xf.origin - half
	var b := q.xf.origin + half
	var thick := q.size.y * 0.5
	var lo := p.y + 0.05 - thick
	var hi := p.y + 1.75 + thick
	if minf(a.y, b.y) > hi or maxf(a.y, b.y) < lo:
		return false
	if absf(a.y - b.y) > 0.01:
		var u := clampf((lo - a.y) / (b.y - a.y), 0.0, 1.0)
		var w := clampf((hi - a.y) / (b.y - a.y), 0.0, 1.0)
		var c := a
		a = c.lerp(b, minf(u, w))
		b = c.lerp(b, maxf(u, w))
	return Geometry2D.get_closest_point_to_segment(G.flat(p), G.flat(a), G.flat(b)).distance_to(G.flat(p)) < r + thick


## Середина прохода легла на грузовой люк: идут вдоль его края, а не по решётке и тому, что на ней привязано.
static func _aside(v: Vehicle, a: Vector3, b: Vector3, path: Array) -> Array:
	var out := []
	var from := a
	for i in path.size():
		var p: Vector3 = path[i]
		var l := level_at(v, p.y)
		var q := pit(l, p) if i < path.size() - 1 and absf(p.y - from.y) < 0.3 and absf((path[i + 1] as Vector3).y - p.y) < 0.3 else []
		if q.is_empty() or not pit(l, from).is_empty() and out.is_empty():
			out.append(p)
			from = p
			continue
		var w := breadth(l, float(q[2]), float(q[3]))
		var left := float(q[0]) - 0.42
		var right := float(q[1]) + 0.42
		var near: Vector3 = b if absf(b.y - p.y) < 0.3 and b.z > float(q[2]) and b.z < float(q[3]) else from
		var x := left if absf(near.x - left) < absf(near.x - right) else right
		if x < float(w[0]) + 0.25 or x > float(w[1]) - 0.25:
			x = left if x == right else right
		if x < float(w[0]) + 0.25 or x > float(w[1]) - 0.25:
			out.append(p)  # люк во всю палубу: кроме как по решётке, не пройти
			from = p
			continue
		# К краю и от края - за углом проёма, а не наискось через него.
		if from.z < float(q[2]) or from.z > float(q[3]):
			out.append(Vector3(x, p.y, float(q[2]) - 0.4 if from.z < float(q[2]) else float(q[3]) + 0.4))
		out.append(Vector3(x, p.y, p.z))
		var on: Vector3 = path[i + 1]
		if on.z < float(q[2]) or on.z > float(q[3]):
			out.append(Vector3(x, p.y, float(q[2]) - 0.4 if on.z < float(q[2]) else float(q[3]) + 0.4))
		from = out[-1]
	return out


## Насколько поднята нога у банки открытой лодки: над доской - на всю высоту, за полшага от неё - ничего. p - подошвы, в мире.
static func bench(v: Vehicle, p: Vector3) -> float:
	var out := 0.0
	var at := v.global_transform.affine_inverse() * p
	for q: Build.Piece in _fixed(v).benches:
		var top := q.xf.origin.y + q.size.y * 0.5 - at.y
		if top < 0.05 or top > 0.95:
			continue
		var o := q.xf.affine_inverse() * at
		if absf(o.z) > q.size.z * 0.5 + 0.1 or q.data.has("leg") and absf(o.z) < float(q.data.get("aisle", Rowing.AISLE)) - 0.12:
			continue
		out = maxf(out, top * (1.0 - smoothstep(0.06, 0.42, absf(o.x) - q.size.x * 0.5)))
	return out


static var _hard := {}  # клетка палубы -> [до каких пор верно, занята ли]
static var _man: CapsuleShape3D = null


## Стоит ли на этом месте палубы что-то, сквозь что не пройти: мачта, нагельная планка, брашпиль, бочка, шлюпка на рострах.
static func _shut(v: Vehicle, p: Vector3) -> bool:
	var key := [v.get_instance_id(), roundi(p.x * 5.0), roundi(p.y * 2.0), roundi(p.z * 5.0)]
	var now := Time.get_ticks_msec()
	var was: Array = _hard.get(key, [])
	if not was.is_empty() and int(was[0]) > now:
		return was[1]
	if _man == null:
		_man = CapsuleShape3D.new()
		_man.radius = 0.17
		_man.height = 1.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _man
	q.transform = v.global_transform * Transform3D(Basis.IDENTITY, Vector3(p.x, p.y + 0.95, p.z))  # от колена до плеч: комингс и бухту перешагивают
	q.collision_mask = G.LAYER_VEHICLE
	var out := not v.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
	if _hard.size() > 4000:
		_hard.clear()
	_hard[key] = [now + 20000, out]
	return out


## Дорога по палубе в обход того, что на ней стоит. Начало и конец не трогает: к мачте и к помпе подходят вплотную.
static func _past(v: Vehicle, a: Vector3, path: Array) -> Array:
	if not is_instance_valid(v) or not v.is_inside_tree():
		return path
	var out := []
	var from := a
	for b: Vector3 in path:
		var way := (b - from) * Vector3(1, 0, 1)
		var l := way.length()
		if absf(b.y - from.y) < 0.3 and l > 0.9:
			var d := way / l
			var n := d.cross(Vector3.UP)
			var s := 0.3 if not _swept(v, from + d * 0.3, d * maxf(0.0, l - 0.6)) else l
			while s < l - 0.3:
				if not _shut(v, from + d * s):
					s += 0.2
					continue
				var end := s
				while end < l - 0.3 and _shut(v, from + d * end):
					end += 0.2
				if end >= l - 0.3:
					break  # туда и идёт
				var s0 := maxf(0.0, s - 0.35)
				var s1 := minf(l, end + 0.2)
				for k: float in [0.45, -0.45, 0.7, -0.7, 0.95, -0.95, 1.25, -1.25, 1.6, -1.6, 2.0, -2.0]:
					if _free(v, from + d * s0 + n * k, from + d * s1 + n * k):
						out.append(from + d * s0 + n * k)
						out.append(from + d * s1 + n * k)
						break
				s = end + 0.2
		out.append(b)
		from = b
	return out


## Пройдёт ли человек этот отрезок насквозь, никого не задев: один запрос вместо пробы каждой пяди.
static func _swept(v: Vehicle, a: Vector3, go: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	if _man == null:
		_man = CapsuleShape3D.new()
		_man.radius = 0.17
		_man.height = 1.1
	q.shape = _man
	q.transform = v.global_transform * Transform3D(Basis.IDENTITY, a + Vector3(0, 0.95, 0))
	q.motion = v.global_basis * go
	q.collision_mask = G.LAYER_VEHICLE
	var space := v.get_world_3d().direct_space_state
	return space.intersect_shape(q, 1).is_empty() and space.cast_motion(q)[0] >= 1.0


## Свободна ли палуба на этом отрезке: есть доски и ничего не стоит.
static func _free(v: Vehicle, a: Vector3, b: Vector3) -> bool:
	var level := level_at(v, a.y)
	if level.is_empty():
		return false
	var n := maxi(1, ceili(a.distance_to(b) / 0.2))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var w: Array = level.wide.get(floori(p.z / 0.25), [0.0, 0.0])
		if p.x < float(w[0]) + 0.25 or p.x > float(w[1]) - 0.25 or _shut(v, p):
			return false
		for q: Array in level.get("pits", []):
			if p.x > float(q[0]) - 0.1 and p.x < float(q[1]) + 0.1 and p.z > float(q[2]) - 0.1 and p.z < float(q[3]) + 0.1:
				return false
	return true


## Та же дорога, но в обход проёмов.
static func clear(v: Vehicle, a: Vector3, path: Array) -> Array:
	var out := []
	var from := a
	for p: Vector3 in path:
		out.append_array(_round(v, from, p))
		out.append(p)
		from = p
	return out


## Обход проёмов, что лежат на прямой от a до b: соседние обходят одной дугой, с той стороны, где ближе.
static func _round(v: Vehicle, a: Vector3, b: Vector3) -> Array:
	if absf(a.y - b.y) > 0.3 or absf(a.z - b.z) < 0.2:
		return []
	var l := level_at(v, a.y)
	if (l.get("pits", []) as Array).is_empty():
		return []
	var fwd := signf(b.z - a.z)
	var met := []  # [начало по ходу, конец по ходу, x0, x1]
	for q: Array in l.pits:
		if [a, b].any(func(p: Vector3) -> bool: return p.x > float(q[0]) and p.x < float(q[1]) and p.z > float(q[2]) and p.z < float(q[3])):
			continue  # сюда и лезут
		var z := clampf((float(q[2]) + float(q[3])) * 0.5, minf(a.z, b.z), maxf(a.z, b.z))
		var x := lerpf(a.x, b.x, (z - a.z) / (b.z - a.z))
		var u0 := (float(q[2]) if fwd > 0.0 else -float(q[3]))
		var u1 := (float(q[3]) if fwd > 0.0 else -float(q[2]))
		if x > float(q[0]) - 0.3 and x < float(q[1]) + 0.3 and u1 > a.z * fwd + 0.05 and u0 < b.z * fwd - 0.05:
			met.append([u0, u1, q[0], q[1]])
	met.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var arcs := []
	for q: Array in met:
		if not arcs.is_empty() and float(q[0]) - float(arcs[-1][1]) < 1.1:
			var c: Array = arcs[-1]
			arcs[-1] = [c[0], maxf(c[1], q[1]), minf(c[2], q[2]), maxf(c[3], q[3])]
		else:
			arcs.append(q)
	var out := []
	for q: Array in arcs:
		var side := breadth(l, minf(float(q[0]) * fwd, float(q[1]) * fwd), maxf(float(q[0]) * fwd, float(q[1]) * fwd))
		var x := maxf(float(q[2]) - 0.42, float(side[0]) + 0.3) if absf(a.x - float(q[2])) < absf(a.x - float(q[3])) else minf(float(q[3]) + 0.42, float(side[1]) - 0.3)
		out.append(Vector3(x, a.y, maxf(float(q[0]) - 0.4, a.z * fwd) * fwd))
		out.append(Vector3(x, a.y, minf(float(q[1]) + 0.4, b.z * fwd) * fwd))
	return out


static func _way(v: Vehicle, a: Vector3, b: Vector3) -> Array:
	var la := level_at(v, a.y)
	var lb := level_at(v, b.y)
	if la.is_empty() or is_same(la, lb) and Vector2(a.x - b.x, a.z - b.z).length() < 1.6:
		return [b]
	var lane := 0.42 if a.x + b.x >= 0.0 else -0.42
	if (_fixed(v).benches as Array).any(func(p: Build.Piece) -> bool: return p.data.has("leg") and absf(p.xf.origin.y - a.y - 0.6) < 0.6):
		lane = 0.0  # между бортовыми банками лодки есть проход
	var out := [Vector3(lane, a.y, a.z)]
	var at := a.z
	var y := a.y
	if is_same(la, lb):
		var shut := false
		var z := minf(a.z, b.z)
		while z < maxf(a.z, b.z):
			shut = shut or private(v, Vector3(0, a.y, z))
			z += 0.4
		if shut:
			var all := levels(v)
			var up: Dictionary = all[mini(all.size() - 1, all.find(la) + 1)]
			out.append(Vector3(lane, float(up.y), a.z))
			out.append(Vector3(lane, float(up.y), b.z))
	else:
		var hops := stairs(v, la, lb, a)
		if not hops.is_empty():
			var from := a
			var path := []
			for q: Array in hops:
				# К верху наклонной лестницы подходят со стороны, где нет поручня, от низа отходят прочь от неё.
				var run := ((q[1] as Vector3) - (q[0] as Vector3)) * Vector3(1, 0, 1)
				var lead := run.normalized() * 0.5 if run.length() > 0.15 else Vector3.ZERO
				var on: Vector3 = (q[0] as Vector3) - lead
				path.append(Vector3(lane, from.y, from.z))
				path.append(Vector3(lane, from.y, on.z))
				if lead != Vector3.ZERO:
					path.append(on)
				path.append_array(q)
				from = q[1]
				if lead != Vector3.ZERO:
					from += lead
					path.append(from)
			path.append_array([Vector3(lane, b.y, from.z), Vector3(lane, b.y, b.z), b])
			return path
		# Трап или люк, что ближе; нет ни того ни другого - у мачты.
		var hatch := INF
		for p: Build.Piece in _fixed(v).ways:
			if hatch == INF or absf(p.xf.origin.z - a.z) < absf(hatch - a.z):
				hatch = p.xf.origin.z
		at = hatch if hatch != INF else clampf((a.z + b.z) * 0.5, -v._len * 0.3, v._len * 0.3)
		out.append(Vector3(lane, y, at))
		out.append(Vector3(lane, b.y, at))
	out.append(Vector3(lane, b.y, b.z))
	out.append(b)
	return out


## Лестницы от настила к настилу по порядку: [[низ или верх, откуда ступают, и другой конец]...]. Пусто - сплошной дороги нет.
static func stairs(v: Vehicle, la: Dictionary, lb: Dictionary, near: Vector3) -> Array:
	var all := levels(v)
	var links := []  # [настил, настил, конец у первого, конец у второго]
	for p: Build.Piece in _fixed(v).ladders:
		var ends := [p.xf * Vector3(0, -p.size.y * 0.5, 0), p.xf * Vector3(0, p.size.y * 0.5, 0)]
		if (ends[0] as Vector3).y > (ends[1] as Vector3).y:
			ends.reverse()
		var on := [-1, -1]
		for k in 2:
			for i in all.size():
				var d := absf(float(all[i].y) - (ends[k] as Vector3).y)
				if d < 0.65 and (int(on[k]) < 0 or d < absf(float(all[on[k]].y) - (ends[k] as Vector3).y)):
					on[k] = i
		if int(on[0]) >= 0 and int(on[1]) > int(on[0]):
			links.append([on[0], on[1], Vector3(ends[0].x, all[on[0]].y, ends[0].z), Vector3(ends[1].x, all[on[1]].y, ends[1].z)])
	var from := all.find(la)
	var to := all.find(lb)
	var seen := {from: []}
	var line := [[0.0, from, near]]
	while not line.is_empty():
		line.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		var q: Array = line.pop_front()
		if int(q[1]) == to:
			return seen[to]
		for e: Array in links:
			for k in 2:
				if int(e[k]) != int(q[1]) or seen.has(int(e[1 - k])):
					continue
				seen[int(e[1 - k])] = (seen[int(q[1])] as Array) + [[e[2 + k], e[3 - k]]]
				line.append([float(q[0]) + absf((e[2 + k] as Vector3).z - (q[2] as Vector3).z) + 2.0, int(e[1 - k]), e[3 - k]])
	return []


# --- гамак


static func view(p: Build.Piece, parent: Node3D) -> void:
	var s := Shaped.Soup.new()
	soup(s, p.data.get("ends", [0.0, 0.55, 1.35]))
	var n := MeshInstance3D.new()
	n.mesh = Shaped.to_mesh(s)
	n.material_override = G.mat("solid")
	Shade.cast(n, true)
	parent.add_child(n)


## Полотнище провисает лодочкой, на концах собрано в пучок и подвязано к брусьям.
static func soup(s: Shaped.Soup, ends: Array) -> void:
	var ex := float(ends[0])
	var up := float(ends[1])
	var half := float(ends[2])
	var len := minf(half - 0.08, 1.02)
	const N := 8
	const M := 6
	var pts := []
	for i in N + 1:
		var u := float(i) / N * 2.0 - 1.0
		var pinch := lerpf(0.36, 0.05, pow(absf(u), 5.0))
		var y := -0.16 + 0.34 * pow(absf(u), 2.4)
		var row := []
		for j in M + 1:
			var t := float(j) / M * 2.0 - 1.0
			row.append(Vector3(t * pinch + ex * 0.4 * pow(absf(u), 3.0), y + absf(t) * absf(t) * lerpf(0.20, 0.03, pow(absf(u), 3.0)), u * len))
		pts.append(row)
	for i in N:
		for j in M:
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i + 1][j]
			var c: Vector3 = pts[i + 1][j + 1]
			var d: Vector3 = pts[i][j + 1]
			var col := Color("d9c9a3") if (j + 1) % 3 else Color("b98f63")
			var nn := (b - a).cross(d - a).normalized()
			if nn.y < 0.0:
				nn = -nn
			s.quad(a, b, c, d, nn, col, 0.0, a - nn)
			s.quad(a - nn * 0.015, d - nn * 0.015, c - nn * 0.015, b - nn * 0.015, -nn, col * 0.86, 0.0, a + nn)
	for e: float in [-1.0, 1.0]:
		var tie := Vector3(ex, up, half * e)
		for t: float in [-0.05, 0.0, 0.05]:
			Props.bar(s, Vector3(ex * 0.4 + t, 0.19, len * e), tie, 0.012, 0.012, Shaped.ROPE)
		# Петля вокруг бруса.
		Props.bar(s, tie - Vector3(0.07, 0, 0), tie + Vector3(0.07, 0, 0), 0.03, 0.03, Shaped.ROPE)


## Повесить гамак руками: на судне - к ближним брусьям, на суше - между двумя стойками или деревьями.
static var _ghost: Array = ["", null]


static func try_hang(hit: Dictionary, t: Build.Piece) -> Dictionary:
	var q := hang_plan(hit, t)
	var key := str(q.data.ends)
	if _ghost[0] != key:
		var s := Shaped.Soup.new()
		soup(s, q.data.ends)
		_ghost = [key, Shaped.to_mesh(s)]
	q.mesh = _ghost[1]
	return q


static func hang_plan(hit: Dictionary, t: Build.Piece) -> Dictionary:
	var at: Vector3 = hit.position
	var bad := {"yard": true, "xf": Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0)), "size": Items.get_def("hammock").part.size, "data": {"ends": [0.0, 0.55, 1.35]}, "bad": Lang.t("Гамаку нужны два бруса, стойки или дерева в двух-трёх шагах друг от друга"), "target": t, "cost": 1, "why": ""}
	if t and t.v:
		var inv := t.v.global_transform.affine_inverse()
		var q := inv * at
		if t.v.is_raft():
			var w := _on_raft(t.v, q)
			if not w.is_empty():
				bad.xf = t.v.global_transform * (w.xf as Transform3D)
				bad.data = {"ends": w.ends}
				bad.bad = ""
				bad.why = Lang.t("Гамак между стойками")
			return bad
		var l := level_at(t.v, q.y)
		var c := floori(q.z / 0.25)
		var roof := levels(t.v).any(func(o: Dictionary) -> bool: return float(o.y) > q.y + 1.2 and o.wide.has(c) and q.x > float(o.wide[c][0]) and q.x < float(o.wide[c][1]))
		if l.is_empty() or not roof:
			bad.bad = Lang.t("Под открытым небом гамак не вешают: спустись под палубу")
			return bad
		var best := {}
		for b: Dictionary in plan(t.v, 60).beds:
			if b.kind == "hammock" and absf(b.xf.origin.y - float(l.y)) < 2.2 and not t.v.parts.any(func(o: Build.Piece) -> bool: return o.fix == "sling" and o.xf.origin.distance_to(b.xf.origin) < 0.6):
				if best.is_empty() or b.xf.origin.distance_to(q) < best.xf.origin.distance_to(q):
					best = b
		if best.is_empty() or best.xf.origin.distance_to(q) > 2.6:
			# Брусьев рядом нет - вешают на рымы прямо к палубе над головой, вдоль судна.
			var tall := float(l.above) - float(l.y)
			var w := breadth(l, q.z - 1.1, q.z + 1.1)
			var at_ := Vector3(q.x, float(l.y) + minf(HANG, tall - 0.62), q.z)
			if tall < 1.7 or tall > 4.0 or q.x < float(w[0]) + 0.35 or q.x > float(w[1]) - 0.35:
				return bad
			if t.v.parts.any(func(o: Build.Piece) -> bool: return (o.fix == "sling" or o.item in ["mast", "ladder"] and absf(o.xf.origin.y - at_.y) < o.size.length() * 0.5) and absf(o.xf.origin.x - at_.x) < 0.7 and absf(o.xf.origin.z - at_.z) < (2.2 if o.fix == "sling" else 1.3)):
				return bad
			best = {"xf": Transform3D(Basis.IDENTITY, at_), "ends": [0.0, float(l.above) - 0.06 - at_.y, 1.14]}
		bad.xf = t.v.global_transform * (best.xf as Transform3D)
		bad.data = {"ends": best.ends}
		bad.bad = ""
		bad.why = Lang.t("Гамак между брусьями")
		return bad
	var best := {}
	for q: Dictionary in pairs(at, 4.6):
		if best.is_empty() or (q.xf.origin as Vector3).distance_to(at) < (best.xf.origin as Vector3).distance_to(at):
			best = q
	if not best.is_empty() and G.flat(best.xf.origin - at).length() < 2.4:
		bad.xf = best.xf
		bad.size = best.size
		bad.data = best.data
		bad.bad = ""
		bad.why = Lang.t("Гамак между деревьями") if best.data.has("tree") else Lang.t("Гамак между стойками")
	return bad


## На плоту гамак вешают между козелками, мачтой и стойками. Всё в осях плота.
static func _on_raft(v: Vehicle, at: Vector3) -> Dictionary:
	var stand := []
	for p in v.parts:
		if p.item == "trestle":
			stand.append(p.xf.origin + Vector3(0, p.size.y * 0.5, 0))
		elif p.fix == "" and absf(p.xf.basis.x.y) > 0.95 and p.size.x > 1.2:
			stand.append(p.xf.origin + Vector3(0, p.size.x * 0.5, 0))
	var best := {}
	for i in stand.size():
		for j in i:
			var a: Vector3 = stand[i]
			var b: Vector3 = stand[j]
			var d := G.flat(a - b).length()
			var mid := (a + b) * 0.5
			var floor_y := v.floor_at(Vector3(mid.x, minf(a.y, b.y), mid.z))
			var top := minf(1.55, minf(a.y, b.y) - floor_y - 0.08)
			if d < 2.0 or d > 4.6 or top < 0.85 or G.flat(mid - at).length() > 2.4:
				continue
			mid.y = floor_y + top - 0.58
			if v.parts.any(func(o: Build.Piece) -> bool: return o.fix == "sling" and o.xf.origin.distance_to(mid) < 0.6):
				continue
			if best.is_empty() or mid.distance_to(at) < (best.xf as Transform3D).origin.distance_to(at):
				best = {"xf": Transform3D(Basis(Vector3.UP, atan2((b - a).x, (b - a).z)), mid), "ends": [0.0, 0.58, snappedf(d * 0.5 - 0.10, 0.05)]}
	return best


## Все места под гамак у этой точки: пары деревьев, столбов или козелков в двух-четырёх метрах друг от друга.
static func pairs(at: Vector3, far: float) -> Array:
	var stand := []  # [место, высота, дерево]
	for id in G.build.structure.near(at, far):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null:
			continue
		if p.item == "trestle":
			stand.append([p.xf.origin, p.size.y, false])
		elif p.fix == "" and p.item in ["log", "log_clean", "log_birch", "beam"] and absf(p.xf.basis.x.y) > 0.95 and p.size.x > 1.2:
			stand.append([p.xf.origin, p.xf.origin.y + p.size.x * 0.5 - G.world.top(p.xf.origin.x, p.xf.origin.z), false])
	var n := ceili(far / Flora.CELL)
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			for it: Dictionary in G.flora.items_of(Flora.cell(at) + Vector2i(i, j)):
				var d: Dictionary = FloraDefs.LIST[it.k]
				if d.t == "tree" and not it.get("young", false) and float(it.s) > 0.6 and G.flat((it.p as Vector3) - at).length() < far:
					stand.append([it.p, 9.0, true])
	var out := []
	for i in stand.size():
		for j in i:
			var a: Vector3 = stand[i][0]
			var b: Vector3 = stand[j][0]
			var d := G.flat(a - b).length()
			if d < 2.3 or d > 4.6:
				continue
			var top := minf(1.55, minf(float(stand[i][1]), float(stand[j][1])) - 0.08)
			if top < 0.85:
				continue
			var ya := G.world.top(a.x, a.z)
			var yb := G.world.top(b.x, b.z)
			var mid := Vector3((a.x + b.x) * 0.5, 0, (a.z + b.z) * 0.5)
			var g := G.world.top(mid.x, mid.z)
			if absf(ya - yb) > 0.8 or absf((ya + yb) * 0.5 - g) > 0.5:
				continue
			mid.y = maxf(g, (ya + yb) * 0.5) + top - 0.58
			var z3 := ((b - a) * Vector3(1, 0, 1)).normalized()
			var tree: bool = stand[i][2] or stand[j][2]
			var data := {"ends": [0.0, 0.58, snappedf(d * 0.5 - (0.18 if tree else 0.10), 0.05)]}
			if tree:
				data.tree = true
			var size: Vector3 = Items.get_def("hammock").part.size
			size.z = d
			# Занято: там уже висит или что-то стоит.
			var busy := false
			for id in G.build.structure.near(mid, 1.0):
				var p: Build.Piece = G.build.parts.get(id)
				busy = busy or p != null and (p.fix != "" or p.xf.origin.distance_to(mid) < 0.7)
			if not busy:
				out.append({"xf": Transform3D(Basis(Vector3.UP.cross(z3), Vector3.UP, z3), mid), "size": size, "data": data})
	return out


## Куда лечь в этот гамак или на лежанку.
static func lie(p: Build.Piece) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, p.xf.basis.get_euler().y), p.xf.origin + Vector3(0, -0.10 if p.fix == "sling" else 0.02, 0))
