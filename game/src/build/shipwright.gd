class_name Shipwright
## Чертежи судов на киле: от шлюпки до галеона. Собираются из тех же деталей, что кладёт игрок, и теми же правилами.
## l - киль, k - брёвен в шпангоуте, bow и stern - на сколько выше борт на баке и юте (целыми поясами по Yard.BELT), decks - палубы над килем,
## masts - [место вдоль киля долей, высота, рей].

## Между палубами на судах от кеча и больше - рост с запасом: 2,35 м от настила до настила, под балками остаётся 2,1.
## decks - настилы снизу вверх. floor - нижний из них пол трюма (пайолы): под ним до киля лежит балласт. h - высота борта, если
## она не от k: k тогда только ширина.
static var PLANS: Dictionary = _plans()

const OWN: Dictionary = {
	"longboat": {"l": 9.0, "k": 2.6, "h": 1.15, "hull": 4, "gap": 0.62, "bow": 0.0, "stern": 0.0, "decks": [0.18], "masts": [[0.17, 5.6, 1]], "rig": "sprit", "open": true, "kit": true, "oars": [2.5, 0.35, -0.55, -1.45, -2.35], "bench": [-3.4]},
	"fluyt": {"age": "early", "l": 22.0, "k": 8.0, "h": 4.15, "floor": true, "hull": 3, "bow": 0.4, "stern": 1.9, "zones": [[-0.26, 5.92, true], [9.0, 0.0, false]], "decks": [0.55, 3.30, 5.70], "round": 1, "sprit": 6.0, "masts": [[0.26, 18.0, 2], [0.0, 20.5, 0], [-0.30, 15.0, 0, "mizzen"]], "cabin": true},
	"boat": {"l": 4.4, "k": 0.95, "hull": 4, "gap": 0.62, "bow": 0.0, "stern": 0.0, "decks": [0.14], "masts": [], "rows": 2, "rig": "none", "kit": true},
	"sailboat": {"l": 5.4, "k": 1.25, "hull": 4, "gap": 0.62, "bow": 0.0, "stern": 0.0, "decks": [0.14], "masts": [[0.225, 4.0, 1]], "rows": 1, "bench": 3, "rig": "lug", "kit": true},
	"gig": {"l": 8.6, "k": 0.95, "h": 0.68, "hull": 4, "gap": 0.62, "bow": 0.0, "stern": 0.0, "decks": [0.14], "masts": [], "rows": 6, "rig": "none", "kit": true},
	"barge": {"l": 7.6, "k": 1.7, "h": 0.86, "hull": 4, "gap": 0.62, "bow": 0.0, "stern": 0.0, "decks": [0.16], "masts": [[0.20, 4.8, 1]], "rows": 4, "bench": 5, "rig": "lug", "kit": true},
	"dinghy": {"l": 5.6, "k": 1.25, "hull": 4, "gap": 0.62, "bow": 0.0, "stern": 0.0, "decks": [0.14], "masts": [], "rows": 2, "rig": "none", "kit": true},
	"cutter": {"l": 10.0, "k": 3.0, "h": 1.75, "bow": 0.0, "stern": 0.0, "decks": [0.85], "masts": [[0.13, 11.0, 1]], "sprit": 4.8, "rig": "cutter", "tiller": 1.5, "kit": true, "oars": [-0.4, -1.6], "bench": [-4.0]},
	"brig": {"l": 17.0, "k": 6.2, "h": 3.65, "floor": true, "zones": [[-0.205, 5.37, true], [9.0, 0.0, false]], "bow": 0.28, "stern": 1.72, "sheer": true, "decks": [0.42, 2.80, 5.15], "round": 1, "sprit": 5.0, "masts": [[0.22, 16.0, 0], [-0.16, 17.5, 0]], "cabin": true},
	"sloop": {"l": 7.0, "k": 2.1, "h": 1.32, "bow": 0.0, "stern": 0.0, "decks": [0.52], "masts": [[0.14, 8.0, 1]], "sprit": 2.6, "rig": "sloop", "open": true, "tiller": 1.1, "kit": true, "oars": [0.0, -0.95], "bench": [-2.7]},
	"ketch": {"l": 13.0, "k": 5.0, "h": 3.50, "floor": true, "bow": 0.28, "stern": 0.56, "decks": [0.34, 2.68], "masts": [[0.16, 13.5, 0], [-0.24, 10.0, 0, "gaff"]], "cabin": true, "sprit": 4.4},
	"galleon": {"name": "galleon", "h": 6.40, "floor": true, "zones": [[-0.36, 10.22, true], [-0.15, 7.87, true], [0.16, 0.0, false], [0.33, 7.87, true], [9.0, 6.30, false]], "beak": 0.33, "l": 24.0, "k": 11.5, "bow": 2.45, "stern": 3.4, "decks": [0.60, 2.95, 5.30, 7.65, 10.0], "round": 1, "gallery": [3, 3], "guns": 2, "sprit": 7.0, "figure": "figure_dragon", "masts": [[0.235, 21.0, 2], [-0.10, 25.0, 0], [-0.30, 19.0, 0, "mizzen"]], "cabin": true},
}


## Большие корабли по их настоящим размерам. l - длина по батарейной палубе и b - ширина, м; tiers - портов на борт снизу вверх,
## последний ярус стоит на открытой палубе; orlop - ниже батарей ещё жилая палуба; fc - лёгких пушек на борт в баке; poop - полуют;
## gap - шаг шпангоутов, м, если портам тесно между люками палубы; qd - докуда вперёд идут шканцы, доля длины; qg - сколько на них лёгких пушек на борт; gallery - [этажей кормовых окон, пролётов по бортам]; sill - нижний косяк портов над водой, м.
## Мерили по известным судам: «Виктори» 57 x 15,8, «Беллона» 51 x 14,3, ост-индцы в 1400 тонн 53 x 13.
const RATED: Dictionary = {
	"indiaman": {"name": "indiaman", "gap": 1.45, "l": 36.0, "b": 10.0, "tiers": [9, 8], "fc": 1, "qd": -0.20, "poop": true, "gallery": [2, 3], "figure": "figure_horse"},
	"indiaman3": {"name": "indiaman", "gap": 1.62, "l": 44.0, "b": 11.5, "tiers": [11, 11, 9], "fc": 1, "qd": -0.18, "poop": true, "gallery": [3, 3], "figure": "figure_horse"},
	"indiaman4": {"name": "indiaman", "gap": 2.1, "l": 50.0, "b": 13.2, "tiers": [13, 13, 11], "orlop": true, "fc": 1, "qd": -0.18, "poop": true, "gallery": [3, 3], "figure": "figure_horse"},
	"liner1": {"name": "liner", "gap": 2.3, "l": 57.0, "b": 16.0, "tiers": [15, 15, 12], "orlop": true, "fc": 3, "qg": 5, "poop": true, "gallery": [3, 3], "figure": "figure_eagle"},
	"liner2": {"name": "liner", "gap": 2.7, "l": 54.0, "b": 15.2, "tiers": [14, 14, 11], "orlop": true, "fc": 3, "qg": 4, "poop": true, "gallery": [3, 3], "figure": "figure_eagle"},
	"liner74": {"name": "liner", "gap": 2.4, "l": 51.0, "b": 14.3, "tiers": [14, 11], "orlop": true, "fc": 3, "qg": 5, "poop": true, "gallery": [2, 3], "figure": "figure_eagle"},
	"liner64": {"name": "liner", "gap": 1.51, "l": 48.5, "b": 13.5, "tiers": [13, 11], "orlop": true, "fc": 2, "poop": true, "gallery": [2, 3], "figure": "figure_eagle"},
	"liner50": {"name": "liner", "gap": 1.64, "l": 44.5, "b": 12.3, "tiers": [11, 9], "orlop": true, "fc": 2, "poop": true, "gallery": [2, 3], "figure": "figure_eagle"},
	"liner80": {"name": "liner", "gap": 1.9, "l": 59.0, "b": 15.3, "tiers": [15, 14], "orlop": true, "fc": 3, "qg": 8, "poop": true, "hull": 2, "gallery": [2, 3], "figure": "figure_horse"},
	"frigate28": {"name": "liner", "gap": 1.22, "l": 36.0, "b": 10.3, "tiers": [12], "orlop": true, "fc": 0, "qg": 2, "qd": -0.12, "hull": 2, "sill": 2.1, "gallery": [1, 1], "figure": "figure_horse"},
	"frigate38": {"name": "liner", "gap": 1.33, "l": 46.0, "b": 12.0, "tiers": [14], "orlop": true, "fc": 2, "qg": 3, "qd": -0.10, "hull": 2, "sill": 2.1, "gallery": [1, 2], "figure": "figure_horse"},
	"frigate44": {"name": "liner", "gap": 1.43, "l": 53.0, "b": 13.3, "tiers": [15], "orlop": true, "fc": 3, "qg": 4, "qd": -0.08, "hull": 2, "sill": 2.2, "gallery": [1, 3], "figure": "figure_eagle"},
}
const RAIL := 1.15  # борт вокруг шканцев большого корабля: по грудь, в нём порты лёгких пушек
const PROW := 0.42  # борт перед баком большого корабля: через него ступают на гальюн
const PITCH := 2.45  # от настила до настила на большом корабле: под балками в рост с запасом


static func _plans() -> Dictionary:
	var out := OWN.duplicate(true)
	for id: String in RATED:
		out[id] = rated(RATED[id])
	return out


