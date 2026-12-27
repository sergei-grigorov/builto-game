class_name Tackle
extends RefCounted
## Куда какая снасть идёт. Записаны в судне только главные канаты - фалы, брасы, шкоты, штаги, фордуны; топенанты, гитовы, перты,
## стропы, ватерштаги и путенс-ванты выводятся из рангоута и нигде не хранятся. Что не движется, кладётся один раз (still),
## а что ходит вместе с реей, считает moves - только для той реи, что шевельнулась.

const TAR := Color("5d4a3c")  # стоячий такелаж смолят
const FLARE: Dictionary = {"square": 0.55, "course": 0.52, "topsail": 0.68}  # половина нижней шкаторины в долях верхней

var rig: Rig
var still: Array = []  # [от, до, толщина, цвет, 0 - виден издали или 1 - мелочь]
var blocks: Array[Vector3] = []
var coils: Array[Vector3] = []
var hooks: Dictionary = {}  # рея, гик или штаг -> куда тянутся его снасти
var legs: Dictionary = {}  # канат -> [низ, верх] того хода, за который берутся руками
var _pins: Dictionary = {}
var _frames: Dictionary = {}


func _init(r: Rig) -> void:
	rig = r


func clear() -> void:
	still.clear()
	blocks.clear()
	coils.clear()
	hooks.clear()
	legs.clear()
	_pins.clear()
	_frames.clear()


## Оси мачты: {foot - шпор, up, fwd - к носу, side - к правому борту, th, x - место вдоль киля, parts, deck - палуба над шпором, keel}.
## Пусто - мачта стоит не на киле.
func frame(m: Build.Piece) -> Dictionary:
	if m == null:
		return {}
	if _frames.has(m):
		return _frames[m]
	var k: Build.Piece = rig._by.get(int(m.data.get("keel", -1)))
	if k == null or m.item != "mast":
		_frames[m] = {}
		return {}
	var f := {"m": m, "keel": k, "foot": m.xf * Vector3(-m.size.x * 0.5, 0, 0), "up": m.xf.basis.x.normalized(), "fwd": k.xf.basis.x.normalized(), "side": k.xf.basis.z.normalized(), "th": maxf(m.size.y, m.size.z), "x": float(m.data.get("x", 0.0)), "parts": Spars.parts(m), "bow": m.data.get("step", "") == "bow"}
	f.deck = float(f.parts[0]) if not f.parts.is_empty() and not f.bow else deck(k, f.x) - (k.xf.affine_inverse() * (f.foot as Vector3)).y
	f.boom = rig.spars.any(func(p: Build.Piece) -> bool: return p.fix == "boom" and rig.mast_of(p) == m)
	_frames[m] = f
	return f


## Верх настила над килем в этом месте.
func deck(k: Build.Piece, x: float) -> float:
	var y := 0.0
	for q: Array in rig._floors:
		if q[0] == int(k.data.rid) and x > float(q[1]) - 0.1 and x < float(q[2]) + 0.1:
			y = maxf(y, float(q[3]))
	return y + Shaped.KEEL.x * 0.5


static func on(f: Dictionary, y: float, fore := 0.0, out := 0.0) -> Vector3:
	return (f.foot as Vector3) + (f.up as Vector3) * y + (f.fwd as Vector3) * fore + (f.side as Vector3) * out


## Та же точка в осях киля.
static func _in(f: Dictionary, p: Vector3) -> Vector3:
	return (f.keel as Build.Piece).xf.affine_inverse() * p


