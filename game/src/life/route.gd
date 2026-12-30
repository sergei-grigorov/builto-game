class_name Route
## Как житель обходит дома, стройку и штабеля: до цели напрямик, а если на пути чей-то след - мимо его угла.
## Мелочь на дороге (жерди, пни, люди) обходят лучами сами жители, см. Person.

const WIDE := 0.48  # сколько места житель оставляет до стены
const HEAD := 1.8  # что ниже этого, в то упираются головой: край кровли над землёй - тоже стена
const LOOK := 34.0  # дальше этого домами не интересуется
const FRESH := 6.0  # секунд след дома считается прежним
const OPEN: Array[String] = ["pen", "field", "pier", "wharf", "port", "wall", "ring", "cellar", "belfry", "block"]  # это не дома: насквозь или по своим правилам

## Деревня -> {i: [до каких пор верно, след или null]}. След: [обратное место, полуширина, полуглубина, место].
static var _memo := {}


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


## Всё, что нельзя пройти насквозь, рядом с этим местом. Первым идёт след стройки, если она есть.
static func yards(v: Dictionary, at: Vector3) -> Array:
	var out := []
	var site := plot(v)
	if not site.is_empty():
		out.append(site)
	var done: Array = v.get("done", [])
	var plots: Array = v.get("plots", [])
	var memo: Dictionary = _memo.get_or_add(v.id, {})
	var t := _now()
	var fresh := 1  # новый дом за один вызов - один
	for i in mini(done.size(), plots.size()):
		if done[i] in OPEN or Folk.FLEET.has(done[i]):
			continue
		var o := G.vec(plots[i])
		if G.flat(o - at).length() > LOOK or not site.is_empty() and G.flat(o - (site[3] as Transform3D).origin).length() < 1.5:
			continue
		var m: Array = memo.get(i, [])
		if not m.is_empty() and m[0] < t:
			m[0] = t + 2.0  # прежний след служит, пока новый собирают, см. tick
			_gather("%s:%d" % [v.id, i], {"ids": G.build.structure.near(o + Vector3(0, 0.9, 0), 5.2), "at": o, "yaw": atan2(o.x - v.p.x, o.z - v.p.z), "memo": memo, "no": i})
		elif m.is_empty() and fresh > 0:
			fresh -= 1
			m = [t + FRESH + randf(), _stands(o, atan2(o.x - v.p.x, o.z - v.p.z))]
			memo[i] = m
		if not m.is_empty() and m[1] != null:
			out.append(m[1])
	for l: Array in v.get("lots", []):
		if absf(float(l[0]) - at.x) < LOOK * 0.6 and absf(float(l[2]) - at.z) < LOOK * 0.6 and int(l[6]) == 1 and not (l[4] as String).begins_with("pgate"):
			var s := Quarter.size_of(l[4]) * 0.5
			var xf := Transform3D(Basis(Vector3.UP, l[3]), Vector3(l[0], l[1], l[2]))
			out.append([xf.affine_inverse(), s.x + 0.2, s.y + 0.2, xf])
	for a: Array in v.get("acres", []):
		if int(a[5]) == 0 and absf(float(a[0]) - at.x) < LOOK * 0.6 and absf(float(a[1]) - at.z) < LOOK * 0.6:
			var f := Transform3D(Basis(Vector3.UP, a[2]), Vector3(a[0], at.y, a[1]))
			out.append([f.affine_inverse(), float(a[3]) * 0.5 + 0.1, float(a[4]) * 0.5 + 0.1, f])
	return out


## Пройдёт ли человек по прямой: ни стены, ни жерди, ни штабеля.
static func clear(a: Vector3, b: Vector3) -> bool:
	var d := (b - a) * Vector3(1, 0, 1)
	if d.length() < 0.05:
		return true
	var side := d.normalized().cross(Vector3.UP) * 0.24
	for e: Vector3 in [side, -side]:
		for y: float in [0.6, 1.2]:
			if not G.ray(a + e + Vector3(0, y, 0), Vector3(b.x, a.y, b.z) + e + Vector3(0, y, 0), G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE).is_empty():
				return false
	return true