## Чертёж большого корабля: высоты палуб, борт, мачты и шаг шпангоутов выходят из длины, ширины и числа ярусов.
static func rated(p: Dictionary) -> Dictionary:
	var l := float(p.l)
	var tiers: Array = p.tiers
	var decks := [0.80]
	for i in tiers.size() + (1 if p.get("orlop", false) else 0):
		decks.append(snappedf(float(decks[-1]) + PITCH, 0.05))
	var main := float(decks[-1])
	var low := float(decks[decks.size() - tiers.size()])  # нижняя батарея
	var qd := float(p.get("qd", -0.06))
	var roof := main + PITCH
	decks.append(roof)
	var zones := []
	if p.get("poop", false):
		decks.append(roof + PITCH)
		zones.append([minf(-0.34, qd - 0.10), roof + PITCH + Draft.LIP, true])
	zones.append_array([[qd, roof + RAIL, true, RAIL], [0.20, main + 1.25, false], [0.365, roof + Draft.LIP, true], [9.0, main + PROW, false]])
	var most := float(tiers.max())
	var tall := main + float(p.b) * 3.0  # грот от киля до клотика: над палубой три ширины судна
	return {"name": p.get("name", "liner"), "l": l, "k": (float(p.b) * 0.5 - 0.55) / 0.32, "h": main + 1.25, "gap": float(p.get("gap", snappedf(clampf(0.81 * l / most, 2.4, 3.4), 0.01))), "floor": true, "zones": zones, "beak": 0.365, "hull": int(p.get("hull", 1)), "bow": 2.2, "stern": 4.2,
		"decks": decks, "round": 1, "gallery": p.gallery, "guns": tiers.size(), "tiers": tiers, "fc": int(p.get("fc", 0)), "qg": int(p.get("qg", 3)), "draw": snappedf(low + 0.23 - float(p.get("sill", 1.5)), 0.05), "sprit": snappedf(l * 0.29, 0.5), "figure": p.get("figure", "figure_eagle"),
		"masts": [[0.29, snappedf(main + float(p.b) * 2.75, 0.5), 4], [0.03, snappedf(tall, 0.5), 4], [-0.27, snappedf(main + float(p.b) * 2.15, 0.5), 3, "cross"]], "rig": p.get("rig", "ship"), "cabin": true}


## Чертежи сверх готовых: предельные размеры проверяются прогонами. Лодки прежних записей остаются такими, какими их строили.
static var drafts: Dictionary = {
	"boat_1": {"l": 4.4, "k": 0.95, "hull": 4, "gap": 0.62, "bow": 0.0, "stern": 0.0, "decks": [0.14], "masts": [], "rows": 2},
	"sailboat_1": {"l": 5.4, "k": 1.25, "hull": 4, "gap": 0.62, "bow": 0.0, "stern": 0.0, "decks": [0.14], "masts": [[0.225, 4.0, 1]], "rows": 1, "bench": 3},
}


## Высота борта по чертежу.
static func tall(c: Dictionary) -> float:
	return float(c.h) if c.has("h") else 0.44 + 0.20 * float(c.k) if int(c.get("hull", 0)) == 4 else Yard.rib_tall(c.k)


static var _kept: Dictionary = {}  # готовые чертежи: большое судно считается секунды, а копия - мгновение
static var _lock := Mutex.new()


## Детали судна в осях киля, вперёд - x. stage: 0 - киль и шпангоуты, 1 - обшивка, 2 - палубы, 3 - всё с парусами.
static func parts(name: String, stage := 3) -> Array:
	var c: Dictionary = PLANS[name] if PLANS.has(name) else G.peek(drafts, name)
	var key := "%s/%d/%d" % [name, stage, c.hash()]
	_lock.lock()
	var had: Array = _kept.get(key, [])
	_lock.unlock()
	if had.is_empty():
		had = Baked.plan(name) if stage == 3 else []
		if had.is_empty():
			had = _draw(name, stage)
		_lock.lock()
		if _kept.size() > 24:
			_kept.erase(_kept.keys()[0])
		_kept[key] = had
		_lock.unlock()
	return again(had)


## Копия готового списка деталей. Свои номера у каждого судна: по ним канаты находят мачты, а доски киль.
static func again(had: Array) -> Array:
	var rid := {}
	for p: Build.Piece in had:
		if p.data.has("rid"):
			rid[int(p.data.rid)] = Rig.fresh()
	var out := []
	for p: Build.Piece in had:
		var d: Dictionary = p.data.duplicate(true)
		for k: String in ["rid", "keel", "mast", "of"]:
			if d.has(k) and rid.has(int(d[k])):
				d[k] = rid[int(d[k])]
		if p.item == "line":
			for k: String in ["a", "b"]:
				d[k][0] = rid.get(int(d[k][0]), d[k][0])
		out.append(_piece(p.item, p.xf, p.size, d))
	return out


## Готовить большие чертежи загодя, в рабочем потоке.
static func warm() -> void:
	for k: String in ["ketch", "brig", "fluyt", "galleon", "indiaman", "indiaman3", "liner74"]:
		if PLANS.has(k):
			parts(k, 3)


