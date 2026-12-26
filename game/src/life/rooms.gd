class_name Rooms
## Обстановка комнаты по её назначению, укладу и достатку. Вещи встают по стенам так, чтобы от двери до каждой оставался проход, окна и
## двери не заслонены, а у соседей всё стояло по-разному. Возвращает детали в осях дома, как Blueprint. Огонь ставит тот, кто строит дом.
## Как было на самом деле: печь избы - у входа, стол - в дальнем углу наискось от неё, лавки вдоль стен; у каменного дома - очаг с кожухом
## у стены, в глинобитном - угловой; на сваях спят на циновках и едят за низким столом. Отступления - в docs/architecture.md.

const Grid := Furnish.Grid
const WALK := Furnish.WALK
## Каким огнём греются: уклад -> [огонь, чем обложен].
const HEAT: Dictionary = {"wood": ["stove", ""], "stone": ["hearth", "mantel"], "town": ["hearth", "mantel1"], "adobe": ["hearth", "corner"], "stilt": ["hearth", "tray"]}
const FLUE := 4.6  # на какой высоте над полом дым выходит наружу

static var _made: Dictionary = {}
static var _lock := Mutex.new()  # чертят и в рабочем потоке


## room - {c - середина пола, half - полуразмеры внутри, door - порог, hatch - середина лаза, use, high, holes: [[x, z, ширина, низ, верх]],
## cold - без огня, busy: [Rect2] - уже занятое, keep: [Vector3] - ещё двери (балкон, галерея), start - откуда входят, если не через дверь}.
static func fit(room: Dictionary, style: String, rich: int, no: int, th := 0.32) -> Array:
	var p := _plan(room, style, rich, no)
	var out: Array = (p.out as Array).duplicate(true)
	var f: Dictionary = p.fire
	if not f.is_empty():
		out.append([f.kind, f.t, Vector3(1.0, 0.9, 1.0), {"room": 1, "fire": f.flue}])
	return out


## Затопить очаг чертежа. Старый на том же месте остаётся как был.
static func kindle(kind: String, x: Transform3D, data: Dictionary) -> Fire:
	for f: Fire in G.fires.list:
		if f.folk and f.global_position.distance_to(x.origin) < 0.5:
			return f
	var f := G.fires.make(x.origin, kind, x.basis.get_euler().y)
	f.folk = data.get("folk", 0) > 0
	f.flue = float(data.fire)
	f.fuel = 300.0
	f.rebuild()
	return f


## Чем топят в этой комнате: {kind, t, flue} или пусто.
static func fire(room: Dictionary, style: String, rich: int, no: int) -> Dictionary:
	return _plan(room, style, rich, no).fire


static func _plan(room: Dictionary, style: String, rich: int, no: int) -> Dictionary:
	var key := hash([room, style, rich, no])
	_lock.lock()
	var got: Dictionary = _made.get(key, {})
	_lock.unlock()
	if got.is_empty():
		var p := Plan.new(room, style, clampi(rich, 0, 2), no)
		p.furnish()
		got = {"out": p.out, "fire": p.fire}
		_lock.lock()
		if _made.size() > 200:
			_made.clear()
		_made[key] = got
		_lock.unlock()
	return got


## Какие места комнаты уже заняты этими деталями: то, что поставили до мебели.
static func busy(list: Array, room: Dictionary) -> Array:
	var out := []
	var y: float = (room.c as Vector3).y
	for q: Array in list:
		var o := (q[1] as Transform3D).origin
		var s: Vector3 = q[2]
		var r := Furnish._rect(q[1], s)
		if o.y + s.y * 0.5 > y + 0.12 and o.y - s.y * 0.5 < y + 1.9 and Rect2(Vector2((room.c as Vector3).x, (room.c as Vector3).z) - room.half, (room.half as Vector2) * 2.0).grow(-0.05).intersects(r):
			out.append(r)
	return out


## Окна и двери комнаты - с самих деталей, в holes и keep. Возвращает остальные детали.
static func openings(list: Array, room: Dictionary) -> Array:
	var c: Vector3 = room.c
	var box := Rect2(Vector2(c.x, c.z) - room.half, (room.half as Vector2) * 2.0)
	var holes: Array = room.get("holes", []).duplicate()
	var keep: Array = room.get("keep", []).duplicate()
	var solid := []
	for q: Array in list:
		var o := (q[1] as Transform3D).origin
		var s: Vector3 = q[2]
		if q[0] in ["window", "shutter"]:
			if box.grow(0.55).has_point(Vector2(o.x, o.z)) and absf(o.y - c.y - 1.4) < 1.4:
				holes.append([o.x, o.z, s.x, o.y - s.y * 0.5 - c.y, o.y + s.y * 0.5 - c.y])
		elif q[0] == "door":
			if box.grow(0.55).has_point(Vector2(o.x, o.z)) and absf(o.y - c.y - 1.0) < 0.8 and not (room.has("door") and Vector2(o.x, o.z).distance_to(Vector2(room.door.x, room.door.z)) < 0.6):
				keep.append(Vector3(o.x, c.y, o.z))
		else:
			solid.append(q)
	room.holes = holes
	room.keep = keep
	return solid


## Обставить комнаты готовой коробки: list - её детали (стены, окна, то, что уже стоит), rooms - {c, half, use, high} и вход: door, hatch
## или start. Окна, двери и занятые места берёт с самих деталей; work - рабочие места, которые не загораживают. Возвращает только новое.
static func fill(list: Array, rooms: Array, style: String, rich: int, no: int, work: Array = []) -> Array:
	var out := []
	for i in rooms.size():
		var room: Dictionary = (rooms[i] as Dictionary).duplicate()
		var c: Vector3 = room.c
		var box := Rect2(Vector2(c.x, c.z) - room.half, (room.half as Vector2) * 2.0)
		var solid := openings(list, room)
		room.busy = busy(solid, room) + room.get("busy", [])
		room.spots = work.filter(func(w: Vector3) -> bool: return absf(w.y - c.y) < 1.0 and box.has_point(Vector2(w.x, w.z)))
		out.append_array(fit(room, style, rich, no + i * 7))
	return out


## Комната обычного дома Blueprint.house: w, d - по осям стен, th - их толщина.
static func plain(w: float, d: float, rich: int, th: float, use := "live") -> Dictionary:
	var holes := [[w * 0.5, 0.0, 0.88, 1.0, 1.75]]
	if w > 4.2:
		holes.append([1.35, -d * 0.5, 0.80, 1.0, 1.75])
	if rich > 0:
		holes.append([-w * 0.5, 0.0, 0.88, 1.0, 1.75])
	return {"c": Vector3(0, 0.06, 0), "half": Vector2(w - th, d - th) * 0.5, "door": Vector3(-0.05, 0.06, -d * 0.5), "holes": holes, "use": use, "high": 2.4}