## Видят ли друг друга стоя: поверх низкой изгороди видно, сквозь стену нет.
static func sees(a: Vector3, b: Vector3) -> bool:
	return absf(a.y - b.y) < 1.6 and G.ray(a + Vector3(0, 1.5, 0), b + Vector3(0, 1.4, 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty()


## Где встать, чтобы встретить того, кто в p, лицом к лицу: в двух шагах перед ним, со стороны home. Занято - чуть сбоку или ближе.
## INF - рядом с ним стать негде.
static func meet(p: Vector3, v: Dictionary, from: Vector3) -> Vector3:
	var home: Vector3 = v.p
	for r: Array in yards(v, p) + Detour.near(p, p):
		if gap(r, p) < -0.02 and gap(r, from) >= -0.02 and not clear(from, p):
			var e := entry(r, p, from)
			if not e.is_empty() and not e[1]:
				return e[0]  # он за глухой стенкой: говорить будут поверх неё
	var d := ((home - p) * Vector3(1, 0, 1)).normalized()
	if d == Vector3.ZERO:
		d = ((from - p) * Vector3(1, 0, 1)).normalized()
	for far: float in [1.9, 1.4, 2.4]:
		for a: float in [0.0, 0.45, -0.45, 0.9, -0.9, 1.5, -1.5, 2.2, -2.2, PI]:
			var o := p + d.rotated(Vector3.UP, a) * far
			o.y = G.world.top(o.x, o.z)
			if G.world.water_level(o.x, o.z) < o.y + 0.5 and sees(o, p) and Person.fits(o):
				return o
	return Vector3.INF


## Цель внутри чужого следа (стройка, остов, изгородь): откуда к ней зайти. Отдаёт [место снаружи, есть ли там проход]. Прохода нет -
## ближнее место, откуда её видно поверх стенки. Пусто - ни того ни другого.
static func entry(r: Array, inner: Vector3, from: Vector3) -> Array:
	var p: Vector3 = (r[0] as Transform3D) * inner
	var best := []
	var bs := 1e9
	for k in 16:
		var a := k * TAU / 16.0
		var d := Vector3(cos(a), 0, sin(a))
		var tx := ((float(r[1]) if d.x > 0.0 else -float(r[1])) - p.x) / d.x if absf(d.x) > 0.01 else 1e9
		var tz := ((float(r[2]) if d.z > 0.0 else -float(r[2])) - p.z) / d.z if absf(d.z) > 0.01 else 1e9
		var t := maxf(minf(tx, tz), 0.0)
		var o: Vector3 = (r[3] as Transform3D) * (p + d * (t + 0.65))
		o.y = G.world.top(o.x, o.z)
		if G.world.water_level(o.x, o.z) > o.y + 0.5:
			continue
		var cost := t + 0.6 * G.flat(o - from).length()
		if cost < bs and clear(inner, o) and Person.fits(o):
			bs = cost
			best = [o, true]
		elif cost + 30.0 < bs and t < 1.6 and G.ray(o + Vector3(0, 1.5, 0), inner + Vector3(0, 1.4, 0), G.LAYER_BUILD).is_empty() and Person.fits(o):
			bs = cost + 30.0
			best = [o, false]
	return best


## Штабеля деревни: через них не ходят, но и берут, и кладут вплотную.
static func stacks(v: Dictionary) -> Array:
	var out := []
	var c: Variant = v.get("crew")
	if not is_instance_valid(c) or not c is Crew:
		return out
	if (c as Crew).placed() and (c as Crew).heap.amount() > 0:
		out.append(_rect((c as Crew).place(), SitePile.foot((c as Crew).raw())))
	for g: Dictionary in v.get("given", []):
		if float(g.n) > 0.5:
			out.append(_rect(G.arr_xf(g.xf), SitePile.foot(g.id)))
	for r: Array in (c as Crew).staples.rects():
		out.append(_rect(r[0], r[1]))
	return out


## Загоны деревни. Кто сам внутри или идёт внутрь, перелезает жерди, а остальные идут мимо, см. Person._past_pens.
static func pens(v: Dictionary, from: Vector3, to: Vector3) -> Array:
	var out := []
	for o in Person._pens_in(v):
		if G.flat(o - from).length() > LOOK:
			continue
		var r := slab(Transform3D(Basis(Vector3.UP, atan2(o.x - v.p.x, o.z - v.p.z)), o), 2.8, 2.4)
		if gap(r, from) > 0.0 and gap(r, to) > 0.0:
			out.append(r)
	return out


static var _work := {}  # что собирают: ключ -> {ids, i, list, ...}
static var _sent := {}  # что лепит рабочий поток: ключ -> до каких пор ждём ответа
static var short := false  # следов у цели ещё нет: дорогу скоро прикинут снова


static func _gather(key: Variant, j: Dictionary) -> void:
	if _work.has(key) or float(_sent.get(key, 0.0)) > _now():
		return
	j.i = 0
	j.list = []
	_work[key] = j


## Раз в кадр: детали, из которых сложатся следы, отбираем понемногу, а складывает их рабочий поток. Разом, в шаге того, кто спросил, две
## сотни деталей дома были рывком в двадцать миллисекунд.
static func tick(us: int) -> void:
	var t0 := Time.get_ticks_usec()
	while not _work.is_empty() and Time.get_ticks_usec() - t0 < us:
		var key: Variant = _work.keys()[0]
		var j: Dictionary = _work[key]
		var ids: PackedInt32Array = j.ids
		var list: Array = j.list
		var i: int = j.i
		while i < ids.size() and (i % 8 != 0 or Time.get_ticks_usec() - t0 < us):
			var p: Build.Piece = G.build.parts.get(ids[i])
			i += 1
			if p == null or p.folk <= 0 or p.v != null:
				continue
			if j.has("to"):
				_post(list, p, j.to)
			else:
				_wall_of(list, p, j.at)
		j.i = i
		if i < ids.size():
			return
		_work.erase(key)
		_sent[key] = _now() + 5.0
		if j.has("to"):
			var to: Vector3 = j.to
			Mill.add(func() -> void:
				var out := _fuse(list, to)
				(func() -> void:
					_sent.erase(key)
					if _posts.size() > 60:
						_posts.clear()
					_posts[key] = [_now() + FRESH, out]).call_deferred(), Mill.QUICK, Vector3.INF, false)
		else:
			var xf := Transform3D(Basis(Vector3.UP, j.yaw), j.at)
			var memo: Dictionary = j.memo
			var no: int = j.no
			Mill.add(func() -> void:
				var b: Array = _box(xf, list) if list.size() >= 4 else []
				(func() -> void:
					_sent.erase(key)
					memo[no] = [_now() + FRESH + randf(), null if b.is_empty() else b]).call_deferred(), Mill.QUICK, Vector3.INF, false)


static func _post(list: Array, p: Build.Piece, to: Vector3) -> void:
	if p.item == "door" or p.data.has("gate"):
		return
	var e := Detour._foot(p)
	if e.is_empty() and p.size.x * p.size.z > 1.5 and absf(p.xf.basis.y.y) > 0.9:
		# Цоколь на склоне: у середины через него перешагнут, а у нижнего угла он по пояс.
		var low := INF
		for k: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			var c := p.xf * Vector3(p.size.x * k.x, 0, p.size.z * k.y)
			low = minf(low, G.world.top(c.x, c.z))
		e = Detour._foot(p, low)
	if not e.is_empty() and gap(e, to) > 0.05:
		list.append(e)


static func _wall_of(list: Array, p: Build.Piece, o: Vector3) -> void:
	if G.flat(p.xf.origin - o).length() < 5.0 and not p.item in ["rug", "hammock", "bough_fir"]:
		list.append([p.xf, p.size, o.y])


static var _posts := {}  # место -> [до каких пор верно, следы]


## Цель внутри чужого следа, но не в комнате: у прилавка, под навесом, у крыльца. След целиком тут не годится, поэтому нужны сами столбы и
## стенки рядом с целью, а то поворот дороги придётся прямо на столб.
static func posts(to: Vector3) -> Array:
	var key := Vector3i((to * 2.0).round())
	var m: Array = _posts.get(key, [])
	short = m.is_empty()
	if short or float(m[0]) <= _now():
		_gather(key, {"ids": G.build.structure.near(to + Vector3(0, 0.9, 0), 4.0), "to": to})
	return [] if short else m[1]


## Детали встык - одна преграда, а два столба по краям прохода - две: слей их вместе, и проход закрылся бы, а с ним пропали бы и столбы.
static func _fuse(foot: Array, to: Vector3) -> Array:
	foot.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) * float(a[2]) > float(b[1]) * float(b[2]))
	var out := []
	for r: Array in foot:
		var into := -1
		var best := []
		for i in out.size():
			var o: Array = out[i]
			var l := (o[0] as Transform3D) * (r[3] as Transform3D)
			var h := Vector2(absf(l.basis.x.x) * float(r[1]) + absf(l.basis.z.x) * float(r[2]), absf(l.basis.x.z) * float(r[1]) + absf(l.basis.z.z) * float(r[2]))
			var a := Vector2(minf(-float(o[1]), l.origin.x - h.x), minf(-float(o[2]), l.origin.z - h.y))
			var z := Vector2(maxf(float(o[1]), l.origin.x + h.x), maxf(float(o[2]), l.origin.z + h.y))
			if (z.x - a.x) * (z.y - a.y) > 4.0 * (float(o[1]) * float(o[2]) + float(r[1]) * float(r[2])) * 1.25 + 0.03:
				continue
			var c: Transform3D = (o[3] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3((a.x + z.x) * 0.5, 0, (a.y + z.y) * 0.5))
			best = Detour._slab(c, (z.x - a.x) * 0.5, (z.y - a.y) * 0.5, r[5])
			if gap(best, to) <= 0.05:
				continue  # вместе накрыли бы само место у крыльца, и цоколь выпал бы из преград целиком
			into = i
			break
		if into < 0:
			out.append(r)
		else:
			out[into] = best
	return out


