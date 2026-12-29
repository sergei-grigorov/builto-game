class_name Froth
extends RefCounted
## Судно в воде: полоса пены вдоль борта, бурун у носа, усы и дорожка за кормой. Рисует их сама вода (wash в water.gdshaderinc), а
## здесь собирают, у кого: четыре ближних к глазам судна, их обвод по ватерлинии и ход. Листов воды с ними мало, остальные за это не платят.

const SHIPS := 4
const FAR := 260.0  # дальше пены у борта уже не видно
const RIBS := 8  # это же число стоит в шейдере

static var _all := {}  # судно -> {at, v - ход, line - на какой высоте мерили обвод, ribs, bow, back, wide, seen}
static var _sent := {}
static var _next := 0
static var _near: Array = []


## Где на плане лежит пена: этим листам воды нужна краска с ней.
static func plots() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for v: Variant in _near:
		if not is_instance_valid(v):
			continue
		var q: Dictionary = _all[(v as Vehicle).get_instance_id()]
		var f := -(v as Vehicle).global_basis.z
		var fw := Vector2(f.x, f.z).normalized()
		var c := G.flat((v as Vehicle).global_position)
		var tail: float = q.back + 6.0 + absf(q.v) * 11.0
		var r := Rect2(c + fw * (q.bow + 4.0), Vector2.ZERO).expand(c - fw * tail)
		out.append(r.grow(q.wide + 3.0 + (q.bow + tail) * 0.34 * clampf(absf(q.v) * 0.28, 0.0, 1.0)))
	return out


static func sync(dt: float) -> void:
	if G.player == null or G.game == null or G.game.vehicles == null:
		return
	var eye := G.player.get_viewport().get_camera_3d().global_position if G.player.is_inside_tree() and G.player.get_viewport().get_camera_3d() else G.player.global_position
	var now := Time.get_ticks_msec()
	if now > _next:
		_next = now + 330
		_pick(eye, now)
	_near = _near.filter(func(v: Variant) -> bool: return is_instance_valid(v) and _wet(_all.get((v as Vehicle).get_instance_id(), {})))
	var at: Array[Vector4] = []
	var dim: Array[Vector4] = []
	var ribs: Array[Vector4] = []
	for v: Variant in _near:
		if not is_instance_valid(v) or not (v as Vehicle).is_inside_tree():
			continue
		var s := v as Vehicle
		var q: Dictionary = _all[s.get_instance_id()]
		var p := s.global_position
		var f := -s.global_basis.z
		var fw := Vector2(f.x, f.z).normalized()
		# Чужие суда ведут местом, а не скоростью, поэтому ход меряем сами, одинаково у всех.
		if dt > 0.0:
			var go := G.flat(p - (q.at as Vector3))
			var v_: float = go.dot(fw) / dt if go.length() < 12.0 else 0.0
			q.v = lerpf(q.v, clampf(v_, -4.0, 9.0), minf(1.0, dt * 1.5))
			q.at = p
		at.append(Vector4(p.x, p.z, fw.x, fw.y))
		dim.append(Vector4(q.bow, q.back, q.wide, maxf(0.0, q.v)))
		ribs.append_array(q.ribs)
	_send("wakes", at.size())
	if at.is_empty():
		return
	while at.size() < SHIPS:
		at.append(Vector4.ZERO)
		dim.append(Vector4.ZERO)
		ribs.append_array([Vector4.ZERO, Vector4.ZERO])
	_send("wake_at", at)
	_send("wake_dim", dim)
	_send("wake_ribs", ribs)


## Есть ли у судна ватерлиния. Обвод ещё не мерили или вода ниже днища - лодка лежит на мели, и пене вдоль борта взяться неоткуда.
static func _wet(q: Dictionary) -> bool:
	return float(q.get("bow", 0.0)) + float(q.get("back", 0.0)) > 0.5


static func _send(what: String, value: Variant) -> void:
	if _sent.has(what) and _sent[what] == value:
		return
	_sent[what] = value
	for m: String in ["water_wake", "water_mid_wake", "water_hull", "water_mid_hull"]:
		G.mat(m).set_shader_parameter(what, value)


