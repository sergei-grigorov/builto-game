class_name Detour
## Что ещё нельзя пройти насквозь, кроме домов: заложенное судно, шалаши и палатки, козлы, изгороди и постройки игрока, лодки и
## плоты на берегу, штабеля у воды, огонь, ямы (Pits). Людям это даёт следы для Route - обходят заранее и с ближней стороны.
##
## След: [обратное место, полуширина, полуглубина, место, дверь (нет), род, высота земли]. Род: ship, hut или пусто.
## Следы построек считаются по участкам 16 м и живут, пока участок не тронут: на ходу здесь только выборка.

const FAR := 40.0  # дальше об этом не думают
const LOW := 0.42  # ниже перешагивают
const TALL := 1.6  # выше проходят под
const MOST := 36  # следов в один расчёт
const FEW := 60  # деталей столько и меньше - следы считаем сразу
const MANY := 70  # деталей больше - следы берём по клеткам
const CELL := 0.5
const SHIP: Array[String] = ["keel", "rib", "deck", "skin", "bulk", "inner", "trim", "thwart", "transom", "gun", "stem"]

static var _of := {}  # участок -> [какой он был, следы]
static var _hull := {}  # киль -> [когда считали, сколько деталей рядом, след]


## Следы вокруг человека, которые могут мешать на пути к to, ближние первыми.
static func near(at: Vector3, to: Vector3) -> Array:
	var out := []
	var mid := Vector2(at.x, at.z)
	var end := G.flat(to)
	if mid.distance_to(end) > FAR:
		end = mid + (end - mid).normalized() * FAR
	var c := Build.region_of(at)
	var budget := 2  # больше двух участков за раз не пересчитываем
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			for dy in range(-1, 2):
				var k := c + Vector3i(dx, dy, dz)
				var r: Variant = G.build._regions.get(k)
				if r == null or (r.free as Array).is_empty():
					continue
				var m: Array = _of.get(k, [])
				if m.is_empty() or m[0] != r.rev:
					if Time.get_ticks_msec() > int(r.get("tread", 0)):
						if (r.free as Array).size() > FEW:
							_want[Vector4i(k.x, k.y, k.z, 1)] = {}  # большая постройка: по частям, а пока служат прежние следы
						elif budget > 0:
							budget -= 1
							r.tread = Time.get_ticks_msec() + 1200  # стройка рядом идёт без остановки: чаще не нужно
							m = [r.rev, _region(r.free)]
							_of[k] = m
				if not m.is_empty():
					_sift(out, m[1], mid, end, at.y)
	_sift(out, _ships(at), mid, end, at.y)
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and not v.lost and not v.has_meta("lent") and G.flat(v.global_position).distance_to(mid) < FAR + v._len * 0.5 and v.linear_velocity.length_squared() < 0.09:
			var y := G.world.top(v.global_position.x, v.global_position.z)
			if G.world.water_level(v.global_position.x, v.global_position.z) - y < 1.0 and v.global_position.y - y < 3.5:
				var f := (v.global_basis.z * Vector3(1, 0, 1)).normalized()
				_sift(out, [_slab(Transform3D(Basis(Vector3.UP.cross(f), Vector3.UP, f), Vector3(v.global_position.x, y, v.global_position.z)), v._wide * 0.5, v._len * 0.5, "")], mid, end, at.y)
	for b: Vector3 in _boats(at):
		# Чуть уже борта: кто только что вышел, стоит в полушаге от него, и дорога не должна гнать его прочь.
		_sift(out, [_slab(Transform3D(Basis(Vector3.UP, _boat_yaw[b]), b), 0.7, 2.0, "")], mid, end, at.y)
	var pier := _pier(at)
	if not pier.is_empty() and Route.gap(pier, to) > 0.0:
		_sift(out, [pier], mid, end, at.y)
	for n: Node in G.tree.get_nodes_in_group("hurdle"):
		_sift(out, [n.call("hurdle")], mid, end, at.y)
	for f in G.fires.list:
		if f.host == null and not f.boxed() and G.flat(f.global_position).distance_squared_to(mid) < FAR * FAR:
			_sift(out, [_slab(Transform3D(Basis.IDENTITY, f.global_position), 0.42, 0.42, "")], mid, end, at.y)
	_sift(out, heaps(), mid, end, at.y)
	_sift(out, Pits.near(at, to), mid, end, at.y)
	if out.size() > MOST:
		out.sort_custom(func(a: Array, b: Array) -> bool: return Route.gap(a, at) < Route.gap(b, at))
		out.resize(MOST)
	return out


