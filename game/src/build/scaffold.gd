class_name Scaffold
## Строительные леса вокруг судна на стапеле. Стойки идут по самому широкому месту шпангоутов, поэтому доски, балконы и
## завал борта им не мешают; между ярусами - пологие лестницы, с верхнего настила на палубу - сходни.
## Детали обычные, из построек игрока: data.form = "scaf", data.scaf - номер киля, data.key - место в лесах.
## Оси расчёта: x - к носу, y - вверх от оси киля, z - к правому борту. Обход пролётов: правым бортом от кормы к носу, вокруг
## штевня и левым бортом обратно; у каждого пролёта x - по ходу обхода, z - наружу от судна.

const WIDE := 1.16  # от внутренней стойки до наружной
const GAP := 0.34  # от обшивки до внутренней стойки
const BAY := 2.1  # самый длинный пролёт
const HEAD := 1.85  # ниже под настилом не пройти в рост
const LAND := 0.95  # длина площадки у лестницы
const STAIR := 0.90  # ширина лестницы: между перилами и стойками плечам нужно не меньше 0,9
const LANE := WIDE + 0.15  # где от внутренней стойки начинаются лестницы
const SLOPE := 0.75  # уклон лестницы с земли: 37 градусов
const STEEP := 1.06  # круче лестница между ярусами не бывает
const MID := 1.32  # перед штевнем и за кормой ближе к оси стоек нет: там лежит стапель
const RAIL := 0.98
const POLE := 0.062
const LAP := 0.16  # насколько верхняя жердь заходит на нижнюю, место схвачено вязкой
const LOW := 1.95  # до этой высоты от ног достают рукой
const SWEEP := GAP + LANE + STAIR  # насколько леса с лестницами шире борта
const SIDES: Array[String] = ["R", "L"]
## Порядок сборки внутри яруса. Разбирают наоборот.
const ORDER: Dictionary = {"post": 0, "run": 1, "cross": 2, "brace": 3, "deck": 4, "land": 5, "stair": 6, "rail": 7, "gang": 8}
## Какими слоями снимают ярус: перила со сходнями, лестницы, доски, поперечины, стойки.
const PEEL: Dictionary = {"post": 0, "run": 1, "cross": 1, "brace": 1, "deck": 2, "land": 3, "stair": 3, "rail": 4, "gang": 4, "hop": 4, "lean": 4}
const TONES: Array[Color] = [Color("b9854f"), Color("a9753f"), Color("c4955c")]

static var _webs: Dictionary = {}  # номер киля -> готовые дорожки по настилам
static var _asked := {"rid": 0, "t": 0}  # о лесах уже предупредили


# --- расчёт


## Что поставить: {parts, need, men, bad, why, drop, ring, lv}. parts - по порядку сборки, без того, что уже стоит.
## o: {sides: 0 оба борта, 1 левый, 2 правый; bow, stern - вокруг носа и кормы; tiers: 0 - сами; wide: зазор до борта, 0 - сами}.
## like - то же судно, каким его задумали (в осях киля, см. Shipyard.soon): леса ставят сразу под готовые борта, бак, ют и галереи, хоть на
## киле ещё ни одного шпангоута.
static func plan(s: Yard.Ship, o := {}, like: Yard.Ship = null) -> Dictionary:
	if s == null or s.host != null:
		return _blank(Lang.t("Леса ставят вокруг судна на берегу"))
	like = like if like and not like.ribs.is_empty() else s
	return _draw(s, o, like, _around(s, like))


static func _blank(bad := "") -> Dictionary:
	return {"parts": [], "need": {}, "men": 0, "bad": bad, "why": "", "drop": [], "ring": [], "lv": []}


static var _drafts := {}  # метка -> {d - готовый чертёж, t - до какого времени он верен}. Без d - его ещё считают


## То же, но считает рабочий поток: null - ещё не готово, спросят снова. У большого судна это полсекунды телефона, а спрашивают
## посреди игры. mine - чертёж забирают себе и будут менять.
static func ask(s: Yard.Ship, o := {}, like: Yard.Ship = null, mine := false) -> Variant:
	if s == null or s.host != null or G.player == null or not G.player.active:
		return plan(s, o, like)
	like = like if like and not like.ribs.is_empty() else s
	var around := _around(s, like, true)
	var key := hash([s.rid, s.xf.origin.snappedf(0.01), s.ribs.size(), s.masts.size(), s.other.size(), s.bulks.size(), s.decks.size(), (around.had as Dictionary).size(), (around.alien as Array).size(), o, like.get_instance_id() if like != s else 0])
	var now := Time.get_ticks_msec()
	var was: Dictionary = _drafts.get(key, {})
	if was.has("d") and now < int(was.t):
		if mine:
			_drafts.erase(key)
		return was.d
	if not was.is_empty() and now < int(was.t):
		return null
	for k: int in _drafts.keys():
		if now > int(_drafts[k].t):
			_drafts.erase(k)
	_drafts[key] = {"t": now + 20000}
	_weigh(around, s, like)
	G.job(func() -> void:
		var d := _draw(s, o, like, around)
		(func() -> void: _drafts[key] = {"d": d, "t": Time.get_ticks_msec() + 12000}).call_deferred(), true)
	Yard.touch()  # этот остов читает рабочий поток: себе главный соберёт другой
	return null


## Что видит только главный поток: стоящие леса, стапель, чужие постройки рядом и тела того, с чем леса не должны столкнуться.
static func _around(s: Yard.Ship, like: Yard.Ship, later := false) -> Dictionary:
	var had := {}
	var alien: Array[Build.Piece] = []
	for id in G.build.structure.near(s.xf.origin, s.len() * 0.5 + 16.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null:
			continue
		if p.data.has("scaf"):
			if int(p.data.scaf) == s.rid:
				had[p.data.key] = p
		elif int(p.data.get("keel", 0)) != s.rid and int(p.data.get("rid", 0)) != s.rid and _solid(p):
			alien.append(p)
	var out := {"had": had, "alien": alien, "mid": _mid(s)}
	if not later:
		_weigh(out, s, like)
	return out


static func _weigh(a: Dictionary, s: Yard.Ship, like: Yard.Ship) -> void:
	a.wall = _block(_bits(s), s.xf)
	a.near = _block(a.alien, s.xf)
	a.soon = {}
	if like != s:  # и бушприт с галереями, которых ещё нет: потом им здесь стоять
		a.soon = _block(_bits(like).filter(func(p: Build.Piece) -> bool: return p.data.get("step", "") == "bow" or p.data.get("form", "") in ["balcony", "turret", "figure"]), Transform3D())
	a.swell = PackedVector2Array()
	var back := like.xf.affine_inverse()
	for p in like.other:
		if p.data.form in ["balcony", "figure", "rudder", "turret"]:  # и угловые башенки: леса галеона упирались в них, и отряд от лесов отказывался
			for b: Shape3D in Shaped.shapes(p):
				for v in _points(b):
					var q := back * p.xf * v
					a.swell.append(Vector2(q.x, q.z))


static func _draw(s: Yard.Ship, o: Dictionary, like: Yard.Ship, around: Dictionary) -> Dictionary:
	var d := _blank()
	var had: Dictionary = around.had
	var c := _frame(s, o, had, like, around)
	if c.bad != "":
		d.bad = c.bad
		return d
	_flights(c)
	_fill(c)
	d.ring = c.ring
	d.lv = c.lv
	for q: Dictionary in c.parts:
		if had.has(q.key):
			continue
		var at := _clash(c, q)
		if at > 0:
			if at > 1 and q.data.k in ["stair", "deck"]:
				c.stuck = int(c.get("stuck", 0)) + 1
			continue
		d.parts.append(q)
		for id: String in q.need:
			d.need[id] = int(d.need.get(id, 0)) + int(q.need[id])
	if int(c.get("stuck", 0)) > 3:
		d.bad = Lang.t("Лесам мешает постройка рядом с судном")
	(d.parts as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.rank < b.rank)
	# Перила, которые перегородили бы новый проход, снимают.
	var now := {}
	for q: Dictionary in c.parts:
		now[q.key] = true
	for k: String in had:
		if had[k].data.k == "rail" and not now.has(k) and (c.bays as Dictionary).has(int(had[k].data.get("g", -1))):
			d.drop.append((had[k] as Build.Piece).id)
	d.men = clampi(ceili(d.parts.size() / 40.0), 2, 8)
	d.why = Lang.t("Леса в %d %s, деталей: %d") % [c.lv.size(), G.plural(c.lv.size(), Lang.t("ярус"), Lang.t("яруса"), Lang.t("ярусов")), d.parts.size()]
	return d


## Детали лесов этого киля. rid 0 - любые.
static func standing(rid: int, at: Vector3, l: float) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for id in G.build.structure.near(at, l * 0.5 + 14.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("scaf") and (rid == 0 or int(p.data.scaf) == rid):
			out.append(p)
	return out


## Настоящие станции и расчётные: леса ставят и до шпангоутов, по будущей ширине.
static func _stations(s: Yard.Ship) -> Array:
	var L := s.len()
	var k := s.keel.data
	var j := maxf(L / 3.2, 2.0)
	var w := float(k.get("w", minf(Yard.rib_half(j), L * 0.24)))
	var h := float(k.get("h", Yard.rib_tall(j)))
	var rise := float(k.get("rise", 1.0))
	var out: Array = s.stations.duplicate()
	var big := smoothstep(6.0, 18.0, L)
	for i in 15:
		var x := lerpf(-L * 0.5 + 0.25, Yard.nose(s), i / 14.0)
		var q := Yard.design(s, x, w, h)
		q.merge({"x": x, "top": [q.h, q.h]})
		if i == 0 and Yard.modern(s):
			q.lean = [lerpf(0.15, 0.07, big), rise * 0.86, 0.26 * big, 0.42 * big]
		out.append(q)
	if Yard.modern(s):
		var q := Yard.lines(L, w, h, 4 if Yard.boat(k, L) else int(k.get("hull", 0)))
		for e: Array in [[1.0, 0.35], [0.4, 0.8]]:
			var r := Yard.bluff(L) * float(e[0])
			out.append({"x": L * 0.5 - r, "w": maxf(w * Yard._round(1.0 - r / (L * 0.5), float(q.fore)), 0.12), "h": rise * 0.98, "m": q.bow, "rake": Yard.RAKE * float(e[1]), "curl": rise, "top": [rise, rise]})
	return out


## Общее для расчёта: кольцо стоек, ярусы, какие пролёты нужны. like - по чьим обводам считать.
static func _frame(s: Yard.Ship, o: Dictionary, had: Dictionary, like: Yard.Ship, around: Dictionary) -> Dictionary:
	var x := (s.xf.basis.x * Vector3(1, 0, 1)).normalized()
	var xf := Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), s.xf.origin)
	var st := _stations(like)
	var c := {"s": s, "like": like, "o": o, "xf": xf, "st": st, "had": had, "parts": [], "bad": "", "bays": {}, "stairs": [], "around": around}
	var kept: Dictionary = s.keel.data.get("scaf_plan", {}) if not had.is_empty() else {}
	c.mid = around.mid
	c.ring = kept.get("ring", []) if not kept.is_empty() else _ring(like, st, float(o.get("wide", 0.0)), float(c.mid), around.swell)
	_nodes(c)
	c.lv = _levels(c, kept.get("lv", []))
	if (c.lv as Array).is_empty():
		c.bad = Lang.t("Борт невысокий: до верха и с земли достанут")
		return c
	# Какие пролёты нужны и до какого яруса.
	var m: int = c.m
	var side := int(o.get("sides", 0))
	for g: int in c.at:
		var need := false
		if g >= 100:
			need = o.get("stern", false)
		elif g == m:
			need = o.get("bow", false)
		else:
			var right := g < m
			need = (side == 0 or side == (2 if right else 1)) and ((g if right else 2 * m - g) < int(c.turn) or o.get("bow", false))
		if not need and not had.has("run%d.0" % g):
			continue
		var b: Dictionary = c.at[g]
		var top := _top(c, g) + Shaped.KEEL.x * 0.5
		var list: Array[int] = []
		for l in (c.lv as Array).size():
			var y := float(c.lv[l])
			if y - _ground(c, ((b.a as Vector3) + (b.b as Vector3)) * 0.5 + (b.z as Vector3) * WIDE * 0.5) < 1.3:
				continue
			if l >= int(c.main) and y > top + 0.6 and not had.has("run%d.%d" % [g, l]):
				continue
			list.append(l)
		if not list.is_empty():
			c.bays[g] = list
	# Над баком и ютом настил яруса короче борта. Нижний из двух тянут на два пролёта дальше, иначе лестнице на верхний негде встать.
	var side_ := func(g: int) -> bool: return _is_side(c, g)
	for l in range((c.lv as Array).size() - 2, int(c.main) - 1, -1):
		for g: int in (c.bays as Dictionary).keys():
			if not (c.bays[g] as Array).has(l + 1) or not side_.call(g):
				continue
			for d: int in [-2, -1, 1, 2]:
				if (c.bays as Dictionary).has(g + d) and side_.call(g + d) and (g + d < m) == (g < m) and not (c.bays[g + d] as Array).has(l):
					if d == 0 or not (c.bays[g + d] as Array).has(l - 1):
						continue
					(c.bays[g + d] as Array).append(l)
					(c.bays[g + d] as Array).sort()
	return c