static func _rect(at: Transform3D, f: Vector2) -> Array:
	var x := (at.basis.x * Vector3(1, 0, 1)).normalized()
	var xf := Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), at.origin)
	return [xf.affine_inverse(), f.x * 0.5, f.y * 0.5, xf]


static func slab(xf: Transform3D, hx: float, hz: float) -> Array:
	return [xf.affine_inverse(), hx, hz, xf]


## Соседние вещи - одна куча: обходят всю, а не протискиваются между.
static func lump(all: Array) -> Array:
	var out := []
	for r: Array in all:
		var into := -1
		for i in out.size():
			if gap(out[i], (r[3] as Transform3D).origin) < 0.9:
				into = i
				break
		if into < 0:
			out.append(r)
			continue
		var o: Array = out[into]
		var l := (o[0] as Transform3D) * (r[3] as Transform3D)
		var h := Vector2(absf(l.basis.x.x) * float(r[1]) + absf(l.basis.z.x) * float(r[2]), absf(l.basis.x.z) * float(r[1]) + absf(l.basis.z.z) * float(r[2]))
		var a := Vector2(minf(-float(o[1]), l.origin.x - h.x), minf(-float(o[2]), l.origin.z - h.y))
		var z := Vector2(maxf(float(o[1]), l.origin.x + h.x), maxf(float(o[2]), l.origin.z + h.y))
		out[into] = slab((o[3] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3((a.x + z.x) * 0.5, 0, (a.y + z.y) * 0.5)), (z.x - a.x) * 0.5, (z.y - a.y) * 0.5)
	return out


