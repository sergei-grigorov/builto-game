class_name Rowing
extends Node3D
## Гребное судно: банки, уключины и вёсла. Узел живёт там, где лежит пара вёсел: в покое они уложены вдоль борта, на ходу машут.

const PACE := 2.5  # гребков в радианах за секунду, один такт на всех гребцов
const GAP := 0.85  # ближе банки не ставят

var piece: Build.Piece
var active := false
var _l: Node3D
var _r: Node3D
var _k := 0.0


static func phase() -> float:
	return Time.get_ticks_msec() * 0.001 * PACE


static func make(p: Build.Piece) -> Rowing:
	var o := Rowing.new()
	o.piece = p
	o.transform = p.xf
	o._build(float(p.data.half))
	return o


## Длина весла и на сколько оно торчит за борт. У шлюпки уключина почти у воды, у шлюпа и тендера - в метре над ней: весло длиннее.
static func _long(d: Dictionary) -> float:
	var l := clampf(float(d.half) * 2.6, 1.7, 3.4)
	return maxf(l, float(d.half) * 0.72 + clampf((float(d.drop) + 0.10) / 0.42, 1.6, 3.4)) if d.has("drop") else l


static var _oar := {}  # вёсла одной длины - одна сетка


static func _blade(half: float, e: float, l: float) -> ArrayMesh:
	var key := Vector3(snappedf(half, 0.01), e, snappedf(l, 0.01))
	if not _oar.has(key):
		var s := Shaped.Soup.new()
		# Весло: рукоять, веретено и лопасть. Начало - в уключине.
		var a := Vector3(0, 0, -half * 0.72 * e)
		var b := Vector3(0, 0, (l - half * 0.72) * e)
		var m := a.lerp(b, 0.72)
		Props.bar(s, a, a.lerp(b, 0.10), 0.018, 0.018, Shaped.DARK, 0.0)
		Props.bar(s, a.lerp(b, 0.10), m, 0.026, 0.026, Shaped.SAPWOOD, 12.0)
		Props.bar(s, m, b, 0.075, 0.016, Shaped.SAPWOOD * 1.05, 12.0)
		_oar[key] = Shaped.to_mesh(s)
	return _oar[key]


func _build(half: float) -> void:
	for e: float in [-1.0, 1.0]:
		var n := MeshInstance3D.new()
		n.mesh = _blade(half, e, _long(piece.data))
		n.visibility_range_end = 70.0
		n.material_override = G.mat("solid")
		Shade.cast(n, true)
		n.position = Vector3(0, 0.06, half * e)
		add_child(n)
		if e < 0.0:
			_l = n
		else:
			_r = n
	_pose(0.0)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	var want := 1.0 if active else 0.0
	if _k == want and want == 0.0:
		return
	_k = move_toward(_k, want, dt * 1.6)
	_pose(_k)


## k 0 - уложены вдоль борта, 1 - гребут. Ось x лодки - к носу.
func _pose(k: float) -> void:
	var f := phase()
	for e: float in [-1.0, 1.0]:
		var n: Node3D = _l if e < 0.0 else _r
		# Лопасть уходит назад под водой и возвращается над ней.
		var sweep := (0.37 + 0.53 * cos(f)) * k  # рукоять ходит от вытянутых рук до груди гребца, а не сквозь него
		var dip := (0.22 + 0.20 * sin(f)) * k
		if piece.data.has("lay"):
			# Большая лодка: лопасть достаёт до воды с высокого борта, а убранное весло лежит вдоль него на банках.
			var out := _long(piece.data) - float(piece.data.half) * 0.72
			var low := asin(clampf((float(piece.data.drop) + 0.06) / out, 0.0, 0.8))
			var a: Array = piece.data.lay
			dip = lerpf(float(a[4]) , low - 0.07 + 0.12 * sin(f), k)
			var q := smoothstep(0.0, 1.0, k)
			n.position = Vector3(a[0], a[1], float(a[2]) * e).lerp(Vector3(0, 0.06, float(piece.data.half) * e), q)
			n.basis = Basis(Vector3.UP, ((0.30 + 0.42 * cos(f)) * k + float(a[3]) * (1.0 - q)) * e) * Basis(Vector3.RIGHT, dip * e)
			continue
		# Убранное весло лежит на банках вдоль борта и сквозь него не торчит. Место считает чертёж, у прежних лодок - на глаз.
		var a: Array = piece.data.get("rest", [0.0, -0.13, float(piece.data.half) - 0.26, PI * 0.5, 0.0])
		var q := smoothstep(0.0, 1.0, k)
		n.position = Vector3(a[0], a[1], float(a[2]) * e).lerp(Vector3(0, 0.06, float(piece.data.half) * e), q)
		n.basis = Basis(Vector3.UP, (sweep + float(a[3]) * (1.0 - q)) * e) * Basis(Vector3.RIGHT, dip * e)