static func _draw(name: String, stage: int) -> Array:
	var c: Dictionary = PLANS[name] if PLANS.has(name) else G.peek(drafts, name)
	var out := []
	var w := Yard.rib_half(c.k)
	var h := tall(c)
	var L := float(c.l)
	var s := Yard.Ship.new()
	s.rid = Rig.fresh()
	s.keel = _piece("keel", Transform3D.IDENTITY, Vector3(L, Shaped.KEEL.x, Shaped.KEEL.y), {"form": "keel", "v": 4, "hull": int(c.get("hull", 0)), "rid": s.rid, "w": w, "h": h, "n": clampi(roundi(Shaped.arc(w, h, Yard.lines(L, w, h, int(c.get("hull", 0))).mid) / Yard.BELT), 3, 400)})
	if c.has("draw"):
		s.keel.data.draw = c.draw
	s.keel.data.rise = snappedf(float(Yard.design(s, L * 0.5, w, h).h), 0.01)
	s.keel.data.prow = snappedf(float(s.keel.data.rise) + (0.35 if c.has("beak") else float(c.bow)), 0.01)
	s.keel.data.bow = int(c.get("round", 0))
	if c.has("tiller"):
		s.keel.data.tiller = c.tiller  # правят румпелем, а не штурвалом
	out.append(s.keel)
	var gap := float(c.get("gap", 1.0 if L < 9.0 else 1.5))
	var a := -L * 0.5 + 0.25
	var b := Yard.nose(s)
	var n := maxi(3, roundi((b - a) / gap))
	for i in n + 1:
		var x := snappedf(lerpf(a, b, float(i) / n), 0.05)
		var d := Yard.design(s, x, w, h)
		var top := float(d.h)
		if c.has("zones"):
			# Борт идёт ровной линией, ют и бак выше на один прямой уступ, на них перила.
			for z: Array in c.zones:
				if x < L * float(z[0]):
					top = float(z[1]) if float(z[1]) > 0.0 else top + (float(c.bow) if c.has("sheer") and x > L * 0.27 else 0.0)
					break
		elif c.has("beak") and x > L * float(c.beak):
			top += 0.1  # перед баком борт низкий: там площадка к бушприту
		elif x > L * (float(c.beak) - 0.19 if c.has("beak") else 0.27):
			top += float(c.bow)
		elif x < -L * 0.24:
			top += float(c.stern) * (0.62 if x > -L * 0.36 and float(c.stern) > 2.0 else 1.0)
		var r := _piece("rib", Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + top * 0.5, 0)), Vector3(Shaped.RIB.x, top, float(d.w) * 2.0), {"form": "rib", "keel": s.rid, "x": x, "w": d.w, "h": d.h, "m": d.m, "top": [top, top], "k": int(c.k)})
		s.ribs.append(r)
		out.append(r)
	Yard._stations(s)
	if stage < 1:
		return out
	# Пушечные люки через пролёт, по обоим бортам друг против друга. Ряд идёт по одному поясу и повторяет изгиб борта.
	var mid := Yard._segment(s, 0.0)
	var belts: Array[int] = []
	for g in maxi(1, int(c.get("guns", 0))):
		var y := float(c.decks[mini(g + (1 if c.has("floor") else 0), (c.decks as Array).size() - 1)]) + Yard.GUN_AXIS
		var best := 1
		for j in s.rows() + 10:
			if absf(Shaped.spot(s.stations[mid], j + 1, s.rows()).y - Shaped.KEEL.x * 0.5 - y) < absf(Shaped.spot(s.stations[mid], best + 1, s.rows()).y - Shaped.KEEL.x * 0.5 - y):
				best = j
		belts.append(best)
	for g in 0 if c.has("tiers") else int(c.get("guns", 0)):
		for i in range(1 + g, s.stations.size() - 3, 2):
			var x := (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5
			var at := Yard._bend(s, i, 0.5, func(st: Dictionary) -> Vector3: return Shaped.spot(st, belts[g] + 1, s.rows()))
			for e: float in [-1.0, 1.0]:
				var q := Yard._plan_port(s, Vector3(x, at.y, 2.0 * e), Vector3(0, 0, e))
				if q.bad == "":
					q.data.merge({"n": 2, "pegs": 2, "open": true}, true)
					var p := _piece("plank", q.xf, q.size, q.data)
					s.skins.append(p)
					out.append(p)
	var house := Draft.upon(s, _order(c))
	var rooms := Draft.rooms(house.o, L, true)
	if c.has("tiers"):
		house._ports()
		_sync(out, {}, s.skins)
		belts.clear()
		for p in s.skins:
			if not belts.has(int(p.data.row)) and absf(p.xf.origin.x) < L * 0.2:
				belts.append(int(p.data.row))
		belts.sort()
	if not rooms.is_empty():
		house._panes()
	# Пояса кладём по пролётам: перебирать все доски судна ради одной слишком долго.
	var all: Array[Build.Piece] = s.skins
	for i in s.stations.size() - 1:
		var xa := float(s.stations[i].x)
		var xb := float(s.stations[i + 1].x)
		for side: float in [-1.0, 1.0]:
			var here: Array[Build.Piece] = []
			for p in all:
				if int(p.data.side) == int(side) and float(p.data.at[0]) < xb and float(p.data.at[1]) > xa and p.data.form == "port":
					here.append(p)
			var guns := here.size()
			s.skins = here
			for j in s.rows() + 60:
				for x: float in [(xa + xb) * 0.5] if guns == 0 else [xa + 0.04, (xa + xb) * 0.5, xb - 0.04]:
					_add(out, s, Yard.skin_at(s, i, side, j, x), here)
			for k in range(guns, here.size()):
				all.append(here[k])
	var back: Array[Build.Piece] = []
	back.append_array(all.filter(func(p: Build.Piece) -> bool: return int(p.data.side) == 0))
	s.skins = back.duplicate()
	if Yard.transom(s):
		house._back_rows()
		for j in 90:
			var q := Yard._plan_transom(s, Vector3(0, j * 0.2, 0))
			if q.bad != "":
				break
			_add(out, s, q, s.skins)
	all.append_array(s.skins.filter(func(p: Build.Piece) -> bool: return not p in back))
	s.skins = all
	_sync(out, {}, s.skins)
	for e: float in [-1.0, 1.0]:
		_fit(out, s, Yard.cap(s, e))
		if L > 16.0:
			for r in belts:
				_fit(out, s, Yard.cap(s, e, r - 1))
				_fit(out, s, Yard.cap(s, e, r + (4 if c.has("tiers") else 3)))
	s.keel.data.belts = belts
	if stage < 2:
		return out
	var m := Yard.strips(s)
	var decks: Array = c.decks
	var shaft := _shaft(s, c)  # грузовой колодец: сквозь все палубы до пола трюма
	var pits := _pits(s, c, rooms, shaft)  # палуба -> её проёмы
	for di in decks.size():
		var y := float(decks[di])
		var floor_: Array[Build.Piece] = s.decks
		var holes: Array = pits.get(di, [])
		for i in s.stations.size() - 1:
			var here: Array[Build.Piece] = []
			s.decks = here
			var x := (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5
			var near := holes.filter(func(q: Dictionary) -> bool: return float(q.x1) > float(s.stations[i].x) and float(q.x0) < float(s.stations[i + 1].x))
			for j in m:
				# В полу трюма только лючок к балласту и воде, под решёткой.
				if di == 0 and c.has("floor") and s.stations[i].has("p") and i == Yard._segment(s, L * SUMP) and j == m / 2:
					continue
				var r := Yard.deck_at(s, i, y, j, m, x)
				if not near.is_empty() and r.has("data") and str(r.get("bad", "")) == "":
					var span: Array = r.data.at
					var left := Hatch.around(near, span[0], span[1], Hatch.edge(s, i, j, m, y))
					if left.size() != 1 or left[0][0] != span[0] or left[0][1] != span[1] or left[0][2] != -INF or left[0][3] != INF:
						for q: Array in left:
							_add(out, s, Hatch.board(s, i, j, m, y, q), here)
						continue
				_add(out, s, r, here)
			floor_.append_array(here)
		s.decks = floor_
	# Вокруг каждого проёма комингс: у людского с крышкой, поручнем и лестницей, на грузовом сверху решётка.
	for di: int in pits:
		var y := float(decks[di])
		for q: Dictionary in pits[di]:
			_fit(out, s, Hatch.coaming(s, q, y))
			if q.crew:
				var l := Hatch.ladder(s, q, y, float(decks[di - 1]) if di > 0 else 0.12)
				out.append(_piece("ladder", l.xf, l.size, l.data))
			elif q.get("lid", di == _main(c, rooms)):
				var net := Hatch.grating(s, q, y)
				out.append(_piece("hatchnet", net.xf, net.size, net.data))
	if c.has("floor"):
		for q: Dictionary in stones(s, float(decks[0])):
			out.append(_piece("stone", q.xf, q.size, q.data))
		var net := sump(s, float(decks[0]))
		if net.has("data"):
			out.append(_piece("hatchnet", net.xf, net.size, net.data))
	for p in s.skins:
		# У каждого открытого люка своя пушка на катках. Где палуба не на той высоте, люк просто закрыт.
		if p.data.form == "port" and not p.data.has("pane"):
			var g := Yard.gun_at(s, p)
			p.data.open = not g.is_empty()
			if not g.is_empty():
				p.data.armed = true
				out.append(_piece("cannon", g.xf, g.size, g.data))
	if Yard.beak(s) >= 0:
		_beak(out, s, c)
	if not rooms.is_empty():
		_house(out, s, c, house, rooms)
	elif c.get("cabin", false):
		_bulkheads(out, s, c)
	for p: Build.Piece in out.duplicate():
		if p.data.get("form", "") == "cap" and p.data.has("row"):
			var cut := house.crop_wale(p)
			if not cut.is_empty():
				out.erase(p)
				s.other.erase(p)
				for q: Build.Piece in cut:
					s.other.append(q)
					out.append(q)
	if stage < 3:
		return out
	var top_deck := func(x: float) -> float:
		var y := 0.0
		for p in s.decks:
			if float(p.data.at[0]) - 0.05 <= x and float(p.data.at[1]) + 0.05 >= x:
				y = maxf(y, float(p.data.y))
		return y + Shaped.KEEL.x * 0.5
	s.xf = Transform3D.IDENTITY
	for i in (c.masts as Array).size():
		var q: Array = c.masts[i]
		_mast(out, s, float(q[0]) * L, float(q[1]), int(q[2]), top_deck, Rigging.kind_of(q, str(c.get("rig", "")), i))
	_booms(out, s, top_deck, s.masts.size() > 1 and L > 12.0)
	var bow: Build.Piece = null
	if c.has("sprit"):
		var sl := float(c.sprit)
		var q := Fittings.plan_sprit(s, Vector3(sl, Yard.mast_thick(sl), Yard.mast_thick(sl)))
		q.data.rid = Rig.fresh()
		sprit_parts(q.data, sl, s.masts)
		bow = _piece("mast", q.xf, q.size, q.data)
		out.append(bow)
	_stays(out, s.masts, bow, top_deck, true)
	if c.has("figure"):
		var q := Fittings.plan_figure(s, c.figure)
		out.append(_piece(c.figure, q.xf, q.size, q.data))
	if c.has("rows") or Yard.boat(s.keel.data, L) and c.has("oars"):
		_oared(out, s, c)
		_small(out, s)
		return out
	if c.has("oars"):
		out.append_array(Wherry.oars(s, c.oars, c.get("bench", [])))
	if L > 8.0:
		for side: float in [1.0, -1.0] if L > 13.0 else [1.0]:
			var at := Machine.edge(out, s, L * 0.30, side)
			if at.y > -INF:
				var kind := "anchor" if L > 13.0 else "anchor_wood"
				out.append(_piece(kind, Transform3D(Basis(Vector3(side, 0, 0), Vector3.UP, Vector3(0, 0, side)), Vector3(L * 0.30, at.y + 0.02, at.z)), Machine.KINDS[kind].size, {"form": "mech", "keel": s.rid, "kind": kind, "h": 1.0, "k": 0.0, "big": snappedf(clampf(L / 15.0, 0.7, 1.9), 0.05)}))
	var helm: Build.Piece = null
	if not c.has("tiller"):
		var hx := -L * 0.5 + (1.4 if L > 9.0 else 1.7)
		helm = _piece("helm", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(hx, (top_deck.call(hx) as float) + 0.7, 0)), Vector3(0.5, 1.4, 0.3), {"rid": Rig.fresh()})
		out.append(helm)
	if c.get("kit", false):
		_fit(out, s, Wherry.kit(s))
	var r := Yard._plan_rudder(s, Vector3.ZERO)
	s.keel.data.post = snappedf(maxf(Yard._brim(s, 0, 0, 0.0), Yard._brim(s, 0, 1, 0.0)), 0.01)  # докуда стоит старнпост
	if r.has("data"):
		r.data.rid = Rig.fresh()
		var fin := _piece("rudder", r.xf, r.size, r.data)
		out.append(fin)
		if helm:
			var pa := helm.xf * Vector3(0, -0.42, 0)
			var pb := fin.xf * Vector3(-0.05, fin.size.y * 0.55, 0)
			out.append(_piece("line", Transform3D(Basis.IDENTITY, (pa + pb) * 0.5), Vector3(pa.distance_to(pb), 0.04, 0.04), {"a": [helm.data.rid, 0, -0.42, 0], "b": [fin.data.rid, -0.05, fin.size.y * 0.55, 0], "ropes": 4}))
	for p in s.masts:
		_nets(out, s, p)
	if c.has("zones"):
		var was := out.size()
		_rails(out, s, c)
		for p: Build.Piece in out.slice(was):
			house._gate(p)
	if L > 16.0:
		for p in s.masts:
			var dk: float = top_deck.call(float(p.data.x))
			if Spars.nest(p):
				out.append(_piece("nest", Transform3D(Basis.IDENTITY, Vector3(p.xf.origin.x, dk + Rigging.nest_at(p, str(p.data.get("rig", "")), p.xf.origin.y + p.size.x * 0.5 - dk), 0)), Vector3(2.1, 1.0, 2.1), {"form": "nest", "keel": s.rid, "r": p.size.y * 0.5}))
			out.append(_piece("plank", Transform3D(Basis.IDENTITY, Vector3(p.xf.origin.x + Spars.truck(p), p.xf.origin.y + p.size.x * 0.5 + 0.55, 0)), Vector3(2.5, 0.95, 0.05), {"form": "flag", "keel": s.rid, "long": true, "n": 1, "paint": str(c.get("flag", "4f8f8a")) if p == s.masts[mini(1, s.masts.size() - 1)] else "c94f3a"}))
	if L > 12.0:
		var st := s.stations[0]
		var y := minf(float(st.top[0]), float(st.top[1])) + Shaped.KEEL.x * 0.5
		out.append(_piece("plank", Transform3D(Basis.IDENTITY, Vector3(float(st.x) + Shaped.fore(st, y) - 0.05, y + 1.2, 0)), Vector3(2.2, 2.4, 0.05), {"form": "flag", "keel": s.rid, "n": 1, "paint": str(c.get("flag", "4f8f8a"))}))
	if L > 16.0:
		_crest(out, s, c)
		_colors(out, s, c)
	else:
		_small(out, s)
	Boats.fit(out, s, c)
	Lamps.fit_out(out, s, c, top_deck)
	Abode.furnish(out, s, c, name)
	return out


const SUMP := -0.04  # где вдоль киля лючок в полу трюма: у грот-мачты, рядом с помпой


## Балласт под полом трюма: груды камней вдоль киля, а где днище широкое - ещё и по сторонам. Место до досок остаётся воде.
static func stones(s: Yard.Ship, floor_: float) -> Array:
	var out := []
	var x := -s.len() * 0.38
	while x < s.len() * 0.36:
		for z: float in [0.0, 0.75, -0.75, 1.5, -1.5]:
			var st := s.stations[Yard._segment(s, x)]
			if absf(z) > 0.1 and (Shaped.breadth(st, floor_ - 0.05) < absf(z) + 0.35 or floor_ - Shaped.rise_at(st, z) < 0.34):
				continue
			var q := Yard._plan_ballast(s, Vector3(x, Shaped.KEEL.x * 0.5, z), floor_)
			if q.get("bad", "") == "" and q.has("data") and int(q.data.k) > 0:  # у оконечностей днище поднимается к самому полу: камням там не место
				out.append(q)
		x += 1.4
	return out


## Решётка на лючок в полу трюма. Пусто - проёма там нет.
static func sump(s: Yard.Ship, floor_: float) -> Dictionary:
	var i := Yard._segment(s, s.len() * SUMP)
	var m := Yard.strips(s)
	var r := Yard.deck_at(s, i, floor_, m / 2, m, (float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5)
	if r.is_empty():
		return {}
	var t := s.xf.affine_inverse() * (r.xf as Transform3D)
	var wide: float = r.size.x
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(t.origin.x, Shaped.KEEL.x * 0.5 + floor_ + 0.03, t.origin.z)), "size": Vector3(wide + 0.08, 0.08, float(r.size.z) + 0.08), "data": {"form": "grate", "keel": s.rid, "x": snappedf(t.origin.x, 0.01), "y": floor_, "sump": true}, "cost": 1, "bad": ""}