static var _site_of := {}  # деревня -> [место, сколько деталей в плане, след]


## След стройки по её чертежу: обходят весь будущий дом, а не только то, что уже стоит. Пусто - стройки нет.
static func plot(v: Dictionary) -> Array:
	if not v.has("site") or (v.get("queue", []) as Array).is_empty() and v.get("stage", "") == "" or Folk.FLEET.has((v.done as Array)[-1] if not (v.done as Array).is_empty() else ""):
		return []
	var plan: Array = v.get("plan", [])
	if plan.is_empty():
		plan = v.queue
	var was: Array = _site_of.get(v.id, [])
	if not was.is_empty() and was[0] == v.site and was[1] == plan.size():
		return was[2]
	var o: Vector3 = v.site
	var xf := Transform3D(Basis(Vector3.UP, atan2(o.x - v.p.x, o.z - v.p.z)), o)
	var b := _box(xf, plan.map(func(q: Array) -> Array: return [q[1], q[2], o.y]))
	if not b.is_empty():
		var door := Vector3.INF
		for q: Array in plan:
			if q[0] == "door":
				door = (q[1] as Transform3D).origin
		b.append(door)
	_site_of[v.id] = [v.site, plan.size(), b]
	return b


## След того, что стоит на участке: стены от колена до пояса. null - ничего нет или проходить можно.
static func _stands(o: Vector3, yaw: float) -> Variant:
	var list := []
	for id in G.build.structure.near(o + Vector3(0, 0.9, 0), 5.2):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.folk > 0 and q.v == null:
			_wall_of(list, q, o)
	if list.size() < 4:
		return null
	var b := _box(Transform3D(Basis(Vector3.UP, yaw), o), list)
	return null if b.is_empty() else b


