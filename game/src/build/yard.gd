class_name Yard
## Верфь: киль, на нём шпангоуты, по ним пояса обшивки и палубы. Обводы судна задаёт первый шпангоут, остальные сами
## сужаются к носу и корме, поэтому доски ложатся плавной дугой. Мачта стоит на киле и проходит сквозь палубы.
## Всё считается в осях киля: x - к носу, y - вверх, z - к борту.

const BELT := 0.28  # ширина пояса обшивки
const RAKE := 0.38  # наклон форштевня: метров вперёд на метр вверх
const BIG := 9.0  # с такой длины корма срезана и зашивается транцем
const GAP := 0.6  # ближе шпангоуты не ставят
const SLIVER := BELT * 0.42  # уже такой полоски доску не кладут: на неё шире соседняя


class Ship:
	var keel: Build.Piece
	var host: Vehicle = null
	var xf: Transform3D  # киль в мире
	var rid := 0
	var ribs: Array[Build.Piece] = []
	var skins: Array[Build.Piece] = []
	var decks: Array[Build.Piece] = []
	var inner: Array[Build.Piece] = []
	var trims: Array[Build.Piece] = []
	var bulks: Array[Build.Piece] = []
	var other: Array[Build.Piece] = []
	var masts: Array[Build.Piece] = []
	var stations: Array[Dictionary] = []
	var knots: Dictionary = {}  # дуги поясов по пролётам, см. _belt_at: доски одного пояса считают их по сотне раз

	func len() -> float:
		return keel.size.x

	func rows() -> int:
		return int(keel.data.get("n", 6))


## Что сейчас делают из досок и балок. Снаружи и изнутри свои наборы, кнопка листает их по кругу.
const MODES: Dictionary = {
	"out": ["skin", "port", "trim", "cap", "balcony", "turret", "rail"], "in": ["deck", "thwart", "bulk", "door", "inner", "rail", "coam", "cargo"], "beam": ["cross", "along", "post", "lock"],
}
static var MODE_NAME: Dictionary = Lang.deep({
	"skin": "Обшивка", "port": "Пушечный люк", "trim": "Накладная доска", "deck": "Палуба", "bulk": "Переборка", "door": "Переборка с дверью", "inner": "Обшивка изнутри", "cap": "Планширь", "coam": "Люк с крышкой", "cargo": "Грузовой люк", "balcony": "Балкон", "turret": "Башня", "rail": "Перила",
	"cross": "Балка поперёк", "along": "Балка вдоль борта", "post": "Стойка", "thwart": "Банка", "lock": "Уключины",
})
const STEP := 0.35  # шаг балок по высоте
static var mode: Dictionary = {"out": 0, "in": 0, "beam": 0}
static var place := "out"
static var snap := true  # ставить ровно: по центру, посередине между соседями, по шагу


static func next_mode() -> void:
	mode[place] = (int(mode[place]) + 1) % (MODES[place] as Array).size()


static func mode_now() -> String:
	return MODES[place][int(mode[place])]


static var _seen := {"rid": -1, "t": 0, "ship": null}
static var _cache := {"key": "", "mesh": null}


static func touch() -> void:
	_seen.rid = -1


## Сколько метров и какого размера выйдет из n брёвен.
static func keel_len(n: float) -> float:
	return snappedf(4.0 + 3.0 * (n - 1.0), 0.5)


static func rib_half(k: float) -> float:
	return 0.55 + 0.32 * k


static func rib_tall(k: float) -> float:
	return 0.60 + 0.42 * k


static func mast_len(n: float) -> float:
	return snappedf(4.0 + 2.4 * (n - 1.0), 0.5)


static func mast_thick(l: float) -> float:
	return maxf(0.17 + l * 0.016, 0.2) if l < 33.0 else 0.7 + (l - 33.0) * 0.008


static func default_data(st: Dictionary) -> Dictionary:
	if st.id == "keel":
		var d := {"form": "keel", "v": 4, "rise": clampf(float(st.get("l", 7.0)) * 0.15, 0.6, 2.6)} if float(st.get("l", 7.0)) > 6.6 else {"form": "keel", "v": 4, "low": true, "rise": 0.62}
		for k: String in ["kind", "look", "hull", "draw", "souls"]:
			if st.has(k):
				d[k] = st[k]
		return d
	var k := float(st.get("k", 2))
	return {"form": "rib", "w": rib_half(k), "h": rib_tall(k), "m": lines(9.0, rib_half(k), rib_tall(k), 0).mid, "top": [rib_tall(k), rib_tall(k)], "k": int(k)}


static func size_of(st: Dictionary) -> Vector3:
	if st.id == "keel":
		return Vector3(float(st.get("l", 7.0)), Shaped.KEEL.x, Shaped.KEEL.y)
	if st.id == "mast":
		var l := float(st.get("l", 6.4))
		return Vector3(l, mast_thick(l), mast_thick(l))
	var k := float(st.get("k", 2))
	return Vector3(Shaped.RIB.x, rib_tall(k), rib_half(k) * 2.0)


# --- что за судно перед нами


static func ship_of(t: Build.Piece) -> Ship:
	if t == null:
		return null
	var rid := int(t.data.get("rid", 0)) if t.data.get("form", "") == "keel" else int(t.data.get("keel", 0))
	if rid == 0:
		return null
	var now := Time.get_ticks_msec()
	if _seen.rid == rid and now < int(_seen.t):
		var old: Ship = _seen.ship
		# Номер киля у копии судна тот же, что у него самого: помнят остов только этого судна, а не чужого с тем же номером.
		if t.v == old.host and (old.host == null or is_instance_valid(old.host)):
			if old.host:
				old.xf = old.host.global_transform * old.keel.xf
			return old
	var s := Ship.new()
	s.rid = rid
	s.host = t.v
	var all: Array[Build.Piece] = []
	if t.v:
		all = t.v.parts
	else:
		all = _kin(t.xf.origin, rid)
	for p in all:
		if int(p.data.get("rid", 0)) == rid and p.data.get("form", "") == "keel":
			s.keel = p
		elif int(p.data.get("keel", 0)) == rid:
			_list_of(s, p).append(p)
	if s.keel == null:
		return null
	s.xf = s.keel.xf if s.host == null else s.host.global_transform * s.keel.xf
	_stations(s)
	_seen = {"rid": rid, "t": now + 400, "ship": s}
	return s


## В каком списке остова эта деталь.
static func _list_of(s: Ship, p: Build.Piece) -> Array[Build.Piece]:
	match str(p.data.get("form", "mast")):
		"rib":
			return s.ribs
		"skin", "port":
			return s.skins
		"inner":
			return s.inner
		"trim":
			return s.trims
		"bulk":
			return s.bulks
		"net", "hang", "rudder", "ballast", "bag", "grate", "coam", "figure", "nest", "balcony", "turret", "galley", "mech", "flag", "leaf", "cap", "thwart", "lock", "oars", "chart", "kit", "skid", "boat", "stern", "joinery":
			return s.other
		"deck":
			return s.decks
	return s.masts


## Деталь судна на берегу прибили или сняли. Остов помнят, и из-за одной доски его не собирают заново: у линкора деталей восемь тысяч, и
## каждый гвоздь стоил двух таких обходов. Прежний остов не трогают - по нему могут идти циклом: новый отличается от него одним списком.
static func changed(p: Build.Piece, here: bool) -> void:
	var rid := int(p.data.get("keel", 0))
	if p.data.get("form", "") == "keel":
		rid = int(p.data.get("rid", 0))
	if rid == 0 or _seen.rid != rid:
		return
	var old: Ship = _seen.ship
	if old == null or old.host != null or p.data.get("form", "") in ["rib", "keel"]:
		_seen.rid = -1  # от шпангоутов зависят обводы: остов собирают целиком
		return
	var s := Ship.new()
	s.keel = old.keel
	s.xf = old.xf
	s.rid = old.rid
	s.ribs = old.ribs
	s.skins = old.skins
	s.decks = old.decks
	s.inner = old.inner
	s.trims = old.trims
	s.bulks = old.bulks
	s.other = old.other
	s.masts = old.masts
	s.stations = old.stations
	s.knots = old.knots
	var was := _list_of(old, p)
	var list := was.duplicate()
	if here:
		list.append(p)
	else:
		list.erase(p)
	if is_same(was, old.skins):
		s.skins = list
	elif is_same(was, old.decks):
		s.decks = list
	elif is_same(was, old.inner):
		s.inner = list
	elif is_same(was, old.trims):
		s.trims = list
	elif is_same(was, old.bulks):
		s.bulks = list
	elif is_same(was, old.other):
		s.other = list
	else:
		s.masts = list
	_seen.ship = s


## Все детали судна, что строится на берегу. Длина его не ограничена, поэтому круг растёт, пока не накроет весь киль.
static func _kin(at: Vector3, rid: int) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	var r := 34.0
	while true:
		out.clear()
		var need := r * 3.0
		for id in G.build.structure.near(at, r):
			var p: Build.Piece = G.build.parts.get(id)
			if p and (int(p.data.get("keel", 0)) == rid or int(p.data.get("rid", 0)) == rid):
				out.append(p)
				if p.item == "keel":
					need = p.xf.origin.distance_to(at) + maxf(p.size.x * 0.5 + 14.0, p.size.x * 1.1 + 6.0)  # и до вымпела на клотике грот-мачты
		if need <= r or r > 900.0:
			break
		r = need
	return out


static func _stations(s: Ship) -> void:
	s.knots.clear()
	_frames(s)
	if not s.keel.data.has("draw") or not s.keel.data.has("w"):
		return
	var d := design(s, 0.0, float(s.keel.data.w), float(s.keel.data.h))
	var mid := Shaped.curve(d.w, d.h, d.m)
	var y := float(s.keel.data.draw) - 0.5
	var u := Shaped.share(mid, y)
	for st in s.stations:
		st.memo = {}
		st.run = [u, Shaped.share(Shaped.curve(st.w, st.h, st.m), y), mid]


static func _frames(s: Ship) -> void:
	var L := s.len()
	for p in s.ribs:
		s.stations.append({"x": float(p.data.x), "w": p.data.w, "h": p.data.h, "m": p.data.m, "top": p.data.top, "p": p})
	s.stations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.x < b.x)
	if s.stations.is_empty():
		return
	var rise := float(s.keel.data.get("rise", 1.0))
	var far := [1e6, 1e6]
	if int(s.keel.data.get("v", 1)) >= 3:
		_lean(s, rise)
	var full: bool = s.keel.data.get("bow", 0) == 1
	if modern(s):
		# Нос круглый и полный: перед штевнем борта ещё широкие и только у самого штевня сходятся.
		var r := bluff(L)
		var w := float(s.keel.data.get("w", 1.0))
		var low := boat(s.keel.data, L)
		var q := lines(L, w, float(s.keel.data.get("h", 1.0)), 4 if low else int(s.keel.data.get("hull", 0)))
		var m: Array = q.bow
		var last := s.stations[-1]
		# Полуширина та же, что у шпангоутов, вплоть до штевня: нос в плане - ровная дуга без излома.
		var wide := w * _round(float(last.x) / (L * 0.5), float(q.fore))
		var scale := clampf(float(last.w) / maxf(wide, 0.1), 0.6, 1.4)
		var at := func(d: float) -> float: return maxf(w * scale * _round(1.0 - d / (L * 0.5), float(q.fore)), 0.12)
		var up := minf(float(last.top[0]), float(last.top[1])) - float(last.h)
		var top := [rise * 0.98 + up, rise * 0.98 + up]
		if low or even(s):
			# Борт поднимается к носу ровной дугой, без уступа перед штевнем: иначе по всем поясам шла бы волна.
			var h0 := float(s.keel.data.get("h", 0.7))
			for k: Array in [[r, at.call(r), 0.35], [r * 0.40, at.call(r * 0.40), 0.80]]:
				var d := design(s, L * 0.5 - float(k[0]), w, h0)
				var h1 := float(d.h)
				# Обвод меняется к штевню постепенно, как у шпангоутов: сразу взятый носовой поджимал низ, и скула перед ним проваливалась.
				s.stations.append({"x": L * 0.5 - float(k[0]), "w": float(k[1]), "h": h1, "m": d.m if even(s) else m, "rake": RAKE * float(k[2]), "curl": rise, "top": [h1 + up, h1 + up]})
			s.stations.append({"x": L * 0.5, "w": 0.05, "h": rise, "m": 1.0, "rake": RAKE, "curl": rise, "top": far})
			return
		s.stations.append({"x": L * 0.5 - r, "w": at.call(r), "h": rise * 0.97, "m": m, "rake": RAKE * 0.35, "curl": rise, "top": top})
		s.stations.append({"x": L * 0.5 - r * 0.40, "w": at.call(r * 0.40), "h": rise * 0.99, "m": m, "rake": RAKE * 0.80, "curl": rise, "top": top})
		s.stations.append({"x": L * 0.5, "w": 0.09, "h": rise, "m": 1.0, "rake": RAKE, "curl": rise, "top": far})
		return
	if full:
		# Округлый нос: перед штевнем обводы ещё полные.
		s.stations.append({"x": L * 0.5 - clampf(L * 0.045, 0.35, 0.9), "w": float(s.keel.data.get("w", 1.0)) * 0.44, "h": rise * 0.985, "m": 1.9, "rake": RAKE * 0.75, "top": s.stations[-1].top})
	s.stations.append({"x": L * 0.5, "w": 0.06, "h": rise, "m": 1.0, "rake": RAKE, "top": far})
	if L < BIG:
		s.stations.push_front({"x": -L * 0.5, "w": 0.06, "h": rise, "m": 1.0, "rake": -0.10, "top": far})


## Последний шпангоут держит транец и вместе с ним откинут назад. Поставили корму дальше - прежний выпрямляется.
static func _lean(s: Ship, rise: float) -> void:
	var L := s.len()
	var big := smoothstep(6.0, 18.0, L)
	for i in s.stations.size():
		var st := s.stations[i]
		var p: Build.Piece = st.p
		var want: Array = [snappedf(lerpf(0.15, 0.07, big), 0.001), snappedf(rise * 0.86, 0.01), snappedf(0.26 * big, 0.001), snappedf(0.42 * big, 0.001)] if i == 0 and float(st.x) < -L * 0.5 + 0.5 else []
		if want.is_empty():
			if not p.data.has("lean"):
				continue
			p.data.erase("lean")
		else:
			st.lean = want
			if p.data.get("lean", []) == want:
				continue
			p.data.lean = want
		p.data.ver = int(p.data.get("ver", 0)) + 1
		p.view = null
		p.away = null
		if p.v:
			p.v._dirty = true
		elif OS.get_thread_caller_id() == OS.get_main_thread_id() and G.build and G.build.parts.get(p.id) == p:  # чертёж в потоке мира не касается
			G.build.touch_region(p)


## Киль нового образца: подковы, круглый нос, транец у любого судна. Заложенные раньше достраиваются по-старому.
static func modern(s: Ship) -> bool:
	return int(s.keel.data.get("v", 1)) >= 2


## Пояса идут одной линией от кормы до носа, а возвышения набраны поверх отдельными досками. Суда постарше достраиваются по-своему.
static func even(s: Ship) -> bool:
	return int(s.keel.data.get("v", 1)) >= 4


## Полуширина у носа долей от наибольшей: a - место от середины судна (0) до штевня (1). Кончается дугой, а не стрелкой.
static func _round(a: float, fore: float) -> float:
	return sqrt(maxf(0.0, 1.0 - pow(clampf(a, 0.0, 1.0), fore)))


## Длина округлой части носа перед штевнем.
static func bluff(L: float) -> float:
	return clampf(L * 0.065, 0.62, 1.7)


## Дальше этого места от середины шпангоуты к носу не ставят: там борта держит штевень.
static func nose(s: Ship) -> float:
	var L := s.len()
	return L * 0.5 - bluff(L) - 0.45 if modern(s) else L * 0.5 - 0.35


static func transom(s: Ship) -> bool:
	return (s.len() >= BIG or modern(s)) and not s.ribs.is_empty() and float(s.stations[0].x) < -s.len() * 0.5 + 0.5