## Лодки и малые суда: борт из тёплого дерева, под планширем цветной пояс и светлая кромка.
static func _small(out: Array, s: Yard.Ship) -> void:
	# Пояс идёт по одним и тем же рядам от кормы до носа: считаем от самого низкого места борта, всё выше него - в цвет пояса.
	var crown := {}
	var stern := 0
	for p: Build.Piece in out:
		if p.data.get("form", "") == "skin" and int(p.data.row) < 1000:
			if int(p.data.side) == 0:
				stern = maxi(stern, int(p.data.row))
			elif absf(p.xf.origin.x) < s.len() * 0.34:
				var key := roundi((float(p.data.at[0]) + float(p.data.at[1])) * 5.0) * int(p.data.side)
				crown[key] = maxi(int(crown.get(key, 0)), int(p.data.row))
	var low: int = crown.values().min() if not crown.is_empty() else 0
	var big := s.len() > 9.0
	for p: Build.Piece in out:
		match str(p.data.get("form", "")):
			"skin":
				var row := int(p.data.row)
				var top := low if int(p.data.side) != 0 else maxi(low, stern - 1)
				p.data.paint = "f1e3c6" if row == top and big else "4f8f8a" if row >= top - (2 if big else 0) else "a9693a"
			"cap", "keel", "rudder":
				p.data.paint = "8a5636"
			"balcony":
				p.data.paints = {"leg": "f1e3c6", "arch": "f1e3c6", "rim": "d99a35", "knee": "d99a35"}


## Венец с солнцем и фонарями над кормой.
static func _crest(out: Array, s: Yard.Ship, c: Dictionary) -> void:
	var st := s.stations[0]
	var y := float(c.zones[0][1]) if c.has("zones") else minf(float(st.top[0]), float(st.top[1]))
	var w := Shaped.breadth(st, y) * 0.96
	var e := []
	var tall := 0.30 + w * 0.26
	for i in 15:
		var q := lerpf(-1.0, 1.0, i / 14.0)
		var h := tall * (1.0 - q * q)
		e.append_array([snappedf(-0.2 * h, 0.001), snappedf(h, 0.001), snappedf(q * w, 0.001)])
	var at := Vector3(float(st.x) + Shaped.fore(st, y) - 0.22, y + Shaped.KEEL.x * 0.5 + 0.12, 0)
	out.append(_piece("plank", Transform3D(Basis.IDENTITY, at), Vector3(0.3, tall + 0.4, w * 2.0), {"form": "cap", "keel": s.rid, "side": 0, "row": -1, "crest": true, "e": e, "n": 2, "paint": str((DRESS.get(c.get("name", ""), DRESS[""]) as Dictionary).poop)}))


## Рыбина: лёгкая решётка на слани в носу лодки. Ширина - по обводу на своей высоте.
static func duckboard(s: Yard.Ship, x: float, floor_: float) -> Dictionary:
	var i := Yard._segment(s, x)
	var y := floor_ + Shaped.THICK * 0.5
	var wide := INF
	for e: float in [-0.31, 0.31]:
		wide = minf(wide, Rowing.reach(s, x + e, y - 0.02))  # узкое место - нижняя кромка носового угла
	if wide < 0.22:
		return {}
	return {"xf": s.xf * Transform3D(Basis.IDENTITY, Vector3(x, Shaped.KEEL.x * 0.5 + y + 0.022, 0)), "size": Vector3(0.62, 0.05, snappedf(minf(wide * 2.0 - 0.12, 1.3), 0.01)), "data": {"form": "grate", "keel": s.rid, "x": x, "y": floor_, "light": true}}