static func _box(xf: Transform3D, list: Array) -> Array:
	var back := xf.affine_inverse()
	var a := Vector2(1e9, 1e9)
	var z := Vector2(-1e9, -1e9)
	for q: Array in list:
		var l := back * (q[0] as Transform3D)
		var s := (q[1] as Vector3) * 0.5
		var h := Vector3(absf(l.basis.x.x) * s.x + absf(l.basis.y.x) * s.y + absf(l.basis.z.x) * s.z,
			absf(l.basis.x.y) * s.x + absf(l.basis.y.y) * s.y + absf(l.basis.z.y) * s.z,
			absf(l.basis.x.z) * s.x + absf(l.basis.y.z) * s.y + absf(l.basis.z.z) * s.z)
		if l.origin.y + h.y < 0.30 or l.origin.y - h.y > HEAD or absf(l.origin.x) > 7.0 or absf(l.origin.z) > 7.0:
			continue
		a = a.min(Vector2(l.origin.x - h.x, l.origin.z - h.z))
		z = z.max(Vector2(l.origin.x + h.x, l.origin.z + h.z))
	if a.x > z.x:
		return []
	var c := (a + z) * 0.5
	var at := xf * Transform3D(Basis.IDENTITY, Vector3(c.x, 0, c.y))
	return [at.affine_inverse(), (z.x - a.x) * 0.5, (z.y - a.y) * 0.5, at]


# --- геометрия следа


## Насколько точка снаружи следа: меньше нуля - внутри.
static func gap(r: Array, p: Vector3) -> float:
	var q: Vector3 = (r[0] as Transform3D) * p
	var dx := absf(q.x) - float(r[1])
	var dz := absf(q.z) - float(r[2])
	return Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length() if dx > 0.0 or dz > 0.0 else maxf(dx, dz)


## Ближнее место снаружи, в m от стены.
static func outside(r: Array, p: Vector3, m := 0.7) -> Vector3:
	if gap(r, p) >= m:
		return p
	var q: Vector3 = (r[0] as Transform3D) * p
	var hx := float(r[1]) + m
	var hz := float(r[2]) + m
	if hx - absf(q.x) < hz - absf(q.z):
		q.x = hx if q.x >= 0.0 else -hx
	else:
		q.z = hz if q.z >= 0.0 else -hz
	var o: Vector3 = (r[3] as Transform3D) * Vector3(q.x, 0, q.z)
	o.y = G.world.top(o.x, o.z)
	return o