# --- примерка


static func small(s: Yard.Ship) -> bool:
	return s.len() < 10.6 or s.keel.data.get("oared", false)  # гребное судно подлиннее - галера


## Ширина между бортами и высота планширя в этом месте. Над палубой банка на высоте лавки, в шлюпке - чуть ниже планширя.
static func spot(s: Yard.Ship, x: float) -> Dictionary:
	var i := Yard._segment(s, x)
	var a := s.stations[i]
	var b := s.stations[i + 1]
	if not a.has("p") and not b.has("p"):
		return {}
	var t := clampf((x - float(a.x)) / maxf(0.01, float(b.x) - float(a.x)), 0.0, 1.0)
	var top := minf(Yard._brim(s, i, 0, t), Yard._brim(s, i, 1, t))
	var w := func(y: float) -> float: return lerpf(Shaped.breadth(a, y), Shaped.breadth(b, y), t)
	var seat := top - 0.20
	var floor_ := 0.0
	if not Yard.boat(s.keel.data, s.len()):
		for p in s.decks:
			if x > float(p.data.at[0]) - 0.1 and x < float(p.data.at[1]) + 0.1:
				floor_ = maxf(floor_, float(p.data.y))
		if floor_ <= 0.0:
			return {}
		seat = minf(seat, floor_ + SEAT)
	return {"top": top, "seat": seat, "gun": w.call(top), "in": float(w.call(seat)) - 0.05, "floor": floor_}


const SEAT := 0.44  # банка над палубой
const AISLE := 0.34  # половина прохода между бортовыми банками
const SPAN := 0.36  # половина длины бортового сиденья


## На сколько ниже сиденья пятка его кницы.
static func knee(leg: float) -> float:
	return minf(0.27, leg * 0.62)


## Полуширина корпуса в этом месте и на этой высоте.
static func reach(s: Yard.Ship, x: float, y: float) -> float:
	var i := Yard._segment(s, x)
	var a := s.stations[i]
	var b := s.stations[i + 1]
	return lerpf(Shaped.breadth(a, y), Shaped.breadth(b, y), clampf((x - float(a.x)) / maxf(0.01, float(b.x) - float(a.x)), 0.0, 1.0))


## Где у бортового сиденья край к проходу: гребец сидит на 0,62 ширины, под ним и доски.
static func brink(d: Dictionary) -> float:
	return maxf(float(d.get("aisle", AISLE)), float(d.half) * 0.62 - 0.20)


static func of(s: Yard.Ship, form: String) -> Array:
	return s.other.filter(func(p: Build.Piece) -> bool: return p.data.form == form)