## Сколько места у штевней оставить стапелю: у большого судна он шире.
static func _mid(s: Yard.Ship) -> float:
	var wide := 0.0
	for id in G.build.structure.near(s.xf.origin, s.len() * 0.5 + 3.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "slipway":
			wide = maxf(wide, p.size.z)
	return maxf(MID, wide * 0.5 + 0.17)


## Контур лесов в плане, половина от кормы к носу: [x, z, x, z...]. Берём выпуклую оболочку судна по всей высоте.
static func _ring(s: Yard.Ship, st: Array, wide: float, mid: float, swell: PackedVector2Array) -> Array:
	var pts := PackedVector2Array()
	var put := func(p: Vector2) -> void:
		pts.append(Vector2(p.x, absf(p.y)))
		pts.append(Vector2(p.x, -absf(p.y)))
	for q: Dictionary in st:
		var top := maxf(float(q.top[0]), float(q.top[1]))
		top = float(q.h) if top > 1e5 else top
		var y := 0.2
		while true:
			y = minf(y, top)
			put.call(Vector2(float(q.x) + Shaped.fore(q, y), Shaped.breadth(q, y) + Shaped.THICK))
			if y >= top:
				break
			y += 0.3
	for p in Shaped.stem(s.keel.data, s.len()):
		put.call(Vector2(p.x + 0.15, 0.14))
	for p in swell:
		put.call(p)
	var gap := wide if wide > 0.0 else GAP
	var x0 := 1e9
	var x1 := -1e9
	for p in pts:
		x0 = minf(x0, p.x)
		x1 = maxf(x1, p.x)
	for x: float in [x0, x1]:
		put.call(Vector2(x, mid - gap))
	var poly := Geometry2D.offset_polygon(Geometry2D.convex_hull(pts), gap, Geometry2D.JOIN_ROUND)[0]
	x0 -= gap
	x1 += gap
	# Верхняя ветвь оболочки однозначна по x: по ней и идём.
	var up: Array[Vector2] = []
	for p in poly:
		if p.y > mid + 0.02 and p.x > x0 + gap and p.x < x1 - 0.02:
			up.append(p)
	up.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var last := Vector2(x1, mid)
	var path: Array[Vector2] = [Vector2(x0, up[0].y if not up.is_empty() else mid)]
	for p in up:
		while path.size() > 1 and (path[-1] - path[-2]).cross(p - path[-1]) > 0.0:
			path.pop_back()
		path.append(p)
	while path.size() > 1 and (path[-1] - path[-2]).cross(last - path[-1]) > 0.0:
		path.pop_back()
	path.append(last)
	# Стойки: пролёт не длиннее BAY и не срезает дугу борта заметно.
	var far := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		far.append(far[-1] + path[i].distance_to(path[i - 1]))
	var at := func(u: float) -> Vector2:
		var i := clampi(far.bsearch(u) - 1, 0, path.size() - 2)
		return path[i].lerp(path[i + 1], clampf((u - far[i]) / maxf(far[i + 1] - far[i], 1e-5), 0.0, 1.0))
	var us: Array[float] = [0.0]
	while us[-1] < far[-1] - 0.01:
		var u := us[-1]
		var b := minf(BAY, far[-1] - u)
		while b > 0.9:
			var p: Vector2 = at.call(u)
			var q: Vector2 = at.call(u + b)
			var worst := 0.0
			for k in range(1, 8):
				var e: Vector2 = at.call(u + b * k / 8.0)
				worst = maxf(worst, e.distance_to(Geometry2D.get_closest_point_to_segment(e, p, q)))
			if worst < 0.075:
				break
			b -= 0.1
		us.append(u + b)
	if us.size() > 2 and us[-1] - us[-2] < 0.85:
		us[-2] = (us[-1] + us[-3]) * 0.5
	var out: Array = []
	for u in us:
		var p: Vector2 = at.call(u)
		out.append_array([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
	return out


## Узлы и пролёты кольца. У пролёта: a, b - внутренние углы, x - по ходу, z - наружу, l - длина, t0, t1 - где кончается наружный край.
static func _nodes(c: Dictionary) -> void:
	var half: Array[Vector3] = []
	for i in c.ring.size() / 2:
		half.append(Vector3(c.ring[i * 2], 0, c.ring[i * 2 + 1]))
	var m := half.size() - 1
	c.m = m
	c.turn = m
	for i in m:
		var v := half[i + 1] - half[i]
		if absf(v.z) > absf(v.x) * 0.65:
			c.turn = i
			break
	var inn: Array[Vector3] = half.duplicate()
	for i in range(m, -1, -1):
		inn.append(half[i] * Vector3(1, 1, -1))
	var nn: Array[Vector3] = []
	for i in inn.size() - 1:
		nn.append((inn[i + 1] - inn[i]).normalized().cross(Vector3.UP))
	var outs: Array[Vector3] = []
	for i in inn.size():
		var a := nn[maxi(i - 1, 0)]
		var b := nn[mini(i, nn.size() - 1)]
		var e := (a + b).normalized()
		outs.append(inn[i] + e * WIDE / maxf(e.dot(b), 0.62))
	c.inn = {}
	c.out = {}
	c.at = {}
	for i in inn.size():
		c.inn[i] = inn[i]
		c.out[i] = outs[i]
	for i in inn.size() - 1:
		c.at[i] = _bay(inn[i], inn[i + 1], outs[i], outs[i + 1])
	# За кормой настил прямой, встык к концам бортовых.
	var x := half[0].x
	var zi := half[0].z
	var zo := outs[0].z
	var zs: Array[float] = [-zo, -zi]
	if zi > float(c.mid) + 0.6:
		var k := maxi(1, ceili((zi - float(c.mid)) / BAY))
		for i in k:
			zs.append(-lerpf(float(c.mid), zi, float(k - 1 - i) / k))
		for i in k:
			zs.append(lerpf(float(c.mid), zi, float(i) / k))
	zs.append_array([zi, zo])
	for i in zs.size():
		c.inn[100 + i] = Vector3(x, 0, zs[i])
		c.out[100 + i] = Vector3(x - WIDE, 0, zs[i])
	for i in zs.size() - 1:
		c.at[100 + i] = _bay(c.inn[100 + i], c.inn[101 + i], c.out[100 + i], c.out[101 + i])
	c.last = inn.size() - 1
	c.aft = 100 + zs.size() - 1


static func _bay(a: Vector3, b: Vector3, oa: Vector3, ob: Vector3) -> Dictionary:
	var x := (b - a).normalized()
	return {"a": a, "b": b, "x": x, "z": x.cross(Vector3.UP), "l": a.distance_to(b), "t0": (oa - a).dot(x), "t1": (ob - a).dot(x)}


## Земля или дно под этим местом, в осях расчёта.
static func _ground(c: Dictionary, p: Vector3) -> float:
	if (c.o as Dictionary).has("flat"):
		return -float(c.o.flat)  # места ещё нет: прикидка на ровном берегу
	var q: Vector3 = (c.xf as Transform3D) * p
	return G.world.top(q.x, q.z) - (c.xf as Transform3D).origin.y


## Верх борта над осью киля у этого пролёта.
static func _top(c: Dictionary, g: int) -> float:
	var b: Dictionary = c.at[g]
	var x0 := minf(b.a.x, b.b.x) - 0.45
	var x1 := maxf(b.a.x, b.b.x) + 0.45
	var k := 1 if (b.a.z + b.b.z) > 0.0 else 0
	return _brim(c, x0, x1, k)


static func _brim(c: Dictionary, x0: float, x1: float, k: int) -> float:
	var top := -1.0
	var near := 1e9
	var other := 0.0
	var real: bool = not (c.get("like", c.s) as Yard.Ship).ribs.is_empty()
	for q: Dictionary in c.st:
		if real and not q.has("p"):
			continue
		var y := float(q.top[k])
		if y > 1e5:
			continue
		if float(q.x) >= x0 and float(q.x) <= x1:
			top = maxf(top, y)
		var d := absf(float(q.x) - (x0 + x1) * 0.5)
		if d < near:
			near = d
			other = y
	return top if top > 0.0 else other


## Высоты настилов над осью киля. Один всегда вровень с бортом посередине судна, верхний - с самым высоким местом; старые не двигаются.
static func _levels(c: Dictionary, was: Array) -> Array:
	var up := Shaped.KEEL.x * 0.5 + 0.06
	var L := (c.s as Yard.Ship).len()
	var main := minf(_brim(c, -L * 0.14, L * 0.14, 0), _brim(c, -L * 0.14, L * 0.14, 1)) + up
	var top := main
	for q: Dictionary in c.st:
		for k in 2:
			if q.has("p") and float(q.top[k]) < 1e5:
				top = maxf(top, float(q.top[k]) + up)
	var out: Array = []
	for y: float in was:
		out.append(y)
	if out.is_empty():
		var g: Array[float] = []
		for i: int in c.at:
			if i < 100 and i != int(c.m):
				g.append(_ground(c, c.at[i].a + (c.at[i].z as Vector3) * WIDE * 0.5))
		g.sort()
		var low := g[g.size() / 2]
		var h := main - low
		if h < 1.45 or (c.o as Dictionary).has("own") and maxf(main, top) - low < LOW + 0.15:
			return []  # сама верфь лесов не затевает, пока до самой кромки достают с земли
		var n := maxi(1, floori(h / HEAD))
		for i in n:
			out.append(snappedf(low + h * (i + 1) / n, 0.01))
		if int(c.o.get("tiers", 0)) > 0:
			out = out.slice(0, int(c.o.tiers))
	var more: Array[float] = []
	for y: float in [main, top]:
		var from: float = more[-1] if not more.is_empty() else out[-1]
		if y - from > 1.5:
			var n := maxi(1, roundi((y - from) / 2.15))
			while n > 1 and (y - from) / n < HEAD:
				n -= 1
			for i in n:
				more.append(snappedf(from + maxf((y - from) / n, HEAD) * (i + 1), 0.01))
	if int(c.o.get("tiers", 0)) > 0:
		more.resize(clampi(int(c.o.tiers) - out.size(), 0, more.size()))
	out.append_array(more)
	# До этого яруса настилы идут вдоль всего борта, выше - только у бака и юта.
	c.main = out.size()
	for i in out.size():
		if float(out[i]) > main + 0.3:
			c.main = i
			break
	return out


static func _is_side(c: Dictionary, g: int) -> bool:
	return g < 100 and g != int(c.m) and (g if g < int(c.m) else 2 * int(c.m) - g) < int(c.turn)


## Лестницы. У каждого яруса каждого борта своя, следующая начинается с площадки прежней, вразбежку вдоль борта; не хватает длины
## - начинают сначала, прямо над нижней. d: 1 - спуск к носу, -1 - к корме.
static func _flights(c: Dictionary) -> void:
	var m: int = c.m
	for e in 2:
		var bays: Array[int] = []
		for h in int(c.turn):
			var g := h if e == 0 else 2 * m - h
			if (c.bays as Dictionary).has(g):
				bays.append(g)
		if bays.is_empty():
			continue
		var tiers := 0
		for g in bays:
			tiers = maxi(tiers, (c.bays[g] as Array)[-1] + 1)
		var mine: Array = []
		var low: int = 99
		for g in bays:
			low = mini(low, c.bays[g][0])
		for l in range(low, tiers):
			var groups: Array = []
			for i in bays.size():
				if not (c.bays[bays[i]] as Array).has(l):
					continue
				if groups.is_empty() or groups[-1][-1] != i - 1 or absi(bays[i] - bays[i - 1]) != 1:
					groups.append([])
				groups[-1].append(i)
			for k in groups.size():
				var key := "stair%s%d.%d" % [SIDES[e], k, l]
				var best := {}
				for i: int in groups[k]:
					for d: int in [1, -1]:
						for off: int in [2, 3, 1]:
							var had: Build.Piece = c.had.get(key)
							if had and (int(had.data.a) != bays[i] or int(had.data.d) != d or l > low and int(had.data.f) != (bays[i + off * d] if i + off * d >= 0 and i + off * d < bays.size() else -9)):
								continue
							var f := _flight(c, bays, i, d, off, l, low, mine)
							if f.is_empty():
								continue
							if l == low:
								f.cost += absf(i - clampi(2 * (tiers - 1 - low), 0, bays.size() - 1)) + (1.6 if d < 0 else 0.0)
							if best.is_empty() or f.cost < best.cost:
								best = f
							if l == low:
								break  # до земли пролётов не считают
				if best.is_empty():
					continue
				best.merge({"key": key, "e": e, "k": k})
				mine.append(best)
		c.stairs.append_array(mine)


## Лестница на ярус l с площадкой в пролёте bays[i]. Пусто - так не встанет.
static func _flight(c: Dictionary, bays: Array[int], i: int, d: int, off: int, l: int, low: int, mine: Array) -> Dictionary:
	var r := d if bays[i] < int(c.m) else -d
	var top := _pad(c, bays[i], r)
	var y := float(c.lv[l])
	var f := {"l": l, "a": bays[i], "f": -1, "d": d, "r": r, "cost": 0.0, "pad": top}
	f.top = (top.front as Vector3) + Vector3(0, y, 0)
	if l == low:
		var x: Vector3 = (c.at[bays[i]].x as Vector3) * r
		var go := 0.8
		while go < 9.0:
			var p: Vector3 = (top.front as Vector3) + x * go
			var g := _ground(c, p)
			if g >= y - go * SLOPE:
				f.foot = Vector3(p.x, g, p.z)
				break
			go += 0.1
		if not f.has("foot"):
			return {}
		var w: Vector3 = (c.xf as Transform3D) * (f.foot as Vector3)
		var deep := G.world.water_level(w.x, w.z) - w.y
		if deep > 0.25 and deep < 900.0:
			f.cost += 2.0 + deep * 6.0
	else:
		var j := i + off * d
		if j < 0 or j >= bays.size() or not (c.bays[bays[j]] as Array).has(l - 1):
			return {}
		# Идти к подножию надо по тому же настилу.
		for k in range(mini(i, j), maxi(i, j) + 1):
			if not (c.bays[bays[k]] as Array).has(l - 1):
				return {}
		f.f = bays[j]
		var to := _pad(c, bays[j], r)
		f.foot = (to.back as Vector3) + Vector3(0, float(c.lv[l - 1]), 0)
		f.under = to
		var run := G.flat((f.top as Vector3) - (f.foot as Vector3)).length()
		if ((f.foot as Vector3) - (f.top as Vector3)).dot((c.at[bays[i]].x as Vector3) * r) < 0.5 or (y - float(c.lv[l - 1])) / run > STEEP:
			return {}
		var shared := false
		for q: Dictionary in mine:
			if int(q.l) == l - 1 and int(q.a) == int(f.f) and int(q.d) == d:
				shared = true
		f.cost += (0.0 if shared else 2.5) + (1.0 if d < 0 else 0.0) + absf(off - 2) * 0.4
	var back: Vector3 = top.back
	f.x0 = minf((f.foot as Vector3).x, back.x) - 0.3
	f.x1 = maxf((f.foot as Vector3).x, back.x) + 0.3
	for q: Dictionary in mine:
		if float(f.x0) < float(q.x1) - 0.35 and float(f.x1) > float(q.x0) + 0.35 and (int(q.l) == l or int(q.d) != d):
			return {}
	return f


## Площадка у пролёта: front - край, от которого лестница идёт вниз, back - край, от которого начинается следующая вверх.
static func _pad(c: Dictionary, g: int, r: int) -> Dictionary:
	var b: Dictionary = c.at[g]
	var z: Vector3 = (b.z as Vector3) * (LANE + STAIR * 0.5)
	var t0 := float(b.t0) + 0.04 if r > 0 else float(b.t1) - 0.04 - LAND
	var lo: Vector3 = (b.a as Vector3) + (b.x as Vector3) * t0 + z
	var hi := lo + (b.x as Vector3) * LAND
	return {"g": g, "r": r, "t0": t0, "front": hi if r > 0 else lo, "back": lo if r > 0 else hi, "mid": (lo + hi) * 0.5}


## Все детали по местам.
static func _fill(c: Dictionary) -> void:
	var bays: Dictionary = c.bays
	var lv: Array = c.lv
	# Какие ярусы есть у узла. Углы кормового настила стоят на крайних стойках бортов.
	var at := {}
	var link := func(n: int, list: Array) -> void:
		var had: Array = at.get_or_add(n, [])
		for l: int in list:
			if not l in had:
				had.append(l)
	for g: int in bays:
		link.call(g, bays[g])
		link.call(g + 1, bays[g])
	var pads := {}  # "пролёт.ярус" -> [t0, t1] проёма в перилах
	for f: Dictionary in c.stairs:
		_stair(c, f)
		for q: Array in [[f.pad, f.l], [f.get("under"), int(f.l) - 1]]:
			if q[0] == null:
				continue
			var k := "%d.%d.%d" % [q[0].g, q[1], q[0].r]
			var under := is_same(q[0], f.get("under"))
			var was: Dictionary = pads.get_or_add(k, {"p": q[0], "l": q[1]})
			was["up" if under else "down"] = true  # отсюда уходит лестница вверх, сюда приходит снизу
	for k: String in pads:
		_land(c, k, pads[k])
	var twin := {}
	if at.has(0) or at.has(c.last):
		twin = {100: ["o", c.last], 101: ["i", c.last], c.aft - 1: ["i", 0], c.aft: ["o", 0]}
	for n: int in at:
		var list: Array = at[n]
		list.sort()
		var a: Vector3 = c.inn[n]
		var b: Vector3 = c.out[n]
		var out := (b - a).normalized()
		for l: int in list:
			for row: String in ["i", "o"]:
				if row == "i" and twin.has(n) and at.has(twin[n][1]) and (at[twin[n][1]] as Array).has(l):
					continue
				var p := a if row == "i" else b
				var y1 := float(lv[l]) + (RAIL + 0.05 if row == "o" else -0.05)
				var low: bool = l == list[0]
				var y0 := _ground(c, p) - 0.12 if low else float(lv[l - 1]) + (RAIL + 0.05 if row == "o" else -0.05) - LAP
				_post(c, "post%s%d.%d" % [row, n, l], p, y0, y1, out, l, low, n, [float(lv[l]) - 0.20])
			# Поперечина на прогонах, под доской.
			var ext := 0.0
			for g: int in [n - 1, n]:
				if bays.has(g) and (bays[g] as Array).has(l):
					ext = maxf(ext, _reach(c, g, l))
			var w := a.distance_to(b)
			var side := Vector3.UP.cross(out).normalized() * (0.115 if not (n == c.last or n == c.aft) else -0.115)
			var len := w + 0.34 + ext
			var mid := a + out * (w * 0.5 + 0.02 - ext * 0.5) + side + Vector3(0, float(lv[l]) - 0.10, 0)
			var z := out.cross(Vector3.UP)
			_put(c, "cross%d.%d" % [n, l], "stick", 1, Transform3D(Basis(out, Vector3.UP, z), mid), Vector3(len, 0.1, 0.1), {"k": "cross", "r": 0.048, "b": [snappedf(-w * 0.5 - 0.02 + ext * 0.5, 0.01), snappedf(w * 0.5 - 0.02 + ext * 0.5, 0.01)]}, l, n, 1 if n % 2 == 0 else 0)
	for g: int in bays:
		var b: Dictionary = c.at[g]
		var x: Vector3 = b.x
		var z: Vector3 = b.z
		var bs := Basis(x, Vector3.UP, z)
		var len: float = b.l
		var mid: Vector3 = (b.a as Vector3) + x * len * 0.5
		var side := _is_side(c, g)
		for l: int in bays[g]:
			var y := float(lv[l])
			var t := [snappedf(float(b.t0) - len * 0.5, 0.01), snappedf(float(b.t1) - len * 0.5, 0.01)]
			var big := maxf(len, float(t[1]) - float(t[0]))
			_put(c, "run%d.%d" % [g, l], "stick", 2, Transform3D(bs, mid + z * WIDE * 0.5 + Vector3(0, y - 0.20, 0)), Vector3(big + 0.28, 0.11, WIDE - 0.1), {"k": "run", "l": snappedf(len * 0.5, 0.01), "t": t}, l, g)
			var ext := _reach(c, g, l)
			var z0 := -0.10 - ext
			var z1 := WIDE - 0.08
			_put(c, "deck%d.%d" % [g, l], "plank", 2 + roundi(ext / 0.45), Transform3D(bs, mid + z * (z0 + z1) * 0.5 + Vector3(0, y - 0.025 + (0.008 if g % 2 else 0.0), 0)), Vector3(big + 0.12, 0.05, z1 - z0), {"k": "deck", "l": snappedf(len * 0.5, 0.01), "t": t, "z": [snappedf(z0, 0.01), snappedf(z1, 0.01)], "bd": maxi(2, roundi((z1 - z0) / 0.50)), "tone": g % 3}, l, g)
			# Перила снаружи: у площадки лестницы проём.
			var from := float(b.t0) + 0.05
			var to := float(b.t1) - 0.05
			var how := ""
			for r: int in [1, -1]:
				if pads.has("%d.%d.%d" % [g, l, r]):
					how += "a" if r > 0 else "b"
					if r > 0:
						from = float(b.t0) + 0.04 + LAND
					else:
						to = float(b.t1) - 0.04 - LAND
			if to - from > 0.45:
				_rail(c, "rail%d%s.%d" % [g, how, l], (b.a as Vector3) + x * (from + to) * 0.5 + z * (WIDE - 0.11), bs, to - from, y, l, g, how)
			# Борта рядом нет - перила и с внутренней стороны.
			if l >= int(c.main) and y > _top(c, g) + 0.75:
				_rail(c, "rail%di.%d" % [g, l], mid - z * 0.02, bs, len - 0.1, y, l, g, "e")
			for n: int in [g, g + 1]:
				if _ends(c, g, n, l):
					var a: Vector3 = c.inn[n]
					var o: Vector3 = c.out[n]
					var v := (o - a).normalized()
					var e := v.cross(Vector3.UP)
					if e.dot(x) < 0.0:
						e = -e
					e *= 0.07 if n == g else -0.07
					_rail(c, "rail%d%s.%d" % [g, "n" if n == g else "m", l], (a + o) * 0.5 + e, Basis(v, Vector3.UP, v.cross(Vector3.UP)), a.distance_to(o) - 0.1, y, l, g, "e")
		# Раскосы снаружи, где не мешают лестницам; внизу они держат весь ряд.
		if side and (g if g < int(c.m) else 2 * int(c.m) - g) % 3 == 1:
			for l: int in bays[g]:
				if l >= int(c.main):
					continue
				var lane := (c.stairs as Array).any(func(f: Dictionary) -> bool: return (int(f.a) < int(c.m)) == (g < int(c.m)) and float(f.x0) < maxf(b.a.x, b.b.x) and float(f.x1) > minf(b.a.x, b.b.x))
				if lane and l > 0:
					continue
				var zz := WIDE - 0.11 if lane else WIDE + 0.10
				var p0: Vector3 = (b.a as Vector3) + x * float(b.t0) + z * zz
				var p1: Vector3 = (b.a as Vector3) + x * float(b.t1) + z * zz
				if (g + l) % 2:
					var v := p0
					p0 = p1
					p1 = v
				p0.y = (float(lv[l - 1]) + 0.10) if l > (bays[g] as Array)[0] else maxf(_ground(c, p0), _ground(c, p1)) + 0.25
				p1.y = float(lv[l]) - 0.34
				var ax := (p1 - p0).normalized()
				var len2 := snappedf(p0.distance_to(p1) + 0.3, 0.05)
				_put(c, "brace%d.%d" % [g, l], "stick", 1, Transform3D(Basis(ax, z.cross(ax), z), (p0 + p1) * 0.5), Vector3(len2, 0.09, 0.09), {"k": "brace", "r": 0.044, "b": [snappedf(-len2 * 0.5 + 0.15, 0.01), snappedf(len2 * 0.5 - 0.15, 0.01)]}, l, g)
	_gangs(c)


## Кончается ли здесь настил: дальше на этом ярусе идти некуда.
static func _ends(c: Dictionary, g: int, n: int, l: int) -> bool:
	var o := n - 1 if n == g else n
	if (c.bays as Dictionary).has(o) and (c.bays[o] as Array).has(l):
		return false
	# Бортовой настил выходит на кормовой.
	if g < 100 and (n == 0 or n == int(c.last)):
		var s: int = c.aft - 1 if n == 0 else 100
		return not ((c.bays as Dictionary).has(s) and (c.bays[s] as Array).has(l))
	return true


## Насколько настил вынесен внутрь за стойки: борт выше завален, и до него от стоек уже не достать.
static func _reach(c: Dictionary, g: int, l: int) -> float:
	if not _is_side(c, g):
		return 0.0
	var b: Dictionary = c.at[g]
	var y := float(c.lv[l])
	var gap := 9.0
	for q: Dictionary in c.st:
		if (c.like as Yard.Ship).ribs.is_empty() == q.has("p") or float(q.x) < minf(b.a.x, b.b.x) - 0.7 or float(q.x) > maxf(b.a.x, b.b.x) + 0.7:
			continue
		var h := minf(maxf(float(q.top[0]), float(q.top[1])), 1e5)
		var t := clampf((float(q.x) - b.a.x) / (b.b.x - b.a.x), 0.0, 1.0)
		var z := absf(lerpf(b.a.z, b.b.z, t))
		for dy: float in [-0.4, 0.0, 0.5, 1.4]:
			gap = minf(gap, z - Shaped.breadth(q, clampf(y + dy - 0.15, 0.2, h)))
	gap -= Shaped.THICK + 0.30
	return snappedf(clampf(gap, 0.0, 1.3), 0.05) if gap > 0.22 and gap < 8.0 else 0.0


static func _put(c: Dictionary, key: String, item: String, n: int, xf: Transform3D, size: Vector3, data: Dictionary, l: int, g: int, tie := 0) -> Dictionary:
	data.merge({"form": "scaf", "scaf": (c.s as Yard.Ship).rid, "key": key, "lv": l, "g": g, "n": n})
	var need := {item: n}
	if tie > 0:
		data.tie = tie
		need["rope"] = tie
	var kind := "post" if data.k == "pole" else str(data.k)
	var q := {"key": key, "item": item, "xf": (c.xf as Transform3D) * xf, "size": size, "data": data, "need": need, "lv": l, "ord": int(ORDER[kind]), "rank": l * 100000 + int(ORDER[kind]) * 1000 + g}
	# Где стоит тот, кто работает с земли: снаружи, за лестницей.
	var out := 1.7 if kind in ["stair", "land"] or data.has("lane") else 0.8
	var b: Dictionary = c.at[clampi(g, 100, int(c.aft) - 1) if g >= 100 else clampi(g, 0, int(c.last) - 1)]
	var p: Vector3 = xf.origin
	p += (b.z as Vector3) * (WIDE + out - (p - (b.a as Vector3)).dot(b.z))
	p.y = _ground(c, p)
	q.by = (c.xf as Transform3D) * p
	c.parts.append(q)
	return q


static func _post(c: Dictionary, key: String, p: Vector3, y0: float, y1: float, out: Vector3, l: int, foot: bool, g: int, bands: Array, lane := false) -> void:
	var len := snappedf(y1 - y0, 0.05)
	var mid := y1 - len * 0.5
	var data := {"k": "pole", "r": POLE, "b": []}
	for y: float in bands:
		data.b.append(snappedf(y - mid, 0.01))
	if foot:
		data.foot = 0.12
	else:
		data.b.append(snappedf(-len * 0.5 + LAP * 0.5, 0.01))  # здесь стойка связана с нижней
	if lane:
		data.lane = 1
	_put(c, key, "stick", maxi(1, roundi(len / 2.0)), Transform3D(Basis(Vector3.UP, out.cross(Vector3.UP), out), Vector3(p.x, mid, p.z)), Vector3(len, POLE * 2.0, POLE * 2.0), data, l, g)


static func _rail(c: Dictionary, key: String, p: Vector3, b: Basis, len: float, y: float, l: int, g: int, how: String) -> void:
	len = snappedf(len, 0.02)
	_put(c, key, "stick", 1, Transform3D(b, p + Vector3(0, y + RAIL * 0.5, 0)), Vector3(len, RAIL, 0.08), {"k": "rail", "how": how}, l, g)


static func _stair(c: Dictionary, f: Dictionary) -> void:
	var a: Vector3 = f.foot
	var b: Vector3 = f.top
	var x := (b - a).normalized()
	var len := a.distance_to(b)
	if int(f.f) < 0:
		len += 0.12  # подножие притоплено в землю
	var mid := b - x * len * 0.5
	var turn := 1 if x.cross(Vector3.UP).dot(c.at[f.a].z) > 0.0 else -1  # с какой стороны наружу
	var side := x.cross(Vector3.UP).normalized()
	var up := side.cross(x)
	_put(c, f.key, "plank", maxi(3, roundi(len * 1.3)), Transform3D(Basis(x, up, side), mid - up * 0.03), Vector3(len, 0.06, STAIR), {"k": "stair", "p": snappedf(asin(x.y), 0.01), "o": turn, "a": f.a, "f": f.f, "d": f.d}, f.l, f.a)


## Площадка у лестницы на двух своих стойках.
static func _land(c: Dictionary, k: String, q: Dictionary) -> void:
	var g: int = q.p.g
	var l: int = q.l
	var b: Dictionary = c.at[g]
	var y := float(c.lv[l])
	var z: Vector3 = b.z
	var x: Vector3 = b.x
	var bs := Basis(x, Vector3.UP, z)
	var wide := LANE + STAIR + 0.05 - (WIDE - 0.05)
	_put(c, "land" + k, "plank", 2, Transform3D(bs, (q.p.mid as Vector3) + z * (STAIR * 0.5 + 0.05 - wide * 0.5) + Vector3(0, y - 0.03, 0)), Vector3(LAND + 0.04, 0.06, wide), {"k": "land", "r": q.p.r}, l, g)
	# Край, с которого не уходит и на который не приходит лестница, закрыт перилами.
	for e: Array in [["back", "up", 1], ["front", "down", -1]]:
		if not q.has(e[1]):
			_rail(c, "rail%s%s.%d" % [k.replace(".", "_"), str(e[0])[0], l], (q.p[e[0]] as Vector3) + x * 0.05 * int(q.p.r) * int(e[2]), Basis(z, Vector3.UP, z.cross(Vector3.UP)), STAIR, y, l, g, "p")
	_rail(c, "rail%s" % k.replace(".", "_") + "o.%d" % l, (q.p.mid as Vector3) + z * (STAIR * 0.5 - 0.02), bs, LAND - 0.06, y, l, g, "p")
	var first: int = c.bays[g][0]
	for e in 2:
		var p: Vector3 = (q.p.mid as Vector3) + x * (LAND * 0.5 - 0.02) * (1 if e else -1) + z * (STAIR * 0.5 + 0.09)
		for j: int in c.bays[g]:
			if j > l:
				break
			var low := j == first
			var y0 := _ground(c, p) - 0.12 if low else float(c.lv[j - 1]) + (RAIL + 0.05 if _padded(c, g, j - 1, q.p.r) else -0.05) - LAP
			var y1 := float(c.lv[j]) + (RAIL + 0.05 if _padded(c, g, j, q.p.r) else -0.05)
			_post(c, "post%s%s.%d" % ["uv"[e], ("%d.%d" % [g, q.p.r]).replace(".", "_"), j], p, y0, y1, z, j, low, g, [float(c.lv[j]) - 0.12] if _padded(c, g, j, q.p.r) else [], true)


static func _padded(c: Dictionary, g: int, l: int, r: int) -> bool:
	return (c.stairs as Array).any(func(f: Dictionary) -> bool: return int(f.r) == r and (int(f.a) == g and int(f.l) == l or int(f.f) == g and int(f.l) == l + 1))


## Сходни с верхнего настила через борт на палубу: по одной паре с борта. Палубы ещё нет - и сходней нет.
static func _gangs(c: Dictionary) -> void:
	var s: Yard.Ship = c.s
	if s.decks.is_empty():
		return
	var back := (c.xf as Transform3D).affine_inverse()
	var floors: Array = []
	for p in s.decks:
		var t := back * p.xf
		floors.append([t.affine_inverse(), p.size * 0.5, t.origin.y + Shaped.THICK * 0.5])
	var m: int = c.m
	var held := {}  # ярус -> место сходней другого борта: встречные упёрлись бы друг в друга
	for e in 2:
		for l in (c.lv as Array).size():
			var key := "gang%s.%d" % [SIDES[e], l]
			var best := {}
			for h in int(c.turn):
				var g := h if e == 0 else 2 * m - h
				var top := _brim(c, minf(c.at[g].a.x, c.at[g].b.x) - 0.3, maxf(c.at[g].a.x, c.at[g].b.x) + 0.3, 1 - e) + Shaped.KEEL.x * 0.5
				if not (c.bays as Dictionary).has(g) or not (c.bays[g] as Array).has(l) or absf(top - float(c.lv[l])) > 0.5:
					continue
				var had: Build.Piece = c.had.get(key)
				if had and int(had.data.g) != g:
					continue
				var hop: Build.Piece = c.had.get("hop" + SIDES[e])
				if hop and absf((back * hop.xf.origin).x - (c.at[g].a.x + c.at[g].b.x) * 0.5) < 1.6:
					continue  # здесь уже спускаются внутрь по лестнице
				var q := _gang(c, g, float(c.lv[l]), top, floors, 1.0 if e == 0 else -1.0)
				if q.is_empty():
					continue
				q.cost = absf(h - int(c.turn) * 0.5) + (9.0 if held.get(l, -1) == h else 0.0)
				q.h = h
				if best.is_empty() or q.cost < best.cost:
					q.g = g
					best = q
			if not best.is_empty():
				held[l] = best.h
				_put(c, key, "plank", 4, best.xf, best.size, {"k": "gang", "p": best.p}, l, best.g)


static func _gang(c: Dictionary, g: int, y: float, top: float, floors: Array, side: float) -> Dictionary:
	var b: Dictionary = c.at[g]
	for off: float in [0.5, 0.3, 0.7]:
		var o: Vector3 = (b.a as Vector3).lerp(b.b, off)
		var half := 1e9
		for q: Dictionary in c.st:
			if q.has("p") and absf(float(q.x) - o.x) < 1.6:
				half = minf(half, Shaped.breadth(q, top - Shaped.KEEL.x * 0.5))
		if half > 1e8:
			return {}
		# Точки пути поперёк борта: настил, над бортом, за бортом, палуба.
		var over := maxf(y + 0.03, top + 0.14)
		var pts: Array[Vector2] = [Vector2(absf(o.z) + 0.30, y + 0.03), Vector2(minf(half + 0.12, absf(o.z) - 0.05), over), Vector2(half - 0.34, over)]
		var deck := -9.0
		for f: Array in floors:
			var v: Vector3 = (f[0] as Transform3D) * Vector3(o.x, float(f[2]), side * (half - 0.9))
			if absf(v.x) < float(f[1].x) + 0.05 and absf(v.z) < float(f[1].z) + 0.05 and float(f[2]) < top - 0.05 and float(f[2]) > top - 2.2:
				deck = maxf(deck, float(f[2]))
		if deck < -8.0:
			continue
		var drop := over - deck - 0.08
		var end := half - 0.34 - drop / 0.80
		if drop > 0.12:
			var ok := false
			for f: Array in floors:
				var v: Vector3 = (f[0] as Transform3D) * Vector3(o.x, float(f[2]), side * end)
				ok = ok or absf(v.x) < float(f[1].x) + 0.05 and absf(v.z) < float(f[1].z) + 0.05 and absf(float(f[2]) - deck) < 0.1
			if not ok or end < -half + 0.4:
				continue
			pts.append(Vector2(end, deck + 0.08))
		var xb := Vector3(0, 0, -side)
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		for p in pts:
			lo = lo.min(p)
			hi = hi.max(p)
		var mid := (lo + hi) * 0.5
		var list := []
		for p in pts:
			list.append_array([snappedf(mid.x - p.x, 0.01), snappedf(p.y - mid.y, 0.01)])
		var out := {"xf": Transform3D(Basis(xb, Vector3.UP, xb.cross(Vector3.UP)), Vector3(o.x, mid.y, side * mid.x)), "size": Vector3(hi.x - lo.x, maxf(hi.y - lo.y, 0.08), 0.74), "p": list}
		var data := {"form": "scaf", "k": "gang", "p": list}
		if _knocked(c, out.size, data, (c.xf as Transform3D) * (out.xf as Transform3D), false) != 1:
			return out
	return {}


## Упрётся ли деталь: 1 - в само судно, надстройку, бушприт или пушку, 2 - в чужое, дом рядом. В своё упрётся - леса встанут без неё.
static func _clash(c: Dictionary, q: Dictionary) -> int:
	return _knocked(c, q.size, q.data, q.xf, true)


static func _knocked(c: Dictionary, size: Vector3, data: Dictionary, xf: Transform3D, later: bool) -> int:
	var at := (c.s as Yard.Ship).xf.affine_inverse() * xf
	var own: Array = []
	var box := AABB()
	for a in corners(size, data):
		var pts := at * a
		box = _box(pts) if own.is_empty() else box.merge(_box(pts))
		own.append(pts)
	if _knocks(c.around.wall, own, box) or later and _knocks(c.around.soon, own, box):
		return 1
	return 2 if _knocks(c.around.near, own, box) else 0


static func _bits(s: Yard.Ship) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for list: Array[Build.Piece] in [s.masts, s.other, s.bulks]:
		out.append_array(list)
	return out


static func _solid(p: Build.Piece) -> bool:
	return not (Rig.soft(p) or p.data.get("form", "") in ["net", "hang", "flag"])


static func _box(pts: PackedVector3Array) -> AABB:
	var out := AABB(pts[0], Vector3.ZERO) if not pts.is_empty() else AABB()
	for p in pts:
		out = out.expand(p)
	return out


static var _masses := {}  # деталь -> [её тело в своих осях, размер]: тела стоящего не лепят заново ради каждого чертежа


## Тело чужой детали: [короб, точки] каждого куска, в осях to.
static func _mass(p: Build.Piece, to: Transform3D) -> Array:
	var id := p.get_instance_id()
	var was: Array = _masses.get(id, [])
	if was.is_empty() or was[1] != p.size:
		if _masses.size() > 4000:
			_masses.clear()
		was = [G.build.solids(p).map(func(b: Shape3D) -> PackedVector3Array: return _points(b)), p.size]
		_masses[id] = was
	var xf := to * p.xf
	var all: Array = []
	for b: PackedVector3Array in was[0]:
		if not b.is_empty():
			var pts := xf * b
			all.append([_box(pts).grow(0.01), pts])
	return all


const SLICE := 1.5  # м вдоль киля: чужое разложено ломтями, и деталь лесов сверяют только со своими


## Чужое, разложенное по ломтям вдоль киля. Каждую деталь лесов сверяли со всеми сразу: бриг считался полсекунды, на телефоне - четыре.
static func _block(list: Array[Build.Piece], base: Transform3D) -> Dictionary:
	var to := base.affine_inverse()
	var out := {}
	for p in list:
		if not _solid(p):
			continue
		for e: Array in _mass(p, to):
			var b: AABB = e[0]
			for k in range(floori(b.position.x / SLICE), floori(b.end.x / SLICE) + 1):
				(out.get_or_add(k, []) as Array).append(e)
	return out


static func _knocks(all: Dictionary, own: Array, box: AABB) -> bool:
	for k in range(floori(box.position.x / SLICE), floori(box.end.x / SLICE) + 1):
		for e: Array in all.get(k, []):
			if (e[0] as AABB).intersects(box):
				for pts: PackedVector3Array in own:
					if meet(pts, e[1]):
						return true
	return false


## Пересекаются ли два выпуклых тела, заданные своими точками (GJK): ищем внутри разности тел начало координат.
static func meet(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	var far := func(d: Vector3) -> Vector3:
		var p := a[0]
		var q := b[0]
		var pd := p.dot(d)
		var qd := q.dot(d)
		for v in a:
			if v.dot(d) > pd:
				pd = v.dot(d)
				p = v
		for v in b:
			if v.dot(d) < qd:
				qd = v.dot(d)
				q = v
		return p - q
	var d := a[0] - b[0]
	if d.length_squared() < 1e-9:
		return true
	var s: Array[Vector3] = [far.call(d)]
	d = -s[0]
	for i in 24:
		if d.length_squared() < 1e-12:
			return true
		var p: Vector3 = far.call(d)
		if p.dot(d) <= 0.0:
			return false
		s.append(p)
		# Ближняя к началу часть симплекса: отрезок, треугольник или весь тетраэдр. Последняя точка всегда в ней.
		var o := -p
		if s.size() == 4:
			var out := false
			for f: Array in [[2, 1, 0], [1, 0, 2], [0, 2, 1]]:
				var n := (s[f[0]] - p).cross(s[f[1]] - p)
				if n.dot(s[f[2]] - p) > 0.0:
					n = -n
				if n.dot(o) > 0.0:
					s = [s[f[1]], s[f[0]], p]
					out = true
					break
			if not out:
				return true
		if s.size() == 3:
			var u := s[1] - p
			var v := s[0] - p
			var n := u.cross(v)
			if u.cross(n).dot(o) > 0.0:
				s = [s[1], p]
			elif n.cross(v).dot(o) > 0.0:
				s = [s[0], p]
			else:
				d = n if n.dot(o) > 0.0 else -n
				continue
		var e := s[0] - p
		if e.dot(o) > 0.0:
			d = e.cross(o).cross(e)
		else:
			s = [p]
			d = o
	return false


static func _points(a: Shape3D) -> PackedVector3Array:
	if a is ConvexPolygonShape3D:
		return (a as ConvexPolygonShape3D).points
	var out := PackedVector3Array()
	if a is BoxShape3D:
		for i in 8:
			out.append((a as BoxShape3D).size * 0.5 * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1))
	return out


# --- вид


## Жердь: круглая, чуть бугристая, на концах - окатанный спил.
static func _pole(s: Shaped.Soup, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var x := (b - a).normalized()
	var u := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := u.cross(x)
	var m := a.lerp(b, 0.5)
	if s.far:
		Shaped.tube(s, PackedVector3Array([a, b]), [u * r, u * r], [w * r, w * r], col, 12.0, 4, 1.0, 0.0)
		return
	Shaped.tube(s, PackedVector3Array([a, m, b]), [u * r * 1.05, u * r * 0.98, u * r * 0.92], [w * r * 1.05, w * r * 0.98, w * r * 0.92], col, 12.0, 6, 1.0, 0.55)


## Верёвочная вязка: два витка вокруг жерди.
static func _tie(s: Shaped.Soup, at: Vector3, x: Vector3, r: float) -> void:
	if s.far:
		return
	var u := x.cross(Vector3.UP if absf(x.y) < 0.9 else Vector3.RIGHT).normalized() * (r + 0.020)
	var w := u.cross(x)
	for e: float in [-0.032, 0.032]:
		Shaped.tube(s, PackedVector3Array([at + x * (e - 0.030), at + x * (e + 0.030)]), [u, u], [w, w], Shaped.ROPE * (1.0 if e < 0.0 else 0.94), 0.0, 6, 1.0, 0.6)


## Доска настила: мягкая, с заваленной кромкой.
static func _board(s: Shaped.Soup, a: Vector3, b: Vector3, side: Vector3, h: float, col: Color) -> void:
	var up := side.cross((b - a).normalized()).normalized() * h
	Shaped._beam(s, PackedVector3Array([a, b]), [side, side], [up, up], col, 12.0)


static func soup(s: Shaped.Soup, size: Vector3, d: Dictionary) -> void:
	var tone: Color = TONES[int(d.get("g", 0)) % 3]
	var half := size.x * 0.5
	match str(d.k):
		"pole", "cross", "brace":
			_pole(s, Vector3(-half, 0, 0), Vector3(half, 0, 0), d.r, tone)
			for x: float in d.b:
				_tie(s, Vector3(x, 0, 0), Vector3.RIGHT, d.r)
			if d.has("foot"):
				# Подкладка под ногой: стойка не уходит в землю.
				var x := -half + float(d.foot)
				var e := 0.17
				Shaped.tube(s, PackedVector3Array([Vector3(x - 0.05, 0, 0), Vector3(x + 0.05, 0, 0)]), [Vector3(0, e, 0), Vector3(0, e, 0)], [Vector3(0, 0, e), Vector3(0, 0, e)], Shaped.BOARD, 12.0, 4 if s.far else 8, 0.5, 0.0 if s.far else 0.16)
		"run":
			var z := size.z * 0.5
			_pole(s, Vector3(-float(d.l) - 0.14, 0, -z + 0.055), Vector3(float(d.l) + 0.14, 0, -z + 0.055), 0.050, tone)
			_pole(s, Vector3(float(d.t[0]) - 0.14, 0, z - 0.055), Vector3(float(d.t[1]) + 0.14, 0, z - 0.055), 0.050, tone)
		"deck":
			var n := int(d.bd)
			var w := size.z / n
			for i in n:
				var z := -size.z * 0.5 + (i + 0.5) * w
				var k := (z + (float(d.z[0]) + float(d.z[1])) * 0.5) / WIDE
				var a := lerpf(-float(d.l), float(d.t[0]), k) - 0.07
				var b := lerpf(float(d.l), float(d.t[1]), k) + 0.07
				var col := Shaped.BOARD * (0.90 + 0.05 * ((i + int(d.tone)) % 3))
				_board(s, Vector3(a, 0, z), Vector3(b, 0, z), Vector3(0, 0, w * 0.5 - 0.012), 0.025, Color(col, 1.0))
		"land":
			for i in 3:
				var w := size.z / 3.0
				var col := Shaped.BOARD * (0.92 + 0.04 * (i % 3))
				_board(s, Vector3(-half, 0, -size.z * 0.5 + (i + 0.5) * w), Vector3(half, 0, -size.z * 0.5 + (i + 0.5) * w), Vector3(0, 0, w * 0.5 - 0.010), 0.028, Color(col, 1.0))
			for x: float in [-half + 0.10, half - 0.10]:
				_pole(s, Vector3(x, -0.08, -size.z * 0.5 - 0.06), Vector3(x, -0.08, size.z * 0.5 + 0.08), 0.046, tone)
		"rail":
			var top := size.y * 0.5
			for y: float in [top - 0.04, top - 0.50]:
				_pole(s, Vector3(-half, y, 0), Vector3(half, y, 0), 0.040 if y > 0.0 else 0.034, tone)
				if d.how != "e" and y > 0.0:
					_tie(s, Vector3(-half + 0.06, y, 0), Vector3.RIGHT, 0.040)
			# Кусок перил у проёма держит своя стоечка.
			if d.how in ["a", "b", "ab", "e", "p"]:
				for x: float in {"a": [-half + 0.05], "b": [half - 0.05], "ab": [-half + 0.05, half - 0.05], "e": [], "p": []}[d.how]:
					_pole(s, Vector3(x, -top - 0.02, 0), Vector3(x, top + 0.03, 0), 0.038, tone)
		"stair":
			_steps(s, size, d, tone)
		"gang":
			var p: Array = d.p
			for i in p.size() / 2 - 1:
				var a := Vector3(p[i * 2], float(p[i * 2 + 1]) - 0.025, 0)
				var b := Vector3(p[i * 2 + 2], float(p[i * 2 + 3]) - 0.025, 0)
				var x := (b - a).normalized()
				for e: float in [-1.0, 1.0]:
					_board(s, a - x * 0.03 + Vector3(0, 0, e * 0.18), b + x * 0.03 + Vector3(0, 0, e * 0.18), Vector3(0, 0, 0.17), 0.026, Color(Shaped.BOARD * (0.96 if e > 0.0 else 0.90), 1.0))
				if s.far or absf(x.y) < 0.2:
					continue
				# Набитые рейки: по крутому не скользят.
				var up := Vector3(-x.y, x.x, 0) * signf(x.x)
				for k in range(1, int(a.distance_to(b) / 0.32) + 1):
					var o := a + x * k * 0.32 + up * 0.036
					if (o - b).dot(x) < -0.05:
						Shaped._beam(s, PackedVector3Array([o - Vector3(0, 0, 0.30), o + Vector3(0, 0, 0.30)]), [x * 0.024, x * 0.024], [up * 0.014, up * 0.014], Shaped.DARK, 19.0)


## Лестница: две тетивы из жердей, ровные ступени-доски и поручень с наружной стороны.
static func _steps(s: Shaped.Soup, size: Vector3, d: Dictionary, tone: Color) -> void:
	var half := size.x * 0.5
	var z := size.z * 0.5
	for e: float in [-1.0, 1.0]:
		_pole(s, Vector3(-half, -0.085, e * (z - 0.05)), Vector3(half, -0.085, e * (z - 0.05)), 0.055, tone)
	var tilt := float(d.p)
	var flat := Vector3(cos(tilt), -sin(tilt), 0)  # по ровному вперёд, в осях лестницы
	var up := Vector3(sin(tilt), cos(tilt), 0)
	var n := maxi(2, roundi(size.x * sin(tilt) / 0.235))
	for i in n:
		var c := Vector3(lerpf(-half, half, (i + 0.62) / n), 0.012, 0)
		Shaped._beam(s, PackedVector3Array([c - Vector3(0, 0, z - 0.03), c + Vector3(0, 0, z - 0.03)]), [flat * 0.115, flat * 0.115], [up * 0.022, up * 0.022], Color(Shaped.BOARD * (0.90 + 0.04 * (i % 3)), 1.0), 19.0)
	var o := float(d.o) * (z + 0.005)
	var hand := Vector3(0, 0, o) + up * 0.92
	_pole(s, hand + Vector3(-half + 0.35, 0, 0), hand + Vector3(half - 0.02, 0, 0), 0.038, tone)
	var k := maxi(2, roundi(size.x / 1.5) + 1)
	for i in k:
		var x := lerpf(-half + 0.45, half - 0.12, float(i) / (k - 1))
		_pole(s, Vector3(x, -0.10, o), hand + Vector3(x, 0, 0) + up * 0.04, 0.034, tone)
		_tie(s, hand + Vector3(x, 0, 0), Vector3.RIGHT, 0.040)


# --- столкновения


static func shapes(size: Vector3, d: Dictionary) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	if not str(d.k) in ["run", "deck", "stair", "gang"]:
		var b := BoxShape3D.new()
		b.size = Vector3(size.x, size.y, 0.06) if d.k == "rail" else size
		out.append(b)
		return out
	for pts in corners(size, d):
		var c := ConvexPolygonShape3D.new()
		c.points = pts
		out.append(c)
	return out


static func _slab(a: Vector3, b: Vector3, x: Vector3, y: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a + x + y, a - x + y, a + x - y, a - x - y, b + x + y, b - x + y, b + x - y, b - x - y])


## Углы тел детали. Рабочий поток обходится ими: самих тел он не заводит.
static func corners(size: Vector3, d: Dictionary) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	match str(d.k):
		"run":
			for q: Array in [[-1.0, -float(d.l), float(d.l)], [1.0, float(d.t[0]), float(d.t[1])]]:
				var z := (size.z * 0.5 - 0.055) * float(q[0])
				out.append(_slab(Vector3(q[1] - 0.1, 0, z), Vector3(q[2] + 0.1, 0, z), Vector3(0, 0, 0.045), Vector3(0, 0.045, 0)))
		"deck":
			# Верх - точно по доскам, стык пролётов без порога.
			var pts := PackedVector3Array()
			for e: float in [-1.0, 1.0]:
				var z := size.z * 0.5 * e
				var k := (z + (float(d.z[0]) + float(d.z[1])) * 0.5) / WIDE
				for y: float in [0.025, -0.055]:
					pts.append(Vector3(lerpf(-float(d.l), float(d.t[0]), k) - 0.06, y, z))
					pts.append(Vector3(lerpf(float(d.l), float(d.t[1]), k) + 0.06, y, z))
			out.append(pts)
		"stair":
			var h := size.x * 0.5
			var up := Vector3(sin(float(d.p)), cos(float(d.p)), 0)
			out.append(_slab(Vector3(-h, -0.035, 0), Vector3(h, -0.035, 0), Vector3(0, 0, size.z * 0.5), Vector3(0, 0.065, 0)))
			var o := Vector3(0, 0, float(d.o) * (size.z * 0.5 + 0.02))
			out.append(_slab(o + Vector3(-h + 0.35, 0, 0) + up * 0.48, o + Vector3(h - 0.02, 0, 0) + up * 0.48, Vector3(0, 0, 0.03), up * 0.48))
		"gang":
			var p: Array = d.p
			for i in p.size() / 2 - 1:
				var a := Vector3(p[i * 2], float(p[i * 2 + 1]) - 0.035, 0)
				var b := Vector3(p[i * 2 + 2], float(p[i * 2 + 3]) - 0.035, 0)
				out.append(_slab(a, b, Vector3(0, 0, 0.36), Vector3(0, 0.035, 0)))
		_:
			var half := (Vector3(size.x, size.y, 0.06) if d.k == "rail" else size) * 0.5
			out.append(_slab(Vector3(-half.x, 0, 0), Vector3(half.x, 0, 0), Vector3(0, 0, half.z), Vector3(0, half.y, 0)))
	return out


# --- дорога по лесам


static func touch(rid: int) -> void:
	if _webs.has(rid):
		_webs[rid].t = 0


## Настилы, площадки и лестницы, которые уже стоят, и как с одного пройти на другое.
## {n: [{p - середина, a, b - концы, k, lv, id}], to: [[сосед, точка перехода...]], home - дороги с земли, см. _reachable}
static func web(rid: int, at: Vector3, l: float) -> Dictionary:
	var now := Time.get_ticks_msec()
	var had: Dictionary = _webs.get(rid, {})
	if not had.is_empty() and now < int(had.t):
		return had
	var all: Array[Build.Piece] = []
	var key := 0
	for p in standing(rid, at, l):
		if p.data.k in TREAD:
			all.append(p)
			key += hash(p.id)
	if not had.is_empty() and had.key == key:
		had.t = now + 600
		return had  # дорожки те же. Их собирали заново чуть не каждую секунду, и у большого судна кадр каждый раз стоял
	var n: Array[Dictionary] = []
	var decks := {}  # ярус -> номера настилов
	var bays := {}  # ярус и пролёт -> номера настилов
	var lands: Array[int] = []
	var stairs: Array[int] = []
	for p in all:
		match str(p.data.k):
			"deck":
				var z := WIDE * 0.52 - (float(p.data.z[0]) + float(p.data.z[1])) * 0.5
				var k := 0.52
				(decks.get_or_add(int(p.data.lv), []) as Array).append(n.size())
				(bays.get_or_add(Vector2i(int(p.data.lv), int(p.data.g)), []) as Array).append(n.size())
				n.append({"k": "deck", "lv": int(p.data.lv), "g": int(p.data.g), "id": p.id, "a": p.xf * Vector3(lerpf(-float(p.data.l), float(p.data.t[0]), k), 0.025, z), "b": p.xf * Vector3(lerpf(float(p.data.l), float(p.data.t[1]), k), 0.025, z)})
			"land":
				var c := p.xf * Vector3(0, 0.03, p.size.z * 0.5 - 0.05 - STAIR * 0.5)
				lands.append(n.size())
				n.append({"k": "land", "lv": int(p.data.lv), "g": int(p.data.g), "id": p.id, "a": c, "b": c})
			"stair":
				stairs.append(n.size())
				n.append({"k": "stair", "lv": int(p.data.lv), "g": int(p.data.g), "id": p.id, "low": int(p.data.f) < 0, "a": p.xf * Vector3(-p.size.x * 0.5 + (0.12 if int(p.data.f) < 0 else 0.0), 0.03, 0), "b": p.xf * Vector3(p.size.x * 0.5, 0.03, 0)})
	for q in n:
		q.p = ((q.a as Vector3) + (q.b as Vector3)) * 0.5
	var to: Array = []
	for i in n.size():
		to.append([])
	for lv: int in decks:
		var row: Array = decks[lv]
		for x in row.size():
			var a := n[row[x]]
			for y in range(x + 1, row.size()):
				var b := n[row[y]]
				if (a.p as Vector3).distance_squared_to(b.p) > 36.0:
					continue
				var best := 0.95
				var via := Vector3.INF
				for u: Vector3 in [a.a, a.b]:
					for v: Vector3 in [b.a, b.b]:
						if u.distance_to(v) < best:
							best = u.distance_to(v)
							via = (u + v) * 0.5
				if via != Vector3.INF:
					to[row[x]].append([row[y], [via]])
					to[row[y]].append([row[x], [via]])
	for j in lands:
		var b := n[j]
		for i: int in bays.get(Vector2i(int(b.lv), int(b.g)), []):
			var v := Geometry3D.get_closest_point_to_segment(b.p, n[i].a, n[i].b)
			to[i].append([j, [v]])
			to[j].append([i, [v]])
		for i in stairs:
			for u: Vector3 in [n[i].a, n[i].b]:
				if u.distance_to(b.p) < LAND * 0.5 + 0.25:
					to[j].append([i, [u]])
					to[i].append([j, [u]])
	var d := {"t": now + 600, "n": n, "to": to, "rid": rid, "key": key}
	_webs[rid] = d
	return d


const TREAD: Array[String] = ["deck", "land", "stair"]  # по этому ходят


## Кратчайшая дорога от настила from (-1 - с земли) до каждого: {i: [откуда пришли, точки перехода, сколько метров]}.
static func _reachable(w: Dictionary, from: int) -> Dictionary:
	if from < 0 and w.has("home"):
		return w.home
	var seen := {}
	var open: Array = []
	if from >= 0:
		open.append([0.0, from, -1, []])
	else:
		for i in (w.n as Array).size():
			if w.n[i].k == "stair" and w.n[i].low:
				open.append([0.0, i, -1, []])
	while not open.is_empty():
		var k := 0
		for i in open.size():
			if open[i][0] < open[k][0]:
				k = i
		var q: Array = open.pop_at(k)
		if seen.has(q[1]):
			continue
		seen[q[1]] = [q[2], q[3], q[0]]
		for e: Array in w.to[q[1]]:
			if not seen.has(e[0]):
				open.append([float(q[0]) + (w.n[q[1]].p as Vector3).distance_to(w.n[e[0]].p), e[0], q[1], e[1]])
	if from < 0:
		w.home = seen
	return seen


## На чём стоит человек в этой точке: номер настила или -1.
static func under(w: Dictionary, p: Vector3) -> int:
	var best := -1
	var bd := 1.3
	for i in (w.n as Array).size():
		var q: Dictionary = w.n[i]
		var d := Geometry3D.get_closest_point_to_segment(p, q.a, q.b).distance_to(p) + (0.2 if q.k == "stair" else 0.0)
		if d < bd:
			bd = d
			best = i
	return best


## Точки пути между двумя настилами; from -1 - с земли, to -1 - на землю.
static func way(w: Dictionary, from: int, to: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	if to < 0:
		out = way(w, -1, from)
		out.reverse()
		return out
	var seen := _reachable(w, from)
	if not seen.has(to):
		return out
	var i := to
	var back: Array = []
	while i >= 0:
		back.push_front(i)
		i = seen[i][0]
	for k in back.size():
		var q: Dictionary = w.n[back[k]]
		if k == 0 and from < 0:
			out.append(q.a)  # подножие нижней лестницы
		if k > 0:
			for p: Vector3 in seen[back[k]][1]:
				out.append(p)
		if q.k == "land" and k < back.size() - 1:
			out.append(q.p)
	return out


## Место на настиле, откуда удобно работать в точке at (в мире): {at, path, i, lv}; path - путь ступенями от земли до места.
## Пусто - с земли достают и так, лесов здесь нет или к настилу ещё нет лестницы.
static func stand(s: Yard.Ship, at: Vector3) -> Dictionary:
	return {} if s == null or s.host != null else spot(s.rid, s.xf.origin, s.len(), at)


## Докуда у этого места достают: рукой с земли, а где на настил уже ведёт лестница - с настила.
static func reach(s: Yard.Ship, at: Vector3) -> float:
	var top := G.world.top(at.x, at.z) + LOW
	if s == null or s.host != null:
		return top
	var w := web(s.rid, s.xf.origin, s.len())
	for i: int in _reachable(w, -1):
		var q: Dictionary = w.n[i]
		if q.k == "deck" and float(q.p.y) + LOW > top and G.flat(Geometry3D.get_closest_point_to_segment(at, q.a, q.b) - at).length() < 3.0:
			top = float(q.p.y) + LOW
	return top


## most - не выше какого яруса вставать.
static func spot(rid: int, c: Vector3, l: float, at: Vector3, most := 99) -> Dictionary:
	if at.y - G.world.top(at.x, at.z) < LOW:
		return {}
	var w := web(rid, c, l)
	if (w.n as Array).is_empty():
		return {}
	var seen := _reachable(w, -1)
	var best := {}
	for i: int in seen:
		var q: Dictionary = w.n[i]
		if q.k != "deck" or int(q.lv) > most:
			continue
		# Не с самого края: там, где настил кончается, а перил ещё нет, срывались вниз.
		var in_ := ((q.b as Vector3) - (q.a as Vector3)).limit_length(minf(0.35, (q.a as Vector3).distance_to(q.b) * 0.3))
		var p := Geometry3D.get_closest_point_to_segment(at, (q.a as Vector3) + in_, (q.b as Vector3) - in_)
		var dy := at.y - p.y
		var d := G.flat(at - p).length()
		if dy < -0.8 or dy > 2.3 or d > 3.0:
			continue
		var cost := d + absf(dy - 1.1) * 0.8
		if best.is_empty() or cost < best.cost:
			best = {"cost": cost, "at": p + _level(at - p).limit_length(0.22), "i": i, "lv": int(q.lv), "rid": rid}
	if best.is_empty():
		return {}
	best.path = way(w, -1, best.i)
	(best.path as PackedVector3Array).append(best.at)
	return best


static func _level(v: Vector3) -> Vector3:
	return v * Vector3(1, 0, 1)


## К лестнице подходят спереди, через место перед нижней ступенью. Кто оказывался сбоку, упирался в её перила, за ним вставали остальные,
## и обшивка стояла. late - сперва у него дело на земле: откуда он подойдёт, ещё не известно.
static func front(q: Person, foot: Vector3, up: Vector3, late: bool, carry := "", tries := 0) -> Array:
	var ahead := (q.global_position - foot) * Vector3(1, 0, 1)
	if up.length() < 0.3 or not late and absf(ahead.dot(up.normalized().cross(Vector3.UP))) < 0.6 and ahead.dot(up) < 0.0:
		return []
	var at := Vector3.INF
	for d: float in [1.3, 2.0, 2.8]:
		var mouth := foot - up.normalized() * d
		mouth.y = G.world.top(mouth.x, mouth.z)
		if _open(mouth, foot):
			if Person.fits(mouth + Vector3(0, 0.05, 0)):
				at = mouth
				break
			elif at == Vector3.INF:
				at = mouth  # там сейчас кто-то стоит, но пока он дойдёт, отойдут
	return [{"go": at, "r": 0.8 + 0.5 * tries, "do": "", "t": 0.0, "carry": carry, "fn": Callable()}] if at != Vector3.INF else []


## Шаги человека отряда к такому месту: дойти до лестницы и подняться, а с настила - прямо по нему. carry - что несёт.
## down - перед этим у него есть дело на земле, и с настила он сперва спустится.
## tries - сколько раз до подножия уже не дошли: тогда на лестницу заходят и поодаль от неё.
static func climb(q: Person, st: Dictionary, carry := "", down := false, tries := 0) -> Array:
	var mind := q.brain as Mate
	var out := []
	if down or mind.high.is_empty() or int(mind.high.rid) != int(st.rid):
		# Сперва на ось лестницы, в шаге перед нижней ступенью, а уж потом вверх: сбоку мешают стойки и перила. И это просто место на
		# земле: за ношу его принимали - и отсылали на другую сторону соседнего штабеля.
		var foot: Vector3 = (st.path as PackedVector3Array)[0]
		var up := ((st.path as PackedVector3Array)[1] - foot) * Vector3(1, 0, 1) if (st.path as PackedVector3Array).size() > 1 else Vector3.ZERO
		var by := foot - up.normalized() * 0.8
		by.y = G.world.top(by.x, by.z)
		if up.length() > 0.3 and Person.fits(by + Vector3(0, 0.05, 0)) and absf(by.y - foot.y) < 0.6:
			st.path = PackedVector3Array([by]) + (st.path as PackedVector3Array)
			foot = by
		out.append_array(front(q, foot, up, down, carry, tries))
		out.append({"go": foot, "r": minf(0.9 + 0.6 * tries, 2.4), "foot": true, "do": "", "t": 0.1, "carry": carry, "fn": Callable()})
	var box := {}
	out.append({"go": Vector3.INF, "r": 1.0, "do": "", "t": 99.0, "carry": carry, "high": true, "fn": Callable(), "ride": func(who: Person, dt: float) -> bool:
		if box.is_empty():
			box.i = 0
			box.way = _between(who, st)
		if not _tread(who, box, dt, Mate.LADEN if carry != "" else Mate.LIGHT):
			if who.global_position.y > G.world.top(who.global_position.x, who.global_position.z) + 0.35:
				# Уже на ступенях: отвлекут на полпути - спустится по ним же, а не упрётся в перила.
				(who.brain as Mate).high = {"rid": st.rid, "lv": st.lv, "y": who.global_position.y, "t": 0.0}
			return false
		(who.brain as Mate).high = {"rid": st.rid, "lv": st.lv, "y": (st.at as Vector3).y, "t": 0.0}
		return true})
	return out


## Путь от того места, где человек сейчас: с земли или с другого настила.
static func _between(q: Person, st: Dictionary) -> PackedVector3Array:
	var mind := q.brain as Mate
	if mind.high.has("in"):
		var s := Inboard._ship(int(st.rid), q.global_position)
		if s:
			var out := Inboard.leave(s, q.global_position, int(st.i))
			out.append(st.at)
			return out
	if mind.high.is_empty():
		return st.path
	var w: Dictionary = _webs.get(int(st.rid), {})
	var i := under(w, q.global_position) if not w.is_empty() else -1
	var out := way(w, i, int(st.i)) if i >= 0 and int(st.i) < (w.n as Array).size() else PackedVector3Array()
	out.append(st.at)
	return out


## Шаг по точкам, без падений и столкновений: и по ступеням, и по настилу. true - пришёл.
static func _tread(q: Person, box: Dictionary, dt: float, sp: float) -> bool:
	var path: PackedVector3Array = box.way
	var left := sp * dt
	while int(box.i) < path.size() and left > 0.0:
		var v := path[box.i] - q.global_position
		var slow := 0.62 if absf(v.y) > G.flat(v).length() * 0.35 else 1.0  # по ступеням медленнее
		if G.flat(v).length() > 0.04:
			q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 9.0))
		q.stroll = sp * slow
		if v.length() <= left * slow:
			q.global_position = path[box.i]
			left -= v.length() / slow
			box.i = int(box.i) + 1
		else:
			q.global_position += v.normalized() * left * slow
			left = 0.0
	q.velocity = Vector3.ZERO
	q.state = "walk"
	if int(box.i) < path.size():
		return false
	q.stroll = 0.0
	q.reset_physics_interpolation()
	return true


## Человек на лесах, а дело его уже не здесь: спускается по лестницам. Пусто - остаётся где был.
static func tend(mind: Mate, q: Person, dt: float) -> Array:
	var h: Dictionary = mind.high
	if h.has("in"):
		return Inboard.tend(mind, q, dt)
	if not h.has("way"):
		if q.global_position.y < float(h.y) - 0.9:
			mind.high = {}  # настила под ногами больше нет
			if not q._steps.is_empty() and q._steps[0].get("high", false):
				q._drop_steps()  # с земли верхнюю доску не пришить: возьмётся заново и поднимется
			return []
		var day := G.sky.hour() < 22.0 and G.sky.hour() > 5.4
		if not q._steps.is_empty():
			if q._steps[0].get("high", false) and day:
				h.t = 0.0
				return []
		elif mind.m.job in ["scaffold", "ship", "mend", "skin", "deck", "ribs"] and day:
			h.t = float(h.t) + dt
			if float(h.t) < 5.0:
				return []
		var w := web(int(h.rid), q.global_position, 40.0)
		var i := under(w, q.global_position)
		h.way = way(w, i, -1) if i >= 0 else PackedVector3Array()
		h.i = 0
		if (h.way as PackedVector3Array).is_empty():
			# Лестницу уже сняли: слезает по стойке. А стоит на приставной - по ней.
			var p := q.global_position
			h.way = PackedVector3Array([Vector3(p.x, G.world.top(p.x, p.z) + 0.05, p.z)])
			for l in standing(int(h.rid), p, 8.0):
				var foot := l.xf * Vector3(0, -l.size.y * 0.5 + 0.1, 0.28)
				if l.data.k == "lean" and G.flat(foot - p).length() < 3.0:
					h.way = PackedVector3Array([foot])
	if _tread(q, h, dt, Mate.LIGHT):
		q.global_position.y = G.world.top(q.global_position.x, q.global_position.z) + 0.05
		mind.high = {}
		if not q._steps.is_empty() and q._steps[0].get("high", false):
			q._drop_steps()  # дело осталось наверху
	return [Vector3.INF, 0.0]


# --- отряд


const BATCH := 12  # столько деталей берут одной охапкой


## Судно на киле рядом с игроком: вокруг него и ставят.
static func _near_ship(sq: Squad) -> Yard.Ship:
	var best: Build.Piece = null
	var me := G.player.global_position
	for id in G.build.structure.near(me, 70.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk == 0 and p.data.get("form", "") == "keel" and (best == null or p.xf.origin.distance_to(me) < best.xf.origin.distance_to(me)):
			best = p
	Yard.touch()
	return Yard.ship_of(best) if best else sq.ship()


## Приказ поставить. Возвращает, почему нельзя, или пусто.
static func lay(sq: Squad, o: Dictionary) -> String:
	var s := _near_ship(sq)
	if s == null:
		return Lang.t("Судна на стапеле рядом нет: сперва заложи киль")
	for p in standing(0, s.xf.origin, s.len()):
		if int(p.data.scaf) != s.rid and absf((s.xf.affine_inverse() * p.xf.origin).z) < 8.0:
			return Lang.t("Здесь стоят старые леса: сперва прикажи их разобрать")
	var d := plan(s, o)
	if d.bad != "":
		return d.bad
	if (d.parts as Array).is_empty() and (d.drop as Array).is_empty():
		return Lang.t("Леса уже стоят до самого верха")
	sq.scaf = {"o": o.duplicate(), "rid": s.rid, "at": s.xf.origin, "l": s.len()}
	_settle(sq, s.xf.origin, s)
	return ""


## Приказ разобрать: и леса вокруг судна, и те, что остались после спуска.
static func unlay(sq: Squad) -> String:
	var best: Build.Piece = null
	var me := G.player.global_position
	for id in G.build.structure.near(me, 70.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("scaf") and (best == null or p.xf.origin.distance_to(me) < best.xf.origin.distance_to(me)):
			best = p
	if best == null:
		return Lang.t("Лесов рядом нет")
	var rid := int(best.data.scaf)
	var c := Vector3.ZERO
	var all := standing(rid, best.xf.origin, 130.0)
	for p in all:
		c += p.xf.origin / all.size()
	var far := 0.0
	for p in all:
		far = maxf(far, p.xf.origin.distance_to(c))
	sq.yard.no_woods(rid)
	sq.scaf = {"rid": rid, "at": c, "l": maxf(40.0, far * 2.0 - 20.0)}
	_settle(sq, c, null)
	return ""


## Склад стройки: рядом, но не под настилом.
static func _settle(sq: Squad, c: Vector3, s: Yard.Ship) -> void:
	if sq.depot != Vector3.INF and sq.depot.distance_to(c) < 26.0 and standing(0, sq.depot, 0.0).filter(func(p: Build.Piece) -> bool: return G.flat(p.xf.origin - sq.depot).length() < 2.6).is_empty():
		return
	var me := G.player.global_position
	var z := s.xf.basis.z if s else (me - c) * Vector3(1, 0, 1)
	z = (z * Vector3(1, 0, 1)).normalized()
	if z.dot(me - c) < 0.0:
		z = -z
	var far := float(s.keel.data.get("w", 1.5)) + SWEEP + PAD + 3.2 if s else maxf(7.0, G.flat(me - c).length())
	sq.lodge(c, Squad._ground(c + z * far), float(s.len()) if s else Vehicle.BOAT + 1.0)


static func work(sq: Squad, q: Person, job: String) -> Array:
	return _raise(sq, q) if job == "scaffold" else _strike(sq, q)


static func _end(sq: Squad, job: String, what: String, kind := "ok") -> Array:
	# Верфь затеяла леса сама, а они тут ни к чему - это не отказ, стройка идёт дальше.
	G.say("%s: %s" % [sq.word(), what], "ok" if (sq.scaf.get("o", {}) as Dictionary).has("own") else kind)
	sq.scaf = {}
	var y := sq.yard
	if "scaf" in y.line:
		(y.o.get("off", {}) as Dictionary).erase("scaf")
		y.line.erase("scaf")
		y.ver += 1
		_glance.t = 0
		if y.line.is_empty():
			y._rest()
	# Судно ещё строят - возвращаются к нему. Убрали леса - и то, что ждало, снова можно делать.
	if job == "unscaf":
		y.halt = false
	sq._advance(job, "ship" if not y.line.is_empty() and not y.halt else sq._after())
	return []


## Леса этапом верфи: поставить или, если велено разобрать этап, - снять.
static func stage(sq: Squad, q: Person) -> Array:
	var off: bool = (sq.yard.o.get("off", {}) as Dictionary).has("scaf")
	if sq.scaf.is_empty() and not off:
		sq.scaf = {"o": sq.yard.woods_opt()}
	return _strike(sq, q) if off else _raise(sq, q)


## Для страницы верфи: сколько деталей стоит, сколько осталось и что на них нужно.
static func state(sq: Squad, s: Yard.Ship) -> Dictionary:
	var y := sq.yard
	var near := s  # места киля ещё нет: прикидка по чертежу, как на ровном берегу
	if s == null:
		near = y._virtual()
	var now := Time.get_ticks_msec()
	if now > int(_glance.t) or int(_glance.rid) != near.rid:
		var j := sq.scaf
		if s and j.has("parts") and int(j.get("rid", 0)) == s.rid:
			# Уже ставят: чертёж есть, заново его не считают.
			var rest := {}
			for e: Dictionary in j.parts:
				for id: String in e.need:
					rest[id] = int(rest.get(id, 0)) + int(e.need[id])
			_glance = {"t": now + 1500, "rid": s.rid, "d": {"done": standing(s.rid, s.xf.origin, s.len()).size(), "left": (j.parts as Array).size(), "need": rest, "wait": ""}}
			return _glance.d
		var o: Dictionary = (j.get("o", y.woods_opt()) as Dictionary).duplicate()
		if s == null:
			o.flat = 0.5
		var got: Variant = plan(near, o, y.soon(near)) if y.now else ask(near, o, y.soon(near))
		if got == null:
			# Чертёж считает рабочий поток: до тех пор - прежние числа, а не было их - одни лишь стоящие.
			var old: Dictionary = _glance.d if int(_glance.rid) == near.rid else {}
			_glance = {"t": now + 300, "rid": near.rid, "d": old if not old.is_empty() else {"done": standing(s.rid, s.xf.origin, s.len()).size() if s else 0, "left": 1, "need": {}, "wait": ""}}
			return _glance.d
		var d: Dictionary = got
		_glance = {"t": now + 6000, "rid": near.rid, "d": {"done": standing(s.rid, s.xf.origin, s.len()).size() if s else 0, "left": (d.parts as Array).size(), "need": d.need, "wait": d.bad if s or d.bad == "" or o.has("own") else Lang.t("сначала киль")}}
	return _glance.d


static var _glance := {"t": 0, "rid": 0, "d": {}}


## Игрок далеко: одна деталь по часам. false - время вышло.
static func far_step(y: Shipyard) -> bool:
	var sq := y.s
	var s := y.ship()
	if s == null:
		return false
	sq.scaf.get_or_add("o", y.woods_opt())
	if (y.o.get("off", {}) as Dictionary).has("scaf"):
		var all := standing(s.rid, s.xf.origin, s.len())
		if y._toil < all.size() * 2.0:
			return false
		y._toil -= all.size() * 2.0
		for p in all:
			var got := back(p)
			for id: String in got:
				sq.add(id, int(got[id]))
			G.build.remove(p.id)
		s.keel.data.erase("scaf_plan")
		touch(s.rid)
		_end(sq, "unscaf", Lang.t("леса разобраны, жерди и доски в запасе"))
		return true
	if not sq.scaf.has("parts"):
		var got: Variant = plan(s, sq.scaf.o, y.soon(s)) if y.now else ask(s, sq.scaf.o, y.soon(s), true)
		if got == null:
			return false
		var d: Dictionary = got
		if d.bad != "":
			_end(sq, "scaffold", Lang.low(d.bad), "bad")
			return true
		sq.scaf.merge({"rid": s.rid, "at": s.xf.origin, "l": s.len(), "parts": d.parts, "busy": {}, "drop": d.drop, "pass": 3}, true)
		s.keel.data.scaf_plan = {"ring": d.ring, "lv": d.lv}
	var parts: Array = sq.scaf.parts
	if parts.is_empty():
		_undrop(sq, sq.scaf)
		_end(sq, "scaffold", Lang.t("леса стоят. По лестницам теперь до самого верха"))
		return true
	if not y._pay(parts[0].need, 2.0):
		return false
	_place(parts.pop_front())
	return true


## Насколько леса шире борта: ношу несут снаружи от них.
static func girth(s: Yard.Ship) -> float:
	return 1.0 if s == null or not s.keel.data.has("scaf_plan") else SWEEP + 0.7


## Вокруг чего ставят: судно верфи, хоть его киль ещё тешут, а по отдельному приказу - то, что рядом.
static func _whose(sq: Squad) -> Yard.Ship:
	return sq.yard.frame() if "scaf" in sq.yard.line else sq.ship()


## Верх лесов на пути от a до b: над ним и проносят шпангоут. -INF - там пусто.
static func crest(s: Yard.Ship, a: Vector3, b: Vector3) -> float:
	var top := -INF
	if s == null:
		return top
	for p in standing(s.rid, s.xf.origin, s.len()):
		if p.data.k in ["deck", "rail", "pole", "land"] and p.data.has("g") and G.flat(Geometry3D.get_closest_point_to_segment(Vector3(p.xf.origin.x, a.y, p.xf.origin.z), a, Vector3(b.x, a.y, b.z)) - p.xf.origin).length() < 2.6:
			top = maxf(top, p.xf.origin.y + (p.size.x if p.data.k == "pole" else p.size.y) * 0.5)
	return top


## Что ещё ставить. Чертёж считают раз; когда всё поставлено - сверяют заново, вдруг пока строили, судно подросло.
static func _raise(sq: Squad, q: Person) -> Array:
	var j := sq.scaf
	var s := _whose(sq)
	if s == null or s.host != null:
		return _end(sq, "scaffold", Lang.t("судна на стапеле нет, лесам стоять не у чего"), "bad")
	if not j.has("parts") or int(j.get("rid", 0)) != s.rid:
		var got: Variant = plan(s, j.get("o", {}), sq.yard.soon(s)) if sq.yard.now else ask(s, j.get("o", {}), sq.yard.soon(s), true)
		if got == null:
			return []  # чертёж ещё считают
		var d: Dictionary = got
		if d.bad != "":
			return _end(sq, "scaffold", Lang.low(d.bad), "bad")
		j.merge({"rid": s.rid, "at": s.xf.origin, "l": s.len(), "parts": d.parts, "busy": {}, "drop": d.drop, "pass": int(j.get("pass", 0)) + 1}, true)
		s.keel.data.scaf_plan = {"ring": d.ring, "lv": d.lv}
		if sq.yard.o.has("soon"):
			sq.yard.o.scaf_plan = s.keel.data.scaf_plan  # киль ещё на козлах: план он получит, когда ляжет
	if not j.get("clear", false):
		var fell := _fell(sq, q, s)
		if not fell.is_empty():
			return fell
		j.clear = _trees(sq, s).is_empty()
		if not j.clear:
			return []  # последнее дерево ещё валят
	if not j.get("roots", false):
		var root := _grub(sq, s)
		if not root.is_empty():
			return root
		j.roots = true
	var parts: Array = j.parts
	if parts.is_empty():
		_undrop(sq, j)
		if int(j["pass"]) < 3:
			var more: Variant = plan(s, j.get("o", {}), sq.yard.soon(s)) if sq.yard.now else ask(s, j.get("o", {}), sq.yard.soon(s))
			if more == null:
				return []
			if not (more.parts as Array).is_empty():
				j.erase("parts")
				return []
		return _end(sq, "scaffold", Lang.t("леса стоят. По лестницам теперь до самого верха"))
	var rest := {}
	for e: Dictionary in parts:
		if not (j.busy as Dictionary).has(e.key):
			for id: String in e.need:
				rest[id] = int(rest.get(id, 0)) + int(e.need[id])
	var z := s.xf.basis.z
	# Штабели - за лестницами: раньше доски и жерди сваливали туда, где потом вставали стойки.
	var far := float(s.keel.data.get("w", sq.yard.o.get("w", 1.5))) + SWEEP + PAD + 3.2
	var way := sq.front.supply(q, "scaf", s.xf.origin + z * (far if (sq.depot - s.xf.origin).dot(z) >= 0.0 else -far), rest)
	if not way.is_empty():
		return way
	var some: Array = []
	var lv := int(parts[0].lv)
	for e: Dictionary in parts:
		if int(e.lv) != lv or some.size() >= BATCH:
			break
		if j.busy.has(e.key):
			continue
		if some.is_empty() or e.item == some[0].item and int(e.ord) - int(some[0].ord) < 3 and absf(_apart(s, some[0], e)) < 9.0:
			some.append(e)
	if some.is_empty():
		some = _above(s, j, lv)
	if some.is_empty():
		return []  # ярус доделывают другие
	# Что в прошлый раз не далось, оставляют напоследок: остальное из охапки встанет и без него.
	var rank := {}
	# Одним проходом вдоль борта: стойки, а за ними по пятам прогоны и поперечины к уже стоящим. Раньше шли по разу на каждый вид.
	for e: Dictionary in some:
		rank[e.key] = mini(int(e.get("fails", 0)), 9) * 1000.0 + _apart(s, some[0], e) + int(e.ord) * (BAY + 0.3)
	some.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank[a.key] < rank[b.key])
	var need := {}
	for e: Dictionary in some:
		for id: String in e.need:
			need[id] = int(need.get(id, 0)) + int(e.need[id])
	for id: String in need.keys():
		if sq.count(id) >= int(need[id]):
			continue
		var mk := sq.work(q, "fiber") if id == "rope" and sq.count("fiber") < 4 else _chop(sq, q, id) if id in ["stick", "plank"] and sq.count("log") > 0 else sq._craft(q, id)
		if not mk.is_empty() or id != "rope":
			return mk
		# Волокна вокруг нет: вяжут лыком с тех же жердей.
		need.erase("rope")
		for e: Dictionary in some:
			(e.need as Dictionary).erase("rope")
			(e.data as Dictionary).erase("tie")
	if not sq.spend(need):
		return []
	var carry := "plank" if some[0].item == "plank" else "beam"
	var steps := [sq.front.lift(q, need)]
	var high := {}
	var told := [false]  # бросают всю охапку разом, а не далась только та деталь, за которую взялись
	for i in some.size():
		var e: Dictionary = some[i]
		var fails := int(e.get("fails", 0))
		j.busy[e.key] = true
		var at: Vector3 = (e.xf as Transform3D).origin
		var st := spot(s.rid, s.xf.origin, s.len(), at)
		if not st.is_empty() and fails % 2 == 1:
			# С края настила не вышло: встаёт посередине.
			var d: Dictionary = (web(s.rid, s.xf.origin, s.len()).n as Array)[int(st.i)]
			st.at = Geometry3D.get_closest_point_to_segment(at, d.a, d.b)
			(st.path as PackedVector3Array)[-1] = st.at
		var held: Dictionary = (e.need as Dictionary).duplicate()
		# К самому месту бывает не подойти: там уже жерди, борт или соседний штабель. Со второго раза тянется издали, на длину жерди.
		var one := {"go": e.by, "r": minf(1.5 + 0.75 * fails, 3.2), "do": "build", "sure": true, "t": 1.2, "face": at, "carry": carry, "due": held, "undo": func() -> void:
			(j.busy as Dictionary).erase(e.key)
			if not told[0]:
				told[0] = true
				e.fails = fails + 1
				if G.game.auto and is_instance_valid(q):
					print("    леса: %s не поставил %s (%s, ярус %d, раз %d): стоит %s, выше земли %.1f, надо к %s, деталь %s, с настила %s, на лесах %s, взялся %s, осталось %.2f, шагов %d, упирался %d, падает %.1f, тревога %s, отдых %.1f" % [q.pname, e.key, e.data.k, int(e.lv), fails + 1, q.global_position.snappedf(0.1), q.global_position.y - G.world.top(q.global_position.x, q.global_position.z), (e.by as Vector3).snappedf(0.1), at.snappedf(0.1), not st.is_empty(), (q.brain as Mate).high.get("lv", "-") if q.brain is Mate else "?", q._on, q._left, q._steps.size(), q._path_v, q._drop_v, q.alarm.get("do", "-"), (q.brain as Mate)._rest if q.brain is Mate else 0.0])
			for id: String in held:
				sq.add(id, int(held[id])), "fn": func() -> void:
			(j.busy as Dictionary).erase(e.key)
			(j.parts as Array).erase(e)
			if not _place(e):
				for id: String in held:
					sq.add(id, int(held[id]))}
		if not st.is_empty():
			if high.is_empty() or (high.at as Vector3).distance_to(st.at) > 0.5:
				var up := climb(q, st, carry, false, fails)
				if not high.is_empty():
					up = [up[-1]]
				steps.append_array(up)
			high = st
			one.go = Vector3.INF
			one.high = true
		elif not high.is_empty():
			high = {}
		steps.append(one)
	return steps


## Сколько шагать от детали к детали вокруг корпуса, со знаком: за спиной у неё борт, и до той, что напротив, идут в обход. Раньше
## мерили напрямик, и одну охапку жердей разносили по обоим бортам, раз за разом обходя нос.
static func _apart(s: Yard.Ship, a: Dictionary, b: Dictionary) -> float:
	var wide := float(s.keel.data.get("w", 1.5)) + WIDE
	var h := s.len() * 0.5 + WIDE
	var back_ := s.xf.affine_inverse()
	var u := []
	for e: Dictionary in [a, b]:
		var p: Vector3 = back_ * (e.xf as Transform3D).origin
		var x := clampf(p.x, -h, h)
		var z := clampf(p.z, -wide, wide)
		# Обход: левый борт от кормы к носу, вокруг носа, правый обратно, вокруг кормы.
		if minf(h - absf(x), wide - absf(z)) == wide - absf(z):
			u.append(x + h if z < 0.0 else 2.0 * h + 2.0 * wide + (h - x))
		else:
			u.append(2.0 * h + (z + wide) if x > 0.0 else 4.0 * h + 2.0 * wide + (wide - z))
	var round_ := 4.0 * (h + wide)
	return wrapf(float(u[1]) - float(u[0]), -round_ * 0.5, round_ * 0.5)


const APART := 3.2  # дальше этого друг другу не мешают: ни деталь на детали не лежит, ни люди не толкутся


## Ярус разобрали по рукам, но с одного конца он уже готов: там начинают следующий, а не ждут, пока закончат на другом. Лестницы
## яруса должны стоять, и на его настил есть откуда встать.
static func _above(s: Yard.Ship, j: Dictionary, lv: int) -> Array:
	var low: Array = (j.parts as Array).filter(func(e: Dictionary) -> bool: return int(e.lv) == lv)
	if low.any(func(e: Dictionary) -> bool: return e.data.k in ["stair", "land"]):
		return []
	var some: Array = []
	var wait: Array = low
	for e: Dictionary in j.parts:
		if int(e.lv) == lv:
			continue
		if int(e.lv) > lv + 1 or some.size() >= BATCH:
			break
		var at: Vector3 = (e.xf as Transform3D).origin
		if j.busy.has(e.key) or wait.any(func(o: Dictionary) -> bool: return int(o.lv) == lv and G.flat((o.xf as Transform3D).origin - at).length() < APART or int(o.lv) > lv and int(o.ord) < int(e.ord) and G.flat((o.xf as Transform3D).origin - at).length() < APART) \
				or not some.is_empty() and (e.item != some[0].item or int(e.ord) != int(some[0].ord) or absf(_apart(s, some[0], e)) > 9.0) \
				or at.y - G.world.top(at.x, at.z) >= LOW and spot(s.rid, s.xf.origin, s.len(), at).is_empty():
			wait.append(e)
			continue
		some.append(e)
	return some


## Деревья, что стоят на месте лесов.
static func _trees(_sq: Squad, s: Yard.Ship) -> Array:
	var out := []
	var back := s.xf.affine_inverse()
	var wide := float(s.keel.data.get("w", 1.5)) + GAP + LANE + STAIR + 0.5
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var d: Dictionary = FloraDefs.LIST[it.k]
			if d.t != "tree" or G.flora.gone.has(it.id):
				continue
			var p := back * (it.p as Vector3)
			if absf(p.x) < s.len() * 0.5 + 2.4 and absf(p.z) < wide:
				out.append(it)
	return out


## Пни под лесами и на тропе вокруг них корчуют: об них спотыкались с жердью на плече, и стойку на пень не поставить.
static func _grub(sq: Squad, s: Yard.Ship) -> Array:
	var back := s.xf.affine_inverse()
	var wide := float(s.keel.data.get("w", 1.5)) + SWEEP + PAD + 0.8
	for e: Dictionary in G.flora.standing(s.xf.origin, s.len() * 0.5 + wide + 3.0):
		var p := back * (e.p as Vector3)
		if e.t != "stump" or sq._taken.has("root:" + str(e.id)) or absf(p.x) > s.len() * 0.5 + 4.0 or absf(p.z) > wide:
			continue
		var key := "root:" + str(e.id)
		sq._taken[key] = true
		var free := func() -> void: sq._taken.erase(key)
		return [{"go": (e.p as Vector3) + (s.xf.basis.z * signf(p.z) * Vector3(1, 0, 1)).normalized() * (0.75 + float(e.r)), "r": 1.3, "do": "dig", "t": 7.0, "face": e.p, "carry": "", "undo": free, "fn": func() -> void:
			free.call()
			if G.flora.stumps.has(e.id):
				G.flora.uproot(e.id)
				Fx.burst((e.p as Vector3) + Vector3(0, 0.3, 0), Color("6b5138"), 12, 2.0, 0.05)
				G.snd.any("dig", 3, e.p, -2.0)}]
	return []


## Сперва место расчищают: дерево сквозь настил не растёт.
static func _fell(sq: Squad, q: Person, s: Yard.Ship) -> Array:
	for it: Dictionary in _trees(sq, s):
		if sq._taken.has(it.id):
			continue
		sq._taken[it.id] = true
		# Рубят со стороны судна: дерево падает от того, кто рубит, - наружу, а не на киль.
		var by := (it.p as Vector3) - (s.xf.basis.z * signf((s.xf.affine_inverse() * (it.p as Vector3)).z) * Vector3(1, 0, 1)).normalized() * 0.95
		var free := func() -> void: sq._taken.erase(it.id)
		return [{"go": by, "r": 1.3, "do": "chop", "t": 60.0, "face": it.p, "carry": "", "undo": free, "each": func() -> bool: return G.flora.gone.has(it.id) or G.flora.chop(it, q.global_position, 2.4) <= 0.0, "fn": free}]
	return []


## Жерди и доски впрок: сразу из нескольких брёвен, а не по одному на каждую мелочь.
static func _chop(sq: Squad, q: Person, id: String) -> Array:
	var n := mini(sq.count("log"), 3)
	var each := int(Squad.CRAFT[id][1])
	return [{"go": sq._by_depot(q), "r": 1.6, "do": "saw", "t": 4.0 + 1.5 * n, "face": sq.depot, "carry": "", "fn": func() -> void:
		n = mini(n, sq.count("log"))
		if n > 0 and sq.spend({"log": n}):
			sq.gain(q, id, n * each)
		Fx.burst(sq.depot + Vector3(0, 0.8, 0), Color("e3b878"), 12, 1.0)}]


## Поставить деталь на место. false - место уже занято.
static func _place(e: Dictionary) -> bool:
	var xf: Transform3D = e.xf
	for id in G.build.structure.near(xf.origin, 0.4):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("key", "") == e.key and int(p.data.get("scaf", 0)) == int(e.data.scaf):
			return false
	G.build.aloft = not e.data.has("foot")
	G.build.add(e.item, xf, e.size, (e.data as Dictionary).duplicate(true), true)
	G.build.aloft = false
	touch(int(e.data.scaf))
	G.snd.at("nail" if e.data.k in ["deck", "land", "stair", "gang"] else "place_wood2", xf.origin, -5.0)
	return true


## Поставить всё разом - для проверок и готовых верфей.
static func build(s: Yard.Ship, o := {}) -> Dictionary:
	var d := plan(s, o)
	if d.bad == "":
		for it: Dictionary in _trees(null, s):
			G.flora.remove(it, 0)
		s.keel.data.scaf_plan = {"ring": d.ring, "lv": d.lv}
		_undrop(null, d)
		for e: Dictionary in d.parts:
			_place(e)
	return d


static func _undrop(sq: Squad, j: Dictionary) -> void:
	for id: int in j.get("drop", []):
		var p: Build.Piece = G.build.parts.get(id)
		if p:
			if sq:
				var got := back(p)
				for k: String in got:
					sq.add(k, int(got[k]))
			G.build.remove(id)
	j.drop = []


## Что вернётся, если снять деталь.
static func back(p: Build.Piece) -> Dictionary:
	if p.data.has("mat"):
		return (p.data.mat as Dictionary).duplicate()
	var out := {p.item: int(p.data.get("n", 1))}
	if p.data.has("tie"):
		out["rope"] = int(p.data.tie)
	return out


## Можно ли снять деталь, пока на том же ярусе ещё возятся с тем, что идёт прежде неё: рядом с ней такого не осталось. Пока целы
## перила, под ногами у людей ничего не трогают, а ярус ниже ждёт, пока верхний не снимут весь.
static func _loose(p: Build.Piece, r: int, top: int, all: Array, rank: Callable) -> bool:
	if top % 100 >= int(PEEL.rail) or r / 100 != top / 100:
		return false
	for o: Build.Piece in all:
		if rank.call(o) <= r:
			return true  # дальше по порядку только ровня и то, что ниже
		if G.flat(o.xf.origin - p.xf.origin).length() < APART:
			return false
	return true


## Стоят ли уже вокруг этого места все леса, что задуманы.
static func done_by(j: Dictionary, at: Vector3) -> bool:
	return not (j.parts as Array).any(func(e: Dictionary) -> bool: return G.flat((e.xf as Transform3D).origin - at).length() < APART + 1.0)


## Разбирают сверху вниз и в обратном порядке: перила, лестницы, доски, жерди. Пока на ярусе люди, его не трогают.
static func _strike(sq: Squad, q: Person) -> Array:
	var j := sq.scaf
	if not j.has("rid"):
		var bad := unlay(sq)
		if bad != "":
			return _end(sq, "unscaf", Lang.low(bad), "bad")
		j = sq.scaf
	j.get_or_add("busy", {})
	var all := standing(int(j.rid), j.at, float(j.l))
	if j.has("only"):
		all.assign(all.filter(func(p: Build.Piece) -> bool: return p.data.key in j.only))  # только то, что мешает спуску
	if all.is_empty():
		# Последние охапки ещё несут к складу: приказ исполнен, когда они там.
		if int(j.get("out", 0)) > 0:
			if Time.get_ticks_msec() < int(j.get_or_add("till", Time.get_ticks_msec() + 45000)):
				return []
		if j.has("only"):
			sq.scaf = {}
			return []
		for id in G.build.structure.near(j.at, 40.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.data.get("form", "") == "keel" and int(p.data.get("rid", 0)) == int(j.rid):
				p.data.erase("scaf_plan")
		return _end(sq, "unscaf", Lang.t("леса разобраны, жерди и доски в запасе"))
	var rank := func(p: Build.Piece) -> int: return int(p.data.lv) * 100 + int(PEEL["post" if p.data.k == "pole" else p.data.k])
	all.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return rank.call(a) > rank.call(b))
	if sq.mates.any(func(m: Dictionary) -> bool: return sq.person(m) != null and sq.person(m).brain is Mate and (sq.person(m).brain as Mate).high.has("in")):
		all.assign(all.filter(func(p: Build.Piece) -> bool: return p.data.k in ["rail", "brace"]))  # кто-то ещё в корпусе: выходит он по лестницам и сходням
		if all.is_empty():
			return []
	var top: int = rank.call(all[0])
	var some: Array[Build.Piece] = []
	for p in all:
		var r: int = rank.call(p)
		if some.size() >= BATCH or not some.is_empty() and r != rank.call(some[0]):
			break
		if not j.busy.has(p.data.key) and (some.is_empty() or p.xf.origin.distance_to(some[0].xf.origin) < 7.5) and (r == top or _loose(p, r, top, all, rank)):
			some.append(p)
	if some.is_empty():
		return []
	var lv := int(some[0].data.lv)
	var kind: int = rank.call(some[0]) % 100
	if kind != int(PEEL.rail):
		# Настил и лестницу снимают из-под ног: сперва все спускаются ярусом ниже.
		var y := some[0].xf.origin.y
		if standing(int(j.rid), G.player.global_position, 0.0).any(func(p: Build.Piece) -> bool: return p.data.k == "deck" and int(p.data.lv) >= lv and G.flat(p.xf.origin - G.player.global_position).length() < 1.7 and absf(G.player.global_position.y - p.xf.origin.y) < 0.8):
			if Time.get_ticks_msec() > int(j.get("say", 0)):
				j.say = Time.get_ticks_msec() + 20000
				G.say(Lang.t("%s: сойди с лесов, разбираем этот ярус") % sq.word(), "bad")
			return []
		for m: Dictionary in sq.mates:
			var o := sq.person(m)
			if o and o.brain is Mate and not (o.brain as Mate).high.is_empty() and int((o.brain as Mate).high.get("lv", 0)) >= lv and absf(o.global_position.y - y) < 4.0:
				return []
	var steps := []
	var bag := {}
	var high := {}
	var carry := ""
	for p in some:
		var key: String = p.data.key
		var id := p.id
		var at := p.xf.origin if not p.data.k in ["hop", "lean"] else p.xf * Vector3(0, p.size.y * 0.5, 0)
		j.busy[key] = true
		var st := spot(int(j.rid), j.at, float(j.l), at, lv if kind == int(PEEL.rail) else lv - 1)
		var one := {"go": _beside(p), "r": 1.6, "do": "cut", "t": 0.9, "face": at, "carry": carry, "undo": func() -> void: (j.busy as Dictionary).erase(key), "fn": func() -> void:
			(j.busy as Dictionary).erase(key)
			var o: Build.Piece = G.build.parts.get(id)
			if o == null or o.data.get("key", "") != key:
				return
			var got := back(o)
			for k: String in got:
				bag[k] = int(bag.get(k, 0)) + int(got[k])
			G.build.stream = true  # разбирают по порядку: пересчитывать, что держится, на каждой жерди незачем
			G.build.remove(id)
			G.build.stream = false
			G.build.settle_stream()
			touch(int(j.rid))
			G.snd.any("creak", 3, at, -8.0)}
		carry = "plank" if p.item == "plank" else "beam"
		if not st.is_empty():
			if high.is_empty() or (high.at as Vector3).distance_to(st.at) > 0.5:
				var up := climb(q, st, str(one.carry))
				steps.append_array(up if high.is_empty() else [up[-1]])
			high = st
			one.go = Vector3.INF
			one.high = true
		else:
			high = {}
		steps.append(one)
	j.out = int(j.get("out", 0)) + 1
	var box := {"held": true}
	var put := func() -> void:
		for id: String in bag:
			sq.add(id, int(bag[id]))
		bag.clear()
		if box.held:
			box.held = false
			j.out = int(j.out) - 1
	steps.append({"go": sq._by_depot(q), "r": 1.6, "do": "drop", "t": 0.6, "face": sq.depot, "carry": carry, "undo": put, "due": bag, "fn": func() -> void:
		put.call()
		G.snd.at("place_wood", sq.depot, -5.0)})
	return steps


## Где стоять на земле, снимая деталь: снаружи от лесов.
static func _beside(p: Build.Piece) -> Vector3:
	var z := p.xf.basis.z * Vector3(1, 0, 1)
	if p.data.k == "stair":
		z *= float(p.data.o)
	elif p.data.k in ["cross", "pole"]:
		z = (p.xf.basis.x if p.data.k == "cross" else p.xf.basis.z) * Vector3(1, 0, 1)
	elif p.data.k == "gang":
		z = -p.xf.basis.x * Vector3(1, 0, 1)
	elif p.data.k in ["hop", "lean"]:
		# Лестницы через борт: снаружи, напротив.
		z = (p.xf.basis.x.cross(Vector3.UP) * Vector3(1, 0, 1)).normalized()
		for id in G.build.keels:
			var k: Build.Piece = G.build.parts.get(id)
			if k and int(k.data.get("rid", 0)) == int(p.data.scaf):
				z = k.xf.basis.z * float(p.data.side)
				var o := k.xf.affine_inverse() * p.xf.origin
				var far := k.xf * Vector3(o.x, 0, (float(k.data.get("w", 1.5)) + 0.9) * float(p.data.side))
				far.y = G.world.top(far.x, far.z)
				return far
	var at := p.xf.origin + z.normalized() * (1.3 if p.data.k in ["pole", "stair", "land"] else WIDE + 0.5)
	at.y = G.world.top(at.x, at.z)
	return at


# --- мимо лесов


## Стоят ли леса вплотную к этому месту.
static func close(p: Vector3) -> bool:
	for id in G.build.structure.near(p + Vector3(0, 1.2, 0), 1.6):
		if G.build.parts.has(id) and (G.build.parts[id] as Build.Piece).data.has("scaf"):
			return true
	return false


const PAD := 0.85  # на столько в обход обходят дальше крайних стоек


## Дорога по земле мимо корпуса в лесах: между стойками, раскосами и лестницами насквозь не ходят - цеплялись за угол, бросали ношу у склада и
## брались за неё снова. Сперва наружу, потом вдоль, за штевнем или за кормой, и напротив места внутрь. Пусто - ничто не мешает.
static func skirt(from: Vector3, to: Vector3) -> PackedVector3Array:
	for id in G.build.keels:
		var k: Build.Piece = G.build.parts.get(id)
		if k == null or not k.data.has("scaf_plan") or G.flat(k.xf.origin - from).length() > k.size.x * 0.5 + 40.0:
			continue
		var ring: Array = k.data.scaf_plan.get("ring", [])
		if ring.size() < 4:
			continue
		var wide := 0.0
		for i in range(1, ring.size(), 2):
			wide = maxf(wide, float(ring[i]))
		var x := (k.xf.basis.x * Vector3(1, 0, 1)).normalized()
		var xf := Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), k.xf.origin)
		if _beside_open(xf, from, to):
			continue
		var box := Rect2(float(ring[0]) - WIDE - PAD, -wide - SWEEP - PAD, 0.0, (wide + SWEEP + PAD) * 2.0)
		box.end.x = float(ring[-2]) + WIDE + PAD
		var out := _skirt(box, Vector2(float(ring[0]), float(ring[-2])), xf, from, to)
		if not out.is_empty():
			return out
	return PackedVector3Array()


## Оба места у одного борта, и между ними ни стойки, ни лестницы: идут напрямик. Раньше к каждой соседней жерди отходили наружу и возвращались.
static func _beside_open(xf: Transform3D, from: Vector3, to: Vector3) -> bool:
	var a := xf.affine_inverse() * from
	var b := xf.affine_inverse() * to
	return a.z * b.z > 0.0 and G.flat(to - from).length() < 12.0 and _open(from, to)


## Пройдёт ли здесь человек прямо: ни стоек, ни перил лестницы, ни козел.
static func _open(from: Vector3, to: Vector3) -> bool:
	var v := ((to - from) * Vector3(1, 0, 1)).normalized()
	var side := v.cross(Vector3.UP) * 0.34
	for up: float in [0.45, 1.35]:
		for k: float in [-1.0, 0.0, 1.0]:
			if not G.ray(from + Vector3(0, up, 0) + side * k, to + Vector3(0, up, 0) + side * k, G.LAYER_BUILD).is_empty():
				return false
	return true


static func _skirt(box: Rect2, ends: Vector2, xf: Transform3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	var back := xf.affine_inverse()
	var p := [back * from, back * to]
	var a := Vector2(p[0].x, p[0].z)
	var b := Vector2(p[1].x, p[1].z)
	var core := box.grow(-PAD * 0.8)
	var rails := xf * Vector3(box.position.x, 0, 0)
	rails.y = G.world.top(rails.x, rails.z)
	var slip := Array(G.build.structure.near(rails, 1.6)).any(func(i: int) -> bool: return G.build.parts.has(i) and (G.build.parts[i] as Build.Piece).data.get("form", "") == "slipway")
	if not _through(core, a, b) or a.distance_to(b) < 2.6 and (a.y * b.y > 0.0 or a.x > ends.y and b.x > ends.y or a.x < ends.x and b.x < ends.x and not slip) and _open(from, to):
		return PackedVector3Array()
	var a1 := _gate(box, ends, xf, a, from.y)
	var b1 := _gate(box, ends, xf, b, to.y)
	var turns: Array[Vector2] = [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	var ways := [[a1, b1]]
	for i in 4:
		for d: int in [1, -1]:
			for n in range(1, 4):
				var way := [a1]
				for m in n:
					way.append(turns[posmod(i + m * d, 4)])
				ways.append(way + [b1])
	var best := []
	var cost := 1e9
	for way: Array in ways:
		var l := 0.0
		for i in way.size() - 1:
			l += (way[i] as Vector2).distance_to(way[i + 1])
			if _through(core, way[i], way[i + 1]):
				l += 1e6
			if slip and way[i].y * way[i + 1].y < 0.0 and minf(way[i].x, way[i + 1].x) < ends.x:
				l += 90.0  # за кормой лежат полозья: через них не перешагнуть, идут вокруг носа
			if i > 0:
				var w := xf * Vector3(way[i].x, 0, way[i].y)
				if G.world.water_level(w.x, w.z) - G.world.top(w.x, w.z) > 0.7:
					l += 200.0
		if l < cost:
			cost = l
			best = way
	var out := PackedVector3Array()
	if cost > 1e5:
		return out
	for i in best.size():
		var q: Vector2 = best[i]
		if i == 0 and q == a or i == best.size() - 1 and q == b or i == 0 and q.distance_to(a) < 0.5:
			continue
		# На самом повороте штабель или козлы: поворачивают чуть дальше от корпуса.
		var off := (q - box.get_center()) / box.size
		off = Vector2(signf(off.x) if absf(off.x) > 0.49 else 0.0, signf(off.y) if absf(off.y) > 0.49 else 0.0)
		var w := Vector3.INF
		for k in 6:
			var o := xf * Vector3(q.x + off.x * k * 0.7, 0, q.y + off.y * k * 0.7)
			o.y = G.world.top(o.x, o.z)
			if k == 0 or Person.fits(o + Vector3(0, 0.05, 0)):
				w = o
				if k > 0 or Person.fits(o + Vector3(0, 0.05, 0)):
					break
		out.append(w)
	return out


## Кто под лесами, выходит прямо наружу, кому под леса - заходит напротив места. Мешает стойка или раскос - чуть сбоку от них.
static func _gate(box: Rect2, ends: Vector2, xf: Transform3D, q: Vector2, y: float) -> Vector2:
	if not box.has_point(q):
		return q
	var side := Vector2(q.x, box.end.y if q.y > 0.0 else box.position.y)
	var end := Vector2(box.end.x if q.x > 0.0 else box.position.x, q.y)
	var list: Array = [side, end] if q.x < ends.y - 0.2 and q.x > ends.x + 0.2 else [end, side]
	var at := xf * Vector3(q.x, 0, q.y)
	at.y = y + 0.1
	for off: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		for g: Vector2 in list:
			var o: Vector2 = g + (Vector2(off, 0) if g == side else Vector2(0, off))
			var w := xf * Vector3(o.x, 0, o.y)
			w.y = G.world.top(w.x, w.z) + 0.1
			if Route.clear(at, w):
				return o
	return list[0]


## Проходит ли отрезок через прямоугольник.
static func _through(r: Rect2, a: Vector2, b: Vector2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	for i in 2:
		var d := b[i] - a[i]
		if absf(d) < 1e-6:
			if a[i] < r.position[i] or a[i] > r.end[i]:
				return false
			continue
		var u := (r.position[i] - a[i]) / d
		var v := (r.end[i] - a[i]) / d
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
	return t0 < t1


# --- спуск на воду


static var _bar := {"rid": 0, "t": 0, "list": []}


## Что из лесов мешает спуску: сходни и лестницы через борт и те пролёты, сквозь которые пройдёт корпус, пока сойдёт к воде, - за кормой или
## перед носом, смотря чем он спускается. Остальное стоит в стороне от хода судна, его не трогают. Пусто - можно спускать.
static func blocking(s: Yard.Ship) -> Array:
	if s == null or s.host != null or s.stations.is_empty():
		return []
	var now := Time.get_ticks_msec()
	if int(_bar.rid) != s.rid or now > int(_bar.t):
		_bar = {"rid": s.rid, "t": now + 1200, "list": _in_way(s)}
	return (_bar.list as Array).filter(func(p: Build.Piece) -> bool: return G.build.parts.get(p.id) == p)


static func _in_way(s: Yard.Ship) -> Array:
	var all := standing(s.rid, s.xf.origin, s.len())
	if all.is_empty():
		return []
	# Куда оно пойдёт: вниз по полозьям, а нет их - к низкому концу.
	var sl := Slip.close(s.xf.origin, 14.0)
	var d := signf((sl.dir as Vector3).dot(s.xf.basis.x)) if not sl.is_empty() else 0.0
	if d == 0.0:
		var ends := [s.xf * Vector3(s.len() * 0.5 + 5.0, 0, 0), s.xf * Vector3(-s.len() * 0.5 - 5.0, 0, 0)]
		d = 1.0 if G.world.top(ends[0].x, ends[0].z) < G.world.top(ends[1].x, ends[1].z) else -1.0
	# Полуширина корпуса со всем, что торчит: по месту вдоль киля и по высоте через четверть метра.
	var tall := 0.0
	for st in s.stations:
		tall = maxf(tall, Inboard.brim(st))
	var n := ceili((tall + 3.0) / 0.25)
	var cuts := []
	for st in s.stations:
		var w := PackedFloat32Array()
		w.resize(n)
		for i in n:
			w[i] = Shaped.breadth(st, minf(i * 0.25, Inboard.brim(st))) + 0.10 if i * 0.25 < Inboard.brim(st) + 0.3 else 0.0
		cuts.append([float(st.x), w])
	var back := s.xf.affine_inverse()
	for p in s.other:
		if p.data.get("form", "") in ["balcony", "turret", "mech", "figure", "boat"]:
			var o := back * p.xf.origin
			var w := PackedFloat32Array()
			w.resize(n)
			for i in range(maxi(0, int((o.y - p.size.y * 0.5) / 0.25)), mini(n, int((o.y + p.size.y * 0.5) / 0.25) + 1)):
				w[i] = absf(o.z) + maxf(p.size.x, p.size.z) * 0.5
			cuts.append([o.x, w])
	var bays := {}  # пролёт -> мешает ли
	var bad := {}
	for p in all:
		if p.data.k == "run":
			bays.get_or_add(int(p.data.g), false)
	for p in all:
		if p.data.k in ["gang", "hop", "lean"]:
			bad[p.id] = p
			continue
		var t := back * p.xf
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		for i in 8:
			var v := t * (p.size * 0.5 * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1))
			lo = lo.min(v)
			hi = hi.max(v)
		var near := 0.0 if lo.z * hi.z < 0.0 else minf(absf(lo.z), absf(hi.z))
		var hit := false
		for c: Array in cuts:
			if (t.origin.x - float(c[0])) * d < -0.5:
				continue  # эта часть корпуса мимо не пройдёт
			for i in range(maxi(0, int(lo.y / 0.25)), mini(n, int(hi.y / 0.25) + 1)):
				hit = hit or float(c[1][i]) > near
		if not hit:
			continue
		for g: int in _bays_of(p):
			bays[g] = true
	# Пролёт снимают целиком, со всеми ярусами: половина настила без стоек висела бы в воздухе.
	for p in all:
		if bad.has(p.id):
			continue
		var own := _bays_of(p).filter(func(g: int) -> bool: return bays.has(g))
		if p.data.k == "stair" and bays.get(int(p.data.f), false) or not own.is_empty() and own.all(func(g: int) -> bool: return bays[g]):
			bad[p.id] = p
	return bad.values()


## Какие пролёты держит эта деталь: стойка и поперечина - оба соседних, остальное - свой.
static func _bays_of(p: Build.Piece) -> Array:
	var g := int(p.data.g)
	if p.data.k == "pole" and not p.data.has("lane") or p.data.k == "cross":
		return [g - 1, g] if g != 100 and g != 0 else [g]
	return [g]


## Стоят ли вокруг судна леса.
static func around(p: Build.Piece) -> bool:
	var rid := int(p.data.get("keel", p.data.get("rid", 0)))
	return rid > 0 and not standing(rid, p.xf.origin, maxf(30.0, p.size.x * 2.0)).is_empty()


## Спускают судно, а леса ещё стоят: первый раз остановить и сказать, второй раз подряд - так и быть.
static func holds(p: Build.Piece) -> bool:
	var s := Yard.ship_of(p)
	if s == null or blocking(s).is_empty():
		return false  # леса стоят в стороне от хода судна: пусть стоят
	var rid := int(p.data.get("keel", p.data.get("rid", 0)))
	if int(_asked.rid) == rid and Time.get_ticks_msec() < int(_asked.t):
		return false
	_asked = {"rid": rid, "t": Time.get_ticks_msec() + 9000}
	G.say(Lang.t("Спуску мешают леса: прикажи отряду «Разобрать леса» или нажми ещё раз, чтобы спустить так"), "bad")
	return true
