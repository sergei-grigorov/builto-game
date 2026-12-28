class_name Turret
## Круглая башня-галерея у борта: эркер-фонарь у угла кормы, у юта, у бака или посередине судна. Снизу сужается кронштейном к
## борту, по кругу окна, сверху купол, конус или площадка с перилами. Где борт выше палубы на рост, часть круга врезана в него и
## вход прорублен сквозь борт; где борт ниже, башня стоит на палубе целым кругом, а мешающий кусок борта под ней разобран.
## Всё считается по заказу {side, x, y, r, tiers, roof, doors, style, walk, paint} и ничего в мире не трогает: деталь можно
## рассчитать и в рабочем потоке. Борт под неё режет settle, когда деталь уже поставлена.
## Внутри счёт идёт от середины пола нижнего яруса: x - к носу, v - вверх, q - наружу от оси судна.

const RADII: Array[float] = [1.0, 1.2, 1.4, 1.6, 0.8]
const ROOFS: Array[String] = ["dome", "cone", "deck"]
static var ROOF: Dictionary = Lang.deep({"dome": "купол", "cone": "конус", "deck": "площадка"})
static var DOORS: Array[String] = Lang.list(["открытый проход", "дверь", "двустворчатая дверь"])
const SINK := 0.30  # на какую долю радиуса середина вынесена за борт
const HEAD := 2.10  # высота яруса, если над ним нет палубы
const GATE := 1.89  # высота проёма в борту
const LEAF := 1.84  # высота дверного полотна
const SILL := 0.70  # низ окон
const BAY := 0.86  # какой ширины пролёт хотим
const WALK := 0.78  # вынос балкона
const LEVELS := 7  # на стольких высотах меряем, где стена яруса встречает борт
const SKIN := Shaped.THICK + 0.01  # от обвода шпангоутов до лица обшивки

static var rad := 0
static var tiers := 1
static var roof := 0
static var doors_ := 1


# --- борт у башни


