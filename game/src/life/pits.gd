class_name Pits
## Ямы и входы в пещеры у дороги: их обходят, как дома. Земли там нет на самом деле - проверяем по сетке под ногами, а не
## только по рельефу: тонкий свод над ходом на карте высот выглядит целым.
## Мостки и пол над ямой держат, через них ходят. Участок 8 м меряют и помнят, пока рядом не копали. За кадр - не больше одного.

const TILE := 8
const DEEP := 1.6  # мельче - просто неровность, её переходят
const AHEAD := 26.0  # дальше по дороге пока не смотрят
const EDGE := 0.2  # край осыпается: ближе не ставят ногу

const KEEP := 25000  # мс: потом меряют снова, вдруг перекинули мостки

static var _of := {}  # участок -> [до каких пор верен, следы]
static var _world := 0  # для какого мира
static var _want := {}  # участки, которых ждут: меряют по одному за кадр
static var short := false  # не вся дорога промерена: её скоро прикинут снова


## Следы ям вдоль дороги от at к to. Кто сам в яме или идёт в неё, того она не держит.
static func near(at: Vector3, to: Vector3) -> Array:
	var out := []
	var a := G.flat(at)
	var b := G.flat(to)
	if a.distance_to(b) > AHEAD:
		b = a + (b - a).normalized() * AHEAD
	var lo := Vector2i(((a.min(b) - Vector2(4, 4)) / TILE).floor())
	var hi := Vector2i(((a.max(b) + Vector2(4, 4)) / TILE).floor())
	if _world != G.world.get_instance_id():
		_world = G.world.get_instance_id()
		_of.clear()
		_want.clear()
	short = false
	var now := Time.get_ticks_msec()
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var k := Vector2i(x, z)
			var mid := (Vector2(k) + Vector2(0.5, 0.5)) * TILE
			if Geometry2D.get_closest_point_to_segment(mid, a, b).distance_to(mid) > TILE * 0.71 + 3.0:
				continue
			var had: Array = _of.get(k, [])
			if not had.is_empty():
				for r: Array in had[1]:
					if Route.gap(r, at) > 0.0 and Route.gap(r, to) > 0.0:
						out.append(r)
			if had.is_empty() or int(had[0]) < now:
				if not _ground(k):
					continue  # сетки земли ещё нет: посмотрят, когда будет
				if had.is_empty():
					short = true
				_want[k] = mid.distance_to(a) + (0.0 if had.is_empty() else 1000.0)  # неизвестное вперёд, ближнее к ногам раньше
	return out


## Раз в кадр: промерить один участок из тех, о которых спрашивали.
static func tick() -> void:
	if _want.is_empty():
		return
	var next: Vector2i = _want.keys()[0]
	for k: Vector2i in _want:
		if float(_want[k]) < float(_want[next]):
			next = k
	_want.erase(next)
	if G.terrain != null and _ground(next):
		_scan(next)


## Здесь копали или насыпали: меряют заново.
static func touch(p: Vector3, r: float) -> void:
	for x in range(floori((p.x - r) / TILE), floori((p.x + r) / TILE) + 1):
		for z in range(floori((p.z - r) / TILE), floori((p.z + r) / TILE) + 1):
			_of.erase(Vector2i(x, z))


static func _ground(k: Vector2i) -> bool:
	var o := Vector2(k) * TILE
	for c: Vector2 in [Vector2.ZERO, Vector2(TILE, 0), Vector2(0, TILE), Vector2(TILE, TILE)]:
		var p := o + c
		if not G.terrain.loaded(Vector3(p.x, G.world.height(p.x, p.y), p.y)):
			return false
	return true


static func _scan(k: Vector2i) -> void:
	var o := Vector2(k) * TILE
	if _of.size() > 1500:
		var now := Time.get_ticks_msec()
		for q: Vector2i in _of.keys():
			if int(_of[q][0]) < now:
				_of.erase(q)
	var open := {}
	for x in TILE:
		for z in TILE:
			if _open(o.x + x + 0.5, o.y + z + 0.5):
				open[Vector2i(x, z)] = true
	var out := []
	while not open.is_empty():
		# Соседние клетки - одна яма.
		var todo: Array[Vector2i] = [open.keys()[0]]
		open.erase(todo[0])
		var a := todo[0]
		var b := todo[0]
		while not todo.is_empty():
			var q: Vector2i = todo.pop_back()
			a = a.min(q)
			b = b.max(q)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					var n := q + Vector2i(dx, dz)
					if open.has(n):
						open.erase(n)
						todo.append(n)
		var half := Vector2(b - a + Vector2i.ONE) * 0.5
		var mid := o + Vector2(a) + half
		out.append(Detour._slab(Transform3D(Basis.IDENTITY, Vector3(mid.x, G.world.height(mid.x, mid.y), mid.y)), half.x + EDGE, half.y + EDGE, ""))
	_of[k] = [Time.get_ticks_msec() + KEEP, out]


static func _open(x: float, z: float) -> bool:
	var h: float = G.world.height(x, z)
	var top: float = G.world.top(x, z)
	if top > h + 0.8:
		return false  # насыпь
	if top < h - DEEP:
		return G.ray(Vector3(x, h + 1.4, z), Vector3(x, h - DEEP, z), G.LAYER_BUILD).is_empty()  # сетка после копки обновится не сразу
	return G.ray(Vector3(x, h + 1.4, z), Vector3(x, h - DEEP, z), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty()
