class_name Magazine
extends RefCounted
## Припас на палубе по приказу: сколько ящиков с ядрами на какой палубе, сколько пороха и где, сколько открытых бочек с водой.
## Люди сами сколачивают тару, несут её на место, крепят к рымам, наполняют из трюма, а воду носят вёдрами с берега или черпают
## за бортом, если судно в реке. Из бочек пьют и тушат пожар. Место - в осях судна. Качка и поломки - в Adrift.

const NOTE: Dictionary = {"shotbox": {"plank": 3}, "powderkeg": {"plank": 4, "rope": 1}, "waterbutt": {"plank": 6, "rope": 1}}
const BALLS := 10  # столько ядер несут за раз
const DUST := 50
const HANDS := 3  # больше людей этим разом не занимают
const FAR := 90.0  # дальше за водой пешком не ходят
const DAY := 2.5  # литров на человека в сутки
const BOAT := 10  # вёдер воды за один рейс шлюпки
const KEG := 3  # вёдер в одном бочонке, что носят на руках

static var DOES: Dictionary = Lang.deep({"set": "готовит припас на палубе", "fill": "носит припас к пушкам", "water": "носит пресную воду", "tie": "крепит груз верёвкой", "off": "уносит лишнее в трюм", "sip": "пьёт воду", "douse": "тушит пожар"})

var s: Squad
var given := false  # распоряжался ли игрок: без приказа чужую расстановку не трогают
var shot: Dictionary = {}  # номер палубы снизу -> сколько ящиков
var powder := 0
var powder_on := -1  # палуба; -1 - сами выберут, подальше от огня
var water := 0
var jobs: Array[Dictionary] = []
var _said: Dictionary = {}
var _source: Dictionary = {}
var _source_t := -1e9
var _was := -1.0
var aside := false  # идёт дело поважнее: разгружают, снаряжают, разбирают, покидают судно или заливает трюм


func _init(of: Squad) -> void:
	s = of


# --- палубы и места


## Главная открытая палуба: самая верхняя из тех, что тянутся почти на всё судно. Выше неё - бак и ют.
static func main_deck(v: Vehicle) -> int:
	var all := Berth.levels(v)
	var most := 0
	for l: Dictionary in all:
		most = maxi(most, l.wide.size())
	for i in range(all.size() - 1, -1, -1):
		if all[i].wide.size() > most * 0.72:
			return i
	return all.size() - 1


## Палубы судна снизу вверх: {lv, y, guns, top - главная открытая, name}.
static func decks(v: Vehicle) -> Array:
	var out := []
	var all := Berth.levels(v)
	var main := main_deck(v)
	var guns := []
	guns.resize(all.size())
	guns.fill(0)
	for p in v.parts:
		if p.item == "cannon":
			var l := Berth.level_at(v, p.xf.origin.y - 0.3)
			for i in all.size():
				if is_same(all[i], l):
					guns[i] += 1
	var n := 0
	for i in all.size():
		var name := Lang.t("Верхняя палуба")
		if i > main:
			name = Lang.t("Бак и ют")
		elif i < main and int(guns[i]) > 0:
			n += 1
			name = Lang.t("Пушечная палуба %d") % n
		elif i < main:
			name = Lang.t("Трюм") if i == 0 else Lang.t("Нижняя палуба")
		out.append({"lv": i, "y": float(all[i].y), "guns": guns[i], "top": i == main, "name": name})
	return out


static var _big: Dictionary = {}  # судно -> [правка, всё, что занимает место на палубах]


## Мачты, пушки, утварь: доски корпуса отсеиваем один раз на судно, а не на каждую палубу.
static func _bulky(v: Vehicle, sign_: int) -> Array[Build.Piece]:
	var was: Array = _big.get(v.get_instance_id(), [])
	if not was.is_empty() and int(was[0]) == sign_:
		return was[1]
	var out: Array[Build.Piece] = []
	for p in v.parts:
		if p.item in ["mast", "cannon"] or not p.fix in ["", "lamp", "line", "sling", "pulley"] or p.data.get("form", "") in ["galley", "mech", "leaf", "hang", "ballast"]:
			out.append(p)
	if _big.size() > 6:
		_big.clear()
	_big[v.get_instance_id()] = [sign_, out]
	return out


static var _seen: Dictionary = {}  # судно и палуба -> [правка, что обходить]


## Что на палубе обходить: пушки с откатом - [обратные оси], остальное - [место, радиус].
static func _shun(v: Vehicle, lv: Dictionary) -> Array:
	var key := "%d:%.1f" % [v.get_instance_id(), float(lv.y)]
	var was: Array = _seen.get(key, [])
	var sign_ := v.rev * 4096 + v.parts.size()
	if not was.is_empty() and int(was[0]) == sign_:
		return was[1]
	var guns := []
	var round_ := []
	for o: Dictionary in Repair.openings(v):
		var here := absf(o.at.y - float(lv.y)) < 1.0
		if here or o.own:
			round_.append([Vector2(o.at.x, o.at.z), 0.62 if here else 0.35])
	for p in _bulky(v, sign_):
		var o := p.xf.origin
		if p.item == "mast":
			round_.append([Vector2(o.x, o.z), 0.34])
			for x: float in [-0.42, 0.0, 0.42]:
				for z: float in [-0.62, 0.62]:
					round_.append([Vector2(o.x + x, o.z + z), 0.12])  # кофель-планка с фалами
			continue
		if absf(o.y - float(lv.y)) > 1.25:
			continue
		if p.item == "cannon":
			guns.append([Battery.flat(p).affine_inverse(), o.y])
		else:
			round_.append([Vector2(o.x, o.z), minf(maxf(p.size.x, p.size.z) * 0.5, 1.2) + 0.06])
	if _seen.size() > 24:
		_seen.clear()
	_seen[key] = [sign_, [guns, round_]]
	return [guns, round_]


## Свободно ли место: рядом ни пушек с откатом, ни мачт, ни люков, ни дверей, ни чужого груза.
static func _free(v: Vehicle, lv: Dictionary, at: Vector3, r: float) -> bool:
	for z in range(floori((at.z - r) / 0.25), ceili((at.z + r) / 0.25)):
		var w: Array = lv.wide.get(z, [])
		if w.is_empty() or at.x - r < float(w[0]) - 0.02 or at.x + r > float(w[1]) + 0.02:
			return false
	for z: float in lv.walls:
		if absf(z - at.z) < r + 0.45:
			return false
	if not Berth.pit(lv, at, r).is_empty():
		return false  # большой грузовой люк кругом не описать: углы решётки оставались свободными, и на них вставали
	for p in _bulky(v, v.rev * 4096 + v.parts.size()):
		if p.item == "mast" and Berth.spar(p, at, r):
			return false
	var shun := _shun(v, lv)
	for q: Array in shun[1]:
		if (q[0] as Vector2).distance_to(Vector2(at.x, at.z)) < r + float(q[1]):
			return false
	for q: Array in shun[0]:
		# Откат: полоса за казёнником.
		var d := (q[0] as Transform3D) * Vector3(at.x, float(q[1]), at.z)
		if absf(d.x) < 0.44 + r and d.z > -1.2 and d.z < 1.9:
			return false
	return true


