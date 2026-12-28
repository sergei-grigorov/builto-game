class_name HouseBuild
## Складывает дом каталога Houses из частей Arch: этажи с проёмами, перекрытия и лестницы, крыша, пристройки перед фасадом.
## Возвращает {out: детали с этапом стройки, см. Arch.Pack, rooms: комнаты для обстановки, blocks: объёмы дальней модели, w, d, H, ...}.

const WIN := [0.84, 1.22]  # окно: ширина и высота
const SILL := 0.90
const ROW := 0.30  # венец сруба, см. Blueprint.S
const SHOP := [1.9, 1.35, 0.85]  # витрина: ширина, высота, низ
const DOOR := 2.10
const RUN := 2.55  # заложение внутренней лестницы


## o: open - без поперечной стены (во дворах деревни), kind, tone 0-3, size -1..1 (уже, как в книге, шире), roof, paint, leaf - свой выбор вместо книжного, floors.
static func build(o: Dictionary) -> Dictionary:
	var q: Dictionary = Houses.BOOK[o.kind]
	var tone := posmod(int(o.get("tone", 0)), 4)
	var H := Houses.storey(o.kind)
	var w := float(q.w) + float(o.get("size", 0)) * 0.7
	var d := float(q.d) + float(o.get("size", 0)) * 0.3
	var fl := clampi(int(o.get("floors", q.fl)), 1, 4)
	var lift := float(q.get("lift", 0.0))
	var tones: Array = q.get("tones", [""])
	var paint := str(o.get("paint", tones[tone % tones.size()]))
	var leaf := str(o.get("leaf", Houses.LEAF[tone]))
	var mat := str(o.get("roof", q.roof[0]))
	if not mat in q.roof:
		mat = q.roof[0]
	var skins: Array = q.skin.duplicate()
	if q.has("bricks"):
		skins = [q.bricks[tone]]
	var jet := float(q.get("jetty", 0.0))
	var span := (w if q.ridge == "z" else d) + jet * (fl - 1) * (1.0 if q.ridge == "x" else 0.0)
	var h := {"q": q, "kind": o.kind, "rooms": [], "blocks": [], "w": w, "d": d, "H": H, "floors": fl, "lift": lift, "fore": Houses.fore(o.kind), "tone": tone,
		"skins": skins, "mat": mat, "tile": Houses.TILE[tone] if mat == "tiles" else "", "paint": paint, "leaf": leaf, "logs": str(skins[0]) == "log",
		"top": lift + fl * H + (0.12 if str(skins[0]) == "log" else 0.0), "ridge": q.ridge, "rise": span * 0.5 * float(q.get("pitch", 0.85)), "jet": jet, "mez": float(q.get("mez", 0.0)), "open": o.get("open", false)}
	var look := {"cap": q.get("cap", ""), "lat": q.get("lat", ""), "rim": {"log": "f1e3c6", "mud": "8a5a34"}.get(skins[0], "f3ead6")}
	if not q.has("bare"):
		look.leaf = leaf
	h.look = look
	# Лестница вдоль задней стены: низ справа, верх слева.
	h.sx = Vector2(minf(w * 0.5 - Arch.T - 1.15, 1.55), minf(w * 0.5 - Arch.T - 1.15, 1.55) - RUN)
	if float(h.mez) > 0.0:
		h.sx = Vector2(1.80, 1.80 - RUN)  # светёлка узкая: площадка ближе к середине
	h.sz = d * 0.5 - Arch.T - 0.50
	h.stair = fl > 1 or float(h.mez) > 0.0
	var k := Arch.Pack.new()
	_ground_floor(k, h)
	for f in fl:
		_storey(k, h, f)
		var y := lift + f * H
		if f > 0:
			_floor(k, h, y, f)
		if f < fl - 1 or float(h.mez) > 0.0:
			Arch.stairs(k, Vector3((h.sx as Vector2).x, y + 0.05, h.sz), Vector3((h.sx as Vector2).y, y + H + 0.05, h.sz), 0.92, f)
		if f > 0 and q.has("belt"):
			k.on("wall", f).all(Port.girdle(w, d, y - 0.04, false))
		if (q.has("quoin") or _skin(h, f).begins_with("brick")) and not f in q.get("frame", []):
			k.on("wall", f).all(Port.quoins(w, d, y, H - 0.12, 0.04 if _skin(h, f) == "ashlar" else 0.0))
	if lift > 0.0:
		_piles(k, h)
	_cover(k, h)
	_fore(k, h)
	_chimneys(k, h)
	h.out = k.out
	return h


static func _skin(h: Dictionary, f: int) -> String:
	return str(h.skins[mini(f, (h.skins as Array).size() - 1)])


## Насколько этаж f нависает над улицей.
static func _over(h: Dictionary, f: int) -> float:
	return float(h.jet) * f


static func _shade(skin: String, paint: String) -> Color:
	if skin == "log":
		return Color("a86d40")
	if skin.begins_with("brick"):
		return {"brick_brown": Color("95644f"), "brick_yellow": Color("d8b57d")}.get(skin, Color("b77158"))  # кирпич вместе со швами, см. Trims._brick
	if skin == "ashlar":
		return Color(paint) if paint != "" else Color("dcd4c8")
	return Color(paint if paint != "" else "d6ab74" if skin == "mud" else "efe2c8")


# --- этажи


static func _ground_floor(k: Arch.Pack, h: Dictionary) -> void:
	k.on("floor", 0)
	var inn := Arch.T * (1.0 if h.logs else 2.0)
	var deep := float(h.d) - inn
	var n := roundi(deep / 0.55)
	for i in n:
		k.put(Arch.p("plank", Vector3(0, float(h.lift) + 0.03, ((i + 0.5) / n - 0.5) * deep), Vector3(float(h.w) - inn, 0.06, deep / n - 0.006)), 0.1)