## Кромка борта у места x вдоль киля, изнутри, чуть ниже верха.
func edge(k: Build.Piece, x: float, e: float) -> Vector3:
	var list: Array = rig._ribs.get(int(k.data.rid), [])
	if list.is_empty():
		return k.xf * Vector3(x, 0.6, e)
	var a: Build.Piece = list[0]
	var b: Build.Piece = list[-1]
	for p: Build.Piece in list:
		if float(p.data.x) <= x:
			a = p
		elif float(p.data.x) > x:
			b = p
			break
	var at := func(p: Build.Piece) -> Vector3:
		var top := float(p.data.top[1 if e > 0.0 else 0])
		return p.xf * Vector3(0, top - p.size.y * 0.5 + 0.06, (Shaped.breadth(p.data, top) - 0.10) * e)
	var xa := float(a.data.x)
	var xb := float(b.data.x)
	return at.call(a) if xb - xa < 0.05 else (at.call(a) as Vector3).lerp(at.call(b), clampf((x - xa) / (xb - xa), 0.0, 1.0))


## Свободный нагель на кофель-планке у мачты с этой стороны. Где ходит гик, планка стоит только впереди мачты.
func pin(f: Dictionary, e: float) -> Vector3:
	var key := [f.m, e]
	var n := int(_pins.get(key, 0))
	_pins[key] = n + 1
	var fore: bool = f.boom or (n / 2) % 2 == 1
	var k := clampf(float(f.th) / 0.36, 0.7, 1.35)
	var at := on(f, f.deck, (float(f.th) * 0.5 + 0.42) * (1.0 if fore else -1.0))
	var mount := [f.m, fore]
	if not _pins.has(mount):
		_pins[mount] = 1
		rig._mounts.append(["fife", Transform3D(Basis(f.side, f.up, (f.side as Vector3).cross(f.up)) * Basis.from_scale(Vector3.ONE * k), at)])
	return at + (f.side as Vector3) * [0.34, 0.12][n % 2] * k * e + (f.up as Vector3) * 0.62 * k


func rope(a: Vector3, b: Vector3, w: float, col := Rig.HEMP, rank := 1) -> void:
	still.append([a, b, w, col, rank])


## Ходовой конец от блока на мачте вниз, к нагелю: сквозь собачью дыру марса, вплотную к мачте.
func fall(f: Dictionary, from: Vector3, e: float, w := 0.026, rank := 1) -> Vector3:
	var p := pin(f, e)
	var at := from
	if f.parts.size() > 1:
		var y := float(f.parts[1]) - 0.35
		if (from - (f.foot as Vector3)).dot(f.up) > y + 0.5:
			var hole := on(f, y, 0.0, (float(f.th) * 0.5 + 0.15) * e)
			rope(at, hole, w, Rig.HEMP, rank)
			at = hole
	rope(at, p, w, Rig.HEMP, rank)
	coils.append(p)
	return p


# --- что стоит на месте


func lay() -> void:
	clear()
	for l in rig.lines:
		_line(l)
	for m: Build.Piece in rig._masts:
		var f := frame(m)
		if f.is_empty():
			continue
		if f.bow:
			_bow(f)
		else:
			_mast(f)
	for p in rig.spars:
		if p.fix == "yard":
			_yard(p)
		else:
			_boom(p)
	for l in rig.lines:
		if l.data.role == "stay" and l.data.has("sail"):
			_jib(l)


func _hook(p: Build.Piece) -> Dictionary:
	if not hooks.has(p):
		hooks[p] = {"ropes": []}
	return hooks[p]


## Записанный канат: тот его ход, что тянется к рее, движется вместе с ней, остальное лежит.
func _line(l: Build.Piece) -> void:
	var role := str(l.data.role)
	var w := rig.path(l)
	var s := rig.spar_of(l)
	var dark: bool = role in ["shroud", "stay"]
	for q: Array in w[0]:
		var pts: Array = q[0]
		var n := pts.size()
		if role in ["halyard", "brace", "sheet"] and s != null and n > 1:
			var last := role == "halyard"
			# [канат, неподвижный конец]
			_hook(s).ropes.append([l, role, pts[n - 2] if last else pts[1], q[1]])
			for i in range(0 if last else 1, n - 1 - int(last)):
				rope(pts[i], pts[i + 1], q[1], Rig.HEMP, 0)
			if n > 2:
				legs[l] = [pts[0], pts[1]] if last else [pts[-1], pts[-2]]
		else:
			for i in n - 1:
				rope(pts[i], pts[i + 1], q[1], Color(0.42, 0.44, 0.48) if l.data.get("iron", false) else TAR if dark else Rig.HEMP, 0)
	var moving := role in ["halyard", "brace", "sheet"] and s != null
	for i in (w[1] as Array).size():
		# Блок на ноке ходит с реей, его ставит moves.
		if not moving or (i < w[1].size() - 1 if role == "halyard" else i > 0):
			blocks.append(w[1][i])
	coils.append_array(w[2])