static var short := false  # не все участки у дороги посчитаны
static var _own := {}  # участок -> [какой он был, следы, когда можно пересчитать, собраны ли следы]
static var _want := {}  # участки, которых ждут (последнее число: 0 - деревенское, 1 - построенное игроком) -> чья деревня
static var _hot := {}  # из них те, что у самых ног: их вперёд
static var _jobs := {}  # участки, которые начали считать: по нескольку деталей за кадр


## Стены, изгороди и прочее деревенское у дороги, кроме домов и стройки (их следы - в known): загон, ограда, острог, прилавок.
## Проходы и ворота остаются: каждая стенка - свой след. Здесь только выборка: новые и изменённые участки считает tick, ближние
## вперёд. Пока хоть один ждёт - ставит short, и дорогу скоро прикинут снова.
static func folk(v: Dictionary, known: Array, at: Vector3, to: Vector3) -> Array:
	var out := []
	var mid := G.flat(at)
	var end := G.flat(to)
	if mid.distance_to(end) > FAR * 0.6:
		end = mid + (end - mid).normalized() * FAR * 0.6
	var now := Time.get_ticks_msec()
	var level := Build.region_of(at).y
	var keys := {}
	short = false
	for i in ceili(mid.distance_to(end) / 8.0) + 1:
		var p := mid.move_toward(end, i * 8.0)
		var c := Build.region_of(Vector3(p.x, at.y, p.y))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					var k := c + Vector3i(dx, dy, dz)
					var r: Variant = G.build._regions.get(k)
					if keys.has(k) or r == null or (r.ids as Array).size() == (r.free as Array).size():
						continue
					keys[k] = true
					var m: Array = _own.get(k, [])
					if m.is_empty() or m[0] != r.walls and now > int(m[2]):
						_want[Vector4i(k.x, k.y, k.z, 0)] = v
						# До участка ближе шести метров: в эти стены упрётся прямо сейчас.
						var lo := Vector2(k.x, k.z) * Build.REGION
						if k.y == level and mid.distance_to(mid.clamp(lo, lo + Vector2.ONE * Build.REGION)) < 6.0:
							_hot[Vector4i(k.x, k.y, k.z, 0)] = true
					short = short or _want.has(Vector4i(k.x, k.y, k.z, 0)) or not m.is_empty() and not m[3]
					if not m.is_empty():
						_sift(out, m[1], mid, end, at.y)
	# Стройка целиком - один след. Но кто внутри неё или идёт внутрь, тому нужны сами стенки.
	known = known.filter(func(h: Array) -> bool: return Route.gap(h, at) >= -0.02 and Route.gap(h, to) >= -0.02)
	# Лишняя - только стенка, что вся внутри чужого следа. Торчит наружу хоть один торец - в него упрутся.
	return out.filter(func(r: Array) -> bool:
		var f: Transform3D = r[3]
		var e := Vector3(r[1], 0, 0) if float(r[1]) > float(r[2]) else Vector3(0, 0, r[2])
		return not known.any(func(h: Array) -> bool: return Route.gap(h, f.origin) < 0.25 and Route.gap(h, f * e) < 0.25 and Route.gap(h, f * -e) < 0.25))


const SLICE := 450  # мкс на кадр