## Проёмы фасада: [вид, середина, ширина, низ, верх].
static func _bays(h: Dictionary, f: int) -> Array:
	var q: Dictionary = h.q
	var bays := str(q.front[mini(f, (q.front as Array).size() - 1)])
	var wide := (float(h.w) - 0.5) / bays.length()
	var win := _win(h)
	var low := SILL
	var out := []
	for i in bays.length():
		var x := snappedf((i + 0.5 - bays.length() * 0.5) * wide, 0.01)
		match bays[i]:
			"w":
				out.append(["window", x, minf(win.x, wide - 0.42), low, low + win.y])
			"D":
				out.append(["door", x, 1.36 if q.has("portal") or q.has("glass") or int(q.rich) > 2 else 1.06, 0.0, DOOR])
			"B":
				out.append(["way", x, 1.36, 0.0, DOOR])
			"G":
				out.append(["shop", x, minf(SHOP[0], wide - 0.5), SHOP[2], SHOP[2] + SHOP[1]])
	return out


static func _win(h: Dictionary) -> Vector2:
	var q: Dictionary = h.q
	var v := Vector2(q.win[0], q.win[1]) if q.has("win") else Vector2(WIN[0], WIN[1])
	# В срубе проём - целые венцы: окно другой высоты низом стояло поверх бревна, а над ним зияла щель.
	return Vector2(minf(v.x, 0.74), maxf(1.0, roundf(minf(v.y, 0.90) / ROW)) * ROW) if h.logs else v


## Этаж: четыре стены с проёмами, окна и двери, каркас, если он есть, и комната.
static func _storey(k: Arch.Pack, h: Dictionary, f: int) -> void:
	var q: Dictionary = h.q
	var w: float = h.w
	var d: float = h.d
	var H: float = h.H
	var y := float(h.lift) + f * H
	var skin := _skin(h, f)
	var logs: bool = h.logs
	var framed: bool = f in q.get("frame", [])
	var paint: String = h.paint if skin in ["plaster", "board", "mud"] or (h.skins as Array).size() == 1 else ""
	var thick := 0.50 if logs or skin == "ashlar" else 0.56 if framed else 0.42
	var over := _over(h, f)
	var win := _win(h)
	var low := SILL
	var fit := _bays(h, f)
	var holes := fit.map(func(e: Array) -> Array: return [float(e[1]) - float(e[2]) * 0.5, float(e[1]) + float(e[2]) * 0.5, e[3], e[4]])
	# Сбоку: у трубы на торце окно в стороне от неё.
	var sx: Vector2 = h.sx
	var side := [[-win.x * 0.5, win.x * 0.5, low, low + win.y]]
	if q.get("chim", "") in ["side", "two"]:
		side = [[-d * 0.22 - win.x * 0.5, -d * 0.22 + win.x * 0.5, low, low + win.y]] if d > 5.0 else []
	if logs:
		side = side.map(func(o: Array) -> Array: return [o[0], o[1], float(o[2]) - ROW * 0.5, float(o[3]) - ROW * 0.5])  # боковые венцы сдвинуты на полбревна
	# Сзади у дома в этажи - ряд окон, как и спереди; внизу - только там, где не идёт лестница.
	var back := []
	var many := 1 if int(h.floors) < 2 and w < 7.0 else maxi(2, roundi(w / 2.5))
	for i in many:
		var x := (i + 0.5 - many * 0.5) * (w - 0.7) / many
		if not h.stair or f > 0 or x + win.x * 0.5 < sx.y - 0.1 or x - win.x * 0.5 > sx.x + 0.1:
			back.append([x - win.x * 0.5, x + win.x * 0.5, low, low + win.y])
	var turned := func(list: Array) -> Array: return list.map(func(o: Array) -> Array: return [-float(o[1]), -float(o[0]), o[2], o[3]])
	var zf := -d * 0.5 - over + (0.0 if logs else Arch.T * 0.5)
	var zb := d * 0.5 - (0.0 if logs else Arch.T * 0.5)
	k.on("wall", f)
	if logs:
		# Сруб: венцы с выпуском в углах, боковые смещены на полбревна.
		const OV := 0.24
		k.all(Blueprint._wall("log", w + OV * 2.0, H, holes, 0.0), Transform3D(Basis.IDENTITY, Vector3(0, y, zf)))
		k.all(Blueprint._wall("log", w + OV * 2.0, H, back, 0.0), Transform3D(Basis.IDENTITY, Vector3(0, y, zb)))
		for s: float in [-1.0, 1.0]:
			# Ось x стены на повороте в четверть смотрит в -z.
			k.all(Blueprint._wall("log", d + OV * 2.0, H, turned.call(side), 0.15), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * w * 0.5, y, 0)))
			k.put(Blueprint._p("log", Vector3(s * w * 0.5, y + 0.075, 0), Vector3(d + OV * 2.0, 0.15, 0.32), PI * 0.5))
	else:
		var front := Transform3D(Basis.IDENTITY, Vector3(0, y, zf))
		var rear := Transform3D(Basis(Vector3.UP, PI), Vector3(0, y, zb))
		k.all(Arch.wall(skin, w, H, holes, paint), front)
		k.all(Arch.wall(skin, w, H, turned.call(back), paint), rear)
		for s: float in [-1.0, 1.0]:
			# Лицо в -z своей оси: справа поворот на -90, и x смотрит в +z; слева на +90, x смотрит в -z.
			var m := Transform3D(Basis(Vector3.UP, -s * PI * 0.5), Vector3(s * (w * 0.5 - Arch.T * 0.5), y, -over * 0.5))
			var mine: Array = side if s > 0.0 else turned.call(side)
			mine = mine.map(func(o: Array) -> Array: return [float(o[0]) + s * over * 0.5, float(o[1]) + s * over * 0.5, o[2], o[3]])
			k.all(Arch.wall(skin, d + over - Arch.T * 2.0, H, mine, paint), m)
			if framed:
				k.all(Arch.frame(d + over, H, mine), m, 0.2)
			if skin == "board":
				for z: float in [zf, zb]:
					k.put(Arch.up(s * (w * 0.5 - 0.08), y, y + H, z + signf(z) * 0.08, 0.30, {"paint": "f1e6d0", "nail": true}), y + 0.3)
		if framed:
			k.all(Arch.frame(w, H, holes), front, 0.2)
			k.all(Arch.frame(w, H, turned.call(back)), rear, 0.2)
	if over > 0.0:
		_jetty(k, h, y, over, f)
	if f == 0 and q.has("socle"):
		k.put(Arch.p("plaster", Vector3(0, y + 0.22, d * 0.5 + 0.02), Vector3(w + 0.08, 0.44, 0.05), 0.0, {"paint": q.socle, "nail": true}), y + 3.0)
		for s: float in [-1.0, 1.0]:
			k.put(Arch.p("plaster", Vector3(s * (w * 0.5 + 0.02), y + 0.22, 0), Vector3(d + 0.08, 0.44, 0.05), PI * 0.5, {"paint": q.socle, "nail": true}), y + 3.0)
	var door := _fit_front(k, h, f, fit, y, zf, thick, skin)
	k.on("fit", f)
	var plain: Dictionary = (h.look as Dictionary).duplicate()
	plain.bare = true
	for o: Array in back:
		k.put(Arch.window(Vector3((float(o[0]) + float(o[1])) * 0.5, y + (float(o[2]) + float(o[3])) * 0.5, zb), float(o[1]) - float(o[0]), float(o[3]) - float(o[2]), 0.0, 1, plain, thick), y + 0.2)
	for s: float in [-1.0, 1.0]:
		for o: Array in side:
			k.put(Arch.window(Vector3(s * (w * 0.5 - (0.0 if logs else Arch.T * 0.5)), y + (float(o[2]) + float(o[3])) * 0.5, (float(o[0]) + float(o[1])) * 0.5), float(o[1]) - float(o[0]), float(o[3]) - float(o[2]), PI * 0.5, int(s), plain, thick), y + 0.2)
	# Комната этажа для обстановки: где окна, где ходят, что занято лестницей.
	var inn := 0.16 if logs else Arch.T
	var seen := holes.map(func(o: Array) -> Array: return [(float(o[0]) + float(o[1])) * 0.5, zf, float(o[1]) - float(o[0]), y + float(o[2]), y + float(o[3])])
	for o: Array in back:
		seen.append([(float(o[0]) + float(o[1])) * 0.5, zb, float(o[1]) - float(o[0]), y + float(o[2]), y + float(o[3])])
	for s: float in [-1.0, 1.0]:
		for o: Array in side:
			seen.append([s * w * 0.5, (float(o[0]) + float(o[1])) * 0.5, float(o[1]) - float(o[0]), y + float(o[2]), y + float(o[3])])
	var room := {"c": Vector3(0, y + 0.06, 0), "half": Vector2(w * 0.5 - inn, d * 0.5 - inn), "door": door, "use": "shop" if fit.any(func(e: Array) -> bool: return e[0] == "shop") else "live", "holes": seen, "busy": [], "high": H - 0.15,
		"keep": fit.filter(func(e: Array) -> bool: return e[0] == "way").map(func(e: Array) -> Vector3: return Vector3(e[1], y + 0.06, zf))}
	if h.stair:
		_by_stairs(h, room, y, f)
	h.rooms.append(room)
	if f == 0 and q.has("cross") and not h.open:
		_cross(k, h, y, door)
	h.blocks.append([Rect2(-w * 0.5, -d * 0.5 - over, w, d + over), y, y + H, _shade(skin, paint), 28.0 if skin == "ashlar" else Trims.FLAT if skin.begins_with("brick") else 12.0 if skin in ["log", "board"] else 30.0, 0.0, "z", skin])


