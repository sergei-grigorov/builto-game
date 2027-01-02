class_name Slip
## Стапель: судно строят на берегу над полозьями - брёвнами, уложенными по склону к воде. Держат его подпорки.
## Выбил последнюю - корпус садится на полозья и сам съезжает в воду.

const LIMIT := 60000

static var _look := {"id": -1, "t": 0, "d": {}}


## Весь стапель, которому принадлежит секция: {top, low - концы, dir - вниз к воде, len, dry - сколько от верха до воды}.
static func line(p: Build.Piece) -> Dictionary:
	var x := (p.xf.basis.x * Vector3(1, 0, 1)).normalized()
	var all: Array[Build.Piece] = [p]
	var i := 0
	while i < all.size():
		for id in G.build.structure.near(all[i].xf.origin, p.size.x + 0.6):
			var q: Build.Piece = G.build.parts.get(id)
			if q and not q in all and q.data.get("form", "") == "slipway" and absf((q.xf.basis.x * Vector3(1, 0, 1)).normalized().dot(x)) > 0.94:
				var d := (q.xf.origin - all[i].xf.origin) * Vector3(1, 0, 1)
				if absf(q.size.z - p.size.z) < 0.3 and d.length() < p.size.x + 0.5 and absf(d.dot(x)) > d.length() * 0.9:
					all.append(q)
		i += 1
	var a := Vector3.INF
	var b := Vector3.INF
	for q in all:
		for s: float in [-0.5, 0.5]:
			var e := q.xf * Vector3(q.size.x * s, 0, 0)
			if a == Vector3.INF or (e - a).dot(x) < 0.0:
				a = e
			if b == Vector3.INF or (e - b).dot(x) > 0.0:
				b = e
	var top := a if a.y >= b.y else b
	var low := b if a.y >= b.y else a
	var dir := ((low - top) * Vector3(1, 0, 1)).normalized()
	var l := G.flat(low - top).length()
	var dry := 0.0
	while dry < l:
		var q := top + dir * dry
		var w := G.world.water_level(q.x, q.z)
		if w > -900.0 and w > G.world.top(q.x, q.z) + 0.1:
			break
		dry += 0.5
	return {"top": top, "low": low, "dir": dir, "len": l, "dry": minf(dry, l), "step": p.size.x, "wide": p.size.z, "ids": all.map(func(q: Build.Piece) -> int: return q.id)}


# --- годится ли место


static var anywhere := false  # проверкам корпусов вода не нужна: см. tests/auto.gd
static var _spot := {}  # последний ответ для призрака: он спрашивает каждый кадр


## Как отсюда по направлению d до воды, где поплывёт судно длиной l: {bad, rank, edge - до берега}. lim - дальше берег не ищут.
static func way(at: Vector3, d: Vector3, l: float, lim: float, draw := 0.0) -> Dictionary:
	var need := Fittings.deep_for(l)
	var g := Fittings.slip_for(l)
	var edge := -1.0
	var r := 0.0
	while r < lim:
		if _deep(at + d * r) > 0.3:
			edge = r
			break
		r += 1.5
	if edge < 0.0:
		return {"bad": Lang.t("Далеко от воды: киль закладывают у берега"), "rank": 0}
	while _deep(at + d * r) < need:
		if r > edge + 60.0 + l or r > edge + 3.0 and _deep(at + d * r) <= 0.0:
			return {"bad": Lang.t("Здесь мелко для такого судна"), "rank": 1}
		r += 1.5
	# Малое судно спускают без полозьев, на руках, а так далеко по отмели его не докатить.
	if l <= Vehicle.BOAT and r - edge > Vehicle.HAUL - 16.0:
		return {"bad": Lang.t("Здесь мелко для такого судна"), "rank": 1}
	# Дальше ему надо отойти от берега туда, где хватит глубины и под грузом, и развернуться.
	var full := Fittings.full_for(l, draw)
	var off := r
	while _deep(at + d * r) < full:
		if r > off + 130.0 or _deep(at + d * r) <= 0.3:
			return {"bad": Lang.t("Здесь мелко для такого судна"), "rank": 1}
		r += 3.0
	need = full
	# Берег под корпусом сухой весь, а не только у верхнего конца.
	var b := edge - 3.0
	while b > edge - l - 1.0:
		if _deep(at + d * b) > 0.05:
			return {"bad": Lang.t("Здесь тесно: такому судну не развернуться"), "rank": 2}
		b -= 3.0
	var c := at + d * (r + l * 0.6)
	var tight := 0 if _deep(c) >= need else 2
	for i in 8:
		var e := Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0))
		tight += 1 if _deep(c + e * l * 0.55) < need * 0.8 else 0
	if tight > 2:
		return {"bad": Lang.t("Здесь тесно: такому судну не развернуться"), "rank": 2}
	# Корпус стоит на берегу ровно: на крутом откосе корма повисла бы на высоте дома.
	var up := at + d * (edge - l)
	var sea := at + d * (edge + 1.5)
	var drop := maxf(0.0, G.world.top(up.x, up.z) - G.world.water_level(sea.x, sea.z)) if G.world.water_level(up.x, up.z) < -900.0 else 9.0
	if drop > 2.2 + l * 0.06:
		return {"bad": Lang.t("Берег для такого судна крут"), "rank": 2}
	r = minf(4.0, edge)
	while r < edge:
		var p := at + d * r
		p.y = G.world.top(p.x, p.z)
		for id in G.build.structure.near(p + Vector3(0, 0.8, 0), (Fittings.SLIPS[g].size as Vector3).z * 0.6):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.data.get("form", "") == "slipway" and Fittings.slip_of(q.size.z) != g and l > Vehicle.BOAT:
				return {"bad": Lang.t("Здесь лежит стапель другого размера"), "rank": 3}
			if q and not q.data.get("form", "") in ["slipway", "keel"] and not q.data.has("keel") and not q.data.has("scaf"):
				return {"bad": Lang.t("Путь к воде загораживает постройка"), "rank": 3}
		r += 2.0
	return {"bad": "", "rank": 4, "edge": edge, "cost": edge + drop * 18.0 + (off - edge)}  # длинная отмель - лишние секции


