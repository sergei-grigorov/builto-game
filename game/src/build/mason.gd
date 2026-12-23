class_name Mason
## Помощник стройки: решает, как повернуть деталь и куда она просится рядом с соседней.
## Доски ложатся в ряд с такими же, на стойки, стропила и шпангоуты - поперёк, вплотную друг к другу.

enum { AUTO, FLAT, EDGE, UPRIGHT, SIDE, SLOPE }
const POSE: Dictionary = {AUTO: "Положение: само", FLAT: "Плашмя", EDGE: "На ребре", UPRIGHT: "Стоймя", SIDE: "Стоймя боком", SLOPE: "По склону"}
const FAR := 6.0
const CHAIN := 24


## Плоская ли деталь: доска, щит, солома, стекло.
static func sheet(size: Vector3) -> bool:
	var a := [size.x, size.y, size.z]
	a.sort()
	return a[0] < a[1] * 0.5


static func next_pose(pose: int, size: Vector3) -> int:
	var all: Array = [AUTO, FLAT, EDGE, UPRIGHT, SIDE] if sheet(size) else [AUTO, UPRIGHT, SLOPE]
	return all[(all.find(pose) + 1) % all.size()]


## Поворот самой детали: лежит, стоит на длинном ребре или торчком.
static func pose_basis(pose: int) -> Basis:
	match pose:
		EDGE:
			return Basis(Vector3.RIGHT, PI * 0.5)
		UPRIGHT:
			return Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)
		SIDE:
			return Basis(Vector3.BACK, PI * 0.5)
	return Basis.IDENTITY


static func extent(b: Basis, s: Vector3, v: Vector3) -> float:
	return absf(b.x.dot(v)) * s.x * 0.5 + absf(b.y.dot(v)) * s.y * 0.5 + absf(b.z.dot(v)) * s.z * 0.5


## Место для плоской детали у соседа. Пусто - помощник не знает, пусть решает обычное прилегание.
static func suggest(item: String, size: Vector3, hit: Dictionary, t: Build.Piece, turn: float) -> Dictionary:
	if not sheet(size) or t.data.has("poly"):
		return {}
	if t.item == item and (t.size - size).abs().length() < 1.2 and turn == 0.0:
		return _row(size, hit, t)
	return _across(size, hit, t, posmod(roundi(turn / 90.0), 4))


## Такая же деталь рядом: продолжаем ряд. Сторону подсказывает взгляд, занятые места пропускаем.
static func _row(size: Vector3, hit: Dictionary, t: Build.Piece) -> Dictionary:
	var b := t.xf.basis.orthonormalized()
	var n: Vector3 = hit.normal
	var p: Vector3 = (hit.position as Vector3) - t.xf.origin
	var s := [t.size.x, t.size.y, t.size.z]
	var thin := 0
	for i in 3:
		if s[i] < s[thin]:
			thin = i
	var ax := [b.x, b.y, b.z]
	var side := -1
	var best := -1e9
	for i in 3:
		if i == thin:
			continue
		var d: float = p.dot(ax[i])
		# В ребро смотрим - туда и ставим, в плоскость - к ближнему краю. Торец берётся только у самого конца.
		var k: float = 2.0 if absf(n.dot(ax[i])) > 0.7 else absf(d) / (s[i] * 0.5) if s[i] < 1.2 else 1.05 if absf(d) > s[i] * 0.5 - 0.22 else -1.0
		if k > best:
			best = k
			side = i
	if side < 0 or best < 0.0:
		return {}
	var dir: Vector3 = ax[side] * signf(p.dot(ax[side]) if absf(p.dot(ax[side])) > 0.001 else 1.0)
	var mine := [size.x, size.y, size.z]
	var at: Vector3 = t.xf.origin + dir * (s[side] + mine[side]) * 0.5
	for i in CHAIN:
		var q := busy(Transform3D(b, at), size)
		if q == null:
			var up := absf(dir.y) > 0.6
			return {"xf": Transform3D(b, at), "size": size, "target": t, "why": ("Следующий ряд" if up else "Дальше в ряд") if side != 0 else "Продолжить в длину"}
		if q.item != t.item or absf(q.xf.basis.orthonormalized()[thin].dot(ax[thin])) < 0.97:
			return {}
		at += dir * mine[side]
	return {}


## Поперёк стойки, стропила, балки или шпангоута: вплотную к грани, шагом в ширину доски.
static func _across(size: Vector3, hit: Dictionary, t: Build.Piece, turn: int) -> Dictionary:
	var tb := t.xf.basis.orthonormalized()
	var n: Vector3 = hit.normal
	var ts := [t.size.x, t.size.y, t.size.z]
	var ax := [tb.x, tb.y, tb.z]
	var fi := 0
	for i in 3:
		if absf(ax[i].dot(n)) > absf(ax[fi].dot(n)):
			fi = i
	var face: Vector3 = ax[fi] * signf(ax[fi].dot(n))
	var li := (fi + 1) % 3
	if ts[(fi + 2) % 3] > ts[li]:
		li = (fi + 2) % 3
	var along: Vector3 = ax[li]
	if ts[li] < 0.8 or ts[li] < ts[(3 - fi - li)] * 2.0:
		return {}
	var cross := face.cross(along).normalized()
	var x := along if turn == 1 else cross
	# Тонкая сторона детали - к грани.
	var b := Basis(x, face, x.cross(face).normalized())
	var deep := size.y
	if size.z < size.y:
		b = Basis(x, face.cross(x).normalized(), face)
		deep = size.z
	var wide := extent(b, size, along) * 2.0
	var from: float = -ts[li] * 0.5
	var want: float = (hit.position - t.xf.origin).dot(along)
	var slot := clampf(floorf((want - from) / wide), 0.0, maxf(0.0, ceilf(ts[li] / wide) - 1.0))
	if turn == 1:
		slot = 0.0
		wide = 0.0
	var shift: float = extent(b, size, cross) - ts[3 - fi - li] * 0.5
	var base: Vector3 = t.xf.origin + face * (ts[fi] + deep) * 0.5
	if turn > 1:
		base += cross * shift * (1.0 if turn == 2 else -1.0)
	for i in CHAIN:
		var at: Vector3 = base + along * (from + (slot + 0.5) * wide if wide > 0.0 else 0.0)
		if busy(Transform3D(b, at), size) == null:
			return {"xf": Transform3D(b, at), "size": size, "target": t, "why": "Поперёк" if turn != 1 else "Вдоль"}
		if wide == 0.0:
			return {}
		slot += 1.0 if want >= from + (slot + 0.5) * wide else -1.0
		if slot < 0.0 or slot > ts[li] / wide:
			return {}
	return {}


## Какая деталь уже занимает это место, если занимает.
static func busy(xf: Transform3D, size: Vector3) -> Build.Piece:
	var sp := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(0.02, size.x - 0.12), maxf(0.02, size.y * 0.6), maxf(0.02, size.z * 0.7)) if size.y < size.z else Vector3(maxf(0.02, size.x - 0.12), maxf(0.02, size.y * 0.7), maxf(0.02, size.z * 0.6))
	sp.shape = box
	sp.transform = xf
	sp.collision_mask = G.LAYER_BUILD | G.LAYER_VEHICLE
	for h: Dictionary in G.game.get_world_3d().direct_space_state.intersect_shape(sp, 6):
		var q := G.build.piece_at(h.collider, h.shape)
		if q:
			return q
	return null