## Борт с одной стороны судна: где его лицо на любой высоте. Точки - Vector2(x, q) в осях киля.
class Flank:
	var s: Yard.Ship
	var e := 1.0
	var x0 := 0.0
	var x1 := 0.0
	var _rows := {}

	func _init(ship: Yard.Ship, side: float, a: float, b: float) -> void:
		s = ship
		e = side
		x0 = a
		x1 = b

	## Линия борта на высоте y от кормы к носу.
	func row(y: float) -> PackedVector2Array:
		var key := snappedf(y, 0.01)
		if _rows.has(key):
			return _rows[key]
		var out := PackedVector2Array()
		for i in s.stations.size() - 1:
			var xa := float(s.stations[i].x) + Shaped.fore(s.stations[i], y)
			var xb := float(s.stations[i + 1].x) + Shaped.fore(s.stations[i + 1], y)
			if xb < x0 - 0.6 or xa > x1 + 0.6:
				continue
			for c in 7:
				if c == 6 and i < s.stations.size() - 2 and xb <= x1 + 0.6:
					continue
				var q := Yard._bend(s, i, c / 6.0, func(st: Dictionary) -> Vector3: return Balcony._edge(st, y))
				out.append(Vector2(q.x, maxf(q.z, 0.0) + SKIN))
		_rows[key] = out
		return out

	## Лицо транца.
	func aft(y: float) -> float:
		return float(s.stations[0].x) + Shaped.fore(s.stations[0], y) - Shaped.RIB.x * 0.5 - SKIN if Yard.transom(s) else -1e6

	func edge(x: float, y: float) -> float:
		var p := row(y)
		if p.is_empty():
			return 0.0
		for i in p.size() - 1:
			if x <= p[i + 1].x or i == p.size() - 2:
				return lerpf(p[i].y, p[i + 1].y, clampf((x - p[i].x) / maxf(p[i + 1].x - p[i].x, 1e-4), 0.0, 1.0))
		return p[-1].y

	func holds(p: Vector2, y: float, inset: float) -> bool:
		return p.x > aft(y) + inset and p.y < edge(p.x, y) - inset

	## Дуга круга снаружи борта: углы от направления наружу, к корме отрицательные.
	func arc(c: Vector2, r: float, y: float, inset: float) -> Vector2:
		var out := Vector2(-PI, PI)
		for k: float in [-1.0, 1.0]:
			var was := 0.0
			for i in range(1, 25):
				var t := PI * i / 24.0
				if holds(c + Vector2(sin(t * k), cos(t)) * r, y, inset):
					for n in 7:
						var m := (was + t) * 0.5
						if holds(c + Vector2(sin(m * k), cos(m)) * r, y, inset):
							t = m
						else:
							was = m
					if k < 0.0:
						out.x = -t
					else:
						out.y = t
					break
				was = t
		return out

	## Тело судна на этой высоте многоугольником.
	func body(y: float, inset: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		var from := aft(y) + inset
		if from > x0 - 0.6:
			out.append(Vector2(from, edge(from, y) - inset))
		for p in row(y):
			if p.x > from + 0.01:
				out.append(Vector2(p.x, p.y - inset))
		if out.is_empty():
			return out
		out.append(Vector2(out[-1].x, -20.0))
		out.append(Vector2(out[0].x, -20.0))
		return out

	func brim(x: float) -> float:
		x = clampf(x, float(s.stations[0].x), float(s.stations[-1].x))
		var i := Yard._segment(s, x)
		var a := s.stations[i]
		var b := s.stations[i + 1]
		return Yard._brim(s, i, 1 if e > 0.0 else 0, clampf((x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05), 0.0, 1.0))


# --- план


## Башня по заказу: {xf, size, data, cost, need, bad, why}. Повторный вызов с тем же заказом даёт то же самое.
static func plan(s: Yard.Ship, o: Dictionary) -> Dictionary:
	if s.ribs.size() < 3 or s.stations.size() < 3:
		return Yard._no(s, Lang.t("Башню крепят к готовому борту: нужны шпангоуты и палуба"))
	var side := 1.0 if float(o.get("side", 1.0)) >= 0.0 else -1.0
	var r := snappedf(clampf(float(o.get("r", 1.0)), 0.8, 1.6), 0.05)
	var n := clampi(int(o.get("tiers", 1)), 1, 3)
	var top_kind := str(o.get("roof", "dome"))
	if not top_kind in ROOFS:
		top_kind = "dome"
	var doors_n := clampi(int(o.get("doors", 1)), 0, 2)
	var want := float(o.get("x", -s.len() * 0.5))
	var ys := _decks(s, want)
	var y := -1.0
	for d in ys:
		if y < 0.0 or absf(d - float(o.get("y", 0.0))) < absf(y - float(o.get("y", 0.0))):
			y = d
	if y < 0.0 or absf(y - float(o.get("y", y))) > 0.95:
		y = Balcony._level(s, float(o.get("y", 0.0)))
	if y < 0.0:
		return Yard._no(s, Lang.t("Башню ставят на уровне палубы: сначала настели её"))
	if y < float(s.stations[s.stations.size() / 2].h) * 0.42:
		return Yard._no(s, Lang.t("Слишком низко: башню зальёт волной"))
	var b := Flank.new(s, side, want - 5.0, want + 5.0)
	# У самой кормы круг обнимает угол, дальше стоит ровно у борта.
	var corner: bool = want < b.aft(y) + r * 0.15 + 0.5
	var cx := b.aft(y) + r * 0.15 if corner else minf(want, Yard.nose(s) - r * 0.7)
	# Ярусы: полы на палубах судна, а выше них - через свой рост.
	var floors: Array[float] = [y]
	while floors.size() <= n:
		var up := floors[-1] + HEAD
		for d in ys:
			if d > floors[-1] + 1.94 and d < floors[-1] + 2.95:
				up = d
				break
		floors.append(up)
	var modes := []
	# На сколько круг уходит к корме на высоте прохода: транец откинут назад, и башня вместе с ним.
	var lean := [1.0]
	var tilt := func(h: float) -> float: return (b.aft(h + GATE) - b.aft(h)) * float(lean[0]) if corner else 0.0
	# Место: проход в борту приходится между шпангоутами, рядом нет вант и другой башни. Тесно - башня сама подвигается.
	var stuck := _busy(s, side, y - 0.4, floors[n])
	var spot := {}
	var why := Lang.t("Между шпангоутами тесно для входа: сдвинь башню или возьми больше")
	for i in 32:
		for k: float in [1.0] if corner else [1.0, -1.0]:
			var x := cx + i * 0.06 * k
			if not corner and (x > Yard.nose(s) - r * 0.7 or x < b.aft(y) + r * 0.15 + 0.4):
				continue
			var no := ""
			for q: Array in stuck:
				if x + r * float(q[3]) > float(q[0]) and x - r * float(q[3]) < float(q[1]):
					no = q[2]
			if no != "":
				why = no
				continue
			if not _decks(s, x - r * 0.45).has(y) or not _decks(s, x + r * 0.45).has(y):
				continue
			if not o.get("stands", false) and x + 0.42 > _brow(s, b.edge(x, y) + r * SINK - r, y):
				why = Lang.t("Дальше к носу палуба бака кончается, и в башню оттуда не войти: сдвинь её к корме")
				continue
			var wide := 1.0
			if minf(b.brim(x - r * 0.6), b.brim(x + r * 0.6)) > y + GATE:
				var g := _bay(s, x, tilt.call(y), r, y)
				wide = g.y - g.x
				if s.skins.any(func(p: Build.Piece) -> bool: return p.data.form == "port" and int(p.data.side) == int(side) and float(p.data.at[0]) < g.y and float(p.data.at[1]) > g.x and absf(_local(s, p).origin.y - y - 1.1) < 1.2):
					wide -= 0.19  # пролёт без пушечного люка лучше, но люк не помеха: его зашьют
			if wide > 0.74 and (spot.is_empty() or wide > float(spot.wide) + 0.18 and float(spot.wide) < 0.94):
				spot = {"x": x, "wide": wide}
	if spot.is_empty():
		return Yard._no(s, why)
	cx = spot.x
	if absf(cx - want) > 0.5 and not corner:
		# Подвинулась: полы здесь могут быть другие, чем там, куда показали.
		ys = _decks(s, cx)
		floors = [y]
		while floors.size() <= n:
			var up := floors[-1] + HEAD
			for d in ys:
				if d > floors[-1] + 1.94 and d < floors[-1] + 2.95:
					up = d
					break
			floors.append(up)
	modes.clear()
	for f in floors:
		var low := 1e6
		for k: float in [-0.6, 0.0, 0.6]:
			low = minf(low, b.brim(cx + k * r))
		modes.append({"wall": low > f + GATE + 0.02, "deck": ys.any(func(d: float) -> bool: return absf(d - f) < 0.12), "brim": low})
	b = Flank.new(s, side, cx - r * 1.3 - 1.2, cx + r * 1.3 + 1.2)
	var c0 := Vector2(cx, b.edge(cx, y) + r * SINK)
	var slip := cx - b.aft(y)  # у кормы середина уходит назад вместе с откинутым транцем
	var axis := func(h: float, rr: float) -> Vector2:
		var x := lerpf(b.aft(y), b.aft(h), lean[0]) + slip * (rr / r) if corner else cx
		return Vector2(x, b.edge(x, h) + rr * SINK) - c0
	# Чем сильнее откинута корма, тем больше стена над входом нависает внутрь. Башня откидывается меньше, если иначе в проход не войти в полный рост.
	while corner and lean[0] > 0.05:
		var tight := false
		for t in n:
			if modes[t].wall and modes[t].deck:
				var rr := snappedf(r * (1.0 - 0.05 * t), 0.01)
				var g := _bay(s, c0.x + (axis.call(floors[t], rr) as Vector2).x, tilt.call(floors[t]), rr, floors[t])
				tight = tight or g.y - g.x < 0.80
				# Выход на балкон при сильном наклоне перекосило бы: прямо в него не пройти.
				tight = tight or o.get("walk", null) is Dictionary and t == clampi(int(o.walk.get("tier", 0)), 0, n - 1) and absf(tilt.call(floors[t])) > 0.2
		if not tight:
			break
		lean[0] = maxf(0.0, float(lean[0]) - 0.2)
	var d := {"form": "turret", "keel": s.rid, "side": int(side), "want": snappedf(want, 0.01), "x": snappedf(cx, 0.01), "y": snappedf(y, 0.01), "r": r, "tiers": n, "roof": top_kind, "doors": doors_n, "style": clampi(int(o.get("style", 1)), 0, Balcony.STYLES.size() - 1)}
	var st := []
	var gates := []
	var holes := []
	var ladders := []
	var glass := 0
	for t in n:
		var f := floors[t]
		var m: Dictionary = modes[t]
		var H := floors[t + 1] - f
		var rr := snappedf(r * (1.0 - 0.05 * t), 0.01)
		var a: Vector2 = axis.call(f, rr)
		if t > 0 and st[t - 1].open:
			a = Vector2(st[t - 1].c[0], st[t - 1].c[1])  # выше борта круг стоит ровно на круге
		var z: Vector2 = axis.call(f + H, rr) if m.wall else a
		var T := {"v": snappedf(f - y, 0.001), "H": snappedf(H, 0.001), "r": rr, "c": _flat([a, z]), "open": not m.wall}
		var lim := PackedVector2Array()
		for k in LEVELS + 1:
			lim.append(b.arc(c0 + a.lerp(z, float(k) / LEVELS), rr, f + H * k / LEVELS, 0.025) if m.wall else Vector2(-PI, PI))
		T.a = _flat(lim)
		var bays := PackedFloat32Array()
		var kinds := []
		var from := -PI
		var to := PI
		if m.wall:
			for q in lim:
				from = maxf(from, q.x + 0.08 / rr)
				to = minf(to, q.y - 0.08 / rr)
		elif m.deck:
			var half := asin(clampf(rr * 1.1, 0.84, 1.0) * 0.5 / rr)
			from = -PI + half
			to = PI - half
		# За балконом нужна дверь в полный проход, поэтому пролёты там не уже; без него окна чаще.
		var many := maxi(2, floori((to - from) * rr / BAY) if o.get("walk", null) is Dictionary else roundi((to - from) * rr / BAY))
		for k in many + 1:
			bays.append(snappedf(lerpf(from, to, float(k) / many), 0.001))
			if k < many:
				kinds.append("win")
		glass += many
		if m.deck and not m.wall:
			bays.append(snappedf(PI * 2.0 + from, 0.001))
			kinds.append("door")
		T.b = Array(bays)
		T.k = kinds
		T.f = _slab(c0 + a, rr, b.body(f, 0.083) if m.wall or m.deck else PackedVector2Array(), c0)
		if m.wall and m.brim < f + H - 0.02 and m.brim < 1e5:
			# Борт чуть не достаёт до потолка: щель над ним зашита доской.
			T.fas = [snappedf(float(m.brim) - 0.16 - f, 0.001), _flat(_chord(b, c0 + a.lerp(z, 0.9), rr, float(m.brim) - 0.16, c0)), _flat(_chord(b, c0 + z, rr, f + H, c0))]
		st.append(T)
		if m.wall and m.deck:
			gates.append(_gate(s, b, c0.x + a.x, tilt.call(f), rr, f, y, c0, t))
			holes.append(["gate", snappedf(float(gates[-1].p[0]) + c0.x - float(gates[-1].wide) * 0.5, 0.001), snappedf(float(gates[-1].p[0]) + c0.x + float(gates[-1].wide) * 0.5, 0.001), snappedf(f, 0.001), snappedf(f + GATE, 0.001)])
			holes.append(["body", snappedf(c0.x + a.x, 0.001), snappedf(c0.y + a.y, 0.001), rr, snappedf(f - 0.3, 0.001), snappedf(f + H, 0.001)])
		elif m.wall:
			holes.append(["body", snappedf(c0.x + a.x, 0.001), snappedf(c0.y + a.y, 0.001), rr, snappedf(f - 0.3, 0.001), snappedf(f + H, 0.001)])
		else:
			holes.append(["disc", snappedf(c0.x + a.x, 0.001), snappedf(c0.y + a.y, 0.001), snappedf(rr - 0.01, 0.001), snappedf(f + 0.01, 0.001), snappedf(f + H, 0.001)])
		if t > 0 and not m.deck:
			ladders.append(_ladder(a, rr, st[t - 1], T))
	# Верх: потолок, над ним крыша или площадка.
	var last: Dictionary = st[-1]
	var fT := floors[n]
	var mT: Dictionary = modes[n]
	var rT := float(last.r)
	var cT := Vector2(float(last.c[2]), float(last.c[3]))
	d.v = snappedf(fT - y, 0.001)
	d.o = _flat([cT])
	d.stay = not last.open
	d.lid = _slab(c0 + cT, rT, b.body(fT, 0.083) if d.stay or top_kind == "deck" and mT.deck else PackedVector2Array(), c0)
	if top_kind == "deck":
		if mT.deck:
			if mT.wall:
				gates.append(_gate(s, b, c0.x + cT.x, tilt.call(fT), rT, fT, y, c0, n))
				holes.append(["gate", snappedf(float(gates[-1].p[0]) + c0.x - float(gates[-1].wide) * 0.5, 0.001), snappedf(float(gates[-1].p[0]) + c0.x + float(gates[-1].wide) * 0.5, 0.001), snappedf(fT, 0.001), snappedf(fT + GATE, 0.001)])
				holes.append(["body", snappedf(c0.x + cT.x, 0.001), snappedf(c0.y + cT.y, 0.001), rT, snappedf(fT - 0.3, 0.001), snappedf(fT + 1.6, 0.001)])
			else:
				holes.append(["disc", snappedf(c0.x + cT.x, 0.001), snappedf(c0.y + cT.y, 0.001), snappedf(rT - 0.10, 0.001), snappedf(fT + 0.01, 0.001), 99.0])
		else:
			var over := {"f": d.lid}
			ladders.append(_ladder(cT, rT, last, over))
			d.lid = over.f
		var hug: bool = mT.deck or mT.brim > fT + 0.9
		var lim := b.arc(c0 + cT, rT, fT, 0.02) if hug else Vector2(-PI, PI)
		d.crown = _hoop(cT, rT - 0.03, rT - 0.03, lim, lim, side, int(d.style))
	else:
		var rows: Array = DOME if top_kind == "dome" else CONE
		var rings := []
		for q: Vector2 in rows:
			var lim := b.arc(c0 + cT, rT * q.x, fT + rT * q.y, 0.04) if d.stay else Vector2(-PI, PI)
			rings.append_array([snappedf(fT - y + rT * q.y, 0.001), snappedf(rT * q.x, 0.001), d.o[0], d.o[1], snappedf(lim.x, 0.001), snappedf(lim.y, 0.001)])
		d.top = rings
		d.back = d.stay and mT.brim < fT + rT * 0.8
	# Кронштейн: от пола вниз, к борту.
	var deep := minf(r * 1.45, y - 0.15)
	var cone := []
	for q: Vector2 in CORBEL:
		var rr := r * q.x
		var h := y - deep * q.y
		var a: Vector2 = axis.call(h, rr)
		var lim := b.arc(c0 + a, rr, h, 0.03)
		cone.append_array([snappedf(h - y, 0.001), snappedf(rr, 0.001), snappedf(a.x, 0.001), snappedf(a.y, 0.001), snappedf(lim.x, 0.001), snappedf(lim.y, 0.001)])
	d.cor = cone
	d.gates = gates
	d.hole = holes
	if not ladders.is_empty():
		d.climb = ladders
	d.st = st
	var cost := ceili(TAU * r * 0.8 * 3.2 * n + r * r * 6.0 + r * 5.0)
	if o.get("walk", null) is Dictionary:
		cost += _walk(d, b, c0, floors, modes, o.walk)
	for k: String in ["paint", "paints", "ajar", "pegs", "nail", "whole"]:
		if o.has(k) and not (k == "paint" and o[k] is Dictionary):
			d[k] = o[k]
	if o.get("paint", null) is Dictionary:
		d.paints = o.paint
	elif not o.has("paint") and not o.has("paints"):
		var set := _tone(s, cx, y)
		if not set.is_empty():
			d.paints = set
	# Деталь занимает место от низа кронштейна до верха крыши, середина - её начало отсчёта.
	var low := -deep
	var high: float = d.v + (rT * 1.3 if top_kind != "deck" else 1.1)
	d.up = snappedf(-(low + high) * 0.5, 0.001)
	var wide := r * 2.0 + (WALK * 2.0 if d.has("walk") else 0.2)
	d.n = cost
	d.glass = glass
	var out := {"yard": true, "xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(c0.x, Shaped.KEEL.x * 0.5 + y - float(d.up), c0.y * side)), "size": Vector3(wide, high - low, wide), "data": d, "bad": "", "cost": cost, "need": {"plank": cost, "glass": glass}, "len": TAU * r * n}
	var again := []
	var whole: Array = (d.get("whole", []) as Array).duplicate()
	for p in blocks(s, out) if not o.get("rough", false) else [] as Array[Build.Piece]:
		if _kept(whole, p.data):
			continue  # этот кусок уже отрезан под неё же
		again.append_array(_cut(s, p, holes, side)[1])
		if int(p.data.get("row", 0)) >= 1000:
			# Пояс стены бака считается обшитым и с вырезом: снимут башню - целый вернут на место, см. gone.
			whole.append(_entry(p, _local(s, p), p.size, p.data.duplicate(true)))
	if not again.is_empty():
		d.again = again
	if not whole.is_empty():
		d.whole = whole
	out.order = _order(d)
	out.why = Lang.t("Башня, ярусов: %d, верх - %s. Вход: %s") % [n, ROOF[top_kind], DOORS[doors_n]]
	return out


## Заказ, по которому поставлена эта деталь.
static func _order(d: Dictionary) -> Dictionary:
	var o := {}
	for k: String in ["side", "x", "y", "r", "tiers", "roof", "doors", "style", "paint", "paints", "ajar", "pegs", "nail", "whole"]:
		if d.has(k):
			o[k] = d[k]
	o.x = d.get("want", d.x)
	if d.has("walk"):
		o.walk = d.walk.order
	return o


## План уже стоящей башни: к нему можно добавить двери и балкон.
static func of(s: Yard.Ship, p: Build.Piece) -> Dictionary:
	return {"yard": true, "xf": s.xf * _local(s, p), "size": p.size, "data": p.data, "bad": "", "cost": 0, "order": _order(p.data)}


## Тот же план с другим заказом. Меняет и сам plan, и возвращает его.
static func _again(s: Yard.Ship, was: Dictionary, with: Dictionary) -> Dictionary:
	if not was.has("order"):
		return was
	var o: Dictionary = (was.order as Dictionary).duplicate(true)
	o.merge(with, true)
	var out := plan(s, o)
	was.clear()
	was.merge(out)
	return was


## Вход изнутри судна: 0 - открытый проход, 1 - дверь, 2 - двустворчатая.
static func doors(s: Yard.Ship, was: Dictionary, n: int) -> Dictionary:
	return _again(s, was, {"doors": n})


## Балкон вокруг башни. o: {n - выходов на него, tier - на каком ярусе (с нуля), dep - вынос, style - перила}.
static func balcony(s: Yard.Ship, was: Dictionary, o: Dictionary) -> Dictionary:
	return _again(s, was, {"walk": o})


## Полы судна у этого места.
static func _decks(s: Yard.Ship, x: float) -> Array[float]:
	var out: Array[float] = []
	var a := float(s.stations[0].x)
	x = clampf(x, a + 0.4, float(s.stations[-1].x) - 0.4)
	for p in s.decks:
		var y := float(p.data.y)
		if float(p.data.at[0]) - 0.7 < x and float(p.data.at[1]) + 0.7 > x and not out.has(y):
			out.append(y)
	out.sort()
	return out


## До какого места вдоль судна доходит палуба бака на этом расстоянии от середины: спереди её режет дугой передняя стена, а за нею
## уже площадка к бушприту, ниже на целый этаж. Башня за краем висела бы сама по себе, отрезанная перилами.
static func _brow(s: Yard.Ship, z: float, y: float) -> float:
	var i := Yard.beak(s)
	if i < 0 or y < Yard.beak_low(s, i) + 1.0:
		return INF
	var wall := s.skins.filter(func(p: Build.Piece) -> bool: return int(p.data.get("row", 0)) >= 1000)
	var out := float(wall[0].data.get("arc", 0.0)) if not wall.is_empty() else 0.0
	var best := INF
	var near := INF
	for k in 25:
		var q := Yard.beak_at(s, i, k / 24.0, y, out)
		if absf(absf(q.z) - z) < near:
			near = absf(absf(q.z) - z)
			best = q.x
	return best


## Свободный промежуток между шпангоутами в пределах круга.
static func _bay(s: Yard.Ship, cx: float, tilt: float, r: float, y: float) -> Vector2:
	# До угла кормы от косяка остаётся стена: у самого угла дверь стояла бы в завале борта.
	var from := float(s.stations[0].x) + Shaped.fore(s.stations[0], y) + Jamb.FREE - 0.15
	var reach := r * sqrt(1.0 - SINK * SINK) - 0.12
	var best := Vector2.ZERO
	for i in s.stations.size() - 1:
		var a := float(s.stations[i].x) + Shaped.fore(s.stations[i], y) + Shaped.RIB.x * 0.5 + 0.10
		var b := float(s.stations[i + 1].x) + Shaped.fore(s.stations[i + 1], y) - Shaped.RIB.x * 0.5 - 0.10
		var g := Vector2(maxf(maxf(a, from), cx - reach + maxf(tilt, 0.0)), minf(b, cx + reach + minf(tilt, 0.0)))
		if g.y - g.x > best.y - best.x + 0.05:
			best = g
	return best


static func _gate(s: Yard.Ship, b: Flank, cx: float, tilt: float, r: float, f: float, y: float, c0: Vector2, t: int) -> Dictionary:
	var g := _bay(s, cx, tilt, r, f)
	if g.y - g.x < 0.70:
		g = _bay(s, cx, 0.0, r, f)
	var w := clampf(g.y - g.x, 0.79, 1.12)
	var x := clampf(cx, g.x + w * 0.5, g.y - w * 0.5)
	# Борт промеряют у обоих косяков, и рама с полотном повторяют его (Jamb).
	var rows := []
	for k in Jamb.STEPS + 1:
		var l := PackedVector2Array()
		for q in b.row(f + Jamb.SPAN * k / Jamb.STEPS):
			l.append(Vector2(q.x, q.y * b.e))
		rows.append(l)
	var along := Vector2(1.0, (b.edge(x + 0.3, f) - b.edge(x - 0.3, f)) / 0.6 * b.e).normalized() * -b.e
	var thick := s.inner.any(func(p: Build.Piece) -> bool: return p.data.form == "inner" and float(p.data.side) == b.e and float(p.data.at[0]) < x and float(p.data.at[1]) > x and absf(_local(s, p).origin.y - f - 1.0) < 1.0)
	var q := Jamb.make(rows, Vector2(x, b.edge(x, f) * b.e), along, w - 0.09, 9.0, Shaped.THICK + (0.22 if thick else 0.01))
	q.p = [snappedf(x - c0.x, 0.001), snappedf(float(q.p[1]) - c0.y * b.e, 0.001)]
	q.merge({"t": t, "wide": snappedf(w, 0.001), "v": snappedf(f - y, 0.001)}, true)
	return q


## Чему башня помешает: [от, до по килю, почему, на сколько радиусов держаться дальше].
static func _busy(s: Yard.Ship, side: float, y0: float, y1: float) -> Array:
	var out := []
	for p in s.other:
		match str(p.data.form):
			"turret":
				if int(p.data.side) == int(side) and float(p.data.y) - 0.6 < y1 and float(p.data.y) + float(p.data.v) > y0:
					out.append([float(p.data.x) - float(p.data.r) + 0.15, float(p.data.x) + float(p.data.r) - 0.15, Lang.t("Башня здесь уже стоит"), 1.0])
			"net":
				if float(p.data.side) == side:
					var o := _local(s, p)
					var a := (o * G.vec(p.data.q[0])).x
					var b := (o * G.vec(p.data.q[1])).x
					out.append([minf(a, b), maxf(a, b), Lang.t("Мешают ванты: сдвинь башню"), 0.95])
			"mech":
				var at := _local(s, p).origin
				if at.z * side > 0.0 and str(p.data.kind) == "davit":
					out.append([at.x - 1.0, at.x + 1.0, Lang.t("Мешает шлюпбалка: сдвинь башню"), 1.0])
	return out


static func _local(s: Yard.Ship, p: Build.Piece) -> Transform3D:
	return s.xf.affine_inverse() * (p.xf if s.host == null else s.host.global_transform * p.xf)


static func _flat(l: Variant) -> Array:
	var out := []
	for p: Vector2 in l:
		out.append(snappedf(p.x, 0.001))
		out.append(snappedf(p.y, 0.001))
	return out


static func _pairs(l: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in l.size() / 2:
		out.append(Vector2(l[i * 2], l[i * 2 + 1]))
	return out


## Круглый пол без той части, где судно.
static func _slab(c: Vector2, r: float, hull: PackedVector2Array, c0: Vector2) -> Array:
	var p := PackedVector2Array()
	for i in 28:
		p.append(c + Vector2(sin(TAU * i / 28.0), cos(TAU * i / 28.0)) * r)
	if not hull.is_empty():
		var best := PackedVector2Array()
		for q in Geometry2D.clip_polygons(p, hull):
			if not Geometry2D.is_polygon_clockwise(q) and _area(q) > _area(best):
				best = q
		if best.is_empty():
			for q in Geometry2D.clip_polygons(p, hull):
				if _area(q) > _area(best):
					best = q
		p = best
	return _flat(Transform2D(0.0, -c0) * p)


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) * 0.5


## Линия борта внутри круга.
static func _chord(b: Flank, c: Vector2, r: float, y: float, c0: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var a := b.arc(c, r, y, 0.05)
	var p := c + Vector2(sin(a.x), cos(a.x)) * r
	var q := c + Vector2(sin(a.y), cos(a.y)) * r
	out.append(p - c0)
	if p.y < b.edge(p.x + 0.1, y) - 0.12:
		out.append(Vector2(b.aft(y) + 0.05, b.edge(b.aft(y) + 0.05, y) - 0.05) - c0)
	out.append(q - c0)
	return out


## Лаз в полу и лестница к нему: половина круга к носу - лаз, за лестницей - пол.
static func _ladder(c: Vector2, r: float, below: Dictionary, above: Dictionary) -> Array:
	var q0 := minf(0.0, r * 0.62 - 0.56)
	var hole := PackedVector2Array([c + Vector2(-0.10, q0), c + Vector2(0.64, q0), c + Vector2(0.64, q0 + 0.70), c + Vector2(-0.10, q0 + 0.70)])
	var best := PackedVector2Array()
	# Лаз целиком внутри круга режем с тонкой щелью до края: пол остаётся одним куском без дыр, иначе лаз пропал бы.
	var m := q0 + 0.35
	var cut := PackedVector2Array([hole[0], hole[1], c + Vector2(0.64, m - 0.002), c + Vector2(r + 0.3, m - 0.002), c + Vector2(r + 0.3, m + 0.002), c + Vector2(0.64, m + 0.002), hole[2], hole[3]])
	for p in Geometry2D.clip_polygons(_pairs(above.f), cut):
		if _area(p) > _area(best) and not Geometry2D.is_polygon_clockwise(p):
			best = p
	if _area(best) > 0.4:
		above.f = _flat(best)
		above.hatch = _flat(hole)
	return [snappedf(c.x - 0.10, 0.001), snappedf(c.y + q0 + 0.35, 0.001), below.v, snappedf(float(below.v) + float(below.H), 0.001)]


## Кольцо для перил или балкона: внутренний и наружный край, столбики.
static func _hoop(c: Vector2, r0: float, r1: float, a0: Vector2, a1: Vector2, side: float, style: int) -> Dictionary:
	var len := (a1.y - a1.x) * r1
	var bays := maxi(2, roundi(len / 0.95))
	var m := bays * maxi(2, ceili(len / bays / 0.26))
	var i_ := []
	var o_ := []
	var posts := []
	for k in m + 1:
		var u := lerpf(a0.x, a0.y, float(k) / m)
		var w := lerpf(a1.x, a1.y, float(k) / m)
		i_.append_array([snappedf(c.x + sin(u) * r0, 0.001), snappedf((c.y + cos(u) * r0) * side, 0.001)])
		o_.append_array([snappedf(c.x + sin(w) * r1, 0.001), snappedf((c.y + cos(w) * r1) * side, 0.001)])
		if k % (m / bays) == 0:
			posts.append(k)
	return {"i": i_, "o": o_, "posts": posts, "h": Balcony.HIGH, "style": style}


## Балкон вокруг яруса и выходы на него. Возвращает, сколько ещё уйдёт досок.
static func _walk(d: Dictionary, b: Flank, c0: Vector2, floors: Array[float], modes: Array, o: Dictionary) -> int:
	var t := clampi(int(o.get("tier", 0)), 0, int(d.tiers) - 1)
	var T: Dictionary = d.st[t]
	var dep := clampf(float(o.get("dep", WALK)), 0.6, 1.2)
	# Башня отклонена вместе с кормой: над балконом с той стороны стена нависает, и там он шире, чтобы стоять в полный рост.
	var lean := Vector2(float(T.c[2]) - float(T.c[0]), float(T.c[3]) - float(T.c[1])) * minf(1.76 / float(T.H), 1.0)
	dep = clampf(dep, minf(Jamb.BODY + 0.10 + maxf(0.0, -lean.x) * 0.75, 1.15), 1.2)
	var c := Vector2(T.c[0], T.c[1])
	var m: Dictionary = modes[t]
	var r0 := float(T.r) + 0.02
	var r1 := float(T.r) + dep
	var a0 := Vector2(-PI, PI)
	var a1 := a0
	if m.wall or m.deck:
		a0 = b.arc(c0 + c, r0, floors[t], 0.02)
		a1 = b.arc(c0 + c, r1, floors[t], 0.02)
	# Транец и борт выше пола отклоняются: перила кончаются у них, а не внутри судна.
	var lim := a1
	if m.wall:
		for h: float in [0.5, 1.0]:
			var q := b.arc(c0 + c, r1, floors[t] + h, 0.01)
			lim = Vector2(maxf(lim.x, q.x), minf(lim.y, q.y))
	var w := _hoop(c, r0, r1, a0, a1, float(d.side), clampi(int(o.get("style", d.style)), 0, Balcony.STYLES.size() - 1))
	w.t = t
	w.v = T.v
	w.dep = dep
	var many := (w.o as Array).size() / 2 - 1
	if lim.x > a1.x + 0.02 or lim.y < a1.y - 0.02:
		w.cut = [snappedf((lim.x - a1.x) / (a1.y - a1.x) * many, 0.01), snappedf((lim.y - a1.x) / (a1.y - a1.x) * many, 0.01)]
	# Подкосы стоят на теле башни под полом балкона.
	var feet := []
	for i: int in w.posts:
		var th := lerpf(a0.x, a0.y, float(i) / ((w.i as Array).size() / 2 - 1))
		feet.append(snappedf(th, 0.001))
	w.feet = feet
	# Выходы - в пролётах, за которыми балкон, поровну по дуге.
	var able := []
	var least := 1e3
	var next := -1
	for i in (T.k as Array).size():
		var mid := (float(T.b[i]) + float(T.b[i + 1])) * 0.5
		var over := lean.x * sin(mid) + lean.y * cos(mid)
		var wide := (0.40 + 0.60) / float(T.r)  # от косяка до конца балкона - свободное место
		if T.k[i] == "win" and dep - 0.10 - maxf(0.0, over) > Jamb.BODY - 0.08 and (m.wall == false and not m.deck or mid > lim.x + wide and mid < lim.y - wide):
			# Стена клонится и вдоль самой двери: в свету остаётся меньше, чем на полу.
			var lat := absf(lean.x * cos(mid) - lean.y * sin(mid))
			if 2.0 * float(T.r) * sin((float(T.b[i + 1]) - float(T.b[i])) * 0.5) - 0.13 - lat > 0.62:
				able.append(i)
			elif lat < least:
				least = lat
				next = i
	if able.is_empty() and next >= 0:
		able.append(next)
	var n := clampi(int(o.get("n", 1)), 1, maxi(1, able.size()))
	for k in n if not able.is_empty() else 0:
		T.k[able[clampi(floori((k + 0.5) * able.size() / n), 0, able.size() - 1)]] = "exit"
	w.n = n
	w.order = {"n": n, "tier": t, "dep": dep, "style": w.style}
	d.walk = w
	return ceili((a1.y - a1.x) * r1 * (1.4 + dep * 1.6))


## Цвета под стать судну: как у его галерей, а нет их - по верхним поясам борта. У некрашеного судна башня из голого дерева.
static func _tone(s: Yard.Ship, x: float, y: float) -> Dictionary:
	var set := {}
	for p in s.other:
		if p.data.form == "balcony" and p.data.has("paints") and (set.is_empty() or not p.data.get("only", false)):
			set = (p.data.paints as Dictionary).duplicate()
	var near := {}
	for p in s.skins:
		if p.data.has("paint") and int(p.data.row) < 1000 and int(p.data.side) != 0 and absf((float(p.data.at[0]) + float(p.data.at[1])) * 0.5 - x) < 1.4 and int(p.data.row) >= s.rows() - 2 + roundi((y - s.stations[0].h) / Yard.BELT):
			near[p.data.paint] = int(near.get(p.data.paint, 0)) + 1
	if set.is_empty() and near.is_empty():
		return {}
	var wall := "4f8f8a"
	var most := 0
	for c: String in near:
		if int(near[c]) > most and c != "f1e3c6":
			most = near[c]
			wall = c
	wall = str(set.get("wall", wall))
	return {"wall": wall, "frieze": wall, "post": "f1e3c6", "leg": "f1e3c6", "arch": "f1e3c6", "rim": "d99a35", "knee": "d99a35", "cornice": "d99a35", "belt": "d99a35", "rib": "d99a35", "dome": wall if Color(wall).b > Color(wall).r else "4f8f8a", "corbel": wall, "carve": "d99a35", "frame": "f1e3c6", "door": "c98a4b"}


## Стоит ли стена башни на этой высоте.
static func level(d: Dictionary, y: float) -> bool:
	return y > float(d.y) - 0.5 and y < float(d.y) + float(d.v) - 0.3


## Накрывает ли башня эту точку (в осях киля) на высоте палубы y.
static func covers(d: Dictionary, y: float, q: Vector3) -> bool:
	for h: Array in d.hole:
		if h[0] != "gate" and y > float(h[4]) - 0.5 and y < float(h[5]) - 0.3 and Vector2(q.x - float(h[1]), q.z * float(d.side) - float(h[2])).length() < float(h[3]) + 0.02:
			return true
	return false


# --- что мешает


## Детали, которые надо снять, чтобы башня встала и в неё можно было войти. Обрезки досок вернёт на место settle.
static func blocks(s: Yard.Ship, was: Dictionary) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	if not was.has("data"):
		return out
	for p in s.skins + s.inner + s.trims + s.bulks + s.other:
		if p.data.form != "turret" and _cut(s, p, was.data.hole, float(was.data.side))[0]:
			out.append(p)
	return out


static func _key(p: Dictionary) -> String:
	return "%s/%s/%s/%s/%s" % [p.get("form", ""), p.get("row", ""), p.get("side", ""), p.get("at", [""])[0], p.get("y", "")]


## Задета ли деталь и что от неё останется: [да или нет, куски]. Место куска - в осях киля.
static func _cut(s: Yard.Ship, p: Build.Piece, holes: Array, side: float) -> Array:
	match str(p.data.form):
		"skin", "inner", "trim", "port":
			return _saw(s, p, holes, side)
		"cap":
			return [false, []] if p.data.has("crest") else _crop(s, p, holes, side)
		"balcony":
			return _short(s, p, holes, side)
		"mech":
			return _haul(s, p, holes, side)
		"bulk":
			for h: Array in holes:
				if h[0] == "disc" and absf(float(p.data.x) - float(h[1])) < float(h[3]) and float(p.data.y1) > float(h[4]) + 0.1 and float(p.data.y0) < float(h[5]) and p.size.z * 0.5 > float(h[2]) - sqrt(maxf(0.0, float(h[3]) * float(h[3]) - pow(float(p.data.x) - float(h[1]), 2.0))) + 0.05:
					return [true, []]
	return [false, []]


## Якорь с этого места перевешивают рядом.
static func _haul(s: Yard.Ship, p: Build.Piece, holes: Array, side: float) -> Array:
	if not str(p.data.kind).begins_with("anchor"):
		return [false, []]
	var o := _local(s, p)
	for h: Array in holes:
		if h[0] in ["gate", "slot"] or o.origin.z * side < 0.0 or absf(o.origin.x - float(h[1])) > float(h[3]) + 0.6:
			continue
		var b := Flank.new(s, side, float(h[1]) - 3.0, float(h[1]) + 3.0)
		var step := float(h[3]) + 0.75
		var x := float(h[1]) + step
		if o.origin.x < float(h[1]) or x > Yard.nose(s) - 0.2:
			x = float(h[1]) - step
		var y0 := b.brim(o.origin.x)
		var y1 := b.brim(x)
		o.origin = Vector3(x, o.origin.y + y1 - y0, o.origin.z + (b.edge(x, y1) - b.edge(o.origin.x, y0)) * side)
		return [true, [_entry(p, o, p.size, p.data.duplicate(true))]]
	return [false, []]


static func _hits(h: Array, side: float, q: Vector3, slack := 0.0) -> bool:
	if h[0] == "gate":
		return q.z * side > 0.3 and q.x > float(h[1]) + slack and q.x < float(h[2]) - slack
	if h[0] == "slot":
		# Дверь на балкон: проём поперёк борта в любом месте контура, h[6], h[7] - куда идёт борт.
		var d := Vector2(q.x - float(h[1]), q.z * side - float(h[2]))
		return absf(d.x * float(h[6]) + d.y * float(h[7])) < float(h[3]) - slack and absf(d.x * float(h[7]) - d.y * float(h[6])) < 0.6
	return Vector2(q.x - float(h[1]), q.z * side - float(h[2])).length() < float(h[3]) - slack


static func _entry(p: Build.Piece, xf: Transform3D, size: Vector3, data: Dictionary) -> Dictionary:
	return {"item": p.item, "xf": G.xf_arr(xf), "size": G.arr(size), "data": data, "src": _key(p.data)}


## Доску пилят по краям проёма, а ту, что стоит поперёк порога или притолоки, - ещё и вдоль.
static func _saw(s: Yard.Ship, p: Build.Piece, holes: Array, side: float) -> Array:
	var gates := holes.filter(func(h: Array) -> bool: return h[0] != "body")
	if int(p.data.side) != 0 and int(p.data.side) != int(side) and holes[0][0] != "slot" :
		return [false, []]
	if int(p.data.get("row", 0)) >= 1000 and _local(s, p).origin.x < 0.0:
		return [false, []]  # корму не пилят, а поперечный пояс на носу дугой проходит сквозь башню бака и загородил бы вход
	var port: bool = p.data.form == "port"
	if gates.is_empty() and not port:
		return [false, []]
	var t := _local(s, p)
	var reach := p.size.x * 0.5
	if not holes.any(func(h: Array) -> bool: return absf(t.origin.x - float(h[1])) < reach + 2.2 or h[0] == "slot"):
		return [false, []]
	var e: Array = p.data.e
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for i in e.size() / 6:
		lo.append(t * Vector3(e[i * 6], e[i * 6 + 1], e[i * 6 + 2]))
		hi.append(t * Vector3(e[i * 6 + 3], e[i * 6 + 4], e[i * 6 + 5]))
	if port:
		return _patch(s, p, holes, side, t, lo, hi)
	var list := [[lo, hi, 0.0, 1.0, p.data.get("tips", [0.0, 0.0])]]
	var hit := false
	for h: Array in gates:
		var next := []
		for q: Array in list:
			var got := _slit(q, h, side)
			hit = hit or got.size() != 1 or got[0] != q
			next.append_array(got)
		list = next
	return [hit, _boards(s, p, t, list) if hit else []]


## Пушечный люк под башней зашивают двумя досками тех же поясов.
static func _patch(s: Yard.Ship, p: Build.Piece, holes: Array, side: float, t: Transform3D, lo: PackedVector3Array, hi: PackedVector3Array) -> Array:
	var y := t.origin.y - Shaped.KEEL.x * 0.5
	if not holes.any(func(h: Array) -> bool: return h[0] in ["body", "disc"] and absf(t.origin.x - float(h[1])) < p.size.x * 0.5 + float(h[3]) + 0.05 and y > float(h[4]) - 0.5 and y < float(h[5])):
		return [false, []]
	if absf(hi[0].z) + hi[0].y < absf(lo[0].z) + lo[0].y or hi[0].y < lo[0].y:
		var w := lo
		lo = hi
		hi = w
	var mid := PackedVector3Array()
	for i in lo.size():
		mid.append((lo[i] + hi[i]) * 0.5)
	var out := []
	for k in 2:
		var d := {"form": "skin", "keel": s.rid, "at": p.data.at, "side": p.data.side, "row": int(p.data.row) + k, "e": [], "tips": [0.0, 0.0]}
		for q in s.skins:
			if q.data.form == "skin" and int(q.data.row) == int(d.row) and int(q.data.side) == int(d.side) and q.data.has("paint"):
				d.paint = q.data.paint
				if q.data.has("lining"):
					d.lining = q.data.lining
				break
		var like := Shipwright._piece(p.item, p.xf, p.size, d)
		var list := [[lo if k == 0 else mid, mid if k == 0 else hi, 0.0, 1.0, [0.0, 0.0]]]
		for h: Array in holes:
			if h[0] == "body":
				continue
			var next := []
			for q: Array in list:
				next.append_array(_slit(q, h, side))
			list = next
		for r: Dictionary in _boards(s, like, t, list):
			r.src = _key(p.data)
			out.append(r)
	return [true, out]


## Куски доски - готовыми деталями.
static func _boards(s: Yard.Ship, p: Build.Piece, t: Transform3D, list: Array) -> Array:
	var out := []
	var inv := t.affine_inverse()
	for q: Array in list:
		var own := Yard.Ship.new()
		own.rid = s.rid
		own.xf = t
		# Точки взяты с середины толщины, а доску по ним кладут лицом наружу: без сдвига кусок выступал бы из ряда.
		var down := Transform3D(Basis.IDENTITY, Vector3(0, -Shaped.THICK * 0.5, 0)) * inv
		var r := Yard._ribbon(own, down * (q[0] as PackedVector3Array), down * (q[1] as PackedVector3Array), Vector3.UP)
		var d: Dictionary = p.data.duplicate(true)
		for k: String in ["hack", "ver"]:
			d.erase(k)
		d.e = r.data.e
		d.tips = q[4]
		var a := float(p.data.at[0])
		var b := float(p.data.at[1])
		if absf(a) < 1e4:
			d.at = [snappedf(lerpf(a, b, q[2]), 0.01), snappedf(lerpf(a, b, q[3]), 0.01)]
		if t.basis.x.dot((r.xf as Transform3D).basis.x) < 0.0:
			d.tips = [d.tips[1], d.tips[0]]
			d.at = [d.at[1], d.at[0]] if absf(a) < 1e4 and d.at[0] > d.at[1] else d.at
		d.n = 1
		d.pegs = 1
		out.append(_entry(p, r.xf, r.size, d))
	return out


## Один кусок доски и один проём: [нижняя кромка, верхняя, начало и конец долями доски, острота концов].
static func _slit(q: Array, h: Array, side: float) -> Array:
	var lo: PackedVector3Array = q[0]
	var hi: PackedVector3Array = q[1]
	var far := PackedFloat32Array([0.0])
	for i in range(1, lo.size()):
		far.append(far[-1] + (lo[i] + hi[i]).distance_to(lo[i - 1] + hi[i - 1]) * 0.5)
	var L := far[-1]
	var y0 := (float(h[3]) if h[0] == "gate" else float(h[4])) + Shaped.KEEL.x * 0.5
	var y1 := (float(h[4]) if h[0] == "gate" else float(h[5])) + Shaped.KEEL.x * 0.5
	var bad := func(u: float, slack := 0.0) -> bool:
		var a := Yard._along(lo, far, u)
		var b := Yard._along(hi, far, u)
		return maxf(a.y, b.y) > y0 + 0.012 + slack and minf(a.y, b.y) < y1 - 0.012 - slack and _hits(h, side, (a + b) * 0.5, slack)
	var from := -1
	var to := -1
	var real := false
	for k in 49:
		if bad.call(L * k / 48.0):
			from = k if from < 0 else from
			to = k
			real = real or bad.call(L * k / 48.0, 0.02)  # обрезок, что кончается ровно у проёма, второй раз не пилим
	if not real:
		return [q]
	var a := L * from / 48.0
	var b := L * to / 48.0
	if from > 0:
		var w := L * (from - 1) / 48.0
		for k in 6:
			if bad.call((a + w) * 0.5):
				a = (a + w) * 0.5
			else:
				w = (a + w) * 0.5
	if to < 48:
		var w := L * (to + 1) / 48.0
		for k in 6:
			if bad.call((b + w) * 0.5):
				b = (b + w) * 0.5
			else:
				w = (b + w) * 0.5
	# Концы досок у кормы идут наискось, а край проёма отвесный: у нижней и верхней кромки рез в своём месте.
	var edge := func(line: PackedVector3Array, u: float) -> float:
		if h[0] != "gate" or u < 0.001 or u > L - 0.001:
			return u
		var x := ((Yard._along(lo, far, u) + Yard._along(hi, far, u)) * 0.5).x
		for k in 4:
			var d := (Yard._along(line, far, minf(u + 0.02, L)) - Yard._along(line, far, maxf(u - 0.02, 0.0))).x / 0.04
			if absf(d) < 0.2:
				break
			u = clampf(u + (x - Yard._along(line, far, u).x) / d, 0.0, L)
		return u
	var out := []
	var part := func(u0: float, u1: float, tips: Array, cut: int) -> void:
		var ends := [edge.call(lo, u0), edge.call(lo, u1), edge.call(hi, u0), edge.call(hi, u1)]
		var l2 := PackedVector3Array()
		var h2 := PackedVector3Array()
		var wide := 0.0
		for c in 5:
			var p0 := Yard._along(lo, far, lerpf(ends[0], ends[1], c / 4.0))
			var p1 := Yard._along(hi, far, lerpf(ends[2], ends[3], c / 4.0))
			if cut != 0:
				# Полоска ниже порога или выше притолоки.
				var k := clampf(((y0 if cut < 0 else y1) - p0.y) / (p1.y - p0.y if absf(p1.y - p0.y) > 0.01 else 0.01), 0.0, 1.0)
				var m := p0.lerp(p1, k)
				if (p0.y < p1.y) == (cut < 0):
					p1 = m
				else:
					p0 = m
			l2.append(p0)
			h2.append(p1)
			wide = maxf(wide, p0.distance_to(p1))
		if cut == 0 or wide > 0.03:
			out.append([l2, h2, lerpf(q[2], q[3], u0 / L), lerpf(q[2], q[3], u1 / L), tips])
	if a > 0.05:
		part.call(0.0, a, [q[4][0], 0.0], 0)
	if L - b > 0.05:
		part.call(b, L, [0.0, q[4][1]], 0)
	var mid := Yard._along(lo, far, (a + b) * 0.5)
	var mid2 := Yard._along(hi, far, (a + b) * 0.5)
	if minf(mid.y, mid2.y) < y0 - 0.03:
		part.call(a, b, [0.0, 0.0], -1)
	if maxf(mid.y, mid2.y) > y1 + 0.03:
		part.call(a, b, [0.0, 0.0], 1)
	return out


## Гнутый брус вдоль борта: планширь и вельс расходятся перед башней.
static func _crop(s: Yard.Ship, p: Build.Piece, holes: Array, side: float) -> Array:
	if int(p.data.side) != int(side):
		return [false, []]
	var t := _local(s, p)
	var e: Array = p.data.e
	var pts := PackedVector3Array()
	for i in e.size() / 3:
		pts.append(Vector3(e[i * 3], e[i * 3 + 1], e[i * 3 + 2]))
	var list := [pts]
	var hit := false
	var post := PackedVector3Array()
	for i in (p.data.get("post", []) as Array).size() / 3:
		post.append(Vector3(p.data.post[i * 3], p.data.post[i * 3 + 1], p.data.post[i * 3 + 2]))
	for h: Array in holes:
		if h[0] == "body":
			continue
		var y0 := (float(h[3]) if h[0] == "gate" else float(h[4])) + Shaped.KEEL.x * 0.5
		var y1 := (float(h[4]) if h[0] == "gate" else float(h[5])) + Shaped.KEEL.x * 0.5
		var pad := 0.07 if h[0] in ["gate", "slot"] else 0.0
		var big := h.duplicate()
		if h[0] == "gate":
			big[1] = float(h[1]) - pad
			big[2] = float(h[2]) + pad
		elif h[0] == "slot":
			big[3] = float(h[3]) + pad
		var next := []
		for q: PackedVector3Array in list:
			var run := PackedVector3Array()
			var last := q[0]
			for i in q.size():
				# Кромка проёма приходится между точками: ищем её шагом в пару сантиметров.
				var m := 1 if i == q.size() - 1 else maxi(1, ceili(q[i].distance_to(q[i + 1]) / 0.03))
				for c in m:
					var w := q[i] if i == q.size() - 1 else q[i].lerp(q[i + 1], float(c) / m)
					var k := t * w
					if k.y > y0 - 0.02 and k.y < y1 + 0.02 and _hits(big, side, k):
						hit = true
						if not run.is_empty() and run[-1].distance_to(last) > 0.004:
							run.append(last)  # брус доходит до самого косяка
						if run.size() > 1:
							next.append(run)
						run = PackedVector3Array()
					elif c == 0 or run.is_empty() or c == m - 1:
						run.append(w)
					last = w
			if run.size() > 1:
				next.append(run)
		list = next
		if h[0] == "disc":
			for i in range(post.size() - 1, -1, -1):
				var k := t * post[i]
				if k.y > y0 and _hits(h, side, k):
					hit = true
					post.remove_at(i)
	if not hit:
		return [false, []]
	var out := []
	for q: PackedVector3Array in list:
		var long := 0.0
		for i in range(1, q.size()):
			long += q[i].distance_to(q[i - 1])
		if long < 0.12:
			continue
		var d: Dictionary = p.data.duplicate(true)
		d.erase("ver")
		d.e = []
		for w in q:
			d.e.append_array([snappedf(w.x, 0.001), snappedf(w.y, 0.001), snappedf(w.z, 0.001)])
		d.erase("post")
		if out.is_empty() and post.size() > 1:
			d.post = []
			for w in post:
				d.post.append_array([snappedf(w.x, 0.001), snappedf(w.y, 0.001), snappedf(w.z, 0.001)])
		out.append(_entry(p, t, p.size, d))
	return [true, out]


## Прежняя галерея или перила на этом месте укорачиваются до башни.
static func _short(s: Yard.Ship, p: Build.Piece, holes: Array, side: float) -> Array:
	var only: bool = p.data.get("only", false)
	var y := float(p.data.y)
	var t := _local(s, p)
	var ins := Balcony._pts(p.data.i)
	var outs := Balcony._pts(p.data.o)
	var far := PackedFloat32Array([0.0])
	for i in range(1, ins.size()):
		far.append(far[-1] + ((ins[i] + outs[i]) * 0.5 if only else ins[i]).distance_to((ins[i - 1] + outs[i - 1]) * 0.5 if only else ins[i - 1]))
	var free := PackedByteArray()
	free.resize(ins.size())
	free.fill(1)
	var hit := false
	for h: Array in holes:
		if h[0] in ["gate", "slot"] or y > float(h[5]) - 0.3 or y + (0.4 if only else float(p.data.get("tall", Balcony.ROOM)) - 0.6) < float(h[4]):
			continue
		var wide := h.duplicate()
		wide[3] = float(h[3]) + (0.03 if only else 0.0)
		for i in ins.size():
			if _hits(wide, side, t * ins[i]) or _hits(wide, side, t * outs[i]):
				free[i] = 0
				hit = hit or _hits(wide, side, t * ins[i], 0.17) or _hits(wide, side, t * outs[i], 0.17)
	if not hit:
		return [false, []]
	var out := []
	var c := Balcony.path(s, y)
	var own: bool = p.data.has("x") or p.data.get("over", false) or Balcony.at(c, float(p.data.a)).distance_to((t * ins[0]) * Vector3(1, 0, 1)) > 0.35
	if own:
		c = {"p": PackedVector3Array(), "u": far, "marks": PackedFloat32Array()}
		for i in ins.size():
			c.p.append((t * ((ins[i] + outs[i]) * 0.5 if only else ins[i])) * Vector3(1, 0, 1))
		for i: int in p.data.posts:
			c.marks.append(far[i])
	var i := 0
	while i < ins.size():
		if free[i] == 0:
			i += 1
			continue
		var k := i
		while k < ins.size() - 1 and free[k + 1] == 1:
			k += 1
		# Галерея кончается дугой и заходит под башню, перила упираются в её стену.
		var a := far[i] - (0.0 if i == 0 else 0.10 if only else 0.06)
		var b := far[k] + (0.0 if k == ins.size() - 1 else 0.10 if only else 0.06)
		if not own:
			a = lerpf(float(p.data.a), float(p.data.b), maxf(a, 0.0) / far[-1])
			b = lerpf(float(p.data.a), float(p.data.b), minf(b, far[-1]) / far[-1])
		i = k + 1
		if b - a < (0.35 if only else 0.8):
			continue
		var o: Dictionary = p.data.duplicate(true)
		o.a = maxf(a, 0.0)
		o.b = b
		o.doors = (o.get("doors", []) as Array).filter(func(q: Dictionary) -> bool: return float(q.u) > a + 0.5 and float(q.u) < b - 0.5)
		var r := Balcony.build(s, c, o)
		if r.data.has("t") and Yard.transom(s):
			# Конец у самого угла кормы наклоняется вместе с транцем, а не к ближнему борту.
			var g := Flank.new(s, side, -s.len(), -s.len() * 0.3)
			var high := y + float(r.data.get("tall", Balcony.ROOM))
			var o0 := s.xf.affine_inverse() * (r.xf as Transform3D).origin
			for n in (r.data.t as Array).size() / 2:
				if o0.x + float(r.data.i[n * 2]) < g.aft(y) + 0.08:
					r.data.t[n * 2] = snappedf(g.aft(high) - g.aft(y), 0.001)
					r.data.t[n * 2 + 1] = 0.0
		if p.data.has("x"):
			r.data.x = p.data.x
			if p.data.has("gap"):
				r.data.gap = clampi(int(p.data.gap), 0, (r.data.posts as Array).size() - 2) if (r.data.posts as Array).size() > 2 else 0
		out.append(_entry(p, s.xf.affine_inverse() * (r.xf as Transform3D), r.size, r.data))
	return [true, out]


## Какие места пояса j в этом пролёте заняты проходом в башню: доски туда не кладут, и дырой это не считается.
static func spans(s: Yard.Ship, i: int, j: int, side: float) -> Array:
	var out := []
	for p in s.other:
		if p.data.form != "turret" or float(p.data.side) != side:
			continue
		var rows := s.rows()
		var lo := Yard._bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j, rows)).y - Shaped.KEEL.x * 0.5
		var hi := Yard._bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 1, rows)).y - Shaped.KEEL.x * 0.5
		for h: Array in p.data.hole:
			if h[0] == "body":
				continue
			var gate: bool = h[0] == "gate"
			var y0 := float(h[3] if gate else h[4])
			var y1 := float(h[4] if gate else h[5])
			if minf(hi, y1) - maxf(lo, y0) < 0.06:
				continue
			var y := clampf((lo + hi) * 0.5, y0, y1)
			var x0 := float(h[1])
			var x1 := float(h[2])
			if not gate:
				var reach := sqrt(maxf(0.0, float(h[3]) * float(h[3]) * (1.0 - SINK * SINK)))
				x0 = float(h[1]) - reach
				x1 = float(h[1]) + reach
			var a := s.stations[i]
			var b := s.stations[i + 1]
			var xa := float(a.x) + Shaped.fore(a, y)
			var xb := float(b.x) + Shaped.fore(b, y)
			var from := lerpf(float(a.x), float(b.x), clampf((x0 - xa) / maxf(xb - xa, 0.05), 0.0, 1.0))
			var to := lerpf(float(a.x), float(b.x), clampf((x1 - xa) / maxf(xb - xa, 0.05), 0.0, 1.0))
			if to - from > 0.02:
				out.append(Vector2(from, to))
	return out