## Место лестницы в комнате: ничем не занимать; наверх входят через лаз.
static func _by_stairs(h: Dictionary, room: Dictionary, y: float, f: int) -> void:
	var sx: Vector2 = h.sx
	var z0 := float(h.sz) - 0.55
	room.busy.append(Rect2(sx.y - (0.95 if f > 0 else 0.1), z0, RUN + (1.05 if f > 0 else 0.1) + 0.95, 1.05))
	var last: bool = f >= int(h.floors) - 1 and (float(h.mez) <= 0.0 or f > 0)
	room.free = [] if last and f == 0 else [Rect2(sx.y - 0.9, float(h.sz) - 1.65, RUN + 1.9, 1.1)] if not last and f > 0 else [Rect2(sx.x - 0.2, float(h.sz) - 1.65, 1.2, 1.1)] if f == 0 else [Rect2(sx.y - 0.95, float(h.sz) - 1.65, 1.1, 1.1)]
	if f > 0:
		room.hatch = Vector2((sx.x + sx.y) * 0.5, h.sz)
		room.start = Vector3(sx.y - 0.42, y + 0.06, float(h.sz) - 0.75)


## Окна и двери фасада. Возвращает порог входной двери (или середину фасада, если её на этаже нет).
static func _fit_front(k: Arch.Pack, h: Dictionary, f: int, fit: Array, y: float, z: float, thick: float, skin: String) -> Vector3:
	var q: Dictionary = h.q
	var look: Dictionary = h.look
	var door := Vector3(0, y + 0.06, z)
	k.on("fit", f)
	for e: Array in fit:
		var x: float = e[1]
		var o: Dictionary = look.duplicate()
		var mid := Vector3(x, y + (float(e[3]) + float(e[4])) * 0.5, z)
		match str(e[0]):
			"window":
				var room := minf(x - float(e[2]) * 0.5 + float(h.w) * 0.5, float(h.w) * 0.5 - x - float(e[2]) * 0.5)
				for n: Array in fit:
					if n[1] != x:
						room = minf(room, (absf(float(n[1]) - x) - float(n[2]) * 0.5 - float(e[2]) * 0.5) * (0.5 if n[0] == "window" else 1.0) - 0.05)
				if room < float(e[2]) * 0.48 + 0.14:
					o.bare = true  # ставням негде встать
				k.put(Arch.window(mid, e[2], float(e[4]) - float(e[3]), 0.0, -1, o, thick), y + 0.2)
			"shop":
				o.erase("leaf")
				o.lat = "grid"
				o.cap = "ledge"
				k.put(Arch.window(mid, e[2], float(e[4]) - float(e[3]), 0.0, -1, o, thick), y + 0.2)
			_:
				var main: bool = e[0] == "door"
				# На балкон богатого дома - створки со стеклом, у бедного - простая дощатая дверь.
				var glass: bool = int(q.rich) > 1 and skin != "mud" if not main else q.has("glass")
				var od := {"style": "glass" if glass else "panel" if int(q.rich) > 1 else "plank", "leaf": h.leaf if not h.logs else "b9783f", "rim": look.rim if not h.logs else "c99a5c", "cap": "pediment" if main and q.has("portal") else "lintel" if skin == "mud" else ""}
				for one: Array in Arch.door(Vector3(x, y, z), e[2], DOOR, 0.0, od, thick):
					k.put(one, y)
				if main:
					door = Vector3(x, y + 0.06, z)
	return door