## Раз в кадр: следы участков, которых ждут люди, те, что у ног, вперёд. В квартале высоких домов на участке тысячи деталей,
## поэтому отбираем их понемногу, а в стенки собирает рабочий поток.
static func tick() -> void:
	Pits.tick()
	Route.tick(SLICE)
	var t0 := Time.get_ticks_usec()
	while not _want.is_empty() and Time.get_ticks_usec() - t0 < SLICE:
		var key: Vector4i = (_hot if not _hot.is_empty() else _want).keys()[0]
		var k := Vector3i(key.x, key.y, key.z)
		if not _want.has(key) or not G.build._regions.has(k):
			(_of if key.w else _own).erase(k)
			_drop(key)
		elif _part(key, k, t0):
			_drop(key)


static func _drop(key: Vector4i) -> void:
	_want.erase(key)
	_hot.erase(key)
	_jobs.erase(key)


## Кусок одного участка. Правда - детали кончились, следы собирает поток.
static func _part(key: Vector4i, k: Vector3i, t0: int) -> bool:
	var r: Dictionary = G.build._regions[k]
	var own := key.w == 1
	if not _jobs.has(key):
		_jobs[key] = {"rev": r.rev if own else r.walls, "ids": (r.free if own else r.ids as Array).duplicate(), "i": 0, "foot": [], "homes": _homes(_want[key], k), "roof": _roof(k)}
	var j: Dictionary = _jobs[key]
	var ids: Array = j.ids
	var foot: Array = j.foot
	var homes: Array[Vector3] = j.homes
	var roof: float = j.roof
	var i: int = j.i
	while i < ids.size() and (i % 16 != 0 or Time.get_ticks_usec() - t0 < SLICE):
		var p: Build.Piece = G.build.parts.get(ids[i])
		i += 1
		if p == null or p.xf.origin.y > roof or not own and (p.folk <= 0 or p.v != null or p.item == "door" or p.data.has("gate")):
			continue
		var in_ := false
		for o in homes:
			if G.flat(o - p.xf.origin).length_squared() < 25.0:
				in_ = true
				break
		if not in_:
			var e := _foot(p)
			if not e.is_empty():
				foot.append(e)
	j.i = i
	if i < ids.size():
		return false
	# Пока поток собирает, служат прежние следы.
	var book := _of if own else _own
	if book.size() > 400:
		book.clear()
	var now := Time.get_ticks_msec()
	var rev: int = j.rev
	if own:
		r.tread = now + 1200
	book[k] = [rev, book[k][1] if book.has(k) else [], now + (2500 if _hot.has(key) else 5000), false]
	if foot.is_empty():
		_ready_(key, rev, [])
	else:
		Mill.add(func() -> void: Detour._ready_.call_deferred(key, rev, Detour._joined(foot)), Mill.QUICK, Vector3.INF, false)
	return true


static func _ready_(key: Vector4i, rev: int, all: Array) -> void:
	var m: Array = (_of if key.w else _own).get(Vector3i(key.x, key.y, key.z), [])
	if m.size() > 3 and m[0] == rev:
		m[1] = all
		m[3] = true


## Выше этого на участке детали уже никому не мешают: верхние этажи пропускаем сразу. Запас - на высокую стену и на склон.
static func _roof(k: Vector3i) -> float:
	var y := -1e9
	for x: float in [0.0, 0.5, 1.0]:
		for z: float in [0.0, 0.5, 1.0]:
			y = maxf(y, G.world.top((k.x + x) * Build.REGION, (k.z + z) * Build.REGION))
	return y + TALL + 5.0


## Дома деревни, чьи детали могут попасть на этот участок: у них свои следы, см. Route.yards.
static func _homes(v: Dictionary, k: Vector3i) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var c := Vector2(k.x + 0.5, k.z + 0.5) * Build.REGION
	var done: Array = v.get("done", [])
	var plots: Array = v.get("plots", [])
	for i in mini(done.size(), plots.size()):
		if not done[i] in Route.OPEN:
			var o := G.vec(plots[i])
			if G.flat(o).distance_to(c) < Build.REGION * 0.71 + 5.0:
				out.append(o)
	return out


static var _heap := []
static var _heap_t := 0


