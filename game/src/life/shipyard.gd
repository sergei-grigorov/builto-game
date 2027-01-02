class_name Shipyard
extends RefCounted
## Судно, которое строит отряд: заказ (Draft), очередь этапов, запас леса и раздача работы людям по одной детали.
## Детали и правила - Draft и Yard, козлы и переноска вдвоём - Joinery, страница игрока - ShipScreen.
## Рядом с игроком всё делают руками, вдали от него работа идёт по часам.

const NEAR := 100.0  # дальше людей не видно: считаем по часам
const YIELD: Dictionary = {"log": 3, "plank": 8, "beam": 1, "stick": 12, "wedge": 6, "rope": 1, "fiber": 4, "stone": 5, "clay": 5, "cloth": 1, "sailcloth": 2, "bone": 2, "fat": 1}
## Сколько секунд работы стоит одна штука, если её добывать и делать: для счёта по часам.
const TOIL: Dictionary = {"log": 13.0, "plank": 1.2, "beam": 5.0, "stick": 0.5, "wedge": 0.6, "rope": 2.0, "fiber": 1.6, "stone": 3.0, "clay": 3.0, "sand": 3.0, "cloth": 2.0, "sailcloth": 3.0, "bone": 12.0, "fat": 14.0, "charcoal": 2.0, "lime": 4.0}

var s: Squad
var o: Dictionary = {}  # заказ
var line: Array = []  # этапы в работе, первый - сейчас
var at := Vector3.INF  # середина киля
var nose := Vector3.RIGHT  # куда смотрит нос
var todo: Dictionary = {}  # этап -> [детали]
var have: Dictionary = {}  # этап -> сколько стоит
var rough: Dictionary = {}  # этап -> {n, need}: прикидка того, что ещё не заказано
var lack: Dictionary = {}  # этап -> чего не достать самим
var spots: Dictionary = {}  # этап -> все свободные места, даже если велены не все
var limits: Dictionary = {}  # сколько окон, входов и люков влезет, см. Draft.limits
var ways: Dictionary = {}  # палуба -> промежутки между мачтами и что в них можно прорезать, см. Hatch.gaps
var jams: Dictionary = {}  # этап -> [что мешает и без спроса не снимут]
var pot: Dictionary = {}  # разведённая краска: цвет -> на сколько частей
var fund: Dictionary = {}  # что запасают впрок: {kinds: [log, plank, rib, mast]}
var ready: Array = []  # готовые заготовки у стапеля: [{item, size}]
var shop: Joinery = null
var ver := 0  # меняется, когда странице есть что перерисовать
var _keel: Build.Piece = null
var _flight: Dictionary = {}  # деталь в работе -> сколько на неё взято
var _built: Dictionary = {}  # поставлено, пока считался план
var _job := false
var _again := false
var _count := -1
var _check := 0.0
var _last := -1.0
var _toil := 0.0
var _said: Dictionary = {}
var _rig_at := 0
var _empty: Dictionary = {}  # этап -> сколько раз подряд план не нашёл работы


func _init(of: Squad) -> void:
	s = of


## Как назвать то, что придётся снять.
static var WHAT: Dictionary = Lang.deep({"skin": "доски борта", "inner": "доски изнутри", "deck": "доски палубы", "cap": "планширь", "balcony": "перила и балконы", "bulk": "переборки", "port": "порты", "net": "ванты", "leaf": "двери", "turret": "башни", "mech": "якоря и шлюпбалки", "flag": "флаг", "rig": "снасти мачт", "ballast": "балласт", "grate": "решётки люков"})


# --- заказ


## Новый заказ: по образцу или просто такой длины.
func order(l: float, model := "") -> void:
	var was := o
	o = Draft.model(model, l) if model != "" else Draft.like(l)
	if ship():
		o.rid = was.get("rid", 0)
		Draft.fit(o, ship())
	elif s.site.has("slip") and int(s.site.slip.get("g", 0)) != Fittings.slip_for(float(o.l)):
		# Судно в заказе стало другого размера, а полозья под прежнее: место выберут заново. Уложенное остаётся на берегу.
		s.site.erase("slip")
		at = Vector3.INF
	line.clear()
	todo.clear()
	have.clear()
	rough.clear()
	lack.clear()
	replan()


## Заказ из каталога, см. Kinds. l - своя длина. Краски прежнего заказа берут, только если их велено оставить.
func choose(kind: String, l := 0.0, paint := {}) -> void:
	o = Kinds.order(kind, l)
	if not paint.is_empty():
		o.paint = paint.duplicate()
	if ship():
		Draft.fit(o, ship())
	line.clear()
	todo.clear()
	have.clear()
	rough.clear()
	lack.clear()
	replan()
	ver += 1