## Поперечная стена: сени от горницы, у пятистенка - две комнаты. Проём в ней ближе к фасаду.
static func _cross(k: Arch.Pack, h: Dictionary, y: float, door: Vector3) -> void:
	var w: float = h.w
	var d: float = h.d
	var x := snappedf((float(h.q.cross) - 0.5) * w, 0.01)
	if absf(door.x - x) < 1.0:
		x = door.x - 1.0 if x < door.x else door.x + 1.0
	var inn := 0.16 if h.logs else Arch.T
	var gap := [-d * 0.5 + 1.15, -d * 0.5 + 2.15, 0.0, 2.05]
	k.on("wall", 0)
	k.all(Arch.wall("log" if h.logs else "plaster", d - inn * 2.0, float(h.H), [gap]), Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(x, y, 0)))
	var r: Dictionary = h.rooms.pop_back()
	var x0 := -w * 0.5 + inn
	var x1 := w * 0.5 - inn
	var left: Dictionary = r.duplicate(true)
	var right: Dictionary = r.duplicate(true)
	left.c = Vector3((x0 + x - 0.16) * 0.5, y + 0.06, 0)
	left.half = Vector2((x - 0.16 - x0) * 0.5, d * 0.5 - inn)
	right.c = Vector3((x + 0.16 + x1) * 0.5, y + 0.06, 0)
	right.half = Vector2((x1 - x - 0.16) * 0.5, d * 0.5 - inn)
	var mid := Vector3(x, y + 0.06, (float(gap[0]) + float(gap[1])) * 0.5)
	var near := right if door.x > x else left  # куда входят с улицы
	var far := left if door.x > x else right
	near.keep = [mid]
	near.use = "hall" if (near.half as Vector2).x < 1.3 else "live"
	far.door = mid
	far.inner = true
	for one: Dictionary in [left, right]:
		one.holes = (one.holes as Array).filter(func(o: Array) -> bool: return absf(float(o[0]) - (one.c as Vector3).x) < (one.half as Vector2).x + 0.3)
	h.rooms.append_array([near, far])


## Перекрытие с проёмом над лестницей у задней стены.
static func _floor(k: Arch.Pack, h: Dictionary, y: float, f: int) -> void:
	k.on("floor", f)
	var w: float = h.w
	var d: float = h.d
	var sx: Vector2 = h.sx
	var x0 := -w * 0.5 + Arch.T * 0.7
	var x1 := w * 0.5 - Arch.T * 0.7
	var z0 := -d * 0.5 - _over(h, f) + Arch.T * 0.7
	var z1 := d * 0.5 - Arch.T * 0.7
	var cut := float(h.sz) - 0.50
	k.put(Arch.p("plank", Vector3(0, y, (z0 + cut) * 0.5), Vector3(x1 - x0, 0.11, cut - z0)))
	k.put(Arch.p("plank", Vector3((x0 + sx.y) * 0.5, y, (cut + z1) * 0.5), Vector3(sx.y - x0, 0.11, z1 - cut)))
	var e := sx.x - 0.10 if float(h.mez) <= 0.0 else sx.x + 0.05
	if x1 - e > 0.25:
		k.put(Arch.p("plank", Vector3((x1 + e) * 0.5, y, (cut + z1) * 0.5), Vector3(x1 - e, 0.11, z1 - cut)))
	# Матицы под полом и обвязка у проёма.
	for i in 3:
		k.put(Arch.p("beam", Vector3((i - 1) * w * 0.27, y - 0.13, (z0 + cut) * 0.5), Vector3(cut - z0 + 0.1, 0.15, 0.16), PI * 0.5, {"nail": true}), y - 0.5)
	k.put(Arch.p("beam", Vector3(0, y - 0.13, cut), Vector3(x1 - x0 + 0.1, 0.15, 0.14), 0.0, {"nail": true}), y - 0.6)
	k.put(Arch.rail(Vector3(sx.y + 0.05, y + 0.06, cut - 0.06), Vector3(e, y + 0.06, cut - 0.06), "plain"), y + 0.2)


## Свес верхнего этажа: концы балок и толстый брус по ним.
static func _jetty(k: Arch.Pack, h: Dictionary, y: float, over: float, f: int) -> void:
	k.on("wall", f)
	var w: float = h.w
	var z := -float(h.d) * 0.5 - over
	var n := roundi(w / 0.95)
	for i in n:
		k.put(Arch.p("beam", Vector3(((i + 0.5) / n - 0.5) * w, y - 0.12, z + 0.42), Vector3(1.1, 0.25, 0.24), PI * 0.5, {"paint": Arch.DARK, "nail": true, "cab": 6}), y - 0.6)
	k.put(Arch.p("beam", Vector3(0, y + 0.02, z - 0.03), Vector3(w + 0.10, 0.22, 0.20), 0.0, {"paint": Arch.DARK, "frame": -1, "nail": true}), y - 0.5)


static func _piles(k: Arch.Pack, h: Dictionary) -> void:
	k.on("floor", 0)
	var w: float = h.w
	var d: float = h.d
	var lift: float = h.lift
	var nx := maxi(2, roundi(w / 2.4))
	for z: float in [-d * 0.5 - float(h.fore) + 0.14, -d * 0.5 + 0.12, 0.0, d * 0.5 - 0.12]:
		for i in nx + 1:
			k.put(Arch.up(lerpf(-w * 0.5 + 0.14, w * 0.5 - 0.14, float(i) / nx), -0.9, lift - 0.28, z, 0.22), -4.0)
		k.put(Arch.p("beam", Vector3(0, lift - 0.18, z), Vector3(w + 0.3, 0.20, 0.20), 0.0, {"nail": true}), -3.0)
	k.put(Arch.p("plank", Vector3(0, lift - 0.04, 0), Vector3(w + 0.1, 0.08, d + 0.1), 0.0, {"nail": true}), -2.0)


