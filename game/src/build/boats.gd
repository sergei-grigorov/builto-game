class_name Boats
extends Node3D
## Шлюпки больших судов: сколько и каких положено по истории, где они стоят и как их берут. Пока шлюпка не нужна, она одна деталь
## судна с общей на всех сеткой. Понадобилась (на берег, спасаться, просто покататься) - становится настоящей лодкой на том же месте.
## Самые большие стоят на рострах - балках над палубой между фок- и грот-мачтой, их поднимают реями. С конца 18 века ещё по одной
## висит на шлюпбалках у бизани с каждого борта и одна за кормой.

const NEAR := 26.0  # ближе шлюпка нарисована подробно
const SKID := 2.12  # ростры выше роста: под ними ходят и грузят
const SIZE: Dictionary = {"longboat": Vector3(9.0, 1.3, 2.80), "dinghy": Vector3(5.6, 0.85, 1.95), "boat": Vector3(4.4, 0.8, 1.75)}  # длина, высота, ширина

static var _mesh := {}  # [вид, вблизи ли] -> сетка
static var _room := {}  # вид -> сколько человек садится

var piece: Build.Piece


# --- сколько положено


## Шлюпки судна: [[вид, где], ...], первой самая большая. Где: "boom" - на рострах, "side" - на балках у борта, "stern" - за кормой.
## Чертёж может назвать свои в "boats"; иначе решают размер и число пушечных палуб.
static func order(c: Dictionary) -> Array:
	if c.has("boats"):
		return c.boats
	var L := float(c.l)
	var masts := (c.get("masts", []) as Array).size()
	var guns := int(c.get("guns", 0))
	var name := str(c.get("name", ""))
	if L < 12.0 or c.has("rows"):
		return []  # тендер и шлюп водят свой ялик на буксире, на палубе ему места нет
	if str(c.get("age", "")) == "early" or name in ["galleon", "fluyt"]:
		# До шлюпбалок: одна-две на палубе, большую чаще вели на буксире.
		return [["dinghy", "boom"]] if L < 22.0 else [["longboat", "boom"], ["dinghy", "boom"]]
	if L < 16.0:
		return [["boat", "stern"]]
	if masts < 3 or L < 26.0:
		return [["dinghy", "boom"], ["boat", "stern"]]
	if L < 34.0:
		return [["longboat", "boom"], ["dinghy", "side"], ["dinghy", "side"], ["boat", "stern"]]
	if L < 42.0 or guns < 2 or name == "indiaman":
		return [["longboat", "boom"], ["dinghy", "boom"], ["dinghy", "side"], ["dinghy", "side"], ["boat", "stern"]]
	return [["longboat", "boom"], ["dinghy", "boom"], ["dinghy", "boom"], ["dinghy", "side"], ["dinghy", "side"], ["boat", "stern"]]


# --- где стоят


## Поставить шлюпки по списку: ростры, шлюпбалки и сами лодки. Возвращает детали [вещь, место, размер, данные] в осях киля.
## all - что уже стоит на судне, masts - места мачт вдоль киля от носа к корме.
static func plan(s: Yard.Ship, all: Array, list: Array) -> Array:
	var out := []
	var masts: Array = s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow").map(func(p: Build.Piece) -> float: return float(p.data.get("x", p.xf.origin.x)))
	masts.sort()
	masts.reverse()
	var boom: Array = list.filter(func(q: Array) -> bool: return q[1] == "boom").map(func(q: Array) -> String: return q[0])
	if not boom.is_empty() and not masts.is_empty():
		out.append_array(_booms(s, all, masts, boom))
	var side := 1.0
	for q: Array in list:
		if q[1] == "side":
			out.append_array(_side(s, all, str(q[0]), side))
			side = -side
		elif q[1] == "stern":
			out.append_array(_stern(s, all, str(q[0])))
	return out


static func _boat(s: Yard.Ship, kind: String, at: Transform3D, how: String) -> Array:
	return ["plank", at, SIZE[kind], {"form": "boat", "kind": kind, "how": how, "keel": s.rid, "n": 20}]


## Верхняя открытая палуба у этого места.
static func _deck(s: Yard.Ship, x: float) -> float:
	var y := 0.0
	for p in s.decks:
		if float(p.data.at[0]) - 0.05 <= x and float(p.data.at[1]) + 0.05 >= x:
			y = maxf(y, float(p.data.y))
	return y + Shaped.KEEL.x * 0.5


