class_name Paint
## Краски: пигменты растирают и смешивают прямо на кисти. Цвет задают сами вещества: цветы, глина, листья, уголь, руда.

const SOURCE: Dictionary = {
	"flower_white": "f4f1ea", "lime": "f7f4ec", "flower_yellow": "f2c12e", "sulfur": "ecd93a", "flower_pink": "e8688c", "berries": "b3243c", "clay": "c0603a",
	"ore_iron": "8f3d26", "flower_violet": "5a5fd0", "crystal": "8a5ad8", "ore_copper": "2f9c86", "herb": "5d9a34", "fiber": "8fae4a", "mud": "6b4d33", "charcoal": "2c2a2e", "coal": "232327", "ash": "9a9894"}
const NAMES: Array = [["f4f1ea", "белая"], ["9a9894", "серая"], ["2c2a2e", "чёрная"], ["6b4d33", "коричневая"], ["b3243c", "красная"], ["d9702c", "оранжевая"], ["f2c12e", "жёлтая"], ["5d9a34", "зелёная"], ["2f9c86", "бирюзовая"], ["3d6fc8", "синяя"], ["6a48b8", "фиолетовая"], ["e8688c", "розовая"], ["c9ad7a", "песочная"]]
const DROP := 14  # деталей на одну меру краски

static var _avg: Dictionary = {}


static func name_of(c: Color) -> String:
	var best := ""
	var bd := 1e9
	for q: Array in NAMES:
		var o := Color(str(q[0]))
		var d := Vector3(c.r - o.r, c.g - o.g, c.b - o.b).length()
		if d < bd:
			bd = d
			best = q[1]
	return best


## Смесь как у настоящих красок: жёлтая с синей даёт зелёную, а не серую. drops - названия веществ с повторами.
static func mix(drops: Array) -> Color:
	if drops.is_empty():
		return Color.WHITE
	var lo := Vector3.ZERO
	var mid := Vector3.ZERO
	for id: String in drops:
		var c := Color(str(SOURCE[id]))
		var v := Vector3(c.r, c.g, c.b)
		mid += v
		lo += Vector3(log(maxf(v.x, 0.03)), log(maxf(v.y, 0.03)), log(maxf(v.z, 0.03)))
	mid /= drops.size()
	lo /= drops.size()
	var g := Vector3(exp(lo.x), exp(lo.y), exp(lo.z)).lerp(mid, 0.35)
	return Color(g.x, g.y, g.z)


## Множитель к рисунку дерева или камня, чтобы вышел нужный цвет.
static func tint(p: Build.Piece, mesh: String) -> Color:
	if not p.data.has("paint"):
		return Color.WHITE
	return over(Color(str(p.data.paint)), G.mesh(mesh.trim_prefix("~")), mesh)


static func over(c: Color, m: Mesh, key: String) -> Color:
	if m == null:
		return c
	if not _avg.has(key):
		var a: Variant = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var s := Vector3.ZERO
		var n := 0
		if a is PackedColorArray:
			for i in range(0, (a as PackedColorArray).size(), 3):
				s += Vector3(a[i].r, a[i].g, a[i].b)
				n += 1
		_avg[key] = s / n if n > 0 else Vector3.ONE * 0.7
	var g: Vector3 = _avg[key]
	return Color(clampf(c.r / maxf(g.x, 0.12), 0.05, 4.0), clampf(c.g / maxf(g.y, 0.12), 0.05, 4.0), clampf(c.b / maxf(g.z, 0.12), 0.05, 4.0))


## Окрасить деталь или смыть краску (c пусто).
static func put(q: Build.Piece, c: String) -> bool:
	var p: Build.Piece = q.v._real(q) if q.v else q
	if p == null or str(p.data.get("paint", "")) == c:
		return false
	if c == "":
		p.data.erase("paint")
	else:
		p.data.paint = c
	if Shaped.of(p.data):
		p.data.ver = int(p.data.get("ver", 0)) + 1
		p.view = null
	if q.v:
		q.v._dirty = true
	elif p.node and p.data.has("poly"):
		(p.node as Fitted).tone()
	else:
		G.build.touch_region(p)
	return true


## Что закрасится одним заходом: пояс обшивки, пролёт палубы или такие же детали вокруг.
static func same(q: Build.Piece) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	var real: Build.Piece = q.v._real(q) if q.v else q
	var form: String = q.data.get("form", "")
	if q.data.has("keel") and form != "":
		var s := Yard.ship_of(q)
		if s:
			for p in s.skins + s.inner + s.trims + s.decks + s.ribs + s.bulks:
				if p.data.form != form:
					continue
				if form in ["skin", "inner", "trim"] and (int(p.data.row) != int(q.data.row) or int(p.data.side) != int(q.data.side)):
					continue
				if form == "deck" and (absf(float(p.data.y) - float(q.data.y)) > 0.1 or absf(float(p.data.at[0]) - float(q.data.at[0])) > 0.1):
					continue
				out.append(q.v.piece_at(q.v.shape_owner_get_shape_index(p.owner_id, 0)) if q.v else p)
			return out
	if q.v:
		for p in q.v.parts:
			if p.item == real.item and p.owner_id >= 0 and p.xf.origin.distance_to(real.xf.origin) < 2.2:
				out.append(q.v.piece_at(q.v.shape_owner_get_shape_index(p.owner_id, 0)))
	else:
		for id in G.build.structure.near(q.xf.origin, 2.2):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.item == q.item:
				out.append(p)
	return out


## Кнопки кисти, когда смотрят на деталь.
static func options(a: Acts, q: Build.Piece) -> void:
	var b := G.player.bag
	var h := b.hand()
	if not h.has("c"):
		a.label = "На кисти нет краски: разведи её"
		return
	var c: String = h.c
	var left := int(h.get("x", 0))
	a.label = "%s\nКраска %s, хватит на %d" % [Items.title(q.item), name_of(Color(c)), left]
	var use := func(list: Array[Build.Piece]) -> void:
		var n := 0
		for p in list:
			if p and n < int(h.x) and put(p, c):
				n += 1
		if n == 0:
			return
		h.x = int(h.x) - n
		if h.x <= 0:
			h.erase("c")
			h.erase("x")
			G.say("Краска на кисти кончилась")
		b.touch()
		G.snd.at("pour1", q.xf.origin, -8.0, 0.0, 0.2)
		Fx.burst(a.hit.get("position", q.xf.origin), Color(c), 6, 1.2, 0.03)
		G.hud.tips.did("paint")
	a.list.append(Acts.act("Покрасить", "brush", "put", 0.35, func() -> void: use.call([q] as Array[Build.Piece]), true))
	a.list.append(Acts.act("Красить ряд" if q.data.has("keel") else "Красить вокруг", "brush", "put", 0.9, func() -> void: use.call(same(q))))
