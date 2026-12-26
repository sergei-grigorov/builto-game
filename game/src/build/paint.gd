class_name Paint
## Краски, какими и правда красили корабли: охра и солома, олива, сурик, сажа и зола, известь. Трава даёт жёлтые, оливковые
## и рыжие, зола с углём и земля - чёрные, серые и бурые. Красить можно деталь целиком или каждую её доску отдельно.

static var GROUPS: Array = Lang.deep([
	["Трава, листья и цветы", ["fiber", "herb", "leaves", "flower_yellow", "flower_white", "flower_pink", "flower_violet", "berries"], [
		["f0d48a", "соломенная"], ["e6b84a", "охра"], ["c98a2e", "тёмная охра"], ["a3a05a", "светлая олива"], ["7a8045", "олива"], ["56603a", "тёмная олива"], ["d07a48", "рыжая"], ["b9502f", "красно-рыжая"], ["8a3626", "сурик"]]],
	["Зола и уголь", ["ash", "charcoal", "coal"], [["b4b0a8", "светло-серая"], ["85827d", "серая"], ["55534f", "тёмно-серая"], ["2b292b", "чёрная"]]],
	["Земля, глина и ил", ["dirt", "clay", "mud"], [["9a6a48", "глинистая"], ["6e4e38", "бурая"], ["45362c", "чёрно-бурая"], ["6f6b62", "землисто-серая"]]],
	["Известь", ["lime"], [["f2ecdf", "белая"]]],
])
const DROP := 40  # сколько частей покроет одна мера краски
static var PART: Dictionary = Lang.deep({"floor": "доска настила", "rim": "обвязка", "knee": "кронштейн", "post": "столбик", "hand": "поручень", "leg": "ножка перил", "arch": "арка", "rope": "канат", "carve": "резьба", "frame": "окантовка", "lid": "крышка", "door": "доска двери", "bar": "петли", "row": "доска", "board": "доска", "rail": "брус", "wall": "доска стены", "glass": "стекло", "sash": "рама окна", "frieze": "фриз", "cornice": "карниз", "roof": "доска крыши", "dome": "крыша башни", "corbel": "кронштейн башни", "rib": "ребро", "ball": "шарик", "belt": "поясок", "ceil": "доска потолка", "ladder": "трап", "cloth": "полотнище", "stripe": "полоса", "gilt": "позолота"})

static var _avg: Dictionary = {}


static func name_of(c: Color) -> String:
	var best := ""
	var bd := 1e9
	for g: Array in GROUPS:
		for q: Array in g[2]:
			var o := Color(str(q[0]))
			var d := Vector3(c.r - o.r, c.g - o.g, c.b - o.b).length()
			if d < bd:
				bd = d
				best = q[1]
	return best


## Множитель к рисунку дерева или камня, чтобы вышел нужный цвет.
static func tint(p: Build.Piece, mesh: String) -> Color:
	if not p.data.has("paint") or mesh.begins_with("p_awn"):  # у навеса полосы уже в модели
		return Color.WHITE
	return over(Color(str(p.data.paint)), G.mesh(mesh.trim_prefix("~")), mesh)


## Запомнить средний цвет модели: краска кладётся относительно него.
static func learn(key: String, colors: Variant) -> void:
	if _avg.has(key):
		return
	var s := Vector3.ZERO
	var n := 0
	if colors is PackedColorArray:
		for i in range(0, (colors as PackedColorArray).size(), 3):
			s += Vector3(colors[i].r, colors[i].g, colors[i].b)
			n += 1
	_avg[key] = s / n if n > 0 else Vector3.ONE * 0.7


static func over(c: Color, m: Mesh, key: String) -> Color:
	if m == null:
		return c
	if not _avg.has(key):
		learn(key, m.surface_get_arrays(0)[Mesh.ARRAY_COLOR])
	var g: Vector3 = _avg[key]
	return Color(clampf(c.r / maxf(g.x, 0.12), 0.05, 4.0), clampf(c.g / maxf(g.y, 0.12), 0.05, 4.0), clampf(c.b / maxf(g.z, 0.12), 0.05, 4.0))


## Окрасить деталь или смыть краску (c пусто).
static func put(q: Build.Piece, c: String) -> bool:
	var p: Build.Piece = q.v._real(q) if q.v else q
	if p == null or str(p.data.get("paint", "")) == c and not p.data.has("paints"):
		return false
	if p.data.has("lot"):
		G.folk.quarter.hurt(p.data.lot)
	p.data.erase("paints")
	if c == "":
		p.data.erase("paint")
	else:
		p.data.paint = c
	_fresh(q, p)
	return true


