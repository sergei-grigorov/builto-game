class_name Pitch
## Где разбить лагерь: ровное сухое место, от чужих шалашей, костров, деревьев и вещей - на шаг-другой. Свой костёр и шалаш
## игрока идут в дело первыми: у огня садятся, под крышу стелют лежанки, и только на оставшихся людей ставят новые шалаши.

const HUT := Vector2(2.9, 2.2)  # след шалаша: вдоль перекладины и поперёк
const GAP := 1.5  # между шалашами и прочим
const HEARTH := 3.4  # от костра до середины шалаша не ближе
const BED := 0.86  # шаг лежанок под скатом
const ROOM := 1.6  # от шалаша до ствола и куста: между ними проходят, а ветки не лезут внутрь
const SNUG := 0.5  # в чаще, где просторнее места нет
const HEAD := 0.72  # ниже этого под перекладиной не лежат


## Свободно ли здесь пятно f с проходом gap вокруг.
static func clear(xf: Transform3D, f: Vector2, gap: float, hearth := HEARTH, green := SNUG) -> bool:
	for i: float in [-0.5, 0.0, 0.5]:
		for j: float in [-0.5, 0.5]:
			var q := xf * Vector3(f.x * i, 0, f.y * j)
			if G.world.water_level(q.x, q.z) > -900.0 or absf(G.world.top(q.x, q.z) - xf.origin.y) > 0.5:
				return false
	for q: Fire in G.fires.list:
		if G.flat(q.global_position).distance_to(G.flat(xf.origin)) < hearth:
			return false
	for id in G.build.structure.near(xf.origin + Vector3(0, 0.6, 0), f.length() * 0.5 + gap):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null:
			continue
		var back := xf.affine_inverse() * p.xf
		var e := back.basis.orthonormalized()
		var h := (e.x.abs() * p.size.x + e.y.abs() * p.size.y + e.z.abs() * p.size.z) * 0.5
		if absf(back.origin.x) < f.x * 0.5 + h.x + gap and absf(back.origin.z) < f.y * 0.5 + h.z + gap and absf(back.origin.y) < h.y + 2.4:
			return false
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b and not b.is_queued_for_deletion() and maxf(b.size().x, b.size().z) > 0.7 and G.flat(b.global_position).distance_to(G.flat(xf.origin)) < f.length() * 0.5 + 0.6:
			return false
	var c := Flora.cell(xf.origin)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for it: Dictionary in G.flora._near.get(c + Vector2i(dx, dz), {}).get("items", []):
				var kind: Dictionary = FloraDefs.LIST[it.k]
				if kind.t in ["tree", "rock", "bush", "berry"] and not G.flora.gone.has(it.id):
					var d: Vector3 = xf.affine_inverse() * (it.p as Vector3)
					var wide := green + float(kind.get("r", 0.5)) * float(it.get("s", 1.0))
					if absf(d.x) < f.x * 0.5 + wide and absf(d.z) < f.y * 0.5 + wide:
						return false
	return true


## Ближайшее к середине лагеря свободное место; начинают с угла a. Перекладина смотрит торцом на огонь: вход с тепла.
## Нет такого - INF.
static func spot(at: Vector3, f: Vector2, from: float, to: float, a := 0.0, gap := GAP, hearth := HEARTH, busy: Array = []) -> Transform3D:
	# Сперва место на просторе, и только в чаще - впритык к стволам.
	for green: float in [ROOM, 0.9, SNUG]:
		var xf := _spot(at, f, from, to, a, gap, hearth, busy, green)
		if xf.origin != Vector3.INF:
			return xf
	return Transform3D(Basis.IDENTITY, Vector3.INF)


static func _spot(at: Vector3, f: Vector2, from: float, to: float, a: float, gap: float, hearth: float, busy: Array, green: float) -> Transform3D:
	var r := from
	while r <= to:
		for i in 16:
			var k := a + (i + 1) / 2 * (1 if i % 2 else -1) * TAU / 16.0
			var p := at + Vector3(cos(k), 0, sin(k)) * r
			p.y = G.world.top(p.x, p.z)
			var xf := Transform3D(Basis(Vector3.UP, -k), p)
			if busy.all(func(b: Array) -> bool: return G.flat(b[0]).distance_to(G.flat(p)) > float(b[1]) + f.length() * 0.5) and clear(xf, f, gap, hearth, green):
				return xf
		r += 0.7
	return Transform3D(Basis.IDENTITY, Vector3.INF)


## Огонь, у которого можно встать лагерем: костёр, очаг или хотя бы сложенные дрова.
static func hearth(at: Vector3, r: float) -> Fire:
	var best: Fire = null
	for f in G.fires.list:
		if f.folk or f.host or f.boxed() or not f.kind in ["campfire", "hearth", "pile"]:
			continue
		var d := f.global_position.distance_to(at)
		if d < r and (best == null or d < best.global_position.distance_to(at)):
			best = f
	return best


## Где под крышей шалашей игрока ещё лягут люди: места лежанок поперёк перекладины.
static func bunks(at: Vector3, r: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var all: Array[Build.Piece] = []
	for id in G.build.structure.near(at, r):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk == 0:
			all.append(p)
	for q in all:
		if q.data.get("camp", "") != "ridge" or Camp.hut(q) == Vector3.INF:
			continue
		var x := (q.xf.basis.orthonormalized().x * Vector3(1, 0, 1)).normalized()
		var n := maxi(1, floori((q.size.x - 0.3) / BED))
		for i in n:
			var c := q.xf * Vector3((i - (n - 1) * 0.5) * BED, 0, 0)
			var y := G.world.surface(c.x, c.z, c.y)
			if c.y - y < HEAD:
				continue
			c.y = y + 0.07
			if all.any(func(o: Build.Piece) -> bool: return (o.fix in ["bed", "sling"] or o.item == "rug") and G.flat(o.xf.origin).distance_to(G.flat(c)) < BED * 0.8):
				continue
			out.append(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), c))
	return out