## Деталь поставлена: разобрать, что ещё мешает, и вернуть обрезки досок по краям проёма.
static func settle(s: Yard.Ship, data: Dictionary) -> void:
	var again: Array = data.get("again", [])
	data.erase("again")
	carve(s, data.hole, float(data.side), again)
	_clear(s, data)
	var side := float(data.side)
	var c0 := Vector2(float(data.x), 0.0)
	for h: Array in data.hole:
		if h[0] == "body":
			c0 = Vector2(float(h[1]), float(h[2]) * side)
			break
	var by := {}
	for g: Dictionary in data.gates:
		if not by.has(float(g.v)):
			by[float(g.v)] = []
		(by[float(g.v)] as Array).append([c0 + Vector2(g.p[0], g.p[1]), Vector2(0, -side)])
	for v: float in by:
		Jamb.make_way(s, by[v], float(data.y) + v)
	Yard.touch()


## Вырезать в судне проёмы: задетое снимается, обрезки встают на место. again - обрезки того, что сняли заранее.
static func carve(s: Yard.Ship, holes: Array, side: float, again: Array = []) -> void:
	var fresh := []
	for p in s.skins + s.inner + s.trims + s.bulks + s.other:
		if p.data.form == "turret":
			continue
		var got := _cut(s, p, holes, side)
		if got[0]:
			var k := _key(p.data)
			again = again.filter(func(e: Dictionary) -> bool: return e.src != k)
			fresh.append_array(got[1])
			Yard.drop(p, s.host)
	_nip(s, holes, side)
	for e: Dictionary in again + fresh:
		var xf := s.xf * G.arr_xf(e.xf).orthonormalized()
		if s.host:
			s.host.attach(e.item, xf, G.vec(e.size), e.data)
		else:
			G.build.add(e.item, xf, G.vec(e.size), e.data)
	Yard.touch()