static func _pick(eye: Vector3, now: int) -> void:
	var got := []
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v == null or v.lost or v.sunk or v.stowed != null or v.hauling or v.held or not v.visible or not v._wheels.is_empty() or v._len < 2.0:
			continue
		var d := v.global_position.distance_to(eye) - v._len * 0.5
		if d > FAR or absf(v.global_position.y) > 6.0 or absf(G.world.water_level(v.global_position.x, v.global_position.z)) > 0.01:
			continue
		got.append([d, v])
	got.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_near = got.slice(0, SHIPS).map(func(q: Array) -> Vehicle: return q[1])
	var fresh := false  # обвод меряют по одному судну за раз
	for v: Vehicle in _near:
		var id := v.get_instance_id()
		if not _all.has(id):
			_all[id] = {"at": v.global_position, "v": 0.0, "line": INF, "ribs": [Vector4.ZERO, Vector4.ZERO], "bow": 0.0, "back": 0.0, "wide": 0.0, "of": 0}
		var q: Dictionary = _all[id]
		q.seen = now
		var line := -v.global_position.y  # где в осях судна уровень моря
		if not fresh and (absf(line - float(q.line)) > 0.25 or q.of != v.parts.size()):
			fresh = true
			q.of = v.parts.size()
			q.line = line
			q.merge(outline(v, line), true)
	_near = _near.filter(func(v: Vehicle) -> bool: return _wet(_all[v.get_instance_id()]))
	for id: int in _all.keys():
		if now - int(_all[id].seen) > 20000:
			_all.erase(id)


## Обвод судна по ватерлинии: восемь полуширин от кормы к носу и сколько до них от середины. line - высота воды в осях судна.
static func outline(v: Vehicle, line: float) -> Dictionary:
	var row: Array[Vector2] = []  # [вперёд от середины, полуширина]
	var s := v.bilge.ship
	if v.bilge.keel and s != null and is_instance_valid(v) and s.stations.size() > 1:
		var up := s.keel.xf * Transform3D(Basis.IDENTITY, Vector3(0, Shaped.KEEL.x * 0.5, 0))
		var y := line - up.origin.y
		for i in s.stations.size() - 1:
			for k in 4:
				var p := Yard._bend(s, i, k / 3.0, func(st: Dictionary) -> Vector3: return Vector3(float(st.x) + Shaped.fore(st, y), y, Shaped.breadth(st, y)))
				row.append(Vector2(-(up * Vector3(p.x, p.y, 0.0)).z, p.z + 0.05))
	else:
		var c := v._cols
		var by := {}
		for i in c.size() / 5:
			if c[i * 5 + 2] < line + 0.05:
				var k := roundi(c[i * 5 + 1] / Vehicle.CELL)
				by[k] = maxf(by.get(k, 0.0), absf(c[i * 5]) + Vehicle.CELL * 0.5)
		for k: int in by:
			row.append(Vector2(-k * Vehicle.CELL, by[k]))
	row = row.filter(func(p: Vector2) -> bool: return p.y > 0.06)
	if row.size() < 2 and s != null and v.bilge.keel:
		# Вода не достаёт и до днища. Раньше брали размер наугад, и под лодкой на мели лежало сплошное белое пятно с неё величиной.
		return {"ribs": [Vector4.ZERO, Vector4.ZERO], "bow": 0.0, "back": 0.0, "wide": 0.0}
	if row.size() < 2:
		row = [Vector2(-v._len * 0.45, v._wide * 0.35), Vector2(0.0, v._wide * 0.48), Vector2(v._len * 0.25, v._wide * 0.4), Vector2(v._len * 0.45, 0.1)]
	row.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var back := -row[0].x
	var bow := row[-1].x
	var r := PackedFloat32Array()
	for i in RIBS:
		var x := lerpf(-back, bow, i / float(RIBS - 1))
		var j := 0
		while j < row.size() - 2 and row[j + 1].x < x:
			j += 1
		r.append(lerpf(row[j].y, row[j + 1].y, clampf((x - row[j].x) / maxf(row[j + 1].x - row[j].x, 0.01), 0.0, 1.0)))
	return {"ribs": [Vector4(r[0], r[1], r[2], r[3]), Vector4(r[4], r[5], r[6], r[7])], "bow": bow, "back": back, "wide": Array(r).max()}