## Какие бывают обводы. 0 - сами, по размеру и пропорциям: у шлюпки круглая скула и борта наружу, у большого судна плоское
## днище и борта внутрь, у высокого и узкого - ещё сильнее. Остальные выбирают на киле.
static var HULLS: Array[String] = Lang.list(["по размеру", "торговые, полные", "быстроходные, острые", "флейт, грушей", "шлюпка"])


## Шлюпка: низкий борт, частые тонкие шпангоуты, срезанная корма. Короткий киль сам даёт шлюпку.
static func boat(data: Dictionary, L: float) -> bool:
	var hull := int(data.get("hull", 0))
	return hull == 4 or hull == 0 and L < 6.6 and int(data.get("v", 1)) >= 3 and data.get("low", false)


static func tall(s: Ship, k: float) -> float:
	return 0.44 + 0.20 * k if boat(s.keel.data, s.len()) else rib_tall(k)


static func lines(L: float, w: float, h: float, hull: int) -> Dictionary:
	# [подъём днища, крутизна скулы, завал борта, поджатость у киля, высота самого широкого места, завал надстройки]
	var big := smoothstep(5.0, 15.0, L)
	var mix := func(a: Array, b: Array) -> Array:
		var o := []
		for i in 6:
			o.append(lerpf(a[i], b[i], big))
		return o
	var q := {
		"mid": mix.call([0.20, 2.7, -0.07, 0.0, 0.70, 0.0], [0.10, 4.2, 0.10, 0.0, 0.55, 0.20]),
		"bow": mix.call([0.42, 2.2, -0.10, 0.44, 0.72, 0.0], [0.34, 2.5, -0.01, 0.34, 0.80, 0.06]),
		"stern": mix.call([0.50, 2.4, -0.04, 0.82, 0.86, 0.05], [0.50, 2.7, 0.12, 0.90, 0.70, 0.27]),
		"fore": lerpf(4.8, 6.4, big), "aft": lerpf(0.30, 0.24, big), "sheer": lerpf(0.13, 0.09, big),
	}
	# Высокое для своей ширины судно заваливает борта сильнее: иначе верх его опрокинет.
	var tall := clampf((h / maxf(0.4, w * 2.0) - 0.66) * 0.7, 0.0, 0.22) * big
	for k: String in ["mid", "stern"]:
		q[k][2] = float(q[k][2]) + tall
		q[k][5] = float(q[k][5]) + tall * 0.6
	match hull:
		4:
			q.mid = [0.13, 3.0, -0.05, 0.0, 0.88, 0.0]
			q.bow = [0.40, 2.2, -0.09, 0.22, 0.92, 0.0]
			q.stern = [0.24, 2.6, -0.05, 0.50, 0.94, 0.0]
			q.fore = 4.8
			q.aft = 0.26
			q.sheer = 0.10
		1:
			q.mid[0] = float(q.mid[0]) * 0.5
			q.mid[1] = float(q.mid[1]) + 1.0
			q.bow[3] = 0.15
			q.bow[1] = 3.0
			q.fore = 7.5
			q.aft = 0.16
		2:
			q.mid[0] = 0.30
			q.mid[1] = 2.9
			q.bow[3] = 0.62
			q.fore = 3.8
			q.aft = 0.34
		3:
			q.mid[2] = 0.30
			q.mid[4] = 0.45
			q.mid[5] = 0.30
			q.stern[2] = 0.36
			q.stern[4] = 0.55
			q.bow[2] = 0.20
			q.bow[4] = 0.55
			q.bow[3] = 0.12
			q.fore = 8.0
			q.aft = 0.40
	return q


## Обвод в этом месте киля.
static func design(s: Ship, x: float, w: float, h: float) -> Dictionary:
	var L := s.len()
	var k := clampf(x / (L * 0.5), -1.0, 1.0)
	var big := L >= BIG
	var a := absf(k)
	var round: bool = s.keel.data.get("bow", 0) == 1
	if modern(s):
		# Вдоль судна меняются все черты разом. К корме низ поджимается, образуя две волны по сторонам старнпоста, а верх
		# остаётся широким. К носу днище поднимается, скула округляется, борт перестаёт заваливаться внутрь.
		var q := lines(L, w, h, 4 if boat(s.keel.data, L) else int(s.keel.data.get("hull", 0)))
		if s.keel.data.has("draw"):
			q.sheer = 0.0  # у большого корабля борт ровный: ряды портов идут вдоль палуб от кормы до носа
		var mid: Array = q.mid
		var end: Array = q.bow if k > 0.0 else q.stern
		var e := pow(a, 4.0 if k > 0.0 else 3.2)
		var m := []
		for i in 6:
			m.append(snappedf(lerpf(mid[i], end[i], e), 0.01))
		var f := _round(a, float(q.fore)) if k > 0.0 else 1.0 - float(q.aft) * pow(a, 2.6)
		return {"w": snappedf(maxf(w * f, 0.16), 0.01), "h": snappedf(h * (1.0 + float(q.sheer) * (a * a + (1.1 if k > 0.0 else 0.8) * a * a * a)), 0.01), "m": m}
	var f := pow(1.0 - pow(a, 3.8), 0.55) if k > 0.0 and round else pow(1.0 - pow(a, 2.4), 0.8) if k > 0.0 else 1.0 - 0.34 * a * a if big else pow(1.0 - pow(a, 2.8), 0.75)
	return {
		"w": snappedf(maxf(w * f, 0.12), 0.01),
		"h": snappedf(h * (1.0 + 0.10 * a * a + (0.10 * a * a * a if k > 0.0 else 0.06 * a * a)), 0.01),
		"m": snappedf(lerpf(2.7, 2.1 if k > 0.0 and round else 1.25 if k > 0.0 or not big else 1.8, pow(a, 1.6)), 0.05),
	}


# --- примерка


static func helps(id: String, t: Build.Piece) -> bool:
	if id in ["keel", "slipway", "nest", "hammock"] or Galley.KINDS.has(id) or Machine.is_kind(id) and (id != "anchor" or ship_of(t) != null):
		return true
	if t == null or not (t.data.has("keel") or t.data.get("form", "") == "keel"):
		return id in ["rib", "mast"]
	# К стойке надстройки доски и балки ложатся как в доме: стеной, обвязкой, крышей.
	if t.data.get("beam", "") == "post" and not id in ["rib", "mast"]:
		return false
	return id in ["rib", "mast", "plank", "plank_dark", "rudder", "cannon", "sandbag", "ropeladder", "ladder", "hatchnet", "oars"] or id in Fittings.FIGURES or id in ["beam", "log", "log_clean", "log_birch", "rope", "stone", "basalt"] and t.data.get("form", "mast") in ["rib", "keel", "inner", "skin", "port", "deck"]


static func plan(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float, turn: float) -> Dictionary:
	if st.id == "keel":
		var q := _plan_keel(st, hit, t, yaw + deg_to_rad(turn))
		# На уложенный раньше стапель киль кладут где бы он ни лежал.
		if q.bad == "" and _rail(hit.position) == null and not (t and t.v == null and t.data.get("form", "") == "slipway"):
			q.bad = Slip.site(hit.position, float((q.size as Vector3).x)).bad
		elif q.bad == "" and not Slip.anywhere:
			var on: Build.Piece = t if t and t.v == null and t.data.get("form", "") == "slipway" else _rail(hit.position)
			if on:
				q.bad = Slip.fits(Slip.line(on), float((q.size as Vector3).x))
		return q
	if st.id == "slipway":
		return Fittings_dress(Fittings.plan_slip(hit, t, yaw + deg_to_rad(turn), int(st.get("g", 0))), st.id)
	if st.id == "hammock":
		return Berth.try_hang(hit, t)
	if Machine.is_kind(st.id):
		return Fittings_dress(Machine.plan(st, hit, t, yaw + deg_to_rad(turn)), st.id)
	if Galley.KINDS.has(st.id):
		return Fittings_dress(Galley.plan(st, hit, t, yaw + deg_to_rad(turn)), st.id)
	var s := ship_of(t)
	if st.id == "nest":
		var o := Fittings.plan_nest(hit, t)
		o.target = t
		return Fittings_dress(o, st.id)
	if s and st.id in Fittings.FIGURES:
		return _finish(Fittings.plan_figure(s, st.id), t, st)
	if st.id == "rib":
		if s == null:
			return _lone(st, hit, yaw, Lang.t("Шпангоут ставят на киль"))
		return _plan_rib(st, hit, s)
	if st.id == "mast":
		return _plan_mast(st, hit, t, s, turn)
	if s == null:
		return {}
	var q := s.xf.affine_inverse() * (hit.position as Vector3)
	var me := s.xf.affine_inverse() * G.player.eye()
	var n := s.xf.basis.inverse() * (hit.normal as Vector3)
	if st.id == "rudder":
		return _finish(_plan_rudder(s, q), t, st)
	if s.ribs.is_empty():
		return {}
	if t.data.get("form", "") == "mast":
		return {}
	var inside := _inside(s, me)
	match str(st.id):
		"hatchnet":
			if boat(s.keel.data, s.len()) and st.has("g") and float(st.g[0]) < 0.7 and not s.decks.is_empty():
				# Рыбину возвращают на слань, куда смотришь.
				var at := clampf(q.x, -s.len() * 0.5 + 0.9, s.len() * 0.5 - 0.98)
				var net := Shipwright.duckboard(s, snappedf(at, 0.01), float(s.decks[0].data.y))
				return _finish(net if net.has("data") else _no(s, Lang.t("Тут решётке узко")), t, st)
			return _finish(plan_grate(s, q), t, st)
		"ladder":
			var up := Hatch.hand_ladder(s, q)
			return _finish(up, t, st) if not up.is_empty() else {}
		"oars":
			return _finish(Rowing.plan_oars(s, q), t, st)
		"cannon":
			var g := _near_gun(s, q)
			return _finish(g, t, st) if not g.is_empty() else {}
		"sandbag":
			return _finish(_plan_bag(s, q), t, st)
		"rope", "ropeladder":
			return _finish(_plan_hang(s, q, me, st.id == "ropeladder"), t, st)
		"stone", "basalt":
			return _finish(_plan_ballast(s, q), t, st) if inside else {}
		"beam", "log", "log_clean", "log_birch":
			place = "beam"
			return _finish(_plan_beam(s, q, st, me), t, st)
	place = "in" if inside else "out"
	var now := mode_now()
	if inside and t.data.get("form", "") in ["skin", "port"] and int(mode["in"]) == 0 and absf(n.y) < 0.75:
		now = "inner"  # смотришь изнутри на обшитый борт - вторая обшивка, а не палуба
	var out := {}
	if now == "thwart":
		return _finish(Rowing.plan_thwart(s, q), t, st)
	match now:
		"skin":
			out = _plan_skin(s, q, n, me)
		"deck":
			out = _plan_deck(s, q, me)
		"inner":
			out = _plan_inner(s, q)
		"trim":
			out = _plan_trim(s, q, me)
		"port":
			out = _plan_port(s, q, me)
		"cap":
			return _finish(_plan_cap(s, q, me), t, st)
		"balcony":
			return _finish(Balcony.plan(s, q), t, st)
		"turret":
			return _finish(Turret.hand(s, q), t, st)
		"rail":
			return _finish(Balcony.plan_rail(s, q, inside), t, st)
		"coam", "cargo":
			return _finish(Hatch.hand(s, q, now == "cargo"), t, st)
		"bulk", "door":
			if now == "door" and beak(s) >= 0 and absf(q.x - float(s.stations[beak(s)].x) - beak_out(s, beak(s), true) * 0.5) < 2.2:
				var d := _beak_leaf(s, beak(s))
				if not d.is_empty():
					return _finish(d, t, st)
			return _finish(_plan_bulk(s, q, mode_now() == "door"), t, st)
	if out.has("data"):
		out.target = t
		out.cost = maxi(1, roundi(float(out.len) * float(out.wide) / 0.5 + 0.2))
		out.data.n = out.cost
		if int(st.n) < int(out.cost) and out.get("bad", "") == "" and G.player.bag.have(st.id) < int(out.cost):
			out.bad = Lang.t("Нужно досок: %d") % int(out.cost)
		_dress(out, st.id)
	return out


static func Fittings_dress(o: Dictionary, id: String) -> Dictionary:
	if o.has("data"):
		_dress(o, id)
	return o


static func _finish(out: Dictionary, t: Build.Piece, st: Dictionary) -> Dictionary:
	out.target = t
	out.yard = true
	if not out.has("cost"):
		out.cost = 1
	if not out.has("bad"):
		out.bad = ""
	if out.bad == "" and G.player.bag.have(st.id) < int(out.cost):
		out.bad = Lang.t("Нужно ещё: %d шт.") % (int(out.cost) - G.player.bag.have(st.id))
	if out.has("data") and out.data.has("form"):
		out.data.n = out.cost
		_dress(out, st.id)
	return out


static func _no(s: Ship, why: String) -> Dictionary:
	return {"yard": true, "bad": why, "xf": s.xf, "size": Vector3.ONE * 0.05}


## Ближайший к взгляду шпангоут.
static func _rib_at(s: Ship, x: float) -> Build.Piece:
	var best: Build.Piece = null
	for p in s.ribs:
		if best == null or absf(float(p.data.x) - x) < absf(float(best.data.x) - x):
			best = p
	return best


## Обшивка изнутри: вторая преграда воде. Лежит на внутренней стороне шпангоутов.
static func _plan_inner(s: Ship, q: Vector3) -> Dictionary:
	var i := _segment(s, q.x)
	var a := s.stations[i]
	var b := s.stations[i + 1]
	if not a.has("p") or not b.has("p"):
		return _no(s, Lang.t("Изнутри обшивают между шпангоутами"))
	var side := 1.0 if q.z >= 0.0 else -1.0
	var t := clampf((q.x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05), 0.0, 1.0)
	var rows := s.rows()
	var order := range(rows + 60)
	order.sort_custom(func(j: int, k: int) -> bool:
		var c := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 0.5, rows))
		var d := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, k + 0.5, rows))
		return absf(c.y - q.y) + absf(c.z - absf(q.z)) < absf(d.y - q.y) + absf(d.z - absf(q.z)))
	for j: int in order.slice(0, 7):
		var r := skin_at(s, i, side, j, q.x, "inner")
		if not r.is_empty():
			return r
	return _no(s, Lang.t("Здесь изнутри уже обшито"))


## Накладная доска поверх обшивки: украшает борт и немного его крепит.
static func _plan_trim(s: Ship, q: Vector3, me: Vector3) -> Dictionary:
	var i := _segment(s, q.x)
	var side := 1.0 if (q.z if absf(q.z) > 0.12 else me.z) >= 0.0 else -1.0
	var rows := s.rows()
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var t := clampf((q.x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05), 0.0, 1.0)
	var best := 1
	var bd := 1e9
	for j in range(1, rows + 60):
		var c := _belt_at(s, i, t, j)
		var d := Vector2(c.y - q.y, c.z - absf(q.z)).length()
		if d < bd:
			bd = d
			best = j
	var r := skin_at(s, i, side, best, q.x, "trim")
	return r if not r.is_empty() else _no(s, Lang.t("Накладная доска здесь уже есть"))


## Верх борта в этом месте пролёта: прямая от шпангоута к шпангоуту, у бака - уступ.
static func _brim(s: Ship, i: int, k: int, t: float) -> float:
	var ta := float(s.stations[i].top[k])
	var tb := float(s.stations[i + 1].top[k])
	if ta > 1e5:
		ta = tb
	if tb > 1e5:
		tb = ta
	var h := absf(ta - tb)
	var gap := maxf(0.1, float(s.stations[i + 1].x) - float(s.stations[i].x))
	if even(s):
		return _notch(s, i, k, t, ta, tb, gap)
	if h < 0.7:
		return lerpf(ta, tb, t)
	if i == beak(s):
		return minf(ta, tb)  # перед баком уступ закрывает своя стена
	# Плавный изгиб: у высокого борта круто вниз, к низкому сходит на нет.
	var u := (t if ta > tb else 1.0 - t) / clampf(h * 1.05 / gap, 0.45, 1.0)
	return minf(ta, tb) + (h * (1.0 - sqrt(maxf(0.0, 1.0 - (1.0 - u) * (1.0 - u)))) if u < 1.0 else 0.0)