## Задевает ли прямая от a до b след, раздутый на m.
static func crosses(r: Array, a: Vector3, b: Vector3, m: float) -> bool:
	var p: Vector3 = (r[0] as Transform3D) * a
	var q: Vector3 = (r[0] as Transform3D) * b
	var d := q - p
	var t0 := 0.0
	var t1 := 1.0
	for i: int in [0, 2]:
		var h := float(r[1 if i == 0 else 2]) + m
		if absf(d[i]) < 0.0001:
			if absf(p[i]) >= h:
				return false
			continue
		var u := (-h - p[i]) / d[i]
		var w := (h - p[i]) / d[i]
		t0 = maxf(t0, minf(u, w))
		t1 = minf(t1, maxf(u, w))
	return t1 - t0 > 0.0001


## Точки пути от a до b в обход следов, кратчайшие. b в списке последняя.
## Берутся только те дома, которые правда мешают: задел новый по дороге - добавляется и он, и путь ищется заново.
## deep - обходить и длинные составные стены: это дольше, и просит об этом только рабочий поток.
static func around(from: Vector3, to: Vector3, all: Array, deep := true) -> PackedVector3Array:
	# След берётся с запасом, по торцам брёвен: кто прижался к стене, тот формально уже в нём. Сперва отходит на шаг.
	var a := _off(from, all)
	var b := _off(to, all)
	if a == from and G.flat(to - from).length() > 2.5:
		a = _clear_of(from, to, all)
	var out := _between(a, b, all, deep)
	if a != from:
		out.insert(0, a)
	if b != to:
		out.append(to)
	return out


## То же, но выбранную дорогу держат, пока она свободна, а новая не короче на четверть: между двумя равными не мечутся.
static func steady(was: PackedVector3Array, from: Vector3, to: Vector3, all: Array) -> PackedVector3Array:
	var out := around(from, to, all)
	if was.size() < 2 or G.flat(was[-1] - to).length() > 1.0:
		return out
	was[-1] = to
	return was if _long(from, was) < _long(from, out) * 1.25 and fair(from, was, all) else out


## Свободна ли эта дорога: ни одного следа на пути, кроме тех, внутри которых её начало или конец.
static func fair(from: Vector3, way: PackedVector3Array, all: Array) -> bool:
	var to := way[-1]
	var p := from
	for q in way:
		for r: Array in all:
			if gap(r, from) >= 0.0 and gap(r, to) >= 0.0 and _hits(r, p, q):
				return false
		p = q
	return true


static func _long(p: Vector3, way: PackedVector3Array) -> float:
	var n := 0.0
	for q in way:
		n += G.flat(q - p).length()
		p = q
	return n


## Упрётся ли человек в чей-то след за первые шаги по прямой. Тогда ждать дорогу некогда.
static func tight(from: Vector3, to: Vector3, all: Array) -> bool:
	var end := from + ((to - from) * Vector3(1, 0, 1)).limit_length(1.2)
	return all.any(func(r: Array) -> bool:
		var g := gap(r, from)
		return crosses(r, from, end, 0.0) if g >= 0.0 else g > -0.45 and gap(r, end) < g)  # прижался к стене и идёт вглубь


## Стоит у самой стены, а идти вдоль неё: сперва шаг в сторону. Иначе скребётся о столбы и край кровли до самого угла.
static func _clear_of(p: Vector3, to: Vector3, all: Array) -> Vector3:
	for r: Array in all:
		var g := gap(r, p)
		if g < 0.0 or g > 0.36 or not crosses(r, p, to, WIDE):
			continue
		var o := outside(r, p, WIDE + 0.06)
		if all.all(func(e: Array) -> bool: return gap(e, o) >= 0.34 or is_same(e, r)):
			return o
	return p


static func _off(p: Vector3, all: Array) -> Vector3:
	for r: Array in all:
		var g := gap(r, p)
		if g > -0.45 and g < 0.04:
			var o := outside(r, p, 0.16)
			return p if all.any(func(e: Array) -> bool: return gap(e, o) < 0.04) else o  # дома стоят вплотную: отходить некуда
	return p