static func plan_thwart(s: Yard.Ship, q: Vector3) -> Dictionary:
	if not small(s):
		return Yard._no(s, Lang.t("Банки ставят на малое судно, до десяти метров"))
	var x := snappedf(q.x, 0.05)
	for p: Build.Piece in of(s, "thwart"):
		if absf(float(p.data.x) - x) < GAP:
			var d := 1.0 if q.x >= float(p.data.x) else -1.0
			x = snappedf(float(p.data.x) + d * GAP, 0.05)
	for p: Build.Piece in of(s, "thwart"):
		if absf(float(p.data.x) - x) < GAP - 0.03:
			return Yard._no(s, Lang.t("Банки стоят тесно"))
	if absf(x) > s.len() * 0.5 - 0.5:
		return Yard._no(s, Lang.t("Здесь банке не поместиться"))
	var o := spot(s, x)
	if o.is_empty():
		return Yard._no(s, Lang.t("Банка опирается на шпангоуты: поставь их по обе стороны") if Yard.boat(s.keel.data, s.len()) else Lang.t("Сначала палуба: банка стоит на ней"))
	var data := {"form": "thwart", "keel": s.rid, "x": x, "half": snappedf(o["in"], 0.01)}
	if float(o.floor) > 0.0:
		data.leg = snappedf(float(o.seat) - float(o.floor), 0.01)  # по палубе ходят: банки у бортов, посередине проход
		data.aisle = AISLE if float(o["in"]) < 1.32 else 0.56
		# Куда приходит пятка кницы: в корме борт под сиденьем уже подобран.
		# Обе кницы и концы досок меряем каждый на своём месте: иначе в корме они выходили сквозь обшивку.
		var tips := []
		for e: float in [-1.0, 1.0]:
			tips.append(snappedf(minf(reach(s, x + e * SPAN, float(o.seat) - 0.05), reach(s, x + e * (SPAN - 0.12), float(o.seat) - 0.08)), 0.01))
			tips.append(snappedf(minf(reach(s, x + e * (SPAN - 0.12), float(o.seat) - knee(data.leg) - 0.05), reach(s, x + e * (SPAN - 0.06), float(o.seat) - knee(data.leg) - 0.05)), 0.01))
		data.tips = tips
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + float(o.seat), 0)), "size": Vector3(0.24, 0.045, float(o["in"]) * 2.0), "data": data, "cost": 1, "why": Lang.t("Банка: сиденье поперёк шлюпки, держит борта")}


## Ближняя банка, у которой этой детали ещё нет.
static func _bench(s: Yard.Ship, x: float, form: String) -> Build.Piece:
	var best: Build.Piece = null
	for p: Build.Piece in of(s, "thwart"):
		if of(s, form).any(func(o: Build.Piece) -> bool: return absf(float(o.data.at) - float(p.data.x)) < 0.1):
			continue
		if best == null or absf(float(p.data.x) - x) < absf(float(best.data.x) - x):
			best = p
	return best


static func plan_lock(s: Yard.Ship, q: Vector3) -> Dictionary:
	if not small(s):
		return Yard._no(s, Lang.t("Уключины ставят на малое судно, до десяти метров"))
	var b := _bench(s, q.x, "lock")
	if b == null:
		return Yard._no(s, Lang.t("Сначала банка для гребца") if of(s, "thwart").is_empty() else Lang.t("У каждой банки уключины уже есть"))
	var x := float(b.data.x) - 0.32
	var o := spot(s, x)
	if o.is_empty():
		return Yard._no(s, Lang.t("Уключинам нужен борт"))
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + float(o.top), 0)), "size": Vector3(0.24, 0.16, float(o.gun) * 2.0), "data": {"form": "lock", "keel": s.rid, "at": b.data.x, "half": snappedf(float(o.gun) - 0.03, 0.01)}, "cost": 1, "why": Lang.t("Уключины на оба борта из короткого бревна")}


static func plan_oars(s: Yard.Ship, q: Vector3) -> Dictionary:
	var best: Build.Piece = null
	for p: Build.Piece in of(s, "lock"):
		if of(s, "oars").any(func(o: Build.Piece) -> bool: return absf(float(o.data.at) - float(p.data.at)) < 0.1):
			continue
		var x := (s.xf.affine_inverse() * (p.xf if s.host == null else s.host.global_transform * p.xf)).origin.x
		if best == null or absf(x - q.x) < absf((s.xf.affine_inverse() * (best.xf if s.host == null else s.host.global_transform * best.xf)).origin.x - q.x):
			best = p
	if best == null:
		return Yard._no(s, Lang.t("Вёсла вставляют в уключины") if of(s, "lock").is_empty() else Lang.t("Все уключины заняты"))
	return {"xf": best.xf if s.host == null else s.host.global_transform * best.xf, "size": Vector3(0.3, 0.12, float(best.data.half) * 2.0), "data": _pair(s, best), "cost": 1, "why": Lang.t("Пара вёсел")}