## Где стоять кранцам на этой палубе: у борта между пушками, а без пушек - просто вдоль бортов. Ближе к середине судна - раньше.
static func racks(v: Vehicle, lv: int, most := 16) -> Array:
	var all := Berth.levels(v)
	if lv < 0 or lv >= all.size():
		return []
	var l: Dictionary = all[lv]
	var h: Vector3 = Stock.SIZE.shotbox * 0.5
	var guns := {1.0: [], -1.0: []}
	for p in v.parts:
		if p.item == "cannon" and is_same(Berth.level_at(v, p.xf.origin.y - 0.3), l):
			(guns[1.0 if p.xf.origin.x > 0.0 else -1.0] as Array).append(p.xf.origin.z)
	var want := []
	for side: float in [1.0, -1.0]:
		var zs: Array = guns[side]
		zs.sort()
		for i in zs.size() - 1:
			want.append([side, (float(zs[i]) + float(zs[i + 1])) * 0.5])
		if not zs.is_empty():
			want.append_array([[side, float(zs[0]) - 1.05], [side, float(zs[-1]) + 1.05]])
		else:
			var z := -v._len * 0.34
			while z < v._len * 0.34:
				want.append([side, z])
				z += 1.7
	want.sort_custom(func(a: Array, b: Array) -> bool: return absf(a[1]) + (0.05 if a[0] < 0.0 else 0.0) < absf(b[1]) + (0.05 if b[0] < 0.0 else 0.0))
	var out := []
	for q: Array in want:
		var side: float = q[0]
		var z: float = q[1]
		for turn: float in [PI * 0.5, 0.0]:
			# Вдоль борта, а в тесноте - поперёк.
			var deep := h.z if turn != 0.0 else h.x
			var long := h.x if turn != 0.0 else h.z
			var w := Berth.breadth(l, z - long, z + long)
			var x: float = float(w[1]) - deep - 0.10 if side > 0.0 else float(w[0]) + deep + 0.10
			if absf(x) - deep < 0.42 or not _gap(guns[side], z, long):
				continue
			var at := Vector3(x, float(l.y), z)
			if _free(v, l, at, minf(long, deep) + 0.02):
				out.append({"at": at, "yaw": turn, "in": Vector3(x - side * (deep + 0.42), float(l.y), z)})
				break
		if out.size() >= most:
			break
	return out


static func _gap(guns: Array, z: float, long: float) -> bool:
	return guns.all(func(g: float) -> bool: return absf(g - z) > long + 0.43)


## Открытым бочкам место под небом: у мачт и у камбуза, чтобы подойти было с руки.
static func butts(v: Vehicle, most := 6) -> Array:
	var all := Berth.levels(v)
	var out := []
	if all.is_empty():
		return out
	var r: float = Stock.SIZE.waterbutt.x * 0.5
	var want := []
	for p in v.parts:
		var o := p.xf.origin
		if p.item == "mast" and p.data.get("step", "") != "bow":
			for dz: float in [1.16, -1.16]:
				for x: float in [0.44, -0.44]:
					want.append([Vector3(o.x + x, 0, o.z + dz), absf(o.z) * 0.3])
		elif p.data.get("form", "") == "galley":
			for dz: float in [1.3, -1.3]:
				want.append([Vector3(0.9 if o.x < 0.0 else -0.9, 0, o.z + dz), 0.0])
	var z := -v._len * 0.3
	while z < v._len * 0.3:
		for x: float in [0.75, -0.75]:
			want.append([Vector3(x, 0, z), 4.0 + absf(z)])
		z += 0.8
	want.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	for q: Array in want:
		var at: Vector3 = q[0]
		var l := {}
		for e: Dictionary in all:
			if e.wide.has(floori(at.z / 0.25)):
				l = e
		if l.is_empty():
			continue
		at.y = float(l.y)
		if out.all(func(o: Dictionary) -> bool: return (o.at as Vector3).distance_to(at) > r * 2.0 + 0.08) and _free(v, l, at, r):
			out.append({"at": at, "yaw": 0.0, "in": at + Vector3(-0.78 if at.x > 0.0 else 0.78, 0, 0)})
		if out.size() >= most:
			break
	return out


## Пороху - палубой ниже пушек и подальше от печи и фонарей.
static func kegs(v: Vehicle, on: int) -> Array:
	var all := Berth.levels(v)
	if all.is_empty():
		return []
	var lv := on if on >= 0 and on < all.size() else cool(v)
	var l: Dictionary = all[lv]
	var fire := []
	for p in v.parts:
		if p.data.get("form", "") == "galley" or p.fix == "lamp":
			fire.append([p.xf.origin, 3.0 if p.fix != "lamp" else 1.2])
	var out := []
	var r: float = Stock.SIZE.powderkeg.x * 0.5
	var zs: Array = l.wide.keys()
	for c: int in zs:
		if c % 2 != 0:
			continue
		var z := c * 0.25
		var w := Berth.breadth(l, z - r, z + r)
		for side: float in [1.0, -1.0]:
			var x: float = float(w[1]) - r - 0.12 if side > 0.0 else float(w[0]) + r + 0.12
			if absf(x) - r < 0.40:
				continue
			var at := Vector3(x, float(l.y), z)
			var hot := 0.0
			for f: Array in fire:
				hot += maxf(0.0, float(f[1]) - (f[0] as Vector3).distance_to(at)) * 3.0
			out.append({"at": at, "yaw": 0.0, "in": at - Vector3(side * (r + 0.42), 0, 0), "cost": hot + absf(z) * 0.2})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.cost) < float(b.cost))
	var got := []
	for q: Dictionary in out:
		if got.all(func(o: Dictionary) -> bool: return (o.at as Vector3).distance_to(q.at) > r * 2.0 + 0.06) and _free(v, l, q.at, r) and not Berth.private(v, (q.at as Vector3) + Vector3(0, 0.4, 0)):
			got.append(q)
		if got.size() >= 6:
			break
	return got


static func cool(v: Vehicle) -> int:
	var low := 99
	for d: Dictionary in decks(v):
		if int(d.guns) > 0:
			low = mini(low, int(d.lv))
	return maxi(0, low - 1) if low < 99 else 0