static func _booms(s: Yard.Ship, all: Array, masts: Array, kinds: Array) -> Array:
	var fore := float(masts[0]) - 0.75
	var aft := float(masts[1]) + 0.75 if masts.size() > 1 else -s.len() * 0.2
	# Ростры - над открытой палубой: под крышу бака или юта они не лезут.
	var mid := (fore + aft) * 0.5
	var y := _deck(s, mid)
	while fore > mid + 1.0 and _deck(s, fore) > y + 0.4:
		fore -= 0.2
	while aft < mid - 1.0 and _deck(s, aft) > y + 0.4:
		aft += 0.2
	mid = (fore + aft) * 0.5
	var room := fore - aft
	var st := s.stations[Yard._segment(s, mid)]
	var half := Shaped.breadth(st, y - Shaped.KEEL.x * 0.5) - 0.16
	var fit: Array = []
	var astride := 0.0  # мачты стоят тесно: лодки кладут по обе стороны от них
	for k: String in kinds:
		var kind := k
		while (SIZE[kind] as Vector3).x > room + 0.2 and kind != "boat":
			kind = "dinghy" if kind == "longboat" else "boat"
		if (SIZE[kind] as Vector3).x <= room + 0.6:
			fit.append(kind)
	if fit.is_empty():
		astride = 0.30
		for k: String in kinds.slice(0, 2):
			fit.append("dinghy" if (SIZE.dinghy as Vector3).z + astride < half + 0.3 else "boat")
	# Рядами поперёк; что в ряд не встало, вкладывают одну в другую, как и делали.
	var rows: Array = []
	var wide := 0.0
	for kind: String in fit:
		var w := (SIZE[kind] as Vector3).z + 0.12
		if rows.is_empty() or wide + w <= half * 2.0 + 0.5:
			rows.append([kind])
			wide += w
		else:
			for r: Array in rows:
				if (SIZE[r[-1]] as Vector3).x > (SIZE[kind] as Vector3).x + 0.5 and r.size() < 2:
					r.append(kind)
					break
	if astride > 0.0:
		rows = rows.slice(0, 2)
		wide += astride * 2.0
	var out := []
	var long: float = rows.map(func(r: Array) -> float: return (SIZE[r[0]] as Vector3).x).max()
	var top := y + SKID + 0.16
	for e: float in [-1.0, 1.0]:
		var x := mid + e * long * 0.27
		# Опоры не встают в люк: сдвигаем балку к краю проёма.
		out.append(["beam", Transform3D(Basis.IDENTITY, Vector3(x, y, 0)), Vector3(0.24, SKID + 0.2, half * 2.0), {"form": "skid", "keel": s.rid, "half": snappedf(maxf(half, wide * 0.5), 0.01), "post": snappedf(half - 0.16, 0.01), "h": SKID, "n": 6}])
	var z := -wide * 0.5
	for r: Array in rows:
		var w := (SIZE[r[0]] as Vector3).z + 0.12
		if astride > 0.0 and r == rows[-1] and out.size() > 2:
			z = wide * 0.5 - w
		z += w * 0.5
		var h := top + Shaped.KEEL.x * 0.5 + 0.20
		for kind: String in r:
			out.append(_boat(s, kind, Transform3D(Basis.IDENTITY, Vector3(mid, h, z)), "boom"))
			h += 0.62
		z += w * 0.5
	return out


## Шлюпка на балках у борта, ближе к бизани: мимо вант, пушечных башен и галерей.
static func _side(s: Yard.Ship, all: Array, kind: String, side: float) -> Array:
	var L := s.len()
	var busy: Array = []
	for p: Build.Piece in all:
		var f := str(p.data.get("form", ""))
		if f == "net" and float(p.data.side) == side:
			busy.append([p.xf.origin.x, 0.9])
		elif f == "turret" or f == "balcony" and not p.data.get("only", false) and p.xf.origin.z * side > 0.4:
			busy.append([p.xf.origin.x, p.size.x * 0.5])
	var best := INF
	var bx := 0.0
	for i in 40:
		var x := -L * 0.40 + i * L * 0.012
		if x > L * 0.06:
			break
		var bad := absf(x + L * 0.24) * 0.1
		for q: Array in busy:
			bad += maxf(0.0, 2.8 + float(q[1]) - absf(float(q[0]) - x)) * 3.0
		if bad < best:
			best = bad
			bx = x
	var at := Machine.edge(all, s, bx, side)
	if at.y == -INF:
		return []
	var b := Basis(Vector3(side, 0, 0), Vector3.UP, Vector3(0, 0, side))
	return _hang(s, kind, Transform3D(b, Vector3(bx, at.y + 0.02, at.z)), clampf(at.y - _deck(s, bx), 0.15, 2.4), "side")