## Гребная шлюпка: банки, уключины, вёсла, решётка в носу и руль с румпелем. Штурвала нет.
static func _oared(out: Array, s: Yard.Ship, c: Dictionary) -> void:
	var L := s.len()
	if c.has("oars"):
		# Мачту баркаса держит банка сразу за ней: вынул из гнезда - и гребная лодка.
		var bare: Array = c.get("bench", [])
		out.append_array(Wherry.oars(s, c.oars, bare + s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast").map(func(p: Build.Piece) -> float: return snappedf(float(p.data.x) - 0.24, 0.05))))
	else:
		var x0 := minf(0.95, L * 0.17)
		var xs := range(int(c.get("bench", int(c.rows) + 1))).map(func(i: int) -> float: return x0 - i * 0.95)
		out.append_array(Wherry.oars(s, xs.slice(0, int(c.rows)), xs.slice(int(c.rows))))
	# Рыбина в носу: лёгкая решётка лежит на слани, ниже банок и вёсел.
	var net := duckboard(s, L * 0.5 - 0.98, float(c.decks[0]))
	if net.has("data"):
		out.append(_piece("hatchnet", net.xf, net.size, net.data))
	var q := Yard._plan_rudder(s, Vector3.ZERO)
	s.keel.data.post = snappedf(maxf(Yard._brim(s, 0, 0, 0.0), Yard._brim(s, 0, 1, 0.0)), 0.01)  # докуда стоит старнпост
	if q.has("data"):
		q.data.rid = Rig.fresh()
		out.append(_piece("rudder", q.xf, q.size, q.data))
	if c.get("kit", false):
		_fit(out, s, Wherry.kit(s))


static func _piece(item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> Build.Piece:
	var p := Build.Piece.new()
	p.item = item
	p.xf = xf
	p.size = size
	p.data = data
	return p


static func _add(out: Array, _s: Yard.Ship, r: Dictionary, list: Array[Build.Piece]) -> void:
	if r.is_empty() or r.get("bad", "") != "":
		return
	var c := maxi(1, roundi(float(r.len) * float(r.wide) / 0.5 + 0.2))
	r.data.n = c
	r.data.pegs = c
	var p := _piece("plank", r.xf, r.size, r.data)
	list.append(p)
	out.append(p)


## Скруглённая передняя стена бака с дверью, край палубы над ней и низкие перила вокруг площадки.
static func _beak(out: Array, s: Yard.Ship, c: Dictionary) -> void:
	var i := Yard.beak(s)
	var low := Yard.beak_low(s, i)
	for k in 80:
		var q := Yard._plan_beak(s, i, Vector3(0, low + 0.2, 1.0 if k % 2 else -1.0), true, true)
		if q.get("bad", "") != "":
			break
		_add(out, s, q, s.skins)
	for n in 2:
		var d := Yard._beak_leaf(s, i)
		if d.is_empty():
			break
		var p := _piece("plank", d.xf, d.size, d.data)
		s.other.append(p)
		out.append(p)
	for y: float in c.decks:
		if y > float(s.stations[i].top[0]) + 0.12:
			continue
		var r := Yard._beak_deck(s, i, y)
		if not r.is_empty():
			_add(out, s, r, s.decks)


## Заказ на надстройки готового судна: те же, что строит верфь игрока, размеры - по чертежу.
static func _order(c: Dictionary) -> Dictionary:
	var h := tall(c)
	var L := float(c.l)
	var o := {"v": 1, "model": "", "l": L, "w": Yard.rib_half(c.k), "h": h, "hull": int(c.get("hull", 0)), "gap": 1, "skin": 0, "rail": 0, "hatch": "stairs", "hatches": {}, "aft": [], "fore": [], "gal": {}, "towers": [], "none": [], "ports": [], "off": {}, "on": {"aft": true, "fore": true, "gallery": true}, "clad": {"low": "plank", "side": "plank", "fore": "plank", "aft": "plank", "inner": "plank", "deck": "plank"}, "poop": {"helm": "top", "rail": true, "lamps": 3, "stairs": 2}, "nose": float(c.get("beak", 0.335)), "hall": L >= 20.0, "floor": float(c.decks[0]) if c.has("floor") else 0.0, "masts": c.masts}
	o.decks = (c.decks as Array).slice(1 if c.has("floor") else 0).filter(func(y: float) -> bool: return y < h)
	var was := -0.5
	for z: Array in c.get("zones", []):
		var st := "aft" if float(z[0]) < 0.0 else "fore"
		if z[2]:
			var q := {"up": float(z[1]) - h, "len": float(z[0]) + 0.5 if st == "aft" else float(o.nose) - was, "beak": c.has("beak")}
			q.merge(Draft.room_of(st))
			if st == "aft":
				q.merge({"side": 3 if L < 20.0 else 4, "doors": 4}, true)
				if z.size() > 3:
					q.merge({"lip": z[3], "ports": int(c.qg)}, true)
				(o.aft as Array).push_front(q)
			else:
				(o.fore as Array).append(q)
		was = float(z[0])
	if c.has("tiers"):
		o.on.ports = true
		o.draw = c.draw
		o.ports = (o.decks as Array).map(func(_y: float) -> int: return 0).slice((c.tiers as Array).size()) + (c.tiers as Array)
		if not (o.fore as Array).is_empty():
			o.fore[0].ports = int(c.fc)
	for st: String in ["aft", "fore"]:
		if (o[st] as Array).is_empty() or (o.decks as Array).is_empty():
			(o.on as Dictionary).erase(st)
	if c.has("gallery") and (o.on as Dictionary).has("aft"):
		# Открытый балкон у верхней каюты, под ним застеклённые галереи.
		var fs := Draft.stern_floors(o, L, true).slice(-int(c.gallery[0]))
		for i in fs.size():
			o.gal[fs[i][0]] = Draft.gallery("open" if i == fs.size() - 1 else "shut", int(c.gallery[1]) if i == fs.size() - 1 else 1)
	return o


## Главная палуба - та, что под открытым небом: номер в чертеже.
static func _main(c: Dictionary, _rooms: Array) -> int:
	var h := tall(c)
	var at := 0
	for i in (c.decks as Array).size():
		if float(c.decks[i]) < h:
			at = i
	return at


## Проёмы палуб: грузовой колодец и по людскому трапу на каждой, мимо мачт, стен надстроек с их дверьми и лестницами и друг друга.
static func _pits(s: Yard.Ship, c: Dictionary, rooms: Array, shaft: Dictionary) -> Dictionary:
	var L := float(c.l)
	var out := {}
	if L < 8.5 or c.has("rows") or c.has("open"):
		return out
	var main := _main(c, rooms)
	var first := 1 if c.has("floor") or main > 0 and float(c.decks[0]) < 0.95 else 0  # низкий настил у киля - тот же пол трюма
	var masts: Array = (c.masts as Array).map(func(q: Array) -> float: return mast_at(s, float(q[0]) * L))
	var want := _well_xs(s, c, shaft)
	for di in range(first, main + 1):
		var y := float(c.decks[di])
		var low := float(c.decks[di - 1]) if di > 0 else 0.12
		var a := -L * 0.5 + (2.6 if di == main else 1.2)
		var b := Yard.nose(s) - 1.0
		if di == main:
			for q: Dictionary in rooms:
				if int(q.k) == 0 and q.st == "aft":
					a = maxf(a, float(q.b) + 1.45)
				elif int(q.k) == 0:
					b = minf(b, float(q.a) - 1.25)
		var list: Array = [] if shaft.is_empty() else [shaft]
		if c.has("tiers") and di < main:
			# Фор-люк и ахтер-люк: с батарейных палуб вниз, под решётками.
			for at: float in [0.215, -0.15]:
				var h := {"x0": L * at - 1.0, "x1": L * at + 1.0, "z0": -0.8, "z1": 0.8, "crew": false, "lid": di == main - 1}
				if not masts.any(func(m: float) -> bool: return m > float(h.x0) - 0.6 and m < float(h.x1) + 0.6) and not list.any(func(k: Dictionary) -> bool: return Hatch.meets(h, k, 0.6)):
					list.append(h)
		var wide := minf(Shaped.breadth(s.stations[Yard._segment(s, a)], y), Shaped.breadth(s.stations[Yard._segment(s, b)], y))
		# На большом судне у грузового люка по трапу и к носу, и к корме.
		var goals := [float(want[di])]
		if L >= 20.0 and not shaft.is_empty():
			# Ниже трапы разнесены по концам палубы: до гамака и до трюма недалеко откуда угодно.
			goals = [float(shaft.x1) + 1.0, float(shaft.x0) - 1.0] if di == main else [L * 0.22, -L * 0.24]
		for goal: float in goals:
			var spots := []
			var x := a
			while x < b:
				spots.append(x)
				x += 0.1
			spots.sort_custom(func(p: float, q: float) -> bool: return absf(p - goal) < absf(q - goal))
			var got := {}
			for long: float in [Hatch.STAIRS, Hatch.CREW] if y - low > 1.5 else [Hatch.CREW]:
				for w: Array in [[0.0, 1.0], [0.0, -1.0], [1.45, 1.0], [-1.45, 1.0], [1.45, -1.0], [-1.45, -1.0]] if wide > 3.4 else [[0.0, 1.0], [0.0, -1.0]]:
					var z := float(w[0])
					var e := float(w[1])
					for u: float in spots:
						var half := long * 0.5
						# К верху лестницы и от её низа проходит человек: мачта не ближе.
						if not got.is_empty() or u - half < a or u + half > b or absf(u - goal) > L * 0.3 or absf(z) < 0.9 and masts.any(func(m: float) -> bool: return (m - u) * e > -half - 0.70 and (m - u) * e < half + 1.0):
							continue
						var q := {"x0": u - half, "x1": u + half, "z0": z - Hatch.CREW * 0.5, "z1": z + Hatch.CREW * 0.5, "crew": true, "way": "stairs" if long > 1.0 else "ladder", "e": e}
						if Shaped.breadth(s.stations[Yard._segment(s, u)], y) < Hatch.CREW * 0.5 + 0.35 or list.any(func(k: Dictionary) -> bool: return Hatch.meets(q, k, 0.18)) or (out.get(di - 1, []) as Array).any(func(k: Dictionary) -> bool: return Hatch.meets(q, k, 0.18)):
							continue
						got = q
			if not got.is_empty():
				list.append(got)
		out[di] = list
	if c.has("tiers"):
		# На шканцах между мачтами световой люк с решёткой и сходной с трапом вниз.
		for q: Dictionary in rooms:
			if q.st == "aft" and int(q.k) == 0:
				# Крыша кормовой каюты, она же шканцы: от её переднего края до стены юта. Дальше к носу под люком пустота над шкафутом. Края
				# встают по шпангоутам, поэтому от длины судна их не отсчитать: у частых шпангоутов сходной оказывался перед самыми перилами.
				var front := -INF
				var back := float(q.a)
				for st: Dictionary in s.stations:
					if float(st.x) <= float(q.b) + 0.05:
						front = maxf(front, float(st.x))
				for r: Dictionary in rooms:
					if r.st == "aft" and int(r.k) == 1:
						# Перед стеной юта поперёк палубы стоят перила, на следующем шпангоуте.
						var next := INF
						for st: Dictionary in s.stations:
							if float(st.x) > float(r.b) + 0.05:
								next = minf(next, float(st.x))
						back = maxf(back, next + 0.2)
				var under: Array = out.get(main, [])
				var deck := []
				var at := minf(L * -0.115, front - 1.3)
				while deck.is_empty() and at > back + 1.0:
					var light := {"x0": at - 0.9, "x1": at + 0.9, "z0": -0.65, "z1": 0.65, "crew": false, "lid": true}
					if not masts.any(func(m: float) -> bool: return absf(m - at) < 1.3):
						var way := _way(s, float(c.decks[main + 1]), [back, front], masts, under + [light], at)
						if not way.is_empty():
							deck = [light, way]
					at -= 0.2
				if deck.is_empty():
					var way := _way(s, float(c.decks[main + 1]), [back, front], masts, under, minf(L * -0.115, front - 1.3))
					deck = [] if way.is_empty() else [way]
				out[main + 1] = deck
	return out


## Сходной с трапом на палубе высоты y между краями span, поближе к at: сверху и снизу есть куда ступить, мачта и чужие люки не мешают.
static func _way(s: Yard.Ship, y: float, span: Array, masts: Array, busy: Array, at: float) -> Dictionary:
	var best := {}
	var near := INF
	for z: float in [0.0, 1.75, -1.75]:
		for e: float in [1.0, -1.0]:
			var x := float(span[0]) + (1.0 if e > 0.0 else 1.2)
			while x + Hatch.STAIRS + (1.2 if e > 0.0 else 1.0) <= float(span[1]):
				var q := {"x0": x, "x1": x + Hatch.STAIRS, "z0": z - Hatch.CREW * 0.5, "z1": z + Hatch.CREW * 0.5, "crew": true, "way": "stairs", "e": e}
				var far := absf(x + Hatch.STAIRS * 0.5 - at) + absf(z) * 1.6
				x += 0.1
				if far >= near or busy.any(func(k: Dictionary) -> bool: return Hatch.meets(q, k, 0.3)) or Shaped.breadth(s.stations[Yard._segment(s, float(q.x0))], y) < absf(z) + 0.9:
					continue
				if absf(z) < 0.9 and masts.any(func(m: float) -> bool: return m > float(q.x0) - (0.7 if e > 0.0 else 1.0) and m < float(q.x1) + (1.0 if e > 0.0 else 0.7)):
					continue
				near = far
				best = q
	return best


## Список деталей чертежа вслед за расчётом: чего в списках судна больше нет, убрать, что появилось - добавить.
static func _sync(out: Array, had: Dictionary, now: Array) -> void:
	var here := {}
	for p: Build.Piece in now:
		here[p] = true
	for i in range(out.size() - 1, -1, -1):
		if had.has(out[i]) and not here.has(out[i]):
			out.remove_at(i)
	var known := {}
	for p: Build.Piece in out:
		known[p] = true
	for p: Build.Piece in now:
		if not known.has(p):
			out.append(p)


## Надстройки: передние стены с дверьми, лестницы на крыши, балконы с дверью из каюты и обстановка. Считает Draft, как и для заказа.
static func _house(out: Array, s: Yard.Ship, c: Dictionary, d: Draft, rooms: Array) -> void:
	var all := func() -> Array: return s.skins + s.decks + s.bulks + s.other
	var had := {}
	for p: Build.Piece in all.call():
		had[p] = true
	# Мачты поставят позже, а двери и мебель их уже обходят.
	var masts := s.masts
	var soon: Array[Build.Piece] = []
	for q: Array in c.masts:
		soon.append(_piece("mast", Transform3D(Basis.IDENTITY, Vector3(mast_at(s, float(q[0]) * s.len()), 0, 0)), Vector3(1, 0.4, 0.4), {}))
	s.masts = soon
	var guns := out.filter(func(p: Build.Piece) -> bool: return p.item == "cannon")
	d.more.append_array(guns)
	for q: Dictionary in rooms:
		d._face(q)
	d._galleries()
	d.cut_doors()
	var dress := Stern.plan(d)
	if not dress.is_empty():
		_fit(out, s, dress)
	var first := true
	for q: Dictionary in rooms:
		if q.st != "aft":
			continue
		var hall := d.hall_x(q) if first else INF
		if hall != INF:
			d._bulk("cabin", hall, float(q.low), true, 0, d.hall_door(hall))
		var goods := d.furnish(q, hall if hall != INF else d._edge(q), first)
		var charted := false
		for e: Array in goods:
			var fit_: Dictionary = e[3] if e.size() > 3 else {"cabin": true}
			out.append(_piece(e[0], e[1], e[2], fit_))
			if e.size() > 3:
				s.other.append(out[-1])
			if e[0] == "table" and first:
				# Под столом капитана ковёр.
				if not charted:
					var rug: Vector3 = Items.get_def("rug").part.size
					var o_: Vector3 = (e[1] as Transform3D).origin
					out.append(_piece("rug", Transform3D((e[1] as Transform3D).basis, Vector3(o_.x, Shaped.KEEL.x * 0.5 + float(q.low) + rug.y * 0.5 + 0.004, o_.z)), rug, {"cabin": true}))
				var lit := Lamps.seat("lamp_cabin", "hang", Vector3((e[1] as Transform3D).origin.x, Shaped.KEEL.x * 0.5 + float(q.roof) - 0.10, (e[1] as Transform3D).origin.z), Vector3.LEFT, 0.12)
				(lit[3] as Dictionary).merge({"on": false, "watch": true, "firm": true, "inner": true})
				out.append(_piece(lit[0], lit[1], lit[2], lit[3]))
			if first and e[0] == "table" and not charted:
				charted = true
				# На столе карта и свеча.
				var t: Transform3D = e[1]
				var up := Vector3(0, float((e[2] as Vector3).y) * 0.5, 0)
				var candle: Vector3 = Items.get_def("candlestick").part.size
				out.append(_piece("plank", t * Transform3D(Basis.IDENTITY, up), Vector3(1.0, 0.3, 0.6), {"form": "chart", "keel": s.rid}))
				out.append(_piece("candlestick", t * Transform3D(Basis.IDENTITY, up + Vector3(float((e[2] as Vector3).x) * 0.38, candle.y * 0.5, 0)), candle, {"cabin": true}))
		first = false
	s.masts = masts
	out.append_array(d.more.filter(func(p: Build.Piece) -> bool: return p.item != "cannon"))
	d.more.clear()
	d.more.append_array(guns)  # по ним же расступятся перила у лестниц
	_sync(out, had, all.call())


## Проём за застеклённой галереей: транец прорублен во всю середину, по краям косяки, снизу порог.
static func _cabin(out: Array, s: Yard.Ship, y: float, tall: float) -> void:
	var st := s.stations[0]
	var o := Shaped.KEEL.x * 0.5 + y
	var w := minf(Shaped.breadth(st, y + tall * 0.5) - 0.7, 1.75)
	if w < 0.8 or tall < 1.7:
		return
	for p: Build.Piece in s.skins.duplicate():
		if int(p.data.side) != 0 or p.data.form != "skin" or int(p.data.row) >= 1000 or p.xf.origin.y < o + 0.04 or p.xf.origin.y > o + tall - 0.24:
			continue
		var e: Array = p.data.e
		var n := e.size() / 6
		for g: int in [0, n - 1]:
			var ends := []
			for k: int in [0, 3]:
				var mid := p.xf * Vector3(e[n / 2 * 6 + k], e[n / 2 * 6 + k + 1], e[n / 2 * 6 + k + 2])
				var tip := p.xf * Vector3(e[g * 6 + k], e[g * 6 + k + 1], e[g * 6 + k + 2])
				var l := PackedVector3Array()
				for c in 5:
					l.append(mid.lerp(tip, lerpf(w / maxf(absf(tip.z), w + 0.05), 1.0, c / 4.0)))
				ends.append(l)
			var q := Yard._ribbon(s, ends[0], ends[1], Vector3(-1, 0, 0))
			q.data.merge({"form": "skin", "at": [-1e5, 1e5], "side": 0, "row": int(p.data.row)})
			_add(out, s, q, s.skins)
		s.skins.erase(p)
		out.erase(p)
	# Косяки и притолока.
	var back := func(h: float) -> float: return float(st.x) + Shaped.fore(st, y + h) - Shaped.RIB.x * 0.5
	var up := Vector3((back.call(tall) as float) - (back.call(0.0) as float), tall, 0)
	for e: float in [-1.0, 1.0]:
		var x := up.normalized()
		out.append(_piece("plank", Transform3D(Basis(x, x.cross(Vector3.BACK).normalized() * -1.0, Vector3.FORWARD), Vector3((back.call(tall * 0.5) as float) + 0.02, o + tall * 0.5 - 0.02, w * e)), Vector3(tall - 0.10, 0.17, 0.15), {"nail": true, "paint": "f1e3c6"}))
	out.append(_piece("plank", Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3((back.call(tall - 0.22) as float) + 0.02, o + tall - 0.24, 0)), Vector3(w * 2.0 + 0.32, 0.16, 0.18), {"nail": true, "paint": "d99a35"}))
	# Порог закрывает щель между палубой и полом галереи.
	out.append(_piece("plank", Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3((back.call(0.0) as float) + 0.06, o - 0.025, 0)), Vector3(w * 2.0 + 0.10, 0.06, 0.52), {"nail": true, "paint": "c98a4b"}))

## Перила по верху юта и бака: с бортов, поперёк уступа и по дуге передней стены.
static func _rails(out: Array, s: Yard.Ship, c: Dictionary) -> void:
	var was := -s.len()
	for z: Array in c.zones:
		var to := s.len() * float(z[0])
		var here := s.stations.filter(func(st: Dictionary) -> bool: return st.has("p") and float(st.x) >= was and float(st.x) < to)
		var from := was
		was = to
		var net := c.has("tiers")  # у больших кораблей по бортам коечные сетки, и вдоль шкафута тоже
		if not z[2] and (not net or float(z[0]) > 0.3) or here.size() < 2:
			continue
		var y := float(z[1])
		var foot := y - float(z[3]) + Draft.LIP if z.size() > 3 else y  # перила поперёк стоят на палубе, а не на высоте борта
		var x0 := float(here[0].x)
		var x1 := float(here[-1].x)
		var p := Balcony.path(s, y)
		for e: float in [1.0, -1.0]:
			var m: Array[float] = []
			for u: float in p.marks:
				var q := Balcony.at(p, u)
				var fit := Yard._segment(s, q.x + 0.05)
				if signf(q.z) == e and q.x > x0 + Shaped.fore(here[0], y) - 0.05 and q.x < x1 + 0.12 and fit >= 0:
					m.append(u)
			if m.size() > 1:
				_fit(out, s, Balcony.build(s, p, {"y": y, "a": m.min(), "b": m.max(), "dep": 0.1, "shape": 0, "style": 6 if net else 0, "only": true, "h": 0.42 if y > foot + 0.1 or not z[2] else 0.86}))
		if not z[2]:
			continue
		# По самой корме: под резным венцом борт и так выше пояса, а без венца там была пустота - шагнул назад и за борт.
		if from < -s.len() * 0.5 and Yard.transom(s) and not c.get("crest", s.len() > 16.0):
			var back := float(here[0].x) + Shaped.fore(here[0], y) - Shaped.RIB.x * 0.5
			var m: Array[float] = []
			for u: float in p.marks:
				if Balcony.at(p, u).x < back:
					m.append(u)
			if m.size() > 1:
				_fit(out, s, Balcony.build(s, p, {"y": y, "a": m.min(), "b": m.max(), "dep": 0.1, "shape": 0, "style": 6 if net else 0, "only": true, "h": 0.42 if y > foot + 0.1 else 0.86}))
		# Поперёк: там, где палуба обрывается уступом вниз.
		if from > -s.len() * 0.5:
			var q := Balcony.cross(s, x0, foot - 0.15, 9.0)
			if q.has("data"):
				q.data.gap = 0
				q.data.style = 6 if net else int(q.data.style)
				_fit(out, s, q)
		var bk := Yard.beak(s)
		if bk >= 0 and absf(float(s.stations[bk].x) - x1) < 0.1:
			var r := Yard.beak_out(s, bk, true)
			var arc := {"p": PackedVector3Array(), "u": PackedFloat32Array(), "marks": PackedFloat32Array()}
			for i in 25:
				var v := Yard.beak_at(s, bk, sin((1.0 - i / 12.0) * PI * 0.5) * 0.985, y, r)
				arc.p.append(Vector3(v.x - 0.05, 0, v.z))
				arc.u.append(0.0 if i == 0 else arc.u[-1] + arc.p[i].distance_to(arc.p[i - 1]))
				if i % 4 == 0:
					arc.marks.append(arc.u[-1])
			_fit(out, s, Balcony.build(s, arc, {"y": y, "a": 0.0, "b": arc.u[-1], "dep": 0.1, "shape": 0, "style": 0, "only": true, "h": 0.86}))
		elif float(z[0]) < 0.0:
			var q := Balcony.cross(s, x1, foot - 0.15, 9.0)
			if q.has("data"):
				q.data.gap = 0
				q.data.style = 6 if net else int(q.data.style)
				_fit(out, s, q)


## Где мачта встанет на самом деле: _mast сдвигает её мимо шпангоута.
static func mast_at(s: Yard.Ship, x: float) -> float:
	var off := 0.34
	if s.ribs.size() > 1:
		off = minf(off, absf(float(s.ribs[1].data.x) - float(s.ribs[0].data.x)) * 0.48)
	for p in s.ribs:
		if absf(float(p.data.x) - x) < off:
			x = float(p.data.x) + off
	return x


## Верхняя палуба у этого места: номер в чертеже.
static func _top_deck(s: Yard.Ship, c: Dictionary, x: float) -> int:
	var i := Yard._segment(s, x)
	var top := 0
	for di in (c.decks as Array).size():
		if range(2).all(func(k: int) -> bool: return float(c.decks[di]) <= minf(float(s.stations[i + k].top[0]), float(s.stations[i + k].top[1])) + 0.12):
			top = di
	return top


const SHAFT := Vector2(2.30, 1.50)  # грузовой проём готового судна: пушка с запасом проходит лёжа

## Грузовой люк судна с трюмом: под открытым небом, в стороне от мачт, ближе к мачте, чья рея опускает груз. Пусто - места нет.
static func _shaft(s: Yard.Ship, c: Dictionary) -> Dictionary:
	var L := float(c.l)
	if not c.has("floor") or L < 16.0 or (c.decks as Array).size() < 2:
		return {}
	var masts: Array = (c.masts as Array).map(func(q: Array) -> float: return mast_at(s, float(q[0]) * L))
	var size := Vector2(3.2, 2.4) if c.has("tiers") else SHAFT
	var low := 99
	for k in 31:
		low = mini(low, _top_deck(s, c, L * (k / 30.0 - 0.5) * 0.5))
	var best := {}
	var bs := 1e9
	for k in 61:
		var x := L * (k / 60.0 - 0.5) * 0.6
		var a := x - size.x * 0.5
		var b := x + size.x * 0.5
		if low < 1 or masts.any(func(m: float) -> bool: return m > a - 0.45 and m < b + 0.45) or range(9).any(func(n: int) -> bool: return _top_deck(s, c, lerpf(a - 0.2, b + 0.2, n / 8.0)) != low):
			continue
		var cost := 99.0
		for m: float in masts:
			cost = minf(cost, absf(m - x))
		if masts.size() > 1 and (x < float(masts.min()) or x > float(masts.max())):
			cost += 2.5  # между мачтами: у кормы штурвал и каюта
		for di in range(1, low + 1):
			cost += 3.0 if _bay(s, L * (0.12 - 0.22 * (di % 2)), a - 0.15, b + 0.15) else 0.0
		if cost < bs:
			bs = cost
			best = {"x0": a, "x1": b, "z0": -size.y * 0.5, "z1": size.y * 0.5, "crew": false}
	return best


## Заходит ли на отрезок a..b пролёт палубы, где прорезают люк с серединой x.
static func _bay(s: Yard.Ship, x: float, a: float, b: float) -> bool:
	for i in s.stations.size() - 1:
		var u := float(s.stations[i].x)
		var w := float(s.stations[i + 1].x)
		if absf((u + w) * 0.5 - x) < 0.8 and u < b and w > a:
			return true
	return false


## Где на каждой палубе проём с лестницей. Обычно через один, а где занял место грузовой - в стороне от него, от мачт и друг от друга.
static func _well_xs(s: Yard.Ship, c: Dictionary, shaft: Dictionary) -> Array:
	var L := float(c.l)
	var out: Array = range((c.decks as Array).size()).map(func(di: int) -> float: return L * (0.12 - 0.22 * (di % 2)))
	if shaft.is_empty():
		return out
	for di in range(1, _top_deck(s, c, (float(shaft.x0) + float(shaft.x1)) * 0.5) + 1):
		if not _bay(s, out[di], float(shaft.x0) - 0.15, float(shaft.x1) + 0.15):
			continue
		for k: float in [0.18, -0.22, 0.06, -0.06, 0.28, -0.36]:
			var x := L * k
			var here := []
			for i in s.stations.size() - 1:
				if absf((float(s.stations[i].x) + float(s.stations[i + 1].x)) * 0.5 - x) < 0.8:
					here.append_array([float(s.stations[i].x), float(s.stations[i + 1].x)])
			if here.is_empty():
				continue
			var a := float(here.min())
			var b := float(here.max())
			if a > float(shaft.x1) + 0.15 or b < float(shaft.x0) - 0.15:
				if not (c.masts as Array).any(func(q: Array) -> bool: return float(q[0]) * L > a - 0.3 and float(q[0]) * L < b + 0.3) and not range(1, out.size()).any(func(o: int) -> bool: return absi(o - di) == 1 and _bay(s, out[o], a, b)):
					out[di] = x
					break
	return out


static func _fit(out: Array, s: Yard.Ship, r: Dictionary) -> void:
	if r.has("data"):
		var p := _piece("plank", r.xf, r.size, r.data)
		s.other.append(p)
		out.append(p)


## Ванты и стень-ванты с обоих бортов.
static func _nets(out: Array, s: Yard.Ship, p: Build.Piece) -> void:
	for lvl in 0 if Rigging.lone(p) else 2 if not Spars.parts(p).is_empty() and str(p.data.get("rig", "")) in Rigging.SQUARE else 1:
		for e: float in [-1.0, 1.0]:
			var net := Yard.weave(p, e, s, lvl)
			if not net.has("bad"):
				net.data.mast = p.data.rid
				net.data.n = net.cost
				out.append(_piece("rope", net.xf, net.size, net.data))


## Бушприт побольше составной: за ноком лежит утлегарь. У старинных судов его ещё нет.
static func sprit_parts(data: Dictionary, l: float, masts: Array) -> void:
	if l > 5.5 and not Rigging.early(masts):
		data.parts = [0.62]


## Штаги от каждой мачты вперёд, на них кливера и стаксели; под бушпритом старинного судна - блинд. masts - от носа к корме.
static func _stays(out: Array, masts: Array, bow: Build.Piece, deck: Callable, jibs: bool) -> void:
	var old := Rigging.early(masts)
	for i in masts.size():
		var m: Build.Piece = masts[i]
		var f: Build.Piece = masts[i - 1] if i > 0 else bow
		if f == null:
			continue
		var above := (deck.call(f.xf.origin.x) as float) - (f.xf.origin.y - f.size.x * 0.5) if i > 0 else 0.0
		for e: Dictionary in Rigging.stays(m, f, above, m.xf.origin.y + m.size.x * 0.5 - (deck.call(m.xf.origin.x) as float), old):
			_stay(out, m, e.a, f, e.b, e.i, e.sail and jibs, e.fw)
	if bow and old:
		var e := Rigging.blind(bow)
		out.append(_piece("yard", e.xf, e.size, {"mast": bow.data.rid, "rid": Rig.fresh(), "up": 1.0, "lift": 0.0, "tier": 0, "blind": true, "sail": {"h": e.h, "n": maxi(1, ceili(e.size.x * float(e.h) * Rigging.SAIL_K))}}))


static func _stay(out: Array, a: Build.Piece, ea: Vector3, b: Build.Piece, eb: Vector3, i: int, sail: bool, fw := 0.92) -> void:
	var pa := a.xf * ea
	var pb := b.xf * eb
	var d := {"a": [a.data.rid, ea.x, ea.y, ea.z], "b": [b.data.rid, eb.x, eb.y, eb.z], "ropes": ceili(pa.distance_to(pb) / 5.0), "stay": i, "fw": fw}
	if sail:
		d.sail = {"n": maxi(2, ceili(pa.distance_squared_to(pb) * 0.17 * Rigging.SAIL_K))}
		d.up = 1.0
	out.append(_piece("line", Transform3D(Basis.IDENTITY, (pa + pb) * 0.5), Vector3(pa.distance_to(pb), 0.04, 0.04), d))


## Косые паруса: бизань на последней мачте и всё, что велит вид парусов у остальных.
static func _booms(out: Array, s: Yard.Ship, deck: Callable, spank: bool) -> void:
	var list := s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	for p: Build.Piece in list:
		var kind := str(p.data.get("rig", ""))
		if Rigging.has_boom(kind, p == list[-1] and spank):
			_spanker(out, s, p, deck, kind)


static func _spanker(out: Array, s: Yard.Ship, p: Build.Piece, deck: Callable, kind := "") -> void:
	var x := float(p.data.x)
	var dk: float = deck.call(x)
	var top := p.xf.origin.y + p.size.x * 0.5
	var room := x + s.len() * 0.5 + 1.4
	for q in s.masts:
		if q.item == "mast" and not q.data.has("beam") and q.data.get("step", "") != "bow" and float(q.data.x) < x - 0.3:
			room = minf(room, x - float(q.data.x) - 0.55)
	var cut := Rigging.aftsail(s, kind, x, room, dk, top, p)
	var l := float(cut.l)
	var by := float(cut.y)
	var boom := _piece("boom", Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(x - p.size.y * 0.5 - (0.05 if kind != "snow" else Spars.SNOW + 0.05) - l * 0.5, by, 0)), Vector3(l, 0.13, 0.13), {"mast": p.data.rid, "rid": Rig.fresh(), "up": 1.0, "sheet": 0.4 if s.len() > 9.5 else 0.8, "off": snappedf(p.size.y * 0.5, 0.01), "sail": cut.sail})
	out.append(boom)
	var near: Build.Piece = null
	for d in s.decks:
		if near == null or d.xf.origin.distance_to(Vector3(x - 0.7, dk, 0.3)) < near.xf.origin.distance_to(Vector3(x - 0.7, dk, 0.3)):
			near = d
	if near:
		if not near.data.has("rid"):
			near.data.rid = Rig.fresh()
		var ea := Vector3(-l * 0.5 + 0.1, 0, 0)
		var eb := near.xf.affine_inverse() * Vector3(x - 0.5, dk + 0.03, -0.25)
		var pa := boom.xf * ea
		out.append(_piece("line", Transform3D(Basis.IDENTITY, (pa + near.xf * eb) * 0.5), Vector3(pa.distance_to(near.xf * eb), 0.04, 0.04), {"a": [boom.data.rid, ea.x, 0, 0], "b": [near.data.rid, eb.x, eb.y, eb.z], "ropes": 2}))
	# Шкот - на настил под самым ноком гика: так он не режет уступ палубы. Штурвал стоит у кормы, его обходят.
	var tx := Rigging.sheet_x(s, x, l, -s.len() * 0.5 + 1.4 if s.len() > 9.5 else INF)
	var under: float = deck.call(tx)
	for d in s.decks:
		if tx > float(d.data.at[0]) - 0.05 and tx < float(d.data.at[1]) + 0.05 and absf(d.xf.origin.z) < 1.0 and absf(float(d.data.y) + Shaped.KEEL.x * 0.5 - under) < 0.3:
			var e := d.xf.affine_inverse() * Vector3(tx, under + 0.03, 0.0)
			var pa := boom.xf * Vector3(l * 0.44, 0, 0)
			if not d.data.has("rid"):
				d.data.rid = Rig.fresh()
			out.append(_piece("line", Transform3D(Basis.IDENTITY, (pa + d.xf * e) * 0.5), Vector3(2.0, 0.04, 0.04), {"a": [boom.data.rid, l * 0.44, 0, 0], "b": [d.data.rid, e.x, e.y, e.z], "ropes": 1}))
			break


