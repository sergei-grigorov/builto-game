class_name Slip
## Стапель: судно строят на берегу над полозьями - брёвнами, уложенными по склону к воде. Держат его подпорки.
## Выбил последнюю - корпус садится на полозья и сам съезжает в воду.

const LIMIT := 60000

static var _look := {"id": -1, "t": 0, "d": {}}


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
		if p == null or p.folk > 0 or p.data.has("poly"):
			continue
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
			if q.x > box.position.x - 0.2 and q.x < box.end.x + 0.2 and q.z > box.position.z - 0.2 and q.z < box.end.z + 0.2 and q.y < box.position.y + 0.3 and q.y > box.position.y - 2.5:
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
		return Lang.t("Подпорка: выбьешь - судно пойдёт в воду") if n <= 2 else Lang.t("Подпорка: держит судно, всего их %d") % n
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
		if not G.build.parts.has(id):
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