## Помнит ли башня целый пояс, от которого этот кусок: тот же ряд, и накрывает его весь. Такой кусок больше не пилят и целым не считают:
## край реза от записи к записи ходит на долю миллиметра, и проём по нему находился бы снова.
static func _kept(whole: Array, d: Dictionary) -> bool:
	return int(d.get("row", 0)) >= 1000 and whole.any(func(e: Dictionary) -> bool: return int(e.data.row) == int(d.row) and float(e.data.at[0]) < float(d.at[0]) + 0.02 and float(e.data.at[1]) > float(d.at[1]) - 0.02)


## Лишнее из памяти прочь: один раз в неё попал и обрезок, см. _kept.
static func _tidy(d: Dictionary) -> void:
	if not d.has("whole"):
		return
	var all: Array = (d.whole as Array).duplicate()
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.data.at[1]) - float(a.data.at[0]) > float(b.data.at[1]) - float(b.data.at[0]))
	var out := []
	for e: Dictionary in all:
		if not _kept(out, e.data):
			out.append(e)
	d.whole = out


## Башня из прежней записи: тогда передний пояс бака под нею не резали, и войти в неё было нельзя. Режем при загрузке, а целый пояс башня
## запоминает. Во второй раз резать уже нечего.
static func mend(all: Array) -> void:
	for t: Build.Piece in all.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "turret"):
		_tidy(t.data)
		var s := Yard.ship_of(t)
		if s == null:
			continue
		for p: Build.Piece in s.skins.duplicate():
			if int(p.data.get("row", 0)) < 1000 or _kept(t.data.get("whole", []), p.data):
				continue
			var got := _cut(s, p, t.data.hole, float(t.data.side))
			if not got[0]:
				continue
			var whole: Array = t.data.get_or_add("whole", [])
			whole.append(_entry(p, _local(s, p), p.size, p.data.duplicate(true)))
			Yard.drop(p, s.host)
			for e: Dictionary in got[1]:
				var xf := s.xf * G.arr_xf(e.xf).orthonormalized()
				if s.host:
					s.host.attach(e.item, xf, G.vec(e.size), e.data)
				else:
					G.build.add(e.item, xf, G.vec(e.size), e.data)
			Yard.touch()