func keel() -> Build.Piece:
	if o.is_empty() or int(o.get("rid", 0)) == 0:
		return null
	if _keel and G.build.parts.get(_keel.id) == _keel:
		return _keel
	_ash = _ash or _keel != null and _keel.data.has("burnt")  # спрашивают киль отовсюду: запоминаем, что он сгорел, а не снят
	_keel = null
	for id in G.build.structure.near(at, 30.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "keel" and int(p.data.get("rid", 0)) == int(o.rid):
			_keel = p
			at = p.xf.origin
			nose = p.xf.basis.x.normalized()
	return _keel


func ship() -> Yard.Ship:
	var k := keel()
	return Yard.ship_of(k) if k else null


## Остов, вокруг которого ставят леса: настоящий, а пока киль тешут - тот, каким он ляжет. Пусто - места киля ещё нет.
func frame() -> Yard.Ship:
	var y := ship()
	if y or at == Vector3.INF or shop == null:
		return y
	for j: Dictionary in shop.jobs:
		if j.op.item == "keel":
			y = Yard.Ship.new()
			y.keel = Shipwright._piece("keel", j.op.xf, j.op.size, (j.op.data as Dictionary).duplicate(true))
			y.keel.data.merge({"w": float(o.w), "h": float(o.h)})
			if o.has("scaf_plan"):
				y.keel.data.scaf_plan = o.scaf_plan
			y.xf = j.op.xf
			y.rid = int(j.op.data.rid)
			return y
	return null


## Это же судно, каким его задумали: со всеми палубами, баком, ютом и галереями, в осях киля. Пусто - чертёж ещё считают.
func soon(y: Yard.Ship) -> Yard.Ship:
	if y == null or _rough_draft == null or absf(_rough_draft.s.len() - y.len()) > 0.01:
		return null
	return _rough_draft.s if y.rid in [int(o.get("rid", 0)), int(o.get("soon", 0)), 1] else null


## Ставят ли леса без отдельного приказа: судну крупнее шлюпки, и если игрок не велел обойтись без них.
func wooded() -> bool:
	return float(o.get("l", 0.0)) > Vehicle.BOAT and not (o.get("skip", {}) as Dictionary).has("scaf") and not o.has("bare")


## Какие леса ставить: как велел игрок, а не велел никак - с обоих бортов, вокруг носа и кормы, до самого верха.
func woods_opt() -> Dictionary:
	return o.get("scaf", {"sides": 0, "bow": true, "stern": true, "tiers": 0, "own": true})


const TALL: Array[String] = ["beams", "deck", "hatch", "bulk", "fore", "aft", "skin"]  # с земли до верха не достать
const AFTER_SKIN: Array[String] = ["shrouds", "stays", "sails", "ropes", "nest"]  # такелаж тянут на обшитом судне
const INSIDE: Array[String] = ["beams", "masts", "yards", "deck", "hatch", "bulk", "fore", "aft", "sprit"]  # всё это ставят до обшивки


## К обшивке и надстройкам нужны леса: нет их в очереди - встают перед ними сами. Стоят уже все - незачем.
func _call_woods() -> void:
	if "scaf" in line or not wooded() or not line.any(func(st: String) -> bool: return st in TALL and not done(st)):
		return
	var y := ship()
	if y:
		# Большому судну леса нужны всегда, а чертёж их долог: его посчитает рабочий поток, когда за них возьмутся.
		var d: Variant = Scaffold.plan(y, woods_opt(), soon(y)) if now or y.len() < 14.0 else Scaffold.ask(y, woods_opt(), soon(y))
		if d != null and (d.bad != "" or (d.parts as Array).is_empty()):
			return
	_queue_woods()


## Игрок велел разобрать леса этого судна: сами их больше не ставят. Иначе пока одни разбирали, другие ставили заново.
func no_woods(rid: int) -> void:
	if o.is_empty() or not rid in [int(o.get("rid", 0)), int(o.get("soon", 0))]:
		return
	line.erase("scaf")
	o.on.erase("scaf")
	(o.get("off", {}) as Dictionary).erase("scaf")
	o.bare = true
	ver += 1


func _queue_woods() -> void:
	o.on.scaf = true
	var i := 0
	while i < line.size() and line[i] in ["slip", "keel", "ribs"]:
		i += 1
	line.insert(i, "scaf")


## Киль рядом, который заложил игрок или мы сами: строим его. c - где искать.
func adopt(c: Vector3, far := 90.0) -> bool:
	if ship():
		return true
	var best: Build.Piece = null
	for id in G.build.structure.near(c, far):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk == 0 and p.data.get("form", "") == "keel" and (best == null or p.xf.origin.distance_to(c) < best.xf.origin.distance_to(c)):
			best = p
	if best == null:
		return false
	take(best)
	return true


func take(p: Build.Piece) -> void:
	Yard.touch()
	if o.is_empty() or absf(float(o.l) - p.size.x) > 0.6:
		o = Draft.like(p.size.x)
		if Kinds.LIST.has(p.data.get("kind", "")):
			# Киль закладывали под судно из каталога: его и достраивают, в тех же красках.
			o = Kinds.order(p.data.kind, p.size.x)
			o.paint.merge(p.data.get("look", {}), true)
	o.rid = Rig.rid_of(p)
	at = p.xf.origin
	nose = p.xf.basis.x.normalized()
	_keel = p
	var y := Yard.ship_of(p)
	if y:
		Draft.fit(o, y)
		# Что уже стоит, то и заказано: надстройку игрока не срезаем и достраиваем.
		Draft.read(o, y)
		o.ports = (o.decks as Array).map(func(_v: float) -> int: return -1)
		for f: Array in Draft.stern_floors(o, y.len()):
			if y.other.any(func(q: Build.Piece) -> bool: return q.data.form == "balcony" and not q.data.get("only", false) and absf(float(q.data.y) - float(f[1])) < 0.4):
				o.gal[f[0]] = Draft.gallery("keep")
	if s.depot == Vector3.INF or s.depot.distance_to(at) > 25.0:
		s.lodge(at, _off(aside(at, G.player.global_position) + axis().cross(Vector3.UP) * 0.01, 2.4), float(o.l))
	replan()


func _off(p: Vector3, far: float) -> Vector3:
	var v := ((p - at) * Vector3(1, 0, 1)).normalized()
	p += v * far
	p.y = G.world.top(p.x, p.z)
	return p


## Менять можно всё, пока не сделано: готовое подстроится, когда этап прикажут снова.
func set_opt(k: String, v: Variant) -> void:
	o[k] = v
	o.model = ""
	replan()
	ver += 1


## Приказ сделать этап. Возвращает подсказку, если начать пока нельзя.
func want(st: String, first := false, call := true) -> String:
	o.on[st] = true
	(o.get("skip", {}) as Dictionary).erase(st)
	_unask()
	if st == "scaf":
		o.erase("bare")
	if st == "slip":
		o.erase("slip_end")  # велено ещё раз: пробуют снова
	_said.clear()
	lack.erase(st)
	_empty.erase(st)
	if not st in line:
		if first:
			line.push_front(st)
		else:
			line.append(st)
	elif first:
		line.erase(st)
		line.push_front(st)
	if st in TALL:
		_call_woods()
	if call:
		hands("ship")
	replan()
	ver += 1
	return Draft.why(st, ship(), o)


## Всё судно по порядку, кроме пропущенного и того, чего у образца нет.
func whole() -> void:
	_unask()
	o.erase("bare")
	line.clear()
	lack.clear()
	_empty.clear()
	for st in Draft.STAGES:
		if st == "tower" and not (o.towers as Array).is_empty() or st == "gallery" and (o.gal as Dictionary).values().any(func(g: Dictionary) -> bool: return not g.kind in ["none", "keep"]):
			pass  # заказано в настройках, хоть у образца и нет
		elif st == "scaf":
			continue  # встанут сами, если борт того требует, см. _call_woods
		elif st in o.none:
			continue
		if (o.get("skip", {}) as Dictionary).has(st) or st == "slip" and float(o.l) <= Vehicle.BOAT:
			continue
		if st == "cabin" and Draft.rooms(o, float(o.l)).is_empty():
			continue  # каюте нужен крытый ют
		if done(st):
			continue
		o.on[st] = true
		line.append(st)
	_call_woods()
	hands("ship")
	replan()
	ver += 1


## Только эти места этапа, по оси киля: три шпангоута там, где велели, и больше ни одного.
func some(st: String, xs: Array) -> void:
	var k: Dictionary = o.get_or_add("some", {})
	if xs.is_empty():
		k.erase(st)
	else:
		k[st] = xs
	if todo.has(st):
		todo[st] = (todo[st] as Array).filter(_picked)  # пока план считается, лишнего не начнут
	replan()
	ver += 1


func _picked(e: Dictionary) -> bool:
	var xs: Array = (o.get("some", {}) as Dictionary).get(e.st, [])
	return xs.is_empty() or xs.any(func(x: float) -> bool: return absf(x - float(e.x)) < 0.06)


## Свободные места под шпангоуты, по оси киля.
func places(st: String) -> Array:
	return spots.get(st, []).duplicate()


## Подвинуть этап в очереди.
func shift(st: String, d: int) -> void:
	var i := line.find(st)
	var j := clampi(i + d, 0, line.size() - 1)
	if i >= 0 and i != j:
		line.remove_at(i)
		line.insert(j, st)
		ver += 1


func cancel(st: String) -> void:
	line.erase(st)
	if st == "scaf":
		if not (o.get("off", {}) as Dictionary).has("scaf"):
			o.bare = true  # от лесов отказались: сами они больше в очередь не встают
		s.scaf = {}
		(o.get("off", {}) as Dictionary).erase("scaf")
	if line.is_empty():
		_unask()
	_unheap(st)
	if shop:
		for j: Dictionary in shop.jobs.duplicate():
			if j.op.st == st and (j.men as Array).is_empty():
				_back(j.op)
				shop.cancel(j)
	ver += 1


func skip(st: String) -> void:
	cancel(st)
	var k: Dictionary = o.get_or_add("skip", {})
	if k.has(st):
		k.erase(st)
		if st == "scaf":
			_unask()
			o.erase("bare")
			_call_woods()
	else:
		k[st] = true
		if int(have.get(st, 0)) == 0:
			o.on.erase(st)
	replan()
	ver += 1


## Разобрать этап: доски вернутся в запас. again - и сразу сделать заново, уже по новым размерам.
func undo(st: String, again := false) -> void:
	(o.get_or_add("off", {}) as Dictionary)[st] = again
	o.on.erase(st)
	line.erase(st)
	line.push_front(st)
	hands("ship")
	replan()
	ver += 1


## Что принесли к большой вещи, да не собрали, - обратно в запас.
func _unheap(st: String) -> void:
	var h: Dictionary = o.get("heap", {})
	for id: String in h.keys():
		if h[id][0] == st:
			s.add("plank", int(h[id][1]))
			h.erase(id)


## Разрешить снять и пушки с мачтами, которые мешают этому этапу.
func allow(st: String) -> void:
	(o.get_or_add("yes", {}) as Dictionary)[st] = true
	replan()
	ver += 1


## Перешить обшивку или палубу другой доской: старые доски вернутся в запас.
func reclad(st: String) -> void:
	(o.get_or_add("re", {}) as Dictionary)[st] = true
	o.on[st] = true
	line.erase(st)
	line.push_front(st)
	hands("ship")
	replan()
	ver += 1


## Сколько досок пойдёт на замену, если перешить этап по нынешнему выбору: [досок, штук снять].
func recount(st: String) -> Array:
	var y := ship()
	if y == null or _last_draft == null:
		return [0, 0]
	var n := 0
	var k := 0
	for p: Build.Piece in {"skin": y.skins, "inner": y.inner, "deck": y.decks}.get(st, []):
		if not p.item in Draft.BOARDS or p.data.get("form", "") == "port":
			continue
		var want := str(o.clad.get(st, "plank"))
		if st == "skin":
			var x := y.xf.affine_inverse() * p.xf.origin
			var z := Draft.zone_at(_last_draft.z, x.x)
			var part: String = z.get("st", "skin") if int(p.data.row) >= y.rows() else "skin"
			want = o.clad.fore if int(p.data.row) >= 1000 else _last_draft.board(int(p.data.row), part, int(p.data.side) == 0)
		if want != p.item:
			n += maxi(1, int(p.data.get("n", 1)))
			k += 1
	return [n, k]


## Кого позвать к судну: всех, кто на земле, или выбранных.
func hands(job: String) -> void:
	halt = false
	var told := []
	for m: Dictionary in s.only if not s.only.is_empty() else s.mates:
		m.near = G.sky.time
		m.erase("lull")
		if s.ashore and m.get("watch", false):
			continue
		told.append(m)
		if m.job != job:
			m.job = job
			var q := s.person(m)
			if q and not s._aboard(q):
				s._free(q)
	s.agenda.told(job, told, not s.only.is_empty())


const CRAFT: Array[String] = ["ship", "timber", "keel", "ribs", "skin", "deck"]


func men() -> int:
	return s.mates.filter(func(m: Dictionary) -> bool: return m.job in CRAFT).size()


## Прежние приказы «шпангоуты», «обшивка», «палуба» - те же этапы, один за другим.
func hull(q: Person, st: String) -> Array:
	if st == "keel" and s.site.has("keel"):
		var k: Dictionary = s.site.keel
		if o.is_empty() or absf(float(o.l) - (k.size as Vector3).x) > 0.6 or int(o.get("rid", 0)) != 0:
			o = Draft.like((k.size as Vector3).x)
			o.rid = 0
		at = (k.xf as Transform3D).origin
		nose = (k.xf as Transform3D).basis.x.normalized()
	elif ship() == null and not adopt(s.depot):
		return []
	if done(st):
		line.erase(st)
		_finished(st)
		return []
	if not st in line:
		o.on[st] = true
		line = [st]
		replan()
	return work(q)


func axis() -> Vector3:
	return (nose * Vector3(1, 0, 1)).normalized()


# --- место


## Стапель перед игроком: где лечь полозьям, решает Squad.lay_slip. Киль ляжет вдоль них, целиком на берегу, носом от воды.
func place_slip() -> String:
	var bad := s.lay_slip(float(o.l))
	if bad != "":
		return bad
	var p: Dictionary = s.site.slip
	_settle((p.at as Vector3) + (p.dir as Vector3) * (float(o.l) * 0.5 + 0.4), -(p.dir as Vector3))
	return ""


## Киль: на стапель рядом, а малому судну - прямо на берег перед игроком. Короткий стапель сперва нарастят.
func place_keel() -> String:
	if float(o.l) > Vehicle.BOAT and Slip.close(s.spot(4.0), 45.0).is_empty():
		# Крупное судно на голой земле не закладывают: сперва стапель, киль ляжет следом.
		var no := place_slip()
		if no == "" and not "slip" in line:
			line.push_front("slip")
			o.on.slip = true
		return no
	var bad := s.lay_keel(float(o.l))
	if bad != "":
		return bad
	if s.site.has("keel"):
		var k: Transform3D = s.site.keel.xf
		_settle(k.origin, k.basis.x.normalized())
		return ""
	var p: Dictionary = s.site.slip
	s.site.erase("long")
	_settle((p.at as Vector3) + (p.dir as Vector3) * (int(p.n) * float((Fittings.SLIPS[int(p.get("g", 0))].size as Vector3).x) - float(o.l) * 0.5 - 0.4), p.dir)
	if not "slip" in line:
		line.push_front("slip")
		o.on.slip = true
	return ""


func _settle(c: Vector3, bow: Vector3) -> void:
	at = c
	at.y = G.world.top(c.x, c.z)
	nose = bow
	o.erase("slip_end")
	o.rid = 0
	_keel = null
	clear_up()
	replan()


## Киль уже лежит, а полозьев под ним нет: их кладут вдоль него, от верхнего конца и дальше до глубины, где судно всплывёт.
func _slip_plan() -> Dictionary:
	var l := float(o.l)
	var d := axis()
	var far := [0.0, 0.0]
	for i in 2:
		var e := d * (1.0 if i == 0 else -1.0)
		var r := 0.0
		while r < 110.0 + l:
			var p := at + e * r
			var w := G.world.water_level(p.x, p.z)
			if w > -900.0 and w - G.world.top(p.x, p.z) > Fittings.deep_for(l):
				break
			r += 1.5
		far[i] = r
	if float(far[1]) < float(far[0]):
		d = -d
	var from := at - d * (l * 0.5 + 0.2)
	from.y = G.world.top(from.x, from.z)
	return {"at": from, "dir": d, "n": ceili((minf(far[0], far[1]) + l * 0.5) / float((Fittings.SLIPS[Fittings.slip_for(l)].size as Vector3).x)) + 1, "done": 0, "last": -1, "g": Fittings.slip_for(l)}


func slipped() -> bool:
	for id in G.build.structure.near(at, float(o.l) * 0.5 + 4.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "slipway" and absf(((p.xf.origin - at) * Vector3(1, 0, 1)).dot(axis().cross(Vector3.UP))) < 2.0 and (ship() != null or Fittings.slip_of(p.size.z) >= Fittings.slip_for(float(o.l))):
			return true
	return false


var _cut := {"t": 0, "k": 0, "v": {}}


## Чего не хватает стапелю до глубины, где судно всплывёт: план секций от нижнего конца. Пусто - он готов или его здесь нет.
func short_slip() -> Dictionary:
	if at == Vector3.INF or float(o.get("l", 0.0)) <= Vehicle.BOAT or o.get("slip_end", false):
		return {}
	var k := hash([at, o.l])
	if _cut.k == k and Time.get_ticks_msec() < int(_cut.t):
		return _cut.v
	_cut = {"t": Time.get_ticks_msec() + 3000, "k": k, "v": _slip_rest()}
	return _cut.v


func _slip_rest() -> Dictionary:
	var l := float(o.l)
	var g := Fittings.slip_for(l)
	var sl := Slip.close(at, l * 0.5 + 4.0)
	if sl.is_empty() or Fittings.slip_of(float(sl.wide)) != g or not slipped():
		return {}
	var p := _slip_plan()
	var d: Vector3 = p.dir
	var last := Slip.tail((sl.top as Vector3) if (sl.top as Vector3).distance_to(p.at) < (sl.low as Vector3).distance_to(p.at) else sl.low as Vector3, d, g)
	if last == null:
		return {}
	var step := (Fittings.SLIPS[g].size as Vector3).x
	var end := last.xf.origin + d * step * 0.5
	var need := Fittings.deep_for(l)
	if Slip._deep(end) > need - 0.4:
		return {}
	var n := 0
	while Slip._deep(end + d * step * n) < need:
		n += 1
		if n * step > 110.0 + l:
			return {}  # воды здесь нет вовсе
	return {"at": end, "dir": d, "n": n, "done": 0, "last": last.id, "g": g}


## Место на земле у борта напротив этой точки. from - с какой стороны подходят.
func aside(p: Vector3, from: Vector3, more := 1.0) -> Vector3:
	var x := axis()
	var z := x.cross(Vector3.UP)
	var e := 1.0 if (from - at).dot(z) >= 0.0 else -1.0
	var out := Vector3.ZERO
	for k: float in [e, -e]:
		out = at + x * (p - at).dot(x) + z * k * (float(o.get("w", 1.5)) * 1.04 + more)
		out.y = G.world.top(out.x, out.z)
		if G.world.water_level(out.x, out.z) - out.y < 0.7:
			break  # с этой стороны не слишком глубоко
	return out


## Стоит ли точка внутри корпуса: там без дела не топчутся.
func inside(p: Vector3) -> bool:
	if at == Vector3.INF or keel() == null:
		return false
	var v := (p - at) * Vector3(1, 0, 1)
	return absf(v.dot(axis())) < float(o.l) * 0.5 + 0.6 and absf(v.dot(axis().cross(Vector3.UP))) < float(o.w) + 0.5


# --- план


## Киля ещё нет: считаем по будущему, чтобы знать, сколько леса готовить.
func _virtual() -> Yard.Ship:
	var y := Yard.Ship.new()
	y.rid = 1
	y.xf = Transform3D(Basis(nose, Vector3.UP, nose.cross(Vector3.UP)), at if at != Vector3.INF else Vector3.ZERO)
	var data := Yard.default_data({"id": "keel", "l": float(o.l)})
	data.hull = int(o.hull)
	data.rid = 1
	y.keel = Shipwright._piece("keel", y.xf, Vector3(float(o.l), Shaped.KEEL.x, Shaped.KEEL.y), data)
	return y


## Всё рядом с судном, что само о киле не знает.
func _loose(y: Yard.Ship) -> Array:
	var out := []
	var inv := y.xf.affine_inverse()
	for id in G.build.structure.near(at + Vector3(0, 2.0, 0), float(o.l) * 0.6 + 5.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.data.has("scaf") or int(p.data.get("keel", 0)) == y.rid or not (p.data.has("frame") or int(p.data.get("of", 0)) == y.rid or p.item in ["helm", "pump", "cannon", "ladder", "bed", "table", "chair", "chest"] or Lamps.has(p.item)):
			continue
		var q := inv * p.xf.origin
		if absf(q.x) < y.len() * 0.5 + 2.0 + maxf(0.0, q.y) * 0.45 and absf(q.z) < float(o.w) + 1.6 and q.y > -0.3:
			out.append(p)
	return out


func replan() -> void:
	if o.is_empty():
		return
	if _job:
		_again = true
		return
	_job = true
	_again = false
	_built.clear()
	Yard.touch()
	var y := ship()
	var real := y != null
	if real:
		Draft.fit(o, y)
	var rid := int(o.get("rid", 0))
	var d := Draft.new(y if real else _virtual(), o, _loose(y) if real else [])
	var full := o.duplicate(true)
	for st in Draft.STAGES:
		full.on[st] = true
	full.erase("off")
	var r := Draft.new(y if real else _virtual(), full, _loose(y) if real else [])
	var work_ := func() -> void:
		d.run()
		r.run()
		_done.call_deferred(d, r, real, rid)
	if now:
		d.run()
		if not brief:
			r.run()
		_done(d, r if not brief else d, real, rid)
	else:
		G.job(work_, true)
		Yard.touch()  # этот остов читает рабочий поток: себе главный соберёт другой


var now := false  # считать сразу, а не в рабочем потоке: так просят проверки
var brief := false  # и без прикидки по остальным этапам: проверкам так вдвое быстрее


var _old := false  # стройка из прежней записи: лесов в её очереди ещё не было


func _done(d: Draft, r: Draft, real: bool, rid: int) -> void:
	_job = false
	if o.is_empty():
		return
	if rid != int(o.get("rid", 0)):
		replan()
		return
	_last_draft = d
	rough = {}
	limits = r.limits
	ways = r.hatchways
	jams = r.jam
	_rough_draft = r
	for st: String in r.out:
		var need := {}
		for e: Dictionary in r.out[st]:
			for id: String in e.need:
				need[id] = int(need.get(id, 0)) + int(e.need[id])
		var drops := {}
		for e: Dictionary in r.out[st]:
			if e.op == "drop":
				var k: String = WHAT.get(e.form, Lang.low(Items.title(e.item)))
				drops[k] = int(drops.get(k, 0)) + 1
		if (r.rerig.masts as Dictionary).values().has(st):
			drops[WHAT.rig] = (r.rerig.masts as Dictionary).values().count(st)
		rough[st] = {"n": (r.out[st] as Array).size(), "need": need, "drop": drops.size(), "drops": drops}
		if st == "paint":
			var tone := {}
			for e: Dictionary in r.out[st]:
				tone[e.tone] = int(tone.get(e.tone, 0)) + 1
			for c: String in tone:
				need["paint_" + c] = ceili(float(tone[c]) / Paint.DROP)
	todo = {}
	have = {}
	spots.ribs = (d.out.get("ribs", []) as Array).map(func(e: Dictionary) -> float: return float(e.x))
	if real:
		if not d.holes().is_empty():
			o.holes = d.holes()
		have = d.have
		for st: String in d.out:
			todo[st] = (d.out[st] as Array).filter(func(e: Dictionary) -> bool: return not _flight.has(key(e)) and not _built.has(key(e)) and _picked(e))
		_rig_ops(true)
		if todo.has("helm") and G.build.rig.lines.any(func(p: Build.Piece) -> bool: return str(p.data.get("role", "")) == "steer" and p.xf.origin.distance_to(at) < float(o.l) * 0.7):
			todo.helm = (todo.helm as Array).filter(func(e: Dictionary) -> bool: return e.op != "steer")
		_count = _pieces()
	_roofs_t = 0
	_held.clear()
	if _old and not rough.is_empty():
		_old = false
		_call_woods()
	_verify()
	ver += 1
	if _again:
		replan()


var _last_draft: Draft = null
var _rough_draft: Draft = null


static func key(e: Dictionary) -> String:
	if e.op == "rig":
		return "rig:%d:%s" % [int(e.mast), e.name]
	if e.op in ["swap", "drop", "paint", "reclad", "unrig"]:
		return "%s:%d" % [e.op, int(e.id)]
	if e.op == "bring":
		return "bring:%s:%d" % [e.heap, int(e.i)]
	return "%s:%s:%d:%d:%d" % [e.op, e.item, roundi(float(e.x) * 12.0), roundi(float(e.y) * 12.0), roundi(float(e.z) * 12.0)]


func _pieces() -> int:
	var y := ship()
	return y.ribs.size() + y.skins.size() + y.decks.size() + y.inner.size() + y.trims.size() + y.bulks.size() + y.other.size() + y.masts.size() if y else -1


## Такелаж: что ещё можно сделать у стоящих мачт.
func _rig_ops(fresh := false) -> void:
	var y := ship()
	if y == null:
		return
	if G.build.rig.dirty:
		G.build.rig.refresh()
	for st in Draft.RIG:
		if not fresh or todo.has(st):
			todo[st] = (todo.get(st, []) as Array).filter(func(e: Dictionary) -> bool: return e.op == "guess")
		have[st] = 0
	todo.carve = (todo.get("carve", []) as Array).filter(func(e: Dictionary) -> bool: return e.op != "rig")
	for p in y.masts:
		if p.item != "mast" or p.data.get("step", "") == "bow":
			continue
		for e: Dictionary in Rigging.all(p):
			var st: String = {"net": "shrouds", "back": "shrouds", "stay": "stays", "yard": "yards", "boom": "yards", "sail": "sails", "gaff": "sails", "jib": "sails", "run": "ropes", "nest": "nest", "flag": "carve"}[e.k]
			if e.k in ["yard", "sail"] and not o.square or e.k in ["boom", "gaff"] and not o.boom or e.k == "jib" and not o.jibs:
				continue
			if e.done:
				have[st] = int(have.get(st, 0)) + 1
				continue
			if e.k == "net" and str(e.get("no", "")) != "":
				continue
			var xf: Transform3D = e.get("xf", p.xf)
			var c := y.xf.affine_inverse() * xf.origin
			var r := {"op": "rig", "st": st, "item": e.k if e.k in ["yard", "boom"] else "rope", "kind": e.k, "name": e.name, "mast": Rig.rid_of(p), "xf": xf, "size": e.get("size", Vector3.ONE), "data": {}, "need": e.need, "ph": 0, "wait": str(e.get("no", "")) != "", "x": c.x, "y": c.y, "z": c.z}
			for by: String in ["aft", "fore"]:
				# Снасти сняли, чтобы поднять борт: тем же приказом и вернут, уже по новой высоте.
				var q: Dictionary = (o.get("redo", {}) as Dictionary).get(by, {})
				if (q.get("kinds", {}) as Dictionary).has(e.k) and (e.k == "flag" or (q.mast as Dictionary).has(str(Rig.rid_of(p)))):
					r.st = by
					r.ph = 7
			if not _flight.has(key(r)):
				(todo.get_or_add(r.st, []) as Array).append(r)
	if fresh:
		_strike_ops()


## Снасти, которым мешает новая высота борта: их снимают раньше, чем тронут шпангоуты.
func _strike_ops() -> void:
	if _last_draft == null:
		return
	var by := {}  # номер детали в такелаже -> этап
	var list := []
	for id: int in _last_draft.rerig.masts:
		var p: Build.Piece = G.build.parts.get(id)
		if p:
			by[Rig.rid_of(p)] = _last_draft.rerig.masts[id]
	for p: Build.Piece in G.build.rig.spars:
		if by.has(int(p.data.get("mast", -1))):
			by[Rig.rid_of(p)] = by[int(p.data.mast)]
			list.append([p, by[int(p.data.mast)]])
	for id: int in _last_draft.rerig.ribs:
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("rid"):
			by[int(p.data.rid)] = _last_draft.rerig.ribs[id]
	for p: Build.Piece in G.build.rig.lines:
		if p.data.has("stay") or not p.data.has("a") or not p.data.has("b"):
			continue
		for e: Array in [p.data.a, p.data.b]:
			if by.has(int(e[0])):
				list.append([p, by[int(e[0])]])
				break
	var inv := ship().xf.affine_inverse()
	for q: Array in list:
		var p: Build.Piece = q[0]
		var c := inv * p.xf.origin
		var e := {"op": "unrig", "st": q[1], "id": p.id, "item": p.item, "form": "rig", "xf": p.xf, "size": p.size, "data": {}, "need": {}, "ph": -2, "x": c.x, "y": c.y, "z": c.z}
		if not _flight.has(key(e)):
			(todo.get_or_add(q[1], []) as Array).push_front(e)


## Какой мачте служит эта снасть: номер мачты или -1.
func _mast_of(p: Build.Piece) -> int:
	if p.data.has("mast"):
		return int(p.data.mast)
	for e: Array in [p.data.get("a", [-1]), p.data.get("b", [-1])]:
		for k: Build.Piece in G.build.rig.spars:
			if Rig.rid_of(k) == int(e[0]):
				return int(k.data.get("mast", -1))
		for k: Build.Piece in ship().masts:
			if k.item == "mast" and Rig.rid_of(k) == int(e[0]):
				return int(e[0])
	return -1


## Запомнить, что сняли ради бака или юта: этим же приказом вернут.
func _owe(st: String, what: String, mast := -1) -> void:
	if not st in ["aft", "fore"]:
		return
	var q: Dictionary = (o.get_or_add("redo", {}) as Dictionary).get_or_add(st, {})
	if mast < 0:
		q[what] = true
		return
	(q.get_or_add("kinds", {}) as Dictionary)[what] = true
	(q.get_or_add("mast", {}) as Dictionary)[str(mast)] = true


## Чего на судне больше не осталось - тот этап закончен.
func _verify() -> void:
	for st: String in line.duplicate():
		if not done(st):
			_empty.erase(st)
			continue
		_empty[st] = int(_empty.get(st, 0)) + 1
		if int(_empty[st]) >= 1:
			_finished(st)


## Осталось ли в этапе хоть что-то: детали или то, что сейчас в руках.
func left(st: String) -> int:
	var n := (todo.get(st, []) as Array).filter(func(e: Dictionary) -> bool: return e.op != "guess" and int(e.get("id", 0)) >= 0).size()
	for k: String in _flight:
		n += 1 if _flight[k].st == st else 0
	return n


func done(st: String) -> bool:
	match st:
		"slip":
			return slipped() and not s.site.has("slip") and short_slip().is_empty()
		"keel":
			return ship() != null
		"launch", "scaf":
			return false  # о лесах скажет Scaffold, когда поставит последнюю жердь
	if ship() == null or not todo.has(st) or left(st) > 0:
		return false
	if (o.get("off", {}) as Dictionary).has(st):
		return true
	if Draft.why(st, ship(), o) != "":
		return false
	return int(have.get(st, 0)) > 0 or on_empty(st)


## Этап, в котором для этого судна делать нечего.
func on_empty(st: String) -> bool:
	return (o.on as Dictionary).has(st) and (todo.get(st, []) as Array).is_empty()


func _finished(st: String) -> void:
	line.erase(st)
	_empty.erase(st)
	ver += 1
	var off: Dictionary = o.get("off", {})
	if off.has(st):
		var again: bool = off[st]
		off.erase(st)
		(o.get("redo", {}) as Dictionary).erase(st)
		o.sew = (o.get("sew", []) as Array).filter(func(q: Array) -> bool: return q[0] != st)
		G.say(Lang.t("%s: разобрано, %s") % [s.word(), Lang.low(Draft.NAME[st])], "ok")
		if again:
			want(st, true, false)  # люди уже здесь, а кого послали на другое дело, того не зовут
		else:
			replan()
		return
	(o.get("re", {}) as Dictionary).erase(st)
	(o.get("yes", {}) as Dictionary).erase(st)
	(o.get("redo", {}) as Dictionary).erase(st)
	o.sew = (o.get("sew", []) as Array).filter(func(q: Array) -> bool: return q[0] != st)
	if st == "tower":
		o.towers = (o.towers as Array).filter(func(q: Dictionary) -> bool: return not q.get("off", false))
	if (o.get("some", {}) as Dictionary).erase(st):
		replan()  # остальные места свободны и ждут своего приказа
	var next := follow(st)
	G.say(Lang.t("%s: %s - готово") % [s.word(), Lang.low(Draft.NAME[st])] + (Lang.t(". Дальше по приказу: %s") % Lang.low(Draft.NAME[line[0]]) if not line.is_empty() else Lang.t(". Можно начинать: %s. Ждём приказа") % Lang.low(Draft.NAME[next]) if next != "" else Lang.t(". Ждём приказа")), "ok")
	if st in ["deck", "fore", "aft"] and wooded() and (o.on as Dictionary).has("scaf") and not "scaf" in line and not line.is_empty() and _woods():
		_grow = true
		_regrow()
	if line.is_empty():
		_rest()


var _grow_t := 0
var _grow := false  # палуба легла: посмотреть, не довести ли до неё леса


## Палуба легла, борт подрос: леса доводят до неё сходнями и доверху.
func _regrow() -> void:
	var y := ship()
	if y == null or "scaf" in line or line.is_empty():
		_grow = false
		return
	var d: Variant = Scaffold.plan(y, woods_opt(), soon(y)) if now else Scaffold.ask(y, woods_opt(), soon(y))
	if d == null:
		return  # чертёж ещё считают
	_grow = false
	if not (d.parts as Array).is_empty():
		line.push_front("scaf")
		ver += 1


## Что по порядку следующее и уже возможно. Только совет: сами люди без приказа за это не берутся.
func follow(st: String) -> String:
	for k in Draft.STAGES.slice(Draft.STAGES.find(st) + 1):
		if (k == "scaf" and wooded() and int(state(k).left) > 0 or not k in o.get("none", [])) and not (o.get("skip", {}) as Dictionary).has(k) and not done(k) and (Draft.why(k, ship(), o) if k != "launch" else _why_launch()) == "":
			return k
	return ""


## Приказанное сделано: люди отходят от стапеля и ждут.
func _rest() -> void:
	var then := s._after()
	for m: Dictionary in s.mates:
		if m.job in CRAFT and m.job != "timber":
			m.job = then
			m.post = G.arr(_off(s.depot, 1.5 + float(s.mates.find(m) % 5) * 0.8))


# --- состояние для страницы


## {done, left, need: {вещь: сколько ещё}, going, wait - чего ждёт, skip, lack}.
func state(st: String) -> Dictionary:
	var q := {"done": int(have.get(st, 0)), "left": 0, "need": {}, "going": st in line, "wait": "", "skip": (o.get("skip", {}) as Dictionary).has(st), "lack": lack.get(st, "")}
	if o.is_empty():
		return q
	match st:
		"slip":
			var plan: Dictionary = s.site.get("slip", {})
			q.done = (Slip.close(at, float(o.l) * 0.5 + 4.0).get("ids", []) as Array).size() if slipped() else 0
			q.left = int(plan.n) - int(plan.done) if not plan.is_empty() else int(short_slip().get("n", 0)) if q.done or at == Vector3.INF else int(_slip_plan().n)
			if int(q.left) == 0 and not q.done:
				# Место ещё не выбрано: прикидка по длине.
				q.need = {"log": ceili((float(o.l) * 1.45 + 16.0) / float((Fittings.SLIPS[Fittings.slip_for(float(o.l))].size as Vector3).x)) * int(Fittings.SLIPS[Fittings.slip_for(float(o.l))].logs)}
				return q
			q.need = {"log": int(q.left) * int(Fittings.SLIPS[int(plan.get("g", Fittings.slip_for(float(o.l))))].logs)}
			return q
		"keel":
			q.done = 1 if ship() else 0
			q.left = 1 - int(q.done)
			q.need = {"log": _keel_logs()} if q.left else {}
			return q
		"launch":
			q.left = 1
			q.wait = _why_launch()
			return q
		"scaf":
			q.merge(Scaffold.state(s, frame()), true)
			return q
	q.wait = _why(st)
	if (o.on as Dictionary).has(st) and todo.has(st) or st in ["ribs", "skin", "deck"] and todo.has(st):
		q.left = left(st)
		for e: Dictionary in todo[st]:
			if e.op == "guess" and int(q.left) == 0:
				q.left = (todo[st] as Array).size()
			for id: String in e.need:
				q.need[id] = int(q.need.get(id, 0)) + int(e.need[id])
		if st == "paint":
			q.need = (rough.get("paint", {"need": {}}) as Dictionary).need
	elif rough.has(st):
		q.left = int(rough[st].n)
		q.need = rough[st].need
	return q


var _need := {}  # этап -> [до какого времени верно, сколько чего ему ещё нужно]


## Сколько материала этапу ещё нужно: тем, кто готовит запас. Каждый перебирал для этого все детали судна, хотя за секунду там меняется две-три.
func _needs(st: String) -> Dictionary:
	var was: Array = _need.get(st, [])
	if was.is_empty() or Time.get_ticks_msec() > int(was[0]) or now:
		was = [Time.get_ticks_msec() + 1500, state(st).need]
		_need[st] = was
	return was[1]


## Чего не хватает этапу или что ему мешает. Пусто - можно работать.
func _why(st: String) -> String:
	if old_woods():
		return Lang.t("на стапеле стоят леса прежнего судна: вели их разобрать")
	if st == "skin" and line.any(func(k: String) -> bool: return k in INSIDE and not done(k) and not lack.has(k) and not (asks() and _held.has(k))):
		return Lang.t("сначала балки, палубы и переборки")
	if st in AFTER_SKIN and "skin" in line and not done("skin") and not lack.has("skin") and not (asks() and _held.has("skin")):
		return Lang.t("сначала обшивка борта")
	var w := Draft.why(st, ship(), o)
	return w if w != "" or not jams.has(st) else Lang.t("мешает: %s") % ", ".join(_jam(st))


var _olds := {"t": 0, "v": false}


## Стоят ли на месте этого судна чужие леса: прежнее спустили, а разобрать их не велели. Новые поверх старых не встанут.
func old_woods() -> bool:
	var now := Time.get_ticks_msec()
	if at == Vector3.INF or now < int(_olds.t):
		return at != Vector3.INF and bool(_olds.v)
	var y := frame()
	var mine := [int(o.get("rid", 0)), int(o.get("soon", 0)), y.rid if y else 0]
	var x := axis()
	var z := x.cross(Vector3.UP)
	var l := float(o.get("l", 9.0))
	_olds = {"t": now + 1500, "v": Scaffold.standing(0, at, l).any(func(p: Build.Piece) -> bool:
		var d := p.xf.origin - at
		return not int(p.data.scaf) in mine and absf(d.dot(x)) < l * 0.5 + 1.5 and absf(d.dot(z)) < float(o.get("w", 1.5)) + Scaffold.SWEEP)}
	return _olds.v


## Помехи без повторов: «пушка у лишнего люка, 3».
func _jam(st: String) -> Array[String]:
	var n := {}
	for k: String in jams.get(st, []):
		n[k] = int(n.get(k, 0)) + 1
	var out: Array[String] = []
	for k: String in n:
		out.append(k if int(n[k]) == 1 else "%s, %d" % [k, int(n[k])])
	return out


## Во что этап обойдётся людям: {men - сколько нужно самое малое, min - минут игры нынешней артелью}.
func toil(st: String) -> Dictionary:
	var q := state(st)
	var t := 0.0
	for id: String in q.need:
		t += maxf(0.0, int(q.need[id]) - s.count(id)) * float(TOIL.get(id, 6.0))
	var heavy := st in ["keel", "slip"]
	for e: Dictionary in (todo.get(st, []) as Array) if (o.on as Dictionary).has(st) else []:
		heavy = heavy or Joinery.heavy(e)
	heavy = heavy or st in ["ribs", "masts", "sprit"] or st in ["aft", "fore"] and int((q.need as Dictionary).get("log", 0)) > 0
	t += int(q.left) * (40.0 if heavy and st != "aft" and st != "fore" else 5.0)
	return {"men": 2 if heavy else 1, "min": maxi(1, ceili(t / maxf(1.0, men() if men() > 0 else s.mates.size()) / 60.0))}


## Чем заняты у стапеля и киля прямо сейчас: кладут или копят лес. Пусто - этап не в очереди.
func doing(st: String) -> String:
	if not st in line or o.is_empty():
		return ""
	var need := _keel_logs()
	if st == "slip":
		var p: Dictionary = s.site.get("slip", {})
		need = int(Fittings.SLIPS[int(p.get("g", Fittings.slip_for(float(o.l))))].logs)
		if p.get("busy", false):
			return Lang.t("Сейчас кладут секцию")
	elif "slip" in line or s.site.has("slip"):
		return Lang.t("Киль ляжет, когда стапель дотянут до воды")
	elif shop and shop.jobs.any(func(j: Dictionary) -> bool: return j.op.item == "keel"):
		return Lang.t("Киль тешут на месте")
	if s.count("log") >= need:
		return ""
	return (Lang.t("Копят лес на следующую секцию: брёвен %d из %d, лес рубят: %d чел.") if st == "slip" else Lang.t("Копят лес на киль: брёвен %d из %d, лес рубят: %d чел.")) % [s.count("log"), need, _on("log")]


func _keel_logs() -> int:
	return ceili((float(o.l) - 4.0) / 3.0) + 1


## Сколько брёвен стоит эта вещь, если делать её с нуля.
static func in_logs(id: String) -> float:
	match id:
		"log", "beam":
			return 1.0
		"plank", "firewood":
			return 1.0 / 6.0
		"stick":
			return 1.0 / 12.0
		"wedge":
			return 1.0 / 72.0
	return 0.0


## Лес на судно: {need, have} в брёвнах. Считаются этапы из очереди, а пока её нет - всё, что есть у образца.
func timber() -> Dictionary:
	var need := 0.0
	for st in Draft.STAGES:
		if done(st) or not (st in line if not line.is_empty() else not st in o.get("none", []) or st == "scaf" and wooded()):
			continue
		var q := state(st)
		if q.skip:
			continue
		for id: String in q.need:
			need += in_logs(id) * float(q.need[id])
	var got := 0.0
	for id: String in ["log", "beam", "plank", "firewood", "stick", "wedge"]:
		got += in_logs(id) * s.count(id)
	for r: Dictionary in ready:
		got += float(r.logs)
	return {"need": ceili(need), "have": int(got)}


# --- работа: кому что делать


var _kept := {}  # материал, который копят для раннего этапа: пока выбирают дело, поздние этапы его не тратят


## Не хватает ли материала: название первой вещи. Пусто - всего вдоволь.
func _short(need: Dictionary) -> String:
	for id: String in need:
		if s.count(id) - int(_kept.get(id, 0)) < int(need[id]):
			return id
	return ""


## Добудут ли это сами.
func can_make(id: String, deep := 0) -> bool:
	if id in ["log", "stone", "fiber", "food", "bone", "fat", "hide", "meat"] or Squad.DIRT.has(id) or s.count(id) > 0 and deep > 0:
		return true
	if deep > 4:
		return false
	var r := s.recipe(id)
	return not r.is_empty() and (r[0] as Dictionary).keys().all(func(k: String) -> bool: return can_make(k, deep + 1))


func work(q: Person) -> Array:
	_kept.clear()
	if q.brain is Mate:
		(q.brain as Mate).m.get = ""  # прежнюю добычу он уже принёс: не числится, что всё ещё несёт
	var r := _work(q)
	_kept.clear()
	for k: String in _flight:
		if _flight[k].get("who", 0) == -1:
			_flight[k].who = q.get_instance_id()
	if r.is_empty():
		_refused = true
	return r


func _work(q: Person) -> Array:
	if o.is_empty() or host_far():
		return []
	if at != Vector3.INF and shop == null and G.folk.is_inside_tree():
		shop = Joinery.new()
		shop.yard = self
		G.folk.add_child(shop)
		shop.settle(clampi(ceili(men() / 3.0), 1, 3))
	var own := s.agenda.stage_work(q)  # закреплён за этапом или помогает тому, кто на нём: сперва это
	if not own.is_empty():
		return own
	var joined := _join(q)
	if not joined.is_empty():
		return joined
	if stands():
		return []  # и впрок не запасают: чем кончится стройка, ещё не решено
	var y := ship()
	var stuck := ""
	var stores := _keep_up(q)
	if not stores.is_empty():
		return stores
	var way := _stack(q)
	if not way.is_empty():
		return way
	# Леса ставят не всей артелью: пока борт растёт, половина шьёт то, до чего уже достают. Нечего шить - и они идут помогать с лесами.
	# Мачты и реи ждут: пока лесов нет, стоит вся обшивка.
	var turn := line.duplicate()
	if "scaf" in line and line.size() > 1 and _busy_at("scaf") >= ceili(men() * 0.5):
		turn.erase("scaf")
		var i := 0
		for k in turn.size():
			if turn[k] in ["slip", "keel", "ribs", "ballast", "hold", "skin"] or turn[k] in INSIDE:
				i = k + 1
		turn.insert(i, "scaf")
	for st: String in turn:
		if done(st):
			replan.call_deferred()
			continue
		if st == "slip":
			var r := _slip(q)
			if not r.is_empty():
				return _on_part(q, st, r)
			continue
		if st != "launch" and old_woods():
			stuck = _why(st) if stuck == "" else stuck
			continue
		if st == "keel":
			if "slip" in line or s.site.has("slip"):
				continue  # киль кладут на готовые полозья
			var r := _lay(q)
			if not r.is_empty():
				return _on_part(q, st, r)
			continue
		var why := _why_launch() if st == "launch" else "" if st == "scaf" and frame() else _why(st)
		if why != "":
			stuck = why if stuck == "" else stuck
			continue
		if st == "scaf":
			var r := Scaffold.stage(s, q)
			if not r.is_empty():
				return _on_part(q, st, r)
			continue
		if st == "launch":
			if line[0] != "launch" and line.any(func(k: String) -> bool: return k != "launch" and not lack.has(k)):
				continue  # спускают, когда всё остальное сделано
			return _clear_way(q) if not Scaffold.blocking(y).is_empty() or s.scaf.has("only") else _push_off(q)
		var r := _stage(q, st)
		if not r.is_empty():
			return _on_part(q, st, r)
	var blank := _hew_ahead(q)
	if not blank.is_empty():
		return _on_part(q, "ribs", blank)
	var ahead := _ahead(q)
	if not ahead.is_empty():
		return ahead
	if inside(q.global_position):
		return [{"go": s._by_depot(q), "r": 1.6, "do": "drop", "t": 0.2, "carry": "", "fn": Callable()}]
	return []


## За каким этапом человек: так видно, сколько рук у лесов, а сколько у борта.
func _on_part(q: Person, st: String, steps: Array) -> Array:
	if q.brain is Mate:
		(q.brain as Mate).m.part = st
	return steps


func _busy_at(st: String) -> int:
	return s.mates.filter(func(m: Dictionary) -> bool: return m.get("part", "") == st and m.job == "ship" and s.person(m) != null and not s.person(m)._steps.is_empty()).size()


## Киль ещё тешут, а козлы свободны: шпангоуты к нему готовят заранее.
func _hew_ahead(q: Person) -> Array:
	if shop == null or ship() != null or not "ribs" in line or shop.free_bench().is_empty():
		return []
	var e := _ahead_op("rib")
	if e.is_empty():
		return []
	return _hew_blank(q, e) if _short(e.need) == "" else _supply(q, "log")


## Треть людей держит запас: без этого вся артель разом встаёт без бревна или доски.
func _keep_up(q: Person) -> Array:
	var n := men()
	if n < 3 or line.is_empty() or line[0] == "launch" or line[0] in ["slip", "keel"] and ship() == null:
		return []
	var share := maxi(1, roundi(n * 0.34))
	var need := {"log": 0, "plank": 0, "stick": 0}
	for st: String in _live():
		var w := _needs(st)
		for id: String in need:
			need[id] = int(need[id]) + int(w.get(id, 0))
	var logs := int(need.log) + ceili(maxf(0.0, int(need.plank) - s.count("plank")) / 8.0) + ceili(maxf(0.0, int(need.stick) - s.count("stick")) / 12.0)
	for id: String in ["plank", "log"]:
		var want := mini(int(need.plank), n * 6) if id == "plank" else mini(logs, n + 4)
		if s.count(id) + _coming(id) < want and _on(id) < share and (id == "log" or s.count("log") > 0):
			var r := _supply(q, id)
			if not r.is_empty():
				return r
	return _ropes(q, n)


## Верёвку на ванты и снасти вьют заранее, пока шьют борт: на леса ушёл почти весь запас, и готовое судно часами стояло без такелажа.
func _ropes(q: Person, n: int) -> Array:
	if line.is_empty() or line[0] in AFTER_SKIN:
		return []
	var need := 0
	for st: String in AFTER_SKIN:
		if st in line and not lack.has(st):
			need += int(_needs(st).get("rope", 0))
	if s.count("rope") + _coming("rope") >= mini(need, 80) or _on("rope") + _on("fiber") >= maxi(1, roundi(n * 0.15)):
		return []
	return _supply(q, "rope")


## Сколько людей сейчас заняты этим сырьём.
func _on(id: String) -> int:
	return s.mates.filter(func(m: Dictionary) -> bool: return m.get("get", "") == id and s.person(m) != null and not s.person(m)._steps.is_empty()).size()


func host_far() -> bool:
	return at != Vector3.INF and G.flat(at).distance_to(G.flat(G.player.global_position)) > NEAR + 60.0


## Очередная деталь этапа или материал к ней.
func _stage(q: Person, st: String) -> Array:
	if asks() and _held.has(st):
		return []  # ждёт, что игрок решит о лесах
	var list: Array = todo.get(st, [])
	var ph := 99
	for e: Dictionary in list:
		if e.op != "guess" and int(e.get("id", 0)) >= 0:
			ph = mini(ph, int(e.ph))
	for k: String in _flight:
		if _flight[k].st == st:
			ph = mini(ph, int(_flight[k].ph))
	var first := {}
	var woods := "scaf" in line and not (o.get("off", {}) as Dictionary).has("scaf")
	var y := ship()
	var open := -1  # можно ли уже попасть внутрь корпуса
	var jam := false
	var bare := false  # есть то, до чего без лесов не достать
	var looked := 0
	for e: Dictionary in list:
		if e.op == "guess" or int(e.ph) != ph or e.get("wait", false) or int(e.get("id", 0)) < 0:
			continue
		var miss := _short(_price(e))
		if Inboard.behind(y, e):
			# Борт обшит: к этой детали идут внутрь, через борт, а не сквозь него.
			if not woods and _needs_woods(y, e):
				bare = true
				continue
			if Inboard.blocks(y, e):
				jam = true
				continue
			if open < 0:
				open = int(Inboard.entered(y))
			if open == 0:
				var r := _ladder(q)
				if not r.is_empty():
					return r
				if woods or _rigs() or _hop_no < 4:
					continue  # леса ещё не доросли до кромки или лестницу уже ставят
			elif miss == "":
				# Встать рядом пока не на что - сперва кладут соседнее.
				var now_ := Time.get_ticks_msec()
				if int(e.get("rest", 0)) > now_ or looked > 1:
					continue
				looked += 1
				e.st_ = Inboard.stand(y, (e.xf as Transform3D).origin, Vector3.INF, int(e.get("nope", 0)) > 1)
				if (e.st_ as Dictionary).is_empty() and int(e.get("nope", 0)) < 4:
					e.nope = int(e.get("nope", 0)) + 1
					e.rest = now_ + 4000
					continue
		elif woods and _too_high(e):
			continue
		if not woods and _needs_woods(y, e):
			bare = true
			continue
		if miss == "":
			if Joinery.heavy(e):
				var r := _hew(q, e)
				if not r.is_empty():
					return r
				if first.is_empty():
					first = {}
				continue
			return _guns(q, e, list) if e.item == "cannon" else _fix(q, e, list)
		if not can_make(miss):
			if not lack.has(st) or lack[st] != miss:
				lack[st] = miss
				ver += 1
				if not _said.has(miss):
					_said[miss] = true
					G.say(Lang.t("%s: %s ждёт, самим не добыть: %s. Принеси") % [s.word(), Lang.low(Draft.NAME[st]), Lang.low(Items.title(miss))], "bad")
			continue
		if first.is_empty():
			first = {"id": miss, "need": _price(e)}
	if first.is_empty() and bare and _bare.get("wait", false):
		return []
	if first.is_empty() and bare:
		_ask(st)  # всё, до чего доставали, сделано или в работе
		return []
	if first.is_empty():
		# Остались доски, на которых стоит лестница: её убирают и ставят на готовый настил.
		return _ladder(q, true) if jam and not _flight.values().any(func(f: Dictionary) -> bool: return f.st == st) else []
	# Чего не хватает - несут, но не всей артелью за одной верёвкой.
	var want := 0
	var n := 0
	for e: Dictionary in list:
		if e.op != "guess" and int(e.ph) == ph and not e.get("wait", false):
			want += int(_price(e).get(first.id, 0))
			n += 1
			if n >= 14:
				break
	if s.count(first.id) - int(_kept.get(first.id, 0)) + _coming(first.id) < want:
		return _supply(q, first.id)
	# Ванты ждут десятка верёвок разом, а реям и снастям хватает одной: те забирали каждую, и на ванты не набиралось.
	_kept[first.id] = int(_kept.get(first.id, 0)) + int((first.need as Dictionary)[first.id])
	return []


var _held := {}  # этапы, где осталось только то, до чего без лесов не достать
var _bare := {"k": -1, "v": false}


## Нужны ли этой детали леса, которых нет: она выше, чем достают, или за обшитым бортом, а хода внутрь нет. Судну, которому леса ни к чему,
## низкому, хватает приставной лестницы.
func _needs_woods(y: Yard.Ship, e: Dictionary) -> bool:
	if y == null or y.len() <= Vehicle.BOAT or Joinery.heavy(e) or e.op in ["bring", "steer", "boat", "canvas", "rig", "unrig"]:
		return false
	if Inboard.behind(y, e):
		if Inboard.entered(y) or not line.any(func(k: String) -> bool: return k == "skin" or k in INSIDE):
			return false  # корпус готов, внутри осталась мелочь: туда ходят по приставной лестнице
	elif str(e.get("st", "")) != "skin" and not str(e.get("st", "")) in INSIDE:
		return false  # ради отделки лесов вокруг готового судна не ставят
	else:
		var st := Inboard._station(y, float(e.x))
		if float(e.y) > Inboard.brim(st) + 1.5 or not _too_high(e):
			return false  # на мачтах работают с вант, а до прочего дотягиваются
	# Поставлены ли уже все леса, какие тут бывают: помнят, пока не прибавилось ни жерди, ни шпангоута.
	if Time.get_ticks_msec() > int(_bare.get("t", 0)):
		_bare.t = Time.get_ticks_msec() + 2000
		var k := hash([y.rid, y.ribs.size(), Scaffold.standing(y.rid, y.xf.origin, y.len()).size()])
		if int(_bare.k) != k:
			var d: Variant = Scaffold.plan(y, {"own": true}, soon(y)) if now else Scaffold.ask(y, {"own": true}, soon(y))
			if d == null:
				_bare.merge({"wait": true, "t": Time.get_ticks_msec() + 200}, true)
			else:
				_bare.merge({"k": k, "v": d.bad == "" and (d.parts as Array).size() > 12, "wait": false}, true)
	return _bare.v or _bare.get("wait", false)  # чертёж ещё считают: пока не знают, за эту деталь не берутся


## Дальше без лесов не построить. Не отказывался от них игрок - ставят сами, отказался - говорят один раз и ждут, что он решит.
func _ask(st: String) -> void:
	_held[st] = true
	var opt := woods_opt()
	if wooded() and int(opt.get("sides", 0)) == 0 and int(opt.get("tiers", 0)) == 0:
		if int(_bare.get("tried", -1)) == int(_bare.k):
			_bare.v = false  # всё, что можно, уже стоит: дальше дотягиваются как есть
		elif not "scaf" in line:
			_bare.tried = _bare.k
			_queue_woods()
			ver += 1
		return
	if o.has("ask"):
		return
	o.ask = st
	ver += 1
	G.say("%s: %s" % [s.word(), Lang.low(ask_text())], "bad")


## Этапы, где сейчас есть что делать: остановленный в ожидании лесов материала не копит.
func _live() -> Array:
	return line if not asks() else line.filter(func(st: String) -> bool: return not _held.has(st))


func _unask() -> void:
	o.erase("ask")
	_held.clear()


## Ждёт ли стройка ответа игрока: «Продолжить с лесами» или «Отменить стройку».
func asks() -> bool:
	return o.has("ask")


## Стоит ли из-за этого вся стройка: этапов, где есть что делать, не осталось. Людей она тогда не держит, они берутся за другие приказы.
func stands() -> bool:
	return asks() and _live().all(func(st: String) -> bool: return st == "launch" or lack.has(st) or st != "slip" and st != "keel" and _why(st) != "")


func ask_text() -> String:
	return Lang.t("Без лесов дальше строить нельзя: с земли не достать и внутрь не войти")


## Ответ: ставить леса и строить дальше.
func with_woods() -> String:
	_unask()
	(o.get("skip", {}) as Dictionary).erase("scaf")
	o.erase("bare")
	o.erase("scaf")  # с обоих бортов и доверху: меньшего как раз и не хватило
	s.scaf = {}
	if not "scaf" in line:
		_queue_woods()
	hands("ship")
	replan()
	ver += 1
	return Lang.t("%s: ставим леса и строим дальше") % s.word()


## Ответ: стройку бросить. Недострой и леса остаются стоять, люди свободны. Достроить можно потом, обычным приказом.
func quit() -> String:
	_unask()
	for st: String in line.duplicate():
		cancel(st)
	o.erase("bare")
	_rest()
	for m: Dictionary in s.mates:
		m.erase("lull")
	halt = false
	ver += 1
	return Lang.t("%s: стройку бросаем. Что построено, стоит, пока не велишь разобрать") % s.word()


var hop := {}  # кто сейчас ставит или убирает лестницу через борт: {q, need}
var _hop_at := 0
var _hop_no := 0  # сколько раз подряд её некуда было поставить


func _rigs() -> bool:
	if not hop.is_empty() and (not is_instance_valid(hop.q) or (hop.q as Person)._steps.is_empty()):
		hop = {}
	return not hop.is_empty()


## Лестница через борт: поставить, а off - убрать, если она мешает последним доскам.
func _ladder(q: Person, off := false) -> Array:
	if _rigs() or Time.get_ticks_msec() < _hop_at or not q.brain is Mate:
		return []
	_hop_at = Time.get_ticks_msec() + 2000
	if not off:
		var r := Inboard.rig(self, q)
		_hop_no = _hop_no + 1 if r.is_empty() else 0
		return r
	if s.mates.any(func(m: Dictionary) -> bool: return s.person(m) != null and (s.person(m).brain as Mate).high.has("in")):
		return []  # внутри ещё люди
	for p in Inboard.ladders(ship()):
		if p.data.k == "hop":
			return Inboard.unrig(self, q, p)
	return []


var _roofs := {}  # борт и метр вдоль киля -> докуда там сейчас достают
var _roofs_t := 0


## Леса ещё растут, а до этого места пока не достать ни с земли, ни с готового яруса: подождёт. Тяжёлое поднимают с земли вдвоём.
func _too_high(e: Dictionary) -> bool:
	if Joinery.heavy(e) or e.op in ["bring", "steer", "boat", "canvas"]:
		return false
	if Time.get_ticks_msec() > _roofs_t:
		_roofs_t = Time.get_ticks_msec() + 900
		_roofs.clear()
	var c := (e.xf as Transform3D).origin
	var k := Vector2i(roundi(float(e.x)), 1 if float(e.z) >= 0.0 else -1)
	if not _roofs.has(k):
		_roofs[k] = Scaffold.reach(ship(), c)
	return c.y > float(_roofs[k])


func _price(e: Dictionary) -> Dictionary:
	if e.op == "paint" or e.op == "canvas":
		return {} if int(pot.get(e.tone, 0)) > 0 else {"paint_" + str(e.tone): 1}
	if e.op == "add" and Joinery.heavy(e) and _blank(e) >= 0:
		return {}
	if e.op == "add" and e.need.size() > 1 and s.count(e.item) > 0 and not e.item in ["plank", "beam"]:
		return {e.item: 1}  # вещь уже готова: принёс игрок
	return e.need


## Сколько этого уже несут или делают.
func _coming(id: String) -> int:
	var n := 0
	for m: Dictionary in s.mates:
		if m.get("get", "") == id:
			var p := s.person(m)
			if p and not p._steps.is_empty():
				n += int(YIELD.get(id, 1))
	return n


func _supply(q: Person, id: String) -> Array:
	if int(_kept.get("log", 0)) > 0 and s.count("log") <= int(_kept.log) and not s.recipe(id).is_empty() and (s.recipe(id)[0] as Dictionary).has("log"):
		id = "log"  # брёвна отложены полозьям и килю: на доски рубят ещё
	if not _kept.is_empty() and s.count(id) < 1:
		var from := s.recipe(id)
		for k: String in from[0] if not from.is_empty() else {}:
			if _kept.has(k) and s.count(k) - int(_kept[k]) < int(from[0][k]):
				id = k  # парусину ткут с верёвкой, а она отложена: делают ещё верёвку
				break
	var r := _obtain(q, id)
	(q.brain as Mate).m.get = id if not r.is_empty() else ""
	return r


func _obtain(q: Person, id: String) -> Array:
	match id:
		"log":
			return s._logs(q)
		"plank":
			if s.count("log") < 1:
				var near := s._fetch(q, "plank")
				return near if not near.is_empty() else s._logs(q)
			return _saw(q)
		"bone", "fat", "hide", "meat":
			return _hunt(q, id)
	return s._craft(q, id)


## Бревно со штабеля - на козлы, пилят, доски - в запас.
func _saw(q: Person) -> Array:
	var near := s._fetch(q, "plank")
	if not near.is_empty():
		return near
	if shop == null or shop.free_saw() < 0 or not s.spend({"log": 1}):
		return s._craft(q, "plank")
	var i := shop.free_saw()
	shop.hold_saw(i, true)
	var due := {"log": 1}
	var back := func() -> void:
		s.add("log", 1)
		if is_instance_valid(shop):
			shop.hold_saw(i, false)
	var by := shop.saw_at(i)
	return [{"go": s._by_depot(q), "r": 1.6, "do": "lift", "t": 0.5, "face": s.depot, "carry": "", "undo": back, "due": due, "fn": Callable()},
		{"go": by, "r": 1.0, "do": "drop", "t": 0.5, "face": shop.saw_face(i), "carry": "log", "undo": back, "due": due, "fn": func() -> void:
			if is_instance_valid(shop):
				shop.saw(i, true)},
		{"go": Vector3.INF, "r": 1.0, "do": "saw", "t": 5.6, "face": shop.saw_face(i), "carry": "", "undo": back, "due": due, "each": func() -> bool:
			if is_instance_valid(shop):
				shop.rasp(i, q)
			return false, "fn": func() -> void:
			s.add("plank", 8)
			if is_instance_valid(shop):
				shop.saw(i, false)
				shop.hold_saw(i, false)}]


## Кость и жир на фонари - с охоты: мясо тоже в котёл.
func _hunt(q: Person, id: String) -> Array:
	var near := s._fetch(q, id)
	if not near.is_empty():
		return near
	var prey: Creature = null
	for c in G.fauna.list:
		if not c.dead and not c.tame and int(c.d.get(id, 0)) > 0 and c.global_position.distance_to(q.global_position) < 70.0 and (prey == null or c.global_position.distance_to(q.global_position) < prey.global_position.distance_to(q.global_position)):
			prey = c
	if prey == null:
		return []
	var it := prey
	return [{"track": it, "go": it.global_position, "r": 11.0, "do": "aim", "t": 1.6, "face": it.global_position, "carry": "", "wait": 40.0, "fn": func() -> void:
			if is_instance_valid(it) and not it.dead:
				var from := q.global_position + Vector3(0, 1.4, 0)
				Shot.fire(from + (it.global_position - from).normalized() * 0.6, (it.global_position + Vector3(0, 0.7, 0) - from).normalized() * 30.0, "arrow", 40.0, q)
				G.snd.at("bow", from)
				it.hurt(80.0, from, q)},
		{"track": it, "go": it.global_position, "r": 2.0, "do": "cut", "tool": "knife", "t": 5.0, "face": it.global_position, "carry": "", "fn": func() -> void:
			if is_instance_valid(it) and it.dead:
				for k: String in ["meat", "bone", "fat", "hide"]:
					if int(it.d.get(k, 0)) > 0:
						s.add(k, int(it.d[k]))
				it.queue_free()}, s._put_step(q, "food_", 0, "block")]


## Впрок: пока остальные заняты, готовят то, что понадобится дальше по очереди.
func _ahead(q: Person) -> Array:
	if s.agenda.lean:
		return []  # впрок - когда и на других делах рук хватает
	var need := {}
	for st: String in _live():
		if lack.has(st):
			continue
		var w := _needs(st)
		for id: String in w:
			need[id] = int(need.get(id, 0)) + int(w[id])
	var best := ""
	var bk := 0.0
	for id: String in need:
		var want := mini(int(need[id]), {"log": 24, "plank": 90, "fiber": 60}.get(id, 30))
		var got := s.count(id) + _coming(id)
		if got >= want or id.begins_with("paint_") or not can_make(id):
			continue
		var k := float(want - got) / want * (1.4 if id == "log" else 1.2 if id == "plank" else 1.0)
		if k > bk:
			bk = k
			best = id
	return _supply(q, best) if best != "" else []


# --- шаги


func _hold(e: Dictionary, cost: Dictionary) -> void:
	_flight[key(e)] = {"st": e.st, "ph": e.ph, "need": cost, "op": e}
	(todo[e.st] as Array).erase(e)


## Деталь не поставлена: материал назад, пусть возьмёт другой.
func _back(e: Dictionary) -> void:
	var f: Dictionary = _flight.get(key(e), {})
	if f.is_empty():
		return
	_flight.erase(key(e))
	_held.erase(e.st)
	for id: String in f.need:
		s.add(id, int(f.need[id]))
	if todo.has(e.st) and not e.get("stock", false):
		(todo[e.st] as Array).push_front(e)


## Пушку на место или прочь с палубы: шаги одного человека. e - деталь из чертежа: op "add" - поставить, "drop" - снять.
## Сюда подключают кран: вернуть его шаги, а в последнем вызвать exec(e). Пока крана нет - ставят руками, как прочее.
func _guns(q: Person, e: Dictionary, list: Array) -> Array:
	return _fix(q, e, list)


var _wants := {}  # чего требует нынешний этап
var _wants_t := 0


## Материал нынешнего этапа подвозят к самому борту, см. Front.
func _stack(q: Person) -> Array:
	if at == Vector3.INF:
		return []
	if Time.get_ticks_msec() > _wants_t:
		_wants_t = Time.get_ticks_msec() + 3000
		_wants = {}
		for st: String in line:
			if done(st) or st == "scaf":
				continue  # леса просят своё сами
			for e: Dictionary in todo.get(st, []):
				if e.op in ["add", "reclad"]:
					for id: String in e.need:
						_wants[id] = int(_wants.get(id, 0)) + int(e.need[id])
			break
	return s.front.supply(q, "yard", stock(), _wants) if not _wants.is_empty() else []


## Где у борта лежат подвезённые штабели: за лесами и тропой вокруг них.
func stock() -> Vector3:
	return aside(at, s.depot, Scaffold.SWEEP + Scaffold.PAD + 3.2 if wooded() or _woods() else 2.6)


## Мелкое: взять со склада, поднести к борту и прибить. Досок - охапкой, рядом лежащие места разом.
func _fix(q: Person, e: Dictionary, list: Array) -> Array:
	var some: Array = [e]
	var most := 1
	var L := float(o.l)
	if e.op in ["add", "reclad"] and e.item in Draft.BOARDS and int(e.need.get(e.item, 9)) < 7:
		most = 4 if L < 11.0 else 6 if L < 20.0 else 9
	elif e.op == "paint":
		most = mini(12, maxi(1, int(pot.get(e.tone, Paint.DROP))))
	elif e.op == "drop":
		most = 1 if e.item == "cannon" else 5
	elif e.op == "unrig":
		most = 3
	var cost := _price(e).duplicate()
	var each := [cost.duplicate()]
	var y := ship()
	var inner := Inboard.behind(y, e)
	var up: Dictionary = {}
	if inner:
		up = e.get("st_", {})
		e.erase("st_")
		if (q.brain as Mate).high.has("in") and e.op in ["drop", "unrig"]:
			up = Inboard.stand(y, (e.xf as Transform3D).origin, q.global_position)  # уже внутри и нести нечего: на землю не сходит
	if up.is_empty():
		inner = false
		up = Scaffold.stand(y, (e.xf as Transform3D).origin)
	elif e.item == "stone":
		most = 2  # через борт с одной охапкой дважды не ходят
	var woods := y != null and not Scaffold.standing(y.rid, y.xf.origin, y.len()).is_empty()
	if most > 1 and not up.is_empty() and e.op in ["add", "reclad"]:
		most = 12  # на настил лезут долго: берут досок на целый ряд, а не по четыре-шесть
	for k: Dictionary in list:
		if some.size() >= most:
			break
		if k == e or k.op != e.op or k.item != e.item and e.op in ["add", "reclad"] or int(k.ph) != int(e.ph) or e.op == "paint" and (k.tone != e.tone or int(k.id) < 0) or absf(float(k.x) - float(e.x)) > 2.2 or float(k.z) * float(e.z) < -0.05:
			continue
		if Inboard.behind(y, k) != inner or inner and Inboard.blocks(y, k):
			continue
		if not inner and woods and Scaffold.stand(y, (k.xf as Transform3D).origin).is_empty() != up.is_empty() or not inner and "scaf" in line and _too_high(k) or not "scaf" in line and _needs_woods(y, k):
			continue  # одно с земли, другое с лесов: это две разные охапки. И выше, чем пока достают, в охапку не берут
		if e.op in ["add", "reclad"]:
			var sum := cost.duplicate()
			for id: String in k.need:
				sum[id] = int(sum.get(id, 0)) + int(k.need[id])
			if _short(sum) != "" or int(k.need.get(k.item, 9)) > 6:
				continue
			cost = sum
		some.append(k)
		each.append((k.need as Dictionary).duplicate())
	s.spend(cost)
	if e.op == "paint" or e.op == "canvas":
		if int(pot.get(e.tone, 0)) <= 0:
			pot[e.tone] = Paint.DROP
		pot[e.tone] = int(pot[e.tone]) - some.size()
		cost = {}
	var steps := []
	var carry := {"plank": "plank", "plank_dark": "plank_dark", "beam": "beam", "ladder": "plank", "rope": "block"}.get(e.item, "block") as String
	if e.op in ["paint", "canvas"]:
		carry = "paint_%s" % str(e.tone).trim_prefix("#")  # с доской на плече маляр выглядел так, будто борт обшивают заново
		if not Items.has(carry):
			carry = "bucket"
	var by := aside((e.xf as Transform3D).origin, q.global_position if absf(float(e.z)) < 0.3 else (e.xf as Transform3D).origin, 0.9 + 0.35 * (q.seed_v % 3))
	by += axis() * ((q.seed_v % 5) * 0.22 - 0.44)
	by.y = G.world.top(by.x, by.z)
	if e.op == "steer" or e.op == "boat" and at != Vector3.INF:
		by = aside((e.xf as Transform3D).origin, q.global_position)
	if not e.op in ["drop", "unrig"]:
		steps.append(s.front.lift(q, cost, 0.5))
	# Высокое - с лесов: по лестнице на настил, к самому месту. Нет их - с земли, как и раньше.
	if up.is_empty():
		steps.append({"go": by, "r": 1.5, "do": "drop", "t": 0.3, "face": (e.xf as Transform3D).origin, "carry": carry if not e.op in ["drop", "unrig"] else "", "wait": 16.0, "fn": Callable()})
	else:
		var load := carry if not e.op in ["drop", "unrig"] else ""
		steps.append_array(Inboard.climb(y, q, up, load, not steps.is_empty()) if inner else Scaffold.climb(q, up, load, not steps.is_empty()))
	for i in some.size():
		var k: Dictionary = some[i]
		var own: Dictionary = each[i] if not e.op in ["paint", "canvas"] else {}
		_hold(k, own)
		_flight[key(k)].who = -1  # чьё дело, запишет work
		var c := (k.xf as Transform3D).origin
		var near := inner and i > 0 and G.flat(c - (up.at as Vector3)).length() < 2.0 and c.y - float(up.at.y) < 2.0 and c.y - float(up.at.y) > -1.0 and G.flat(c - (up.at as Vector3)).length() > 0.3
		if i > 0 and not up.is_empty() and not near:
			var to := Inboard.stand(y, c, up.at) if inner else Scaffold.stand(y, c)  # соседнее место: перейти по настилу
			if not to.is_empty() and (to.at as Vector3).distance_to(up.at) > 0.35:
				up = to
				steps.append((Inboard.climb(y, q, up, carry if not e.op in ["drop", "unrig"] else "") if inner else Scaffold.climb(q, up, carry if not e.op in ["drop", "unrig"] else ""))[-1])
		steps.append({"go": Vector3.INF, "high": not up.is_empty(), "r": 1.0, "do": "paint" if e.op in ["paint", "canvas"] else "cut" if e.op in ["drop", "unrig"] else "drop" if e.op == "bring" else "build", "t": 0.55 if e.op in ["paint", "bring"] else 1.8 if e.op == "reclad" else 0.9 if e.item in Draft.BOARDS else 2.4, "face": c, "carry": "", "undo": _back.bind(k), "fn": func() -> void:
			_flight.erase(key(k))
			if exec(k):
				_sound(k, c)
			else:
				for id: String in own:
					s.add(id, int(own[id]))
				_again = true})
	if not steps.is_empty():
		var last: Dictionary = steps[-1]
		var fn: Callable = last.fn
		last.fn = func() -> void:
			fn.call()
			_after(e.st)
	return steps


func _sound(e: Dictionary, c: Vector3) -> void:
	match str(e.op):
		"paint", "canvas":
			Fx.burst(c, Color(str(e.tone)), 4, 0.8, 0.03)
			G.snd.at("pour1", c, -14.0)
		"drop":
			G.snd.at("crack", c, -8.0)
		"rig", "steer":
			G.snd.any("creak", 3, c, -6.0)
		_:
			G.snd.at("nail" if e.item in Draft.BOARDS else "place_wood2", c, -5.0)


## Этап без деталей - сверяем с судном: готов он или игрок что-то снял.
func _after(st: String) -> void:
	if st in Draft.RIG or st == "carve":
		_rig_ops()
	if left(st) == 0 or _again:
		replan()


# --- тяжёлое: с козел, вдвоём


## Деталь из целых брёвен: занять козлы и начать.
func _hew(q: Person, e: Dictionary) -> Array:
	if shop == null:
		return []
	var pre := _blank(e)
	var j := shop.start(e)
	if j.is_empty():
		return []
	var cost := _price(e).duplicate()
	if pre >= 0:
		ready.remove_at(pre)
		shop.unstack(e.item)
		j.state = "ready"
		j.k = 1.0
		j.left = 0.0
		shop._shape(j)
		cost = {}
	s.spend(cost)
	_hold(e, cost)
	return _join(q)


## Подходящая заготовка из запаса.
func _blank(e: Dictionary) -> int:
	for i in ready.size():
		if ready[i].item == e.item and absf(float(ready[i].long) - Joinery.long(e)) < 0.35:
			return i
	return -1


## Уже начатое на козлах ждёт рук: поднести бревно, тесать или нести.
func _join(q: Person) -> Array:
	if shop == null:
		return []
	for j: Dictionary in shop.jobs:
		shop.tend(j)
		match str(j.state):
			"ready":
				if (j.men as Array).size() >= 2:
					continue
				var i := (j.men as Array).size()
				(j.men as Array).append(q)
				var free := func() -> void: (j.men as Array).erase(q)
				if j.op.get("stock", false):
					return [{"go": shop.grip(j, i), "r": 0.9, "do": "lift", "t": 0.6, "face": (j.node as Node3D).global_position, "carry": "", "wait": 12.0, "undo": free, "fn": func() -> void: shop.finish(j)}]
				return [{"go": shop.grip(j, i), "r": 0.9, "do": "lift", "t": 0.5, "face": (j.node as Node3D).global_position, "carry": "", "wait": 12.0, "undo": free, "fn": Callable()},
					{"go": Vector3.INF, "r": 1.0, "do": "lift", "t": 0.0, "carry": "", "undo": free, "fn": Callable(), "haul": j, "ride": func(p: Person, dt: float) -> bool: return not is_instance_valid(shop) or shop.ride(p, dt, j)}]
			"feed":
				if int(j.logs) + int(j.carry) < int(j.feed):
					j.carry = int(j.carry) + 1
					var by := shop.rim(j, shop.side(j, q.seed_v % 4))
					var off := func() -> void: j.carry = int(j.carry) - 1
					return [{"go": s._by_depot(q), "r": 1.6, "do": "lift", "t": 0.5, "face": s.depot, "carry": "", "undo": off, "fn": Callable()},
						{"go": by, "r": 1.1, "do": "drop", "t": 0.6, "face": (j.node as Node3D).global_position, "carry": "log", "undo": off, "fn": func() -> void:
							j.carry = int(j.carry) - 1
							if is_instance_valid(shop) and j.state == "feed":
								shop.feed(j)}]
			"hew":
				var most := 4 if j.op.item == "keel" else 2
				if int(j.hewers) < most:
					var i := int(j.hewers)
					j.hewers = i + 1
					var by := shop.side(j, i)
					var off := func() -> void: j.hewers = int(j.hewers) - 1
					var cut := {"go": by, "r": 0.7, "do": "cut", "t": 40.0, "face": (j.node as Node3D).global_position + ((by - (j.node as Node3D).global_position) * axis().abs()) * 0.9, "carry": "", "wait": 14.0, "undo": off, "each": func() -> bool: return not is_instance_valid(shop) or shop.hew(j, q, Squad.zeal((q.brain as Mate).m) if q.brain is Mate else 1.0), "fn": off}
					if shop.brim(j) <= 0.0:
						return [cut]
					# Стапель широк: через его край переступают туда и обратно.
					var out := shop.rim(j, by)
					return [{"go": out, "r": 1.1, "do": "", "t": 0.0, "carry": "", "undo": off, "fn": Callable()},
						{"go": Vector3.INF, "r": 1.0, "do": "", "t": 0.0, "carry": "", "undo": off, "fn": Callable(), "pace": 0.7, "ride": func(p: Person, dt: float) -> bool: return Joinery.cross(p, dt, by)},
						cut,
						{"go": Vector3.INF, "r": 1.0, "do": "", "t": 0.0, "carry": "", "fn": Callable(), "pace": 0.7, "ride": func(p: Person, dt: float) -> bool: return Joinery.cross(p, dt, out)}]
	return []


## Заготовка с козел встала на место (или легла в запас).
func fitted(e: Dictionary) -> void:
	_flight.erase(key(e))
	if e.get("stock", false):
		ready.append({"item": e.item, "long": Joinery.long(e), "logs": e.need.get("log", 1), "size": G.arr(e.size), "data": (e.data as Dictionary).duplicate(true)})
		shop.stack(ready)
		ver += 1
		return
	if not exec(e):
		for id: String in e.need:
			s.add(id, int(e.need[id]))
		_again = true
	_after(e.st)


# --- стапель, киль, спуск


## Деревья на месте судна валят первыми.
func _clear(q: Person) -> Array:
	var x := axis()
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			var v := ((it.p as Vector3) - at) * Vector3(1, 0, 1)
			var d: Dictionary = FloraDefs.LIST[it.k]
			if v.length() > float(o.l) or d.t != "tree" or G.flora.gone.has(it.id) or s._taken.has(it.id) or absf(v.dot(x)) > float(o.l) * 0.5 + 1.0 or absf(v.dot(x.cross(Vector3.UP))) > float(o.w) + 1.6:
				continue
			s._taken[it.id] = true
			return [{"go": (it.p as Vector3) + (s.depot - (it.p as Vector3)).normalized() * 0.9 * Vector3(1, 0, 1), "r": 1.4, "do": "chop", "t": 45.0, "face": it.p, "carry": "", "undo": func() -> void: s._taken.erase(it.id), "each": func() -> bool: return G.flora.gone.has(it.id) or G.flora.chop(it, q.global_position, 2.4) <= 0.0, "fn": func() -> void: s._taken.erase(it.id)}]
	return []


func _slip(q: Person) -> Array:
	var r := _clear(q)
	if not r.is_empty():
		return r
	if not s.site.has("slip"):
		s.site.slip = _slip_site()
	var p: Dictionary = s.site.slip
	if int(p.done) >= int(p.n):
		_slip_done()
		return []
	var logs := int(Fittings.SLIPS[int(p.get("g", 0))].logs)
	# Брёвна на две ближние секции поздние этапы не берут: шпангоуты впрок забирали каждое, и на полозья не набиралось.
	_kept.log = logs * mini(2, int(p.n) - int(p.done) - int(p.get("busy", false)))
	if p.get("busy", false):
		return []
	if s.count("log") < logs:
		if int(p.done) > 0 and not p.get("told", false):
			p.told = true
			G.say(Lang.t("%s: стапель, секций %d из %d. На остальные рубим лес") % [s.word(), int(p.done), int(p.n)])
		return _supply(q, "log") if s.count("log") + _coming("log") < logs * 4 else []
	return s._slip(q)


## Где класть полозья: продолжить начатый стапель или начать новый.
func _slip_site() -> Dictionary:
	_cut.t = 0
	var rest := short_slip()
	return rest if not rest.is_empty() else _slip_plan()


## Полозья уложены. Дальше класть нельзя, а до воды не дошли - говорят, почему, и больше не пробуют.
func _slip_done() -> void:
	var bad := str(s.site.slip.get("bad", ""))
	s.site.erase("slip")
	_cut.t = 0
	if bad != "" and not short_slip().is_empty():
		o.slip_end = true
		G.say(Lang.t("%s: стапель дальше не положить. %s") % [s.word(), bad], "bad")
	_finished("slip")


## Сорвавшийся шпангоут застревает внутри корпуса: его разбирают на брёвна, а на его место ставят новый.
func _gather_ribs() -> void:
	if ship() == null or line.is_empty() or host_far():
		return
	for n: Node in G.loose.get_children():
		var it := n as LooseItem
		if it and not it.is_queued_for_deletion() and it.st.id == "rib" and inside(it.global_position):
			s.add("log", int(it.st.get("k", 1)))
			it.queue_free()
			G.say(Lang.t("%s: сорвавшийся шпангоут разобрали на брёвна") % s.word())


## Стапель бросили, не дотянув до воды (прежние сборки после загрузки записи считали его готовым): его доделывают, если он в приказе.
func _mend_slip() -> void:
	if line.is_empty() or "slip" in line or s.site.has("slip") or (o.get("skip", {}) as Dictionary).has("slip") or not ((o.on as Dictionary).has("slip") or "launch" in line) or host_far():
		return
	var rest := short_slip()
	if rest.is_empty():
		return
	o.on.slip = true
	s.site.slip = rest
	line.push_front("slip")
	ver += 1
	G.say(Lang.t("%s: стапель не достаёт до воды, доделываем. Секций: %d") % [s.word(), int(rest.n)])


## Место киля: вдоль полозьев и целиком на берегу, если стапель лежит, иначе прямо на земле.
func keel_plan() -> Dictionary:
	var c := Vector3(at.x, G.world.top(at.x, at.z), at.z)
	var yaw := atan2(-nose.z, nose.x) - PI * 0.5
	var sl := Slip.close(c, 12.0)
	if not sl.is_empty():
		if float(o.l) > Vehicle.BOAT and Fittings.slip_of(float(sl.wide)) < Fittings.slip_for(float(o.l)):
			return {"bad": Slip.fits(sl, float(o.l))}
		c = Slip.berth(sl, float(o.l))
		yaw = atan2((sl.dir as Vector3).z, -(sl.dir as Vector3).x) - PI * 0.5
	var r := Yard._plan_keel({"id": "keel", "n": 1, "l": float(o.l)}, {"position": c, "normal": Vector3.UP}, null, yaw)
	r.data.hull = int(o.hull)
	if o.has("draw"):
		r.data.draw = o.draw
	if o.has("souls"):
		r.data.souls = o.souls
	if o.has("kind"):
		r.data.kind = o.kind
	return r


func _lay(q: Person) -> Array:
	if at == Vector3.INF or shop == null:
		return []
	if shop.jobs.any(func(j: Dictionary) -> bool: return j.op.item == "keel"):
		return []
	var r := _clear(q)
	if not r.is_empty():
		return r
	var need := {"log": _keel_logs()}
	if s.count("log") < int(need.log):
		_kept.log = int(need.log)
		return _supply(q, "log") if s.count("log") + _coming("log") < int(need.log) + 3 else []
	var p: Dictionary = s.site.get("keel", {})
	if p.is_empty():
		p = keel_plan()
	if str(p.get("bad", "")) != "":
		line.erase("keel")
		G.say(Lang.t("%s: киль не положить. %s") % [s.word(), p.bad], "bad")
		return []
	s.spend(need)
	p.data.rid = _kin_of(p.xf)
	var e := {"op": "add", "st": "keel", "item": "keel", "xf": p.xf, "size": p.size, "data": p.data, "need": need, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0}
	todo.get_or_add("keel", []).append(e)
	var j := shop.start(e)
	_hold(e, need)
	return _join(q) if not j.is_empty() else []


## Номер будущего киля известен заранее: пока его тешут, вокруг уже ставят леса, и они должны узнать его, когда ляжет. Место сменилось
## - номер новый.
func _kin_of(xf: Transform3D) -> int:
	var was: Array = o.get("berth", [])
	if was.is_empty() or G.vec(was).distance_to(xf.origin) > 1.0 or not o.has("soon"):
		o.soon = Rig.fresh()
		o.berth = G.arr(xf.origin)
		o.erase("scaf_plan")
	return int(o.soon)


func _why_launch() -> String:
	var y := ship()
	if y == null:
		return Lang.t("сначала киль")
	if y.ribs.size() < 3:
		return Lang.t("сначала шпангоуты")
	if y.skins.size() < y.stations.size() * 6:
		return Lang.t("сначала обшивка борта, иначе зальёт")
	if y.len() > Vehicle.BOAT and not done("slip"):
		return Lang.t("сначала стапель до воды")
	return ""


## Стоят ли у корпуса леса, кто бы их ни ставил.
func _woods() -> bool:
	var y := ship()
	return y != null and not Scaffold.standing(y.rid, y.xf.origin, y.len()).is_empty()


## Велено спускать: снимают сходни, лестницы через борт и леса на пути судна, а прочие стоят, пока не велят их разобрать.
func _clear_way(q: Person) -> Array:
	var y := ship()
	if not s.scaf.has("only"):
		s.scaf = {"rid": y.rid, "at": y.xf.origin, "l": y.len(), "only": Scaffold.blocking(y).map(func(p: Build.Piece) -> String: return p.data.key)}
		G.say(Lang.t("%s: убираем сходни и леса на пути судна, остальные постоят") % s.word())
	return Scaffold._strike(s, q)


func _push_off(q: Person) -> Array:
	if _flight.has("launch") or s.mates.any(func(m: Dictionary) -> bool: return s.person(m) != null and s.person(m).brain is Mate and not (s.person(m).brain as Mate).high.is_empty()):
		return []  # на борту ещё кто-то есть: сперва он сойдёт
	var e := {"op": "launch", "st": "launch", "ph": 0, "need": {}, "item": "keel"}
	_flight["launch"] = {"st": "launch", "ph": 0, "need": {}, "op": e}
	var by := aside(at, q.global_position, 1.4)
	return [{"go": by, "r": 1.6, "do": "build", "t": 6.0, "face": at, "carry": "", "undo": func() -> void: _flight.erase("launch"), "fn": func() -> void:
		_flight.erase("launch")
		launch()}]


## Подпорки прочь: все отходят, судно идёт на воду ровно таким, каким его собрали.
func launch() -> String:
	var why := _why_launch()
	if why == "" and not Scaffold.blocking(ship()).is_empty():
		why = Lang.t("спуску мешают леса")
	if why != "":
		return why
	var k := keel()
	clear_up()
	for m: Dictionary in s.mates:
		if m.job == "ship":
			m.job = "stay"
			m.post = G.arr(_off(s.depot, 1.0 + float(s.mates.find(m) % 5) * 0.7))
			var q := s.person(m)
			if q:
				s._free(q)
	line.clear()
	o.rid = 0
	at = Vector3.INF
	todo.clear()
	have.clear()
	Vehicle.launch(k)
	ver += 1
	return ""


func clear_up() -> void:
	if is_instance_valid(shop):
		for j: Dictionary in shop.jobs.duplicate():
			_back(j.op)
			shop.cancel(j)
		shop.queue_free()
	shop = null


# --- деталь на место


## Занято ли место: пока несли, его мог закрыть другой или сам игрок.
func _taken(y: Yard.Ship, e: Dictionary) -> bool:
	var d: Dictionary = e.data
	var form := str(d.get("form", ""))
	if form == "skin" and int(d.side) == 0 and int(d.row) < 1000:
		# Корма: вокруг окон ряд идёт кусками, у каждого своё место поперёк.
		var z: Array = d.get("z", d.get("span", [-1.0, 1.0]))
		return y.skins.any(func(p: Build.Piece) -> bool:
			if int(p.data.side) != 0 or not Yard.covers(p.data, int(d.row)):
				return false
			var k: Array = p.data.get("z", p.data.get("span", [-1.0, 1.0]))
			return minf(float(z[1]), float(k[1])) - maxf(float(z[0]), float(k[0])) > 0.03)
	if form == "ballast":
		return y.other.any(func(p: Build.Piece) -> bool: return p.data.form == "ballast" and absf(float(p.data.x) - float(d.x)) < 0.3 and absf(float(p.data.z) - float(d.z)) < 0.3)
	if form == "deck" and d.has("zz"):
		# Доска вокруг люка занимает полосу не целиком: сверяют и место поперёк.
		return y.decks.any(func(p: Build.Piece) -> bool:
			if int(p.data.strip) != int(d.strip) or absf(float(p.data.y) - float(d.y)) > 0.1 or minf(float(p.data.at[1]), float(d.at[1])) - maxf(float(p.data.at[0]), float(d.at[0])) < 0.05:
				return false
			var v: Array = p.data.get("zz", [-1e6, 1e6])
			return minf(float(v[1]), float(d.zz[1])) - maxf(float(v[0]), float(d.zz[0])) > 0.03)
	if form in ["skin", "inner", "trim", "deck"]:
		var list := y.skins if form == "skin" else y.inner if form == "inner" else y.trims if form == "trim" else y.decks
		var c := 0.0
		for v: Vector2 in Yard._taken(list, float(d.at[0]), float(d.at[1]), func(k: Dictionary) -> bool: return int(k.strip) == int(d.strip) and absf(float(k.y) - float(d.y)) < 0.1 if form == "deck" else int(k.side) == int(d.side) and Yard.covers(k, int(d.row))):
			c += v.y - v.x
		return c > 0.06 and c > (float(d.at[1]) - float(d.at[0])) * 0.1
	if form == "cap":
		return y.other.any(func(p: Build.Piece) -> bool: return p.data.form == "cap" and int(p.data.side) == int(d.side) and int(p.data.get("row", -1)) == int(d.get("row", -1)) and p.data.has("crest") == d.has("crest"))
	var o_ := (e.xf as Transform3D).origin
	for id in G.build.structure.near(o_, 0.6):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.item == e.item and str(p.data.get("form", "")) == form and p.xf.origin.distance_to(o_) < 0.25:
			return true
	return false


## Поставить, заменить, снять или покрасить. false - не вышло, материал вернуть.
func exec(e: Dictionary) -> bool:
	if e.item == "keel" and e.op == "add":
		var id := G.build.add("keel", e.xf, e.size, (e.data as Dictionary).duplicate(true))
		s.site.erase("keel")
		var p: Build.Piece = G.build.parts[id]
		o.rid = int(p.data.rid)
		if int(o.get("soon", 0)) == int(o.rid) and o.has("scaf_plan"):
			p.data.scaf_plan = o.scaf_plan
		for k: String in ["soon", "berth", "scaf_plan"]:
			o.erase(k)
		at = p.xf.origin
		nose = p.xf.basis.x.normalized()
		_keel = p
		Yard.touch()
		Heap.cloud(at, 2.6, "place_wood")
		_finished("keel")
		replan()
		return true
	var y := ship()
	if y == null:
		return false
	_built[key(e)] = true
	match str(e.op):
		"add":
			if _taken(y, e):
				return false
			var data: Dictionary = (e.data as Dictionary).duplicate(true)
			if data.get("form", "") == "turret":
				# Борт под башней с тех пор могли тронуть: чертёж сверяют с ним в последний миг.
				var now_ := Turret.plan(y, e.ask)
				if not now_.has("data"):
					return false
				now_.data.merge({"sig": "own"})
				e.xf = now_.xf
				e.size = now_.size
				data = now_.data
			if e.item == "rib":
				# Обводы килю задаёт тот шпангоут, который встал первым, с какого бы места ни начали.
				data.erase("base")
				if not y.keel.data.has("w"):
					data.base = [float(o.w), float(o.h)]
			G.build.add(e.item, e.xf, e.size, data, true)
			Yard.placed(e.item, data, y.keel)
			if data.has("rid"):
				G.build.rig.dirty = true
			have[e.st] = int(have.get(e.st, 0)) + 1
			(o.get("heap", {}) as Dictionary).erase(e.get("used", ""))
		"bring":
			var h: Dictionary = o.get_or_add("heap", {})
			h[e.heap] = [e.st, int((h.get(e.heap, ["", 0]) as Array)[1]) + int(e.need.plank)]
		"swap":
			var p: Build.Piece = G.build.parts.get(int(e.id))
			if p == null:
				return false
			var data: Dictionary = p.data.duplicate(true)
			for k: String in ["top", "open", "armed", "e", "door", "doors", "twin"]:
				if (e.data as Dictionary).has(k):
					data[k] = e.data[k]
			if e.data.has("doors") and not e.data.has("twin"):
				data.erase("twin")
			Yard.replace(p, null, data, e.size, e.xf)
			Yard.placed(e.item, data, y.keel)
			if data.has("rid"):
				G.build.rig.dirty = true  # канаты тянутся за штурвалом и шпангоутами
		"reclad":
			var p: Build.Piece = G.build.parts.get(int(e.id))
			if p == null:
				return false
			var data: Dictionary = p.data.duplicate(true)
			data.ver = int(data.get("ver", 0)) + 1
			var xf := p.xf
			var size := p.size
			s.add(p.item, maxi(1, int(data.get("n", 1))))
			Yard.drop(p, null)
			G.build.add(e.item, xf, size, data, true)
			Yard.touch()
		"drop":
			var p: Build.Piece = G.build.parts.get(int(e.id))
			if p == null:
				return false
			# Доски и брёвна годятся снова, прочее уходит в запас целой вещью.
			if p.data.get("form", "") == "ballast":
				s.add(p.item, int(p.data.get("k", 5)))
			elif p.item in Draft.BOARDS:
				s.add(p.item, int(p.data.get("n", 1)))
			elif p.item in ["rib", "mast"]:
				s.add("log", 2)
			elif Items.has(p.item):
				s.add(p.item, 1)
			_note_drop(e.st, p, y)
			Yard.drop(p, null)
			have[e.st] = maxi(0, int(have.get(e.st, 0)) - 1)
		"unrig":
			var p: Build.Piece = G.build.parts.get(int(e.id))
			if p == null:
				return false
			_owe(e.st, {"yard": "yard", "boom": "boom"}.get(p.item, "run"), _mast_of(p))
			s.add("rope", maxi(1, int(p.data.get("ropes", 1))))
			if p.data.has("sail"):
				s.add("sailcloth", int(p.data.sail.get("n", 1)))
				_owe(e.st, "sail" if p.item == "yard" else "gaff", _mast_of(p))
			if p.item in ["yard", "boom"]:
				s.add("log", maxi(1, ceili(p.size.x / 4.2)))
			G.build.lifting = true
			G.build.remove(p.id)
			G.build.lifting = false
			G.build.rig.dirty = true
		"paint":
			var p: Build.Piece = G.build.parts.get(int(e.id))
			if p == null:
				return false
			_coat(p, e.data)
			have.paint = int(have.get("paint", 0)) + 1
		"canvas":
			for p: Build.Piece in G.build.rig.spars + G.build.rig.lines:
				if p.data.has("sail") and p.xf.origin.distance_to(at) < float(o.l) * 1.6:
					p.data.sail.c = e.data.c
			G.build.rig.dirty = true
		"rig":
			var mast: Build.Piece = null
			for p in y.masts:
				if int(p.data.get("rid", -1)) == int(e.mast):
					mast = p
			if mast == null:
				return false
			for r: Dictionary in Rigging.all(mast):
				if r.k == e.kind and r.name == e.name and not r.done and str(r.get("no", "")) == "":
					(r.fn as Callable).call()
					G.build.rig.refresh()
					Yard.touch()
					return true
			return false
		"steer":
			_steer(y)
		"boat":
			_dinghy()
	_count = _pieces()
	return true


## Что сняли: дыру в борту зашьют тем же этапом, а нужное вернут.
func _note_drop(st: String, p: Build.Piece, y: Yard.Ship) -> void:
	var inv := y.xf.affine_inverse()
	var hems: Array = o.get_or_add("sew", [])
	hems.append_array(Draft.hems(y, st, p, inv * p.xf.origin))
	match str(p.data.get("form", "")):
		"turret":
			_owe(st, "tower")
		"cap":
			_owe(st, "cap")
		"balcony":
			_owe(st, "rail" if p.data.get("only", false) else "gallery")
		"mech":
			_owe(st, "mech")
		"net":
			_owe(st, "net", int(p.data.get("mast", -1)))
		"flag":
			_owe(st, "flag", 0)
	if Lamps.has(p.item):
		_owe(st, "lamps")


func _coat(p: Build.Piece, c: Dictionary) -> void:
	for k: String in ["paint", "lining"]:
		if c.has(k):
			p.data[k] = c[k]
	if c.has("paints"):
		var all: Dictionary = (p.data.get("paints", {}) as Dictionary).duplicate()
		all.merge(c.paints, true)
		p.data.paints = all
	Paint._fresh(p, p)


## Привод руля: канаты от штурвала к баллеру.
func _steer(y: Yard.Ship) -> void:
	var fin: Build.Piece = null
	for p in y.other:
		if p.data.form == "rudder":
			fin = p
	var helm: Build.Piece = null
	for p: Build.Piece in _loose(y):
		if p.item == "helm":
			helm = p
	if fin == null or helm == null:
		return
	var a := helm.xf * Vector3(0, -0.42, 0)
	var b := fin.xf * Vector3(-0.05, fin.size.y * 0.55, 0)
	G.build.rig.put("line", Transform3D(Basis.IDENTITY, (a + b) * 0.5), Vector3(a.distance_to(b), 0.04, 0.04), {"a": [Rig.rid_of(helm), 0, -0.42, 0], "b": [Rig.rid_of(fin), -0.05, fin.size.y * 0.55, 0], "ropes": 4})
	o.steered = true


## Шлюпка под подъёмник: ждёт у берега, на борт её поднимут талями.
func _dinghy() -> void:
	o.boated = true
	var w := Squad.bank_of(at, 70.0)
	if w == Vector3.INF:
		s.add("boat", 1)
		return
	var d := ((w - at) * Vector3(1, 0, 1)).normalized()
	var c := w + d * 1.5 + axis().cross(Vector3.UP) * (float(o.w) + 4.0) * (1.0 if absf(d.dot(axis())) > 0.5 else 0.0)
	c.y = w.y + 0.25
	var b := Shipwright.spawn("dinghy", Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), c))
	b.moored = true
	Heap.cloud(c, 2.0, "place_wood")


# --- запас впрок


## Лес, доски, шпангоуты и мачты под судно заранее.
func stock_up(kinds: Array) -> void:
	fund = {"kinds": kinds}
	hands("timber")
	replan()
	ver += 1


## Что ещё складывать в запас: пусто - всё есть.
func _wish() -> String:
	var t := timber()
	var kinds: Array = fund.get("kinds", [])
	if "log" in kinds and int(t.have) < int(t.need):
		return "log"
	if "plank" in kinds and s.count("plank") < _planks():
		return "plank"
	for k: String in ["rib", "mast"]:
		if k in kinds and not _ahead_op(k).is_empty():
			return k
	return ""


func _planks() -> int:
	var n := 0
	for st in ["skin", "deck", "fore", "aft"]:
		if st in o.get("none", []) or done(st):
			continue
		n += int((state(st).need as Dictionary).get("plank", 0))
	return n


## Следующая деталь, которую можно вытесать заранее: она известна по чертежу ещё до киля.
func _ahead_op(item: String) -> Dictionary:
	if _last_draft == null:
		return {}
	var st := "ribs" if item == "rib" else "masts"
	var was := {}
	for r: Dictionary in ready:
		var k := "%s%.1f" % [r.item, float(r.long)]
		was[k] = int(was.get(k, 0)) + 1
	for j: Dictionary in shop.jobs if shop else []:
		var k := "%s%.1f" % [j.op.item, Joinery.long(j.op)]
		was[k] = int(was.get(k, 0)) + 1
	for e: Dictionary in _last_draft.out.get(st, []):
		if e.op != "add" or e.item != item:
			continue
		var k := "%s%.1f" % [item, Joinery.long(e)]
		if int(was.get(k, 0)) > 0:
			was[k] = int(was[k]) - 1
			continue
		return e
	return {}


## Заготовка впрок: шаги для одного человека.
func hoard(q: Person) -> Array:
	if o.is_empty() or fund.is_empty() or host_far():
		return []
	if at == Vector3.INF:
		return s._logs(q)
	if shop == null:
		shop = Joinery.new()
		shop.yard = self
		G.folk.add_child(shop)
		shop.settle(clampi(ceili(men() / 3.0), 1, 3))
	var j := _join(q)
	if not j.is_empty():
		return j
	var k := _wish()
	match k:
		"":
			if not shop.jobs.is_empty():
				return []  # последняя заготовка ещё на козлах
			var t := timber()
			G.say(Lang.t("%s: запас под судно готов. Леса %d из %d брёвен, досок %d") % [s.word(), int(t.have), int(t.need), s.count("plank")], "ok")
			fund = {}
			ver += 1
			for m: Dictionary in s.mates:
				if m.job == "timber":
					m.job = "own" if not s.camp.is_empty() else "stay"
					m.post = G.arr(_off(s.depot, 1.5))
			return []
		"log":
			ver += 1
			return _supply(q, "log")
		"plank":
			ver += 1
			return _supply(q, "plank" if s.count("log") > 0 else "log")
	var e := _ahead_op(k)
	if s.count("log") < int(e.need.log):
		return _supply(q, "log")
	var w := _hew_blank(q, e)
	return w if not w.is_empty() else _supply(q, "log" if s.count("log") < 12 else "plank")


## Заготовку - на козлы, в запас. Пусто - козлы заняты.
func _hew_blank(q: Person, op: Dictionary) -> Array:
	var e := op.duplicate(true)
	e.stock = true
	if shop.start(e).is_empty():
		return []
	s.spend(e.need)
	_flight[key(e)] = {"st": "stock", "ph": 0, "need": e.need, "op": e}
	return _join(q)


# --- по часам


var _walls_n := -1


## Пока один шёл к трюму, другой зашил перед ним борт: сквозь доски не работают, берётся за дело заново и заходит через борт.
func _shut_off() -> void:
	var y := ship()
	if y == null or _flight.is_empty() or y.skins.size() == _walls_n:
		return
	_walls_n = y.skins.size()
	for k: String in _flight.keys():
		var f: Dictionary = _flight.get(k, {})
		if int(f.get("who", 0)) <= 0 or not f.has("op"):
			continue
		var q := instance_from_id(int(f.who)) as Person
		if q == null or q._steps.is_empty() or not (q.brain is Mate) or (q.brain as Mate).high.has("in") or q._steps.any(func(st: Dictionary) -> bool: return st.has("ride") or st.get("high", false)):
			continue
		if Inboard.behind(y, f.op) and not Inboard.aboard(y, Inboard.local(y, q.global_position)):
			q._drop_steps()


func tick(dt: float) -> void:
	if o.is_empty():
		_last = G.sky.time
		return
	_shut_off()
	if _grow and Time.get_ticks_msec() > _grow_t:
		_grow_t = Time.get_ticks_msec() + 500
		_regrow()
	_check -= dt
	if _check <= 0.0:
		_check = 3.0
		_mend_slip()
		_gather_ribs()
		var k := keel()
		if k:
			_ash = false
		if k == null and _ash and int(o.get("rid", 0)) != 0 and not line.is_empty():
			_relay()
		elif k == null and int(o.get("rid", 0)) != 0:
			# Судно спустили, разобрали или его унесло: заказ окончен.
			o.rid = 0
			line.clear()
			clear_up()
			at = Vector3.INF
			ver += 1
		elif k and not _job and _flight.is_empty() and _count >= 0 and _pieces() != _count:
			replan()  # игрок сам что-то поставил или снял
		elif not _job and (line.any(func(st: String) -> bool: return done(st)) or _again):
			_verify()
			if _again:
				replan()
		_stall()
	_clock()


var _ash := false


## Киль сгорел посреди стройки: об этом говорят и закладывают заново, в стороне от огня.
func _relay() -> void:
	G.say(Lang.t("%s: киль сгорел! Закладываем новый, подальше от огня") % s.word(), "bad")
	o.rid = 0
	_keel = null
	_ash = false
	clear_up()
	have.clear()
	s.site.erase("keel")
	if Slip.close(at, 12.0).is_empty():
		var yaw := atan2(-nose.z, nose.x) - PI * 0.5
		var g := s._even(at, float(o.l), yaw)
		if not g.is_empty():
			at = g.at
			nose = Basis(Vector3.UP, float(g.yaw) + PI * 0.5).x
	for st in Draft.STAGES:
		# Что стояло на киле, с ним и пропало: этапы идут сначала.
		if (o.on as Dictionary).has(st) and not st in line and st != "slip" and (st != "scaf" or wooded()):
			line.append(st)
	line.erase("keel")
	line.sort_custom(func(a: String, b: String) -> bool: return Draft.STAGES.find(a) < Draft.STAGES.find(b))
	line.insert(1 if line[0] == "slip" else 0, "keel")
	replan()
	ver += 1


var halt := false  # всё, что осталось, ждёт материала или приказа
var _quiet := 0
var _refused := false  # кто-то спросил дело и не получил. Спящих, отдыхающих и пережидающих грозу бездельниками не считают
var _again_at := 0.0  # когда отпущенным снова поискать дело


## Взял деталь, а дела у него уже нет: погиб, ушёл или его отвлекли, не вернув взятого. Деталь снова свободна, материал - в запасе.
func _lost_hands() -> void:
	for k: String in _flight.keys():
		var f: Dictionary = _flight[k]
		if int(f.get("who", 0)) == 0:
			continue  # её тешут на козлах, там свой счёт
		var q := instance_from_id(int(f.who)) as Person if int(f.who) > 0 else null
		if q == null or q.dead or q._steps.is_empty():
			if G.game.auto:
				print("      дело %s осталось без рук: вернули" % k)
			_back(f.op)


## Делать больше нечего: чего не хватает - говорят один раз, отходят и ждут. Появится материал - вернутся сами.
func _stall() -> void:
	_lost_hands()
	if halt:
		if line.is_empty():
			halt = false
		elif lack.values().any(func(id: String) -> bool: return s.count(id) > 0):
			halt = false
			lack.clear()
			_said.clear()
			if s.agenda.on():
				s.agenda.rouse()  # вернутся те, кто не занят другим приказом
			else:
				hands("ship")
		else:
			_recall()
		return
	if not line.is_empty() and s.mates.any(func(m: Dictionary) -> bool: return m.has("lull")) and men() == 0:
		halt = true  # запись открыли, пока отпущенные ждали
		return
	if line.is_empty() or _job or not _flight.is_empty() or s.site.has("slip") or not s.mates.any(func(m: Dictionary) -> bool: return m.job == "ship" and s.person(m) != null) or s.mates.any(func(m: Dictionary) -> bool: return m.job == "ship" and s.person(m) != null and not s.person(m)._steps.is_empty()):
		_quiet = 0
		return
	if not _refused or s.seeking() or not s.trips.list.is_empty():
		return
	_refused = false
	if "scaf" in line and (o.get("off", {}) as Dictionary).has("scaf") or s.scaf.has("only"):
		return  # ждут, пока с яруса слезут: это не простой
	_quiet += 1
	if _quiet < 5:
		return
	_quiet = 0
	# Парус ждёт рею, а этап с реями уже закрыт: недостающее ставят тем же приказом, а не расходятся.
	for k: String in Draft.RIG:
		if (o.on as Dictionary).has(k) and not k in line and not k in o.get("none", []) and not (o.get("off", {}) as Dictionary).has(k) and not (o.get("skip", {}) as Dictionary).has(k) and left(k) > 0 and _why(k) == "":
			line.push_front(k)
			ver += 1
			return
	halt = true
	_again_at = G.sky.time + 0.08
	for st: String in line if not asks() else []:  # о лесах уже сказали
		var w := _why_launch() if st == "launch" else _why(st)
		if w != "":
			G.say(Lang.t("%s: %s ждёт, %s") % [s.word(), Lang.low(Draft.NAME[st]), w], "bad")
			break
	var crew := s.mates.filter(func(m: Dictionary) -> bool: return m.job in CRAFT and m.job != "timber")
	_rest()
	for m: Dictionary in crew:
		m.lull = true


## Отпущенные время от времени пробуют снова: нашёлся лес подальше, рассвело, вода спала. Кому тем временем дали другое дело, того не трогают.
func _recall() -> void:
	var then := s._after()
	var free := s.mates.filter(func(m: Dictionary) -> bool: return m.has("lull"))
	for m: Dictionary in free:
		if m.job != then:
			m.erase("lull")
	if G.sky.time < _again_at or line.all(func(st: String) -> bool: return (_why_launch() if st == "launch" else _why(st)) != "" or lack.has(st) or _held.has(st) and asks()):
		return
	halt = false
	for m: Dictionary in free:
		if m.has("lull"):
			m.erase("lull")
			m.job = "ship"


## Рядом никого не видно: работа идёт сама, по времени суток и числу рук.
func _clock() -> void:
	var gone := G.sky.time - _last if _last >= 0.0 else 0.0
	_last = G.sky.time
	if gone <= 0.0 or line.is_empty() and fund.is_empty() or not host_far():
		return
	# Свои не исчезают, когда игрок уходит, но вдали каждый гвоздь не считают: за счёт идут все, кто остался у судна.
	var hands_ := s.mates.filter(func(m: Dictionary) -> bool:
		var q := s.person(m)
		return m.job in ["ship", "timber"] and not m.has("haul_away") and not (s.ashore and m.get("watch", false)) and (q == null or G.flat(q.global_position).distance_to(G.flat(at)) < NEAR))
	if hands_.is_empty():
		return
	var h := G.sky.hour()
	var sun := 1.0 if gone < 0.05 and h > 5.6 and h < 21.6 else 0.0 if gone < 0.05 else 0.66
	_toil = minf(_toil + minf(gone, 3.0) * G.sky.DAY * hands_.size() * sun * 0.7, 40000.0)
	for m: Dictionary in hands_:
		m.fed = maxf(float(m.fed), G.sky.time - Squad.MEAL)
	if line.is_empty():
		_hoard_far()
		return
	for i in clampi(int(_toil / 40.0), 12, 80):  # проспал или уплыл надолго - накопленное догоняют быстрее
		if not _far_step():
			break


func _hoard_far() -> void:
	for i in 40:
		var k := _wish()
		if k == "" or k in ["rib", "mast"]:
			break
		if _toil < float(TOIL[k]) * 4.0:
			return
		_toil -= float(TOIL[k]) * (4.0 if k == "log" else 6.0)
		if k == "log":
			s.add("log", 4)
		elif s.spend({"log": 1}):
			s.add("plank", 6)
		else:
			s.add("log", 1)


## Одна деталь по часам: и добыть на неё, и поставить. false - время вышло или делать нечего.
func _far_step() -> bool:
	if line.is_empty() or _job:
		return false
	for st: String in line:
		if st == "slip":
			if not s.site.has("slip"):
				s.site.slip = _slip_site()
			var p: Dictionary = s.site.slip
			if int(p.done) >= int(p.n):
				_slip_done()
				return true
			if not _pay({"log": int(Fittings.SLIPS[int(p.get("g", 0))].logs)}, 8.0 + int(p.get("g", 0)) * 6.0):
				return false
			s.add("log", int(Fittings.SLIPS[int(p.get("g", 0))].logs))
			p.erase("busy")
			var step := s._slip(null)
			if step.is_empty() or not s.site.has("slip"):
				return false
			(step[0].fn as Callable).call()
			return true
		if st == "keel":
			if "slip" in line:
				continue
			if not _pay({"log": _keel_logs()}, 40.0):
				return false
			var p := keel_plan()
			if str(p.bad) != "":
				line.erase("keel")
				return true
			exec({"op": "add", "st": "keel", "item": "keel", "xf": p.xf, "size": p.size, "data": p.data, "need": {}, "ph": 0, "x": 0.0, "y": 0.0, "z": 0.0})
			return false
		if st == "launch":
			return false  # спускать будут при игроке
		if st == "scaf":
			if ship() == null:
				continue
			return Scaffold.far_step(self)
		if _why(st) != "" or lack.has(st):
			continue
		var list: Array = todo.get(st, [])
		var ph := 99
		for e: Dictionary in list:
			if e.op != "guess" and int(e.get("id", 0)) >= 0 and not e.get("wait", false):
				ph = mini(ph, int(e.ph))
		var bare := false
		for e: Dictionary in list:
			if e.op == "guess" or int(e.ph) != ph or e.get("wait", false) or int(e.get("id", 0)) < 0:
				continue
			if _needs_woods(ship(), e):
				bare = true
				continue
			var need := _price(e)
			if not need.keys().all(func(id: String) -> bool: return s.count(id) >= int(need[id]) or can_make(id)):
				lack[st] = _short(need)
				break
			if not _pay(need, 30.0 if Joinery.heavy(e) else 1.6):
				return false
			if e.op == "paint" and int(pot.get(e.tone, 0)) <= 0:
				pot[e.tone] = Paint.DROP
			if e.op == "paint":
				pot[e.tone] = int(pot[e.tone]) - 1
			list.erase(e)
			exec(e)
			_after(st)
			return true
		if bare:
			_ask(st)
		if left(st) == 0:
			replan()
			return false
	return false


## Заплатить материалом и временем: чего нет - добывают в счёт того же времени.
func _pay(need: Dictionary, t: float) -> bool:
	for id: String in need:
		t += maxf(0.0, int(need[id]) - s.count(id)) * float(TOIL.get(id, 25.0))
	if _toil < t:
		return false
	_toil -= t
	for id: String in need:
		s.store[id] = maxi(0, s.count(id) - int(need[id]))
	return true


# --- сохранение


func save() -> Dictionary:
	if o.is_empty():
		return {}
	var back := {}
	for k: String in _flight:
		for id: String in _flight[k].need:
			back[id] = int(back.get(id, 0)) + int(_flight[k].need[id])
	if _rigs():
		for id: String in hop.need:
			back[id] = int(back.get(id, 0)) + int(hop.need[id])
	return {"o": o, "line": line, "at": G.arr(at) if at != Vector3.INF else [], "nose": G.arr(nose), "pot": pot, "fund": fund, "ready": ready, "back": back, "slip": _slip_save(), "woods": true}


func _slip_save() -> Dictionary:
	var p: Dictionary = s.site.get("slip", {})
	return {"at": G.arr(p.at), "dir": G.arr(p.dir), "n": p.n, "done": p.done, "g": p.get("g", 0)} if not p.is_empty() and at != Vector3.INF else {}


func restore(d: Dictionary) -> void:
	if d.is_empty() or not d.has("o"):
		return
	o = d.o
	o.erase("slip_end")  # прежняя сборка бросала стапель, приняв свою же секцию за помеху: пробуют снова
	if not o.has("floor"):
		# Заказ прежней сборки: пола в трюме и люков по промежуткам в нём не было. Достраивают, каким начали.
		o.floor = 0.0
		o.none = (o.get("none", []) as Array) + ["hold", "ballast"]
	if not o.has("hatches"):
		o.hatches = "keep"
	if not o.has("oars"):
		# В заказе прежней сборки вёсел не было: его и достраивают таким.
		o.oars = []
		o.bench = []
		o.kit = false
		o.none = (o.get("none", []) as Array) + ["oars"]
	var wheel: bool = not o.has("rig")  # заказ прежней сборки: штурвал и руль к нему могут уже стоять
	o.merge(Draft.model(str(o.model), float(o.l)) if Shipwright.PLANS.has(o.get("model", "")) else Draft.like(float(o.l)))
	if wheel:
		o.erase("tiller")
		o.erase("boats")  # там одна шлюпка у берега, как и заказывали
	line = d.get("line", [])
	_old = not d.has("woods") and "skin" in line
	at = G.vec(d.at) if not (d.get("at", []) as Array).is_empty() else Vector3.INF
	nose = G.vec(d.get("nose", [1, 0, 0]))
	pot = d.get("pot", {})
	fund = d.get("fund", {})
	ready = d.get("ready", [])
	for id: String in d.get("back", {}):
		s.add(id, int(d.back[id]))
	var p: Dictionary = d.get("slip", {})
	if not p.is_empty():
		s.site.slip = {"at": G.vec(p.at), "dir": G.vec(p.dir), "n": int(p.n), "done": int(p.done), "last": -1, "g": int(p.get("g", 0))}
	_again = true