# --- крыша


static func _cover(k: Arch.Pack, h: Dictionary) -> void:
	var q: Dictionary = h.q
	var w: float = h.w
	var d: float = h.d
	var top: float = h.top
	var rise: float = h.rise
	var skin := _skin(h, 9)
	var jet := _over(h, int(h.floors) - 1)
	if h.mat == "flat":
		_terrace(k, h)
		return
	var small: Dictionary = (h.look as Dictionary).duplicate()
	small.erase("leaf")
	small.bare = true
	if small.cap in ["carved", "pediment", "arch", "brow"]:
		small.cap = ""
	var verge := float(q.get("verge", 0.45))
	var o := {"ridge": q.ridge, "eave": q.get("eave", 0.5), "verge": [verge, minf(0.45, verge)], "skin": skin, "paint": h.paint if skin in ["plaster", "board", "mud"] else "", "tone": h.tile, "curb": q.has("curb"), "step": q.has("stepped")}
	if h.logs:
		o.cap = "horse" if q.has("horse") else "log"
	if q.has("barge"):
		o.barge = "ead9b4" if h.logs else "f1e6d0"
	if q.has("frame"):
		o.dark = Arch.DARK
	if float(h.mez) > 0.0:
		_mezonin(k, h, o)
	else:
		var kk := Arch.Pack.new()
		Arch.roof(kk, h.mat, w if q.ridge == "z" else d + jet, d + jet if q.ridge == "z" else w, top, rise, o)
		_join(k, kk, Vector3(0, 0, -jet * 0.5))
	if q.ridge == "x" and q.has("dorm"):
		var n := int(q.dorm)
		var curb := q.has("curb")
		var steep := rise / ((d + jet) * 0.5) if not curb else rise * 0.68 / 0.80
		var back := 0.55 if not curb else 0.14
		var pale: String = h.paint if skin == "plaster" else "efe2c8"
		for i in n:
			Arch.dormer(k, Vector3((i + 0.5 - n * 0.5) * w / n * 0.92, top + back * steep + 0.12, -d * 0.5 - jet + back), 0.72, 1.05, steep, h.mat, pale, small, h.tile)
	if q.has("gwin"):
		# Окно в щипце: чердак жилой.
		k.on("fit", int(h.floors) - 1)
		var g := Arch.window(Vector3(0, top + rise * 0.30, -d * 0.5 - jet - 0.05), 0.66, 0.84, 0.0, -1, small, 0.16)
		g[3].nail = true
		g[3].perch = 1  # накладное окно ничего не держит и само висит на стене
		k.put(g, top + 1.0)
	if q.has("hoist"):
		k.on("roof")
		k.put(Arch.p("beam", Vector3(0, top + rise * 0.76, -d * 0.5 - jet - 0.42), Vector3(1.5, 0.17, 0.17), PI * 0.5, {"paint": Arch.DARK, "nail": true}), 70.0)
	if q.has("cornice"):
		k.on("roof")
		for s: float in [-1.0, 1.0]:
			k.put(["plaster", Transform3D(Basis(Vector3.UP, 0.0 if s < 0.0 else PI), Vector3(0, top - 0.14, s * (d * 0.5 + 0.12))), Vector3(w + 0.24, 0.32, 0.30), {"trim": Trims.tag("cornice", w, 0.24, 60), "paint": "f3ead6", "nail": true}], -3.0)
	if float(h.mez) <= 0.0:
		(h.blocks[-1] as Array)[5] = rise
		(h.blocks[-1] as Array)[6] = q.ridge
		(h.blocks[-1] as Array).append_array([q.has("curb"), Arch.T if q.has("stepped") else 0.0])


static func _join(k: Arch.Pack, from: Arch.Pack, at: Vector3, more := 0.0, stage := "") -> void:
	for e: Array in from.out:
		e[1] = Transform3D(Basis.IDENTITY, at) * (e[1] as Transform3D)
		e[6] = float(e[6]) + more
		if stage != "":
			e[4] = stage
			(e[3] as Dictionary).nail = true
		k.out.append(e)


## Плоская крыша: брёвна торчат из стены, сверху глина, по краю стенка по пояс.
static func _terrace(k: Arch.Pack, h: Dictionary) -> void:
	k.on("roof")
	var w: float = h.w
	var d: float = h.d
	var top: float = h.top
	var paint: String = h.paint
	var n := roundi(w / 0.72)
	for i in n:
		k.put(Blueprint._p("log", Vector3(((i + 0.5) / n - 0.5) * (w - 0.5), top + 0.13, 0), Vector3(d + 0.75, 0.27, 0.27), PI * 0.5))
	for i in 3:
		k.put(Arch.p("adobe", Vector3(0, top + 0.29, (i - 1) * d / 3.0), Vector3(w - 0.02, 0.08, d / 3.0 + 0.02)), 20.0)
	for s: float in [-1.0, 1.0]:
		k.put(Arch.p("plaster", Vector3(0, top + 0.43, s * (d * 0.5 - 0.12)), Vector3(w, 0.86, 0.24), 0.0, {"paint": paint}), 21.0)
		k.put(Arch.p("plaster", Vector3(s * (w * 0.5 - 0.12), top + 0.43, 0), Vector3(d - 0.48, 0.86, 0.24), PI * 0.5, {"paint": paint}), 21.0)
		for z: float in [-1.0, 1.0]:
			k.put(Arch.p("plaster", Vector3(s * (w * 0.5 - 0.12), top + 0.98, z * (d * 0.5 - 0.12)), Vector3(0.34, 0.30, 0.34), 0.0, {"paint": paint}), 22.0)
	h.blocks.append([Rect2(-w * 0.5, -d * 0.5, w, d), top, top + 0.85, _shade("mud", paint), 30.0, 0.0, "z", "mud"])