static func _stern(s: Yard.Ship, _all: Array, kind: String) -> Array:
	var st := s.stations[0]
	var y := minf(float(st.top[0]), float(st.top[1]))
	var x := float(st.x) + Shaped.fore(st, y)
	return _hang(s, kind, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(x, y + Shaped.KEEL.x * 0.5 + 0.02, 0)), clampf(y + Shaped.KEEL.x * 0.5 - _deck(s, float(st.x) + 0.6), 0.15, 2.4), "stern")


const OUT := 0.55  # насколько вывешены стрелы: шлюпка за бортом, готова к спуску


static func _hang(s: Yard.Ship, kind: String, at: Transform3D, foot: float, how: String) -> Array:
	var a := lerpf(-0.66, 1.18, smoothstep(0.10, 0.78, OUT))
	var tip := at * (Basis(Vector3.RIGHT, a) * Machine.TIP)
	var turn := Basis.IDENTITY if how == "side" else Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)
	return [["davit", at, Machine.KINDS.davit.size, {"form": "mech", "keel": s.rid, "kind": "davit", "h": Machine.KINDS.davit.h, "k": OUT, "foot": snappedf(foot, 0.01)}], _boat(s, kind, Transform3D(turn, tip - Vector3(0, 0.90, 0)), how)]


## Готовому судну: положить в список деталей.
static func fit(out: Array, s: Yard.Ship, c: Dictionary) -> void:
	for q: Array in plan(s, out, order(c)):
		var p := Shipwright._piece(q[0], q[1], q[2], q[3])
		s.other.append(p)
		out.append(p)


# --- вид


static var _lock := Mutex.new()  # сетки лепит и рабочий поток, см. Dockside._raise


## Лодка одной сеткой в осях киля. Издали - без шпангоутов и фасок.
static func mesh(kind: String, near: bool) -> ArrayMesh:
	var key := [kind, near]
	_lock.lock()
	var had: ArrayMesh = _mesh.get(key)
	_lock.unlock()
	if had == null:
		had = Baked.mesh("boat/%s_%s" % key, _mould.bind(kind, near))
		_lock.lock()
		_mesh[key] = had
		_lock.unlock()
	return had


static func _mould(kind: String, near: bool) -> ArrayMesh:
	var all := Shaped.Soup.new()
	for q: Array in Dinghy.sample(kind):
		var d: Dictionary = q[3]
		if not Shaped.of(d) or not near and d.form in ["rib", "ballast", "bag", "lock", "grate", "kit", "oars"]:
			continue
		var s := Shaped.soup(q[0], q[2], d, true, not near)
		var t: Transform3D = q[1]
		all.v.append_array(t * s.v)
		all.n.append_array(Transform3D(t.basis, Vector3.ZERO) * s.n)
		all.c.append_array(s.c)
		all.uv.append_array(s.uv)
		all.uv2.append_array(s.uv2)
	return Shaped.stepped(all) if near else Shaped.to_mesh(all)


static func make(p: Build.Piece) -> Boats:
	var o := Boats.new()
	o.piece = p
	o.transform = p.xf
	_look(o, p.data.kind)
	return o


## Вид такой шлюпки целиком, в осях её судна: им её показывают, пока её собственный корпус ещё лепится. См. Vehicle.guise.
static func guise(kind: String) -> Node3D:
	var o := Node3D.new()
	o.transform = Dinghy.TURN
	_look(o, kind)
	return o


static func _look(o: Node3D, kind: String) -> void:
	for i in 3:
		var m := MeshInstance3D.new()
		m.mesh = mesh(kind, i == 0)
		m.material_override = G.mat("solid")
		Shade.cast(m, i == 2, i == 2)
		if i == 0:
			Shaped.ranged(m, 0.0, NEAR)
		elif i == 1:
			Shaped.ranged(m, NEAR, 0.0)
		o.add_child(m)