## Раскраски судов: борт снизу вверх - дно, борт до пушек, полосы пушечных палуб, верх, ют, верхняя кромка; ещё пояса, крышки люков,
## фальшборт изнутри. Галеон - как корабль-образец в наборе мягкой графики.
const DRESS: Dictionary = {
	"galleon": {"low": "7c5136", "side": "a9693a", "guns": ["d99a35", "4f8f8a"], "gap": "a9693a", "up": "c98a4b", "poop": "4f8f8a", "edge": "f1e3c6", "belt": "6a4630", "lid": "c94f3a", "in": "bb5a40"},
	"indiaman": {"low": "7c5136", "side": "a9693a", "guns": ["d99a35", "d99a35", "d99a35", "d99a35"], "gap": "35566e", "up": "c98a4b", "poop": "35566e", "edge": "f1e3c6", "belt": "4a3328", "lid": "c94f3a", "in": "bb5a40"},
	"liner": {"low": "6e4e38", "side": "2b292b", "guns": ["e6b84a", "e6b84a", "e6b84a", "e6b84a"], "gap": "2b292b", "up": "2b292b", "poop": "2b292b", "edge": "2b292b", "belt": "2b292b", "lid": "2b292b", "in": "bb5a40"},
	"": {"low": "7c5136", "side": "a9693a", "guns": [], "gap": "4f8f8a", "up": "c98a4b", "poop": "c98a4b", "edge": "f1e3c6", "belt": "6a4630", "lid": "c94f3a", "in": "bb5a40"},
}