## Мезонин: светёлка над серединой дома во всю глубину, со своим щипцом и балконом. Скаты главной крыши - по обе стороны.
static func _mezonin(k: Arch.Pack, h: Dictionary, o: Dictionary) -> void:
	var w: float = h.w
	var d: float = h.d
	var top: float = h.top
	var mez: float = h.mez
	var skin := _skin(h, 9)
	const HIGH := 2.35
	var part := (w - mez) * 0.5
	for s: float in [-1.0, 1.0]:
		var kk := Arch.Pack.new()
		var oo: Dictionary = o.duplicate()
		oo.verge = [0.45, 0.0] if s < 0.0 else [0.0, 0.45]
		Arch.roof(kk, h.mat, d, part, top, h.rise, oo)
		_join(k, kk, Vector3(s * (mez + part) * 0.5, 0, 0))
	k.on("wall", 1)
	var zf := -d * 0.5 + Arch.T * 0.5
	k.all(Arch.wall(skin, mez, HIGH, [[-0.68, 0.68, 0.0, 2.05]], h.paint), Transform3D(Basis.IDENTITY, Vector3(0, top, zf)))
	k.all(Arch.wall(skin, mez, HIGH, [[-0.4, 0.4, 0.95, 1.95]], h.paint), Transform3D(Basis(Vector3.UP, PI), Vector3(0, top, -zf)))
	for s: float in [-1.0, 1.0]:
		k.all(Arch.wall(skin, d - Arch.T * 2.0, HIGH, [], h.paint), Transform3D(Basis(Vector3.UP, -s * PI * 0.5), Vector3(s * (mez * 0.5 - Arch.T * 0.5), top, 0)))
		k.put(Arch.up(s * (mez * 0.5 - 0.08), top, top + HIGH, -d * 0.5 - 0.02, 0.18, {"paint": "f1e6d0", "nail": true}), top)
	_floor(k, h, top, 1)
	var kr := Arch.Pack.new()
	var oz: Dictionary = o.duplicate()
	oz.merge({"ridge": "z", "verge": [0.55, 0.35], "eave": 0.40, "barge": "f1e6d0"}, true)
	Arch.roof(kr, h.mat, mez, d, top + HIGH, mez * 0.36, oz)
	_join(k, kr, Vector3.ZERO, 40.0)
	k.on("fit", 1)
	for one: Array in Arch.door(Vector3(0, top, zf), 1.36, 2.05, 0.0, {"style": "glass", "leaf": h.leaf, "rim": "f3ead6", "cap": ""}, 0.42):
		k.put(one, top)
	var bare: Dictionary = (h.look as Dictionary).duplicate()
	bare.bare = true
	k.put(Arch.window(Vector3(0, top + 1.45, -zf), 0.8, 1.0, 0.0, 1, bare, 0.42), top + 0.2)
	Arch.balcony(k, 0.0, top, -d * 0.5, 2.9, 1.15, {"rail": "turned", "wood": "f1e6d0"}, 1)
	var room := {"c": Vector3(0, top + 0.06, 0), "half": Vector2(mez * 0.5 - Arch.T, d * 0.5 - Arch.T), "door": Vector3(0, top + 0.06, zf), "use": "live", "holes": [[0.0, -zf, 0.8, top + 0.95, top + 1.95]], "keep": [Vector3(0, top + 0.06, zf)], "high": HIGH, "busy": []}
	_by_stairs(h, room, top, 1)
	h.rooms.append(room)
	h.blocks[-1][5] = h.rise
	h.blocks[-1][6] = "x"
	h.blocks.append([Rect2(-mez * 0.5, -d * 0.5, mez, d), top, top + HIGH, _shade(skin, h.paint), 12.0, mez * 0.36, "z", skin])


# --- перед фасадом