## Высокое на земле, что не часть постройки: кучи брёвен, ящики. Что ниже Person.STEP, перешагивают. Положили или убрали - видно
## через секунду.
static func heaps() -> Array:
	var now := Time.get_ticks_msec()
	if now < _heap_t:
		return _heap
	_heap_t = now + 1000
	var all := []
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or b.linear_velocity.length_squared() > 0.1 or all.size() > 80:
			continue
		var xf := b.global_transform
		if xf.origin.distance_squared_to(G.player.global_position) > 3600.0:
			continue
		var s := b._size * 0.5
		var tall := absf(xf.basis.x.y) * s.x + absf(xf.basis.y.y) * s.y + absf(xf.basis.z.y) * s.z
		var g := G.world.top(xf.origin.x, xf.origin.z)
		if xf.origin.y + tall - g < Person.STEP or xf.origin.y - tall - g > 1.4 or flush(xf, s) < INF:
			continue
		var x := ((xf.basis.x if absf(xf.basis.x.y) < 0.7 else xf.basis.z) * Vector3(1, 0, 1)).normalized()
		var z := x.cross(Vector3.UP)
		var hx := absf(xf.basis.x.dot(x)) * s.x + absf(xf.basis.y.dot(x)) * s.y + absf(xf.basis.z.dot(x)) * s.z
		var hz := absf(xf.basis.x.dot(z)) * s.x + absf(xf.basis.y.dot(z)) * s.y + absf(xf.basis.z.dot(z)) * s.z
		all.append(_slab(Transform3D(Basis(x, Vector3.UP, z), Vector3(xf.origin.x, g, xf.origin.z)), hx, hz, ""))
	# Складывает их рабочий поток, до ответа служат прежние.
	Mill.add(func() -> void:
		var got := _lump(all)
		(func() -> void: _heap = got).call_deferred(), Mill.QUICK, Vector3.INF, false)
	return _heap


## Лежит вдоль склона: сам конец бревна выше середины, а над землёй под ним - нет. Такое перешагивают.
## Отдаёт, на сколько верх выше оси; INF - торчит, и его обходят.
static func flush(xf: Transform3D, s: Vector3) -> float:
	if absf(xf.basis.x.y) > 0.7:
		return INF
	var thick := absf(xf.basis.y.y) * s.y + absf(xf.basis.z.y) * s.z
	for e: float in [-1.0, 0.0, 1.0]:
		var p := xf.origin + xf.basis.x * s.x * e
		# Конец может и повиснуть над ямкой: через бревно идут посередине, а не по торцу.
		if p.y + thick - G.world.top(p.x, p.z) >= Person.STEP + (0.0 if e == 0.0 else 0.25):
			return INF
	return thick


static func _slab(xf: Transform3D, hx: float, hz: float, kind: String) -> Array:
	return [xf.affine_inverse(), hx, hz, xf, Vector3.INF, kind, xf.origin.y]


## След коробки столкновений. Пусто - её сейчас нет.
static func box(n: Node3D, cs: CollisionShape3D) -> Array:
	if cs.disabled or not n.is_inside_tree():
		return []
	var s := (cs.shape as BoxShape3D).size
	var xf := n.global_transform * cs.transform
	var x := (xf.basis.x * Vector3(1, 0, 1)).normalized()
	return _slab(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), xf.origin - Vector3(0, s.y * 0.5, 0)), s.x * 0.5, s.z * 0.5, "")


## Отобрать те, что рядом с дорогой и на той же высоте.
static func _sift(out: Array, all: Array, a: Vector2, b: Vector2, y: float) -> void:
	for r: Array in all:
		if r.is_empty() or r.size() > 7 and y > float(r[7]) - 0.5:
			continue  # это сваи под настилом, а он идёт по настилу
		var c := G.flat((r[3] as Transform3D).origin)
		var far := 7.0 + maxf(r[1], r[2])
		if c.distance_squared_to(Geometry2D.get_closest_point_to_segment(c, a, b)) < far * far and absf(float(r[6]) - y) < (3.0 if r[5] == "ship" else 1.7):
			out.append(r)


# --- постройки