## Концы шпангоутов, что торчали бы посреди башни над палубой, подрезают. Верх борта (top) при этом прежний.
static func _nip(s: Yard.Ship, holes: Array, side: float) -> void:
	var k := 1 if side > 0.0 else 0
	for p in s.ribs.duplicate():
		for h: Array in holes:
			if h[0] != "disc":
				continue
			var y := float(h[4]) - 0.03
			var q := Vector2(float(p.data.x) + Shaped.fore(p.data, y), Shaped.breadth(p.data, y) - Shaped.RIB.y * 0.5)
			if Shaped.reach(p.data, k) < y + 0.05 or q.distance_to(Vector2(h[1], h[2])) > float(h[3]) + 0.05:
				continue
			var d: Dictionary = p.data.duplicate(true)
			var nip: Array = d.get("nip", [99.0, 99.0])
			nip[k] = snappedf(y, 0.01)
			d.nip = nip
			Yard.replace(p, s.host, d)
			break


## Башню сняли: подрезанные концы шпангоутов снова в полный рост.
static func gone(q: Build.Piece) -> void:
	var s := Yard.ship_of(q)
	if s == null:
		return
	var k := 1 if int(q.data.side) > 0 else 0
	for p in s.ribs.duplicate():
		if p.data.has("nip") and float(p.data.nip[k]) < 90.0 and absf(float(p.data.x) - float(q.data.x)) < float(q.data.r) + 0.3:
			var d: Dictionary = p.data.duplicate(true)
			d.nip[k] = 99.0
			if minf(d.nip[0], d.nip[1]) > 90.0:
				d.erase("nip")
			Yard.replace(p, s.host, d)
	_tidy(q.data)
	for e: Dictionary in q.data.get("whole", []):
		var from := float(e.data.at[0])
		var to := float(e.data.at[1])
		for p in s.skins.duplicate():
			if int(p.data.get("row", 0)) == int(e.data.row) and float(p.data.at[0]) > from - 0.02 and float(p.data.at[1]) < to + 0.02:
				Yard.drop(p, s.host)
		if s.host:
			s.host.attach(e.item, s.xf * G.arr_xf(e.xf).orthonormalized(), G.vec(e.size), e.data)
		else:
			G.build.add(e.item, s.xf * G.arr_xf(e.xf).orthonormalized(), G.vec(e.size), e.data)
	if q.data.has("whole"):
		Yard.touch()
		s = Yard.ship_of(q)
		for p in s.other if s else [] as Array[Build.Piece]:
			if p != q and p.data.form == "turret":
				# Она резала уже обрезок, а теперь под нею снова целый пояс: его и запомнит.
				for e: Dictionary in q.data.whole:
					if (p.data.get("whole", []) as Array).any(func(o: Dictionary) -> bool: return _kept([e], o.data)):
						p.data.whole.append(e.duplicate(true))
				_tidy(p.data)
				carve(s, p.data.hole, float(p.data.side))  # на другом борту башня ещё стоит
	Yard.touch()


## Фонарь или пушка на месте башни остаются лежать рядом.
static func _clear(s: Yard.Ship, data: Dictionary) -> void:
	var all: Array = s.host.parts.duplicate() if s.host else []
	if s.host == null:
		var body: Array = (data.hole as Array).filter(func(h: Array) -> bool: return h[0] != "gate")[0]
		for id in G.build.structure.near(s.xf * Vector3(float(body[1]), float(data.y) + 1.0, float(body[2]) * float(data.side)), 6.0):
			all.append(G.build.parts.get(id))
	for p: Build.Piece in all:
		if p == null or not (p.fix == "lamp" or p.item == "cannon"):
			continue
		var o := _local(s, p).origin
		var y := o.y - Shaped.KEEL.x * 0.5 - float(data.y)
		if y < -0.2 or y > float(data.v) + 0.8:
			continue
		for h: Array in data.hole:
			if h[0] != "gate" and (Vector2(o.x - float(h[1]), o.z * float(data.side) - float(h[2])).length() < float(h[3]) + 0.1 or p.item == "cannon" and absf(o.x - float(h[1])) < float(h[3]) + 0.35 and o.z * float(data.side) > 0.0 and y < 1.4):
				var st := G.build.stack_of(p)
				var at := s.xf * (o * Vector3(1, 1, 0.4) + Vector3(0, 0.3, 0))
				Yard.drop(p, s.host)
				G.loose.drop(st, at, Vector3.ZERO)
				break


# --- вид


const DOME: Array = [Vector2(1.13, 0.02), Vector2(1.12, 0.09), Vector2(1.03, 0.20), Vector2(0.93, 0.36), Vector2(0.78, 0.52), Vector2(0.58, 0.66), Vector2(0.38, 0.77), Vector2(0.22, 0.86), Vector2(0.14, 0.95), Vector2(0.12, 1.04)]
const CONE: Array = [Vector2(1.18, 0.0), Vector2(1.16, 0.07), Vector2(0.94, 0.32), Vector2(0.99, 0.31), Vector2(0.72, 0.60), Vector2(0.77, 0.59), Vector2(0.48, 0.90), Vector2(0.53, 0.89), Vector2(0.24, 1.18), Vector2(0.28, 1.17), Vector2(0.10, 1.36)]
const CORBEL: Array = [Vector2(1.08, 0.0), Vector2(1.07, 0.08), Vector2(0.98, 0.15), Vector2(0.88, 0.30), Vector2(0.70, 0.48), Vector2(0.50, 0.64), Vector2(0.33, 0.78), Vector2(0.22, 0.89), Vector2(0.16, 1.0)]


static func _at(d: Dictionary, x: float, v: float, q: float) -> Vector3:
	return Vector3(x, v + float(d.up), q * float(d.side))


## Точка стены яруса: угол от направления наружу, высота над полом, радиус.
static func _on(d: Dictionary, T: Dictionary, th: float, v: float, rho: float) -> Vector3:
	var k := v / float(T.H)
	return Vector3(lerpf(T.c[0], T.c[2], k) + sin(th) * rho, float(T.v) + v + float(d.up), (lerpf(T.c[1], T.c[3], k) + cos(th) * rho) * float(d.side))


static func _dir(d: Dictionary, th: float) -> Vector3:
	return Vector3(sin(th), 0, cos(th) * float(d.side))


## От какого до какого угла идёт стена на этой высоте яруса.
static func _lim(T: Dictionary, v: float) -> Vector2:
	var u := clampf(v / float(T.H), 0.0, 1.0) * LEVELS
	var i := mini(int(u), LEVELS - 1)
	return Vector2(T.a[i * 2], T.a[i * 2 + 1]).lerp(Vector2(T.a[i * 2 + 2], T.a[i * 2 + 3]), u - i)


static func soup(s: Shaped.Soup, d: Dictionary) -> void:
	_shell(s, d, d.cor, "corbel", Shaped.BOARD.darkened(0.04), true)
	if not s.far:
		_drops(s, d)
	var first: Dictionary = d.st[0]
	s.mark("belt")
	var foot := Vector2(d.cor[4], d.cor[5])
	_belt(s, d, first, foot.x, foot.y, -0.07, float(first.r) + 0.10, 0.085, 0.080, Shaped.DARK.lightened(0.10), 12.0, 0.75, true)
	for t in (d.st as Array).size():
		_storey(s, d, d.st[t], t)
	_floor(s, d, d.lid, float(d.v), "floor" if d.has("crown") else "ceil")
	if d.has("top"):
		_shell(s, d, d.top, "dome", Shaped.OAK, false)
		_knob(s, d)
		if d.get("back", false):
			_backing(s, d)
	for q: Dictionary in leaves(d, true):
		if q.has("jamb"):
			Jamb.soup(s, q.jamb, q.n, q.open)
		else:
			_leaf(s, q)
	if d.has("crown"):
		s.mark("rim")
		var last: Dictionary = d.st[-1]
		var l := _lim(last, float(last.H))
		_belt(s, d, last, l.x, l.y, float(last.H) - 0.03, float(last.r) + 0.06, 0.06, 0.07, Shaped.DARK.lightened(0.10))
		_rail(s, d, d.crown, float(d.v))
	if d.has("walk"):
		_gallery(s, d)
	for l: Array in d.get("climb", []):
		s.mark("ladder")
		var x := Vector3(0, 0, float(d.side))
		for e: float in [-0.24, 0.24]:
			Shaped._beam(s, PackedVector3Array([_at(d, l[0], float(l[2]), float(l[1]) + e), _at(d, l[0], float(l[3]) + 0.75, float(l[1]) + e)]), [x * 0.035, x * 0.035], [Vector3(0.03, 0, 0), Vector3(0.03, 0, 0)], Shaped.SAPWOOD.darkened(0.08), 18.0)
		var n := ceili((float(l[3]) + 0.6 - float(l[2])) / 0.30)
		for i in n:
			var v := float(l[2]) + 0.22 + i * 0.30
			Shaped._beam(s, PackedVector3Array([_at(d, l[0], v, float(l[1]) - 0.23), _at(d, l[0], v, float(l[1]) + 0.23)]), [Vector3(0.022, 0, 0), Vector3(0.022, 0, 0)], [Vector3(0, 0.022, 0), Vector3(0, 0.022, 0)], Shaped.SAPWOOD, 19.0)


## Поверхность вращения по кольцам [высота, радиус, середина, от угла, до угла]: купол, конус, кронштейн.
static func _shell(s: Shaped.Soup, d: Dictionary, rings: Array, name: String, col: Color, under: bool) -> void:
	var n := rings.size() / 6
	var whole := 0.0
	for i in n:
		whole = maxf(whole, float(rings[i * 6 + 5]) - float(rings[i * 6 + 4]))
	var m := maxi(4, roundi((9 if s.far else 14 if s.mid else 24) * whole / TAU))
	var rows := range(n) if not s.far else range(0, n, 3) + ([n - 1] if (n - 1) % 3 else [])
	var tint := Color(col.r, col.g, col.b, 1.0)
	for j in m:
		if j % 3 == 0:
			s.mark("%s:%d" % [name, j / 3])
		var c := tint * (0.95 + 0.07 * (j / 3 % 2)) if m > 9 else tint
		for ii in rows.size() - 1:
			var i: int = rows[ii]
			var k: int = rows[ii + 1]
			var p := []
			var nn := []
			var dark := []
			var dv := float(rings[k * 6]) - float(rings[i * 6])
			var dr := float(rings[k * 6 + 1]) - float(rings[i * 6 + 1])
			var step := dr > 0.0  # уступ черепицы: низ следующего ряда
			for q: Array in [[i, j], [i, j + 1], [k, j + 1], [k, j]]:
				var o: int = q[0] * 6
				var th := lerpf(rings[o + 4], rings[o + 5], float(q[1]) / m)
				p.append(_at(d, float(rings[o + 2]) + sin(th) * float(rings[o + 1]), rings[o], float(rings[o + 3]) + cos(th) * float(rings[o + 1])))
				# Наклон берём по соседним кольцам: поверхность гладкая, а не гранёная.
				var a: int = maxi(0, int(q[0]) - 1) if not name == "cone" else i
				var b: int = mini(n - 1, int(q[0]) + 1)
				var gv := float(rings[b * 6]) - float(rings[a * 6])
				var gr := float(rings[b * 6 + 1]) - float(rings[a * 6 + 1])
				if d.roof == "cone" and name == "dome":
					gv = dv
					gr = dr
				var up := -gr * signf(gv) if absf(gv) > 0.001 else 1.0
				nn.append((_dir(d, th) * maxf(absf(gv), 0.001) + Vector3(0, up, 0)).normalized())
				dark.append(0.55 if step else clampf(0.92 - 0.25 * absf(float(q[0]) / n - 0.4) if not under else 0.90 - 0.35 * float(q[0]) / n, 0.4, 1.0))
			if step:
				for q in 4:
					nn[q] = Vector3.DOWN
			s.band(p, nn, dark, c, 18.0 if not d.roof == "cone" or under else 12.0, (p[0] + p[2]) * 0.5)
	if s.far or d.roof == "cone" and not under:
		return
	# Рёбра: золочёные дуги от шарика к карнизу.
	var ribs := maxi(3, roundi(8 * whole / TAU))
	for j in ribs + 1:
		if whole > TAU - 0.05 and j == ribs:
			break
		s.mark("rib:%d" % (j + (20 if under else 0)))
		var path := PackedVector3Array()
		var side := []
		var up := []
		for i in range(2, n):
			var o := i * 6
			var th := lerpf(rings[4] if whole < TAU - 0.05 else -PI, rings[5] if whole < TAU - 0.05 else PI, (j + (0.0 if whole > TAU - 0.05 else 0.0)) / float(ribs))
			th = clampf(th, float(rings[o + 4]), float(rings[o + 5])) if float(rings[o + 5]) - float(rings[o + 4]) < TAU - 0.05 else th
			path.append(_at(d, float(rings[o + 2]) + sin(th) * float(rings[o + 1]), rings[o], float(rings[o + 3]) + cos(th) * float(rings[o + 1])))
			var x := _dir(d, th + PI * 0.5)
			var k := lerpf(0.042, 0.022, float(i) / n)
			side.append(x * k)
			up.append(_dir(d, th) * k)
		Shaped.tube(s, path, side, up, Shaped.DARK.lightened(0.12), 18.0, 6, 0.9, 0.0)