static func _fore(k: Arch.Pack, h: Dictionary) -> void:
	var q: Dictionary = h.q
	var w: float = h.w
	var H: float = h.H
	var lift: float = h.lift
	var front := -float(h.d) * 0.5
	var deep: float = h.fore
	var roof: String = h.mat if h.mat != "flat" else "shingle"
	var tile: String = h.tile
	var x := (h.rooms[0].door as Vector3).x
	var wood := "" if h.logs or int(q.rich) < 2 else "f3ead6"
	var rails := str(q.get("rail", "turned"))
	match str(q.get("porch", "")):
		"hood":
			k.on("porch", 0)
			for s: float in [-1.0, 1.0]:
				k.put(Arch.bar(Vector3(x + s * 0.80, 1.95, front - 0.02), Vector3(x + s * 0.80, 2.40, front - 0.60), Vector2(0.11, 0.10), Arch.tint({"nail": true}, wood)), 79.0)
			Arch.lean(k, x - 1.05, x + 1.05, front, 0.75, 2.76, 2.44, roof if roof != "thatch" else "shingle", tile)
		"porch":
			_porch(k, h, x, front, deep, roof, tile, wood, rails)
		"veranda":
			var kk := Arch.Pack.new()
			Arch.gallery(kk, -w * 0.5, w * 0.5, front, deep, H, 1, [x - 0.78, x + 0.78], 2.52, {"pillar": "beam" if int(q.rich) == 0 else "post", "rail": rails, "wood": wood})
			Arch.lean(kk, -w * 0.5 - 0.25, w * 0.5 + 0.25, front, deep, 2.98, 2.46, roof, tile)
			kk.put(Arch.p("plank", Vector3(0, 0.0, front - deep * 0.5), Vector3(w, 0.08, deep), 0.0, {"nail": true}), 1.0)
			_join(k, kk, Vector3(0, lift, 0), 0.0, "porch")
			if lift > 0.0:
				k.on("porch", 0)
				k.all(Blueprint.stairs(Vector3(x, -0.30, front - deep - 2.05), Vector3(x, lift + 0.04, front - deep + 0.02), 1.15), Transform3D.IDENTITY, 1.0)
		"gallery":
			var kk := Arch.Pack.new()
			Arch.gallery(kk, -w * 0.5, w * 0.5, front, deep, H, 2, [x - 0.85, x + 0.85], H * 2.0 - 0.16, {"pillar": "column", "rail": rails, "wood": "f3ead6", "open": true})
			Arch.lean(kk, -w * 0.5 - 0.25, w * 0.5 + 0.25, front, deep, H * 2.0 + 0.34, H * 2.0 - 0.16, roof, tile)
			_join(k, kk, Vector3.ZERO, 0.0, "porch")
		"portico":
			_portico(k, h, front, deep, roof, tile)
	if q.has("balc"):
		var wide := float(q.balc)
		Arch.balcony(k, 0.0, H, front, wide, 1.15 if wide < 5.0 else 1.25, {"rail": rails, "wood": wood}, 1)
		if q.has("awn"):
			for s: float in [-1.0, -0.33, 0.33, 1.0]:
				k.put(Arch.pillar(s * (wide * 0.5 - 0.10), H + 0.08, H + 2.32, front - 1.17, "post", wood, 0.16), 6.0)
			k.put(Arch.p("beam", Vector3(0, H + 2.38, front - 1.17), Vector3(wide, 0.14, 0.14), 0.0, Arch.tint({"nail": true}, wood)), 7.0)
			Arch.lean(k, -wide * 0.5 - 0.1, wide * 0.5 + 0.1, front, 1.3, H + 2.72, H + 2.48, "shingle")
	if q.has("awning"):
		k.on("porch", 0)
		var gx := -(w - 0.5) * 0.25
		k.put(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.34), Vector3(gx, 2.52, front - 0.62)), Vector3(2.2, 0.05, 1.3), {"paint": ["c94f3a", "4f8f8a", "e0a93c", "6d8f5a"][h.tone], "awn": [0, 1, 2, 1][h.tone], "cab": 20}], 9.0)
		for s: float in [-0.95, 0.95]:
			k.put(Arch.bar(Vector3(gx + s, 1.90, front), Vector3(gx + s, 2.24, front - 1.16), Vector2(0.08, 0.08), {"nail": true, "cab": 8}), 8.5)
			k.put(Arch.bar(Vector3(gx + s, 2.70, front + 0.02), Vector3(gx + s, 2.26, front - 1.20), Vector2(0.08, 0.08), {"nail": true, "cab": 8}), 8.6)
		k.put(Arch.p("table", Vector3(gx, 0.38, front - 0.62), Vector3(1.7, 0.76, 0.7)), 2.0)
		k.put(ShopPlan.board("goods", Vector3(w * 0.5 - 0.45, 2.70, front)), 8.0)
	if q.has("bank"):
		# Завалинка: глиняная лавка вдоль стены по обе стороны двери.
		k.on("porch", 0)
		for r: Vector2 in [Vector2(-w * 0.5 + 0.05, x - 0.75), Vector2(x + 0.75, w * 0.5 - 0.05)]:
			if r.y - r.x > 0.5:
				k.put(Arch.p("plaster", Vector3((r.x + r.y) * 0.5, 0.18, front - 0.20), Vector3(r.y - r.x, 0.44, 0.40), 0.0, {"paint": q.socle}), 1.0)
	# Свет у входа.
	k.on("fit", 0)
	if str(q.get("porch", "")) in ["", "hood"] and int(q.rich) > 0 and not h.logs:
		var side := -1.0 if x > -w * 0.5 + 1.6 else 1.0
		k.put(Arch.p("lantern_wall", Vector3(x + side * (0.90 if not q.has("portal") else 1.0), lift + 1.95, front - 0.13), Vector3(0.14, 0.4, 0.26), 0.0, {"on": true, "watch": true}), 50.0)


## Крыльцо избы: помост, точёные столбы, перила и своя двускатная кровелька щипцом на улицу.
static func _porch(k: Arch.Pack, h: Dictionary, x: float, front: float, deep: float, roof: String, tile: String, wood: String, rails: String) -> void:
	const HW := 1.15
	var logs: bool = h.logs
	k.on("porch", 0)
	k.put(Arch.p("plank", Vector3(x, 0.01, front - deep * 0.5 - 0.1), Vector3(HW * 2.0, 0.08, deep - 0.2), 0.0, {"nail": true}), 2.0)
	for s: float in [-1.0, 1.0]:
		var px := x + s * (HW - 0.10)
		k.put(Arch.pillar(px, 0.04, 2.24, front - deep + 0.18, "post", wood), 3.0)
		k.put(Arch.rail(Vector3(px, 0.05, front - deep + 0.28), Vector3(px, 0.05, front - 0.20), rails, wood), 4.0)
		k.put(Arch.p("beam", Vector3(px, 2.32, front - deep * 0.5), Vector3(deep, 0.16, 0.16), PI * 0.5, Arch.tint({"nail": true}, wood)), 5.0)
	k.put(Arch.p("beam", Vector3(x, 2.32, front - deep + 0.18), Vector3(HW * 2.0, 0.16, 0.16), 0.0, Arch.tint({"nail": true}, wood)), 5.0)
	var kk := Arch.Pack.new()
	Arch.roof(kk, roof, HW * 2.0, deep - 0.1, 2.40, HW * 0.62, {"eave": 0.22, "verge": [0.26, 0.0], "skin": "board", "paint": wood if wood != "" else "b98a58", "tone": tile, "cap": "log" if logs else "", "barge": "ead9b4" if logs else "f1e6d0"})
	kk.out = kk.out.filter(func(e: Array) -> bool: return e[0] != "plaster" or (e[1] as Transform3D).origin.z < 0.0)
	_join(k, kk, Vector3(x, 0, front - deep * 0.5), 10.0, "porch")


## Портик: четыре колонны в два этажа, антаблемент и треугольный фронтон. Под ним балкон.
static func _portico(k: Arch.Pack, h: Dictionary, front: float, deep: float, mat: String, tile: String) -> void:
	const HW := 2.75
	const PALE := "f6f0e2"
	var H: float = h.H
	var y1 := H * 2.0 - 0.25
	k.on("porch", 0)
	for x: float in [-HW + 0.25, -1.0, 1.0, HW - 0.25]:
		k.put(Arch.pillar(x, 0.0, y1, front - deep + 0.35, "column", PALE, 0.52), 1.0)
	k.put(Arch.p("plaster", Vector3(0, y1 + 0.17, front - deep + 0.35), Vector3(HW * 2.0, 0.34, 0.42), 0.0, {"paint": PALE}), 5.0)
	for s: float in [-1.0, 1.0]:
		k.put(Arch.p("plaster", Vector3(s * (HW - 0.20), y1 + 0.17, front - deep * 0.5 + 0.27), Vector3(deep - 0.55, 0.34, 0.40), PI * 0.5, {"paint": PALE}), 6.0)
	k.put(["plaster", Transform3D(Basis.IDENTITY, Vector3(0, y1 + 0.24, front - deep + 0.02)), Vector3(HW * 2.0 + 0.3, 0.30, 0.30), {"trim": "cornice:22", "paint": PALE, "nail": true}], 7.0)
	var kk := Arch.Pack.new()
	Arch.roof(kk, mat, HW * 2.0, deep + 1.6, y1 + 0.34, HW * 0.46, {"eave": 0.30, "verge": [0.25, 0.0], "skin": "plaster", "paint": "f3e6cb", "tone": tile})
	kk.out = kk.out.filter(func(e: Array) -> bool: return e[0] != "plaster" or (e[1] as Transform3D).origin.z < 0.0)
	_join(k, kk, Vector3(0, 0, front - deep * 0.5 + 0.95), 10.0, "porch")
	Arch.balcony(k, 0.0, H, front, 3.2, 1.15, {"rail": "turned", "wood": PALE}, 1)