## Сколько здесь воды. Меньше нуля - суша.
static func _deep(p: Vector3) -> float:
	var w := G.world.water_level(p.x, p.z)
	return w - G.world.top(p.x, p.z) if w > -900.0 else -1.0


## Годится ли место c под киль длиной l: от его края до воды не дальше полутора длин. {bad, dir, edge}.
static func site(c: Vector3, l: float) -> Dictionary:
	if anywhere:
		return {"bad": "", "dir": Vector3.ZERO, "edge": 0.0}
	var key := [Vector2i(roundi(c.x * 0.5), roundi(c.z * 0.5)), roundi(l * 2.0)]
	var now := Time.get_ticks_msec()
	if not _spot.is_empty() and (_spot.key == key and now < int(_spot.t) + 4000 or _spot.key[1] == key[1] and now < int(_spot.t) + 200):
		return _spot.out
	var out := look(c, l, l * 0.5 + maxf(l * 1.5, 12.0))
	_spot = {"key": key, "t": now, "out": out}
	return out


## Ближайший годный берег вокруг c не дальше lim.
static func look(c: Vector3, l: float, lim: float, draw := 0.0) -> Dictionary:
	var best := {"bad": Lang.t("Далеко от воды: киль закладывают у берега"), "rank": -1, "edge": 1e9, "cost": 1e9, "dir": Vector3.ZERO}
	for i in 32:
		var d := Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0))
		var ok: bool = best.bad == ""
		var q := way(c, d, l, minf(lim, float(best.cost)) if ok else lim, draw)
		if int(q.rank) > int(best.rank) or q.bad == "" and float(q.cost) < float(best.cost):
			best = {"bad": q.bad, "rank": q.rank, "edge": q.get("edge", 1e9), "cost": q.get("cost", 1e9), "dir": d}
	return best


## Поблизости такому судну места нет: ищут вдоль дальних берегов, круг за кругом. {bad, dir, edge, c - откуда мерили}.
static func seek(c: Vector3, l: float, lim: float, draw := 0.0) -> Dictionary:
	var best := look(c, l, 150.0 + l * 6.0, draw)
	best.c = c
	var r := 120.0
	while best.bad != "" and r < lim:
		var n := ceili(TAU * r / 110.0)
		for i in n:
			var p := c + Vector3(cos(i * TAU / n), 0, sin(i * TAU / n)) * r
			if _deep(p) > 0.0:
				continue
			# Сперва дёшево: есть ли рядом хоть какая-то вода и глубокое место за ней.
			var near := false
			for k in 8:
				var e := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
				near = near or _deep(p + e * 60.0) > 0.3 and _deep(p + e * (120.0 + l)) > 2.0
			if not near:
				continue
			var q := look(p, l, 75.0, draw)
			if q.bad == "" and (best.bad != "" or float(q.cost) < float(best.cost)):
				best = q
				best.c = p
		r += 90.0
	return best