## Пара вёсел к этим уключинам. На судне с палубой ещё и откуда черпать и где лежать, пока не гребут: вдоль борта на банках, лопастью к середине.
static func _pair(s: Yard.Ship, lock: Build.Piece) -> Dictionary:
	var d := {"form": "oars", "keel": s.rid, "at": lock.data.at, "half": lock.data.half}
	var x := float(lock.data.at) - 0.32
	var o := spot(s, x)
	if o.is_empty():
		return d
	var small_ := s.len() < 6.6 and Yard.boat(s.keel.data, s.len())
	if not small_:
		d.drop = snappedf(float(o.top) + Shaped.KEEL.x * 0.5 - afloat(s), 0.01)
	var l := _long(d)
	var back := float(d.half) * 0.72  # рукоять от уключины
	var mates := of(s, "oars").size()
	var way := -1.0 if x > 0.0 else 1.0
	# Рукоять и лопасть - обе внутри борта: прикладываем весло к обводу и сдвигаем к середине, пока не ляжет.
	var a := clampf(x - way * back, -s.len() * 0.5 + 0.35, s.len() * 0.5 - 0.9)
	var b := a + way * l
	if absf(b) > s.len() * 0.5 - 0.7:
		b = signf(b) * (s.len() * 0.5 - 0.7)
		a = b - way * l
	# Рядом по три, дальше вторым слоем: стопкой в одно место они поднялись бы над банками.
	var y := float(o.seat)
	for p: Build.Piece in of(s, "thwart"):
		if float(p.data.x) > minf(a, b) - 0.1 and float(p.data.x) < maxf(a, b) + 0.1:
			y = maxf(y, float(spot(s, float(p.data.x)).get("seat", y)))
	y += 0.05 + 0.055 * (mates / 3)
	var wide := func(u: float) -> float:
		var q := spot(s, u)
		return maxf(0.2, minf(float(q["in"]), float(q.gun)) - 0.12 - 0.10 * (mates % 3)) if not q.is_empty() else 0.2
	var za: float = wide.call(a)
	var zb: float = wide.call(b)
	for k in 5:
		# Борт выпуклый: середина весла не должна его пробить, концы уже внутри.
		var u := lerpf(a, b, (k + 1) / 6.0)
		var over := lerpf(za, zb, (k + 1) / 6.0) - (wide.call(u) as float)
		if over > 0.0:
			za -= over
			zb -= over
	var yaw := atan2(b - a, zb - za)
	var c := lerpf(a, b, back / l)
	d["rest" if small_ else "lay"] = [snappedf(c - x, 0.01), snappedf(y - float(o.top), 0.01), snappedf(lerpf(za, zb, back / l), 0.01), snappedf(yaw, 0.001), 0.0]
	return d


## Ватерлиния судна без груза, от середины киля: камней в трюм кладут столько, что оно сидит на одной и той же доле борта.
static func afloat(s: Yard.Ship) -> float:
	return Shaped.KEEL.x * 0.5 + float(s.keel.data.get("h", 1.2)) * 0.27


# --- вид