static func _between(a: Vector3, b: Vector3, all: Array, deep: bool) -> PackedVector3Array:
	var near := []
	for r: Array in all:
		if gap(r, a) >= 0.0 and gap(r, b) >= 0.0:
			near.append(r)  # изнутри и внутрь - через дверь, это не наше дело
	var on := {}
	for i in near.size():
		if _hits(near[i], a, b):
			on[i] = true
	var out := PackedVector3Array([b])
	if on.is_empty():
		return out
	for n in 6:
		out = _shortest(a, b, on, near, deep)
		var more := false
		var p := a
		for q in out:
			for i in near.size():
				if not on.has(i) and _hits(near[i], p, q):
					on[i] = true
					more = true
			p = q
		if not more:
			break
	return out


## Мешает ли дом идти от p к q. Кто стоит вплотную к стене, тому запас меньше: иначе от неё не отойти и к ней не подойти.
static func _hits(r: Array, p: Vector3, q: Vector3, wide := WIDE) -> bool:
	return crosses(r, p, q, clampf(minf(_side(r, p), _side(r, q)) - 0.03, 0.0, wide))


## Запас по прямым сторонам: раздутый след - прямоугольник, и у угла круглое расстояние соврало бы.
static func _side(r: Array, p: Vector3) -> float:
	var q: Vector3 = (r[0] as Transform3D) * p
	return maxf(absf(q.x) - float(r[1]), absf(q.z) - float(r[2]))


## Кратчайший путь по углам домов on. Углы заняты соседями - пробуют подальше от стен, потом в узкий проход. Не нашёлся - напрямик.
static func _shortest(a: Vector3, b: Vector3, on: Dictionary, near: Array, deep: bool) -> PackedVector3Array:
	# Длинная стена бывает из нескольких следов встык, а к её концу примыкает дом: угол одного занят другим. Тогда обходят и того, кто мешает.
	for n in 4:
		var by := {}
		for e: Array in [[WIDE, 0.0], [WIDE, 0.8], [0.30, 0.0]] if n == 0 else [[WIDE, 0.0], [0.30, 0.0]]:
			var out := _by_corners(a, b, on, near, e[0], e[1], by)
			if not out.is_empty():
				return out
		var was := on.size()
		for i: int in by:
			if on.size() < 12:
				on[i] = true
		if on.size() == was or not deep:
			break
	return PackedVector3Array([b])


## wide - запас до стены, more - на сколько ещё дальше второй ряд углов, by - сюда складывает тех, кто занял углы. Пусто - дороги нет.
static func _by_corners(a: Vector3, b: Vector3, on: Dictionary, near: Array, wide: float, more: float, by: Dictionary) -> PackedVector3Array:
	var at: Array[Vector3] = [a, b]
	# Сперва по кругу вокруг следа: точная мера дорога, а соседей бывает сотня, и дорога в тесном селе считалась по полторы десятых секунды.
	var mid := PackedVector2Array()
	var reach := PackedFloat32Array()
	for r: Array in near:
		var o := (r[3] as Transform3D).origin
		mid.append(Vector2(o.x, o.z))
		reach.append(Vector2(float(r[1]), float(r[2])).length())
	var close := minf(0.34, wide - 0.06)
	var rows: Array[float] = [wide + 0.14]
	if more > 0.0:
		rows.append(wide + 0.14 + more)
	for i: int in on:
		var r: Array = near[i]
		for m in rows:
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p: Vector3 = (r[3] as Transform3D) * Vector3(s.x * (float(r[1]) + m), 0, s.y * (float(r[2]) + m))
				var taken := false
				var p2 := Vector2(p.x, p.z)
				for k in near.size():
					if k != i and mid[k].distance_to(p2) < reach[k] + close + 0.01 and gap(near[k], p) < close:
						by[k] = true  # угол упирается в соседа
						taken = true
				if taken:
					continue
				p.y = G.world.top(p.x, p.z)
				if G.world.water_level(p.x, p.z) < p.y + 0.5:
					at.append(p)
	var far: Array[float] = []
	far.resize(at.size())
	far.fill(1e9)
	far[0] = 0.0
	var from: Array[int] = []
	from.resize(at.size())
	from.fill(-1)
	var shut := {}
	var walls: Array = on.keys()
	while true:
		var c := -1
		var least := 1e9
		for i in at.size():
			if not shut.has(i) and far[i] < 1e8 and far[i] + G.flat(b - at[i]).length() < least:
				least = far[i] + G.flat(b - at[i]).length()
				c = i
		if c < 0:
			return PackedVector3Array()
		if c == 1:
			break
		shut[c] = true
		for i in at.size():
			if shut.has(i) or i == c:
				continue
			var d := far[c] + G.flat(at[i] - at[c]).length()
			if d >= far[i]:
				continue
			var c2 := Vector2(at[c].x, at[c].z)
			var i2 := Vector2(at[i].x, at[i].z)
			var free := true
			for k: int in walls:
				if Geometry2D.get_closest_point_to_segment(mid[k], c2, i2).distance_to(mid[k]) < reach[k] + wide * 1.5 + 0.01 and _hits(near[k], at[c], at[i], wide):
					free = false
					break
			if free:
				far[i] = d
				from[i] = c
	var out := PackedVector3Array()
	var i := 1
	while i > 0:
		out.append(at[i])
		i = from[i]
	out.reverse()
	return out