## Ближайший стапель игрока.
static func close(p: Vector3, r: float) -> Dictionary:
	var best: Build.Piece = null
	for id in G.build.structure.near(p, r):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.folk == 0 and q.data.get("form", "") == "slipway" and (best == null or q.xf.origin.distance_to(p) < best.xf.origin.distance_to(p)):
			best = q
	return line(best) if best else {}


## Крайняя секция стапеля, который тянут от места at по направлению d: от неё и кладут дальше. null - ничего ещё не лежит.
static func tail(at: Vector3, d: Vector3, g: int) -> Build.Piece:
	var step := (Fittings.SLIPS[g].size as Vector3).x
	var out: Build.Piece = null
	var c := at
	var far := -step
	while true:
		var next: Build.Piece = null
		for id in G.build.structure.near(c, step * 0.7):
			var q: Build.Piece = G.build.parts.get(id)
			if q == null or q.folk != 0 or q.data.get("form", "") != "slipway" or Fittings.slip_of(q.size.z) != g:
				continue
			var v := (q.xf.origin - at) * Vector3(1, 0, 1)
			if absf(v.dot(d.cross(Vector3.UP))) < 1.2 and v.dot(d) > far + 0.2:
				far = v.dot(d)
				next = q
		if next == null:
			return out
		out = next
		c = next.xf.origin + d * step * 0.5
	return out


## Где на стапеле середина судна такой длины: целиком на полозьях, у верхнего конца, чтобы корма не висела над водой.
static func berth(d: Dictionary, l: float) -> Vector3:
	return (d.top as Vector3) + (d.dir as Vector3) * (l * 0.5 + 0.4 if float(d.len) > l + 0.8 else float(d.len) * 0.5)


## Годится ли стапель под киль длиной l. Больше, чем рассчитан, - нельзя, меньше - можно. Пусто - годится.
static func fits(d: Dictionary, l: float) -> String:
	if Fittings.slip_of(float(d.wide)) < Fittings.slip_for(l):
		return Lang.t("Стапель узок: он под судно до %d м, а киль %s м") % [int(Fittings.SLIPS[Fittings.slip_of(float(d.wide))].l), G.fmt(l)]
	if short(d, l) > 0:
		return Lang.t("Стапель короток: нужен %s м на берегу, лежит %s") % [G.fmt(l + 0.5), G.fmt(d.dry)]
	return ""


## Сколько секций добавить вверх по берегу, чтобы судно встало на сушу целиком.
static func short(d: Dictionary, l: float) -> int:
	return maxi(0, ceili((l + 0.4 - float(d.dry)) / float(d.get("step", Fittings.SLIP.x)) - 0.2))


## Полоз: длинное бревно или брус на земле, заметно наклонённое.
static func rail(p: Build.Piece) -> bool:
	if p.data.get("form", "") == "slipway":
		return absf(p.xf.basis.x.y) > 0.03
	return p.fix == "" and p.size.x > 1.4 and maxf(p.size.y, p.size.z) < 0.6 and absf(p.xf.basis.x.y) > 0.04 and absf(p.xf.basis.x.y) < 0.62 and G.build._grounded(p)


## Разобрать всё, что срослось с деталью: корпус, полозья и подпорки, которые его касаются.
static func survey(id: int) -> Dictionary:
	var b := G.build
	var ids := b.structure.cluster(id, LIMIT)
	if ids.size() >= LIMIT:
		return {}
	var hull := {}
	var rails: Array[int] = []
	var props: Array[int] = []
	var ship := false
	var ribs := 0
	var keel := false
	for i in ids:
		var p: Build.Piece = b.parts.get(i)
		if p == null or p.folk > 0 or p.data.has("poly") or p.data.has("scaf"):
			continue  # леса - не корпус, не подпорка и не полоз
		if Shaped.of(p.data) and p.data.form != "slipway":
			hull[i] = true
			keel = keel or p.data.form == "keel"
			ribs += 1 if p.data.form == "rib" else 0
		elif rail(p):
			rails.append(i)
		elif b._grounded(p):
			props.append(i)
		else:
			hull[i] = true
			ship = ship or p.fix == "helm"
	# Спустить можно и недостроенное: хватит киля с тремя шпангоутами, остальное - на плаву.
	if not ship and not (keel and ribs >= 3):
		return {}
	var touch := func(i: int) -> bool:
		for q in b.structure.neighbors(i):
			if hull.has(q):
				return true
		return false
	return {"hull": hull, "rails": _under(hull, rails), "props": props.filter(touch)}