class Plan:
	var room: Dictionary
	var style: String
	var rich: int
	var no: int
	var c: Vector2
	var h: Vector2
	var y: float
	var high: float
	var door: Vector2
	var start: Vector2
	var g := Grid.new()
	var out: Array = []
	var fire: Dictionary = {}
	var rects: Array = []  # [Rect2, верх] - что стоит на полу
	var clear: Array = []  # Rect2 - где не ставят ничего
	var hung: Array = []  # [стена, от, до, низ, верх]
	var hot := Vector2.INF
	var spare := 0  # сколько ещё кроватей ставят раньше стола
	var men := 0  # сколько спальных мест нужно, 0 - сколько выйдет
	var beds: Array = []  # [место, клетки]
	var real := false  # комнату обмерили на месте: занятые клетки уже отмечены

	func _init(room_: Dictionary, style_: String, rich_: int, no_: int) -> void:
		room = room_
		style = style_
		rich = rich_
		no = no_
		c = Vector2((room.c as Vector3).x, (room.c as Vector3).z)
		h = room.half
		y = (room.c as Vector3).y
		high = room.get("high", 2.4)
		men = room.get("men", 0)
		var in_: Vector3 = room.get("start", room.get("door", room.c + Vector3(0, 0, -h.y)))
		door = Vector2(in_.x, in_.z)
		g.nx = maxi(4, roundi(h.x * 2.0 / Furnish.CELL))
		g.nz = maxi(4, roundi(h.y * 2.0 / Furnish.CELL))
		g.d = Vector2(h.x * 2.0 / g.nx, h.y * 2.0 / g.nz)
		g.a = c - h
		g.g.resize(g.nx * g.nz)
		g.g.fill(Furnish.FREE)
		if room.has("grid"):
			real = true
			g = room.grid
		start = door
		var ways := []
		if room.has("door"):
			ways.append(room.door)
		ways.append_array(room.get("keep", []))
		for w: Vector3 in ways:
			# Перед каждой дверью - место для полотна и для того, кто входит.
			var p := Vector2(w.x, w.z)
			var into := _inward(p)
			var m := p + into * 0.72
			var e := Vector2(0.64, 0.75) if absf(into.y) > 0.5 else Vector2(0.75, 0.64)
			clear.append(Rect2(m - e, e * 2.0))
			if p.distance_to(door) < 0.1:
				start = p + into * 0.45
		if room.has("hatch"):
			var q: Vector2 = room.hatch
			clear.append(Rect2(q - Vector2(0.62, 0.70), Vector2(1.24, 1.40)))
			var to := (c - q).normalized()
			clear.append(Rect2(q + to * 0.95 - Vector2(0.45, 0.45), Vector2(0.9, 0.9)))
			if not room.has("door"):
				start = q + to * 0.95
				door = q
		for w: Vector3 in room.get("spots", []):
			clear.append(Rect2(Vector2(w.x, w.z) - Vector2(0.4, 0.4), Vector2(0.8, 0.8)))
		clear.append_array(room.get("free", []))  # здесь ходят: к лестнице и от неё
		for r: Rect2 in room.get("busy", []):
			rects.append([r, 2.0])
			g.fill(r, 0)
		if not real:
			g.start = g.cell(start - g.d * (WALK - 1) * 0.5)

	func _inward(p: Vector2) -> Vector2:
		var q := (p - c) / h
		return Vector2(-signf(q.x), 0) if absf(q.x) > absf(q.y) else Vector2(0, -signf(q.y))

	# --- места

	## Спинкой к стене k: 0 - дальняя (+z), 1 - правая, 2 - с дверью, 3 - левая.
	static func turn(k: int) -> float:
		return k * PI * 0.5

	func _wall_len(k: int) -> float:
		return h.x if k % 2 == 0 else h.y

	func _at(k: int, u: float, deep: float) -> Vector2:
		match k:
			0:
				return c + Vector2(u, h.y - deep)
			1:
				return c + Vector2(h.x - deep, u)
			2:
				return c + Vector2(u, deep - h.y)
		return c + Vector2(deep - h.x, u)

	func _free(r: Rect2, top: float) -> bool:
		var s := r.grow(-0.015)
		if not Rect2(c - h, h * 2.0).grow(0.02).encloses(r):
			return false
		if clear.any(func(q: Rect2) -> bool: return q.intersects(s)) or rects.any(func(q: Array) -> bool: return (q[0] as Rect2).intersects(s)):
			return false
		if real:
			var lo := g.cell(s.position + g.d * 0.35)
			var hi := g.cell(s.end - g.d * 0.35)
			for j in range(lo.y, hi.y + 1):
				for i in range(lo.x, hi.x + 1):
					if g.g[j * g.nx + i] != Furnish.FREE:
						return false
		if hung.any(func(q: Array) -> bool: return top > float(q[3]) and (q[5] as Rect2).intersects(s)):
			return false
		if top > 0.9:
			for o: Array in room.get("holes", []):
				var e := float(o[2]) * 0.5 + 0.06
				if y + top > y + float(o[3]) and s.grow(0.30).intersects(Rect2(float(o[0]) - (e if _hole_wall(o) % 2 == 0 else 0.1), float(o[1]) - (0.1 if _hole_wall(o) % 2 == 0 else e), e * 2.0 if _hole_wall(o) % 2 == 0 else 0.2, 0.2 if _hole_wall(o) % 2 == 0 else e * 2.0)):
					return false
		return true

	func _hole_wall(o: Array) -> int:
		var q := (Vector2(o[0], o[1]) - c) / h
		return (1 if q.x > 0.0 else 3) if absf(q.x) > absf(q.y) else (0 if q.y > 0.0 else 2)

	## Занять место, если от двери всё ещё доходят до всего.
	func _take(r: Rect2, top: float, reach := true) -> bool:
		var was := g.g.duplicate()
		g.fill(r.grow(0.04), 0)
		var lo := g.cell(r.position + g.d * 0.35)
		var hi := g.cell(r.end - g.d * 0.35)
		if reach:
			g.must.append(Rect2i(lo, hi - lo + Vector2i.ONE))
		if g.ok():
			rects.append([r, top])
			return true
		if reach:
			g.must.pop_back()
		g.g = was
		return false

	## Лучшее место у стены: score(середина, стена) - меньше лучше. along - вещь лежит вдоль стены (кровать). Возвращает место низа.
	func by_wall(size: Vector3, score: Callable, along := false, ask := false) -> Dictionary:
		var list := []
		var wide := size.z if along else size.x
		var deep := size.x if along else size.z
		for k in 4:
			var l := _wall_len(k) - wide * 0.5
			if l < 0.0:
				continue
			var n := maxi(1, ceili(l * 2.0 / 0.2))
			for i in n + 1:
				var u := lerpf(-l, l, float(i) / n)
				var m := _at(k, u, deep * 0.5 + 0.01)
				var e := Vector2(wide, deep) if k % 2 == 0 else Vector2(deep, wide)
				var r := Rect2(m - e * 0.5, e)
				if _free(r, size.y):
					# В углу и вплотную к соседу вещь стоит лучше, чем посреди стены.
					var s := float(score.call(m, k)) - (0.5 if i == 0 or i == n else 0.0)
					list.append([s, m, r, k, u])
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for i in mini(list.size(), 14):
			var q: Array = list[i]
			var was := g.g.duplicate()
			if _take(q[2], size.y):
				if ask:  # только узнать, встанет ли
					rects.pop_back()
					g.must.pop_back()
					g.g = was
					return {"m": q[1]}
				var yaw := turn(q[3])
				if along:
					yaw += PI * 0.5 if _head(q[3], q[4]) else -PI * 0.5
				return {"m": q[1], "yaw": yaw, "k": q[3], "r": q[2]}
		return {}

	## К какому углу ложатся головой: к тому, что ближе.
	func _head(k: int, u: float) -> bool:
		return u > 0.0 if k in [1, 2] else u < 0.0

	## Лучшее место посреди комнаты.
	func amid(size: Vector3, score: Callable, fits := Callable()) -> Dictionary:
		var list := []
		for k in 2:
			var e := Vector2(size.x, size.z) if k == 0 else Vector2(size.z, size.x)
			var a := h - e * 0.5
			if a.x < 0.0 or a.y < 0.0:
				continue
			var nx := maxi(1, ceili(a.x * 2.0 / 0.2))
			var nz := maxi(1, ceili(a.y * 2.0 / 0.2))
			for i in nx + 1:
				for j in nz + 1:
					var m := c + Vector2(lerpf(-a.x, a.x, float(i) / nx), lerpf(-a.y, a.y, float(j) / nz))
					var r := Rect2(m - e * 0.5, e)
					if _free(r, size.y):
						list.append([float(score.call(m, k)), m, r, k])
		list.sort_custom(func(a_: Array, b: Array) -> bool: return a_[0] < b[0])
		for i in mini(list.size(), 14):
			var was := g.g.duplicate()
			if _take(list[i][2], size.y):
				if fits.is_valid() and not fits.call(list[i][1], list[i][3]):
					rects.pop_back()
					g.must.pop_back()
					g.g = was
					continue
				return {"m": list[i][1], "yaw": list[i][3] * PI * 0.5, "k": list[i][3], "r": list[i][2]}
		return {}

	# --- вещи

	func put(id: String, q: Dictionary, lift := 0.0) -> Transform3D:
		var own := not Nooks.KIND.has(Nooks.base(id))
		var size: Vector3 = Items.get_def(id).part.size if own else Nooks.size(id)
		var t := Transform3D(Basis(Vector3.UP, q.yaw), Vector3((q.m as Vector2).x, y + lift + size.y * 0.5, (q.m as Vector2).y))
		var data := {"room": 1}
		if not own:
			data.nook = id
			if Nooks.hung(id):
				data.nail = true
		out.append([id if own else Nooks.item(id), t, size, data])
		return t

	func _size(id: String) -> Vector3:
		return Nooks.size(id) if Nooks.KIND.has(Nooks.base(id)) else Items.get_def(id).part.size

	## Вещь у стены. Не встала - пусто.
	func wall(id: String, score: Callable, along := false) -> Dictionary:
		var q := by_wall(_size(id), score, along)
		if not q.is_empty():
			put(id, q)
		return q

	func bed(id: String, score: Callable) -> Dictionary:
		var size := _size(id)
		var q := by_wall(size + Vector3(0.02, 0, 0.02), score, true)
		if q.is_empty():
			q = by_wall(size, score)
			if not q.is_empty():
				q.yaw += PI  # изголовьем к стене
		if not q.is_empty():
			var r: Rect2 = q.r
			var lo := g.cell(r.position + g.d * 0.35)
			beds.append([put(id, q), Rect2i(lo, g.cell(r.end - g.d * 0.35) - lo + Vector2i.ONE)])
			while spare > 0:
				spare -= 1
				bed(id, score)
		return q

	## Повесить на стену на высоте low: мимо окон, дверей и высокой мебели.
	func hang(id: String, low: float, score: Callable) -> Dictionary:
		var size := _size(id)
		var best := {}
		var bs := 1e9
		if low + size.y > high - 0.04:
			low = high - 0.04 - size.y
		for k in 4:
			var l := _wall_len(k) - size.x * 0.5 - 0.06
			if l < 0.0:
				continue
			var n := maxi(1, ceili(l * 2.0 / 0.2))
			for i in n + 1:
				var u := lerpf(-l, l, float(i) / n)
				if not _bare(k, u, size.x * 0.5 + 0.05, low, low + size.y):
					continue
				var m := _at(k, u, size.z * 0.5)
				var e := float(score.call(m, k))
				if e < bs:
					bs = e
					best = {"m": m, "yaw": turn(k), "k": k, "u": u}
		if not best.is_empty():
			_hook(best.k, best.u, size.x * 0.5, low, low + size.y, size.z)
			put(id, best, low)
		return best

	func _hook(k: int, u: float, half: float, low: float, top: float, deep: float) -> void:
		var e := Vector2(half, deep * 0.5) if k % 2 == 0 else Vector2(deep * 0.5, half)
		hung.append([k, u - half, u + half, low, top, Rect2(_at(k, u, deep * 0.5) - e, e * 2.0)])

	## Уже висящее на стене: новое поверх не вешают.
	func busy_wall(x: Transform3D, s: Vector3) -> void:
		var p := Vector2(x.origin.x, x.origin.z)
		var k := _hole_wall([p.x, p.y])
		_hook(k, p.x - c.x if k % 2 == 0 else p.y - c.y, s.x * 0.5, x.origin.y - y - s.y * 0.5, x.origin.y - y + s.y * 0.5, s.z)

	func _bare(k: int, u: float, half: float, low: float, top: float) -> bool:
		for q: Array in hung:
			if q[0] == k and u + half > q[1] and u - half < q[2] and top > q[3] and low < q[4]:
				return false
		var ways := (room.get("holes", []) as Array).duplicate()
		for w: Variant in ([room.door] if room.has("door") else []) + room.get("keep", []):
			ways.append([w.x, w.z, 1.10, 0.0, 2.15])
		for o: Array in ways:
			if _hole_wall(o) == k and top > float(o[3]) - 0.06 and low < float(o[4]) + 0.06:
				var v := float(o[0]) - c.x if k % 2 == 0 else float(o[1]) - c.y
				if absf(u - v) < half + float(o[2]) * 0.5 + 0.12:
					return false
		var a := _at(k, u, 0.12)
		var e := Vector2(half, 0.12) if k % 2 == 0 else Vector2(0.12, half)
		var r := Rect2(a - e, e * 2.0)
		for q: Array in rects:
			if float(q[1]) > low - 0.05 and (q[0] as Rect2).intersects(r):
				return false
		if room.has("hatch") and Rect2((room.hatch as Vector2) - Vector2(0.6, 0.7), Vector2(1.2, 1.4)).intersects(r):
			return false
		return true

	func lamp(id: String, on: Transform3D, off := Vector3.ZERO) -> void:
		var o := on.origin + on.basis * off
		var top := 0.0
		for q: Array in out:
			if q[1] == on:
				top = (q[2] as Vector3).y * 0.5
		var q := Lamps.seat(id, "stand", o + Vector3(0, top, 0), Vector3.FORWARD, 0.0, {"on": true, "room": 1, "perch": 1})
		out.append(q)

	## Парные свечи на стене.
	func sconce(score: Callable) -> void:
		var best := []
		var bs := 1e9
		for k in 4:
			for i in 9:
				var u := (i / 8.0 - 0.5) * 2.0 * (_wall_len(k) - 0.30)
				if _bare(k, u, 0.22, 1.50, 2.05):
					var e := float(score.call(_at(k, u, 0.1), k))
					if e < bs:
						bs = e
						best = [k, u]
		if best.is_empty():
			return
		_hook(best[0], best[1], 0.2, 1.50, 2.05, 0.24)
		var m := _at(best[0], best[1], 0.0)
		var into := _inward(m)
		out.append(Lamps.seat("sconce", "wall", Vector3(m.x, y + 1.72, m.y), Vector3(into.x, 0, into.y), 0.0, {"on": true, "room": 1}))

	func chandelier(id: String) -> void:
		var drop := 0.06
		out.append(["beam", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(c.x, y + high - 0.12, c.y)), Vector3(h.y * 2.0 + 0.1, 0.16, 0.16), {"room": 1, "nail": true}])
		out.append(Lamps.seat(id, "hang", Vector3(c.x, y + high - 0.20, c.y), Vector3.FORWARD, drop, {"on": true, "room": 1}))

	func rug(id: String) -> void:
		var size := _size(id)
		var best := Vector2.INF
		var bs := 1e9
		var yaw := 0.0
		for k in 2:
			var e := Vector2(size.x, size.z) if k == 0 else Vector2(size.z, size.x)
			for i in 9:
				for j in 9:
					var m := c + (h - e * 0.5 - Vector2(0.05, 0.05)) * Vector2(i / 4.0 - 1.0, j / 4.0 - 1.0)
					var r := Rect2(m - e * 0.5, e)
					if not Rect2(c - h, h * 2.0).encloses(r) or r.grow(-0.02).intersects(Rect2(start - Vector2(0.5, 0.3), Vector2(1.0, 0.6))):
						continue
					var s := m.distance_to(c)
					for q: Array in rects:
						var x := (q[0] as Rect2).intersection(r)
						s += x.get_area() * 6.0
					if s < bs:
						bs = s
						best = m
						yaw = k * PI * 0.5
		if best != Vector2.INF and bs < 1.7:
			put(id, {"m": best, "yaw": yaw})

	# --- ходовые оценки мест

	func far(from: Vector2, w := 1.0) -> Callable:
		return func(m: Vector2, _k: int) -> float: return -m.distance_to(from) * w

	func near(to: Vector2, w := 1.0) -> Callable:
		return func(m: Vector2, _k: int) -> float: return m.distance_to(to) * w

	## Своё у каждого дома: где не принципиально, соседи ставят по-разному.
	func any(salt: int) -> Callable:
		return func(m: Vector2, k: int) -> float: return float(absi(hash([no, salt, k, roundi(m.x * 1.4), roundi(m.y * 1.4)])) % 100) * 0.03

	func opposite(p: Vector2) -> Vector2:
		return c - (p - c)

	# --- части обстановки

	func heat(score: Callable, always := "") -> void:
		if room.get("cold", false):
			return
		if room.has("at_fire"):
			var at: Vector2 = room.at_fire  # дымоход уже стоит: огонь под ним, как бы ни стояла мебель
			score = func(m: Vector2, _k: int) -> float: return m.distance_to(at) * 50.0
		elif room.has("over"):
			# Дымоход пойдёт вверх: у торца он уместнее, а окно верхнего этажа заслонить нельзя.
			var was := score
			score = func(m: Vector2, k: int) -> float:
				var e := float(was.call(m, k)) + (1.5 if room.gable and k % 2 == 0 else 0.0)
				for o: Array in room.over:
					if _hole_wall(o) == k and absf((m.x - float(o[0])) if k % 2 == 0 else (m.y - float(o[1]))) < float(o[2]) * 0.5 + 0.40:
						return e + 8.0
				return e
		var way: Array = HEAT.get(style, HEAT.wood) if always == "" else ["hearth", always]
		var case_: String = way[1]
		if case_.begins_with("mantel") or case_ == "corner":
			# Камину нужен глухой простенок. Кругом окна - ставят печь, она уже.
			var size := _size(case_)
			if by_wall(Vector3(size.x + 0.08, 3.0, 1.10), score, false, true).is_empty():
				case_ = ""
		if case_ == "":
			var q := by_wall(Vector3(1.04, 3.0, 1.18), score)
			if q.is_empty():
				return
			var n := Vector2(sin(q.yaw), cos(q.yaw))
			var m: Vector2 = (q.m as Vector2) + n * 0.07
			fire = {"kind": "stove", "t": Transform3D(Basis(Vector3.UP, q.yaw), Vector3(m.x, y, m.y)), "flue": 0.0}
			hot = (q.m as Vector2) - n * 1.0
		elif case_ == "tray":
			var q := by_wall(_size(case_) + Vector3(0, 1.0, 0), score)
			if q.is_empty():
				return
			put(case_, q)
			fire = {"kind": "hearth", "t": Transform3D(Basis(Vector3.UP, q.yaw), Vector3((q.m as Vector2).x, y + 0.14, (q.m as Vector2).y)), "flue": 3.6}
			hot = q.m
		else:
			var size := _size(case_)
			var q := by_wall(Vector3(size.x + 0.08, 3.0, 1.10), score)
			if q.is_empty():
				return
			var n := Vector2(sin(q.yaw), cos(q.yaw))
			var m: Vector2 = (q.m as Vector2) + n * (0.55 - size.z * 0.5 - 0.02)
			put(case_, {"m": m, "yaw": q.yaw})
			var f := (q.m as Vector2) + n * 0.05
			fire = {"kind": "hearth", "t": Transform3D(Basis(Vector3.UP, q.yaw), Vector3(f.x, y + 0.04, f.y)), "flue": FLUE}
			hot = (q.m as Vector2) - n * 1.0
		# Перед огнём стоят и готовят: туда ничего не ставят.
		clear.append(Rect2(hot - Vector2(0.36, 0.36), Vector2(0.72, 0.72)))

	## Стол с сиденьями вокруг. seats - чем садятся: у стены и со стороны комнаты.
	func dine(id: String, back: String, front: String, score: Callable, most := 4) -> Transform3D:
		var size := _size(id)
		# Место берут сразу вместе с сиденьями: иначе они не влезут между столом и стеной.
		var b := _size(back)
		var f := _size(front)
		var gap := 0.10  # на сколько сиденье задвинуто под стол
		var all := Vector3(size.x, size.y, size.z + b.z + f.z - gap * 2.0)
		# Лавка прижата к стене; стульям с двух сторон, наоборот, нужно место отодвинуться.
		var pressed := back in ["wallbench", "settle"]
		var fit_ := func(m: Vector2, k: int) -> float:
			var gap_ := (h.y - absf(m.y - c.y) if k == 0 else h.x - absf(m.x - c.x)) - all.z * 0.5
			return float(score.call(m, k)) + (gap_ * 1.6 if pressed else maxf(0.0, 0.5 - gap_) * 2.5)
		# К лавке у стены пробираются с торца стола: хоть один торец свободен.
		var ends := func(m: Vector2, k: int) -> bool:
			var from := g.flood()
			var x := Vector2(1, 0) if k == 0 else Vector2(0, 1)
			for e: float in [-1.0, 1.0]:
				var u := g.cell(m + x * e * (size.x * 0.5 + 0.34) - g.d * (WALK - 1) * 0.5)
				for i in range(maxi(0, u.x - 1), mini(g.nx, u.x + 2)):
					for j in range(maxi(0, u.y - 1), mini(g.nz, u.y + 2)):
						if from[j * g.nx + i] >= 0:
							g.must.append(Rect2i(Vector2i(i, j) + Vector2i.ONE, Vector2i.ONE))  # и дальше его не займут
							return true
			return false
		var q := amid(all, fit_, ends)
		var both := not q.is_empty()
		if not both:
			q = amid(Vector3(size.x, size.y, size.z + f.z - gap), score)
			if q.is_empty() and id.begins_with("joined"):
				return dine("trestle%d" % (no % 2), back, "stool", score, most)  # тесно: стол поменьше, вместо стульев табуреты
			if q.is_empty():
				return Transform3D()
		var t := Transform3D(Basis(Vector3.UP, q.yaw), Vector3((q.m as Vector2).x, 0, (q.m as Vector2).y))
		# Скамья - к ближней стене.
		var o := t.basis.z
		var from := t.origin - Vector3(c.x, 0, c.y)
		var room_ := h.x * absf(o.x) + h.y * absf(o.z)
		if room_ + from.dot(o) < room_ - from.dot(o):
			t = t * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		var off := (f.z - b.z) * 0.5 if both else (f.z - gap) * 0.5
		var at := t * Vector3(0, 0, off)
		var x := put(id, {"m": Vector2(at.x, at.z), "yaw": t.basis.get_euler().y})
		var rows := [[front, -1.0, f]]
		if both:
			rows.append([back, 1.0, b])
		var made := 0
		for r: Array in rows:
			var s: Vector3 = r[2]
			var n := 1 if s.x > 1.0 else clampi(floori(size.x / (s.x + 0.12)), 1, 2)
			for i in n:
				if made >= most:
					break
				made += 1
				var u := (i - (n - 1) * 0.5) * (size.x / n)
				var p := x * Vector3(u, 0, float(r[1]) * (size.z * 0.5 + s.z * 0.5 - gap))
				put(r[0], {"m": Vector2(p.x, p.z), "yaw": x.basis.get_euler().y + (0.0 if float(r[1]) > 0.0 else PI)})
		return x

	## Занавески на окнах.
	func curtains(id: String) -> void:
		for o: Array in room.get("holes", []):
			var k := _hole_wall(o)
			var u := float(o[0]) - c.x if k % 2 == 0 else float(o[1]) - c.y
			var low := float(o[4]) + 0.12
			if low + 0.05 < high and absf(u) + 0.62 < _wall_len(k):
				put(id, {"m": _at(k, u, 0.07), "yaw": turn(k)}, low)
				_hook(k, u, 0.62, float(o[3]) - 0.1, low + 0.05, 0.10)

	# --- комнаты

	func furnish() -> void:
		if men > 0 and str(room.get("use", "live")) in ["live", "bed"]:
			# Сперва огонь и кровати на всех, потом остальное.
			spare = maxi(0, men - 2)
		match str(room.get("use", "live")):
			"shop":
				_shop()
			"tavern":
				_tavern()
			"barn", "store":
				_store()
			"stable":
				_stable()
			"smithy":
				_smithy()
			"mill":
				_mill()
			"chapel":
				_chapel()
			"guard":
				_guard()
			"office":
				_office()
			"parlour":
				_parlour()
			"school":
				_school()
			"ward":
				_ward()
			"hall":
				_hall()
			"bed":
				_bedroom()
			_:
				if style == "adobe":
					_adobe()
				elif style in ["stilt", "tent"]:
					_stilt()
				elif rich > 1 or style == "town":
					_burgher()
				else:
					_cottage()

	## Ремесло хозяина видно по дому: пахарь, рыбак, плотник, пряха.
	func _trade() -> void:
		match int(room.get("trade", no % 4)):
			0:
				wall("sacks", near(door))
				hang("herbs%d" % (no % 3), 1.75, any(1))
			1:
				hang("net", 1.15, any(2))
				wall("barrel", near(door))
			2:
				if wall("workbench", any(3)).is_empty():
					wall("tub", near(door))
				hang("tools%d" % (no % 3), 1.30, any(4))
			3:
				wall("spinning", near(hot if hot != Vector2.INF else c))
				hang("garlic%d" % (no % 2), 1.35, near(hot if hot != Vector2.INF else c))

	## Изба и сельский каменный дом: печь у входа (очаг - у глухой стены), стол наискось от неё, лавки, спят на лавках и в простых кроватях.
	func _cottage() -> void:
		if style == "wood":
			heat(near(door + Vector2(-1.0 if no % 2 == 0 else 1.0, 0) * h.x))
		else:
			heat(func(m: Vector2, k: int) -> float: return (0.0 if k == (3 if no % 2 == 0 else 0) else 1.0) - m.distance_to(door) * 0.2)
		var corner := opposite(hot if hot != Vector2.INF else door)
		var sleep := "lavka" if style == "wood" and rich == 0 else "cot" if rich == 0 else "boxbed"
		var one := bed("%s%d" % [sleep, no % 5], func(m: Vector2, _k: int) -> float: return -m.distance_to(door) * 0.3 - m.distance_to(corner) * 0.5)
		var x := dine("trestle%d" % (no % 2), "wallbench", "stool" if rich == 0 else "ladderback", near(corner))
		if x.origin != Vector3.ZERO:
			lamp("candle" if rich == 0 else "candlestick", x, Vector3(0.02, 0, -0.10))
		var chest := wall("coffer%d" % (no % 5), near(one.m if not one.is_empty() else c))
		if rich > 0:
			wall("cupboard%d" % (no % 5 + (5 if rich > 1 else 0)), near(hot if hot != Vector2.INF else c, 0.6))
		bed("%s%d" % ["lavka" if rich == 0 else "cot", (no + 2) % 5], far(door, 0.4))
		if no % 3 == 1:
			wall("cradle%d" % (no % 5), near(one.m if not one.is_empty() else c))
		hang("dishes%d" % (no % 3), 1.30, near(hot if hot != Vector2.INF else c, 0.8))
		_trade()
		if style == "wood":
			hang("towel", 1.60, near(corner))
		else:
			hang("pans", 1.45, near(hot if hot != Vector2.INF else c))
		wall("firewood", near(hot if hot != Vector2.INF else c))
		hang("pegs%d" % (no % 5), 1.20, near(door))
		if chest.is_empty():
			wall("tub", near(door))
		if rich > 0:
			curtains("curtain%d" % (no % 6))
		rug("runner%d" % (no % 5))

	## Горожанин и зажиточный хозяин: очаг с полкой, стол со стульями, кровать с пологом или короб, поставец, картины, занавески.
	func _burgher() -> void:
		heat(func(m: Vector2, k: int) -> float: return (0.0 if k == (3 if no % 2 == 0 else 1) else 0.8 if k == 0 else 2.0) - m.distance_to(door) * 0.15, "mantel%d" % (no % 2))
		var by := hot if hot != Vector2.INF else c
		var one := {}
		var x := Transform3D()
		var small := h.x * h.y * 4.0 < 15.0
		if small:
			# В клетушке кровать простая: после кровати с пологом стол не поставить.
			one = bed("cot%d" % (no % 5), far(door, 0.6))
			x = dine("trestle%d" % (no % 2), "wallbench", "stool", near(c, 0.7), 2)
		elif not room.get("upstairs", false):
			one = bed("%s%d" % ["canopy" if rich > 0 else "boxbed", no % 5], far(door, 0.6))
			if one.is_empty():
				one = bed("boxbed%d" % (no % 5), far(door, 0.6))
		# В тесной комнате стол придвигают к стене, вдоль неё - лавка.
		if not small:
			x = dine("joined%d" % (no % 5), "ladderback" if h.x > 2.7 else "wallbench", "ladderback", near(c, 0.7))
		if x.origin != Vector3.ZERO:
			lamp("candelabra" if rich > 1 else "candlestick", x, Vector3(0.0, 0, -0.12))
		wall("cupboard%d" % (no % 5 + 5), near(by, 0.5))
		if rich > 0 or no % 2 == 0:
			wall("kast%d" % (no % 2), any(5))
		wall("armchair%d" % (no % 5), near(by))
		wall("coffer%d" % (no % 5), near(one.m if not one.is_empty() else door))
		if room.get("upstairs", false):
			wall("settle", any(12))
		elif one.is_empty() or rich < 2:
			bed("cot%d" % ((no + 1) % 5), far(door, 0.3))
		curtains("curtain%d" % (no % 6))
		hang(["picture%d", "portrait%d", "picture%d"][no % 3] % (no % 6), 1.35, any(6))
		hang("picture%d" % ((no + 1) % 6), 1.35, any(7))
		hang("mirror" if rich > 0 else "dishes6", 1.35, any(8))
		hang("pans", 1.45, near(by))
		sconce(any(9))
		if rich > 1:
			wall("clock", any(10))
			sconce(any(11))
		rug("carpet%d" % (no % 5) if h.x > 2.2 else "runner%d" % (no % 5))

	## Глинобитный дом: угловой очаг, лежанки из глины вдоль стен, низкие сундуки, кувшины, циновка. Стульев почти нет.
	func _adobe() -> void:
		heat(far(door, 0.6))
		var by := hot if hot != Vector2.INF else c
		var one := bed("ledge%d" % (no % 5), func(m: Vector2, _k: int) -> float: return absf(m.distance_to(by) - 1.8) - m.distance_to(door) * 0.2)
		var x := dine("lowtable%d" % (no % 2) if rich == 0 else "trestle%d" % (no % 2), "stool", "stool", near(c), 4)
		if x.origin != Vector3.ZERO:
			lamp("lamp_dish", x, Vector3(0.02, 0, -0.10))
		wall("jars", near(door))
		wall("coffer%d" % (no % 5), near(one.m if not one.is_empty() else c))
		if rich > 0:
			wall("wallbench", any(20))
			wall("cupboard%d" % (no % 5), near(by))
		bed("mat%d" % ((no + 1) % 5), far(door, 0.5))
		hang("dishes%d" % (no % 3), 1.30, near(by))
		hang("garlic1", 1.35, near(by))
		match no % 3:
			0:
				wall("sacks", near(door))
			1:
				wall("loom", any(21))
			2:
				wall("jars", any(22))
		hang("pegs%d" % (no % 5), 1.20, near(door))
		rug("carpet%d" % (no % 5) if rich > 0 else "matting")

	## Дом на сваях: огонь на глиняном поду, спят на циновках, едят за низким столом, утварь висит.
	func _stilt() -> void:
		heat(far(door, 0.4))
		var by := hot if hot != Vector2.INF else c
		bed("mat%d" % (no % 5), far(by, 0.5))
		var x := dine("lowtable%d" % (no % 2), "stool", "stool", near(c), 2)
		if x.origin != Vector3.ZERO:
			lamp("lamp_dish", x, Vector3(0.02, 0, -0.10))
		bed("mat%d" % ((no + 1) % 5), far(by, 0.5))
		wall("jars", near(by))
		wall("coffer%d" % (no % 5), any(30))
		if no % 2 == 0:
			hang("net", 1.05, any(31))
		else:
			hang("herbs%d" % (no % 3), 1.50, near(by))
		wall("sacks" if no % 3 == 0 else "netrack" if no % 3 == 1 else "loom", any(32))
		hang("pegs%d" % (no % 5), 1.10, any(33))
		rug("matting")

	func _parlour() -> void:
		heat(func(m: Vector2, k: int) -> float: return m.distance_to(c) * 0.3 + (0.0 if k != 2 else 2.0), "mantel%d" % (no % 2))
		var by := hot if hot != Vector2.INF else c
		var x := dine("joined%d" % (no % 5), "armchair%d" % (no % 5), "armchair%d" % (no % 5), near(c))
		if x.origin != Vector3.ZERO:
			lamp("candelabra", x, Vector3(0, 0, -0.12))
		wall("settle", near(by))
		wall("armchair%d" % (no % 5), near(by))
		wall("clock", any(40))
		wall("kast0", any(41))
		wall("books%d" % (no % 3), any(42))
		curtains("curtain%d" % (no % 5))
		hang("mirror", 1.35, any(43))
		for i in 3:
			hang(("portrait%d" if i != 1 else "picture%d") % ((no + i) % 5), 1.30, any(44 + i))
		sconce(any(47))
		sconce(any(48))
		if high > 2.65:
			chandelier("chandelier")
		rug("carpet%d" % (no % 5))

	func _bedroom() -> void:
		if rich > 1:
			heat(far(door, 0.2), "mantel%d" % (no % 2))
		var one := bed("%s%d" % ["cot" if rich == 0 else "canopy", no % 5], far(door, 0.5))
		if one.is_empty():
			one = bed("cot%d" % (no % 5), far(door, 0.5))
		wall("washstand", any(50))
		var q := wall("coffer%d" % (no % 5), near(one.m if not one.is_empty() else c))
		if not q.is_empty():
			lamp("candlestick" if rich > 0 else "candle", out[-1][1], Vector3(0.28, 0, 0))
		wall("kast%d" % (no % 2) if rich > 0 else "spinning", any(51))
		wall("ladderback" if rich < 2 else "armchair%d" % (no % 5), any(52))
		if no % 2 == 1 or rich == 0:
			bed("cot%d" % ((no + 1) % 5), far(door, 0.3))
		if no % 3 == 0:
			wall("cradle%d" % (no % 5), near(one.m if not one.is_empty() else c))
		curtains("curtain%d" % (no % 6))
		hang("mirror" if rich > 0 else "pegs%d" % (no % 5), 1.30, any(53))
		hang("portrait%d" % (no % 5), 1.30, any(54))
		sconce(any(55))
		rug("carpet%d" % (no % 5) if rich > 0 else "runner%d" % (no % 5))

	func _shop() -> void:
		wall("rackwares%d" % (no % 4), far(door, 0.5))
		wall("rackwares%d" % ((no + 1) % 4), far(door, 0.5))
		var q := wall("desk%d" % (no % 5), any(60))
		if not q.is_empty():
			lamp("candlestick", out[-1][1], Vector3(0.40, 0, 0.18))
		wall("strongbox", near(q.m if not q.is_empty() else c))
		wall("barrel", any(61))
		wall("sacks", any(62))
		wall("coffer%d" % (no % 5), any(63))
		hang("wallmap", 1.25, any(64))
		sconce(near(door))

	func _tavern() -> void:
		heat(func(m: Vector2, k: int) -> float: return (0.0 if k % 2 == 1 else 1.0) - m.distance_to(door) * 0.1, "mantel1")
		var by := hot if hot != Vector2.INF else c
		for i in clampi(roundi(h.x * h.y * 4.0 / 9.0), 1, 7):
			var x := dine("trestle%d" % (i % 2), "wallbench", "wallbench" if i % 2 == 0 else "stool", near(by, 0.4))
			if x.origin == Vector3.ZERO:
				break
			lamp("candlestick" if i % 2 == 0 else "lamp_dish", x, Vector3(0.02, 0, -0.08))
		wall("settle", near(by))
		wall("barrel", far(door, 0.4))
		wall("barrel", far(door, 0.4))
		wall("cupboard5", far(door, 0.4))
		hang("pans", 1.45, near(by))
		hang("dishes6", 1.30, any(70))
		hang("picture%d" % (no % 6), 1.35, any(71))
		sconce(any(72))
		sconce(any(73))
		if high > 2.65:
			chandelier("chandelier_wheel")

	func _store() -> void:
		for i in clampi(roundi(h.x * h.y), 2, 7):
			wall(["barrel", "sacks", "rackwares%d" % (no % 4), "barrel", "coffer%d" % (no % 5), "sacks", "barrel"][i], far(door, 0.3))
		hang("tools%d" % (no % 3), 1.30, near(door))
		if no % 2 == 1:
			hang("net", 1.15, any(80))

	func _stable() -> void:
		wall("trough", far(door, 0.4))
		wall("trough", far(door, 0.4))
		wall("tub", near(door))
		wall("sacks", any(81))
		hang("tools1", 1.30, near(door))
		hang("pegs%d" % (no % 5), 1.20, any(82))

	func _smithy() -> void:
		heat(far(door, 0.4), "forge")
		var by := hot if hot != Vector2.INF else c
		var size := _size("anvil")
		var q := amid(size + Vector3(0.1, 0, 0.1), func(m: Vector2, _k: int) -> float: return absf(m.distance_to(by) - 0.95))
		if not q.is_empty():
			put("anvil", q)
		wall("bellows", near(by))
		wall("quench", near(by))
		wall("workbench", any(90))
		wall("barrel", near(door))
		wall("firewood", any(91))
		hang("tools%d" % (no % 3), 1.30, near(by))
		hang("tools%d" % ((no + 1) % 3), 1.30, any(92))

	func _mill() -> void:
		var q := amid(_size("millstone"), near(c))
		if not q.is_empty():
			put("millstone", q)
		for i in 3:
			wall("sacks", any(100 + i))
		wall("barrel", any(103))
		wall("coffer%d" % (no % 5), any(104))
		hang("tools%d" % (no % 3), 1.30, near(door))

	## Часовня: престол у дальней стены, перед ним чтение, скамьи рядами по сторонам прохода. Знаков какой-либо веры нет.
	func _chapel() -> void:
		var q := by_wall(_size("altar"), func(m: Vector2, k: int) -> float: return (0.0 if k == 0 else 9.0) + absf(m.x - c.x))
		if not q.is_empty():
			put("altar0", q)
			var x: Transform3D = out[-1][1]
			for a: float in [-1.0, 1.0]:
				lamp("candelabra", x, Vector3(a * 0.56, 0, 0.05))
		var z := c.y + h.y - 2.3
		while z > c.y - h.y + 1.5:
			for a: float in [-1.0, 1.0]:
				var wide := minf(1.90, h.x - 0.45)
				if wide < 1.0:
					break
				var m := Vector2(c.x + a * (h.x - wide * 0.5 - 0.02), z)
				var r := Rect2(m - Vector2(wide, 0.48) * 0.5, Vector2(wide, 0.48))
				# Вошедший идёт посередине: скамья смотрит на престол.
				if _free(r, 0.94) and _take(r, 0.94):
					var id := "pew" if wide > 1.85 else "wallbench"
					put(id, {"m": m, "yaw": PI})
			z -= 0.95
		var l := by_wall(_size("lectern"), near(q.m if not q.is_empty() else c))
		if not l.is_empty():
			put("lectern", l)
		sconce(any(110))
		sconce(any(111))
		if high > 2.65:
			chandelier("chandelier_wheel")
		rug("runner0")

	func _guard() -> void:
		wall("guns", near(door))
		for i in clampi(roundi(h.x * h.y * 4.0 / 6.0), 1, 6):
			if bed("cot%d" % ((i * 2 + no) % 5), far(door, 0.4)).is_empty():
				break
		var x := dine("guardtable%d" % (no % 5), "stool", "stool", near(c))
		if x.origin != Vector3.ZERO:
			lamp("candlestick", x, Vector3(-0.3, 0, 0.1))
		wall("strongbox", any(120))
		wall("barrel", near(door))
		wall("coffer4", any(121))
		hang("pegs%d" % (no % 5), 1.20, near(door))
		hang("wallmap", 1.25, any(122))
		sconce(any(123))

	## Контора купца или начальника порта: стол с книгами, карта, шкаф, сундук с замком.
	func _office() -> void:
		var size := _size("desk")
		var chair := _size("armchair")
		var q := amid(size + Vector3(0, 0, chair.z - 0.1), far(door, 0.4))
		if not q.is_empty():
			var t := Transform3D(Basis(Vector3.UP, q.yaw), Vector3((q.m as Vector2).x, 0, (q.m as Vector2).y))
			var a := t * Vector3(0, 0, (chair.z - 0.1) * 0.5)
			var x := put("desk%d" % (no % 5), {"m": Vector2(a.x, a.z), "yaw": q.yaw})
			lamp("candelabra" if rich > 0 else "candlestick", x, Vector3(0.44, 0, 0.18))
			var b := x * Vector3(0, 0, -(size.z + chair.z) * 0.5 + 0.10)
			put("armchair%d" % (no % 5), {"m": Vector2(b.x, b.z), "yaw": float(q.yaw) + PI})
		wall("books%d" % (no % 3), far(door, 0.3))
		wall("strongbox", far(door, 0.3))
		wall("coffer%d" % (no % 5), any(130))
		wall("ladderback", near(door))
		wall("clock", any(131))
		curtains("curtain%d" % (no % 6))
		hang("wallmap", 1.25, any(132))
		hang("portrait%d" % (no % 5), 1.30, any(133))
		sconce(any(134))
		rug("carpet%d" % (no % 5))

	## Школа: скамьи рядами к кафедре, карта, книги.
	func _school() -> void:
		var q := wall("lectern", func(m: Vector2, _k: int) -> float: return -m.distance_to(door))
		var to: Vector2 = q.get("m", opposite(door))
		for i in clampi(roundi(h.x * h.y * 4.0 / 7.0), 2, 8):
			var x := amid(_size("wallbench") + Vector3(0, 0, 0.45), near(to))
			if x.is_empty():
				break
			var t := Transform3D(Basis(Vector3.UP, x.yaw), Vector3((x.m as Vector2).x, 0, (x.m as Vector2).y))
			var away := t.basis.z.dot(Vector3(to.x, 0, to.y) - t.origin) > 0.0
			put("wallbench", {"m": x.m, "yaw": float(x.yaw) + (PI if away else 0.0)})
		wall("books%d" % (no % 3), any(140))
		wall("coffer%d" % (no % 5), any(141))
		hang("wallmap", 1.25, near(to))
		hang("pegs%d" % (no % 5), 1.10, near(door))
		sconce(any(142))

	## Лазарет: койки вдоль стен, у входа стол лекаря, вода и травы.
	func _ward() -> void:
		for i in clampi(roundi(h.x * h.y * 4.0 / 7.0), 1, 12):
			if bed("cot%d" % (i % 5), func(m: Vector2, _k: int) -> float: return -m.distance_to(door) * 0.2).is_empty():
				break
		var q := wall("desk%d" % (no % 5), near(door))
		if not q.is_empty():
			lamp("candlestick", out[-1][1], Vector3(0.40, 0, 0.18))
		wall("washstand", any(150))
		wall("tub", near(door))
		wall("cupboard5", near(door))
		hang("herbs%d" % (no % 3), 1.60, near(door))
		curtains("curtain5")
		sconce(any(151))
		sconce(any(152))

	## Зал совета или суда: длинный стол с креслами, скамьи у стен, портреты.
	func _hall() -> void:
		var x := dine("joined%d" % (no % 5), "armchair%d" % (no % 5), "armchair%d" % (no % 5), near(c))
		if x.origin != Vector3.ZERO:
			lamp("candelabra", x, Vector3(0, 0, -0.12))
		for i in clampi(roundi(h.x), 1, 4):
			wall("settle", any(160 + i))
		wall("books%d" % (no % 3), any(165))
		wall("strongbox", far(door, 0.4))
		wall("clock", any(166))
		curtains("curtain%d" % (no % 5))
		for i in 3:
			hang("portrait%d" % ((no + i) % 5), 1.30, any(167 + i))
		hang("wallmap", 1.25, any(170))
		sconce(any(171))
		sconce(any(172))
		if high > 2.65:
			chandelier("chandelier")
		rug("carpet%d" % (no % 5))