## Точёная шишка под кронштейном и валики на нём.
static func _drops(s: Shaped.Soup, d: Dictionary) -> void:
	var c: Array = d.cor
	var n := c.size() / 6
	for i: int in [2, 5]:
		s.mark("belt:%d" % i)
		var o := i * 6
		var path := PackedVector3Array()
		var side := []
		var up := []
		var m := maxi(6, roundi(20.0 * (float(c[o + 5]) - float(c[o + 4])) / TAU))
		for j in m + 1:
			var th := lerpf(c[o + 4], c[o + 5], float(j) / m)
			path.append(_at(d, float(c[o + 2]) + sin(th) * (float(c[o + 1]) + 0.01), c[o], float(c[o + 3]) + cos(th) * (float(c[o + 1]) + 0.01)))
			side.append(_dir(d, th) * 0.045)
			up.append(Vector3(0, 0.05, 0))
		Shaped.tube(s, path, side, up, Shaped.DARK.lightened(0.10), 12.0, 6, 0.9, -1.0)
	s.mark("ball:1")
	var o := (n - 1) * 6
	var r := float(c[o + 1])
	Shaped.lathe(s, _at(d, c[o + 2], float(c[o]), c[o + 3]), Vector3(0, -1, 0), [[r * 1.05, -0.02], [r * 1.25, 0.05], [r * 0.9, 0.10], [r * 1.15, 0.17], [r * 0.9, 0.25], [r * 0.3, 0.32]], Shaped.GOLD, 16.0, 10)


## Шарик со шпилем на крыше.
static func _knob(s: Shaped.Soup, d: Dictionary) -> void:
	var c: Array = d.top
	var o := c.size() - 6
	var r := maxf(float(c[o + 1]), 0.09)
	s.mark("ball")
	var at := _at(d, c[o + 2], float(c[o]) - 0.03, c[o + 3])
	if s.far:
		Shaped._beam(s, PackedVector3Array([at, at + Vector3(0, r * 4.2, 0)]), [Vector3(r, 0, 0), Vector3(r * 0.4, 0, 0)], [Vector3(0, 0, r), Vector3(0, 0, r * 0.4)], Shaped.GOLD, 16.0)
		return
	Shaped.lathe(s, at, Vector3.UP, [[r * 1.05, 0.0], [r * 1.35, r * 0.35], [r * 0.80, r * 0.75], [r * 1.15, r * 1.25], [r * 1.42, r * 1.90], [r * 1.15, r * 2.55], [r * 0.45, r * 3.0], [r * 0.30, r * 3.7], [r * 0.10, r * 4.8]], Shaped.GOLD, 16.0, 12)


## Плоская стенка за половиной купола: там, где борт до крыши не достаёт.
static func _backing(s: Shaped.Soup, d: Dictionary) -> void:
	s.mark("wall:900")
	var c: Array = d.top
	var n := c.size() / 6
	for i in n - 1:
		var p := []
		for q: Array in [[i, 4], [i, 5], [i + 1, 5], [i + 1, 4]]:
			var o: int = q[0] * 6
			var th := float(c[o + int(q[1])])
			if float(c[o + 5]) - float(c[o + 4]) > TAU - 0.05:
				th = PI
			p.append(_at(d, float(c[o + 2]) + sin(th) * float(c[o + 1]), c[o], float(c[o + 3]) + cos(th) * float(c[o + 1])))
		var nn := Vector3(0, 0, -float(d.side))
		var mid: Vector3 = (p[0] + p[2]) * 0.5
		s.band(p, [nn, nn, nn, nn], [0.8, 0.8, 0.8, 0.8], Shaped.BOARD.darkened(0.05), 12.0, mid)
		s.band(p, [-nn, -nn, -nn, -nn], [0.5, 0.5, 0.5, 0.5], Shaped.BOARD.darkened(0.15), 12.0, mid)


## Гнутый валик по кругу: полка, карниз, подоконник. w - полутолщина наружу, h - вверх.
static func _belt(s: Shaped.Soup, d: Dictionary, T: Dictionary, a: float, b: float, v: float, rho: float, w: float, h: float, col: Color, kind := 12.0, box := 0.75, snug := false) -> void:
	var m := maxi(2, ceili((b - a) * rho / (0.62 if s.far else 0.20)))
	var pts := PackedVector3Array()
	if snug:
		# У борта валик кончается в толще обшивки: торец его косой, и угол торчал бы внутрь судна.
		a += 0.012 / rho
		b -= 0.012 / rho
	for j in m + 1:
		pts.append(_on(d, T, lerpf(a, b, float(j) / m), v, rho))
	# Издали трубка оставляет от длинной дуги три точки, поэтому круг кладётся короткими кусками.
	var step := 2 if s.far else m
	for j in range(0, m, step):
		var path := pts.slice(j, mini(j + step, m) + 1)
		var side := []
		var up := []
		for k in path.size():
			side.append(_dir(d, lerpf(a, b, float(j + k) / m)) * w)
			up.append(Vector3(0, h, 0))
		if path.size() > 1:
			Shaped.tube(s, path, side, up, col, kind, 6, box, -1.0 if s.far or path.size() > 5 else 0.3)


## Полоса стены: лицо и изнанка. y0, y1 - высоты у начала и у конца полосы.
static func _sheet(s: Shaped.Soup, d: Dictionary, T: Dictionary, a: float, b: float, lo: Vector2, hi: Vector2, rho: float, w: float, col: Color, kind: float, soffit := 0) -> void:
	var p := [_on(d, T, a, lo.x, rho + w), _on(d, T, b, lo.y, rho + w), _on(d, T, b, hi.y, rho + w), _on(d, T, a, hi.x, rho + w)]
	var q := [_on(d, T, a, lo.x, rho - w), _on(d, T, b, lo.y, rho - w), _on(d, T, b, hi.y, rho - w), _on(d, T, a, hi.x, rho - w)]
	var na := _dir(d, a)
	var nb := _dir(d, b)
	var mid: Vector3 = (p[0] + p[2]) * 0.5
	s.band(p, [na, nb, nb, na], [0.86, 0.86, 0.92, 0.92], col, kind, mid)
	s.band(q, [-na, -nb, -nb, -na], [0.66, 0.66, 0.72, 0.72], col, kind, mid)
	if soffit != 0:
		var k := 0 if soffit < 0 else 3
		var j := 1 if soffit < 0 else 2
		var nn := Vector3(0, soffit, 0)
		s.band([p[k], p[j], q[j], q[k]], [nn, nn, nn, nn], [0.6, 0.6, 0.6, 0.6], col, kind, mid)


## Столбик у стены на этом угле.
static func _post(s: Shaped.Soup, d: Dictionary, T: Dictionary, th: float, v0: float, v1: float, rho: float, w: float, out: float, col: Color) -> void:
	var x := _dir(d, th + PI * 0.5)
	var n := _dir(d, th)
	Shaped._beam(s, PackedVector3Array([_on(d, T, th, v0, rho), _on(d, T, th, v1, rho)]), [x * w, x * w], [n * out, n * out], col, 18.0)


static func _storey(s: Shaped.Soup, d: Dictionary, T: Dictionary, t: int) -> void:
	var H := float(T.H)
	var r := float(T.r)
	var g := t * 100
	_floor(s, d, T.f, float(T.v), "floor")
	var cream := Shaped.CREAM
	var wood := Shaped.SAPWOOD.darkened(0.04)
	for i in (T.k as Array).size():
		_bay_wall(s, d, T, g + i, float(T.b[i]), float(T.b[i + 1]), str(T.k[i]))
	# Столбы между пролётами: база, ствол и капитель.
	var n := (T.b as Array).size()
	for i in n:
		if T.open and i == n - 1:
			continue  # круг замкнут: это тот же столб
		s.mark("post:%d" % (g + i))
		var th := float(T.b[i])
		_post(s, d, T, th, 0.0, H - 0.10, r + 0.012, 0.058, 0.072, wood)
		if s.far:
			continue
		_post(s, d, T, th, 0.0, 0.16, r + 0.02, 0.080, 0.095, wood)
		_post(s, d, T, th, H - 0.36, H - 0.26, r + 0.03, 0.085, 0.085, wood)
	if not T.open:
		# Клин стены между крайним столбом и бортом, а по самому стыку - стоячая рейка.
		for e in 2:
			var edge := float(T.b[0] if e == 0 else T.b[n - 1])
			s.mark("wall:%d" % (g + 60 + e))
			var rows := 1 if s.far else 5
			for k in rows:
				var v0 := H * k / rows
				var v1 := H * (k + 1) / rows
				var l0 := _lim(T, v0)
				var l1 := _lim(T, v1)
				_skewed(s, d, T, [l0[e], edge, edge, l1[e]], [v0, v0, v1, v1], r)
			s.mark("post:%d" % (g + 60 + e))
			var path := PackedVector3Array()
			var side := []
			var up := []
			for k in 6:
				var v := (H - 0.08) * k / 5.0
				var th: float = _lim(T, v)[e] + (0.09 / r if e == 0 else -0.09 / r)
				path.append(_on(d, T, th, v, r + 0.01))
				side.append(_dir(d, th + PI * 0.5) * 0.055)
				up.append(_dir(d, th) * 0.075)
			Shaped._beam(s, path, side, up, wood, 18.0)
		if T.has("fas"):
			s.mark("wall:%d" % (g + 70))
			_fascia(s, d, T)
	# Карниз: широкая полка и валик под ней.
	s.mark("cornice")
	var l := _lim(T, H)
	_belt(s, d, T, l.x, l.y, H - 0.02, r + 0.09, 0.115, 0.065, Shaped.DARK.lightened(0.10), 12.0, 0.75, not T.open)
	if not s.far:
		_belt(s, d, T, l.x, l.y, H - 0.12, r + 0.045, 0.075, 0.050, Shaped.DARK.lightened(0.16), 12.0, 0.75, not T.open)
	if s.far:
		return
	s.mark("sash:%d" % (g + 80))
	var low := _lim(T, SILL)
	for i in (T.k as Array).size():
		if T.k[i] == "win":
			_belt(s, d, T, float(T.b[i]), float(T.b[i + 1]), SILL + 0.005, r + 0.03, 0.085, 0.045, cream, 0.0)


## Четырёхугольник стены со своими углами и высотами, с двух сторон.
static func _skewed(s: Shaped.Soup, d: Dictionary, T: Dictionary, th: Array, v: Array, r: float) -> void:
	if absf(float(th[0]) - float(th[1])) < 0.02 and absf(float(th[3]) - float(th[2])) < 0.02:
		return
	var m := 1 if s.far else 2
	for j in m:
		for e: float in [1.0, -1.0]:
			var p := []
			var nn := []
			for q: Array in [[0, 1, j], [0, 1, j + 1], [3, 2, j + 1], [3, 2, j]]:
				var a := lerpf(th[q[0]], th[q[1]], float(q[2]) / m)
				p.append(_on(d, T, a, v[q[0]], r + 0.04 * e))
				nn.append(_dir(d, a) * e)
			var dark := 0.88 if e > 0.0 else 0.68
			s.band(p, nn, [dark, dark, dark, dark], Shaped.BOARD, 18.0, (p[0] + p[2]) * 0.5)


static func _fascia(s: Shaped.Soup, d: Dictionary, T: Dictionary) -> void:
	var lo := _pairs(T.fas[1])
	var hi := _pairs(T.fas[2])
	var v0 := float(T.v) + float(T.fas[0])
	var v1 := float(T.v) + float(T.H)
	for i in mini(lo.size(), hi.size()) - 1:
		var a := _at(d, lo[i].x, v0, lo[i].y)
		var b := _at(d, lo[i + 1].x, v0, lo[i + 1].y)
		var c := _at(d, hi[i + 1].x, v1, hi[i + 1].y)
		var e := _at(d, hi[i].x, v1, hi[i].y)
		var x := (b - a).normalized()
		var n := Vector3(-x.z, 0, x.x)
		var mid := (a + c) * 0.5
		for k: float in [1.0, -1.0]:
			var o := n * 0.03 * k
			s.quad(a + o, b + o, c + o, e + o, n * k, Shaped.BOARD, 12.0, mid, 0.2)


## Один пролёт: окно с аркой, вход или выход на балкон.
static func _bay_wall(s: Shaped.Soup, d: Dictionary, T: Dictionary, id: int, a: float, b: float, kind: String) -> void:
	var H := float(T.H)
	var r := float(T.r)
	var hi := H - 0.30
	var board := Shaped.BOARD
	var glass := Color("86bccb")
	var ang := func(f: float) -> float: return lerpf(a, b, f)
	if s.far:
		s.mark("wall:%d" % id)
		if kind == "win":
			_sheet(s, d, T, a, b, Vector2(0, 0), Vector2(SILL, SILL), r, 0.03, board, 12.0)
			s.mark("glass:%d" % id)
			_sheet(s, d, T, a, b, Vector2(SILL, SILL), Vector2(hi, hi), r, 0.01, glass, 16.0)
		s.mark("frieze:%d" % id)
		var from := hi if kind == "win" else LEAF
		_sheet(s, d, T, a, b, Vector2(from, from), Vector2(H, H), r, 0.03, board, 12.0)
		return
	var m := 2 if s.mid else 4
	var arch := 0.0
	if kind == "win":
		# Подоконная стенка: две пухлые доски, на ней резной медальон.
		for q in 2:
			s.mark("wall:%d" % (id * 2 + q))
			var v0 := SILL * 0.5 * q
			var path := PackedVector3Array()
			var side := []
			var up := []
			for j in m + 1:
				path.append(_on(d, T, ang.call(float(j) / m), v0 + SILL * 0.25, r))
				side.append(_dir(d, ang.call(float(j) / m)) * 0.050)
				up.append(Vector3(0, SILL * 0.25 * 1.07, 0))  # доски заходят одна на другую: в щель не светит
			var col := board * (0.93 + 0.09 * fmod(q * 0.37 + id * 0.21, 1.0))
			col.a = 1.0
			Shaped.tube(s, path, side, up, col, 12.0, 8, 0.5, -1.0)
		if not s.mid:
			s.mark("carve:%d" % id)
			var x := _dir(d, (a + b) * 0.5 + PI * 0.5)
			Shaped.ball(s, _on(d, T, (a + b) * 0.5, SILL * 0.49, r + 0.040), x * (b - a) * r * 0.24, Vector3(0, SILL * 0.27, 0), _dir(d, (a + b) * 0.5) * 0.045, Shaped.DARK.lightened(0.14), 0.0, 8)
		arch = 0.22
	# Над окном и дверью - стенка с аркой до карниза.
	s.mark("frieze:%d" % id)
	var top := func(f: float) -> float: return (hi if kind == "win" else LEAF + 0.17) - arch + arch * sqrt(maxf(0.0, 1.0 - pow(absf(2.0 * f - 1.0), 2.4)))
	var cuts := 4 if s.mid else 8
	var bend := func(u: float) -> float: return 0.5 - 0.5 * cos(PI * u)  # у пят арки точки чаще
	for j in cuts:
		var f0: float = bend.call(float(j) / cuts)
		var f1: float = bend.call(float(j + 1) / cuts)
		_sheet(s, d, T, ang.call(f0), ang.call(f1), Vector2(top.call(f0), top.call(f1)), Vector2(H - 0.05, H - 0.05), r, 0.042, board * Color(0.98, 0.98, 0.98), 12.0, -1)
	s.mark("sash:%d" % id)
	var cream := Shaped.CREAM
	if not s.mid:
		var path := PackedVector3Array()
		var side := []
		var up := []
		for j in 9:
			var f: float = bend.call(j / 8.0)
			path.append(_on(d, T, ang.call(f), top.call(f) - 0.012, r + 0.012))
			side.append(_dir(d, ang.call(f)) * 0.070)
			up.append(Vector3(0, 0.036, 0))
		Shaped.tube(s, path, side, up, cream, 0.0, 6, 0.9, -1.0)
	if kind != "win":
		return
	# Переплёт: стойка, перекладина и косые блики на стекле.
	var x0 := _dir(d, (a + b) * 0.5 + PI * 0.5)
	var n0 := _dir(d, (a + b) * 0.5)
	Shaped._beam(s, PackedVector3Array([_on(d, T, (a + b) * 0.5, SILL, r), _on(d, T, (a + b) * 0.5, hi - 0.01, r)]), [x0 * 0.026, x0 * 0.026], [n0 * 0.040, n0 * 0.040], cream, 0.0)
	_belt(s, d, T, a, b, lerpf(SILL, hi, 0.58), r, 0.038, 0.022, cream, 0.0)
	for e: float in [0.0, 1.0]:
		var w: float = ang.call(e) + (0.075 / r if e == 0.0 else -0.075 / r)
		var x := _dir(d, w + PI * 0.5)
		Shaped._beam(s, PackedVector3Array([_on(d, T, w, SILL, r), _on(d, T, w, hi - arch, r)]), [x * 0.030, x * 0.030], [_dir(d, w) * 0.058, _dir(d, w) * 0.058], cream, 0.0)
	s.mark("glass:%d" % id)
	for j in 2:
		for e: Array in [[0.30, 0.50, 0.11], [0.50, 0.68, 0.045]]:
			var v := []
			for q: Array in [[e[0], 0.10], [e[0] + e[2], 0.10], [e[1] + e[2], 0.48], [e[1], 0.48]]:
				v.append(_on(d, T, ang.call((j + float(q[0])) / 2.0), lerpf(SILL, hi, float(q[1]) + (0.0 if e[2] > 0.05 else 0.06)), r))
			s.quad(v[0], v[1], v[2], v[3], n0, Color("d9eef0"), 0.0, (v[0] + v[2]) * 0.5, 0.0)