## Деревенские мостки для того, кто бредёт рядом по воде: под настилом не пройти, обходят со стороны берега. Кто идёт поверху, тому они дорога.
static func _pier(at: Vector3) -> Array:
	var v := G.folk.at(at, 90.0)
	if v.is_empty() or v.get("shore") == null or v.has("port") or not "pier" in v.get("done", []):
		return []
	var f := G.folk._shore_xf(v)
	if at.y > f.origin.y + 0.25:
		return []
	# Со стороны моря след длиннее настила: вокруг конца пришлось бы плыть.
	var out := _slab(f * Transform3D(Basis.IDENTITY, Vector3(0, 0, -(Folk.PIER + 6.0) * 0.5)), 0.85, (Folk.PIER + 6.0) * 0.5, "")
	out[6] = at.y
	return out


static var _boat_yaw := {}


## Лодки у берега, мимо которых бредут по мелководью: их обходят, а не толкутся у борта. С мостков и с причала они не мешают.
static func _boats(at: Vector3) -> Array:
	_boat_yaw.clear()
	var D := G.folk.dockside
	if D == null:
		return []
	for t: Variant in D.tenders:
		if is_instance_valid(t):
			_boat_yaw[(t as Node3D).global_position] = (t as Node3D).global_rotation.y
	for c: Dockside.Craft in D.craft.values():
		for o: Variant in c.boats:
			if is_instance_valid(o):
				_boat_yaw[(o as Node3D).global_position] = (o as Node3D).global_rotation.y
		for i in c._idle.size():
			if not c._hid.has(i):
				_boat_yaw[c._idle[i][0]] = float(c._idle[i][1])
	return _boat_yaw.keys().filter(func(p: Vector3) -> bool: return G.flat(p).distance_to(G.flat(at)) < FAR and at.y < p.y + 0.6)


## Следы одного участка.
static func _region(ids: Array) -> Array:
	var foot := []
	for id: int in ids:
		var p: Build.Piece = G.build.parts.get(id)
		var e := _foot(p) if p != null else []
		if not e.is_empty():
			foot.append(e)
	return _joined(foot)


static func _joined(foot: Array) -> Array:
	var piles := foot.filter(func(r: Array) -> bool: return r.size() > 7)
	if piles.is_empty():
		return _lump(foot) if foot.size() <= MANY else _raster(foot)
	# Сваи моста сливают отдельно от прочего: тому, кто на мосту, они не преграда.
	var rest := foot.filter(func(r: Array) -> bool: return r.size() <= 7)
	var out := _lump(rest) if rest.size() <= MANY else _raster(rest)
	for r: Array in _lump(piles.duplicate()):
		var top := INF
		for q: Array in piles:
			if Route.gap(r, (q[3] as Transform3D).origin) < 0.05:
				top = minf(top, float(q[7]))
		out.append(r.slice(0, 7) + [top])
	return out


## Верх настила, что лежит на этой свае. -INF - не свая.
static func _deck_on(p: Build.Piece, top: float) -> float:
	var o := p.xf.origin
	if not Ford.by_water(o.x, o.z):
		return -INF
	for id in G.build.structure.near(Vector3(o.x, top, o.z), 0.7):
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or q == p or absf(q.xf.basis.y.y) < 0.9 or q.size.y > 0.3 or q.size.x * q.size.z < 0.4 or q.fix != "":
			continue
		var l := q.xf.affine_inverse() * Vector3(o.x, q.xf.origin.y, o.z)
		var up := q.xf.origin.y + q.size.y * 0.5
		if absf(l.x) < q.size.x * 0.5 + 0.15 and absf(l.z) < q.size.z * 0.5 + 0.15 and up > top - 0.05 and up < top + 0.45:
			return up
	return -INF