## Насколько в этом пролёте борт поднят над общей линией поясов с одного конца против другого. 0 - возвышения здесь нет.
static func _raise(s: Ship, i: int, k: int) -> float:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	if float(a.top[k]) > 1e5 or float(b.top[k]) > 1e5:
		return 0.0
	var d := (float(b.top[k]) - float(b.h)) - (float(a.top[k]) - float(a.h))
	return d if absf(d) > 0.12 and absf(float(b.top[k]) - float(a.top[k])) > 0.12 else 0.0


## Кромка борта: идёт вдоль поясов, а возвышение начинается косой выемкой, как от топора, и приходит полной высотой точно на шпангоут.
static func _notch(s: Ship, i: int, k: int, t: float, ta: float, tb: float, gap: float) -> float:
	if absf(ta - tb) < 0.02:
		return lerpf(ta, tb, t)
	var k_: Variant = s.knots.get(-1 - i)
	if k_ == null:
		k_ = _knot(s, i, func(st: Dictionary) -> Vector3: return Vector3(0, float(st.h), 0))
		s.knots[-1 - i] = k_
	var run := _arch(k_, t).y
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var d := _raise(s, i, k)
	if d == 0.0:
		return run + lerpf(ta - float(a.h), tb - float(b.h), t) if float(b.top[k]) < 1e5 and float(a.top[k]) < 1e5 else lerpf(ta, tb, t)
	if i == beak(s):
		return minf(ta, tb)
	# Низкая сторона: вдоль поясов, а если борт там выведен по уровню - по уровню.
	var j := i + 1 if d < 0.0 else i
	var o := clampi(j + (1 if d < 0.0 else -1), 0, s.stations.size() - 1)
	var y0 := minf(ta, tb)
	var level := o != j and absf(float(s.stations[o].top[k]) - y0) < 0.02
	var low := y0 if level else run + y0 - float(s.stations[j].h)
	var h := maxf(ta, tb) - low
	var u := (t if d < 0.0 else 1.0 - t) * gap / clampf(absf(d) * (1.45 if absf(d) < 0.7 else 1.15), minf(0.45, gap), gap)
	return low + (h * pow(1.0 - u, 1.7) if u < 1.0 else 0.0)


## Гнутый брус вдоль всего борта: по кромке - планширь, по шву пояса - вельс.
static func cap(s: Ship, side: float, row := -1) -> Dictionary:
	var pts := PackedVector3Array()
	var k := 1 if side > 0.0 else 0
	var rows := s.rows()
	for i in s.stations.size() - 1:
		var many := 18 if row < 0 and absf(_brim(s, i, k, 0.0) - _brim(s, i, k, 1.0)) > (0.15 if even(s) else 0.7) else 10 if _along_bow(s, i, 0.5) != 0.5 else 5
		for c in many + 1:
			if c == many and i < s.stations.size() - 2 and not (row < 0 and absf(_brim(s, i, k, 1.0) - _brim(s, i + 1, k, 0.0)) > 0.3):
				continue
			var t := _along_bow(s, i, float(c) / many)
			var p: Vector3
			if row >= 0:
				p = _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, row, rows))
				p.z += Shaped.THICK + 0.02
			else:
				var y := _brim(s, i, k, t)
				p = _bend(s, i, t, func(st: Dictionary) -> Vector3: return Vector3(float(st.x) + Shaped.fore(st, y), y + Shaped.KEEL.x * 0.5, Shaped.breadth(st, y)))
			pts.append(Vector3(p.x, p.y, maxf(p.z, 0.02) * side))
	var slim := row < 0 and boat(s.keel.data, s.len()) and not pts.is_empty()
	var post := PackedVector3Array()
	if row < 0 and not slim and even(s) and transom(s) and not pts.is_empty():
		# Угол кормы закрыт стоячим брусом, а у малых судов планширь огибает и транец.
		var st := s.stations[0]
		var back := float(st.x) - Shaped.RIB.x * 0.5 - 0.02
		# Точек столько, чтобы на крутой скуле брус шёл по обводу: по редким он срезал угол и вылезал чёрной полосой внутрь.
		var fine := clampi(rows * 2, 8, 26)
		for c in fine + 1:
			var v := lerpf(0.4, float(rows), c / float(fine))
			var p := Shaped.spot(st, v, rows)
			if p.y > pts[0].y - 0.05:
				break
			post.append(Vector3(back + p.x - float(st.x), p.y, (p.z + 0.03) * side))
		post.append(Vector3(pts[0].x - Shaped.RIB.x * 0.5 - 0.02, pts[0].y, (absf(pts[0].z) + 0.03) * side))
		if s.len() < 16.0:
			var c := pts[0]
			pts.insert(0, Vector3(c.x - 0.10, c.y, c.z))
			pts.insert(0, Vector3(c.x - 0.15, c.y, c.z - 0.06 * side))
			pts.insert(0, Vector3(c.x - 0.15, c.y, 0))
	if slim:
		# Брус обходит и транец: углы кормы закрыты.
		var c := pts[0]
		pts.insert(0, Vector3(c.x - 0.05, c.y, c.z))
		pts.insert(0, Vector3(c.x - 0.05, c.y, 0))
	var mid := Vector3.ZERO
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in pts:
		mid += p / pts.size()
		lo = lo.min(p)
		hi = hi.max(p)
	var e := []
	var len := 0.0
	for i in pts.size():
		var p := pts[i] - mid
		e.append_array([snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)])
		if i > 0:
			len += pts[i].distance_to(pts[i - 1])
	var d := {"form": "cap", "keel": s.rid, "side": int(side), "e": e}
	if row >= 0:
		d.row = row
	if slim:
		d.slim = true
	if not post.is_empty():
		d.post = []
		for p in post:
			d.post.append_array([snappedf(p.x - mid.x, 0.001), snappedf(p.y - mid.y, 0.001), snappedf(p.z - mid.z, 0.001)])
	return {"yard": true, "xf": s.xf * Transform3D(Basis.IDENTITY, mid), "size": (hi - lo).max(Vector3.ONE * 0.1), "data": d, "bad": "", "cost": maxi(1, ceili(len / 2.2)), "len": len}


static func _plan_cap(s: Ship, q: Vector3, me: Vector3) -> Dictionary:
	var side := 1.0 if (q.z if absf(q.z) > 0.12 else me.z) >= 0.0 else -1.0
	if s.ribs.size() < 3:
		return _no(s, Lang.t("Планширь кладут по верху шпангоутов: поставь их больше"))
	for p in s.other:
		if p.data.form == "cap" and int(p.data.side) == int(side) and not p.data.has("row"):
			return _no(s, Lang.t("Планширь с этого борта уже есть"))
	var r := cap(s, side)
	r.why = Lang.t("Гнутый брус по верху борта, от кормы до носа")
	return r


## Пушечный люк: вырезает в борту окно в два пояса, крышка закрывается.
static func _plan_port(s: Ship, q: Vector3, me: Vector3) -> Dictionary:
	var i := _segment(s, q.x)
	var a := s.stations[i]
	var b := s.stations[i + 1]
	if not a.has("p") or not b.has("p"):
		return _no(s, Lang.t("Люк ставят между шпангоутами"))
	var side := 1.0 if (q.z if absf(q.z) > 0.12 else me.z) >= 0.0 else -1.0
	var rows := s.rows()
	var gap := float(b.x) - float(a.x)
	var wide := minf(gap - 0.24, 0.86)
	if wide < 0.45:
		return _no(s, Lang.t("Между шпангоутами тесно для люка"))
	var mid := (float(a.x) + float(b.x)) * 0.5
	var best := -1
	var bd := 1e9
	for j in range(1, rows + 10):
		var c := _bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 1, rows))
		if absf(c.y - q.y) < bd:
			bd = absf(c.y - q.y)
			best = j
	# Люки одной палубы стоят на одном поясе: ряд идёт плавно, повторяя изгиб борта.
	for p in s.skins:
		if p.data.form == "port" and not p.data.has("pane") and absf(float(p.data.row) - best) < 3:
			best = int(p.data.row)
			break
	var k := 1 if side > 0.0 else 0
	for st: Dictionary in [a, b]:
		if Shaped.spot(st, best + 2, rows).y - Shaped.KEEL.x * 0.5 > float(st.top[k]) + 0.05:
			return _no(s, Lang.t("Слишком высоко: люк режут ниже кромки борта"))
	for p in s.skins:
		if p.data.form == "port" and float(p.data.side) == side and absf(float(p.data.row) - best) < 2 and minf(float(p.data.at[1]), mid + wide * 0.5) > maxf(float(p.data.at[0]), mid - wide * 0.5):
			return _no(s, Lang.t("Здесь люк уже есть"))
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for c in 3:
		var t := (mid - wide * 0.5 + wide * c / 2.0 - float(a.x)) / gap
		var p := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, best, rows))
		var r := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, best + 2, rows))
		lo.append(Vector3(p.x, p.y, p.z * side))
		hi.append(Vector3(r.x, r.y, r.z * side))
	var out := _ribbon(s, lo, hi, Vector3(0, -0.2, side))
	# Кто из краёв сверху, зависит от борта: крышка должна висеть на верхнем.
	var e: Array = out.data.e
	var world := out.xf as Transform3D
	out.data.flip = (world * Vector3(e[0], e[1], e[2])).y > (world * Vector3(e[3], e[4], e[5])).y
	out.data.merge({"form": "port", "at": [snappedf(mid - wide * 0.5, 0.01), snappedf(mid + wide * 0.5, 0.01)], "side": int(side), "row": best, "rows": 2, "open": false})
	out.why = Lang.t("Люк в борту. Закрытый не пускает воду, открытый у воды - пускает")
	return out


const GUN_AXIS := 0.62  # высота ствола над палубой


## Место пушки у этого люка: катки на палубе, дуло наружу. Пусто - палуба слишком низко, высоко или её нет.
static func gun_at(s: Ship, port: Build.Piece) -> Dictionary:
	if port.data.has("pane"):
		return {}
	var e: Array = port.data.e
	var c := Vector3.ZERO
	for i in range(0, e.size(), 3):
		c += Vector3(e[i], e[i + 1], e[i + 2])
	c = s.keel.xf.affine_inverse() * port.xf * (c * 3.0 / e.size())  # детали и киль в одних осях: судна или мира
	var side := signf(float(port.data.side))
	var y := -1.0
	for p in s.decks:
		if float(p.data.at[0]) <= c.x and float(p.data.at[1]) >= c.x and float(p.data.y) + Shaped.KEEL.x * 0.5 < c.y:
			y = maxf(y, float(p.data.y) + Shaped.KEEL.x * 0.5)
	if y < 0.0 or absf(c.y - y - 0.03 - GUN_AXIS) > 0.24:
		return {}
	var size: Vector3 = Items.get_def("cannon").part.size
	# Палуба ровная, а ряд люков поднимается к носу и корме: дуло наводят клином, чтобы не задевало раму.
	var off := c.y - y - 0.03 - GUN_AXIS
	var tilt := snappedf(signf(off) * maxf(0.0, absf(off) - 0.05) / 1.24, 0.001)
	return {"xf": s.xf * Transform3D(Basis(Vector3.UP, PI if side > 0.0 else 0.0), Vector3(c.x, y + 0.03 + size.y * 0.5, c.z - side * 0.62)) * Battery._tip(tilt), "size": size, "data": {"tilt": tilt} if tilt != 0.0 else {}, "why": Lang.t("Пушка к люку: катки на палубе, дуло наружу")}


## До 1.5.0 из люков торчали обрезки стволов без станка: ставим туда настоящие пушки.
static func rearm(v: Vehicle) -> void:
	var old := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.has("gun"))
	if old.is_empty():
		return
	touch()
	for p: Build.Piece in old:
		p.data.erase("gun")
		p.data.armed = true
		var s := ship_of(p)
		var g := gun_at(s, p) if s else {}
		if not g.is_empty():
			v.attach("cannon", g.xf, g.size, g.data)


## Ближний свободный люк, к которому подкатится пушка.
static func _near_gun(s: Ship, q: Vector3) -> Dictionary:
	var best := {}
	var bd := 1.7
	for p in s.skins:
		if p.data.form != "port":
			continue
		var g := gun_at(s, p)
		if g.is_empty():
			continue
		var o := s.xf.affine_inverse() * (g.xf as Transform3D).origin
		if o.distance_to(q) < bd:
			bd = o.distance_to(q)
			best = g
	return best


const SOLE := 0.95  # настил ниже этого - пол трюма, под ним балласт


## Переборка у шпангоута: от настила под ногами до следующей палубы или до верха борта.
static func _plan_bulk(s: Ship, q: Vector3, door: bool) -> Dictionary:
	var rib := _rib_at(s, q.x)
	if rib == null or absf(float(rib.data.x) - q.x) > 0.9:
		return _no(s, Lang.t("Переборку ставят на шпангоут: наведись на него"))
	var x := float(rib.data.x)
	var y := q.y - Shaped.KEEL.x * 0.5
	var levels: Array[float] = [0.0]
	for p in s.decks:
		if float(p.data.at[0]) - 0.1 <= x and float(p.data.at[1]) + 0.1 >= x and not levels.has(float(p.data.y)):
			levels.append(float(p.data.y))
	levels.sort()
	# Пол трюма переборку не делит: она глухая от самого киля, а дверь в ней стоит на полу.
	var sill := 0.0
	if levels.size() > 1 and levels[1] < SOLE:
		sill = levels[1]
		levels.remove_at(1)
	var low := 0.0
	var high := minf(float(rib.data.top[0]), float(rib.data.top[1]))
	for l in levels:
		if l <= y + 0.05:
			low = l
	for l in levels:
		if l > low + 0.3:
			high = minf(high, l - Shaped.THICK)
			break
	if high - low < 0.45:
		return _no(s, Lang.t("Здесь переборке не поместиться"))
	if low > 0.0:
		sill = 0.0
	if door and high - low - sill < Shaped.DOOR.y + 0.14:
		return _no(s, Lang.t("Для двери нужна высота два метра, а здесь %s") % G.fmt(high - low - sill))
	for p in s.bulks:
		if absf(float(p.data.x) - x) < 0.2 and float(p.data.y0) < high - 0.1 and float(p.data.y1) > low + 0.1:
			return _no(s, Lang.t("Переборка здесь уже стоит"))
	var half := Shaped.breadth(rib.data, high) - 0.02
	if door and Shaped.breadth(rib.data, low + 0.3) < 0.62:
		return _no(s, Lang.t("Слишком узко для двери"))
	var data := {"form": "bulk", "keel": s.rid, "x": x, "y0": snappedf(low, 0.01), "y1": snappedf(high, 0.01), "w": rib.data.w, "h": rib.data.h, "m": rib.data.m}
	if door:
		data.door = true
		data.open = false
		if sill > 0.0:
			data.sill = snappedf(sill, 0.01)
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x + Shaped.RIB.x * 0.5 + 0.03, Shaped.KEEL.x * 0.5 + (low + high) * 0.5, 0)), "size": Vector3(0.08, high - low, half * 2.0), "data": data, "cost": maxi(2, roundi((high - low) * half * 2.0 * 0.8 / 0.5)), "why": Lang.t("Переборка: делит трюм на отсеки") if not door else Lang.t("Переборка с дверью: закрытая держит воду")}