## Окрасить только эти части детали.
static func dab(q: Build.Piece, keys: Array, c: String) -> int:
	var p: Build.Piece = q.v._real(q) if q.v else q
	if p == null:
		return 0
	var set: Dictionary = (p.data.get("paints", {}) as Dictionary).duplicate()
	var n := 0
	for k: String in keys:
		if str(set.get(k, "")) != c:
			set[k] = c
			n += 1
	if n > 0:
		p.data.paints = set
		_fresh(q, p)
	return n


## Части детали и та, на которую смотрят.
static func parts(q: Build.Piece, at: Vector3) -> Dictionary:
	if not Shaped.of(q.data):
		return {}
	var p: Build.Piece = q.v._real(q) if q.v else q
	if p == null:
		return {}
	var s: Shaped.Soup = p.view if p.data.form != "port" else Shaped.soup(p.item, p.size, p.data)  # у люка на судне крышка отдельно, а красят её вместе
	if s == null:
		s = Shaped.soup(p.item, p.size, p.data, p.v != null)
		p.view = s
	var all := s.parts()
	if all.size() < 2:
		return {}
	var o := q.xf.affine_inverse() * at
	var best := ""
	var bd := 1e9
	for e: Dictionary in all:
		for b: AABB in e.boxes:
			var d := o.distance_to(o.clamp(b.position, b.end)) + b.size.length() * 0.004
			if d < bd:
				bd = d
				best = e.k
	var kind := best.get_slice(":", 0)
	var like := []
	for e: Dictionary in all:
		if str(e.k).get_slice(":", 0) == kind:
			like.append(e.k)
	return {"k": best, "kind": kind, "like": like, "all": all.size()}


static func _fresh(q: Build.Piece, p: Build.Piece) -> void:
	if Shaped.of(p.data):
		p.data.ver = int(p.data.get("ver", 0)) + 1
		p.view = null
		p.away = null
	if p.node is Machine:
		(p.node as Machine).repaint()
	if q.v:
		q.v._dirty = true
	elif p.node and p.data.has("poly"):
		(p.node as Fitted).tone()
	else:
		G.build.touch_region(p)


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
		a.label = Lang.t("На кисти нет краски: разведи её")
		return
	var c: String = h.c
	var left := int(h.get("x", 0))
	a.label = Lang.t("%s\nКраска %s, хватит на %d") % [Items.title(q.item), name_of(Color(c)), left]
	var spend := func(n: int) -> void:
		if q.v and q.v.folk != "":
			# Чужое судно без спроса не красят.
			G.folk.culprit.broke(q.v, false)
			G.folk.gossip.spoil(q.xf.origin, "break", 2, {"parts": n, "cost": 0.5 * n})
		h.x = int(h.x) - n
		if h.x <= 0:
			h.erase("c")
			h.erase("x")
			G.say(Lang.t("Краска на кисти кончилась"))
		b.touch()
		G.snd.at("pour1", q.xf.origin, -8.0, 0.0, 0.2)
		Fx.burst(a.hit.get("position", q.xf.origin), Color(c), 6, 1.2, 0.03)
		G.hud.tips.did("paint")
	var use := func(list: Array[Build.Piece]) -> void:
		var n := 0
		for p in list:
			if p and n < int(h.x) and put(p, c):
				n += 1
		if n > 0:
			spend.call(n)
	var e := parts(q, a.hit.get("position", q.xf.origin))
	if not e.is_empty():
		var who: String = PART.get(e.kind, Lang.t("часть"))
		a.label += Lang.t("\nСмотришь на часть: %s") % who
		var part := func(keys: Array) -> void:
			var n := mini(dab(q, keys.slice(0, maxi(1, int(h.x))), c), int(h.x))
			if n > 0:
				spend.call(n)
		a.list.append(Acts.act(Lang.t("Красить: %s") % who, "brush", "put", 0.25, func() -> void: part.call([e.k]), true))
		if (e.like as Array).size() > 1:
			a.list.append(Acts.act(Lang.t("Все такие, %d шт.") % (e.like as Array).size(), "brush", "put", 0.7, func() -> void: part.call(e.like)))
	a.list.append(Acts.act(Lang.t("Покрасить") if e.is_empty() else Lang.t("Красить целиком"), "brush", "put", 0.35, func() -> void: use.call([q] as Array[Build.Piece]), e.is_empty()))
	a.list.append(Acts.act(Lang.t("Красить ряд") if q.data.has("keel") else Lang.t("Красить вокруг"), "brush", "put", 0.9, func() -> void: use.call(same(q))))