func _mast(f: Dictionary) -> void:
	var q: Array = f.parts
	if str(f.m.data.get("rig", "")) in ["cog", "sprit"] and not rig._masts.any(func(p: Build.Piece) -> bool: return p != f.m and p.data.get("keel", 0) == f.m.data.get("keel", -1) and (p.data.get("step", "") == "bow" or float(p.data.get("x", 0.0)) > float(f.x))):
		# Бушприта нет: штаг идёт прямо к верху штевня.
		var k: Build.Piece = f.keel
		var tip := k.xf * (Shaped.stem(k.data, k.size.x)[-1] + Vector3(0, 0.05, 0))
		var a := on(f, f.m.size.x - 0.35, float(f.th) * 0.5)
		rope(a, tip, 0.045, TAR, 0)
		blocks.append(tip.lerp(a, 0.05))
	if q.is_empty():
		return
	var th := float(f.th)
	var ld := Spars.lead(th)
	var top := float(q[1])
	for e: float in [-1.0, 1.0]:
		if str(f.m.data.get("rig", "")) in Rigging.SQUARE:
			# Путенс-ванты: от юферсов марса под площадку, к нижней мачте.
			for k in 4:
				rope(on(f, top - 0.32, -0.50 + 0.373 * k, Spars.rim(f.m) * e), on(f, top - 1.45, -0.10 + 0.07 * k, (th * 0.5 + 0.03) * e), 0.026, TAR)
		if float(q[3]) > 0.0:
			# Брам-ванты через концы краспиц салинга.
			var hi := on(f, f.m.size.x - 0.75, ld[3], 0.05 * e)
			for x: float in [-0.30, 0.02]:
				rope(on(f, float(q[3]) + 0.09, float(ld[1]) + x, 0.60 * e), hi, 0.024, TAR)
				rope(on(f, float(q[3]) + 0.06, float(ld[1]) + x, 0.60 * e), on(f, float(q[3]) - 0.95, ld[1], float(ld[0]) * 0.5 * e), 0.020, TAR)


## Бушприт: ватерштаги вниз к штевню, ватербакштаги к скулам, у утлегаря - мартин-штаги через мартин-гик.
func _bow(f: Dictionary) -> void:
	var m: Build.Piece = f.m
	if m.size.x < 3.0:
		return
	var k: Build.Piece = f.keel
	var q: Array = f.parts
	var l := m.size.x
	var r := float(f.th) * 0.5
	var nock := l * (float(q[0]) - 0.03 if not q.is_empty() else 0.86)
	var stem := Shaped.stem(k.data, k.size.x)
	var n := stem.size()
	var down := -m.xf.basis.y.normalized()
	for i in 2 if l > 7.0 else 1:
		var a := on(f, nock - i * 0.5) + down * r
		var b := k.xf * (stem[n - 3 - i] + Vector3(0.12, 0, 0))
		rope(a, b, 0.045, TAR, 0)
		blocks.append(a.lerp(b, 0.06))
	var x := (k.xf.affine_inverse() * on(f, 0.0)).x
	var tip: float = float(stem[n - 1].x)
	for e: float in [-1.0, 1.0]:
		rope(on(f, nock) + (f.side as Vector3) * r * e, edge(k, minf(x, tip) - 0.4, e) + (f.side as Vector3) * 0.14 * e, 0.036, TAR, 0)
		if not q.is_empty():
			var gig := on(f, l * (float(q[0]) - 0.012)) - Vector3(0, l * 0.13 - 0.08, 0)
			rope(gig, on(f, l * (0.985 if e > 0.0 else 0.80)) - down * r * 1.7, 0.028, TAR)
			rope(gig, edge(k, minf(x, tip) - 0.2, e) + (f.side as Vector3) * 0.14 * e - Vector3(0, 0.12, 0), 0.028, TAR)
	if q.is_empty():
		return
	# Перты утлегаря: на них стоят, когда крепят кливер.
	for e: float in [-1.0, 1.0]:
		var a := on(f, l * 0.97) - down * r
		var b := on(f, l * float(q[0])) - down * r
		var c := a.lerp(b, 0.5) + (f.side as Vector3) * 0.30 * e - Vector3(0, 0.55, 0)
		rope(a, c, 0.018, TAR)
		rope(c, b, 0.018, TAR)