## Судну деревни для вида: кранец с ядрами у пушек, бочка с водой у мачты. Стоит привязанным.
static func dress(v: Vehicle) -> void:
	if bare(v):
		for part in 2:
			for q: Array in outfit(v, part):
				put(v, q[0], q[1], 1)


## Нужен ли судну припас: большое и ещё пустое.
static func bare(v: Vehicle) -> bool:
	return is_instance_valid(v) and v._len >= 11.0 and Stock.all(v).is_empty()


## Что и куда ставить: [[вещь, место]]. part 0 - ящики с ядрами, 1 - бочки с водой: их место ищут, когда ящики уже стоят.
static func outfit(v: Vehicle, part: int) -> Array:
	var out := []
	if part == 0:
		for d: Dictionary in decks(v):
			if int(d.guns) < 2:
				continue
			for q: Dictionary in racks(v, int(d.lv), clampi(int(d.guns) / 4, 1, 3)):
				var st := {"id": "shotbox", "n": 1, "load": []}
				Stock.fill(st, 22)
				out.append([st, q])
	else:
		for q: Dictionary in butts(v, 1 if v._len < 20.0 else 2):
			out.append([{"id": "waterbutt", "n": 1, "water": 118.0}, q])
	return out


static func put(v: Vehicle, st: Dictionary, q: Dictionary, ropes: int) -> Build.Piece:
	var size: Vector3 = Stock.SIZE[st.id]
	v.attach("lashed", v.global_transform * Transform3D(Basis(Vector3.UP, float(q.yaw)), (q.at as Vector3) + Vector3(0, size.y * 0.5 + 0.005, 0)), size, {"st": st, "ropes": ropes, "stock": true})
	return v.parts[-1]


# --- что велено и что есть


func wanted() -> bool:
	return powder > 0 or water > 0 or shot.values().any(func(n: Variant) -> bool: return int(n) > 0)


## Стоит ли что-то на этом месте.
static func _at(list: Array[Build.Piece], q: Dictionary) -> Build.Piece:
	for p in list:
		if absf(p.xf.origin.y - (q.at as Vector3).y) < 0.9 and Vector2(p.xf.origin.x - q.at.x, p.xf.origin.z - q.at.z).length() < 0.45:
			return p
	return null


func _on(list: Array[Build.Piece], lv: int) -> Array:
	var all := Berth.levels(s.vessel)
	return list.filter(func(p: Build.Piece) -> bool: return p.data.get("stock", false) and is_same(Berth.level_at(s.vessel, p.xf.origin.y), all[lv]) if lv < all.size() else false)


## Судно досталось с припасом на палубе: считать, что так и велено, пока не прикажут иначе.
func adopt() -> void:
	if given or not is_instance_valid(s.vessel):
		return
	var all := Berth.levels(s.vessel)
	shot = {}
	for p in Stock.all(s.vessel, "shotbox"):
		var i := all.find(Berth.level_at(s.vessel, p.xf.origin.y))
		shot[i] = int(shot.get(i, 0)) + (1 if p.data.get("stock", false) else 0)
	powder = Stock.all(s.vessel, "powderkeg").filter(func(p: Build.Piece) -> bool: return p.data.get("stock", false)).size()
	water = Stock.all(s.vessel, "waterbutt").filter(func(p: Build.Piece) -> bool: return p.data.get("stock", false)).size()


## Чего не хватает и что лишнее: [{id, q - место}], [деталь].
func plan() -> Array:
	if not given:
		return [[], []]
	var v := s.vessel
	var need := []
	var spare := []
	var add := func(id: String, spots: Callable, have: Array, n: int) -> void:
		if have.size() > n:
			spare.append_array(have.slice(n))
		elif have.size() + _count("set", id) < n:
			for q: Dictionary in spots.call():
				if need.size() + have.size() < 40 and _at(Stock.all(v, id), q) == null and not jobs.any(func(j: Dictionary) -> bool: return j.k == "set" and (j.q.at as Vector3).distance_to(q.at) < 0.5):
					need.append({"id": id, "q": q})
					break
	for i in Berth.levels(v).size():
		var n := int(shot.get(i, 0))
		var have := _on(Stock.all(v, "shotbox"), i)
		if n > 0 or not have.is_empty():
			add.call("shotbox", racks.bind(v, i), have, n)
	add.call("powderkeg", kegs.bind(v, powder_on), Stock.all(v, "powderkeg").filter(func(p: Build.Piece) -> bool: return p.data.get("stock", false)), powder)
	add.call("waterbutt", butts.bind(v), Stock.all(v, "waterbutt").filter(func(p: Build.Piece) -> bool: return p.data.get("stock", false)), water)
	return [need, spare]


func _count(k: String, id := "") -> int:
	return jobs.filter(func(j: Dictionary) -> bool: return j.k == k and (id == "" or j.get("id", "") == id)).size()


## Одной строкой: чего сколько стоит и чем наполнено.
func note() -> String:
	var v := s.vessel
	var a: Array[String] = []
	var balls := 0
	var dust := 0
	var pails := 0
	var loose := 0
	for p in Stock.all(v):
		match str(p.data.st.id):
			"shotbox":
				balls += Stock.count(p.data.st)
			"powderkeg":
				dust += Stock.count(p.data.st)
			_:
				pails += int(float(p.data.st.get("water", 0.0)) / Stock.PAIL)
		loose += 1 if Adrift.loose(p) else 0
	a.append(Lang.t("ядер под рукой %d, пороха на %d выстр., воды %d вёдер") % [balls, dust / 2, pails])
	if loose > 0:
		a.append(Lang.t("не привязано: %d") % loose)
	return ", ".join(a)


# --- раз в секунду


func tick() -> void:
	var v := s.vessel
	for j: Dictionary in jobs.duplicate():
		var q := s.person(j.m)
		if q == null or not q.brain is Mate or not is_same((q.brain as Mate).duty, j) or not is_instance_valid(v):
			drop(j)
		elif (q.brain as Mate).ship != v and not (q.brain as Mate).shore:
			(q.brain as Mate).duty = {}  # ушёл с судна
			drop(j)
		elif j.get("walk", false) and q._steps.is_empty():
			_return(q.brain, q, j)
	if not is_instance_valid(v) or v.sunk or v.lost:
		return
	if casks > 0 and not is_instance_valid(_casks_node):
		_stand()
	aside = busy(v)
	if aside:
		halt()
	var now := G.sky.time
	var gone := now - _was if _was >= 0.0 else 0.0
	_was = now
	var seen := s.mates.any(func(m: Dictionary) -> bool: return s.person(m) != null)
	for p in Stock.all(v, "waterbutt"):
		weather(v, p, 1.0)
	if not seen and gone > 0.0 and gone < 30.0:
		# Никого не видно: выпито и принесено по часам.
		var l := minf(gone, 6.0) * DAY * s.heads()
		for p in Stock.all(v, "waterbutt"):
			var k := minf(l, float(p.data.st.get("water", 0.0)))
			if not p.data.st.get("salt", false):
				p.data.st.water = float(p.data.st.get("water", 0.0)) - k
				l -= k
				_show(v, p)