## Ростры: поперечная балка на двух стойках у бортов и подушки под киль.
static func soup(s: Shaped.Soup, d: Dictionary) -> void:
	var h := float(d.h)
	var half := float(d.half)
	var post := float(d.post)
	Props.bar(s, Vector3(0, h + 0.08, -half - 0.10), Vector3(0, h + 0.08, half + 0.10), 0.095, 0.085, Shaped.OAK, 12.0)
	for e: float in [-1.0, 1.0]:
		Props.bar(s, Vector3(0, -0.03, post * e), Vector3(0, h + 0.02, post * e), 0.085, 0.085, Shaped.OAK, 18.0)
		Props.bar(s, Vector3(0, h - 0.42, post * e), Vector3(0, h + 0.02, (post - 0.42) * e), 0.05, 0.06, Shaped.DARK, 12.0)
		Props.bar(s, Vector3(0, 0.0, post * e), Vector3(0, 0.10, post * e), 0.12, 0.12, Shaped.DARK, 0.0)
	Props.bar(s, Vector3(0, h + 0.20, -half + 0.1), Vector3(0, h + 0.20, half - 0.1), 0.06, 0.04, Shaped.DARK, 12.0)


static func solids(p: Build.Piece) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	if p.data.form == "boat":
		if p.data.how != "boom":
			return out  # висит за бортом: у причала и соседнего судна ею не цепляются
		var b := p.size * 0.5
		var c := ConvexPolygonShape3D.new()
		c.points = PackedVector3Array([Vector3(-b.x, p.size.y, -b.z * 0.8), Vector3(-b.x, p.size.y, b.z * 0.8), Vector3(b.x * 0.62, p.size.y, -b.z * 0.9), Vector3(b.x * 0.62, p.size.y, b.z * 0.9), Vector3(b.x, p.size.y, 0), Vector3(-b.x, 0.1, 0), Vector3(b.x * 0.8, 0.1, 0), Vector3(-b.x * 0.6, 0.12, -b.z * 0.6), Vector3(-b.x * 0.6, 0.12, b.z * 0.6), Vector3(b.x * 0.4, 0.12, -b.z * 0.6), Vector3(b.x * 0.4, 0.12, b.z * 0.6)])
		out.append(c)
		return out
	var h := float(p.data.h)
	out.append(Shaped._hull_of(Vector3(0, h + 0.08, -float(p.data.half)), Vector3(0, h + 0.08, float(p.data.half)), Vector3(0.09, 0, 0), Vector3(0, 0.08, 0)))
	for e: float in [-1.0, 1.0]:
		out.append(Shaped._hull_of(Vector3(0, 0, float(p.data.post) * e), Vector3(0, h, float(p.data.post) * e), Vector3(0.085, 0, 0), Vector3(0, 0, 0.085)))
	return out


# --- взять и пользоваться


## Шлюпки, что стоят на судне деталями. Сперва те, что висят на балках: их спускают первыми.
static func on(v: Vehicle) -> Array:
	var out := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "boat")
	out.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return int(a.data.how == "boom") < int(b.data.how == "boom"))
	return out


## Сколько человек берёт шлюпка такого вида.
static func room(kind: String) -> int:
	if not _room.has(kind):
		var list := Dinghy.sample(kind).map(func(q: Array) -> Build.Piece: return Dinghy._piece(q))
		_room[kind] = clampi(Rowing.seats(list, Transform3D.IDENTITY).size(), 2, 16)
	return _room[kind]


## Деталь судна становится настоящей лодкой на том же месте.
static func unship(v: Vehicle, p: Build.Piece) -> Vehicle:
	var at := v.global_transform * p.xf * Dinghy.TURN.affine_inverse()
	v._free_part(p)
	var b := Dinghy.launch(Dinghy.fresh(str(p.data.kind)), at, v.folk)
	b.moored = true
	b.global_transform = at
	b.stow(v, true)
	# С палубы она не пропадает ни на кадр: до готового корпуса на ней прежний вид.
	b.guise = guise(str(p.data.kind))
	b.add_child(b.guise)
	b.remove_meta("raw")
	b.visible = true
	b.reset_physics_interpolation()
	return b


## Шлюпка на этих балках, пока она деталь.
static func at_davit(v: Vehicle, m: Machine) -> Build.Piece:
	for p: Build.Piece in on(v) if v else []:
		if p.data.how != "boom" and p.xf.origin.distance_to(m.piece.xf.origin) < 4.0:
			return p
	return null