## След одной детали. Пусто - через неё перешагивают, проходят под ней или по ней ходят.
static func _foot(p: Build.Piece, soil := INF) -> Array:
	if Shaped.of(p.data) or p.item in ["rug", "rope", "hammock"]:
		return []
	var b := p.xf.basis
	var o := p.xf.origin
	var g := minf(G.world.top(o.x, o.z), soil)
	var hy := (absf(b.x.y) * p.size.x + absf(b.y.y) * p.size.y + absf(b.z.y) * p.size.z) * 0.5
	if o.y + hy - g < LOW or o.y - hy - g > TALL:
		return []
	if absf(b.y.y) > 0.9 and p.size.y < 0.3 and p.size.x * p.size.z > 0.4 and p.fix == "":
		return []  # настил: по нему ходят
	var x := (b.x if absf(b.x.y) < 0.8 else b.z) * Vector3(1, 0, 1)
	x = x.normalized()
	var z := x.cross(Vector3.UP)
	var hx := (absf(b.x.dot(x)) * p.size.x + absf(b.y.dot(x)) * p.size.y + absf(b.z.dot(x)) * p.size.z) * 0.5
	var hz := (absf(b.x.dot(z)) * p.size.x + absf(b.y.dot(z)) * p.size.y + absf(b.z.dot(z)) * p.size.z) * 0.5
	var tent: bool = p.data.has("tent") or p.data.has("halt") or p.data.has("trek") or p.item in ["bough", "bough_fir"]
	var foot := _slab(Transform3D(Basis(x, Vector3.UP, z), Vector3(o.x, g, o.z)), hx, hz, "hut" if tent else "")
	var deck := _deck_on(p, o.y + hy) if not tent else -INF
	return foot + [deck] if deck > -INF else foot


## Соседние детали - одно целое, если вместе они занимают немногим больше, чем порознь: шалаш - один след, а угол изгороди - два.
static func _lump(all: Array) -> Array:
	var out := []
	var own: Array[float] = []
	all.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) * float(a[2]) > float(b[1]) * float(b[2]))
	for r: Array in all:
		var into := -1
		var best := []
		var area := maxf(float(r[1]) * float(r[2]) * 4.0, 0.12)
		for i in out.size():
			var o: Array = out[i]
			if o[5] != r[5] or Route.gap(o, (r[3] as Transform3D).origin) > 0.9 + maxf(r[1], r[2]):
				continue
			var l := (o[0] as Transform3D) * (r[3] as Transform3D)
			var h := Vector2(absf(l.basis.x.x) * float(r[1]) + absf(l.basis.z.x) * float(r[2]), absf(l.basis.x.z) * float(r[1]) + absf(l.basis.z.z) * float(r[2]))
			var a := Vector2(minf(-float(o[1]), l.origin.x - h.x), minf(-float(o[2]), l.origin.z - h.y))
			var z := Vector2(maxf(float(o[1]), l.origin.x + h.x), maxf(float(o[2]), l.origin.z + h.y))
			var s := (z.x - a.x) * (z.y - a.y)
			if s > (own[i] + area) * 1.5 + (3.0 if r[5] == "hut" else 1.2):
				continue
			var c: Transform3D = (o[3] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3((a.x + z.x) * 0.5, 0, (a.y + z.y) * 0.5))
			best = _slab(c, (z.x - a.x) * 0.5, (z.y - a.y) * 0.5, r[5])
			into = i
			break
		if into < 0:
			out.append(r)
			own.append(area)
		else:
			out[into] = best
			own[into] += area
	return out


## Деталей много: отмечаем занятые клетки и собираем их в прямоугольники.
static func _raster(all: Array) -> Array:
	var on := {}
	for r: Array in all:
		var xf: Transform3D = r[3]
		var nx := maxi(1, ceili(float(r[1]) * 2.0 / CELL))
		var nz := maxi(1, ceili(float(r[2]) * 2.0 / CELL))
		for i in nx:
			for j in nz:
				var p := xf * Vector3(((i + 0.5) / nx * 2.0 - 1.0) * float(r[1]), 0, ((j + 0.5) / nz * 2.0 - 1.0) * float(r[2]))
				on[Vector2i(floori(p.x / CELL), floori(p.z / CELL))] = [p.y, r[5]]
	var out := []
	var keys := on.keys()
	keys.sort()
	for k: Vector2i in keys:
		if not on.has(k):
			continue
		var e: Array = on[k]
		var w := 1
		while on.has(k + Vector2i(0, w)):
			w += 1
		var d := 1
		while true:
			var full := true
			for j in w:
				full = full and on.has(k + Vector2i(d, j))
			if not full:
				break
			d += 1
		for i in d:
			for j in w:
				on.erase(k + Vector2i(i, j))
		out.append(_slab(Transform3D(Basis.IDENTITY, Vector3((k.x + d * 0.5) * CELL, e[0], (k.y + w * 0.5) * CELL)), d * CELL * 0.5, w * CELL * 0.5, e[1]))
	return out