## Судном заняты всерьёз: припас подождёт.
func busy(v: Vehicle) -> bool:
	if s.breaker.on() or s.strip.on() or s.mend.leaks.any(func(l: Dictionary) -> bool: return l.get("low", false)):
		return true
	var j := G.folk.refit.of(v)
	return j != null and (j.mode != "" or j.any(["shore", "land"], "load") or j.any(["shore", "land"], "powder"))


## Бросить всё начатое: материал и ноша - назад в трюм.
func halt() -> void:
	for j: Dictionary in jobs.duplicate():
		var q := s.person(j.m)
		if q and q.brain is Mate and is_same((q.brain as Mate).duty, j):
			_end(q.brain, q, j)
		else:
			drop(j)


## Сколько чего ещё нужно на судне, чтобы выполнить приказ: ядра, порох, доски и верёвка на недостающую тару, ведро.
func wants() -> Dictionary:
	var v := s.vessel
	var out := {}
	if not given or not is_instance_valid(v):
		return out
	var racks_ := 0
	for i: Variant in shot:
		racks_ += int(shot[i])
	out.stone = racks_ * int(Stock.KIND.shotbox.most)
	out.gunpowder = powder * int(Stock.KIND.powderkeg.most)
	for q: Array in [["shotbox", racks_], ["powderkeg", powder], ["waterbutt", water]]:
		var k := maxi(0, int(q[1]) - Stock.all(v, q[0]).size())
		out.plank = int(out.get("plank", 0)) + k * int(NOTE[q[0]].plank)
		out.rope = int(out.get("rope", 0)) + k * (int(NOTE[q[0]].get("rope", 0)) + 1)
	if water > 0:
		out.bucket = 1
	return out


## Дождь доливает открытую бочку, шторм расплёскивает.
static func weather(v: Vehicle, p: Build.Piece, dt: float) -> void:
	var st: Dictionary = p.data.st
	var have := float(st.get("water", 0.0))
	if G.sky.rain > 0.1 and have < Stock.BUTT and not p.data.get("down", false):
		var top := Berth.levels(v)
		if top.all(func(l: Dictionary) -> bool: return float(l.y) < p.xf.origin.y + 0.6 or not l.wide.has(floori(p.xf.origin.z / 0.25))):
			st.water = minf(Stock.BUTT, have + 0.09 * G.sky.rain * dt)
	if Battery.rough() and have > Stock.BUTT * 0.5:
		var lean := 1.0 - absf(v.global_basis.y.y)
		st.water = maxf(Stock.BUTT * 0.5, float(st.get("water", 0.0)) - (0.10 + lean * 6.0) * dt)
	_show(v, p)


static func _show(v: Vehicle, p: Build.Piece) -> void:
	var k := ceili(clampf(float(p.data.st.get("water", 0.0)) / Stock.BUTT, 0.0, 1.0) * 12.0)
	if int(p.data.get("seen", -1)) != k:
		p.data.seen = k
		Stock.redraw(v, p)


# --- кому что делать


## Зовёт Mate, когда человек на борту. true - занят припасом.
func hand(mind: Mate, q: Person, dt: float) -> bool:
	if mind.duty.is_empty():
		if aside:
			return false
		mind.duty_t -= dt
		if mind.duty_t > 0.0 or jobs.size() >= HANDS and not Battery.rough():
			return false
		mind.duty_t = 1.6
		mind.duty = _assign(mind, q)
		if mind.duty.is_empty():
			return false
		mind.duty.m = mind.m
		jobs.append(mind.duty)
	var j := mind.duty
	if j.get("done", false):
		_end(mind, q, j)
		return true
	mind.stride = 0.0
	mind.task = ""
	mind.tool = ""
	q.state = "idle"
	match str(j.k):
		"set":
			_setup(mind, q, j, dt)
		"fill":
			_fill(mind, q, j, dt)
		"water":
			_water(mind, q, j, dt)
		"tie":
			_tie(mind, q, j, dt)
		"off":
			_off(mind, q, j, dt)
		"sip":
			_sip(mind, q, j, dt)
		"douse":
			_douse(mind, q, j, dt)
	if j.get("done", false):
		_end(mind, q, j)
	return true


func _end(mind: Mate, q: Person, j: Dictionary) -> void:
	drop(j)
	mind.duty = {}
	mind.duty_t = 0.3
	mind._goal = {}
	mind._path = []
	q._load.visible = false
	q.tip = 0.0


## Брошено: материал и ноша назад в трюм.
func drop(j: Dictionary) -> void:
	jobs.erase(j)
	if j.has("keg"):
		# Бросил дело с бочонком в руках: бочонок к остальным.
		j.erase("keg")
		casks += 1
		_stand()
		var who := s.person(j.m)
		if who:
			who._carry("")
	var back := bears(j)
	for id: String in back:
		s.mend.give(id, int(back[id]))
	j.held = {}
	j.made = false
	(s.mend._stairs["in"] as Array).erase(j)


## Что у человека в руках: сколоченная, но не поставленная тара - это её же доски.
static func bears(j: Dictionary) -> Dictionary:
	var out: Dictionary = j.get("held", {}).duplicate()
	if j.get("made", false):
		for id: String in NOTE[j.id]:
			out[id] = int(out.get(id, 0)) + int(NOTE[j.id][id])
	return out