func _yard(p: Build.Piece) -> void:
	var m := rig.mast_of(p)
	var f := frame(m)
	var h := _hook(p)
	if f.is_empty() or p.size.x < 1.6:
		return
	h.f = f
	var tier := int(p.data.get("tier", 0))
	if f.bow:
		# Блинд: топенанты к бушприту, шкоты к скулам.
		var x := _in(f, p.xf.origin).x
		for e: float in [-1.0, 1.0]:
			h[["lift", e]] = on(f, f.m.size.x * 0.90, 0.0, 0.06 * e)
			h[["sheet", e]] = edge(f.keel, x - f.m.size.x * 0.5 - 1.6, e)
			h[["tack", e]] = h[["sheet", e]]
		return
	var out := Spars.ahead(m, tier) - 0.1
	var full: bool = not (f.parts as Array).is_empty()
	var y := Spars.head(m, tier) if full else m.size.x - 0.12
	var sling := (Rig.pivot(p) - (f.foot as Vector3)).dot(f.up) + float(p.data.get("rise", 0.0))
	h.low = null
	for q in rig.spars:
		if q.fix == "yard" and q != p and q.data.get("mast", -1) == p.data.get("mast", -2) and int(q.data.get("tier", 0)) == tier - 1:
			h.low = q
	for e: float in [-1.0, 1.0]:
		h[["lift", e]] = on(f, y, out * 0.5, (float(f.th) * 0.35 + 0.05) * e)
		blocks.append(h[["lift", e]])
		if full and tier == 0:
			fall(f, h[["lift", e]], e)
		if full and tier < 3 and p.data.has("sail"):
			fall(f, on(f, sling - 0.15, 0.0, (float(f.th) * 0.5 + 0.10) * e), e)
		if h.low == null:
			h[["sheet", e]] = edge(f.keel, float(f.x) - p.size.x * 0.34, e)
			h[["tack", e]] = edge(f.keel, float(f.x) + p.size.x * 0.24, e)
			if p.data.has("sail"):
				blocks.append(h[["sheet", e]])
				blocks.append(h[["tack", e]])