## Балки между шпангоутами: поперёк - под палубу, вдоль - крепят борт, стойки - задел под стены. Шаг ровный.
static func _plan_beam(s: Ship, q: Vector3, st: Dictionary, me: Vector3) -> Dictionary:
	var d: Dictionary = Items.get_def(st.id)
	var full := float(st.get("l", d.part.size.x))
	var th: float = d.part.size.y
	var rib := _rib_at(s, q.x)
	if rib == null:
		return _no(s, Lang.t("Балки крепят к шпангоутам"))
	var y := maxf(STEP, snappedf(q.y - Shaped.KEEL.x * 0.5, STEP))
	var top := minf(float(rib.data.top[0]), float(rib.data.top[1]))
	match mode_now():
		"lock":
			if not st.id in ["log", "log_clean", "log_birch"]:
				return _no(s, Lang.t("Уключины вырубают из короткого бревна"))
			return Rowing.plan_lock(s, q)
		"cross":
			for p in s.decks:
				if absf(float(p.data.y) - y) < STEP * 0.6:
					y = float(p.data.y) - th * 0.5 - Shaped.THICK
			if y > top:
				return _no(s, Lang.t("Выше борта балку не закрепить"))
			var len := Shaped.breadth(rib.data, y) * 2.0 - 0.16
			var x := float(rib.data.x) + Shaped.RIB.x * 0.5 + th * 0.5
			return _bar(s, Vector3(x, Shaped.KEEL.x * 0.5 + y, 0), Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), len, th, full, {"beam": "cross", "y": y, "x": rib.data.x}, Lang.t("Поперёк, %s м над килем. На балки ляжет палуба") % G.fmt(y))
		"along":
			var i := _segment(s, q.x)
			var a := s.stations[i]
			var b := s.stations[i + 1]
			if not a.has("p") or not b.has("p"):
				return _no(s, Lang.t("Вдоль - только между двумя шпангоутами"))
			var side := 1.0 if q.z >= 0.0 else -1.0
			var pa := Vector3(a.x, Shaped.KEEL.x * 0.5 + y, (Shaped.breadth(a, y) - Shaped.RIB.y - th * 0.5) * side)
			var pb := Vector3(b.x, Shaped.KEEL.x * 0.5 + y, (Shaped.breadth(b, y) - Shaped.RIB.y - th * 0.5) * side)
			var ax := (pb - pa).normalized()
			return _bar(s, (pa + pb) * 0.5, Basis(ax, Vector3.UP, ax.cross(Vector3.UP)), pa.distance_to(pb), th, full, {"beam": "along", "y": y, "side": int(side), "seg": [a.x, b.x]}, Lang.t("Вдоль борта: держит удар и давление воды"))
	# Стойка: стоит на шпангоуте, шаг поперёк ровный - полметра, поэтому стены выходят прямыми.
	var z := snappedf(q.z, 0.5)
	var b := float(rib.data.w)
	if absf(z) > b - 0.05:
		z = signf(z) * floorf((b - 0.05) / 0.5) * 0.5
	var foot := Shaped.rise_at(rib.data, z) + 0.1
	if q.y - Shaped.KEEL.x * 0.5 > top - 0.35 and absf(q.z) > Shaped.breadth(rib.data, top) - 0.45:
		# На самой кромке борта: стойка надстройки продолжает ветвь шпангоута.
		z = signf(q.z) * (Shaped.breadth(rib.data, top) - th * 0.5 - 0.03)
		foot = top - 0.45
	var head := foot + full
	var why := Lang.t("Стойка на шпангоуте, шаг полметра")
	var on := 0.0
	for p in s.decks:
		if absf(float(p.data.at[0]) - float(rib.data.x)) < 1.2 or absf(float(p.data.at[1]) - float(rib.data.x)) < 1.2:
			on = maxf(on, float(p.data.y))
	if on > 0.0 and me.y > on:
		why = Lang.t("Стойка надстройки: сквозь палубу до шпангоута, над палубой %s м") % G.fmt(maxf(0.0, head - on))
		if head - on < 1.6:
			# До киля не достаёт: врубаем в палубу над самым шпангоутом.
			foot = on - 0.4
			head = foot + full
			why = Lang.t("Стойка надстройки: врублена в палубу над шпангоутом, высота %s м") % G.fmt(head - on)
	for p in s.masts:
		if p.data.get("beam", "") == "post" and absf(float(p.data.x) - float(rib.data.x)) < 0.1 and absf(float(p.data.z) - z) < 0.3:
			return _no(s, Lang.t("Стойка здесь уже есть"))
	return _bar(s, Vector3(float(rib.data.x) - Shaped.RIB.x * 0.5 - th * 0.5, Shaped.KEEL.x * 0.5 + (foot + head) * 0.5, z), Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), full, th, full, {"beam": "post", "x": rib.data.x, "z": z}, why)


static func _bar(s: Ship, at: Vector3, b: Basis, len: float, th: float, full: float, data: Dictionary, why: String) -> Dictionary:
	if len > full + 0.12:
		return _no(s, Lang.t("Не хватает длины: нужно %s м, в руках %s") % [G.fmt(len), G.fmt(full)])
	if len < 0.2:
		return _no(s, Lang.t("Слишком узко"))
	for p in s.masts:
		if (s.xf.affine_inverse() * (p.xf if s.host == null else s.host.global_transform * p.xf).origin).distance_to(at) < 0.2:
			return _no(s, Lang.t("Балка здесь уже есть"))
	data.keel = s.rid
	data.pegs = 2
	return {"xf": s.xf * Transform3D(b.orthonormalized(), at), "size": Vector3(len, th, th), "data": data, "why": why, "left": full - len}


## Верёвка или трап за борт: от кромки борта вниз, до воды или до земли.
static func _plan_hang(s: Ship, q: Vector3, me: Vector3, steps: bool) -> Dictionary:
	var rib := _rib_at(s, q.x)
	if rib == null:
		return _no(s, Lang.t("Закинуть можно на шпангоут"))
	var side := 1.0 if (q.z if absf(q.z) > 0.2 else me.z) >= 0.0 else -1.0
	var top := float(rib.data.top[1 if side > 0.0 else 0])
	var h := top + 0.45
	var x := float(rib.data.x) + (0.35 if steps else 0.0)
	for p in s.other:
		if p.data.form == "hang" and absf(float(p.data.x) - x) < 0.3 and float(p.data.side) == side:
			return _no(s, Lang.t("Здесь уже висит"))
	# Борт к верху завален внутрь: висел бы отвесно от планширя - ушёл бы сквозь обшивку в трюм. Отходит от края настолько, чтобы лечь
	# снаружи самого широкого места, и соседних шпангоутов тоже: стоит он между ними.
	var edge := Shaped.breadth(rib.data, top)
	var lean := 0.0
	for st in s.stations:
		if not st.has("p") or absf(float(st.x) - x) > 1.6:
			continue
		for i in range(1, 25):
			var down := top * i / 24.0
			lean = maxf(lean, (Shaped.breadth(st, top - down) - edge - 0.02) / (down + 0.06))
	if lean > SideLadder.LEAN:
		return _no(s, Lang.t("Борт здесь слишком завален внутрь"))
	var up := Vector3(0, 1, -lean * side).normalized()
	var out := (Vector3(0, 0, side) - up * up.z * side).normalized()
	return {"xf": s.xf * Transform3D(Basis(out, up, out.cross(up)), Vector3(x, Shaped.KEEL.x * 0.5 + top + 0.06, (edge + 0.10) * side) - up * h * 0.5), "size": Vector3(0.12, h, 0.5), "data": {"form": "hang", "keel": s.rid, "x": x, "side": int(side), "steps": steps, "lean": snappedf(lean, 0.001)}, "cost": 1 if steps else maxi(1, ceili(h / 3.0)), "why": Lang.t("Трап за борт: по нему забираются из воды") if steps else Lang.t("Закинуть верёвку: по ней можно залезть")}


## Камни у киля: тянут судно вниз и не дают ему валиться. С краю - кренят в свою сторону. floor_ - пол трюма, под который их кладут.
static func _plan_ballast(s: Ship, q: Vector3, floor_ := 0.0) -> Dictionary:
	var rib := _rib_at(s, q.x)
	var x := clampf(snappedf(q.x, 0.7), -s.len() * 0.42, s.len() * 0.42)
	var z := snappedf(q.z, 0.7)
	var y := Shaped.KEEL.x * 0.5
	if rib:
		z = clampf(z, -float(rib.data.w) * 0.8, float(rib.data.w) * 0.8)
		y += Shaped.rise_at(rib.data, z) + 0.12
	for p in s.decks:
		if absf(float(p.data.y) + Shaped.KEEL.x * 0.5 - q.y) < 0.2:
			y = q.y + 0.08
	for p in s.other:
		if p.data.form == "ballast" and absf(float(p.data.x) - x) < 0.4 and absf(float(p.data.z) - z) < 0.4 and absf(float(p.data.get("y", y)) - y) < 0.3:
			return _no(s, Lang.t("Здесь балласт уже лежит"))
	# По чему лежат камни: у кормы днище уже, и крайние поднимаются по нему, а не уходят сквозь доски.
	var a := s.stations[_segment(s, x - 0.4)]
	var b := s.stations[mini(_segment(s, x + 0.4) + 1, s.stations.size() - 1)]
	var hull := a if float(a.w) < float(b.w) else b
	var data := {"form": "ballast", "keel": s.rid, "hull": {"w": hull.w, "h": hull.h, "m": hull.m}, "x": x, "z": z, "y": y, "k": 5}
	if floor_ > 0.0:
		data.lid = snappedf(Shaped.KEEL.x * 0.5 + floor_ - Shaped.THICK, 0.001)
		data.k = Shaped.heap(data).size()
	return {"xf": s.xf * Transform3D(Basis(Vector3.UP, fmod(x * 3.7 + z, TAU)), Vector3(x, y, z)), "size": Vector3(0.7, 0.3, 0.7), "data": data, "cost": int(data.k), "why": Lang.t("Балласт у киля: судно сядет глубже и станет устойчивее") if absf(z) < 0.5 else Lang.t("Балласт с краю: судно накренится сюда")}


## Мешок с песком в пробоину: закрывает почти всю дыру. Быстро, но доска надёжнее.
static func _plan_bag(s: Ship, q: Vector3) -> Dictionary:
	var g := gaps(s)
	g.pop_back()
	var best := []
	var bd := 1.3
	for e: Array in g:
		var d := (e[0] as Vector3).distance_to(q)
		if d < bd and float(e[1]) > 0.004:
			bd = d
			best = e
	if best.is_empty():
		return _no(s, Lang.t("Рядом нет пробоины"))
	var at: Vector3 = best[0]
	var side := signf(at.z) if absf(at.z) > 0.05 else 1.0
	return {"xf": s.xf * Transform3D(Basis(Vector3.UP, fmod(at.x, 0.6)), at - Vector3(0, 0.12, 0.16 * side)), "size": Vector3(0.75, 0.34, 0.4), "data": {"form": "bag", "keel": s.rid, "x": at.x, "y": at.y, "z": at.z}, "why": Lang.t("Заткнуть пробоину: %s м²") % G.fmt(best[1])}


## Сетка люка: ложится на все полосы палубы, которые здесь не настелены.
static func plan_grate(s: Ship, q: Vector3) -> Dictionary:
	var y := q.y - Shaped.KEEL.x * 0.5
	var near := 0.7
	var at := -1.0
	for p in s.decks:
		if absf(float(p.data.y) - y) < near:
			near = absf(float(p.data.y) - y)
			at = float(p.data.y)
	if at < 0.0:
		return _no(s, Lang.t("Сетку кладут на проём в палубе"))
	for p in s.other:
		if p.data.form == "grate" and absf(float(p.data.y) - at) < 0.2 and absf(float(p.data.x) - q.x) < 1.4:
			return _no(s, Lang.t("Люк уже закрыт"))
	for p in s.other:
		# У грузового люка сетка ложится на комингс.
		if p.data.form == "coam" and not p.data.get("crew", true) and absf(float(p.data.y) - at) < 0.2 and absf(float(p.data.x) - q.x) < p.size.x * 0.5 + 0.6:
			var o := float(p.data.x)
			return grate_on(s, o - p.size.x * 0.5, o + p.size.x * 0.5, p.size.z * 0.5, at)
	var m := strips(s)
	var i := _segment(s, q.x)
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for k in range(maxi(0, i - 1), mini(s.stations.size() - 1, i + 2)):
		for j in m:
			var r := deck_at(s, k, at, j, m, clampf(q.x, s.stations[k].x, s.stations[k + 1].x))
			if r.is_empty():
				continue
			var t := s.xf.affine_inverse() * (r.xf as Transform3D)
			var half := Vector3(r.size.x, 0, r.size.z) * 0.5
			var a := t.origin - half
			var b := t.origin + half
			if absf(t.origin.x - q.x) > r.size.x * 0.5 + 0.9 or absf(t.origin.z - q.z) > r.size.z * 0.5 + 0.9 or r.size.z < 0.3:
				continue
			lo = lo.min(a)
			hi = hi.max(b)
	if lo.x > hi.x or hi.x - lo.x < 0.5 or hi.z - lo.z < 0.4:
		return _no(s, Lang.t("Здесь нет открытого люка"))
	if hi.x - lo.x > 3.4 or hi.z - lo.z > 3.4:
		return _no(s, Lang.t("Проём слишком велик: настели палубу по краям"))
	var c := (lo + hi) * 0.5
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(c.x, Shaped.KEEL.x * 0.5 + at + 0.05, c.z)), "size": Vector3(hi.x - lo.x + 0.16, 0.10, hi.z - lo.z + 0.16), "data": {"form": "grate", "keel": s.rid, "x": c.x, "y": at}, "why": Lang.t("Сетка на люк трюма. Тяжёлая: снимают её краном")}


static func grate_on(s: Ship, x0: float, x1: float, half: float, y: float) -> Dictionary:
	var out := Hatch.grating(s, {"x0": x0, "x1": x1, "z0": -half, "z1": half}, y)
	out.why = Lang.t("Сетка на люк трюма. Тяжёлая: снимают её краном")
	return out


## На сколько над серединой руля, что стоит на высоте y, проходит верх планширя у транца с зазором для румпеля.
static func _over_cap(s: Ship, y: float) -> float:
	return snappedf(maxf(_brim(s, 0, 0, 0.0), _brim(s, 0, 1, 0.0)) + Shaped.KEEL.x * 0.5 + 0.15 - y, 0.01)


static func _plan_rudder(s: Ship, _q: Vector3) -> Dictionary:
	if s.ribs.is_empty():
		return _no(s, Lang.t("Сначала поставь шпангоуты"))
	for p in s.other:
		if p.data.form == "rudder":
			return _no(s, Lang.t("Руль уже навешен"))
	var h := float(s.keel.data.get("rise", 1.0))
	var low := Shaped.deep(s.keel.data, s.len())
	if boat(s.keel.data, s.len()):
		return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(-s.len() * 0.5 - 0.10 * h * 0.5 - 0.055, h * 0.46 - low * 0.5, 0)), "size": Vector3(0.36, h * 0.98 + low, 0.08), "data": {"form": "rudder", "keel": s.rid, "tiller": true, "top": _over_cap(s, h * 0.46 - low * 0.5)}, "why": Lang.t("Руль с румпелем: штурвал шлюпке не нужен")}
	if s.keel.data.has("tiller"):
		return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(-s.len() * 0.5 - 0.10 * h * 0.5 - 0.07, h * 0.46 - low * 0.5, 0)), "size": Vector3(0.36 + h * 0.10, h * 0.98 + low, 0.08), "data": {"form": "rudder", "keel": s.rid, "tiller": true, "arm": float(s.keel.data.tiller), "top": _over_cap(s, h * 0.46 - low * 0.5)}, "why": Lang.t("Руль с румпелем: штурвал малому судну не нужен")}
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(-s.len() * 0.5 - 0.10 * h * 0.5 - 0.20, h * 0.42 - low * 0.5, 0)), "size": Vector3(clampf(0.35 + h * 0.18, 0.5, 1.6), h * 0.92 + low, 0.1), "data": {"form": "rudder", "keel": s.rid}, "why": Lang.t("Руль на ахтерштевень. Проведи к нему канаты от штурвала")}


## Сетка примерки не пересчитывается, пока место то же.
static func _dress(q: Dictionary, item: String) -> void:
	var key := "%s%s" % [item, hash([q.data.get("e", []), q.size, q.data.get("w", 0), q.data.get("top", 0), q.data.get("legs", 0), q.data.get("h", 0), q.data.get("o", 0), q.data.get("style", 0), q.data.get("tall", 0), q.data.get("gap", 0)])]
	if q.data.get("form", "") == "turret":
		key = "turret%s" % q.data.hash()
	if _cache.key != key:
		# Башню в руках показываем простой сеткой: подробная лепится слишком долго для каждого шага взгляда.
		_cache = {"key": key, "mesh": Shaped.to_mesh(Shaped.soup(item, q.size, q.data, false, true)) if q.data.get("form", "") == "turret" else Shaped.mesh(item, q.size, q.data)}
	q.mesh = _cache.mesh


