class_name Trails
extends RefCounted
## Дороги и тропы: разбитая земля с камнями на улицах и там, где много ходят. Рисует их сам рельеф (BuiltoWorld.set_roads), правкой мира
## они не считаются. Протоптанное держится, пока по нему ходят, а потом зарастает.

const CELL := 1.4
const TROD := 26.0  # столько шагов превращают траву в тропу
const WIDE := 90.0  # а столько - тропу в дорогу
const FADE := 5.0  # суток без шагов, чтобы тропа заросла
const OWN := 1  # под этим номером лежат тропы, у деревень свои

var _worn := {}  # клетка -> [сколько прошли, когда в последний раз]
var _shown := 0
var _t := 5.0
var _dirty := {}


## Кто-то ступил на землю в точке p.
func step(p: Vector3, k := 1.0) -> void:
	# На мощёной улице, на полу и на мостках троп не бывает.
	if G.world.road(p.x, p.z) > 0.9 or absf(G.world.height(p.x, p.z) - p.y) > 0.6:
		return
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var q: Array = _worn.get(c, [0.0, 0.0])
	var was := _wide(q[0])
	q[0] = minf(float(q[0]) + k, WIDE * 1.5)
	q[1] = snappedf(G.sky.time, 0.01)
	_worn[c] = q
	if _wide(q[0]) - was > 0.05:
		_dirty[c] = true


static func _wide(n: float) -> float:
	return 0.0 if n < TROD else lerpf(0.55, 1.25, clampf((n - TROD) / (WIDE - TROD), 0.0, 1.0))


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 6.0
	for c: Vector2i in _worn.keys():
		var q: Array = _worn[c]
		if G.sky.time - float(q[1]) > FADE:
			# Не ходят - зарастает; едва примятое забываем сразу.
			q[0] = float(q[0]) - 12.0
			q[1] = float(q[1]) + 0.5
			if float(q[0]) + 12.0 >= TROD:
				_dirty[c] = true
			if float(q[0]) <= 0.0:
				_worn.erase(c)
	if _dirty.is_empty():
		return
	var box := AABB()
	var first := true
	for c: Vector2i in _dirty:
		var b := AABB(Vector3(c.x * CELL - 2.0, -60.0, c.y * CELL - 2.0), Vector3(CELL + 4.0, 200.0, CELL + 4.0))
		box = b if first else box.merge(b)
		first = false
	_dirty.clear()
	_send()
	redraw(box)


func _send() -> void:
	var out := PackedFloat32Array()
	for c: Vector2i in _worn:
		var w := _wide(_worn[c][0])
		if w <= 0.0:
			continue
		var x := (c.x + 0.5) * CELL
		var z := (c.y + 0.5) * CELL
		# Соседние протоптанные клетки сливаются в одну тропу.
		var alone := true
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			if _worn.has(c + d) and _wide(_worn[c + d][0]) > 0.0:
				out.append_array([x, z, x + d.x * CELL, z + d.y * CELL, w])
				alone = false
		if alone:
			out.append_array([x, z, x, z, w])
	G.world.set_roads(OWN, out)


## Дороги деревни: отрезки [x0, z0, x1, z1, полуширина].
static func lay(id: String, list: PackedFloat32Array, box: AABB) -> void:
	G.world.set_roads(2 + absi(hash(id)) % 1000000, list)
	redraw(box)


## Перестроить землю и траву там, где дороги изменились.
static func redraw(box: AABB) -> void:
	if G.terrain == null:
		return
	var area := box.grow(2.0)
	# Кусок, который впервые лепят прямо сейчас, ещё без новой дороги: пропустишь его - земля под срезанным дёрном так и останется светлой.
	for k: Vector3i in G.terrain._chunks.keys() + G.terrain._flying.keys():
		var c := AABB(Vector3(k) * 16.0, Vector3.ONE * 16.0)
		if c.position.x < area.end.x and c.end.x > area.position.x and c.position.z < area.end.z and c.end.z > area.position.z:
			G.terrain.again(k)
	if G.flora:
		G.flora.cleared(box)


func save() -> Array:
	var out := []
	for c: Vector2i in _worn:
		if float(_worn[c][0]) >= 8.0:
			out.append([c.x, c.y, roundi(_worn[c][0]), _worn[c][1]])
	return out


func restore(a: Array) -> void:
	_worn.clear()
	for q: Array in a:
		_worn[Vector2i(int(q[0]), int(q[1]))] = [float(q[2]), float(q[3])]
	_send()