func _boom(p: Build.Piece) -> void:
	var m := rig.mast_of(p)
	var f := frame(m)
	var h := _hook(p)
	if f.is_empty() or not p.data.has("sail"):
		return
	h.f = f
	var cut := str(p.data.sail.get("cut", ""))
	var full: bool = not (f.parts as Array).is_empty()
	var back := -float(f.th) * 0.5
	if cut in ["lateen", "lug"]:
		var y := m.size.x - 0.15 if not full else float(f.parts[1]) - 0.25
		h.tye = on(f, y, 0.0, float(f.th) * 0.5 * (1.0 if float(p.data.get("off", 0.0)) >= 0.0 else -1.0))
		var fore: Vector3 = Rig.oblique(p, 0.0).a
		h.tack = edge(f.keel, clampf(_in(f, fore).x - 0.3, -100.0, float(f.keel.size.x) * 0.5 - 0.3), 1.0)
		blocks.append(h.tye)
		return
	if cut == "sprit":
		return
	# Гафель: дирик-фал к топу, у гика топенанты с обоих бортов, у свободного гафеля - эрнс-бакштаги.
	var y := float(f.parts[2]) - 0.12 if full else m.size.x - 0.15
	h.peak = on(f, y, back)
	blocks.append(h.peak)
	if m.size.x > 7.0:
		fall(f, h.peak, 1.0)
	var end := _in(f, p.xf * Vector3(p.size.x * 0.5, 0, 0)).x
	for e: float in [-1.0, 1.0]:
		if cut == "loose":
			h[["vang", e]] = edge(f.keel, maxf(end, -float(f.keel.size.x) * 0.5 + 0.4), e)
			blocks.append(h[["vang", e]])
		else:
			h[["lift", e]] = on(f, (float(f.parts[1]) - 0.4) if full else m.size.x - 0.4, back, 0.10 * e)


func _jib(l: Build.Piece) -> void:
	var h := _hook(l)
	var a := rig.end(l, "a")
	var b := rig.end(l, "b")
	var m: Build.Piece = rig._by.get(int(l.data.a[0]))
	var f := frame(m)
	if f.is_empty() or f.bow:
		return
	h.head = a if a.y > b.y else b
	var j := rig.jib(l)
	var c := _in(f, (j.tack as Vector3) + (j.foot as Vector3))
	var half := float(f.keel.size.x) * 0.5
	var lead := clampf(c.x - 0.5, -half + 0.6, half - 0.5)
	# Шкот крепят на том же уступе борта, над которым висит угол паруса: иначе он резал бы край бака.
	for dx: float in [0.6, 1.4, 2.4]:
		if _in(f, edge(f.keel, lead, 1.0)).y > deck(f.keel, c.x) - 0.2:
			break
		lead = clampf(c.x + dx, -half + 0.6, half - 0.5)
	for e: float in [-1.0, 1.0]:
		h[["sheet", e]] = edge(f.keel, lead, e)
		blocks.append(h[["sheet", e]])
	if not (f.parts as Array).is_empty():
		fall(f, h.head, 1.0 if int(l.data.get("stay", 0)) % 2 == 0 else -1.0)


# --- что ходит


## Нижний угол прямого паруса.
static func clew(p: Build.Piece, t: Transform3D, e: float) -> Vector3:
	var up := maxf(float(p.data.get("up", 0.0)), 0.03)
	var wide: float = lerpf(0.30, float(FLARE[Rig.cloth(p)]), up)
	return t.origin - Vector3(0, p.size.y * 0.5 + float(p.data.sail.h) * up, 0) + t.basis.x * p.size.x * 0.92 * wide * e


## Снасти, что ходят с этой реей, гиком или стакселем: [главные, мелкие, блоки]. Нитка - [от, до, толщина]. Сколько их, от поворота
## не зависит.
func moves(p: Build.Piece) -> Array:
	var main := []
	var fine := []
	var knobs: Array[Vector3] = []
	var h: Dictionary = hooks.get(p, {})
	for q: Array in h.get("ropes", []):
		var l: Build.Piece = q[0]
		var at := Rig.now(p) * Vector3(-p.size.x * 0.5, 0.05, 0) if p.fix == "boom" else Rig.now(p) * Vector3(0, 0.05, 0)
		if q[1] == "halyard":
			if p.fix == "boom" and p.data.has("sail"):
				at = rig.throat(p)
		else:
			at = rig.sheet_end(p, l)
		main.append([at, q[2], q[3]])
		knobs.append(at)
	if h.size() < 2:
		return [main, fine, knobs]
	if p.fix == "yard":
		_yard_moves(p, h, fine, knobs)
	elif p.fix == "boom":
		_boom_moves(p, h, fine)
	elif h.has("head"):
		var up := float(p.data.get("up", 0.0))
		var j := rig.jib(p)
		var c: Vector3 = (j.tack as Vector3) + (j.foot as Vector3) * maxf(up, 0.10)
		fine.append([(j.tack as Vector3) + (j.luff as Vector3) * maxf(up, 0.05), h.head, 0.024])
		for e: float in [-1.0, 1.0]:
			fine.append([c, h[["sheet", e]], 0.026])
		knobs.append(c)
	return [main, fine, knobs]