static func _lone(st: Dictionary, hit: Dictionary, yaw: float, bad: String) -> Dictionary:
	var size := size_of(st)
	var q := {"yard": true, "xf": Transform3D(Basis(Vector3.UP, yaw + PI * 0.5), (hit.position as Vector3) + Vector3(0, size.y * 0.5, 0)), "size": size, "target": null, "data": default_data(st), "bad": bad}
	_dress(q, st.id)
	return q


static func _plan_keel(st: Dictionary, hit: Dictionary, t: Build.Piece, yaw: float) -> Dictionary:
	var size := size_of(st)
	var b := Basis(Vector3.UP, deg_to_rad(snappedf(rad_to_deg(yaw), 5.0)) + PI * 0.5)
	var at: Vector3 = hit.position
	var low := 1e9
	var top := -1e9
	for i in 9:
		var p := at + b.x * size.x * (i / 8.0 - 0.5)
		var g := G.world.surface(p.x, p.z, at.y + 2.5)
		low = minf(low, g)
		top = maxf(top, g)
	var y := top + 0.30
	var why := Lang.t("Нос смотрит вправо. Киль %s м") % G.fmt(size.x)
	# Киль всегда ложится вдоль стапеля, даже если взгляд попал между полозьями или рядом с ними.
	var rail: Build.Piece = t if t and t.v == null and t.data.get("form", "") == "slipway" else _rail(at)
	if rail:
		var sl := Slip.line(rail)
		var d: Vector3 = sl.dir if (sl.dir as Vector3).dot(b.x) >= 0.0 else -(sl.dir as Vector3)
		b = Basis(d, Vector3.UP, d.cross(Vector3.UP))
		var along := (at - (sl.top as Vector3)).dot(sl.dir)
		var half := size.x * 0.5
		along = clampf(along, half, float(sl.len) - half) if float(sl.len) > size.x else float(sl.len) * 0.5
		at = (sl.top as Vector3) + (sl.dir as Vector3) * along
		low = 1e9
		top = -1e9
		for i in 9:
			var p := at + b.x * size.x * (i / 8.0 - 0.5)
			var g := G.world.surface(p.x, p.z, at.y + 2.5)
			low = minf(low, g)
			top = maxf(top, g)
			y = maxf(y, g + 0.30)
			for id in G.build.structure.near(p, 1.2):
				var q: Build.Piece = G.build.parts.get(id)
				if q and q.data.get("form", "") == "slipway":
					y = maxf(y, q.xf.origin.y + absf(q.xf.basis.x.y) * q.size.x * 0.5 + q.size.y * 0.5 + 0.03)
		var more := Slip.short(sl, size.x)
		if more > 0:
			why = Lang.t("Стапель короток для киля %s м: на берегу лежит %s. Добавь сверху секций: %d") % [G.fmt(size.x), G.fmt(sl.dry), more]
		else:
			why = Lang.t("Киль %s м ляжет вдоль стапеля") % G.fmt(size.x)
	elif t and t.v == null:
		# На поперечные брёвна: киль ложится сверху.
		y = maxf(y, t.xf.origin.y + Mason.extent(t.xf.basis.orthonormalized(), t.size, Vector3.UP) + 0.01)
	var data := default_data(st)
	data.legs = snappedf(y - low, 0.05)
	y += Shaped.deep(data, size.x)
	var q := {"yard": true, "xf": Transform3D(b, Vector3(at.x, y + size.y * 0.5, at.z)), "size": size, "target": null, "data": data, "bad": "", "why": why}
	if top - low > 1.6 + size.x * (0.16 if rail else 0.03):
		q.bad = Lang.t("Слишком неровно: выровняй место под киль")
	elif t and t.v:
		q.bad = Lang.t("Киль кладут на берегу")
	_dress(q, st.id)
	return q


## Полозья прямо под точкой или на шаг в сторону.
static func _rail(at: Vector3) -> Build.Piece:
	var best: Build.Piece = null
	var bd := 2.4
	for id in G.build.structure.near(at, 3.2):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.data.get("form", "") != "slipway":
			continue
		var q := p.xf.affine_inverse() * at
		var d := Vector2(maxf(0.0, absf(q.x) - p.size.x * 0.5), q.z).length()
		if d < bd:
			bd = d
			best = p
	return best


static func _plan_rib(st: Dictionary, hit: Dictionary, s: Ship) -> Dictionary:
	var L := s.len()
	var q := s.xf.affine_inverse() * (hit.position as Vector3)
	var x := clampf(snappedf(q.x, 0.05), -L * 0.5 + 0.35, L * 0.5 - 0.35)
	x = minf(x, nose(s))
	if (L >= BIG or modern(s)) and x < -L * 0.5 + 0.8:
		x = -L * 0.5 + 0.25
	var bad := ""
	var k := float(st.get("k", 2))
	var even := _even(s, q.x, L, rib_half(k)) if snap else {}
	if not even.is_empty():
		x = even.x
	for p in s.ribs:
		if even.is_empty() and absf(float(p.data.x) - x) < GAP - 0.01:
			# Рядом уже стоит: сдвигаемся туда, куда смотрят.
			var d := 1.0 if q.x >= float(p.data.x) else -1.0
			x = snappedf(float(p.data.x) + d * GAP, 0.05)
	for p in s.ribs:
		if absf(float(p.data.x) - x) < GAP - 0.02:
			bad = Lang.t("Тесно: между шпангоутами нужно полметра")
	if x > nose(s) + 0.02 and modern(s) or absf(x) > L * 0.5 - (clampf(L * 0.045, 0.35, 0.9) + 0.4 if s.keel.data.get("bow", 0) == 1 and x > 0.0 and not modern(s) else 0.2):
		bad = Lang.t("Здесь киль кончается")
	var w := float(s.keel.data.get("w", rib_half(k)))
	var h := float(s.keel.data.get("h", tall(s, k)))
	if s.ribs.is_empty():
		w = rib_half(k)
		h = tall(s, k)
	# Первый шпангоут задаёт ширину судна. У остальных брёвна решают высоту: лишние уходят в надстройку, и её борта
	# заваливаются внутрь так, как положено этому месту судна.
	var d := design(s, x, w, h)
	var top := maxf(0.4, float(d.h) + tall(s, k) - h)
	var data := {"form": "rib", "keel": s.rid, "x": x, "w": d.w, "h": d.h, "m": d.m, "top": [top, top], "k": int(k)}
	if s.ribs.is_empty():
		data.base = [w, h]
	var tall := maxf(top, 0.3)
	var why := Lang.t("Первый шпангоут задаёт обводы: ширина %s, борт %s м") % [G.fmt(w * 2.0), G.fmt(h)] if s.ribs.is_empty() else (Lang.t("Выше первого на %s м: ярус надстройки") % G.fmt(rib_tall(k) - h) if rib_tall(k) > h + 0.1 else Lang.t("Ниже первого") if rib_tall(k) < h - 0.1 else Lang.t("По обводам судна")) + str(even.get("why", ""))
	var out := {"yard": true, "xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + tall * 0.5, 0)), "size": Vector3(Shaped.RIB.x, tall, float(d.w) * 2.0), "target": s.keel if s.host == null else _copy(s, s.keel), "data": data, "bad": bad, "why": why}
	_dress(out, st.id)
	return out


## Шаг шпангоутов под это судно: чем длиннее киль и шире корпус, тем он больше. Половина киля делится на 2, 4, 8 - поэтому
## шпангоуты, поставленные сначала по центру, потом посередине и снова посередине, сами попадают в этот шаг.
static func step(L: float, w: float) -> float:
	var half := L * 0.5 - 0.25
	var want := clampf(0.70 + L * 0.02 + w * 0.10, 0.8, 2.4)
	var g := half / pow(2.0, maxf(0.0, roundf(log(half / want) / log(2.0))))
	return g if g < 2.3 else g * 0.5


## Ровные места: центр киля, середина между соседями или между носом и шпангоутом, места по шагу, тот же шаг дальше.
static func _even(s: Ship, x: float, L: float, w := 1.0) -> Dictionary:
	var xs: Array[float] = []
	for p in s.ribs:
		xs.append(float(p.data.x))
	xs.sort()
	if not s.ribs.is_empty():
		w = float(s.keel.data.get("w", w))
	var best := {"x": x, "why": ""}
	var bd := [1e9]
	var put := func(at: float, why: String, bonus: float) -> void:
		if at > nose(s) + 0.01 or at < -L * 0.5 + 0.24:
			return
		for o in xs:
			if absf(o - at) < GAP - 0.01:
				return
		if absf(at - x) - bonus < float(bd[0]):
			bd[0] = absf(at - x) - bonus
			best.x = snappedf(at, 0.01)
			best.why = why
	var g := step(L, w)
	var n := roundi((L * 0.5 - 0.25) / g)
	for i in range(-n, n + 1):
		put.call(i * g, Lang.t(". По шагу %s м, место %d из %d") % [G.fmt(g), i + n + 1, n * 2 + 1], 0.0)
	put.call(0.0, Lang.t(". Ровно по центру киля"), 0.12)
	if modern(s):
		put.call(-L * 0.5 + 0.25, Lang.t(". Кормовой: по нему зашивают транец"), 0.25)
		put.call(nose(s), Lang.t(". Носовой: дальше борта сходятся на штевень"), 0.16)
	var e: Array[float] = [-L * 0.5]
	e.append_array(xs)
	e.append(L * 0.5)
	for i in e.size() - 1:
		var d := e[i + 1] - e[i]
		if xs.is_empty() or d < GAP * 2.0:
			continue
		put.call((e[i] + e[i + 1]) * 0.5, Lang.t(". Посередине между %s, по %s м") % [Lang.t("кормой и шпангоутом") if i == 0 else Lang.t("шпангоутом и носом") if i == e.size() - 2 else Lang.t("соседями"), G.fmt(d * 0.5)], 0.12)
	if xs.size() > 1:
		put.call(xs[-1] * 2.0 - xs[-2], Lang.t(". Тот же шаг, %s м") % G.fmt(xs[-1] - xs[-2]), 0.06)
		put.call(xs[0] * 2.0 - xs[1], Lang.t(". Тот же шаг, %s м") % G.fmt(xs[1] - xs[0]), 0.06)
	return best


## Вещь на палубе - штурвал, пушка, люк - встаёт по оси судна и посередине между шпангоутами, если поставить почти туда.
static func center(s: Ship, xf: Transform3D) -> Dictionary:
	var q := s.xf.affine_inverse() * xf
	var why := ""
	if absf(q.origin.z) < 0.45:
		q.origin.z = 0.0
		why = Lang.t("По оси судна")
	var xs: Array[float] = [0.0]
	for i in s.stations.size():
		xs.append(float(s.stations[i].x))
		if i:
			xs.append((float(s.stations[i].x) + float(s.stations[i - 1].x)) * 0.5)
	for x in xs:
		if absf(q.origin.x - x) < 0.24:
			q.origin.x = x
			why += (", " if why != "" else "") + (Lang.t("посередине киля") if x == 0.0 else Lang.t("ровно по шпангоутам"))
			break
	return {"xf": s.xf * q, "why": why}


static func _copy(s: Ship, p: Build.Piece) -> Build.Piece:
	var q := Build.Piece.new()
	q.id = -1
	q.item = p.item
	q.xf = s.host.global_transform * p.xf
	q.size = p.size
	q.stuff = p.stuff
	q.data = p.data
	q.v = s.host
	q.owner_id = p.owner_id
	return q


static func _plan_mast(st: Dictionary, hit: Dictionary, t: Build.Piece, s: Ship, turn: float) -> Dictionary:
	var size := size_of(st)
	var up := Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK)
	if s == null:
		var ok := t != null and (hit.normal as Vector3).y > 0.7
		return {"yard": true, "xf": Transform3D(up, (hit.position as Vector3) + Vector3(0, size.x * 0.5 - (0.5 if t == null else 0.0), 0)), "size": size, "target": t, "data": {}, "bad": "" if ok or t == null and (hit.normal as Vector3).y > 0.7 else Lang.t("Мачту ставят торчком"), "why": Lang.t("Столб") if t == null else Lang.t("Мачта на палубу: в сильный ветер может упасть")}
	var q := s.xf.affine_inverse() * (hit.position as Vector3)
	var L := s.len()
	if q.x > L * 0.44 and not s.ribs.is_empty():
		return Fittings.plan_sprit(s, size)
	var x := clampf(q.x, -L * 0.42, L * 0.42)
	var mid := ""
	if snap:
		var bd := 0.5
		for i in s.stations.size():
			var at := float(s.stations[i].x) + (0.32 if q.x > float(s.stations[i].x) else -0.32)
			var w := ""
			if i:
				at = (float(s.stations[i].x) + float(s.stations[i - 1].x)) * 0.5
				w = Lang.t(". Посередине между шпангоутами")
			if i and absf(at - q.x) < bd:
				bd = absf(at - q.x)
				x = at
				mid = w
		if absf(q.x) < 0.45 and not s.ribs.any(func(p: Build.Piece) -> bool: return absf(float(p.data.x)) < 0.32):
			x = 0.0
			mid = Lang.t(". Ровно по центру киля")
	for p in s.ribs:
		if absf(float(p.data.x) - x) < 0.32:
			x = float(p.data.x) + (0.32 if q.x >= float(p.data.x) else -0.32)
	var bad := ""
	for p in s.masts:
		if absf(float(p.data.get("x", 99.0)) - x) < 0.9:
			bad = Lang.t("Рядом уже стоит мачта")
	var on_deck := turn != 0.0 and q.y > 0.4
	var y := Shaped.KEEL.x * 0.5
	var why := Lang.t("На киль") + (Lang.t(", сквозь палубы") if not s.decks.is_empty() else "")
	if on_deck:
		y = q.y
		why = Lang.t("На палубу: держится слабо, в шторм может упасть. Поворот - поставить на киль")
	elif size.x < q.y + 1.5:
		bad = Lang.t("Мачта коротка: не выйдет над палубой")
	why += mid
	return {"yard": true, "xf": s.xf * Transform3D(up, Vector3(x, y + size.x * 0.5, 0)), "size": size, "target": _copy(s, s.keel) if s.host else s.keel, "data": {"keel": s.rid, "x": snappedf(x, 0.01), "step": "deck" if on_deck else "keel"}, "bad": bad, "why": why}


static func _inside(s: Ship, me: Vector3) -> bool:
	if s.stations.size() < 2 or me.x < float(s.stations[0].x) or me.x > float(s.stations[-1].x) + 1.0 or me.y < 0.2:
		return false
	var i := _segment(s, me.x)
	var st: Dictionary = s.stations[i]
	var b := s.stations[mini(i + 1, s.stations.size() - 1)]
	return absf(me.z) < maxf(Shaped.breadth(st, me.y - 1.0), Shaped.breadth(b, me.y - 1.0)) - 0.05


static func _segment(s: Ship, x: float) -> int:
	for i in s.stations.size() - 1:
		if x < float(s.stations[i + 1].x):
			return i
	return maxi(0, s.stations.size() - 2)


## Плавная дуга через соседние станции: f - точка на станции.
static func _bend(s: Ship, i: int, t: float, f: Callable) -> Vector3:
	return _arch(_knot(s, i, f), t)


## Точка шва поясов j в пролёте i: то же, что _bend, но дуга пояса считается один раз.
static func _belt_at(s: Ship, i: int, t: float, j: int) -> Vector3:
	var key := (s.rows() * 256 + i) * 4096 + j
	var k: Variant = s.knots.get(key)
	if k == null:
		var rows := s.rows()
		k = _knot(s, i, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j, rows))
		s.knots[key] = k
	return _arch(k, t)