func _assign(mind: Mate, q: Person) -> Dictionary:
	var v := s.vessel
	var role := str(mind.m.role)
	if v != mind.ship or mind.m.get("out", false) or mind.m.has("held") or role == "helm" and s.go or v.bilge.keel_piece == null:
		return {}
	var f := blaze(v)
	if not f.is_empty() and _count("douse") < 3 and Stock.near(v, "water", f.at, int(Stock.PAIL)) != null and s.mend.have("bucket") > 0:
		s.mend._spend({"bucket": 1})
		return {"k": "douse", "held": {"bucket": 1}, "p": "fill"}
	if q.state == "sleep":
		return {}
	var war := s.mend.battle()
	# Незакреплённое перед штормом и в шторм - первым делом.
	for p in v.sort("fix:lashed").duplicate():
		if Adrift.loose(p) and (p.data.get("stock", false) or brewing()) and not jobs.any(func(j: Dictionary) -> bool: return j.k == "tie" and is_same(j.p_, p)):
			var n := Stock.ropes(p.data.st)
			if s.mend.have("rope") >= n:
				s.mend._spend({"rope": n})
				return {"k": "tie", "p_": p, "held": {"rope": n}, "n": n, "p": "go"}
			_tell("rope", Lang.t("груз не привязан, а верёвки нет"))
			break
	if role in ["gun", "guard"] and war and s.mates.size() > 3:
		return {}
	for p in Stock.all(v):
		# Кончается у пушек - несут из трюма, в бою тоже.
		var kind: Dictionary = Stock.KIND.get(p.data.st.id, {})
		if kind.is_empty() or not p.data.get("stock", false) or Stock.space(p.data.st) < int(int(kind.most) * (0.5 if war else 0.25)):
			continue
		if Hold.below(v, kind.id) >= (4 if kind.id == "gunpowder" else 1) and not jobs.any(func(j: Dictionary) -> bool: return j.k == "fill" and is_same(j.p_, p)):
			return {"k": "fill", "p_": p, "id": kind.id, "held": {}, "p": "store"}
	if war or G.sky.hour() < 5.5 or G.sky.hour() > 21.0:
		return {}
	var sip := G.sky.time - float(mind.m.get("sip", 0.0))
	if sip > 0.24 and _count("sip") < 2 and Stock.near(v, "water", mind.post.at, 1) != null:
		mind.m.sip = G.sky.time
		return {"k": "sip", "held": {}, "p": "go"}
	var due := plan()
	if not (due[0] as Array).is_empty() and _count("set") < 2:
		var e: Dictionary = due[0][0]
		var need: Dictionary = NOTE[e.id].duplicate()
		need.rope = int(need.get("rope", 0)) + 1
		if s.mend._spend(need):
			need.rope = int(need.rope) - 1
			return {"k": "set", "id": e.id, "q": e.q, "held": need, "p": "store"}
		_tell(e.id, Lang.t("не из чего сколотить: %s. Нужно досок %d, верёвок %d") % [Lang.low(Items.title(e.id)), int(need.get("plank", 0)), int(need.rope)])
	if not (due[1] as Array).is_empty() and _count("off") < 1:
		return {"k": "off", "p_": due[1][-1], "held": {}, "p": "go"}
	var b := thirsty(v)
	if casks > 0 and _count("water") < 2 and _roomy(v) != null:
		return {"k": "water", "p_": _roomy(v), "from": {"kind": "deck"}, "held": {}, "p": "side"}
	if b != null and _count("water") < 2 and s.mend.have("bucket") > 0:
		var from := source()
		if from.is_empty():
			if float(b.data.st.get("water", 0.0)) < Stock.BUTT * 0.15:
				_tell("water", Lang.t("бочки с водой пусты, а пресной воды рядом нет: подойди к берегу с рекой или колодцем"))
		else:
			s.mend._spend({"bucket": 1})
			return {"k": "water", "p_": b, "from": from, "held": {"bucket": 1}, "p": "side"}
	return {}


## Пора крепить: штормит, дождь или небо затянуло к дождю.
static func brewing() -> bool:
	return Battery.rough() or G.sky.weather in ["rain", "storm"] or G.sky.weather == "clouds" and G.sky.time > G.sky._dry_till - 0.02


## Какую бочку пора долить: утром - любую неполную, днём - где меньше трети, а раз начали, наливают доверху.
func thirsty(v: Vehicle) -> Build.Piece:
	var h := G.sky.hour()
	for p in Stock.all(v, "waterbutt"):
		var k := float(p.data.st.get("water", 0.0)) / Stock.BUTT
		if p.data.st.get("salt", false) or p.data.get("down", false):
			continue
		if p.data.get("more", false) and k > 0.93:
			p.data.erase("more")
		if k < 0.34 or h > 5.5 and h < 9.0 and k < 0.8:
			p.data.more = true
		if p.data.get("more", false):
			return p
	return null


func _tell(key: String, text: String) -> void:
	if Time.get_ticks_msec() < int(_said.get(key, 0)):
		return
	_said[key] = Time.get_ticks_msec() + 90000
	G.say("%s: %s" % [s.word(), text], "bad")


# --- дела


func _go(mind: Mate, q: Person, j: Dictionary, dt: float, at: Vector3, yaw: float, sp := 1.7) -> bool:
	return s.mend._go(mind, q, j, dt, at, yaw, sp)


func _work(mind: Mate, q: Person, j: Dictionary, dt: float, what: String, t: float) -> bool:
	return s.mend._work(mind, q, j, dt, what, t)


static func _to(a: Vector3, b: Vector3) -> float:
	return Repair._face((b - a) * Vector3(1, 0, 1))