static func soup(s: Shaped.Soup, data: Dictionary) -> void:
	var half := float(data.half)
	match str(data.form):
		"thwart" when data.has("leg"):
			# Бортовое сиденье: доски вдоль борта на двух кницах от него. Посередине судна свободный проход.
			var in_ := brink(data)
			var tips: Array = data.get("tips", [half, half - 0.28, half, half - 0.28])  # [борт у доски, борт у пятки] у кормового и носового конца
			var out := minf(half, minf(tips[0], tips[2])) - 0.02
			var n := maxi(2, roundi((out - in_) / 0.17))
			var w := (out - in_) / n
			for e: float in [-1.0, 1.0]:
				for i in n:
					var z := (in_ + w * (i + 0.5)) * e
					Props.bar(s, Vector3(-SPAN, 0, z), Vector3(SPAN, 0, z), w * 0.5 - 0.004, 0.022, Shaped.SAPWOOD * (0.93 + 0.05 * (i % 2)), 12.0)
				for x: float in [-SPAN + 0.09, SPAN - 0.09]:
					var side := minf(half + 0.03, float(tips[0 if x < 0.0 else 2]) - 0.01)
					var foot := float(tips[1 if x < 0.0 else 3]) - 0.02
					# Кница: полка под досками и подкос к борту.
					Props.bar(s, Vector3(x, -0.045, (in_ + 0.04) * e), Vector3(x, -0.045, side * e), 0.030, 0.024, Shaped.DARK, 12.0)
					Shaped._beam(s, PackedVector3Array([Vector3(x, -0.06, (in_ + 0.10) * e), Vector3(x, -0.13, lerpf(in_, minf(side, foot + 0.12), 0.62) * e), Vector3(x, -knee(data.leg), foot * e)]), [Vector3(0.028, 0, 0), Vector3(0.030, 0, 0), Vector3(0.030, 0, 0)], [Vector3(0, 0.025, 0), Vector3(0, 0.03, 0.015 * e), Vector3(0, 0.035, 0.02 * e)], Shaped.DARK, 19.0)
		"thwart":
			for e: float in [-0.062, 0.062]:
				Props.bar(s, Vector3(e, 0, -half), Vector3(e, 0, half), 0.058, 0.022, Shaped.SAPWOOD * (0.96 + e), 12.0)
			for e: float in [-1.0, 1.0]:
				# Кница: держит банку у борта.
				Props.bar(s, Vector3(0, 0.02, half * e), Vector3(0, 0.15, (half + 0.05) * e), 0.03, 0.03, Shaped.DARK, 12.0)
				Props.bar(s, Vector3(0, 0.03, (half - 0.14) * e), Vector3(0, 0.12, (half + 0.03) * e), 0.022, 0.03, Shaped.DARK, 12.0)
		"lock":
			for e: float in [-1.0, 1.0]:
				Props.bar(s, Vector3(-0.13, 0.02, half * e), Vector3(0.13, 0.02, half * e), 0.035, 0.03, Shaped.DARK, 12.0)
				for x: float in [-0.055, 0.055]:
					Props.bar(s, Vector3(x, 0.03, half * e), Vector3(x * 1.35, 0.15, half * e), 0.022, 0.028, Shaped.DARK, 12.0)


# --- шлюпка с командой


## Осадка: сколько киля под водой.
static func draft(parts: Array) -> float:
	var h := 0.0
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "rib" and p.data.has("h"):
			h = maxf(h, float(p.data.h))
	return clampf(h * 0.36, 0.16, 0.6) if h > 0.0 else 0.2


const SHOULDERS := 0.58  # уже двоим на банке тесно
const KNEES := 1.35  # ближе лицом друг к другу не садятся: ноги упрутся в ноги


## Места по деталям лодки: сперва гребцы по двое на банку с вёслами, потом пассажиры. [точка, гребёт, поворот]. На узкой банке
## место одно. Гребцы сидят спиной к носу; кто сразу за ними, смотрит туда же, а дальше - вперёд.
static func seats(parts: Array, turn: Transform3D) -> Array:
	var out := []
	var rest := []
	var len := 5.0
	var keel: Build.Piece = null
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "keel":
			keel = p
			len = p.size.x
	for p: Build.Piece in parts:
		if p.data.get("form", "") != "thwart":
			continue
		var row := parts.any(func(o: Build.Piece) -> bool: return o.data.get("form", "") == "oars" and absf(float(o.data.at) - float(p.data.x)) < 0.1)
		var wide := 0.62 if p.data.has("leg") else 0.45
		var sides := [-wide, wide]
		if not p.data.has("leg") and float(p.data.half) * wide * 2.0 < SHOULDERS:
			sides = [0.0]
		for e: float in sides:
			var at := turn * (p.xf * Vector3(0, 0.02, float(p.data.half) * e))
			if row:
				out.append([at, true, PI])
			else:
				rest.append([at, false, 0.0])
	# Без банок сидят на дне.
	if out.is_empty() and rest.is_empty() and keel:
		var n := clampi(int(len * 1.1), 2, 10)
		for i in n:
			var x := (0.5 - (i / 2 + 0.7) / (ceilf(n / 2.0) + 0.6)) * len * 0.8
			out.append([turn * (keel.xf * Vector3(x, 0.42, 0.30 if i % 2 else -0.30)), i < 4, PI if i < 4 else 0.0])
	# С носа к корме: сел близко за тем, кто смотрит назад, - сам смотришь туда же.
	var all := out + rest
	all.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).z < (b[0] as Vector3).z)
	var back := -INF  # последний ряд, что смотрит назад, среди рядов ближе к носу
	var row := -INF
	var mine := -INF
	for a: Array in all:
		var z: float = (a[0] as Vector3).z
		if z - row > 0.2:
			back = maxf(back, mine)
			row = z
		if not a[1] and z - back < KNEES:
			a[2] = PI  # оба на банке глядят в одну сторону
		if float(a[2]) > 1.0:
			mine = maxf(mine, z)
	return out + rest