## Дуга пролёта: [начало, касательная, конец, касательная, у самого ли штевня].
static func _knot(s: Ship, i: int, f: Callable) -> Array:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var pa: Vector3 = f.call(a)
	var pb: Vector3 = f.call(b)
	var dx := maxf(float(b.x) - float(a.x), 0.05)
	var tip := i + 2 - s.stations.size() if modern(s) and float(b.x) > 0.0 else -9
	var ma := pb - pa
	var mb := ma
	if i > 0:
		var z := s.stations[i - 1]
		ma = (pb - (f.call(z) as Vector3)) * dx / maxf(float(b.x) - float(z.x), 0.1)
	if i + 2 < s.stations.size():
		var z := s.stations[i + 2]
		mb = ((f.call(z) as Vector3) - pa) * dx / maxf(float(z.x) - float(a.x), 0.1)
	if tip == -1:
		mb.z = -pb.z * 0.5 * dx / maxf(float(s.stations[i + 2].x) - float(b.x), 0.05)  # дальше дуга штевня: касательная её
	return [pa, ma, pb, mb, tip == 0]


static func _arch(k: Array, t: float) -> Vector3:
	var pa: Vector3 = k[0]
	var ma: Vector3 = k[1]
	var pb: Vector3 = k[2]
	var mb: Vector3 = k[3]
	var t2 := t * t
	var t3 := t2 * t
	if k[4]:
		# У самого штевня борт заворачивает круто, поперёк киля.
		var o := pa * (2 * t3 - 3 * t2 + 1) + ma * (t3 - 2 * t2 + t) + pb * (-2 * t3 + 3 * t2) + mb * (t3 - t2)
		o.z = pb.z + (pa.z - pb.z) * sqrt(maxf(0.0, 1.0 - t))
		return o
	return pa * (2 * t3 - 3 * t2 + 1) + ma * (t3 - 2 * t2 + t) + pb * (-2 * t3 + 3 * t2) + mb * (t3 - t2)


## Точка пролёта для ровной дуги: у штевня точки чаще, чтобы заворот не вышел гранёным.
static func _along_bow(s: Ship, i: int, u: float) -> float:
	return 1.0 - (1.0 - u) * (1.0 - u) if modern(s) and i + 2 == s.stations.size() and float(s.stations[i].x) > 0.0 else u


## Собрать доску из точек краёв. push - куда сдвинуть на полтолщины.
static func _ribbon(s: Ship, lo: PackedVector3Array, hi: PackedVector3Array, push: Vector3) -> Dictionary:
	var n := lo.size()
	var c := Vector3.ZERO
	var wide := Vector3.ZERO
	var len := 0.0
	for i in n:
		c += (lo[i] + hi[i]) * 0.5 / n
		wide += (hi[i] - lo[i]) / n
		if i > 0:
			len += (lo[i] + hi[i]).distance_to(lo[i - 1] + hi[i - 1]) * 0.5
	var x := ((lo[-1] + hi[-1]) - (lo[0] + hi[0])).normalized()
	var z := (wide - x * wide.dot(x))
	z = z.normalized() if z.length() > 0.001 else x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	if y.dot(push) < 0.0:
		# Лицевая сторона всегда наружу.
		z = -z
		y = -y
		var w := lo
		lo = hi
		hi = w
	c += y * Shaped.THICK * 0.5
	var t := Transform3D(Basis(x, y, z), c)
	var inv := t.affine_inverse()
	var e := []
	var a := Vector3.INF
	var b := -Vector3.INF
	for i in n:
		for p: Vector3 in [inv * (lo[i] + y * Shaped.THICK * 0.5), inv * (hi[i] + y * Shaped.THICK * 0.5)]:
			a = a.min(p)
			b = b.max(p)
			e.append_array([snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)])
	var size := b - a
	size.y = maxf(size.y, 0.0) + Shaped.THICK
	return {"yard": true, "xf": s.xf * t, "size": size, "data": {"keel": s.rid, "e": e}, "len": len, "wide": wide.length(), "bad": ""}


## Свободные куски на этом месте: занятые промежутки по x вычитаем.
static func _free_span(taken: Array, a: float, b: float, x: float) -> Vector2:
	taken.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var best := Vector2.ZERO
	var bd := 1e9
	var from := a
	for q: Vector2 in taken + [Vector2(b, b)]:
		if q.x - from > 0.14:
			var mid := clampf(x, from, q.x)
			if absf(mid - x) < bd:
				bd = absf(mid - x)
				best = Vector2(from, q.x)
		from = maxf(from, q.y)
	return best


## Занимает ли деталь этот пояс: люк берёт сразу два.
static func covers(d: Dictionary, j: int) -> bool:
	return int(d.row) <= j and j < int(d.row) + int(d.get("rows", 1))


static func _taken(list: Array[Build.Piece], xa: float, xb: float, same: Callable) -> Array:
	var out := []
	for p in list:
		if p.data.has("row") == false and p.data.get("form", "") != "deck":
			continue
		if same.call(p.data):
			var a := maxf(float(p.data.at[0]), xa)
			var b := minf(float(p.data.at[1]), xb)
			if b - a > 0.02:
				out.append(Vector2(a, b))
	return out