## Пол или потолок досками вдоль судна по своему контуру.
static func _floor(s: Shaped.Soup, d: Dictionary, f: Array, v: float, name: String) -> void:
	var p := _pairs(f)
	if p.size() < 3:
		return
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q in p:
		lo = lo.min(q)
		hi = hi.max(q)
	var rows := 1 if s.far else maxi(2, roundi((hi.y - lo.y) / 0.25))
	var y := Vector3(0, v - 0.002 + float(d.up), 0)
	var dn := Vector3(0, -Shaped.THICK, 0)
	for r in rows:
		s.mark("%s:%d" % [name, r])
		var a := lerpf(lo.y, hi.y, float(r) / rows)
		var b := lerpf(lo.y, hi.y, float(r + 1) / rows)
		var slit := 0.0 if s.far else 0.005
		var col := Shaped.BOARD * (0.90 + 0.14 * fmod(r * 0.37 + 0.2, 1.0))
		col.a = 0.9
		for q: PackedVector2Array in Geometry2D.intersect_polygons(p, PackedVector2Array([Vector2(lo.x - 1.0, a + slit), Vector2(hi.x + 1.0, a + slit), Vector2(hi.x + 1.0, b - slit), Vector2(lo.x - 1.0, b - slit)])):
			var idx := Geometry2D.triangulate_polygon(q)
			for i in idx.size() / 3:
				var t := []
				for k in 3:
					var w := q[idx[i * 3 + k]]
					t.append(Vector3(w.x, 0, w.y * float(d.side)) + y)
				var mid: Vector3 = (t[0] + t[1] + t[2]) / 3.0
				s.tri(t[0], t[1], t[2], Vector3.UP, col, 12.0, mid)
				s.tri(t[0] + dn, t[1] + dn, t[2] + dn, Vector3.DOWN, Color(col.darkened(0.12), 0.7), 12.0, mid)
	if s.far:
		return
	# Под щелями досок тёмная подкладка: ни сверху, ни снизу в них не светит.
	s.mark("%s:99" % name)
	var all := Geometry2D.triangulate_polygon(p)
	for i in all.size() / 3:
		var t := []
		for k in 3:
			var w := p[all[i * 3 + k]]
			t.append(Vector3(w.x, -0.028, w.y * float(d.side)) + y)
		for e: float in [1.0, -1.0]:
			s.tri(t[0], t[1], t[2], Vector3(0, e, 0), Color(Shaped.DARK, 0.4), 12.0, t[0])
	# Кромка лаза видна снизу и сбоку: закрыта рейкой.
	for T: Dictionary in d.st:
		if T.has("hatch") and T.f == f:
			_frame_hatch(s, d, _pairs(T.hatch), v)
	if d.has("crown") and d.lid == f and not (d.get("climb", []) as Array).is_empty() and absf(float(d.climb[-1][3]) - float(d.v)) < 0.05:
		var l: Array = d.climb[-1]
		_frame_hatch(s, d, PackedVector2Array([Vector2(float(l[0]), float(l[1]) - 0.35), Vector2(float(l[0]) + 0.74, float(l[1]) - 0.35), Vector2(float(l[0]) + 0.74, float(l[1]) + 0.35), Vector2(float(l[0]), float(l[1]) + 0.35)]), v)


static func _frame_hatch(s: Shaped.Soup, d: Dictionary, p: PackedVector2Array, v: float) -> void:
	s.mark("rim:9")
	for i in p.size():
		var a := _at(d, p[i].x, v - 0.03, p[i].y)
		var b := _at(d, p[(i + 1) % p.size()].x, v - 0.03, p[(i + 1) % p.size()].y)
		var x := (b - a).normalized()
		var z := Vector3(-x.z, 0, x.x) * 0.030
		Shaped._beam(s, PackedVector3Array([a - x * 0.03, b + x * 0.03]), [z, z], [Vector3(0, 0.045, 0), Vector3(0, 0.045, 0)], Shaped.DARK.lightened(0.10), 12.0)


# --- двери


## Все двери башни: {id, p - середина порога, x - вдоль полотна, up, w - ширина, n - створок, to - куда отворяется, a - на сколько, glazed, open}.
static func leaves(d: Dictionary, frames := false) -> Array:
	var out := []
	var ajar: Array = d.get("ajar", [])
	for g: Dictionary in d.gates:
		if int(d.doors) == 0 and not frames:
			continue
		var j := g.duplicate()
		j.v = float(g.v) + float(d.up)
		var id := "g%d" % int(g.t)
		out.append({"id": id, "p": Jamb.at(j, 0.5, 0.0), "x": Vector3(g.x[0], 0, g.x[1]), "up": Vector3.UP, "w": float(g.w), "n": int(d.doors), "to": -Jamb._n(j), "jamb": j, "open": id in ajar})
	for t in (d.st as Array).size():
		var T: Dictionary = d.st[t]
		for i in (T.k as Array).size():
			if T.k[i] == "win" or T.k[i] == "door" and int(d.doors) == 0:
				continue
			var a := float(T.b[i])
			var b := float(T.b[i + 1])
			var lo := (_on(d, T, a, 0.0, float(T.r)) + _on(d, T, b, 0.0, float(T.r))) * 0.5
			var hi := (_on(d, T, a, LEAF, float(T.r)) + _on(d, T, b, LEAF, float(T.r))) * 0.5
			var x := (_on(d, T, b, 0.0, float(T.r)) - _on(d, T, a, 0.0, float(T.r)))
			var id := "%s%d:%d" % ["d" if T.k[i] == "door" else "x", t, i]
			out.append({"id": id, "p": lo, "x": x.normalized(), "up": (hi - lo).normalized(), "w": x.length() - 0.13, "n": int(d.doors) if T.k[i] == "door" else 1, "to": _dir(d, (a + b) * 0.5), "a": 2.35, "glazed": T.k[i] == "exit", "open": id in ajar})
	return out


## Полотна двери: [петля, куда смотрит полотно, поперёк него, ширина].
static func _wings(q: Dictionary) -> Array:
	var out := []
	var x: Vector3 = q.x
	var up: Vector3 = q.up
	var w := float(q.w)
	for k in int(q.n):
		var e := 1.0 if k == 0 else -1.0
		var dir := x * e
		var turn := float(q.a) * (1.0 if up.cross(dir).dot(q.to) > 0.0 else -1.0) if q.open else 0.0
		var b := Basis(up, turn)
		out.append([(q.p as Vector3) - dir * w * 0.5, b * dir, b * dir.cross(up).normalized(), w / int(q.n) - (0.004 if int(q.n) > 1 else 0.0)])
	return out


static func _leaf(s: Shaped.Soup, q: Dictionary) -> void:
	var up: Vector3 = q.up
	for g: Array in _wings(q):
		var o: Vector3 = g[0]
		var x: Vector3 = g[1]
		var n: Vector3 = g[2]
		var w: float = g[3]
		if s.far:
			s.mark("door:0")
			Shaped._beam(s, PackedVector3Array([o + x * w * 0.5 + up * 0.02, o + x * w * 0.5 + up * LEAF]), [x * w * 0.5, x * w * 0.5], [n * 0.025, n * 0.025], Shaped.BOARD, 18.0)
			continue
		var low := 0.86 if q.glazed else LEAF
		var many := maxi(2, roundi(w / 0.24))
		for k in many:
			s.mark("door:%d" % k)
			var c := o + x * (w * (k + 0.5) / many)
			Shaped._beam(s, PackedVector3Array([c + up * 0.004, c + up * (low - 0.01)]), [x * w / many * 0.56, x * w / many * 0.56], [n * 0.025, n * 0.025], Shaped.BOARD * Color(0.88 + 0.05 * k, 0.88 + 0.05 * k, 0.88 + 0.05 * k), 18.0)
		if q.glazed:
			# Верх полотна остеклён, как окна рядом.
			s.mark("sash:98")
			for u: float in [0.035, w - 0.035, w * 0.5]:
				Shaped._beam(s, PackedVector3Array([o + x * u + up * low, o + x * u + up * LEAF]), [x * (0.035 if u != w * 0.5 else 0.018), x * (0.035 if u != w * 0.5 else 0.018)], [n * 0.028, n * 0.028], Shaped.CREAM, 0.0)
			for y: float in [low + 0.02, lerpf(low, LEAF, 0.55), LEAF - 0.03]:
				Shaped._beam(s, PackedVector3Array([o + up * y + x * 0.01, o + up * y + x * (w - 0.01)]), [n * 0.027, n * 0.027], [up * 0.028, up * 0.028], Shaped.CREAM, 0.0)
		s.mark("bar")
		for y: float in [0.28, (0.70 if q.glazed else LEAF - 0.30)]:
			for e: float in [-1.0, 1.0]:
				Shaped._beam(s, PackedVector3Array([o + up * y + x * 0.02 + n * 0.026 * e, o + up * y + x * w * 0.78 + n * 0.026 * e]), [up * 0.032, up * 0.032], [n * 0.013, n * 0.013], Shaped.IRON, 0.0)
		s.mark("ball:3")
		for e: float in [-1.0, 1.0]:
			Shaped.ball(s, o + x * (w - 0.09) + up * 0.98 + n * 0.055 * e, x * 0.028, up * 0.028, n * 0.030, Shaped.GOLD, 16.0, 6)


# --- балкон и перила


## Перила на своей высоте: лепит их Balcony, здесь только переносим.
static func _rail(s: Shaped.Soup, d: Dictionary, w: Dictionary, v: float) -> void:
	var q := _like(s)
	var rim := _rim(w)
	var pts: PackedVector3Array = rim[0]
	if s.far:
		_rail_far(s, w, pts, rim[1], Vector3(0, v + float(d.up), 0))
		return
	Balcony._rail(q, {"h": w.h, "style": w.style, "posts": rim[1], "i": w.i, "only": true}, pts, pts.size())
	_pour(s, q, Vector3(0, v + float(d.up), 0))


## Линия перил и номера столбиков на ней. У борта, что отклоняется, она короче пола (cut - от и до, в точках края).
static func _rim(w: Dictionary) -> Array:
	var p := Balcony._pts(w.o)
	if not w.has("cut"):
		return [p, w.posts]
	var from := float(w.cut[0])
	var to := float(w.cut[1])
	var on := func(f: float) -> Vector3:
		var i := clampi(int(f), 0, p.size() - 2)
		return p[i].lerp(p[i + 1], f - i)
	var out := PackedVector3Array([on.call(from)])
	var posts := [0]
	for i in range(ceili(from + 0.2), floori(to - 0.2) + 1):
		if i in (w.posts as Array).map(func(k: float) -> int: return int(k)) and i > from + 1.0 and i < to - 1.0:
			posts.append(out.size())
		out.append(p[i])
	out.append(on.call(to))
	posts.append(out.size() - 1)
	return [out, posts]


## Те же перила издали: поручень лентой, балясины плоскими полосками.
static func _rail_far(s: Shaped.Soup, w: Dictionary, p: PackedVector3Array, posts: Array, up: Vector3) -> void:
	var h := float(w.h)
	var slat := func(at: Vector3, x: Vector3, v0: float, v1: float, col: Color) -> void:
		var n := Vector3(-x.z, 0, x.x).normalized()
		for e: float in [1.0, -1.0]:
			s.quad(at - x + Vector3(0, v0, 0), at + x + Vector3(0, v0, 0), at + x + Vector3(0, v1, 0), at - x + Vector3(0, v1, 0), n * e, col, 18.0, at, 0.0)
	var step := maxi(1, (p.size() - 1) / 12)
	for i in range(0, p.size() - 1, step):
		var a := p[i] + up
		var b := p[mini(i + step, p.size() - 1)] + up
		var x := (b - a) * 0.5
		var n := Vector3(-x.z, 0, x.x).normalized() * 0.07
		s.mark("hand")
		slat.call((a + b) * 0.5, x, h - 0.07, h + 0.04, Shaped.RAIL)
		slat.call((a + b) * 0.5, x, 0.03, 0.12, Shaped.RAIL)
		s.quad(a + n + Vector3(0, h + 0.04, 0), b + n + Vector3(0, h + 0.04, 0), b - n + Vector3(0, h + 0.04, 0), a - n + Vector3(0, h + 0.04, 0), Vector3.UP, Shaped.RAIL, 12.0, a, 0.0)
		s.mark("leg:0")
		var m := maxi(1, roundi(x.length() * 2.0 / 0.26))
		for j in m:
			slat.call(a.lerp(b, (j + 0.5) / m), x.normalized() * 0.032, 0.12, h - 0.07, Shaped.SAPWOOD.lightened(0.05))
	for i: int in posts:
		s.mark("post:0")
		var x := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized() * 0.055
		slat.call(p[i] + up, x, 0.0, h + 0.20, Shaped.SAPWOOD.darkened(0.06))


static func _like(s: Shaped.Soup) -> Shaped.Soup:
	var q := Shaped.Soup.new()
	q.far = s.far
	q.mid = s.mid
	q.ink = s.ink
	return q


static func _pour(s: Shaped.Soup, q: Shaped.Soup, up: Vector3) -> void:
	var n := s.v.size()
	for m: Array in q.marks:
		s.marks.append([m[0], int(m[1]) + n])
	s.v.append_array(Transform3D(Basis.IDENTITY, up) * q.v)
	s.n.append_array(q.n)
	s.c.append_array(q.c)
	s.uv.append_array(q.uv)
	s.uv2.append_array(q.uv2)