## Сколотить тару у запаса, отнести, поставить, привязать.
func _setup(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	match str(j.p):
		"store":
			if not j.has("box"):
				j.box = s.mend._store(v, mind.post.at)
			if _go(mind, q, j, dt, j.box, 0.0, 2.2) and _work(mind, q, j, dt, "build", 4.5):
				j.held = {"rope": 1}
				j.made = true
				j.p = "bear"
		"bear":
			q._carry(j.id)
			if _go(mind, q, j, dt, j.q["in"], _to(j.q["in"], j.q.at), 1.4) and _work(mind, q, j, dt, "drop", 0.7):
				q._carry("")
				j.piece = put(v, {"id": j.id, "n": 1, "load": []} if j.id != "waterbutt" else {"id": j.id, "n": 1, "water": 0.0}, j.q, 0)
				j.made = false
				G.snd.at("place_wood2", q.global_position, -5.0)
				j.p = "bind"
		"bind":
			if _work(mind, q, j, dt, "stuff", 2.2):
				if j.piece in v.parts:
					Stock.bind(v, j.piece, 1)
					j.held = {}
				j.done = true


## Из трюма в кранец или в бочонок.
func _fill(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var p: Build.Piece = j.p_
	if not p in v.parts:
		j.done = true
		return
	match str(j.p):
		"store":
			if not j.has("box"):
				j.box = s.mend._store(v, mind.post.at)
			if _go(mind, q, j, dt, j.box, 0.0, 2.2) and _work(mind, q, j, dt, "lift", 1.0):
				var n := mini(mini(BALLS if j.id == "stone" else DUST, Stock.space(p.data.st)), Hold.below(v, j.id))
				if n <= 0 or not Hold.take(v, j.id, n):
					j.done = true
					return
				j.held = {j.id: n}
				j.p = "bear"
		"bear":
			q._carry("stone" if j.id == "stone" else "powderkeg")
			var to := beside(v, p)
			if _go(mind, q, j, dt, to, _to(to, p.xf.origin), 1.6) and _work(mind, q, j, dt, "drop", 0.9):
				q._carry("")
				var n := int(j.held[j.id])
				j.held[j.id] = n - Stock.fill(p.data.st, n)
				Stock.redraw(v, p)
				G.snd.any("place_stone", 4, q.global_position, -10.0) if j.id == "stone" else G.snd.any("pour", 2, q.global_position, -10.0)
				j.done = true


## Откуда к этому подойти: со стороны прохода.
static func beside(v: Vehicle, p: Build.Piece) -> Vector3:
	var o := p.xf.origin
	var side := signf(o.x) if absf(o.x) > 0.1 else 1.0
	var x := o.x - side * (maxf(absf(p.xf.basis.x.x) * p.size.x, absf(p.xf.basis.x.z) * p.size.z) * 0.5 + 0.40)
	return Vector3(x, Repair.ground(v, x, o.z, o.y + 0.1), o.z)


func _tie(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var p: Build.Piece = j.p_
	if not p in v.parts or int(p.data.get("ropes", 1)) > 0:
		j.done = true
		return
	var to := beside(v, p)
	var fast := v.adrift != null and v.adrift.list.any(func(e: Dictionary) -> bool: return is_same(e.p, p) and (e.vel as Vector2).length() > 0.9)
	var near := (mind.post.at as Vector3).distance_to(to) < 0.75
	if fast and near:
		mind.task = "wait"  # под едущий ящик не лезут
		q.state = "work"
		return
	if not near:
		j.t = 0.0
	if near or _go(mind, q, j, dt, to, _to(to, p.xf.origin), 2.4):
		if _work(mind, q, j, dt, "stuff", 1.8):
			if p.data.get("down", false):
				p.data.erase("down")
				var at := Vector3(p.xf.origin.x, Repair.ground(v, p.xf.origin.x, p.xf.origin.z, p.xf.origin.y + 0.1) + p.size.y * 0.5 + 0.005, p.xf.origin.z)
				p.xf = Transform3D(Basis.IDENTITY, at)
				v.shape_owner_set_transform(p.owner_id, p.xf)
			Stock.bind(v, p, int(j.n))
			j.held = {}
			j.done = true


## Лишнее: содержимое и доски - в трюм.
func _off(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var p: Build.Piece = j.p_
	match str(j.p):
		"go":
			if not p in v.parts:
				j.done = true
				return
			var to := beside(v, p)
			if _go(mind, q, j, dt, to, _to(to, p.xf.origin), 1.8) and _work(mind, q, j, dt, "stuff", 2.0):
				var st: Dictionary = p.data.st
				j.held = {"plank": int(NOTE[st.id].plank), "rope": int(p.data.get("ropes", 0))}
				for e: Dictionary in st.get("load", []):
					j.held[e.id] = int(e.n)
				j.look = st.id
				v._free_part(p)
				j.p = "bear"
		"bear":
			q._carry(j.look)
			if not j.has("box"):
				j.box = s.mend._store(v, mind.post.at)
			if _go(mind, q, j, dt, j.box, 0.0, 1.5) and _work(mind, q, j, dt, "drop", 0.8):
				j.done = true  # drop вернёт всё в трюм


func _sip(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	if not j.has("butt"):
		j.butt = Stock.near(v, "water", mind.post.at, 1)
	var p: Build.Piece = j.butt
	if p == null or not p in v.parts or float(p.data.st.get("water", 0.0)) < 1.0:
		j.done = true
		return
	var to := beside(v, p)
	if str(j.p) == "go":
		if _go(mind, q, j, dt, to, _to(to, p.xf.origin), 1.5) and _work(mind, q, j, dt, "lift", 0.8):
			p.data.st.water = float(p.data.st.water) - Stock.SIP
			_show(v, p)
			j.p = "sip"
	else:
		mind.tool = "water_bowl"
		if _work(mind, q, j, dt, "eat", 2.6):
			j.done = true


# --- пожар


## Где горит судно: {at - в осях судна, key}. Пусто - нигде.
static func blaze(v: Vehicle) -> Dictionary:
	for k: Variant in G.fires.wild:
		var w: Dictionary = G.fires.wild[k]
		if str(w.kind) == "v" and is_same(w.ref, v) and k is Build.Piece:
			return {"at": (k as Build.Piece).xf.origin, "key": k}
	return {}


## Ведро из бочки - и в огонь.
func _douse(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var f := blaze(v)
	if f.is_empty():
		j.done = true
		return
	if str(j.p) == "fill":
		mind.tool = "bucket"
		if not j.has("butt") or not j.butt in v.parts:
			j.butt = Stock.near(v, "water", mind.post.at, int(Stock.PAIL))
		var p: Build.Piece = j.butt
		if p == null:
			j.done = true
			return
		var to := beside(v, p)
		if _go(mind, q, j, dt, to, _to(to, p.xf.origin), 3.0) and _work(mind, q, j, dt, "lift", 0.7):
			j.erase("butt")
			if float(p.data.st.get("water", 0.0)) < Stock.PAIL:
				return
			p.data.st.water = float(p.data.st.water) - Stock.PAIL
			_show(v, p)
			j.p = "throw"
	else:
		mind.tool = "bucket_water" if float(j.get("t", 0.0)) < 0.6 else "bucket"
		var at: Vector3 = f.at
		var side := Vector3(clampf(at.x, -v._wide * 0.3, v._wide * 0.3), 0, at.z + (0.9 if (mind.post.at as Vector3).z > at.z else -0.9))
		side.y = Repair.ground(v, side.x, side.z, maxf(at.y, (mind.post.at as Vector3).y) + 0.2)
		if _go(mind, q, j, dt, side, _to(side, at), 2.8):
			q.tip = smoothstep(0.3, 0.6, float(j.get("t", 0.0)))
			if _work(mind, q, j, dt, "quench", 1.1):
				q.tip = 0.0
				var w: Vector3 = v.global_transform * at
				Fx.burst(w, Color("9fc4d4"), 20, 2.0, 0.06)
				G.fires.douse(w, 1.8)
				j.p = "fill"


# --- вода


## Где взять пресную: {kind: side - за бортом река, shore - колодец или река на берегу, at, foot - где сходят, lip, rail}. Пусто - негде.
func source() -> Dictionary:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _source_t < 12.0:
		return _source
	_source_t = now
	_source = {}
	var v := s.vessel
	var c := v.global_position
	if G.water.level(c) < -900.0 or not v.still():
		return _source
	if not G.water.is_sea(c):
		_source = {"kind": "side"}
		return _source
	var foot := gang(v)
	if foot.is_empty():
		return _source
	var best := fresh(foot.foot)
	if best != Vector3.INF:
		_source = foot.merged({"kind": "shore", "at": Vector3(best.x, G.world.top(best.x, best.z), best.z)})
	return _source


## Пресная вода недалеко от этого места на суше: колодец, а нет его - речной берег. INF - нет.
static func fresh(from: Vector3) -> Vector3:
	var best := Vector3.INF
	for i in G.build.structure.near(from, FAR):
		var p: Build.Piece = G.build.parts.get(i)
		if p and p.fix in ["wellhead", "pump"] and (best == Vector3.INF or p.xf.origin.distance_to(from) < best.distance_to(from)):
			best = p.xf.origin
	if best == Vector3.INF:
		for r in range(6, int(FAR), 7):
			for k in 12:
				var a := TAU * k / 12.0 + r
				var x := from.x + cos(a) * r
				var z := from.z + sin(a) * r
				var l := G.world.water_level(x, z)
				var top := G.world.top(x, z)
				if l > -900.0 and l - top > 0.10 and l - top < 0.5 and not G.water.is_sea(Vector3(x, l, z)):
					return Vector3(x, top, z)
	return best


var casks := 0  # бочонки с пресной водой с берега: стоят у борта, пока их не разнесут по большим бочкам
var _casks_at := Vector3.ZERO  # где стоят, в осях судна
var _casks_node: Node3D = null


## Есть ли зачем и откуда везти воду этой шлюпкой: где на берегу пресная, INF - незачем или негде.
func spring_near(land: Vector3) -> Vector3:
	if not is_instance_valid(s.vessel) or casks > 0 or _roomy(s.vessel) == null:
		return Vector3.INF
	return fresh(land)


## Бочка, куда ещё войдёт хотя бы бочонок.
func _roomy(v: Vehicle) -> Build.Piece:
	for p: Build.Piece in Stock.all(v, "waterbutt"):
		if not p.data.st.get("salt", false) and not p.data.get("down", false) and float(p.data.st.get("water", 0.0)) < Stock.BUTT * 0.85:
			return p
	return null


## Подняли на борт столько бочонков. from - где у борта висела шлюпка.
func landed(n: int, from: Vector3) -> void:
	var v := s.vessel
	var a := v.global_transform.affine_inverse() * from
	casks += n
	_casks_at = Mate.on_deck(v, Vector3(signf(a.x) * v._wide * 0.30, 0, clampf(a.z, -v._len * 0.3, v._len * 0.3)))
	_stand()
	G.say(Lang.t("Шлюпкой привезли пресной воды, вёдер: %d") % (n * KEG), "ok")


func _stand() -> void:
	if is_instance_valid(_casks_node):
		_casks_node.queue_free()
	_casks_node = null
	if casks <= 0 or not is_instance_valid(s.vessel):
		return
	_casks_node = Node3D.new()
	s.vessel.add_child(_casks_node)
	_casks_node.position = _casks_at
	for i in mini(casks, 6):
		var m := MeshInstance3D.new()
		m.mesh = SitePile.look("keg")[0]
		m.transform = Transform3D(Basis.IDENTITY, Vector3(0, SitePile.size_of("keg").y * 0.5, (i - (mini(casks, 6) - 1) * 0.5) * 0.6)) * (SitePile.look("keg")[1] as Transform3D)
		_casks_node.add_child(m)


## Шлюпка пришла с берега вдали от игрока: где там была пресная вода, оттуда привезли и её.
func ferried(land: Vector3) -> void:
	var v := s.vessel
	if not is_instance_valid(v) or land == Vector3.ZERO:
		return
	var due := Stock.all(v, "waterbutt").filter(func(p: Build.Piece) -> bool: return not p.data.st.get("salt", false) and not p.data.get("down", false) and float(p.data.st.get("water", 0.0)) < Stock.BUTT * 0.9)
	if due.is_empty() or fresh(land) == Vector3.INF:
		return
	var n := 0
	for p: Build.Piece in due:
		while n < BOAT and Stock.pour(p.data.st, Stock.PAIL) > 1.0:
			n += 1
		_show(v, p)
	if n > 0:
		G.say(Lang.t("Шлюпкой привезли пресной воды, вёдер: %d") % n, "ok")


## Где с борта сойти на причал или на берег: {foot - в мире, rail, lip - в осях судна}. Пусто - до берега далеко.
static func gang(v: Vehicle) -> Dictionary:
	var level := G.water.level(v.global_position)
	var best := {}
	var bd := 5.5
	for i in range(-4, 5):
		var z := i * v._len * 0.08
		for side: float in [-1.0, 1.0]:
			var on := Repair.rail(v, z, side)
			for k in 8:
				var o := v.global_transform * Vector3(side * (v._wide * 0.5 + 0.5 + k * 0.6), 0, z)
				var h := G.ray(Vector3(o.x, level + 4.5, o.z), Vector3(o.x, level + 0.10, o.z), G.LAYER_BUILD | G.LAYER_TERRAIN)
				if h.is_empty() or (h.normal as Vector3).y < 0.75:
					continue
				var d := 0.6 * k + absf(float(i)) * 0.15 + absf((v.global_transform * on).y - (h.position as Vector3).y) * 0.4
				if d < bd:
					bd = d
					best = {"foot": h.position, "rail": on, "lip": Vector3(side * v._wide * 0.5, Freight.brim(v, z) + 0.10, z)}
				break
	return best


## Ведро за ведром: с берега по сходням или на верёвке из-за борта.
func _water(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var p: Build.Piece = j.p_
	if not p in v.parts or float(p.data.st.get("water", 0.0)) > Stock.BUTT - 2.0 and not j.has("keg"):
		j.done = true
		return
	var from: Dictionary = j.from
	if from.kind == "deck":
		_keg(mind, q, j, dt)
		return
	match str(j.p):
		"side":
			mind.tool = "bucket"
			if not from.has("rail"):
				from.rail = Repair.rail(v, p.xf.origin.z + 0.9, 1.0 if _count("water") % 2 else -1.0)
			var out := Vector3(signf((from.rail as Vector3).x), 0, 0)
			if not _go(mind, q, j, dt, from.rail, Repair._face(out), 1.9):
				return
			if from.kind == "side":
				# Река под боком: опустить ведро на верёвке и вытянуть.
				if _work(mind, q, j, dt, "haul", 2.6):
					G.snd.at("splash1", v.global_transform * ((from.rail as Vector3) + out * 1.0 - Vector3(0, 1.0, 0)), -8.0)
					j.p = "back"
			elif not v.still() or s.go:
				j.done = true
			else:
				_ashore(mind, q, j)
		"back":
			mind.tool = "bucket_water"
			var to := beside(v, p)
			if _go(mind, q, j, dt, to, _to(to, p.xf.origin), 1.5):
				q.tip = smoothstep(0.35, 0.7, float(j.get("t", 0.0))) * (1.0 - smoothstep(1.0, 1.3, float(j.get("t", 0.0))))
				if float(j.get("t", 0.0)) > 0.7:
					mind.tool = "bucket"
				if _work(mind, q, j, dt, "pour", 1.35):
					q.tip = 0.0
					Stock.pour(p.data.st, Stock.PAIL)
					poured += 1
					_show(v, p)
					G.snd.at("splash1", q.global_position, -9.0)
					Fx.burst(v.global_transform * (p.xf.origin + Vector3(0, 0.4, 0)), Color("9fc4d4"), 8, 1.0, 0.04)
					j.p = "side"


## Бочонок с берега: от борта на руках к большой бочке и вылить.
func _keg(mind: Mate, q: Person, j: Dictionary, dt: float) -> void:
	var v := mind.ship
	var p: Build.Piece = j.p_
	mind.tool = ""
	if not j.has("keg"):
		if casks <= 0:
			j.done = true
			return
		var to := Mate.on_deck(v, _casks_at - Vector3(signf(_casks_at.x) * 0.8, 0, 0))
		if _go(mind, q, j, dt, to, _to(to, _casks_at), 1.9) and _work(mind, q, j, dt, "lift", 0.8):
			if casks <= 0:
				return
			casks -= 1
			_stand()
			j.keg = true
			q._carry("keg")
		return
	q._carry("keg")
	var at := beside(v, p)
	if _go(mind, q, j, dt, at, _to(at, p.xf.origin), 1.4) and _work(mind, q, j, dt, "pour", 2.4):
		for i in KEG:
			Stock.pour(p.data.st, Stock.PAIL)
		poured += KEG
		_show(v, p)
		G.snd.at("splash1", q.global_position, -9.0)
		Fx.burst(v.global_transform * (p.xf.origin + Vector3(0, 0.4, 0)), Color("9fc4d4"), 8, 1.0, 0.04)
		j.erase("keg")
		q._carry("")


var poured := 0  # сколько вёдер принесли


## Сойти, набрать, вернуться: по земле человек идёт обычными шагами.
func _ashore(mind: Mate, q: Person, j: Dictionary) -> void:
	var v := mind.ship
	var from: Dictionary = j.from
	var foot: Vector3 = from.foot
	mind.shore = true
	j.walk = true
	q._steps = [
		Freight.ride([{"p": from.lip, "on": v}, {"p": foot}], "bucket"),
		{"go": from.at, "r": 1.7, "do": "lift", "t": 1.8, "face": from.at, "carry": "bucket", "fn": func() -> void: G.snd.at("splash1", from.at, -6.0)},
		{"go": foot, "r": 0.9, "do": "lift", "t": 0.1, "carry": "bucket_water", "fn": func() -> void:
			if not is_instance_valid(v) or G.flat(v.global_transform * (from.lip as Vector3)).distance_to(G.flat(foot)) > 5.0:
				q._steps.clear()},  # судно отошло: дальше решит tick
		Freight.ride([{"p": foot}, {"p": from.lip, "on": v}, {"p": from.rail, "on": v}], "bucket_water"),
		{"go": Vector3.INF, "r": 1.0, "do": "lift", "t": 0.05, "carry": "bucket_water", "fn": _boarded.bind(mind, j, from.rail, true)}]
	q._on = false
	q._left = 0.0


func _boarded(mind: Mate, j: Dictionary, rail: Vector3, full: bool) -> void:
	mind.shore = false
	mind.ship = s.vessel
	mind.post = {"at": rail, "yaw": 0.0}
	j.walk = false
	j.p = "back"
	j.done = not full


## Судно уходит: кто с вёдрами на берегу, бросает и бежит назад. true - ещё не поднялись, подождать.
func recall() -> bool:
	var out := jobs.filter(func(j: Dictionary) -> bool: return j.get("walk", false))
	if out.is_empty():
		return false
	var now := Time.get_ticks_msec()
	for j: Dictionary in out:
		var q := s.person(j.m)
		if q and not j.has("home"):
			j.home = now
			if not q._steps.is_empty() and q._steps[0].has("go") and q._steps[0].go is Vector3 and q._steps[0].go != Vector3.INF:
				q._drop_steps()
	return out.any(func(j: Dictionary) -> bool: return now - int(j.get("home", now)) < 60000)


## Отозвали с полдороги: сам дойдёт до судна и поднимется. Судно отошло или вся команда уже на берегу - остаётся там.
func _return(mind: Mate, q: Person, j: Dictionary) -> void:
	var by := {} if s.ashore else gang(s.vessel)
	if by.is_empty():
		mind.duty = {}
		drop(j)
		return
	q._steps = [
		{"go": by.foot, "r": 0.9, "do": "lift", "t": 0.1, "carry": "bucket", "fn": Callable()},
		Freight.ride([{"p": by.foot}, {"p": by.lip, "on": s.vessel}, {"p": by.rail, "on": s.vessel}], "bucket"),
		{"go": Vector3.INF, "r": 1.0, "do": "lift", "t": 0.05, "carry": "", "fn": _boarded.bind(mind, j, by.rail, false)}]
	q._on = false
	q._left = 0.0


# --- запись


func save() -> Dictionary:
	var d := {}
	for k: Variant in shot:
		d[str(k)] = int(shot[k])
	var back := {}
	for j: Dictionary in jobs:
		var b := bears(j)
		for id: String in b:
			back[id] = int(back.get(id, 0)) + int(b[id])
	return {"given": given, "shot": d, "powder": powder, "on": powder_on, "water": water, "back": back, "casks": [casks + jobs.filter(func(j: Dictionary) -> bool: return j.has("keg")).size(), G.arr(_casks_at)]}


func restore(d: Dictionary) -> void:
	given = d.get("given", false)
	shot = {}
	for k: String in d.get("shot", {}):
		shot[int(k)] = int(d.shot[k])
	powder = int(d.get("powder", 0))
	powder_on = int(d.get("on", -1))
	water = int(d.get("water", 0))
	casks = int(d.casks[0]) if d.has("casks") else 0
	_casks_at = G.vec(d.casks[1]) if d.has("casks") else Vector3.ZERO
	for id: String in d.get("back", {}):
		s.add(id, int(d.back[id]))  # что было в руках, вернулось в запас
	jobs.clear()