static func _plan_skin(s: Ship, q: Vector3, n: Vector3, me: Vector3) -> Dictionary:
	if s.stations.size() < 2:
		return {"yard": true, "bad": Lang.t("Поставь ещё шпангоут"), "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}
	if transom(s) and me.x < float(s.stations[0].x) and (n.x < -0.5 or q.x < float(s.stations[0].x) + 0.12):
		return _plan_transom(s, q)
	var bk := beak(s)
	if bk >= 0:
		# Уступ бака: носовые шпангоуты подрублены, и если смотреть с носа, обшивается передняя стена.
		var st := s.stations[bk]
		var low := float(beak_low(s, bk))
		if q.y - Shaped.KEEL.x * 0.5 > low - 0.1 and q.x > float(st.x) - 0.5 and q.x < float(st.x) + 3.0 and me.x > float(st.x) + 0.2 and (n.x > 0.35 or absf(q.z) < Shaped.breadth(st, low) - 0.15):
			return _plan_beak(s, bk, q)
	var i := _segment(s, q.x)
	var side := 1.0 if (q.z if absf(q.z) > 0.12 else me.z) >= 0.0 else -1.0
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var t := clampf((q.x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05), 0.0, 1.0)
	var rows := s.rows()
	var most := rows + 60
	var best := -1
	var bd := 1e9
	for j in most:
		var c := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 0.5, rows))
		var d := Vector2(c.y - q.y, c.z - absf(q.z)).length()
		if d < bd:
			bd = d
			best = j
	# Занято - берём ближайший свободный пояс, сначала сверху.
	for k in most * 2:
		var j := best + (k / 2 + 1 if k % 2 == 1 else -k / 2)
		if j < 0 or j >= most or absi(j - best) > 3 and k > 7:
			continue
		var r := skin_at(s, i, side, j, q.x)
		if not r.is_empty():
			if even(s) and j >= rows:
				# Возвышение набирают поверх готового борта: сначала пояса под ним.
				for u in range(maxi(0, rows - 2), j):
					var under := skin_at(s, i, side, u, q.x)
					if not under.is_empty():
						return under
			return r
	return {"yard": true, "bad": Lang.t("Здесь уже обшито. Выше - нужен шпангоут повыше"), "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}


static var beak_round := true  # передняя стена бака дугой или прямая
static var beak_door := true  # оставить посередине проём для двери
const BEAK_DOOR := Vector2(0.92, 1.92)


## Уступ бака: последний высокий шпангоут, перед которым носовые подрублены хотя бы на 0,7 м. -1 - уступа нет.
static func beak(s: Ship) -> int:
	for i in range(s.stations.size() - 2, 0, -1):
		var a := s.stations[i]
		var b := s.stations[i + 1]
		if not a.has("p") or not b.has("p"):
			continue
		if float(a.x) < s.len() * 0.12:
			break
		if minf(float(a.top[0]), float(a.top[1])) - maxf(float(b.top[0]), float(b.top[1])) > 0.7:
			return i
	return -1


static func beak_low(s: Ship, i: int) -> float:
	var b := s.stations[i + 1]
	var top := minf(float(b.top[0]), float(b.top[1]))
	for p in s.skins:
		if p.data.has("low"):
			return float(p.data.low)
	# Стена встаёт на палубу площадки, если та уже настелена.
	var y := top
	for p in s.decks:
		if float(p.data.y) < top + 0.12 and float(p.data.y) > top - 1.35 and float(p.data.at[1]) > float(b.x) - 0.1:
			y = float(p.data.y) if y == top else maxf(y, float(p.data.y))
	return y


## У широкого бака большого корабля две двери по сторонам от бушприта: на сколько каждая отстоит от середины. 0 - дверь одна.
static func beak_ways(s: Ship, i: int) -> float:
	return 1.5 if s.keel.data.has("draw") and Shaped.breadth(s.stations[i], beak_low(s, i)) > 3.4 else 0.0


## Насколько стена выступает вперёд.
static func beak_out(s: Ship, i: int, round: bool) -> float:
	var a := s.stations[i]
	return clampf(Shaped.breadth(a, beak_low(s, i)) * 0.62, 0.5, 2.4) if round else 0.0


## Точка передней стены: k от -1 (левый борт) до 1 (правый), y - над килем.
static func beak_at(s: Ship, i: int, k: float, y: float, r: float) -> Vector3:
	var a := s.stations[i]
	var w := Shaped.breadth(a, y) + 0.03
	var x := float(a.x) + Shaped.RIB.x * 0.5 + r * pow(maxf(0.0, 1.0 - pow(absf(k), 2.3)), 0.62)
	var b := s.stations[i + 1]
	if y < minf(float(b.top[0]), float(b.top[1])):
		# Ниже кромки борта стена стоит внутри корпуса.
		var g := _segment(s, x)
		var c := s.stations[g]
		var d := s.stations[mini(g + 1, s.stations.size() - 1)]
		var t := clampf((x - float(c.x)) / maxf(float(d.x) - float(c.x), 0.05), 0.0, 1.0)
		w = minf(w, maxf(lerpf(Shaped.breadth(c, y), Shaped.breadth(d, y), t) - 0.03, absf(k) * 0.2) / maxf(absf(k), 0.05))
	return Vector3(x, y + Shaped.KEEL.x * 0.5, w * k)


## Пояс передней стены бака. С проёмом для двери низ собирается из двух половин.
static func _plan_beak(s: Ship, i: int, q: Vector3, round_ := beak_round, door := beak_door) -> Dictionary:
	var a := s.stations[i]
	var low := beak_low(s, i)
	var top := minf(float(a.top[0]), float(a.top[1]))
	var r := beak_out(s, i, round_)
	var had := s.skins.filter(func(p: Build.Piece) -> bool: return int(p.data.get("row", 0)) >= 1000)
	if not had.is_empty():
		# Стену ведём так, как начали.
		r = float(had[0].data.get("arc", 0.0))
	var best := {}
	var bd := 1e9
	for j in ceili((top - low - 0.06) / BELT):
		var y := low + j * BELT
		var open := door and y < low + BEAK_DOOR.y
		var wide := maxf(0.6, Shaped.breadth(a, y))
		var g := BEAK_DOOR.x * 0.5 / wide
		var spans: Array = [Vector2(-1, -g), Vector2(g, 1)] if open else [Vector2(-1, 1)]
		var off := beak_ways(s, i)
		if open and off > 0.0:
			var u := off / wide
			spans = [Vector2(-1, -u - g), Vector2(-u + g, u - g), Vector2(u + g, 1)]
		if r > 0.0 and s.keel.data.has("draw"):
			# Концы досок дальше разводят по синусу, поэтому края проёма берут обратным счётом: иначе он уезжает мимо двери.
			spans = spans.map(func(e: Vector2) -> Vector2: return Vector2(asin(clampf(e.x, -1.0, 1.0)), asin(clampf(e.y, -1.0, 1.0))) * 2.0 / PI)
		for e: Vector2 in spans:
			if not _taken(s.skins, e.x + 0.02, e.y - 0.02, func(d: Dictionary) -> bool: return d.side == 0 and int(d.row) == 1000 + j).is_empty():
				continue
			var mid := beak_at(s, i, (e.x + e.y) * 0.5, y + BELT * 0.5, r)
			var d := absf(mid.y - q.y) * 2.0 + (absf(mid.z - q.z) if open else 0.0)
			if d < bd:
				bd = d
				best = {"j": j, "y": y, "e": e}
	if best.is_empty():
		return _no(s, Lang.t("Передняя стена бака уже обшита"))
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var y1 := minf(float(best.y) + BELT, top + 0.05)
	var n := 13 if r > 0.0 else 3
	for c in n:
		var t := lerpf((best.e as Vector2).x, (best.e as Vector2).y, float(c) / (n - 1))
		t = sin(t * PI * 0.5) if r > 0.0 else t  # у бортов точки чаще
		lo.append(beak_at(s, i, t, best.y, r))
		hi.append(beak_at(s, i, t, y1, r))
	var out := _ribbon(s, lo, hi, Vector3(1, 0, 0))
	out.data.merge({"form": "skin", "at": [snappedf((best.e as Vector2).x, 0.01), snappedf((best.e as Vector2).y, 0.01)], "side": 0, "row": 1000 + int(best.j), "low": snappedf(low, 0.01), "arc": snappedf(r, 0.01)})
	out.beak = true
	out.why = Lang.t("Передняя стена бака, %s. Перед ней останется площадка к бушприту") % (Lang.t("дугой") if r > 0.0 else Lang.t("прямая"))
	return out


## Полукруглый край верхней палубы над передней стеной бака.
static func _beak_deck(s: Ship, i: int, y: float) -> Dictionary:
	for p in s.decks:
		if p.data.has("arc") and absf(float(p.data.y) - y) < 0.2:
			return {}
	var r := 0.0
	for p in s.skins:
		if int(p.data.get("row", 0)) >= 1000:
			r = maxf(r, float(p.data.get("arc", 0.0)))
	if r < 0.1 or y < beak_low(s, i) + 1.0:
		return {}
	var a := s.stations[i]
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for c in 13:
		var k := sin((c / 6.0 - 1.0) * PI * 0.5) * 0.97
		var p := beak_at(s, i, k, y, r) - Vector3(0.04, Shaped.THICK, 0)
		lo.append(Vector3(float(a.x) - 0.02, p.y, p.z))
		hi.append(p)
	var out := _ribbon(s, lo, hi, Vector3.UP)
	out.data.merge({"form": "deck", "at": [snappedf(float(a.x), 0.01), snappedf(float(a.x) + r, 0.01)], "y": y, "strip": -7, "arc": r, "k": maxi(2, roundi(r / 0.26))})
	out.why = Lang.t("Скруглённый край палубы бака")
	return out


## Дверь в проём передней стены.
static func _beak_leaf(s: Ship, i: int) -> Dictionary:
	var r := -1.0
	for p in s.skins:
		if int(p.data.get("row", 0)) == 1000 and float(p.data.at[0]) * float(p.data.at[1]) > 0.0:
			r = float(p.data.get("arc", 0.0))
	if r < 0.0:
		return {}
	var low := beak_low(s, i)
	var off := beak_ways(s, i)
	var inv := s.keel.xf.affine_inverse()
	var at := Vector3.INF
	for z: float in [off, -off] if off > 0.0 else [0.0]:
		var c := beak_at(s, i, z / maxf(0.6, Shaped.breadth(s.stations[i], low)), low, r)
		if not s.other.any(func(p: Build.Piece) -> bool: return p.data.form == "leaf" and (off == 0.0 or absf((inv * p.xf.origin).z - z) < 0.8)):
			at = c
			break
	if at == Vector3.INF:
		return {}
	return {"yard": true, "xf": s.xf * Transform3D(Basis.IDENTITY, at), "size": Vector3(0.15, BEAK_DOOR.y, BEAK_DOOR.x), "data": {"form": "leaf", "keel": s.rid, "p": [0.0, 0.0], "x": [0.0, 1.0], "lean": 0.0, "open": false}, "bad": "", "cost": 3, "why": Lang.t("Дверь из бака на носовую площадку")}


## Сколько метров борта остаётся в этом пролёте над нижней кромкой пояса j, где он выше всего.
static func _spare(s: Ship, i: int, k: int, j: int) -> float:
	var rows := s.rows()
	var best := -1e9
	for c in 5:
		best = maxf(best, _brim(s, i, k, c / 4.0) + Shaped.KEEL.x * 0.5 - _belt_at(s, i, c / 4.0, j).y)
	return best


static func skin_at(s: Ship, i: int, side: float, j: int, x: float, kind := "skin") -> Dictionary:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var rows := s.rows()
	var k := 1 if side > 0.0 else 0
	var list := s.skins if kind == "skin" else s.inner if kind == "inner" else s.trims
	var taken := []
	for p in list:
		var d := p.data
		if not d.has("row") or int(d.side) != int(side):
			continue
		var row := int(d.row)
		if row > j or j >= row + int(d.get("rows", 1)):
			continue
		var u := maxf(float(d.at[0]), a.x)
		var v := minf(float(d.at[1]), b.x)
		if v - u > 0.02:
			taken.append(Vector2(u, v))
	taken.append_array(Turret.spans(s, i, j, side))  # проход в башню доской не закрывают
	var span := _free_span(taken, a.x, b.x, x)
	if span == Vector2.ZERO:
		return {}
	# Верх борта: ровная линия, а у юта и бака - плавный изгиб вниз. Пояс у кромки подрезается по ней.
	var ta := _brim(s, i, k, 0.0)
	var tb := _brim(s, i, k, 1.0)
	var fresh := int(s.keel.data.get("v", 1)) >= 3
	var cut := false
	var from := 0.0
	var to := 1.0
	for q: Array in [[a, minf(ta, tb)], [b, minf(ta, tb)]]:
		if q[1] < 1e5 and Shaped.spot(q[0], j + 1, rows).y - Shaped.KEEL.x * 0.5 > float(q[1]) + (0.02 if fresh else 0.14):
			cut = true
	# Узкую полоску под самой кромкой отдельной доской не зашивают: до кромки достаёт предыдущая.
	var crown := even(s) and kind != "trim" and minf(ta, tb) < 1e5 and _spare(s, i, k, j + 1) < SLIVER and _spare(s, i, k, j + 1) > 0.012
	if cut:
		if not fresh or even(s) and _spare(s, i, k, j) < SLIVER:
			return {}
		from = 2.0
		to = -1.0
		for c in 25:
			var t := c / 24.0
			if (_belt_at(s, i, t, j) if even(s) else Shaped.spot(a, j, rows).lerp(Shaped.spot(b, j, rows), t)).y - Shaped.KEEL.x * 0.5 < _brim(s, i, k, t) - 0.012:
				from = minf(from, t)
				to = maxf(to, t)
		if to - from < 0.04:
			return {}
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var dx := maxf(float(b.x) - float(a.x), 0.05)
	if cut:
		span = Vector2(maxf(span.x, float(a.x) + dx * from), minf(span.y, float(a.x) + dx * to))
		if span.y - span.x < 0.05:
			return {}
	var tip := _along_bow(s, i, 0.5) != 0.5
	var many := 13 if cut or crown and _raise(s, i, k) != 0.0 else 9 if tip else 5
	for c in many:
		var t := (lerpf(span.x, span.y, _along_bow(s, i, c / (many - 1.0))) - float(a.x)) / dx
		var p := _belt_at(s, i, t, j)
		var r := _belt_at(s, i, t, j + 1)
		if cut or crown:
			var top := _brim(s, i, k, t) + Shaped.KEEL.x * 0.5
			r = p.lerp(r, clampf((top - p.y) / maxf(r.y - p.y, 0.02), 0.012, 1.0 + SLIVER * 1.2 / BELT if crown else 1.0))
		if kind == "trim":
			# Узкая планка вдоль шва поясов.
			var w := (r - p) * 0.24
			r = p + w
			p -= w
		if kind != "skin":
			var off := Vector2(r.y - p.y, r.z - p.z).normalized() * (Shaped.THICK + 0.004 if kind == "trim" else -Shaped.RIB.y - 0.01)
			p += Vector3(0, -off.y, off.x)
			r += Vector3(0, -off.y, off.x)
		lo.append(Vector3(p.x, p.y, maxf(p.z, 0.03) * side))
		hi.append(Vector3(r.x, r.y, maxf(r.z, 0.03) * side))
	if modern(s) and not even(s) and i + 4 > s.stations.size() and i > 0 and span.x < float(a.x) + 0.02:
		# На крутом завороте доски встречаются под углом: внахлёст, чтобы между ними не светило.
		lo[0] -= (lo[1] - lo[0]).normalized() * 0.05
		hi[0] -= (hi[1] - hi[0]).normalized() * 0.05
	if kind == "skin" and i == 0 and transom(s) and span.x < float(a.x) + 0.02:
		# Борт доходит до самого транца: он стоит позади кормового шпангоута, и между ними оставалась щель. Но не дальше: вылепленная доска
		# и сама заходит на соседа на три сантиметра, и углы борта торчали сквозь транец наружу.
		lo[0] += (lo[0] - lo[1]).normalized() * (Shaped.RIB.x * 0.5 - 0.022)
		hi[0] += (hi[0] - hi[1]).normalized() * (Shaped.RIB.x * 0.5 - 0.022)
	var out := _ribbon(s, lo, hi, Vector3(0, -0.35, side))
	out.data.merge({"form": kind, "at": [snappedf(span.x, 0.01), snappedf(span.y, 0.01)], "side": int(side), "row": j})
	if cut and even(s):
		out.data.cut = true
	out.why = Lang.t("Пояс %d из %d") % [j + 1, rows] if j < rows else Lang.t("Возвышение борта отдельной доской: начало срезано косо, конец на шпангоуте") if _raise(s, i, k) != 0.0 else Lang.t("Фальшборт")
	if kind != "skin":
		out.why = {"inner": Lang.t("Изнутри: держит воду, если пробьёт наружную"), "trim": Lang.t("Накладная доска: украшает и крепит борт")}[kind]
	return out


static func _plan_transom(s: Ship, q: Vector3) -> Dictionary:
	var a := s.stations[0]
	var rows := s.rows()
	var best := -1
	var bd := 1e9
	var sewn := {}  # какие пояса транца уже зашиты
	for p in s.skins:
		if p.data.has("row") and int(p.data.side) == 0:
			sewn[int(p.data.row)] = true
	for j in rows + 60:
		var lo := Shaped.spot(a, j, rows)
		var hi := Shaped.spot(a, j + 1, rows)
		if hi.y - Shaped.KEEL.x * 0.5 > minf(float(a.top[0]), float(a.top[1])) + (0.20 if s.keel.data.has("draw") else 0.14):
			break
		if sewn.has(j) or hi.y - lo.y < 0.03:
			continue
		var d := absf((lo.y + hi.y) * 0.5 - q.y)
		if d < bd:
			bd = d
			best = j
	if best < 0:
		return {"yard": true, "bad": Lang.t("Корма уже зашита"), "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}
	var l := PackedVector3Array()
	var h := PackedVector3Array()
	var p := Shaped.spot(a, best, rows)
	var r := Shaped.spot(a, best + 1, rows)
	var x := float(a.x) - Shaped.RIB.x * 0.5
	for c in 5:
		var k := c / 2.0 - 1.0
		l.append(Vector3(x + p.x - float(a.x), p.y, (p.z + 0.05) * k))
		h.append(Vector3(x + r.x - float(a.x), r.y, (r.z + 0.05) * k))
	var out := _ribbon(s, l, h, Vector3(-1, 0, 0))
	out.data.merge({"form": "skin", "at": [-1e5, 1e5], "side": 0, "row": best})
	out.why = Lang.t("Транец - срезанная корма")
	return out


static func _plan_deck(s: Ship, q: Vector3, me: Vector3) -> Dictionary:
	var y := snappedf(q.y - Shaped.KEEL.x * 0.5, 0.05)
	var near := 0.36
	for p in s.decks:
		if absf(float(p.data.y) - y) < near:
			near = absf(float(p.data.y) - y)
			y = float(p.data.y)
	if y < 0.3:
		return {"yard": true, "bad": Lang.t("Палубу кладут по шпангоутам: наведись на борт повыше"), "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}
	var look := s.xf.basis.inverse() * G.player.look()
	var i := _segment(s, clampf(q.x, float(s.stations[0].x) + 0.01, float(s.stations[-1].x) - 0.01))
	var m := strips(s)
	var bk := beak(s)
	if bk >= 0 and q.x > float(s.stations[bk].x) - 0.5 and me.x > float(s.stations[bk].x) - 1.6:
		var e := _beak_deck(s, bk, y)
		if not e.is_empty() and look.x > 0.0:
			return e
	var r := _deck_free(s, i, y, m, q)
	if r.is_empty():
		# Этот пролёт готов: дальше по взгляду.
		var d := 1 if look.x > 0.0 else -1
		for k: int in [i + d, i - d]:
			if k >= 0 and k < s.stations.size() - 1:
				r = _deck_free(s, k, y, m, q)
				if not r.is_empty():
					break
	if r.is_empty():
		return {"yard": true, "bad": Lang.t("Палуба здесь уже есть"), "xf": s.xf, "size": Vector3.ONE * 0.05, "target": null}
	return r


static func strips(s: Ship) -> int:
	return maxi(2, ceili(float(s.keel.data.get("w", 1.0)) * 2.0 / 0.72))


static func _deck_free(s: Ship, i: int, y: float, m: int, q: Vector3) -> Dictionary:
	var order := range(m)
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var x := clampf(q.x, a.x, b.x)
	var t := (x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05)
	var w := _bend(s, i, t, func(st: Dictionary) -> Vector3: return Vector3(0, 0, Shaped.breadth(st, y))).z
	order.sort_custom(func(p: int, r: int) -> bool: return absf(w * (2.0 * (p + 0.5) / m - 1.0) - q.z) < absf(w * (2.0 * (r + 0.5) / m - 1.0) - q.z))
	for j: int in order:
		var o := deck_at(s, i, y, j, m, q.x)
		if not o.is_empty():
			return o
	return {}


static func deck_at(s: Ship, i: int, y: float, j: int, m: int, x: float) -> Dictionary:
	var a := s.stations[i]
	var b := s.stations[i + 1]
	for st: Dictionary in [a, b]:
		if y > minf(float(st.top[0]), float(st.top[1])) + 0.12:
			return {}
	var span := _free_span(_taken(s.decks, a.x, b.x, func(d: Dictionary) -> bool: return int(d.strip) == j and absf(float(d.y) - y) < 0.1), a.x, b.x, x)
	if span == Vector2.ZERO:
		return {}
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var dx := maxf(float(b.x) - float(a.x), 0.05)
	var many := 9 if _along_bow(s, i, 0.5) != 0.5 else 5
	for c in many:
		var px := lerpf(span.x, span.y, _along_bow(s, i, c / (many - 1.0)))
		var w := maxf(0.05, _bend(s, i, (px - float(a.x)) / dx, func(st: Dictionary) -> Vector3: return Vector3(0, 0, Shaped.breadth(st, y))).z - 0.02)
		var over := float(b.get("rake", 0.0)) * y * (px - float(a.x)) / dx
		if a.has("lean"):
			over = Shaped.fore(a, y) * (1.0 - (px - float(a.x)) / dx)
		lo.append(Vector3(px + over, y + Shaped.KEEL.x * 0.5 - Shaped.THICK, w * (2.0 * j / m - 1.0)))
		hi.append(Vector3(px + over, y + Shaped.KEEL.x * 0.5 - Shaped.THICK, w * (2.0 * (j + 1) / m - 1.0)))
	var out := _ribbon(s, lo, hi, Vector3.UP)
	out.data.merge({"form": "deck", "at": [snappedf(span.x, 0.01), snappedf(span.y, 0.01)], "y": y, "strip": j, "k": maxi(1, roundi(float(out.wide) / 0.26))})
	out.why = Lang.t("Палуба на %s м над килем. Не клади одну полосу - выйдет люк") % G.fmt(y)
	return out


## Весь пояс или весь пролёт палубы разом: что ещё не положено рядом с этой доской.
static func run(q: Dictionary, t: Build.Piece) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s := ship_of(t)
	if s == null or not q.has("data"):
		return out
	var d: Dictionary = q.data
	if d.get("form", "") in ["skin", "inner", "trim"] and int(d.side) != 0:
		for i in s.stations.size() - 1:
			var r := skin_at(s, i, float(d.side), int(d.row), (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5, d.form)
			if not r.is_empty():
				out.append(r)
	elif d.get("form", "") == "deck":
		var i := _segment(s, (float(d.at[0]) + float(d.at[1])) * 0.5)
		var m := strips(s)
		for j in m:
			var r := deck_at(s, i, float(d.y), j, m, float(d.at[0]))
			if not r.is_empty():
				out.append(r)
	for r in out:
		r.cost = maxi(1, roundi(float(r.len) * float(r.wide) / 0.5 + 0.2))
		r.data.n = r.cost
	return out


## Где обшивки не хватает: [точка в осях киля, площадь]. Последним - доля закрытого борта.
static func gaps(s: Ship) -> Array:
	var out := []
	var miss := 0.0
	var whole := 0.0
	var rows := s.rows()
	# Доски заранее разложены по борту и поясу: перебирать всю обшивку на каждый пояс стоило галеону двух секунд.
	var belts: Array[Dictionary] = [{}, {}]  # пояс -> отрезки по длине
	for p: Build.Piece in s.skins + s.inner:
		if not p.data.has("row") or int(p.data.get("side", 0)) == 0:
			continue
		var belt := belts[1 if float(p.data.side) > 0.0 else 0]
		for j in range(int(p.data.row), int(p.data.row) + int(p.data.get("rows", 1))):
			if not belt.has(j):
				belt[j] = PackedVector2Array()
			belt[j] = belt[j] + PackedVector2Array([Vector2(float(p.data.at[0]), float(p.data.at[1]))])
	for i in s.stations.size() - 1:
		var a := s.stations[i]
		var b := s.stations[i + 1]
		var xa := float(a.x)
		var xb := float(b.x)
		var line: Array[Vector3] = [_bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, 0, rows))]  # границы поясов, у бортов они одни
		for side: float in [-1.0, 1.0]:
			var k := 1 if side > 0.0 else 0
			var top := minf(float(a.top[k]), float(b.top[k]))
			for j in rows + 60:
				if line.size() < j + 2:
					line.append(_bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, j + 1, rows)))
				var lo := line[j]
				var hi := line[j + 1]
				if hi.y - Shaped.KEEL.x * 0.5 > top + 0.2 or even(s) and lo.y - Shaped.KEEL.x * 0.5 > top - SLIVER:
					break
				var wide := lo.distance_to(hi)
				var len := maxf(xb - xa, 0.05)
				whole += wide * len
				var taken := []  # и открытый люк не пробоина: волну в него считает Surge
				for q: Vector2 in belts[k].get(j, PackedVector2Array()):
					var from_ := maxf(q.x, xa)
					var till := minf(q.y, xb)
					if till - from_ > 0.02:
						taken.append(Vector2(from_, till))
				taken.append_array(Turret.spans(s, i, j, side))  # за проходом сама башня
				taken.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
				# Верхняя доска сходит на нет у самого планширя: короткий клин над ней - не дыра.
				var least := 0.6 if hi.y - Shaped.KEEL.x * 0.5 > top else 0.05
				var from := xa
				for q: Vector2 in taken + [Vector2(xb, xb)]:
					if q.x - from > least:
						var c := (lo + hi) * 0.5
						out.append([Vector3((from + q.x) * 0.5, c.y, c.z * side), (q.x - from) * wide, i, side, j, from, q.x, (q.x - from) * wide])
						miss += (q.x - from) * wide
					from = maxf(from, q.y)
	if (s.len() >= BIG or modern(s)) and not s.ribs.is_empty():
		var a := s.stations[0]
		var back: Array[Build.Piece] = s.skins.filter(func(p: Build.Piece) -> bool: return p.data.has("row") and int(p.data.side) == 0)
		for j in rows + 60:
			var lo := Shaped.spot(a, j, rows)
			var hi := Shaped.spot(a, j + 1, rows)
			if hi.y - Shaped.KEEL.x * 0.5 > minf(float(a.top[0]), float(a.top[1])) + 0.2:
				break
			if hi.y - lo.y < 0.03:
				continue
			var area := (lo.z + hi.z) * (hi.y - lo.y)
			whole += area
			if _taken(back, -1e6, 1e6, func(d: Dictionary) -> bool: return d.side == 0 and int(d.row) == j).is_empty():
				out.append([Vector3(float(a.x), (lo.y + hi.y) * 0.5, 0), area, -1, 0.0, j, float(a.x), float(a.x), area])
				miss += area
	# Мешок с песком затыкает дыру рядом с собой, но немного сочится.
	for p in s.other:
		if p.data.form != "bag":
			continue
		var at := Vector3(float(p.data.x), float(p.data.y), float(p.data.z))
		var cap := 0.55
		for q: Array in out:
			if cap > 0.0 and (q[0] as Vector3).distance_to(at) < 0.8:
				var take := minf(cap, float(q[1]))
				q[1] = float(q[1]) - take * (0.995 if p.data.has("tight") else 0.93)
				cap -= take
	out.append(1.0 - miss / maxf(whole, 0.01))
	return out