## Куда повёрнут сидящий на этом месте.
static func face(a: Array) -> float:
	return float(a[2]) if a.size() > 2 else PI if a[1] else 0.0


## Где сидит тот, кто правит, когда на вёслах двое на первой банке: на самой дальней от них, боком к борту, чтобы ноги не лезли ни
## к гребцам, ни в груз. Свободной банки нет - на дне за последней. [точка, поворот].
static func helm(seats: Array) -> Array:
	var row: float = (seats[0][0] as Vector3).z
	var best: Array = []
	for i in range(2, seats.size()):
		var z: float = (seats[i][0] as Vector3).z
		if z - row > KNEES and (best.is_empty() or z > (best[0] as Vector3).z + 0.05):
			best = seats[i]
	if best.is_empty():
		var y: float = (seats[0][0] as Vector3).y
		return [Vector3(-0.30, y, row + KNEES + 0.55), -PI * 0.5]
	var at: Vector3 = best[0]
	return [Vector3(-minf(0.32, maxf(absf(at.x), 0.15)), at.y, at.z), -PI * 0.5]


## Корпус лодки, которая ходит не деталями, а картинкой: по нему ступают, в него упираются, и сквозь него не дотянуться до чужого борта.
## Формы те же, что у настоящей обшивки. Вдали от игрока его нет: двигать полсотни форм у каждой лодки незачем.
class Shell extends Node3D:
	const NEAR := 16.0
	const FAR := 22.0

	var parts: Array
	var turn: Transform3D
	var key := ""  # общие формы для одинаковых лодок
	var body: AnimatableBody3D = null
	var _past := {}  # суда, с которыми он не сталкивается
	var _wait := 0
	var _was := Vector3.INF  # где стоял, когда в последний раз раздвигал людей

	func _init(of: Array, at: Transform3D, name_ := "") -> void:
		parts = of
		turn = at
		key = name_

	func _physics_process(_dt: float) -> void:
		_wait -= 1
		if _wait > 0 or G.player == null:
			return
		_wait = 12
		var d := global_position.distance_to(G.player.global_position)
		if body == null and d < NEAR and is_visible_in_tree():
			body = _made()
			_yield()
			add_child(body)
		elif body != null and (d > FAR or not is_visible_in_tree()):
			body.queue_free()
			body = null
			_past.clear()
		if body != null:
			_yield()
			if key != "" and global_position.distance_to(_was) > 0.05:
				# Лодка подошла туда, где бредёт человек: он отходит, а не оказывается в обшивке. Кто в ней сидит, того это не касается.
				_was = global_position
				var s := Boarding.box(self)
				Person.clear_out(global_transform * Transform3D(Basis.IDENTITY, Vector3(0, -0.25, 0)), Vector3(float(s[0]), 0.45, float(s[1])))

	## Судам этот корпус не упор: шлюпку выносят с палубы и ведут у самого борта, а она, двигаясь сама по себе, кренила и топила их.
	func _yield() -> void:
		for n: Node in G.game.vehicles.get_children():
			var v := n as Vehicle
			if v and not _past.has(v.get_instance_id()):
				_past[v.get_instance_id()] = true
				body.add_collision_exception_with(v)

	func _made() -> AnimatableBody3D:
		var b := AnimatableBody3D.new()
		b.collision_layer = G.LAYER_VEHICLE
		b.collision_mask = 0
		b.sync_to_physics = false
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var list: Array = G.once("shell/" + key, _solids) if key != "" else _solids()
		for q: Array in list:
			var o := b.create_shape_owner(b)
			b.shape_owner_set_transform(o, q[1])
			b.shape_owner_add_shape(o, q[0])
		return b

	func _solids() -> Array:
		var out := []
		for p: Build.Piece in parts:
			if str(p.data.get("form", "")) in ["keel", "skin", "deck", "thwart"]:
				for q: Shape3D in Shaped.shapes(p):
					out.append([q, turn * p.xf])
		return out