# --- изнутри


## Оказался внутри чужих стен: выйти в ближний проём, через низкую стену перешагнуть, а нет ни того ни другого - через дверь.
## Отдаёт точки дорожки, по которой идут без столкновений.
static func leave(r: Array, p: Vector3) -> PackedVector3Array:
	var xf: Transform3D = r[3]
	var q: Vector3 = (r[0] as Transform3D) * p
	var best := PackedVector3Array()
	var bs := 1e9
	for k in 16:
		var a := k * TAU / 16.0
		var d := Vector3(cos(a), 0, sin(a))
		# Докуда идти в эту сторону, чтобы выйти.
		var tx := ((float(r[1]) if d.x > 0.0 else -float(r[1])) - q.x) / d.x if absf(d.x) > 0.01 else 1e9
		var tz := ((float(r[2]) if d.z > 0.0 else -float(r[2])) - q.z) / d.z if absf(d.z) > 0.01 else 1e9
		var t := maxf(minf(tx, tz), 0.0)
		var to := xf * (q + d * (t + 0.75))
		var h := _wall(p, to)
		if h > 1.25:
			continue
		var s := t + h * 5.0
		if s < bs:
			bs = s
			var end := to
			end.y = G.world.top(to.x, to.z) + 0.03
			best = PackedVector3Array([end])
			if h > 0.05:
				var at := xf * (q + d * t)
				var over := Vector3(at.x, p.y + h + 0.04, at.z)
				var back := (to - p).normalized() * Vector3(1, 0, 1) * 0.35
				best = PackedVector3Array([over - back, over + back * 0.6, end])
	if best.is_empty() and r.size() > 4 and r[4] != Vector3.INF:
		var door: Vector3 = r[4]
		var out := (door - xf.origin) * Vector3(1, 0, 1)
		var z := xf.basis.z if absf(out.dot(xf.basis.z)) / float(r[2]) > absf(out.dot(xf.basis.x)) / float(r[1]) else xf.basis.x
		z *= signf(z.dot(out))
		var end := door + z * 1.1
		end.y = G.world.top(end.x, end.z) + 0.03
		best = PackedVector3Array([Vector3(door.x, p.y, door.z) - z * 0.9, end])
	return best


## Какой высоты стена между двумя точками: 0 - прохода ничто не держит.
static func _wall(a: Vector3, b: Vector3) -> float:
	var h := 0.0
	for y: float in [0.25, 0.55, 0.85, 1.15, 1.6]:
		if not G.ray(a + Vector3(0, y, 0), Vector3(b.x, a.y + y, b.z), G.LAYER_BUILD | G.LAYER_TREE).is_empty():
			h = y + 0.16
	return h