# --- после укладки


## Первый шпангоут задал обводы: киль их запоминает и получает штевни под стать борту.
static func placed(item: String, data: Dictionary, t: Build.Piece) -> void:
	# Простую доску на берегу остов уже учёл сам, см. changed.
	if t == null or t.v != null or item == "rib" or data.get("form", "") in ["port", "coam", "balcony", "turret"]:
		touch()
	if data.get("form", "") == "port":
		clear(t, data)
	if data.get("form", "") == "coam":
		var b := ship_of(t)
		for p in b.other if b else []:
			if p.data.form == "coam" and absf(float(p.data.x) - float(data.x)) < 0.02 and absf(float(p.data.y) - float(data.y)) < 0.02 and absf(float(p.data.get("z", 0.0)) - float(data.get("z", 0.0))) < 0.02:
				Hatch.carve(b, data, p.size, float(data.get("z", 0.0)))
				break
		return
	if data.get("form", "") == "balcony":
		var b := ship_of(t)
		if b:
			Balcony.placed(b, data)
		return
	if data.get("form", "") == "turret":
		var b := ship_of(t)
		if b:
			Turret.settle(b, data)
		return
	if item != "rib" or t == null:
		return
	var s := ship_of(t)
	if s == null:
		return
	if not data.has("base"):
		# Борт на носу подняли - за ним вытягивается и форштевень.
		var prow := 0.0
		for p in s.ribs:
			if float(p.data.x) > s.len() * 0.22:
				prow = maxf(prow, maxf(float(p.data.top[0]), float(p.data.top[1])))
		if prow > maxf(float(s.keel.data.get("rise", 1.0)), float(s.keel.data.get("prow", 0.0))) + 0.05:
			var k: Dictionary = s.keel.data.duplicate(true)
			k.prow = snappedf(prow + 0.1, 0.01)
			replace(s.keel, s.host, k)
			touch()
		return
	var w: float = data.base[0]
	var h: float = data.base[1]
	var d: Dictionary = s.keel.data.duplicate(true)
	d.w = w
	d.h = h
	d.n = clampi(roundi(Shaped.arc(w, h, lines(s.len(), w, h, int(d.get("hull", 0))).mid if int(d.get("v", 1)) >= 2 else 2.7) / BELT), 3, 400)
	d.rise = snappedf(float(design(s, s.len() * 0.5, w, h).h), 0.01)
	replace(s.keel, s.host, d)
	touch()


## Убрать деталь без обломков: её место займёт другая.
static func drop(p: Build.Piece, host: Vehicle) -> void:
	if host:
		host._free_part(p, true)
		return
	G.build.lifting = true
	G.build.remove(p.id)
	G.build.lifting = false


## Та же деталь с другими данными: форма и столкновения строятся заново.
static func replace(p: Build.Piece, host: Vehicle, data: Dictionary, size := Vector3.ZERO, xf := Transform3D.IDENTITY) -> void:
	var sz := p.size if size == Vector3.ZERO else size
	var at := p.xf if size == Vector3.ZERO else xf
	data.ver = int(data.get("ver", 0)) + 1
	if host:
		var hp := p.hp
		var world := host.global_transform * at
		host._free_part(p, true)
		host.attach(p.item, world, sz, data)
		host.parts[-1].hp = hp
	else:
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false
		G.build.add(p.item, at, sz, data)


# --- подрубка и пробоины


## Уровень, по которому подрубят ветвь: если рядом стоит уже подрубленная, берём её высоту.
static func trim_level(t: Build.Piece, at: Vector3) -> Dictionary:
	var s := ship_of(t)
	if s == null:
		return {}
	var q := s.xf.affine_inverse() * at
	var k := 1 if q.z >= 0.0 else 0
	var y := q.y - Shaped.KEEL.x * 0.5
	var why := ""
	var bd := 0.42
	for p in s.ribs:
		var mine := absf(float(p.data.x) - float(t.data.x)) < 0.05
		for e in 2:
			if mine and e == k:
				continue
			var d := absf(float(p.data.top[e]) - y) + absf(float(p.data.x) - float(t.data.x)) * 0.02
			if d < bd and float(p.data.top[e]) < float(t.data.top[k]) - 0.03:
				bd = d
				y = float(p.data.top[e])
				why = Lang.t("вровень с соседним") if not mine else Lang.t("вровень с другим бортом")
	if y > float(t.data.top[k]) - 0.04 or y < 0.3:
		return {}
	return {"y": snappedf(y, 0.01), "k": k, "why": why}


static func trim(t: Build.Piece, lv: Dictionary) -> void:
	var real: Build.Piece = t.v._real(t) if t.v else t
	if real == null:
		return
	var d: Dictionary = real.data.duplicate(true)
	d.top[int(lv.k)] = float(lv.y)
	var s := ship_of(t)
	var base := s.keel.xf
	var tall := maxf(maxf(float(d.top[0]), float(d.top[1])), 0.3)
	replace(real, t.v, d, Vector3(real.size.x, tall, real.size.z), base * Transform3D(Basis.IDENTITY, Vector3(float(d.x), Shaped.KEEL.x * 0.5 + tall * 0.5, 0)))
	touch()


const SHELF := Vector2(0.27, 0.10)  # руслень: на сколько юферсы вынесены за борт и насколько они ниже его кромки


## Ванты с выбленками: сеть от двух соседних шпангоутов к верху мачты. По ней лезут, и мачту она держит за двоих.
static func weave(mast: Build.Piece, side: float, s: Ship = null, lvl := 0) -> Dictionary:
	if s == null:
		s = ship_of(mast)
	if s == null or s.ribs.size() < 2:
		return {"bad": Lang.t("Ванты крепят к шпангоутам: поставь их у мачты")}
	for p in s.other:
		if p.data.form == "net" and float(p.data.side) == side and int(p.data.mast) == int(mast.data.get("rid", -1)) and int(p.data.get("lvl", 0)) == lvl:
			return {"bad": Lang.t("С этого борта ванты уже есть")} if float(p.data.get("done", 1.0)) >= 1.0 else {"more": p}
	var x := float(mast.data.get("x", 0.0))
	var my := s.xf.affine_inverse() * (mast.xf if s.host == null or mast.v else s.host.global_transform * mast.xf).origin
	var foot_y := my.y - mast.size.x * 0.5
	var parts := Spars.parts(mast)
	var c: Array[Vector3] = []
	var more := {}
	if lvl == 1:
		# Стень-ванты: от краёв марса к салингу.
		var ld := Spars.lead(maxf(mast.size.y, mast.size.z))
		var lo := foot_y + float(parts[1]) - 0.32
		var hi := foot_y + (float(parts[3]) - 0.02 if float(parts[3]) > 0.0 else mast.size.x - 1.1)
		c = [Vector3(x - 0.50, lo, Spars.rim(mast) * side), Vector3(x + 0.62, lo, Spars.rim(mast) * side), Vector3(x + float(ld[1]) - 0.12, hi, 0.13 * side), Vector3(x + float(ld[1]) + 0.08, hi, 0.13 * side)]
		more = {"lvl": 1, "n5": 4}
	else:
		var list := s.ribs.duplicate()
		list.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return absf(float(a.data.x) - x + 0.6) < absf(float(b.data.x) - x + 0.6))
		var a: Build.Piece = list[0]
		var b: Build.Piece = list[1]
		var top := foot_y + mast.size.x - 0.7
		if not parts.is_empty():
			# У большой мачты ванты идут веером: первая почти у самой мачты, последняя далеко в корму.
			var wide := Rigging.spread(mast, 0.0)
			for p: Build.Piece in list:
				if absf(float(p.data.x) - x - 0.1) < absf(float(b.data.x) - x - 0.1):
					b = p
			a = null
			for p: Build.Piece in list:
				if float(p.data.x) < float(b.data.x) - 0.5 and (a == null or absf(float(p.data.x) - x + wide) < absf(float(a.data.x) - x + wide)):
					a = p
			if a == null:
				a = list[0] if list[0] != b else list[1]
			top = foot_y + minf(float(parts[1]) + 0.95, float(parts[2]) - 0.1)
			more = {"n5": clampi(roundi(absf(float(b.data.x) - float(a.data.x)) / 0.55) + 1, 4, 10)}
		if float(a.data.x) > float(b.data.x):
			var t := a
			a = b
			b = t
		var k := 1 if side > 0.0 else 0
		# Ванты садятся не в доски, а на руслень - полку снаружи борта под самым планширем.
		var y := minf(float(a.data.top[k]), float(b.data.top[k])) - SHELF.y
		var foot := func(r: Build.Piece) -> Vector3: return Vector3(float(r.data.x), Shaped.KEEL.x * 0.5 + y, (Shaped.breadth(r.data, y) + SHELF.x) * side)
		c = [foot.call(a), foot.call(b), Vector3(x - 0.16, top, 0.12 * side), Vector3(x + 0.16, top, 0.12 * side)]
		more.shelf = true
	var mid := (c[0] + c[1] + c[2] + c[3]) * 0.25
	var q := []
	for p: Vector3 in c:
		q.append(G.arr(p - mid))
	var h := c[2].y - mid.y
	var data := {"form": "net", "keel": s.rid, "side": int(side), "mast": 0, "q": q, "x": x}
	data.merge(more)
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, mid), "size": Vector3(0.3, h * 2.0, 0.6), "data": data, "cost": clampi(ceili(c[0].distance_to(c[2]) * 0.8), 4, 24)}


## Вырезать в обшивке окно под люк: доски этих поясов укорачиваются до его краёв.
static func clear(t: Build.Piece, data: Dictionary) -> void:
	var s := ship_of(t)
	if s == null:
		return
	for p in s.skins + s.inner:
		if p.data.form == "port" or p.data.side == 0 or int(p.data.side) != int(data.side) or int(p.data.row) < int(data.row) or int(p.data.row) >= int(data.row) + int(data.rows):
			continue
		var a := float(p.data.at[0])
		var b := float(p.data.at[1])
		if minf(b, float(data.at[1])) - maxf(a, float(data.at[0])) > 0.02:
			_split(p, s.host, [[a, float(data.at[0])], [float(data.at[1]), b]])
	touch()


## Оставить от доски только куски между этими местами киля.
static func _split(p: Build.Piece, host: Vehicle, keep: Array) -> void:
	var xf := p.xf if host == null else host.global_transform * p.xf
	var e: Array = p.data.e
	var n := e.size() / 6
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var far := PackedFloat32Array([0.0])
	for i in n:
		lo.append(Vector3(e[i * 6], e[i * 6 + 1], e[i * 6 + 2]))
		hi.append(Vector3(e[i * 6 + 3], e[i * 6 + 4], e[i * 6 + 5]))
		if i > 0:
			far.append(far[-1] + (lo[i] + hi[i]).distance_to(lo[i - 1] + hi[i - 1]) * 0.5)
	var a := float(p.data.at[0])
	var b := float(p.data.at[1])
	var out := []
	for g: Array in keep:
		if float(g[1]) - float(g[0]) > 0.06:
			out.append([far[-1] * (float(g[0]) - a) / (b - a), far[-1] * (float(g[1]) - a) / (b - a), p.data.get("tips", [0.0, 0.0])])
	_rebuild(p, host, xf, lo, hi, far, out)


## Проломить доску: в радиусе r дерева не остаётся, по краям щепа. Несколько досок рядом - пробоина любой формы.
static func breach(p: Build.Piece, host: Vehicle, at: Vector3, r: float) -> bool:
	var xf := p.xf if host == null else host.global_transform * p.xf
	var q := xf.affine_inverse() * at
	var e: Array = p.data.e
	var n := e.size() / 6
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	var far := PackedFloat32Array([0.0])
	for i in n:
		lo.append(Vector3(e[i * 6], e[i * 6 + 1], e[i * 6 + 2]))
		hi.append(Vector3(e[i * 6 + 3], e[i * 6 + 4], e[i * 6 + 5]))
		if i > 0:
			far.append(far[-1] + (lo[i] + hi[i]).distance_to(lo[i - 1] + hi[i - 1]) * 0.5)
	var len := far[-1]
	var best := 0.0
	var bd := 1e9
	for c in 41:
		var u := len * c / 40.0
		var a := _along(lo, far, u)
		var b := _along(hi, far, u)
		var g := Geometry3D.get_closest_point_to_segment(q, a, b)
		if g.distance_to(q) < bd:
			bd = g.distance_to(q)
			best = u
	if bd > r:
		return false
	var half := maxf(0.13, sqrt(maxf(r * r - bd * bd, 0.0)))
	var tips: Array = p.data.get("tips", [0.0, 0.0])
	var keep := []
	for g: Array in [[0.0, best - half, [tips[0], 1.0]], [best + half, len, [1.0, tips[1]]]]:
		if g[1] - g[0] > 0.22:
			keep.append(g)
	_rebuild(p, host, xf, lo, hi, far, keep)
	touch()
	return true


## Заменить доску её кусками: [начало, конец по длине, острота концов].
static func _rebuild(p: Build.Piece, host: Vehicle, xf: Transform3D, lo: PackedVector3Array, hi: PackedVector3Array, far: PackedFloat32Array, keep: Array) -> void:
	var len := far[-1]
	if host:
		host._free_part(p, true)
	else:
		G.build.lifting = true
		G.build.remove(p.id)
		G.build.lifting = false
	var axis := xf.basis
	for g: Array in keep:
		var l2 := PackedVector3Array()
		var h2 := PackedVector3Array()
		for c in 5:
			var u := lerpf(g[0], g[1], c / 4.0)
			# Точки взяты с середины толщины, а _ribbon кладёт доску лицом наружу: без сдвига обрезок выступал бы из ряда.
			l2.append(_along(lo, far, u) - Vector3(0, Shaped.THICK * 0.5, 0))
			h2.append(_along(hi, far, u) - Vector3(0, Shaped.THICK * 0.5, 0))
		var s := Ship.new()
		s.xf = xf
		s.rid = int(p.data.keel)
		var o := _ribbon(s, l2, h2, Vector3.UP)
		var d: Dictionary = p.data.duplicate(true)
		d.erase("hack")
		d.e = o.data.e
		d.tips = g[2]
		var x0 := float(p.data.at[0])
		var x1 := float(p.data.at[1])
		var back := axis.x.dot((o.xf as Transform3D).basis.x) < 0.0
		if absf(x0) < 1e4:
			d.at = [snappedf(lerpf(x0, x1, g[0] / len), 0.01), snappedf(lerpf(x0, x1, g[1] / len), 0.01)]
		if back:
			d.tips = [d.tips[1], d.tips[0]]
		d.n = 1
		if host:
			host.attach(p.item, o.xf, o.size, d)
			host.parts[-1].hp = p.hp
		else:
			G.build.add(p.item, o.xf, o.size, d)


static func _along(a: PackedVector3Array, far: PackedFloat32Array, u: float) -> Vector3:
	for i in a.size() - 1:
		if u <= far[i + 1] or i == a.size() - 2:
			return a[i].lerp(a[i + 1], clampf((u - far[i]) / maxf(far[i + 1] - far[i], 1e-4), 0.0, 1.0))
	return a[-1]