## Место гребца у этой пары вёсел, в осях судна. side - какой борт.
static func seat_at(parts: Array, r: Rowing, side: float) -> Vector3:
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "thwart" and absf(float(p.data.x) - float(r.piece.data.at)) < 0.1:
			return p.xf * Vector3(0, 0, float(p.data.half) * (0.62 if p.data.has("leg") else 0.45) * side) - Vector3(0, 0.10, 0)
	return Vector3.INF


## Лодка целиком: корпус одним куском и вёсла отдельно. Для базовой шлюпки и лодок, что стоят на палубе.
static func hull(parent: Node3D, parts: Array, turn: Transform3D) -> Array[Rowing]:
	var oars: Array[Rowing] = []
	for p: Build.Piece in parts:
		if p.data.get("form", "") == "oars":
			var o := make(p)
			o.transform = turn * p.xf
			parent.add_child(o)
			oars.append(o)
	return oars


static func base() -> Array:
	return G.once("dinghy", func() -> Array: return Shipwright.parts("dinghy", 3))


## Свою лодку игрока показываем такой, какая она есть: те же куски, что нарисованы на ней самой.
static func copy(v: Vehicle, parent: Node3D) -> void:
	if not v.formed() and v.guise == null:
		# Лодка только что вошла в мир. Малую лепим сразу, большую доделает рабочий поток.
		v._dirty = false
		v._redraw()
	if not v.formed():
		parent.add_child(Later.new(v))
		return
	for n: Node in v.get_children():
		if n is Rowing or not n is Node3D or n == v.guise or n.is_queued_for_deletion():
			continue
		_dup(n as Node3D, parent, (n as Node3D).transform)
	for n: Node in v.rig.get_children() if v.rig else []:
		if n is Node3D:
			_dup(n as Node3D, parent, (n as Node3D).transform)
	parent.add_child(Shell.new(v.parts.duplicate(), Transform3D.IDENTITY))


## Корпус ещё лепится: пока лодка идёт в прежнем виде, а готовый встаёт на его место в тот же кадр.
class Later extends Node3D:
	var v: Vehicle

	func _init(of: Vehicle) -> void:
		v = of
		if v.guise:
			add_child(v.guise.duplicate())

	func _process(_dt: float) -> void:
		if not is_instance_valid(v) or v.lost:
			set_process(false)  # самой лодки уже нет: остаётся прежний вид
		elif v.formed():
			Rowing.copy(v, get_parent())
			queue_free()


static func _dup(n: Node3D, parent: Node3D, t: Transform3D) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh and n.visible:
		var m := MeshInstance3D.new()
		m.mesh = (n as MeshInstance3D).mesh
		m.material_override = (n as MeshInstance3D).material_override
		m.transform = t
		Shade.cast(m, true)
		parent.add_child(m)
		var tint: Variant = G.dyed(n as MeshInstance3D, "tint")
		if tint != null:
			G.dye(m, "tint", tint)
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh and n.visible:
		var m := G.many()
		m.multimesh = (n as MultiMeshInstance3D).multimesh
		m.material_override = (n as MultiMeshInstance3D).material_override
		m.transform = t
		Shade.cast(m, true)
		parent.add_child(m)