## Приподнятая часть (ют, бак): борт там кончается у палубы, под ней каюты.
static func _roofed(s: Yard.Ship, c: Dictionary, x: float) -> bool:
	for z: Array in c.get("zones", []):
		if x < float(z[0]) * s.len():
			return z[2]
	return false


static func _colors(out: Array, s: Yard.Ship, c: Dictionary) -> void:
	var set: Dictionary = DRESS.get(c.get("name", ""), DRESS[""])
	var belts: Array = s.keel.data.belts
	var band := 4 if c.has("tiers") else 3  # сколько поясов от низа порта до верха цветной полосы
	var guns: Array = set.guns
	# До какого ряда идёт ровный борт: выше начинаются бак и ют.
	var rows := s.rows()
	var side_top := rows
	for p: Build.Piece in out:
		if p.data.get("form", "") == "skin" and int(p.data.row) < 1000 and int(p.data.side) != 0 and absf(p.xf.origin.x) < s.len() * 0.08:
			side_top = maxi(side_top if side_top != rows else 0, int(p.data.row))
	# Верхний ряд на каждом пролёте - светлая кромка.
	var crown := {}
	var span := func(p: Build.Piece) -> int: return Yard._segment(s, (float(p.data.at[0]) + float(p.data.at[1])) * 0.5) if int(p.data.side) != 0 else 9999
	for p: Build.Piece in out:
		if p.data.get("form", "") == "skin" and int(p.data.row) < 1000:
			var key: int = span.call(p)
			crown[key] = maxi(int(crown.get(key, 0)), int(p.data.row))
	for i in s.stations.size() - 1:
		# Косое начало бака или юта красят так же, как сам бак: пояс не меняет цвет на стыке.
		var up := Yard._raise(s, i, 1) if Yard.even(s) else 0.0
		if up != 0.0 and i != Yard.beak(s):
			crown[i] = maxi(int(crown.get(i, 0)), int(crown.get(i + (1 if up > 0.0 else -1), 0)))
	for p: Build.Piece in out:
		match str(p.data.get("form", "")):
			"skin":
				var row := int(p.data.row)
				var back := int(p.data.side) == 0
				var aft := back or p.xf.origin.x < -s.len() * 0.36
				var paint: String = set.low
				var top := int(crown.get(span.call(p), 0)) if row < 1000 else 0
				if row >= 1000:
					# Полукруглая стенка бака: тёплое дерево и светлая кромка.
					paint = set.edge if row - 1000 in [0, 1] else set.up
				elif back:
					# Транец: снизу дерево, вокруг окон бирюза, сверху кромка.
					var part := float(row) / maxf(top, 1.0)
					paint = set.edge if row >= top - 1 else set.poop if part > 0.80 else set.up if part > 0.42 else set.side if part > 0.2 else set.low
				elif row > side_top:
					paint = set.edge if row >= top - 1 else set.poop if aft and row > side_top + 6 else set.up
				elif row >= side_top - 1:
					paint = set.edge
				elif not belts.is_empty() and row >= int(belts[0]) - 7:
					paint = set.side
					if row >= int(belts[-1]) + band or guns.is_empty() and row >= side_top - 5:
						paint = set.gap if guns.is_empty() else set.poop
					for i in belts.size():
						var g: int = belts[i]
						if i > 0 and row >= int(belts[i - 1]) + band and row < g - 1:
							paint = set.gap
						if row >= g - 1 and row < g + band and i < guns.size():
							paint = guns[i]
				p.data.paint = paint
			"port":
				p.data.paints = {"frame": set.edge} if p.data.has("pane") else {"lid": set.lid, "frame": set.belt}
			"cap":
				if p.data.has("row") and not p.data.has("crest"):
					p.data.paint = set.belt
					if c.has("beak") and int(p.data.row) >= side_top - 5:
						p.data.gild = snappedf(s.len() * (float(c.beak) + 0.02) - p.xf.origin.x, 0.01)
			"balcony":
				# Галереи и перила: светлые балясины и рамы, бирюзовые стены, золотые карнизы.
				p.data.paints = {"leg": set.edge, "arch": set.edge, "wall": set.poop, "cornice": "d99a35", "frieze": set.edge, "rim": "d99a35" if p.data.has("walls") or not p.data.get("only", false) else set.belt, "knee": "d99a35", "post": set.edge if p.data.get("only", false) else "d99a35"}
			"stern":
				p.data.paints = {"post": set.edge, "rim": "d99a35", "board": set.belt}
			"keel":
				p.data.paint = set.belt
			"rudder":
				p.data.paint = set.belt
			"":
				if p.item == "plank" and p.data.get("nail", false) and not p.data.has("paint"):
					p.data.paint = "d9a05a"  # переборки кают