## Сперва очаги, по ним трубы: дымоход стоит на кожухе или на печи и идёт прямо вверх сквозь все этажи и кровлю. Наверху камин ставят
## только у того же дымохода, иначе комната без огня, а его место занято кладкой.
static func _chimneys(k: Arch.Pack, h: Dictionary) -> void:
	var q: Dictionary = h.q
	var kind := str(q.get("chim", "stove"))
	var flat: bool = h.mat == "flat"
	if kind == "" and not flat:
		return
	var w: float = h.w
	var top: float = h.top
	var skin := _skin(h, 0)
	if not skin.begins_with("brick"):
		skin = "brick_red" if skin == "board" or q.has("frame") else "ashlar"
	if flat:
		skin = "brick_yellow"
	var crest := top + (1.25 if flat else float(h.rise) + 0.75)
	for f: Dictionary in _hearths(h):
		var at: Vector2 = f.at
		if kind == "side" and absf(f.n.x) > 0.5 and absf(at.x) > w * 0.5 - 1.2:
			# Дымоход снаружи на торце: широкий у земли, уже кверху, а очаг прямо за стеной.
			var x := signf(at.x) * (w * 0.5 + 0.30)
			k.on("wall", 0)
			for s: Array in [[-1.4, 1.9, 1.5, 0.72], [1.9, top + 0.3, 1.0, 0.66]]:
				var hh := float(s[1]) - float(s[0])
				k.put(Arch.p("ashlar", Vector3(x, float(s[0]) + hh * 0.5, at.y), Vector3(float(s[3]), hh, float(s[2])), 0.0, {"pipe": true}), maxf(0.6, 1.0 + float(s[0])))
			Arch.chimney(k, x, at.y, top + 0.3, crest, "ashlar", 0.66)
		else:
			Arch.chimney(k, at.x, at.y, float(f.from), crest, skin, 0.62, float(f.deep), atan2(f.n.x, f.n.y), float(f.y) < 0.5)


const HOOD := 2.24  # верх кожуха над полом
const STOVE := 0.92  # верх печи


## Очаги дома снизу вверх: [{at - середина дымохода, n - к стене, from - откуда кладка}]. Комнатам записывает, где их огонь (at_fire),
## что огня нет (cold) и где стоит чужой дымоход (busy): обстановка потом считается по этому же.
static func _hearths(h: Dictionary) -> Array:
	var out := []
	var way := ways(h)
	var rich := mini(int(h.q.rich), 2)
	var gable: bool = str(h.q.get("chim", "")) in ["side", "two"]
	for i in (h.rooms as Array).size():
		var r: Dictionary = h.rooms[i]
		if r.use == "hall":
			continue
		var y: float = (r.c as Vector3).y
		r.gable = gable
		r.over = (h.rooms as Array).filter(func(o: Dictionary) -> bool: return (o.c as Vector3).y > y + 1.0).reduce(func(a: Array, o: Dictionary) -> Array: return a + (o.holes as Array), [])
		var mine := out.filter(func(f: Dictionary) -> bool: return float(f.y) < y - 1.0)
		var try := func(at: Vector2) -> Dictionary:
			var one := r.duplicate()
			if at != Vector2.INF:
				one.at_fire = at
			if i > 0 and not one.has("inner"):
				one.use = "bed"
				one.erase("door")
			var f := Rooms.fire(one, way, rich, int(h.tone) + i * 7)
			if f.is_empty():
				return {}
			var t: Transform3D = f.t
			var n := Vector2(t.basis.z.x, t.basis.z.z).normalized()
			var p := Vector2(t.origin.x, t.origin.z)
			if f.kind == "stove":
				# У печи своя труба из камня, до 3,8 м: кладка надевается прямо на неё.
				return {"fire": p, "at": p + n * 0.20 + Vector2(t.basis.x.x, t.basis.x.z) * 0.18, "n": n, "y": y, "from": y + STOVE, "deep": 0.62}
			return {"fire": p, "at": p + n * 0.27, "n": n, "y": y, "from": y + HOOD, "deep": 0.46}
		var got := {}
		if mine.is_empty():
			got = try.call(Vector2.INF)
			if not got.is_empty():
				r.at_fire = got.fire
				out.append(got)
			else:
				r.cold = true
			continue
		for f: Dictionary in mine:
			got = try.call(f.fire)
			if not got.is_empty() and (got.at as Vector2).distance_to(f.at) < 0.25 and (got.n as Vector2).dot(f.n) > 0.9:
				r.at_fire = f.fire
				break
			got = {}
		if got.is_empty():
			r.cold = true
		for f: Dictionary in mine:
			if got.is_empty() or (f.fire as Vector2) != r.at_fire:
				var e := Vector2(0.34, 0.26) if absf((f.n as Vector2).y) > 0.5 else Vector2(0.26, 0.34)
				(r.busy as Array).append(Rect2((f.at as Vector2) - e, e * 2.0))
	return out


## Чей уклад у обстановки этого дома.
static func ways(h: Dictionary) -> String:
	var skin := str(h.skins[0])
	return "stilt" if float(h.lift) > 0.0 else "wood" if skin in ["log", "board"] else "adobe" if skin == "mud" else "town" if "city" in h.q.at else "stone"