## Полозья под корпусом. Корпус стоит на подпорках ровно, а полозья лежат по склону, поэтому касаться они не обязаны.
static func _under(hull: Dictionary, sure: Array[int]) -> Array[int]:
	var b := G.build
	var box := AABB()
	for i: int in hull:
		var p: Build.Piece = b.parts[i]
		if box.size == Vector3.ZERO:
			box = AABB(p.xf.origin, Vector3.ONE * 0.01)
		box = box.expand(p.xf * Vector3(p.size.x * 0.5, 0, 0)).expand(p.xf * Vector3(-p.size.x * 0.5, 0, 0))
	var out: Array[int] = []
	for i in b.structure.near(box.get_center(), box.size.length() * 0.5 + 2.0):
		var p: Build.Piece = b.parts.get(i)
		if p == null or hull.has(i) or not (i in sure or rail(p)):
			continue
		for x: float in [-0.45, 0.0, 0.45]:
			var q := p.xf * Vector3(p.size.x * x, 0, 0)
			if q.x > box.position.x - 0.2 and q.x < box.end.x + 0.2 and q.z > box.position.z - 0.2 and q.z < box.end.z + 0.2 and q.y < box.position.y + 0.3 and q.y > box.position.y - 2.5 - box.get_longest_axis_size() * 0.1:
				out.append(i)
				break
	return out


## Что сказать, глядя на подпорку. Считать сросшееся недёшево, поэтому ответ живёт полсекунды.
static func hint(p: Build.Piece) -> String:
	if p.v or p.id < 0:
		return ""
	var now := Time.get_ticks_msec()
	if _look.id != p.id or now > int(_look.t):
		_look = {"id": p.id, "t": now + 500, "d": survey(p.id)}
	var d: Dictionary = _look.d
	if d.is_empty() or (d.rails as Array).is_empty():
		return ""
	if p.id in d.props:
		var n: int = (d.props as Array).size()
		var woods := Lang.t(". Спуску мешают леса: вели их разобрать") if (d.hull as Dictionary).keys().any(func(i: int) -> bool: return G.build.parts.has(i) and (G.build.parts[i] as Build.Piece).item == "keel" and not Scaffold.blocking(Yard.ship_of(G.build.parts[i])).is_empty()) else ""
		return (Lang.t("Подпорка: выбьешь - судно пойдёт в воду") if n <= 2 else Lang.t("Подпорка: держит судно, всего их %d") % n) + woods
	if p.id in d.rails:
		return Lang.t("Полоз стапеля. Подпорок осталось: %d") % (d.props as Array).size()
	return ""


## Удержат ли корпус оставшиеся подпорки: одной мало, а две и больше должны стоять по обе стороны от середины веса.
static func _holds(d: Dictionary) -> bool:
	var props: Array = d.props
	if props.size() < 2:
		return false
	var c := Vector3.ZERO
	var m := 0.0
	for i: int in d.hull:
		var p: Build.Piece = G.build.parts[i]
		var w := G.build._props(p).x
		c += p.xf.origin * w
		m += w
	c /= maxf(m, 0.01)
	var gaps: Array[float] = []
	for i: int in props:
		var v := G.flat((G.build.parts[i] as Build.Piece).xf.origin - c)
		if v.length() < 0.4:
			return true
		gaps.append(v.angle())
	gaps.sort()
	var worst := gaps[0] + TAU - gaps[-1]
	for i in range(1, gaps.size()):
		worst = maxf(worst, gaps[i] - gaps[i - 1])
	return worst < PI + 0.5


## Вызывается, когда из построек что-то выбили: near - соседи пропавшей детали.
static func released(near: PackedInt32Array) -> bool:
	for id in near:
		# Ни корпусом, ни полозом, ни подпоркой деревенская стена не бывает: в пожар за каждой её доской перебирали весь сросшийся квартал.
		if not G.build.parts.has(id) or (G.build.parts[id] as Build.Piece).folk > 0:
			continue
		var d := survey(id)
		if d.is_empty() or (d.rails as Array).is_empty() or _holds(d):
			continue
		for i: int in d.props:
			G.build.knock(i)  # оставшуюся сносит само судно
		var use: Array[int] = []
		for i: int in d.hull:
			use.append(i)
		var v := Vehicle.from_pieces(use, null)
		if v == null:
			return false
		var down := Vector3.ZERO
		for i: int in d.rails:
			var x: Vector3 = (G.build.parts[i] as Build.Piece).xf.basis.x
			down += x if x.y < 0.0 else -x
		v.slide(down.normalized())
		G.folk.saw_ship(v)
		G.snd.any("creak", 3, v.global_position, 5.0)
		G.snd.at("crack", v.global_position, 2.0)
		G.say(Lang.t("Подпорок больше нет: судно пошло на воду. Отойди с дороги!"), "ok")
		G.hud.tips.did("launch")
		G.game.taught("ship", "helm", v.global_position)
		return true
	return false