## Переборки кают под баком и ютом: доски стоймя, посередине проход.
static func _bulkheads(out: Array, s: Yard.Ship, c: Dictionary) -> void:
	for i in s.stations.size() - 1:
		var a := s.stations[i]
		var b := s.stations[i + 1]
		var ta := float(a.top[0])
		var tb := float(b.top[0])
		if ta > 1e5 or tb > 1e5 or absf(ta - tb) < 0.45 or i == Yard.beak(s):
			continue
		var st := a if ta > tb else b
		var low := 0.0
		for y: float in c.decks:
			if y < minf(ta, tb):
				low = y
		var high := maxf(ta, tb)
		for y: float in c.decks:
			if y > low and y < high:
				high = y
				break
		if high - low < 1.7:
			continue  # борт поднят на пояс-другой: заборчик поперёк палубы там ни к чему
		var x := float(st.x) + (0.12 if ta > tb else -0.12)
		var half := Shaped.breadth(st, (low + high) * 0.5) - 0.12
		var n := maxi(2, ceili(half * 2.0 / 0.3))
		for k in n:
			var z := lerpf(-half, half, (k + 0.5) / n)
			if absf(z) < 0.42:
				continue
			out.append(_piece("plank", Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(x + 0.012 * (k % 2), Shaped.KEEL.x * 0.5 + (low + high) * 0.5, z)), Vector3(high - low - 0.03, 0.05, half * 2.0 / n + 0.02), {"nail": true}))  # внахлёст, чтобы не светило в щели


static func _mast(out: Array, s: Yard.Ship, x: float, l: float, yards: int, deck: Callable, kind := "") -> void:
	var th := Yard.mast_thick(l)
	var y0 := Shaped.KEEL.x * 0.5
	# Мимо шпангоутов: у лодки они часто, и мачта встаёт ровно между ними.
	var off := 0.34
	if s.ribs.size() > 1:
		off = minf(off, absf(float(s.ribs[1].data.x) - float(s.ribs[0].data.x)) * 0.48)
	for p in s.ribs:
		if absf(float(p.data.x) - x) < off:
			x = float(p.data.x) + off
	var mast := _piece("mast", Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(x, y0 + l * 0.5, 0)), Vector3(l, th, th), {"keel": s.rid, "x": x, "step": "keel", "rid": Rig.fresh()})
	if kind != "":
		mast.data.rig = kind
	frame(mast, (deck.call(x) as float) - y0, yards)
	out.append(mast)
	s.masts.append(mast)
	_dress(out, s, mast, deck)


## Записать мачте, из чего она составлена. base - палуба над шпором, tiers - сколько ярусов рей велено, 0 - по высоте.
static func frame(mast: Build.Piece, base: float, tiers := 0) -> void:
	if tiers > 0:
		mast.data.n = tiers
	var q := Spars.split(str(mast.data.get("rig", "")), base, mast.size.x - base, tiers)
	if not q.is_empty():
		mast.data.parts = q


## Реи с парусами и снасти стоящей мачты.
static func _dress(out: Array, s: Yard.Ship, mast: Build.Piece, deck: Callable) -> void:
	var x := float(mast.data.x)
	var l := mast.size.x
	var th := mast.size.y
	var y0 := Shaped.KEEL.x * 0.5
	var dk: float = deck.call(x)
	var free := y0 + l - dk
	var rail := []
	for i in s.ribs.size():
		if float(s.ribs[i].data.x) < x - 0.2:
			rail.append(s.ribs[i])
	var aft: Build.Piece = rail[-1] if not rail.is_empty() else s.ribs[0]
	var far: Build.Piece = rail[-2] if rail.size() > 1 else aft
	var line := func(p: Build.Piece, pa: Vector3, q: Build.Piece, qa: Vector3) -> void:
		for e: Build.Piece in [p, q]:
			if not e.data.has("rid"):
				e.data.rid = Rig.fresh()
		var a := p.xf * pa
		var b := q.xf * qa
		out.append(_piece("line", Transform3D(Basis.IDENTITY, (a + b) * 0.5), Vector3(a.distance_to(b), 0.04, 0.04), {"a": [p.data.rid, pa.x, pa.y, pa.z], "b": [q.data.rid, qa.x, qa.y, qa.z], "ropes": maxi(1, ceili(a.distance_to(b) / 5.0))}))
	var beam := float(Yard.design(s, x, s.keel.data.w, s.keel.data.h).w)
	var deck_piece: Build.Piece = null
	for p in s.decks:
		if deck_piece == null or p.xf.origin.distance_to(Vector3(x - 0.7, dk, 0.3)) < deck_piece.xf.origin.distance_to(Vector3(x - 0.7, dk, 0.3)):
			deck_piece = p
	var kind := str(mast.data.get("rig", ""))
	for q: Dictionary in Rigging.yards(mast, kind, free, beam):
		var i: int = q.tier
		var yl := float(q.l)
		var data := Rigging.yard_data(mast, q, 1.0)
		if not q.bare:
			data.sail = {"h": q.h, "n": maxi(1, ceili(yl * float(q.h) * Rigging.SAIL_K))}
		var yard := _piece("yard", Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(x + float(q.out), dk + float(q.y) - float(q.lift), 0)), Vector3(yl, Rigging.thick(yl), Rigging.thick(yl)), data)
		out.append(yard)
		if deck_piece:
			line.call(yard, Vector3.ZERO, deck_piece, deck_piece.xf.affine_inverse() * Vector3(x - 0.5 - 0.3 * i, dk + 0.03, 0.25))
		for e: float in [-1.0, 1.0]:
			var r := far if i % 2 == 0 else aft
			line.call(yard, Vector3(yl * 0.48 * e, 0, 0), r, Vector3(0, r.size.y * 0.5 - 0.05, float(r.data.w) * e))
	# Мачту держат ванты с выбленками; у высокой ещё и фордуны на борт подальше в корму.
	for q: Dictionary in Rigging.backs(mast, s.ribs, x, Rigging.spread(mast, free)):
		var r: Build.Piece = q.rib
		for e: float in [-1.0, 1.0]:
			line.call(mast, Vector3(float(q.h) - l * 0.5, 0, 0), r, Vector3(0, r.size.y * 0.5 - 0.02, float(r.data.w) * e))


## Готовое судно на воде или на берегу. at - место киля, x киля смотрит вперёд.
static func spawn(name: String, at: Transform3D, stage := 3) -> Vehicle:
	var list := parts(name, stage)
	var v := Vehicle.new()
	v.transform = at
	# У судна вперёд -z, у киля x: поворачиваем все детали. В мир судно встаёт уже целым: по одной форме за раз мир физики
	# пересчитывал бы всё судно на каждой доске.
	for p in v.assemble(list, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)):
		v._shape(p)
	G.game.vehicles.add_child(v)
	v.reset_physics_interpolation()
	return v