func _yard_moves(p: Build.Piece, h: Dictionary, fine: Array, knobs: Array[Vector3]) -> void:
	var t := Rig.now(p)
	var L := p.size.x
	var f: Dictionary = h.f
	var back := t.basis.x.cross(Vector3.UP).normalized()
	if back.dot(f.fwd) > 0.0:
		back = -back
	for s: float in [-1.0, 1.0]:
		# s - конец реи, e - с какого он борта.
		var tip := t * Vector3(L * 0.46 * s, 0.03, 0)
		var e := 1.0 if (tip - t.origin).dot(f.side) >= 0.0 else -1.0
		fine.append([tip, h[["lift", e]], 0.024])
		if L > 3.4:
			# Перты: на них стоят, когда крепят парус.
			var mid := t * Vector3(L * 0.25 * s, 0, 0) + back * 0.16 - Vector3(0, 0.62, 0)
			fine.append([t * Vector3(L * 0.45 * s, 0, 0), mid, 0.018])
			fine.append([mid, t * Vector3(L * 0.05 * s, 0, 0) + back * 0.12 - Vector3(0, 0.50, 0), 0.018])
		if not p.data.has("sail"):
			continue
		var c := clew(p, t, s)
		knobs.append(c)
		# Гитов: от шкотового угла к рее, вдоль неё к мачте.
		var q := t * Vector3(L * 0.20 * s, 0, 0) + back * 0.08 - Vector3(0, p.size.y * 0.5 + 0.03, 0)
		fine.append([c, q, 0.020])
		fine.append([q, t * Vector3(0.25 * s, 0, 0) + back * 0.10 - Vector3(0, p.size.y * 0.5 + 0.03, 0), 0.020])
		if h.get("low") != null:
			# Шкот: в нок нижней реи и под ней к мачте.
			var u := Rig.now(h.low)
			var l2: float = h.low.size.x
			var same := s if (u.basis.x).dot(t.basis.x) > 0.0 else -s
			var a := u * Vector3(l2 * 0.465 * same, 0.02, 0)
			fine.append([c, a, 0.028])
			fine.append([a - Vector3(0, 0.12, 0), u * Vector3(0.3 * same, -h.low.size.y * 0.5 - 0.06, 0) + back * 0.10, 0.022])
		else:
			fine.append([c, h[["sheet", e]], 0.030])
			fine.append([c, h[["tack", e]], 0.028])


func _boom_moves(p: Build.Piece, h: Dictionary, fine: Array) -> void:
	if h.has("tye"):
		var q := Rig.oblique(p, 0.0)
		if not rig.has_role(p, "halyard"):
			fine.append([(q.a as Vector3).lerp(q.b, 0.36), h.tye, 0.032])
		fine.append([q.a, h.tack, 0.026])
		return
	if not h.has("peak"):
		return
	var g := rig.gaff(p)
	if p.data.get("sail", {}).has("gaff"):
		fine.append([(g[0] as Vector3).lerp(g[1], 0.92), h.peak, 0.024])
		fine.append([(g[0] as Vector3).lerp(g[1], 0.48), h.peak, 0.024])
	var t := Rig.now(p)
	for e: float in [-1.0, 1.0]:
		if h.has(["vang", e]):
			fine.append([g[1], h[["vang", e]], 0.022])
		elif h.has(["lift", e]):
			fine.append([t * Vector3(p.size.x * 0.46, 0, 0), h[["lift", e]], 0.022])