# --- суда на стапеле


## Следы всех заложенных корпусов поблизости: киль по длине, шпангоуты с обшивкой и подпорки по ширине.
static func _ships(at: Vector3) -> Array:
	var out := []
	for id in G.build.keels:
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.xf.origin.distance_to(at) < FAR + p.size.x * 0.5:
			out.append(ship(p))
	return out


static func ship(keel: Build.Piece) -> Array:
	var now := Time.get_ticks_msec()
	var m: Array = _hull.get(keel.id, [])
	if not m.is_empty() and int(m[0]) > now:
		return m[1]
	if _hull.size() > 60:
		_hull.clear()
	var f := (keel.xf.basis.x * Vector3(1, 0, 1)).normalized()
	var g := G.world.top(keel.xf.origin.x, keel.xf.origin.z)
	var xf := Transform3D(Basis(f, Vector3.UP, f.cross(Vector3.UP)), Vector3(keel.xf.origin.x, g, keel.xf.origin.z))
	var back := xf.affine_inverse()
	var half := keel.size.x * 0.5
	# Лежни под килем торчат в обе стороны: они без столкновений, но сквозь них тоже не ходят.
	var foot := maxf(0.5, float(keel.data.get("w", 0.6)) * 0.8) if float(keel.data.get("legs", 0.0)) > 0.02 else 0.3
	var ends := _ends(keel, xf.origin.y)
	var lo := Vector2(ends.x - 0.12, -foot)
	var hi := Vector2(ends.y + 0.12, foot)
	for id in G.build.structure.near(keel.xf.origin, half + 3.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.data.get("form", "") in ["slipway", "keel"] or Rig.soft(p):
			continue
		var o := back * p.xf.origin
		if absf(o.x) > half + 0.6 or absf(o.z) > maxf(4.5, half * 0.4):
			continue
		var b := (back * p.xf).basis
		var hy := (absf(b.x.y) * p.size.x + absf(b.y.y) * p.size.y + absf(b.z.y) * p.size.z) * 0.5
		if p.xf.origin.y - hy - g > 1.9 or p.xf.origin.y + hy - g < 0.25:
			continue
		var hz := (absf(b.x.z) * p.size.x + absf(b.y.z) * p.size.y + absf(b.z.z) * p.size.z) * 0.5
		if p.data.has("form"):
			hz = maxf(hz, float(p.data.get("w", 0.0))) if p.data.form == "rib" else minf(hz, 0.6)
		elif hz > 2.6 or absf(o.z) - hz > 1.8:
			continue  # не подпорка, а своя вещь по соседству
		lo.y = minf(lo.y, o.z - hz)
		hi.y = maxf(hi.y, o.z + hz)
	var mid := xf * Transform3D(Basis.IDENTITY, Vector3((lo.x + hi.x) * 0.5, 0, (lo.y + hi.y) * 0.5))
	var out := _slab(mid, (hi.x - lo.x) * 0.5, (hi.y - lo.y) * 0.5, "ship")
	_hull[keel.id] = [now + 3000, out]
	return out


static var _tips := {}


## Докуда киль со штевнями тянется вдоль судна на высоте человека: нос загибается вперёд и нависает.
static func _ends(keel: Build.Piece, ground: float) -> Vector2:
	if _tips.has(keel.id):
		return _tips[keel.id]
	if _tips.size() > 60:
		_tips.clear()
	var out := Vector2(-keel.size.x * 0.5, keel.size.x * 0.5)
	for s in G.build.solids(keel):
		if s is ConvexPolygonShape3D:
			for p in (s as ConvexPolygonShape3D).points:
				if keel.xf.origin.y + p.y - ground < 1.95:
					out = Vector2(minf(out.x, p.x), maxf(out.y, p.x))
	_tips[keel.id] = out
	return out


## Судно, в чьём следе (или ближе m к нему) эта точка. Пусто - ничьё.
static func ship_at(p: Vector3, m := 0.0) -> Array:
	for r: Array in _ships(p):
		if Route.gap(r, p) < m and absf(float(r[6]) - p.y) < 3.0:
			return r
	return []


## Где встать у судна, если место работы внутри его следа: снаружи, поближе к делу, посуху и по возможности со своей стороны.
static func stand(r: Array, p: Vector3, from: Vector3, m := 0.6) -> Vector3:
	var q: Vector3 = (r[0] as Transform3D) * p
	var hx := float(r[1]) + m
	var hz := float(r[2]) + m
	var best := p
	var bs := 1e9
	for e: Vector3 in [Vector3(q.x, 0, hz), Vector3(q.x, 0, -hz), Vector3(hx, 0, q.z), Vector3(-hx, 0, q.z)]:
		e.x = clampf(e.x, -hx, hx)
		e.z = clampf(e.z, -hz, hz)
		var o: Vector3 = (r[3] as Transform3D) * e
		o.y = G.world.top(o.x, o.z)
		var s := G.flat(Vector3(e.x - q.x, 0, e.z - q.z)).length() + 0.12 * G.flat(o - from).length()
		if G.world.water_level(o.x, o.z) - o.y > 0.7:
			s += 100.0
		if s < bs:
			bs = s
			best = o
	return best


## Выйти изнутри: в проём или через низкое, а нет такого - прямо через борт, лишь бы не остаться там.
static func leave(r: Array, p: Vector3) -> PackedVector3Array:
	var way := Route.leave(r, p)
	if way.is_empty():
		var o := stand(r, p, p, 0.5)
		way = PackedVector3Array([o + Vector3(0, 0.03, 0)])
	return way


# --- шалаш


## Вход в шалаш: открытый торец под коньком, ближний к p. Точка снаружи, у самого входа.
static func mouth(r: Array, p: Vector3) -> Vector3:
	var long := float(r[1]) >= float(r[2])
	var best := p
	var bs := 1e9
	for e: float in [-1.0, 1.0]:
		var o: Vector3 = (r[3] as Transform3D) * (Vector3(e * (float(r[1]) + 0.55), 0, 0) if long else Vector3(0, 0, e * (float(r[2]) + 0.55)))
		var d := G.flat(o - p).length()
		if d < bs:
			bs = d
			best = o
	best.y = G.world.top(best.x, best.z) + 0.03
	return best


## Под низкой ли крышей эта точка: в шалаше не выпрямиться.
## Под скатом ли шалаша эта точка. Для тех, кто спрашивает на каждом шагу: шалаши вокруг помнят полсекунды.
static func hut_over(p: Vector3, m: float) -> bool:
	var c := Build.region_of(p)
	var now := Time.get_ticks_msec()
	var q: Array = _huts.get(c, [])
	if q.is_empty() or now > int(q[0]):
		if _huts.size() > 200:
			_huts.clear()
		q = [now + 500, []]
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					var k := c + Vector3i(dx, dy, dz)
					if _of.has(k) and G.build._regions.has(k) and not (G.build._regions[k].free as Array).is_empty():
						for r: Array in _of[k][1]:
							if r[5] == "hut":
								(q[1] as Array).append(r)
		_huts[c] = q
	for r: Array in q[1]:
		if Route.gap(r, p) < m and absf(float(r[6]) - p.y) < 1.2:
			return true
	return false


static var _huts := {}  # участок -> [до какого времени верить, шалаши вокруг]


static func hut_at(p: Vector3, m := -0.05) -> Array:
	var c := Build.region_of(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for dy in range(-1, 2):
				var k := c + Vector3i(dx, dy, dz)
				if not _of.has(k) or not G.build._regions.has(k) or (G.build._regions[k].free as Array).is_empty():
					continue
				for r: Array in _of[k][1]:
					if r[5] == "hut" and Route.gap(r, p) < m and absf(float(r[6]) - p.y) < 1.2:
						return r
	return []