static func _gallery(s: Shaped.Soup, d: Dictionary) -> void:
	var w: Dictionary = d.walk
	var ins := Balcony._pts(w.i)
	var outs := Balcony._pts(w.o)
	var up := Vector3(0, float(w.v) + float(d.up), 0)
	if s.far:
		var step := maxi(1, (ins.size() - 1) / 12)
		for i in range(0, ins.size() - 1, step):
			var j := mini(i + step, ins.size() - 1)
			s.mark("floor:0")
			for e: Array in [[Vector3.UP, 0.0], [Vector3.DOWN, -0.10]]:
				var y := up + Vector3(0, float(e[1]), 0)
				s.quad(ins[i] + y, ins[j] + y, outs[j] + y, outs[i] + y, e[0], Shaped.BOARD, 12.0, ins[i] + y, 0.0)
			s.mark("rim")
			var dn := up + Vector3(0, -0.24, 0)
			s.quad(outs[i] + up, outs[j] + up, outs[j] + dn, outs[i] + dn, outs[i] - ins[i], Shaped.DARK.lightened(0.10), 12.0, outs[i] + up, 0.0)
	else:
		var q := _like(s)
		Balcony._floor(q, ins, outs)
		_pour(s, q, up)
	var edge := w.duplicate()
	var on := []
	for i in outs.size():
		var p := outs[i] + (ins[i] - outs[i]).normalized() * 0.06
		on.append_array([p.x, p.z])
	edge.o = on
	_rail(s, d, edge, float(w.v))
	# Балка под полом и подкос дугой от тела башни к краю.
	for k in (w.posts as Array).size() if not s.far else 0:
		var i := int(w.posts[k])
		if ins[i].distance_to(outs[i]) < 0.25:
			continue
		s.mark("knee:%d" % k)
		var foot := _body(d, int(w.t), float(w.feet[k]), float(w.v) - 0.62)
		var to := outs[i] + up + Vector3(0, -0.17, 0)
		var y := Vector3(0, 0.055, 0)
		var x := (to - foot) * Vector3(1, 0, 1)
		var z := Vector3(-x.z, 0, x.x).normalized()
		var root := _body(d, int(w.t), float(w.feet[k]), float(w.v) - 0.12)
		Shaped._beam(s, PackedVector3Array([root - x.normalized() * 0.04, to - x.normalized() * 0.05 + Vector3(0, 0.05, 0)]), [z * 0.05, z * 0.05], [y, y], Shaped.SAPWOOD.darkened(0.12), 18.0)
		var path := PackedVector3Array()
		var side := []
		var uu := []
		for c in 7:
			var a := c / 6.0 * PI * 0.5
			path.append(foot + x * (1.0 - cos(a)) * 0.94 + Vector3(0, (to.y - foot.y) * sin(a), 0))
		for c in 7:
			var t := (path[mini(c + 1, 6)] - path[maxi(c - 1, 0)]).normalized()
			side.append(z * 0.045)
			uu.append(t.cross(z).normalized() * lerpf(0.09, 0.045, c / 6.0))
		Shaped._beam(s, path, side, uu, Shaped.DARK.lightened(0.06), 18.0)


## Точка на теле башни под полом: на стене нижнего яруса или на кронштейне.
static func _body(d: Dictionary, t: int, th: float, v: float) -> Vector3:
	if t > 0:
		var T: Dictionary = d.st[t - 1]
		return _on(d, T, th, v - float(T.v), float(T.r) + 0.02)
	var c: Array = d.cor
	for i in c.size() / 6 - 1:
		if v >= float(c[i * 6 + 6]) or i == c.size() / 6 - 2:
			var k := clampf((v - float(c[i * 6])) / minf(float(c[i * 6 + 6]) - float(c[i * 6]), -0.001), 0.0, 1.0)
			var r := lerpf(c[i * 6 + 1], c[i * 6 + 7], k)
			return _at(d, lerpf(c[i * 6 + 2], c[i * 6 + 8], k) + sin(th) * r, v, lerpf(c[i * 6 + 3], c[i * 6 + 9], k) + cos(th) * r)
	return Vector3.ZERO


# --- столкновения


static func shapes(d: Dictionary) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	var hull := func(p: PackedVector3Array) -> void:
		var c := ConvexPolygonShape3D.new()
		c.points = p
		out.append(c)
	var slab := func(f: Array, v: float) -> void:
		for q: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(_pairs(f)):
			var p := PackedVector3Array()
			for w in q:
				p.append(_at(d, w.x, v, w.y))
				p.append(_at(d, w.x, v - 0.10, w.y))
			hull.call(p)
	for T: Dictionary in d.st:
		slab.call(T.f, float(T.v))
		var H := float(T.H)
		var r := float(T.r)
		var panel := func(a: float, b: float, v0: float, v1: float) -> void:
			for j in 2:
				var p := PackedVector3Array()
				for th: float in [lerpf(a, b, j * 0.5), lerpf(a, b, j * 0.5 + 0.5)]:
					for v: float in [v0, v1]:
						p.append(_on(d, T, th, v, r + 0.05))
						p.append(_on(d, T, th, v, r - 0.045))
				hull.call(p)
		for i in (T.k as Array).size():
			panel.call(float(T.b[i]), float(T.b[i + 1]), 0.0 if T.k[i] == "win" else LEAF + 0.10, H)
		if not T.open:
			var l := _lim(T, 0.0)
			panel.call(l.x, float(T.b[0]), 0.0, H)
			panel.call(float(T.b[-1]), l.y, 0.0, H)
	slab.call(d.lid, float(d.v))
	for q: Array in [[d.cor, [0, 3, 5, 8]], [d.get("top", []), [0, 3, 5, 9]]]:
		var c: Array = q[0]
		if c.is_empty():
			continue
		var p := PackedVector3Array()
		for i: int in q[1]:
			var o := mini(i, c.size() / 6 - 1) * 6
			for j in 9:
				var th := lerpf(c[o + 4], c[o + 5], j / 8.0)
				p.append(_at(d, float(c[o + 2]) + sin(th) * float(c[o + 1]), float(c[o]) + (0.02 if c == d.get("top", []) else -0.11), float(c[o + 3]) + cos(th) * float(c[o + 1])))
		hull.call(p)
	for w: Dictionary in [d.get("crown", {}), d.get("walk", {})]:
		if w.is_empty():
			continue
		var up := Vector3(0, float(w.get("v", d.v)) + float(d.up), 0)
		var ins := Balcony._pts(w.i)
		var outs := Balcony._pts(w.o)
		var step := maxi(1, int(w.posts[1]) / 2)
		var rim: PackedVector3Array = _rim(w)[0]
		for i in range(0, rim.size() - 1, step):
			var c := Balcony._wall(rim[i], rim[mini(i + step, rim.size() - 1)], float(w.h))
			c.points = Transform3D(Basis.IDENTITY, up) * c.points
			out.append(c)
		for i in range(0, outs.size() - 1, step):
			var j := mini(i + step, outs.size() - 1)
			if w.has("dep"):
				var dn := Vector3(0, -0.12, 0)
				hull.call(PackedVector3Array([ins[i] + up, ins[j] + up, outs[i] + up, outs[j] + up, ins[i] + up + dn, ins[j] + up + dn, outs[i] + up + dn, outs[j] + up + dn]))
	for q in leaves(d):
		if q.has("jamb"):
			out.append_array(Jamb.shapes(q.jamb, q.n, q.open))
			continue
		for g: Array in _wings(q):
			var o: Vector3 = g[0] + (g[1] as Vector3) * float(g[3]) * 0.5
			out.append(Shaped._hull_of(o + (q.up as Vector3) * 0.03, o + (q.up as Vector3) * LEAF, (g[1] as Vector3) * float(g[3]) * 0.5, (g[2] as Vector3) * 0.03))
	return out


## Пол башни под точкой в её осях, или -999.
static func floor_at(d: Dictionary, p: Vector3, pad: float) -> float:
	var best := -999.0
	var q := Vector2(p.x, p.z * float(d.side))
	var all := [[d.lid, float(d.v)]] if d.has("crown") else []
	for T: Dictionary in d.st:
		all.append([T.f, float(T.v)])
	for f: Array in all:
		var y: float = f[1] + float(d.up)
		if y > p.y + 0.12 or y < best:
			continue
		if Geometry2D.is_point_in_polygon(q, _pairs(f[0])) or pad > 1.0:
			best = y
	return best


# --- кнопки


## Башня из досок в руках: место по взгляду, остальное - по кнопкам.
static var _memo := {"key": "", "r": {}}


static func hand(s: Yard.Ship, q: Vector3) -> Dictionary:
	var o := {"side": 1 if q.z >= 0.0 else -1, "x": snappedf(q.x, 0.15), "y": snappedf(q.y - Shaped.KEEL.x * 0.5, 0.35), "r": RADII[rad], "tiers": tiers, "roof": ROOFS[roof], "doors": doors_, "style": Balcony.style, "rough": true}
	var key := "%d %d %d %s" % [s.rid, s.skins.size(), s.other.size(), o]
	if _memo.key != key:
		var r := plan(s, o)
		r.local = s.xf.affine_inverse() * (r.xf as Transform3D)
		_memo = {"key": key, "r": r}
	var out: Dictionary = (_memo.r as Dictionary).duplicate()
	out.xf = s.xf * (out.local as Transform3D)
	if out.has("need") and out.bad == "":
		var g := int(out.need.glass)
		if G.player.bag.have("glass") < g:
			out.bad = Lang.t("Нужно стекла: %d") % g
		out.extra = {"glass": g}
	return out


static func modes(a: Acts) -> void:
	a.list.append(Acts.act(Lang.t("Радиус %s м") % G.fmt(RADII[rad]), "@tilt", "", 0.0, func() -> void: rad = (rad + 1) % RADII.size()))
	a.list.append(Acts.act(Lang.t("Ярусов: %d") % tiers, "@tilt", "", 0.0, func() -> void: tiers = tiers % 3 + 1))
	a.list.append(Acts.act(Lang.t("Верх: %s") % ROOF[ROOFS[roof]], "@tilt", "", 0.0, func() -> void: roof = (roof + 1) % ROOFS.size()))
	a.list.append(Acts.act(Lang.t("Вход: %s") % DOORS[doors_], "@tilt", "", 0.0, func() -> void: doors_ = (doors_ + 1) % DOORS.size()))


static func _redo(s: Yard.Ship, p: Build.Piece, with: Dictionary) -> Dictionary:
	var o := _order(p.data)
	o.merge(with, true)
	if o.get("walk", {}) == null:
		o.erase("walk")
	o.stands = true  # стоит, где стоит: переделка её не двигает
	s.other.erase(p)
	var r := plan(s, o)
	s.other.append(p)
	return r


## Стоящая башня с другим заказом: верх, двери, балкон. Борт при этом не трогаем.
static func remake(s: Yard.Ship, p: Build.Piece, with: Dictionary) -> bool:
	var r := _redo(s, p, with)
	if not r.has("data"):
		G.say(str(r.bad), "bad")
		return false
	r.data.erase("again")
	r.data.n = int(r.cost)
	var xf: Transform3D = r.xf
	if s.host:
		xf = s.host.global_transform.affine_inverse() * xf
	Yard.replace(p, s.host, r.data, r.size, xf)
	Yard.touch()
	return true


static func options(a: Acts, q: Build.Piece) -> void:
	var s := Yard.ship_of(q)
	if s == null:
		return
	var p: Build.Piece = q.v._real(q) if q.v else q
	if p == null:
		return
	var d: Dictionary = p.data
	a.label = Lang.t("Башня, верх - %s") % ROOF[d.roof]
	if d.has("walk"):
		a.label += Lang.t("\nС балконом, выходов: %d") % int(d.walk.n)
	var me := q.xf.affine_inverse() * (a.hit.position as Vector3)
	var best := {}
	var bd := 1.0
	for l: Dictionary in leaves(d):
		var o := me - (l.p as Vector3)
		var e := Vector2(o.x, o.z).length()
		if o.y > -0.1 and o.y < LEAF + 0.2 and e < bd:
			bd = e
			best = l
	if not best.is_empty():
		a.list.append(Acts.act(Lang.t("Закрыть") if best.open else Lang.t("Открыть"), "@hand", "take", 0.3, func() -> void: swing(s, p, best.id), true))
	if not a.hand_kind() in ["axe", "saw", "hammer"]:
		return
	a.list.append(Acts.act(Lang.t("Верх: %s") % ROOF[ROOFS[(ROOFS.find(d.roof) + 1) % ROOFS.size()]], "@turn", "", 0.4, func() -> void: remake(s, p, {"roof": ROOFS[(ROOFS.find(d.roof) + 1) % ROOFS.size()]})))
	a.list.append(Acts.act(Lang.t("Вход: %s") % DOORS[(int(d.doors) + 1) % DOORS.size()], "@turn", "", 0.4, func() -> void: remake(s, p, {"doors": (int(d.doors) + 1) % DOORS.size()})))
	if d.has("walk"):
		a.list.append(Acts.act(Lang.t("Выходов на балкон: %d") % (int(d.walk.n) % 3 + 1), "@turn", "", 0.4, func() -> void: remake(s, p, {"walk": {"n": int(d.walk.n) % 3 + 1, "tier": d.walk.t, "style": d.walk.style}})))
		a.list.append(Acts.act(Lang.t("Сменить перила"), "@turn", "", 0.4, func() -> void: remake(s, p, {"walk": {"n": d.walk.n, "tier": d.walk.t, "style": (int(d.walk.style) + 1) % Balcony.STYLES.size()}})))
		a.list.append(Acts.act(Lang.t("Убрать балкон"), a.hand_id(), "strike", 1.0, func() -> void:
			var back := int(d.n)
			if remake(s, p, {"walk": null}):
				G.player.bag.gain({"id": "plank", "n": maxi(1, back - int(_now(s, d).n))})))
		Rank.small(a.list[-1])
	else:
		var t := 0
		for i in (d.st as Array).size():
			if me.y > float(d.st[i].v) + float(d.up) - 0.2:
				t = i
		a.list.append(Acts.act(Lang.t("Балкон вокруг башни"), "plank", "put", 1.4, func() -> void: girdle(s, p, {"n": 1, "tier": t, "style": Balcony.style})))


## Та же башня после переделки.
static func _now(s: Yard.Ship, d: Dictionary) -> Dictionary:
	var all: Array = s.host.parts if s.host else Yard._kin(s.xf.origin, s.rid)
	for q: Build.Piece in all:
		if q.data.get("form", "") == "turret" and int(q.data.keel) == s.rid and int(q.data.side) == int(d.side) and absf(float(q.data.x) - float(d.x)) < 0.05 and absf(float(q.data.y) - float(d.y)) < 0.05:
			return q.data
	return d


## Пристроить балкон из досок в рюкзаке.
static func girdle(s: Yard.Ship, p: Build.Piece, o: Dictionary) -> void:
	var was := int(p.data.n)
	var r := _redo(s, p, {"walk": o})
	if not r.has("data"):
		G.say(str(r.bad), "bad")
		return
	var need := maxi(1, int(r.cost) - was)
	if not G.player.bag.spend("plank", need):
		G.say(Lang.t("Нужно досок: %d") % need, "bad")
		return
	remake(s, p, {"walk": o})
	G.snd.at("nail", G.player.global_position)


static func swing(s: Yard.Ship, p: Build.Piece, id: String) -> void:
	var o: Dictionary = p.data.duplicate(true)
	var ajar: Array = o.get("ajar", [])
	var open := not id in ajar
	if open:
		ajar.append(id)
	else:
		ajar.erase(id)
	o.ajar = ajar
	var at := (p.xf if s.host == null else s.host.global_transform * p.xf).origin
	Yard.replace(p, s.host, o)
	Yard.touch()
	G.snd.at("door_open" if open else "door_close", at)
